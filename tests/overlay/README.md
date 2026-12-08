# Fake overlay

A fake overlay root for the test of `tools/trunk-build.ss` (M3/S06.T01).
Same layout as `overlay/` at the repo root (see its README).

- `fake-b/Fake.B.hs`: a placeholder; nothing compiles it.
- `fake-b/Fake.B.vcore`: hand-written Core for module `Fake.B` of
  package `fake-b`, with `answer = I# 42#`. Source in `fake-b/src/`,
  built by `make gen-vcore-fixtures`.

The test's fake store must define `Fake.B.answer` with another value,
so the test can see which one was compiled. S06.T01 picks how the test
stands in for the plugin's export, since there is no GHC in the test.
