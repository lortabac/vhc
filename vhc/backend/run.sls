;;; vhc-run's main (spec §9.1, D191 (2), D218, D219, D247): reads a
;;; program's .vcore, loads the objects of its modules in order and
;;; prints the named binders, or with --main runs the program (Note
;;; [Program entry]). bin/vhc-run sets the library paths and calls
;;; main.
;;;
;;; The loading is (vhc backend load)'s, the printing (vhc backend
;;; show)'s. This library and show use the runtime only through two
;;; signature tables: the umbrella's (checker/prims/vhc-runtime.scm)
;;; and exception's (checker/prims/vhc-runtime-exception.scm).
;;; load-runtime-exports! (from (vhc backend iface)) loads the runtime
;;; instance the objects link against.
(library (vhc backend run)
  (export main)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (vhc cli)
          (only (vhc core lint) vcore-externals?)
          (only (vhc backend iface) read-core input-hash input-value input-diags
                load-runtime-exports! runtime-fingerprint)
          (only (vhc backend names) top-symbol module-key decode-top)
          (only (vhc backend rep) nospec-name?)
          (only (vhc backend imports) name-text)
          (vhc backend load)
          (vhc backend show)
          (only (vhc backend roots) program-roots)
          (only (vhc runtime exception) haskell-exception? haskell-exception-payload
                haskell-panic? haskell-panic-message)
          (only (vhc runtime) reset-haskell-state! re-raise-update!
                display-exception-text hs-main)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:)
          (prefix (ychr ground-types iface) iface:))

  ;; The usage line of each mode: names, and --main.
  (define usage-line
    "usage: vhc-run [--obj DIR]... [--trace] --core FILE.vcore [--] [NAME...]")
  (define main-usage-line
    (string-append "usage: vhc-run --main [--obj DIR]... [--native LIB]... [--trace]"
                   " --core FILE.vcore [--] [ARG...]"))

  ;; The options of a run. dirs and natives newest first; main?:
  ;; --main was given.
  (define-record-type opts
    (fields dirs natives trace? core main?)
    (sealed #t))

  ;; No dirs, no natives, no trace, no core, NAMEs mode.
  (define no-opts (make-opts '() '() #f none #f))

  ;; o with one field changed.
  (define (opts-add-dir o dir)
    (make-opts (cons dir (opts-dirs o)) (opts-natives o) (opts-trace? o) (opts-core o)
               (opts-main? o)))
  (define (opts-add-native o lib)
    (make-opts (opts-dirs o) (cons lib (opts-natives o)) (opts-trace? o) (opts-core o)
               (opts-main? o)))
  (define (opts-with-trace o)
    (make-opts (opts-dirs o) (opts-natives o) #t (opts-core o) (opts-main? o)))
  (define (opts-with-core o core)
    (make-opts (opts-dirs o) (opts-natives o) (opts-trace? o) (some core) (opts-main? o)))
  (define (opts-with-main o)
    (make-opts (opts-dirs o) (opts-natives o) (opts-trace? o) (opts-core o) #t))

  ;; Runs vhc-run. args: the command-line arguments. Returns the exit
  ;; status: 0 ok, 1 some NAME raised while it was printed, 2 anything
  ;; else (bad usage, files, a NAME with no binder, a load problem, an
  ;; unresolved external, an internal error). See Note [Running]. With
  ;; --main it doesn't return: the program's exit is vhc-run's (Note
  ;; [Program entry]). Options come first, in any order; the NAMEs
  ;; (ARGs with --main) are the rest, or what follows --. All the
  ;; option parsing is here.
  (define (main args)
    (let loop ([args args] [o no-opts])
      (cond
        [(null? args) (start! o '())]
        [(string=? (car args) "--obj")
         (if (dir-arg? (cdr args))
             (loop (cddr args) (opts-add-dir o (cadr args)))
             (usage! o "--obj needs a DIR"))]
        [(string=? (car args) "--native")
         ;; dir-arg? fits a LIB too: not empty, not an option.
         (if (dir-arg? (cdr args))
             (loop (cddr args) (opts-add-native o (cadr args)))
             (usage! o "--native needs a LIB"))]
        [(string=? (car args) "--trace") (loop (cdr args) (opts-with-trace o))]
        [(string=? (car args) "--main") (loop (cdr args) (opts-with-main o))]
        [(string=? (car args) "--core")
         (cond
           [(opts-core o) (usage! o "--core given twice")]
           ;; dir-arg? fits a FILE too: not empty, not an option.
           [(dir-arg? (cdr args)) (loop (cddr args) (opts-with-core o (cadr args)))]
           [else (usage! o "--core needs a FILE")])]
        [(string=? (car args) "--") (start! o (cdr args))]
        [(option-arg? (car args)) (usage! o (string-append "unknown option " (car args)))]
        [else (start! o args)])))

  ;; Prints the problem and the usage of o's mode so far. Returns 2.
  (define (usage! o problem)
    (tool-usage! "vhc-run" (if (opts-main? o) main-usage-line usage-line) problem))

  ;; Checks the options, the dirs (none: "."), the --core path and the
  ;; LIBs, then runs. rest: the NAMEs, or the ARGs with --main.
  (define (start! o rest)
    (let ([core (opts-core o)])
      (cond
        [(and (pair? (opts-natives o)) (not (opts-main? o)))
         (usage! o "--native needs --main")]
        [(not core) (usage! o "no --core FILE given")]
        [else
         (let ([dirs (if (null? (opts-dirs o)) '(".") (reverse (opts-dirs o)))]
               [natives (reverse (opts-natives o))])
           (cond
             [(find (lambda (d) (not (file-directory? d))) dirs)
              => (lambda (d) (say! (string-append d ": no such directory")) 2)]
             [else
              (let ([bad (path-problems (cons core natives))])
                (cond
                  [(pair? bad)
                   (for-each say! bad)
                   2]
                  [else (run-checked! o dirs natives core rest)]))]))])))

  ;; Runs, once start! checked the options and paths.
  (define (run-checked! o dirs natives core rest)
    (tool-edge! "vhc-run"
                (lambda ()
                  (if (opts-main? o)
                      (run-main-file! dirs (map absolute-path natives) (opts-trace? o)
                                      core rest)
                      (run-file! dirs (opts-trace? o) core rest)))))

  ;; path made absolute against the current directory, so dlopen
  ;; never searches for it.
  (define (absolute-path path)
    (if (and (> (string-length path) 0) (char=? (string-ref path 0) #\/))
        path
        (string-append (current-directory) "/" path)))

  #| Note [Running]

  vhc-run reads the --core file once (read-core): its header names
  the root module, its binds the NAMEs, its extids the root's
  externals. A NAME is an occ of the root module. Before anything is
  loaded, each of these is exit 2: a read diag (printed), no
  externals section, "PATH: no binder NAME in U:M", a problem of the
  plan (Note [Load checks] in (vhc backend load)), or "unresolved
  external U:M.occ" for a vanilla or classop extid of the root whose
  module is in the plan but whose .vbi has no such binder (nospec is
  skipped: it has no binder anywhere). This check reads only the
  .vbi files, so it works the same at level 2 and 3, and before a
  static con of the root reads the variable at load.

  After the load and before any forcing, a NAME whose top-level
  variable is not bound (top-level-bound?) is "unresolved external
  U:M.occ", exit 2.

  References between the other modules are not checked before load.
  A static con that reads a missing variable at load gives
  "unresolved external" at level 2 (Note [Load checks]); at level 3
  it is undefined behaviour, as is a stale call that runs later.

  Then each NAME in order is printed as "NAME = TEXT" on stdout. TEXT
  is show's, from the binder's TYPE and the .vcore's decls (Note
  [Show] in (vhc backend show)). Printing forces the value, and only
  what it prints: a function NAME is <function>, not forced. If a
  force raises, the line is the text so far, then "*** exception:
  MSG": "r = [1,2,*** exception: divide by zero" when an element
  raises, "r = [1,2*** exception: divide by zero" when the tail does.
  For a Haskell exception, MSG is displayException's text when base
  is loaded, else the exception's message. A newline in it prints as
  \n, so a NAME stays one line. If displaying raises (a Haskell
  exception, a panic, a Chez error), MSG is the message. For a Chez
  error, Chez's text. A panic gives "*** panic: MSG" instead. The
  next NAME still runs, and the status is 1.

  A raise that reaches vhc-run is a Scheme-level catch, so it follows
  the tool rule (docs/runtime.md): reset-haskell-state! before the
  next NAME. Before that, for a Haskell exception, each thunk left
  under evaluation gets the re-raise update, as a catch# around the
  NAME would do: a later NAME that shares one raises the same
  exception again, not <<loop>>. A Chez error or a panic does not
  update them: a later NAME that shares one gets <<loop>>.

  M4: re-raise-update! raises on a frozen or resumed thunk. Inside
  the catcher that raise is not caught, so vhc-run would stop with an
  internal error.

  With no NAME, vhc-run only loads.
  |#

  ;; Runs the program of the .vcore at path.
  (define (run-file! dirs trace? path names)
    (read-vcore-then path (lambda (v hash) (run-vcore! dirs trace? path hash v names))))

  ;; Reads the .vcore at path, then (k v hash). A read diag, or no
  ;; externals section, is exit 2.
  (define (read-vcore-then path k)
    (let* ([in (read-core path)]
           [v (input-value in)])
      (cond
        [(not v)
         (print-diags! (input-diags in))
         2]
        [(pair? (input-diags in))
         (print-diags! (input-diags in))
         2]
        [(not (vcore-externals? v))
         (say! (string-append path ": no externals section: run the exporter with the"
                              " externals option"))
         2]
        [else (k v (input-hash in))])))

  ;; Runs v, read from path with hash hash.
  (define (run-vcore! dirs trace? path hash v names)
    (let* ([h (cf:vcore-header v)]
           [unit (core:header-unit h)]
           [mname (core:header-module h)]
           [missing (filter (lambda (n) (not (find-binder v unit mname n))) names)])
      (cond
        [(pair? missing)
         (for-each (lambda (n)
                     (say! (string-append path ": no binder " n " in " unit ":" mname)))
                   missing)
         2]
        [else
         (let* ([rhash (runtime-fingerprint (load-runtime-exports!))]
                [p (plan-load unit mname path hash rhash '()
                              (lambda (u m) (find-obj dirs u m)))])
           (cond
             [(plan-problem p) => (lambda (msg) (say! msg) 2)]
             [else (load-and-force! v unit mname names (plan-objs p) trace?)]))])))

  #| Note [Program entry]

  vhc-run --main runs the program of the --core file, as its
  executable would. The checks before load are those of Note
  [Running], plus:

  - the --core file has :Main.main (D195 (5)): else "PATH: no
    :Main.main in U:M (not a main module)", exit 2. That is GHC's
    `runMainIO main`, so -main-is works too. There is no fallback;
  - the closure also has the modules of program-roots ((vhc backend
    roots)): runMainIO and the names the runtime looks up. A missing
    one is "no object for U:M (a runtime root)", a missing binder
    "unresolved external U:M.occ", exit 2.

  After load, :Main.main and each root must be bound (top-level-bound?),
  else "unresolved external". With --trace, "load native LIB" for each
  LIB comes after the module lines. Then vhc-run flushes its own
  stderr and calls hs-main ((vhc runtime entry)): Note [Program
  start] and Note [Program exit] there. The natives load inside it,
  after the modules, as in vhc-link's executable (D242 (4)); module
  load runs no C, so the order is not seen.

  argv is the --core path without .vcore, then the ARGs: `Main.vcore`
  runs as `Main`, the name `ghc Main.hs` gives its executable. The
  ARGs come decoded from (command-line) and go back to bytes as UTF-8,
  so a byte that is not UTF-8 reaches the program as U+FFFD. GHC, and
  vhc-link (argv from /proc), pass the raw bytes. A LIB path is made
  absolute first.
  |#

  ;; Runs the program of the .vcore at path (Note [Program entry]).
  (define (run-main-file! dirs natives trace? path args)
    (read-vcore-then path
                     (lambda (v hash) (run-main! dirs natives trace? path hash v args))))

  ;; Checks v, read from path with hash hash, loads it and runs it.
  (define (run-main! dirs natives trace? path hash v args)
    (let* ([h (cf:vcore-header v)]
           [unit (core:header-unit h)]
           [mname (core:header-module h)])
      (cond
        [(not (find-binder v unit ":Main" "main"))
         (say! (string-append path ": no :Main.main in " unit ":" mname
                              " (not a main module)"))
         2]
        [else
         (let* ([rhash (runtime-fingerprint (load-runtime-exports!))]
                [p (plan-load unit mname path hash rhash program-roots
                              (lambda (u m) (find-obj dirs u m)))])
           (cond
             [(plan-problem p) => (lambda (msg) (say! msg) 2)]
             [else
              (let ([missing (append (missing-extids v (plan-objs p))
                                     (missing-root-names (plan-objs p) program-roots))])
                (cond
                  [(pair? missing)
                   (say-unresolved! missing)
                   2]
                  [(load-objs! (plan-objs p) trace?) => (lambda (msg) (say! msg) 2)]
                  [else
                   (let* ([entry (top-symbol (core:make-e unit ":Main" "main"))]
                          [bad (filter (lambda (sym) (not (top-level-bound? sym)))
                                       (cons entry program-roots))])
                     (cond
                       [(pair? bad)
                        (say-unresolved! (map symbol-text bad))
                        2]
                       [else
                        (when trace?
                          (for-each (lambda (lib)
                                      (trace-line! (string-append "load native " lib)))
                                    natives))
                        (flush-output-port (current-error-port))
                        (hs-main natives (some (cons (program-name path) args)) entry
                                 "vhc-run")]))]))]))])))

  ;; Writes msg and a newline to stderr, with no prefix (--trace).
  (define (trace-line! msg)
    (display (string-append msg "\n") (current-error-port)))

  ;; The "U:M.occ" of a mangled top.
  (define (symbol-text sym)
    (let ([name (decode-top sym)])
      (if name (name-text name) (symbol->string sym))))

  ;; argv[0] for the .vcore at path: path without .vcore.
  (define (program-name path)
    (let ([n (string-length path)])
      (if (and (> n 6) (string=? (substring path (- n 6) n) ".vcore"))
          (substring path 0 (- n 6))
          path)))

  ;; Checks the root's extids, loads objs, checks the NAMEs and forces
  ;; them (Note [Running]).
  (define (load-and-force! v unit mname names objs trace?)
    (let ([missing (missing-extids v objs)])
      (cond
        [(pair? missing)
         (say-unresolved! missing)
         2]
        [(load-objs! objs trace?) => (lambda (msg) (say! msg) 2)]
        [else
         (let ([bad (unbound-names unit mname names)])
           (cond
             [(pair? bad)
              (say-unresolved! bad)
              2]
             [else (print-names! v unit mname names)]))])))

  ;; Says "unresolved external T" for each text T.
  (define (say-unresolved! texts)
    (for-each (lambda (t) (say! (string-append "unresolved external " t))) texts))

  ;; The binder of the top named occ in v, whose module is unit:mname,
  ;; or none.
  (define (find-binder v unit mname occ)
    (let ([own? (lambda (b)
                  (match b
                    [(core:id (core:e u m o) _ _ _)
                     (and (string=? o occ) (string=? m mname) (string=? u unit))]
                    [(core:id (core:l _ _) _ _ _) #f]
                    [(core:tybndr _ _) #f]
                    [(core:cobndr _ _) #f]))])
      (let loop ([binds (cf:vcore-binds v)])
        (cond
          [(null? binds) none]
          [(find own? (bind-binders (car binds))) => (lambda (b) (some b))]
          [else (loop (cdr binds))]))))

  ;; The binders of a top-level bind.
  (define (bind-binders b)
    (match b
      [(core:nonrec bndr _) (list bndr)]
      [(core:rec defs) (map core:def-bndr defs)]))

  ;; The texts "U:M.occ" of the NAMEs of unit:mname whose variable is
  ;; not bound (Note [Running]).
  (define (unbound-names unit mname names)
    (map name-text
         (filter (lambda (name) (not (top-level-bound? (top-symbol name))))
                 (map (lambda (n) (core:make-e unit mname n)) names))))

  ;; The texts "U:M.occ" of the vanilla and classop extids of v whose
  ;; module is one of objs but has no such binder (Note [Running]).
  (define (missing-extids v objs)
    (let ([ifaces (make-hashtable string-hash string=?)])
      (for-each (lambda (o)
                  (let ([x (obj-iface o)])
                    (hashtable-set! ifaces
                                    (module-key (iface:iface-unit x)
                                                (iface:iface-module x))
                                    x)))
                objs)
      (map name-text
           (filter (lambda (name) (missing-binder? ifaces name))
                   (map core:extid-name (filter value-extid? (cf:vcore-extids v)))))))

  ;; Is x a vanilla or classop extid?
  (define (value-extid? x)
    (match (core:extid-kind x)
      [(core:vanilla) #t]
      [(core:classop) #t]
      [(core:worker) #f]
      [(core:primop) #f]))

  ;; Is name, an extid, of a module of ifaces whose .vbi has no binder
  ;; for it? nospec never counts.
  (define (missing-binder? ifaces name)
    (match name
      [(core:e u m occ)
       (let ([x (hashtable-lookup ifaces (module-key u m))])
         (and x
              (not (nospec-name? name))
              (not (exists (lambda (b) (string=? (iface:binder-occ b) occ))
                           (iface:iface-binders x)))))]
      [(core:l _ _) #f]))

  ;; Prints each NAME of unit:mname, a binder of v (Note [Running]).
  ;; Gives 1 if one raised, else 0.
  (define (print-names! v unit mname names)
    (let ([env (make-show-env (append (cf:vcore-decls v)
                                      (map core:extdecl-decl (cf:vcore-extdecls v))))]
          [raised? (box #f)])
      (for-each
       (lambda (n)
         (let-values ([(port text) (open-string-output-port)])
           (guard (c [else
                      (set-box! raised? #t)
                      (settle! c)
                      (put-string port (raise-text! c))])
             (show-value! env default-show-limits (binder-type v unit mname n)
                          (top-level-value (top-symbol (core:make-e unit mname n)))
                          port))
           (print-lines! (list (string-append n " = " (text))))))
       names)
      (if (unbox raised?) 1 0)))

  ;; The TYPE of the binder occ of unit:mname in v, which must be one.
  (define (binder-type v unit mname occ)
    (let ([b (find-binder v unit mname occ)])
      (if b
          (match b
            [(core:id _ ty _ _) ty]
            [(core:tybndr name _) (error 'binder-type "type binder" name)]
            [(core:cobndr name _) (error 'binder-type "coercion binder" name)])
          (error 'binder-type "no binder" occ))))

  ;; The end of a NAME's line when its force raised c, the state
  ;; settled. It may run Haskell code (displayException), and settles
  ;; again if that raises (Note [Running]).
  (define (raise-text! c)
    (cond
      [(haskell-panic? c) (string-append "*** panic: " (haskell-panic-message c))]
      [(haskell-exception? c)
       (string-append "*** exception: "
                      (display-text! (haskell-exception-payload c) (message-text c)))]
      [else (string-append "*** exception: " (condition->string c))]))

  ;; The tool rule after a raise c reached vhc-run. For a Haskell
  ;; exception, the re-raise update first (Note [Running]).
  (define (settle! c)
    (when (haskell-exception? c)
      (re-raise-update! #f (haskell-exception-payload c) (message-text c)))
    (reset-haskell-state!))

  ;; The message of c, else what Chez prints for it.
  (define (message-text c)
    (if (message-condition? c)
        (condition-message c)
        (condition->string c)))

  ;; displayException's text of payload, on one line, when base is
  ;; loaded, else message. Also message when displaying raises: then
  ;; it settles.
  (define (display-text! payload message)
    (let ([text (guard (c [else (settle! c) none])
                  (display-exception-text payload))])
      (one-line (or text message))))

  ;; s with each newline written as the two chars \n.
  (define (one-line s)
    (let-values ([(port text) (open-string-output-port)])
      (string-for-each (lambda (ch)
                         (if (char=? ch #\newline)
                             (put-string port "\\n")
                             (put-char port ch)))
                       s)
      (text)))

  ;; Writes "vhc-run: msg" to stderr.
  (define (say! msg)
    (tool-say! "vhc-run" msg)))
