;;; The source of tests/run/core/ghc-internal/exception-type.vcore:
;;; make gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit
;;; this, not the .vcore. A small GHC.Internal.Exception.Type for
;;; tests/run/core/main: SomeException (a closed stand-in, see
;;; exception-decls in (tests core-src)), the three arithmetic
;;; exceptions and displayException with its SomeException dictionary.
;;; The runtime finds these by name (runtime-roots).
(import (chezscheme) (tests core-src))

(define str-t (list-t char-t))
(define unpack `(e "ghc-internal" "GHC.Internal.CString" "unpackCString#"))
(define (unpack-of x) (app (gvar unpack) x))

`((vhc-core 2)
  (header "ghc-internal" "GHC.Internal.Exception.Type" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.CString")) () #t)
  ,@exception-decls
  ,@(sorted-extids (list (vanilla-extid unpack (arr addr-t str-t))))
  ,@(as-extdecls (append prim-decls static-prim-decls types-decls))
  ,(top-bind (exc-name "divZeroException") exc-t (error-msg "divide by zero"))
  ,(top-bind (exc-name "overflowException") exc-t (error-msg "arithmetic overflow"))
  ,(top-bind (exc-name "underflowException") exc-t (error-msg "arithmetic underflow"))
  ;; showException = \e -> case e of
  ;;   { ErrorMsg m -> unpackCString# m; ExitOk -> "ExitSuccess";
  ;;     ExitFail n -> "ExitFailure" }
  ,(top-bind (exc-name "showException") (arr exc-t str-t)
     (lam (list (id "e" 0 exc-t 'lifted))
       (case-of (loc "e" 0) (id "e1" 1 exc-t 'lifted) str-t
         (list (alt-con (exc-name "ErrorMsg") (list (id "m" 2 addr-t 'addr))
                 (unpack-of (loc "m" 2)))
               (alt-con (exc-name "ExitOk") '() (unpack-of (str-lit "ExitSuccess")))
               (alt-con (exc-name "ExitFail") (list (id "n" 3 int-u 'int))
                 (unpack-of (str-lit "ExitFailure")))))))
  ;; displayException = \d -> case d of { ExcDict f -> f }: the selector
  ,(top-bind (exc-name "displayException") (arrs dict-t exc-t str-t)
     (lam (list (id "d" 0 dict-t 'lifted))
       (case-of (loc "d" 0) (id "d1" 1 dict-t 'lifted) (arr exc-t str-t)
         (list (alt-con (exc-name "ExcDict") (list (id "f" 2 (arr exc-t str-t) 'lifted))
                 (loc "f" 2))))))
  ;; $fExceptionSomeException = ExcDict showException
  ,(top-bind (exc-name "$fExceptionSomeException") dict-t
     (app (gvar (exc-name "ExcDict")) (gvar (exc-name "showException")))))
