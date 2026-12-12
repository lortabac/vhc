;;; plan.ss WRITE-FILE ROOT.vcore DIR...
;;;
;;; Runs what vhc-link does before it writes the exe, and times each
;;; step: the same calls (static-modules, plan-program, load-program!).
;;; Run it from the repo root, with the libdirs of bin/launch.ss (run.sh
;;; does that).
;;; DIR... are the --obj dirs; the last one is the store.
;;;
;;; stdout, tab separated:
;;;   mod LABEL SIZE SO       the closure, in load order
;;;   units UNIT N-CLOSURE N-VBI
;;;                           modules of UNIT in the closure, and .vbi
;;;                           files of UNIT in the dirs
;;;   time NAME MS            static-all (static-modules over every DIR),
;;;                           static-store (over the last DIR), plan
;;;                           (plan-program, scan included), load (the
;;;                           trial load), write (copy of the closure's
;;;                           bytes to WRITE-FILE)
;;;   chain LABEL REF...      for the 10 biggest modules, one shortest
;;;                           ref chain from main:Main
;;; Exit 0, or 2 with the problems on stderr.
;;;
;;; Spike code: not checked, simple style.

(import (chezscheme)
        (only (vhc backend load) static-modules obj-iface obj-so)
        (only (vhc backend program)
              read-vcore-then plan-program program-objs program-problems load-program!)
        (only (vhc backend roots) program-roots)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types iface) iface:))

(define args (cdr (command-line)))
(define write-file (car args))
(define root-path (cadr args))
(define dirs (cddr args))

