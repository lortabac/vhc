;;; Runs the checker fixtures through the front end, until T05's runner
;;; does: pass/ gives no diags, each fail/ file gives its .expected
;;; lines. Also checks that the checker's own code gives no diags.
(import (chezscheme) (tests harness) (tests unit-util) (tests front-end)
        (prefix (ychr ground-types sx) sx:))

;; The .sls files in dir, sorted, as dir/name.
(define (sls-files dir)
  (map (lambda (f) (string-append dir "/" f))
       (filter (lambda (f) (string=? (path-extension f) "sls"))
               (list-sort string<? (directory-list dir)))))

(define (lines->string lines)
  (apply string-append (map (lambda (l) (string-append l "\n")) lines)))

;; The library name that path should have: a/b/c.sls is (a b c).
(define (path->name path)
  (let loop ([cs (string->list (path-root path))] [cur '()] [acc '()])
    (define (word) (string->symbol (list->string (reverse cur))))
    (cond
      [(null? cs) (reverse (cons (word) acc))]
      [(char=? (car cs) #\/) (loop (cdr cs) '() (cons (word) acc))]
      [else (loop (cdr cs) (cons (car cs) cur) acc)])))

;; Checks that path gives no diags, and a library named after its path.
(define (check-clean! path)
  (let-values ([(lib diags) (front-end path)])
    (check-equal! (string-append path ": no diags") "" (lines->string (diag-lines diags)))
    (check! (string-append path ": a library") (and lib #t))
    (when lib
      (check-equal! (string-append path ": name") (path->name path)
                    (sx:at-node (sx:library-name lib))))))

;;; pass/

(define pass-files (sls-files "tests/checker/pass"))

(check! "pass fixtures" (>= (length pass-files) 3))
(for-each check-clean! pass-files)

;;; fail/

(define fail-files (sls-files "tests/checker/fail"))

(check! "at least 12 fail fixtures" (>= (length fail-files) 12))

(for-each
 (lambda (path)
   (let ([expected (string-append (path-root path) ".expected")])
     (cond
       [(not (file-exists? expected))
        (check! (string-append expected " exists") #f)]
       [else
        (let-values ([(lib diags) (front-end path)])
          (check-equal! (string-append path ": diags") (slurp expected)
                        (lines->string (diag-lines diags)))
          (check! (string-append path ": some diag") (pair? diags)))])))
 fail-files)

;; No .expected without its .sls.
(check-equal! "no stray .expected" '()
              (filter (lambda (f)
                        (and (string=? (path-extension f) "expected")
                             (not (file-exists? (string-append "tests/checker/fail/"
                                                               (path-root f) ".sls")))))
                      (directory-list "tests/checker/fail")))

;;; The checker's own code

(define checker-files (sls-files "checker"))

(check! "checker files" (>= (length checker-files) 10))
(for-each check-clean! checker-files)
