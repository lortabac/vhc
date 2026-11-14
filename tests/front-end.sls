;;; The front end as the tests run it, until bin/vhc-check does (S02.T05):
;;; read, header, scope, ast.
(library (tests front-end)
  (export front-end ast-of diag->line diag-lines)
  (import (chezscheme)
          (vhc std)
          (checker read)
          (checker header)
          (checker scope)
          (checker ast)
          (prefix (ychr ground-types sx) sx:)
          (prefix (ychr ground-types check_diag) diag:))

  ;; The sx library of the file at path (or #f) and all the diags, in
  ;; the order found. Each step runs only if the one before gave a
  ;; result.
  (define (front-end path)
    (let-values ([(s read-diags) (read-library path (read-file->string path))])
      (if (not s)
          (values #f read-diags)
          (let-values ([(h header-diags) (parse-header path s)])
            (if (not h)
                (values #f (append read-diags header-diags))
                (let*-values ([(env) (new-library-env (map car (library-directories))
                                                      "build/gen" '())]
                              [(sc scope-diags) (library-scope! env h)]
                              [(lib ast-diags) (header->library h sc)])
                  (values lib
                          (append read-diags header-diags scope-diags ast-diags))))))))

  ;; The library (or #f) and the diags of the source text, read as
  ;; t.sls. Reading, the header and the imports must have no diags.
  (define (ast-of text)
    (let-values ([(s diags) (read-library "t.sls" text)])
      (unless (and s (null? diags))
        (error 'ast-of "does not read" text))
      (let-values ([(h diags) (parse-header "t.sls" s)])
        (unless (and h (null? diags))
          (error 'ast-of "bad header" text))
        (let*-values ([(env) (new-library-env (map car (library-directories))
                                              "build/gen" '())]
                      [(sc diags) (library-scope! env h)])
          (unless (null? diags)
            (error 'ast-of "bad imports" text))
          (header->library h sc)))))

  ;; "path:line:col: error: message". Notes are not shown.
  (define (diag->line d)
    (let ([l (diag:diag-loc d)])
      (format "~a:~a:~a: ~a: ~a" (sx:loc-file l) (sx:loc-line l) (sx:loc-col l)
              (if (diag:error? (diag:diag-severity d)) "error" "warning")
              (diag:diag-message d))))

  ;; The diags as lines, sorted by file then position. Diags at the
  ;; same place keep their order.
  (define (diag-lines diags)
    (map diag->line
         (list-sort (lambda (a b)
                      (let ([x (diag:diag-loc a)] [y (diag:diag-loc b)])
                        (cond
                          [(not (string=? (sx:loc-file x) (sx:loc-file y)))
                           (string<? (sx:loc-file x) (sx:loc-file y))]
                          [(not (= (sx:loc-line x) (sx:loc-line y)))
                           (< (sx:loc-line x) (sx:loc-line y))]
                          [else (< (sx:loc-col x) (sx:loc-col y))])))
                    diags))))
