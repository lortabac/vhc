;;; The interfaces a module is compiled against (spec §9.2, D216):
;;; where compile finds each import's .vbi, the per-run cache, and the
;;; built-in interface of GHC.Internal.Prim. See Note [Interface
;;; search] and Note [Built-in Prim interface].
(library (vhc backend imports)
  (export
    ;; Search
    build-finder finder-given! finder-failed! finder-add! finder-core-only load-imports
    import-result-imports import-result-problem import-result-failed
    ;; The imports of a module
    ifaces->imports tycons->imports imports-binder imports-tycon imports-tycons
    imports-source
    ;; Imported values (Note [Imported functions] in (vhc backend lower-env))
    imports-kind imports-fun-arity imports-evaluated?
    ;; Parts, for tests and the stubs
    needed-modules need-unit need-module need-name prim-iface prim-module? name-text)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (only (vhc backend iface) read-iface bad-iface-error?)
          (only (vhc backend names) iface-path module-key)
          (only (vhc backend core-iface) decl->tycon decl-name e-occ)
          (only (vhc backend rep) value-kind?)
          (only (vhc backend primops) all-primops all-pseudoops all-primtypes prep-rep)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:)
          (prefix (ychr ground-types iface) iface:)
          (prefix (ychr ground-types primops) p:))

  #| Note [Interface search]

  compile needs the iface of each module whose facts the Core uses
  (needed-modules): the module of each vanilla, classop or worker
  extid, and of each data, newtype, class or prim extdecl. Not the
  module itself, and not GHC.Internal.Prim: that one is built in
  (Note [Built-in Prim interface]). A module seen only through
  family, abstract or axiom extdecls needs none: no fact is read from
  it.

  Static forms need nothing here: the float runs first and adds the
  extids of unpackCString# and of the StaticPtr and StaticPtrInfo
  workers (Note [Static forms] in (vhc backend statics)). So such a
  module needs GHC.Internal.CString and GHC.Internal.StaticPtr like
  any other.

  A module given in this run comes only from this run, never from
  disk (Note [Given modules]). Any other module: --out first (what
  this build writes, like GHC's home package), then each --iface-dir
  in command-line order. In each dir the file is
  <dir>/<unit>/<Module>.vbi (iface-path). The first file found wins.
  A bad file there is an error: no later dir is tried.

  One cache per run, by (unit, module). A module read once is not
  read again (Classes has 4777 binders). When compile writes a .vbi,
  it goes in the cache too, so a later file of the same run sees it.
  A miss is not cached.

  Errors, exit 2, for this file only (the run goes on):
  - no file in any dir: "PATH: no interface for UNIT:MODULE (needed by
    NAME)". NAME is the module's first extid (extids are sorted),
    else its first extdecl, as UNIT:MODULE.occ. Only the first missing
    module is reported.
  - a bad file: "PATH: " then the reader's message (Note [Bad
    interface errors] in (vhc backend iface)).
  |#

  #| Note [Given modules]

  compile tells the finder each module it was given (finder-given!).
  Such a module's .vbi is never read from disk: an old one in --out
  may be stale, say from a run where the file failed.

  - Compiled in this run: its new iface, put in the cache by
    finder-add!.
  - Not compiled yet (an hs-boot cycle, or a need the header deps
    don't show: the extids of inlined unfoldings): its Core-only
    interface (vcore->iface), built once by the provider, kept in the
    cache, not written. Its source in messages is "the Core-only
    interface of PATH". When the module compiles, finder-add!
    replaces it. compile checks that the two agree (Note [Core-only
    check] in (vhc backend main)).
  - Failed (a diag, a problem, or skipped): finder-failed!. A file
    that needs it is not compiled: load-imports gives the module in
    import-result-failed, and compile prints a note.

  The provider gives none when the file doesn't read (a diag, no
  externals, an i/o or UTF-8 error): the module is then failed. The
  file itself reports why at its turn.
  |#

  #| Note [Built-in Prim interface]

  GHC.Internal.Prim has no Core and no .vbi: its iface is built from
  the primop table, once per run, and is never searched for, written,
  or a ref (D191 (7) 8).

  - binders, all exported:
    - each primop: fun ARITY, rep lifted (ARITY counts State# args,
      D193 (5));
    - a pseudoop of arity > 0 (seq, coerce): fun ARITY, lifted;
    - a pseudoop of arity 0 (nullAddr#, realWorld#, void#, proxy#):
      unlifted, with the table's rep (addr or zero). Never forced.
  - tycons: (tycon NAME prim ()) for each primtype, and for TYPE,
    CONSTRAINT, ~# and ~R#. Those four are wired in: primops.txt has
    no entry for them, but importers have them as prim extdecls.
  - level, core_hash and runtime are 0.

  The SIMD primops are not in the table, so they have no binder. The
  cross-check skips a primop extid with no binder: lowering's
  "vector primop" diag (exit 1) still wins.
  |#

  ;;; Loaded ifaces

  ;; An iface read for this run: the iface, where it came from (its
  ;; path, or none for the built-in Prim), and its binders and tycons
  ;; by occ.
  (define-record-type loaded
    (fields iface path binders tycons)
    (sealed #t))

  ;; x as a loaded iface from path.
  (define (index-iface x path)
    (let ([bs (make-hashtable string-hash string=?)]
          [ts (make-hashtable string-hash string=?)])
      (for-each (lambda (b) (hashtable-set! bs (iface:binder-occ b) b))
                (iface:iface-binders x))
      (for-each (lambda (t) (hashtable-set! ts (iface:tycon-occ t) t))
                (iface:iface-tycons x))
      (make-loaded x path bs ts)))

  (define (iface-key x)
    (module-key (iface:iface-unit x) (iface:iface-module x)))

  (define prim-unit "ghc-internal")
  (define prim-mname "GHC.Internal.Prim")

  ;; Is unit:mname GHC.Internal.Prim?
  (define (prim-module? unit mname)
    (and (string=? unit prim-unit) (string=? mname prim-mname)))

  ;; The text of an e name, UNIT:MODULE.occ.
  (define (name-text name)
    (match name
      [(core:e u m occ) (string-append u ":" m "." occ)]
      [(core:l occ _) occ]))

  ;;; Search

  ;; Where compile looks for .vbi files, and what it read so far in
  ;; this run (Note [Interface search]). dirs: --out, then each
  ;; --iface-dir. cache: the loaded ifaces by key. prim: the built-in
  ;; Prim iface, loaded. given: the modules given in this run, by key
  ;; (Note [Given modules]). built: the Core-only ifaces built so
  ;; far, by key. provider: the Core-only iface of the .vcore at a
  ;; path, or none.
  (define-record-type finder
    (fields dirs cache prim given built provider)
    (sealed #t))

  ;; A module given in this run: its path, and whether it failed.
  (define-record-type given
    (fields path (mutable failed?))
    (sealed #t))

  ;; A given module at path that has not failed (yet).
  (define (new-given path) (make-given path #f))

  ;; A finder over dirs, with an empty cache and no given module.
  ;; provider: as the field.
  (define (build-finder dirs provider)
    (make-finder dirs (make-hashtable string-hash string=?)
                 (index-iface (prim-iface) none)
                 (make-hashtable string-hash string=?)
                 (make-hashtable string-hash string=?)
                 provider))

  ;; Tells f that unit:mname is given in this run, as the file path.
  (define (finder-given! f unit mname path)
    (hashtable-set! (finder-given f) (module-key unit mname) (new-given path)))

  ;; Marks the given module unit:mname as failed.
  (define (finder-failed! f unit mname)
    (let ([g (hashtable-lookup (finder-given f) (module-key unit mname))])
      (when g
        (given-failed?-set! g #t))))

  ;; Puts x, just written at path, in f's cache, in place of a
  ;; Core-only iface.
  (define (finder-add! f path x)
    (hashtable-set! (finder-cache f) (iface-key x) (index-iface x (some path))))

  ;; The Core-only iface of unit:mname built in this run, if any.
  (define (finder-core-only f unit mname)
    (hashtable-lookup (finder-built f) (module-key unit mname)))

  ;; What find-iface! gives: one of four cases, made only by the
  ;; helpers below. At most one field is set: loaded (the iface),
  ;; problem (the reader's message for a bad file) or failed? (the
  ;; module is given and failed). None set: no dir has the file.
  (define-record-type found
    (fields loaded problem failed?)
    (sealed #t))

  (define (found-iface x) (make-found (some x) none #f))
  (define (found-bad message) (make-found none (some message) #f))
  (define found-missing (make-found none none #f))
  (define found-failed (make-found none none #t))

  ;; The iface at path, or the reader's message for a bad file (Note
  ;; [Bad interface errors] in (vhc backend iface)). Only this read is
  ;; guarded: any other raise is an internal error.
  (define (try-read-iface path unit mname)
    (guard (c [(i/o-error? c) (raise c)]
              [(bad-iface-error? c) (found-bad (condition-message c))])
      (found-iface (index-iface (read-iface path unit mname) (some path)))))

  ;; The iface of unit:mname: for a given module, Note [Given
  ;; modules]; else from the cache, else the first
  ;; <dir>/<unit>/<mname>.vbi of f's dirs, read and put in the cache.
  (define (find-iface! f unit mname)
    (let ([key (module-key unit mname)])
      (cond
        [(hashtable-lookup (finder-given f) key)
         => (lambda (g) (find-given! f g unit mname))]
        [(hashtable-lookup (finder-cache f) key)
         => (lambda (x) (found-iface x))]
        [else
         (let loop ([dirs (finder-dirs f)])
           (cond
             [(null? dirs) found-missing]
             [(file-exists? (iface-path (car dirs) unit mname))
              (let ([r (try-read-iface (iface-path (car dirs) unit mname) unit mname)])
                (cond
                  [(found-loaded r)
                   => (lambda (x)
                        (hashtable-set! (finder-cache f) key x)
                        r)]
                  [else r]))]
             [else (loop (cdr dirs))]))])))

  ;; The iface of the given module unit:mname (g): Note [Given
  ;; modules].
  (define (find-given! f g unit mname)
    (let ([key (module-key unit mname)])
      (cond
        [(given-failed? g) found-failed]
        [(hashtable-lookup (finder-cache f) key)
         => (lambda (x) (found-iface x))]
        [(provide! f g)
         => (lambda (x)
              (unless (and (string=? (iface:iface-unit x) unit)
                           (string=? (iface:iface-module x) mname))
                (error 'find-given! "Core-only iface of another module" (given-path g)
                       unit mname))
              (let ([loaded (index-iface x (some (string-append
                                                  "the Core-only interface of "
                                                  (given-path g))))])
                (hashtable-set! (finder-cache f) key loaded)
                (hashtable-set! (finder-built f) key x)
                (found-iface loaded)))]
        [else
         (given-failed?-set! g #t)
         found-failed])))

  ;; The provider's Core-only iface of the given module g, or none. A
  ;; raise there (an internal error) marks g failed first, so a later
  ;; importer skips instead of reading the file again.
  (define (provide! f g)
    (guard (c [else
               (given-failed?-set! g #t)
               (raise c)])
      ((finder-provider f) (given-path g))))

  ;; A module whose iface a vcore needs, and the first name that needs
  ;; it.
  (define-record-type need
    (fields unit module name)
    (sealed #t))

  ;; The modules v needs an iface of, in order of their first name:
  ;; extids, then extdecls (Note [Interface search]).
  (define (needed-modules v)
    (let* ([h (cf:vcore-header v)]
           [own (module-key (core:header-unit h) (core:header-module h))]
           [seen (make-hashtable string-hash string=?)])
      (define (note! acc name)
        (match name
          [(core:e u m _)
           (let ([key (module-key u m)])
             (cond
               [(or (string=? key own) (prim-module? u m) (hashtable-contains? seen key))
                acc]
               [else
                (hashtable-set! seen key #t)
                (cons (make-need u m name) acc)]))]
          [(core:l _ _) acc]))
      (let* ([ids (fold-left (lambda (acc x)
                               (if (fact-kind? (core:extid-kind x))
                                   (note! acc (core:extid-name x))
                                   acc))
                             '()
                             (cf:vcore-extids v))]
             [all (fold-left (lambda (acc x)
                               (let ([name (tycon-name (core:extdecl-decl x))])
                                 (if name (note! acc name) acc)))
                             ids
                             (cf:vcore-extdecls v))])
        (reverse all))))

  ;; Does an extid of this kind read facts from its module's iface?
  ;; A primop's are Prim's.
  (define (fact-kind? k)
    (match k
      [(core:vanilla) #t]
      [(core:classop) #t]
      [(core:worker) #t]
      [(core:primop) #f]))

  ;; The name of a decl that has a tycon (decl->tycon), else none.
  (define (tycon-name d)
    (if (decl->tycon d) (some (decl-name d)) none))

  ;; What load-imports gives: the imports, or the problem that stops
  ;; the compile (an opt string, without the vcore's path), or the
  ;; first needed module that is given and failed, as UNIT:MODULE (an
  ;; opt string): Note [Given modules]. Exactly one field is set.
  (define-record-type import-result
    (fields imports problem failed)
    (sealed #t))

  ;; The imports of v, found through f (Note [Interface search]).
  (define (load-imports v f)
    (let ([table (make-hashtable string-hash string=?)])
      (hashtable-set! table (module-key prim-unit prim-mname) (finder-prim f))
      (let loop ([needs (needed-modules v)])
        (if (null? needs)
            (make-import-result (some (build-imports v table)) none none)
            (let ([r (find-iface! f (need-unit (car needs)) (need-module (car needs)))])
              (cond
                [(found-loaded r)
                 => (lambda (x)
                      (hashtable-set! table (iface-key (loaded-iface x)) x)
                      (loop (cdr needs)))]
                [(found-problem r)
                 => (lambda (p) (make-import-result none (some p) none))]
                [(found-failed? r)
                 (make-import-result none none
                                     (some (string-append (need-unit (car needs)) ":"
                                                          (need-module (car needs)))))]
                [else
                 (make-import-result none (some (no-iface-text (car needs))) none)]))))))

  (define (no-iface-text n)
    (string-append "no interface for " (need-unit n) ":" (need-module n) " (needed by "
                   (name-text (need-name n)) ")"))

  ;;; Imports

  ;; The ifaces one module is compiled against. loaded: by key, the
  ;; built-in Prim's too. tycons: the tycon of each extdecl of the
  ;; module that has one, with the decl's name, in extdecl order: the
  ;; imported cons codegen knows (Note [Data] in (vhc backend
  ;; codegen)). A tycon its iface lacks is left out: the cross-check
  ;; reports it before codegen runs.
  (define-record-type imports
    (fields loaded tycons)
    (sealed #t))

  (define (build-imports v table)
    (make-imports table
                  (fold-right (lambda (x acc)
                                (let ([name (tycon-name (core:extdecl-decl x))])
                                  (if name
                                      (let ([t (table-tycon table name)])
                                        (if t (cons (pair name t) acc) acc))
                                      acc)))
                              '()
                              (cf:vcore-extdecls v))))

  ;; The imports of v from ifaces, with no search: each is taken as
  ;; read from its iface-path under dir. For tests and the stubs.
  (define (ifaces->imports v dir ifaces)
    (let ([table (make-hashtable string-hash string=?)])
      (hashtable-set! table (module-key prim-unit prim-mname)
                      (index-iface (prim-iface) none))
      (for-each (lambda (x)
                  (let ([path (iface-path dir (iface:iface-unit x)
                                          (iface:iface-module x))])
                    (hashtable-set! table (iface-key x) (index-iface x (some path)))))
                ifaces)
      (build-imports v table)))

  ;; Imports with only the built-in Prim and the given tycons (as
  ;; imports-tycons gives them): for IR with no Core (hand-built IR in
  ;; tests).
  (define (tycons->imports tycons)
    (let ([table (make-hashtable string-hash string=?)])
      (hashtable-set! table (module-key prim-unit prim-mname)
                      (index-iface (prim-iface) none))
      (make-imports table tycons)))

  ;; The loaded iface of the module of name, or none.
  (define (table-loaded table name)
    (match name
      [(core:e u m _) (hashtable-lookup table (module-key u m))]
      [(core:l _ _) none]))

  (define (table-tycon table name)
    (let ([x (table-loaded table name)])
      (if x (hashtable-lookup (loaded-tycons x) (e-occ name)) none)))

  ;; The binder of the e name in its module's iface, or none.
  (define (imports-binder imports name)
    (let ([x (table-loaded (imports-loaded imports) name)])
      (if x (hashtable-lookup (loaded-binders x) (e-occ name)) none)))

  ;; The tycon of the e name in its module's iface, or none.
  (define (imports-tycon imports name)
    (table-tycon (imports-loaded imports) name))

  ;; The kind of the imported value name in its module's iface, or
  ;; none: no iface (the module itself), or no binder (nospec).
  (define (imports-kind imports name)
    (let ([b (imports-binder imports name)])
      (if b (some (iface:binder-kind b)) none)))

  ;; N when the imported value name is a fun N, else none.
  (define (imports-fun-arity imports name)
    (let ([k (imports-kind imports name)])
      (if k
          (match k
            [(iface:fun n) (some n)]
            [(iface:caf) none]
            [(iface:static_con _) none]
            [(iface:static_pap _) none]
            [(iface:unlifted) none])
          none)))

  ;; Is a use of the imported value name, of rep, evaluated in the IR?
  ;; Yes when it is not lifted, or its kind is a value (value-kind? in
  ;; (vhc backend rep): fun, static_con, static_pap, unlifted). Not for
  ;; a caf, nor for a name with no binder.
  (define (imports-evaluated? imports name rep)
    (or (not (core:lifted? rep))
        (let ([k (imports-kind imports name)])
          (and k (value-kind? k)))))

  ;; Where the iface of name's module came from, for messages: its
  ;; path, or "the built-in GHC.Internal.Prim". none when imports has
  ;; no iface of that module (the module itself).
  (define (imports-source imports name)
    (let ([x (table-loaded (imports-loaded imports) name)])
      (cond
        [(not x) none]
        [(loaded-path x) => (lambda (path) (some path))]
        [else (some "the built-in GHC.Internal.Prim")])))

  ;;; GHC.Internal.Prim

  ;; The built-in iface of GHC.Internal.Prim (Note [Built-in Prim
  ;; interface]).
  (define (prim-iface)
    (iface:make-iface prim-unit prim-mname 0 0 0
                      (list-sort (lambda (a b)
                                   (string<? (iface:binder-occ a) (iface:binder-occ b)))
                                 (append (map primop-binder all-primops)
                                         (map pseudoop-binder all-pseudoops)))
                      (list-sort (lambda (a b)
                                   (string<? (iface:tycon-occ a) (iface:tycon-occ b)))
                                 (map prim-tycon
                                      (append (map p:primtype-name all-primtypes)
                                              wired-in-tycons)))
                      '() '() #f))

  ;; Prim's tycons that the table lacks.
  (define wired-in-tycons '("TYPE" "CONSTRAINT" "~#" "~R#"))

  (define (prim-tycon occ)
    (iface:make-tycon occ iface:prim '()))

  (define (primop-binder op)
    (iface:make-binder (p:primop-occ op) (iface:make-fun (p:primop-arity op)) core:lifted
                       #t))

  (define (pseudoop-binder op)
    (let ([n (p:pseudoop-arity op)])
      (if (> n 0)
          (iface:make-binder (p:pseudoop-occ op) (iface:make-fun n) core:lifted #t)
          (iface:make-binder (p:pseudoop-occ op) iface:unlifted
                             (or (prep-rep (p:pseudoop-res op))
                                 (error 'pseudoop-binder "poly value"
                                        (p:pseudoop-occ op)))
                             #t)))))
