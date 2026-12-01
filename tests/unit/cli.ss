;;; (vhc cli): the CLI helpers of vhc-core and vhc-backend. The tools'
;;; own tests (tests/unit/vhc-backend.ss, core-fixtures.ss, …) check
;;; them end to end.
(import (chezscheme) (tests harness) (tests unit-util)
        (only (vhc std) read-file->string)
        (vhc cli)
        (only (vhc core text) diag-at))

(define work "build/test-cli")
(system (string-append "rm -rf " work " && mkdir -p " work))

;; Runs thunk with stdout and stderr caught. Gives its value, stdout
;; and stderr.
(define (capture thunk)
  (let ([out (open-output-string)]
        [err (open-output-string)])
    (let ([v (parameterize ([current-output-port out]
                            [current-error-port err])
               (thunk))])
      (values v (get-output-string out) (get-output-string err)))))

;;; Arguments

(check! "option -x" (option-arg? "-x"))
(check! "option --out" (option-arg? "--out"))
(check! "not option -" (not (option-arg? "-")))
(check! "not option ./-x" (not (option-arg? "./-x")))
(check! "not option empty" (not (option-arg? "")))

(check! "dir arg" (dir-arg? '("d" "x")))
(check! "dir arg: none" (not (dir-arg? '())))
(check! "dir arg: empty" (not (dir-arg? '(""))))
(check! "dir arg: option" (not (dir-arg? '("--x"))))
(check! "dir arg: -" (dir-arg? '("-")))
(check! "dir arg: ./-x" (dir-arg? '("./-x")))

(call-with-output-file (string-append work "/f") (lambda (p) (display "x" p)))
(check-equal! "path problems, in order"
              (list (string-append work "/no: no such file or directory")
                    (string-append work ": is a directory"))
              (path-problems (list (string-append work "/f")
                                   (string-append work "/no")
                                   work)))
(check-equal! "path problems: none" '() (path-problems (list (string-append work "/f"))))

;;; Messages

(let-values ([(v out err) (capture (lambda () (tool-say! "t" "hi")))])
  (check-equal! "say: stderr" "t: hi\n" err)
  (check-equal! "say: no stdout" "" out))

(let-values ([(v out err) (capture (lambda () (tool-usage! "t" "usage: t X" "bad")))])
  (check-equal! "usage: status" 2 v)
  (check-equal! "usage: stderr" "t: bad\nusage: t X\n" err)
  (check-equal! "usage: no stdout" "" out))

(let-values ([(v out err) (capture (lambda () (print-lines! '("a" "b"))))])
  (check-equal! "print-lines!" "a\nb\n" out))

(let-values ([(v out err)
              (capture (lambda () (print-diags! (list (diag-at "F" 1 2 "oops")))))])
  (check! "print-diags!: on stderr" (contains? err "oops"))
  (check-equal! "print-diags!: no stdout" "" out))

(check! "condition->string"
        (contains? (condition->string (make-message-condition "boom")) "boom"))

;;; tool-edge!

(let-values ([(v out err) (capture (lambda () (tool-edge! "t" (lambda () 1))))])
  (check-equal! "edge: body's status" 1 v)
  (check-equal! "edge: quiet" "" err))

(let-values ([(v out err)
              (capture (lambda () (tool-edge! "t" (lambda () (error 'f "bad thing")))))])
  (check-equal! "edge: internal error status" 2 v)
  (check! "edge: internal error text" (starts-with? err "t: internal error: "))
  (check! "edge: internal error message" (contains? err "bad thing")))

(let-values ([(v out err)
              (capture (lambda ()
                         (tool-edge! "t"
                                    (lambda ()
                                      (read-file->string (string-append work "/no"))
                                      0))))])
  (check-equal! "edge: i/o error status" 2 v)
  (check! "edge: i/o error text" (starts-with? err "t: i/o error: ")))

(call-with-port (open-file-output-port (string-append work "/bad") (file-options no-fail))
  (lambda (p) (put-bytevector p #vu8(97 255 98))))
(let-values ([(v out err)
              (capture (lambda ()
                         (tool-edge! "t"
                                    (lambda ()
                                      (display "before")
                                      (read-file->string (string-append work "/bad"))
                                      0))))])
  (check-equal! "edge: UTF-8 status" 2 v)
  (check-equal! "edge: UTF-8 text"
                (string-append "t: " work "/bad: not valid UTF-8\n")
                err)
  (check-equal! "edge: stdout kept" "before" out))
