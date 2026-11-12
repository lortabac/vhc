# Feasibility check (2026-11-12)

Hand-compiled Haskell programs on Chez. Findings, method and
reproduction steps: [`docs/feasibility-check.md`](../../docs/feasibility-check.md).

- `hs/`: the Haskell programs (compile with `ghc -O1 -rtsopts`)
- `ss/`: the runtime (`rt.sls`), `base` stand-ins (`base.ss`), the hand
  translations and their variants; build with `scheme -q --libdirs . build.ss`
