;;; The source of tests/run/core/main/cont-missing/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. GHC's cont_missing_prompt_err: control0# to a tag
;;; with no prompt. It raises the root noMatchingContinuationPrompt
;;; (the stub's ErrorMsg, with GHC's message); the top handler prints
;;; "Uncaught exception MSG" through the C errorBelch2 and exits 1.
;;; Runs only with the native library (the native file).
(import (chezscheme) (tests core-src))

(define tag-t (prompt-tag-t unit-t))

;; newPromptTag# @() s, then k s1 t
(define (new-tag s k)
  (bind-io (lambda () (prim "newPromptTag#" (tyarg unit-t) s))
           tag-t 'unlifted unlifted-rr io-unit k))

(main-module '("newPromptTag#" "prompt#" "control0#")
  (list
   ;; main = \s -> case newPromptTag# @() s of (# s1, t1 #) ->
   ;;   case newPromptTag# @() s1 of (# s2, t2 #) ->
   ;;   prompt# @() t1 (\s3 -> control0# @LiftedRep @() @() t2
   ;;     (\k s4 -> k (\s5 -> (# s5, () #)) s4) s3) s2
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (new-tag s
           (lambda (s1 t1)
             (new-tag s1
               (lambda (s2 t2)
                 (prim "prompt#" (tyarg unit-t) t1
                       (io-lam
                        (lambda (s3)
                          (prim "control0#"
                                (tyarg lifted-rr) (tyarg unit-t) (tyarg unit-t) t2
                                (let* ([k (fresh!)] [s4 (fresh!)])
                                  (lam (list (id "k" k (arr (io-of unit-t) (io-of unit-t))
                                                 'lifted)
                                             (id "s4" s4 state-t 'zero))
                                       (app (loc "k" k) (io-lam ret-unit) (loc "s4" s4))))
                                s3)))
                       s2)))))))))
   run-main-top))
