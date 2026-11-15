;;; Refinement: a test on a local variable narrows it where the test
;;; holds. The examples of STYLE.md, "#f as nothing", with small stubs
;;; around them.
(library (tests checker pass refine)
  (export find-binding find-x lookup-type type-or-error lookup-value lookup-all
          value-or-zero add-if-found small? is-a? wrap call-or-zero)
  (import (chezscheme) (vhc std))

  (define-record-type binding
    (fields name))

  (define (find-binding name bs)
    (cond
      [(null? bs) none]
      [(eq? (binding-name (car bs)) name) (some (car bs))]
      [else (find-binding name (cdr bs))]))

  (define (find-x)
    (find-binding 'x (list (make-binding 'x))))

  ;; The stubs.
  (define (env-lookup env name)
    (assq name env))

  (define (instantiate ty)
    ty)

  (define (unbound-error name)
    (error 'lookup "unbound name" name))

  ;; Bind first, then test.
  (define (lookup-type env name)
    (let ([ty (env-lookup env name)])
      (if ty
          (instantiate ty)
          (unbound-error name))))

  ;; A clause knows the earlier tests failed.
  (define (type-or-error env name)
    (let ([ty (env-lookup env name)])
      (cond
        [(not ty) (unbound-error name)]
        [else (instantiate ty)])))

  ;; assert narrows for the rest of the body.
  (define (lookup-value env name)
    (let ([b (env-lookup env name)])
      (assert b)
      (snd b)))

  ;; The values of the names that are bound in env, in order.
  (define (lookup-all names env)
    (let loop ([names names] [found '()])
      (cond
        [(null? names) (reverse found)]
        [else
         (let ([v (env-lookup env (car names))])
           (loop (cdr names)
                 (if v (cons v found) found)))])))

  ;; => on a variable, after a failed clause.
  (define (value-or-zero env name)
    (let ([b (env-lookup env name)])
      (cond
        [(null? env) 0]
        [b => snd]
        [else 0])))

  (define (add-if-found env name total)
    (let ([b (env-lookup env name)])
      (when b
        (set-box! total (+ (unbox total) (snd b))))))

  ;; or and and in a test.
  (define (small? x p)
    (if (or (not x) (p x)) 0 (+ x 1)))

  (define (is-a? x)
    (if (and x (eq? x 'a)) #t #f))

  (define (wrap x)
    (if x (some x) none))

  ;; A refined local called.
  (define (call-or-zero h)
    (if h (h 1) 0)))
