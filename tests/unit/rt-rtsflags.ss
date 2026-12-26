;;; Tests for (vhc runtime rtsflags): the +RTS split, the option parse
;;; and the texts. An rt- test: it runs against both variants.
(import (chezscheme) (tests harness)
        (only (tests unit-util) run-capture slurp contains?)
        (vhc runtime rtsflags))

(define (bvs . strs) (map string->utf8 strs))

;; The split of strs, as two lists of strings.
(define (split . strs)
  (let-values ([(prog rts) (split-rts-args (map string->utf8 strs))])
    (list (map utf8->string prog) (map utf8->string rts))))

;;; The split (Note [RTS args])

(check-equal! "split: two blocks"
              '(("p" "a" "b" "c") ("-s" "x"))
              (split "p" "a" "+RTS" "-s" "-RTS" "b" "+RTS" "x" "-RTS" "c"))
(check-equal! "split: no -RTS runs to the end"
              '(("p" "a") ("-s" "b"))
              (split "p" "a" "+RTS" "-s" "b"))
(check-equal! "split: --RTS stops, and is dropped"
              '(("p" "+RTS" "-RTS") ("-s"))
              (split "p" "+RTS" "-s" "--RTS" "+RTS" "-RTS"))
(check-equal! "split: a stray -RTS goes away"
              '(("p" "a") ())
              (split "p" "-RTS" "a"))
(check-equal! "split: -- is kept and stops"
              '(("p" "a" "--" "+RTS" "-s") ())
              (split "p" "a" "--" "+RTS" "-s"))
(check-equal! "split: -- in a block goes to the program and stops"
              '(("p" "--" "-RTS" "b") ("-s"))
              (split "p" "+RTS" "-s" "--" "-RTS" "b"))
(check-equal! "split: argv[0] is never looked at"
              '(("+RTS" "a") ())
              (split "+RTS" "a"))
(check-equal! "split: an empty block"
              '(("p" "a" "b") ())
              (split "p" "a" "+RTS" "-RTS" "b"))
