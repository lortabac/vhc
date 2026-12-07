;;; The source of tests/lower/capi.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; capi calls, with the shapes of the store: each lowers to a ccall of
;;; a stub, vhc_capi_main_Capi_K (Note [capi calls] in (vhc backend
;;; lower)).
(import (chezscheme) (tests core-src))

;; Not exported by (tests core-src).
(define (prom occ . args) `(tprom ,(types-name occ) ,@args))
(define (types-t occ . args) `(tcon ,(types-name occ) ,@args))

(define (me occ) (main-name "Capi" occ))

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

;; (# State# RealWorld, x #)
(define (io-res x) (utup2-t zero-rr (rr-of x) state-t (t-of x)))

;; The fcall: args, then State#, to res-t.
(define (capi safety label fun? header args res-t)
  `(fcall capi ,safety (static ,label ,fun?) ,header
          ,(apply arrs (append (map t-of args) (list state-t res-t)))))

;; occ = \ds0 … -> fcall ds0 …: State# left out, as GHC's $wccall.
(define (wrapper occ safety label header args res-t)
  (let ([ns (iota (length args))])
    (top-bind (me occ)
              (apply arrs (append (map t-of args) (list (arr state-t res-t))))
              (lam (map (lambda (a n) (id "ds" n (t-of a) (rep-of a))) args ns)
                   (apply app (capi safety label #t header args res-t)
                          (map (lambda (n) (loc "ds" n)) ns))))))

;; occ = \ds0 … s -> fcall ds0 … s: fully applied.
(define (full occ safety label header args res-t)
  (let ([ns (iota (length args))]
        [s (length args)])
    (top-bind (me occ)
              (apply arrs (append (map t-of args) (list state-t res-t)))
              (lam (append (map (lambda (a n) (id "ds" n (t-of a) (rep-of a))) args ns)
                           (list (id "s" s state-t 'zero)))
                   (apply app (capi safety label #t header args res-t)
                          (append (map (lambda (n) (loc "ds" n)) ns)
                                  (list (loc "s" s))))))))

;; occ = \n -> case fcall realWorld# of t { (# s, x #) -> x }: a
;; value import applied to realWorld#, as GHC's desugarer makes it.
(define (value occ label header x)
  (top-bind (me occ) (arr int-u (t-of x))
            (lam (list (id "n" 0 int-u 'int))
                 (case-of (app (capi 'unsafe label #f header '() (io-res x))
                               (gvar (prim-name "realWorld#")))
                          (id "t" 1 (io-res x) `(tuple zero ,(rep-of x))) (t-of x)
                          (list (alt-con (types-name "(#,#)")
                                         (list (id "s" 2 state-t 'zero)
                                               (id "x" 3 (t-of x) (rep-of x)))
                                         (loc "x" 3)))))))

(define extra-decls
  (map (lambda (x) `(extdecl (prim ,(cadr (t-of x)) () ,(prim-t "TYPE" (rr-of x)))))
       (list i32 i64 w32 w64 addr)))

`((vhc-core 2)
  (header "main" "Capi" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.Base")) () #t)
  ,@(ghc-extids '("realWorld#" "(#,#)"))
  ,@(sorted-extdecls (append ghc-extdecls extra-decls))
  ;; fcntl with 3 args: entry 0
  ,(wrapper "fcntl3" 'unsafe "fcntl" "HsBase.h" (list i32 i32 i64) (io-res i32))
  ;; fcntl with 2 args: another entry (1)
  ,(wrapper "fcntl2" 'unsafe "fcntl" "HsBase.h" (list i32 i32) (io-res i32))
  ;; write, unsafe and safe: one entry (2), each op keeps its safety
  ,(wrapper "writeU" 'unsafe "write" "HsBase.h" (list i32 addr w64) (io-res i64))
  ,(wrapper "writeS" 'safe "write" "HsBase.h" (list i32 addr w64) (io-res i64))
  ;; read with HsBase.h, then with unistd.h: two entries (3, 4)
  ,(wrapper "readH" 'safe "read" "HsBase.h" (list i32 addr w64) (io-res i64))
  ,(wrapper "readU" 'unsafe "read" "unistd.h" (list i32 addr w64) (io-res i64))
  ;; a macro used as a function: entry 5
  ,(wrapper "isDir" 'unsafe "S_ISDIR" "sys/stat.h" (list w32) (io-res i32))
  ;; a value: entry 6
  ,(value "seekEnd" "SEEK_END" "stdio.h" i32)
  ;; a value of Word64#: entry 7
  ,(value "cpuClock" "CLOCK_PROCESS_CPUTIME_ID" "time.h" w64)
  ;; an Addr# arg: entry 8
  ,(wrapper "sigEmpty" 'unsafe "sigemptyset" "signal.h" (list addr) (io-res i32))
  ;; interruptible, fully applied: entry 9
  ,(full "lseekI" 'interruptible "lseek" "unistd.h" (list i32 i64 i32) (io-res i64))
  ;; S_ISDIR again, fully applied: entry 5
  ,(full "isDirF" 'unsafe "S_ISDIR" "sys/stat.h" (list w32) (io-res i32)))
