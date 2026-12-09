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

`tools/trunk-build.ss` exports each overlay module on every run and
compiles that `.vcore` instead of the store's. The rest of the package
is unchanged. The export is a hook: `VHC_OVERLAY_EXPORT`, default
`tools/overlay-export.sh`. It is called as

    BOOT_DIR=/abs/boot VHC_PLUGIN=/abs/libvhc-export.so \
      sh HOOK OUTDIR UNIT NAME MODULE SRC DEP-ID...

and must write `OUTDIR/<UNIT>/<MODULE>.vcore` (exit 1 if it can't).
An overlay may also replace a module the store has as `<M>.error` (a
failed export).
UNIT is the store's unit dir name (`ghc-internal`,
`base-4.22.0.0-2cc2`), NAME the package name, DEP-ID the ids of the
package's deps. `VHC_OVERLAY_DIR` picks another overlay dir (`""`: none).

## The default script

`tools/overlay-export.sh` runs `ghc -c` once on a copy of the module,
with the flags of the store's export: `-O2`, Haskell2010 and
NoImplicitPrelude, `-this-unit-id UNIT`, only the boot db, the other
modules' `.hi` from `$(BOOT_DIR)/dist/<package>/build`, the package's
include dirs and cabal macros, and the plugin. GHC writes only to a
temp dir; nothing in the store changes. It needs `GHC` (9.14.1) and
`make plugin`.

On the store, a copy of a module's own source gives its `.vcore` byte
for byte, for 474 of 481 modules. The other 7 modules have the same
Core; only their `extdecl`s are narrower: they reach a type defined
through an hs-boot cycle (`Enum`, `Ratio`, `Handle`), which one-shot
GHC sees as abstract. That is harmless for the compile. Modules made
from `.hsc` were not tried.

The script exits 1 when GHC or the plugin fails, 2 on a usage error
or its own failure, and GHC's status when it is above 128 (a signal,
or one of the GHC RTS's own exits, 251-254).

## ghc-options

`overlay/<package>/ghc-options`: extra GHC flags for that package's
overlays, one per line, added after the others. Use it for a
`LANGUAGE` or `-D` the module needs and the `.cabal` gives.

The test has no GHC. It uses `tests/overlay/`, a fake overlay, and a
stand-in hook (see its README).
