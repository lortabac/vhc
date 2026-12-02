;;; tools/boot-check.ss: the table, modules.tsv, diags.txt and the exit
;;; status. On the goldens: all ok. On a copy with a file with a read
;;; diag, a Lint error and a .error file: three diags, exit 1. A file
;;; with no externals, a file that is not UTF-8, a missing CORE-DIR:
;;; exit 2. The diag sample on stderr comes after the table.
;;;
;;; No test has a print-compare diag: the reader rejects every text
;;; that prints differently (a printer bug would be needed), so that
;;; branch of check-vcore has no test.
(import (chezscheme) (tests harness) (tests unit-util))

(define work "build/test-boot-check")

(define golden "tests/core/golden")

;; Runs the tool on core and out (a dir under work). Returns the exit
;; status, stdout and stderr.
(define (boot-check core out)
  (run-capture (string-append (scheme-command) " --program tools/boot-check.ss "
                              core " " out)))

;; The words of a line.
(define (words line)
  (let loop ([cs (string->list line)] [cur '()] [acc '()])
    (cond
      [(null? cs)
       (reverse (if (null? cur) acc (cons (list->string (reverse cur)) acc)))]
      [(char=? (car cs) #\space)
       (loop (cdr cs) '() (if (null? cur) acc (cons (list->string (reverse cur)) acc)))]
      [else (loop (cdr cs) (cons (car cs) cur) acc)])))

;; The row of the table that starts with name, as words.
(define (table-row out name)
  (let ([rows (filter (lambda (ws) (and (pair? ws) (string=? (car ws) name)))
                      (map words (split-lines out)))])
    (if (null? rows) '() (car rows))))

;; Columns: unit modules MB lines read print lint diags errors.
(define (col row i)
  (if (< i (length row)) (list-ref row i) "missing"))

(define (line-count path)
  (length (split-lines (slurp path))))

;;; Goldens

(system (string-append "rm -rf " work " && mkdir -p " work))

(let-values ([(status out err) (boot-check golden (string-append work "/ok"))])
  (check-equal! "goldens: status 0" 0 status)
  (check-equal! "goldens: no stderr" "" err)
  (let ([main (table-row out "main")]
        [total (table-row out "total")])
    (check-equal! "goldens: main modules" "37" (col main 1))
    (check-equal! "goldens: main diags" "0" (col main 7))
    (check-equal! "goldens: main errors" "0" (col main 8))
    (check-equal! "goldens: total modules" "37" (col total 1)))
  (check! "goldens: peak RSS line" (contains? out "peak RSS "))
  (check-equal! "goldens: modules.tsv rows" 37
                (line-count (string-append work "/ok/modules.tsv")))
  (check-equal! "goldens: diags.txt empty" ""
                (slurp (string-append work "/ok/diags.txt"))))

;;; A broken copy

(define bad-in (string-append work "/in"))

(define lint-fail "tests/core/lint/fail/arity-coarg-let.vcore")

;; A trailing empty line is a read diag.
(system (string-append "mkdir -p " bad-in "/bad && cp -r " golden "/main "
                       bad-in "/main"
                       " && printf '\\n' >> " bad-in "/main/AbsBoot.vcore"
                       " && cp " lint-fail " " bad-in "/bad/Lint.vcore"
                       " && printf 'vhc-export: Gone: boom\\n' > "
                       bad-in "/bad/Gone.error"))

(let-values ([(status out err) (boot-check bad-in (string-append work "/bad"))])
  (check-equal! "broken copy: status 1" 1 status)
  (let ([main (table-row out "main")]
        [bad (table-row out "bad")]
        [total (table-row out "total")])
    (check-equal! "broken copy: main modules" "37" (col main 1))
    (check-equal! "broken copy: main diags" "1" (col main 7))
    (check-equal! "broken copy: main errors" "0" (col main 8))
    (check-equal! "broken copy: bad modules" "1" (col bad 1))
    (check-equal! "broken copy: bad diags" "1" (col bad 7))
    (check-equal! "broken copy: bad errors" "1" (col bad 8))
    (check-equal! "broken copy: total modules" "38" (col total 1))
    (check-equal! "broken copy: total diags" "2" (col total 7))
    (check-equal! "broken copy: total errors" "1" (col total 8)))
  (let ([diags (slurp (string-append work "/bad/diags.txt"))])
    (check-equal! "broken copy: diags.txt lines" 3 (length (split-lines diags)))
    (check! "diags.txt: read diag" (contains? diags "AbsBoot.vcore"))
    (check! "diags.txt: lint" (contains? diags "bad/Lint.vcore"))
    (check! "diags.txt: error text" (contains? diags "vhc-export: Gone: boom")))
  (check-equal! "broken copy: stderr has the three diags" 3 (length (split-lines err)))
  (check-equal! "broken copy: modules.tsv rows" 39
                (line-count (string-append work "/bad/modules.tsv")))
  (let ([tsv (slurp (string-append work "/bad/modules.tsv"))])
    (check! "modules.tsv: error status" (contains? tsv "\terror\n"))
    (check! "modules.tsv: diag status" (contains? tsv "\tdiag\n"))))

;; The index of sub in str, or #f.
(define (index-of str sub)
  (let ([n (string-length str)] [m (string-length sub)])
    (let loop ([i 0])
      (cond
        [(> (+ i m) n) #f]
        [(string=? (substring str i (+ i m)) sub) i]
        [else (loop (+ i 1))]))))

;; stdout and stderr in one stream: the diag sample comes after the
;; table and the peak RSS line.
(let-values ([(status out err)
              (run-capture (string-append (scheme-command)
                                          " --program tools/boot-check.ss "
                                          bad-in " " work "/order 2>&1"))])
  (let ([rss (index-of out "peak RSS ")]
        [diag (index-of out "vhc-export: Gone: boom")])
    (check! "sample after the table"
            (and rss diag (> diag rss)))))

;;; Tool problems

(let-values ([(status out err) (boot-check (string-append work "/nope")
                                           (string-append work "/none"))])
  (check-equal! "missing CORE-DIR: status 2" 2 status)
  (check! "missing CORE-DIR: message" (contains? err "boot-check:")))

;;; Problem files: the run goes on, exit 2

;; Runs the tool on a unit "p" that has one golden file and the given
;; shell command's file. Checks the exit status 2, the problem row, the
;; message (diags.txt and stderr) and that the golden file was checked.
(define (check-problem! label setup-cmd message)
  (let ([in (string-append work "/" label "-in")]
        [out (string-append work "/" label "-out")])
    (system (string-append "mkdir -p " in "/p && cp " golden "/main/AbsBoot.vcore "
                           in "/p/ && " setup-cmd " " in "/p/Zed.vcore"))
    (let-values ([(status stdout err) (boot-check in out)])
      (let ([p (table-row stdout "p")]
            [tsv (slurp (string-append out "/modules.tsv"))])
        (check-equal! (string-append label ": status 2") 2 status)
        (check-equal! (string-append label ": modules") "2" (col p 1))
        (check-equal! (string-append label ": diags") "1" (col p 7))
        (check! (string-append label ": total row") (pair? (table-row stdout "total")))
        (check! (string-append label ": problem row") (contains? tsv "\tproblem\n"))
        (check! (string-append label ": message in diags.txt")
                (contains? (slurp (string-append out "/diags.txt")) message))
        (check! (string-append label ": message on stderr") (contains? err message))))))

(check-problem! "no-externals" "cp tests/core/lint/no-externals.vcore"
                "Zed.vcore: no externals section")

(check-problem! "bad-utf8" "printf '\\377\\n' >" "Zed.vcore: not valid UTF-8")
