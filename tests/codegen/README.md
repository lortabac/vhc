# Codegen fixtures

Hand-written Core for tests/unit/codegen.ss, and for
tests/unit/vhc-run.ss (loadlib, loaduse, cyca, cycb) and
tests/unit/show.ss (shows): the last five files below. Each file reads,
lints and lowers clean, and its IR lints clean. The test compiles the
module's code (vhc backend codegen) at levels 3 and 2, loads the .so
in the test process and calls its tops; then it does the same through
bin/vhc-backend compile.

compile needs a .vbi for each module a file imports (spec §9.2). The
ghc-internal ones (and main:Probe, main:Other) are never compiled, so
the tests write stub ifaces first, from the files' own extids and
extdecls (tests/iface-stubs.sls: every imported value is a caf), and
pass their dir with --iface-dir. --out is searched first, so data.vcore
reads the DataLib.vbi that datalib.vcore gave in the same run. In
process, the tests lower against the same stubs. A caf stub makes
every imported value unknown, so its calls are applies; xcall.vcore
gets the real iface of xcalllib.vcore instead (stub-imports-with in
process, --out through the CLI), so its calls are calls.

Each NAME.vcore is built from src/NAME.ss by `make
gen-vcore-fixtures` (tools/vcore-build.ss), as in tests/lower. Edit
the .ss, not the .vcore, then run the target.
tests/unit/vcore-build.ss builds every source again and compares.
The programs of tests/run/core are built the same way, from
tests/run/core/DIR/src and tests/run/core/fail/DIR/src. Their sources
import (tests core-src): helpers, and the decls of the small
ghc-internal modules they link against.

- funs.vcore: functions only, no thunks or data (S04.T01): Int#
  primops, a recursive fun with a literal case, over-application
  (apply1, apply2), a pap top, a top with a State# dummy and a call
  that passes it (0), a local fun with known_calls that drops its
  State# param, a str atom, a string top, a double literal.
- thunks.vcore: thunks, CAFs and forces, no data (S04.T02): a thunk
  with a write in it (forced twice, runs once), a CAF that forces an
  imported fun (the test defines main:Probe.tick), a CAF before the
  fun it calls, a CAF and a local thunk that are <<loop>>, thunks
  inside a thunk, 9 and 8 free vars (thunkv, thunk8), and a letrec of
  a fun and a thunk (a patch).
- data.vcore: data and static cons (S04.T03a, T03b): an enum, a
  Maybe-like type, a 3-con type with 2 records and a strict field, a
  con whose only field is zero (a tag), one record con, 64 fields,
  imported Bool and List, a let rec xs = 1 : xs consumed by sumTake,
  dataToTagSmall# on each kind, write-back of a record field and a
  car (and none for an unused field or a force in a thunk), and a
  con of datalib.vcore's P built through its extdecl. Static con
  tops: pf with two lazy forward fields (patched at load), sm with a
  strict one (built after its target), the static cycle xs = one :
  xs consumed by takeXs. A long lazy list for the constant-memory
  test: from (each element calls main:Probe.tick, which the test
  defines), go (a strict tail-recursive sum), sumFrom (tail calls),
  viaThunk (the list only in slot 2 of a thunk: slot clearing) and
  keep (holds the head: the negative control).
- datalib.vcore: the other module of data.vcore: data P = P Int Int
  and sumP, a case on it.
- tuples.vcore: unboxed tuples and sums, and joins (S04.T04b):
  quotRemInt# in a fun tail (2 values) and its consumers through a
  call, inline and a tail call; a State# part dropped (one value); an
  all-zero return (one value, 0); an apply and a pap that return 2
  values; the sum round trip mk5/cs5 with a pointer dummy (D214);
  the desugarer's shared failure branch (an unlifted nullary join with
  a zero param); a thunk nullary join; a joinrec Int# loop (1e6
  rounds); a join in an eval rhs and one in a let-values rhs;
  write-back of a field forced in a join rhs (data P = P Int Int); and
  clo (a join with free vars and two jumps) with esc (a fun that
  escapes, the control) for the closure test.
