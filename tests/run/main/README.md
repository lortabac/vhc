# Main programs (Haskell, Prelude, `main :: IO ()`)

Programs for `make trunk-check` and the tests `tests/unit/run-main.ss`
and `tests/unit/run-main-ghc.ss`. The library is `(tests run-main)`.

Each program is `P.hs` with `module Main` (the program name is the
file name). Its other modules, if any, go in the dir `P/`. Files next
to it:
- `P.stdout`: what it prints on stdout. Required.
- `P.stdin`: its stdin, through a pipe. None: `/dev/null`.
- `P.exit`: its exit status, a decimal from 0 to 255. None: 0.
- `P.stderr`: what it prints on stderr. None: stderr must be empty.
- `P.args`: its arguments, one per line, each line ending with a
  newline (an empty line is an empty argument). UTF-8 only. None: no
  arguments.

A run is `cd CWD && [cat P.stdin |] timeout SECS env -i
LC_ALL=C.UTF-8 EXE ARGS... [</dev/null]`, in a fresh working dir. The
executable is named `P` (`getProgName` prints it). Stdout, the exit
status and stderr must match exactly, byte for byte. Each program runs
at `-O0` and at `-O1` (rules on); one set of files serves both levels.
The runs need the C.UTF-8 locale and assume a 64-bit `Int`. A
program with a capi import or a foreign export needs cc: trunk-check
builds its C stubs into a library (D310).

`make test` exports each program at both levels with the installed GHC
and the plugin (no boot store) and checks that one `Main.vcore` comes
out, every `.vcore` reads and is in unit `main`, and the modules are
`Main` and those of `P/`. It also checks three Core shapes: Show's
derived `Eq` calls `patError` (spec §14 item 29), Lists at `-O1`
calls `build` (item 30), and in Heads' `render` and `bump` an app
whose head is a case is an arg of another one (D255). When GHC 9.14.1 is there, it also
builds each program natively at both levels, with `-rtsopts` (as
GHC's testsuite), and runs it as above (`run-main-ghc.ss`, about
20 s).

The outputs were written by hand, then checked against GHC 9.14.1.
They are GHC's, byte for byte.

Rules:
- Deterministic output only: no times, addresses, `StableName`
  hashes or environment from outside (the run has an empty one).
- Vendored concurrency tests go in `tests/run/ghc` (D269). VHC's own
  feature programs here may use concurrency (`forkIO`, `MVar`
  blocking, `throwTo`, STM, signals, finalizers: Stm, UserInterrupt,
  DeadlockSignal and Finalizers, D291, D298) when their output is
  deterministic. Finalizers are fine when their output is: `finalize`
  runs one at once, `performGC` then a yield runs the dead ones. A
  Haskell finalizer never runs at exit (GHC's neither), so a program
  must not need one to.
- Program names are unique across `tests/run/main` and
  `tests/run/ghc`.
- No library call site in a `.stderr`. GHC prints
  `libraries/ghc-internal/src/...` where VHC prints `src/...` (the
  store was exported from `src/`). Call sites in a program are fine:
  both sides compile `tests/run/main/P.hs` by that relative path.
- A `.stderr` with a call site has line and column numbers: edit the
  program, then its `.stderr`.
- Files a program writes go in its working dir, with relative paths.
- Every program is compiled with `-itests/run/main`, so a module in
  `P/` must not be named like a program (`make test` checks it). `P/`
  holds only `.hs` modules.

| Feature | Program |
|---|---|
| `putStrLn` | Hello |
| `getArgs`, `getProgName`, `.args`, a UTF-8 argument | Args |
| `+RTS … -RTS` and `--RTS` in the args: `getArgs` without the block, `getFullArgs` with it (D254) | RtsArgs |
| `+RTS -K1m`: a deep recursion gets `StackOverflow`, caught (D282) | StackOverflow |
| `getLine`, `isEOF`, `getContents` on a pipe, UTF-8 input, no final newline | Interact |
| derived `Show`: enum, sum, record, infix con, negative field | Show |
| derived `Eq` on a sum with fields (`patError`, item 29) | Show |
| `show` of `Int`, `Word`, big `Integer`, `Double` (`0.1`, `Infinity`) | Show |
| `showFFloat`, `showHex`, `Char` and `String` escapes | Show |
| `read`, `reads`: `Int`, lists, tuples, derived `Read`, `Double`, `Integer` | Read |
| `Data.List`, comprehensions, `[a ..]`; `build` at `-O1` (item 30) | Lists |
| `where`-bound `case` funs applied as `f (g x)`: an arg whose head is a case, lifted and `Int#` (D255) | Heads |
| `Data.Char` on non-ASCII text, UTF-8 output | Chars |
| `Data.Bits`, sized `Int` and `Word` types, wrap-around | Bits |
| big `Integer`: `*`, `div`/`mod`/`quot`/`rem` on negatives, `gcd`, `lcm`, `^` | Integer |
| `modifyIORef'`, `atomicModifyIORef'`, `atomicWriteIORef` | IORef |
| `runST`, `STRef` | ST |
| `try`, `catch`, `evaluate`, `error`, `div` by zero, `bracket`, `finally`, `mask_` | Exceptions |
| uncaught `error`: message on stderr, exit 1 | Uncaught |
| uncaught `ioError (userError ...)`: message on stderr, exit 1 | UserError |
| uncaught `exitSuccess`: exit 0, stdout flushed with no final newline | ExitZero |
| `exitWith (ExitFailure 3)`, `exitSuccess` inside `finally`, `ExitCode` caught | Exit |
| `hPutStrLn stderr`, `hSetBuffering`, `hFlush` | Stderr |
| `writeFile`, `appendFile`, `readFile`, `withFile`, `hGetLine`, `hIsEOF` | Files |
| `readFile` of a missing file: `isDoesNotExistError` | Files |
| stdout over many buffers, a line longer than a buffer | Buffers |
| `printf` to stdout and to a `String` | Printf |
| `static`, `deRefStaticPtr`, `staticKey`, `unsafeLookupStaticPtr` | Static |
| `mkWeakIORef`, `deRefWeak`, `finalize`, `StableName` | Weak |
| `addFinalizer`, `performMajorGC`, main waits on an MVar the finalizer fills; `deRefWeak` gives `Nothing` after the GC; `newForeignPtr finalizerFree` (D298) | Finalizers |
| STM: producer/consumer with `retry`, `orElse` rollback, `catchSTM`, `killThread` of a thread blocked in `retry`, `threadStatus` `BlockedOnSTM` (D291) | Stm |
| a SIGINT while main sleeps: `UserInterrupt` caught; the second SIGINT kills, exit 130 (D296) | UserInterrupt |
| main blocked on an MVar a `StablePtr` keeps alive, a SIGALRM handler: the runtime waits for the signal, the handler wakes main (D297) | DeadlockSignal |
| `getCPUTime`, `getMonotonicTime` (prints "ok") | Time |
| `setEnv`, `lookupEnv`, `unsetEnv` | Env |
| `unsafePerformIO` sharing (`NOINLINE`), `unsafeInterleaveIO` | Unsafe |
| two modules (`Modules/Lib.hs`) | Modules |
| `foreign import capi` (libc functions, a `value`, ghc-internal's `fdReady` through `HsBase.h`), `foreign export` called back through a safe import and a `FunPtr` (the program's C stubs, D310) | CStubs |
| callbacks: `wrapper` and `dynamic` imports, a `Bool` result, libc `qsort` with a Haskell comparator, a GC inside a callback, 300 nested levels, `freeHaskellFunPtr`, `&malloc` and `&write` called through dynamic imports (D311) | Callbacks |
