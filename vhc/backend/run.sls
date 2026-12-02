;;; vhc-run's main (spec §9.1, D191 (2), D218, D219): reads a
;;; program's .vcore, loads the objects of its modules in order and
;;; prints the named binders. bin/vhc-run sets the library paths and
;;; calls main.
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
          (only (vhc backend names) top-symbol module-key)
          (only (vhc backend rep) nospec-name?)
          (only (vhc backend imports) name-text)
          (vhc backend load)
          (vhc backend show)
          (only (vhc runtime exception) haskell-exception? haskell-exception-payload
                haskell-panic? haskell-panic-message)
          (only (vhc runtime) reset-haskell-state! re-raise-update!
                display-exception-text)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:)
          (prefix (ychr ground-types iface) iface:))

  (define usage-line
    "usage: vhc-run [--obj DIR]... [--trace] --core FILE.vcore [--] [NAME...]")

  ;; Runs vhc-run. args: the command-line arguments. Returns the exit
  ;; status: 0 ok, 1 some NAME raised while it was printed, 2 anything
  ;; else (bad usage, files, a NAME with no binder, a load problem, an
  ;; unresolved external, an internal error). See Note [Running].
  ;; Options come first; the NAMEs are the rest, or what follows --.
  (define (main args)
    (let loop ([args args] [dirs '()] [trace? #f] [core none])
      (cond
        [(null? args) (start! (reverse dirs) trace? core '())]
        [(string=? (car args) "--obj")
         (if (dir-arg? (cdr args))
             (loop (cddr args) (cons (cadr args) dirs) trace? core)
             (usage! "--obj needs a DIR"))]
        [(string=? (car args) "--trace") (loop (cdr args) dirs #t core)]
        [(string=? (car args) "--core")
         (cond
           [core (usage! "--core given twice")]
           ;; dir-arg? fits a FILE too: not empty, not an option.
           [(dir-arg? (cdr args)) (loop (cddr args) dirs trace? (some (cadr args)))]
           [else (usage! "--core needs a FILE")])]
        [(string=? (car args) "--") (start! (reverse dirs) trace? core (cdr args))]
        [(option-arg? (car args)) (usage! (string-append "unknown option " (car args)))]
        [else (start! (reverse dirs) trace? core args)])))

  ;; Prints the problem and the usage. Returns 2.
  (define (usage! problem)
    (tool-usage! "vhc-run" usage-line problem))

  ;; Checks the dirs (none: ".") and the --core path, then runs.
  (define (start! dirs trace? core names)
    (cond
      [(not core) (usage! "no --core FILE given")]
      [else
       (let ([dirs (if (null? dirs) '(".") dirs)])
         (cond
           [(find (lambda (d) (not (file-directory? d))) dirs)
            => (lambda (d) (say! (string-append d ": no such directory")) 2)]
           [else
            (let ([bad (path-problems (list core))])
              (cond
                [(pair? bad)
                 (for-each say! bad)
                 2]
                [else
                 (tool-edge! "vhc-run"
                             (lambda () (run-file! dirs trace? core names)))]))]))]))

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
        [else (run-vcore! dirs trace? path (input-hash in) v names)])))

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
                [p (plan-load unit mname path hash rhash
                              (lambda (u m) (find-obj dirs u m)))])
           (cond
             [(plan-problem p) => (lambda (msg) (say! msg) 2)]
             [else (load-and-force! v unit mname names (plan-objs p) trace?)]))])))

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
