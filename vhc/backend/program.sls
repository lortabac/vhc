;;; What vhc-run --main and vhc-link load for a main program (spec
;;; §9.1, D247, D248), checked before anything loads: Note [Program
;;; plan]. Also the reading of the .vcore and the extid checks, which
;;; vhc-run's NAMEs mode shares.
(library (vhc backend program)
  (export
    ;; Reading
    read-vcore-then
    ;; Checks
    find-binder missing-extids unresolved-text
    ;; Programs
    plan-program program-objs program-entry program-problems load-program!)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (vhc cli)
          (only (vhc core lint) vcore-externals?)
          (only (vhc backend iface) read-core input-hash input-value input-diags
                load-runtime-exports! runtime-fingerprint)
          (only (vhc backend names) top-symbol module-key decode-top root-main-name
                root-main?)
          (only (vhc backend rep) nospec-name?)
          (only (vhc backend imports) name-text)
          (vhc backend load)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:)
          (prefix (ychr ground-types iface) iface:))

  #| Note [Program plan]

  plan-program checks a main program before anything loads, in this
  order, and stops at the first step with a problem:

  1. the .vcore has :Main.main (D195 (5)): else "PATH: no :Main.main
     in U:M (not a main module)". That is GHC's `runMainIO main`, so
     -main-is works too. There is no fallback. Its unit is always
     main, whatever U is (GHC's rOOT_MAIN): a Cabal exe's U is not
     main;
  2. static-modules over the dirs (Note [Load order] in (vhc backend
     load)): a bad .vbi is its problem;
  3. plan-load with the root, the roots ((vhc backend roots)) and the
     static modules (Note [Load checks] there);
  4. the root's vanilla and classop extids, then the roots, against
     the .vbi binders: "unresolved external U:M.occ" for each one
     missing (nospec is skipped: it has no binder anywhere).

  The tools print each problem with their own prefix, exit 2. Else
  both run load-program!: load the objects in this process, then
  check that :Main.main and each root are bound, else "unresolved
  external U:M.occ". A load problem is load-objs!'s (Note [Load
  checks] in (vhc backend load)), say a .so built against another
  build of the runtime. Then vhc-run calls hs-main; vhc-link copies
  the objects into the executable, before a trailer that does the
  same. For vhc-link the load is only a trial: it finds at link time
  what would make the exe fail at its start.
  |#

  ;; A main program: its objs in load order and its entry, the mangled
  ;; :Main.main. problems: why it can't run, in order. Either problems
  ;; or objs is '().
  (define-record-type program
    (fields objs entry problems)
    (sealed #t))

  ;; Reads the .vcore at path, then (k v hash). A read diag, or no
  ;; externals section, is printed and gives 2. tool: the prefix.
  (define (read-vcore-then tool path k)
    (let* ([in (read-core path)]
           [v (input-value in)])
      (cond
        [(or (not v) (pair? (input-diags in)))
         (print-diags! (input-diags in))
         2]
        [(not (vcore-externals? v))
         (tool-say! tool (string-append path ": no externals section: run the exporter"
                                        " with the externals option"))
         2]
        [else (k v (input-hash in))])))

  ;; The plan of the main program v, read from path with hash hash
  ;; (Note [Program plan]). tool: the tool's name, for a message. dirs:
  ;; the --obj dirs. roots: mangled tops whose modules load too.
  (define (plan-program tool dirs path hash v roots)
    (let* ([h (cf:vcore-header v)]
           [unit (core:header-unit h)]
           [mname (core:header-module h)]
           [entry (top-symbol root-main-name)])
      (cond
        [(not (has-root-main? v))
         (make-program '() entry
                       (list (string-append path ": no :Main.main in " unit ":" mname
                                            " (not a main module)")))]
        [else
         (let-values ([(statics problem) (static-modules dirs)])
           (cond
             [problem (make-program '() entry (list problem))]
             [else
              (let* ([rhash (runtime-fingerprint (load-runtime-exports!))]
                     [p (plan-load tool unit mname path hash rhash roots statics
                                   (lambda (u m) (find-obj dirs u m)))])
                (cond
                  [(plan-problem p) => (lambda (msg) (make-program '() entry (list msg)))]
                  [else
                   (let ([missing (append (missing-extids v (plan-objs p))
                                          (missing-root-names (plan-objs p) roots))])
                     (if (pair? missing)
                         (make-program '() entry (map unresolved-text missing))
                         (make-program (plan-objs p) entry '())))]))]))])))

  ;; Loads the objs of prog, which has no problems, then checks that
  ;; its entry and roots are bound (Note [Program plan]). trace?: as
  ;; load-objs!'s. Gives the problems, '() when there are none.
  (define (load-program! prog roots trace?)
    (cond
      [(load-objs! (program-objs prog) trace?) => (lambda (msg) (list msg))]
      [else
       (map (lambda (sym) (unresolved-text (symbol-text sym)))
            (filter (lambda (sym) (not (top-level-bound? sym)))
                    (cons (program-entry prog) roots)))]))

  ;; The "U:M.occ" of a mangled top.
  (define (symbol-text sym)
    (let ([name (decode-top sym)])
      (if name (name-text name) (symbol->string sym))))

  ;; "unresolved external T", for the text T of a name.
  (define (unresolved-text t)
    (string-append "unresolved external " t))

  ;; The binder of the top unit:mname.occ in v, or none.
  (define (find-binder v unit mname occ)
    (define (own? b)
      (match b
        [(core:id (core:e u m o) _ _ _)
         (and (string=? o occ) (string=? m mname) (string=? u unit))]
        [(core:id (core:l _ _) _ _ _) #f]
        [(core:tybndr _ _) #f]
        [(core:cobndr _ _) #f]))
    (let loop ([binds (cf:vcore-binds v)])
      (cond
        [(null? binds) none]
        [(find own? (bind-binders (car binds))) => (lambda (b) (some b))]
        [else (loop (cdr binds))])))

  ;; Does v bind GHC's root main?
  (define (has-root-main? v)
    (define (root? b)
      (match b
        [(core:id name _ _ _) (root-main? name)]
        [(core:tybndr _ _) #f]
        [(core:cobndr _ _) #f]))
    (exists (lambda (bind) (exists root? (bind-binders bind))) (cf:vcore-binds v)))

  ;; The binders of a top-level bind.
  (define (bind-binders b)
    (match b
      [(core:nonrec bndr _) (list bndr)]
      [(core:rec defs) (map core:def-bndr defs)]))

  ;; The texts "U:M.occ" of the vanilla and classop extids of v whose
  ;; module is one of objs but has no such binder (Note [Running] in
  ;; (vhc backend run)).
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
      [(core:l _ _) #f])))
