;;; Like build-prof.ss, but with Chez's cp0-score-limit at 40. Used as
;;; the --build-wrapper of trunk-root.sh for the s40 and nowrap roots.
;;; Chez's default is 20; S3's nowrap body inlines only at 40 (D222).
;;; The 40 lives here, not in an env var, so the root's key covers it
;;; (trunk-root.sh hashes this file). Usage:
;;;   S2_BUILD_SS=.../tools/build.ss [S2_PROFILE=1] \
;;;     scheme ... --program build-score40.ss FILE...
;;; S2_PROFILE=1 also turns the source profiler on, like build-prof.ss.
(import (chezscheme))

(define (die msg)
  (display (string-append "build-score40.ss: " msg "\n") (current-error-port))
  (exit 2))

(let ([build (getenv "S2_BUILD_SS")]
      [profile (getenv "S2_PROFILE")])
  (unless (and build (file-exists? build)) (die "bad S2_BUILD_SS"))
  (when (and profile (string=? profile "1"))
    (compile-profile 'source))
  (cp0-score-limit 40)
  (load-program build))
