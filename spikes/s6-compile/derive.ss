;;; Derived rows of spike S6 (S06.T03), from the rows of a run:
;;;   derive.ss ROWS.tsv STEP0.tsv SET SHORT...
;;; ROWS.tsv: the rows run.sh printed so far. STEP0.tsv: GHC's phases
;;; (bench/results/.../step0/b.phases.tsv). SET: the11, or the10 in
;;; --quick. SHORT...: the modules of SET, short names.
;;; Prints (README.md, "Rows"):
;;;   s6.chez.SET.CFG and -cpu -alloc -so: sums over SET of the
;;;     modules' medians (min, max: sums of their mins and maxes);
;;;     -peak: the largest. Only for a CFG every module has.
;;;   s6.chez.SET.saving.CFG, s6.chez.gen-30000.saving.CFG: 1 - cpu of
;;;     CFG / cpu of the same config at cp0def, in %. Only cp0off and
;;;     cp0once configs.
;;;   s6.orient.gen.growth-300-3000.CFG, growth-3000-30000.CFG: cpu of
;;;     the bigger gen module / the smaller (10x the functions).
;;;   s6.orient.SHORT.ms-per-mb-core|ms-per-kpair|ms-per-kform.CFG for
;;;     CFG l3.cp0def.trip8, modules of 20 ms or more.
;;;   s6.kern.S.geomean-slowdown.CP0 (S s2 or s3, CP0 cp0off or
;;;     cp0once): geomean, over the kernel's time rows, of (row at CP0)
;;;     / (same row at cp0def). s6.kern.S.bytes-total.CP0: the sum of
;;;     their -bytes rows (bytes per iteration). The cp0 part of a
;;;     kernel tag is last, or just before its rt part (.cp0off.rtl2).
;;;   s6.scale.M.suffix-ratio.l3.cp0def.trip8 and -alloc (M Classes,
;;;     or Types in --quick): the suffix after 4000 defines compiled
;;;     alone, over (all - prefix-4000). 1 if the cost adds up per
;;;     define.
;;;   s6.backend.SET.trip64-gain.cp0def, -rss: 1 - total (rss) at
;;;     trip64 / trip8, in %.
;;;   s6.orient.step0.codegen-module.n|median|p90|max|total: GHC's
;;;     Code generation per module (PM rows, no .dyn), s; and
;;;     s6.orient.step0.codegen-prime.total: PP Code generation minus
;;;     the PM .dyn rows (spec §2.2's Code generation').
;;; A row is missing when its inputs are. runs is the smallest runs of
;;; the input rows (1 for the step0 rows). Exit 0 ok, 2 bad input
;;; (harness read-rows: a bad line, a tag twice).
(load (string-append (or (getenv "M2_BENCH") ".") "/harness.ss"))
(import (m2-bench harness))

;;; Reading

