;;; H5 scale spike: writes the synthetic libraries. See run.sh.
;;;
;;; scheme --script spikes/h5-checker/gen.ss OUT [SHAPE N]...
;;;
;;; With only OUT: every shape at every size. Each file is
;;; OUT/SHAPE/nN.sls, library (OUT... SHAPE nN), with OUT a path under
;;; the repo root (so build/h5-scale gives (build h5-scale flat n1000)).
;;; A file is K copies of one unit of code of its shape, with the
;;; index i in the names, K picked to get N lines (within a unit).
;;; No (ychr generated X) import: reading that source is a fixed cost
;;; per run, not per line.
(import (chezscheme))

(define shapes '(flat locals group20 groupall deferred match))
(define sizes '(1000 2000 5000 10000 20000))

(define (str . xs)
  (apply string-append
         (map (lambda (x)
                (cond
                  [(string? x) x]
                  [(number? x) (number->string x)]
                  [else (symbol->string x)]))
              xs)))

;;; Units. Each gives the lines of unit i of k (0-based), no trailing
;;; blank line.

;; Two small defines; the second calls the one of the unit before, so
;; the env grows with the tops.
(define (flat-unit i k)
  (list
   (str "  ;; Unit " i ".")
   (str "  (define (sum-" i " xs)")
   "    (let loop ([xs xs] [acc 0])"
   "      (cond"
   "        [(null? xs) acc]"
   "        [(> (car xs) 100) (loop (cdr xs) (+ acc 100))]"
   (str "        [else (loop (cdr xs) (+ acc (* (car xs) " i ")))])))")
   ""
   (str "  (define (use-" i " xs)")
   "    (if (null? xs)"
   "        0"
   (if (= i 0)
       (str "        (+ (sum-" i " xs) (length xs))))")
       (str "        (+ (sum-" i " xs) (use-" (- i 1) " (cdr xs)))))"))))

;; One define with a let* of 40 bindings, then two lambdas given to
;; map and fold-left.
(define (locals-unit i k)
  (append
   (list
    (str "  ;; Unit " i ": many locals.")
    (str "  (define (loc-" i " xs n s)")
    (str "    (let* ([a0 (+ n " i ")]")
    "           [a1 (* a0 2)]")
   (map (lambda (j)
          (case (mod j 4)
            [(0) (str "           [a" j " (+ a" (- j 1) " a" (- j 2) ")]")]
            [(1) (str "           [a" j " (if (> a" (- j 1) " 10) a" (- j 2)
                      " (length xs))]")]
            [(2) (str "           [a" j " (+ a" (- j 1)
                      " (string-length (number->string a" (- j 2) ")))]")]
            [else (str "           [a" j " (if (string=? s \"x\") a" (- j 1)
                       " (* a" (- j 3) " 3))]")]))
        (iota-from 2 37))
   (list
    "           [a39 (- a38 a37)])"
    "      (let ([ys (map (lambda (x) (+ x a39)) xs)]"
    "            [t (string-append s (number->string a20))])"
    "        (fold-left (lambda (acc y)"
    "                     (if (> (string-length t) y) acc (+ acc (* y a38))))"
    "                   0"
    "                   ys))))")))

;; The numbers from..from+n-1.
(define (iota-from from n)
  (map (lambda (j) (+ j from)) (iota n)))

;; 20 defines g-i-0 .. g-i-19, each calling the next. The last calls
;; (last i k): g-i-0 for one group of 20, or the first of the next unit
;; for one group for the whole file.
(define (chain-unit i last)
  (apply append
         (map (lambda (j)
                (let ([next (if (= j 19) (last i) (str "g-" i "-" (+ j 1)))])
                  (list
                   (str "  ;; Step " j " of chain " i ".")
                   (str "  (define (g-" i "-" j " n xs)")
                   "    (let ([m (- n 1)])"
                   "      (cond"
                   "        [(= n 0) (length xs)]"
                   (str "        [(null? xs) (" next " m (list n))]")
                   (str "        [else (" next " m (cons (+ n (car xs)) xs))])))")
                   "")))
              (iota 20))))

(define (group20-unit i k)
  (drop-last (chain-unit i (lambda (i) (str "g-" i "-0")))))

(define (groupall-unit i k)
  (drop-last (chain-unit i (lambda (i) (str "g-" (mod (+ i 1) k) "-0")))))

(define (drop-last xs)
  (reverse (cdr (reverse xs))))

;; Deferred constraints: opt tests, or on opts, a value-of (+ given to
;; fold-left), a find, a when, a quasiquote.
(define (deferred-unit i k)
  (list
   (str "  ;; Unit " i ": opts and other deferred kinds.")
   (str "  (define (dl-" i " k al d)")
   "    (let ([m (assq k al)])"
   (str "      (if m (+ (snd m) " i ") d)))")
   ""
   (str "  (define (dor-" i " a b al)")
   "    (or (assq a al) (assq b al)))"
   ""
   (str "  (define (dw-" i " xs al)")
   (str "    (let ([p (dor-" i " 'x 'y al)]")
   (str "          [f (find (lambda (x) (> x " i ")) xs)])")
   "      (when p"
   "        (display (snd p)))"
   "      (cond"
   (str "        [(not f) (fold-left + " i " xs)]")
   (str "        [else (+ f (dl-" i " 'z al 0) (or (string->number \"7\") 0))])))")
   ""
   (str "  (define (dq-" i " v)")
   (str "    `(let ([x ,v]) (+ x ,(dw-" i " (list 1 2) '()))))")))

;; A match on sx quoted data, nested patterns.
(define (match-unit i k)
  (list
   (str "  ;; Unit " i ": a match on quoted data.")
   (str "  (define (mq-" i " q)")
   "    (match q"
   "      [(sx:q_symbol s) (string-length (symbol->string s))]"
   (str "      [(sx:q_number n) (+ n " i ")]")
   "      [(sx:q_string s) (string-length s)]"
   "      [(sx:q_char c) (char->integer c)]"
   "      [(sx:q_bool b) (if b 1 0)]"
   (str "      [(sx:q_list (cons (sx:at _ (sx:q_symbol s)) rest)) (length rest)]")
   "      [(sx:q_list items) (length items)]"
   "      [(sx:q_pair (sx:at _ (sx:q_number n)) _) n]"
   (str "      [(sx:q_pair _ (sx:at _ d)) (mq-" i " d)]")
   "      [(sx:q_vector items) (* 2 (length items))]))"))

(define (unit-of shape)
  (case shape
    [(flat) flat-unit]
    [(locals) locals-unit]
    [(group20) group20-unit]
    [(groupall) groupall-unit]
    [(deferred) deferred-unit]
    [else match-unit]))

;;; Files

(define (header name)
  (list
   (str ";;; Synthetic library for the H5 scale spike. Generated.")
   (str "(library " name)
   "  (export)"
   "  (import (chezscheme) (vhc std) (vhc match) (prefix (ychr ground-types sx) sx:))"
   ""))

;; The lines of the file: header, k units with a blank line between,
;; the closing paren on the last line.
(define (file-lines name shape k)
  (let* ([unit (unit-of shape)]
         [body (apply append
                      (map (lambda (i)
                             (if (= i 0) (unit i k) (cons "" (unit i k))))
                           (iota k)))])
    (append (header name)
            (drop-last body)
            (list (str (list-ref body (- (length body) 1)) ")")))))

;; How many units give about n lines.
(define (units-for shape n)
  (let ([per (+ 1 (length ((unit-of shape) 1 2)))]
        [fixed (length (header "x"))])
    (max 1 (round-int (/ (- n fixed) per)))))

(define (round-int x)
  (exact (round x)))

;; "build/h5-scale" -> "build h5-scale"
(define (path->name-parts path)
  (list->string (map (lambda (c) (if (char=? c #\/) #\space c))
                     (string->list path))))

(define (write-file! out shape n)
  (let* ([dir (str out "/" shape)]
         [path (str dir "/n" n ".sls")]
         [name (str "(" (path->name-parts out) " " shape " n" n ")")]
         [lines (file-lines name shape (units-for shape n))])
    (system (str "mkdir -p " dir))
    (when (file-exists? path) (delete-file path))
    (call-with-output-file path
      (lambda (p)
        (for-each (lambda (l) (display l p) (newline p)) lines)))
    (printf "~a ~a\n" path (length lines))))

(let ([args (command-line-arguments)])
  (when (or (null? args) (even? (length args)))
    (display "usage: gen.ss OUT [SHAPE N]...\n" (current-error-port))
    (exit 2))
  (let ([out (car args)])
    (if (null? (cdr args))
        (for-each (lambda (shape)
                    (for-each (lambda (n) (write-file! out shape n)) sizes))
                  shapes)
        (let loop ([rest (cdr args)])
          (unless (null? rest)
            (write-file! out (string->symbol (car rest)) (string->number (cadr rest)))
            (loop (cddr rest)))))))