- cont.vcore: the continuation primops (D301), module Cont: distinct
  (two newPromptTag# calls from one token, prompt# inside prompt#, a
  capture to the outer tag that drops the inner one: 7; one tag would
  give 107), atInt (control0# at Int#, k resumed once: 42) and twice
  (k resumed twice: 5). The test checks the forms (two
  newPromptTag# calls in distinct, no stub, each prompt# and
  control0# call takes a tag and a fun), then calls the tops at
  levels 3 and 2.
- foreign.vcore: foreign calls and stubs (S04.T05), module Ccall
  (not Foreign: tests/lower/foreign.vcore is loaded in the same
  process): strlen of a str (an addr arg, a word64 result), labs
  called unsafe and safe (two %f defines: the safety counts), srand
  (a void result, one value), a missing C symbol (loads, raises at
  the call), sin under an eta fun ($wccall), labs and llabs through
  dynamic calls of their addresses (dynLabs and dynLlabs unsafe, one
  %d define; dynLabsS safe, a second; dynLabsI interruptible, a
  third), select through its address with 5 args (dynSel), the
  stg_paniczh
  primcall (a panic), the stg_vhcProbe primcall and closureSize#
  (stubs: the runtime lacks them), and two writeCharArray# at one
  index then a read (order) or at two (both): the order of effects,
  and no eval dropped. The test passes the byte array in. It checks
  the %fK and %dK defines (the %d ones after the %f ones), the
  dynamic site, then calls the tops at levels 3 and 2.
- labels.vcore: label literals (S05.T01c), module Labels, with its
  own box Ptr: user reads the TraceFlags bytes of &RtsFlags (0), caps
  reads &enabled_capabilities (1), pfree gives &free (libc's), flags
  = Ptr &RtsFlags (a caf, RtsFlags again: one %l define), pmissing
  (a missing symbol: loads, raises when forced), pbt (&backtraceFree,
  an rts: procedure: no C address), and pext (&vhc_label_probe). The
  test checks the %lK defines, then calls the tops at levels 3 and 2
  and through the CLI. With cc on PATH, it loads the module, then a
  .so with vhc_label_probe, and pext finds it (the load order of
  D242 (4)).
- mismatch.vcore: module Mismatch, an importer of datalib.vcore whose
  extdecl of P has a strict second field, on purpose (S04.T06b). It
  lints clean (Core lint checks one file); compile's cross-check
  against DataLib.vbi fails, exit 2 (tests/unit/vhc-backend.ss).
- datalib2.vcore: module DataLib again, with P's second field strict.
  Its .vbi is the stale interface that data.vcore is compiled against
  in tests/unit/vhc-backend.ss: exit 2.
- xcalllib.vcore: module XLib, the funs that xcall.vcore calls
  (S04.T06c): add2 (fun 2), adder (fun 1, returns a fun), st (a
  State# param), pairSum (a tuple param: fun 3), unitArg (a (# #)
  param: fun 1), ioN (fun 2, but its TYPE is Int# -> IO Int), one (a
  static con), cafV (a caf), addL and twiceL (lifted params: fun 2)
  and cafF (a caf whose value is a fun).
- xcall.vcore: module XCall, calls of imported funs by atoms: an
  exact call, a pap, an over-application (a call then an apply), the
  State# and (##) args as void, a tuple arg flattened (a call and a
  pap), an IO result (2 atoms, 1 arrow), the static con one in a case
  and in a strict field (no force), the caf cafV (forced), nospec
  @Int one (the identity: nospec has no binder anywhere), and papTop
  = add2 5# (a caf, D216). Under-applied imported funs as values
  (S06.T01d): a let of a pap (letPapI, letPapCon: its con arg bound
  outside), a lazy arg pap (argPap), a pap in a rec group (recPap);
  and the lets that stay thunks: saturated (satLet), a tuple slot
  (pairLet), a caf head (cafLet). Own alias tops (S06.T01e): incA =
  add2 (useIncA calls add2, letIncA is a pap value) and cafA = cafF
  (forces cafF); the alias thunks are never forced. The test checks
  the forms, then loads XLib's and XCall's .so (in process and
  through the CLI) and calls the tops.
- loadlib.vcore, loaduse.vcore: a two-module program for
  tests/unit/vhc-run.ss (S05.T01b). Own box type N (so nothing needs
  GHC.Internal.Types at run time) and record Q. LoadLib: k = N 3#
  and q = Q k (static cons), add (fun 2). LoadUse: two = N 2#, sq =
  Q LoadLib.k (reads LoadLib at load: a static ref, so LoadLib loads
  first), the CAFs r = add two k (5) and after = add two two (4),
  boom (quotInt# by 0: divide by zero), and lazyBoom = Q boom (a lazy
  field that raises when printed).
- cyca.vcore, cycb.vcore: an hs-boot cycle for
  tests/unit/vhc-run.ss. CycA reads CycB.qb only in the CAF ra (1);
  CycB's qb = Q CycA.a reads CycA at load. So CycA loads first.
- shows.vcore: module Shows, values for vhc-run's printer
  (tests/unit/show.ss, D219). Own types for each rule of Note [Show]
  in (vhc backend show): Maybe-like Opt, a record, an infix con :|, an
  operator con with 3 fields, unlifted fields of 8 prims, an own box
  N, unpacked fields (an Int, a product, a newtype, a sum: Opt Int
  in a Sum2# REPARG), a zero-width
  field, an existential, a class and its dictionary, a theta REPARG,
  a function field, a newtype and a record newtype. GHC's Bool, Int,
  Char, Double, Float, Word, List, (,) and () come as extdecls; the
  test never loads ghc-internal. Tops: static cons, a string with
  \& cases, a cyclic list, a polymorphic None, and CAFs that raise
  (alone, in a lazy field, at a list's tail, after a char that waits).
- static.vcore: static forms: two makeStatic calls and deRef, which
  takes the value out of the first. The test floats it (read-vcore),
  checks the spt-insert! forms with a runtime that has it and without,
  loads it with a recorder for spt-insert!, and runs --dump-scheme.
- capisys.vcore: capi calls with system headers only (fcntl.h,
  unistd.h, sys/stat.h, stdio.h, time.h, signal.h), so cc compiles its
  stub with no GHC include dir: fcntl, write, S_ISDIR, SEEK_END,
  CLOCK_PROCESS_CPUTIME_ID, sigemptyset and sync (no args, no result).
  isDir (Word32# to Int32#) and seekEnd (an unused Int# to Int32#)
  call theirs on realWorld#. tests/unit/capi.ss compares the stub
  with Capisys.capi.c.golden and, with cc on PATH, builds it into a
  .so in build/test-capi and calls the wrappers, alone and through
  Capisys's own .so.
- Capi.capi.c.golden, Capisys.capi.c.golden: the stubs of
  tests/lower/capi.vcore and capisys.vcore (UPDATE_GOLDEN=1 rewrites
  them).
- Fexports.capi.c.golden: the stub of tests/lower/fexports.vcore,
  export stubs only. FFI.capi.c.golden: the stub of
  tests/core/golden/main/FFI.vcore (real GHC Core), two capi
  wrappers (tan, INT_MAX) and two export stubs (vhc_twice, vhc_neg),
  so it shows the full prelude order. With cc on PATH, capi.ss checks
  both with `cc -fsyntax-only -Wall`, builds FFI's into a .so with
  the seed (tools/native-lib.sh), and calls vhc_twice in a fresh
  process: the slot is empty, so it exits 1 with the message.
