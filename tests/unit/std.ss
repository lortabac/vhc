;;; Tests for (vhc std): every export, and EOF for every port wrapper.
(import (chezscheme) (tests harness) (vhc std))

;;; Exports

;; Symbols, sorted by name.
(define (sort-symbols xs)
  (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b)))
             xs))

;; The export list is a contract: the checker declares a type for each
;; name.
(check-equal! "exports"
              (sort-symbols
                '(pair fst snd some none some? hashtable-lookup unsafe-cast
                  datum-symbol datum-number datum-string datum-char datum-pair
                  datum-vector datum-annotation datum-null? datum-true?
                  datum-false? get-char-opt lookahead-char-opt get-line-opt
                  get-u8-opt get-datum/eof eof-datum? get-annotated-datum-opt
                  read-file->string read-file->bytevector
                  call-with-binary-input-file call-with-binary-output-file
                  bytevector->string/strict ensure-directory! library-imports
                  self-executable-path lexical-error-position path->sfd))
              (sort-symbols (environment-symbols (environment '(vhc std)))))

;;; Pairs

(let ([p (pair 1 2)])
  (check-equal! "fst" 1 (fst p))
  (check-equal! "snd" 2 (snd p))
  (check-equal! "pair is cons" '(1 . 2) p))

;;; Optional values

(let ([x (list 1)])
  (check! "some is the identity" (eq? x (some x)))
  (check! "unsafe-cast is the identity" (eq? x (unsafe-cast x))))
(check-equal! "none is #f" #f none)
(check-equal! "some? hit" #t (some? (memq 'b '(a b c))))
(check-equal! "some? miss" #f (some? (memq 'z '(a b c))))
(check-equal! "some? on a non-list" #t (some? 0))

(let ([h (make-eq-hashtable)])
  (hashtable-set! h 'a 1)
  (check-equal! "hashtable-lookup eq hit" 1 (hashtable-lookup h 'a))
  (check-equal! "hashtable-lookup eq miss" #f (hashtable-lookup h 'b)))
;; A stored #f can't be told from a miss. That's why it's not allowed.
(let ([h (make-eq-hashtable)])
  (hashtable-set! h 'a #f)
  (check-equal! "hashtable-lookup stored #f reads as a miss" #f
                (hashtable-lookup h 'a)))
(let ([h (make-hashtable string-hash string=?)])
  (hashtable-set! h "a" 'x)
  (check-equal! "hashtable-lookup string hit" 'x
                (hashtable-lookup h (string #\a)))
  (check-equal! "hashtable-lookup string miss" #f (hashtable-lookup h "b")))

;;; Reading data

(define eof-object-value (eof-object))

(define sfd (source-file-descriptor "t.ss" 0))

(check-equal! "datum-symbol hit" 'a (datum-symbol 'a))
(check-equal! "datum-symbol miss" #f (datum-symbol "a"))
(check-equal! "datum-symbol eof" #f (datum-symbol eof-object-value))

(check-equal! "datum-number hit" 42 (datum-number 42))
(check-equal! "datum-number miss" #f (datum-number 'a))
(check-equal! "datum-number eof" #f (datum-number eof-object-value))

(check-equal! "datum-string hit" "s" (datum-string "s"))
(check-equal! "datum-string miss" #f (datum-string 's))
(check-equal! "datum-string eof" #f (datum-string eof-object-value))

(check-equal! "datum-char hit" #\c (datum-char #\c))
(check-equal! "datum-char miss" #f (datum-char "c"))
(check-equal! "datum-char eof" #f (datum-char eof-object-value))

(let ([p (datum-pair '(a . b))])
  (check-equal! "datum-pair hit fst" 'a (fst p))
  (check-equal! "datum-pair hit snd" 'b (snd p)))
(check-equal! "datum-pair on ()" #f (datum-pair '()))
(check-equal! "datum-pair eof" #f (datum-pair eof-object-value))

(check-equal! "datum-vector hit" '#(1 a) (datum-vector '#(1 a)))
(check-equal! "datum-vector on a list" #f (datum-vector '(1 a)))
(check-equal! "datum-vector on a bytevector" #f (datum-vector #vu8(1)))
(check-equal! "datum-vector eof" #f (datum-vector eof-object-value))

(let* ([src (make-source-object sfd 0 1)]
       [a (make-annotation 'x src 'x)])
  (check! "datum-annotation hit" (eq? a (datum-annotation a))))
(check-equal! "datum-annotation miss" #f (datum-annotation 'x))
(check-equal! "datum-annotation eof" #f (datum-annotation eof-object-value))

(check-equal! "datum-null? hit" #t (datum-null? '()))
(check-equal! "datum-null? miss" #f (datum-null? '(a)))
(check-equal! "datum-true? hit" #t (datum-true? #t))
(check-equal! "datum-true? miss" #f (datum-true? 1))
(check-equal! "datum-false? hit" #t (datum-false? #f))
(check-equal! "datum-false? miss" #f (datum-false? '()))
(check-equal! "datum-null? eof" #f (datum-null? eof-object-value))
(check-equal! "datum-true? eof" #f (datum-true? eof-object-value))
(check-equal! "datum-false? eof" #f (datum-false? eof-object-value))

;;; Ports

(let ([p (open-string-input-port "ab")])
  (check-equal! "get-char-opt 1" #\a (get-char-opt p))
  (check-equal! "get-char-opt 2" #\b (get-char-opt p))
  (check-equal! "get-char-opt eof" #f (get-char-opt p)))

(let ([p (open-string-input-port "a")])
  (check-equal! "lookahead-char-opt" #\a (lookahead-char-opt p))
  (check-equal! "lookahead-char-opt reads nothing" #\a (get-char-opt p))
  (check-equal! "lookahead-char-opt eof" #f (lookahead-char-opt p)))

(let ([p (open-string-input-port "a\nb")])
  (check-equal! "get-line-opt 1" "a" (get-line-opt p))
  (check-equal! "get-line-opt last line" "b" (get-line-opt p))
  (check-equal! "get-line-opt eof" #f (get-line-opt p)))

;; A last newline gives no empty last line.
(let ([p (open-string-input-port "a\n")])
  (check-equal! "get-line-opt with newline" "a" (get-line-opt p))
  (check-equal! "get-line-opt with newline eof" #f (get-line-opt p)))

(let ([p (open-bytevector-input-port #vu8(7))])
  (check-equal! "get-u8-opt" 7 (get-u8-opt p))
  (check-equal! "get-u8-opt eof" #f (get-u8-opt p)))

;; "#f" reads as a datum that is #f, not as the end. That's why
;; get-datum/eof can't give an opt.
(let* ([p (open-string-input-port "x #f")]
       [d1 (get-datum/eof p)]
       [d2 (get-datum/eof p)]
       [d3 (get-datum/eof p)])
  (check-equal! "get-datum/eof" 'x d1)
  (check! "get-datum/eof #f is datum-false?" (datum-false? d2))
  (check-equal! "get-datum/eof #f is not eof" #f (eof-datum? d2))
  (check! "get-datum/eof eof" (eof-datum? d3)))
(check-equal! "eof-datum? on ()" #f (eof-datum? '()))

;; The text #!eof ends the input too.
(let* ([p (open-string-input-port "x #!eof y")]
       [d1 (get-datum/eof p)]
       [d2 (get-datum/eof p)])
  (check-equal! "get-datum/eof before #!eof" 'x d1)
  (check! "get-datum/eof at #!eof" (eof-datum? d2)))

;; Reads every annotated datum of text. Returns a list of pairs: the
;; stripped datum and the next position. The last one is #f and the
;; position at the end.
(define (read-all-annotated text)
  (let ([p (open-string-input-port text)])
    (let loop ([pos 0] [acc '()])
      (let-values ([(a next) (get-annotated-datum-opt p sfd pos)])
        (if a
            (loop next (cons (pair (annotation-stripped a) next) acc))
            (reverse (cons (pair #f next) acc)))))))

(check-equal! "get-annotated-datum-opt"
              '((foo . 3) ((a b) . 9) (#f . 9))
              (read-all-annotated "foo (a b)"))
(check-equal! "get-annotated-datum-opt empty" '((#f . 0))
              (read-all-annotated ""))
(check-error! "get-annotated-datum-opt bad syntax"
              (lambda () (read-all-annotated "(a")))
;; At the end, the position is past the spaces and comments.
(check-equal! "get-annotated-datum-opt trailing comment"
              '((x . 1) (#f . 6))
              (read-all-annotated "x ; c\n"))
(check-equal! "get-annotated-datum-opt #!eof"
              '((x . 1) (#f . 7))
              (read-all-annotated "x #!eof y"))

;; 'x reads as (quote <annotation of x>): the quote is bare. That's why
;; datum-annotation exists.
(let-values ([(a next) (get-annotated-datum-opt
                         (open-string-input-port "'x") sfd 0)])
  (let ([e (annotation-expression a)])
    (check-equal! "'x next" 2 next)
    (check-equal! "'x head is bare" 'quote (car e))
    (check-equal! "'x head is not an annotation" #f (datum-annotation (car e)))
    (check! "'x argument is an annotation"
            (annotation? (datum-annotation (cadr e))))))

;; In an annotated vector, the elements are annotations.
(let-values ([(a next) (get-annotated-datum-opt
                         (open-string-input-port "#(1 a)") sfd 0)])
  (let ([v (datum-vector (annotation-expression a))])
    (check-equal! "annotated vector next" 6 next)
    (check! "datum-vector on an annotated vector" (vector? v))
    (check-equal! "annotated vector elements" '(1 a)
                  (map annotation-stripped (vector->list v)))))

(check-equal! "read-file->string" "λ one\ntwo"
              (read-file->string "tests/unit/data/std-text.txt"))
(check-equal! "read-file->string empty" ""
              (read-file->string "tests/unit/data/empty.txt"))
(check-equal! "read-file->string keeps CRLF" "a\r\nb"
              (read-file->string "tests/unit/data/crlf.txt"))
(check-equal! "read-file->string drops a BOM" "ab"
              (read-file->string "tests/unit/data/bom.txt"))
(check-error! "read-file->string missing"
              (lambda () (read-file->string "tests/unit/data/no-such-file")))
(check-error! "read-file->string bad UTF-8"
              (lambda () (read-file->string "tests/unit/data/bad-utf8.txt")))

(check-equal! "read-file->bytevector" #vu8(#xef #xbb #xbf #x61 #x62)
              (read-file->bytevector "tests/unit/data/bom.txt"))
(check-equal! "read-file->bytevector empty" #vu8()
              (read-file->bytevector "tests/unit/data/empty.txt"))
(check-error! "read-file->bytevector missing"
              (lambda () (read-file->bytevector "tests/unit/data/no-such-file")))

(check-equal! "bytevector->string/strict" "λ one\ntwo"
              (bytevector->string/strict
               (read-file->bytevector "tests/unit/data/std-text.txt") "x"))
(check-equal! "bytevector->string/strict empty" ""
              (bytevector->string/strict #vu8() "x"))
(check-equal! "bytevector->string/strict keeps CRLF" "a\r\nb"
              (bytevector->string/strict #vu8(#x61 #x0d #x0a #x62) "x"))
(check-equal! "bytevector->string/strict drops a BOM" "ab"
              (bytevector->string/strict #vu8(#xef #xbb #xbf #x61 #x62) "x"))
;; The decoding error names the port as asked.
(check-equal! "bytevector->string/strict bad UTF-8" "data/bad-utf8.txt"
              (guard (c [(i/o-decoding-error? c) (port-name (i/o-error-port c))])
                (bytevector->string/strict
                 (read-file->bytevector "tests/unit/data/bad-utf8.txt")
                 "data/bad-utf8.txt")))
(check! "bytevector->string/strict cut UTF-8"
        (guard (c [(i/o-decoding-error? c) #t])
          (bytevector->string/strict #vu8(#x61 #xe2 #x82) "x")
          #f))

;; Binary files: a write and a read back, an existing file replaced,
;; and a raise from f passes through.
(let ([file "build/test-std-binary.bin"])
  (check-equal! "call-with-binary-output-file result" 7
                (call-with-binary-output-file file
                  (lambda (p) (put-bytevector p #vu8(1 2 3)) 7)))
  (call-with-binary-output-file file (lambda (p) (put-bytevector p #vu8(4 5))))
  (check-equal! "call-with-binary-output-file replaces" #vu8(4 5)
                (read-file->bytevector file))
  (check-equal! "call-with-binary-input-file" '(4 5)
                (call-with-binary-input-file file
                  (lambda (p) (bytevector->u8-list (get-bytevector-all p)))))
  (check-equal! "call-with-binary-input-file raises again" "boom"
                (guard (c [(message-condition? c) (condition-message c)])
                  (call-with-binary-input-file file (lambda (p) (error 'f "boom")))))
  (delete-file file))

;;; Files

;; ensure-directory!: makes the missing parents, is fine on an existing
;; dir, raises when a file is in the way.
(let ([dir "build/test-std-dir"])
  (system (string-append "rm -rf " dir))
  (ensure-directory! (string-append dir "/a/b/c"))
  (check! "ensure-directory! makes parents" (file-directory? (string-append dir "/a/b/c")))
  (ensure-directory! (string-append dir "/a/b/c"))
  (check! "ensure-directory! again" (file-directory? (string-append dir "/a/b/c")))
  (ensure-directory! (string-append dir "/a/b/"))
  (check! "ensure-directory! trailing slash" (file-directory? (string-append dir "/a/b")))
  (ensure-directory! (string-append dir "/new/d/"))
  (check! "ensure-directory! new dir with a trailing slash"
          (file-directory? (string-append dir "/new/d")))
  (ensure-directory! "")
  (ensure-directory! ".")
  (call-with-output-file (string-append dir "/f") (lambda (p) (display "x" p)))
  (check-error! "ensure-directory! file in the way"
                (lambda () (ensure-directory! (string-append dir "/f"))))
  (check-error! "ensure-directory! file in the way of a parent"
                (lambda () (ensure-directory! (string-append dir "/f/g"))))
  (system (string-append "rm -rf " dir)))

;;; The running Chez

(check-equal! "library-imports" '((chezscheme))
              (begin (environment '(vhc std)) (library-imports '(vhc std))))
;; Chez gives (rnrs (6)): the version is dropped.
(eval '(library (std-test-rnrs) (export) (import (rnrs))))
(check-equal! "library-imports drops versions" '((rnrs))
              (library-imports '(std-test-rnrs)))
(let ([exe (self-executable-path)])
  (check! "self-executable-path is absolute"
          (and exe (char=? (string-ref exe 0) #\/)))
  (check! "self-executable-path is a file" (and exe (file-regular? exe))))

;;; Source positions

;; The condition raised when reading text in #!r6rs mode.
(define (read-error text)
  (guard (e [else e])
    (get-annotated-datum-opt (open-string-input-port (string-append "#!r6rs" text))
                             sfd 0)
    #f))

;; These catch a change in Chez's $src-condition.
(check-equal! "lexical-error-position at the start" 8
              (lexical-error-position (read-error "  (a")))
(check-equal! "lexical-error-position of #!eof" 7
              (lexical-error-position (read-error " #!eof")))
;; Chez gives the end of the token here.
(check-equal! "lexical-error-position at the end" 12
              (lexical-error-position (read-error "(1 . )")))
(check-equal! "lexical-error-position on another condition" #f
              (lexical-error-position (make-error)))

(let ([s (path->sfd "a/b.sls")])
  (check-equal! "path->sfd path" "a/b.sls" (source-file-descriptor-path s))
  (check-equal! "path->sfd checksum" 0 (source-file-descriptor-checksum s)))
