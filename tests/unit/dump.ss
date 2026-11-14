;;; Tests for (checker dump): golden dumps of the sx AST.
(import (chezscheme) (tests harness) (tests unit-util) (tests front-end)
        (vhc std)
        (checker dump)
        (checker schema)
        (prefix (ychr ground-types check_schema) cs:))

;; The dump of the library at path, as datum->text writes it. path must
;; give no diags.
(define (dump-of path)
  (let-values ([(lib diags) (front-end path)])
    (check-equal! (string-append path ": no diags") '() (diag-lines diags))
    (if lib
        (datum->text (library->datum lib))
        "")))

;; Each golden: a source and its .ast file. The ones in data/ast sit
;; next to their .ast. The others are checker fixtures.
(define goldens
  (append
   (map (lambda (f)
          (let ([path (string-append "tests/unit/data/ast/" f)])
            (pair path (string-append (path-root path) ".ast"))))
        (filter (lambda (f) (string=? (path-extension f) "sls"))
                (list-sort string<? (directory-list "tests/unit/data/ast"))))
   (list (pair "tests/checker/pass/forms.sls" "tests/unit/data/ast/pass-forms.ast")
         (pair "tests/checker/pending/narrowing.sls"
               "tests/unit/data/ast/pending-narrowing.ast")
         (pair "tests/checker/pending/match-constructors.sls"
               "tests/unit/data/ast/pending-match-constructors.ast"))))

(check! "golden files" (>= (length goldens) 3))

;; The dumps, in golden order. fold-left runs dump-of in order.
(define dumps
  (reverse (fold-left (lambda (acc g) (cons (dump-of (fst g)) acc)) '() goldens)))

(for-each (lambda (g got)
            (check-equal! (string-append (fst g) ": dump") (slurp (snd g)) got))
          goldens dumps)

;; Walks the datum d. A list head goes into heads, any other symbol
;; into atoms.
(define (walk! d heads atoms)
  (cond
    [(symbol? d) (hashtable-set! atoms d #t)]
    [(pair? d)
     (when (symbol? (car d)) (hashtable-set! heads (car d) #t))
     (for-each (lambda (x) (walk! x heads atoms))
               (if (symbol? (car d)) (cdr d) d))]
    [else (void)]))

;; Every sx constructor shows up in some golden: one with fields as a
;; list head, one with no fields as a bare symbol. The goldens are read
;; back, so a missing one can't hide in a string. o_match is never in
;; the AST: (vhc match) exports only the match form. A group is not
;; part of a library.
(let ([heads (make-eq-hashtable)]
      [atoms (make-eq-hashtable)])
  (for-each (lambda (text) (walk! (read (open-input-string text)) heads atoms)) dumps)
  (check-equal! "every constructor is in a golden" '()
                (filter (lambda (c)
                          (not (or (memq (cs:schema_ctor-name c) '(o_match group))
                                   (hashtable-contains?
                                    (if (null? (cs:schema_ctor-fields c)) atoms heads)
                                    (cs:schema_ctor-name c)))))
                        (apply append
                               (map (lambda (t)
                                      (if (cs:st_algebraic? t)
                                          (cs:st_algebraic-ctors t)
                                          '()))
                                    (cs:schema-types (read-schema "build/gen" 'sx)))))))
