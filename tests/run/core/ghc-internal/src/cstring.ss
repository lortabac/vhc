;;; The source of tests/run/core/ghc-internal/cstring.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. A small GHC.Internal.CString: unpackCString#, which
;;; the floated static tops call (tests/run/core/static).
(import (chezscheme) (tests core-src))

(define name `(e "ghc-internal" "GHC.Internal.CString" "unpackCString#"))
(define str-t (list-t char-t))

`((vhc-core 2)
  (header "ghc-internal" "GHC.Internal.CString" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.Types")) () #t)
  ,@(ghc-extids '("+#" "indexCharOffAddr#" "C#" ":" "[]"))
  ,@(as-extdecls (append prim-decls static-prim-decls types-decls))
  ;; unpackCString# = \a -> letrec unpack = \i ->
  ;;   case indexCharOffAddr# a i of ch
  ;;     { DEFAULT -> C# ch : unpack (i +# 1#); '\0'# -> [] }
  ;;   in unpack 0#
  ,(top-bind name (arr addr-t str-t)
     (lam (list (id "a" 0 addr-t 'addr))
       (letrec-in
        (list (list (id "unpack" 1 (arr int-u str-t) 'lifted)
                    (lam (list (id "i" 2 int-u 'int))
                      (case-of (app (gvar (prim-name "indexCharOffAddr#"))
                                    (loc "a" 0) (loc "i" 2))
                               (id "ch" 3 char-u 'word) str-t
                        (list (alt-default
                               (cons-of char-t
                                        (app (gvar (types-name "C#")) (loc "ch" 3))
                                        (app (loc "unpack" 1)
                                             (app (gvar (prim-name "+#"))
                                                  (loc "i" 2) (int 1)))))
                              `(alt (alit (char 0)) () ,(nil-of char-t)))))))
        (app (loc "unpack" 1) (int 0))))))
