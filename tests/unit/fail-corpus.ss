;;; The fail corpus covers every diag code: each code of
;;; checker/check_diag.chr has a row in part 1 of
;;; tests/checker/README.md, and the fail fixtures report it, unless it
;;; is in unit-only (a unit test covers it, see the README).
(import (chezscheme) (tests harness) (tests unit-util)
        (only (checker driver) front-end type-units default-max-type-diags)
        (only (checker sigs) load-sig-tables)
        (prefix (ychr ground-types check_diag) diag:))

;; Codes no fail fixture can report.
(define unit-only '(duplicate_library))

(define fail-dir "tests/checker/fail")

;;; Codes of check_diag.chr

;; The line without its "%" comment.
(define (drop-comment line)
  (let loop ([i 0])
    (cond
      [(= i (string-length line)) line]
      [(char=? (string-ref line i) #\%) (substring line 0 i)]
      [else (loop (+ i 1))])))

;; The words of text: runs of letters, digits and _.
(define (words text)
  (define (word-char? c) (or (char-alphabetic? c) (char-numeric? c) (char=? c #\_)))
  (let loop ([cs (string->list text)] [word '()] [acc '()])
    (define (flush) (if (null? word) acc (cons (list->string (reverse word)) acc)))
    (cond
      [(null? cs) (reverse (flush))]
      [(word-char? (car cs)) (loop (cdr cs) (cons (car cs) word) acc)]
      [else (loop (cdr cs) '() (flush))])))

;; The lines from the one that starts the code type to the one that
;; ends it with a ".", comments dropped.
(define (code-lines lines)
  (let skip ([lines lines])
    (cond
      [(null? lines) '()]
      [(contains? (car lines) "chr_type code --->")
       (let take ([lines lines] [acc '()])
         (let ([line (drop-comment (car lines))])
           (if (contains? line ".")
               (reverse (cons line acc))
               (take (cdr lines) (cons line acc)))))]
      [else (skip (cdr lines))])))

;; The codes, in file order, as strings.
(define chr-codes
  (let* ([lines (split-lines (slurp "checker/check_diag.chr"))]
         [ws (apply append (map words (code-lines lines)))])
    ;; ws starts with "chr_type" "code".
    (cddr ws)))

(check! "check_diag.chr: some codes" (> (length chr-codes) 40))

;;; Part 1 of the README

;; The text between the first two backquotes of line, or #f.
(define (first-quoted line)
  (let ([n (string-length line)])
    (let find-open ([i 0])
      (cond
        [(= i n) #f]
        [(char=? (string-ref line i) #\`)
         (let find-close ([j (+ i 1)])
           (cond
             [(= j n) #f]
             [(char=? (string-ref line j) #\`) (substring line (+ i 1) j)]
             [else (find-close (+ j 1))]))]
        [else (find-open (+ i 1))]))))

;; The codes of the rows of part 1: the lines that start with
;; "| `" between "## 1." and the next "## " heading.
(define readme-codes
  (let skip ([lines (split-lines (slurp "tests/checker/README.md"))])
    (cond
      [(null? lines) '()]
      [(starts-with? (car lines) "## 1.")
       (let take ([lines (cdr lines)] [acc '()])
         (cond
           [(or (null? lines) (starts-with? (car lines) "## ")) (reverse acc)]
           [(starts-with? (car lines) "| `")
            (take (cdr lines) (cons (first-quoted (car lines)) acc))]
           [else (take (cdr lines) acc)]))]
      [else (skip (cdr lines))])))

(check-equal! "README part 1: a row for each code" '()
              (filter (lambda (c) (not (member c readme-codes))) chr-codes))

(check-equal! "README part 1: no row for an unknown code" '()
              (filter (lambda (c) (not (member c chr-codes))) readme-codes))

;;; Codes the fail fixtures report

(define code-env (environment '(prefix (ychr ground-types check_diag) diag:)))

;; The code value of name, a string.
(define (code-value name)
  (eval (string->symbol (string-append "diag:" name)) code-env))

(define fail-files
  (map (lambda (f) (string-append fail-dir "/" f))
       (filter (lambda (f) (string=? (path-extension f) "sls"))
               (list-sort string<? (directory-list fail-dir)))))

;; The diags of all the fail fixtures, typed as bin/vhc-check does.
(define fail-diags
  (let*-values ([(units diags) (front-end (map car (library-directories)) "build/gen"
                                          fail-files)]
                [(type-diags ifaces)
                 (type-units (load-sig-tables "checker/prims") units diags
                             default-max-type-diags)])
    (append diags type-diags)))

(define (seen? name)
  (let ([c (code-value name)])
    (exists (lambda (d) (eq? (diag:diag-code d) c)) fail-diags)))

(define (unit-only? name)
  (memq (string->symbol name) unit-only))

(check-equal! "every code but unit-only is reported by a fail fixture" '()
              (filter (lambda (name) (not (or (unit-only? name) (seen? name))))
                      chr-codes))

(check-equal! "no unit-only code is reported by a fail fixture" '()
              (filter (lambda (name) (and (unit-only? name) (seen? name)))
                      chr-codes))
