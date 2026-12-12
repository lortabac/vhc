;;; Dynamic counts of the case sites of one program (S07.T08), for
;;; profile.sh --gen. Usage:
;;;   scheme --script dispatch-counts.ss PROG DUMP STATS MUT-SRC
;;;   PROG     the program's name, the rows' second column
;;;   DUMP     hook.ss's dump (sorted), "count<TAB>path<TAB>bfp<TAB>efp"
;;;   STATS    the +RTS -s file the shares are of (its MUT)
;;;   MUT-SRC  unprofiled or profiled: where STATS comes from (H row)
;;; With --gen, each module of the program was compiled from its
;;; X.gen.ss text with annotations (prof-launch.ss), so the dump has a
;;; count for each expression of the generated code, under that path.
;;; We read each X.gen.ss of the dump again with annotations, find the
;;; record sites as dispatch-sites.ss does, and sum the counts of their
;;; tests and arms.
;;; stdout: the rows (README.md, "Dispatch rows"), tab separated.
;;; Exit:
;;;   0  ok
;;;   1  a count check failed (below)
;;;   2  a bad argument or file, or no MUT in STATS
;;;
;;; Per site, tests t1..tn, then the else arm: dispatches D = count(t1);
;;; failed tests F = count(t2) + ... + count(tn) + count(else's code).
;;; Checks, per site: count(t(i+1)) = count(ti) - count(rhs i), the else
;;; code's count = count(tn) - count(rhs n), the arms sum to D, and
;;; F <= tests * D. And some .gen.ss has a count above 0.
;;; K is the type's record constructors: only those are in the chain
;;; (nullary ones are fixnums, Note [Data] in (vhc backend codegen)).
;;; Spike code: car/cadr on s-expressions and small lists.
(import (chezscheme))

(define (die msg)
  (display (string-append "dispatch-counts.ss: " msg "\n") (current-error-port))
  (exit 2))

;; Unit costs, ns, from D221 (1):
;; - a failed eq? test with predicted branches;
;; - the tree's gain at K = 20 on a uniform predictable stream
;;   (3.31 - 1.90 = 1.41);
;; - the biggest tree gain it measured, skewed to the last con
;;   (5.01 - 2.17 = 2.84, rounded): the worst case per dispatch.
(define ns-per-failed 0.19)
(define ns-tree-k20 1.41)
(define ns-worst 2.8)

;;; Text helpers (as prof-rows.ss)

(define (split-tabs line)
  (let loop ([i 0] [start 0] [acc '()])
    (cond
      [(= i (string-length line))
       (reverse (cons (substring line start i) acc))]
      [(char=? (string-ref line i) #\tab)
       (loop (+ i 1) (+ i 1) (cons (substring line start i) acc))]
      [else (loop (+ i 1) start acc)])))

(define (ends-with? str suffix)
  (let ([n (string-length str)] [m (string-length suffix)])
    (and (>= n m) (string=? (substring str (- n m) n) suffix))))

(define (string-index str sub i)
  (let ([n (string-length str)] [m (string-length sub)])
    (let loop ([i i])
      (cond
        [(> (+ i m) n) #f]
        [(string=? (substring str i (+ i m)) sub) i]
        [else (loop (+ i 1))]))))

(define (file-lines path)
  (call-with-input-file path
    (lambda (p)
      (let loop ([acc '()])
        (let ([line (get-line p)])
          (if (eof-object? line)
              (reverse acc)
              (loop (cons line acc))))))))

;; str without its spaces.
(define (drop-spaces str)
  (list->string (filter (lambda (c) (not (char=? c #\space))) (string->list str))))

;; The MUT of the -s file (elapsed, in parens), or #f.
(define (read-mut path)
  (let ([line (find (lambda (l) (string-index l "MUT     time" 0)) (file-lines path))])
    (and line
         (let* ([i (string-index line "(" 0)]
                [j (and i (string-index line "s elapsed" i))])
           (and j (string->number (drop-spaces (substring line (+ i 1) j))))))))

;;; The dump: .gen.ss paths only

;; path -> hashtable (bfp . efp) -> count, summed.
(define (read-dump path)
  (let ([files (make-hashtable string-hash string=?)])
    (for-each
     (lambda (line)
       (let ([fs (split-tabs line)])
         (unless (= (length fs) 4) (die (string-append "bad dump line: " line)))
         (when (ends-with? (cadr fs) ".gen.ss")
           (let ([count (string->number (car fs))]
                 [bfp (string->number (caddr fs))]
                 [efp (string->number (cadddr fs))])
             (unless (and count bfp efp) (die (string-append "bad dump line: " line)))
             (let ([t (or (hashtable-ref files (cadr fs) #f)
                          (let ([t (make-hashtable equal-hash equal?)])
                            (hashtable-set! files (cadr fs) t)
                            t))])
               (hashtable-update! t (cons bfp efp) (lambda (n) (+ n count)) 0))))))
     (file-lines path))
    files))

;;; Annotations

(define (strip a) (if (annotation? a) (annotation-stripped a) a))

(define (ann-expr a) (if (annotation? a) (annotation-expression a) a))

(define (proper-part l)
  (if (pair? l) (cons (car l) (proper-part (cdr l))) '()))

;; The forms of the file at path, with annotations.
(define (read-anns path)
  (let* ([bp (open-file-input-port path)]
         [sfd (make-source-file-descriptor path bp #t)]
         [tp (transcoded-port bp (make-transcoder (utf-8-codec)))])
    (let loop ([pos 0] [acc '()])
      (let-values ([(x pos) (get-datum/annotations tp sfd pos)])
        (if (eof-object? x)
            (begin (close-port tp) (reverse acc))
            (loop pos (cons x acc)))))))

;; The count of annotation a in t, 0 if none.
(define (ann-count t a)
  (if (annotation? a)
      (let ([s (annotation-source a)])
        (hashtable-ref t (cons (source-object-bfp s) (source-object-efp s)) 0))
      0))

(define (ann-bfp a)
  (if (annotation? a) (source-object-bfp (annotation-source a)) 0))

;;; Shapes (dispatch-sites.ss's)

(define (rtd-uid x)
  (and (pair? x) (eq? (car x) '%rtd) (pair? (cdr x)) (string? (cadr x))
       (cadr x)))

(define (proper-list? x)
  (or (null? x) (and (pair? x) (proper-list? (cdr x)))))

;; One type: its name, its record constructors k and all its
;; constructors.
(define-record-type type-info
  (fields name k total))

;; The uid of a tag table entry (cons RTD tag), or #f for a nullary
;; constructor's (cons fixnum tag).
(define (entry-uid e)
  (and (pair? e) (pair? (cdr e)) (rtd-uid (cadr e))))

;; Fills types (uid -> type-info) from every tag table in x, a datum
;; with no annotations.
(define (find-tables! x types)
  (cond
    [(not (pair? x)) (void)]
    [(and (eq? (car x) 'register-tag-table!)
          (proper-list? x)
          (= (length x) 3)
          (pair? (caddr x))
          (eq? (car (caddr x)) 'list))
     (let* ([name (cadr x)]
            [type (if (and (pair? name) (eq? (car name) 'quote))
                      (symbol->string (cadr name))
                      "?")]
            [entries (cdr (caddr x))]
            [uids (filter values (map entry-uid entries))]
            [info (make-type-info type (length uids) (length entries))])
       (for-each (lambda (uid) (hashtable-set! types uid info)) uids))]
    [else
     (find-tables! (car x) types)
     (find-tables! (cdr x) types)]))

;; One arm of a record site: the uid of its eq? test and the test's
;; annotation (both #f for the else arm), and its code's annotation.
(define-record-type arm
  (fields uid test rhs))

;; The arm of the cond clause annotation c, or #f if it has another
;; shape.
(define (clause->arm c)
  (let* ([parts (proper-part (ann-expr c))]
         [test (and (= (length parts) 2) (strip (car parts)))])
    (cond
      [(not test) #f]
      [(eq? test 'else) (make-arm #f #f (cadr parts))]
      [(and (pair? test) (eq? (car test) 'eq?) (proper-list? test) (= (length test) 3)
            (eq? (cadr test) '%r) (rtd-uid (caddr test)))
       (make-arm (rtd-uid (caddr test)) (car parts) (cadr parts))]
      [else #f])))

;; The arms of the annotation a if it is a record site
;;   (let ([%r (record-rtd s)]) (cond [(eq? %r RTD) rhs] ... [else rhs]))
;; with an eq? test first and a final else clause; else #f.
(define (record-site a)
  (let ([x (strip a)])
    (and (pair? x) (eq? (car x) 'let) (proper-list? x) (= (length x) 3)
         (let ([bs (cadr x)] [body (caddr x)])
           (and (proper-list? bs) (= (length bs) 1)
                (pair? (car bs)) (eq? (caar bs) '%r)
                (pair? (cdar bs)) (pair? (cadar bs)) (eq? (car (cadar bs)) 'record-rtd)
                (pair? body) (eq? (car body) 'cond) (proper-list? body)
                (let* ([body-ann (caddr (proper-part (ann-expr a)))]
                       [arms (map clause->arm (cdr (proper-part (ann-expr body-ann))))])
                  (and (pair? arms)
                       (for-all values arms)
                       (arm-uid (car arms))
                       (not (arm-uid (car (last-pair arms))))
                       arms)))))))

;; Walks the annotation a; calls (f site-ann arms) on each record site.
(define (walk-sites a f)
  (let ([arms (record-site a)])
    (when arms (f a arms)))
  (let loop ([parts (ann-expr a)])
    (when (pair? parts)
      (walk-sites (car parts) f)
      (loop (cdr parts)))))

;;; Sites

;; One record site that the dump has.
;; - type: its type-info, or #f for a type of another package
;; - file, line: where, as <unit>/<Module>.gen.ss and a line number
;; - tests: how many eq? tests its chain has
;; - d, failed: its dispatches and failed tests
;; - tcounts: the counts of tests t1..tn
;; - rcounts: the counts of the arms' code, rhs 1..n then else's
;; - top: the biggest arm count
(define-record-type site
  (fields type file line tests d failed tcounts rcounts top))

(define (site-k s) (if (site-type s) (type-info-k (site-type s)) "?"))

(define (site-where s) (string-append (site-file s) ":" (number->string (site-line s))))

(define (path-tail2 p)
  (string-append (path-last (path-parent p)) "/" (path-last p)))

;; A vector of the line (from 1) of each char of text. One more slot
;; for the end of the text: an efp may point there.
(define (line-table text)
  (let ([v (make-vector (+ (string-length text) 1) 1)])
    (let loop ([i 0] [n 1])
      (when (< i (string-length text))
        (vector-set! v i n)
        (loop (+ i 1) (if (char=? (string-ref text i) #\newline) (+ n 1) n))))
    v))

;; The site of the annotation site-ann with arms in file path, whose
;; counts are t and lines lines; types: uid -> type-info.
(define (make-site-of path t lines types site-ann arms)
  (let* ([tests (filter arm-test arms)]
         [tcounts (map (lambda (x) (ann-count t (arm-test x))) tests)]
         [rcounts (map (lambda (x) (ann-count t (arm-rhs x))) arms)]
         [line (vector-ref lines (min (ann-bfp site-ann) (- (vector-length lines) 1)))])
    (make-site (hashtable-ref types (arm-uid (car arms)) #f)
               (path-tail2 path) line (length tests)
               (car tcounts)
               (+ (apply + (cdr tcounts)) (car (last-pair rcounts)))
               tcounts rcounts (apply max rcounts))))

;; The sites of the .gen.ss files of dump, with types from their tag
;; tables.
(define (all-sites dump)
  (let* ([paths (sort string<? (vector->list (hashtable-keys dump)))]
         [file-forms (map (lambda (p) (cons p (read-anns p))) paths)]
         [types (make-hashtable string-hash string=?)])
    (for-each (lambda (ff)
                (for-each (lambda (a) (find-tables! (strip a) types)) (cdr ff)))
              file-forms)
    (apply append
           (map (lambda (ff)
                  (let* ([path (car ff)]
                         [t (hashtable-ref dump path #f)]
                         [lines (line-table (call-with-input-file path get-string-all))]
                         [acc '()])
                    (for-each
                     (lambda (a)
                       (walk-sites a (lambda (site-ann arms)
                                       (set! acc (cons (make-site-of path t lines types
                                                                     site-ann arms)
                                                       acc)))))
                     (cdr ff))
                    (reverse acc)))
                file-forms))))

;; The step check failures of site s, as messages: what reaches test
;; i+1 (or the else code after test n) is what reached test i minus
;; what arm i took.
(define (step-problems s)
  (let loop ([i 1] [tc (site-tcounts s)] [rc (site-rcounts s)] [acc '()])
    (let* ([next (if (null? (cdr tc)) (cadr rc) (cadr tc))]
           [want (- (car tc) (car rc))]
           [acc (if (= next want)
                    acc
                    (cons (format "~a: after test ~a: ~a, want ~a"
                                  (site-where s) i next want)
                          acc))])
      (if (null? (cdr tc))
          (reverse acc)
          (loop (+ i 1) (cdr tc) (cdr rc) acc)))))

;; The check failures of site s, as messages.
(define (site-problems s)
  (let ([where (site-where s)]
        [arm-counts (site-rcounts s)])
    (append (step-problems s)
            (if (= (apply + arm-counts) (site-d s))
                '()
                (list (format "~a: the arms sum to ~a, dispatches ~a"
                              where (apply + arm-counts) (site-d s))))
            (if (<= (site-failed s) (* (site-tests s) (site-d s)))
                '()
                (list (format "~a: ~a failed tests, over ~a tests * ~a dispatches"
                              where (site-failed s) (site-tests s) (site-d s)))))))

;;; Output

(define (row . fields)
  (let loop ([fs fields] [first? #t])
    (unless (null? fs)
      (unless first? (display "\t"))
      (display (car fs))
      (loop (cdr fs) #f)))
  (newline))

;; x with n decimals.
(define (decimals x n)
  (let* ([scale (expt 10 n)]
         [m (exact (round (* (abs x) scale)))]
         [s (number->string (remainder m scale))])
    (string-append (if (< x 0) "-" "")
                   (number->string (quotient m scale)) "."
                   (make-string (- n (string-length s)) #\0) s)))

(define (pct-of-mut ms mut) (decimals (/ (* 100 ms) (* 1000 mut)) 5))

(define (ratio a b) (if (> b 0) (decimals (/ a b) 3) "n/a"))

(define (k-at-least? s n) (and (number? (site-k s)) (>= (site-k s) n)))

(define (big? s) (k-at-least? s 12))

;; ceil(log2 k): the compares of a balanced tree over k tags.
(define (tree-depth k)
  (let loop ([d 0] [n 1])
    (if (>= n k) d (loop (+ d 1) (* n 2)))))

;; The most tests a tree could save on site s (README.md, "Method").
(define (tree-saving s)
  (if (> (site-d s) 0)
      (max 0 (- (site-failed s) (* (site-d s) (- (tree-depth (site-k s)) 1))))
      0))

(define (sum f ss) (apply + (map f ss)))

;; The (key . sites) groups of ss by (key s), keys in first-seen order.
(define (group-by key ss)
  (let ([keys (fold-left (lambda (acc s) (if (member (key s) acc) acc (cons (key s) acc)))
                         '() ss)])
    (map (lambda (k) (cons k (filter (lambda (s) (equal? (key s) k)) ss)))
         (reverse keys))))

(define (k<? a b)
  (cond
    [(and (number? a) (number? b)) (< a b)]
    [else (number? a)]))

(define (site<? a b)
  (or (> (site-failed a) (site-failed b))
      (and (= (site-failed a) (site-failed b)) (> (site-d a) (site-d b)))))

(define (type-name s) (type-info-name (site-type s)))

(define (main args)
  (unless (= (length args) 4)
    (die "usage: dispatch-counts.ss PROG DUMP STATS MUT-SRC"))
  (let* ([prog (list-ref args 0)]
         [dump (read-dump (list-ref args 1))]
         [mut (or (read-mut (list-ref args 2))
                  (die (string-append "no MUT in " (list-ref args 2))))]
         [ss (all-sites dump)]
         [big (filter big? ss)]
         [bad 0])
    (define (check! ok? msg)
      (unless ok?
        (set! bad (+ bad 1))
        (display (string-append "dispatch-counts.ss: " prog ": " msg "\n")
                 (current-error-port))))
    (define (part name count ns)
      (let ([ms (/ (* count ns) 1e6)])
        (row "DM" prog name count ns (decimals ms 3) (pct-of-mut ms mut))))
    (check! (> (vector-length (hashtable-keys dump)) 0) "no .gen.ss in the dump")
    (check! (exists (lambda (t) (exists positive? (vector->list (hashtable-values t))))
                    (vector->list (hashtable-values dump)))
            "no .gen.ss count above 0")
    (for-each (lambda (s) (for-each (lambda (m) (check! #f m)) (site-problems s))) ss)
    (row "H" (string-append "mut-" prog) (list-ref args 3))
    (row "H" (string-append "gen-files-" prog) (vector-length (hashtable-keys dump)))
    ;; D: by k.
    (for-each (lambda (g)
                (let ([group-sites (cdr g)])
                  (row "D" prog (car g)
                       (length (filter (lambda (s) (> (site-d s) 0)) group-sites))
                       (sum site-d group-sites) (sum site-failed group-sites))))
              (sort (lambda (a b) (k<? (car a) (car b))) (group-by site-k ss)))
    ;; DT: by type, k >= 12.
    (for-each (lambda (g)
                (let* ([group-sites (cdr g)]
                       [info (site-type (car group-sites))]
                       [d (sum site-d group-sites)]
                       [f (sum site-failed group-sites)])
                  (row "DT" prog (car g) (type-info-k info) (type-info-total info)
                       d f (ratio f d))))
              (sort (lambda (a b) (string<? (car a) (car b))) (group-by type-name big)))
    ;; DS: each k >= 12 site that ran, most failed tests first.
    (for-each (lambda (s)
                (row "DS" prog (type-name s) (site-k s) (type-info-total (site-type s))
                     (site-where s) (site-tests s) (site-d s) (site-failed s)
                     (ratio (site-top s) (site-d s))))
              (sort site<? (filter (lambda (s) (> (site-d s) 0)) big)))
    ;; DM: the model, against MUT.
    (part "chain-all" (sum site-failed ss) ns-per-failed)
    (part "chain-k12" (sum site-failed big) ns-per-failed)
    (part "tree-bound" (sum tree-saving big) ns-per-failed)
    (part "d221-k20" (sum site-d (filter (lambda (s) (k-at-least? s 20)) ss)) ns-tree-k20)
    (part "worst-all" (sum site-d ss) ns-worst)
    (part "worst-k12" (sum site-d big) ns-worst)
    (when (> bad 0) (exit 1))))

(main (command-line-arguments))