(define (now-ms)
  (let ([t (current-time 'time-monotonic)])
    (+ (* 1000.0 (time-second t)) (/ (time-nanosecond t) 1000000.0))))

(define (row-time name ms)
  (printf "time\t~a\t~a\n" name ms))

;; The median of the numbers in xs.
(define (median xs)
  (let ([sorted (list-sort < xs)])
    (list-ref sorted (quotient (length sorted) 2))))

;; Calls thunk once to warm up, then n times; the median in ms.
(define (time-median n thunk)
  (thunk)
  (median
   (let loop ([i 0] [acc '()])
     (if (= i n)
         acc
         (let* ([t0 (now-ms)]
                [ignored (thunk)]
                [t1 (now-ms)])
           (loop (+ i 1) (cons (- t1 t0) acc)))))))

(define (scan ds)
  (let-values ([(mods problem) (static-modules ds)])
    (length mods)))

(define (last-of xs)
  (if (null? (cdr xs)) (car xs) (last-of (cdr xs))))

(define (file-size path)
  (let* ([p (open-file-input-port path)]
         [n (file-length p)])
    (close-port p)
    n))

(define (label o)
  (string-append (iface:iface-unit (obj-iface o)) ":"
                 (iface:iface-module (obj-iface o))))

;; Count of the .vbi files of each unit in the dirs: an alist.
(define (count-vbi ds)
  (let ([table (make-hashtable string-hash string=?)])
    (for-each
     (lambda (d)
       (for-each
        (lambda (u)
          (let ([ud (string-append d "/" u)])
            (when (file-directory? ud)
              (for-each
               (lambda (f)
                 (let ([n (string-length f)])
                   (when (and (> n 4) (string=? (substring f (- n 4) n) ".vbi"))
                     (hashtable-update! table u (lambda (c) (+ c 1)) 0))))
               (directory-list ud)))))
        (directory-list d)))
     ds)
    (list-sort (lambda (a b) (string<? (car a) (car b)))
               (vector->list (hashtable-cells table)))))

;; Copies the .so files of objs, in order, to path.
(define (write-closure! objs path)
  (call-with-port (open-file-output-port path (file-options no-fail))
    (lambda (out)
      (for-each
       (lambda (o)
         (let* ([in (open-file-input-port (obj-so o))]
                [bv (get-bytevector-all in)])
           (close-port in)
           (put-bytevector out bv)))
       objs))))

;; One shortest chain of labels from main:Main to the module with label
;; target, by breadth first search over the refs of the closure. #f if
;; there is none.
(define (chain-to objs target)
  (let ([table (make-hashtable string-hash string=?)]
        [parent (make-hashtable string-hash string=?)])
    (for-each (lambda (o) (hashtable-set! table (label o) o)) objs)
    (hashtable-set! parent "main:Main" "")
    (let search ([queue (list "main:Main")])
      (cond
        [(null? queue) #f]
        [(string=? (car queue) target)
         (let up ([k target] [acc '()])
           (if (string=? k "")
               acc
               (up (hashtable-ref parent k "") (cons k acc))))]
        [else
         (let* ([o (hashtable-ref table (car queue) #f)]
                [refs (if o
                          (map (lambda (r)
                                 (let ([d (iface:ref-dep r)])
                                   (string-append (core:dep-unit d) ":"
                                                  (core:dep-module d))))
                               (iface:iface-refs (obj-iface o)))
                          '())]
                [fresh (filter (lambda (k) (not (hashtable-contains? parent k)))
                               refs)])
           (for-each (lambda (k) (hashtable-set! parent k (car queue))) fresh)
           (search (append (cdr queue) fresh)))]))))

(define (join strs sep)
  (if (null? strs)
      ""
      (fold-left (lambda (acc s) (string-append acc sep s)) (car strs) (cdr strs))))

(define (print-problems! problems)
  (for-each (lambda (p) (display p (current-error-port)) (newline (current-error-port)))
            problems))

(define (print-units! objs)
  (let ([in-vbi (count-vbi dirs)])
    (for-each
     (lambda (u)
       (printf "units\t~a\t~a\t~a\n" (car u)
               (length (filter (lambda (o)
                                 (string=? (iface:iface-unit (obj-iface o)) (car u)))
                               objs))
               (cdr u)))
     in-vbi)
    (printf "units\ttotal\t~a\t~a\n" (length objs)
            (fold-left + 0 (map cdr in-vbi)))))

(define (print-chains! objs)
  (let ([biggest (list-head (list-sort (lambda (a b)
                                         (> (file-size (obj-so a))
                                            (file-size (obj-so b))))
                                       objs)
                            (min 10 (length objs)))])
    (for-each
     (lambda (o)
       (let ([c (chain-to objs (label o))])
         (printf "chain\t~a\t~a\n" (label o)
                 (if c (join c " ") "(not reachable from main:Main)"))))
     biggest)))

(define (print-mods! objs)
  (for-each
   (lambda (o)
     (printf "mod\t~a\t~a\t~a\n" (label o) (file-size (obj-so o)) (obj-so o)))
   objs))

;; Loaded; times the write and prints the rest. Returns the exit status.
(define (finish! objs)
  (let ([t4 (now-ms)])
    (write-closure! objs write-file)
    (row-time "write" (- (now-ms) t4))
    (print-mods! objs)
    (print-units! objs)
    (print-chains! objs)
    0))

;; Loads the plan as a trial; times it. Returns the exit status.
(define (load-and-finish! prog)
  (let* ([objs (program-objs prog)]
         [t2 (now-ms)]
         [bad (load-program! prog program-roots #f)]
         [t3 (now-ms)])
    (row-time "load" (- t3 t2))
    (cond
      [(pair? bad) (print-problems! bad) 2]
      [else (finish! objs)])))

(define (report v hash)
  (row-time "static-all" (time-median 5 (lambda () (scan dirs))))
  (row-time "static-store"
            (time-median 5 (lambda () (scan (list (last-of dirs))))))
  (let* ([t0 (now-ms)]
         [prog (plan-program "plan" dirs root-path hash v program-roots)]
         [t1 (now-ms)])
    (row-time "plan" (- t1 t0))
    (cond
      [(pair? (program-problems prog)) (print-problems! (program-problems prog)) 2]
      [else (load-and-finish! prog)])))

(exit (read-vcore-then "plan" root-path report))
