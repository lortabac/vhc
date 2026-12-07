;;; Tests for (vhc runtime spt): spt-insert! and the three hs_spt_
;;; entries. An rt- test: make test runs it against both variants.
;;; The entries are called through foreign-call with the store's
;;; reps, so the rts: dispatch is tested too.
;;;
;;; All tests/unit files share one process, so one table: the test
;;; resets it first and last. Stable-pointer numbers are compared to
;;; the test's own pointers, never to absolute values.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime spt)
        (vhc runtime stable)
        (vhc runtime thunk)
        (vhc runtime ffi)
        (vhc runtime prims))

;;; Exports

(define exports (environment-symbols (environment '(vhc runtime spt))))

(check-equal! "exports"
              (sort-symbols '(spt-insert! rts:hs_spt_lookup rts:hs_spt_keys
                              rts:hs_spt_key_count reset-spt-for-tests!))
              (sort-symbols exports))

;;; Helpers

(define lookup (foreign-call "hs_spt_lookup" '(addr) 'addr))
(define keys (foreign-call "hs_spt_keys" '(addr int32) 'int32))
(define key-count (foreign-call "hs_spt_key_count" '() 'int32))

;; A pinned key block for (k1, k2), as base's withArray [k1, k2].
(define (key-block k1 k2)
  (let ([bv (make-pinned-bytevector 16)])
    (bytevector-u64-native-set! bv 0 k1)
    (bytevector-u64-native-set! bv 8 k2)
    bv))

;; The block stays alive across the call, as withArray keeps it.
(define (find-key k1 k2)
  (let* ([bv (key-block k1 k2)]
         [i (lookup (pinned-bytevector-address bv))])
    (keep-live bv)
    i))


;; A stable pointer's number for a new box, freed at once: the next
;; make takes it (the free list is LIFO).
(define (next-slot)
  (let ([p (prim:makeStablePtr^ (box 0))])
    (rts:hs_free_stable_ptr p)
    p))

(define two-64 (expt 2 64))
(define max-64 (- two-64 1))

(reset-spt-for-tests!)
(check-equal! "key_count: 0 after reset" 0 (key-count))

;;; Insert and lookup

;; A thunk that records when it runs.
(define forced? #f)
(define t1 (make-thunk1 (lambda (self fv1) (set! forced? #t) 1) 0))

(let ([slot (next-slot)])
  (check-equal! "insert: one value" 1 (length (vals (lambda () (spt-insert! 1 2 t1)))))
  (check! "insert: not forced" (and (not forced?) (eq? 'unevaluated (thunk-state t1))))
  (let ([i (find-key 1 2)])
    (check-equal! "insert: one stable pointer, the next slot" slot i)
    (check! "lookup: the index derefs to the value" (eq? t1 (prim:deRefStablePtr^ i)))
    (check-equal! "lookup: the same index again" i (find-key 1 2))
    (let ([s (next-slot)])
      (find-key 1 2)
      (find-key 1 2)
      (check-equal! "lookup: takes no slot" s (next-slot)))))

(check! "lookup: still not forced" (not forced?))

(define t2 (make-thunk1 (lambda (self fv1) 2) 0))
(define t3 (box 3))
(spt-insert! max-64 0 t2)
(spt-insert! 0 max-64 t3)

(check! "lookup: 2^64-1 in k1" (eq? t2 (prim:deRefStablePtr^ (find-key max-64 0))))
(check! "lookup: 2^64-1 in k2" (eq? t3 (prim:deRefStablePtr^ (find-key 0 max-64))))
(check-equal! "lookup: a missing key gives 0" 0 (find-key 2 1))
(check-equal! "lookup: (0, 0) missing gives 0" 0 (find-key 0 0))
(check-equal! "key_count: 3" 3 (key-count))

;;; hs_spt_keys

(define sentinel #xdeadbeef)

;; Calls hs_spt_keys with n on a buffer of 8 slots holding sentinel.
;; Gives the result and the slots.
(define (keys-with n)
  (let ([buf (make-pinned-bytevector 64)])
    (let loop ([i 0])
      (when (< i 8)
        (bytevector-u64-native-set! buf (* 8 i) sentinel)
        (loop (+ i 1))))
    (let ([m (keys (pinned-bytevector-address buf) n)])
      (values m (map (lambda (i) (bytevector-u64-native-ref buf (* 8 i))) (iota 8))))))

;; The key (k1 k2) in the block at addr.
(define (read-key addr)
  (list (foreign-ref 'unsigned-64 addr 0) (foreign-ref 'unsigned-64 addr 8)))

(define in-order (list (list 1 2) (list max-64 0) (list 0 max-64)))

(for-each
 (lambda (n want)
   (let-values ([(m slots) (keys-with n)])
     (let ([label (string-append "keys " (number->string n))])
       (check-equal! (string-append label ": result") want m)
       (check-equal! (string-append label ": nothing past it")
                     (make-list (- 8 want) sentinel) (list-tail slots want))
       (check-equal! (string-append label ": the keys in insertion order")
                     (list-head in-order want)
                     (map read-key (list-head slots want))))))
 '(3 2 6 0 -1)
 '(3 2 3 0 0))

(let-values ([(m slots) (keys-with 3)])
  (collect (collect-maximum-generation))
  (check-equal! "keys: the blocks still read back after a collect"
                in-order (map read-key (list-head slots 3))))

;;; A key inserted again

(let* ([old (find-key max-64 0)]
       [t4 (box 4)])
  (spt-insert! max-64 0 t4)
  (let ([new (find-key max-64 0)])
    (check! "again: a new index" (not (= old new)))
    (check! "again: the new value" (eq? t4 (prim:deRefStablePtr^ new)))
    (check! "again: the old index is freed"
            (chez-error? (lambda () (prim:deRefStablePtr^ old)))))
  (check-equal! "again: the count stays" 3 (key-count))
  (let-values ([(m slots) (keys-with 8)])
    (check-equal! "again: the same place" in-order (map read-key (list-head slots m)))))

;;; Bad keys

(for-each
 (lambda (k)
   (check! (format "insert: bad k1 ~s" k) (chez-error? (lambda () (spt-insert! k 0 t3))))
   (check! (format "insert: bad k2 ~s" k) (chez-error? (lambda () (spt-insert! 0 k t3)))))
 (list -1 two-64 1.5 'x))

(check-equal! "bad keys: nothing inserted" 3 (key-count))

;;; Reset

(let ([i (find-key 1 2)])
  (reset-spt-for-tests!)
  (check-equal! "reset: count 0" 0 (key-count))
  (check-equal! "reset: the key is gone" 0 (find-key 1 2))
  (check! "reset: the stable pointers are freed"
          (chez-error? (lambda () (prim:deRefStablePtr^ i)))))
