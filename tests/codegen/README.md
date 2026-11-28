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
