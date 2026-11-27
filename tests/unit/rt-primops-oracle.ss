;;; The primops against GHC (docs/runtime.md). Builds and runs
;;; tests/run/oracle/Oracle.hs with GHC, then calls our procedure on
;;; the args of each line and compares the results. Everything it
;;; writes is under build/oracle. Without GHC, or with a GHC other
;;; than 9.14.1, it prints a line and checks only its self-tests (no
;;; exit: the runner would count it as a crash).
;;; An rt- test: it runs against both variants. The second build is a
;;; no-op for GHC.
(import (chezscheme) (tests harness)
        (only (tests unit-util) ghc-bin slurp-or-empty split-tabs))

;; The libraries under test. A new primop library goes here.
(define libraries '((vhc runtime primops-int) (vhc runtime primops-narrow)))

(define dir "build/oracle")

;;; Names and tokens

;; The runtime name of occ: prim: then occ with # as ^. A copy of
;; primop-symbol in (vhc backend names): an rt- test can't import the
;; backend. primops-contract.ss checks that the two agree.
(define (occ->symbol occ)
  (string->symbol
   (string-append "prim:"
                  (list->string
                   (map (lambda (c) (if (char=? c #\#) #\^ c)) (string->list occ))))))

;; A token of Oracle.hs as a value. Decimal is an exact integer: Int#,
;; Word#, Char# (the code point), IntN#, WordN#. A new token kind is a
;; new case here and in value->token.
(define (token->value tok)
  (let ([n (string->number tok 10)])
    (if (and n (exact? n) (integer? n))
        n
        (error 'token->value "unknown token" tok))))

;; Our value v as a token of the kind of want, GHC's token. There is
;; one kind for now, so want is not read yet: a new kind tests it.
(define (value->token v want)
  (if (and (integer? v) (exact? v))
      (number->string v)
      (format "not an exact integer: ~s" v)))

;;; Running GHC

;; The text of a condition, or of any other raised value.
(define (raised->text e)
  (if (condition? e)
      (call-with-string-output-port (lambda (p) (display-condition e p)))
      (format "~s" e)))

(define version-file (string-append dir "/ghc-version.txt"))

;; GHC's version, as text, or #f when GHC doesn't run.
(define (ghc-version)
  (system (string-append "mkdir -p " dir "/tmp"))
  (if (= 0 (system (string-append (ghc-bin) " --numeric-version >" version-file
                                  " 2>/dev/null")))
      (let ([text (slurp-or-empty version-file)])
        (if (and (> (string-length text) 0)
                 (char=? (string-ref text (- (string-length text) 1)) #\newline))
            (substring text 0 (- (string-length text) 1))
            text))
      #f))

;; The oracle's results are GHC 9.14.1's (the pinned version).
(define wanted-version "9.14.1")

;; Builds the oracle. GHC skips the build when it is up to date.
(define (build-oracle!)
  (system (string-append (ghc-bin) " -package-env - -O0 -v0 -Wall"
                     " -tmpdir " dir "/tmp -outputdir " dir "/obj -o " dir "/oracle"
                     " tests/run/oracle/Oracle.hs >" dir "/ghc.log 2>&1")))

;; The lines of a file.
(define (file-lines path)
  (call-with-input-file path
    (lambda (p)
      (let loop ([acc '()])
        (let ([line (get-line p)])
          (if (eof-object? line) (reverse acc) (loop (cons line acc))))))))

;;; Comparing

(define env (apply environment libraries))

;; The procedure named by occ, or #f.
(define (lookup occ)
  (let ([v (guard (e [else #f]) (eval (occ->symbol occ) env))])
    (and (procedure? v) v)))

;; Our result tokens for args, in the kinds of want.
(define (our-tokens proc args want)
  (guard (e [else (list (string-append "raised: " (raised->text e)))])
    (let ([vs (call-with-values (lambda () (apply proc args)) list)])
      (if (= (length vs) (length want))
          (map value->token vs want)
          (list (format "~a values: ~s" (length vs) vs))))))

;; #f when proc on args (tokens) gives want, else (args want ours).
(define (mismatch proc args want)
  (let ([ours (our-tokens proc (map token->value args) want)])
    (if (equal? ours want) #f (list args want ours))))

;; The mismatch of one line of Oracle.hs.
(define (line-mismatch line)
  (let ([fields (split-tabs line)])
    (let-values ([(args want) (split-at-= (cdr fields))])
      (mismatch (lookup (car fields)) args want))))

;; One primop's lines: the count and the mismatches (newest first).
(define-record-type tally
  (fields (mutable count) (mutable bad))
  (sealed #t))

;; The fields before "=" and after it.
(define (split-at-= fields)
  (let loop ([fs fields] [before '()])
    (cond
      [(null? fs) (values (reverse before) '())]
      [(string=? (car fs) "=") (values (reverse before) (cdr fs))]
      [else (loop (cdr fs) (cons (car fs) before))])))

;; Checks every line of the oracle's output.
(define (compare! lines)
  (let ([tallies (make-hashtable string-hash string=?)]
        [procs (make-hashtable string-hash string=?)]
        [order '()])
    (for-each
     (lambda (line)
       (let ([fields (split-tabs line)])
         (let-values ([(args want) (split-at-= (cdr fields))])
           (let* ([occ (car fields)]
                  [t (or (hashtable-ref tallies occ #f)
                         (let ([t (make-tally 0 '())])
                           (hashtable-set! tallies occ t)
                           (hashtable-set! procs occ (lookup occ))
                           (set! order (cons occ order))
                           t))]
                  [proc (hashtable-ref procs occ #f)])
             (tally-count-set! t (+ (tally-count t) 1))
             (when proc
               (let ([m (mismatch proc args want)])
                 (when m (tally-bad-set! t (cons m (tally-bad t))))))))))
     lines)
    (let ([occs (reverse order)])
      (for-each
       (lambda (occ)
         (let* ([t (hashtable-ref tallies occ #f)]
                [bad (reverse (tally-bad t))])
           (check! (format "oracle: ~a: ~a lines" occ (tally-count t)) (null? bad))
           (for-each
            (lambda (b)
              (printf "  ~a ~s: GHC ~s, ours ~s\n" occ (car b) (cadr b) (caddr b)))
            (if (> (length bad) 20) (list-head bad 20) bad))))
       occs)
      (check-equal! "oracle: every occ is an export" '()
                    (filter (lambda (occ) (not (hashtable-ref procs occ #f))) occs))
      (let ([seen (map occ->symbol occs)])
        (check-equal! "oracle: every export is in the output" '()
                      (filter (lambda (s) (not (memq s seen)))
                              (apply append
                                     (map (lambda (lib)
                                            (environment-symbols (environment lib)))
                                          libraries)))))
      (length occs))))

;;; Main

;; The comparison can fail.
(check! "oracle: a right line passes" (not (line-mismatch "+#\t1\t2\t=\t3")))
(check! "oracle: a wrong result is caught"
        (pair? (line-mismatch "+#\t1\t2\t=\t4")))
(check! "oracle: a wrong count of values is caught"
        (pair? (line-mismatch "quotRemInt#\t7\t2\t=\t3")))
(check! "oracle: a raise is caught" (pair? (line-mismatch "quotInt#\t7\t0\t=\t0")))
(check! "oracle: a bad token raises"
        (guard (e [else #t]) (line-mismatch "+#\t1\td:0\t=\t1") #f))

(define version (ghc-version))

(cond
  [(not version)
   (printf "rt-primops-oracle: skipped (no GHC: ~a)\n" (ghc-bin))]
  [(not (string=? version wanted-version))
   (printf "rt-primops-oracle: skipped (GHC ~a, not ~a: ~a)\n"
           version wanted-version (ghc-bin))]
  [else
   (printf "rt-primops-oracle: ghc ~a\n" version)
   (let* ([t0 (real-time)]
          [built (build-oracle!)])
     (check-equal! "oracle: GHC builds Oracle.hs" 0 built)
     (cond
       [(not (= built 0))
        (display (slurp-or-empty (string-append dir "/ghc.log")))]
       [else
        (let ([ran (system (string-append dir "/oracle >" dir "/oracle.txt"))])
          (check-equal! "oracle: runs" 0 ran)
          (when (= ran 0)
            (let* ([t1 (real-time)]
                   [lines (file-lines (string-append dir "/oracle.txt"))]
                   [n (compare! lines)])
              (check! "oracle: 300 lines or more" (>= (length lines) 300))
              (printf "rt-primops-oracle: ~a lines, ~a primops, GHC ~a ms, ~a"
                      (length lines) n (- t1 t0)
                      (format "compare ~a ms\n" (- (real-time) t1))))))]))])
