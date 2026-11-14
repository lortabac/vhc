;;; Tests for (checker order): which libraries are checked, the chase,
;;; the order and the diags.
(import (chezscheme) (tests harness) (vhc std)
        (checker read)
        (checker header)
        (checker order)
        (prefix (ychr ground-types sx) sx:)
        (prefix (ychr ground-types scope) scope:)
        (prefix (ychr ground-types check_diag) diag:))

;;; Helpers

(define data "tests/unit/data/order")

;; The header of text, read as the file path. The text must parse.
(define (parse path text)
  (let-values ([(s diags) (read-library path text)])
    (unless (and s (null? diags))
      (error 'parse "does not read" path))
    (let-values ([(h diags) (parse-header path s)])
      (unless (and h (null? diags))
        (error 'parse "bad header" path))
      h)))

(define (header-at path)
  (parse path (read-file->string path)))

;; A library name with these imports, as text.
(define (lib-text name imports)
  (format "(library ~s (export) (import ~a))" name imports))

(define (code->symbol c)
  (cond
    [(diag:import_cycle? c) 'import_cycle]
    [(diag:library_path? c) 'library_path]
    [(diag:duplicate_library? c) 'duplicate_library]
    [(diag:bad_export? c) 'bad_export]
    [else 'other]))

(define (loc->list l)
  (list (sx:loc-file l) (sx:loc-line l) (sx:loc-col l)))

;; A diag as (code (file line col) message notes), with notes as
;; ((file line col) message).
(define (diag->list d)
  (list (code->symbol (diag:diag-code d))
        (loc->list (diag:diag-loc d))
        (diag:diag-message d)
        (map (lambda (n) (list (loc->list (diag:note-loc n)) (diag:note-message n)))
             (diag:diag-details d))))

;; (names diags) of library-order.
(define (order roots given)
  (let-values ([(hs diags) (library-order roots given)])
    (list (map (lambda (h) (sx:at-node (scope:header-name h))) hs)
          (map diag->list diags))))

(define (in dir file) (string-append data "/" dir "/" file))

;; The headers of files in data/dir.
(define (headers dir files)
  (map (lambda (f) (header-at (in dir f))) files))

;; The header of a library at path, with no exports.
(define (lib-at path name imports)
  (parse path (lib-text name imports)))

;;; Chain: a imports b, b imports c

(define chain (string-append data "/chain"))

(check-equal! "chain: dependency order"
              '(((c) (b) (a)) ())
              (order '() (headers "chain" '("a.sls" "b.sls" "c.sls"))))

(check-equal! "chain: chased from a"
              '(((c) (b) (a)) ())
              (order (list chain) (headers "chain" '("a.sls"))))

(check-equal! "chain: no roots, no chase"
              '(((a)) ())
              (order '() (headers "chain" '("a.sls"))))

(let-values ([(hs diags) (library-order (list chain) (headers "chain" '("a.sls")))])
  (check-equal! "chain: chased files" (list (in "chain" "c.sls") (in "chain" "b.sls")
                                            (in "chain" "a.sls"))
                (map scope:header-file hs)))

;;; Cycles

(define x-y-cycle
  (list 'import_cycle (list (in "cycle" "x.sls") 2 44)
        "import cycle: (x) imports (y), which imports (x)"
        (list (list (list (in "cycle" "y.sls") 2 50) "(y) imports (x) here"))))

(check-equal! "cycle: one diag, both kept"
              (list '((x) (y)) (list x-y-cycle))
              (order '() (headers "cycle" '("x.sls" "y.sls"))))

(check-equal! "cycle: chased"
              (list '((x) (y)) (list x-y-cycle))
              (order (list (string-append data "/cycle"))
                     (headers "cycle" '("x.sls"))))

;; The diag starts at the first library of the cycle, in input order.
(check-equal! "cycle: from the first given"
              '((y) (x))
              (car (order '() (headers "cycle" '("y.sls" "x.sls")))))
(check-equal! "cycle: the diag is at y"
              (list (in "cycle" "y.sls") 2 50)
              (cadar (cadr (order '() (headers "cycle" '("y.sls" "x.sls"))))))

;; "(library (s) (export) (import (chezscheme) " is 43 chars.
(check-equal! "self-import"
              '(((s)) ((import_cycle ("s.sls" 1 44) "import cycle: (s) imports (s)" ())))
              (order '() (list (lib-at "s.sls" '(s) "(chezscheme) (s)"))))

(check-equal! "a cycle with a user and a dependency"
              (list '((r) (p) (q) (o))
                    (list (list 'import_cycle '("p.sls" 1 44)
                                "import cycle: (p) imports (q), which imports (p)"
                                '((("q.sls" 1 44) "(q) imports (p) here")))))
              (order '() (list (lib-at "o.sls" '(o) "(chezscheme) (p)")
                               (lib-at "p.sls" '(p) "(chezscheme) (q) (r)")
                               (lib-at "q.sls" '(q) "(chezscheme) (p)")
                               (lib-at "r.sls" '(r) "(chezscheme)"))))

;; The diag of a cycle (a) imports (b), which imports (a), all at col
;; 44 of line 1 of a.sls and b.sls.
(define (two-cycle a b)
  (list 'import_cycle (list (format "~a.sls" a) 1 44)
        (format "import cycle: (~a) imports (~a), which imports (~a)" a b a)
        (list (list (list (format "~a.sls" b) 1 44)
                    (format "(~a) imports (~a) here" b a)))))

(check-equal! "two cycles, two diags"
              (list '((a) (b) (c) (d)) (list (two-cycle 'a 'b) (two-cycle 'c 'd)))
              (order '() (list (lib-at "a.sls" '(a) "(chezscheme) (b)")
                               (lib-at "b.sls" '(b) "(chezscheme) (a)")
                               (lib-at "c.sls" '(c) "(chezscheme) (d)")
                               (lib-at "d.sls" '(d) "(chezscheme) (c)"))))

(check-equal! "a figure-8: one SCC, one diag"
              (list '((p) (q) (r)) (list (two-cycle 'p 'q)))
              (order '() (list (lib-at "p.sls" '(p) "(chezscheme) (q) (r)")
                               (lib-at "q.sls" '(q) "(chezscheme) (p)")
                               (lib-at "r.sls" '(r) "(chezscheme) (p)"))))

(check-equal! "a self-import of the first, in a larger SCC"
              '(((p) (q))
                ((import_cycle ("p.sls" 1 44) "import cycle: (p) imports (p)" ())))
              (order '() (list (lib-at "p.sls" '(p) "(chezscheme) (p) (q)")
                               (lib-at "q.sls" '(q) "(chezscheme) (p)"))))

;; "(except" and "(rename" are at col 44, so the names are at col 52.
(check-equal! "except and rename are walked down"
              (list '((c) (d))
                    (list (list 'import_cycle '("c.sls" 1 52)
                                "import cycle: (c) imports (d), which imports (c)"
                                '((("d.sls" 1 52) "(d) imports (c) here")))))
              (order '() (list (lib-at "c.sls" '(c) "(chezscheme) (except (d) f)")
                               (lib-at "d.sls" '(d) "(chezscheme) (rename (c) (x y))"))))

(check-equal! "unrelated libraries keep input order"
              '(((z) (a)) ())
              (order '() (list (lib-at "z.sls" '(z) "(chezscheme)")
                               (lib-at "a.sls" '(a) "(chezscheme)"))))

(check-equal! "a longer cycle: a shortest one through the first"
              (list '((p) (q) (u))
                    (list (list 'import_cycle '("p.sls" 1 44)
                                (string-append "import cycle: (p) imports (q),"
                                               " which imports (u), which imports (p)")
                                '((("q.sls" 1 44) "(q) imports (u) here")
                                  (("u.sls" 1 44) "(u) imports (p) here")))))
              (order '() (list (lib-at "p.sls" '(p) "(chezscheme) (q)")
                               (lib-at "q.sls" '(q) "(chezscheme) (u)")
                               (lib-at "u.sls" '(u) "(chezscheme) (p) (q)"))))

;;; What is checked

(check-equal! "a missing project import: no diag here"
              '(((t)) ())
              (order (list chain) (list (lib-at "t.sls" '(t) "(chezscheme) (nowhere)"))))

(check-equal! "std, match and trusted libraries are dropped"
              '(((t)) ())
              (order '() (list (header-at "vhc/std.sls")
                               (header-at "vhc/match.sls")
                               (lib-at "ychr/runtime.sls" '(ychr runtime) "(chezscheme)")
                               (lib-at "t.sls" '(t) "(chezscheme) (vhc std)"))))

(check-equal! "a name that doesn't follow the path"
              (list '((tests wrong-name))
                    (list (list 'library_path '("tests/unit/data/mismatch.sls" 2 10)
                                (string-append "library (tests wrong-name) must be in a"
                                               " file whose path ends in"
                                               " tests/wrong-name.sls")
                                '())))
              (order '() (list (header-at "tests/unit/data/mismatch.sls"))))

(check-equal! "the path may have a dir before the name"
              '(((a b)) ())
              (order '() (list (lib-at "src/a/b.sls" '(a b) "(chezscheme)"))))

(check-equal! "the path must end at a /"
              '((library_path ("xa/b.sls" 1 10)
                              "library (a b) must be in a file whose path ends in a/b.sls"
                              ()))
              (cadr (order '() (list (lib-at "xa/b.sls" '(a b) "(chezscheme)")))))

(let ([first-t (lib-at "t.sls" '(t) "(chezscheme)")])
  (let-values ([(hs diags)
                (library-order '() (list first-t
                                         (lib-at "other/t.sls" '(t) "(chezscheme)")))])
    (check! "duplicate: the first is kept" (and (= (length hs) 1) (eq? (car hs) first-t)))
    (check-equal! "duplicate: the diag"
                  '((duplicate_library ("other/t.sls" 1 10) "library (t) is defined twice"
                                       ((("t.sls" 1 10) "first defined here"))))
                  (map diag->list diags))))

(check-equal! "a dropped duplicate: no chase, no edges"
              '(((t) (u))
                ((duplicate_library ("other/t.sls" 1 10) "library (t) is defined twice"
                                    ((("t.sls" 1 10) "first defined here")))))
              (order (list chain) (list (lib-at "t.sls" '(t) "(chezscheme)")
                                        (lib-at "other/t.sls" '(t) "(chezscheme) (u) (a)")
                                        (lib-at "u.sls" '(u) "(chezscheme) (t)"))))

(check-equal! "libraries named like built-ins or ychr are dropped"
              '(() ())
              (order '() (list (lib-at "rnrs/x.sls" '(rnrs x) "(chezscheme)")
                               (lib-at "ychr/foo.sls" '(ychr foo) "(chezscheme)")
                               (lib-at "chezscheme.sls" '(chezscheme) "(rnrs)"))))

;;; The chase and bad libraries

(check-equal! "chase: libraries that read and have their name; diags of one that doesn't"
              (list '((dup) (top))
                    (list (list 'bad_export (list (in "chase" "dup.sls") 2 26)
                                "f is exported twice"
                                (list (list (list (in "chase" "dup.sls") 2 24)
                                            "first exported here")))
                          (list 'other (list (in "chase" "broken.sls") 2 1)
                                "unexpected end-of-file reading list" '())))
              (order (list (string-append data "/chase"))
                     (headers "chase" '("top.sls"))))

(check-equal! "chase: bad libraries imported twice: their diags once"
              (list '((dup) (top) (top2))
                    (list (list 'bad_export (list (in "chase" "dup.sls") 2 26)
                                "f is exported twice"
                                (list (list (list (in "chase" "dup.sls") 2 24)
                                            "first exported here")))
                          (list 'other (list (in "chase" "broken.sls") 2 1)
                                "unexpected end-of-file reading list" '())))
              (order (list (string-append data "/chase"))
                     (append (headers "chase" '("top.sls"))
                             (list (lib-at "top2.sls" '(top2)
                                           "(chezscheme) (broken) (other)")))))
