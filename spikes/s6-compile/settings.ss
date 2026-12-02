;;; Sets run-cp0 and collect-trip-bytes for the whole process, then runs
;;; the rest of the command line as a script (spike S6, S06.T03):
;;;   scheme --script settings.ss SCRIPT ARG...
;;; Env:
;;;   S6_CP0   off, once or default (default if unset)
;;;   S6_TRIP  collect-trip-bytes in MB, or default (default if unset)
;;; run.sh's wrapper (lib.sh s6_wrapper) puts this file in front of
;;; every --script, so bin/vhc-backend runs with these settings and no
;;; product change. write-object! sets optimize-level only, so run-cp0
;;; and the trip set here still hold in its compile.
;;; Exit 2 on a bad setting; else the script's own exit.

(define (die msg)
  (display (string-append "settings.ss: " msg "\n") (current-error-port))
  (exit 2))

;; As compile.ss's cp0-setting (spikes/m2-bench). Chez's default runs
;; cp0 (and cptypes) twice. off also skips cptypes.
(define (cp0-setting s)
  (cond
    [(string=? s "off") (lambda (cp0 x) x)]
    [(string=? s "once") (lambda (cp0 x) (cp0 x))]
    [(string=? s "default") (run-cp0)]
    [else (die (string-append "bad S6_CP0: " s))]))

;; The trip in bytes, or #f for Chez's default.
(define (trip-setting s)
  (if (string=? s "default")
      #f
      (let ([mb (string->number s)])
        (if (and mb (fixnum? mb) (> mb 0))
            (* mb 1024 1024)
            (die (string-append "bad S6_TRIP: " s))))))

(run-cp0 (cp0-setting (or (getenv "S6_CP0") "default")))

(let ([bytes (trip-setting (or (getenv "S6_TRIP") "default"))])
  (when bytes (collect-trip-bytes bytes)))

;; scheme-script loads the file as --script does: it sets command-line
;; and command-line-arguments, and skips a #! line.
(let ([args (command-line-arguments)])
  (when (null? args)
    (die "usage: scheme --script settings.ss SCRIPT ARG..."))
  (apply (scheme-script) args))
