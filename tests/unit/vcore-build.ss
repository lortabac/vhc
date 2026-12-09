;;; tools/vcore-build.ss: for each DIR with a src/ (tests/DIR,
;;; tests/run/core/DIR, tests/run/core/fail/DIR,
;;; tests/run/core/main/DIR, tests/overlay/UNIT), each DIR/src/NAME.ss
;;; builds DIR/NAME.vcore byte for byte and each fixture there has a
;;; source; and the tool's errors.
(import (chezscheme) (tests harness) (tests unit-util))

(define work "build/test-vcore-build")

(system (string-append "rm -rf " work " && mkdir -p " work))

(define (build src out)
  (run-capture (string-append (scheme-command) " --program tools/vcore-build.ss "
                              src " " out)))

(define (slurp-bytes path)
  (call-with-port (open-file-input-port path) get-bytevector-all))

;; The names of the files in dir that end with ext, ext dropped, sorted.
(define (names-in dir ext)
  (list-sort string<?
             (map (lambda (f) (substring f 0 (- (string-length f) (string-length ext))))
                  (filter (lambda (f) (ends-with? f ext)) (directory-list dir)))))

;; "same" if the files at a and b are equal, else the first line that
;; differs.
(define (file-diff a b)
  (cond
    [(not (file-exists? a)) (string-append a ": missing")]
    [(equal? (slurp-bytes a) (slurp-bytes b)) "same"]
    [else
     (let loop ([xs (split-lines (slurp a))] [ys (split-lines (slurp b))] [n 1])
       (cond
         [(and (pair? xs) (pair? ys) (string=? (car xs) (car ys)))
          (loop (cdr xs) (cdr ys) (+ n 1))]
         [else (format "line ~a differs" n)]))]))

;;; The fixtures

;; The dirs parent/DIR that have a src/.
(define (dirs-with-src parent)
  (map (lambda (d) (string-append parent "/" d))
       (filter (lambda (d) (file-directory? (string-append parent "/" d "/src")))
               (list-sort string<? (directory-list parent)))))

(define fixture-dirs
  (append (dirs-with-src "tests") (dirs-with-src "tests/run/core")
          (dirs-with-src "tests/run/core/fail") (dirs-with-src "tests/run/core/main")
          (dirs-with-src "tests/overlay")))

