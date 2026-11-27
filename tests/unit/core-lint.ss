;;; Tests for (vhc core lint), in-process: every golden reads and
;;; lints with no diag; on every golden, the entry lines and the paths
;;; of every NAME the walk meets; the worker hooks; the diag cap and
;;; order; own names; scoping, arity, case and rep cases that the
;;; fixtures don't cover.
(import (chezscheme) (tests harness) (tests unit-util) (tests core-util)
        (vhc match)
        (vhc core read)
        (vhc core print)
        (vhc core lint)
        (only (vhc core text) path-column diag->line)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types core_file) cf:))

;;; Helpers

;; The vcore of text, or #f; and its diag lines.
(define (read-text path text)
  (let-values ([(v diags) (read-core-text path text)])
    (values v (map diag->line diags))))

;; The lint diag lines of text, which must read.
(define (lint-lines path text)
  (let-values ([(v diags) (read-text path text)])
    (if v
        (map diag->line (lint-vcore path v))
        (list 'does-not-read diags))))

;; The text of lines, each with its LF.
(define (lines . xs)
  (apply string-append (map (lambda (x) (string-append x "\n")) xs)))

;; The 1-based columns where (e " or (l " starts in line.
(define (name-columns line)
  (let ([n (string-length line)])
    (let loop ([i 0] [acc '()])
      (cond
        [(> (+ i 4) n) (reverse acc)]
        [(or (string=? (substring line i (+ i 4)) "(e \"")
             (string=? (substring line i (+ i 4)) "(l \""))
         (loop (+ i 1) (cons (+ i 1) acc))]
        [else (loop (+ i 1) acc)]))))

;;; Every golden

(define goldens
  (map (lambda (r) (string-append golden-dir "/" r)) (vcore-files golden-dir)))

(check! "at least 30 goldens" (>= (length goldens) 30))

;; Entry lines: for-each-place gives lines 3 … n in order, and each
;; place prints the file's line.
(define (check-places! path file-lines v)
  (let* ([places (let ([acc '()])
                   (for-each-place (lambda (p) (set! acc (cons p acc))) v)
                   (reverse acc))]
         [n (vector-length file-lines)])
    (check-equal! (string-append path ": one place per entry line")
                  (iota (- n 2))
                  (map (lambda (p) (- (place-line p) 3)) places))
    (check-equal! (string-append path ": each place prints its line") '()
                  (filter (lambda (x) x)
                          (map (lambda (p)
                                 (let ([line (place-line p)])
                                   (and (<= 1 line n)
                                        (not (string=? ((place-text-thunk p))
                                                       (vector-ref file-lines
                                                                   (- line 1))))
                                        line)))
                               places)))))

;; The walk's NAMEs: on each line, path-column of their paths gives
;; exactly the columns of the (e " and (l " in the line, and the NAME
;; printed is the text there. Canonical strings write " as \", so
;; neither pattern can be inside a string. Returns how many NAMEs.
(define (check-names! path file-lines v)
  (let ([by-line (make-eqv-hashtable)]
        [count 0]
        [bad '()])
    (lint-for-each-name
     (lambda (line p name)
       (set! count (+ count 1))
       (hashtable-update! by-line line (lambda (xs) (cons (cons p name) xs)) '()))
     v)
    (let loop ([k 3])
      (when (<= k (vector-length file-lines))
        (let* ([text (vector-ref file-lines (- k 1))]
               [found (hashtable-ref by-line k '())]
               [cols (map (lambda (pn) (path-column text (car pn))) found)])
          (unless (equal? (list-sort < cols) (name-columns text))
            (set! bad (cons (list k 'columns (list-sort < cols) (name-columns text))
                            bad)))
          (for-each (lambda (pn col)
                      (let* ([printed (print-fragment print-name (cdr pn))]
                             [end (+ col -1 (string-length printed))])
                        (unless (and (<= end (string-length text))
                                     (string=? printed (substring text (- col 1) end)))
                          (set! bad (cons (list k 'name (car pn) printed) bad)))))
                    found cols))
        (loop (+ k 1))))
    (check-equal! (string-append path ": NAME paths") '() (reverse bad))
    count))

(define names-probed
  (fold-left
   (lambda (total path)
     (let ([text (slurp path)])
       (let-values ([(v diags) (read-text path text)])
         (check-equal! (string-append path ": reads") '() diags)
         (cond
           [v
            (check-equal! (string-append path ": lints clean") '()
                          (map diag->line (lint-vcore path v)))
            (let ([file-lines (list->vector (split-lines text))])
              (check-places! path file-lines v)
              (+ total (check-names! path file-lines v)))]
           [else total]))))
   0
   goldens))

(check! (format "goldens: ~a NAME paths probed" names-probed) (> names-probed 10000))

;;; Worker types and reps

;; Names as text: (e UNIT MODULE OCC), one of ghc-internal, one of
;; main's M, one of u's M.
(define (e-text unit module occ) (format "(e ~s ~s ~s)" unit module occ))

(define (ghc module occ)
  (e-text "ghc-internal" (string-append "GHC.Internal." module) occ))

(define (m-name occ) (e-text "main" "M" occ))

(define (u-name occ) (e-text "u" "M" occ))

;; (tcon K (tprom BoxedRep (tprom LEVITY))).
(define (boxed-kind k levity)
  (string-append "(tcon " k " (tprom " (ghc "Types" "BoxedRep")
                 " (tprom " (ghc "Types" levity) ")))"))

(define lifted-kind (boxed-kind (ghc "Prim" "TYPE") "Lifted"))

(define unlifted-kind (boxed-kind (ghc "Prim" "TYPE") "Unlifted"))

;; The worker type and rep of the first CON of the decl text, printed.
;; A rep of none is "none".
(define (worker-of text)
  (let-values ([(d diags) (read-fragment read-decl text)])
    (unless d (error 'worker-of "does not read" diags text))
    (let-values ([(name tcbs kind con)
                  (match d
                    [(core:data name tcbs kind datacons)
                     (values name tcbs kind (car datacons))]
                    [(core:class name tcbs kind _ con _) (values name tcbs kind con)]
                    [else (error 'worker-of "no data or class" text)])])
      (list (print-fragment print-ty (worker-type name tcbs con))
            (let ([r (worker-rep kind con)])
              (if r (print-fragment print-rep r) "none"))))))

(define t-name (u-name "T"))

(define a-tv "(tv (l \"a\" 0))")

(define a-tcb (string-append "((tcb (tybndr (l \"a\" 0) " lifted-kind ") anon))"))

;; (data T TCBS KIND (CON)), the CON named and with the worker A or
;; MkT, with EX and REPARGS (texts of lists) and result RES.
(define (data-text tcbs kind occ ex res repargs)
  (string-append "(data " t-name " " tcbs " " kind
                 " ((con " (u-name occ) " 1 " ex " () () " res " " (u-name occ)
                 " " repargs " #f)))"))

(define t-res (string-append "(tcon " t-name ")"))

(define t-a-res (string-append "(tcon " t-name " " a-tv ")"))

(define int-hash (string-append "(tcon " (u-name "Int#") ")"))

(check-equal! "worker: a nullary CON"
              (list t-res "lifted")
              (worker-of (data-text "()" lifted-kind "A" "()" t-res "()")))

(check-equal! "worker: REPARGs, after the TCB foralls"
              (list (string-append
                     "(forall (tybndr (l \"a\" 0) " lifted-kind ") specified"
                     " (arrow tt many " a-tv
                     " (arrow tt many " int-hash " " t-a-res ")))")
                    "lifted")
              (worker-of (data-text a-tcb lifted-kind "MkT" "()" t-a-res
                                    (string-append "((reparg " a-tv " lifted #f)"
                                                   " (reparg " int-hash " int #t))"))))

(check-equal! "worker: an existential, after the TCBs"
              (list (string-append
                     "(forall (tybndr (l \"a\" 0) " lifted-kind ") specified"
                     " (forall (tybndr (l \"b\" 1) " lifted-kind ") specified"
                     " (arrow tt many (tv (l \"b\" 1)) " t-a-res ")))")
                    "lifted")
              (worker-of (data-text a-tcb lifted-kind "MkT"
                                    (string-append "((tybndr (l \"b\" 1) " lifted-kind
                                                   "))")
                                    t-a-res
                                    "((reparg (tv (l \"b\" 1)) lifted #f))")))

;; The rep of a nullary worker of a data of kind.
(define (nullary-rep kind)
  (cadr (worker-of (data-text "()" kind "A" "()" t-res "()"))))

(check-equal! "worker rep: BoxedRep Unlifted" "unlifted" (nullary-rep unlifted-kind))
(check-equal! "worker rep: CONSTRAINT of BoxedRep Lifted" "lifted"
              (nullary-rep (boxed-kind (ghc "Prim" "CONSTRAINT") "Lifted")))
(check-equal! "worker rep: an odd kind is unknown" "none"
              (nullary-rep (string-append "(tcon " (u-name "Type") ")")))
(check-equal! "worker rep: TYPE of another module is unknown" "none"
              (nullary-rep (boxed-kind (u-name "TYPE") "Lifted")))
(check-equal! "worker rep: a REPARG makes it lifted, whatever the kind" "lifted"
              (let ([repargs (string-append "((reparg " t-res " lifted #f))")])
                (cadr (worker-of (data-text "()" unlifted-kind "A" "()" t-res repargs)))))

;;; The cap and the order

(define prelude-path "tests/core/lint/pass/prelude.vcore")

(define prelude (slurp prelude-path))

;; The prelude's lines with lines xs after the header.
(define (after-header . xs)
  (let ([ls (split-lines prelude)])
    (apply lines (append (list (car ls) (cadr ls)) xs (cddr ls)))))

(define int-type (string-append "(tcon " (ghc "Types" "Int") ")"))

(define x-line
  (string-append "(nonrec (id " (m-name "x") " " int-type " lifted #f)"
                 " (var " (m-name "x") "))"))

;; 26 x: 25 are bound twice, on lines 9 to 33. Only the first 20 found
;; are kept.
(check-equal! "cap: 20 diags, the first ones"
              (map (lambda (i)
                     (format "t:~a:13: error: ~a is bound twice (first on line 8)"
                             (+ i 9) (m-name "x")))
                   (iota 20))
              (lint-lines "t" (string-append prelude
                                             (apply lines (make-list 26 x-line)))))

;; Two specs with one NAME: the second is bound twice. specs are
;; declared last, so only this case meets the specs table.
(let* ([spec-head (string-append "(spec " (u-name "f") " () (lit (num int 1)) #f ")]
       [spec-line (string-append spec-head (m-name "$sf") ")")])
  (check-equal! "specs: one NAME twice"
                (list (format "t:9:~a: error: ~a is bound twice (first on line 8)"
                              (+ 1 (string-length spec-head)) (m-name "$sf")))
                (lint-lines "t" (string-append prelude (lines spec-line spec-line))))
  (check-equal! "specs: one NAME twice, twin" '()
                (lint-lines "t" (string-append prelude (lines spec-line)))))

;; Pass 1 finds the own extdecl (line 4) before the own extid (line 3).
;; The diags come back sorted.
(check-equal! "order: sorted by line"
              (list (format "t:3:8: error: extid ~a of this module ~a"
                            (m-name "c") "is not an unboxed worker")
                    (format "t:4:18: error: extdecl ~a of this module" (m-name "G")))
              (lint-lines "t" (after-header
                               (string-append "(extid " (m-name "c") " " int-type
                                              " lifted vanilla)")
                               (string-append "(extdecl (family " (m-name "G") " () "
                                              lifted-kind "))"))))

;; Two diags on one line (the data, line 3): the second CON repeats
;; the first's NAME and WORKER. Both diags, by column.
(let* ([con-a (lambda (tag)
                (string-append "(con " (m-name "A") " " tag " () () () (tcon "
                               (m-name "T") ") " (m-name "A") " () #f)"))]
       [head (string-append "(data " (m-name "T") " () " lifted-kind " (")]
       [data-line (string-append head (con-a "1") " " (con-a "2") "))")]
       ;; The columns of the second CON's NAME and WORKER.
       [con-col (+ (string-length head) (string-length (con-a "1")) 1 6)]
       [worker-col (+ con-col (- (string-length (con-a "2")) 5
                                 (string-length
                                  (string-append (m-name "A") " () #f)"))))])
  (check-equal! "order: two on one line, by column"
                (list (format "t:3:~a: error: constructor ~a is declared twice (~a)"
                              con-col (m-name "A") "first on line 3")
                      (format "t:3:~a: error: ~a is bound twice (first on line 3)"
                              worker-col (m-name "A")))
                (lint-lines "t" (after-header data-line))))

;;; Names of this module (D161)

(define lib-f (e-text "main" "Lib" "F"))

(define (not-own line col)
  (format "t:~a:~a: error: ~a is not a name of this module" line col lib-f))

(check-equal! "own names: a decl NAME" (list (not-own 3 9))
              (lint-lines "t" (after-header
                               (string-append "(family " lib-f " () " lifted-kind ")"))))

;; A data whose CON and WORKER are both lib-f.
(let* ([head (string-append "(data " (m-name "T") " () " lifted-kind " ((con ")]
       [middle (string-append lib-f " 1 () () () (tcon " (m-name "T") ") ")]
       [line (string-append head middle lib-f " () #f)))")])
  (check-equal! "own names: a CON NAME and its WORKER"
                (list (not-own 3 (+ 1 (string-length head)))
                      (not-own 3 (+ 1 (string-length head) (string-length middle))))
                (lint-lines "t" (after-header line))))

(let* ([head (string-append "(spec " (u-name "f") " () (lit (num int 1)) #f ")]
       [line (string-append head lib-f ")")])
  (check-equal! "own names: a spec NAME" (list (not-own 8 (+ 1 (string-length head))))
                (lint-lines "t" (string-append prelude (lines line)))))

;; GHC's :Main.main is a binder of any module (D161).
(let ([line (string-append "(nonrec (id " (e-text "main" ":Main" "main") " " int-type
                           " lifted #f) (lit (num int 1)))")])
  (check-equal! "own names: :Main.main" '()
                (lint-lines "t" (string-append prelude (lines line)))))

;;; Scoping

;; The fixtures (tests/core/lint) have one case per rule. These are
;; the corners.

(define (l-name occ serial) (format "(l ~s ~a)" occ serial))

;; An id binder of type Int.
(define (int-id name) (string-append "(id " name " " int-type " lifted #f)"))

;; A top-level binding of g, of type Int.
(define (g-line rhs) (string-append "(nonrec " (int-id (m-name "g")) " " rhs ")"))

;; The diags of the prelude plus the binding of g to rhs (line 8).
(define (g-lint rhs)
  (lint-lines "t" (string-append prelude (lines (g-line rhs)))))

;; The index of the first : in str from i.
(define (colon-after str i)
  (if (char=? (string-ref str i) #\:) i (colon-after str (+ i 1))))

;; The diags with the column replaced by "col", for the tests that
;; don't check it.
(define (no-cols diags)
  (map (lambda (d)
         (let* ([a (+ 1 (colon-after d (+ 1 (colon-after d 0))))]
                [b (colon-after d a)])
           (string-append (substring d 0 a) "col" (substring d b (string-length d)))))
       diags))

;; The one diag "t:LINE:col: error: MESSAGE", column left out.
(define (diag-no-col line message)
  (list (format "t:~a:col: error: ~a" line message)))

;; The one diag "t:8:col: error: unbound WHAT NAME".
(define (unbound what name)
  (diag-no-col 8 (format "unbound ~a ~a" what name)))

(define x0 (l-name "x" 0))

(check-equal! "scope: a lambda binder" '()
              (g-lint (string-append "(app (lam (" (int-id x0) ") (var " x0 ")) (var "
                                     (m-name "g") "))")))

(check-equal! "scope: same serial, other OCC" (unbound "variable" (l-name "y" 0))
              (no-cols (g-lint (string-append "(app (lam (" (int-id x0) ") (var "
                                              (l-name "y" 0) ")) (var " (m-name "g")
                                              "))"))))

(define a0 (l-name "a" 0))

(check-equal! "scope: a var of a tybndr" (unbound "variable" a0)
              (no-cols (g-lint (string-append "(lam ((tybndr " a0 " " lifted-kind
                                              ")) (var " a0 "))"))))

(check-equal! "scope: a tv of an id" (unbound "type variable" x0)
              (no-cols (g-lint (string-append "(lam (" (int-id x0) " (id "
                                              (l-name "y" 1) " (tv " x0 ") lifted #f))"
                                              " (var " x0 "))"))))

(check-equal! "scope: a tv of an e name" (unbound "type variable" (m-name "a"))
              (no-cols (g-lint (string-append "(lam ((id " x0 " (tv " (m-name "a")
                                              ") lifted #f)) (var " x0 "))"))))

(check-equal! "scope: a negative serial" (unbound "variable" (l-name "x" -1))
              (no-cols (g-lint (string-append "(var " (l-name "x" -1) ")"))))

(check-equal! "scope: a serial past the vector" (unbound "variable" (l-name "x" 1000000))
              (no-cols (g-lint (string-append "(var " (l-name "x" 1000000) ")"))))

;; 300 binders: more than the vector's first size.
(check-equal! "scope: 300 binders, the last used" '()
              (g-lint (string-append
                       "(lam ("
                       (apply string-append
                              (map (lambda (i)
                                     (string-append (if (= i 0) "" " ")
                                                    (int-id (l-name "x" i))))
                                   (iota 300)))
                       ") (var " (l-name "x" 299) "))")))

;; The column is where (var starts.
(let ([head (string-append "(nonrec " (int-id (m-name "g")) " ")])
  (check-equal! "scope: the column of an unbound var"
                (list (format "t:8:~a: error: unbound variable ~a"
                              (+ 1 (string-length head)) (m-name "h")))
                (g-lint (string-append "(var " (m-name "h") ")"))))

;; A local nonrec's INFO is outside its scope; a rec's is inside.
(define (f-unfolding-id f)
  (string-append "(id " f " " int-type " lifted (info #f (unfolding srcuser #f unfnever"
                 " (var " f "))))"))

(define f0 (l-name "f" 0))

(check-equal! "scope: a nonrec unfolding names its binder" (unbound "variable" f0)
              (no-cols (g-lint (string-append "(let (nonrec " (f-unfolding-id f0)
                                              " (var " (m-name "g") ")) (var " f0
                                              "))"))))

(check-equal! "scope: a rec unfolding names its binder" '()
              (g-lint (string-append "(let (rec (def " (f-unfolding-id f0) " (var " f0
                                     "))) (var " f0 "))")))

;; Decl lines go after the header, binding lines after the prelude.
(define (decls-lint decls binds)
  (lint-lines "t" (string-append (apply after-header decls) (apply lines binds))))

(define t-type (string-append "(tcon " (m-name "T") ")"))

;; What follows the type in a lifted, lazy field.
(define field-rest "lifted (srcbang unpnone strnone) lazy #f")

;; data T = forall a. A a | B a: B's a is A's existential.
(let* ([field (string-append "((field one (tv " a0 ") " field-rest "))")]
       [con-a (string-append "(con " (m-name "A") " 1 ((tybndr " a0 " " lifted-kind
                             ")) () " field " " t-type " " (m-name "A")
                             " ((reparg (tv " a0 ") lifted #f)) #f)")]
       [con-b (string-append "(con " (m-name "B") " 2 () () " field " " t-type " "
                             (m-name "B") " () #f)")])
  (check-equal! "scope: an existential of another CON"
                (diag-no-col 3 (format "unbound type variable ~a" a0))
                (no-cols (decls-lint (list (string-append "(data " (m-name "T") " () "
                                                          lifted-kind " (" con-a " "
                                                          con-b "))"))
                                     '()))))

;; family F (a :: KA) (b :: KB).
(define (family-line ka kb)
  (string-append "(family " (m-name "F") " ((tcb (tybndr " a0 " " ka ") anon)"
                 " (tcb (tybndr " (l-name "b" 1) " " kb ") anon)) " lifted-kind ")"))

(check-equal! "scope: a TCB kind names an earlier TCB" '()
              (decls-lint (list (family-line lifted-kind (string-append "(tv " a0 ")")))
                          '()))

(check-equal! "scope: a TCB kind names a later TCB"
              (diag-no-col 3 (format "unbound type variable ~a" (l-name "b" 1)))
              (no-cols (decls-lint (list (family-line (string-append "(tv " (l-name "b" 1)
                                                                     ")")
                                                      lifted-kind))
                                   '())))

;; newtype N = MkN Int, with its axiom.
(define newtype-lines
  (list (string-append "(newtype " (m-name "N") " () " lifted-kind " (con " (m-name "MkN")
                       " 1 () () ((field one " int-type " " field-rest ")) (tcon "
                       (m-name "N") ") " (m-name "MkN") " ((reparg " int-type
                       " lifted #f)) #f) " (m-name "N:N") ")")
        (string-append "(axiom " (m-name "N:N") " representational " (m-name "N")
                       " ((branch () () () () " int-type " ())))")))

(check-equal! "scope: a newtype and its axiom" '() (decls-lint newtype-lines '()))

(check-equal! "scope: a var of a newtype worker"
              (diag-no-col 10 (format "unbound variable ~a" (m-name "MkN")))
              (no-cols (decls-lint newtype-lines
                                   (list (g-line (string-append "(var " (m-name "MkN")
                                                                ")"))))))

;;; Scoping: foreign entries

(define cb-label "zdmainzdMzdMzucb")

(define prim-int-hash (string-append "(tcon " (ghc "Prim" "Int#") ")"))

(define (fwrapper-lint label-kind)
  (lint-lines "t" (string-append
                   prelude
                   (lines (string-append "(nonrec (id " (m-name "cb") " " prim-int-hash
                                         " addr #f) (lit (label \"" cb-label "\" "
                                         label-kind ")))")
                          (string-append "(fwrapper \"" cb-label "\" " int-type
                                         " ccall)")))))

(check-equal! "scope: fwrapper of an isfunction label" '() (fwrapper-lint "isfunction"))

(check-equal! "scope: fwrapper of an isdata label"
              (list (string-append "t:9:11: error: fwrapper label \"" cb-label
                                   "\" is not a label in any binding"))
              (fwrapper-lint "isdata"))

(define v-name (ghc "Base" "v"))

(define v-extid (string-append "(extid " v-name " " int-type " lifted vanilla)"))

(define (fexport-line name)
  (string-append "(fexport " name " " int-type " \"vhc_f\" ccall)"))

(define (not-top name)
  (list (format "t:10:10: error: fexport ~a is not a top-level binder" name)))

(check-equal! "scope: fexport of a top-level binder" '()
              (decls-lint (list v-extid) (list (g-line (string-append "(var " v-name ")"))
                                               (fexport-line (m-name "g")))))

(check-equal! "scope: fexport of an extid" (not-top v-name)
              (decls-lint (list v-extid) (list (g-line (string-append "(var " v-name ")"))
                                               (fexport-line v-name))))

(define data-t
  (string-append "(data " (m-name "T") " () " lifted-kind " ((con " (m-name "A")
                 " 1 () () () " t-type " " (m-name "A") " () #f)))"))

(check-equal! "scope: fexport of an own data worker" (not-top (m-name "A"))
              (decls-lint (list data-t) (list (g-line "(lit (num int 1))")
                                              (fexport-line (m-name "A")))))

;;; Scoping: class-op marks (S7)

;; tests/core/lint/pass/dictsel.vcore: classes U (unary) and S (a
;; superclass U and a method), the selectors u, $p1S and m, and one.
;; Each test drops the fixture's dictsel lines and puts its own there.
(define dictsel-lines
  (filter (lambda (l) (not (starts-with? l "(dictsel ")))
          (split-lines (slurp "tests/core/lint/pass/dictsel.vcore"))))

;; The lines before the bindings.
(define dictsel-head
  (let loop ([ls dictsel-lines])
    (if (starts-with? (car ls) "(nonrec ") '() (cons (car ls) (loop (cdr ls))))))

;; The line of the first mark.
(define first-mark (+ (length dictsel-head) 1))

(define (dictsel-lint . marks)
  (lint-lines "t" (apply lines (append dictsel-head marks
                                       (list-tail dictsel-lines
                                                  (length dictsel-head))))))

(define (mark occ cls n)
  (format "(dictsel ~a ~a ~a)" (m-name occ) (m-name cls) n))

;; The diag line at column col of mark line k (0 is the first).
(define (mark-diag k col text)
  (format "t:~a:~a: error: ~a" (+ first-mark k) col text))

(define (not-a-class cls)
  (format "dictsel class ~a is not a class of this module" cls))

(check-equal! "dictsel: the fixture's marks" '()
              (dictsel-lint (mark "u" "U" 0) (mark "$p1S" "S" 0) (mark "m" "S" 1)))
(check-equal! "dictsel: no marks" '() (dictsel-lint))
(check-equal! "dictsel: one per (CLASS, N), two names"
              (list (mark-diag 1 48 (format "dictsel index 0 of ~a ~a (first on line ~a)"
                                            (m-name "S") "is marked twice" first-mark)))
              (dictsel-lint (mark "$p1S" "S" 0) (mark "m" "S" 0)))
(check-equal! "dictsel: CLASS is a data type, not a class"
              (list (mark-diag 0 29 (not-a-class (ghc "Types" "Int"))))
              (dictsel-lint (format "(dictsel ~a ~a 0)" (m-name "u")
                                    (ghc "Types" "Int"))))
(check-equal! "dictsel: NAME is a class worker"
              (list (mark-diag 0 10 (format "dictsel ~a is not a top-level binder"
                                            (m-name "C:U"))))
              (dictsel-lint (mark "C:U" "U" 0)))
(check-equal! "dictsel: NAME and CLASS both wrong: two diags"
              (list (mark-diag 0 10 (format "dictsel ~a is not a top-level binder"
                                            (m-name "x")))
                    (mark-diag 0 29 (not-a-class (m-name "Y"))))
              (dictsel-lint (mark "x" "Y" 0)))
(check-equal! "dictsel: the selector of another class"
              (list (mark-diag 0 10
                               (format "dictsel ~a does not have a selector type of ~a"
                                       (m-name "u") (m-name "S"))))
              (dictsel-lint (mark "u" "S" 1)))

;;; Scoping: constructors

;; case g of x { v -> g }: v is a vanilla extid, not a CON.
(check-equal! "scope: an acon of a vanilla extid"
              (diag-no-col 9 (format "no declaration for constructor ~a" v-name))
              (no-cols (decls-lint (list v-extid)
                                   (list (g-line (string-append
                                                  "(case (var " (m-name "g") ") "
                                                  (int-id x0) " " int-type
                                                  " ((alt (acon " v-name ") ()"
                                                  " (var " (m-name "g") "))))"))))))

;; An own extdecl of data T = A, and case g of x { A -> g }: U1 only,
;; as A goes in the cons table too (no S3 diag for the acon).
(check-equal! "scope: an acon of an own extdecl's CON"
              (list (format "t:3:16: error: extdecl ~a of this module" (m-name "T")))
              (decls-lint (list (string-append "(extdecl " data-t ")"))
                          (list (string-append
                                 "(nonrec (id " (m-name "g") " " t-type " lifted #f)"
                                 " (case (var " (m-name "g") ") (id " x0 " " t-type
                                 " lifted #f) " t-type " ((alt (acon " (m-name "A")
                                 ") () (var " (m-name "g") ")))))"))))

;; An abstract tycon (D170): a tcon of it is fine; it has no CONs.
(define abstract-name (ghc "Foo" "A"))

(define abstract-line
  (string-append "(extdecl (abstract " abstract-name " () " lifted-kind "))"))

(define (abstract-lint type)
  (decls-lint (list abstract-line)
              (list (string-append "(nonrec (id " (m-name "g") " " type " lifted #f)"
                                   " (var " (m-name "g") "))"))))

(check-equal! "scope: a tcon of an abstract tycon" '()
              (abstract-lint (string-append "(tcon " abstract-name ")")))

(check-equal! "scope: a tprom of an abstract tycon's 'CON'"
              (list (format "t:9:32: error: no declaration for constructor ~a"
                            (ghc "Foo" "MkA")))
              (abstract-lint (string-append "(tprom " (ghc "Foo" "MkA") ")")))

;;; Scoping: worker extids (S5)

;; One mistake, one diag: S5 stays quiet when U1 or S3 reports the
;; extid already.

(define w-name (ghc "Base" "w"))

;; A worker extid named name, of type.
(define (worker-line name type)
  (string-append "(extid " name " " type " lifted worker)"))

;; (tcon NAME).
(define (tcon-of name) (string-append "(tcon " name ")"))

;; The column of the type in worker-line.
(define (worker-type-col name)
  (+ 1 (string-length (string-append "(extid " name " "))))

(check-equal! "S5: a worker extid of Int with no CON"
              (list (format "t:3:8: error: worker extid ~a has no constructor" w-name))
              (decls-lint (list (worker-line w-name int-type)) '()))

(check-equal! "S5: an own worker extid that is not unboxed: U1 only"
              (list (format "t:3:8: error: extid ~a of this module ~a" (m-name "w")
                            "is not an unboxed worker"))
              (decls-lint (list (worker-line (m-name "w") int-type)) '()))

(check-equal! "S5: a result tcon with no declaration: S3 only"
              (list (format "t:3:~a: error: no declaration for type constructor ~a"
                            (worker-type-col w-name) (ghc "Foo" "U")))
              (decls-lint (list (worker-line w-name (tcon-of (ghc "Foo" "U")))) '()))

;; newtype-lines are lines 3 and 4, so the extid is line 5.
(check-equal! "S5: a result tcon of an axiom: S3 only"
              (list (format "t:5:~a: error: ~a is an axiom, not a type constructor"
                            (worker-type-col w-name) (m-name "N:N")))
              (decls-lint (append newtype-lines
                                  (list (worker-line w-name (tcon-of (m-name "N:N")))))
                          '()))

;;; Scoping: binders that no golden has

;; The prelude plus g of the given type, bound to itself (line 8).
(define (typed-g-lint type)
  (lint-lines "t" (string-append
                   prelude
                   (lines (string-append "(nonrec (id " (m-name "g") " " type
                                         " lifted #f) (var " (m-name "g") "))")))))

(define (forall-a body)
  (string-append "(forall (tybndr " a0 " " lifted-kind ") specified " body ")"))

(define c1 (l-name "c" 1))

;; forall a. forall (c :: a). BODY
(define (forall-co body)
  (forall-a (string-append "(forall (cobndr " c1 " (tv " a0 ")) specified " body ")")))

(check-equal! "scope: a forall over a cobndr" '()
              (typed-g-lint (forall-co (string-append "(tv " a0 ")"))))

(check-equal! "scope: a tv of a forall's cobndr"
              (unbound "type variable" c1)
              (no-cols (typed-g-lint (forall-co (string-append "(tv " c1 ")")))))

(define (tco-a left)
  (string-append "(tco (co nominal " left " " int-type "))"))

(check-equal! "scope: a tco endpoint in scope" '()
              (typed-g-lint (forall-a (tco-a (string-append "(tv " a0 ")")))))

(check-equal! "scope: a tco endpoint out of scope"
              (unbound "type variable" a0)
              (no-cols (typed-g-lint (tco-a (string-append "(tv " a0 ")")))))

;; family G a, and an axiom on G with the BRANCH binders tvs, eta-tvs
;; and cvs (texts of lists). The axiom is line 4.
(define (branch-lint tvs etas cvs)
  (decls-lint
   (list (string-append "(family " (m-name "G") " ((tcb (tybndr " a0 " " lifted-kind
                        ") anon)) " lifted-kind ")")
         (string-append "(axiom " (m-name "G:ax") " nominal " (m-name "G")
                        " ((branch " tvs " " etas " " cvs " ((tv " a0 ")) (tv "
                        (l-name "b" 1) ") ())))"))
   '()))

(define b1 (l-name "b" 1))

(define c2 (l-name "c" 2))

(check-equal! "scope: BRANCH tvs, then eta-tvs, then cvs" '()
              (branch-lint (string-append "((tybndr " a0 " " lifted-kind "))")
                           (string-append "((tybndr " b1 " (tv " a0 ")))")
                           (string-append "((cobndr " c2 " (tv " b1 ")))")))

(check-equal! "scope: a BRANCH tv kind names an eta-tv"
              (diag-no-col 4 (format "unbound type variable ~a" b1))
              (no-cols (branch-lint (string-append "((tybndr " a0 " (tv " b1 ")))")
                                    (string-append "((tybndr " b1 " " lifted-kind "))")
                                    (string-append "((cobndr " c2 " (tv " a0 ")))"))))

;; The prelude plus g with INFO, bound to rhs (line 8).
(define (g-lint-info info rhs)
  (lint-lines "t" (string-append prelude
                                 (lines (string-append "(nonrec (id " (m-name "g") " "
                                                       int-type " lifted " info ") " rhs
                                                       ")")))))

;; g with a dfun unfolding: forall a. I# (\(x :: a) -> x) (not well
;; typed: Lint 1 doesn't look). The dfun's a is serial 0, its x 1.
(define (dfun-g-lint rhs)
  (g-lint-info (string-append "(info (pragma nopragma always #f conlike) (dfun ((tybndr "
                              a0 " " lifted-kind ")) " (ghc "Types" "I#")
                              " ((lam ((id " (l-name "x" 1) " (tv " a0 ") lifted #f))"
                              " (var " (l-name "x" 1) ")))))")
               rhs))

(check-equal! "scope: a dfun binder in its args" '()
              (dfun-g-lint (string-append "(var " (m-name "g") ")")))

(check-equal! "scope: a dfun binder outside its dfun"
              (unbound "type variable" a0)
              (no-cols (dfun-g-lint (string-append "(lam ((id " (l-name "x" 2) " (tv " a0
                                                   ") lifted #f)) (var " (l-name "x" 2)
                                                   "))"))))

;;; Arity and positions (A1 to A3)

;; The rule labels are those of Note [Arity and positions] and Note
;; [Alternatives] in (vhc core lint).

;; The fixtures (tests/core/lint) have one case per message. These are
;; the corners. Bases: the pass fixtures arity.vcore and case.vcore.

(define (cat . xs) (apply string-append xs))

(define (base-of name) (split-lines (slurp (cat "tests/core/lint/pass/" name ".vcore"))))

(define arity-base (base-of "arity"))

(define case-base (base-of "case"))

;; ls with the lines xs after its line k.
(define (insert-after ls k xs) (append (list-head ls k) xs (list-tail ls k)))

;; The diag lines of the file of lines ls.
(define (lines-lint ls) (lint-lines "t" (apply lines ls)))

;; The binding of g, of type type, to rhs.
(define (g-of type rhs)
  (cat "(nonrec (id " (m-name "g") " " type " lifted #f) " rhs ")"))

;; The diags, columns left out, of base plus g.
(define (g-base-lint base type rhs)
  (no-cols (lines-lint (append base (list (g-of type rhs))))))

;; The one diag on g's line, column left out.
(define (g-diag base message) (diag-no-col (+ (length base) 1) message))

;; The one diag on g's line, at the column of the first part in g's
;; text.
(define (g-diag-at base type rhs part message)
  (list (format "t:~a:~a: error: ~a" (+ (length base) 1) (text-col (g-of type rhs) part)
                message)))

;; The 1-based column of the first part in text.
(define (text-col text part)
  (let ([n (string-length text)]
        [k (string-length part)])
    (let loop ([i 0])
      (cond
        [(> (+ i k) n) (error 'text-col "not found" part)]
        [(string=? (substring text i (+ i k)) part) (+ i 1)]
        [else (loop (+ i 1))]))))

(define one (cat "(var " (m-name "one") ")"))

(define int-to-int (cat "(arrow tt many " int-type " " int-type ")"))

(define id-name (ghc "Base" "id"))

(define int-co (cat "(co nominal " int-type " " int-type ")"))

(define tyarg-int (cat "(tyarg " int-type ")"))

(check-equal! "A1: a coarg at a tybndr forall"
              (g-diag arity-base (format "argument 1 of ~a is a coercion, ~a" id-name
                                         "its type wants a type argument"))
              (g-base-lint arity-base int-type
                           (cat "(app (var " id-name ") (coarg " int-co ") " one ")")))

;; q :: forall a. forall (c :: a ~# Int). Int -> Int, an extid after
;; case.vcore's line 10.
(define q-name (ghc "Base" "q"))

(define q-extid
  (cat "(extid " q-name " (forall (tybndr " a0 " " lifted-kind ") specified"
       " (forall (cobndr " c1 " (tcon " (ghc "Prim" "~#") " " lifted-kind " " lifted-kind
       " (tv " a0 ") " int-type ")) specified " int-to-int ")) lifted vanilla)"))

(define q-base (insert-after case-base 10 (list q-extid)))

(define (q-lint . args)
  (g-base-lint q-base int-type (cat "(app (var " q-name ")" (apply cat args) ")")))

(check-equal! "A1: a value at a cobndr forall"
              (g-diag q-base (format "argument 2 of ~a is a value, ~a" q-name
                                     "its type wants a coercion"))
              (q-lint " " tyarg-int " " one))

(check-equal! "A1: a tyarg at a cobndr forall"
              (g-diag q-base (format "argument 2 of ~a is a type argument, ~a" q-name
                                     "its type wants a coercion"))
              (q-lint " " tyarg-int " " tyarg-int))

(check-equal! "A1: a coarg at a cobndr forall, twin" '()
              (q-lint " " tyarg-int " (coarg " int-co ") " one))

(check-equal! "A1: a local var head"
              (g-diag arity-base (format "argument 1 of ~a is a type argument, ~a" f0
                                         "its type wants a value"))
              (g-base-lint arity-base int-type
                           (cat "(lam ((id " f0 " " int-to-int " lifted #f))"
                                " (app (var " f0 ") " tyarg-int "))")))

(check-equal! "A1: after a tv result, not checked" '()
              (g-base-lint arity-base int-type
                           (cat "(app (var " id-name ") (tyarg " int-to-int ") " one " "
                                tyarg-int ")")))

(check-equal! "A1: a lam head, not checked" '()
              (g-base-lint arity-base int-type
                           (cat "(app (lam (" (int-id x0) ") (var " x0 ")) " tyarg-int
                                ")")))

(check-equal! "A1: an unbound head gives S1 only"
              (g-diag arity-base (format "unbound variable ~a" (m-name "nope")))
              (g-base-lint arity-base int-type
                           (cat "(app (var " (m-name "nope") ") " tyarg-int ")")))

;; op :: Int -> Int, a classop extid after arity.vcore's line 7.
(define op-name (ghc "Base" "op"))

(check-equal! "A2: a classop over-applied is clean" '()
              (g-base-lint (insert-after arity-base 7
                                         (list (cat "(extid " op-name " " int-to-int
                                                    " lifted classop)")))
                           int-type
                           (cat "(app (var " op-name ") " one " " one ")")))

(define tuple2-name (ghc "Types" "(#,#)"))

(define lifted-rep
  (cat "(tprom " (ghc "Types" "BoxedRep") " (tprom " (ghc "Types" "Lifted") "))"))

(check-equal! "A2: an unboxed worker over-applied"
              (g-diag case-base (format "~a gets 3 value arguments, ~a" tuple2-name
                                        "its type takes at most 2"))
              (g-base-lint case-base int-type
                           (cat "(app (var " tuple2-name ") (tyarg " lifted-rep ")"
                                " (tyarg " lifted-rep ") " tyarg-int " " tyarg-int " " one
                                " " one " " one ")")))

(define gint-name (m-name "GInt"))

(define g-int (cat "(tcon " (m-name "G") " " int-type ")"))

(check-equal! "A2: a GADT worker, its coarg at an arrow" '()
              (g-base-lint case-base g-int
                           (cat "(app (var " gint-name ") " tyarg-int " (coarg " int-co
                                ") " one ")")))

(check-equal! "A2: a GADT worker over-applied"
              (g-diag case-base (format "~a gets 3 value arguments, ~a" gint-name
                                        "its type takes at most 2"))
              (g-base-lint case-base g-int
                           (cat "(app (var " gint-name ") " tyarg-int " (coarg " int-co
                                ") " one " " one ")")))

;; data P2 a b = MkP2 a, after arity.vcore's line 3: a worker with
;; two foralls.
(define p2-base
  (let ([tcb (lambda (b) (cat "(tcb (tybndr " b " " lifted-kind ") anon)"))]
        [res (cat "(tcon " (m-name "P2") " (tv " a0 ") (tv " b1 "))")])
    (insert-after arity-base 3
                  (list (cat "(data " (m-name "P2") " (" (tcb a0) " " (tcb b1) ") "
                             lifted-kind " ((con " (m-name "MkP2")
                             " 1 () () ((field one (tv " a0 ") " field-rest ")) " res " "
                             (m-name "MkP2")
                             " ((reparg (tv " a0 ") lifted #f)) #f)))")))))

(define mkp2 (cat "(var " (m-name "MkP2") ")"))

;; GHC's eta reduction gives \@b -> MkP2 @a @b as MkP2 @a (D171).
(check-equal! "A2: fewer type args and no value arg" '()
              (g-base-lint p2-base int-type (cat "(app " mkp2 " " tyarg-int ")")))

(check-equal! "A2: fewer type args, then a value arg"
              (g-diag p2-base (format "~a gets 1 type arguments, its type has 2 foralls"
                                      (m-name "MkP2")))
              (g-base-lint p2-base int-type (cat "(app " mkp2 " " tyarg-int " " one ")")))

(check-equal! "A2: more type args than foralls, no value arg"
              (g-diag p2-base (format "~a gets 3 type arguments, its type has 2 foralls"
                                      (m-name "MkP2")))
              (g-base-lint p2-base int-type
                           (cat "(app " mkp2 " " tyarg-int " " tyarg-int " " tyarg-int
                                ")")))

;; g with a dfun of the extdecl CON I#: its type is built, Int# -> Int.
(define (dfun-i-lint args)
  (no-cols (g-lint-info (cat "(info (pragma nopragma always #f conlike) (dfun () "
                             (ghc "Types" "I#") " (" args ")))")
                        (cat "(var " (m-name "g") ")"))))

(check-equal! "A2: a dfun of an extdecl CON" '() (dfun-i-lint "(lit (num int 1))"))

(check-equal! "A2: a dfun of an extdecl CON, over-applied"
              (diag-no-col 8 (format "~a gets 2 value arguments, its type takes at most 1"
                                     (ghc "Types" "I#")))
              (dfun-i-lint "(lit (num int 1)) (lit (num int 2))"))

(define (a3 what) (g-diag arity-base (cat what " outside an argument position")))

(check-equal! "A3: a tyarg as the app head" (a3 "tyarg")
              (g-base-lint arity-base int-type (cat "(app " tyarg-int " " one ")")))

(check-equal! "A3: a tyarg as a case scrutinee" (a3 "tyarg")
              (g-base-lint arity-base int-type
                           (cat "(case " tyarg-int " " (int-id x0) " " int-type
                                " ((alt default () " one ")))")))

;; A coarg may also be a lam body, a let body or an alt's rhs (D172):
;; the selectors of ~, ~~ and Coercible end in one.
(define coarg-int (cat "(coarg " int-co ")"))

(define y0 (l-name "y" 0))

;; let y = one in body, y of serial k
(define (let-y k body)
  (cat "(let (nonrec " (int-id (l-name "y" k)) " " one ") " body ")"))

;; case scrut of w { default -> rhs }, w of serial k
(define (case-w k scrut rhs)
  (cat "(case " scrut " " (int-id (l-name "w" k)) " " int-type " ((alt default () " rhs
       ")))"))

;; \x0 -> body
(define (lam-x body) (cat "(lam (" (int-id x0) ") " body ")"))

(check-equal! "A3: a coarg as a lam body is fine (D172)" '()
              (g-base-lint arity-base int-to-int (lam-x coarg-int)))

(check-equal! "A3: a coarg as a let body is fine" '()
              (g-base-lint arity-base int-type (let-y 0 coarg-int)))

(check-equal! "A3: a coarg as a rec let body is fine" '()
              (g-base-lint arity-base int-type
                           (cat "(let (rec (def " (int-id y0) " " one ")) " coarg-int
                                ")")))

(check-equal! "A3: a coarg as an alt rhs is fine" '()
              (g-base-lint arity-base int-type (case-w 0 one coarg-int)))

(check-equal! "A3: a coarg in lam, case, alt, let is fine" '()
              (g-base-lint arity-base int-to-int
                           (lam-x (case-w 1 (cat "(var " x0 ")") (let-y 2 coarg-int)))))

;; The rule is local, not "a tail from the root": a let body is fine
;; even inside a scrutinee.
(check-equal! "A3: a coarg as a let body in a scrutinee is fine" '()
              (g-base-lint arity-base int-type (case-w 1 (let-y 0 coarg-int) one)))

(check-equal! "A3: a coarg as a scrutinee" (a3 "coarg")
              (g-base-lint arity-base int-type (case-w 0 coarg-int one)))

(check-equal! "A3: a coarg as the app head" (a3 "coarg")
              (g-base-lint arity-base int-type (cat "(app " coarg-int " " one ")")))

(check-equal! "A3: a coarg as a cast expr" (a3 "coarg")
              (g-base-lint arity-base int-type (cat "(cast " coarg-int " " int-co ")")))

(check-equal! "A3: a coarg as a let rhs" (a3 "coarg")
              (g-base-lint arity-base int-type
                           (cat "(let (nonrec " (int-id y0) " " coarg-int ") " one ")")))

(check-equal! "A3: a coarg as a top-level rhs" (a3 "coarg")
              (g-base-lint arity-base int-type coarg-int))

(check-equal! "A3: a coarg as an unfolding template" (a3 "coarg")
              (no-cols (lines-lint
                        (append arity-base
                                (list (cat "(nonrec (id " (m-name "g") " " int-type
                                           " lifted (info #f (unfolding srcuser #f"
                                           " unfnever " coarg-int "))) " one ")"))))))

(check-equal! "A3: a coarg as a rule rhs"
              (diag-no-col (+ (length arity-base) 2) "coarg outside an argument position")
              (no-cols (lines-lint
                        (append arity-base
                                (list (g-of int-type one)
                                      (cat "(rule \"r\" always " (m-name "g") " () () "
                                           coarg-int " #f #f)"))))))

(check-equal! "A3: a tyarg as a lam body" (a3 "tyarg")
              (g-base-lint arity-base int-to-int (lam-x tyarg-int)))

(check-equal! "A3: a tyarg as a let body" (a3 "tyarg")
              (g-base-lint arity-base int-type (let-y 0 tyarg-int)))

(check-equal! "A3: a tyarg as an alt rhs" (a3 "tyarg")
              (g-base-lint arity-base int-type (case-w 0 one tyarg-int)))

;; A spec of id whose call is call.
(define (spec-lint call)
  (no-cols (lines-lint (append arity-base
                               (list (cat "(spec " id-name " () " call " #f "
                                          (m-name "$sid") ")"))))))

(check-equal! "A3: a spec call's args" '()
              (spec-lint (cat "(app (var " id-name ") " tyarg-int ")")))

(check-equal! "A3: a tyarg as a spec call" (a3 "tyarg") (spec-lint tyarg-int))

(check-equal! "A3: a coarg as a spec call" (a3 "coarg") (spec-lint coarg-int))

;; The columns: A1 at the arg, A2 at the head.
(let ([rhs (cat "(app (var " id-name ") " tyarg-int " (tyarg " prim-int-hash "))")])
  (check-equal! "A1: the column of the arg"
                (g-diag-at arity-base int-type rhs (cat "(tyarg " prim-int-hash)
                           (format "argument 2 of ~a is a type argument, ~a" id-name
                                   "its type wants a value"))
                (lines-lint (append arity-base (list (g-of int-type rhs))))))

(let* ([mkp (cat "(var " (m-name "MkP") ")")]
       [rhs (cat "(app " mkp " " one ")")]
       [type (cat "(tcon " (m-name "P") " " int-type ")")])
  (check-equal! "A2: the column of the head"
                (g-diag-at arity-base type rhs mkp
                           (format "~a gets 0 type arguments, its type has 1 foralls"
                                   (m-name "MkP")))
                (lines-lint (append arity-base (list (g-of type rhs))))))

;;; Alternatives (A4 to A7)

(define lev-name (ghc "Types" "Levity"))

(define lev-type (cat "(tcon " lev-name ")"))

;; \(x0 :: Int#, rep) -> case x0 of w1 { default -> one; alits }, as g.
(define (lits-rhs rep lits)
  (cat "(lam ((id " x0 " " prim-int-hash " " rep " #f)) (case (var " x0 ") (id "
       (l-name "w" 1) " " prim-int-hash " " rep " #f) " int-type
       " ((alt default () " one ")"
       (apply cat (map (lambda (l) (cat " (alt (alit " l ") () " one ")")) lits))
       ")))"))

(define lits-type (cat "(arrow tt many " prim-int-hash " " int-type ")"))

(define (lits-lint rep lits) (g-base-lint case-base lits-type (lits-rhs rep lits)))

(define not-after (g-diag case-base "alternative is not after the one before it"))

(check-equal! "A4: two defaults" (g-diag case-base "default alternative is not first")
              (g-base-lint case-base int-type
                           (cat "(case " one " " (int-id x0) " " int-type " ("
                                "(alt default () " one ") "
                                "(alt default () " one ")))")))

(check-equal! "A4: floats by value" '()
              (lits-lint "float" '("(num float 1/2)" "(num float 3/4)")))

(check-equal! "A4: floats by value, reversed" not-after
              (lits-lint "float" '("(num float 3/4)" "(num float 1/2)")))

(check-equal! "A4: doubles by value" '()
              (lits-lint "double" '("(num double -1/3)" "(num double 0)")))

(check-equal! "A4: ints by value" '() (lits-lint "int" '("(num int -2)" "(num int 1)")))

(check-equal! "A4: strings by bytes, a prefix first" '()
              (lits-lint "addr" '("(string #vu8(1 2))" "(string #vu8(1 2 0))"
                                  "(string #vu8(1 3))")))

(check-equal! "A4: strings by bytes, reversed" not-after
              (lits-lint "addr" '("(string #vu8(1 3))" "(string #vu8(1 2 0))")))

(check-equal! "A4: a string twice" not-after
              (lits-lint "addr" '("(string #vu8(1))" "(string #vu8(1))")))

(check-equal! "A4: a char before a num word" '()
              (lits-lint "word" '("(char 65)" "(num word 1)")))

(check-equal! "A4: a num word before a char" not-after
              (lits-lint "word" '("(num word 1)" "(char 65)")))

(check-equal! "A4: a string, nulladdr, then a label" '()
              (lits-lint "addr"
                         '("(string #vu8(255))" "nulladdr" "(label \"a\" isdata)")))

(check-equal! "A4: labels by text" '()
              (lits-lint "addr" '("(label \"a\" isdata)" "(label \"b\" isdata)")))

(check-equal! "A4: labels by text, reversed" not-after
              (lits-lint "addr" '("(label \"b\" isdata)" "(label \"a\" isdata)")))

(let ([rhs (lits-rhs "int" '("(num int 2)" "(num int 1)"))])
  (check-equal! "A4: the column of the altcon"
                (g-diag-at case-base lits-type rhs "(alit (num int 1))"
                           "alternative is not after the one before it")
                (lines-lint (append case-base (list (g-of lits-type rhs))))))

;; \@a0 (x1 :: type) -> case x1 of w2 :: type { alts }, as g (its
;; type is not checked).
(define (alts-lint type alts)
  (g-base-lint case-base int-type
               (cat "(lam ((tybndr " a0 " " lifted-kind ") (id " (l-name "x" 1) " "
                    type " lifted #f)) (case (var " (l-name "x" 1) ") (id " (l-name "w" 2)
                    " " type " lifted #f) " int-type " (" alts ")))")))

(define (acon-alt name binders) (cat "(alt (acon " name ") (" binders ") " one ")"))

(define lifted-name (ghc "Types" "Lifted"))

(define unlifted-name (ghc "Types" "Unlifted"))

(define (no-data name)
  (g-diag case-base (format "acon ~a on a case binder whose type is no data type" name)))

(check-equal! "A5: an arrow-typed binder" (no-data lifted-name)
              (alts-lint int-to-int (acon-alt lifted-name "")))

(check-equal! "A5: two acons on a tv binder, one diag" (no-data lifted-name)
              (alts-lint (cat "(tv " a0 ")")
                         (cat (acon-alt lifted-name "") " " (acon-alt unlifted-name ""))))

(check-equal! "A5: an unboxed worker on a data binder"
              (g-diag case-base (format "acon ~a is not a constructor of ~a" tuple2-name
                                        lev-name))
              (alts-lint lev-type (acon-alt tuple2-name (cat (int-id (l-name "a" 3)) " "
                                                             (int-id (l-name "b" 4))))))

;; case.vcore plus an own data instance tycon R:FInt = FI (after line
;; 3) and a family F (an extdecl, after line 21).
(define f-name (ghc "Foo" "F"))

(define r-name (m-name "R:FInt"))

(define fam-base
  (insert-after
   (insert-after case-base 21
                 (list (cat "(extdecl (family " f-name " () " lifted-kind "))")))
   3
   (list (cat "(data " r-name " () " lifted-kind " ((con " (m-name "FI")
              " 1 () () () (tcon " r-name ") " (m-name "FI") " () #f)))"))))

;; \(x0 :: (tcon tycon)) -> case x0 of w1 { FI -> one }, as g.
(define (fam-lint tycon)
  (let ([type (cat "(tcon " tycon ")")])
    (g-base-lint fam-base (cat "(arrow tt many " type " " int-type ")")
                 (cat "(lam ((id " (l-name "x" 0) " " type " lifted #f)) (case (var "
                      (l-name "x" 0) ") (id " (l-name "w" 1) " " type " lifted #f) "
                      int-type " (" (acon-alt (m-name "FI") "") ")))"))))

(check-equal! "A5: a family-typed binder"
              (g-diag fam-base (format "acon ~a on a case binder whose type is ~a"
                                       (m-name "FI") "no data type"))
              (fam-lint f-name))

(check-equal! "A5: a data instance's R: tycon" '() (fam-lint r-name))

;; scope.vcore's MkE binds an existential a, then an id of type a.
;; Its bindings end on line 14: rules and specs follow.
(define scope-base (list-head (base-of "scope") 14))

(define e-type (cat "(tcon " (m-name "E") ")"))

(check-equal! "A6: an id where the existential is"
              (g-diag scope-base (format "binder 1 of acon ~a is an id, wants a tybndr"
                                         (m-name "MkE")))
              (g-base-lint scope-base e-type
                           (cat "(case (var " (m-name "late") ") (id " (l-name "w" 0) " "
                                e-type " lifted #f) " e-type " ((alt (acon "
                                (m-name "MkE") ") ((id " (l-name "y" 1) " " e-type
                                " lifted #f) (tybndr " (l-name "a" 2) " " lifted-kind
                                ")) (var " (l-name "w" 0) "))))")))

;; \(t0 :: Tuple2# …) -> case t0 of w1 { (#,#) binders -> one }, as g.
(define tuple2-type
  (cat "(tcon " (ghc "Types" "Tuple2#") " " lifted-rep " " lifted-rep " " int-type " "
       int-type ")"))

(define tuple2-fun (cat "(arrow tt many " tuple2-type " " int-type ")"))

(define (tuple2-rhs binders)
  (cat "(lam ((id " (l-name "t" 0) " " tuple2-type " (tuple lifted lifted) #f))"
       " (case (var " (l-name "t" 0) ") (id " (l-name "w" 1) " " tuple2-type
       " (tuple lifted lifted) #f) " int-type " (" (acon-alt tuple2-name binders) ")))"))

(define ty-a2 (cat "(tybndr " (l-name "a" 2) " " lifted-kind ")"))

(define tybndr-message
  (format "binder 1 of acon ~a is a tybndr, wants an id" tuple2-name))

(let ([rhs (tuple2-rhs (cat ty-a2 " " (int-id (l-name "b" 3))))])
  (check-equal! "A6: a tybndr in a prim acon, and its column"
                (g-diag-at case-base tuple2-fun rhs ty-a2 tybndr-message)
                (lines-lint (append case-base (list (g-of tuple2-fun rhs))))))

;; case.vcore plus ~R# (an extdecl after line 21: a copy of line 14,
;; the ~# extdecl, renamed) and an own data H = MkH (Int ~R# Int)
;; (after line 3).
(define eqr-name (ghc "Prim" "~R#"))

(define eqr-int
  (cat "(tcon " eqr-name " " lifted-kind " " lifted-kind " " int-type " " int-type ")"))

;; line with the first old replaced by new.
(define (replace-first line old new)
  (let ([i (- (text-col line old) 1)])
    (cat (substring line 0 i) new
         (substring line (+ i (string-length old)) (string-length line)))))

(define eqr-base
  (insert-after
   (insert-after case-base 21
                 (list (replace-first (list-ref case-base 13) (ghc "Prim" "~#")
                                      eqr-name)))
   3
   (list (cat "(data " (m-name "H") " () " lifted-kind " ((con " (m-name "MkH")
              " 1 () () ((field many " eqr-int " zero (srcbang unpnone strnone) lazy #f))"
              " (tcon " (m-name "H") ") " (m-name "MkH") " ((reparg " eqr-int " zero #f))"
              " #f)))"))))

(define h-type (cat "(tcon " (m-name "H") ")"))

;; \(x0 :: H) -> case x0 of w1 { MkH binder -> one }, as g.
(define (h-lint binder)
  (g-base-lint eqr-base (cat "(arrow tt many " h-type " " int-type ")")
               (cat "(lam ((id " x0 " " h-type " lifted #f)) (case (var " x0 ") (id "
                    (l-name "w" 1) " " h-type " lifted #f) " int-type " ("
                    (acon-alt (m-name "MkH") binder) ")))")))

(check-equal! "A6: a ~R# REPARG wants a cobndr"
              (g-diag eqr-base (format "binder 1 of acon ~a is an id, wants a cobndr"
                                       (m-name "MkH")))
              (h-lint (cat "(id " c2 " " eqr-int " zero #f)")))

(check-equal! "A6: a ~R# REPARG wants a cobndr, twin" '()
              (h-lint (cat "(cobndr " c2 " " eqr-int ")")))

;; A cobndr case binder (coercible_sel, D171): its rep is zero.
;; \(x0 :: Int ~R# Int) -> case x0 of c1 { alts }, as g.
(define (co-case-lint alts)
  (g-base-lint eqr-base (cat "(arrow tt many " eqr-int " " int-type ")")
               (cat "(lam ((id " x0 " " eqr-int " zero #f)) (case (var " x0
                    ") (cobndr " c1 " " eqr-int ") " int-type " ((alt default () " one ")"
                    alts ")))")))

(check-equal! "A5: a cobndr case binder" '() (co-case-lint ""))

(check-equal! "A5: an acon on a cobndr case binder"
              (g-diag eqr-base (format "acon ~a is not a constructor of ~a" gint-name
                                       eqr-name))
              (co-case-lint (cat " " (acon-alt gint-name ""))))

(check-equal! "A7: an alit on a cobndr case binder"
              (g-diag eqr-base "alit on a case binder of rep zero")
              (co-case-lint (cat " (alt (alit (num int 1)) () " one ")")))

(check-equal! "A7: two alits on a lifted binder, one diag"
              (g-diag case-base "alit on a case binder of rep lifted")
              (g-base-lint case-base int-type
                           (cat "(case " one " " (int-id x0) " " int-type " ("
                                "(alt default () " one ") "
                                "(alt (alit (num int 1)) () " one ") "
                                "(alt (alit (num int 2)) () " one ")))")))

(check-equal! "A7: an alit on a tuple rep"
              (g-diag case-base "alit on a case binder of rep (tuple lifted lifted)")
              (lits-lint "(tuple lifted lifted)" '("(num int 1)")))

(check-equal! "A7: an alit on a zero rep"
              (g-diag case-base "alit on a case binder of rep zero")
              (lits-lint "zero" '("(num int 1)")))

;;; Reps (R1 to R5)

;; The labels are those of Note [Reps]. Base: the pass fixture
;; rep.vcore.

(define rep-base (base-of "rep"))

;; \(x0 :: Int#, rep) -> case x0 of w1 :: Int#, brep { alts }, as g.
(define (scrut-lint rep brep alts)
  (g-base-lint case-base lits-type
               (cat "(lam ((id " x0 " " prim-int-hash " " rep " #f)) (case (var " x0
                    ") (id " (l-name "w" 1) " " prim-int-hash " " brep " #f) " int-type
                    " (" alts ")))")))

(define default-alt (cat "(alt default () " one ")"))

(define (var-of name) (cat "(var " name ")"))

(define (alit-alt lit) (cat " (alt (alit " lit ") () " one ")"))

(check-equal! "R3: a local var scrutinee"
              (g-diag case-base "case binder of rep word, scrutinee of rep int")
              (scrut-lint "int" "word" default-alt))

(check-equal! "R3: a local var scrutinee, twin" '()
              (scrut-lint "word" "word" default-alt))

;; One mistake, one diag: once R3 reports the binder, A7 and R1 skip
;; its alits.
(check-equal! "R3: then no R1"
              (g-diag case-base "case binder of rep word, scrutinee of rep int")
              (scrut-lint "int" "word" (cat default-alt (alit-alt "(num int 1)")
                                            (alit-alt "(num int 2)"))))

(check-equal! "R3: then no A7"
              (g-diag case-base "case binder of rep lifted, scrutinee of rep int")
              (scrut-lint "int" "lifted" (cat default-alt (alit-alt "(num int 1)"))))

(check-equal! "R3: then the order is still checked"
              (append (g-diag case-base "case binder of rep word, scrutinee of rep int")
                      not-after)
              (scrut-lint "int" "word" (cat default-alt (alit-alt "(num int 2)")
                                            (alit-alt "(num int 1)"))))

(check-equal! "R1: after R3, one diag per wrong alit"
              (append (g-diag case-base "literal of rep word, case binder of rep int")
                      (g-diag case-base "literal of rep int8, case binder of rep int"))
              (scrut-lint "int" "int" (cat default-alt (alit-alt "(char 65)")
                                           (alit-alt "(num int8 1)"))))

;; As scrut-lint, but the scrutinee is a cast, so R3 does not check
;; the binder.
(define (cast-scrut-lint brep alts)
  (g-base-lint case-base lits-type
               (cat "(lam ((id " x0 " " prim-int-hash " int #f)) (case (cast (var " x0
                    ") (co nominal " prim-int-hash " " prim-int-hash ")) (id "
                    (l-name "w" 1) " " prim-int-hash " " brep " #f) " int-type
                    " (" alts ")))")))

;; A wrong binder rep would fail R1 at every alit: one diag per case.
(check-equal! "R1: without R3, once per case"
              (g-diag case-base "literal of rep int, case binder of rep word")
              (cast-scrut-lint "word" (cat default-alt (alit-alt "(num int 1)")
                                           (alit-alt "(num int 2)"))))

(check-equal! "R1: without R3, the order is still checked"
              (append (g-diag case-base "literal of rep int, case binder of rep word")
                      not-after)
              (cast-scrut-lint "word" (cat default-alt (alit-alt "(num int 1)")
                                           (alit-alt "(num int 3)")
                                           (alit-alt "(num int 2)"))))

(check-equal! "R1: without R3, twin" '()
              (cast-scrut-lint "int" (cat default-alt (alit-alt "(num int 1)")
                                          (alit-alt "(num int 2)"))))

;; case lit of x0 :: Int#, rep { default -> one }, as g.
(define (lit-scrut-lint lit rep)
  (g-base-lint case-base int-type
               (cat "(case (lit " lit ") (id " x0 " " prim-int-hash " " rep " #f) "
                    int-type " (" default-alt "))")))

(check-equal! "R3: a bignat is unlifted" '() (lit-scrut-lint "(bignat 1)" "unlifted"))

(check-equal! "R3: a bignat is unlifted, not lifted"
              (g-diag case-base "case binder of rep lifted, scrutinee of rep unlifted")
              (lit-scrut-lint "(bignat 1)" "lifted"))

(check-equal! "R3: a char is a word" '() (lit-scrut-lint "(char 65)" "word"))

(check-equal! "R3: a label is an addr" '()
              (lit-scrut-lint "(label \"a\" isdata)" "addr"))

(check-equal! "R3: a tuple rep is not a sum rep"
              (g-diag case-base
                      "case binder of rep (sum lifted), scrutinee of rep (tuple lifted)")
              (scrut-lint "(tuple lifted)" "(sum lifted)" default-alt))

(check-equal! "R3: tuple reps, item by item"
              (g-diag case-base (cat "case binder of rep (tuple lifted int), "
                                     "scrutinee of rep (tuple lifted word)"))
              (scrut-lint "(tuple lifted word)" "(tuple lifted int)" default-alt))

(check-equal! "R3: tuple reps of two lengths"
              (g-diag case-base (cat "case binder of rep (tuple lifted), "
                                     "scrutinee of rep (tuple lifted lifted)"))
              (scrut-lint "(tuple lifted lifted)" "(tuple lifted)" default-alt))

(check-equal! "R3: equal tuple reps" '()
              (scrut-lint "(tuple lifted (sum int word))" "(tuple lifted (sum int word))"
                          default-alt))

;; An own data V (l :: Levity) :: TYPE (BoxedRep l) = VA, after line 4:
;; its worker's rep is unknown (gap 10).
(define v-base
  (insert-after
   rep-base 4
   (list (cat "(data " (m-name "V") " ((tcb (tybndr " (l-name "l" 0) " " lev-type
              ") anon)) (tcon " (ghc "Prim" "TYPE") " (tprom " (ghc "Types" "BoxedRep")
              " (tv " (l-name "l" 0) "))) ((con " (m-name "VA") " 1 () () () (tcon "
              (m-name "V") " (tv " (l-name "l" 0) ")) " (m-name "VA") " () #f)))"))))

(define (va-lint rep)
  (g-base-lint v-base int-type
               (cat "(case (var " (m-name "VA") ") (id " x0 " (tcon " (m-name "V")
                    " (tprom " lifted-name ")) " rep " #f) " int-type " (" default-alt
                    "))")))

(check-equal! "R3: an own worker of unknown rep is skipped (gap 10)" '() (va-lint "int"))

(check-equal! "R3: an own worker of unknown rep, lifted" '() (va-lint "lifted"))

(check-equal! "R3: an app scrutinee is skipped" '()
              (g-base-lint rep-base int-type
                           (cat "(case (app (var " (ghc "Types" "I#") ")"
                                " (lit (num int 1))) (id " x0 " " int-type " word #f) "
                                int-type " (" default-alt "))")))

;; A cobndr case binder has rep zero, so a var scrutinee of rep lifted
;; is wrong. The diag is at the binder: it has no REP.
(let ([rhs (cat "(lam ((id " x0 " " eqr-int " lifted #f)) (case (var " x0
                ") (cobndr " c1 " " eqr-int ") " int-type " (" default-alt ")))")]
      [type (cat "(arrow tt many " eqr-int " " int-type ")")])
  (check-equal! "R3: a cobndr case binder, at the binder"
                (g-diag-at eqr-base type rhs (cat "(cobndr " c1)
                           "case binder of rep zero, scrutinee of rep lifted")
                (lines-lint (append eqr-base (list (g-of type rhs))))))

(check-equal! "R2: not after a failed A6"
              (g-diag eqr-base (format "binder 1 of acon ~a is an id, wants a cobndr"
                                       (m-name "MkH")))
              (h-lint (cat "(id " c2 " " eqr-int " lifted #f)")))

;; \(x0 :: C Int) -> case x0 of w1 { C:C x y -> one }, as g.
(define (cc-lint rep-x rep-y)
  (let ([c-int (cat "(tcon " (m-name "C") " " int-type ")")])
    (g-base-lint case-base (cat "(arrow tt many " c-int " " int-type ")")
                 (cat "(lam ((id " x0 " " c-int " lifted #f)) (case (var " x0 ") (id "
                      (l-name "w" 1) " " c-int " lifted #f) " int-type " ((alt (acon "
                      (m-name "C:C") ") ((id " (l-name "x" 2) " " int-type " " rep-x
                      " #f) (id " (l-name "y" 3) " " int-type " " rep-y " #f)) " one
                      "))))"))))

(check-equal! "R2: each wrong binder"
              (map (lambda (k)
                     (car (g-diag case-base
                                  (format "binder ~a of acon ~a has rep int, ~a" k
                                          (m-name "C:C") "its REPARG has rep lifted"))))
                   '(1 2))
              (cc-lint "int" "int"))

(check-equal! "R2: the second binder"
              (g-diag case-base
                      (format "binder 2 of acon ~a has rep word, ~a" (m-name "C:C")
                              "its REPARG has rep lifted"))
              (cc-lint "lifted" "word"))

;; A prim acon has no REPARG: its binders' reps are not checked.
(check-equal! "R2: none for a prim acon" '()
              (g-base-lint case-base tuple2-fun
                           (cat "(lam ((id " x0 " " tuple2-type " (tuple lifted lifted)"
                                " #f)) (case (var " x0 ") (id " (l-name "w" 1) " "
                                tuple2-type " (tuple lifted lifted) #f) " int-type
                                " ((alt (acon " tuple2-name ") ((id " (l-name "a" 2) " "
                                int-type " int #f) (id " (l-name "b" 3) " " int-type
                                " word #f)) " one "))))")))

;; A top-level rec of f, of rep rep, after rep.vcore (line 20).
(define (top-rec-line rep)
  (cat "(rec (def (id " (m-name "f") " " int-type " " rep " #f) " (var-of (m-name "f"))
       "))"))

(define (top-rec-lint rep) (lines-lint (append rep-base (list (top-rec-line rep)))))

(check-equal! "R4: a top-level rec, at the REP"
              (list (format "t:20:~a: error: rec binder ~a has rep int, wants lifted"
                            (text-col (top-rec-line "int") "int #f") (m-name "f")))
              (top-rec-lint "int"))

(check-equal! "R4: a top-level rec, lifted" '() (top-rec-lint "lifted"))

(check-equal! "R4: a top-level rec, zero" '() (top-rec-lint "zero"))

(check-equal! "R4: a local rec of rep word"
              (g-diag rep-base (format "rec binder ~a has rep word, wants lifted" x0))
              (g-base-lint rep-base int-type
                           (cat "(let (rec (def (id " x0 " " int-type " word #f) "
                                (var-of x0) ")) " one ")")))

;; let x0 :: rep = \bndrs -> one in one, as g.
(define (let-lam-lint rep bndrs)
  (g-base-lint rep-base int-type
               (cat "(let (nonrec (id " x0 " " int-type " " rep " #f) (lam (" bndrs ") "
                    one ")) " one ")")))

(define a1-tybndr (cat "(tybndr " (l-name "a" 1) " " lifted-kind ")"))

(check-equal! "R5: a lam of tybndrs only" '() (let-lam-lint "int" a1-tybndr))

(check-equal! "R5: a tybndr, then an id"
              (g-diag rep-base
                      (format "let binder ~a of rep int is bound to a lambda" x0))
              (let-lam-lint "int" (cat a1-tybndr " (id " (l-name "y" 2) " " int-type
                                       " lifted #f)")))

(check-equal! "R5: a lifted let" '()
              (let-lam-lint "lifted"
                            (cat "(id " (l-name "y" 1) " " int-type " lifted #f)")))

;; R5 is for a local nonrec only (§6.1).
(check-equal! "R5: not for a top-level nonrec" '()
              (lines-lint (append rep-base
                                  (list (cat "(nonrec (id " (m-name "f") " " int-to-int
                                             " int #f) (lam ((id " x0 " " int-type
                                             " lifted #f)) " (var-of x0) "))")))))

;;; X1

;; lint-vcore wants the externals. check-error! needs a thunk that
;; gives one value: the wrapper makes sure.
(define (lint-file path)
  (let-values ([(v diags) (read-text path (slurp path))])
    (let ([d (lint-vcore path v)]) d)))

(define no-externals "tests/core/lint/no-externals.vcore")

(check-error! "lint-vcore: no externals raises" (lambda () (lint-file no-externals)))
(check-equal! "lint-vcore: no externals, twin" '() (lint-file prelude-path))
(check-equal! "vcore-externals?: #f" #f
              (let-values ([(v diags) (read-text "n" (slurp no-externals))])
                (vcore-externals? v)))
