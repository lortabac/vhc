# Codegen fixtures

Hand-written Core for tests/unit/codegen.ss. Each file reads, lints
and lowers clean, and its IR lints clean. The test compiles the
module's code (vhc backend codegen) at levels 3 and 2, loads the .so
in the test process and calls its tops; then it does the same through
bin/vhc-backend compile.

Each NAME.vcore is built from src/NAME.ss by `make
gen-vcore-fixtures` (tools/vcore-build.ss), as in tests/lower. Edit
the .ss, not the .vcore, then run the target.
tests/unit/vcore-build.ss builds every source again and compares.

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
- foreign.vcore: foreign calls and stubs (S04.T05), module Ccall
  (not Foreign: tests/lower/foreign.vcore is loaded in the same
  process): strlen of a str (an addr arg, a word64 result), labs
  called unsafe and safe (one %f define), srand (a void result, one
  value), a missing C symbol (loads, raises at the call), sin under an
  eta fun ($wccall), the stg_paniczh primcall (a Haskell exception),
  the stg_vhcProbe primcall and popCnt# (stubs: the runtime lacks
  them), and two writeCharArray# at one index then a read (order) or
  at two (both): the order of effects, and no eval dropped. The test
  passes the byte array in.
