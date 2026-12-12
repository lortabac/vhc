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
              '(("unknown RTS option: -K1m" "unexpected RTS argument: x") #t #f #f)
              (parse "-K1m" "x"))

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
(check-equal! "usage: 14 lines" 14 (length rts-usage-lines))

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
