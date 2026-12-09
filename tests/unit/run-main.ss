;;; The programs of tests/run/main, the GHC side only: their files are
;;; well formed, the README names each one, and each exports at each
;;; level with the installed GHC and the plugin (no boot store). Two
;;; shapes in the Core: derived Eq on a sum with fields calls patError
;;; (spec §14 item 29), and at -O1 rules give build (item 30).
(import (chezscheme) (tests harness) (tests unit-util)
        (only (tests core-util) read-bytes)
        (only (vhc core read) read-core-file)
        (only (vhc backend imports) name-text)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types core_file) cf:)
        (tests run-main))

(define work "build/test-run-main")

(system (string-append "rm -rf " work " && mkdir -p " work))

;;; parse-exit and parse-args

(check-equal! "exit: 3" 3 (parse-exit "3\n"))
(check-equal! "exit: no newline" 0 (parse-exit "0"))
(check-equal! "exit: 255" 255 (parse-exit "255\n"))
(check-equal! "exit: 256" #f (parse-exit "256\n"))
(check-equal! "exit: empty" #f (parse-exit ""))
(check-equal! "exit: sign" #f (parse-exit "-1\n"))
(check-equal! "exit: space" #f (parse-exit " 1\n"))
(check-equal! "args: none" '() (parse-args (bytevector)))
(check-equal! "args: lines" '("a" "b c" "" "é")
              (parse-args (string->utf8 "a\nb c\n\né\n")))
(check-equal! "args: no last newline" #f (parse-args (string->utf8 "a\nb")))
(check-equal! "args: not UTF-8" #f (parse-args (bytevector 97 255 10)))
(check-equal! "args: NUL" #f (parse-args (bytevector 97 0 10)))

;;; The set of programs

(define programs (main-programs))

(check! "at least 20 programs" (>= (length programs) 20))
(check-equal! "no problem with the files" '() (program-problems))
(check! "Show and Lists are programs"
        (and (member "Show" programs) (member "Lists" programs) #t))

;; The words of a README table row's last cell (the Program column),
;; split on commas and spaces. The header row gives "Program" and the
;; --- row "---": neither is a program.
(define (row-programs row)
  (let ([cells (filter (lambda (c) (not (string=? (trim c) "")))
                       (split-on #\| row))])
    (if (null? cells)
        '()
        (let ([last (car (last-pair cells))])
          (filter (lambda (w) (not (string=? w "")))
                  (apply append (map (lambda (c) (split-on #\space c))
                                     (split-on #\, last))))))))

;; s split at each c.
(define (split-on c s)
  (let loop ([cs (string->list s)] [cur '()] [acc '()])
    (cond
      [(null? cs) (reverse (cons (list->string (reverse cur)) acc))]
      [(char=? (car cs) c) (loop (cdr cs) '() (cons (list->string (reverse cur)) acc))]
      [else (loop (cdr cs) (cons (car cs) cur) acc)])))

;; s without spaces at either end.
(define (trim s)
  (let loop ([i 0] [j (string-length s)])
    (cond
      [(and (< i j) (char=? (string-ref s i) #\space)) (loop (+ i 1) j)]
      [(and (< i j) (char=? (string-ref s (- j 1)) #\space)) (loop i (- j 1))]
      [else (substring s i j)])))

;; The programs no row of the README's table names.
(define (readme-missing text)
  (let* ([rows (filter (lambda (l) (starts-with? l "|")) (split-lines text))]
         [named (apply append (map row-programs rows))])
    (filter (lambda (p) (not (member p named))) programs)))

(check-equal! "row: last cell" '("ST") (row-programs "| `runST`, ST and IORef | ST |"))
(check-equal! "row: two programs" '("Arith" "Lists")
              (row-programs "| x | Arith, Lists |"))
(check-equal! "row: header" '("Program") (row-programs "| Feature | Program |"))
(check-equal! "readme: named only in a feature cell" '("Hello")
              (filter (lambda (p) (string=? p "Hello"))
                      (readme-missing "| `putStrLn` like Hello | Args |\n")))

(let ([readme (string-append main-dir "/README.md")])
  (check! "README is there" (file-exists? readme))
  (when (file-exists? readme)
    (let ([text (slurp readme)])
      (check-equal! "README's table names every program" '() (readme-missing text))
      ;; Without the Integer row, Integer is missing.
      (check-equal! "README check sees a missing row" '("Integer")
                    (readme-missing
                     (apply string-append
                            (map (lambda (l) (string-append l "\n"))
                                 (filter (lambda (l) (not (ends-with? l "| Integer |")))
                                         (split-lines text)))))))))

;;; Each program, at each level

;; The unit and module of the .vcore at path, as a pair, or #f if
;; it doesn't read.
(define (vcore-unit-module path)
  (let-values ([(v diags) (read-core-file path)])
    (and v
         (let ([h (cf:vcore-header v)])
           (cons (core:header-unit h) (core:header-module h))))))

;; The names the .vcore at path refers to (its extids), as
;; unit:Module.occ.
(define (extid-names path)
  (let-values ([(v diags) (read-core-file path)])
    (if v
        (map (lambda (x) (name-text (core:extid-name x))) (cf:vcore-extids v))
        '())))

;; The modules p must export: Main, and the .hs files of its dir.
(define (wanted-modules p)
  (let ([own (string-append main-dir "/" p)])
    (list-sort string<?
               (cons "Main"
                     (if (file-directory? own)
                         (map path-root
                              (filter (lambda (f) (string=? (path-extension f) "hs"))
                                      (directory-list own)))
                         '())))))

(define pat-error-name "ghc-internal:GHC.Internal.Control.Exception.Base.patError")

(define build-name "ghc-internal:GHC.Internal.Base.build")

;; Exports p at level and checks what comes out.
(define (check-export! p level)
  (let ([label (string-append p " at " (car level))]
        [out (string-append work "/" (car level) "/" p "/out/main")])
    (let-values ([(st e paths cmd) (export-main! p level work #f)])
      (check-equal! (string-append label ": export") 0 st)
      (unless (= st 0) (printf "~a\n~a" cmd e))
      (let ([ums (map vcore-unit-module paths)]
            [main (string-append out "/Main.vcore")])
        (check! (string-append label ": Main.vcore") (file-exists? main))
        (check-equal! (string-append label ": every .vcore reads, in unit main")
                      (map (lambda (x) "main") paths)
                      (map (lambda (um) (if um (car um) "does not read")) ums))
        (check-equal! (string-append label ": the modules")
                      (wanted-modules p)
                      (list-sort string<? (map (lambda (um) (if um (cdr um) "")) ums)))
        (check-equal! (string-append label ": no .error") '()
                      (filter (lambda (f) (string=? (path-extension f) "error"))
                              (if (file-directory? out) (directory-list out) '())))
        (when (string=? p "Show")
          (check! (string-append label ": derived Eq calls patError")
                  (and (member pat-error-name (extid-names main)) #t)))
        (when (and (string=? p "Lists") (string=? (car level) "O1"))
          (check! (string-append label ": rules give build")
                  (and (member build-name (extid-names main)) #t)))))))

(for-each (lambda (level)
            (for-each (lambda (p) (check-export! p level)) programs))
          main-levels)
