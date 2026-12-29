;;; The source of tests/run/core/main/ffi-dynamic/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Dynamic calls and wrappers, from main:
;;; - &labs through an unsafe and a safe dynamic call;
;;; - a wrapper of dbl (Int -> IO Int) called back through a safe
;;;   dynamic call (T1679's shape), then freed with
;;;   freeHaskellFunctionPtr (an unsafe ccall: the rts: entry);
;;; - a second wrapper, of inc, made after the free and called;
;;; - a wrapper of bid (Bool -> IO Bool) called with 2: C's HsBool, so
;;;   bid gets True and C gets 1 back;
;;; - a wrapper of sq (Int -> Int): a pure one, run by runNonIO;
;;; - a wrapper of ordPlus (Char -> I32 -> IO I32, I32 Main's own box
;;;   of Int32#) called with 'A' and 1: Char is word32, I32 int32.
;;; Each result is checked by a case: a wrong one writes "wrong". The
;;; typestrings are GHC's (x86_64: one char per arg, L for Int and
;;; Bool, l for Char, W for Int32). Exit 0.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Main" occ))
;; Addr# -> Int# -> IO Int#: a C function of a long, called by address
(define int-dyn-t
  (arrs addr-t int-u state-t (utup2-t zero-rr int-rr state-t int-u)))
(define i32-t `(tcon ,(me "I32")))
;; Addr# -> Char# -> Int32# -> IO Int32#
(define char-dyn-t
  (arrs addr-t char-u int32-u state-t (utup2-t zero-rr int32-rr state-t int32-u)))
(define char-io-t (arrs char-t i32-t (io-of i32-t)))
;; Addr# -> IO (), freeHaskellFunctionPtr
(define free-t (arrs addr-t state-t solo-st-t))
(define int-io-t (arr int-t (io-of int-t)))
(define bool-io-t (arr bool-t (io-of bool-t)))

;; The dynamic call of f, with n: k gets s1 and the Int# result.
(define (call-int safety f n s ty k)
  (bind-io (lambda () (app (dyn-ccall safety int-dyn-t) f n s)) int-u 'int int-rr
           ty k))

;; case r of { DEFAULT -> putBuf "wrong\n"#; n# -> putBuf text } s,
;; then k s1
(define (say-if r n text s ty k)
  (then-io (lambda ()
             (let ([b (fresh!)])
               (case-of r (id "r" b int-u 'int) io-unit
                 (list (alt-default (put-buf "wrong\n" s))
                       (alt-int n (put-buf text s))))))
           ty k))

;; (# s, I# n #)
(define (ret-int s n)
  (app (gvar (types-name "(#,#)")) (tyarg zero-rr) (tyarg lifted-rr) (tyarg state-t)
       (tyarg int-t) s (app (gvar (types-name "I#")) n)))

;; (# s, b #), b a Bool
(define (ret-bool s b)
  (app (gvar (types-name "(#,#)")) (tyarg zero-rr) (tyarg lifted-rr) (tyarg state-t)
       (tyarg bool-t) s b))

;; \x s -> case x of I# n -> case op n k of m { DEFAULT -> (# s, I# m #) }
(define (int-cb name op k)
  (io-top! name int-io-t
    (lambda ()
      (let* ([x (fresh!)] [s (fresh!)] [x1 (fresh!)] [n (fresh!)] [m (fresh!)])
        (lam (list (id "x" x int-t 'lifted) (id "s" s state-t 'zero))
             (case-of (loc "x" x) (id "x1" x1 int-t 'lifted) (io-res-of int-t)
               (list (alt-con (types-name "I#") (list (id "n" n int-u 'int))
                       (case-of (prim op (loc "n" n) (int k)) (id "m" m int-u 'int)
                         (io-res-of int-t)
                         (list (alt-default (ret-int (loc "s" s) (loc "m" m)))))))))))))

;; A wrapper of f (of type fty, label and typestring ts), called with n
;; through a safe dynamic call: k gets s1, the FunPtr and the result.
(define (wrap-call fty f label ts n s k)
  (new-wrapper fty (gvar (me f)) label ts s io-unit
    (lambda (s1 fp)
      (call-int 'safe fp (int n) s1 io-unit (lambda (s2 r) (k s2 fp r))))))

;; The steps of main, in order: each takes s and k, and calls k with
;; the state after it. The last one returns ().
(define (chain s steps)
  (if (null? steps)
      (ret-unit s)
      ((car steps) s (lambda (s1) (chain s1 (cdr steps))))))

(define labs '(lit (label "labs" isfunction)))

;; dyn (safety) labs n, then "labs ... k" if it gives k
(define (labs-step safety n text)
  (lambda (s k)
    (call-int safety labs (int n) s io-unit
      (lambda (s1 r) (say-if r (- n) text s1 io-unit k)))))

;; A wrapper of f called with n, then "text" if it gives r
(define (wrap-step fty f label n r text)
  (lambda (s k)
    (wrap-call fty f label "L" n s
      (lambda (s1 fp x) (say-if x r text s1 io-unit k)))))

;; dbl's wrapper, called, then freed
(define dbl-step
  (lambda (s k)
    (wrap-call int-io-t "dbl" "zdmainzdMainzdMainzumkDbl" "L" 21 s
      (lambda (s1 fp r)
        (say-if r 42 "callback 42\n" s1 io-unit
          (lambda (s2)
            (then-void
             (lambda () (app (ccall "freeHaskellFunctionPtr" free-t) fp s2))
             io-unit k)))))))

;; ordPlus's wrapper, called with 'A' and 1: int32ToInt# of the result
(define char-step
  (lambda (s k)
    (new-wrapper char-io-t (gvar (me "ordPlus")) "zdmainzdMainzdMainzumkOrd" "lW"
                 s io-unit
      (lambda (s1 fp)
        (bind-io (lambda ()
                   (app (dyn-ccall 'safe char-dyn-t) fp (lit-char #\A)
                        '(lit (num int32 1)) s1))
                 int32-u 'int32 int32-rr io-unit
          (lambda (s2 r)
            (let ([m (fresh!)])
              (case-of (prim "int32ToInt#" r) (id "m" m int-u 'int) io-unit
                (list (alt-default
                       (say-if (loc "m" m) 66 "char 66\n" s2 io-unit k)))))))))))

(ffi-main-module '("I#" "C#" "False" "True" "*#" "+#" "ord#" "int32ToInt#"
                   "intToInt32#" "makeStablePtr#")
  ;; data I32 = I32 Int32#
  (list (data (me "I32") '() (list (con (me "I32") 1 i32-t `((,int32-u int32))))))
  (list
   ;; dbl = \x s -> (# s, x * 2 #)
   (int-cb (me "dbl") "*#" 2)
   ;; inc = \x s -> (# s, x + 1 #)
   (int-cb (me "inc") "+#" 1)
   ;; bid = \b s -> case b of { False -> putBuf "False\n"#, (# s1, False #);
   ;;   True -> putBuf "True\n"#, (# s1, True #) }
   (io-top! (me "bid") bool-io-t
     (lambda ()
       (let* ([b (fresh!)] [s (fresh!)] [b1 (fresh!)])
         (lam (list (id "b" b bool-t 'lifted) (id "s" s state-t 'zero))
              (case-of (loc "b" b) (id "b1" b1 bool-t 'lifted) (io-res-of bool-t)
                (list (alt-con (types-name "False") '()
                        (then-io (lambda () (put-buf "False\n" (loc "s" s)))
                                 (io-res-of bool-t)
                          (lambda (s1) (ret-bool s1 false))))
                      (alt-con (types-name "True") '()
                        (then-io (lambda () (put-buf "True\n" (loc "s" s)))
                                 (io-res-of bool-t)
                          (lambda (s1) (ret-bool s1 true))))))))))
   ;; sq = \x -> case x of I# n -> case n *# n of m { DEFAULT -> I# m }
   (io-top! (me "sq") (arr int-t int-t)
     (lambda ()
       (let* ([x (fresh!)] [x1 (fresh!)] [n (fresh!)] [m (fresh!)])
         (lam (list (id "x" x int-t 'lifted))
              (case-of (loc "x" x) (id "x1" x1 int-t 'lifted) int-t
                (list (alt-con (types-name "I#") (list (id "n" n int-u 'int))
                        (case-of (prim "*#" (loc "n" n) (loc "n" n)) (id "m" m int-u 'int)
                                 int-t
                          (list (alt-default
                                 (app (gvar (types-name "I#")) (loc "m" m))))))))))))
   ;; ordPlus = \c x s -> case c of C# ch -> case x of I32 n ->
   ;;   case ord# ch +# int32ToInt# n of m { DEFAULT ->
   ;;   case intToInt32# m of r { DEFAULT -> (# s, I32 r #) } }
   (io-top! (me "ordPlus") char-io-t
     (lambda ()
       (let* ([c (fresh!)] [x (fresh!)] [s (fresh!)] [c1 (fresh!)] [ch (fresh!)]
              [x1 (fresh!)] [n (fresh!)] [m (fresh!)] [r (fresh!)]
              [res (io-res-of i32-t)])
         (lam (list (id "c" c char-t 'lifted) (id "x" x i32-t 'lifted)
                    (id "s" s state-t 'zero))
              (case-of (loc "c" c) (id "c1" c1 char-t 'lifted) res
                (list
                 (alt-con (types-name "C#") (list (id "ch" ch char-u 'word))
                   (case-of (loc "x" x) (id "x1" x1 i32-t 'lifted) res
                     (list
                      (alt-con (me "I32") (list (id "n" n int32-u 'int32))
                        (case-of (prim "+#" (prim "ord#" (loc "ch" ch))
                                       (prim "int32ToInt#" (loc "n" n)))
                                 (id "m" m int-u 'int) res
                          (list
                           (alt-default
                            (case-of (prim "intToInt32#" (loc "m" m))
                                     (id "r" r int32-u 'int32) res
                              (list
                               (alt-default
                                (app (gvar (types-name "(#,#)")) (tyarg zero-rr)
                                     (tyarg lifted-rr) (tyarg state-t) (tyarg i32-t)
                                     (loc "s" s)
                                     (app (gvar (me "I32")) (loc "r" r)))))))))))))))))))
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (chain s
                (list (labs-step 'unsafe -7 "labs unsafe 7\n")
                      (labs-step 'safe -8 "labs safe 8\n")
                      dbl-step
                      (wrap-step int-io-t "inc" "zdmainzdMainzdMainzumkInc" 41 42
                                 "second callback 42\n")
                      (wrap-step bool-io-t "bid" "zdmainzdMainzdMainzumkBool" 2 1
                                 "bool 1\n")
                      (wrap-step (arr int-t int-t) "sq" "zdmainzdMainzdMainzumkSq" 7 49
                                 "pure 49\n")
                      char-step))))))
   run-main-top)
  (list `(fwrapper "zdmainzdMainzdMainzumkDbl" ,(arr int-t (io-tc-t int-t)) ccall)
        `(fwrapper "zdmainzdMainzdMainzumkInc" ,(arr int-t (io-tc-t int-t)) ccall)
        `(fwrapper "zdmainzdMainzdMainzumkBool" ,(arr bool-t (io-tc-t bool-t)) ccall)
        `(fwrapper "zdmainzdMainzdMainzumkSq" ,(arr int-t int-t) ccall)
        `(fwrapper "zdmainzdMainzdMainzumkOrd" ,(arrs char-t i32-t (io-tc-t i32-t))
           ccall)))
