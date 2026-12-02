;;; extid-sweep CORE-DIR: checks every vanilla and classop extid of the
;;; boot store. Each one must name a top-level binder of its defining
;;; module's .vcore in CORE-DIR. A spec copy name does not count: the
;;; backend can't resolve it yet. A reference to a binder that
;;; the exporter never wrote (a leaked optimizer name) would fail later,
;;; in the importer's backend compile. Run it with make extid-sweep.
;;;
;;; The unit directories are CORE-DIR/<unit>/<Module>.vcore. Two kinds
;;; of reference are not checked: GHC.Internal.Prim (virtual, it has no
;;; file) and GHC.Internal.Magic.nospec (a wired-in id with no binder).
;;;
;;; stdout: one line per bad reference, "importer: unit module binder",
;;; then a summary line. A reference whose module has no .vcore is bad
;;; (a module that has only a .error file too).
;;; Exit status: 0 no bad reference, 1 a bad reference, 2 a tool problem
;;; (usage, no CORE-DIR, a file that can't be read, an internal error).
(import (chezscheme)
        (prefix (ychr ground-types core) core:)
        (only (vhc backend rep) nospec-name?)
        (only (vhc core boot-check) unit-dirs files-with-ext)
        (only (vhc cli) tool-say! condition->string))

(define (say! msg)
  (tool-say! "extid-sweep" msg))

;; The datums of a file.
(define (read-datums path)
  (call-with-input-file path
    (lambda (p)
      (let loop ([acc '()])
        (let ([d (read p)])
          (if (eof-object? d)
              (reverse acc)
              (loop (cons d acc))))))))

;; A name is (e UNIT MODULE OCC), as in the file. The names a file
;; binds at top level.
(define (top-names datums)
  (fold-left
   (lambda (acc d)
     (case (car d)
       [(nonrec) (cons (cadr (cadr d)) acc)]
       [(rec) (append (map (lambda (def) (cadr (cadr def))) (cdr d)) acc)]
       [else acc]))
   '()
   datums))

;; The names that vanilla and classop extids of datums refer to. Each
;; is once in a file, in the file's order.
(define (checked-refs datums)
  (map cadr
       (filter (lambda (d)
                 (and (eq? (car d) 'extid)
                      (memq (list-ref d (- (length d) 1)) '(vanilla classop))
                      #t))
               datums)))

;; An importer: its label and the names it refers to.
(define-record-type importer
  (fields label refs)
  (sealed #t))

;; Reads the store. Returns the binders (a set of names, as a
;; hashtable) and the importers.
(define (read-store core)
  (let ([binders (make-hashtable equal-hash equal?)]
        [importers '()])
    (for-each
     (lambda (unit)
       (for-each
        (lambda (m)
          (let ([datums (read-datums (string-append core "/" unit "/" m ".vcore"))])
            (for-each (lambda (n) (hashtable-set! binders n #t)) (top-names datums))
            (set! importers
                  (cons (make-importer (string-append unit "/" m) (checked-refs datums))
                        importers))))
        (files-with-ext (string-append core "/" unit) "vcore")))
     (unit-dirs core))
    (values binders (reverse importers))))

;; Is the reference checked? GHC.Internal.Prim has no file, nospec has
;; no binder.
(define (checked? n)
  (not (or (string=? (caddr n) "GHC.Internal.Prim")
           (nospec-name? (core:make-e (cadr n) (caddr n) (cadddr n))))))

;; Prints the bad references and the summary. Returns the exit status.
(define (run core)
  (unless (file-directory? core)
    (error 'extid-sweep "no such directory" core))
  (let-values ([(binders importers) (read-store core)])
    (let loop ([is importers] [refs 0] [bad 0] [bad-modules 0])
      (cond
        [(null? is)
         (display (string-append "extid-sweep: " (number->string bad) " bad references in "
                                 (number->string bad-modules) " modules ("
                                 (number->string refs) " references checked in "
                                 (number->string (length importers)) " modules)\n"))
         (if (> bad 0) 1 0)]
        [else
         (let* ([checked (filter checked? (importer-refs (car is)))]
                [missing (filter (lambda (n) (not (hashtable-contains? binders n))) checked)])
           (for-each
            (lambda (n)
              (display (string-append (importer-label (car is)) ": " (cadr n) " "
                                      (caddr n) " " (cadddr n) "\n")))
            missing)
           (loop (cdr is) (+ refs (length checked)) (+ bad (length missing))
                 (+ bad-modules (if (null? missing) 0 1))))]))))

(define status
  (guard (c [else
             (flush-output-port (current-output-port))
             (say! (if (condition? c) (condition->string c) "internal error"))
             2])
    (let ([args (command-line-arguments)])
      (cond
        [(= (length args) 1) (run (car args))]
        [else (say! "usage: extid-sweep CORE-DIR") 2]))))

(flush-output-port (current-output-port))
(exit status)
