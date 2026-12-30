;;; Program entry and exit (spec §9.1, D247): hs-main, our
;;; rts/RtsMain.c. vhc-run --main calls it once the modules are
;;; loaded, and so does the trailer of vhc-link's executable (D248).
;;; It never returns.
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; STYLE rules, and does:
;;; - guard with else, at the edge: around the start, a native load,
;;;   the base handler's 250 path, the internal-error exit (its reset
;;;   and flush), condition-text, say! and the --info write;
;;; - base-exception-handler set, not parameterized: the main thread
;;;   runs in an empty continuation, where a parameterize is undone;
;;; - a raised value that may be any value (raise of a non-condition).
(library (vhc runtime entry)
  (export hs-main)
  (import (chezscheme)
          (only (vhc runtime exception) haskell-exception? haskell-panic?
                haskell-panic-message)
          (only (vhc runtime thunk) whnf)
          (only (vhc runtime apply) apply1)
          (only (vhc runtime control) reset-haskell-state! handle-uncaught!)
          (only (vhc runtime sched) run-main-thread! set-scheduler-quantum!
                set-stack-limit-words! set-deadlock-hooks!)
          (only (vhc runtime ffi) foreign-procedure-for write-fd!)
          (only (vhc runtime rts) set-program-arguments! split-program-arguments!
                sync-prog-name-to-c! rts:getProgArgv init-signal-handlers!
                set-install-signal-handlers! no-threads-exit!
                flush-std-handles! set-exit-c-finalizers! rts:shutdownHaskellAndExit
                error-belch!
                write-stderr-line! physical-memory-bytes)
          (only (vhc runtime rtsflags) parse-rts-options rts-options-messages
                rts-options-error? rts-options-info? rts-options-stats
                rts-options-quantum rts-options-stack-limit rts-options-fatal?
                rts-options-install-signal-handlers?
                rts-info-text rts-usage-lines stats-header-line
                default-stack-limit-words)
          (only (vhc runtime stats) stats-start! stats-init-done!)
          (only (vhc runtime gc) gc-request-handler run-exit-c-finalizers!
                deadlock-step!)
          (only (vhc runtime callback) wait-for-incalls! set-callback-exits!
                fill-foreign-exports!)
          (only (vhc runtime platform) lc-ctype))

  #| Note [Program start]

  hs-main does what GHC's hs_main and hs_init_ghc do, in this order:

  0. The collect-request-handler becomes gc's collection step
     (gc-request-handler, Note [The collection step] in (vhc runtime
     gc)). Before step 1: -s wraps the handler it finds. Then it
     hands run-exit-c-finalizers! to rts (set-exit-c-finalizers!),
     and sets sched's deadlock hooks: gc's deadlock-step! and rts's
     no-threads-exit! (D297, Note [Deadlock] in (vhc runtime
     sched)). Then callback's exit flag: a callback from an unsafe
     call and a callback thread that dies exit 1, as GHC (Note
     [Incall levels] in (vhc runtime callback)).
  1. The args:
     - set-program-arguments! with argv, when given. #f keeps
       (command-line), which is right under `scheme --script EXE`.
       This comes first, so nothing has built the argv images yet.
     - split-program-arguments! builds the images. The program's has
       no +RTS blocks (Note [RTS args] in (vhc runtime rtsflags)).
     - rts-options! acts on the RTS args. A bad -K exits 1 with no
       usage (GHC's decodeSize). Another error prints the usage and
       exits 1. --info prints and exits 0. -s starts the stats. -C
       sets the scheduler's quantum. -K sets the stack limit, else
       GHC's default: 80% of the physical memory
       (sysconf(_SC_PHYS_PAGES) * sysconf(_SC_PAGESIZE)), capped.
       --install-signal-handlers goes to rts
       (set-install-signal-handlers!).
     This is before anything reads argv and before any Haskell code,
     so nothing is buffered yet.
  2. setlocale(LC_CTYPE, ""), as hs_init_ghc. Else C code (base's
     locale encoding) sees the "C" locale.
  3. The signal setup, init-signal-handlers!. With
     --install-signal-handlers=yes (the default), the default
     handlers: SIGPIPE, and SIGINT to SIG_DFL (D296). With no,
     SIGINT and SIGPIPE to SIG_DFL (D297).
  4. load-shared-object of each native library, in order. A failure
     is "WHO: LIB: load failed: TEXT", exit 2. The program has not
     started, so there is no flush. Then fill-foreign-exports!: the
     modules loaded before the natives, so their foreign exports
     found no slot then (Note [Foreign exports] in (vhc runtime
     callback)). A slot that is still missing stays empty: a call of
     that export is the stub's C10 exit.
  5. Build the argv images with (rts:getProgArgv 0 0). That pushes
     the prog name to the C seed. Then sync-prog-name-to-c!, for
     images built earlier. So C's errorBelch has GHC's `prog: `
     prefix even when the program never reads argv. Then the end of
     INIT for -s (stats-init-done!): its last step.
  6. The base exception handler (Note [Program exit]), then
     run-main-thread! runs (apply1 (whnf main) 0) as the main thread,
     in an empty continuation. main is :Main.main, which is runMainIO
     main as GHC writes it. No catch# frame of our own, as GHC's
     rts_evalLazyIO.

  Any other raise in steps 0 to 5 is "WHO: internal error: TEXT",
  exit 2, so a caller needs no guard of its own. Step 6's own check
  (run-main-thread!'s "not the main thread") is not guarded: it would
  reach the caller. It can't happen with the two callers, which run
  on the main thread.

  GHC's storage, stable tables, top handler and IO manager setup have
  nothing to do here: Chez's GC, rts_setMainThread, M4.
  |#

  #| Note [Program exit]

  How the program ends. "Flush" is flush-std-handles!: base's
  flushStdHandles by name. A Haskell exception from it is dropped.

  main runs as a scheduled thread, in an empty continuation (Note
  [The empty continuation] in (vhc runtime prims)). No guard of
  hs-main is on its stack. So every raise main doesn't catch goes to
  base-exception-handler, which hs-main sets first. It is
  handle-uncaught! ((vhc runtime control)) with uncaught! as
  the fallback.

  - main returns: first, while callback levels are still on, main
    waits for them (wait-for-incalls!, Note [Incall levels] in (vhc
    runtime callback)). Then (rts:shutdownHaskellAndExit 0 0), as
    the main thread, unmasked. That flushes, then exits 0, in
    hs_exit's order.
    Before the flush the other runnable threads get one turn, as
    GHC's hs_exit (exit-turn! in (vhc runtime rts)); then they are
    dropped, not waited for (GHC's exitScheduler). After the flush
    the C finalizers run: the pending ones, then those of every live
    weak, once each (runAllCFinalizers, D293). Haskell finalizers
    don't run. A fast exit skips the flush and the C finalizers
    (GHC's hs_exit_, fast).
  - ExitFailure n, ExitSuccess, any other uncaught Haskell exception:
    base's topHandler handles them, in Haskell, through the rts:
    entries. It flushes (the other threads get their turn first),
    prints, and exits n, 0 or 1. hs-main never sees them.
  - A Haskell exception escapes main (no runMainIO). This is GHC's
    Killed status: reset-haskell-state!, then "<prog>: main thread
    exited (uncaught exception)" through error-belch!, then
    shutdownHaskellAndExit 250, which flushes. The reset empties the
    run queue first, so here the other threads get no turn (GHC
    gives them one: a kept difference).
  - A Haskell exception escapes a forked thread: the thread ends,
    status died, silent (GHC: forkIO's childHandler reported it).
    Its thunks under evaluation get the re-raise update.
  - A &haskell-panic or a Chez error, in any thread or in the
    scheduler: reset-haskell-state! (the tool rule), then a flush. A
    raise in that flush is dropped. Then "WHO: internal error: panic:
    MSG" or "WHO: internal error: TEXT" (Chez's text), exit 2. GHC's
    barf aborts with no flush (§11).
  - The exit itself raises (a panic or a Chez error in the flush): the
    path above. Its flush may write part of a buffer a second time.
  - Nothing can run and there is no signal to wait for (D297, Note
    [Deadlock] in (vhc runtime sched)): rts's no-threads-exit!. A new
    thread flushes, writes "<prog>: no threads to run: infinite loop
    or deadlock?" and calls shutdownHaskellAndExit 1 0. If that flush
    blocks, the message, then the exit with no flush: the C
    finalizers and the -s report still run, then exit 1.

  The handler must never raise. Internal: Chez's default handler
  stack is circular, so a raise in it calls it again. Portable: it
  reaches the handlers of hs-main's caller. So each step that can
  raise is guarded, and a raise there is an internal error.

  With +RTS -s, shutdownHaskellAndExit and shutdownHaskellAndSignal
  write the report after their flush, unless fast is set. So it comes
  out:
  - when main returns, on ExitFailure n, ExitSuccess and an uncaught
    exception;
  - on 250, after its message;
  - on a death by signal, before the kill.
  Not on an internal error, as GHC's barf: a -s<file> then holds only
  its first line. Not on an option error or --info either: they exit
  before main.

  hs-main's own messages go to fd 2 with write(2), as errorBelch. A
  stderr that can't be written doesn't change the exit code.
  |#

  ;; Runs the program: the start sequence, then (top-level-value
  ;; main-sym), then the exit. natives: absolute paths of the C
  ;; libraries. argv: the program's argv (argv[0] first), or #f for
  ;; (command-line). who: the name in front of hs-main's own messages.
  ;; Never returns.
  (define (hs-main natives argv main-sym who)
    (guard (c [else
               (say! who (string-append "internal error: " (condition-text c)))
               (exit 2)])
      (start! natives argv who))
    (base-exception-handler
     (lambda (c) (handle-uncaught! c (lambda (e) (uncaught! e who)))))
    (run-main-thread!
     (lambda ()
       (apply1 (whnf (top-level-value main-sym)) 0)
       (wait-for-incalls!)
       (rts:shutdownHaskellAndExit 0 0))))

  ;; The base handler's fallback (Note [Program exit]): c reached no
  ;; catcher in the main thread, or is not a Haskell exception. Never
  ;; returns, never raises.
  (define (uncaught! c who)
    (if (haskell-exception? c)
        (guard (e [else (internal-error! e who)])
          (reset-haskell-state!)
          (error-belch! "main thread exited (uncaught exception)")
          (rts:shutdownHaskellAndExit 250 0))
        (internal-error! c who)))

  ;; Note [Program start], steps 0 to 5.
  (define (start! natives argv who)
    (collect-request-handler gc-request-handler)
    (set-exit-c-finalizers! run-exit-c-finalizers!)
    (set-deadlock-hooks! deadlock-step! no-threads-exit!)
    (set-callback-exits! #t)
    (when argv
      (set-program-arguments! argv))
    (let-values ([(prog rts) (split-program-arguments!)])
      (rts-options! prog rts))
    ((foreign-procedure-for "setlocale" '(int32 unlifted) 'addr)
     lc-ctype (bytevector 0))           ; setlocale(LC_CTYPE, "")
    (init-signal-handlers!)
    (for-each (lambda (lib) (load-native! lib who)) natives)
    (fill-foreign-exports!)
    (rts:getProgArgv 0 0)
    (sync-prog-name-to-c!)
    (stats-init-done!))

  ;; Handles the RTS args rts, like GHC's procRtsOpts. Prints the
  ;; messages, then: a bad -K exits 1, --info prints and exits 0, an
  ;; error prints the usage and exits 1, -C sets the quantum, -K the
  ;; stack limit, --install-signal-handlers the signal flag, -s
  ;; starts the stats. prog is for the -s file's first line.
  (define (rts-options! prog rts)
    (let ([opts (parse-rts-options rts)])
      (for-each error-belch! (rts-options-messages opts))
      (cond
        [(rts-options-fatal? opts) (exit 1)]
        [(rts-options-info? opts)
         (guard (e [else (void)])
           (write-fd! 1 (string->utf8 rts-info-text)))
         (exit 0)]
        [(rts-options-error? opts) (usage-exit!)]
        [else
         (set-scheduler-quantum! (rts-options-quantum opts))
         (set-install-signal-handlers! (rts-options-install-signal-handlers? opts))
         (set-stack-limit-words!
          (let ([bytes (rts-options-stack-limit opts)])
            (if bytes
                (quotient bytes 8)
                (default-stack-limit-words (physical-memory-bytes)))))
         (let ([stats (rts-options-stats opts)])
           (when stats
             (let ([path (if (bytevector? stats) stats #f)])
               (unless (stats-start! path (stats-header-line prog rts))
                 ;; GHC's text ends in \n: an empty line follows.
                 (error-belch! (string-append "Can't open stats file "
                                              (utf8->string path) "\n"))
                 (usage-exit!)))))])))

  ;; The usage lines through errorBelch, then exit 1.
  (define (usage-exit!)
    (for-each error-belch! rts-usage-lines)
    (exit 1))

  ;; Loads the C library at path lib, or says why not and exits 2.
  (define (load-native! lib who)
    (guard (c [else
               (say! who (string-append lib ": load failed: " (condition-text c)))
               (exit 2)])
      (load-shared-object lib)))

  ;; The internal-error exit of Note [Program exit]: c is a panic or
  ;; anything that is not a Haskell exception. No Haskell code runs
  ;; after the flush, so one reset is enough. Never raises: each step
  ;; is guarded.
  (define (internal-error! c who)
    (guard (e [else (void)])
      (reset-haskell-state!))
    (guard (e [else (void)])
      (flush-std-handles!))
    (say! who (string-append "internal error: "
                             (if (haskell-panic? c)
                                 (string-append "panic: " (haskell-panic-message c))
                                 (condition-text c))))
    (exit 2))

  ;; Writes "WHO: msg" and a newline to fd 2 with write(2), as UTF-8.
  ;; Best effort: a failed write is dropped.
  (define (say! who msg)
    (guard (e [else (void)])
      (write-stderr-line! (string->utf8 who) msg)))

  ;; What Chez prints for c. If that raises, a fixed text.
  (define (condition-text c)
    (guard (e [else "an error that can't be displayed"])
      (call-with-string-output-port (lambda (p) (display-condition c p))))))
