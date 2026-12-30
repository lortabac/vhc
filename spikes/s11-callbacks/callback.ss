;;; Spike S11: the prototype of safe calls and callbacks (plan §3), on
;;; the real runtime. The draft of T02 (the safe-call wrapper and its
;;; hooks) and of T03a (the callable maker, the incall stack, the
;;; park rule, the reset). load.ss evaluates it last, with the mode
;;; written in by patches.ss.
;;;
;;; The incall stack (GHC's incall list, rts/Task.c): one record per
;;; callback level, top first. A callable's body:
;;; - runs at count 1 (__disable_interrupts). It checks that it may
;;;   enter, else it gives C the marker;
;;; - takes kc (call/1cc): what returns to C;
;;; - takes the caller off the CPU (status 10 if it was 0: an unsafe
;;;   call), pushes the record, spawns the callback thread at the back
;;;   of the queue, and runs the next thread.
;;; The callback thread runs f and forces the result. Then:
;;; - its record is the top: pop it, and switch the caller in with
;;;   "return r through kc". If the new top has a parked result, a
;;;   returner thread is queued for it;
;;; - else park: keep r in the record and end the thread. The
;;;   returner tries again when the record is the top (GHC re-queues
;;;   the finished thread instead, scheduleHandleThreadFinished).
;;; So C frames always return LIFO: no stale foreign context.
;;;
;;; Spike code: top-level state that is set!, call/1cc, eval. As the
;;; runtime.
(library (s11 callback)
  (export cb-mode
          ;; Safe calls (T02)
          build-call safe-call raw-call dynamic-maker safe-before! safe-after!
          ;; Callbacks (T03a)
          make-callback make-callback/frame free-callback! callback-code-weak
          callback-marker
          ;; The incall stack
          reset-incalls! incall-depth top-incall-kc top-incall-thread
          set-entry-hook! set-start-hook! last-return-state
          return-state? return-state-thread return-state-head return-state-errno
          ;; Counters
          incall-count reset-incall-counts!)
  (import (chezscheme)
          (vhc runtime thread)
          (vhc runtime sched)
          (only (vhc runtime thunk) whnf update-list-head)
          (only (vhc runtime apply) apply-fn)
          (only (vhc runtime ffi) errno-cell get-errno-address))

  ;; The mode (patches.ss writes it).
  (define cb-mode 'fixed)

  ;; Safe calls are __collect_safe unless Q2 (b).
  (define (collect-safe-outer?) (not (memq cb-mode '(plain-outer os-thread-plain))))

  ;; Callables keep __disable_interrupts unless case 7's negative.
  (define (disable-callable?) (not (eq? cb-mode 'no-disable)))

  ;; The record holds the callback thread strongly only in case 8's
  ;; negative.
  (define (strong-hold?) (eq? cb-mode 'strong-hold))

  ;; Is the foreign OS thread check on?
  (define (os-check?) (and (memq cb-mode '(os-thread os-thread-plain)) #t))

  ;; Does a callback thread that ends out of order park? Not in the
  ;; no-park negative: it returns at once.
  (define (park?) (not (eq? cb-mode 'no-park)))

  ;; The Chez thread that loaded this library: the only one that may
  ;; call back.
  (define main-os-thread (get-thread-id))

  ;;; Counters
  ;; order-violations: a record pushed whose C frame is not below the
  ;; top's. parks, reparks: results parked, and parked again by a
  ;; returner. out-of-order: returns not from the top (no-park).
  ;; max-depth: the deepest stack. refused: entries given the marker.
  ;; entry-bad: entries not at count 1 (no-disable: after its own
  ;; disable). entries: all entries.

  (define counts (make-eq-hashtable))

  (define (bump! name)
    (hashtable-update! counts name (lambda (n) (+ n 1)) 0))

  ;; Refusals on a foreign OS thread: a fixnum, so the check
  ;; allocates nothing on that thread.
  (define os-refused 0)

  ;; The counter name.
  (define (incall-count name)
    (if (eq? name 'os-refused) os-refused (hashtable-ref counts name 0)))

  ;; All counters to 0.
  (define (reset-incall-counts!)
    (hashtable-clear! counts)
    (set! os-refused 0))

  ;;; Safe calls (the T02 draft)

  ;; The before hook: status 10, blocked on 'foreign. One window.
  (define (safe-before!)
    (disable-interrupts)
    (let ([t (current-thread)])
      (thread-status-set! t 10)
      (thread-blocked-on-set! t 'foreign))
    (enable-interrupts))

  ;; The after hook: status 0, then a pending exception if mask 0
  ;; (GHC's resumeThread, maybePerformBlockedException). One window;
  ;; deliver-pending! at count 1, as suspend!'s return.
  (define (safe-after!)
    (disable-interrupts)
    (let ([t (current-thread)])
      (thread-status-set! t status-running)
      (thread-blocked-on-set! t #f)
      (when (and (pair? (thread-pending t)) (= (thread-mask t) 0))
        (deliver-pending!)))
    (enable-interrupts))

  (define (arg-names types)
    (map (lambda (i) (string->symbol (format "a~a" i))) (iota (length types))))

  ;; The wrapper's body: errno in, the call, errno out, between the
  ;; hooks when hooks is 'hooks. The level-3 foreign-set! is ffi's
  ;; (see the header of (vhc runtime ffi)).
  (define (wrapper-body args hooks)
    (let ([hooks? (eq? hooks 'hooks)])
      `(lambda ,args
         ,@(if hooks? '((before)) '())
         (($primitive 3 foreign-set!) 'int addr 0 (unbox cell))
         (let-values ([(r e) (p ,@args)])
           (set-box! cell e)
           ,@(if hooks? '((after)) '())
           r))))

  ;; The foreign-procedure conventions for conv: 'collect-safe or
  ;; 'plain.
  (define (conventions conv)
    (case conv
      [(collect-safe) '(__collect_safe __errno)]
      [(plain) '(__errno)]
      [else (error 'conventions "not collect-safe or plain" conv)]))

  (define calls (make-hashtable equal-hash equal?))

  ;; A procedure that calls C function name (types and res are Chez
  ;; foreign types), carrying errno as ffi does. conv: 'collect-safe
  ;; (__collect_safe) or 'plain. hooks: 'hooks (the two hooks around)
  ;; or 'no-hooks. Made by eval, cached per signature.
  (define (build-call name types res conv hooks)
    (let ([key (list name types res conv hooks)])
      (or (hashtable-ref calls key #f)
          (let* ([args (arg-names types)]
                 [maker (eval `(lambda (cell addr before after)
                                 (let ([p (foreign-procedure ,@(conventions conv)
                                                             ,name ,types ,res)])
                                   ,(wrapper-body args hooks)))
                              (scheme-environment))]
                 [p (maker errno-cell (get-errno-address) safe-before! safe-after!)])
            (hashtable-set! calls key p)
            p))))

  ;; A safe call in this mode: hooks, and __collect_safe unless Q2 (b).
  (define (safe-call name types res)
    (build-call name types res (if (collect-safe-outer?) 'collect-safe 'plain) 'hooks))

  ;; An unsafe call: no hooks, plain.
  (define (raw-call name types res)
    (build-call name types res 'plain 'no-hooks))

  ;; A dynamic call's maker: (maker addr) gives the procedure for the
  ;; function at addr (foreign-procedure made per call of the maker).
  ;; conv and hooks as build-call's.
  (define (dynamic-maker types res conv hooks)
    (let* ([args (arg-names types)]
           [maker (eval `(lambda (cell addr before after)
                           (lambda (fptr)
                             (let ([p (foreign-procedure ,@(conventions conv)
                                                         fptr ,types ,res)])
                               ,(wrapper-body args hooks))))
                        (scheme-environment))])
      (maker errno-cell (get-errno-address) safe-before! safe-after!)))

  ;;; Callables (the T03a draft)

  ;; The value a refused entry gives C.
  (define callback-marker -7777)

  (define callable-makers (make-hashtable equal-hash equal?))

  ;; (maker body) gives a code object: a callable of types to res
  ;; that calls (body (list a ...)). Cached per signature.
  (define (callable-maker types res)
    (let ([key (list types res)])
      (or (hashtable-ref callable-makers key #f)
          (let* ([args (arg-names types)]
                 [conv (if (disable-callable?)
                           '(__collect_safe __disable_interrupts)
                           '(__collect_safe))]
                 [m (eval `(lambda (body)
                             (foreign-callable ,@conv (lambda ,args (body (list ,@args)))
                                               ,types ,res))
                          (scheme-environment))])
            (hashtable-set! callable-makers key m)
            m))))

  ;; entry -> (code . weak pair to code).
  (define callbacks (make-eqv-hashtable))

  (define (callback-entry body types res)
    (let* ([code ((callable-maker types res) body)]
           [entry (begin (lock-object code) (foreign-callable-entry-point code))])
      (hashtable-set! callbacks entry (cons code (weak-cons code #f)))
      entry))

  ;; The C entry of a callback that runs f (a Haskell-ish function: its
  ;; args, then the state token) on the incall stack.
  (define (make-callback f types res)
    (callback-entry (lambda (args) (incall! f args #f)) types res))

  ;; The same, but the last C arg is the C helper's frame address, for
  ;; the order check. f doesn't get it.
  (define (make-callback/frame f types res)
    (callback-entry (lambda (args)
                      (let ([n (- (length args) 1)])
                        (incall! f (list-head args n) (list-ref args n))))
                    types res))

  ;; Unlocks the callback's code and forgets it.
  (define (free-callback! entry)
    (let ([c (hashtable-ref callbacks entry #f)])
      (when c
        (unlock-object (car c))
        (hashtable-delete! callbacks entry))))

  ;; A weak pair to the callback's code object (#f if unknown).
  (define (callback-code-weak entry)
    (let ([c (hashtable-ref callbacks entry #f)])
      (and c (cdr c))))

  ;;; The incall stack

  ;; kc: returns to C. caller: held strongly. cb: the callback thread,
  ;; a weak pair (strong-hold: the thread). parked: #f, or a box with
  ;; the result of a callback thread that ended while the record was
  ;; not the top. frame: the C helper's frame or #f. was-unsafe?: the
  ;; caller was at status 0.
  (define-record-type incall
    (fields kc caller (mutable cb) (mutable parked) frame was-unsafe?)
    (nongenerative s11:incall)
    (sealed #t))

  ;; Top first. A strong root.
  (define incalls '())

  ;; The number of levels.
  (define (incall-depth) (length incalls))

  ;; The top record's kc and callback thread (#f if none).
  (define (top-incall-kc) (and (pair? incalls) (incall-kc (car incalls))))
  (define (top-incall-thread)
    (and (pair? incalls)
         (let ([cb (incall-cb (car incalls))])
           (if (weak-pair? cb) (let ([t (car cb)]) (and (haskell-thread? t) t)) cb))))

  ;; The tool reset (T03a's part of reset-scheduler!).
  (define (reset-incalls!) (set! incalls '()))

  ;; Hooks for the cases.
  ;; - entry: called at the entry, before the bookkeeping. #t asks for
  ;;   a yield. In no-disable the yield comes right there. Else the
  ;;   entry is at count 1 and can't yield, so the callback thread
  ;;   yields first thing instead.
  ;; - start: called first in the callback thread.
  (define entry-hook (lambda () #f))
  (define start-hook (lambda () (void)))
  (define (set-entry-hook! p) (set! entry-hook p))
  (define (set-start-hook! p) (set! start-hook p))

  ;; The live state right before kc runs.
  (define-record-type return-state
    (fields thread head errno)
    (nongenerative s11:return-state)
    (sealed #t))

  ;; The last return's state, or #f.
  (define last-state #f)
  (define (last-return-state) last-state)

  (define (disable-count)
    (let ([n (disable-interrupts)])
      (enable-interrupts)
      (- n 1)))

  ;; The callable's body. Count 1 at entry, or 0 in no-disable (it
  ;; disables itself, after the entry hook's yield).
  (define (incall! f args frame)
    (cond
      [(and (os-check?) (not (= (get-thread-id) main-os-thread)))
       (set! os-refused (+ os-refused 1))
       callback-marker]
      [else
       (let ([yield? (entry-hook)])
         (unless (disable-callable?)
           (when yield? (prim:yield^))
           (disable-interrupts))
         (bump! 'entries)
         (let ([n (disable-count)] [caller (current-thread)])
           (unless (= n 1) (bump! 'entry-bad))
           (cond
             [(or (not (= n 1)) (not caller))
              (bump! 'refused)
              (unless (disable-callable?) (enable-interrupts))
              callback-marker]
             [else
              (let ([r (enter! f args frame caller (and (disable-callable?) yield?))])
                (unless (disable-callable?) (enable-interrupts))
                r)])))]))

  ;; The bookkeeping, count 1. Gives what the callback thread returns
  ;; through kc.
  (define (enter! f args frame caller yield-at-start?)
    (when (and frame (pair? incalls) (incall-frame (car incalls))
               (not (< frame (incall-frame (car incalls)))))
      (bump! 'order-violations))
    (call/1cc
     (lambda (kc)
       (let ([unsafe? (= (thread-status caller) status-running)])
         (when unsafe?
           (thread-status-set! caller 10)
           (thread-blocked-on-set! caller 'foreign))
         (switch-out! caller)
         (let ([rec (make-incall kc caller #f #f frame unsafe?)])
           (set! incalls (cons rec incalls))
           (when (> (length incalls) (incall-count 'max-depth))
             (hashtable-set! counts 'max-depth (length incalls)))
           (let ([t (spawn-thread! (incall-action rec f args yield-at-start?))])
             (incall-cb-set! rec (if (strong-hold?) t (weak-cons t #f))))
           (run-next!))))))

  ;; The callback thread's action (an IO value: it takes the state
  ;; token). f's value is forced to WHNF (GHC's createStrictIOThread).
  (define (incall-action rec f args yield-at-start?)
    (lambda (s)
      (start-hook)
      (when yield-at-start? (prim:yield^))
      (let ([r (whnf (apply apply-fn f (append args (list 0))))])
        (disable-interrupts)
        (incall-end! rec r 'first))))

  ;; The end of a callback thread ('first) or of a returner ('again),
  ;; count 1. Never returns.
  (define (incall-end! rec r how)
    (let ([t (current-thread)])
      (cond
        [(and (pair? incalls) (eq? (car incalls) rec)) (return-to-caller! t rec r)]
        [(not (park?))
         (bump! 'out-of-order)
         (return-to-caller! t rec r)]
        [else
         ;; Park: the thread ends now (status 16, its throwers woken, as
         ;; GHC's finished thread). The result waits in the record.
         (bump! (if (eq? how 'again) 'reparks 'parks))
         (incall-parked-set! rec (box r))
         (finish-thread! t status-finished)
         (switch-out! t)
         (run-next!)])))

  ;; t ends, rec pops, and its caller gets r through kc. If the new top
  ;; has a parked result, a returner thread is queued for it. Count 1.
  (define (return-to-caller! t rec r)
    (finish-thread! t status-finished)
    (switch-out! t)
    (set! incalls (remq rec incalls))
    (when (pair? incalls)
      (let* ([top (car incalls)] [b (incall-parked top)])
        (when b
          (incall-parked-set! top #f)
          (spawn-thread! (returner top (unbox b))))))
    (let ([c (incall-caller rec)] [kc (incall-kc rec)])
      (when (incall-was-unsafe? rec)
        (thread-status-set! c status-running)
        (thread-blocked-on-set! c #f))
      (thread-cont-set! c (lambda (v)
                            (set! last-state
                              (make-return-state (current-thread) (update-list-head)
                                                 (unbox errno-cell)))
                            (kc r)))
      (switch-in! c)))

  ;; The action of a returner: tries the parked result r of rec again.
  (define (returner rec r)
    (lambda (s)
      (disable-interrupts)
      (incall-end! rec r 'again))))
