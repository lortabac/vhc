;;; Program entry and exit (spec §9.1, D247): hs-main, our
;;; rts/RtsMain.c. vhc-run --main calls it once the modules are
;;; loaded, and so does the trailer of vhc-link's executable (D248).
;;; It never returns.
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; STYLE rules, and does:
;;; - guard with else, at the edge: around the start, main, a native
;;;   load and the last flush;
;;; - a raised value that may be any value (raise of a non-condition).
(library (vhc runtime entry)
  (export hs-main)
  (import (chezscheme)
          (only (vhc runtime exception) haskell-exception? haskell-panic?
                haskell-panic-message)
          (only (vhc runtime thunk) whnf)
          (only (vhc runtime apply) apply1)
          (only (vhc runtime control) reset-haskell-state!)
          (only (vhc runtime ffi) foreign-procedure-for)
          (only (vhc runtime rts) set-program-arguments! sync-prog-name-to-c!
                rts:getProgArgv install-default-signal-handlers! flush-std-handles!
                rts:shutdownHaskellAndExit error-belch!)
          (only (vhc runtime platform) lc-ctype))

  #| Note [Program start]

  hs-main does what GHC's hs_main and hs_init_ghc do, in this order:

  1. set-program-arguments! with argv, when given. #f keeps
     (command-line), which is right under `scheme --script EXE`. This
     comes first, so nothing has built the argv images yet. No +RTS
     parsing (§8.9).
  2. setlocale(LC_CTYPE, ""), as hs_init_ghc. Else C code (base's
     locale encoding) sees the "C" locale.
  3. The default signal handlers: SIGPIPE. SIGINT is M4.
  4. load-shared-object of each native library, in order. A failure
     is "WHO: LIB: load failed: TEXT", exit 2. The program has not
     started, so there is no flush.
  5. Build the argv images with (rts:getProgArgv 0 0). That pushes
     the prog name to the C seed. Then sync-prog-name-to-c!, for
     images built earlier. So C's errorBelch has GHC's `prog: `
     prefix even when the program never reads argv.
  6. (apply1 (whnf main) 0). main is :Main.main, which is runMainIO
     main as GHC writes it. No catch# frame of our own, as GHC's
     rts_evalLazyIO.

  Any other raise in steps 1 to 5 is "WHO: internal error: TEXT",
  exit 2, so a caller needs no guard of its own.

  GHC's storage, stable tables, top handler and IO manager setup have
  nothing to do here: Chez's GC, rts_setMainThread, M4.
  |#

  #| Note [Program exit]

  How the program ends. "Flush" is flush-std-handles!: base's
  flushStdHandles by name. A Haskell exception from it is dropped.

  - main returns: (rts:shutdownHaskellAndExit 0 0). That flushes, then
    exits 0, in hs_exit's order. No C finalizers at exit (D234 (10)).
  - ExitFailure n, ExitSuccess, any other uncaught Haskell exception:
    base's topHandler handles them, in Haskell, through the rts:
    entries. It flushes, prints, and exits n, 0 or 1. hs-main never
    sees them.
  - A Haskell exception escapes main (no runMainIO). This is GHC's
    Killed status: reset-haskell-state!, then "<prog>: main thread
    exited (uncaught exception)" through error-belch!, then
    shutdownHaskellAndExit 250, which flushes.
  - A &haskell-panic or a Chez error: reset-haskell-state! (the tool
    rule), then a flush. A raise in that flush is dropped. Then "WHO:
    internal error: panic: MSG" or "WHO: internal error: TEXT" (Chez's
    text), exit 2. GHC's barf aborts with no flush (§11).
  - The exit itself raises (a panic or a Chez error in the flush): the
    path above. Its flush may write part of a buffer a second time.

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
    ;; box: a raised #f still shows up.
    (let ([raised (guard (c [else (box c)])
                    (apply1 (whnf (top-level-value main-sym)) 0)
                    #f)])
      (cond
        [(and raised (not (haskell-exception? (unbox raised))))
         (internal-error! (unbox raised) who)]
        [else
         (guard (c [else (internal-error! c who)])
           (cond
             [raised
              (reset-haskell-state!)
              (error-belch! "main thread exited (uncaught exception)")
              (rts:shutdownHaskellAndExit 250 0)]
             [else (rts:shutdownHaskellAndExit 0 0)]))])))

  ;; Note [Program start], steps 1 to 5.
  (define (start! natives argv who)
    (when argv
      (set-program-arguments! argv))
    ((foreign-procedure-for "setlocale" '(int32 unlifted) 'addr)
     lc-ctype (bytevector 0))           ; setlocale(LC_CTYPE, "")
    (install-default-signal-handlers!)
    (for-each (lambda (lib) (load-native! lib who)) natives)
    (rts:getProgArgv 0 0)
    (sync-prog-name-to-c!))

  ;; Loads the C library at path lib, or says why not and exits 2.
  (define (load-native! lib who)
    (guard (c [else
               (say! who (string-append lib ": load failed: " (condition-text c)))
               (exit 2)])
      (load-shared-object lib)))

  ;; The internal-error exit of Note [Program exit]: c is a panic or
  ;; anything that is not a Haskell exception. No Haskell code runs
  ;; after the flush, so one reset is enough.
  (define (internal-error! c who)
    (reset-haskell-state!)
    (guard (e [else (void)])
      (flush-std-handles!))
    (say! who (string-append "internal error: "
                             (if (haskell-panic? c)
                                 (string-append "panic: " (haskell-panic-message c))
                                 (condition-text c))))
    (exit 2))

  ;; Writes "WHO: msg" and a newline to fd 2 with write(2), as UTF-8.
  ;; Best effort: a failed or short write is dropped.
  (define (say! who msg)
    (guard (e [else (void)])
      (let ([bv (string->utf8 (string-append who ": " msg "\n"))]
            [c-write (foreign-procedure-for "write" '(int32 unlifted word64) 'int64)])
        (c-write 2 bv (bytevector-length bv))
        (void))))

  ;; What Chez prints for c.
  (define (condition-text c)
    (call-with-string-output-port (lambda (p) (display-condition c p)))))
