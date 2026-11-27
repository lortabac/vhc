# The runtime

The runtime is the `(vhc runtime …)` libraries under `vhc/runtime/`.
Generated code imports them. The checker runs `--no-types` on them
(spec §2.3, Scope).

## (vhc runtime prims)

`vhc/runtime/prims.sls` is the only place where the runtime uses Chez
internals (spec §8.8). It is a trusted library: the checker reads its
header and types the exports from `checker/prims/vhc-runtime-prims.scm`.
Keep the two in step. Exports are procedures or values, never macros.

| Export | What it does |
|---|---|
| `prims-variant` | `'internal` or `'portable` |
| `(arity-mask f)` | the arity mask of procedure `f`: bit n set if `f` takes n arguments. Same as `procedure-arity-mask`. From 60 parameters it is a bignum (a fixnum has 61 bits: 60 parameters give 2^60): test bits with `bitwise-bit-set?` |
| `(record-ref/unchecked r i)` | field `i` of record `r` |
| `(record-set!/unchecked r i v)` | sets field `i` of `r` to `v` |
| `(record-cas!/unchecked r i old new)` | if field `i` is `eq?` to `old`, sets it to `new`, gives `#t`; else `#f`. May fail spuriously on weak-memory machines: callers retry |
| `(make-pinned-bytevector n [fill])` | a bytevector the GC never moves |
| `(pinned-bytevector-address bv)` | the address of its data |

Contracts:

- Unchecked means unchecked. In the internal variant a bad argument
  (not a procedure, not a record, bad index) is undefined behaviour.
- Record indices are flat: the parent's fields come first. In a child
  with parent fields `a b` and own field `c`, `c` is index 2.
- The portable record operations need a record that is not opaque,
  and the field must be mutable for set and CAS. They are calls, not
  inline code: don't use them inside a D109 window (§8.2). Use the
  record type's own accessors there.
- The internal CAS is Chez's `$record-cas!`, like `vector-cas!`: it
  may fail spuriously on weak-memory machines (not on x86_64), and has
  no memory ordering. Callers retry.
- The portable CAS disables interrupts. It is correct with one
  capability only (M12 revisits it, with memory ordering).
- The address of a pinned bytevector is valid while the bytevector is
  alive. The two pinned procedures are documented Chez 10 and the same
  in both variants.
- Not here yet: `$continuation-link` and `$continuation-stack-length`
  (M4, D125/D126).

## (vhc runtime exception)

`vhc/runtime/exception.sls` holds the condition type the runtime
raises for Haskell exceptions. It is trusted like prims
(`define-condition-type` is not in the checked subset): its types are
in `checker/prims/vhc-runtime-exception.scm`. It uses nothing from
prims, so it is the same in both variants.

| Export | What it does |
|---|---|
| `(make-haskell-exception payload)` | a `&haskell-exception` condition. Its parent is `&serious` |
| `(haskell-exception? c)` | is `c` one? |
| `(haskell-exception-payload c)` | its payload |
| `(raise-haskell-exception payload message)` | raises a compound condition: `&haskell-exception` with payload, and `&message` with message. Never returns |

In M2 the payload is a placeholder: `NonTermination` for `<<loop>>`,
`divZero`, `overflow`, `underflow` for arithmetic, a string for a
panic. M3 replaces them by `base`'s exception values. The message is
what `display-condition` prints, e.g. `Exception: <<loop>>`.

## (vhc runtime thunk)

`vhc/runtime/thunk.sls` holds the thunk records, `force-thunk` and the
update list (spec §8.2). It uses nothing from prims, so it is the same
in both variants. The checker checks it (`--no-types`).

A thunk is a record with fields `code` and `s1`, and slots for the
other free variables. `code` is the state:

| `code` | State | `s1` |
|---|---|---|
| a procedure | unevaluated | fv1 |
| `the-blackhole` | evaluating | the update-list link |
| `#f` | evaluated | the value |
| anything else | frozen or resumed (M4): an error for now | |

Exports:

| Export | What it does |
|---|---|
| `(thunk? x)` | is `x` a thunk? Inlined (`record?` on the parent) |
| `thunk-code`, `thunk-code-set!`, `thunk-s1`, `thunk-s1-set!` | the parent's fields |
| `(make-thunk1 code fv1)`, `thunk1?` | one free variable (or none: fv1 is `0`) |
| `(make-thunkK code fv1 … fvK)`, `thunkK?`, `thunkK-sJ`, `thunkK-sJ-set!` | K = 2…8 free variables, slot J = 2…K |
| `(make-thunkv code fv1 fvs)`, `thunkv?`, `thunkv-fvs`, `thunkv-fvs-set!` | more than 8: `fvs` is a vector of fv2…fvK |
| `blackhole?`, `the-blackhole` | what `code` holds while the thunk runs. M2 has one thread, so one blackhole (owner `main`) |
| `(force-thunk t)` | the value of thunk `t`. Runs the code once |
| `(whnf v)` | `(if (thunk? v) (force-thunk v) v)`. Not named `force`: that would clash with Chez's `force` in every importer |
| `(thunk-state t)` | `'unevaluated`, `'evaluating` or `'evaluated`. Raises on any other `code` |
| `(update-list-head)`, `(set-update-list-head! t)` | read and write the update-list head |
| `(window-open?)` | is `force-thunk` in a window? For the window test. Always `#f` in production |

