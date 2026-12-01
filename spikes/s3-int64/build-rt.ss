;;; Runs tools/build.ss with a raised cp0-score-limit, for spike S3's
;;; runtime roots (rt-variant.sh). Usage, as build.ss:
;;;   S3_SCORE=N S3_BUILD_SS=.../tools/build.ss \
;;;     scheme ... --program build-rt.ss FILE...
;;; build.ss reads (command-line), which load-program leaves as is, so
;;; it sees the same FILEs. Chez's default score limit is 20.
(import (chezscheme))

(define (die msg)
  (display (string-append "build-rt.ss: " msg "\n") (current-error-port))
  (exit 2))

(let ([score (string->number (or (getenv "S3_SCORE") ""))]
      [build (getenv "S3_BUILD_SS")])
  (unless (and score (fixnum? score) (> score 0)) (die "bad S3_SCORE"))
  (unless (and build (file-exists? build)) (die "bad S3_BUILD_SS"))
  (cp0-score-limit score)
  (load-program build))
