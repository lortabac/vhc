;;; H5 spike driver. See run.sh. Prints ns and bytes per unify for
;;; each phase, the median of 3 runs.
(import (chezscheme)
        (prefix (ychr ground-types sx) sx:)
        (only (ychr generated h5)
              h5 h5:run_a/2 h5:setup/3 h5:go/1 h5:go_pairs/2 h5:setup_fan/2))

(define unifies 10000)
(define facts 1000)
;; Phase E: fan-vars variables, each in fan-facts facts.
(define fan-vars 100)
(define fan-facts 100)
(define a-loc (sx:make-loc "h5" 1 1))

(define (now)
  (let ([t (current-time 'time-monotonic)])
    (+ (* (time-second t) 1000000000) (time-nanosecond t))))

(define (bytes) (sstats-bytes (statistics)))

;; Runs prep, then times run, which does count unifies. Returns
;; (ns bytes) per unify.
(define (measure count prep run)
  (let ([s (h5)])
    (prep s)
    (collect)
    (let* ([t0 (now)] [b0 (bytes)])
      (run s)
      (let* ([t1 (now)] [b1 (bytes)])
        (list (quotient (- t1 t0) count) (quotient (- b1 b0) count))))))

(define (median3 xs)
  (cadr (list-sort < xs)))

;; The median of 3 runs, as (ns bytes) per unify.
(define (phase count prep run)
  (let* ([r1 (measure count prep run)]
         [r2 (measure count prep run)]
         [r3 (measure count prep run)]
         [rs (list r1 r2 r3)])
    (list (median3 (map car rs)) (median3 (map cadr rs)))))

(define (no-prep s) #f)

(define (report name r)
  (printf "~a: ~a ns/unify, ~a bytes/unify\n" name (car r) (cadr r)))

(define (ratio x y) (/ (car x) (max 1 (car y))))

(define a (phase unifies no-prep (lambda (s) (h5:run_a/2 s unifies a-loc))))
(define a2 (phase unifies
                  (lambda (s) (h5:setup/3 s facts 0 a-loc))
                  (lambda (s) (h5:go/1 s a-loc))))
(define b (phase unifies
                 (lambda (s) (h5:setup/3 s facts 1 a-loc))
                 (lambda (s) (h5:go/1 s a-loc))))
(define c (phase unifies
                 (lambda (s) (h5:setup/3 s facts 1 a-loc))
                 (lambda (s) (h5:run_a/2 s unifies a-loc))))
;; D: 2k facts, 20k watched vars, 10k var-var unifies.
(define d0 (phase unifies
                  (lambda (s) (h5:setup/3 s (* 2 facts) 0 a-loc))
                  (lambda (s) (h5:go_pairs/2 s unifies a-loc))))
(define d (phase unifies
                 (lambda (s) (h5:setup/3 s (* 2 facts) 1 a-loc))
                 (lambda (s) (h5:go_pairs/2 s unifies a-loc))))
(define e (phase fan-vars
                 (lambda (s) (h5:setup_fan/2 s fan-vars fan-facts))
                 (lambda (s) (h5:go/1 s a-loc))))

(report "A  two depth-5 types, no watchers" a)
(report "A2 var vs depth-5 type, no watchers" a2)
(report "B  as A2, var watched by 1 of 1k facts" b)
(report "C  as A, with 1k idle watchers" c)
(report "D0 var vs var, no watchers" d0)
(report "D  var vs var, both watched (observer lists joined)" d)
(report (format "E  var vs depth-5 type, var in ~a facts" fan-facts) e)
(printf "B/A2: ~,2f  C/A: ~,2f  D/D0: ~,2f  E/A2: ~,2f  (E-A2)/fact: ~,1f ns\n"
        (ratio b a2) (ratio c a) (ratio d d0) (ratio e a2)
        (/ (- (car e) (car a2)) fan-facts))