The parent `thunk` is not sealed and never built directly. The
children are sealed. All are nongenerative, uid `vhc:thunk`,
`vhc:thunk1`, …, `vhc:thunkv`. Sizes: 32 32 48 48 64 64 80 80 bytes
for 1…8 free variables; a `thunkv` is 32 plus its vector.

### The code procedure

What codegen emits for a thunk site, here with 3 free variables:

```scheme
(define |U:M.f%t3|
  (lambda (t fv1)
    (let ([fv2 (thunk3-s2 t)] [fv3 (thunk3-s3 t)])
      (thunk3-s2-set! t 0)
      (thunk3-s3-set! t 0)
      body)))
```

- Two parameters: the thunk and the value of slot 1.
- Copy slots 2…K into locals, then clear them with the fixnum `0`,
  before any call. A literal immediate skips the write barrier; we
  use `0`.
- Never read or write `s1` (it is the link while the code runs) or
  `code`.
- `thunkv`: read `fvs`, clear it with one write, then read the vector.
  `thunk1`: nothing to clear.
- `body` gives a value in WHNF, never a thunk. `force-thunk` doesn't
  check.

Allocation is `(make-thunk3 code fv1 fv2 fv3)`. `letrec` back-patches
slots with `thunk-s1-set!` and `thunkK-sJ-set!` before the first
force. A CAF is a thunk in a top-level variable:
`(define |U:M.x| (make-thunk1 |U:M.x%t0| 0))`.

### force-thunk and the windows

`force-thunk` on an unevaluated thunk:

1. claim: `code := the-blackhole`;
2. read fv1, link: `s1 := head`, `head := t`;
3. call `(code t fv1)`;
4. update: `head := s1` (the pop is by link), `s1 := v`,
   `code := #f`, then test the old `code` (still the blackhole, else
   an M4 error).

On a blackhole it raises `&haskell-exception` `NonTermination` with
message `<<loop>>`.

Steps 1-2 and the writes of step 4 are the windows: no interrupt (and
so no GC) can fire there. Only the write barrier's slow path may
call a C helper there; that is not an interrupt check. Chez puts the interrupt check of the call at
the start of the arm that claims, before the claim. Keep it so: no
call, no `if` whose arm calls, no loop in a window. The portable prims
record ops are calls, so the windows use the thunk accessors. See
Note [No interrupt check in the windows] in `thunk.sls`.

Two finer points (seen with the tracer and probes):

- a call to a leaf procedure (one with no check of its own) doesn't
  put a check in a window: its request moves up above the claim. What
  polls is the callee's own entry check;
- a conditional after the claim needs its own check only if some path
  through it reaches no later call. M12's CAS claim is such an `if`.

The rule stays "no call in a window": a callee can stop being a leaf.

### The window test (D109)

`thunk.sls` has the constant `window-debug?`, `#f`. When it is `#t`,
bare `set!`s of `in-window?` bracket each window: `#t` before the claim,
`#f` after the link, `#t` right after the call returns, `#f` after the
last write. `(window-open?)` reads it. With `#f`, cp0 folds the
markers away: no cost.

`tests/unit/rt-window.ss` (both variants) reads `thunk.sls`, sets the
flag to `#t`, renames the library and compiles it in memory at level
2, like the build. Nothing goes to disk. Then it forces 10^6 thunks
with `(set-timer 1)`: the handler runs at every check, counts the
fires that see `(window-open?)`, and re-arms. It must count 0. The
timer is reset in a `dynamic-wind`.

To show the test can fail, it builds three broken copies from the
same source: a call to a non-leaf procedure right after the claim, the
same call right after the pop, and the CAS-shaped `if` after the
claim. Each trips on every claim. Some forces go through `whnf`.

The test sees a check only on a path it runs. M12's CAS failure arm
will need the test to drive it, or a trace. It also
checks that the production source has the flag `#f`, that cp0 drops
the markers there, and that production `force-thunk` runs fine under
the timer.

`force-thunk` is never inlined into the caller (D77): the test
`rt-thunk.ss` checks it.

### The update-list head

The head is a top-level variable of the library: one capability (D38).
Chez can't export a variable that is `set!`, so it is read and written
with `update-list-head` and `set-update-list-head!`. `catch#` (M3) and
the tests use them.

