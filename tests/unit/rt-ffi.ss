;;; Tests for foreign calls, the RTS panic entries and primops-misc
;;; (docs/runtime.md). An rt- test: it runs against both variants.
;;;
;;; Only libc functions with good args are called. Every address is
;;; a string literal (the registry keeps it alive) or NULL where C
;;; allows it.
(import (chezscheme) (tests harness) (only (tests unit-util) contains?)
        (vhc runtime exception)
        (vhc runtime thunk)
        (vhc runtime data)
        (vhc runtime ffi)
        (vhc runtime primops-misc))

(define (sort-symbols xs)
  (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b)))
             xs))

;; The Addr# of a new literal with the bytes of string s (UTF-8).
(define (literal-address s)
  (string-literal-address (make-string-literal (string->utf8 s))))

;; The condition that thunk raises, or #f if it returns.
(define (raised thunk)
  (call/cc
   (lambda (k)
     (with-exception-handler
      (lambda (c) (k c))
      (lambda () (thunk) #f)))))

;; The text display-condition prints for c.
(define (condition-text c)
  (call-with-string-output-port (lambda (p) (display-condition c p))))

;;; Exports

(check-equal! "ffi exports"
              (sort-symbols
               '(make-string-literal string-literal-address foreign-call
                 foreign-procedure-for call-c-finalizer rts:stg_paniczh
                 rts:stg_absentErrorzh))
              (sort-symbols (environment-symbols (environment '(vhc runtime ffi)))))

(check-equal! "primops-misc exports"
              (sort-symbols
               '(prim:raiseDivZero^ prim:raiseOverflow^ prim:raiseUnderflow^
                 prim:reallyUnsafePtrEquality^ prim:dataToTagSmall^
                 prim:dataToTagLarge^
                 prim:getCCSOf^ prim:getCurrentCCS^ prim:clearCCS^
                 prim:traceEvent^ prim:traceMarker^ prim:traceBinaryEvent^
                 prim:whereFrom^ prim:annotateStack^
                 prim:delay^ prim:waitRead^ prim:waitWrite^
                 prim:prefetchByteArray0^ prim:prefetchByteArray1^
                 prim:prefetchByteArray2^ prim:prefetchByteArray3^
                 prim:prefetchMutableByteArray0^ prim:prefetchMutableByteArray1^
                 prim:prefetchMutableByteArray2^ prim:prefetchMutableByteArray3^
                 prim:prefetchAddr0^ prim:prefetchAddr1^
                 prim:prefetchAddr2^ prim:prefetchAddr3^
                 prim:prefetchValue0^ prim:prefetchValue1^
                 prim:prefetchValue2^ prim:prefetchValue3^
                 rts:reallyUnsafePtrEqualityUpToTag))
              (sort-symbols
               (environment-symbols (environment '(vhc runtime primops-misc)))))

;;; Calls into libc

(define strlen (foreign-call "strlen" '(addr) 'int))

(check-equal! "strlen of a literal" 5 (strlen (literal-address "hello")))
(check-equal! "strlen of an empty literal" 0 (strlen (literal-address "")))
(check-equal! "strlen of a bytevector (unlifted)" 2
              ((foreign-call "strlen" '(unlifted) 'int) (bytevector 104 105 0)))
(check-equal! "strlen as int64" 3
              ((foreign-call "strlen" '(addr) 'int64) (literal-address "abc")))
(check-equal! "abs, int32" 5 ((foreign-call "abs" '(int32) 'int32) -5))
(check-equal! "labs, int" (- (expt 2 63) 1)
              ((foreign-call "labs" '(int) 'int) (- 1 (expt 2 63))))
(check-equal! "atof, double" 1.5
              ((foreign-call "atof" '(addr) 'double) (literal-address "1.5")))

;; strtoul with a NULL end pointer, which C allows.
(check-equal! "strtoul, word" (- (expt 2 64) 1)
              ((foreign-call "strtoul" '(addr addr int32) 'word)
               (literal-address "18446744073709551615") 0 10))

;; A void result is one value.
(check-equal! "void result: one value" 1
              (length (call-with-values
                       (lambda () ((foreign-call "srand" '(word32) 'void) 1))
                       list)))

;;; delay#, waitRead#, waitWrite#

(define c-open (foreign-call "open" '(unlifted int32) 'int32))
(define c-close (foreign-call "close" '(int32) 'int32))
(define dev-null (bytevector 47 100 101 118 47 110 117 108 108 0))

;; Ms for thunk to run, by the real clock.
(define (elapsed-ms thunk)
  (let ([t0 (real-time)])
    (thunk)
    (- (real-time) t0)))

(let ([ms (elapsed-ms (lambda () (prim:delay^ 20000)))])
  (check! "delay# waits" (>= ms 19))
  (check! "delay# stops" (< ms 1000)))
(check-equal! "delay# 0 returns" 1
              (length (call-with-values (lambda () (prim:delay^ 0)) list)))
(check! "delay# of a negative time returns at once"
        (< (elapsed-ms (lambda () (prim:delay^ -5000000))) 1000))

;; /dev/null is always ready.
(let ([fd (c-open dev-null 0)])
  (check! "open /dev/null" (>= fd 0))
  (check-equal! "waitRead# on a ready fd returns" 1
                (length (call-with-values (lambda () (prim:waitRead^ fd)) list)))
  (check-equal! "waitWrite# on a ready fd returns" 1
                (length (call-with-values (lambda () (prim:waitWrite^ fd)) list)))
  (c-close fd))

;; An unused fd: poll gives POLLNVAL, not an error: it returns.
(check-equal! "waitRead# on an unused fd returns" 1
              (length (call-with-values (lambda () (prim:waitRead^ 987654)) list)))

;; A negative fd raises before poll (GHC exits).
(check! "waitRead# on a negative fd raises"
        (condition? (raised (lambda () (prim:waitRead^ -1)))))
(check! "waitWrite# on a negative fd raises"
        (condition? (raised (lambda () (prim:waitWrite^ -1)))))

;;; Missing symbols fail at the first call (D116)

(define missing (foreign-call "vhc_no_such_symbol" '(int) 'int))

(check! "a missing symbol: made" (procedure? missing))

(let ([c (raised (lambda () (missing 1)))])
  (check! "a missing symbol: raises" (condition? c))
  (check! "a missing symbol: not a haskell exception" (not (haskell-exception? c)))
  (check-equal! "a missing symbol: message"
                "unresolved foreign symbol vhc_no_such_symbol"
                (apply format (condition-message c) (condition-irritants c))))

(check! "a missing symbol: raises again" (condition? (raised (lambda () (missing 1)))))

;; debugLn is in GHC's RTS, not here: the module loads, the call fails.
(define debug-ln (foreign-call "debugLn" '(unlifted) 'void))

(check! "debugLn: made" (procedure? debug-ln))
(check! "debugLn: fails when called"
        (condition? (raised (lambda () (debug-ln (bytevector 104 105 0))))))

;;; Bad reps are refused when the call is made

(for-each
 (lambda (reps)
   (check-error! (format "bad arg reps ~s" reps)
                 (lambda () (foreign-call "strlen" reps 'int))))
 '((zero) (lifted) (tuple) (sum) (void) ("int") (addr . addr) addr))

(for-each
 (lambda (rep)
   (check-error! (format "bad result rep ~s" rep)
                 (lambda () (foreign-call "strlen" '(addr) rep))))
 '(zero lifted unlifted tuple sum "int" #f))

(check-error! "bad name" (lambda () (foreign-call 'strlen '(addr) 'int)))
(check-equal! "foreign-procedure-for names itself" 'foreign-procedure-for
              (condition-who
               (raised (lambda () (foreign-procedure-for "strlen" '(zero) 'int)))))
(check-error! "empty name" (lambda () (foreign-call "" '(addr) 'int)))

;;; Arity

(for-each
 (lambda (n)
   (check-equal! (format "arity ~a" n) (expt 2 n)
                 (procedure-arity-mask
                  (foreign-call "vhc_no_such_symbol" (make-list n 'int) 'int))))
 '(0 1 2 3 4 5 6 9))

;; The wrapper checks the count before it looks the symbol up.
(define five (foreign-call "vhc_no_such_symbol" '(int int int int int) 'int))

(let ([c (raised (lambda () (five 1 2)))])
  (check! "arity 5: a wrong count raises" (condition? c))
  (check! "arity 5: the count is checked first"
          (contains? (condition-text c) "incorrect number of arguments 2")))

;; A real 5-arg call: select with no fds and a zero timeout (a zeroed
;; struct timeval, 16 bytes) returns 0 at once.
(check-equal! "arity 5: select" 0
              ((foreign-call "select" '(int32 addr addr addr unlifted) 'int32)
               0 0 0 0 (make-bytevector 16 0)))

;;; The cache

(check! "one procedure per signature"
        (eq? (foreign-procedure-for "strlen" '(addr) 'int)
             (foreign-procedure-for "strlen" '(addr) 'int)))
(check! "int and int64 share it"
        (eq? (foreign-procedure-for "strlen" '(addr) 'int)
             (foreign-procedure-for "strlen" '(addr) 'int64)))
(check! "another signature, another procedure"
        (not (eq? (foreign-procedure-for "strlen" '(addr) 'int)
                  (foreign-procedure-for "strlen" '(unlifted) 'int))))

;;; C finalizers

;; Two C entry points that log their args. Locked for good: the code
;; objects must not move or die.
(define c-log '())
(define c-one
  (let ([c (foreign-callable (lambda (p) (set! c-log (cons (list p) c-log)))
                             (uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))
(define c-two
  (let ([c (foreign-callable (lambda (e p) (set! c-log (cons (list e p) c-log)))
                             (uptr uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))

(call-c-finalizer c-one 11 0 22)
(call-c-finalizer c-two 33 1 44)
(check-equal! "call-c-finalizer: flag 0 is f(ptr), else f(eptr, ptr)"
              '((11) (44 33)) (reverse c-log))

;;; RTS panic entries

;; The haskell-panic-message and condition-message of what (thunk)
;; raises, if it is a panic.
;; A panic is not a Haskell exception: catch# lets it through.
(define (panic-raise thunk)
  (let ([c (raised thunk)])
    (if (and c (haskell-panic? c) (not (haskell-exception? c)))
        (list (haskell-panic-message c) (condition-message c))
        (list 'not-a-panic c))))

(check-equal! "stg_paniczh" '("boom" "boom")
              (panic-raise (lambda () (rts:stg_paniczh (literal-address "boom")))))
(check-equal! "stg_paniczh, UTF-8" '("é λ" "é λ")
              (panic-raise (lambda () (rts:stg_paniczh (literal-address "é λ")))))
(check-equal! "stg_paniczh, a bad UTF-8 byte" '("\xFFFD;A" "\xFFFD;A")
              (panic-raise
               (lambda ()
                 (rts:stg_paniczh
                  (string-literal-address (make-string-literal (bytevector 255 65)))))))
(check-equal! "stg_paniczh, empty" '("" "")
              (panic-raise (lambda () (rts:stg_paniczh (literal-address "")))))
(check-equal! "stg_absentErrorzh"
              '("Oops!  Entered absent arg x" "Oops!  Entered absent arg x")
              (panic-raise (lambda () (rts:stg_absentErrorzh (literal-address "x")))))
(check! "stg_paniczh: shows its text"
        (let ([c (raised (lambda () (rts:stg_paniczh (literal-address "boom"))))])
          (contains? (condition-text c) "boom")))

;; The payload and message of what (thunk) raises, if it is a Haskell
;; exception.
(define (haskell-raise thunk)
  (let ([c (raised thunk)])
    (if (and c (haskell-exception? c))
        (list (haskell-exception-payload c) (condition-message c))
        (list 'not-haskell c))))

;;; Raises

(check-equal! "raiseDivZero#" '(divZero "divide by zero")
              (haskell-raise prim:raiseDivZero^))
(check-equal! "raiseOverflow#" '(overflow "arithmetic overflow")
              (haskell-raise prim:raiseOverflow^))
(check-equal! "raiseUnderflow#" '(underflow "arithmetic underflow")
              (haskell-raise prim:raiseUnderflow^))
(for-each
 (lambda (f)
   (check-equal! "a raise takes no args" 1 (procedure-arity-mask f)))
 (list prim:raiseDivZero^ prim:raiseOverflow^ prim:raiseUnderflow^))

;;; reallyUnsafePtrEquality#

(define ptr-eq prim:reallyUnsafePtrEquality^)

(define p-rtd (make-con-rtd "main:Ffi.P#0a1b" 'P 1))
(define make-p (record-constructor (make-record-constructor-descriptor p-rtd #f #f)))

(let ([r (make-p 1)])
  (check-equal! "ptrEq: the same record" 1 (ptr-eq r r)))
(check-equal! "ptrEq: equal records" 0 (ptr-eq (make-p 1) (make-p 1)))
(check-equal! "ptrEq: equal fixnums" 1 (ptr-eq 5 5))
(let* ([t (make-thunk1 (lambda (t fv1) (make-p fv1)) 7)]
       [v (force-thunk t)])
  (check-equal! "ptrEq: a thunk and its value" 0 (ptr-eq t v)))

;;; dataToTag

(check! "dataToTagSmall# is data->tag" (eq? prim:dataToTagSmall^ data->tag))
(check! "dataToTagLarge# is data->tag" (eq? prim:dataToTagLarge^ data->tag))

(register-tag-table! 'FfiT (list (cons 0 0) (cons p-rtd 1)))
(check-equal! "dataToTagSmall# of a record" 1 (prim:dataToTagSmall^ (make-p 0)))
(check-equal! "dataToTagLarge# of a nullary" 0 (prim:dataToTagLarge^ 0))
