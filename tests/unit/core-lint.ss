;;; Tests for (vhc core lint), in-process: every golden reads and
;;; lints with no diag; on every golden, the entry lines and the paths
;;; of every NAME the walk meets; the worker hooks; the diag cap and
;;; order.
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
(let ([spec-line (string-append "(spec " (u-name "f") " () (var " (u-name "f") ") #f "
                                (m-name "$sf") ")")])
  (check-equal! "specs: one NAME twice"
                (list (format "t:9:51: error: ~a is bound twice (first on line 8)"
                              (m-name "$sf")))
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

(let ([line (string-append "(spec " (u-name "f") " () (var " (u-name "f") ") #f "
                           lib-f ")")])
  (check-equal! "own names: a spec NAME" (list (not-own 8 51))
                (lint-lines "t" (string-append prelude (lines line)))))

;; GHC's :Main.main is a binder of any module (D161).
(let ([line (string-append "(nonrec (id " (e-text "main" ":Main" "main") " " int-type
                           " lifted #f) (var " (u-name "f") "))")])
  (check-equal! "own names: :Main.main" '()
                (lint-lines "t" (string-append prelude (lines line)))))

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