;; s split at the char ch.
(define (split s ch)
  (let loop ([i 0] [start 0] [acc '()])
    (cond
      [(= i (string-length s)) (reverse (cons (substring s start i) acc))]
      [(char=? (string-ref s i) ch)
       (loop (+ i 1) (+ i 1) (cons (substring s start i) acc))]
      [else (loop (+ i 1) start acc)])))

(define (read-lines path)
  (unless (file-exists? path)
    (fail 2 (string-append "derive.ss: no such file: " path)))
  (call-with-input-file path
    (lambda (p)
      (let loop ([acc '()])
        (let ([l (get-line p)])
          (if (eof-object? l) (reverse acc) (loop (cons l acc))))))))

;; tag -> row (harness rows), for the rows of path.
(define (row-table path)
  (let ([t (make-hashtable string-hash string=?)])
    (for-each (lambda (r) (hashtable-set! t (row-tag r) r)) (read-rows path))
    t))

;;; Strings

(define (suffix? s t)
  (let ([n (string-length s)] [m (string-length t)])
    (and (<= n m) (string=? s (substring t (- m n) m)))))

(define (string-join strs sep)
  (if (null? strs)
      ""
      (fold-left (lambda (acc s) (string-append acc sep s)) (car strs) (cdr strs))))

(define (string-member? x strs)
  (and (memp (lambda (y) (string=? x y)) strs) #t))

(define (uniq strs)
  (let loop ([xs strs] [acc '()])
    (cond
      [(null? xs) (reverse acc)]
      [(string-member? (car xs) acc) (loop (cdr xs) acc)]
      [else (loop (cdr xs) (cons (car xs) acc))])))

;;; Output

(define chez (chez-version))

;; A derived row (no tag or note: out-row! gives them).
(define (drow v lo hi unit runs) (make-row "" chez v lo hi unit runs ""))

;; The smallest runs of the rows rs.
(define (min-runs rs) (apply min (map row-runs rs)))

(define (out tag v lo hi unit runs note)
  (print-row tag chez (show-num v) (show-num lo) (show-num hi) unit runs note))

(define (out1 tag v unit note) (out tag v v v unit 1 note))

;; 1 - a/b in %.
(define (saving a b) (* 100 (- 1 (/ a b))))

;;; Rows

;; The row of the tag made of parts, or #f.
(define (get rows . parts)
  (hashtable-ref rows (apply string-append parts) #f))

;; The tags of rows, sorted.
(define (all-tags rows)
  (let-values ([(ks vs) (hashtable-entries rows)])
    (list-sort string<? (vector->list ks))))

;; t without its first n chars.
(define (drop-chars n t) (substring t n (string-length t)))

;; The CFGs of the s6.chez.NAME.CFG time rows (no -suffix).
(define (chez-configs rows name)
  (let ([p (string-append "s6.chez." name ".")])
    (map (lambda (t) (drop-chars (string-length p) t))
         (filter (lambda (t)
                   (and (prefix? p t)
                        (not (memv #\- (string->list (drop-chars (string-length p) t))))))
                 (all-tags rows)))))

;; Prints a row and keeps it in rows (later rows read some back).
(define (out-row! rows tag r note)
  (hashtable-set! rows tag r)
  (out tag (row-value r) (row-lo r) (row-hi r) (row-unit r) (row-runs r) note))

;; The row of f (+ or max) over the rows rs, field by field.
(define (combine f rs unit)
  (drow (apply f (map row-value rs)) (apply f (map row-lo rs))
        (apply f (map row-hi rs)) unit (min-runs rs)))

;; Prints the sum rows over the set; returns the configs every module
;; has.
(define (chez-sums rows set shorts)
  (let* ([all (uniq (apply append (map (lambda (s) (chez-configs rows s)) shorts)))]
         [cfgs (filter (lambda (c)
                         (for-all (lambda (s) (get rows "s6.chez." s "." c)) shorts))
                       all)])
    (for-each
     (lambda (c)
       (for-each
        (lambda (suffix unit)
          (let ([rs (map (lambda (s) (get rows "s6.chez." s "." c suffix)) shorts)]
                [tag (string-append "s6.chez." set "." c suffix)])
            (when (for-all row? rs)
              (if (string=? suffix "-peak")
                  (out-row! rows tag (combine max rs unit) "largest over the set")
                  (out-row! rows tag (combine + rs unit)
                            "sum over the set of the modules' medians (mins, maxes)")))))
        '("" "-cpu" "-alloc" "-so" "-peak")
        '("ms" "ms" "bytes" "bytes" "bytes")))
     cfgs)
    cfgs))

;; cfg with its cp0 part replaced: "l3.cp0off.trip8" -> "l3.cp0def.trip8".
(define (def-config cfg)
  (string-join (map (lambda (p) (if (prefix? "cp0" p) "cp0def" p)) (split cfg #\.))
               "."))

(define (cp0-part cfg)
  (let ([ps (filter (lambda (p) (prefix? "cp0" p)) (split cfg #\.))])
    (if (null? ps) "" (car ps))))

;; The row 1 - a/b in %; min is the worst case, max the best.
(define (saving-row a b)
  (drow (saving (row-value a) (row-value b)) (saving (row-hi a) (row-lo b))
        (saving (row-lo a) (row-hi b)) "%" (min-runs (list a b))))

;; The row a/b; min and max are the extremes.
(define (ratio-row a b)
  (drow (/ (row-value a) (row-value b)) (/ (row-lo a) (row-hi b))
        (/ (row-hi a) (row-lo b)) "x" (min-runs (list a b))))

(define (savings rows name cfgs)
  (for-each
   (lambda (c)
     (let ([a (get rows "s6.chez." name "." c "-cpu")]
           [b (get rows "s6.chez." name "." (def-config c) "-cpu")])
       (when (and (string-member? (cp0-part c) '("cp0off" "cp0once")) a b)
         (out-row! rows (string-append "s6.chez." name ".saving." c) (saving-row a b)
                   "compile CPU saved against cp0def (min, max: worst, best)"))))
   cfgs))

(define (gen-growth rows)
  (for-each
   (lambda (small big)
     (for-each
      (lambda (c)
        (let ([a (get rows "s6.chez.gen-" big "." c "-cpu")]
              [b (get rows "s6.chez.gen-" small "." c "-cpu")])
          (when (and a b)
            (out-row! rows (string-append "s6.orient.gen.growth-" small "-" big "." c)
                      (ratio-row a b)
                      (string-append "compile CPU of gen-" big " / gen-" small
                                     " (min, max: extremes)")))))
      (chez-configs rows (string-append "gen-" big))))
   '("300" "3000")
   '("3000" "30000")))

(define (orient rows shorts)
  (let ([cfg "l3.cp0def.trip8"])
    (for-each
     (lambda (s)
       (let ([cpu (get rows "s6.chez." s "." cfg "-cpu")])
         (when (and cpu (>= (row-value cpu) 20))
           (for-each
            (lambda (name what scale per)
              (let ([r (get rows "s6.size." s "." what)])
                (when (and r (> (row-value r) 0))
                  (let ([v (/ (row-value cpu) (/ (row-value r) scale))])
                    (out (string-append "s6.orient." s "." name "." cfg) v v v "ms"
                         (min-runs (list cpu r))
                         (string-append "compile CPU (median) per " per))))))
            '("ms-per-mb-core" "ms-per-kpair" "ms-per-kform")
            '("vcore" "pairs" "forms")
            '(1048576 1000 1000)
            '("MiB of .vcore" "1000 pairs of the dump" "1000 defines")))))
     shorts)))

;; The key of a kernel tag t at cp0: t with its cp0 part as "CP0"
;; ("s6.kern.s2.force.value.whnf.CP0.rtl2"), or #f if t has no cp0
;; part there. The cp0 part is last, or before a last rt part; a tag
;; with a -suffix has neither.
(define (kern-key t cp0)
  (let loop ([ps (split t #\.)] [acc '()])
    (cond
      [(null? ps) #f]
      [(and (string=? (car ps) cp0)
            (or (null? (cdr ps))
                (and (null? (cddr ps)) (prefix? "rt" (cadr ps))
                     (not (memv #\- (string->list (cadr ps)))))))
       (string-join (append (reverse acc) (list "CP0") (cdr ps)) ".")]
      [else (loop (cdr ps) (cons (car ps) acc))])))

;; The tag of key k at cp0, then suffix.
(define (kern-tag k cp0 suffix)
  (string-append
   (string-join (map (lambda (p) (if (string=? p "CP0") cp0 p)) (split k #\.)) ".")
   suffix))

;; The time rows (unit ns, no -suffix) of spike s (s2 or s3) at cp0,
;; as keys.
(define (kern-keys rows s cp0)
  (let ([p (string-append "s6.kern." s ".")])
    (filter (lambda (x) x)
            (map (lambda (t)
                   (and (prefix? p t)
                        (string=? (row-unit (get rows t)) "ns")
                        (kern-key t cp0)))
                 (all-tags rows)))))

;; The -bytes rows of keys at cp0 (those that exist).
(define (bytes-rows rows keys cp0)
  (filter (lambda (x) x)
          (map (lambda (k) (get rows (kern-tag k cp0 "-bytes"))) keys)))

(define (geomean xs) (exp (/ (apply + (map log xs)) (length xs))))

;; The runs of a kernel row: the smallest over rs, 1 if none.
(define (kern-runs rs) (if (null? rs) 1 (min-runs rs)))

(define (kern rows)
  (for-each
   (lambda (s)
     (let ([def (kern-keys rows s "cp0def")]
           [tag (lambda (what cp0) (string-append "s6.kern." s "." what "." cp0))])
       (for-each
        (lambda (cp0)
          (let* ([def-row (lambda (k) (get rows (kern-tag k "cp0def" "")))]
                 [keys (filter (lambda (k)
                                 (and (string-member? k def) (> (row-value (def-row k)) 0)))
                               (kern-keys rows s cp0))]
                 [at (map (lambda (k) (get rows (kern-tag k cp0 ""))) keys)]
                 [at-def (map def-row keys)]
                 [ratios (map (lambda (a b) (/ (row-value a) (row-value b))) at at-def)]
                 [bytes (bytes-rows rows keys cp0)])
            (unless (null? ratios)
              (let ([g (geomean ratios)])
                (out (tag "geomean-slowdown" cp0) g g g "x" (kern-runs (append at at-def))
                     (format #f "geomean of ~a time rows over cp0def" (length ratios))))
              (let ([b (apply + (map row-value bytes))])
                (out (tag "bytes-total" cp0) b b b "bytes" (kern-runs bytes)
                     "sum of the -bytes rows (bytes per iteration) of those rows")))))
        '("cp0off" "cp0once"))
       (unless (null? def)
         (let* ([bytes (bytes-rows rows def "cp0def")]
                [b (apply + (map row-value bytes))])
           (out (tag "bytes-total" "cp0def") b b b "bytes" (kern-runs bytes)
                "sum of the -bytes rows of the time rows")))))
   '("s2" "s3")))

(define (backend rows set)
  (for-each
   (lambda (suffix name)
     (let ([a (get rows "s6.backend." set ".total.cp0def.trip64" suffix)]
           [b (get rows "s6.backend." set ".total.cp0def.trip8" suffix)])
       (when (and a b)
         (out-row! rows (string-append "s6.backend." set ".trip64-gain.cp0def" suffix)
                   (saving-row a b)
                   (string-append name " saved by trip64 against trip8"
                                  " (min, max: worst, best)")))))
   '("" "-rss")
   '("driver total CPU" "max RSS")))

;; The p-quantile of the sorted numbers v (a vector), nearest rank.
(define (quantile v p)
  (vector-ref v (min (- (vector-length v) 1)
                     (max 0 (- (exact (ceiling (* p (vector-length v)))) 1)))))

(define (step0 path)
  (let ([pm '()] [dyn 0] [pp 0])
    (for-each
     (lambda (l)
       (let ([fs (split l #\tab)])
         (cond
           [(and (= (length fs) 7) (string=? (car fs) "PM")
                 (string=? (list-ref fs 5) "Code generation"))
            (let ([s (string->number (list-ref fs 6))])
              (if (suffix? ".dyn" (list-ref fs 4))
                  (set! dyn (+ dyn s))
                  (set! pm (cons s pm))))]
           [(and (>= (length fs) 5) (string=? (car fs) "PP")
                 (string=? (list-ref fs 3) "Code generation"))
            (set! pp (+ pp (string->number (list-ref fs 4))))]
           [else (void)])))
     (read-lines path))
    (when (null? pm)
      (fail 2 (string-append "derive.ss: no PM Code generation rows: " path)))
    (let ([v (list->vector (sort < pm))]
          [p "s6.orient.step0.codegen-module."])
      (out1 (string-append p "n") (vector-length v) "count" "GHC modules (PM, no .dyn)")
      (out1 (string-append p "median") (median pm) "s" "per module")
      (out1 (string-append p "p90") (quantile v 0.9) "s" "per module, nearest rank")
      (out1 (string-append p "max") (vector-ref v (- (vector-length v) 1)) "s"
            "per module")
      (out1 (string-append p "total") (apply + pm) "s" "sum of the PM rows")
      (out1 "s6.orient.step0.codegen-prime.total" (- pp dyn) "s"
            "PP Code generation minus PM .dyn (spec §2.2)"))))

;; The suffix-ratio rows of the scale group, for module m.
(define (scale rows m)
  (let ([cfg "l3.cp0def.trip8"])
    (for-each
     (lambda (suffix)
       (let ([sfx (get rows "s6.scale." m ".suffix-4000." cfg suffix)]
             [all (get rows "s6.scale." m ".all." cfg suffix)]
             [pre (get rows "s6.scale." m ".prefix-4000." cfg suffix)])
         (when (and sfx all pre)
           (out (string-append "s6.scale." m ".suffix-ratio." cfg suffix)
                (/ (row-value sfx) (- (row-value all) (row-value pre)))
                (/ (row-lo sfx) (- (row-hi all) (row-lo pre)))
                (/ (row-hi sfx) (- (row-lo all) (row-hi pre)))
                "x" (min-runs (list sfx all pre))
                "suffix after 4000 defines / (all - first 4000): 1 if additive"))))
     '("-cpu" "-alloc"))))

(define (main args)
  (unless (>= (length args) 4)
    (fail 2 "usage: derive.ss ROWS.tsv STEP0.tsv SET SHORT..."))
  (let* ([rows (row-table (car args))]
         [set (caddr args)]
         [shorts (cdddr args)]
         [cfgs (chez-sums rows set shorts)])
    (savings rows set cfgs)
    (savings rows "gen-30000" (chez-configs rows "gen-30000"))
    (gen-growth rows)
    (orient rows shorts)
    (kern rows)
    (backend rows set)
    (for-each (lambda (m) (scale rows m)) '("Classes" "Types"))
    (step0 (cadr args)))
  (exit 0))

(guard (c [else
           (display "derive.ss: " (current-error-port))
           (display-condition c (current-error-port))
           (newline (current-error-port))
           (exit 2)])
  (main (cdr (command-line))))
