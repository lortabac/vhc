;;; The source of tests/run/core/exceptions/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Main of the exceptions program: catch#,
;;; raise#, raiseIO#, a re-raise of a shared thunk, divZero and
;;; <<loop>> caught, a raise in a handler, a raise after a catch, the
;;; mask primops with getMaskingState#, an uncaught CAF forced twice
;;; and a panic. Rep-polymorphic results: catch# at Int#, and the
;;; shape of GHC.Internal.Err.error (raise# at a rep variable) called
;;; at Int# and at a lifted type.
;;;
;;; Serials go up in text order in each top: fresh! gives them, and
;;; the builders call it in that order (let*).
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Main" occ))
(define (lib occ) (main-name "Lib" occ))
(define n-t `(tcon ,(lib "N")))
(define r-t `(tcon ,(lib "R")))
(define p-t `(tcon ,(lib "P")))
(define lifted-lev `(tprom ,(types-name "Lifted")))
(define io-res (utup2-t zero-rr lifted-rr state-t r-t))
(define (nn k) (app (gvar (lib "N")) (int k)))
(define (nn-of x) (app (gvar (lib "N")) x))
(define (ok x) (app (gvar (lib "Ok")) x))
(define (caught x) (app (gvar (lib "Caught")) x))
(define dflt (gvar (lib "Dflt")))
(define (pp a b) (app (gvar (lib "P")) a b))
(define (div-n a b) (app (gvar (lib "divN")) a b))

;;; Serials

;; A counter, not serials written by hand: the builders below nest,
;; and the numbers must go up in text order. A mutable global is fine
;; in a fixture source: it runs once, top to bottom.
(define counter 0)
(define (fresh!) (let ([k counter]) (set! counter (+ k 1)) k))
(define (top occ ty build) (set! counter 0) (top-bind (me occ) ty (build)))

;;; Builders

;; (# s, v #)
(define (ret s v)
  (app (gvar (types-name "(#,#)"))
       (tyarg zero-rr) (tyarg lifted-rr) (tyarg state-t) (tyarg r-t)
       s v))

;; \s -> (body s)
(define (io-lam body)
  (let* ([s (fresh!)])
    (lam (list (id "s" s state-t 'zero)) (body (loc "s" s)))))

;; \e s -> (body e s), e :: N
(define (h-lam body)
  (let* ([e (fresh!)] [s (fresh!)])
    (lam (list (id "e" e n-t 'lifted) (id "s" s state-t 'zero))
         (body (loc "e" e) (loc "s" s)))))

(define (h-caught) (h-lam (lambda (e s) (ret s (caught e)))))
(define (h-dflt) (h-lam (lambda (e s) (ret s dflt))))

;; catch# @LiftedRep @Lifted @R @N io h s. io and h build their lams.
(define (catch-app io h s)
  (let* ([io-e (io)] [h-e (h)])
    (app (gvar (prim-name "catch#"))
         (tyarg lifted-rr) (tyarg lifted-lev) (tyarg r-t) (tyarg n-t)
         io-e h-e s)))

;; case scrut of (# _, r #) -> r
(define (run-r scrut)
  (let* ([t (fresh!)] [s (fresh!)] [r (fresh!)])
    (case-of scrut (id "t" t io-res '(tuple zero lifted)) r-t
      (list (alt-con (types-name "(#,#)")
                     (list (id "s" s state-t 'zero) (id "r" r r-t 'lifted))
              (loc "r" r))))))

(define (rw) (gvar (prim-name "realWorld#")))

;; case catch# io h realWorld# of (# _, r #) -> r
(define (catch-r io h) (run-r (catch-app io h (rw))))

;; case scrut of (# s1, _ #) -> k s1
(define (then-io scrut k)
  (let* ([t (fresh!)] [s1 (fresh!)] [x (fresh!)])
    (case-of scrut (id "t" t io-res '(tuple zero lifted)) io-res
      (list (alt-con (types-name "(#,#)")
                     (list (id "s1" s1 state-t 'zero) (id "x" x r-t 'lifted))
              (k (loc "s1" s1)))))))

;; occ @LiftedRep @R io s, occ a mask primop. io builds its lam.
(define (mask-app occ io s)
  (let* ([io-e (io)])
    (app (gvar (prim-name occ)) (tyarg lifted-rr) (tyarg r-t) io-e s)))

;; case getMaskingState# s of (# s2, i #) -> (# s2, Ok (N i) #)
(define (get-mask s)
  (let* ([t (fresh!)] [s2 (fresh!)] [i (fresh!)])
    (case-of (app (gvar (prim-name "getMaskingState#")) s)
             (id "t" t (utup2-t zero-rr int-rr state-t int-u) '(tuple zero int)) io-res
      (list (alt-con (types-name "(#,#)")
                     (list (id "s2" s2 state-t 'zero) (id "i" i int-u 'int))
              (ret (loc "s2" s2) (ok (app (gvar (lib "N")) (loc "i" i)))))))))

(define (io-get) (io-lam get-mask))

;; \s -> unmaskAsyncExceptions# (\s -> getMaskingState# s) s
(define (io-unmask-get)
  (io-lam (lambda (s) (mask-app "unmaskAsyncExceptions#" io-get s))))

;; \s -> maskAsyncExceptions# (\s -> raise# (N 5#) ..) s
(define (io-mask-raise)
  (io-lam (lambda (s) (mask-app "maskAsyncExceptions#" (lambda () (io-raise 5)) s))))

;; case scrut of x { DEFAULT -> (# s, wrap x #) }, x :: ty
(define (force-ret scrut ty wrap s)
  (let* ([x (fresh!)])
    (case-of scrut (id "x" x ty 'lifted) io-res
      (list (alt-default (ret s (wrap (loc "x" x))))))))

;; raise# @Lifted @LiftedRep @N @R payload
(define (raise-r payload)
  (app (gvar (prim-name "raise#"))
       (tyarg lifted-lev) (tyarg lifted-rr) (tyarg n-t) (tyarg r-t)
       payload))

;; raiseIO# @Lifted @LiftedRep @N @R payload s
(define (raise-io payload s)
  (app (gvar (prim-name "raiseIO#"))
       (tyarg lifted-lev) (tyarg lifted-rr) (tyarg n-t) (tyarg r-t)
       payload s))

;; \s -> case raise# (N k) of x { DEFAULT -> (# s, x #) }
(define (io-raise k)
  (io-lam (lambda (s) (force-ret (raise-r (nn k)) r-t (lambda (x) x) s))))

(define (io-plain) (io-lam (lambda (s) (ret s (ok (nn 1))))))

;;; Int# results

(define (types-t occ) `(tcon ,(types-name occ)))
(define io-int-res (utup2-t zero-rr int-rr state-t int-u))

;; (# s, i #), i :: Int#
(define (ret-int s i)
  (app (gvar (types-name "(#,#)"))
       (tyarg zero-rr) (tyarg int-rr) (tyarg state-t) (tyarg int-u)
       s i))

;; catch# @IntRep @Lifted @Int# @N io h realWorld#, then
;; case … of (# _, i #) -> N i
(define (catch-int io h)
  (let* ([io-e (io)]
         [h-e (h)]
         [t (fresh!)]
         [s (fresh!)]
         [i (fresh!)])
    (case-of (app (gvar (prim-name "catch#"))
                  (tyarg int-rr) (tyarg lifted-lev) (tyarg int-u) (tyarg n-t)
                  io-e h-e (rw))
             (id "t" t io-int-res '(tuple zero int)) n-t
      (list (alt-con (types-name "(#,#)")
                     (list (id "s" s state-t 'zero) (id "i" i int-u 'int))
              (nn-of (loc "i" i)))))))

;; \e s -> case e of N k -> (# s, k #)
(define (h-int)
  (h-lam (lambda (e s)
           (let* ([e1 (fresh!)] [k (fresh!)])
             (case-of e (id "e1" e1 n-t 'lifted) io-int-res
               (list (alt-con (lib "N") (list (id "k" k int-u 'int))
                       (ret-int s (loc "k" k)))))))))

;; err @r @a e: the error shape, at the rep r (a type) and the type a
(define (err-app r a e)
  (app (gvar (me "err")) (tyarg r) (tyarg a) e))

`((vhc-core 2)
  (header "main" "Main" (flags 1 () ()) ((dep "main" "Lib")) () #t)
  ,@(sorted-extids
     (append
      (ghc-extids '("catch#" "raise#" "raiseIO#" "realWorld#" "seq" "+#" "(#,#)"
                    "maskAsyncExceptions#" "maskUninterruptible#"
                    "unmaskAsyncExceptions#" "getMaskingState#"))
      (list (worker-extid (lib "N") (arr int-u n-t))
            (worker-extid (lib "Ok") (arr n-t r-t))
            (worker-extid (lib "Caught") (arr n-t r-t))
            (worker-extid (lib "Dflt") r-t)
            (worker-extid (lib "P") (arrs r-t r-t p-t))
            (vanilla-extid (lib "divN") (arrs n-t n-t n-t)))))
  ,@(sorted-extdecls
     (append
      ghc-extdecls
      (list
        ;; Addr#, for panicked's string: not in ghc-extdecls
        `(extdecl (prim ,(prim-name "Addr#") ()
                        ,(prim-t "TYPE" `(tprom ,(types-name "AddrRep")))))
        `(extdecl ,(data (lib "N") '() (list (con (lib "N") 1 n-t `((,int-u int))))))
        `(extdecl ,(data (lib "R") '() (list (con (lib "Ok") 1 r-t `((,n-t lifted)))
                                             (con (lib "Caught") 2 r-t `((,n-t lifted)))
                                             (con (lib "Dflt") 3 r-t '()))))
        `(extdecl ,(data (lib "P") '()
                        (list (con (lib "P") 1 p-t `((,r-t lifted) (,r-t lifted)))))))))
  ;; plain = catch (\s -> (# s, Ok (N 1#) #)) (\e s -> (# s, Caught e #))
  ,(top "plain" r-t (lambda () (catch-r io-plain h-caught)))
  ;; caught: io raises N 7#
  ,(top "caught" r-t (lambda () (catch-r (lambda () (io-raise 7)) h-caught)))
  ;; rethrown: the inner handler does raiseIO# e, the outer catches it
  ,(top "rethrown" r-t
     (lambda ()
       (catch-r (lambda ()
                  (io-lam (lambda (s)
                            (catch-app (lambda () (io-raise 7))
                                       (lambda () (h-lam (lambda (e s2) (raise-io e s2))))
                                       s))))
                h-caught)))
  ;; shared = let t = raise# (N 3#) in P (catch (case t ..) h) (catch (case t ..) h):
  ;; t is forced twice and raises twice, not <<loop>>
  ,(top "shared" p-t
     (lambda ()
       (let* ([t (fresh!)]
              [use (lambda ()
                     (io-lam (lambda (s) (force-ret (loc "t" t) r-t (lambda (x) x) s))))]
              [a (catch-r use h-caught)]
              [b (catch-r use h-caught)])
         (let-in (id "t" t r-t 'lifted) (raise-r (nn 3)) (pp a b)))))
  ;; divCaught = catch (\s -> case divN 1 0 of r -> (# s, Ok r #)) (\e s -> (# s, Dflt #))
  ,(top "divCaught" r-t
     (lambda ()
       (catch-r (lambda ()
                  (io-lam (lambda (s) (force-ret (div-n (nn 1) (nn 0)) n-t ok s))))
                h-dflt)))
  ;; loopCaught = letrec x = case x of N n -> N (n +# 1#) in
  ;;   P (catch (case x ..) h) (catch (case x ..) h): the second is not stuck
  ,(top "loopCaught" p-t
     (lambda ()
       (let* ([x (fresh!)]
              [x1 (fresh!)]
              [n (fresh!)]
              [rhs (case-of (loc "x" x) (id "x1" x1 n-t 'lifted) n-t
                     (list (alt-con (lib "N") (list (id "n" n int-u 'int))
                             (app (gvar (lib "N"))
                                  (app (gvar (prim-name "+#")) (loc "n" n) (int 1))))))]
              [use (lambda ()
                     (io-lam (lambda (s) (force-ret (loc "x" x) n-t ok s))))]
              [a (catch-r use h-dflt)]
              [b (catch-r use h-dflt)])
         (letrec-in (list (list (id "x" x n-t 'lifted) rhs)) (pp a b)))))
  ;; inHandler: the inner handler raises N 9#, the outer catches it
  ,(top "inHandler" r-t
     (lambda ()
       (catch-r (lambda ()
                  (io-lam (lambda (s)
                            (catch-app (lambda () (io-raise 1))
                                       (lambda ()
                                         (h-lam (lambda (e s2) (raise-io (nn 9) s2))))
                                       s))))
                h-caught)))
  ;; afterCatch = seq (catch ..) (divN 1 0): the frame is gone, the
  ;; raise is uncaught
  ,(top "afterCatch" n-t
     (lambda ()
       (let* ([c (catch-r io-plain h-caught)])
         (app (gvar (prim-name "seq")) (tyarg lifted-rr) (tyarg r-t) (tyarg n-t)
              c (div-n (nn 1) (nn 0))))))
  ;; maskIn = mask (\s -> getMaskingState# s): 2
  ,(top "maskIn" r-t
     (lambda () (run-r (mask-app "maskAsyncExceptions#" io-get (rw)))))
  ;; maskOut: getMaskingState# after mask returns: 0
  ,(top "maskOut" r-t
     (lambda ()
       (run-r (then-io (mask-app "maskAsyncExceptions#" io-plain (rw)) get-mask))))
  ;; unmaskIn = mask (\s -> unmask (\s -> getMaskingState# s) s): 0
  ,(top "unmaskIn" r-t
     (lambda ()
       (run-r (mask-app "maskAsyncExceptions#" io-unmask-get (rw)))))
  ;; uninterIn = maskUninterruptible (\s -> getMaskingState# s): 1
  ,(top "uninterIn" r-t
     (lambda () (run-r (mask-app "maskUninterruptible#" io-get (rw)))))
  ;; handlerMask = catch (\s -> mask (raise (N 5#)) s) (\e s -> getMaskingState# s): 2
  ,(top "handlerMask" r-t
     (lambda ()
       (catch-r io-mask-raise (lambda () (h-lam (lambda (e s) (get-mask s)))))))
  ;; maskAfterCatch: getMaskingState# after that catch returns: 0
  ,(top "maskAfterCatch" r-t
     (lambda ()
       (run-r (then-io (catch-app io-mask-raise h-caught (rw)) get-mask))))
  ;; catchInt = catch# (\s -> (# s, 7# #)) (\e s -> case e of N k -> (# s, k #)):
  ;; at Int#, not caught
  ,(top "catchInt" n-t
     (lambda ()
       (catch-int (lambda () (io-lam (lambda (s) (ret-int s (int 7))))) h-int)))
  ;; catchIntRaise: the io does case raise# (N 8#) of i -> (# s, i #), at
  ;; Int#; caught, the handler gives back 8#
  ,(top "catchIntRaise" n-t
     (lambda ()
       (catch-int (lambda ()
                    (io-lam (lambda (s)
                              (let* ([i (fresh!)])
                                (case-of (app (gvar (prim-name "raise#"))
                                              (tyarg lifted-lev) (tyarg int-rr)
                                              (tyarg n-t) (tyarg int-u) (nn 8))
                                         (id "i" i int-u 'int) io-int-res
                                  (list (alt-default (ret-int s (loc "i" i)))))))))
                  h-int)))
  ;; err = \@r @(a :: TYPE r) (e :: N) -> raise# @Lifted @r @N @a e:
  ;; the shape of GHC.Internal.Err.error
  ,(top "err"
     (forall "r" 0 (types-t "RuntimeRep")
       (forall "a" 1 (prim-t "TYPE" (tv "r" 0)) (arr n-t (tv "a" 1))))
     (lambda ()
       ;; The TYPE's binders take serials 0 and 1.
       (let* ([ty-r (fresh!)] [ty-a (fresh!)] [r (fresh!)] [a (fresh!)] [e (fresh!)])
         (lam (list (tybndr "r" r (types-t "RuntimeRep"))
                    (tybndr "a" a (prim-t "TYPE" (tv "r" r)))
                    (id "e" e n-t 'lifted))
              (app (gvar (prim-name "raise#"))
                   (tyarg lifted-lev) (tyarg (tv "r" r)) (tyarg n-t) (tyarg (tv "a" a))
                   (loc "e" e))))))
  ;; errInt = catch (\s -> case err @IntRep @Int# (N 4#) of i -> (# s, Ok (N i) #)) h
  ,(top "errInt" r-t
     (lambda ()
       (catch-r (lambda ()
                  (io-lam (lambda (s)
                            (let* ([i (fresh!)])
                              (case-of (err-app int-rr int-u (nn 4))
                                       (id "i" i int-u 'int) io-res
                                (list (alt-default (ret s (ok (nn-of (loc "i" i)))))))))))
                h-caught)))
  ;; errLifted = catch (\s -> case err @LiftedRep @N (N 5#) of x -> (# s, Ok x #)) h
  ,(top "errLifted" r-t
     (lambda ()
       (catch-r (lambda ()
                  (io-lam (lambda (s)
                            (force-ret (err-app lifted-rr n-t (nn 5)) n-t ok s))))
                h-caught)))
  ;; boomCaf = divN 1 0: a CAF, uncaught
  ,(top "boomCaf" n-t (lambda () (div-n (nn 1) (nn 0))))
  ;; boomAgain = boomCaf: vhc-run gave the CAF the re-raise update, so
  ;; it raises divZero again, not <<loop>>
  ,(top "boomAgain" n-t (lambda () (gvar (me "boomCaf"))))
  ;; panicked = case stg_paniczh "boom"# of i { DEFAULT -> N i }: a
  ;; panic. The NAMEs after it still run.
  ,(top "panicked" n-t
     (lambda ()
       (let* ([i (fresh!)])
         (case-of (app `(fcall primcall safe (static "stg_paniczh" #t) #f
                               ,(arr (prim-t "Addr#") int-u))
                       '(lit (string #vu8(98 111 111 109))))
                  (id "i" i int-u 'int) n-t
                  (list (alt-default (nn-of (loc "i" i)))))))))
