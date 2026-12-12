;;; Runs tools/build.ss with Chez's source profiler on, for the
;;; runtime pass of trunk-root.sh --profile. Usage, as build.ss:
;;;   S2_BUILD_SS=.../tools/build.ss [S2_PROFILE=1] \
;;;     scheme ... --program build-prof.ss FILE...
;;; With S2_PROFILE=1, every library compiled in this run gets
;;; counters (compile-profile 'source): each source expression counts
;;; how often it runs. Without it, this is build.ss alone. build.ss
;;; reads (command-line), which load-program leaves as is, so it sees
;;; the same FILEs.
(import (chezscheme))

(define (die msg)
  (display (string-append "build-prof.ss: " msg "\n") (current-error-port))
  (exit 2))

(let ([build (getenv "S2_BUILD_SS")]
      [profile (getenv "S2_PROFILE")])
  (unless (and build (file-exists? build)) (die "bad S2_BUILD_SS"))
  (when (and profile (string=? profile "1"))
    (compile-profile 'source))
  (load-program build))
