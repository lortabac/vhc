;;; vcore-build SRC OUT: builds a .vcore fixture (OUT) from a Scheme
;;; source (SRC). Run it with make gen-vcore-fixtures. In ci only
;;; through tests/unit/vcore-build.ss.
;;;
;;; SRC is a Scheme body: helper defines, then an expression whose
;;; value is the list of the file's lines as datums, the format line
;;; (vhc-core 2) first. It can start with (import SPEC ...); else it
;;; sees (chezscheme). Comments are the point: the .vcore can't have
;;; any. Sources are trusted repo files: they run with all of Chez, and
;;; a cyclic datum loops (the make timeout stops it).
;;;
;;; Each datum is written on one line with the atom writers of (vhc
;;; core text): symbols, strings, exact numbers, #t/#f, bytevectors
;;; and proper lists. Then the text must read back with the Core
;;; reader, print back byte for byte (canonical, D163) and lint clean.
;;; OUT is written before the checks, so their diags point into it.
;;;
;;; Exit status: 0 ok, 1 an error in SRC, a datum with no Core
;;; spelling (then OUT is not written), or a read, print or lint diag;
;;; 2 bad usage, SRC missing, or OUT not writable. Messages start with
;;; "vcore-build: ".
(import (chezscheme)
        (vhc core read)
        (vhc core lint)
        (only (vhc core main) not-canonical)
        (only (vhc core text) put-int! put-number! put-string-atom! put-bool!
              put-bytes! diag->line))

(define (say msg)
  (display (string-append "vcore-build: " msg "\n") (current-error-port)))

(define (die status msg)
  (say msg)
  (exit status))

;; c as text.
(define (condition-text c)
  (call-with-string-output-port
   (lambda (p) (if (condition? c) (display-condition c p) (write c p)))))

;;; The source

;; The forms read from the port p.
(define (read-forms p)
  (let loop ([acc '()])
    (let ([x (read p)])
      (if (eof-object? x)
          (reverse acc)
          (loop (cons x acc))))))

(define (import-form? x)
  (and (pair? x) (eq? (car x) 'import)))

;; The value of the body forms, in the environment of the leading
;; import form, or of (chezscheme).
(define (eval-source forms)
  (let-values ([(specs body) (if (and (pair? forms) (import-form? (car forms)))
                                 (values (cdar forms) (cdr forms))
                                 (values '((chezscheme)) forms))])
    (when (null? body) (error 'eval-source "no expression"))
    (eval `(let () ,@body) (apply environment specs))))

;;; Writing

;; Can s be a Core symbol: [a-z0-9-]+?
(define (core-symbol-text? s)
  (and (> (string-length s) 0)
       (for-all (lambda (c) (or (char<=? #\a c #\z) (char<=? #\0 c #\9) (char=? c #\-)))
                (string->list s))))

;; Writes x on out. Gives #f when done, else the first part of x with
;; no Core spelling.
(define (put-datum! out x)
  (cond
    [(null? x) (put-string out "()") #f]
    [(pair? x)
     (put-char out #\()
     (let loop ([xs x] [first? #t])
       (cond
         [(null? xs) (put-char out #\)) #f]
         [(not (pair? xs)) (list 'improper-tail xs)]
         [else
          (unless first? (put-char out #\space))
          (or (put-datum! out (car xs))
              (loop (cdr xs) #f))]))]
    [(symbol? x)
     (let ([s (symbol->string x)])
       (cond
         [(core-symbol-text? s) (put-string out s) #f]
         [else (list 'symbol x)]))]
    [(string? x) (put-string-atom! out x) #f]
    [(boolean? x) (put-bool! out x) #f]
    [(and (number? x) (exact? x) (rational? x)) (put-number! out x) #f]
    [(bytevector? x) (put-bytes! out x) #f]
    [else (list 'datum x)]))

;; The text of the entries: one line each, LF after each. Dies on a
;; datum with no Core spelling.
(define (entries-text src entries)
  (unless (list? entries)
    (die 1 (format "~a: the value is not a list" src)))
  (call-with-string-output-port
   (lambda (out)
     (let loop ([xs entries] [n 1])
       (unless (null? xs)
         (let ([bad (put-datum! out (car xs))])
           (when bad
             (die 1 (format "~a: entry ~a: no Core spelling: ~s" src n bad))))
         (put-char out #\newline)
         (loop (cdr xs) (+ n 1)))))))

(define (write-text! path text)
  (call-with-port
   (open-file-output-port path (file-options no-fail) (buffer-mode block)
                          (make-transcoder (utf-8-codec) (eol-style lf)))
   (lambda (p) (put-string p text))))

;;; Checks

;; The diags of text, the contents of out: read, print back, lint.
(define (text-diags out text)
  (let-values ([(v diags) (read-core-text out text)])
    (cond
      [(pair? diags) diags]
      [(not v) (error 'text-diags "no file and no diags" out)]
      [(not-canonical out text v) => list]
      [(vcore-externals? v) (lint-vcore out v)]
      [else
       (die 1 (format "~a: no externals section: lint needs one" out))])))

;;; Main

(define (main args)
  (unless (= (length args) 2)
    (die 2 "usage: vcore-build SRC OUT"))
  (let ([src (car args)] [out (cadr args)])
    (unless (file-exists? src)
      (die 2 (format "~a: no such file" src)))
    ;; Only opening SRC is an i/o problem (2). A read error (Chez
    ;; raises it as an i/o error) or any error of the source's own code
    ;; is an error in SRC (1).
    (let* ([port (guard (c [(i/o-error? c) (die 2 (format "~a: can't read" src))])
                   (open-input-file src))]
           [entries (guard (c [else (die 1 (format "~a: error: ~a" src
                                                   (condition-text c)))])
                      (eval-source (read-forms port)))]
           [text (entries-text src entries)])
      (guard (c [(i/o-error? c) (die 2 (format "~a: can't write" out))])
        (write-text! out text))
      (let ([diags (text-diags out text)])
        (for-each (lambda (d) (display (string-append (diag->line d) "\n")
                                       (current-error-port)))
                  diags)
        (exit (if (null? diags) 0 1))))))

;; An internal error (a bug here) exits 1 too, with a vcore-build: line.
(guard (c [else (say (string-append "internal error: " (condition-text c)))
                (exit 1)])
  (main (cdr (command-line))))
