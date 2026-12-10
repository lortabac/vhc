;;; The profile rows of one program for profile.sh (S07.T04b). Usage:
;;;   scheme --script prof-rows.ss PROG SRC DUMP STATS [GHC-STATS]
;;;   PROG       the program's name, the rows' second column
;;;   SRC        the runtime sources the counts point at: F/vhc of the
;;;              trunk root (absolute, as the dump's paths)
;;;   DUMP       hook.ss's dump, "count<TAB>path<TAB>bfp<TAB>efp"
;;;   STATS      VHC's +RTS -s file (unprofiled if there is one)
;;;   GHC-STATS  GHC's +RTS -s file of the same mode, if any
;;; stdout: the rows (README.md, "Profile rows"), tab separated.
;;; Exit 0, or 2 on a bad argument or file.
;;;
;;; Counts: one place may have several dump entries (inlined copies,
;;; several objects). We sum them. A define's entries is the largest
;;; count among the expressions right in its lambda body. That is its
;;; number of calls, inlined ones included. For a case-lambda, the
;;; clauses are summed. A define with no lambda gets its value's count.
;;; Spike code: lists as small tuples and car/cadr on them, which
;;; STYLE.md doesn't allow in checked code.
(import (chezscheme))

(define (die msg)
  (display (string-append "prof-rows.ss: " msg "\n") (current-error-port))
  (exit 2))

;;; Text helpers

;; The fields of line, split at tabs.
(define (split-tabs line)
  (let loop ([i 0] [start 0] [acc '()])
    (cond
      [(= i (string-length line))
       (reverse (cons (substring line start i) acc))]
      [(char=? (string-ref line i) #\tab)
       (loop (+ i 1) (+ i 1) (cons (substring line start i) acc))]
      [else (loop (+ i 1) start acc)])))

(define (starts-with? str prefix)
  (and (>= (string-length str) (string-length prefix))
       (string=? (substring str 0 (string-length prefix)) prefix)))

;; The index of sub in str at or after i, or #f.
(define (string-index str sub i)
  (let ([n (string-length str)] [m (string-length sub)])
    (let loop ([i i])
      (cond
        [(> (+ i m) n) #f]
        [(string=? (substring str i (+ i m)) sub) i]
        [else (loop (+ i 1))]))))

;; The lines of the file at path.
(define (file-lines path)
  (call-with-input-file path
    (lambda (p)
      (let loop ([acc '()])
        (let ([line (get-line p)])
          (if (eof-object? line)
              (reverse acc)
              (loop (cons line acc))))))))

;; A vector of the line number (from 1) of each char of text, and one
;; more slot for the end.
(define (line-table text)
  (let ([v (make-vector (+ (string-length text) 1) 1)])
    (let loop ([i 0] [n 1])
      (when (< i (string-length text))
        (vector-set! v i n)
        (loop (+ i 1)
              (if (char=? (string-ref text i) #\newline) (+ n 1) n))))
    v))

;;; The dump

;; path -> hashtable (bfp . efp) -> count, summed.
(define (read-dump path)
  (let ([files (make-hashtable string-hash string=?)])
    (for-each
     (lambda (line)
       (let ([fs (split-tabs line)])
         (unless (= (length fs) 4) (die (string-append "bad dump line: " line)))
         (let ([count (string->number (car fs))]
               [bfp (string->number (caddr fs))]
               [efp (string->number (cadddr fs))])
           (unless (and count bfp efp) (die (string-append "bad dump line: " line)))
           (let ([t (or (hashtable-ref files (cadr fs) #f)
                        (let ([t (make-hashtable equal-hash equal?)])
                          (hashtable-set! files (cadr fs) t)
                          t))])
             (hashtable-update! t (cons bfp efp) (lambda (n) (+ n count)) 0)))))
     (file-lines path))
    files))

;;; The sources

;; One define of a runtime library. file: its file, relative to SRC's
;; parent (vhc/runtime/thunk.sls). name, bfp, efp: its name and span.
;; clauses: the body annotations, one list per lambda clause, when
;; the define has a lambda (its own, or a lambda or case-lambda
;; value); else '(). ann: the value's annotation, or the whole define
;; when it has its own lambda.
(define-record-type def
  (fields file name bfp efp clauses ann))

(define (ann-bfp a) (source-object-bfp (annotation-source a)))

(define (ann-efp a) (source-object-efp (annotation-source a)))

;; The list inside annotation a (its elements are annotations), or
;; '() when a is not a list.
(define (ann-list a)
  (let ([e (if (annotation? a) (annotation-expression a) a)])
    (if (pair? e) e '())))

;; a without annotations. The reader leaves some parts bare (the
;; quote of 'x): those come back as they are.
(define (strip a)
  (if (annotation? a) (annotation-stripped a) a))

;; The head symbol of the list annotation a, or #f.
(define (ann-head a)
  (let ([l (ann-list a)])
    (and (pair? l)
         (let ([h (strip (car l))])
           (and (symbol? h) h)))))

;; The proper part of the list l.
(define (proper-part l)
  (if (pair? l) (cons (car l) (proper-part (cdr l))) '()))

;; The body clauses of the lambda or case-lambda annotation v, or #f.
(define (lambda-clauses v)
  (case (ann-head v)
    [(lambda) (list (proper-part (cddr (ann-list v))))]
    [(case-lambda)
     (map (lambda (c) (proper-part (cdr (ann-list c))))
          (proper-part (cdr (ann-list v))))]
    [else #f]))

;; The def of the body form a of file, or #f when a is not a define.
(define (form->def file a)
  (let ([l (proper-part (ann-list a))])
    (and (eq? (ann-head a) 'define)
         (>= (length l) 2)
         (let ([target (cadr l)])
           (cond
             [(pair? (ann-list target))
              (make-def file (symbol->string (ann-head target)) (ann-bfp a) (ann-efp a)
                        (list (cddr l)) a)]
             [(and (= (length l) 3) (symbol? (strip target)))
              (let ([v (caddr l)])
                (make-def file (symbol->string (strip target))
                          (ann-bfp a) (ann-efp a) (or (lambda-clauses v) '()) v))]
             [else #f])))))

;; The defs in the body form a: a itself if it is a define, else the
;; defines inside it (meta-cond, begin, ...), outermost ones only, in
;; text order.
(define (form->defs file a)
  (cond
    [(form->def file a) => list]
    [else
     (fold-right (lambda (b acc) (append (form->defs file b) acc))
                 '()
                 (proper-part (ann-list a)))]))

;; The defs of the library in the file at path (named file).
(define (read-defs path file)
  (let* ([bp (open-file-input-port path)]
         [sfd (make-source-file-descriptor path bp #t)]
         [tp (transcoded-port bp (make-transcoder (utf-8-codec)))])
    (let-values ([(a pos) (get-datum/annotations tp sfd 0)])
      (close-port tp)
      (unless (eq? (ann-head a) 'library) (die (string-append path ": not a library")))
      (let ([body (list-tail (proper-part (ann-list a)) 4)])
        (fold-right (lambda (b acc) (append (form->defs file b) acc)) '() body)))))

;; The count of annotation a in the counts t, 0 if none.
(define (ann-count t a)
  (if (annotation? a)
      (hashtable-ref t (cons (ann-bfp a) (ann-efp a)) 0)
      0))

;; A define's entries (see the header).
(define (def-entries t d)
  (if (null? (def-clauses d))
      (ann-count t (def-ann d))
      (apply +
             (map (lambda (body)
                    (fold-left max 0
                               (map (lambda (a)
                                      (if (eq? (ann-head a) 'define) 0 (ann-count t a)))
                                    body)))
                  (def-clauses d)))))

;; The first annotation under a (preorder) whose datum is equal? to
;; datum, or #f.
(define (find-ann a datum)
  (cond
    [(and (annotation? a) (equal? (annotation-stripped a) datum)) a]
    [else
     (let loop ([l (if (annotation? a) (annotation-expression a) a)])
       (cond
         [(pair? l) (or (find-ann (car l) datum) (loop (cdr l)))]
         [else #f]))]))

;;; Counted defines

;; A def with its counts table (the dump's table of its file) and its
;; entries.
(define-record-type counted
  (fields def table entries))

;; The counted define name of file, or #f. The first one in text
;; order: a name defined in several meta-cond arms (prims.sls has
;; arity-mask twice) gives the first arm, so the arm used in the build
;; must come first. Only arity-mask is like that today, and the model
;; doesn't read it.
(define (find-counted cs file name)
  (find (lambda (c) (and (string=? (def-file (counted-def c)) file)
                         (string=? (def-name (counted-def c)) name)))
        cs))

;; The entries of define name of file, 0 if none.
(define (count-of cs file name)
  (let ([c (find-counted cs file name)])
    (if c (counted-entries c) 0)))

;; The entries of the defines names of file, summed.
(define (sum-of cs file names)
  (apply + (map (lambda (n) (count-of cs file n)) names)))

;; The count of the first expression equal? to datum inside define
;; name of file, 0 if none.
(define (probe cs file name datum)
  (let* ([c (find-counted cs file name)]
         [a (and c (find-ann (def-ann (counted-def c)) datum))])
    (if a (ann-count (counted-table c) a) 0)))

;; The probes of probe-list (file name datum), summed.
(define (probe-sum cs probe-list)
  (apply + (map (lambda (p) (probe cs (car p) (cadr p) (caddr p))) probe-list)))

;;; Stats

;; A number of the -s line that has key, commas dropped: the first one
;; on the line, or with in-parens? the first one after the first "(".
;; #f if no line has key.
(define (stats-number lines key in-parens?)
  (let ([line (find (lambda (l) (string-index l key 0)) lines)])
    (and line
         (let* ([start (if in-parens?
                           (let ([i (string-index line "(" 0)]) (and i (+ i 1)))
                           0)]
                [chars (and start
                            (let loop ([i start] [acc '()] [seen? #f])
                              (cond
                                [(= i (string-length line)) (reverse acc)]
                                [else
                                 (let ([c (string-ref line i)])
                                   (cond
                                     [(or (char-numeric? c) (char=? c #\.))
                                      (loop (+ i 1) (cons c acc) #t)]
                                     [(and seen? (char=? c #\,)) (loop (+ i 1) acc #t)]
                                     [seen? (reverse acc)]
                                     [else (loop (+ i 1) acc #f)]))])))])
           (and chars (pair? chars) (string->number (list->string chars)))))))

;; (bytes mut-s gc-s) of the -s file at path. The times are the
;; elapsed ones. A part is #f when its line is missing.
(define (read-stats path)
  (let ([lines (file-lines path)])
    (list (stats-number lines "bytes allocated in the heap" #f)
          (stats-number lines "MUT     time" #t)
          (stats-number lines "GC      time" #t))))

;;; The model

;; The unit costs, ns per count (README.md, "Profile method"). From
;; D221 (2) and (4), except the primops: D222 gives no cost per
;; primop, so those three are guesses, the least sure part.
(define model
  '(("force-claim" 5.5 "thunk forced the first time: claim, link, update, and its build")
    ("whnf-evaluated" 1.1 "force-thunk on an evaluated thunk")
    ("whnf-value" 0.18 "whnf on a value")
    ("apply-fast" 1.4 "apply1..4, but not over-applications")
    ("apply-over" 6.4 "over-application: an applyN-slow that calls applyK again")
    ("apply-fn" 9.5 "apply-fn: 5 args or more")
    ("pap-table" 5.0 "pap1..4: table PAP built")
    ("pap-wrapper" 42.0 "pap-rest: wrapper PAP built")
    ("prim-compare" 1.0 "compare primops: assumed, not measured")
    ("prim-int-add-sub" 2.0 "prim:+^ and prim:-^: assumed, not measured")
    ("prim-other" 2.0 "every other primop: assumed, not measured")))

(define thunk-file "vhc/runtime/thunk.sls")

(define apply-file "vhc/runtime/apply.sls")

(define int-file "vhc/runtime/primops-int.sls")

;; The nested calls of the over-applications in apply2..4-slow.
(define over-probes
  (map (lambda (p) (cons apply-file p))
       '(("apply2-slow" (apply1 (f x1) x2))
         ("apply3-slow" (apply2 (f x1) x2 x3))
         ("apply3-slow" (apply1 (f x1 x2) x3))
         ("apply4-slow" (apply3 (f x1) x2 x3 x4))
         ("apply4-slow" (apply2 (f x1 x2) x3 x4))
         ("apply4-slow" (apply1 (f x1 x2 x3) x4)))))

;; Is name (prim:==^, prim:eqWord^) a compare primop?
(define (compare-primop? name)
  (and (starts-with? name "prim:")
       (let ([base (list->string
                    (filter (lambda (c) (not (char=? c #\^)))
                            (string->list (substring name 5 (string-length name)))))])
         (or (member base '("==" "/=" "<" "<=" ">" ">="))
             (and (>= (string-length base) 3)
                  (member (substring base 0 2) '("eq" "ne" "lt" "le" "gt" "ge"))
                  (char-upper-case? (string-ref base 2)))))))

;; The counts of the model's parts, as (part . count).
(define (model-counts cs)
  (let* ([whnf (count-of cs thunk-file "whnf")]
         [whnf-thunk (probe cs thunk-file "whnf" '(force-thunk v))]
         [apply-n (sum-of cs apply-file '("apply1" "apply2" "apply3" "apply4"))]
         [over (probe-sum cs over-probes)]
         [prims (filter (lambda (c)
                          (starts-with? (def-file (counted-def c))
                                        "vhc/runtime/primops-"))
                        cs)]
         [compares (apply + (map counted-entries
                                 (filter (lambda (c)
                                           (compare-primop? (def-name (counted-def c))))
                                         prims)))]
         [add-sub (sum-of cs int-file '("prim:+^" "prim:-^"))]
         [prim-all (apply + (map counted-entries prims))])
    (list (cons "force-claim" (probe cs thunk-file "force-thunk"
                                     '(thunk-code-set! t the-blackhole)))
          (cons "whnf-evaluated" (probe cs thunk-file "force-thunk" '(not code)))
          (cons "whnf-value" (- whnf whnf-thunk))
          ;; An over-application's outer and nested applyN entries
          ;; are both in apply-n: apply-over pays for the two.
          (cons "apply-fast" (- apply-n (* 2 over)))
          (cons "apply-over" over)
          (cons "apply-fn" (count-of cs apply-file "apply-fn"))
          (cons "pap-table" (sum-of cs apply-file '("pap1" "pap2" "pap3" "pap4")))
          (cons "pap-wrapper" (count-of cs apply-file "pap-rest"))
          (cons "prim-compare" compares)
          (cons "prim-int-add-sub" add-sub)
          (cons "prim-other" (- prim-all compares add-sub)))))

;;; Output

(define (row . fields)
  (let loop ([fs fields] [first? #t])
    (unless (null? fs)
      (unless first? (display "\t"))
      (display (car fs))
      (loop (cdr fs) #f)))
  (newline))

;; x with 3 decimals.
(define (three-decimals x)
  (let* ([n (exact (round (* (abs x) 1000)))]
         [s (number->string (remainder n 1000))])
    (string-append (if (< x 0) "-" "")
                   (number->string (quotient n 1000)) "."
                   (make-string (- 3 (string-length s)) #\0) s)))

;; ms as a percent of mut (s), or n/a.
(define (pct-of-mut ms mut)
  (if (and mut (> mut 0)) (three-decimals (/ (* 100 ms) (* 1000 mut))) "n/a"))

;; Does counted a sort before b: more entries first, then by file and
;; name?
(define (counted<? a b)
  (let ([ka (string-append (def-file (counted-def a)) " " (def-name (counted-def a)))]
        [kb (string-append (def-file (counted-def b)) " " (def-name (counted-def b)))])
    (or (> (counted-entries a) (counted-entries b))
        (and (= (counted-entries a) (counted-entries b)) (string<? ka kb)))))

;; The PX rows: the 200 busiest lines of the files paths, as
;; file:line, each the largest entry that starts on the line.
(define (line-rows prog dump paths file-of)
  (let ([lines (make-hashtable string-hash string=?)])
    (for-each
     (lambda (p)
       (let* ([text (call-with-input-file p get-string-all)]
              [line-of (line-table text)]
              [t (hashtable-ref dump p #f)])
         (vector-for-each
          (lambda (k)
            (let* ([line (vector-ref line-of (min (car k) (string-length text)))]
                   [key (string-append (file-of p) ":" (number->string line))])
              (hashtable-update! lines key (lambda (n) (max n (hashtable-ref t k 0))) 0)))
          (hashtable-keys t))))
     paths)
    (let-values ([(ks vs) (hashtable-entries lines)])
      (let ([all (sort (lambda (a b)
                         (or (> (cdr a) (cdr b))
                             (and (= (cdr a) (cdr b)) (string<? (car a) (car b)))))
                       (map cons (vector->list ks) (vector->list vs)))])
        (for-each (lambda (e) (row "PX" prog (car e) (cdr e)))
                  (list-head all (min 200 (length all))))))))

(define (main args)
  (unless (<= 4 (length args) 5)
    (die "usage: prof-rows.ss PROG SRC DUMP STATS [GHC-STATS]"))
  (let* ([prog (list-ref args 0)]
         [src (list-ref args 1)]
         [dump (read-dump (list-ref args 2))]
         [stats (read-stats (list-ref args 3))]
         [ghc (and (= (length args) 5) (read-stats (list-ref args 4)))]
         [parent (path-parent src)]
         [paths (filter (lambda (p) (starts-with? p (string-append src "/")))
                        (sort string<? (vector->list (hashtable-keys dump))))])
    (define (file-of p)
      (substring p (+ (string-length parent) 1) (string-length p)))
    (define (table-of d)
      (hashtable-ref dump (string-append parent "/" (def-file d)) #f))
    (define (counted-of d)
      (let ([t (table-of d)])
        (make-counted d t (def-entries t d))))
    (when (null? paths) (die (string-append "no counts under " src)))
    (let* ([cs (map counted-of (apply append (map (lambda (p) (read-defs p (file-of p)))
                                                  paths)))]
           [mut (cadr stats)]
           [gc (caddr stats)]
           [bytes (car stats)])
      (unless (> (count-of cs thunk-file "force-thunk") 0)
        (die "no force-thunk entries: was the runtime profiled?"))
      ;; P: every define that ran, most entries first.
      (for-each (lambda (c)
                  (row "P" prog (def-file (counted-def c)) (def-name (counted-def c))
                       (counted-entries c)))
                (sort counted<? (filter (lambda (c) (> (counted-entries c) 0)) cs)))
      ;; PB: the probes.
      (row "PB" prog "force-thunk-claim"
           (probe cs thunk-file "force-thunk" '(thunk-code-set! t the-blackhole)))
      (row "PB" prog "force-thunk-not-procedure"
           (probe cs thunk-file "force-thunk" '(not code)))
      (row "PB" prog "whnf-on-thunk" (probe cs thunk-file "whnf" '(force-thunk v)))
      (row "PB" prog "over-application" (probe-sum cs over-probes))
      ;; G: the -s numbers.
      (when bytes (row "G" prog "vhc-bytes-allocated" bytes))
      (when mut (row "G" prog "vhc-mut-s" (three-decimals mut)))
      (when gc (row "G" prog "vhc-gc-s" (three-decimals gc)))
      (when (and mut gc (> (+ mut gc) 0))
        (row "G" prog "vhc-gc-pct" (three-decimals (/ (* 100 gc) (+ mut gc)))))
      (when (and ghc (car ghc))
        (row "G" prog "ghc-bytes-allocated" (car ghc))
        (when (and bytes (> (car ghc) 0))
          (row "G" prog "alloc-ratio" (three-decimals (/ bytes (car ghc))))))
      ;; M: the model, one row per part, then the sum against MUT.
      (let* ([counts (model-counts cs)]
             [total (fold-left
                     (lambda (acc m)
                       (let* ([n (cdr (assoc (car m) counts))]
                              [ms (/ (* n (cadr m)) 1e6)])
                         (row "M" prog (car m) n (cadr m) (three-decimals ms)
                              (pct-of-mut ms mut))
                         (+ acc ms)))
                     0 model)])
        (row "MSUM" prog (three-decimals total) (pct-of-mut total mut)))
      (line-rows prog dump paths file-of))))

(main (command-line-arguments))
