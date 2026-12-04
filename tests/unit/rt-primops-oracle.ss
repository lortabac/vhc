;;; The primops against GHC (docs/runtime.md). Builds and runs
;;; tests/run/oracle/Oracle.hs with GHC, then calls our procedure on
;;; the args of each line and compares the results. Everything it
;;; writes is under build/oracle. Without GHC, or with a GHC other
;;; than 9.14.1, it prints a line and checks only its self-tests (no
;;; exit: the runner would count it as a crash).
;;; An rt- test: it runs against both variants. The second build is a
;;; no-op for GHC.
;;;
;;; The Float# libm ops (one-ulp-occs) may differ from GHC by 1 ulp:
;;; such a line passes, and the test prints how many there were.
;;;
;;; Memory lines (Oracle.hs's memory section) have arg tokens L (the
;;; literal P), A (a fresh pinned copy of P, by its address), B (a
;;; fresh bytevector copy), Aq and Bq (the same with Q, P complemented),
;;; A+N and Aq+N (a fresh one's address plus N), =A+N (the line's latest
;;; A or Aq address plus N, no new buffer) and =B (the line's latest B
;;; or Bq itself). They end with one x:HEX64 per fresh buffer, in arg
;;; order: the buffer after the call. A write gives _, one value we
;;; don't look at.
(import (chezscheme) (tests harness)
        (only (tests unit-util) ghc-bin slurp-or-empty split-tabs)
        (vhc runtime prims)
        (vhc runtime ffi))

;; The libraries under test. A new primop library goes here.
(define libraries
  '((vhc runtime primops-int) (vhc runtime primops-narrow) (vhc runtime primops-float)
    (vhc runtime primops-addr) (vhc runtime primops-bytearray)))

;; The exports the oracle can't check. rt-primops-mem.ss tests them.
;; - They allocate or give an address, which differ from GHC's: new,
;;   newPinned, newAlignedPinned, resize (it allocates when growing),
;;   the contents ops, freeze and thaw.
;; - shrink changes the size, which x: (always 32 bytes) can't show.
;; - The pinned tests: the answer depends on how the array was made,
;;   and VHC differs from GHC on large arrays on purpose.
(define unoracled
  '(prim:newByteArray^ prim:newPinnedByteArray^ prim:byteArrayContents^
    prim:mutableByteArrayContents^ prim:unsafeFreezeByteArray^
    prim:unsafeThawByteArray^
    prim:shrinkMutableByteArray^ prim:resizeMutableByteArray^
    prim:newAlignedPinnedByteArray^
    prim:isByteArrayPinned^ prim:isMutableByteArrayPinned^
    prim:isByteArrayWeaklyPinned^ prim:isMutableByteArrayWeaklyPinned^))

(define dir "build/oracle")

;;; Names and tokens

