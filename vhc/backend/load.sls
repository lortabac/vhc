;;; The loader of vhc-run and vhc-link (spec §9.1, D99, D218, D248):
;;; finds the objects of a program's modules, puts them in load order,
;;; checks them and loads them. See Note [Load order] and Note [Load
;;; checks].
(library (vhc backend load)
  (export
    ;; Objects
    make-obj obj-iface obj-so make-found find-obj static-modules
    ;; Plans
    plan-objs plan-problem closure-order plan-load missing-root-names
    ;; Loading
    load-objs!)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (only (vhc cli) condition->string)
          (only (vhc backend iface) read-iface hash-hex bad-iface-error?)
          (only (vhc backend names) iface-path object-path module-key decode-top)
          (only (vhc backend imports) name-text)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types iface) iface:))

  #| Note [Load order]

  A program is its root module (the header of the .vcore: --core, or
  vhc-link's ROOT.vcore), the
  modules of its root names (vhc-run --main and vhc-link:
  program-roots in (vhc backend roots)), its static modules (the same
  tools: static-modules, below), and every module these refer to,
  transitively: the refs of each .vbi (D99, Note [Static refs] in
  iface.chr). GHC.Internal.Prim is never a ref. closure-order finds
  them, then orders them in two steps:

  1. A depth-first post-order over all refs from the root, then from
     each root name's module in list order, then from each static
     module, in each .vbi's ref order, skipping a module already
     seen. Deps come first, but in an hs-boot cycle one edge has to
     go the wrong way.
  2. Each module of step 1, in turn, after its static deps, depth
     first, static refs only. A static ref is static data (a con
     top's field) that reads another module's top at load, so that
     module must be loaded first. Other refs are read when the code
     runs, after every load.

  Example: A refers to B in a function, B has qb = Q A.a. Step 1 from
  A gives B, A; step 2 puts A before B.

  A cycle of static refs is "cycle with static data: U:A -> U:B ->
  U:A", exit 2. M2 has no placeholders for it (D218, spec §9.1).

  A static module is one whose .vbi lists a static entry (Note
  [Static entries] in iface.chr). Loading it fills the static pointer
  table, so it is a root even when nothing refers to it (D99, D124,
  D248). static-modules finds them: every <unit>/<module>.vbi of the
  --obj dirs, the first dir wins as in find-obj, sorted by module. It
  reads every .vbi, so a bad one anywhere is the problem it returns,
  exit 2: we can't tell if it has static forms. So is a unit dir it
  can't read. A .vbi whose module part is "", "." or ".." is skipped.
  So a static module of another program that shares an --obj dir is
  loaded too.
  |#

  #| Note [Load checks]

  Before anything is loaded, plan-load checks, in this order, and
  stops at the first problem (each is exit 2 in vhc-run and vhc-link):

  - every module of the closure has a .vbi: "no object for U:M
    (needed by U:N)", or "(the module of PATH)" for the root, "(a
    runtime root)" for a root name's module, "(it has static forms)"
    for a static module. A bad .vbi gives the reader's message;
  - no static cycle (Note [Load order]);
  - the root's core_hash is the hash of the --core file: else "VBI:
    compiled from another .vcore than PATH: compile it again";
  - then for each object in load order: its .so is there, next to
    its .vbi, and its runtime hash is this run's (Note [Runtime hash]
    in iface.chr).

  Then the root's extids and the root names are checked against the
  .vbi binders (missing-root-names): Note [Running] in (vhc backend
  run), Note [Program plan] in (vhc backend program).

  Then load-objs! loads each .so in order. Chez also checks the
  runtime: a .so compiled against another build of (vhc runtime)
  raises "different compilation instance" on load. So any runtime
  rebuild makes every .so stale, even with the same exports. That is
  "SO: compiled against another build of (vhc runtime): run make
  build, then compile it again". The runtime hash only gives a
  friendlier message first.

  A static con that reads a variable no loaded module defines raises
  "variable X is not bound" at load, at level 2. When X is a top
  (decode-top), that is "unresolved external U:M.occ": a stale module
  that is not the root. At level 3 the read is not checked: undefined
  behaviour. Any other raise is "SO: load failed: TEXT".
  |#

  ;;; Objects

  ;; A compiled module: its iface, read from the .vbi at vbi, and the
  ;; path of its .so (next to the .vbi, maybe missing).
  (define-record-type obj
    (fields iface vbi so)
    (sealed #t))

  ;; UNIT:MODULE of o.
  (define (obj-name o)
    (let ([x (obj-iface o)])
      (string-append (iface:iface-unit x) ":" (iface:iface-module x))))

  ;; What a lookup finds for a module: its obj, or a problem (a bad
  ;; .vbi), or neither (no .vbi). Both opt.
  (define-record-type found
    (fields obj problem)
    (sealed #t))

  ;; What the first of dirs that has the .vbi of unit:module gives.
  ;; A bad .vbi is the reader's message (Note [Bad interface errors] in
  ;; (vhc backend iface)); only the read is guarded, so any other raise
  ;; stays an internal error.
  (define (find-obj dirs unit module)
    (cond
      [(null? dirs) (make-found none none)]
      [(file-exists? (iface-path (car dirs) unit module))
       (let* ([vbi (iface-path (car dirs) unit module)]
              [so (object-path (car dirs) unit module)])
         (guard (c [(i/o-error? c) (raise c)]
                   [(bad-iface-error? c) (make-found none (some (condition-message c)))])
           (make-found (some (make-obj (read-iface vbi unit module) vbi so)) none)))]
      [else (find-obj (cdr dirs) unit module)]))

  ;; Two values: the static modules of dirs, as (unit . module) sorted
  ;; by module-key, and none; or '() and the problem of a bad .vbi or
  ;; of a dir it can't read (Note [Load order]).
  (define (static-modules dirs)
    (let-values ([(all problem) (vbi-modules dirs)])
      (if problem
          (values '() (some problem))
          (static-of dirs (list-sort (lambda (a b) (string<? (pair-key a) (pair-key b)))
                                     all)))))

  ;; Two values: the mods with a static entry, in order, and none; or
  ;; '() and the problem of a bad .vbi.
  (define (static-of dirs mods)
    (let loop ([mods mods] [acc '()])
      (match mods
        [() (values (reverse acc) none)]
        [(cons m rest)
         (let ([f (find-obj dirs (fst m) (snd m))])
           (cond
             [(found-problem f) => (lambda (p) (values '() (some p)))]
             [(found-obj f)
              => (lambda (o)
                   (loop rest (if (null? (iface:iface-statics (obj-iface o)))
                                  acc
                                  (cons m acc))))]
             [else (error 'static-modules "no .vbi" (fst m) (snd m))]))])))

  ;; The module-key of m, a (unit . module).
  (define (pair-key m)
    (module-key (fst m) (snd m)))

  ;; Two values: every (unit . module) with a <dir>/<unit>/<module>.vbi
  ;; in dirs, once each, and none; or '() and the problem of a dir it
  ;; can't read.
  (define (vbi-modules dirs)
    (let ([seen (make-hashtable string-hash string=?)])
      (let loop ([dirs dirs] [acc '()])
        (if (null? dirs)
            (values acc none)
            (let-values ([(mods problem) (dir-vbi-modules (car dirs))])
              (if problem
                  (values '() (some problem))
                  (loop (cdr dirs)
                        (fold-left (lambda (acc m)
                                     (cond
                                       [(hashtable-contains? seen (pair-key m)) acc]
                                       [else
                                        (hashtable-set! seen (pair-key m) #t)
                                        (cons m acc)]))
                                   acc
                                   mods))))))))

  ;; Two values: the (unit . module) of each <dir>/<unit>/<module>.vbi,
  ;; and none; or '() and the problem of a dir it can't read.
  (define (dir-vbi-modules dir)
    (let ([units (read-directory dir)])
      (if units
          (let loop ([units units] [acc '()])
            (cond
              [(null? units) (values acc none)]
              [(not (file-directory? (string-append dir "/" (car units))))
               (loop (cdr units) acc)]
              [(read-directory (string-append dir "/" (car units)))
               => (lambda (files)
                    (loop (cdr units)
                          (append (map (lambda (f) (pair (car units) (vbi-module f)))
                                       (filter vbi-file? files))
                                  acc)))]
              [else (values '() (some (unreadable-text (string-append dir "/"
                                                                      (car units)))))]))
          (values '() (some (unreadable-text dir))))))

  ;; The names in the directory dir, or none when it can't be read.
  (define (read-directory dir)
    (guard (c [(i/o-error? c) none])
      (some (directory-list dir))))

  ;; "DIR: can't read the directory".
  (define (unreadable-text dir)
    (string-append dir ": can't read the directory"))

  ;; Is f the name of a .vbi, with a module before the .vbi that can
  ;; be a path part (not "", "." or "..")?
  (define (vbi-file? f)
    (let ([n (string-length f)])
      (and (> n 4)
           (string=? (substring f (- n 4) n) ".vbi")
           (not (exists (lambda (m) (string=? m (substring f 0 (- n 4)))) '("." "..")))
           (not (exists (lambda (ch) (char=? ch #\/)) (string->list f))))))

  ;; The module of f, a vbi-file?.
  (define (vbi-module f)
    (substring f 0 (- (string-length f) 4)))

  ;;; Plans

  ;; What the plan gives: the objs in load order, or the problem.
  (define-record-type plan
    (fields objs problem)
    (sealed #t))

  ;; A module to find, and why: "needed by U:M" or "the module of PATH".
  (define-record-type need
    (fields unit module why)
    (sealed #t))

  ;; The closure of root unit:module in load order (Note [Load
  ;; order]). why: why the root is needed. lookup: unit and module to
  ;; a found. A missing or bad module, or a static cycle, is the
  ;; problem.
  (define (closure-order unit module why lookup)
    (needs-order (list (make-need unit module why)) lookup))

  ;; The closure of needs (the root first) in load order.
  (define (needs-order needs lookup)
    (let-values ([(table problem) (closure needs lookup)])
      (if problem
          (make-plan '() (some problem))
          (let-values ([(keys cycle)
                        (static-order table (post-order table (map need-key needs)))])
            (if cycle
                (make-plan '() (some cycle))
                (make-plan (map (lambda (k) (table-obj table k)) keys) none))))))

  ;; The module-key of n.
  (define (need-key n)
    (module-key (need-unit n) (need-module n)))

  ;; The need of static module m, a (unit . module).
  (define (static-need m)
    (make-need (fst m) (snd m) "it has static forms"))

  ;; The need of the module of root name sym (a mangled top).
  (define (root-need sym)
    (match (root-name sym)
      [(core:e u m _) (make-need u m "a runtime root")]
      [(core:l _ _) (error 'root-need "not a top" sym)]))

  ;; The name of root name sym.
  (define (root-name sym)
    (or (decode-top sym) (error 'root-name "not a top symbol" sym)))

  ;; The objs from needs, by module-key, and none; or the problem of
  ;; the first module not found or bad.
  (define (closure needs lookup)
    (let ([table (make-hashtable string-hash string=?)])
      (let loop ([todo needs])
        (match todo
          [() (values table none)]
          [(cons n rest)
           (let ([key (need-key n)])
             (if (hashtable-contains? table key)
                 (loop rest)
                 (let ([f (lookup (need-unit n) (need-module n))])
                   (cond
                     [(found-problem f) => (lambda (p) (values table (some p)))]
                     [(found-obj f)
                      => (lambda (o)
                           (hashtable-set! table key o)
                           (loop (append (map (lambda (r) (ref-need r o))
                                              (iface:iface-refs (obj-iface o)))
                                         rest)))]
                     [else
                      (values table
                              (some (string-append "no object for " (need-unit n) ":"
                                                   (need-module n) " (" (need-why n)
                                                   ")")))]))))]))))

  ;; The need of ref r of o.
  (define (ref-need r o)
    (let ([d (iface:ref-dep r)])
      (make-need (core:dep-unit d) (core:dep-module d)
                 (string-append "needed by " (obj-name o)))))

  ;; The obj of key in table. It is there: the closure has every ref.
  (define (table-obj table key)
    (or (hashtable-lookup table key)
        (error 'table-obj "module not in the closure" key)))

  ;; The keys of the refs of key's obj that pass keep?, in the .vbi's
  ;; order.
  (define (ref-keys table key keep?)
    (map (lambda (r)
           (let ([d (iface:ref-dep r)])
             (module-key (core:dep-unit d) (core:dep-module d))))
         (filter keep? (iface:iface-refs (obj-iface (table-obj table key))))))

  ;; Keeps every ref, for ref-keys.
  (define (any-ref? r) #t)

  ;; Step 1 of Note [Load order]: depth-first post-order over all refs
  ;; from each of roots in turn, a key each.
  (define (post-order table roots)
    (let ([seen (make-hashtable string-hash string=?)]
          [acc (box '())])
      (define (visit! key)
        (unless (hashtable-contains? seen key)
          (hashtable-set! seen key #t)
          (for-each visit! (ref-keys table key any-ref?))
          (set-box! acc (cons key (unbox acc)))))
      (for-each visit! roots)
      (reverse (unbox acc))))

  ;; Step 2 of Note [Load order]: the keys of post, each after its
  ;; static deps. Gives the keys and none, or '() and the problem of a
  ;; static cycle.
  (define (static-order table post)
    (let ([done (make-hashtable string-hash string=?)]
          [acc (box '())])
      ;; Visits key. stack: the keys being visited, innermost first.
      ;; Gives the problem of a cycle, or none.
      (define (visit! key stack)
        (cond
          [(hashtable-contains? done key) none]
          [(exists (lambda (k) (string=? k key)) stack)
           (some (cycle-text table key stack))]
          [else
           (let loop ([deps (ref-keys table key iface:ref-static)])
             (cond
               [(null? deps)
                (hashtable-set! done key #t)
                (set-box! acc (cons key (unbox acc)))
                none]
               [(visit! (car deps) (cons key stack)) => (lambda (p) (some p))]
               [else (loop (cdr deps))]))]))
      (let loop ([keys post])
        (cond
          [(null? keys) (values (reverse (unbox acc)) none)]
          [(visit! (car keys) '()) => (lambda (p) (values '() (some p)))]
          [else (loop (cdr keys))]))))

  ;; "cycle with static data: U:A -> U:B -> U:A": the cycle that
  ;; reaches key again, stack innermost first.
  (define (cycle-text table key stack)
    (let* ([path (let loop ([ks (reverse stack)])
                   (cond
                     [(null? ks) (error 'cycle-text "key not on the stack" key)]
                     [(string=? (car ks) key) ks]
                     [else (loop (cdr ks))]))]
           [names (map (lambda (k) (obj-name (table-obj table k)))
                       (append path (list key)))])
      (call-with-string-output-port
        (lambda (out)
          (put-string out "cycle with static data: ")
          (put-string out (car names))
          (for-each (lambda (n) (put-string out " -> ") (put-string out n))
                    (cdr names))))))

  ;; The plan to load the program whose root is unit:module (Note
  ;; [Load checks]). core-path: the --core file, core-hash its hash.
  ;; tool: the tool's name, for a message. rhash: this run's runtime
  ;; hash. root-names: mangled tops whose
  ;; modules load too ('() for none). static-mods: the static modules,
  ;; as (unit . module), that load too ('() for none). lookup: as
  ;; closure-order's.
  (define (plan-load tool unit module core-path core-hash rhash root-names static-mods
                     lookup)
    (let* ([why (string-append "the module of " core-path)]
           [p (needs-order (cons (make-need unit module why)
                                 (append (map root-need root-names)
                                         (map static-need static-mods)))
                           lookup)])
      (if (plan-problem p)
          p
          (let ([root (table-root (plan-objs p) unit module)])
            (cond
              [(not (= (iface:iface-core_hash (obj-iface root)) core-hash))
               (make-plan '() (some (string-append (obj-vbi root)
                                                   ": compiled from another .vcore than "
                                                   core-path ": compile it again")))]
              [(find-problem (lambda (o) (obj-problem tool o rhash)) (plan-objs p))
               => (lambda (msg) (make-plan '() (some msg)))]
              [else p])))))

  ;; The root's obj among objs.
  (define (table-root objs unit module)
    (or (find (lambda (o)
                (and (string=? (iface:iface-unit (obj-iface o)) unit)
                     (string=? (iface:iface-module (obj-iface o)) module)))
              objs)
        (error 'table-root "no root in the plan" unit module)))

  ;; The first problem (f x) of xs, or none.
  (define (find-problem f xs)
    (cond
      [(null? xs) none]
      [(f (car xs)) => (lambda (p) (some p))]
      [else (find-problem f (cdr xs))]))

  ;; The problem of o: no .so, or another runtime. Or none.
  (define (obj-problem tool o rhash)
    (let ([r (iface:iface-runtime (obj-iface o))])
      (cond
        [(not (file-exists? (obj-so o)))
         (some (string-append (obj-vbi o) ": no object beside it (" (obj-so o) ")"))]
        [(not (= r rhash))
         (some (string-append (obj-vbi o) ": compiled against another runtime (#x"
                              (hash-hex r) ", this " tool " has #x" (hash-hex rhash)
                              "): compile it again"))]
        [else none])))

  ;; The texts "U:M.occ" of the root names whose module, one of objs,
  ;; has no such binder in its .vbi. Read before any load.
  (define (missing-root-names objs root-names)
    (map name-text
         (filter (lambda (name) (not (has-binder? objs name)))
                 (map root-name root-names))))

  ;; Has the .vbi of name's module, one of objs, a binder for it?
  (define (has-binder? objs name)
    (match name
      [(core:e u m occ)
       (let ([o (find (lambda (o)
                        (and (string=? (iface:iface-unit (obj-iface o)) u)
                             (string=? (iface:iface-module (obj-iface o)) m)))
                      objs)])
         (and o
              (exists (lambda (b) (string=? (iface:binder-occ b) occ))
                      (iface:iface-binders (obj-iface o)))))]
      [(core:l _ _) #f]))

  ;;; Loading

  ;; Loads the .so of each of objs in order into the interaction
  ;; environment. trace?: first print "load UNIT:MODULE SO" on stderr.
  ;; Gives the first problem, or none (Note [Load checks]).
  (define (load-objs! objs trace?)
    (find-problem (lambda (o) (load-obj! o trace?)) objs))

  (define (load-obj! o trace?)
    (let ([so (obj-so o)])
      (when trace?
        (display (string-append "load " (obj-name o) " " so "\n") (current-error-port)))
      (guard (c [else (some (load-problem so c))])
        (load so)
        none)))

  ;; The problem of the raise c while so was loaded (Note [Load
  ;; checks]).
  (define (load-problem so c)
    (let ([msg (condition->string c)])
      (cond
        [(text-index msg "different compilation instance")
         (string-append so ": compiled against another build of (vhc runtime): run make"
                        " build, then compile it again")]
        [(unbound-top c msg)
         => (lambda (name) (string-append "unresolved external " (name-text name)))]
        [else (string-append so ": load failed: " msg)])))

  ;; The top name X of Chez's "variable X is not bound", or none. msg:
  ;; Chez's text for c, where X is written as a symbol.
  (define (unbound-top c msg)
    (let ([at (text-index msg "variable ")]
          [end (text-index msg " is not bound")])
      (if (and at end (message-condition? c)
               (string=? (condition-message c) "variable ~:s is not bound"))
          (let ([sym (datum-symbol
                      (get-datum/eof (open-string-input-port (substring msg (+ at 9) end))))])
            (if sym (decode-top sym) none))
          none)))

  ;; Where sub first is in s, or none.
  (define (text-index s sub)
    (let ([n (string-length s)]
          [k (string-length sub)])
      (let loop ([i 0])
        (cond
          [(> (+ i k) n) none]
          [(string=? (substring s i (+ i k)) sub) (some i)]
          [else (loop (+ i 1))])))))
