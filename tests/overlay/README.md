# Fake overlay

A fake overlay root for the test of `tools/trunk-build.ss`.
Same layout as `overlay/` at the repo root (see its README).

- `fake-b/Fake.B.hs`: a placeholder; nothing compiles it.
- `fake-b/Fake.B.vcore`: hand-written Core for module `Fake.B` of
  package `fake-b`, with `answer = I# 42#`. Source in `fake-b/src/`,
  built by `make gen-vcore-fixtures`.

The test's fake store defines `Fake.B.answer` as 7, so the test can
see which one was compiled. There is no GHC in the test, so
`tests/unit/trunk-build.ss` passes its own hook (`VHC_OVERLAY_EXPORT`):
a sh script that copies `fake-b/<M>.vcore` to `OUTDIR/<UNIT>/<M>.vcore`,
as the plugin would write it. `HOOK_MODE` makes it fail (exit 1),
write nothing, or write another module, for the error cases.
`tools/trunk-build.ss` itself never reads a `.vcore` next to the `.hs`.
