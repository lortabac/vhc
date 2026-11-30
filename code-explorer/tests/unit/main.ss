;;; Tests for (code-explorer main): the arguments, the file list and the
;;; entry page. Writes under build/explorer-test/ only.
(import (chezscheme) (code-explorer main) (code-explorer tests harness)
        (vhc std))

(define out-dir "build/explorer-test")
(define list-file "build/explorer-test/files.txt")
(define page-path (string-append out-dir "/index.html"))

;; Does str have sub in it?
(define (contains? str sub)
  (let ([n (string-length str)] [m (string-length sub)])
    (let loop ([i 0])
      (cond
        [(> (+ i m) n) #f]
        [(string=? (substring str i (+ i m)) sub) #t]
        [else (loop (+ i 1))]))))

;; The text of a file, "" if it is not there.
(define (slurp-or-empty path)
  (if (file-exists? path) (read-file->string path) ""))

;; Writes text to path, replacing it.
(define (spit path text)
  (call-with-output-file path (lambda (p) (put-string p text)) 'replace))

;; The status of one main call, and the text it printed on stdout. Usage
;; and errors go to stderr and stay in the log.
(define (run-main args)
  (let ([status (box 0)])
    (let ([printed (with-output-to-string
                     (lambda () (set-box! status (main args))))])
      (values (unbox status) printed))))

;;; The arguments

;; No arguments is bad usage. The usage line goes to stderr, so the
;; stdout of make explorer stays the §2 contract.
(let-values ([(status printed) (run-main '())])
  (check-equal! "main: no arguments" (list 2 "") (list status printed)))

(let-values ([(status printed) (run-main (list "a" "b"))])
  (check-equal! "main: two arguments" 2 status))

;;; The file list

(ensure-directory! out-dir)
(spit list-file "Makefile\n\nvhc/std.sls\n")

;;; The run

;; No page of an earlier run: the checks below read only what this run
;; writes.
(when (file-exists? page-path)
  (delete-file page-path))

(define-values (status printed) (run-main (list "." list-file out-dir)))
(define page (slurp-or-empty page-path))

(check-equal! "main: three arguments" 0 status)
(check! "main: prints the entry page" (contains? printed page-path))
(check! "main: prints the unresolved count"
        (contains? printed "0 unresolved names"))
(check! "main: writes a page" (> (string-length page) 0))
;; The list file's blank line and trailing newline are not paths.
(check! "main: counts the paths" (contains? page "<p>2 files.</p>"))
(check! "main: lists every path"
        (and (contains? page "Makefile") (contains? page "vhc/std.sls")))

;; A missing list file is an input error, not a crash: an uncaught error
;; would exit 255 and take the whole run with it.
(let-values ([(status printed)
              (run-main (list "." "build/explorer-test/no-list.txt" out-dir))])
  (check-equal! "main: a missing list file" 1 status))
