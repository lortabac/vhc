# Lowering fixtures

Hand-written Core for tests/unit/lower.ss. Each file reads and lints
clean. The test lowers it, compares each top with a datum, checks
that the module's decls are the file's, and runs the IR lint on the
IR ((vhc backend ir-lint)). Every file lowers as a whole except
unsupported.vcore, reppoly.vcore and cont.vcore: their entries are
lowered one at a time. static-forms.vcore, static-scope.vcore and
static-diag.vcore are lowered after float-statics, as compile does.
Entries are one line each (the canonical text, D163).

Each NAME.vcore is built from src/NAME.ss by `make
gen-vcore-fixtures` (tools/vcore-build.ss). Edit the .ss, not the
.vcore, then run the target. A source is Scheme: `;` comments and
helper defines, then an expression whose value is the list of the
file's lines as datums, `(vhc-core 2)` first. The tool writes one
canonical line per datum and checks that it reads back, prints back
byte for byte and lints clean. tests/unit/vcore-build.ss builds every
source again and compares it with the committed .vcore.

- erasure.vcore: casts, type args and type binders go; a cobndr is a
  zero-width param; a coarg body is void; a lam in expression position
  is let f = fun … in f.
- tail.vcore: the tail force (D123): lifted params and imported ids
  are forced; own funs, unlifted vars (int and unlifted) and literals
  are not; a top rec of lambdas is one fun per def.
- decls.vcore: an own data decl goes through to the IR module as is.
- calls.vcore: known funs (call, pap, over-application), unknown and
  imported heads (eval then apply), a head that is no var, a coarg
  arg (void), cast and type-lam heads.
- anf.vcore: args become atoms left to right: thunks, a lambda arg
  (fun), an under-applied fun (pap), an unlifted arg (eval); the rep
  of an unknown callee's param comes from its TYPE (a local fn, an
  imported fn, the extra arg of an over-application, a type lam's
  kind).
