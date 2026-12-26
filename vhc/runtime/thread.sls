;;; Threads: the thread record (the value of ThreadId#), the main
;;; thread, the thread primops and RTS entries (spec §8.2, §8.6,
;;; docs/runtime.md).
;;;
;;; The main thread is made at load. (vhc runtime sched) forks,
;;; blocks and switches threads: it reads and writes the fields here.
;;; The record has every field M4 needs (the continuation, blocked-on,
;;; the wake value, the async exception queue, the thread's blackhole,
;;; the metacontinuation, the wake time and fd, the locked flag).
;;; pending holds throwto-msg records (sched delivers them); metacont
;;; is not used yet (S05). The thread record and handler-frame are
;;; final for S04 and S05: they add no field. handler-frame's outer
;;; and mask are mutable for S05's splice (docs/spec.md §8.6). sched's
;;; delay#, waitRead# and waitWrite# use wake-at and fd. M12 adds a
;;; bound? flag.
;;;
;;; The blackhole record is here too: new-thread! makes one per thread,
;;; and thunk (which imports this) writes it into a thunk's code.
;;;
;;; new-thread! also puts each thread in the registry, a weak eq
;;; hashtable: listThreads# reads it. It holds no thread strongly
;;; (D103): a strong list would keep every blocked thread alive, and
;;; deadlock detection needs them collectable. GHC's list keeps a
;;; thread until the collector finds it dead too, finished ones
;;; included. new-thread! also registers each thread with
;;; thread-guardian: gc drains it (Note [The thread guardian]).
;;;
;;; There is no spark pool: par# and spark# drop the spark. Sparks
;;; are optional work, so this is allowed. The allocation limit's
;;; counter and flag are here; sched checks them (Note [The
;;; allocation limit] in (vhc runtime sched)).
;;;
;;; fork#, forkOn#, yield# are in sched. killThread# is in (vhc
;;; runtime async).
;;;
;;; It also has the handler stack's two records (handler-frame,
;;; thrown) and the async exception entry (throwto-msg): exception
;;; needs them, and exception must stay small and trusted. control
;;; pushes and pops the frames.
;;;
;;; It imports only (chezscheme): it sits at the bottom of the
;;; runtime's imports, so any library may import it. exception
;;; imports it: so nothing this library imports may import exception
;;; (a cycle). The source is the same in both variants.
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; STYLE rules, and does:
;;; - top-level variables that are set! (next-id and running, like the
;;;   update-list head in thunk, D38), and the registry, a hashtable
;;;   that changes;
;;; - work at load: running is made by new-thread!, which set!s
;;;   next-id and fills the registry, and its alloc-counter is seeded
;;;   at the end;
;;; - interrupt windows around the reads and writes of next-id and
;;;   the registry (Note [RTS state windows] in (vhc runtime rts));
;;; - fields that hold #f or a value (label, saved-head, trec, cont,
;;;   blocked-on, wake-at, fd, a blackhole's owner, a throwto-msg's
;;;   source), and a handler-frame whose handler is an STM tag
;;;   ((vhc runtime exception), stm.sls), not a function;
;;; - symbol tags in blocked-on ('delay, 'read, 'write, 'foreign) next
;;;   to MVar and blackhole waiters and threads: it is GHC's
;;;   block_info and why_blocked in one field, and a sealed record per
;;;   tag would cost an allocation at each block;
;;; - wake-value is 0 when no value was handed over: it is passed to
;;;   cont as it is, and 0 is what State#-only primops return;
;;; - the long define-record-type form, to name the predicate
;;;   haskell-thread? ((chezscheme) has thread?);
;;; - the primops have no comment each: the names are GHC's, and
;;;   primops.txt says what they do;
;;; - names with `:` and `^` (Note [Primop names] and Note [RTS names]
;;;   in (vhc backend names)).
(library (vhc runtime thread)
  (export ;; The record
          haskell-thread? thread-id
          thread-label thread-label-set!
          thread-status thread-status-set!
          thread-mask thread-mask-set!
          thread-handlers thread-handlers-set!
          thread-saved-head thread-saved-head-set!
          thread-errno thread-errno-set!
          thread-alloc-counter thread-alloc-counter-set!
          thread-trec thread-trec-set!
          thread-alloc-limit?
          thread-cont thread-cont-set!
          thread-blocked-on thread-blocked-on-set!
          thread-wake-value thread-wake-value-set!
          thread-pending thread-pending-set!
          thread-blackhole thread-blackhole-set!
          thread-metacont thread-metacont-set!
          thread-wake-at thread-wake-at-set!
          thread-fd thread-fd-set!
          thread-locked? thread-locked?-set!
          new-thread! save-alloc-counter! load-alloc-counter!
          reset-thread-registry! drain-unreachable-threads! register-thread!
          ;; Windows
          all-interrupts-on!
          ;; Blackholes
          make-blackhole blackhole? blackhole-owner
          ;; The handler stack
          make-handler-frame handler-frame? handler-frame-handler
          handler-frame-head handler-frame-mask handler-frame-escape
          handler-frame-depth handler-frame-outer handler-frame-outer-set!
          handler-frame-mask-set!
          make-thrown thrown? thrown-frame thrown-payload thrown-message
          ;; Async exceptions
          make-throwto-msg throwto-msg? throwto-msg-source throwto-msg-target
          throwto-msg-payload throwto-msg-message throwto-msg-raised?
          ;; Status codes
          status-running status-blocked-on-mvar status-blocked-on-black-hole
          status-blocked-on-mvar-read status-blocked-on-read
          status-blocked-on-write status-blocked-on-delay
          status-blocked-on-stm status-blocked-on-msg-throw-to
          status-finished status-died
          ;; The current thread
          current-thread set-current-thread!
          ;; Primops
          prim:myThreadId^ prim:threadStatus^ prim:labelThread^
          prim:threadLabel^ prim:listThreads^ prim:isCurrentThreadBound^
          prim:noDuplicate^
          prim:par^ prim:spark^ prim:getSpark^ prim:numSparks^
          prim:setThreadAllocationCounter^
          prim:setOtherThreadAllocationCounter^
          ;; RTS entries
          rts:rts_getThreadId rts:eq_thread rts:cmp_thread
          rts:stg_getThreadAllocationCounterzh
          rts:stg_getOtherThreadAllocationCounterzh
          rts:rts_enableThreadAllocationLimit
          rts:rts_disableThreadAllocationLimit)
  (import (chezscheme))

  #| Note [The thread guardian]

  The registry holds no thread (D103). So the runtime needs another
  way to find the threads nothing holds: thread-guardian, one
  unordered guardian. new-thread! registers every thread, main
  included. After a collection, gc's step drains it
  (drain-unreachable-threads!) and throws to the blocked threads it
  got back (D295, Note [Unreachable threads] in (vhc runtime gc)).

  The guardian hands a thread back once per registration, finished
  ones too: gc drops those, and registers the others again
  (register-thread!). A thread handed back is held by the guardian
  until the drain, so a weak pair to it stays intact until then.

  The reset rule (reset-thread-registry!): a tool reset drops the
  queues, so a blocked thread there is never woken. The guardian may
  hand it back later, and gc would try to take it off a queue it is
  no longer on. So the reset marks every other thread dead first. A
  thread already in the guardian's queue is still a registry key (the
  queue holds it), so it is marked too.
  |#

  ;;; The record

  ;; A thread (GHC's TSO). Fields:
  ;; - id: a fixnum from 1, never reused (rts/Threads.c);
  ;; - label: #f or the bytevector given to labelThread#;
  ;; - status: threadStatus#'s first result, GHC's code;
  ;; - mask: getMaskingState#'s result: 0 unmasked, 1 uninterruptible,
  ;;   2 interruptible;
  ;; - handlers: the catch# frames, innermost first; '() for none;
  ;; - saved-head: the update-list head while the thread is not
  ;;   running, else #f. While it runs, thunk's head is the live one
  ;;   (§8.2). sched's switch moves it;
  ;; - errno: the thread's errno (D115) while it is not running. While
  ;;   it runs, the live value is ffi's errno-cell (Note [errno] in
  ;;   (vhc runtime ffi)). sched's switch moves it;
  ;; - alloc-counter: GHC's alloc_limit, the bytes left. It counts
  ;;   down. While the thread is not running it holds the raw value
  ;;   left. While it runs it is an offset: setThreadAllocationCounter#
  ;;   stores c plus the bytes allocated so far, and the getter gives
  ;;   the stored value minus them. sched's switch re-bases it
  ;;   (save-alloc-counter!, load-alloc-counter!);
  ;; - trec: #f outside a transaction. While atomically# runs, stm.sls's
  ;;   innermost trec level. sched's restart, its delivery (through
  ;;   stm's abort hook) and raise-in!'s death clear it too;
  ;; - alloc-limit?: GHC's TSO_ALLOC_LIMIT flag. Set and cleared by the
  ;;   two rts_*ThreadAllocationLimit entries. sched reads it (Note
  ;;   [The allocation limit] in (vhc runtime sched));
  ;; - cont: #f while the thread runs or is done. Else what sched calls
  ;;   with the wake value to resume it: the call/1cc continuation of a
  ;;   suspended thread, or the start procedure of one that never ran;
  ;; - blocked-on: #f, or what the thread waits on (GHC's block_info
  ;;   and why_blocked): the thread's waiter record in an MVar's queue
  ;;   (it points to the MVar: GHC's block_info and _link) or in a
  ;;   thunk's blackhole-waiters (thunk.sls), the trec (STM, status 6), a
  ;;   throwto-msg (throwTo), 'delay, 'read, 'write or 'foreign;
  ;; - wake-value: what the waker hands over, 0 when none. sched's
  ;;   switch passes it to cont and clears it;
  ;; - pending: the async exceptions thrown at the thread, a list of
  ;;   throwto-msg records, first to deliver first; '() for none
  ;;   (GHC's blocked_exceptions);
  ;; - blackhole: the thread's own blackhole record, owned by it. Set
  ;;   by new-thread!, so always there (#f only inside new-thread!);
  ;; - metacont: the metacontinuation (D57), '() for none;
  ;; - wake-at: #f, or the time a delay# ends: monotonic ns, an exact
  ;;   integer (sched);
  ;; - fd: #f, or the fd of waitRead# or waitWrite#;
  ;; - locked?: GHC's TSO_LOCKED: #t for a forkOn# thread.
  ;; The predicate is haskell-thread?: (chezscheme) has thread?.
  (define-record-type (thread make-thread haskell-thread?)
    (fields id
            (mutable label)
            (mutable status)
            (mutable mask)
            (mutable handlers)
            (mutable saved-head)
            (mutable errno)
            (mutable alloc-counter)
            (mutable trec)
            (mutable alloc-limit?)
            (mutable cont)
            (mutable blocked-on)
            (mutable wake-value)
            (mutable pending)
            (mutable blackhole)
            (mutable metacont)
            (mutable wake-at)
            (mutable fd)
            (mutable locked?))
    (nongenerative vhc:thread-2)
    (sealed #t))

  ;; The id of the next thread.
  (define next-id 1)

  ;; Every thread not collected yet, as keys (the values are #t). Weak:
  ;; see the header.
  (define registry (make-weak-eq-hashtable))

  ;; Every thread, for gc: Note [The thread guardian].
  (define thread-guardian (make-guardian))

  ;; A fresh thread: the next id, no label, running, unmasked, no
  ;; handlers, errno 0, counter 0, no transaction, no limit flag. The
  ;; M4 fields are empty: no cont, not blocked, wake value 0. It gets
  ;; its own blackhole, and goes in the registry and the guardian. For
  ;; sched's fork! and the tests.
  (define (new-thread!)
    (disable-interrupts)
    (let ([id next-id])
      (set! next-id (+ id 1))
      (let ([t (make-thread id #f status-running 0 '() #f 0 0 #f #f
                            #f #f 0 '() #f '() #f #f #f)])
        (thread-blackhole-set! t (make-blackhole t))
        (hashtable-set! registry t #t)
        (thread-guardian t)
        (enable-interrupts)
        t)))

  ;; The threads the guardian handed back since the last call, in its
  ;; order. One window per read. It only reads: gc's step decides
  ;; what to do with them.
  (define (drain-unreachable-threads!)
    (let loop ([acc '()])
      (disable-interrupts)
      (let ([t (thread-guardian)])
        (enable-interrupts)
        (if t
            (loop (cons t acc))
            (reverse acc)))))

  ;; Registers t with the guardian again, after a hand-back.
  (define (register-thread! t)
    (disable-interrupts)
    (thread-guardian t)
    (enable-interrupts))

  ;; The tool rule (sched's reset-scheduler!): the registry then
  ;; holds only t, and every other thread is dead (the reset rule,
  ;; Note [The thread guardian]).
  (define (reset-thread-registry! t)
    (disable-interrupts)
    (vector-for-each (lambda (u) (unless (eq? u t) (kill-stale! u)))
                     (hashtable-keys registry))
    (hashtable-clear! registry)
    (hashtable-set! registry t #t)
    (enable-interrupts))

  ;; Marks u dead and on no queue: a tool dropped it.
  (define (kill-stale! u)
    (thread-status-set! u status-died)
    (thread-cont-set! u #f)
    (thread-blocked-on-set! u #f)
    (thread-wake-at-set! u #f)
    (thread-fd-set! u #f)
    (thread-pending-set! u '())
    (thread-trec-set! u #f)
    (thread-handlers-set! u '()))

  ;;; Windows

  ;; Brings the disable count to 0, whatever windows are open. For
  ;; the errors only: sched and thunk turn interrupts fully on before
  ;; they raise.
  (define (all-interrupts-on!)
    (unless (= 0 (enable-interrupts)) (all-interrupts-on!)))

  ;;; Blackholes

  ;; What a thunk's code holds while a thread evaluates it (thunk.sls).
  ;; owner is that thread, or #f for thunk's no-thread blackhole.
  ;; It kept its uid when it moved here from thunk.sls.
  (define-record-type blackhole
    (fields owner)
    (nongenerative vhc:blackhole)
    (sealed #t))

  ;;; The handler stack

  ;; A catch# frame (control.sls): the handler (a function value:
  ;; Haskell's, or a Scheme lambda of two params from a tool; an STM
  ;; tag for the frames of atomically#, catchSTM# and catchRetry#,
  ;; stm.sls, D285), the update-list head and the mask at the push,
  ;; and the call/1cc escape of the catch# call, and the
  ;; metacontinuation depth (D57).
  ;; Every frame has depth 0: there is no metacontinuation yet.
  ;; outer: the handler list under this frame (thread-handlers at the
  ;; push). The landings still restore the list they closed over; S05
  ;; restores from this field, and a splice rewrites it (D278 (2)).
  ;; mask is mutable too: S05's splice re-bases the saved masks of the
  ;; frames it moves. Nothing writes either one yet.
  (define-record-type handler-frame
    (fields handler head (mutable mask) escape depth (mutable outer))
    (nongenerative vhc:handler-frame-3)
    (sealed #t))

  ;; What an escape gets: the frame it aims at, the Haskell exception
  ;; value, and the message a Scheme-level catcher prints. A record,
  ;; so catch# can tell it from any Haskell value.
  (define-record-type thrown
    (fields frame payload message)
    (nongenerative vhc:thrown)
    (sealed #t))

  ;;; Async exceptions

  ;; One async exception thrown at a thread (GHC's MessageThrowTo):
  ;; source is the thrower, or #f for the runtime's own (stack
  ;; overflow, allocation limit); target is the thread it is thrown
  ;; at; payload is the Haskell exception, not forced; message is the
  ;; text a Scheme-level catcher prints; raised? is #t when GHC would
  ;; have raised it already (raiseAsync at the throw): the target only
  ;; has to take it at its next step. A raised entry is always the
  ;; first one, and there is at most one (Note [Delivery] in (vhc
  ;; runtime sched)). A thread's pending is a list of them. A thrower
  ;; blocked in throwTo has the entry in blocked-on: target is there
  ;; so the unlink needs only the entry.
  (define-record-type throwto-msg
    (fields source target payload message raised?)
    (nongenerative vhc:throwto-msg-2)
    (sealed #t))

  ;;; Status codes
  ;;; GHC's (rts/include/rts/Constants.h and stg_threadStatuszh). M4
  ;;; adds the other block reasons (sched's block! takes the code).

  ;; Running or runnable (GHC's NotBlocked).
  (define status-running 0)

  ;; Blocked in takeMVar# or putMVar# (BlockedOnMVar).
  (define status-blocked-on-mvar 1)

  ;; Blocked on a thunk another thread evaluates (BlockedOnBlackHole:
  ;; the name follows GHC's spelling, elsewhere we write blackhole).
  (define status-blocked-on-black-hole 2)

  ;; Blocked in waitRead# (BlockedOnRead).
  (define status-blocked-on-read 3)

  ;; Blocked in waitWrite# (BlockedOnWrite).
  (define status-blocked-on-write 4)

  ;; Blocked in delay# (BlockedOnDelay).
  (define status-blocked-on-delay 5)

  ;; Blocked in a retry# that reached atomically#, until a commit
  ;; changes a TVar it read (BlockedOnSTM). blocked-on is the trec.
  ;; Set by (vhc runtime stm).
  (define status-blocked-on-stm 6)

  ;; Blocked in throwTo, until the target takes the exception
  ;; (BlockedOnMsgThrowTo). blocked-on is the throwto-msg. Set by
  ;; killThread# ((vhc runtime async)) when the thrower blocks.
  (define status-blocked-on-msg-throw-to 12)

  ;; Blocked in readMVar# (BlockedOnMVarRead).
  (define status-blocked-on-mvar-read 14)

  ;; Finished (ThreadComplete).
  (define status-finished 16)

  ;; Killed by an exception (ThreadKilled).
  (define status-died 17)

  ;;; The current thread

  ;; The running thread: at load, the main thread (id 1). A top-level
  ;; variable, like the update-list head (D38). Chez can't export a
  ;; variable that is set!, so the two procedures below read and write
  ;; it. Nothing else holds the main thread: M4 needs it collectable
  ;; when it is blocked and unreachable (§8.6).
  (define running (new-thread!))

  ;; Reads running.
  (define (current-thread) running)

  ;; For M4's scheduler and the tests.
  (define (set-current-thread! t) (set! running t))

  ;;; Primops

  (define (prim:myThreadId^) running)

  ;; Status, capability 0 (one capability), locked 1 for a forkOn#
  ;; thread (GHC's TSO_LOCKED).
  (define (prim:threadStatus^ t)
    (values (thread-status t) 0 (if (thread-locked? t) 1 0)))

  ;; Stores bv itself, not a copy (GHC's labelThread).
  (define (prim:labelThread^ t bv) (thread-label-set! t bv))

  ;; GHC gives (0, NULL) for no label: 0 is our filler.
  (define (prim:threadLabel^ t)
    (let ([label (thread-label t)])
      (if label (values 1 label) (values 0 0))))

  ;; The threads of the registry, newest first: a fresh vector
  ;; (Array#) each call. GHC's order is newest first until a
  ;; collection, then it depends on the generations.
  (define (prim:listThreads^)
    (disable-interrupts)
    (let ([ts (hashtable-keys registry)])
      (enable-interrupts)
      (vector-sort! (lambda (a b) (> (thread-id a) (thread-id b))) ts)
      ts))

  (define (prim:isCurrentThreadBound^) 0)

  (define (prim:noDuplicate^) (void))

  ;;; RTS entries
  ;;; base calls them by ccall (GHC.Internal.Conc.Sync). foreign-call
  ;;; finds them by name (Note [RTS dispatch] in (vhc runtime ffi)).

  ;; rts_getThreadId: the id.
  (define (rts:rts_getThreadId t) (thread-id t))

  ;; eq_thread: 1 if the same thread, else 0.
  (define (rts:eq_thread a b) (if (eq? a b) 1 0))

  ;; cmp_thread: 0 if the same thread, else -1 or 1 by id.
  (define (rts:cmp_thread a b)
    (cond
      [(eq? a b) 0]
      [(< (thread-id a) (thread-id b)) -1]
      [else 1]))

  ;;; Sparks
  ;;; There is no pool. par# and spark# do not force x.

  (define (prim:par^ x) 1)

  (define (prim:spark^ x) x)

  ;; Always empty. The second value is a filler: base reads it only
  ;; when the first is not 0.
  (define (prim:getSpark^) (values 0 0))

  (define (prim:numSparks^) 0)

  ;;; Allocation counter
  ;;; See the alloc-counter field.

  ;; Bytes allocated so far. It never goes down: (bytes-allocated)
  ;; alone is the heap size, and drops at each GC.
  (define (allocated) (+ (bytes-allocated) (bytes-deallocated)))

  ;; n as a signed 64-bit integer, as StgInt64 arithmetic wraps.
  (define (wrap-int64 n)
    (- (bitwise-and (+ n 9223372036854775808) 18446744073709551615)
       9223372036854775808))

  ;; The running thread: the field is an offset.
  (define (set-own-counter! c)
    (thread-alloc-counter-set! running (+ c (allocated))))

  (define (own-counter)
    (wrap-int64 (- (thread-alloc-counter running) (allocated))))

  (define (prim:setThreadAllocationCounter^ c) (set-own-counter! c))

  ;; Another thread holds the raw value. On the running thread this is
  ;; the self version (GHC's is off by up to a block there).
  (define (prim:setOtherThreadAllocationCounter^ c t)
    (if (eq? t running)
        (set-own-counter! c)
        (thread-alloc-counter-set! t c)))

  (define (rts:stg_getThreadAllocationCounterzh) (own-counter))

  ;; For sched's switch. t stops running: its field becomes the raw
  ;; bytes left.
  (define (save-alloc-counter! t)
    (thread-alloc-counter-set! t (- (thread-alloc-counter t) (allocated))))

  ;; t starts running: its field becomes an offset again.
  (define (load-alloc-counter! t)
    (thread-alloc-counter-set! t (+ (thread-alloc-counter t) (allocated))))

  (define (rts:stg_getOtherThreadAllocationCounterzh t)
    (if (eq? t running)
        (own-counter)
        (thread-alloc-counter t)))

  ;; rts_enableThreadAllocationLimit, rts_disableThreadAllocationLimit:
  ;; set or clear the flag of thread t. sched enforces the limit.
  (define (rts:rts_enableThreadAllocationLimit t)
    (thread-alloc-limit?-set! t #t))

  (define (rts:rts_disableThreadAllocationLimit t)
    (thread-alloc-limit?-set! t #f))

  ;; The main thread runs from the start, so its field is an offset:
  ;; seed it, so its first get is about 0 (GHC's alloc_limit is 0 at
  ;; creation).
  (thread-alloc-counter-set! running (allocated)))