(check-equal! "split: no args" '(() ()) (split))

;;; The parse

;; The parse of strs: messages, error?, info?, stats (a file as a
;; string).
(define (parse . strs)
  (let ([o (parse-rts-options (map string->utf8 strs))])
    (list (rts-options-messages o) (rts-options-error? o) (rts-options-info? o)
          (let ([s (rts-options-stats o)])
            (if (bytevector? s) (utf8->string s) s)))))

(check-equal! "parse: nothing" '(() #f #f #f) (parse))
(check-equal! "parse: -s is stderr" '(() #f #f #t) (parse "-s"))
(check-equal! "parse: -sstderr is stderr" '(() #f #f #t) (parse "-sstderr"))
(check-equal! "parse: -s<file>" '(() #f #f "out/st") (parse "-sout/st"))
(check-equal! "parse: the last -s wins" '(() #f #f #t) (parse "-sa" "-s"))
(check-equal! "parse: the last -s wins, a file" '(() #f #f "b") (parse "-s" "-sb"))
(check-equal! "parse: --info" '(() #f #t #f) (parse "--info"))
(check-equal! "parse: --info stops, earlier messages kept"
              '(("unknown RTS option: -A1m") #t #t #f)
              (parse "-A1m" "--info" "bad" "-s"))
(check-equal! "parse: a tuning option is an error"
              '(("unknown RTS option: -A1m") #t #f #f)
              (parse "-A1m"))
(check-equal! "parse: not an option"
              '(("unexpected RTS argument: foo") #t #f #f)
              (parse "foo"))
(check-equal! "parse: an empty arg"
              '(("unexpected RTS argument: ") #t #f #f)
              (parse ""))
(check-equal! "parse: -? is an error with no message" '(() #t #f #f) (parse "-?"))
(check-equal! "parse: --foo"
              '(("unknown RTS option: --foo") #t #f #t)
              (parse "-s" "--foo"))
(check-equal! "parse: messages in order"
              '(("unknown RTS option: -A1m" "unexpected RTS argument: x") #t #f #f)
              (parse "-A1m" "x"))

;;; -C

;; The parse of strs: messages, error?, the quantum in ns.
(define (parse-c . strs)
  (let ([o (parse-rts-options (map string->utf8 strs))])
    (list (rts-options-messages o) (rts-options-error? o) (rts-options-quantum o))))

(check-equal! "-C: default 20 ms" '(() #f 20000000) (parse-c))
(check-equal! "-C: alone is 0" '(() #f 0) (parse-c "-C"))
(check-equal! "-C0" '(() #f 0) (parse-c "-C0"))
(check-equal! "-C0.001" '(() #f 1000000) (parse-c "-C0.001"))
(check-equal! "-C1e-3" '(() #f 1000000) (parse-c "-C1e-3"))
(check-equal! "-C.5" '(() #f 500000000) (parse-c "-C.5"))
(check-equal! "-C5." '(() #f 5000000000) (parse-c "-C5."))
(check-equal! "-C+0.02" '(() #f 20000000) (parse-c "-C+0.02"))
(check-equal! "-C2E1" '(() #f 20000000000) (parse-c "-C2E1"))
(check-equal! "-C with spaces around" '(() #f 30000000) (parse-c "-C 0.03 "))
(check-equal! "-C-1: below 0 is 0" '(() #f 0) (parse-c "-C-1"))
(check-equal! "-C: truncated to ns" '(() #f 1) (parse-c "-C0.0000000019"))
(check-equal! "-C: huge is capped" (list '() #f (expt 2 62)) (parse-c "-C1e300"))
(check-equal! "-C: very negative is 0" '(() #f 0) (parse-c "-C-1e300"))
(check-equal! "-C: the last wins" '(() #f 1000000) (parse-c "-C" "-C0.001"))
(for-each
 (lambda (bad)
   (check-equal! (string-append "-C: bad " bad) '(("bad value for -C") #t 20000000)
                 (parse-c bad)))
 '("-Cx" "-C1x" "-C." "-C0x10" "-C1e" "-C1e+" "-Cinf" "-Cnan" "-C1e999" "-C+" "-C1 2"
   ;; Digits of other scripts: Arabic-Indic three, a fullwidth one.
   "-C\x663;" "-C\xFF11;"))
(check-equal! "-C1e-400: 0 (GHC: bad value)" '(() #f 0) (parse-c "-C1e-400"))
(check-equal! "-C: a bad one keeps the value before" '(("bad value for -C") #t 0)
              (parse-c "-C0" "-Cx"))
(check-equal! "-C then --info" '(() #f #t #f) (parse "-C0.5" "--info"))

;;; -K

;; The parse of strs: messages, error?, fatal?, the stack limit in
;; bytes (#f: the default).
(define (parse-k . strs)
  (let ([o (parse-rts-options (map string->utf8 strs))])
    (list (rts-options-messages o) (rts-options-error? o) (rts-options-fatal? o)
          (rts-options-stack-limit o))))

;; The values GHC 9.14.1 takes (checked natively with -rtsopts).
(for-each
 (lambda (p)
   (check-equal! (string-append "-K: " (car p)) (list '() #f #f (cdr p))
                 (parse-k (car p))))
 '(("-K" . 0) ("-K0" . 0) ("-K8m" . 8388608) ("-K8M" . 8388608)
   ("-K1.5m" . 1572864) ("-K0.1k" . 102) ("-K.5k" . 512) ("-K1w" . 8) ("-K3W" . 24)
   ("-K5B" . 5) ("-K5b" . 5) ("-K5" . 5) ("-K1g" . 1073741824) ("-K3G" . 3221225472)
   ("-K5mjunk" . 5242880) ("-K 1e3" . 1000) ("-K\t7k" . 7168) ("-K+5" . 5)
   ("-K-0" . 0) ("-K4294967295" . 4294967295) ("-K5." . 5) ("-K7" . 7)
   ;; 2^64 bytes and up: x86_64's (uint64) of the double is 0.
   ("-K1e20" . 0) ("-K1e400" . 0) ("-K18446744073709551615" . 0)))
(check-equal! "-K: the default is #f" '(() #f #f #f) (parse-k))
(check-equal! "-K: the last wins" '(() #f #f 1024) (parse-k "-K8m" "-K1k"))
(check-equal! "-K: with -s and -C"
              '(() #f #f 4096) (parse-k "-s" "-K4k" "-C0"))

;; GHC's decodeSize texts: exit 1 at once, no usage.
(for-each
 (lambda (p)
   (check-equal! (string-append "-K: bad " (car p))
                 (list (list (string-append "error in RTS option " (car p) ": " (cdr p)))
                       #f #t #f)
                 (parse-k (car p))))
 '(("-K4g" . "size outside allowed range (0 - 4294967295)")
   ("-K1t" . "size outside allowed range (0 - 4294967295)")
   ("-K4294967296" . "size outside allowed range (0 - 4294967295)")
   ("-K1e19" . "size outside allowed range (0 - 4294967295)")
   ("-K-1" . "size outside allowed range (0 - 4294967295)")
   ("-K-0.5" . "size outside allowed range (0 - 4294967295)")
   ("-Kfoo" . "unable to parse number 'foo'")
   ("-K " . "unable to parse number ' '")
   ("-K." . "unable to parse number '.'")
   ("-K5x" . "unknown unit suffix 'x'")
   ("-K1e" . "unknown unit suffix 'e'")
   ("-K5 " . "unknown unit suffix ' '")
   ;; GHC reads hex, inf and nan (strtod); we don't (§11).
   ("-K0x10" . "unknown unit suffix 'x'")
   ("-Kinf" . "unable to parse number 'inf'")))
(check-equal! "-K: a bad byte as the suffix is U+FFFD"
              '(("error in RTS option -K5\xFFFD;: unknown unit suffix '\xFFFD;'")
                #f #t #f)
              (let ([o (parse-rts-options
                        (list (u8-list->bytevector
                               (append (bytevector->u8-list (string->utf8 "-K5"))
                                       '(255)))))])
                (list (rts-options-messages o) (rts-options-error? o)
                      (rts-options-fatal? o) (rts-options-stack-limit o))))
(check-equal! "-K: a bad one stops the parse, earlier messages kept"
              '(("unknown RTS option: -A1m"
                 "error in RTS option -Kx: unable to parse number 'x'")
                #t #t #f)
              (parse-k "-A1m" "-Kx" "-K8m" "bad" "--info"))
(check-equal! "-K: --info first wins" '(() #f #t #f) (parse "--info" "-Kfoo"))

;;; --install-signal-handlers (D297)

;; The parse of strs: messages, error?, the flag.
(define (parse-sig . strs)
  (let ([o (parse-rts-options (map string->utf8 strs))])
    (list (rts-options-messages o) (rts-options-error? o)
          (rts-options-install-signal-handlers? o))))

(check-equal! "--install-signal-handlers: default yes" '(() #f #t) (parse-sig))
(check-equal! "--install-signal-handlers=no" '(() #f #f)
              (parse-sig "--install-signal-handlers=no"))
(check-equal! "--install-signal-handlers=yes" '(() #f #t)
              (parse-sig "--install-signal-handlers=yes"))
(check-equal! "--install-signal-handlers: the last wins" '(() #f #t)
              (parse-sig "--install-signal-handlers=no" "-s"
                         "--install-signal-handlers=yes"))
(check-equal! "--install-signal-handlers: the last wins, no" '(() #f #f)
              (parse-sig "--install-signal-handlers=yes" "--install-signal-handlers=no"))
;; GHC's strequal: an exact match only.
(for-each
 (lambda (bad)
   (check-equal! (string-append "--install-signal-handlers: bad " bad)
                 (list (list (string-append "unknown RTS option: " bad)) #t #t)
                 (parse-sig bad)))
 '("--install-signal-handlers" "--install-signal-handlers=maybe"
   "--install-signal-handlers=No" "--install-signal-handlers=nox"
   "--install-signal-handlers=" "-install-signal-handlers=no"))
(check-equal! "--install-signal-handlers: kept with -K and --info"
              '(() #f #f)
              (let ([o (parse-rts-options (bvs "--install-signal-handlers=no" "-K1k"))])
                (list (rts-options-messages o) (rts-options-error? o)
                      (rts-options-install-signal-handlers? o))))

(check-equal! "default -K: 8 MB with no memory size" 1048576
              (default-stack-limit-words 0))
(check-equal! "default -K: 80% of 16 GB" (quotient (quotient (* 8 (expt 2 34)) 10) 8)
              (default-stack-limit-words (expt 2 34)))
(check-equal! "default -K: at most UINT32_MAX words" 4294967295
              (default-stack-limit-words (expt 2 40)))
(check-equal! "default -K: 80% rounds down" 1 (default-stack-limit-words 10))

;;; The texts

(check-equal! "info text"
              (string-append
               " [(\"GHC RTS\", \"YES\")\n"
               " ,(\"GHC version\", \"9.14.1\")\n"
               " ,(\"RTS way\", \"vhc\")\n"
               " ,(\"Host platform\", \"x86_64-unknown-linux\")\n"
               " ,(\"Host architecture\", \"x86_64\")\n"
               " ,(\"Host OS\", \"linux\")\n"
               " ,(\"Host vendor\", \"unknown\")\n"
               " ,(\"Word size\", \"64\")\n"
               " ,(\"Compiler unregisterised\", \"NO\")\n"
               " ,(\"Tables next to code\", \"NO\")\n"
               " ,(\"Flag -with-rtsopts\", \"\")\n"
               " ,(\"I/O manager default\", \"none\")\n"
               " ]\n")
              rts-info-text)

;; bench-build's probe reads the way with this sed
;; (tools/bench-suite.sh): it must find vhc in the text.
(define way-sed "sed -n 's/^ *[[,] *(\"RTS way\", *\"\\([^\"]*\\)\").*/\\1/p'")
(check! "the bench's way sed is in tools/bench-suite.sh"
        (contains? (slurp "tools/bench-suite.sh") way-sed))
(system "mkdir -p build/test-rtsflags")
(with-output-to-file "build/test-rtsflags/info" (lambda () (display rts-info-text))
  'replace)
(let-values ([(st o e) (run-capture (string-append way-sed " build/test-rtsflags/info"))])
  (check-equal! "the bench's way sed gives vhc" '(0 "vhc\n" "") (list st o e)))
(system "rm -rf build/test-rtsflags")

(check-equal! "usage: first and last lines empty" '("" "")
              (list (car rts-usage-lines) (car (reverse rts-usage-lines))))
(check! "usage: names -s"
        (exists (lambda (l) (contains? l "-s[<file>] Summary  GC statistics"))
                rts-usage-lines))
(check! "usage: names -C"
        (exists (lambda (l) (contains? l "-C<secs>  Context-switch interval in seconds."))
                rts-usage-lines))
(check-equal! "usage: -K, GHC's two lines after --info"
              '("  --info    Print information about the RTS used by this program"
                "  -K<size>  Sets the maximum stack size (default: 80% of the heap)"
                "            e.g.: -K32k -K512k -K8M")
              (let loop ([ls rts-usage-lines])
                (if (string=? (car ls)
                              "  --info    Print information about the RTS used by this program")
                    (list (car ls) (cadr ls) (caddr ls))
                    (loop (cdr ls)))))
(check-equal! "usage: --install-signal-handlers, GHC's two lines after -C's"
              '("            Default: 0.02 sec."
                "  --install-signal-handlers=<yes|no>"
                "             Install signal handlers (default: yes)"
                "")
              (let loop ([ls rts-usage-lines])
                (if (string=? (car ls) "            Default: 0.02 sec.")
                    ls
                    (loop (cdr ls)))))
(check-equal! "usage: 21 lines" 21 (length rts-usage-lines))

(check-equal! "stats header: quoted, then +RTS"
              (string->utf8 "'./p' 'a b' +RTS '-sx' \n")
              (stats-header-line (bvs "./p" "a b") (bvs "-sx")))
(check-equal! "stats header: a ' inside, raw bytes"
              (u8-list->bytevector
               (append (bytevector->u8-list (string->utf8 "'p' 'it'\\''s' '"))
                       '(255)
                       (bytevector->u8-list (string->utf8 "' +RTS \n"))))
              (stats-header-line (list (string->utf8 "p") (string->utf8 "it's")
                                       (bytevector 255))
                                 '()))