(check! "tests/lower has sources" (and (member "tests/lower" fixture-dirs) #t))
(check! "tests/run/core/arith has sources"
        (and (member "tests/run/core/arith" fixture-dirs) #t))
(check! "tests/run/core/fail/unresolved has sources"
        (and (member "tests/run/core/fail/unresolved" fixture-dirs) #t))
(check! "tests/run/core/main/normal has sources"
        (and (member "tests/run/core/main/normal" fixture-dirs) #t))
(check! "tests/overlay/fake-b has sources"
        (and (member "tests/overlay/fake-b" fixture-dirs) #t))
(check! "tests/trunk-build has sources"
        (and (member "tests/trunk-build" fixture-dirs) #t))

(for-each
 (lambda (dir)
   (let ([sources (names-in (string-append dir "/src") ".ss")]
         [outdir (string-append work "/" dir)])
     (system (string-append "mkdir -p " outdir))
     (check-equal! (string-append dir ": every fixture has a source, none extra")
                   (names-in dir ".vcore") sources)
     (for-each
      (lambda (name)
        (let ([out (string-append outdir "/" name ".vcore")]
              [committed (string-append dir "/" name ".vcore")]
              [label (string-append dir "/" name)])
          (let-values ([(status stdout err)
                        (build (string-append dir "/src/" name ".ss") out)])
            (check-equal! (string-append label ": status 0") 0 status)
            (check-equal! (string-append label ": no stderr") "" err)
            (check-equal! (string-append label ": the committed .vcore")
                          "same" (file-diff out committed)))))
      sources)))
 fixture-dirs)

;;; Sources with helpers

(define (out-of name) (string-append work "/" name ".vcore"))

;; Writes text to work/name.ss and builds it to work/name.vcore.
(define (build-text name text)
  (let ([src (string-append work "/" name ".ss")])
    (call-with-output-file src (lambda (p) (display text p)) 'replace)
    (build src (out-of name))))

;; A define of base, the value of tail.ss (its forms as a body).
(define tail-entries
  (string-append
   "(define base\n"
   "  (call-with-input-file \"tests/lower/src/tail.ss\"\n"
   "    (lambda (p)\n"
   "      (let loop ([forms '()])\n"
   "        (let ([x (read p)])\n"
   "          (if (eof-object? x)\n"
   "              (eval `(let () ,@(reverse forms)) (environment '(chezscheme)))\n"
   "              (loop (cons x forms))))))))\n"))

(let-values ([(status out err)
              (build-text "helpers"
                          (string-append "(import (chezscheme))\n;; A comment.\n"
                                         tail-entries "base\n"))])
  (check-equal! "import and defines: status 0" 0 status)
  (check-equal! "import and defines: same as tail.vcore"
                "same" (file-diff (out-of "helpers") "tests/lower/tail.vcore")))

;;; Errors

(let-values ([(status out err) (build-text "syntax" "'((vhc-core 2)\n  (header\n")])
  (check-equal! "syntax error: status 1" 1 status)
  (check! "syntax error: message" (contains? err "syntax.ss: error: "))
  (check! "syntax error: Chez's position" (contains? err "file-position")))

(let-values ([(status out err)
              (build-text "ioerr"
                          "(call-with-input-file \"build/no/such/file\" read)\n")])
  (check-equal! "i/o error in SRC's code: status 1" 1 status)
  (check! "i/o error in SRC's code: message" (contains? err "ioerr.ss: error: ")))

(define lint-text
  (string-append
   tail-entries
   "(define int\n"
   "  '(tcon (e \"ghc-internal\" \"GHC.Internal.Types\" \"Int\")))\n"
   "(append base\n"
   "  `((nonrec (id (e \"main\" \"Tail\" \"bad\") ,int lifted #f)\n"
   "      (var (l \"x\" 0)))))\n"))

(let-values ([(status out err) (build-text "lint" lint-text)])
  (check-equal! "lint diag: status 1" 1 status)
  (check! "lint diag: at line 22 of OUT"
          (contains? err (string-append (out-of "lint") ":22:")))
  (check! "lint diag: OUT is written" (file-exists? (out-of "lint"))))

(let-values ([(status out err) (build-text "read" "'((vhc-core 2))\n")])
  (check-equal! "read diag: status 1" 1 status)
  (check! "read diag: message" (contains? err "missing the header")))

(let-values ([(status out err)
              (build-text "noext"
                          (string-append
                           "'((vhc-core 2)\n"
                           "  (header \"main\" \"M\" (flags 1 () ()) () () #f))\n"))])
  (check-equal! "no externals: status 1" 1 status)
  (check! "no externals: message" (contains? err "no externals section")))

(let-values ([(status out err) (build-text "flonum" "'((vhc-core 2) (header 1.5))\n")])
  (check-equal! "flonum: status 1" 1 status)
  (check! "flonum: message" (contains? err "entry 2: no Core spelling: (datum 1.5)"))
  (check! "flonum: no OUT" (not (file-exists? (out-of "flonum")))))

(let-values ([(status out err) (build-text "symbol" "'((vhc-core 2) (Header))\n")])
  (check-equal! "bad symbol: status 1" 1 status)
  (check! "bad symbol: message" (contains? err "no Core spelling: (symbol Header)")))

(let-values ([(status out err) (build-text "improper" "'((vhc-core 2) (a . b))\n")])
  (check-equal! "improper list: status 1" 1 status)
  (check! "improper list: message" (contains? err "no Core spelling: (improper-tail b)")))

(let-values ([(status out err) (build-text "notlist" "42\n")])
  (check-equal! "not a list: status 1" 1 status)
  (check! "not a list: message" (contains? err "the value is not a list")))

(let-values ([(status out err) (build-text "raise" "(car '())\n")])
  (check-equal! "error in SRC: status 1" 1 status)
  (check! "error in SRC: message" (contains? err "raise.ss: error: ")))

(let-values ([(status out err) (build-text "empty" ";; nothing\n")])
  (check-equal! "no expression: status 1" 1 status)
  (check! "no expression: message" (contains? err "no expression")))

(let-values ([(status out err) (build (string-append work "/missing.ss") (out-of "x"))])
  (check-equal! "missing SRC: status 2" 2 status)
  (check! "missing SRC: message" (contains? err "missing.ss: no such file")))

(let-values ([(status out err)
              (build "tests/lower/src/tail.ss" (string-append work "/no/dir/x.vcore"))])
  (check-equal! "OUT not writable: status 2" 2 status)
  (check! "OUT not writable: message" (contains? err "can't write")))

(let-values ([(status out err)
              (run-capture (string-append (scheme-command)
                                          " --program tools/vcore-build.ss x"))])
  (check-equal! "bad usage: status 2" 2 status)
  (check! "bad usage: message" (contains? err "usage: vcore-build SRC OUT")))
