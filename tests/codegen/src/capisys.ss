;;; The source of tests/codegen/capisys.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; capi calls with system headers only, so cc compiles the stub with
;;; no GHC include dir (tests/unit/capi.ss). isDir and seekEnd take
;;; and give plain numbers, so a test can call them from Scheme.
(import (chezscheme) (tests core-src))

;; Not exported by (tests core-src).
(define (prom occ . args) `(tprom ,(types-name occ) ,@args))
(define (types-t occ . args) `(tcon ,(types-name occ) ,@args))

(define (me occ) (main-name "Capisys" occ))

;; A C type: its Core type, its RuntimeRep and its rep.
(define (ctype occ rr rep) (list (prim-t occ) (prom rr) rep))
(define (t-of x) (car x))
(define (rr-of x) (cadr x))
(define (rep-of x) (caddr x))
(define i32 (ctype "Int32#" "Int32Rep" 'int32))
(define i64 (ctype "Int64#" "Int64Rep" 'int64))
(define w32 (ctype "Word32#" "Word32Rep" 'word32))
(define w64 (ctype "Word64#" "Word64Rep" 'word64))
(define addr (ctype "Addr#" "AddrRep" 'addr))

;; (# State# RealWorld, x #) and (# State# RealWorld #)
(define (io-res x) (utup2-t zero-rr (rr-of x) state-t (t-of x)))
(define io-unit (types-t "Solo#" zero-rr state-t))

;; The fcall: args, then State#, to res-t.
(define (capi safety label fun? header args res-t)
  `(fcall capi ,safety (static ,label ,fun?) ,header
          ,(apply arrs (append (map t-of args) (list state-t res-t)))))

;; occ = \ds0 … -> fcall ds0 …: State# left out, as GHC's $wccall.
(define (wrapper occ label header args res-t)
  (let ([ns (iota (length args))])
    (top-bind (me occ)
              (apply arrs (append (map t-of args) (list (arr state-t res-t))))
              (if (null? args)
                  (capi 'unsafe label #t header args res-t)
                  (lam (map (lambda (a n) (id "ds" n (t-of a) (rep-of a))) args ns)
                       (apply app (capi 'unsafe label #t header args res-t)
                              (map (lambda (n) (loc "ds" n)) ns)))))))

;; occ = \ARG -> case fcall [arg] realWorld# of t { (# s, x #) -> x }.
;; arg: the type of the one arg, or #f for a value import (then the
;; lam takes an Int# it does not use).
(define (on-rw occ label fun? header arg x)
  (let ([pt (if arg (t-of arg) int-u)]
        [pr (if arg (rep-of arg) 'int)])
    (top-bind (me occ) (arr pt (t-of x))
              (lam (list (id "n" 0 pt pr))
                   (case-of (apply app (capi 'unsafe label fun? header
                                             (if arg (list arg) '())
                                             (io-res x))
                                   (append (if arg (list (loc "n" 0)) '())
                                           (list (gvar (prim-name "realWorld#")))))
                            (id "t" 1 (io-res x) `(tuple zero ,(rep-of x))) (t-of x)
                            (list (alt-con (types-name "(#,#)")
                                           (list (id "s" 2 state-t 'zero)
                                                 (id "x" 3 (t-of x) (rep-of x)))
                                           (loc "x" 3))))))))

(define extra-decls
  (append
   (map (lambda (x) `(extdecl (prim ,(cadr (t-of x)) () ,(prim-t "TYPE" (rr-of x)))))
        (list i32 i64 w32 w64 addr))
   (list `(extdecl
           (prim ,(types-name "Solo#")
                 ((tcb (tybndr (l "k" 0) ,(types-t "RuntimeRep")) (named specified))
                  (tcb (tybndr (l "a" 1) ,(prim-t "TYPE" (tv "k" 0))) anon))
                 ,(prim-t "TYPE"
                          (prom "TupleRep"
                                (prom ":" (types-t "RuntimeRep") (tv "k" 0)
                                      (prom "[]" (types-t "RuntimeRep"))))))))))

`((vhc-core 2)
  (header "main" "Capisys" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.Base")) () #t)
  ,@(ghc-extids '("realWorld#" "(#,#)"))
  ,@(sorted-extdecls (append ghc-extdecls extra-decls))
  ;; entry 0
  ,(wrapper "fcntl3" "fcntl" "fcntl.h" (list i32 i32 i64) (io-res i32))
  ;; entry 1
  ,(wrapper "write" "write" "unistd.h" (list i32 addr w64) (io-res i64))
  ;; entry 2: S_ISDIR, a macro
  ,(on-rw "isDir" "S_ISDIR" #t "sys/stat.h" w32 i32)
  ;; entry 3: SEEK_END, a value
  ,(on-rw "seekEnd" "SEEK_END" #f "stdio.h" #f i32)
  ;; entry 4
  ,(on-rw "cpuClock" "CLOCK_PROCESS_CPUTIME_ID" #f "time.h" #f w64)
  ;; entry 5
  ,(wrapper "sigEmpty" "sigemptyset" "signal.h" (list addr) (io-res i32))
  ;; entry 6: no args, no result
  ,(wrapper "sync" "sync" "unistd.h" '() io-unit))
