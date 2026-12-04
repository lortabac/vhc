# Run programs (Haskell, NoImplicitPrelude)

Programs for `make run-check` and tests/unit/run-hs.ss (S05.T04,
D220). Each P.hs is one module, NoImplicitPrelude, that imports only
the 11 primitive modules of ghc-internal and GHC.Internal.Prim. Line 1
is `-- vhc-run: NAME...`, the top-level binders to print (default
`result`). No `-- vhc:` line: the tool sets the levels. P.expected is
what vhc-run prints (D219), one `NAME = TEXT` line per NAME, in order.
The status is 1 when a line has `*** exception: ` or `*** panic: `,
else 0; stderr is empty.

`make test` exports each program at -O0 and at -O1
-fno-enable-rewrite-rules, and checks that it needs nothing outside
the 11 and imports nothing else, that its NAMEs are tops, and that
.expected matches the
NAMEs. A bad `-- vhc-run:` line fails that program only.
`make run-check BOOT_DIR=...` compiles and runs them on the
boot store's 11 (docs/backend.md, "run-check"). One .expected serves
both levels.

Expected lines are written by hand from D219, then checked once
against GHC 9.14.1: a scratch Main with Prelude that imports the
programs, derives Show for their types and prints `show` of each
NAME. Two lines differ from GHC on purpose:
- Arith divZero: `quotInt#` by 0 raises "divide by zero" here; GHC
  dies with SIGFPE (spec §11, D225).
- Classy pap: `<function>`; GHC has no Show for functions.

Rules:
- Each raising NAME has its own raising expression. Two NAMEs may
  force one raising CAF: vhc-run gives it the re-raise update, so both
  print the exception. Not after a Chez error or a panic: the second
  prints `<<loop>>`. A raising top needs a concrete type (`forall a.
  a` prints `<?>`).
- Inputs go in NOINLINE tops. The plugin exports desugared Core,
  before the simplifier, so -O0 and -O1 give almost the same Core in
  M2 and nothing folds; the tops keep the primops in if that changes.
  The -O1 leg still checks the desugarer's flags (rules).
- No derived Eq on a sum with fields: it calls patError from
  GHC.Internal.Control.Exception.Base, outside the 11 (§14 item 29).
  Write Eq by hand; a derived Ord is fine.
- List literals need -fno-enable-rewrite-rules at -O1: with rules
  they call GHC.Internal.Base.build (§14 item 30).
- Numbers are `I# 3#`: a literal `3` needs fromInteger from base.
- `dataToTag#` needs the type's cons in scope: not on lists.

| Feature | Program (NAMEs) |
|---|---|
| Int arithmetic via I# | Arith five, sum10 |
| eqInt, neInt, ltInt, compareInt | Arith eq, ne, lt, cmpLT, cmpEQ, cmpGT |
| divInt#, modInt# (negatives) | Arith divNeg, modNeg, divPos, modPos |
| unboxed tuples (quotRemInt#) | Arith qr, qrNeg |
| quotInt# by zero | Arith divZero |
| Bool, Ordering, max, min | Arith notT, andTF, orFT, ordering, maxI, minI |
| local recursion | Arith sum10; Lists total, rev, lenStr |
| deriving (Eq, Ord): enum, product | Derive eqC, neC, ltC, cmpC, maxC, minC, eqP, ltP, cmpP, maxP |
| sum with fields: own Eq, derived Ord | Derive eqS, neS, ltS, cmpS, maxS, minS |
| unpackCString#, cstringLength# | Lists hello, helloLen |
| string literals, escapes, UTF-8 | Lists str2, utf, cmpS, lenStr |
| lazy infinite list + take | Lists firstFive, doubled, pairs |
| xs = 1 : xs | Lists ones3 |
| list literals, list Eq and Ord | Lists lit, eqL, cmpL |
| class with a dictionary, superclass | Classy areas, names, vols |
| unary class | Classy doubled, over |
| dictionary passing | Classy sumAreas |
| constraint tuples | Classy ctup, ctupEq, ctupSyn |
| PAP, over-application | Classy pap, papUse, over |
| seq | Classy seqOk, seqLazy, seqBoom |
| tagToEnum# | Tags toTrue, toFalse, toColor, toColor0 |
| dataToTag# (enum, Bool, Ordering) | Tags tagColor, tagFirst, tagBool, tagOrd |
| dataToTag# on Int, one-con record: 0 | Tags tagInt, tagIntNeg, tagRec |
| isTrue# | Tags gtTrue, ltFalse |
| inline, noinline, lazy, oneShot, runRW# | Magic inl, noinl, lz, one, rw |
| reallyUnsafePtrEquality | Magic ptrEq, ptrNe |
| raiseOverflow, raiseUnderflow, raiseDivZero | Magic overflow, underflow; Classy seqBoom |
