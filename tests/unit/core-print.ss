;;; Tests for (vhc core print) and the atom writers of (vhc core text):
;;; the round trip on every pass fixture, string escapes, numbers,
;;; bytes, lists and tails, opts, the format line, faithful printing of
;;; values that are not canonical, the errors, and the grep for write,
;;; display and symbol->string (spec §6.1, D160).
(import (chezscheme) (tests harness) (vhc std)
        (vhc core print)
        (vhc core read)
        (only (vhc core text) diag->line put-int! put-number! put-string-atom! put-bool!)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types core_file) cf:))

;;; Helpers

(define (cat . xs) (apply string-append xs))

(define (ends-with? str suffix)
  (let ([n (string-length str)] [m (string-length suffix)])
    (and (>= n m) (string=? (substring str (- n m) n) suffix))))

(define pass-dir "tests/core/sexp/pass")

(define pass-files
  (map (lambda (f) (cat pass-dir "/" f))
       (list-sort string<? (filter (lambda (f) (ends-with? f ".vcore"))
                                   (directory-list pass-dir)))))

;; The value of read-x on text, or 'failed.
(define (value read-x text)
  (let-values ([(v ds) (read-fragment read-x text)])
    (or v 'failed)))

;; The diag lines of read-x on text, or (ok) when it reads.
(define (diags read-x text)
  (let-values ([(v ds) (read-fragment read-x text)])
    (if v '(ok) (map diag->line ds))))

;; read-x then print-x on text: text again when it reads.
(define (again read-x print-x text)
  (let ([v (value read-x text)])
    (if (eq? v 'failed) 'failed (print-fragment print-x v))))

;; "line L col C" of the first place where a and b differ, or same.
(define (first-diff a b)
  (let ([n (min (string-length a) (string-length b))])
    (let loop ([i 0] [line 1] [col 1])
      (cond
        [(= i n) (if (= (string-length a) (string-length b))
                     'same
                     (format "line ~a col ~a: one text ends" line col))]
        [(char=? (string-ref a i) (string-ref b i))
         (if (char=? (string-ref a i) #\newline)
             (loop (+ i 1) (+ line 1) 1)
             (loop (+ i 1) line (+ col 1)))]
        [else (format "line ~a col ~a" line col)]))))

;;; Round trip

(check! "pass fixtures: at least 9" (>= (length pass-files) 9))

(for-each
 (lambda (path)
   (let ([text (read-file->string path)])
     (let-values ([(v ds) (read-core-text path text)])
       (check-equal! (cat path ": reads") '() (map diag->line ds))
       (when v
         (let ([printed (vcore->string v)])
           (check-equal! (cat path ": print(read(F)) = F") 'same
                         (first-diff text printed))
           (check! (cat path ": byte for byte") (string=? text printed))
           (check-equal! (cat path ": print-vcore = vcore->string") printed
                         (call-with-string-output-port
                          (lambda (out) (print-vcore out v))))
           (let ([lines '()])
             (for-each-vcore-line (lambda (l) (set! lines (cons l lines))) v)
             (check-equal! (cat path ": for-each-vcore-line") printed
                           (apply string-append
                                  (map (lambda (l) (cat l "\n")) (reverse lines))))))))))
 pass-files)

;;; Strings

;; The text of (tstr s), and the string read back from it.
(define (tstr-text s) (print-fragment print-ty (core:make-tstr s)))

(define (tstr-back text)
  (let ([v (value read-ty text)])
    (if (eq? v 'failed) 'failed (core:tstr-value v))))

(define (check-string! name s expected)
  (check-equal! (cat "string " name) expected (tstr-text s))
  (check-equal! (cat "string " name ": reads back") s (tstr-back expected)))

(check-string! "plain" "abc" "(tstr \"abc\")")
(check-string! "empty" "" "(tstr \"\")")
(check-string! "space and tilde" " a~ " "(tstr \" a~ \")")
(check-string! "quote" "a\"b" "(tstr \"a\\\"b\")")
(check-string! "backslash" "a\\b" "(tstr \"a\\\\b\")")
(check-string! "LF" "a\nb" "(tstr \"a\\nb\")")
(check-string! "TAB" "a\tb" "(tstr \"a\\tb\")")
(check-string! "NUL" (string (integer->char 0)) "(tstr \"\\x0;\")")
(check-string! "CR" "\r" "(tstr \"\\xd;\")")
(check-string! "0x1f" (string (integer->char #x1f)) "(tstr \"\\x1f;\")")
(check-string! "DEL" (string (integer->char #x7f)) "(tstr \"\\x7f;\")")
(check-string! "e acute" (string (integer->char #xe9)) "(tstr \"\\xe9;\")")
(check-string! "U+1F600" (string (integer->char #x1f600)) "(tstr \"\\x1f600;\")")
(check-string! "U+10FFFF" (string (integer->char #x10ffff)) "(tstr \"\\x10ffff;\")")
(check-string! "mixed" (string #\a (integer->char #xe9) #\" #\newline #\z)
               "(tstr \"a\\xe9;\\\"\\nz\")")

;;; Numbers

(define (num-text rep n) (print-fragment print-literal (core:make-num rep n)))

(check-equal! "num: -1/3" "(num double -1/3)" (num-text core:double -1/3))
(check-equal! "num: 1/2" "(num float 1/2)" (num-text core:float 1/2))
(check-equal! "num: -3 in a number field" "(num double -3)" (num-text core:double -3))
(check-equal! "num: 0" "(num int 0)" (num-text core:int 0))
(check-equal! "num: -1/3 reads back" -1/3
              (let ([v (value read-literal "(num double -1/3)")])
                (if (eq? v 'failed) 'failed (core:num-value v))))

(define (int-text n) (print-fragment put-int! n))

(for-each
 (lambda (n)
   (check-equal! (format "int: ~a" n) (number->string n) (int-text n))
   (check-equal! (format "int: ~a reads back" n) n
                 (let ([v (value read-literal (format "(bignat ~a)" (int-text n)))])
                   (if (eq? v 'failed) 'failed (core:bignat-value v)))))
 (list 0 9 10 (- (expt 2 63) 1) (expt 2 63) (- (expt 2 64) 1)
       (- (expt 10 18) 1) (expt 10 18) (+ (expt 10 18) 1) (expt 10 308)))

(for-each
 (lambda (n) (check-equal! (format "int: ~a" n) (number->string n) (int-text n)))
 (list -1 -9 -10 (- (expt 2 63)) (- 1 (expt 10 18)) (- (expt 10 18)) (- (expt 10 30))))

;; Hand digits = number->string, on a range and around each power of 10.
(define (int-mismatches ns)
  (filter (lambda (n) (not (string=? (int-text n) (number->string n)))) ns))

(check-equal! "int: -1100..1100 as number->string" '()
              (int-mismatches (map (lambda (k) (- k 1100)) (iota 2201))))
(check-equal! "int: around powers of 10 up to 10^25" '()
              (int-mismatches
               (apply append
                      (map (lambda (k)
                             (let ([p (expt 10 k)])
                               (list (- p 1) p (+ p 1) (- 1 p) (- p) (- -1 p))))
                           (iota 26)))))
(check-equal! "number: rationals as number->string" '()
              (filter (lambda (q) (not (string=? (print-fragment put-number! q)
                                                 (number->string q))))
                      (list 1/2 -1/2 22/7 -22/7 (/ 1 (expt 10 20))
                            (/ (- (expt 10 20)) 3))))

;; literals.vcore holds a 309-digit number, so the round trip above
;; covers the number->string path.
(let ([text (read-file->string (cat pass-dir "/literals.vcore"))])
  (check-equal! "literals.vcore: longest digit run" 309
                (let loop ([i 0] [run 0] [best 0])
                  (cond
                    [(= i (string-length text)) (max run best)]
                    [(char-numeric? (string-ref text i)) (loop (+ i 1) (+ run 1) best)]
                    [else (loop (+ i 1) 0 (max run best))]))))

;;; Bytes

(define (bytes-text bv) (print-fragment print-literal (core:make-string bv)))

(check-equal! "bytes: empty" "(string #vu8())" (bytes-text (bytevector)))
(check-equal! "bytes: 0 and 255" "(string #vu8(0 255))" (bytes-text (bytevector 0 255)))
(check-equal! "bytes: empty reads back" "(string #vu8())"
              (again read-literal print-literal "(string #vu8())"))

;;; Lists and tails

(define int-ty "(tcon (e \"ghc-internal\" \"GHC.Internal.Prim\" \"Int#\"))")

(define (same name read-x print-x text)
  (check-equal! name text (again read-x print-x text)))

(same "list: empty" read-flags print-flags "(flags 0 () ())")
(same "list: two" read-flags print-flags "(flags 2 (\"-fa\" \"-fb\") (\"-fc\"))")
(check-equal! "list: empty, by hand" "(flags 0 () ())"
              (print-fragment print-flags (core:make-flags 0 '() '())))
(check-equal! "tail: tcon with no args, by hand" "(tcon (e \"u\" \"M\" \"T\"))"
              (print-fragment print-ty (core:make-tcon (core:make-e "u" "M" "T") '())))
(same "tail: tcon with 2 args" read-ty print-ty
      (cat "(tcon (e \"u\" \"M\" \"T\") " int-ty " (tv (l \"a\" 0)))"))
(same "tail: tprom" read-ty print-ty "(tprom (e \"u\" \"M\" \"T\") (tnum 1))")
(same "tail: app" read-expr print-expr
      "(app (var (e \"u\" \"M\" \"f\")) (lit (num int 1)) (lit (num int 2)))")
(same "tail: rec with 2 defs" read-bind print-bind
      (cat "(rec (def (id (l \"f\" 0) (tnum 0) lifted #f) (var (l \"g\" 1)))"
           " (def (id (l \"g\" 1) (tnum 0) lifted #f) (var (l \"f\" 0))))"))
(same "tail: tuple" read-rep print-rep "(tuple lifted int (sum word double))")
(same "tail: sum" read-rep print-rep "(sum (tuple int) zero)")

;;; Opts

(same "opt: id INFO #f" read-bndr print-bndr "(id (l \"x\" 0) (tnum 0) lifted #f)")
(same "opt: field LABEL" read-field print-field
      "(field many (tnum 0) lifted (srcbang unpnone strnone) lazy \"lab\")")
(same "opt: field LABEL #f" read-field print-field
      "(field one (tnum 0) lifted (srcbang unpack strstrict) strict #f)")
(check-equal! "opt: LABEL \"\" is not #f"
              "(field many (tnum 0) lifted (srcbang unpnone strnone) lazy \"\")"
              (print-fragment
               print-field
               (core:make-field core:many (core:make-tnum 0) core:lifted
                                (core:make-srcbang core:unpnone core:strnone)
                                core:lazy "")))
(check-equal! "opt: pragma SAT 0" "(pragma inline always 0 funlike)"
              (print-fragment print-pragma
                              (core:make-pragma core:inline core:always 0 core:funlike)))
(check-equal! "opt: pragma SAT #f" "(pragma inline always #f funlike)"
              (print-fragment print-pragma
                              (core:make-pragma core:inline core:always #f core:funlike)))
(same "opt: pragma SAT 0 reads back" read-pragma print-pragma
      "(pragma inline always 0 funlike)")

;;; Class-op marks

(same "dictsel" read-dictsel print-dictsel
      "(dictsel (e \"u\" \"M\" \"$p1C\") (e \"u\" \"M\" \"C\") 3)")

;;; Format line

(check-equal! "format line: print-format" "(vhc-core 2)"
              (again read-format print-format "(vhc-core 2)"))
(check-equal! "format line: as it is" "(vhc-core 7)"
              (print-fragment print-format (core:make-vhc-core 7)))
(let ([v (let-values ([(v ds) (read-core-file (cat pass-dir "/header.vcore"))]) v)])
  (check-equal! "format line: first line" "(vhc-core 2)\n"
                (let ([s (if v (vcore->string v) "")])
                  (substring s 0 (min 13 (string-length s))))))

;;; Faithful printing

;; x prints as text, and the reader rejects text: the printer didn't
;; normalize it.
(define (faithful name read-x print-x x text)
  (check-equal! (cat "faithful: " name) text (print-fragment print-x x))
  (check! (cat "faithful: " name ": not canonical")
          (not (equal? '(ok) (diags read-x text)))))

(define lx (core:make-l "x" 0))

(faithful "(info #f nounf)" read-bndr print-bndr
          (core:make-id lx (core:make-tnum 0) core:lifted (core:make-info #f core:nounf))
          "(id (l \"x\" 0) (tnum 0) lifted (info #f nounf))")
(faithful "app with no args" read-expr print-expr
          (core:make-app (core:make-var lx) '())
          "(app (var (l \"x\" 0)))")
(faithful "empty tuple" read-rep print-rep (core:make-tuple '()) "(tuple)")
(faithful "lam with no binders" read-expr print-expr
          (core:make-lam '() (core:make-var lx))
          "(lam () (var (l \"x\" 0)))")
(faithful "wrong serial" read-bndr print-bndr
          (core:make-id (core:make-l "x" 5) (core:make-tnum 0) core:lifted #f)
          "(id (l \"x\" 5) (tnum 0) lifted #f)")
(faithful "num out of range" read-literal print-literal
          (core:make-num core:int8 300) "(num int8 300)")
(faithful "negative serial" read-bndr print-bndr
          (core:make-id (core:make-l "x" -1) (core:make-tnum 0) core:lifted #f)
          "(id (l \"x\" -1) (tnum 0) lifted #f)")

;;; Errors

;; Prints a num of double with value v, so the error tests and their
;; guard run the same code.
(define (print-double v) (print-fragment print-literal (core:make-num core:double v)))

;; Prints a tnum of n.
(define (print-tnum n) (print-fragment print-ty (core:make-tnum n)))

(check-equal! "errors: guard: a good num prints" "(num double 1/2)" (print-double 1/2))
(check-equal! "errors: guard: a good tnum prints" "(tnum 3)" (print-tnum 3))
(check-error! "errors: inexact num" (lambda () (print-double 0.5)))
(check-error! "errors: inexact integer num" (lambda () (print-double 2.0)))
(check-error! "errors: fraction in an int field" (lambda () (print-tnum 1/2)))
(check-error! "errors: flonum in an int field" (lambda () (print-tnum 3.0)))
(check-error! "errors: put-int! on a flonum"
              (lambda () (print-fragment put-int! 1e30)))
(check-equal! "errors: guard: put-bool! on #t and #f" '("#t" "#f")
              (list (print-fragment put-bool! #t) (print-fragment put-bool! #f)))
(check-error! "errors: put-bool! on 0" (lambda () (print-fragment put-bool! 0)))
(check-error! "errors: put-bool! on a string" (lambda () (print-fragment put-bool! "#t")))

;;; No write, display or symbol->string

;; Whether part occurs in str.
(define (has? str part)
  (let ([n (string-length str)] [m (string-length part)])
    (let loop ([i 0])
      (cond
        [(> (+ i m) n) #f]
        [(string=? (substring str i (+ i m)) part) #t]
        [else (loop (+ i 1))]))))

(let ([print-src (read-file->string "vhc/core/print.sls")]
      [text-src (read-file->string "vhc/core/text.sls")])
  (for-each
   (lambda (part)
     (check! (cat "print.sls has no " part) (not (has? print-src part))))
   '("(write " "(display " "symbol->string" "(format " "put-datum" "write-char"
     " write)" " display)"))
  (for-each
   (lambda (part)
     (check! (cat "text.sls has no " part) (not (has? text-src part))))
   '("(write " "(display " "symbol->string" "put-datum" "write-char" " write)"
     " display)"))
  ;; The search finds what is there, so the checks above can fail.
  (check! "print.sls has put-char" (has? print-src "(put-char "))
  (check! "text.sls has put-char" (has? text-src "(put-char ")))
