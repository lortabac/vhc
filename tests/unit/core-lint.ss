;;; Tests for (vhc core lint), in-process: every golden reads and
;;; lints with no diag; on every golden, the entry lines and the paths
;;; of every NAME the walk meets; the worker hooks; the diag cap and
;;; order; own names; scoping cases that the fixtures don't cover.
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

;; g with a dfun unfolding: forall a. I# @a (not well typed: Lint 1
;; doesn't look). The dfun's a is serial 0.
(define (dfun-g-lint rhs)
  (g-lint-info (string-append "(info (pragma nopragma always #f conlike) (dfun ((tybndr "
                              a0 " " lifted-kind ")) " (ghc "Types" "I#")
                              " ((tyarg (tv " a0 ")))))")
               rhs))

(check-equal! "scope: a dfun binder in its args" '()
              (dfun-g-lint (string-append "(var " (m-name "g") ")")))

(check-equal! "scope: a dfun binder outside its dfun"
              (unbound "type variable" a0)
              (no-cols (dfun-g-lint (string-append "(lam ((id " (l-name "x" 1) " (tv " a0
                                                   ") lifted #f)) (var " (l-name "x" 1)
                                                   "))"))))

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
