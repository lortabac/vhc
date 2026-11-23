;;; The real bench/c programs, quick and offline (no GHC): the files
;;; each program needs, their sums, the generators (run, and their
;;; inputs_sha256), no +RTS, no big tracked file.
(import (chezscheme) (tests harness) (tests unit-util))

(define vhc-git "git -c safe.directory=\"$PWD\"")
(define work "build/test-bench-c")

;; Runs cmd; checks it exits 0; its stdout.
(define (output what cmd)
  (let-values ([(status out err) (run-capture cmd)])
    (check-equal! (string-append what ": status 0") 0 status)
    (unless (= 0 status) (printf "~a stderr:\n~a" what err))
    out))

(define (strip s)
  (let loop ([cs (reverse (string->list s))])
    (if (and (pair? cs) (char-whitespace? (car cs)))
        (loop (cdr cs))
        (list->string (reverse cs)))))

;; The words of a string, split on white space.
(define (split-words s)
  (let loop ([cs (string->list s)] [cur '()] [acc '()])
    (define (flush) (if (null? cur) acc (cons (list->string (reverse cur)) acc)))
    (cond [(null? cs) (reverse (flush))]
          [(char-whitespace? (car cs)) (loop (cdr cs) '() (flush))]
          [else (loop (cdr cs) (cons (car cs) cur) acc)])))

(define progs
  (split-lines (output "list c" (string-append bench-clean-env " sh tools/bench-suite.sh list c"))))
(check-equal! "bench/c: 21 programs" 21 (length progs))
(check! "bench/c/LICENSE" (file-exists? "bench/c/LICENSE"))

(output "work dir" (string-append "rm -rf " work " && mkdir -p " work))

;; The sum of the sources under dir, as tools/bench-suite.sh's inputs_sum.
(define inputs-sum-cmd
  (string-append
   "find . -type f \\( -name '*.hs' -o -name '*.lhs' -o -name '*.hs-boot'"
   " -o -name '*.lhs-boot' \\) | LC_ALL=C sort | xargs sha256sum | sha256sum | cut -c 1-64"))

;; The value of the "inputs_sha256:" line of a SOURCE file, or #f.
(define (source-sum path)
  (let ([ls (filter (lambda (l) (starts-with? l "inputs_sha256: "))
                    (split-lines (slurp path)))])
    (and (pair? ls) (strip (substring (car ls) 15 (string-length (car ls)))))))

(for-each
 (lambda (p)
   (let* ([d (string-append "bench/c/" p "/")]
          [has? (lambda (f) (file-exists? (string-append d f)))]
          [gen? (has? "gen.sh")])
     (for-each
      (lambda (f) (check! (string-append "c/" p ": has " f) (has? f)))
      (list "SOURCE" "compile-only" "hc-opts" "files.sha256"))
     (output (string-append "c/" p ": sha256sum -c")
             (string-append "cd " d " && sha256sum -c files.sha256"))
     (check-equal!
      (string-append "c/" p ": files = files.sha256 names")
      (output "listed"
              (string-append "cd " d " && awk '{print $2}' files.sha256 | LC_ALL=C sort"))
      (output "present"
              (string-append "cd " d " && ls | grep -v -x -e SOURCE -e compile-only"
                             " -e hc-opts -e files.sha256 | LC_ALL=C sort")))
     (when (has? "hc-opts")
       (check! (string-append "c/" p ": hc-opts starts with -O, -O0, -O1 or -O2")
               (let ([w (car (split-words (slurp (string-append d "hc-opts"))))])
                 (and (member w '("-O" "-O0" "-O1" "-O2")) #t))))
     (when (has? "hc-opts")
       (check! (string-append "c/" p ": no +RTS in hc-opts")
               (not (contains? (slurp (string-append d "hc-opts")) "+RTS"))))
     (when (has? "compile-only")
       (let ([root (strip (slurp (string-append d "compile-only")))])
         (check! (string-append "c/" p ": root " root " or gen.sh") (or gen? (has? root)))))
     (when gen?
       (let ([w (string-append work "/" p)]
             [want (source-sum (string-append d "SOURCE"))])
         (check! (string-append "c/" p ": SOURCE has inputs_sha256") (and want #t))
         (check-equal!
          (string-append "c/" p ": gen.sh reproduces inputs_sha256")
          want
          (strip (output (string-append "gen " p)
                         (string-append "mkdir -p " w " && cd " w
                                        " && sh ../../../" d "gen.sh > /dev/null"
                                        " && " inputs-sum-cmd))))))))
 progs)

(check-equal! "no tracked file under bench/c over 1 MB" ""
              (output "sizes"
                      (string-append vhc-git " ls-files -z bench/c | xargs -0 stat -c '%s %n'"
                                     " | awk '$1 > 1048576'")))