A Scheme raise out of a thunk leaves it blackholed, with its link,
and forcing it again says `<<loop>>`. M3 fixes this with the re-raise
update. The pop is by link (`head := t.s1`), so:

- a raise caught inside an enclosing thunk is healed when that thunk
  updates: the head goes back to the right value. The inner thunk stays
  blackholed, with a dangling link;
- a raise caught outside every thunk leaves the head at the thunk
  that raised. Code that catches there must restore the head itself.

## (vhc runtime apply)

`vhc/runtime/apply.sls` applies unknown functions and builds their
PAPs (spec §8.5). It imports prims (for `arity-mask`) and thunk (for
an error message). The source is the same in both variants. The
checker checks it (`--no-types`).

| Export | What it does |
|---|---|
| `(apply1 f a1)` … `(apply4 f a1 … a4)` | apply `f` to 1…4 arguments |
| `(apply-fn f a …)` | the same for any count. Codegen uses it from 5 arguments |

`f` must be a procedure in WHNF. Lowering writes the `eval` out
(D123), so `apply` never forces `f`. Then, with N arguments:

- exact (the mask has bit N): the call, in tail position;
- fewer: a PAP, a procedure whose mask is exactly 2^(arity - N).
  Calling it with the rest calls `f` with all the arguments;
- more: `f` gets its arity's worth, and the result is applied to the
  rest the same way. The result is WHNF (D123): no force.

A dummy argument (D29) counts like any other: `(apply1 io 0)` runs an
`IO` action.

Errors (Chez `error`, not Haskell exceptions: they are compiler bugs):

- `f` not a procedure: "not a function". A thunk gets its own message;
- arity 0 (mask 1, `(lambda () …)`), mask 0, or a rest lambda in the
  slow path: "not a Haskell function value".

The fast path of `applyN` is `procedure?`, `arity-mask`, then
`(fxbit-set? m N)` when the mask is a fixnum. The rest is out of line.

PAPs:

- up to 4 captured arguments and up to 8 parameters in all: a plain
  lambda from a table, `(lambda (b1 … br) (f a1 … an b1 … br))`;
- else an arity wrapper procedure (mask 2^r) around a rest lambda that
  calls `apply` again. Slower, rare. Still a procedure: no record
  wrapper (D182). Called directly with a wrong count, Chez raises;
- a PAP of a PAP is a nested closure. GHC flattens it; we don't. The
  depth is bounded by the arity;
- PAPs of known functions are lambdas that codegen writes itself. The
  runtime builds PAPs only for unknown calls.

A function value has a one-bit mask (Note [One-bit masks] in
`apply.sls`). A mask with several bits (a `case-lambda`) goes through
when it has bit N, else it is treated as its smallest arity. Codegen
never makes one.

`rt-apply.ss` prints whether cp0 inlines `apply1` into the caller. It
doesn't, at levels 2 and 3 (S2 may revisit).

## Variants

One file, two bodies in a `meta-cond` on `rts-variant` from
`(vhc runtime config)`:

- internal (default): Chez internals, written `($primitive 3 $name)`
  so the checker's r6rs reader can read the file. Never `#%$name`, no
  bytevector literals, no datum labels. They inline at the call site.
- portable: documented Chez only (`procedure-arity-mask`,
  `record-accessor`/`record-mutator`, `with-interrupts-disabled`).

Only the chosen arm is expanded, so a portable build never sees a `$`
name.

`(vhc runtime config)` is generated: `make build` runs
`tools/rts-config.sh` to write `build/gen/vhc/runtime/config.sls`. It
rewrites the file only when the variant changes. Then Chez recompiles
`prims` and everything that imports it.

To build and test the portable variant:

    make build test VHC_PORTABLE_RTS=1

`VHC_PORTABLE_RTS` is empty or 0 (internal) or 1 (portable). Anything
else is an error. A plain `make` afterwards goes back to internal.

## Tests: rt-*.ss run twice

`make test` runs `tests/unit/rt-*.ss` twice:

1. with the rest of the tests, against the variant of the build;
2. when that is internal, against portable. This pass has its own
   trees: `build/portable/gen` (the portable config) and
   `build/portable/obj` (objects, via `VHC_OBJ_DIR` in
   `tools/build.ss`). It never writes into `build/obj`. Its library
   path has no `build/gen`, so an rt- test can't use the generated
   libraries (`(ychr ground-types …)`, …). That way the pass can't
   recompile one of them against `build/portable/obj`.

Both passes always run, and `make test` fails if either fails.
`VHC_RTS_VARIANT` tells a test which variant it runs against. With
`TESTS=…`, the second pass runs the `rt-` files among them only. Name a
test `rt-…` only if it should run under both variants.

`tests/unit/rt-names.ss` checks that no `(vhc runtime …)` export has a
`%`, or a `:` followed later by a `.` (Note [Mangled names] in
`(vhc backend names)`).

`make clean` and a toolchain change remove `build/portable`.
