;;; vhc-run's printer, (vhc backend show) (D219, Note [Show]): the
;;; tops of tests/codegen/shows.vcore, compiled with bin/vhc-backend
;;; and loaded here, each printed with its binder's TYPE; then values
;;; built in Scheme, with types built by hand over the same decls:
;;; write-back, a shared thunk, cyclic lists and the limits, and a
;;; raise in a field.
(import (chezscheme) (tests harness) (tests unit-util) (tests iface-stubs)
        (vhc backend show)
        (only (vhc backend iface) con-uid)
        (only (vhc backend names) top-symbol)
        (only (vhc runtime) make-con-rtd make-thunk1 haskell-exception?)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types core_file) cf:))

(define work "build/test-show")
(system (string-append "rm -rf " work " && mkdir -p " work))

(define fixture "tests/codegen/shows.vcore")
(define v (read-vcore fixture))

;; Compile it against stub ifaces of the ghc-internal modules it
;; names, then load it: the test never loads ghc-internal.
(define stubs (string-append work "/stubs"))
(write-stub-ifaces! stubs (list v))
(let-values ([(st o e)
              (run-capture (string-append "timeout 300 " (scheme-bin)
                                          " --script bin/vhc-backend compile --out " work
                                          "/out --iface-dir " stubs " " fixture))])
  (check-equal! "compile shows.vcore" '(0 "") (list st e)))
(load (string-append work "/out/main/Shows.so"))

(define env (make-show-env (append (cf:vcore-decls v)
                                   (map core:extdecl-decl (cf:vcore-extdecls v)))))

;; The message of a Haskell exception, else Chez's text for c.
(define (exception-text c)
  (if (and (haskell-exception? c) (message-condition? c))
      (condition-message c)
      (call-with-string-output-port (lambda (p) (display-condition c p)))))

;; The text of value at type ty with limits; a raise adds "*** exception:
;; MSG" after the text so far, as vhc-run does.
(define (show-text limits ty value)
  (let-values ([(port text) (open-string-output-port)])
    (guard (c [else
               (put-string port
                           (string-append "*** exception: "
                                          (exception-text c)))])
      (show-value! env limits ty value port))
    (text)))

;; The TYPE of the top occ of the fixture.
(define (top-type occ)
  (let loop ([bs (cf:vcore-binds v)])
    (cond
      [(null? bs) (error 'top-type "no top" occ)]
      [else
       (let ([bndrs (if (core:nonrec? (car bs))
                        (list (core:nonrec-bndr (car bs)))
                        (map core:def-bndr (core:rec-defs (car bs))))])
         (cond
           [(find (lambda (b) (string=? (core:e-occ (core:id-name b)) occ)) bndrs)
            => core:id-type]
           [else (loop (cdr bs))]))])))

(define (top-value occ) (top-level-value (top-symbol (core:make-e "main" "Shows" occ))))

;; Checks the text of the top occ, with limits.
(define (check-top-with! limits occ expected)
  (check-equal! (string-append "top " occ) expected
                (show-text limits (top-type occ) (top-value occ))))

(define (check-top! occ expected) (check-top-with! default-show-limits occ expected))

;;; The tops

(check-top! "none" "None")
(check-top! "some3" "Some 3")
(check-top! "someNeg" "Some (-3)")
(check-top! "nested" "Some (Some 1)")
(check-top! "rec" "Rec {ra = 1, rb = True}")
(check-top! "someRec" "Some (Rec {ra = 1, rb = True})")
(check-top! "ne" "(-1) :| [2,3]")
(check-top! "someNe" "Some ((-1) :| [2,3])")
(check-top! "op" "(:+:) 1 2 3")
(check-top! "u" "U -3# 4## 'c'# -1.5## 0.1# -3#Int8 7#Word8 <#>")
(check-top! "n" "N -5#")
(check-top! "pk" "Pk 1 (P2 2 3) (Age 4)")
(check-top! "usSome" "US (Some 7) 8")
(check-top! "usNone" "US None 9")
(check-top! "z" "Z <#> 3")
(check-top! "ex" "Ex <?>")
(check-top! "dict" "<dictionary>")
(check-top! "th" "Th 6")
(check-top! "f" "<function>")
(check-top! "fn" "Fn <function>")
(check-top! "age" "Age 7")
(check-top! "wrap" "Wrap {unWrap = 8}")
(check-top! "str" "\"hi\\\"\\n\\200\\&9\\SO\\&H\"")
(check-top! "empty" "\"\"")
(check-top! "ints" "[-1,2]")
(check-top! "tup" "(-1,True)")
(check-top! "unit" "()")
(check-top! "nums" "(-1.5,(0.1,5))")
(check-top! "poly" "None")

;; The list cap, on a string and on a cyclic list.
(define (cap n) (make-show-limits n 10000))
(check-top-with! (cap 4) "str" "\"hi\\\"\\n\"...")
(check-top-with! (cap 5) "str" "\"hi\\\"\\n\\200\"...")
(check-top-with! (cap 3) "ones" "[1,1,1,...]")
(check-top! "ones" (string-append "[" (apply string-append (make-list 100 "1,")) "...]"))
;; The budget: a list is a value, each element one.
(check-top-with! (make-show-limits 100 4) "ones" "[1,1,1,...")
(check-top-with! (make-show-limits 100 0) "some3" "...")
(check-top-with! (make-show-limits 100 1) "nested" "Some ...")

;; Out of budget: the tail is not forced (it would raise).
(check-top-with! (make-show-limits 100 2) "partial" "[1,...")

;; Raises: the text so far, then the exception. A CAF that raised is
;; left blackholed: <<loop>> the next time (D191 (7) 5).
(check-top! "lazyBoom" "Some *** exception: divide by zero")
(check-top! "boomInt" "*** exception: <<loop>>")
(check-top! "partial" "[1,2*** exception: divide by zero")
;; A char's escape is written at once, as GHC's protectEsc does.
(check-top! "boomStr" "\"a\\200*** exception: divide by zero")
;; The quote comes before the spine is forced.
(check-top! "boomChars" "\"*** exception: <<loop>>")
;; A field is written back: the second print forces nothing.
(check-top! "someRec" "Some (Rec {ra = 1, rb = True})")

;;; Values built here

(define (shows occ) (core:make-e "main" "Shows" occ))
(define (types occ) (core:make-e "ghc-internal" "GHC.Internal.Types" occ))
(define int-t (core:make-tcon (types "Int") '()))
(define (list-t a) (core:make-tcon (types "List") (list a)))
(define (opt-t a) (core:make-tcon (shows "Opt") (list a)))

;; The rtd of the con occ of the fixture (the same uid gives the same
;; rtd as the loaded code's).
(define (con-rtd occ)
  (let loop ([ds (cf:vcore-decls v)])
    (cond
      [(null? ds) (error 'con-rtd "no con" occ)]
      [(and (core:data? (car ds))
            (find (lambda (c) (string=? (core:e-occ (core:con-name c)) occ))
                  (core:data-cons (car ds))))
       => (lambda (c)
            (make-con-rtd (con-uid c) (string->symbol occ)
                          (length (core:con-repargs c))))]
      [else (loop (cdr ds))])))

(define some-rtd (con-rtd "Some"))
(define (some-of x) ((record-constructor some-rtd) x))
(define some-field (record-accessor some-rtd 0))

;; A thunk of x that counts its runs in b.
(define (counted b x)
  (make-thunk1 (lambda (t fv) (set-box! b (+ (unbox b) 1)) x) 0))

;; Write-back: the field holds the value afterwards.
(let* ([b (box 0)] [s (some-of (counted b 7))])
  (check-equal! "built: a thunk field" "Some 7"
                (show-text default-show-limits (opt-t int-t) s))
  (check-equal! "built: written back" 7 (some-field s))
  (check-equal! "built: ran once" 1 (unbox b)))

;; A shared thunk runs once, and a list cell is written back.
(let* ([b (box 0)] [t (counted b 3)] [xs (list t t)])
  (check-equal! "built: shared" "[3,3]" (show-text default-show-limits (list-t int-t) xs))
  (check-equal! "built: shared ran once" 1 (unbox b))
  (check-equal! "built: cells written back" '(3 3) xs))

;; A field of function type is not forced.
(let* ([b (box 0)] [s (some-of (counted b 1))]
       [fun-t (core:make-arrow core:tt core:many int-t int-t)])
  (check-equal! "built: a function field" "Some <function>"
                (show-text default-show-limits (opt-t fun-t) s))
  (check-equal! "built: not forced" 0 (unbox b)))

;; A cyclic list made with set-cdr!, and a list of them.
(let ([xs (list 1 2)])
  (set-cdr! (cdr xs) xs)
  (check-equal! "built: a cycle, the cap" "[1,2,1,...]"
                (show-text (make-show-limits 3 10000) (list-t int-t) xs))
  (check-equal! "built: lists of a cycle, the budget" "[[1,2,1,...],[1,..."
                (show-text (make-show-limits 3 7) (list-t (list-t int-t)) (list xs xs))))

;; A raise in a field: the text so far, then the exception.
(check-equal! "built: a raise in a field" "Some *** exception: Exception in test: boom"
              (show-text default-show-limits (opt-t int-t)
                         (some-of (make-thunk1 (lambda (t fv) (error 'test "boom")) 0))))

;; A tv bound by no one is unknown, and not forced.
(check-equal! "built: an unbound tv" "Some <?>"
              (show-text default-show-limits (opt-t (core:make-tv (core:make-l "a" 0)))
                         (some-of (make-thunk1 (lambda (t fv) (error 'test "forced"))
                                               0))))

;; A value that does not fit its type: Opt's tag is 0 or 1.
(check-equal! "built: a bad tag"
              (string-append "*** exception: Exception in show: value does not fit its"
                             " type with irritants (\"main:Shows.Opt\" 5)")
              (show-text default-show-limits (opt-t int-t) 5))