- heads.vcore: an arg in an unknown slot whose head is no var (D255):
  `(case b of _ -> sink) ARG`, ARG a case head (veritas's shape; a
  lifted, an Int#, a tuple and a forall result), a let head, a let
  arg (lifted and Int#), a rec let head, two shadowing let heads, a
  cast head (case or var, through a newtype), a lam head (Int#,
  partial) and type lam heads (one where only y's REP gives the rep).
  The rep comes from ARG's own type.

- cons.vcore: workers: nullary, lazy and strict fields, eta-expansion,
  I# of an Int# arg, cons as args (con rhs, or a thunk when a strict
  field needs a force or an unlifted arg needs an eval).
- reps.vcore: reps from types and decls: a State# param (zero), a
  type family param (lifted), an unlifted datatype (its con's var is
  unlifted, from the decl's kind).
- bindings.vcore: lets: an alias (of a known fun too: still a call or
  a pap), an unlifted let (eval), a let of a fun, a con (its floats
  outside), a pap, a thunk (a con with a strict field to force too), a
  let as an arg, an over-applied local fun (slots from its TYPE). Tops:
  a CAF and its tail force (D123), static cons (a forward ref in a
  strict field), a CAF in a strict field and a con arg (thunks), a pap,
  a use of a static top (not forced).
- letrec.vcore: local recs (Note [Recursive lets] in (vhc backend
  lower)): joinrecs of tail-called funs, a letrec with a pap and an
  escaping fun; mixed groups: xs = 1 : xs (the I# float in the
  group), two thunks, a con + thunk + fun (no joinrec, known_calls
  #t from a thunk member), a rec alias, s = s, a thunk float where
  an eval would be (I# (y +# 1#)), a lambda value whose body keeps
  the usual floats, a strict field of a group con (a thunk def), a
  nested con with a strict group field (a thunk float), a group fun
  as a con arg (known_calls #f); groups nested in a thunk and in a
  lambda, an inner value holding an outer one in a strict field;
  tuple and sum vars as args (values) and tuple and sum worker args
  (thunks); a pap value with a thunk float, a pap of a group fun
  (known_calls #f); strict fields holding earlier floats; a strict
  field holding a later group fun.
- case.vcore: the generic case: the scrutinee is eval-bound, the case
  binder evaluated, an alias when the scrutinee is in WHNF (a literal,
  an unlifted or evaluated var), field binders (strict ones evaluated),
  alits, an empty case, an unlifted scrutinee, an existential (its kind
  gives a slot rep), an empty case on a lifted non-trivial scrutinee
  (eval, then case … []).
- box.vcore: transparent boxes: a case on a box con (I#, an own Int#
  box, an unlifted ByteArray# box, one with an existential) is eval n
  = (atom b), no case node; a default beside it goes; on an evaluated
  scrutinee the case binder is an alias. Generic: a default-only case,
  a record with one lifted field, two cons, a one-zero-field con (tag).
- list.vcore: List keeps Core's con names (acon [] and :, con :, con
  []); a static top nil = con [] [].
- gadt.vcore: a GADT equality REPARG binder is a zero-width field
  var; a cobndr among a con's existentials is no IR binder, and its
  coarg in a worker app fills no field (con MkX [x], a static top).
- unary.vcore: unary classes (UCM1): own selectors (method, superclass,
  a field of type a) are fun (d) d; a non-unary selector is a case;
  a dfun C:UC @Int $cop is a thunk of $cop, one with a dict arg a fun
  of a pap; an op applied to more args is an apply of the dict (slots
  from the op's TYPE, through an alias too), or a call when the dict
  is a known fun or an alias top of one ($fUCInt: a call of $cop,
  S06.T01e), or an eval then an apply when it is no atom; a
  worker with more args through a cast applies its field; casts
  around the op or the dict, and nested workers, go; a bare C:UC is
  the identity fun, a bare op a use; imported ops (unary: d; not
  unary: an apply); a dfun call is a call; an erased acon case is
  lazy (case binder and field are aliases, or a thunk; a default
  beside it goes; a default-only case forces); x = C:K @T A is con A,
  and is a value in a strict field.
- prims.vcore: table primops: +# in tail, two unlifted args in ANF
  order, an unlifted arg to an unknown callee, a prim scrutinee, a
  bare negateInt# (eta fun), a partial maskAsyncExceptions# (a zero
  eta param), an over-applied raise#, newMutVar# (a lazy arg, a
  State# token, a tuple result in tail), writeMutVar# (zero result by
  eval), the ok-for-spec floats (I# (y +# 1#) and I# (quotInt# y 3#)
  are values, quotInt# y z and y 0# thunks), x = K negateInt# and
  f = negateInt# (CAFs), tagToEnum# @Bool (tail, partial), dataToTag
  at Int and Double (box: 0), Bool, a 3-con type, Large, partial, on
  an evaluated arg, and at a type var (Small and Large: the prim, the
  PrimopWrappers shape).
- magic.vcore: magic ids: seq in tail, in a lazy arg (thunk),
  partial and bare (eta funs), with a non-trivial first arg,
  over-applied, at Int#; coerce (trivial, non-trivial, partial: the
  identity), unsafeCoerce# at one rep; realWorld#, void#, proxy#
  (void) and nullAddr# (lit nulladdr) as args; the DataToTag merge at
  Int and Double (box: 0), Bool, a 3-con type, Large, through a cast
  on the dict, and the dict as a value (eta fun with the box rule);
  the unsafeEqualityProof case (wild dead, wild used: the proof's
  var, nested); lazy and runRW# (applies).
- foreign.vcore: foreign calls: ccall unsafe sin under-applied (eta
  fun, as GHC's $wccall), ccall safe cos (safe kept), a safe dynamic
  ccall under-applied (fdyn: the eta fun, the address first) and an
  unsafe one fully applied (fdynu), primcall stg_paniczh (res (tuple
  zero zero)) and stg_vhcProbe (any static primcall), and fwrp, a
  wrapper's createAdjustor call with its fwrapper entry: the label is
  str 0, its signature "pure int > int", before the typestring "L"
  (str 1). Lowers as a whole; lower.ss checks the strings.
- capi.vcore: capi calls with the store's shapes (Note [capi calls]):
  fcntl with 3 and 2 args (two entries), write unsafe and safe (one
  entry, each op keeps its safety), read with two headers (two
  entries), the macro S_ISDIR, the values SEEK_END and
  CLOCK_PROCESS_CPUTIME_ID applied to realWorld#, an Addr# arg, an
  interruptible lseek fully applied, and S_ISDIR again (its entry
  shared). Each is a ccall of vhc_capi_main_Capi_K. Lowers as a whole;
  tests/unit/capi.ss checks its stub against
  tests/codegen/Capi.capi.c.golden.
- unsupported.vcore: what M2 does not lower (D191 (7) 6), one top
  each: dynamic capi, a dynamic ccall whose first arg is a Double#
  (no address), a static value, and four wrapper labels whose
  fwrapper TYPE has no C type (a type var, Levity: two cons, Int#: a
  prim, and a [Int] result). Each is lowered with the others stubbed
  and gives its "unsupported in M2: …" message. Three fexports on the
  tops xarg, xres and xname: a Levity arg, a [Int] result, and the C
  name a.b. They are left out of that run. Each is then lowered
  alone, every top stubbed, and its diag is at its binder's entry.
  lower.ss also checks two bad fexports (the first wins), a bad
  entry with a bad fexport (the entry wins) and the reserved
  prefixes. Same header and extdecls as foreign.vcore (module
  Foreign).
- reppoly.vcore: rep-polymorphic primop results, one value, as GHC
  (#21868): catch# at Int# (in tail, and bound: a let-values of one
  value), keepAlive# at (# State# s, Int# #) (in tail, and bound),
  raise# at a rep variable in the tail of a rep-polymorphic function
  (the shape of GHC.Internal.Err.error). Built with (tests core-src).
  The last top, catch# at (# Int#, Int# #), gives the diag.
- cont.vcore: the continuation primops (D301): newPromptTag# in a
  case, twice from the same token (two prims stay two); prompt# in
  tail (the body is not forced) and bound; control0# at Int# in tail
  and bound (a let-values of one value). Built with (tests core-src).
  The last top, control0# at (# Int#, Int# #), gives the diag.
- tuples.vcore: unboxed tuples: quotRemInt# bound (let-values) and
  in tail (the prim stays); IO-style ret (values, x lazy), bind (a
  let-values from an apply), a known call's lifted leaf forced; a
  tuple param (two params), passed on, inline (# x, y #), from a call
  (let-values), to an unknown callee (atoms from its TYPE, nested
  too); a pap and an over-application of a fun with a tuple param
  (split after the tuple); nested construction, destructuring, the
  case binder used whole; a 1-tuple; all-zero (# State#, State# #);
  (##) as an arg, a result and a case; unlifted lets (no binding;
  let-values of a prim); a let-bound lambda returning a tuple; an
  under-applied unboxed worker (eta fun, known by its TYPE); a con
  with a strict tuple field (atoms flattened, leaves lazy).
- sums.vcore: unboxed sums: construction of each alt (tag, slot
  casts of Word8#/Int#/Int64#/a literal, dummies 0 and void, word64
  and double dummies); cases on the tag (no default: the first alt
  becomes it; default and one acon; default and two acons; a lone
  acon with no tag test, also on a worker app; a tuple field; a zero
  field is void); a sum in a sum (built, and a case on the inner
  tag); a sum in a tuple; a sum param passed on, inline as an arg,
  from an apply (let-values), to an unknown callee, the case binder
  used whole; a let of a sum (no binding); a bare sum worker (eta
  fun); a con with a strict sum REPARG (lifted slot lazy), built and
  scrutinized; EmptyCase on a sum and on a tuple.
- joins.vcore: join points (D91): a shared fail (# #) and nested
  fails (the outer jumped to from the inner's rhs); a local loop and
  even/odd (joinrecs); a letrec with an escaping binder (letrec,
  per-binder known_calls); nullary joins of a thunk and of Int#
  (also a nested ok-for-spec eval); evals that stay (a call, a
  can_fail quotInt#); thunks that stay (forced in a scrutinee, an arg
  in one alt, captured by a thunk); joins in an eval rhs, after seq,
  through an alias, with a tuple param and a tuple result; the
  extra-lambda case (a pap: no join); known_calls #t (a call in a
  thunk, a scrutinee, an over-application, some tail calls, dead)
  and #f (a pap, an arg); exported and local tops stay #f.
- strings.vcore: string literals (D192 (3)): str atoms in a fun
  body, a CAF, a thunk arg, a local Addr# let and a scrutinee; the
  same bytes share one index; Addr# tops (string INDEX), one sharing
  an atom's index, and a use of one; an empty string; TrNameS of a
  string (static con) and the $trModule shape (CAF, no hoisting);
  exact float and double literals and a bignat in static cons. The
  module's strings are checked in order.
- statics.vcore: top kinds (Note [Top kinds] in (vhc backend rep)),
  rec defs too: a TyCon-like static con (word64 > 2^63), a nested con
  (CAF), xs = 1 : xs (CAF) and ys = one : ys (static, self-reference),
  two CAFs in a rec, a rec of a con, a fun and a CAF, the $fC/$cop
  rec (CAF alias; $cop's op @T $fUCT x calls $cop, S06.T01e), the
  unsafeEqualityProof shape, x = x, static paps
  (var evaluated, a value in a strict field, not forced on use, one of
  a str atom), a static cycle through a strict field and a pap arg
  (s1 = S 0# pz; pz = f3 s1), and CAFs: a pap of (##), an imported
  head, a bare fun.
- aliases.vcore: own alias tops (S06.T01e, Note [Alias tops] in (vhc
  backend lower-env)): a call of one calls its target. A var, a chain,
  a type app, a cast, a unary dict (C:UC of a cast); a call, a pap,
  an over-application, a let pap value, a local alias of one; an
  alias of a unary op (op @Int $fUCInt x calls $cop; myop @Int d is
  d). What stays an apply: a cycle (b1 = b2; b2 = b1, s = s, b3 = b1),
  a bare worker, I#, (+#), an alias of a CAF that does work (k, still
  forced: shared), a caf stub (const). The alias tops stay CAFs, and
  an atom use still names them. The test also checks top-alias and
  the iface kinds.
- static-forms.vcore: static forms (makeStatic calls, Note [Static
  forms] in (vhc backend statics)): under a lambda, several in one
  module and two in one entry, e an own CAF, a CAF-shaped app and a
  function, a site under a type lambda, a nested one. The
  StaticPtr and StaticPtrInfo extdecls are as the plugin gives them.
  tests/unit/statics.ss checks the float, lower.ss the lowered
  $static tops.
- static-scope.vcore: static forms and what is in scope: closed
  local lets the form uses (a local recursive go, a local rec CAF xs,
  a chain of nonrec lets, one not taken), a site inside the rec group
  it uses, a site under a lam's and an existential alt's type binders
  (outer first), a site in a top-level rec group, strict lets
  (`let !x`, a DEFAULT-only case: alone with two forms, after a lazy
  let, of an unlifted Int#, with a static form as rhs), copied as the
  case. tests/unit/statics.ss
  checks the float, lower.ss the lowering.
- static-diag.vcore: a static form whose e has a dynamic capi call,
  for the diag line of a new top (tests/unit/statics.ss, through
  bin/vhc-backend), and an unpackCString# extid the float must not
  add twice.
- fexports.vcore: foreign exports (Note [Foreign exports] in (vhc
  backend lower)), one per kind of token, on the tops f0 … f9 (each
  \x -> x). Its own boxes, one per rep token, and IO as an abstract
  extdecl. The entries: io (int32) > int32, pure (double) > double,
  io (bool) > bool, io (word32) > word32 (Char), io () > void, io
  (addr addr) > int32 (Ptr, a forall), io (addr addr word8 float
  int) > int (FunPtr, StablePtr), pure (int) > void, io (int8 int16
  int64 word word16 word32 word64) > word64, and pure () > int (a
  value). f5 is a rec; f9's export is capi. lower.ss checks the
  entries and that each binder is its top's var;
  tests/unit/capi.ss compares the stub with
  tests/codegen/Fexports.capi.c.golden, codegen.ss checks the
  register forms, and vhc-backend.ss compiles it (also with a bad C
  name on f5: the diag at f5's line).
- wrappers.vcore: fwrapper labels, one wrapper per kind of token
  (Note [Wrapper signatures] in (vhc backend lower-env)). Its own
  boxes (Dbl, Flt, FunPtr, I32, Ptr, StablePtr, W8) and IO as an
  abstract extdecl. Each top w0 … w8 is \g -> g &<wrapper>; the label
  is a str of the signature. The TYPEs give "io int32 > int32",
  "pure double > double", "io bool > bool", "io word32 > word32"
  (Char), "io > void", "io addr addr > int32" (a forall), "io addr
  addr word8 float int > int", "pure int > void", and w8's is w0's
  (the same string). lower.ss checks the strings in order.
- labels.vcore: label literals (S05.T01c), each a lit atom. Its own
  box Ptr. Tops: flags = Ptr &RtsFlags and finalizerFree = /\a. Ptr
  &free (cafs that build the con), a label as a prim arg (caps) and
  under plusAddr# (user), free again in a fun (freeAgain), and
  RtsFlags as a function (flagsFn), a label under a cast (castFlags)
  and as the arg of a would-be static pap of the own fun mk
  (papFlags). lower.ss checks the IR, and that the label tops are
  cafs in both ifaces.

## Where each construct is used

`file:N` is line N of `tests/lower/file`: the Core entry whose IR
has the construct. Lines are for the current fixtures. The coverage
test in tests/unit/lower.ss checks that the corpus has every
constructor of `vhc/chr/ir.chr` (module aside: it is the container)
and known_calls #t and #f.

### IR constructors (vhc/chr/ir.chr)

| Type | Constructor | Where |
|---|---|---|
| var | `var` | everywhere; tail.vcore:15 |
| atom | `use` | tail.vcore:15 |
| atom | `lit` | case.vcore:21, anf.vcore:23; bignat strings.vcore:44; label labels.vcore:39 |
| atom | `str` | strings.vcore:29, statics.vcore:28 |
| atom | `void` | erasure.vcore:19, magic.vcore:52, sums.vcore:34 |
| rhs | `fun` | tail.vcore:15 |
| rhs | `thunk` | anf.vcore:17, letrec.vcore:33 |
| rhs | `con` | cons.vcore:21, letrec.vcore:32 |
| rhs | `pap` | calls.vcore:17, statics.vcore:43 |
| rhs | `string` | strings.vcore:32, strings.vcore:34 |
| effect | `no_effect` | prims.vcore:39 |
| effect | `can_fail` | prims.vcore:50, joins.vcore:35 |
| effect | `throws_exception` | prims.vcore:45 |
| effect | `read_write_effect` | prims.vcore:46, foreign.vcore:20 |
| op | `primop` | prims.vcore:39 |
| op | `foreign` | foreign.vcore:20, foreign.vcore:22 |
| expr | `atom` | tail.vcore:15 |
| expr | `call` | calls.vcore:16 |
| expr | `apply` | calls.vcore:20, calls.vcore:21 |
| expr | `prim` | prims.vcore:39, foreign.vcore:21 |
| expr | `let` | bindings.vcore:24 |
| expr | `letrec` | letrec.vcore:32, joins.vcore:30 |
| expr | `eval` | tail.vcore:15 (tail force), anf.vcore:24 |
| expr | `case` | case.vcore:20; empty case.vcore:25 |
| expr | `join` | joins.vcore:26 |
| expr | `joinrec` | joins.vcore:28, letrec.vcore:27 |
| expr | `jump` | joins.vcore:26 |
| expr | `values` | tuples.vcore:29, sums.vcore:34 |
| expr | `let-values` | tuples.vcore:30, sums.vcore:48 |
| bind | `bind` | letrec.vcore:32 |
| jbind | `jbind` | joins.vcore:28 |
| alt | `alt` | case.vcore:20 |
| top | `top` | every entry |
| module | `module` | every file (the container) |
| fun flag | known_calls `#t`, `#f` | joins.vcore:39, tail.vcore:15 |

### Lowering rules (spec §7.3)

| Rule | Where |
|---|---|
| Results in WHNF: the tail force (D123) | tail.vcore:15 (param), tail.vcore:17 (imported), bindings.vcore:32 (CAF); not forced: tail.vcore:16, tail.vcore:18 |
| Zero-width params kept (D29) | erasure.vcore:19 (cobndr), reps.vcore:18 (State#), prims.vcore:44 (eta) |
| known_calls (D53, D101) | #t joins.vcore:39, letrec.vcore:34; #f joins.vcore:44 (pap), joins.vcore:54 (tops) |
| State tokens and effects (D33) | prims.vcore:46 (newMutVar#), prims.vcore:47 (writeMutVar#); foreign calls read_write_effect foreign.vcore:20 |
| Unboxed tuples flattened (D89) | tuples.vcore:27, tuples.vcore:32 (param), tuples.vcore:30 (let-values), tuples.vcore:47 (all zero) |
| Unboxed sums: tag and slots (D89) | sums.vcore:34 (build), sums.vcore:36 (case), sums.vcore:57 (nested) |
| Join points: a fun (D91) | joins.vcore:26, joins.vcore:27 |
| Join points: joinrec | joins.vcore:28, joins.vcore:29, letrec.vcore:27 |
| Join points: nullary | joins.vcore:31, joins.vcore:32 (Int#) |
| Saturated primops (eta) | prims.vcore:43, prims.vcore:44, foreign.vcore:20 |
| Recursive data in letrec | letrec.vcore:32 (xs = 1 : xs), letrec.vcore:34; tops statics.vcore:32, statics.vcore:53 |
| Strings: str atoms, string tops | strings.vcore:29, strings.vcore:34 |
| EmptyCase | case.vcore:25, case.vcore:28, sums.vcore:63 |
| Static forms (D124) | none: M3 |

Other lowering topics (Notes in (vhc backend lower)):

| Topic | Where |
|---|---|
| Erasure: casts, types, coercions | erasure.vcore:15, erasure.vcore:18 |
| Calls: known, pap, over, unknown | calls.vcore:16, calls.vcore:17, calls.vcore:19, calls.vcore:20 |
| ANF of args | anf.vcore:18 |
| Workers and strict fields | cons.vcore:22, cons.vcore:29 |
| Tops and statics (Note [Top kinds]) | statics.vcore:27, statics.vcore:43 |
| Magic ids | magic.vcore:41 (seq), magic.vcore:48 (coerce), magic.vcore:59 (unsafeEqualityProof) |
| Foreign calls | foreign.vcore:20; dynamic foreign.vcore:22, foreign.vcore:23, FFI:81 |
| Wrapper labels: a str of the signature (Note [Wrapper signatures] in (vhc backend lower-env)) | foreign.vcore:27 (createAdjustor), FFI:83; wrappers.vcore:44 to wrappers.vcore:52, one per kind of token |
| Foreign exports: IR entries (Note [Foreign exports] in (vhc backend lower)) | fexports.vcore:68 to fexports.vcore:77, one per kind of token; FFI:91, FFI:92 |
| Unary classes | unary.vcore:28, unary.vcore:33 |
| Alias tops (Note [Alias tops]) | aliases.vcore:20, aliases.vcore:44 (alias of a CAF), aliases.vcore:58 (unary dict) |
| Transparent boxes | box.vcore:23 |
| List names | list.vcore:18 |
| GADT and cobndrs | gadt.vcore:19, gadt.vcore:21 |

### Unsupported in M2 (D191 (7) 6)

| Construct | Message | Where |
|---|---|---|
| dynamic capi call | `dynamic capi foreign call` | unsupported.vcore:20 |
| dynamic ccall with no Addr# first arg | `dynamic foreign call with no Addr# first arg` | unsupported.vcore:21 |
| ccall of a value | `foreign import of the value errno` | unsupported.vcore:22 |
| wrapper whose TYPE has no C type | `foreign import wrapper L: no C type for T` | unsupported.vcore:23 (a type var), unsupported.vcore:24 (two cons), unsupported.vcore:25 (a prim), unsupported.vcore:26 (the result) |
| dynamic primcall | `dynamic primcall` | none |
| capi header that can't be included | `capi header H` | none (lower.ss edits capi.vcore) |
| capi label that is no C identifier | `capi label L` | none (lower.ss edits capi.vcore) |
| foreign export whose TYPE has no C type | `foreign export N: no C type for T` | unsupported.vcore:30 (an arg), unsupported.vcore:31 (the result); the diag is at the binder, unsupported.vcore:27 and 28 |
| foreign export C name that is no C identifier | `foreign export C name not an ASCII C identifier: N` | unsupported.vcore:32; at unsupported.vcore:29 |
| foreign export C name with a reserved prefix | `foreign export C name with a reserved prefix: N` | none (lower.ss edits unsupported.vcore:32) |
| a continuation-style primop with two values | `catch# with a result of more than one value (#21868)` | reppoly.vcore:41; cont.vcore:43 (control0#) |

`FFI:N` is a line of tests/core/golden/main/FFI.vcore, lowered
entry by entry in lower.ss. Also unsupported, built in lower.ss
with no fixture: a string alit, a vector primop (D162), a con of
a type whose kind gives no rep, unsafeCoerce# across reps.
