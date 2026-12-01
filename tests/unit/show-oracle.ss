;;; (vhc backend show-lit) against GHC. Builds and runs
;;; tests/run/oracle/Show.hs with GHC, then makes the same text with
;;; show-lit for each line and compares. Everything it writes is under
;;; build/show-oracle. Without GHC, or with a GHC other than 9.14.1,
;;; it prints a line and checks only its self-tests, as
;;; rt-primops-oracle.ss does.
(import (chezscheme) (tests harness)
        (only (tests unit-util) ghc-bin slurp-or-empty split-tabs)
        (vhc backend show-lit))

(define dir "build/show-oracle")

;; The occs of P's fields in Show.hs, in order.
(define p-occs
  '("Int#" "Int8#" "Int16#" "Int32#" "Int64#" "Word#" "Word8#" "Word16#" "Word32#"
    "Word64#" "Char#" "Float#" "Double#"))

;;; Tokens

;; The flonum with the raw bits of hex: 16 digits for a double, 8
;; for a binary32.
(define (hex->flonum hex)
  (let ([n (string->number hex 16)] [b (make-bytevector 8)])
    (cond
      [(= (string-length hex) 16)
       (bytevector-u64-set! b 0 n (endianness little))
       (bytevector-ieee-double-ref b 0 (endianness little))]
      [(= (string-length hex) 8)
       (bytevector-u32-set! b 0 n (endianness little))
       (bytevector-ieee-single-ref b 0 (endianness little))]
      [else (error 'hex->flonum "not 8 or 16 digits" hex)])))

;; Does tok start with prefix?
(define (prefixed? tok prefix)
  (and (>= (string-length tok) (string-length prefix))
       (string=? (substring tok 0 (string-length prefix)) prefix)))

;; A P token as a value: d:HEX16 or f:HEX8 a flonum, else decimal.
(define (token->value tok)
  (cond
    [(or (prefixed? tok "d:") (prefixed? tok "f:"))
     (hex->flonum (substring tok 2 (string-length tok)))]
    [else
     (let ([n (string->number tok 10)])
       (if (and n (exact? n) (integer? n)) n (error 'token->value "bad token" tok)))]))

;; The decimal numbers of "1,2,3". "" is none.
(define (split-codes text)
  (if (string=? text "")
      '()
      (let loop ([cs (string->list text)] [cur '()] [acc '()])
        (cond
          [(null? cs) (reverse (cons (string->number (list->string (reverse cur))) acc))]
          [(char=? (car cs) #\,)
           (loop (cdr cs) '() (cons (string->number (list->string (reverse cur))) acc))]
          [else (loop (cdr cs) (cons (car cs) cur) acc)]))))

;; The text of an unlifted-lit result.
(define (lit-text occ v)
  (or (unlifted-lit occ v) (format "no unlifted-lit for ~a" occ)))

;;; Our text

;; Our results for a line's kind and args, as GHC's are laid out.
(define (ours kind args)
  (cond
    [(string=? kind "d")
     (let ([x (hex->flonum (car args))])
       (list (show-double x 0) (show-double x 7) (show-double x 11)))]
    [(string=? kind "f")
     (let ([x (hex->flonum (car args))])
       (list (show-float x 0) (show-float x 7) (show-float x 11)))]
    [(string=? kind "i")
     (let ([n (string->number (car args))])
       (list (show-int n 0) (show-int n 6) (show-int n 7)))]
    [(string=? kind "w")
     (let ([n (string->number (car args))])
       (list (show-int n 0) (show-int n 11)))]
    [(string=? kind "c") (list (show-char-lit (string->number (car args))))]
    [(string=? kind "s") (list (show-string-lit (split-codes (car args))))]
    [(string=? kind "p")
     (list (apply string-append "P"
                  (map (lambda (occ tok) (string-append " " (lit-text occ (token->value tok))))
                       p-occs args)))]
    [else (list (format "unknown kind ~a" kind))]))

;; The fields before "=" and after it.
(define (split-at-= fields)
  (let loop ([fs fields] [before '()])
    (cond
      [(null? fs) (values (reverse before) '())]
      [(string=? (car fs) "=") (values (reverse before) (cdr fs))]
      [else (loop (cdr fs) (cons (car fs) before))])))

;; #f when we agree with a line of Show.hs, else (line ours).
(define (line-mismatch line)
  (let ([fields (split-tabs line)])
    (let-values ([(args want) (split-at-= (cdr fields))])
      (let ([got (guard (e [else (list (format "raised: ~a"
                                               (if (condition? e)
                                                   (condition-message e)
                                                   e)))])
                   (ours (car fields) args))])
        (if (equal? got want) #f (list line got))))))

;;; Running GHC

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

;; The pinned GHC. The format can change between versions.
(define wanted-version "9.14.1")

;; Builds the oracle. GHC skips the build when it is up to date.
(define (build-oracle!)
  (system (string-append (ghc-bin) " -package-env - -O0 -v0 -Wall"
                         " -tmpdir " dir "/tmp -outputdir " dir "/obj -o " dir "/show"
                         " tests/run/oracle/Show.hs >" dir "/ghc.log 2>&1")))

;; The lines of a file.
(define (file-lines path)
  (call-with-input-file path
    (lambda (p)
      (let loop ([acc '()])
        (let ([line (get-line p)])
          (if (eof-object? line) (reverse acc) (loop (cons line acc))))))))

;; Checks every line, one check per kind. Gives the kinds.
(define (compare! lines)
  (let ([kinds '()] [counts (make-hashtable string-hash string=?)]
        [bad (make-hashtable string-hash string=?)])
    (for-each
     (lambda (line)
       (let ([kind (car (split-tabs line))])
         (unless (hashtable-contains? counts kind)
           (set! kinds (cons kind kinds)))
         (hashtable-update! counts kind (lambda (n) (+ n 1)) 0)
         (let ([m (line-mismatch line)])
           (when m (hashtable-update! bad kind (lambda (ms) (cons m ms)) '())))))
     lines)
    (for-each
     (lambda (kind)
       (let ([ms (reverse (hashtable-ref bad kind '()))])
         (check! (format "show oracle: ~a: ~a lines" kind (hashtable-ref counts kind 0))
                 (null? ms))
         (for-each (lambda (m) (printf "  GHC ~s, ours ~s\n" (car m) (cadr m)))
                   (if (> (length ms) 20) (list-head ms 20) ms))))
     (reverse kinds))
    (reverse kinds)))

;; lines without repeats.
(define (remove-duplicates lines)
  (let ([seen (make-hashtable string-hash string=?)])
    (filter (lambda (l)
              (and (not (hashtable-contains? seen l))
                   (begin (hashtable-set! seen l #t) #t)))
            lines)))

;;; Main

;; The comparison can fail.
(check! "show oracle: a right line passes"
        (not (line-mismatch "d\tbff8000000000000\t=\t-1.5\t(-1.5)\t(-1.5)")))
(check! "show oracle: a wrong line is caught"
        (pair? (line-mismatch "d\tbff8000000000000\t=\t-1.5\t-1.5\t(-1.5)")))
(check! "show oracle: a right string line passes"
        (not (line-mismatch "s\t14,72\t=\t\"\\SO\\&H\"")))
(check! "show oracle: the empty string"
        (not (line-mismatch "s\t\t=\t\"\"")))
(check! "show oracle: a right P line passes"
        (not (line-mismatch
              (string-append
               "p\t-1\t-3\t-4\t-5\t-6\t2\t7\t8\t9\t10\t120\tf:bfc00000\td:c004000000000000\t=\t"
               "P -1# -3#Int8 -4#Int16 -5#Int32 -6#Int64 2## 7#Word8 8#Word16 9#Word32"
               " 10#Word64 'x'# -1.5# -2.5##"))))
(check! "show oracle: a bad token is caught"
        (pair? (line-mismatch
                (string-append
                 "p\t-1\t-3\t-4\t-5\t-6\t2\t7\t8\t9\t10\tx\tf:bfc00000\td:c004000000000000\t=\t"
                 "P -1# -3#Int8 -4#Int16 -5#Int32 -6#Int64 2## 7#Word8 8#Word16 9#Word32"
                 " 10#Word64 'x'# -1.5# -2.5##"))))

(define version (ghc-version))

(cond
  [(not version)
   (printf "show-oracle: skipped (no GHC: ~a)\n" (ghc-bin))]
  [(not (string=? version wanted-version))
   (printf "show-oracle: skipped (GHC ~a, not ~a: ~a)\n" version wanted-version (ghc-bin))]
  [else
   (printf "show-oracle: ghc ~a\n" version)
   (let ([built (build-oracle!)])
     (check-equal! "show oracle: GHC builds Show.hs" 0 built)
     (cond
       [(not (= built 0))
        (display (slurp-or-empty (string-append dir "/ghc.log")))]
       [else
        (let ([ran (system (string-append dir "/show >" dir "/show.txt"))])
          (check-equal! "show oracle: runs" 0 ran)
          (when (= ran 0)
            (let* ([lines (file-lines (string-append dir "/show.txt"))]
                   [kinds (compare! lines)])
              (check-equal! "show oracle: every kind is there" '("d" "f" "i" "w" "c" "s" "p")
                            kinds)
              (check! "show oracle: 900 lines or more" (>= (length lines) 900))
              (check-equal! "show oracle: no line twice" (length lines)
                            (length (remove-duplicates lines)))
              (printf "show-oracle: ~a lines\n" (length lines)))))]))])
