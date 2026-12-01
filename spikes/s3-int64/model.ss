;;; The inputs and the expected values of spike S3 (S06.T02). bench.ss
;;; loads it. Plain Scheme, with exact integers, so it can't share a
;;; bug with the runtime's primops.
;;;
;;; - inputs: the arrays the loops read (bytevectors of 64-bit words,
;;;   native endian), made from a splitmix64 stream.
;;; - models: each loop of kernels/src in Scheme, on the same values.
;;;   Two models of Int#/Word#:
;;;     exact  64-bit wrap, as GHC (the base, guarded and base-score
;;;            rows must give this);
;;;     fx     61-bit wrap, as the fx variant computes (Chez fixnums).
;;;            On the fast kernels it gives the same values as exact
;;;            (the inputs fit a fixnum); on the slow ones it is
;;;            another function.
;;; - the slow share: in exact mode each op counts the calls where an
;;;   argument or the raw result (before the wrap) is not a fixnum,
;;;   i.e. where Chez's inline fixnum path can't be used. Loads and
;;;   the two identity conversions (intToInt64#, word64ToWord#) are
;;;   not counted.
;;; - the float models: flsingle after each op (Float#), or none
;;;   (Double#).
;;; - (model-self-test!): the test vectors of mix64 and fnvI.
;;;
;;; The loops start at i = 0. Arrays have len elements, a power of 2,
;;; and the loops read element i & (len - 1).

;;; Numbers

(define two60 (expt 2 60))
(define two61 (expt 2 61))
(define two63 (expt 2 63))
(define two64 (expt 2 64))
(define int-max (- two63 1))

(define (wrap-i r) (- (mod (+ r two63) two64) two63))
(define (wrap-w r) (mod r two64))
;; 61-bit wrap, as fx+/wraparound.
(define (s61 r) (- (mod (+ r two60) two61) two60))

;;; The op layer

;; #f: exact model; #t: fx model.
(define fx-mode? #f)
;; The counts of the exact model: ops, and ops off the fixnum path.
(define op-count 0)
(define slow-count 0)

(define (reset-counts!)
  (set! op-count 0)
  (set! slow-count 0))

;; Counts one op with raw result r and args.
(define (note! r . args)
  (set! op-count (+ op-count 1))
  (unless (and (fixnum? r) (for-all fixnum? args))
    (set! slow-count (+ slow-count 1))))

;; An op with a wrap: f gives the raw result.
(define (int-op f)
  (lambda (a b)
    (if fx-mode?
        (s61 (f a b))
        (let ([r (f a b)]) (note! r a b) (wrap-i r)))))

(define (word-op f)
  (lambda (a b)
    (if fx-mode?
        (s61 (f a b))
        (let ([r (f a b)]) (note! r a b) (wrap-w r)))))

;; A comparison: 1 or 0. In fx mode Word# compares signed, as fx<.
(define (cmp-op pred)
  (lambda (a b)
    (unless fx-mode? (note! 0 a b))
    (if (pred a b) 1 0)))

(define i+ (int-op +))
(define i- (int-op -))
(define i* (int-op *))
(define iquot (int-op quotient))
(define irem (int-op remainder))
(define iand (int-op logand))
(define ior (int-op logior))
(define ixor (int-op logxor))
(define (inot a)
  (if fx-mode? (lognot a) (let ([r (lognot a)]) (note! r a) r)))
(define i= (cmp-op =))
(define i/= (cmp-op (lambda (a b) (not (= a b)))))
(define i< (cmp-op <))
(define i<= (cmp-op <=))
(define i> (cmp-op >))
(define i>= (cmp-op >=))

;; Shifts by n in [0, 64) (the kernels' counts are constants).
(define ishl (int-op (lambda (a n) (ash a n))))
(define ishra (int-op (lambda (a n) (ash a (- n)))))
(define (ishrl a n)
  (if fx-mode?
      (s61 (ash (mod a two61) (- n)))
      (let* ([r (ash (mod a two64) (- n))])
        (note! r a n)
        (if (> r int-max) (- r two64) r))))

(define w+ (word-op +))
(define w- (word-op -))
(define w* (word-op *))
(define wquot (word-op quotient))
(define wrem (word-op remainder))
(define wand (word-op logand))
(define wor (word-op logior))
(define wxor (word-op logxor))
(define (wnot a)
  (if fx-mode? (lognot a) (let ([r (- (- two64 1) a)]) (note! r a) r)))
(define wshl (word-op (lambda (a n) (ash a n))))
(define (wshrl a n)
  (if fx-mode?
      (s61 (ash (mod a two61) (- n)))
      (let ([r (ash a (- n))]) (note! r a n) r)))
(define w>= (cmp-op >=))
(define w<= (cmp-op <=))

;; Conversions. word2Int# and int64ToWord64# test the sign: counted.
(define (word->int a)
  (if fx-mode?
      a
      (let ([r (if (> a int-max) (- a two64) a)])
        (note! r a)
        r)))
(define (int->word a)
  (if fx-mode?
      a
      (let ([r (if (< a 0) (+ a two64) a)])
        (note! r a)
        r)))

;; A literal, as the fx variant has it.
(define (lit v) (if fx-mode? (s61 v) v))

;; Element i & (len - 1) of the vector v (the input, as exact values):
;; an Int# load, or a Word#/Word64# load (fx: the low 61 bits, as the
;; fx variant's two u32 loads).
(define (load-i v i) (vector-ref v (logand i (- (vector-length v) 1))))
(define (load-w v i)
  (let ([x (load-i v i)])
    (if fx-mode? (s61 x) x)))

;;; Inputs

(define golden #x9e3779b97f4a7c15)

;; VGen's mix64 and rnd, exact.
(define (mix64 z0)
  (let* ([z1 (mod (* (logxor z0 (ash z0 -30)) #xbf58476d1ce4e5b9) two64)]
         [z2 (mod (* (logxor z1 (ash z1 -27)) #x94d049bb133111eb) two64)])
    (logxor z2 (ash z2 -31))))
(define (rnd s i) (mix64 (mod (+ s (* (+ i 1) golden)) two64)))

;; The length of every input array.
(define input-len 4096)
(define input-mask (- input-len 1))
;; Keys of the treejoin trees.
(define tj-keys 4096)

;; A vector of n values (f i).
(define (make-values n f)
  (let ([v (make-vector n 0)])
    (do ([i 0 (+ i 1)]) ((= i n) v) (vector-set! v i (f i)))))

;; A random permutation of the vector v (Fisher-Yates, seed s).
(define (shuffle v s)
  (let ([v (vector-copy v)])
    (do ([i (- (vector-length v) 1) (- i 1)]) ((<= i 0) v)
      (let* ([j (mod (rnd s i) (+ i 1))] [t (vector-ref v i)])
        (vector-set! v i (vector-ref v j))
        (vector-set! v j t)))))

;; The bytes of the UTF-8 form of code point c.
(define (utf8-bytes c)
  (cond
    [(< c #x80) (list c)]
    [(< c #x800) (list (logior #xc0 (ash c -6)) (logior #x80 (logand c #x3f)))]
    [(< c #x10000)
     (list (logior #xe0 (ash c -12)) (logior #x80 (logand (ash c -6) #x3f))
           (logior #x80 (logand c #x3f)))]
    [else
     (list (logior #xf0 (ash c -18)) (logior #x80 (logand (ash c -12) #x3f))
           (logior #x80 (logand (ash c -6) #x3f)) (logior #x80 (logand c #x3f)))]))

;; n words made of bytes: (byte k) gives byte k, little endian (word
;; i holds bytes 8i ... 8i + 7, the lowest first).
(define (words-of-bytes n byte)
  (make-values n (lambda (i)
                   (let loop ([k 7] [w 0])
                     (if (< k 0) w (loop (- k 1) (+ (* w 256) (byte (+ (* 8 i) k)))))))))

;; A random UTF-8 text of at least m bytes, as a vector: half ASCII,
;; then 2-, 3- and 4-byte chars (25%, 15%, 10%).
(define (utf8-text m)
  (let loop ([i 0] [acc '()] [len 0])
    (if (>= len m)
        (list->vector (reverse acc))
        (let* ([r (rnd 21 i)]
               [k (mod r 100)]
               [x (ash r -8)]
               [c (cond
                    [(< k 50) (+ #x20 (mod x 95))]
                    [(< k 75) (+ #x80 (mod x (- #x800 #x80)))]
                    [(< k 90) (+ #x800 (mod x (- #xd800 #x800)))]
                    [else (+ #x10000 (mod x (- #x110000 #x10000)))])]
               [bs (utf8-bytes c)])
          (loop (+ i 1) (append (reverse bs) acc) (+ len (length bs)))))))

;; Signed value with |v| in [2^61, 2^62), sign from bit 0 of r.
(define (big-int r)
  (let ([m (+ two61 (mod (ash r -1) two61))])
    (if (odd? r) (- m) m)))

(define wide-keys
  (make-values tj-keys (lambda (i) (- (rnd 4 i) two63))))

;; input-len values (f i), as a thunk.
(define (values-of f) (lambda () (make-values input-len f)))

;; input-len words of bytes (byte k), as a thunk.
(define (words-of byte) (lambda () (words-of-bytes input-len byte)))

;; The inputs: name -> thunk giving the vector of values.
(define input-table
  `(("knights-seq" . ,(values-of (lambda (i) (mod i 64))))
    ("knights-rand" . ,(values-of (lambda (i) (mod (rnd 1 i) 64))))
    ("tj-build" . ,(lambda () (shuffle (make-values tj-keys (lambda (i) i)) 2)))
    ("tj-seq" . ,(values-of (lambda (i) (mod i tj-keys))))
    ("tj-rand" . ,(values-of (lambda (i) (mod (rnd 3 i) tj-keys))))
    ("tj-build-wide" . ,(lambda () wide-keys))
    ("tj-wide" . ,(values-of (lambda (i) (vector-ref wide-keys (mod (rnd 5 i) tj-keys)))))
    ("ins-rand" . ,(values-of (lambda (i) (mod (rnd 6 i) (expt 2 20)))))
    ("fnv-small" . ,(values-of (lambda (i) (mod (rnd 7 i) 1000))))
    ("fnv-neg" . ,(values-of (lambda (i) (- -1 (mod (rnd 8 i) 1000)))))
    ("swar-ascii" . ,(words-of (lambda (k) (+ #x20 (mod (rnd 9 k) 95)))))
    ("swar-utf8" . ,(lambda ()
                      (let ([t (utf8-text (* 8 input-len))])
                        (words-of-bytes input-len (lambda (k) (vector-ref t k))))))
    ("swar-low" . ,(words-of (lambda (k) (mod (rnd 10 k) 16))))
    ("op-fix" . ,(values-of (lambda (i) (+ 1024 (mod (rnd 11 i) (- (expt 2 20) 1024))))))
    ("op-big" . ,(values-of (lambda (i) (big-int (rnd 12 i)))))
    ("op-big-w" . ,(values-of (lambda (i) (+ two63 (mod (rnd 13 i) two63)))))))

(define input-cache '())

;; The values of input name (a vector). Fills the cache.
(define (input-values! name)
  (cond
    [(assp (lambda (k) (string=? k name)) input-cache) => cdr]
    [else
     (let ([p (assp (lambda (k) (string=? k name)) input-table)])
       (unless p (error 'input-values! "unknown input" name))
       (let ([v ((cdr p))])
         (set! input-cache (cons (cons name v) input-cache))
         v))]))

;; The bytevector of a vector of values (64-bit words, native endian;
;; a negative value is stored as its two's complement).
(define (values->bytevector v)
  (let ([b (make-bytevector (* 8 (vector-length v)))])
    (do ([i 0 (+ i 1)]) ((= i (vector-length v)) b)
      (bytevector-u64-native-set! b (* 8 i) (mod (vector-ref v i) two64)))))

;;; Periodic sums

;; The sum of (f (vector-ref v (i & mask))) for i in [0, n). f is
;; called once per element; op-count and slow-count grow by the counts
;; of the n steps (the per-element counts, scaled as the sum is).
(define (periodic-sum! v n f)
  (let* ([len (vector-length v)]
         [parts (make-vector len #f)]
         [o0 op-count]
         [s0 slow-count])
    (do ([j 0 (+ j 1)]) ((= j len))
      (let ([o1 op-count] [s1 slow-count])
        (let ([x (f (vector-ref v j))])
          (vector-set! parts j (list x (- op-count o1) (- slow-count s1))))))
    (let* ([sum-of (lambda (k m)
                     (let loop ([j 0] [acc 0])
                       (if (= j m)
                           acc
                           (loop (+ j 1) (+ acc (list-ref (vector-ref parts j) k))))))]
           [q (quotient n len)]
           [r (remainder n len)]
           [total (lambda (k) (+ (* q (sum-of k len)) (sum-of k r)))])
      (set! op-count (+ o0 (total 1)))
      (set! slow-count (+ s0 (total 2)))
      (total 0))))

;;; Fast kernels

(define visited '(1 11 18 28 35 45 52 62 7 21))

(define (not-elem x)
  (let loop ([xs visited])
    (cond
      [(null? xs) 1]
      [(= (i= x (car xs)) 1) 0]
      [else (loop (cdr xs))])))

;; Counts k ops on fixnums (a loop's own ops: n - 1, i + 1, i & mask,
;; acc + x), so the slow share is over all the ops of a step.
(define (loop-ops! k)
  (unless fx-mode?
    (do ([j 0 (+ j 1)]) ((= j k)) (note! 0))))

;; k1 + k2 + ... (7 adds for 8 moves, as the Core).
(define (sum-with add ks)
  (fold-left add (car ks) (cdr ks)))

(define knight-moves
  '((- 1 - 2) (+ 1 - 2) (- 1 + 2) (+ 1 + 2) (- 2 - 1) (- 2 + 1) (+ 2 - 1) (+ 2 + 1)))

;; One knights step on tile t, board size s (Int#): the free moves.
;; With arith?, the sum of the tileIndex of the moves on the board.
(define (knights-step arith? t s)
  (let* ([yn (i< s 0)]
         [c0 (iand (i< t 0) (inot yn))]
         [c1 (iand (i> t 0) yn)]
         [q (i- (iquot (i+ t (i- c0 c1)) s) (ior c0 c1))]
         [r (irem t s)]
         [sm (i- 0 (iand (ior c0 c1) (i/= r 0)))]
         [m (i+ r (iand sm s))]
         [x (i+ q 1)]
         [y (i+ m 1)])
    (sum-with i+
      (map-in-order
       (lambda (mv)
         (let ([x2 ((if (eq? (car mv) '+) i+ i-) x (cadr mv))]
               [y2 ((if (eq? (caddr mv) '+) i+ i-) y (cadddr mv))])
           (if (and (= (i>= x2 1) 1) (= (i<= x2 s) 1) (= (i>= y2 1) 1) (= (i<= y2 s) 1))
               (let ([tile (i+ (i* (i- x2 1) s) y2)])
                 (if arith? tile (not-elem tile)))
               0)))
       knight-moves))))

;; The same in Word#.
(define (knights-w-step t s)
  (let* ([x (w+ (wquot t s) (lit 1))]
         [y (w+ (wrem t s) (lit 1))])
    (sum-with i+
      (map-in-order
       (lambda (mv)
         (let ([x2 ((if (eq? (car mv) '+) w+ w-) x (lit (cadr mv)))]
               [y2 ((if (eq? (caddr mv) '+) w+ w-) y (lit (cadddr mv)))])
           (if (and (= (w>= x2 (lit 1)) 1) (= (w<= x2 s) 1)
                    (= (w>= y2 (lit 1)) 1) (= (w<= y2 s) 1))
               (not-elem (word->int (w+ (w* (w- x2 (lit 1)) s) y2)))
               0)))
       knight-moves))))

;; map, in order (the counts and the ops' order follow the Core's).
(define (map-in-order f xs)
  (let loop ([xs xs] [acc '()])
    (if (null? xs) (reverse acc) (loop (cdr xs) (cons (f (car xs)) acc)))))

;; The treejoin tree: #(node k l r), #(leaf k v) or 'empty.
(define (insert-t k e t)
  (cond
    [(eq? t 'empty) (vector 'leaf k e)]
    [(eq? (vector-ref t 0) 'node)
     (let ([k2 (vector-ref t 1)] [l (vector-ref t 2)] [r (vector-ref t 3)])
       (if (= (i<= k k2) 1)
           (vector 'node k2 (insert-t k e l) r)
           (vector 'node k2 l (insert-t k e r))))]
    [(= (i< k (vector-ref t 1)) 1) (vector 'node k (vector 'leaf k e) t)]
    [(= (i> k (vector-ref t 1)) 1) (vector 'node (vector-ref t 1) t (vector 'leaf k e))]
    [else (vector 'leaf k e)]))

(define (lookup-t k t)
  (cond
    [(eq? t 'empty) 0]
    [(eq? (vector-ref t 0) 'node)
     (lookup-t k (if (= (i<= k (vector-ref t 1)) 1) (vector-ref t 2) (vector-ref t 3)))]
    [(= (i= k (vector-ref t 1)) 1) (vector-ref t 2)]
    [else 0]))

(define (walk t p)
  (cond
    [(eq? t 'empty) 0]
    [(eq? (vector-ref t 0) 'node)
     (i+ (walk (vector-ref t 2) (iand (i+ (i* p 2) 1) 1048575))
         (walk (vector-ref t 3) (iand (i+ (i* p 2) 2) 1048575)))]
    [else (ixor (vector-ref t 2) p)]))

;; The tree of the keys in v, key v[j] with value j.
(define (build-tree v)
  (let loop ([j 0] [t 'empty])
    (if (= j (vector-length v)) t (loop (+ j 1) (insert-t (vector-ref v j) j t)))))

;; One tj-insert round from index b (a multiple of 256).
(define (ins-round v b)
  (let loop ([j b] [t 'empty])
    (if (= j (+ b 256))
        (walk t 0)
        (loop (+ j 1) (insert-t (load-i v j) (i- j b) t)))))

;;; Slow kernels

(define (mix64-m z0)
  (let* ([z1 (w* (wxor z0 (wshrl z0 30)) (lit #xbf58476d1ce4e5b9))]
         [z2 (w* (wxor z1 (wshrl z1 27)) (lit #x94d049bb133111eb))])
    (wxor z2 (wshrl z2 31))))

(define (mix-ctr n s)
  (let loop ([k 0] [acc (lit 0)])
    (if (= k n)
        acc
        (let ([z0 (w+ s (w* (int->word (i+ k 1)) (lit golden)))])
          (loop-ops! 2)
          (loop (+ k 1) (w+ acc (mix64-m z0)))))))

(define (mix-chain n z)
  (let loop ([k 0] [z z])
    (if (= k n) z (begin (loop-ops! 1) (loop (+ k 1) (mix64-m z))))))

(define (fnv n v h)
  (let loop ([k 0] [h h])
    (if (= k n)
        h
        (begin
          (loop-ops! 3)
          (loop (+ k 1) (w* (wxor h (int->word (load-i v k))) (lit #x100000001b3)))))))

(define (swar-step w)
  (let* ([v (wand (wor (wshl w 1) (wnot w)) (lit #x8080808080808080))]
         [leads (wshrl (w* (wshrl v 7) (lit #x0101010101010101)) 56)])
    (word->int leads)))

;;; Float kernels

;; flsingle after each op (Float#), or not (Double#).
(define (mandel-model single? w h)
  (let* ([r (lambda (x) (if single? (flsingle x) x))]
         [from-int (lambda (k) (r (fixnum->flonum k)))])
    (let rows ([py 0] [acc 0])
      (if (= py h)
          acc
          (rows (+ py 1)
                (let cols ([px 0] [acc acc])
                  (if (= px w)
                      acc
                      (let* ([cr (r (fl+ (r (fl* (from-int px) (/ 3. 1024))) -2.))]
                             [ci (r (fl+ (r (fl* (from-int py) (/ 1. 512))) -1.))])
                        (cols (+ px 1)
                              (+ acc
                                 (let iter ([zr 0.] [zi 0.] [k 0])
                                   (if (= k 32)
                                       k
                                       (let ([zr2 (r (fl* zr zr))] [zi2 (r (fl* zi zi))])
                                         (if (fl> (r (fl+ zr2 zi2)) 4.)
                                             k
                                             (iter (r (fl+ (r (fl- zr2 zi2)) cr))
                                                   (r (fl+ (r (fl* (r (fl* 2. zr)) zi))
                                                           ci))
                                                   (+ k 1))))))))))))))))

;;; Self-test

;; mix64 of splitmix64's seed-0 increment, and fnvI on "a" (FNV-1a).
(define (model-self-test!)
  (and (= (mix64 #x9e3779b97f4a7c15) #xE220A8397B1DCDAF)
       (= (begin (set! fx-mode? #f) (fnv 1 (vector 97) #xcbf29ce484222325))
          #xAF63DC4C8601EC8C)
       (= (wrap-i (+ int-max 1)) (- two63))
       (= (s61 two60) (- two60))))
