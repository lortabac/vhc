;;; Lowering: Core (spec §6.1) to the Lower IR (spec §7.3). The env and
;;; its tables are in (vhc backend lower-env).
(library (vhc backend lower)
  (export lower-vcore try-lower-vcore)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (vhc backend lower-env)
          (only (vhc backend join-points) join-points)
          (only (vhc backend rep) box-con? rep=? flat-reps rep-width leaf-slot sum-layout
                peel value-bndr? bndr-rep)
          (only (vhc backend primops) prep-rep primop-ok-for-speculation?
                one-value-primop?)
          (only (vhc backend imports) prim-module?)
          (only (vhc backend statics) makestatic-id?)
          (only (vhc backend capi) capi-header-ok? c-identifier? c-leaves)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:)
          (prefix (ychr ground-types iface) iface:)
          (prefix (ychr ground-types ir) ir:)
          (prefix (ychr ground-types lower) lower:)
          (prefix (ychr ground-types primops) p:))

  #| Note [Lowering overview]

  lower-vcore walks each top-level entry once, in file order. Per
  entry begin-entry! resets the scope and the fresh serials.

  The input has its static forms floated already (float-statics,
  Note [Static forms] in (vhc backend statics)): a makeStatic call
  left here is an internal error.

  - Erasure: type args, casts and type binders go. A coarg is the
    zero-width void, as an arg and as a body (D172); a cobndr is a
    zero-width parameter, so arities agree with the iface (D29). A
    lam with only type binders is its body; an app with only type
    args is its head.
  - Atoms (trivial): a var, a literal, a coarg, and a cast, a type
    app or a type lam of one (as GHC's exprIsTrivial). A string
    literal is a str atom, its index in the module's strings
    (Note [String table] in (vhc backend lower-env)). A bignat and a
    label stay lit atoms (Note [Label atoms] in (vhc backend rep)),
    but an fwrapper label is a str atom of its signature (Note
    [Wrapper signatures] in (vhc backend lower-env)).
  - lower-tail: an expr in tail position is in WHNF (D123). See Note
    [Tail force] in ir.chr. lower-tail only looks at the node it
    gets, so every tail position is lowered with lower-tail: fun and
    thunk bodies, let, letrec and eval bodies, alt rhss.
  - lower-expr: an expr anywhere. A lam with value binders there is
    let f = fun … in f.
  - lower-app: applications (Note [Applications]). Args are atoms
    (Note [ANF and floats]). Primops: Note [Primops]. seq, coerce and
    friends: Note [Magic ids]. Foreign calls: Note [Foreign calls].
  - lower-let and lower-case: Note [Lets], Note [Case].
  - Unboxed tuples and sums: Note [Unboxed tuples], Note [Unboxed
    sums].
  - lower-top: Note [Tops].
  - Then join-points finds the join points and marks the local funs
    whose calls are all known (Note [Join points] in (vhc backend
    join-points)).
  |#

  #| Note [ANF and floats]

  An arg of the IR is an atom. lower-arg turns a Core arg into its
  atoms (one, or one per leaf of an unboxed tuple: Note [Unboxed
  tuples]) and hands them to a continuation k. The bindings it makes
  (the floats) wrap what k returns, so they sit outside the app, in
  arg order. lower-args does a list of args, left to right, and
  appends the atoms. No float lists: the continuation is the list.

  Where an arg goes is a slot: the param's rep and whether it is a
  strict field. A non-trivial arg is bound:
  - to a value rhs (fun, con, pap) when it is one (lower-value): a
    lam, a worker app that needs no force, a known fun under-applied,
    an imported fun N under-applied (scalar slots, fewer than N
    atoms);
  - by an eval when the slot is strict: a strict field, or a rep that
    is not lifted (GHC's case-bound args);
  - else to a thunk of it.
  A trivial arg is its atom; a strict slot forces a lifted atom that
  is not known-evaluated.

  The slot's rep comes from the callee: a worker's REPARGs, a known
  fun's param reps, else the callee's TYPE (Note [Reps from types] in
  (vhc backend lower-env)): an unknown fun, the extra args of an
  over-application. When the TYPE does not tell (no TYPE, a levity
  var, a newtype, or a head that is no var: lower-head-app), use the
  arg's own type, like GHC's exprType (expr-rep, D255). If that does
  not tell either, raise: guessing lifted would thunk an Int#.

  lower-value is also the let rhs case (Note [Lets]). Its floats go
  outside the rhs, so they must be cheap and safe to do early: thunks,
  values, and evals of an ok-for-speculation rhs (ok-for-spec?). A
  rhs with a strict field that needs a force, or with a non-trivial
  unlifted arg that is not ok-for-speculation, is not a value: it is
  a thunk with every float inside (value? decides before anything is
  lowered, so no work is thrown away).

  ok-for-spec? is GHC's exprOkForSpeculation, its PrimOpId branch
  only: a literal, a coarg, an unlifted var, a cast of one, or a
  saturated primop that is ok-for-speculation in the table (no effect,
  not out of line) whose unlifted args are ok too. And GHC's div rule:
  a div_like op whose last arg is a literal that is not zero, the
  other args ok. Anything else is not: a call, a case, quotInt# y z,
  tagToEnum# (can_fail), dataToTag*# (throws_exception). So let x =
  I# (y +# 1#) is eval a = prim +# … in let x = con I# (a), no thunk;
  I# (quotInt# y z) stays a thunk. No call is ever moved, so GHC's
  wrinkle of Note [Speculative evaluation] (#20836) can't arise. Its
  eager evaluation of lazy lifted args is not ported.
  |#

  #| Note [Applications]

  lower-app looks at the head of an app (through casts, type args and
  type lams; nested apps are one):
  - a worker of a con: saturated, it is a con rhs; under-applied, a
    fun of the missing args around the con (eta-expansion); more args
    is ill-typed. Every worker occurrence is a con rhs, a nullary one
    too: no use names a worker. In expression position the rhs is
    let r = rhs in r. A strict field's arg is forced before the con
    (GHC's Note [Strict fields in Core]); in an eta-expansion that is
    in the fun body.
  - a known fun of arity n (own top, local lambda): n args is a call,
    fewer a pap, more a call then an apply of the rest to its value
    (a call's value is in WHNF, D123). Every arg is bound before the
    call, the extra ones too.
  - an imported fun N: the same, but by atoms, not Core args: m atoms
    are a call when m = N, a pap when m < N, a call then an apply when
    m > N (Note [Imported functions] in (vhc backend lower-env)).
    Under-applied in a value slot, it is a pap value (value?).
  - an own alias top (inc = M.add1): its target, as above (Note
    [Tops]).
  - anything else: apply. Its fn is in WHNF: lowering writes the eval.
    A head that is not a var is lowered and eval-bound (GHC's
    cpe_app). The head comes first, then the args' bindings.
  - a coarg arg is void, so it fills the cobndr param (D29).
  - a newtype or unary class worker, or a unary class op: Note [Unary
    class magic].
  - a primop: Note [Primops]. Another GHC.Internal.Prim id or
    unsafeCoerce#: Note [Magic ids]. An fcall: Note [Foreign calls].
  - an unboxed worker: Note [Unboxed tuples].
  Arities of own funs count Core args: a tuple arg is one arg of
  several atoms. So an over-application of one splits by Core args,
  never inside a tuple. An imported fun's splits by atoms.
  |#

  #| Note [Primops]

  A primop of the table (spec §7.3 "Primop table") is no call. Its
  extid has kind primop, and lookup-prim-head in (vhc backend
  lower-env) gives its entry. The table is the authority on arity,
  effect and out_of_line.
  - Saturated (as many value args as the arity): prim (primop OCC)
    atoms effect out_of_line, from the table. State# args stay as
    atoms (zero vars, void): codegen drops them (D33, D101).
  - Slots are lazy: a primop never evaluates a lifted arg (catch#,
    raise#, newMutVar#), so a non-trivial one is a value or a thunk.
    A non-trivial unlifted one is eval-bound before the prim, left to
    right (call by value, as Core's App says).
  - Slot reps: the table's when mono. A levpoly or reppoly one comes
    from the extid's TYPE, instantiated by the app's type args (Note
    [Reps from types] in lower-env); else from the arg itself
    (expr-rep). When the table and the TYPE both tell, they must
    agree, else it is a bug.
  - A prim's lifted result is in WHNF, as GHC's: no tail force.
  - Fewer args: a fun of the missing params, the prim in its body (D29:
    lowering saturates every primop). It is a value, like an
    under-applied worker. A zero-width param (State#) is a param too.
    A bare primop var is no atom: it is that fun with every param.
    A top f = negateInt# stays a CAF, as core-iface says.
  - More args: eval r = prim … in apply r rest, rest's slots from the
    TYPE. All the args are bound first, left to right, as for a known
    fun. So raise# e (quotInt# y 0#) raises divZero, as in GHC
    (CorePrep also binds every arg first, but right to left).
  - An unboxed tuple result: in tail position the prim stays as it is
    (the runtime returns values). Bound, it is a let-values (Note
    [Unboxed tuples]).
  - A continuation-style primop (catch#, keepAlive#, …: Note
    [One-value results] in (vhc backend primops)) returns one value,
    as GHC. Its result rep comes from the TYPE and the type args. If it
    has more than one non-zero leaf, it is unsupported, a diag that
    names the op and #21868. GHC doesn't support it either, but
    compiles it; we are stricter. (# State# s, Int# #) is one value.
    A rep with an unknown part (a rep variable, even inside a tuple
    that already has two leaves) passes here; the IR lint checks the
    let-values that binds it. raise# and friends never return, so any
    result is fine, also at a rep variable in the tail of a
    rep-polymorphic function (GHC.Internal.Err.error).
  - tagToEnum# @T x is eval r = (atom x) in (atom r), r lifted: the
    rep-changing eval of ir.chr Note [eval of an atom]. T must be an
    enumeration: a data decl whose cons have no REPARG and no
    existential (GHC's typechecker checks it).
  - dataToTagSmall# / dataToTagLarge# @l @T x: when T has one con and
    it is a box (box-con? in (vhc backend rep)), x is the field
    itself, with no tag: data->tag would give the field. So it is
    eval y = (atom x) in 0, no eval when x is no thunk (S02.T05). Else
    it is the prim, which forces x itself.
    At a type variable T we can't tell if T is a box, so it is the
    prim (D229). GHC gives 0 for a box. Here a box whose field is a
    fixnum (Int, Char, a small Word or IntN) gives the field:
    dataToTag# (I# 5) is 5. Any other box (Double, Float, an Int# or
    Word# out of fixnum range, Addr#, an unlifted field) makes
    data->tag raise. Only the two wrappers of
    GHC.Internal.PrimopWrappers do this (\@a x -> dataToTagSmall#
    @Lifted @a x, and Large). A type app headed by a variable (f Int)
    still raises "type arg with no tycon head": GHC only solves
    DataToTag at a concrete tycon, and the store has none. tagToEnum#
    at a type variable stays an internal error: GHC's typechecker
    rejects it.
  The op name is always the table's occ. A primop with no entry (a
  SIMD op) is unsupported in M2 (D162).
  |#

  #| Note [Magic ids]

  The GHC.Internal.Prim ids that are no primops (the pseudoops of the
  table), and a few others (GHC's MkId magicIds):
  - realWorld#, void#, proxy# @k @a are the atom void; nullAddr# is
    (lit nulladdr). They are atoms (no-atom-var? in (vhc backend
    rep)).
  - seq @r @a @b a b: eval y = a in b, b in tail position (an eval
    body is one). A trivial a is forced only when it may be a thunk.
    More args go to b. Fewer: an eta fun that forces its first param
    and returns its second (seq c as an arg, as in
    GHC.Internal.Numeric).
  - coerce @r @a @b d x and unsafeCoerce# @r1 @r2 @a @b x are x. d is
    evidence and can't be bottom, so it goes (GHC's coerceId cases on
    it; no difference). ucm-strip takes them away, so trivial and
    value? see through them, as through a cast (GHC desugars coerce to
    a cast). More args apply x; fewer give the identity fun with the
    tail force. An unsafeCoerce# whose a and b have different reps is
    unsupported in M2: x would carry the wrong rep. No Core has one
    (D175).
  - The DataToTag merge: dataToTag# is a unary class op, and GHC gives
    it the dictionary C:DataToTag @l @T (dataToTagSmall# @l @T), a
    primop (Note [DataToTag overview] in GHC.Tc.Instance.Class). When
    the stripped dictionary of a unary op app with more args is
    headed by a prim head, the app lowers as that head applied to the
    args: a prim of the table, with the box rule of Note [Primops],
    not an eta fun and an apply. As a value the dictionary is the eta
    fun.
  - Over-application of seq, an identity head or the merge passes on
    the value args only: type args after the head go. No real shape
    has them (dataToTag# has none after the dict).
  - case unsafeEqualityProof @k @a @b of b { UnsafeRefl co -> rhs } is
    rhs (GHC's isUnsafeEqualityCase, CorePrep cpeRhsE). co is an alias
    of void and b one of the proof's var. GHC wants b dead (#18227);
    an alias is as good, since the proof is a static value that
    terminates. Without the drop the own rec top unsafeEqualityProof
    of GHC.Internal.Unsafe.Coerce would loop.
  - nospec @a x is x (GHC's Note [nospecId magic]: CorePrep inlines
    it). It is wired in, with no binder in any module, so it must go.
    It is an identity head, as coerce: more args apply x, none give
    the identity fun. The cross-check skips its extid.
  - lazy, inline, noinline, oneShot and runRW# are plain ids of
    GHC.Internal.Magic, with binders: calls of imported funs. GHC's
    CorePrep drops some of them for speed only.
  A GHC.Internal.Prim id with no pseudoop entry (leftSection,
  rightSection: GHC inlines them) is a bug.
  |#

  #| Note [Foreign calls]

  An fcall applied to its args is prim (foreign conv safety target
  ARG-REPS RES-REP) atoms read_write_effect #t (ir.chr Note [prim]).
  The reps come from the fcall's TYPE, zero and tuple kept: codegen
  drops the zero args and splits the result. The arity is the TYPE's
  arrows. Fewer args give an eta fun (GHC's desugarer often leaves
  State# out: $wccall = \ds -> fcall ds), more are a bug. The safety
  is Core's: codegen passes it to foreign-call, where a safe or
  interruptible call runs between the scheduler's hooks (D191 (7) 6,
  D306).
  Lowered: a ccall of a static function, a dynamic ccall, any static
  primcall, and a static capi call, which becomes a ccall of its C
  stub (Note [capi calls]). The runtime has entries for the two
  panics (stg_paniczh, stg_absentErrorzh); for another primcall label
  codegen makes a procedure that raises when called, so the module
  still loads (as D116 for a missing C symbol: Prim.Ext has
  stg_getThreadAllocationCounterzh).

  A dynamic ccall (foreign import ccall "dynamic", D308) keeps its
  target: prim (foreign ccall S dynamic ARG-REPS RES-REP). GHC has
  already unboxed the FunPtr, so the first arg is its Addr#. Lowering
  checks that the first flat arg rep is addr (only hand-written Core
  breaks it: a diag). Codegen calls it through foreign-call-dynamic
  (Note [Prims] in (vhc backend codegen)). Its eta fun is as for a
  static call: GHC leaves State# out, so $wccall = \ds0 ds1 -> fcall
  ds0 ds1, addr first.

  A foreign import wrapper's binding is GHC's: newStablePtr, then an
  unsafe ccall of createAdjustor with the stub label (the fwrapper
  label) and GHC's typestring. The ccall lowers as any other. The
  label is a str atom of the wrapper's signature string (Note
  [Wrapper signatures] in (vhc backend lower-env)), which
  rts:createAdjustor reads.

  Unsupported in M2, at the binding: a dynamic capi call, a dynamic
  primcall (GHC has no foreign import prim "dynamic"), a ccall of a
  static value (#f), a capi header that can't be included or a capi
  label that is no C identifier (Note [capi calls]), and an fwrapper
  label whose TYPE has no signature (only hand-written Core). Any
  other label literal (&sym) is a lit atom (Note [Label atoms] in
  (vhc backend rep)).

  A foreign export is no call: it is an entry of the IR module (Note
  [Foreign exports]).
  |#

  #| Note [Foreign exports]

  Each fexport of the vcore gives one fexport_entry of the IR module
  (ir.chr), in vcore order, K from 0, no dedup. fexport-entry in
  (vhc backend lower-env) makes it: the C signature from the TYPE
  (Note [Foreign types] there), io? from an IO result, and the var
  of the binder NAME, the same record as its top's. NAME is an own
  top (Core Lint S6), so another name is an internal error. CONV
  ccall and capi are the same, as in GHC's dsFExport.

  Unsupported in M2, at the entry that binds NAME: a C name that is
  no ASCII C identifier, a C name with a prefix only stubs may use
  (vhc_capi_, vhc_export_: Note [capi names] in (vhc backend
  names)), and a part of the TYPE with no C type (only hand-written
  Core: GHC checks the types). The entries are lowered first, so a
  bad entry's diag wins over a bad fexport's; among the fexports,
  the first bad one in vcore order gives it. The stub is the capi
  stub's file (Note [Export stubs] in (vhc backend capi)).
  |#

  #| Note [capi calls]

  A capi fcall with a static target (label, isfun) and header H
  becomes a ccall of a C function of the module's stub (Note [capi
  stubs] in (vhc backend capi)), with the same arg and result reps
  and the same safety:

    prim (foreign ccall SAFETY (static "vhc_capi_<zU>_<zM>_<K>" #t)
          ARG-REPS RES-REP) …

  The stub is an entry of the IR module's capis (ir.chr): label,
  header, isfun and the C signature. The C args are the non-zero
  leaves of the flat ARG-REPS, the C result the non-zero leaf of the
  flat RES-REP, if any. Calls with the same entry share it, so a safe
  and an unsafe write of one header call one stub. Each ccall of the
  stub keeps its import's safety, so a safe capi call runs between
  the hooks too (Note [Prims] in (vhc backend codegen)). The same label
  with another header or other reps is another entry (fcntl has 2 and
  3 args in the store). K counts from 0 in lowering order, so in
  entry order. Names: Note [capi names] in (vhc backend names).

  Checks:
  - a value (isfun #f) with C args: internal error (GHC panics too);
  - a lifted arg, a lifted or unlifted result, two results: internal
    error. foreign-call can't take them (codegen's ccall-sig);
  - a header that can't go in `#include "…"` (capi-header-ok?): a
    diag. It is the user's text, and GHC would write broken C;
  - a label that is not an ASCII C identifier (c-identifier?): a
    diag. GHC's isCLabelString also takes unicode letters, `.` and
    `@`; we don't, so such a label is unsupported, not an internal
    error in the IR lint.

  Until the stub is compiled and loaded (S05/S06), the module still
  loads: the first call raises Chez's "unresolved foreign symbol
  vhc_capi_…".
  |#

  #| Note [Unary class magic]

  GHC's Note [Unary class magic] (UCM1, UCM4). A newtype or a class
  with UNARY #t has no cell: its value is its one field. So:
  - its worker applied to x is x. Bare, it is fun (eta) eta, the
    identity, with the tail force;
  - a unary class op (Note [Unary class ops] in (vhc backend
    lower-env)) applied to a dictionary d is d. More args apply d's
    value to them, with slots from the op's own TYPE. The op is never
    called: an own selector is a fun whose body is this same app, so
    a call would loop. Bare, it is a use of the op's top;
  - ucm-strip takes these away. trivial, value?, lower-value-of and
    static tops use it, so op @t d and MkUC @t x are atoms when d and
    x are (UCM4).
  An applied d that is a known fun is called, as in lower-var-app.
  So an own selector \@a d -> op @a d is fun (d) d, and a dfun
  C:UC @Int $cop is a thunk of $cop. A dfun call stays a call. An own
  alias top of a known fun is called too (Note [Tops]): op @Int
  $fUCInt x, with $fUCInt = C:UC @Int $cop, calls $cop. The args past
  $cop's arity keep the op's slots.
  expr-rep does not strip: types don't change under erasure, and the
  dictionary's TYPE has no arrows for the args.
  A nonrec top whose rhs calls itself with its own params is a
  selector with no dictsel mark: lowering it would loop at run time,
  so it raises (a nonrec binder can't name itself in valid Core).
  A case with an acon of an erased con is lazy, as a newtype
  pattern: Note [Case].
  |#

  #| Note [Lets]

  let b = rhs in body, by the first rule that fits:
  - b is not lifted: eval b = rhs. Core allows such a let only when
    rhs is ok-for-speculation, so doing it now is safe.
  - rhs is trivial: b is an alias of its atom, and no IR binding. An
    alias acts as its target (alias-target): applied, a known fun is
    still called, and its slots come from b's own TYPE. So does an own
    alias top when applied (Note [Tops]).
  - rhs is a value (lower-value): let b = fun, con or pap, b
    evaluated; the floats of its args go outside. A fun is a known
    fun in body. An under-applied imported fun is a pap value too
    (Note [Imported functions] in (vhc backend lower-env)).
  - else let b = thunk rhs, b not evaluated.
  b is in scope in body only. A local rec: Note [Recursive lets]. A b
  of tuple rep: Note [Unboxed tuples].
  A known fun's arity and param reps count Core params, a tuple one
  as one. They come from the Core lam binders, never from the IR
  fun's params (flattened). An eta fun has no lam binders: its Core
  params come from b's TYPE (core-param-reps), else b is unknown.
  |#

  #| Note [Recursive lets]

  let rec { b1 = rhs1; … } in body is one letrec. Each def is a fun, a
  value (con or pap) or a thunk, decided before any rhs is lowered:
  1. A lambda def is a known fun, evaluated, in every rhs and in body.
     Every other def is bound unknown and not evaluated, for now.
  2. A non-lambda def is a value when value? takes it in the
     lazy-floats mode. In that mode a non-trivial arg that is not
     lifted never fits (fits?), so no eval or let-values float can
     come out. A tuple or sum var still fits: its atoms need no
     float. This is Wrinkle (W1) of GHC's Note [wantFloatLocal] in
     CorePrep: such a float may name a group binder
     (reallyUnsafePtrEquality# xs xs is ok for speculation), so it
     can't go out of the group, and the def must be a thunk.
  3. The value defs are bound again, evaluated. The rest stay thunks.
  4. Funs lower with lower-fun, thunks with lower-tail, values with
     lower-value-of, still in the mode. Its floats are only lets
     (thunks and values), and they join the group before their def,
     all of them, as GHC's add_float: let rec xs = 1 : xs in xs is
       letrec a = con I# [1]; xs = con : [use a, use xs] in xs

  Strict fields. A strict field never holds a non-lambda def of the
  group, so it never holds a group con, pap or thunk:
  - in step 2 no such def is evaluated yet, so it does not fit;
  - in step 4 the value defs are evaluated, but the mode holds their
    vars and fits? turns them down (placeholder?). A nested arg is
    decided again here, so this check is needed: in
    ws = W ws : ws, the inner W ws becomes a thunk float.
  So the def or arg with that field is a thunk. A strict field may
  hold an earlier float, or a group fun in any order (a fun is a
  value).

  lower-tail turns the mode off and puts it back after, so thunk and
  fun bodies inside a value use the usual rules. The mode is an env
  field, not a parameter: a parameterize would cost on every body.
  A trivial def (x = y, x = x) is a thunk of the atom, forced when it
  may be a thunk; x = x loops (<<loop>> in GHC).
  There are no back-patch marks (D192 (8)).
  join-points makes a joinrec only when every def is a fun (Note
  [Join points] in (vhc backend join-points)).
  |#

  #| Note [Case]

  case scrut of b { alts }. The scrutinee s first:
  - scrut is an atom in WHNF (a literal, void, a var that is not
    lifted or is known-evaluated): b is an alias of it, s the atom.
  - else eval b = scrut, b evaluated, s is use b.
  Then:
  - a box case has no case node: Note [Transparent boxes].
  - else case s of alts, in Core's order. An alt keeps its altcon. A
    List alt too: codegen tells pair from nil by the con's repr. num
    and char alits stay as they are. A string alit is unsupported in
    M2: GHC makes none (D192 (3), ir.chr Note [Strings]).
  An acon's binders: the con's existentials first, then one per
  REPARG. An existential is no IR binder: a type binder stays in scope
  for kinds, a cobndr just goes. A REPARG's binder is a field var: a
  cobndr there (a GADT equality) is a zero-width one (D29). A field
  var is evaluated when it is not lifted or its REPARG is strict
  (§8.1). A tuple REPARG's binder is a var per leaf, a lifted one not
  evaluated even when strict. Alt rhss are tail positions. No alts is
  EmptyCase: the eval stays, then case s of [] (ir.chr Note [Empty
  case]). A case on an unboxed tuple, or on (##), has no case node:
  Note [Unboxed tuples]. A case on a sum is a case on its tag: Note
  [Unboxed sums].

  An erased con (newtype, unary class) has no cell to look at. A case
  whose alts are [acon C] or [default, acon C], C erased, is
    let b = scrut in let m = b in rhs
  m the field binder, and the default goes. It goes through the let
  rules (Note [Lets]): an alias, a value, an eval when b is not
  lifted, else a thunk. So it is lazy, as a newtype pattern. GHC
  never makes such a case (Lint rejects a newtype acon, and a unary
  selector is sel d, not a case). A data case would force the
  dictionary to C:UC and bind the method lazily; forcing the erased
  value would force the method, which may be bottom. Lazy is closer.
  m keeps its own TYPE, for the slots of its args. A [default]-only
  case on such a type stays generic, so it forces, as GHC's STG does.
  |#

  #| Note [Transparent boxes]

  A box con (box-con? in (vhc backend rep): one con, one REPARG of a
  scalar rep that is not lifted, as I#) has no cell of its own: its
  value is the field (§8.1). So a case whose alts are [acon C] or
  [default, acon C], C a box, has no case node:
    eval n = (atom s) in rhs
  n the field binder, evaluated. The default goes: the type has one
  con, so it never runs. An eval, not an alias: n's rep (int, …) is
  not s's, and its uses carry n's (ir.chr Note [eval of an atom]). A
  [default]-only case stays generic.
  |#

  #| Note [Tops]

  Each top, a rec's defs too, is built by its kind, found once in the
  env (top-kind in (vhc backend rep), Note [Top kinds] there). The
  .vbi (ir->iface) and the Core-only iface have the same kinds:
  - fun: a fun (known_calls #f, D192 (7); local funs: Note [Known calls]
    in (vhc backend join-points));
  - static_con: a con of atoms, its var evaluated;
  - static_pap: a pap of an own fun, its var evaluated: a use is not
    forced;
  - caf: a thunk (a CAF) of the rhs, its var not evaluated. An alias
    top (under type lams: a var, a type app or cast of one, an erased
    worker of one) is a thunk too, but a call of it in the module
    calls its target (top-alias, Note [Alias tops] in (vhc backend
    lower-env); D221 (7)). An atom use names the alias;
  - unlifted: an addr top bound to a string literal is the rhs string
    of its index (ir.chr Note [Strings]). It shares the index with the
    str atoms of the same bytes.
  A rec needs nothing more: tops are globals, so a CAF, a con or a
  pap names its group's tops by name. Static cycles (ys = x : ys) are
  codegen's (Note [Top kinds]). A nonrec top whose body is a call of
  itself on its own params, with no dictsel mark, raises (Note [Unary
  class magic]).
  |#

  #| Note [Unboxed tuples]

  Lowering flattens unboxed tuples by type (D89, GHC's Unarise). No IR
  var has a tuple rep:
  - A Core binder of tuple rep has a var per leaf (flat-reps in (vhc
    backend rep)), zero leaves too (zero-width vars, D33): its how is
    multi, the leaves' atoms. A fun param is as many params, so the IR
    arity is the rep-width sum the iface's fun N has. A leaf is
    evaluated only when not lifted: tuple parts are lazy (IO's return,
    readMutVar#).
  - An arg of tuple rep (from the slot, or expr-rep) is its atoms: a
    multi var's, a saturated unboxed worker's args, else let-values
    (fresh leaves) = arg in the app. A tuple slot ignores strict.
  - A saturated unboxed worker is values of its args' atoms. Fewer
    args: an eta fun (GHC's CorePrep). A multi var used alone is values
    of its atoms. values atoms are never forced.
  - (##) is the atom void (zero, not values ()). Top kinds still
    take it as no atom (Note [Top kinds] in (vhc backend rep)).
  - let b = rhs, b of tuple rep: b is bound to the atoms, the same
    three ways. No IR binding but the let-values.
  - case scrut of b { (# x, y #) -> rhs } has no case node (GHC's
    elimCase): b is bound to scrut's atoms, each alt binder to its
    slice (an alias, or a multi); a let-values binds the alt binders'
    own vars. A default-only alt binds b alone. No alts is EmptyCase:
    the scrut's atoms, then case void of []. case u of (##) -> rhs is
    the scrut's eval, then rhs.
  - A con with a tuple REPARG has the leaves as atoms, its acon a var
    per leaf.
  A let-values binder is evaluated only when not lifted, from a call
  or a prim alike (D123 amended). The return convention is codegen's
  (ir.chr Note [Multiple values]); lowering writes every leaf.
  Differences from GHC: GHC drops zero leaves in tuples, and keeps one
  void for an all-zero binder.
  A sum is flattened the same way: its leaves are its slots (Note
  [Unboxed sums]). ubx-rep? says which reps are flattened.
  |#

  #| Note [Unboxed sums]

  A port of GHC.Stg.Unarise (GHC 9.14.1): mkUbxSum, elimCase,
  unariseSumAlts, mapSumIdBinders, mkDefaultLitAlt. The slots are
  GHC's too (Note [Unboxed sum slots] in (vhc backend rep)).
  - A value of a sum rep (sum word …) is one atom per slot, the tag
    first. A sum binder is bound multi to them, as a tuple's leaves
    (Note [Unboxed tuples]): params, args, lets, let-values, a con's
    sum REPARG (its lifted slots lazy, even when strict).
  - The worker of alternative K applied to x (mkUbxSum): the tag (num
    word K), then per slot the leaf of x that sum-layout puts there,
    or a dummy. A leaf of another rep than its slot's is cast first:
    eval c = (atom x) in …, c of the slot's rep (ir.chr Note [eval of
    an atom]). A saturated worker app in tail position is values of
    these atoms; as an arg or a let rhs it gives the atoms. A bare
    worker is an eta fun. The sum rep comes from the arg's slot or
    the let's binder, else from the worker's TYPE.
  - case s of b { alts }, b of sum rep: b is bound to s's atoms (as
    for a tuple). No alts is EmptyCase: case tag of [] (Note [Empty
    case] in ir.chr). A default alone is its rhs. Else case tag of
    alts: acon K is the alit (num word K), its binder bound to its field's
    atoms (mapSumIdBinders): per leaf the atom of its slot, cast to
    the leaf's rep when it differs. A zero leaf, or a zero field, is
    void. With no default the first alt becomes it (mkDefaultLitAlt).
  Differences from GHC:
  - The tag is a word literal (GHC: an Int# literal in a word slot).
  - A dummy of a pointer slot is void cast to the slot's rep: eval
    c = (atom void) in …, c evaluated (GHC: absentSumFieldError).
    So void in values is always a zero leaf, and codegen can drop
    it by its rep, also in a fun body where no binder reps are
    known (D214).
  - A cast is an eval of an atom, no cast primop: in Scheme every
    Int, Word and Addr width is an exact integer, so it is the
    identity. Casts at construction stay, so an atom's rep is its
    slot's (for the IR lint).
  - A lone acon alt binds its field by the layout over the slots
    after the tag, from any scrutinee. GHC does it only when the
    scrutinee's atoms are known (elimCase), and passes the tag in
    with the slots there, so a word field would take the tag's
    slot. Else it makes case tag of default.
  - A top like foo = D (# | x #) stays a CAF (GHC 9.14 makes a static
    con after unarisation, #25166). core-iface says caf too.
  |#

  #| Note [Unsupported in M2]

  What no M2 task lowers raises "unsupported in M2: …"
  (unsupported-m2 in (vhc backend lower-env)): a string alit, a SIMD
  primop, a con of a type whose kind gives no rep (a
  levity-polymorphic data type), a continuation-style primop with a
  result of more than one value (Note [Primops]; GHC doesn't support
  it, #21868), and the foreign calls and labels of Note [Foreign
  calls]. Those are the user's code, so a diag (exit 1, D191 (7) 6).
  Every other raise is an internal error (exit 2): Lint-clean Core is
  the input, so it is a bug.

  These are raised, not returned as diags: they are found deep in the
  lowering of an expr, and passing a result back up every function
  would cost more than it gives. try-lower-vcore turns the raise into
  data: the message and the index of the entry, so vhc-backend
  compile puts the diag at the entry's line. Its guard is lowering's
  edge. Only the first such
  construct of a module is reported: an aborted entry leaves its
  locals in the env, so going on with the next entry is not safe.
  |#

  ;;; Modules

  ;; The IR module of the vcore v, compiled against imports (the
  ;; ifaces of (vhc backend imports): make-lower-env). Raises on a
  ;; construct M2 does not lower (Note [Unsupported in M2]).
  (define (lower-vcore v imports)
    (lower-module! (make-lower-env v imports) v (box 0)))

  ;; The IR module of the vcore v, or the first construct M2 does not
  ;; lower (Note [Unsupported in M2]). Other raises go through.
  (define (try-lower-vcore v imports)
    (let ([env (make-lower-env v imports)]
          [at (box 0)])
      (guard (c [(unsupported-m2? c)
                 (lower:make-unsupported (unbox at) (condition-message c))])
        (lower:make-lowered (lower-module! env v at)))))

  ;; The IR module of v, env its env. at: set to the index of each
  ;; entry before it is lowered.
  (define (lower-module! env v at)
    (let* ([h (cf:vcore-header v)]
           [tops (lower-binds! env (cf:vcore-binds v) at 0)]
           [fexports (lower-fexports! env v at)])
      (join-points
       (ir:make-module (core:header-unit h) (core:header-module h)
                       (core:flags-level (core:header-flags h))
                       (core:header-exports h)
                       (cf:vcore-decls v)
                       tops
                       (collected-strings env)
                       (collected-capis env)
                       fexports))))

  ;; The fexport entries of v, in order (Note [Foreign exports]). at
  ;; gets the index of the entry that binds each one's NAME before it
  ;; is lowered, so a diag goes at that line. In order, so the first
  ;; bad fexport gives the diag.
  (define (lower-fexports! env v at)
    (let loop ([fxs (cf:vcore-fexports v)])
      (if (null? fxs)
          '()
          (let ([fx (car fxs)])
            (set-box! at (bind-index (cf:vcore-binds v) (core:fexport-name fx)))
            (let ([x (fexport-entry env fx)])
              (cons x (loop (cdr fxs))))))))

  ;; The index of the entry of bs that binds the e name `name`.
  (define (bind-index bs name)
    (let loop ([bs bs] [k 0])
      (cond
        [(null? bs) (error 'bind-index "fexport of no own top" name)]
        [(binds-name? (car bs) name) k]
        [else (loop (cdr bs) (+ k 1))])))

  ;; Does the entry b bind the e name `name`?
  (define (binds-name? b name)
    (match b
      [(core:nonrec bndr _) (same-e-name? (bndr-name bndr) name)]
      [(core:rec defs)
       (exists (lambda (d) (same-e-name? (bndr-name (core:def-bndr d)) name)) defs)]))

  ;; Are a and b the same e name?
  (define (same-e-name? a b)
    (match a
      [(core:e u m o)
       (match b
         [(core:e u2 m2 o2) (and (string=? u u2) (string=? m m2) (string=? o o2))]
         [(core:l _ _) #f])]
      [(core:l _ _) #f]))

  ;; The tops of the entries bs, in order, k the index of the first.
  ;; at gets the index of the entry being lowered. let* keeps the
  ;; effects (fresh serials, errors) in entry order.
  (define (lower-binds! env bs at k)
    (cond
      [(null? bs) '()]
      [else
       (set-box! at k)
       (let* ([ts (lower-bind env (car bs))]
              [rest (lower-binds! env (cdr bs) at (+ k 1))])
         (append ts rest))]))

  ;; The tops of one entry, in order.
  (define (lower-bind env b)
    (begin-entry! env b)
    (match b
      [(core:nonrec bndr rhs) (list (lower-top env bndr rhs))]
      [(core:rec defs) (lower-defs env defs)]))

  ;; The tops of a top rec, one per def, each as a nonrec top is
  ;; (Note [Tops]).
  (define (lower-defs env defs)
    (cond
      [(null? defs) '()]
      [else
       (let* ([d (car defs)]
              [t (top-info env (core:def-bndr d))]
              [top (ir:make-top (topinfo-var t)
                                (lower-top-rhs env t (core:def-bndr d) (core:def-rhs d)))]
              [rest (lower-defs env (cdr defs))])
         (cons top rest))]))

  ;; The nonrec top bndr = rhs. See Note [Tops].
  (define (lower-top env bndr rhs)
    (let-values ([(bndrs body) (peel rhs)])
      (when (and (self-call? (bndr-name bndr) bndrs body)
                 (not (unary-op? env (bndr-name bndr))))
        (error 'lower-top "selector without a dictsel mark" (bndr-name bndr)))
      (let ([t (top-info env bndr)])
        (ir:make-top (topinfo-var t) (lower-top-rhs env t bndr rhs)))))

  ;; The rhs of the top bndr = rhs, t its topinfo, built by its kind
  ;; (Note [Top kinds] in (vhc backend rep)).
  (define (lower-top-rhs env t bndr rhs)
    (let-values ([(bndrs body) (peel rhs)])
      (match (topinfo-kind t)
        [(iface:fun _) (lower-fun env bndrs body)]
        [(iface:static_con _)
         (bind-tyvars! env bndrs)
         (let ([c (static-con env (ucm-strip env body))])
           (unbind-tyvars! env bndrs)
           c)]
        [(iface:static_pap _) (static-pap env body)]
        [(iface:caf) (ir:make-thunk (lower-tail env rhs))]
        [(iface:unlifted) (string-top env bndr rhs)])))

  ;; The string rhs of the unlifted top bndr = rhs: top-kind said it is
  ;; an addr bound to a string literal.
  (define (string-top env bndr rhs)
    (match rhs
      [(core:lit (core:string bv)) (ir:make-string (string-index env bv))]
      [else (error 'string-top "unlifted top that is not a string" (bndr-name bndr))]))

  ;; Is body (after peel, bndrs its lam binders) a call of name with
  ;; exactly its own value params, in order? For a nonrec top that is
  ;; a selector with no mark (Note [Unary class magic]).
  (define (self-call? name bndrs body)
    (let-values ([(head args) (collect-app body)])
      (let ([h (head-name head)]
            [ps (map bndr-name (filter value-bndr? bndrs))])
        (and h
             (same-e? h name)
             (pair? ps)
             (= (length args) (length ps))
             (for-all (lambda (a p)
                        (match a
                          [(core:var n) (same-l? n p)]
                          [else #f]))
                      args ps)))))

  (define (same-e? a b)
    (match a
      [(core:e u m o)
       (match b
         [(core:e u2 m2 o2) (and (string=? o o2) (string=? m m2) (string=? u u2))]
         [(core:l _ _) #f])]
      [(core:l _ _) #f]))

  (define (same-l? a b)
    (match a
      [(core:l o n)
       (match b
         [(core:l o2 n2) (and (= n n2) (string=? o o2))]
         [(core:e _ _ _) #f])]
      [(core:e _ _ _) #f]))

  (define (top-info env bndr)
    (or (lookup-top env (bndr-name bndr))
        (error 'top-info "top-level binder not in the env" bndr)))

  ;; The con of a static_con top's body (Note [Top kinds] in (vhc
  ;; backend rep) says why its args are atoms and its strict ones
  ;; values).
  (define (static-con env body)
    (let-values ([(head args) (collect-app body)])
      (let* ([name (or (head-name head) (error 'static-con "no var head" body))]
             [cr (or (lookup-con env name) (error 'static-con "no con" name))]
             [vals (worker-args cr args)]
             [atoms (or (trivial-args env vals) (error 'static-con "no atom" body))])
        (unless (args-fit? env vals (con-slots cr))
          (error 'static-con "strict arg that is not a value" body))
        (ir:make-con (cr-name cr) atoms))))

  ;; The pap of a static_pap top's body: an own fun under-applied to
  ;; atoms (Note [Top kinds] in (vhc backend rep)).
  (define (static-pap env body)
    (let-values ([(head args) (collect-app body)])
      (let* ([name (or (head-name head) (error 'static-pap "no var head" body))]
             [atoms (or (trivial-args env args) (error 'static-pap "no atom" body))])
        (match (how-of env name)
          [(lower:known_fun n)
           (if (< 0 (length args) n)
               (ir:make-pap (var-of env name) atoms)
               (error 'static-pap "not under-applied" body))]
          [(lower:alias _) (error 'static-pap "no known fun" name)]
          [(lower:multi _) (error 'static-pap "no known fun" name)]
          [(lower:unknown) (error 'static-pap "no known fun" name)]))))

  ;; The atoms of args when each one is trivial, else none.
  (define (trivial-args env args)
    (cond
      [(null? args) (some '())]
      [else
       (let ([a (trivial env (car args))]
             [rest (trivial-args env (cdr args))])
         (and a rest (some (cons a rest))))]))

  ;;; Binders

  ;; The fun of the lam binders bndrs over body (after peel). Type
  ;; binders go (they stay in scope for their kinds); the params are
  ;; in scope in the body only. A tuple param is a param per leaf (Note
  ;; [Unboxed tuples]).
  (define (lower-fun env bndrs body)
    (let* ([vbs (filter value-bndr? bndrs)]
           [groups (bind-params! env vbs)])
      (bind-tyvars! env bndrs)
      (let ([body2 (lower-tail env body)])
        (unbind-tyvars! env bndrs)
        (for-each (lambda (b vs) (unbind-param! env b vs)) vbs groups)
        (ir:make-fun (concat groups) body2 #f))))

  ;; The IR params of each value binder of vbs, in order, each one
  ;; bound unknown (bind-param!).
  (define (bind-params! env vbs)
    (cond
      [(null? vbs) '()]
      [else
       (let* ([vs (bind-param! env (car vbs))]
              [rest (bind-params! env (cdr vbs))])
         (cons vs rest))]))

  ;; The IR params of the value binder b, bound unknown: its var, or a
  ;; fresh leaf per component when b is a tuple or a sum (its slots),
  ;; b bound multi.
  (define (bind-param! env b)
    (let ([rep (bndr-rep b)])
      (if (ubx-rep? rep)
          (let ([vs (fresh-leaves env (head-occ (bndr-name b)) rep)])
            (bind-leaves! env b vs)
            vs)
          (let ([v (bndr->var b)])
            (bind-id! env b v lower:unknown)
            (list v)))))

  ;; Takes the value binder b out of scope, vs its IR params.
  (define (unbind-param! env b vs)
    (for-each (lambda (v) (unbind-local! env v)) vs)
    (when (ubx-rep? (bndr-rep b))
      (unbind-local! env (multi-var b))))

  ;; The lists xss appended.
  (define (concat xss)
    (fold-right append '() xss))

  ;; The var of a scalar value binder: evaluated when not lifted. A
  ;; cobndr is zero-width (D29). A tuple or sum binder has none (Note
  ;; [Unboxed tuples]).
  (define (bndr->var b)
    (match b
      [(core:id name _ rep _)
       (let ([scalar (lambda () (ir:make-var name rep #t))])
         (match rep
           [(core:lifted) (ir:make-var name rep #f)]
           [(core:unlifted) (scalar)]
           [(core:int) (scalar)]
           [(core:int8) (scalar)]
           [(core:int16) (scalar)]
           [(core:int32) (scalar)]
           [(core:int64) (scalar)]
           [(core:word) (scalar)]
           [(core:word8) (scalar)]
           [(core:word16) (scalar)]
           [(core:word32) (scalar)]
           [(core:word64) (scalar)]
           [(core:addr) (scalar)]
           [(core:float) (scalar)]
           [(core:double) (scalar)]
           [(core:zero) (scalar)]
           [(core:tuple _) (error 'bndr->var "scalar binder of tuple rep" b)]
           [(core:sum _) (error 'bndr->var "scalar binder of sum rep" b)]))]
      [(core:cobndr name _) (ir:make-var name core:zero #t)]
      [(core:tybndr name _) (error 'bndr->var "type binder" name)]))

  ;;; Expressions

  ;; e in tail position: its value is in WHNF (D123). A lifted var
  ;; that is not known-evaluated is forced: Note [Tail force] in
  ;; ir.chr. Only the node e lowers to is looked at, so callers lower
  ;; every tail position with lower-tail, never lower-expr: fun and
  ;; thunk bodies, let, letrec and eval bodies, alt rhss. e lowers
  ;; with the lazy-floats mode off (Note [Recursive lets]).
  (define (lower-tail env e)
    (let* ([old (lazy-floats-off! env)]
           [x (tail-force env (lower-expr env e))])
      (restore-lazy-floats! env old)
      x))

  ;; The IR expr x in tail position: forced when it is a use of a var
  ;; that may be a thunk.
  (define (tail-force env x)
    (match x
      [(ir:atom (ir:use v))
       (if (unforced? v)
           (let ([y (fresh! env "y" core:lifted #t)])
             (ir:make-eval y x (ir:make-atom (ir:make-use y))))
           x)]
      [else x]))

  ;; e anywhere. Its value may be a thunk.
  (define (lower-expr env e)
    (let ([a (trivial env e)])
      (if a
          (ir:make-atom a)
          (match e
            [(core:var _) (lower-app env e)]
            [(core:lit l) (lower-lit env l)]
            [(core:app _ _) (lower-app env e)]
            [(core:lam _ _) (lower-lam env e)]
            [(core:let b body) (lower-let env b body)]
            [(core:case scrut b _ alts) (lower-case env scrut b alts)]
            [(core:cast inner _) (lower-expr env inner)]
            [(core:tyarg _) (error 'lower-expr "tyarg outside an argument position" e)]
            [(core:coarg _) (error 'lower-expr "coarg that is not an atom" e)]
            [(core:fcall _ _ _ _ _)
             (lower-fcall-app env e e '() (lambda (rhs) (bind-result env rhs)))]))))

  ;; A literal that is not an atom: only an fwrapper label whose TYPE
  ;; has no signature, unsupported in M2.
  (define (lower-lit env l)
    (match l
      [(core:num _ _) (error 'lower-lit "literal that should be an atom" l)]
      [(core:bignat _) (error 'lower-lit "literal that should be an atom" l)]
      [(core:char _) (error 'lower-lit "literal that should be an atom" l)]
      [(core:string _) (error 'lower-lit "literal that should be an atom" l)]
      [(core:nulladdr) (error 'lower-lit "literal that should be an atom" l)]
      [(core:label name _)
       (if (fwrapper-label? env name)
           (unsupported-m2 (wrapper-problem env name) l)
           (error 'lower-lit "literal that should be an atom" l))]))

  ;;; Applications

  ;; Where an arg goes: the param's rep (none when unknown), and
  ;; strict? when it is a strict field (Note [ANF and floats]).
  (define-record-type slot
    (fields rep strict?)
    (sealed #t))

  ;; An app, or a bare worker, in expression position. See Note
  ;; [Applications].
  (define (lower-app env e)
    (let-values ([(head args) (collect-app e)])
      ;; A cond, not a match on head: only a var and an fcall head
      ;; differ from the rest.
      (let ([name (head-name head)])
        (cond
          [name (lower-var-app env e name args)]
          [(core:fcall? head)
           (lower-fcall-app env e head args (lambda (rhs) (bind-result env rhs)))]
          [(null? args) (lower-expr env head)]
          [else (lower-head-app env head args)]))))

  ;; name applied to args (none for a bare worker).
  (define (lower-var-app env e name args)
    (let ([cr (lookup-con env name)]
          [x (lookup-ext env name)])
      (cond
        [(and x (makestatic-id? name))
         (error 'lower-var-app "makeStatic not floated: run float-statics first" e)]
        [(and cr (erased-con? cr) (pair? args))
         ;; Note [Unary class magic]. The worker has no TYPE for slots.
         (lower-ucm-app env (car args) (cdr args) (unknown-slots (cdr args)))]
        [cr (lower-con env cr args (lambda (rhs) (bind-result env rhs)))]
        [(unboxed-worker env name)
         => (lambda (w)
              (lower-ubx-worker env e name w args (lambda (rhs) (bind-result env rhs))))]
        [(and x (core:worker? (extinfo-kind x)))
         (error 'lower-var-app "worker with no constructor" e)]
        [(lookup-prim-head env name)
         => (lambda (h)
              (lower-prim-app env e h name args (lambda (rhs) (bind-result env rhs))))]
        [else
         ;; An alias acts as its target. Its slots come from its own TYPE.
         (let ([target (alias-target env name)]
               [full (full-args e)]
               [n (length args)])
           (cond
             ;; Before the how-of dispatch: an own selector is a known
             ;; fun, and a call of it loops (Note [Unary class magic]).
             [(and (> n 0) (unary-op? env target))
              (lower-ucm-app env (car args) (cdr args)
                             (cdr (callee-slots env name full n)))]
             [else
              (match (how-of env target)
                [(lower:alias _) (error 'lower-var-app "alias of a literal applied" e)]
                [(lower:multi atoms)
                 (if (= n 0)
                     (ir:make-values atoms)
                     (error 'lower-var-app "unboxed tuple applied" e))]
                [(lower:known_fun k) (lower-known env target name full k args)]
                [(lower:unknown)
                 (let ([slots (callee-slots env name full n)]
                       [k (imported-fun-arity env target)])
                   (if (and k (> n 0))
                       (lower-imported env target k slots args)
                       (lower-apply env (var-of env target) slots args)))])]))])))

  ;; d, the field of an erased con or a unary dictionary, applied to
  ;; rest in slots (Note [Unary class magic]): d itself when rest is
  ;; empty, else a call of d when it is a known fun, else an apply of
  ;; d's value. A d headed by a prim head is applied to rest (the
  ;; DataToTag merge, Note [Magic ids]).
  (define (lower-ucm-app env d rest slots)
    (let ([s (ucm-strip env d)])
      (if (and (pair? rest) (prim-headed? env s))
          (lower-app env (core:make-app s rest))
          (lower-ucm-apply env d rest slots))))

  ;; Is e an app (or a var) whose head is a prim head (lookup-prim-head)?
  (define (prim-headed? env e)
    (let-values ([(head args) (collect-app e)])
      (let ([name (head-name head)])
        (and name (some? (lookup-prim-head env name))))))

  ;; lower-ucm-app with no merge.
  (define (lower-ucm-apply env d rest slots)
    (let ([x (lower-expr env d)])
      (cond
        [(null? rest) x]
        [else
         (match x
           [(ir:atom (ir:use v))
            ;; An own alias top (e.g. a unary dictionary $fC = C:UC @T
            ;; $cop) acts as its target (Note [Tops]). The args past
            ;; its arity keep the caller's slots when they know the rep:
            ;; f's own TYPE has no type args here.
            (let* ([g (ir:var-name v)]
                   [t (top-alias env g)]
                   [f (or t g)]
                   [fv (if t (var-of env f) v)])
              (match (how-of env f)
                [(lower:known_fun k)
                 (lower-known-with env f k rest
                                   (lambda ()
                                     (let ([own (callee-slots env f rest (length rest))])
                                       (map known-slot (list-tail slots k)
                                            (list-tail own k)))))]
                [(lower:alias _) (error 'lower-ucm-app "alias atom" d)]
                [(lower:multi _) (error 'lower-ucm-app "unboxed tuple applied" d)]
                [(lower:unknown)
                 (let ([k (imported-fun-arity env f)])
                   (if k
                       (lower-imported env f k slots rest)
                       (lower-apply env fv slots rest)))]))]
           [else
            (let ([h (fresh! env "h" core:lifted #t)])
              (ir:make-eval h x (lower-args env rest slots
                                            (lambda (as) (ir:make-apply h as)))))])])))

  ;; The worker of cr applied to args. Its rhs goes to build: a con
  ;; when saturated, an eta-expanded fun when not.
  (define (lower-con env cr args build)
    (let* ([vals (worker-args cr args)]
           [n (length vals)]
           [m (con-arity cr)])
      (cond
        [(erased-con? cr)
         ;; Applied, it is its arg: lower-var-app, ucm-strip.
         (if (= n 0)
             (build (erased-eta env cr))
             (error 'lower-con "erased worker applied" (cr-name cr)))]
        [(= n m)
         (lower-args env vals (con-slots cr)
                     (lambda (atoms) (build (ir:make-con (cr-name cr) atoms))))]
        [(< n m)
         (lower-args env vals (given-slots cr n)
                     (lambda (atoms) (build (eta-fun env cr n atoms))))]
        [else (error 'lower-con "worker applied to too many args" (cr-name cr))])))

  ;; The value args of cr's worker without the coargs of the con's
  ;; existential cobndrs (con-ex-cos): they come first and fill no
  ;; field. Fewer args than those is not lowered.
  (define (worker-args cr args)
    (let ([k (con-ex-cos cr)])
      (if (< (length args) k)
          (error 'worker-args "worker short of its existential coargs" (cr-name cr))
          (list-tail args k))))

  ;; The fun of an under-applied worker: a param per missing arg (a
  ;; leaf per component of a tuple or sum), the con in the body. atoms
  ;; are the given args, n of them in Core. Strict fields are forced in
  ;; the body, when the fun is called; a tuple or sum field's leaves
  ;; are not.
  (define (eta-fun env cr n atoms)
    (let* ([params (fresh-params env (list-tail (con-arg-reps cr) n))]
           [body (force-atoms env (append atoms (map ir:make-use params))
                              (flat-stricts cr)
                              (lambda (as)
                                (bind-result env (ir:make-con (cr-name cr) as))))])
      (ir:make-fun params body #f)))

  ;; The strict flag of each leaf of cr's REPARGs: a scalar REPARG's
  ;; own, #f for each leaf of a tuple or sum one (its lifted leaves may
  ;; be thunks).
  (define (flat-stricts cr)
    (concat (map (lambda (r)
                   (let ([rep (core:reparg-rep r)])
                     (if (ubx-rep? rep)
                         (make-list (rep-width rep) #f)
                         (list (core:reparg-strict r)))))
                 (core:con-repargs (conref-con cr)))))

  ;; A bare erased worker: fun (eta) eta, the identity, with the tail
  ;; force (Note [Unary class magic]).
  (define (erased-eta env cr)
    (let* ([rep (car (con-arg-reps cr))]
           [g (car (fresh-groups env (list rep)))])
      (ir:make-fun g (group-expr env rep (map ir:make-use g)) #f)))

  ;; name, a known fun of arity n, applied to args: a call, a pap, or
  ;; a call then an apply of the rest. The rest's slots come from the
  ;; TYPE of head, the name that is applied (name, or an alias of it),
  ;; and full, the args with the type args.
  (define (lower-known env name head full n args)
    (lower-known-with env name n args
                      (lambda ()
                        (list-tail (callee-slots env head full (length args)) n))))

  ;; lower-known, more giving the slots of the args past n.
  (define (lower-known-with env name n args more-slots)
    (let ([f (var-of env name)]
          [slots (map lazy-slot (param-reps-of env name))]
          [m (length args)])
      (cond
        [(< m n) (lower-pap env f (list-head slots m) args
                            (lambda (rhs) (bind-result env rhs)))]
        [(= m n) (lower-args env args slots (lambda (as) (ir:make-call f as)))]
        [else
         ;; Split by Core args: a tuple arg has several atoms.
         (let ([more (more-slots)])
           (lower-args env (list-head args n) slots
                       (lambda (as)
                         (lower-args env (list-tail args n) more
                                     (lambda (rest)
                                       (apply-result env (ir:make-call f as)
                                                     rest))))))])))

  ;; eval r = x in apply r rest: the value of x, a call or a prim,
  ;; applied to the extra atoms of an over-application. Every arg is
  ;; bound before x runs, left to right (GHC: right to left).
  (define (apply-result env x rest)
    (let ([r (fresh! env "r" core:lifted #t)])
      (ir:make-eval r x (ir:make-apply r rest))))

  ;; f, an imported fun of arity n, applied to args in slots. By the m
  ;; atoms of the args: a call when m = n, a pap when m < n, else a
  ;; call of the first n and an apply of the rest (Note [Imported
  ;; functions] in (vhc backend lower-env)). Every arg is bound first.
  (define (lower-imported env f n slots args)
    (let ([v (var-of env f)])
      (lower-args env args slots
                  (lambda (as)
                    (let ([m (length as)])
                      (cond
                        [(= m n) (ir:make-call v as)]
                        [(< m n) (bind-result env (ir:make-pap v as))]
                        [else (apply-result env (ir:make-call v (list-head as n))
                                            (list-tail as n))]))))))

  ;; The pap of f to args, given to build.
  (define (lower-pap env f slots args build)
    (lower-args env args slots (lambda (as) (build (ir:make-pap f as)))))

  ;; v applied to args in slots, v not a known fun: an apply. Its fn
  ;; is in WHNF, so v is forced first when it may be a thunk.
  (define (lower-apply env v slots args)
    (if (unforced? v)
        (let ([h (fresh! env "h" core:lifted #t)])
          (ir:make-eval h (ir:make-atom (ir:make-use v))
                        (lower-args env args slots (lambda (as) (ir:make-apply h as)))))
        (lower-args env args slots (lambda (as) (ir:make-apply v as)))))

  ;; head, not a var, applied to args: eval h = head in apply h args.
  ;; The head has no TYPE to give slots.
  (define (lower-head-app env head args)
    (let* ([x (lower-expr env head)]
           [h (fresh! env "h" core:lifted #t)])
      (ir:make-eval h x
                    (lower-args env args (unknown-slots args)
                                (lambda (as) (ir:make-apply h as))))))

  ;;; Primops

  ;; name, a head of its own (lookup-prim-head), applied: e is the app,
  ;; args its value args. A rhs (the eta fun of an under-applied
  ;; primop) goes to build. See Note [Primops].
  (define (lower-prim-app env e h name args build)
    (match h
      [(lower:primop op) (lower-primop env op name (full-args e) args build)]
      [(lower:pseudo op)
       (cond
         [(seq-op? op) (lower-seq env op name (full-args e) args build)]
         [(coerce-op? op)
          (lower-identity env name (full-args e) (p:pseudoop-arity op) args build)]
         [else (error 'lower-prim-app "pseudoop value applied" (p:pseudoop-occ op))])]
      [(lower:unsafe_coerce)
       (let ([full (full-args e)])
         (unless (coerce-reps-agree? env name full)
           (unsupported-m2 "unsafeCoerce# across reps" e))
         (lower-identity env name full unsafe-coerce-arity args build))]
      [(lower:nospec) (lower-identity env name (full-args e) nospec-arity args build)]))

  ;; Is op seq, coerce? A test on occs, not a type: the pseudoops are
  ;; GHC's list (primop-table.sls), and the others are values
  ;; (realWorld#, …), atoms in var-atom.
  (define (seq-op? op) (string=? (p:pseudoop-occ op) "seq"))
  (define (coerce-op? op) (string=? (p:pseudoop-occ op) "coerce"))

  ;; unsafeCoerce# and nospec take one value arg.
  (define unsafe-coerce-arity 1)
  (define nospec-arity 1)

  ;; Do the a and b of unsafeCoerce# (name) at the type args in full
  ;; have the same rep? Unknown is no.
  (define (coerce-reps-agree? env name full)
    (let* ([ty (or (type-of env name) (error 'coerce-reps-agree? "no TYPE" name))]
           [rs (inst-reps env ty full 1)]
           [a (car rs)]
           [b (cadr rs)])
      (and a b (rep=? a b))))

  ;; The primop op, name its extid, applied to args (full: with the
  ;; type args): the prim, an eta fun given to build, or the prim then
  ;; an apply of the rest.
  (define (lower-primop env op name full args build)
    (when (one-value-primop? op)
      (one-value! env op name full))
    (let* ([m (p:primop-arity op)]
           [n (length args)]
           [reps (prim-reps env op name full (max m n))]
           [slots (arg-slots env (list-head reps n) args)])
      (cond
        [(= n m) (lower-args env args slots (lambda (as) (prim-build env op full as)))]
        [(< n m)
         (lower-args env args slots
                     (lambda (as) (build (prim-eta env op full as (list-tail reps n)))))]
        [else
         ;; Split by Core args, as in lower-known.
         (lower-args env (list-head args m) (list-head slots m)
                     (lambda (as)
                       (lower-args env (list-tail args m) (list-tail slots m)
                                   (lambda (rest)
                                     (apply-result env (prim-build env op full as)
                                                   rest)))))])))

  ;; The result of the primop op (name its extid, full its args with
  ;; the type args) must be one value: more than one non-zero leaf is
  ;; unsupported. A rep with an unknown part passes: the IR lint
  ;; checks it (Note [Primops]).
  (define (one-value! env op name full)
    (let* ([m (p:primop-arity op)]
           [ty (or (type-of env name)
                   (error 'one-value! "prim head with no TYPE" name))]
           [r (list-ref (inst-reps env ty full m) m)])
      (when r
        (let ([n (length (filter (lambda (x) (not (core:zero? x))) (flat-reps r)))])
          (when (> n 1)
            (unsupported-m2
             (string-append (p:primop-occ op)
                            " with a result of more than one value (#21868)")
             name))))))

  ;; The fun of an under-applied primop: a param per missing arg (reps,
  ;; which must be known), the prim of atoms and the params in its body.
  (define (prim-eta env op full atoms reps)
    (let* ([params (fresh-params env (known-reps reps eta-unknown (p:primop-occ op)))]
           [body (prim-build env op full (append atoms (map ir:make-use params)))])
      (ir:make-fun params body #f)))

  ;; The message of an eta param whose rep is unknown.
  (define eta-unknown "eta param of unknown rep")

  ;; reps, each one known, else a bug: what says whose, x is the
  ;; irritant. cond's => and not (or r (error …)): the checker types
  ;; that or as bool when no context says rep.
  (define (known-reps reps what x)
    (map (lambda (r)
           (cond
             [r => (lambda (y) y)]
             [else (error 'known-reps what x)]))
         reps))

  ;; Lazy slots of reps, side by side with args. An unknown rep is the
  ;; arg's own (expr-rep), when it tells.
  (define (arg-slots env reps args)
    (map (lambda (r a) (make-slot (or r (expr-rep env a)) #f)) reps args))

  ;; The reps of the first n params of the primop op (name its extid,
  ;; full the args with the type args), none where unknown: the
  ;; table's when mono, else the TYPE's, instantiated. When both tell,
  ;; they must agree (Note [Primops]).
  (define (prim-reps env op name full n)
    (head-reps env (p:primop-args op) (p:primop-occ op) name full n))

  ;; prim-reps of a head whose table entry (occ) has the param reps
  ;; preps: '() when it has no entry (unsafeCoerce#).
  (define (head-reps env preps occ name full n)
    (let* ([ty (or (type-of env name) (error 'head-reps "prim head with no TYPE" name))]
           [inst (list-head (inst-reps env ty full n) n)])
      (let loop ([preps preps] [inst inst])
        (cond
          [(null? inst) '()]
          [(null? preps) (cons (car inst) (loop '() (cdr inst)))]
          [else
           (let ([r (prep-rep (car preps))]
                 [t (car inst)])
             (when (and r t (not (rep=? r t)))
               (error 'head-reps "the table and the TYPE disagree" occ))
             (cons (or r t) (loop (cdr preps) (cdr inst))))]))))

  ;; The saturated primop op on atoms (full: the app's args with the
  ;; type args). tagToEnum# and dataToTag*# have their own builders.
  ;; The table's occs are the names of the ops (Note [Primops]), so the
  ;; test is on them: a lower:head per op would copy the table.
  (define (prim-build env op full atoms)
    (let ([occ (p:primop-occ op)])
      (cond
        [(string=? occ "tagToEnum#") (tag-to-enum env op full (car atoms))]
        [(or (string=? occ "dataToTagSmall#") (string=? occ "dataToTagLarge#"))
         (data-to-tag env op full (car atoms))]
        [else (prim-node op atoms)])))

  ;; prim (primop OCC) atoms, with the table's effect and out_of_line.
  (define (prim-node op atoms)
    (ir:make-prim (ir:make-primop (p:primop-occ op)) atoms (p:primop-effect op)
                  (p:primop-out_of_line op)))

  ;; tagToEnum# @T x: eval r = (atom x) in (atom r), r lifted. T must
  ;; be an enumeration (Note [Primops]).
  (define (tag-to-enum env op full x)
    (let ([d (type-arg-decl env full 0 op)])
      (unless (enum-decl? d)
        (error 'tag-to-enum "tagToEnum# at a type that is no enumeration"
               (type-arg full 0 op)))
      (let ([r (fresh! env "r" core:lifted #t)])
        (ir:make-eval r (ir:make-atom x) (ir:make-atom (ir:make-use r))))))

  ;; Is d a data decl whose cons (at least one) have no REPARG and no
  ;; existential (GHC's isEnumerationTyCon)?
  (define (enum-decl? d)
    (match d
      [(core:data _ _ _ cs)
       (and (pair? cs)
            (for-all (lambda (c)
                       (and (null? (core:con-repargs c)) (null? (core:con-ex c))))
                     cs))]
      [else #f]))

  ;; dataToTag*# @l @T x: 0 when T's one con is a box (eval x first
  ;; when it may be a thunk), else the prim. At a type variable it is
  ;; the prim too (Note [Primops]).
  (define (data-to-tag env op full x)
    (let* ([t (type-arg full 1 op)]
           [box? (match t
                   [(core:tv _) #f]
                   [else (box-decl? (type-decl env t op))])]
           [zero (ir:make-atom (ir:make-lit (core:make-num core:int 0)))])
      (if box?
          (match x
            [(ir:use v)
             (if (unforced? v)
                 (ir:make-eval (fresh! env "y" (ir:var-rep v) #t) (ir:make-atom x) zero)
                 zero)]
            [(ir:lit _) zero]
            [(ir:str _) zero]
            [(ir:void) zero])
          (prim-node op (list x)))))

  ;; Is d a data decl with one con, a box (box-con? in (vhc backend rep))?
  (define (box-decl? d)
    (match d
      [(core:data _ _ _ cs) (and (= (length cs) 1) (box-con? d (car cs)))]
      [else #f]))

  ;; The decl of the tycon at the head of the k-th (from 0) type arg
  ;; of the primop op among full.
  (define (type-arg-decl env full k op)
    (type-decl env (type-arg full k op) op))

  ;; The decl of the tycon at the head of the type t, a type arg of the
  ;; primop op.
  (define (type-decl env t op)
    (match t
      [(core:tcon name _)
       (or (tycon-decl env name) (error 'type-arg-decl "tycon with no decl" name))]
      [else (error 'type-arg-decl "type arg with no tycon head" (p:primop-occ op))]))

  ;; The k-th (from 0) type arg among full, the args of the primop op.
  (define (type-arg full k op)
    (let ([ts (filter core:tyarg? full)])
      (if (< k (length ts))
          (match (list-ref ts k)
            [(core:tyarg t) t]
            [else (error 'type-arg "not a type arg" (p:primop-occ op))])
          (error 'type-arg "primop short of its type args" (p:primop-occ op)))))

  ;;; Magic ids (Note [Magic ids])

  ;; seq @r @a @b a b rest: eval y = a in b rest, b in tail position.
  ;; Fewer args: an eta fun given to build (name: seq's extid; full:
  ;; with the type args).
  (define (lower-seq env op name full args build)
    (let ([n (length args)])
      (if (>= n 2)
          (let ([b (if (= n 2) (cadr args) (core:make-app (cadr args) (cddr args)))])
            (seq-force env (car args) (lambda () (lower-tail env b))))
          (let* ([reps (head-reps env (p:pseudoop-args op) "seq" name full 2)]
                 [more (known-reps (list-tail reps n) eta-unknown "seq")])
            (lower-args env args (arg-slots env (list-head reps n) args)
                        (lambda (as) (build (seq-eta env as more))))))))

  ;; a, a lifted Core expr, forced, then k's body.
  (define (seq-force env a k)
    (let ([x (trivial env a)])
      (if x
          ;; k does not need the forced atom.
          (force-atom env x (lambda (a2) (k)))
          (let* ([e (lower-expr env a)]
                 [y (fresh! env "y" core:lifted #t)])
            (ir:make-eval y e (k))))))

  ;; The eta fun of seq on the given atoms (of a, lifted: at most one):
  ;; params of reps for the others, the body forces the first and
  ;; returns the second, maybe a tuple.
  (define (seq-eta env atoms reps)
    (let* ([groups (fresh-groups env reps)]
           [all (append (map list atoms)
                        (map (lambda (g) (map ir:make-use g)) groups))]
           [b-rep (car (reverse reps))]
           ;; The forced atom is not needed: only the second is returned.
           [body (force-atom env (car (car all))
                             (lambda (a) (group-expr env b-rep (cadr all))))])
      (ir:make-fun (concat groups) body #f)))

  ;; An identity head of arity k applied to args: its last param is the
  ;; result, the others are evidence and go (coerce d x is x,
  ;; unsafeCoerce# x is x). More args apply x to them. Fewer: the
  ;; identity eta fun, given to build.
  (define (lower-identity env name full k args build)
    (let ([n (length args)]
          [occ (head-occ name)])
      (cond
        [(= n k) (lower-expr env (list-ref args (- k 1)))]
        [(> n k)
         (lower-expr env (core:make-app (list-ref args (- k 1)) (list-tail args k)))]
        [else
         (let* ([reps (head-reps env '() occ name full k)]
                [more (known-reps (list-tail reps n) eta-unknown occ)]
                [groups (fresh-groups env more)])
           (build (ir:make-fun (concat groups)
                               (group-expr env (car (reverse more))
                                           (map ir:make-use (car (reverse groups))))
                               #f)))])))

  ;; The occ of name, an e or l name.
  (define (head-occ name)
    (match name
      [(core:e _ _ occ) occ]
      [(core:l occ _) occ]))

  ;; The arity of name when it is an identity head (coerce, nospec,
  ;; and unsafeCoerce# at one rep: full has the app's type args), else
  ;; none.
  (define (identity-arity env name full)
    (let ([h (lookup-prim-head env name)])
      (if h
          (match h
            [(lower:primop _) none]
            [(lower:pseudo op) (if (coerce-op? op) (some (p:pseudoop-arity op)) none)]
            [(lower:unsafe_coerce)
             (if (coerce-reps-agree? env name full) (some unsafe-coerce-arity) none)]
            [(lower:nospec) (some nospec-arity)])
          none)))

  ;; The alt of case scrut of b { alts } when it is GHC's unsafe
  ;; equality case: scrut is unsafeEqualityProof with no value args,
  ;; alts one UnsafeRefl alt with its one binder. Else none.
  (define (proof-alt scrut alts)
    (let-values ([(head args) (collect-app scrut)])
      (let ([h (head-name head)])
        (if (and h (null? args) (= (length alts) 1)
                 (coerce-name? h "unsafeEqualityProof"))
            (match (core:alt-con (car alts))
              [(core:acon c)
               (if (and (coerce-name? c "UnsafeRefl")
                        (= (length (core:alt-bndrs (car alts))) 1))
                   (some (car alts))
                   none)]
              [(core:alit _) none]
              [(core:default) none])
            none))))

  ;; Is name occ of ghc-internal's GHC.Internal.Unsafe.Coerce?
  (define (coerce-name? name occ)
    (match name
      [(core:e u m o)
       (and (string=? u "ghc-internal") (string=? m "GHC.Internal.Unsafe.Coerce")
            (string=? o occ))]
      [(core:l _ _) #f]))

  ;; The unsafe equality case is its alt's rhs (Note [Magic ids]): the
  ;; case binder b is an alias of the proof, the coercion one of void.
  (define (lower-proof-case env scrut b alt)
    (let* ([co (car (core:alt-bndrs alt))]
           [bv (bndr->var b)]
           [cv (bndr->var co)]
           [proof (or (trivial env scrut) (error 'lower-proof-case "no atom" scrut))])
      (bind-id! env b bv (lower:make-alias proof))
      (bind-id! env co cv (lower:make-alias ir:void))
      (let ([x (lower-tail env (core:alt-rhs alt))])
        (unbind-local! env cv)
        (unbind-local! env bv)
        x)))

  ;;; Foreign calls (Note [Foreign calls])

  ;; The fcall head applied to args (e: the app, or head when bare): the
  ;; prim, or an eta fun given to build.
  (define (lower-fcall-app env e head args build)
    (match head
      [(core:fcall conv safety target header ty)
       (check-fcall conv target)
       (let* ([m (fcall-arity ty)]
              [n (length args)]
              [reps (known-reps (inst-reps env ty (full-args e) m)
                                "foreign call of unknown rep" target)]
              [arg-reps (list-head reps m)]
              [res-rep (list-ref reps m)]
              [op (match conv
                    [(core:capi)
                     (ir:make-foreign core:ccall safety
                                      (capi-target env target header arg-reps res-rep)
                                      arg-reps res-rep)]
                    [(core:ccall) (ir:make-foreign conv safety target arg-reps res-rep)]
                    [(core:primcall)
                     (ir:make-foreign conv safety target arg-reps res-rep)])]
              [node (lambda (as) (ir:make-prim op as ir:read_write_effect #t))]
              [slots (map lazy-slot (list-head arg-reps (min n m)))])
         (check-dynamic-address target arg-reps)
         (cond
           [(= n m) (lower-args env args slots node)]
           [(< n m)
            (lower-args env args slots
                        (lambda (as)
                          (let* ([params (fresh-params env (list-tail arg-reps n))]
                                 [all (append as (map ir:make-use params))])
                            (build (ir:make-fun params (node all) #f)))))]
           [else (error 'lower-fcall-app "foreign call applied to too many args" head)]))]
      [else (error 'lower-fcall-app "no fcall" head)]))

  ;; Raises unless we lower a call of conv to target: a ccall of a
  ;; static function, a dynamic ccall, a static capi call or a static
  ;; primcall.
  (define (check-fcall conv target)
    (match target
      [(core:dynamic)
       (match conv
         [(core:capi) (unsupported-m2 "dynamic capi foreign call" target)]
         [(core:ccall) (void)]
         [(core:primcall) (unsupported-m2 "dynamic primcall" target)])]
      [(core:static label fun?)
       (match conv
         [(core:capi) (void)]
         [(core:ccall)
          (unless fun?
            (unsupported-m2 (string-append "foreign import of the value " label) target))]
         [(core:primcall) (void)])]))

  ;; Raises unless the first flat arg rep of a dynamic call is addr,
  ;; the C function's address (GHC's FunPtr, unboxed). GHC always
  ;; gives one, so only hand-written Core fails.
  (define (check-dynamic-address target arg-reps)
    (match target
      [(core:dynamic)
       (let ([flat (concat (map flat-reps arg-reps))])
         (unless (and (pair? flat) (core:addr? (car flat)))
           (unsupported-m2 "dynamic foreign call with no Addr# first arg" target)))]
      [(core:static _ _) (void)]))

  ;; The static target of the C stub of a capi call of target with
  ;; header and reps args and res. See Note [capi calls].
  (define (capi-target env target header args res)
    (match target
      [(core:static label fun?)
       (let ([cargs (c-leaves args)]
             [cres (c-leaves (list res))])
         (when (and (not fun?) (pair? cargs))
           (error 'capi-target "capi value import with args" label))
         (when (exists core:lifted? cargs)
           (error 'capi-target "lifted capi arg" label))
         (when (and (pair? cres) (pair? (cdr cres)))
           (error 'capi-target "two capi results" label))
         (when (and (pair? cres)
                    (or (core:lifted? (car cres)) (core:unlifted? (car cres))))
           (error 'capi-target "lifted or unlifted capi result" label))
         (unless (c-identifier? label)
           (unsupported-m2 (string-append "capi label " label) target))
         (when header
           (unless (capi-header-ok? header)
             (unsupported-m2 (string-append "capi header " header) target)))
         (let ([x (ir:make-capi_entry label header fun? cargs
                                      (if (null? cres) none (some (car cres))))])
           (core:make-static (capi-stub-name! env x) #t)))]
      [(core:dynamic) (error 'capi-target "dynamic capi target")]))

  ;; The arity of a foreign call of TYPE ty: its arrows after the
  ;; foralls. else: Core types have many constructors, and none of the
  ;; others takes a value arg.
  (define (fcall-arity ty)
    (match ty
      [(core:forall _ _ body) (fcall-arity body)]
      [(core:arrow _ _ _ res) (+ 1 (fcall-arity res))]
      [else 0]))

  ;;; Lets

  ;; let b in body. See Note [Lets].
  (define (lower-let env b body)
    (match b
      [(core:nonrec bndr rhs) (lower-nonrec env bndr rhs body)]
      [(core:rec defs) (lower-letrec env defs body)]))

  (define (lower-nonrec env b rhs body)
    (if (ubx-rep? (bndr-rep b))
        (lower-tuple-let env b rhs body)
        (lower-scalar-let env b rhs body)))

  ;; let b = rhs in body, b of tuple rep: b is bound to rhs's atoms
  ;; (lower-ubx), with no IR binding but a let-values.
  (define (lower-tuple-let env b rhs body)
    (let ([rep (bndr-rep b)])
      (lower-ubx env rhs rep (lambda () (fresh-leaves env (head-occ (bndr-name b)) rep))
                 (lambda (atoms)
                   (bind-slice! env b atoms)
                   (let ([x (lower-tail env body)])
                     (unbind-slice! env b)
                     x))
                 (lambda (vs)
                   (bind-own! env b vs)
                   (let ([x (lower-tail env body)])
                     (unbind-own! env b vs)
                     x)))))

  (define (lower-scalar-let env b rhs body)
    (let ([v (bndr->var b)])
      (cond
        [(not (core:lifted? (ir:var-rep v)))
         (let ([x (lower-expr env rhs)])
           (ir:make-eval v x (lower-body env b v lower:unknown body)))]
        [(trivial env rhs)
         => (lambda (a) (lower-body env b v (lower:make-alias a) body))]
        [else
         (or (lower-value env rhs (lambda (r) (let-value env b v rhs r body)))
             (let* ([x (lower-tail env rhs)]
                    [body2 (lower-body env b v lower:unknown body)])
               (ir:make-let v (ir:make-thunk x) body2)))])))

  ;; let v = rhs in body, rhs a value (fun, con or pap) lowered from
  ;; e: v is evaluated. A fun is a known fun in body when its Core
  ;; param reps are known (fun-param-reps), else unknown: an apply is
  ;; always right.
  (define (let-value env b v e rhs body)
    (let ([v2 (ir:var-with-evaluated v #t)])
      (match rhs
        [(ir:fun params _ _)
         (cond
           [(fun-param-reps env b e (length params))
            => (lambda (reps) (bind-local-fun! env b v2 reps))]
           [else (bind-id! env b v2 lower:unknown)])]
        [(ir:thunk _) (error 'let-value "thunk" b)]
        [(ir:con _ _) (bind-id! env b v2 lower:unknown)]
        [(ir:pap _ _) (bind-id! env b v2 lower:unknown)]
        [(ir:string _) (error 'let-value "string" b)])
      (let ([body2 (lower-tail env body)])
        (unbind-local! env v2)
        (ir:make-let v2 rhs body2))))

  ;; The Core param reps of the fun rhs lowered from e for b, with n
  ;; IR params: e's lam binders' reps, or for an eta fun (an
  ;; under-applied worker, primop, …) the arrows of b's TYPE
  ;; (core-param-reps). Never the IR params' reps: they are flattened.
  (define (fun-param-reps env b e n)
    (let-values ([(bndrs body) (peel (ucm-strip env e))])
      (let ([vbs (filter value-bndr? bndrs)])
        (if (pair? vbs)
            (some (map bndr-rep vbs))
            (match b
              [(core:id _ ty _ _) (core-param-reps env ty n)]
              [(core:cobndr _ _) none]
              [(core:tybndr _ _) none])))))

  ;; body in tail position, with the binder b in scope as v, bound as
  ;; how.
  (define (lower-body env b v how body)
    (bind-id! env b v how)
    (let ([body2 (lower-tail env body)])
      (unbind-local! env v)
      body2))

  ;; A local rec. See Note [Recursive lets].
  (define (lower-letrec env defs body)
    (let* ([vs (rec-values! env defs (bind-rec-defs! env defs))]
           [binds (concat (lower-rec-binds env defs vs (value-def-vars defs vs)))]
           [body2 (lower-tail env body)])
      (for-each (lambda (v) (unbind-local! env v)) vs)
      (ir:make-letrec binds body2)))

  (define (lambda-def? d)
    (let-values ([(bndrs body) (peel (core:def-rhs d))])
      (exists value-bndr? bndrs)))

  ;; Binds each def's binder to its var, in order: a lambda as a known
  ;; fun, evaluated; any other def unknown and not evaluated, for now.
  (define (bind-rec-defs! env defs)
    (cond
      [(null? defs) '()]
      [else
       (let* ([d (car defs)]
              [b (core:def-bndr d)]
              [v (bndr->var b)])
         (unless (core:lifted? (ir:var-rep v))
           (error 'bind-rec-defs! "rec binder not lifted" b))
         (cond
           [(lambda-def? d)
            (let-values ([(bndrs body) (peel (core:def-rhs d))])
              (let ([v2 (ir:var-with-evaluated v #t)])
                (bind-local-fun! env b v2 (map bndr-rep (filter value-bndr? bndrs)))
                (cons v2 (bind-rec-defs! env (cdr defs)))))]
           [else
            (bind-id! env b v lower:unknown)
            (cons v (bind-rec-defs! env (cdr defs)))]))]))

  ;; vs, the vars of defs, with each value def's var evaluated and
  ;; bound again. A value def is not a lambda, and value? takes it in
  ;; the lazy-floats mode while no non-lambda def is evaluated.
  (define (rec-values! env defs vs)
    (let* ([old (lazy-floats-on! env (filter unforced? vs))]
           [value?s (map (lambda (d)
                           (and (not (lambda-def? d)) (value? env (core:def-rhs d))))
                         defs)])
      (restore-lazy-floats! env old)
      (rebind-values! env defs vs value?s)))

  ;; vs with each var whose flag in value?s is #t made evaluated, its
  ;; def's binder bound to it again.
  (define (rebind-values! env defs vs value?s)
    (cond
      [(null? defs) '()]
      [(car value?s)
       (let ([v (ir:var-with-evaluated (car vs) #t)])
         (unbind-local! env (car vs))
         (bind-id! env (core:def-bndr (car defs)) v lower:unknown)
         (cons v (rebind-values! env (cdr defs) (cdr vs) (cdr value?s))))]
      [else (cons (car vs) (rebind-values! env (cdr defs) (cdr vs) (cdr value?s)))]))

  ;; The vars of the value defs among defs, vs their vars.
  (define (value-def-vars defs vs)
    (fold-right (lambda (d v acc)
                  (if (and (not (lambda-def? d)) (ir:var-evaluated v)) (cons v acc) acc))
                '() defs vs))

  ;; The binds of each def, in order. vs are their vars: a value def's
  ;; is evaluated, a thunk's not. value-vars: the value defs' vars.
  (define (lower-rec-binds env defs vs value-vars)
    (cond
      [(null? defs) '()]
      [else
       (let* ([bs (lower-rec-def env (car defs) (car vs) value-vars)]
              [rest (lower-rec-binds env (cdr defs) (cdr vs) value-vars)])
         (cons bs rest))]))

  ;; The binds of the def d, v its var: one for a fun or a thunk; a
  ;; value's let floats, then the value (Note [Recursive lets]).
  ;; value-vars: the vars of the group's value defs. build ends the
  ;; chain with end, a fresh expr: float-binds finds it again by
  ;; identity (eq?), so no IR expr can be taken for it.
  (define (lower-rec-def env d v value-vars)
    (let ([rhs (core:def-rhs d)])
      (cond
        [(lambda-def? d)
         (let-values ([(bndrs body) (peel rhs)])
           (list (ir:make-bind v (lower-fun env bndrs body))))]
        [(ir:var-evaluated v)
         (let* ([end (ir:make-atom ir:void)]
                [old (lazy-floats-on! env value-vars)]
                [x (lower-value-of env rhs (lambda (r) (ir:make-let v r end)))])
           (restore-lazy-floats! env old)
           (float-binds x end))]
        [else (list (ir:make-bind v (ir:make-thunk (lower-tail env rhs))))])))

  ;; The binds of x, a chain of lets that ends in end.
  (define (float-binds x end)
    (cond
      [(eq? x end) '()]
      [else
       (match x
         [(ir:let y rhs body) (cons (ir:make-bind y rhs) (float-binds body end))]
         [else (error 'float-binds "a rec value float that is not a let" x)])]))

  ;;; Case

  ;; case scrut of b { alts }. See Note [Case].
  (define (lower-case env scrut b alts)
    (let ([erased (sole-acon env alts erased-con?)]
          [box (sole-acon env alts con-box?)]
          [proof (proof-alt scrut alts)])
      (cond
        [proof (lower-proof-case env scrut b proof)]
        [erased (lower-erased-case env scrut b (fst erased) (snd erased))]
        [(and (null? alts) (ubx-rep? (bndr-rep b)))
         (lower-empty-ubx-case env scrut b)]
        [(core:sum? (bndr-rep b)) (lower-sum-case env scrut b alts)]
        [(core:tuple? (bndr-rep b)) (lower-tuple-case env scrut b alts)]
        [(unit-alt env b alts)
         => (lambda (alt)
              (with-scrut env scrut b (lambda (s) (lower-tail env (core:alt-rhs alt)))))]
        [else
         (with-scrut env scrut b
                     (lambda (s)
                       (if box
                           (lower-box-alt env s (fst box) (snd box))
                           (ir:make-case s (lower-alts env alts)))))])))

  ;; case scrut of b { C m -> rhs }, C erased: let b = scrut in let m
  ;; = b in rhs (Note [Case]).
  (define (lower-erased-case env scrut b cr alt)
    (let* ([bndrs (core:alt-bndrs alt)]
           [ex (acon-ex cr bndrs)]
           [m (list-ref bndrs (length ex))])
      (unless (null? ex)
        (error 'lower-erased-case "erased con with existentials" (cr-name cr)))
      (lower-nonrec env b scrut
                    (core:make-let (core:make-nonrec m (core:make-var (bndr-name b)))
                                   (core:alt-rhs alt)))))

  ;; Calls k on the scrutinee's atom, with b in scope (Note [Case]).
  ;; An eval of scrut wraps it, unless scrut is an atom in WHNF.
  (define (with-scrut env scrut b k)
    (let ([a (trivial env scrut)])
      (cond
        [(and a (not (atom-unforced? a)))
         (let ([v (bndr->var b)])
           (bind-id! env b v (lower:make-alias a))
           (let ([x (k a)])
             (unbind-local! env v)
             x))]
        [else
         (let* ([x (lower-expr env scrut)]
                [v (ir:var-with-evaluated (bndr->var b) #t)])
           (bind-id! env b v lower:unknown)
           (let ([body (k (ir:make-use v))])
             (unbind-local! env v)
             (ir:make-eval v x body)))])))

  ;; The con and the acon alt when alts are [acon C] or [default, acon
  ;; C] and ok? holds on C: a box (Note [Transparent boxes]) or an
  ;; erased con (Note [Case]). Else none.
  (define (sole-acon env alts ok?)
    (let ([acons (filter (lambda (a) (not (core:default? (core:alt-con a)))) alts)])
      (cond
        [(not (and (= (length acons) 1) (<= (length alts) 2))) none]
        [else
         (match (core:alt-con (car acons))
           [(core:acon name)
            (let ([cr (lookup-con env name)])
              (if (and cr (ok? cr)) (some (pair cr (car acons))) none))]
           [(core:alit _) none]
           [(core:default) none])])))

  ;; The alt of the box con cr on the atom s: eval n = (atom s) in
  ;; rhs, n its field binder (Note [Transparent boxes]).
  (define (lower-box-alt env s cr alt)
    (let* ([bndrs (core:alt-bndrs alt)]
           [ex (acon-ex cr bndrs)]
           [b (list-ref bndrs (length ex))]
           [n (bndr->var b)])
      (bind-tyvars! env ex)
      (bind-id! env b n lower:unknown)
      (let ([rhs2 (lower-tail env (core:alt-rhs alt))])
        (unbind-local! env n)
        (unbind-tyvars! env ex)
        (ir:make-eval n (ir:make-atom s) rhs2))))

  ;; The alts, in Core's order.
  (define (lower-alts env alts)
    (cond
      [(null? alts) '()]
      [else
       (let* ([a (lower-alt env (car alts))]
              [rest (lower-alts env (cdr alts))])
         (cons a rest))]))

  (define (lower-alt env alt)
    (match alt
      [(core:alt con bndrs rhs)
       (match con
         [(core:default) (ir:make-alt con '() (lower-tail env rhs))]
         [(core:alit l)
          (if (core:string? l)
              (unsupported-m2 "string alit" l)
              (ir:make-alt con '() (lower-tail env rhs)))]
         [(core:acon name) (lower-acon env con name bndrs rhs)])]))

  ;; The alt of the con name. Its binders: the con's existentials (no
  ;; IR binders), then one per REPARG.
  (define (lower-acon env con name bndrs rhs)
    (let ([cr (or (lookup-con env name) (error 'lower-acon "acon with no con" name))])
      (when (erased-con? cr)
        (error 'lower-acon "erased con among other acons" name))
      (let* ([ex (acon-ex cr bndrs)]
             [field-bndrs (list-tail bndrs (length ex))])
        (bind-tyvars! env ex)
        (let* ([groups (bind-fields! env field-bndrs (core:con-repargs (conref-con cr)))]
               [rhs2 (lower-tail env rhs)])
          (for-each (lambda (b vs) (unbind-param! env b vs)) field-bndrs groups)
          (unbind-tyvars! env ex)
          (ir:make-alt con (concat groups) rhs2)))))

  ;; The binders of an acon alt of cr for the con's existentials: type
  ;; binders (in scope for kinds) and cobndrs (no IR binders, Note
  ;; [Case]). An id there, or a binder count that is not the
  ;; existentials' plus the REPARGs', is ill-formed Core.
  (define (acon-ex cr bndrs)
    (let ([n-ex (length (core:con-ex (conref-con cr)))])
      (unless (= (length bndrs) (+ n-ex (con-arity cr)))
        (error 'acon-ex "acon with a wrong binder count" (cr-name cr)))
      (let ([ex (list-head bndrs n-ex)])
        (unless (for-all (lambda (b) (not (core:id? b))) ex)
          (error 'acon-ex "id among the existentials" (cr-name cr)))
        ex)))

  ;; The IR binders of an alt's field binders, one group each, which
  ;; it binds: a strict field's var is evaluated (§8.1). A tuple field
  ;; is a leaf per component, b bound multi, and a lifted leaf is not
  ;; evaluated even when the field is strict: it may be a thunk (GHC's
  ;; dataConRuntimeRepStrictness).
  (define (bind-fields! env bndrs repargs)
    (cond
      [(null? bndrs) '()]
      [else
       (let* ([b (car bndrs)]
              [vs (if (ubx-rep? (bndr-rep b))
                      (bind-param! env b)
                      (let* ([v (bndr->var b)]
                             [v2 (if (core:reparg-strict (car repargs))
                                     (ir:var-with-evaluated v #t)
                                     v)])
                        (bind-id! env b v2 lower:unknown)
                        (list v2)))]
              [rest (bind-fields! env (cdr bndrs) (cdr repargs))])
         (cons vs rest))]))

  ;;; Unboxed tuples (Note [Unboxed tuples])

  ;; Is rep a tuple or a sum? Then a value of it is flattened: its
  ;; leaves (a sum's slots) are vars or atoms of their own.
  (define (ubx-rep? rep)
    (or (core:tuple? rep) (core:sum? rep)))

  ;; The dummy var of a binder bound multi: the scope needs a var, but
  ;; no IR names it.
  (define (multi-var b)
    (ir:make-var (bndr-name b) (bndr-rep b) #t))

  ;; A fresh var occ%N per leaf of rep (flat-reps), in order, evaluated
  ;; when not lifted.
  (define (fresh-leaves env occ rep)
    (let loop ([reps (flat-reps rep)])
      (cond
        [(null? reps) '()]
        [else
         (let* ([r (car reps)]
                [v (fresh! env occ r (not (core:lifted? r)))]
                [rest (loop (cdr reps))])
           (cons v rest))])))

  ;; The tuple or sum binder b bound multi to its own leaves vs, each
  ;; one a local (an alias may name it), or taken out of scope.
  (define (bind-leaves! env b vs)
    (for-each (lambda (v) (bind-local! env v lower:unknown)) vs)
    (bind-id! env b (multi-var b) (lower:make-multi (map ir:make-use vs))))

  (define (unbind-leaves! env b vs)
    (for-each (lambda (v) (unbind-local! env v)) vs)
    (unbind-local! env (multi-var b)))

  ;; The value binder b bound to atoms, its leaves' atoms (made by
  ;; someone else): a scalar b is an alias of the atom, a tuple or sum
  ;; b is multi. Or taken out of scope.
  (define (bind-slice! env b atoms)
    (if (ubx-rep? (bndr-rep b))
        (bind-id! env b (multi-var b) (lower:make-multi atoms))
        (bind-id! env b (bndr->var b) (lower:make-alias (car atoms)))))

  (define (unbind-slice! env b)
    (unbind-local! env (if (ubx-rep? (bndr-rep b)) (multi-var b) (bndr->var b))))

  ;; The value binder b bound to vs, its own vars (a let-values'
  ;; binders): a scalar b is its var, a tuple or sum b is multi of its
  ;; leaves. Or taken out of scope.
  (define (bind-own! env b vs)
    (if (ubx-rep? (bndr-rep b))
        (bind-leaves! env b vs)
        (bind-id! env b (car vs) lower:unknown)))

  (define (unbind-own! env b vs)
    (if (ubx-rep? (bndr-rep b))
        (unbind-leaves! env b vs)
        (unbind-local! env (car vs))))

  ;; The atoms of e when it is a var bound multi (through casts, type
  ;; args and type lams). Else none. Only l names can be: a multi is a
  ;; local binder, and how-of raises on a worker name.
  (define (multi-atoms env e)
    (match e
      [(core:var name)
       (match name
         [(core:l _ _)
          (match (how-of env name)
            [(lower:multi atoms) (some atoms)]
            [(lower:alias _) none]
            [(lower:known_fun _) none]
            [(lower:unknown) none])]
         [(core:e _ _ _) none])]
      [(core:cast inner _) (multi-atoms env inner)]
      [(core:app fn args) (if (for-all core:tyarg? args) (multi-atoms env fn) none)]
      [(core:lam bndrs body) (if (exists value-bndr? bndrs) none (multi-atoms env body))]
      [else none]))

  ;; The atoms of e, a Core expr of the tuple or sum rep rep, given to
  ;; on-atoms, or its let-values binders to on-leaves:
  ;; - a var bound multi: its atoms;
  ;; - a saturated unboxed worker app: a tuple's args' atoms, a sum's
  ;;   atoms (sum-atoms). The floats wrap what on-atoms returns;
  ;; - else let-values (vs) = e in on-leaves vs, vs from leaves (a
  ;;   thunk: its serials come after e's).
  (define (lower-ubx env e rep leaves on-atoms on-leaves)
    (let ([ms (multi-atoms env e)])
      (if ms
          (on-atoms ms)
          (let-values ([(head args) (collect-app e)])
            (cond
              [(ubx-head env head)
               => (lambda (w)
                    (unless (= (ubx-arity w) (length args))
                      (error 'lower-ubx "unboxed worker not saturated" e))
                    (match w
                      [(lower:utuple n)
                       (lower-args env args (worker-slots env e n) on-atoms)]
                      [(lower:usum tag)
                       (let ([slots (worker-slots env e 1)])
                         (lower-args env args slots
                                     (lambda (as)
                                       (sum-atoms env tag rep (field-rep slots e) as
                                                  on-atoms))))]))]
              [else
               (let* ([x (lower-expr env e)]
                      [vs (leaves)])
                 (unless (= (length vs) (rep-width rep))
                   (error 'lower-ubx "leaves of the wrong count" e))
                 (ir:make-let-values vs x (on-leaves vs)))])))))

  ;; How many value args the unboxed worker w takes: a sum's one.
  (define (ubx-arity w)
    (match w
      [(lower:utuple n) n]
      [(lower:usum _) 1]))

  ;; The ubx of head when it is a var naming an unboxed worker, else
  ;; none.
  (define (ubx-head env head)
    (let ([name (head-name head)])
      (and name (unboxed-worker env name))))

  ;; The slots of the first n args of the unboxed worker app e, from
  ;; the worker's TYPE.
  (define (worker-slots env e n)
    (let-values ([(head args) (collect-app e)])
      (callee-slots env (or (head-name head) (error 'worker-slots "no var head" e))
                    (full-args e) n)))

  ;; name, an unboxed worker (ubx w), applied to args (e the app):
  ;; saturated, values of the atoms (a tuple's args', a sum's
  ;; sum-atoms); fewer args, an eta fun given to build.
  (define (lower-ubx-worker env e name w args build)
    (let* ([m (length args)]
           [n (ubx-arity w)]
           [slots (worker-slots env e n)])
      (when (> m n)
        (error 'lower-ubx-worker "unboxed worker applied to too many args" e))
      (match w
        [(lower:utuple _)
         (if (= m n)
             (lower-args env args slots ir:make-values)
             (let ([reps (known-reps (map slot-rep (list-tail slots m))
                                     eta-unknown name)])
               (lower-args env args (list-head slots m)
                           (lambda (as) (build (ubx-eta env as reps))))))]
        [(lower:usum tag)
         (let ([rep (sum-rep env e name)]
               [frep (field-rep slots e)])
           (if (= m n)
               (lower-args env args slots
                           (lambda (as) (sum-atoms env tag rep frep as ir:make-values)))
               (build (sum-eta env tag rep frep))))])))

  ;; The eta fun of an under-applied unboxed tuple worker: params of
  ;; reps for the missing args, values of atoms and the params.
  (define (ubx-eta env atoms reps)
    (let ([params (fresh-params env reps)])
      (ir:make-fun params (ir:make-values (append atoms (map ir:make-use params))) #f)))

  ;; case scrut of b { alt }, b of tuple rep: no case node. The atoms
  ;; of scrut (lower-ubx) are b's; the acon's binders take their slices.
  ;; A let-values binds the acon's own vars.
  (define (lower-tuple-case env scrut b alts)
    (let* ([alt (tuple-alt alts b)]
           [bs (match (core:alt-con alt)
                 [(core:acon _) (core:alt-bndrs alt)]
                 [(core:alit _) '()]
                 [(core:default) '()])]
           [rep (bndr-rep b)]
           [rhs (lambda () (lower-tail env (core:alt-rhs alt)))])
      (lower-ubx env scrut rep
                 (lambda ()
                   (if (null? bs)
                       (fresh-leaves env (head-occ (bndr-name b)) rep)
                       (alt-leaves env bs)))
                 (lambda (atoms)
                   (let ([parts (slices atoms bs)])
                     (bind-slice! env b atoms)
                     (for-each (lambda (x p) (bind-slice! env x p)) bs parts)
                     (let ([x (rhs)])
                       (for-each (lambda (y) (unbind-slice! env y)) bs)
                       (unbind-slice! env b)
                       x)))
                 (lambda (vs)
                   (if (null? bs)
                       ;; A default alt: the leaves are b's own.
                       (begin
                         (bind-own! env b vs)
                         (let ([x (rhs)])
                           (unbind-own! env b vs)
                           x))
                       ;; The leaves are the acon binders'.
                       (let ([parts (slices vs bs)])
                         (bind-slice! env b (map ir:make-use vs))
                         (for-each (lambda (y p) (bind-own! env y p)) bs parts)
                         (let ([x (rhs)])
                           (for-each (lambda (y p) (unbind-own! env y p)) bs parts)
                           (unbind-slice! env b)
                           x)))))))

  ;; The alt of a case on a tuple: its acon, else its default. No alts
  ;; is lower-empty-ubx-case's.
  (define (tuple-alt alts b)
    (let ([acons (filter (lambda (a) (core:acon? (core:alt-con a))) alts)])
      (cond
        [(pair? acons) (car acons)]
        [(pair? alts) (car alts)]
        [else (error 'tuple-alt "empty case on a tuple" b)])))

  ;; case scrut of b {}, b of tuple or sum rep: EmptyCase (ir.chr Note
  ;; [Empty case]). scrut is evaluated to its atoms, then case of []:
  ;; on the tag for a sum, on void for a tuple (no leaf stands for the
  ;; value, and the case never runs).
  (define (lower-empty-ubx-case env scrut b)
    (let* ([rep (bndr-rep b)]
           [empty (lambda (atoms)
                    (ir:make-case (if (core:sum? rep) (car atoms) ir:void) '()))])
      (lower-ubx env scrut rep (lambda () (fresh-leaves env (head-occ (bndr-name b)) rep))
                 empty
                 (lambda (vs) (empty (map ir:make-use vs))))))

  ;; The vars of the acon binders bs in a let-values: a scalar one's
  ;; own, a fresh leaf per component of a tuple or sum one.
  (define (alt-leaves env bs)
    (cond
      [(null? bs) '()]
      [else
       (let* ([b (car bs)]
              [rep (bndr-rep b)]
              [vs (if (ubx-rep? rep)
                      (fresh-leaves env (head-occ (bndr-name b)) rep)
                      (list (bndr->var b)))]
              [rest (alt-leaves env (cdr bs))])
         (append vs rest))]))

  ;; xs (atoms or vars) cut into one slice per binder of bs, by
  ;; rep-width.
  (define (slices xs bs)
    (cond
      [(null? bs) '()]
      [else
       (let ([n (rep-width (bndr-rep (car bs)))])
         (cons (list-head xs n) (slices (list-tail xs n) (cdr bs))))]))

  ;; The alt of case … of b { (##) -> rhs }, b zero: the acon of an
  ;; unboxed worker of arity 0, alone or beside a default. Else none.
  (define (unit-alt env b alts)
    (let ([acons (filter (lambda (a) (core:acon? (core:alt-con a))) alts)])
      (if (and (core:zero? (bndr-rep b)) (= (length acons) 1) (<= (length alts) 2))
          (match (core:alt-con (car acons))
            [(core:acon name) (if (unit-worker? env name) (some (car acons)) none)]
            [else none])
          none)))

  ;;; Unboxed sums (Note [Unboxed sums])

  ;; The rep of the sum that the sum worker name builds (e the app or
  ;; the bare worker), from its TYPE: inst-reps of one arg gives the
  ;; arg's rep, then the result's (index 1).
  (define (sum-rep env e name)
    (let ([ty (or (type-of env name) (error 'sum-rep "sum worker with no TYPE" name))])
      (or (list-ref (inst-reps env ty (full-args e) 1) 1)
          (error 'sum-rep "sum of unknown rep" e))))

  ;; The rep of a sum worker's field, from its one slot.
  (define (field-rep slots e)
    (car (known-reps (map slot-rep slots) "sum field of unknown rep" e)))

  ;; The atoms of the alternative tag of the sum rep rep, given to k
  ;; (GHC's mkUbxSum). atoms: the field's atoms, of rep frep. The tag
  ;; (num word tag) comes first, then per slot the field leaf that
  ;; sum-layout puts there, cast to the slot's rep, or a dummy. A zero
  ;; leaf has no slot. The casts and pointer dummies wrap what k
  ;; returns. The lists are a few slots long, so list-ref in the loop
  ;; is fine.
  (define (sum-atoms env tag rep frep atoms k)
    (let* ([reps (cdr (flat-reps rep))]
           [leaves (filter (lambda (p) (not (core:zero? (fst p))))
                           (map pair (flat-reps frep) atoms))]
           [layout (sum-layout reps (leaf-slots (map fst leaves) frep))])
      (let loop ([reps reps] [i 0] [acc '()])
        (if (null? reps)
            (k (cons (ir:make-lit (core:make-num core:word tag)) (reverse acc)))
            (let ([next (lambda (a) (loop (cdr reps) (+ i 1) (cons a acc)))]
                  [j (index-of i layout)])
              (if j
                  (let ([p (list-ref leaves j)])
                    (cast-atom env "cast" (snd p) (fst p) (car reps) next))
                  (dummy-atom env (car reps) next)))))))

  ;; The slots of the leaf reps reps, none zero (x says whose).
  (define (leaf-slots reps x)
    (known-reps (map leaf-slot reps) "zero leaf in a field" x))

  ;; Where i is in xs, or none.
  (define (index-of i xs)
    (let loop ([xs xs] [j 0])
      (cond
        [(null? xs) none]
        [(= (car xs) i) (some j)]
        [else (loop (cdr xs) (+ j 1))])))

  ;; The atom a, of rep from, as rep to, given to k: a itself when the
  ;; reps are the same, else eval c = (atom a) in k c, c of rep to
  ;; (ir.chr Note [eval of an atom]), named occ.
  (define (cast-atom env occ a from to k)
    (if (rep=? from to)
        (k a)
        (let ([c (fresh! env occ to (not (core:lifted? to)))])
          (ir:make-eval c (ir:make-atom a) (k (ir:make-use c))))))

  ;; The dummy of an unused slot of rep s, given to k: 0 of a word,
  ;; word64, float or double slot. For a pointer slot, void cast to s:
  ;; eval c = (atom void) in k c, c evaluated (GHC:
  ;; absentSumFieldError). So void in values is always a zero leaf.
  (define (dummy-atom env s k)
    (let ([zero (lambda () (k (ir:make-lit (core:make-num s 0))))]
          [ptr (lambda ()
                 (let ([c (fresh! env "dummy" s #t)])
                   (ir:make-eval c (ir:make-atom ir:void) (k (ir:make-use c)))))])
      (match s
        [(core:lifted) (ptr)]
        [(core:unlifted) (ptr)]
        [(core:word) (zero)]
        [(core:word64) (zero)]
        [(core:float) (zero)]
        [(core:double) (zero)]
        [(core:int) (error 'dummy-atom "no slot" s)]
        [(core:int8) (error 'dummy-atom "no slot" s)]
        [(core:int16) (error 'dummy-atom "no slot" s)]
        [(core:int32) (error 'dummy-atom "no slot" s)]
        [(core:int64) (error 'dummy-atom "no slot" s)]
        [(core:word8) (error 'dummy-atom "no slot" s)]
        [(core:word16) (error 'dummy-atom "no slot" s)]
        [(core:word32) (error 'dummy-atom "no slot" s)]
        [(core:addr) (error 'dummy-atom "no slot" s)]
        [(core:zero) (error 'dummy-atom "no slot" s)]
        [(core:tuple _) (error 'dummy-atom "no slot" s)]
        [(core:sum _) (error 'dummy-atom "no slot" s)])))

  ;; The eta fun of a bare sum worker: params for its field (frep),
  ;; values of the sum's atoms.
  (define (sum-eta env tag rep frep)
    (let ([g (car (fresh-groups env (list frep)))])
      (ir:make-fun g (sum-atoms env tag rep frep (map ir:make-use g) ir:make-values) #f)))

  ;; case scrut of b { alts }, b of sum rep: b is bound to the atoms of
  ;; scrut (lower-ubx), the tag first. Then sum-alts.
  (define (lower-sum-case env scrut b alts)
    (let ([rep (bndr-rep b)])
      (lower-ubx env scrut rep (lambda () (fresh-leaves env (head-occ (bndr-name b)) rep))
                 (lambda (atoms)
                   (bind-slice! env b atoms)
                   (let ([x (sum-alts env b atoms alts)])
                     (unbind-slice! env b)
                     x))
                 (lambda (vs)
                   (bind-own! env b vs)
                   (let ([x (sum-alts env b (map ir:make-use vs) alts)])
                     (unbind-own! env b vs)
                     x)))))

  ;; The alts of a case on the sum b, whose atoms are atoms: a default
  ;; alone is its rhs; an acon alone binds its field, with no tag test
  ;; (GHC's elimCase); else a case on the tag (unariseSumAlts), with a
  ;; num word alit per acon and GHC's mkDefaultLitAlt.
  (define (sum-alts env b atoms alts)
    (let ([reps (cdr (flat-reps (bndr-rep b)))]
          [slots (cdr atoms)])
      (match alts
        [(cons a ())
         (match (core:alt-con a)
           [(core:default) (lower-tail env (core:alt-rhs a))]
           [(core:acon _) (sum-alt-rhs env a reps slots)]
           [(core:alit _) (error 'sum-alts "alit on a sum" b)])]
        [else
         (ir:make-case (car atoms)
                       (default-lit-alt (sum-alt-list env alts reps slots)))])))

  ;; The IR alts of alts, in Core's order (lowering makes fresh
  ;; serials, so the order matters).
  (define (sum-alt-list env alts reps slots)
    (cond
      [(null? alts) '()]
      [else
       (let* ([a (sum-alt env (car alts) reps slots)]
              [rest (sum-alt-list env (cdr alts) reps slots)])
         (cons a rest))]))

  ;; The IR alt of the alt a of a case on a sum (slots and their reps).
  (define (sum-alt env a reps slots)
    (match (core:alt-con a)
      [(core:default) (ir:make-alt core:default '() (lower-tail env (core:alt-rhs a)))]
      [(core:acon name)
       (let* ([w (or (unboxed-worker env name) (error 'sum-alt "no sum worker" name))]
              [tag (match w
                     [(lower:usum k) k]
                     [(lower:utuple _) (error 'sum-alt "tuple acon on a sum" name)])])
         (ir:make-alt (core:make-alit (core:make-num core:word tag)) '()
                      (sum-alt-rhs env a reps slots)))]
      [(core:alit _) (error 'sum-alt "alit on a sum" a)]))

  ;; The rhs of the acon alt a on a sum, its one binder bound to its
  ;; field's atoms (sum-field).
  (define (sum-alt-rhs env a reps slots)
    (match (core:alt-bndrs a)
      [(cons x ())
       (sum-field env x reps slots
                  (lambda (atoms)
                    (bind-slice! env x atoms)
                    (let ([rhs (lower-tail env (core:alt-rhs a))])
                      (unbind-slice! env x)
                      rhs)))]
      [else (error 'sum-alt-rhs "sum alt with not one binder" a)]))

  ;; The atoms of the field binder x of a sum alt, given to k (GHC's
  ;; mapSumIdBinders): per leaf of x, the atom of the slot sum-layout
  ;; gives it, cast to the leaf's rep; void for a zero leaf. reps and
  ;; slots: the sum's slots (tag not counted) and their atoms. Few
  ;; slots, so list-ref is fine.
  (define (sum-field env x reps slots k)
    (let* ([leaves (flat-reps (bndr-rep x))]
           [nonzero (filter (lambda (r) (not (core:zero? r))) leaves)]
           [layout (sum-layout reps (leaf-slots nonzero x))]
           [occ (head-occ (bndr-name x))])
      (let loop ([leaves leaves] [layout layout] [acc '()])
        (cond
          [(null? leaves) (k (reverse acc))]
          [(core:zero? (car leaves)) (loop (cdr leaves) layout (cons ir:void acc))]
          [else
           (let ([i (car layout)])
             (cast-atom env occ (list-ref slots i) (list-ref reps i) (car leaves)
                        (lambda (a) (loop (cdr leaves) (cdr layout) (cons a acc)))))]))))

  ;; GHC's mkDefaultLitAlt: the tag alts are all the alternatives, so
  ;; with no default the first becomes the default.
  (define (default-lit-alt alts)
    (match alts
      [(cons a rest)
       (match (ir:alt-con a)
         [(core:default) alts]
         [(core:alit _) (cons (ir:alt-with-con a core:default) rest)]
         [(core:acon _) (error 'default-lit-alt "acon among tag alts" a)])]
      [() (error 'default-lit-alt "no alts" alts)]))

  ;; Fresh eta params of reps, one group per rep: a var, or a leaf per
  ;; component of a tuple or sum.
  (define (fresh-groups env reps)
    (cond
      [(null? reps) '()]
      [else
       (let* ([r (car reps)]
              [g (if (ubx-rep? r)
                     (fresh-leaves env "eta" r)
                     (list (fresh! env "eta" r (not (core:lifted? r)))))]
              [rest (fresh-groups env (cdr reps))])
         (cons g rest))]))

  ;; Fresh eta params of reps, flattened.
  (define (fresh-params env reps)
    (concat (fresh-groups env reps)))

  ;; The atoms of one value of rep returned: values of a tuple's or
  ;; sum's leaves, else the atom with the tail force.
  (define (group-expr env rep atoms)
    (if (ubx-rep? rep)
        (ir:make-values atoms)
        (tail-force env (ir:make-atom (car atoms)))))

  ;; The Core param reps of a fun of TYPE ty with n IR params: the
  ;; reps of ty's first arrows, as many as their rep-widths sum to n
  ;; (own lets only: imported funs are called by atoms, Note [Imported
  ;; functions] in lower-env).
  ;; none when a rep is unknown or the widths miss n.
  (define (core-param-reps env ty n)
    (let loop ([k 1])
      (if (> k n)
          none
          (let ([reps (list-head (inst-reps env ty '() k) k)])
            (if (for-all some? reps)
                (let* ([rs (known-reps reps "core-param-reps" ty)]
                       [w (fold-left (lambda (acc r) (+ acc (rep-width r))) 0 rs)])
                  (cond
                    [(= w n) (some rs)]
                    [(> w n) none]
                    [else (loop (+ k 1))]))
                none)))))

  ;;; Args

  ;; The atoms of args in slots, left to right, given to k: one per
  ;; arg, a tuple arg one per leaf. See Note [ANF and floats].
  (define (lower-args env args slots k)
    (cond
      [(null? args) (k '())]
      [else
       (lower-arg env (car args) (car slots)
                  (lambda (as)
                    (lower-args env (cdr args) (cdr slots)
                                (lambda (rest) (k (append as rest))))))]))

  ;; The atoms of the arg e in slot s, given to k: one, or one per leaf
  ;; of a tuple (Note [Unboxed tuples]). The bindings it needs wrap
  ;; what k returns.
  (define (lower-arg env e s k)
    (let ([ms (multi-atoms env e)]
          [a (trivial env e)])
      (cond
        [ms (k ms)]
        [a (if (slot-strict? s)
               (force-atom env a (lambda (x) (k (list x))))
               (k (list a)))]
        [else
         (let ([rep (or (slot-rep s) (expr-rep env e)
                        (error 'lower-arg "arg of unknown rep" e))])
           (if (ubx-rep? rep)
               (lower-ubx env e rep (lambda () (fresh-leaves env "a" rep))
                          k (lambda (vs) (k (map ir:make-use vs))))
               (lower-arg-of env e rep (slot-strict? s) (lambda (x) (k (list x))))))])))

  ;; lower-arg of a non-trivial e of rep, a scalar.
  (define (lower-arg-of env e rep strict? k)
    (or (and (core:lifted? rep)
             (lower-value env e (lambda (rhs) (bind-arg env rhs k))))
        (if (or strict? (not (core:lifted? rep)))
            (let* ([x (lower-expr env e)]
                   [v (fresh! env "a" rep #t)])
              (ir:make-eval v x (k (ir:make-use v))))
            (let* ([x (lower-tail env e)]
                   [v (fresh! env "a" core:lifted #f)])
              (ir:make-let v (ir:make-thunk x) (k (ir:make-use v)))))))

  ;; The rep of e's value, from its own type, as GHC's exprType: a lam
  ;; is lifted, a let has its body's rep, an app the rest of its
  ;; head's type once the args are taken off. Else none. No lifted
  ;; guess: since GHC dropped the let/app invariant an arg may be an
  ;; Int# that is not ok-for-speculation. See Note [ANF and floats].
  (define (expr-rep env e)
    (expr-rep-in env '() e))

  ;; expr-rep. bs: the ids bound by let and lam heads on the way.
  ;; They cover vars that lowering hasn't bound yet.
  (define (expr-rep-in env bs e)
    (let-values ([(bndrs body) (peel e)])
      (if (exists value-bndr? bndrs)
          (some core:lifted)
          (with-tyvars env bndrs
                       (lambda ()
                         (match body
                           [(core:let b inner) (expr-rep-in env (bind-ids b bs) inner)]
                           [else (app-rep env bs body)]))))))

  ;; The rep of the app e (or of e alone): the rest of its head's type
  ;; once the args are taken off. A case has its TYPE, a cast its
  ;; right type (GHC's coercionRKind), an fcall its TYPE. Core has no
  ;; ticks (spec §6.1).
  (define (app-rep env bs e)
    (define (rest-of ty n full)
      (list-ref (inst-reps env ty full n) n))
    (let-values ([(head full) (collect-head e)])
      (let ([n (length (filter value-arg? full))])
        (match head
          [(core:var name) (var-app-rep env bs name full n)]
          [(core:case _ _ ty _) (rest-of ty n full)]
          [(core:cast _ co) (match co [(core:co _ _ right) (rest-of right n full)])]
          [(core:fcall _ _ _ _ ty) (rest-of ty n full)]
          ;; (let b in f) a is let b in f a.
          [(core:let b body)
           (app-rep env (bind-ids b bs) (if (null? full) body (core:make-app body full)))]
          [(core:lam _ _)
           (let-values ([(bndrs body) (peel head)])
             (lam-app-rep env bs bndrs body full))]
          [(core:app _ _) (error 'app-rep "app head" head)]
          [(core:lit _) none]
          [(core:tyarg _) none]
          [(core:coarg _) none]))))

  ;; The rep of the var name applied to full (n value args). A con:
  ;; its decl's rep when saturated, else lifted. An id of bs: its REP
  ;; when it has no args (more precise than its TYPE: y :: a with
  ;; a :: TYPE r), else its TYPE. Else the TYPE from the env.
  (define (var-app-rep env bs name full n)
    (let ([cr (lookup-con env name)]
          [b (bs-id bs name)])
      (cond
        [cr
         (let ([args (filter value-arg? full)])
           (some (if (= (length (worker-args cr args)) (con-arity cr))
                     (rhs-con-rep cr)
                     core:lifted)))]
        [b (if (= n 0)
               (some (bndr-rep b))
               (list-ref (inst-reps env (id-type b) full n) n))]
        [else
         (let ([ty (type-of env name)])
           (if ty (list-ref (inst-reps env ty full n) n) none))])))

  ;; The rep of the lam with binders bndrs and body, applied to args.
  ;; A type binder is bound to itself, never to a type arg, so its
  ;; kind gives the rep; a type arg next to it is only skipped. An id
  ;; or a cobndr takes the next value arg. If the value args run out
  ;; first, the app is a fun: lifted.
  (define (lam-app-rep env bs bndrs body args)
    (cond
      [(null? bndrs)
       (app-rep env bs (if (null? args) body (core:make-app body args)))]
      [else
       (let ([b (car bndrs)])
         (match b
           [(core:tybndr _ _)
            (with-tyvars env (list b)
                         (lambda ()
                           (lam-app-rep env bs (cdr bndrs) body
                                        (if (and (pair? args) (core:tyarg? (car args)))
                                            (cdr args)
                                            args))))]
           [(core:id _ _ _ _) (lam-value-arg env (cons b bs) (cdr bndrs) body args)]
           [(core:cobndr _ _) (lam-value-arg env bs (cdr bndrs) body args)]))]))

  ;; lam-app-rep where a value binder takes the next arg.
  (define (lam-value-arg env bs bndrs body args)
    (cond
      [(null? args) (some core:lifted)]
      [(core:tyarg? (car args)) none]
      [else (lam-app-rep env bs bndrs body (cdr args))]))

  ;; The head of the app e and its args, type args kept. Only app
  ;; nodes: a cast, a lam or a let ends the spine.
  (define (collect-head e)
    (match e
      [(core:app fn args)
       (let-values ([(head more) (collect-head fn)])
         (values head (append more args)))]
      [else (values e '())]))

  ;; The id binders of b, consed on bs.
  (define (bind-ids b bs)
    (match b
      [(core:nonrec bndr _) (cons bndr bs)]
      [(core:rec defs) (append (map core:def-bndr defs) bs)]))

  ;; The id among bs called name, or none.
  (define (bs-id bs name)
    (cond
      [(null? bs) none]
      [else
       (match (car bs)
         [(core:id n _ _ _) (if (same-name? n name) (some (car bs)) (bs-id (cdr bs) name))]
         [(core:tybndr _ _) (bs-id (cdr bs) name)]
         [(core:cobndr _ _) (bs-id (cdr bs) name)])]))

  ;; The TYPE of the id b.
  (define (id-type b)
    (match b
      [(core:id _ ty _ _) ty]
      [(core:tybndr name _) (error 'id-type "type binder" name)]
      [(core:cobndr name _) (error 'id-type "cobndr" name)]))

  ;; The atom a given to k, forced first when it may be a thunk.
  (define (force-atom env a k)
    (match a
      [(ir:use v)
       (if (unforced? v)
           (let ([y (fresh! env "a" core:lifted #t)])
             (ir:make-eval y (ir:make-atom a) (k (ir:make-use y))))
           (k a))]
      [(ir:lit _) (k a)]
      [(ir:str _) (k a)]
      [(ir:void) (k a)]))

  ;; atoms given to k, each one whose stricts flag is #t forced.
  (define (force-atoms env atoms stricts k)
    (cond
      [(null? atoms) (k '())]
      [else
       (let ([next (lambda (a)
                     (force-atoms env (cdr atoms) (cdr stricts)
                                  (lambda (as) (k (cons a as)))))])
         (if (car stricts)
             (force-atom env (car atoms) next)
             (next (car atoms))))]))

  ;; let a = rhs in k a, a an ANF temporary.
  (define (bind-arg env rhs k)
    (let ([v (fresh! env "a" (rhs-rep env rhs) #t)])
      (ir:make-let v rhs (k (ir:make-use v)))))

  ;; let r = rhs in r: a value rhs in expression position.
  (define (bind-result env rhs)
    (let ([r (fresh! env (rhs-occ rhs) (rhs-rep env rhs) #t)])
      (ir:make-let r rhs (ir:make-atom (ir:make-use r)))))

  ;; The rep of a value rhs: a con's from its decl (con-rep), else
  ;; lifted.
  (define (rhs-rep env rhs)
    (match rhs
      [(ir:fun _ _ _) core:lifted]
      [(ir:thunk _) core:lifted]
      [(ir:con name _)
       (rhs-con-rep (or (lookup-con env name) (error 'rhs-rep "no con" name)))]
      [(ir:pap _ _) core:lifted]
      [(ir:string _) core:addr]))

  ;; con-rep of cr. A decl kind that does not tell is a
  ;; levity-polymorphic UnliftedDatatypes decl: not in M2.
  (define (rhs-con-rep cr)
    (or (con-rep cr)
        (unsupported-m2 "con of a type whose kind gives no rep" (cr-name cr))))

  ;; The occ of a fresh binder for rhs, for readable dumps.
  (define (rhs-occ rhs)
    (match rhs
      [(ir:fun _ _ _) "f"]
      [(ir:thunk _) "t"]
      [(ir:con _ _) "r"]
      [(ir:pap _ _) "p"]
      [(ir:string _) "s"]))

  ;;; Value rhss

  ;; e as a value rhs (fun, con or pap) given to build, when value?
  ;; says it is one. Else none. See Note [ANF and floats].
  (define (lower-value env e build)
    (if (value? env e)
        (some (lower-value-of env e build))
        none))

  ;; lower-value once value? holds.
  (define (lower-value-of env e build)
    (let-values ([(bndrs body) (peel (ucm-strip env e))])
      (cond
        [(exists value-bndr? bndrs) (build (lower-fun env bndrs body))]
        [else
         ;; The peeled type binders are in scope for the args' kinds,
         ;; as in lower-lam.
         (bind-tyvars! env bndrs)
         (let ([x (lower-value-app env body build)])
           (unbind-tyvars! env bndrs)
           x)])))

  ;; lower-value-of of an app body: a con, an eta fun of a primop, or
  ;; a pap.
  (define (lower-value-app env body build)
    (let-values ([(head args) (collect-app body)])
      (let* ([name (or (head-name head) (error 'lower-value-app "no var head" body))]
             [cr (lookup-con env name)])
        (cond
          [cr (lower-con env cr args build)]
          [(unboxed-worker env name)
           => (lambda (w) (lower-ubx-worker env body name w args build))]
          [(lookup-prim-head env name)
           => (lambda (h) (lower-prim-app env body h name args build))]
          [else
           (let ([f (alias-target env name)]
                 [n (length args)])
             (match (how-of env f)
               [(lower:known_fun _)
                (lower-pap env (var-of env f) (known-slots env f n) args build)]
               ;; An imported fun (imported-pap?): slots from name's TYPE.
               ;; Its atoms must be fewer than N, as value? checked.
               [(lower:unknown)
                (let ([k (imported-fun-arity env f)])
                  (if k
                      (lower-args env args (callee-slots env name (full-args body) n)
                                  (lambda (as)
                                    (unless (< 0 (length as) k)
                                      (error 'lower-value-app
                                             "imported fun not under-applied" f))
                                    (build (ir:make-pap (var-of env f) as))))
                      (error 'lower-value-app "pap of an unknown fun" f)))]
               [(lower:alias _) (error 'lower-value-app "alias of a literal" body)]
               [(lower:multi _) (error 'lower-value-app "unboxed tuple" body)]))]))))

  ;; Does e lower to a fun, con or pap rhs with nothing forced or
  ;; evaluated first? A lam; a worker app or an under-applied known fun
  ;; or imported fun whose args fit their slots. Lowers nothing.
  (define (value? env e)
    (let-values ([(bndrs body) (peel (ucm-strip env e))])
      (or (exists value-bndr? bndrs)
          (let-values ([(head full) (collect-app-args body)])
            (let ([name (head-name head)])
              (and name (value-app? env name (filter value-arg? full) full)))))))

  ;; value? of an app of name to args (full: with the type args): a
  ;; worker, an under-applied prim head, known fun or imported fun,
  ;; with args that fit.
  (define (value-app? env name args full)
    (let ([cr (lookup-con env name)]
          [n (length args)])
      (cond
        [cr
         (let* ([vals (worker-args cr args)]
                [k (length vals)]
                [m (con-arity cr)])
           (cond
             ;; Applied, ucm-strip took it away. Bare, it is erased-eta.
             [(erased-con? cr) (= k 0)]
             [(= k m) (args-fit? env vals (con-slots cr))]
             [(< k m) (args-fit? env vals (given-slots cr k))]
             [else #f]))]
        ;; An unboxed worker under-applied is an eta fun.
        [(unboxed-worker env name)
         => (lambda (w)
              (and (< n (ubx-arity w))
                   (args-fit? env args (callee-slots env name full n))))]
        [(lookup-prim-head env name)
         => (lambda (h)
              (match h
                [(lower:primop op)
                 (and (< n (p:primop-arity op))
                      (args-fit? env args
                                 (arg-slots env (prim-reps env op name full n) args)))]
                [(lower:pseudo op)
                 (let ([k (p:pseudoop-arity op)])
                   (cond
                     ;; The given args go, so they always fit.
                     [(coerce-op? op) (< n k)]
                     [(seq-op? op)
                      (let ([reps (head-reps env (p:pseudoop-args op) "seq" name full n)])
                        (and (< n k) (args-fit? env args (arg-slots env reps args))))]
                     [else #f]))]
                [(lower:unsafe_coerce)
                 (and (= n 0) (coerce-reps-agree? env name full))]
                ;; Bare, it is the identity fun.
                [(lower:nospec) (= n 0)]))]
        [else
         (let ([f (alias-target env name)])
           (match (how-of env f)
             [(lower:known_fun arity)
              (and (< 0 n arity)
                   (args-fit? env args (known-slots env f n)))]
             [(lower:alias _) #f]
             [(lower:multi _) #f]
             [(lower:unknown) (imported-pap? env f name args full)]))])))

  ;; Is f (name's alias target) an imported fun N applied to args, a
  ;; pap value? Yes when 0 < n < N, f is not a unary class op, every
  ;; slot is a known scalar rep (so n Core args are n atoms) and the
  ;; args fit. Slots come from name's TYPE (Note [Imported functions]
  ;; in (vhc backend lower-env)).
  (define (imported-pap? env f name args full)
    (let ([k (imported-fun-arity env f)]
          [n (length args)])
      (and k (< 0 n k) (not (unary-op? env f))
           (let ([slots (callee-slots env name full n)])
             (and (for-all scalar-slot? slots)
                  (args-fit? env args slots))))))

  ;; Is the slot's rep known and not a tuple or sum?
  (define (scalar-slot? s)
    (let ([r (slot-rep s)])
      (and r (not (ubx-rep? r)))))

  (define (args-fit? env args slots)
    (cond
      [(null? args) #t]
      [else (and (fits? env (car args) (car slots))
                 (args-fit? env (cdr args) (cdr slots)))]))

  ;; Does the arg e go into slot s with nothing forced, and nothing
  ;; evaluated that is not ok-for-speculation (Note [ANF and floats])?
  ;; Slots here are a worker's, a known fun's or a primop's: their rep
  ;; is known. In the lazy-floats mode a non-trivial arg that is not
  ;; lifted fits only when it is a tuple or sum var (its atoms need no
  ;; float), and a strict field takes no value def of the group (Note
  ;; [Recursive lets]).
  (define (fits? env e s)
    (let ([a (trivial env e)]
          [rep (slot-rep s)])
      (cond
        [a (not (and (slot-strict? s) (or (atom-unforced? a) (placeholder? env a))))]
        [(not rep) (error 'fits? "slot of unknown rep" e)]
        [(and (not (core:lifted? rep)) (lazy-floats? env)) (some? (multi-atoms env e))]
        [(not (core:lifted? rep)) (ok-for-spec? env e)]
        [(slot-strict? s) (value? env e)]
        [else #t])))

  ;; Is the atom a a value def of the rec group, in the lazy-floats
  ;; mode?
  (define (placeholder? env a)
    (match a
      [(ir:use v) (rec-value? env v)]
      [(ir:lit _) #f]
      [(ir:str _) #f]
      [(ir:void) #f]))

  ;; Is e ok for speculation? See Note [ANF and floats].
  (define (ok-for-spec? env e)
    (match e
      [(core:var _)
       (let ([a (trivial env e)])
         (or (and a (not (atom-lifted? a))) (some? (multi-atoms env e))))]
      [(core:lit _) #t]
      [(core:app _ _) (or (prim-ok-for-spec? env e) (ubx-ok-for-spec? env e))]
      [(core:lam bndrs body) (or (exists value-bndr? bndrs) (ok-for-spec? env body))]
      [(core:let _ _) #f]
      [(core:case _ _ _ _) #f]
      [(core:cast inner _) (ok-for-spec? env inner)]
      [(core:tyarg _) #t]
      [(core:coarg _) #t]
      [(core:fcall _ _ _ _ _) #f]))

  ;; ok-for-spec? of an app: a saturated primop only.
  (define (prim-ok-for-spec? env e)
    (let-values ([(head full) (collect-app-args e)])
      (let ([name (head-name head)])
        (cond
          [(not name) #f]
          [(lookup-prim-head env name)
           => (lambda (h)
                (match h
                  [(lower:primop op) (primop-ok-for-spec? env op name full)]
                  [(lower:pseudo _) #f]
                  [(lower:unsafe_coerce) #f]
                  [(lower:nospec) #f]))]
          [else #f]))))

  ;; ok-for-spec? of an app: a saturated unboxed worker whose args
  ;; that are not lifted are ok (GHC: a con app is ok). A lifted one is
  ;; a thunk or a value, cheap to make early.
  (define (ubx-ok-for-spec? env e)
    (let-values ([(head args) (collect-app e)])
      (cond
        [(ubx-head env head)
         => (lambda (w)
              (let ([n (ubx-arity w)])
                (and (= n (length args))
                     (for-all (lambda (s a)
                                (let ([r (slot-rep s)])
                                  (or (and r (core:lifted? r)) (ok-for-spec? env a))))
                              (worker-slots env e n)
                              args))))]
        [else #f])))

  ;; The primop op (its extid name) applied to full: saturated, and
  ;; GHC's div rule, or an op that is ok and its unlifted args too.
  (define (primop-ok-for-spec? env op name full)
    (let ([args (filter value-arg? full)]
          [m (p:primop-arity op)])
      (cond
        [(not (= (length args) m)) #f]
        [(and (p:primop-div_like op) (> m 0) (nonzero-lit? (list-ref args (- m 1))))
         (for-all (lambda (a) (ok-for-spec? env a)) (list-head args (- m 1)))]
        [(primop-ok-for-speculation? op)
         (for-all (lambda (r a) (or (and r (core:lifted? r)) (ok-for-spec? env a)))
                  (prim-reps env op name full m)
                  args)]
        [else #f])))

  ;; Is e a number literal that is not zero (GHC's isZeroLit, negated)?
  (define (nonzero-lit? e)
    (match e
      [(core:lit l)
       (match l
         [(core:num _ v) (not (= v 0))]
         [else #f])]
      [else #f]))

  ;;; App helpers

  ;; The head of e and its value args, in order. Casts, type args and
  ;; lams of type binders only go; nested apps are one.
  (define (collect-app e)
    (match e
      [(core:app fn args)
       (let-values ([(head more) (collect-app fn)])
         (values head (append more (filter value-arg? args))))]
      [(core:cast inner _) (collect-app inner)]
      [(core:lam bndrs body)
       (if (exists value-bndr? bndrs) (values e '()) (collect-app body))]
      [(core:var _) (values e '())]
      [(core:lit _) (values e '())]
      [(core:let _ _) (values e '())]
      [(core:case _ _ _ _) (values e '())]
      [(core:tyarg _) (values e '())]
      [(core:coarg _) (values e '())]
      [(core:fcall _ _ _ _ _) (values e '())]))

  (define (value-arg? a)
    (not (core:tyarg? a)))

  ;; collect-app with the type args kept, in order. A type arg outside
  ;; a type lam on the way is the lam's, not the head's: it goes.
  (define (collect-app-args e)
    (let-values ([(head args lam?) (collect-args e)])
      (values head args)))

  ;; collect-app-args, and whether a type lam was on the way.
  (define (collect-args e)
    (match e
      [(core:app fn args)
       (let-values ([(head more lam?) (collect-args fn)])
         (values head (append more (if lam? (filter value-arg? args) args)) lam?))]
      [(core:cast inner _) (collect-args inner)]
      [(core:lam bndrs body)
       (if (exists value-bndr? bndrs)
           (values e '() #f)
           (let-values ([(head more lam?) (collect-args body)])
             (values head more #t)))]
      [else (values e '() #f)]))

  ;; The args of the app e, type args kept (collect-app-args).
  (define (full-args e)
    (let-values ([(head args) (collect-app-args e)])
      args))

  ;; The name of e when it is a var.
  (define (head-name e)
    (match e
      [(core:var name) (some name)]
      [(core:lit _) none]
      [(core:app _ _) none]
      [(core:lam _ _) none]
      [(core:let _ _) none]
      [(core:case _ _ _ _) none]
      [(core:cast _ _) none]
      [(core:tyarg _) none]
      [(core:coarg _) none]
      [(core:fcall _ _ _ _ _) none]))

  ;; The name name stands for when applied: local-target, then the
  ;; target of an own alias top (top-alias, Note [Tops]).
  (define (alias-target env name)
    (let ([t (local-target env name)])
      (or (top-alias env t) t)))

  ;; The name a local alias of a var stands for, else name itself. An
  ;; alias acts as its target: a known fun stays one (Note [Lets]).
  ;; The atom of a local alias is never a local alias: trivial gives
  ;; the target's atom.
  (define (local-target env name)
    (match (how-of env name)
      [(lower:alias a)
       (match a
         [(ir:use v) (ir:var-name v)]
         [(ir:lit _) name]
         [(ir:str _) name]
         [(ir:void) name])]
      [(lower:known_fun _) name]
      [(lower:multi _) name]
      [(lower:unknown) name]))

  ;; Is v lifted and not known-evaluated, so maybe a thunk?
  (define (unforced? v)
    (and (core:lifted? (ir:var-rep v)) (not (ir:var-evaluated v))))

  (define (atom-lifted? a)
    (match a
      [(ir:use v) (core:lifted? (ir:var-rep v))]
      [(ir:lit _) #f]
      [(ir:str _) #f]
      [(ir:void) #f]))

  (define (atom-unforced? a)
    (match a
      [(ir:use v) (unforced? v)]
      [(ir:lit _) #f]
      [(ir:str _) #f]
      [(ir:void) #f]))

  ;; A slot that is not a strict field.
  (define (lazy-slot rep)
    (make-slot (some rep) #f))

  ;; a when its rep is known, else b.
  (define (known-slot a b)
    (if (slot-rep a) a b))

  ;; A slot of unknown rep per arg.
  (define (unknown-slots args)
    (map (lambda (a) (make-slot none #f)) args))

  ;; The slots of the first n args of name, from its TYPE instantiated
  ;; by full, the args with the type args (Note [Reps from types]).
  (define (callee-slots env name full n)
    (let ([ty (type-of env name)])
      (if ty
          (map (lambda (r) (make-slot r #f)) (list-head (inst-reps env ty full n) n))
          (make-list n (make-slot none #f)))))

  ;; The slots of the first n params of name, a known fun.
  (define (known-slots env name n)
    (map lazy-slot (list-head (param-reps-of env name) n)))

  ;; The slots of the first n args of an under-applied worker: lazy,
  ;; since its strict fields are forced in the eta-expanded body.
  (define (given-slots cr n)
    (map lazy-slot (list-head (con-arg-reps cr) n)))

  ;; The slots of cr's REPARGs.
  (define (con-slots cr)
    (map (lambda (r) (make-slot (some (core:reparg-rep r)) (core:reparg-strict r)))
         (core:con-repargs (conref-con cr))))

  (define (cr-name cr)
    (core:con-name (conref-con cr)))

  ;; A lam not at the top of a let or top-level rhs. With value
  ;; binders: let f = fun … in f. With type binders only: its body.
  (define (lower-lam env e)
    (let-values ([(bndrs body) (peel e)])
      (if (exists value-bndr? bndrs)
          (let ([f (fresh! env "f" core:lifted #t)])
            (ir:make-let f (lower-fun env bndrs body) (ir:make-atom (ir:make-use f))))
          (begin
            (bind-tyvars! env bndrs)
            (let ([x (lower-expr env body)])
              (unbind-tyvars! env bndrs)
              x)))))

  ;;; Atoms

  ;; The atom of e when e is trivial: a var (not a worker), a literal
  ;; (not a label), a coarg, a cast, a type app or a type lam of one.
  ;; Else none.
  (define (trivial env e)
    (match e
      [(core:var name) (var-atom env name)]
      [(core:lit l) (lit-atom env l)]
      [(core:app fn args)
       (if (for-all core:tyarg? args)
           (trivial env fn)
           (let ([s (ucm-strip env e)])
             (if (eq? s e) none (trivial env s))))]
      [(core:lam bndrs body) (if (exists value-bndr? bndrs) none (trivial env body))]
      [(core:let _ _) none]
      [(core:case _ _ _ _) none]
      [(core:cast inner _) (trivial env inner)]
      [(core:tyarg _) none]
      [(core:coarg _) (some ir:void)]
      [(core:fcall _ _ _ _ _) none]))

  ;; e without the erased workers, unary class ops and identity heads
  ;; at its head: MkN @t x is x, op @t d is d (Note [Unary class
  ;; magic]), coerce @r @a @b d x and unsafeCoerce# … x are x (Note
  ;; [Magic ids]). Else e itself (eq?), with more args too: those are
  ;; applies.
  (define (ucm-strip env e)
    (let-values ([(head args) (collect-app e)])
      (let ([name (head-name head)])
        (cond
          [(not name) e]
          [(identity-arity env name (full-args e))
           => (lambda (k)
                (if (= (length args) k) (ucm-strip env (list-ref args (- k 1))) e))]
          [(not (= (length args) 1)) e]
          ;; lookup-con first: how-of raises on a worker name.
          [(lookup-con env name)
           => (lambda (cr) (if (erased-con? cr) (ucm-strip env (car args)) e))]
          [(prim-name? name) e]
          [(unary-op? env (alias-target env name)) (ucm-strip env (car args))]
          [else e]))))

  ;; The atom of a use of name, or none when it is no atom (a worker, a
  ;; primop, …: no-atom-name?). A local alias is its atom.
  (define (var-atom env name)
    (cond
      [(and (makestatic-id? name) (some? (lookup-ext env name)))
       (error 'var-atom "makeStatic not floated: run float-statics first" name)]
      ;; (##): a worker, but zero-width (Note [Unboxed tuples]).
      [(unit-worker? env name) (some ir:void)]
      [(no-atom-name? env name) none]
      ;; The Prim ids that are atoms (Note [Magic ids]).
      [(prim-name? name)
       (match name
         [(core:e _ _ occ)
          (some (if (string=? occ "nullAddr#") (ir:make-lit core:nulladdr) ir:void))]
         [(core:l _ _) (error 'var-atom "l name" name)])]
      [else
       (match (how-of env name)
         [(lower:alias a) (some a)]
         [(lower:multi _) none]
         [(lower:known_fun _) (some (ir:make-use (var-of env name)))]
         [(lower:unknown) (some (ir:make-use (var-of env name)))])]))

  ;; Is name (##), the unboxed worker of arity 0?
  (define (unit-worker? env name)
    (cond
      [(unboxed-worker env name)
       => (lambda (w)
            (match w
              [(lower:utuple n) (= n 0)]
              [(lower:usum _) #f]))]
      [else #f]))

  ;; Is name in ghc-internal's GHC.Internal.Prim (prim-module? in (vhc
  ;; backend imports))?
  (define (prim-name? name)
    (match name
      [(core:e u m _) (prim-module? u m)]
      [(core:l _ _) #f]))

  ;; The atom of the literal l. Every literal is one, as static-lit? in
  ;; (vhc backend rep) assumes; an fwrapper label with no signature is
  ;; the one exception: none (lower-lit raises the diag). A string is a
  ;; str of its index (Note [String table] in (vhc backend lower-env)),
  ;; and so is an fwrapper label, of its signature. Another label is a
  ;; lit.
  (define (lit-atom env l)
    (match l
      [(core:num _ _) (some (ir:make-lit l))]
      [(core:bignat _) (some (ir:make-lit l))]
      [(core:char _) (some (ir:make-lit l))]
      [(core:string bv) (some (ir:make-str (string-index env bv)))]
      [(core:nulladdr) (some (ir:make-lit l))]
      [(core:label name _)
       (if (fwrapper-label? env name)
           (let ([k (wrapper-string-index env name)])
             (and k (some (ir:make-str k))))
           (some (ir:make-lit l)))])))
