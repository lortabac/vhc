# Overlay

Boot modules we replace with our own version (spec §5.3).

## When to add one

In M3, only when an RTS function written in Scheme (`ccall` or
`foreign import prim`, spec §8.7) can't do the job. Try that first.
Later also hot paths, when profiling shows it pays, and the IO-manager
fallback (spec §5.3, D59). There is no overlay module in M3.

Each overlay costs a check at every GHC upgrade: see if the original
module changed, and port the change. Keep the set small.

## Layout

    overlay/<package>/<Module>.hs

`<package>` is the package name, with no version or hash: `base`,
`ghc-internal`. trunk-build finds the store's unit dir for it through
the package db's `name:` field, so a new hash at a GHC upgrade needs no
rename. `<Module>` is the full module name with dots, e.g.
`GHC.Internal.Foo` (file `GHC.Internal.Foo.hs`).

## Rules

Keep the module's exports and types. The rest of the store was
exported against the original module and may have inlined its code, so
a changed interface breaks it, and inlined copies of the old body stay
in the callers. If that matters, re-export the store.

## How trunk-build uses it

`tools/trunk-build.ss` (M3/S06.T01) exports each overlay module with
the plugin against the boot DB, and compiles that `.vcore` instead of
the store's. The rest of the package is unchanged.

The test has no GHC. It uses `tests/overlay/`, a fake overlay (see its
README).
