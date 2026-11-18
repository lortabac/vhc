;;; Tests for (vhc core pretty): a golden layout, short entries, atoms
;;; that hold ( or spaces, and two properties on every line of every
;;; pass fixture: the layout undoes to the canonical line, and a line
;;; over the width has no space left to break at.
(import (chezscheme) (tests harness) (vhc std)
        (vhc core pretty)
        (vhc core read))

;;; Helpers

(define (cat . xs) (apply string-append xs))

(define (lines . xs) (apply string-append (map (lambda (x) (string-append x "\n")) xs)))

(define (ends-with? str suffix)
  (let ([n (string-length str)] [m (string-length suffix)])
    (and (>= n m) (string=? (substring str (- n m) n) suffix))))

(define (pretty line width)
  (call-with-string-output-port (lambda (out) (pretty-entry out line width))))

;; The lines of text, without their LFs.
(define (split text)
  (let loop ([i 0] [start 0] [acc '()])
    (cond
      [(= i (string-length text))
       (reverse (if (= start i) acc (cons (substring text start i) acc)))]
      [(char=? (string-ref text i) #\newline)
       (loop (+ i 1) (+ i 1) (cons (substring text start i) acc))]
      [else (loop (+ i 1) start acc)])))

;; The pretty text back as one line: each LF and the spaces after it
;; become one space, and the final LF goes.
(define (undo text)
  (let ([body (substring text 0 (- (string-length text) 1))])
    (call-with-string-output-port
     (lambda (out)
       (let copy ([i 0])
         (when (< i (string-length body))
           (let ([c (string-ref body i)])
             (cond
               [(char=? c #\newline)
                (put-char out #\space)
                (let skip-indent ([j (+ i 1)])
                  (if (and (< j (string-length body))
                           (char=? (string-ref body j) #\space))
                      (skip-indent (+ j 1))
                      (copy j)))]
               [else
                (put-char out c)
                (copy (+ i 1))]))))))))

;; The index after the atom at i (a string, #vu8(…), or up to a space
;; or a )).
(define (atom-end s i)
  (cond
    [(char=? (string-ref s i) #\")
     (let string-end ([j (+ i 1)])
       (cond
         [(char=? (string-ref s j) #\\) (string-end (+ j 2))]
         [(char=? (string-ref s j) #\") (+ j 1)]
         [else (string-end (+ j 1))]))]
    [(and (<= (+ i 5) (string-length s)) (string=? (substring s i (+ i 5)) "#vu8("))
     (let bytes-end ([j i])
       (if (char=? (string-ref s j) #\)) (+ j 1) (bytes-end (+ j 1))))]
    [else
     (let bare-end ([j i])
       (if (or (= j (string-length s)) (memv (string-ref s j) '(#\space #\))))
           j
           (bare-end (+ j 1))))]))

;; Is line, after its indent, (s, then atoms with one space between
;; them, then )s? Such a line has no space left to break at. () counts
;; as an atom.
(define (unbreakable? line)
  (let* ([n (string-length line)]
         [start (let skip-opens ([i 0])
                  (cond
                    [(and (< i n) (char=? (string-ref line i) #\space))
                     (skip-opens (+ i 1))]
                    [(and (< (+ i 1) n) (char=? (string-ref line i) #\()
                          (not (char=? (string-ref line (+ i 1)) #\))))
                     (skip-opens (+ i 1))]
                    [else i]))])
    ;; atom?: an atom is expected here.
    (let atoms ([i start] [atom? #t])
      (cond
        [(= i n) (not atom?)]
        [(char=? (string-ref line i) #\)) (and (not atom?) (atoms (+ i 1) #f))]
        [(char=? (string-ref line i) #\space) (and (not atom?) (atoms (+ i 1) #t))]
        [(char=? (string-ref line i) #\()
         (and atom? (< (+ i 1) n) (char=? (string-ref line (+ i 1)) #\))
              (atoms (+ i 2) #f))]
        [else (and atom? (atoms (atom-end line i) #f))]))))

;; The width of line without its trailing )s.
(define (width-without-closes line)
  (let loop ([n (string-length line)])
    (if (and (> n 0) (char=? (string-ref line (- n 1)) #\)))
        (loop (- n 1))
        n)))

;;; Golden

(define golden-entry
  (cat "(nonrec (id (l \"f (x y)\" 0) (tnum 0) lifted #f)"
       " (lam ((id (l \"x\" 1) (tnum 0) int #f) (id (l \"y\" 2) (tnum 0) int #f))"
       " (case (var (l \"x\" 1)) (id (l \"ds\" 3) (tnum 0) int #f) (tnum 0)"
       " ((alt default () (var (l \"y\" 2)))"
       " (alt (alit (num int 1)) () (lit (string #vu8(1 2 3))))))))"))

(check-equal! "golden: the entry reads" #t
              (let-values ([(v ds) (read-fragment read-bind golden-entry)])
                (and v #t)))

(check-equal! "golden: width 40"
              (lines
               "(nonrec"
               "  (id"
               "    (l \"f (x y)\" 0)"
               "    (tnum 0)"
               "    lifted"
               "    #f)"
               "  (lam"
               "    ((id (l \"x\" 1) (tnum 0) int #f)"
               "     (id (l \"y\" 2) (tnum 0) int #f))"
               "    (case"
               "      (var (l \"x\" 1))"
               "      (id (l \"ds\" 3) (tnum 0) int #f)"
               "      (tnum 0)"
               "      ((alt default () (var (l \"y\" 2)))"
               "       (alt"
               "         (alit (num int 1))"
               "         ()"
               "         (lit (string #vu8(1 2 3))))))))")
              (pretty golden-entry 40))

;;; Small cases

(check-equal! "short entry: unchanged" "(tnum 0)\n" (pretty "(tnum 0)" 90))
(check-equal! "short entry: width 0" "(tnum 0)\n" (pretty "(tnum 0)" 0))
(check-equal! "exactly the width: a list stays" "(tv (l \"a\" 0))\n"
              (pretty "(tv (l \"a\" 0))" 14))
(check-equal! "one over the width: broken" "(tv\n  (l \"a\" 0))\n"
              (pretty "(tv (l \"a\" 0))" 13))
(check-equal! "all atoms: never broken" "(tnum 10)\n" (pretty "(tnum 10)" 3))
;; #vu8(…) and a string holding ( are atoms: they stay on the head line.
(check-equal! "#vu8 is one atom" "(string #vu8(1 2 3))\n"
              (pretty "(string #vu8(1 2 3))" 5))
(check-equal! "string with ( and spaces is one atom" "(tstr \"a ( b) \\\" c\")\n"
              (pretty "(tstr \"a ( b) \\\" c\")" 5))
(check-equal! "string with ( and spaces, on its own line"
              "(lam ()\n  (tstr \"a ( b) \\\" c\"))\n"
              (pretty "(lam () (tstr \"a ( b) \\\" c\"))" 5))
(check-equal! "leading atoms stay on the head line"
              (lines "(e \"main\" \"Mod\" \"occ\")")
              (pretty "(e \"main\" \"Mod\" \"occ\")" 5))
(check-equal! "headless list" "((tnum 0)\n (tnum 1))\n" (pretty "((tnum 0) (tnum 1))" 12))
(check-error! "unbalanced: one ( too many" (lambda () (pretty "(tnum 0" 90)))
(check-error! "unbalanced: one ) too many" (lambda () (pretty "(tnum 0))" 90)))
(check-error! "unbalanced: a ( inside an atom" (lambda () (pretty "(a(b)" 90)))
(check-equal! "the guard of the ( test: balanced" "(a (b))\n" (pretty "(a (b))" 90))
(check-error! "two entries" (lambda () (pretty "(tnum 0) (tnum 1)" 90)))
(check-equal! "the guard of the error tests: good text" "(tnum 0)\n"
              (pretty "(tnum 0)" 90))
(check-equal! "pretty-width" 90 pretty-width)

;;; Properties on the pass fixtures

(define pass-dir "tests/core/sexp/pass")

(define pass-lines
  (apply append
         (map (lambda (f) (split (read-file->string (cat pass-dir "/" f))))
              (list-sort string<? (filter (lambda (f) (ends-with? f ".vcore"))
                                          (directory-list pass-dir))))))

(check! "pass fixtures: more than 100 lines" (> (length pass-lines) 100))

(for-each
 (lambda (width)
   (let ([outs (map (lambda (l) (pretty l width)) pass-lines)])
     (check-equal! (format "undo at width ~a" width) '()
                   (filter (lambda (p) (not (string=? (car p) (undo (cdr p)))))
                           (map cons pass-lines outs)))
     (check-equal! (format "long lines are unbreakable at width ~a" width) '()
                   (filter (lambda (l) (and (> (width-without-closes l) width)
                                            (not (unbreakable? l))))
                           (apply append (map split outs))))
     (check-equal! (format "same output twice at width ~a" width) outs
                   (map (lambda (l) (pretty l width)) pass-lines))))
 '(20 40 90))

;; Some lines do break at 90, so the checks above see real layouts.
(check! "some fixture lines break at 90"
        (exists (lambda (l) (> (length (split (pretty l 90))) 1)) pass-lines))

;; The unbreakable? check itself: a space before a list ("(a (b) c)")
;; or between two lists ("(a b) (c d)") is a place to break, so not
;; unbreakable. A head with atoms and )s, and a run of ( with a head,
;; are.
(check-equal! "unbreakable?: cases" '(#f #t #t #f)
              (map unbreakable?
                   '("  (a (b) c)" "  (e \"x y\" 1)))" "((id" "(a b) (c d)")))
