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
| `(arity-mask f)` | the arity mask of procedure `f`: bit n set if `f` takes n arguments. Same as `procedure-arity-mask`. A 64-parameter lambda gives 2^64, a bignum: test bits with `bitwise-bit-set?` |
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
