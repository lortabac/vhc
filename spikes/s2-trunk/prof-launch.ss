;;; Runs a --script with Chez's source profiler on. Usage:
;;;   scheme --script prof-launch.ss FILE ARG...
;;; trunk-root.sh --profile writes F/scheme, a wrapper that runs
;;; "scheme --script FILE ARG..." through this.
;;; Why: Chez counts an inlined copy of a profiled runtime procedure
;;; only when the code it is inlined into is compiled with
;;; compile-profile 'source too. The generated code has no source
;;; annotations, so it gets no counters of its own: only the runtime's
;;; inlined copies count. So vhc-backend (trunk objects, programs) and
;;; vhc-link (the trailer) run under this. FILE sees (command-line) as
;;; (FILE ARG...), as with --script FILE.
;;; It also defines s2-gen-forms (below) for T08's --gen.
(import (chezscheme))

;; s2-gen-forms: F's write-object! calls it on the forms of each
;; object and the object's path X.so.tmp. trunk-root.sh --profile
;; edits that call in.
;; - S2_GEN_PROFILE=1: writes the forms as text to X.gen.ss, reads
;;   them back with annotations and returns those. Then each
;;   expression of the generated code gets a counter, named by
;;   X.gen.ss (absolute). The forms read back must be equal? to the
;;   ones written, else an error (vhc-backend then exits 2).
;; - Else: the forms as they are.
(define (s2-gen-forms forms path)
  (if (equal? (getenv "S2_GEN_PROFILE") "1")
      (let* ([full (if (path-absolute? path)
                       path
                       (string-append (current-directory) "/" path))]
             [gen (string-append (path-root (path-root full)) ".gen.ss")]
             [tx (make-transcoder (utf-8-codec))])
        (unless (string=? (path-extension full) "tmp")
          (error 's2-gen-forms "not a .tmp path" path))
        (call-with-port (open-file-output-port gen (file-options no-fail)
                                               (buffer-mode block) tx)
          (lambda (p)
            (parameterize ([print-gensym #t] [print-graph #f]
                           [print-level #f] [print-length #f])
              (for-each (lambda (f) (pretty-print f p)) forms))))
        (let* ([bp (open-file-input-port gen)]
               [sfd (make-source-file-descriptor gen bp #t)]
               [tp (transcoded-port bp tx)]
               [back (let loop ([pos 0] [acc '()])
                       (let-values ([(x pos) (get-datum/annotations tp sfd pos)])
                         (if (eof-object? x)
                             (reverse acc)
                             (loop pos (cons x acc)))))])
          (close-port tp)
          (unless (equal? forms
                          (map (lambda (a) (if (annotation? a) (annotation-stripped a) a))
                               back))
            (error 's2-gen-forms "the text does not read back as the forms" gen))
          back))
      forms))

(let ([args (command-line-arguments)])
  (when (null? args)
    (display "prof-launch.ss: usage: scheme --script prof-launch.ss FILE ARG...\n"
             (current-error-port))
    (exit 2))
  (compile-profile 'source)
  (command-line args)
  (command-line-arguments (cdr args))
  (load (car args)))
