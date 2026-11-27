;;; The front end as the tests run it: (checker driver) on one file,
;;; and the AST of a source text.
(library (tests front-end)
  (export front-end ast-of diag-lines)
  (import (chezscheme)
          (vhc std)
          (checker read)
          (checker header)
          (checker scope)
          (checker ast)
          (prefix (checker driver) driver:)
          (prefix (ychr ground-types sx) sx:)
          (prefix (ychr ground-types check_diag) diag:))

  ;; The source dirs of library-directories, as bin/vhc-check passes
  ;; them.
  (define (roots)
    (map car (library-directories)))

  ;; The sx library of the file at path (or #f) and its diags, sorted,
  ;; as the driver gives them. Only the diags of this file are kept:
  ;; not those of the libraries the driver chased.
  (define (front-end path)
    (let-values ([(units diags) (driver:front-end (roots) "build/gen" (list path))])
      (let ([u (find driver:unit-given? units)]
            [file (normalize-path path)])
        (values (and u (driver:unit-lib u))
                (filter (lambda (d) (string=? (sx:loc-file (diag:diag-loc d)) file))
                        diags)))))

  ;; The library (or #f) and the diags of the source text, read as
  ;; t.sls. Reading, the header and the imports must have no diags.
  (define (ast-of text)
    (let-values ([(s diags) (read-library "t.sls" text)])
      (unless (and s (null? diags))
        (error 'ast-of "does not read" text))
      (let-values ([(h diags) (parse-header "t.sls" s)])
        (unless (and h (null? diags))
          (error 'ast-of "bad header" text))
        (let*-values ([(env) (new-library-env (roots) "build/gen" '())]
                      [(sc diags) (library-scope! env h)])
          (unless (null? diags)
            (error 'ast-of "bad imports" text))
          (header->library h sc #f)))))

  ;; The diags as lines, as the driver prints them: sorted, notes
  ;; under their diag.
  (define (diag-lines diags)
    (apply append (map driver:diag->lines (driver:sort-diags diags)))))
