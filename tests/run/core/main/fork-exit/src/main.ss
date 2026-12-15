;;; The source of tests/run/core/main/fork-exit/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. main forks a child that writes "child" into
;;; stdout's buffer, then spins on yield# for ever. main yields, writes
;;; "main" and returns: the exit flush writes both lines and the
;;; program exits 0 at once. The child is not waited for (GHC's
;;; hs_exit).
(import (chezscheme) (tests core-src))

(define spin-name (main-name "Main" "spin"))

(main-module '("fork#" "yield#")
  (list
   ;; spin = \s -> case yield# s of s1 { DEFAULT -> spin s1 }
   (io-top-rec! spin-name (io-of unit-t)
     (lambda ()
       (io-lam
        (lambda (s)
          (then-st (lambda () (prim "yield#" s)) io-unit
            (lambda (s1) (app (gvar spin-name) s1)))))))
   ;; main = \s -> case fork# @LiftedRep @() child s of (# s1, t #) ->
   ;;   case yield# s1 of s2 { DEFAULT -> putBuf "main\n"# s2 }
   ;; child = \s -> putBuf "child\n"#, then spin
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (bind-io (lambda ()
                    (prim "fork#" (tyarg lifted-rr) (tyarg unit-t)
                          (io-lam
                           (lambda (s)
                             (then-io (lambda () (put-buf "child\n" s)) io-unit
                               (lambda (s1) (app (gvar spin-name) s1)))))
                          s))
                  thread-t 'unlifted unlifted-rr io-unit
           (lambda (s1 t)
             (then-st (lambda () (prim "yield#" s1)) io-unit
               (lambda (s2) (put-buf "main\n" s2)))))))))
   run-main-top))
