;;; The front end as the tests run it, until bin/vhc-check does (S02.T05):
;;; read, header, scope, ast.
(library (tests front-end)
  (export front-end diag->line diag-lines)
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
