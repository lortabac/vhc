;;; Codegen (spec §9.1): an IR module as the forms of a Chez top-level
;;; program. The IR lint (vhc backend ir-lint) is its input contract:
;;; codegen assumes the rules and checks none. See Note [Module
;;; forms].
(library (vhc backend codegen)
  (export module->forms)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (vhc backend names)
          (vhc backend literal)
          (only (vhc backend primops) lookup-primop prep-rep)
          (only (vhc backend rep) flat-reps strict-leaves? leaf-slots rep-token)
          (only (vhc backend core-iface) named-tycons e-occ)
          (only (vhc backend imports) imports-tycons imports-fun-arity)
          (only (vhc backend statics) static-entries)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types iface) iface:)
          (prefix (ychr ground-types ir) ir:)
          (prefix (ychr ground-types primops) p:))

  #| Note [Module forms]

  A module is a top-level program (D78), never a library. It is two
  forms: (import (vhc runtime)), the umbrella of the runtime, then
  one (let-syntax ([%rtd …]) FORM …) around all the rest (Note
  [Data]). The let-syntax splices at top level, so each define in it
  is still a top-level variable. The FORMs, in this order:

  1. per own data type, in decl order: one (define U:M.C%rtd …) per
     record con, then its tag table (Note [Data]);
  2. one (define U:M.%sK …) per strings entry K, in table order, used
     or not: the address of the literal (ir.chr Note [Strings]);
  3. one (define U:M.%fK (foreign-call …)) per distinct ccall
     signature, in first-use order (Note [Prims]);
  3a. one (define U:M.%dK (foreign-call-dynamic …)) per distinct
      dynamic ccall signature, in first-use order (Note [Prims]);
  3b. one (define U:M.%lK (foreign-label "S" 'function|'data)) per
      distinct label literal (S, fod), in first-use order (Note
      [Label defines]);
  4. the tops that are not cons, in module order. Each top first
     gets the code procedures of its thunks, in K order (Note
     [Thunks]), then its own define: a fun is (define U:M.x (lambda
     …)), a pap is a lambda too, a CAF is a thunk, a string top is an
     alias of its U:M.%sK. None of them reads a top at load;
  5. the con tops, in build order (Note [Static cons]);
  6. their patches;
  7. one (spt-insert! K1 K2 U:M.$static:K) per static entry of the
     module, in K order (Note [Static forms] in (vhc backend
     statics)), only when the runtime exports spt-insert! (D215's
     rule, as for primops: Note [Prims]). Else nothing: the module
     still loads, and its static pointers are not in the table. They
     come last, so each $static:K top holds its thunk by then. The
     module is a top-level program loaded with load, so they run at
     load;
  8. one (register-foreign-export! "SLOT" "CNAME" "SIG" U:M.x) per
     foreign export, in K order (ir.chr, MODULE), only when the
     runtime exports register-foreign-export! (the same rule as
     step 7). SLOT is export-slot-name's (Note [Export stubs] in
     (vhc backend capi)), x the export's binder, SIG the signature
     string of spec §8.7: io or pure, the arg tokens (a rep name or
     bool), " > ", the result token or void, one space apart, e.g.
     "io int > int". The runtime fills the slot with a C entry that
     calls x. Every top exists by then.

  vhc-backend compiles the forms as one program (compile-to-port), so
  each define is a Chez top-level variable. A reference to another
  module's top is just its symbol: the variable is read when the code
  runs, so that module may be loaded later (§9.1). The modules a
  module refers to (D99) come from the IR's e names, not from here
  (Note [Refs from the IR] in (vhc backend ir-iface)).

  A call or pap of an imported fun N (Note [Imported functions] in
  (vhc backend lower-env)) has no param reps: its callee keeps every
  param, as a top never has known_calls (D192 (7)). So a call passes
  every atom, and a pap is a lambda of N - atoms params.
  |#

  #| Note [Dummies]

  A zero-width param is a dummy (D29): the lambda keeps it and a call
  passes an arg for it (void is the fixnum 0). A fun with known_calls
  drops them (D53), but keeps the first param if all are zero, so it
  is never 0-ary. A call picks its args by the callee's param reps,
  never by the atoms': IR-R4 lets void fill a lifted or unlifted
  param. Lowering doesn't do that (D214), but the lint allows it.
  So codegen keeps a small env (ir.chr Note [Var records at uses]):
  the param reps and the flag of each fun a call or a pap can name.
  That is an own fun top, or a local fun by serial: serials are
  unique in a top (IR-S4), so one table per top does, filled before
  the top's code is made.

  A zero-width var is never read: every use of one is the fixnum 0,
  as void is. So the body of a fun that dropped a param may still pass
  it on (\s -> f x s): it passes 0, and the dropped name is never
  free in the code.

  A join drops all its zero params, with no "keep one" rule: a label
  is never a value, so a 0-ary lambda is fine. A jump picks its args
  by the label's param reps, from a table of the top's labels (Note
  [Joins and values]).

  apply passes every arg, dummies too: the callee is unknown and
  counts them (§8.5). A primop call drops the args whose table rep is
  zero: the runtime procedures have no State# param. A foreign call
  or a primcall drops the args whose rep in the op's signature is zero
  (its flat arg reps), again not by the atoms'. A stub takes no args
  at all (Note [Prims]).
  |#

  #| Note [Thunks]

  The protocol is the runtime's (docs/runtime.md, "The code
  procedure"; spec §8.2). Each thunk site gets one static code
  procedure, a top-level (define U:M.OCC%tK (lambda …)), where OCC is
  the enclosing top. K counts from 0 per top, in pre-order, in IR
  field order: let rhs before body, letrec binds in order, eval rhs
  before body, alts in order. A CAF's own thunk is %t0.

  The slots are the thunk's free vars: the vars with an l name and a
  non-zero rep that the body uses and does not bind. Tops, imports,
  str atoms and literals are global; a zero-width var is 0 (Note
  [Dummies]); a label is not a var. A thunk inside a thunk has its
  own set, and the outer set holds the inner one's. Slot order is by
  serial, so fv1 has the smallest.

  With N free vars:

    N = 0   (make-thunk1 CODE 0)            (lambda (%t %n) BODY)
    N = 1   (make-thunk1 CODE fv1)          (lambda (%t fv1) BODY)
    N ≤ 8   (make-thunkN CODE fv1 … fvN)    (lambda (%t fv1)
                                              (let ([fv2 (thunkN-s2 %t)] …)
                                                (thunkN-s2-set! %t 0) …
                                                BODY))
    N > 8   (make-thunkv CODE fv1 (vector fv2 … fvN))
            (lambda (%t fv1)
              (let ([%s (thunkv-fvs %t)])
                (thunkv-fvs-set! %t 0)
                (let ([fv2 (vector-ref %s 0)] …) BODY)))

  %t, %n and %s are codegen temporaries. A free var keeps its local
  symbol, so the body is the same code as anywhere else. All slots are
  read, then all cleared with 0 (no write barrier), with no call in
  between and before BODY: this is §8.2's clearing. BODY has a plain
  tail: its tail is WHNF (IR-T1).

  A CAF top is (define U:M.x (make-thunk1 U:M.x%t0 0)), after its code
  procedures. Its body has no free vars. Nothing is forced at load,
  so a CAF may name a later top.

  eval x = rhs in b is a let of rhs, compiled with a forcing tail: a
  tail atom that is lifted and not evaluated is forced, by
  force-datum, as (whnf x). So eval x = (atom y) is a force when y may
  be a thunk, and a plain bind otherwise (ir.chr Note [eval of an
  atom]). A call, an apply or a prim gives WHNF (D123): a plain let.
  Lowering never puts a lazy atom in the tail of a bigger eval rhs,
  but the lint allows it, and §7.3 says the rhs is evaluated. Fun and
  thunk bodies and let-values rhss have a plain tail (tuple parts may
  be thunks). A join's rhs and body take the tail the join is in.
  Codegen reads only the evaluated flag at the use: it adds no facts
  of its own.

  force-datum is the one place a force is made. It also does the
  write-back (Note [Write-back]).
  |#

  #| Note [Recursive groups]

  A letrec of funs and paps only is Chez's letrec. Any other group is

    (let* ([ALLOCATIONS, in group order])     ; thunks and cons
      (letrec ([FUNS AND PAPS, in group order])  ; left out if none
        PATCHES …                             ; group order, slot order
        BODY))

  An allocation fills a slot or a field that names a group binder
  only when the let* already bound it (an earlier thunk or con). Any
  other group binder (itself, a later one, a fun or a pap) gets 0 and
  a patch: (thunk-s1-set! t v), (thunkN-sJ-set! t v), or for a thunkv
  (vector-set! (thunkv-fvs t) (- J 2) v); for a con
  ((record-mutator RTD J) c v), set-car! or set-cdr!. The patches run
  before the body, so before any force or field read. A pap reads its
  args only when called.

  A strict field is late only for a group fun (IR-N4): its patch runs
  before the body too, so no one reads the 0. Box and tag cons hold
  no lifted var, so they never patch.

  Not letrec*: Chez boxes a thunk binder there (set!) and checks it in
  the lambdas. This shape gives plain records and stores.
  |#

  #| Note [Data]

  Each con's facts come from an iface:tycon (decl->tycon in (vhc
  backend core-iface), the iface's own rule): own decls from the IR
  module, imported ones from the imports' .vbi files (imports-tycons
  in (vhc backend imports)). A con's fields are the flattened leaves
  of its REPARGs (flat-reps), as its IR atoms and alt binders are
  (D206). A zero leaf is not stored. The
  others are fields 0, 1, … in order. A void atom in a stored slot
  is 0. By repr:

    tag      the fixnum TAG - 1
    record   ((record-constructor RTD) a …)
    box      the one stored atom (con I# [n] is n)
    pair     (cons a b)
    nil      '()
    erased   never in the IR (IR-N1)

  RTD is (%rtd UID NAME N): UID the record's uid (D102), NAME the
  con's U:M.C%rtd, N the field count. %rtd is the let-syntax macro
  around the module (Note [Module forms]). It calls make-con-rtd while
  Chez expands the code, and gives (quote #<rtd>). So the .so holds
  the rtd as a constant, the fasl loader interns it by uid, and the
  record ops on it are inline (docs/runtime.md, "What codegen
  emits"). The con's module need not be loaded to build or match its
  values. Codegen itself makes no rtd: it only writes data. Own
  record cons also get (define U:M.C%rtd RTD), for tools and tests;
  the code never reads it.

  A case on a data type. The decl is the first acon's (IR-K4). Its
  cons split in a fixnum part (tag cons) and a record part:

    fixnum part   (case s [(K) RHS] … [else OTHER])
    record part   one record con: no test;
                  else (let ([%r (record-rtd s)])
                         (cond [(eq? %r RTD) RHS] … [else OTHER]))
    both          (if (fixnum? s) FIXNUM-PART RECORD-PART)
    List          (if (pair? s) CONS-RHS NIL-RHS)

  When the alts cover every con of a part, the last one is its else.
  OTHER is the default, or unreachable when there is none. When two
  parts need the default, it is bound once as (let ([%d (lambda ()
  DEFAULT)]) …) and each part calls (%d). An alt binds each stored
  field, (let ([b ((record-accessor RTD j) s)] …) RHS), or car and
  cdr; a zero binder is not bound (Note [Dummies]). A strict field's
  binder is evaluated (IR-E1), so it is never forced. %r and %d are
  codegen temporaries. %d is a nullary join in all but name: it is
  only called, in tail position of the case. So Chez makes a big one
  a label, as it does joins (Note [Joins and values]), and cp0
  inlines a small one.

  Tag tables: one (register-tag-table! 'U:M.T (list (cons KEY TAG) …))
  per own data decl with at least one record con, all its cons in
  tag order, the key the RTD or the tag itself. A type of tag cons
  only needs none: data->tag on a fixnum is the fixnum. Classes,
  newtypes, List and box types get none (D205).
  |#

  #| Note [Static cons]

  A con top is built at load, so it reads its atoms then. Funs, paps,
  CAFs and string tops are defined before it (Note [Module forms]),
  literals and str atoms are constants, and an imported top is read
  as is: that module must be loaded first ((vhc backend load) orders
  the loads). So
  only an atom that names another own con top needs care.

  The con tops go in module order, but depth first along strict
  fields: a con top whose stored strict field names a con top comes
  after it. A strict field never gets a placeholder. IR-N5 rules out
  a cycle of strict fields; codegen raises an internal error on one.
  So a field that names a con top not built yet (itself or a later
  one) must be lazy. It gets 0, and a patch after all the con
  defines:

    (define one 1)                  ; xs = one : xs
    (define xs (cons one 0))
    (set-cdr! xs xs)

  The patch is the record mutator, set-car! or set-cdr!, as in a
  local group (Note [Recursive groups]). No Haskell code runs at load,
  so no one reads the 0. A pap needs no patch: it is a lambda that
  reads its args when called (§7.3).
  |#

  #| Note [Write-back]

  A lazy field is written back when its binder is forced (§8.2, D212
  (6)): at the forcing eval of the binder, not at the read, so a
  field the alt doesn't use is not forced. expr->datum takes wb, a
  table of the lazy field binders of the enclosing acon alts: each
  one's serial, the scrutinee's code and its field. An alt adds its
  lifted binders that are not evaluated. A fun body, a thunk's code
  and a pap start again with '(): the scrutinee is then in another
  procedure (it would be a free var, and the record may be dead).
  Joins, let-values rhss and the %d lambda of Note [Data] are no
  boundary: they are labels or code of the same procedure, so they
  keep the table (Note [Joins and values]).

  force-datum of a binder in wb:

    (if (thunk? b)
        (let ([%w (force-thunk b)]) (STORE s %w) %w)
        b)

  STORE is ((record-mutator RTD j) s %w), set-car! or set-cdr!. Any
  other var is (whnf v). A non-thunk is never stored again. %w is a
  codegen temporary.
  |#

  #| Note [Joins and values]

  The forms (D214):

    join l ps = rhs in b     (let ([L (lambda (P …) RHS)]) B)
    joinrec l ps = rhs; …    (letrec ([L (lambda (P …) RHS)] …) B)
    jump l as                (L A …)
    values as                0, A, or (values A …)
    let-values xs = rhs in b (let ([%u RHS]) B), (let ([X RHS]) B),
                             or (let-values ([(X …) RHS]) B)

  L is the label's local symbol: serials are unique in a top, so it
  never clashes with a var. P are the non-zero params, so a join may
  be 0-ary (Note [Dummies]). A jump's args are picked by the label's
  param reps, never the atoms': the cg's labels table has them, by
  serial, filled with the other tables.

  A join's rhs and body take the tail and the write-back table of the
  join. A jump is in a tail of the same context, so a join in an eval
  rhs gets a forcing tail in its rhs too. A join may sit in an eval
  rhs or a let-values rhs: the same form works there.

  No closures: a join's lambda is only called, in tail position of
  its scope, so Chez's closure optimization makes it a label, free
  vars and all. Probed at levels 2 and 3 with bytes-allocated: 0
  bytes for a join with free vars and two jumps, a joinrec loop, and
  a join in a non-tail position (an escaping lambda as the control
  allocates). cp0 inlines a small join outright. So there is no
  lambda lifting, and the joins keep the enclosing write-back table:
  the scrutinee is in scope where the join is bound, in the same
  frame. A joinrec forces and stores again on each round; that is
  as cheap as whnf.

  Multiple values (ir.chr Note [Multiple values]). A tuple producer
  returns its non-zero leaves: none is one value, the fixnum 0 (as
  void); one is the plain value. So values drops its zero atoms:
  void, or a use of a zero var (a pointer sum dummy is a var bound to
  a cast of void, D214: not a void atom, so it stays). A fun body
  that is values is a lambda that returns many values, and a tail
  call passes them through.

  let-values binds the non-zero binders. Its rhs has a plain tail and
  keeps the write-back table: Chez's let-values is call-with-values
  with a lambda producer and consumer, so it is the same frame (no
  allocation, probed). With no non-zero binder the rhs gives one
  value: (let ([%u RHS]) B) takes it, and level 2 checks the count
  (begin would not). %u is a codegen temporary, never read. A prim
  in the rhs returns the runtime's count, which is the same
  convention.
  |#

  #| Note [Prims]

  A prim is saturated (D205) and its args are atoms, so dropping an
  arg drops no effect.

  A primop OCC is (prim:OCC A …), with the args whose table prep is
  not a mono zero (Note [Dummies]). A levpoly arg is one value, so it
  stays. No table primop has a reppoly or utup arg (tests/unit/
  primop-table.ss checks it). If the runtime has no prim:OCC, the call
  is a stub:

    (error 'vhc "unsupported primop OCC")

  with no args. A primop is never a value, only a call, so a stub at
  the site is the same as a procedure that raises when called (D116:
  the module still loads). It is a Chez error, not a Haskell
  exception, so catch# won't swallow it. The runtime's names come
  from module->forms' runtime arg: the names (vhc runtime) exports,
  read by the driver (Note [Compiling the code] in (vhc backend
  main)). So the choice is made at compile time: a .so made before
  the runtime got OCC keeps its stub until it is compiled again.
  tagToEnum# never gets here (IR-P1): lowering makes it an eval.

  A ccall of static label L, with arg reps ARGS, result RES and
  safety S:

    (define U:M.%fK (foreign-call "L" '(R …) 'RES* 'S))   ; item 3
    … (U:M.%fK A …) …                                       ; the site

  The kept args are the ones whose leaf of the flat ARGS (as IR-P4
  counts them) is not zero; R … are their reps, as symbols. RES* is
  void when the flat RES has no non-zero leaf, else the one leaf. S
  is unsafe, safe or interruptible. One define per distinct (L, R …,
  RES*, S), K from 0 in first-use order: tops in module order, IR
  field order in a top (as the thunk sites). The safety counts: a
  safe call runs between the scheduler's hooks, an unsafe one does
  not (Note [Foreign calls] in (vhc runtime ffi)), so a safe and an
  unsafe cos get two defines. The conv doesn't count. A rep that
  foreign-call would reject when the module loads (lifted, an
  unlifted result, two non-zero results) is an internal error here,
  so a .so always loads (D116). A missing C symbol is the runtime's:
  "unresolved foreign symbol L" at the first call.

  A dynamic ccall (foreign import ccall "dynamic") has the C
  function's address as its first arg, an Addr#. With the kept args
  A0 A1 …, A0 that address, it is:

    (define U:M.%dK (foreign-call-dynamic '(R1 …) 'RES* 'S))   ; item 3a
    … (U:M.%dK A0 A1 …) …                                        ; the site

  R1 … are the reps of the kept args after the first, RES* and S as
  above. One define per distinct (R1 …, RES*, S), with its own K list
  in first-use order: %d0 can sit beside %f0. A first kept arg that is
  not addr is an internal error (IR-P4 checks it). foreign-call-dynamic
  makes the C procedure at each call, from the address (Note [Dynamic
  calls] in (vhc runtime ffi)).

  A capi call gets here as the ccall of its C stub, vhc_capi_… (Note
  [capi calls] in (vhc backend lower)), so it is a ccall like any
  other. A capi conv can't get here (IR-P4).

  A primcall of label L is (rts:L A …), args dropped as for a ccall,
  if the runtime has rts:L. Else it is a stub, (error 'vhc
  "unsupported primcall L"). No define.

  Results are the runtime's (the primop contract): no non-zero part
  is one unspecified value, one is the plain value, more are values.
  That fits eval and let-values (Note [Joins and values]). A
  continuation-style primop (catch#, keepAlive#, …) returns one
  value, as GHC, whatever its rep variable. Lowering and the IR lint
  reject a let-values that wants more where they can see it (Note
  [One-value results] in (vhc backend primops)). They can't see a
  let-values of a call to a rep-polymorphic wrapper of catch# at two
  values: undefined, as in GHC. An eval of a prim with a zero result
  is still a let: codegen never drops one, and cp0 keeps the call.
  ANF puts one prim per eval, each in its own nested let, so Chez
  runs them in order.

  No open-coding: Chez inlines the small runtime procedures through
  the umbrella (probed at level 3: +# then ==# is one inline + and an
  if).
  |#

  ;; What a call needs to know of its callee: its params' reps and its
  ;; known_calls flag.
  (define-record-type callee
    (fields reps known?)
    (sealed #t))

  ;; A thunk site: index is the K of its code procedure U:M.OCC%tK,
  ;; fvs its free vars in slot order, body its body.
  (define-record-type site
    (fields index fvs body)
    (sealed #t))

  ;; The env of one top. unit and module: the module's. imports: the
  ;; ifaces the module is compiled against, for imported funs (Note
  ;; [Module forms]). funs: the callee of each own fun top, by
  ;; symbol. data: the conref of each con, own or imported, by symbol
  ;; (Note [Data]). runtime: the runtime's names, as a set. sigs: the
  ;; module's ccall signatures, static and dynamic, an ftable (Note
  ;; [Prims]). top: the top's e name. locals: the callee of each local
  ;; fun, by serial. sites: the site of each local thunk, by its
  ;; binder's serial. labels: the param reps of each join label, by
  ;; serial. clabels: the module's label literals, in K order (Note
  ;; [Label defines]). next-index: the K of the next site.
  ;; Serials are unique in a top (IR-S4).
  (define-record-type cg
    (fields unit module imports funs data runtime sigs clabels top locals sites labels
            (mutable next-index))
    (sealed #t))

  ;; A label literal (Note [Label defines]): the C name and whether it is
  ;; isdata.
  (define-record-type clabel
    (fields name data?)
    (sealed #t))

  ;; A ccall signature (Note [Prims]): the C label, the reps of the
  ;; kept args and of the result, and the safety, as foreign-call
  ;; takes them. The safety is a symbol, not core:safety: equality is
  ;; a plain eq?, and it goes into the datum as it is.
  (define-record-type fsig
    (fields label args res safety)
    (sealed #t))

  ;; A dynamic ccall signature (Note [Prims]): the reps of the kept
  ;; args after the address, of the result, and the safety, as
  ;; foreign-call-dynamic takes them.
  (define-record-type dsig
    (fields args res safety)
    (sealed #t))

  ;; The foreign signatures of a module, each list in K order (or
  ;; newest first while it is built): the static ccalls and the
  ;; dynamic ones.
  (define-record-type ftable
    (fields ccalls dynamics)
    (sealed #t))

  ;; A con, for codegen (Note [Data]). name: its e name. repr: the
  ;; iface's. slots: per flattened leaf, its field index, none for a
  ;; zero leaf. stricts: per leaf, #t if it is a strict field's only
  ;; atom; tuple and sum leaves are lazy (IR-N5). nfields: how many
  ;; fields are stored. tag: 0-based.
  (define-record-type coninfo
    (fields name repr slots stricts nfields tag)
    (sealed #t))

  ;; A data type: its e name, its decl kind, and its cons in tag order.
  (define-record-type datatype
    (fields name dkind cons)
    (sealed #t))

  ;; A con and its type.
  (define-record-type conref
    (fields con type)
    (sealed #t))

  ;; A lazy field binder of an enclosing acon alt (Note [Write-back]):
  ;; its serial, the code of the scrutinee, the con and the field.
  (define-record-type wb-entry
    (fields serial scrut con index)
    (sealed #t))

  ;; An acon alt's code, with its con.
  (define-record-type arm
    (fields con code)
    (sealed #t))

  ;; What the tail of an expr does with a lazy atom: return it, or
  ;; force it (an eval rhs). See Note [Thunks]. A record with two
  ;; constants, not a chr_type enum: it is local to codegen, so a
  ;; schema type isn't worth it.
  (define-record-type tail-mode
    (fields forcing?)
    (sealed #t))

  (define plain-tail (make-tail-mode #f))
  (define forcing-tail (make-tail-mode #t))

  ;;; Modules

  ;; The forms of the IR module m, a list of datums. imports: the
  ;; ifaces m is compiled against ((vhc backend imports)): the tycons
  ;; of the imported decls (imports-tycons) and the arities of
  ;; imported funs come from there.
  ;; runtime-names: the names (vhc runtime) exports (Note [Prims]).
  ;; See Note [Module forms].
  (define (module->forms m imports runtime-names)
    (let ([funs (make-eq-hashtable)]
          [data (make-eq-hashtable)]
          [runtime (make-eq-hashtable)]
          [sigs (module-sigs m)]
          [clabels (module-clabels m)]
          [own (map named->datatype (named-tycons (ir:module-decls m)))])
      (for-each (lambda (s) (hashtable-set! runtime s #t)) runtime-names)
      (for-each (lambda (t) (note-top-fun! funs t)) (ir:module-binds m))
      (for-each (lambda (d) (note-datatype! data d))
                (map named->datatype (imports-tycons imports)))
      (for-each (lambda (d) (note-datatype! data d)) own)
      (list `(import (vhc runtime))
            `(let-syntax ([%rtd ,rtd-macro])
               ,@(append (fold-right (lambda (d acc) (append (type-defines d) acc))
                                     '()
                                     own)
                         (string-defines m)
                         (foreign-defines m sigs)
                         (label-defines m clabels)
                         (top-defines m imports funs data runtime sigs clabels))))))

  ;; The transformer of %rtd (Note [Data]): (%rtd UID NAME N) is the
  ;; rtd of make-con-rtd, quoted. It runs while Chez expands the
  ;; module, in the compiler's process.
  (define rtd-macro
    `(lambda (x)
       (syntax-case x ()
         [(k uid name n)
          (datum->syntax (syntax k)
                         (list 'quote (make-con-rtd (syntax->datum (syntax uid))
                                                    (syntax->datum (syntax name))
                                                    (syntax->datum (syntax n)))))])))

  ;; Puts the callee of the top t in funs, if it is a fun.
  (define (note-top-fun! funs t)
    (match (ir:top-rhs t)
      [(ir:fun ps _ known?)
       (hashtable-set! funs (top-symbol (ir:var-name (ir:top-bndr t)))
                       (make-callee (map ir:var-rep ps) known?))]
      [(ir:thunk _) (void)]
      [(ir:con _ _) (void)]
      [(ir:pap _ _) (void)]
      [(ir:string _) (void)]))

  ;; The defines of the strings table of m, in order. It takes m, not
  ;; the table: an unquote of a param of no known type makes it a
  ;; datum (D149), and the table is bytevectors.
  (define (string-defines m)
    (define bvs (ir:module-strings m))
    (map (lambda (bv k)
           `(define ,(string-symbol (ir:module-unit m) (ir:module-module m) k)
              (string-literal-address
               (make-string-literal (quote ,bv)))))
         bvs
         (iota (length bvs))))

  ;; The variable of strings entry k.
  (define (string-sym g k) (string-symbol (cg-unit g) (cg-module g) k))

  ;; The defines of the tops of m (Note [Module forms]): the other tops
  ;; in module order, each after its code procedures, then the con
  ;; tops and their patches (Note [Static cons]), then the static
  ;; table inserts. Each top has its own env, filled before its code is
  ;; made.
  (define (top-defines m imports funs data runtime sigs clabels)
    (let* ([tops (ir:module-binds m)]
           [top-cg (lambda (t)
                     (make-cg (ir:module-unit m) (ir:module-module m) imports funs data
                              runtime
                              sigs clabels (ir:var-name (ir:top-bndr t))
                              (make-eqv-hashtable) (make-eqv-hashtable)
                              (make-eqv-hashtable) 0))])
      (append (fold-right (lambda (t acc)
                            (let ([g (top-cg t)])
                              (note-top-locals! g t)
                              (append (map (lambda (s) (code-define g s)) (top-sites g t))
                                      (cons (top->datum g t) acc))))
                          '()
                          (filter (lambda (t) (not (con-top? t))) tops))
              (con-top-defines top-cg (filter con-top? tops))
              (static-inserts m runtime)
              (export-registers m runtime))))

  (define (con-top? t) (ir:con? (ir:top-rhs t)))

  ;; Step 7 of Note [Module forms]: the spt-insert! of each static
  ;; entry of m, when runtime (a set of names) has spt-insert!.
  (define (static-inserts m runtime)
    (let ([unit (ir:module-unit m)]
          [mname (ir:module-module m)])
      (if (hashtable-contains? runtime 'spt-insert!)
          (map (lambda (s)
                 (let ([x (top-symbol (core:make-e unit mname (iface:static-top s)))])
                   `(spt-insert! ,(iface:static-k1 s) ,(iface:static-k2 s) ,x)))
               (static-entries unit mname
                               (map (lambda (t) (e-occ (ir:var-name (ir:top-bndr t))))
                                    (ir:module-binds m))))
          '())))

  ;; Step 8 of Note [Module forms]: the register-foreign-export! of
  ;; each foreign export of m, when runtime has it.
  (define (export-registers m runtime)
    (let ([unit (ir:module-unit m)]
          [mname (ir:module-module m)]
          [xs (ir:module-fexports m)])
      (if (hashtable-contains? runtime 'register-foreign-export!)
          (map (lambda (x k)
                 `(register-foreign-export! ,(export-slot-name unit mname k)
                                            ,(ir:fexport_entry-cname x)
                                            ,(export-signature x)
                                            ,(top-symbol
                                              (ir:var-name (ir:fexport_entry-bndr x)))))
               xs
               (iota (length xs)))
          '())))

  ;; The signature string of the foreign export x (Note [Module forms],
  ;; step 8).
  (define (export-signature x)
    (call-with-string-output-port
     (lambda (out)
       (put-string out (if (ir:fexport_entry-io x) "io" "pure"))
       (for-each (lambda (t) (put-string out " ") (put-string out (ctype-token t)))
                 (ir:fexport_entry-args x))
       (put-string out " > ")
       (let ([r (ir:fexport_entry-res x)])
         (put-string out (if r (ctype-token r) "void"))))))

  ;; The signature token of the C type t. A rep with no token is an
  ;; internal error (IR-M2 rejects it).
  (define (ctype-token t)
    (match t
      [(ir:c_bool) "bool"]
      [(ir:c_rep r)
       (or (rep-token r) (error 'ctype-token "export rep with no token" r))]))

  ;; The define of the top t, not a con.
  (define (top->datum g t)
    (let ([x (top-symbol (cg-top g))])
      (match (ir:top-rhs t)
        [(ir:fun ps body _)
         `(define ,x (lambda (,@(map binder-symbol ps))
                       ,(expr->datum g plain-tail '() body)))]
        [(ir:pap f as)
         (assert-no-top-labels as x)
         `(define ,x ,(pap->datum g f as))]
        [(ir:string k) `(define ,x ,(string-sym g k))]
        [(ir:thunk _) `(define ,x (make-thunk1 ,(thunk-code-symbol (cg-top g) 0) 0))]
        [(ir:con _ _) (error 'top->datum "con top among the other tops" (cg-top g))])))

  ;;; Static cons
  ;;; See Note [Static cons].

  ;; The defines of the con tops ts, in build order, then their
  ;; patches. top-cg gives the env of a top.
  (define (con-top-defines top-cg ts)
    (let* ([order (static-order top-cg ts)]
           [is (iota (length order))]
           [pos (make-eq-hashtable)])
      (for-each (lambda (t i) (hashtable-set! pos (top-sym t) i)) order is)
      (let ([defines (map (lambda (t i)
                            (match (ir:top-rhs t)
                              [(ir:con name as)
                               (assert-no-top-labels as (top-sym t))
                               `(define ,(top-sym t)
                                  ,(con->datum (top-cg t) name as (top-late pos i)))]
                              [(ir:fun _ _ _) (error 'con-top-defines "not a con" t)]
                              [(ir:thunk _) (error 'con-top-defines "not a con" t)]
                              [(ir:pap _ _) (error 'con-top-defines "not a con" t)]
                              [(ir:string _) (error 'con-top-defines "not a con" t)]))
                          order
                          is)]
            [patches (fold-right
                      (lambda (t i acc)
                        (match (ir:top-rhs t)
                          [(ir:con name as)
                           (append (con-patches (top-cg t) `,(top-sym t) name as
                                                (top-late pos i))
                                   acc)]
                          [(ir:fun _ _ _) acc]
                          [(ir:thunk _) acc]
                          [(ir:pap _ _) acc]
                          [(ir:string _) acc]))
                      '()
                      order
                      is)])
        (append defines patches))))

  ;; The symbol of the top t.
  (define (top-sym t) (top-symbol (ir:var-name (ir:top-bndr t))))

  ;; Raises when the atoms as of the con or pap top x hold a label: it
  ;; would be read at load (IR-G4, Note [Label defines]).
  (define (assert-no-top-labels as x)
    (for-each (lambda (a)
                (match a
                  [(ir:lit l)
                   (when (core:label? l)
                     (error 'assert-no-top-labels "label in a top con or pap" x))]
                  [else (void)]))
              as))

  ;; The late-atom? of the con top at position i of the build order:
  ;; does the atom name a con top at i or later? pos: the position of
  ;; each con top, by symbol.
  (define (top-late pos i)
    (lambda (a)
      (match a
        [(ir:use v)
         (match (ir:var-name v)
           [(core:e _ _ _)
            (let ([j (hashtable-lookup pos (var-symbol v))])
              (and j (>= j i)))]
           [(core:l _ _) #f])]
        [(ir:lit _) #f]
        [(ir:str _) #f]
        [(ir:void) #f])))

  ;; The con tops ts in build order: module order, but each one after
  ;; the con tops its strict fields name, depth first. IR-N5 rules out
  ;; a strict cycle; one is an internal error.
  (define (static-order top-cg ts)
    (let ([by-sym (make-eq-hashtable)]
          [open (make-eq-hashtable)]
          [done (make-eq-hashtable)])
      ;; acc with t and the tops it needs first, in reverse build order.
      (define (visit t acc)
        (let ([s (top-sym t)])
          (cond
            [(hashtable-contains? done s) acc]
            [(hashtable-contains? open s)
             (error 'static-order "static cycle through strict fields"
                    (ir:var-name (ir:top-bndr t)))]
            [else
             (hashtable-set! open s #t)
             (let ([acc (fold-left (lambda (acc u) (visit u acc))
                                   acc
                                   (strict-tops top-cg by-sym t))])
               (hashtable-set! done s #t)
               (cons t acc))])))
      (for-each (lambda (t) (hashtable-set! by-sym (top-sym t) t)) ts)
      (reverse (fold-left (lambda (acc t) (visit t acc)) '() ts))))

  ;; The con tops of by-sym that a stored strict field of the con top t
  ;; names, in field order.
  (define (strict-tops top-cg by-sym t)
    (match (ir:top-rhs t)
      [(ir:con name as)
       (let ([c (conref-con (lookup-conref (top-cg t) name))])
         (let loop ([slots (coninfo-slots c)] [stricts (coninfo-stricts c)] [as as])
           (cond
             [(null? slots) '()]
             [else
              (let ([u (and (car slots) (car stricts) (atom-top by-sym (car as)))]
                    [rest (loop (cdr slots) (cdr stricts) (cdr as))])
                (if u (cons u rest) rest))])))]
      [(ir:fun _ _ _) '()]
      [(ir:thunk _) '()]
      [(ir:pap _ _) '()]
      [(ir:string _) '()]))

  ;; The top of by-sym that the atom a names, or none.
  (define (atom-top by-sym a)
    (match a
      [(ir:use v)
       (match (ir:var-name v)
         [(core:e _ _ _) (hashtable-lookup by-sym (var-symbol v))]
         [(core:l _ _) none])]
      [(ir:lit _) none]
      [(ir:str _) none]
      [(ir:void) none]))

  ;;; Data
  ;;; See Note [Data].

  ;; The datatype of p, a tycon with its decl's e name (named-tycons).
  (define (named->datatype p)
    (let ([name (fst p)]
          [t (snd p)])
      (match name
        [(core:e unit module _)
         (make-datatype name (iface:tycon-dkind t)
                        (map (lambda (d) (dcon->coninfo unit module d))
                             (iface:tycon-cons t)))]
        [(core:l _ _) (error 'named->datatype "tycon with an l name" name)])))

  ;; The coninfo of the dcon d of a type of unit and module: a con
  ;; lives in its type's module.
  (define (dcon->coninfo unit module d)
    (let* ([leaves (fold-right (lambda (f acc)
                                 (let ([reps (flat-reps (iface:cfield-rep f))])
                                   (pair (append reps (fst acc))
                                         (append (make-list (length reps)
                                                            (strict-leaves?
                                                             (iface:cfield-strict f)
                                                             (iface:cfield-rep f)))
                                                 (snd acc)))))
                               (pair '() '())
                               (iface:dcon-fields d))]
           [slots (leaf-slots (fst leaves))])
      (make-coninfo (core:make-e unit module (iface:dcon-occ d)) (iface:dcon-repr d) slots
                    (snd leaves) (length (filter some? slots)) (- (iface:dcon-tag d) 1))))

  ;; Puts the cons of the datatype d in data, by symbol.
  (define (note-datatype! data d)
    (for-each (lambda (c)
                (hashtable-set! data (top-symbol (coninfo-name c)) (make-conref c d)))
              (datatype-cons d)))

  ;; The conref of the con name.
  (define (lookup-conref g name)
    (or (hashtable-lookup (cg-data g) (top-symbol name))
        (error 'lookup-conref "no con" name)))

  (define (record-con? c) (iface:record? (coninfo-repr c)))

  (define (tag-con? c) (iface:tag? (coninfo-repr c)))

  ;; (%rtd UID NAME N): the rtd of the record con c.
  (define (rtd-form c)
    (match (coninfo-repr c)
      [(iface:record uid)
       `(%rtd ,uid ,(rtd-symbol (coninfo-name c)) ,(coninfo-nfields c))]
      [(iface:tag) (error 'rtd-form "not a record con" (coninfo-name c))]
      [(iface:box) (error 'rtd-form "not a record con" (coninfo-name c))]
      [(iface:pair) (error 'rtd-form "not a record con" (coninfo-name c))]
      [(iface:nil) (error 'rtd-form "not a record con" (coninfo-name c))]
      [(iface:erased) (error 'rtd-form "not a record con" (coninfo-name c))]))

  ;; The defines of the own type d: an rtd per record con, then its tag
  ;; table, if it needs one.
  (define (type-defines d)
    (let ([recs (filter record-con? (datatype-cons d))])
      (append (map (lambda (c) `(define ,(rtd-symbol (coninfo-name c)) ,(rtd-form c)))
                   recs)
              (if (and (iface:data? (datatype-dkind d)) (pair? recs))
                  (list `(register-tag-table! ',(top-symbol (datatype-name d))
                                              (list ,@(map tag-entry (datatype-cons d)))))
                  '()))))

  ;; The (KEY . TAG) of the con c in its type's tag table.
  (define (tag-entry c)
    (match (coninfo-repr c)
      [(iface:tag) `(cons ,(coninfo-tag c) ,(coninfo-tag c))]
      [(iface:record _) `(cons ,(rtd-form c) ,(coninfo-tag c))]
      [(iface:box) (error 'tag-entry "box con in a tag table" (coninfo-name c))]
      [(iface:pair) (error 'tag-entry "list con in a tag table" (coninfo-name c))]
      [(iface:nil) (error 'tag-entry "list con in a tag table" (coninfo-name c))]
      [(iface:erased) (error 'tag-entry "erased con in a tag table" (coninfo-name c))]))

  ;; The atoms of as (one per leaf of c) that c stores, in field order.
  (define (stored c as)
    (fold-right (lambda (slot a acc) (if slot (cons a acc) acc))
                '()
                (coninfo-slots c)
                as))

  ;; The code of reading field j of s, a value of the con c.
  (define (field-read c j s)
    (match (coninfo-repr c)
      [(iface:record _) `((record-accessor ,(rtd-form c) ,j) ,s)]
      [(iface:pair) (if (= j 0) `(car ,s) `(cdr ,s))]
      [(iface:tag) (error 'field-read "con with no fields" (coninfo-name c))]
      [(iface:box) (error 'field-read "box con" (coninfo-name c))]
      [(iface:nil) (error 'field-read "con with no fields" (coninfo-name c))]
      [(iface:erased) (error 'field-read "erased con" (coninfo-name c))]))

  ;; The code of storing v in field j of s, a value of the con c.
  (define (field-store c j s v)
    (match (coninfo-repr c)
      [(iface:record _) `((record-mutator ,(rtd-form c) ,j) ,s ,v)]
      [(iface:pair) (if (= j 0) `(set-car! ,s ,v) `(set-cdr! ,s ,v))]
      [(iface:tag) (error 'field-store "con with no fields" (coninfo-name c))]
      [(iface:box) (error 'field-store "box con" (coninfo-name c))]
      [(iface:nil) (error 'field-store "con with no fields" (coninfo-name c))]
      [(iface:erased) (error 'field-store "erased con" (coninfo-name c))]))

  ;; The code of con name as, by its repr (Note [Data]). An atom that
  ;; is late-atom? gets 0, for a patch (Note [Recursive groups], Note
  ;; [Static cons]).
  (define (con->datum g name as late-atom?)
    (let* ([c (conref-con (lookup-conref g name))]
           [args (map (lambda (a) (if (late-atom? a) `0 (atom->datum g a)))
                      (stored c as))])
      (match (coninfo-repr c)
        [(iface:tag) `,(coninfo-tag c)]
        [(iface:record _) `((record-constructor ,(rtd-form c)) ,@args)]
        [(iface:box) (car args)]
        [(iface:pair) `(cons ,@args)]
        [(iface:nil) `'()]
        [(iface:erased) (error 'con->datum "erased con" name)])))

  ;; The late-atom? of a local con: does the atom name a local whose
  ;; serial is late?
  (define (local-late late?)
    (lambda (a)
      (match a
        [(ir:use v)
         (match (ir:var-name v)
           [(core:l _ serial) (late? serial)]
           [(core:e _ _ _) #f])]
        [(ir:lit _) #f]
        [(ir:str _) #f]
        [(ir:void) #f])))

  ;; The patches of the con x = con name as, x the con's variable as a
  ;; datum: a store per late-atom? field, in field order.
  (define (con-patches g x name as late-atom?)
    (let ([c (conref-con (lookup-conref g name))])
      (fold-right (lambda (slot a acc)
                    (if (and slot (late-atom? a))
                        (cons (field-store c slot x (atom->datum g a)) acc)
                        acc))
                  '()
                  (coninfo-slots c)
                  as)))

  ;;; The tables of a top
  ;;; Filled by a walk before the code of a top is made, so making the
  ;;; code changes nothing (it runs inside map). The walk goes in IR
  ;;; field order, so the sites get their K in pre-order (Note
  ;;; [Thunks]).

  (define (note-top-locals! g t)
    (match (ir:top-rhs t)
      [(ir:fun _ body _) (note-locals! g body)]
      [(ir:thunk body)
       (next-index! g)                  ; %t0 is the CAF's own code
       (note-locals! g body)]
      [(ir:con _ _) (void)]
      [(ir:pap _ _) (void)]
      [(ir:string _) (void)]))

  ;; Puts every local fun, thunk and join label bound in e into the
  ;; tables.
  (define (note-locals! g e)
    (match e
      [(ir:atom _) (void)]
      [(ir:call _ _) (void)]
      [(ir:apply _ _) (void)]
      [(ir:prim _ _ _ _) (void)]
      [(ir:let x rhs body)
       (note-rhs-locals! g x rhs)
       (note-locals! g body)]
      [(ir:letrec bs body)
       (for-each (lambda (b) (note-rhs-locals! g (ir:bind-bndr b) (ir:bind-rhs b))) bs)
       (note-locals! g body)]
      [(ir:eval _ rhs body)
       (note-locals! g rhs)
       (note-locals! g body)]
      [(ir:case _ alts)
       (for-each (lambda (a) (note-locals! g (ir:alt-rhs a))) alts)]
      [(ir:join l ps rhs body)
       (note-label! g l ps)
       (note-locals! g rhs)
       (note-locals! g body)]
      [(ir:joinrec jbs body)
       (for-each (lambda (j)
                   (note-label! g (ir:jbind-label j) (ir:jbind-params j))
                   (note-locals! g (ir:jbind-rhs j)))
                 jbs)
       (note-locals! g body)]
      [(ir:jump _ _) (void)]
      [(ir:values _) (void)]
      [(ir:let-values _ rhs body)
       (note-locals! g rhs)
       (note-locals! g body)]))

  (define (note-rhs-locals! g x rhs)
    (match rhs
      [(ir:fun ps body known?)
       (hashtable-set! (cg-locals g) (binder-serial x)
                       (make-callee (map ir:var-rep ps) known?))
       (note-locals! g body)]
      [(ir:thunk body)
       (let ([k (next-index! g)])
         (hashtable-set! (cg-sites g) (binder-serial x)
                         (make-site k (free-vars body) body)))
       (note-locals! g body)]
      [(ir:con _ _) (void)]
      [(ir:pap _ _) (void)]
      [(ir:string _) (void)]))

  ;; Puts the param reps of the label l in the labels table.
  (define (note-label! g l ps)
    (hashtable-set! (cg-labels g) (label-serial l) (map ir:var-rep ps)))

  ;; The serial of a label: always an l name.
  (define (label-serial l)
    (match l
      [(core:l _ serial) serial]
      [(core:e _ _ _) (error 'label-serial "label with an e name" l)]))

  ;; The K of the next site of g's top; counts up.
  (define (next-index! g)
    (let ([k (cg-next-index g)])
      (cg-next-index-set! g (+ k 1))
      k))

  ;; The sites of the top t, in K order. A CAF's own site comes first.
  (define (top-sites g t)
    (let ([locals (list-sort (lambda (a b) (< (site-index a) (site-index b)))
                             (vector->list (hashtable-values (cg-sites g))))])
      (match (ir:top-rhs t)
        [(ir:thunk body) (cons (caf-site g body) locals)]
        [(ir:fun _ _ _) locals]
        [(ir:con _ _) locals]
        [(ir:pap _ _) locals]
        [(ir:string _) locals])))

  ;; The site of a CAF with this body: %t0, no free vars.
  (define (caf-site g body)
    (let ([fvs (free-vars body)])
      (unless (null? fvs)
        (error 'caf-site "a CAF with free vars" (cg-top g) (map ir:var-name fvs)))
      (make-site 0 fvs body)))

  ;; The site of the local thunk bound to x.
  (define (thunk-site g x)
    (or (hashtable-lookup (cg-sites g) (binder-serial x))
        (error 'thunk-site "no site for a thunk" (ir:var-name x))))

  ;;; Free vars
  ;;; See Note [Thunks]. Serials are unique in a top (IR-S4), so the
  ;;; free vars of e are the ones it uses minus the ones it binds.

  ;; The free vars of e, by serial.
  (define (free-vars e)
    (let ([used (make-eqv-hashtable)]
          [bound (make-eqv-hashtable)])
      (note-expr-vars! used bound e)
      (list-sort (lambda (a b) (< (binder-serial a) (binder-serial b)))
                 (filter (lambda (v) (not (hashtable-contains? bound (binder-serial v))))
                         (vector->list (hashtable-values used))))))

  ;; Puts the slot vars that e uses in used, and the vars it binds in
  ;; bound.
  (define (note-expr-vars! used bound e)
    (define (atoms! as) (for-each (lambda (a) (note-atom-var! used a)) as))
    (define (binders! vs) (for-each (lambda (v) (note-bound! bound v)) vs))
    (define (expr! e) (note-expr-vars! used bound e))
    (match e
      [(ir:atom a) (note-atom-var! used a)]
      [(ir:call f as) (note-use! used f) (atoms! as)]
      [(ir:apply f as) (note-use! used f) (atoms! as)]
      [(ir:prim _ as _ _) (atoms! as)]
      [(ir:let x rhs body)
       (note-bound! bound x)
       (note-rhs-vars! used bound rhs)
       (expr! body)]
      [(ir:letrec bs body)
       (binders! (map ir:bind-bndr bs))
       (for-each (lambda (b) (note-rhs-vars! used bound (ir:bind-rhs b))) bs)
       (expr! body)]
      [(ir:eval x rhs body)
       (note-bound! bound x)
       (expr! rhs)
       (expr! body)]
      [(ir:case scrut alts)
       (note-atom-var! used scrut)
       (for-each (lambda (a)
                   (binders! (ir:alt-bndrs a))
                   (expr! (ir:alt-rhs a)))
                 alts)]
      [(ir:join _ ps rhs body)
       (binders! ps)
       (expr! rhs)
       (expr! body)]
      [(ir:joinrec jbs body)
       (for-each (lambda (j)
                   (binders! (ir:jbind-params j))
                   (expr! (ir:jbind-rhs j)))
                 jbs)
       (expr! body)]
      [(ir:jump _ as) (atoms! as)]
      [(ir:values as) (atoms! as)]
      [(ir:let-values xs rhs body)
       (binders! xs)
       (expr! rhs)
       (expr! body)]))

  (define (note-rhs-vars! used bound rhs)
    (match rhs
      [(ir:fun ps body _)
       (for-each (lambda (v) (note-bound! bound v)) ps)
       (note-expr-vars! used bound body)]
      [(ir:thunk body) (note-expr-vars! used bound body)]
      [(ir:con _ as) (for-each (lambda (a) (note-atom-var! used a)) as)]
      [(ir:pap f as)
       (note-use! used f)
       (for-each (lambda (a) (note-atom-var! used a)) as)]
      [(ir:string _) (void)]))

  (define (note-atom-var! used a)
    (match a
      [(ir:use v) (note-use! used v)]
      [(ir:lit _) (void)]
      [(ir:str _) (void)]
      [(ir:void) (void)]))

  ;; Notes a use of v, if v can be a slot: a local of non-zero rep.
  (define (note-use! used v)
    (match (ir:var-name v)
      [(core:l _ serial)
       (unless (core:zero? (ir:var-rep v))
         (hashtable-set! used serial v))]
      [(core:e _ _ _) (void)]))

  (define (note-bound! bound v)
    (hashtable-set! bound (binder-serial v) #t))

  ;;; Names

  ;; The symbol of the var v.
  (define (var-symbol v)
    (let ([name (ir:var-name v)])
      (match name
        [(core:e _ _ _) (top-symbol name)]
        [(core:l _ _) (local-symbol name)])))

  ;; The symbol of a param or a local binder: always an l name.
  (define (binder-symbol v) (local-symbol (ir:var-name v)))

  ;; The serial of a param or a local binder.
  (define (binder-serial v)
    (match (ir:var-name v)
      [(core:l _ serial) serial]
      [(core:e _ _ _) (error 'binder-serial "local binder with an e name" v)]))

  ;;; Functions and calls

  ;; The elements of xs (params or args, one per param of c) that c
  ;; keeps. See Note [Dummies].
  (define (kept c xs)
    (fold-right (lambda (keep? x acc) (if keep? (cons x acc) acc)) '() (keep-flags c) xs))

  ;; One flag per param of c: is it kept?
  (define (keep-flags c)
    (let* ([reps (callee-reps c)]
           [nonzero (map (lambda (r) (not (core:zero? r))) reps)])
      (cond
        [(not (callee-known? c)) (map (lambda (r) #t) reps)]
        [(exists (lambda (k) k) nonzero) nonzero]
        [else (cons #t (map (lambda (r) #f) (cdr reps)))])))

  ;; The callee of the fun var f: a local by serial, an own top, or an
  ;; imported fun N (Note [Module forms]). An imported one has N
  ;; params, all kept: known? is #f, so their reps are never read
  ;; (lifted stands in).
  (define (lookup-callee g f)
    (let* ([name (ir:var-name f)]
           [c (match name
                [(core:l _ serial) (hashtable-lookup (cg-locals g) serial)]
                [(core:e _ _ _) (hashtable-lookup (cg-funs g) (top-symbol name))])])
      (or c
          (match name
            [(core:e unit module _)
             (let ([n (and (not (and (string=? unit (cg-unit g))
                                     (string=? module (cg-module g))))
                           (imports-fun-arity (cg-imports g) name))])
               (if n
                   (make-callee (make-list n core:lifted) #f)
                   (error 'lookup-callee "no known fun" name)))]
            [(core:l _ _) (error 'lookup-callee "no known fun" name)]))))

  (define (atoms->datums g as) (map (lambda (a) (atom->datum g a)) as))

  ;; (F A …): a call of a known fun with its kept args.
  (define (call->datum g f as)
    `(,(var-symbol f) ,@(atoms->datums g (kept (lookup-callee g f) as))))

  ;; (applyN F A …) for 1 to 4 args, else (apply-fn F A …) (§8.5).
  (define (apply->datum g f as)
    (let ([fn (var-symbol f)]
          [args (atoms->datums g as)])
      (case (length as)
        [(1) `(apply1 ,fn ,@args)]
        [(2) `(apply2 ,fn ,@args)]
        [(3) `(apply3 ,fn ,@args)]
        [(4) `(apply4 ,fn ,@args)]
        [else `(apply-fn ,fn ,@args)])))

  ;; A pap of the known fun f with the args as: a lambda that takes the
  ;; rest. f is never known_calls (IR-C6), so it keeps all its params.
  ;; The lambda's params are codegen temporaries %v1 … (Note [Mangled
  ;; names] in (vhc backend names)). The args are atoms of the outer
  ;; scope, so they never name one.
  (define (pap->datum g f as)
    (let* ([c (lookup-callee g f)]
           [n (- (length (callee-reps c)) (length as))]
           [vs (map temp-symbol (iota n))])
      `(lambda (,@vs) (,(var-symbol f) ,@(atoms->datums g as) ,@vs))))

  ;; The codegen temporary %vK, for i = K - 1.
  (define (temp-symbol i)
    (string->symbol (string-append "%v" (number->string (+ i 1)))))

  ;;; Thunks
  ;;; See Note [Thunks] and Note [Recursive groups].

  ;; The allocation of the thunk of site s. A slot whose var's serial
  ;; is late? gets 0, for a patch.
  (define (thunk-alloc g s late?)
    (let* ([code (thunk-code-symbol (cg-top g) (site-index s))]
           [fvs (site-fvs s)]
           [args (map (lambda (v) (if (late? (binder-serial v)) `0 `,(binder-symbol v)))
                      fvs)])
      (cond
        [(null? fvs) `(make-thunk1 ,code 0)]
        [(<= (length fvs) 8) `(,(thunk-name "make-thunk" (length fvs) "") ,code ,@args)]
        [else `(make-thunkv ,code ,(car args) (vector ,@(cdr args)))])))

  ;; The runtime name PREFIX N SUFFIX, e.g. thunk3-s2-set!.
  (define (thunk-name prefix n suffix)
    (string->symbol (string-append prefix (number->string n) suffix)))

  ;; The accessor of slot j (2 to n) of a thunkN.
  (define (slot-ref n j) (thunk-name "thunk" n (string-append "-s" (number->string j))))

  ;; The mutator of slot j (2 to n) of a thunkN.
  (define (slot-set n j)
    (thunk-name "thunk" n (string-append "-s" (number->string j) "-set!")))

  ;; The code of storing v in slot j (from 1) of the thunk t, which has
  ;; n slots.
  (define (slot-store n j t v)
    (cond
      [(= j 1) `(thunk-s1-set! ,t ,v)]
      [(<= n 8) `(,(slot-set n j) ,t ,v)]
      [else `(vector-set! (thunkv-fvs ,t) ,(- j 2) ,v)]))

  ;; The define of the code procedure of site s.
  (define (code-define g s)
    (let* ([fvs (site-fvs s)]
           [n (length fvs)]
           [body (expr->datum g plain-tail '() (site-body s))]
           [rest (if (null? fvs) '() (cdr fvs))]
           [js (map (lambda (i) (+ i 2)) (iota (length rest)))])
      `(define ,(thunk-code-symbol (cg-top g) (site-index s))
         ,(cond
            [(= n 0) `(lambda (%t %n) ,body)]
            [(= n 1) `(lambda (%t ,(binder-symbol (car fvs))) ,body)]
            [(<= n 8)
             `(lambda (%t ,(binder-symbol (car fvs)))
                (let (,@(map (lambda (v j) `[,(binder-symbol v) (,(slot-ref n j) %t)])
                             rest js))
                  ,@(map (lambda (j) `(,(slot-set n j) %t 0)) js)
                  ,body))]
            [else
             `(lambda (%t ,(binder-symbol (car fvs)))
                (let ([%s (thunkv-fvs %t)])
                  (thunkv-fvs-set! %t 0)
                  (let (,@(map (lambda (v j)
                                 `[,(binder-symbol v) (vector-ref %s ,(- j 2))])
                               rest js))
                    ,body)))]))))

  ;; The patches of the thunk t of site s: a store per late? slot, in
  ;; slot order.
  (define (thunk-patches s t late?)
    (let ([n (length (site-fvs s))])
      (fold-right (lambda (v j acc)
                    (if (late? (binder-serial v))
                        (cons (slot-store n j t `,(binder-symbol v)) acc)
                        acc))
                  '()
                  (site-fvs s)
                  (map (lambda (i) (+ i 1)) (iota n)))))

  ;; No slot is late: the thunk of a let.
  (define (never-late? serial) #f)

  ;; The forced value of the lifted var v (Note [Thunks]). The one
  ;; place a force is made. A field binder in wb is written back (Note
  ;; [Write-back]).
  (define (force-datum wb v)
    (let ([b (var-symbol v)]
          [w (wb-lookup wb v)])
      (if w
          `(if (thunk? ,b)
               (let ([%w (force-thunk ,b)])
                 ,(field-store (wb-entry-con w) (wb-entry-index w) (wb-entry-scrut w) `%w)
                 %w)
               ,b)
          `(whnf ,b))))

  ;; The entry of the var v in wb, or none.
  (define (wb-lookup wb v)
    (match (ir:var-name v)
      [(core:l _ serial) (find (lambda (w) (= (wb-entry-serial w) serial)) wb)]
      [(core:e _ _ _) none]))

  ;;; Atoms

  ;; The code of the atom a. A zero-width var is 0 (Note [Dummies]).
  (define (atom->datum g a)
    (match a
      [(ir:use v) (if (core:zero? (ir:var-rep v)) `0 `,(var-symbol v))]
      [(ir:lit (core:label name fod))
       `(,(clabel-sym g (make-clabel name (core:isdata? fod))))]
      [(ir:lit l) (literal->datum l)]
      [(ir:str k) `,(string-sym g k)]
      [(ir:void) `0]))

  ;; Does the var v name a value that may be a thunk?
  (define (lazy-var? v)
    (and (core:lifted? (ir:var-rep v)) (not (ir:var-evaluated v))))

  ;; The code of the atom a in tail position. wb: Note [Write-back].
  (define (tail-atom->datum g tail wb a)
    (match a
      [(ir:use v)
       (if (and (tail-mode-forcing? tail) (lazy-var? v))
           (force-datum wb v)
           (atom->datum g a))]
      [(ir:lit _) (atom->datum g a)]
      [(ir:str _) (atom->datum g a)]
      [(ir:void) (atom->datum g a)]))

  ;;; Expressions

  ;; The code of the expr e, with tail what its tail does. wb: the
  ;; field binders to write back (Note [Write-back]).
  (define (expr->datum g tail wb e)
    (match e
      [(ir:atom a) (tail-atom->datum g tail wb a)]
      [(ir:call f as) (call->datum g f as)]
      [(ir:apply f as) (apply->datum g f as)]
      [(ir:prim op as _ _) (prim->datum g op as)]
      [(ir:let x rhs body)
       `(let ([,(binder-symbol x) ,(local-rhs->datum g x rhs)])
          ,(expr->datum g tail wb body))]
      [(ir:letrec bs body) (letrec->datum g tail wb bs body)]
      [(ir:eval x rhs body) (eval->datum g tail wb x rhs body)]
      [(ir:case scrut alts) (case->datum g tail wb scrut alts)]
      [(ir:join l ps rhs body)
       `(let ([,(local-symbol l) ,(join-lambda g tail wb ps rhs)])
          ,(expr->datum g tail wb body))]
      [(ir:joinrec jbs body)
       `(letrec (,@(map (lambda (j) (jbind-clause g tail wb j)) jbs))
          ,(expr->datum g tail wb body))]
      [(ir:jump l as) `(,(local-symbol l) ,@(atoms->datums g (label-args g l as)))]
      [(ir:values as) (values->datum g as)]
      [(ir:let-values xs rhs body) (let-values->datum g tail wb xs rhs body)]))

  ;;; Joins and values
  ;;; See Note [Joins and values].

  ;; The lambda of a join: its non-zero params, and rhs with the
  ;; join's tail and wb.
  (define (join-lambda g tail wb ps rhs)
    `(lambda (,@(map binder-symbol (filter nonzero-var? ps)))
       ,(expr->datum g tail wb rhs)))

  ;; The [L LAMBDA] clause of the joinrec bind j.
  (define (jbind-clause g tail wb j)
    `[,(local-symbol (ir:jbind-label j))
      ,(join-lambda g tail wb (ir:jbind-params j) (ir:jbind-rhs j))])

  (define (nonzero-var? v) (not (core:zero? (ir:var-rep v))))

  ;; The args of a jump to l that its lambda takes: by the label's
  ;; param reps, not the atoms'.
  (define (label-args g l as)
    (let ([reps (or (hashtable-lookup (cg-labels g) (label-serial l))
                    (error 'label-args "no label" l))])
      (fold-right (lambda (rep a acc) (if (core:zero? rep) acc (cons a acc)))
                  '()
                  reps
                  as)))

  ;; Is the atom a a zero leaf: void, or a use of a zero var?
  (define (zero-atom? a)
    (match a
      [(ir:use v) (core:zero? (ir:var-rep v))]
      [(ir:lit _) #f]
      [(ir:str _) #f]
      [(ir:void) #t]))

  ;; values: the non-zero atoms. None is one value, 0; one is the
  ;; plain value.
  (define (values->datum g as)
    (let ([ds (atoms->datums g (filter (lambda (a) (not (zero-atom? a))) as))])
      (cond
        [(null? ds) `0]
        [(null? (cdr ds)) (car ds)]
        [else `(values ,@ds)])))

  ;; let-values xs = rhs in body: binds the non-zero binders. The rhs
  ;; has a plain tail and keeps wb.
  (define (let-values->datum g tail wb xs rhs body)
    (let ([nz (map binder-symbol (filter nonzero-var? xs))]
          [r (expr->datum g plain-tail wb rhs)]
          [b (expr->datum g tail wb body)])
      (cond
        [(null? nz) `(let ([%u ,r]) ,b)]
        [(null? (cdr nz)) `(let ([,(car nz) ,r]) ,b)]
        [else `(let-values ([(,@nz) ,r]) ,b)])))

  ;;; Prims
  ;;; See Note [Prims].

  ;; The code of a prim: a primop, a ccall or a primcall.
  (define (prim->datum g op as)
    (match op
      [(ir:primop occ) (primop->datum g occ as)]
      [(ir:foreign conv safety target args res)
       (let ([kept-as (atoms->datums g (foreign-args args as))])
         (match conv
           [(core:ccall)
            (match target
              [(core:static _ _)
               `(,(sig-symbol g (ccall-sig target args res safety)) ,@kept-as)]
              [(core:dynamic)
               `(,(dsig-symbol g (dynamic-sig args res safety)) ,@kept-as)])]
           [(core:primcall)
            (let* ([label (static-label target)]
                   [sym (rts-symbol label)])
              (if (runtime-name? g sym)
                  `(,sym ,@kept-as)
                  (stub "unsupported primcall " label)))]
           [(core:capi) (error 'prim->datum "can't happen: a capi conv" target)]))]))

  ;; A primop call: the runtime procedure, with the args whose table
  ;; rep is not zero (Note [Dummies]), or a stub.
  (define (primop->datum g occ as)
    (let* ([p (or (lookup-primop occ)
                  (error 'primop->datum "primop not in the table" occ))]
           [sym (primop-symbol occ)]
           [kept-as (fold-right (lambda (prep a acc)
                                  (if (zero-prep? prep) acc (cons a acc)))
                                '()
                                (p:primop-args p)
                                as)])
      (if (runtime-name? g sym)
          `(,sym ,@(atoms->datums g kept-as))
          (stub "unsupported primop " occ))))

  ;; Does the runtime export sym?
  (define (runtime-name? g sym) (hashtable-contains? (cg-runtime g) sym))

  ;; The code of a stub: raises "WHAT NAME" when it runs.
  (define (stub what name) `(error 'vhc ,(string-append what name)))

  ;; The atoms of as that a foreign op with arg reps args keeps: the
  ;; ones whose flat leaf is not zero.
  (define (foreign-args args as)
    (fold-right (lambda (rep a acc) (if (core:zero? rep) acc (cons a acc)))
                '()
                (flat-args args)
                as))

  ;; The flat reps of a foreign op's args, as IR-P4 counts them.
  (define (flat-args args)
    (fold-right (lambda (r acc) (append (flat-reps r) acc)) '() args))

  ;; The label of a static target. A dynamic one can't get here: a
  ;; dynamic ccall goes to dynamic-sig, and IR-P4 rejects any other.
  (define (static-label target)
    (match target
      [(core:static label _) label]
      [(core:dynamic) (error 'static-label "dynamic foreign target")]))

  ;; The signature of a dynamic ccall. Raises as ccall-sig, and when
  ;; the first kept arg is not addr.
  (define (dynamic-sig args res safety)
    (let ([reps (kept-reps args)])
      (unless (and (pair? reps) (eq? (car reps) 'addr))
        (error 'dynamic-sig "the first arg of a dynamic ccall is not addr" reps))
      (make-dsig (cdr reps) (foreign-result res) (safety-symbol safety))))

  ;; The signature of a ccall. Raises on a lifted arg or result, an
  ;; unlifted result, or two non-zero results: foreign-call would
  ;; reject them at load.
  (define (ccall-sig target args res safety)
    (make-fsig (static-label target)
               (kept-reps args)
               (foreign-result res)
               (safety-symbol safety)))

  ;; foreign-call's reps of the kept args of a foreign op with arg reps
  ;; args: the non-zero flat leaves.
  (define (kept-reps args)
    (map foreign-rep-symbol (filter (lambda (r) (not (core:zero? r)))
                                    (flat-args args))))

  ;; foreign-call's name of a safety.
  (define (safety-symbol safety)
    (match safety
      [(core:unsafe) 'unsafe]
      [(core:safe) 'safe]
      [(core:interruptible) 'interruptible]))

  ;; foreign-call's name of the non-zero rep r of a foreign arg.
  (define (foreign-rep-symbol r)
    (match r
      [(core:int) 'int]
      [(core:int8) 'int8]
      [(core:int16) 'int16]
      [(core:int32) 'int32]
      [(core:int64) 'int64]
      [(core:word) 'word]
      [(core:word8) 'word8]
      [(core:word16) 'word16]
      [(core:word32) 'word32]
      [(core:word64) 'word64]
      [(core:addr) 'addr]
      [(core:float) 'float]
      [(core:double) 'double]
      [(core:unlifted) 'unlifted]
      [(core:lifted) (error 'foreign-rep-symbol "lifted foreign arg or result")]
      ;; Can't happen: the callers drop zero reps and pass flat reps.
      [(core:zero) (error 'foreign-rep-symbol "can't happen: a zero rep")]
      [(core:tuple _) (error 'foreign-rep-symbol "can't happen: a tuple rep" r)]
      [(core:sum _) (error 'foreign-rep-symbol "can't happen: a sum rep" r)]))

  ;; foreign-call's result rep of a foreign op with result rep res:
  ;; void, or its one non-zero leaf.
  (define (foreign-result res)
    (let ([nz (filter (lambda (r) (not (core:zero? r))) (flat-reps res))])
      (cond
        [(null? nz) 'void]
        [(pair? (cdr nz)) (error 'foreign-result "two non-zero foreign results" res)]
        [(core:unlifted? (car nz)) (error 'foreign-result "unlifted foreign result")]
        [else (foreign-rep-symbol (car nz))])))

  (define (same-sig? a b)
    (and (string=? (fsig-label a) (fsig-label b))
         (eq? (fsig-res a) (fsig-res b))
         (eq? (fsig-safety a) (fsig-safety b))
         (= (length (fsig-args a)) (length (fsig-args b)))
         (for-all eq? (fsig-args a) (fsig-args b))))

  ;; Are the dynamic signatures a and b the same: the same result,
  ;; safety and arg reps?
  (define (same-dsig? a b)
    (and (eq? (dsig-res a) (dsig-res b))
         (eq? (dsig-safety a) (dsig-safety b))
         (= (length (dsig-args a)) (length (dsig-args b)))
         (for-all eq? (dsig-args a) (dsig-args b))))

  ;; The K of the dynamic signature d in ds, or none.
  (define (dsig-index ds d)
    (let loop ([ds ds] [k 0])
      (cond
        [(null? ds) none]
        [(same-dsig? (car ds) d) (some k)]
        [else (loop (cdr ds) (+ k 1))])))

  ;; The variable U:M.%dK of the dynamic signature d.
  (define (dsig-symbol g d)
    (dynamic-symbol (cg-unit g) (cg-module g)
                    (or (dsig-index (ftable-dynamics (cg-sigs g)) d)
                        (error 'dsig-symbol "dynamic ccall signature not in the module"
                               `(,@(dsig-args d) > ,(dsig-res d) ,(dsig-safety d))))))

  ;; The K of the signature f in sigs, or none. A linear search is
  ;; fine: sigs has one entry per distinct ccall signature.
  (define (sig-index sigs f)
    (let loop ([sigs sigs] [k 0])
      (cond
        [(null? sigs) none]
        [(same-sig? (car sigs) f) (some k)]
        [else (loop (cdr sigs) (+ k 1))])))

  ;; The variable U:M.%fK of the signature f.
  (define (sig-symbol g f)
    (foreign-symbol (cg-unit g) (cg-module g)
                    (or (sig-index (ftable-ccalls (cg-sigs g)) f)
                        (error 'sig-symbol "ccall signature not in the module"
                               (fsig-label f)))))

  ;; The defines of the ccall signatures of m, in K order: the static
  ;; ones (item 3), then the dynamic ones (item 3a).
  (define (foreign-defines m sigs)
    (let ([fs (ftable-ccalls sigs)]
          [ds (ftable-dynamics sigs)])
      (append
       (map (lambda (f k)
              `(define ,(foreign-symbol (ir:module-unit m) (ir:module-module m) k)
                 (foreign-call ,(fsig-label f) '(,@(fsig-args f)) ',(fsig-res f)
                               ',(fsig-safety f))))
            fs
            (iota (length fs)))
       (map (lambda (d k)
              `(define ,(dynamic-symbol (ir:module-unit m) (ir:module-module m) k)
                 (foreign-call-dynamic '(,@(dsig-args d)) ',(dsig-res d)
                                       ',(dsig-safety d))))
            ds
            (iota (length ds))))))

  ;; The distinct ccall signatures of m, static and dynamic, in
  ;; first-use order: tops in module order, IR field order in a top.
  (define (module-sigs m)
    (let ([t (fold-left (lambda (acc t) (rhs-sigs (ir:top-rhs t) acc))
                        (make-ftable '() '())
                        (ir:module-binds m))])
      (make-ftable (reverse (ftable-ccalls t)) (reverse (ftable-dynamics t)))))

  ;; acc, newest first, with the new signatures of rhs.
  (define (rhs-sigs rhs acc)
    (match rhs
      [(ir:fun _ body _) (expr-sigs body acc)]
      [(ir:thunk body) (expr-sigs body acc)]
      [(ir:con _ _) acc]
      [(ir:pap _ _) acc]
      [(ir:string _) acc]))

  ;; acc, newest first, with the new signatures of e.
  (define (expr-sigs e acc)
    (match e
      [(ir:atom _) acc]
      [(ir:call _ _) acc]
      [(ir:apply _ _) acc]
      [(ir:prim op _ _ _) (op-sigs op acc)]
      [(ir:let _ rhs body) (expr-sigs body (rhs-sigs rhs acc))]
      [(ir:letrec bs body)
       (expr-sigs body
                  (fold-left (lambda (acc b) (rhs-sigs (ir:bind-rhs b) acc)) acc bs))]
      [(ir:eval _ rhs body) (expr-sigs body (expr-sigs rhs acc))]
      [(ir:case _ alts)
       (fold-left (lambda (acc a) (expr-sigs (ir:alt-rhs a) acc)) acc alts)]
      [(ir:join _ _ rhs body) (expr-sigs body (expr-sigs rhs acc))]
      [(ir:joinrec jbs body)
       (expr-sigs body
                  (fold-left (lambda (acc j) (expr-sigs (ir:jbind-rhs j) acc)) acc jbs))]
      [(ir:jump _ _) acc]
      [(ir:values _) acc]
      [(ir:let-values _ rhs body) (expr-sigs body (expr-sigs rhs acc))]))

  ;; acc with the signature of op, if it is a ccall not seen yet.
  (define (op-sigs op acc)
    (match op
      [(ir:primop _) acc]
      [(ir:foreign conv safety target args res)
       (match conv
         [(core:ccall)
          (let ([fs (ftable-ccalls acc)]
                [ds (ftable-dynamics acc)])
            (match target
              [(core:static _ _)
               (let ([f (ccall-sig target args res safety)])
                 (if (sig-index fs f) acc (make-ftable (cons f fs) ds)))]
              [(core:dynamic)
               (let ([d (dynamic-sig args res safety)])
                 (if (dsig-index ds d) acc (make-ftable fs (cons d ds))))]))]
         [(core:primcall) acc]
         [(core:capi) (error 'op-sigs "can't happen: a capi conv" target)])]))

  ;;; Labels

  #| Note [Label defines]

  A label literal (&S, ir.chr Note [Labels]) is the address of C
  symbol S. Each distinct (S, fod) of the module gets one define,
  K from 0 in first-use order (tops in module order, IR field order
  in a top, as Note [Prims]):

    (define U:M.%lK (foreign-label "S" 'data))   ; item 3b
    … (U:M.%lK) …                                ; each use

  foreign-label finds nothing at load: it returns a procedure that
  finds the address at its first call and keeps it (Note [Label
  literals] in (vhc runtime ffi)). So the module loads with S
  missing, and a --native library loaded after it still serves S
  (D242 (4)). A use is a call, so no top built at load holds one
  (IR-G4). Unlike spt-insert!, codegen doesn't check that the runtime
  has foreign-label: (vhc runtime) always exports it.
  |#

  ;; Are the label literals a and b the same?
  (define (same-clabel? a b)
    (and (string=? (clabel-name a) (clabel-name b))
         (eq? (clabel-data? a) (clabel-data? b))))

  ;; The K of the label c in cs, or none. A linear search is fine: a
  ;; module has few labels.
  (define (clabel-index cs c)
    (let loop ([cs cs] [k 0])
      (cond
        [(null? cs) none]
        [(same-clabel? (car cs) c) (some k)]
        [else (loop (cdr cs) (+ k 1))])))

  ;; The variable U:M.%lK of the label c.
  (define (clabel-sym g c)
    (label-symbol (cg-unit g) (cg-module g)
                  (or (clabel-index (cg-clabels g) c)
                      (error 'clabel-sym "label not in the module" (clabel-name c)))))

  ;; The defines of the labels of m, in K order.
  (define (label-defines m cs)
    (map (lambda (c k)
           `(define ,(label-symbol (ir:module-unit m) (ir:module-module m) k)
              (foreign-label ,(clabel-name c) ',(if (clabel-data? c) 'data 'function))))
         cs
         (iota (length cs))))

  ;; The distinct labels of m, in first-use order.
  (define (module-clabels m)
    (reverse (fold-left (lambda (acc t) (rhs-clabels (ir:top-rhs t) acc))
                        '()
                        (ir:module-binds m))))

  ;; acc, newest first, with the new labels of rhs.
  (define (rhs-clabels rhs acc)
    (match rhs
      [(ir:fun _ body _) (expr-clabels body acc)]
      [(ir:thunk body) (expr-clabels body acc)]
      [(ir:con _ as) (atoms-clabels as acc)]
      [(ir:pap _ as) (atoms-clabels as acc)]
      [(ir:string _) acc]))

  ;; acc, newest first, with the new labels of e.
  (define (expr-clabels e acc)
    (match e
      [(ir:atom a) (atoms-clabels (list a) acc)]
      [(ir:call _ as) (atoms-clabels as acc)]
      [(ir:apply _ as) (atoms-clabels as acc)]
      [(ir:prim _ as _ _) (atoms-clabels as acc)]
      [(ir:let _ rhs body) (expr-clabels body (rhs-clabels rhs acc))]
      [(ir:letrec bs body)
       (expr-clabels body
                     (fold-left (lambda (acc b) (rhs-clabels (ir:bind-rhs b) acc))
                                acc bs))]
      [(ir:eval _ rhs body) (expr-clabels body (expr-clabels rhs acc))]
      [(ir:case a alts)
       (fold-left (lambda (acc x) (expr-clabels (ir:alt-rhs x) acc))
                  (atoms-clabels (list a) acc)
                  alts)]
      [(ir:join _ _ rhs body) (expr-clabels body (expr-clabels rhs acc))]
      [(ir:joinrec jbs body)
       (expr-clabels body
                     (fold-left (lambda (acc j) (expr-clabels (ir:jbind-rhs j) acc))
                                acc jbs))]
      [(ir:jump _ as) (atoms-clabels as acc)]
      [(ir:values as) (atoms-clabels as acc)]
      [(ir:let-values _ rhs body) (expr-clabels body (expr-clabels rhs acc))]))

  ;; acc, newest first, with the new labels of the atoms as.
  (define (atoms-clabels as acc)
    (fold-left (lambda (acc a)
                 (match a
                   [(ir:lit (core:label name fod))
                    (let ([c (make-clabel name (core:isdata? fod))])
                      (if (clabel-index acc c) acc (cons c acc)))]
                   [else acc]))
               acc
               as))

  ;; Is the prep a mono zero?
  (define (zero-prep? prep)
    (let ([r (prep-rep prep)])
      (and r (core:zero? r))))

  ;; The code of a local rhs bound to x by a let or a letrec. A local
  ;; fun drops its dummies when it has known_calls (Note [Dummies]).
  ;; late?: the slots and fields left for a patch (Note [Recursive
  ;; groups]).
  (define (local-rhs->datum-late g x rhs late?)
    (match rhs
      [(ir:fun ps body known?)
       (let ([c (make-callee (map ir:var-rep ps) known?)])
         `(lambda (,@(map binder-symbol (kept c ps)))
            ,(expr->datum g plain-tail '() body)))]
      [(ir:pap f as) (pap->datum g f as)]
      [(ir:thunk _) (thunk-alloc g (thunk-site g x) late?)]
      [(ir:con name as) (con->datum g name as (local-late late?))]
      [(ir:string _) (error 'local-rhs->datum "string rhs not in a top" x)]))

  ;; The code of the rhs of a let: no slot is late.
  (define (local-rhs->datum g x rhs) (local-rhs->datum-late g x rhs never-late?))

  ;; Is b a bind of a fun or a pap? Those go in Chez's letrec.
  (define (lambda-bind? b)
    (match (ir:bind-rhs b)
      [(ir:fun _ _ _) #t]
      [(ir:pap _ _) #t]
      [(ir:thunk _) #f]
      [(ir:con _ _) #f]
      [(ir:string _) #f]))

  ;; The [x rhs] clause of the bind b.
  (define (bind-clause g b late?)
    (let ([x (ir:bind-bndr b)])
      `[,(binder-symbol x) ,(local-rhs->datum-late g x (ir:bind-rhs b) late?)]))

  ;; A letrec. See Note [Recursive groups].
  (define (letrec->datum g tail wb bs body)
    (let* ([lambdas (filter lambda-bind? bs)]
           [allocs (filter (lambda (b) (not (lambda-bind? b))) bs)]
           [lambda-clauses (map (lambda (b) (bind-clause g b never-late?)) lambdas)]
           [body-code (expr->datum g tail wb body)])
      (cond
        [(null? allocs) `(letrec (,@lambda-clauses) ,body-code)]
        [else
         (let* ([order (group-order allocs lambdas)]
                [lates (map (lambda (i) (late-in order i)) (iota (length allocs)))]
                [clauses (map (lambda (b late?) (bind-clause g b late?)) allocs lates)]
                [patches (fold-right (lambda (b late? acc)
                                       (append (alloc-patches g b late?) acc))
                                     '()
                                     allocs
                                     lates)]
                [inner (append patches (list body-code))])
           (if (null? lambdas)
               `(let* (,@clauses) ,@inner)
               `(let* (,@clauses) (letrec (,@lambda-clauses) ,@inner))))])))

  ;; The binders of a group, by serial: the index of each allocation,
  ;; and the number of allocations for a fun or a pap (never earlier).
  (define (group-order allocs lambdas)
    (let ([order (make-eqv-hashtable)]
          [n (length allocs)])
      (for-each (lambda (b i) (hashtable-set! order (binder-serial (ir:bind-bndr b)) i))
                allocs
                (iota n))
      (for-each (lambda (b) (hashtable-set! order (binder-serial (ir:bind-bndr b)) n))
                lambdas)
      order))

  ;; The late? of allocation i: a serial of the group that no earlier
  ;; allocation bound. order is group-order's.
  (define (late-in order i)
    (lambda (serial)
      (let ([j (hashtable-lookup order serial)])
        (and j (>= j i)))))

  ;; The patches of the allocation bind b.
  (define (alloc-patches g b late?)
    (let ([x (ir:bind-bndr b)])
      (match (ir:bind-rhs b)
        [(ir:thunk _) (thunk-patches (thunk-site g x) `,(binder-symbol x) late?)]
        [(ir:con name as) (con-patches g `,(binder-symbol x) name as (local-late late?))]
        [(ir:fun _ _ _) (error 'alloc-patches "fun among the allocations" x)]
        [(ir:pap _ _) (error 'alloc-patches "pap among the allocations" x)]
        [(ir:string _) (error 'alloc-patches "string rhs not in a top" x)])))

  ;; eval x = rhs in body: a let of rhs with a forcing tail (Note
  ;; [Thunks]). So an atom rhs that may be a thunk is forced, and any
  ;; other atom is a plain bind (ir.chr Note [eval of an atom]).
  (define (eval->datum g tail wb x rhs body)
    `(let ([,(binder-symbol x) ,(expr->datum g forcing-tail wb rhs)])
       ,(expr->datum g tail wb body)))

  ;;; case

  ;; A case on an atom in WHNF. No alts is unreachable (ir.chr Note
  ;; [Empty case]). A default alone needs no test: the scrutinee may
  ;; be zero-width (IR-K2). Acon alts: Note [Data]. Integer and char
  ;; alts are Chez's case: eqv? is right for exact integers, bignums
  ;; too. Float and double alts compare with fl=, as GHC's == does:
  ;; -0.0 matches 0.0 (eqv? would not). The default is first in the IR
  ;; and the else clause in Chez; with no default the else is
  ;; unreachable.
  (define (case->datum g tail wb scrut alts)
    (match alts
      [() unreachable]
      [(cons (ir:alt (core:default) _ rhs) ()) (expr->datum g tail wb rhs)]
      [else
       (let-values ([(default-rhs rest) (split-default alts)])
         (if (acon-alt? (car rest))
             (con-case->datum g tail wb scrut default-rhs rest)
             (let ([s (atom->datum g scrut)]
                   [otherwise (if default-rhs
                                  (expr->datum g tail wb default-rhs)
                                  unreachable)])
               (if (exists float-alt? rest)
                   `(cond ,@(map (lambda (a) (float-clause g tail wb s a)) rest)
                          [else ,otherwise])
                   `(case ,s
                      ,@(map (lambda (a) (lit-clause g tail wb a)) rest)
                      [else ,otherwise])))))]))

  ;; The code of a branch that can't be taken: an EmptyCase, or a case
  ;; with no default whose alts all failed.
  (define unreachable `(error 'vhc "unreachable"))

  (define (acon-alt? a) (core:acon? (ir:alt-con a)))

  ;; Is a an alt of a float or double literal?
  (define (float-alt? a)
    (match (ir:alt-con a)
      [(core:alit (core:num rep _)) (or (core:float? rep) (core:double? rep))]
      [else #f]))

  ;; The clause [(fl= S K) RHS] of a float alt, s the scrutinee's code.
  (define (float-clause g tail wb s a)
    (match a
      [(ir:alt (core:alit l) _ rhs) `[(fl= ,s ,(lit-key l)) ,(expr->datum g tail wb rhs)]]
      [(ir:alt (core:acon _) _ _) (error 'float-clause "acon among float alts" a)]
      [(ir:alt (core:default) _ _) (error 'float-clause "default not first" a)]))

  ;; The default alt's rhs (an opt) and the other alts.
  (define (split-default alts)
    (match alts
      [(cons (ir:alt (core:default) _ rhs) rest) (values (some rhs) rest)]
      [else (values none alts)]))

  ;; The clause ((K) RHS) of an alit alt.
  (define (lit-clause g tail wb a)
    (match a
      [(ir:alt (core:alit l) _ rhs) `[(,(lit-key l)) ,(expr->datum g tail wb rhs)]]
      [(ir:alt (core:acon _) _ _) (error 'lit-clause "acon among alit alts" a)]
      [(ir:alt (core:default) _ _) (error 'lit-clause "default not first" a)]))

  ;; A case with acon alts (Note [Data]). default-rhs: the default's
  ;; rhs, an opt. alts: the acon alts.
  (define (con-case->datum g tail wb scrut default-rhs alts)
    (let* ([s (atom->datum g scrut)]
           [type (conref-type (lookup-conref g (alt-con-name (car alts))))]
           [arms (map (lambda (a) (con-arm g tail wb s a)) alts)]
           [all (datatype-cons type)]
           [covered (covered-cons arms)]
           [default (if (and default-rhs (open-part? all covered))
                        (expr->datum g tail wb default-rhs)
                        unreachable)])
      (cond
        [(exists (lambda (c) (iface:pair? (coninfo-repr c))) all)
         (list-dispatch s arms default)]
        [else
         (let* ([tags (filter tag-con? all)]
                [recs (filter record-con? all)]
                [open-tags? (open-part? tags covered)]
                [open-recs? (open-part? recs covered)]
                [shared? (and (some? default-rhs) open-tags? open-recs?)]
                [otherwise (if shared? `(%d) default)]
                [fix-part (fixnum-part s (filter-arms tag-con? arms) open-tags?
                                       otherwise)]
                [rec-part (record-part s (filter-arms record-con? arms) open-recs?
                                       otherwise)]
                [code (cond
                        [(null? recs) fix-part]
                        [(null? tags) rec-part]
                        [else `(if (fixnum? ,s) ,fix-part ,rec-part)])])
           (if shared?
               `(let ([%d (lambda () ,default)]) ,code)
               code))])))

  ;; The con name of an acon alt.
  (define (alt-con-name a)
    (match (ir:alt-con a)
      [(core:acon name) name]
      [(core:alit _) (error 'alt-con-name "alit among acon alts" a)]
      [(core:default) (error 'alt-con-name "default not first" a)]))

  ;; The arm of the acon alt a, s the scrutinee's code: the rhs under
  ;; the binds of its stored fields. Its lazy binders go in wb (Note
  ;; [Write-back]).
  (define (con-arm g tail wb s a)
    (let* ([c (conref-con (lookup-conref g (alt-con-name a)))]
           [binds (fold-right (lambda (b slot acc)
                                (if slot (cons (pair b slot) acc) acc))
                              '()
                              (ir:alt-bndrs a)
                              (coninfo-slots c))]
           [inner (fold-right (lambda (f acc)
                                (let ([b (fst f)])
                                  (if (lazy-var? b)
                                      (cons (make-wb-entry (binder-serial b) s c (snd f))
                                            acc)
                                      acc)))
                              wb
                              binds)]
           [rhs (expr->datum g tail inner (ir:alt-rhs a))])
      (make-arm c
                (if (null? binds)
                    rhs
                    `(let (,@(map (lambda (f)
                                    `[,(binder-symbol (fst f)) ,(field-read c (snd f) s)])
                                  binds))
                       ,rhs)))))

  ;; The cons that have an arm, as a set.
  (define (covered-cons arms)
    (let ([t (make-eq-hashtable)])
      (for-each (lambda (a) (hashtable-set! t (arm-con a) #t)) arms)
      t))

  ;; Does some con of cs have no arm? covered: covered-cons's.
  (define (open-part? cs covered)
    (exists (lambda (c) (not (hashtable-contains? covered c))) cs))

  ;; The arms whose con is in-part?, in alt order.
  (define (filter-arms in-part? arms)
    (filter (lambda (a) (in-part? (arm-con a))) arms))

  ;; The arms of a part but the else, and the code of the else: the
  ;; last arm when the part is not open?, else otherwise.
  (define (part-arms mine open? otherwise)
    (if (and (pair? mine) (not open?))
        (let ([r (reverse mine)])
          (values (reverse (cdr r)) (arm-code (car r))))
        (values mine otherwise)))

  ;; The fixnum part: (case s [(K) RHS] … [else OTHER]). arms: the
  ;; arms of the tag cons.
  (define (fixnum-part s arms open? otherwise)
    (let-values ([(mine last) (part-arms arms open? otherwise)])
      (if (null? mine)
          last
          `(case ,s
             ,@(map (lambda (a) `[(,(coninfo-tag (arm-con a))) ,(arm-code a)]) mine)
             [else ,last]))))

  ;; The record part: an eq? chain on the rtd of s. arms: the arms of
  ;; the record cons.
  (define (record-part s arms open? otherwise)
    (let-values ([(mine last) (part-arms arms open? otherwise)])
      (if (null? mine)
          last
          `(let ([%r (record-rtd ,s)])
             (cond
               ,@(map (lambda (a) `[(eq? %r ,(rtd-form (arm-con a))) ,(arm-code a)]) mine)
               [else ,last])))))

  ;; A case on a List: (if (pair? s) CONS NIL), a missing alt the
  ;; default.
  (define (list-dispatch s arms default)
    (let ([cons-arm (find (lambda (a) (iface:pair? (coninfo-repr (arm-con a)))) arms)]
          [nil-arm (find (lambda (a) (iface:nil? (coninfo-repr (arm-con a)))) arms)])
      `(if (pair? ,s)
           ,(if cons-arm (arm-code cons-arm) default)
           ,(if nil-arm (arm-code nil-arm) default))))

  ;; The case key of an alit: a number.
  (define (lit-key l)
    (match l
      [(core:num _ _) (literal->datum l)]
      [(core:char _) (literal->datum l)]
      [(core:nulladdr) (literal->datum l)]
      [(core:bignat _) (error 'lit-key "bignat alit" l)]
      [(core:string _) (error 'lit-key "string alit" l)]
      [(core:label _ _) (error 'lit-key "label alit" l)])))
