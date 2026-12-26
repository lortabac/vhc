;;; Tests for tools/rts-platform.sh, which writes (vhc runtime
;;; platform) (spec §14 item 26). Not an rt- test: it runs shell
;;; commands. It checks the script's values against the C headers
;;; (with cc), GHC's rts/Signals.h and the boot store's
;;; HsBaseConfig.h (when there is one). Scratch files go in
;;; build/test-rts-platform.
(import (chezscheme) (tests harness)
        (only (tests unit-util) run-capture slurp contains? starts-with?
              split-lines ghc-pkg-bin))

(define dir "build/test-rts-platform")

(system (string-append "rm -rf " dir " && mkdir -p " dir))

;; Runs the script. Its exit status, stdout and stderr.
(define (run-script boot file)
  (run-capture (string-append "sh tools/rts-platform.sh '" boot "' " file)))

;; The library in file as an alist: each (define name value).
(define (constants file)
  (let* ([lib (call-with-input-file file read)]
         ;; Skip library, name, export, import.
         [defs (filter (lambda (f) (and (pair? f) (eq? (car f) 'define)))
                       (cddddr lib))])
    (map (lambda (f) (cons (cadr f) (caddr f))) defs)))

(define (value-of name alist)
  (let ([p (assq name alist)])
    (if p (cdr p) (error 'value-of "no constant" name))))

;; Writes an HsBaseConfig.h with lines under boot.
(define (fake-store! boot lines)
  (let ([inc (string-append boot "/dist/ghc-internal/build/include")])
    (system (string-append "mkdir -p " inc))
    (with-output-to-file (string-append inc "/HsBaseConfig.h")
      (lambda () (for-each (lambda (l) (display l) (newline)) lines))
      'replace)))

;;; No store: the script's fallback values.

(define none-file (string-append dir "/none.sls"))

(let-values ([(st out err) (run-script (string-append dir "/no-store") none-file)])
  (check-equal! "no store: exit 0, quiet" '(0 "" "") (list st out err)))

;; The script's values: the fallback CONST_* and the fixed rest.
(define script-values (constants none-file))

(check-equal! "no store: the library's name and exports"
              '((vhc runtime platform)
                (export const-sigint const-eintr
                        stg-sig-dfl stg-sig-ign stg-sig-err stg-sig-han stg-sig-rst
                        sigpipe sigkill sigstop sigtstp sigttin sigttou sigcont
                        sig-dfl sig-ign sig-unblock sizeof-sigset sizeof-siginfo
                        pollin pollout
                        lc-ctype
                        sc-phys-pages sc-pagesize))
              (let ([lib (call-with-input-file none-file read)])
                (list (cadr lib) (caddr lib))))
(check-equal! "no store: every export is defined"
              (cdr (caddr (call-with-input-file none-file read)))
              (map car script-values))
(check! "no store: the header names the fallback values"
        (contains? (slurp none-file)
                   "CONST_*: from the script's fallback values (x86_64-linux)."))
(check-equal! "no store: an empty BOOT_DIR is the same"
              (slurp none-file)
              (begin
                (run-script "" (string-append dir "/empty.sls"))
                (slurp (string-append dir "/empty.sls"))))

;;; A fake store.

(define fake (string-append dir "/fake"))
(fake-store! fake '("#define CONST_EINTR 4" "#define CONST_SIGINT 99"
                    "#define CONST_EBADF 9"))
(define fake-file (string-append dir "/fake.sls"))

(let-values ([(st out err) (run-script fake fake-file)])
  (check-equal! "store: exit 0, quiet" '(0 "" "") (list st out err)))
(check-equal! "store: CONST_SIGINT from HsBaseConfig.h" 99
              (value-of 'const-sigint (constants fake-file)))
(check-equal! "store: the other values stay"
              (cddr script-values) (cddr (constants fake-file)))
(check! "store: the header names the store, not its path"
        (let ([text (slurp fake-file)])
          (and (contains? text "CONST_*: from the boot store's HsBaseConfig.h.")
               (not (contains? text fake)))))

;; A second run with the same input leaves the file as it is.
(let ([t (file-modification-time fake-file)])
  (sleep (make-time 'time-duration 20000000 0))
  (run-script fake fake-file)
  (check! "store: a second run doesn't write the file"
          (time=? t (file-modification-time fake-file))))

(define bad (string-append dir "/bad"))
(fake-store! bad '("#define CONST_SIGINT 2"))
(let-values ([(st out err) (run-script bad (string-append dir "/bad.sls"))])
  (check-equal! "store without CONST_EINTR: exit 1" 1 st)
  (check! "store without CONST_EINTR: the message"
          (contains? err "CONST_EINTR not in"))
  (check! "store without CONST_EINTR: no file"
          (not (file-exists? (string-append dir "/bad.sls")))))

;; CRLF, spaces and tabs around # and the name.
(define loose (string-append dir "/loose"))
(fake-store! loose '("  #  define CONST_SIGINT\t7\r" "#define\tCONST_EINTR -4 \r"))
(let-values ([(st out err) (run-script loose (string-append dir "/loose.sls"))])
  (check-equal! "loose store: exit 0" 0 st)
  (check-equal! "loose store: the values" '(7 -4)
                (let ([cs (constants (string-append dir "/loose.sls"))])
                  (list (value-of 'const-sigint cs) (value-of 'const-eintr cs)))))

(let-values ([(st out err) (run-script fake "tests/x.sls")])
  (check-equal! "FILE outside build/: exit 2" 2 st))
(let-values ([(st out err) (run-script fake "build/../x.sls")])
  (check-equal! "FILE with ..: exit 2" 2 st)
  (check! "FILE with ..: no file" (not (file-exists? "x.sls"))))

;;; The script's values against the C headers.

(define c-src (string-append dir "/consts.c"))
(define c-exe (string-append dir "/consts"))

(define (c-part!)
  (with-output-to-file c-src
    (lambda ()
      (for-each
       (lambda (l) (display l) (newline))
       '("#include <errno.h>"
         "#include <locale.h>"
         "#include <poll.h>"
         "#include <signal.h>"
         "#include <stdio.h>"
         "#include <unistd.h>"
         "int main(void) {"
         "  printf(\"(const-sigint . %d)\\n\", SIGINT);"
         "  printf(\"(const-eintr . %d)\\n\", EINTR);"
         "  printf(\"(sigpipe . %d)\\n\", SIGPIPE);"
         "  printf(\"(sigkill . %d)\\n\", SIGKILL);"
         "  printf(\"(sigstop . %d)\\n\", SIGSTOP);"
         "  printf(\"(sigtstp . %d)\\n\", SIGTSTP);"
         "  printf(\"(sigttin . %d)\\n\", SIGTTIN);"
         "  printf(\"(sigttou . %d)\\n\", SIGTTOU);"
         "  printf(\"(sigcont . %d)\\n\", SIGCONT);"
         "  printf(\"(sig-dfl . %ld)\\n\", (long)SIG_DFL);"
         "  printf(\"(sig-ign . %ld)\\n\", (long)SIG_IGN);"
         "  printf(\"(sig-unblock . %d)\\n\", SIG_UNBLOCK);"
         "  printf(\"(sizeof-sigset . %d)\\n\", (int)sizeof(sigset_t));"
         "  printf(\"(sizeof-siginfo . %d)\\n\", (int)sizeof(siginfo_t));"
         "  printf(\"(pollin . %d)\\n\", POLLIN);"
         "  printf(\"(pollout . %d)\\n\", POLLOUT);"
         "  printf(\"(lc-ctype . %d)\\n\", LC_CTYPE);"
         "  printf(\"(sc-phys-pages . %d)\\n\", _SC_PHYS_PAGES);"
         "  printf(\"(sc-pagesize . %d)\\n\", _SC_PAGESIZE);"
         "  return 0;"
         "}")))
    'replace)
  (check-equal! "cc: compiles" 0
                (system (string-append "cc -o " c-exe " " c-src)))
  (let-values ([(st out err) (run-capture (string-append "timeout -s KILL 60 " c-exe))])
    (let ([from-c (read (open-input-string (string-append "(" out ")")))])
      (for-each
       (lambda (p)
         (check-equal! (string-append "cc: " (symbol->string (car p)))
                       (cdr p) (value-of (car p) script-values)))
       from-c))))

(if (zero? (system "command -v cc >/dev/null 2>&1"))
    (c-part!)
    (printf "rts-platform: no cc on PATH, C header test skipped\n"))

;;; STG_SIG_* against the installed GHC's rts/Signals.h.

;; The value of "#define NAME   (N)" in the lines, or #f.
(define (define-value name lines)
  (let ([prefix (string-append "#define " name " ")])
    (let loop ([ls lines])
      (cond
        [(null? ls) #f]
        [(starts-with? (car ls) prefix)
         (let* ([n (string-length prefix)]
                [rest (substring (car ls) n (string-length (car ls)))]
                [digits (list->string
                         (filter (lambda (c) (or (char-numeric? c) (char=? c #\-)))
                                 (string->list rest)))])
           (string->number digits))]
        [else (loop (cdr ls))]))))

;; The words of str, split at spaces and newlines.
(define (split-words str)
  (let loop ([cs (string->list str)] [cur '()] [acc '()])
    (define (flush) (if (null? cur) acc (cons (list->string (reverse cur)) acc)))
    (cond
      [(null? cs) (reverse (flush))]
      [(char-whitespace? (car cs)) (loop (cdr cs) '() (flush))]
      [else (loop (cdr cs) (cons (car cs) cur) acc)])))

(define signals-h
  (let-values ([(st out err)
                (run-capture (string-append (ghc-pkg-bin)
                                            " field rts include-dirs --simple-output"))])
    (let ([found (filter file-exists?
                         (map (lambda (d) (string-append d "/rts/Signals.h"))
                              (split-words out)))])
      (if (null? found) #f (car found)))))

(check! "ghc-pkg: rts/Signals.h found" (string? signals-h))
(when (string? signals-h)
  (let ([lines (split-lines (slurp signals-h))])
    (for-each
     (lambda (p)
       (check-equal! (string-append "Signals.h: " (car p))
                     (define-value (car p) lines)
                     (value-of (cdr p) script-values)))
     '(("STG_SIG_DFL" . stg-sig-dfl) ("STG_SIG_IGN" . stg-sig-ign)
       ("STG_SIG_ERR" . stg-sig-err) ("STG_SIG_HAN" . stg-sig-han)
       ("STG_SIG_RST" . stg-sig-rst)))))

;;; The boot store, when there is one.

(define boot-dir (getenv "VHC_BOOT_DIR"))
(define boot-header
  (and boot-dir
       (string-append boot-dir "/dist/ghc-internal/build/include/HsBaseConfig.h")))

(if (and boot-header (file-exists? boot-header))
    (let ([lines (split-lines (slurp boot-header))])
      (for-each
       (lambda (p)
         (check-equal!
          (string-append "boot store: " (car p)
                         " (if not, update the fallback in tools/rts-platform.sh)")
          (value-of (cdr p) script-values)
          (define-value (car p) lines)))
       '(("CONST_SIGINT" . const-sigint) ("CONST_EINTR" . const-eintr))))
    (printf "rts-platform: no boot store, HsBaseConfig.h test skipped\n"))

;;; The built library is the script's output for this BOOT_DIR.

(let ([fresh (string-append dir "/fresh.sls")])
  (run-script (or boot-dir "") fresh)
  (check-equal! "build/gen: the same as a fresh run"
                (slurp fresh) (slurp "build/gen/vhc/runtime/platform.sls")))

(system (string-append "rm -rf " dir))
