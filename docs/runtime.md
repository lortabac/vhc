# The runtime

The runtime is the `(vhc runtime …)` libraries under `vhc/runtime/`.
Generated code imports them, through the umbrella `(vhc runtime)`.
The checker runs `--no-types` on them
(spec §2.3, Scope).

## (vhc runtime): the umbrella

`vhc/runtime.sls` is the one library generated code imports: each
module starts with `(import (vhc runtime))` (spec §9.1). It
re-exports exception, thunk, apply, data, ffi, thread, sched, async,
control, cont, mvar, mutvar, stm, weak, stable, spt, rtsflags, stats,
rts, gc, callback, entry and every primops- library. Not prims (Chez
internals, for the runtime only), not version and not platform (the
C constants, generated under build/gen; see (vhc runtime platform)).
R6RS has no "export all", so its export list is written out:
`tests/unit/rt-umbrella.ss` checks that it is exactly the union of
the parts, and that every runtime file but prims and version is a
part. A new runtime export or library goes in there too.

It is a trusted library for the checker, like prims and exception:
never checked (a checked library can't re-export). Its signature
table, `checker/prims/vhc-runtime.scm`, has only the names the tools
use; in checked code the other names have no type (`docs/checker.md`,
D218). Keep the table in step with the exports:
`tests/unit/prims.ss` checks each name is one.

| Name | Type | Used by |
|---|---|---|
| `whnf` | `(a) -> any` | `vhc-run`'s printer: forces a value |
| `data->tag` | `(a) -> number` | the printer: picks the con |
| `force-field!` | `(a number) -> any` | the printer: reads a field |
| `force-car!`, `force-cdr!` | `(a) -> any` | the printer: walks a list |
| `value->number` | `(a) -> number` | the printer: a box's or an unlifted field's number |
| `reset-haskell-state!` | `() -> void` | `vhc-run`'s catcher: the tool rule (see (vhc runtime control)) |
| `re-raise-update!` | `(a b string) -> void` | `vhc-run`'s catcher, with stop `#f`: the thunks an uncaught exception left raise it again (and the head is cut to `#f`) |
| `display-exception-text` | `(a) -> (opt string)` | `vhc-run`'s catcher: `displayException`'s text, `#f` without `base` |

A tool imports a name with `(only (vhc runtime) NAME)`. It takes
exceptions from `(vhc runtime exception)`, which has its own table.
Runtime libraries must not import the umbrella: that is an import
cycle.

To read `library-exports` of a runtime library, load it first
(`(environment '(vhc runtime ffi))`): it raises on a library that is
not loaded.

## (vhc runtime prims)

`vhc/runtime/prims.sls` is the only place where the runtime uses Chez
internals (spec §8.8). It is a trusted library: the checker reads its
header and types the exports from `checker/prims/vhc-runtime-prims.scm`.
Keep the two in step. Exports are procedures or values, never macros.

| Export | What it does |
|---|---|
| `prims-variant` | `'internal` or `'portable` |
| `(arity-mask f)` | the arity mask of procedure `f`: bit n set if `f` takes n arguments. Same as `procedure-arity-mask`. From 60 parameters it is a bignum (a fixnum has 61 bits: 60 parameters give 2^60): test bits with `bitwise-bit-set?` |
| `(record-ref/unchecked r i)` | field `i` of record `r` |
| `(record-set!/unchecked r i v)` | sets field `i` of `r` to `v` |
| `(record-cas!/unchecked r i old new)` | if field `i` is `eq?` to `old`, sets it to `new`, gives `#t`; else `#f`. May fail spuriously on weak-memory machines: callers retry |
| `(make-pinned-bytevector n [fill])` | a bytevector the GC never moves. `n = 0` gives a fresh object, not the shared `#vu8()` |
| `(pinned-bytevector-address bv)` | the address of its data |
| `(pinned-bytevector? bv)` | `#t` if `bv` came from `make-pinned-bytevector` |
| `(bytevector-shrink! bv n)` | shrinks `bv` to `n` bytes in place, `n = 0` included: the same object, the same address. One unspecified value |
| `(run-in-empty-continuation thunk)` | calls `thunk` in an empty continuation: no frames of the caller under it. Never returns; a Chez error if `thunk` returns. Every scheduled thread starts here (sched) |
| `(current-stack-words)` | for the tests: the words of the current stack, from the link walk: the used part of the current segment is not counted. `#f` in the portable variant |
| `(stack-words-reach? n)` | for the tests: does the link walk reach `n` words? It stops there. `#f` in the portable variant |
| `(exact-stack-words)` | all the words of the current stack: a `call/1cc`, then the walk. For rare paths (the stack overflow report). `#f` in the portable variant |
| `(stack-walk limit marks)` | the link walk with marks (weak pairs (link . words): links an earlier walk saw, with the words from each down): three values, the words, the new marks when the sum is whole (it met a mark or the end; the top three links), else `#f` (it stopped at `limit`), and the links visited. `#f #f 0` in the portable variant |

Contracts:

- Unchecked means unchecked. In the internal variant a bad argument
  (not a procedure, not a record, bad index) is undefined behaviour.
- Record indices are flat: the parent's fields come first. In a child
  with parent fields `a b` and own field `c`, `c` is index 2.
- The portable record operations need a record that is not opaque,
  and the field must be mutable for set and CAS. They are calls, not
  inline code: don't use them inside a D109 window (§8.2). Use the
  record type's own accessors there.
- The internal CAS is Chez's `$record-cas!`, like `vector-cas!`: it
  may fail spuriously on weak-memory machines (not on x86_64), and has
  no memory ordering. Callers retry.
- The portable CAS disables interrupts. The checks run before the
  window: it finds the field's accessor and mutator first (an
  immutable field raises there, with interrupts on), then compares
  and sets in a window (Note [Interrupt windows] in (vhc runtime
  primops-bytearray)). It is correct with one capability only (M12
  revisits it, with memory ordering).
- The address of a pinned bytevector is valid while the bytevector is
  alive. Pinned bytevectors are Chez's immobile ones: their data is
  8-byte aligned, never 16 (the header is 8 bytes, objects are
  16-aligned).
- `pinned-bytevector?`: internal, the segment's space is Chez's
  immobile space (read at load from a probe bytevector, no magic
  number). Portable, a weak eq hashtable that `make-pinned-bytevector`
  fills, in an interrupt window (defensive: `eq-hashtable-set!` makes
  no interrupt check on 10.4.1, but Chez promises nothing; D275). M12
  adds a lock. Every pinned bytevector must come from
  `make-pinned-bytevector`.
- `bytevector-shrink!`: for `n > 0` it is `bytevector-truncate!`
  (checked at level 2: `n` past the length or negative raises). Chez's
  truncate can't reach length 0 (it returns the shared `#vu8()` and
  leaves `bv` alone), and base's bignum code shrinks to 0. So for 0 it
  checks that `bv` is mutable (as truncate does), then writes the
  header word in place: length times 8 plus 3 type bits,
  which keep their value. Internal: `$object-ref`/`$object-set!` at
  offset 1. Portable: `foreign-ref`/`foreign-set!` at the data address
  minus 8, with interrupts off. This is Chez layout knowledge: at load
  the library checks that 1- and 64-byte bytevectors have headers 9
  and 513, and if not, shrinking to 0 raises. Note [Shrink to 0] in
  prims.sls.
- `run-in-empty-continuation` (D271, Note [The empty continuation]
  in prims.sls). Internal: `call-in-continuation` of
  `$null-continuation`, so the thread sees no winders and no handler
  of the caller, and a raise it doesn't catch goes to
  `base-exception-handler`. Portable: a `call/cc` base taken at the
  first call, and `thunk` runs under a `with-exception-handler` that
  passes every raise to `base-exception-handler`, so raises go to the
  same place. The base holds the first caller's frames: `hs-main`'s
  in a program; in a tool, the tool thread's first suspension, held
  for the life of the process (no exact D103 reachability, no stack
  limit, D126). In a test process the first file that forks takes
  that role, under any `VHC_PORTABLE_RTS=1` test, not only an `rt-`
  one.
- The stack walk (Note [Stack words], D125, D270, D282). A stack is
  segments: the current one, and below it a chain of continuations
  from `$current-stack-link` along `$continuation-link` down to
  `$null-continuation` (a thread's base). The walk sums
  `$continuation-stack-clength`, the used words of each, with no
  allocation. The cost is per segment, a few ns each: a plain
  recursion of 10^6 frames has about 3800 segments (switches split
  the stack), and each live `catch#` or `atomically#` adds one (10^6
  nested `catch#`: about 9 ms). The used part of the
  current segment can't be read without a capture (the stack pointer
  is not a `ptr` field of the thread context), so
  `current-stack-words` and `stack-words-reach?` are short by at most
  one segment (Chez's default is about 8190 words; measured 3.7k short
  at 10^5 frames). `stack-words-reach?` stops at `n`.
  `stack-walk` also stops at a mark: the chain below a continuation
  object never changes while it is on the chain (Chez's `split`, when
  a continuation is returned into, keeps the sum), so on meeting the
  mark it adds the mark's words. A mark off the chain (the stack
  shrank) is never met, and the walk goes on to the end. sched keeps
  the top three links of a thread's last whole walk as its marks, so
  an expiry walks only the segments above the highest of them still
  on the chain: cheap for a stack that grows, or that pops and pushes
  a couple of segments on top (a short `catch#` in a loop); a stack
  that pops more than three and pushes again walks to the end once.
  No continuation attachments: Chez reuses an opportunistic
  one-shot's object with a new link, so a mark could be met with
  other words below it.
  `exact-stack-words` captures first, so it counts the top segment
  too. No walk counts Chez's one-shot headroom: each `call/1cc`
  keeps about 384 words in the segment it captures (spec §11).
  Portable: Chez has no documented way; the four give `#f` and `-K`
  is never checked (D126).

## (vhc runtime exception)

`vhc/runtime/exception.sls` holds the condition types the runtime
raises, and the one funnel for Haskell exceptions. It is trusted like
prims (`define-condition-type` is not in the checked subset): its
types are in `checker/prims/vhc-runtime-exception.scm`. It imports
thread (for the handler stack), so thread must never import it. It
uses nothing from prims, so it is the same in both variants.

| Export | What it does |
|---|---|
| `(make-haskell-exception payload)` | a `&haskell-exception` condition. Its parent is `&serious` |
| `(haskell-exception? c)` | is `c` one? |
| `(haskell-exception-payload c)` | its payload |
| `(raise-haskell-exception payload message)` | the funnel. With a `catch#` frame on the current thread: writes the frame's mask (1 stays 1, else 2; not for an STM frame), in one window with the read of the frame, then jumps to the innermost frame's escape with a `thrown` record (see (vhc runtime control)). The early write is GHC's `stg_raisezh`: no async exception can land at the old mask between `catch#`'s pop and `handle`'s own write (D278 (4)). GHC's `stg_raisezh` only touches the mask at a `CATCH_FRAME`, so STM frames get no write (D285). Mask frames are passed: the target is the innermost frame that is not one, and the landing's pop drops them (D302). With none: raises a compound condition, `&haskell-exception` with payload and `&message` with message. Never returns |
| `(raise-haskell-exception-in-window payload message)` | the funnel for a caller whose window is open already (disable count 1): nothing runs between the caller's last write and the escape. The `atomically#` and `catchRetry#` landings use it, so no async exception is delivered between the end of the transaction (or the level's abort) and the re-raise |
| `(take-landing-window!)` | the first form of every landing (`catch#`, `atomically#`, `catchRetry#`, `catchSTM#`): leaves the disable count at exactly 1. The funnel and `deliver-pending!` escape at 1, a retry, the re-run marker and a normal return come at 0. Small, so Chez inlines it at each call: no interrupt check comes before the disable, while the frame is not popped yet |
| `atomically-frame-tag`, `catch-stm-frame-tag`, `catch-retry-frame-tag` | the STM frame tags: what `atomically#`, `catchSTM#` and `catchRetry#` put in their frame's handler slot (GHC's `ATOMICALLY_FRAME`, `CATCH_STM_FRAME`, `CATCH_RETRY_FRAME`). Shared constants of a private sealed record (uid `vhc:stm-frame-tag`), so no handler is `eq?` to one. The checker's type is the opaque `stm-frame-tag` (D285) |
| `(stm-frame? frame)` | is the handler of `frame` (a `handler-frame`) an STM tag? |
| `stm-rerun-mark` | the re-run marker (a private sealed record, uid `vhc:stm-rerun`): sched's `restart-transaction!` and run 2's resume of a delivery (D290) pass it to the atomically frame's escape, and the landing runs the transaction again (GHC's `stg_atomically` closure, #5866). Here because sched sends it, stm tests it, and sched can't import stm (D288) |
| `(raise-base-exception name placeholder message)` | raises `base`'s value named `name` (a mangled symbol) when it is bound (`top-level-bound?`), else `placeholder`. Looked up at each raise |
| `(raise-non-termination)` | `<<loop>>`: `nonTermination`, placeholder `NonTermination`. thunk's `force-thunk` uses it |
| `(raise-div-zero)` | `divZeroException`, placeholder `divZero`, message "divide by zero". The primops' quot and rem use it |
| `(raise-overflow)` | `overflowException`, placeholder `overflow`, message "arithmetic overflow". `raiseOverflow#` uses it |
| `(raise-underflow)` | `underflowException`, placeholder `underflow`, message "arithmetic underflow". `raiseUnderflow#` uses it |
| `(raise-blocked-on-mvar)` | `blockedIndefinitelyOnMVar`, placeholder `BlockedIndefinitelyOnMVar`, message "thread blocked indefinitely in an MVar operation". Unused: the MVar primops block (D272), and gc throws the value to an unreachable blocked thread (D295) |
| `(raise-blocked-on-stm)` | `blockedIndefinitelyOnSTM`, placeholder `BlockedIndefinitelyOnSTM`, message "thread blocked indefinitely in an STM transaction". For a `retry#` outside a transaction (a retry that reaches `atomically#` waits, D287) |
| `(blocked-on-mvar-value)`, `(blocked-on-stm-value)`, `(non-termination-value)` | the payloads of the three, by name with their placeholders, looked up at each call. gc throws them to unreachable threads with `raise-in!` (D295) |
| `blocked-on-mvar-message`, `blocked-on-stm-message`, `non-termination-message` | values: the three messages, also used by the `raise-*` above |
| `(raise-nested-atomically)` | `nestedAtomically`, placeholder `NestedAtomically`, message "Control.Concurrent.STM.atomically was nested". For `atomically#` inside a transaction |
| `display-exception-name`, `some-exception-dict-name` | values: the mangled names of the class op `displayException` (its selector) and of the `Exception SomeException` dictionary. control's `display-exception-text` calls them |
| `flush-std-handles-name` | a value: the mangled name of `base`'s `flushStdHandles`. rts's `flush-std-handles!` runs it at exit |
| `run-io-name`, `run-non-io-name` | values: the mangled names of `base`'s `runIO` and `runNonIO` (`GHC.Internal.TopHandler`). callback runs a callback under them (D307) |
| `stack-overflow-name`, `allocation-limit-exceeded-name` | values: the mangled names of `stackOverflow` and `allocationLimitExceeded` (`GHC.Internal.IO.Exception`). The payloads of the runtime's own async exceptions (S02.T05, T06), thrown to the thread itself through sched's `raise-async-self!`: no raise helper |
| `run-finalizer-batch-name`, `run-handlers-ptr-name`, `no-matching-continuation-prompt-name` | values: the mangled names of `runFinalizerBatch` (`GHC.Internal.Weak.Finalize`), `runHandlersPtr` (`GHC.Internal.Conc.Signal`), `noMatchingContinuationPrompt` (`GHC.Internal.Control.Exception.Base`). Used by gc (D292) and rts's signal handler threads (D296); the third by cont's `control0#` (D300). Roots, so those stages don't touch the list |
| `runtime-roots` | a value: the 17 mangled names above, sorted, for the roots (D99, S05). In load order: the closure loads their modules in this order (D247 (2)). Every root needs a binder in the program's closure, so `tests/run/core/ghc-internal/` has a small module or binder for each |
| `(make-haskell-panic message)`, `(haskell-panic? c)`, `(haskell-panic-message c)` | `&haskell-panic`: parent `&serious`, a message string. Not a `&haskell-exception` |
| `(raise-haskell-panic message)` | raises `&haskell-panic` and `&message`. A plain Scheme `raise`: never looks at the frames, so `catch#` never catches it. Never returns |

The names `base` gives (Note [Mangled names] in `(vhc backend
names)`):

- `ghc-internal:GHC.Internal.Control.Exception.Base.nestedAtomically`,
  `…nonTermination`;
- `ghc-internal:GHC.Internal.Exception.Type.divZeroException`,
  `…overflowException`, `…underflowException`, and
  `…displayException`, `…$fExceptionSomeException`;
- `ghc-internal:GHC.Internal.IO.Exception.blockedIndefinitelyOnMVar`,
  `…blockedIndefinitelyOnSTM`;
- `ghc-internal:GHC.Internal.TopHandler.flushStdHandles`, `…runIO`,
  `…runNonIO`.

The messages are GHC's `Show` texts for the exception values.

They are literals here (the runtime can't import the backend);
`tests/unit/names.ss` checks them against `top-symbol`. The payload is
never forced: GHC does not force `raise#`'s argument either. With no
`base` loaded (the run fixtures), the placeholder symbols stay, so the
M2 fixtures print as before. The message is what `display-condition`
prints, e.g. `Exception: <<loop>>`, and what `vhc-run` prints after
`*** exception: ` when `base` is not loaded (with `base`, it prints
`displayException`'s text: see (vhc runtime control)).

A panic is not a Haskell exception. GHC's `barf` aborts the process
(Note [Compiler error functions] in GHC.Prim.Panic). Ours is a
Scheme condition one can `guard` from Scheme, but `catch#` lets it
through.

## (vhc runtime thunk)

`vhc/runtime/thunk.sls` holds the thunk records, `force-thunk` and the
update list (spec §8.2). It uses nothing from prims, so it is the same
in both variants. The checker checks it (`--no-types`).

A thunk is a record with fields `code` and `s1`, and slots for the
other free variables. `code` is the state:

| `code` | State | `s1` |
|---|---|---|
| a procedure | unevaluated | fv1 |
| a blackhole | evaluating | the update-list link |
| a `blackhole-waiters` record | evaluating, other threads wait | the update-list link |
| `#f` | evaluated | the value |
| a `frozen` record | frozen by an async exception: forcing it resumes it | the update-list link, kept |
| a `resumed` record | frozen, then resumed by a thread that runs it now | the resumer's update-list link |

Anything else is a Chez error (`force-thunk`, `thunk-state`).

The blackhole is the owner thread's own (`thread.sls`, one per
thread). `force-thunk` claims with `the-blackhole`, a top-level
variable that sched's switch sets to the running thread's blackhole
(a blackhole with owner `#f` while no thread runs). Chez can't export
a variable that is `set!`, so `current-blackhole` reads it. See Note
[Blackholes and waiters] in `thunk.sls`.

Exports:

| Export | What it does |
|---|---|
| `(thunk? x)` | is `x` a thunk? Inlined (`record?` on the parent) |
| `thunk-code`, `thunk-code-set!`, `thunk-s1`, `thunk-s1-set!` | the parent's fields |
| `(make-thunk1 code fv1)`, `thunk1?` | one free variable (or none: fv1 is `0`) |
| `(make-thunkK code fv1 … fvK)`, `thunkK?`, `thunkK-sJ`, `thunkK-sJ-set!` | K = 2…8 free variables, slot J = 2…K |
| `(make-thunkv code fv1 fvs)`, `thunkv?`, `thunkv-fvs`, `thunkv-fvs-set!` | more than 8: `fvs` is a vector of fv2…fvK |
| `(current-blackhole)` | the running thread's blackhole: what a claim writes |
| `(switch-blackhole! t)` | for sched's switch: `t`'s blackhole, or the no-thread one when `t` is `#f` |
| `(set-blackhole-hooks! block wake)` | sched sets the block and wake procedures at load (sched imports thunk, not the other way) |
| `(wake-thunk-waiters! q)` | wakes the waiters of `q`, newest first. For the update, control's re-raise update and the freeze |
| `(remove-from-blackhole-queue! t)` | GHC's `removeFromQueues` for `BlockedOnBlackHole`, for throwTo and sched's `block!` entry. Interrupts off |
| `frozen?`, `frozen-resume`, `frozen-dhead`, `frozen-stop`, `frozen-running`, `frozen-waiters` | the `frozen` record (below) |
| `(frozen-metacont rec)`, `(frozen-frames rec)` | the prompt frames and the handler frames (mask frames; a restart's `catch#` frames) of all of `rec`'s segments, top first. For the tests |
| `(freeze-update-list! head stop resume metacont frames)` | freezes the thunks from `head` down to `stop`: one `frozen` record per run (the run rule, below), each with one segment of `metacont` and `frames`. Gives the top one (`#f` when `head` is `stop`). Count 1. sched's `deliver-pending!` calls it |
| `resumed?`, `resumed-owner`, `resumed-rec`, `resumed-outer` | the `resumed` record (below) |
| `(retire-record! rec)` | ends `rec`'s run: `running := 'retired`, its waiters woken. Interrupts off. For control's re-raise update |
| `blackhole-waiters?`, `blackhole-waiters-blackhole`, `(blackhole-waiters-length q)` | the waiters record: the owner's blackhole, the number of waiters (tests) |
| `(force-thunk t)` | the value of thunk `t`. Runs the code once |
| `(whnf v)` | `(if (thunk? v) (force-thunk v) v)`. Not named `force`: that would clash with Chez's `force` in every importer |
| `(thunk-state t)` | `'unevaluated`, `'evaluating`, `'evaluated`, `'frozen` or `'resumed`. Raises on any other `code` |
| `(update-list-head)`, `(set-update-list-head! t)` | read and write the update-list head |
| `(window-open?)` | is `force-thunk` in a window? For the window test. Always `#f` in production |

The parent `thunk` is not sealed and never built directly. The
children are sealed. All are nongenerative, uid `vhc:thunk`,
`vhc:thunk1`, …, `vhc:thunkv`. Sizes: 32 32 48 48 64 64 80 80 bytes
for 1…8 free variables; a `thunkv` is 32 plus its vector.

The freeze (Note [Freezing] in `thunk.sls`; GHC's `raiseAsync`, which
turns each update frame into an `AP_STACK`): an async exception
gives every thunk from the head down to the handler frame's head one
shared `frozen` record (sealed, uid `vhc:frozen-2`). Its fields:
`resume`, a procedure that goes on in the continuation `K` taken at
the delivery (count 1); `dhead`, the top thunk; `stop`, the link
under the last one; `running`, `#f`, the resumer or `'retired`;
`waiters`, `#f` until the resume, then the queue of the threads that
wait for the record to retire; `segments`, the frames pushed inside
the run, one segment per delivery, top first. A segment is a pair
of the prompt frames above the delivery's target frame (D300) and
the mask frames above it (D302), both top first, in that delivery's
counts; a restart's segment holds the `catch#` and mask frames
pushed inside the run (D303). Every record of one delivery gets the
same segment (the resume keeps only the frames of its run);
`frozen-metacont` and `frozen-frames` give all the segments' frames,
for the tests. `s1` and the slots stay as
they are. A thunk whose code was a waiters record gets the
record too, and its waiters are woken in the same window: they force
again and find the record.

The resume (Note [Resuming]; GHC's `stg_AP_STACK` in
`rts/Apply.cmm`). Forcing a frozen thunk `t` whose record `rec` no
thread runs, in `force-slow`'s window (count 1):

1. `kf` := the forcer's continuation (`call/cc`);
2. `rec`'s `running` := me, `waiters` := a new queue holding my
   blackhole;
3. the thunks of the run above `t` (`dhead` along `s1` down to `t`)
   get my blackhole (D122). Their links stay;
4. `t`'s `code` := a `resumed` record (sealed, uid `vhc:resumed`:
   `kf`, `owner` me, `rec`, `outer` = `t`'s old link), `t`'s `s1` :=
   my head, head := `dhead`;
5. the run's prompt and mask frames, and a restart's `catch#`
   frames, come back on me as copies
   (`splice-frozen-run!`): the frames of `metacont` and `frames`
   whose head is a thunk from `dhead` down to `t` (the part that runs
   again). They are placed by counts, as a `control0#` resume's
   (thread's `splice-prompt-frames!` and `splice-handler-frames!`),
   one segment at a time, the bottom one first, each by its own
   counts; heads and masks are kept (D302);
6. call `rec`'s `resume`: `K` goes on in my thread, where the
   delivery was (sched's `deliver-pending!` returns `'resume`, and its
   caller retries or returns: the retry contract, Note [Delivery] in
   `(vhc runtime sched)`).

Nothing is done to the mask (D278 (5)): the region runs at the
resumer's mask, and a mask frame's exit inside it writes its saved
state on the resumer. No `catch#` frame of the old thread is live in
the region (D278 (2)).

`t`'s update (`update-slow`'s resumed arm) does the writes, then:
with no outer thunk left (`outer` is `rec`'s `stop`), `rec` retires
and `kf` gets the value. Else the outer thunks get a fresh `frozen`
record whose `resume` goes on right after this update (`call/cc`; it
keeps `rec`'s `stop`, and the frames of `rec`'s segments whose head
is still in its run), then `rec` retires and `kf` gets
the value. A later forcer of an outer thunk resumes the fresh record:
`t`'s value goes into the outer thunk's code in that forcer's thread,
and no work is done twice (D57).

While a thread runs `rec`, a forcer of `t` (resumed) or of an outer
thunk (frozen, `running` a thread) waits on `rec`'s queue with status
2, as on a blackhole, until the retire. The runner itself, or anyone
once the runner is dead, gets `<<loop>>`. An inner thunk has the
runner's blackhole: the usual rules. A record retires at the update
of its resumed thunk, at a delivery inside the region, or at a
re-raise through the resumed thunk. Each time every thunk of the run
gets a new `code` in the same window; a retired record seen through
`code` is a Chez error.

The run rule (a delivery to the resumer inside the region whose
handler frame is below `t`): the freeze's walk meets `t` (resumed by
me). The run ends there: `t` and the old record's outer thunks join
it, `t`'s `s1` := `outer`, and the old record retires. The old
record's segments, cut to the frames of the outer thunks, go under
the new record's own: those frames never came onto me, and they are
in the old thread's counts (GHC keeps them in the outer `AP_STACK`;
D302). The walk goes
on at `t`'s old link (my head before the resume) with a new record
whose `resume` forces `t`, then gives the value to `kf`: my frames
from before the resume live only in `kf`. So one delivery may make
several records; `freeze-update-list!` gives the top one. A handler
frame pushed inside the region freezes only the thunks above it; `t`
stays resumed.

### The code procedure

What codegen emits for a thunk site, here with 3 free variables
(Note [Thunks] in `(vhc backend codegen)`, spec D212):

```scheme
(define |U:M.f%t3|
  (lambda (%t x%1)
    (let ([y%4 (thunk3-s2 %t)] [z%7 (thunk3-s3 %t)])
      (thunk3-s2-set! %t 0)
      (thunk3-s3-set! %t 0)
      body)))
```

- Two parameters: the thunk and the value of slot 1. The thunk is
  `%t`, a codegen temporary. Slot 1 is the first free variable, under
  its own local name; with no free variable it is `%n`, and the
  allocation passes 0.
- The slots are the free variables in serial order (`x%1`, `y%4`,
  `z%7`). Each keeps its local name, so the body is the same code as
  anywhere else. A `thunkv` reads its vector into `%s`.
- Copy slots 2…K into locals, then clear them with the fixnum `0`,
  before any call. A literal immediate skips the write barrier; we
  use `0`.
- Never read or write `s1` (it is the link while the code runs) or
  `code`.
- `thunkv`: read `fvs`, clear it with one write, then read the vector.
  `thunk1`: nothing to clear.
- `body` gives a value in WHNF, never a thunk. `force-thunk` doesn't
  check.

Allocation is `(make-thunk3 code fv1 fv2 fv3)`. `letrec` back-patches
slots with `thunk-s1-set!`, `thunkK-sJ-set!` and, for a `thunkv`,
`vector-set!` on `thunkv-fvs`, before the first force (Note
[Recursive groups] in `(vhc backend codegen)`). A CAF is a thunk in a
top-level variable: `(define |U:M.x| (make-thunk1 |U:M.x%t0| 0))`,
after its code procedures. Forcing is always `whnf`.

### force-thunk and the windows

`force-thunk` on an unevaluated thunk:

1. read `code` again (inside the arm, after its interrupt check: see
   below); still a procedure: claim, `code := the-blackhole`. Not one
   any more (another thread got there): force again;
2. read fv1, link: `s1 := head`, `head := t`;
3. call `(code t fv1)`;
4. update: test `code` first. Still our blackhole: `head := s1` (the
   pop is by link), `s1 := v`, `code := #f`. Else `update-slow t v`,
   with nothing written: it reads `code` again in its own window. A
   waiters record that holds our blackhole: the same writes, and its
   waiters are woken inside that window (a wake after the enable could
   be lost to a delivery at the enable's check). A `resumed` record of
   ours: the writes, then the resumed update (above). Anything else is
   a Chez error, with nothing written.

On a blackhole (`force-slow`, which reads `code` again in a window):

- our own, or a waiters record that holds it: `&haskell-exception`
  `NonTermination` with message `<<loop>>`;
- one whose owner is `#f`, finished or died (an orphan: nobody will
  update it): `<<loop>>` too;
- another thread's: the first forcer puts a new `blackhole-waiters`
  record in `code` (D89). Each forcer pushes a waiter on it and blocks
  with status 2 (`BlockedOnBlackHole`); sched moves the owner to the
  front of the run queue (GHC's `promoteInRunQueue`). A woken forcer
  forces again: the value, the re-raise code, or a new block.

The waiters wake newest first, as GHC. Blocking with a caller's window
open, or with no current thread, is a Chez error.

Steps 1-2 and step 4 (from its read of `code` to the last write) are
the windows: no interrupt (and so no GC) can fire there. Only the write barrier's slow path may
call a C helper there; that is not an interrupt check. Chez puts the interrupt check of the call at
the start of the arm that claims, before the claim. Keep it so: no
call, no `if` with an arm that makes no call, no loop in a window.

The entry window starts at the read of `code` the claim acts on, not
at the claim (D277). The arm's check comes after the first read
(the one `cond` tests), so a claim on that read can act on a stale
value: a switch at the check, another thread claims and updates the
thunk, and we claim it again and run the body on the value. Hence the
second read, inside the arm. Both inner arms call, so their check
merges with the arm's own: no new check. The portable prims
record ops are calls, so the windows use the thunk accessors. See
Note [No interrupt check in the windows] in `thunk.sls`.

Two finer points (seen with the tracer and probes):

- a call to a leaf procedure (one with no check of its own) doesn't
  put a check in a window: its request moves up above the claim. What
  polls is the callee's own entry check;
- a conditional after the claim needs its own check only if some path
  through it reaches no later call. M12's CAS claim is such an `if`.

The rule stays "no call in a window": a callee can stop being a leaf.

The update's test is the second `if` allowed in a window. Its write
arm makes no call, but here that is fine. Every path through the arm
that claims makes the call `(code t fv1)`, so that arm has its own
check, before the claim. The request of the update's other arm (the
one that calls `update-slow`) moves up to that check. Chez may put a
check at the start of that arm, but it strips it as dominated
(`strip-redundant-overflow-and-trap`, D278 (3)). So no check sits
between the test and the last write. That arm closes the window first
and writes nothing. The test is before the writes, so a thunk that
needs `update-slow` stays on the list, untouched, until `update-slow`'s
window.

### The window test (D109)

`thunk.sls` has the constant `window-debug?`, `#f`. When it is `#t`,
bare `set!`s of `in-window?` bracket each window: `#t` before the
second read of `code`, `#f` after the link (or before forcing again),
`#t` right after the call returns (before the update's read of
`code`), `#f` after the last write or at the start of the arm that
calls `update-slow`. `(window-open?)` reads it. With `#f`, cp0 folds the
markers away: no cost.

`tests/unit/rt-window.ss` (both variants) reads `thunk.sls`, sets the
flag to `#t`, renames the library and compiles it in memory at level
2, like the build. Nothing goes to disk. Then it forces 10^6 thunks
with `(set-timer 1)`: the handler runs at every check, counts the
fires that see `(window-open?)`, and re-arms. It must count 0. The
timer is reset in a `dynamic-wind`.

A second section (D312) loads the runtime libraries it imports (15)
from source in a child, with the flag on and `quick-switch-ticks` 1,
and its handler calls the real `timer-expired!` at `-C0`, so threads
switch at almost every check while they force shared thunks, pass
`MVar`s and run STM transfers. It needs no guard: the switch-in hook
runs before the new slice starts (D313), so the hook takes no tick. A
few fires still land in a switch's return (collect requests); they
switch again, as in production. Before D313 this handler livelocked. Main busy-yields while it waits,
so the run queue is never empty and every slice stays 1 tick.

To show the test can fail, it builds five broken copies from the
same source: a call to a non-leaf procedure right after the claim, the
same call right after the pop, the CAS-shaped `if` after the claim,
the entry before D277 (one read, before the arm's check, the
marker from that read), and the call between the update's test and
the pop. Each trips on every claim. Some forces go
through `whnf`.

The race itself is tested on the real runtime in `rt-preempt.ss`: at
`-C0`, 4 threads force the same fresh thunks; every body must run
once and every value be right. A timing test: the old entry failed
it, but it is not kept as a broken copy.

The test sees a check only on a path it runs. M12's CAS failure arm
will need the test to drive it, or a trace. The first section has one
thread, so it never runs the entry's "another thread got it first" arm
nor the update's `update-slow` arm. The D312 section runs both in
practice (its sharers wait on blackholes), but no check counts them.
The test also
checks that the production source has the flag `#f`, that cp0 drops
the markers there, and that production `force-thunk` runs fine under
the timer.

`force-thunk` is never inlined into the caller (D77): the test
`rt-thunk.ss` checks it.

### The update-list head

The head is a top-level variable of the library: one capability (D38).
Chez can't export a variable that is `set!`, so it is read and written
with `update-list-head` and `set-update-list-head!`. `catch#` and
the tests use them.

A Haskell exception caught by `catch#` gets the re-raise update
(see (vhc runtime control)): each thunk it escaped from raises it
again when forced, and the head goes back to the frame's.

A Scheme-level raise (a Chez error, a panic, or a Haskell exception
with no `catch#` frame) leaves the thunks it crosses blackholed, with
their links, and forcing one again says `<<loop>>` (unless a tool
does the re-raise update, as `vhc-run` does for a Haskell
exception). The pop is by
link (`head := t.s1`), so:

- a raise caught inside an enclosing thunk is healed when that thunk
  updates: the head goes back to the right value. The inner thunk stays
  blackholed, with a dangling link;
- a raise caught outside every thunk leaves the head at the thunk
  that raised. Code that catches there must restore the head itself
  (the tool rule, in (vhc runtime control): `reset-haskell-state!`).

## (vhc runtime apply)

`vhc/runtime/apply.sls` applies unknown functions and builds their
PAPs (spec §8.5). It imports prims (for `arity-mask`) and thunk (for
an error message). The source is the same in both variants. The
checker checks it (`--no-types`).

| Export | What it does |
|---|---|
| `(apply1 f a1)` … `(apply4 f a1 … a4)` | apply `f` to 1…4 arguments |
| `(apply-fn f a …)` | the same for any count. Codegen uses it from 5 arguments |

`f` must be a procedure in WHNF. Lowering writes the `eval` out
(D123), so `apply` never forces `f`. Then, with N arguments:

- exact (the mask has bit N): the call, in tail position;
- fewer: a PAP, a procedure whose mask is exactly 2^(arity - N).
  Calling it with the rest calls `f` with all the arguments;
- more: `f` gets its arity's worth, and the result is applied to the
  rest the same way. The result is WHNF (D123): no force.

A dummy argument (D29) counts like any other: `(apply1 io 0)` runs an
`IO` action.

Errors (Chez `error`, not Haskell exceptions: they are compiler bugs):

- `f` not a procedure: "not a function". A thunk gets its own message;
- arity 0 (mask 1, `(lambda () …)`), mask 0, or a rest lambda in the
  slow path: "not a Haskell function value";
- `apply-fn` with no args: "no arguments". Codegen never applies to
  nothing.

The fast path of `applyN` is `procedure?`, `arity-mask`, then
`(fxbit-set? m N)` when the mask is a fixnum. The rest is out of line.

PAPs:

- up to 4 captured arguments and up to 8 parameters in all: a plain
  lambda from a table, `(lambda (b1 … br) (f a1 … an b1 … br))`;
- else an arity wrapper procedure (mask 2^r) around a rest lambda that
  calls `apply` again. Slower, rare. Still a procedure: no record
  wrapper (D182). Called directly with a wrong count, Chez raises;
- a PAP of a PAP is a nested closure. GHC flattens it; we don't. The
  depth is bounded by the arity;
- PAPs of known functions are lambdas that codegen writes itself. The
  runtime builds PAPs only for unknown calls.

A function value has a one-bit mask (Note [One-bit masks] in
`apply.sls`). A mask with several bits (a `case-lambda`) goes through
when it has bit N, else it is treated as its smallest arity. Codegen
never makes one.

`rt-apply.ss` prints whether cp0 inlines `apply1` into the caller. It
doesn't, at levels 2 and 3 (S2 may revisit).

## (vhc runtime data)

`vhc/runtime/data.sls` holds the constructor record types, the tag
tables, `dataToTag#`, field write-back (spec §8.1, §8.2) and
`value->number` for `vhc-run`'s printer (D219). It
imports prims (record ops) and thunk. The source is the same in both
variants. The checker checks it (`--no-types`).

| Export | What it does |
|---|---|
| `(make-con-rtd uid name nfields)` | the rtd of a constructor with `nfields` fields. `uid` is the interface's string (D102), `name` a symbol for printing |
| `(register-tag-table! name entries)` | registers a data type's tags. `entries` is a list of `(key . tag)`, `key` the tag itself (nullary) or the rtd |
| `(data->tag x)` | the 0-based tag of `x`. Forces `x` first |
| `(force-field! r i)` | field `i` of `r` in WHNF, written back if it was a thunk |
| `(force-car! p)`, `(force-cdr! p)` | the same on a pair |
| `(value->number x)` | `x` if it is a number, else an error. For `vhc-run`'s printer: it is checked code and sees values as `any` |

Representation (§8.1):

- a nullary constructor is its tag, a fixnum;
- a constructor with fields is a record of an rtd from `make-con-rtd`;
- lists are pairs and `'()`. `(:)` and `[]` never get an rtd or a
  table.

### Record types

`make-con-rtd` calls `make-record-type-descriptor` with the uid
symbol: nongenerative, sealed, not opaque, no parent, `nfields`
anonymous mutable fields, no tag field. Sizes: 16 32 32 48 bytes for
1…4 fields.

- The same uid gives the same (`eq?`) rtd, also across loads and
  recompiles. `name` is ignored after the first call.
- A new hash in the uid gives a new rtd.
- The same uid with another layout raises: Chez checks the field
  count, mutability, sealedness and field names. `make-con-rtd` says
  "record type exists with another layout", and keeps Chez's own
  text (what differs) in the irritants. Loading an object that
  quotes such an rtd raises "incompatible record type" too. So it is
  never silent.
- So `make-con-rtd` must be the only maker of these rtds: one maker,
  one layout.
- Nongenerative rtds are never collected.

### Tags

Tags are 0-based (Core TAG − 1): what codegen puts in a nullary
constructor's fixnum. One runtime-wide strong `eq?` hashtable maps rtd
to tag. `register-tag-table!` fills it:

- the tags of n entries are exactly 0…n−1, in any order. This catches
  a table left 1-based;
- a fixnum key must equal its tag, and stores nothing;
- an rtd key (sealed, no parent) is stored. A reload overwrites it, so
  a reordered type gets its new tags;
- a tag or an rtd twice, a bad key or a negative tag raise. The checks
  run first: a bad table stores nothing;
- an empty list (an empty data type) is fine. `List` never has one.

`data->tag` forces its argument (GHC does too), then: a fixnum is
itself, `'()` is 0, a pair is 1, a record is its registered tag.
Anything else gives 0, as GHC: it is a box's payload (a flonum, a
bignum, a bytevector, a thread, a Weak#...), and a box type has one
constructor. Two cases stay internal errors: a constructor record
with no table, and a procedure (never a box payload). A constructor
record is told by its rtd's uid, which has a `%` (`RTD%HASH`, Note
[Record uids] in `(vhc backend iface)`); the runtime's own record
types have `vhc:NAME` uids, with no `%`. The uid works on an rtd
from a compiled module, which comes from the `.so` as a fasl
constant: that process never calls `make-con-rtd`. It serves
`dataToTag#`, `dataToTagSmall#` and `dataToTagLarge#`:
`prim:dataToTagSmall^` and `prim:dataToTagLarge^` in primops-misc are
aliases of it.

`tagToEnum#` has no export: it is the identity, and lowering drops it.
An out-of-range tag is undefined, as in GHC.

A box type (`Int`, `Char`, `Word`…: one constructor, class `box`)
should not reach `data->tag`: its value is the payload itself.
Lowering (S03, `box-con?`) turns `dataToTag#` on a type whose one
constructor is a box into the literal `0` after an `eval`. Only
`GHC.Internal.PrimopWrappers`' wrappers can still pass one: a fixnum
payload (`Int`, `Char`) then gives the fixnum, any other gives 0.

- Any other one-constructor type is a record, or a fixnum when it is
  nullary. It goes to `data->tag`, so it needs its tag table too.
- Tags are 1-based in the interface and 0-based in
  `register-tag-table!`: codegen subtracts 1. A forgotten −1 fails
  loudly, since the table check wants exactly 0…n−1.
- A constructor whose fields are all zero-width has repr `tag` in the
  interface: it is a fixnum, like a nullary one. Codegen reads the
  interface repr, not whether the constructor has fields.

### Write-back

`force-field!` reads the field. If it holds a thunk, it forces it,
stores the value back in the field and returns it. This is the §8.2
write-back.

- An evaluated thunk is written back too.
- A non-thunk is never stored again: no write barrier.
- If the force raises, nothing is stored.
- The value is stored as it comes. It is not checked: a thunk's value
  is in WHNF (D123). A lazy field inside the value is not forced.
- The store comes after `force-thunk` returned, outside the D109
  windows. An interrupt before the store leaves an evaluated thunk in
  the field: still valid. Doing it twice stores the same value.

In the portable variant `force-field!` goes through the prims record
ops: slow (they build accessors), but it is only for show, tests and
the REPL.

### What codegen emits

Generated code doesn't call `force-field!` and doesn't use the prims
record ops (spec D213, Note [Data] in `(vhc backend codegen)`). Each
module is `(import (vhc runtime))` then one `let-syntax` around the
rest. Its macro `%rtd` calls `make-con-rtd` while Chez expands the
module, so the rtd lands in the code as a quoted constant. The fasl
loader interns it by uid (D102). Then the documented record ops on the
constant are inline in both variants (cp0 makes `$object-ref`,
`$object-set!` and `$record`; at level 2 the accessors keep their type
check):

```scheme
(let-syntax ([%rtd (lambda (x) …)])          ; once per module
  …
  ((record-constructor (%rtd UID NAME 2)) a b)          ; allocation
  (let ([%r (record-rtd v)])                            ; case dispatch
    (cond [(eq? %r (%rtd UID NAME 2)) …] …))
  ((record-mutator (%rtd UID NAME 2) i) r v)            ; letrec or load patch
  (let ([x ((record-accessor (%rtd UID NAME 2) i) r)])  ; field read
    …
    (if (thunk? x)                                      ; its forcing eval
        (let ([%w (force-thunk x)]) ((record-mutator (%rtd UID NAME 2) i) r %w) %w)
        x)))
```

`(%rtd UID NAME N)` expands to the rtd object: UID is the con's
record uid, NAME its `U:M.C%rtd` symbol, N the field count. A strict
field is a plain read. The lazy-field pattern is not at the read in
the `case` alternative: it is at the forcing `eval` of the field's
binder, in the same procedure (spec D212 (6)), so a field the
alternative doesn't use is not forced. Codegen makes every force in
one place, `force-datum`. For a pair it is the same with `car` and
`set-car!` (or `cdr`). The defining module also has `(define
|U:M.C%rtd| (%rtd …))`, for tools, the REPL and tests; generated code
never reads it. `rt-data.ss` checks that cp0 inlines the three ops at
levels 2 and 3, and prints whether `force-field!` is inlined into a
caller (it isn't).

Tag tables: the defining module registers one per data type with at
least one record constructor: `(register-tag-table! 'U:M.T (list
(cons (%rtd …) 0) (cons 1 1) …))`, every constructor in tag order. A
type of nullary constructors only needs none.

## (vhc runtime primops-int)

`vhc/runtime/primops-int.sls` holds the integer primops (spec §8.3):
`Int#`, `Word#`, `Char#`, `Int64#`, `Word64#`, the narrowings, the
carry and double-word ops and the bit ops, 135 in all. It imports
only exception. The source is the same in both variants. The
checker checks it (`--no-types`).

### Names

One exported procedure per primop. Its name is `prim:` then the occ,
with each `#` written `^`:

| Occ | Procedure |
|---|---|
| `+#` | `prim:+^` |
| `/=##` | `prim:/=^^` |
| `quotRemInt8#` | `prim:quotRemInt8^` |

`#` can't be in an r6rs identifier, `^` can, and no occ has one.
`(primop-symbol occ)` in `(vhc backend names)` makes the name and
`decode-primop` reads it back: codegen calls them, it doesn't copy
the rule. See Note [Primop names] there.

### The contract

This holds for every primop library.

- `State#` is erased. A procedure takes only the args whose rep is
  not `zero` (`State#`, `(# #)`): codegen drops those. So
  `newByteArray# n s` is `(prim:newByteArray^ n)`, and
  `writeCharArray#` takes 3 args. Without a `zero` arg it takes
  exactly the table's arity.
- An unboxed tuple result is `(values …)` of its non-zero parts.
  `newByteArray#` and `readCharArray#` give one value.
  `quotRemInt#` and `quotRemWord#` give two, `timesInt2#` three.
- A result with no non-zero part (`State#`, `(# State# #)`, a write)
  is exactly one unspecified value, never zero values. Codegen never
  reads it: it puts its dummy there. One value keeps a stray `let`
  binding safe.
- Arguments are in the representation below. They are never checked:
  a bad one is undefined (at level 2 it usually raises a Chez error).
- Comparisons give the fixnum `0` or `1`.

| Type | Value |
|---|---|
| `Int#`, `Int64#` | an exact integer in [−2^63, 2^63) |
| `Word#`, `Word64#` | an exact integer in [0, 2^64) |
| `Char#` | a fixnum, the code point (but see `chr#` below) |

Chez makes a value a fixnum whenever it fits. The arithmetic is
generic `+`, `-`, `*`, then a wrap that is one `fixnum?` test on the
fast path (Note [Wrapping]). `fx+/wraparound` is no use: it wraps at
61 bits. The narrowings take the low 8, 16 or 32 bits, sign-extended
for `narrowNInt#`. `Int64#` ops are aliases of the `Int#` ones, and
`Word64#` of `Word#`.

### Carry and double-word

The results come in GHC's order:

| Primop | Values |
|---|---|
| `addIntC#`, `subIntC#` | (sum, carry) |
| `addWordC#`, `subWordC#` | (low, carry) |
| `plusWord2#`, `timesWord2#` | (hi, lo) |
| `timesInt2#` | (needed, hi, lo) |
| `quotRemWord2# hi lo d` | (q, r) |

- Carries are exactly 0 or 1. For `subWordC#` it is the borrow.
  `timesInt2#`'s `needed` is 1 when the product does not fit in an
  `Int#`.
- `timesInt2#`'s `hi` is the high 64 bits of the 128-bit product,
  signed. Its `lo` is the low 64 bits read as signed too: an `Int#`.
- `mulIntMayOflo#` is 0 when the product fits. Else it gives what
  x86-64 GHC gives (`imulMayOflo`): `(lo >> 63) − hi`, with `lo` and
  `hi` as in `timesInt2#`. So (2^62, 4) gives −1 and (minBound, 2)
  gives 1. GHC allows false positives (nonzero when it fits); we
  give none.

They have a fast path: a fixnum result, or hi = 0 for
`quotRemWord2#`. Small `Integer` `+`, `-`
and `*` go through `addIntC#`, `subIntC#` and `timesInt2#`, so that
path matters. The bignum backend's loops use the `Word#` ones on
64-bit limbs. Most limbs are above 2^60, so they are Chez bignums,
and each op allocates 1 to 3 bignums. That cost comes from the
representation (§8.3), not from these bodies.

### Bit ops

`popCnt`, `clz`, `ctz`, `pdep`, `pext` (8, 16, 32, 64 and plain),
`byteSwap` (16, 32, 64, plain) and `bitReverse` (8, 16, 32, 64,
plain).

- The N-bit ops read only the low N bits of their `Word#`. `pdep`
  and `pext` read only the low N bits of both args.
- `clz` and `ctz` of 0 give N.
- The 64 forms are aliases of the plain ones.
- `pdep` and `pext` are a loop over the N bits, like GHC's C
  fallback (`hs_pdep`, `hs_pext`). They are cold: base uses them only
  in its wrappers.

### Undefined cases

GHC leaves these undefined. We pick one answer (Note [Undefined
primops]):

| Case | GHC | Ours |
|---|---|---|
| quot or rem by 0 (§11, D225) | undefined; native code traps (SIGFPE) | raises `&haskell-exception`, payload `divZero`, message "divide by zero" |
| `minBound` quot or rem −1 | undefined; `idiv` traps | wraps: quot gives `minBound`, rem gives 0 |
| shift count < 0 or ≥ 64 | undefined; the NCG masks the count, constant folding gives 0 | 0, for L, RL and RA alike |
| `chr#` of a bad code point | undefined | the number itself. After that the `Char#` comparisons are signed (GHC compares unsigned), and the value may not be a fixnum. Later uses are undefined |
| `quotRemWord2#` with d = 0 | undefined; x86 `div` traps | raises `divZero`, as quot by 0 |
| `quotRemWord2# hi lo d` with hi ≥ d | undefined; `div` traps (the quotient overflows) | the quotient wraps to its low 64 bits, the remainder is exact |
| `byteSwap16/32#`, `bitReverse8/16/32#`: the bits above N | undefined; the NCG really leaves garbage there for `bitReverse16#` | 0 |

### Inlining

Most bodies are small and use only Chez primitives and constants, so
Chez inlines them into an importer. A call to a helper (even one in
the same library) stops it, so the wrap is written out in each
procedure. Aliases inline too. The inlined code keeps the runtime's
build level (2 with the Makefile), so it is `#2%+` even in level 3
code.

`rt-primops.ss` checks a hot set at levels 2 and 3: `+# -# *#`,
`andI# orI# xorI# notI#`, and the six comparisons of `Int#`, `Word#`
and `Char#`. It prints the ones that stay calls: quot, rem and
quotRem (they call `raise-div-zero`), `uncheckedIShiftL#`,
`uncheckedIShiftRL#` and their 64 versions (too big). The hot set
also has `popCnt# clz# ctz#`: `Bits` on `Int`, `Word` and `Natural`
uses them, and `clz#` is in bignum code. The carry and double-word
ops stay calls: with the fixnum fast path their bodies are over
Chez's inlining limit (cp0 score, D222). A body without the fast
path does inline, but `logand` with the bignum mask then costs more
than the call on fixnums. `byteSwap32#`, the 64-bit swap and
`pdep`/`pext` stay calls too. Codegen
open-codes nothing (S04.T05): it calls `prim:OCC`, and Chez inlines
it through the umbrella `(vhc runtime)` into the module's code. A
probe at level 3: `==#` of `+#` is one inline `+`, the wrap and an
`if`.

### Tests

- `tests/unit/rt-primops-oracle.ss` compares us with GHC. It builds
  `tests/run/oracle/Oracle.hs` with `$(GHC) -O0 -package-env -`, all
  output under `build/oracle` (`-outputdir`, `-tmpdir`), runs it, and
  calls our procedure on each line's arguments. A line is
  `OCC<TAB>args…<TAB>=<TAB>results…`; integers and chars are decimal.
  Inputs are the edges (bounds, ±1, 0, 2^31, 2^60±1, 2^63…), pairs of
  them for binary ops, shift counts in [0, 64). Products at the edge
  of 64 bits for the carry ops, `quotRemWord2#` with hi just below d,
  bit inputs with garbage above 8, 16 and 32 bits, and full and
  sparse masks for `pdep`/`pext`. The undefined cases are left out.
  The GHC side narrows the results of `byteSwap16/32#` and
  `bitReverse8/16/32#` to N bits, since GHC leaves the bits above N
  undefined. It checks every occ is an export and every export is
  in the output. The `Float#` libm ops may be 1 ulp off GHC's; the
  test prints how many lines were (see primops-float). Without GHC
  it prints `rt-primops-oracle: skipped (no GHC: …)` and compares
  nothing; with a GHC other than 9.14.1 it skips too, with its
  version. GHC's own up-to-date check makes the second pass cheap.
- `tests/unit/rt-primops.ss`: the undefined cases, canonical results
  (carries are 0 or 1), quotRem values, `mulIntMayOflo#` is 0 iff the
  product fits, GHC's values for a few carry ops (pinned for when GHC
  is missing), the inlining check.
- `tests/unit/primops-contract.ss` (not rt-, it needs the backend):
  only the `prim:` exports of each library are checked (`rts:`
  entries and helpers are skipped). Each one is a table primop, its
  arity is the number of non-zero args, its result count the number
  of non-zero parts (at least 1), and the list of exports. A primop
  with a rep-polymorphic result (`raise#`…) must raise a
  `&haskell-exception` instead. Sample args: 1 for the integer
  reps, 1.0 for `Double#` and `Float#`, a 64-byte bytevector for
  `unlifted` (a 64-element vector for the `Array#` families), the
  address of a pinned 64-byte buffer for `addr`, 0 for a lifted or
  levity-polymorphic arg. Some primops need a given kind of object:
  the test has its own args for them (a thread, an MVar, a box, a
  TVar, a weak, a stable pointer, a prompt tag, an fd of
  `/dev/null`, ...).

A new primop library adds a section to `Oracle.hs`, a token kind if
its values are not integers (in `token->value` and `value->token`),
and its name to the `libraries` lists of the oracle and contract
tests.

## (vhc runtime primops-narrow)

`vhc/runtime/primops-narrow.sls` holds the `Int8#`, `Int16#`,
`Int32#`, `Word8#`, `Word16#` and `Word32#` primops: 19 per `IntN#`
and 21 per `WordN#`, 120 in all. Names, the contract and the tests
are as for primops-int above. It imports only exception, and the
source is the same in both variants.

| Type | Value |
|---|---|
| `IntN#` | a fixnum in [−2^(N−1), 2^(N−1)), sign-extended |
| `WordN#` | a fixnum in [0, 2^N), zero-extended |

Each value has one form, and every result is made so
(Note [Narrow values]). For `IntN#`: take the low N bits, then
subtract 2^N when they are ≥ 2^(N−1). The arithmetic is fx: `fx+` and
`fx-` can't overflow on these values. The 32-bit products and left
shifts can, so they use `fx*/wraparound` and `fxsll/wraparound` (only
the low 32 bits are kept). `intToIntN#` and `wordToWordN#` use generic
`logand`, since an `Int#` or `Word#` can be a bignum.

Undefined cases: as for `Int#`, at width N. quot or rem by 0 raises
divZero, `minBound` quot −1 gives `minBound` (rem gives 0), and a shift
count < 0 or ≥ N gives 0 (GHC's constant folding uses the width of the
type). See Note [Undefined narrow primops].

Inlining: the hot set of `rt-primops.ss` also has the add and sub of
every width (`plusInt8#`, `subWord32#`, …). The ones that stay calls
are quot, rem and quotRem, and `uncheckedShiftLIntN#` and
`uncheckedShiftRLIntN#`.

The oracle inputs are the edges of N bits: both bounds, 2^(N−1) and
their neighbours, one mixed-bit word, pairs of them for binary ops,
and shift counts in [0, N), some mid-range. `intToIntN#` and `wordToWordN#` get the `Int#` and `Word#`
inputs, which hold 2^(N−1) and 2^N for each N. `Oracle.hs` runs each
op through `intToIntN#`/`intNToInt#` (or the word ones), so it reuses
the `Int#` and `Word#` helpers.

## (vhc runtime primops-float)

`vhc/runtime/primops-float.sls` holds the `Double#` and `Float#`
primops and the conversions from `Int#` and `Word#`: 38 for
`Double#`, 37 for `Float#`, 4 conversions and 8 fma ops, 87 in all.
It also has 4 RTS entries (below). Names, the contract and the tests
are as for primops-int above. It imports `(chezscheme)` and
`foreign-call` from ffi (for libm), and the source is the same in
both variants.

| Type | Value |
|---|---|
| `Double#` | a flonum |
| `Float#` | a flonum that holds a binary32 value: `(fl= x (flsingle x))`, or NaN |

- Comparisons are `fl=`, `fl<`, … and give 0 or 1. NaN compares
  false, but `/=##` and `neFloat#` give 1, as in IEEE and GHC.
- `negateDouble#` is `(fl- x)`, so it keeps −0.0. `fabsDouble#` is
  `flabs`.
- A `Float#` op is the `Double#` op, then `flsingle`. For + − × ÷ and
  sqrt that is exact: 53 ≥ 2·24 + 2, so rounding twice does no harm.
  negate, fabs and the comparisons need no `flsingle`, so they are
  aliases of the `Double#` ones. `float2Double#` is the identity,
  `double2Float#` is `flsingle`.
- `int2Double#` and `word2Double#` are `fixnum->flonum` or `inexact`.
  Both round right.
- `int2Float#` and `word2Float#` can't be `(flsingle (inexact x))`:
  that rounds twice. 2^60+2^36+1 would give 2^60, but GHC gives
  2^60+2^37. Up to 2^53 the double is exact, so one `flsingle` is
  fine. Above, x is cut to 53 bits by hand with a sticky bit, then
  `flsingle` rounds once (Note [Float#]).
- `double2Int#` and `float2Int#` truncate: `flonum->fixnum` below
  2^60, else `exact` (the value is already an integer).

### Transcendentals

- `Double#`: `exp log sin cos tan asin acos atan` are Chez's `flexp`,
  `fllog`, … (inline calls into libm). `sinh cosh tanh asinh acosh
  atanh expm1 log1p` call libm through `foreign-call`, so they are
  looked up at their first call, as a `ccall` is: that call needs
  `eval` (the compiler), and a missing symbol is a Chez error, not a
  Haskell exception. Chez has no `fl`
  version of them, its generic `acosh`/`atanh` give complex numbers
  out of their domain, and its `log1p` is not libm's. `**##` is `flexpt`
  (libm's `pow`: `(flexpt +nan.0 0.0)` is 1.0). GHC calls the same
  glibc functions, so the results are the same bits.
- `Float#`: the double function, then `flsingle`. GHC calls glibc's
  float functions (`expf`, `sinf`, …). Some of those are not correctly
  rounded, so ours (one rounding of a result within 1 ulp) can differ
  by 1 ulp. Measured with glibc 2.42 over 44M binary32 inputs: `sin`
  0.69%, `cos` 0.66%, `log` 0.01%, `exp` 0.004% of inputs, always 1
  ulp; the other 12 never differ (glibc uses correctly rounded code
  for them). `powerFloat#` differs on about 0.06% of random pairs.
  Ours is the more accurate one. The oracle allows 1 ulp for these 17
  ops (below).

### Min and max

`(if (fl< a b) a b)` and `(if (fl> a b) a b)`: GHC's x86 code at -O0
(`minsd`/`maxsd`). primops.txt leaves the result unspecified for NaN
or equal args. Here, with a NaN in either arg, or with 0.0 against
−0.0, the second arg comes back (Note [Min and max]). With -O GHC may
swap the args. The `Float#` ones are aliases.

### Decode

As `rts/StgPrimFloat.c`, from the raw bits: x = sign · mantissa ·
2^exp. A normal mantissa gets its hidden bit (exp = field − 1075, or
− 150 for `Float#`). A denormal one is shifted up until that bit is
set, and exp goes down by the shift. NaN and inf go through the same
rule (+inf is (2^52, 972)).

| Primop | Returns |
|---|---|
| `decodeDouble_2Int#` | `(values sign hi lo exp)`: sign ±1, the mantissa's high and low 32 bits |
| `decodeDouble_Int64#` | `(values mantissa exp)`, the mantissa signed |
| `decodeFloat_Int#` | `(values mantissa exp)`, the mantissa signed |

Zero gives mantissa 0 and exp 0.

### Casts

Through a bytevector, native byte order: `ieee-double`/`u64` and
`ieee-single`/`u32`. `castDoubleToWord64#` may give a bignum, the
canonical `Word64#`. A double sNaN keeps its bits. A float sNaN does
not (see below).

### FMA

`fmadd x y z` is x·y+z with one rounding. GHC's C fallback (-O0, no
`-mfma`) computes the other three as `fma(x, y, −z)`, `fma(−x, y, z)`
and `fma(−x, y, −z)`, and so do we, so the signs of zero results
match. The finite case is done in exact rationals: `inexact` rounds
to a double, `exact->single` (a local helper) to binary32. Going
through a double would round twice for `Float#`. A zero sum takes the
IEEE sign rule; an inf or NaN arg gives `(fl+ (fl* x y) z)`, or `z`
when only `z` is not finite. Ratnums make these slow (hundreds of
ns), but `base` doesn't use them.

### RTS entries

C functions that `base` calls by `ccall unsafe`. They live here, with
the float code (Note [RTS names]); the tests check only `prim:` names
against the primop table.

| RTS entry | C type | Returns |
|---|---|---|
| `(rts:rintDouble x)` | `double (double)` | x rounded to an integer, ties to even. \|x\| ≤ 0.5 gives +0.0, even −0.0 and −0.5 (GHC's C doesn't care about −0.0 there) |
| `(rts:rintFloat x)` | `float (float)` | the same: an alias |
| `(rts:__int_encodeDouble j e)` | `double (I_, I_)` | j · 2^e: `(double)\|j\|`, then `ldexp`, then the sign. Two roundings, as GHC |
| `(rts:__word_encodeDouble j e)` | `double (W_, I_)` | the same, with no sign |

`rintDouble` and `rintFloat` come from ghc-internal's
`cbits/primFloat.c` (`RealFracMethods`), the encodes from
`rts/StgPrimFloat.c` (`integerEncodeDouble#`, and `Float` through
`double2Float#`). Compiled code reaches them through the `rts:`
dispatch in `foreign-call` (Note [RTS dispatch] in ffi.sls).

### Undefined cases

Note [Undefined float primops]:

| Case | GHC | Ours |
|---|---|---|
| `double2Int#`/`float2Int#` of NaN, ±inf, or out of [−2^63, 2^63) | undefined; x86_64 `cvttsd2si` gives `minBound` | `minBound` (aarch64 would saturate) |
| NaN sign and payload | not promised | not promised: `(fl/ 0.0 0.0)` is `FFF8…`, `+nan.0` is `7FF8…` |
| `decodeDouble_2Int#` of ±0.0 | the sign word is never written: garbage | `(values 1 0 0 0)` |
| `__int_encodeDouble` of `minBound` | signed overflow in C's abs; the compiled RTS gives a positive result: (minBound, 0) is +2^63 | the same positive result |
| a binary32 signalling NaN | `castFloatToWord32#` gives the bits back | it turns quiet (bit 22 set) when it becomes a flonum: 7f800001 comes back as 7fc00001. `writeFloatArray#` too |
| min/max of NaN or equal args | unspecified | the second arg (see above) |

### Inlining

The hot set of `rt-primops.ss` also has the six comparisons of each
type, `+## -## *## /##` and `plus/minus/times/divideFloat#`. The
`fl` transcendentals, `**##`, `powerFloat#`, min/max and the casts
inline too. `double2Int#`, `float2Int#`, `int2Float#`, `word2Float#`,
the libm calls through `foreign-call`, decode and fma stay calls.

### Oracle

Tokens: a `Double#` is `d:` and 16 hex digits, a `Float#` `f:` and 8,
the raw bits (`castDoubleToWord64`, `castFloatToWord32`). A NaN
result is `d:nan` or `f:nan`, so all NaNs are equal; args keep their
bits. A `Float#` result must also be binary32, or it is a mismatch.
An RTS entry's line has `rts:NAME` as its occ.

Inputs: ±0, ties for truncation, the edges of the `Int#` range as
doubles, the largest and smallest values, ±inf, NaN, pairs of a
subset for binary ops, doubles that round in binary32, and ints and
words of the form 2^k+2^(k−24)+1 for the conversions. `double2Int#`
gets only inputs in [−2^63, 2^63). The transcendentals add the edges
of each domain (±1, below −1), exp overflow and underflow, tiny args
for `expm1`/`log1p`, and big ones for the argument reduction. `pow`
gets all pairs of 20 values with its special cases. Decode and casts
get denormals, the largest fraction, NaN payloads and a double sNaN
(no float sNaN). fma gets every triple of 9 values (±0, ±1, 0.1, 3,
inf, NaN, the smallest denormal) and a few cancellations, underflows
and overflows. rint gets ties, ±0.5 and 2^52−0.5; encode, mantissas
that round when made a double against exponents at the edges of the
double range and past a C int. `decodeDouble_2Int#` gets no zeros.

The `Float#` transcendentals and `powerFloat#` pass when each result
is within 1 ulp of GHC's: both finite, the same sign, bits 1 apart.
The test prints how many lines that let through
(`rt-primops-oracle: N Float# lines within 1 ulp of GHC`), and fails
when there are more than 5: a wrong rounding in one op would make
about half of its lines 1 ulp off. With glibc 2.42 it is 1: `logFloat#` of `3f7ffffe`, where GHC gives `b4000000`
and ours, the correctly rounded one, `b4000001`.

## (vhc runtime ffi): string literals

`vhc/runtime/ffi.sls` makes string literals, foreign calls and the
RTS primcall entries. It imports prims and exception, and the source
is the same in both variants.

| Export | What it does |
|---|---|
| `(make-string-literal bv)` | a fresh immobile bytevector: the bytes of `bv`, then a 0. `bv` is Core's literal, without the NUL. Never freed |
| `(string-literal-address lit)` | its `Addr#`: the address of the data (`pinned-bytevector-address`) |

- Embedded NULs are kept: `"a\0b"#` is `61 00 62 00`.
- Literals are immortal, as GHC's `.rodata` ones are. Each one goes
  into a runtime-wide strong list (Note [Literal registry]). So an
  `Addr#` into a literal, even one moved by `plusAddr#`, is valid
  forever.
- Why not "kept alive by the module's variable": cp0 drops a
  variable that only feeds an address, and then nothing holds the
  bytevector. With the registry, liveness doesn't depend on codegen.
  Codegen may keep the bytevector too (an `unpackCString#` fast path
  in M3; M2 reads the bytes through the address), and may compute the
  address once at module load.
- The cost: literals are never freed, and live reload adds them
  again. The registry is a top-level mutable with no interrupt
  window: codegen adds to it only in module bodies, which all run
  before `main` (D275). Loading modules at run time would need a
  window; M12 needs a lock.
- A write into a literal changes it silently (GHC would segfault:
  `.rodata`).

## (vhc runtime ffi): foreign calls

A `ccall` of a static C function is a procedure from `foreign-call`.
Codegen binds one per distinct signature (label, arg reps, result
rep, safety) per module, at module load: `(define U:M.%fK
(foreign-call … 'SAFETY))`. A safe and an unsafe call of one C
function get two (D306).

| Export | What it does |
|---|---|
| `(foreign-call name arg-reps res-rep [safety])` | a procedure that calls label `name` (a string): one arg per rep of `arg-reps`, the result as `res-rep`. `safety` is `'unsafe`, `'safe` or `'interruptible`. Without it the call is unsafe: the runtime's own calls use that form. Another safety is an error at once. The reps are checked at once too. At the first call it finds `rts:name` in `(vhc runtime)`, else the C function. An `rts:` entry runs as it is, with no hooks. A safe or interruptible C call runs between sched's hooks (below) |
| `(foreign-call-dynamic arg-reps res-rep safety)` | a procedure that calls the C function at its first arg, an address (a `"dynamic"` import's `FunPtr`), with one more arg per rep of `arg-reps`. `safety` as `foreign-call`'s, but not optional. The reps and the safety are checked at once. Codegen binds one per distinct signature per module (`U:M.%dK`). See "Dynamic calls" below |
| `(dynamic-maker-cache-count)` | how many dynamic call makers are built (one per signature). For the tests |
| `(dynamic-maker-form arg-reps res-rep safety)` | the datum `foreign-call-dynamic` evals for that signature. For the tests (the order of its body) |
| `(set-safe-call-hooks! enter leave)` | sched gives `safe-call-enter!` and `safe-call-leave!` at load (ffi can't import sched). Until then a safe call is a Chez error "no scheduler". The wrappers call the hooks as they are at each call, so the tests can wrap them |
| `(rep->arg-type r)`, `(rep->result-type r)` | the Chez type of an arg or result of rep `r`, or `#f` (the rep map below). callback reads its signatures with them |
| `(c-finalizer-running?)` | is a `call-c-finalizer` call in C now (GHC's `running_finalizers`)? A callback that sees `#t` exits with GHC's error (callback below). A raise from the C call takes the count back down: `call-c-finalizer` guards the call and raises again |
| `(reset-c-finalizer-count!)` | sets the count to 0. sched's `reset-scheduler!` calls it (the tool reset): a jump out of a C finalizer (a `catch#` landing) skips the guard |
| `(foreign-procedure-for name arg-reps res-rep)` | the raw Chez foreign procedure of that signature, made once per process. No errno: for the runtime's own C calls |
| `(foreign-procedure-cache-count)` | how many procedures `foreign-procedure-for` has built. For the tests (rt-signals: the signal handler builds none, D296) |
| `(current-errno)`, `(set-current-errno! e)` | read and write the running thread's errno, the cache (see errno below) |
| `(c-string->bytevector addr)` | the bytes of the NUL-terminated C string at `addr`, without the NUL, in a new bytevector. No bound: a bad address kills the process |
| `(write-fd! fd bv)` | writes all of bytevector `bv` to `fd` with `write(2)`, looping on a short write; an error stops it quietly. The runtime's own messages, `--info` and the `-s` report on stderr use it |

- `arg-reps` is a list of rep symbols: the args codegen passes, so
  the `zero` ones (`State#`) are already dropped. `res-rep` is a rep
  symbol, or `void` when the result tuple has no non-zero part. The
  procedure takes exactly `(length arg-reps)` args, and a `void` call
  gives one unspecified value (The contract).
- The rep map:

| Rep | Chez type |
|---|---|
| `int`, `int64` | `integer-64` |
| `intN` | `integer-N` |
| `word`, `word64` | `unsigned-64` (so `Char#` too) |
| `wordN` | `unsigned-N` |
| `addr` | `uptr` |
| `float`, `double` | `float`, `double` |
| `unlifted` (args only) | `u8*`: a bytevector. Anything else raises Chez's type error |
| `void` (result only) | `void` |

  Any other rep (`zero`, `lifted`, `tuple`, `sum`, an `unlifted`
  result) raises when the call is made, at module load. Codegen never
  emits one: it rejects such a signature at compile time.
- The `rts:` dispatch (Note [RTS dispatch] in ffi.sls, D240). At the
  first call, `foreign-call` looks up `rts:NAME` in `(vhc runtime)`,
  by name: `(environment '(vhc runtime))`, made once, then
  `top-level-bound?` and `top-level-value`. The env is stored before
  the flag that says it was tried: `environment` can switch threads,
  and a thread that saw the flag with no env would go to C for good
  (D275). ffi can't import the
  libraries with `rts:` entries (they import ffi), and the umbrella
  already has them all. If the entry is there, the call site keeps
  it and C is never touched: no `foreign-entry?`, no
  `load-shared-object`, no `eval`, so it works under petite too.
  - An `rts:` entry wins over a C function of the same name.
  - The rep list is checked when `foreign-call` is called, as for C.
    The arg values go to the entry as they are, unchecked: integers
    for int, word and addr reps (an addr is an address), flonums for
    float and double. An `unlifted` arg is the Scheme object itself
    (a thread, a Weak#). The entry returns one value: an integer in
    range for the result rep (not checked), or `(void)`.
  - If `(vhc runtime)` can't be loaded (a tool with only some runtime
    libraries), the lookup remembers it and every call goes to C:
    libc calls work, an `rts:`-only label is "unresolved foreign
    symbol".
  - If `rts:NAME` is not a procedure of `(length arg-reps)` args, the
    first call raises the Chez error "rts:NAME does not take N args",
    a link failure like "unresolved foreign symbol".
  - Rule: an `rts:` export is named after an RTS or cbits label,
    never a libc function: the runtime's own libc calls (`poll`,
    `sinh`, …) go through `foreign-call` too. `rt-ffi.ss` checks that
    no `rts:` export names a C symbol of the process.
- Lookup at the first call (D116): a module that imports a symbol
  this process lacks (`debugLn`, …) still loads. If
  `(foreign-entry? name)` is false, `(load-shared-object #f)` runs
  once, so libc's symbols are seen, then it checks again. Still
  missing: a Chez error "unresolved foreign symbol NAME", not a
  `&haskell-exception` (a link failure).
- The procedure is built by `eval` of a `(foreign-procedure …)` form
  in `(scheme-environment)`. `foreign-procedure` is syntax with
  literal types; built as data it keeps ffi checkable `--no-types`,
  and the rep map lives in one place. The first eval of a signature
  costs about 0.3 ms; calls then run as fast as a compiled one. M3
  measures the cost with `base`'s imports. A cache keyed by name and
  Chez types (`equal?`) shares one procedure between sites. The
  lookup, the symbol check and the `eval` run outside any window; on
  a miss a window looks again and sets only if the key is still
  missing, and returns the winner. So one signature always gives one
  procedure (D275). The lazy caches (`libc-loaded?`, the errno
  address, a call site's procedure, a label's address) have no
  window: a race only does the work twice. M12: a lock.
- `eval` needs the compiler. Under petite the first call raises
  "compiler is not loaded". M2 always has it (dev packaging, the
  REPL), but spec §9.1's standalone packaging embeds only
  `petite.boot`. Before that exists: embed `scheme.boot` too, or let
  codegen emit a `(lambda () (foreign-procedure …))` maker per site
  and drop the eval.
- A safe or interruptible C call (Note [Foreign calls], D306) is a
  plain `__errno` foreign procedure, not `__collect_safe`: with one
  capability no other OS thread runs Haskell code. The wrapper does
  the pinned checks, then `(enter 10)` (11 for interruptible: the
  window opens, the thread is marked), the errno write, the call, the
  errno store, `(leave)` (status 0, delivery, the window shuts). So
  the thread is never runnable at 10 or 11. A blocking safe call
  blocks every thread, as GHC's non-threaded RTS. Codegen is the same
  for M12, which can switch to `__collect_safe` at link time (D77).
  A Chez arg error inside the window (a value that doesn't fit its
  type) leaves the window open: codegen's reps make it impossible,
  so it is an internal error.
- The pinned rule (GHC's): an unlifted arg (a byte array) of a safe
  or interruptible call must be a pinned bytevector, else a Chez
  error "NAME: arg K of a safe call is not a pinned byte array",
  before the window (K from 0). A callback may collect and move it.
  An unsafe call takes any bytevector: no collection runs until it
  returns. C must not keep the pointer either way.
- A C call of `foreign-call` carries the thread's `errno` (see errno
  below, §8.7, D245).
- Dynamic calls (Note [Dynamic calls], D308). `foreign-call-dynamic`
  gives a procedure of n+1 args, the address first: plain lambdas up
  to 4 reps, then an arity wrapper. At its first call it gets the
  signature's caller, cached through `cache!` by (status, Chez
  types). On a miss a maker is eval'd: a lambda over the errno cell
  and address, the hooks and the pinned check, that gives the caller
  `(lambda (fptr a …) (let ([p (foreign-procedure __errno fptr TYPES
  RES)]) BODY))`. BODY is a static call's wrapper body: the pinned
  checks and the hooks for a safe call, the errno write, the call,
  the errno store. p is made first, before the errno write: it
  allocates (about 48 bytes), and an allocation can change the real
  errno. There is no cache by address (spike S11: no difference from
  one cached by address, -2.2 / +0.1 ns) and no `rts:` dispatch. The
  pinned error names the call `dynamic` ("dynamic: arg K of a safe
  call …", K from 0 after the address). A NULL address, or one that
  is not a C function of that signature, is undefined, as in GHC.
  `dynamic-maker-form` gives the maker's datum, so rt-ffi.ss checks
  the order.
- `(call-c-finalizer fptr ptr flag eptr)` calls the C function at
  address `fptr` as GHC's `runCFinalizers`: flag 0 is `fptr(ptr)`,
  else `fptr(eptr, ptr)`, all args `uptr`, result `void`. Two makers
  `(lambda (f) (foreign-procedure f …))` are built by `eval` at the
  first call, both before either is set: `eval` can switch threads,
  and another caller must not see one set and the other not (D275).
  The C call itself runs with interrupts off, so the timer never
  switches threads inside a callback it makes (D289; see the weak
  section). The procedure is cached by `fptr`, in two eqv tables (one
  per flag kind). The lookup, the make and `eval` are outside any
  window; the insert is `cache!`'s (D293). Only the C call is in the
  window. `(c-finalizer-cache-count)` (for the tests) says how many
  procedures are cached. Used by (vhc runtime weak) and gc.

## (vhc runtime ffi): errno

`errno` is per Haskell thread, as in GHC (§8.7, D115, D230, D245; Note
[errno] in ffi.sls). Chez's allocator may change the real `errno` at
any allocation, so the real one is only a transport.

- The live value is a box, `errno-cell`, the per-capability cache,
  0 at start. `current-errno` and `set-current-errno!` read and
  write it. The thread record's `errno` field holds the value while
  the thread is not running. sched's switch moves the value between
  the two (`switch-out!`, `switch-in!`).
- A C call of `foreign-call` writes the cache to the real `errno`,
  calls through Chez's `__errno` convention (two values: the result
  and `errno` right after the call), and stores that `errno` back.
  The call site still gets one value. The write before matters: code
  like `unix`'s `readDirStream` resets `errno`, calls, then tests it.
  A call that doesn't touch `errno` leaves the cache as it was.
- The wrapper is built by `eval`, as the plain procedure, and cached
  per signature in its own table. It writes at the `errno` address:
  `__errno_location()`, or `__error()` on macOS, fetched at the first
  build. One address per process: fine for M3's one OS thread; M12
  needs one per OS thread.
- The write is `($primitive 3 foreign-set!)`, with no checks. The
  wrapper is eval'd at run time at the caller's optimize level, not
  the build's, so the build's safety setting doesn't reach it, and
  the checked version costs about 13 ns per call. The check can't
  fail: the address is the fetched one, and the cache holds an int32.
- Chez captures `errno` in the machine code right after the C call,
  before any event check, so no handler (the SIGPIPE one, say) runs
  in between. The gap before the call is wider: the arg checks run
  after our write (a bignum arg calls a library compare), and under
  M12's `__collect_safe` so does `deactivate-thread`. A safe call
  writes it inside its window, so no event check runs there. GHC
  writes `errno` right before the call too.
- Which calls carry `errno`: the Haskell ones. That is `foreign-call`'s
  C path and `foreign-call-dynamic`: codegen's ccalls (dynamic ones
  too), the capi stubs, primops-float's libm
  calls, primops-addr's `memmove` and `memset`, sched's `poll` (it
  runs with no thread current, so the cache is scratch there).
  The runtime's own C work leaves the cache alone, as GHC's RTS runs
  with `errno` saved in the TSO: `foreign-procedure-for` (rts.sls,
  primops-bytearray) and `call-c-finalizer` are raw. primops-bytearray's
  `memmove`, `memset` and `memcmp` stay raw: they never set `errno`. An `rts:` entry
  makes no C call and leaves the cache alone, except the two below.
  Rule: an `rts:` entry that models a C function documented to set
  `errno` sets the cache; today none does.
- `__hscore_get_errno` and `__hscore_set_errno` (`base`'s `getErrno`
  and `setErrno`/`resetErrno`, INLINE C in GHC's `HsBase.h`) are
  `rts:` entries on the cache (see RTS entries below).
- Cost: about 3 ns per call through `foreign-call` on the sandbox
  (`spikes/s05-errno`). The `__errno` convention alone is about
  0.5 ns, at the noise level. S11 measures again under M4.
- M4: a handler that runs Haskell code must run on its own thread's
  `errno`, or save and restore the cache, or it may change the cache
  between a ccall and `getErrno`, or between the write and the C
  call.

## (vhc runtime ffi): label literals

A label literal `&S` (Core's `(lit (label "S" FOD))`) is an `Addr#`.
Codegen binds one resolver per distinct (S, FOD) per module, at
module load: `(define U:M.%lK (foreign-label "S" 'data))`, and each
use is the call `(U:M.%lK)` (D242).

| Export | What it does |
|---|---|
| `(foreign-label name kind)` | a procedure of no args that gives the address of `name` (a string). `kind` is `'data` (isdata) or `'function` (isfunction). Both are checked now; nothing is looked up yet |

At its first call it looks, in order (Note [Label literals] in
ffi.sls):

1. `rts:NAME` in `(vhc runtime)`, a pinned bytevector, and `kind` is
   `data`: its address. These are the data entries of
   (vhc runtime rts) (`RtsFlags`, `enabled_capabilities`).
2. any other `rts:NAME` (a procedure, or a data entry asked as a
   function): a Chez error "rts:NAME has no C address". `rts:NAME`
   wins over C for a ccall, so `&NAME` must not give the address of
   another C `NAME`, and a Scheme procedure has none (§11).
3. the C symbol: `foreign-entry`, after `(load-shared-object #f)`
   once, as for a ccall.
4. else a Chez error "unresolved foreign symbol NAME", as a ccall.

- A found address is kept. A failure is not: the next call looks
  again, so a library loaded later still serves the label.
- Nothing is resolved at load, so a module loads with any label
  missing (D116), and the order of the module and its `--native`
  libraries does not matter, as long as the first use comes after
  the library.
- Errors are Chez errors, not `&haskell-exception`: a link failure.
  A CAF that raised stays a black hole, as for any Chez error in a
  thunk.
- Without `(vhc runtime)` there are no `rts:` entries: `&free` still
  works, `&RtsFlags` is "unresolved foreign symbol".

## (vhc runtime ffi): RTS entries

A primcall (`foreign import prim`) of RTS label L calls `rts:L`.
`(rts-symbol label)` in `(vhc backend names)` makes the name (Note
[RTS names]). ffi has the two panic entries and the two errno
entries; thread has the five thread entries (see (vhc runtime
thread)); primops-misc has `reallyUnsafePtrEqualityUpToTag` (see
(vhc runtime primops-misc)); stable has `hs_free_stable_ptr` (see
(vhc runtime stable)); spt has `hs_spt_lookup`, `hs_spt_keys` and
`hs_spt_key_count` (see (vhc runtime spt)); primops-float has
`rintDouble`, `rintFloat`, `__int_encodeDouble` and
`__word_encodeDouble` (see (vhc runtime primops-float)); rts has the
rest (see (vhc runtime rts)). A `ccall` (not a primcall) reaches any
of them through the `rts:` dispatch of `foreign-call`.

| Export | What it does |
|---|---|
| `(rts:stg_paniczh addr)` | raises a `&haskell-panic` whose message is the NUL-terminated UTF-8 string at `addr`. A bad byte becomes U+FFFD (GHC prints the raw bytes) |
| `(rts:stg_absentErrorzh addr)` | the same with `"Oops!  Entered absent arg "` in front (GHC's rts/Exception.cmm) |
| `(rts:__hscore_get_errno)` | the running thread's `errno`, the cache. `base` calls it with no args, result `int32` |
| `(rts:__hscore_set_errno e)` | sets the cache to `e`. One `int32` arg, result `void` |

The reader reads until a NUL, with no bound. Only literals reach it:
a bad address kills the process, as for `Addr#`.

GHC's `barf` aborts the process and can't be caught (Note [Compiler
error functions] in GHC.Prim.Panic). Neither can ours by `catch#`: a
`&haskell-panic` is a plain Scheme raise. Scheme code can `guard` it.

### Tests

`tests/unit/rt-ffi.ss`: libc calls (`strlen` on a literal and on a
bytevector, `abs`, `labs`, `atof`, `strtoul` with a NULL end pointer,
a 5-arg `select` with a zero timeout, a `void` result), the `rts:`
dispatch (`rtsSupportsBoundThreads` with no C lookup, a thread passed
as an object to `rts_getThreadId` and `eq_thread`, `rintDouble`, a
`void` result, a wrong arg count, `strlen` still in C, no `rts:`
export named after a C symbol, and a child process without the
umbrella where every call goes to C), `c-string->bytevector`, a
missing symbol and `debugLn` that fail only when called, bad reps,
arities 0 to 9, the cache, `call-c-finalizer` with both flags (two
locked `foreign-callable`s; `rt-gc.ss` tests its `fptr` cache), both
panic entries, and primops-misc.
Only good addresses are passed: literals, or NULL where C allows it.

errno, in the `;;; errno` section:
- `getErrno` after a failed `read` gives `EBADF`, even after the
  real `errno` is set to `ENOMEM` and the heap is collected;
- set then get;
- the cache reaches C before the call: a stale real `errno` doesn't
  show after `getpid`, and `snprintf "%m"` prints the cache (glibc);
- an `rts:` entry, `foreign-procedure-for` and `select` (5 args)
  leave it alone;
- `EPIPE` with a SIGPIPE handler on, still there after the handler
  ran;
- the umbrella has both entries.

Expected values come from a direct `__errno` call, not constants.
The section ends with the cache and the real `errno` at 0.

## (vhc runtime rts)

`vhc/runtime/rts.sls` has the RTS functions that `base` calls by
`ccall` and that have no better home (thread, stable and
primops-float keep their own). There is no C RTS: each one is a
Scheme procedure `rts:L`, L the C label, and `foreign-call` finds it
by name (see (vhc runtime ffi): foreign calls). It imports prims
(pinned bytevectors), exception (`flush-std-handles-name`), control
(`prim:catch^`), thread (`current-thread`), sched (`prim:yield^`,
`run-queue-length`), ffi (`foreign-procedure-for`,
`c-string->bytevector`), rtsflags (`split-rts-args`), stats (the `-s`
hooks) and platform (the C constants); none of them imports it. The values are those of GHC's non-threaded RTS.

Args and results follow the ccall's reps: an `addr` is an integer
address, a C `bool` result is 0 or 1, a `void` result is one
unspecified value. The headers are in GHC 9.14.1's `rts/include`,
except TopHandler.h and Arena.h (in `rts/`). The call sites are under
`libraries/ghc-internal/src/GHC/Internal/`.

The RTS entry table:

| RTS entry | C type (GHC header) | base call site | What it does |
|---|---|---|---|
| `rtsSupportsBoundThreads` | `HsBool (void)` (rts/Threads.h) | Conc/Bound.hs, Event/Thread.hs, IO/FD | 0 |
| `rts_isThreaded` | `int (void)` (Rts.h) | System/Posix/Internals.hs | 0 |
| `getNumberOfProcessors` | `uint32_t (void)` (rts/OSThreads.h) | Conc/Sync.hs | 1, as GHC's non-threaded RTS |
| `getRTSStatsEnabled` | `int (void)` (RtsAPI.h) | Stats.hsc | 0: no `+RTS -T`, also under `-s` (§11) |
| `rts_setMainThread` | `void (StgWeak*)` (TopHandler.h) | TopHandler.hs | keeps the Weak# (an object), as GHC's `topHandlerPtr`. GHC reads it to throw HeapOverflow to main (`-M`); nothing reads it yet, and the deadlock step doesn't (D297) |
| `setAllocLimitKill` | `void (bool, bool)` (rts/storage/GC.h) | AllocationLimitHandler.hs | sets sched's two flags, GHC's `allocLimitKill` (on by default) and `allocLimitRunHook` (`set-alloc-limit-flags!`). The hook flag is not read |
| `forkOS_createThread` | `int (HsStablePtr)` (rts/OSThreads.h) | Conc/Bound.hs | -1, as GHC's non-threaded RTS. Unreachable: `forkOS` checks `rtsSupportsBoundThreads` first. `forkOS_entry` (Conc/Sync.hs, the ccall re-import of a `foreign export`) is a foreign export: its slot is filled at start (Note [Foreign exports]), but with one capability nothing calls it, since `forkOS` fails |
| `getMonotonicNSec` | `StgWord64 (void)` (rts/GetTime.h) | Clock.hsc | stats's `monotonic-ns`: `(current-time 'time-monotonic)` in ns. GHC uses `CLOCK_MONOTONIC`; `delay#` uses the same procedure |
| `performGC` | `void (void)` (rts/storage/GC.h) | System/Mem.hs (`performMinorGC`) | gc's `gc-collect!` with generation 0, in a window (in (vhc runtime gc)) |
| `performMajorGC`, `performBlockingMajorGC` | `void (void)` (rts/storage/GC.h) | System/Mem.hs | gc's `gc-collect!` with `(collect-maximum-generation)`, in a window (in (vhc runtime gc)) |
| `getRTSStats` | `void (RTSStats*)` (RtsAPI.h) | Stats.hsc | writes 376 zero bytes (`sizeof(RTSStats)`). Unreachable while `getRTSStatsEnabled` is 0 |
| `getOrSetGHCConcSignalSignalHandlerStore` | `StgStablePtr (StgStablePtr)` (rts/Globals.h) | Conc/Signal.hs | a slot, see below |
| `getOrSetSystemEventThreadEventManagerStore` | the same | Event/Thread.hs | a slot |
| `getOrSetSystemEventThreadIOManagerThreadStore` | the same | Event/Thread.hs | a slot |
| `getOrSetSystemTimerThreadEventManagerStore` | the same | Event/Thread.hs | a slot |
| `getOrSetSystemTimerThreadIOManagerThreadStore` | the same | Event/Thread.hs | a slot |
| `setIOManagerControlFd` | `void (uint32_t, int)` (rts/IOInterface.h) | Event/Thread.hs | keeps the fd |
| `setTimerManagerControlFd` | `void (int)` (rts/IOInterface.h) | Event/Thread.hs | keeps the fd |
| `setIOManagerWakeupFd` | `void (int)` (rts/IOInterface.h) | Event/Control.hs | keeps the fd |
| `startProfTimer`, `stopProfTimer` | `void (void)` (rts/prof/CCS.h) | Profiling.hs | no-op |
| `startHeapProfTimer`, `stopHeapProfTimer`, `requestHeapCensus` | `void (void)` (rts/prof/Heap.h) | Profiling.hs | no-op |
| `requestTickyCounterSamples` | `void (void)` (rts/Ticky.h) | Profiling.hs | no-op |
| `flushEventLog` | `void (Capability**)` (rts/EventLogWriter.h) | Debug/Trace.hs | no-op |
| `lookupIPE` | `bool (const StgInfoTable*, InfoProvEnt*)` (rts/IPE.h) | InfoProv/Types.hsc | 0: not found |
| `libdwGetBacktrace` | `Backtrace* (LibdwSession*)` (rts/Libdw.h) | ExecutionStack/Internal.hsc | 0 (NULL), as GHC without libdw |
| `libdwLookupLocation` | `int (LibdwSession*, Location*, StgPtr)` (rts/Libdw.h) | ExecutionStack/Internal.hsc | 1, GHC's stub |
| `libdwPoolTake` | `LibdwSession* (void)` (rts/LibdwPool.h) | ExecutionStack/Internal.hsc | 0 (NULL) |
| `libdwPoolClear` | `void (void)` (rts/LibdwPool.h) | ExecutionStack/Internal.hsc | no-op |
| `libdwPoolRelease`, `backtraceFree` | `void (LibdwSession*)`, `void (Backtrace*)` | ExecutionStack/Internal.hsc, as labels (`&…`) | no-op. Their labels have no C address: using one raises (labels, above). Unreachable: base reads them only after a non-NULL `libdwPoolTake` or `libdwGetBacktrace` |
| `getProgArgv` | `void (int*, char***)` (RtsAPI.h) | System/Environment.hs (`getArgs`, `getProgName`) | writes argc and argv of the prog image, see below. A NULL pointer is skipped |
| `setProgArgv` | `void (int, char**)` (RtsAPI.h) | System/Environment.hs (`withArgs`) | a new prog image with copies of the strings, read before the old image goes |
| `getFullProgArgv` | `void (int*, char***)` (RtsAPI.h) | Environment.hs (`GHC.Internal.Environment`) | as `getProgArgv`, from the full image, which never changes |
| `reportStackOverflow` | `void (StgTSO*)` (Rts.h) | Conc/Sync.hs, TopHandler.hs | GHC's hook text on stderr, the current stack's size, see below |
| `reportHeapOverflow` | `void (void)` (Rts.h) | Conc/Sync.hs | `<prog>: Out of memory` and an empty line on stderr, as GHC with no `-M` |
| `setNumCapabilities` | `void (uint32_t)` (rts/Threads.h) | Conc/Sync.hs | 1: nothing. Else GHC's non-threaded message on stderr: `<prog>: setNumCapabilities: not supported in the non-threaded RTS` |
| `shutdownHaskellAndExit` | `void (int, int)` (RtsAPI.h) | TopHandler.hs | flushes unless fast, then `(exit code)`, see below |
| `shutdownHaskellAndSignal` | `void (int, int)` (RtsAPI.h) | TopHandler.hs | flushes unless fast, then dies by the signal, see below |
| `stg_sig_install` | `int (int, int, void*)` (Rts.h) | TopHandler.hs (`runMainIO`) | sets the disposition and the action, returns the old action, see Signals |
| `lockFile` | `int (StgWord64, StgWord64, StgWord64, int)` (rts/FileLock.h) | IO/FD.hs | GHC's reader/writer lock per (dev, ino): 0 or -1, see File locks |
| `unlockFile` | `int (StgWord64)` (rts/FileLock.h) | IO/FD.hs (every close) | drops the id's newest lock: 0, or 1 if it has none |
| `newArena` | `Arena* (void)` (Arena.h, in `rts/`) | Foreign/Marshal/Pool.hs | a new arena, see Arenas |
| `arenaAlloc` | `void* (Arena*, size_t)` (Arena.h) | Foreign/Marshal/Pool.hs | 8-aligned memory from the arena, not zeroed |
| `arenaFree` | `void (Arena*)` (Arena.h) | Foreign/Marshal/Pool.hs | frees all of the arena |
| `createAdjustor` | `void* (StgStablePtr, void*, char*)` (rts/Adjustor.h) | a `"wrapper"` import's binding | the entry for the stable pointer's function, from a signature string (not GHC's stub label), see Wrappers below (the code is in (vhc runtime callback)) |
| `freeHaskellFunctionPtr` | `void (void*)` (rts/Adjustor.h) | Foreign/Ptr.hs (base never calls it) | frees the entry and its stable pointer, see Wrappers below (the code is in (vhc runtime callback)) |

Two entries are data, not functions. `base` reads them through a
label literal (`&RtsFlags`), so each is a pinned bytevector: its
address never moves, and the library variable keeps it alive.

| Data entry | C type (GHC header) | base reader | Value |
|---|---|---|---|
| `RtsFlags` | `RTS_FLAGS` (rts/Flags.h) | RTS/Flags.hsc (`getRTSFlags`), RTS/Flags/Test.hsc (`TraceFlags.user`) | 504 zero bytes, `sizeof(RTS_FLAGS)` on x86_64 |
| `enabled_capabilities` | `uint32_t` (rts/Threads.h) | Conc/Sync.hs (`getNumCapabilities`) | 4 bytes, u32 1. `setNumCapabilities` never changes it |

- `RtsFlags` sizes, as (offset, size): GcFlags (0, 192), ConcFlags
  (192, 16), MiscFlags (208, 40), DebugFlags (248, 24), CcFlags (272,
  24), ProfFlags (296, 96), TraceFlags (392, 48), TickyFlags (440,
  16), ParFlags (456, 40), HpcFlags (496, 8). base's Core reads
  every part, offsets 0 to 503. The size is fixed for GHC 9.14.1 on
  x86_64 (rts/include/rts/Flags.h): it changes only with the pinned
  GHC, and a GHC upgrade checks it again.
- Zero is valid for every field (each enum has a 0 case, the string
  pointers are NULL), so `getRTSFlags` decodes it. But it is not GHC's
  defaults: `nCapabilities` 0, `install_signal_handlers` False,
  `tickInterval` 0 and so on (D242 (3), §11). `TraceFlags.user` is 0,
  GHC's default, so `traceEvent` does nothing.

The five stores (rts/Globals.c `getOrSetKey`): `base` keeps a few CAFs
once per process in them (`sharedCAF`, Conc/Sync.hs). Each slot holds
a StablePtr# (an integer), 0 when empty. A call with `ptr` on an
empty slot stores it; every call returns what the slot holds. So the
first non-0 writer wins, and `base` frees its own pointer when it
gets another back.

`(reset-stores-for-tests!)` empties the five slots. It is for the
tests only: one that fills the slots resets them before and after.

The three GC entries live in (vhc runtime gc), not here: they run
the collection step. `foreign-call` finds them through the umbrella
all the same.

### Program arguments

An image is argv as C has it: one pinned C string (the bytes and a
NUL) per arg, and a pinned table of their addresses with a final 0.
There are two. The prog image is what `getProgArgv` gives and
`setProgArgv` replaces; the old one is dropped, as GHC frees it. The
full image (`getFullProgArgv`) never changes.

`hs-main` builds them at start with `(split-program-arguments!)`
(D254): the full image has every arg, as GHC's `setFullProgArgv`; the
prog image has them without the `+RTS … -RTS` blocks (the split of
(vhc runtime rtsflags)), as GHC's `setProgArgv` after
`setupRtsFlags`. So `getArgs`, `getProgName` and `withArgs` never see
a block, and `GHC.Environment.getFullArgs` sees them all. It returns
the prog args and the RTS args, and raises if the images are already
built.

Anything that doesn't go through `hs-main` (`vhc-run` with NAMEs, the
unit tests) builds them at the first use of any of the three entries
or of a message, both with every arg: no split. The args come from
`(set-program-arguments! strings)` if it was called, else from the
process:

- the raw bytes of `/proc/self/cmdline`: its last `(length
  (command-line))` entries, if each one decodes as UTF-8 (bad bytes
  as U+FFFD, as Chez does) to the matching `(command-line)` string.
  This only works under `scheme --script EXE args` or `--program`
  (the `#!` line of a `vhc-link` program): only there does Chez set
  `(command-line)` from the real argv, to EXE and the args. So base
  gets the bytes C would have, and decodes them itself
  (`fileSystemEncoding`, with roundtrip escapes), as with GHC;
- else `(command-line)` as UTF-8: `/proc` can't be read, has fewer
  entries, or an entry differs (the REPL's `(command-line)` is
  `("")`; a tool may parameterize it). Chez has decoded those
  strings already, so bytes that are not UTF-8 don't come back as
  they were.

So a standalone `main` (§9.1, on `Sscheme_start`) must set
`command-line` or call `set-program-arguments!`.

`(cmdline->argv bytes strings)` does this. bytes is the cmdline (or
`#f`), strings is `(command-line)`. It is exported for the tests
only.

`(set-program-arguments! strings)` is for a tool that runs a program
with its own args (`hs-main`, for `vhc-run --main`). The strings go in
as UTF-8. It must come first: once the images are built it raises.
`(reset-argv-for-tests!)` drops the images and the source, for the
tests only; `rt-rts.ss` calls it at its end. All unit files share one
process, so an in-process test of `set-program-arguments!` works only
while no earlier file left argv built without that reset.

The program name is GHC's `prog_name`: the bytes of argv[0] of the
prog image after the last `/`, or empty when there are no args. So
`setProgArgv` changes it.

`(sync-prog-name-to-c!)` copies the program name to the C seed's
`prog_name` (see libvhcrts below), so C's `errorBelch` prints the
same prefix. It does nothing when the seed is not loaded, or while
the images are not built. It never builds them, so
`set-program-arguments!` still works after it. The images push when
they are first built, and `setProgArgv` after each change. `hs-main`
calls it after loading the `--native` libraries, for images built
before the load.

### Messages

The stderr helper is GHC's `errorBelch`: it writes `<prog>: <msg>`
and a newline to fd 2 with `write(2)`. No buffer, so it comes out in
order with `base`'s own writes to fd 2. `reportStackOverflow` gives
two lines, GHC's hook text for `-rtsopts=all` (every VHC program
takes `-K`):

```
<prog>: Stack space overflow: current size N bytes.
<prog>: Use `+RTS -Ksize -RTS' to increase it.
```

N is the current thread's stack when the report runs, after the
unwind to the handler: prims's `exact-stack-words` times 8, 0 in the
portable variant. GHC also prints `tot_stack_size` at the report, but
counts its 32 KB chunks, so the two numbers differ (spec §11). base
calls it for an uncaught `StackOverflow`: in main (`topHandler`,
then exit 2) and in a `forkIO` thread (`childHandler`, the thread
ends, the program goes on).

`(physical-memory-bytes)` is GHC's `getPhysicalMemorySize`
(rts/posix/OSMem.c): `sysconf(_SC_PHYS_PAGES)` times
`sysconf(_SC_PAGESIZE)`, 0 if either fails. `hs-main` uses it for
the default `-K`.

`(error-belch! msg)` is that helper, exported for `hs-main`'s
"main thread exited (uncaught exception)". It calls
`(write-stderr-line! prefix msg)`, which writes `prefix: msg` and a
newline (prefix a bytevector) and loops on a short write. `hs-main`'s
own `WHO: ...` messages use it too.

### Exit

`(flush-std-handles!)` runs `base`'s `flushStdHandles` (exception's
`flush-std-handles-name`, looked up with `top-level-bound?`, as
`raise-base-exception` does). If the name is not bound (no `base`, a
hand-written Core fixture), it does nothing. It runs the action under
`prim:catch^` with a handler that drops the exception. So a Haskell
exception from the flush stops there, not in `topHandler`'s `catch#`.
GHC also ignores it (`hs_exit` drops `rts_evalIO`'s result). A Chez
error or a panic goes through. `hs-main`'s normal exit calls it
through `shutdownHaskellAndExit`.

Before the flush (when `fast` is 0) the other threads get one turn:
if a thread is current and the run queue is not empty, it yields
once (`exit-turn!`). GHC's `hs_exit` runs the flush in a new thread
at the back of the run queue (`rts_evalIO`), so every runnable thread
runs until it yields, blocks or ends first. Threads still alive after
the flush are dropped by the exit (GHC's `exitScheduler`).

After the flush, and the timer off, the C finalizers run (when `fast`
is 0; GHC's `hs_exit_` runs `runAllCFinalizers` there, and a fast exit
skips it). They run through a hook: `(set-exit-c-finalizers! proc)`.
`hs-main` sets it to gc's `run-exit-c-finalizers!` (gc imports rts,
so rts can't import gc). Before that it is a no-op. The `-s` report
comes after them.

`shutdownHaskellAndExit code fast` flushes when `fast` is 0, then
runs the C finalizers, then calls `(exit code)`.
`shutdownHaskellAndSignal sig fast` flushes the same way (the C
finalizers too), then does GHC's `exitBySignal`: SIGSTOP, SIGTSTP,
SIGTTIN, SIGTTOU and SIGCONT stop or continue the process, so they give
`(exit 255)`. Any other signal gets its default action back
(`signal`), is unblocked (`sigprocmask`) and is sent to the process
(`kill`). If that returns (the default is to ignore it), `(exit
255)`. Before `kill`, Chez's console output port is flushed: `kill`
skips Chez's own exit, which would flush it. (Haskell's output goes
to the fd, so only tool output is in that port.) The signal numbers,
`SIG_UNBLOCK` and the `sigset_t` size come from (vhc runtime
platform).

`(no-threads-exit!)` is the give-up of sched's deadlock loop (D297,
"Deadlock" in sched): nothing can run and there is no signal to wait
for. It queues a thread (`spawn-thread!`) that does what `base`'s
`topHandler` does for an uncaught exception: `flush-std-handles!`,
then `<prog>: no threads to run: infinite loop or deadlock?`
(`error-belch!`), then `shutdownHaskellAndExit 1 0`. A second call
means that flush blocked (a Handle's MVar held by a blocked thread):
then it writes the message and exits 1 with no flush
(`exit-without-flush!`: the C finalizers and the `-s` report still
run; it calls `stats-exit-start!` again, so the EXIT time starts
over there and leaves out the blocked flush). A flag
(`no-threads-exiting?`) tells the two apart. GHC 9.14.1 crashes
there (§11).

`(reset-exit-for-tests!)` sets the exit's C finalizer hook back to the
no-op and clears the deadlock exit's flag; `(exit-state)` gives
`(hook-set? deadlock-exit-started?)`. For the tests only.

### Signals

`stg_sig_install sig spi mask` (rts/posix/Signals.c) keeps a table of
actions per signal and returns the old one. A signal not in the
table has `STG_SIG_DFL` (-1), as in GHC. The other
values are `IGN` -2, `ERR` -3, `HAN` -4, `RST` -5 (GHC's
rts/include/rts/Signals.h, through platform).

- A sig that libc's `sigaddset` refuses gives `STG_SIG_ERR`: below 1,
  over 64, and 32 and 33 (glibc keeps them). This is GHC's own check.
- So do SIGKILL and SIGSTOP: GHC's `sigaction` fails on them. Nothing
  is recorded.
- Then a bad spi (not DFL, IGN, HAN or RST) is a `&haskell-panic`
  "stg_sig_install: bad spi": GHC `barf`s. Nothing is recorded.
- `mask` is ignored.
- `base`'s own call is `runMainIO`'s `stg_sig_install SIGINT
  STG_SIG_RST NULL`.

Delivery (D296, Note [Signals]), a port of GHC's `generic_handler`
and `startSignalHandlers`:
- `stg_sig_install` sets the OS disposition. `HAN` and `RST`:
  `register-signal-handler` with `signal-arrived!`. `DFL` and `IGN`:
  `signal(2)` with `SIG_DFL` or `SIG_IGN`. The disposition, the
  table, the handler count and the reset set change in one window
  (GHC's `sig_mutex`). The C procedures are looked up before it.
- Chez's C handler queues the signal (no `SA_RESTART`, as GHC).
  `signal-arrived!` runs at the next event check, at count 0, maybe
  with no current thread (`poll-waiters!`'s `EINTR` window, or the
  idle loop's window before `poll`). It does
  everything in one window:
  - `RST`: `signal(sig, SIG_DFL)`, and sig goes in the reset set. The
    table keeps `RST`, as GHC. If sig was in the set already, this is
    a second signal Chez queued before the reset: die by it
    (`die-by-signal!`, also used by `shutdownHaskellAndSignal`).
  - Unless the action is now `DFL` (GHC skips only `DFL`) or
    `install-signal-handlers?` is `#f`: `calloc` a zero `siginfo_t`
    (`sizeof-siginfo`), set `si_signo` (offset 0), and start a thread
    with sched's `spawn-thread!` (mask 0, at the back, no switch),
    labelled "signal handler thread". A failed `calloc` drops the
    signal.
- The thread runs `runHandlersPtr p sig` (`p` an integer, `sig` a
  fixnum). base's `ForeignPtr` frees `p`. With no binding (tools) it
  frees `p` and ends. It looks the name up when it runs.
- So the current thread t keeps its slice, and the handler thread H
  runs at the next switch: the queue is [others, H, t]. GHC's is
  [others, t, H]: t goes to the back at its next heap check
  (`scheduleHandleHeapOverflow`), then `startSignalHandlers` appends
  H (§11). Two signals at one event check start in arrival order
  (GHC: newest first, §11).
- One window per signal, not per batch: the timer can switch between
  two signals Chez runs at one event check, and an async exception
  delivered there can drop the rest of the batch (rare, §11). Nothing
  may run at count 0 before `signal-arrived!`'s window.
- With `install-signal-handlers?` off a signal is dropped (GHC keeps
  it pending and never starts it; not visible, the flag doesn't
  change at run time).
- `(any-user-handlers?)`: some signal has `HAN` or `RST` (GHC's
  `n_haskell_handlers`). `(install-signal-handlers?)` and
  `(set-install-signal-handlers! on?)`: GHC's
  `install_signal_handlers`, `#t` by default. hs-main sets the
  flag from `--install-signal-handlers`, and gc's `deadlock-step!`
  reads the first two (D297).

`(install-default-signal-handlers!)` is the SIGPIPE part of GHC's
`initDefaultHandlers`: a SIGPIPE handler that does nothing
(`register-signal-handler`). A write to a closed pipe then returns
`EPIPE` and the process lives. Chez already sets SIGPIPE to
`SIG_IGN` at boot, which does the same for us, but `SIG_IGN` is kept
across `exec`, so a program we start would get it too. A handler is
not kept, so the child gets the default back, as with GHC. It is not
run at load: `hs-main` calls it at program start, as `hs_init`
does. Calling it twice is fine. It also sets SIGINT to `SIG_DFL`
(D296), in place of Chez's keyboard handler (exit 255): a SIGINT
before `runMainIO` installs `RST` kills by the signal. GHC's SIGQUIT
handler (a message, then go on) and its SIGTSTP terminal handling
are not ported: Chez's SIGQUIT handler exits (§11).

`(reset-default-signal-handlers!)` is GHC's `resetDefaultHandlers`,
for `--install-signal-handlers=no`: SIGINT and SIGPIPE to `SIG_DFL`.
GHC leaves them as they were at `exec`, but Chez changed both at
boot (SIGINT caught, SIGPIPE ignored), so we set them (D297, §11).
`(init-signal-handlers!)` is what `hs-main` calls at start: the
defaults above when `install-signal-handlers?` is on, else the
reset.

`(reset-signals-for-tests!)`, for the tests only: sets every signal
in the table back to `SIG_DFL`, empties the table, the count and the
reset set, and turns the flag on.

### File locks

GHC's rts/FileLock.c. `base` locks a file when it opens it (many
readers or one writer per file, as Haskell 2010 wants) and unlocks
on every close. Two tables:

- (dev . ino) to its lock: a count, readers above 0, -1 for a writer;
- id (the fd) to its locks, newest first. GHC's hash table keeps a
  duplicate key and finds the newest first; the list does the same.

`lockFile id dev ino for-writing`: with no lock on the file, it makes
one (writer if `for-writing` is non-zero, as a C int), and returns 0.
If the file is locked, a writer gets -1, and so does anyone while a
writer holds it. Else the reader count goes up and it returns 0.
`unlockFile id` takes the
id's newest lock, moves its count toward 0 (and drops the lock at
0) and returns 0. An id with no lock gives 1: normal, `base` calls it
on every close. dev and ino go up to 2^64-1.

`(reset-locks-for-tests!)` drops every lock, for the tests only.

### Arenas

GHC's rts/Arena.c, for `base`'s `Foreign.Marshal.Pool`.

- `newArena`: the handle (GHC's `Arena*`) is a number from a
  counter: non-zero, never given twice. `base` only passes it back
  (`Foreign/Marshal/Pool.hs`), never reads through it. A table maps
  it to the arena's blocks, `next` and `lim`. It starts with one
  block, as GHC.
- A block is a `foreign-alloc` of n * 4096 bytes (GHC's `BLOCK_SIZE`).
  malloc aligns it to 16.
- `arenaAlloc arena size`: size goes up to a multiple of 8 (GHC's
  `MIN_ALIGN`). If `next + size < lim` (GHC's strict test) it returns
  `next` and moves it on. Else it takes a new block of enough 4096s
  (at least one); the old block's tail is wasted, as in GHC. So every
  result is 8-aligned. The memory is not zeroed, as in GHC.
- `arenaFree arena`: `foreign-free` on every block, and the table
  entry goes.
- An unknown or freed handle is always a Chez error, since no handle
  is given twice (GHC: undefined). So is a failed `foreign-alloc`
  (GHC `barf`s).

Each test frees its own arenas, so there is no reset.

### Wrappers

A `"wrapper"` import calls `createAdjustor sp sig ts` and
`freeHaskellFunctionPtr` frees what it gives. Both live in (vhc
runtime callback) (Note [Adjustors] there), not here: they need the
incall levels. `sp` is the stable pointer to the Haskell function,
`sig` a signature string (lowering's, where GHC passes its C stub's
label), `ts` GHC's typestring, only checked against `sig` (callback's
section has the rule). The result is the `FunPtr`: a locked Chez callable. The free
unlocks it and frees `sp`, as GHC's. An address that is not an entry
is a Chez error. `base` never calls the free; only user code can.

### State

The state (the main Weak#, the two flags, the fds, the slots, the
argv images and their source, the signal actions, the locks, the
arenas and the last arena id) is in top-level variables and tables,
the RTS's own globals. GHC's non-threaded RTS never switches threads
inside an RTS function; ours can switch at any interrupt check. So
each read-then-write runs in an interrupt window, with checks, C
calls and errors outside it (Note [RTS state windows], D275):

- the stores: the test and the set (GHC's `globalStoreLock`);
- `stg_sig_install`: the ref, the OS disposition and the set, after
  the checks and the panic (GHC's `sig_mutex`). A C call in a window
  on purpose (Note [Signals]);
- `signal-arrived!`: the whole handler;
- `lockFile`, `unlockFile`: the whole body (GHC's
  `file_lock_mutex`);
- `newArena`: the id and the insert, after `foreign-alloc`.
  `arenaAlloc`: the lookup and the bump; a new block is allocated
  between two windows. `arenaFree`: the lookup and the delete, the
  frees after. GHC `-threaded` has no lock here; we keep the
  non-threaded RTS's atomicity;
- the lazy build of the argv images: built outside, put in only if
  still missing, so it never overwrites a `setProgArgv`.

No window: a single `set!` with no read before it (the main Weak#,
sched's allocation-limit flags, the IO manager fds, `setProgArgv`), the
`reset-*-for-tests!` entries (tests, one thread), and the exit path
(only the main thread gets there). M12 needs a lock.

## (vhc runtime entry)

`(hs-main natives argv main-sym who)` runs a program, GHC's
`hs_main` (rts/RtsMain.c), and never returns (D247). `vhc-run
--main` calls it once the modules are loaded, and so does the trailer
of a vhc-link executable (D248), with argv `#f` and its own basename
as `who`. `natives`: absolute paths of C libraries. `argv`: the
program's argv, or `#f` for `(command-line)`. `main-sym`:
`:Main.main`'s mangled name. `who`: the prefix of its own messages
(`vhc-run`, or the exe's name).

The start, in order (Note [Program start]): the
`collect-request-handler` becomes gc's `gc-request-handler` (first,
so `-s` wraps it), rts gets the exit's C finalizers, sched gets the
deadlock hooks (`(set-deadlock-hooks! deadlock-step!
no-threads-exit!)`, D297), callback's exit flag (a callback from
an unsafe call and a dead callback thread exit 1),
`set-program-arguments!`,
`split-program-arguments!` and the RTS options (below),
`setlocale(LC_CTYPE, "")` as `hs_init_ghc`, the default signal
handlers (`init-signal-handlers!`: with
`--install-signal-handlers=no`, SIGINT and SIGPIPE to `SIG_DFL`),
`load-shared-object` of each native (a failure is `WHO:
LIB: load failed: TEXT`, exit 2), the argv images built and the prog
name pushed to the seed, the end of INIT for `-s`. Then it sets
`base-exception-handler` and runs `(apply1 (whnf main) 0)` as the main
thread, with no `catch#` frame of its own: sched's
`run-main-thread!` switches the main thread out, queues it and starts
it in an empty continuation, like a forked thread (D271).

The RTS options (`rts-options!`, GHC's `procRtsOpts`): each message
of the parse goes out through `error-belch!` (`<prog>: MSG`). Then:
`--info` writes the info text to fd 1 and exits 0; an error writes
the usage lines (each `<prog>: LINE`, GHC's `errorUsage`) and exits
1; a bad `-K` exits 1 with no usage (its message is already out);
`-C` sets sched's quantum; `-K` sets sched's stack limit, in words
(bytes / 8), and with no `-K` it is GHC's default,
`(default-stack-limit-words (physical-memory-bytes))`;
`--install-signal-handlers` goes to rts's
`set-install-signal-handlers!`; `-s` starts the stats. A stats file that can't be opened is
`<prog>: Can't open stats file F` and an empty line (GHC's text ends
in `\n`), the usage, exit 1. All this is before `main` and before
any Haskell code, so nothing is buffered yet.

The exit (Note [Program exit]). No guard of `hs-main` is on the main
thread's stack, so a raise nothing catches goes to the base handler:
control's `handle-uncaught!`, with `hs-main`'s `uncaught!` as
the fallback.

| How main ends | What happens | Status | `-s` report |
|---|---|---|---|
| returns | first `wait-for-incalls!` (callback's main wait: main waits, marked finished, while callback levels are on), then `shutdownHaskellAndExit 0 0`, as the main thread: the other runnable threads get one turn, as GHC's `hs_exit`, then flush, the timer off, the C finalizers (D293), exit. Threads still alive are dropped, not waited for | 0 | yes |
| `exitWith`, an uncaught exception | `base`'s `topHandler`, in Haskell | n, 0 or 1 | yes |
| `ExitFailure` < 0 | `topHandler`, `shutdownHaskellAndSignal` | the signal | yes, before the kill |
| a Haskell exception escapes (no `runMainIO`) | `<prog>: main thread exited (uncaught exception)`, then `shutdownHaskellAndExit 250 0`. The reset before it empties the run queue, so other threads get no turn (GHC gives them one: a kept difference) | 250 | yes, after the message |
| a Haskell exception escapes a forked thread | the re-raise update on its thunks, then the thread ends, status died, silent (GHC: `forkIO`'s `childHandler` printed it). The program goes on | - | - |
| a panic or a Chez error, in any thread or in the scheduler | the tool rule, a flush (its raises dropped), `WHO: internal error: [panic: ]MSG` | 2 | no (GHC's `barf`): a `-s<file>` keeps only its first line |
| `fast` set | either shutdown entry: no flush, no C finalizers | | no |
| an RTS option error, `--info`, a start failure | before `main` | 1, 0, 2 | no |
| a callback thread dies ((vhc runtime callback) below) | `<prog>: SITE: uncaught exception` when its level is the top (SITE: a foreign export's C name, else `foreign callback`), exit with no flush (GHC's `rts_checkSchedStatus`) | 1 | no |
| a callback from an unsafe call | `<prog>: schedule: re-entered unsafely.` and GHC's hint line, exit with no flush | 1 | no |
| nothing to run and no signal to wait for (D297) | rts's `no-threads-exit!`: a new thread flushes, writes `<prog>: no threads to run: infinite loop or deadlock?`, then `shutdownHaskellAndExit 1 0`; if the flush blocks, the message, then the exit with no flush (the C finalizers still run) | 1 | yes |

A panic or Chez error in the exit's own flush takes the "panic or
Chez error" row.

The base handler must never raise. In the internal variant Chez's
default handler stack is circular, so a raise in it would call it
again; in the portable one it would reach `hs-main`'s caller. So each
step that can raise (the reset, the flush, the shutdown, the text of
the condition) is guarded, and a raise there is the internal-error
row.
hs-main's own messages go to fd 2 with `write(2)`
(`write-stderr-line!`); a stderr that can't be written doesn't change
the exit code. A raise during the
start is `WHO: internal error: TEXT`, exit 2.

## (vhc runtime rtsflags)

`vhc/runtime/rtsflags.sls` is our `rts/RtsFlags.c`, the minimal part
of §8.9 (D254). It is pure and imports only `(chezscheme)`. Args are
bytevectors, the raw argv bytes.

`(split-rts-args args)` gives two values: the program's args and the
RTS args. GHC's `setupRtsFlags` loop (Note [RTS args]):

- argv[0] always goes to the program and is never looked at;
- `--RTS` is dropped and stops the split: every later arg goes to the
  program;
- `--` is kept and stops the split;
- `+RTS` starts a block, `-RTS` ends it. Both are dropped, so a
  stray `-RTS` goes away. A `+RTS` with no `-RTS` runs to the end;
- any other arg goes to the RTS inside a block, else to the program.

`(parse-rts-options args)` parses the RTS args in order, as
`procRtsOpts`. The result has `rts-options-messages` (GHC's
`errorBelch` texts, in order), `rts-options-error?`,
`rts-options-info?`, `rts-options-stats` (`#f`, `#t` for stderr, or
the file's name as a bytevector), `rts-options-quantum` (`-C` in
ns, `default-quantum-ns`: 20000000), `rts-options-stack-limit` (`-K`
in bytes, `#f` for none), `rts-options-fatal?` (a bad `-K` stopped
the parse) and `rts-options-install-signal-handlers?` (`#t` by
default). `hs-main` passes the quantum to sched's
`set-scheduler-quantum!`, the stack limit to
`set-stack-limit-words!` and the signal flag to rts's
`set-install-signal-handlers!`. sched imports `default-quantum-ns` too, for
its own default and the `-C0` fallback.
`(default-stack-limit-words phys)` is GHC's `initRtsFlagsDefaults`
for `-K`: 80% of `phys` bytes, 8 MB if `phys` is 0, at most
`UINT32_MAX` words, in words.

| Arg | What it does |
|---|---|
| `-s`, `-sstderr` | the report on stderr. The last `-s` wins |
| `-s<file>` | the report in file, opened with `fopen(path, "w+")` at start |
| `--info` | stop the parse: print the info text, exit 0. Earlier messages print first |
| `-?` | an error with no message: the usage, exit 1 |
| `-K<size>` | the stack limit, GHC's `decodeSize` (rts/RtsFlags.c): empty is 0 (no limit); else spaces, the longest decimal `strtod` reads, then a unit from the next byte: `t`/`T`, `g`/`G`, `m`/`M`, `k`/`K` (powers of 1024), `w`/`W` (8), `b`/`B` or the end (1); later bytes are ignored. Bytes = `(uint64)(number x unit)`, 0 from 2^64 up (x86_64's conversion). It must be 0 to `UINT32_MAX`. A bad value prints GHC's text (`error in RTS option -Kfoo: unable to parse number 'foo'`, `unknown unit suffix 'x'`, `size outside allowed range (0 - 4294967295)`) and stops the parse: exit 1, no usage. Hex, `inf` and `nan` are not read (spec §11). The last `-K` wins |
| `-C<secs>` | the scheduler's quantum. `-C` alone, `-C0` and below 0 are 0 (switch as often as possible). A decimal as `strtod` reads it (ASCII digits), spaces around allowed (GHC's `parseDouble`); ns = secs x 10^9 as a double, truncated, capped at 2^62. Anything else (hex, `inf`, `nan`, junk, a double overflow): `bad value for -C`, an error. The last `-C` wins |
| `--install-signal-handlers=yes`, `=no` | the signal flag (D297). GHC's exact strings: anything else after `--install-signal-handlers` is `unknown RTS option`. The last one wins. No `-rtsopts` needed, as `-K` |
| an arg not starting with `-` | `unexpected RTS argument: X`, an error |
| any other option | `unknown RTS option: X`, an error (GHC's default branch) |

So tuning options (`-A1m`, `-N`) are errors for now, not
ignored: nothing is silently dropped, and checking each option against
GHC's user's guide is §14 item 44.

`rts-info-text` is GHC's `printRtsInfo` format:

```
 [("GHC RTS", "YES")
 ,("GHC version", "9.14.1")
 ,("RTS way", "vhc")
 ,("Host platform", "x86_64-unknown-linux")
 ,("Host architecture", "x86_64")
 ,("Host OS", "linux")
 ,("Host vendor", "unknown")
 ,("Word size", "64")
 ,("Compiler unregisterised", "NO")
 ,("Tables next to code", "NO")
 ,("Flag -with-rtsopts", "")
 ,("I/O manager default", "none")
 ]
```

The way is `vhc`: one runtime, and no `rts_` prefix so nothing takes
it for a GHC way. The platform rows are fixed for x86_64 Linux, like
the struct sizes in (vhc runtime rts).

`rts-usage-lines` is GHC's `usage_text` with our options only: 21
lines, GHC's two `--install-signal-handlers` lines after `-C`'s.
`(stats-header-line prog rts)` is the first line of a stats file
(GHC's `initStatsFile`): each prog arg as `'ARG' ` (a `'` inside as
`'\''`), then `+RTS `, then each RTS arg the same way, a newline.

## (vhc runtime stats)

`vhc/runtime/stats.sls` is our `rts/Stats.c`, the summary part:
`+RTS -s` (D254). It imports ffi (`foreign-procedure-for`,
`write-fd!`). Without
`-s` nothing is set up and every call does nothing.

- `(stats-start! path header)`: turns `-s` on. path is a file name
  (a bytevector) or `#f` for stderr. A file gets header and a flush.
  It wraps the `collect-request-handler`: the old one runs, then a
  residency sample and the pause time. `#f` if the file can't be
  opened.
- `(stats-init-done!)`: the end-of-INIT snapshot, `hs-main`'s last
  step before `main`. The samples start again here.
- `(stats-exit-start!)`, `(stats-report!)`: the shutdown entries
  call them around the exit's flush (GHC's `stat_startExit`,
  `stat_exitReport`). The report goes to the file (`fwrite`, then
  `fclose`) or to fd 2 with `write-fd!` and no prefix (GHC's
  `debugBelch`). Write errors are dropped.
- `(stats-collect! g)`: `(collect g)`, timed and sampled when `-s` is
  on. gc's step uses it for the `perform*GC` entries.
- `(stats-text summary)`: the text, pure; `make-stats-summary` builds
  the record (exact integers: bytes, counts, ns), and
  `snapshots->summary` builds it from three snapshots
  (`make-stats-snapshot`) and the other numbers, also pure.
- `(time->ns t)`, `(monotonic-ns)`: a Chez time in ns, and the
  monotonic clock in ns (exact integers). sched (`delay#`, the timer)
  and rts (`getMonotonicNSec`) use them, so there is one clock.

The `collect-request-handler` is a global parameter: one for all
threads. `stats-start!` wraps the one installed when it runs (it calls
it, then takes the sample). gc's handler is installed before it, in
`hs-main`, so a handler collection is one sample, and its pause
includes the handler's C finalizers and the weak drain (GHC times
only the collection). `tests/unit/rt-rts.ss` checks the wrap in a
child process, and `tests/unit/rt-gc.ss` one sample per collection.

The samples change in an interrupt window: `performGC` can run from
any thread, and so can the collect handler. The pause and the
residency (`bytes-allocated` is a call) are read first, then the
three `set!`s are one window (D275). The rest of the state changes
only at start and exit, with one thread.

The report is GHC's `report_summary` (non-threaded) with what Chez
can tell:

| Line | Value |
|---|---|
| `bytes allocated in the heap` | `sstats-bytes` of `(statistics)`, since Chez started: the code load counts |
| `bytes maximum residency (N sample(s))` | the max of `(bytes-allocated)` minus `(bytes-allocated 'static)` (Chez's boot heap) after each collection since the end of INIT (an upper bound); only with a sample |
| `MiB total memory in use` | `(maximum-memory-bytes)` |
| one GC row, `All`, for every generation | Chez's GC count, GC cpu and real time since the end of INIT, so the row is the GC line, as in GHC; avg pause = real / count; max pause from our timing. Collections during the load count in INIT only |
| `INIT`, `MUT`, `GC`, `EXIT`, `Total` | from the snapshots, below |
| `%GC`, `Alloc rate`, `Productivity` | GHC's formulas on the above |

Left out, as Chez has no number: `bytes copied during GC`, `bytes
maximum slop`, the fragmentation part.

Times: CPU is the process clock (`time-process`); elapsed is Chez's
monotonic clock, which starts in `Sscheme_init` (`S_stats_init`),
before the boot files load, about 1.5 ms after exec at most. GC time
is `sstats-gc-cpu` and `sstats-gc-real`. With g(t) the GC time at
snapshot t, init (end of INIT), exit (start of the exit) and end:
INIT = init (it holds the code load, and under `vhc-run --main` the
tool's own work); MUT = (exit − init) − (g(exit) − g(init)); GC =
g(end) − g(init); EXIT = (end − exit) − (g(end) − g(exit)); Total =
end. So the four add up to Total, as GHC. MUT cpu below 0 is 0, and a
Total of 0 is 1 ns, as GHC. The bench reads only INIT elapsed
(`tools/bench-suite.sh`'s `run_once`).

### Tests

`tests/unit/rt-rtsflags.ss`: the split (two blocks, no `-RTS`,
`--RTS`, a stray `-RTS`, `--` outside and inside a block, argv[0] not
looked at, an empty block, no args); the parse (`-s`, `-sstderr`,
`-s<file>`, the last wins, `--info` stops and keeps earlier messages,
`-A1m`, a non-option, an empty arg, `-?`, messages in order); `-C`
(the default, alone, the decimal forms, spaces, below 0, truncation,
the cap, the last wins, the bad forms, `--info` after it); the
exact info text and that the bench's `rts_way` sed (also checked to be
in `tools/bench-suite.sh`) reads `vhc` from it; the usage lines; the
stats header with a `'` and raw bytes.

`tests/unit/rt-stats.ss`: the exact `stats-text` of a full summary and
of an all-zero one (no residency line, Totals of 1 ns), commas, the
rounding; `snapshots->summary` gives that full summary from three
snapshots, and clamps MUT cpu at 0; the bench's INIT awk (checked to be in
`tools/bench-suite.sh`) reads `0.123` from a report.

`tests/unit/rt-rts.ss`: `split-program-arguments!` in process (the
two lists, the two images, raises once built); in a child,
`shutdownHaskellAndSignal` with `-s<file>`: death by SIGTERM, the
file has the header and the report; `shutdownHaskellAndExit` with
fast set: no flush, the file has only the header.

`tests/unit/rt-ffi.ss`: `write-fd!` through a pipe, and quiet on a bad
fd.

`tests/unit/run-core.ss` runs, through `vhc-run --main`: `-s`,
`-s<file>`, `--info`, `-?`, an unknown option and a stats file that
can't be opened; `-s<file>` with exit-success, exit-failure, uncaught
(with cc), killed and panic. Through a linked exe: `-s<file>` and
`--info` (tests/run/core/README.md). A report must be there once, its
lines in order, and its INIT, MUT, GC and EXIT must add up to Total.
`main/rts-args` prints both images.

## (vhc runtime platform)

The C constants the runtime itself uses (spec §14 item 26, D243). It
is not in `vhc/runtime/`: `make build` writes it to
`build/gen/vhc/runtime/platform.sls` with `tools/rts-platform.sh
BOOT_DIR FILE`, and the portable test pass to
`build/portable/gen/…`. The file is only rewritten when its text
changes. The generated file is not in git: the runtime must agree
with the store it runs.

| Names | Value (x86_64 Linux) | From | Used by |
|---|---|---|---|
| `const-sigint` | 2 | HsBaseConfig.h `CONST_SIGINT` | `install-default-signal-handlers!`, `reset-default-signal-handlers!` |
| `const-eintr` | 4 | HsBaseConfig.h `CONST_EINTR` | sched's poll |
| `stg-sig-dfl`, `-ign`, `-err`, `-han`, `-rst` | -1 to -5 | GHC's rts/include/rts/Signals.h | `stg_sig_install` |
| `sigpipe` | 13 | `<signal.h>` | `install-default-signal-handlers!`, `reset-default-signal-handlers!` |
| `sigkill` | 9 | `<signal.h>` | `stg_sig_install` |
| `sigstop`, `sigtstp`, `sigttin`, `sigttou`, `sigcont` | 19, 20, 21, 22, 18 | `<signal.h>` | `shutdownHaskellAndSignal`; `sigstop` also `stg_sig_install` |
| `sig-dfl`, `sig-ign`, `sig-unblock` | 0, 1, 1 | `<signal.h>` | `stg_sig_install`, `shutdownHaskellAndSignal` |
| `sizeof-sigset` | 128 | `sizeof(sigset_t)` | `shutdownHaskellAndSignal`, `stg_sig_install` |
| `sizeof-siginfo` | 128 | `sizeof(siginfo_t)` | the signal handler's buffer |
| `pollin`, `pollout` | 1, 4 | `<poll.h>` | sched's poll |
| `lc-ctype` | 0 | `<locale.h>` (glibc) | `hs-main`'s `setlocale` |

- The `CONST_*` values come from
  `$(BOOT_DIR)/dist/ghc-internal/build/include/HsBaseConfig.h` when
  it is there. A missing name is an error; CRLF and spaces around
  `#` are fine. With no store (`make ci`) they are the script's
  fallback values (x86_64-linux). The file's header says which.
- The rest are always fixed in the script: `make build` must not
  need `cc`, and `$(BOOT_DIR)/src` may not hold GHC's tree
  (`VHC_GHC_SRC`).
- Sizes fixed by the pinned GHC (`RTS_FLAGS` 504, `RTSStats` 376) are
  not here (D242 (3)).

`tests/unit/rts-platform.ss` (not `rt-`: it runs shell commands)
checks:

- no store gives the script's fallback values;
- a fake store gives its `CONST_SIGINT`;
- a store with CRLF and spaces around `#` still works;
- a store without `CONST_EINTR` exits 1;
- a second run leaves the file alone;
- a FILE outside build/, or with `..`, exits 2;
- the script's values against the C headers, through a small C
  program (skipped with no `cc`);
- the `STG_SIG_*` against the installed GHC's `rts/Signals.h` (found
  with `$GHC_PKG field rts include-dirs`);
- the `CONST_*` against `$VHC_BOOT_DIR`'s HsBaseConfig.h when there
  is one (a mismatch says to update the script's fallback);
- the library in build/gen equals a fresh run.

### Tests

`tests/unit/rt-rts.ss` calls each entry through `foreign-call` with
the reps of `base`'s ccall, so the dispatch is tested too: the export
list, the constants, `getMonotonicNSec` (never goes back, moves on
across a 1 ms sleep to a monotonic deadline), the three GC entries
(`(collections)` grows; an old object held by a weak pair survives
`performGC` and dies in the major ones),
`getRTSStats` (376 zero bytes, the 8 after them untouched), the five
slots (reset before and after; 0 leaves one empty, the first set
wins, each slot on its own),
one value from each `void` entry, and the IPE, libdw and `forkOS`
results.

argv in the test process: NULL pointers, both images against
`(command-line)` with their final NULL, the two tables are different, argc
alone (a C int: byte 4 untouched), `set-program-arguments!` raising once argv is in use,
`setProgArgv` from new strings (the full image stays), from the
image's own table, with 0 args, and back. `cmdline->argv`: the last
entries, raw bytes, an empty arg, no final NUL, no `/proc`, too
few entries, an entry that differs and the REPL's `("")` (UTF-8),
no args. `sync-prog-name-to-c!` does nothing without the seed
(`native-lib.ss` tests it with the seed, in a child). At the end it
resets argv (`reset-argv-for-tests!`).

Exit in the test process, with `exit-handler` parameterized and a
fake `flushStdHandles` (a Scheme IO action; the real one is put
back after): the code, flush before exit, no flush when fast, a flush
that raises still exits and an outer `catch#` is not entered, a Chez
error goes through.

A child process (`scheme --script build/test-rts-child/dir/t.ss
MODE …`, under `timeout -s KILL 60`; the dir is removed at the end)
for what needs its own argv, stderr or status: an argv with
a byte that is not UTF-8 comes from `/proc` as it was;
`set-program-arguments!` before the first use; `setProgArgv` changes
the name in messages but not the full argv; the exact text of the
three messages; exit with no `flushStdHandles`, exit 3 after the
flush; SIGTERM gives status 143 (flushed or fast), SIGTSTP and
SIGSTOP give 255.

Signals, on SIGUSR1, SIGUSR2 and 34 only (no signal is sent): the
first call gets DFL, each call gets the old action, two signals are
apart, -1, 0, 32, 33 and 65 give ERR, SIGKILL and SIGSTOP give ERR
for IGN and DFL, a bad spi is a panic and records nothing, a bad
signal comes before a bad spi, the mask is ignored, the reset,
`any-user-handlers?` (one count per signal, IGN and DFL don't count)
and the flag. In a child: RST on SIGINT makes it caught (it was
ignored); IGN on 1 and 64 sets them ignored; at start SIGPIPE is ignored and a write to a closed
pipe gives -1 and `EPIPE`; after `install-default-signal-handlers!`
(twice) SIGPIPE is caught, the write still gives `EPIPE`, and an
exec'd `grep` sees SIGPIPE not ignored.

`tests/unit/rt-signals.ss` (D296) sends signals, so every case runs
in a child process, with a stand-in `runHandlersPtr`: HAN queues one
thread and doesn't run it (no switch); it is unmasked, labelled, gets
the signal and a zero buffer with `si_signo`; RST resets the
disposition and keeps the table entry; a second RST signal queued
before the reset kills (138); IGN and DFL; DFL set before the handler
ran starts nothing; the flag off starts nothing, RST still resets;
`EINTR` in the idle loop starts the thread (`ualarm`); a signal sent
with interrupts off right before main blocks (a 2 s sleeper) starts
its thread at once, in the idle loop's window before `poll`
(D298; fails without the window); two signals at
one event check run in arrival order; no binding: the thread ends;
program start: SIGINT not caught, then RST, one thread, the second
SIGINT gives 130; RST installed again after its reset runs the
handler again; the handler builds no foreign procedure
(`foreign-procedure-cache-count`); IGN set after the signal came
still starts the thread; `reset-signals-for-tests!` puts the
dispositions back; `shutdownHaskellAndSignal` kills by a blocked
signal and flushes Chez's console port first.

Locks: two readers then a writer refused; unlock both, then a writer
gets it and readers don't; other inodes and devices are apart; an id
with no lock gives 1; dev and ino of 2^64-1; one id on two files
unlocks newest first; the reset. The test resets before and after.

Arenas: non-NULL handles that differ; a freed handle is not given
again and stays a Chez error after a `newArena`; sizes 1, 7, 8, 0 and 24 are
8-aligned and don't overlap; 600 8-byte allocs cross a block and read
back; 10000 bytes written end to end; a freed arena is a Chez error
in `arenaAlloc` and `arenaFree`.

The two wrapper entries are tested in `tests/unit/rt-callback.ss`.

## (vhc runtime thread)

`vhc/runtime/thread.sls` holds the thread record (the value of
`ThreadId#`), the main thread, the registry of `listThreads#`, 13
primops, 7 RTS entries, the handler stack's two records, and the
metacontinuation's two records and helpers (D300). It
imports only `(chezscheme)`, so any runtime library may import it.
The source is the same in both variants.

The main thread is made at load. `(vhc runtime sched)` forks, blocks,
preempts and switches threads (D271, D274): it reads and writes the
fields here. `fork#`, `forkOn#`, `yield#`, `delay#`, `waitRead#` and
`waitWrite#` are its primops. `new-thread!` also puts each thread in
the registry that `listThreads#` reads (weak, D103).

`new-thread!` also registers every thread with `thread-guardian`
(unordered). gc drains it after each collection (D295). A thread
comes back once per registration, finished ones too; gc registers
the live ones again. A thread handed back is held by the guardian
until the drain, so a weak pair to it stays intact until then. See
Note [The thread guardian].

### The record

`thread` is a sealed record (GHC's TSO). The fields:

| Field | Value | Written by | GHC |
|---|---|---|---|
| `id` | fixnum from 1, never reused. Main is 1 | `new-thread!` | `id` |
| `label` | `#f` or a bytevector | `labelThread#` | `label` |
| `status` | `threadStatus#`'s first result, GHC's code | sched's `block!` (the block reason), `wake!` and a round's `wake-to-front!` (running), `thread-exit!` (finished, died), `reset-scheduler!` | `what_next`, `why_blocked` |
| `mask` | 0 unmasked, 1 uninterruptible, 2 interruptible (`getMaskingState#`) | the mask primops, `catch#`'s landing, `catchSTM#`'s landing, a retry landing in `catchRetry#` or `atomically#`, `reset-haskell-state!` | `flags` (BLOCKEX, INTERRUPTIBLE) |
| `handlers` | handler frames (`catch#`, `atomically#`, `catchRetry#`, `catchSTM#`; the last three with an STM tag as handler, D285; mask frames, with the mask tag, D302), innermost first; `'()` for none | `catch#`, `atomically#`, `catchRetry#`, `catchSTM#` (push and pop), the mask primops and `catch#`'s `handle` (mask frames), thunk's `resume!` (copies), cont's `control0#` (cut) and resume (copies), sched's `restart-from!`, `deliver-to!` and `raise-in!`, gc's `run-pending!` (hides and puts back the list), `reset-haskell-state!`, `kill-stale!` | the stack frames |
| `saved-head` | the update-list head while the thread is not running; `#f` | sched's switch (`switch-out!`, `switch-in!`), `reset-scheduler!` | - |
| `errno` | the thread's errno (D115) while it is not running; 0 at start | sched's switch | `saved_errno` |
| `alloc-counter` | an exact integer, the bytes left. Other threads start at 0. The main thread runs from the start, so its field is seeded with the bytes allocated at load, and its first get gives about 0 | `setThreadAllocationCounter#`, `setOtherThreadAllocationCounter#` | `alloc_limit` |
| `trec` | `#f` outside a transaction; stm's `trec` record while `atomically#` runs | `atomically#`, `catchRetry#`, `catchSTM#`, sched's `restart-transaction!`, `deliver-pending!` (through stm's abort hook) and `raise-in!` (a thread that dies), `reset-haskell-state!` | `trec` |
| `alloc-limit?` | `#t` if the allocation limit is on; `#f` at start. sched reads it (its "The allocation limit") | `rts_enableThreadAllocationLimit`, `rts_disableThreadAllocationLimit` | `flags` (TSO_ALLOC_LIMIT) |
| `cont` | `#f` while the thread runs or is done. Else what sched calls with the wake value to resume it: the `call/1cc` continuation of a suspended thread, or the start procedure of one that never ran | sched (`fork!`, `suspend!`, `switch-in!` clears it, `thread-exit!`, `run-main-thread!`) | the stack |
| `blocked-on` | `#f`, or what the thread waits on: its waiter in an MVar's queue (the waiter points to the MVar) or in a thunk's `blackhole-waiters` record, a TVar list, a `throwto-msg` (`throwTo`), `'delay`, `'read`, `'write`, `'foreign` | sched's `block!` and `wake!` | `block_info`, `_link` |
| `wake-value` | what the waker hands over; 0 for none | sched's `wake!`; `switch-in!` passes it to `cont` and clears it | the value on the stack |
| `pending` | async exceptions thrown at the thread: a list of `throwto-msg` records, first to deliver first; `'()`. sched's safe points deliver them (Note [Delivery]); `killThread#` on the thread itself puts its entry at the front; `throwTo` to it adds at the front too (LIFO, GHC's `blockedThrowTo`), but after a raised first entry (sched's Note [Delivery]) | `new-thread!`, `reset-scheduler!` (both `'()`), sched's `queue-throwto!`, `deliver-pending!` (pops the first), `throw-to-self!`, `raise-async-self!` | `blocked_exceptions` |
| `blackhole` | the thread's own blackhole (owner: the thread). Always set | `new-thread!` | - (GHC's blackhole points to the TSO) |
| `metacont` | the metacontinuation (D57, D300): `prompt-frame` records, top first; `'()` for none | `new-thread!`, `reset-scheduler!` and `kill-stale!` (all `'()`), cont (`prompt#`, its exit, `control0#`, the resume), the four landings (`pop-to-frame!`) and sched's `restart-from!` (`cut-metacont!`) | the stack's prompt frames |
| `wake-at`, `fd` | `#f`, or the end of a `delay#` (monotonic ns, an exact integer) / the fd of `waitRead#`, `waitWrite#` | sched's `delay#`, `waitRead#`, `waitWrite#`; cleared at the wake and by `remove-from-waiters!` | `block_info` |
| `locked?` | `#t` for a `forkOn#` thread; `threadStatus#`'s third result | sched's `fork-on!` | `TSO_LOCKED` |

- `status` holds GHC's number, not a symbol: it is what `base`
  decodes. Constants: `status-running` (0, NotBlocked),
  `status-blocked-on-mvar` (1, BlockedOnMVar),
  `status-blocked-on-black-hole` (2, BlockedOnBlackHole),
  `status-blocked-on-read` (3, BlockedOnRead),
  `status-blocked-on-write` (4, BlockedOnWrite),
  `status-blocked-on-delay` (5, BlockedOnDelay),
  `status-blocked-on-foreign-call` (10, BlockedOnCCall) and
  `status-blocked-on-foreign-call-interruptible` (11,
  BlockedOnCCall_Interruptible; both set by sched's safe-call hooks),
  `status-blocked-on-msg-throw-to` (12, BlockedOnMsgThrowTo; set by
  `killThread#` when the thrower blocks), `status-blocked-on-mvar-read` (14, BlockedOnMVarRead),
  `status-finished` (16, ThreadComplete), `status-died` (17,
  ThreadKilled). sched's `block!` takes the code, `wake!` sets 0.
  The table is in "(vhc runtime sched)", Status codes.
- `saved-head`: while a thread runs, thunk's `update-list-head` is
  the live one (the capability's cache, §8.2). sched's switch saves
  the head there when the thread stops, and puts it back when it runs
  again.
- `errno` works the same way: while a thread runs, the live errno is
  ffi's `errno-cell`, the per-capability cache (§8.7, D245), which
  `foreign-call` reads and writes around C calls. The field holds the
  saved value while the thread is not running.
- `alloc-counter` counts down, as GHC's. "Allocated so far" is
  `(+ (bytes-allocated) (bytes-deallocated))`: `(bytes-allocated)`
  alone is the heap size and drops at each GC. While the thread is
  not running the field holds the raw bytes left (what
  `setOtherThreadAllocationCounter#` stores). While it runs it is an
  offset (the main thread's field is seeded at load, as GHC's
  `alloc_limit` is 0 at creation): `setThreadAllocationCounter# c` stores `c` plus the bytes
  allocated so far, and `stg_getThreadAllocationCounterzh` gives the
  field minus them, wrapped to Int64. The "Other" versions on the
  running thread act as the self ones (GHC's ignore the nursery:
  off by up to a block). sched checks it against 0 (its "The
  allocation limit"). sched's switch re-bases it
  (`save-alloc-counter!`, `load-alloc-counter!`).
- `handlers` holds `handler-frame` records (below).
- `trec` is a thread field, not a variable in stm, so that
  `reset-haskell-state!` (control) can clear it. M4 changes what it
  holds (a redo log), not the field.

The record has every field M4 needs: it is final for S04 and S05.
M12 adds a bound flag. See Note [The metacontinuation] for the prompt
frames.

The `blackhole` record is here too (uid `vhc:blackhole`, field
`owner`), so `new-thread!` can make one per thread. thunk writes it in
a thunk's `code` (Note [Blackholes and waiters] in `thunk.sls`).

The main thread is not exported. The running-thread variable holds
it while it runs; sched and the registry hold it weakly, so a
blocked, unreachable main thread can be collected (§8.6, D103).

### Exports

| Export | What it is |
|---|---|
| `haskell-thread?`, `thread-id`, `thread-FIELD`, `thread-FIELD-set!` | the record. The predicate is not `thread?`: `(chezscheme)` has that name. No `make-thread`. `alloc-limit?` has only the reader, `thread-alloc-limit?`: the RTS entries set it |
| `(new-thread!)` | a fresh thread: next id, no label, running, unmasked, no handlers, errno 0, counter 0, no transaction, no limit, no `cont`, not blocked, wake value 0, its own blackhole. It goes in the registry. One window (D275). For sched's `fork!` and the tests |
| `(reset-thread-registry! t)` | the registry then holds only `t`, and every other thread becomes dead (status 17, no `cont`, not blocked, no pending, trec, handlers or metacont), so a later hand-back is dropped (the reset rule, D295). For sched's `reset-scheduler!` (the tool rule) |
| `(drain-unreachable-threads!)` | the threads the guardian handed back since the last call, in its order. One window per read. Kills nothing. For gc's step |
| `(register-thread! t)` | registers `t` with the guardian again, in a window. For gc, after a hand-back that leaves `t` alive |
| `(all-interrupts-on!)` | the disable count to 0, whatever windows are open. sched and thunk call it before a Chez error |
| `make-blackhole`, `blackhole?`, `blackhole-owner` | a thread's blackhole: what a thunk's `code` holds while the thread evaluates it. The owner is the thread, or `#f` for thunk's no-thread blackhole. Sealed |
| `(save-alloc-counter! t)`, `(load-alloc-counter! t)` | the switch's re-base of `alloc-counter`: to the raw bytes left, and back to an offset |
| `status-running`, `status-blocked-on-mvar`, `status-blocked-on-black-hole`, `status-blocked-on-read`, `status-blocked-on-write`, `status-blocked-on-delay`, `status-blocked-on-stm`, `status-blocked-on-foreign-call`, `status-blocked-on-foreign-call-interruptible`, `status-blocked-on-msg-throw-to`, `status-blocked-on-mvar-read`, `status-finished`, `status-died` | the status codes: 0, 1, 2, 3, 4, 5, 6, 10, 11, 12, 14, 16, 17 |
| `make-handler-frame`, `handler-frame?`, `handler-frame-handler`, `-head`, `-mask`, `-escape`, `-depth`, `-outer` | a `catch#` frame: the handler, the update-list head and the mask at the push, the `call/1cc` escape, the metacontinuation depth at the push (`metacont-depth`, written at every push), and `outer`, the handler list under the frame. The handler is an STM tag in the frames of `atomically#`, `catchSTM#` and `catchRetry#` (D285), and the mask tag in a mask frame, whose escape is `#f` (D302). The landings pop to `outer` (D300). Immutable: a resume copies frames, it never changes one. Sealed, uid `vhc:handler-frame-4` |
| `(copy-handler-frames frames heads masks dm hs)` | for a resume: `hs` with a copy of each of `frames` (top first) on top, with the given head and mask (`heads`, `masks`: lists parallel to `frames`), `depth + dm`, and `outer` the list under the copy. Pure |
| `(splice-handler-frames! t frames heads masks dm)` | `t`'s handlers := `copy-handler-frames` of them. In the caller's window. For cont's and thunk's resumes (D302) |
| `mask-frame-tag`, `(mask-frame? f)` | the mask frames' tag (a private sealed record, uid `vhc:mask-frame-mark`) and its test. control pushes and pops mask frames; every walker of the handler list passes them (D302) |
| `(landing-frame t r)` | the frame a landing pops: the thrown's frame for a `thrown` `r`, else the top one. Reads only |
| `(pop-to-frame! t f)` | a landing's pop: handlers := `f`'s `outer`, metacont cut to `f`'s depth. In the caller's window |
| `make-thrown`, `thrown?`, `thrown-frame`, `-payload`, `-message` | what an escape gets: the frame it aims at, the Haskell exception value, the message. Sealed, uid `vhc:thrown` |
| `make-prompt-tag`, `prompt-tag?`, `prompt-tag-id` | `newPromptTag#`'s value, compared with `eq?`. `id` is for printing and the tests (cont hands them out from 1). Sealed, uid `vhc:prompt-tag` |
| `make-prompt-frame`, `prompt-frame?`, `prompt-frame-tag`, `-outer`, `-head`, `-hdepth`, `-mdepth`, `-mask`, `-trec` | a `prompt#` frame: the tag, the outer continuation (`call/cc`), and the thread's head, handler count, mask and trec at the push; `mdepth` is its own depth (the frames under it + 1). Immutable, sealed, uid `vhc:prompt-frame` |
| `(make-end-of-region-frame outer head hdepth mdepth mask trec)`, `(end-of-region-frame? f)` | the frame a resume pushes under the region's copies: a prompt frame with a private tag (id 0), so it never matches a user tag |
| `(metacont-depth t)` | 0 for none, else the top frame's `mdepth`. O(1) |
| `(push-prompt-frame! t f)`, `(pop-prompt-frame! t)`, `(cut-metacont! t depth)` | push; pop and give the top (none: a Chez error); drop the frames whose `mdepth` is above `depth`. In the caller's window (count 1 or more) |
| `(find-prompt-frame t tag)` | two values: the innermost frame with `tag` (or `#f`), and the frames above it, top first. In the caller's window |
| `(copy-prompt-frame f head mask trec dh dm)` | a copy for a resume: the same tag and outer, the given head, mask and trec, `hdepth + dh`, `mdepth + dm`. Pure |
| `(splice-prompt-frames! t frames heads masks trec dh dm)` | pushes `copy-prompt-frame`s of `frames` (top first), bottom first, with `heads` and `masks` (lists parallel to `frames`). In the caller's window. For cont's and thunk's resumes (D302) |
| `make-throwto-msg`, `throwto-msg?`, `throwto-msg-source`, `-target`, `-payload`, `-message`, `-raised?` | one async exception (GHC's `MessageThrowTo`): the thrower or `#f` (the runtime's own), the target thread, the payload (not forced), the message, and `raised?`: `#t` when GHC would have raised it at the throw (`raiseAsync`), so the target only has to take it at its next step (at most one, always first; sched's Note [Delivery]). `pending` holds them; a thrower blocked in `throwTo` has its entry in `blocked-on`. Sealed, immutable, uid `vhc:throwto-msg-2` |
| `(current-thread)`, `(set-current-thread! t)` | read and write the running thread. A top-level variable, like the update-list head (D38). At load it is the main thread; `#f` while sched itself runs. The setter is for sched and the tests |

### Primops and RTS entries

The contract is primops-int's: `State#` args are dropped, a tuple is
the `values` of its non-zero parts, no non-zero part is one
unspecified value.

| Primop | Procedure | Returns |
|---|---|---|
| `myThreadId#` | `(prim:myThreadId^)` | the current thread |
| `threadStatus#` | `(prim:threadStatus^ t)` | `(values status 0 locked)`: the status code, capability 0 (one capability), locked 1 for a `forkOn#` thread, else 0. Any thread, not only the current one |
| `labelThread#` | `(prim:labelThread^ t bv)` | stores `bv` itself, no copy (GHC's `labelThread`). Any thread |
| `threadLabel#` | `(prim:threadLabel^ t)` | `(values 1 bv)`, or `(values 0 0)` with no label (GHC gives a NULL; `base` never reads it) |
| `listThreads#` | `(prim:listThreads^)` | the registry's threads, newest first (by id), a fresh vector each call. `Array#` is a vector (§8.3). Finished threads stay until collected. See "(vhc runtime sched)", listThreads# |
| `isCurrentThreadBound#` | `(prim:isCurrentThreadBound^)` | 0 (GHC's non-threaded RTS) |
| `noDuplicate#` | `(prim:noDuplicate^)` | a no-op: one capability |
| `par#` | `(prim:par^ x)` | 1. `x` is not forced |
| `spark#` | `(prim:spark^ x)` | `x`, unforced |
| `getSpark#` | `(prim:getSpark^)` | `(values 0 0)`: the pool is empty. The second value is a filler; `base` reads it only when the first is not 0 |
| `numSparks#` | `(prim:numSparks^)` | 0 |
| `setThreadAllocationCounter#` | `(prim:setThreadAllocationCounter^ c)` | stores `c` plus the bytes allocated so far in the running thread |
| `setOtherThreadAllocationCounter#` | `(prim:setOtherThreadAllocationCounter^ c t)` | `c` first, as GHC. The self version if `t` runs, else stores `c` raw |

| RTS entry | C type | Returns |
|---|---|---|
| `(rts:rts_getThreadId t)` | `StgThreadID (StgPtr)` | the id |
| `(rts:eq_thread a b)` | `bool (StgPtr, StgPtr)` | 1 if `eq?`, else 0 |
| `(rts:cmp_thread a b)` | `int (StgPtr, StgPtr)` | 0 if `eq?`, else -1 or 1 by id (`rts/Threads.c`) |
| `(rts:stg_getThreadAllocationCounterzh)` | `I64 ()` | the field minus the bytes allocated so far, wrapped to Int64 |
| `(rts:stg_getOtherThreadAllocationCounterzh t)` | `I64 (gcptr)` | the self version if `t` runs, else the raw field |
| `(rts:rts_enableThreadAllocationLimit t)` | `void (StgPtr)` | sets `t`'s `alloc-limit?` |
| `(rts:rts_disableThreadAllocationLimit t)` | `void (StgPtr)` | clears it |

`base` calls `rts_getThreadId`, `eq_thread`, `cmp_thread` and the two
limit entries by `ccall unsafe` (GHC.Internal.Conc.Sync,
AllocationLimitHandler). Compiled code reaches them through the
`rts:` dispatch of `foreign-call`, which passes the `ThreadId#` args
as Scheme objects. The two counter entries are primcalls
(`GHC.Internal.Prim.Ext`, `AllocationLimitHandler`).

Differences from GHC, mostly from "one capability":

- `listThreads#`'s order after a collection: GHC's then goes by
  generation; here it stays newest first.
- `threadStatus#`'s capability is always 0, as GHC with one
  capability (`forkOn 3` too).
- The allocation limit is checked less often than GHC's (sched's
  "The allocation limit", spec §11).
- `setOtherThreadAllocationCounter#` on the running thread ignores
  the nursery, as the self version (GHC's is off by up to a block).
- No spark pool: `par#` and `spark#` drop the spark, `getSpark#` is
  `(values 0 0)`, `numSparks#` is 0. Sparks are optional work.

Not here: `fork#`, `forkOn#`, `yield#`, `delay#`, `waitRead#` and
`waitWrite#` are sched's, `killThread#` is async's. `prompt#`,
`control0#`, `newPromptTag#` are cont's.

### Tests

`tests/unit/rt-thread.ss`: the export list, the main thread's fields,
`new-thread!` ids, `set-current-thread!` and `myThreadId#`, the two
handler-stack records, each primop's values (the locked bit too),
labels kept by reference, `listThreads#` newest first and fresh each
call, `reset-thread-registry!` and the reset rule, the thread
guardian (a dropped thread comes back once, again after
`register-thread!`, and is gone after the drain), the RTS entries, the limit
flag, the sparks, the allocation counters (counts down, never up
across a GC, raw on another thread, Int64 wrap, "Other" on the
running thread), the mutable slots round-trip (a bignum alloc
counter), and the metacontinuation's records and helpers (uids,
immutable frames, the copiers, `landing-frame`, `pop-to-frame!`, the
list helpers in a window, `kill-stale!` clears `metacont`), and
`mask-frame?` and the two splice helpers (D302).
`tests/unit/primops-contract.ss` checks the arity and result count of the 13 primops against the table: its
`special-args` gives them a thread where they need one.
`tests/run/core/control/` runs `myThreadId#` and `threadStatus#` as
compiled Core.

`tests/unit/rt-thread-status.ss` reads `threadStatus#`,
`listThreads#` and the labels of other, real threads. The rest of
sched's tests: "(vhc runtime sched)", Tests.

Shared thunks: sched's switch also sets thunk's `the-blackhole`
(`switch-blackhole!`), and `block-on-blackhole!` (thunk's block hook)
moves the owner to the front of the run queue before it blocks.
`tests/unit/rt-thunk-threads.ss` (a thunk forced by two threads, a
raise in it, its owner dying, `<<loop>>` per thread, 1000 waiters,
the wake order, the promote, a second block, orphans, the S02 hook,
the errors, D103); the D103 tests use rt-util's `thread-gone?`
(`gc!`, drain the guardian, `gc!`); `tests/run/core/blackhole/` (the wake order and
the promote, checked with GHC 9.14.1).

## (vhc runtime control)

`vhc/runtime/control.sls` holds `catch#`, `raise#`, `raiseIO#` and
the mask primops (spec §8.2, §8.6). It imports exception, thunk, thread, apply,
data (for `display-exception-text`) and sched (`reset-scheduler!`,
two names for `handle-uncaught!`, and `deliver-pending!`). The
source is the same in both variants. The checker checks it
(`--no-types`).

| Primop | Procedure | Returns |
|---|---|---|
| `catch#` | `(prim:catch^ io handler)` | `io`'s result, or the handler's. One value |
| `raise#` | `(prim:raise^ e)` | never |
| `raiseIO#` | `(prim:raiseIO^ e)` | never. The same as `raise#` (GHC's `stg_raiseIOzh` jumps to `stg_raisezh`) |
| `maskAsyncExceptions#` | `(prim:maskAsyncExceptions^ io)` | `io`'s result, run with mask 2. One value |
| `maskUninterruptible#` | `(prim:maskUninterruptible^ io)` | `io`'s result, run with mask 1. One value |
| `unmaskAsyncExceptions#` | `(prim:unmaskAsyncExceptions^ io)` | `io`'s result, run with mask 0. One value |
| `getMaskingState#` | `(prim:getMaskingState^)` | the thread's mask: 0, 1 or 2. One value |

It also exports `(reset-haskell-state!)`: no frame, the head `#f`,
unmasked, no transaction. See the tool rule below. And two helpers
for stm's landings, which are not primops: `(re-raise-update-in-window!
stop payload message)` (below; `re-raise-update!` is the same in its
own window) and `(restore-mask! t m)` (a safe point
for async exceptions, so every writer that restores the mask uses
it).
`vhc-run` uses `re-raise-update!` too (the tool rule, below). And
one for tools, `(display-exception-text payload)` (below). And
`(handle-uncaught! c fallback)` for a `base-exception-handler`
(below).

One mechanism for every Haskell exception: the thread's handler stack
(`thread-handlers`, innermost first) and a `call/1cc` escape per
frame. No `guard`, no `with-exception-handler`: Chez builds them on
`dynamic-wind`, which the runtime keeps out (D46), and M4's switches
would have to wind.

### The frame and the landing

`catch#` pushes a `handler-frame` (the handler, `(update-list-head)`,
the thread's mask, the escape `k`, `metacont-depth`, the list under
it as `outer`) inside `call/1cc`, then runs
`(apply1 (whnf io) 0)`. `io` and `handler` may be thunks: lowering
never forces a primop's lifted args. `io` is forced after the push,
as GHC does, so a raise while forcing it is caught by this frame.
The push reads `(current-thread)` and the list in one window (D300
(6)): inside a thunk a delivery can come just before the push, and a
resumer of that thunk must push on its own list.

Every raise goes through `raise-haskell-exception`, which writes the
handler's mask and calls the innermost frame's `k` with a `thrown`
record. The code after `call/1cc` is the one landing for a normal
return and an escape. It reads `(current-thread)` again and works on
that thread, not on the one seen at entry: a resumed computation can
land in another thread (D278 (2)). `handle` takes no thread for the
same reason, and every `restore-mask!` call passes
`(current-thread)`. `atomically#`, `catchRetry#` and `catchSTM#`
land the same way.

1. pop the frame (`pop-to-frame!`): the frame is the thrown's, or
   the top one on a normal return; the handlers become its `outer`
   and the metacontinuation is cut to its `depth` (D300);
2. normal return: return the value. The mask is not touched;
3. a `thrown`: the re-raise update (below), the head back to the
   frame's, the mask, then the handler: `(apply2 (whnf handler) e 0)`.
   The handler is forced after the mask is set, so it is forced
   masked, as GHC enters it.

An async exception lands the same way: sched's `deliver-pending!`
freezes the thunks above the frame, cuts the head to the frame's,
writes the mask and calls the same `k` with a `thrown`. So the
re-raise walk is empty then.

`thrown` is a sealed record no Haskell value can be, so the test
can't confuse the two.

### The re-raise update

Every thunk on the update list from the head down to the frame's
recorded head was under evaluation when the exception escaped. Each
gets one shared code procedure that raises the same payload and
message again (GHC's `raiseExceptionHelper` and `stg_raise`), and a 0
in `s1`. `thunk-state` then says `unevaluated`. Forced again, it
raises the same exception (`eq?` payload), never `<<loop>>`. The
procedure is made only when a thunk needs it. The frame's own head is
not touched: it is the thunk whose code runs the `catch#`, or `#f`.
A thunk whose code is a waiters record that holds the thread's
blackhole gets the same, and its waiters are woken in the same window.
A thunk this thread resumed (`resumed`, owner the thread): it and the
outer thunks of its run (`outer` down to the record's `stop`) all get
the raise code, and the record retires (its waiters wake and raise).
GHC keeps the outer thunks as `AP_STACK`s, which raise when entered:
no handler can sit between two thunks of one run, so the result is the
same. A `#f` before the frame's head, or any other state on the walk
(frozen, another thread's blackhole or resumed record), is a Chez
error.

The whole walk and the head cut are one interrupt window, as GHC's
`raiseExceptionHelper` is atomic in the RTS (D288). Between two thunks
a switch could let the switch-in hook restart a transaction, or a
delivery could come, and both freeze from the head, over thunks that
have the raise code already: a Chez error. `(re-raise-update-in-window!
stop payload message)` runs in the caller's window (count 1 or more,
left as it is): the `catch#`, `atomically#` and `catchSTM#` landings
use it. `(re-raise-update! stop payload message)` is the same in a
window of its own (count 0 at entry and exit): `handle-uncaught!` and
the tools. The raise funnel and `deliver-pending!` escape at count
1, and each landing takes that window over: its first form,
exception's `take-landing-window!`, leaves the count at exactly 1 (a
raise and a delivery come at 1; a retry, the re-run marker and a
normal return at 0). So nothing runs between the raise and the walk,
not even a restart, which ignores the mask. The calls inside (`wake-thunk-waiters!`,
`retire-record!`, `wake!`) nest their windows and never block. A walk
of 10⁵ thunks is one window of about 0.25-0.28 ms. See Note [The
re-raise update] in the source.

### The mask

As GHC's `stg_raisezh`: the handler runs masked. Interruptible (2),
unless the saved mask was uninterruptible (1 stays 1). The raise
funnel writes this mask before the escape (D278 (4)); `handle`
writes it again, which changes nothing. If the saved mask was 0,
the handler runs under a mask frame (pushed in the landing's window)
that goes back to 0 when it returns, so then the handler call is not
in tail position (GHC pushes an unmask frame too, D302). If the
saved mask was not 0, the handler call is a tail call. A raise out
of a handler lands at an outer frame, which sets its own mask.
Observable in M3 only through `getMaskingState#` inside a handler.

### One value

`catch#` returns one value. GHC says the result of `catch#` must fit
one machine word (primops.txt, "RuntimeRep polymorphism in
continuation-style primops"). Several values returned to the landing
is an error or undefined. Code must not
route an unboxed tuple through `catch#`. The mask primops and
`keepAlive#` (in (vhc runtime weak)) follow the same rule.

### The mask primops

`maskAsyncExceptions#` sets the thread's mask to 2,
`maskUninterruptible#` to 1, `unmaskAsyncExceptions#` to 0, whatever
it was before (as GHC: a raw `maskAsyncExceptions#` from 1 gives 2;
`base`'s `mask` reads the state first and never does that). The
values are `getMaskingState#`'s: 0 unmasked, 1 uninterruptible, 2
interruptible.

Each one (the helper `with-mask`):

1. in one window: pushes a mask frame (`push-mask-frame!`) that goes
   back to the old mask, and sets the new one; to 0 it checks the
   allocation limit and raises a pending async exception there,
   before `io`. One window: inside a thunk a delivery between the
   push and the write would let a resumer write the old thread's
   mask (D300 (6));
2. forces `io`, so a thunk `io` is evaluated under the new mask, as
   GHC applies it;
3. runs `(apply1 io 0)`;
4. on normal return, `pop-mask-frame!`: pops the top frame (a mask
   frame, else a Chez error) and goes back to the mask read from the
   frame, in a window, delivering at 0 as `restore-mask!`. When the
   frame's mask is the current one it writes nothing and does not
   look at the pending list. This is GHC's return frame
   (`stg_*_ret`).

A mask frame is a `handler-frame` with thread's `mask-frame-tag` in
the handler slot, escape `#f` and the mask to go back to (D302). One
is pushed at every call, also when the mask stays, as GHC
(`Exception.cmm` 161-275). The mask lives in the frame, not in a
closure, so a `control0#` resume can re-base it (cont's rules 2 and
3) and a frozen thunk's resume can put a copy on the forcer (thunk's
Note [Resuming]). The raise funnel, `deliver-pending!`,
`has-handler-frame?`, `retry#` and the STM landings on a retry pass
mask frames; a landing pops to its frame's `outer`, which drops the
mask frames above it. A Scheme-level escape out of a mask primop
leaves its frame, as a `catch#` frame (the tool rule). A loop through
a mask primop in tail position grows the Chez stack.

An exception passing through needs nothing here: the `catch#` frame
saved the mask at the push, and its landing restores it. This gives
GHC's state (GHC replays the mask frames it crosses) because of one
invariant: **every IO action returns normally with the mask it was
entered with**. The mask primops restore it, the `catch#` landing ends
at the saved state, and `reset-haskell-state!` is for tools only.
Every new writer of the mask (STM's `catchSTM#`, a resume) must save
and restore it the same way. stm does.

Pending async exceptions are delivered (sched's `deliver-pending!`,
Note [Delivery]) when the mask goes to 0: at
`unmaskAsyncExceptions#`'s entry, and in `pop-mask-frame!` and
`restore-mask!` when they write 0 (after a mask primop called from
unmasked code, and after a handler whose saved mask was 0). Inside a
transaction too: the delivery aborts it (D290). Before it looks,
each of them (`with-mask` at 0, `pop-mask-frame!`, `restore-mask!`)
checks the allocation limit (sched's `check-alloc-limit!`): a thread
over it gets `AllocationLimitExceeded` queued, so it is raised there
(D283).
The landing itself delivers nothing: the handler runs masked. The
write and the look are one window: write 0 first, then look at the
queue (GHC's `stg_unmaskAsyncExceptionszh`). GHC looks at unmask only
when the thread was masked; ours looks at mask 0 too, so a pending
exception there is raised a few steps earlier (not observable).
`fork#` copies the parent's mask.

### The tool rule

A Chez error or a panic is a plain Scheme `raise`: it never looks at
the frames, so it passes every `catch#`. So does a Haskell raise in a
handler with no frame left. Such an escape leaves the frames it
crossed on `thread-handlers`, the head where it was, and the mask as
it was.

A crossed frame's escape is still live. So the next Haskell raise
resumes the dead `catch#`'s continuation: its handler runs and
whatever followed that `catch#` runs again, silently. No error says
so. A landing pops to its frame's `outer`, and on a normal return its
frame is the top one (D300). So after such an escape inside a live
`catch#`, its normal return pops a stale frame and its own stays:
stale frames stay until the reset.

The rule: code that catches at the Scheme level must call
`(reset-haskell-state!)` before it runs more Haskell code. It clears
the handlers, the head, the mask and the transaction (`thread-trec`):
a Chez error inside `atomically#` leaves the thread in the
transaction, and every later `atomically#` would raise
`NestedAtomically`. It just drops the transaction: none of its
writes reached the TVars (the log, in "(vhc runtime stm)"). GHC would
abort the process there. Tools call `prim:catch^` with Scheme lambdas,
`(lambda (s) …)` and `(lambda (e s) …)`: there is no second entry
point.

`vhc-run` catches each NAME's raise at the Scheme level. For a
Haskell exception, it first calls `(re-raise-update! #f payload
message)`: each thunk left under evaluation raises the same exception
again, as a `catch#` around the NAME would do. So a later NAME that
shares one prints the exception again, not `<<loop>>`. It does not
wrap the NAME in `prim:catch^`: the handler gets only the payload,
and without `base` the message is all there is to print. Then it
calls `(reset-haskell-state!)`. A Chez error or a panic gets the
reset only. `tests/run.ss` resets after each test file. It also
calls gc's `reset-gc-for-tests!` (no pending C work, the deadlock
hooks off) and rts's `reset-exit-for-tests!` (the exit's C finalizer
hook back to the no-op, the deadlock exit not started): a file that
crashed could leave them set. `reset-haskell-state!` doesn't clear
them: `hs-main` runs Haskell code after it (the exit's flush).

`(reset-haskell-state!)` resets the scheduler first
(`reset-scheduler!`): the main thread is current again, the run queue
is emptied and its threads are dropped, main's pending async
exceptions are dropped, the timer is off, the stack limit is 0
(hs-main sets `-K` after), ffi's C finalizer count is 0, and
callback's levels are dropped (its reset hook). Thunks frozen by an async
exception stay frozen: they are garbage once nothing holds them. A main that
is not current is taken as switched out (its fields hold its head,
errno and counter).

### Uncaught raises in threads

Every thread sched starts runs in an empty continuation (Note [The
empty continuation] in prims): no guard of the caller is on its
stack. So a raise it doesn't catch goes to `base-exception-handler`.
In a program `hs-main` sets it; a tool that forks sets it too (`vhc-run`
before its first NAME, `rt-sched.ss`). Set it, don't parameterize
it: a parameterize is undone in the empty continuation.

`(handle-uncaught! c fallback)` is the part every such
handler shares. A Haskell exception in a forked thread (not the main
one) gets the re-raise update with stop `#f` (each thunk the thread
left under evaluation raises it again, GHC's `raiseExceptionHelper`),
then the thread ends with status died (17), silently: `forkIO`'s
`childHandler` has already printed it in Haskell. Anything else goes
to `(fallback c)`: a Chez error, a panic, a raise in the main thread,
a raise with no thread current (the scheduler's own errors), and a
raise in the update. It lives here, not in sched, because it needs
`re-raise-update!`.

A base handler must never raise: in the internal variant Chez's
default handler stack is circular, so it would be called again; in
the portable one the raise reaches the first forker's handlers. So
`handle-uncaught!` guards the update, and each fallback guards
its own work (`hs-main`'s, `vhc-run`'s).

### Printing an uncaught exception

`(display-exception-text payload)` is `displayException payload` as a
Scheme string when `base` is loaded, else `#f`. It looks up two
names (exception's `display-exception-name` and
`some-exception-dict-name`), applies the selector to the
`Exception SomeException` dictionary, then the method to the payload.
A symbol payload gives `#f` too: it is a placeholder. A runtime raise
whose `base` name is not loaded gives one even when these two names
are (`base` loaded in part). Any other payload must be a
`SomeException`, as `base`'s `throw` gives: compiled code does not
check it. The `String` is forced char by char: a
Char is its code point, one that is no Scheme char (a surrogate) is
U+FFFD, and past 10000 chars `...` ends the text (an infinite
`String` must not hang the tool). It runs Haskell code, so it can
raise: the caller does the tool rule first and catches around it.
`vhc-run` falls back to the message then.

M4: in `vhc-run`, `re-raise-update!` runs inside the catcher. If it
raises (a frozen or resumed thunk), nothing catches that, and
`vhc-run` stops with an internal error.

### Differences from GHC

- The handler stack is a list in the thread record, not stack frames.
  A frame records the head and the mask instead of GHC's walk over
  mask frames: the final state is the same.
- An uncaught exception with no frame (tools only: `runMainIO` always
  has one) kills no thread: it is a Scheme `raise`. The thunks are
  updated only if the tool asks (`re-raise-update!`, as `vhc-run`
  does).
- `catch#` returns one value by construction (GHC: by restriction).
- The mask frames are pushed as GHC's, also when the mask does not
  change (D302). GHC pops the frame on top when it would set the
  state being set now (mask from unmasked over a `mask_ret`, unmask
  over an `unmask_ret`), so `mask`/`restore` alternation stays flat.
  That is not ported (spec §11): a Chez procedure can't see its
  caller's frame through documented Chez. So deep mask/unmask
  alternation in tail position grows the Chez stack (heap memory, not
  a crash), and inside a `control0#` region `unmask (block X)` keeps
  both frames: X resumes at `block`'s mask, not the resumer's.
- Panics are a Scheme condition, not a process abort.
- An uncaught exception prints `displayException`'s text (in
  `vhc-run`). GHC's default uncaught handler prints
  `displayExceptionWithInfo`: the exception's type and its context
  too.

The landing writes the handler stack and the update-list head with
no interrupt window. With preemption only, that is fine: the handler
stack and the mask are the current thread's own (through
`current-thread`), the head is a per-capability cache that the
switch moves, and the thunks have their own windows (D273). An async
delivery freezes down to the frame's head and writes the mask before
it calls the frame's escape with a `thrown`; the landing is the same.
Both funnels write the mask before the escape, so a switch inside
the landing can't deliver a second exception at the old mask
(D278 (4)).

### Tests

`tests/unit/rt-control.ss`: the exports, a normal return (one value,
`io` as a thunk), `raise#` and `raiseIO#` (payload `eq?`, an unlifted
payload, the handler as a thunk), nested catches, a raise in a handler,
a raise with no frame left, the re-raise of a shared thunk (both
thunks `unevaluated`, one shared code, forced again gives the same
payload, no `<<loop>>`), `divZero` and `<<loop>>` caught, `catch#`
inside a thunk, a raise through `let-values`, a Chez error and a panic
passing through, `reset-haskell-state!` dropping a stale frame and
clearing the transaction, the tool's re-raise update after a raise
with no frame, `display-exception-text` (no `base`, the text, thunks
forced, U+FFFD, the 10000-char cap, a raise inside goes out), the
mask rule (the handler forced masked too), and 10000 nested and 10000
sequential catches. The mask primops: `getMaskingState#`, every old
state with every primop (`io` sees the new mask, one value, the old
mask after, a thunk `io` forced under the new mask), nesting as GHC
(and `base`'s `mask` written in Scheme), the mask after a caught
exception in eight nesting orders, a raise with no frame through a
mask, the depth grows for 1000 and 100000 calls in tail position
when old = new (a mask frame each, D302; `inspect/object`'s `depth`),
10000 mask/unmask alternations (the depth is printed, not checked),
a raise at the bottom of a deep tail loop, and the mask frames (one
per call, also mask in mask and unmask in unmask; one under a
handler entered at 0, none at 2; a Scheme escape leaves one, the
reset clears it). `tests/run/core/exceptions/` runs
compiled Core. So does `tests/run/core/control/`: a mask around an
`MVar#` take and a raise, the value put back and the exception
raised again, caught outside; and a retry under a mask. The contract test checks the seven primops' arity and
result shape.

## (vhc runtime sched)

`vhc/runtime/sched.sls` is the scheduler (spec §8.6, D236, D270 to
D276, D279): the run queue, the switch, `fork#`, `forkOn#`, `yield#`,
thread exit, the block and wake API that `MVar#`, blackholes and
`throwTo` build on, the timer, `delay#`, `waitRead#`, `waitWrite#`,
and the delivery of async exceptions (below, "Async exceptions"). It imports thread, thunk, apply, ffi (`foreign-call`,
the errno cache and `set-safe-call-hooks!`), platform (the poll constants), prims
(`run-in-empty-continuation`), rtsflags (`default-quantum-ns`) and
stats (the clock). The source is the same in both
variants. The checker checks it (`--no-types`).

One capability, green threads. Every thread runs in an empty Chez
continuation (D271, Note [The empty continuation] in prims), so it
never returns: it ends in `thread-exit!`, which jumps to the next
thread. A raise no `catch#` takes goes to `base-exception-handler`
(control's `handle-uncaught!`, "Uncaught raises in threads" above).
`(current-thread)` is `#f` while the scheduler itself runs.

In a program `hs-main` runs `main` as a scheduled thread
(`run-main-thread!`). In a tool (vhc-run's NAMEs, the tests) the main
thread is the tool's own thread: it never starts in an empty
continuation. A tool that forks sets `base-exception-handler` (set it,
don't parameterize it: the empty continuation undoes a parameterize).

### Exports

| Group | Export | What it does |
|---|---|---|
| Primops | `prim:fork^`, `prim:forkOn^`, `prim:yield^` | below |
| | `prim:delay^`, `prim:waitRead^`, `prim:waitWrite^` | below, "Timers and IO" |
| The kernel | `(enqueue! t)` | `t` at the back of the run queue: a thread, or a work item (below, "Work items") |
| | `(switch-out! t)`, `(switch-in! t)` | the switch, below. `switch-in!` never returns |
| | `(run-next!)` | a round of the waiters, then the next thread; the idle loop if only waiters are left; the deadlock loop if nothing is left (below, "Deadlock"). Never returns |
| | `(suspend! resume)` | the one capture point: stores the `call/1cc` continuation, switches out, runs the next thread. Gives the wake value. `resume` is a procedure of no arguments: how the caller goes on when an async exception took the thread off its queue (GHC's `stg_block_*` return frames). An MVar op runs again; the others pass `return-0`. Called only in a resumer (D278 (1)). The return is safe point (i) |
| | `(block! reason status resume)` | the current thread waits on `reason` (what `blocked-on` holds) with status code `status`, until `wake!`. `resume` is `suspend!`'s. The entry is safe point (ii) |
| | `(wake! t v)` | `t` runnable again, at the back; its `block!` gives `v`. A Chez error if `t` is not blocked |
| | `(fork! action)`, `(fork-on! action)` | a new queued thread that runs `(action s)`, then exits. `fork-on!`'s is locked |
| | `(spawn-thread! action)` | a thread the runtime starts (gc's finalizer batch; rts's signal handler threads, D296): runs `(action s)`, then exits. Mask 0 (GHC's `createIOThread`), at the back of the run queue, no `quick-switch!`. Works at any count and with no current thread |
| | `(thread-exit! status)` | ends the current thread with status 16 or 17, runs the next. Never returns. Wakes with 0 every thrower blocked on one of its entries and empties `pending` (GHC's `awakenBlockedExceptionQueue`) |
| | `(finish-thread! t status)` | `thread-exit!`'s part that ends `t` (not switched out, nothing run): status, no `cont`, one live thread less, the throwers woken; a death goes to the died hook. Interrupts off. callback ends its threads with it |
| | `(run-main-thread! body)` | for `hs-main`: runs `body` as the main thread, in an empty continuation. Never returns |
| | `(main-thread? t)` | is `t` the main thread? control's `handle-uncaught!` uses it |
| Safe calls | `(safe-call-enter! status)` | ffi's enter hook (set at load): opens the window, the count must go from 0 to 1 (else a Chez error "a safe call inside a window"); marks the current thread with `status` (10 or 11) and `blocked-on` `'foreign`. No current thread: a Chez error. Below, "Safe calls" |
| | `(safe-call-leave!)` | ffi's leave hook, count 1: status 0, `blocked-on` `#f`, then `deliver-pending!` if the thread is deliverable (pending, mask 0), then the window shuts |
| Callbacks | `(set-thread-died-hook! p)` | callback gives `callback-died!` at load: `(p t)` for every thread that dies (status 17, in `finish-thread!`'s window) |
| | `(set-reset-hook! p)` | callback gives `reset-incalls!` at load: called at the end of `reset-scheduler!`'s window |
| Deadlock | `(set-deadlock-hooks! step give-up)` | hs-main gives gc's `deadlock-step!` and rts's `no-threads-exit!` (D297). Unset in tools: a deadlock is then the Chez error, in the blocking thread's stack. Below, "Deadlock" |
| The timer | `(timer-expired!)` | the `timer-interrupt-handler`, set at load |
| | `(set-scheduler-quantum! ns)`, `(scheduler-quantum)` | `-C`, in ns; 0 is `-C0` |
| The stack limit | `(set-stack-limit-words! n)`, `(stack-limit-words)` | `-K`, in words; 0 is no limit (tools and tests, unless they set it; `reset-scheduler!` sets 0). Below, "The stack limit" |
| The allocation limit | `(set-alloc-limit-flags! kill hook)`, `(alloc-limit-flags)` | GHC's `allocLimitKill` and `allocLimitRunHook`: `setAllocLimitKill`'s two args (0 is false), and the two as two values. Defaults `#t`, `#f`; `reset-scheduler!` puts them back |
| | `(check-alloc-limit! t)` | control's `restore-mask!` to 0 calls it, interrupts off, `t` current: queues `AllocationLimitExceeded` if `t` is over its limit. Below, "The allocation limit" |
| | `(bring-check-forward!)` | gc's `gc-request-handler` calls it after its collection, count 1 or more: a current thread over its limit gets a check-only expiry at the next tick (D294). Never raises. Below, "The allocation limit" |
| Async exceptions | `(deliver-pending!)` | raises the first pending entry in the current thread: count exactly 1, never returns but in a resumer (below) |
| | `(throw-to-self! payload message)` | `killThread#` on the current thread: the entry at the front, delivered at once, mask or not; inside a transaction too, which it aborts |
| | `(raise-async-self! payload message)` | the runtime's own (`-K`, the allocation limit), count 1: at mask 0 raised at once (the timer armed first; inside a transaction too, which it aborts), and returns only in a resumer, giving `#t` (raised); else queued as `queue-throwto!` does, with source `#f`, and gives `#f` |
| | `(queue-throwto! target source payload message)` | an entry at the front of `target`'s `pending` (LIFO, GHC's `blockedThrowTo`), after a raised first entry; gives it. Delivers nothing, wakes nobody |
| | `(raise-in! target source payload message)` | `throwTo`'s raise (GHC's `raiseAsync`), count 1, for a target that can take it now: a target with no frame (STM frames don't count, `has-handler-frame?`) and no saved head dies now, its trec and STM frames dropped (not main); a blocked one is taken off its queue (a Chez error if it is not there), gets the raised entry first and is woken with `async-marker`; a runnable one only gets the raised entry. gc's step calls it too, at count 1 or more, maybe with no current thread, for an unreachable thread (D295) |
| | `async-marker` | the wake value that says "`throwTo` took you off your queue". A private sealed record (uid `vhc:async-wake`) |
| | `(interruptible-now? t status)` | can an async exception interrupt `t` in a block with `status`? Mask 0, or mask 2 and GHC's `interruptible()`; inside a transaction too |
| | `(has-handler-frame? t)` | has `t` a frame that is not an STM frame? Without one an async exception kills `t` (`raise-in!`, async's case 3) |
| | `(remove-blocked! t)` | takes a blocked `t` off what it waits on: the five hooks in turn. `#t` if it was there. Interrupts off |
| | `(set-mvar-remove-hook! p)` | mvar gives `remove-from-mvar-queue!` at load (sched can't import mvar) |
| | `(set-stm-remove-hook! p)` | stm gives `remove-from-tvar-queues!` at load, as mvar |
| Transactions | `(set-stm-switch-in-hook! p)` | stm gives `validate-in-flight!` at load. sched calls it with no argument, at count 1, in `suspend!`'s return window after `yield#` and at a slice's end, before the slice starts. It returns at count 1 (below, "In-flight validation") |
| | `(set-stm-abort-hook! p)` | stm gives `abort-transaction!` at load: `(p t whole? n)`, interrupts off, called by `deliver-pending!` when it passes STM frames: `whole?` (it passed the atomically frame) drops the trec; else the `n` levels of the `catchSTM#` and `catchRetry#` frames passed are aborted (below, "Async exceptions") |
| | `(restart-transaction!)` | runs the current thread's transaction again, count exactly 1: freezes the thunks forced inside it, cuts the head, clears the trec, pops the handlers and writes the mask of the atomically frame, then escapes to it with `stm-rerun-mark`. The frames pushed inside the forced thunks go in the record (D303). Never returns but in a resumer (`'resume`, count 1). No atomically frame: a Chez error |
| Hooks for later stages | `(remove-from-waiters! t)` | `throwTo` and `block!`'s entry on a sleeper or IO waiter (below). With mvar's `remove-from-mvar-queue!` and thunk's `remove-from-blackhole-queue!`, the five `blocked-on` cases of Note [Removing a blocked thread]: MVar waiter (status 1, 14) in mvar; blackhole waiter (2) in thunk; `'delay`, `'read`, `'write` (5, 3, 4) here; the thread's own `throwto-msg` (12) here, unexported (`remove-from-pending-queue!`, GHC's `doneWithMsgThrowTo`: the entry leaves its target's `pending`); the trec (6) in stm (`remove-from-tvar-queues!`: the thread leaves the watch queue of each TVar its trec read). Protocol: interrupts off, the hook, then `wake!` (or deliver). Never `wake!` a thread before removing it: a sleeper or IO waiter would be queued twice (`switch-in!`'s "no continuation" error). The async-exception check is in `suspend!`'s return and raises there, so it covers every `block!` caller, thunk's `wait!` too (not in tail position) |
| | `block!`, `wake!` | mvar, stm (a retry's wait), thunk (through `set-blackhole-hooks!`) and async (`throwTo`) use them |
| | the marked spots | `timer-expired!` (async exceptions, `-K` and the allocation limit; no signal check: the Chez signal handler starts the handler threads, D296), `poll-waiters!` on `EINTR` (the Chez signal handlers start their threads there, D296), the deadlock loop (D297), when the hooks are set |
| The tool rule | `(reset-scheduler!)` | back to one thread, below |
| Tests only | `run-queue-length`, `live-thread-count`, `timer-counts`, `restart-count` (the in-flight restarts so far, never reset), `scheduler-tick-rate`, `next-tick-rate`, `sleeper-count`, `io-waiter-count`, `waiter-rounds`, `deadlock-hooks` (the two hooks, `#f` when unset), `check-expiry-count`, `slice-state` (the slice's ticks, `slice-left`, `context-switch?` and its start, as a list) | read the state |
| | `(thread-stack-words t limit)`, `(last-walk-hops)` | the `-K` walk of the current thread `t`, with its marks (above); the links the last one visited |

Who uses the kernel exports today: mvar and thunk call `block!` and
`wake!`; entry calls `run-main-thread!`; control calls `main-thread?`;
gc calls `spawn-thread!`; callback calls `enqueue!`, `switch-out!`,
`switch-in!`, `run-next!`, `spawn-thread!` and `finish-thread!`.
`suspend!` is internal API: only the tests call it (through the
umbrella). Generated code never calls these. thread's
`thread-blackhole-set!` is for `rt-thread.ss` only.

### The primops

| Primop | Procedure | Returns |
|---|---|---|
| `fork#` | `(prim:fork^ action)` | the new thread. It inherits the current mask (GHC), runs `(apply1 (whnf action) 0)`, then `thread-exit!` with 16. The parent keeps at most 1000 ticks of its slice (GHC's `context_switch`) |
| `forkOn#` | `(prim:forkOn^ cap action)` | the same, `cap` ignored (one capability). The thread is locked (`locked?`, GHC's `TSO_LOCKED`); the parent keeps its slice |
| `yield#` | `(prim:yield^)` | the current thread to the back of the run queue, then the next one runs |
| `delay#`, `waitRead#`, `waitWrite#` | `(prim:delay^ us)`, `(prim:waitRead^ fd)`, `(prim:waitWrite^ fd)` | block, see "Timers and IO" |

`threadStatus#`, `listThreads#` and the labels are thread's; they read
what sched writes (below). A child never runs at once:
`main/fork-noyield` (checked with GHC) prints main's line first.

### The switch

Note [The switch]. A thread that is not running keeps in `cont` what
resumes it: the `call/1cc` continuation from `suspend!`, or the start
procedure of a thread that never ran. Both take the wake value.
`suspend!` is the one capture point; `yield#` and the timer queue the
thread first, `block!` does not. `run-next!` pops the next thread and
`switch-in!` restores it: the update-list head and `the-blackhole`
(thunk), errno (ffi's cache), the allocation counter; then it clears
`cont` (a second resume is a named error) and the wake value, arms the
timer and calls `cont`. `switch-out!` is the mirror; it sets
`the-blackhole` to the no-thread one, so it never pins a thread that
is not running (D103). The mask, the handlers, the transaction, the
pending exceptions and the metacontinuation are read through
`(current-thread)`: nothing to move. `call/1cc` for the switch;
`deliver-pending!`'s `call/cc` promotes the thread's one-shot
continuations to multi-shot ones, which still work (D278 (4)).

### Work items

Note [Work items]. The run queue holds threads and work items. A work
item is a procedure of no args; callback queues one to return a
parked callback result. The four places that run what `dequeue!`
gives (`run-next!`, the idle loop, two in the deadlock loop) go
through `run-queued!`: a thread is switched in, a work item is
called, at count 1 with no current thread. It never returns.
`unqueue!` and `promote!` compare with `eq?` against a thread, so
they never match an item; `run-queue-length` counts items;
`reset-scheduler!` drops them. `listThreads#` reads the registry, so
it never shows one.

### Windows

Note [Windows in sched]. Every read-then-write of the queues, the
counts and the moved state is between `disable-interrupts` and
`enable-interrupts` (D236 (2)), never `with-interrupts-disabled` (a
`dynamic-wind`, which would run at every switch). Nothing in a window
raises; the count nests. `suspend!` and `block!` need the count at
exactly 1: `switch-in!` jumps with interrupts off and every landing
turns them on once, so the count stays balanced across threads. A
caller with two windows open would leave the next thread with
interrupts off. The error paths (nothing to run, no continuation, a
`poll` that failed) turn interrupts on first; `wake!`'s turns them
fully on, as it may come from inside a caller's window. With
preemption a window is the only thing that keeps another thread out:
don't keep a read of shared state from one window to the next.
`deliver-pending!` runs at exactly 1 (it checks); it turns interrupts
on before its escape or the thread's exit, and returns only in a
resumer, at 1 again, so its caller enables as if it had not run. A
safe C call is one window, from before the errno write to after its
delivery (below, "Safe calls").

### Safe calls

Note [Safe calls] is a port of GHC's `suspendThread` and
`resumeThread` (`rts/Schedule.c`) with one capability (D306). ffi's
wrapper of a safe or interruptible C call calls `safe-call-enter!`
before the errno write and `safe-call-leave!` after the errno store
(ffi's Note [Foreign calls]). The whole call is one window. So a
thread at 10 or 11 is never runnable: it is in C, not queued, held by
the C side. GHC has no gap either: `suspendThread`, the call and
`resumeThread` follow each other in the code `StgToCmm` makes. So:

- `throwTo` blocks the thrower, whatever the mask (async's case 4);
  the leave hook delivers at the return when the thread is unmasked
  (GHC's `maybePerformBlockedException`) and wakes the thrower;
- `raise-in!`, `remove-blocked!` and the deadlock step never see such
  a thread; gc's resurrect does nothing for it;
- `threadStatus#` gives 10 or 11.

Not needed with one capability: the capability release, the lazy
blackholing and the errno save in the TSO. An `rts:` entry called
safe runs with no hooks (`rts:shutdownHaskellAndExit` yields).

A callable that C calls back from a safe call runs inside the window:
a `__disable_interrupts` one starts at count 2, at count 1 from an
unsafe call (D306 amends D305 (5); `rt-ffi.ss` checks both). A
callback puts the caller back as the current thread before C
returns, so the leave hook reads the right thread (callback below).

### The timer

Note [The timer] (D270, D274). A slice is one timer expiry:
`switch-in!` arms `(set-timer n)`, and `timer-expired!` runs when the
`n` ticks (interrupt checks: non-leaf calls and loop heads) are used.
So a loop that never allocates is preempted too. `n` is the quantum
(`-C`, 20 ms) times the tick rate, the ticks per ms of mutator time,
learned at each expiry from the monotonic clock minus the collector's
time (a sample held within x2, counting half; it starts at 200000).
Not an OS interval timer: its signal would make C calls fail with
`EINTR` every slice (GHC's #10840).

The handler runs at a check with the count at 0, so never in a
window. With no current thread it does nothing. With a stack limit
the slice is armed in parts; at a part's end with ticks left it runs
only the checks (below, "The stack limit"). At the marked spot,
with an async exception pending at mask 0 (inside a transaction
too: the delivery aborts it): if
a switch is due (as `end-slice!` below), the slice ends and
`suspend!`'s return delivers; else it arms the timer, then delivers
(the arm first: the delivery escapes, and without it the thread
would never be preempted again). Then the
`-K` check (below, "The stack limit"). Then the end of the slice
(`end-slice!`): with another thread
runnable, or a sleeper or IO waiter, it queues the current thread and
`suspend!`s it, as `yield#`, inside a transaction too (D288). When
the thread runs again, the switch-in hook validates its transaction
before the slice starts (below, "In-flight validation"). Else it arms a new slice and
returns, with no capture. `-C0`: slices of 1000 ticks while another thread is
runnable or there are waiters, else 20 ms. `fork#` trims the parent's
slice to 1000 ticks; that slice gives no rate sample. `forkOn#` keeps
it. `reset-scheduler!`, the exit and the idle loop turn the timer off.

### In-flight validation

Note [In-flight validation] (D288). A port of GHC 9.14.1's
`schedulePostRunThread` (rts/Schedule.c) and Note [STM Validation]
(B). The timer switches inside a transaction, so another thread can
commit to a TVar it read: it then runs on values that never were
consistent, and may loop forever. So after `yield#` and at a slice's
end, sched calls stm's hook, `validate-in-flight!`, in `suspend!`'s
return window (count 1). That is before the enable that starts the
slice, so the check uses no tick (D313). With a trec set, it checks
the whole nest. Invalid: `restart-transaction!`. Not after a block (GHC's
`NotBlocked` condition) and not after a check-only expiry (no
switch).

`restart-transaction!` takes `K` with `call/cc` and freezes the
update list from the head down to the atomically frame's head (one
record, resume `K`: the pure thunks forced inside the transaction).
It cuts the head, clears the trec, pops the handlers to the frame's
`outer`, cuts the metacontinuation to the frame's depth (so a
`prompt#` of run 1 is gone in run 2, D300) and writes the frame's
mask (a plain write: a `mask_` through
`unsafeIOToSTM` must not leak), then escapes to the frame with
`stm-rerun-mark`. The frames the body pushed in between (`catch#`
ones too, with the atomically frame's head) are dropped without
running, as GHC drops the frames right above its `ATOMICALLY_FRAME`.
A frame (a `catch#` or a mask frame) pushed inside a thunk the
transaction forced (another head) is kept in the frozen record
(`frames-in-thunks`) and comes back as a copy at the resume; its
landing pops the copy (D303). GHC keeps such frames in the
`AP_STACK`. The landing tests the marker first and only runs
`atomically#` again (below, "(vhc runtime stm)"). A resumer of the
frozen thunks continues `K`: the thunk's code goes on to its update.
The restart arms no slice, so fairness (D282) is unchanged.

GHC validates at every return to its scheduler, so also within a
slice; here at `yield#` and slice ends only, so a zombie runs up to
one more slice. A zombie after a block is stopped at its next
`yield#`, slice end or commit (spec §11).

### The stack limit

Note [The stack limit] (D125, D282). A port of GHC 9.14.1's
`threadStackOverflow` (rts/Threads.c): a thread whose stack has
reached the limit (`>=`, in words) gets `StackOverflow`, thrown to
itself as `throwToSelf`. The check runs at `timer-expired!`'s
marked spot, after the pending-delivery arm, and inside a long slice
too: with a limit, `arm-chunk!` arms the slice in parts of
max(1000, limit) ticks, and at a part's end with ticks left
`check-only!` delivers an entry queued earlier (a `StackOverflow`
queued under a mask comes at the next part after the mask ends) or
runs the checks (`-K`, the allocation limit), then arms
the next part, with no rate sample and no switch. A raise there arms
the rest of the slice, not a fresh one (`raise-async-self!`'s third
argument). At the slice's end, a thread over the limit with another
thread to run gets the entry queued and switches (`suspend!`'s
return delivers it); with none it is raised with a fresh slice. The
pending-delivery arm does the same. So a thread that overflows again
and again still yields at each slice's end. With no limit, or one above the slice's ticks (the default,
with more than about 130 MB of memory), there are no parts. The walk
is `thread-stack-words`: prims's `stack-walk` with the thread's
marks, kept in `stack-marks` (an ephemeron table from thread to up
to three weak pairs (link . words), so a stale mark holds nothing
alive; not a thread field). It stops at a mark or the limit; a walk
stopped at the limit sets no marks.
It is skipped with no limit (0), in the portable variant (`#f`), and
while a `StackOverflow` entry is already in `pending` (source `#f`,
the message `stack-overflow-message`, `eq?`): else each masked slice
would queue one more, and each later safe point raise another.

The value is base's `stackOverflow` by name, else the placeholder
`StackOverflow`; the message is "stack overflow".
`raise-async-self!`:
- mask 0: raised now, inside a transaction too (it aborts, D290).
  The thunks under evaluation are frozen and the handler lands,
  shallower. In a
  resumer `deliver-pending!` returns, `raise-async-self!` gives
  `#t`, and the handler enables and returns: the resumer goes
  on with the frozen computation, and gets its own `StackOverflow` at
  its next expiry if it is still over (GHC: the `AP_STACK` is pushed
  on the resumer). Its walk does not see its frames from before the
  force (they are in the forcer's continuation), so it counts low;
- else queued (`#f`), and the slice ends as usual. The thread
  goes on, its stack still grows (Chez grows it), and the exception
  comes at a safe point: `restore-mask!` to 0 (inside a transaction
  too), a `block!` it can be interrupted in. GHC 9.14.1
  hangs there instead (spec §11).

Limits (spec §11): a thread can push one part's worth past the
limit before the check (about the limit again, at a word or two a
tick); Chez's one-shot headroom (about 384 words per live `catch#`,
`atomically#` or switch) is not counted; the walk
misses the current segment's used part, so a limit below one segment
(about 64 KB) acts as one segment; each expiry still over the limit
raises, so after a large overshoot a handler on the way back up can
get another one (GHC raises only when the stack must grow).

### The allocation limit

Note [The allocation limit] (D265, D283, D294). A port of GHC 9.14.1's
check in `schedulePostRunThread` (rts/Schedule.c). A thread with its
`alloc-limit?` on and its counter below 0:
- kill on (GHC's `allocLimitKill`, the default): it gets
  `AllocationLimitExceeded` (base's `allocationLimitExceeded` by
  name, else the placeholder; the message "allocation limit
  exceeded"), thrown to itself, and its counter goes back to 100 KiB
  first (GHC's `allocLimitGrace`, fixed). The flag stays on: another
  one each 100 KiB until the thread turns it off;
- kill off: the flag is cleared, nothing is thrown.
The hook flag (GHC's `allocLimitRunHook`) is not read: GHC then runs
base's handler in a new thread (spec §11). base never calls
`setAllocLimitKill`.

Where: `timer-expired!`'s marked spot after `-K`, the same way
(another thread to run: queued and the slice ends; else raised now
with a fresh slice, or queued if masked); `check-only!` (only with a
stack limit, in the internal variant, or right after a collection),
raised with the rest of the slice, or queued if masked; and control's
`restore-mask!` to 0 (`check-alloc-limit!`), inside a transaction
too, queued and raised there. The counter is reset before the raise: the
raise does not return in the thread, and in a resumer the current
thread is another one. One queued entry at a time (source `#f`, the
message `eq?`), as `-K`; the counter is still reset at each hit.

After a collection (D294): gc's `gc-request-handler` calls
`bring-check-forward!`. With a current thread, its flag on, its
counter below 0 and `(set-timer 1)` giving more than 1, it adds
`left - 1` to `slice-left`. Else it puts the timer back. So the next
tick is a `check-only!` expiry: no rate sample, no switch, the slice
keeps its ticks. `arm-chunk!` splits only with a stack limit, so this
credit is the only way to get one otherwise. The handler never
raises: the check-only expiry does, in the thread. Inside
`atomically#` at mask 0 it raises and aborts the transaction (D290).
After `quick-switch!` it works the same: `context-switch?` stays, so
the slice's end takes no sample. Not called from the `perform*GC`
entries (they run in the thread's own window).

Limits (spec §11): checked once per slice, after each collection and
at unmasks, not each 4 KiB block, so a thread can go about
`collect-trip-bytes` (8 MiB) past its limit (D294 has the numbers);
a thread blocked over its limit is not woken;
the bytes are Chez's; one queued copy under a mask, where GHC queues
one per block.

### Async exceptions

Note [Delivery] (D278, D279). A port of GHC 9.14.1's `raiseAsync`,
`maybePerformBlockedException` and `throwToSelf` (rts/RaiseAsync.c)
and `stg_killMyself`, `stg_unmaskAsyncExceptionszh`
(rts/Exception.cmm). A thread's `pending` holds the `throwto-msg`
entries thrown at it, first to deliver first. Only the thread itself
raises them, at a safe point in its own stack: its escapes and its
continuation are there. GHC raises from the thrower's side. With one
capability the target runs no Haskell code before that safe point,
so the two look the same but in one case: a thread that forces a
thunk the target was evaluating, before the target's step, blocks
until the target delivers (GHC froze the thunk already; spec §11).

The order is GHC's (`blockedThrowTo`): a new entry goes at the
front, so the newest is delivered first. A raised entry stays first.

Raised entries (D280). When `throwTo` finds a target that can take
the exception now (async's Note [Throwing]), GHC raises at once
(`raiseAsync`) and the target is then masked, or dead if it had no
frame. Ours puts the entry first with `raised?` `#t` (`raise-in!`):
a blocked target is taken off its queue and woken with
`async-marker`, a runnable one stays in the run queue. Until the
target takes it, `throwTo` counts the target as masked (the thrower
blocks) or, with no frame, as dead (0). Every runnable thread that is
not current goes on at safe point (i) or (iv), so it takes the entry
before any Haskell code. A target with no frame and nothing under
evaluation (no saved head) dies at once in the thrower's window
(GHC's `STOP_FRAME` case): `threadStatus#` gives 17 right after
`killThread#`. Not main. "A frame" here is `has-handler-frame?`'s:
not an STM frame or a mask frame (D302). `thread-exit!` wakes the throwers still
blocked on the thread's entries, with 0 (`awakenBlockedExceptionQueue`).

`deliver-pending!` (count 1) pops the first entry, wakes its source
with 0 if the source is blocked on that entry (a blocked thrower),
takes the continuation `K` with `call/cc`, freezes the update list
down to the innermost frame's head with one record whose `resume`
calls `K` (thunk's `freeze-update-list!`), cuts the head to the
frame's, writes the frame's mask (1 stays 1, else 2) and escapes to
the frame with a `thrown`, at count 1 as the raise funnel:
`catch#`'s landing takes the window over and runs the handler. With
no frame the thread exits with status 17; in the main thread that is
a Chez error (a program's main has `runMainIO`'s frame). A resumer
(a thread that forces a frozen thunk, "(vhc runtime thunk)") calls
`resume` at count 1: `deliver-pending!` then returns in the resumer,
and its caller goes on. A delivery to a resumer inside the region may
make several records (the run rule); `deliver-pending!` does not look
at them.

Inside a transaction (D290; a port of GHC 9.14.1's `raiseAsync` at
`ATOMICALLY_FRAME`, `CATCH_STM_FRAME` and `CATCH_RETRY_FRAME`, and
of its `stg_atomically` closure, #5866). The frame `deliver-pending!`
aims at is the innermost one that is not an STM frame or a mask
frame. The mask frames on the way go in the records' `frames` (above
the atomically frame for run 1, below it for run 2), and a resume
puts copies of the ones of its run back (thunk's resume, D302); the
records' `metacont` is the prompt frames above the target. The STM
frames on the way are passed, and stm's abort hook
(`abort-transaction!`) handles their transaction: past the
atomically frame the trec is dropped; else (a `catch#` inside the
transaction, through `unsafeIOToSTM`, is the target, as GHC stops at
a `CATCH_FRAME`) the levels of the `catchSTM#` and `catchRetry#`
frames passed are aborted, their reads merged into the parent, and
the transaction goes on in the handler. Past the atomically frame
`af` the freeze makes two records (`freeze-transaction!`):
- run 1, from the head down to `af`'s head, resume `K`: the pure
  thunks forced inside the transaction. Resumed elsewhere, `K` runs
  a thunk's code up to its update; the stm code below never runs;
- run 2, from `af`'s head down to the target's head: the thunk whose
  code called `atomically#` (`unsafePerformIO (atomically …)`) and
  those under it. Its resume calls `af`'s escape with
  `stm-rerun-mark` at count 1: the landing runs `atomically#` again,
  in the resumer, and the value goes on into that thunk's code. The
  escape was a `call/1cc` continuation; the `call/cc` promotes it, so
  it can be called after the thread moved past it, from another
  thread's stack. A resumer already in a transaction gets
  `NestedAtomically`, as GHC's closure gives. No thunk between `af`
  and the target: no run 2, the transaction is just dropped.
The only frame code that runs again in a frozen region is the
atomically landing's marker branch, which reads none of its
closed-over state. The other frames between the head and the target
are the STM frames passed, never re-entered, and the mask frames
passed, kept in the record's segment and back as copies at a resume
(D302). The target's landing pops to its frame's `outer` (D300). A
`catch#` pushed inside a thunk is the target itself, so a delivery
never freezes one; the restart does keep such `catch#` frames (D303,
which replaced D288 (10)). STM primops inside a thunk under
evaluation stay unsupported (the abort hook's level count could be
off: it raises a Chez error when it runs out of levels).

The safe points:

| | Where | When |
|---|---|---|
| (i) | `suspend!`'s return | the wake value is `async-marker` (`throwTo` took the thread off its queue): deliver, and in a resumer call `resume`, so the op runs again. Any other value, at mask 0: deliver, and in a resumer give the value back (the op was done: GHC keeps it too) |
| (ii) | `block!`'s entry | `interruptible-now?`: take the thread off the queue it was just put on (`remove-blocked!`, a Chez error if it is not there), deliver, in a resumer call `resume` |
| (iii) | control's `restore-mask!` to 0 | the end of `mask_`, a handler whose saved mask was 0, `unmaskAsyncExceptions#`'s entry: write 0, check the allocation limit, then look, one window |
| (iv) | `start-thread!`, before the action | mask 0: a thread killed before it ran dies with nothing run |
| (v) | `timer-expired!`'s marked spot | mask 0, the timer armed first; with a switch due the slice ends and (i) delivers |

All of them deliver inside a transaction too, and the delivery
aborts it (above). A self-throw there aborts it as well.
`throwTo` never writes the marker over a wake value: a thread woken
by its op keeps the value. It writes it only on a thread still
blocked, after the hook took it off its queue.

`resume` (the third argument of `block!`): the MVar ops retry the
op (GHC's `stg_block_takemvar` and friends), the others return 0
(`stg_block_noregs`). A frozen record holds `K`, so the Chez stack
below the handler stays alive while a frozen thunk does (GHC keeps
`AP_STACK`s of the same size).

### Timers and IO

It ports GHC's non-threaded select manager (rts/IOManager.c,
rts/posix/Select.c, `scheduleCheckBlockedThreads` in rts/Schedule.c),
with `poll` for `select` (D276). Note [Timers and IO] in the source
has the detail.

- `delay# us` puts the thread in `sleepers`, sorted by `wake-at`
  (monotonic ns, an exact integer: no overflow). It goes before the
  first thread whose `wake-at` is not smaller, as GHC. Status 5
  (BlockedOnDelay). Zero or less is no special case: the thread
  blocks and the next round wakes it, to the front of the run queue.
  So it runs again before the other runnable threads (GHC). It is not
  a yield.
- `waitRead# fd` and `waitWrite# fd` append the thread to
  `io-waiters` (FIFO, GHC's `blocked_queue`) with `fd` set. Status 3
  or 4. They always block, even on a ready fd (GHC). A negative fd is
  a Chez error (`assertion-violation`) before blocking: `poll`
  ignores it, so the thread would never wake. So is an fd above
  2^31-1: it does not fit a `pollfd`.
- A round runs at every `run-next!` (a block, a yield, an exit, a
  timer switch) while there are waiters. It wakes the sleepers whose
  time came; if one woke, it stops there (GHC). Else it polls the IO
  waiters with timeout 0. Any `revents` wakes the waiter: the event
  asked, or `POLLERR`, `POLLHUP`, `POLLNVAL`.
- Woken sleepers and IO waiters go to the front of the run queue, one
  by one (GHC's `pushOnRunQueue`): several in one round run newest
  first. MVar and blackhole wakes go to the back (GHC's
  `tryWakeupThread`).
- The timer handler switches when there are waiters, even with
  nothing else runnable, so a round runs once per slice. `-C0` uses
  quick slices while there are waiters (GHC).
- The idle loop: nothing runnable, but waiters. The timer goes off
  and `idle-loop!` runs in an empty continuation (D271), so the last
  blocked thread's frames are not held. No thread is current; the
  disable count stays 1. Each round first opens one window, so Chez
  runs the signal handlers it deferred while interrupts were off
  (the primop's window, the switch, the round); if one queued a
  thread, no `poll` (D298, found by trunk-check: UserInterrupt's
  `raise(SIGINT)` right before `threadDelay` waited the whole delay).
  Else `poll` waits until the first sleeper's
  `wake-at` (rounded up to a ms, at most 2^31-1 ms), or with no
  timeout when only IO waiters are left. It loops until a thread is
  runnable. With nothing runnable and no waiter, the deadlock loop
  (below, "Deadlock").
- `EINTR`: one window (`enable-interrupts`, `disable-interrupts`), so
  Chez runs the signal handlers it deferred. They see
  `(current-thread)` `#f`, and queue the handler threads (D296).
  Then the sleepers are checked again; the loop ends since a thread
  is runnable. A signal Chez queues from the window before `poll` to
  `poll` gives no `EINTR`: its handler runs at the timeout or the
  next `EINTR` (GHC's `select` too). The deadlock wait has the same
  window and the same race (below, "Deadlock").
  Any other `poll` error turns interrupts on and is a Chez error.
- errno: the scheduler's `poll` is a `foreign-call`, so it writes the
  errno cache. It runs only with no thread current (`switch-out!`
  saved the thread's errno, `switch-in!` puts it back), so the cache
  is scratch there. `ensure-poll!` does `foreign-call`'s lazy lookup
  once, at the top of each primop and before its window.
- D103: `sleepers` and `io-waiters` hold their threads strongly, as
  GHC's `sleeping_queue` and `blocked_queue`. Deadlock detection
  runs only when the run queue, the sleepers and the IO waiters are
  all empty. Threads blocked on an unreachable MVar are still
  found at every major collection, sleepers or not (GHC's
  `resurrectThreads`, checked natively).
- `remove-from-waiters! t` (the hook for `throwTo` and `block!`'s entry, GHC's
  `syncDelayCancel` and `syncIOCancel`): with interrupts off. If `t`
  sleeps or waits on IO, it unlinks `t`, clears `wake-at` or `fd` and
  gives `#t`; `t` stays blocked and the caller wakes it. Else `#f`.
- For the tests: `sleeper-count`, `io-waiter-count`, `waiter-rounds`.
- Differences from GHC: a bad fd (`POLLNVAL`) wakes the waiter and
  the wait returns; GHC raises `blockedOnBadFD`. Another `poll` error
  is a Chez error (exit 2 in a program); GHC prints `select: …` and
  exits 1. Fds of 1024 or more work (GHC's `select` exits).
- The constants (`POLLIN` 1, `POLLOUT` 4, `EINTR` 4) come from (vhc
  runtime platform).

### Deadlock

A port of GHC 9.14.1's `scheduleDetectDeadlock` (rts/Schedule.c) and
`awaitUserSignals` (rts/posix/Signals.c), D297. Note [Deadlock] in
the source has the detail.

- `run-next!` with nothing queued and no waiter runs `deadlock-loop!`
  when hs-main set the hooks. It runs in an empty continuation, the
  timer off, the count 1, no current thread. So the frames of the
  thread that blocked last are not held, and the step can find it
  unreachable. `idle-loop!` falls back to it too, when its wait ends
  with nothing queued.
- First one window: the Chez handlers of signals deferred before the
  loop queue their threads (D296). If one is queued, it runs, with no
  step (GHC's `schedule()` starts pending handlers before
  `scheduleDetectDeadlock` too).
- The step: gc's `deadlock-step!`, a full collection step. It may
  queue the finalizer thread and the unreachable threads (D295). A
  queued thread runs.
- Else, when the step says so (`--install-signal-handlers` on and
  some signal with a Haskell handler), the wait: one window, then
  `poll` with no fd and no timeout until a thread is queued. A signal
  that came during the step was deferred by Chez; its handler runs in
  the window and queues its thread (D296). Each `EINTR` opens one
  window (`poll-waiters!`).
- An `EINTR` that queues no thread (SIGPIPE's handler does nothing; a
  signal whose action was set back to the default before its handler
  ran starts nothing) polls again, with
  no new step. GHC goes back to its scheduler and runs the step
  again. No Haskell code ran, so a new step would find nothing.
- Else the give-up: rts's `no-threads-exit!`. It queues a thread
  that flushes, writes `<prog>: no threads to run: infinite loop or
  deadlock?` and exits 1. Called again (the flush blocked), it writes
  the message and exits 1 with no flush. GHC 9.14.1 crashes there
  (spec §11).
- A deadlock among threads a CAF holds (above, "What the scheduler
  holds") is never found: the step resurrects nobody. base's
  `runMainIO` installs SIGINT's `RST`, so `any-user-handlers?` is
  true and the loop waits for a signal: the program can hang until it
  gets one (conc034 at `-O1`, where GHC floats its knot to CAFs;
  D298, §11). GHC resurrects the threads.
- The race: a signal that Chez queues after the last window and
  before `poll` gives no `EINTR`. It is seen at the next signal. GHC's
  `pause` has the same race.
- Tools (vhc-run's NAMEs, the tests) don't set the hooks. There a
  deadlock stays `no-runnable!`'s Chez error "no threads to run",
  raised in the stack of the thread that blocked last, where the
  tool's guard is. The loop runs in an empty continuation, so there a
  Chez error (the give-up's, or a raise in the step) would go to
  `base-exception-handler` and miss the tool's guard.

### Status codes

A thread's `status` field holds GHC's code (`rts/include/rts/Constants.h`,
`stg_threadStatuszh`): `threadStatus#` gives it as its first result,
and `base`'s `threadStatus` decodes it. thread exports a constant for
each code that exists.

| Code | GHC | Set by | `base`'s `ThreadStatus` |
|---|---|---|---|
| 0 | `NotBlocked` | `new-thread!`, `wake!`, a round's wake (`wake-to-front!`), `reset-scheduler!` | `ThreadRunning` |
| 1 | `BlockedOnMVar` | `takeMVar#` on empty, `putMVar#` on full | `ThreadBlocked BlockedOnMVar` |
| 2 | `BlockedOnBlackHole` | forcing another thread's thunk (`block-on-blackhole!`) | `ThreadBlocked BlockedOnBlackHole` |
| 3 | `BlockedOnRead` | `waitRead#` | `ThreadBlocked BlockedOnOther` |
| 4 | `BlockedOnWrite` | `waitWrite#` | `ThreadBlocked BlockedOnOther` |
| 5 | `BlockedOnDelay` | `delay#` | `ThreadBlocked BlockedOnOther` |
| 6 | `BlockedOnSTM` | a `retry#` that reaches `atomically#` (stm's Note [The wait]) | `ThreadBlocked BlockedOnSTM` |
| 10, 11 | `BlockedOnCCall`, `BlockedOnCCall_Interruptible` | a safe or interruptible C call (`safe-call-enter!`, Note [Safe calls]); never queued | `ThreadBlocked BlockedOnForeignCall` |
| 12 | `BlockedOnMsgThrowTo` | `killThread#` when the thrower blocks (async's Note [Throwing]) | `ThreadBlocked BlockedOnException` |
| 14 | `BlockedOnMVarRead` | `readMVar#` on empty | `ThreadBlocked BlockedOnMVar` |
| 16 | `ThreadComplete` | `thread-exit!` after the action returns | `ThreadFinished` |
| 17 | `ThreadKilled` | `handle-uncaught!`: an exception no `catch#` took; `deliver-pending!` with no frame (an async exception, or a thread killed before it ran) | `ThreadDied` |

A `forkIO` thread that raises finishes with 16, not 17: `base`'s
`childHandler` catches it (checked with GHC 9.14.1). 17 needs a raw
`fork#`. `threadStatus#`'s other two results: capability 0 (one
capability), and locked 1 for a `forkOn#` thread, else 0. So
`threadCapability` gives `(0, True)` for `forkOn` and `(0, False)` for
`forkIO` (GHC's conc071).

### What the scheduler holds

D103: a thread blocked on an `MVar#` or a thunk must be collectable
when nothing else reaches it (gc's step finds such threads, D295).
So:

- strongly: the run queue, the sleepers, the IO waiters (as GHC's
  run queue, `sleeping_queue` and `blocked_queue`), and the running
  thread (thread's `running`);
- weakly: the main thread (`main-cell`, a weak pair) and the
  registry of `listThreads#` (below);
- not at all: a thread blocked on an `MVar#` or a thunk, or in
  `throwTo`. Only the waiter in that object's queue holds it, or, for
  `throwTo`, its entry in the target's `pending` (the entry, the
  target, and what holds the target). `the-blackhole` is the
  no-thread one while sched runs, and a thread's `cont` is cleared
  when it runs or ends.

One more strong path, not in sched: a top-level CAF is a root, so
the thread evaluating it (the owner of its blackhole) and the threads
blocked on it stay reachable. They never get `BlockedIndefinitely*`
or `NonTermination` (spec §11 "CAFs never collected", D298). GHC
collects CAFs and resurrects them.

The live count (`live-thread-count`) counts threads that have not
exited, collected ones included, until the reset.

### listThreads#

thread's `new-thread!` puts each thread in a weak eq hashtable, in a
window with the bump of `next-id` (D275). `listThreads#` copies its
keys in a window, then sorts them by id, newest first. Collected
threads drop out; finished ones stay until then, as GHC (its list
keeps a thread until a collection finds it dead). GHC's order is
newest first until the first collection, then by generation
(checked natively): only the first part is the same here. The
registry's window is defensive on Chez 10.4.1: eq hashtable ops make
no interrupt check (`rt-tables.ss` says so).

### The tool rule

`reset-scheduler!` (called first by control's `reset-haskell-state!`):
the main thread is current again (its live state from its fields, if
it was switched out), the run queue, the sleepers and the IO waiters
are empty (their threads are dropped), the registry holds main only,
main's M4 fields are cleared, the timer is off. If main was
collected, a new thread takes its place. A main that is not current
is taken as switched out: a caller that made another thread current
with `set-current-thread!` alone gets main's counter re-based twice
and a stale errno. Main's `pending` is emptied too. Last, the reset
hook: callback drops its incall levels.

### Differences from GHC

- An async exception is raised by its target, at the target's next
  safe point, not from the thrower's side. A thread that forces a
  thunk the target was evaluating, between the throw and that step,
  blocks on it until the target delivers; GHC froze the thunk at the
  throw, so the forcer goes on at once (§11). A target with no frame
  but with thunks under evaluation (in practice a tool thread; a
  program thread only between `start-thread!`'s force of the action
  and `childHandler`'s `catch#`) keeps status
  0 until its step; GHC's is 17 at once.
- Inside a transaction the abort (and the re-run record of an
  `unsafePerformIO (atomically …)` thunk) is made at the target's
  next step too, as every delivery (above). Run 2 is one record for
  the whole stretch, where GHC makes one `AP_STACK` per update frame:
  not observable.
- A frozen record keeps the whole Chez stack below the handler alive
  while a frozen thunk lives (GHC keeps `AP_STACK`s of the same
  order).
- With nothing to run and no waiter, the deadlock loop (D297, above)
  where GHC runs `scheduleDetectDeadlock`. Where GHC 9.14.1 crashes
  (nothing to wait for), we print "no threads to run" and exit 1. A
  deadlock among threads a CAF holds waits for a signal (above).
- The slice is a tick count, not GHC's 10 ms ticks; a loop that never
  allocates is preempted, also under `-C0` (spec §11, D274).
- A parked callback result waits in its record, not in a queued
  thread (callback below). GHC re-queues the finished bound thread,
  so its scheduler never sees an empty queue while a level is parked.
  So our deadlock step can run while a level is parked. The only
  effect: an earlier `BlockedIndefinitely` for a thread that nothing
  could wake anyway (D305). The same holds while main waits for the
  levels (callback's main wait): GHC re-queues main and spins, we
  can reach the deadlock step, and then "no threads to run" or a
  `BlockedIndefinitely`.
- After `fork#` the parent runs at most 1000 more ticks (GHC: to the
  end of its nursery block).
- `listThreads#`'s order after a collection (above).
- A bad fd in `waitRead#`/`waitWrite#` returns (above, §11).
- In-flight validation only after `yield#` and at a slice's end
  (GHC: every return to its scheduler; D288, §11).

### Tests

- `tests/unit/rt-deadlock.ss` (D297): each case in a child process,
  killed after 10 s, most through hs-main: a finalizer the step
  starts wakes main; an unreachable main gets
  `BlockedIndefinitelyOnMVar`; a resurrected thread wakes main; the
  give-up (flush, message, flush, exit 1); `=no` with a handler gives
  up; two SIGALRMs, the loop waits again after the first; a signal
  raised by a C finalizer in the step runs in the window before
  `poll`; a flush that blocks gives the message once; SIGINT and
  SIGPIPE after `init-signal-handlers!` and hs-main with `=no`. In
  the process: a tool with no hooks keeps the Chez error. The
  `tests/run/core/main` cases `deadlock-*`,
  `tests/run/main/DeadlockSignal.hs` and `tests/run/ghc` batch 4
  (D298, see (vhc runtime gc)'s Tests) run whole programs.
- `tests/unit/rt-sched.ss`: fork and join, ids, the inherited mask,
  an uncaught raise in a child, the switch of head, errno and
  counter, `block!`/`wake!` and the status they set, the errors, the
  tool reset.
- `tests/unit/rt-thread-status.ss`: `threadStatus#` of each code that
  exists (0, 1, 2, 3, 4, 5, 14, 16, 17) read by main, the locked bit,
  labels of another thread, `listThreads#` (newest first, finished
  and blocked threads, a collected one drops out, a blocked thread
  the registry doesn't keep, the tool reset).
- `tests/unit/rt-preempt.ss`: the timer (interleaving, a
  non-allocating loop, `-C0`, the rate, `fork#`'s quick switch).
- `tests/unit/rt-timers.ss`: the order of wakes, a round per timer
  slice, the accuracy, zero and negative delays, pipes, `POLLHUP`, a
  full pipe, a bad fd, `EINTR` and errno, the hook, the tool reset,
  the idle loop's empty continuation, `-C0`. `tests/unit/rt-ffi.ss`
  has the old one-thread cases.
- `tests/unit/rt-tables.ss`: the registry's windows, among the other
  tables.
- `tests/unit/rt-mvar.ss` and `rt-thunk-threads.ss`: the blocking
  primops (see their sections).
- `tests/unit/rt-async.ss`: async exceptions. A self-throw outside
  any thunk, masked or not; inside one, three nested thunks (one
  record, the links and slots kept), and a thunk under `catch#` in
  another (only the inner frozen); no frame (status 17; a Chez error
  in main); killed inside `unmask` under `mask_` with no `catch#`
  (only mask frames: dies at once, D302); killed before it ran; the
  queued shape at each safe
  point (`mask_`'s end, `unmask`, `block!`'s entry for a take, a
  delay and a blackhole, mask 1 waits); the source woken; two
  entries; the landing in another thread (S10's case 5b); the timer
  (delivered at `suspend!`'s return before the next iteration; the
  marked spot arms the timer); the retry of take, read and put when
  another thread forces the frozen thunk (conc067's shape), and at
  `block!`'s entry; a woken thread keeps its value; `atomically#` (a
  self-throw aborts it, an entry delivered at `mask_`'s end aborts it,
  the landing's re-raise wins unless the fire lands inside, which
  aborts);
  `raise-async-self!`; the tool reset.
- `tests/unit/rt-throwto.ss`: `killThread#` to another thread, GHC's
  `throwTo` table. A finished target; one never started (dies now,
  status 17), and one never started and masked (T2910: the thrower
  waits); a runnable one at mask 0 (0 at once, delivered before its
  next step; a second kill blocks, `pending` at most 2), at mask 2
  and 1 (the thrower has 12 until the mask ends); `takeMVar#`,
  `readMVar#`, `putMVar#` at mask 0, 2 (off the queue, the put's
  value gone) and 1 (the op, then the entry); a target woken by its
  op at mask 2 (the thrower waits, the value is kept); `delay#` and
  `waitRead#` (the counts); a blackhole waiter at mask 0 (off the
  waiters) and masked (the owner's update first); a thread in
  `throwTo` (12) killed at mask 0, 2 (its entry leaves its target)
  and 1; two threads throwing at each other (mask 2 and 1: no
  deadlock); a thrower with its own pending entry; conc068's shape;
  `thread-exit!` waking three throwers, finished and died; LIFO;
  `atomically#` at mask 0 (0 at once, aborted at A's next step); a
  frameless target with thunks; throwto002's shape
  (the guard for raised entries); a blocked thrower frozen in a thunk
  and resumed by another thread's force; an unknown status.
- `tests/unit/rt-resume.ss`: forcing a frozen thunk again (spike S10's
  cases): two nested thunks, one record; the inner one resumed, the
  outer one re-frozen with a fresh record and finished by a third
  thread, every body part run once; a thread forcing the resumed
  thunk or an outer thunk while the record runs (status 2, one queue,
  the values); the resumed thunk outermost in its run (the record
  retires with no re-freeze) and a waiter killed on the record's
  queue; the outer one resumed (the inner ones are the
  resumer's); a handler's tail inside the region and a raise after
  the resume (it lands in the resumer's frame; the old thread's mask
  untouched); the mask across a resume (four rows) and an unmask
  inside the region with an entry pending (frozen again, finished
  without a second take); the record's mask frame and its copy on
  the resumer, and a `prompt#` with a `mask_` inside a frozen thunk
  (D302); T3279's steps; a delivery at the timer's
  marked spot resumed by another thread; a delivery inside a resumed
  region (the run rule, three orders, nested.hs; and with a mask
  frame or a prompt frame in the outer thunk, D302); async001,
  conc014 and conc015's shapes; a thunk killed at a yield and forced
  again by the same thread; a re-raise through a resumed thunk (with
  a waiter); `<<loop>>` for the runner; a dead runner (the orphan
  rule); `handle-uncaught!` through a resumed region.
- `tests/unit/rt-stack.ss`: `-K`. The walk against `exact-stack-words`
  at 10, 10^4 and 10^5 frames (short by at most a segment), words per
  frame, `stack-words-reach?`; an 8 MB limit on a capped recursion
  under `catch#` (the payload, mask 2, interrupts on, the timer armed,
  the depth past the limit by at most one 1000-tick slice, no repeat
  once shallow); no raise at 10^5 frames under 32 MB; inside a thunk
  (frozen); mask 2 and mask 1 (one entry at the bottom, other threads
  still switched to, raised at the unmask) and a `takeMVar#` under
  mask 2 (raised at the block); a resumer gets the delivery back and
  finishes the thunk; `raise-async-self!`'s result (`#f` queued, `#t`
  in a resumer); inside `atomically#` (raised there and aborted;
  under `mask_`, one entry at the bottom, raised at its end, aborted);
  the dedupe clears (three overflows, three raises); a
  1000-word limit, below one segment, with no raise at 100 frames;
  long slices (main blocked: past the limit by at most one part,
  check-only expiries ran), a check-only expiry makes no switch and
  no rate sample, no limit gives none; the mark: the same count as a
  whole walk shallow, deep, after switches, deeper, after a GC, after
  the stack shrank below the mark, and a walk stopped at the limit
  sets no mark; a thread that overflows again and again still lets
  another run between its rounds; a `StackOverflow` inside
  `atomically#` in a long slice is raised before the bottom and
  aborts it; a raise
  at a check-only expiry resumed by another thread; a fresh `catch#`
  on top of a deep nest each time (later walks meet a mark at once).
  Portable: no walk, nothing raised.
- `tests/unit/rt-thread-status.ss` has status 12.
- `tests/run/core/sched/` (`fork#`, `forkOn#`, a `yield#` spin,
  `threadStatus#` 16, `cmp_thread` of two ids, through vhc-run);
  `tests/run/core/main/fork-exit/`, `fork-noyield/`, `fork-raise/`,
  `delay/`, `preempt/`, `preempt-c0/` and `hog-waiters/` (checked
  with GHC 9.14.1). `hog-waiters/` puts every wait in one program, under
  a hog: a sleeper, `waitRead#` on a pipe, two forcers of one CAF, and
  an exit with the hog and a sleeper still alive.
- `tests/unit/primops-contract.ss`: the arity and result count of
  `fork#`, `forkOn#`, `yield#`, `delay#`, `waitRead#`, `waitWrite#`,
  `threadStatus#`, `listThreads#` and `killThread#` (on the current
  thread, under `catch#`).

## (vhc runtime callback)

`vhc/runtime/callback.sls`: C calling back into Haskell (spec §8.7,
D307). A port of GHC's incall stack (`rts/Task.c`) and of the
bound-thread rule of `scheduleHandleThreadFinished`, with one
capability; spike S11 (D305) is the prototype. It imports thread,
sched, ffi (the rep map, the C finalizer count, C strings), thunk,
apply, stable (the adjustors' stable pointers), exception (the
`runIO` and `runNonIO` names) and rts (`error-belch!`). entry imports it; sched and ffi can't (cycle),
so sched has two hooks for it, set at load. The source is the same in
both variants.

| Export | What it does |
|---|---|
| `(rts:createAdjustor sp sig ts)` | a `"wrapper"` import's entry: the C entry address for the function of stable pointer `sp`, from the signature string at `sig` (an `Addr#`). `ts` is GHC's typestring, checked against `sig` (below) |
| `(rts:freeHaskellFunctionPtr addr)` | unlocks the entry's code, forgets it and frees its stable pointer (if it has one). A Chez error if `addr` is not an entry |
| `(register-foreign-export! slot cname sig f)` | codegen's form for a `foreign export` (below): parses `sig`, adds the export to the pending list, then fills what it can. A bad `sig` is a Chez error |
| `(fill-foreign-exports!)` | fills the slot of each pending export whose slot is in a loaded C library. `hs-main`'s `start!` calls it after it loaded the natives |
| `(pending-export-count)` | the exports not yet filled. For the tests |
| `(make-callback-entry sig f)` | a C entry address for Scheme procedure `f`, signature string `sig` (below). Each C call of it is a callback. The code is locked until `rts:freeHaskellFunctionPtr`. For the tests |
| `(callback-entry-count)` | the entries not freed |
| `(wait-for-incalls!)` | for `hs-main` when `main` returns: waits until no level is left (main's wait, below). Count 0 |
| `(set-callback-exits! on?)` | `hs-main` turns it on: a callback from an unsafe call and a callback thread that dies exit 1, as GHC |
| `(incall-depth)`, `(top-incall-thread)` | the number of levels; the top level's callback thread or `#f`. For the tests |

The signature string: tokens one space apart, `RUN ARG* > RES`.
`RUN` is `io` (`f` takes the args and the state token) or `pure` (the
args only). `ARG` is a rep of `foreign-call` (`int`, `int8` to
`int64`, `word`, `word8` to `word64`, `addr`, `float`, `double`) or
`bool` (C's `HsBool`, an int64: nonzero gives 1); `RES` is an `ARG`
or `void`. So `"io int32 int32 > int32"`, `"io > void"`, `"pure
double > double"`. A bad token or shape is a Chez error. A
`Char` is `word32` (C's `HsChar`; a `Char#` is its code point).
Lowering writes it for a `"wrapper"` import, from the import's
`fwrapper` TYPE: the stub label becomes a string literal of the
signature (spec §7.3 "Literals"). Each
signature has one callable maker, built by `eval` and cached by its
Chez types (as ffi's foreign procedures). The callable is
`__collect_safe __disable_interrupts`.

Note [Incall levels]. All green threads share one C stack, and Chez
wants C frames to return LIFO. So each callback is a level on a stack
(top first), and only the top level returns.

The entry checks, in order:

1. A C finalizer is running (ffi's `c-finalizer-running?`): GHC's
   `rts_lock` error, four lines, then exit 1 with no flush.
2. Another OS thread than the loader's: a Chez error.
3. Count 1 with the current thread at 0: an unsafe caller. With the
   exit flag on, GHC's non-threaded error (`schedule()`):
   `PROG: schedule: re-entered unsafely.` and its hint line, exit 1
   with no flush. With it off (tools, the tests), the callback runs
   and the caller gets status 10 on `'foreign`.
4. Count 2 with the current thread at 10 or 11 on `'foreign`: a safe
   caller. It enables once first (D306 (9)).
5. Anything else ("a callback inside a window", "with no current
   thread"): a Chez error, with interrupts fully on.

Then, at count 1:

- `kc` comes from `call/1cc`, and the caller is switched out.
- A record is pushed. It holds `kc` and the caller strongly, and the
  callback thread weakly.
- The callback thread is spawned (`spawn-thread!`: mask 0, no
  handlers, no prompt, errno 0, at the back of the queue). The next
  thread runs.

The callback thread runs a thunk of `f` applied to the args under
`base`'s `runIO` (an `io` signature) or `runNonIO` (`pure`), as GHC's
stub, and forces the result. The thunk puts the whole application
inside their `catch` (GHC's `rts_apply` builds an AP for this). So an
uncaught exception goes to `topHandler`, which exits. Both are roots
(exception's `runtime-roots`). Without them (tools, the tests) an `io`
action runs as it is and a `pure` value is just forced; then an
uncaught exception kills the callback thread (below). Then:

- Its record is on top. The thread is finished and the record pops.
  The caller is switched in with a cont that gives the result to
  `kc`; a safe caller's cont disables once more first. So the caller
  is the current thread, with its head, errno and counter, before C
  returns.
- Else it parks. The result goes in the record, and the thread is
  finished at once (16; `killThread#` on it gives 0).

A pop that leaves a parked (or dead, below) record on top queues a
work item for it (sched's "Work items"). If the record is still the
top, the item returns the result (or exits, for a dead one). Else a
new level came first: it does nothing, and the next pop queues
another.

Main's wait. `hs-main` calls `wait-for-incalls!` after `main`. With
levels left, main is marked finished (16, its throwers woken: GHC's
`ThreadComplete`), held, and switched out. The pop that empties the
stack queues it again. A thread that runs first may call back again,
so main looks again, and waits again until no level is left. Then
the exit.

A callback thread that dies (an uncaught Haskell exception, a kill
before it ran) goes to sched's died hook. With the exit flag on, it
is GHC's `Killed` status: `PROG: SITE: uncaught exception`, exit 1
with no flush. SITE is the C name of a foreign export (as in GHC),
else `foreign callback`. On top, the exit is at once. Below
the top, the level is marked dead, and its work item exits when it is
the top: the levels above return first, as in GHC. With the flag off
(tools), the level stays, with its caller at 10, until the reset.

The tool reset drops the levels (sched's reset hook). Their C frames
stay on the C stack, about 320 bytes each (D305 (8)). The next return
below them drops them.

A `"wrapper"` import's binding does `newStablePtr f`, then
`createAdjustor sp sig ts`. `rts:createAdjustor` reads `sig` (a C
string), checks `ts` against it, and makes an entry. `ts` has one
char per arg (native adjustors, as on x86_64), or the result's char
and then one per arg (libffi, as on aarch64). Each char must be
GHC's for its token (`primTyDescChar`, 64-bit):

| Token | Char |
|---|---|
| `int`, `int64`, `bool` | `L` |
| `word`, `word64` | `l` |
| `int8`, `word8` | `B`, `b` |
| `int16`, `word16` | `S`, `s` |
| `int32` | `W` |
| `word32` | `w`, or `l` (a `Char`: GHC's `Char#` is WordRep) |
| `addr` | `p` |
| `float`, `double` | `f`, `d` |
| `void` (result only) | `v` |

A bad `sig` or `ts` (not an address, NULL, or not fitting) is a Chez
error and makes no entry. Each call derefs `sp` at the entry, before
the callback thread is made, as GHC's stub does right after
`rts_lock`. So a thread that runs first may free the `FunPtr`, or
reuse its slot, and the call still runs `f`. A freed `sp` there is
an entry error (a Chez error, interrupts fully on).
`rts:freeHaskellFunctionPtr` unlocks the code, drops the entry and
frees `sp`. The freed code can be collected. A callback may free its
own `FunPtr` (a one-shot). A call of a freed entry is undefined, as
in GHC.

Foreign exports (Note [Foreign exports]). The `.capi.c` of a module
with a `foreign export CNAME` has a global slot, a C function pointer
that starts at 0, and a stub `CNAME` that calls through it. An empty
slot is C10: the stub prints `CNAME: foreign export called before the
Haskell side is loaded` through `errorBelch` and exits 1. Once
`hs-main`'s `start!` has given the seed the program name (Note
[Program start] step 5), `errorBelch` puts `PROG: ` before it. The module
ends with one `(register-foreign-export! SLOT CNAME SIG f)` per
export, `f` its binder. It parses `SIG` and adds the export to the
pending list. Then `fill-foreign-exports!` fills each pending slot
that is in a loaded library: an entry for `f` (as
`make-callback-entry`, locked, never freed), its address written into
the slot. The others stay pending. Modules load before the natives,
so `hs-main`'s `start!` fills again right after it loaded them (Note
[Program start] step 4). A slot still missing then stays empty. The binder is
often a CAF that only names the function (GHC's `$fstable`): the
callback thread forces `f` before it applies it. The site of an
export's callback is its C name. The reset keeps the exports.

### Differences from GHC

- In a tool (the exit flag off), a callback from an unsafe call runs.
  A pending exception of such a caller is delivered at its next safe
  point after the return. GHC's non-threaded RTS exits 1 (programs do
  too).
- The deadlock step also runs while a level is parked or main waits.
  A callback thread blocked for good gets `BlockedIndefinitelyOnMVar`
  (or its kin): `runIO`'s top handler prints it, exit 1. GHC's
  non-threaded RTS keeps re-queueing the finished bound thread, so
  its deadlock check never fires and the program hangs.
- A wrapper's death message says `foreign callback`. GHC names the
  wrapper's stub label there (an export's C name is the same as
  GHC's).
- An export works only after `hs-main` loaded the natives. GHC fills
  its table in a C constructor, so there a C constructor may call
  one. Here that call is C10.
- No `_stub.h` for exports: C code declares the prototype itself.
- Chez loads every C library with `dlopen(path, RTLD_NOW)`, so it is
  local. C code in another library can't link against an export (or
  any `libvhc-*` symbol) unless it lists that library as DT_NEEDED.
  In GHC the symbol is global.
- A Chez error in a callback thread is an internal error in a
  program; in a tool it leaves the level until the reset.
- A result that doesn't fit its C type is a Chez error at the return
  (GHC truncates). Well-typed Haskell can't give one.
- A kill of the top callback thread (with the exit flag on) exits at
  once, inside the killer's window. GHC exits when the killed thread
  next runs.
- A callback from a C finalizer of `finalizeWeak#` prints the C
  finalizer error. GHC prints "schedule: re-entered unsafely." there
  (it sets `running_finalizers` only in its collection's runs). Exit
  1 either way.
- `createAdjustor`'s second arg is a signature string, not a C stub
  label: there are no adjustor stubs.

### Tests

- `tests/unit/rt-callback.ss`: the signature errors and the entry
  count; the adjustors through `foreign-call` (every token, as for
  `make-callback-entry`; the free: the count, the stable pointer
  freed, the code collected, a second free and a non-entry are Chez
  errors; a free and a slot reuse by another thread before the
  callback thread runs; a callback that frees its own `FunPtr`; a bad
  signature, typestrings of the wrong length or with a wrong char, a
  label or NULL for the signature, NULL for the typestring: Chez
  errors, no entry; both typestring forms, and `l` for `word32`); one call from an unsafe and a safe caller (what the callback
  thread sees: a fresh thread, mask 0, no frame or prompt, interrupts
  on, errno 0, the caller at 10 on `'foreign`; the caller's state
  after: current, head, errno, status, mask, interrupts); every token
  once; libc `qsort`, safe and unsafe (sorted, a fresh thread per
  comparison, at the back of the queue), and at `-C0` with a timer
  switch inside; nested levels (2 and 51); the park (status 16,
  `killThread#` 0, B returns before A), the re-park, a `-C0` sweep of
  two callers; a callback blocked on an MVar with a third thread on
  the caller's thunk; a child that outlives its callback; `control0#`
  against the caller's prompt, `mask_` inside; `throwTo` to the
  caller (safe: the leave hook delivers; masked: the mask's end;
  unsafe: the next yield); the reset; a kill before the thread runs;
  the deadlock step resurrects a blocked callback thread; the
  guardian never hands the caller back; `wait-for-incalls!` from
  main, also with a second call back before main runs; the entry
  errors; the C finalizer flag, also after a raise, and after a jump
  out (on until the tool reset); main finished once across main's
  wait. In a child process through `hs-main`: main's wait, the death
  exit (a kill before the thread runs, and an uncaught exception below
  the top), the exit on a callback from an unsafe call, the exit on a
  callback from a C finalizer (gc's step and `finalizeWeak#`),
  `runIO`/`runNonIO` bound (each gets a thunk and its handler
  catches), and the result forced after `runIO` (a lazy one comes
  back forced; a raise there exits 1). A wrapper whose stable
  pointer holds a thunk of the function: it is forced first.
- Foreign exports, in the same file. The test builds small C
  libraries with cc: slots, and stubs that call through them, as a
  `.capi.c`.
  - A library loaded first is filled at register.
  - One loaded later stays pending until a fill. A second fill does
    nothing.
  - A call of a stub runs `f`. Bool args and results are 0 or 1. A
    pure export whose binder is a thunk is forced first.
  - A bad signature is an error and pends nothing.
  - In a child: exports registered before `hs-main` are filled after
    its load, and a death names the export. A binder that raises
    when forced is caught by `runIO` and `runNonIO` when they are
    bound; without them, its death names the export (io and pure).
- `tests/unit/run-core.ss`: `main/ffi-export-conc021` and
  `main/ffi-export-conc039` (GHC's shapes) build the case's
  `.capi.c` into a library and run with it, through `vhc-run` and
  linked.

Whole programs: batch 6 of `tests/run/ghc` (D311): T5611 and T5611a
(a `throwTo` to a thread in a safe and an unsafe `sleep`), conc040
(a `wrapper` and a `dynamic` import, an exception thrown to the
caller), conc021 and conc039 (`foreign export`s called through safe
imports; conc039 is main's wait). And `tests/run/main/Callbacks`:
`wrapper` and `dynamic` imports, a `Bool` result, libc `qsort`, a
GC in a callback, 300 nested levels, `freeHaskellFunPtr`, and
`&malloc` and `&write` called through `dynamic` imports.

## (vhc runtime async)

`vhc/runtime/async.sls` holds `killThread#` (spec §8.6, D279,
D280). It imports thread and sched (`throw-to-self!`, `raise-in!`,
`queue-throwto!`, `block!`, `interruptible-now?`). The source is the
same in both variants.

| Primop | Procedure | Returns |
|---|---|---|
| `killThread#` | `(prim:killThread^ t e)` | on the current thread: GHC's `stg_killMyself`, `e` raised at once, mask or not (#3279); 0 only when the thread is resumed. On another thread: GHC's `throwTo` (below), 0 |

`e` is stored as it is, not forced (GHC does not enter it). The
message a Scheme-level catcher prints is "Haskell exception", as for
`raise#`. The delivery is sched's (above, "Async exceptions").

Another target: Note [Throwing], a port of `throwToMsg`
(rts/RaiseAsync.c). One window, count 0 at entry, GHC's cases in
order:

| # | Target | Action |
|---|---|---|
| 1 | the current thread | `throw-to-self!` |
| 2 | status 16 or 17 | 0 |
| 3 | its first entry is raised | no frame (STM frames don't count): 0; else as 6 |
| 4 | status 10 or 11 (a safe C call) | `queue-throwto!` and the thrower blocks, status 12, whatever the mask (GHC's `BlockedOnCCall`). The target's leave hook delivers at the return if it is unmasked. Any other status but 0, 1, 2, 3, 4, 5, 6, 12, 14: a Chez error |
| 5 | `interruptible-now?` (mask 0; mask 2 and status 1, 14, 3, 4, 5, 6, 12; inside a transaction too, D290) | `raise-in!`, 0 |
| 6 | else (mask 1; mask 2 and runnable or on a blackhole) | `queue-throwto!`, and the thrower blocks on the entry, status 12 |

A blocked thrower wakes with 0 when the target takes its entry or
ends. It is held only by its entry (D103). Status 12 is
interruptible: killed while blocked, its entry leaves the target's
`pending`. Its `resume` runs `killThread#` again (GHC's
`stg_block_throwto` frame), in the thread that resumes it.

## (vhc runtime cont)

`vhc/runtime/cont.sls` holds `newPromptTag#`, `prompt#` and
`control0#` (spec §8.6, D57, D300). It imports thread (the records
and the list helpers live there: control, stm and sched use them
too), exception (the raise by name), thunk (`update-list-head`,
`whnf`), control (`restore-mask!`), prims
(`run-in-empty-continuation`) and apply. Nothing imports it but the
umbrella. The source is the same in both variants. The checker checks
it (`--no-types`). See Note [Delimited continuations] there and Note
[The metacontinuation] in thread.

| Primop | Procedure | Returns |
|---|---|---|
| `newPromptTag#` | `(prim:newPromptTag^)` | a fresh `prompt-tag` (ids from 1, in a window). Two calls must never be merged |
| `prompt#` | `(prim:prompt^ tag io)` | `io`'s value, or `f`'s from a `control0#` to this prompt. One value |
| `control0#` | `(prim:control0^ tag f)` | `m`'s value, when `k m` resumes here. One value |

The model (the spike's, `spikes/s10-cont/`, D299):

- `prompt#` pushes a frame, then runs `io` in the empty continuation:
  a `call/cc` in the body reaches only the body. The outer is
  `call/cc`, as a copy of the frame can exit through it again. The
  body's exit pops the top frame and goes to its outer. The top
  frame's head must be the current head: else a Chez error, raised
  before the pop, so nothing changes. A `prompt#` inside a thunk
  frozen by a delivery passes: the resume puts a copy of its frame,
  with the same head, on the resumer (thunk's resume, D302).
- `control0#` fails with `NoMatchingContinuationPrompt` (by name,
  the placeholder symbol when `base` is not loaded, GHC's text) and
  changes nothing when there is no frame with the tag, the head moved
  (a thunk under evaluation between) or the trec is not the one at
  the push. Else it takes the body's continuation, keeps the region's
  handler frames and the prompt frames above the matching one, cuts
  both lists and drops the matching frame too (GHC). The mask becomes
  the prompt's (GHC's rule 1); when that is 0, a pending async
  exception is delivered in the outer, before `f`. `f` is forced and
  called in the outer, with `k`. `captured` notes whether the region
  holds a mask frame (`masked?`).
- `k` is a function value of arity 2 (the action, then `State#`), as
  GHC's `stg_CONTINUATION`: `(apply2 k m 0)`, or a PAP through
  `apply1`. It pushes an end-of-region frame (outer: the caller's
  continuation) and copies of the region's prompt and handler frames,
  placed by counts (thread's `splice-prompt-frames!` and
  `splice-handler-frames!`). The copies get the caller's head and
  trec. The mask follows GHC's rules 2 and 3 (D302): the mask becomes
  the capture mask iff the region holds a mask frame, else the
  caller's stays, and when that sets 0 `restore-mask!` runs in the
  region before `m`; the copies of the outermost region mask frame
  and of the frames below it get the caller's mask, the ones above
  keep theirs, and with no mask frame all get it; a copied prompt
  frame gets the caller's mask iff no region mask frame is below it.
  Nothing captured is changed: `k` can run many times, in any
  thread. `k`'s data is a private `captured` record (uid
  `vhc:captured-2`).
- Windows: every write of `handlers` or `metacont`, with the jump
  that goes with it, is one window that starts before the read of
  `(current-thread)`. The capture, the resume and the exit end it in
  the target continuation. Only `catch#`'s window has a test; the
  others hold by reading.

Tests: `tests/unit/rt-cont.ss` (both variants): the spike's cases
1-4 and 8 and its stress, a copy's handler count re-based and the
order of two copies, a capture through a resumed region, `k`
from another thread, a failure that changes nothing, `k` and `f` as
function values, rule 1 with a delivery at the capture, case 5 (the
mask rules 2 and 3 on GHC's programs `cont_exn_masking`, T23513,
`mask_between`, `mask_two_catch`, `handler_cap`, `same_mask`,
`nogrow` as a known difference, a prompt above a mask frame, the two
deliveries, a region `catch#` that re-raises or returns with a kill
queued, a mask frame on the list; D302), the landings, depths and
the restart, preemption, case 6 (a `prompt#` in a frozen thunk comes
back on the resumer: the copy, its depth, `control0#` fails, the
value; a kill caught inside a body; a thread with only an STM frame
outside the prompt), the push window of `catch#` (a delivery just
before the push, the thunk resumed in another thread), and the tool
reset.
`tests/unit/primops-contract.ss`: `control0#` runs inside a
`prompt#` of its tag and resumes `k` (D301). Through the backend:
`tests/lower/cont.vcore` (the IR; two `newPromptTag#` from
one token stay two), `tests/codegen/cont.vcore` (the forms and the
calls), `tests/run/core/cont` (ContIO's shift and the nondeterminism
handler) and `tests/run/core/main/cont-missing` (no prompt: GHC's
message, exit 1).

Whole programs: batch 5 of `tests/run/ghc` (D304): cont_simple_shift,
cont_exn_masking, cont_missing_prompt_err, cont_nondet_handler,
cont_stack_overflow and T23513, each with its own `P/ContIO.hs`.

## (vhc runtime mvar)

`vhc/runtime/mvar.sls` holds the eight `MVar#` primops, and the
removal hook for async exceptions. It imports thread and sched
(`block!`, `wake!`, `set-mvar-remove-hook!`). The source is the same
in both variants.

An `MVar#` is a sealed record: the slot and a queue of blocked
threads (uid `vhc:mvar-2`). A private marker in the slot means empty
(GHC's `END_TSO_QUEUE`). The marker's type is private, so no Haskell
value is `eq?` to it, and it never leaves the library. Payloads are
stored as they are: never forced, unlifted ones too (`a_levpoly`).
The record has identity, so `sameMVar#` works (in `base` it is
`unsafePtrEquality#`, which wraps `reallyUnsafePtrEquality#`), and so
will a `Weak#` keyed on an `MVar#`.

| Primop | Procedure | Returns |
|---|---|---|
| `newMVar#` | `(prim:newMVar^)` | a new empty MVar |
| `takeMVar#` | `(prim:takeMVar^ m)` | the value. Empty: blocks (status 1) until a put hands it one |
| `readMVar#` | `(prim:readMVar^ m)` | the value; the MVar stays full. Empty: blocks (status 14) |
| `putMVar#` | `(prim:putMVar^ m v)` | 0. Full: blocks (status 1) until a take makes room |
| `tryTakeMVar#` | `(prim:tryTakeMVar^ m)` | `(values 0 0)` if empty, else `(values 1 v)` |
| `tryPutMVar#` | `(prim:tryPutMVar^ m v)` | 0 if full (the old value stays), else 1 |
| `tryReadMVar#` | `(prim:tryReadMVar^ m)` | `(values 0 0)` if empty, else `(values 1 v)` |
| `isEmptyMVar#` | `(prim:isEmptyMVar^ m)` | 1 if empty, else 0 |

The protocol is GHC 9.14.1's (`rts/PrimOps.cmm`), see Note [MVar
queue] (D272):

- Each MVar has one FIFO queue of waiters (GHC's `StgMVarTSOQueue`):
  the thread, the kind (take, read, put) and a put's value. An empty
  MVar's queue holds readers and takers, a full one's holds putters.
- `readMVar#` on empty pushes its waiter at the front, as GHC. So
  one put wakes the readers newest first, then the first taker.
- A take on a full MVar does the first putter's put: the MVar stays
  full and the putter is woken. Else the MVar is now empty. A take
  clears the slot, as GHC does: the MVar keeps no reference.
- A put on an empty MVar wakes every reader at the head with the
  value, then hands it to the first taker: the MVar stays empty. No
  taker: the value is stored.
- Woken threads go to the back of the run queue; the waker keeps
  running. A woken thread already has its value, so a later op can't
  take it first (no barging). The try forms never block, but can
  wake others the same way.
- A failed try gives the fixnum 0 as the value (GHC gives a dummy
  closure). A fixnum is a valid lifted value, so a stray `seq` on it
  is fine.
- Each primop body is one interrupt window (D109, D236 (2)); `block!`
  is called last, with the count at exactly 1 (Note [Windows in
  sched]). So a primop must not be called with interrupts off.
- Each blocking op passes `block!` a `resume` that runs the op again
  (GHC's `stg_block_takemvar`, `_readmvar`, `_putmvar` frames). An
  async exception takes the thread off the queue (a put's value is
  dropped with the waiter), so a resumed thread must do the op from
  the start (D278 (1)).

A blocked thread's `blocked-on` is its own waiter. A waiter is live
while that holds; a walk drops the others (stale ones: only the tool
reset leaves them, as `reset-scheduler!` clears main's `blocked-on`).

`(remove-from-mvar-queue! t)` is GHC's `removeFromMVarBlockedQueue`,
for `throwTo` and sched's `block!` entry, which reach it through
the hook mvar sets at load (`set-mvar-remove-hook!`: sched can't
import mvar). Interrupts off. If `t` waits in a queue, it is
unlinked (a put's value dropped) and the result is `#t`: `t` stays
blocked and the caller wakes it. Else `#f`: the op already committed.
A real unlink, not a tombstone: a tombstone would keep the thread
reachable through a live MVar (D103). `(mvar-queue-length m)` counts
the waiters, stale ones too (for the tests).

D103: only the MVar's queue holds a blocked thread. thread, waiter
and MVar form a cycle the collector can drop whole.

A thread blocked on an unreachable MVar gets
`BlockedIndefinitelyOnMVar` at the next collection that sees it
(gc's step, D295). When nothing else can run, sched's deadlock loop
runs that step itself (D297, "Deadlock" in sched), as GHC. In a tool
there is no such loop: sched's `run-next!` raises a Chez error, "no
threads to run" (D271 (3)). In vhc-run, if main blocks last the NAME
prints `*** exception: ...` and vhc-run resets; if a forked thread
blocks last it is "vhc-run: internal error", exit 2.

Differences from GHC:

- GHC's main thread waits when the MVar is reachable from another root
  (a signal handler, a `StablePtr`, a live weak's finalizer: D107);
  so does ours (D297), when there is a signal to wait for. A dead
  weak's finalizer keeps no thread, as GHC (D295).

Tests: `tests/unit/rt-mvar.ss` (the exports; each primop's result
and effect with one thread; take, read and put that block, with the
status, the waiter and the queue length; the hand-off and no
barging; readers woken in GHC's order, readers only, 1000 readers;
100 producers and 50 consumers in FIFO order; a ping-pong of 1000
round trips; the try forms with and without waiters; `withHandle'`'s
re-entrant take blocking (status 1); the hook on a taker, a putter,
a reader at the head, middle and tail, and after commit; a blocked
thread collected (D103); the interim deadlock and the stale waiter).
`tests/run/core/mvar/` runs compiled Core, with forked threads (a
hand-off, a blocked putter, a blocked reader, `tryPutMVar#` to a
blocked taker). Its output is checked against GHC 9.14.1 at `-O0`.
The contract test checks the eight primops' arity and result count.

## (vhc runtime mutvar)

`vhc/runtime/mutvar.sls` holds the seven `MutVar#` primops. It
imports thunk, apply (`apply1`) and data (`force-field!`,
`force-car!`). The source is the same in both variants.

A `MutVar#` is a Chez box. The contents are stored as they are:
never forced, unlifted ones too. The box has identity, so
`sameMutVar#` (`reallyUnsafePtrEquality#`) works.

| Primop | Procedure | Returns |
|---|---|---|
| `newMutVar#` | `(prim:newMutVar^ v)` | a new box holding `v` |
| `readMutVar#` | `(prim:readMutVar^ mv)` | the contents |
| `writeMutVar#` | `(prim:writeMutVar^ mv v)` | one unspecified value; stores `v` |
| `atomicSwapMutVar#` | `(prim:atomicSwapMutVar^ mv v)` | the old contents; stores `v` |
| `casMutVar#` | `(prim:casMutVar^ mv old new)` | `(values 0 new)` and stores `new` if the box holds `old` (`eq?`), else `(values 1 cur)` |
| `atomicModifyMutVar2#` | `(prim:atomicModifyMutVar2^ mv f)` | `(values x z)`, below |
| `atomicModifyMutVar_#` | `(prim:atomicModifyMutVar_^ mv f)` | `(values x z)`, below |

Every read-modify-write is a `box-cas!` loop, as in GHC's threaded
RTS. So no interrupt window is needed, with M4's threads too (D109's
tier 2 says `with-interrupts-disabled`; a CAS loop does the same job
here). A CAS fails when another thread wrote the box in between (the
timer can switch inside the loop), or spuriously; the loop
retries. `casMutVar#` retries too when the box still holds `old`
after a failure.

### atomicModifyMutVar2#

As GHC's `stg_atomicModifyMutVar2zh`. With `x` the old contents:

- `z` is a thunk of `f x` (a `thunk2`: s1 is `f`, s2 is `x`);
- `y` is a thunk of `sel_0 z` (a `thunk1`: s1 is `z`);
- the new contents is `y`, and the result is `(values x z)`.

`atomicModifyMutVar_#` is the same without `y`: the new contents is
`z`.

Nothing is forced by the op: not `f`, not `x`. `x` may be a thunk
(the `y` of an earlier call) and comes back as it is. `f` runs once,
when `z` or `y` is first forced. `f` may be a thunk: `z` forces it,
then applies it with `apply1`.

The two code procedures follow the contract of (vhc runtime thunk):
`z`'s code clears s2 before it calls anything, neither reads s1 or
`code`, and both give a value in WHNF. So if `f` raises, `catch#`'s
re-raise update heals `z` (and `y`, if `y` was forcing `z`): forced
again they raise the same payload, and `f` does not run again.

`sel_0` forces `z`, then gives field 0 of a record or the car of a
pair, in WHNF and written back (`force-field!`, `force-car!`). In
base, `f` always gives a tuple or another constructor.

Differences from GHC:

- GHC's `sel_0` takes the first payload word of any closure: the
  first pointer field, as GHC puts pointers first. Ours takes field 0
  of a record or the car of a pair. They differ only when the first
  field is unlifted or unpacked, and the primop forbids that (its
  first field must be lifted).
- A value that is neither a record nor a pair (a fixnum, a function)
  is a Chez error: `y` stays blackholed, and a later force says
  `<<loop>>`. A record with no stored field (all fields zero-width)
  is not caught: `force-field!` reads an unchecked slot and gives
  garbage. base never does either.
- GHC's `y` is a selector thunk: once `z` is evaluated, the GC
  replaces `y` by the field, and the rest of `z` can die. Ours is a
  plain `thunk1` (selector thunks are M5, spec §8.2). Until `y` is
  forced it keeps `z`, so the whole result, alive. That is at most one
  result per `MutVar#`. Example: after `atomicModifyIORef'` the
  IORef keeps the `res` alive until the contents is read and forced.
- `casMutVar#` compares with `eq?`: equal fixnums succeed, equal
  bignums that are distinct objects fail.
- A forced ticket: once a variable is forced, generated code uses the
  value, not the thunk. A CAS with that value fails against a box that
  still holds the thunk. The value the failure returns then works as
  the ticket. GHC can do the same (it depends on whether a GC has
  run).

### Tests

`tests/unit/rt-mutvar.ss`: the exports; new, read and write (a thunk
stored unforced and back `eq?`, an unlifted payload); the laziness
of `atomicModifyMutVar2#` (f not run by the op, `x` back `eq?` and
unforced, `y` in the box, f run once whatever is forced first, a
thunk in field 0 forced once and written back, a pair result, two
calls in a row); the code contract (s2 cleared before `f` runs, a
thunk `f`, an arity-2 `f` giving a PAP); the re-raise (`z` first and
`y` first, the same payload, `f` run once, then `check-clean!`);
`sel_0` on a fixnum (a Chez error, then `<<loop>>`);
`atomicModifyMutVar_#`; base's `atomicModifyIORef'` and
`atomicModifyIORef'_` shapes; `casMutVar#` (success, failure, the
failure's value as the next ticket, bignums, fixnums);
`atomicSwapMutVar#`. The contract test checks the seven primops'
arity and result count, with boxes as `MutVar#` args. No compiled
Core test yet.

## (vhc runtime stm)

`vhc/runtime/stm.sls` holds the eight STM primops. It imports
exception, thunk, thread, apply, control and sched (`block!`, `wake!`,
`set-stm-remove-hook!`, `set-stm-switch-in-hook!`,
`set-stm-abort-hook!`, `restart-transaction!`). The source is the same in both variants. It
ports GHC 9.14.1's STM with `STM_UNIPROC` (`rts/STM.c`): a transaction
keeps a log, and nothing reaches a TVar before the commit (D286). A
retry that reaches `atomically#` waits until a commit changes a TVar
it read (D287).

A `TVar#` is a sealed record with the committed value and the watch
queue (uid `vhc:tvar-2`). Payloads are stored as they are. The thread's
`trec` field holds the innermost level of the running transaction
(`#f` outside). A level is a sealed `trec` record (uid `vhc:trec-3`):
the parent level (`#f` at the top), the entries, newest first, and a
condemned flag. An entry (uid `vhc:trec-entry`, private) is a TVar,
the value seen first (expected) and the value now (new).

| Primop | Procedure | Returns |
|---|---|---|
| `atomically#` | `(prim:atomically^ stm)` | `stm`'s result. One value |
| `retry#` | `(prim:retry^)` | never: see below |
| `catchRetry#` | `(prim:catchRetry^ first alt)` | `first`'s result, or `alt`'s if `first` retried. One value |
| `catchSTM#` | `(prim:catchSTM^ code handler)` | `code`'s result, or the handler's. One value |
| `newTVar#` | `(prim:newTVar^ v)` | a new TVar holding `v` |
| `readTVar#` | `(prim:readTVar^ tv)` | the value in the log. A Chez error outside a transaction |
| `readTVarIO#` | `(prim:readTVarIO^ tv)` | the committed value, inside a transaction too |
| `writeTVar#` | `(prim:writeTVar^ tv v)` | one unspecified value. Writes the log only. A Chez error outside a transaction |

For sched's hook and the tests: `(remove-from-tvar-queues! t)`, the
status-6 removal hook (sched calls it through `set-stm-remove-hook!`,
the tests call it directly), and
`(tvar-watcher-count tv)`, the nodes in `tv`'s queue, stale ones too.
sched also calls the unexported `validate-in-flight!` through
`set-stm-switch-in-hook!` (below, "In-flight validation").

### The log

As GHC's `stmReadTVar`, `stmWriteTVar` and the merges:

- `readTVar#`: an entry in the current level gives its new value. An
  entry in an outer level is copied into the current level. With no
  entry, the TVar's value `v` is read and `(tv v v)` added.
- `writeTVar#`: sets the entry's new value in the current level. An
  outer entry gives the new entry's expected value; with none, the
  TVar's value does.
- An inner level never gets a fresh read entry when an outer level
  has one (GHC #7493). So a merge can always write the inner new
  value over the parent's.
- `catchRetry#` and `catchSTM#` open a level. A normal return merges
  it into the parent (`merge_update_into`): two entries with
  different expected values condemn the parent, and a condemned level
  condemns its parent. A retry or an exception aborts it: its writes
  go, its reads are merged up the chain (`merge_read_into`), and a
  different expected value condemns the level where it is found.
- Validation: a level is valid when it is not condemned and each
  entry's TVar holds the expected value (`eq?`). The commit writes the
  updates (new not `eq?` to expected).
- Lookup is linear up the chain, as GHC's `get_entry_for`: a
  transaction over n TVars is O(n²). 10⁴ TVars read and written in one
  transaction take about 40 ms (D286).

See Note [The log] in the source.

### The landings

**Three frames** (D285). `atomically#`, `catchRetry#` and `catchSTM#`
each push a `handler-frame` with a tag in the handler slot
(`atomically-frame-tag`, `catch-retry-frame-tag`,
`catch-stm-frame-tag` in exception): GHC's `ATOMICALLY_FRAME`,
`CATCH_RETRY_FRAME` and `CATCH_STM_FRAME`. Each landing closes over
what it needs (the level, head, mask). Exceptions take the one
funnel, which writes no mask at an STM frame (GHC's `stg_raisezh`
only does at a `CATCH_FRAME`). `catchRetry#` and `catchSTM#` set
their new level inside the `call/1cc` lambda, just before the push.
The level store and the push are one window that reads the thread
too, as `catch#`'s (D300 (6)). Each frame's depth is
`metacont-depth` at the push.

**Retry is not an exception** (GHC's `findRetryFrameHelper`). `retry#`
walks the handlers to the innermost `catchRetry#` or `atomically#`
frame and calls its escape with the retry marker. It passes
`catchSTM#` frames: their landings don't run, and the landing that
gets the retry aborts their levels first (`unwind-to!`). A `catch#`
frame on the way (an IO `catch#` through `unsafeIOToSTM`) is a Chez
error: GHC asserts there is none.

**Every landing turns interrupts off first**, then pops its frame and
does its trec work in that window. The pop is `pop-to-frame!` (D300):
the handlers become the frame's `outer` and the metacontinuation is
cut to its depth. The frame is the thrown's, or the top one on a
normal return; on a retry it is the first frame that is not a
`catchSTM#` one (`stm-landing-frame`: the retry passed them). For
`atomically#` that window is the commit: validate, write, clear the trec (§8.6's global lock).

- `atomically#`: a nested one raises `NestedAtomically` by name, as
  `stg_atomicallyzh`. Else it makes a top level and pushes its frame.
  The landing:
  - the re-run marker (`stm-rerun-mark`, from sched's
    `restart-transaction!`, or from run 2's resume of a delivery in a
    resumer, D290): tested first. It runs `atomically#` again and
    nothing else, and reads none of the landing's state (`tr`,
    `head`, `mask`): the restart already cleared the trec,
    popped the handlers, cut the head and wrote the mask, and in a
    resumer they are the resumer's. So it is right in any thread
    (GHC's `stg_atomically` closure, #5866; D288).
    The rest of the landing is `atomically-landing`, a procedure of
    its own, so no read comes before the test;
  - a normal return: valid, write the updates and clear the trec;
    invalid, clear it and run the transaction again by a tail call
    (constant stack);
  - an exception: validate first (GHC's `stg_raisezh` at an
    `ATOMICALLY_FRAME`). Valid: drop the trec and raise it again, with
    the same message, to the next frame out, in the same window. The
    head and the mask are left to the outer frame's landing. Invalid:
    the thunks above the frame's head get the re-raise update and the
    head is cut back, in the landing's window. Until `restore-mask!`
    the mask is the raise point's (the funnel writes none at an STM
    frame); then it goes back to the one at the push (at 0 a pending
    async exception is delivered there, to the frame outside), and
    the transaction runs again;
  - a retry: abort the `catchSTM#` levels it passed, clear the trec,
    put the mask back, then wait (below).
- `catchRetry#` (`orElse`):
  - a normal return: merge the level;
  - a retry: abort the level and call `alt` in tail position, in the
    parent level, so a retry in `alt` goes to the next frame out (GHC
    keeps the frame with `running_alt_code` and a new level for that;
    the parent ends with the same entries), and `orElse` loops run in
    constant stack;
  - an exception: abort the level and raise it again in the window,
    as `atomically#` does. GHC's `raiseExceptionHelper` aborts the
    nested trec at a `CATCH_RETRY_FRAME` and walks on without landing:
    the same result. The head and the mask are left to the outer
    landing.
- `catchSTM#`:
  - a normal return: merge the level;
  - an exception: abort the level, set the trec to the parent, then
    land like `catch#` (the re-raise update and the head cut, one window). **The handler
    is not masked**: GHC's CATCH_STM_FRAME branch leaves the mask
    alone. After the window `restore-mask!` puts back the mask at the
    push (it differs when a mask primop inside `unsafeIOToSTM`
    raised), as the mask invariant asks. Always: at 0 a pending async
    exception is delivered there and aborts the transaction before
    the handler runs (D290). GHC's handler runs masked when the mask
    differed (§11). The handler call is a tail call, in the parent
    level.
- A retry never runs a `catchSTM#` handler.
- A retry landing checks that the update-list head is the one at the
  push. A retry from inside a thunk under evaluation is a Chez error
  (unsupported; GHC doesn't expect it either).

See Note [STM frames] in the source.

### The wait

As GHC's `stmWait`, `stmReWait`, `unpark_waiters_on` and
`remove_watch_queue_entries_for_trec` (D287), with MVar's protocol:

- In one window: validate the top level; invalid, run again; valid,
  push a node `(thread . trec)` on the queue of each TVar of its
  entries and `block!` with status 6, `blocked-on` the trec and
  `thread-trec` `#f`. The reads of aborted `orElse` and `catchSTM#`
  levels are in the top level, so it waits on them too. An empty read
  set waits until a collection finds the thread unreachable, then gets
  `BlockedIndefinitelyOnSTM` (D295).
- The commit wakes the live watchers of each updated TVar, entries
  oldest first, waiters oldest first, with a private marker; then the
  woken threads leave all their other queues (one sweep per queue).
- A woken thread validates again: still valid, it waits again with no
  Haskell code run; invalid, it runs again. `resume` is a fresh
  `atomically#`, and so is a re-wait in a resumer that is another
  thread. When the thread that blocked forces the frozen thunk itself
  (it caught the kill), it waits again with the old trec: still valid,
  the body does not run again (GHC runs it again; only
  `unsafeIOToSTM` effects show it).
- Status 6 is interruptible: a kill at mask 0 or 2 takes the thread
  off its queues (the hook) and raises; at mask 1 the thrower blocks.
- After the tool reset main's nodes stay, stale: the next wake drops
  them. Children waiting at a reset keep live nodes, as MVar waiters
  do: tests wake or kill them first.

See Note [The wait] in the source.

### Differences from GHC

- Only updated TVars wake their watchers; GHC with `STM_UNIPROC` wakes
  those of every TVar the transaction read too (they wait again).
- A woken thread leaves all its queues at the wake; a re-wait pushes
  new nodes. Removal is O(queue length), GHC's O(1).
- The thread that blocked, resuming its own frozen thunk after a wake
  and a kill, waits again without running the body if its old trec is
  still valid; GHC's AP runs the body again.
- A synchronous raise updates thunks under evaluation to re-raise
  (as GHC's `raiseExceptionHelper`). An async exception freezes them,
  as GHC's `raiseAsync` (below).
- A running transaction is validated after `yield#` and at a slice's
  end; GHC also within a slice, at each return to its scheduler. So a
  zombie runs up to one slice longer here, and one after a block
  until its next `yield#`, slice end or commit (§11). The restart
  escapes to the frame with a marker; GHC condemns the trec and
  returns a dummy result into the frame. Same result.
- A nested level is not validated when it returns: the top-level
  commit decides, and runs the whole transaction again. GHC re-runs
  only `catchSTM#`'s code after a failed nested commit. With one
  capability only `unsafeIOToSTM` effects can show it (§11).
- `eq?` passes for equal fixnums and chars where GHC sees two boxes:
  fewer re-runs.
- Effects of `unsafeIOToSTM` are not undone (nor are they in GHC).
- `catchRetry#`, `catchSTM#`, `readTVar#` and `writeTVar#` outside a
  transaction are a Chez error, and `retry#` outside raises
  `BlockedIndefinitelyOnSTM`. Types forbid all of them.
- A `retry#` with an IO `catch#` frame on the way (through
  `unsafeIOToSTM`) is a Chez error. GHC asserts there is none; a
  non-debug GHC skips the frame. An IO `catch#` that catches an
  exception from inside a nested `catchRetry#` is fine: that frame's
  landing ran, aborted its level and popped it, as in GHC.
- The mask after a retry is the one at the `catchRetry#` or
  `atomically#` push, as the mask invariant asks. GHC's
  `findRetryFrameHelper` skips the mask frames without applying them,
  so a retry from inside `mask_` (through `unsafeIOToSTM`) leaves
  GHC's thread masked, even after `atomically` returns. Ours is
  unmasked again. Only reachable through `unsafeIOToSTM`.
- A Chez error or a panic inside `atomically#` leaves the trec set:
  the tool rule (`reset-haskell-state!`) clears it. No write reached
  the TVars. Only tools see this. GHC would abort the process.

**In-flight validation** (D288). The timer switches inside a
transaction. sched calls `validate-in-flight!` (its switch-in hook)
right after a switch-in from `yield#` or a slice's end, in sched's
window, before the slice starts: with a trec set, it validates the
whole nest (`valid-nest?`, GHC's
`stmValidateNestOfTransactions`), and an invalid transaction runs
again through sched's `restart-transaction!` (above, "(vhc runtime
sched)", "In-flight validation"). A blocking primop through
`unsafeIOToSTM` gives no validation (GHC's `NotBlocked`); the commit
still catches it.

**Async exceptions abort the transaction** (D290). Every safe point
delivers inside a transaction as outside. sched's `deliver-pending!`
aims at the first frame that is not an STM frame, so no STM landing
sees an async exception; through its abort hook it calls
`abort-transaction!` for the STM frames it passed: past the
atomically frame the trec is dropped (GHC's top-level
`stmAbortTransaction`: nothing merged); else, for a `catch#` inside
the transaction, the passed `catchSTM#` and `catchRetry#` levels are
aborted one per frame, innermost first, their reads merged into the
parent, and the transaction goes on in that handler (GHC's
`CATCH_FRAME` case). A level with no parent there is a Chez error
(STM primops inside a thunk under evaluation, unsupported). The
thunks forced inside the transaction are frozen (run 1), and a thunk
whose code called `atomically#` with the ones under it (run 2) gets
a resume that calls the atomically escape with the re-run marker: a
later forcer runs the transaction again, in its own thread (GHC's
`stg_atomically` closure, #5866). A forcer already in a transaction
gets `NestedAtomically`. Blocked inside a transaction (an `MVar`
through `unsafeIOToSTM`) the thread is interruptible as outside. `-K`
and the allocation limit inside a transaction at mask 0 are raised
there and abort it; under `mask_` they are queued and come at its
end, inside, which aborts it. See sched's "Async exceptions".

`control0#`'s capture check is "`thread-trec` is `eq?` to the trec
at the `prompt#`" (D300 (3)): a prompt and a capture inside one
transaction work; an `atomically#` or `catchSTM#` between fails.

Tests: `tests/unit/rt-stm.ss` (the exports, TVars, `readTVar#` and
`writeTVar#` outside (Chez errors), the three landings of
`atomically#`, nested `atomically#` caught by `catch#` and by
`catchSTM#`, a retry to `atomically#` that waits, with and without a
frame and under a mask, `orElse` dropping the first branch's writes, a retry
in `alt`, `alt`'s writes committed or dropped (a raise, a retry), a
retry under `mask_` inside `first`, 10000 nested `orElse`, `catchSTM#` dropping `code`'s
writes, its handler's mask, a re-raised shared thunk, a retry from a `catchSTM#` handler after an `orElse`
inside its code, the STM frames' shapes, an IO `catch#` around a
nested `orElse` then a retry, a retry across `catch#` (a Chez error),
10000 nested `orElse` with a raise, a 100000 `orElse` loop through
`alt`, a shared thunk raising inside `orElse`, a raise under `mask_`
inside `orElse`, an exception escaping `atomically#` with its
message, a Chez error (no write, the tool rule), 10000 transactions,
one transaction over 10000 TVars, a commit by another thread during a
`yield#` inside the transaction (a re-run, a blind write, 1000
re-runs in one frame), `readTVarIO#` inside and from another thread,
the #7493 level rules, the read set of an aborted `orElse`,
`catchSTM#` and passed `catchSTM#` level, two condemned merges
(white-box), an invalid raise (a re-run, a shared thunk keeps the
raise code, the mask at the re-run), an invalid retry, and the wait:
producer and consumer, `orElse` woken through one branch's TVar, the
wake order, no wake on an equal write, the re-wait, leaving all
queues at the wake, `killThread#` at mask 0, 2 and 1 and with no
frame, T9379's and T5866's shapes (killed while waiting, and woken
then killed), an empty read set, the hook, 10⁴ waiters, 10⁵ wakes in
constant stack, D103, the deadlock and the stale node).
`tests/unit/rt-stm-async.ss` (D288): a commit during `yield#`
restarts the transaction at once (interrupts on in the re-run), no
restart when another TVar changed, a nested level validated, no
validation after a block (the commit re-runs), Note [STM
Validation]'s zombie loop ended through `yield#` and through the
timer alone at `-C0`, the restart writes the push's mask and passes a
`catch#` frame, a thunk forced inside a restarted transaction is
frozen and resumed (in main, and in another thread), a `catch#` or
`mask_` inside a forced thunk kept by the restart and spliced back
(D303): a raise after the resume, `unmask` under `mask1`, nested
thunks in both orders, two restarts (the run rule), the resume in
another thread, a `prompt#` with a `catch#` inside the thunk, the
removed §11 zombie (a loop inside a `catch#` inside a thunk); the
kernel's Chez errors, conc045's shape at `-C0` (2000, 2001, with
restarts).
`tests/unit/rt-stm-kill.ss` (D290): GHC #5866's shape (a thunk whose
code runs a transaction, killed inside under a `catch#` in A, then
forced by main after A moved on: the transaction runs again in main,
interrupts on after; forced inside main's own transaction:
`NestedAtomically`, and the thunk raises it again; a pure thunk
under evaluation inside at the kill resumed with one code run, then
the re-run finds it evaluated); a kill at mask 0 during `yield#` and
during a timer-only spin at `-C0` (aborted, nothing committed,
caught outside, no trec or frame left); a self-kill past `catchSTM#`
(its handler never runs) and past `catchRetry#` (its `alt` never
runs); an entry pending when `catchSTM#` catches a raise (delivered
at its landing, aborted, the handler never runs); a `catch#` inside
the transaction (the exception lands in its handler, masked, inside
the transaction; the passed `catchSTM#` level's read reaches the top
level, so a commit to that TVar elsewhere makes the transaction run
again); a self-kill under mask 1 and 2 (delivered, aborted); a
thread blocked on an `MVar` inside, killed at mask 0 and 2 (off the
queue, aborted) and at mask 1 (the thrower waits until the mask's
end, inside, then aborted); `block!`'s entry with an entry pending
(delivered, aborted); the window from the transaction's end to the
commit (a fire after k checks, k = 1..100: aborted or committed then
delivered, never lost; both seen); a target with only STM frames and
nothing under evaluation (dead at once, trec and frames cleared); a
target with only STM frames under a thunk (a raised entry, a second
kill gives 0, then death and a frozen thunk that main runs again).
`tests/run/ghc` batch 3 (D291: conc041 to conc045, T9379, T8035,
UnliftedTVar1, UnliftedTVar2) and `tests/run/main/Stm.hs` run whole
programs through `make trunk-check`.
`tests/run/core/stm/` runs compiled Core (checked against GHC 9.14.1
at `-O0`). The contract test checks the eight primops' arity and
result count; it runs `catchRetry#`, `catchSTM#`, `retry#`,
`readTVar#` and `writeTVar#` inside `atomically#`.

## (vhc runtime weak)

`vhc/runtime/weak.sls` holds the `Weak#` primops, `touch#` and
`keepAlive#`: 7 primops, the poll's three steps for gc, the
re-decision's two helpers, and `detach-live-c-work!` for the exit. It imports thunk, apply and ffi
(`call-c-finalizer`). The source is the same in both variants. Only
documented Chez is used: `ephemeron-cons`, `bwp-object?`,
`make-guardian`, `make-ephemeron-eq-hashtable`, `keep-live`.
`sameWeak#` is not in the table (`base` defines it): `eq?` on the
record does it.

| Record | Fields |
|---|---|
| `weak` (uid `vhc:weak`, predicate `haskell-weak?`) | `entry`: ephemeron `(key . value)`, `#f` once dead (`finalizeWeak#` or the poll); `finalizers`: `#f`, or ephemeron `(key . cell)` |
| `weak-cell` (`vhc:weak-cell`) | `weak`: its weak, `#f` once the cell is dead; `finalizer`: the Haskell IO action (not forced) or `#f`; `c-finalizers`: newest first; `keep`: the value while there are C finalizers, else `#f`; `dead?` |
| `c-finalizer` (`vhc:c-finalizer`) | `fptr ptr flag eptr` (GHC's `StgCFinalizerList`) |

The runtime holds every live weak in `key-table`, an ephemeron eq
hashtable from each key to its weaks. The cell is the key's
representative in one guardian, `the-guardian` (unordered, as GHC:
D108). As GHC's MarkWeak, the key keeps the value and the finalizer
alive, even when the program dropped the weak, and neither keeps the
key alive:

- the table holds the weaks only through the key, so a dropped weak's
  value and finalizer are traced in the main sweep while the key
  lives. A key reachable only from them is not found dead;
- the value is only in the ephemeron, whose cdr Chez keeps only while
  the key is kept from somewhere else;
- Chez traces the representative of a live object only after it has
  sorted the guardian's entries into live and dead (`gc.c`,
  `pend_hold_ls`). So a finalizer that refers to the key doesn't hide
  the key's death;
- the weak doesn't hold the cell strongly: the program may hold the
  weak, and a finalizer that refers to the key would then keep it;
- the cell holds its weak until the cell is killed, so the poll can
  kill the weak. A dead cell stays in the guardian until its key dies
  (Chez can't unregister one object), so killing it drops the weak;
- the value goes into the cell only while there are C finalizers
  (GHC #10904). Otherwise a handed-back cell would bring the key back
  through a value that refers to it, as `mkWeakIORef`'s does.

See Note [Weak liveness].

| Primop | Procedure | Returns |
|---|---|---|
| `mkWeak#` | `(prim:mkWeak^ k v f)` | a weak with a cell holding `f`; the key goes to the guardian and the table |
| `mkWeakNoFinalizer#` | `(prim:mkWeakNoFinalizer^ k v)` | a weak with no cell; the key goes to the table only |
| `addCFinalizerToWeak#` | `(prim:addCFinalizerToWeak^ fptr ptr flag eptr w)` | 0 if `w` is dead. Else 1: conses the C finalizer, keeps the value in the cell, and makes and registers a cell if there was none (`ForeignPtr`'s `mkWeakNoFinalizer#` then `addCFinalizerToWeak#`) |
| `deRefWeak#` | `(prim:deRefWeak^ w)` | `(values 1 v)`, or `(values 0 0)` when dead |
| `finalizeWeak#` | `(prim:finalizeWeak^ w)` | `(values 0 0)` when dead. Else kills `w`, runs its C finalizers now (newest first), and gives `(values 1 f)`, or `(values 0 0)` with no Haskell finalizer. The caller runs `f` |
| `touch#` | `(prim:touch^ x)` | `(keep-live x)`, one unspecified value |
| `keepAlive#` | `(prim:keepAlive^ x k)` | runs `(k 0)` (`k` forced first), then `(keep-live x)`, and gives `k`'s result: one value, as GHC (control's "One value") |

A weak is dead when `finalizeWeak#` ran, its key was collected, or
its cell is dead. Killing a weak takes it out of the table.
`finalizeWeak#` kills the cell first, then runs the C finalizers, as
GHC's `stg_finalizzeWeakzh`.

### The poll

The poll is three steps, for gc's collection step (D292):

- `(drain-dead-cells!)`: the cells the guardian handed back since the
  last call, in its order. One window per guardian read. It kills
  nothing.
- `(kill-dead-cells! cells)`: kills each cell and every weak on its
  key (a weak with no cell too: the cell keeps the key, so their
  ephemerons are still intact), one window per cell, and gives two lists, in the cells' order: the Haskell
  finalizers, and the C work, `(cell . C finalizers)` for each cell
  that has some. A cell that `finalizeWeak#` killed is skipped, so a
  finalizer is handed out once. This is GHC's `scheduleFinalizers`.
- `(detach-live-c-work!)`: for the exit (GHC's `runAllCFinalizers`).
  In one window, detaches every live cell that has C finalizers (from
  the values of `key-table`) and returns its work, `(cell . C
  finalizers)` as `kill-dead-cells!` does. A detached cell never runs
  again; its Haskell finalizer is dropped, not run.
- `(run-c-work! entry call)`: runs one piece of C work, newest first,
  each through `(call fptr ptr flag eptr)`, then clears the cell's
  `keep`. `call` is `call-c-finalizer`, or gc's guarded version.
- `(cells-undecided? cells)`: `#t` if some drained cell, not dead
  yet, still has its key (not `#!bwp`). gc's step then decides again
  when threads came back too (D295).
- `(reregister-cells! cells)`: registers each drained cell again, in
  one window: with its key, or with itself as object when the key is
  dead. A dead cell is skipped. The caller must not use `cells`
  after: a held dead cell's finalizer would keep other keys alive.

The re-decision (D295, Note [Weak liveness]): GHC decides the threads
before the weaks, so a key an unreachable thread reaches is alive.
Here both guardians report after the same collection. When threads
came back and `cells-undecided?`, gc registers every drained cell
again, holds only the threads, and collects fully: a cell reported
again is dead, one not reported is alive and stays registered. It
holds no cell, and registers a `#!bwp`-keyed cell with itself, so it
comes back. The collection is full: a cell the first one promoted is
not seen by a collection of the same generation.

The collection step in (vhc runtime gc) drains the guardian after
each collection. It kills each cell and its weak, keeps the C
finalizers for the next collection, and starts one batch thread.
`(take-dead-weaks!)` does the same steps for the tests, and runs the
C finalizers at once. It returns the Haskell finalizers.

Every weak primop that reads and then writes a weak, a cell or the
key table does it in an interrupt window (GHC's `LOCK_CLOSURE`,
D275): `mkWeak#`, `mkWeakNoFinalizer#`, `addCFinalizerToWeak#` (the
whole body, so a C finalizer added with result 1 always runs),
`deRefWeak#`, `finalizeWeak#` (the check, the unlink, the detach and
its C finalizers, as GHC's `stg_finalizzeWeakzh`: no switch in
between can lose them at exit). The drain takes one window per read,
the kill one per cell. The poll's C finalizers run after the window,
as GHC runs them after `unlockClosure`. The cell's `keep` is
cleared after the last C call, so the value lives through them (GHC
#10904).

Each C finalizer call has its own window: `call-c-finalizer` runs
the C call of each C finalizer with interrupts off (D289, Note [C finalizers run
atomically]). Why:

- a C finalizer may call back into Scheme (a `foreign-callable`).
  Chez's callable wrapper has an event trap check at entry
  (`s/syntax.ss`), so the timer can switch threads there, even when
  the callback body is a leaf;
- all green threads share one C stack, and Chez needs C frames to
  return in LIFO order (`c/schlib.c`, `S_return`). Thread A is
  switched out in its callback, B calls a C finalizer above it and is
  switched out too, A returns first and drops B's frame, and B dies
  with "attempt to return to stale foreign context";
- GHC runs C finalizers inside the RTS with no Haskell scheduling
  (`runCFinalizers`), so GHC never preempts one either.

A callback of (vhc runtime callback) from a C finalizer exits at
once with GHC's error (`call-c-finalizer` counts the call, D307). A
plain Chez callable can still `yield#` or block there: the other
threads then run with interrupts off (the count leaks to them) until
it finishes its C call.
Wherever C finalizers run, the C call must stay atomic: call them
through `call-c-finalizer`. Its `fptr` cache (D293) keeps the C call
alone in the window. Two more points:

- a C finalizer that raises (a bad address, a callback that raises)
  leaves the disable count up. GHC's C finalizers can't raise. gc
  guards each call and restores the count. `finalizeWeak#` and
  `take-dead-weaks!` don't: there a raise leaves the count up, and a
  program exits through the internal-error path. No `guard` or
  `dynamic-wind` in `call-c-finalizer` (the runtime never uses
  `dynamic-wind`, §8.6);

### Differences from GHC

- Keys that never die (D122): a fixnum, char or nullary constructor
  key (`Int`, `Char`, `()` …) is never collected, so its finalizer
  never runs, and its weaks stay in the table for good. A CAF key
  never dies either (CAFs are retained, §8.2). A thunk key may die
  early after write-back.
- `deRefWeak#` and `finalizeWeak#` give the filler 0 where GHC gives
  `w` or `NO_FINALIZER`. Not observable.
- At exit the live weaks' C finalizers run in the table's order, not
  GHC's (newest weak first within a generation) (D293). Haskell
  finalizers don't run, as GHC. GHC also does a final major
  collection first (`exitScheduler`): keys dead since the last one
  have their C finalizers run before the live ones, newest first
  within a key. VHC has no final collection.
- None for the weak `ThreadId` of a resurrected thread: it stays
  alive, as GHC's (D295; GHC evacuates the TSO before it decides the
  weaks again).

### Tests

`tests/unit/rt-weak.ss` (the exports; a live key; a dead key with no
finalizer, with a value that refers to it, and with a finalizer
handed out once; a finalizer that refers to the key, with the weak
held; a dropped weak on a live key; a dropped weak whose finalizer,
or value, is the only path to another weak's key (that key stays
alive, as GHC); `finalizeWeak#` and its repeats,
then the key's death; C finalizers newest first, with both flags, run
once, from `finalizeWeak#` and from the poll; the value kept for C
finalizers; a fixnum key; `touch#`; `keepAlive#`'s result, a thunk
`k`, the liveness of `x` with a negative control, and an exception
through it). All unit files share one process and one guardian: keys
that must die are fresh heap objects made in a helper, two full
collections, `memq` of the test's own finalizers (never counts), and
the only C finalizers recorded are two locked `foreign-callable`s.
The contract test checks the 7 primops' arity and result count; its
`mkWeak#` uses a fixnum key and its `addCFinalizerToWeak#` a dead weak,
so no garbage C finalizer is ever recorded.
`tests/unit/rt-gc.ss` covers the poll through gc's step (see (vhc
runtime gc)); `tests/unit/rt-resurrect.ss` the re-decision.
`tests/run/main/Finalizers.hs` (D298) runs `addFinalizer`, `deRefWeak`
after `performMajorGC` and `newForeignPtr finalizerFree` as a whole
program; conc031 and T7970 (`tests/run/ghc` batch 4) the order.
`tests/unit/rt-tables.ss` ("E. C finalizers in threads") checks
D289 at `-C0`: two threads switched out inside callbacks, and a
sweep that makes the timer expire at a leaf callback's entry. Both
fail without the window.
`tests/run/core/control/` runs `mkWeak#`, `deRefWeak#`,
`finalizeWeak#` and `keepAlive#` (at an unboxed tuple) as compiled
Core.

## (vhc runtime gc)

`vhc/runtime/gc.sls` is the collection step (spec §8.6, D292): what
runs after each collection. A port of GHC 9.14.1's
`scheduleFinalizers` and `runSomeFinalizers` (`rts/Weak.c`), the
order in `scheduleDoGC` (`rts/Schedule.c`), and, for unreachable
threads, `traverseWeakPtrList` (`rts/sm/MarkWeak.c`) and
`resurrectThreads` (`rts/Schedule.c`, D295). It imports thunk, apply,
thread (the thread guardian, the status codes), exception
(`run-finalizer-batch-name`, the three payloads and messages),
control (`catch#`), sched (`spawn-thread!`, `bring-check-forward!`,
`raise-in!`), weak (the poll's steps, the re-decision's two), ffi
(`call-c-finalizer`), stats (`stats-collect!`) and rts
(`error-belch!`). Nothing it imports imports it. The source is the
same in both variants.

| Export | What it does |
|---|---|
| `(gc-collect! g)` | the step, below. `g` a generation, or `#f` for a plain `(collect)` |
| `(gc-request-handler)` | `(gc-collect! #f)`, then sched's `bring-check-forward!` (D294): the `collect-request-handler` that `hs-main` installs |
| `(run-exit-c-finalizers!)` | the C finalizers at exit, below. `hs-main` hands it to rts |
| `rts:performGC`, `rts:performMajorGC`, `rts:performBlockingMajorGC` | the step with generation 0 or the oldest, in a window. See (vhc runtime rts)'s entries table |
| `(pending-c-finalizer-count)`, `(run-finalizers-fallback n arr)` | for the tests: the C work waiting for the next collection, and the batch's fallback loop |
| `(reset-gc-for-tests!)` | for the tests (`tests/run.ss`, after each file): drops the pending C work and takes sched's deadlock hooks off |

The step, in order (Note [The collection step]):

1. Run the C finalizers the last collection found (GHC's
   `doIdleGCWork`, before `GarbageCollect`). Each entry leaves the
   pending list before it runs.
2. Collect: `(collect g)` through `stats-collect!`, or a plain
   `(collect)` for the handler (`-s` already wraps the handler).
3. Drain the thread guardian (`drain-unreachable-threads!`) and drop
   the finished threads (16, 17). Drain the weak guardian
   (`drain-dead-cells!`). If a thread came back and
   `cells-undecided?`, decide again: `reregister-cells!`, a full
   collection with only the threads held, drain both again; the
   cells reported again are dead. Repeat while a round gives new
   threads (below, "Threads").
4. Kill each dead cell and the weaks on its key (`kill-dead-cells!`). Their C work
   goes at the end of the pending list, GHC's `finalizer_list` order.
5. If there are Haskell finalizers, start one thread
   (`spawn-thread!`: mask 0, at the back of the run queue, no
   `quick-switch!`) that runs `runFinalizerBatch n arr`: `n` a
   fixnum, `arr` a vector in the guardian's order. It looks the name
   up when it runs. With no binding (tools, tests) a loop runs the
   finalizers from n-1 down to 0, each under `catch#`, and drops
   their exceptions (base calls `getFinalizerExceptionHandler`; we
   skip it).
6. Throw to each thread of step 3 by its status (below), then
   register it again unless it is done (GHC's `resurrectThreads`,
   after `scheduleFinalizers`).

The handler context (Note [The handler context]):

- the step runs at count 1 or more: Chez runs the handler at 1, and
  the `perform*GC` entries open a window. So no switch can happen in
  it;
- it may run with no current thread: the idle loop's window before
  `poll` (the most common: a request deferred on the way into the
  idle loop, D298), `poll-waiters!`'s `EINTR` window and the deadlock
  step. Nothing in it needs one;
- it always collects and never raises: the handler can't be returned
  to after an escape;
- it never runs Haskell code: the batch runs later, in its thread. A
  C finalizer that calls back into Haskell exits 1 with GHC's error
  (callback's entry check, D307).

C finalizers (Note [C finalizers at the next collection]): each call
goes through `call-c-finalizer`, so the C call is atomic (D289), and
is guarded. A raise (a callback that raises, a bad `fptr`) prints
`PROG: a C finalizer raised an exception: TEXT` and the others still
run. The guard puts the disable count back to the step's `n`,
whatever the raise left: one up (inside the C window) or not (before
it). During step 1 the current thread's handler list is empty, so a
Haskell raise in a callback is a plain Scheme raise that the guard
catches, not an escape to the interrupted thread's `catch#`.

At exit (`run-exit-c-finalizers!`, D293), in a window: the pending C
work first, then `detach-live-c-work!`'s, each piece through the same
guarded call, so each runs once. The Haskell finalizers don't run.
rts calls it after the flush, unless the exit is fast.

After the step, the handler (not the `perform*GC` entries) calls
sched's `bring-check-forward!` (D294): a thread over its allocation
limit gets its check at the next tick, so it goes at most about 8
MiB past. It only moves the timer and never raises.

`deadlock-step!` (D297) is sched's deadlock step: the step with a
full collection, no current thread, then whether to wait for a
signal (`install-signal-handlers?` and `any-user-handlers?`, from
rts). M5's selector sweep (§8.2) goes here too.

### Threads

Note [Unreachable threads]. GHC decides the threads before the
weaks: a dead weak's finalizer keeps no thread alive (conc031), and a
key a resurrected thread reaches keeps its weak (T7970). The two
guardians report both after one collection, so step 3 decides the
cells again when both came back. Each extra round needs a new thread
(an old one the first collection did not look at), so it ends.

Each thread is thrown to by its status at that moment, with sched's
`raise-in!`: off its queue, the mask ignored, as GHC's
`throwToSingleThreaded`. A thread with no `catch#` frame (and not
main) dies there.

| Status | What it gets |
|---|---|
| 1, 14 (MVar) | `blockedIndefinitelyOnMVar` |
| 2 (blackhole) | `nonTermination`, also when the owner is in the same batch: the owner freezes at its own next step, so the waiter is still blocked (conc034's knot) |
| 6 (STM) | `blockedIndefinitelyOnSTM`, an empty read set too |
| 12 (throwTo), 0 | nothing, GHC's `continue`. 0: a thrower woken when its target, earlier in the batch, died; or a main reused by a tool reset |
| 10, 11 (a safe C call) | nothing: it is the current thread, never in a batch. While a callback runs, its incall record holds it strongly (GHC's `suspended_ccalls`) |
| any other | nothing. GHC stops; here it can't happen (sleepers and IO waiters are held, the reset rule kills a tool's leftovers), and the handler must never raise |

`raise-in!` runs at count 1 or more and needs no current thread, so
the handler, the `perform*GC` entries and the deadlock step can all
call the step.

The re-decision's collection is a full one. It is not rare: base's
`Handle` and `ForeignPtr` finalizers reach their keys, so most
resurrections with such dead weaks cost one more full collection.
That stays bounded by the resurrections. On the `perform*GC`
route it goes through `stats-collect!`, so `-s` counts it as one
more collection; on the handler route it is a plain `(collect)`
inside the handler, timed with it: one sample, so `-s` reports one
collection where two ran.

### Differences from GHC

- A raising C finalizer is printed and the others still run. GHC's
  can't raise.
- The fallback loop skips `getFinalizerExceptionHandler` (tools only).
- `-s` times the whole handler, C finalizers and drain included.
- Unreachable threads: the order within a batch is the guardian's
  (GHC: its thread list); the re-decision is a full collection (cost
  only); a thread pinned by a CAF it evaluates is never resurrected
  (D295 (7), spec §11).

### Tests

`tests/unit/rt-gc.ss`: a Haskell finalizer through each `perform*GC`
entry (not run in the step, run after a yield); the handler route
(allocation until the batch is queued); a C finalizer runs at the
next collection, once; at exit: the pending ones first, then the live
weaks', each once, the Haskell finalizer not run; the `fptr` cache (a
hit adds nothing, the flag-1 kind has its own table, one `fptr` with both
flags); `finalizeWeak#` with a timer tick at each offset, then an exit
that never goes back (the C finalizer runs once); in a child: a raising
live C finalizer at exit (the next still runs, the message is printed),
and with `-s` the C finalizers come before the report; a weak with both kinds of finalizer;
two weaks on one key, both dead after the step; `mkWeakIORef`'s
shape (the key dies even before a step); a finalizer that refers to its key (`deRefWeak#`
gives 0 right after the step); raising C finalizers (a callback, a
bad `fptr`) through both routes, with the count back; a Haskell raise
in a callback while main is in `catch#`; the batch thread unmasked
under a masked caller; the fallback's order and `catch#`, and a thunk finalizer; main's
handlers back after a step that ran C work; `spawn-thread!` doesn't
switch; no current thread; `finalizeWeak#` before the step. In a child process: a
`runFinalizerBatch` binding gets a fixnum and a vector; the raise
message; `hs-main` installs the handler, before `-s` wraps it (a
`+RTS -s` run has samples); with `-s`, one sample per collection.

`tests/unit/rt-resurrect.ss` (D295): a thread blocked on a dropped
MVar, and again after it caught the first one (registered again);
two threads on each other's MVars; `readMVar#`; conc031's shape (the
batch before the thread); T7970's shape, with a Haskell and with a C
finalizer (the weak lives while the resurrected thread holds the
key); two dead cells, one's finalizer holding the other's key (both
run); rounds (an old thread found by the re-decision, whose key then
stays alive); a live key whose finalizer alone holds a blocked
thread (no exception, then both when the key dies); conc034's knot;
a `StablePtr`; mask002's shape (status 12 not thrown to); STM with an
empty read set and with one TVar; the weak `ThreadId` stays alive;
finished threads and a thread that dies in the step are not
registered again; a `finalizeWeak#`'d cell in the re-decision; no
current thread; the reset rule; the handler route; in a child
process, main held only by `main-cell`.

`tests/run/ghc` batch 4 (D298: conc018, conc019, conc024, conc031,
conc033, conc034 at `-O0` only, mask002, T4030, T5866, T7636, T7970)
and `tests/run/main/Finalizers.hs` run whole programs through `make
trunk-check`.

## (vhc runtime stable)

`vhc/runtime/stable.sls` holds the `StablePtr#` and `StableName#`
primops (7) and the RTS entry `hs_free_stable_ptr`. It imports
thunk (`thunk?`, `thunk-code`, `thunk-s1`). The source is the same in
both variants. The twelve `StablePtr` element ops (index, read, write on
arrays and on `Addr#`, aligned and `Word8As`) are not here: they are
aliases of the `Addr` ones, in primops-addr and primops-bytearray.

| Type | Value |
|---|---|
| `StablePtr# a` | a fixnum index from 1 into the table. It has the addr rep, so it is an exact integer like an `Addr#`, and `castStablePtrToPtr` is the identity |
| `StableName# a` | a sealed record `stable-name` (uid `vhc:stable-name`) with a `number` |

| Primop or entry | Procedure | Returns |
|---|---|---|
| `makeStablePtr#` | `(prim:makeStablePtr^ x)` | the index of a slot holding `x`. `x` is never forced; unlifted objects work |
| `deRefStablePtr#` | `(prim:deRefStablePtr^ sp)` | the object, unforced |
| `eqStablePtr#` | `(prim:eqStablePtr^ a b)` | 1 or 0 (`=`, not `fx=`: a cast `Ptr` can be a bignum) |
| `makeStableName#` | `(prim:makeStableName^ x)` | the name of `x`: the same record every time |
| `stableNameToInt#` | `(prim:stableNameToInt^ sn)` | its number, from 1 |
| `anyToAddr#` | `(prim:anyToAddr^ x)` | a new index for `x`, unforced: alias of `makeStablePtr#` |
| `addrToAny#` | `(prim:addrToAny^ a)` | the object, one value: alias of `deRefStablePtr#` |
| `hs_free_stable_ptr` | `(rts:hs_free_stable_ptr sp)` | frees the slot; 0 is a no-op; one unspecified value |

### The table

A vector of slots, 64 at first. A slot holds the object, or a
`free-slot` that gives the next free index (0 ends the list). Slot 0
is never used, so a `StablePtr#` is never 0 (NULL, as in GHC's
`rts/StablePtr.c`). The free slots form a LIFO list: free then make
gives the same number back. When the list is empty the vector
doubles and the new slots are chained in ascending order.

The vector is a top-level variable, so an object behind a stable
pointer is a root until freed. A weak pointer on it never dies.

`Ptr (unsafeCoerceAddr sp)` gives the same integer back, so a
pointer written to raw memory (a C slot, `writeStablePtrOffAddr#`)
and read back still derefs. The value is not a valid address, but
neither is GHC's, and base only compares it (`sharedCAF`).

### Misuse

Deref or free of 0 (deref only; free of 0 is a no-op), of an index
out of range, or of a freed slot is a Chez error. `catch#` does not
catch it. GHC leaves it undefined. It is detected only until the slot
is reused: after `free p`, `make q` gives `q = p`, and `deref p`
gives `q`'s object, as in GHC.

### Addr# of any value

`addrToAny#` reads a stable-pointer index. `rts:hs_spt_lookup`
returns such an index, made once per entry at `spt-insert!`, or 0
for a missing key (base checks NULL before `addrToAny#`; see (vhc
runtime spt)). Indices start at 1, so an entry is never NULL.
`anyToAddr#` takes a new slot per call and nothing frees it: a leak
of one slot per call, and the object stays alive. Only ghc-compact
uses it.

### Stable names

A weak eq hashtable maps each object to its record, so one object has
one name. `eqStableName#` is not a primop: ghc-internal defines it as
`unsafePtrEquality#`, our `eq?`, so two names of one object are the
same record. The key is weak and the record holds only a number, so a
name does not keep its object alive. Numbers come from a counter
from 1 and are never reused.

An evaluated thunk (`code` is `#f`) is named as its value, as GHC's
`removeIndirections`. Any other thunk is named as itself. So naming a
thunk before and after it is forced gives two names. GHC does the
same, and `System.Mem.StableName` allows it.

Fixnums (`Int`, `Char`, nullary constructors) are keys that never
die. Equal ones share a name, and each one named stays in the table
for good (spec §11). GHC shares nullary constructors too (static
closures), and small `Int`s and `Char`s after a GC. The difference
is equal `Int`s or `Char`s built separately. A `Double` is a heap
object: a reboxed one may get a new name.

### Differences from GHC

- Misuse is a Chez error (above).
- `anyToAddr#` leaks one slot per call (above), and the same object
  gives a new `Addr#` each call. GHC gives the same address until
  the next GC moves the object.
- Numbers of stable names come from a counter and are never reused.
  GHC reuses table indices. `hashStableName` promises only a hash, so
  no visible effect.
- Equal `Int`s and `Char`s built separately share a name, as above.
- A name keeps its table entry while the object lives. GHC frees the
  entry when the name dies. Only memory.
- Make (with growth), free and the lookup-then-insert of names run
  in interrupt windows, where GHC takes `stable_ptr_mutex` and
  `stable_name_mutex` (D275). The misuse check of
  `hs_free_stable_ptr` is in the window, and its error after it.
  Deref has no window, as GHC's: growth copies into the new vector
  before the `set!`, and an old vector stays valid. M8: the C
  `hs_free_stable_ptr` forwards to `rts:hs_free_stable_ptr`. M12: a
  mutex on the free list and on the names table.

### Tests

`tests/unit/rt-stable.ss`: the exports; make and deref (one value, a
thunk back unforced, an unlifted object, two pointers to one object);
free and reuse (LIFO); the errors (deref after free, double free,
0, past the end, a bignum), each also through `catch#`; growth
(300 pointers, the numbers reused); the table keeps its values alive
(with a negative control); the round trip through `Addr#` and
bytevectors, with `2^64-1`; names of one object, of two, and of
thunks (unevaluated, forced, evaluated, blackholed); a name does not
keep its object alive; fixnum keys. All unit files share one
process and one table: numbers are compared to the test's own
pointers. `anyToAddr#` and `addrToAny#`: round trip (a thunk stays
unforced), a new index each call, `makeStablePtr#`'s index, errors
on a freed index and 0. The contract test checks the 7 primops; its
`deRefStablePtr#` and `stableNameToInt#` use a fresh pointer and
name. The oracle has a `StablePtr` element type.
`tests/run/core/control/` runs `makeStablePtr#` and
`deRefStablePtr#` as compiled Core.

## (vhc runtime spt)

`vhc/runtime/spt.sls` is the static pointer table (spec §7.3,
D244): `spt-insert!`, which codegen emits at module load, and the
RTS entries `base` reads it with (GHC's `rts/StaticPtrTable.c`). It
imports prims (pinned bytevectors) and stable. The source is the
same in both variants.

| Export | What it does |
|---|---|
| `(spt-insert! k1 k2 v)` | puts `v` under the key (k1, k2), two exact integers in [0, 2⁶⁴); else a Chez error. `v` is not forced. One unspecified value |
| `(rts:hs_spt_lookup addr)` | reads k1 at `addr` and k2 at `addr+8` (native-endian u64) and returns the entry's stable-pointer index, or 0 |
| `(rts:hs_spt_keys keys n)` | writes up to n key block addresses at `keys`, `keys + ptr-size`, …, in insertion order, and returns how many: n or the count if smaller, 0 if n < 0 |
| `(rts:hs_spt_key_count)` | the number of keys |
| `(reset-spt-for-tests!)` | empties the table and frees its stable pointers |

### The table

An equal hashtable maps `(k1 . k2)` to an entry: a pinned 16-byte
key block (k1 at 0, k2 at 8) and a stable-pointer index. A list next
to it keeps the insertion order, for `hs_spt_keys`: hashtable order
can change from run to run.

- `v` is the CAF thunk of a `$static:K` top (D238 (7)). `spt-insert!`
  makes its stable pointer once, so a lookup takes no slot and gives
  the same index every time. `addrToAny#` turns it into the thunk
  (see (vhc runtime stable), "Addr# of any value"). Indices start at
  1, so a found entry is never NULL.
- An entry keeps its block alive and a pinned block never moves, so
  the addresses `hs_spt_keys` writes stay valid (`base` reads them
  with `peekArray 2`).
- A key inserted again (a module loaded again) replaces the value:
  a new stable pointer, then the old one freed (in that order: the
  free list is LIFO). The entry keeps its block and its place, and
  the count does not change.

### Differences from GHC

- `hs_spt_lookup` gives a stable-pointer index, not the closure's
  address (D236 (9)). Only `addrToAny#` can read it.
- A key inserted twice: GHC keeps both and finds the newest. There a
  duplicate only comes from loading a module twice without unloading
  it: each module's C destructor calls `hs_spt_remove` when it is
  unloaded.
- `hs_spt_keys` gives insertion order; GHC's order is unspecified.
- The value is a thunk behind a stable pointer, not a static con
  (D238 (8)).
- Insert, reset and lookup touch the table in interrupt windows, as
  GHC's `spt_lock` (D275). The stable pointer is made before the
  window, and the key block too when a first look finds no entry;
  the old pointer is freed after it.
  `hs_spt_keys` reads the entry list once and needs none. M12: a
  mutex.

### Tests

`tests/unit/rt-spt.ss` calls each entry through `foreign-call` with
the store's reps. It checks:

- the exports;
- an insert leaves its thunk unforced;
- a lookup gives the index that derefs to the value, the same index
  twice, one slot per insert and none per lookup;
- 2⁶⁴-1 in either half;
- a missing key gives 0;
- `hs_spt_keys` with n = count, count - 1, count + 3, 0 and -1:
  nothing written past the result, the keys in insertion order, still
  readable after a full collection;
- a key inserted again: a new index, the old one freed, the count and
  the place kept;
- bad keys: -1, 2⁶⁴, 1.5, a symbol;
- the reset.

The test resets the table first and last: all unit files share one
process.

`tests/run/core/static/` runs two static forms as compiled Core and
reads the table through the three ccalls, as `base` does (`withArray`,
`addrToAny#`, `peekArray`). It needs small `GHC.Internal.CString`
and `GHC.Internal.StaticPtr` modules in `tests/run/core/ghc-internal/`
at run time, and `GHC.Internal.StaticPtr.Internal`'s interface (for
`makeStatic`) at compile time only.

## (vhc runtime primops-addr)

`vhc/runtime/primops-addr.sls` holds the `Addr#` primops: 11
arithmetic and comparison ops, and index, read and write of 16
element types, the 42 unaligned ones, copy and set (3), and the
atomic, CAS and fetch ops (16), 120 in all. Names and the contract
are as for primops-int. It imports exception and `foreign-call` from
ffi, and the source is the same in both variants.

| Type | Value |
|---|---|
| `Addr#` | an exact integer in [0, 2^64), like `Word#`. A fixnum in practice (Chez addresses are below 2^47) |

- `nullAddr#` has no procedure: lowering makes it `(lit nulladdr)`,
  which codegen prints as 0.
- Arithmetic as GHC's StgToCmm: `plusAddr#` wraps mod 2^64,
  `minusAddr#` wraps to an `Int#`, the comparisons are unsigned,
  `remAddr#` is the unsigned rem of the two words (by 0 raises
  divZero, as `remWord#`), `addr2Int#`/`int2Addr#` keep all 64 bits.
- `index<T>OffAddr# a i` is `(foreign-ref 'TYPE a (* i SIZE))`: the
  offset is in elements, as in primops.txt. A write is
  `foreign-set!`. A read is the index op (an alias), with `State#`
  erased.

| T | Chez type | Size |
|---|---|---|
| `Char` | `unsigned-8` | 1 |
| `WideChar` | `unsigned-32` | 4 |
| `Int`, `Int64` | `integer-64` | 8 |
| `Word`, `Word64` | `unsigned-64` | 8 |
| `Addr` | `uptr` | 8 |
| `StablePtr` | as `Addr` (aliases) | 8 |
| `Float` | `float` | 4 |
| `Double` | `double` | 8 |
| `IntN` | `integer-N` | N/8 |
| `WordN` | `unsigned-N` | N/8 |

- `indexWord8OffAddrAs<T># a i`, `read…`, `write…` (14 types: not
  `Int8` and `Word8`): the offset is in bytes, with no scaling, no
  alignment rule and native byte order. A negative offset is fine if
  the access stays inside the memory. `foreign-ref` does not check
  alignment, and x86-64 and aarch64 allow unaligned loads. `Char` and
  `StablePtr` are aliases of the `Char` and `Addr` ops.
- Char and WideChar reads zero-extend. A write keeps the low 8 or 32
  bits (GHC's `MO_WordTo8`, `MO_WordTo32`): `writeCharOffAddr#` of
  `'\x141'` writes `0x41`, as compiled GHC does. The other values
  are canonical, so they fit.
- Nothing is checked. A bad address is undefined behaviour, and a
  `foreign-ref` on one can kill the process. Tests never try one.
- `copyAddrToAddr# src dst n` and `copyAddrToAddrNonOverlapping#`
  are libc's `memmove`, so both are right on overlap (GHC: the
  NonOverlapping one is undefined there). `setAddrRange# a n c` is
  `memset` with the low 8 bits of `c`. The libc procedures are
  `foreign-call`s: looked up at the first call. The
  addresses are not checked. A negative `n` raises (GHC would crash):
  Chez would pass -1 to `size_t` as a huge size.
- Atomics: `atomicReadWordAddr# a`, `atomicWriteWordAddr# a v`,
  `atomicExchange{Addr,Word}Addr# a v`,
  `atomicCas{Addr,Word,Word8,Word16,Word32,Word64}Addr# a old new`,
  `fetch{Add,Sub,And,Nand,Or,Xor}WordAddr# a v`. The address itself,
  no index, aligned to the width. Exchange, cas and fetch give the old
  value, zero-extended. A failed cas writes nothing. Add and sub wrap
  mod 2^64, nand stores `~(old & v)` mod 2^64. One capability and no
  preemption (D58), so a plain read and write is atomic, with one
  catch: a timer interrupt. Chez runs events at a call, and at
  optimize level 2 `foreign-ref`, `foreign-set!` and the generic
  arithmetic are calls. Even an inlined body can have its event check
  after the first read. So every read-modify-write op (exchange, cas
  of every width, fetch) runs in a window (see "Interrupt windows"
  in the primops-bytearray section). A bad address is undefined
  behaviour, as for every `Addr#` op. A test writes the cell from a timer interrupt and
  checks that no update is lost. No memory ordering (M12).
- Inlining: all inline but `remAddr#` (it calls `raise-div-zero`),
  the three libc ops (cold calls) and the cas, exchange and fetch ops
  (helpers). The hot set has `indexCharOffAddr# plusAddr# minusAddr#
  eqAddr# neAddr#`. The `Word8As` ops inline too.

## (vhc runtime primops-bytearray)

`vhc/runtime/primops-bytearray.sls` holds the `ByteArray#` and
`MutableByteArray#` primops: new, newPinned, the two contents ops,
freeze, thaw, the three sizeof ops, and index, read and write of the
same 16 element types, the 42 unaligned ones, and 15 for copy,
compare, set, shrink, resize, aligned pinned and the pinned tests,
and 13 atomic, CAS and fetch ops, 127 in all. It imports prims (the
pinned procedures; their interface is the same in both variants) and
`foreign-procedure-for` from ffi.

| Type | Value |
|---|---|
| `ByteArray#`, `MutableByteArray#` | a bytevector. A pinned one is immobile |

- Interrupt windows. Chez collects, and runs timer handlers, only
  from an interrupt check. A window is code between
  `disable-interrupts` and `enable-interrupts` (never
  `with-interrupts-disabled`, a `dynamic-wind`). The rule, for every
  library:
  - a single Chez CAS (`box-cas!`, `vector-cas!`) is one operation
    and needs no window;
  - a read then a write, or taking the address of an unpinned object
    and using it, needs a window;
  - nothing in a window may raise, or interrupts would stay off. So
    every check and every lazy lookup (the first call of a
    `foreign-call` procedure `eval`s) runs before it;
  - the args are assumed canonical, so the arithmetic in the window
    cannot raise.

  The `Addr#` atomics and `header-ref`/`header-set!` in prims follow
  it. It is Note
  [Interrupt windows] in the source.
- `newByteArray#` is `make-bytevector`: the contents are garbage, as
  in GHC. `newPinnedByteArray#` is `make-pinned-bytevector`.
- `unsafeFreezeByteArray#` and `unsafeThawByteArray#` are the
  identity. The three sizeof ops are `bytevector-length`.
- `byteArrayContents#` and `mutableByteArrayContents#` are
  `pinned-bytevector-address`. On a pinned array the address is
  valid while the array lives; on an unpinned one, until the next
  collection (GHC's rule). Chez's liveness is precise, so M3's
  `touch#`/`keepAlive#` must really keep the array alive
  (`keep-live`).
- Element access: `bytevector-u8-ref`/`s8`, the `…-native-ref/set!`
  ops for sizes 2, 4 and 8, `bytevector-ieee-single/double-native-…`
  for Float and Double. The byte index is i times the size, so an
  element access is always aligned. Char and WideChar as for `Addr#`.
- `indexWord8ArrayAs<T># b i`, `read…`, `write…` (14 types, not
  `Int8` and `Word8`): the offset is in bytes, native byte order, no
  alignment rule. The `-native-` ops raise on a misaligned index, so these
  use `bytevector-u64-ref b i (native-endianness)` and the like. Chez
  folds the endianness into a constant and compiles them inline: in a
  plain Chez loop about 1.4 times the aligned load, with no
  allocation. `Char` and `StablePtr` are aliases of the `Char` and
  `Addr` ops.
- The bytevector ops check the index at level 2: out of range raises
  a Chez error, where GHC would corrupt memory. For the `Word8As`
  ops the range is [i, i + size).
- Copies between two arrays (`copyByteArray#`,
  `copyMutableByteArray#`, `copyMutableByteArrayNonOverlapping#`) are
  `bytevector-copy!`, which is right on overlap. With `n = 0` they do
  nothing.
- The copies to and from an `Addr#` (`copyByteArrayToAddr#`,
  `copyMutableByteArrayToAddr#`, `copyAddrToByteArray#`) are libc's
  `memmove` on the array's address, `setByteArray#` is `memset`,
  `compareByteArrays#` is `memcmp`. All overlap-safe. The libc
  procedures come from `foreign-procedure-for`, fetched at the first
  use (that one `eval`s) and kept in the library.
- The address of an unpinned array is good only until the next
  collection. So it is taken and used in a window (see "Interrupt
  windows" below). The range, the `Addr#` and the byte to set are
  checked before it, and the libc procedure is fetched before it.
- Bounds follow GHC's `-fcheck-prim-bounds`: with `n ≠ 0`, `0 ≤ off`,
  `0 ≤ n` and `off + n ≤ size`, else a Chez `assertion-violation`.
  With `n = 0` nothing is checked and nothing happens. The libc-backed
  ops check at every build level; `bytevector-copy!` checks at level 2
  (the runtime's build level).
- `compareByteArrays#` gives -1, 0 or 1. Bytes compare unsigned.
- `shrinkMutableByteArray#` is `bytevector-shrink!`: in place, length 0
  included; the array keeps its address and pinned answer.
- `resizeMutableByteArray# b n`: `n ≤ size` shrinks in place and
  gives `b`. Growing gives a new unpinned `make-bytevector n` with the
  old bytes; the rest is garbage, as in GHC.
- `newAlignedPinnedByteArray# n al`: `make-pinned-bytevector n` for
  `al ≤ 8` (any value: an 8-aligned address meets them all). Above 8
  it is a Chez `assertion-violation`, not a Haskell exception.
- `is{,Mutable}ByteArray{,Weakly}Pinned#`: 1 exactly for arrays from
  `newPinnedByteArray#` and `newAlignedPinnedByteArray#`
  (`pinned-bytevector?`), else 0. Weakly pinned gives the same answer.
- Atomics: `atomicReadIntArray# b i`, `atomicWriteIntArray# b i v`
  (aliases of read and write), `casInt{,8,16,32,64}Array# b i old
  new` and `fetch{Add,Sub,And,Nand,Or,Xor}IntArray# b i v`. The index
  counts elements. They give the old value (the narrow cas ops
  sign-extended). A failed cas writes nothing. Add and sub wrap to 64
  bits, nand stores `~(old & v)`. As for `Addr#`, every
  read-modify-write op (all the cas ops and the fetch ops) runs in a
  window. `check-elem` runs before it, at every build level: out of range is an `assertion-violation`, and
  interrupts stay on. (GHC checks only with `-fcheck-prim-bounds`.)
  No memory ordering (M12).
- Inlining: all inline but the 15 ops above (libc or helpers: cold
  calls) and the cas and fetch ops (helpers). The hot set has
  `indexCharArray# readCharArray# writeCharArray# sizeofByteArray#`
  and `indexWord8ArrayAsWord# writeWord8ArrayAsWord#` (bignum code
  uses them).

### Differences from GHC

- Pinned arrays (`newPinnedByteArray#`, `newAlignedPinnedByteArray#`
  with `al ≤ 8`) are 8-byte aligned. GHC's are 16-byte aligned. Chez's
  immobile data is always 8 mod 16, and `byteArrayContents#` must be
  the data address, so this can't be fixed here.
- `newAlignedPinnedByteArray#` with an alignment above 8 is a Chez
  error. base never asks for more than 8: its own `Storable`
  alignments on x86-64 are 1, 2, 4 and 8, and `alloca`,
  `mallocForeignPtr` and `allocaBytesAligned` pass `alignment a`. Only
  a user `Storable` instance can ask for 16.
- C code that assumes GHC's 16-byte alignment of pinned arrays (e.g.
  aligned SSE loads on a `byteArrayContents#`) may crash.
- `isByteArrayWeaklyPinned#` is 0 for a large unpinned array, where
  GHC says 1. The safe side: callers copy.
- `newAlignedPinnedByteArray#` accepts an alignment of 0 or one that
  is not a power of two. GHC rejects both (an RTS assertion).
- `resizeMutableByteArray#` always moves when growing, even within the
  slack of GHC's last word.
- `compareByteArrays#` gives -1/0/1, where GHC gives memcmp's own
  value (only its sign is documented).
- The NonOverlapping copies are right on overlap (GHC: undefined).
- The range checks of the libc-backed ops run at every build level.
  `copyAddrToAddr#` and `setAddrRange#` with a negative `n` raise,
  where GHC crashes.

### Tests

- `tests/unit/rt-primops-mem.ss`: an `unpackCString#`-style loop on
  literals (bytes ≥ 128, empty, embedded NUL), the trailing NUL, a
  literal that survives a full collection (checked by a weak pair,
  never by reading freed memory), a pinned array that doesn't move,
  `Addr#` wrap, Char and WideChar write masks, the `State#`-erased
  arities and results, ByteArray# bounds, the `Word8As` ops (bounds,
  masks, a negative `Addr#` offset, agreement with the element ops),
  and the 18 ops above: overlaps on one array and one buffer, `n = 0`
  with out-of-range offsets as a no-op, bad ranges that raise and
  write nothing, the interrupt count after every op (and after a
  raise), a stale-address stress (below), shrink (to 0 too,
  after a full collection, keeping a pinned address), resize, aligned
  arrays (1 to 8 aligned, 16 and 64 a Chez error) and the pinned
  tests.
- The stale-address stress, `tests/run/rt/stale-address.ss`, runs in
  its own process (rt-primops-mem.ss starts it). For 1,000 round
  trips through fresh unpinned arrays (copy to an address, back,
  set, compare) the timer fires at every event check, and its handler
  collects generation 0 into itself, so a young array moves at every
  procedure call. An op that took the address before a call (the
  first libc fetch included: hence a fresh process) would copy to or
  from the old place, and the test fails. Chez checks events only at
  calls, and `disable-interrupts` itself has no check, so this is
  exactly the window the ops must keep closed.
- `tests/unit/rt-prims.ss`: `pinned-bytevector?` on immobile and
  movable bytevectors (small, 100 KB, length 0, promoted, `#vu8()`),
  and `bytevector-shrink!` (length, bytes, identity, address, 10,000
  shrinks to 0 under collections).
- The oracle's memory mode. `Oracle.hs` has a 32-byte pattern P
  (00/01/7f/80/ff, sign bits at each width, 1.5 as a double and a
  float, `Int32` minBound, `Int64` maxBound). Its first line is
  `pattern<TAB>HEX64`, which the .ss checks against its own copy.
  New arg tokens: `L` is the literal P (ours via
  `make-string-literal`), `A` the address of a fresh pinned copy of P
  (GHC: `allocaBytes`), `B` a fresh bytevector copy (GHC:
  `newByteArray#`). A line with an `A` or `B` arg ends with
  `x:HEX64`, the buffer after the call: reads show they don't write,
  writes show their bytes. A write's result is `_`, any one value.
  Every index in [0, 32/size), plus the NUL at 32 for 1-byte types on
  `L`. The `Word8As` ops run at byte offsets 1, 3, 5, 7 (odd, some
  across an 8-byte boundary) and the last two valid ones. Write
  values are each type's edges (NaN left out, its bits are not
  promised). `Addr#` tokens are decimal, so the arithmetic is
  checked too.
- The copy, compare and set lines use more tokens. The second line is
  `patternq<TAB>HEX64`: Q is P with every byte complemented, so every
  byte differs. `Aq` and `Bq` are fresh copies of Q. `A+N` (or `Aq+N`)
  is a fresh buffer's address plus N. `=A+N` is the line's latest A
  or Aq address plus N, and `=B` the line's latest B or Bq itself: no
  new buffer, for overlaps. A line ends with one `x:HEX64` per fresh
  buffer, in arg order. Copies run at (src, dst, n) triples, `n = 0`
  ones included, plus overlaps on one buffer for the two ops where
  GHC allows them. `compareByteArrays#` is printed as its sign on
  both sides. set runs `c` in 0, 65, 255, 321, -1.
- Not in the oracle (the `unoracled` list): the allocators (new,
  newPinned, newAlignedPinned, resize), the two contents ops, freeze
  and thaw: their results are fresh objects or addresses. Shrink: it
  changes the size, which `x:` can't show. The four pinned tests:
  their answer depends on how the array was made.

`anyToAddr#`/`addrToAny#` are in (vhc runtime stable).
`touch#` and `keepAlive#` are in (vhc runtime weak).

## (vhc runtime primops-array)

`vhc/runtime/primops-array.sls` holds the 31 `Array#` and
`SmallArray#` primops: 15 for `Array#` and 16 for `SmallArray#` (the
same, plus `getSizeofSmallMutableArray#`). It imports only
`(chezscheme)`. The source is the same in both variants.

| Type | Value |
|---|---|
| `Array#`, `MutableArray#`, `SmallArray#`, `SmallMutableArray#` | a Chez vector |

Each `SmallArray#` op is an alias of the `Array#` one. The elements
are stored as they are: never forced, unlifted ones too.

| Primop | Procedure | Returns |
|---|---|---|
| `newArray#` | `(prim:newArray^ n x)` | a vector of `n` slots holding `x` |
| `readArray#` | `(prim:readArray^ v i)` | the element |
| `writeArray#` | `(prim:writeArray^ v i x)` | one unspecified value; stores `x` |
| `indexArray#` | `(prim:indexArray^ v i)` | the element: one value (the `(# a #)` rule) |
| `sizeofArray#`, `sizeofMutableArray#` | `(prim:sizeofArray^ v)` | `vector-length` |
| `unsafeFreezeArray#`, `unsafeThawArray#` | `(prim:unsafeFreezeArray^ v)` | `v` itself |
| `freezeArray#`, `thawArray#`, `cloneArray#`, `cloneMutableArray#` | `(prim:freezeArray^ v off n)` | a new vector with `n` elements from `off` |
| `copyArray#`, `copyMutableArray#` | `(prim:copyArray^ src so dst do n)` | one unspecified value; right on overlap |
| `casArray#` | `(prim:casArray^ v i old new)` | `(values 0 new)` and stores `new` if the slot holds `old` (`eq?`), else `(values 1 cur)` |
| `getSizeofSmallMutableArray#` | `(prim:getSizeofSmallMutableArray^ v)` | `vector-length` |

- The bounds are checked at level 2: read, write, index, cas, and a
  copy with `n > 0` raise a Chez error. GHC checks nothing, except
  with `-fcheck-prim-bounds`.
- A slice (freeze, thaw, clone) with `n = 0` checks nothing, and a
  copy with `n = 0` does nothing (`vector-copy!` would check the
  offsets). `vector-copy` takes a start and a count, not an end.
- `casArray#` retries when the slot still holds `old` after a
  failure (a spurious failure). `vector-cas!` is one operation, so
  no interrupt window is needed (Note [Atomics] in
  primops-bytearray).
- `shrinkSmallMutableArray#` is not in the runtime: Chez cannot
  shorten a vector, and base never calls it. It comes in M5: it
  needs a header write.

Differences from GHC:

- Chez shares the empty vector `#()`, so two fresh empty arrays are
  `eq?`. GHC's are distinct. Pointer equality sees it:
  `reallyUnsafePtrEquality#`, `sameMutableArray#` and
  `sameSmallMutableArray#`, so `==` on two empty `STArray`s or
  `IOArray`s is `True`. Stable names see it too (one name for both).
  A weak key on one may never fire: `#()` is a static object.
  Nothing can write into one.
- `casArray#` compares with `eq?`: equal fixnums succeed, equal
  bignums that are distinct objects fail.

Tests: `tests/unit/rt-primops-array.ss` (run once for each type: the
ops, bounds, a slice's count, freeze and thaw copy, unsafe ones
share, overlap both ways, cas success, failure, `eq?` and fixnums,
no forcing, a collection). The contract test checks the 31 primops'
arity and result count, with vectors as the array args.

## (vhc runtime primops-misc)

`vhc/runtime/primops-misc.sls` holds 30 primops and 1 RTS entry with
no other home. It imports exception, data, apply (`apply1`) and thunk
(`whnf`). The source is the same in both variants.

| Primop | Procedure body |
|---|---|
| `raiseDivZero#`, `raiseOverflow#`, `raiseUnderflow#` | `(raise-div-zero)`, `(raise-overflow)`, `(raise-underflow)`: no args (`State#` erased), never return |
| `reallyUnsafePtrEquality#` | `(if (eq? a b) 1 0)` |
| `dataToTagSmall#`, `dataToTagLarge#` | aliases of `data->tag` |

- `reallyUnsafePtrEquality#` differs from GHC both ways. Write-back
  can swap one of two references to a thunk for its value: 0 where
  GHC might say 1 (GHC allows that). Two equal fixnum values (`I# 5`,
  `C# 'a'`, a nullary constructor) give 1 where GHC usually says 0:
  harmless, they are equal immutable values.
- With the aliases codegen uses the name rule for dataToTag too.
- Inlining: `reallyUnsafePtrEquality#` inlines (in the hot set). The
  raises, the aliases and the stubs stay calls.
- Not in the oracle. `tests/unit/rt-ffi.ss` and `rt-primops.ss` test them.

`raise#`, `raiseIO#` and `catch#` are in (vhc runtime control).
`tagToEnum#` has no procedure: lowering drops it.

`delay#`, `waitRead#` and `waitWrite#` are in (vhc runtime sched):
see "(vhc runtime sched)", Timers and IO.

### Stubs by policy

These do what GHC's non-profiling, non-threaded RTS does: no cost
centres, no IPE table, no eventlog.

| Primop | Policy |
|---|---|
| `getCCSOf#`, `getCurrentCCS#` | 0 (NULL). `base` reads NULL as an empty stack |
| `clearCCS# io` | runs `io` (after `whnf`) and returns its value |
| `traceEvent#`, `traceMarker#`, `traceBinaryEvent#` | do nothing |
| `whereFrom# x addr` | 0, writes nothing |
| `annotateStack# b io` | runs `io` (after `whnf`) and returns its value. `b` is ignored, never forced |
| `prefetch{ByteArray,MutableByteArray,Addr,Value}{0..3}#` (16) | do nothing |
| `rts:reallyUnsafePtrEqualityUpToTag a b` | `(if (eq? a b) 1 0)`. A primcall from `GHC.Internal.Heap.Closures` |

`clearCCS#` and `annotateStack#` tail-call `io`. One value, as
`catch#` (see control's One value). S04's backend (`one-value-occs` in
(vhc backend primops)) rejects a wider `annotateStack#` result. No
frame is pushed, so backtraces never show the annotation. A raise in `io` goes up to the
enclosing `catch#`.

primops.txt marks some of these `no_effect` (`getCCSOf#`, `clearCCS#`,
`annotateStack#`, `whereFrom#`): a duplicated or dropped call changes
nothing visible, and the results are always used.

## libvhcrts: the C seed (vhc/runtime/c/vhcrts.c)

The RTS functions that package C code calls from C (spec §5.5,
D246). A ccall from Haskell never comes here: it goes to the `rts:`
entries. `make build` doesn't compile it; `tools/native-lib.sh seed
-o OUT/libvhcrts.so` does (see docs/backend.md, "The package's C
library"). Each `libvhc-<unit>.so` needs it (DT_NEEDED and a
RUNPATH): Chez loads libraries with RTLD_LOCAL, so loading the seed
first would not help.

No GHC header: M8 ships the file without `Rts.h`. The prototypes are
GHC 9.14.1's; `native-lib.ss` compiles the file after `Rts.h` to
check.

| Symbol | Why | What |
|---|---|---|
| `errorBelch`, `verrorBelch` | `PrelIOUtils.c` (`errorBelch2`) | `<prog_name>: `, the message, a newline, on C's stderr. No prefix while `prog_name` is NULL. GHC's `rtsErrorMsgFn` |
| `debugBelch`, `vdebugBelch` | `PrelIOUtils.c` (`debugBelch2`) | the message, then `fflush`. No prefix, no newline. GHC's `rtsDebugMsgFn` |
| `_assertFail` | `inputReady.c` (`CHECK`) | `<prog>: internal error: ASSERTION FAILED: file F, line N`, an empty line, `abort()`. GHC's two version lines are dropped |
| `getProcessElapsedTime` | `inputReady.c` (`fdReady`'s timeout) | `CLOCK_MONOTONIC` in ns, GHC's `Time` |
| `hs_init`, `hs_exit` | §5.5, for C code | count only (atomic). Arguments ignored. One `hs_exit` too many: `warning: too many hs_exit()s` |
| `prog_name` | GHC's `Rts.h` name | the program name, or NULL |
| `vhc_rts_set_prog_name` | VHC | copies its argument into `prog_name`; NULL clears. Frees only its own earlier copy (C code may set `prog_name` itself) |

The first four are what a `--no-undefined` link of `ghc-internal`'s
cbits and the store's capi stubs left outside libc and libm.

The Scheme side pushes the name with `sync-prog-name-to-c!` (above,
in Program arguments). The `vhc_rts_` prefix is reserved.

One OS thread in M3: `vhc_rts_set_prog_name` frees the old name with
no lock. M12 needs a lock, or never frees. The `hs_*` counters are
atomic already.

Seed names and `rts:` names never meet: an `rts:` entry named like a
seed symbol would take the Haskell calls and leave C's to the seed.
`native-lib.ss` checks it, in a child process. The real `ghc-internal`
library does define four `rts:` names (`__hscore_get_errno`,
`__hscore_set_errno`, `rintDouble`, `rintFloat`). For Haskell, `rts:`
wins. No unit test may load that library: all unit files share one
process, and `rt-ffi.ss` checks the rule there.

## Not in the runtime

18 primops of the table have no export. Codegen's stub for a primop
with no runtime procedure covers them (D215). `primops-contract.ss`
checks that the table minus the exports is exactly this list.

| Primops | Reason |
|---|---|
| `shrinkSmallMutableArray#` | M5. Chez cannot shorten a vector. Only `resizeSmallMutableArray#` calls it; nothing in `base` uses that |
| `mkApUpd0#` `newBCO#` `unpackClosure#` `closureSize#` `getApStackVal#` | left out on purpose (§11) |
| `compactNew#` `compactResize#` `compactContains#` `compactContainsAny#` `compactGetFirstBlock#` `compactGetNextBlock#` `compactAllocateBlock#` `compactFixupPointers#` `compactAdd#` `compactAddWithSharing#` `compactSize#` | left out on purpose (§11) |
| `tagToEnum#` | lowered: lowering drops it |

## Left for M4

Index only. Each line points to the section that has the detail.

- STM is done (D285-D288, D290): "(vhc runtime stm)". Unreachable
  threads and the idle step are done (D295, D297): "(vhc runtime
  gc)", "(vhc runtime sched)", "Deadlock". A deadlock among threads
  a CAF holds is never found (D298, §11): "What the scheduler holds".
- The guardian poll and the C finalizers at exit are done (D292,
  D293): "(vhc runtime gc)". `tests/run/ghc` batch 4 and the
  Finalizers program run them as whole programs (D298).
- Delimited continuations are in (D300): "(vhc runtime cont)"; batch 5
  of `tests/run/ghc` runs them as whole programs (D304). The
  mask frames and the frozen-run splice are in (D302): "(vhc runtime
  control)", "(vhc runtime thunk)", and the restart keeps the
  frames inside forced thunks (D303).
- `errno` on a context switch: "(vhc runtime ffi): errno".
- Signal delivery is done (D296): "(vhc runtime rts)", "Signals".
- Safe and interruptible calls are done (D306): "(vhc runtime ffi):
  foreign calls" and "(vhc runtime sched)", "Safe calls". Callbacks,
  `"wrapper"` and `"dynamic"` imports, `freeHaskellFunctionPtr` and
  `foreign export` are done (D307-D310): "(vhc runtime callback)",
  "(vhc runtime ffi): foreign calls". Batch 6 of `tests/run/ghc` and
  the Callbacks program run them as whole programs (D311).
- `-K` is done (D282): "(vhc runtime sched)", "The stack limit",
  and "(vhc runtime rtsflags)".
- The interrupt windows of the runtime tables are done (D275). Async
  delivery and `throwTo` are done (D279, D280): "(vhc runtime
  sched)", "Async exceptions", and "(vhc runtime async)". Resuming a
  frozen thunk is done (D281): "(vhc runtime thunk)".
- `re-raise-update!` in `vhc-run`: "(vhc runtime control)",
  "Printing an uncaught exception".
- `$continuation-link`: "(vhc runtime prims)".
- Others: grep M4 in this file.

## Variants

One file, two bodies in a `meta-cond` on `rts-variant` from
`(vhc runtime config)`:

- internal (default): Chez internals, written `($primitive 3 $name)`
  so the checker's r6rs reader can read the file. Never `#%$name`, no
  bytevector literals, no datum labels. They inline at the call site.
- portable: documented Chez only (`procedure-arity-mask`,
  `record-accessor`/`record-mutator`, `with-interrupts-disabled`,
  and for the empty continuation a `call/cc` base taken once: see
  "(vhc runtime prims)").

Only the chosen arm is expanded, so a portable build never sees a `$`
name.

`(vhc runtime config)` is generated: `make build` runs
`tools/rts-config.sh` to write `build/gen/vhc/runtime/config.sls`. It
rewrites the file only when the variant changes. Then Chez recompiles
`prims` and everything that imports it.

To build and test the portable variant:

    make build test VHC_PORTABLE_RTS=1

`VHC_PORTABLE_RTS` is empty or 0 (internal) or 1 (portable). Anything
else is an error. A plain `make` afterwards goes back to internal.

## Tests: rt-*.ss run twice

`make test` runs `tests/unit/rt-*.ss` twice:

1. with the rest of the tests, against the variant of the build;
2. when that is internal, against portable. This pass has its own
   trees: `build/portable/gen` (the portable config and platform) and
   `build/portable/obj` (objects, via `VHC_OBJ_DIR` in
   `tools/build.ss`). It never writes into `build/obj`. Its library
   path has no `build/gen`, so an rt- test can't use the generated
   libraries (`(ychr ground-types …)`, …). That way the pass can't
   recompile one of them against `build/portable/obj`.

Both passes always run, and `make test` fails if either fails.
`VHC_RTS_VARIANT` tells a test which variant it runs against. With
`TESTS=…`, the second pass runs the `rt-` files among them only. Name a
test `rt-…` only if it should run under both variants.

An rt- test may import `(tests harness)`, `(tests unit-util)` and
`(tests rt-util)`: the portable pass builds those three. `(tests
rt-util)` holds the helpers the runtime tests share: `raised`,
`catch`, `vals`, `gc!`, `sort-symbols`, and the handler stack's
`check-clean!` (no frame, the head back, unmasked, no transaction),
`reset!` (the tool rule, then the head back), `through-catch?`, and
`interrupts-on?`.

`tests/unit/rt-names.ss` checks that no `(vhc runtime …)` export has a
`%`, or a `:` followed later by a `.` (Note [Mangled names] in
`(vhc backend names)`).

`make clean` and a toolchain change remove `build/portable`.