;; The runtime name of occ: prim: then occ with # as ^. A copy of
;; primop-symbol in (vhc backend names): an rt- test can't import the
;; backend. If it drifts, "every export is in the output" fails. An
;; occ that starts with rts: is an RTS entry: its own name.
(define (occ->symbol occ)
  (if (prefixed? occ "rts:")
      (string->symbol occ)
      (string->symbol
       (string-append "prim:"
                      (list->string
                       (map (lambda (c) (if (char=? c #\#) #\^ c))
                            (string->list occ)))))))

;; The flonum with the raw bits of hex: 16 digits for a double, 8
;; for a binary32.
(define (hex->flonum hex)
  (let ([n (string->number hex 16)] [b (make-bytevector 8)])
    (unless (and n (exact? n) (integer? n) (>= n 0))
      (error 'hex->flonum "bad hex" hex))
    (cond
      [(= (string-length hex) 16)
       (bytevector-u64-set! b 0 n (endianness little))
       (bytevector-ieee-double-ref b 0 (endianness little))]
      [(= (string-length hex) 8)
       (bytevector-u32-set! b 0 n (endianness little))
       (bytevector-ieee-single-ref b 0 (endianness little))]
      [else (error 'hex->flonum "not 8 or 16 digits" hex)])))

;; The raw bits of flonum x in n hex digits (16 or 8), lower case.
(define (flonum->hex x n)
  (let ([b (make-bytevector 8)])
    (cond
      [(= n 16) (bytevector-ieee-double-set! b 0 x (endianness little))]
      [(= n 8) (bytevector-ieee-single-set! b 0 x (endianness little))]
      [else (error 'flonum->hex "not 8 or 16 digits" n)])
    (let ([h (string-downcase
              (number->string
               (if (= n 16)
                   (bytevector-u64-ref b 0 (endianness little))
                   (bytevector-u32-ref b 0 (endianness little)))
               16))])
      (string-append (make-string (- n (string-length h)) #\0) h))))

;; Does tok start with prefix?
(define (prefixed? tok prefix)
  (and (>= (string-length tok) (string-length prefix))
       (string=? (substring tok 0 (string-length prefix)) prefix)))

;; A token of Oracle.hs as a value. Decimal is an exact integer: Int#,
;; Word#, Char# (the code point), IntN#, WordN#. d:HEX16 is a Double#
;; and f:HEX8 a Float#, by their raw bits. A new token kind is a new
;; case here and in value->token.
(define (token->value tok)
  (cond
    [(and (prefixed? tok "d:") (= (string-length tok) 18))
     (hex->flonum (substring tok 2 18))]
    [(and (prefixed? tok "f:") (= (string-length tok) 10))
     (hex->flonum (substring tok 2 10))]
    [else
     (let ([n (string->number tok 10)])
       (if (and n (exact? n) (integer? n))
           n
           (error 'token->value "unknown token" tok)))]))

;; Our value v as a token of the kind of want, GHC's token. All NaNs
;; are d:nan (f:nan): their bits are not promised. A Float# must hold
;; a binary32 value.
(define (value->token v want)
  (cond
    [(prefixed? want "d:")
     (cond
       [(not (flonum? v)) (format "not a flonum: ~s" v)]
       [(nan? v) "d:nan"]
       [else (string-append "d:" (flonum->hex v 16))])]
    [(prefixed? want "f:")
     (cond
       [(not (flonum? v)) (format "not a flonum: ~s" v)]
       [(nan? v) "f:nan"]
       [(not (fl= v (flsingle v))) (format "not binary32: ~s" v)]
       [else (string-append "f:" (flonum->hex v 8))])]
    [(string=? want "_") "_"]
    [(and (integer? v) (exact? v)) (number->string v)]
    [else (format "not an exact integer: ~s" v)]))

;;; Memory

;; P, the pattern of Oracle.hs. Its first line must match.
(define pattern-hex
  "00017f80fffe41e9000000000000f83f0000c03f00000080ffffffffffffff7f")

;; The bytes of hex, two digits each.
(define (hex->bytes hex)
  (u8-list->bytevector
   (map (lambda (i) (string->number (substring hex (* 2 i) (+ (* 2 i) 2)) 16))
        (iota (quotient (string-length hex) 2)))))

;; bv as hex, two lower case digits a byte.
(define (bytes->hex bv)
  (apply string-append
         (map (lambda (b)
                (let ([h (number->string b 16)])
                  (string-downcase (if (< b 16) (string-append "0" h) h))))
              (bytevector->u8-list bv))))

(define pattern (hex->bytes pattern-hex))

;; Q: P with every byte complemented. Oracle.hs's second line must
;; match.
(define patternq
  (u8-list->bytevector (map (lambda (b) (- 255 b)) (bytevector->u8-list pattern))))

;; The literal P: what codegen would make of Oracle.hs's "..."#.
(define pattern-literal (make-string-literal pattern))

;;; Running GHC

;; The text of a condition, or of any other raised value.
(define (raised->text e)
  (if (condition? e)
      (call-with-string-output-port (lambda (p) (display-condition e p)))
      (format "~s" e)))

(define version-file (string-append dir "/ghc-version.txt"))

;; GHC's version, as text, or #f when GHC doesn't run.
(define (ghc-version)
  (system (string-append "mkdir -p " dir "/tmp"))
  (if (= 0 (system (string-append (ghc-bin) " --numeric-version >" version-file
                                  " 2>/dev/null")))
      (let ([text (slurp-or-empty version-file)])
        (if (and (> (string-length text) 0)
                 (char=? (string-ref text (- (string-length text) 1)) #\newline))
            (substring text 0 (- (string-length text) 1))
            text))
      #f))

;; The oracle's results are GHC 9.14.1's (the pinned version).
(define wanted-version "9.14.1")

;; Builds the oracle. GHC skips the build when it is up to date.
(define (build-oracle!)
  (system (string-append (ghc-bin) " -package-env - -O0 -v0 -Wall"
                     " -tmpdir " dir "/tmp -outputdir " dir "/obj -o " dir "/oracle"
                     " tests/run/oracle/Oracle.hs >" dir "/ghc.log 2>&1")))

;; The lines of a file.
(define (file-lines path)
  (call-with-input-file path
    (lambda (p)
      (let loop ([acc '()])
        (let ([line (get-line p)])
          (if (eof-object? line) (reverse acc) (loop (cons line acc))))))))

;;; Comparing

(define env (apply environment libraries))

;; The procedure named sym, or #f.
(define (lookup-symbol sym)
  (let ([v (guard (e [else #f]) (eval sym env))])
    (and (procedure? v) v)))

;; The procedure named by occ, or #f.
(define (lookup occ) (lookup-symbol (occ->symbol occ)))

;; Our result tokens for args, in the kinds of want. _ is any one
;; value.
(define (our-tokens proc args want)
  (guard (e [else (list (string-append "raised: " (raised->text e)))])
    (let ([vs (call-with-values (lambda () (apply proc args)) list)])
      (if (= (length vs) (length want))
          (map value->token vs want)
          (list (format "~a values: ~s" (length vs) vs))))))

;; A buffer token split at its +: the base (A, Aq, B, Bq, =A, =B) and
;; N (0 if there is no +).
(define (split-plus tok)
  (let loop ([i 0])
    (cond
      [(= i (string-length tok)) (values tok 0)]
      [(char=? (string-ref tok i) #\+)
       (let ([n (string->number (substring tok (+ i 1) (string-length tok)) 10)])
         (unless (and n (exact? n) (integer? n))
           (error 'split-plus "bad offset" tok))
         (values (substring tok 0 i) n))]
      [else (loop (+ i 1))])))

;; Is tok a buffer token: does it start with A, B or =?
(define (buffer-token? tok)
  (and (> (string-length tok) 0)
       (memv (string-ref tok 0) '(#\A #\B #\=))
       #t))

;; A fresh pinned copy of bytes.
(define (pinned-copy bytes)
  (let ([b (make-pinned-bytevector 32)])
    (bytevector-copy! bytes 0 b 0 32)
    b))

;; #f when proc on args (tokens) gives want, else (args want ours).
;; Each A, Aq, B or Bq arg is a fresh buffer, and ours then ends with
;; one x: per fresh buffer, in arg order, the buffer after the call.
;; The buffers are used after the call, so they are alive during it.
(define (mismatch proc args want)
  (let loop ([toks args] [vals '()] [fresh '()] [last-a #f] [last-b #f])
    (if (null? toks)
        (let* ([want-vals (filter (lambda (tok) (not (prefixed? tok "x:"))) want)]
               [ours (our-tokens proc (reverse vals) want-vals)]
               [ours (append ours
                             (map (lambda (b) (string-append "x:" (bytes->hex b)))
                                  (reverse fresh)))])
          (if (equal? ours want) #f (list args want ours)))
        (let ([tok (car toks)] [rest (cdr toks)])
          (cond
            [(string=? tok "L")
             (loop rest (cons (string-literal-address pattern-literal) vals) fresh
                   last-a last-b)]
            [(buffer-token? tok)
             (let-values ([(base n) (split-plus tok)])
               (cond
                 [(memp (lambda (x) (string=? x base)) '("A" "Aq"))
                  (let ([b (pinned-copy (if (string=? base "A") pattern patternq))])
                    (loop rest (cons (+ (pinned-bytevector-address b) n) vals)
                          (cons b fresh) b last-b))]
                 [(and (memp (lambda (x) (string=? x base)) '("B" "Bq")) (= n 0))
                  (let ([b (bytevector-copy (if (string=? base "B") pattern patternq))])
                    (loop rest (cons b vals) (cons b fresh) last-a b))]
                 [(and (string=? base "=A") last-a)
                  (loop rest (cons (+ (pinned-bytevector-address last-a) n) vals) fresh
                        last-a last-b)]
                 [(and (string=? base "=B") last-b (= n 0))
                  (loop rest (cons last-b vals) fresh last-a last-b)]
                 [else (error 'mismatch "bad buffer token" tok)]))]
            [else (loop rest (cons (token->value tok) vals) fresh last-a last-b)])))))

;; The Float# libm ops. Ours round libm's double result once, GHC
;; calls libm's float functions (expf, ...), which are not always
;; correctly rounded. So they may differ by 1 ulp (Note [Float#] in
;; primops-float.sls). The list stays whole: another glibc may differ
;; on other ops.
(define one-ulp-occs
  '("expFloat#" "logFloat#" "sinFloat#" "cosFloat#" "tanFloat#" "asinFloat#"
    "acosFloat#" "atanFloat#" "sinhFloat#" "coshFloat#" "tanhFloat#" "asinhFloat#"
    "acoshFloat#" "atanhFloat#" "expm1Float#" "log1pFloat#" "powerFloat#"))

;; Are tokens a and b two finite f:HEX8 floats of the same sign whose
;; bits differ by 1?
(define (one-ulp? a b)
  (and (prefixed? a "f:") (prefixed? b "f:")
       (= (string-length a) 10) (= (string-length b) 10)
       (let ([x (string->number (substring a 2 10) 16)]
             [y (string->number (substring b 2 10) 16)])
         (and x y
              (not (= (logand x #x7fffffff) #x7f800000))
              (not (= (logand y #x7fffffff) #x7f800000))
              (= (logand x #x80000000) (logand y #x80000000))
              (= 1 (abs (- x y)))))))

;; Is mismatch m (args want ours) of occ within the 1-ulp tolerance?
(define (tolerated? occ m)
  (let ([want (cadr m)] [ours (caddr m)])
    (and (memp (lambda (o) (string=? o occ)) one-ulp-occs)
         (= (length want) (length ours))
         (for-all (lambda (w o) (or (string=? w o) (one-ulp? w o))) want ours))))

;; The mismatch of one line of Oracle.hs, or #f. A tolerated line
;; gives #f.
(define (line-mismatch line)
  (let* ([fields (split-tabs line)] [occ (car fields)])
    (let-values ([(args want) (split-at-= (cdr fields))])
      (let ([m (mismatch (lookup occ) args want)])
        (and m (not (tolerated? occ m)) m)))))

;; One primop's lines: the count and the mismatches (newest first).
(define-record-type tally
  (fields (mutable count) (mutable bad))
  (sealed #t))

;; The fields before "=" and after it.
(define (split-at-= fields)
  (let loop ([fs fields] [before '()])
    (cond
      [(null? fs) (values (reverse before) '())]
      [(string=? (car fs) "=") (values (reverse before) (cdr fs))]
      [else (loop (cdr fs) (cons (car fs) before))])))

;; At most this many lines may pass by the 1-ulp rule. With glibc
;; 2.42 there is 1. A wrong rounding in one of these ops would make
;; about half of its lines 1 ulp off, and this catches it.
(define max-tolerated 5)

;; Checks every line of the oracle's output. Prints the count of
;; tolerated lines, and fails if it is above max-tolerated.
(define (compare! lines)
  (let ([tallies (make-hashtable string-hash string=?)]
        [procs (make-hashtable string-hash string=?)]
        [order '()]
        [tolerated 0])
    (for-each
     (lambda (line)
       (let ([fields (split-tabs line)])
         (let-values ([(args want) (split-at-= (cdr fields))])
           (let* ([occ (car fields)]
                  [t (or (hashtable-ref tallies occ #f)
                         (let ([t (make-tally 0 '())])
                           (hashtable-set! tallies occ t)
                           (hashtable-set! procs occ (lookup occ))
                           (set! order (cons occ order))
                           t))]
                  [proc (hashtable-ref procs occ #f)])
             (tally-count-set! t (+ (tally-count t) 1))
             (when proc
               (let ([m (mismatch proc args want)])
                 (when m
                   (if (tolerated? occ m)
                       (set! tolerated (+ tolerated 1))
                       (tally-bad-set! t (cons m (tally-bad t)))))))))))
     lines)
    (printf "rt-primops-oracle: ~a Float# lines within 1 ulp of GHC\n" tolerated)
    (check! (format "oracle: at most ~a Float# lines within 1 ulp (~a)" max-tolerated
                    tolerated)
            (<= tolerated max-tolerated))
    (let ([occs (reverse order)])
      (for-each
       (lambda (occ)
         (let* ([t (hashtable-ref tallies occ #f)]
                [bad (reverse (tally-bad t))])
           (check! (format "oracle: ~a: ~a lines" occ (tally-count t)) (null? bad))
           (for-each
            (lambda (b)
              (printf "  ~a ~s: GHC ~s, ours ~s\n" occ (car b) (cadr b) (caddr b)))
            (if (> (length bad) 20) (list-head bad 20) bad))))
       occs)
      (check-equal! "oracle: every occ is an export" '()
                    (filter (lambda (occ) (not (hashtable-ref procs occ #f))) occs))
      (check-equal! "oracle: every unoracled name is an export" '()
                    (filter (lambda (s) (not (procedure? (lookup-symbol s)))) unoracled))
      (let ([seen (map occ->symbol occs)])
        (check-equal! "oracle: every export is in the output" '()
                      (filter (lambda (s) (not (or (memq s seen) (memq s unoracled))))
                              (apply append
                                     (map (lambda (lib)
                                            (environment-symbols (environment lib)))
                                          libraries)))))
      (length occs))))

;;; Main

;; The comparison can fail.
(check! "oracle: a right line passes" (not (line-mismatch "+#\t1\t2\t=\t3")))
(check! "oracle: a wrong result is caught"
        (pair? (line-mismatch "+#\t1\t2\t=\t4")))
(check! "oracle: a wrong count of values is caught"
        (pair? (line-mismatch "quotRemInt#\t7\t2\t=\t3")))
(check! "oracle: a raise is caught" (pair? (line-mismatch "quotInt#\t7\t0\t=\t0")))
(check! "oracle: a bad token raises"
        (guard (e [else #t]) (line-mismatch "+#\t1\td:0\t=\t1") #f))
(check! "oracle: a right double line passes"
        (not (line-mismatch
              "+##\td:3ff0000000000000\td:3ff0000000000000\t=\td:4000000000000000")))
(check! "oracle: a wrong double is caught"
        (pair? (line-mismatch
                "+##\td:3ff0000000000000\td:3ff0000000000000\t=\td:4000000000000001")))
(check! "oracle: -0.0 is not 0.0"
        (pair? (line-mismatch
                "negateDouble#\td:0000000000000000\t=\td:0000000000000000")))
(check! "oracle: a right float line passes"
        (not (line-mismatch "plusFloat#\tf:3f800000\tf:3f800000\t=\tf:40000000")))
(check-equal! "oracle: any NaN is d:nan" "d:nan" (value->token (fl/ 0.0 0.0) "d:nan"))
(check-equal! "oracle: +nan.0 is d:nan" "d:nan" (value->token +nan.0 "d:nan"))
(check! "oracle: a float that is not binary32 is caught"
        (not (string=? "f:3dcccccd" (value->token 0.1 "f:3dcccccd"))))
(check-equal! "oracle: a binary32 float" "f:3dcccccd"
              (value->token (flsingle 0.1) "f:3dcccccd"))
(check! "oracle: a Float# libm op passes at 1 ulp"
        (not (line-mismatch "expFloat#\tf:3f800000\t=\tf:402df855")))
(check! "oracle: a Float# libm op at 2 ulps is caught"
        (pair? (line-mismatch "expFloat#\tf:3f800000\t=\tf:402df856")))
(check! "oracle: plusFloat# at 1 ulp is caught"
        (pair? (line-mismatch "plusFloat#\tf:3f800000\tf:3f800000\t=\tf:40000001")))
(check! "oracle: inf against the largest float is caught"
        (pair? (line-mismatch "expFloat#\tf:42b20000\t=\tf:7f7fffff")))
(check! "oracle: an rts: line passes"
        (not (line-mismatch "rts:rintDouble\td:4004000000000000\t=\td:4000000000000000")))
(check! "oracle: a wrong rts: line is caught"
        (pair? (line-mismatch
                "rts:rintDouble\td:4004000000000000\t=\td:4008000000000000")))
(check-equal! "oracle: P round trips" pattern-hex (bytes->hex pattern))
(check! "oracle: a right literal line passes"
        (not (line-mismatch "indexCharOffAddr#\tL\t6\t=\t65")))
(check! "oracle: the literal's NUL"
        (not (line-mismatch "indexCharOffAddr#\tL\t32\t=\t0")))
(check! "oracle: a right write line passes"
        (not (line-mismatch
              (string-append "writeCharArray#\tB\t0\t65\t=\t_\tx:41"
                             (substring pattern-hex 2 64)))))
(check! "oracle: a wrong buffer is caught"
        (pair? (line-mismatch
                (string-append "writeCharArray#\tB\t0\t65\t=\t_\tx:" pattern-hex))))
(check! "oracle: an A write shows in x:"
        (not (line-mismatch
              (string-append "writeWord8OffAddr#\tA\t1\t255\t=\t_\tx:00ff"
                             (substring pattern-hex 4 64)))))
(check! "oracle: an unaligned B line passes"
        (not (line-mismatch
              (string-append "indexWord8ArrayAsInt16#\tB\t3\t=\t-128\tx:" pattern-hex))))
(check! "oracle: an unaligned L line passes"
        (not (line-mismatch "indexWord8OffAddrAsWord16#\tL\t1\t=\t32513")))
(check! "oracle: a wrong write is caught"
        (pair? (line-mismatch
                (string-append "writeWord8OffAddr#\tA\t1\t1\t=\t_\tx:00ff"
                               (substring pattern-hex 4 64)))))

;; The hex of bytes with the bytes at i replaced by new (a list).
(define (hex-with bytes i new)
  (let ([b (bytevector-copy bytes)])
    (for-each (lambda (k v) (bytevector-u8-set! b (+ i k) v)) (iota (length new)) new)
    (bytes->hex b)))

(check-equal! "oracle: Q is P complemented"
              "fffe807f0001be16ffffffffffff07c0ffff3fc0ffffff7f0000000000000080"
              (bytes->hex patternq))
(check! "oracle: a right two-buffer copy line passes"
        (not (line-mismatch
              (string-append "copyByteArray#\tB\t1\tBq\t0\t2\t=\t_\tx:" pattern-hex
                             "\tx:" (hex-with patternq 0 '(#x01 #x7f))))))
(check! "oracle: a wrong second x: is caught"
        (pair? (line-mismatch
                (string-append "copyByteArray#\tB\t1\tBq\t0\t2\t=\t_\tx:" pattern-hex
                               "\tx:" (bytes->hex patternq)))))
(check! "oracle: an =B overlap line passes"
        (not (line-mismatch
              (string-append "copyMutableByteArray#\tB\t0\t=B\t1\t2\t=\t_\tx:"
                             (hex-with pattern 1 '(#x00 #x01))))))
(check! "oracle: an A+3 line passes"
        (not (line-mismatch
              (string-append "setAddrRange#\tA+3\t1\t65\t=\t_\tx:"
                             (hex-with pattern 3 '(#x41))))))
(check! "oracle: an =A+N line passes"
        (not (line-mismatch
              (string-append "copyAddrToAddr#\tA+0\t=A+1\t2\t=\t_\tx:"
                             (hex-with pattern 1 '(#x00 #x01))))))
(check! "oracle: a compare line with -1 passes"
        (not (line-mismatch
              (string-append "compareByteArrays#\tB\t2\t=B\t3\t1\t=\t-1\tx:"
                             pattern-hex))))
(check! "oracle: a compare line with -127 is caught"
        (pair? (line-mismatch
                (string-append "compareByteArrays#\tB\t2\t=B\t3\t1\t=\t-127\tx:"
                               pattern-hex))))

(define version (ghc-version))

(cond
  [(not version)
   (printf "rt-primops-oracle: skipped (no GHC: ~a)\n" (ghc-bin))]
  [(not (string=? version wanted-version))
   (printf "rt-primops-oracle: skipped (GHC ~a, not ~a: ~a)\n"
           version wanted-version (ghc-bin))]
  [else
   (printf "rt-primops-oracle: ghc ~a\n" version)
   (let* ([t0 (real-time)]
          [built (build-oracle!)])
     (check-equal! "oracle: GHC builds Oracle.hs" 0 built)
     (cond
       [(not (= built 0))
        (display (slurp-or-empty (string-append dir "/ghc.log")))]
       [else
        (let ([ran (system (string-append dir "/oracle >" dir "/oracle.txt"))])
          (check-equal! "oracle: runs" 0 ran)
          (when (= ran 0)
            (let* ([t1 (real-time)]
                   [all (file-lines (string-append dir "/oracle.txt"))]
                   [lines (filter (lambda (l)
                                    (not (or (prefixed? l "pattern\t")
                                             (prefixed? l "patternq\t"))))
                                  all)])
              (check-equal! "oracle: GHC's P is ours"
                            (list (string-append "pattern\t" pattern-hex))
                            (filter (lambda (l) (prefixed? l "pattern\t")) all))
              (check-equal! "oracle: GHC's Q is ours"
                            (list (string-append "patternq\t" (bytes->hex patternq)))
                            (filter (lambda (l) (prefixed? l "patternq\t")) all))
              (let ([n (compare! lines)])
                (check! "oracle: 300 lines or more" (>= (length lines) 300))
                (printf "rt-primops-oracle: ~a lines, ~a primops, GHC ~a ms, ~a"
                        (length lines) n (- t1 t0)
                        (format "compare ~a ms\n" (- (real-time) t1)))))))]))])
