;;; Writes the exit hook object for profile.sh (S07.T04b). Usage:
;;;   scheme --script hook.ss OUT
;;; OUT gets one plain fasl object. profile.sh puts it in an exe after
;;; the #! line, before the runtime. It wraps exit-handler. At exit it
;;; writes the profile counters to $S2_PROFILE_OUT, then calls the old
;;; handler. One line per entry: "count<TAB>path<TAB>bfp<TAB>efp", in
;;; Chez's order (profile.sh sorts them). No S2_PROFILE_OUT: no dump.
;;; If the dump can't be written: a message on stderr, exit 3.
;;; The runtime ends through Chez's exit (hs-main,
;;; shutdownHaskellAndExit in (vhc runtime rts)), after +RTS -s. Not
;;; shutdownHaskellAndSignal: it kills the process itself, so a
;;; program that dies by a signal leaves no dump.
(import (chezscheme))

;; The hook form. Only (chezscheme), so it loads before the runtime.
;; profile-dump-list with warn? #f: a source it can't find gives no
;; warning. The counts for one place may come in several entries:
;; prof-rows.ss sums them.
(define hook-form
  '(let ([old (exit-handler)])
     (exit-handler
      (lambda args
        (let ([path (getenv "S2_PROFILE_OUT")])
          (when (and path (> (string-length path) 0))
            (guard (c [#t (let ([e (current-error-port)])
                            (display "s2 profile hook: cannot write the dump: " e)
                            (display (if (message-condition? c)
                                         (condition-message c)
                                         "?")
                                     e)
                            (newline e)
                            (flush-output-port e)
                            (old 3))])
              (call-with-output-file path
                (lambda (p)
                  (for-each
                   (lambda (entry)
                     (put-string p (number->string (list-ref entry 0)))
                     (put-string p "\t")
                     (put-string p (list-ref entry 1))
                     (put-string p "\t")
                     (put-string p (number->string (list-ref entry 2)))
                     (put-string p "\t")
                     (put-string p (number->string (list-ref entry 3)))
                     (put-string p "\n"))
                   (profile-dump-list #f)))
                'replace))))
        (apply old args)))))

(define (die msg)
  (display (string-append "hook.ss: " msg "\n") (current-error-port))
  (exit 2))

(let ([args (command-line-arguments)])
  (unless (= (length args) 1) (die "usage: scheme --script hook.ss OUT"))
  (parameterize ([optimize-level 2]
                 [compile-profile #f]
                 [generate-inspector-information #f]
                 [generate-procedure-source-information #f]
                 [fasl-compressed #f])
    (call-with-port (open-file-output-port (car args) (file-options no-fail))
      (lambda (port) (compile-to-port (list hook-form) port)))))
