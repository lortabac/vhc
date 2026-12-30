# Run fixtures (hand-written Core)

Programs for tests/unit/run-core.ss (S05.T03). Each DIR has lib.vcore
and main.vcore (the root, main:Main), `order` (one `vhc-backend
compile` run per line, files in that order) and `expected` (vhc-run's
stdout; the NAMEs are the text before " = ", and must be all of
Main's top-level binders; status 1 if a line has an exception or a
panic, else 0). The test compiles each at --level 3 and 2,
against ghc-internal/, and runs it with --obj DIR --obj
ghc-internal. fail/DIR runs with no NAME: `expected` is stderr,
status 2. main/DIR runs with `vhc-run --main` (below).

ghc-internal/ holds small GHC.Internal.Types and Tuple (so List,
Char, Bool, Int and tuples work end to end), CString (a real
unpackCString#), StaticPtr and StaticPtr.Internal (for static
forms), and for main/: Exception.Type, Control.Exception.Base,
IO.Exception (the names the runtime looks up, with a closed
SomeException = ErrorMsg Addr# | ExitOk | ExitFail Int#),
TopHandler (runMainIO, topHandler, a block-buffered stdout through
putBuf and flushStdHandles, and runIO and runNonIO, the roots a
callback runs under: main/ffi-* use them), Conc.Signal (a stub IO
(): runHandlersPtr is a runtime root, so it must be there) and
Weak.Finalize
(runFinalizerBatch, GHC's loop: n-1 down to 0, each finalizer of the
Array# under catch#). Every runtime root needs a binder
here, or the main/ cases fail to plan. It is compiled once, at level 3 only.
StaticPtr.Internal (makeStatic) is needed only for its interface at
compile time: the float replaces every call.

main/DIR is one Main with :Main.main = runMainIO @() main (not in
killed), and its expected `stdout`, `stderr` and `status`; `args`
holds shell words passed after `--`, and a `native` file means the
case needs the C library (built by the test when cc is on PATH,
skipped otherwise). A case with an `order` file has more modules,
compiled as the programs above; else only main.vcore. When the
compile writes C stubs (`OUT/main/*.capi.c`, for foreign exports),
the test builds them with `native-lib.sh lib --seed` into
`WORK/cstub-CASE-LEVEL/libvhc-main.so` (not in OUT/main: the vfasl
check looks at every .so there) and passes it as the first
`--native`, to vhc-run and to vhc-link. Such a case needs cc, so it
has a `native` file too. The ffi-*
cases (foreign import wrappers) also have Main's own decls, IO as an
abstract extdecl (the fwrapper TYPEs name it) and fwrapper entries
(ffi-main-module in (tests core-src)). Each runs at
level 3 and 2. A case with both stdout and stderr also runs with
2>&1, to check the order: stdout first, or stderr first when the case
has a `stderr-first` file (killed: GHC prints the message, then the
exit flushes).

Each main/ case is also linked with vhc-link into an executable named
`main` and run from the repo root (D248). The expected files are
vhc-run's, with two changes: a stderr line `vhc-run: …` is `main: …`
(the exe's name), and for args and rts-args each argv[0] line of
stdout is the path the exe was run as.

The test also runs args, exit-success, exit-failure, uncaught (with
cc), killed and panic with `+RTS` options in the ARGs (D254): `-s`,
`-s<file>`, `--info`, `-?`, an unknown option and a stats file that
can't be opened. Then the linked args
exe with `-s<file>` and `--info`.

| Case | What ends main | Status |
|---|---|---|
| normal | returns; only the exit flush writes stdout | 0 |
| exit-failure | ExitFail 3 | 3 |
| exit-success | ExitOk through a catch# that writes and rethrows | 0 |
| loop | <<loop>> caught (nonTermination, a root), then ExitFail 4 | 4 |
| panic | stg_paniczh: stdout flushed, internal error | 2 |
| chez-error | a ccall of a missing symbol: internal error | 2 |
| killed | an exception escapes main (no runMainIO); stderr-first | 250 |
| args | returns; prints argv from getProgArgv | 0 |
| rts-args | returns; prints getProgArgv (no +RTS blocks), `--`, getFullProgArgv (all of them) | 0 |
| uncaught | ErrorMsg: C errorBelch2 with the prog name (native) | 1 |
| static-root | returns; prints the static pointer table's size, 1: Lib, which nothing names, loads for its static form | 0 |
| fork-exit | forks a child that writes and spins on `yield#`, yields, writes, returns: both lines flushed, the child not waited for | 0 |
| fork-noyield | forks a child that writes, writes and returns with no yield: the child runs in the exit's turn, before the flush (GHC's `hs_exit`) | 0 |
| fork-raise | forks a child that writes and raises with no `catch#`: the child dies silently, main writes and returns | 0 |
| delay | forks three children that `delay#` 10, 20, 30 ms then write; main sleeps 100 ms in C (usleep), so one round wakes all three to the front: "30 20 10", then `delay#` 0 and "done" | 0 |
| hog-waiters | every wait under a hog that never allocates: a sleeper fills an MVar#, a reader blocks in `waitRead#` on a pipe another thread writes after a `delay#`, two threads force one CAF (written once), a late sleeper sleeps 10 s. main takes the four results in a fixed order, writes them and returns with the hog and the late sleeper alive | 0 |
| weak-exit | a weak on `()` with a Haskell and a C finalizer (`weak_exit_fin` of the native library: `write(1, "C finalizer\n")`); main returns: the flush, then the C finalizer; the Haskell one never runs (native) | 0 |
| weak-exit-fast | the same, but main ends with `shutdownHaskellAndExit 0 1#`: a fast exit, no flush, no C finalizer (native) | 0 |
| weak-exit-killed | the same, but main has no `runMainIO` and ends with an exception: the 250 path. The message first, then the flush, then the C finalizer (native; stderr-first) | 250 |
| weak-finalizer | a weak on a fresh byte array with a Haskell finalizer; `performGC`, `yield#`: the batch thread runs the fixture's `runFinalizerBatch` loop and the finalizer writes before main's last line | 0 |
| deadlock-mvar | `takeMVar#` on a fresh `MVar#`, no `catch#`: the deadlock step throws main `blockedIndefinitelyOnMVar`, the top handler prints it (native; D297) | 1 |
| deadlock-caught | three deadlocks under `catch#`: a take on an empty `MVar#`, a second put on a full one, `atomically# retry#`; each handler writes a line, then "done" | 0 |
| deadlock-finalizer | `+RTS --install-signal-handlers=no -RTS`; main takes an `MVar#` a `StablePtr` keeps alive; the step finds a weak's dead key and its finalizer fills the `MVar#` | 0 |
| deadlock-exit | `+RTS --install-signal-handlers=no -RTS`; main writes "before" into the buffer, then takes an `MVar#` a `StablePtr` keeps alive: nothing to wait for, so the flush, `main: no threads to run: infinite loop or deadlock?`, exit 1 | 1 |
| cont-missing | `control0#` to a tag with no prompt (cont_missing_prompt_err's shape): raises the root `noMatchingContinuationPrompt`, GHC's message through the top handler (native; D301) | 1 |
| ffi-qsort | libc `qsort` (a safe ccall) of a pinned array of 5 Ints, with a wrapper comparator (`P -> P -> IO I32`, Main's own boxes; fed001, ffi013); writes the sorted digits from a byte buffer | 0 |
| ffi-dynamic | `&labs` through an unsafe and a safe dynamic call; a wrapper called back through a safe dynamic call (T1679), freed by `freeHaskellFunctionPtr`; a second wrapper made and called after the free; a `Bool` wrapper called with 2: it gets `True`, C gets 1; a pure wrapper (`Int -> Int`, runNonIO); a `Char -> I32 -> IO I32` wrapper (word32 and int32) | 0 |
| ffi-conc040 | GHC's conc040: main calls a wrapper of `raise` through a safe dynamic call; the callback forks a thread that kills it with `ErrorMsg "timeout"` after `delay#`, then blocks in `killThread#` on main (in its safe call). `runIO`'s `catch#` gives the kill to the top handler (native) | 1 |
| ffi-export-conc021 | GHC's conc021: `foo :: Int -> IO Int` is `\n -> raise# (ErrorMsg "wurble")`, so the IO action itself raises when forced, as GHC's `error`. It is exported as "foo" through `$fstable = foo` (an alias top: a thunk), and main calls it back by a safe ccall of "foo". `runIO`'s `catch#` gives it to the top handler (native) | 1 |
| ffi-export-conc039 | GHC's conc039: an export `performGC_` puts into a CAF `MVar#` (made with `realWorld#`), yields and calls `performGC`; main forks a safe ccall of it and takes the `MVar#`. Plus two writes, and a 20 ms `delay#` before the callback's write. stdout: `main done`, then `after gc`: main waited for the callback's level. The sleep keeps the callback off the run queue when main returns, so the exit's turn alone would not run it (native) | 0 |
| ffi-unsafe-reenter | writes "before", then calls a wrapper through an unsafe dynamic call: GHC's `schedule: re-entered unsafely.` and its hint, exit 1 with no flush ("before" is lost) | 1 |

Each NAME.vcore is built from src/NAME.ss by `make
gen-vcore-fixtures`; edit the .ss. The sources import (tests
core-src): helpers, and the ghc-internal decls, which importers get as
extdecls. Expected lines are written by hand from D219 and checked
against GHC 9.14.1 on an equivalent program (static's keys are VHC's
FNV ones, D238 (5): a change there means editing its `expected`). A
raising top needs a concrete type: a `forall a. a` top prints <?>
and is not forced.

| Feature | Fixture (NAMEs) |
|---|---|
| Int-like box, arithmetic | arith (five, neg, fact10, quot7) |
| raiseDivZero# | arith divZero, pairBoom; enums andBoom; lists boomTail, boomElem, boomStr |
| seq | arith seqOk, seqBoom |
| lazy args | arith lazyArg; enums andLazy |
| enum and Bool case | enums colors, reds, notTrue, pick |
| unary class | enums stepGreen, twiceRed, twiceTrue, dict |
| lists, lazy infinite lists, list cap | lists nats, firstFive, doubles, total, ones |
| strings | lists hello, escapes, boomStr |
| tuples | lists pairs, strPair; enums reds; calls swapped, qr |
| letrec data | lists cyc, mutual (local), ones (a top-level cyclic CAF) |
| thunk sharing | share shared, unshared, viaCaf, once, total; papShared, papLazy (an imported pap value shares its arg, making it runs nothing) |
| PAP, over-application | calls pap, papUse, over, letPap, letPapTwice (a let of an imported pap) |
| alias tops (S06.T01e) | calls aliasCall (Lib calls add3 through addB = addA = add3), crossAlias (from Main: a caf); share aliasShared (through aliasF to the CAF fcaf, one bump), crossAlias |
| unboxed tuples | calls swapped, qr, qrNeg |
| negative numbers | arith neg; lists negs; calls qrNeg, boxNeg |
| an arg whose head is no var, in an unknown slot (D255): case, cast, let and lam heads, a let arg; lifted, Int# and tuple reps; the lifted arg stays lazy | heads veritasT, veritasF, unl, tup, lazy (the arg divides by zero if forced), cast, letHead, letArg, lamHead, letUnl (an Int# let arg) |
| cross-module call and con | every program (Main uses Lib) |
| exceptions: catch#, raise#, raiseIO# | exceptions plain, caught, rethrown (raiseIO# in a handler), inHandler |
| re-raise of a shared thunk, <<loop>> and divZero caught | exceptions shared, loopCaught, divCaught; afterCatch (the frame is gone: uncaught) |
| an uncaught CAF forced again (vhc-run's re-raise update), a panic | exceptions boomCaf, boomAgain, panicked |
| catch# at Int# (not caught, caught); the error shape (raise# at a rep variable in a rep-polymorphic function) at Int# and at a lifted type | exceptions catchInt, catchIntRaise, errInt, errLifted; err |
| mask primops, getMaskingState# | exceptions maskIn, maskOut, unmaskIn, uninterIn; handlerMask (the handler runs masked), maskAfterCatch |
| MVar# primops, a three-part unboxed tuple result | mvar putTake, readKeeps, tryTakeEmpty, tryTakeFull, tryPutFull, tryPutEmpty, tryRead, isEmpty; newFull in Lib returns an MVar# |
| blocking MVar#: a hand-off to a blocked taker, a blocked putter, a blocked reader woken by a put, tryPutMVar# to a blocked taker (fork#, yield#) | mvar handOff, putWaits, readWaits, tryPutHandOff |
| TVar#, atomically#, catchRetry#, catchSTM#, the log | stm tvar, orElseAlt, orElseRollback, catchSTMRollback, escapeRollback; newT in Lib returns a TVar# |
| a retry that waits until another thread's commit (fork#) wakes it | stm retryWoken |
| NestedAtomically | stm nestedCaught; nested (uncaught) |
| mask with MVar# and STM: a masked take, a raise, put back and re-raised, caught outside; a retry under a mask | control maskTake, maskRetry |
| myThreadId#, threadStatus#, a four-part unboxed tuple result | control thread |
| fork#, forkOn#, yield# (a spin in Lib.wait), threadStatus# of a finished thread, cmp_thread | sched forked, finished, ids, onCap |
| a thunk shared by threads: waiters wake newest first, the owner moves to the front of the run queue (GHC; logs newest first, checked with GHC 9.14.1) | blackhole order, promote |
| mkWeak#, deRefWeak#, finalizeWeak#, keepAlive# (at an unboxed tuple) | control weak, keepAlive; key in Lib is the weak's key |
| makeStablePtr#, deRefStablePtr# | control stable |
| delimited continuations (D301): ContIO's shift (k twice), the nondeterminism handler (two tags, a capture across the other tag's prompt, the prompt put back), two newPromptTag# calls from one token stay two | cont shift, nondet, distinct |
| static forms and the static pointer table: hs_spt_key_count, hs_spt_lookup (by a key read from a StaticPtr and by a literal key, before anything forced the entry), addrToAny#, a missing key, hs_spt_keys; a StaticPtr printed | static count, byLiteral, found, missing, sameIndex, keys; ptr, inc, val |
| unresolved external | fail/unresolved |

The overlay fixture is in `tests/overlay/` (see its README).
