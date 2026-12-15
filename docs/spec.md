# VHC — Vesontio Haskell Compiler: Specification (DRAFT)

> **DRAFT — not yet approved.** First draft 2026-11-07, revised
> 2026-11-08 (runtime, targets, hypotheses, roadmap, YCHR scope, name),
> 2026-11-09 (GHC pin, platforms, zero-width arguments, `Integer`;
> roadmap: trunk + Chez path, GHC path parked; state tokens in the IR;
> YCHR for the typechecker only; Scheme-checker; M0 and the YCHR
> milestone; parallel builds in worker processes; optimization facts in
> Core, simplifier phases), 2026-11-10 (`-O2`, whole-program compilation, benchmark
> suite, C sources, no Scheme interop, package management, Template
> Haskell, REPL and live reloading; consistency pass; review decisions
> D51–D74), 2026-11-11 (review corrections, D75; linker requirement
> and link cache, D76; `-threaded` as a link-time choice and moved
> after live reloading, milestones renumbered, D77; modules linked
> through top-level variables, D78; `-whole-program` separated from
> `-O2`, D79; ground terms at the typechecker boundary, D80; ground mode of
> YCHR's generator, D81; recompilation avoidance split by interface
> half, D82; preparation step P, trunk tooling, group B in M5, D83; RTS options
> classified, D84; specialization required at `-O1`, H9, S12, D85; single-file
> development executables, D86; per-thread `errno`, C-hosted programs
> a non-goal, D87; contents of a Core module, Lint levels, D88; strict fields,
> unarisation, join points, blackhole waiters, Scheme-checker
> extensions, D89; consistency pass, D90; second review: join points
> demoted by the plugin, D91; `ghc-prim` is a shell, D92;
> timer interrupts instead of engines, D93; `-eventlog` and `-g`
> accepted, D94; specialization scope, D95;
> individual optimization flags, D96;
> thunk entry without a window, D97;
> rule fingerprints per head function, D98;
> fixed costs: H10, reachable modules, two-level `vhc`, D99;
> start-up budget in R, D100; zero-width parameters dropped by codegen,
> D101; `:reload` and nongenerative record types, D102;
> unreachable blocked threads and finalizers, D103;
> stream fusion: H11, S13, D104;
> boot-package export, D105; wording, D106), 2026-11-12 (third
> review: deadlock waits for signals, D107; finalizers before threads,
> D108; atomicity in the runtime, D109;
> generated files of the boot packages, D110;
> `:reload` kills threads, D111;
> `deepseq` in the global database, D112;
> per-module optimization flags, D113;
> imported `SPECIALISE` as a request, D114;
> `errno` virtualized, Chez 10.4.0 or later, D115;
> M2 and M3 contents, D116;
> measurement protocol, D117; modules consulted for rules, D118;
> Chez's collector is parallel, D119;
> typed splices at quiescence, D120;
> RTS option assignments, D121;
> smaller points, D122; results in WHNF, D123;
> static pointers, D124; stack limit, D125; consistency pass, D126;
> Scheme-checker gaps, open question 2), 2026-11-12 (Scheme-checker
> gaps settled: pairs, building `opt`, `void`, refinement, `guard`,
> `match`, D127), 2026-11-13 (Scheme-checker review: no graduality,
> generalization, deferred constraints, typed quotes, schema types,
> YCHR requirement 10, D128), 2026-11-13 (`(vhc std)` for M0, D129;
> YCHR requirement 4 (occurs check) and 10 implemented; YCHR modules
> of the project, D130), 2026-11-14 (generated libraries imported
> with `prefix` only, D131; `(vhc std)` gains `lexical-error-position`
> and `path->sfd`, D129 amended; libraries in the checked subset,
> D132; the closed subset in detail, D133; top-level groups and library order, D134;
> the driver, D135; type representation of the checker, D136;
signature tables, D137; Chez primitive table, D138; typing in the
driver, `--no-types`, D139; conditionals and parameters in the
checker, D140; generalization and interfaces, `--dump-interface`,
D141; private records in the checker, D142; multiple values in the
checker, D143, D137 amended; argument counts in the checker, D144;
errors, `format` and `guard` in the checker, D145), 2026-11-15
> (deferred constraints, `test`, the `opt` side condition, defaulting
> and `not` in the checker, D146; refinement in the checker, D147;
> `or-arg` and the results of `and` and `or` in the checker, D148;
> typed quotes and `unquote` in the checker, D149; `value-of` in the
> checker, D150), 2026-11-16 (`match` typing, D151; `match`
> exhaustiveness in Scheme, D152; its wiring and messages, D152
> amended; `--max-type-errors`, typed `make check` as the required
> check, the CI workflow, D153, D139 amended; `--stats`, D154, D135
> amended), 2026-11-17 (H5 on the Scheme-checker: method and result,
> D155; M0 done, §4; open questions 3 to 8), 2026-11-17 (M1 starts
> without P, D156; M1's dependencies, D157, D153 amended; coercions as
> a summary, D158; Lint 1 made precise, D159; the Core format, §6.1,
> D160 to D162; open questions 9 to 14; YCHR requirement 11),
> 2026-11-17 (the Core reader reads canonical text only, D163; foreign
> entry order and local serials in §6.1, D161 amended), 2026-11-18
> (field selector names, D164; unboxed tuple and sum declarations,
> D165; the `REPARG` strictness mark, D166; INFO and `rule` entries in
> §6.1, D40; foreign declarations, D169; §14 item 12 closed, item 19;
> the externals section, D167, §14 item 20), 2026-11-18 (the
> `abstract` DECL form, D170, D167 amended, §14 item 20 closed),
> 2026-11-18 (Lint 1 made precise, D171, D159 amended; vhc-core lint;
> Lint 1's scope, arity and case rules; case and `let` binders, D171),
> 2026-11-19 (Lint 1's rep rules; an `acon`'s existential binders of
> the same sort; each mistake reported once; Lint's columns with
> `lint`), 2026-11-19 (a `coarg` as a tail expression, D172, §14 item
> 17 closed; the plugin's `keep-going` option, D174, D162 amended),
> 2026-11-19 (the boot-export recipe, D173: unit ids,
> `GHC.Internal.Prim`, generated files, bignum, `-fplugin-trustworthy`,
> store, platforms, boot-check; §4, M1's criterion, D105, D110 and D162
> amended), 2026-11-19 (D173: how a boot package is registered, no
> backslash in `BOOT_DIR`), 2026-11-19 (D173: boot-check's `problem`
> status and verify step; the boot store's path in §6), 2026-11-19
> (the unfolding of a `RepPolyId`, `unsafeCoerce#`, D175; §6.1's
> exceptions; §14 item 21), 2026-11-19 (M1's
> measurements, D176; §14 item 10 rewritten, item 22, repeated type
> arguments, M2), 2026-11-19
> (M1 done, §4; §6's deviations, externals and Lint 1 bullets; §7.3's
> join fixture; §13; every §14 item closed or carried, items 23 to
> 27), 2026-11-19 (D173: `boot-source` refuses a sha stamp with no
> tarball, no download), 2026-11-19 (D176: the human's reference run),
> 2026-11-19 (P's plan: Chez 10.4.1 chosen, the suite's candidates and
> dependencies, D177; the benchmark protocol's details, §1.1, §2.4, D178),
> 2026-11-20 (the pinned Chez 10.4.1 in place, §8.8, §8.6, §4 P,
> §14 item 6 closed, D179; D64, D115 and D153 amended), 2026-11-20
> (nofib imported, not copied, D180; D177, D178 amended), 2026-11-20
> (group A selected, §2.4, D181; D44, D178 detailed), 2026-11-22
> (Chez numbers measured again on 10.4.1, §10.7 and §11 with the
> profile's cause, D182; D39, D64, D99, D119, D155 amended), 2026-11-22
> (group B imported from pinned tarballs and the YCHR commit, not
> copied, D183; D177 detailed), 2026-11-22
> (group B selected, §2.4, D184; D44, D177 detailed; H9, H11, S7, S13 data),
> 2026-11-23 (H11's cause corrected, D185), 2026-11-23
> (group C selected, §2.4, D186; D44, D177, D178 detailed), 2026-11-24
> (step 0 method, D187; D178 (2)'s table in tools/, not bench/), 2026-11-24
> (phase budgets, §2.2 "Phase budgets", D188; D178 (1) detailed),
> 2026-11-24 (cabal's own cost out of S, D190; §1.1 and D178 (4)
> amended), 2026-11-26 (step 0 reference run, §2.2 rewritten, D189;
> H1, D188's values, D190 (6); §4 P done; M2 plan, D191; §13 S2
> split; the Lower IR schema, §7.3 "Schema" and `joinrec`, D192; the
> primop table, §7.3 "Primop table", D193; the backend interface
> schema, §9.2 "backend half", D194; mangled names and the object
> layout, §9.1 "Names" and "Layout", D195; the `vhc-backend` CLI and
> the provisional `.vbi`, D195), 2026-11-28 (M2's S02 and S03 text:
> class-op marks and Core format 2, §6.1, D196; the runtime: prims
> variants, thunks, apply, records and tags, primop procedures,
> foreign calls, §8.1–§8.3, §8.5, §8.7, §8.8, D197 to D202, standalone
> embeds `scheme.boot`, D64 amended; lowering, join points, the IR
> lint and compile errors, §7.1, §7.3, §9.1 `--dump-ir`, D203 to D210;
> the trusted runtime libraries in §2.3, §14 item 5 closed; D89, D91,
> D101, D109, D123, D128, D133, D137, D160, D171, D191, D192, D194 and
> D195 amended; §11 rows; §14 item 28), 2026-11-28 (M2/S04.T01:
> the codegen contract, §9.1 "The module's code", the umbrella `(vhc
> runtime)`, D211; D132, D137, D138, D149, D195 and D210 amended),
> 2026-11-28 (M2/S04.T02: thunks, CAFs and forces in generated code,
> §9.1, the write-back site in §8.2, D212; D211 amended), 2026-11-28
> (M2/S04.T03a: data in generated code, quoted rtds, case dispatch,
> write-back, tag tables, §8.1, §9.1, D213; D200, D211 and D212
> amended), 2026-11-28 (M2/S04.T03b: static con tops, §7.3 static
> cycles and paps, §9.1, D213 (8) and (9); D194 (6) and D208
> amended), 2026-11-28 (M2/S04.T04a: a pointer sum dummy is a cast of
> void, §7.3, D214 (1); D206 amended), 2026-11-28 (M2/S04.T04b:
> joins and multiple values in generated code, §7.3, §8.5, §9.1,
> D214 (2) to (5); D211 and D213 amended), 2026-11-29 (M2/S04.T05:
> prims in generated code: foreign-call defines, stubs, primcalls,
> the tagToEnum# lint rule, §7.3, §8.3, §9.1, D215; D202 and D211
> amended), 2026-11-29 (M2/S04.T06a: the `.vbi` from the IR,
> version 2 with a runtime hash, refs, §9.2, D216; D194, D195 and
> D208 amended), 2026-11-29 (M2/S04.T06b: reading the imports'
> `.vbi`, the built-in `GHC.Internal.Prim` iface, the cross-check,
> §9.2, §14 item 25 updated, D216 (5) to (8); D191 amended),
> 2026-11-30 (M2/S04.T06c: imported calls by atoms in lowering, the
> IR lint and codegen, `nospec` as the identity, §7.3, §14 item 25,
> D216 (9)), 2026-11-30 (M2/S04.T07: the driver's compile order,
> Core-only interfaces for given modules not compiled yet, skipped
> files, two files of one module, §2.2, §9.1, §9.2, D217; D195, D210
> and D216 amended), 2026-11-30 (M2/S05.T01b: the loader and
> `vhc-run`, a signature table for the umbrella `(vhc runtime)`, the
> M2 note on static cycles, §2.3, §9.1, D218; D78, D137, D191 and
> D211 amended), 2026-11-30 (M2/S05.T02: `vhc-run`'s printer, §2.3,
> D219; D191 and D218 amended), 2026-11-30 (M2/S05.T04: the run
> programs of `tests/run/hs` and `make run-check`, §14 items 29 to 31,
> D220), 2026-12-01 (M2/S06.T01a, T01b: spike S2's M2 part, dispatch,
> forcing, calls, linkage, paps of imported funs, alias CAFs; §8.1,
> §8.5, §9.1, §13 S2, §14 items 32 to 35, D221), 2026-12-01
> (M2/S06.T01d: paps of imported funs as values in lowering, §7.3,
> D221 (6)), 2026-12-01 (M2/S06.T01e: calls of own alias tops go to
> the target in lowering, §7.3, §14 item 34, D221 (7)), 2026-12-01
> (M2/S06.T02: spike S3, exact 64-bit `Int#`/`Word#` and `Float#`'s
> `flsingle` measured and kept, the human's call on `flsingle`; §8.3,
> §13 S3, §14 items 36 and 37, D222), 2026-12-01 (M2/S06.T03:
> spike S6, Chez compile time on generated code; `cp0` and
> `collect-trip-bytes` stay at Chez's defaults; §1.2, §2.1 H3, §9.1,
> §13 S6, §14 items 38 and 39, D39 amended, D223), 2026-12-01
> (M2/S06.T04: the M2 numbers, §4, §14 items 10 and 22, D224),
> 2026-12-02 (M2/S07.T01: M2 done, §4; the M2 numbers folded in;
> §14 items 10, 22, 25, 28, 31 and 34 to 39 closed or carried, item 19
> reworded, new items 40 and 41; §11 `quotInt#` by zero, D225),
> 2026-12-02 (M3 plan, the human's decisions on the M3 breakdown:
> trunk tooling CLI and file kinds, `.vbi` version 3, item 28's rule,
> `errno` in M3, one thread in M3, items 10 and 22 and S2's `lambda`;
> D226 to D232), 2026-12-02 (M3/S01.T04: the plugin strips imported
> unfoldings, §4, §6, §6.1, §10.6, §14 item 25 fixed, new item 42,
> D233; D220 amended), 2026-12-07 (M3/S05.T01a: the spec text of
> M3's S02, S03 and S04: §5.5, §7.3, §8.2, §8.3, §8.6, §8.7, §8.8,
> §9.1, §9.2, §11 (three new lines; the unsupported-primops and
> safe-call rows changed), §14 items 19 and 28, new item 43; D234 to
> D239; D109, D191, D194, D201, D202, D220, D226 to D229 and D231
> amended), 2026-12-07 (M3/S05.T01b1: the `rts:` dispatch of
> `foreign-call`, `(vhc runtime rts)`, `data->tag` gives 0 on any
> other box, the portable CAS window: §7.3, §8.1, §8.7, §8.8, §11
> (one new line); D240; D229 and D236 amended), 2026-12-07
> (M3/S05.T01b2: argv, the stderr messages and the exit entries of
> `(vhc runtime rts)`, `flushStdHandles` in `runtime-roots`: §9.1;
> D241; D234 (7) and D240 amended), 2026-12-07 (M3/S05.T01c: label
> literals, `foreign-label`, the `RtsFlags` and `enabled_capabilities`
> data entries: §7.3, §8.7, §9.1, §11 (one clause, one new line); D242; D240 and
> D241 amended), 2026-12-07 (M3/S05.T02a: `stg_sig_install`, the
> SIGPIPE handler, file locks, arenas, `freeHaskellFunctionPtr`, the
> `(vhc runtime platform)` table: §8.7, §14 item 26; D243; D236 and
> D241 amended), 2026-12-07 (M3/S05.T02b: the static pointer table,
> `(vhc runtime spt)`, and the `tests/run/core/static` program: §7.3;
> D244; D236 and D238 amended), 2026-12-07 (M3/S05.T03: `errno`
> through Chez's `__errno` convention, the `__hscore_*_errno` entries,
> the cost spike: §8.7, §13 (S11 row); D245; D115, D230, D236 and
> D240 amended), 2026-12-07 (M3/S05.T04: the C seed `libvhcrts`
> (`vhc/runtime/c/vhcrts.c`), `tools/native-lib.sh`, the prog name
> push: §5.5, §9.1; D246; D226 and D227 amended), 2026-12-07
> (M3/S05.T05: program entry, `vhc-run --main`, `(vhc runtime entry)`
> and the exit sequence, `setlocale` at start: §9.1, §11 (one new
> line), §14 item 40; D247; D218, D227, D234, D241, D243 and D246
> amended), 2026-12-08 (M3/S05.T06: `bin/vhc-link`, the development
> executable; static-entry modules as roots of both tools: §9.1, §14
> item 40; D248; D86, D99, D124, D138, D227 and D247 amended),
> 2026-12-08 (M3/S05.T07: the overlay layout, §5.3), 2026-12-09
> (M3/S06.T01a: `tools/trunk-build.ss` and `make trunk-build`: §4,
> §14 item 41; D249), 2026-12-09 (M3/S06.T01b: trunk-build's overlays
> and C libraries, `tools/overlay-export.sh`: §5.3; D249 amended),
> 2026-12-09 (M3/S06.T04b: `tools/trunk-check.ss` and `make
> trunk-check`, the programs of `tests/run/main`: §4, §11 (one new
> line), §14 items 29 and 30; D250), 2026-12-09 (M3/S06.T05: the
> first `make trunk-check`, §14 items 29 and 30 closed), 2026-12-09
> (M3/S06.T07a and its review: `tools/trunk-hc.sh`, a `ghc` for the
> trunk and a `BENCH_HC` for `bench-build`: §4; D251), 2026-12-09
> (M3/S06.T06: the Core read cost, §14 items 10 and 22 decided for
> M3; D252), 2026-12-09 (M3/S06.T07b: `:Main.main` in unit `main`
> whatever the module's unit, `tools/trunk-cabal.sh`: §4; D195, D248
> and D251 amended), 2026-12-09 (M3/S06.T07c: what the tooling reads
> in the boot store, `tools/boot-prune.sh`: §4, §14 item 27; D253),
> 2026-12-10 (M3/S07.T01: `+RTS … -RTS`, `-s[<file>]` and `--info`
> in the runtime: §8.9, §11 (two new lines, one changed), §14 item
> 44; D241, D247 and D251 amended; D254), 2026-12-10 (M3/S07.T02:
> §7.3; D255), 2026-12-10 (M3/S07.T04a and T04b: the S2 numbers on
> the trunk, §13 S2 row and trailer; D256), 2026-12-10 (M3/S07.T05:
> H10 measured, start-up and the compiler criterion: §13 H10, §14
> item 1; D257), 2026-12-10 (M3/S07.T05b: vfasl module objects, §9.1,
> §9.2; D257 amended), 2026-12-10 (M3/S07.T06: runtime variants on group
> A, §14 items 33 and 36; D222 amended; D258), 2026-12-10 (M3/S07.T07:
> items 35 and 38 carried with numbers; D259), 2026-12-10 (M3/S07.T08:
> item 32 carried with dynamic counts, §8.1; D260), 2026-12-12 (M3/S07.T09: the human's reference runs
> added to D256, D257, D258, §13 S2 and H10, §14 items 1 and 33;
> D261), 2026-12-12 (M3/S08: M3 done, §4; the §11 rows owed by
> D231, D234, D236 to D240 and D243 (thirteen new lines, two widened);
> §13 H10; four wording fixes (one in §7, two in §8, one in §9);
> §14 items 1, 25 to 28 and 40 to 44 closed or carried, new items 45
> to 47; D231 corrected, D233 and
> D253 amended; D194, D216 and D236 get their missing notes for D228
> and D240), 2026-12-12 (M4 plan and the human's answers: §4 (M4 row),
> §8.6, §8.7, §8.9, §11 (one new row, one changed), §13 S4, §14 item
> 44; D84, D93, D126, D234, D236, D240 and D254 amended; D262 to D269),
> 2026-12-15 (M4/S01.T01b: S4 done, §8.5, §8.6, §13 S4; D125 amended to
> the link walk; D93, D126 and D267 get notes; D270. M4/S01.T02: the
> scheduler kernel and program exit through the base handler, §8.6;
> D234 amended; D93 and D247 get notes; D271), 2026-12-15
> (M4/S01.T04: blocking `MVar#`, §8.3, §8.6, §11; D231, D234 and
> D271 amended; D272), 2026-12-15 (M4/S01.T05: blackholes per thread,
> waiters, the wake at update, §8.2, §8.6; D272 amended; D273).
> Decisions, open questions and spikes are subject to change.

This document records the design decisions taken so far, the open
questions, and the spikes that must run before some decisions can be
confirmed. It is the reference for the implementation; when the
implementation and this document disagree, one of them must be fixed.

Name: **VHC**, the Vesontio Haskell Compiler (Vesontio is the Latin
name of Besançon).

## 1. Goals

1. **Compilation much faster than GHC, relative to the runtime cost.**
   The target is a trade-off, not two absolute numbers (§1.1).
2. **Bounded runtime slowdown:** at most **5× slower than `ghc -O1`**.
3. **Compatibility with GHC.** The language as accepted by GHC and
   GHC's own `ghc-prim` / `ghc-internal` / `base`, so that Hackage
   packages compile from source, Template Haskell included (M9).
4. **The VHC installation is the only user requirement**, from the
   first product (M8, §4). It ships its own Chez Scheme, of an exactly
   pinned version (§8.8, D64), to run the compiler and development
   executables. **Standalone executables** (§9.1) need nothing but
   system libraries. Two exceptions. Building an executable needs a
   **system linker** (D76): the boot packages have native code, so
   every executable links a shared library (§5.5). Building a package
   with C or C++ sources or `capi` imports needs a C (or C++) compiler
   (D45, D61), and in practice most projects depend on one
   (`bytestring`, `text`, `unix`). The shipped `base` needs no C
   compiler. GHC remains a *developer* dependency (YCHR is written
   in Haskell; the Core exporter plugin uses GHC; the shipped
   `cabal-install` is built with GHC until M12, D77). It stops being
   one when YCHR is compiled by VHC, a trivial step once M9 and M10
   are done (D73), and `cabal-install` is too (M12); the exporter
   plugin then remains only as a testing tool.
5. **Modularity.** The frontend (source → Core) and the backend
   (Core → Scheme) are usable independently. Core and the lower IR are
   documented, serializable contracts.
6. **Incremental compilation** at module granularity.
7. **Interactivity**, one of Chez's strengths: a REPL that runs the same
   native code as compiled programs, and live reloading of a running
   program in a development mode (M9 and M11, D49).

### 1.1 Performance target

Measured on a benchmark suite, our default mode (`-O1`) against
`ghc -O1`:

- **S** = GHC's compile time / our compile time (compile speedup);
- **R** = our run time / GHC's run time (runtime slowdown; R < 1 means
  we are faster). Both run times exclude start-up, up to a fixed budget
  (protocol below, D100, D117).

**Target: S ≥ 2 · max(R, 1), and R ≤ 5.** Compile-time improvement
must be at least twice the runtime degradation; if our runtime is
faster than GHC's, compilation must still be at least 2× faster.
Examples: R = 0.8 → S ≥ 2; R = 1.5 → S ≥ 3; R = 3 → S ≥ 6; R = 5 →
S ≥ 10.

**S\*** = 2 · max(R, 1), the S the target asks for at a given R. It goes
from S* = 2 (R ≤ 1) to S* = 10 (R = 5). The phase budgets (§2.2) use
both ends.

If the feasibility checkpoint (§4, F) shows the target is unreachable,
the target is relaxed rather than the approach changed (D32).

For R ≥ 1 the target is equivalent to a figure of merit **M = S / R ≥
2**, used as the design rule for optimizations: an optimization is
worth adding only if it improves M, i.e. if it gains more at runtime
than it costs at compile time.

**Measurement protocol** (proposal, to be refined with the benchmark
suite):

| Item | Rule |
|---|---|
| Our mode | `-O1` (default; per-module, incremental) against `ghc -O1` |
| Compile time | Wall-clock time of a full build from clean **to a runnable executable**: GHC's link step included; for us, executable assembly (§9.1) included: concatenation and the link of the executable's shared library, **with VHC's link cache cold** (D117). `base` and the project's Hackage dependencies are prebuilt for both compilers and not counted, as in step 0 (§2.2). For a group B project it is the `cabal build` of its workload executable after its build dir is removed, with the dependencies in the store and one way only (`shared: False`). S counts only the time cabal waits on the compiler's processes in the `-j1` build: every call of the compiler and of its package tool, children included, cabal's probes too (`hc_s`). The rest of the build's wall time is cabal's own cost (`cabal_s`): it is taken out of both sides and reported, with S before D190 next to it (D190). The upstream packages imported into a group B project (D183) are its own code and counted (§2.4); only the store dependencies are prebuilt. Group C: compile only, `-no-link`, no executable (D186) |
| Parallelism | `-j1` for both, for the target (with cabal: `-j1` and `--ghc-options=-j1`; the cabal split needs `-j1`); `-jN` times reported too |
| Run time | For both compilers, whole-process wall-clock time **minus start-up, up to a budget of 0.5 s** (D100, D117): whatever exceeds 0.5 s counts. Start-up is the runtime's initialization time as the runtime itself reports it with `+RTS -s` (the `INIT` line; `init_elapsed_ns` in `GHC.Stats`), so both sides are read through the same interface and the benchmark executables are linked with `-rtsopts`. GHC's figure covers `hs_init` (about a millisecond). Ours is counted from process start to the entry of Haskell `main` and so includes loading the code. R thus measures the generated code and the runtime, and start-up cannot grow freely. Start-up is reported per program |
| Start-up of the compiler | Not excluded: it is inside the compile time above, as GHC's own start-up and link step are |
| Runtime system | Both compilers' non-threaded runtime, unless a benchmark needs `-threaded`; then both use it (from M12) |
| Incremental rebuilds | Tracked separately (rebuild after editing one module), no target |
| Repetitions | Each build 3 times, each run 5 times after one warm-up run that is not counted; the median counts (D178) |
| Aggregation | **S: geometric mean over group B only** (D117). A one-module program's build is mostly fixed cost for both compilers, and group A has many more programs than group B has projects, so it would decide S; group A's S is reported, per program and as a geometric mean, as the measure of fixed costs (H10), never in the target. **R: geometric mean of the two groups' geometric means**, so that neither outweighs the other by its size. R ≤ 5 also holds per program; per-program numbers tracked individually; group C never counts |
| Suite | §2.4 |

### 1.2 Optimization modes

| Mode | Content | Target |
|---|---|---|
| `-O0` | No optimizations: no simplifier-lite, demand analysis, worker/wrapper, cheap eagerness, or interface unfoldings. Chez's `cp0` still runs: skipping it saves no compile time on the 11 primitive modules (Classes takes 48% more, the other 10 the same) and makes code 1.8–3.1× slower (S6, D223). Only mandatory lowering, the data representation and the thunk protocol remain | None |
| `-O1` (**default**) | Simplifier-lite, demand analysis, worker/wrapper, cheap eagerness, unfoldings in interfaces (§7) | §1.1 |
| `-O0 -flive` | `-O0` plus live reloading (M11): calls between top-level bindings are unknown calls (`apply`), so a reload may replace any of them | None |
| `-O2` | "I accept slow compilation": `-O1` with more simplifier iterations per phase (§7.2). Per module, nothing else (D79) | **None**: the targets do not apply |
| `-whole-program` (with `-O1` or `-O2`) | A VHC-specific flag (§9.3; M14): modules also emit their IR and Core, and an executable's modules that have them are optimized and compiled as one unit | **None** |

`-O0` serves fast edit-compile loops and is the reference for
measuring what each optimization contributes to M.

**Individual optimization flags** (D96). GHC's `-f` optimization flags
appear in `ghc-options` and `OPTIONS_GHC` pragmas all over Hackage, so
**none of them is ever an error**. They are classified by the rule of
§8.9:

| Class | Examples | Behaviour |
|---|---|---|
| Changes semantics or data representation | `-funbox-strict-fields`, `-funbox-small-strict-fields`, `-fignore-asserts`, `-fenable-rewrite-rules`, `-fomit-interface-pragmas`, `-fignore-interface-pragmas`, `-fexpose-all-unfoldings`, `-fpedantic-bottoms` | Honoured, with GHC's meaning and default (§6, §8.1) |
| Switches a pass we have | `-f[no-]specialise`, `-fspecialise-aggressively`, `-f[no-]cross-module-specialise`, `-f[no-]strictness`, `-f[no-]worker-wrapper` | Honoured. `-fspecialise-aggressively` enables the wider specialization scope (§7.2, D95) |
| Only tunes GHC's optimizer | `-fspec-constr`, `-fliberate-case`, `-ffull-laziness`, `-fcse`, `-fstatic-argument-transformation`, `-flate-dmd-anal`, numeric thresholds (`-funfolding-use-threshold=…`, `-fmax-simplifier-iterations=…`, `-fsimpl-tick-factor=…`), `-fllvm`, `-fasm` | Accepted and ignored, silently |

`-fno-cse`, `-fno-full-laziness` and `-fno-state-hack` are in the third
class and are **satisfied trivially**: we have none of these passes.
Programs depend on the first two (the `NOINLINE` + `unsafePerformIO`
global-variable idiom), so this is a constraint on any pass added
later: it must obey the corresponding flag. The assignment of each
flag is checked against the pinned user's guide in M8; the rule decides
new cases. Every flag of this table, and the `-O` level itself, can be
set **per module** by an `OPTIONS_GHC` pragma, as in GHC (D113).
The Core header (§6.1, Header) records exactly the flags named in the
first two rows, on or off.

### Non-goals (for now)

- Bootstrapping (the compiler is not written in Haskell). Compiling
  YCHR, which is written in Haskell, with VHC is trivial once M9 and
  M10 are done, and needs no milestone (D73).
- Byte-for-byte compatible GHC error messages (error *codes* are
  compatible; see §10.8).
- SIMD primops, compact regions, heap-inspection primops (`unpackClosure#`
  etc.), stack cloning (`cloneMyStack#` etc.): they raise a runtime error.
- Per-declaration (query-based) recompilation. Per-declaration
  fingerprints are used to decide *whether* a module is recompiled
  (§9.2), but the unit of recompilation stays the module.
- The `ghc` package (the GHC API, D63): packages that depend on it
  (GHC plugins, tools built on the real `ghc` package) do not build.
- Profiling (`-prof`, cost centres, `+RTS -p`/`-h`), HPC (`-fhpc`), the
  eventlog (`traceEvent`/`traceMarker` are no-ops), `-debug`, `-ticky`,
  DWARF (D65). The flags `-eventlog` and `-g` are still accepted, with
  no effect (M8, D94). HPC is feasible later (our
  desugarer can insert ticks); Chez's profiler (`compile-profile`) over
  the generated code may become a developer tool.
- Haddock and HLS, both built on the GHC API (D65): `cabal haddock -w
  ghc` works for those who have GHC, since documentation does not depend
  on the compiler's output. The IDE path is HIE files (M13).
- Programs whose `main` is not Haskell (D87): Cabal `foreign-library`
  stanzas and `-no-hs-main` are rejected with a clear message, since
  nothing would start Chez and load the Haskell code. `foreign export`
  in a program whose `main` is Haskell is supported (§8.7). Feasible
  later as a shared-library variant of the standalone packaging (§9.1),
  with `hs_init` starting Chez.
- Interoperability with Scheme code (no `foreign import scheme`, D46):
  the Scheme ecosystem is small, so little would be gained. The only
  foreign interface is GHC's (`ccall`, `capi`, and `prim` for RTS
  functions, §8.7).


## 2. Principles

- **Pay as you go.** A language feature costs compile time only in the
  programs that use it. A feature is dropped only if it cannot be made
  pay-as-you-go, and every drop is recorded in the decision log (§15).
- **Trade-off rule.** Every optimization is judged by its effect on the
  figure of merit M = S / R (§1.1): it is worth adding only if it gains
  more at runtime than it costs at compile time.
- **Delegate to Chez.** Low-level optimization (register allocation,
  local inlining, constant folding, known calls) is Chez's job. We only
  do what Chez cannot do: optimizations that need Haskell types or
  Haskell semantics (dictionaries, laziness, strictness, `RULES`).
- **Measure before deciding.** Every performance-sensitive decision
  marked *provisional* is validated by a spike (§13). Every phase has a
  time budget derived from step 0 (§2.2).
- **Learn from prior art.** For each phase, study what GHC (and other
  Haskell compilers) do and their known problems before designing ours.
- **Compile-time regression tests from the start**, including GHC's
  known pathological cases (large records, `deriving`, large modules,
  deep type-level computation): a clean sheet will meet them again.
- **YCHR for the typechecker only** (D35). YCHR is used for the Haskell **typechecker**, where constraint solving is the natural model (wanted/given constraints, instance resolution, type families, evidence), and for the developer tool Scheme-checker (§2.3); checkpoint F (§4) may still move the typechecker to plain Scheme if H5 fails. **Everything else in the compiler is plain Scheme**, for performance: driver, parser, renamer, desugarer, Core passes, the whole backend, the runtime. Scheme and YCHR share one data representation (§3), so the typechecker's boundary needs no change of representation; what crosses it is ground (§10.3, D80).
- **Every compiler library passes the Scheme-checker** (§2.3), a static type checker for the subset of Scheme the project is written in. The runtime is the exception: it is excluded or opt-in (§2.3).
- **Interfaces are the only channel between modules** in per-module compilation (every mode without `-whole-program`). Compiling a module never loads another module's compiled code: modules are linked through top-level variables (§9.1, D78). The exceptions are explicit: `-whole-program` builds of an executable (§9.3), and Template Haskell and the REPL, which load dependencies' compiled objects to run them (M9).

### 2.1 Hypotheses: why we expect to be faster

The performance target (§1.1) rests on explicit hypotheses. Each one
has a way to be measured and a fallback if it turns out false.

| Id | Hypothesis | Measured by | Fallback |
|---|---|---|---|
| H1 | At `-O1`, GHC spends most of its time in the Core passes and code generation, not in the frontend (step 0, D189, from the seconds: 67.5–98.7% of the labels on the three 2026 code bases, `.dyn` files out; 85.5% of group B's build CPU) | Step 0 on the benchmark suite | — (defines the phase budgets) |
| H2 | A simplifier-lite with a fixed number of passes does far less work than GHC's simplifier | Our optimizer's time vs GHC's simplifier time on the suite | Lower the per-pass budget |
| H3 | Chez compiles our generated Scheme much faster than GHC goes from Core to assembly | Spike S6 (M2: orientation only, D223); gated at M5 (D188 (7)) | Skip `cp0`; reduce generated code size. S6 (M2, D223): on the 11 primitive modules skipping `cp0` gives no gain (Classes +47% compile CPU, the other 10 neutral); on one big library form (gen-30000) it saves 25% (sandbox 18–23%) |
| H4 | Our frontend runs at GHC's speed on application code, and faster on type-level code | Spike S1; servant-server as a frontend benchmark | A typechecker in plain Scheme (decided at F); otherwise the target is relaxed (D32) |
| H5 | YCHR's runtime overhead (functions and constraint store) is small enough for the typechecker, the main phase written in YCHR. Not true today for functions (`sum` ≈ 25–30 ns per call level vs a few ns in Scheme) | The same functions in YCHR and in Scheme, with a target ratio; the Scheme-checker on the compiler's own code (§2.3), an early real HM workload; S1. P (D182, reference machine, Chez 10.4.1, 2026-11-21): the Scheme-checker types its own code (13.6k lines) in 0.66× the time Chez takes to compile the same files, 0.038 s per 1000 lines, under the threshold (M0, D155, Chez 10.3.0, 7.8k lines: 0.89×, 0.053 s); M0 found its typing time linear up to 20k lines per library (except one group of 2500 defines sharing one type variable, a worst case: observer fan-out), after YCHR's store fix (`docs/ychr-store-index.md`, YCHR pinned at `1486ac9b`) | Optimize YCHR, or Scheme for the typechecker's hot parts |
| H6 | **Coupling:** we keep R ≤ 5 on `Generic`/aeson code without paying GHC's simplifier cost | Spike S7 | A targeted `Generic` optimization (eliminating `from`/`to` on known types) |
| H7 | Assembling an executable (concatenating Chez objects, plus linking the native code of the closure into one shared library, §5.5) costs much less than GHC's link step | Executable builds, shared-library link included, vs GHC's link time | — |
| H8 | (Not about performance) CHR gives a smaller, clearer typechecker | Size and readability vs GHC's solver | — |
| H9 | **Overloaded code:** specialization with GHC's scope (§7.2), optimized only by the simplifier-lite, keeps R ≤ 5 on mtl-style and lens-style code at a compile-time cost that keeps M ≥ 2. Open: whether it is enough without arity analysis and eta-expansion (a specialized `StateT` loop may still allocate a closure per bind), and whether creating copies before phase 2 catches enough calls | Spike S12; group B categories 4 and 7 | Add eta-expansion to the simplifier-lite; create copies on demand in the simplifier; tune the size limits; otherwise the target is relaxed for these categories (D32) |
| H10 | **Fixed costs:** loading code is cheap enough not to decide the result on small programs. Loading costs about 0.13–0.17 s per 7.3 MB of object code on Chez 10.4.1 (§14; 0.4 s in the 2026-11 measurement, another method), and is paid by every run of an executable (its closure, `base` included) and by every start of the compiler | At M3, when `base`'s objects first exist: object size of a hello-world closure restricted to reachable modules (§9.1) and its start-up time; the compiler's own start-up time; S8 counts Cabal's calls to `vhc` per package. Criterion for executables: start-up within the 0.5 s budget of §1.1 on every program of the suite (D100). **Criterion for the compiler** (D117): building a one-module hello world from clean is at least 2× faster than with `ghc -O1`; measured at M3 as a lower bound (the compiler has no frontend yet), estimated at F with S1's frontend, checked at M8. **M3 data (D257):** Hello starts in 0.577 s (over the 0.5 s budget), 0.268 s with `vfasl` objects (applied, M3/S07.T05b: INIT 0.26 s, every program under 0.5 s; D117 ratio 0.80, about 1.9 estimated without the trial load; reference machine, 2026-12-11: Hello 0.265 s wall, INIT 0.255 s, ratio 0.82, 1.90 without the trial load), carried to M5/M8 | `vfasl` for the boot packages; lazy loading of modules; a persistent compile server for Cabal's repeated calls |
| H11 | **Stream fusion:** on `vector`-style code, `RULES` and inlining in the simplifier-lite keep R ≤ 5 against `ghc -O1` with M ≥ 2. Rules remove the intermediate structure, but at `-O1` the fused loop still allocates per element (case-of-case is on at `-O1`): no `Step` is left, but the loop state is boxed (`I#`, `Just`, `Right (Just (I# …))`; Core of two kernels read). SpecConstr, `-O2` only, alone closes the gap (`-O1 -fspec-constr` gives `-O2`'s numbers: 5.3 GB against 49.1 GB, P/S03.T11; §2.4). So the bar is `ghc -O1`'s loop, boxed state included. Whether the simplifier-lite needs case-of-case to match it is open (S13) | Spike S13; group B category 8 | If S13 shows the simplifier-lite falls short of `-O1`'s allocation: add case-of-case to it (the duplicated continuation becomes a local function, which lowering turns into a join point, §7.3); if that is not enough, the target is relaxed for this category (D32) |

### 2.2 Step 0: GHC phase profile

In the preparation step (P, §4), GHC is profiled phase by phase
(`-ddump-timings`, `make bench-step0`, D187) on the benchmark suite,
and every phase of our compiler gets a time budget derived from it
("Phase budgets" below). The reference run (D189): GHC 9.14.1, `-O1`,
`-j1`, dependencies prebuilt, 3 rounds, medians, on the reference
machine (`bench/results/2026-11-25/MACHINE.md`).

% of the build's CPU per group: time-weighted (the programs' seconds
summed), the mean of the programs' % in brackets. Totals from the B
rows of the normal runs (sum of the programs' medians):

| Phase | Group A (30 programs) | Group B (8 projects) | Group C (21 cases) |
|---|---|---|---|
| Parse | 1.3 (1.2) | 0.3 (0.4) | 2.3 (1.6) |
| Rename + typecheck | 7.1 (7.5) | 3.0 (4.8) | 19.2 (24.2) |
| Desugar | 0.9 (0.7) | 0.5 (0.6) | 2.4 (2.6) |
| Simplifier | 25.4 (20.2) | 63.6 (47.7) | 18.5 (22.3) |
| Other Core passes | 3.5 (2.5) | 5.7 (5.3) | 4.6 (4.0) |
| Code generation | 19.9 (13.7) | 16.2 (17.2) | 26.1 (21.0) |
| Link | 30.7 (41.8) | 1.7 (4.1) | — (`-no-link`) |
| Other (driver) | 1.7 (2.1) | 0.5 (0.8) | 3.0 (3.1) |
| Uncovered | 9.7 (10.3) | 8.6 (18.9) | 24.0 (21.1) |
| Step 0 build CPU | 26.46 s | 397.88 s | 13.38 s |
| `compile_s` (B rows) | 25.69 s | 390.59 s | 11.62 s |
| `hc_s` (B rows, D190) | — | 376.25 s | — |

- Medians per cell, so a column need not add up to 100%.
- Uncovered is GHC's start-up, step 0's own cost (tool wrappers,
  dumps) and, in group B, cabal's own CPU (D187 (3)).
- In group A, link is the largest phase (small programs). Group C is stress cases:
  frontend and code generation. Group B, the one that counts (D117):
  mostly the simplifier.
- Step 0's CPU is above the plain build's (`compile_cpu_s`: 25.43,
  389.97, 11.57 s) by 4%, 2% and 16% (group C: multilayermodules'
  641 `as` calls through the wrapper, T03).
- Files: `bench/results/2026-11-25/step0/`: per program
  `{a,b,c}/<prog>.tsv` (raw TB, TL, TT rows), `<g>.phases.tsv` (PB,
  PP, PU, PM, PL, PN, PT rows), `step0-<g>.md` (per-program and
  per-unit tables). The B rows: `bench/results/2026-11-25/b.tsv`,
  `c.tsv`, and `bench/results/2026-11-20/a.tsv` (group A was not run
  again). To print a table again: bench/results/README.md "Step 0".

The 2026 data points against the same units in group B (D178 (15)).
2026: GHC 9.14.1, `-O1`, `-j1`, one way only. The 2026 raw data is
lost.

Ours: % of the unit's labels (no Uncovered, no tools). Cabal builds
telegram-bot-api `-dynamic-too` (TH, D187 (5)). Its column leaves out
the `.dyn` files; with them in brackets.

| Phase | telegram-bot-api 2026 (10k lines, servant-client, `Generic` + aeson) | b-generic-aeson | servant-server 2026 (3.6k lines, type-level) | b-servant | YCHR 2026 (39k lines, monomorphic) | b-monomorphic |
|---|---|---|---|---|---|---|
| Parse | 0.1 | 0.0 (0.1) | 1 | 1.6 | 1 | 0.7 |
| Rename + typecheck | 3 | 1.1 (1.0) | 25 | 27.7 | 5 | 4.1 |
| Desugar | 0.4 | 0.1 (0.1) | 2 | 1.1 | 1 | 1.1 |
| Simplifier | 83 | 87.9 (83.8) | 32 | 36.6 | 56 | 57.0 |
| Other Core passes | 7 | 6.1 (5.7) | 13 | 7.2 | 8 | 7.9 |
| Code generation | 6 | 4.7 (9.0) | 24 | 23.7 | 29 | 29.0 |
| Other (Link, Other (driver)) | 0.5 | 0.1 (0.1) | 3 | 2.1 | — | 0.2 |
| **Labels** | **31.5 s** | **174.7 s** (183.2) | **3.8 s** | **1.86 s** | **32.5 s** | **29.3 s** |

The time ratios below assume the 2026 total was also the sum of the
labels.

- telegram-bot-api: same shape (Simplifier +4.9 points, the rest
  within 2), but 5.5× the 2026 time on the same code size. Not
  explained: other dependency versions (aeson's `Generic` code) or
  other flags in 2026.
- servant-server: Rename + typecheck 28% (2026: 25%). Other Core
  passes −5.8 points, Simplifier +4.6. 0.49× the 2026 time. Not
  explained either (other versions).
- YCHR: within 1 point everywhere, 0.90× the 2026 time.

Consequences:

- The simplifier is the main cost, and also where R is most at risk:
  `Generic` code is extremely slow without heavy inlining (H6). It is
  64% of group B's build CPU, 88% of telegram-bot-api's labels
  (`.dyn` files out).
- The frontend's share depends on the kind of code: 1% of the labels
  on telegram-bot-api, 6% on YCHR, 30% on servant-server; 3.7% of
  group B's build CPU. The budget gives our frontend GHC's time
  ("Phase budgets"). On type-level code ours must be faster than
  GHC's (H4): at S* = 10, b-lens and b-servant need it even with a
  zero-time backend.
- With GHC's frontend (the parked GHC path, Appendix A), S would be
  bounded by GHC's frontend time (the unit's labels / its frontend
  labels; telegram-bot-api without `.dyn`): about 81× on
  telegram-bot-api, 17× on YCHR, but **about 3.3× on
  servant-server**, which would require R ≤ about 1.65.

#### Phase budgets (D188)

A phase budget is the time our compiler may spend in one phase. It is
a fraction of GHC's seconds in the matching phase on group B, from
step 0 (`bench-step0`, the PP rows of `b.phases.tsv`, median over the
rounds), summed over the eight projects. So the group aggregate is
time-weighted. The mean of the projects' fractions is printed next to
it as a check, never as the gate. Budgets come from the seconds, not
the percentages. A sandbox run checks a budget against GHC's step 0 on
the same machine. Two columns: S* = 2 (R ≤ 1) and S* = 10 (R = 5),
D178 (1); S* is the target's S (§1.1). Group A and C step 0 rows are
reported; they set no budget.

The rule (GHC's side, group B, seconds):

- G' = build CPU (PB `cpu_s`) − Uncovered − Code generation of the
  `.dyn` files (PM rows) − role other (PT `other` rows, D189). This
  is GHC's own compile work, one backend, no cabal.
- B = G' / S*: our whole budget.
- Frontend (parse, rename, typecheck, desugar) = GHC's Parse +
  Rename+typecheck + Desugar, fraction 1.0. On type-level code ours
  must be under GHC's (H4): in group B that is b-servant (§2.4,
  category 2), read on the per-project rows below. The gate is on the
  sum of the four. GHC has
  one Rename+typecheck phase, so our rename and typecheck share it: we
  compare the sum of our two timers with it and never split GHC's
  number. One frontend row over its GHC phase, with the sum under, is
  not a stop.
- Driver = GHC's Other (driver) minus role other (the PT `other`
  rows), fraction 1.0. Role other is mostly cabal's own cost (D190),
  see below.
- Rem = B − frontend − driver: the backend remainder, shared by
  simplifier-lite, strictness/W-W/eagerness, lowering, Chez compile and
  assembly/link. No fixed split between them.
- Inside Rem, two caps: Chez compile ≤ half of GHC's Code generation'
  (Code generation without `.dyn`, H3); assembly/link ≤ GHC's Link
  (H7 expects far less).
- Start-up has no fraction: H10's rule (hello world from clean ≥ 2×
  faster than `ghc -O1`) gates it. It is outside the phase budgets, so
  all rows passing does not mean S ≥ S*: our start-up times our process
  count comes on top.

Bk below is GHC's backend + link: Simplifier + Other Core passes +
Code generation' + Link.

| Our phase | GHC phase(s) compared | Budget, S* = 2 | Budget, S* = 10 | Measured by (ours / GHC) | GHC s, reference (D189) |
|---|---|---|---|---|---|
| parse | Parse (`Parser`, `ParseCmm`, role cpp) | frontend: 1.0 of GHC's frontend (14.90 s), on the sum | same as S* = 2 | parse timer / PP Parse | 1.128 |
| rename | Rename+typecheck, shared with typecheck | frontend, on the sum; rename + typecheck vs GHC's one phase | same | rename timer / PP Rename+typecheck | 11.879 (shared) |
| typecheck | Rename+typecheck (TH labels and role ld-shared inside) | as rename | same | typecheck timer, TH splices inside from M9 / PP Rename+typecheck | 11.879 (shared) |
| desugar | Desugar | frontend, on the sum | same | desugar timer / PP Desugar | 1.897 |
| simplifier-lite | Simplifier, plus Other Core passes minus the strictness labels (Specialise, SpecConstr, Float in/out, CSE, Called arity, Exitification, CoreTidy, Late*) | Rem (all five backend rows) = 0.476 of Bk (159.9 s); H2: far less than GHC's | Rem (all five backend rows) = 0.057 of Bk (19.3 s) | simplifier-lite timer / PP Simplifier, Other Core passes, PL | 253.005 + 12.723 |
| strictness / W-W / eagerness | PL labels `Demand analysis`, `Demand analysis (including Boxity)`, `Constructed Product Result analysis`, `Worker Wrapper binds` | share of Rem | share of Rem | strictness timer (§7.1, third arrow) / PL rows | 9.851 |
| lowering (and our codegen to Scheme) | Code generation': `CorePrep`, `CoreToStg`, `CodeGen`, role as, minus `.dyn` | share of Rem; the GHC column is for comparison only | share of Rem | `lower` and `codegen` timers / PP Code generation − PM `.dyn` | 53.428 (with Chez compile) |
| Chez compile | Code generation' (same bucket as lowering) | ≤ 0.5 of Code generation' (26.71 s), inside Rem | ≤ 26.71 s, but Rem (19.3 s) is smaller | timer around Chez's `compile` / as lowering | 53.428 (with lowering) |
| assembly / link | Link (roles ld, ar, link-cc, merge; `systool:linker`) | ≤ 1.0 of Link (6.91 s), inside Rem | same | timer on concatenation, §5.5 shared-library link and archive / PP Link | 6.907 |
| driver and start-up | Other (driver) (`initializing unit database`, `Chasing dependencies`, `WriteIface`, `systool:cc`, role other). GHC's start-up is in Uncovered: out | driver ≤ 1.0 of Other (driver) minus role other (2.023 − 1.064 = 0.959 s, D190); start-up: H10's rule | same | `read`, `iface` and `driver` timers (module graph, interfaces; the `.so` write is in `chez`); start-up per process / PP Other (driver) − PT other | 2.023 |

The example column is the reference run (D189), from
`bench/results/2026-11-25/step0/b.phases.tsv`.

The arithmetic (group B, seconds, reference run, D189):

| Item | Value |
|---|---|
| Build CPU (PB) | 397.88 |
| Uncovered | 34.240 |
| `.dyn` Code generation | 11.026: b-generic-aeson 8.204, b-lens 2.822 |
| Role other (PT) | 1.064 |
| G' | **351.55** |
| Frontend = 1.128 + 11.879 + 1.897 | 14.904 |
| Driver = Other (driver) − PT other = 2.023 − 1.064 | 0.959 |
| Simplifier | 253.005 |
| Other Core passes | 22.574 (strictness labels 9.851: Demand analysis 4.197, with Boxity 4.242, CPR 1.072, Worker Wrapper binds 0.340) |
| Code generation' = 64.454 − 11.026 | 53.428 |
| Link | 6.907 |
| Bk | 335.91 |
| B at S* = 2 / 10 | 175.78 / 35.16 |
| Rem at S* = 2 | **159.91** = 0.476 of Bk |
| Rem at S* = 10 | **19.29** = 0.057 of Bk |
| Chez compile cap = Code generation' / 2 | 26.71 (binds at S* = 2 only) |
| Left at S* = 2 for simplifier-lite, strictness and lowering if Chez compile and link take their caps | 126.3 = 0.46 of GHC's Simplifier + Other Core passes (275.6) |

Frontend + driver + Bk = 351.78, not 351.55: each phase is a median
over the rounds, so they don't add up exactly. The sandbox (D117, T03
pass 2, same rule) gave G' 353.30, Rem 160.74 at S* = 2 and 19.41 at
S* = 10: the reference is 0.5–0.6% lower.

Per project (reference run, seconds):

| Project | G' | Frontend | Driver | Rem, S* = 2 | Rem, S* = 10 | Rem (S* = 2) / Bk |
|---|---|---|---|---|---|---|
| b-aeson-generic | 29.101 | 0.590 | 0.037 | 13.924 | 2.283 | 0.489 |
| b-generic-aeson | 180.883 | 2.961 | 0.241 | 87.239 | 14.886 | 0.491 |
| b-lens | 13.506 | 2.558 | 0.146 | 4.049 | **−1.353** | 0.375 |
| b-modules | 76.611 | 4.908 | 0.295 | 33.102 | 2.458 | 0.462 |
| b-monomorphic | 31.300 | 1.841 | 0.076 | 13.733 | 1.213 | 0.466 |
| b-mtl | 10.943 | 0.805 | 0.060 | 4.607 | 0.229 | 0.457 |
| b-servant | 5.404 | 1.113 | 0.072 | 1.517 | **−0.645** | 0.359 |
| b-vector | 3.802 | 0.128 | 0.032 | 1.741 | 0.220 | 0.483 |

The mean of the last column is 0.448, against 0.476 time-weighted:
the frontend-heavy projects (b-servant, b-lens) pull it down.
Per-project rows are not gated.

Negative remainders. At S* = 10, Rem is negative on two projects. There
the column means: with a zero-time backend, our frontend must be N×
faster than GHC's, N = frontend / (G'/10 − driver). b-lens: 2.1×.
b-servant: 2.4× (2.8× in the sandbox, with the whole Other (driver)
before D190, and role other in G'). The servant-server unit alone (labels 1.864 s, frontend
0.563 s, driver 0.039 s): 3.8×, or 3.0× with a zero-time driver too
(= 10 / 3.3, the about 3.3× above). This is H4 and §4 F item 4 per
project. At S* = 2 every project is positive (smallest: b-servant,
1.517 s). The group rows stay positive at both S*, so the group budgets
hold as written.

Left out, on both sides:

- Uncovered: cabal's own CPU, GHC's start-up (about 0.045 s per
  process, an estimate, sandbox) and step 0's own overhead (D187 (3)). None is a
  phase of either compiler, and only estimates split it. Our phase
  timers don't see our start-up or cabal either. Start-up is gated by
  H10's rule only.
- The `-dynamic-too` second backend (`.dyn` files, D187 (5)): VHC never
  pays it. Only its labels go; its share of the `as` time can't be
  split per file (about 2 s of b-generic-aeson's and b-lens's 4.2 s),
  so the Code generation budget is about 2 s (4%) loose.
- Role cc: both compilers call the same system cc (§5.5). Group B has
  none today; if one shows up, its time leaves GHC's Other (driver) and
  our C-compile time.
- Role other (D187 (4)): gcc and ld that cabal runs, plus the gcc
  under cabal's `ghc -c` probe. Since D190 the first part is cabal's
  own cost. Step 0's tables keep it in Other (driver); the driver
  budget takes all of it out (the PT `other` rows): 2.023 − 1.064 =
  0.959 s per round (reference run). That is slightly tight: the gcc
  under `ghc -c` is the compiler's by D190 (1), but the TT rows don't
  record the parent, so it can't be split (about 0.08 s per round on
  b-mtl, sandbox, T07).

Template Haskell stays inside Rename+typecheck on both sides: GHC's
splice evaluation (its labels, the `.so` links of role ld-shared) is in
its Rename+typecheck, ours (M9) in the typecheck timer.

How each side is measured. Ours: a per-phase CPU timer
(`(vhc backend timing)`, D195 (4)): the process CPU time
(`(current-time 'time-process)`, the clock of GHC's `getCPUTime`, so
of the PP rows), printed in ms with 3 decimals. `vhc-backend compile
--timings` makes one span per file, from before the file is read to the
end of its work. After each module that compiled, or that stopped on a
tool error once its Core was read (an import, cross-check or lowering
problem), it prints on stdout one line `timing UNIT MODULE PHASE MS`
per phase that ran; at the end it prints one `timing-total PHASE MS`
line per phase that ran, over all the files. A file with diags (status
1), an unsupported construct included, has no module lines, but its
time is in the totals. A run with exit status 2 prints no totals, and
a runner must not use it. Status 2 means a file that can't be read,
isn't valid UTF-8, has no externals or has an internal error, or two
files of one module. Each file is read whole once, inside its span.
Up front, before the first span, `compile` reads only line 2 (the
header) of each file to find the compile order (D217), in one span
with no module: its `read` and `driver` rows are in the totals only.
Module lines come in compile order. A given module needed before its
turn (an hs-boot cycle, or a need the headers don't show, such as an
inlined unfolding's) is read once more, for its Core-only interface,
inside the importer's `iface` phase. A file skipped because a module
it needs did not compile has no module lines; its time is in the
totals. A file that can't be read or isn't UTF-8 stops the run at its
turn; the files before it keep their module lines (D195 (4)). The bench runner
sums the `timing-total` lines. The phases: `read` (the file's bytes,
their hash for `core_hash`, the UTF-8 decode and the Core reader),
`lower` (lowering, join points and the IR lint), `codegen`, `chez`,
`iface` (reading and cross-checking the imports' `.vbi`, a Core-only
interface built for a given module not compiled yet, building and
writing the `.vbi`) and `driver` (the rest of the span, `--dump-ir`
printing included). They
map to the budget rows so: `lower` and `codegen` to "lowering (and our
codegen to Scheme)"; `chez` to "Chez compile", timed around the `compile` call,
which also writes the `.so`; `read`, `iface` and `driver` to "driver and
start-up" (`read` is work only M2 has: GHC reads no Core). There is no
link phase in `vhc-backend compile`: linking is the runner's
(`vhc-run`, M2/S05).
GHC's: `bench-step0`, then
`tools/bench-step0.awk`: the PP rows (seconds) per phase, the PL
rows for the strictness regroup, the PM rows for `.dyn`, the PT
`other` rows for the driver.

Over budget = stop and ask (the project workflow, WORKFLOW.md,
"Spikes" and "Stop and ask"). The coordinator stops the task and
reports the phase, both sides' seconds on the same machine (GHC re-run
with `bench-step0` on the same group under the same load, D117), the
fraction, the S* column and the machine. The human decides: move
budget between backend rows, change the design, or relax the target
(D32). The coordinator and reviewers never raise a budget.

When the checks run. M2 added the per-phase timers (`--timings`).
The backend, link and driver gates start at M5, when group B builds on
the trunk; before M5 the fractions are a guide on what builds, never a
gate. Frontend rows: at F (estimated from S1) and M7. Start-up: H10's
rule at M3 and M8. A run must pass D189's gate before its numbers set
or check a budget: every program ok, no unknown label, Uncovered never
negative, and the 3 rounds within 10% on every program of 1 s CPU or
more (with two passes, also pass to pass); only group B's gate counts.

Since D190, S (§1.1) leaves out cabal's own cost on both sides, as the
budgets do.

The benchmark suite is defined in §2.4.

### 2.3 Scheme-checker

A large project written in Scheme needs static checking. The
**Scheme-checker** (D36, D128) is a Hindley–Milner type checker for the
subset of Scheme the compiler is written in. It invents nothing new:
functions, algebraic types and parametric polymorphism, refinement of
optional values in the style of YCHR's guard evidence, and
exhaustiveness checking for algebraic types. It is written in YCHR,
with a Scheme driver; the driver also runs the `match` exhaustiveness
and redundancy checks (D152). It is not a generic, reusable checker,
but a tool for this project.

Differences from YCHR's type system:

1. **No overloading.** All number types are one opaque type, `number`;
   `eq?` has type `α α → bool` (comparing values of different types is
   almost always a bug).
2. **ML-style inference, no graduality** (D128). There is no dynamic
   type and no consistency relation: types are unified. `any` is an
   ordinary opaque type, for values the checker knows nothing about
   (the result of `eval` or `fasl-read`, the irritants of a condition).
   The only way in and out is `(unsafe-cast x) : α → β` from
   `(vhc std)`, so every hole in the checking is a call that can be
   searched for.

**What is guaranteed** (D128). In a library that passes, no primitive,
accessor or function receives a value of the wrong type. Not covered:
partial primitives (`car` of an empty list, a vector index out of
range) and the kinds of number (`number` is one type). The guarantee
rests on things the checker trusts and does not check:

- the declared signatures of primitives, of `(vhc std)` and of runtime
  functions;
- the typing rule of each project macro, which must agree with the
  macro's expansion;
- the schema, which must agree with the generated library (YCHR writes
  both from the same `chr_type`s), and the opaque types of the `scheme`
  module, which must be what their names say (below);
- the terms returned by the typechecker's CHR session (ground, D80),
  which must have the types they are given;
- every `unsafe-cast`.

**Declarations.** No new Scheme syntax. Project functions have **no
signatures**: their types are inferred, library by library in
dependency order, and each library's inferred types are kept like an
interface. The Scheme-checker itself declares only:

- the signatures of Chez primitives, of `(vhc std)`, and of the runtime
  functions that checked code calls;
- the algebraic types, read from the **schema** that `ychr
  scheme-types --schema` writes from the same `chr_type` definitions
  their Scheme libraries are generated from (D16, D70, D74), so there
  is one source of truth.

The signatures live in `checker/prims/*.scm` (D137), one file per
library that checked code may import and that is not checked:
`chez.scm` (`(chezscheme)`, with the `(rnrs …)` names that differ as
`r6rs:X`), `std.scm` (`(vhc std)`), `ychr-runtime.scm` and
`ychr-generated-checker.scm`. Each file is one datum,
`(signatures LIBRARY ITEM …)`. An item is `(opaque NAME …)` (new
opaque types, usable from any table), `(special NAME …)` (names the
checker types with a rule of its own, such as `format`, `apply` and
`values`: no signature, but not an unknown name), `(NAME : TYPE)` (a
value) or `(NAME (PARAM …) -> RESULT …)` (a function, one signature per
argument count, the counts not overlapping). The last parameter may be
followed by `*`, a rest of that type; a result is a type or
`(values T …)` with zero or at least two types. Types are written
`a`…`z` (variables), the built-in names (`number`, `textual_port`, …),
`(list T)`, `(opt T)`, `(pair A B)`, …, `(fun (PARAM …) RESULT)`, an
opaque name, and `M:T` or `(M:T ARG …)` for a schema type. The full
grammar is Note [Signature tables] in `(checker sigs)`. A bad table is
a tool error.

A name the checker has no type for is an error. Some primitives are
left out on purpose: every primitive that mutates a pair (`set-car!`,
`set-cdr!`, `append!`, `merge!`, `reverse!`, `sort!` on a list, …),
because a quoted list is generalized (below), and `make-vector` and
`make-list` without a fill value, because their contents would have
the wrong type.

**Which types are `chr_type`s** (D71). Every type shared between
compiler components (the AST, Core, the lower IR, interfaces,
diagnostics: anything in a contract), every sum type and every
parametric type is a `chr_type`, used as a schema only (Core and the IR
never enter CHR, D25), with its Scheme library generated by YCHR
(D70; the Scheme phases use its ground variant, D81). This also makes
Core and the IR documented contracts (goal 5). Mutable fields are
fields of type `box(τ)`.

**Schema types** (D128). The schema is written in YCHR's type language.
Scheme's own types are declared once, as `opaque_type`s of one YCHR
module, `scheme` (`chr/scheme.chr`): `symbol`, `char`, `number`,
`opt(X)`, `pair(A, B)`, `box(X)`, `vector(X)`, `hashtable(K, V)`,
`datum`, `void`, `condition`, `parameter(X)`, `textual_port`,
`binary_port`, `annotation` (a datum with its source position),
`source_object`, `sfd` (a source-file descriptor) and `bytevector`
(Core's string literals, §6.1). The checker takes each of
them, by its qualified name, as its built-in type of the same name. So
there is no mapping to keep for these, and a field of type `opt(bool)`
is rejected like any other `opt(bool)`. The other types:

- `int` and `float` are `number`, and `string` is `string`; the
  prelude's `bool` and `list` are native Scheme values, so they are the
  checker's `bool` and `list`;
- an `any` field is the checker's `any`, and a `type_name` field is an
  error: the names that need the field (`make-C`, its accessor and its
  update) get no signature, `C` gets no constructor signature, and the
  import of the module reports one error per such field (D137);
- a `fun(…)` field is a function type. It holds a Scheme procedure, not
  a YCHR closure, so it is only for types that never enter CHR;
- any other `opaque_type` is an opaque type for the checker too;
- `pair` from YCHR's `library(pairs)` is an algebraic type like the
  others (a term, not a cons). The cons is `scheme:pair`.

The schema must list every constructor of each type: a module that
feeds the checker exports whole types.

An opaque value cannot be built or matched in CHR source. That is fine
for Core and the IR, which never enter CHR. AST fields that the
typechecker inspects use algebraic types (a `maybe`-style type, not
`opt`).

The typechecker still needs `symbol`s: external names are interned
symbols (§10.4). Joining and comparing them works in CHR (checked on
YCHR's Scheme backend):

- a variable shared between head positions joins on it
  (`type_of(N, T) \ lookup(N, R) <=> …`), and `==` compares two of
  them in a guard;
- a literal is the problem. A source atom in a `symbol` position draws
  YCHR-20101, an error under `--Werror`. And if a constructor of that
  name is in scope, the atom is that constructor (`m__arrow`), not the
  symbol, with no warning. `quote(arrow)` has the same trap, and in a
  head it is a compound that never matches;
- so a wired-in name comes from a host call that returns the symbol
  the renamer interned, behind a function
  (`:- function arrow_name() -> symbol.`), and is compared with `==`
  in a guard. No literal symbols in the typechecker's source. The
  host function comes in with `ychr compile --import` (§12,
  requirement 10);
- the store can index a constraint argument that is a symbol, a
  number, a string, a boolean or a ground term, whatever its declared
  type, so lookups by name are indexed (once 16 constraints of the
  type are stored). Any other host value (a character, a record, a
  vector, a hashtable) has no key and is always scanned: don't join on
  one.

**Accessors** (D128). `C? : T → bool` and `T-type? : α → bool` exist
for every type. `C-field` and `C-with-field` have a type only when `C`
is the only constructor of its type: the generated accessors do not
check the constructor, so on a type with several they would read a
wrong field. Such a type is taken apart with `match`.

**Private records.** A monomorphic record that is not shared between
components may be a plain `define-record-type`. It introduces a nominal
type with no parameters and one type variable per field, solved during
its library's ordinary inference:

- constructor, accessors, mutators and predicate get the obvious types
  over the field variables (`make-job : α_id α_state α_deps → job`,
  `job-id : job → α_id`, `job? : α → bool`);
- field variables live in the library's environment, so they are
  never generalized (as ML's weak type variables); at the end of the
  library, after the deferred constraints are defaulted (below), every
  field must have a concrete type: a field that is still free is an
  error;
- the interface of the library carries every record, exported or
  not, with its fields fixed, so a private record can sit in the type
  of an exported name. An importer knows a record by its library and
  name only;
- conflicts are reported per field, at a use of the constructor, an
  accessor or a mutator, with the use that last made the field's type
  more precise ("field `state` of `job` used as `symbol` at
  `driver.ss:12:5` and as `string` at `driver.ss:40:3`"). Uses are
  taken in group order, as for other top-level variables (D142);
- only at the top level of a library, and only with the clauses
  `fields`, `sealed` and `nongenerative` (D128; `nongenerative`
  changes nothing for scope or types): a `protocol` would change the
  constructor's type, and a definition inside a function makes a new
  type per call;
- not available: type parameters, sums (`match` and its exhaustiveness
  check), and the `parent` clause (no subtyping; allowed only in an
  untyped check, `--no-types`, for the runtime's thunk records: the
  parent is a record of the same library defined above); such types
  are `chr_type`s.

**Generalization** (D128). A library's top-level definitions are
sorted into groups of mutually recursive definitions, inferred in
dependency order. A group is an SCC of the graph of the library's refs
to its own top-level names (D134). A `define-record-type` and a
top-level expression are groups of their own. Inside its group a name
has one type. After the whole group (first the names that are not
generalized, whose type variables join the environment, then the
rest), a name is generalized if:

- it is a `define` whose value is a `lambda`, a `case-lambda`, a
  literal or a quote with no vector in it (a vector can be mutated; a
  pair cannot, no primitive that mutates one has a signature), and
- no `set!` in the library targets it, from any group. The names that
  a `define-record-type` makes can't be `set!` at all (D134).

Any other top-level variable (a parameter, a table, the result of a
call) has one type for the whole library: its type variables live in
the library's environment, like the fields of a private record, and
must be solved by the end of the library, otherwise it is an error.
A type variable in a deferred constraint that waits for the end of the
library (below) is not generalized either: it joins the environment.
This is ML's value restriction, plus the `set!` rule, which ML does not
need: `(define acc '())` followed by two `set!`s at different types
must not check.

**Local bindings are never generalized**: `let`, `let*`, `letrec`, a
named `let`, an internal `define`. A local helper that is needed at two
types goes to the top level.

**Results** (D128). `(values e₁ … eₙ)` gives the result
`values(τ₁, …, τₙ)`, taken apart by `let-values`; `(values e)` is just
`e`. It is a result, not a type. `(values)` is `values()`. A
`let-values` formal list with one name takes one value; a rest formal
(`(a . rest)`) is not supported. The result of a function, of a body
(`lambda`, `let`, `begin`, `guard`, `parameterize`, …) and of an arm of
`if`, `cond`, `case` or `match` is a *result variable*, which can be
solved to a type or to a `values(…)` inside its top-level group. So is
the result of `raise` and `error`, which can then sit in an arm next to
a `values`.
An ordinary type variable is never bound to a `values(…)`, and a result
variable that is still open at the end of the group becomes an ordinary
type variable. So multiple values cannot be bound by `let`, stored, or
passed through a polymorphic function: with
`(define (call-thunk f) (f))`, `(call-thunk (lambda () (values 1 2)))`
is rejected. For the same reason a project function that always raises
cannot stand in an arm next to a `values`: call `error` there.

**The checked subset.** The subset is closed (D128). The forms are
`define`, `lambda`, `case-lambda`, `let`, `let*`, `letrec`, named
`let`, `let-values`, `let*-values`, `begin`, `if`, `cond`, `case`, `when`, `unless`,
`and`, `or`, `set!`, `quote`, `quasiquote`, `assert`, `guard`,
`parameterize`, `define-record-type` and the project macros. Everything
else is a call. Any other form (`do`, `define-syntax`, `delay`, …) is
an error: it is never typed as a call. Names are resolved through the
library's imports, as R6RS does (`prefix`, `only`, `except`, `rename`).
A generated library is imported whole, with `prefix` only (D131):
`match` finds the predicate `C?` next to the constructor `C`.

**Libraries in the checked subset** (D132). A library name and an
import have no version, and an import has no `(library …)` wrapper.
`for` is allowed at the top of an import only, and its levels are
ignored. An export is a plain name defined in the library: no
`rename`, no re-export of an imported name, no name exported twice.
Of the `(ychr …)` libraries, checked code may import only
`(ychr ground-types X)` (with `prefix` only, D131), `(ychr runtime)`
and `(ychr generated X)`. In Chez some `(rnrs …)` names are not the
`(chezscheme)` binding of the same name but the one it exports as
`r6rs:X` (`=`, `fx+`, `eval`, `case`, …). They are separate names with
their own signatures, often with fewer argument counts than `X`:
`(r6rs:fx+ 1 2 3)` fails. Forms among them (`case`, `syntax-rules`)
have the same syntax as `X`. Importing both `(chezscheme)` and
`(rnrs)` whole is a duplicate import, as in Chez.

**Library order** (D134). The driver checks project libraries only:
`(vhc std)`, `(vhc match)`, the trusted `(ychr …)` libraries,
`(vhc runtime prims)`, `(vhc runtime exception)`, the umbrella `(vhc
runtime)` (its signature table types only the names the tools use,
D218; its other names have no type in checked code) and the built-ins are never checked, and neither is a library named like one
of them (`(rnrs mine)`, `(ychr foo)`, `(chezscheme)`). A library `(a b c)` must be in a file whose
path is `a/b/c.sls` or ends in `/a/b/c.sls`, or it is an error (the
library is still checked). Two libraries with the same name are an
error, and the second is dropped. A project library that a checked one
imports is checked too: the driver finds it under the library roots,
even if it was not given. If it is not found, doesn't read, has a bad
header or holds another name, the import reports it
(`missing_library`). When it doesn't read or has a bad header, its own
diags are shown too (D135). Libraries are
checked in dependency order, an SCC order as for top-level groups. An
import cycle is an error (`import_cycle`, R6RS forbids it). It is
reported once per group of libraries that import each other (an SCC),
at the import of its first library, with a note at each other import
of a shortest cycle through it. The libraries of a cycle are still checked for syntax
and scope, which need no order (D132).

**The driver** (D135). `bin/vhc-check [--dump-ast|--dump-scope|--dump-groups|--dump-interface]
[--no-types] [--max-type-errors N] [--stats] [--schema-dir DIR] PATH…` checks the given files. Options may come
anywhere. An argument that starts with `-` and is longer than one char
is an option, so a path `-x` is given as `./-x`:

- a directory gives every `*.sls` under it, at any depth. Names that
  start with a dot are skipped. A symlink to a file is taken, a symlink
  to a directory is not followed. A file given by name is read
  whatever its extension;
- paths are normalized: no empty or `.` parts, so `./a/b.sls`,
  `a//b.sls` and `a/b.sls` are one file, read once. Only the spelling
  is normalized: an absolute and a relative path, `..` (with symlinks,
  `a/../b` is not always `b`) and symlinks are not unified. A library
  found under the roots gets a normalized path too, so root `.` gives
  `a/b.sls`, not `./a/b.sls`;
- the files are read in sorted order, then ordered and chased as in
  Library order. Library order and the scopes get the same roots. The
  scopes see the headers that library order keeps (the first of two
  with one name) and the given headers of non-project libraries (std,
  match). Of two given non-project files with one name, the first wins,
  with no diag;
- every library gets its scope and its AST, even after scope errors,
  so body errors still show. But a library with a missing library or
  any bad import (`missing_library`, `bad_import`) gets no
  `unbound_name` diags. Some of those names may come from a dropped
  import; for a bad import that drops nothing (a missing name under
  `except`) they are hidden too, to keep the rule simple;
- unless `--no-types`, every library is then typed (D139), in check
  order, in every mode (dumps too). A library is typed only if its file
  has no error diag and every project library it imports was typed, so
  a library in an import cycle never is. A library that is not typed
  gets no diag for it. Its imported names take their types from its
  scope: the signature tables and the schemas. Each typed library
  leaves an interface in memory: the schemes of its exported values
  and every record.
  An importer's names from a project library take their types from it
  (D141), the names a record makes included (D142). After its session,
  the `match` checks of the library run (exhaustiveness and
  redundancy, D152); their diags count as type diags. At most N type
  diags per library are shown (`--max-type-errors N`, D153: 50 when
  not given, 0 for no cap), the first by
  position, then a warning `M more type errors not shown` (`1 more type
  error` for one). N is digits only; a missing or other value, or the
  option given twice, is a usage error. `--no-types` checks syntax and scope
  only. A
  `type_name` field of a schema is an error at the import in every
  mode (D137): it comes with the scope, so that library is not typed;
- the diags of all files go to stderr, sorted by file, line and col.
  Diags at the same place keep their order. Each is
  `path:line:col: error: message` (or `warning`), followed by one
  `path:line:col: note: message` line per note. On success nothing is
  printed;
- dumps go to stdout, for the given libraries only, in check order.
  `--dump-ast` prints the AST as the goldens do. `--dump-scope` and
  `--dump-groups` print a `library NAME` line, then one line per name
  or group. `--dump-interface` prints a `library NAME` line, then one
  `name : scheme` line per exported value, in export order, then one
  `record NAME = (FIELD : TYPE, …)` line per record of the library, in
  source order; `(not typed)` when the library was not typed. A library with body errors has no AST, so it gives no AST
  or groups dump: its diags say why. The tool's own messages (bad
  usage, bad paths, bad UTF-8) are `vhc-check: …` lines on stderr. A
  usage error adds a bare `usage: …` line after its message;
- `--stats` (D154) prints to stdout, after the dump, one line per
  library in check order, then a total line:
  `stats PATH lines N front_ms N types_ms N match_ms N store N
  alloc_kb N`, then `stats-total units N typed N lines N front_ms N
  types_ms N match_ms N store_max N alloc_kb N run_ms N cpu_ms N
  gc_ms N`. Times are wall clock in ms. `front_ms` is reading,
  header, scope, AST, groups and facts; `types_ms` is the CHR
  session; `match_ms` the match checks; `store` the alive
  constraints when the session ends, the told sig facts included;
  `alloc_kb` the KB allocated in the step's windows. `-` for a step
  that didn't run; on the total line only `store_max` can be `-`
  (nothing typed: the sums are 0). The exit status and stderr don't
  change. Given twice it is a usage error;
- exit status: 0 with no errors (warnings are fine), 1 with errors, 2
  for a usage error, a missing path, a bad schema dir, a file that
  can't be read or isn't UTF-8, a bad signature table, or an internal
  error. A dump doesn't change it.

The checked set is `checker/`, `tests/sample/` and `vhc/`: `make check`
runs the driver on them, typed (`vhc/runtime/` untyped, §2.3 Scope); `make ci` runs build, test and check,
and the GitHub workflow runs `make ci` on a push to `master` and on
every pull request (D153). `vhc/std.sls` and `vhc/match.sls` are read but
not checked (Library order).

The checker reads some names as syntax, so a binding (a parameter, a
`let` or `define` name, a pattern variable) may not reuse them: it is
an error. They are the forms, their keywords (`else`, `=>`, `_`,
`unquote`, `unquote-splicing`, and `fields`, `mutable`, `immutable`,
`sealed` of `define-record-type`), the project macros, the constructors in
scope, and the primitives with a rule of their own (`not`, `values`,
`apply`, `error`, `format`, `printf`, `raise`).
`(define (f when) (when 1 2))` must not be read as the form.

**Details of the subset** (D133). Forms and names are told apart by
binding, as in Chez: with `(rename (rnrs) (if iff))`, `iff` is the
`if` form and `if` is unbound. The names a binding may not reuse are
only those above: other keywords (`module`, `datum`, `prefix`) are
fine names. Also:

- the driver reports unbound names, since it resolves every name
  (but see The driver, D135);
- `letrec*` is not in the subset (use internal `define`s);
- a keyword that a trusted library exports (`compound3` of
  `(ychr runtime)`) is not in the subset either, like the Chez ones;
- a vector literal must be quoted: `'#(1 2)`, not `#(1 2)` (as in
  R6RS);
- `case` keys are a list: `[(a) …]`, not `[a …]` (as in R6RS);
- in a quasiquote, `unquote`, `unquote-splicing` and `quasiquote` are
  found by binding. `quote` is plain data: `` `(quote ,s) `` unquotes
  `s`. Any vector in a template is an error, even with no unquote in
  it, and so is `,@x` as the whole template;
- `define-record-type` takes `NAME` or `(NAME CTOR PRED)` (as in
  R6RS), the R6RS field specs, and `fields`, `sealed`, `nongenerative`
  (`(nongenerative)` or `(nongenerative UID)`) and, with `--no-types`
  only, `(parent NAME)`, at most once each. NAME is a record defined
  above in the same library. A field name used twice is an error
  (Chez takes it);
- a binding (a pattern variable included) may not be named `C?` for a
  constructor `C` in scope: a `match` inside it would take it as the
  test of `C`;
- rejected: a `begin` with a definition in it (at the top level or in
  a body), `(begin)`, `(case-lambda)`, `(define x)`, `(match e)` with
  no clauses, `set!` of an imported name or of a name a record makes
  (D134), and a record name used as a value.

| Feature | Rule |
|---|---|
| Pattern matching | One project `match` macro on constructors, lists and pairs, with its own typing rule (below). Exhaustiveness is checked on `match` only; predicate chains (`(cond [(foo? x) …])`) do not count towards it |
| Pairs | Built-in type `pair(α, β)`, built and read with `pair`, `fst`, `snd` from `(vhc std)`. `cons`, `car`, `cdr` and friends are on lists only. An association list is a `list(pair(κ, ν))` |
| `#f` as "nothing" (`assq`, `memq`, `(or x default)`) | Built-in type `opt(τ)`: a `τ` value or `#f`. Built with `some` and `none`, consumed by a test that refines (below). The literal `#f` is always a `bool` |
| Tests | A test has type `bool` or `opt(τ)`; where a value is only tested is a test position (below) |
| One-armed forms | Opaque type `void`, the result of `when`, `unless`, `set!`, `assert`, `(void)` and of side-effecting primitives (`vector-set!`, `hashtable-set!`, `display`, `for-each`, …). `if` without an else arm is rejected; so are `cond` and `case` without `else`, and a `cond` clause with no body (`[x]`). In a body, every expression but the last may have any type |
| `case` | The scrutinee and every key have one type: `symbol`, `number` or `char` |
| Literals and quote | `quote` builds typed data, quasiquote builds a `datum`, an opaque type for s-expressions (below) |
| Macros | The source subset is checked, not Chez's expanded code. Each project macro (`match`, a few others) has a typing rule in the Scheme-checker |
| Mutation | `set!`, `box(α)`, `vector(α)`, `hashtable(κ, ν)`. What is generalized is said above |
| Multiple values | `values` / `let-values`, with `values(…)` as a result, not a type (above) |
| Variable argument counts | Overloading **by argument count only**, never by type (D89): rest types and one signature per argument count, which belong to names (below) |
| `apply` | Only to forward a list to a rest parameter (below) |
| `format`, `printf`, `error` | The arguments after the format string (for `error`, the irritants) may have any types, each its own. The first argument of `format` (no port or `#f` form) and of `printf` is the format string; `error`'s `who` is a symbol and its message a string (D145) |
| Errors | `raise` and `error` have any result type; conditions are one opaque type, `condition`, with primitive predicates and accessors. `raise` takes a `condition` only. `guard` has its own typing rule (below) |
| Parameters | `make-parameter`, with one argument (no filter), gives a `parameter(τ)`; calling one with no arguments gives a `τ`, with an argument it is an error; in `(parameterize ([p v] …) body …)` each `p` is a `parameter(τ)` and its `v` a `τ`, and the result is the body's (D140) |

**Quote and quasiquote** (D127, D128). Numbers, strings, characters
and booleans have their own types, and a quote is typed like the data
it builds:

- `'sym : symbol` and `'() : list(α)`;
- a quoted proper list is a `list(τ)`: `'(+ - *) : list(symbol)`;
- any other quoted pair is a `pair`:
  `'((a . 1) (b . 2)) : list(pair(symbol, number))`;
- a quoted vector is a `vector(τ)`;
- elements of different types are an error. `'((a 1 2))` reads the same
  as `'((a . (1 2)))`, so it is a list with mixed elements: an
  association list whose values are lists is built with `pair`. The
  error is at the first element whose type differs from the ones
  before it (in `'((a 1 2))`, at the `1`).

Every quasiquote is a `datum`, with or without unquotes: `` `(a 1) ``.
`,x` takes a `datum`, `symbol`, `number`, `string`, `char`, `bool` or
`bytevector` (constraint `unquote`, below; D211), and `,@x` a list of one of them. `,x`
may also come after a dot, and then it takes one of them (an atom makes
an improper list, as in `` `(lambda (a . ,rest) …) ``) or a list of
one of them (`` `(a . ,xs) `` splices `xs`). `,@x` after a dot is an
error (Chez does not evaluate it): write `` `(a ,@xs) ``. To turn a symbol into a `datum`,
write `` `,x `` (a bytevector too: `` `(quote ,bv) `` is a constant),
and the empty list as a `datum` is `` `() ``: `'()` is
a `list(α)`, never a `datum`. A nested quasiquote and a quasiquoted
vector are errors.

`unquote` defaults to `datum`, so a helper like
``(define (gen-ref v) `(unbox ,v))`` takes a `datum`: a caller with a
symbol passes `` `,name ``. A free tail after a dot is a `datum` too:
``(define (f xs) `(a . ,xs))`` takes a `datum`, not a list, so a
helper that takes a list writes `` `(a ,@xs) ``. When `x` is also the element of an `opt`,
the default is `symbol` (`datum` and `bool` can be `#f`).

A `datum` is made for generated code, but some code must read
s-expressions: the checker's driver reads sources and the schema.
`(vhc std)` has checked readers for that (D129):
`datum-symbol : datum → opt(symbol)`, the same for `number`, `string`
and `char`, `datum-pair : datum → opt(pair(datum, datum))`,
`datum-vector : datum → opt(vector(datum))`,
`datum-annotation : datum → opt(annotation)`, and predicates for
`()`, `#t` and `#f`.

**Argument counts** (D89, D128). A primitive may have a homogeneous
rest type (`+ : number* → number`) or one signature per argument count
(`map` with one or two lists). Project functions get the same through
`case-lambda` (one inferred type per clause) and rest parameters (a
`list(τ)`).

- Rest types and per-count signatures belong to **names**, not to
  values. A `case-lambda`, or a `lambda` with a rest parameter, must be
  the value of a `define`, or of a `let`, `let*` or `letrec` binding
  (not of a named `let` or `let-values` binding, D133).
- In a call, the argument count picks the signature. With overlapping
  `case-lambda` clauses the first that fits is taken, as Scheme does.
  In `(apply f a … xs)`, a signature of `f` without a rest must take
  fewer arguments than the `a`s, so that only the rest signature can
  run.
- Used as a value (`(fold-left + 0 xs)`, `(sort < xs)`,
  `(for-each display xs)`), the name takes one signature (constraint
  `value-of`, below): the use's type says how many arguments it
  takes, and as in a call the first signature that takes that many
  is used, a rest one with its rest type repeated. Until the use's
  type is known the name waits; if it is never known, it is an
  error. `values`, `apply`, `error`, `raise`, `format` and `printf`
  are not values.
- `(apply f a … xs)`: `f` is a name with a rest type `τ… σ* → ρ`, there
  are at least as many `a`s as fixed parameters, they are checked like
  the arguments of a call, and `xs` is a `list(σ)`. For `format`,
  `printf` and `error`, `xs` is a list of any one type. Nothing else:
  no `apply` of a function without a rest type. `(apply values xs)` is
  an error too.
- A known limit: a project wrapper around `format` or `error` has a
  rest parameter, so its extra arguments have one type. Format the
  message at the caller, or declare the wrapper in `(vhc std)`.

**Deferred constraints** (D127, D128). Some rules depend on a type that
may be unknown when the checker reaches the expression. Each one is a
constraint with a short list of **alternatives**:

| Constraint | Where | Alternatives, in order |
|---|---|---|
| `test(α, β)` | A test of type `α`; where the test holds, the tested variable has type `β` | `α = β = bool`; `α = opt(β)` |
| `or-arg(α, γ)` | An argument of type `α`, not the last, of an `or` that is not in a test position; the last has type `γ` | `α = γ = bool`; `α = opt(γ)`; `α = γ = opt(δ)` with `δ` fresh |
| `unquote(α)` | `,x` with `x : α`; `,@x` with `x : list(α)` | `α` is `datum`, `symbol`, `number`, `string`, `char`, `bool`, `bytevector`; after a dot also `list(β)` with `β` one of those |
| `value-of(f, α)` | A name `f` with a rest type or several signatures, used as a value of type `α` | `α` is one of the signatures of `f` (a rest type stands for one signature per count); the use's argument count picks it, the first that fits, not unification (D150) |

They are solved as follows (natural in CHR):

- an alternative that can no longer unify is dropped, and so is one
  that would make an `opt` of a type that can be `#f` (below); types
  only get more precise, so it never comes back, and the order in which
  constraints are looked at does not matter;
- when one alternative is left, it is applied; when none is left, it is
  a type error. An alternative that makes an `opt` posts the side
  condition on its element, like any other place an `opt` arises;
- a constraint is never generalized. What is still open at the end of a
  top-level group is **defaulted**, in source order, to its first
  remaining alternative. `value-of` has no default: it is an error;
- a constraint that mentions a variable of the library's environment (a
  record field, a top-level variable that is not generalized) waits for
  the end of the library, and so does a constraint that shares a
  variable with one that waits, so the order of the definitions does
  not decide the type of a field.
- `value-of` is the exception to the first two: no alternative is
  dropped by unification. Once `α` is a function type, its argument
  count picks the first signature that takes that many, as in a call,
  and `α` is unified with it; a mismatch is a plain type error. Only
  `α` decides it, so only `α` meeting the environment makes it wait
  (D150).

So `(lambda (x) (if x 1 0))` takes a `bool`, by default, and
`(lambda (x) (if x (+ x 1) 0))` takes an `opt(number)`: where the test
holds `x` is a `number`, which rules out `bool`. A known limit: a
function that tests its argument and uses it at no particular type gets
`bool`. `(define (opt->list x) (if x (list x) '()))` is a
`bool → list(bool)`, and the error shows up at the caller. Helpers that
are generic in an `opt` belong in `(vhc std)`.

**Tests** (D127, D128). Two notions:

- a **test** has type `bool` or `opt(τ)` (constraint `test`);
- a **test position** is a place where a value is only tested, never
  returned: the test of `if`, `cond`, `when`, `unless`; the argument of
  `not` and of `assert`; every argument of `and` but the last; every
  argument of an `and` or `or` that is itself in a test position.

The tests are every expression in a test position, and the last
argument of every `and` (when the `and` fails, its value is `#f`).
Nothing else is a test. The arguments of an `or` outside a test
position have their own constraint, `or-arg`. `not` used as a value
has type `α → bool`, with a `test` on `α`.

**`opt(τ)`** (D127). Built and consumed as follows:

- `(some x) : τ → opt(τ)` is the identity and `none : opt(α)` is `#f`,
  both from `(vhc std)`: `(if found (some x) none)`;
- `τ` is never a type whose values can be `#f` (`bool`, `opt(…)`,
  `datum`, `any`): `#f` would be ambiguous, and `(some #f)` tests as
  missing. Wherever an `opt(τ)` arises (a `some`, a schema field, a
  primitive or project function with an `opt` in its type, each time
  its type is instantiated), the checker posts the side condition that
  `τ` is none of these, and fails when `τ` becomes one (D128). This is
  not about soundness (a variable is refined only where the test
  holds): it catches a real confusion, and it picks between
  alternatives. `(define (f x) (if x (some x) none))` is an
  `opt(β) → opt(β)`, because the `bool` alternative of its `test` is
  dropped. The condition is not kept in generalized types (D127), so an
  `opt` that stays inside a polymorphic function escapes it:
  `(define (f x d) (or (some x) d))` has type `α α → α`, and
  `(f #f #t)` goes unnoticed. Don't (STYLE.md);
- primitives that return one: `memq`, `memv`, `member`, `memp` (an
  `opt(list(α))`); `assq`, `assv`, `assoc`, `assp` (an
  `opt(pair(κ, ν))`); `find`; `string->number`; `getenv`. A table
  lookup that may miss is `(hashtable-lookup h k) : opt(ν)` from
  `(vhc std)`; `hashtable-ref` takes a default of type `ν`, and a value
  that can be `#f` is never stored in a table read with
  `hashtable-lookup`. Port reads return an EOF object, not `#f`.
  `(vhc std)` wraps the ones the compiler needs (D129):
  `get-char-opt`, `lookahead-char-opt`, `get-line-opt` and
  `get-u8-opt` return an `opt`, and `get-annotated-datum-opt` returns
  `values(opt(annotation), number)`. `read` cannot return an
  `opt(datum)`: its wrapper `get-datum/eof` comes with an end-of-file
  test, `eof-datum?`;
- `(and e₁ … eₙ)` has the type of `eₙ`, which is a test (`bool` or
  `opt(τ)`);
- `(or e₁ … eₙ)` in a test position only tests its arguments: each one
  is a test and the `or` is a `bool`, as in
  `(if (or flag (assq k xs)) …)`. Anywhere else it has the type of
  `eₙ`, say `γ`. Every earlier argument is, on its own (constraint
  `or-arg`), a `bool` when `γ` is `bool`, an `opt(γ)` (as
  `(or x default)`), or a `γ` when `γ` is an `opt` (as
  `(or (lookup a) (lookup b))`).

**Refinement** (D127, D147), as YCHR's guard evidence. A test refines
only **local variables**: an expression that is not a variable is still
a valid test, but nothing is refined (bind it first); a top-level name
is tested but never refined (it has one type for the whole library and
may be `set!` from any group). In a test:

- a variable `x : opt(τ)` is `τ` where the test holds (the `β` of
  `test(α, β)`);
- `(not t)` swaps where `t` holds and where it fails;
- `(and t₁ … tₙ)` refines what each `tᵢ` refines, where the whole test
  holds; inside the `and`, `tᵢ` already sees what `t₁ … tᵢ₋₁` refine;
- `(or t₁ … tₙ)` is the mirror: it refines what each `tᵢ` refines where
  the whole test fails, and inside the `or`, `tᵢ` sees `t₁ … tᵢ₋₁` as
  failed (`(or (not x) (p x))`).

An `and` or `or` used as a value refines its arguments the same way:
`(or (not x) (> x 0))` takes an `opt(number)`.

`if` refines the then arm where the test holds and the else arm where it
fails; `when` its body where the test holds, `unless` where it fails;
each clause of `cond` sees its test as holding and the tests of the
earlier clauses as failed. A variable that fails is `#f`, so its type
does not change: a fail side (an else arm, an `unless` body, the later
clauses of a `cond` or a `guard`) is refined only through `not`, `or`
and the earlier clauses. `[e => f]` in `cond` needs `e : opt(τ)` and
`f : τ → ρ`; it refines nothing on the fail side either. `(assert t)`
in a body refines the expressions that follow it in that body, where
`t` holds (D128; Chez never compiles `assert` out). A variable that is
`set!` anywhere is never refined. A test on a variable that is already
refined tests the refined type: `(if x (if x 1 2) 3)` is a `bool →
number`, and `(if x (if x (+ x 1) 0) 0)` is an error (the inner test
makes `x` an `opt(number)` where the outer test holds, and an `opt` of
an `opt` is not allowed).

**`guard`** (D127, D145). `(guard (c clause …) body …)`: `c` is a `condition`,
the clauses are typed as `cond`'s, and their results and the body's have
one type. Without `else`, an unmatched condition is raised again, so
`else` is not required here. `raise-continuable` and
`with-exception-handler` are not in the subset. Haskell exceptions
(§8.2) are raised by the runtime, which is not checked, and may not be
conditions: compiler code that runs Haskell code (REPL, Template
Haskell, M9) catches them through a runtime function, never with
`guard`, so a `guard` only ever sees conditions.

**`match`** (D127, D128). The syntax is:

```scheme
(match e
  [(core:app (core:var v) arg) …]   ; nested
  [(core:lit _) …]                  ; _ skips a field
  [(core:unit) …]                   ; nullary: always in parens
  [else …])                         ; catch-all, optional, last

(match xs
  [() …]                            ; the empty list
  [(cons (pair k v) rest) …])       ; a list of pairs
```

- A pattern is a constructor applied to sub-patterns, one per field in
  order (labels are not used), or `_`, or a variable. A nullary
  constructor is always written in parens, so a bare name is always a
  variable. A variable appears at most once in a pattern, and a
  variable with the name of a constructor in scope is an error: a
  forgotten pair of parens would match everything.
- The constructors are those of `chr_type`s, plus `()` and
  `(cons p q)` for a list and `(pair p q)` for a pair (D128). No
  literals, and no `(list p …)`: nest `cons`. The pattern of a clause
  is a constructor, never a bare variable or `_`: the catch-all is
  `else`.
- Typing: the subject and every pattern have one type, the subject's
  first, so a pattern that doesn't fit it is the error (`this pattern
  has type list(α), but shapes:shape was expected`). A constructor's
  field types come from its schema, a fresh instance per pattern; `()`
  and `cons` are lists, `pair` a pair; a variable is a plain local
  (tests refine it). The number of sub-patterns of `(C p …)` is
  checked against the schema, with `--no-types` too (D151). A `match`
  never tests `#f`: on an `opt(τ)` subject the first pattern is the
  mismatch (`this pattern has type list(α), but opt(symbol) was
  expected`). Test the `opt` first: `(if x (match x …) …)`.
- The checker computes exhaustiveness and redundancy over nested
  patterns (as ML compilers do). A missing case is an error that shows an
  example of the missing value; a clause that can never match is an
  error; so is an `else` when the clauses above it are already
  exhaustive. They are computed in Scheme, not in YCHR: a checked
  library, `(checker exhaust)`, that the driver calls after the typing
  session (D152). So they run only with types, never with
  `--no-types`, and a `match` with a type diag at one of its patterns
  (sub-patterns included) is not checked. The messages:
  `missing case: (core:app (core:ref _ _) _)` at the `match`,
  `this clause can never match: the clauses above cover it` at the
  clause, `else is never used: the clauses above cover every case` at
  the `else`.
- The macro expands into tests with the predicates `C?` and positional
  field access (YCHR's `term-arg`, or a faster accessor later; `null?`,
  `car` and `cdr` for lists and pairs); a value that matches no clause
  is a runtime error. Its result type is the type of the clauses, which
  have one type.

**`(vhc std)`.** A small library of names whose types the checker
declares and which it does not check itself: `pair`, `fst`, `snd`
(aliases of `cons`, `car`, `cdr`), `some`, `none`,
`some? : opt(α) → bool`, `hashtable-lookup`, the port-read wrappers,
the `datum` readers, `unsafe-cast` (the identity),
`lexical-error-position : condition → opt(number)` (where Chez's
reader found a syntax error) and `path->sfd : string → sfd` (a
source-file descriptor with checksum 0, for `get-annotated-datum-opt`).
Chez inlines the small ones. The list is in D129. The checker reads
each file in `#!r6rs` mode, like `compile-library`, so Chez-only
notation (`#n=`, `#!eof`, `1+`) is a read error there too.

**Scope:** the whole compiler (driver, parser, renamer, desugarer,
backend). The runtime (`vhc/runtime/`) is checked with `--no-types`
only: from Scheme's point of view lifted Haskell values are untyped (a
thunk or anything else), so it would be `any` almost everywhere.
`(vhc runtime prims)` (Chez internals, §8.8) and `(vhc runtime
exception)` (it uses `define-condition-type`, not in the subset) are
trusted libraries like `(vhc std)`: read for their header, never
checked, their exports typed by `checker/prims/vhc-runtime-prims.scm`
and `checker/prims/vhc-runtime-exception.scm`. The umbrella `(vhc
runtime)` is trusted too (D211): `checker/prims/vhc-runtime.scm`
types only the few names the tools use (`whnf` and the printer's
views for `vhc-run`, D218, D219).
`make check` lists them in the runtime run and the checker drops
them. The typed paths are
listed explicitly too, so a new typed dir must be added to the Makefile
(D191 (7) 14).

**When it runs:** a `make` target and a required CI check, never part
of the build. `make ci` runs `make check`, and the GitHub workflow
(`.github/workflows/ci.yml`, job `ci`) runs `make ci` on a push to
`master` and on every pull request (D153).

### 2.4 Benchmark suite

Three groups, reported separately (D44). All three groups are selected
(D181, D184, D186). Group B's candidates were in D177.

| Group | Content | Measures |
|---|---|---|
| **A. Small programs** | 30 nofib `spectral` and `real` programs (list in `bench/nofib/README.md`, D181), each running 1–10 s under `ghc -O1`, in its `slow` mode when that fits, else `norm`, within D178 (3) (`rewrite`'s arg is scaled); imported, not copied (D180) | R; S reported only, as the measure of fixed costs (§1.1) |
| **B. Real projects**, each with a run workload | One or more projects per category: (1) `Generic` + aeson application code; (2) a type-level web server (servant-server application); (3) a large monomorphic code base; (4) lens-heavy code; (5) a project made of many small modules; (6) aeson encode/decode on `Generic`-derived instances (S7); (7) effect-polymorphic code: an mtl-style application written against `Monad m` / `MonadState s m` constraints (S12); (8) stream-fusion code: a `vector`-heavy numeric program (S13) | S and R. The eight projects are in the rules below (D184) |
| **C. Compile-time regressions** | 21 cases from GHC 9.14.1's testsuite (`bench/c/`, D186), five kinds, compile only, the flags of `all.T` with an explicit optimisation level, copied with commit and licence | Compile time only, no target; S reported only, flagged `small` under 0.5 s |

Rules:

- Versions are pinned: one `index-state` for the whole suite
  (`2026-11-04T00:00:00Z`), a cabal freeze file per group B project,
  and the `allow-newer` lines listed per project. nofib is imported
  from the pinned clone in `deps/nofib`, not copied (D180). GHC testsuite
  files are copied into the repository with their commit and licence
  (no submodules). The suite lives in `bench/` (layout in
  `bench/README.md`); the human's reference runs are TSV files in
  `bench/results/` (D178).
- Group A is the 30 programs of `bench/nofib/` (`README.md` and
  `programs.tsv`: the list, each program's mode, args and packages;
  our patches and expected files are there too, D181). Each is
  built with `-hide-all-packages` and explicit `-package` flags, so
  GHC checks the list. nofib's RTS flags are dropped for both
  compilers. Five programs have a digest patch to make their output
  worth checking. The reference numbers are in
  `bench/results/2026-11-20/a.tsv`.
- Group B is the eight projects of `bench/b/` (`bench/b/README.md` has the
  conventions, each project's `SOURCE` the details; D184). Each is a cabal
  project, with its workload as the executable `<prog>`. Upstream code is
  imported from pinned tarballs and a YCHR commit, not copied (D183). The reference numbers are in
  `bench/results/2026-11-25/b.tsv`. Own code (what the
  compile time counts) is the upstream packages built in place, our
  packages and the workload; the rest comes prebuilt from the store.

  | Cat. | Project | Upstream (own code) | Ours |
  |---|---|---|---|
  | 1 | `b-generic-aeson` | telegram-bot-api 7.4.5 | workload |
  | 2 | `b-servant` | servant-server 0.20.3.0 | `api/`: 44 endpoints, 396 lines; workload |
  | 3 | `b-monomorphic` | YCHR's library, commit `7670ffa2` (~40k lines) | workload |
  | 4 | `b-lens` | diagrams-lib 1.6, diagrams-svg 1.5.1 | workload |
  | 5 | `b-modules` | Cabal-syntax 3.16.1.0, Cabal 3.16.1.0 | workload; inputs: 187 `.cabal` files from tarballs |
  | 6 | `b-aeson-generic` | none (aeson 2.3.2.0 from the store; its JSON files as inputs) | `types/`: 26 `Generic` types, 461 lines; workload |
  | 7 | `b-mtl` | megaparsec 9.7.1 | `lang/`: a Mini grammar, 538 lines, run at two stacks; workload |
  | 8 | `b-vector` | vector 0.13.2.0's benchlib: 10 Algo kernels and ParenTree, 275 lines | `gen/`: inputs; workload |

  Facts for H9, H11, S7 and S13 (sandbox, relative only (D117), one run, `SOURCE` has more).
  H11: at `-O1` vector's rules fire in our modules (in 8 of the 10
  kernel modules), but the fused loops still allocate per element
  (Core of Rootfix and ListRank: no `Step`, boxed loop state): with
  `-fno-enable-rewrite-rules` the run allocates 70.2 GB against 49.1 GB (1.43x) and takes 1.39x as long; `-O1 -fspec-constr`
  (the same as `-O2`) gives 5.3 GB. With rules, per element: spectral 16 to 0 bytes,
  quickhull 7x less. The one loss is tridiag (400 against 160 bytes,
  24 at `-O2`). So `ghc -O1` itself keeps that allocation
  per element: the bar is rules plus GHC's `-O1` simplifier. Whether the
  simplifier-lite needs case-of-case to reach it is S13's question. S7: our `Generic` code is only ~2% of the run
  time (perf); the rest is aeson's `Value` parser, `Scientific`, `Integer` and
  GC, so the program measures realistic aeson use, not `from`/`to`.
  H9: `b-mtl` with the specialised grammar is 4.0x faster than with
  `-fno-specialise` (17.2 s against 4.3 s).
- Group C is the 21 cases of `bench/c/` (`README.md` has the list, the
  flag rules and the all.T flags; each `SOURCE` the all.T entry and the
  details; D186).
  Large records: `largerecord`, `t13253`, `recordupdperf`. Deriving:
  `t5642`, `t13056`, `t9630`, `manyconstructors`. Large modules:
  `t14683`, `t9233`, `t13379`, `t15164`, `manyalternatives`. Deep
  type-level: `t9872d`, `t12227`, `t18140`, `t18223`, `t5321fun`,
  `t5321fd`, `t5030`, `coopt_singletons`. Many modules:
  `multilayermodules`. Each is built with `--make <root> -no-link`
  and only the compile time is measured. The reference numbers are in
  `bench/results/2026-11-25/c.tsv`. Group C
  never counts in the target.
- Output is deterministic and identical to GHC's, checked on every run:
  stdout bytes and exit code; stderr must be empty unless the program
  has an expected stderr (D178).
- The target (§1.1) uses S over group B and R over groups A and B
  (the mean of the two groups' means, D117), with R ≤ 5 per program;
  group C never counts.
- Step 0 (§2.2) was re-run on the whole suite in the preparation step
  (P, §4) to set the phase budgets (D189).
- Group B projects must **run on one capability**: `-threaded` comes
  after F (M12, D77). Workloads are single-threaded, on the non-threaded
  runtime, with no sockets: a server is driven in process, through its
  WAI `Application`, so a warp-based server qualifies.
- Until M7, Template Haskell is no obstacle: the trunk runs Core
  exported by GHC after splices are expanded, so TH-using projects are
  measured for R as soon as the trunk runs them (M3 on). Compiling them with our own frontend
  (S, from M7) needs M9.

## 3. Architecture

```
                      ┌──────────────── frontend ────────────────┐
 .hs ──▶ Parser ──▶ Rename ──▶ Typecheck ──▶ Desugar ──▶ Core
        (Scheme)   (Scheme)   (YCHR)         (Scheme)     │
                                                          │   ◀── GHC exporter plugin:
                                                          │       desugared Core from GHC
                      ┌──────────────── backend (Scheme) ┴───────────────┐
                      Core ──▶ Simplifier-lite ──▶ Lowering ──▶ IR
                           ──▶ Strictness / W/W / cheap eagerness ──▶ IR
                           ──▶ Codegen ──▶ Scheme code (s-expression) ──▶ Chez object
                      └──────────────────────────────────────────────────┘
                                                           + runtime (Scheme)
```

Components:

| Component | Language | Contract in | Contract out |
|---|---|---|---|
| Driver (module graph, sessions, caching, CLI) | Scheme | sources, interfaces | interfaces, objects |
| Parser | Scheme | `.hs` text | AST |
| Renamer, dependency analysis | Scheme | AST | renamed AST, binding groups |
| Typechecker | YCHR (plain Scheme if F decides so) | renamed binding groups | elaborated AST + evidence, frontend interface |
| Desugarer | Scheme | elaborated AST + evidence | Core |
| GHC exporter plugin (developer tool) | Haskell (GHC plugin) | GHC's desugared Core and interfaces | Core; frontend interfaces of `base` (M7) |
| Backend phases | Scheme | Core | Chez object, backend interface |
| Runtime | Scheme | — | primops, RTS services, scheduler |

**One data representation.** Scheme and YCHR share the same data: YCHR atoms are Scheme symbols, strings are Scheme strings, numbers are Scheme numbers, CHR lists are Scheme pairs (§12, requirement 1, implemented), other compound terms are flat records, and values of `chr_type`s are built and read from Scheme through a generated library of constructors, predicates and accessors (§12, requirement 2, implemented). The AST is therefore built by the Scheme parser and renamer, read by the typechecker, and read again by the Scheme desugarer, with no change of representation. **Every `chr_type` value that crosses into Scheme is ground** (D80): the parser and renamer build ground terms, and the typechecker resolves its logical variables before returning its output (§10.3, §10.5), so Scheme code never sees a variable and the Scheme-checker types fields by their schema types. The Scheme phases therefore use the **ground variant** of the generated libraries, whose accessors and predicates do not dereference (§12, requirement 9, D81). The backend, being Scheme, builds the generated code as s-expressions directly and hands it to Chez's `compile`, without printing or re-reading it.

## 4. Milestones

There is one path to the product: the Scheme-checker (**M0**) and the
preparation step (**P**, in parallel), the
backend and runtime (the trunk, **M1–M6**), then our own frontend and the
Chez-only product (**M7–M11**), `-threaded` (**M12**), tooling (**M13**),
and whole-program compilation (**M14**), after an end-to-end `-O1` (D73, D77).
The feasibility checkpoint **F** between them is a decision point, not
a milestone.
A GHC-as-frontend product was considered and **parked** (D32,
Appendix A): building both is not reasonable, and the motivations below
are only served by the Chez path.

```
M0        Scheme-checker (§2.3)
P         Preparation, in parallel with M0 and M1: benchmark suite, step 0, Chez pin
M1 … M6   Trunk: backend and runtime, driven by Core exported from GHC
            ║ in parallel from the start: frontend spike (§13, S1)
F         Feasibility checkpoint (go/no-go on the target, YCHR vs Scheme typechecker)
M7        Own frontend: parse → rename → typecheck → desugar → Core
M8        First Chez-only product: driver, packages, cabal; base built from GHC Core
M9        In-process evaluation: REPL and Template Haskell
M10       base compiled by our frontend
M11       Live reloading (-O0 -flive)
M12       -threaded: N capabilities; cabal-install compiled by VHC
M13       Tooling: HIE files
M14       Whole-program compilation (-whole-program, §9.3)
```

### M0 — Scheme-checker

The Scheme-checker (§2.3), written before the compiler code it checks.
Done when it checks its own Scheme driver and a representative sample of
compiler-style code (`match` on AST types, quasiquoted `datum`, `opt(τ)`,
mutation). It is a required CI check from M1 on. It also gives early
data on YCHR's performance on an HM workload (H5).

**Done** (2026-11-17). What was
delivered, and where:

- the checker itself: the closed subset, scope and library order
  (D127 to D135), the types (D136 to D150), `match` typing and
  exhaustiveness (D151, D152), the driver with `--no-types`,
  `--max-type-errors` and `--stats` (D135, D139, D153, D154);
- the signature tables of Chez, `(vhc std)` and YCHR's libraries (D137,
  D138, D129), in `checker/prims/`;
- `bin/vhc-check`, `make check`, `make ci`, the GitHub workflow
  (`.github/workflows/ci.yml`), `make bench-check` (D153, D155);
- the sample compiler, `tests/sample/` (its README lists where each rule
  of §2.3 is used);
- the fail corpus, `tests/checker/` (its README has a table from each
  diag code and each rule of §2.3 to a fixture);
- the user guide, `docs/checker.md`.

The "done when" items:

- *It checks its own Scheme driver.* `make check` types `checker/`
  (the driver and every phase) and `tests/sample/` with no diags (`vhc/`
  holds only trusted files today), and
  `tests/unit/self-typing.ss` fails if any of its libraries has a diag
  or is not typed, or if fewer than 250 `match` forms are checked.
- *It checks a representative sample of compiler-style code.*
  `tests/sample/` (about 990 lines: reader, renamer, code generator,
  driver; `match` on AST types, quasiquoted `datum`, `opt(τ)`,
  mutation) is typed clean by the same `make check`. The fail corpus
  shows that the checker rejects the mistakes each rule is for.
- *It is a required CI check.* `make ci` runs it, and the workflow runs
  `make ci` on a push to `master` and on every pull request (D153).
  This is earlier than "from M1 on". The workflow has not run on GitHub
  yet: the first push tests it. The job `ci` is not marked as a required
  check on GitHub yet: the human does that once it is green (D153).
- *Early data on H5.* D155, on the reference machine: on the checked
  set the typed checker takes 0.89 times Chez's compile time of the
  same files and 0.053 s per 1000 lines (Chez 10.3.0, 7.8k lines); P
  measured it again on Chez 10.4.1 (D182): 0.66 times and 0.038 s per
  1000 lines on 13.6k lines. So H5's threshold is met; the
  time is linear with the size of a library, except one group of 2500
  defines that share a type variable. The YCHR store fix this needed
  is in YCHR (`docs/ychr-store-index.md`).

### P — Preparation

Not a milestone (D83): it needs only GHC, so it runs in parallel with
M0 and M1 and must be finished before M2 (D156: M1 has no runtime and
no compile-time target, and its Scheme code needs nothing beyond Chez
10.3.0).

- select group A's programs and group B's projects (§2.4; group B must
  run on one capability), pin their versions, and build the suite in
  `bench/`;
- run step 0 (§2.2) on the suite and derive every phase's time budget;
- pin the Chez version (§8.8; done: 10.4.1, D179) and redo this
  document's Chez measurements on it, with a profile of the
  threaded-compile measurement of §10.7 to find why it scales poorly
  (D119).

The plan's choices are D177 (Chez version, group candidates,
dependencies) and D178 (protocol details).

Done when the suite builds and runs under GHC with its outputs
recorded (they are the reference for every later run), and the phase
budgets and the Chez version are written in this document.

**Done** (2026-11-26). What was delivered, and where:

- the suite, in `bench/`: group A (`bench/nofib/`), group B
  (`bench/b/`), group C (`bench/c/`) and the smoke set (`bench/smoke/`),
  with the runner behind `make bench-*` (D181, D184, D186).
  `bench/README.md` is the guide; there is no `docs/bench.md`. Group B
  runs on one capability (D178 (13));
- the pins: nofib's commit, `bench/nofib/commit` (D180); the index-state,
  the freezes and YCHR's commit (D183, D184); the GHC testsuite commit
  of group C (D186 (1));
- the recorded runs, in `bench/results/` (its README says how to read
  them): `2026-11-20/` (group A) and `2026-11-25/` (groups B and C, and
  step 0 on A, B and C in `step0/`), each with its `MACHINE.md`. The
  runs of 2026-11-26 are filed under `2026-11-25/` too (D189 (1));
- step 0 and the budgets: the `bench-step0` verb and its method (D187),
  §2.2 "Phase budgets" (D188), cabal's cost out of S (D190), and the
  reference run that sets the values (D189);
- the Chez pin: `tools/chez-version` (10.4.1) and the tools around it
  (D179);
- the Chez measurements redone on 10.4.1: `spikes/chez-pin/` (scripts,
  `reference.tsv`, its README), D182.

The profile of the threaded compile (§10.7) found the cause of its poor
scaling: the stop-the-world collections of one shared nursery (D182 (1);
answers D119).

The "done when" items:

- *The suite builds and runs under GHC with its outputs recorded.* The
  30 programs of group A and the 8 projects of group B build and run
  under GHC 9.14.1 with their outputs checked. The 21 cases of group C
  only build (compile only, D186 (3)). The times are in
  `bench/results/2026-11-20/` and `bench/results/2026-11-25/`. Expected
  outputs: `bench/nofib/expected.tsv` (sums of nofib's files, equal to
  GHC's output) plus our own files for 5 programs in
  `bench/nofib/expected/` (D181 (2)); group B in
  `bench/b/<proj>/expected/`; group C has none.
- *The phase budgets are written in this document.* §2.2 "Phase
  budgets" gives the rule and, as examples, the reference values; the
  rule is D188 and the run is D189.
- *The Chez version is written in this document.* 10.4.1 (§8.8, D179).

### Trunk (M1–M6)

| | Content | Done when |
|---|---|---|
| M1 | Core format (§6, §6.1), GHC exporter plugin, boot-package export (below, D105), Core reader and printer, Core Lint level 1 | Every module of `ghc-internal` (but the virtual `GHC.Internal.Prim`, D173) and `base` (and the `ghc-prim` shell, D92) is exported, read, **printed back to identical text**, and passes Lint level 1 |
| M2 | Lower IR, codegen, minimal runtime (thunks, application, data), and the **primops the primitive modules use** (arithmetic, comparison, `Addr#` access, `seq`-like magic ids; D116); per-module compilation with a minimal backend interface (arity, data representation, tag tables) | `NoImplicitPrelude` test programs over the **primitive modules** of `ghc-internal` run (§5.1, D92) |
| M3 | Primops, RTS functions in Scheme, `base` overlay, sequential IO; the single-threaded subset `base`'s IO needs: `MVar` without blocking (`Handle`s are behind `MVar`s), synchronous exceptions and the mask state (`catch#`, `mask`); **what `runMainIO` and `Handle`s touch before and after `main`** (D116): the main thread's `ThreadId` (`myThreadId`), `Weak#` creation with finalizers recorded but not yet run by the collector (`mkWeakThreadId`, `addMVarFinalizer` on `Handle`s), `stg_sig_install` recording its handler without delivering signals, and the exit sequence that calls `flushStdHandles`; static forms and the static pointer table (§7.3, D124); the **trunk tooling** (below) | `base` (three packages) is built by the trunk tooling; simple programs run |
| M4 | Green-thread scheduler, blocking `MVar`, asynchronous exceptions, STM, `waitRead#`/`waitWrite#`/`delay#` with timers and `poll`, signals (§8.7), delimited continuations (`prompt#`, `control0#`, §8.6), detection of unreachable blocked threads and deadlock (`BlockedIndefinitelyOnMVar`/`OnSTM`), `Weak#` finalizers (§8.6, D103, D107, D108), the stack limit (`-K`, §8.5, D125), `-C` and `--install-signal-handlers` (D264), the allocation limit (D265), `safe` calls, `wrapper`/`dynamic` imports and `foreign export ccall` (§8.7, D266); plan D262 | Concurrency tests and the delimited-continuation tests from GHC's testsuite, vendored in `tests/run/ghc/` (D269), pass |
| M5 | Strictness analysis, cheap eagerness, simplifier-lite with specialization (§7.2), `RULES`, selector thunks, Core Lint level 2 (§6); the backend interface gains unfoldings, rules, strictness signatures and inline pragmas | Group A of the benchmark suite (§2.4) within the runtime target; **every group B project builds, runs and gives GHC's output on the trunk**, with its R measured and reported (no requirement on its value: that is F's judgment) |
| M6 | Recompilation avoidance for the **backend half** (§9.2, D82): per-declaration fingerprints of the backend interface, recording what the backend used, the trunk driver's rebuild decisions, with the hash of a module's exported Core as its own input | Editing a function's body without changing its arity, signatures or exported unfolding does not re-run the backend for dependents; changing one of them re-runs exactly the modules that used it; an edit that adds or removes a specialization re-runs only the dependents that call the specialized function (D98) |

The trunk is driven by the GHC exporter plugin, a developer and testing
tool, never a user requirement. The plugin exports **desugared Core**:
it registers its pass first in GHC's Core pipeline, so that the backend
sees what our own frontend will produce, not Core already optimized by
GHC. **Optimized Core is never exported**, not even for comparisons
(D41): supporting it would mean a second input path (Core-level
worker/wrapper, `LitRubbish`, CBV marks, join points everywhere) used
by nothing else. The few join points that GHC's desugarer itself
creates are demoted to ordinary bindings by the plugin (§7.3, D91).

**Export flags** (D69). GHC's desugared Core depends on its
optimization level (GHC 9.14.1): `-fenable-rewrite-rules` (on at `-O1`)
desugars list comprehensions and explicit lists into `build`/`foldr`
form, `-fignore-interface-pragmas` (on at `-O0`) forces Wadler-style list
comprehensions, `-fspecialise` (on at `-O1`) keeps `SPECIALISE` pragmas
for imported functions. `-fignore-asserts` (on at `-O1`) defines
`__GLASGOW_HASKELL_ASSERTS_IGNORED__` for CPP. Without it, `assert` is
desugared to `assertError`; with it, `assert` stays
(`GHC.Internal.Base.assert`, the identity). The plugin therefore runs
GHC at the level of the VHC mode under test (`ghc -O0`, `-O1` or
`-O2`; GHC's own pipeline still runs after the export, at developer
cost only).

**The level is per module** (D113), as in GHC: an `OPTIONS_GHC` pragma
changes it for one module, and `ghc-internal` relies on this (the
generated `GHC.Internal.PrimopWrappers` is `-O0
-fno-do-eta-reduction`, `GHC.Internal.StaticPtr.Internal` sets
`-fomit-interface-pragmas`, two modules set `-O2`). So:

- the exported Core's header records the module's **effective flags**:
  its optimization level after its pragmas, and the individual flags
  that §1.2 honours (D96);
- **the backend compiles each module at the level of its header**: a
  module with `OPTIONS_GHC -O0` in an `-O1` build gets no
  simplifier-lite and uses no interface unfoldings, as in GHC. In the
  product, the driver computes the same per-module flags from the
  pragmas;
- there is no mismatch to reject: the level is never given twice.

The shipped `base` is exported and built at `-O2` (D41), except the
modules whose pragmas say otherwise.

**Boot-package export** (D105), a developer tool, part of M1. Each
package is built with Cabal's `Setup` (`configure`, `build`,
`register`) by `tools/boot-export.sh` (D173). They still are not
ordinary Cabal projects: `ghc-internal` needs configure-generated
headers and generated modules, it must be compiled as the wired-in
unit `ghc-internal`, and the plugin itself depends on the *installed*
`ghc-internal`, so an ordinary `-fplugin` would clash with the unit
being compiled. The step therefore:

1. takes the sources from the **official GHC 9.14.1 source release**,
   which contains the files that GHC's `./boot` generates and the Git
   tree lacks (`HsBaseConfig.h.in`, …), and produces what the release
   does not contain (D110):
   - two autogenerated modules: the step builds GHC's `genprimopcode`
     and runs it on the preprocessed `primops.txt.pp`, giving
     `GHC.Internal.PrimopWrappers` (`--make-haskell-wrappers`) and
     `GHC.Internal.Prim` (`--make-haskell-source`, compiled but not
     exported, D173);
   - `fs.c` and `fs.h`, copied in from `utils/fs`, as GHC's top-level
     `configure` does;
   - the outputs of `ghc-internal`'s own `configure` (the package is
     `build-type: Configure`), which are per platform, so they are this
     machine's (§5.4; the tooling targets x86_64-linux, D173);
2. compiles each package with the installed GHC 9.14.1 and registers
   it under the installed GHC's unit id (`ghc-pkg field PKG id`,
   Setup's `--ipid`), in a package DB of its own that holds `rts` and
   the packages built before it. `ghc-internal` is compiled as
   `ghc-internal` by its own `.cabal` (`-this-unit-id ghc-internal`).
   `base` and `ghc-prim` keep the hashed ids, so the boot Core's names
   are the names user Core refers to (D173). `ghc-internal` builds
   with `-f bignum-native` (D30; the other packages have no such
   flag). The order is the dependency order (`ghc-internal`, the
   `ghc-prim` shell, `base`; in M8 the rest of the global package
   database, D63);
3. loads the exporter plugin with **`-fplugin-library`**, which takes a
   shared library directly and needs no unit resolution, with
   `-fplugin-trustworthy` and the options
   `[$(BOOT_DIR)/core, "externals", "keep-going"]`. The Core goes to
   `$(BOOT_DIR)/core/<unitString>/` (D173, D174). The plugin also
   strips imported unfoldings before GHC's desugarer runs (D233), so
   the boot `.o` and `.hi` are not GHC's usual ones (less inlining, a
   worse loop breaker for some `$fFoo`/`$cop`). VHC never uses the
   `.o`. The next package's export reads the `.hi`, and strips its
   unfoldings anyway;
4. keeps the exported Core and, for now, Cabal's build dirs. Keeping
   only the interfaces the next package needs is the goal (D173).
   `make boot-prune` (`tools/boot-prune.sh`, D253) removes what no
   tool reads: the source tree's contents, when the tarball is kept,
   and the objects in `dist/*/build` that verify doesn't check.
   `make extid-sweep` then checks the store: every `vanilla` and
   `classop` extid names a top-level binder of its defining module's
   Core (it skips `GHC.Internal.Prim` and `nospec`; D233).

THC does the same for 9.14.1 and is the prior art
(`src/compiler/interface/Main.hs`, `src/driver/THC/Driver/GhcProxy.hs`).
Rejected: building GHC with Hadrian and the plugin in its settings (a
full GHC build per export, and Hadrian compiles the libraries with the
stage-1 compiler, which is not set up to load plugins).

**M1 done** (2026-11-19). What was delivered, and where:

- the Core format and its tooling (§6.1, D158 to D175), with the
  schema `vhc/chr/core.chr`;
- the exporter plugin, `plugin/` (`make plugin`), with its style guide
  `docs/haskell-style.md`;
- the Core reader, printer, pretty printer and Lint 1, in `vhc/core/`,
  and their command line `bin/vhc-core` (`check`, `lint`, `print`);
- the boot export: `tools/boot-source.sh`, `tools/boot-export.sh`,
  `tools/boot-lib.sh` and `tools/boot-check.ss`, run by `make
  boot-source`, `make boot-export` and `make boot-check` (D173, D174);
- the fixtures, `tests/core/` (its README maps each format feature and
  each Lint 1 rule to a fixture), run by `tests/unit/`;
- CI: `make ci` builds and tests the plugin too, with GHC 9.14.1 from
  ghcup. It never runs the boot export (D162);
- the user guide, `docs/core.md`.

The "done when" items. The evidence is the branch's boot run
(2026-11-19, sandbox):

- *Every module is exported.* `make boot-export` writes 508 `.vcore`
  files: 266 of `ghc-internal` (all but the virtual
  `GHC.Internal.Prim`, D173), 241 of `base` and 1 of the `ghc-prim`
  shell, and no `.error` file. The first full run had one plugin
  error, `unsafeCoerce#`; D175 fixed it.
- *Read and printed back to identical text.* `make boot-check` reads
  each file, prints it and compares: all 508 are byte-identical. The
  fixtures' goldens get the same check in `make test`.
- *Passes Lint level 1.* The same run lints every file: 0 diags, 0
  errors, `boot-check: status 0`. `tests/core/lint/` has a fail
  fixture for each Lint 1 rule that can have one.
- `make ci` (build, plugin, test, check) is green.

The numbers are in D176: sandbox numbers, relative only
(D117), and the human's reference run, made on master after
the merge. Step P is not done (done since 2026-11-26, §4 P): M1 did not need it, and it
must finish before M2 (D156). What M1 leaves open is in §14, each item
closed, carried to a named milestone, or open with no milestone
(checker work).

**M2 done** (2026-12-02). What was delivered, and where:

- the Lower IR and backend interface schemas `vhc/chr/ir.chr`,
  `vhc/chr/iface.chr`, `vhc/chr/lower.chr` and `vhc/chr/ir_lint.chr`
  (D192, D194);
- the primop table: `tools/gen-primops.ss` writes
  `vhc/backend/primop-table.sls`, run by `make gen-primops` (D193);
- the runtime, `vhc/runtime/` and the umbrella `vhc/runtime.sls`,
  with its guide `docs/runtime.md` (D197 to D202);
- lowering, join points and IR lint: `vhc/backend/lower.sls`,
  `lower-env.sls`, `join-points.sls` and `ir-lint.sls` (D203 to
  D209);
- codegen, `vhc/backend/codegen.sls` (D211 to D215);
- interfaces and the driver: `vhc/backend/iface.sls`, `ir-iface.sls`,
  `core-iface.sls`, `imports.sls`, `cross-check.sls`, `order.sls` and
  `main.sls` (D210, D216, D217);
- the phase timers (§2.2, `--timings`);
- the command lines `bin/vhc-backend` and `bin/vhc-run` (the loader
  and printer: `vhc/backend/load.sls`, `run.sls`, `show.sls`,
  `show-lit.sls`; D218, D219), with the shared launcher
  `bin/launch.ss` and `(vhc cli)`;
- `tools/run-check.ss`, run by `make run-check` (D220);
- the fixtures, `tests/lower/`, `tests/codegen/`, `tests/run/core/`,
  `tests/run/hs/` and `tests/run/oracle/` (the first four have a
  README that maps each feature to a fixture), and
  `tools/vcore-build.ss`, run by `make gen-vcore-fixtures`;
- the guide `docs/backend.md`;
- the spikes `spikes/m2-bench/` (the shared harness),
  `spikes/s2-dispatch/`, `spikes/s3-int64/` and `spikes/s6-compile/`
  (D221 to D224);
- the check of `vhc/runtime/` (§2.3, §14 item 5).

The "done when" items. The evidence is a run on master cb4fa72
(2026-12-02, sandbox):

- *NoImplicitPrelude programs over the primitive modules run.* `make
  run-check` compiles the 11 primitive modules in one `vhc-backend
  compile` run (11 rows `compiled`, `ok`) and loads them with
  `vhc-run`. The 6 programs of `tests/run/hs/` (Arith, Classy,
  Derive, Lists, Magic, Tags), exported at `-O0` and at `-O1
  -fno-enable-rewrite-rules` (D220, §14 items 29 and 30), give their
  `.expected` output: 12 rows `ok`, `run-check: status 0`. CPU ms for
  the 11: read 2903, lower 559, codegen 365, Chez 5338, iface 33,
  driver 2; peak RSS 2530 MB. `Debug` is compiled and loaded, but its
  C call is not run (D116). Also at Chez level 2, by hand
  (M2/S05.T05).
- *Per-module compilation with a minimal backend interface.* Each
  module gets a `.so` and a `.vbi` (version 2, with a runtime hash);
  imports are found by `--iface-dir`, and the cross-check of the
  externals is on (D216; §14 item 25 for the boot store).
- *The primops the primitive modules use.* The runtime's primop
  families, checked against GHC 9.14.1 by the oracle tests (D201).
- *`make ci` covers hand-written Core end to end:* `tests/run/core/`
  at levels 3 and 2. `make ci` is green: 25923 tests, plus 5354 in
  the portable run.

The numbers are in D224 (the human's reference run, 2026-12-02;
relative only, D117). `vhc-backend` compiles the 11 primitive modules
in one process in 8.9 s CPU (9.2–9.9 s over four sandbox runs; the
spread is likely the machine), at 2.49 GiB RSS. Chez 58%, the Core
read 31%, lower 6%, codegen 4%. Classes is 71% of it (read 2.6 s,
Chez 3.2 s; 2.03 GiB RSS alone). The 11 `.so` files are 27.3 MiB and
load in 0.15 s. §14 items 10 and 22 track the read's cost. The
spikes: D221 (S2: dispatch, eval/apply and linkage kept; imported
paps and own alias tops changed), D222 (S3: exact `Int` and
`flsingle` kept), D223 (S6: `cp0` and the trip at Chez's defaults).

M2-only limits, where each is written, and its milestone where one
is set:

- the "unsupported in M2" diags (§7.3; D191 (7) 6 as amended by
  D205, D192 (3), D210): string `alit`, SIMD, cons of a type whose
  kind gives no rep, `unsafeCoerce#` across reps;
- the `&haskell-exception` placeholders (§8.2, D191 (7) 5): M3;
- catchable panics, and `safe` calls run as `unsafe` (§8.7, §11):
  M3 and M4;
- no placeholders for static data in cycles (§9.1, D218);
- the gaps of `vhc-run`'s printer and loader (D219, §14 items 40 and
  41);
- §14 items 29 and 30: M3.

What M2 leaves open is in §14, each item closed, carried to a named
milestone, or open with no milestone (checker work). Carried to M3:
items 1, 10, 22, 25, 26, 27, 28, 29, 30, 32, 33, 35, 36, 38, 40 and
41, and §13 S2's group A part.

**M3 done** (2026-12-12). What was delivered, and where:

- the runtime libraries in `vhc/runtime/`, new or extended:
  `thread.sls`, `control.sls`, `mvar.sls`, `stm.sls`, `weak.sls`,
  `stable.sls`, `spt.sls`, `mutvar.sls`, `primops-addr.sls`,
  `primops-bytearray.sls`, `primops-array.sls`, `primops-misc.sls`,
  `ffi.sls` (the `rts:` dispatch, D240; `errno`, D245), `rts.sls`,
  `entry.sls`, `rtsflags.sls` and `stats.sls`; the
  platform table `(vhc runtime platform)`, written by
  `tools/rts-platform.sh`; the C seed `vhc/runtime/c/` and
  `tools/native-lib.sh` (D231, D234 to D236, D240, D241, D243 to
  D246, D254);
- in the backend: `capi.sls` (D239), `statics.sls` (static forms,
  D238, D244), `roots.sls`, `program.sls` and `link.sls` (D247,
  D248); rep-polymorphic results (D237), `dataToTag#` at a type
  variable (D229, D240), label literals (D242: `rep.sls`,
  `codegen.sls`),
  argument reps (D255) and vfasl module objects (D257);
- `bin/vhc-link` and `vhc-run --main` (D247, D248);
- the overlay mechanism: `overlay/`, `tools/overlay-export.sh` and
  `tests/overlay/`; no module has an overlay yet (§5.3);
- the plugin's strip of imported unfoldings (D233),
  `tools/extid-sweep.ss` and `tools/boot-prune.sh` (D253);
- the trunk tooling (below): `tools/trunk-build.ss`,
  `tools/trunk-check.ss`, `tools/trunk-hc.sh`, `tools/trunk-lib.sh`,
  `tools/trunk-native.ss` and `tools/trunk-cabal.sh`, with `(tests
  trunk)` and `(tests run-main)` (D249 to D251);
- the fixtures `tests/run/main/` (28 programs, checked against GHC
  9.14.1 by `tests/unit/run-main-ghc.ss`), `tests/run/cabal/hello/`
  and `tests/trunk-build/`;
- the spikes `spikes/s2-trunk/`, `spikes/h10-startup/`,
  `spikes/s05-errno/`, `spikes/s6-compile/m3-expand.sh` and
  `spikes/s07-reference.sh` (D245, D256 to D261);
- the guides: `docs/runtime.md`, `docs/backend.md` ("vhc-run
  --main", "trunk-build", "trunk-check", "trunk-hc", "trunk-cabal",
  "The boot store"),
  `overlay/README.md` and `tests/run/main/README.md`.

The "done when" items. The evidence is a run on master 3c41d3d
(2026-12-12, sandbox), and the human's run of the same day after the
store's re-export and prune (§14 item 27, D253 (6)): `boot-check`,
`trunk-build`, `trunk-check` (56 of 56) and `run-check`, all status
0.

- *`base` (three packages) is built by the trunk tooling.* `make
  trunk-build` into an empty `TRUNK_OBJ`: 3 packages compiled, 508
  of 508 modules `ok`, `trunk-build: status 0`, in 54.3 s wall with
  a 2.43 GiB peak. It writes the seed `libvhcrts.so`,
  `libvhc-ghc-internal.so` and `libvhc-base-4.22.0.0-2cc2.so`
  (`ghc-prim` has no C). A second run does nothing: 0 compiled, 3
  reused.
- *Simple programs run.* `make trunk-check` links the 28 programs of
  `tests/run/main` at `-O0` and at `-O1` (rules on: §14 items 29 and
  30) against those objects and runs them: 56 of 56 `ok`,
  `trunk-check: status 0`. Their expected files are GHC 9.14.1's
  output, byte for byte (`run-main-ghc.ss`).
- `make ci` is green: 35205 tests, plus 11189 in the portable run.
  M2's done-when still holds: `run-check: status 0`. `make
  extid-sweep`: 0 bad of 11832 references in 508 modules.

The numbers (sandbox numbers are relative only, D117):

- D261: `trunk-build` costs about 54 s wall and a 2.5 GB peak, mostly
  Chez's compile of `ghc-internal`; `trunk-check` is mostly the link
  of each program.
- D257 (H10): Hello starts in 0.27 s and every program measured in
  under 0.5 s, with vfasl module objects; D117's compiler ratio is
  0.80 against its 2 (reference 0.82): not met; carried (§14 item 1:
  finer dead code elimination in M5, the trial load and the check in
  M8).
- D256 (S2): group A's R on the trunk is 9.38 in the sandbox and 9.43
  on the reference machine, every program over 5; R is M5's.
- D252: the Core read is 21.8-23.4% of `trunk-build`'s compile CPU
  (18.5% in D261), under the 25% rule, so Core stays text (§14 items
  10 and 22).
- D258, D259, D260: the runtime level and the Int fast path (items 33
  and 36), `apply-fn` past `apply4` (item 35) and `case` dispatch on
  big types (item 32) are measured on group A, and `%rtd` at expand
  time (item 38) on the store's heaviest modules
  (`spikes/s6-compile/m3-expand.sh`, D259); all are carried to M5.

M3-only limits, where each is written, and its end:

- one thread, finalizers run only by `finalizeWeak#`, STM writes in
  place, signals not delivered, `safe` calls run as `unsafe`: §8.6,
  §8.7 and the §11 rows that say M4; M4;
- RTS options, the minimal set (D254, §14 item 44): M8, with `-K` in
  M4 and `-N` in M12;
- `trunk-hc` and `trunk-cabal` take the boot packages only, and no
  Template Haskell (D251): M5 and M9;
- static data in hs-boot cycles (D218, §14 item 45) and the
  "unsupported in M2" diags (§14 item 46): M5;
- `shrinkSmallMutableArray#` (§11, D236 (7)): M5.

What M3 leaves open is in §14, each item closed, carried to a named
milestone, or open with no milestone. Closed in M3: items 25, 26, 27,
28, 29, 30 and 40. Carried to M4: the §11 rows that say M4, and `-K`
(item 44). Of the items M3 touched, carried to M5: items 1, 10, 22,
32, 33, 35, 36, 38, 42, 43, 45 and 46, and S2's `lambda` (§13). Carried to M6: item 41.
Carried to M8: items 1 and 44. Open, no milestone: item 47.

**Trunk tooling** (D83), a developer tool introduced in M3, where
`base` first needs it, and extended to Hackage closures for group B in
M5. The boot packages come from the boot-package export above; for
a Cabal project the tooling:

1. runs the Cabal build with GHC and the exporter plugin enabled for
   every package, so each module's desugared Core is written next to
   GHC's own outputs;
2. compiles each package's exported Core with our backend, in
   dependency order, with the recompilation avoidance of M6 once it
   exists;
3. builds the per-package C libraries (§5.5);
4. assembles an executable (§9.1).

For the boot packages, step 2 is `tools/trunk-build.ss` (`make
trunk-build`, D249). `tools/trunk-check.ss` (`make trunk-check`, D250)
links the programs of `tests/run/main` against its objects, runs them
and compares their output with GHC's. `tools/trunk-hc.sh` (D251) takes
GHC's arguments and gives a VHC executable: GHC with the plugin, then
steps 2 and 4 against the objects of `trunk-build`; it is a `BENCH_HC`
for `bench-build`. `tools/trunk-cabal.sh` (D251) does the same for
one executable of a cabal project, through cabal and GHC shims.
They are replaced by the product driver in M8. M5 is the heaviest trunk
milestone for this reason: running group B is where most compatibility
problems of the backend and the runtime surface (primop coverage,
cbits, FFI), and spikes S7, S12 and S13 and checkpoint F all need it.

From M2 on, developers get a **Scheme-level REPL** for free: a program
exported through the plugin is loaded into Chez's REPL and its
functions are called directly, which is useful for debugging the
trunk. The recipe is in `docs/backend.md` ("Scheme REPL").

The **backend interface** (§9.2) is defined as a container-independent
`fasl` blob; where it is stored is decided by the driver (M8). Its
content grows with the passes that produce it (D51): from M2, what
codegen needs to compile against an imported module (arity of top-level
functions, constructor representations and record types, tag tables);
from M5, what the optimizer needs (unfoldings, rules, strictness and
worker/wrapper signatures, inline pragmas and activations). M6 adds only the
fingerprints and the recompilation decisions, for this half; the
frontend half joins with our frontend (M7, M8; §9.2).

### F — Feasibility checkpoint

After M6, with the result of spike S1:

- **R** is measured on the benchmark suite with the trunk (Core exported
  by the plugin, run by our backend): groups A and B both run since M5;
- **S** is estimated as GHC's `-O1` compile time divided by (our
  frontend time, extrapolated from S1, plus our measured backend time);
- the checkpoint decides whether the typechecker is written in **YCHR**
  or, if H5 fails, in **plain Scheme**;
- if the target (§1.1) is unreachable even with a Scheme typechecker,
  **the target is relaxed** and VHC continues as a research project
  (D32). The GHC path is not revived.

S1 starts with the trunk and must be scoped to give a credible
frontend-speed estimate by F, including some type-level features (H4),
not only Haskell 98.

**Motivations for the Chez path:**

1. **New developers' experience:** installing VHC (which ships its own Chez) is enough to start
   with Haskell, given a system linker (goal 4).
2. **Independence from GHC versions:** no dependency on the GHC API
   (which changes with every release) and no GHC installation for
   users. We still compile GHC's `base` and implement the primops of a
   pinned GHC version (D4): independence is from GHC's *tools*, not from
   its language and library versions, which we follow deliberately.
3. **YCHR as a research subject:** a Haskell typechecker written in CHR.
4. **Type-level code:** the target is reachable there only with a
   frontend faster than GHC's (§2.2, Phase budgets).

### M7 — Frontend

Grows by language level (Haskell 98 → type classes → GADTs, type
families, … → the extensions used on Hackage). Each step is tested end
to end: frontend → Core → backend → run → compare output with GHC.
Syntactic comparison with GHC's Core is not a test criterion
(elaboration differs in many small ways); Core Lint on our output
(level 3, which adds coercions, §6) and behavioural comparison are.

Compatibility (goal 3) is the main cost of this path: every package
must typecheck with our frontend, including the long tail of GHC
extensions.

Until M10, user code is typechecked against a `base` compiled from GHC
Core, so the frontend needs `base`'s **frontend interfaces** (types,
classes, instances, type families, fixities) in our own format. The
exporter plugin is extended to produce them from GHC's `ModIface`.

### M8 — First Chez-only product

- User-facing driver and package management (D47), below.
- Our own interface files (frontend and backend halves, §9.2).
- `ghc-internal`/`base` shipped as artifacts compiled from **desugared**
  Core exported by GHC (D41); the generated Scheme is a build artifact.
  Since `base` is precompiled, its compile time is not paid by users
  and is not part of S (§1.1), so it is built with `-O2` (§9.3), and from M14 also with `-whole-program`; no
  `base`-specific setting. GHC remains a
  *developer* dependency only (goal 4).
- **Global package database** (D63): only the packages Cabal refuses to
  rebuild (`nonReinstallablePackages` in cabal-install 3.16) and their
  dependencies are shipped, compiled by us like `base`: `ghc-prim`,
  `ghc-internal`, `ghc-bignum`, `base`, `integer-gmp` (a compatibility
  package in 9.14), `template-haskell` with `ghc-boot-th`, `pretty` and
  **`deepseq`** (`pretty` depends on it, D112),
  plus the `rts` entry (§5.5). The list is the dependency closure of
  the non-reinstallable packages, computed from the pinned `.cabal`
  files when the distribution is built, not maintained by hand. Every
  other GHC boot library
  (`containers`, `bytestring`, `text`, …) comes from Hackage and is
  built by Cabal in the store. `ghc` (the GHC API) is not provided
  (§1, non-goals).
- **`cabal-install` is shipped prebuilt**, so that users need only the
  VHC installation to build packages (plus a linker, D76, and a C
  compiler for packages with C sources, D45). Until M12 the shipped
  binary is **built with GHC** on our side (D77): it is a native
  executable, so users still need no GHC. cabal-install is a
  `-threaded` program: with one capability, each blocking `waitpid` on
  a child compiler would stop every thread and `cabal build -j` would
  build packages one at a time. From M12 it is compiled by VHC.
  `hsc2hs`, which runs its children one after the other, is compiled
  by VHC from M8 (D61) and shipped with `libvhcrts` and the headers of
  the `rts` package entry (§5.5).

**Package management and Cabal** (D47). Cabal's constraints are the same
whichever compiler it calls, so most of the parked analysis
(Appendix A.1) applies:

1. **`vhc` presents a GHC 9.14.1-compatible command line**, used as
   `cabal -w vhc --with-hc-pkg vhc-pkg`. It answers `--info`,
   `--numeric-version`, `--supported-languages`, … itself, and
   **rejects any flag or mode it does not recognize** (GHC's
   optimization flags are all recognized, and honoured or ignored by
   the rule of §1.2, D96). There is no real
   GHC to delegate to: `Setup.hs` (custom build types) is compiled and
   run by `vhc`; C sources go to the C compiler (D45). The exact flag
   coverage is decided in M8. **`vhc` starts in two levels** (D99): a
   small dispatcher parses the arguments, answers the information
   modes from a table generated when VHC is built, and hands C files
   to the C compiler; only a mode that compiles Haskell `load`s the
   compiler (one object) and calls its entry point. Cabal calls `vhc`
   many times per package without compiling anything, and each call
   would otherwise pay the compiler's load time (H10). The information
   answers therefore depend on no compiler library. Known cases, by the rule of §8.9
   applied to compiler flags (D94): `-prof`, `-fhpc`, `-debug` and
   `-ticky` are **rejected** (non-goals, D65), because they change
   what the program does or produces (a `.prof` or `.tix` file, another
   runtime), and `--info` reports no profiling way; `-eventlog` is
   **accepted with GHC's deprecation warning** (a no-op in GHC 9.14.1
   too: the eventlog is in every runtime); `-g` and `-g0`…`-g3` are
   **accepted and ignored silently** (Cabal passes `-g` itself when
   `debug-info` is set, and only the DWARF is missing); `-threaded` is a link-time flag
   (§8.6), accepted before M12 with a warning and linking the
   single-capability runtime; `-fwrite-ide-info` (and
   `-hiedir`) is accepted and ignored with a warning until M13 (D66),
   since projects often set it in `cabal.project` for weeder or stan.
2. **`vhc-pkg`** implements the subset of `ghc-pkg`'s command line that
   Cabal uses, with its own package database. The database and the
   driver's module lookup support **`reexported-modules`**: `ghc-prim`
   consists of nothing else (§5.1, D92).
3. **Static way only**, through the `--info` answers (not dynamic, no
   `-dynamic-too`).
4. **Artifacts inside the files Cabal installs** (Cabal installs only
   `.hi` files and library archives): our interface files carry the
   **`.hi` extension** in our own format (no GHC reads them); Chez
   objects are **wrapped in genuine ELF / Mach-O objects** by our own
   minimal writer, so Cabal's real `ar`, `strip` and `ld -r` handle
   them (blobs carry a header with kind, module, unit and length, so
   they can be separated after `ld -r`; kinds are the Chez object and,
   for modules compiled with `-whole-program` (from M14), the lower IR
   and the Core, §9.3).
5. **Executables** by concatenating Chez objects (§9.1). When Cabal
   asks `vhc` to link an executable, `vhc` reads the archives of the
   transitive closure, extracts the VHC blobs and concatenates the Chez
   objects of the reachable modules (§9.1, D99) into **one executable
   file** (D86), and links the
   archive members' native code (cbits, `capi` stubs) into one shared
   library, kept in VHC's cache under the hash of its inputs (§5.5,
   D60, D76). Cabal sees exactly the one file it expects, so `cabal
   run`, `cabal test` and both install methods work. The executable
   does not depend on the Cabal store at run time; it depends on the
   VHC installation and on VHC's cache.
6. **Coexistence with GHC.** `vhc` reports its own `Project Unit Id`
   (`ghc-9.14.1-vhc`), which is required: Cabal names the store
   `<compiler-id>-<ABI tag>` and puts the ABI tag in every package
   hash, so the store, its package database and the unit ids are
   separate from GHC's. The local build directory is *not* separated by
   Cabal (`dist-newstyle/build/<platform>/<compiler-id>/…` has no ABI
   tag, and both compilers claim `ghc-9.14.1`), so `vhc` builds use
   their own build directory (`--builddir=dist-vhc`), set automatically
   by the `vhc build` / `vhc run` wrapper and documented for direct
   `cabal -w vhc` use.
7. **Robustness:** a declared supported range of cabal-install versions
   (3.16 to the latest) with a CI matrix of fixture projects; spike S8
   (§13) before M8.

### M9 — In-process evaluation: REPL and Template Haskell

The REPL and Template Haskell share one mechanism, on which live
reloading (M11) builds:
compiled modules are loaded into the compiler's process, and new code
is compiled through our pipeline and `compile`d on the fly.

#### REPL (D49)

| | GHCi | VHC |
|---|---|---|
| Code run at the prompt | A separate bytecode interpreter, mixed with object code | **The same native code as compiled programs**: loaded modules use their compiled objects, prompt inputs go through `compile`. No second code path |
| Line editing | Haskeline | Chez's built-in expression editor (`expeditor`) |
| Ctrl-C | RTS signal handling | The evaluation runs in a preemptible green thread (§8.6); Ctrl-C delivers `UserInterrupt` as an ordinary async exception (§8.2) |
| `:sprint` | Heap inspection | Thunks are records (§8.2): the printer shows evaluated structure without forcing |

- **Features**, as GHCi's: expressions are evaluated and an `IO`
  result is run; bindings and declarations at the prompt (`let`,
  `x <- …`, `data`, `instance`, functions), each input typechecked as a
  small module importing the previous ones (as GHCi's numbered
  interactive modules); `:type`, `:kind`, `:info`, `:browse`, `:load`,
  `:reload`, `:set`, `:sprint`. GHCi's debugger (breakpoints, stepping)
  is out of scope.
- **`:reload`** reuses the incremental machinery (§9.2; M6 and M7): only changed
  modules are recompiled, plus dependents whose interface changed; they
  are compiled at `-O0` in memory unless an up-to-date object exists.
  Then **every home module downstream of a changed one is
  re-initialized** (D102), recompiled or not: its object is loaded
  again, so it starts with fresh CAFs and fresh static data. Otherwise
  a module that was not recompiled would keep CAFs evaluated with the
  old code of its dependencies. Unaffected modules keep their state,
  and bindings made at the prompt are discarded, as in GHCi. Values
  that survive elsewhere (an `IORef` in a package; running threads do
  not survive, below)
  stay valid as long as their data types are unchanged, because
  constructor record types are nongenerative (§9.1).
- **`:reload` runs no old code afterwards** (D111). A plain `:reload`
  may change anything (types, arities, worker conventions), and old
  code reaches the reloaded modules through their reassigned variables
  (below), with unchecked calls compiled against the old interfaces.
  So before reloading, the REPL **kills every Haskell thread except
  its own**: with an ordinary async exception, so that cleanup
  handlers run, still in the old code; it waits a bounded time, drops
  the threads that did not finish, and reports how many it stopped.
  A background server started at the prompt is thus stopped and its
  port freed (in GHCi it keeps running the old code, and keeps the
  port). Keeping a program running across an edit is what live
  reloading is for (`-flive`, M11), with its type-safety check; the
  two are deliberately distinct. What the REPL cannot find is a home
  module's closure kept by state outside the home package (a callback
  in a library's `IORef`, a signal handler, a finalizer, a `FunPtr`
  wrapper): calling it after a reload that changed an interface is
  undefined (§11). To turn most such calls into errors, modules the
  REPL compiles in memory use Chez's checked level (`optimize-level
  2`, §9.1).
- **`cabal repl`** calls `ghc --interactive` with the component's
  flags, so `vhc` supports `--interactive` (an addition to D47).
- **Code replacement** is a reassignment (D78): a module's bindings
  are top-level variables (§9.1), so loading a new version of a module
  assigns them again, every other module sees the new values on its
  next reference, and the old code is collected once nothing
  references it. No generation-numbered names are needed. Spike S9
  confirms this and measures it.

#### Template Haskell

Splices run **in-process** (D48), with the same loading mechanism as
the REPL. The compiler is Scheme and user code
is compiled to Scheme, so both live in the same Chez process; GHC needs
`iserv` (a separate interpreter process with a message protocol) partly
because its compiler and the user's program are both Haskell.

1. **Splices run inside the compile worker** (§10.7). For a module with
   splices, the worker loads the compiled objects of the splice's
   dependencies, compiles the splice expression through our own
   pipeline (`-O0` is enough), runs it and gets back a value. Compiled
   modules must therefore be loadable into the compiler process; this
   architectural requirement applies from M2 on.
2. **No serialization.** A splice returns a value of
   `template-haskell`'s AST types (`Exp`, `Dec`, …) in our runtime
   representation (§8.1); the compiler converts it directly into our
   AST (Scheme records) by walking the runtime values.
3. **`Quasi`** (reification, `newName`, `report`, `addTopDecls`, …) is
   a VHC-provided Haskell instance whose methods are `foreign import
   prim` imports mapped to Scheme procedures in the compiler (§8.7;
   `ccall` cannot pass lifted values such as `Dec` or `Info`), resolved
   by name like the RTS functions `base` calls (§5.3). The methods
   that need the typechecker (`reify`, `reifyInstances`, …) are
   ordinary calls on its session, which is always **quiescent** while
   a splice runs (§10.3, D120): `reify` tells a lookup constraint and
   reads its answer, `reifyInstances` tells a query.
4. **Namespaces need nothing special.** Compiled Haskell code defines
   top-level variables whose names include the unit id and the module
   (§9.1, §10.4), which no Scheme code uses; the compiler's own code is
   in Chez libraries under `(vhc …)`. Two versions of one
   package in a build are two units.
5. **Ordering:** a module's splice dependencies are compiled first:
   Cabal guarantees it across packages, the driver's module graph
   within a package. `template-haskell` is shipped in the global
   package database (Cabal does not rebuild it, D63).
6. **Failures:** a splice that crashes takes down only its worker; the
   driver reports a compile error for that module and starts a new
   worker. No timeout by default, so a splice that loops hangs the
   build (as with GHC).
7. **Declaration groups** (D67): top-level declaration splices split a
   module into groups, typechecked one after the other in the module's
   CHR session; the phase driver (§10.3) describes the loop. GHC's
   **stage restriction** (a splice uses only imported top-level names)
   means a splice's code depends only on compiled modules: the splice
   expression is typechecked in the current environment, desugared,
   compiled at `-O0` and run, with nothing of the current module
   compiled first.
8. **Conversions in the other direction** (D67):
   - **`reify`** (and `reifyInstances`, `reifyFixity`, …): a Scheme
     converter from the typechecker's types and declarations to
     `template-haskell`'s `Info`/`Dec`/`Type` values in our runtime
     representation, built with `template-haskell`'s constructor record
     types (top-level variables of its loaded modules, §9.1) and the
     representation facts of its backend interface (D51);
   - **quotes** (`[| … |]`, `[d| … |]`, …): the desugarer turns them into
     Core calling `template-haskell`'s construction functions, as GHC's
     `GHC.HsToCore.Quote`;
   - **typed TH:** `Code Q a` is a newtype over `Q (TExp a)`; typed
     quotes are typechecked against their type, typed splices are found by
     the typechecker and run by the driver when the session is
     quiescent (§10.3, D120), and their results come back through the
     same conversion as untyped splices.

   `DeriveLift` is part of M7's deriving work, not M9.

The `template-haskell` version is the one bundled with GHC 9.14.1
(2.24.0.0), shipped from M8 (D63). Decided in M9: the conversion of
every AST constructor, and the rarer `Quasi` methods
(`addForeignFile`, …).

### M10 — `base` compiled by our frontend

Our frontend compiles `ghc-internal`/`base`; shipped artifacts no longer
come from GHC (differential check against the GHC-produced version).

### M11 — Live reloading

Its own milestone (D50): it builds on the REPL (M9) but is not needed
by it or by Template Haskell, and has its own risks (safe points,
type-safe reload rules) and spike (S9). Design (D49):

A development mode, `-O0 -flive`, in which a running program picks up
new definitions without restarting, Lisp/Erlang style.

- **Indirection.** Normally a call to a known top-level function is a
  direct call (§8.5) and cross-module unfoldings are inlined. Every
  top-level binding is already a top-level variable assigned by its
  module (§9.1, D78), in every mode, so live mode adds no linkage of
  its own: it only changes the calling sequence, and uses no unfoldings
  across modules (already true at `-O0`). A call through the
  indirection is an **unknown call** (`apply`, §8.5), never a direct
  one (D54): a reload may change a binding's arity without changing its
  type (`f x = g (h x)` vs `f = g . h`, a function vs a CAF), and
  `apply` forces thunks and checks the arity mask. Local functions and
  join points are unaffected.
- **Which modules are live.** In live mode the REPL compiles the home
  package's modules with `-flive`; only those can be reloaded live.
  Dependencies from packages are ordinary objects. Reloading a module
  that was not compiled with `-flive` reports that a restart is needed.
- **Driving it.** The program runs in the REPL's process: the REPL can
  start `main` in a background green thread, and `:reload` patches the
  running program. In live mode `:reload` kills no thread; outside it,
  it kills them all (M9, D111). Watching source files to reload automatically is a
  later convenience.
- **What a reload may change.** A reload is applied live only if it is
  type-safe for running code: every changed binding keeps its type,
  data types and classes are unchanged (a representation change would
  corrupt live data), new bindings may be added, and removed bindings
  must be unreferenced. Otherwise the REPL reports that a restart is
  needed and changes nothing. A reloaded module **keeps the constructor
  record types** of its (unchanged) data types: fresh record types
  would make values created before the reload fail every `case` in the
  new code (§8.1). They are kept because they are nongenerative
  (§9.1, D102): loading the module again yields the same record types;
  S9 confirms it.
- **Semantics.** Code already running finishes in the version it
  started with; the next call through an indirection uses the new one.
  Closures and evaluated thunks created before the reload keep the old
  code or values. CAFs and dictionaries of changed bindings are reset
  to fresh thunks.
- **Atomicity.** A reload is applied at a safe point: the scheduler
  pauses every green thread (timer expiry, §8.6), the module's
  bindings are all reassigned, and the threads resume. Under
  `-threaded` (M12, which extends this), every capability stops first.
- **Cost:** measured by S9 (unknown calls through the indirection at
  `-O0`, vs direct calls); there is no target at `-O0`.

### M12 — `-threaded`

After live reloading (D77), so that the end-to-end experience (M7–M11)
comes first; nothing before it needs more than one capability.

| Content | Done when |
|---|---|
| N capabilities on N OS threads (§8.6): the threaded runtime library, selected at link time; bound threads and callbacks from foreign OS threads (§8.7); atomic primops on raw memory (Chez upstream contribution, or the C helper fallback in `libvhcrts`, D58); live reloading with every capability stopped (M11); `cabal-install` compiled by VHC | Concurrency tests pass with N > 1; the shipped `cabal-install` is VHC-built |

Until M12, `-threaded` is accepted with a warning and links the
single-capability runtime: programs stay correct, on one core, but
`rtsSupportsBoundThreads` is false, so `forkOS`, bound threads and
`registerDelay` fail (GUI and OpenGL bindings, a few STM-timer
libraries), and blocking foreign calls block every thread (§8.7). This
is why M12 comes before tooling (M13). The Chez upstream contribution
for atomic primitives (D58) has a long lead time and starts early,
independently of this milestone.

### M13 — Tooling: HIE files

Its only item (D66): `-fwrite-ide-info` writes real **HIE files** from
our frontend, in GHC 9.14.1's binary format (string table, names,
flattened types, node annotations), from the elaborated AST's spans,
names and types. Node annotations use GHC's AST constructor names
(`HsVar`, `HsApp`, …), mapped from our AST: names, references and types
are exact, some annotations approximate. Pay-as-you-go: the cost appears
only with the flag. Done when weeder, stan, hiedb and **static-ls** (an
IDE server working only from HIE files, without the GHC API: the IDE
path for VHC users, since HLS needs the GHC API) work on fixture
projects. Until M13, the flag is accepted and ignored with a warning
(M8).

### M14 — Whole-program compilation

Moved to the end (D73) so that an end-to-end `-O1` exists first; the
targets (§1.1) concern `-O1` only. Content (§9.3, D79): the
`-whole-program` flag, its artifacts (IR and Core blobs, D55, D72),
the single compilation unit generated from the IR, and our own
whole-program pass (specialization on Core, the other candidates on
the IR). The first step is to measure Chez on one very large form
(expansion time, memory), with the synthetic program of §9.1.

`-O2` does not depend on M14: it is `-O1` with more simplifier
iterations per phase (§7.2), a parameter of the simplifier-lite
available from M5. The shipped `base` is built that way from M8, so
that it is not disadvantaged against GHC's `base`, which is built at
`-O2`; from M14 it is also built with `-whole-program`.

**YCHR compiled by VHC** needs no milestone (D73): YCHR's library
already builds with MicroHs as well as GHC, so it is portable Haskell,
and only its `embed` components use Template Haskell. Once M9 and M10
are done, compiling it with VHC removes GHC as a developer dependency,
together with the VHC-built `cabal-install` of M12 (goal 4).

## 5. Libraries and compatibility

### 5.1 Strategy

We compile **GHC's own `ghc-prim`, `ghc-internal` and `base`** and
implement **GHC's primops and the RTS functions `base` calls** in
Scheme. We do not write our own `base`.

**Where the code is** (D92). In 9.14.1 almost all of it is in
`ghc-internal`. `ghc-prim` is an empty shell: one dummy module, a
dependency on `ghc-internal`, and `reexported-modules`
(`GHC.Internal.Types as GHC.Types`, …); it has no C sources. `base` is
mostly modules that re-export `ghc-internal`'s. So "the three packages" means `ghc-internal`
plus two thin packages, and building them needs
`reexported-modules` in the package database (M8). The former
`ghc-prim` modules are the **primitive modules** of `ghc-internal`:
`GHC.Internal.Types`, `Classes`, `CString`, `Magic`, `Magic.Dict`,
`Tuple`, `Debug`, `Prim.Ext`, `Prim.Panic`, `Prim.Exception` and
`Prim.PtrEq`, over the virtual `GHC.Internal.Prim`. They import only
each other, so they are a closed subset that compiles and runs without
the rest of `ghc-internal`: M2's test bed. Two things they need are
stated in M2 (D116): the primops they use, and no C: `Debug` calls
into `cbits/debug.c`, and C libraries arrive with M3's trunk tooling,
so `Debug` is compiled in M2 but not exercised.

Rationale: the core of the ecosystem (`bytestring`, `text`,
`primitive`, `vector`, `containers`, `hashable`,
`unordered-containers`, …) uses `GHC.Exts` and primops directly. A
`base` of our own, even with an identical API, would force us to
rewrite and maintain those packages (cf. Eta's patch repository).
Primops are a small, fixed interface, and almost all of them map
directly onto Chez (§8.3).

### 5.2 GHC version

**GHC 9.14.1**, pinned exactly (D27); `ghc-internal` and the primop set
follow it. 9.14 is a long-term-support series, step 0 was measured on
9.14.1, and THC pins the same release. The pin is exact, not per series,
because the Core exporter plugin uses the GHC API.
Upgrades, including patch releases, are deliberate.

### 5.3 Overlay

A set of modules of `ghc-internal`/`base` is replaced by our own
versions:

- Not the IO manager, in principle: `base` chooses its IO path through
  the RTS function `rtsSupportsBoundThreads`, which we implement (§8.7,
  D59). An IO-manager overlay is the fallback if `base`'s own manager
  proves impractical under `-threaded`.
- RTS functions called through FFI (`ccall` and `foreign import prim`,
  §8.7), implemented in Scheme.
- Hot paths written for GHC's optimizer, where profiling shows it pays
  (e.g. number formatting/parsing, string encoding).

The overlay is kept as small as possible: every overlaid module must be
re-checked at each GHC upgrade.

A replaced module lives at `overlay/<package>/<Module>.hs`, `<package>`
being the package name (`base`, `ghc-internal`), not the store's unit
dir, which has a hash that changes. `tools/trunk-build.ss` maps the name
to the unit dir of the store through the `name:` of the boot DB's
`.conf`, exports the module with the plugin against the boot DB
through a hook (default `tools/overlay-export.sh`, D249 (8), (9)), and
uses its `.vcore` instead of the store's. The overlay keeps the module's
exports and types: the rest of the store was exported against the
original and may have inlined it (if that matters, re-export the
store). There is none yet (D226 (6)). In M3 a module is added only
when an RTS function in Scheme cannot do the job; later also hot paths
and the IO-manager fallback above. Its test fixture is `tests/overlay/`,
a fake overlay (hand-written Core).

**`Integer` / `Natural` are not overlaid initially** (D30). `base` runs
the original *native* bignum backend on `ByteArray#` (in 9.14 it lives
in `ghc-internal`, `GHC.Internal.Bignum.*`; as THC does),
so `IS`/`IP`/`IN` and `NS`/`NB` remain ordinary constructors that user
code can match on. Replacing it with Chez bignums is a later
optimization, decided by measurement; it would need a defined lowering
of `case` on these constructors (range test on the Chez integer,
`BigNat#` ↔ `ByteArray#` conversion).

### 5.4 Platform constants

`base` uses platform constants and struct layouts computed by
`hsc2hs`/autoconf when GHC is built (`O_NONBLOCK`, `sizeof(struct
stat)`, …). We generate these tables on the developer side (where a C
compiler is available) and ship one per supported platform.

**Platforms** (D28): 64-bit only, as `base` assumes
`WORD_SIZE_IN_BITS == 64` (§8.3). The trunk targets **x86_64-linux**;
**aarch64-linux** and **aarch64-darwin** follow. Windows is out of scope
for now: `base` takes different code paths there (WinIO), so the overlay
would differ.

### 5.5 C code

- libc and other system shared libraries are called through Chez's
  `foreign-procedure`: no C compiler needed.
- **Packages with C sources (`cbits`) need a C compiler** to build
  (D45). There are no Scheme replacements for packages' C code: a
  curated set of replaced packages would be one more thing to keep in
  sync, after the primops and the frontend features.
- Mechanism (D60). Cabal compiles C files one by one (`vhc -c foo.c`)
  and archives the objects itself, so there is no per-package build step
  in which `vhc` could produce a shared library. `vhc` compiles every C
  file with **`-fPIC`**, and C code reaches Chez as shared libraries
  loaded with `load-shared-object`; `foreign import ccall` maps to
  `foreign-procedure` (§8.7):
  - **executables:** **one shared library per executable**. At link
    time `vhc` passes every member of the closure's archives to the
    linker (VHC sections are non-allocated, so the linker ignores them;
    a member may hold both a VHC section and real code, e.g. a `capi`
    stub, below) and links them into one
    `.so` / `.dylib`: one symbol
    namespace, as GHC's static linking; `extra-libraries` become
    dependencies of that library, needed at run time as with a GHC
    executable. **Every executable has one** (D76): the boot packages'
    native code (`ghc-internal`, `libvhcrts`) is in every
    closure, so there is one mechanism and a linker is always needed
    (goal 4). The link is **cached by the hash of its inputs** (the
    native members' contents, the link flags and `extra-libraries`) in
    VHC's cache directory, and the executable **refers to the cached
    library by its path** (D86): nothing is copied at build time. VHC
    never removes cache entries on its own; if the library is missing
    (the cache was cleared), the program stops at start-up with a
    message saying to rebuild. C objects rarely change during
    development, so a rebuild after a Haskell edit costs only the
    concatenation, and executables and test suites with the same
    native closure share one link;
  - **in-process loading** (TH, REPL, M9): **one shared library per
    package, built lazily** on first load from the package's installed
    archive, cached by the archive's hash, and loaded in dependency
    order so that symbols resolve across packages (`RTLD_GLOBAL` or
    explicit linking between them, checked by S8). This needs a linker
    at that moment, as any executable build (D76). The installation
    ships this cache **pre-seeded with the boot packages' libraries**,
    so TH and the REPL never link them, with no second mechanism;
  - **the trunk** (M1–M6, developer builds through GHC): the same
    per-package libraries, built by the trunk tooling (§4).
    `vhc-backend compile` writes a module's capi stub,
    `<out>/<unit>/<Module>.capi.c`, next to its `.so` (D227 (3),
    D239); it never runs cc. The package's library,
    `<out>/<unit>/libvhc-<unit>.so`, holds its C sources and its stubs
    (in M3: `ghc-internal` and `base`). `tools/native-lib.sh` builds
    it (`cc -fPIC -O2`, `-shared -Wl,--no-undefined`) against the C
    seed `<out>/libvhcrts.so`, which it needs at run time (DT_NEEDED
    with a RUNPATH, D246). It is rebuilt whenever a stub changes.
- **Beyond `c-sources`** (D61):
  - **`capi` imports** need a C compiler, as with GHC: `vhc` generates a
    C stub for each module with `capi` imports (value imports and
    macros can only be compiled against the header), compiles it and
    merges it into the module's wrapped `M.o` with `ld -r`. Only such
    modules need a C compiler; `base`'s stubs are prebuilt;
  - **`cxx-sources`** are treated like C sources: they need a C++
    compiler, and the C++ runtime becomes a dependency of the
    executable's shared library. `text` compiles `simdutf` by default,
    so in practice (`aeson`, …) users need a C++ compiler too;
  - **`hsc2hs`** (run by Cabal from `PATH`, needed by `unix`, `network`,
    `directory`, …) is shipped, compiled by VHC (M8);
  - **headers:** the global package database's `rts` entry provides an
    include directory with `HsFFI.h`, `MachDeps.h`, `ghcautoconf.h`,
    `ghcplatform.h` and `ghcversion.h`. **`Rts.h` is not provided**: it
    exposes GHC's heap and closure internals; cbits that include it
    fail at C compile time with a clear message (a minimal subset may
    be added if real packages need it, §11);
  - **the C API** (the `hs_*` functions of `HsFFI.h`: `hs_free_stable_ptr`,
    `hs_free_fun_ptr`, `hs_perform_gc`, `hs_init`/`hs_exit`, …) is a small
    shipped C library, **`libvhcrts`**, forwarding to the Scheme runtime
    through `foreign-callable` entry points registered at start-up.
    `hs_init` and `hs_exit` only count their calls: the runtime is
    always already running, because `main` is Haskell (D87; a C `main`
    is a non-goal, §1). The
    C helper for atomic primops (D58's fallback) lives in it too; it is
    built per platform (D45). In M3 it has what the boot packages'
    C calls (`errorBelch`, `debugBelch`, `_assertFail`,
    `getProcessElapsedTime`), plus `hs_init`/`hs_exit`, the `v` forms
    and `prog_name`, which the Scheme runtime sets (D246).
- **Shipped boot packages include their native parts.** `ghc-internal`
  has C sources (`primFloat.c`, `inputReady.c`, `PrelIOUtils.c`, `md5.c`,
  `strerror.c`, …): they are compiled on our side, per supported
  platform, like the platform constants (§5.4). Its Cmm files
  (`HeapPrim.cmm`, `Stack.cmm`, `StackCloningDecoding.cmm`) cannot be
  built by a C compiler; they implement heap inspection and stack
  cloning (non-goals, §1, §11), and whatever `base` needs from them is
  provided by the runtime as RTS functions (§5.3). `Stack_c.c` and
  `RtsIface.c` (GHC's stack decoding and its RTS→`ghc-internal`
  closure table) are not compiled either, like the Cmm files (D246).
  `gmp_wrappers.c` is not needed (native bignum backend, D30).


## 6. Core

- **GHC-compatible System FC**, pinned to the chosen GHC version, as far
  as practical. Not a hard requirement: deviations are allowed when
  they simplify the implementation, and must be documented. Current
  deviations: coercions are summaries (§6.1, D158); ticks are dropped
  (D162); join points are demoted to ordinary bindings (§7.3, D91);
  the compulsory unfolding of a `RepPolyId` (`unsafeCoerce#`) is not
  exported (§6.1 Binders, D175); imported unfoldings are not inlined
  by the desugarer (`$dm` bodies, imported CAFs; §6.1, D233).
- Two purposes: **interop** (the GHC exporter plugin, which lets the
  backend be built before the frontend and gives the frontend a
  reference) and **fidelity** (a typed IR that can be linted).
- Core is defined as YCHR `chr_type`s, used as a schema only, from which YCHR generates the Scheme library of constructors, predicates and accessors (values are YCHR's flat compounds, nongenerative, so they serialize with `fasl`; D70, D71, D74), read through its ground variant (D81); the lower IR likewise. Core never enters CHR: the typechecker produces an elaborated AST, and the Scheme desugarer produces Core.
- Serialized format: s-expressions (plugin output), read by our
  reader in Chez (D163), defined in §6.1; its schema is `vhc/chr/core.chr`. Our own artifacts use `fasl`.
- **A Core module contains** (D88), besides its bindings and rules:
  - a **header**: module, unit, the module's effective flags (D69,
    D113), imported modules,
    and the list of exported names;
  - the module's **type declarations**: data types and newtypes with
    their constructors and the per-field strictness and unpacking
    decisions, classes as their dictionary types, type family axioms.
    The backend derives the data representation (§8.1) from them;
  - **no implicit bindings**: constructor wrappers, class method
    selectors and record selectors are ordinary bindings of the module
    (GHC leaves the first two implicit; the plugin materializes them,
    and our desugarer generates them). Only constructor workers are
    primitive (the IR's `con`); a newtype's constructor is a cast,
    never bound;
  - **foreign declarations as data**: a foreign import is a call node
    carrying its convention, safety, target and header; foreign exports
    are a list in the module. The backend generates its own C stubs
    from these (D61, D62), never from GHC's stub text;
  - **a representation on every binder**, computed by whoever produces
    the Core (the plugin from GHC's types, our typechecker for our
    desugarer), so the backend never computes a kind; for imported
    names it uses the backend interface (§9.2);
  - an optional **externals section**, written only when the
    producer is asked for it (the plugin's `externals` option; pay as
    you go): the type of each external function the
    module refers to, and the declaration facts of each external type
    it uses (kind, constructors, axioms of newtypes and type families).
    It makes a module self-contained for checking: on the trunk there
    are no frontend interfaces to look types up in, and the backend
    interface is untyped. The boot export and the fixtures always
    write it (D162).
- **Core Lint** is a Scheme pass, enabled by a flag. It needs the
  externals section: a file without one is not linted (exit 2, D171).
  It grows in levels (D88), so that no milestone waits for a full
  checker of System FC:
  1. (M1) scoping, one name per thing; no over-application of
     constructor workers, primops and foreign calls, type arguments
     up to the leading `forall`s (fewer only with no value argument),
     type and value arguments in their positions; the order and form of case alternatives;
     consistency of representations. The precise list is in §6.1
     (D159, D171);
  2. (M5) types of applications and of case alternatives, to validate
     the simplifier-lite and the specializer;
  3. (M7) coercions, to validate our own desugarer's output.
- GHC-specific content the backend must handle: wired-in names, magic
  ids (`seq`, `lazy`, `oneShot`, `noinline`, `unsafeEqualityProof`,
  `tagToEnum#`, …), data constructor workers (wrappers are ordinary
  bindings, above), GHC's built-in rules.
- **Optimization facts in the format** (D40), with GHC's own encoding,
  as GHC 9.14.1's desugarer produces them:
  - per binding: the inline pragma (`InlineSpec`, activation,
    `CONLIKE`), `NOINLINE`/`OPAQUE`, the stable unfolding if any (from
    `INLINE`/`INLINABLE`, with its guidance: arity, unsaturated calls
    allowed) and the `DFunUnfolding` of dictionary functions;
  - rules from both places: binders' IdInfo (rules whose head is a
    local binder, `addExportFlagsAndRules`) and `mg_rules` (rules for
    imported functions); each with name, activation, binders, head and
    arguments, right-hand side and orphan flag;
  - `SPECIALISE` on a function **of the module** has no representation
    of its own: the desugarer turns it into a specialised binding plus
    a rule (`dsSpec`);
  - `SPECIALISE` on an **imported** function is a **request** (D114):
    the function, the type and dictionary arguments, the activation,
    and the name of the copy. The backend's specializer builds the
    copy from our own interface unfolding and exports its rule, as for
    automatic specialization (§7.2). GHC instead builds the binding
    in its desugarer from the unfolding in *its* interface file
    (`dsImpSpecs`), which is Core already optimized by GHC and may
    name GHC-generated bindings (`$w…`, `lvl…`) that do not exist on
    our side; **that binding is never exported** (D41). The plugin
    takes the pragma from the typechecker's output (`tcg_imp_specs`)
    and desugars its call itself, since after GHC's desugarer the
    arguments are substituted away. Fallback, if this proves
    impractical: the plugin drops imported `SPECIALISE` pragmas, as
    `ghc -O0` does, and automatic specialization covers the calls, at
    the cost of one copy per module that needs it instead of a shared
    one. Our desugarer (M7) emits the request directly. In GHC
    9.14.1 `tcg_imp_specs` is filled only with `-fspecialise` and a
    code-generating backend (not the interpreter, never `-fno-code`).

  This is our Core format, not a GHC dump: our desugarer (M7) produces
  the same facts, so the backend does not depend on which frontend
  produced the Core. This includes GHC's mode-dependent choices (D69):
  at `-O0`, Wadler-style list comprehensions, plain list literals,
  imported `SPECIALISE` pragmas dropped and `assert` kept; at `-O1`/`-O2`,
  `build` forms, imported `SPECIALISE` kept, `assert` ignored and the CPP
  macro defined. The corresponding flags (`-fenable-rewrite-rules`,
  `-fignore-asserts`, …) are accepted with GHC's meanings and defaults. The exporter exports only the module being
  compiled; unfoldings of imported functions come from our backend
  interfaces (§9.2).
- **GHC's built-in rules are not exported** (they live in GHC's
  compiler): we implement the subset that matters. Arithmetic constant
  folding is left to Chez's `cp0`; the string-literal rules
  (`unpackFoldrCString#`, …) are needed for `base`'s `String` code. The
  exact list is derived in M5 from what `base` and the benchmark suite
  need.

### 6.1 Core format

The Core format is the text the exporter plugin writes and our reader
reads. It is normative. `vhc/chr/core.chr` is its schema: **one
constructor of the schema is one head symbol, with the fields in the
same order**. A nullary constructor is a bare symbol. So the reader and
the printer are mechanical, and the schema and this section must agree
one to one. GHC 9.14.1's data types are the model; a GHC constructor
that does not appear here is a plugin error, never silently dropped
(exceptions: ticks, below, and the compulsory unfolding of a
`RepPolyId`, `unsafeCoerce#`, D175). Decisions: D158 to D175.

#### Files

- One file per module: `<store>/<unit>/<Module.Name>.vcore`. The
  store is under `build/test-core` for fixtures (the harness uses
  `out/<Fixture>/` below it) and is `$(BOOT_DIR)/core` for the
  boot packages, one dir per unit string: `core/<unitString>/` (D173;
  `BOOT_DIR` is absolute, by default `build/boot` in the checkout).
  Nothing exported is committed.
  The tests/lower fixtures are hand-written and committed; each is
  built from a Scheme source by `tools/vcore-build.ss` (`make
  gen-vcore-fixtures`), which checks that it is canonical and lints
  clean. `hs-boot` files produce no Core and
  no file. With
  `keep-going`, a module the plugin rejects gets `<Module.Name>.error`
  (the message) instead of a `.vcore` (D174).
- UTF-8, LF line ends, no byte order mark. A file is a sequence of
  **entries**, one per line, in this order: the format line, the
  header, the type declarations (the tycons of `mg_tcs` in that order,
  which is GHC's: declaration groups, last first; each class followed
  by its associated families; synonyms and data-instance tycons are
  skipped; then the tycons of data instances, in `mg_fam_insts` order;
  then the axioms: of the newtypes, newtype instances (their own
  `N:R:…` axiom) and closed families above, in the same order, then
  one per `mg_fam_insts` entry (`fi_axiom`, data instances too)), the
  externals (`extid` entries then `extdecl` entries, each sorted by
  (unit, module, occ)), the class-op marks (one `dictsel` per selector
  of each class of `mg_tcs`, in the order of the selectors' bindings),
  the bindings (the implicit bindings first, in
  the order of GHC's `mkImplicitBinds`: for each algebraic tycon of
  `mg_tcs` in order (a data instance's tycon comes where `mg_tcs` puts
  it), a
  class's selectors (`classAllSelIds`: superclasses then methods),
  then the wrapper of each constructor of a boxed data type that has
  one; then `mg_binds` order), the rules (those on the module's
  binders, in binding order and, for one binder, in `idCoreRules`
  order; implicit binders have none that is exported; then those of
  `mg_rules`), the
  `spec` requests, the foreign exports (the `fexport` entries, then
  the `fwrapper` entries, each in `tcg_fords` order, which is GHC's:
  for each declaration group, its foreign exports in source order,
  then its foreign imports, last first).
- The format line is `(vhc-core 2)`. `2` is the format version; a
  reader rejects another version. Version 1 (M1) had no `dictsel`
  entries (D196).

#### Lexical form and canonical text

Every file is **canonical**: for a file F written by the plugin,
`print(read(F))` is byte-identical to F (D160). Both the plugin and
`(vhc core print)` implement these rules; `bin/vhc-core print --pretty`
is for humans only and is never compared.

| Datum | Text |
|---|---|
| Head symbol, nullary constructor | The symbol as is: lowercase letters, digits, `-` (only `vhc-core`) |
| String (`string` fields: all names, labels, flag names) | `"…"`; `\"`, `\\`, `\n`, `\t`; every other character outside `0x20`–`0x7E` as `\xH…;` (R6RS, lowercase hex, no leading zeros) |
| Integer (`int` fields) | Decimal, `-` sign, no `+`, no leading zeros |
| Rational (`number` fields: `Float#`/`Double#` literals) | `N/D` in lowest terms, D > 1, sign on N; an integer when D = 1. Never a flonum |
| Boolean (`bool`) | `#t`, `#f` |
| Bytes (`bytevector`: string literals) | `#vu8(B …)`, decimal bytes |
| Absent optional field (`opt(T)`) | `#f` |
| List (`list(T)`) | `(X …)`; `()` when empty |

The value of a `\x` escape is a Unicode scalar value: not a surrogate
(`d800`–`dfff`) and at most `10ffff`.

Inside an entry, elements are separated by one space; no space after
`(` or before `)`; no indentation; no comments; no trailing spaces;
the file ends with one LF. The printer never uses Chez's `write` for
strings or symbols (its escapes are Chez's, not ours). It prints any
value of the schema as it is, with no normalisation: a value that
breaks a shape rule below prints, and the reader rejects the text. A
value with no spelling (an inexact number, a non-integer in an `int`
field) is an internal error. The reader
accepts canonical text only (D163): any other spelling is an error
with its line and column; columns count characters.

**Canonical shape rules** (checked by the reader): `app` has at least
one argument and its head is not an `app`; `lam` has at least one
binder and its body is not a `lam`; a literal's value fits its
representation (below); local serials are numbered as said under
Names; an `info` is never `(info #f nounf)` and a `pragma` is never
`(pragma nopragma always #f funlike)` (`defaultInlinePragma`): the
producer writes `#f` for both. The reader also checks the ranges and forms the
grammar below states: `tuple` and `sum` are not empty, LEVEL is 0, 1
or 2, a `forall` binder is a `tybndr` or `cobndr`, `tnum` is ≥ 0,
`tchar` is in 0..#x10FFFF, a `num`'s REP is `int` … `word64`, `float`
or `double`, `bignat` is ≥ 0, `char` is in 0..#x10FFFF and a `rec`
has at least one `def`. In INFO: SAT, a phase N and ARITY are ≥ 0;
DISCOUNT, SIZE and RES are any `int` (GHC's sizes are heuristics).
In declarations: a `TCB` binder is a `tybndr`; a `CON`'s existential
binders are `tybndr`s or `cobndr`s and its TAG is ≥ 1; a `BRANCH`'s
first two binder lists are `tybndr`s, its third `cobndr`s, its
indices ≥ 0; a `class`'s NSC is in 0..the number of its `CON`'s
fields, and a unary one's `CON` has one field and no wrapper; an
`abstract` occurs only inside an `extdecl`; an `fexport`'s CONV is
`ccall` or `capi`; a `dictsel`'s N is ≥ 0.
It also checks the kinds of names (Names, Rules): the NAME of a
top-level `id` binder (of a `nonrec` entry or of a `def` in a `rec`
entry) is an `e` name, and so
are the HEAD of a `rule` or `spec`, the NAMEs of a `DECL` outside its
binders (the declaration's, a `CON`'s, its WORKER and WRAPPER, a
`newtype`'s AXIOM, an `axiom`'s tycon), the NAME of an `extid`, a
`spec` or an `fexport`, the NAME and CLASS of a `dictsel`, and an
EXPORT's NAME (D171). Every
other binder (`lam`, `let`, `case`, alternative, unfolding, `dfun`,
`rule` and `spec` binders, every `tybndr` and `cobndr`, `forall`,
`TCB`, `CON` and `BRANCH` binders included) is an `l` name. It also
checks the kinds of some binders: a top-level binder is an `id`, and
so is a local `let` binder; a case binder is an `id` or a `cobndr`
(D171). And it
checks the file's layout: the format line is line 1 only, the header
line 2 only, the entries come in the section order above (type
declarations, axioms, `extid`s, `extdecl`s, `dictsel`s, bindings,
`rule`s, `spec`s,
`fexport`s, `fwrapper`s; the order inside a section is not checked),
and `extid` and `extdecl` occur only when EXTERNALS is `#t`. In the
header, ON, OFF, the DEPs and the EXPORTs are strictly ascending by
Header's keys, and no flag is both ON and OFF.

**Variadic tails.** A production that ends in a bare `X …` (no
parentheses around it) has a last field `list(X)`, and its items follow
the other fields directly: `tuple`, `sum`, `tcon`, `tprom`, `app` and
`rec`. Every other `list(T)` field prints as `(X …)`.

Field kinds used below: `string`, `int`, `number`, `bool`,
`bytevector`, `opt(T)`, `list(T)`, and the types of this section.
`bytevector` is a new opaque type of `chr/scheme.chr`.

#### Header

```
(header UNIT MODULE FLAGS (DEP …) (EXPORT …) EXTERNALS)
  UNIT, MODULE : string        -- GHC's unitString as the session sees it (Names, last bullet:
                                  "ghc-internal", "base-4.22.0.0-2cc2", "main", …) and module name
  FLAGS   ::= (flags LEVEL (ON …) (OFF …))
     LEVEL : int               -- 0, 1 or 2: the module's level after its OPTIONS_GHC pragmas (D113);
                                  GHC 9.14.1 has no optLevel, so it is llvmOptLevel, which every -O sets
     ON, OFF : string          -- the flags of the table below that are on / off, spelt -fNAME
                                  with NAME from GHC's fFlags; no flag is in both
  DEP     ::= (dep UNIT MODULE)      -- a directly imported module of any unit (imp_mods of tcg_imports),
                                     --   sorted by (unit, module)
  EXPORT  ::= (export NS NAME)       -- one per exported Name (availNames of mg_exports), NAME an e name
                                     --   of the Name's own module, sorted by (unit, module, occ, ns)
     NS   ::= nsvar | nsdata | nstc | nsfield    -- from the occ's namespace; sorted in this order
  EXTERNALS : bool             -- #t when the externals section was written
```

ON, OFF, the DEPs and the EXPORTs are strictly ascending, strings by
code point. Only the flags of the first two classes of §1.2 appear,
every one of them, on or off: the backend reads the header, never a
command line (D113). These are the flags:

| Class (§1.2) | Flags |
|---|---|
| 1 | `-fenable-rewrite-rules`, `-fexpose-all-unfoldings`, `-fignore-asserts`, `-fignore-interface-pragmas`, `-fomit-interface-pragmas`, `-fpedantic-bottoms`, `-funbox-small-strict-fields`, `-funbox-strict-fields` |
| 2 | `-fcross-module-specialise`, `-fspecialise`, `-fspecialise-aggressively`, `-fstrictness`, `-fworker-wrapper` |

Other candidates stay in the third class until M8's per-flag check
(D96): `-fexpose-overloaded-unfoldings`, `-fpolymorphic-specialisation`,
`-fspecialise-incoherents`, `-fdicts-strict`, `-fcpr-anal`,
`-fexcess-precision`. Adding one later changes goldens only, not the
schema. `-fno-cse`, `-fno-full-laziness` and `-fno-state-hack` are not
in the header.

There is one EXPORT per distinct Name: a Name that `mg_exports` has
twice (a pattern synonym exported as `T(P)` and as `pattern P`) gives
one. Two exports never have the same key: with DuplicateRecordFields
two fields of one label have different OCCs (Names, field selectors).

#### Names

```
NAME ::= (e UNIT MODULE OCC)    -- external: a top-level thing of some module; OCC : string
       | (l OCC N)              -- local: OCC : string, N : int, a serial
```

- A top-level binder of the module, and every reference to it, is an
  `e` name with its Name's module: the module's own, except GHC's
  `:Main.main`, whose module is `:Main` in unit `main` (so it does not
  clash with the user's `main`). The plugin makes
  `OCC` unique among the module's top-level binders. It first collects the occs of the External top-level
  names, the implicit bindings' binders included; then, in `mg_binds` order, each GHC-generated binder with an
  Internal name (`$dShow`, `$trModule`'s helpers, …) whose occ is
  taken gets the first of `_1`, `_2`, … that gives a free occ. Every
  occ assigned, kept or suffixed, is taken from then on. Two External
  top-level binders with one `e` name are a plugin error (D161).
- A record field selector's `OCC` is GHC's mangled
  `$fld:PARENT:LABEL` (`occNameMangledFS`), PARENT the type's first
  constructor or the pattern synonym: `(e "main" "M" "$fld:T:foo")`.
  GHC uses the same string in the selector's linker symbol. So with
  DuplicateRecordFields two `foo` fields get two names, and with
  NoFieldSelectors a field `x` and a function `x` differ (D164). A
  field's LABEL in declarations stays the plain label, and so does
  an `l` name (GHC names record update binders after fields).
- Every other binder (lambda, let, case, alternative, rule, unfolding
  and declaration binders, type and coercion variables) is an `l`
  name. **GHC uniques are never printed.** Serials are assigned per
  top-level entry: the k-th `l` binder printed in the entry (0-based)
  has serial k: the NAME of an `id`, `tybndr` or `cobndr` that is an
  `l` name; a top-level binder is an `e` name and is not counted. A
  variable refers to the innermost binding occurrence of the same GHC
  variable in scope (by Lint 1's scope rules, so in a `rec` a
  right-hand side may name a binder printed after it). So a local
  name is unique within its entry, two entries may reuse serials, and
  editing one binding leaves the text of the others unchanged (for
  M6's fingerprints). The reader checks the numbering.
- A name carries no namespace tag. The position decides: in an
  expression a name is an `Id`; in `tcon` a type constructor; in
  `tprom`, `acon`, `con`, `dfun` a data constructor; a constructor
  worker is the `Id` with the data constructor's name. The header's
  `export` entries carry the namespace, since there a name alone is
  ambiguous.
- Units are GHC's `unitString` as the session sees it. Wired-in units
  (`ghc-internal` and `rts` in GHC 9.14.1) appear under their wired
  name, every other unit under its full unit id (`base-4.22.0.0-2cc2`
  and `ghc-prim-0.13.1-60a4` with the installed GHC), the program's
  unit as `main`.

#### Representations

```
REP ::= lifted | unlifted
      | int | int8 | int16 | int32 | int64 | word | word8 | word16 | word32 | word64
      | addr | float | double
      | zero                    -- TupleRep '[]: State#, (# #), Proxy#, coercions
      | (tuple REP …)           -- an unboxed tuple, one entry per component (never empty: that is zero)
      | (sum REP …)             -- an unboxed sum, as GHC's ubxSumRepType slots: the tag's word slot first
```

The rep is computed from the `RuntimeRep` `r` of the binder's type
kind (`TYPE r` / `CONSTRAINT r`), recursively, never from
`typePrimRep`'s flat list: `BoxedRep Lifted` is `lifted`, `BoxedRep
Unlifted` is `unlifted`, the others as named; `TupleRep '[]` is
`zero`; `TupleRep rs` with `rs` not empty is `(tuple …)` with one rep
per component, `zero` components kept, so a 1-tuple is `(tuple r)`;
`SumRep rs` is `(sum …)` with GHC's `ubxSumRepType` slots, which print
as `lifted`, `unlifted`, `word`, `word64`, `float` or `double`.
`VecRep`, a levity-polymorphic kind (`BoxedRep` of a levity variable)
and a kind whose rep is not known (`typePrimRep_maybe` gives
`Nothing`) are plugin errors with the binder named (D162). This holds
for every binder the plugin converts. The template of a `RepPolyId`'s
compulsory unfolding is not converted (Binders, D175). The plugin
also checks the rep against GHC: flattened (tuples concatenated, a sum
as its slots, `zero` as nothing), it must equal `typePrimRep_maybe` of
the binder's type, else it is a plugin error naming the binder. It
compares flat lists only: tuple nesting, `zero` parts and the printed
names are covered by the fixture goldens (`Reps.hs`), not by it. This is
§7.3's vocabulary plus `tuple` and `sum`, which lowering flattens
(D89).

**Reps from types** (lowering, Note [Reps from types] in `(vhc backend
lower-env)`, D205). Erased Core has a rep on binders only. Where
lowering needs the rep of an arg, it reads it from the callee's TYPE,
from the kind of each param type (as Lint does). Reps of a callee's
params and result are read after substitution: type args instantiate
the `forall`s, and a `tcon`'s args instantiate its TCB binders. This
is scoped lookup with no rewriting. A `tcon` with fewer args than TCBs
has an arrow kind over its missing anon TCBs; a missing named TCB
gives an unknown rep. `TupleRep (': …)` is `(tuple …)` with zero
parts kept, and `SumRep` is `(sum …)` with GHC's slots. A con's rep
is read from its declaration's kind alone, with no substitution, so a
con of a levity-polymorphic data type is "unsupported in M2".

#### Binders

```
BNDR ::= (id NAME TYPE REP INFO)      -- a value binder; INFO : opt(info)
       | (tybndr NAME KIND)           -- a type variable; KIND is a TYPE
       | (cobndr NAME TYPE)           -- a coercion variable; TYPE is its ~# type
```

A binder whose GHC Id is a coercion variable (`isCoVar`: lambda
binders of wrappers, alternative binders of GADT equalities, of
`UnsafeRefl`, …) prints as `cobndr`, never as `id`.

A binder's multiplicity (GHC's `idMult`) is not exported: neither the
backend nor Lint checks linearity. For a lambda binder it equals the
lambda's arrow multiplicity; for case, alternative and let binders it is
in no exported type.

`INFO` is `#f` when every fact is the default (no pragma, no stable
unfolding), which is the case for almost every local binder. Rules are
not in `info`: they are module entries (below). Otherwise (D40):

```
(info PRAGMA UNFOLDING)
  PRAGMA    ::= #f | (pragma SPEC ACT SAT MATCH)       -- InlinePragma, #f when exactly (nopragma always #f funlike)
     SPEC   ::= inline | inlinable | noinline | opaque | nopragma
     ACT    ::= always | never | final | (before N) | (after N)    -- Activation, N : int
     SAT    : opt(int)                                 -- inl_sat
     MATCH  ::= conlike | funlike
  UNFOLDING ::= nounf
              | (unfolding SRC TOP GUIDANCE EXPR)      -- CoreUnfolding with a stable source only
                 SRC ::= srcuser | srcsystem | srccompulsory
                 TOP : bool                            -- uf_is_top
                 GUIDANCE ::= (unfwhen ARITY UNSAT BORING) | (unfifargs (DISCOUNT …) SIZE RES) | unfnever
                    ARITY, DISCOUNT, SIZE, RES : int; UNSAT, BORING : bool   -- UnfoldingGuidance's fields
              | (dfun (BNDR …) NAME (EXPR …))          -- DFunUnfolding: binders, dictionary constructor, args
```

`NoUnfolding`, `BootUnfolding`, `OtherCon` and a `CoreUnfolding` with
`VanillaSrc` print as `nounf`: they are recomputed. Occurrence info,
demand, CPR, arity, one-shot and CAF info are not exported (they are
results of GHC's analyses, or of ours). The cached flags
(`uf_cache`), `inl_src` and `IdDetails` (beyond `extid`'s kind) are
not exported, except that a `RepPolyId`'s compulsory unfolding is
`nounf` (below).

How GHC's facts map (D40):
- PRAGMA is the binder's `InlinePragma` (`idInlinePragma`). SPEC:
  `Inline` → `inline`, `Inlinable` → `inlinable`, `NoInline` →
  `noinline`, `Opaque` → `opaque`, `NoUserInlinePrag` → `nopragma`.
  ACT: `AlwaysActive` → `always`, `NeverActive` → `never`,
  `FinalActive` → `final`, `ActiveBefore _ n` → `(before n)`,
  `ActiveAfter _ n` → `(after n)`. SAT is `inl_sat`. MATCH: `ConLike`
  → `conlike`, `FunLike` → `funlike`.
- So `NOINLINE` gives `noinline never` and `OPAQUE` gives `opaque
  never`. A dfun has GHC's `dfunInlinePragma`: `nopragma always #f
  conlike`. A Typeable `$krep` has `neverInlinePragma`: `nopragma
  never #f funlike`.
- UNFOLDING comes from `realIdUnfolding`, so a loop breaker keeps its
  unfolding. SRC: `StableUserSrc` → `srcuser`, `StableSystemSrc` →
  `srcsystem`, `CompulsorySrc` → `srccompulsory`. GUIDANCE: `UnfWhen`
  → `unfwhen`, `UnfIfGoodArgs` → `unfifargs`, `UnfNever` → `unfnever`,
  fields in order.
- TOP is `uf_is_top` as GHC sets it, not the binder's level: an
  `INLINABLE` top-level binder has `#f`, a local `INLINE` binder `#t`.
- A `dfun`'s binders are `df_bndrs`, its NAME the dictionary
  constructor, its args `df_args` (type args too, as `tyarg`).
- A binder's unfolding template and `dfun` args are converted in the
  scope where the binder is bound. For a `rec` that is the whole
  group; otherwise it is the scope outside the binder. Ticks are
  dropped from them, as from right-hand sides.
- A default method `$dm…` has GHC's compulsory unfolding. A unary
  class's dfun has a `srcsystem` unfolding, not a `dfun`.
- *Imported unfoldings* (D233). A reference to an imported binder is
  a call to that binder. The plugin stops GHC's desugarer from
  inlining imported unfoldings: before the desugarer runs, it strips
  the unfolding of every imported Id at each `HsVar` of the module's
  bindings and rules. So `$cop = $dmop @T $dfun` stays a call, as in
  the class's own module (D175), and a `case` on an imported CAF stays
  a `case`. Kept: compulsory unfoldings other than `$dm` (magic and
  wired-in ids, `unsafeCoerce#`, `coerce`), ids with no binding,
  data-constructor workers and wrappers, class-op selectors, and
  `OtherCon` unfoldings (`realWorld#`, `proxy#`). Stable
  `INLINE` and `INLINABLE` unfoldings are stripped too. So the
  inlining of imported unfoldings no longer differs between `-O0` and
  `-O1`; the other `-O0`/`-O1` differences stay (D69: `dsImpSpecs`,
  rules, asserts, interface pragmas, unpacking and wrappers). Not
  covered: a `case`
  on a nullary imported pattern synonym, and the DFun branch of
  `exprIsConApp_maybe` (§14 item 42).
- A constructor wrapper has GHC's `dataConWrapperInlinePragma`
  activated in the final phase, `(pragma inline final #f conlike)`,
  and its `srcsystem` unfolding, whose template is also its
  right-hand side. A class-op selector has `#f`.
- A binder whose `IdDetails` is `RepPolyId` and whose unfolding is
  compulsory has `nounf` (D175). The only one with a binding is
  `unsafeCoerce#` in `GHC.Internal.Unsafe.Coerce`. Its right-hand side
  is the source's stub, `error "…not unfolded"`, and its INFO prints
  `(info (pragma inline always #f funlike) nounf)`. No other module's
  Core uses `unsafeCoerce#` (checked on the boot export: only `export`
  entries name it); GHC inlines it at its uses (SimpleOpt's `simple_app`, run by the
  desugarer). Our
  desugarer must do the same (§14 item 21).

#### Types

```
TYPE ::= (tv NAME)                       -- TyVarTy
       | (tapp TYPE TYPE)                -- AppTy
       | (tcon NAME TYPE …)              -- TyConApp of a type constructor (synonyms already expanded)
       | (tprom NAME TYPE …)             -- TyConApp of a promoted data constructor
       | (arrow FLAG MULT TYPE TYPE)     -- FunTy: flag, multiplicity, argument, result
            FLAG ::= tt | tc | ct | cc   -- FTF_T_T (->), FTF_T_C (-=>), FTF_C_T (=>), FTF_C_C (==>)
            MULT ::= many | one | (mult TYPE)
       | (forall BNDR VIS TYPE)          -- ForAllTy; BNDR is a tybndr or cobndr
            VIS  ::= required | specified | inferred
       | (tnum N) | (tstr STRING) | (tchar N)    -- LitTy; N : int (tchar: the code point)
       | (tcast TYPE CO)                 -- CastTy
       | (tco CO)                        -- CoercionTy
```

The plugin expands type synonyms (`expandTypeSynonyms`) before printing,
so the format has no synonym declarations (D88 lists none). Type
families stay as `tcon` applications. Kinds are types, and print with
synonyms expanded too: `Type` is `TYPE ('BoxedRep 'Lifted)`.

#### Coercions

```
CO ::= (co ROLE TYPE TYPE)       -- role, left type, right type
  ROLE ::= nominal | representational | phantom
```

A coercion is its summary (D158): GHC's structure (`sym`, `trans`,
axiom applications, `nth`, …) is not exported. Lint 3 (M7) checks
endpoints; a `full-coercions` plugin option is added if M7 needs more.
A documented deviation from GHC's Core (§6, first bullet).

#### Literals

```
LITERAL ::= (num REP VALUE)      -- LitNumber and LitFloat/LitDouble: REP is int, int8 … word64, float or double;
                                 --   VALUE : number, an exact integer in the type's range, or an exact rational
          | (bignat N)           -- LitNumber LitNumBigNat: N : int, >= 0
          | (char N)             -- LitChar: the code point
          | (string BYTES)       -- LitString: the literal's bytes, no terminator
          | nulladdr             -- LitNullAddr
          | (label STRING FOD)   -- LitLabel; FOD ::= isfunction | isdata
```

Every `Literal` constructor of GHC 9.14.1 is covered. `LitRubbish` is
rejected: it does not occur in desugared Core (D41); meeting one is a
plugin error. The range check (an `int8` in −128..127, a `word64` in
0..2⁶⁴−1, `float`/`double` any exact rational, a `char` or `tchar` in
0..#x10FFFF) is the reader's. The plugin checks the same ranges first,
so it never writes a file the reader rejects. An out-of-range literal
or code point, or a negative `bignat`, is a plugin error. GHC wraps
overflowed `#` literals (`300#Int8` is `44`), so Haskell source can't
produce one.

A `float`/`double` VALUE is GHC's exact `Rational` as the desugarer
keeps it, not rounded to the type: `0.1##` prints `1/10`, `1e40#`
prints 1 and 40 zeros. The backend rounds once, straight to the
literal's type, as `fromRational` does (ties to even, too large gives
±∞). A `float` must be rounded from the rational to binary32 directly,
not through a double: rounding twice can give a different result. A
Core literal can't be −0, NaN or ±∞: a `Rational` has none of them.
GHC itself drops the sign of `-0.0##`: a program compiled by GHC gets
+0 too, so nothing is lost. NaN and ∞ only come from computing, and we
export Core before any optimisation (D41).

In desugared Core `nullAddr#` is a variable of `GHC.Internal.Prim`,
not `nulladdr`: GHC inlines it later.

#### Expressions

```
EXPR ::= (var NAME)                          -- Var
       | (lit LITERAL)                       -- Lit
       | (app EXPR EXPR …)                   -- App, flattened: head then all arguments
       | (lam (BNDR …) EXPR)                 -- Lam, flattened: all consecutive binders
       | (let BIND EXPR)                     -- Let
       | (case EXPR BNDR TYPE (ALT …))       -- Case: scrutinee, case binder, result type, alternatives (may be empty)
       | (cast EXPR CO)                      -- Cast
       | (tyarg TYPE)                        -- Type, only in argument positions
       | (coarg CO)                          -- Coercion: an argument, a lam or let body, or an alternative's rhs (D172)
       | (fcall CONV SAFETY TARGET HEADER TYPE)   -- an occurrence of an FCallId (D88: a call node; below)
            CONV   ::= ccall | capi | primcall
            SAFETY ::= safe | unsafe | interruptible
            TARGET ::= (static STRING ISFUN) | dynamic    -- ISFUN : bool
            HEADER : opt(string)
BIND ::= (nonrec BNDR EXPR)
       | (rec (def BNDR EXPR) …)
ALT  ::= (alt ALTCON (BNDR …) EXPR)          -- GHC's order of alternatives kept: default first, then by tag or value
ALTCON ::= (acon NAME) | (alit LITERAL) | default
```

An `fcall` is an occurrence of an FCallId: the head of an `app`, or
alone for a call with no argument (D169).

- TYPE is the FCallId's type, closed (`inferred` foralls). For
  `ccall` and `capi` it is GHC's unboxed, state-passing type
  (`Double# -> State# RealWorld -> (# State# RealWorld, Double# #)`).
  For `primcall` it is the declared type, FFI-normalised (Foreign
  exports, below: a `CInt` is `Int32`) and quantified again.
- CONV: `CCallConv` and `StdCallConv` print `ccall` (GHC's
  typechecker turns stdcall into ccall on 64-bit); `CApiConv` prints
  `capi`; `PrimCallConv` prints `primcall`; `JavaScriptCallConv` is a
  plugin error.
- SAFETY: `PlayRisky` is `unsafe`; a `prim` import is `safe`.
- For `ccall` and `primcall`, TARGET is the CCallSpec's (its unit is
  not exported), `dynamic` when the first argument is the address.
  HEADER is `#f`, also when the declaration names a header.
- For `capi`, GHC replaces the static target by the label of a C
  wrapper it generates (`ghc_wrapper:N:UNIT:MODULE:CNAME`, z-encoded,
  N a per-module counter shared with foreign export names). That
  label is never printed: TARGET is `(static CNAME ISFUN)` of the
  declaration in `tcg_fords` (ISFUN `#f` for a `value` import) and
  HEADER its header. The plugin finds the declaration through the
  import: the call is in the import's binding, in its unfolding
  template, or in the `$wccall` worker these call (an Internal
  top-level binder). A capi call that no import owns is an internal
  plugin error. A capi `dynamic` import keeps GHC's target.
- The C types of GHC's capi stub (CTYPE names and headers of argument
  and result types, `const` for `ConstPtr`) are not exported (§14 item
  19, D169).
- An `&sym` import is no `fcall`: its binding holds `(lit (label CID
  FOD))`. A `"wrapper"` import's binding calls `createAdjustor` with a
  `ccall` `fcall` and the stub label, and has an `fwrapper` entry.

An `alit` can hold a `string` literal: Core allows it (on `Addr#`),
and the backend compares bytes. GHC rejects an `Addr#` string pattern
in source, so no fixture has one.

`Tick` is dropped: `Tick t e` prints as `e` (D162; `-g` and `-fhpc`
are non-goals). Ticks are removed from the whole right-hand side
before `app` and `lam` are flattened: `\x -> <tick> \y -> e` prints
`(lam (x y) e)`. Join points are demoted before printing (D91): no
binder or occurrence is marked. Core allows a non-recursive local
`let` of a type or coercion variable (`let a = Type ty`, `let c =
Coercion co`). The plugin substitutes them in GHC's Core (with GHC's
`Subst`), before it gives local serials (Names). So the format has no
such let, and each copy of a substituted type has its own binders.
Desugared Core already has none (`simpleOptPgm`).
The top-level bindings of the module are `BIND` entries, one per
line.

#### Type declarations

```
DECL ::= (data NAME (TCB …) KIND (CON …))           -- a data type, a data instance (R:…), a boxed tuple
       | (newtype NAME (TCB …) KIND CON AXIOM)       -- a newtype, a newtype instance (R:…); AXIOM : NAME of its coercion axiom
       | (class NAME (TCB …) KIND NSC CON UNARY)     -- the dictionary type: NSC : int superclass fields come first in CON;
                                                     --   UNARY : bool, #t for a unary class (isUnaryClassTyCon)
       | (family NAME (TCB …) KIND)                  -- a type or data family
       | (prim NAME (TCB …) KIND)                    -- a primitive type constructor (Int#, …), an unboxed tuple or sum (D165)
       | (abstract NAME (TCB …) KIND)                -- a tycon of an hs-boot file with no body; only in an extdecl (D170)
       | (axiom NAME ROLE NAME (BRANCH …))           -- CoAxiom: name, role, the family or newtype it is about, branches
TCB  ::= (tcb BNDR TCVIS)                            -- TyConBinder; BNDR is a tybndr
  TCVIS ::= anon | (named VIS)                       -- AnonTCB, NamedTCB; VIS as in forall
CON  ::= (con NAME TAG (BNDR …) (TYPE …) (FIELD …) TYPE WORKER (REPARG …) WRAPPER)
            -- TAG : int (1-based dcTag); the existential type and coercion binders (dcExTyCoVars);
            -- the theta (dataConTheta: equality spec and other constraints); the fields;
            -- the result type (dcOrigResTy); WORKER : NAME; the worker's arguments
            -- (dataConRepArgTys: unpacked fields already split); WRAPPER : opt(NAME)
REPARG ::= (reparg TYPE REP STRICT)                  -- one argument of the worker: its type, rep, and
            -- STRICT : bool, #t if GHC marks it strict (dataConRepStrictness: MarkedStrict; D166)
FIELD ::= (field MULT TYPE REP SRCBANG IMPLBANG LABEL)
            -- the field's multiplicity and type (dcOrigArgTys), its rep, the user's bang, GHC's decision,
            -- LABEL : opt(string)
  SRCBANG  ::= (srcbang UNP STR)   UNP ::= unpnone | unpack | nounpack    STR ::= strnone | strlazy | strstrict
  IMPLBANG ::= lazy | strict | unpacked                                   -- HsLazy, HsStrict, HsUnpack
BRANCH ::= (branch (BNDR …) (BNDR …) (BNDR …) (TYPE …) TYPE (N …))
            -- cab_tvs, cab_eta_tvs, cab_cvs, lhs, rhs, indices of incompatible branches
```

A declaration's `KIND` is its result kind (`tyConResKind`): the kind
after the `TCB` binders. The universal type variables of a constructor
are the declaration's `TCB` binders, in scope in `CON`. GHC's own
universals (`dataConUnivTyVars`) are not always the same variables
(for `GA :: b -> G b` it keeps `b`, while G's binder is `a`): the
plugin renames them to the `TCB` binders by position, as GHC's
interface code does. The backend
derives §8.1's representation from `data`/`newtype`/`class` (D89):
`IMPLBANG` is GHC's decision exactly (`dataConImplBangs`), including
`-funbox-strict-fields` and `-O0`'s refusal to unpack (the coercion of
`HsUnpack` is not exported), and the `REPARG`s are the worker's
arguments after that decision: the theta's equalities and
dictionaries, then the fields, an unpacked one split into its pieces.
`STRICT` is GHC's mark for each (`dataConRepStrictness`, one per
`REPARG`; the plugin checks the count).
`dataConImplBangs` gives `HsStrict` for a field `-O0` would have
unpacked, so `IMPLBANG` is `strict` there. A `type data` `CON`'s
`REPARG`s are its fields, with no theta (GHC's `dataConRepArgTys`).
A `class`'s `CON` has no theta: GHC's dictionary constructor has the
superclasses as its theta. Here the superclasses are the first NSC
fields. They are `many` and keep GHC's bangs, so the fields and the
`REPARG`s line up. A wired-in class (`~`, `~~`, `Coercible`, the
constraint tuples) has no bangs for its superclasses in GHC
(`pcDataConConstraint`). They get the ones `buildClass` would give:
`(srcbang unpnone strnone)` and `lazy`.

The **worker's type** is `forall` the `TCB` binders, `forall` the
existential binders, then one `arrow` per `REPARG` from its type, to
`(tcon NAME (tv U) …)`, NAME the declaration and U its `TCB` binders.
This is GHC's `dataConRepType` (its `forall`s are always the universal
then the existential variables); the `forall`s' `VIS` and the arrows'
flags and multiplicities are not given (Lint 2's business). Uses of a worker are checked
against it, since with an `unpacked` field or a theta the worker's
arguments are not the fields.

A unary class (one method and no superclass, or no method and one
superclass: Note [Unary class magic]) is a `class` with one
constructor of one field and no wrapper, as GHC sees it up to Core;
like GHC's CoreToStg (UCM1), the backend erases it, so the dictionary
is its field (§8.1, M2). Its selector's right-hand side is GHC's
`\ @a (d :: C a) -> sel @a d`, an application of itself
(`mkDictSelRhs`). UCM1 rewrites `sel @a d` to `d`, so the right-hand
side becomes `\d -> d`. The backend must do this for every
application of a unary selector, this one included; if it calls the
selector instead, it loops. It knows an own selector by its `dictsel`
mark (Class-op marks), whose CLASS is a `class` with `UNARY #t`. It
knows an imported one by its `extid`'s `classop` kind: the class is
the `tcon` that the TYPE's first arrow takes, after its `forall`s,
and its UNARY comes from the class's `extdecl`. An imported class op
whose class has no declaration is an error when it is applied. An
application of a unary class's worker (or a newtype's) to its field,
or of its op to a dictionary, is the field or the dictionary; further
args apply it, with the slots of the op's type. A `nonrec` top-level
binder whose right-hand side calls itself with exactly its own
parameters is a selector without a `dictsel` mark; the backend
rejects it (an internal error), since lowering it would loop.

A newtype constructor has no binding. Its worker and its wrapper, if
any (a newtype instance, a GADT-syntax newtype, or one with a
datatype context), have compulsory
unfoldings, which `simpleOptPgm` inlines before the plugin runs, so
neither occurs in an expression. Like GHC (`isBoxedDataTyCon`), the
plugin binds no newtype wrapper.

Tuples and `prim`:
- A boxed tuple's declaration is a `data` in the declarations of
  `GHC.Internal.Tuple`, and in the externals of every other module.
- An unboxed tuple or sum tycon is always a `prim` (D165), in the
  declarations of `GHC.Internal.Types` and in the externals of every
  other module. Its fields' reps are variables, which REP can't say.
  Its constructors are built in (the IR flattens them, D89), and their
  workers are `extid … worker` entries, whose type gives the arity.
- Other `prim` declarations (`Int#`, `TYPE`, …) are in the externals
  only.
- A representation-polymorphic newtype
  (`newtype N (a :: TYPE r) = MkN a`, UnliftedNewtypes) has a field
  with no REP: a plugin error, naming the type, the constructor and
  the field (§14).

Families and data instances:
- `family` covers open, closed and data families, and associated ones
  (printed right after their class). A closed family with no
  equations (GHC has none) and a built-in family
  (`BuiltInSynFamTyCon`: the TypeNats/TypeLits families, `MultMul`;
  GHC does its reductions itself) have no axiom; an open or data
  family never has one (its instances do).
- A data or newtype instance is a `data`/`newtype` named `R:…` (the
  rep tycon), with the rep tycon's `TCB`s. Its `CON`'s result type is
  the family application (`dcOrigResTy`, `D Int`), while the worker
  returns `R:…`. Every such `CON` has a WRAPPER: it casts by the
  instance axiom.
- An axiom's tycon is the family for an instance axiom (`D:R:…`), and
  the rep tycon for a newtype instance's own `N:R:…` axiom.

Not exported, as they only matter for typechecking: a datatype
context (`tyConStupidTheta`, DatatypeContexts; the wrapper drops its
dictionaries), roles, functional dependencies, `CTYPE`, `MINIMAL`,
default-method info, injectivity and associated type defaults (an
instance that uses one has its own `mg_fam_insts` entry).

Two constructors of a module with one `e` name are a plugin error.
Only a `type data` constructor can clash this way: it lives in the type
namespace, next to an ordinary constructor of the same name.

A `type data` declaration is a `data` with no flag. Its constructors
have a worker, which is never used, and no wrapper (Note [Type data
declarations], W0); the plugin never meets such a worker in an
expression, and Lint 1 does not check for it.

#### Externals

Written when the plugin runs with the `externals` option (always for
the boot export and the fixtures, D162). The header's EXTERNALS is
`#t` exactly then. Lint does not check a file without it: it prints
`vhc-core: PATH: no externals section: run the exporter with the
externals option` on stderr, goes on with the other files, and exits
with 2 at the end (D171). The plugin
options are `[OUTDIR, "externals"?, "verbose"?, "keep-going"?]`: the
options come after OUTDIR, in any order, each at most once. D167,
D174.

```
(extid NAME TYPE REP IDKIND)    -- an Id of another module that occurs as a var;
                                --   IDKIND ::= vanilla | worker | primop | classop (a class-op selector)
(extdecl DECL)                  -- a type constructor or an axiom of another module
```

`extid`:
- One per Id of another module that occurs as a `var` in any entry:
  bindings, unfolding templates, `dfun` args, rule args and right-hand
  sides, spec calls. A rule's HEAD alone gives none: Lint 1 does not
  scope HEAD. An FCallId is never a `var` (it is an `fcall`).
- One per worker of an unboxed tuple or sum constructor that an `acon`
  names, even when the worker is never a `var`: Lint 1 counts the
  `acon`'s binders by the worker's type (D165). In
  `GHC.Internal.Types` these workers are of the module itself. They are
  the only `extid`s of the module's own names.
- TYPE is the Id's type, synonyms expanded. REP is its rep. A type
  with no REP is a plugin error. Every function is `lifted`, so
  representation-polymorphic functions are fine.
- IDKIND comes from GHC's `IdDetails`:
  - `DataConWorkId` is `worker` (class dictionary constructors too);
  - `PrimOpId` is `primop`;
  - `ClassOpId` (methods and superclass selectors) is `classop`;
  - `VanillaId`, `RecSelId`, `DataConWrapId`, `DFunId` and `RepPolyId`
    are `vanilla`. This covers the magic Ids too (`realWorld#`,
    `lazy`, the error Ids);
  - `TickBoxOpId` and `WorkerLikeId` are plugin errors. The plugin
    runs before worker/wrapper, so no `$w` Id can be referenced.
- Primops are `extid`s of `GHC.Internal.Prim` with `primop`, so Lint 1
  needs no primop table (D162).

`extdecl`: the least set of type constructors and axioms of other
modules that is closed under naming. Lint 1 scopes the type and
constructor names inside `extid`s and `extdecl`s too. A `CON`'s
WORKER and WRAPPER are not scoped.
- The start: every tycon an entry names, kinds included (a `tcon`, the
  declaration that holds a `tprom`, `acon` or `dfun` constructor, an
  axiom's tycon), every tycon an `extid`'s TYPE names, and the tycon
  of every `worker` `extid`.
- Each `extdecl` adds the tycons it names: in its `TCB` kinds, KIND,
  `CON` binder kinds, theta, fields, result and `REPARG`s (a class's
  fields: superclasses, then methods), and in an axiom's branches.
- A newtype adds its axiom (its AXIOM names it). A closed family adds
  its axiom too.
- Never added unless something names them: instances and dfuns, the
  associated families of a class, the instance axioms of open and data
  families (`D:R:…`: coercions are summaries, so nothing names them;
  M7 decides), data-instance rep tycons, default methods, selectors.
- Synonyms are expanded and never printed. Primitive tycons are
  `prim`, wired-in ones too (`Int#`, `State#`, `TYPE`, `CONSTRAINT`,
  `~#`, and the unboxed tuples and sums, D165). `RuntimeRep`,
  `Levity`, `List` and the boxed tuples are `data`. `~`, `~~`,
  `Coercible` and `IP` are classes. `Any` is a `family` with no axiom.
- The module's own tycons are never `extdecl`s.
- An abstract tycon (from an hs-boot or hsig file: `data T`, a class
  with no superclasses, methods or associated types, or a closed
  family with no equations) is
  `(abstract NAME (TCB …) KIND)`: GHC has no constructors or
  equations for it there, so it has no `CON` and no axiom. It adds the
  tycons of its `TCB` kinds and KIND. Lint 1 takes a `tcon` of it; an
  `acon`, `tprom` or `dfun` of one of its constructors is an error (it
  has none). D170.

Order: the `extid`s by (unit, module, occ) of their NAME, then the
`extdecl`s by the DECL's NAME. An axiom's NAME is its own name, so
axioms and tycons are mixed. No name is there twice.

Own references are checked with or without the option. A `var` of
the module that is not a top-level binder must be the WORKER of a
`CON` of the module or an unboxed worker. A tycon of the module that
an entry names must be one of its declarations. Anything else is a
plugin error.

#### Class-op marks

```
(dictsel NAME CLASS N)   -- NAME: an own top-level binder that is a class-op selector;
                         -- CLASS: the own class declaration;
                         -- N: the 0-based index of the selected field in CLASS's CON
                         --   (superclasses first, then methods: classAllSelIds order,
                         --   mkDictSelRhs's val_index)
```

One per selector of each class of the module (`classAllSelIds`:
superclass selectors then methods), written with or without the
externals section. It is GHC's `ClassOpId` for own binders
(`isClassOpId_maybe`); imported selectors are `extid … classop`. The
`terminating` flag of `ClassOpId` is not exported (it is a function of
the field's type). The backend reads the mark, never the right-hand
side's shape, to know a selector (D196).

#### Rules and specialisation requests

```
(rule RNAME ACT HEAD (BNDR …) (EXPR …) EXPR AUTO ORPHAN)
   -- RNAME : string, ru_name; ru_act; HEAD : NAME, ru_fn; ru_bndrs; ru_args; ru_rhs; ru_auto : bool;
   --   ru_orphan : bool
(spec HEAD (BNDR …) EXPR PRAGMA NAME)
   -- D114, D168: the imported function; the pragma's binders; the desugared call of the pragma,
   --   lets of its evidence around (app (var HEAD) args…); the pragma (spe_inl); the name of the copy
```

GHC keeps rules in two places: on the binders' IdInfo (rules whose
head is a binder of the module) and in `mg_rules` (the others). The
plugin prints both as module `rule` entries, so every rule is in one
place in one form. `ru_rough`, `ru_origin` and `ru_local` are derived,
not exported. A `BuiltinRule` is a plugin error, except the `Class
op …` BuiltinRule of every class-op selector (`mkDictSelId`), which
is not exported: class-op selection is a built-in of the
simplifier-lite (§7.2). A rule whose head is not a top-level binder
is a plugin error too (a `SPECIALISE` on a `where` or `let` function
puts one on that local binder; `rule`'s `HEAD` can only be an `e`
name), naming the binder (§14). The binding GHC builds for an
imported `SPECIALISE` (`dsImpSpecs`, an Internal `$s…` binder) and
its `USPEC` rule are not exported (D114, D168). The plugin finds them
without using names: a rule of `mg_rules` whose head is a function of
`tcg_imp_specs` and whose right-hand side is headed by an Internal
top-level binder of `mg_binds`; that binder is the copy. Every user
top-level binder is External by desugaring, so a user rule on an
imported function stays. A remaining reference to a copy is a plugin error.

- HEAD: for a rule on a binder of the module, the binder's own `e`
  name (an Internal binder gets its suffixed occ, as under Names);
  for a rule of `mg_rules`, the `e` name of `ru_fn`.
- AUTO is `ru_auto`: `#f` in desugared Core. ORPHAN is `isOrphan
  ru_orphan`.
- Ticks are dropped from the args and the right-hand side.
- A `SPECIALISE` on a function of this module gives an ordinary
  binding of GHC's Internal `$s…` copy, and a rule on the function,
  with GHC's name (`"USPEC f @Int"`).

A `SPECIALISE` on an imported function is a `spec` (D114, D168):

- One `spec` per `TcSpecPrag` of `tcg_imp_specs`, in that order
  (the reverse of source order in GHC 9.14.1). An old-form pragma `f :: t1,
  t2` gives two. In GHC 9.14.1 a pragma with one signature is the new
  form.
- HEAD: the `e` name of the imported function.
- BNDRs: for the new form `spe_bndrs` after zonking (type variables,
  a wildcard's one included, and the quantified evidence); for the
  old form the `collectHsWrapBinders` of the wrapper. Both in
  `scopedSort` order. BNDRs can hold evidence the call does not use (GHC
  adds the superclasses of an unsolved constraint): the specializer
  keeps those free in the call and splits the lets, as `dsSpec_help`
  steps S1–S5 do.
- EXPR: the pragma's call, desugared by the plugin in
  `typeCheckResultAction` (`initDsTc`), as `dsSpec` does (rewrite
  rules off, unspecables zapped), ticks dropped, not simplified. It
  is lets of evidence around `(app (var HEAD) args…)`: the old form's
  dictionaries are bound in the module's top-level evidence
  (`tcg_ev_binds`), so the bindings the call needs come first, in
  dependency order: a `let` of a `nonrec` each, or one `let` of a
  `rec` for a recursive group. After the lets and casts it must be an app of
  HEAD, else a plugin error.
- PRAGMA: `spe_inl` as written (`#f` for a plain pragma). Merging it
  with the function's own pragma (GHC's `specFunInlinePrag`, Note
  [Activation pragmas for SPECIALISE]) is the specializer's job.
- NAME: `(e UNIT MODULE "$s"++OCC)` of this module, made free with
  the `_N` rule after every top-level occ is taken, in `spec` order:
  two on `f` give `$sf` and `$sf_1`. No entry binds it.
- Every pragma of `tcg_imp_specs` gives a `spec`, also one GHC's
  desugarer drops as useless (`checkUselessSpecPrag`): our specializer
  decides. GHC drops earlier, before `tcg_imp_specs`, a pragma for an
  import with no unfolding (a warning) and all of them at `-O0` or
  without code generation, so those give nothing (D69).

#### Foreign exports

```
(fexport NAME TYPE CNAME CONV)     -- foreign export: the exported Id, its type, the C name, ccall | capi
(fwrapper STRING TYPE CONV)        -- the stub of a foreign import "wrapper": the label the Core passes to
                                   --   createAdjustor (a (lit (label …)) occurrence), the wrapped type, the convention
```

Both come from the typechecker's foreign declarations (`tcg_fords`),
not from GHC's stub text (D61, D62). Order: all `fexport` entries,
then all `fwrapper` entries, each in `tcg_fords` order (Files). The
backend generates the C side. D169.

- `fexport` NAME is `fd_name`: GHC's stable binding
  `$fstableZC<N>ZC<UNIT>ZC<MODULE>ZC<OCC>`, a top-level binder of the
  module with no unique. It is not the user's function: its
  right-hand side applies that function at the export's type,
  dictionaries included. TYPE is the right side of `fd_e_ext`, as
  `dsCFExport` uses it. CNAME is the C name. CONV is `ccall` (stdcall
  too) or `capi`; a `prim` or `javascript` export is a plugin error
  (GHC rejects both first).
- `fwrapper` STRING is the one `(lit (label … isfunction))` in the
  import's binding, GHC's `zEncode(moduleStableString ++ "$" ++
  name)`: no unique. TYPE is the wrapped type `ft` of `ft -> IO
  (FunPtr ft)`, from the left side of `fd_i_ext`, under the import's
  foralls, so it is closed. CONV is `ccall` (a capi wrapper is a parse
  error).
- An `fwrapper` exists only for a wrapper import whose binding is in
  the module (GHC drops an unexported, unused one).
- Every type is FFI-normalised as GHC's `normaliseFfiType`: synonyms,
  families and newtypes whose constructor is in scope are expanded
  (`CInt` is `Int32`), `IO` and `FunPtr` stay, foralls are kept.

#### Core Lint level 1 (D159)

Lint 1 reads one module with its externals and reports the
violations (at most 20 per file, below) of:

1. **Scoping.** Every `(var NAME)` is bound. An `l` NAME refers to
   the binder with the same serial and `OCC`. That binder must be an
   `id` in scope: a `lam`, `let`, case, alternative, rule, `dfun` or
   `spec` binder. An `e` NAME is a top-level binder of the module, an
   `extid`, or the WORKER of a `data` or `class` `CON` of the module.
   A `spec`'s NAME and a newtype's WORKER bind nothing. Every
   `(tv NAME)` (in an expression, a type or a coercion's endpoints) is
   an `l` NAME whose binder is a `tybndr` in scope: of a `lam`,
   `forall`, `TCB`, `CON` existential, BRANCH, alternative, rule,
   `spec` or `dfun`. Coercion variables have no occurrences
   (coercions are summaries, D158): only their `cobndr`s are checked,
   for the numbering. Every `tcon` names a declaration or `extdecl`
   that is not an `axiom`. A `tprom` or `dfun` NAME names a `CON` of
   a declaration or `extdecl`. An `abstract` has no `CON`s. An `acon`
   names a `CON`, or a `worker` `extid` whose type's result is a
   `prim` tycon (an unboxed tuple or sum worker, D165). A `newtype`'s
   AXIOM names an `axiom`, and an `axiom`'s tycon names a `family` or
   `newtype`. The `tcon`, `tprom`, `acon` and `axiom` rules hold
   inside `extid`s and `extdecl`s too. A `worker` `extid` names a
   `CON` of a declaration, or its type's result is a `prim` tycon (an
   unboxed worker). A `rule`'s or `spec`'s HEAD and a `CON`'s WORKER
   and WRAPPER are not scoped (see "Not checked" below).

   **Scopes.** Top-level binders are in scope in every entry, a
   `nonrec` one's own right-hand side included. In a local `let`, a
   `nonrec` binder scopes over the body only. A `rec`'s binders scope
   over every right-hand side, every unfolding and the body. A
   binder's TYPE, KIND and INFO don't see the binder itself. In a
   `rec` they see the whole group. A case binder scopes over the
   alternatives, not the scrutinee. A `forall`'s binder scopes over
   its body. Binder lists bind left to right, so a later binder's type
   sees the earlier ones:
   - `lam` and alternative binders (`\ @a (x :: a)`, a GADT's
     existentials); an alternative's binders scope over its body only;
   - `TCB`s, over the KIND and the `CON`s;
   - a `CON`'s existentials, over its theta, fields, result and
     `REPARG`s only;
   - a BRANCH's binders, then eta binders, then coercion binders, over
     its lhs and rhs;
   - rule binders, over the args and right-hand side;
   - `spec` binders, over the call;
   - `dfun` binders, over the args.

   **Foreign entries.** An `fexport` NAME is a top-level binder of the
   module. An `fwrapper` STRING is the label of a
   `(lit (label STRING isfunction))` in some entry of the module. The
   TYPEs of `fcall`, `fexport` and `fwrapper` are scoped like any
   type, so they are closed and their tycons are declared. D171.

   **Class-op marks.** A `dictsel`'s NAME is a top-level binder of the
   module and its CLASS a `class` declaration of the module; N is below
   the CON's field count; the binder's TYPE, after its leading
   `forall`s, is an `arrow` (`ct` or `cc`) from `(tcon CLASS …)`; one
   mark per NAME and one per (CLASS, N) (not checked again for a NAME
   marked twice). Lint checks the class of the selector type, not that
   its result is the type of field N: only hand-written Core can get
   that wrong, as the plugin makes the marks and the selector bindings
   from one list. For the same reason Lint does not check that every
   selector is marked. D196.

   **One name, one thing.** Each of three namespaces declares a name
   once:
   - value names: the module's top-level binders, `spec` NAMEs, the
     WORKERs of the module's own `data` and `class` `CON`s, and
     `extid` NAMEs;
   - type-level names: the NAMEs of declarations and `extdecl`s,
     axioms included;
   - constructor names: the `CON` NAMEs of declarations and
     `extdecl`s.

   A name is of the module when its UNIT and MODULE are the header's.
   The names the module declares are its own (D161): its top-level
   binders (GHC's `:Main.main` aside), its `spec` NAMEs, and its
   declarations' NAMEs, `CON` NAMEs and WORKERs. A `spec`'s NAME is a
   name that no entry binds (it is a binder of the request): it is a
   value name, but a `var` of it is unbound. An `extid` of the module
   is an unboxed tuple or sum worker (kind `worker`, its type's result
   a `prim` tycon, D165). An `extdecl` of the module is an error: its
   own tycons are declarations. Serials follow the numbering rule (the
   reader checks it, D163). Each mistake is reported once here too: a
   `worker` `extid` that U1 or the declaration rules already reported
   is not reported again, and an own `extid` or `extdecl` gives one
   diag. D171.
2. **Arity and positions.** The head of `(app F ARG …)` has a known
   type in these cases:
   - a `var` of an `id` in scope: the `id`'s TYPE;
   - a `var` of a top-level binder or an `extid`: its TYPE;
   - a `var` of the WORKER of a `data` or `class` `CON` of the module:
     the worker's type (Type declarations above);
   - an `fcall`: its TYPE.

   Other heads are not checked. The arguments follow the head's
   type's binders, left to right: a `forall` over a `tybndr` takes a
   `tyarg`, a `forall` over a `cobndr` takes a `coarg`, an `arrow`
   takes a value or a `coarg` (an equality in a GADT worker's theta is
   an `arrow` from a `~#` type). Any other type form ends the check:
   the type runs out. There is no substitution, and an instantiated
   variable may be a function.

   A constructor worker, a `primop` `extid` and an `fcall` are also
   counted. The arguments at the head's type's leading `forall`s are
   its type arguments. There are never more of them than those
   `forall`s, and no `tyarg` follows them. There may be fewer only
   when no value argument follows: GHC's eta reduction turns
   `\ @b -> MkT @a @b` into `MkT @a` (D171). After the type arguments
   come at most as many arguments as the `arrow`s that follow. If the
   type after those arrows is a `tv`, any number may follow:
   `raise#`, `tagToEnum#` and four more primops return a bare variable
   (D171). No other over-application is an error: vanilla ids may
   return functions, and lowering saturates primops and foreign calls
   (§7.3). A `dfun`'s args are checked as an application of its CON's
   worker. A worker or primop used at a polymorphic type
   (impredicative instantiation) would break the count; only
   `GHC.Internal.Magic.Dict` enables `ImpredicativeTypes`, so this is
   a known risk; the boot export lints that module clean (M1).
   `tyarg` occurs only as an argument of `app`, `rule` and `dfun` (a `spec`'s call is an
   `app`). So does `coarg`, which may also be the body of a `lam` or
   `let` or an alternative's right-hand side: the superclass selectors
   of `~`, `~~` and `Coercible` are `case d of Eq# co -> (coarg …)`
   (D172). The rule is local to each position: a `let` body is fine
   even inside a scrutinee. A `coarg` there has the rep `zero`, as a
   `cobndr` case binder (for the backend: Lint doesn't compute it);
   that its CO's type is an equality is Lint 2's. Anywhere else (a
   `let`'s or top-level right-hand side, a scrutinee, an `app` head, a
   `cast`, an unfolding template, a `rule`'s right-hand side, a
   `spec`'s call) it is an error. The message is "coarg outside an
   argument position" there too.

   **Alternatives.** A `case` keeps GHC's order. A `default` comes
   first and has no binders. The other alternatives are strictly
   increasing: `data` and `class` `acon`s by CON TAG, and `alit`s by
   GHC's literal order (`cmpLit`). That order is:
   - `char`, by code point;
   - `bignat`, then the integer `num`s by REP (`int` … `int64`, then
     `word` … `word64`), each by value;
   - `string`, by bytes (lexicographic);
   - `nulladdr`;
   - `float`, then `double`, by value;
   - `label`, by text.

   A `prim` `acon` has no TAG: it occurs at most once. An `alit` has
   no binders. A case with an `alit` has a `default`. A `case` may
   have no alternatives (empty case).

   An `acon` needs the case binder's TYPE to be a `tcon` application
   of a `data`, `class` or `prim` declaration. An `acon` of a
   `newtype`'s constructor is an error, and so is one on a case binder
   of another type form or of a `family`, `newtype` or `abstract`
   tycon (D170). A data instance is matched through its `R:…` tycon,
   after a cast. For a `data` or `class` tycon, the `acon` names one
   of its `CON`s and binds that `CON`'s existential binders, in order
   and of the same sort (`tybndr` or `cobndr`), then one binder per `REPARG`: a `cobndr` when
   the `REPARG`'s type is a `~#` or `~R#` `tcon`, an `id` otherwise.
   For a `prim` tycon (an unboxed tuple or sum, D165), it names a
   worker `extid` whose type's result is that tycon, and binds one
   `id` per `arrow` after that type's `forall`s (no `REPARG` rule). An
   `alit` occurs only when the case binder's rep is one of `int` …
   `word64`, `addr`, `float` or `double`. A `cobndr` case binder (a
   case on an equality, D171) has its TYPE and the rep `zero`.

   Each mistake is reported once. A check that needs an earlier one
   is skipped when that one fails; an `acon` that names nothing is
   item 1's mistake. A wrong case binder is reported at its first
   alternative only.
3. **Representations.** Every `id` has a rep (the schema has no `id`
   without one). A literal's rep is `num`'s `REP`; `word` for `char`;
   `addr` for `string`, `nulladdr` and `label`; `unlifted` for
   `bignat`. An `alit`'s literal has the case binder's rep. The `id`
   binders of a `data` or `class` alternative have the reps of their
   `REPARG`s, in order. The case binder's rep equals the scrutinee's
   when the scrutinee is a `var` or a `lit`. A `var` of an own worker
   has the rep `lifted` if its `CON` has a `REPARG`; else the rep
   comes from the declaration's KIND (`TYPE` or `CONSTRAINT` of
   `BoxedRep Lifted` is `lifted`, of `BoxedRep Unlifted` is
   `unlifted`). For any other KIND the rep is unknown and the case
   binder check is skipped. The binders of a `rec`, top-level or
   local, are `lifted`. GHC also allows an unlifted `rec` join point
   and a top-level `rec` bound to an `Addr#` string; neither occurs
   in desugared Core, which is what the plugin exports. A local `nonrec` binder whose rep is neither `lifted` nor
   `zero` is not bound to a `lam` with an `id` binder (the let/app
   invariant's shape; its evaluation is Lint 2). `zero` binders (D29)
   are exempt from these two rules and allowed anywhere.

   As in item 2, each mistake is reported once. The `REPARG` reps are
   checked only when the alternative's binders are right, and a
   literal's rep only when its case binder may have an `alit`. A case
   binder whose rep is not the scrutinee's is reported there only, not
   again at its `alit`s. When the scrutinee is not a `var` or a `lit`,
   a literal whose rep is not the case binder's is reported at the
   first such `alit` only.

Not checked (Lint 2, M5): the types of arguments, results, scrutinees
and alternatives; coercion endpoints (Lint 3, M7); multiplicities;
kinds. Also not checked: the header's EXPORTs and DEPs (synonyms and
pattern synonyms have no entry, so an export can't be resolved); a
`rule`'s or `spec`'s HEAD; the WORKER and WRAPPER names of `CON`s;
uses of a `type data` worker; an application whose head is not a
`var` or `fcall`, and an unapplied worker or primop.

Lint reports at most 20 diags per file, as the reader (D163): the
first 20 it finds, in its order of checking (not the file's), printed
sorted by line, then column. A diag is `PATH:LINE:COL: error:
MESSAGE`, lowercase with no final period; names in messages are
printed canonically. LINE is the entry's line, known from its place in
the file: line 1 is the format line, line 2 the header, then the
entries of each section in file order, one per line. COL is the column
of the offending datum. Lint keeps the path of child indices from the
entry down to it: a form's head is child 0 and its field i child i, a
spliced tail's items follow the fields, and a list's items are its
children from 0. For a diag only, it prints the entry again and walks
the path over it, so COL is a column of the canonical text: the file's
only if the file is canonical. `bin/vhc-core lint FILE…` reads and
lints each file; `bin/vhc-core check --lint FILE…` checks the round
trip first, so there COL is always the file's. A file
with no diag gives `PATH: ok` on stdout. Exit status as D135: 0; 1 for
any diag; 2 for usage, a missing, unreadable or non-UTF-8 file, an
internal error, or a file with no externals section. D171.


## 7. Backend

### 7.1 Pipeline

```
Core ──(simplifier-lite)──▶ Core
     ──(lowering: type erasure, ANF, representations)──▶ IR
     ──(join points)──▶ IR ──(IR lint)──▶ IR
     ──(demand analysis, worker/wrapper, cheap eagerness, thunk analysis)──▶ IR
     ──(codegen)──▶ Scheme code ──▶ Chez object
```

Optimizations that need types or Core-level information (dictionaries,
`RULES`, unfoldings from interfaces) run on Core. Analyses about
evaluation and allocation run on the IR.

From M2 (`vhc-backend compile`, Note [Lowering in compile] in `(vhc
backend main)`): `try-lower-vcore` lowers a module and runs the
join-point pass (`(vhc backend join-points)`, §7.3 "Join points");
then the IR lint (`(vhc backend ir-lint)`, §7.3 "IR lint") checks it.
The lint is codegen's input contract: any later IR pass runs it after
itself. The simplifier-lite and the IR analyses are later
milestones.

### 7.2 Simplifier-lite

**Phases** (D40). GHC's phase protocol is kept: rules and
`INLINE`/`NOINLINE` pragmas carry activations (`[1]`, `[~1]`, …), and
`base` relies on them to sequence rules that are inverses of each other
(e.g. `"map"` `[~1]` rewrites `map` into `build`/`foldr` form for
fusion; `"mapList"` `[1]` rewrites leftovers back into `map`; both active
at once would loop). The simplifier-lite runs **phases 2, 1, 0** with
GHC's activation semantics, except that GHC's initial "gentle" phase is
merged into phase 2 (D56). Three phases are the minimum that respects
`base`'s activations, and GHC's default.

**The merged phase** counts as phase 2, a documented deviation:

- `[2]` activations are active in it (GHC delays them until after the
  initial phase);
- activations limited to the initial phase (`[~2]`) never fire; they
  are optimization hints, and the compiler warns when it ignores one
  (`base` has none);
- at each call site, **rules are tried before inlining**. This gives
  `base`'s `NOINLINE [2]` pragmas (`gcd`, `lcm`, `(++)`, `fromRat`, …,
  GHC's Note "Allow time for type-specialisation rules to fire") their
  purpose within one traversal: rules at a call site fire before the
  function is inlined.

M5 checks that `base`'s rules fire as expected on group A and on S7.
Fallback, if they do not: a real initial phase before phase 2 (four
traversals minimum, exact GHC semantics).

**Iterations.** At least **one traversal per phase**, with a budget.
The number of iterations per phase is a tuning knob: it is increased
only as long as the result stays within the target (§1.1, measured by
the figure of merit M). GHC, by comparison, iterates each simplifier
run to a fixed point (up to 4 iterations) and runs the simplifier again
after specialisation, float-out, demand analysis and worker/wrapper and
CSE: dozens of full traversals at `-O1`. One traversal still completes
rule chains such as `sum (map f xs)` → `"map"` → `"fold/build"`, since
a rule's result is simplified immediately; what it misses is
information exposed later in the same traversal (H2; on `Generic` code,
S7).

Required:

- case-of-known-constructor, beta reduction, let floating where trivial;
- method selection on known dictionaries;
- inlining of small functions, data constructor wrappers and `INLINE`
  functions, using unfoldings from interfaces (worker/wrapper splits are
  made and used on the IR, not here: §7.4);
- `RULES` (needed for `foldr`/`build` fusion and for `vector`/`text`
  stream fusion; for the latter rules alone may not be enough: H11,
  S13);
- `SPECIALISE` pragmas, which arrive as a specialised binding plus a
  rule, or as a request when the function is imported (§6, D114);
- **automatic specialization** of overloaded functions, with GHC's
  scope (below).

**Specialization** (D85). `ghc -O1`, which R is measured against,
specializes overloaded functions; inlining small functions does not
replace this for the recursive or large ones, which is what monadic
loops are. Same scope as GHC's specializer:

- when an overloaded function is called with **known dictionaries** and
  its definition is available (the same module, or an imported function
  with an `INLINE` or `INLINABLE` pragma, as GHC's `canSpecImport`,
  D95), a **copy** is made with the dictionaries substituted, and
  the call is redirected to it; calls inside the copy are specialized
  in turn;
- copies are shared within the module, and each comes with a **rule**
  from the original call to the copy, **exported in the backend
  interface** (§9.2), so dependent modules reuse a copy instead of
  making their own, when they consult its module (§9.2, D118). A copy's name is **deterministic**: derived from
  the original function and a hash of the type and dictionary
  arguments, never from a counter, so an unrelated edit does not
  rename copies and change fingerprints (D98);
- the copies are ordinary bindings: they go through the simplifier-lite
  phases with the rest of the module, where method selection and
  inlining use the now-known dictionaries.

An imported function without a pragma is not specialized, even if its
unfolding is in the interface (D95): if it is small and not recursive
it is inlined, which exposes the dictionaries as well; otherwise GHC
does not specialize it either, so R does not depend on it. The wider
scope (any unfolding) is enabled by GHC's own flag,
`-fspecialise-aggressively` (§1.2, D96), not by `-O2`, and is one of
S12's variants.

The difference from GHC is not in the specializer but in what follows
it: GHC's pipeline passes over the copies a dozen times or more, ours
three times (one traversal per phase). Their cost is that of any extra
code (H2); so is the limit on how well they are optimized. Two points
are open and decided by spike S12 (H9):

- **Where copies are created.** A pass before phase 2, as GHC's
  (simpler; desugared Core already shows dictionary arguments at
  monomorphic call sites), or on demand when the simplifier meets a
  call with known dictionaries (catches calls that only appear after
  inlining).
- **Whether specialization is enough.** A loop in `StateT s IO`
  written against `Monad m` becomes `StateT`'s own code once
  specialized, but it is a tight loop only if its state-passing lambdas
  are merged, which GHC does by arity analysis and eta-expansion (and
  then unboxes the state by worker/wrapper). The list above has
  neither; without them the loop may still allocate a closure per
  bind.

Rationale: without dictionary elimination and specialization,
type-class-heavy code (`mtl` stacks, `Generic`-derived instances) can
be 10–100× slower, and `base` itself is written assuming GHC's
optimizer.

### 7.3 Lower IR

Untyped, ANF, with explicit thunks and forcing.

```
atom  ::= x | literal
        | str INDEX                  -- a string literal: an index into the module's table
        | void                       -- the zero-width dummy
rhs   ::= fun (x₁ … xₙ) e KNOWN_CALLS  -- function, manifest arity n ≥ 1 (zero-width params count, see below);
                                     --   KNOWN_CALLS: the D101 mark
        | thunk e                    -- suspended computation
        | con C (atom …)             -- constructor application (never a thunk), one atom per
                                     --   flattened REPARG leaf
        | pap f (atom …)             -- known partial application
        | string INDEX               -- a top-level Addr# string, at top level only
top   ::= top x rhs
module ::= module UNIT MODULE LEVEL (export …) (decl …) (top …) (bytes …)
                                     -- the last: the string table
e     ::= atom
        | call f (atom …)            -- known function, saturated
        | apply x (atom …)           -- unknown function (eval/apply)
        | prim op (atom …)           -- primop / foreign call, always saturated, with GHC's attributes
        | let x = rhs in e           -- allocation
        | letrec (x = rhs)… in e
        | eval x = e in e            -- strict binding: evaluate to WHNF, then bind
        | case atom of alts          -- scrutinee already in WHNF
        | join j (x …) = e in e  |  jump j (atom …)
        | joinrec (j (x …) = e)… in e   -- recursive join points (D91)
        | values (atom …)            -- unboxed tuple return
        | let-values (x …) = e in e
```

Every variable carries its **representation**, derived from GHC's
`RuntimeRep` (lifted, unlifted, `Int`, `Word`, `Int8`…`Int64`,
`Word8`…`Word64`, `Double`, `Float`, `Addr`, zero-width). Lifted
variables carry a **known-evaluated** flag (after a `case`/`eval`, or
proven by strictness); a known-evaluated variable is never forced.

**Results are in WHNF** (D123). The body of a `fun` and of a `thunk`
always yields a value in weak head normal form, as in GHC. A lifted
variable in tail position that is not known-evaluated is therefore
forced there (a tail call to `force-thunk`, §8.2). Consequences: the
variable bound by `eval x = call …` is known-evaluated, so a caller
never tests a result; and the value stored in an evaluated thunk is
never itself a thunk. A `let-values` binder is known-evaluated only
when it is not lifted: the lifted parts of an unboxed tuple may be
thunks (`IO`'s `return`, `readMutVar#`), and `values` does not force
them (D206).

**Zero-width parameters and arity** (D29). Logical arity is Core's value
arity, after flattening unboxed tuples (below): zero-width parameters
(`State#`, `Proxy#`, coercions) count. A
zero-width parameter is kept as a **dummy argument** (the fixnum 0)
unless every call of the function is a known saturated call (D53):

- W/W workers (§7.4), called only by their wrapper and by rewritten call
  sites;
- local functions used only in call position (they do not escape) and
  join points;
- with `-whole-program`, top-level functions whose callers are all
  known to the whole-program pass (§9.3).

There, zero-width parameters are dropped, but **at least one parameter
is always kept**, so that a function never becomes a 0-ary procedure.
Joins are the exception: codegen may drop all their zero-width
parameters, and a join may be 0-ary, since it is never a value (§7.3
"Join points", D207).
**The drop is a decision of codegen, not an IR transformation**
(D101): in the IR every function keeps all its zero-width parameters
and every call all its zero-width arguments, and IR passes only mark
the functions whose calls are all known and saturated. Codegen then
omits the parameters and the matching arguments. A call to a worker
therefore still consumes and produces its state token in the IR
(below), like any other effectful operation.
Exported top-level functions (wrappers included) always keep their
dummies. Without the dummy, `\r s -> body` (e.g. `ReaderT r IO`) would become a 1-ary
procedure, and the partial application `f r` would run the effects
instead of returning an action. In particular, `IO a` is a 1-ary
procedure taking the dummy state argument, not a 0-ary one.

**State tokens and effects** (D33). `State#` variables are **kept in
the IR** as zero-width variables and erased only by codegen. Every
effectful operation consumes and produces a state token, so the order of
effects is a data dependency that no IR pass can break: a pass cannot
reorder two effects, nor drop an effect whose output state is used.
For what a state token does not cover, every `prim` node carries
**GHC's own primop attributes**: `effect` (`NoEffect`, `CanFail`,
`ThrowsException` or `ReadWriteEffect`; Note [Classifying primop
effects]) and `out_of_line`, taken from the pinned `primops.txt.pp`,
not from our own classification. Foreign calls always count as
`ReadWriteEffect`, `unsafe` imports included (as GHC).

**Unboxed tuples and sums** (D89, D206). Lowering flattens them by
type, as GHC does before code generation (Unarise; Note [Unboxed
tuples] and Note [Unboxed sums] in `(vhc backend lower)`). No IR
variable has a tuple or sum rep. **Arity is counted after
flattening.** Definitions and call sites flatten by type, so both sides
always agree, unknown calls included.

- A binder or parameter of `tuple` rep becomes one variable per leaf
  component, `zero` leaves included. Those are zero-width variables,
  erased by codegen (D33), so the width is the same count the
  interface's `fun N` uses. `(# #)` is `zero`: the atom `void`.
- A tuple is returned with `values` of its leaves and bound with
  `let-values`; `values` atoms are never forced. A `case` on a tuple
  has no case node. A known function's arity counts Core params, so an
  over-application splits by Core args, never inside a tuple.
- A con's atoms are the flattened leaves of its REPARGs, zero ones
  included, and an acon's binders are flattened the same way. A lifted
  leaf of a strict tuple or sum REPARG is lazy.
- An unboxed sum is GHC's `ubxSumRepType` slots (Note [Unboxed sum
  slots] in `(vhc backend rep)`): the `(sum …)` REP's slots, the
  tag's word slot first, then the merged field slots. A sum binder or param is one variable per
  slot.
- A value of alternative K is the tag `(num word K)` (K from 1), then
  each non-zero field leaf in the slot `layoutUbxSum` gives it, cast to
  the slot's rep by a rep-changing `eval` of an atom (the identity in
  Scheme). Unused slots hold `0` of the slot's rep. A lifted or
  unlifted one holds `void` cast to the slot's rep: `eval c = (atom
  void) in …`, `c` fresh and evaluated. So a `void` in `values` is
  always a zero leaf (D214). Zero leaves have no slot.
- A `case` on a sum is a `case` on the tag with `num word` literal
  alternatives; with no default, the first becomes the default. A lone
  default is its rhs, and a lone alternative needs no tag test. The
  alternative's binder takes its slots by the same layout, cast to its
  own reps. A zero leaf or field is `void`.
- An empty `case` on a sum or a tuple evaluates the scrutinee to its
  atoms, then is `case tag of []` for a sum and `case void of []` for a
  tuple. `case u of (##) -> rhs` is the scrutinee's eval, then rhs.

The return convention (codegen, S04): a tuple producer (`call`,
`apply`, `prim`, foreign, `values`) returns its non-zero leaves as
Scheme values; none gives one unspecified value (the fixnum 0, D214),
one gives a plain value. `let-values` binds the non-zero binders, or
takes one value and ignores it. Zero atoms in `values` and zero
binders in `let-values` are always erased, `known_calls` or not.
Dummies of `fun` params and call args stay unless `known_calls` (D53).
A pointer sum slot gets a cast of `void` (D214), and an `eval y = x`
of an atom whose reps differ is a plain bind.
The result of a continuation-style primop (`catch#`,
`maskAsyncExceptions#`, `maskUninterruptible#`,
`unmaskAsyncExceptions#`, `atomically#`, `catchRetry#`, `catchSTM#`,
`keepAlive#`, `annotateStack#`, `control0#`) is one value, as GHC
(primops.txt.pp "RuntimeRep polymorphism in continuation-style
primops", #21868; D237). Zero-width leaves don't count: `(# State# s,
Int# #)` is one value. Lowering reads the result rep from the
primop's TYPE and the app's type args. More than one non-zero leaf is
an "unsupported" diag (exit 1) naming the primop and #21868. A rep
with an unknown part (a rep variable) is left to the IR lint.
`raise#`, `raiseIO#`, `raiseDivZero#`, `raiseOverflow#` and
`raiseUnderflow#` are exempt: they never return, so any result shape
is fine, also a rep variable in the tail of a rep-polymorphic function
(`GHC.Internal.Err.error`).

**Join points** (D89, D91, D207). Core has no join construct. GHC's
desugared Core does contain join points. The desugarer ends with the
simple optimiser (`simpleOptPgm`), which turns tail-called lets into
join points (`joinPointBinding_maybe`). Recursive ones too
(`joinPointBindings_maybe`): a local loop gives a `joinrec`. Nullary
ones too. The exporter plugin **demotes** them to ordinary `let` and
`letrec` bindings, and each jump to an ordinary call or variable.
That is always valid Core: the simple optimiser only marks lets that
are already there. So a demoted join point is never an unlifted `let`
that Core forbids. A nullary join point of unlifted type (`Int#`, an
unboxed tuple) comes from an unlifted `let` in the source, and the
desugarer keeps such a `let` only when its right-hand side is
ok-for-speculation (`needsCaseBinding`); otherwise it makes a `case`.
So the demoted `let` is valid (Lint 1, §6.1). The desugarer's failure
points take a `(# #)` argument (`mkFailurePair`), so they are
functions, not nullary. With the `verbose` option the plugin writes
`vhc-export: MODULE: N join points demoted` on stderr. The fixture
`tests/core/hs/Join.hs` has each case above (a shared failure branch,
a function, a nullary one, a `joinrec`, nullary ones of type `Int#`
and of an unboxed tuple), and `tests/unit/plugin.ss` checks its count
against GHC's (7). The boot export runs without `verbose`, so it
gives no count. Our own desugarer produces ordinary bindings in the
first place. Lowering is followed by the **join-point pass** (`(vhc
backend join-points)`, Note [Join points] there; D207), which finds
them again on the IR, with no fresh names:

- The **tail positions** of an expression E are E itself; the body of
  `let`, `letrec`, `eval` and `let-values`; every alternative's rhs;
  the rhs and the body of `join` and `joinrec`. A `fun` or `thunk`
  body, an `eval` rhs, a `let-values` rhs and every atom are not tail
  positions. A join's label is in scope through tail positions only
  (ir.chr Note [Join scope]).
- A local `fun` whose every use is a saturated call in tail position
  becomes a `join` with its parameters, and each call a `jump`.
- A `letrec` of `fun`s only, every binder used only that way over the
  body and all the right-hand sides, becomes a `joinrec`. It is all or
  none, and the group is not split.
- A local `thunk` whose every use is the tail force (`eval y = x in
  y`) becomes a **nullary `join`**, and each force a `jump`: the
  right-hand side then runs at most once, in tail position, so no
  thunk is allocated.
- An unlifted `eval` binder whose every use is a return in tail
  position becomes a nullary `join` only when its right-hand side is
  ok for speculation in IR terms: a `primop` prim with `no_effect`, not
  out of line, or an `eval` that binds an unlifted variable, with an
  ok rhs and an ok body. Other right-hand sides must run on every path.
- No joins are made for nullary `con`, `pap` or `fun` values, for
  `let-values`, or for tops.
- `known_calls` is set on every local `fun` that is not a join and
  whose every use is a `call`, anywhere in its scope (dead ones too).
  It is never set on a top. It is a fact, set even with no zero-width
  parameters.
- A join has no flag: every jump is known, so codegen may drop all of
  a join's zero-width parameters and the matching jump args. A join
  may become a 0-ary procedure, since it is never a value.

The desugarer's shared failure branches in pattern matching are the
main source. If the simplifier-lite duplicates a continuation (case-of-case,
should it be added: H11, S13), it binds it as a local function and the
join-point pass does the rest.

**Static forms** (`StaticPointers`, D124). The desugarer turns
`static e` into a call to `makeStatic`, possibly deep inside a
function; GHC then floats every such call to the top level with a
float-out pass that runs even at `-O0`, gives each a key, and
registers them when the module is loaded (Note "Grand plan for static
forms"). We have no float-out pass, so the backend has a **mandatory
step**, at every level: it floats each `makeStatic` call to a
top-level binding (the typechecker guarantees that its free variables
can be floated), replaces it by a `StaticPtr` value with a key derived
from the unit, the module and the binding, and records the module's
static entries. Loading the module inserts them into the runtime's
**static pointer table**, which `base` reads through RTS functions
(`hs_spt_lookup`, `hs_spt_keys`; §5.3). Such a module is a root when
an executable is assembled (§9.1): a program looks pointers up by
key, so nothing may reference the module.

M3 (D238, Note [Static forms] in `(vhc backend statics)`):
`float-statics`, a Core-to-Core pass, runs before anything else reads
the module. Each saturated `makeStatic @a loc e`, at any depth,
becomes the non-exported caf `$static:K = /\tvs. LETS (StaticPtr @a
K1 K2 (StaticPtrInfo (unpackCString# "UNIT") (unpackCString#
"MODULE") loc) e)`, and the site becomes `$static:K @tvs`. The top is
the `StaticPtr` value itself, as in GHC.

- tvs: every type binder in scope at the site (lams and alts), outer
  first.
- LETS: a copy of each local let group that `loc` and `e` use,
  transitively, in its original group and order, outer first. The
  original let stays where it was. A strict let (a case with one
  DEFAULT alt and no alt binders: `let !x = rhs`, and every variable
  binding under `Strict`) is copied as that case, around the
  `StaticPtr` value. Forcing the top evaluates `rhs` first, so the
  user's strictness is kept, and an unlifted binder works too. A
  copied binding may be evaluated twice, and it is a second object,
  so code that relies on sharing (`unsafePerformIO`, pointer
  equality, `StableName`) can tell.
- K counts from 0 in discovery order (entries in module order, then
  the new tops). The key is the FNV-1a 128 of the UTF-8 of
  `UNIT:MODULE:K`: K1 is its high 64 bits and K2 its low 64 bits, two
  `Word64#` literals.
- The pass adds the `unpackCString#` and worker extids when they are
  missing.
- Internal errors: a free variable bound by a lambda, an alt, or a
  case that is not a strict let, or by a let that needs one (the
  message names the form's variable); an under-, over-applied or
  bare `makeStatic`; a missing `StaticPtr` or `StaticPtrInfo`
  extdecl; a `makeStatic` that reaches lowering. A diag in a new top
  is reported at the line of the entry it came from.
- Codegen inserts the entries at load (§9.1); the `.vbi` lists them
  (§9.2).
- The table is `(vhc runtime spt)` (D244). `spt-insert!` makes one
  stable pointer per entry, without forcing the CAF; `hs_spt_lookup`
  returns its index (what `addrToAny#` reads) or NULL, and
  `hs_spt_keys` gives the keys in insertion order. A key inserted
  again replaces the value.

**Lowering rules** (M2/S03, `(vhc backend lower)`, Note [Lowering
overview] and the Notes it lists; D203).

- *Erasure.* Type arguments, casts and type binders go. A coercion
  argument is the zero-width dummy `void` and a coercion binder a
  zero-width parameter, so arities agree (D29).
- *Arguments are atoms* (ANF). A non-trivial lifted argument is bound
  to a `thunk` (or to a `fun`, `con` or `pap` when it is one). A
  non-trivial argument of unlifted rep, or one in a strict field, is
  bound by an `eval`. Bindings are made left to right around the
  application.
- *Argument reps.* The rep of a non-trivial argument comes from the
  callee: a worker's REPARGs, a known function's parameters, else the
  callee's TYPE (its arrow spine, each parameter's rep from its kind:
  §6.1 "Reps from types"). When that does not tell, it comes from the
  argument's own type, as GHC's `exprType` (D255): a lambda is lifted,
  a `let` has its body's, a `case` its TYPE, a `cast` its right type,
  an application what is left of its head's type once the arguments
  are taken off. The head is a variable (a constructor's decl, else
  its TYPE), a `case`, a `cast`, an `fcall`, a `let` or a lambda. A
  lambda head's type binders are bound to themselves, never to the
  type arguments: their kinds give the reps. Core has no ticks (§6.1),
  so no tick head. Lowering raises when none tells.
- *Workers.* Every occurrence of a constructor worker is saturated into
  a `con` right-hand side (nullary included; an under-applied worker is
  eta-expanded to a `fun`), so no use names a worker. A `con` in
  expression position is `let r = con … in r`. A saturated worker
  evaluates its strict arguments (GHC's Note [Strict fields in Core]):
  when a strict argument is a lifted variable not known-evaluated, the
  `let` becomes a `thunk` whose body forces it and builds the `con`.
- *Calls.* A known function (a local or top-level lambda) applied to
  its arity is a `call`, to fewer a `pap`, to more a `call` then
  `apply` of the evaluated result. Every argument is bound first, left
  to right, the extra ones too. Any other head is `apply`, whose
  function is in WHNF: lowering writes the `eval`, the head first, then
  the arguments' bindings.
- *Imported functions* (M2/S04.T06c, D216 (9); Note [Imported
  functions] in `(vhc backend lower-env)`). An extid whose interface
  kind is `fun N` is called by atoms, not by Core args: its args are
  lowered to atoms (slots from its TYPE, as for an apply), and m atoms
  make a `call` when m = N, a `pap` when m < N, and a `call` of the
  first N then an `apply` of the rest when m > N. This works because
  flattening is associative: the atoms line up with the definition's
  flattened params, and a zero arg passes `void` (tops keep every
  param, D53). The TYPE is not used for N: it stops at a newtype
  (`f :: Int -> IO ()` is `fun 2`). An extid's var is evaluated when
  it is not lifted or its kind is `fun`, `static_con`, `static_pap` or
  `unlifted`; a `caf` is not (D191 (7) 17). An imported `static_pap`
  stays an apply of an evaluated var. Own funs keep the Core-arg rule.
  As a `let` rhs or a lazy argument, m < N atoms whose slots all have
  a known scalar rep (no tuple or sum) make a `pap` value, not a
  `thunk` (M2/S06.T01d, D221 (6)); a top stays a `caf` (D216 (2)).
  This replaces S03's plan to turn N into Core params through the
  TYPE's arrows (the human's answer, 2026-11-29).
- *Lets.* A `let` of an unlifted binder is an `eval`. A lifted binder
  bound to a variable or literal is substituted, and the alias acts as
  its target (a known function stays known; the slots of its arguments
  come from the alias's own TYPE). An own alias top acts as its target
  too when applied (*Top-level bindings* item 5). Bound to a lambda, a
  constructor application, or a known function or an imported `fun N`
  (by fewer than N atoms) under-applied, it is a `fun`, `con` or
  `pap`, the binder evaluated, the argument bindings outside (their
  floats: thunks, values, and evals of an ok-for-speculation argument,
  below). Anything else is a `thunk`.
- *The generic `case e of b`.* With `e` an atom in WHNF (a literal,
  `void`, an unlifted or evaluated variable) `b` is an alias of it;
  otherwise it is `eval b = e in case b of`, `b` evaluated.
- *Field binders.* A field binder is evaluated when its REPARG is
  strict or its rep is not lifted, but a lifted leaf of a tuple or sum
  REPARG is never evaluated. An existential's type binder is in scope
  for kinds.
- *Tops:* "Top-level bindings" below.

**Special cases** (Note [Case], [Transparent boxes] and [Unary class
magic] in `(vhc backend lower)`; D204). They take the place of the
generic rules above:

- A `case` on a transparent box (`box-con?` in `(vhc backend rep)`: a
  `data` or non-unary `class` with one constructor, which has one
  REPARG of a scalar non-lifted rep) evaluates the scrutinee as usual.
  It binds the field with `eval n = (atom b)`, with no `case` node, and
  drops a `default` beside the box `acon`. A `default`-only case on a
  box type stays generic. A box is still built with `con` (codegen
  makes it the field itself).
- A `List` case keeps Core's `acon` names and order; codegen tells
  pair from nil by the constructor's repr. `num` and `char` alits stay
  as they are. A string `alit` is unsupported in M2, since GHC makes
  none (D192 (3)): lowering raises "unsupported in M2: string alit"
  (a diag, "Compile errors" below).
- An empty case stays an eval of the scrutinee (when it is not an atom
  in WHNF) followed by `case b of []`.
- An existential binder of an `acon`, type or coercion, is no IR
  binder; a coercion REPARG binder (a GADT equality) is a zero-width
  field (D29). A worker app gives the coargs of the con's existential
  cobndrs first; they fill no field (`ex-co-count` in `(vhc backend
  rep)`).
- A `case` with an `acon` of an erased constructor (a newtype, or a
  class with `UNARY #t`), alone or after a `default`, is `let b = scrut
  in let m = b in rhs`, through the `let` rules. It is lazy, as a
  newtype pattern, and the `default` is dropped. A `default`-only case
  on such a type forces the value, as GHC does. A bare erased worker is
  the identity `fun (eta) eta`. A unary class op applied to a
  dictionary is the dictionary (§6.1 "A unary class"), and an own
  selector is `fun (d) d`, never called.
- A top-level `x = N a`, with N erased and `a` a variable (through
  casts), has the kind of `a` alone: a static con when `a` is a
  nullary con, else a CAF.

**Saturated primops** (Note [Primops]; D205). Desugared Core contains
unsaturated primops (e.g. `maskAsyncExceptions# act`), which GHC's
CorePrep would saturate. Lowering eta-expands every primop occurrence
to a saturated `prim` call, so `prim` is always saturated in the IR:

- A saturated table primop is `prim (primop OCC) atoms effect
  out_of_line`, from the table; OCC is always a table occ
  (`dataToTagSmall#` and `dataToTagLarge#` included, `tagToEnum#` and
  the pseudoops never). Codegen calls the runtime procedure
  `(primop-symbol OCC)` (§8.3). State# args stay as atoms; codegen
  drops them.
- Slots are lazy: a non-trivial lifted arg is a value or a thunk, and a
  non-trivial unlifted one is eval-bound first, left to right. Slot
  reps come from the table when mono, else from the TYPE instantiated
  by the type args, else from the arg. The table and the TYPE must
  agree.
- A prim's lifted result is in WHNF.
- Under-application is an eta fun (D29, zero-width params included),
  and it is a value. A bare primop is no atom. Over-application binds
  every arg left to right, then does `eval r = prim … in apply r rest`
  (GHC's CorePrep also binds every arg first, right to left).
- `tagToEnum# @T x` is `eval r = (atom x) in (atom r)`, r lifted (a
  rep-changing eval); T must be an enumeration.
- `dataToTag*# @l @T x`, where T's single con is a box, is `eval y =
  (atom x) in 0`, with no eval when x is not a thunk. Otherwise it is
  the prim.
- At a type variable T, `dataToTag*# @l @T x` is the prim (`data->tag`
  on the forced value): lowering can't tell whether T is a box (D229,
  §14 item 28). A box whose field is a fixnum (`Int`, `Char`, a small
  `Word` or `IntN`) gives the field, not 0: `dataToTag# (I# 5)` is 5.
  Any other box gives 0, as GHC (D240). Only
  `GHC.Internal.PrimopWrappers`' two wrappers do this. A
  type app headed by a variable is still an internal error, and so is
  `tagToEnum#` at a type variable (GHC's typechecker rejects it; the
  store has none).
- A SIMD primop is "unsupported in M2" (D162).

**Floats** (ok-for-speculation). A value rhs (a `let` of a `con`,
`pap` or `fun`) may float an `eval` of an unlifted arg out of the let
when the arg is ok for speculation; else the rhs is a thunk. That is
GHC's `exprOkForSpeculation`, PrimOpId and div branches only. Ok
means: a literal, a coarg, an unlifted var, a cast of one, or a
saturated `no_effect` primop that is not out of line, with its
unlifted args ok. Div rule: a `div_like` op whose last arg is a
literal that is not zero, with the other args ok. In a recursive group
no `eval` floats at all (below).

**Magic ids** (Note [Magic ids]; D205).

- `realWorld#`, `void#` and `proxy# @k @a` are the atom `void`;
  `nullAddr#` is `(lit nulladdr)`.
- `seq @r @a @b a b rest…` is `eval y = a in <b rest…>`, with b in tail
  position; a trivial `a` is forced only when it may be a thunk. A
  partial or bare `seq` is an eta fun that forces its first param and
  returns its second.
- `coerce @r @a @b d x` is `x`: d is evidence that can't be bottom, so
  it goes. `unsafeCoerce# @r1 @r2 @a @b x` is `x` when a and b have
  the same rep, else "unsupported in M2: unsafeCoerce# across reps"
  (D175: no Core has it). Over-application applies x; a partial one is
  the identity fun with the tail force.
- DataToTag merge: when a unary class op has more args and its
  stripped dictionary (casts included) is headed by a primop or magic
  head, it lowers as that head applied to the args, so `dataToTag# …`
  is the prim or the box rule. As a value the dictionary is the eta
  fun. Over-application of `seq`, an identity head or the merge passes
  on value args only.
- `case unsafeEqualityProof @k @a @b of b { UnsafeRefl co -> rhs }` is
  `rhs`, with `co` an alias of void and `b` an alias of the proof.
  Nested cases drop too.
- `nospec @a x` is `x` (GHC's Note [nospecId magic]: CorePrep inlines
  it). It is wired in, with no binder in any module, so lowering must
  drop it: an identity head, like `coerce`. The cross-check skips its
  extid (D216 (9)).
- `lazy`, `inline`, `noinline`, `oneShot` and `runRW#` are ordinary
  bindings of `GHC.Internal.Magic`: calls of imported functions.

**Foreign calls** (Note [Foreign calls]; D205).

- A ccall of a static function (any safety, kept in the op) and any
  static primcall become `prim (foreign conv safety target ARG-REPS
  RES-REP) atoms read_write_effect #t`. The reps come from the fcall
  TYPE, zero and tuple kept. Arity is the TYPE's arrows; fewer args
  give an eta fun (real `$wccall`s are eta funs around the saturated
  prim), more is a bug.
- A primcall of label L calls `rts:L` when the runtime exports it (in
  M3: the two panics, `reallyUnsafePtrEqualityUpToTag` and the two
  allocation counters, D236 (1)). For any other label, codegen emits
  `(error 'vhc "unsupported primcall L")` at the call site, so the
  module loads and fails only if the call runs (D116's rule). It is a
  Chez error, not a `&haskell-exception`, so `catch#` won't swallow
  it (D215).
- A static capi call lowers to a ccall of its C stub,
  `vhc_capi_<zU>_<zM>_<K>`, with the same reps and safety (D239). zU
  and zM are GHC's z-encoding of the unit and the module (no tuple
  case, no leading-digit escape), so the name is unique across units.
  There is one entry per distinct (label, header, function or value,
  C arg reps, C result rep), with K from 0 in lowering order. The
  entries are the IR module's `capis` field, and `compile` writes
  them to `<Module>.capi.c` (§9.1).
- Unsupported: a dynamic capi call, a capi header that can't go in
  `#include "…"`, a capi label that is not an ASCII C identifier, a
  dynamic target (ccall or primcall), `(static N #f)`, and the label
  of a foreign import wrapper ("foreign import wrapper L"). Each
  raises "unsupported in M2: …" at its binding, and `compile` makes it
  a diag (exit 1; "IR lint" below).

**Literals** (D208). A Core literal is an IR atom. `num`, `char`,
`nulladdr` and a label are `lit`. A label (`&sym`, D242) is an addr
atom but never a static one: a top that holds it is a caf. A con
top is built at load and a label is resolved at its first use; a pap
is kept out too, for one simple rule. An fwrapper label is unsupported (above). A float or
double literal stays an exact rational, and codegen rounds it (§6.1).
A word64 literal above 2⁶³ is an exact integer. `(lit (bignat N))` is a
`lit` of rep unlifted (a `BigNat#`): codegen emits one constant byte
array of N's 64-bit limbs, lowest first, native endian, the top limb
non-zero, 0 as the empty array. It is shared across evaluations, where
GHC allocates one each time (`cpeBigNatLit`); it is immutable, so only
`sameByteArray#` could tell. Its limb format must match what the
runtime's `ByteArray#` word primops read. A string literal is the atom
`str INDEX` and may appear anywhere; GHC instead binds it and floats it
to the top (Note [ANF-ising literal string arguments]). A top binder
of rep addr whose rhs is exactly a string literal gets the rhs `string
INDEX`, sharing indices with the atoms.

**The string table** (ir.chr Note [Strings]; lower-env Note [String
table]). Lowering builds the module's `strings`. Literals are walked in
Core order (entries in file order, each expression pre-order, left to
right; types, unfoldings and alits not walked). Identical bytes share
one entry, per module; the same literal in two modules is two
entries. An entry may be unused after dead-code drops, and the IR lint
accepts that. At load, codegen makes one `make-string-literal` per
entry (§8.3).

**Top-level bindings** (Note [Top kinds] in `(vhc backend rep)`, Note
[Tops]; D208). Every top, a rec's defs too, gets one kind from
`top-kind`; the interface and lowering both use it (Note [One rule for
both sides]). After peeling lambdas and casts:

1. A non-lifted top whose rep is addr and whose rhs is exactly a
   string literal is `unlifted`, IR `string INDEX`. Any other
   non-lifted top is an internal error.
2. A value binder gives `fun N` (flattened), IR `fun`.
3. A saturated con of static atoms (after the existential coargs),
   with values in its strict fields, is `static_con C`: IR `con`, var
   evaluated. An erased con is what its single var arg is.
4. An own fun applied to 0 < k < its Core arity static atoms is
   `static_pap N`, N = Σ rep-width of the params left: IR `pap`, var
   evaluated. If N = 0 (every param left is of rep `(tuple)`), it is a
   caf. An arg may be a top of the same group. Imported heads are cafs,
   by design: the rule takes no imported kinds (D216).
5. Anything else is a `caf`: IR `thunk`, var not evaluated. This
   covers aliases, `x = x`, CAFs of a rec, and cons of non-atoms.
   An alias top (under type lams: a var, a type app or cast of one,
   or an erased worker of one; `alias-var` in `(vhc backend rep)`)
   stays a `caf`, but where it is applied in the same module it acts
   as its target (M2/S06.T01e, D221 (7); Note [Alias tops] in `(vhc
   backend lower-env)`): `a x` calls the target, `op @T $fC x` with
   `$fC = C:UC @T $cop` calls `$cop`, and `myop @T d` with `myop = op`
   is `d`. Aliases chain, to an own top or an imported vanilla or
   classop id that is an IR atom. A cycle
   (`x = x`, `a = b; b = a`) has no target. An own CAF that does work
   is a target, never skipped, so it is still shared. An atom use of
   the alias still names its var, and calls from other modules still
   force it (§14 item 34).

A static atom is a var that is an IR atom (not `no-atom-var?`: not a
worker, a primop, a `GHC.Internal.Prim` id other than `realWorld#`,
`void#`, `proxy#` and `nullAddr#`, or `unsafeCoerce#`), a
`static-lit?` literal (string and bignat literals included, not a
label), a coarg, or a cast of one. Apps, workers (nullary ones and `(##)` too) and
primops are not. So `n = TrNameS "x"#` and `IP N` are static cons, but
`$trModule`, `$tc…` and `$krep…` (nested apps) are CAFs: there is no
top-level hoisting (GHC's `wantFloatTop` is not ported). A value, for
a strict field, is a literal, a coarg, a cast of a value, a non-lifted
imported var, or an own top of kind fun, static_con, static_pap or
unlifted. A top on a strict cycle is a caf. GHC makes a CAF for a top
pap; VHC builds it statically. GHC's root `:Main.main` is lowered as a
top like any other (its symbol `main::Main.main` can't clash with the
module's `main`), though the interface does not list it (D195 (4)).

**Recursive data in `letrec`** (D192 (8)). Constructors are never
thunks, so `xs = 1 : xs` is a group whose `con` right-hand side refers
to the group. There are no back-patch marks: codegen finds every
forward reference itself and patches it (fields are mutable, §8.1).

- *Top level.* Tops are globals: a CAF, con or pap names its group's
  tops by name. Static tops may form cycles, such as `ys = x : ys`,
  `$fTwoT`/`$cm2`, or `s1 = S 0# pz; pz = f3 s1`. Every such cycle has
  at least one lazy field or pap arg on it: a strict field needs a
  value, and a top on a cycle of strict fields only is a caf. A strict
  field may still be on a cycle, as `s1`'s is. Codegen defines funs,
  paps, CAF thunks and string tops first: none of them reads a top at
  load. Then it builds the con tops along strict fields first, in
  dependency order, and at load patches the lazy fields that name a
  con top not built yet (D213). A pap needs no patch: it is a lambda
  that reads its args when it is called.
- *Local* (Note [Recursive lets]; D209). A local `let rec` is one
  `letrec`, and each def is classified before any rhs is lowered: a
  lambda is a `fun`, evaluated, and a known fun in every rhs and in the
  body; a non-lambda def is a value (`con` or `pap`, evaluated) when
  its rhs needs only lazy let floats, thunks and values. That rules
  out any eval or let-values float, as in GHC's Note [wantFloatLocal]
  Wrinkle (W1), since such a float may name a group binder; a tuple or
  sum var arg is fine, it needs no float. Else the def is a `thunk`,
  not evaluated.
- All of a value's floats join the group, right before their def, as
  GHC's `add_float`. So `let rec xs = 1 : xs in xs` is `letrec a = con
  I# [1]; xs = con : [use a, use xs] in xs`.
- A trivial def (`x = y`, `x = x`) is a thunk of the atom, forced when
  the atom may be a thunk. `x = x` loops.
- A strict field in a group holds an outside value, an earlier float,
  or a group `fun` in any order (`vv = con V [use f, …]; f = fun …`).
  It never holds a group con, pap or thunk def. (The IR lint says the
  same with binders: a strict field holds no con or pap binder of the
  group bound at or after its own def; floats are con binders bound
  before.) So no cycle goes only through strict fields, other than ones
  that reach funs. Codegen builds the group in order, fills fun
  closures before anything reads a strict field, and reads no field
  while the group is being allocated.
- The join-point pass makes a `joinrec` only when every member is a
  fun. In a mixed group the fun members get `known_calls`, and con,
  pap and thunk members are never joins.
- Nullary constructors and transparent boxes are never recursive.

**IR lint** (`(vhc backend ir-lint)`, Note [IR lint] there; D210). It
checks a lowered module. `vhc-backend compile` runs it after lowering
and join points: a problem is an internal error, exit 2, first problem
shown, no `.vbi`. Its env is its own, built from the `.vcore`; shared
rules come only from `(vhc backend rep)`. Codegen may assume every
rule (S04's input contract); a later IR pass must keep them.

- *Scope:* every use, and every call, apply and pap fn, names a binder
  on its path, an own top, or a non-worker, non-primop extid, with the
  binding's record (an extid's is `(var N REP E)`, E true when REP is
  not lifted or its interface kind is a value: `fun`, `static_con`,
  `static_pap`, `unlifted`). A local is bound once per top, by
  serial. Tops are own e names (GHC's `:Main.main`, always in unit
  `main`, excepted), each once. A
  join label is in scope in its body (a joinrec's also in its rhss),
  through tail positions only.
- *Reps:* no var of tuple or sum rep; a non-lifted var is evaluated.
  Fun, thunk, pap and letrec binders are lifted; a con binder is lifted
  or unlifted; a top is lifted, a `string` top `addr`. An atom has its
  param's rep when the param is known (callee params of call, jump and
  pap; a con's flattened REPARGs; a primop's mono args; a foreign op's
  args); `void` fills a zero, lifted or unlifted param. A values atom
  in a let-values rhs tail has its binder's rep, and `void` fits only a
  zero binder there (D214); an acon binder has its field leaf's rep.
  An eval of an atom may change the rep.
- *Evaluated:* a lifted binder is evaluated iff it is an eval binder, a
  let, letrec or top binder of a fun, con or pap, or an acon binder of
  a strict field (not a tuple or sum leaf).
- *Tails:* no lifted unevaluated atom in a tail of a fun or thunk body.
  `values` only in a tail of a fun body or a let-values rhs, with as
  many atoms as binders there. A prim in a let-values rhs tail has as
  many result leaves as binders (a utup result counts its parts); in an
  eval rhs or a thunk tail it has at most one. An atom there fills at
  most one binder; a call or an apply may return a tuple.
- *Calls:* `call` names an own fun top, a let or letrec fun, or an
  extid of interface kind `fun N`, never a unary class op, with its
  arity (N atoms for an extid). `apply` has a lifted evaluated fn and
  at least one arg. `pap` has a known fun and 1 ≤ args < arity. An
  imported callee has no param reps, so the arg rep rule skips it. A
  `known_calls` fun is never a value. Tops have `known_calls` #f. Every fun has a
  param; only joins may have none.
- *prim:* a primop is in the table with its arity, effect and
  out_of_line, and is not `tagToEnum#` (lowering makes that an eval;
  D215). A foreign call is a ccall of a static function or a
  static primcall, `read_write_effect`, out of line, with the rep-width
  sum of its args.
  A continuation-style primop whose result width a rep-polymorphic
  part hides, in a tail of a let-values rhs, binds at most one
  non-zero value (IR-P7, D237). A ccall whose label starts with
  `vhc_capi_` names an entry of this module's `capis`, with the
  entry's non-zero arg and result leaves (IR-P8). A capi conv itself
  is a lint error: lowering removes it.
- *capi entries* (IR-M1, D239): each label is a C identifier; each
  header can go in `#include "…"`; a value has no args; no arg is
  lifted or zero; the result is not lifted, zero or unlifted; no
  tuple or sum; no entry is the same as an earlier one. An unused
  entry is fine.
- *case:* the scrutinee is not a lifted unevaluated var. A zero-width
  scrutinee only for a default-only case or an EmptyCase (codegen does
  not read it). A default only first, with no binders. Alits have no
  binders, are no string or label, and have the scrutinee's rep. No
  altcon twice. Acons come from one decl, whose rep (BoxedRep Lifted or
  Unlifted) the scrutinee has; they are no box or erased con, and bind
  the flattened field count.
- *con:* names a constructor of a decl (no unboxed worker), not erased,
  with the flattened field count; a box con is built with `con` too
  (codegen: the field itself). A strict field's atom is no lifted
  unevaluated var. In a letrec, a strict field holds no con or pap
  binder of the group bound at or after its own def (codegen builds
  the group in order). A cycle of static con tops has a lazy field or a
  pap on it.
- *Strings:* str and `string` indices are in the table (unused entries
  allowed); `string` only in a top; `lit` holds no string (IR-G3).
- *Labels:* a top con or pap holds no label `lit` (IR-G4, D242): a
  con top is built at load; a pap is kept out too, for one simple rule.
- *Not checked:* fun result widths against callers, the reps of a
  prim's result against let-values binders, and the widths of call and
  apply results in a let-values rhs.

**Compile errors** (Note [Lowering in compile] in `(vhc backend main)`;
D210). A construct M2 does not lower is a diag `PATH:LINE:1: error:
unsupported in M2: WHAT`, LINE the line of the binds entry it is in (a
rec entry is one line); only the first one of a module is reported;
exit 1. Any other raise while a file is lowered, linted or its `.vbi`
written is "PATH: internal error: TEXT" ("PATH: internal error: IR
lint: TOP: MSG: TERM" for a lint problem, "PATH: i/o error: TEXT" for
an i/o error); exit 2. Either way the file gets no new `.vbi` (an
older one at its path stays, as GHC's `.hi`), and the run goes on
with the next file. Only a file that can't be read or isn't UTF-8
stops the run.

**Schema** (D192). The IR is the `chr_type`s of `vhc/chr/ir.chr`,
library `(ychr ground-types ir)` (D71), one constructor per production
above; `tests/unit/ir-schema.ss` lists them. Names are Core's `e` and
`l` names, reps Core's `REP` (§6.1), scalar after flattening except
the reps of a foreign call's signature. A variable is a record
`(var NAME REP EVALUATED)`, the same at its binding and at each use;
a variable that is not lifted is always evaluated. An atom is a
variable, a literal, a string (an index into the module's literal
table, from 0) or `void`, the zero-width dummy. A top-level `Addr#`
string is the right-hand side `string INDEX`, allowed only at top
level. The tail force of D123 is written out as `eval y = x in y`;
there is no force node. `eval y = x` forces `x` only when it is
lifted and not evaluated; otherwise it just binds `y` to `x`.
`case x of` with no alternatives is the unreachable form
(`EmptyCase`). A module record holds the unit, the module, the level,
the exports (Core's, with their namespaces), its own data
declarations, the top-level bindings and the literal table. A module
is a ground term: stored with `fasl-write` (§12 req. 6), printed as
an s-expression by `vhc-backend --dump-ir`.

**Primop table** (D193). `tools/gen-primops.ss IN OUT` reads GHC's
preprocessed `primops.txt` (the boot store's `gen/primops.txt`) and
writes `vhc/backend/primop-table.sls`, which is committed: CI has no
boot store. Run it with `make gen-primops`. The types are in
`vhc/chr/primops.chr`, the lookups in `(vhc backend primops)`. The
table has 735 primops (585 `primop` lines, plus the 180 access ops of
`bytearray_access_ops` and `addr_access_ops`, minus the 30 SIMD
templates, skipped: VecRep, D162), the 6 pseudoops and the 36
primtypes, in file order. A primop has its occ name, GHC's
constructor name, its arity, the reps of its args and result, its
`effect`, `out_of_line`, `commutable` and `div_like`. A rep is
`(mono REP)`, or, when it has a poly part, `(levpoly "a")`,
`(reppoly "a")` or `(utup PART …)`; lowering takes the rep of a poly
part from the Core. Plain type variables are lifted, a function
argument is lifted, `State#` and `(# #)` are `zero`, an unboxed tuple is
`tuple`. The arity is GHC's: the arrows of the type, State# args
included (D29); no arg is an unboxed tuple with parts, so it is the
arity after flattening, except a reppoly argument, which may be
instantiated at an unboxed tuple (only `seq`'s). A pseudoop's reps
come from its doc type in `primops.txt`, except `coerce`'s, taken
from GHC's MkId: `(lifted a-reppoly) → a-reppoly`. GHC 9.14.1 has
no `has_side_effects`: `primop-ok-to-discard?` (effect below
`ThrowsException`) and `primop-ok-for-speculation?` (`NoEffect`, not
out of line) are derived as in GHC. `tests/unit/primop-table.ss`
checks the table, and, when the boot store is there, that the tool
gives the committed file byte for byte and that every primop agrees
with GHC's own `genprimopcode`.

### 7.4 Strictness and thunk avoidance

In order of importance:

1. Constructor applications, lambdas, partial applications and literals
   are never thunks (structural in the IR).
2. **Cheap eagerness**: an expression that is cheap and total with
   evaluated operands (arithmetic that cannot fail, field selection,
   constructor application) is computed immediately instead of
   suspended. Local, nearly free at compile time. A primop qualifies
   only if its effect is `NoEffect` and it is not `out_of_line` (D33;
   GHC's `primOpOkForSpeculation`): e.g. `quotInt#` has no state token
   but is `CanFail` (division by zero), so it is never evaluated
   speculatively.
3. **Demand analysis**: first-order, per-argument strictness plus simple
   product demands (enough for worker/wrapper on tuples and records),
   fixpoint per SCC of bindings, signatures exported in interfaces.
   Strict `let` becomes `eval`; strict arguments are passed by value.
4. **Worker/wrapper on the IR** (D52). A function whose demand
   signature allows it is compiled to two procedures: the **worker**,
   which takes strict arguments evaluated and product arguments as their
   fields, and the **wrapper**, under the original name, which keeps the
   logical arity (so `apply`, PAPs and function values are unaffected),
   evaluates and unpacks its arguments and calls the worker. The
   function's **W/W signature** (which arguments are passed evaluated,
   which are passed as fields) is exported in the backend interface
   (§9.2). In every module, a known saturated call to a split function is
   rewritten on the IR into evaluating and unpacking the arguments and
   calling the worker directly; when an argument is a known `con`, its
   fields are selected directly. This replaces GHC's inlining of wrapper
   unfoldings: no Core wrapper exists and no extra simplifier traversal
   runs. Core unfoldings inlined from other modules still call the
   original name; the importing module's IR pass redirects them.

Unboxing matters less than in GHC: fixnums are immediate. Candidate
optimizations, to be measured (§1.1, M): passing `Double` arguments
unboxed (flonums are boxed by Chez across calls), and **CPR**
(returning a product as multiple values, with the wrapper rebuilding
it).


## 8. Runtime

### 8.1 Data representation

**Lifted values** are either a WHNF value or a thunk. Forcing:

```scheme
(let ([v x]) (if (thunk? v) (force-thunk v) v))
```

`thunk?` checks the common parent record type `thunk` (§8.2), inlined by
Chez; on Chez 10.4.1 it is as cheap as a sealed type's test (§8.2).
The runtime exports this form as `(whnf x)` (`(vhc runtime thunk)`,
not `force`: Chez's `force` would clash in every importer). Chez
inlines `whnf` into importers (`rt-thunk.ss` checks it); `force-thunk`
stays a call.

| Case | Representation |
|---|---|
| Nullary constructor | Its **tag as a fixnum** (`False` = 0, `True` = 1, `Nothing` = 0) |
| Constructor with fields | Chez record, one record type per constructor, **no tag field**; unchecked accessors |
| **Transparent box**: single-constructor type with a single *unlifted* field (`I#`, `W#`, `C#`, `D#`, `F#`, …) | **The field itself**: a lifted `Int` is the integer itself, or a thunk |
| Lists | `(:)` is a **Scheme pair**, `[]` is `'()` |

Transparent boxes are safe because the field can never be a thunk and
the type has a single constructor: a `case` on it is a binding.

`case` dispatches on the record type of the scrutinee (after a
`fixnum?` test when the type mixes nullary and non-nullary
constructors; no test when it has one record constructor).
Enumeration types compile to a `case` on the fixnum, lists to a
`pair?` test (D213). The record part is an `eq?` chain on
`record-rtd`, confirmed by S2 (D221). Chez's `case` has no jump table,
so a fixnum tag only helps with a hand-written tree. At K = 20 such a
tree wins on a predictable stream (3.31 → 1.90 ns per element) and
loses on a random one (8.41 → 12.82 ns). A tag in the rtd with a
tree, or a K-dependent hybrid, was judged at M3: chains on group A
are short; carried to M5 (§14 item 32, D260).

**Record types and tags** (`(vhc runtime data)`, D200). Constructor
rtds come only from `(make-con-rtd uid name nfields)`:
`make-record-type-descriptor` with uid `(string->symbol uid)`, sealed,
not opaque, no parent, `nfields` anonymous mutable fields, no tag
field. The same uid gives the same rtd across loads (D102). The same
uid with another layout raises, both from `make-con-rtd` and when
loading an object that quotes the rtd. Tags are 0-based (Core TAG −
1). A nullary constructor, and one whose fields are all zero-width
(repr `tag`), is its tag as a fixnum. A runtime-wide `eq?` table maps
rtd to tag; each module's load code fills it with
`register-tag-table!` (one table per own data type with at least one
record constructor, one-constructor types included; the tags must be
exactly 0…n−1), and a reload overwrites entries. A type of nullary
constructors only gets no table: `data->tag` on a fixnum is the
fixnum (D213). `dataToTag#`, `dataToTagSmall#` and `dataToTagLarge#` are all
`data->tag`, which forces its argument (as GHC): a fixnum gives
itself, `[]` gives 0, `(:)` gives 1, a record gives its table tag,
and any other value (a box's payload) gives 0 (D240).
`tagToEnum#` is the identity, lowered away; an out-of-range tag is
undefined. Lists are pairs and `'()` and never have an rtd or a table.
A box type (one constructor of class `box`: `Int`, `Char`, `Word`…)
must never reach `data->tag`: lowering turns `dataToTag# @T x`, for a
T whose one constructor is a box, into `eval _ = x in 0` (§7.3).

Lists as pairs: a cons cell takes 16 bytes (GHC: 24), so a `String`
takes 16 bytes per character, and a Haskell list of evaluated elements
is a Scheme list. Generalizing the rule ("the single two-field
constructor of a data type is a pair") is possible and decided case by
case.

Constructor fields are **mutable** in the Chez record definition, so
that an evaluated thunk found in a field can be replaced by its value
(write-back, §8.2). Haskell semantics are unaffected: the field's value
does not change, only its representation.

**Strict and unpacked fields** (D89). A strict field always holds an
evaluated value (not a lifted leaf of a tuple or sum field, D206), and reading it gives a known-evaluated variable
(§7.3), with no forcing and no write-back. The worker evaluates it:
in GHC 9.14.1 a strict field that is not unpacked gets no wrapper,
and applying the worker evaluates its strict arguments (Note [Strict
fields in Core], `GHC/Core.hs`). A constructor has a wrapper only for:
- an unpacked field;
- a data instance;
- user-written type variables that differ from the worker's (a GADT
  result that fixes a universal, reordered foralls:
  `dataConUserTyVarBindersNeedWrapper`);
- a datatype context.

A `type data` constructor or a unary class never has one.

The backend reads which worker arguments are strict from each
`REPARG`'s `STRICT` (D166), not from the `FIELD`s. What GHC marks:
evidence and class `REPARG`s are lazy, an unpacked sum is strict, and
the pieces of an unpacked product carry the inner constructor's marks,
found after newtypes and families are unwrapped.

Unpacking follows **GHC's decisions exactly**, which arrive in the
Core's type declarations (§6, D88): the `UNPACK` pragma, and small
strict fields at `-O1`; our frontend applies the same rule. For a
field of a transparent-box type (`Int`, `Char`, `Double`, `Word`)
unpacking changes nothing in memory, since the value is already the
field; for a field of a multi-field single-constructor type it stores
the components in the enclosing record and saves one object.

### 8.2 Thunks

**Layout.** Free variables are stored inside the thunk; no closure is
allocated. There is one record type per number of free variables
(`thunk1`, `thunk2`, …), all with a common parent type `thunk`:

```
thunk-k ::= [ header | code | slot₁ … slotₖ ]      (k ≥ 1; a thunk with no free variables has one slot)
```

`code` is a static top-level procedure that receives the thunk itself
and its first free variable, and reads the other free variables from
the slots (see *Entry*). The `thunk?` test is a
check on the parent type; measured on Chez 10.4.1, it costs 0.8 ns
against 0.5 ns for a sealed type (medians; the best runs 0.62 and
0.52 ns; on 10.3.0 the order flips). Both are about the empty loop's
0.6 ns, and gaps under 0.3 ns are not resolvable there (code placement
moves a loop that much, `spikes/chez-pin/README.md`), so the shared
parent is free in practice. What forcing costs (`whnf`, a cheap thunk
built and forced, a lazy field's test) is in D221 (2).

The runtime defines `thunk1`…`thunk8` as sealed nongenerative
children (`vhc:thunkK`) of the non-sealed nongenerative parent `thunk`
(`vhc:thunk`), and `thunkv` for more than eight free variables: its
single slot `fvs` holds fv₂…fvₖ in a vector, cleared with one write.
Sizes: 32, 32, 48, 48, 64, 64, 80, 80 bytes; `thunkv` 32 plus the
vector (112 for 9 free variables) (§8.10). The library is `(vhc
runtime thunk)` (D198); `(vhc runtime exception)` holds
`&haskell-exception`.

**States**, encoded in `code`:

- **Unevaluated:** `code` is the static procedure; the slots hold the
  free variables.
- **Evaluating:** `code` is the owning thread's **blackhole**, a
  `blackhole` record naming its owner (one per Haskell thread from M4,
  made by `new-thread!`; before M4 the single `the-blackhole`, owner
  `main`). The claim writes the top-level variable `the-blackhole`,
  which the scheduler's switch sets to the running thread's blackhole,
  like the update-list head (D273). Forced
  again by the owner → `NonTermination` (`<<loop>>`). Forced by another
  thread → that thread blocks on the thunk (status 2,
  `BlockedOnBlackHole`): the first one replaces `code` by a
  **blackhole with waiters** (`blackhole-waiters`), an object holding
  the owner's blackhole and a stack of waiters, allocated only then
  (D89), and the owner moves to the front of the run queue (GHC's
  `promoteInRunQueue`). The waiters wake newest first (GHC). The update
  already inspects `code` to detect the *resumed* state, so waking the
  waiters uses the same test and adds nothing to the normal path. A
  woken thread forces the thunk again. A blackhole whose owner is
  `#f`, finished or died gives `NonTermination` too: nobody will
  update it (D273). thunk can't import the scheduler, so it blocks
  and wakes through two hooks the scheduler sets at load.
- **Frozen:** `code` holds a continuation captured when an async
  exception interrupted the evaluation (see below).
- **Resumed:** a thread forced a frozen thunk and restarted its
  computation; `code` holds the forcing thread's continuation, to which
  the value is passed at update (see below). For every other thread a
  resumed thunk is a thunk under evaluation by the resuming thread:
  forcing it blocks, with waiters, exactly as on a blackhole (D122).
- **Evaluated:** `code` is `#f`; `slot₁` holds the value; the other
  slots are cleared.

Cleared slots hold the fixnum 0 (any literal immediate skips Chez's
write barrier; 0 is the choice). Frozen and resumed exist from M4;
until then `force-thunk` and `thunk-state` raise an error on any other
`code`.

**Entry** (D97). A thunk is entered through the runtime's
`force-thunk`, in two steps:

1. **Claim and link**, in `force-thunk`: it replaces `code` by the
   blackhole, reads the first free variable `fv₁` from `slot₁`, writes
   the update-list link into `slot₁` and makes the thunk the new head
   of the list. Then it calls `(code t fv₁)`.
2. **Copy and clear**, in the code procedure: it takes `fv₁` as a
   parameter, copies the other free variables from slots 2…k into
   locals and **clears those slots** (to 0). It never reads slot₁ (the
   link) or `code`.

Clearing is what GHC achieves with blackholing: a thunk under
evaluation does not keep its free variables alive. Without it,
`let s = sum xs in …`, with `xs` a long lazily produced list, would
retain the whole list while `sum` traverses it (O(n) memory instead of
O(1)). Cost: one write per free variable.

During evaluation, `slot₁` links the thunk to the previous thunk under
evaluation by the same thread (the per-thread "update list"). The list
lives in the thunks themselves; no allocation.

**Invariant: no interrupt poll between claim and link** (D97, D109).
A thunk must be on its thread's update list from the moment it is
blackholed. Otherwise an async exception delivered in between (§8.6)
would not freeze it, and it would stay blackholed by a thread that has
left it. Passing `fv₁` as an argument is what allows this: `slot₁` can
become the link before the code procedure has run. An exception
delivered at the code procedure's entry freezes the thunk with a
continuation that holds `fv₁` and finds slots 2…k intact, so
resumption works.

The invariant does not follow from "step 1 makes no call". Chez
places its interrupt checks by flow analysis (`cpnanopass.ss`): a call
requests a check, which is hoisted as far up as possible. It reaches
the procedure's entry when every path makes a call; when only one arm
of a conditional makes a call, it is placed **at the start of that
arm**; loop heads get one too. So
`(if (cas! …) (begin link (code t fv₁)) v)` would be checked after the
claim and before the link. With one capability the claim
is a plain write and nothing in the window is conditional, so the
check requested by the call is placed at the start of the arm that
claims, before the claim (Chez 10.4.1, `np-insert-trap-check` traced;
error calls request no check). The rule "every conditional arm after
the claim makes a call" is what the CAS form needs under `-threaded`.
Both are enforced by the test below, not by reading the code. The
sequence lives in `(vhc runtime thunk)`: the portable record
operations of `(vhc runtime prims)` are calls (§8.8), so the window
uses the thunk types' own accessors. `force-thunk` is never inlined
into generated code (D77; pinned by `rt-thunk.ss`).

A call to a leaf procedure (one with no check of its own) does not put
a check in the window: the call's request is hoisted above the claim.
What polls is the callee's own entry check. A conditional needs its
own check only when some path through it reaches no later call. The
rule stays "no call in a window", because a callee can stop being a
leaf. M12's CAS failure arm will need the window test to drive it, or
a trace. The write barrier's slow path (`%remember`, which may call
the C helper that scans the remembered set) can run inside a window;
it is not an interrupt check and does not collect.

**Atomicity in the runtime** (D109). Every runtime operation can be
preempted at an interrupt check, and the timer handler may switch
threads or deliver an async exception there (§8.6). Two tiers:

1. **Hot paths: no check inside, by construction and by test.** Thunk
   entry (claim to link) and thunk update (pop to the last write,
   below). `(vhc runtime thunk)` brackets each window with marker
   stores under the constant `window-debug?` (folded away when off).
   `tests/unit/rt-window.ss` compiles the library's source in memory
   with the constant on, at level 2 like the build, and forces 10⁶
   thunks (some through `whnf`) with the timer firing at every check
   (`set-timer 1`, re-armed by the handler). The handler counts the
   fires that see the marker; there must be none. Three broken copies
   of the same source trip on every claim, so the test can fail: a
   polling call after the claim, the same call after the pop, and the
   CAS-shaped conditional. The test sees a check only on a path it
   runs. Result on Chez 10.4.1: pass, in both prims variants (4,000,944
   fires, 0 in a window; each broken copy: 10,001 of 10,001 claims
   tripped).
2. **Everything else: an interrupt window** (D236 (2), Note [Interrupt
   windows] in `(vhc runtime primops-bytearray)`). A read followed by
   a write on shared state (scheduler queues, `MVar` and STM
   operations, timers, the handler stack, the metacontinuation, the
   atomic primops), or taking and using the address of an unpinned
   object, runs between `disable-interrupts` and `enable-interrupts`,
   never `with-interrupts-disabled` (that is a `dynamic-wind`).
   Nothing in a window may raise, or interrupts would stay off.
   Every check, and every lazy lookup (the first call of a
   `foreign-call` procedure evals), runs before the window. A single
   Chez CAS (`box-cas!`, `vector-cas!`) is one operation and needs
   no window, so `MutVar#`'s read-modify-write ops are CAS loops.
   None of this is on the 3.6–7.2 ns path, so a disable/enable pair
   does not matter there.

Fallback, if the hot-path shape cannot be kept (in particular around
the CAS under `-threaded`): a window there too, with its cost
measured by S10.

**Ownership of the update list** (D38). The list belongs to the
**Haskell thread**: its head is a field of the thread record. The
capability caches the current head in one mutable location, read and
written by thunk entry and update, both in the runtime (§8.6, D77); on a context switch the scheduler
saves it into the outgoing thread and loads the incoming thread's head.
With one capability the location is a top-level Chez variable of
`(vhc runtime thunk)`, read and written through `update-list-head` /
`set-update-list-head!` (used by `catch#`, M3, and the tests); under
`-threaded` (M12) each capability has its own, and the cheapest way to
reach it from the runtime's entry and update code is decided in M12
(Chez thread parameters cost more than a global). A blackhole names its owning Haskell thread, not
the capability, so "forced again by the owner" stays correct across
context switches.

**Update.** When evaluation returns a value `v`: the thread's update
list is popped, `slot₁ := v`, `code := #f`. The pop is by link:
`head := t.slot₁`, not the head's own link. If `code` was in the
*resumed* state (below), `v` is passed to the continuation of the
thread that resumed it instead of being returned normally.
From the pop to the last write there is **no interrupt check**
(D109): a thunk that is off the update list and still blackholed
would never be frozen, as in the entry window. The sequence makes no
call; the tests for waiters and for the *resumed* state, whose slow
paths do call, come after the writes, when the thunk is already
evaluated.

**Exceptions.**

- M2 raised a Scheme condition `&haskell-exception` with a placeholder
  payload and left the thunks blackholed (D191 (7) 5). From M3 (D234
  (2), (5)) the payload of `&haskell-exception` is `base`'s exception
  value (a placeholder symbol when `base` is not loaded), and every
  Haskell raise goes through one funnel, `raise-haskell-exception`
  (§8.6). When `catch#` catches it, every thunk on the update list
  above the frame's recorded head gets one shared code that raises
  the same payload again, with `slot₁` cleared to 0, so the thunk is
  unevaluated again. Forced again, it raises the same exception (the
  payload is `eq?`), never `<<loop>>`. A Chez error, a panic
  (`&haskell-panic`, which `catch#` never catches), or a raise that no
  frame catches still leaves the thunks blackholed, with their links,
  and forcing one again reports `<<loop>>` (in its owner, or once the
  owner has died, D273; any other thread blocks). From M4 a raise
  that no frame catches in a forked thread gets the re-raise update
  first (D271 (2)). Because the pop is by
  link, such a raise caught inside an enclosing thunk is healed at
  that thunk's update (the inner thunk stays blackholed with a
  dangling link). Only a catch outside every thunk leaves the head
  pointing at the raising thunk, and that code must restore the head
  (the tool rule, D234 (6)). `vhc-run` gives an uncaught Haskell
  exception the re-raise update before it resets (D234 (12)).
- `catch#` records the current update-list head and the current
  metacontinuation depth (§8.6) in its handler frame. The thunks "down
  to the handler" are those between the head and that recorded
  position; once the exception is handled, the list resumes from the
  recorded position, and metacontinuation frames above the recorded
  depth are dropped.
- *Synchronous* (`raise#`, `error`, a failed match): every thunk on the
  update list down to the handler is updated to re-raise the exception
  (as GHC).
- *Asynchronous* (`throwTo`, `killThread`, `timeout`): **resumption**,
  as GHC. At delivery, a single `call/cc` captures the thread's
  continuation `K`, together with the thread's metacontinuation frames
  (§8.6; a plain `call/cc` reaches only the innermost prompt), and every
  thunk on the update list down to the handler is **frozen** with `K`.
  The next thread that forces a frozen thunk `t` sets `t` to the
  *resumed* state with its own continuation, and invokes `K`. The
  computation continues where it stopped; when `t` is updated, the
  value goes to the new forcer. Thunks nested inside `t` finish
  normally on the way. Several frozen thunks share `K`, so `K` must be
  a multi-shot continuation; this cost is paid only at delivery.

  - **Re-freeze on update** (D57). When a *resumed* thunk `t` is
    updated and thunks outside it are still frozen with the same `K`,
    the runtime first captures the current continuation (`call/cc`),
    which is exactly "continue the next outer thunk with `t`'s value",
    re-freezes those thunks with it, and then passes the value to the
    forcer. A frozen computation is therefore never replayed: without
    this, forcing an outer frozen thunk after an inner one was resumed
    would run the rest of the inner one again (duplicated work, and
    duplicated effects under `unsafePerformIO`, breaking
    `noDuplicate#`). GHC gets the same result by freezing each thunk
    with its own stack segment (`AP_STACK`); per-thunk segments would
    need a prompt at every thunk entry, too costly on the normal path.
    The cost is one `call/cc` per resumed update that still has frozen
    outer thunks.
  - **Context of the resumed computation.** When thread B resumes `t`,
    the runtime state is spliced as for a `control0#` resumption (§8.6):
    the frozen thunks inside `t` are pushed on B's update list, with
    `t`'s link pointing to B's head; the handler frames pushed inside
    `t` (those whose recorded update-list position lies inside `t`) are
    spliced onto B's handler stack, and those outside `t` (A's) are
    dropped, so an exception escaping `t` reaches B's handlers; inside
    `t` the mask state at A's interruption point applies, and B's own
    mask state is restored when `t` is updated (as GHC, whose mask
    frames inside the `AP_STACK` are replayed).

  Cost on the normal path: maintaining the update list and checking
  the state at update. Measured on Chez 10.4.1 with a microbenchmark that
  does nothing but evaluate trivial thunks: 4.5 → 7.8 ns per
  evaluation, from the claim alone to the claim plus the update list
  and the state test (an upper bound). A prototype confirmed that an
  interrupted computation resumes instead of restarting; spike S10
  extends it to the cases above.

- Under `-threaded` (M12), the claim is a CAS on `code` (a plain write
  with one capability); the update list is still per Haskell thread,
  cached per capability. The claim is made by the runtime's
  `force-thunk`, not by generated code (D77), and the order is: CAS,
  then read `slot₁` and link (before the CAS another thread may own
  the slot). The claim must be atomic because entry clears the slots:
  a second thread entering the same thunk would find them empty. The
  invariant above still holds: a thread takes a `throwTo` only at its
  own poll points. The update needs **memory ordering** (D122): a
  reader tests `code` and then reads `slot₁`, so the writer stores
  `slot₁`, then a release fence (`memory-order-release`), then
  `code`, and the reader pairs it with an acquire; x86_64 gives this
  for free, aarch64 (two of the three target platforms) does not.

**Indirections.** An evaluated thunk still referenced from a data
structure keeps its allocated size (32 bytes or more: its slots are
cleared, not freed), where GHC's GC removes the indirection. Chez's
GC cannot do this, so the generated code does it:

- **Write-back:** when generated code forces a lazy field that a
  `case` bound, it stores the value in the field (fields are mutable,
  §8.1). The store is at the force, not at the read: the forcing
  `eval` of the field's binder, in the same Scheme procedure as the
  `case` (D212). Forcing at the read would force fields the
  alternative never uses. The write happens once per field. It covers record
  fields and pair car/cdr. It stores the value for an unevaluated and
  for an already-evaluated thunk. It is a plain store after
  `force-thunk` returns, outside the D109 windows: an interrupt before
  the store leaves an evaluated thunk in the field, which is still
  valid, and repeating it is idempotent. A non-thunk is never stored
  again. A raise stores nothing.
- No path compression is needed: a thunk's value is always in WHNF
  (§7.3, D123), so an evaluated thunk never points at another thunk.
- Strictness analysis and cheap eagerness (§7.4) reduce the number of
  thunks in the first place.

The exact write-back policy (which `case` sites, cost of the write
barrier) is decided by spike S5.

**Selector thunks** (`case p of (a, _) -> a`), the source of the
`let (a, b) = …` space leak that GHC's GC fixes: they get their own
record kind and are registered in a weak list. A
`collect-request-handler` runs after each collection and, for each
selector thunk whose source is evaluated, drops its reference to the
source: if the selected field is in WHNF the selector thunk **becomes
an evaluated thunk holding it**; if the field is still a thunk, the
selector thunk becomes an ordinary unevaluated thunk whose code forces
that field (an evaluated thunk never holds a thunk, D123). Chez
cannot replace the references to an object, so the thunk itself
remains until write-back removes it (above).
The sweep costs time proportional to the live unevaluated selector
thunks; whether it runs after every collection or only after
collections of older generations is decided with S5.

`atomicModifyMutVar2#` makes such a thunk too (`sel_0` of the new
pair, D236 (8)). In M3 it is a plain thunk, so it keeps all of the
pair alive until it is forced. The selector-thunk kind should cover
it.

**CAFs** (top-level thunks) are retained forever (GHC collects them).
Known divergence.

### 8.3 Primitive types

| GHC | Chez |
|---|---|
| `Int#`, `Int64#` | Exact integer in [-2⁶³, 2⁶³): inlined generic arithmetic with a fixnum fast path, wrap on the slow path |
| `Word#`, `Word64#` | Exact integer in [0, 2⁶⁴), same scheme |
| `Int8#`…`Int32#`, `Word8#`…`Word32#` | Fixnums, `fx` operations plus mask / sign extension |
| `Char#` | **Fixnum code point** (Haskell allows surrogates, Chez chars do not); converted at the boundary with Scheme strings |
| `Double#` | Flonum |
| `Float#` | Flonum holding a binary32 value, rounded with `flsingle` after each arithmetic operation (negate, fabs and the comparisons need none) |
| `Addr#` | **Raw machine address**: an exact integer in [0, 2⁶⁴), accessed with `foreign-ref` / `foreign-set!` |
| `ByteArray#`, `MutableByteArray#` | Bytevector; **pinned** arrays are immobile bytevectors (`make-pinned-bytevector`); `byteArrayContents#` is `pinned-bytevector-address` |
| `Array#`, `SmallArray#` and mutable variants | Vectors, elements stored unforced; fresh empty arrays share `#()` (§11) |
| `MutVar#` | Box, contents unforced; every read-modify-write op is a `box-cas!` loop |
| `MVar#` | A sealed record: the slot and a FIFO queue of blocked threads' waiters; a private marker means empty (§8.6, D272) |
| `TVar#` | A sealed record with one mutable slot (M4 adds the version and the wait queue) |
| `ThreadId#` | The thread record (§8.6) |
| `PromptTag#` | A fresh record compared with `eq?` (§8.6) |
| `Weak#` | **Ephemeron** (GHC's key/value semantics for keys with identity: `MutVar#`, `MVar#`, arrays, records; see the notes below, D122) plus one guardian for finalizers, run after a collection (§8.6, D103) |
| `StablePtr#` | Fixnum index into a table (rep addr); see the notes |
| `StableName#` | A sealed record, one per object, from a weak `eq?` hashtable |
| `State#` and other zero-width types | **Erased**; a parameter of such a type is a dummy argument, except in functions whose calls are all known and saturated (§7.3, D29, D53) |
| Unboxed tuples | Non-zero parts as multiple values (`values` / `let-values`); none: one unspecified value |
| Unboxed sums | A word tag + GHC's slots (§7.3), as multiple values |

Notes:

- **Exact 64-bit `Int`/`Word`** is forced by compiling GHC's `base`,
  which assumes `WORD_SIZE_IN_BITS == 64` (Chez fixnums are 61 bits).
  Values in [2⁶⁰, 2⁶³) are bignums: correct but slow; only hashing and
  bit-twiddling code meets them. Measured by S3 (D222): loops on
  fixnum values run 1.0–1.25× plain fixnum code (2.0–2.4× for code of
  int ops only, mostly the checks of the generic `+ - *`); hash, FNV
  and SWAR loops run 30–130× and allocate 60–255 bytes per step.
  Exact 64-bit is kept.
- **`Addr#` as a raw address** matches GHC's semantics: an `Addr#` does
  not keep its bytevector alive; `touch#`/`keepAlive#` are required, a
  contract `base` already respects.
- **String literals** (`"foo"#`): `(make-string-literal bv)` in `(vhc
  runtime ffi)` gives an immobile bytevector with the bytes and a
  trailing NUL, registered in a runtime-wide strong list. Literals are
  immortal, so an `Addr#` into one, including one moved by
  `plusAddr#`, is always valid (cp0 drops a module variable that only
  feeds an address, so "kept alive by the module" would not hold).
  Codegen makes one per string-table entry at module load, in the
  top-level variable `U:M.%sK` (K the entry's index), which holds its
  address (§9.1). Writing into a literal mutates it silently
  (GHC: segfault). The registry leaks under live reload and needs a
  lock in M12. A fast path of `unpackCString# "…"#` that does not go
  through raw memory is deferred to M5 (human, 2026-12-04; §14 item
  43): M2 and M3 read the bytes through the address.
- `reallyUnsafePtrEquality#` is `(if (eq? a b) 1 0)`. It differs from
  GHC both ways: write-back can swap one of two references to a thunk
  for its value (0 where GHC might say 1, which GHC allows), and two
  equal fixnum values (`I# 5`, `C# 'a'`, a nullary constructor) give 1.
  `unsafeCoerce#` is the identity between types of the same rep
  (§7.3).
- **`Weak#` keys without identity** (D122). GHC documents weak
  pointers as reliable only on keys with identity (which is why
  `mkWeakIORef` uses the `MutVar#`). Here two more cases differ: a key
  that is a thunk when the weak pointer is made is a different object
  from its value, so once references to it are replaced by the value
  (write-back, §8.2) the key dies and the finalizer may run early; a
  key represented as a fixnum (`Int`, `Char`, a nullary constructor,
  §8.1) never dies, so its finalizer never runs before exit. Listed
  in §11.
- **`Weak#` in M3** (D234 (10)). A record with an ephemeron `(key .
  value)` and, once it has a finalizer, a second one `(key . cell)`.
  The runtime holds every live weak in an ephemeron `eq?` hashtable
  from the key to its weaks. So while the key lives, its weaks'
  values and finalizers live, even if the program dropped the weak,
  and neither keeps the key alive (GHC's MarkWeak). The cell holds
  the Haskell finalizer, the C finalizers (newest first), the value
  while there are C finalizers (GHC #10904), a dead flag, and its
  weak until the cell is killed. The cell is the key's
  representative in one unordered guardian. Chez traces it only
  after it sorts the guardian's entries, so a finalizer that refers
  to the key doesn't hide the key's death. A dead cell stays in the
  guardian until its key dies. `finalizeWeak#` kills the weak and its
  cell, runs the C finalizers at once (as `stg_finalizzeWeakzh`), and
  returns the Haskell finalizer for the caller to run. A CAF key
  never dies (CAFs are retained), like a fixnum key.
- **`StablePtr#`** (D234 (11)): a fixnum index from 1 into a growable
  vector with a LIFO free list; 0 is NULL. Its rep is addr, so
  `castStablePtrToPtr` is the identity and a value round-trips
  through raw memory. The objects behind live pointers are roots.
  Misuse (deref of 0, or deref or free of a freed slot or an
  out-of-range index) is a Chez error that `catch#` does not catch;
  free of 0 is a no-op. Misuse is detected only until the slot is
  reused. The six `StablePtr` element ops of
  `Addr#` and arrays are aliases of the `Addr` ones.
- **`StableName#`** (D234 (11)): a sealed record whose number comes
  from a counter from 1 and is never reused. There is one per object,
  in a weak `eq?` hashtable, so a name does not keep its object
  alive. An evaluated thunk is named as its value (GHC's
  `removeIndirections`), an unevaluated one as itself.
  `eqStableName#` is `eq?`. Equal fixnum-represented values (`Int`,
  `Char`, nullary constructors) share a name, and stay in the table
  for good.
- **`MutVar#`** (D236 (8)): new, read and write are `box`, `unbox`
  and `set-box!`. `casMutVar#` gives `(values 0 new)` or `(values 1
  cur)`, comparing with `eq?` (equal fixnums succeed). A failure while
  the box still holds `old` is spurious and retried.
  `atomicModifyMutVar2# mv f`: `z` is a thunk of `f x`, `y` a thunk of
  `sel_0 z`, the contents become `y`, and the result is `(values x
  z)`. `atomicModifyMutVar_#` stores `z` and returns `(values x
  z)`. `sel_0` forces `z` and takes field 0 of a constructor record or
  the car of a pair. Anything else is a Chez error that leaves `y`
  blackholed.
- **`Array#`, `SmallArray#`** (D236 (7)): all four types are a Chez
  vector. The 31 primops are in `(vhc runtime primops-array)`, and
  the `SmallArray#` ones are aliases of the `Array#` ones. Bounds are
  checked at level 2 for read, write, index, cas, and copy with n > 0
  (GHC checks nothing without `-fcheck-prim-bounds`).
  `unsafeFreeze`/`unsafeThaw` are the identity. Freeze, thaw and
  clone copy a slice; with n = 0 nothing is checked. `casArray#` and
  `casSmallArray#` give `(values 0 new)` or `(values 1 cur)`, compare
  with `eq?`, retry a spurious failure, and need no window
  (`vector-cas!`). `shrinkSmallMutableArray#` is not in the runtime
  (revisit in M5).

**Primop procedures** (`docs/runtime.md`, D201). Each primop is an
exported procedure of a `(vhc runtime primops-…)` library (`int`,
`narrow`, `float`, `addr`, `bytearray`, `array`, `misc`), or of
`(vhc runtime thread)`, `control`, `mvar`, `mutvar`, `stm`, `weak` or
`stable` (§8.6). Its name is `prim:`
followed by the occ with every `#` written `^` (`+#` → `prim:+^`,
`/=##` → `prim:/=^^`). `#` can't be in an r6rs identifier. `^` can,
and no occ has one, so the rule is invertible. `primop-symbol` and
`decode-primop` in `(vhc backend names)` are the only implementation.
The contract:

- A procedure takes only the args whose rep is not `zero`; codegen
  drops State# and `(# #)` atoms. A tuple result is `(values …)` of
  its non-zero parts. With no non-zero part, the procedure returns
  exactly one unspecified value, which codegen never reads; never zero
  values. A continuation-style primop (`catch#`, …) returns one value,
  whatever its rep variable (§7.3, D237).
- Comparisons give the fixnum 0 or 1.
- Arguments are canonical and never checked: `Int#`/`Int64#` is an
  exact integer in [−2⁶³, 2⁶³), `Word#`/`Word64#` in [0, 2⁶⁴), `Char#`
  a fixnum code point. Arithmetic is generic, then a wrap: a fixnum is
  always in range; otherwise `(- (logand (+ r 2^63) 2^64−1) 2^63)`, or
  `(logand r 2^64−1)` for words. `fx+/wraparound` wraps at 61 bits, so
  it is not used for 64-bit types. Narrowings keep the low N bits,
  sign-extended for Int.
- `IntN#` (N = 8, 16, 32) is a fixnum in [−2^(N−1), 2^(N−1)),
  sign-extended; `WordN#` a fixnum in [0, 2^N), zero-extended. Every
  result is canonical: take the low N bits, then for Int subtract 2^N
  when they are ≥ 2^(N−1). (Not `(x + 2^(N−1)) & mask − 2^(N−1)`:
  after `fx*/wraparound`, the `fx+` can overflow.) `fx+`/`fx-` are safe
  on canonical values; 32-bit products and left shifts use
  `fx*/wraparound` and `fxsll/wraparound`; `intToIntN#` and
  `wordToWordN#` use generic `logand`.
- `Double#` is a flonum; `Float#` a flonum that holds a binary32 value
  (`(fl= x (flsingle x))`, or NaN). For + − × ÷ and sqrt, "do it in
  double, then `flsingle`" is exact, because 53 ≥ 2·24+2. negate, fabs
  and the comparisons need no `flsingle`. `float2Double#` is the
  identity and `double2Float#` is `flsingle`. Comparisons follow IEEE:
  NaN is unordered, so `==` and `<`… give 0 and `/=` gives 1. Negate
  keeps −0.0. `int2Double#`/`word2Double#` use `fixnum->flonum` or
  `inexact`, which round right. `int2Float#`/`word2Float#` must round
  once: up to 2⁵³ it is `(flsingle (fixnum->flonum x))`; above, cut |x|
  to 53 bits with a sticky bit, then `inexact` and `flsingle`.
  `(flsingle (inexact x))` is wrong: 2⁶⁰+2³⁶+1 gives 2⁶⁰, but GHC
  (`cvtsi2ss`) gives 2⁶⁰+2³⁷. `double2Int#`/`float2Int#` truncate.
  The `flsingle` after each op is kept (the human's call, D222 (4)):
  results stay GHC-exact, and it costs 1.0–3.0× over `Double#` (S3:
  1.8–2.0× on a Mandelbrot loop, 2.9× on an unboxed latency chain,
  1.05× on a throughput-bound map). `Float#` allocates no more than
  `Double#`.
  Transcendentals (D236 (5)): `Double#` uses glibc's double functions
  (Chez's `fl…`, or libm through `foreign-call`), so it has the same
  bits as GHC. `Float#` is the libm double result rounded once with
  `flsingle`. It can be 1 ulp from GHC, which calls glibc's float
  functions; ours is the more accurate one (glibc 2.42: sin 0.69% of
  inputs, cos 0.66%, log 0.01%, exp 0.004%, `powerFloat#` about 0.06%
  of random pairs). A binary32 signalling NaN turns quiet (bit 22
  set) when it becomes a flonum. `rintDouble`/`rintFloat` give +0.0
  for |x| ≤ 0.5. The libm functions with no `fl` version (`sinh`,
  `cosh`, `tanh`, `asinh`, `acosh`, `atanh`, `expm1`, `log1p`) are
  looked up at their first call.
- `Addr#` is canonical like `Word#`. `nullAddr#` is `(lit nulladdr)`,
  printed as 0. `plusAddr#` wraps mod 2⁶⁴, `minusAddr#` wraps to an
  `Int#`, the comparisons are unsigned. `remAddr#` is the unsigned rem
  of the words. `addr2Int#`/`int2Addr#` keep all 64 bits.
  `index/read/write<T>OffAddr#` is `foreign-ref`/`foreign-set!` with
  offset i·size (the type map in `docs/runtime.md`). Char/WideChar
  reads zero-extend, and writes keep the low 8/32 bits. A bad address
  is undefined and may kill the process.
- `ByteArray#` is a bytevector; pinned means immobile. new uses
  `make-bytevector` (garbage contents) or `make-pinned-bytevector`,
  which is 8-byte aligned (§11). `newAlignedPinnedByteArray#` takes
  alignments up to 8; above 8 is a Chez error (D236 (6)).
  freeze/thaw are the identity, and sizeof is `bytevector-length`.
  contents is `pinned-bytevector-address`: valid while the array
  lives if pinned, until the next collection if not. The runtime's
  own ops (copies to or from an `Addr#`, set, compare) take an
  unpinned array's address only inside an interrupt window, after
  every check (§8.2). The pinned test is `pinned-bytevector?` (§8.8),
  and weakly pinned = pinned (GHC also says 1 for a large unpinned
  array). Element access uses the native-endian bytevector ops at
  byte index i·size, so it is aligned. `index/read/writeWord8ArrayAs
  <T>#` and `…Word8OffAddrAs<T>#` (14 types) take a byte offset, with
  native byte order and no alignment rule (unaligned `Addr#` access
  works on x86-64 and aarch64, D28). The array versions are checked
  over [i, i+size). Copies between arrays are `bytevector-copy!`;
  copies to and from an `Addr#` are libc `memmove`, so every copy is
  overlap-safe. set and compare use `memset`/`memcmp`, and compare
  gives −1, 0 or 1. Their bounds follow GHC's `-fcheck-prim-bounds`
  rule (nothing is checked when n = 0), at every build level. Shrink
  is in place, length 0 included (`bytevector-shrink!`, §8.8). Resize
  shrinks in place and grows into a new unpinned array. Out of range
  raises at level 2 (GHC corrupts memory). Chez's liveness is
  precise, so `touch#` and `keepAlive#` use Chez `keep-live`.
- `primops-misc`: `raiseDivZero#`, `raiseOverflow#` and
  `raiseUnderflow#` take no args and raise payloads `divZero`,
  `overflow`, `underflow`. `reallyUnsafePtrEquality#` as above.
  `prim:dataToTagSmall^` and `prim:dataToTagLarge^` are aliases of
  `data->tag`.
  By policy, as GHC's non-profiling, non-threaded RTS (D236 (9)): the
  CCS ops give 0, the trace ops and the 16 prefetch ops do nothing,
  `whereFrom#` gives 0 and writes nothing, and `clearCCS#` and
  `annotateStack#` run `io` and return its one value. `delay#`,
  `waitRead#` and `waitWrite#` are in §8.7 and D236 (10).
  `rts:reallyUnsafePtrEqualityUpToTag` is `(if (eq? a b) 1 0)`, a
  primcall.
- Sparks, in `(vhc runtime thread)` (D236 (9)): there is no spark
  pool. `par#` gives 1, `spark#` its arg, `getSpark#` `(values 0 0)`,
  and `numSparks#` 0.

The runtime has 711 of the 735 table primops (M3, D236 (1)). The other
24 are listed in `docs/runtime.md` "Not in the runtime": six wait for
M4 (threads and continuations), `shrinkSmallMutableArray#` is to be
revisited in M5, heap inspection and compact regions are left out
(§11), and `tagToEnum#` is lowered away. For a table primop
with no runtime export, codegen emits `(error 'vhc "unsupported
primop OCC")` at the call site, with no args: a Chez error, not a
`&haskell-exception` (D116's rule, D215). It gets the set from
`library-exports` of `(vhc runtime)` at compile time, not from a
hard-coded list: `vhc-backend compile` loads the umbrella once per
run and passes the names to codegen. No primop is open-coded: Chez
inlines the small runtime procedures through the umbrella.

**Undefined cases.** Where GHC is undefined we choose:

| Case | Ours | GHC |
|---|---|---|
| quot or rem by 0, any width (`remAddr#` too) | raises `&haskell-exception`, payload `divZero`, message "divide by zero" | SIGFPE |
| Signed minBound quot −1 | minBound; rem −1 gives 0 | `idiv` traps |
| Shift count < 0 or ≥ the width | 0, for L, RL and RA | ConstantFold's silly-shift rule gives 0; the NCG masks the count |
| `chr#` of a bad code point | the number back; later `Char#` comparisons are signed and the value may not be a fixnum, so later uses are undefined | undefined |
| `double2Int#`/`float2Int#` of NaN, ±inf, or out of [−2⁶³, 2⁶³) | minBound | x86_64 `cvttsd2si`; aarch64 would saturate |
| NaN sign and payload | not promised | not promised |
| `quotRemWord2# hi lo d` with hi ≥ d (d = 0 raises, D225) | the quotient wrapped to its low 64 bits, the remainder exact | x86 `div` traps |
| bits above N of `byteSwap16/32#` and `bitReverse8/16/32#` | 0 | undefined (the NCG leaves garbage for `bitReverse16#`) |
| `mulIntMayOflo#` | exact: 0 iff the product fits an `Int#`, else x86-64 GHC's `(lo>>63) − hi` | may say 1 when it fits |
| `min`/`max` of `Double#`/`Float#` with a NaN, or 0.0 against −0.0 | the second arg | unspecified (x86 `-O0`: the second, `minsd`/`maxsd`) |
| `decodeDouble_2Int#` of ±0.0 | (1, 0, 0, 0) | the sign word is not written |
| `__int_encodeDouble` of minBound | positive: (minBound, 0) is +2⁶³, as GHC's compiled RTS | C signed overflow |
| `copyAddrToAddr#`, `setAddrRange#` with n < 0 | a Chez error | crash |
| the NonOverlapping copies on overlap | correct (`memmove`) | undefined |
| `compareByteArrays#` | −1, 0 or 1 | `memcmp`'s value (only the sign is documented) |
| `newAlignedPinnedByteArray#` with alignment 0 or not a power of two | accepted (8-aligned) | an RTS assertion |

The oracle never runs these cases, except the narrow swap and reverse
ops, where it narrows GHC's result to N bits. `rt-primops.ss` and
`rt-primops-mem.ss` test them.

**Inlining.** Chez inlines a small exported primop body that uses only
primitives and constants (also through an alias) into importers. A
call to any helper stops that. The inlined code keeps the runtime's
level 2 (`#2%+`), even inside level-3 code. `rt-primops.ss`
hard-checks a hot set at levels 2 and 3, because a later edit could
silently stop it: `+# -# *#`, `andI# orI# xorI# notI#`, the `Int#`,
`Word#` and `Char#` comparisons, the add and sub of every narrow width,
the six comparisons of `Double#` and `Float#`, `+## -## *## /##` and
their `Float#` versions, `indexCharOffAddr# plusAddr# minusAddr#
eqAddr# neAddr#`, `indexCharArray# readCharArray# writeCharArray#
sizeofByteArray#`, and `reallyUnsafePtrEquality#`. These stay calls:
quot, rem and quotRem of every width, the `Int#`/`IntN#` L and RL
shifts, `double2Int#`, `float2Int#`, `int2Float#`, `word2Float#`,
`remAddr#`, the three raises, the dataToTag aliases, the carry and
double-word ops, `pdep`, `pext`, `byteSwap32#` and the 64-bit
`byteSwap`, decode, fma, and the libm ops that go through
`foreign-call`. Codegen open-codes only what isn't inlined, if
anything.

**Testing.** `tests/unit/rt-primops-oracle.ss` compares every primop
of the int, narrow, float, addr and bytearray libraries with GHC
9.14.1 running `tests/run/oracle/Oracle.hs` (built with `-O0`,
NOINLINE inputs, everything in `build/oracle`; 54,303 lines, 580
primops; the 17 `Float#` libm ops may be 1 ulp off GHC, at most 5
lines). It prints a skip line when GHC is missing or another
version. Oracle tokens `d:HEX16`/`f:HEX8` are raw bits (from
`castDoubleToWord64`/`castFloatToWord32`), and a NaN result is
`d:nan`/`f:nan`, so all NaNs compare equal. The memory mode uses a
32-byte pattern P and the arg tokens `L` (the literal P), `A` (the
address of a pinned copy) and `B` (a bytevector copy); a line with an
`A` or `B` arg ends with the buffer after the call (`x:HEX64`), a
write's result is `_`. The allocators, the contents ops, freeze and
thaw are not oracled (`unoracled`), nor are `primops-array`,
`primops-misc` and the libraries of §8.6. `rt-primops-mem.ss` tests
literals, pinning, `Addr#` wraps and `ByteArray#` bounds, the bulk
ops under collections and a race test of the atomics.
`tests/unit/primops-contract.ss` checks that the exports are table
primops with the contract's arity and result count, and that the
table minus the exports is the list of 24.

### 8.4 `IO`

`IO a = State# RealWorld -> (# State# RealWorld, a #)`. The `State#`
parameter is kept as a dummy argument (§7.3, D29) and the result tuple's
`State#` component is erased, so an `IO a` action is `(lambda (s) a)`,
a procedure of arity 1 whose argument is ignored. Running `main` is
calling it with the dummy argument. Effect order is guaranteed by the
state tokens, which stay in the IR until codegen (§7.3, D33).

### 8.5 Functions and calling convention

- A function of manifest arity *n* is a Chez `lambda` with *n*
  parameters. It returns a value in WHNF (§7.3, D123). Zero-width parameters are dummy arguments, except in
  functions whose calls are all known and saturated (§7.3, D29, D53).
- **Known saturated call**: direct Chez call; to a binding of another
  module, a call through its top-level variable, without an arity check
  (§9.1). Except between top-level bindings in `-O0 -flive`, which are
  unknown calls (`apply`, M11).
- **Unknown call** (`apply`, `(vhc runtime apply)`, D199):
  **eval/apply** with the arity mask of the procedure. `apply` gets a
  function value in WHNF: lowering writes the `eval` (D123). The
  runtime never forces it. `(applyN f a1 … aN)` for N = 1…4, and
  `(apply-fn f a …)` from 5 arguments, read the arity mask of `f`
  (prims' `arity-mask`):
  - exact (bit N set): the call, in tail position;
  - fewer: a PAP, a Chez procedure whose arity mask is exactly
    2^(arity − N);
  - more: call `f` with its arity's worth, then apply the result
    (WHNF, D123, not forced) to the rest.

  A function value has a one-bit mask. A mask with several bits goes
  through when it has bit N, else it is treated as its smallest arity.
  Codegen never makes one. Arity 0 (mask 1), mask 0, a rest lambda in
  the slow path, or an `f` that is not a procedure is a Chez `error`,
  not a Haskell exception (a compiler bug); a thunk gets its own
  message. Masks are bignums from 60 parameters (fixnums have 61
  bits), so bits are read with `bitwise-bit-set?` off the fast path.
  Dummy arguments (D29) count like any other: `(apply1 io 0)` runs an
  `IO` action.
- **A PAP is a Chez procedure** with exactly the remaining arity. Up
  to 4 captured arguments and 8 parameters in all, it is a plain lambda
  from a table. Beyond that, it is a Chez arity wrapper procedure (mask
  2^r) around a rest lambda that re-enters `apply`. Both are plain Chez
  procedures with an exact mask, so every function value is a plain
  Chez procedure: no wrapper record (D182). A PAP of a PAP is a nested
  closure (GHC flattens; we don't). PAPs of known functions (`pap f a…`
  in the IR) are lambdas emitted by codegen, with no runtime helper.
- **Join points** are local `lambda`s called only in tail position;
  Chez compiles them to labels. A nullary join point (§7.3, D91) is a
  local `lambda` with no parameters: the rule that a function always
  keeps one parameter (§7.3) concerns Haskell functions, which can be
  partially applied, not join points. A join drops all its zero-width
  parameters, and a jump picks its arguments by the label's parameter
  reps. Probed on Chez 10.4.1 at levels 2 and 3 (`bytes-allocated`):
  a join with free variables and two jumps, a `joinrec` loop, and a
  join in a non-tail position (an `eval` rhs) allocate nothing, so
  there is no lambda lifting (D214).
- **Stack**: Chez stacks grow in segments; deep recursion does not
  overflow. The stack limit (`-K`, §8.9) is a policy of our runtime
  (D125, D270): at the one timer expiry per slice the scheduler walks
  the stack segments below the current one, from
  `$current-stack-link` along `$continuation-link`, and adds the
  current segment's used part, `$continuation-stack-clength` (all in
  words, in `(vhc runtime prims)`, §8.8). There is no capture. If the
  total exceeds the limit, the thread receives `StackOverflow` as an
  async exception, as GHC. The check is periodic: a thread may exceed
  the limit by what it pushes during one time slice, which is enough
  to stop runaway recursion. The default limit is GHC's, 80% of
  physical memory.

Measured on Chez 10.4.1, `optimize-level 3`, 10⁸ calls, written as
generated code is (in parentheses: the 2026-11 numbers on Chez 10.3,
from a lost script; P got the new order on 10.3.0 too):

| Variant | Time |
|---|---|
| Direct call | 0.092 s (0.25 s) |
| Check via `procedure-arity-mask` | 0.188 s (0.54 s) |
| Check via internal `$code-arity-mask` | 0.118 s (0.47 s) |
| Wrapper record with an `arity` field | 0.105 s (0.82 s) |

On the call path alone the wrapper is now cheaper than both checks,
about 15% over a direct call. It still adds one object per function
value and PAP (16 bytes or more) and its allocation, which this bench
does not measure. No wrapper stays (D182).

S2's loops (D221; `spikes/s2-dispatch/`, `reference.tsv`, level 3, the
runtime at level 2): ns per loop step, the loop included (a direct
call of `add1` in such a loop is 1.45 ns), and bytes per step. "Over"
means over-applied (more args than the arity), "under" means
under-applied (fewer: a PAP).

| Call | ns | Bytes |
|---|---|---|
| Direct call by name (another module's variable), 1 / 2 / 5 args | 1.45 / 2.32 / 3.45 | 0 |
| `apply1` / `apply2` / `apply3` / `apply4`, exact | 2.88 / 3.67 / 3.48 / 4.35 | 0 |
| `apply-fn`, exact, 5 args | 12.91 | 80 |
| `apply2`, over-applied (arity 1: call, then `apply1`) | 6.41 | 16 |
| `apply-fn`, over-applied (arity 3: call, then `apply-fn` of 2) | 26.07 | 160 |
| `apply1`, under-applied: table PAP, then `apply1` | 8.23 | 32 |
| `apply1`, under-applied: wrapper PAP (9 params), then `apply-fn` of 8 | 43.23 | 352 |
| `apply-fn`, under-applied: wrapper PAP of 5, then `apply3` | 41.12 | 272 |
| 2 calls of a small fun: through another module's variable | 6.74 | 0 |
| the same, through the module's own variable | 7.13 | 0 |
| the same, known (`letrec`) | 6.23 | 0 |
| the same, inlined | 5.65 | 0 |

### 8.6 Exceptions and concurrency

- **Exceptions**: a per-thread handler stack in the runtime state;
  escapes via `call/1cc`. Not R6RS `guard`: Haskell's semantics (mask
  state, `catch#` restoring the mask, async exceptions) are implemented
  by the runtime.
- **M3: one thread** (D231, D234). There is no scheduler yet:
  - *handler stack:* the thread's `handlers` field is a list of
    `handler-frame` records (handler, update-list head, mask, the
    `call/1cc` escape), innermost first. `raise-haskell-exception` in
    `(vhc runtime exception)` is the one funnel; no `guard` or
    `with-exception-handler`. A landing pops the frame, runs the
    re-raise walk (§8.2), and restores the head and sets the mask
    (below). Then it runs the handler;
  - *mask:* the handler runs masked, as `stg_raisezh`: 1 stays 1,
    else 2, set before the handler is forced. When the saved mask was
    0 it goes back to 0 after the handler returns, so the handler
    call is in tail position only when the saved mask is not 0. The
    mask primops set the mask, run `io`, and restore the old mask on
    a normal return; when the mask already has the new value they
    call `io` in tail position. An exception restores the mask
    through the `catch#` frame (saved at the push). That equals GHC's
    replay of mask frames, because every IO action returns with the
    mask it was entered with (Note [Mask frames] in `(vhc runtime
    control)`). GHC's frame-popping optimisation is not ported. M4
    delivers pending exceptions at unmask and on a return to 0;
  - *STM:* an undo log for one thread. `writeTVar#` logs `(tvar . old
    value)` and writes in place. On an exception `catchSTM#` restores
    the old values down to its mark, `catchRetry#` does the same on a
    retry, and `atomically#` on either. Retry is not an exception:
    `retry#` calls the innermost escape of `catchRetry#` or
    `atomically#`. `atomically#` and `catchSTM#` push normal handler
    frames; `catchSTM#`'s handler is not masked (GHC's
    CATCH_STM_FRAME). A retry that reaches `atomically#` rolls back
    and raises `BlockedIndefinitelyOnSTM`; a nested `atomically#`
    raises `nestedAtomically`. After a retry the mask is the one
    saved at `catchRetry#`'s or `atomically#`'s entry (D235);
  - *finalizers:* `take-dead-weaks!` kills each handed-back cell and
    its weak, runs the C finalizers, and returns the Haskell ones for
    one batch thread (`runFinalizerBatch`). `finalizeWeak#` kills the
    cell first, so a finalizer never runs twice. In M3 nothing polls
    and nothing runs at exit (D231);
  - a Scheme-level escape across `catch#` frames (a Chez error, a
    panic) leaves the frames, the head, the mask and the transaction:
    a tool resets them (the tool rule, D234 (6)).
- **Delimited continuations** (`prompt#`, `control0#`, `newPromptTag#`;
  D57) are implemented in the runtime with a **metacontinuation**, the
  design of Racket CS (`rumble/control.ss`):
  - the metacontinuation is a list of prompt frames, each with its tag,
    held in the Haskell thread record and saved and restored by the
    scheduler on a context switch, like the update-list head (§8.2);
  - `prompt#` runs its body in an empty Chez continuation
    (`call-in-continuation`, `$null-continuation`) and pushes a frame
    holding the outer continuation, the tag, the update-list head and
    the handler-stack position;
  - `control0#` captures with `call/cc`, which reaches only up to the
    innermost prompt, pops frames up to the one with the matching tag
    and keeps them with the captured continuation; applying it pushes
    them back;
  - **as GHC, capture fails** if the continuation would include a thunk
    under evaluation (the update-list head differs from the one
    recorded by the prompt) or part of an STM transaction (Note [When
    capturing the continuation fails] in `rts/Continuation.c`);
  - the mask state is saved at capture and restored on resumption, and
    the handler frames inside the captured region are spliced onto the
    resuming context's handler stack, with the same mechanism as the
    resumption of frozen thunks (§8.2).

  Cost is paid only by programs that use the primops, at `prompt#` and
  `control0#`. Generated code and the runtime never use `dynamic-wind`,
  so Chez's winders need no special handling (the interoperability
  problem of Chez issue #746 concerns code that uses the host's
  `call/cc` and `dynamic-wind`, which Haskell code cannot, D46). The
  internal primitives are confined to `(vhc runtime prims)` (§8.8).
  A Chez-native implementation (issue #746, SRFI 248) would replace
  this if it ever lands; SRFI 248 has no prompt tags, so tags would
  still be built on top.
- **Green threads (one capability, M4)**: preemption is built directly
  on Chez's **timer interrupt**, not on Chez engines (D93). The
  scheduler arms the timer (`set-timer`) when it resumes a thread; the
  `timer-interrupt-handler` captures the thread's continuation with
  `call/1cc` and returns to the scheduler, which is exactly what
  blocking does, so there is one switching mechanism (with one runnable
  thread the handler does not capture, D270). Timer expiry is
  the preemption point and the safe point where pending async
  exceptions are delivered (if unmasked); delivery freezes the thunks
  the thread is evaluating (§8.2). As GHC, a pending exception is also
  delivered when the thread unmasks, and when a masked (but not
  uninterruptible) thread blocks in an interruptible operation.
  Blocking (`MVar`, blackholes, IO) captures the thread's continuation
  with `call/1cc` and returns to the scheduler.
  Chez's engines cannot be used: they do not nest (`make-engine`
  raises "cannot nest engines"), and a callback needs a nested
  scheduler loop (§8.7). With the timer nothing nests: a nested loop
  is one more loop arming the same timer, which Chez keeps per OS
  thread (as M12 needs). The timer is armed even while only one thread
  exists: signals do not need it, but the stack limit is checked at
  its expiry (§8.5, D125). S4 is done (D270): an expiry every N/10
  ticks with a clock read costs about 1.3% of group A's geometric-mean
  R on a quiet machine, arming alone about nothing. The human chose to
  arm the timer in every program with one expiry per slice, as GHC's
  tick; the clock read, the `-K` walk and the allocation check run
  only at that expiry. The fallback (arm it only when a second thread
  exists, D126) is not used. The threshold and the procedure were
  D267.
- **Each thread runs in an empty Chez continuation** (D271):
  `call-in-continuation` of `$null-continuation`, or a `call/cc` base
  in the portable variant. A thread never returns: it ends by jumping
  to the next one. No handler of the caller is on its stack, so a
  raise no `catch#` takes goes to `base-exception-handler`: a Haskell
  exception ends a forked thread (status died, after the re-raise
  update, silent as GHC's RTS), anything else is an internal error,
  exit 2. `main` is scheduled the same way, and Note [Program exit]'s
  rows are the base handler's (§9.1, D247). Any idle loop the
  scheduler runs (timers, IO, deadlock) also runs in an empty
  continuation, else the last blocked thread's frames stay reachable.
- **Blocking `MVar#`** (M4, D272): GHC 9.14.1's protocol
  (`rts/PrimOps.cmm`). Each `MVar#` has one FIFO queue of waiters; a
  blocked thread's `blocked-on` is its own waiter. `readMVar#` on
  empty pushes at the front, so readers wake newest first, as GHC. A
  take on a full `MVar#` does the first blocked putter's put; a put
  on an empty one wakes every reader at the head, then hands the
  value to the first taker, and the `MVar#` stays empty. Woken
  threads go to the back of the run queue and the waker keeps
  running; a woken thread already has its value (no barging). Status
  1 (`BlockedOnMVar`) or 14 (`BlockedOnMVarRead`) while blocked. Each
  primop body is one interrupt window. Until S04.T03 a deadlock is
  sched's "no threads to run" error (D271 (3)).
- **Blocking on a blackhole** (M4, D273): a thread that forces a
  thunk another thread evaluates blocks with status 2
  (`BlockedOnBlackHole`) on the thunk's waiters (§8.2); its
  `blocked-on` is its own waiter. The update and the re-raise update
  wake the waiters, newest first, to the back of the run queue.
- **Unreachable blocked threads and finalizers** (D103), which GHC's
  collector handles and Chez's does not:
  - *reachability:* the scheduler holds strongly only the threads that
    are runnable or waiting on a timer or on IO. A thread blocked on
    an `MVar`, a `TVar` or a blackhole is referenced only by that
    object's queue and by the `ThreadId`s the program holds;
  - *detection:* every thread is registered with a **guardian**. After
    a collection, the `collect-request-handler` (which also sweeps
    selector thunks, §8.2) takes the unreachable threads from the
    guardian and makes each runnable with the exception of its block
    reason: `BlockedIndefinitelyOnMVar`, `BlockedIndefinitelyOnSTM`,
    or `NonTermination` for a blackhole. As GHC, a held `ThreadId`
    keeps a thread reachable (hence `mkWeakThreadId`). A resurrected
    thread's weak `ThreadId`s are dead: the collection that finds it
    unreachable also kills them, as GHC (D263);
  - *the main thread is no exception:* it is registered like every
    other thread and the scheduler does not hold it strongly while it
    is blocked. `base` itself reaches it only through a weak
    `ThreadId` (`runMainIO`), so `mkWeakThreadId` must be truly weak.
    A deadlocked `main` whose `MVar` nothing else can reach is thus
    found unreachable and gets `BlockedIndefinitelyOnMVar`, as GHC;
  - *deadlock* (D107), as GHC's `scheduleDetectDeadlock`: when no
    thread is runnable and no timer or IO is pending, the scheduler
    runs a full collection and the detection step, which may make
    threads runnable (finalizers, resurrected threads). If nothing
    became runnable, it **waits for a signal** and then runs its
    handler: the remaining threads are blocked but reachable, for
    instance a `main` waiting on an `MVar` that a signal handler
    fills. No exception is thrown to a reachable thread. The default
    SIGINT handler is always installed, so there is always something
    to wait for; with `--install-signal-handlers=no` and no handler
    installed by the program, the runtime exits with an error message
    (GHC's scheduler keeps looping with nothing to run);
  - *finalizers:* the same handler takes dead `Weak#` keys from their
    guardian (§8.3). Haskell finalizers run in one new Haskell thread
    per batch, C finalizers (`addCFinalizerToWeak#`) are called
    directly; at exit only C finalizers are guaranteed to run, as GHC;
  - *finalizers before threads* (D108). GHC's collector first keeps
    the finalizers of dead weak pointers alive and only then looks
    for unreachable threads (`rts/sm/MarkWeak.c`), so a thread that a
    pending finalizer can wake is alive: `main` in `takeMVar done`
    with a finalizer doing `putMVar done ()` completes. Two guardians
    do not give this order: each reports what is unreachable from the
    roots, including a thread reachable only from a dead weak
    pointer's finalizer. So when one collection reports **both**
    unreachable blocked threads and dead weak pointers with Haskell
    finalizers, the handler schedules the finalizers (which are then
    strongly held), registers the threads again, and runs **one more
    collection** of the generation they are in; the threads it
    reports again are resurrected. In every other case the threads
    are resurrected at once. C finalizers do not count: they cannot
    wake a Haskell thread.

  Cost: one guardian registration per `forkIO`, and one extra
  collection in the rare case above (an unreachable blocked thread
  is an abnormal event, not a steady state).
- **STM** (M4): global lock plus transaction log (correct with one
  capability). M3 has an undo log for one thread (above).
- **`-threaded` (M12)**: one scheduler per OS thread (capability),
  CAS-based blackholing, `atomicModifyMutVar2#` with CAS, fine-grained
  STM, safe FFI calls releasing the capability. The pinned Chez
  (10.4.1, §8.8) is a threaded build, with `fork-thread`, `box-cas!`,
  `vector-cas!`.
- **`-threaded` is a link-time choice, as in GHC** (D77): generated
  code is identical in both modes and only the runtime library
  differs, so libraries are compiled once (static way only, M8) and
  `vhc -threaded` selects the threaded runtime when it assembles an
  executable. Everything that depends on the mode is behind a runtime
  procedure:
  - thunk entry and update (`force-thunk`, §8.2), and the capability's
    update-list location;
  - the primops whose implementation differs (atomic primops on raw
    memory below, `atomicModifyMutVar2#`): codegen always emits a call
    to the runtime's procedure, never a mode-specific inline sequence;
  - `safe` foreign calls: always compiled as `__collect_safe` calls
    between two runtime hooks, which release and reacquire the
    capability under `-threaded` and do nothing with one capability.
    The cost of `__collect_safe` with one capability is measured by
    S11;
  - the `errno` transfer around every foreign call (§8.7, D115): the
    cached value lives in a per-capability location, like the
    update-list head.

  Rejected: building every library in two ways (doubles the backend
  time), and one always-threaded code path (a CAS per thunk entry in
  every single-threaded program).
- **Atomic primops on raw memory** (`casIntArray#`, `fetchAddIntArray#`,
  `atomicReadIntArray#`, `casIntAddr#`, … on `MutableByteArray#` and
  `Addr#`; D58). With one capability they are trivially atomic: each
  read-modify-write op (cas of every width, exchange, fetch) runs in
  an interrupt window, with every check before it (§8.2, D236 (2),
  (3)); the `vector-cas!` and `box-cas!` loops need none. Under
  `-threaded`, Chez has CAS only on boxes, pairs, vectors and
  records, and on memory only
  `ftype-locked-incr!`/`decr!` and fences. The plan is to **contribute
  inline bytevector and foreign-memory CAS and fetch-and-op primitives
  to Chez upstream**. Fallback, until such a Chez is released or if the
  contribution is not accepted: a small C helper library in the runtime
  (`__atomic_*` builtins) called through `foreign-procedure`, built and
  shipped per platform like `ghc-internal`'s native parts (D45); a
  `u8*` argument passes an unpinned bytevector safely, since the
  collector cannot run during a call that is not `__collect_safe`. Both
  are atomic with respect to C code using the same memory. The variant
  is selected like the other internal primitives (§8.8). `base` itself
  uses these primops only in its `-threaded` IO manager
  (`GHC.Internal.Event.Unique`, §8.7), so M12 needs them.

### 8.7 IO manager and FFI

**No IO-manager overlay** (D59). `GHC.Internal.Conc.IO` selects its IO
path with the RTS function `rtsSupportsBoundThreads`:

- **One capability (M4):** it returns false, so `base` uses the primops
  `waitRead#`, `waitWrite#` and `delay#` (GHC's non-threaded model),
  implemented by our scheduler:
  - **timers:** a queue of sleeping threads ordered by wake-up time on
    the monotonic clock; `delay#` inserts the calling thread.
    `registerDelay` requires `-threaded`, as in GHC;
  - **polling:** file descriptors are non-blocking; at each scheduler
    round where some thread is blocked on IO, the scheduler calls libc
    `poll` through `foreign-procedure`, with timeout 0 if other threads
    can run, otherwise until the next timer is due (indefinitely if
    there is none), as GHC's `awaitEvent`.
- **`-threaded` (M12):** it returns true, so `base` runs its own
  epoll/kqueue manager (`GHC.Internal.Event.*`) unmodified, through
  ordinary FFI calls. It needs safe FFI calls releasing the capability,
  the atomic primops (D58) and the RTS functions it calls. Fallback: an
  overlaid IO manager (§5.3).

**Signals.** Chez's `register-signal-handler` records a signal; the
scheduler acts on it at the next safe point (a signal arriving during
`poll` interrupts it with `EINTR`). Defaults as GHC's RTS: SIGPIPE is
ignored; SIGINT delivers `UserInterrupt` to the main thread as an
async exception, and a second SIGINT kills the process by the
signal, as GHC: `runMainIO` installs its handler with `STG_SIG_RST`,
and the runtime resets SIGINT to its default when it handles the
first one (at the next safe point, not at delivery: §11, D268).
`stg_sig_install` (used by `unix`'s `installHandler`) is an RTS
function in Scheme; handlers run in a new green thread through
`base`'s own machinery (`GHC.Internal.Conc.Signal`), as GHC. M3 (D243): `stg_sig_install` only records the action, and
nothing is delivered and no OS disposition changes until M4. Chez
sets SIGPIPE to `SIG_IGN` at boot; at program start (M3/S05.T05)
`install-default-signal-handlers!` swaps it for a handler that does
nothing, as GHC's, so a program's children get the default back
after `exec`.

**FFI.**

- With one capability, blocking FFI calls block every thread (as GHC's
  non-threaded RTS).
- Imports and exports (D62):

  | Case | Mapping |
  |---|---|
  | `foreign import ccall "sym"` | `foreign-procedure`; a `safe` import is a `__collect_safe` call between two runtime hooks (§8.6, D77) |
  | `foreign import ccall "&sym"` | `(foreign-label "sym" 'data\|'function)`, bound once per module; each use calls it. The address is found at the first use: an `rts:` data entry, else `foreign-entry`, else a Chez error (D242) |
  | `foreign import ccall "dynamic"` | `foreign-procedure` with the `FunPtr`'s address as its entry expression, evaluated per call |
  | `foreign import ccall "wrapper"` | A `foreign-callable` per closure, locked (`lock-object`); its entry point is the `FunPtr`; `freeHaskellFunPtr` unlocks it |
  | `foreign import capi` | A per-module C stub (§5.5, D61), called by a plain `ccall` of `vhc_capi_…` (D239). Until the library with the stubs is loaded, the module loads and the first call raises Chez's "unresolved foreign symbol" (not a Haskell exception). The call goes through `foreign-call`, so `errno` virtualization applies |
  | `foreign import prim "stg_…"` | An RTS function in Scheme, resolved by name, taking and returning Haskell values directly (lifted values and unboxed tuples included). `ghc-internal` has about 30 such imports; those behind non-goals (stack cloning, heap inspection) raise a runtime error, and an unknown name compiles to a stub that raises when called, so the module still loads (D116's rule, D202). Also used by VHC's own `Quasi` instance (M9) |
  | `foreign export ccall foo` | A per-module C stub defines `foo`, calling through a function-pointer slot that module initialization fills with a `foreign-callable`; merged into `M.o` as `capi` stubs (§5.5) |

- **M2** (`(vhc runtime ffi)`, `docs/runtime.md`, D202). Only a
  `ccall` of a static function and static primcalls (§7.3 "Foreign
  calls"):
  - `(foreign-call NAME ARG-REPS RES-REP)`, with the rep map in
    `docs/runtime.md`, gives the procedure codegen binds once per
    distinct signature per module (`U:M.%fK`, D215 (4)), at module
    load. The target name comes from `(static NAME #t)`.
    The reps are the non-zero ones: codegen drops zero args, and
    RES-REP is the result tuple's non-zero part, or `void` when it has
    none. `void` is allowed only as a result, `unlifted` (`u8*`) only
    as an arg. Up to 4 args it is a plain lambda; from 5 an arity
    wrapper procedure, so the mask is exact.
  - Lookup happens at the first call. If the symbol is missing,
    `(load-shared-object #f)` runs once and it checks again. Still
    missing: a Chez error "unresolved foreign symbol N", not a Haskell
    exception (D116).
  - The procedure is built by `eval` of a `foreign-procedure` form and
    cached per process by name and Chez types (about 0.27 ms per
    distinct signature at its first call). The cache needs a lock in
    M12: `hashtable-set!` is not thread-safe. `eval` needs the
    compiler, which petite lacks; the standalone packaging therefore
    embeds `scheme.boot` too (§9.1, human's decision 2026-11-27).
  - Every call is unsafe before M4 (`safe` and `interruptible` too),
    so an unpinned bytevector may go to C as `u8*`. M4's
    `__collect_safe` calls must take pinned arrays only.
  - From M3, every C call of `foreign-call` carries the thread's
    `errno` (D230, D245): see "`errno` is per Haskell thread" below.
  - A primcall of label L is a direct call of `rts:L` (`rts-symbol`,
    Note [RTS names] in `(vhc backend names)`) on the non-zero args,
    when the runtime exports it. For any other L, codegen emits a
    procedure that raises "unsupported primcall L" when called. M3's
    primcall entries are the two panics,
    `rts:reallyUnsafePtrEqualityUpToTag` and the two allocation
    counters (D236 (1)). The panic entries read the C string until a
    NUL, with no bound (a bad UTF-8 byte becomes U+FFFD), and raise
    `&haskell-panic`, which `catch#` never catches, as GHC's `barf`
    (D234 (5)).
  - From M3, a ccall whose label L has an `rts:L` export in
    `(vhc runtime)` calls it directly, found by name at the first
    call; codegen is unchanged. The args are Scheme values (an
    unlifted one is the object itself), and no foreign procedure is
    made. `rts:L` wins over a C function L, so an `rts:` entry is
    never named after a libc function (D240).
- **M3: label literals** (D242). A label `&S` is an addr `lit` atom
  (§7.3). Codegen binds `(define U:M.%lK (foreign-label "S" KIND))`
  once per distinct (S, KIND) per module, KIND `'data` or
  `'function`, and each use is `(U:M.%lK)`. `foreign-label` looks
  nothing up at load. At the first call: an `rts:S` that is a pinned
  bytevector, for `'data`, gives its address; any other `rts:S` raises
  "rts:S has no C address"; else `foreign-entry` (after
  `(load-shared-object #f)` once); else the Chez error "unresolved
  foreign symbol S". A found address is kept, a failure is not. The
  data entries are `rts:RtsFlags` (504 zero bytes) and
  `rts:enabled_capabilities` (u32 1), in `(vhc runtime rts)`.

- **Callbacks (C → Haskell)** follow GHC's non-threaded model: a
  callback runs its IO action as a new green thread inside a **nested
  scheduler loop** that returns only when that thread finishes; other
  threads keep running meanwhile. A thread whose callback finishes while
  nested loops above it are active waits, so returns through C frames
  are LIFO and the C stack is never corrupted. Blocking inside a
  callback works, as with GHC. Spike S11 checks timer expiry and
  `call/1cc` captures across C frames. Rejected: atomic callbacks
  (Racket CS's default), which deadlock when a callback blocks on
  another thread.
- **Callbacks from other OS threads:** with one capability, only from
  the OS thread running the runtime (as GHC's non-threaded RTS;
  anything else is an error). Under `-threaded` (M12), from any OS
  thread, through `__collect_safe` callables (which activate the
  thread with Chez); they run as **bound threads**.
- **Bound threads** (M12): `forkOS`, `runInBoundThread` and callbacks
  from foreign OS threads run a Haskell thread on its own OS thread, as
  GHC; `isCurrentThreadBound` answers accordingly. With one capability,
  `rtsSupportsBoundThreads` is false and `forkOS` fails, as GHC's
  non-threaded RTS.
- **`errno` is per Haskell thread** from M3, as GHC (D87, D115, D230,
  D245). Haskell code
  calls a C function and reads `errno` in a separate step. In between
  the scheduler may run another thread, and Chez itself may change the
  real `errno` at any allocation: on x86_64 Linux its allocator tries
  `mmap` with `MAP_32BIT` first and falls back when that fails, which
  leaves `ENOMEM` behind although the allocation succeeded. So the
  real `errno` is only a transport:
  - a thread's `errno` is a field of its thread record, cached per
    capability in one location, like the update-list head (§8.2).
    The cache is the box `errno-cell` of `(vhc runtime ffi)`;
  - **around every Haskell foreign call** (every C call of
    `foreign-call`: codegen's ccalls and capi stubs, primops-float's
    libm calls, primops-addr's `memmove`/`memset`, `wait-fd`'s
    `poll`), `safe` or `unsafe`: the cached
    value is written to the real `errno` just before the call (code
    such as `unix`'s `readDirStream` resets `errno`, calls, and then
    tests it), and the call uses Chez's **`__errno`** convention,
    which returns the value of `errno` "immediately after the foreign
    procedure returns", as a second result that is stored back;
  - the runtime's own C calls (`foreign-procedure-for`,
    `call-c-finalizer`) and the `rts:` entries leave the cache alone,
    as GHC's RTS work runs with `errno` saved in the TSO. An `rts:`
    entry sets the cache only if it models a C function documented
    to set `errno`; none does in M3;
  - `getErrno`, `setErrno` and `resetErrno` (`base`'s
    `__hscore_get_errno` and `__hscore_set_errno`) are RTS functions
    on the cached value;
  - the scheduler never changes a thread's `errno` (the cache): a
    context switch only swaps the cached value, collections need
    nothing, and `wait-fd` restores the cache after its `poll`;
  - access needs no C code: the C library exposes the address of
    `errno` (`__errno_location` on Linux, `__error` on macOS), fetched
    once per process in M3 (one OS thread), per OS thread in M12, and
    written with `foreign-set!`.

  Cost: one store and one extra result per foreign call, about 3 ns
  per call through `foreign-call` on the sandbox (M3/S05.T03,
  `spikes/s05-errno`); S11 measures again under M4. `__errno` exists from Chez 10.4.0, which is therefore the
  minimum version for the pin (§8.8).

### 8.8 Chez internals

The runtime may use undocumented Chez primitives (`$record-cas!`,
`$code-arity-mask`, …). They are confined to one library, `(vhc
runtime prims)` (`vhc/runtime/prims.sls`, D197). It holds two variants
in the arms of a `meta-cond`: internal primitives, and portable
fallbacks on documented Chez only (`procedure-arity-mask`,
`record-accessor`, `record-mutator`, `with-interrupts-disabled`). The
file writes internals as `($primitive 3 $name)`, never `#%$name`, so
the checker can read it (§2.3). The variant is chosen when the runtime
is built, by `(vhc runtime config)`: `make build` writes this library
to `build/gen/vhc/runtime/config.sls` with `tools/rts-config.sh`. It is
internal by default, portable with `VHC_PORTABLE_RTS=1`. A change of
variant rewrites it, and Chez then recompiles `prims` and everything
that imports it. The option forces the portable variant for tests and
for porting to another Chez version. With the pin (D179) the internal
one is the default, and `tools/check-tools.sh` accepts no other Chez,
so portable is reached only by forcing it. `make test` also runs the
runtime tests (`tests/unit/rt-*.ss`) against the portable variant, in
their own object tree (`build/portable/`). The exports and their
contracts are in `docs/runtime.md`:

- the arity mask of a procedure (internal: the code object's mask, or
  the closure's for a wrapper procedure, whose code mask is 0);
- field reference, update and CAS of a record by flat field index,
  unchecked. The CAS may fail spuriously on weak-memory machines (not
  on x86_64) and has no memory ordering: callers retry;
- immobile ("pinned") bytevectors and their address (documented Chez
  10 procedures, the same in both variants); the pinned test
  `pinned-bytevector?` (internal: the object's segment is in the
  immobile space, read at load; portable: a weak `eq?` table filled
  by `make-pinned-bytevector`, one capability until M12); and
  `bytevector-shrink!`, which shrinks in place down to length 0.
  Chez's `bytevector-truncate!` can't reach 0, so length 0 writes the
  bytevector header, guarded by a layout check at load.
  `make-pinned-bytevector 0` gives a fresh object (D236 (6)).

The portable record operations are calls, so the hot paths of §8.2
use the record types' own accessors (D109). The portable CAS runs its
checks (the field's accessor and mutator) before the window, then
compares and sets with interrupts off (D236 (2), D240); it is correct
with one capability only (M12). The
primitives of the stack-limit check (§8.5, D125) have no portable
equivalent: the portable variant does not enforce `-K` (D126).

**Chez version** (D64, D179). Shipped artifacts (`base`'s Chez
objects, `fasl` interfaces, `libvhcrts`) load only on the Chez version
and machine type they were built with, so **each VHC release pins one
Chez version exactly**, threaded build, as D27 does for GHC; upgrades
are deliberate (e.g. when the D58 contribution is released upstream).
The pin is in place: **Chez 10.4.1**, threaded (`ta6le` on x86_64
Linux). 10.4.1 meets D115's minimum, 10.4.0 (the `__errno` convention,
§8.7). The version is in `tools/chez-version` and the release
tarball's sha256 in `tools/chez-sha256`. `tools/check-tools.sh`
refuses any other version (no escape hatch). The recipe is
`tools/install-chez.sh VERSION PREFIX`: release tarball, sha256 check,
`configure --threads`, `make -j`, `make install`; it needs a C
compiler, make, ncurses and the X11 headers. CI builds it the same way
and caches it. P/S07 redid this document's Chez measurements on
10.4.1 (D182). `vhc` checks `(scheme-version)` and `(machine-type)` at
start-up.

Package managers rarely carry a given version (measured 2026-11-10 on
Repology: Ubuntu 24.04 LTS 9.5.8, Debian 13 10.0.0, Fedora 44 10.3.0,
Homebrew 10.4.1 latest only), and upstream releases only source
tarballs outside Windows. Therefore **the VHC distribution ships its
pinned Chez**, prebuilt per platform (the `scheme` binary, boot files,
`libkernel.a`, and a curses-free kernel for standalone executables,
§9.1). Fallback for platforms without a prebuilt Chez: the installer
builds the pinned version from the upstream tarball into a private
prefix (120 s wall for 10.4.1 with `make -j24` on 24 hardware threads,
208 s of CPU; needs a C compiler, ncurses and the X11 headers). A system
Chez of exactly the pinned version may be used instead.

### 8.9 RTS options and statistics

As GHC (D65), `+RTS … -RTS`, the `GHCRTS` environment variable and
`-with-rtsopts` are parsed and removed from `getArgs`; `-rtsopts` has
GHC's default (`some`). GHC 9.14.1's documented options are classified
by one rule (D84): **an option that only tunes GHC's own runtime is
accepted and ignored; an option that asks for something we do not
provide is an error.** A program whose `.cabal` file sets
`-with-rtsopts=-N -T -A64m -qg -I0` (and links with `-threaded`) must
start.

| Class | Options | Behaviour |
|---|---|---|
| Supported | `-N`, `-K`, `-C`, `-M`, `-A`, `-s`, `-S`, `-T`, `--install-signal-handlers`, `--info`, `-?` | Take effect (below) |
| Tuning of GHC's collector and scheduler | `-H`, `-n`, `-c`, `-G`, `-F`, `-Fd`, `-O`, `-AL`, `-I`, `-Iw`, `-qg`, `-qb`, `-qn`, `-qa`, `-qm`, `-V`, `-ki`, `-kc`, `-kb`, `-xn`, `--nonmoving-gc`, `--copying-gc`, `--numa`, `--io-manager`, `-w`, `-Mgrace`, `--disable-delayed-os-memory-return`, `-Z`, `-B`, `-i` (the heap-profile sampling interval, which alone does nothing) | Accepted and ignored, **silently**: a warning at every start would be noise the user cannot act on |
| Eventlog | `-l`, `-ol`, `--eventlog-flush-interval` | Accepted and ignored: GHC accepts them in every runtime, and our trace functions are no-ops (§1, non-goals) |
| Needs a feature we do not have | Profiling (`-p`, `-hc` and the other `-h` letters of the profiled runtime, `-xc`, `-L`, `-R`), debugging (`-D…`, `-r`, `-v`), HPC tix files | Error, with GHC's message for a runtime without the feature ("requires -prof", "requires -debug") |
| Heap profile of the ordinary runtime | `-hT`, `-hi`, `-h` | Error, with our own message (heap profiling is not supported): GHC provides these without `-prof`, so "requires -prof" would be wrong |
| Unknown | Anything else | Error, as GHC |

The supported options:

| Option | Maps to |
|---|---|
| `-N` | Capabilities (M12), **in a program linked with `-threaded`**; in a program linked without it, an error ("requires -threaded"), as GHC's non-threaded runtime. The executable records how it was linked. Before M12, a program linked with `-threaded` accepts `-N` and runs on one capability (`getNumCapabilities` is 1), with no message at run time: the link step already warned about `-threaded` (§8.6) |
| `-K` | The stack limit, checked at preemption (§8.5, D125) |
| `-C` | The scheduler's quantum in seconds, 20 ms by default as GHC; 0 switches at every timer expiry (§8.6, D264) |
| `-M` | Maximum heap, checked after each collection; exceeding it raises `HeapOverflow` |
| `-A` | `collect-trip-bytes` |
| `-s`, `-S` | GC statistics from Chez's `sstats`; the `INIT` time (and `init_elapsed_ns` in `GHC.Stats`) is our start-up, from process start to the entry of `main`, which the benchmark protocol reads (§1.1, D117) |
| `-T` | Enables `GHC.Stats` |
| `--install-signal-handlers` | Whether the runtime installs its default handlers (§8.7) |
| `--info`, `-?` | Our runtime's description, in GHC's format; the usage text |

M3 implements a subset (D254): the `+RTS … -RTS` split, `-s[<file>]`,
`--info` and `-?`; every other option is an error. M4 adds `-K`, `-C`
and `--install-signal-handlers` (D264); the rest is §14 item 44.

The assignment of each option is checked against the pinned user's
guide when this section is implemented (§14 item 44); the rule decides
new cases. `GHC.Stats` (`getRTSStats`) is filled from Chez's statistics
where a field has a counterpart, zero otherwise; `performGC` calls
`collect`.

### 8.10 Memory footprint

Chez layout on 64-bit: a record is one header word plus its fields,
rounded up to 16 bytes; a closure is a code pointer plus its free
variables, rounded up to 16 bytes; a pair is 16 bytes, with no header.
Measured on Chez 10.4.1; GHC figures from its documented object layouts.

| Object (bytes) | GHC | This design |
|---|---|---|
| Thunk, 1 free variable | 24 | 32 |
| Thunk, 2 free variables | 32 | 32 |
| Thunk, 3 free variables | 40 | 48 |
| Thunk, 4–8 free variables | 48 … 80 | 48 … 80 |
| Thunk, k > 8 free variables | 16 + 8k | 32 + vector (16⌈k/2⌉) |
| Evaluated thunk, still referenced | 0 (removed by the GC) | Its allocated size (32 or more), or 0 after write-back |
| `Int` | 16 (small values shared) | 0 (fixnum) |
| `Char` | 16 (ASCII shared) | 0 (fixnum) |
| `Double` | 16 | 16 |
| `Just x` | 16 | 16 |
| `x : xs` | 24 | 16 (pair) |
| `(a, b, c)` | 32 | 32 |
| Nullary constructor | 0 | 0 |

Example: a list built lazily by `map f xs` and then fully evaluated
costs, per element, 24 bytes in GHC; here 80 bytes without write-back
(pair + two evaluated thunks), 16 bytes with write-back of both fields.
Removing indirections (§8.2) is therefore the main lever on memory
use, together with thunk avoidance (§7.4).

Not different from GHC: generational copying collection, function
closures and partial applications of similar size, stack frames that
keep only live variables.


## 9. Code generation and compilation model

### 9.1 Code generation

- **One Haskell module → one Chez object, linked through top-level
  variables** (D78). A module is compiled as a plain top-level Chez
  program, not as a Chez library: each of its top-level bindings is a
  Chez top-level variable whose name is mangled from the unit id, the
  module and the name (`|ghc-internal:GHC.Internal.Base.map|`; the unit id
  keeps two versions of a package apart, M9), and a reference to
  another module's binding is a reference to its variable. Data
  constructor record types are **nongenerative** (D102): the uid is
  made of the unit id, the module, the constructor and a hash of its
  worker's arguments (types, reps, strict marks; D194), so loading a
  module again gives the same record type when the data type is
  unchanged and a new one otherwise (`:reload` and live reloading, M9,
  M11). Generated code holds each one as a quoted constant, made by
  `make-con-rtd` while Chez expands the module (D213), in every module
  that builds or matches its values; the fasl loader interns it by
  uid. The defining module also defines `U:M.C%rtd` to it, for tools.
  Field accesses are emitted inline from the representation facts of
  the backend interface (§9.2). Consequences:
  - **compiling a module needs only the interfaces of its imports**,
    never their compiled objects (Chez must load an imported library to
    compile a `library` form), so interfaces stay the only channel
    (§2) and workers load nothing extra; inlined unfoldings may refer
    to any module without an import list (the object records the
    modules it actually refers to, for the load order);
  - **module cycles need nothing** at this level (`ghc-internal` has 24
    `hs-boot` files; Chez libraries cannot import each other
    cyclically): functions and thunks resolve their references when
    they run. Objects are loaded in dependency order, `hs-boot` edges
    ignored; only static data that reads another module's top at load
    (a con top's field; a pap reads nothing at load, D213) and refers
    to a module loaded later in its cycle is allocated with a
    placeholder and patched when that module is loaded (as §7.3's
    `letrec`). M2: no placeholders. The loader puts a module after
    the modules its static data reads, so one static edge in a cycle
    is fine; static data on both sides of a cycle is an error, "cycle
    with static data" (D218);
  - **replacing a module is a reassignment** of its variables, which is
    what the REPL's `:reload` and live reloading need (M9, M11);
  - a call to another module goes through the variable's value cell and
    is not a known call for Chez, and Chez cannot inline across modules
    on its own. Our simplifier already inlines across modules through
    interface unfoldings. Measured by S2 (D221): a known call is 7.5%
    faster than a call through the variable (about 0.25 ns per call,
    ranges disjoint; under the 10% line); inlining the small callee
    saves
    about 0.55 ns per call (§8.5's table).

  Rejected: one Chez library per module with each cycle merged into
  one library (workers must load imported objects; a cycle becomes one
  large compilation unit, against per-module recompilation; library
  bindings are immutable, against reloading).
- **Names** (D195; `(vhc backend names)`, Note [Mangled names]).
  Generated code names things with these symbols:
  - top-level binding: `U:M.OCC`;
  - a constructor's record type: `U:M.C%rtd`;
  - the K-th thunk code of a top-level binder: `U:M.OCC%tK`, K from 0;
  - entry K of the module's strings table (its address): `U:M.%sK`;
  - the K-th foreign-call procedure of the module: `U:M.%fK`;
  - the K-th label literal resolver of the module: `U:M.%lK` (D242);
  - a local (an `l` name with serial N): `OCC%N`.

  `%` is the escape character. The unit escapes `%` and `:`, the
  module `%`, the occ `%` and `.` (a local's occ also `:`): `%%`,
  `%:`, `%.`. So the first raw `:` ends the unit and the last raw `.`
  ends the module, and the mangling is injective for any strings
  (TH's `mkName` takes any). Common names read plainly
  (`|ghc-internal:GHC.Internal.Base.map|`, `…Types.:`, `C:Eq`,
  `main::Main.main`); only occs with `.` or `%` change (`(.)` is
  `GHC.Internal.Base.%.`). A new suffix is `%` and a letter no
  escape or other suffix uses. A symbol that starts with `%` and a
  lower-case letter is a codegen temporary. No Chez name has this shape, and no
  `(vhc runtime)` export may have `%`, or a `:` followed later by a
  `.`. Each form has a decoder, for tests and tools.
- **The module's code** (`(vhc backend codegen)`, Note [Module
  forms]). A module is a list of top-level forms: `(import (vhc
  runtime))` first, then one `let-syntax` of the `%rtd` macro (D213)
  around the rest: per own data type its rtd defines and tag table,
  then a `define` per strings entry, then one `(define U:M.%fK
  (foreign-call "L" '(R …) 'RES))` per distinct ccall signature (D215),
  then one `(define U:M.%lK (foreign-label "S" 'data|'function))` per
  distinct label literal, in first-use order (D242), then a `define`
  per top that is not a con, in module order (a fun is a `lambda`),
  then the con tops along strict fields, then their
  load patches (D213, Note [Static cons]), then one `(spt-insert! K1
  K2 U:M.$static:K)` per static entry, in K order, when the runtime
  exports `spt-insert!` (D215's rule, D238). The `let-syntax` splices,
  so each `define` is still a top-level variable. `(vhc runtime)` is
  the runtime's umbrella: one library that re-exports
  the runtime libraries generated code uses (`docs/runtime.md`). It is
  resolved at compile time through `library-directories`, which the
  launcher sets. The forms are compiled as one top-level program with
  `compile-to-port` (no source file) into `PATH.fasl.tmp`, converted
  by `vfasl-convert-file` to a vfasl `PATH.tmp` (D257), then renamed
  to `PATH`, so a failed compile leaves no `.so`. The dummy argument
  (§7.3, D29), and every use of a zero-width var, is the fixnum 0. A function with `known_calls` drops
  its zero-width parameters, keeping one if all are zero (D53); a call
  picks its args by the callee's parameter reps. `apply` passes every
  arg (§8.5); a primop call drops the args whose table rep is zero.
  A case on float or double literals compares with `fl=` (D211).
  Thunks (D212, Note [Thunks]): each thunk site has a static code
  procedure `U:M.OCC%tK` (OCC the enclosing top, K from 0 in
  pre-order), defined before the top. Its slots are the thunk's free
  variables (locals of non-zero rep), in serial order; the code reads
  slots 2 and up, clears them with 0, then runs the body (§8.2). A
  CAF is `(define U:M.x (make-thunk1 U:M.x%t0 0))`. An `eval` is a
  `let` whose rhs has a forcing tail: a lifted, not evaluated atom
  there is `(whnf x)`. A `letrec` with thunks is a `let*` of the
  allocations, a `letrec` of the funs and paps, then the patches of
  the slots that name a group binder not yet bound. Data (D213, Note
  [Data]): a con's fields are its non-zero flattened leaves; `con` is
  the fixnum, `((record-constructor RTD) …)`, the box's field, `cons`
  or `'()` by the con's repr, which codegen reads from the iface
  facts (own decls, and the imports' `.vbi` for imported ones, §9.2);
  cons go in a
  group's `let*` under the same patch rule. A `case` on a data type is
  a fixnum `case`, an `eq?` chain on `record-rtd`, both under
  `fixnum?`, or `pair?` for a list. A lazy field's binder is written
  back at its forcing `eval` in the same procedure (§8.2). Joins and
  tuples (D214, Note [Joins and values]): `join` is `(let ([L (lambda
  (P …) RHS)]) BODY)`, `joinrec` a `letrec` of such lambdas, `jump`
  `(L A …)`; P are the non-zero params, the args are picked by the
  label's param reps, and a join's rhs and body take its tail and its
  write-back table. `values` drops its zero atoms: none is `0`, one
  the plain atom, more `(values A …)`. `let-values` binds its non-zero
  binders with `(let ([%u RHS]) BODY)` (none), `let` (one) or Chez's
  `let-values`; its rhs has a plain tail. `vhc-backend compile
  --dump-scheme` pretty-prints the forms on stdout before the Chez
  compile (not a stable format). Prims (D215, Note [Prims]): a
  primop is `(prim:OCC A …)` without its mono-zero args, a ccall
  `(U:M.%fK A …)` and a primcall `(rts:L A …)`, both without the args
  whose flat signature rep is zero. K counts the distinct (label, arg
  reps, result rep) signatures of the module from 0 in first-use
  order; conv and safety are ignored. A primop or primcall the runtime
  lacks is the stub `(error 'vhc "unsupported primop OCC")` /
  `"unsupported primcall L"`. A ccall rep `foreign-call` would reject
  at load is an internal error at compile time.
- **Layout** (D191 (1)): a compiled module is
  `<out>/<unit>/<Module>.so` and `<out>/<unit>/<Module>.vbi`, plus
  `<out>/<unit>/<Module>.capi.c` when the module has capi calls (D227
  (3), D239). The package's native library is
  `<out>/<unit>/libvhc-<unit>.so`. It needs the C seed
  `<out>/libvhcrts.so` (D246), which sits at the top of `<out>`, so
  it never clashes with a unit dir. Unit and module go in as they
  are; each must be one path component (not empty, `.` or `..`, no
  `/`).
- **`--dump-ir`** (D210): `vhc-backend compile --dump-ir` prints on
  stdout the IR of each module, once it is lowered (join points
  included) and before the IR lint. The text is a line `(module UNIT
  MODULE LEVEL)`, then a line `(str INDEX BYTES)` per string, then a
  line per top. Fields are in ir.chr's order, with Core's text for Core
  fields. Each line is laid out by `(vhc core pretty)`; it is not a
  stable format. Modules come in compile order (D217). A file with a diag prints
  nothing. The `.vbi` is still written. With `--timings`, a module's
  dump comes before its timing lines.
- Generated code is compiled at `optimize-level 3` (unchecked): the
  typed source guarantees safety. A debug mode uses level 2, so that a
  backend bug is an error instead of a crash; the modules the REPL
  compiles in memory use it too (M9, D111).
- Compile-time settings: `generate-inspector-information #f`,
  `generate-procedure-source-information #f`. `collect-trip-bytes`
  stays at Chez's default (8 MiB). 64 MiB saved 4% on a sequential
  compile benchmark (§10.7; the 2026-11 run said 13%). In
  `vhc-backend`, on the 11 primitive modules, it saves nothing (0.0%,
  no difference) and takes 13% more RSS (S6, D223). Tuned again on the
  benchmark suite at M5. `cp0` runs at every level, `-O0` too (§1.2,
  D223).
- Executables, in two packagings (D64), independent of the
  optimization level (a `-O1` hotfix release is as legitimate as an
  `-O2` release):
  - **only reachable modules** (D99), in both packagings: every
    object records the modules it refers to, so executable assembly
    starts from the roots and follows these references, as a static
    linker pulls only the archive members it needs. The roots are the
    main module, the names the runtime refers to (`runMainIO`, the
    exceptions it raises, the names it displays them with and
    `flushStdHandles`: `runtime-roots` in `(vhc runtime exception)`,
    D234 (7), D241 (4); with `runMainIO`, `program-roots` in `(vhc
    backend roots)`, D247), the
    modules with `foreign export`
    declarations and the modules with **static forms**, whose loading
    fills the static pointer table (§7.3, D124; in M3: every module of
    the `--obj` dirs whose `.vbi` lists a static entry, for both
    `vhc-run --main` and `vhc-link`, D248). A module has no other
    load-time effect, so an unreferenced one can be left out. This bounds start-up time (H10)
    without `-whole-program`; the native code is not affected (every
    archive member still goes to the linker, §5.5);
  - **development** (default): the Chez objects of the reachable
    modules concatenated into **one executable file** (D86): a `#!`
    line naming the VHC installation's Chez (`#!…/scheme --script`),
    followed by the objects. There is no separate launcher. Checked on
    Chez 10.4.1: the 200 concatenated objects of the synthetic program
    below run directly after the header, with `--script` or
    `--program`, with arguments and exit code passed through. The `#!`
    line must fit the system's limit (255 characters on Linux 5.1 and later, 127 before; `vhc` uses the
    limit of the running system); `vhc`
    checks it when it writes the file and reports an error asking for
    a shorter installation path (a shell header cannot be used
    instead: Chez skips only the first line). The file is tied to the
    machine, as it needs the installation; the standalone packaging is
    for anything that must be moved. During M3, before `vhc`,
    `bin/vhc-link` writes this file (D248): the `#!` line names the
    binary of the Chez that runs `vhc-link` (`/proc/self/exe`), then
    come the runtime's library objects, each after its imports, then
    the closure's objects in load order, then a trailer compiled at
    link time that calls `hs-main` with the `--native` paths. It
    loads the objects in its own process first, as a trial. The
    objects are copied as they are: Chez's `load` skips the `#!` line
    and accepts a fasl header anywhere in the file (module objects are
    vfasl, the rest plain fasl: each entry says its kind, D257), so
    `concatenate-object-files` is not used. `vhc-run --main` loads the
    same closure (the root, `program-roots` and the static-entry
    modules, through the `.vbi` refs) in its own process. Both end in
    `(vhc runtime entry)`'s `hs-main` (D247). The native code of the closure (always at
    least the boot packages') is linked into one shared library per
    executable, loaded with `load-shared-object` from VHC's cache, where
    it is stored under the hash of its inputs, so the link is normally
    paid once per set of C objects, not per build (§5.5, D60, D76);
  - **standalone** (for releases; flag name decided with M8's flag
    coverage): **one native executable** needing only system
    libraries. The program objects become a boot file
    (`make-boot-file`); it and Chez's `petite.boot` and `scheme.boot`
    are embedded in the executable (`ld -r -b binary` on Linux; on
    macOS, which has no such option, `-sectcreate` or a generated `.incbin` stub) and registered by a small prebuilt C
    `main` (`Sregister_boot_file_bytes`, `Sbuild_heap`), statically
    linked with the pinned Chez's curses-free `libkernel.a`,
    `libvhcrts` and the closure's C objects (so `foreign-entry` resolves
    cbits symbols in the executable itself, which is linked with
    `-rdynamic` or equivalent). It needs a C linker at build time,
    as every executable build does (D76). `scheme.boot` is there
    because foreign calls build their procedures with `eval`, which
    needs the compiler (§8.7, D202). It adds about 1.2 MB per
    executable (1,162,144 bytes on ta6le, against petite.boot's
    2,162,323) and some boot load time.

  Measured on Chez 10.4.1 (24 hardware threads: 4 Zen 5 and 8 Zen 5c
  cores, SMT) on a synthetic program of 200 libraries × 300 functions
  (7.3 MB of object code): concatenation 0.009 s; standalone 0.066 s
  (boot file 0.040 s, written by a separate Chez process; embedding
  0.004 s; static link 0.022 s with the normal kernel, not the
  curses-free one). With the boot file made in `vhc`'s own process
  (0.004 s), the standalone step is 0.030 s. Linear in code size in the
  2026-11 measurement (P measured one size only). The S
  measurement (§1.1) uses the development packaging.

### 9.2 Incremental compilation

- Unit of compilation: the module.
- Interface file per module, in two halves with separate fingerprints:
  - **frontend half**: exported types, value signatures, classes,
    instances, type families and their instances, data families,
    pattern synonyms, roles, `COMPLETE` pragmas, fixities, and the
    lists of modules with orphan instances and family instances (for
    instance visibility, §10.4);
  - **backend half**: arity, data representation (constructor
    representations and record types, tag tables),
    **M2 content** (D191 (3), D194; schema `vhc/chr/iface.chr`,
    library `(vhc backend iface)`): per top-level binder, exported or
    not (§14 item 11), its kind (`fun` with the arity after
    flattening, `caf`, `static_con` with the constructor, `static_pap`
    with the arity left, `unlifted` for an `Addr#` string or a
    non-lifted `GHC.Internal.Prim` value), its rep
    and whether it is exported; per `data`, `newtype`, `class` and
    `prim` declaration, its constructors in tag order with the tag,
    the worker's fields (one per Core REPARG: rep, tuples and sums
    included, and strict mark), and a representation class (`tag`,
    `record` with the D102 uid, `box`, `pair`, `nil`, `erased`), the
    tag table being this list; the modules the object refers to
    (D99), each marked when static data refers to it (§9.1, cycles);
    the level; a 64-bit FNV-1a hash of the `.vcore` file's bytes
    (a BOM included), for M6's recompilation check (from M2 `vhc-run`
    checks the root's against its `--core` file, D218 (3)); a 64-bit
    FNV-1a hash of the names
    `(vhc runtime)` exports, sorted, one per line (`runtime`,
    `runtime-fingerprint`): codegen picks stubs by those names
    (D215), so the loader, `(vhc backend load)`, checks it against
    the running runtime.
    M3 adds (D228): the module's static entries, one `(K1, K2,
    "$static:K")` per floated top, in K order (the 128-bit key as two
    64-bit halves, K1 high, and the occ of the top that holds the
    `StaticPtr`; D238). A module with any entry is a root (D99, D124).
    It also adds the `capi` flag, `#t` when the IR has a capi entry
    (D239). `vhc-backend iface` prints the flag as the last item of
    the iface line, and one `(static #xK1 #xK2 "TOP")` line per entry
    after the refs.
    The file is a format record `(vhc-iface N)` then the body,
    both `fasl`, version 3 (a version 2 file gives "backend interface
    version 2, this vhc-backend reads 3: compile the module again");
    the reader checks the version before the body, then the unit and
    module, and fails on a mismatch.
    `vhc-backend compile` writes the `.vbi` from the lowered IR
    (`ir->iface` in `(vhc backend ir-iface)`, D216): a `fun` top
    gives `fun` with its IR param count, `con C` `static_con C`, a
    `pap` `static_pap` (the fn's IR params less the atoms), a `thunk`
    `caf`, a `string` `unlifted`; the rep is the top var's, exported
    is the export list's, `:Main.main` gives no binder; tycons come from
    the module's decls, by the rule codegen uses. The refs are the
    modules of the `e` names the tops use (use atoms, the fn of a
    `call`, `apply` or `pap`, the con of a `con` or `acon`), in every
    top, `:Main.main` included (so Main refers to `runMainIO`'s module), minus
    the module itself and `GHC.Internal.Prim`, sorted by unit then
    module; a ref is static only when a field of a con top names a
    top of that module (D213 (9)). The binder kinds are `top-kind`'s
    (§7.3 "Top-level bindings", D208), which takes no imported kinds,
    so `vcore->iface` in `(vhc backend core-iface)` builds the same
    binders, tycons and static entries from Core alone (with no refs;
    its capi flag is #f and is never compared): the tests
    check it, and `compile` uses it for a given module needed before
    its turn (hs-boot cycles, D217).
    **Reading the imports** (D216 (5)–(8); `(vhc backend imports)`
    Note [Interface search], Note [Built-in Prim interface], `(vhc
    backend cross-check)` Note [Cross-check]): before it lowers a
    file, `compile` reads the `.vbi` of each module the Core takes
    facts from: the module of each `vanilla`, `classop` or `worker`
    extid and of each `data`, `newtype`, `class` or `prim` extdecl,
    not the module itself, not `GHC.Internal.Prim`. A module seen only
    through `family`, `abstract` or `axiom` extdecls needs none. A
    module given in the same run (D217) comes only from the run,
    never from a `.vbi` on disk: its new `.vbi` once compiled; before
    that, its Core-only interface (`vcore->iface`), built once in
    memory, not written, and replaced when the module compiles (the
    two are compared then: a difference is an internal error). A file
    that needs a given module that failed is not compiled: the note
    `PATH: not compiled: needs UNIT:MODULE, which did not compile`,
    with no status of its own. For any other module the
    search: `--out` first, then each `--iface-dir` in command-line
    order, for `<dir>/<unit>/<Module>.vbi`; the first file found wins,
    and a bad file there is an error (no later dir is tried). One
    cache per run, by (unit, module); each `.vbi` the run writes goes
    in it too. Errors, each exit 2 for that file only (the run goes
    on, nothing is written): `PATH: no interface for UNIT:MODULE
    (needed by NAME)` (NAME, `UNIT:MODULE.occ`, the module's first
    extid, else its first extdecl; the first such module only); a
    bad `.vbi` gives `PATH: ` then the reader's message.
    `GHC.Internal.Prim`'s iface is built in from the primop table
    (§7.3), never searched, written or a ref: each primop is `fun`
    with the table's arity, rep lifted; a pseudoop of arity > 0
    (`seq`, `coerce`) too; one of arity 0 is `unlifted` with the
    table's rep (`nullAddr#` addr; `realWorld#`, `void#`, `proxy#`
    zero); its tycons are `(tycon NAME prim ())` for each primtype
    and for the wired-in `TYPE`, `CONSTRAINT`, `~#` and `~R#`. Then the
    **cross-check** (§14 item 25): each `vanilla`, `classop` or
    `primop` extid has a binder (a primop the table lacks, a SIMD op,
    is skipped: lowering's diag wins), its REP is the binder's rep,
    and for `fun N` the TYPE can take N params after flattening: the
    widths of the arrow params are summed, and only a certain miss is
    an error (the sums skip N, or a data or prim result before N; a
    newtype result such as `IO`, a type var or a family is no
    error). Each `data`, `newtype`, `class` or `prim` extdecl has a
    tycon equal to its own `decl->tycon`: dkind, con count, and per
    con the occ, tag, fields (rep, strict mark) and repr class. A
    record's uid is not compared: it hashes the TYPE text, and the two
    views may name a type var apart (`a` and `a1`, same serial:
    `TrApp` in the boot store); codegen takes the uid from the
    `.vbi`. The first problem is
    `PATH: interface mismatch with VBI: WHAT`, exit 2 (VBI is the
    `.vbi`'s path or "the built-in GHC.Internal.Prim"). Lowering, the
    IR lint and codegen get the imports; codegen takes the facts of
    imported cons from them.
    Later milestones add, each with
    a new version: strictness and
    worker/wrapper signatures (§7.4), unfoldings (small or
    `INLINE`/`INLINABLE` functions, `DFunUnfolding`s), inline pragmas and
    activations, `RULES` (including those produced by `SPECIALISE` and
    by automatic specialization, §7.2), and
    the list of modules of the transitive closure with **user-written
    orphan rules** (rules whose head is an imported function, §6): as
    GHC, their rules are visible whenever the module is imported,
    since nothing else would lead the simplifier-lite to them. The
    list is in the backend half because rules exist from M5, before
    any frontend half.
    **Rule sections are indexed by head function** (D98), with one
    fingerprint per (module, head): the simplifier-lite looks for rules
    only when it meets an occurrence of `f`, and then reads the entries
    for `f`, never whole sections.
    **Which modules are consulted for a head `f`** (D118):
    1. `f`'s own module;
    2. the modules of the orphan-rule list above, which are few;
    3. for the rules of **automatic specialization**, only the modules
       that the compiled module's own Core refers to. A copy of an
       imported function comes with a rule whose head is imported, so
       it is formally an orphan rule; as in GHC (Note "Orphans and
       auto-generated rules"), such rules do **not** make their module
       an orphan-rule module, or nearly every module would be one and
       every compile would open the whole closure. GHC uses them "only
       if M.hi has been read for some other reason", which depends on
       loading order; our set is fixed instead: the defining modules
       of the external names in the module's desugared Core, computed
       once before the simplifier-lite runs.

    The price is some duplication, as in GHC: a module that calls a
    function at a type some module it never mentions has already
    specialized makes its own copy. When two consulted modules export
    a copy of the same function at the same arguments, the one whose
    module comes first by (unit id, module name) is used, never the
    first one loaded.
- **Other inputs of a module's fingerprint**, as GHC: the flags that
  affect its output (optimization level, language extensions, `-D`
  and include paths), the files it `#include`s through CPP, files
  registered with `addDependentFile`, and the VHC and Chez versions.
  A module with Template Haskell splices also records the fingerprints
  of the **compiled objects** its splices loaded, not only interface
  fingerprints: a splice runs the code of imported functions, whose
  bodies are not part of any interface fingerprint.
- **Per-declaration fingerprints**; unfoldings hashed separately, so
  editing a large function's body does not cascade. Each module records
  the fingerprints it *used*; a dependent is recompiled only if one of
  them changed. Both interface loaders are lazy and record what they
  hand out, one per half (D82):
  - **backend half** (M6): the arity and data representation of each
    external name the Core refers to, each unfolding inlined, each
    strictness and worker/wrapper signature used, and, **for each
    function the simplifier-lite met, the combined fingerprint of the
    rules for that head** (D98), over the modules consulted for it
    (above, D118). Every occurrence counts, not only calls: a rule
    with no arguments matches a bare occurrence. "No rules" is recorded
    too: a rule that is added must trigger recompilation although
    nothing used it before. A module is therefore recompiled only when
    the rules of a function it mentions changed, not when a dependency
    gained or lost a specialization of something else;
  - **frontend half** (M7): the declarations the renamer and the
    typechecker loaded (§10.4).

  On the trunk there is no frontend half and GHC decides which modules
  it recompiles, and so exports again: a module's own input is the **hash of its exported
  Core**, and the trunk driver re-runs the backend only if that hash or
  a recorded backend fingerprint changed. The product driver (M8)
  combines both halves with the other inputs above.
- Serialization: Chez `fasl` of the `chr_type` terms (nongenerative
  record types, §12 req. 6), one format record then one body (D194).

### 9.3 Release builds: `-O2` and `-whole-program`

Two independent choices (D79), neither with a target (§1.1):

- **`-O2`** means "I accept slow compilation" (D42): `-O1` with **more
  simplifier iterations per phase** (§7.2, D40). It is per module and
  nothing else, as in GHC, so a package that sets `-O2` in its `.cabal`
  file (many on Hackage do) only compiles more slowly.
- **`-whole-program`** is a VHC-specific flag, used with `-O1` or `-O2`
  (it is rejected with `-O0`). When compiling a module, it also emits
  the artifacts below. When building an executable, it compiles the
  modules of the closure that have them **as one unit**. A library has
  no whole program: for a library the flag only emits the artifacts.

`-O1` and `-O2` see other modules only through interfaces: facts flow
*forward* (from a dependency to its users), and only small or
`INLINE`/`INLINABLE` functions have unfoldings. Whole-program
compilation adds facts that flow *backward* (who calls a function, at
which types) and *closed-world* facts (no other instance, no other
caller). Two levels:

1. **One compilation unit** (D78). Codegen emits the modules' IR as a
   single Chez form in which every module's bindings are local
   definitions of one body, so Chez sees them all at once: dead-code
   elimination, `cp0` inlining and constant propagation across
   modules, known calls everywhere. This is what Chez's
   `compile-whole-program` does for libraries; it is nearly free for
   us and comes with M14. Module cycles need nothing (one recursive
   scope). Costs: Chez expands the form again, and the form is very
   large; both are measured at the start of M14. Fallback: at this
   point only, wrap modules into Chez libraries (each cycle merged
   into one) and use `generate-wpo-files` + `compile-whole-program`.
2. **Our own whole-program pass**, on Core for specialization and on
   the lower IR for the other candidates (D72), run before the unit is
   generated, with candidates added only if each measurably improves R
   (M14):

   | Candidate | Why it needs the whole program |
   |---|---|
   | **On Core:** specialization of overloaded functions at every dictionary they are used with (expected first): clones are simplified by the simplifier-lite (method selection, inlining, case-of-known-constructor, `RULES` at the concrete type), then only the clones and their rewritten callers are lowered. Polymorphic functions that are not overloaded gain little (uniform representation) | Per-module compilation can only specialize a function of the module or an imported one with an `INLINE`/`INLINABLE` pragma (§7.2, D95) |
   | Changing calling conventions: dropping unused arguments, passing strict arguments evaluated, `Double` unboxed | Safe only when every caller is known |
   | Closed-world dictionary resolution: a class with one instance in the program gets direct calls | Per-module compilation: another module could add an instance |
   | Data representation chosen from actual uses (e.g. §8.1's "single two-field constructor is a pair", unboxed fields), on the IR: constructors identify their type through the data-representation facts (D51), IR variables carry their representations. A type whose values reach an `unsafeCoerce#` keeps its default representation | Per-module compilation: the defining module fixes the representation |
   | Dropping unreachable CAFs | Partly mitigates §11's "CAFs never collected" |
   | Unknown calls turned into known ones (simple control-flow analysis) | Needs every function that can reach an `apply` site |

**Artifacts** (D55, D79). Besides the Chez object, a module compiled
with `-whole-program` emits its serialized lower IR and its Core after
the simplifier-lite (for specialization, D72). **Only such modules emit
them**, so ordinary `-O1` and `-O2` builds pay nothing. The unit covers
the reachable modules of the executable (§9.1, D99) that have the
artifacts; the other
modules are loaded as separately compiled objects and reached through
their top-level variables. A binding of the unit that such a module
references is also assigned to its top-level variable: it cannot be
dropped, but calls inside the unit are still known. With Cabal,
dependencies take part when they are built with the flag (`package *`
with `ghc-options: -whole-program` in `cabal.project`); compiler
options are part of Cabal's package hash, so builds with and without
the flag are separate store entries. Inside Cabal's archives, the IR
and Core are extra blob kinds in the same ELF / Mach-O wrapper as the
Chez object (M8 defines the wrapper and the blob kinds field; these
kinds come with M14).

Development builds stay incremental. The shipped `base` is built with
`-O2` from M8, and from M14 with `-O2 -whole-program`, so it ships its
IR and Core and takes part in users' whole-program builds. Nothing is
specific to it.


## 10. Frontend

### 10.1 Principles

1. Plain Scheme by default: the parser, renamer, dependency analysis and desugarer are Scheme, with Scheme hash tables keyed by `Name` for environments.
2. **The typechecker is a CHR program** (unless checkpoint F moves it to plain Scheme, §4), run in **one CHR session per module**. Its store is the typechecker's database: types of names, classes, instances, type families, given and wanted constraints, with indexed lookups.
3. In the typechecker, one constraint per **declaration** or binding group, not per AST node. Bodies (expressions, types, patterns) are terms inside the constraint.

### 10.2 Parser (Scheme)

- Hand-written lexer; the layout algorithm as a token filter with a
  context stack. The `parse-error(t)` rule is implemented by the parser
  asking the filter to close the current implicit block.
- Recursive-descent parser.
- Operator expressions are parsed as flat sequences; **fixity
  resolution happens in the renamer** (fixities may be imported).
- **The AST schema is defined once, as YCHR `chr_type`s**, because the typechecker pattern-matches on it. **YCHR is the only generator** (D70): `ychr scheme-types` emits, from the `chr_type`s, a standalone Scheme library of constructors, predicates and accessors over YCHR's flat compound terms (§12, requirement 2); the typechecker's compiled code works on the same terms, and the parser, renamer and desugarer import the library's ground variant (§12, requirement 9, D81; no encoding phase, no second generator). Lists are Scheme pairs (§12, requirement 1). Generated names can clash with `(rnrs)` or `(ychr)` exports (`error?`, `null?`, `pair?`, `var?`, …) and with each other across libraries, so the compiler's libraries import generated libraries with `(prefix …)`, and only so (D131).
- Source spans on every node: file id + start/end offsets. Line/column
  computed only when printing diagnostics.
- CPP: a CPP implementation in Scheme is required (ubiquitous on
  Hackage, used by `base`).
- Other preprocessing, as GHC: literate Haskell (`.lhs`, an unlit step
  in Scheme), and custom preprocessors (`-F -pgmF`, e.g.
  `hspec-discover`), run as external programs before parsing.

### 10.3 Boundary and phase driver

The Scheme driver, per module:

1. parses the module (Scheme);
2. renames it and computes the binding groups (SCCs) (Scheme);
3. opens a CHR session and tells the typechecker one constraint per declaration or binding group, then `typecheck(M)`; the session returns the elaborated AST, the evidence bindings, the diagnostics and the frontend interface, all **ground** (D80, §10.5);
4. desugars to Core (Scheme) and hands Core to the backend.

```
parse ⟹ rename ⟹ SCCs ⟹ [CHR session: typecheck per binding group] ⟹ desugar ⟹ Core ⟹ backend
```

**With Template Haskell** (M9, D67), steps 2–3 become a loop over
**declaration groups**. The parsed module (splices are AST nodes) is
split at its top-level declaration splices into groups G₁ … Gₙ; later
groups see earlier ones, never the reverse. The CHR session is opened
once (D14 unchanged: the store grows group by group), and for each
group the driver:

1. renames it; untyped expression, type and pattern splices inside it
   run during renaming, as GHC;
2. typechecks it in the session. A typed splice (`$$e`) is **not run
   from inside a rule** (D120): the typechecker records it as pending
   and goes on solving what it can. When the session is quiescent,
   the driver takes the pending splices, runs each one and tells its
   converted result back, which resumes the checking of that
   expression; generalization of the enclosing binding waits until no
   splice is pending in it. The loop ends when nothing is pending;
3. runs the next declaration splice, whose converted result becomes
   part of the next group.

All groups are then desugared together into one Core module. Running a
splice is described in M9 (items 1, 7).

**The session is never re-entered** (D120). A splice may call back
into the typechecker (`reify`, `reifyInstances`, `addTopDecls`), and
the typechecker's environment is the CHR store. Untyped splices run in
the renamer, between the session's steps; typed splices run at
quiescence, as above. So every such call finds a session in which no
rule is firing, and YCHR needs no support for a host call that tells
constraints to the session that called it (§12).

### 10.4 Names and lazy loading

- **External names**: `(Unit, Module, namespace, OccName)`, interned as one symbol (`eq?`-hashable). The unit id keeps two versions of a package apart (M9); the namespace keeps a type `T` and a data constructor `T` of the same module apart. **Local names**: a unique integer from a per-module counter.
- **Lazy loading of interfaces.** The renamer (Scheme) looks names up in hash tables; a miss calls the interface loader, which finds the declaration in the deserialized interface (cached across modules) and adds it. Each module records the declarations it actually used (for recompilation avoidance, §9.2).
- In the typechecker, facts are keyed by `Name` (`type_of(Name, Sig)`, `instance(Class, Head, DFun)`, …), and a lookup that misses uses the refined-semantics "else" idiom, whose second rule calls the same loader as a host call:

```prolog
type_of(N, T) \ lookup(N, R) <=> R = T.               % the fact is kept
lookup(N, R)                 <=> R is load_decl(N), …   % miss → load from interface
```

- **Instances come with their module's interface** (D68), as GHC. A non-orphan instance is defined in the module of its class or of a type in its head; solving `C T` already loads the interfaces of `C` and `T` by name, so each module's instances are added to the store, filed under their class, when its interface is loaded. Nothing is searched.
- **Orphan instances** are the only ones that can be anywhere: each interface lists the orphan modules of its transitive closure (§9.2), and their instance sections (not their whole interfaces) are loaded when the module's session starts. **Type family instances** follow the same rule with the family-instance module list; consistency of open type family instances across imported modules is checked as GHC (`checkFamInstConsistency`), only for pairs of modules not already checked together.

### 10.5 Type checker

To be detailed after spike S1. Structure:

- `wanted(Ev, Pred, Level)` and `given(Ev, Pred, Level)` constraints;
  each carries its evidence variable, bound to a dictionary or coercion
  term when solved. The desugarer reads evidence directly.
- Instance resolution: one generic rule matching a `wanted` against the
  `instance` facts by **one-way matching**.
- Type families: `fam_app(F, Args, Result)` constraints, reduced by
  rules using the axioms in the store.
- Generalization at the end of each binding group, from the unsolved
  `wanted`s at the inner level.
- **Resolution per binding group** (D80; GHC's zonking). After
  generalization, the typechecker substitutes the solved meta variables
  in the group's output (elaborated bindings, types, evidence), so
  that everything it returns is ground. A meta variable still unsolved
  at that point is defaulted or reported there, in one place; the
  desugarer never sees one. This holds for both representations below:
  with (a) it replaces bound logical variables by their values, with
  (b) it applies the `solution` facts; only its cost differs, and S1
  measures it. A debug mode checks that the session's output is
  ground. Rejected: a `deep-deref` of the whole module at the end of
  the session (one more copy of everything, and unsolved variables
  left to the desugarer).
- **Meta type variables** — provisional, decided by S1:
  - (a) YCHR logical variables, with an occurs-check wrapper and
    `tv_level(V, L)` side constraints; risk: binding wakes and walks
    every observing constraint;
  - (b) ground types with explicit meta variables, `meta(Id)` in types
    and `solution(Id, Ty)` in the store.

### 10.6 Desugaring

- Elaborated AST + evidence → Core, in Scheme.
- Pattern-match compilation with exhaustiveness checking (*Lower Your Guards*) is a separate sub-phase, with a compile-time budget.
- Note for M7 (D233): our desugarer never has GHC's interface unfoldings, so it has nothing to imitate. An instance method left out is `$cop = $dmop @T dfun`, and a reference to an imported CAF is a call. It must still inline the compulsory unfoldings GHC inlines: `unsafeCoerce#` (§14 item 21, D175), `coerce`, `seq`, `oneShot`, newtype wrappers and the like (the keep list of D233 (6) and `Strip.hs`).

### 10.7 Parallel builds

Independent modules compile in parallel in a **pool of persistent worker processes** (D39): `-jN` starts N Chez processes; the driver hands out modules in dependency order, and each worker compiles one module at a time, frontend and backend. Workers are long-lived, so their start-up is paid once and each keeps its own cache of loaded interfaces. Inside a process the compiler is single-threaded, so YCHR sessions never run concurrently in one process.

Measured on Chez 10.4.1 and 10.3.0 in the human's reference run (P/S07, D182, `spikes/chez-pin/`; 24 hardware threads, 4 Zen 5 and 8 Zen 5c cores with SMT). Every run is pinned to the 4 Zen 5 cores; `optimize-level 3`, no inspector information; 4 units of work, each 40 `compile` calls on a generated 300-function module; whole-process wall, median of 5:

| Setup | 10.4.1 | Speedup | 10.3.0 | Speedup |
|---|---|---|---|---|
| Sequential | 2.70 s | 1× | 2.70 s | 1× |
| 4 threads, default GC settings | 1.65 s | 1.64× | 1.65 s | 1.64× |
| Sequential, `collect-trip-bytes` 64 MB | 2.59 s | 1× | 2.58 s | 1× |
| 4 threads, `collect-trip-bytes` 64 MB | 1.46 s | 1.77× | 1.40 s | 1.84× |
| 4 processes | 1.34 s | 2.01× | 1.36 s | 1.99× |
| One process on a quarter of the work | 0.75 s | | 0.75 s | |

The 2026-11 table (Chez 10.3, not pinned, a lost script, 11.9 s sequential) had 1.65×, 2.0× and ≈ 3.5×. Pinned, 4 processes reach only 2×: the 4 together take 1.34 s, one alone 0.75 s; each compile takes about 2× the CPU (30 against 16 ms), so 4 busy cores slow each other down.

`compile` gave correct results in all threads, but threads scale worse than processes. **The cause** (the P/S07.T04 profile, Chez 10.4.1, D182): the stop-the-world collections of the one shared nursery. 4 threads make as many collections as the sequential run (1233 against 1236), each about as long (0.72 against 0.64 ms), so the GC time is not shared out: it is 54% of the 4-thread run against 31% of the sequential one, and each thread is stopped by the others' collections 41% of its time. With GC off, 4 threads take about 1.07× the time of 4 processes (medians) and are busy 95% of the time.

Excluded as the main cause: locks (gdb: no wait on the `tc-mutex`, 5% of samples on the allocation mutex; 5% of cycles in lock code), memory and caches (the threads' IPC is higher than the processes', though they have 1.5× the cache misses), and extra work on global state inside `compile` (the Scheme sampler: no frame moves by more than 1 point). Not established: the allocation mutex as a small part, and core placement when not pinned (then 85% of the threads' compiles run on Zen 5c cores against under 1% of the processes', and 4 threads are 2.5× slower than 4 processes). No setting tried closes the gap. D39 is reopened only if, on the Zen 5 pin, both 256 MB ratios are at most 1.15: 4 threads against 4 processes at the same 256 MB `collect-trip-bytes`, and against 4 processes at 64 MB each (the same trip per worker). Their ranges must not overlap (if they do: both at most 1.10, and both at most 1.15 on the Zen 5c pin), and the threads need at most 512 MB of RSS and at least 30 collections. They are 1.16 and 1.10 (1.53 and 1.45 on the Zen 5c cores), at about 400 MB of RSS: the first misses by 0.01. So worker processes stay (D39).

### 10.8 Diagnostics

Every phase reports diagnostics with spans; the typechecker's are constraints collected at the end of its session. They carry **GHC's error codes** where a corresponding error exists. Message texts are our own; no compatibility with GHC's wording.

## 11. Known divergences from GHC

| Divergence | Observable effect | Mitigation |
|---|---|---|
| Evaluated thunks are not removed by the GC | The thunk's full size (32 bytes or more, §8.10) per field still pointing at an evaluated thunk | Write-back at `case`, thunk avoidance (§8.2) |
| CAFs never collected | Memory retained by large top-level structures | Unreachable CAFs dropped by `-whole-program` (candidate, §9.3) |
| No selector-thunk evaluation by the GC | Mitigated (§8.2), but only at collection time | Selector-thunk sweep |
| Unsupported primops (SIMD, compact regions, heap inspection, stack cloning; in M3 also `shrinkSmallMutableArray#`, D236 (7)) | Runtime error | `shrinkSmallMutableArray#`: revisit in M5 |
| Blocking FFI calls block all threads (before M12) | As GHC's non-threaded RTS | M12 |
| No program with a C `main`, no `foreign-library` (§1, non-goals) | Such components are rejected at build time | A shared-library variant of the standalone packaging, later |
| No `Rts.h` for C code | Packages whose cbits use GHC's RTS internals do not build | A minimal subset if real packages need it (§5.5) |
| RTS options that tune GHC's runtime are ignored (from §14 item 44 on; in M3 they are errors, see below); `GHC.Stats` partly filled (§8.9) | Tuning options have no effect; options needing profiling or debugging are errors, as in a GHC runtime built without them; the heap profiles of GHC's ordinary runtime (`-hT`, `-hi`, `-h`) are errors too (D121); fields without a Chez counterpart are zero; `getRTSFlags` gives all zeros (`RtsFlags` is zero-filled, D242 (3)), not GHC's defaults: `nCapabilities` 0, `install_signal_handlers` False, `tickInterval` 0 and so on | — |
| RTS options in M3 (§8.9, D254) | Only `-s[<file>]`, `--info` and `-?` are taken; every other option (`-A1m`, `-K…`, `-N`) is `unknown RTS option: X`, the usage and exit 1. `GHCRTS` and `-with-rtsopts` are not read. Every executable takes `-s<file>` as if linked with `-rtsopts` (GHC's default `-rtsopts=some` refuses it). `getRTSStatsEnabled` is False under `-s`. Two `-s<file>` create only the last file. GHC opens the `-s` file while it parses, so `+RTS -s/bad/x --info` prints `Can't open stats file` and then the info; here only the info. An option GHC knows but refuses without `-rtsopts` (`-A1m` and the other unsafe ones) gives GHC's "Most RTS options are disabled…" text; here `unknown RTS option: X` | §14 item 44 |
| `+RTS -s` from Chez's statistics (D254) | GHC's layout with one GC row, `All`, for every generation; no `bytes copied`, slop or fragmentation; max residency is `(bytes-allocated)` minus Chez's static boot heap after each collection since the end of INIT (an upper bound), with a sample per collection; the `All` row counts only the collections after the end of INIT (it equals the GC line, as in GHC), so collections during the code load show in INIT only; bytes allocated count from Chez's start, so the code load counts; INIT runs from Chez's clock start (at most about 1.5 ms after exec) to `main`, so it holds the code load (GHC: `hs_init` only); on an internal error (GHC's `barf`) no report. `--info` says way `vhc`, I/O manager `none`, tables next to code `NO` | §14 item 44 for the per-generation rows |
| Scalability under `-threaded` is unmeasured for generated code (§8.6, D119, D182) | Unknown. Chez's collector is stop-the-world and parallel, like GHC's default one, so no divergence follows from the design. Profiled in P (P/S07.T04): on the compiler itself (§10.7), 4 Chez threads lose to 4 processes because each collection of the one shared nursery stops every thread; a larger `collect-trip-bytes` narrows the gap but does not close it | Scaling of generated code measured in M12 |
| Deadlock with `--install-signal-handlers=no` and no handler installed (§8.6, D107) | The runtime exits with an error message; GHC's scheduler keeps looping | — |
| The second SIGINT (§8.7, D268) | SIGINT is reset to its default when the runtime's Scheme handler runs (Chez's next safe point), not at delivery as GHC's `SA_RESETHAND`: a second SIGINT before that point (say, during a long C call) is not yet fatal. No exit 252: GHC's `shutdown_handler` gives it for a SIGINT that comes before `runMainIO` installs its handler | — |
| The stack limit is checked at timer expiry (§8.5, D125) | A thread may exceed `-K` by what it pushes in one time slice before `StackOverflow` is raised | — |
| `:reload` kills the threads started from the prompt (M9, D111) | GHCi lets them run on, in the old code; here they are stopped before the reload | Live reloading (`-flive`, M11) keeps a program running |
| Home closures kept by library state across a `:reload` that changed an interface (M9, D111) | Calling one is undefined behaviour; GHCi keeps the old code alive and consistent | In-memory REPL code is compiled at Chez's checked level, so most such calls are errors |
| `Weak#` on keys without identity (§8.3, D122) | A finalizer on a thunk key may run early; one on a fixnum-represented key (`Int`, `Char`, nullary constructor) never runs before exit. GHC documents such keys as unreliable too | Use a key with identity, as `mkWeakIORef` does |
| `unsafeCoerce#` between types of different representations (§8.1: fixnum tags, transparent boxes, pairs) | Code relying on GHC's heap layout behaves differently (it is undefined behaviour in GHC too) | — |
| Writes into string literals (§8.3, D201) | They succeed and change the literal; GHC segfaults (`.rodata`) | — |
| `ByteArray#`, `Array#` and `SmallArray#` index out of range, atomics included (§8.3, D236 (3), (11)) | Raises a Chez error at level 2; GHC corrupts memory (it checks only with `-fcheck-prim-bounds`). The `ByteArray#` cas, exchange and fetch ops and the ops that call libc (`setByteArray#`, `compareByteArrays#`, the copies to and from an `Addr#`) check at every build level | — |
| `reallyUnsafePtrEquality#` and `StableName#` (§8.3, D234 (11)) | 1 on two equal fixnum values (`I# 5`, a nullary constructor); 0 after write-back swapped one reference to a thunk. Equal `Int`s or `Char`s built separately share one stable name, so `eqStableName` says True; GHC gives two boxes two names (it shares nullary constructors, and small `Int`s and `Char`s after a GC). Misuse of a stable pointer (deref of 0, of a freed slot or out of range) is a Chez error; GHC leaves it undefined | — |
| A missing C symbol (§8.7, D116) | Fails at the first call, not at link time | — |
| `&L` of an RTS function that VHC has in Scheme (`backtraceFree`, `libdwPoolRelease`, a user `&getMonotonicNSec`; §8.7, D242 (2)) | Using the label raises the Chez error "rts:L has no C address"; GHC links the C function. `base` never uses these two without libdw | — |
| `quotInt#`, `remInt#`, `quotRemInt#` by zero, and the `Word#`, sized (8 to 64 bits) and `remAddr#` forms (§8.3, D225) | A catchable `divide by zero` (§8.3, D201); GHC dies with SIGFPE (undefined in GHC; `base`'s `div` and `quot` test for zero first) | — |
| Before M4: `safe` and `interruptible` calls run as `unsafe` (§8.7, D202) | None visible with one thread; an `interruptible` call can't be interrupted | M4 (safe calls) |
| Before M4: one thread (§8.6, D231, D234 (9), D272) | A `retry#` that reaches `atomically#` raises `BlockedIndefinitelyOnSTM` at once. GHC's main thread waits instead when a TVar is reachable from another root (a signal handler, a `StablePtr`, a finalizer). GHC's raise is asynchronous, so a thunk under evaluation is frozen and, forced again, runs the transaction again; here it raises the same exception again. `MVar#` blocks (D272), but until S04.T03 a deadlock is not found: a program whose threads all block stops with "internal error: …: no threads to run", exit 2 (GHC: `BlockedIndefinitelyOnMVar`, exit 1). `delay#`, `waitRead#` and `waitWrite#` block the whole process. `fork#`, `forkOn#`, `killThread#`, `newPromptTag#`, `prompt#` and `control0#` are the Chez error "unsupported primop" (D215), which `catch#` does not catch: `forkIO` and `killThread` don't work | M4 |
| Before M4: finalizers (§8.3, §8.6, D231, D234 (10)) | `Weak#` finalizers, C finalizers included, run only through `finalizeWeak#`: none runs when the key dies, and none at exit (GHC runs the C ones at exit). So a `Handle` dropped without `hClose` keeps its fd: long programs can run out. `deRefWeak#` can miss a dead key: when the finalizer, or the value kept for the C finalizers, refers to the key, it still gives the value after the key died. GHC gives `Nothing` after the collection | M4 |
| Before M4: STM writes in place (§8.6, D234 (9)) | `readTVarIO#` inside a transaction (only through `unsafeIOToSTM`) sees writes not yet committed. `catchRetry#` and `catchSTM#` outside a transaction are a Chez error; types forbid them. An IO `catch#` (through `unsafeIOToSTM`) inside a transaction that catches an exception from inside a nested `catchRetry#` is undefined: a later `retry#` runs that `catchRetry#`'s other branch, then resumes silently or raises a Chez error. GHC asserts there is no catch frame on the retry path | M4 |
| Before M4: signal handlers (§8.7, D243 (4)) | `installHandler` (`stg_sig_install`) records the action and returns the old one, but no signal is delivered and no OS disposition changes. A handler never runs, and `Ignore` or `Default` change nothing | M4 |
| A `retry#` under a mask inside `unsafeIOToSTM` (§8.6, D235) | After the retry the mask is the one saved when `catchRetry#` or `atomically#` was entered. GHC 9.14.1's `findRetryFrameHelper` skips mask frames without applying them, so its thread stays masked, even after `atomically` returns | — |
| Pinned byte arrays are 8-byte aligned (§8.3, D236 (6)) | GHC's are 16-byte aligned. `newAlignedPinnedByteArray#` with an alignment above 8 is a Chez error; `base` never asks for more than 8, only a user `Storable` instance can. C code that assumes 16 (aligned SSE loads on `byteArrayContents#`) may crash | — |
| `isByteArrayWeaklyPinned#` and `resizeMutableByteArray#` (§8.3, D236 (11)) | `isByteArrayWeaklyPinned#` and `isMutableByteArrayWeaklyPinned#` give 0 for a large unpinned array, where GHC gives 1 (large objects don't move). Callers then copy: the safe side. `resizeMutableByteArray#` always gives a new array when it grows; GHC grows in place, and gives the same array, when the new size fits in the old last word | — |
| `dataToTag#` at a type variable on a box (§7.3, D229, D240) | A box whose field is a fixnum (`Int`, `Char`, a small `Word` or `IntN`) gives the field: `dataToTag# (I# 5)` is 5, GHC gives 0. Other boxes give 0, as GHC. Only `GHC.Internal.PrimopWrappers`' wrappers reach it | — |
| A panic (`barf`) or a Chez error that ends a program (§9.1, D247 (4)) | stdout is flushed, then `PROG: internal error: [panic: ]MSG` and exit 2 (`vhc-run --main`: `vhc-run: …`). GHC's `barf` prints `prog: internal error: …` with two more lines and aborts (SIGABRT, 134) with no flush. Exit 2 is also a user's `exitWith (ExitFailure 2)` and GHC's stack overflow: only stderr tells them apart | — |
| Fresh empty arrays share Chez's `#()` (§8.3, D236 (7)) | Two new empty `Array#`, `MutableArray#`, `SmallArray#` or `SmallMutableArray#` are one object. Pointer equality (`reallyUnsafePtrEquality#`, `sameMutableArray#`, so `==` on empty `STArray`/`IOArray` is `True`) and stable names see it, and a weak pointer keyed on one may never fire. GHC's are distinct | — |
| `Float#` libm ops and signalling NaNs (§8.3, D236 (5)) | The 17 `Float#` libm ops (the transcendentals and `powerFloat#`) round the double result once, so they can be 1 ulp from GHC, which calls glibc's float functions. Ours is the more accurate one. A binary32 signalling NaN turns quiet: `castWord32ToFloat#`, `castFloatToWord32#` and `writeFloatArray#` give 7fc00001 for 7f800001, where GHC gives the bits back | — |
| The selector of `atomicModifyMutVar2#` (§8.3, D236 (8)) | Its `y` (`sel_0` of the result) is a plain thunk: until forced it keeps the whole result alive, at most one per `MutVar#`. GHC's collector selects the field and lets the rest die. `sel_0` on a constructor with no stored field reads an unchecked slot, and on a value that is neither a record nor a pair it is a Chez error, after which forcing `y` says `<<loop>>`; GHC takes the first pointer field. `base` never does either | Selector thunks (M5, §8.2), for the memory |
| `anyToAddr#` (§8.3, D236 (9)) | Each call takes a stable-pointer slot that is never freed: the object stays alive, and the same object gives a new `Addr#` each call. GHC gives the object's address, the same until a collection moves it. Only `ghc-compact` uses it | — |
| `waitRead#` and `waitWrite#` on a bad fd (§8.7, D236 (10)) | They return on a bad fd and on any other `poll` error; a negative fd is a Chez error. GHC raises `blockedOnBadFD` on a bad fd, and exits on other `select` errors and on an fd out of range | — |
| No allocation limit (§8.3, D236 (9), D240 (3)) | `AllocationLimitExceeded` is never raised: `enableAllocationLimit` only sets a flag | M4 (S02.T06, D265) |
| A continuation-style primop with a result of more than one value (§7.3, D237 (4)) | `catch#`, the mask primops, `atomically#`, `catchRetry#`, `catchSTM#`, `keepAlive#`, `annotateStack#` or `control0#` with a result of more than one non-zero-width value, bound by a let, is the "unsupported" diag (#21868), exit 1 (a tail position is not checked, and a rep with an unknown part passes). GHC calls the shape unsupported but compiles it, and at `-O0` it may even run. Through a rep-polymorphic wrapper of such a primop at two values it is not caught: undefined, as in GHC | — |
| Static pointers (§7.3, D238 (8)) | A key is the FNV-1a 128 of `UNIT:MODULE:K`, with K in discovery order, not GHC's MD5 fingerprint, so `staticKey` gives other values. A local let used by a static form is copied, not moved to the top: it may be evaluated twice and is a second object, so code that relies on sharing (`unsafePerformIO`, pointer equality, `StableName`) can tell. A free variable that `float-statics` can't copy (§7.3) is an internal error (exit 2), where GHC's typechecker accepts the form | M7, for the free variable (D124) |
| capi stubs (§7.3, §9.1, D239 (9)) | The C code differs from GHC's stub: one wrapper per distinct entry, not per import, with another name; `<stdint.h>` types and a cast on the result, not the CTYPE names; a short prelude instead of `Rts.h`; only the import's header, no CTYPE headers. So a header that uses `Rts.h` or `HsFFI.h` names without including them compiles with GHC, not here. `safe` and `interruptible` are ignored until M4, as for every call (above) | M4, for the safety |
| Call sites in the boot libraries (D250) | An uncaught exception's backtrace (`HasCallStack`) prints a call site in `ghc-internal` as `src/GHC/Internal/...`; GHC prints `libraries/ghc-internal/src/GHC/Internal/...`. The store is exported from `src/` (`tools/boot-export.sh`, `tools/overlay-export.sh`), and GHC puts that path into the Core. Call sites in user code are the same. The human's decision (2026-12-09): no re-export | — |


## 12. Requirements on YCHR

1. **CHR lists compiled to Scheme pairs** (`[H|T]` → a pair, `[]` → `'()`). **Implemented** (YCHR commit `4aef7a90`, "Scheme native lists", #105, 2026-11-10); together with requirement 2 it gives one data representation shared by Scheme and YCHR (§3). A list cell drops from 64 bytes (term record + argument vector, measured on Chez 10.4.1) to 16. Acceptance criteria, as implemented:
    - a `deep-deref` (resolve) runtime function for terms passed from CHR to Scheme: lists built by CHR can contain variable cells, bound or unbound (an open tail `[H|T]`), and Scheme code walking them with `car`/`cdr` must not see them;
    - only the canonical spellings `prelude__.`/2 and `prelude__[]` map to pairs and `'()`; the bare `.`/2 and `[]` that the reader builds stay a compound and a symbol, as they are distinct values on the Haskell side too, so `'()` is never confused with the atom `[]`;
    - behaviour visible from CHR is unchanged: `functor/3`, `=..`, `atom/1`, the pretty-printer, `read_term_from_string`, `write_term_to_string` and `tell/N` still see a list as a `'.'/2` compound;
    - every runtime function that walks terms handles pairs: `unify`, `equal?/chr`, `unifiable?`, `ground-key`, observer propagation, `deep-eval`, and matching in generated code;
    - the Haskell interpreter remains the reference; golden tests pass on both backends.
2. **Flat compound terms and generated Scheme libraries for `chr_type`s** (D70, D74). **Implemented** (YCHR commit `93cd032a`, "Flat compounds", #106); YCHR's own documentation is the reference (`docs/reference/scheme-types.md`, `dev-docs/INVARIANTS.md`, `dev-docs/SCHEME_BACKEND_GAPS.md` "Flat compounds"). In short:
    - every compound term of arity 1–8 is one flat record of a sealed per-arity type (`compound1` … `compound8`, functor and arguments as fields); larger arities are a `compound*` holding the functor and a vector. There is **no common parent type** (on Guile a parent check walks the ancestry, about ten times a sealed check), so `compound?` tests the nine sealed types. On Chez a term of arity 1–2 is 32 bytes (was 48–64), of arity 3–4 48 bytes (was 64–80). The term API (`term-functor`, `make-term`, …) is unchanged, plus allocation-free `term-arity` / `term-arg` and `term-map`; the backend emits `make-compoundN` / `match-termN` when the arity is known;
    - `ychr scheme-types` emits, from a module's `chr_type`s, a **standalone Scheme library** (default name `(ychr types MODULE)`, importing only `(rnrs)` and `(ychr var)`) of constructors (`make-C`), predicates (`C?`, and `T-type?` for a whole type), dereferencing accessors (`C-L`, `C-i`) and functional updates (`C-with-L`), with a `--checked` mode, plus an optional versioned **schema** of the types (non-built-in types qualified, e.g. `pairs:pair`); the Scheme-checker reads the schema (D71). Name collisions are errors (`YCHR-50006`); the prelude is refused, since its `bool` and `list` are native Scheme values;
    - it is a **generic, reusable YCHR feature**: naming of the library, the procedures and the uids follows YCHR's own documented rules, with no VHC-specific conventions; VHC only invokes it.
    - Rejected: one record type per constructor (terms no `chr_type` declares would still need a generic compound, so two representations in the runtime).
3. A one-way matching (subsumption) primitive, for instance resolution.
4. Unification for types.
    - **Occurs check: implemented** (YCHR commit `db8b9b39`, "unifiable_with_occurs_check/2", #111). `unifiable_with_occurs_check(X, Y)` is a test: it binds nothing, wakes no constraint and never raises. The checker uses it as a guard (S04, `checker/unify.chr`), with a plain `X = Y` first in the body: when the test holds, `=` can't fail and can't build a cycle; when it fails, both sides stay as they were and the checker reports one error. The same commit fixes Scheme `unify` on equal floats.
    - **Open:** the cost profile of the observer machinery on large terms (observer lists use `append`, and binding to a compound term walks it). Measured with H5 (§2.1) before deciding. M0 data (D155): `spikes/h5-unify` run again on 2026-11-17 (YCHR `1486ac9b`, sandbox): one watcher +24% per unify (S04: +45–97%), fan-out ≈ 96 ns per woken fact (S04: ≈ 89 ns). On the Scheme-checker's own code the CHR session is about a quarter of `run_ms` (a fifth of the plain wall time). Its time per line grew with the number of top-level defines until YCHR's store fix (`docs/ychr-store-index.md`); now it is linear, except for one group of 2500 defines sharing one type variable (fan-out on that variable). Still open.
5. ~~Thread safety of sessions~~ Not required: parallel builds use worker processes (§10.7, D39). Sessions without global state (e.g. the trail) remain nice to have.
6. `fasl` serialization of terms: nongenerative, versioned record types for compounds and variables (`ychr:compound2:1`, …, `ychr:var:1`). **Implemented** with requirement 2: a ground term written with `fasl-write` reads back in another process. Only ground terms (after `deep-deref`) are meaningful outside their session.
7. Performance: indexes on lookups by `Name` (symbols and numbers are indexed, §2.3; their cost is not measured); cost profile of large stores (a lookup driven by the smallest bucket, no copy of the candidates, and compaction of dead constraints: **implemented**, YCHR #112–#114, pinned at `1486ac9b`, spec `docs/ychr-store-index.md`; found by D155's scale series); behaviour of the refined-semantics "else" idiom under load.
8. Whatever the spikes reveal.
9. **Ground mode for generated `chr_type` libraries** (D81). **Implemented** (YCHR commit `4824bb2e`, "scheme-types --ground: libraries without deref", #107; a later commit, "Functor types", #108, has not been examined here); documented in YCHR's `docs/reference/scheme-types.md`. `ychr scheme-types --ground` emits a library with the same exported names whose predicates and accessors do not dereference, for clients that guarantee ground terms; with `--checked` it raises on any variable, which is the debug check of D80; a runtime `ground?` predicate checks whole structures at the boundary. All of VHC's Scheme phases use it (every value they see is ground, D80); only the typechecker's compiled CHR code handles variables. Measured on Chez 10.3.0 (2026-11, not redone in P) on a 2.45-million-node expression tree, against one native sealed record type per constructor: the dereferencing library is 6.0× slower on a traversal and 4.9× on a rewrite; the ground library 1.25× and 1.12×; both use 26% more memory for that tree (the functor word). **For VHC the contract is the generated interface** (constructors, predicates, accessors, updates), which does not change: YCHR is free to improve the representation behind it (one idea: the functor in the record type, which would match native records in size and in constructor tests). Core, the IR and interfaces therefore stay `chr_type`s (D71), with no native-record variant on the VHC side.
10. **Imports for host calls in the Scheme backend** (D128). **Implemented** (YCHR commit `8d8e9977`: `ychr compile -t scheme --import SPEC`, repeatable; each spec is added to the generated library's imports). Checked on Chez by M0/S01.T05: the Makefile passes `(only (checker hosts) vhc_log)` to `ychr compile` through `tools/gen-types.sh --import`. Why it's needed: a `host:` call to a name YCHR does not know compiles to a call of that Scheme name, so the generated library must import it, or loading fails with an unbound identifier. The typechecker depends on it for wired-in names (§2.3) and the lazy loader (§10.4).
11. **Generated names in `scheme-types` schemas.** **Implemented** (YCHR commit `f425e2a4`, "scheme-types: keep - in names, list names in the schema (v2)", #115; requested in M1/S01, spec `docs/ychr-identifiers.md`). Names keep `-` (YCHR still escapes `:`, `/`, non-ASCII and a bad first char), and the schema, now version 2, lists every exported name. The checker reads only version 2 and takes the names from it (Note [Generated names] in `(checker schema)`); the Core format line is `vhc-core` again (D160).

## 13. Spikes and risks

| Id | Question | When | Decides |
|---|---|---|---|
| S1 | **Frontend spike**: Hindley–Milner + type classes with evidence, in YCHR, on a Haskell 98 subset, fed by a minimal Scheme parser and renamer. Lines/second per phase on synthetic modules of a few thousand lines; cost of per-group resolution under both meta-variable representations (D80); list of missing YCHR features | From the start of the trunk; result due at F. Scope grows to some type-level features (H4) | Checkpoint F: feasibility of the target, YCHR vs Scheme typechecker; meta-variable representation (§10.5) |
| S2 | Cost of eval/apply and forcing in realistic code; cost of `case` dispatch by record type on data types with many non-nullary constructors (no tag field, §8.1); cost of a cross-module call through a top-level variable, and of losing Chez's cross-library inlining (D78) | M2: micro part done (D221); M3: group A interpreters on the trunk (D191), done (D256); `lambda`: M5 | Calling convention details; `case` dispatch technique; linkage. M2 (D221): dispatch, eval/apply and linkage kept; paps of imported funs (M2/S06.T01d) and calls of own alias tops (M2/S06.T01e) changed in M2; the rest carried (§14 items 32 to 35). M3 (D256, `spikes/s2-trunk/`): the five group A interpreters that build against `base` alone (`anna infer prolog rewrite veritas`; `lambda` needs `transformers`, M5) run on the trunk with GHC's output. Sandbox R (`run_minus_init`, same machine, GHC `-O1`): anna 5.53, infer 6.74, prolog 10.53, rewrite 23.28, veritas 7.95; geometric mean 9.38, the same in `bench-report` (T03's single runs in the sandbox, before vfasl objects: 6.2, 6.2, 11.1, 22.4, 8.8; 9.7). Reference machine R (human, M3/S07.T09, 2026-12-11, commit 3839a1d, GHC rows of the same session): anna 5.71, infer 6.80, prolog 10.40, rewrite 23.49, veritas 7.87; geometric mean 9.43. Start-up (INIT), sandbox 0.267–0.300 s, reference 0.259–0.276 s, under the runner's 0.5 s cap since vfasl objects (D257), so all taken off (D100). RSS, sandbox 194–484 MiB, reference 195–484 MiB, against GHC's 8–24. Profile, sandbox (counts of the runtime's procedures under Chez's `compile-profile`, GC and allocation from the unprofiled `+RTS -s`, time shares modelled with D221's unit costs and assumed primop costs; full run, pinned): GC 2.6–23.5% of MUT + GC (rewrite 2.6%), allocation 1.9–12.1× GHC's bytes (rewrite 12.1×, an M5 finding); forcing 28–46% of MUT (reference machine 28–43%), eval/apply 3–11% (`apply-fn` past `apply4` at most 80,006 calls per run, wrapper PAPs 0), PAPs 0.03–1.2%, runtime primops 1.9–3.3% (Int `+ -` 0.02–0.49%, at most 36 million calls); `case` dispatch, static only: record sites on types with K ≥ 12 in veritas (`ITrm` K = 12, 121 sites; `Attribute_Value` K = 24, 16 sites) and anna (`Flag` K = 15, 16 sites). The counts go to §14 items 32, 33, 35, 36 (M3/S07.T06–T08). Decides nothing here: R is M5's. Inputs from P: group A's interpreters (`anna`, `infer`, `lambda`, `prolog`, `rewrite`, `veritas`) with GHC `-O1` times, and `BENCH_HC`/`BENCH_RUN_PREFIX` (`bench/README.md`, "For M2"). |
| S3 | Cost of exact 64-bit arithmetic vs plain `fx` arithmetic on a nofib-like loop (fast path), and on code that lives on the slow path: 64-bit hash mixing (`hashable`), a splitmix generator, SWAR loops as in `text`/`bytestring` | M2: done (D222) | Int representation tuning. M2 (D222): exact 64-bit kept: fast-path loops 1.0–1.25× plain `fx` (code of int ops only: 2.0–2.4×); hash and SWAR loops 30–130× `fx`, 60–255 bytes per step. `flsingle` after each op kept (the human's call): 1.0–3.0× on `Float#` loops. A `fixnum?`-guarded runtime body speeds up quot, rem and shifts, and a `+ -` body with no wrap test speeds up int-only loops, but neither speeds up a realistic kernel by a stable 10% (§14 item 36). Inputs from P: group A's `Integer`, `Double` and `Int` programs and group B's `b-aeson-generic` and `b-vector` (the code that runs is b-vector's `VGen.hs`; `hashable` and `splitmix` only to read), as listed in `bench/README.md`, "For M2". |
| S4 | Cost of an armed timer (§8.6, D93) on programs that never fork; fallback: do not arm it until a second thread exists, with another trigger for the stack-limit check of D125, which runs at timer expiry (D126). Cost of summing a continuation's stack segments at each expiry, and whether a one-shot continuation's chain may be walked (D125). Also: that a `collect` issued from inside the `collect-request-handler` behaves normally and reports threads registered again with their guardian (D108) | M4 | Scheduler design. Rule (D267): armed always unless the `link` config costs over 2% of group A's geometric-mean R (sandbox first; the human's reference run if the sandbox is unreliable or the result is near the threshold); else armed at the second thread, with the stack and allocation checks at blocking primops and `fork#`. **Done (M4/S01.T01b, D270)**: `link` +0.18% (sandbox) and +1.31% (reference), both `near` by the first S; the cost is the 10x check rate, not arming or the walk. The human chose to arm in every program with one expiry per slice (option A); the stack walk needs no capture; a `collect` in the handler works, and D108's sequence works inside one handler call |
| S5 | Overwriting constructor fields reached through evaluated thunks (write barrier vs indirection cost); cost and frequency of the selector-thunk sweep (§8.2) | M5 | Indirection policy |
| S6 | Chez compile time on generated code, with and without `cp0` | M2: done (D223) | Development-mode settings; H3 orientation only (gated at M5, D188 (7)). M2 (D223): Chez takes 5.2 s CPU on the 11 primitive modules (Classes 3.2 s); `cp0` off saves nothing there (Classes +47%, the other 10 the same) and makes the code 1.8–3.1× slower, so `cp0` runs at every level; a 64 MiB `collect-trip-bytes` gains nothing in the driver; the Chez settings are the same at every `-O` level. Inputs from P: step 0's per-module Code generation rows (reference: `bench/results/2026-11-25/step0/b.phases.tsv`, D189), `spikes/chez-pin/gen-program.ss` and `threads.ss`, D182's profile, the pinned Chez and the phase budgets (§2.2, D188), as listed in `bench/README.md`, "For M2". |
| S7 | aeson encode/decode on `Generic`-derived instances: R, and our optimizer's time, with and without a targeted `Generic` optimization | M5 | H6; need for a targeted `Generic` optimization |
| S8 | **Cabal integration**: prototype `vhc` command line and `vhc-pkg`, plus the minimal ELF / Mach-O object writer, on cabal-install 3.16. Builds a package with dependencies in the store, a package with cbits, with `library-stripping` on (the default) and `library-for-ghci` on. Checks that the VHC section survives `strip --strip-unneeded`, `ld -r` and macOS `ar -s`, that only the static way is built, and that building the same project alternately with GHC and `vhc` never reuses the other's artifacts (store and build directory); that C objects are compiled with `-fPIC` and linked into the executable's shared library; and that a TH splice can call a dependency's cbits through the lazily built per-package shared library (symbol resolution across packages); and that a development executable (one file with a `#!` header, referring to the shared library in VHC's cache, D86) works with `cabal run`, `cabal test` and `cabal install` (symlink and copy methods), on Linux and macOS (`#!` line limits); with `executable-stripping` on, where Cabal runs `strip` on the executable and aborts if it fails, so the `#!` file must survive it or the option be handled; counts Cabal's calls to `vhc` per package, compiling or not (H10, D99) | Before M8 | D47, D60 |
| S9 | **Code replacement in Chez** for `:reload` and live reloading: confirm that reassigning a module's top-level variables replaces it for every other module and that the old code is collected (D78); that nongenerative constructor record types (D102) are kept across a reload when the data type is unchanged and replaced when its representation changed. Cost of unknown calls through mutable top-level variables at `-O0` vs direct calls; time to apply a reload at a safe point | Before M9 (code replacement); before M11 (indirection cost, reload time) | D49, D50 |
| S10 | **Resumption and delimited control**: extend the resumption prototype (§8.2) with nested frozen thunks forced by two different threads (re-freeze on update: no replayed work), a `catch#` inside the frozen region (exception reaches the forcer's handlers), mask state across resumption, a `prompt#` inside a thunk under evaluation (freezing captures the metacontinuation), and `control0#` failing across a thunk; a third thread forcing a thunk in the *resumed* state, and inner frozen thunks after an outer one is resumed (they belong to the resuming thread, so nobody else can invoke the same continuation, D122); cost of `prompt#`/`control0#`; the stress test of D109 (timer firing at every interrupt check) on thunk entry and update, and the cost of `with-interrupts-disabled` there as the fallback | M4 | D57 |
| S11 | **Callbacks and green threads**: a nested scheduler loop inside a `foreign-callable`, preempting with the timer interrupt (D93; Chez engines do not nest); behaviour of `call/1cc` captures and timer expiry across a C frame; LIFO return of nested callbacks with several green threads blocking and resuming inside callbacks; cost of compiling every `safe` call as `__collect_safe` with one capability (D77); cost per foreign call of virtualizing `errno` (a store before the call, the `__errno` convention after it, D115); M3 measured ~3 ns/call with one capability (M3/S05.T03, `spikes/s05-errno`); S11 re-measures under M4 | M4 | D62, D77, D87, D115, D245 |
| S12 | **Specialization**: R and optimizer time on an mtl-style program and a lens-heavy one (group B categories 7 and 4), without specialization, with copies created before phase 2, and with copies created on demand; with and without arity analysis and eta-expansion; with different size limits for copied functions; with the wider scope of `-fspecialise-aggressively` (imported functions with any unfolding, D95) | M5 | H9; where copies are created; need for eta-expansion |
| S13 | **Stream fusion**: R and optimizer time on a `vector`-heavy numeric program (group B category 8), with and without case-of-case in the simplifier-lite; allocation per loop iteration against `ghc -O1` | M5 | H11; whether the simplifier-lite gets case-of-case |

M1 ran none of these spikes. Its measurements are in
`spikes/boot-export/` (the boot export, D176) and `spikes/core-size/`
(a synthetic module, M1/S02): numbers only, they decide nothing in
this table. M2 ran S2's micro part, S3 and S6 (D221 to D223), with the
shared harness `spikes/m2-bench/`; the M2 numbers (D224) are in
`spikes/s6-compile/`. M3 ran S2's trunk part (D256,
`spikes/s2-trunk/`) and measured H10 (D257).

**Main risks:**

- **H6 (coupling)**, for every milestone: keeping R ≤ 5 on
  `Generic`/aeson code may require exactly the optimization work that
  makes GHC slow. S7 must answer this during M5.
- **H9 (overloaded code)**, for M5: specialization is required, but
  the simplifier-lite may not optimize the copies enough (no
  eta-expansion). S12 must answer this during M5.
- **H10 (fixed costs)**, for M3: the time to load a program's code,
  and the compiler's own, is paid at every run and may dominate small
  programs. The M3 measurement must answer this before group A is
  judged in M5. Answered for executables at M3 (D257): with vfasl
  module objects every program measured starts in under 0.5 s; the
  compiler criterion is carried to M5 and M8 (§14 item 1).
- **H11 (stream fusion)**, for M5: fused `vector` loops keep an
  allocation per element (boxed loop state) at `ghc -O1` too (no
  SpecConstr); the
  simplifier-lite may need case-of-case to match `-O1`'s loop. S13 must
  answer this during M5.
- **H4/H5 (frontend speed)**, for M7: with R up to 5, S may need to
  reach 10, and on type-level code GHC's frontend alone can exceed that
  budget. S1 must answer this by checkpoint F; if it fails, the target
  is relaxed (D32).
  M0's data (D155, reference machine): the Scheme-checker, a YCHR HM
  checker without classes, types its own code at 0.053 s per 1000
  lines (whole run; 0.038 s on Chez 10.4.1 in P, D182, with the code
  grown to 13.6k lines), linear up to 20k lines per library after YCHR's store
  fix (`docs/ychr-store-index.md`), except one group of 2500 defines
  sharing one type variable (observer fan-out). It doesn't answer S1
  (classes, evidence, type-level code).
- **Compatibility**, for M7: typechecking the long tail of GHC
  extensions used on Hackage.

## 14. Open questions

New questions are added here as they come up; the spikes (§13) and the
milestones' "decided in Mx" items remain.

1. **Start-up time of large executables.** Loading code costs start-up
   time: measured on Chez 10.4.1, the 7.3 MB synthetic program of §9.1
   starts in 0.13 s as a development executable and 0.17 s as a boot
   file or a standalone executable (0.4 s in the 2026-11 measurement,
   another method); a trivial program: 0.02–0.03 s. Converting its boot
   file to `vfasl` brings it to 0.10 s but takes 3.6 s (1 GB of memory)
   and grows the file from 7.3 MB to 19 MB (12.7 s and 63 MB in
   2026-11). It matters for
   command-line tools, and for R on group A's 1–10 s programs once it
   exceeds the 0.5 s budget (§1.1, D100). Decided
   (D99): executables contain only reachable modules (§9.1), and H10
   is measured at M3. Still open, depending on that measurement: finer
   dead code elimination (`-whole-program`, §9.3), `vfasl` for
   standalone releases and for the boot packages, lazy loading of
   modules. **Measured at M3 (D257):** Hello's closure is 166 of the
   508 modules, 83 MB; it starts in 0.577 s (INIT 0.568 s; the same
   for every program, as the closure is the same), over the 0.5 s
   budget, and almost all of it is reading 146,100 fasl entries
   (0.43 s) and running them (0.08 s). `vfasl` for each module
   object brings Hello to 0.268 s and the exe to 26 MB; all 508
   store objects convert in 9 s. M3/S07.T05b applied it: `vhc-backend
   compile` writes `vfasl` objects. **Start-up is met at M3:** Hello
   0.26 s INIT (0.27 s wall, medians of 20 runs), every program
   measured under the 0.5 s budget (0.27 to 0.29 s on group A, one
   run each); on the vfasl store the walk spends 215 ms on the module
   objects (84 ms read, 131 ms run; 504 ms before), and the seven
   biggest modules are 88 ms of it (41%; 51% before); the cost is 38 s and 2.5 GB
   peak for `ghc-internal` in `make trunk-build`. Still open: finer
   dead code elimination (`-whole-program`, §9.3: on the plain store
   seven big modules were half of the load, on vfasl 41%, and Hello
   uses few of their bindings) and
   `vhc-link`'s trial load (0.24 s of its 0.34 s now). D117's
   compiler criterion is still under 2 (0.80; about 1.9 estimated
   without the trial load; reference machine, 2026-12-11: Hello 0.265 s
   wall, INIT 0.255 s, ratio 0.82, 1.90 without the trial load, range
   1.84–1.94). Lazy loading is not needed now. Carried to M5 (finer
   dead code elimination, the next lever) and M8 (`vhc-link`'s trial
   load and the D117 check in the driver).
2. **Gaps in the Scheme-checker's subset** (§2.3), found while writing
   the Scheme style guide (`STYLE.md`). **Settled by D127** (closed);
   the list is kept for reference:
    - **Pairs.** There is `list(τ)`, but no type for a pair that is not
      a list. Association lists, and what `assq` returns, cannot be
      typed: without overloading, `cdr` cannot be both the tail of a
      list and the second component of a pair. Candidates: a
      `pair(α, β)` type with its own accessors, or association lists
      as an opaque type behind `assq` and dedicated functions.
    - **Building an `opt(τ)`.** §2.3 says how an `opt(τ)` is consumed
      (refinement by a test), not how one is built: how a `τ` or `#f`
      becomes an `opt(τ)`, in particular in `(if c x #f)`, when both
      arms of an `if` have the same type. Also the list of primitives
      that return one, besides `assq` and `memq` (`hashtable-ref` with
      a `#f` default, `find`, `memp`, `assp`, …).
    - **One-armed forms.** The types of `when`, `unless`, and of an
      `if` or a `cond` without `else` (whose value is void).
    - **Refinement.** Specified for a variable tested by `if`, `cond`
      and `and`. Not specified: `(not x)`, `when`, `unless`, `cond`'s
      `=>` clause, and whether an expression that is not a variable
      can be refined.
    - **`guard`.** No typing rule; conditions have one opaque type,
      but the handler clauses and the result type are not described.
    - **`match`.** Its syntax, and whether it has a catch-all clause
      (which weakens the exhaustiveness check).
3. **`case` with no keys.** A `case` with only `else`, or only `[() …]`,
   does not check its scrutinee (D140): no key fixes its type, so it
   takes any type (Note [Holes] in `checker/infer.chr`). Open: a
   deferred constraint for it (one of `symbol`, `number`, `char`), or an
   error for such a `case`. Open, no milestone: checker work that no
   milestone needs.
4. **Library interfaces on disk.** The checker keeps the interfaces of
   the libraries it typed in memory (D141), so every run types the
   whole checked set again. Reading interfaces from files would allow
   incremental checking. Not needed before the compiler is big enough
   for it; M1 did not need it. Open: the file format, and what
   invalidates an interface. Open, no milestone: checker work, done
   when `make check` gets too slow.
5. **Dirs of the runtime in the check.** Closed (D191 (7) 14,
   M2/S01.T05, M2/S02.T01a, T02a): `vhc/runtime/` is checked with
   `--no-types`; `vhc/runtime/prims.sls` and
   `vhc/runtime/exception.sls` are trusted libraries, so runtime files
   that import them are checked. The Makefile rule is in §2.3, Scope.
6. **The primitive table on the pinned Chez.** Closed (P/S06.T04): on
   Chez 10.4.1 `(chezscheme)` adds `char-indic-break-property`,
   `cost-center-name` and `current-errno-source`, and removes nothing;
   `make-cost-center` takes an optional name; the `(rnrs …)`
   libraries, the 57 `r6rs:` names and the syntax keywords are
   unchanged; none of these names is in the tables or used, so the
   tables are unchanged. `spikes/chez-pin/prims-diff.ss`.
7. **Schema fields of type `opt(bool)`.** A field of that type in a
   `.chr` schema is reported at each use (each instance of the
   constructor), not at the import: a schema imported and never used
   gives no diag. Open: a check at the import, one error per field, as
   for `type_name` (D137). Open, no milestone: checker work that no
   milestone needs.
8. **A message for `match` on an `opt` subject.** A `match` on a value
   of type `opt(τ)` with a constructor pattern gives the general
   message (`this pattern has type pair(α, β), but opt(pair(symbol, γ))
   was expected`). A message that says to test the value first would
   help. Open, no milestone: checker work that no milestone needs.
9. **Full coercions in Core.** Coercions are summaries `(co ROLE FROM TO)`
   (D158). Open: whether Lint 3 (M7) or our desugarer needs GHC's
   structure, and the cost of a `full-coercions` plugin option.
   Carried to M7, where Lint 3 and our desugarer are written.
10. **Size of exported Core.** Names repeat the unit and module at
    every occurrence and types are printed in full. Measured in M1
    (D176, sandbox): the boot Core is 358 MB in 508 files. The externals
    (`extid` and `extdecl` entries) are 35.4 MB, 9.9%: that part is
    closed, no shared externals. The cost is the name prefix
    `(e "UNIT" "MODULE" "` of 4.9 million names: 201.7 MB, 56.3% of all
    bytes. Three modules hold 51%. `boot-check` reads, prints and lints
    all of it in 13 s and 1.9 GB, so M1 has no problem (it has no
    target). Human's decision (M1/S07 Q2 = A): the text format is GHC's
    bridge only, and our frontend makes Core values in memory. So no
    format change in M1. Options: a per-file name table (about 45% of
    the bytes, by estimate), shared types (item 22), or a `fasl` cache
    of read modules keyed by the file's hash. Human's call
    (2026-11-26, option A): no format change in M2, and the read is
    measured in M2. At M3, with `base`'s full compile, decide the
    table or shared types, and whether to build the cache. M2 numbers
    (D224): `vhc-backend` reads Classes' 99.6 MiB in 2.6 s
    CPU. That is 93% of the read of the 11 primitive modules and 29%
    of their compile. The read sets Classes' memory: compiled alone,
    Classes takes 2.03 GiB RSS, against 475 MiB RSS for Chez's compile
    of it (D223). The read's steps: bytes 3%, hash 16%, UTF-8 decode
    32%, parse 49%. The value read is 275 MiB. A `fasl` round trip of
    it gives an equal tree, in the same process and in a fresh one.
    The file is 1.2 MiB with Chez's lz4 (70.9 MiB without). A cache
    hit keyed by the hash still reads and hashes the bytes: 0.96 s,
    2.6× faster than `read-core`. With a free key (not measured) a hit
    is the `fasl-read` alone: 0.46 s, 5.4×. A miss costs the read plus
    a 6.3 s write: 3.5× a plain read. Carried to M3: M2 kept option A
    (no format change; numbers D224).
    Decided for M3 by D252 (M3/S06.T06): option A, no format change
    and no cache. On `make trunk-build` the read is 21.8-23.4% of the
    compile CPU. Compiled alone, Classes takes 2076 MiB RSS, as in M2
    (2.03 GiB), and every other module is under half of that. Carried
    to M5: the name table (B in D232) and shared types (C in D232),
    with D252's numbers as the baseline.
11. **Non-exported top-level bindings reached from other modules.**
    From M5, an exported unfolding may mention a non-exported top-level
    binding of its module. Its name is `(e UNIT MODULE OCC)` and is
    unique, but the backend interface must export the binding too.
    Open: the rule (as GHC's tidy exposes them) and what M6 fingerprints.
    Carried to M5 (the rule) and M6 (the fingerprints).
12. **Foreign "wrapper" imports.** Closed (M1/S04.T06): the label is
    the one `(lit (label … isfunction))` in the import's binding, GHC's
    `zEncode(moduleStableString ++ "$" ++ name)`; no unique (§6.1).
13. **Facts not exported.** Arity, one-shot, occurrence and CAF info of
    desugared binders are recomputed, not exported (§6.1). Open until
    M5: whether the simplifier-lite wants GHC's arity for INLINE things
    (`ug_arity` of the guidance is exported, which may be enough).
14. **Rules on local binders.** A `SPECIALISE` on a `where` or `let`
    function gives a rule on that local binder (`dsAbsBinds`), which
    the format cannot hold: for now a plugin error (§6.1). None in
    `ghc-internal` or `base`: the M1 boot export has no such plugin
    error. Open: a rule list on `info` for local binders, or the plugin
    dropping such pragmas, if user code needs them. Carried to M5,
    where the trunk tooling first exports Hackage code (group B), and
    to M7, whose desugarer meets the same pragmas.
15. **Binder multiplicities.** The format does not hold `idMult` of
    binders (§6.1). If a later Lint level (M7) or the frontend needs
    linearity, add a field. Carried to M7.
16. **Representation-polymorphic newtypes.** A newtype whose field's
    kind is `TYPE r` for a variable `r` (UnliftedNewtypes) has no
    REP for its `FIELD` and `REPARG`, so it is a plugin error (§6.1,
    D165). None in `ghc-internal` or `base`: the M1 boot export has no
    such plugin error. Open: a REP form for a variable (option B of
    D175 would also serve here), if user code needs such newtypes.
    Carried to M5, where the trunk tooling first exports Hackage code
    (group B), and to M7, whose desugarer must give such a newtype a
    REP.
17. **Superclass selectors of `~`, `~~` and `Coercible`.** Closed
    (M1/S06.T01): a `coarg` may be a tail expression (D172); the
    plugin prints the selectors' `Coercion` as `(coarg CO)`.

18. **A `spec` on a class method.** `SPECIALISE show @Int` gives a
    `spec` whose HEAD is a class-op selector (D168: every pragma is a
    request). GHC drops it as useless. The specializer (M5) must
    accept it, or skip it. Carried to M5.
19. **capi C types.** GHC's capi stub uses the CTYPE C name and header
    of each argument and result type and `const` for `ConstPtr`; only
    the declaration's header is exported (§6.1, D169). M3's stubs
    (D239) use `<stdint.h>` types that match `foreign-call`'s Chez
    types (`void *` for `Addr#` and unlifted args) with no `const`.
    They rely on C's implicit conversions for the args; the result is
    cast to its type. A `_GNU_SOURCE` prelude comes before
    `<stdint.h>`, because `HsBase.h` needs it before any system
    header. An entry with no header gets no include, a value import
    is a read, and a void result is a statement. Open until M8 (the
    stubs, D61): a header whose prototype the C compiler rejects
    under that scheme. 45 boot-library capi imports; their CTYPE
    structs are used only behind `Ptr`.
20. **Abstract tycons in the externals.** Closed (M1/S05.T01, D170):
    a tycon seen through an hs-boot file (`data T`, a class with no
    superclasses, methods or associated types, a closed family with no
    equations) is an `(extdecl (abstract NAME (TCB …) KIND))` (§6.1),
    option (a). The boot export no longer stops on abstract boot
    tycons.
21. **`unsafeCoerce#` in our desugarer.** The plugin exports its stub,
    not its compulsory unfolding (D175). Our desugarer (M7) must inline
    `unsafeCoerce#` at its uses, as GHC's does (§8.3: it is the
    identity). Open until M7.
22. **Size of repeated type arguments.** One entry, `$cfrom` of
    `Generic Extension` in `GHC.Internal.LanguageExtensions`, is 34 MB
    (10% of ghc-internal). Each `L1`, `R1` and `M1` application in it
    prints the full `Rep Extension` type again as a type argument:
    34,293 of its 34,561 `:+:` are inside its 4,106 `tyarg` forms
    (about 33.5 MB, 98.6%). Its 136 coercion summaries are only 258 KB
    (0.76%). The cost grows with the square of the type's size.
    At the M1 close it went to M2 with item 10 (a name table or shared
    types in the text bridge), and M2 kept option A (no format change,
    the human's call, 2026-11-26). M2 numbers in item 10 (D224): the
    repeated names and types compress well (Classes' `fasl`, 70.9 MiB,
    is 1.2 MiB with lz4). Carried to M3, with item 10.
    Decided for M3 by D252 (M3/S06.T06), with item 10: option A, no
    format change. Compiled alone, `LanguageExtensions` (34.8 MiB)
    reads in 772 ms and takes 788 MiB RSS. Carried to M5: shared
    types (C in D232).
23. **A source rule on a class op.** Some source `RULES` have a
    class-op head: 82 in the M1 boot export (for example `eqString` on
    `==`). GHC tries a user rule before its built-in class-op selection:
    a `BuiltinRule` is never more specific than a user rule
    (`findBest`, `ruleIsMoreSpecific`, `Core/Rules.hs:583-625`). The
    simplifier-lite must do the same. Carried to M5.
24. **Rule names are not unique.** One module can have two rules with
    one name: `GHC.Internal.Enum` has two `enumDeltaInteger` rules in
    the boot export. So no table may key rules by name: not the
    backend interface (M5) and not the rule fingerprints (D98). Carried
    to M5 and M6.
25. **Externals against their own module.** Lint 1 checks one file at
    a time. Since M2/S04.T06b, `vhc-backend compile` checks each
    importer's `extid`s and `extdecl`s against the imports' `.vbi`
    before it lowers (§9.2, "Reading the imports", D216 (8)); a
    mismatch is exit 2 naming both files, and nothing is added to
    `boot-check` (D191 (7) 13). The check works, but the boot store
    did not pass it: 55 references in 34 modules (T01's sweep) named
    binders that their defining module's Core does not have at all.
    Two causes:
    1. the plugin exports desugared Core, while an importer's
       desugarer inlined GHC's unfoldings from the optimized `.hi`,
       which name binders of the optimized module
       (`GHC.Internal.Data.Maybe.fromJust1`,
       `GHC.Internal.Text.ParserCombinators.ReadP.$wreadS_to_P` and
       `$fApplicativeP_$cpure`,
       `GHC.Internal.Text.ParserCombinators.ReadPrec.readS_to_Prec1`;
       the same class as D41). Two paths: (1) the compulsory `$dm`
       unfoldings, inlined by `simpleOptPgm` in the importer; (2) at
       `-O1`, `exprIsConApp_maybe` expands the unfolding of an
       arity-0 imported Id (a CAF). Path (1) caused the 52 (the other 3
       were `nospec`). Fixed in
       M3/S01 (D233): the plugin strips imported unfoldings before
       the desugarer runs;
    2. `GHC.Internal.Magic.nospec` is a wired-in magic id with no
       binder anywhere (GHC's CorePrep inlines it). Fixed in
       M2/S04.T06c: lowering takes it as the identity and the
       cross-check skips it (D216 (9)).
    Human's decision (2026-11-30): keep the "no binder" error. A sweep
    of the store at M2/S04.T06c (real `.vbi` files in dependency
    order, Core-only ones only to break hs-boot cycles) stopped 33
    modules on cause 1 and none on `nospec`. None of the 11 primitive
    modules was affected.
    Before the re-export, the 55 references in 34 modules were 3
    `nospec` (fine since D216 (9)) and 52 real leaks in 33 modules;
    `make extid-sweep` (11785 references checked in 508 modules) found
    the 52. After the re-export of 2026-12-02: 0 bad references,
    11832 checked in 508 modules; `boot-check` status 0, `run-check`
    status 0. Export wall time, `ghc-internal`: 149.9 s (102.0 s
    before; a `make ci` ran in parallel, so not comparable). At
    M3/S08.T00 (2026-12-12, master 3c41d3d) `make extid-sweep` found 0
    bad references again, 11832 checked in 508 modules. Not covered:
    item 42. Closed (fixed in M3/S01, D233; re-checked in M3/S08.T00).
26. **Configure constants of the boot export.** `ghc-internal`'s
    `configure` runs on this machine (D173 (8)), so its constants can
    differ from the installed GHC's: `CONST_EFTYPE` is 134 in the boot
    export's `HsBaseConfig.h` and −1 in the installed one. The
    exported Core has this machine's values built in (through CPP), so
    the runtime and the `base` overlay must agree with them, not with
    GHC's (§5.4). Open: the list of constants that differ, and whether
    the export should pin them. Carried to M3, where `base`'s IO first
    runs. Partly settled (M3/S05.T02, D243): the runtime's own
    constants come from `(vhc runtime platform)`, generated by
    `tools/rts-platform.sh`: the `CONST_*` values from
    `$(BOOT_DIR)`'s `HsBaseConfig.h` when it is there, else the
    script's fallback values (x86_64-linux); the C-header and
    `STG_SIG_*` values are fixed in the script and checked by a test.
    The constants that differ (M3/S08.T02, 2026-12-12):
    `diff "$BOOT_DIR"/dist/ghc-internal/build/include/HsBaseConfig.h
    "$(ghc --print-libdir)"/x86_64-linux-ghc-9.14.1-9def/ghc-internal-9.1401.0-20f5/include/HsBaseConfig.h`
    (`ghc` the pinned 9.14.1) gives one line, `CONST_EFTYPE`: 134 in
    the store, −1 in GHC's. The other 217 `#define`s are the same.
    EFTYPE is new on Linux: this machine's kernel headers
    (`/usr/include/asm-generic/errno.h`) have it as 134, the headers
    GHC was built with had none. So in the store `eFTYPE` is
    `Errno 134` and `errnoToIOError` gives `InappropriateType` for
    errno 134 (GHC's `base`: `OtherError`). On a kernel without
    EFTYPE no call returns 134, so nothing changes. The difference is
    accepted under D243's store's-values rule (a GHC built here does
    the same). The runtime, the
    store's cbits and `overlay/` don't use it. Closed (M3/S05.T02,
    D243): no pinning in the export; the runtime and the C libraries
    take the store's values (`(vhc runtime platform)`, the store's
    `include/` for the cbits).
27. **Pruning the boot store.** D105's step 4 keeps only the exported
    Core and the interfaces the next package needs; today the boot
    store keeps every build dir (D173 (7)). Sizes (D176, sandbox):
    `core` 359 MB, `src` 176 MB (the tree; the tarball, when kept
    there, is 34 MB more), `dist` 77 MB, `setup` 54 MB, `pkg`
    13 MB. Carried to M3, where the trunk tooling reads the store.
    What the tooling reads (M3/S06.T07c, D253): `core/`, `db/`,
    `obj/` (the default of `TRUNK_OBJ` and `RUN_CHECK_OBJ`),
    `pkg/<name>/{cbits,include}`, in `dist/*/build` the `.hi`,
    `.hi-boot`, `include/` and `autogen/` (GHC through the db,
    `overlay-export.sh`, and the C library keys, which hash the
    headers), `gen/` (`primops.txt`) and `stamps/`. `boot-export.sh
    verify` reads more: every step's outputs (the `Setup` binaries,
    the `.a` files, one object per package), and `src/ghc-9.14.1`
    must be a dir. Prune: human's choice P2 (2026-12-09), a separate
    `tools/boot-prune.sh` (`make boot-prune`, `PRUNE_ARGS=-n` lists);
    `boot-export.sh` is not changed, so no export stamp goes stale. It
    removes the src tree's contents (when `src/.done` is a sha and the
    tarball is kept) and the objects in `dist/*/build` that verify
    doesn't check. After a prune, re-export with `make boot-export` (it
    runs `boot-source` first), not with a `boot-export.sh` step. The
    human's run (2026-12-12, M3/S08): `make boot-export` (needed first:
    the plugin `.so` had been rebuilt, item 47), then `boot-prune`
    removed 547 entries, 197.1 MB; then `boot-check`, `trunk-build`,
    `trunk-check` (56 of 56) and `run-check` all status 0. Closed
    (M3/S06.T07c, M3/S08; D253).
28. **`dataToTag#` at a type variable.** `GHC.Internal.PrimopWrappers`
    has wrappers of `dataToTagSmall#` and `dataToTagLarge#` that apply
    them at a type variable, so lowering can't tell whether the type
    is a box (§7.3 "Saturated primops"): an internal error today, the
    only one in the boot store (M2/S03 sweep, 508 modules). With
    transparent boxes, `data->tag` on a fixnum can't tell an `Int` from
    a nullary constructor. Carried to M3: a rule is needed before
    `GHC.Internal.PrimopWrappers` compiles.
    Decided by D229 (M3/S04.T03): at a type variable the op is the
    prim (§7.3 "Saturated primops"), and `GHC.Internal.PrimopWrappers`
    compiles. Closed (M3/S04.T03, D229, D240): the §11 row on
    `dataToTag#` at a type variable.
29. **Derived `Eq` on a sum with fields.** GHC's derived `==` for a
    type with several cons, one of them with fields, has an
    unreachable branch that calls
    `GHC.Internal.Control.Exception.Base.patError`. That module is not
    one of the 11 primitive modules, so in M2 the program does not
    compile ("no interface for …"). Enums, one-con products and a
    derived `Ord` alone are fine. The run programs give such a type a
    hand-written `Eq` (D220). Carried to M3, with `base`.
    Closed (M3/S06.T05, D250): `tests/run/main/Show.hs` has a derived
    `Eq` on a sum with fields and compares values with different
    cons; its Core calls `patError` at `-O0` and `-O1`. It is `ok` in
    `make trunk-check` at both levels on the boot store, and
    `tests/unit/run-main.ss` checks the Core shape in `make test`.
30. **Rewrite rules at `-O1`.** With rules on, a list literal becomes a
    call to `GHC.Internal.Base.build`, outside the 11. The run programs
    export at `-O1 -fno-enable-rewrite-rules` (D220). Carried to M3,
    with `base`. Closed (M3/S06.T05, D250): `tests/run/main/Lists.hs`
    at `-O1` (rules on) calls `GHC.Internal.Base.build` in its Core. It
    is `ok` in `make trunk-check` at both levels on the boot store, and
    `tests/unit/run-main.ss` checks the Core shape in `make test`.
31. **`quotInt#` by zero.** The runtime raises "divide by zero"
    (§8.3); GHC traps (SIGFPE) and the process dies. So that line of a
    run program's `.expected` can't be checked against GHC (D220).
    Closed (M2/S07.T01, D225): listed in §11.
32. **`case` dispatch on big types.** S2 (D221) kept the `eq?` chain
    on `record-rtd`. At K = 20 a fixnum tag with a balanced tree wins
    on predictable or late-skewed streams (uniform 3.31 → 1.90 ns
    per element, skewed to the last con 5.01 → 2.17) and loses on a
    uniform random one (8.41 → 12.82). These are gross numbers,
    with the loop floor of 1.42 ns. The tag can live in the rtd, not
    in the object. The rtd is then a subtype made with Chez's
    undocumented `$make-record-type-descriptor`. Objects don't
    change, so §8.1 holds, but it is an internal-variant change with a
    portable fallback. A tag field in the object adds 16 bytes to
    every con with an odd number of fields and is no faster. Coordinator's call (2026-12-01, not
    the human's): carried to M3. M3 (M3/S07.T08, D260): K counts
    the record constructors, the only ones in the chain (nullary ones
    are fixnums). Group A's only type with K ≥ 12 is veritas's
    `ITrm` (12); `Attribute_Value` has 3 records of 24 constructors,
    anna's `Flag` 5 of 15; none has K ≥ 20. Codegen tests only a
    `case`'s own arms, so chains are short: of `ITrm`'s 121 sites,
    103 have 1 test and only 15 have 5-11. Dynamic counts
    (`profile.sh --gen`, slow mode, unprofiled MUT): veritas 1,380,000
    dispatches on K ≥ 12, 3,440,000 failed tests; anna none. At D221
    (1)'s 0.19 ns per failed test (predicted branches, a lower
    bound), all record chains cost 0.0068% (veritas) and 0.092%
    (anna) of MUT; a tree on K ≥ 12 could save at most 0.0003%. Worst
    case, D221 (1)'s biggest tree gain (2.8 ns) on every record
    dispatch: 0.23% and 1.83%. Under the M2 bar: carried to M5, with
    the tag-in-rtd tree or a hybrid (tree when a chain has ≥ 5
    tests) to be tried again if bigger programs have long chains on
    hot paths.
33. **Thunk slot reads and the runtime's level.** A thunk's code reads
    its slots with the runtime's `thunkN-sJ`, which keep a
    `$sealed-record?` check because the runtime is built at level 2.
    S2 (D221): unsafe accessors in the code (`record-accessor` on the
    quoted thunk rtd) gain 5% on a thunk3 force and 9.1% on a
    thunk8 (8.7–11% across runs; not a stable 10%), and tie codegen to
    the
    thunk layout; the runtime built at level 3 gains 5.5% / 13% with
    no codegen change, but drops the runtime's checks (§9.1 debug
    mode). Carried to M3: decide the runtime's optimize level and
    whether codegen reads slots itself. M3/S07.T06 (D258): group A
    with the runtime at level 3 against level 2 (trunk objects and
    programs at level 3 in both), slow, 1 warm-up and 5 rounds,
    pinned: anna +9.4%, infer +3.4%, prolog +2.8%, rewrite +5.1%,
    veritas +6.2% (geometric mean +5.4%), no ranges disjoint. Under
    the M2 bar: carried to M5. As D221 (3) (5.5% / 13% on the micro
    kernels). anna's 9.4% is near the bar, its ranges overlap. Reference
    machine (human, 2026-12-11, M3/S07.T09): anna +5.7%, infer +0.4%,
    prolog +8.3%, rewrite +5.9%, veritas +3.1% (geometric mean +4.7%);
    the ranges are disjoint on all but infer, none reaches 10%: the
    carry to M5 stands. anna is no longer near the bar; prolog is now
    the closest (+8.3%, disjoint ranges; sandbox +2.8%). The gains
    moved a lot between the two sessions (anna 9.4 to 5.7, prolog 2.8
    to 8.3, infer 3.4 to 0.4), more than the ranges inside one
    session, so disjoint ranges in one session do not prove a
    repeatable gain.
34. **Alias CAFs.** A top whose rhs is a var with no args (`f = g`,
    own or imported `g`) or a pap of a primop (`p = (+#) 1#`) is a
    CAF (`pap-kind` in `(vhc backend rep)`, D216 (2)), so each call
    is `whnf` + `apply1`. S2 (D221): 3.84 ns per call step against
    1.50 calling the target and 2.04 with an eta lambda top (61% /
    47% faster). Calls from the same module of a bare-var alias (a
    var, a type app or cast of one, an erased worker of one): done in
    M2/S06.T01e, lowering calls the target and the top stays a `caf` in
    the `.vbi` (§7.3 *Top-level bindings* item 5). Carried to M5:
    calls from other modules, which need the top's interface kind to
    change, a contract change (M5: the simplifier, or an
    eta-expanding `top-kind`); and alias tops that are paps, of a
    primop (`plusOne = (+#) 1#`, S2's `AliasP` row) or of an imported
    fun (`p = M.f x`), in any module: a call of one would inline its
    rhs's args at the call site (M5, the simplifier).
35. **`apply-fn` and wrapper PAPs.** S2 (D221): `apply-fn` with 5
    args costs about 9.5 ns over a known call (a rest list, 80 bytes),
    and a wrapper PAP (more than 4 args captured, or more than 8
    params) 41–43 ns and 270–350 bytes per build and call, about 5× a
    table PAP. Carried to M3: fixed entries past `apply4`, or a bigger
    PAP table, if group A's code makes such calls often.
    M3/S07.T07 (D259): on group A (T04b's profile, D256),
    `apply-fn` calls past `apply4` per run: anna 20,115, infer 203,
    prolog 238, rewrite 3, veritas 80,006. Wrapper PAPs (`pap-rest`): 0
    on all five. At 9.5 ns a call that is at most 0.005% of MUT
    (veritas 0.76 ms of 14.9 s); table PAPs are 0.03–1.2%. Far under
    the 10% bar even at 10× the cost: no `apply5`… and no bigger
    table. Carried to M5: look again if group B makes such calls.
36. **Int fast path in the runtime.** S3 (D222) tried two runtime
    bodies. Int# `+ -` with no wrap test on fixnum args (`nowrap`)
    gain 8.5–11% on int-only loops, 10.5% on treejoin inserts against
    today's runtime (10.7% against today's runtime at the same
    score), 1–2% on knights, but make treejoin lookups slower (+5 to
    +9%, lookup.rand +7.5% with disjoint ranges). A mixed result, so
    it is not an S06 task. `fixnum?`-guarded quot, rem and shifts gain
    0.5–8.5 ns per op, but no kernel. Both need the runtime built with
    `cp0-score-limit` 40, which also changes what else Chez inlines.
    The guarded bodies also need a slow path through a fixed symbol,
    set with `#%$set-top-level-value!`, a Chez internal. The
    documented `top-level-value` costs 7–9 ns and 16 bytes more per
    slow call. Carried to M3: whether real code (group A's `Int`
    programs) gains enough to pay for that; `nowrap` first. M3/S07.T06
    (D258): Int `+ -` calls on group A per run (S2 profile,
    exact, D256 (4)): anna 21.9M, infer 1.1M, prolog 32.6M, rewrite
    15.0M, veritas 36.5M. At 20 ns a call, far above D222's per-op
    costs, that is at most 0.2–4.9% of MUT; at the 0.2 ns a call `nowrap` saves,
    at most 0.05%. It can't reach the M2 bar on group A: carried to
    M5 (Int-heavy programs of groups B and C), not measured. `nowrap`
    keeps Int semantics: its fast branch takes only fixnum + fixnum,
    whose sum always fits in Int#, and gives what the wrap gives. Its
    cost is `cp0-score-limit` 40 for the whole runtime build, which
    changes what else Chez inlines: 12 more `primops-int` exports
    (the carry ops, `plusWord2`, `timesWord2`, `mulIntMayOflo`,
    `byteSwap32`, left and logical shifts; `whnf` and `apply` not
    checked).
37. **Slow-path cost of 64-bit values.** S3 (D222): a value at or
    above 2⁶⁰ is a bignum, so hash mixing, FNV and SWAR code run
    30–130× plain fixnum code and allocate 60–255 bytes per step;
    each `indexWord64Array#` of such a word allocates 16 bytes, and
    `not#` of any word gives a bignum. Open: a cheaper wrap (fewer
    bignum ops), limb arithmetic for `*`, or another `Word64#`
    representation, if group B's `b-vector` or `b-aeson-generic`
    spend much time there. Carried to M5, where group B (`b-vector`,
    `b-aeson-generic`) runs on the trunk (coordinator's call).
38. **`%rtd` at expand time.** S6 (D223): each `(%rtd …)` use runs
    `make-con-rtd` while Chez expands the module (Classes: 92,970
    uses, 87 distinct). Caching the rtd by uid, or one binding per
    rtd, gives the same `.so` and saves at most 1% of Classes' compile
    (sandbox; nothing in the reference run: 3.5% slower, overlapping;
    on Types 1.8% in one run, 0% in
    another): expand is about 7% of the compile. Kept as it is.
    Open: look again if expand's share grows (more data types per
    module, M3's `base`). Carried to M3 (`base`'s modules; coordinator's
    call). M3/S07.T07 (D259): Chez's pass timing on the heaviest store
    modules (`spikes/s6-compile/m3-expand.sh`): expand is Classes
    7.0% (92,970 uses, 87 distinct, as at M2), TH.Syntax 3.7%, Types
    3.4%, TH.Lift 2.6%, `base` GHC.RTS.Flags 3.0% of the compile (set
    4.3%; over the untimed `chez` phase the shares are about the same:
    Classes 7.0%, the others 2.6–3.4%; medians of 3, pinned). Caching by uid keeps the `.so`
    the same, so it saves at most expand's time: under 10% on every
    module, not tried. Carried to M5: look again if a module's expand
    share passes 10%.
39. **One huge binding.** S6 (D223): Chez compiles each define of a
    module separately, and over a module the cost adds up per define
    (Classes: the defines after the first 4000, compiled alone, take
    1.04× the CPU and 1.00× the allocation they add to the whole
    module). Inside one form the cost grows faster than its size: a
    gen-program library of 30,000 functions, one form, costs 28×
    one of 3,000 (`cp0` default). A single huge Haskell binding is
    one form. Carried to M5 (derived instances, big literal tables;
    coordinator's call): split such a top if it shows.
40. **Fixities and "declared infix" in Core.** Core holds no fixity
    (D219). So `vhc-run` prints an operator con with two fields infix
    at `infixl 9`, and a con declared infix with backticks prefix.
    GHC's `NonEmpty` (`infixr 5`) prints differently. A fixity mark on
    cons would be a Core format change (§6.1). Integer and Natural
    print as their cons (D219). Carried to M3, where `base` gives real
    `Show` instances: decide whether `vhc-run` still needs its own
    printer (coordinator's call). From M3/S05.T05, `vhc-run --main`,
    and from M3/S05.T06 `vhc-link`'s executables, run `main`, whose
    output goes through `base`'s `Show` (D247, D248).
    The NAMEs printer stays for hand-written Core and `tests/run/hs`
    (D226 (10)). Closed (M3/S05.T05, M3/S05.T06; D226 (10), D247, D248).
41. **The loader trusts the root's `extdecl`s.** `vhc-run` doesn't
    check the root's `extdecl` tycons against the loaded `.vbi`s
    (M2/S05.T03 note). A stale import can change a layout the printer
    reads: undefined behaviour with the internal prims at level 3.
    `compile`'s cross-check (D216 (8)) covers compile time only.
    Carried to M3 (the trunk tooling's rebuild order), or to M6
    (fingerprints) if M3 doesn't need it (coordinator's call).
    M3/S06.T01a: `trunk-build`'s package stamp holds its deps'
    stamps, so a rebuilt package rebuilds its dependents and one
    store stays consistent (D249). The loader still trusts the root's
    `extdecl`s. Carried to M6 (fingerprints; M3's rule: D249's package
    stamp).
42. **Imported unfoldings the plugin does not strip.** D233 strips
    them at `HsVar` sites. Two uses of an imported unfolding have no
    `HsVar`:
    1. a `case` on a nullary imported pattern synonym at `-O1`.
       `dsHsConLike` looks the builder up by name with
       `dsLookupGlobalId` (`HsToCore/Expr.hs:888`), so the Id comes
       with its unfolding and `exprIsConApp_maybe` can expand it
       (`SimpleOpt.hs:1385-1391`). Known trigger. Not in the boot
       store (the extid-sweep is clean). A fix: in the plugin's walk,
       rewrite a nullary imported `PatSynCon` occurrence to an `HsVar`
       of its builder, with the unfolding stripped
       (`VHC.Export.Strip`);
    2. the DFun branch of `exprIsConApp_maybe` (a `case` on an
       imported dictionary). No known trigger.
    Either can bring back item 25's leak: an extid naming a binder of
    the optimized module. Open. Watched in M3: `make extid-sweep` and
    the backend's cross-check report it. If a `trunk-check` program or
    `base` hits it in M3/S06, S06 fixes it; otherwise carried to M5
    (group B). (Coordinator's call, 2026-12-02.) Not hit in M3: at
    M3/S08.T00 `make extid-sweep` found 0 bad references,
    `trunk-check` was 56 of 56 ok, and group A builds on the trunk.
    Carried to M5 (group B; the coordinator's rule of 2026-12-02).

43. **`unpackCString#` without raw memory.** A string literal is an
    immobile bytevector, and `unpackCString# "…"#` reads its bytes
    back through the `Addr#` with `foreign-ref` (§8.3). The old
    M3/S04.T06 planned a fast path: a saturated `unpackCString#`,
    `unpackCStringUtf8#`, `unpackAppendCString#` or
    `unpackFoldrCString#` of a literal lowers to a runtime helper that
    builds the list lazily from the bytevector (one lazy cell per
    step, as `base`'s loop), and `cstringLength#` of a literal folds.
    It is not needed for M3's "done when": the M2 path works. Speed is
    measured in M5. Carried to M5 (human, 2026-12-04, M3/S04
    re-detail).

44. **The rest of §8.9.** M3 has the minimal set (D254): the `+RTS …
    -RTS` split, `-s[<file>]`, `--info` and `-?`; every other option is
    an error. Missing: the `GHCRTS` environment variable;
    `-with-rtsopts` and the `-rtsopts` gate (every exe takes `-s<file>`
    today); D84's table, each option's form checked against the pinned
    user's guide (in M3 tuning options are errors, not ignored); `-S`,
    `-t`, `-T` and `GHC.Stats` (`getRTSStatsEnabled` is 0 even under
    `-s`); `-K`, `-C`, `-M`, `-A`, `-N`; `--install-signal-handlers`; in
    `-s`, the per-generation rows, bytes copied, slop, fragmentation
    and an exact residency. Milestone (human, 2026-12-10): M8, where
    the driver links executables (`-rtsopts`, `-with-rtsopts`); `-N`
    in M12. `-K` in M4 (D125; human, 2026-12-10); `-C` and
    `--install-signal-handlers` in M4 (D264; human, 2026-12-12). M5
    checks whether group B needs any of it sooner. Carried to M8.

45. **Static data in hs-boot cycles.** M2's loader has no
    placeholders: static data on both sides of a cycle is the error
    "cycle with static data" (§9.1, D218). Still so in M3. No M3
    program hits it: `trunk-check` (56 of 56) and `run-check` load
    with no static cycle (M3/S08.T00). Coordinator's call (M3/S08):
    carried to M5 (group B).
46. **The "unsupported in M2" diags** (§7.3; D191 (7) 6 as amended by
    D205, D192 (3), D210): string `alit`, SIMD, a con of a type whose
    kind gives no rep, `unsafeCoerce#` across reps. None is hit by
    the boot store or the M3 programs. The message still says "M2".
    Coordinator's call (M3/S08): carried to M5 (group B), where the
    wording is fixed with the first real hit.
47. **The export key holds the built plugin's sha.** `boot-export.sh`
    keys the `ghc-internal`, `ghc-prim` and `base` steps on the sha256
    of the plugin `.so` (`tools/boot-export.sh` `stamp_key`; D173's
    recipe). A rebuild of unchanged plugin source
    can give another `.so`: the one of 2026-12-08 differs from the one
    of the 2026-12-02 export, though `plugin/` has not changed since
    4c6e8ba (before that export). So `verify`, and with it
    `boot-check` and `boot-prune`, calls the store stale ("an input
    changed", M3/S06.T07c) until a re-export. Coordinator's call
    (M3/S08): open, no milestone.

## 15. Decision log

| # | Decision |
|---|---|
| D1 | (Amended by D64.) Compiler written in Scheme R6RS (Chez); no bootstrapping; Chez is the only user requirement (qualified by D45: C compiler for packages with C sources) |
| D2 | Frontend and most of the backend in YCHR, compiled to Scheme; CHR used where it pays off (superseded by D25 and D35) |
| D3 | (Detailed by D88.) Core: GHC-compatible System FC as far as practical; GHC Core exporter plugin; erased lower IR as the backend contract |
| D4 | GHC's own `ghc-prim`/`ghc-internal`/`base` compiled from source, primops and RTS functions implemented in Scheme, overlay of replaced modules, GHC version pinned |
| D5 | Exact 64-bit `Int#`/`Word#` |
| D6 | `Char#` is a fixnum code point |
| D7 | (Amended by D85: automatic specialization is required.) Optimizations: simplifier-lite (known constructors, known dictionaries, inlining, `RULES`, `SPECIALISE`), demand analysis, worker/wrapper, cheap eagerness |
| D8 | (Extended by D89: strict and unpacked fields.) Data representation: nullary constructors as fixnum tags, records without tag field for constructors with fields (mutable fields for write-back), transparent boxes, `(:)` as Scheme pairs and `[]` as `'()` |
| D9 | (Refined by D57, D97, D122, D123. Amended by D212: write-back is at the forcing `eval` of the field binder, not at the read.) Thunks: free variables stored in the thunk (one record type per count, common parent), cleared at entry; blackholing with owner; update list threaded through the thunks; async exceptions → resumption (as GHC), capture only at delivery; write-back of evaluated thunks at `case` (revised 2026-11-08; replaces "re-evaluation by default") |
| D10 | (Clarified by D123: results in WHNF.) Functions are plain Chez procedures; eval/apply with arity masks; PAPs are closures |
| D11 | (Amended by D93: timer interrupts, not engines; extended by D103.) Concurrency fully in scope; M:N model, one capability first (engines + one-shot continuations), `-threaded` later (M12, D77) |
| D12 | Undocumented Chez primitives allowed, confined to one library with portable fallbacks |
| D13 | (Amended by D78, D79.) Per-module compilation with two-half interfaces and per-declaration fingerprints; whole-program release mode via `compile-whole-program` (detailed by D42, D43) |
| D14 | One typechecker CHR session per module; interfaces are the only channel between modules |
| D15 | (Amended by D68.) In the typechecker, one constraint per declaration; bodies are terms; lazy loading of imported declarations (Scheme loader, also called from CHR), instances loaded by class |
| D16 | (Amended by D70.) AST schema defined as YCHR `chr_type`s, Scheme constructors generated from it |
| D17 | Diagnostics carry GHC error codes; messages are our own |
| D18 | (Old numbering.) Milestones M1 (backend, from GHC Core) → M2 (frontend) → M3 (self-sufficiency) → M4 (TH) → M5 (`-threaded`), with the frontend spike S1 in parallel with M1 (amended by D23; superseded by D32) |
| D19 | Template Haskell on the roadmap; compiled modules must be loadable into the compiler process (detailed by D48) |
| D20 | YCHR compiles CHR lists to Scheme pairs, giving one term representation from the parser to Chez (implemented in YCHR on 2026-11-10, #105) |
| D21 | (Run time defined by D100; aggregation by D117.) Performance target relative to GHC `-O1`: S ≥ 2 · max(R, 1) and R ≤ 5 (replaces "10× faster to compile, ≤ 4× slower to run") |
| D22 | (Amended by D42, D79.) Modes `-O0` (no optimizations, no target), `-O1` (default, the target applies), `-O2` (whole-program release mode) |
| D23 | (Old numbering.) M1 is a product ("GHC frontend + Chez backend", with a GHC API driver, M1g); decision gate G1 after M1 and S1; M2–M4 optional, motivated by new developers' experience, independence from GHC versions, type-level code and YCHR research; M5 independent of G1 (superseded by D32) |
| D24 | (H9 added by D85, H10 by D99, H11 by D104.) The performance target rests on explicit hypotheses H1–H8, each with a measurement and a fallback; step 0 (GHC phase profile on the suite) defines per-phase time budgets |
| D25 | (Amended by D35.) YCHR only where CHR makes sense: the typechecker, plus phases where the indexed constraint store brings measured value; plain Scheme everywhere else (parser, renamer by default, desugarer, Core passes, backend). Shared data representation: `chr_type` values compiled to Scheme records, lists to pairs. Core is Scheme records and never enters CHR |
| D26 | Name: VHC, the Vesontio Haskell Compiler (rejected: yhc, which was the York Haskell Compiler; VHS, which clashes with the `vhs` tool; BHC, which is the Basel Haskell Compiler) |
| D27 | GHC 9.14.1, pinned exactly (patch upgrades are deliberate too) |
| D28 | Platforms: 64-bit only; x86_64-linux first, then aarch64-linux and aarch64-darwin; Windows out of scope for now |
| D29 | (Amended by D53; extended by D89: arity after flattening unboxed tuples.) Logical arity counts zero-width parameters; a zero-width parameter is dropped only where this preserves arity, otherwise it becomes a dummy argument (`IO a` is a 1-ary procedure); lowering saturates every primop |
| D30 | No initial `Integer`/`Natural` overlay: the native bignum backend on `ByteArray#`; Chez bignums later, only if measured to pay off |
| D31 | (Old numbering.) GHC-path product interface: `vhc-ghc`, a GHC-compatible shim used via `cabal -w`, delegating non-Haskell work to the real GHC and failing on anything unrecognized; static way only; `.hi` written from typechecker output; backend half of the interface in a `.hi` extensible field; Chez objects wrapped in genuine ELF / Mach-O objects (own writer) inside Cabal's archives; executables built by concatenating Chez objects; supported cabal-install range tested in CI; validated by spike S8 (parked by D32, Appendix A) |
| D32 | (Numbering before D77: its M7 is now M12, its M8–M11 are M7–M10.) Roadmap (replaces D18, D23): trunk M1–M7 (backend and runtime, driven by the GHC exporter plugin; old M1a–M1f and M5), feasibility checkpoint F after M6 with S1, then M8 (own frontend), M9 (first Chez-only product, `base` from GHC Core), M10 (TH), M11 (`base` by our frontend). The choice is exclusive: the GHC-as-frontend product (old M1g, D31) is parked (Appendix A) and not revived even if F fails; a failed F relaxes the target and VHC continues as a research project. F also decides YCHR vs plain Scheme for the typechecker. Motivations: new developers' experience, independence from GHC's tools, YCHR research |
| D33 | (Corrected by D75.) `State#` variables kept in the IR as zero-width variables, erased only by codegen, so effect order is a data dependency; `prim` nodes carry GHC's primop attributes (`effect`, `out_of_line`) from the pinned `primops.txt.pp`; cheap eagerness only for primops whose effect is `NoEffect` and that are not `out_of_line`; foreign calls always `ReadWriteEffect` |
| D34 | (Numbering before D77.) (Extended by D37, D50, D66 and D73.) Milestones are numbered M1–M11 (replacing the T/C names of D32's first draft): M1–M6 trunk, M7 `-threaded`, F checkpoint, M8 frontend, M9 first product, M10 TH, M11 `base` by our frontend |
| D35 | YCHR is used for the Haskell typechecker only (and for the Scheme-checker, a developer tool); every other compiler phase is plain Scheme, for performance (amends D25: no other phase moves to YCHR by measurement) |
| D36 | (Amended by D71, D74: algebraic types are read from the generated schema; extended by D89, D127; amended by D128: no graduality, `any` is an opaque type and is never declared on project functions; amended by D152: exhaustiveness and redundancy in Scheme.) Scheme-checker: HM type checker for the compiler's Scheme subset, written in YCHR with a Scheme driver; functions, algebraic types, parametric polymorphism, YCHR-style graduality with explicit `any`, exhaustiveness on a project `match` macro; no overloading (one opaque `number`, `eq? : α α → bool`); project functions inferred, no signatures; the checker declares only primitives, algebraic types (AST types read from the `chr_type`s) and `any` signatures; `opt(τ)` for `#f`-as-nothing with refinement by tests; opaque `datum` for s-expressions; source subset checked, typing rules for project macros; mutation with the value restriction; the runtime excluded or opt-in; a required CI check from M1 |
| D37 | (Numbering before D77.) (Amended by D73.) Roadmap additions: M0 = the Scheme-checker, a milestone of its own before M1; optional M12 (renumbered M13 by D50) = YCHR compiled by VHC, removing GHC as a developer dependency |
| D38 | (Refined by D57; extended by D109.) The update list belongs to the Haskell thread (head in the thread record, saved and restored on context switch), cached by the capability in one location (a top-level variable with one capability, one per capability under M12); `catch#` records the head, delimiting the thunks updated to re-raise (synchronous) or frozen (asynchronous); blackholes name the owning Haskell thread |
| D39 | (Explanation corrected by D119; numbers and cause by D182. Amended by D223: the trip stays at Chez's default.) Parallel builds use a pool of persistent worker processes (`-jN`), one module at a time per worker; the compiler is single-threaded within a process; YCHR session thread safety no longer required; larger `collect-trip-bytes` in compiler settings. Measured 2026-11-09 on Chez 10.3: 4 threads 1.65× (2.0× with 64 MB trip bytes), 4 processes ≈ 3.5× |
| D40 | (Amended by D56, D114, D175.) Core format carries GHC's optimization facts in GHC's encoding (inline pragmas and activations, `NOINLINE`/`OPAQUE`, stable unfoldings with guidance, `DFunUnfolding`s, rules from IdInfo and `mg_rules`; `SPECIALISE` as binding plus rule); our desugarer produces the same; built-in rules reimplemented as needed (list derived in M5); simplifier-lite runs GHC's phases 2, 1, 0 with GHC's activation semantics, at least one traversal per phase, more iterations only while the target holds (replaces "a single pass or a small fixed number") |
| D41 | (Amended by D91: desugared Core has join points, demoted by the plugin; by D114: imported `SPECIALISE`.) Only desugared Core is ever exported; optimized Core is not supported, not even for comparisons. The shipped `base` (M8–M9) comes from desugared Core, built with `-O2` (D42) since users do not pay for its compile time |
| D42 | (Amended by D79: whole-program compilation is `-whole-program`, not `-O2`.) `-O2` means "I accept slow compilation": `-O1` with more simplifier iterations per phase (per module, so libraries too), plus the whole-program pass for executables; the targets do not apply to it. The shipped `base` is built with `-O2`, with no `base`-specific setting (amends D22) |
| D43 | (Amended by D72, D73, D78, D79.) Whole-program compilation only in `-O2`: Chez's `compile-whole-program` (with M8) plus candidate closed-world passes on the lower IR (cross-module specialization first, calling-convention changes, closed-world dictionaries, use-based representations, unreachable CAFs, known calls), each added only if it measurably improves R, after M8; `-O1` cross-module optimization only through interfaces |
| D44 | (Amended by D83, D85: a seventh category; by D104: an eighth; by D117: S over group B only; detailed by D178: pinning, vendoring, output; vendoring amended by D180; group A detailed by D181, group B by D184, group C by D186.) Benchmark suite in three groups: A small programs (nofib `spectral`/`real`), B real projects with run workloads in six categories (`Generic` + aeson application, type-level web server, large monomorphic code base, lens-heavy, many small modules, aeson `Generic` encode/decode), C compile-time regressions (no target); specific B projects chosen later; pinned versions, output checked against GHC, target over A and B; step 0 re-run on the suite before M1 |
| D45 | (Amended by D60.) Packages with C sources need a C compiler to build; no Scheme replacements of packages' C code (too much maintenance). One mechanism from M1 on: per-package shared library loaded with `load-shared-object`. Executables ship their dependencies' shared libraries and need only Chez to run; shipped boot packages include their native parts, compiled on our side per platform; `ghc-internal`'s Cmm is covered by runtime RTS functions. Goal 4 reworded accordingly |
| D46 | No Scheme interoperability for user code (no `foreign import scheme`): the Scheme ecosystem is small; the only foreign interface is GHC's |
| D47 | Package management (M8): `vhc` with a GHC 9.14.1-compatible command line via `cabal -w vhc --with-hc-pkg vhc-pkg`, rejecting anything unrecognized; `vhc-pkg` as the subset of `ghc-pkg` Cabal uses; static way only; our interface files with the `.hi` extension; Chez objects wrapped in genuine ELF / Mach-O objects; executables by concatenation; own `Project Unit Id` (`ghc-9.14.1-vhc`) for a separate store and unit ids, and own build directory (`dist-vhc`) since Cabal's local build directory ignores the ABI tag; supported cabal-install range with CI; spike S8 reinstated before M8 |
| D48 | (Corrected by D75: `Quasi` methods are `foreign import prim` imports; amended by D120: the session is quiescent when they run.) Template Haskell (M9) runs in-process in the compile worker: splice dependencies' compiled objects are loaded, the splice is compiled by our pipeline and run; its `template-haskell` AST value is converted directly to our AST (no serialization); `Quasi` is a VHC instance whose methods are `ccall` imports mapped to compiler procedures; unit ids in library names keep namespaces apart; a crashing or looping splice only takes down its worker |
| D49 | (Amended by D54, D78, D102, D111.) Interactivity (goal 7; REPL in M9, renamed "in-process evaluation"; live reloading in M11 by D50): a REPL running the same native code as compiled programs (no bytecode interpreter), with GHCi's features minus the debugger, `expeditor` line editing, Ctrl-C as an async exception, `:sprint`, `:reload` via the incremental machinery, `--interactive` for `cabal repl`; live reloading in `-O0 -flive`: top-level bindings behind mutable variables, reload applied only if type-safe (changed bindings keep their types, data types and classes unchanged), at a safe point with all green threads paused, old code finishing in its version; code replacement decided by spike S9; a Scheme-level developer REPL from M2 |
| D50 | (Numbering before D77.) (Amended by D73.) Live reloading is its own milestone, M12, after M10 (it builds on the REPL but is needed by neither the REPL nor TH); YCHR compiled by VHC moves to the end as M13, optional and low priority |
| D51 | (Amended by D82.) The backend interface grows with the trunk: per-module compilation and a minimal backend interface (arity, data representation, tag tables) from M2; unfoldings, rules, strictness signatures and inline pragmas from M5; M6 is recompilation avoidance only (fingerprints, used-fingerprint tracking, rebuild decisions). Rejected: whole-program test builds before M6 (would measure R with optimizations `-O1` does not do), M6 before M5 (delays S7) |
| D52 | Worker/wrapper stays on the IR: a split function is a worker plus a wrapper under the original name with the logical arity; its W/W signature is exported in the backend interface; known saturated calls, in any module, are rewritten on the IR to call the worker (fields of a known `con` selected directly). The simplifier-lite inlines only data constructor wrappers, small and `INLINE` functions. CPR and unboxed `Double` arguments are candidates to be measured. Rejected: demand analysis and W/W on Core as GHC (needs another simplifier traversal; analysis on typed Core) |
| D53 | (Amended by D79: read `-whole-program` for `-O2`; clarified by D101; amended by D207: a join may drop every zero-width parameter and be 0-ary.) Zero-width parameters are dummy arguments, except in functions whose calls are all known and saturated: W/W workers, non-escaping local functions and join points, and at `-O2` top-level functions with all callers known; there they are dropped, keeping at least one parameter. Exported top-level functions always keep their dummies (amends D29, whose "where this preserves arity" never applies) |
| D54 | In `-O0 -flive`, calls through a top-level binding's indirection are unknown calls (`apply`), so a reload may change a binding's arity (function vs CAF) as long as its type is unchanged; only home-package modules compiled with `-flive` can be reloaded live, anything else requires a restart (amends D49). Rejected: arity in the reload check (eta-reduction would force restarts) |
| D55 | (Amended by D72, D78, D79: no `.wpo`; the artifacts come with `-whole-program`.) `-O2` artifacts: only modules compiled at `-O2` emit a `.wpo` file and their serialized lower IR; the whole-program pass covers the `-O2` part of the closure, `-O1` modules are linked as separately compiled libraries; with Cabal, dependencies built at `-O2` (separate store entries); `.wpo` and IR are extra blob kinds in the ELF / Mach-O wrapper; the shipped `base` includes them. Rejected: always emitting them at `-O1` (cost on S), storing Core and re-lowering at link time |
| D56 | GHC's initial phase is merged into phase 2, which counts as phase 2: `[2]` activations are active in it, initial-phase-only activations (`[~2]`) never fire (with a warning), and rules are tried before inlining at each call site (so `NOINLINE [2]` still lets rules fire first). Checked in M5 on group A and S7; fallback: a real initial phase (four traversals minimum). Rejected: counting the merged phase as both initial and phase 2 (inverse rules split at phase 2 would loop) |
| D57 | (Clarified by D122: the resumed state for other threads.) Delimited continuations (`prompt#`, `control0#`, M4) in the runtime with a per-Haskell-thread metacontinuation (Racket CS's design: prompts run in an empty Chez continuation, `control0#` captures with `call/cc` and pops frames up to the tag); capture fails across a thunk under evaluation or an STM transaction, as GHC. Async resumption keeps one shared `K` per delivery, which also captures the metacontinuation, with **re-freeze on update** (a resumed thunk's update re-freezes outer thunks frozen with the same `K` with the continuation at that point, so frozen work is never replayed). Resumed computations and resumed `control0#` continuations share one context-splicing rule (update list, handler frames inside the region, mask state); handler frames record update-list position and metacontinuation depth. Validated by spike S10 (refines D9, D38). Rejected: waiting for a Chez-native primitive (issue #746, open with no response; SRFI 248 has no tags), naive `call/cc` composition, per-thunk prompts (normal-path cost) |
| D58 | Atomic primops on `MutableByteArray#`/`Addr#`: trivially atomic with one capability; under `-threaded` (M12), inline bytevector and foreign-memory CAS and fetch-and-op primitives contributed to Chez upstream; fallback until released or if not accepted: a runtime C helper library (`__atomic_*`) via `foreign-procedure`, shipped per platform (D45). Rejected: a striped lock table (not atomic with respect to C code, false contention) |
| D59 | No IO-manager overlay: `rtsSupportsBoundThreads` selects `base`'s path; with one capability the scheduler implements `waitRead#`/`waitWrite#`/`delay#` (timer queue on the monotonic clock, `poll` with timeout 0 when threads are runnable, otherwise until the next timer); under `-threaded`, `base`'s own epoll/kqueue manager runs unmodified (overlay as fallback). Signals via `register-signal-handler`, acted on at safe points; GHC's defaults (SIGPIPE ignored, SIGINT → `UserInterrupt` to the main thread, second SIGINT terminates); `stg_sig_install` in Scheme, handlers via `base`'s `GHC.Internal.Conc.Signal` (amends D4's overlay list) |
| D60 | (Amended by D61, D76, D86.) C objects under Cabal: `vhc` compiles C with `-fPIC`; executables get one shared library linked from the real C objects of the closure's archives (members without a VHC section), shipped next to the program file; in-process loading (TH, REPL) uses one shared library per package, built lazily from the installed archive and cached by its hash; the trunk uses per-package libraries. Replaces D45's "per-package shared library" for the product, which Cabal's build flow cannot produce (amended by D61: every archive member goes to the linker) |
| D61 | C requirements beyond `c-sources`: `capi` stubs generated per module, compiled and merged into the wrapped `M.o` with `ld -r` (so archive members may hold a VHC section and code; at link, all members go to the linker and VHC blobs are extracted separately); `cxx-sources` treated as C sources (C++ compiler, C++ runtime linked; `text`'s default `simdutf`); `hsc2hs` shipped, compiled by VHC; the `rts` package entry provides `HsFFI.h`, `MachDeps.h`, `ghcautoconf.h`, `ghcplatform.h`, `ghcversion.h`, but no `Rts.h`; the `hs_*` C API in a shipped C library `libvhcrts`, forwarding to Scheme via `foreign-callable`, which also holds D58's atomics fallback (extends D45) |
| D62 | (Extended by D87; `&sym` refined by D242: `foreign-label`, resolved at first use.) FFI: `&sym` via `foreign-entry`; `"dynamic"` via `foreign-procedure` on the address; `"wrapper"` via a locked `foreign-callable` per closure, unlocked by `freeHaskellFunPtr`; `foreign export` via a per-module C stub calling through a slot filled with a `foreign-callable`. Callbacks follow GHC's non-threaded model (new green thread in a nested scheduler loop, LIFO returns, blocking allowed), checked by spike S11; with one capability callbacks only from the runtime's OS thread; under `-threaded`, from any OS thread via `__collect_safe` callables, as bound threads; bound threads (`forkOS`, `runInBoundThread`) in M12. Rejected: atomic callbacks (deadlock when blocking) |
| D63 | (List completed by D112: `deepseq`.) The global package database ships only what Cabal does not rebuild (cabal-install's `nonReinstallablePackages`) and its dependencies: `ghc-prim`, `ghc-internal`, `ghc-bignum`, `base`, `integer-gmp`, `template-haskell`, `ghc-boot-th`, `pretty`, plus the `rts` entry; other GHC boot libraries come from Hackage; `ghc` (GHC API) is not provided (non-goal); `template-haskell` is shipped, not built by users (corrects M9) |
| D64 | (Amended by D76: executables need a system linker; by D86: the development packaging is one file; constrained by D115: Chez 10.4.0 or later; pinned by D179: 10.4.1; numbers by D182; by D202: standalone embeds `scheme.boot` too.) Chez is pinned exactly per VHC release (threaded build, checked at start-up); the VHC distribution ships it prebuilt per platform, with building the pinned version from the upstream tarball as the installer's fallback. Executables come in two packagings independent of `-O`: development (concatenated objects run by the installation's Chez) and standalone (one native executable: program boot file and `petite.boot` embedded, small prebuilt C `main`, statically linked with a curses-free `libkernel.a`, `libvhcrts` and the cbits). Measured: standalone step 0.104 s for 7.4 MB of code. Goal 4 becomes "the VHC installation is the only user requirement; standalone executables need only system libraries" (amends D1) |
| D65 | (Amended by D84, D94; `-K` mechanism by D125.) RTS options as GHC: `+RTS … -RTS`, `GHCRTS`, `-with-rtsopts` parsed and removed from `getArgs`, `-rtsopts` default `some`; supported `-N`, `-K`, `-M` (→ `HeapOverflow`), `-A` (→ `collect-trip-bytes`), `-s`/`-S`; others are errors; `GHC.Stats` from Chez statistics, `performGC` → `collect`. Non-goals for now: profiling (`-prof`, no profiling way in `--info`), HPC, eventlog (trace functions are no-ops), `-debug`, `-ticky`, DWARF, Haddock and HLS (GHC API; `cabal haddock -w ghc`) |
| D66 | (Numbering before D77.) (Amended by D73.) HIE files: `-fwrite-ide-info` accepted and ignored with a warning from M9; real HIE files in GHC 9.14.1's format, from our frontend, as the only item of a new milestone M13 (tooling), after live reloading; validated with weeder, stan, hiedb and static-ls (the IDE path without the GHC API). YCHR compiled by VHC is renumbered M14 |
| D67 | (Amended by D120: typed splices run at quiescence.) Template Haskell in the frontend: modules split at top-level declaration splices into groups, renamed and typechecked one after the other in the module's single CHR session; untyped splices run in the renamer, typed splices in the typechecker (host call); GHC's stage restriction lets splices be compiled at `-O0` from imported code only. Conversions in M9: `reify` family (our types → runtime TH values, via `template-haskell`'s backend interface), quotes desugared into calls to `template-haskell`'s construction functions (as `GHC.HsToCore.Quote`), typed TH; `DeriveLift` in M7 (extends D48) |
| D68 | Instances are loaded with their module's interface, not by class: non-orphan instances arrive with the interfaces that solving a constraint loads anyway (class or head type); orphan modules of the transitive closure (listed in each interface) have their instance sections loaded at session start; family instances likewise, with GHC's consistency check limited to module pairs not already checked (amends D15) |
| D69 | (Amended by D113: the level is per module, `ghc -O2` for `-O2`, no mismatch check.) The exporter plugin runs GHC at the optimization level of the VHC mode under test (`ghc -O1` for `-O1`/`-O2`, `ghc -O0` for `-O0`), since GHC's desugared Core depends on it (`-fenable-rewrite-rules`, `-fignore-interface-pragmas`, `-fspecialise`, `-fignore-asserts`); the level is recorded in the Core header and a mismatch is rejected; the shipped `base` is exported with `-O1` flags; our desugarer reproduces the same mode-dependent choices and accepts the corresponding flags |
| D70 | (Amended by D74.) YCHR is the only generator of the AST's Scheme representation: its compiler emits a standalone Scheme library (record definitions with nongenerative uids, constructors, predicates, accessors) imported by the compiled CHR code and by the Scheme phases; it is a generic, reusable YCHR feature with YCHR's own documented naming rules, no VHC-specific conventions (amends D16; rejected: a VHC tool generating the records, with YCHR adopting them by a uid convention) |
| D71 | (Amended by D81; clarified by D128: "private" means not shared between components, the record may be exported by its library.) Scheme-checker typing of records: every type shared between compiler components (AST, Core, lower IR, interfaces, diagnostics), every sum and every parametric type is a `chr_type` used as a schema, with its Scheme library generated by YCHR (D70); mutable fields as `box(τ)`. Monomorphic records private to a library may be plain `define-record-type`s, typed nominally with one non-generalized type variable per field, solved during the library's inference and fixed in its interface (no type parameters, sums or `parent`). Rejected: a `define-datatype` macro with annotations (a second schema language) |
| D72 | (Amended by D79: read `-whole-program` for `-O2`.) Whole-program specialization (`-O2`) runs on Core, as GHC: `-O2` modules also store their Core after the simplifier-lite; clones for the dictionaries actually used are simplified by the simplifier-lite (rules included), and only clones and rewritten callers are lowered. The other whole-program candidates stay on the IR; use-based data representation excludes types whose values reach `unsafeCoerce#` (amends D43, D55). Rejected: cloning on known dictionaries on the IR (no simplifier or rules after the clone) |
| D73 | (Numbering before D77: its M10 and M11 are now M9 and M10.) Roadmap: whole-program `-O2` (Chez's `compile-whole-program`, our own pass, the `-O2` artifacts) moves to a new last milestone, M14, after an end-to-end `-O1`; until then `-O2` is `-O1` with more simplifier iterations per phase, and the shipped `base` is built that way from M9. The milestone "YCHR compiled by VHC" (D37, D50) is removed: it is trivial once M10 and M11 are done (amends D37, D43, D50) |
| D74 | (Amended by D81.) YCHR term representation for Scheme: flat compound terms (one sealed nongenerative record type per arity up to K = 8, functor first; a vector variant above K; as implemented, no common parent type), unchanged term API plus `term-arity`/`term-arg`; the D70 generator (`ychr scheme-types`) emits constructors, predicates (`C?`, `T-type?`), dereferencing accessors and functional updates over them, plus a versioned schema file read by the Scheme-checker; implemented in YCHR #106 (2026-11), whose documentation is the reference. Rejected: keeping the generic compound (two objects per term) and one record type per constructor (two compound representations) (amends D70) |
| D75 | Review corrections (2026-11-11). Primop attributes are 9.14.1's `effect` (`NoEffect`/`CanFail`/`ThrowsException`/`ReadWriteEffect`) and `out_of_line`; cheap eagerness follows `primOpOkForSpeculation` (corrects D33). `foreign import prim` is supported as RTS functions in Scheme taking Haskell values, and is what the `Quasi` instance uses (corrects D48). External names are `(Unit, Module, namespace, OccName)`; Chez library names include the unit id (superseded by D78: mangled top-level variable names include it). The backend interface lists the closure's orphan-rule modules. Module fingerprints include flags, CPP includes, `addDependentFile` files and the VHC and Chez versions; modules with splices record the object fingerprints their splices loaded. Live reloading keeps constructor record types. The lazy-loading rule is a simpagation. `.lhs` and `-F -pgmF` are supported. Async exceptions are also delivered at unmask and in interruptible operations. Executable assembly time (§1.1, H7) includes the shared-library link. S2, S3 and S8 are extended (`case` dispatch, 64-bit slow path, multi-file executables under Cabal) |
| D76 | (Amended by D86: the library is referred to in the cache, not copied.) Building an executable always needs a system linker: the boot packages' native code is in every closure, so every executable links one shared library, with one mechanism for all closures (goal 4 gains this exception; the shipped `base` still needs no C compiler). For fast development builds the link is cached by the hash of its inputs (native members, link flags, `extra-libraries`) and the cached library is hard-linked or copied next to the program file, so rebuilds after Haskell edits pay only the concatenation; the in-process cache of per-package libraries is shipped pre-seeded for the boot packages (amends D60, D64). Rejected: a prebuilt boot shared library loaded separately (a second mechanism that saves one link of about 50 ms, once, and only for pure-`base` programs) |
| D77 | (Thunk entry refined by D97.) `-threaded` is a link-time choice, as in GHC: generated code is identical in both modes and only the runtime library differs (thunk claim in `force-thunk`, mode-dependent primops as runtime calls, `safe` foreign calls as `__collect_safe` between runtime hooks); libraries are compiled once. Until the milestone, `-threaded` is accepted with a warning and links the single-capability runtime. R is measured with both compilers' non-threaded runtime unless a benchmark needs `-threaded`. The `-threaded` milestone moves after live reloading and before HIE files, to reach an end-to-end experience sooner, and before tooling because some libraries do not work without it. **Milestones are renumbered** in the whole document: old M8–M12 (frontend, first product, REPL and TH, `base` by our frontend, live reloading) become M7–M11, old M7 (`-threaded`) becomes M12; M0–M6, M13 and M14 keep their numbers; earlier log entries that define numberings are marked. The shipped `cabal-install`, a `-threaded` program whose blocking `waitpid` calls would serialize package builds on one capability, is built with GHC until M12 and by VHC from then on (users still need no GHC); `hsc2hs` is VHC-built from M8. Rejected: two ways for every library; one always-threaded code path; running `safe` foreign calls on helper OS threads with one capability (unneeded once cabal-install is GHC-built); keeping the old milestone numbers out of order |
| D78 | (Extended by D102: nongenerative record types. Amended by D218: in M2 static data is never patched within a cycle; static data on both sides of a cycle is the error "cycle with static data".) Modules are linked through top-level variables, not Chez libraries: a module compiles to a plain top-level Chez program whose bindings (and constructor record types) are top-level variables with names mangled from unit id, module and name. Compiling a module needs only its imports' interfaces; `hs-boot` cycles need nothing (dependency load order, static data patched within a cycle); replacing a module for `:reload` and live reloading is a reassignment (S9 reduced to confirming it); cross-module calls go through the variable (cost measured by S2). Whole-program compilation generates one Chez form from the stored IR instead of using `.wpo` files and `compile-whole-program`, which remain the fallback with modules wrapped into libraries at that point only (amends D13, D43, D55). Rejected: one library per module with cycles merged |
| D79 | `-O2` is per module only: `-O1` with more simplifier iterations, as GHC's `-O2` is per module, so packages that hardcode `-O2` do not trigger anything else. Whole-program compilation is enabled by a VHC-specific flag, `-whole-program`, used with `-O1` or `-O2`: at compile time the module also emits its IR and Core; at link time the modules of the closure that have them are compiled as one unit, after our own whole-program pass. No target applies to either. The shipped `base` is built with `-O2` from M8 and `-O2 -whole-program` from M14 (amends D22, D42, D43, D53, D55, D72) |
| D80 | Ground terms at the typechecker boundary: every `chr_type` value that crosses into Scheme is ground. The typechecker resolves its meta variables per binding group, after generalization (zonking), defaulting or reporting unsolved ones there, under either meta-variable representation (cost measured by S1); a debug mode checks the output. "No conversion" (§2, §3) means no change of representation. The Scheme-checker therefore types fields by their schema types. Rejected: a `deep-deref` of the whole module at the end of the session |
| D81 | The Scheme phases read `chr_type` values through a ground variant of YCHR's generated libraries (`ychr scheme-types --ground`: no `deref` in predicates and accessors, same names; `--checked` raises on variables; a runtime `ground?`), a generic YCHR feature (requirement 9 of §12). Justified by D80 and by a measurement on Chez 10.3.0: against native records, the dereferencing library costs 6.0× on a traversal and 4.9× on a rewrite, the ground library 1.25× and 1.12×, with 26% more memory. VHC depends only on the generated interface; improving the representation behind it is YCHR's business, so Core and the IR stay `chr_type`s. Rejected: a native-record generator mode for types that never enter CHR (a second representation, for a gap YCHR can close on its own) (amends D71, D74) |
| D82 | (Amended by D98: rule fingerprints per head function.) Recompilation avoidance is split by interface half. M6 covers the backend half only, on the trunk: the backend's lazy interface loader records the arities, representations, unfoldings and signatures it handed out, plus one rule-set fingerprint per module; a module's own input is the hash of its exported Core; the trunk driver re-runs the backend only when one of these changed. The frontend half's usage tracking comes with the renamer (M7) and the product driver combines both halves with flags, CPP includes and the other inputs (M8). M6's criterion is restated accordingly (amends D51) |
| D83 | (Extended by D105: boot-package export; M2 and M3 contents amended by D116; amended by D156: P finishes before M2.) Work that F depends on gets an owner. A preparation step P, not a milestone, in parallel with M0 and finished before M1: selection of group A and group B, pinned versions, `bench/`, step 0 on the suite and the phase budgets, the Chez pin. The trunk tooling (Cabal build with GHC and the plugin for every package, backend per package, per-package C libraries, executable assembly) is introduced in M3 and extended in M5. M5 is done when group A is within the runtime target and every group B project builds, runs and gives GHC's output on the trunk, with R reported. Group B projects must run on one capability. Rejected: a separate milestone for group B between M5 and M6 (another renumbering) |
| D84 | (Four assignments corrected by D121. Amended by D264: `-C` is supported from M4.) RTS options are classified by one rule: options that only tune GHC's own runtime (collector and scheduler tuning, eventlog) are accepted and ignored silently; options that need a feature we do not have (profiling, debugging, HPC) are errors with GHC's kind of message; unknown options are errors. Supported options gain `-T`, `--install-signal-handlers`, `--info` and `-?`. Before M12, `-N` is accepted and runs on one capability without a run-time message. The per-option assignment is checked against the pinned user's guide in M3 (amends D65, whose "any other option is an error" broke common `-with-rtsopts` settings) |
| D85 | (Scope corrected by D95; copies named deterministically by D98.) Automatic specialization is required at `-O1` (M5), with GHC's scope: overloaded functions called with known dictionaries whose definition is available (same module, or an imported `INLINABLE` or small unfolding) get a copy with the dictionaries substituted, shared within the module and exported as a rule so that dependents reuse it. The copies are optimized by the simplifier-lite's three traversals like any other code. New hypothesis H9 (this is enough for R ≤ 5 on mtl-style and lens-style code with M ≥ 2), new spike S12 in M5 (copies before phase 2 vs on demand; need for arity analysis and eta-expansion; size limits), and a seventh group B category, effect-polymorphic code (amends D7, D44). Rejected: leaving it optional pending the spike (without it this code cannot meet the target, and M5's plan would be understated) |
| D86 | (Amended by D99: only reachable modules; `#!` limit corrected by D122; by D248: M3's `vhc-link` writes it, and the `#!` names the resolved binary of the Chez that runs `vhc-link`.) A development executable is one file: a `#!` line naming the installation's Chez, followed by the concatenated objects; no separate launcher (checked on Chez 10.3.0 with `--script` and `--program`). Its shared library stays in VHC's cache under the hash of its inputs and is referred to by path, so nothing is copied at build time; VHC never removes cache entries, and a missing library is a start-up error asking for a rebuild. `vhc` rejects an installation path that makes the `#!` line exceed the system limit (255 characters on Linux); a shell header on the same file does not work. Cabal therefore sees the single file it expects (amends D60, D64, D76). Rejected: embedding the library in the program file and extracting it on first run (bytes copied at every build and read past at every start) |
| D87 | (Its `errno` mechanism is replaced by D115.) Two FFI gaps closed. `errno` is per Haskell thread, as GHC: it is the OS thread's real `errno` while the thread runs, saved and restored by the scheduler at context switches, around collections and around its own `poll`; read and written directly through the C library's `errno` address, with no C code and no cost per foreign call; S11 checks Chez's signal handler and the `__collect_safe` return path. Programs whose `main` is not Haskell are a non-goal for now: `foreign-library` stanzas and `-no-hs-main` are rejected; `hs_init`/`hs_exit` only count calls; `foreign export` works in Haskell-`main` programs; a shared-library variant of the standalone packaging can add it later (extends D62). Rejected: saving `errno` after every foreign call (a cost on each call); a third packaging in M8 |
| D88 | (Header amended by D113: effective flags per module. Lint level 1 amended by D159: no over-application instead of saturation; the format is §6.1.) Contents of a Core module: header (module, unit, export level, imports, exported names); the module's type declarations (constructors with strictness and unpacking decisions, classes as dictionary types, family axioms); no implicit bindings (wrappers and selectors are ordinary bindings, only constructor workers are primitive); foreign imports as call nodes and foreign exports as a list, with C stubs generated by the backend; a representation on every binder; an optional externals section (types and declaration facts of what the module refers to), written only for Lint, which makes a module self-contained for checking. Core Lint grows in three levels (M1 scoping, saturation, representations; M5 types; M7 coercions). M1 is done when every module of `ghc-prim`, `ghc-internal` and `base` is exported, read, printed back identically and passes level 1 (details D3) |
| D89 | (Point (b) amended by D206: a sum is GHC's slots, zero leaves stay. Point (c) amended by D91 and D207: the join-point pass. Point (e) extended by D127 and amended by D128: `apply`, `format`, `printf` without `any`.) Five points specified. (a) Strict fields hold evaluated values and read as known-evaluated; unpacking follows GHC's decisions, carried by the Core type declarations. (b) Lowering flattens unboxed tuples and sums; arity is counted after flattening; a sum is a tag plus the slots of its widest alternative. (c) Join points are recognized by lowering (local functions used only in saturated tail calls); Core has no join construct. (d) A thread blocking on a thunk installs a blackhole with waiters in `code`, allocated only on contention and handled by the update's existing state test. (e) The Scheme-checker allows overloading by argument count only (rest types, per-count signatures, `case-lambda`), types the extra arguments of `apply`/`format`/`printf` as `any`, gives `raise`/`error` any result type with one opaque `condition` type, and has a `parameter(τ)` type (extends D8, D29, D36) |
| D90 | (Its thunk-entry correction is replaced by D97.) Consistency pass after D75–D89 (2026-11-11). One correction of substance: with the thunk claim in `force-thunk` (D77), the update-list link is written into `slot₁` by the code procedure after it has copied the free variables, not by `force-thunk` before (§8.2). GHC stops being a developer dependency when both YCHR (after M10) and `cabal-install` (M12) are compiled by VHC (goal 4). An object records the modules it actually refers to, for the load order (§9.1). The rest are wording alignments with D77–D89 (`-O0 -flive`, `foreign import prim`, the ground variant, the preparation step, "per-module compilation") and missing amendment notes in the log |
| D91 | (Corrected by M1/S03.T05: rec groups are marked too, `joinPointBindings_maybe`; a local loop gives a `joinrec`. Amended by D207: an IR pass after lowering finds them again.) Join points in desugared Core. GHC's desugarer ends with the simple optimiser, which turns tail-called non-recursive lets into join points, nullary ones included (`GHC.Core.SimpleOpt`, `joinPointBinding_maybe`), so "desugared Core has none" was wrong. The exporter plugin demotes every join binder to an ordinary `let` (always valid Core); Core still has no join construct and our desugarer produces ordinary bindings. Lowering's recognition gains a second case: a local non-function binding whose every use is a return in tail position becomes a nullary `join`, so demoted nullary join points do not become thunks (amends D41, D89). Rejected: a join flag on Core binders (the simplifier-lite would have to preserve or zap the join invariants on every transformation, for information lowering recomputes) |
| D92 | `ghc-prim` in 9.14.1 is an empty shell (a dummy module and `reexported-modules` over `ghc-internal`, no C sources); the code is in `ghc-internal`. M2's criterion becomes test programs over the primitive modules of `ghc-internal` (the former `ghc-prim` modules, a closed subset: they import only each other). The boot packages' native code is `ghc-internal`'s and `libvhcrts`. `vhc-pkg` and the driver support `reexported-modules` from M8; the trunk needs nothing, since GHC resolves re-exports and exported Core names the defining module. `IOutils.c` is Windows-only and leaves §5.5's list |
| D93 | (Its fallback is qualified by D126: the stack check runs at timer expiry; its fallback's threshold and procedure by D267. By D270: S4 is done, the timer is armed in every program with one expiry per slice, and the fallback is not used. By D271: each thread runs in an empty Chez continuation, and the timer is armed when the scheduler switches a thread in.) Green threads are preempted with Chez's timer interrupt, not with Chez engines: the scheduler arms `set-timer`, and the `timer-interrupt-handler` captures the thread with `call/1cc` and returns to the scheduler, the same mechanism as blocking. Chez engines do not nest (`s/engine.ss`: "cannot nest engines", one active flag per OS thread), and callbacks need a nested scheduler loop (D62); with the timer, a nested loop arms the same per-OS-thread timer. S4 measures the cost of an armed timer in programs that never fork (fallback: arm it only when a second thread exists); S11 no longer asks whether engines nest (amends D11). Rejected: Chez engines with atomic callbacks (D62); leaving the question to S11, whose answer is known |
| D94 | D84's rule applies to compiler and link flags too: a flag whose absence changes nothing the build depends on is accepted, a flag that asks for a feature we do not have is rejected. `-eventlog` is accepted with GHC's deprecation warning (a deprecated no-op in 9.14.1); `-g`, `-g0`…`-g3` are accepted and ignored silently (Cabal passes `-g` for `debug-info`); `-prof`, `-fhpc`, `-debug` and `-ticky` stay rejected, since ignoring them would silently drop the output the user asked for (amends D65, whose list rejected `-eventlog`) |
| D95 | Specialization has exactly GHC's scope: an imported function is specialized only if it has an `INLINE` or `INLINABLE` pragma (`canSpecImport`), not whenever its unfolding is in the interface, which D85 allowed while claiming GHC's scope. Small non-recursive functions are inlined anyway; the others GHC does not specialize either. The wider scope (GHC's `-fspecialise-aggressively`) is a variant measured by S12 (amends D85) |
| D96 | (Extended by D113: the flags are per module.) GHC's individual `-f` optimization flags are never errors and are classified by D84's rule: flags that change semantics or data representation are honoured with GHC's meaning and default (`-funbox-strict-fields`, `-fignore-asserts`, `-fexpose-all-unfoldings`, …); flags that switch a pass we have are honoured (`-f[no-]specialise`, `-fspecialise-aggressively`, `-f[no-]strictness`, `-f[no-]worker-wrapper`, …); flags that only tune GHC's optimizer (passes we do not have, numeric thresholds, code generators) are accepted and ignored silently. `-fno-cse`, `-fno-full-laziness` and `-fno-state-hack` are satisfied trivially, which constrains any pass added later. The wider specialization scope of D95 is enabled by `-fspecialise-aggressively`, not by `-O2` (GHC's `-O2` does not enable it, D79; it may be folded into `-O2` if S12 shows it pays). Per-flag assignment checked in M8. Rejected: only the `-O` levels (some flags change semantics or layout); honouring every flag (most tune passes we do not have) |
| D97 | (Its placement rule is corrected by D109.) Thunk entry has no window between claim and link. `force-thunk` blackholes the thunk, reads the first free variable from `slot₁`, writes the update-list link into `slot₁` and updates the head, in one straight-line sequence without an interrupt poll, then calls the code procedure with the thunk and that free variable; the code procedure copies and clears only slots 2…k. With D90's order (link written by the code procedure after the copy) the timer could fire between claim and link, and an async exception delivered there left the thunk blackholed and unfrozen. Under `-threaded`: CAS, then read and link (replaces D90's correction; refines D9, D77). Rejected: disabling interrupts from claim to link (a disable/enable pair on every thunk entry) |
| D98 | (Corrected by D118: which modules are consulted.) Rules are indexed and fingerprinted per head function. D82's single rule-set fingerprint per module, with D85's copies exported as rules, re-ran the backend of every dependent whenever a body edit added or removed a specialization. Now each backend interface indexes its rules by head, with one fingerprint per (module, head); the loader records, for each function the simplifier-lite met in call position, the combined fingerprint of the rules for that head (own module plus orphan-rule modules, "none" included), and a dependent is recompiled only if the rules of a function it calls changed. Rules of imported heads are orphan rules, so specialization makes most modules orphan-rule modules: the index also keeps their cost proportional to the heads actually called. Specialization copies have deterministic names (original function plus a hash of the type and dictionary arguments). M6's criterion gains the specialization case (amends D82, D85). Rejected: one fingerprint per module (close to GHC's orphan hash, but it defeats M6 once specialization is on by default) |
| D99 | (Roots extended by D124: modules with static forms, done in M3 by D248 for `vhc-run --main` and `vhc-link`; H10's compiler criterion added by D117; numbers by D182 and D257.) Fixed costs of loading code get a hypothesis and two design decisions. H10: loading code (about 0.4 s per 7.4 MB) does not decide the result on small programs; measured at M3 on a hello-world closure and on the compiler's own start-up, with S8 counting Cabal's calls. Executables, in both packagings, contain only the modules reachable from the roots (main module, names the runtime refers to, modules with `foreign export`) through the references each object records. `vhc` starts in two levels: a small dispatcher answers the information modes from a generated table and hands C files to the C compiler, and loads the compiler only to compile Haskell. Fallbacks: `vfasl` for the boot packages, lazy loading of modules, a persistent compile server (amends D86; narrows open question 1). Rejected: loading the compiler by phase (a compile needs every phase, and workers are persistent) |
| D100 | (Made symmetric by D117.) Start-up and R. Our run time in R is the whole-process wall-clock time minus start-up (process start to the entry of Haskell `main`, recorded by the runtime), up to a fixed budget of 0.5 s; start-up above the budget counts in R. GHC's run time is whole-process time. Start-up is reported per program, and H10's criterion for executables is that it stays within the budget on the whole suite. The compiler's start-up is not excluded from S: it is part of the build time, as GHC's start-up and link step are (refines D21, D99). Rejected: whole-process time for R (on group A's shortest programs a fixed cost would blur R as a measure of code quality); leaving it undefined until M3 (M5's criterion uses R) |
| D101 | (Amended by D207: a join needs no mark; codegen may drop all its zero-width params.) Dropping zero-width parameters (D53) is done by codegen: the IR keeps every zero-width parameter and argument, and IR passes only mark the functions whose calls are all known and saturated. Otherwise a call to a worker or to a local function would lose its state token in the IR, against D33's guarantee that effect order is a data dependency no IR pass can break (clarifies D33, D53) |
| D102 | (Extended by D111: threads are killed.) `:reload` and record types. After recompiling what the incremental machinery requires, `:reload` re-initializes every home module downstream of a changed one by loading its object again (fresh CAFs and static data), recompiled or not; unaffected modules keep their state and prompt bindings are discarded, as GHCi. Before, only reloaded modules got fresh CAFs, so a dependent that was not recompiled kept values computed by old code. Constructor record types are nongenerative, with a uid made of unit id, module, constructor and a hash of the representation: loading a module again gives the same record type for an unchanged data type and a new one otherwise. This protects values that survive a reload and is how live reloading keeps record types (D75), which S9 now only confirms (amends D49) |
| D103 | (Deadlock rule corrected by D107; order of finalizers and threads by D108.) Unreachable blocked threads, deadlock and finalizers (M4). The scheduler holds strongly only runnable threads and those waiting on timers or IO; threads blocked on an `MVar`, a `TVar` or a blackhole are held by that object's queue and by `ThreadId`s. Every thread is registered with a guardian; after a collection the `collect-request-handler` resumes each unreachable blocked thread with `BlockedIndefinitelyOnMVar`, `BlockedIndefinitelyOnSTM` or `NonTermination`. When nothing is runnable and no timer or IO is pending, the scheduler runs a full collection and the same step, then throws to the main thread if it is still blocked (corrected by D107). Dead `Weak#` keys come from a guardian in the same handler: Haskell finalizers in one new thread per batch, C finalizers called directly, only C finalizers guaranteed at exit. All as GHC (extends D11). Rejected: a documented divergence (deadlocked programs would hang, and GHC's concurrency tests exercise these exceptions) |
| D104 | Stream fusion is treated like `Generic` code (H6) and overloaded code (H9), the two other families written for GHC's optimizer. New hypothesis H11 (rules and inlining keep R ≤ 5 on `vector`-style code against `ghc -O1`, where SpecConstr does not run, with M ≥ 2), new spike S13 in M5 (with and without case-of-case), and an eighth group B category, a `vector`-heavy numeric program. Fallback: case-of-case in the simplifier-lite, with duplicated continuations bound as local functions that lowering turns into join points; otherwise the target is relaxed for the category (amends D44). Rejected: leaving such code outside the suite (F would judge feasibility without one of the three families); a category with no hypothesis or spike |
| D105 | (Step 1 completed by D110. Amended by D173: each package under the installed GHC's unit id, `ghc-internal` compiled as `ghc-internal`; the build dirs are kept for now.) Boot-package export, a developer tool of M1: the installed GHC 9.14.1 compiles the boot packages from the official 9.14.1 source release (which has the generated files), each under its wired-in unit id and in dependency order, with the exporter plugin loaded through `-fplugin-library` (the plugin depends on the installed `ghc-internal`, so an ordinary `-fplugin` would clash with the unit being compiled); only the exported Core and the interfaces needed by the next package are kept. M3's trunk tooling uses it for the boot packages and the Cabal route for everything else; M8 extends it to the rest of the global package database. Prior art: THC (extends D83). Rejected: a Hadrian build of GHC with the plugin in its settings |
| D106 | (Its §11 row is replaced by D119; its selector-thunk wording amended by D123.) Wording corrections from the second review. The selector-thunk sweep turns a selector thunk into an evaluated thunk holding the selected field (Chez cannot replace references to an object); its cost and frequency are measured with S5. On the trunk GHC decides which modules it recompiles and exports again (§9.2). §11's row on stop-the-world collection refers to §8.6. Consistency pass after D91–D105: M1's criterion names the `ghc-prim` shell, §8.5 covers nullary join points, the risks list gains H10, S8 counts Cabal's calls to `vhc`, M5's paragraph names S12 and S13, and amendment notes are added to D9, D11, D77, D78, D85 and D86 |
| D107 | Third review (2026-11-12), deadlock. D103's rule "a main thread that is still blocked receives the exception of its block reason" was not GHC's (`rts/Schedule.c`, `scheduleDetectDeadlock`). The main thread follows the same reachability rule as every thread (not held strongly by the scheduler while blocked; `mkWeakThreadId` truly weak), so an unreachable deadlocked `main` still gets `BlockedIndefinitelyOnMVar`. When the full collection and the detection step make nothing runnable, the scheduler waits for a signal and runs its handler; no exception is thrown to a reachable thread (a `main` blocked on an `MVar` that a signal handler fills must keep waiting). With `--install-signal-handlers=no` and no handler installed, the runtime exits with an error message, a divergence from GHC, whose scheduler keeps looping (corrects D103) |
| D108 | Finalizers before threads. GHC keeps the finalizers of dead weak pointers alive before it looks for unreachable threads, so a thread that a pending finalizer can wake is not resurrected; D103's two guardians drained together would report it. When one collection reports both unreachable blocked threads and dead weak pointers with Haskell finalizers, the handler schedules the finalizers, registers the threads again and runs one more collection of their generation, resurrecting only the threads reported again; otherwise threads are resurrected at once. C finalizers do not count. S4 checks that a `collect` inside the handler works (corrects D103). Rejected: an ordered guardian for threads (cycles among objects of ordered guardians never become inaccessible, so two threads deadlocked on each other would never be detected); postponing the threads to a later collection (every `Handle` has a Haskell finalizer, so a leaked thread in a program doing file IO could be postponed for ever); a documented divergence |
| D109 | (Detailed by D198: the debug runtime is a debug copy compiled by the test, `rt-window.ss`. Result: pass on Chez 10.4.1 in both prims variants, 0 of 4,000,944 fires in a window, three broken copies each trip on every claim, about 0.1 s per pass; amended by D236 (2): tier 2 is an interrupt window, `disable-interrupts`/`enable-interrupts`, not `with-interrupts-disabled` (a `dynamic-wind`), with every check before it; a single Chez CAS (`box-cas!`, `vector-cas!`) needs no window, so `MutVar#`'s read-modify-write ops are CAS loops.) Atomicity in the runtime. D97 assumed Chez checks for interrupts only at the entry of nonleaf procedures; in fact a call requests a check that is hoisted as far up as possible, to the procedure's entry when every path calls, otherwise to the start of the conditional arm that calls, and to loop heads (`s/cpnanopass.ss`). Two tiers. Hot paths (thunk entry from claim to link, thunk update from the pop to the last write) contain no check by construction (every arm after the claim makes a call; no call between pop and writes; waiter and resumed tests after the writes) and by a stress test: a debug runtime flags each window, the timer fires at every check (`set-timer 1`), and the handler fails if it sees the flag. Every other runtime operation on shared state (scheduler queues, `MVar`, STM, timers, handler stack, metacontinuation) runs in `with-interrupts-disabled`. Fallback for the hot paths: `with-interrupts-disabled`, cost measured by S10 (corrects D97; extends D38) |
| D110 | The GHC source release does not contain every generated file the boot-package export needs (D105 said it did): it has the outputs of `./boot`, but not `GHC.Internal.PrimopWrappers` (produced by building and running `genprimopcode --make-haskell-wrappers` on the preprocessed `primops.txt.pp`) nor the per-platform outputs of `ghc-internal`'s `configure`. The export step produces both, as THC does (`src/driver/THC/Driver/Wired.hs`) (corrects D105). (Amended by D173: `GHC.Internal.Prim` is generated too, by `--make-haskell-source`, and `utils/fs` is copied in.) |
| D111 | `:reload` runs no old code afterwards. Old code (a thread forked from the prompt, a retained closure) was compiled against the old interfaces and reaches reloaded modules through their reassigned variables with unchecked calls, so a plain `:reload`, which may change types, arities and worker conventions, was not memory-safe (D102 covered only data values). Before reloading, the REPL kills every Haskell thread except its own with an async exception (cleanup handlers run in the old code), waits a bounded time, drops the rest and reports the count. Home closures kept by state outside the home package cannot be found: a §11 row, mitigated by compiling in-memory REPL code at Chez's checked level. `:reload` and live reloading (`-flive`, M11: nothing killed, type-safety check) are deliberately distinct (extends D102, D49). Rejected: keeping threads when only bodies changed (memory-safe, but a surviving thread would run old code inside its module and new code elsewhere, neither GHCi's behaviour nor a live reload); applying M11's check to every `:reload` (no type change without restarting the REPL) |
| D112 | The global package database also ships `deepseq`: `pretty` depends on it, so without it the closure of `template-haskell` (`ghc-boot-th`, `pretty`) is dangling and no plan that uses Template Haskell can be solved. The shipped set is computed as the dependency closure of cabal-install's non-reinstallable packages from the pinned `.cabal` files, not kept as a hand-written list (corrects D63) |
| D113 | Optimization flags are per module, as in GHC. D69 treated the export level as one per build and made the backend reject a mismatch, but `OPTIONS_GHC` pragmas change it per module and `ghc-internal` uses them (`GHC.Internal.PrimopWrappers` is generated with `-O0 -fno-do-eta-reduction`; other modules set `-fomit-interface-pragmas` or `-O2`). The Core header records the module's effective flags (level after pragmas, and the individual flags D96 honours); the backend compiles each module at its header's level, and the product driver computes the same from the pragmas; the mismatch check is dropped. The plugin runs GHC at exactly the VHC level, `ghc -O2` included, so the header's level is always the level to compile at (amends D69, D88, D96) |
| D114 | (Amended by D168.) `SPECIALISE` on an imported function is a request in the Core format (function, type and dictionary arguments, activation, name of the copy), from which the backend's specializer builds the copy out of our own interface unfolding and exports the rule. GHC's desugarer builds that binding from the unfolding in GHC's interface (`dsImpSpecs`), i.e. from Core optimized by GHC, possibly naming GHC-generated bindings: it is never exported, which D41 requires and D40's "binding plus rule" overlooked. The plugin obtains the request from `tcg_imp_specs`, desugaring the pragma's call itself; fallback: it drops imported `SPECIALISE` pragmas and automatic specialization (D95) covers the calls, one copy per module. Our desugarer emits the request directly (amends D40, D41). Rejected: always dropping them (loses the one real use, a library pre-building a copy for its users); exporting GHC's binding when it names nothing GHC-generated (optimized Core in the input) |
| D115 | (Pin, 10.4.1, by D179. Detailed by D245: cost measured in M3; address once per process until M12.) `errno` is virtualized. D87 kept a thread's `errno` in the OS thread's real `errno` between a foreign call and `getErrno`, saved only at context switches, collections and `poll`; but Chez's allocator may change the real `errno` at any allocation (`c/segment.c`: `mmap` with `MAP_32BIT`, then a fallback, leaving `ENOMEM`), so an `EAGAIN` could be read back as `ENOMEM`, and a stale value could precede a call that only tests `errno` afterwards. Now a thread's `errno` is a field of its record, cached per capability; before every foreign call the cached value is written to the real `errno`, and the call uses Chez's `__errno` convention, whose second result is stored back; `getErrno`/`setErrno`/`resetErrno` work on the cached value; the scheduler never touches the real `errno`. Cost per call measured by S11. The pinned Chez must be 10.4.0 or later (replaces D87's mechanism; constrains D64). Rejected: more save points (no list covers "any allocation"); reading `errno` with `foreign-ref` after the call (boxing the result may allocate first) |
| D116 | Two milestone criteria depended on later pieces. M2 (test programs over the primitive modules) needs the primops those modules use, while primops were M3: M2 now includes that subset, and `GHC.Internal.Debug`, which calls C, is compiled but not exercised before M3. M3 ("simple programs run") needs what `runMainIO` and `Handle`s touch around `main`, which was M4: the main thread's `ThreadId`, `Weak#` creation (finalizers recorded, run by the collector only from M4), `stg_sig_install` recording a handler (signal delivery stays M4), and the exit sequence calling `flushStdHandles`; M3 now lists them (amends D83's milestone contents) |
| D117 | (Detailed by D178: group B compile time, repetitions.) Measurement protocol completed. S is the geometric mean over group B only: a one-module build is mostly fixed cost for both compilers and group A's many programs would decide the result; group A's S is reported as the measure of fixed costs. R is the geometric mean of the two groups' geometric means. "From clean" means VHC's link cache is cold, and Hackage dependencies are prebuilt for both compilers and not counted. Start-up is subtracted from both compilers' run times, up to 0.5 s each, read through the same interface: the runtime's own `INIT` time (`+RTS -s`, `init_elapsed_ns`), which for GHC is `hs_init` and for us runs from process start to the entry of `main`; benchmark executables are linked with `-rtsopts`. H10 gains a criterion for the compiler: a one-module hello world builds from clean at least 2× faster than with `ghc -O1`, measured at M3 (a lower bound, no frontend yet), estimated at F, checked at M8 (amends D21, D44, D99, D100). Rejected: one mean over all programs of A and B; an absolute budget for the compiler's fixed cost (the target is relative everywhere else) |
| D118 | Which modules are consulted for the rules of a head. D98 said that automatic specialization makes most modules orphan-rule modules, all consulted for every head, so every compile would open the rule index of nearly its whole closure. As in GHC (Note "Orphans and auto-generated rules"), auto-generated rules do not make their module an orphan-rule module: the list holds only modules with user-written orphan rules. For a head `f` the simplifier-lite consults `f`'s module, the orphan-rule modules, and, for specialization rules, only the modules the compiled module's own desugared Core refers to, a set computed once before simplification (GHC's "if M.hi has been read for some other reason" depends on loading order). Consequence: a copy may be duplicated in a module that never mentions the module that has it. Among duplicate copies the one from the first module by (unit id, module name) is used. Rule usage is recorded for every occurrence of a head, since a rule with no arguments matches a bare occurrence (corrects D98) |
| D119 | (Cause found by D182.) Chez's collector is parallel since 10.0 (stop-the-world, collecting with several threads, like GHC's default collector), so the explanation "Chez's collector stops every thread" for the poor scaling of threaded compilation (§10.7: 1.65× on 4 threads) is unfounded, and so is §11's divergence "parallel programs scale worse than with GHC's parallel GC". The measurement and D39's choice of worker processes stand; the cause is unknown and is profiled in step P. §11 now says that scalability under `-threaded` is unmeasured, to be measured in M12 (corrects D39's explanation and D106's wording of that row) |
| D120 | The typechecker's CHR session is never re-entered. D67 ran typed splices "as a host call out of the CHR session" and made `reify` "a direct call into the typechecker's environment", so a splice's `reify`, `reifyInstances` or `addTopDecls` would have called into the session while one of its rules was firing, which §12 does not require of YCHR. Now a typed splice is recorded as pending; when the session is quiescent the driver runs the pending splices and tells their results back, and generalization of the enclosing binding waits for them. Untyped splices already run in the renamer between the session's steps. The `Quasi` methods are then ordinary tells on a quiescent session (amends D48, D67). Rejected: a YCHR requirement for re-entrant sessions (a new guarantee of the runtime, on both its backends, with failures that would show as wrong typings) |
| D121 | RTS option assignments checked against `rts/RtsFlags.c` of 9.14.1. `-v` is available only in GHC's debug runtime: an error ("requires -debug"), not an ignored eventlog option. `-Z` and `-B` are accepted by every GHC runtime and only tune or decorate: ignored silently, not errors. `-hT`, `-hi` and bare `-h` are heap profiles of GHC's ordinary runtime: still errors, but with our own message, since "requires -prof" is false for them; `-i` alone is ignored. `-N` is an error in a program linked without `-threaded`, as in GHC, and accepted in one linked with it (on one capability before M12); the executable records how it was linked (corrects D84) |
| D122 | Smaller points of the third review. §12 requirement 9 (ground mode) is implemented in YCHR (#107). A thunk in the *resumed* state is, for other threads, under evaluation by the resuming thread: forcing it blocks with waiters; S10 covers it and the ownership of inner frozen thunks. Under `-threaded` the thunk update stores `slot₁`, then a release fence, then `code`, with an acquire on the reader's side, needed on aarch64. `Weak#` is exact only for keys with identity: a thunk key may be finalized early after write-back, a fixnum-represented key never dies (§11). The `#!` limit is 255 on Linux 5.1 and later and 127 before. S8 also covers Cabal's `executable-stripping` on the `#!` file (clarifies D9, D57, D86) |
| D123 | (Amended by D206: a `let-values` binder is known-evaluated only when it is not lifted.) Return convention: the body of every function and of every thunk yields a value in WHNF, as in GHC; a lifted variable in tail position that is not known-evaluated is forced there. Results of calls are known-evaluated, and an evaluated thunk never holds a thunk, so §8.2's path compression is removed (it presupposed the opposite, while §7.3 already relied on WHNF results). The selector-thunk sweep follows: it makes an evaluated thunk only when the selected field is in WHNF, and otherwise an unevaluated thunk that forces the field (clarifies D9, D10; amends D106). Rejected: letting functions return thunks (a test after most calls, for no gain) |
| D124 | (Amended by D248: a module whose `.vbi` lists a static entry is a root of `vhc-run --main` and `vhc-link`.) `StaticPointers` is supported. The backend has a mandatory step, at every level, that floats each `makeStatic` call to a top-level binding, replaces it by a `StaticPtr` with a key derived from unit, module and binding, and records the module's static entries (GHC does this with a float-out pass that always runs, and a load-time stub); loading the module fills the runtime's static pointer table, read by `base` through `hs_spt_lookup` and `hs_spt_keys`; a module with static forms is a root of executable assembly, since pointers are looked up by key and D99's "a module has no load-time effect" did not hold for it. Scheduled in M3; the typechecker's closedness check comes with M7 (amends D99). Rejected: a non-goal (a GHC language feature under goal 3, for three small pieces) |
| D125 | (By D270: the check is a walk from `$current-stack-link` along `$continuation-link` plus the current segment's `$continuation-stack-clength`, in words, with no capture, at the one expiry per slice; `$continuation-stack-length` is the allocated segment, not the used stack, so it is not summed; S4 found the chain of a one-shot continuation safe to walk.) The stack limit has a mechanism. `-K` was listed as supported with none. At every timer expiry the scheduler sums the lengths of the stack segments of the running thread's continuation (`$continuation-link`, `$continuation-stack-length`, undocumented primitives confined to `(vhc runtime prims)`), and raises `StackOverflow` in the thread as an async exception when the total exceeds the limit. The check is periodic, so a thread may overshoot by one time slice; the default is GHC's 80% of physical memory. S4 measures the cost and checks that the chain of a one-shot continuation may be walked (clarifies D65). Rejected: no limit, `StackOverflow` never raised (programs and tests that catch it would differ) |
| D126 | (Its fallback trigger qualified by D267: the threshold and the procedure. By D270: the fallback is not used; the timer is armed in every program.) Consistency pass after D107–D125 (2026-11-12). One point of substance: the stack limit (D125) is checked at timer expiry, so the timer is armed even in a program with one thread; D93's fallback (arm it only when a second thread exists) now requires another trigger for the stack check, decided with S4. The stack limit is scheduled in M4, and the portable variant of `(vhc runtime prims)` does not enforce it (its primitives have no portable equivalent). The `errno` transfer around foreign calls (D115) joins the list of what is behind a runtime procedure under D77, since its cache is per capability. §11 gains two rows (deadlock without signal handlers, D107; the periodic stack check, D125) and its RTS-options row mentions the heap-profile options (D121). The rest are wording alignments (`:reload` and surviving threads, D111; `with-interrupts-disabled` for the atomic primops, D109; the REPL's checked level in §9.1; rule reuse and recording, D118; the scope of per-module specialization in §9.3, D95; start-up in open question 1, D100) and missing amendment notes in the log (qualifies D93) |
| D127 | (Amended by D128: deferred constraints restated, `or` retyped, typed quotes, list and pair patterns, `opt(bool)` rejected where it is visible.) Scheme-checker gaps of open question 2 settled. (a) Pairs: a built-in `pair(α, β)` with `pair`, `fst`, `snd`; `cons`, `car`, `cdr` are on lists only; association lists are `list(pair(κ, ν))`. (b) `opt(τ)` is built with `some` (identity) and `none` (`#f`); the literal `#f` is always `bool`; `opt(bool)` and the like are not rejected (a style rule only); the primitives that return an `opt` are listed, plus `hashtable-lookup`. (c) Opaque `void` for `when`, `unless`, `set!` and side-effecting primitives; one-armed `if`, and `cond`/`case` without `else`, are rejected. (d) Tests are `bool` or `opt(τ)`, through a deferred constraint `test(α)` that defaults to `bool`; refinement on variables only, through `not`, `and`, `or`, `if`, `when`, `unless`, `cond` (earlier clauses failed) and `=>`; never on a `set!` variable. (e) `guard`: the handler variable is a `condition` (`raise` takes conditions only; Haskell exceptions are caught through the runtime, never with `guard`), clauses typed as `cond`'s, one result type. (f) `match`: nested positional patterns over `chr_type` constructors, nullary constructors in parens, `_`, an optional checked `else`; ML-style exhaustiveness and redundancy errors. (g) `'sym : symbol`, `'() : list(α)`; only compound quotes and quasiquote are `datum`; `,x` also takes atoms. `case` keys and scrutinee have one type. The trusted names live in `(vhc std)` (extends D36, D89). Rejected: an opaque association-list type (no local zips), `#f` as both `bool` and `none` (a deferred, overloaded literal), `match` without a catch-all (boilerplate on large AST types), flat patterns only, rejecting `opt(bool)` (needs a qualified type carried by type schemes, as `(define (f x d) (or (some x) d))` has type `α α → α`) |
| D128 | (Point (o) extended by D129: port-read wrappers, two more `datum` readers. Point (c) extended by D134: groups, and a `set!` anywhere in the library. Point (e) amended by D198: `nongenerative` too, and `parent` in an untyped check.) Review of the Scheme-checker (§2.3) for soundness, simplicity and idiomatic Scheme. (a) No graduality: types are unified, `any` is an ordinary opaque type whose only way in and out is `unsafe-cast : α → β` in `(vhc std)`; no project function has a declared signature. With YCHR's rule ("`any` never binds a variable") and inferred signatures, a variable that met `any` stayed unbound and was generalized, so the hole spread to every caller without a trace. (b) The guarantee and what it rests on are stated (primitive signatures, macro rules, schema, values from CHR, `unsafe-cast`). (c) Generalization: per group of mutually recursive top-level definitions; only a `define` of a `lambda`, `case-lambda`, literal or quote without a vector, that is never `set!` (ML's value restriction does not cover assignable variables); local bindings are never generalized; other top-level variables are solved by the end of the library. (d) `values(…)` is a result, not a type: only a result variable is solved to it, inside its top-level group. (e) The subset is closed: an unlisted form is an error, never a call; private records only at top level, with `fields`, `sealed` and `nongenerative`; `parent` only in an untyped check (D198); "private" means not shared between components, and the record may be exported. (f) Deferred constraints are lists of alternatives, dropped when they cannot unify, applied when one is left, defaulted to the first at the end of the top-level group (at the end of the library when they mention an environment variable, and their variables are then not generalized; `value-of` has no default). `test(α, β)` gains the refined type, so a non-`bool` use picks `opt`; an `or` in a test position only tests its arguments; elsewhere it has the type of its last argument, with one `or-arg` constraint per earlier argument (the recursive `(or (search l) (search r))` no longer hits an occurs check). (g) Rest types and per-count signatures belong to names; as a value a name takes one signature (`value-of`); a `case-lambda` or rest `lambda` is always bound to a name. `apply` forwards to a rest type; `format`, `printf` and `error` take extra arguments of any types, so a project wrapper around them takes extra arguments of one type. (h) `quote` builds typed data (`list`, `pair`, `vector`, one element type), quasiquote always builds a `datum`. (i) `(assert t)` refines the rest of its body. (j) `match` also takes `()`, `(cons p q)` and `(pair p q)`. (k) An `opt` of `bool`, `opt`, `datum` or `any` is refused: a side condition posted wherever an `opt(τ)` arises, which also drops deferred alternatives; a lint, not a soundness rule, and not kept in generalized types (so not seen inside a polymorphic function). (l) Schema types: Scheme's types are `opaque_type`s of one YCHR module, `scheme`, taken by name as the checker's built-in types; `int` and `float` are `number`; a `type_name` field is an error; a `fun(…)` field holds a Scheme procedure, so only in types that never enter CHR; the schema lists every constructor; an opaque `symbol` joins and compares with `==` in CHR, and a wired-in name comes from a host call behind a function, never from a literal (§12, requirement 10, added: imports for host calls); the store indexes symbols, numbers, strings, booleans and ground terms only. (m) `C-field` and `C-with-field` have a type only on a type with one constructor (the generated accessors are unchecked). (n) A binding with a name the checker reads as syntax (a form or its keywords, a project macro, a constructor in scope, a primitive with a rule of its own) is an error, pattern variables included. (o) `(vhc std)` gains `some?` and checked readers of `datum` (the checker's driver reads s-expressions). (p) The primitives that mutate a pair, and `make-vector` and `make-list` without a fill value, have no signature; a parameter is never called with an argument; `raise` and `error` return a result variable; a nested quasiquote and a quasiquoted vector are errors. Amends D36, D71, D89, D127. Rejected: requiring `void` for every expression of a body but the last (too far from Scheme habit) |
| D129 | `(vhc std)` for M0. The port-read wrappers: `get-char-opt`, `lookahead-char-opt : textual_port → opt(char)`; `get-line-opt : textual_port → opt(string)`; `get-u8-opt : binary_port → opt(number)`; `get-datum/eof : textual_port → datum` with `eof-datum? : datum → bool` (a `datum` can be `#f`, so not an `opt`: the EOF object comes back as a `datum`, and every `datum` reader gives `none` on it); `get-annotated-datum-opt : textual_port sfd number → values(opt(annotation), number)`, because Chez's `get-datum/annotations` takes a source-file descriptor and a character position and returns the next position; `read-file->string : string → string` (UTF-8, `""` for an empty file, a leading BOM dropped). Two more `datum` readers: `datum-annotation : datum → opt(annotation)`, since an annotated datum mixes annotations and bare data (`'x` reads as `quote` applied to an annotation, the `quote` bare); `datum-vector : datum → opt(vector(datum))`, for quoted vectors. `hashtable-lookup` gives `#f` on a miss, so a table read with it must not store values that can be `#f`. Extends D128 (o). Rejected: `get-annotated-datum-opt : textual_port → opt(annotation)` (it would need hidden state for the position), the next position read from the annotation's source object (Chez does not document it) (amended 2026-11-14: `lexical-error-position : condition → opt(number)`, the reader position of a syntax error, from Chez's undocumented `$src-condition`, so the checker's reader reports it as a `diag`; `path->sfd : string → sfd`, a source-file descriptor with checksum 0, so the checker's reader needs no file I/O and no `bytevector` type) |
| D130 | YCHR modules of the project. The file name is the module name, and module names are unique over the whole repo, since the schema keys types as `M:T`. The generated libraries use YCHR's ground default name, `(ychr ground-types M)` (§12, requirements 2 and 9), in `build/gen`. The checker's CHR program is `(ychr generated checker)`, built with `--import (only (checker hosts) vhc_log)` (§12, requirement 10). Rejected: project library names through `--library` (module → library → schema stays a plain function of the module name) |
| D131 | A generated library is imported whole, as `(prefix (ychr ground-types M) p:)`: no `only`, `except` or `rename` on it, and the checker rejects them. `match` (§2.3) finds the predicate `C?` next to the constructor `C`, so with `rename`, or `only` without `C?`, it is unbound or silently bound to another name (Chez's `vector?`). Narrows §2.3, which allowed every R6RS import form |
| D132 | (Amended by D211: the umbrella `(vhc runtime)` re-exports and is trusted, never checked.) Libraries in the checked subset (§2.3). No library versions and no `(library …)` import wrapper (no use in a single-version tree). `for` only at the top of an import spec, levels ignored (Chez ignores them too). Exports are plain names defined in the library: no `rename`, no re-export of an imported name, no duplicates, so a library's exports all come from the library itself and scopes can be built in any order. Checked code imports `(ychr ground-types X)` (with `prefix` only, D131), `(ychr runtime)` and `(ychr generated X)`, and no other `(ychr …)` library: `(ychr types X)` is not built in M0, the rest is YCHR's own. `(scheme)` is rejected. A `(rnrs …)` name may be the binding that `(chezscheme)` exports as `r6rs:X` (57 names in Chez 10.3). It is a separate name with its own signature, often with fewer argument counts than `X` (`fx+`, `=`, `eval`), so the primitive table has its own `r6rs:X` entries; a form among them (`case`) has the syntax of `X`. Narrows §2.3. Rejected: re-exports resolved through the library's own scope (needs scopes built in dependency order, and no library re-exports today) |
| D133 | (Extended by D134: `set!` of a name a record makes is an error. Narrowed by D135: no unbound names in a library with a missing or bad import. Amended by D198: the `nongenerative` and `parent` clauses.) Details of the checked subset (§2.3). Forms and names are found by binding, not spelling. Only the names §2.3 lists are reserved for binders: other Chez keywords (`module`, `datum`, `prefix`) stay legal names. The driver reports unbound names. `letrec*` is out, and so are the keywords that trusted libraries export (`(ychr runtime)`'s `compound1`…`compound8`). A case-lambda or rest lambda is the value of a `define`, `let`, `let*` or `letrec` binding, not of a named-let or `let-values` binding. Vector literals are quoted and `case` keys are lists (R6RS; Chez takes both). In a quasiquote, `quote` is data (`` `(quote ,s) `` unquotes `s`). `define-record-type` takes `NAME` or `(NAME CTOR PRED)`. Errors: a `begin` with definitions (top level or body), `(begin)`, `(case-lambda)`, `(define x)`, `(match e)` with no clauses, `set!` of an imported name, a record name as a value, a record field named twice, a `fields`, `sealed`, `nongenerative` or `parent` clause twice, any vector in a quasiquote template, `,@x` as the whole template, a binding (a pattern variable included) named `C?` for a constructor `C` in scope (a `match` inside it would take it as `C`'s test). Rejected: flattening a top-level `begin` (no checked code needs it), all 174 Chez keywords as reserved names (forbids `module`, `datum`, `prefix` as variables) |
| D134 | (Amended by D135: a chased library that doesn't read or has a bad header shows its own diags.) Top-level groups (§2.3, Generalization). A group is an SCC of the graph of the library's refs to its own top-level names, found with Tarjan's algorithm, in dependency order. Vertices are numbered in source order and edges are sorted, so the order is deterministic (as GHC's Note [Deterministic SCC]). Refs are already resolved (D133), so finding the edges needs no shadowing logic. A `define-record-type` and a top-level expression are groups of their own. A `set!` anywhere in the library marks its target, whichever group the `set!` is in. A `set!` of a name a record makes (constructor, predicate, accessor, mutator) is an error. The groups are a value of their own (`group` in `sx.chr`), not a field of the library. Library order (§2.3): only project libraries are checked; the name follows the path (suffix rule); a name defined twice is an error; an imported project library is found under the roots and checked too; libraries are sorted by imports with the same SCC code, and a cycle gives one `import_cycle` with notes, as GHC's `findCycle` (a shortest cycle through the first library). Rejected: a recursive flag per group (HM doesn't need one); an error for an imported project library that was not given (in M0 interfaces live only in memory, so `checker/ast.sls` alone could never be typed) |
| D135 | (Amended by D139: typing and `--no-types`; by D153: `--max-type-errors`; by D154: `--stats`.) The driver (§2.3). Many files per run: a directory means every `*.sls` under it, dot-names skipped, symlinks to directories not followed (no loops). Paths are normalized (empty and `.` parts dropped), the given ones and those found under the roots, so `./a/b.sls`, `a//b.sls` and `a/b.sls` are one file; absolute and relative paths, `..` and symlinks are not unified. Files are read in sorted order. Library order and the scopes get the same roots; the scopes see the headers library order keeps (the first of a name) plus the given non-project headers (the first of a name, no diag). A chased library that doesn't read or has a bad header shows its own diags. The AST step runs after scope errors, but a library with a `missing_library` or any `bad_import` diag gets no `unbound_name` diags (one simple rule, even for a bad import that drops nothing). Diags of all files are sorted by file, line, col (stable), printed GCC-style as `path:line:col: error\|warning: message`, each note on its own `path:line:col: note: message` line after its diag. Dumps go to stdout, for the given libraries only. Exit 0 (no errors), 1 (errors), 2 (usage, missing path, bad schema dir, unreadable or non-UTF-8 file, internal error); on a 2 from an unreadable file no diags are printed. Narrows D133 (unbound names); amends D134 (diags of a chased library). Rejected: no notes until S04 (the cycle and "first defined here" notes are the useful part); all unbound names after a bad import (noise: they may come from the dropped import); no AST step after scope errors (hides body errors); resolving `..` by hand (wrong with symlinks); following directory symlinks (loops give the same files under ever longer paths) |
| D136 | Type representation of the Scheme-checker (M0/S04.T01). One `chr_type ty` in `checker/ty.chr`: the built-in types are constructors (`t_number`, …, `t_list(τ)`, `t_opt`, `t_pair`, `t_box`, `t_vector`, `t_hashtable`, `t_parameter`, `t_fun(args, rest, res)`); schema types are `t_con(module, name, args)`; the opaque types of `chr/scheme.chr` (`sfd`, `annotation`, …) and the `opaque` names of the signature tables (`session`, …) are `t_opaque(module, name)`, the same type only if both parts are equal (by qualified name: `chr/scheme.chr`'s types have module `scheme`, an `opaque` name of a signature table has the table's library as one symbol), printed by bare name; an opaque type of any other schema module is a `t_con` like an algebraic one, printed `module:type` (telling them apart would need that module's schema, and `t_opaque` has no arguments); private records are `t_rec(lib, name)`, nominal. A type variable is an unbound YCHR variable, so a deferred constraint wakes up when it is bound. A generalized variable is a ground marker `t_gen(N)`, numbered 0, 1, … by first appearance in the type, whatever the order of the variables given to `generalize` (a given variable not in the type takes no number); `instantiate` maps each marker to a fresh variable per call (sharing inside the scheme kept, environment variables untouched) and `generalize` is a pure substitution. No levels: locals are never generalized (§2.3), so the environment is the flat set of environment variables at group end. Results are `res ---> one(ty) ; many(list(ty))`: a `ty` can never hold a `values(…)`. A function's `rest_ty` is never a variable. `unify(Expected, Actual, Loc)` is one structural step, guard `unifiable_with_occurs_check`, body `=`; on failure one diag, both sides unchanged; a fixed-arity `t_fun` count difference is `arg_count`; an occurs failure is `infinite_type`; a `t_gen` reaching `unify` is a bug (panic, checked at the top level only). Diags accumulate as `report` facts and are read with `collect`, in report order. Messages print the types as they are when the unify fails; a `many`/`many` with two bad elements gives two diags. Types print in the spec's notation (`α β → γ`, `number* → number`, `() → void` for no parameters, a function in a parameter or result place in parens, `values(…)` with its elements printed like parameters, `module:type` for schema types, records and opaque types by bare name, `α1` after the 24 letters), one naming per message; in a scheme the `t_gen` markers take the first names and the unbound environment variables the names after them. Names reach messages through two host functions (`vhc_symbol_text`, `vhc_int_text`). Rejected: `copy_term` for instantiation (freshens shared environment variables); `t_con(name, args)` for everything (every rule on a built-in needs a name from a function, the printer gets no help); level numbers (GHC's Note [Use level numbers for quantification] serves nested generalization, which §2.3 rules out); per-constructor unify rules (more firings, siblings bound before a nested failure); names as strings in types (symbols would be converted at every boundary); a bound-in-place `generalize` (stlc's `number_vars`: a function can't bind, and a copy is simpler to test) |
| D137 | (Amended by D143: a `special` name carries its kind; by D197 and D198: tables for the trusted `(vhc runtime prims)` and `(vhc runtime exception)`; by D211: the trusted `(vhc runtime)` has no table; by D218: it has a table with only the names the tools use, `checker/prims/vhc-runtime.scm`.) Signature tables of the Scheme-checker (M0/S04.T02a). The signatures of the libraries that checked code may import and that are not checked (`(chezscheme)`, `(vhc std)`, `(ychr runtime)`, `(ychr generated X)`, `(vhc runtime prims)` (M2/S02.T01a), `(vhc runtime exception)` (M2/S02.T02a)) are s-expression data in `checker/prims/*.scm`, one file per library, read once per run by `(checker sigs)` (positions from the checker's own reader, for messages). A file is `(signatures LIBRARY ITEM …)`; an item is `(opaque NAME …)`, `(special NAME …)`, `(NAME : TYPE)` or `(NAME (PARAM …) -> RESULT …)`. `T *` after the last parameter is a rest of type `T`; a result is a type or `(values T …)` with zero or at least two types (`(values T)` is refused); `a`…`z` are variables, numbered `t_gen(N)` by first appearance in each signature. Two signatures of a name never take the same argument count. An `opaque` name is `t_opaque(library, name)`, the library written as one symbol, and any table may use it (`session` of `(ychr runtime)` in `(ychr generated checker)`). A `special` name (`not`, `values`, `apply`, `error`, `format`, `printf`, `raise`: the primitives the checker has its own rule for) has no signature and no `sig` fact, but counts as a name with a type. `M:T` and `(M:T ARG …)` are schema types, `t_con(M, T, args)`. `fun`, `values`, `opaque`, `special`, `*`, `->` and `:` are words of the format; they, the built-in type names, one-letter names and names with a colon can't be opaque names. Any error (unknown type, wrong argument count of a built-in, a misplaced `*`, a name or an opaque declared twice, overlapping counts, two tables for one library, a table for another library) raises with `path:line:col` and the entry: a tool error, like a bad schema. Schema names get their signatures from the schema (`schema->sigs`, Note [Schema types]); a `type_name` field gives no signature to the names that need it (`make-C`, its accessor and update) and no constructor signature to `C`, and one message per field, which the import of the module reports as an error. Rejected: fake rest signatures for `format`, `error` and friends (one irritant type, wrong per D128 g); a coverage list kept outside the tables; the `datum-*` readers for the tables (no positions) |
| D138 | (Amended by D194: `fasl-write`/`fasl-read` on a `binary_port`, `rename-file`, `bitwise-and`, `string->utf8`. Amended by D195: `ensure-directory!` in `(vhc std)`. Amended by D211: `compile-to-port`, `optimize-level`, `generate-inspector-information`, `generate-procedure-source-information`, `pretty-print`, `integer-length`, `make-bytevector`, `bytevector-u64-native-set!`. Amended by D248: `chmod`, `library-object-filename`, and `library-imports` and `self-executable-path` in `(vhc std)`. Amended by D257 (S07.T05b): `vfasl-convert-file`, `fasl-compressed`.) The Chez primitive table (M0/S04.T02b). Comparisons take two or more arguments; `null?` and `pair?` are on lists; condition predicates take a `condition`; predicates passed to list functions return `bool`; Chez parameters (`current-output-port`, `command-line`, …) are `parameter(τ)` values, their `r6rs:` versions procedures; port reads that can return the EOF object have no type (`read` gives a `datum`); `condition-irritants` gives `list(any)`. Deliberate differences from Chez, all stricter in arguments (they only cost false errors): one `textual_port` type for input and output, no binary ports; `append`'s last argument is a list; `exit` takes nothing or a number; `integer?`, `exact?`, `inexact?` take a `number`; `make-message-condition` takes a `string`, `make-who-condition` a `symbol`; `hashtable-keys`, `-values` and `-entries` have no size argument; `string-for-each`, `vector-map` and `vector-for-each` take one sequence; `hashtable-ref`'s default has the value type; `delete-file` gives `bool` (`r6rs:delete-file` raises instead, so `void`). Left out: `list?`, `string?` and the other type tests, `read` and the other reads that can return the EOF object (the `-opt` and `/eof` wrappers of `(vhc std)` are the typed ones). Results narrowed from Chez's `ptr` and trusted: `condition-message : string`, `condition-irritants : list(any)`, `i/o-error-filename : string`, `port-name : string`, `i/o-error-port : textual_port`; they hold for conditions and ports built by Chez or by checked code (whose constructors are typed to match), not for ones made by unchecked code. Rejected: Chez's 1+ comparisons; `eval : datum → any` |
| D139 | (Amended by D141: interfaces. Amended by D153: the cap is `--max-type-errors`, and typing is the required check.) Typing in the driver (M0/S04.T03a). `vhc-check` types every library after the front end, in every mode, unless `--no-types` (syntax and scope only); typing is the default (the human's decision of 2026-11-14). Libraries are typed in check order, one CHR session each. One is typed only if its file has no error diag and every project library it imports was typed, so a library in an import cycle never is; one that is not typed gets no diag for it. The types of its imported names come from its scope, not its import list (which may hold a rejected import): the signature tables and the schemas. A schema field of type `type_name` stays a scope error at the import (D137), with `--no-types` too, so a library that imports such a schema is not typed. A name from a project library takes its type from that library's interface (D141). A name in scope with no type is "no type for NAME", once per name and library, at its first use. At most 50 type diags per library, the first by position, then one warning "N more type errors not shown" ("1 more type error" for one). The tables are read once per run; a bad one is exit 2. `make check` passed `--no-types` (`CHECK_FLAGS` in the Makefile) until typing became the required check (D153). Amends D135. Rejected: typing opt-in with `--types` (a bare run would change meaning during M0); an environment variable (hidden); a silent cut at 50 (hides that errors are missing) |
| D140 | (Amended by D146, D148: tests and `and`/`or` are typed.) Conditionals and parameters in the Scheme-checker (M0/S04.T03b). The arms of `if`, `cond` and `case` share one result, also where the value is unused. `case` checks its keys before the scrutinee, so a wrong scrutinee is one error, not one per key; a key that is not a symbol, a number or a char is an error (`case keys must be symbols, numbers or chars`). A `case` with no keys (only `else`, or `[() …]`) does not check its scrutinee yet: the rule that it is a `symbol`, `number` or `char` needs deferred constraints. Until deferred constraints, a test was a `bool`, and `and` and `or` gave a `bool`: stricter than §2.3, it rejected good code (a test on an `opt(τ)`) but never took bad code (D146 and D148 type them). `[e => f]` in `cond` (and in `guard` clauses) is typed by the full rule: `e : opt(τ)`, `f : τ → ρ`, the clause result `ρ`. `parameterize`: each parameter is a `parameter(τ)`, its value a `τ`, the result is the body's. A parameter called with arguments is an argument-count error (`expected 0, got N`). A known limit: a variable called before its type is known is taken as a function, so a parameter passed as an argument and then called is an error. Rejected: the scrutinee before the keys (one error per key for a wrong scrutinee); `[e => f]` as a hole until refinement (the rule needs no refinement) |
| D141 | (Amended by D142: every record in the interface, no `hole` facts.) Generalization and interfaces of the Scheme-checker (M0/S04.T04). At the end of a top-level group, first every define that is not generalized (its value is not a `lambda`, `case-lambda`, literal or vector-free quote, or some `set!` in the library targets it, D128 c) adds the free variables of its type to the library's environment; then each other define of the group is generalized over the free variables of its type that are not in the environment, so a variable shared with a non-generalized member of the same group stays monomorphic. The environment is one fact, the list of free variables reachable from the non-generalized top-level names (from T05 the record fields, from S05 the deferred constraints that wait for the library end), recomputed with `term_variables` at each group end, before generalizing (a variable of the environment may have been bound to a type with new variables since); a generalized own name is kept as a `sig` fact and instantiated at each use like an imported one. Locals are dropped at group end. At the end of the library (after S05's defaulting and T05's field check) a non-generalized name whose type still has a free variable is an error at its definition (`the type of NAME, TYPE, is not solved by the end of the library`); the interface then closes the free variables of every exported scheme (those of the unsolved name and of the generalized names that share them), so it stays ground (D80) and importers still type. Inside a library the type of such a name is fixed by its first use in group order. After an argument-count error a call still has the function's result (a parameter's `τ`), and the arguments that have a parameter are checked against it, so a define whose value is such a call is still solved: no `unsolved_top` follows from the count error. The interface of a library is `iface(name, sigs, records)`: the exported values in export order, each with its schemes and their printed text; `records` is filled by T05. The driver keeps the interfaces of the run in memory and tells an importer one `sig` fact per imported name that is in the exporter's interface and a `hole` fact per imported name a record makes (no type yet, no diag); a record type name used as a value in an importer is "no type for NAME". Libraries are typed in dependency order, so the result never depends on the order of the command line. `--dump-interface` is a fourth dump mode: `library NAME`, then `name : scheme` per exported value, or `(not typed)`. Rejected: one `env_var` fact per variable (an accumulate over the store at each group end, and more facts to wake); leaving an unsolved name out of the interface (a "no type for NAME" per importer on top of the real error); `copy_term` for own schemes (D136); a new `scheme` fact for own generalized names (a second set of lookup rules) |
| D142 | Private records in the Scheme-checker (M0/S04.T05). A `define-record-type` gives `t_rec(lib, name)` and one type variable per field, which joins the library's environment when the record is declared, so it is never generalized. The constructor is `α₁ … αₙ → R`, an accessor `R → αᵢ`, a mutator `R αᵢ → void`, the predicate `α → bool` (generalized). A call of the constructor, an accessor or a mutator with the right count checks each field value against its field. The use cited for a field is the one that last made its type more precise (bound a variable of it, as an accessor used as `list(string)` after a constructor gave `'()`), or, when the field got its type through a value it gave out, the first use that gave it out; a later use at another type is `field F of R used as T at LOC and as U at LOC`, locations as `path:line:col`. A value read from a field and used elsewhere at another type is an ordinary mismatch. Uses are taken in group order. A wrong count or a use as a value is typed with the plain function type. At the library end (after deferred constraints are defaulted, before unsolved top-level names) a field that is not ground is an error at the field (`field F of R has no type`, or `the type of field F of R, T, is not solved by the end of the library`); a top-level name whose type holds such a field also gets its own `unsolved_top`. The interface holds every record of the library, in source order, as `iface_rec(name, fields, text)`, field types closed like schemes (D141); record-made names are ordinary exported values with their schemes. An importer needs nothing else: `t_rec` is compared by library and name and printed by name, so two records with one name from two libraries print the same (D136; revisit if it bites). The `hole` fact for record-made names of imported libraries is gone. `--dump-interface` prints `record NAME = (FIELD : TYPE, …)` after the values. Amends D141. Rejected: `rec_sig` facts in importers (no rule needs them); reporting every mismatch that involves a field variable as a field conflict (a unify can't tell which variable caused it); delaying the field check until the use's type is known (a callee of unknown type would be made a function before the field's type arrives) |
| D143 | Multiple values in the Scheme-checker (M0/S04.T06). Result positions (the body of a `lambda`, named `let`, `let`, `let*`, `letrec`, `let-values`, `let*-values`, `begin`, `guard`, `parameterize`, an internal-define body; the arms of `if`, `cond`, `case`, `match`; a `[e => f]` receiver's result) carry an open result variable; every position that uses a value forces `one(τ)`, a top-level `define` included. `(values e₁ … eₙ)` with n ≠ 1 is `values(τ₁ … τₙ)`, `(values e)` is `e`, `(values)` is `values()`; `let-values`/`let*-values` expect one value for one formal (`values(τ)` never arises) and `values(τ₁ … τₙ)` otherwise; a rest formal is an error (`rest formals in let-values are not supported`; typing it as `list(τ)` needs a result of unknown length). `error` and `raise` leave the result open. Every result variable is made by one constraint (`new_res`) and kept as one fact; at the end of its group, before any generalization, each still open becomes `one(α)`, so no scheme has an open result: `call-thunk : (() → β) → β` across groups, and `(call-thunk (lambda () (values 1 2)))` fails at the `values` with `multiple values where one value is expected`; a result that holds its own type (`(define (f) f)`) is an infinite type; inside one group a result is shared, so a helper and its caller in one group may type at `values(…)`. A `values(…)` in a scheme is fine (`() → values(number, string)`). Messages: `multiple values where one value is expected` (`no value where one value is expected` for `values()`), `one value where N values are expected`, `wrong number of values: expected N, got M`, at the expression whose result did not fit (the first arm of a form fixes the result, as for types). `special` names carry a kind (`sk_values`, …) told by the signature loader, since the checker's source writes no symbol literal (D128 l); amends D137. Rejected: open results in schemes (the spec's D128 d); `list(τ)` rest formals in `let-values`; a list fact of open results (re-stored per result, O(N²) observers in a big group) |
| D144 | (Amended by D150: value-of.) Argument counts in the Scheme-checker (M0/S04.T07a). A `case-lambda` or rest `lambda` bound by a `define`, an internal `define` or a `let`, `let*` or `letrec` binding gets its signatures from its syntax when the name is declared: one `t_fun` per clause with its fixed count and its rest, so calls by count work before the value is inferred (a group member or `letrec` sibling inferred first); then each clause is inferred against its signature, a rest parameter being a `list(τ)`. A call of a name (imported, own or local) with one signature is typed as before, with the same count messages; with several, the first signature that takes the count (fixed: exactly; rest: at least its fixed count) is used, as Scheme picks the first clause; none: `no signature of NAME takes N arguments: it takes 1, 2 or at least 4`, and the call's result is left free. This differs from D141, where a count error keeps the result: with several signatures there is no one result to keep, so a non-generalized `define` whose value is such a call also gets an `unsolved_top`. Clauses may overlap (tables still may not, D137); a clause no count can reach gets no diag. Each signature of a generalized name is generalized on its own over its free variables not in the environment, since a use takes one signature: a variable two clauses share in their group is quantified in each. Used as a value, a name with a rest type or several signatures has no type yet (`value-of`, S05). A `set!` of such a name is an error (`set! of NAME is not supported: it has several signatures`, or `… it has a rest parameter`): its new value could not be checked. The name is still a `set!` target, so it is not generalized, and a top-level one whose types nothing fixes also gets an `unsolved_top`: one more cascade, as for a no-fit call. `(apply f a … xs)` needs `f` to be a name with exactly one rest signature `τ₁ … τₖ σ* → ρ`, k at most the number of `a`s (else `apply of NAME needs at least K arguments before the list, got M`), and every other signature fixed with fewer arguments than the `a`s (else a fixed clause could run); the `a`s are checked like call arguments and `xs` is a `list(σ)`. For `format` and `printf` the fixed argument is the format string, for `error` the `who` symbol and the message; the other `a`s take any types and `xs` a list of any one type. Anything else, `(apply values xs)` and a lambda parameter included, is an error (code `bad_apply`), with one message per reason: no rest signature (`apply needs a function with a rest parameter`), several (`apply of NAME is ambiguous: it has several signatures with a rest parameter`), or a fixed signature that could run (`apply of NAME is ambiguous: with M arguments before the list, its signature for K arguments could run`). Fixed signatures after the rest one count too, though first fit never reaches them: stricter than needed, never unsound. Rejected: taking an exact fixed signature before a rest one (not what Scheme runs); generalizing the signatures of a name together over one numbering (a call instantiates one, so sharing buys nothing); typing `apply` with the rest clause whatever the other clauses (unsound with overlap); a `set!` of such a name as a hole (unsound) |
| D145 | (Amended by D146: `not` is typed.) Errors, `format` and `guard` in the Scheme-checker (M0/S04.T07b). `(raise e)`: `e` is a `condition`; the result is left open (D143); any other count gives `wrong number of arguments: expected 1, got N`. `(error who msg irritant …)`: `who` is a `symbol` (Chez also takes a string or `#f`; checked code uses symbols, as `make-who-condition` does, D138), `msg` a `string`, each irritant any type of its own; the result is left open. `(format fmt arg …)`: `fmt` is a `string`, each `arg` any type of its own, the result a `string`; `(printf fmt arg …)` the same with result `void`. Chez's other forms of `format` (`#f`, `#t` or a port first) are not in the subset: with `#t` or a port the result is not a string. Too few arguments: `wrong number of arguments: expected at least N, got M`; the given ones are still checked and the result kept. The directives of a format string are not checked against its arguments (Chez does it at run time). A direct call and an `apply` (D144) share the fixed arguments and the result. `(guard (c clause …) body …)`: `c` is a local of type `condition`; the clauses are typed as `cond`'s (D140), and the clauses, the `else` and the body share one result; without `else` an unmatched condition is raised again, which adds nothing to the result. `not` has no rule yet (its argument is a test, deferred constraints). Rejected: a string or `#f` `who` (a union for one argument, unused); `format`'s destination forms (the result type would depend on a value); checking directives (a lint on literal strings, later if wanted) |
| D146 | (Amended by D148: no `opt_elem` on `B` in the join on `A`; D150: specials as values.) Deferred constraints in the Scheme-checker (M0/S05.T01). One CHR constraint per kind, flat: `test(Id, A, B, L)` holds the test's type, the refined type, an int id from a counter fact and the expression's loc; S05 adds `or-arg`, `unquote` and `value-of` in the same shape. An alternative is checked, never tried: viability is `unifiable_with_occurs_check` on the alternative's equations plus the structural `opt` condition on the element it would make; the rules are "no alternative left: error at `L`; one left: apply it with one `=`, both sides at once; else wait", so a stored constraint always holds unbound variables and wakes on any binding (D136), and no guard can wait (guards only call functions that are total on unbound variables and never bind, like `var`, `nonvar`, `==`, `member` and `unifiable_with_occurs_check`). The `opt` side condition is one fact `opt_elem(T, L)` per `opt(T)` made, posted at every instantiation (all callers pass the use's loc), at `[e => f]`, and when a constraint applies an alternative that makes an `opt` (not when the tested value already was one: that `opt` got its fact where it was made); it reports `opt(T) is not allowed: T can be #f` (code `bad_opt`) at `L` when `T` becomes `bool`, `opt(…)`, `datum` or `any`, and two join rules with `test` drop the `bool` alternative when `A` or `B` is an opt element (YCHR's "a residual check sees a later evidence fact", as two stored facts; unlike YCHR's evidence it acts when the variable is bound, not when it is rigid). So `(define (f x) (some x) (if x 1 0))` is an error (`opt(opt(α))`, at the `some`), in either order. Group end, after the mono names join the environment and before generalization: ids and locs are gathered by a propagation rule (no constraint is re-stored); a constraint whose variables meet the environment grows it and waits, to a fixpoint (one that shares a variable with a waiter waits too); the rest are forced in source order by loc, each force applying the first alternative still viable (YCHR wakes the constraints on a variable at each `=`, so the decision rules run before the next force: GHC's Note [Must simplify after defaulting]); then `opt_elem` facts out of the environment are dropped (D127). Library end, before the field check (D142): what is left is forced in loc order (`value-of` is an error instead, D150), every `opt_elem` is dropped. A test that is neither a `bool` nor an `opt` is `this expression has type T, but a test was expected (a bool or an opt)` (code `not_a_test`), at the test, with the types as they are then. `(not t)`: `t` is a test, the result `bool`; another count is `arg_count` with the result kept; `not` as a value is `α → bool` with a `test` on `α`; the other specials as values are errors (D150). Constraint by constraint in source order differs from GHC's per-variable grouping (Default.hs): two kinds on one variable can give a different result in the other order (D128 f, by design). Amends D140 (a test was a `bool`) and D145 (`not`). Rejected: a generic `alt(Id, Ctx, Alternatives)` (four fixed shapes, no interpreter needed); `copy_term` trials (detach environment variables, cost); a phase tag on waiters (re-gathering a few facts per group end is cheaper than an argument on every constraint); moving constraints into an inert fact during defaulting (a re-store per constraint, and the neighbours stop watching); a dedicated "both alternatives dead" rule for the join on `A` (binding `A = opt(B)`, with no new `opt_elem` on `B`, and letting the stored `opt_elem` report gives one error at the opt's loc either way; amended by D148, which dropped the `opt_elem` on `B` that gave a second report) |
| D147 | (Amended by D148: `and` and `or` as values; D150: shaped locals.) Refinement in the Scheme-checker (M0/S05.T02). A test on a local variable `x` with one type `T` posts `test(Id, T, B, L)` and refines `x` to `B` where the test holds; the arm's uses bind `B`, which decides the test (`(if x (+ x 1) 0)` makes `x` an `opt(number)`; `(if x (some x) none)` is `opt(β) → opt(β)` through the `opt_elem` join on `B`, D146). A refinement is a fact `refined(binder, stack)` per local, the innermost type first, pushed before an arm is inferred and popped after it, in the same rule body; three lookup rules (value, call, `apply`) read the top of the stack before the `local` fact. This is safe because a CHR body runs its goals in order and to completion, and no lookup rule can wait, so no lookup outlives its scope; at group end a `refined` fact left is a panic. `infer_test(E, Holds, Fails)` builds the two lists structurally: a variable gives `Holds = [refine(x, B)]` and `Fails = []` (a variable that fails is `#f`: its type does not change), `not` swaps, `and` chains the holds (each argument under the earlier ones), `or` chains the fails, anything else gives two empty lists. `if`, `when`, `unless`, each `cond` and `guard` clause (under the fails of the earlier clauses, its own holds for its body; `else` under all the fails), `(assert t)` for the rest of its body (a nested `begin` is a body of its own; an `assert` that is last, or used as a value, refines nothing); `[e => f]` is unchanged (D140) and refines nothing on the fail side; `and` and `or` as values keep the `bool` result (T03) but their arguments already refine each other. Never refined: a `set!` local (the driver's walk collects the binder locs of the locals a `set!` targets, and `group` gets a third field `set_locals`, an internal contract, `--dump-groups` unchanged), a top-level name (one type for the library, assignable from any group; the spec's "variables" means local variables), a non-variable test (no binder; bind first), a local with several types or a rest type (its use is a `value-of`, D150). A test on an already refined variable tests the refined type, so `(if x (if x (+ x 1) 0) 0)` is an error (the inner test makes `x` an `opt(number)` where the outer test holds, and an `opt` of an `opt` is not allowed) and `(if x (if x 1 2) 3)` is a `bool → number`. No new message: a use of the unrefined content is `unify`'s mismatch at the use, a non-variable test whose content is used is `not_a_test` at the test. Rejected: an environment argument on every `infer` rule (a hundred rules touched for one fact); refining top-level names (group-scoped facts for a library-wide type); detecting `set!` locals in the typechecker (the `set!` may come after the test, or sit in a lambda inferred earlier); one `refined` fact per binder without a stack (`(if x (if x 1 2) 3)` would lose the outer type at the inner pop) |
| D148 | `or-arg` and the results of `and` and `or` in the Scheme-checker (M0/S05.T03). `(and e₁ … eₙ)` outside a test position has the type of `eₙ`, with a `test` on it (its refined type unused); the earlier arguments are tests and refine the later ones (D147); so `(and p (some (snd p)))` is an `opt(β)`, and `(and x x)` with `x : opt(τ)` is an error (the second `x` is refined to `τ`, then tested). `(or e₁ … eₙ)` outside a test position has the type `γ` of `eₙ`, and each earlier argument of type `α` posts `or_arg(Id, α, γ, L)`, after `eₙ` is inferred; `(or e)` is `e`; `(and)` and `(or)` are `bool`. In a test position both are as D147. The context's result is unified before the arguments. The alternatives are checked as in D146: 1. `α = γ = bool`, 2. `α = opt(γ)` with `γ` not a type that can be `#f`, 3. `α = γ = opt(δ)` (`unifiable_with_occurs_check([α, α], [γ, opt(_)])`); 1 and 2 share `test`'s checks and code. When alternative 3 is the only one left, one side is already an `opt` (two variables still have alternative 1), and that `opt`'s own side condition covers it, so it has no `opt` check of its own. A stored `or_arg` has `γ` unbound. Two joins with `opt_elem`: on `γ` (only alternative 2 is left) and on `α` (all are dead; `α = opt(γ)` is applied with no new `opt_elem` on `γ`, and the stored one reports `opt(opt(…))` at the opt's loc, as D146 does for `test`), so a later use of `γ` adds no second report; neither fires when `α` is `γ`. Defaulting takes alternative 1, else 2, so `(define (f x d) (or (some x) d))` is `α α → α` (the known limit) and an `or` whose last argument is an `error` call gets the content type. The arguments of a value `or` see the earlier ones as failed, through `not` and nested `or`s only (a variable that fails refines nothing). An `or_arg` with no alternative is an error at the earlier argument, code `bad_or_arg`, with a text by `γ` (the last argument's type, or what the context made of it): `this expression has type T, but opt(U) was expected: the result of the or has type U`, and for `bool` (`but bool was expected: … has type bool`), an `opt` (`but opt(U) was expected: … has type opt(U)`), `datum` or `any` (`but the result of the or has type datum, and opt(datum) is not allowed`) and an unknown `γ` (`but each argument of the or but the last must be a bool or an opt`). The source order of defaults can now change a result (an `or_arg` with an `opt` argument and any other deferred constraint on one variable, a `test` or another `or_arg`: the first forced fixes it), as D128 (f) allows; tests pin that the order is by loc, not by posting order (two groups in reverse dependency order, and a nested `or`). Amends D140 and D147 (`and` and `or` as values gave a `bool`) and D146 (the join on `A`). Rejected: posting each `or_arg` right after its argument (binds `γ` early, the error lands at the last argument as a plain mismatch); a `test` on each value `or` argument (D147's stopgap: the spec says only `or-arg`); an `opt` check on alternative 3 (it can't reject, or it reports twice) |
| D149 | (Amended by D211: unquote also takes a `bytevector`, so the alternatives are seven.) Typed quotes and `unquote` in the Scheme-checker (M0/S05.T04). A quote is typed from its data, from the items up: atoms by their type, `'()` a `list(α)`, a proper list a `list(τ)`, any other pair a `pair(α, β)`, a vector a `vector(τ)`; each element is typed on its own and unified with the element type at the element, and the first that differs is a plain mismatch there (so `'((a 1 2))` fails at the `1`, number against symbol); the rest of that list is not checked against it again, only typed. No quote is a `datum`: `'()` where a `datum` is expected is an error; the empty `datum` is `` `() ``. Every quasiquote is a `datum` (as before). `,x` posts `unquote(Id, α, F, L)` after `x : α` is inferred, `L` the loc of `x` and `F` the form, for the message; `,@x` infers `x` against `list(α)` and posts the same on `α` (a non-list is a plain mismatch). `,x` after a dot posts `unquote` on the whole type `τ` of `x`, with the six and `list(β)` as alternatives: a `τ` bound to `list(β)` turns into an `unquote` on `β` (same id; the rule matches only a bound `τ`, so nothing binds), any other bound `τ` is checked against the six. So a `datum` tail (`` `(,head . ,args) `` with `args : datum`), a `symbol` one (`` `(lambda (a . ,rest) …) ``, an improper list, still a `datum`) and a list one (`` `(a . ,xs) ``, like `` `(a ,@xs) ``) all type. The alternatives `datum`, `symbol`, `number`, `string`, `char`, `bool` are constants, so a bound `α` is either one of them (done) or an error, code `bad_unquote` (`this expression has type T, but unquote takes a datum, symbol, number, string, char or bool`; for `,@x` `… type list(T), but unquote-splicing takes a list of …`; after a dot `… type T, but unquote after a dot takes a datum, symbol, number, string, char or bool, or a list of one of them`, with `T` the whole type of `x`), and a stored `unquote` holds one free variable. The force of every form takes `datum`, or `symbol` when an `opt_elem` holds `α` (`datum` and `bool` would make a bad opt, D146's drop rule; if `α` is later bound to one, the `opt_elem` reports). So ``(define (gen-ref v) `(unbox ,v))`` is `datum → datum`, `` (define (f xs) `(a ,@xs)) `` is `list(datum) → datum`, and `` (define (f xs) `(a . ,xs)) `` is `datum → datum`. Nested quasiquotes and vectors in a template stay syntax errors (D133). Extends D128 (h), D146. Rejected: typing a quote top-down against the expected type (the message shows fresh variables, `pair(α, β)`); one error per bad element (`'(a 1 2 3)` gave three); a dedicated message for a mixed alist (the plain mismatch at the element is precise); a stored join with `opt_elem` (four constants stay, it can only change the default); `,x` after a dot taking only the six (a list tail is the common use); `,x` after a dot taking only a list of the six (a `datum` tail, as in `` `(,head . ,args) ``, and a symbol tail, as in a rest lambda list, are valid code) |
| D150 | `value-of` in the Scheme-checker (M0/S05.T05). A name with several signatures or a rest signature (imported, own top-level or local) used as a value posts `value_of(Id, Src, Tys, K, A, L)`, `A` the use's type, after `A` is unified with the context. It decides by count: once `A` is a function with N fixed parameters, the first signature that takes N arguments is used (D144's first fit), a rest signature `τ₁ … τₖ σ* → ρ` widened to `τ₁ … τₖ σ … σ → ρ`, and `A` is unified with it (an instance, for an imported or generalized name); a mismatch is the plain one at the use. So `+` at `fold-left`'s `(fun (a b) a)` is `number number → number`, and `(map area (list "a"))` with `area` a one- or two-argument `case-lambda` fails at the list (the first argument fixes `area` at `number → number`). By count, not by unification: Scheme runs the first clause that takes the count, so with overlapping clauses the one that unifies may be one that never runs; table signatures never share a count, so for imports both give the same. While `A` is a variable the constraint waits; then every signature still unifies, so nothing else could decide it earlier. No count fits: D144's `no signature of NAME takes N arguments: it takes …`. `A` not a function (or a function with a rest, which no checked code makes): `no signature of NAME has type T: it has S₁ \| S₂`. No default: at its group end, or at the library end when `A` meets the environment, an open one is `NAME has several signatures, and this use does not say which: S₁ \| S₂` (or `NAME has a rest parameter, and this use does not say how many arguments it takes: S`), code `bad_value_of`, and the use stays untyped. A later group can still decide one that waits (`(define g +)` then `(g 1 2)`). Ties in source order are broken by id. A test on such a name (`(if area 1 0)`) posts a `test` and a `value_of` on one `A`; a function is never a test, so a join drops both and reports `NAME is a function, but a test was expected (a bool or an opt): it has S₁ \| S₂` (code `not_a_test`) at the test. `values`, `apply`, `error`, `raise`, `format` and `printf` used as values are `NAME cannot be used as a value` (code `special_value`); `not` as a value is D146's. Amends D144, D146 and D147. Rejected: choosing by unification with each signature (unsound with overlapping clauses, and never earlier); defaulting to the first signature (the spec says no default); widening a rest signature before the count is known (no count to widen to); waiting when only the signatures meet the environment (only the use type decides; a case-lambda reading a mono box would make the error land on valid code) |
| D151 | Typing of `match` in the Scheme-checker (M0/S06.T01). The subject is inferred as one value of type `τ`; then each clause's pattern is typed against `τ`, top down, before its body. `(C p₁ … pₙ)` takes a fresh instance of `C`'s schema signature `F₁ … Fₙ → R` (so its `opt` fields get their side condition, D146), unifies `τ` with `R`, then each `pᵢ` against `Fᵢ`; `()` is `list(α)`; `(cons p q)` is `list(α)` with `p : α` and `q : list(α)`; `(pair p q)` is `pair(α, β)`; a variable is a plain local of the type it meets, so a test refines it (D147) and a `set!` on it is seen; `_` takes any type. The subject's type, and so the earlier patterns', is the expected one: a pattern that does not fit is `this pattern has type list(α), but shapes:shape was expected` at the pattern (code `type_mismatch`), and its sub-patterns are still typed against its own shape. The clauses and the `else` share the form's result (D143). A `match` never tests `#f`, so a `match` on an `opt(τ)` is a mismatch, reported at the first pattern; `(if x (match x …) …)` refines `x` and the patterns fix the type of the refined `x`. A constructor pattern with the wrong number of sub-patterns is a front-end error at the pattern (code `bad_pattern`), so with `--no-types` too: `sh:point takes 2 fields, but the pattern has 1` (`takes 1 field`, `takes no fields`, `has none`); the clause is dropped, like other bad patterns. The count comes from the schema, which the scope keeps per imported module. Exhaustiveness and redundancy are not part of this decision (§2.3). |
| D152 | Exhaustiveness and redundancy of `match` in the Scheme-checker (M0/S06.T02). Extends D151. Human's decision (2026-11-16): they are computed in Scheme, by a checked library `(checker exhaust)` that the driver calls after the CHR session of a typed library, not in YCHR (§2.3 otherwise says the checker is written in YCHR). No types are needed: there are no literals and no guards, so every column is enumerable; the constructors of a column come from the schema of any constructor in it (all of them, in schema order); `()` and `cons` are the two constructors of a list, `pair` the one of a pair; a variable is `_`. A missing case is found with Maranget's algorithm, ported from YCHR's `Exhaustiveness.hs` (`findMissing`), and the example is: in a column where every constructor appears, the first in schema order with a gap below it; in a column where some are missing, the first missing one with `_` fields; `_` for a column with no constructor. It is printed in pattern syntax, constructors spelled with the prefix the source used for their module in that `match`, `()`, `(cons p q)`, `(pair p q)` unprefixed, nullary constructors in parens: `(core:app (core:ref _ _) _)`. A clause is redundant when it is not useful (Maranget 2007, §3.1, `U_rec`) against all the clauses above it, redundant ones included; every such clause is reported. An `else` is redundant when the clauses above it have no missing case. Wiring (amended, M0/S06.T03): the driver runs the check after the CHR session of each typed library, on every `match` of it (found by a walk in `(checker matches)`), so not with `--no-types` and not on a library that is not typed. A `match` is skipped when a type diag of the session is at the loc of one of its patterns, sub-patterns included (a pattern mismatch and a `bad_opt` from a constructor's instance are reported there): its rows may mix families, and the answer would be a second, wrong error. The families come from the schemas the library's scope imports (`scope-schema`); the rows and the prefixes of the example come from the same patterns. Codes and messages: `missing_case` at the `match`, `missing case: (core:app (core:ref _ _) _)` (only without an `else`); `redundant_clause` at each dead clause, `this clause can never match: the clauses above cover it`; `redundant_else` at the `else`, `else is never used: the clauses above cover every case`. A missing case and a dead clause in one `match` are both reported. These diags count as type diags: sorted with them and under the type diag cap (D153). Rejected: `checker/exhaust.chr` as YCHR functions (functions can't read the store, so each constructor pattern needs its family as a new fact; list code in YCHR functions is long; tests need a session); a host function called from the `match` rule (more host state, runs in the middle of solving); YCHR's first-constructor example for an all-`_` column (needs the column's type). |
| D153 | (Amended by D157: CI installs GHC 9.14.1 and cabal 3.16.1.0 with a pinned, sha256-checked ghcup 0.2.6.2 binary; `ychr` is still built with Fedora's GHC; by D179: CI builds the pinned Chez from the release tarball.) The cap flag and the required check (M0/S07.T03). Human's decisions (2026-11-16). `vhc-check --max-type-errors N` sets the most type diags shown per library: 50 when not given, 0 for no cap (D139's cut otherwise unchanged). N is digits only; another value, a missing one, or the option given twice is a usage error (exit 2). `make check` types by default (`CHECK_FLAGS` is empty) and `make ci` runs build, test and check. The GitHub workflow `.github/workflows/ci.yml` runs `make ci` on a push to `master` and on every pull request, in a `fedora:43` container with Chez, GHC and cabal-install from the distro; it builds `ychr` from source (`https://github.com/lortabac/ychr.git`) at the commit in `tools/ychr-commit`, cached by that commit. No secrets. The human makes its job `ci` a required check on GitHub once it is green. Amends D135, D139. Rejected: no flag, editing the cap in the source for a triage (an edit to revert each time); ghcup in CI (a new dependency, only if the distro GHC can't build YCHR) |
| D154 | `vhc-check --stats` (M0/S07.T05). Human's decision (2026-11-16). After the dump, stdout gets one line per library in check order, chased ones too, then a total line, as `key value` pairs in a fixed order: `stats PATH lines N front_ms N types_ms N match_ms N store N alloc_kb N`; `stats-total units N typed N lines N front_ms N types_ms N match_ms N store_max N alloc_kb N run_ms N cpu_ms N gc_ms N`. Times are wall clock (`time-monotonic`), integer ms. `front_ms`: read, header, scope, AST, and groups and facts when typed; a library's source or schema is read once, in the `front_ms` of the first unit that imports it; the total is one window around the whole front end (library order and the env included) plus the groups and facts. `types_ms`: the CHR session (`check-library`). `match_ms`: match checks, sort, cap. `store`: alive constraints at the session end, the told sig facts included (YCHR's `%write-store-to-list`), read outside the windows; not the peak. `alloc_kb`: KB from the `bytes-allocated` + `bytes-deallocated` difference over the windows. `run_ms`, `cpu_ms`, `gc_ms` span `run!` until the stats print; `cpu_ms` shows a busy machine. Only in `run_ms` (in no window): the sig tables, the path walk, the final sort, the dump and the printing. `-` for a step that didn't run; with nothing typed the total has `types_ms 0`, `match_ms 0` and `store_max -`. Exit status, stderr and dumps unchanged; nothing on exit 2; twice is a usage error. Amends D135. Rejected: no flag, a bench tool that runs the driver's steps itself (a copy of `type-unit!` that goes stale); library names as the key (the path is what `lines` and the diags use); the peak store (needs a YCHR hook) |
| D155 | (Amended by D182: H5 on Chez 10.4.1.) H5 on the Scheme-checker: method and M0 result (M0/S07.T05). **Verdict: under the threshold; linear to 20k lines per library except one group sharing one type variable (`groupall`)** (reference machine, 2026-11-17, after YCHR's store fix). Threshold (goal-draft gap 15, accepted 2026-11-13): flag if the typed checker takes more than 10× Chez's compile time of the same files, or more than 2 s per 1000 lines, on the reference machine. Method: the rules of §1.1 that apply: wall clock, whole process, start-up included, one machine and session, rounds interleaved (plain typed, `--stats`, `--no-types`, compile), 1 warm-up + 5 rounds, median (min and max printed, not deciding). Checker time: a plain typed `vhc-check checker tests/sample vhc` after `make build`. Reference: Chez `compile-library` of the same files at optimize-level 2 into a fresh object dir, timed per file and summed (the child's start-up left out); imports prebuilt and not counted (D117): the YCHR runtime, the generated libraries, and `vhc/std.sls` and `checker/hosts.sls`, which the generated CHR program imports (compiled again they get new library ids, and then Chez compiles the 2.35 MB generated program again, ≈ 7 s; the first guess of ≈ 7.6 s for the compile was that). Per 1000 lines: the units' lines (the trusted `vhc/` files left out, though `vhc/match.sls` is in the compile sum: a bit conservative). Tool: `make bench-check` (`tools/bench-check.ss`), not in `make ci`. Scale: synthetic libraries of 1k, 2k, 5k, 10k and 20k lines in six shapes (`spikes/h5-checker/`: `flat`, `locals`, `group20`, `groupall`, `deferred`, `match`), no `(ychr generated …)` import, one process per file, 1 warm-up + 3 rounds; from the `types_ms` medians, growth = the marginal ms per 1000 lines at 10k–20k over the one at 2k–5k (not from 1k: one GC is 13–15 ms, a big share of the 1k times); ≤ 1.5 linear, 1.5–2 run again with 5 rounds, more not linear. First result (YCHR `db8b9b39`): not linear on `flat`, `group20` and `deferred` (growth 2.6–2.8 from 1k), as the time followed the number of top-level defines: a lookup by `(Origin, Name)` was driven by the origin, the same for every own name, and copied its bucket; dead constraints were never dropped, so each group end scanned every `local` and open result ever told. Fixed in YCHR (`docs/ychr-store-index.md`, YCHR #112–#114, pinned at `1486ac9b`); no checker change. Sandbox, the earlier record (2026-11-17, Chez 10.3.0, YCHR `1486ac9b`, two runs): plain typed 0.45 / 0.44 s, compile sum 0.54 / 0.48 s, ratio 0.83 / 0.92; 0.057 / 0.056 s per 1000 lines (CHR session 90 / 95 ms, 0.012 s per 1000 lines; it was 105–157 ms; `docs/ychr-store-index.md` expected ≈ 89 ms or less: the same within noise, one GC is 13–15 ms); typed − untyped 0.12 / 0.11 s; store ≤ 1185; 318 MB allocated (was 345 MB). The front end holds a fixed cost of ≈ 0.2 s per run: the first importer of `(ychr generated checker)` (`checker/session.sls`) reads its 2.35 MB source for the export list; without it the front end is ≈ 0.007 s per 1000 lines. So the per-1000-lines figure falls as the checked set grows. Scale now (two passes): linear on `flat` (growth 0.66 / 0.76), `group20` (0.77 / 0.58), `deferred` (0.86 / 0.79), `locals` (0.94 / 0.90) and `match` (0.91 / 0.76); the CHR session at 20k lines is 11–17 ms per 1000 lines (was 23–68). A growth below 1 comes from the fixed cost in the 2k point (the 2k time is no higher than the 1k one), which makes the low marginal high; the 5k–10k and 10k–20k marginals agree within GC noise (10–17 ms per 1000 lines). So the rule can hide a sub-linear fit, never a super-linear one. `groupall` (one group of 2500 defines, a worst case) stays not linear (3.6 / 3.7, 104–110 ms per 1000 lines at 20k): one type variable shared by the whole group gets ≈ 2500 observers, and each binding wakes them all (§12 req 4's fan-out); no compiler library has such a group. The front end's marginals are 2–8 ms per 1000 lines and move with where a GC lands, so their growth is not read. `match_ms` on `match` jumps at 20k (15 → 48 ms): a GC lands in that window (with GC turned off in a scratch launcher it grew linearly; not a tree setup). On one small file the plain run is more than 10× the compile (`flat` 1k: 14.9), as start-up (≈ 0.1 s) is compared with a 10 ms compile; the rule is on the checked set. Reference machine (the human's run, 2026-11-17: AMD Ryzen AI 9 HX 370, Linux, Chez 10.3.0, YCHR `1486ac9b`, VHC `354dee9`, clean tree, load 0.6–1.1): plain typed 0.41 s [0.41 0.43], untyped 0.30 s, compile sum 0.46 s, ratio 0.89 (CHR session alone 0.18); 0.053 s per 1000 lines (CHR session 84 ms, 0.011 s per 1000 lines); front end 0.007 s per 1000 lines without the 192 ms of `checker/session.sls`; store ≤ 1185 and 318 MB allocated, the same as the sandbox. Scale on the reference machine: growth `flat` 0.71, `locals` 0.94, `group20` 0.72, `deferred` 0.89, `match` 0.85 (linear; CHR session at 20k lines 10–16 ms per 1000 lines), `groupall` 3.35 (not linear, 96 ms per 1000 lines at 20k: the finding above). Rejected: CPU time (§1.1 is wall clock); leaving out start-up (§1.1 counts the compiler's); the session alone as checker time (not what a user waits for; printed as a second number); compiling the generated program's imports again in the reference (that times the generated program, which D117 counts as prebuilt); a checker-side work-around for the store costs (name before origin in the facts: fixes only the lookup part, and leans on YCHR's choice of driver) |
| D156 | M1 starts without step P (M1/S01.T01). Human's decision (2026-11-17). M1 has no runtime or compile-time target and reads no phase budget; its Scheme code (reader, printer, Lint over s-expressions) needs nothing beyond Chez 10.3.0 (no errno, no shipped `fasl`, D115's pin not needed); GHC 9.14.1 and cabal 3.16 are installed. P must finish before M2 (S2, S3, S6 need the pinned Chez and the suite); §4 says "before M2" (amends D83). Rejected: waiting for P (nothing in M1 uses it) |
| D157 | M1's dependencies (M1/S01.T01). Human's decision (2026-11-17): the official GHC 9.14.1 source tarball, pinned by sha256 (`2a83779c…c101e77`), downloaded by `tools/boot-source.sh` or taken from `VHC_GHC_SRC`; `ghc` and `cabal` as build tools (`make plugin`); the plugin depends on GHC's boot packages only (`ghc`, `base`, `containers`, `bytestring`, `filepath`, `directory`), so `cabal build --offline` works with no index; no Chez or YCHR change. CI: the distro's GHC is not 9.14.1, so the workflow installs GHC 9.14.1 and cabal 3.16.1.0 with a pinned ghcup 0.2.6.2 binary, sha256-checked; `ychr` is still built with Fedora's GHC (amends D153). Rejected: THC's Git tree as the source (no `configure`, no generated `Lexer.hs`/`Parser.hs`, needs `alex`/`happy`); Hackage dependencies in the plugin |
| D158 | Coercions in the Core format are a summary `(co ROLE FROM TO)` (M1/S01.T01). Human's decision (2026-11-17). GHC's coercion structure (axiom applications, `sym`, `trans`, `nth`, …) is not exported: Lint 3 (M7) checks endpoints only; a `full-coercions` plugin option is added if M7 needs the structure. A documented deviation under §6 (details D3, D88). Rejected for now: the full structure (file size, and a Scheme coercion checker is M7 work) |
| D159 | Lint 1 made precise (M1/S01.T01). Human's decision (2026-11-17). §6's "saturation of constructors and primops" contradicted §7.3 (desugared Core has unsaturated primops, and constructor workers are partially applied, `map Just xs`). Lint 1 is: scoping; no over-application of a constructor worker or primop, exact leading type-argument counts, type and value arguments in the positions of the function's type; representation consistency; the exact list is §6.1. Types of applications are Lint 2 (amends D88). Rejected: requiring saturation (would reject valid desugared Core). (Amended by D171: the Lint 1 list made precise.) |
| D160 | (Amended by D196: version 2, `dictsel` entries.) The Core format and its canonical text (§6.1; M1/S01.T01). One file per module, `<store>/<unit>/<Module>.vcore`, a sequence of one-line entries headed by `(vhc-core 1)`; one schema constructor (`vhc/chr/core.chr`) = one head symbol with its fields in order, nullary constructors as bare symbols, `#f` for an absent optional field; GHC 9.14.1's constructors mirrored, every `Literal` constructor covered, `LitRubbish` and `BuiltinRule` rejected, synonyms expanded, `app` and `lam` flattened; every rule printed once, as a module `rule` entry (GHC keeps those of the module's binders on their IdInfo); a constructor carries its worker's arguments as `(reparg TYPE REP)`, so reps are never computed from types; a unary class (GHC 9.14.1's `UnaryClassTyCon`) is a flag on `class`, and the backend erases its dictionary as CoreToStg does. "Printed back to identical text" means `print(read(F))` is byte-identical to F: UTF-8, LF, single spaces, our own string escapes (`\"`, `\\`, `\n`, `\t`, `\xH…;`), exact rationals for `Float#`/`Double#`, `#vu8` for string literals, decimal integers, `#t`/`#f`; `--pretty` is for humans and never compared. Rejected: a pretty-printed canonical form (two indenters to keep in sync); comparing structures instead of bytes; the file as one `(vhc-core …)` datum (one line per entry is better for diffs and streaming). (Amended by M1/S01.T02: the head was `vhc-core`; it was `vhc_core` because YCHR escaped `-` in generated Scheme names. Amended again by M1/S02.T03b: back to `vhc-core` after YCHR #115 (`f425e2a4`), which keeps `-` and lists the names in the schema, §12 req 11. Amended by M1/S04.T02a2: `(reparg TYPE REP STRICT)`, D166.) |
| D161 | Names in the Core format (M1/S01.T01). External names `(e UNIT MODULE OCC)`, the unit as GHC's `unitString`; a module's own top-level binders are `e` names, with their occ made unique by a `_N` suffix when GHC-generated internal names clash; every other binder is `(l OCC N)`, N a serial numbered by binding occurrence within its top-level entry, so local names never cross entries and an edit to one binding leaves the others' text unchanged (for M6); GHC uniques are never printed; the output is deterministic (tested by compiling twice). No namespace tags on names: the position decides (expression = `Id`, `tcon` = `TyCon`, `tprom`/`acon`/`con` = `DataCon`); the header's export list carries one. Rejected: per-module serials (the default of the approved breakdown; the human chose per-entry serials instead on 2026-11-17, since per-module ones change under unrelated edits and nothing needs them across entries); uniques or occ-plus-unique names (not deterministic across runs). (Amended by M1/S02.T01: only `l` binders count, so an entry's first local binder has serial 0.) |
| D162 | Defaults of the M1 breakdown accepted (M1/S01.T01). Human's decision (2026-11-17): ticks are dropped by the plugin (`SourceNote` needs `-g`, HPC ticks `-fhpc`, both non-goals); a levity-polymorphic or `VecRep` binder is a plugin error naming the binder; exported Core is stored under `build/test-core` (fixtures) and `$(BOOT_DIR)/core` with `BOOT_DIR ?= build/boot` shared by worktrees, nothing committed; the externals section is always written for the boot export and the fixtures (D88's pay-as-you-go stays the plugin option); no primop table in M1 (primops are `extid` entries of `GHC.Internal.Prim`; M2 derives the table from `primops.txt.pp`); plugin options are `[OUTDIR, "externals"?, "verbose"?]` through `-fplugin-library`; fixtures compile at the level of a `-- vhc: -O1` first line, default `-O1`; `docs/haskell-style.md` is the Haskell style guide (written in S01.T03); CI installs GHC 9.14.1 with ghcup and never runs the boot export. (Amended by D174: a fourth option, `keep-going`. Amended by D173: the boot store is `$(BOOT_DIR)/core/<unitString>/` with an absolute `BOOT_DIR`; the boot export also passes `-fplugin-trustworthy`.) |
| D163 | The Core reader reads canonical text only (M1/S02.T01). Human's decision (2026-11-17). It tokenizes the file string itself, one entry per line, in one pass, with no datum tree. Text that is not canonical (§6.1) is a diag with its line and column, columns counting characters: two spaces, a space after `(` or before `)`, a trailing space, `+1`, `01`, `-0`, `2/4`, `4/1`, a flonum, `\x41;`, `\x0a;`, uppercase hex, a `\x` escape that is not a Unicode scalar value (a surrogate or above `10ffff`), an escape outside §6.1's set, a raw character outside `0x20`–`0x7E` in a string, a CR, an empty line, a missing final LF. One diag per bad entry, then reading goes on at the next line; at most 20 diags per file, with no "more errors" diag after the cap. I/O errors and bad UTF-8 raise (the CLI exits 2, D135). A leading BOM is dropped by `read-file->string` (D129) and not reported: a known deviation from §6.1's "no byte order mark" (catching it needs binary-port primitives). Rejected: Chez `get-datum` per line (it accepts and normalizes Chez spellings such as `2/4`, `-0` and `\x41;`, and needs an annotated re-read for a column); a generic reader over the schema (untyped, slower) |
| D164 | Field selector names (M1/S04.T01). Human's decision (2026-11-18, option A). A record field selector's OCC is GHC's mangled `occNameMangledFS`, `$fld:PARENT:LABEL`, PARENT the name of the type's first constructor (or of the pattern synonym), for every field, with or without DuplicateRecordFields. Other occs are unchanged; local (`l`) names keep the plain occ. The string depends only on the Name, so an importing module computes the same one; GHC uses it for the linker symbol (`GHC/Types/Name.hs:709`). No schema, reader or Lint change. Two External top-level binders with one `e` name are a plugin error; two exports with one key are an internal error. Costs: every selector's name changes (`getConst` is `$fld:Const:getConst`), M7's desugarer must use the same spelling, and adding a constructor at the front of a type renames its selectors (GHC's symbols change too). Rejected: a new NAME form with the parent (B: schema, reader, printers, Lint, backend and interfaces all change, for nothing over A); keep rejecting (C: modules with duplicate labels, or NoFieldSelectors next to a same-named function, could not be exported) |
| D165 | Unboxed tuple and sum declarations (M1/S04.T02a). Human's decision (2026-11-18, option U1). An unboxed tuple or sum tycon (`Tuple2#`, `Sum2#`, `Unit#`, …) is printed as `(prim NAME (TCB …) KIND)`, in the declarations of `GHC.Internal.Types` and in the externals of every other module: its fields' reps are variables (`a :: TYPE r1`), which REP can't say. Its constructors are built in (the IR flattens them, D89); their workers are `extid … worker` entries whose type gives the arity. The reader allows `prim` in a module's declarations. Lint 1 checks an `acon` of a `prim` tycon by binder count only (the worker's arrows), with no `REPARG` rule (S05). A representation-polymorphic user newtype (`newtype N (a :: TYPE r)`) is a plugin error (§14). Rejected: a new REP form for a variable, allowed only in declarations (U2: a schema change, and Lint 1 would have to substitute reps at each use); never declaring them and recognizing them by name in Lint 1 (U3: name-based and fragile) |
| D166 | The `REPARG` strictness mark (M1/S04.T02a2). Human's decision (2026-11-18, Q-A of M1/S04.T02a). `REPARG` is `(reparg TYPE REP STRICT)`: STRICT is `#t` when GHC 9.14.1's `dataConRepStrictness` marks the worker argument `MarkedStrict`. The plugin prints the list as is; its length must equal the `REPARG`s' (else an internal error naming the constructor); class dictionary constructors too (all lazy: `FixedBangOpts HsLazy`, `buildClass`) and `type data` ones (marked as GHC marks them: lazy unless StrictData). The backend reads STRICT (§8.1). Rejected: deriving the marks from the `FIELD`s' `IMPLBANG`s (the provisional text of T02a). It was wrong three ways: an unpacked sum is marked strict; an unpacked product's pieces are the inner constructor's `REPARG`s with that constructor's marks, recursively; and unpacking goes through newtypes and type families (`topNormaliseType_maybe`), which the backend can't redo from the declarations. |
| D167 | (Amended by D170: an abstract tycon is an `abstract` extdecl.) The externals section (M1/S04.T07). Plan accepted by the coordinator (2026-11-18). An `extid` for every Id of another module that occurs as a `var` (a rule's HEAD alone gives none; an FCallId is never one), and for the worker of every unboxed tuple or sum constructor an `acon` names, even in `GHC.Internal.Types`, where it is the module's own. TYPE is the Id's type with synonyms expanded, REP its rep (none is a plugin error), IDKIND from `IdDetails` (`DataConWorkId` worker, `PrimOpId` primop, `ClassOpId` classop, `VanillaId`/`RecSelId`/`DataConWrapId`/`DFunId`/`RepPolyId` vanilla, `TickBoxOpId`/`WorkerLikeId` plugin errors). The `extdecl`s are the least set of tycons and axioms of other modules closed under naming: the tycons every entry and every `extid`'s TYPE names, the tycon of each worker, then what each `extdecl` names, plus newtype and closed-family axioms; never instances, associated families, instance axioms or rep tycons that nothing names. References are recorded while converting, so they are exactly what is printed. Sorted and deduplicated by (unit, module, occ); `extdecl`s by the DECL's NAME, axioms by their own. Own references are checked with or without the option. An abstract tycon (hs-boot) is a plugin error (§14 item 20; replaced by D170). A wired-in class's superclass fields get `buildClass`'s lazy bangs. Rejected: a fixed depth (Lint 1 scopes inside `extdecl`s); a separate walk of GHC's Core (it would repeat synonym expansion, coercion summaries and the stable-unfolding choice); worker types from `extdecl`s instead of `extid`s (Lint 1 item 2 takes the `extid`) |
| D168 | Imported `SPECIALISE` requests (M1/S04.T05). Human's decision (2026-11-18, Q3, the defaults). A copy's NAME is `(e U M "$s"++OCC)` of the module, made free with the `_N` rule after every other top-level occ is taken; every pragma of `tcg_imp_specs` gives a `spec`, also one GHC drops as useless (our specializer decides). The plugin desugars each pragma in `typeCheckResultAction` with `initDsTc`, as `dsSpec` does, with the module's top-level evidence in scope (the old form's dictionaries are there), not simplified. BNDRs are put in `scopedSort` order (`spe_bndrs` can have a dictionary before the type variable it names). GHC's copy and its `USPEC` rule are found by shape, never by name: a rule of `mg_rules` whose head is a `tcg_imp_specs` function and whose right-hand side is headed by an Internal top-level binder; the copy may be a `rec` of its own, never with another binder. Amends D114 (the request comes from the pragma, not GHC's rule, whose LHS keeps the dictionaries as binders and loses their values). D167 is kept for M1/S04.T07. Rejected: taking the request from GHC's rule (loses the dictionary values); finding the copy by its `$s` name or the `USPEC` rule name (a user can write a rule with that name) |
| D169 | Foreign declarations in the Core format (M1/S04.T06). Human's decision (2026-11-18, Q4, the default): the C types of GHC's capi stub (CTYPE names and headers, `const` for `ConstPtr`) are not exported, only the declaration's header (§14 item 19). An `fcall`'s TYPE is the FCallId's type (for `primcall`, the FFI-normalised declared type, quantified again). For `capi`, TARGET and HEADER come from the declaration in `tcg_fords`, found through the import that owns the call (the label of a capi FCallId in the import's binding, its unfolding template, or an Internal top-level binder these name, the `$wccall` worker); a capi call no import owns is a plugin error. HEADER is for `capi` only: `#f` for `ccall` and `primcall`, also when the declaration names one. An `fexport`'s NAME is GHC's `$fstable` binding (`fd_name`). The `fexport` and `fwrapper` TYPEs are FFI-normalised (`normaliseFfiType`, the sides of `fd_e_ext` and `fd_i_ext`). An `fwrapper`'s STRING is the one function label in the import's binding (§14 item 12 closed); a wrapper import GHC drops has no entry. Order: `tcg_fords`'s, GHC's (per declaration group, exports in source order, then imports last first). Rejected: printing GHC's capi label (its counter moves when an export is added, ISFUN is forced to `#t`, and it has no header); recomputing GHC's counter (depends on GHC internals); decoding the label by C name (ambiguous: two imports of one C function get two labels); the user's function as the `fexport` NAME (loses the export's instantiation and dictionaries) |
| D170 | The `abstract` DECL form (M1/S05.T01). Human's decision (2026-11-18: S04 hand-off, option (a); S05 Q1 = A). A tycon that a module sees through an hs-boot (or hsig) file with no body there (`data T`, a class with no superclasses, methods or associated types, a closed family with no equations: GHC's `isAbstractTyCon` or `AbstractClosedSynFamilyTyCon`) is `(abstract NAME (TCB …) KIND)` in the module's externals, with GHC's binders and result kind and no axiom. It is allowed only inside an `extdecl`: a module-level `abstract` entry is a reader error. Its `TCB` kinds and KIND join the extdecl closure. The module's own tycons are never abstract (the plugin skips hs-boot files), so one is an internal error. Lint 1 takes a `tcon` of it and rejects an `acon`, `tprom` or `dfun` of its constructors (it has none). Closes §14 item 20; amends D167. Rejected: a `data` with no `CON` (b: a `data` with no `CON` says the type has no constructors, while this one has some we can't see); a `prim` (c: the backend would take the type as primitive) |
| D171 | (Extended by D196: the class-op marks rule and the `dictsel` reader checks.) Lint 1 made precise (M1/S05.T02a). Human's decision for (1) to (14) (2026-11-18, S05 Q2 = A, Q3 = A: spec gaps 2–14 as proposed), but for three parts that are the coordinator's (2026-11-18), shown to the human at the S05 hand-off, not part of Q2 or Q3: (1)'s eta-reduction part, (3)'s "a `prim` `acon`'s binders are `id`s", and (15). Amends D159; §6.1's Lint 1 section is the list. (Gap 1, "saturation", was closed by D159.) (1) Over-application (Q2): after a constructor worker's, primop's or `fcall`'s leading `forall`s, its value arguments are at most its type's leading `arrow`s, unless the type after them is a `tv`: then any number may follow (`raise#`, `raiseOverflow#`, `raiseUnderflow#`, `raiseDivZero#`, `keepAlive#`, `tagToEnum#` return a bare variable; `b := Int -> Int` is an ordinary instantiation). Fewer type arguments than leading `forall`s are fine when no value argument follows (the coordinator's, 2026-11-18, shown to the human at the S05 hand-off): GHC's eta reduction (`tryEtaReduce`) turns `\ @b -> MkT @a @b` into `MkT @a`. (2) An `acon` names a constructor of a `data` or `class` declaration, never of a `newtype` (class selectors and dfun bodies match on `C:…`). (3) An `acon` needs the case binder's type to be a `tcon` application of a `data`, `class` or `prim` declaration; another type form, a `family`, a `newtype` or an `abstract` tycon is an error (GHC's `mkBadAltMsg`); a data instance is matched through its `R:…` tycon after a cast; a `prim` `acon`'s binders are `id`s. (4) Alternatives: `default` first and with no binders; the others strictly increasing, by CON TAG for `data`/`class`, by value, code point or bytes (lexicographic) for literals, and only "not twice" for `prim` `acon`s, which have no TAG; an `alit` has no binders; a non-empty case with an `alit` has a `default`; an empty case is allowed (GHC's `checkCaseAlts`, `lintCoreAlt`). (5) One name, one thing: value names (top-level binders, `spec` NAMEs, own `data`/`class` workers, `extid`s), type-level names (declaration and `extdecl` NAMEs, axioms included) and constructor names are each declared once; the names the module declares (top-level binders but GHC's `:Main.main`, `spec` NAMEs, declaration, `CON` and WORKER names) are its own (D161); an `extid` of the module is only an unboxed worker; an `extdecl` of the module is an error. (6) Type-variable binders: alternative, `spec` and `dfun` binders too; TCB, constructor-existential and BRANCH binder lists bind left to right; top-level binders are in scope in every entry, a `nonrec` one's own right-hand side included; "a `nonrec` binder scopes over the body only" is for a local `let`. (7) A `worker` `extid` names a CON of a declaration, or its type's result is a `prim` tycon (an unboxed worker). (8) Foreign entries: an `fexport` NAME is a top-level binder of the module; an `fwrapper` STRING is the label of a `(lit (label … isfunction))` of the module; `fcall`, `fexport` and `fwrapper` TYPEs are scoped like any type. (9) An `fcall` head is checked like a primop (lowering saturates it like one); a `dfun`'s args as an application of its CON's worker. (10) An own `data`/`class` worker has §6.1's derived worker type; its rep is `lifted` if the CON has a REPARG, else read from the declaration's KIND (`TYPE`/`CONSTRAINT` of `BoxedRep Lifted`: `lifted`; of `BoxedRep Unlifted`: `unlifted`; anything else: unknown, and the case-binder rep check is skipped). A newtype worker is no value: a `var` of one is unbound. (11) `zero` binders are exempt from the `rec` and `let`-lambda rep rules, where "unlifted" means any rep but `lifted` and `zero`. (12) Positions: the entry's line from its place in the file, the datum's column by printing the entry again and walking a path of child indices; at most 20 diags per file, the first found, sorted by line and column (as the reader, D163). (13) A file with no externals section gets one message, the other files are still checked, and the exit status is 2 at the end. (14) `abstract` (D170): a `tcon` of it is fine; an `acon`, `tprom` or `dfun` of a constructor of it is an error. (15) The reader, not Lint, rejects an `l` name as an `extid`'s or a `spec`'s NAME and a top-level binder that is not an `id` (a `tybndr` or `cobndr`), as it does for the other NAMEs that name top-level things; without this, such an entry would name nothing Lint could find. It also rejects a local `let` binder that is not an `id`, and a case binder that is a `tybndr`: Lint reads their TYPE and REP. A case binder may be a `cobndr`, as in GHC's `case coercible_sel … of co`. A `cobndr` has no REP, so Lint gives it the rep `zero`. Not checked: the header's EXPORTs and DEPs (synonyms and pattern synonyms have no entry), a `rule`'s or `spec`'s HEAD, the CON WORKER and WRAPPER names of `extdecl`s and own WRAPPER names, uses of `type data` workers, an application whose head is not a `var` or `fcall`, an unapplied worker or primop. Command line: `vhc-core check --lint` and `vhc-core lint`. Rejected: keeping "at most its leading arrows" for a `tv` result (false errors on valid Core); a by-name list of the six primops (fragile, as U3 in D165); reporting every violation (a broken large module would print millions of lines); positions kept by the reader in a datum tree (D163 has none, and every file would pay, not only files with diags) |
| D172 | A `coarg` as a tail expression (M1/S06.T01). Human's decision (2026-11-19, S06 Q1 = A); closes §14 item 17. In GHC Core a `Coercion` is a term of a zero-rep equality type (`~#`, `~R#`). The superclass selectors of `~`, `~~` and `Coercible` (`eq_sel`, `heq_sel`, `coercible_sel`; `mkDictSelRhs`) are `\ @k @a @b d -> case d of K co -> co`, `K` being `Eq#`, `HEq#` or `MkCoercible`, and that `co` is `Coercion (CoVarCo co)` (`varToCoreExpr`). The plugin prints a `Coercion` in any expression position as `(coarg CO)`. Lint 1 (A3) accepts a `coarg` as an argument of `app`, `rule` or `dfun`, and as the body of a `lam` or `let` or an alternative's right-hand side; elsewhere it is an error. The rule is local to each position. Its rep is `zero`, as a `cobndr` case binder's (D171 (15)), for the backend: Lint doesn't compute it; that CO's type is an equality is Lint 2's. Lint's message stays "coarg outside an argument position" and also covers the other wrong places. No schema, reader or printer change. The backend gives such an expression no code, as any zero-rep value (`State#`). User Haskell can't produce it (`~#` can't be named), so the tests are hand-written Lint fixtures and the boot export (M1/S06.T06). Rejected: omitting the three selectors (breaks "selectors are ordinary bindings of the module"; M2 and M7 would build them in by name, and a use inside `GHC.Internal.Types` would be unbound); a clearer plugin error only (the boot export stops at `GHC.Internal.Types`) |
| D173 | The boot-export recipe (M1/S06.T05). Human's decision (2026-11-19, S06 Q5 = A: spec gaps 1–9 as proposed). Amends D105, D110 and D162. Each boot package is built with Cabal's `Setup` (`configure`, `build`, `register --inplace --gen-pkg-config`), driven by `tools/boot-export.sh` after THC's recipe (`src/driver/THC/Driver/Wired.hs`), without THC's per-module driver (needed only on Windows and to exclude `GHC.Internal.Prim`). `ghc-internal` is `build-type: Configure` and uses its own `Setup.hs` (`autoconfUserHooks`); `ghc-prim` and `base` are `Simple` and use a `defaultMain` `Setup`; both are compiled against the global DB's `Cabal`. (1) **Unit ids.** In 9.14.1 only `ghc-internal` and `rts` are wired in. Each package is configured with `--ipid` set to the installed GHC's id (`ghc-pkg field PKG id`; for this GHC `ghc-internal-9.1401.0-20f5`, `ghc-prim-0.13.1-60a4`, `base-4.22.0.0-2cc2`). `ghc-internal`'s own `.cabal` adds `-this-unit-id ghc-internal` after Cabal's, so its interfaces and objects say `ghc-internal` and GHC's wiring renames the registered id, as with Hadrian; the id must stay, since the installed `ghc-prim`'s re-exports name it. `base` and `ghc-prim` keep their hashed ids, so the boot Core's names are the names user Core refers to (§6.1 Names). `boot-source` with a tree stamp in `src/.done` and no `VHC_GHC_SRC` keeps using the stamped tree, so the step keys do not change. With a sha stamp, no `VHC_GHC_SRC` and no tarball in `src/`, it exits 1 and does not download (the human's decision of 2026-11-19, M1 hand-off): the user sets `VHC_GHC_SRC` or removes `src/.done`. A download happens only with no stamp at all. Every `Setup configure` uses `--package-db=clear --package-db=$(BOOT_DIR)/db`. `db/` starts with the global DB's `rts` entry, its `${pkgroot}` made absolute. The global DB is never in the stack, so two units with one id never meet. Cabal's own register refuses a stack without the global DB, so `Setup register --inplace --gen-pkg-config` only writes the entry and `ghc-pkg --global-package-db=$(BOOT_DIR)/db --no-user-package-db register` adds it; the result is the same inplace entry. `register`, `check`, `field` and `list` on `db/` use that form too, so the global DB is not read; `recache` names `db/` directly. (2) **`GHC.Internal.Prim`** is virtual: GHC keeps none of its bindings and serves a built-in interface. It is compiled from `genprimopcode --make-haskell-source`, Hadrian's way, and gets no `.vcore`, because the plugin skips `gHC_PRIM`. Its primops and tycons reach every user as `extid`s and `prim` extdecls (D162, D165). M1's criterion excludes it. On x86_64-linux with the native backend, `ghc-internal` exports 266 modules (267 minus `Prim`), `base` 241 and the `ghc-prim` shell 1. (3) **Generated files.** The release lacks both of the `.cabal`'s `autogen-modules`: `GHC.Internal.PrimopWrappers` (`--make-haskell-wrappers`) and `GHC.Internal.Prim` (`--make-haskell-source`), both made from the preprocessed `primops.txt.pp`. GHC's top-level configure copies `utils/fs/fs.c` and `fs.h` into the package; the export does the same. The `.cabal` is written from `.cabal.in` (`@ProjectVersionForLib@`, `@ProjectVersion@`, `@ProjectVersionMunged@`, `@SourceRoot@`, `@Suffix@`), and no `@Name@` may be left. (4) **Bignum.** `-f bignum-native` (D30), while the installed GHC uses GMP. In the source, only `GHC.Internal.Bignum.Backend.Selected` and `Backend.Native`'s imports differ; the Core of bignum users differs through inlining. `Backend.GMP` and `gmp_wrappers.c` are not built, and `configure` (no `--with-gmp`) does not look for GMP. (5) **`-fplugin-trustworthy`.** A `typeCheckResultAction` makes GHC mark every module unsafe, so `base`'s `Safe` modules could not import `ghc-internal`'s. The boot export passes the flag; it does not change Core, and the fixtures don't need it. (6) **Store.** `$(BOOT_DIR)/core/<unitString>/<Module>.vcore`, the fixtures' rule: `core/ghc-internal`, `core/ghc-prim-0.13.1-60a4`, `core/base-4.22.0.0-2cc2`. With `keep-going`, a failed module has `<Module>.error` instead (D174). `BOOT_DIR` is absolute and has no space, quote, colon, semicolon or backslash, because it goes into the `-fplugin-library` string. (7) **What is kept.** For now every Cabal build dir is kept (`dist/<package>`, objects too). M1/S07.T03 records their size, and §14 may ask to prune them (item 27). D105's "only the interfaces the next package needs" is the goal. (8) **Platforms.** `configure` runs with the installed GHC's C compiler, with `CPPFLAGS=-I` the package copy. Its outputs go to Cabal's build dir (`dist/ghc-internal/build`), not the sources, and they are this machine's: they follow its libc and kernel headers (§5.4). For example, `CONST_EFTYPE` is 134 here and −1 in the installed GHC's headers. The tooling targets x86_64-linux only. It logs the host, and on another host it warns but does not refuse. (9) **boot-check** reads, prints and compares, and lints every `.vcore`, one file at a time. It prints a table per unit (modules, MB, lines, read, print and lint ms, diags, errors) and writes `check/modules.tsv` and `check/diags.txt`. It counts `.error` files as failures. A file it can't check (not UTF-8, unreadable, no externals) is a row with status `problem` (the others are `ok`, `diag` and `error`), and the run goes on. It exits 0 when every file is ok, 1 on a diag or an `.error`, and 2 on a problem file or a tool problem, like `vhc-core` (D135). `make boot-check` first runs `boot-export.sh verify`: every step's stamp is current and each `core/<unit>/` has exactly the modules of its `dist/<pkg>/vhc-modules`, for the three units and no other; a failed verify is status 2. Make exits 2 on any non-zero, so only the last line, `boot-check: status N`, tells 1 from 2. Rejected: `--ipid=ghc-internal`/`base` (base's names would differ from user Core's); configuring against the global DB, as THC does (THC never registers, and `register --inplace` would give two units one id); Hadrian (D105) |
| D174 | The plugin's `keep-going` option (M1/S06.T01). Human's decision (2026-11-19, S06 Q2 = A). Amends D162. Plugin options are `[OUTDIR, "externals"?, "verbose"?, "keep-going"?]`, after OUTDIR in any order, each at most once. No OUTDIR, or an unknown or duplicate option, fails the compile. Without `keep-going` a plugin error fails the module, as before. With it, the plugin prints the same `vhc-export: MODULE: …` line on stderr, writes it (one line, LF) to `OUTDIR/UNIT/MODULE.error` through a `.tmp` and a rename, removes a `MODULE.vcore` left by an earlier run, and gives the module back to GHC unchanged, so GHC compiles it and the modules that import it. An error in the typecheck hook (an imported `SPECIALISE` the plugin can't desugar) is written by the Core pass the same way, so with no code generation (`-fno-code`), or if GHC fails later, it writes no `.error`. With or without the option, a module exported without error first removes a `MODULE.error` left by an earlier run. Each path removes the other file before it writes, so a crash in between leaves neither. A GHC error, or a GHC panic inside the plugin, still fails the compile. The boot export uses the option, so one build lists every plugin error (S07); `boot-check` counts `.error` files as failures. The fixtures don't use it. Rejected: no option (one failure class per full rebuild, about 10 min each) |
| D175 | The unfolding of a `RepPolyId` (M1/S07.T02a). Human's decision (2026-11-19, M1/S07 Q1 = A). Amends §6.1's "never silently dropped" and D40's unfolding mapping for one IdDetails. A binder whose `idDetails` is `RepPolyId` and whose unfolding is compulsory gets `nounf`; its pragma, type, rep and right-hand side are exported as usual. GHC 9.14.1 binds one, `unsafeCoerce#` (`magicDefns`, `HsToCore.hs:712`; `patchMagicDefns`, `HsToCore.hs:686-787`). Its right-hand side is the stub `error "…not unfolded"`; its compulsory unfolding binds `v :: a` with `a :: TYPE r1`, which REP can't say. The other rep-polymorphic magic Ids are wired in and have no binding. No use site changes: no other module's Core uses it (boot export: 3 `(export nsvar …)` in base `GHC.Exts`, base `Unsafe.Coerce`, ghc-internal `GHC.Internal.Exts`; no `var`, `extid` or `extdecl`). GHC inlines it at each use, since the occurrence carries the compulsory unfolding (`SimpleOpt.hs:368-374`; `T16650a.hs`, -O0 and -O1). This is not a general property of compulsory unfoldings: default methods stay as vars in their own module. A reference that is left calls the stub, as in GHC. M2 never lowers a reference to `unsafeCoerce#` (none exists). Every other unknown-rep binder stays a plugin error (D162). No schema, reader, printer or Lint change. M7's desugarer must inline it (§14 item 21; §8.3 calls it the identity). Rejected: B, a REP for a rep variable (a schema change through the plugin, reader, printers, Lint rep rules, goldens and M2, for one unused unfolding; would also serve §14 item 16 later); C, dropping the binding (the name is still exported); D, a made-up rep (wrong Core) |
| D176 | M1 measurements (M1/S07.T03). Human's decision (2026-11-19, M1/S07 Q2 = A, Q4 = A). All numbers but the reference run at the end are sandbox numbers (24 cores, 62 GB), relative only (D117); medians of 3, method and tables in `spikes/boot-export/README.md`. Boot export, `-j8`: genprim 2.0 s, ghc-internal configure 18.9 s, ghc-internal build with the plugin 158 s (peak RSS 3.0 GB), ghc-prim 3.8 s, base 12.6 s; all steps 195 s; the no-op rerun 0.4 s. The plugin's cost (same `Setup build`, without its two options): ghc-internal 2.06 times the wall and 1.96 times the CPU (about 2.0, plus or minus 7% over sessions; 2 CPU-minutes more; RSS 3.1 GB against 0.9 GB), base 1.38 and 1.35 times. The Core: 358 MB, 79,911 entries (lines) in 508 files (ghc-internal 327 MB, base 31 MB, ghc-prim 14 KB); `nonrec` and `rec` entries are 87.6% of the bytes, externals 9.9%, the name prefixes 56.3%; `GHC.Internal.Classes` is 104 MB (29%) and the biggest entry (`$cfrom`, `LanguageExtensions`) is 34 MB. `boot-check` over 3 runs: 12.9 s wall, 1.87 GB peak RSS, read 13.8, print 10.9 and lint 4.3 ms per MB (read plus print 24.6, about the synthetic 22 of `spikes/core-size`), 130 ms per 1000 lines (a line is an entry, 4.5 KB on average); the slowest module is `GHC.Internal.Classes` (read 1.7 s, print 1.0 s, lint 0.6 s). Reference probe (M1/S02, 300 MB synthetic file): check 7.07 s, 5.01 times its baseline, text 1.14 GB, retained 714 MB, peak RSS 8.2 GB; the real Core needs less memory because `boot-check` reads one file at a time. Nothing is over 2 times its budget estimate (made before the measuring: genprim under 1 min and 1 GB; ghc-internal 5-20 min, 4-10 GB, dist 0.5-1 GB; ghc-prim and base 2-8 min, 3-6 GB; boot-check under 1 min and 2 GB; Core 50 to 250 MB); only the Core is outside the range (359 MB on disk against 50 to 250 MB: 1.4 times the top). Carries §14 item 10 to M2 (Q2 = A: no format change in M1; the name prefix, 4.9 million names, is the cost) and adds item 22 (repeated type arguments, M2). Reference run (the human's, one run, master 0e4e18c, 2026-11-19, `make boot-export && make boot-check`): genprim 3.6 s, ghc-internal configure 26.8 s, ghc-internal 262.4 s (peak RSS 3.06 GB), ghc-prim 5.5 s, base 18.7 s, 317 s in all; `boot-check` status 0 on 508 files, read 8.6 s, print 6.2 s, lint 2.3 s (24.0, 17.4 and 6.5 ms per MB), peak RSS 1.83 GB. It is 1.4 to 1.8 times the sandbox medians in time (about 1.6 in all), with about the same memory |
| D177 | (Amended by D180: (5) nofib is imported, not copied, and has no BSD-3 licence. Detailed by D183: (5) group B's tarballs and YCHR are imported, not copied; by D184: (2) group B selected; by D186: (4) group C selected.) P's plan (P/S01.T01). Human's decision (2026-11-19: the plan approved, every recommendation of P's breakdown accepted). P finishes before M2 (D156 stands). (1) Chez **10.4.1**, the latest release (recommended). D58's CAS is not upstream, so there is no reason to wait. The human builds it from the release tarball into a private prefix (on the reference machine `~/.local/share/chez/10.4.1`) and gives its sha256; CI builds the same tarball. §8.8 names it when the pin is in place (P/S06). Rejected: 10.4.0 (nothing gained); a 10.5 pre-release commit (no tarball, a moving target, against D64's released version). (2) Group B candidates, one per category, versions from the Hackage index of 2026-11-04: telegram-bot-api 7.4.5; servant-server 0.20.3.0 with an example API; YCHR's library; diagrams-lib 1.5 with diagrams-svg; Cabal and Cabal-syntax 3.16; aeson's benchmark types, `Generic`-derived; megaparsec 9.7; vector's benchmark kernels. A project that does not build on GHC 9.14.1 after one `allow-newer` try is a question for the human, with its fallback where P's breakdown names one. (3) Group A is chosen after a probe that builds and times every nofib `spectral` and `real` program at `-O1` (P/S01). (4) Group C: the list in P's breakdown, from GHC 9.14.1's `testsuite/tests/perf/compiler` (large records, deriving, large modules, deep type-level, many modules), with the flags of `all.T`. (5) New dependencies: nofib (commit `d475074`) and GHC testsuite files (commit `902339d3`), copied with their licence (BSD-3); group B's Hackage tarballs, fetched once by `make bench-fetch`, the only step that uses the network; `perf`, optional, for the §10.7 profile. The runner is POSIX sh and awk over `/usr/bin/time` and `+RTS -s`, so both compilers are measured the same way (§1.1). Rejected: criterion, tasty-bench, python; nofib's own harness (it measures `-O2`, does not read `INIT`, and needs `make boot` or Hackage); git submodules. (6) Order: the harness (P/S01) first, the Chez pin (P/S06) after the human's install, one hand-off. The defaults of the spec gaps are D178 |
| D178 | (Amended by D180: (8) covers copied files only; nofib is imported; by D190: (4) cabal's own cost is out of S. Detailed by D181: (3) slow first when both modes fit; by D186: (7) group C's flags; by D188: (1) the rule; by D189: (15) the 2026 points compared.) The benchmark protocol's details (P/S01.T01). Human's decision (2026-11-19: spec gaps 1 to 15 of P's breakdown, the defaults as proposed). Details D44 and D117; §1.1 and §2.4 follow. (1) Phase budgets (§2.2, written in P/S05): a budget is a fraction of GHC's time in the same phase on the same group, so a sandbox run checks it against GHC on the same machine. Our total compile time is at most GHC's divided by S*, shown for S* = 2 (R ≤ 1) and S* = 10 (R = 5). The frontend (parse, rename, typecheck, desugar) gets GHC's frontend time at S* = 2 (H4) and must take less on type-level code; the backend gets the rest; Chez's compile at most half of GHC's code generation (H3); driver and start-up at most GHC's "Other" plus H10's rule. (2) A table in `bench/` maps GHC's `-ddump-timings` labels to the §2.2 phases; an unknown label is an error; link time is its own row (H7). (3) Group A's 1–10 s are at `ghc -O1`, in the program's `norm` or `slow` mode, whichever lands in the range, else with nofib's argument scaled (noted in the program's `SOURCE`). (4) A group B project's compile time is the wall time of `cabal build` of its workload executable, `-j1` and `--ghc-options=-j1`, after its build dir is removed, with the dependencies in the store, one way only (`shared: False`), link included; cabal's cost alone (a build with nothing to do) is reported apart (and, since D190, out of S). (5) Output is stdout bytes and exit code; stderr must be empty unless the program has an expected stderr. (6) Builds 3 times, runs 5 times, medians; one warm-up run of each executable first, not counted; the reference run adds a `MACHINE.md` (the machine and its state). (7) Group C uses the flags of `all.T` (`-O`, `-O2` where given) and never counts. (8) One `index-state` for the suite (`2026-11-04T00:00:00Z`, the local index), a freeze file per group B project, `allow-newer` lines listed per project; copied files keep their commit and licence. (9) The human's reference TSVs are committed in `bench/results/`; the spec gives summaries, never per-module tables. (10) `docs/feasibility-check.md` (Chez 10.3.0) is not redone; it gets a dated note. (11) Once Chez is pinned, any other version is an error, with no way around it (M2 needs `__errno`). (12) If the §10.7 profile finds no cause, §10.7 says what was ruled out, D39 stands and §11 keeps "unmeasured". (13) Group B workloads are single-threaded: non-threaded runtime, no sockets. (14) Group A's S is reported per program and as a geometric mean, never in the target. (15) Step 0's 2026 data points (telegram-bot-api, servant-server, YCHR) are measured again on group B; if a project is not in group B, the old table stays as history with its date |
| D179 | The pinned Chez is in place (P/S06.T02–T05). 10.4.1, as the human chose (D177, 2026-11-19): the latest release, and D58's CAS is not upstream, so no reason to wait. It fills in D64's pin and meets D115's minimum. Files: `tools/chez-version` (10.4.1), `tools/chez-sha256`, `tools/install-chez.sh VERSION PREFIX` (release tarball, sha256, `--threads`, `make -j`, `make install`). `tools/check-tools.sh` refuses any other Chez version, with no escape hatch. CI builds Chez from the tarball and caches it. It needs the X11 headers, because `c/expeditor.c` includes them when `LIBX11` is defined (the default on `ta6le`); the library itself is loaded at run time. CI installs the headers rather than building with `--disable-x11`, so CI's Chez is the same build as the human's (coordinator's call). The primitive tables are unchanged (§14 item 6, closed in P/S06.T04). The Chez measurements of this document are redone on 10.4.1 in P/S07; the build time of §8.8 stays as measured on 10.3.0 until then (the human's `make` of 10.4.1 took 197.65 s wall and 196.03 s user, so most likely serial; not comparable with 179 s on 24 cores). The sha256 is the one from the human's download (2026-11-19); nothing else checks it |
| D180 | nofib is imported, not copied (P/S02.T01). Human's decision (2026-11-20). nofib has no licence we can rely on: most of its 95 programs have no notice, some (`hpg`, `anna`, `mkhprog`, `multiplier`) carry copyrights with no grant, nofib has no top-level licence (only `shake/LICENSE`; `nofib-common.cabal` says `license: NONE`), and GHC's LICENSE cannot cover it. So the repository does not hold nofib files. nofib is imported from a pinned upstream clone (gitlab.haskell.org/ghc/nofib, commit `d4750745a96ee293612cef0fedd8ed2c9ae8d1a0`) in `REPO/deps/nofib`, which is gitignored (`/deps/`). The clone is made by hand once (the human or the coordinator); no make target clones or fetches nofib, and `make bench-import` is offline. The repository holds the commit, the list of programs with their mode and arg changes, our patches, our own digest outputs, and the size and sha256 of each expected output. An import step (`make bench-import`) converts the programs, applies the patches and checks the sums into an untracked `bench/a/`. Amends D177 (5) (nofib is not copied, no "(BSD-3)"; the GHC testsuite part is unchanged) and D178 (8) ("copied files keep their commit and licence" now covers only copied files; nofib is imported). Rejected: copying all of nofib (licence risk); copying only the 4 programs with a permissive notice (too few); asking upstream for a licence (slow); a git submodule (D177 (5)) |
| D181 | Group A selected (P/S02.T04–T08). Human's decision (2026-11-20: the answers (a) to (d) to S01's hand-off questions; the import is D180). Details D44 and D178 (3). (1) The 30 programs of `bench/nofib/README.md`, from the S01 probe; the mode rule is D178 (3), not a change: `slow` when it fits 1–10 s, else `norm`; all 30 run in `slow`; `rewrite`'s slow arg is scaled (1200000 to 3000000) to land in the range. (2) Five programs (`integer`, `fft2`, `mandel`, `fem`, `fibheaps`) have no usable nofib output, so each gets a patch that prints a digest of the result it already computes. Our own expected files hold GHC's output; they are committed in `bench/nofib/expected/` (coordinator's call). Sandbox A/B, patched against unpatched, pinned to one core: within -2% to +2% at the same allocation, except `fft2` at -4%, probably code layout. (3) nofib's RTS flags are dropped for both compilers (noted in SOURCE). (4) `maillist` is excluded (it writes files); `banner` and `awards` are excluded (outputs of 236 MB and 35 MB). A reserve is kept. (5) Packages (coordinator's call): each program is built with `-hide-all-packages` and explicit `-package` flags (`base` plus the program's own list), so GHC checks the list, and the list is what VHC must provide. (6) Sandbox spread (two passes): pass 2 over pass 1 R geometric mean 0.97, range 0.82 to 1.03; three programs differ by over 10% (`treejoin`, `infer`, `hpg`), each faster in the quieter pass; slow `run_s` is 1.56 to 7.42 s (pass 2); `treejoin` is the slowest, 7.4 s in pass 2 and 9.0 s in the loaded pass 1, under the 10 s top. Unpinned noise on the reference machine is up to about 50%, so the reference run is pinned (coordinator's call; `bench/results/README.md`). (7) Results layout (coordinator's call): `bench/results/<date>/`. The reference numbers are in `bench/results/<date>/a.tsv` (filled after the human's run). Rejected, with the cost stated to the human: the 30 with the weak 5 only marked (a wrong result in them goes unseen); the 25 with `ok` output only (loses `fibheaps`, fewer Integer and Double programs); 40 or more programs with reserve kinds (a longer reference run, more data); `norm` first (8 programs at 1.0 to 1.5 s, at risk); RTS flags to GHC only (unfair, breaks the same-args rule); excluding `circsim`, `hidden` and `symalg` (`circsim` is in the kind list); patching `maillist` to write to stdout (a source change); `norm` only for `banner` and `awards` (40 MB and 6 MB are still big, `norm` runs under 1 s); a hash at record time for them (the runner and `bench-record` need a hash mode); for packages (coordinator's call): `-package X` without `-hide-all-packages` (documented, never checked) and `-hide-all-packages` for the whole runner (changes smoke and group C) |
| D182 | The spec's Chez measurements redone on the pinned 10.4.1 (P/S07). The human's reference run: 2026-11-21, idle machine (AMD Ryzen AI 9 HX 370, 24 hardware threads: 4 Zen 5 and 8 Zen 5c cores with SMT; single-core rows pinned to one Zen 5 core, `MICRO_CPU=0`, `BENCH_CPUS=0`), VHC `84ddcc7`, `spikes/chez-pin/reference.tsv`; scripts and method in `spikes/chez-pin/README.md`. Every script but H5's, the profile and the build ran on 10.3.0 too, with mostly the same numbers: the changes come from the method, not the version. (1) Threaded compile (§10.7; amends D39 and D119): 4 threads 1.64× (1.77× with 64 MB trip), 4 processes 2.0× (were 1.65×, 2.0×, ≈ 3.5×, unpinned). Profile: the cause is the stop-the-world collections of the one shared nursery (GC is 54% of the 4-thread run against 31%); with GC off, threads take about 1.07× the time of processes (medians). At 256 MB trip, threads are still 1.16× slower than processes; D39 is reopened only if that ratio and the one at the same 64 MB per worker (1.10×) are both at most 1.15 on the Zen 5 pin: a near miss, D39 stands. Details §10.7. (2) Packaging (§9.1, §14 item 1, H10; amends D64 and D99): 7.3 MB of code; standalone step 0.066 s; start-up 0.13 s (development) and 0.17 s (boot file, standalone), was 0.4 s; `vfasl` 0.10 s start-up, 3.6 s and 19 MB (was 0.23 s, 12.7 s, 63 MB). §14 item 1 stays carried to M3. (3) H5 (§2.1, §4 M0, §13 S1; amends D155): 0.66× and 0.038 s per 1000 lines on the checked set, now 13.6k lines; under the threshold. The scale test was not run again. (4) Micro-benchmarks (§8.1, §8.2, §8.5, §8.10, §12 req. 1): unchanged sizes; parent check ≈ sealed; update 4.5 → 7.8 ns; the arity wrapper is cheaper on the call path, no wrapper kept (human, 2026-11-22). (5) The Chez build (§8.8): 120 s wall with `make -j24`, 208 s of CPU. (6) `docs/feasibility-check.md` is not redone (D178 (10)) |
| D183 | Group B's upstream code is imported, not copied (P/S03.T02). Human's decision (2026-11-22), within D177 (5) ("fetched once by `make bench-fetch`"). The repository holds only our files per project (`cabal.project`, the freeze, the workload, `args`, `expected/`, `SOURCE`, optional `patches/`) and `upstream.tsv`, which pins each upstream piece: a Hackage tarball by its sha256, or a YCHR commit, optionally only some of its files. `make bench-import GROUP=b` (offline) checks each tarball in `BENCH_CABAL_DIR`'s cache, or takes the commit from the YCHR clone in `YCHR_DIR` with `git archive`, unpacks into the gitignored `bench/b/<prog>/upstream/` and applies our patches, with a marker the runner checks. The tarballs come from `make bench-fetch`, the only network step. Why: the size (Cabal and Cabal-syntax alone are about 80k lines) and the same care with upstream files as D180. Rejected: copying the packages into the repository (size, a licence check per package); taking them from the store as plain dependencies (they must build as local packages, as own code) |
| D184 | Group B selected (P/S03.T04–T13). Human's decision (2026-11-19: D177 (2); 2026-11-22: S03's questions Q0 to Q2: diagrams-lib 1.6, our own aeson types, the import of D183). The eight projects are in §2.4; details in `bench/b/README.md` and each `SOURCE`. Tarballs fetched by hand by the coordinator on 2026-11-22 (`cabal fetch`), later checked by `make bench-fetch` (which built the store), at index-state `2026-11-04T00:00:00Z`; each freeze records `2026-11-03T23:49:00Z`, the last index entry before it. (1) Changes from D177 (2): diagrams-lib **1.6**, not 1.5 (1.5.x needs `allow-newer: base, containers` on base 4.22, which may not compile); megaparsec **9.7.1**, not 9.7; category 6 uses **our own** 26 `Generic` types (aeson's tarball has none) on 12 JSON files from aeson 2.3.2.0's tarball, imported, not committed; YCHR at commit `7670ffa2` (coordinator's pick: HEAD on 2026-11-20); its freeze has **6** non-boot packages (ansi-terminal, ansi-terminal-types, colour, optparse-applicative, prettyprinter, prettyprinter-ansi-terminal: the freeze includes `exe:ychr`'s deps: the deps step builds them into the store, not timed; `exe:ychr` itself is not built), not 3. (2) Three bounds-only patches, each equal to the Hackage revision at the index-state: servant-server rev 5, Cabal-syntax rev 2, Cabal rev 1; servant-server's tarball (base < 4.22) does not solve on GHC 9.14.1; the Cabal ones do and the plan does not change, they come from the rule. The rule: a local upstream package's tarball `.cabal` is compared with the last index revision before the index-state; a difference becomes the same revision as a patch, bounds only, no code. The others are unpatched. (3) `allow-newer`: none in any of the eight. (4) Coordinator's calls: `b-servant` and `b-generic-aeson` keep their args although their sandbox `run_s` (2.67 s and 2.48 s) is under the ~3.5 s calibration target (coordinator's policy: pinned to CPU 0, `run_s` ~3.5 s, within 1.5 to 8 s, `bench/b/README.md`): it is at least 1.65 times the 1.5 s floor, the noise is ~1%, and VHC will be slower; `b-monomorphic` runs the self-check with args `1 5`; `b-modules` and `b-aeson-generic` take extra inputs from tarballs (D183's FILES rows). (5) Sandbox (D117, so relative only): GHC 9.14.1 `-O1`, build pinned to CPUs 0-3 with `BENCH_JOBS=4`, runs pinned to CPU 0, load 0.5 to 1.5, git `40d06b4`. All eight pass in two back-to-back passes (one evening, same boot, 33 min of build each) with equal output. The spread: the passes agree within 1% in compile time and 1.1% in run time. So the setup repeats within ~1% back to back with this pinning; it is not a bound on day-to-day noise: boot to boot, governor, boost, temperature, the SMT sibling of CPU 0, and a Zen 5c core are not measured. Runs on a Zen 5c core (CPU 4) take ~1.6 to 1.9x as long as on CPU 0 (T06 to T11). Second pass: `compile_s` 6.0 s (`b-vector`) to 194.7 s (`b-generic-aeson`), `run_s` 2.5 s to 5.2 s. (6) The reference file is `bench/results/<date>/b.tsv`, from the human's run (`bench/results/README.md`); its `host` row says `1 cpus` (`nproc` under `taskset`), so `MACHINE.md` gives the real CPU. Rejected: diagrams-lib 1.5.x with `allow-newer` (may not compile); our own lens program (the fallback); aeson's types from its git repo (network); synthetic types and data (less real) |
| D185 | H11's cause corrected (P/S03.T11). Human's decision (2026-11-23). H11 said the fused loop keeps a `Step` per element because the simplifier-lite has no case-of-case. Not so: `ghc -O1` (which does case-of-case) still allocates per element (49.1 GB, T11), and SpecConstr alone closes the gap (`-O1 -fspec-constr` gives `-O2`'s 5.3 GB). The `-O1` Core of Rootfix and ListRank has no `Step` left: what is allocated is the boxed loop state (`I#`, `Just`, `Right (Just (I# …))`), gone with `-fspec-constr`. So the bar, `ghc -O1`, has that allocation, and whether the simplifier-lite needs case-of-case to match it is open. D104 stands. Stays: S13 (with and without case-of-case), group B category 8, and the fallback: case-of-case if S13 shows we fall short of `-O1`'s allocation, then relaxing the target (D32). Rejected: keeping the old cause (contradicts T11) |
| D186 | Group C selected (P/S04.T01–T05). Human's decision (2026-11-19: D177 (4); 2026-11-23: S04's questions Q1 to Q4, all recommendations accepted). Details D44, D177 (4) and D178 (7). (1) The 21 cases of §2.4, from GHC 9.14.1's `testsuite/tests/perf/compiler` (commit `902339d3`, = `ghc --info` Project Git commit id), in `bench/c/`; `bench/c/README.md` has the list, the flag rules and the all.T flags; each `SOURCE` the all.T entry and the details. Dropped, with reasons: T9872a, T9872b, T9872c (expected to fail, ~0.55 GB each); T10547 (expected to fail, it tests an error message); T16875 (needs `-package ghc`, 0.08 s); T9872b_defer (5.7 s, 1.75 GB, unsure how much is error text). Added, for the deep type-level kind (it lost five): T5321Fun, T5321FD, T5030, CoOpt_Singletons. (2) Flag rules: the optimisation level is explicit, first in `hc-opts` (after `BENCH_HC_OPTS`, so it wins) (`-O0` where `all.T` has none: that is its default, and at `-O1` some cases take 1.5 to 3 times as long); `-v0`, `+RTS ... -RTS` and `-ddump-*` flags are dropped; `-hide-all-packages -package base` plus the boot packages the case imports, as D181 (5); the runner adds `-no-link` (else GHC links a headerless `main` next to the source) and `-outputdir`; a generator keeps the size that `all.T`'s own script has. (3) Compile only: no run, no R, no output check. `bench-build` runs the generator (not timed), then `ghc --make <root> -no-link`, writes B and BS rows and `c.tsv`; group C's S is information only and never counts. (4) Copied, not imported: BSD-3 (`bench/c/LICENSE`, verbatim; T9630a keeps its cereal notice), ~490 KB, no network needed. Files are byte for byte, with `files.sha256` equal to the pinned tree. Dir names are lowercase (the runner's rule for program names; coordinator's call); root files keep the upstream names. (5) (Coordinator's call.) `-ddump-timings` is not recorded in S04: timing mode forces each phase's result and writes dumps, which changes `compile_s`, and a plain total without D178 (2)'s label table is about `compile_cpu_s`, already in B. It comes in S05 (BENCH_TIMINGS=1 must cover compile-only). GHC's `+RTS -t` allocation is not proposed (GHC only, §1.1). (6) Small cases stay and the report flags them `small` (`compile_s` under 0.5 s on either side): 16 of the 21 in the quiet re-run (14 in T04's busy one), because fixed cost and the 0.01 s timer tick weigh a lot, not because they are noisier; cases near 0.5 s flip with the machine's state (`t5642`, `t9233` in T04; `t9630`, `coopt_singletons` now). (7) T04, sandbox (D117, so relative only): GHC 9.14.1, `BENCH_HC_OPTS` `-O1` (each case's level in `hc-opts` comes after it and wins), build pinned to CPUs 0-3 with `BENCH_JOBS=4`, 3 builds per case, git `968b373`, load 2.8 at pass 1 and 6.6 at pass 2, so not quiet. All 21 build in two passes in 0.09 s (`t18140`) to 2.7 s (`manyconstructors`), with equal `inputs_sha256`. Pass 2 over pass 1, S 0.80 to 1.35, group mean 1.04; 6 of 21 are over 10% (3 small, 3 not). `compile_cpu_s` is within 0.01 s of `compile_s`, so the slow samples ran slower, not on shared CPUs; the cause is not measured. RSS is stable (within 0.5%, `manyconstructors` 1.7%), 168 MiB (`t18140`) to ~407 MiB (`manyconstructors`). `multilayermodules` is 2.2 to 2.3 times faster with `-j4`; single-module cases are about 0.8 to 1.0 with `-j4` (GHC sets 4 capabilities, probably parallel GC; not checked). So per-case S under ~2 s is not reliable from that run. Quiet re-run (2026-11-23, git `247514f`): same setup with 5 builds per case, after `make ci`, with the 1-min load already under 1 (no wait; 0.8 to 1.8 during the builds, which use 4 CPUs; CPUs 0-3 at a median 5.0 GHz). All 21 build in 0.07 s (`t18140`) to 2.25 s (`manyconstructors`), the numbers in `bench/c/README.md`. Pass 2 over pass 1: S 0.97 (`manyalternatives`, small) to 1.00, group mean 1.00, the 5 non-small cases within 1%; a single build is at most 11% over its case's fastest (`t13056`, 0.18 to 0.20 s), most within 5%, the rest one 0.01 s tick on a small case. RSS medians within 1.7% (`t9872d`). `multilayermodules` with `-j4`: 2.2 times faster; single-module cases 0.76 to 1.00. So on a quiet machine group C's S repeats within 1% for the non-small cases and within a timer tick for the small ones, back to back; not a bound on day-to-day noise. The first 3 builds of each pass alone give S 0.97 to 1.02, so 3 builds are enough (D178 (6) stands). The T04 spread likely came with the busy machine (not proven). Rejected: for Q1, dropping the 5 and adding the 4 plus T9872b_defer (22 cases); keeping the failing cases with an "expected exit 1" marker; dropping the 5 and adding none (17); for Q2, the `all.T` flags byte for byte (keeping `-v0`, RTS options, dump flags); the explicit level without `-hide-all-packages`; for Q3, dropping the cases under 0.2 s (T18140, T12227, T5321FD, T5030); scaling the generators up; for Q4, importing like group B (a sha-pinned testsuite tarball with one network fetch, or the THC submodule; ~200 lines of import code, a new import path, the network or a repo not ours; D180's problem was nofib's missing licence, the testsuite is BSD-3, so copying is fine); for timings (coordinator's call), recording `-ddump-timings` now (changes `compile_s`) |
| D187 | (Detailed by D190: (3), (4) role other; (7) cabal's cost from `cabal_s`.) Step 0 method (P/S05.T01a–T02). Coordinator's calls (2026-11-23, 2026-11-24). Details in bench/README.md "Step 0". (1) A verb, `bench-step0`, not a `BENCH_TIMINGS` variable: its own build root (`build/bench/step0/<group>/<prog>/`) and output (`$BENCH_OUT/step0/`), no B rows (D186 (5): timing mode changes `compile_s`), `-j1` only, `BENCH_BUILD_RUNS` rounds, each with the shape's prep. (2) The dump dirs come from `-outputdir`; we pass no `-dumpdir` (via `--ghc-options` it would merge cabal's components). Cabal has one dump dir per component (the unit). Lost: the cabal exe's compile-process driver labels (its link process empties that file), and the configure probes' dumps (they land in a scratch `TMPDIR`, dropped). (3) Labels are GHC's process CPU (`getCPUTime`, all threads, no children), sound at `-j1` (one capability, sequential GC). A % is of the timed build's CPU (TB `user_s + sys_s`, children included). On cabal programs that CPU includes cabal's own (solver, configure, probes), so Uncovered there is mostly cabal, not GHC's start-up, and role other is mostly cabal's own gcc and ld (D190 (6)). (4) Tool times: wrappers for `gcc`, `ld` and `ar` first on `PATH`, for the timed build only; roles from the args (cpp, as, cc, link-cc, ld, ld-shared, merge, ar, other); only calls from a `ghc*` parent count, cabal's own calls are other (cabal's cost, D190 (6)); never `-pgm*` (it drops GHC's default args, and `-pgml` stops `-no-pie`); about ±1 ms and ~1.6 ms of cost per call. (5) Nested labels (inside another printed label in our builds: `--make`, NCG, `-j1`), from GHC's source and a `-v2` probe of hello and a TH module: `ConsistencyCheck`, `RuleCheck` (in `Rule check`), `Parser [source]`, `C codegen`, `LLVM CodeGen`, the preprocessors `systool:unlit`, `systool:hs-cpp`, `systool:pp` (in `Chasing dependencies`, but in the module's dump file), and TH's `Simplify [expr]`, `CorePrep [expr]`, `GHC.StgToByteCode`. Shown, never summed. When unsure, nested: the time goes to Uncovered rather than being counted twice. `systool:linker` is nested under TH but kept top-level (about 4 calls x ~0.5 ms per TH module counted twice), so the exe link is not lost. Code that TH loads is built `-dynamic-too` (GHC is dynamic), so its backend runs twice: under `ghc --make` only the modules TH needs, under cabal a TH library as a whole (b-lens, b-generic-aeson). (6) Phases: the table is `tools/bench-phases.tsv` (this amends D178 (2)'s "in `bench/`": dirs under bench/ are groups), columns match (exact, prefix, role, silent), label, phase, nested, source. Phases Parse, Rename+typecheck, Desugar, Simplifier, Other Core passes, Code generation, Link (its own row, H7), Other (driver), and Uncovered = TB CPU − top-level labels − TT CPU. Judgement calls: `CorePrep`, `CoreToStg` and role as → Code generation; `CoreTidy` and the Late* labels → Other Core passes; link-cc, merge, ld, ar → Link; TH's `.so` links (ld-shared) and TH's labels → Rename+typecheck; `WriteIface`, `systool:cc`, roles cc and other → Other (driver); `ParseCmm`, `systool:cmm-cpp` and role cpp → Parse; the `-dynamic-too` second backend stays in Code generation (VHC won't pay it; the `PM` rows of `.dyn` files give its share; T04 decides). An unknown label or role, or a silent label in a dump, is exit 1; the rows are kept for a re-run. (7) Aggregation (`tools/bench-step0.awk`): per program, the median over rounds of each phase's ms and of its per-round %; per unit (labels only); per group both the time-weighted % and the mean of the programs' %; negative Uncovered shown, never clamped, with a warning under −(20 ms + 1%); Uncovered mixes GHC's start-up with cabal's own CPU, which T03 tells apart (start-up from the smallest group C cases, cabal from the B rows' no-op, D178 (4); since D190 from `cabal_s`); `$BENCH_OUT/step0/<group>.phases.tsv` has PB, PP, PU, PM (per module, for S6), PL (per label, so T04 can regroup) and PN rows. Rejected: `-dumpdir`; `-pgm*`; `BENCH_TIMINGS`; the round with the median total (rows add up, but every phase is tied to one noisy round); clamping Uncovered at 0; counting `systool:*` label time as tool time (it is GHC's own CPU, ~0 ms). |
| D188 | (Amended by D190: (1) the driver budget and (3) role other; by D189: (1) role other out of G' too. Detailed by D189: (8) the gate; (9) reference values.) Phase budgets (P/S05.T04). Coordinator's calls (2026-11-24) on the planner's draft; Q2 answered by the human (2026-11-23): D178 (1) as written, a negative remainder shown as the frontend speed-up it needs. Details §2.2 "Phase budgets". (1) The rule, GHC's side: G' = build CPU − Uncovered − Code generation of the `.dyn` files (− role other since D189); B = G'/S*, for S* = 2 and S* = 10; frontend (parse, rename, typecheck, desugar) = GHC's Parse + Rename+typecheck + Desugar; driver = GHC's Other (driver) (minus role other since D190); Rem = B − frontend − driver, shared by the backend rows; inside Rem, Chez compile ≤ half of Code generation without `.dyn` (H3) and assembly/link ≤ GHC's Link (H7); our frontend under GHC's on type-level code (H4); start-up gated by H10's rule only. (2) Group B only, seconds (PP and PL rows, not %), summed over the projects (time-weighted); the mean of the projects' fractions is printed as a check. (3) Left out on both sides: Uncovered (cabal's own CPU, GHC's start-up about 0.045 s per process (sandbox), step 0's overhead); the `-dynamic-too` `.dyn` files' Code generation labels (11.0 s of 64.5 s in the reference run; their `as` share stays, about 2 s loose); role cc. Role other (about 1.06 s of GHC's 2.02 s Other (driver)) is left out of the driver budget since D190 (6). Template Haskell stays in Rename+typecheck on both sides. (4) Rename and typecheck share GHC's one phase; the frontend gate is on the sum of the four phases. (5) At S* = 10, Rem is negative on b-lens and b-servant: the column shows the frontend speed-up needed with a zero-time backend (2.1×, 2.4×; the servant-server unit 3.8×, 3.0× = 10 / 3.3 with a zero-time driver too; reference values, D189; b-servant was 2.8× in the sandbox, before D190's driver and D189's G'), §4 F item 4. (6) Ours measured by per-phase CPU timers that M2 adds; GHC's by `bench-step0` and `tools/bench-step0.awk` (PP, PL, PM rows; PT `other` for the driver since D190). (7) Over budget = stop and ask; the coordinator and reviewers never raise a budget. M2 adds the timers and reports them; the backend, link and driver gates start at M5, when group B builds; before that the fractions are a guide, never a gate. Per-project rows are not gated. Start-up is outside the budgets, so all rows passing does not mean S ≥ S*. (8) A run must pass D189's gate (rounds; pass to pass when there are two) before it sets or checks a budget. (9) Example values from the reference run (D189): G' 351.6 s, Rem 159.9 s at S* = 2 (0.476 of GHC's backend + link), 19.3 s at S* = 10 (0.057); mean of projects 0.448. Sandbox (D117, T03 pass 2, before D190's driver and D189's G'): 354.4 s, 160.2 s, 18.5 s, 0.445. (10) S (§1.1) counted cabal's own cost, the budgets do not. With a zero-time compiler, S per project was at most about build CPU / Uncovered: 2.5 (b-servant) to 26.5 (b-generic-aeson), geometric mean about 7 (sandbox (D117), T03 pass 2), so S* = 10 could not be reached on small projects by construction. Human's decision (2026-11-24): cabal's own cost is measured and subtracted from both sides of S. The method and the change to §1.1 and D178 (4) come in P/S05.T07 (D190), before the reference run. Done in D190. Rejected: scaling every phase by 1/S* (Q2 (b)); S* = 2 only (Q2 (c)); the mean of projects as the aggregate; counting Uncovered as GHC's start-up; keeping the `.dyn` backend; estimates in a gate (the `.dyn` `as` share, start-up); a Link fraction under 1 |
| D189 | Step 0 re-run on the suite (P/S05.T05). Coordinator's calls (2026-11-24, on T03 and T04's plan; 2026-11-26). Amends D188 (1). Details §2.2. (1) The run: the human's reference run, 2026-11-25 (normal group C) and 2026-11-26 (normal group B, then step 0 on groups A, B, C), filed under the day it started, on the reference machine, pinned to CPUs 0-3, VHC commit 3479ab1, GHC 9.14.1 `-O1`, 3 rounds; machine, commands and conditions in `bench/results/2026-11-25/MACHINE.md` (load not noted; the build rounds are close). Group A's totals come from `bench/results/2026-11-20/a.tsv` (no new run). (2) The gate a run must pass before its numbers set or check a budget (D188 (8)): every program ok, no unknown label, Uncovered never negative in any round; every program with 1 s CPU or more has its 3 rounds within 10% (TB `user_s + sys_s`, (max − min) / min), else its pass is re-run. With two passes (as in the sandbox, T03), also: every group row within 1 point (time-weighted and mean), and those programs within 2 points per phase. Only group B's gate counts for the budgets; group A and C failures are reported. (3) Result: group B passes: 8 of 8 ok, no warning, Uncovered at least 2.3 s in every round, rounds within 1.6% (b-aeson-generic; the others 0.9% or less). Group A: 30 of 30 ok; anna fails the round rule (12.5%: 4.31 s, then 3.85 and 3.83 s), the 4 other gated programs are within 2.4%. Group C: 21 of 21 ok, the 3 gated programs within 6.6%. One pass, so no pass-to-pass check. (4) G' also leaves out role other (the PT `other` rows, 1.064 s): D190 takes cabal's cost out on both sides, and role other is mostly cabal's gcc and ld (D190 (6)). Without it, that cost moved from the driver budget into Rem. Coordinator's call (2026-11-26, T05 review); it makes the budgets a bit tighter, never looser. Against the sandbox (T03 pass 2, same rule): G' 351.55 s (−0.5%), Rem 159.91 s at S* = 2 (−0.5%), 19.29 s at S* = 10 (−0.6%); group B's % rows within 0.3 points. The budgets' example values are now the reference ones (D188 (9)). (5) The 2026 points (D178 (15)): the three units are in group B, so §2.2's 2026 table is now a comparison per unit. Shapes match within 3 points (YCHR within 1), except servant-server's Other Core passes (−5.8) and Simplifier (+4.6), and telegram-bot-api's Simplifier (+4.9). Totals: telegram-bot-api 5.5× and servant-server 0.49× the 2026 times, not explained; YCHR 0.90×. H1's range is now 67.5–98.7% (seconds, `.dyn` files out); the GHC-frontend bounds are about 81×, 17× and 3.3× (was 26×, 14×, 3.2×). (6) Files: `bench/results/2026-11-25/step0/`: `{a,b,c}/<prog>.tsv` (raw), `<g>.phases.tsv`, `step0-<g>.md`; `bench/results/2026-11-25/b.tsv` and `c.tsv`. Not `<g>.tsv`, the cat of the program files. Rejected: gating groups A and C (sub-second programs: 10 ms TB steps and label jitter, T03); the pass-to-pass bar on a one-pass run; re-running anna's pass (group A sets no budget) |
| D190 | Cabal's own cost out of S (P/S05.T07). Human's decision (2026-11-24: option (b) of T04's question, D188 (10)); method on the planner's draft, coordinator's calls (2026-11-24). Amends §1.1, D178 (4), and D188 (1) and (3). (1) For a cabal build, S = GHC's `hc_s` / ours. `hc_s` is the wall time cabal waits on the compiler's processes in the `-j1` build: each call of the compiler and of the package tool it finds next to it, children included, cabal's probes (`--info`, `--numeric-version`, `--abi-hash`, `ghc-pkg`, a `ghc -c` probe) too. The compiler must answer them, and their cost is its start-up (H10). (2) `cabal_s` = build wall − `hc_s` per round: the solver, configure, register logic, the `ar`, `ld -r` and gcc that cabal runs itself, and the wrapper's cost (about 1 ms a call; it adds the same to `compile_s` on both sides, not to `hc_s`). `probe_s` is the probe part of `hc_s`. All three are reported. (3) The runner passes `--with-compiler=<group build dir>/.hc/ghc`, a shim of the real `BENCH_HC`, with `ghc-pkg` (timed) and `hsc2hs`, `haddock`, `hpc`, `runghc` (links) next to it: the ones cabal would pick near the real compiler. Only the `-j1` build logs. Nested calls are not counted. Overlapping calls fail the program. (4) B and BS rows get `hc_s cabal_s probe_s` (`-` without cabal). The report gives S from `hc_s` and `S_with_cabal` next to it. A cabal row without `hc_s` (an older file) has S n/a. Groups a and c are unchanged. (5) VHC's side (M5) is timed the same way. (6) Step 0's role other (D187 (4)) is gcc and ld that cabal runs, plus the gcc under cabal's `ghc -c` probe. The driver budget is GHC's Other (driver) minus all of role other, read from the PT `other` rows of `<g>.phases.tsv` (reference run, D189: 2.023 − 1.064 = 0.959 s per round; the sandbox's 0.966 s, T03 pass 2, took 1.065, the mean of the rounds' sums; its PT rows give 1.061). Slightly tight: the gcc under `ghc -c` is the compiler's by (1), but the TT rows don't record the parent (about 0.08 s per round on b-mtl, sandbox). A gcc run by hsc2hs (parent hsc2hs) is role other, so cabal's; a `build-type: Custom` Setup build (`ghc --make Setup.hs`) is the hc shim's role make, so `hc_s`. Group B has neither today. Coordinator's call. Step 0's tables don't change; `.phases.tsv` gets the PT rows. Rejected: a timed no-op build (a floor; `noop_s` stays as information); counting cabal's probes as cabal's (VHC must answer them; `probe_s` keeps the split); CPU (S is wall); the wrapper in step0 (T03's data stays comparable; step0's Uncovered keeps cabal, D187 (3)) |
| D191 | (Amended by D234: (7) 5, from M3 the payload is `base`'s exception value, a panic raises `&haskell-panic`, which `catch#` does not catch, and `catch#` and `vhc-run` give the thunks the re-raise update, so only a Chez error or a panic leaves `<<loop>>`. Amended by D219: (4) `vhc-run` prints a NAME as GHC's derived `show` would, from the program's `.vcore` (D219); (7) 5, a raise while printing keeps the text printed so far before `*** exception: MSG`. Amended by D218: (2) `vhc-run`'s `--obj` defaults to `.`, zero NAMEs only loads, `--` ends the options. Amended by D216 (5), (6), (8): (7) 7, 8 and 13 are done in M2/S04.T06b; by D212: (7) 10, write-back is at the forcing `eval` of the field binder; by D205: (7) 6, every static primcall lowers, and (7) 9, the magic ids; by D210: (7) 6's diag format; by D202: primops and primcall labels with no runtime entry raise when called; (7) 15 resolved by D198.) M2 plan (goals/m2). Human's decision (2026-11-26): the plan approved as drafted, every recommendation accepted. (1) Layout: a compiled module is `<out>/<unitString>/<Module>.so` (Chez object) and `<Module>.vbi` (backend interface, `fasl`), mirroring the Core store; the boot packages under `$(BOOT_DIR)/obj/<unit>/`. The `.vbi` is self-describing (version, unit, module). (2) CLI: `vhc-backend compile [--out DIR] [--iface-dir DIR]… [--level 2|3] [--dump-ir] [--dump-scheme] [--timings] FILE…`, `vhc-backend iface FILE.vbi`, `vhc-run [--obj DIR]… [--trace] --core FILE.vcore NAME…`; exit codes as D135; developer tools until `vhc` (M8). (3) The backend interface's M2 content (S01.T03): binder kinds and arities after flattening, exported or not; representation facts with a representation class per constructor; record uids (D102); tag tables; unary-class and newtype erasure facts; referenced modules (D99); a hash of the Core text; non-exported binders too (§14 item 11). (4) Tests: a program names its result bindings in a first-line `-- vhc-run:` comment (default `result`); `vhc-run` forces them and prints them `show`-like from the program's own `.vcore`; `.expected` files are hand-written; no `main` before M3 (rejected: `main` with `debugLn`, which needs C). (5) Core size, §14 items 10 and 22: no format change in M2; S06 measures the read cost of the 11 primitive modules; a name table (B) or shared types (C) is decided at M3 with `base`. (6) §13 S2 is split: M2 the micro part, M3 group A's interpreters on the trunk. (7) Coordinator's defaults (goal-draft §4): 5. the M2 exceptions (`raiseDivZero#`…, the panic entries, `<<loop>>`) raise a Scheme condition `&haskell-exception` with a placeholder payload; the runner prints it; a thunk left blackholed by a Scheme-level raise is not updated (M3 adds the re-raise update, §8.2); `catch#`/`raise#` are M3. 6. Foreign calls: `ccall unsafe (static NAME #t)` and `primcall` to the two panic entries (`stg_paniczh`, `stg_absentErrorzh`) only; a `ccall` is bound lazily, a missing symbol fails at the first call (D116); `safe` and `interruptible` compiled as `unsafe` until M4 (§8.7, M2 temporary); `capi`, `dynamic`, `wrapper`, `&sym` labels and other `primcall`s are "unsupported in M2" diags. 7. A reference to a module with no interface is a compile error naming it. 8. `GHC.Internal.Prim`'s interface is built from the primop table; the `prim` tycons have no representation facts; unboxed tuple/sum workers are built in (D89, D165). 9. Magic ids: `seq` → `eval`; `coerce`/`unsafeCoerce#`/`unsafeEqualityProof` → identity; `realWorld#`/`void#`/`proxy#` → the dummy; `nullAddr#` → 0; `tagToEnum#` → identity; `dataToTag*#` → `data->tag`; `lazy`, `oneShot`, `inline`, `noinline`, `runRW#` are ordinary bindings. 10. `case` dispatch: `fixnum?` then an `eq?` chain on `record-rtd`; write-back on every lifted non-strict field read (S2 and S5 may revise; amended by D212: at the forcing `eval` of the field binder, not at the read). 13. §14 item 25's cross-check runs in the backend at compile time, always; an error on mismatch; nothing added to `boot-check`. 14. §14 item 5: `vhc/runtime/` is checked `--no-types`, `prims.sls` not at all. 15. Thunk records `thunk1`…`thunk8`, more free variables in a vector (S02.T02 decides). 16. `-O0`/`-O1`/`-O2` compile alike in M2 (only S6's `cp0` choice may differ at `-O0`); the level is recorded in the `.vbi`. 17. A call's result is known-evaluated; an imported `caf` variable is not. 18. Generated code starts with `(import (vhc runtime))`; the launcher sets `library-directories`. (8) S02 and S03 run in parallel after S01; their spec edits are written in S04.T01's commit. |
| D192 | (Detailed by D208 and D209: (8)'s cycles at top level and in a local `letrec`.) The Lower IR schema (M2/S01.T01). Coordinator's calls (2026-11-26). The IR is the `chr_type`s of `vhc/chr/ir.chr` (§7.3 "Schema"). (1) Core's `name`, `export`, `rep`, `literal`, `altcon`, `decl`, `conv`, `safety`, `target` are reused, by a narrowed import: a YCHR nullary constructor is a module-mangled symbol, so a second `rep` would not compare with Core's. A var's rep is scalar after flattening by lint, not by type; the reps of a foreign call's signature stay as they are. (2) A variable is a record `(var NAME REP EVALUATED)`, carried at the binding and at every use (as GHC's Stg carries the Id), so codegen reads rep and flag at a use without a lookup; it still keeps a small environment for callees' `known_calls` and arities and for join params. `EVALUATED` is `#t` for every non-lifted variable. (3) Atoms: `use`, `lit`, `str` (an index from 0 into the module's literal table; `lit` never holds a string), `void` (the zero-width dummy, as GHC's `voidPrimId`: a `coarg` used as a value, `realWorld#`, `void#`, `proxy#`). A top-level `Addr#` string is the rhs `string INDEX`, at top level only (GHC's `StgTopStringLit`). A string `alit` is unsupported in M2. (4) The tail force of D123 is written out as `eval y = x in y`; no force node. `eval y = x` forces `x` only when it is lifted and not evaluated, otherwise it just binds `y` (box fields, newtype and unary-class erasure, sum slots). `case x of` with no alternatives is the unreachable form (`EmptyCase`). (5) `joinrec` is added to §7.3's grammar for recursive join points (D91). (6) `prim` carries an `op` (`primop NAME` by occ name, or `foreign` with conv, safety, target and the reps of the fcall's type) and GHC's `effect` and `out_of_line` (D33); the rep `unlifted` can't tell `ByteArray#` from other unlifted args (`UnliftedFFITypes`), to revisit before M4. (7) `fun` carries the D101 flag `known_calls`, `#f` on every top-level function (D53: top level only at `-O2` whole-program, later). (8) The module record: unit, module, level, exports (Core's `export`s, namespace kept: the iface's `exported` is a value export, `nsvar` or `nsfield`, of this module, D195; with names only, a module exporting `type (+)` and defining a function `(+)` would mark it), own data/newtype/class declarations, top-level bindings, each a `top(bndr, rhs)` record (a top-level `thunk` is a CAF, `con`/`pap` static data, `string` an `Addr#` literal), the literal table. No back-patch marks: codegen finds every forward reference of a `letrec` group itself (`con` args, thunk free variables, `pap` fn and args). (9) Serialization: `fasl` of the ground term (§12 req. 6, D71); `--dump-ir` prints s-expressions. Rejected: an `ir:rep` type (a conversion table and two spellings of one fact); names only at uses (codegen would look up the rep and flag of every use); a tail-force node (one more construct for a fixed pattern). |
| D193 | The primop table (M2/S01.T02). Coordinator's calls (2026-11-26). Details §7.3 "Primop table". (1) The table is generated from GHC 9.14.1's preprocessed `primops.txt` by `tools/gen-primops.ss IN OUT` (`make gen-primops`, not in ci), a port of `utils/genprimopcode` (lexer, parser, the checks of `Syntax.hs`, `AccessOps.hs`), and committed as `vhc/backend/primop-table.sls`: constructor calls, not a quoted datum (STYLE.md). The tool imports only `(chezscheme)`. (2) 735 primops: the access op tokens are expanded as GHC does (180 entries, `indexCharOffAddr#` and `writeCharArray#` among them); the SIMD templates (a non-empty `vector` option, 30 lines, 756 primops in GHC) are skipped, VecRep (D162). 6 pseudoops, 36 primtypes; `VECTOR` has no rep. (3) A shared schema `vhc/chr/primops.chr` (D71): `prep` is `mono` (any rep with no poly part, tuples too), `levpoly`, `reppoly` (with the variable's letter) or `utup` (only when a part is poly). Reps are Core's `rep`, effects the IR's `effect`. Lowering (S03.T03) takes the rep of a poly part from the Core atoms and binders. (4) Reps from `GHC.Builtin.Types.Prim`: `Char#` is `word`, `StablePtr#` `addr`, `BCO`, `RealWorld` and `FUN` `lifted`, `State#` and `Proxy#` `zero`; the arrays, `MutVar#`, `TVar#`, `MVar#`, `ThreadId#`, `Weak#`, `StableName#`, `Compact#`, `StackSnapshot#`, `PromptTag#` `unlifted`. `StablePtr#`'s `addr` is a width (GHC's AddrRep): §8.3 makes its value an index into a table, never a raw address for `foreign-ref`. Type variables `a`, `b`, `c`, `s` are lifted; another variable (in a tycon's args too, as GHC's `ppTyVar`) or an unknown tycon is an error. A function argument is lifted; `(# #)` is `zero`. Pseudoop reps come from their doc types in `primops.txt`, except `coerce`, whose reps are MkId's `coerceId` (`forall {r} (a b :: TYPE r). Coercible a b => a -> b`): args `lifted` (the dictionary) and `a-reppoly`, result `a-reppoly`; the other 5 match MkId. (5) Arity is GHC's (`flatTys`), State# args included (D29); the tool checks that no arg is an unboxed tuple with parts, so it is also the arity after flattening, except a reppoly argument, which may be instantiated at an unboxed tuple (only `seq`'s). (6) Kept: occ name, GHC's constructor name (to match GHC's tables and `StgToCmm`), args, result, `effect`, `out_of_line`, `commutable`, `div_like`. Dropped: `can_fail_warning`, `code_size`, `work_free`, `cheap`, `strictness`, `fixity` (needed by M7's frontend: regenerate then), `defined_bits`, `deprecated_msg`, the descriptions, PrimOp tag numbers. (7) No `has_side_effects` in 9.14.1: GHC's `primOpOkToDiscard` and `primOpOkForSpeculation` are derived from the effect. (8) Lookups by name use vectors sorted when the library loads and a binary search (no top-level hash table, STYLE.md). (9) The test checks the committed table, all 36 primtype reps included; with the boot store, regenerating gives it byte for byte and GHC's `genprimopcode` (`--primop-primop-info`, `--primop-effects`, `--out-of-line`, `--commutable`) agrees on every non-vector primop: occ name, arity, arg and result reps, effect, `out_of_line`, `commutable`. Rejected: parsing `genprimopcode`'s `.hs-incl` outputs (Haskell syntax, a boot-export binary as a dependency); THC's GHC-API tool; a quasiquoted datum decoded at load (STYLE.md); the fixity now |
| D194 | (Amended by D195: (5)'s uid is the record type's symbol, `rtd-symbol`, then `%HASH`; by D208: (3), an erased-con binder has the kind of its var; by D213 (9): (6), a static con's constructor module and a static pap are not static refs; by D216: version 2, the body has a `runtime` field after `core_hash`; (3)'s `unlifted` also covers the built-in Prim values of rep addr or zero; by D228: version 3, the body gains the module's static entries and the capi stub flag; by D238 (5): (7), a static pointer key is a 128-bit FNV-1a (`fnv1a-128`, on exact integers: the input is short), chosen over GHC's MD5 because Chez has none and the table needs distinct keys, not well-spread ones. Keys of one module differ only in K, so they differ in few bits; no collision follows.) The backend interface (M2/S01.T03). Coordinator's calls (2026-11-26). Amends D138. The interface is the `chr_type`s of `vhc/chr/iface.chr`, written and read by `(vhc backend iface)` (§9.2). (1) A `.vbi` is two `fasl` objects: `(vhc-iface N)` then the body. The reader checks the constructor and the version first. YCHR term records are per constructor, sealed and nongenerative: an arity change gives a new record type, but a field type or order change at the same arity does not, so the body alone can't tell an old layout from a new one. A mismatch is an error naming the file and both versions. Any change to `iface.chr`, or to Core's `name`, `rep` or `dep` (the body holds them), bumps the version. `read-iface PATH UNIT MODULE` also checks the body's unit and module and that nothing follows the body. (2) Own binders, tycons and constructors are named by occ, lists sorted with `string<?`. The unit and module are the file's. Another module is named by a Core `name` or `dep`. (3) Binder kinds follow GHC's `LambdaFormInfo`: `fun` arity, `caf`, `static_con` with the constructor, `static_pap` with the arity left, `unlifted`. A `static_con` is never an `erased` constructor: such a binder takes the kind of what it aliases. No param reps: call sites flatten by their own types (D89). No `known_calls`: `#f` at top level (D192). The exported flag is per binder. (4) Per constructor: tag (Core's, 1-based), one field per Core REPARG with its rep (tuple and sum included, D166) and strict mark, a representation class (`tag`, `record`, `box`, `pair`, `nil`, `erased`). `box` is a single REPARG of a scalar non-lifted rep (not tuple, sum or zero); a con with no REPARG or only `zero` ones is `tag` (the worker still takes the dummies). The Chez record's field count is the flattened width, computed by codegen. The tag table is the list. UNARY is not stored (`class` plus `erased`); class-op selectors are not marked. (5) The record uid (D102) is `UNIT:MODULE.CON%rtd%HASH`, HASH the FNV-1a of the Core printer's canonical text of the con's name and of each REPARG (TYPE, REP, STRICT). So `Int` to `Bool` changes it, the tag does not. It can't be recomputed from the iface, so `record` stores it. (6) Each ref says whether static data (a top-level `con` or `pap`) refers to the module, the module that defines a static `con`'s constructor included (its record type is needed to build the value; a placeholder can't help). The loader orders modules by the static refs only (hs-boot edges are recorded nowhere); a cycle of static refs is "cycle with static data" in M2. Non-static refs only give the closure. (7) Hashes are 64-bit FNV-1a, computed in fixnum halves (0.5 s per 100 MB, no allocation). Chez has no stable hash and no SHA. The field is an int, so a wider hash fits later. (8) `fasl-write`, `fasl-read`, `rename-file`, `bitwise-and`, `string->utf8` join the checker's Chez table; binary file wrappers join `(vhc std)`. The result of `fasl-read` is untyped: `read-iface` casts it after the type predicate, twice, the one place in the backend that casts. (9) The file is written to a temp name and renamed; on an error the temp file is deleted. Rejected: one fasl object with the version inside the body (misread on a layout change); `e` names for own entries (repeat the module, allow an `l` name); a field count next to the fields (one fact twice); flattened fields (the cross-check compares REPARGs 1:1); a uid over reps only (a changed field type would keep the record type); a 32-bit hash (fast, but M6 wants more); 64-bit arithmetic on bignums (a bignum per byte); storing the Core `decl`s (types, not facts). |
| D195 | (Amended by D251 (10): GHC's root is `main::Main.main` whatever the module's unit (its `rOOT_MAIN`; a Cabal exe's unit is not `main`), so the iface and the IR lint skip that one name in any module. Amended by D217: (4), the files go in compile order, not command-line order; line 2 of each file is read up front; two files of one module are exit 2 up front, nothing compiled. Amended by D216: (4)'s provisional `.vbi` is gone, `compile` writes it from the IR; the Core-only builder stays. Amended by D211: (4) `--dump-scheme` is implemented; (1) a strings entry is `U:M.%sK`. Amended by D208: the provisional `.vbi`'s binder kinds are `top-kind`'s, with `static_pap` for own funs and string and bignat literals as static atoms; the shared no-atom rule is D205's; by D210: (4), a per-file failure does not stop the run, and `--dump-ir` is implemented.) Backend names, layout and the `vhc-backend` skeleton (M2/S01.T04). Coordinator's calls (2026-11-26). Amends D194 (5) and D138. (1) Names (§9.1 "Names", `(vhc backend names)`): top `U:M.OCC`, record type `U:M.C%rtd`, thunk code `U:M.OCC%tK` (K from 0 per top-level binder), local `OCC%N`. `%` escapes: the unit `%` and `:`, the module `%`, the occ `%` and `.`, a local's occ `%`, `.` and `:`. The first raw `:` ends the unit, the last raw `.` the module, the first pair that is not an escape starts the suffix, so the mangling is injective for any strings; the four forms don't overlap. A decoder per form gives back the Core name (and K), and accepts only what its encoder writes. `%` plus a lower-case letter at the start of a symbol is reserved for codegen temporaries; a new suffix is a new letter, e.g. `U:M.%lits` for a module-level helper. No Chez name decodes; `(vhc runtime)` exports have no `%` and no `:` followed later by a `.`. (2) Layout: `<out>/<unit>/<Module>.so` and `.vbi` (D191 (1)); unit and module must be one path component, else an error. (3) The record uid of D194 (5) is `rtd-symbol`'s text then `%HASH`, so the uid and the variable agree; the text changes only for con occs with `.` or `%`. No version bump: no `.vbi` was written before. (4) CLI (D191 (2)): `vhc-backend compile [OPTION…] FILE…`, options first; `--out DIR` defaults to `.` and is made as needed (an empty DIR, or one that looks like an option, is bad usage; a dir `-x` is given as `./-x`) (`ensure-directory!` joins `(vhc std)`, as `mkdir -p`); each `--iface-dir` must exist; `--level` is Chez's `optimize-level`, 2 or 3, default 3, not the Core level; `--dump-ir` and `--dump-scheme` exit 2 "not yet" until their tasks land; `--timings` prints the per-phase CPU ms (§2.2 "How each side is measured", `(vhc backend timing)`, M2/S01.T06; CPU ms with 3 decimals). The `.vbi` goes to `<out>/<unit>/<Module>.vbi`, named by the header. A file with no externals section is exit 2 (lowering needs the extids). Coordinator's call (M2/S01 stage review), narrowing D135 for `vhc-backend`: the files go in order, each read once, with only the path checks up front (missing file, directory); a file that can't be read or isn't valid UTF-8 stops the run at its turn with exit 2, and the files before it keep their output (diags, `.vbi`, timing lines). `vhc-core` pre-reads files 2..n, so it prints no diags on such a 2; here a pre-read would read the 104 MB modules twice. Until S04.T06 the `.vbi` is provisional, built from Core by `(vhc backend core-iface)`: level, core_hash (FNV-1a of the file's bytes) and tycons (one per `data`, `newtype`, `class`, `prim`, with the repr classes) are final; binders are recomputed from the IR (here the kind comes from the rhs after peeling `cast` and `lam`: `fun` with the flattened arity, `unlifted`, `static_con` for a saturated constructor of an own decl or an extdecl applied to atoms, where an atom in a strict field must be a value (a lit, a coarg, a cast of a value, a non-lifted var, a nullary con, or an own binder that is a `static_con`, `fun`, `static_pap` or `unlifted`: a saturated worker evaluates its strict args, so a thunk there makes a `caf`, and so does a strict cycle; S04 must then build static binders in dependency order, never with a placeholder in a strict field), else `caf`; no `static_pap`); refs are `'()`. `exported` means the module's export list names the binder (`nsvar`, `nsfield`, with the iface's unit and module: a re-export of another module's `foo` doesn't mark the own `foo`). It is not about visibility: every top-level binder can be used by other modules (dfuns, `$W…`, `$p…`, `$tc…`, `$trModule`), and no consumer may drop, hide or rename a binder because `exported` is `#f`; the flag is for M5's unfolding choices. GHC's root `:Main.main` is not a binder: its occ would clash with the module's `main`, no module imports `:Main`, and the runner finds it by its symbol `main::Main.main`. `vhc-backend iface FILE.vbi` prints any `.vbi` as text, one s-expression per line (`read-iface-file`, `print-iface`); a bad file, bad fasl data after a good header included, is exit 2 with the reader's message. Two FILEs with the same unit and module: the second overwrites the first (S04.T07). Rejected: plain `U:M.OCC` (not injective: module `A` occ `B.c` and module `A.B` occ `c`; `%` is an operator); relying on GHC's occ grammar (`mkName` takes any string); Z-encoding (unreadable in the REPL, and Chez symbols take any char). |
| D196 | Class-op selectors are marked in the Core format (M2/S03.T02p). Human's decision (2026-11-26): a plugin mark, not the `mkDictSelRhs` shape rule of plans/s03-t02-plan.md §3.4. A new entry `(dictsel NAME CLASS N)`, one per selector of each own class, in a section between the externals and the bindings, written from the same `classAllSelIds` list as the selector bindings (§6.1 "Class-op marks"); GHC's `ClassOpId Class` plus the field index (our class CON has no labels; M5's `dictSelRule` needs it). Format version 2; the reader rejects version 1 (a v1 file would lower a unary selector as a self-call); the boot store was re-exported (2026-11-28: 52 modules with marks). Lint 1 checks the marks (§6.1). Imported selectors stay `extid … classop`. The `.vbi` is unchanged (D194 (4) still holds: lowering reads Core; Note [Binder kinds] in `iface.chr` now says "or from the Core dictsel mark"). The backend knows a unary op by the mark (own) or the `classop` kind and the class's `extdecl` (imported), and rejects a `nonrec` self-call with no mark. Amends D160 (version), D171 (a new Lint 1 rule and reader checks). Rejected: an IDKIND on every own binder or in INFO (every binding or `info` line changes); a generic `(idkind NAME KIND)` entry (a kind can't carry the class and index); the head `classop` (one Scheme namespace per schema module, YCHR); a completeness rule in Lint (hand-written fixtures declare classes without selectors; the plugin can't miss a mark); a compatibility reader for version 1 |
| D197 | `(vhc runtime prims)` variants (M2/S02.T01b; §8.8). One file, two `meta-cond` arms on `(vhc runtime config)` (generated by `tools/rts-config.sh`; `VHC_PORTABLE_RTS=1` gives portable); trusted in the checker (`k_trusted`, own table, §2.3); the `rt-*.ss` tests run a second time against portable in `build/portable`; the arity mask honours wrapper procedures; the CAS may fail spuriously, callers retry. Amends D137 (a table for the trusted library). Rejected: two variant libraries re-exported by a third (Chez would compile the internal one even when portable is chosen); include files (a third kind of file); an environment variable read at expand time (stale objects: Chez does not see the change); a new `lib_kind` (`k_trusted` already behaves this way) |
| D198 | Thunks in the runtime (M2/S02.T02a, T02b, T03; §8.2). Records `thunk1`…`thunk8`, sealed nongenerative children of a non-sealed nongenerative parent `thunk`, plus `thunkv` (a vector of fv₂…fvₖ) for more than eight free variables (resolves D191 (7) 15). The entry and update sequence lives in `(vhc runtime thunk)`, which uses its own accessors (the portable prims ops are calls). Cleared slots hold the fixnum 0. The forcing form is `whnf` (Chez's `force` would clash). In M2 one blackhole, owner `main`; the pop is by link. `&haskell-exception` lives in a trusted `(vhc runtime exception)` (it uses `define-condition-type`). The checker accepts `nongenerative` always and `parent` in untyped libraries only (a record of the same library defined above). The D109 window test passes (D109). Amends D128 (e), D133, D137. Rejected: a parent chain (fewer names, unlike the spec's layout); `thunkN` to 16 or 64; `force` with `except` everywhere; trusting `thunk.sls`; hand-expanding `define-condition-type`; a `define-condition-type` subset form |
| D199 | Eval/apply on Chez arity masks (M2/S02.T04; §8.5). Fixed entries `apply1`…`apply4` plus `apply-fn`. The fast path is `procedure?` + mask + `fxbit-set?`, and the `procedure?` guard stays in every build (measured free; without it the internal mask read of a non-procedure is UB). PAP table n + r ≤ 8 (22 closures), an arity wrapper beyond. No PAP flattening. Known-function PAPs are codegen lambdas. `apply` does not force (D123; lowering writes the `eval`, D203). Arity 0 (mask 1), mask 0 and a rest lambda in the slow path are Chez errors. Measured (level 3, per 10⁸): direct call 0.07–0.08 s; `apply1` internal 0.13; `apply1` portable 0.17; `apply-fn` 0.21; table PAP 0.13; wrapper PAP 0.26–0.28; S2 judges these. (Judged by S2, D221.) Rejected: "call and catch the arity error" (Chez's error is non-continuable, catching it costs a handler frame per call, and it can't tell a wrong count from an error inside `f`) |
| D200 | (Amended by D213: codegen quotes the rtds, made while Chez expands the module; tag tables only for data types with a record constructor.) Constructor records and tags in the runtime (M2/S02.T05; §8.1, §8.2). `make-con-rtd` is the only maker of constructor rtds: nongenerative by the D194 uid, sealed, no parent, mutable anonymous fields; the same uid with another layout raises, at `make-con-rtd` and when an object that quotes the rtd loads, so a clash is never silent. Tags are 0-based in the runtime (the interface's are 1-based: codegen subtracts 1, and `register-tag-table!` wants exactly 0…n−1, so a forgotten −1 fails); one table per data type, one-constructor types included. `data->tag` forces and serves the three `dataToTag` ops; a box type never reaches it (lowering, D205). Write-back stores after `force-thunk` returns, outside the D109 windows. Whether codegen quotes rtds built at compile time (`docs/runtime.md` "What codegen emits") is S04.T03's call |
| D201 | (Amended by D236 (1): 711 of 735; the oracle is 54,303 lines, 580 primops; the "Left for M3" list is done.) Primop procedures: names, contract, GHC-undefined cases, oracle (M2/S02.T06a–T07b; §8.3). Runtime primops are procedures named `prim:` + occ with `#`→`^` (`primop-symbol` in `(vhc backend names)`), in six libraries; 362 of the 735 table primops (the rest raise when called, D202). State# is erased: zero-rep args are dropped, a result with no non-zero part is one unspecified value. Where GHC is undefined we choose: division by zero raises divZero, minBound quot −1 wraps, silly shifts give 0 (ConstantFold), out-of-range float→int gives minBound (x86_64). Values are canonical (Int in [−2⁶³, 2⁶³), Word in [0, 2⁶⁴), narrow values sign- or zero-extended). `Float#` is a binary32 value held in a flonum; int/word→float rounds once (sticky bit), since rounding through a double is wrong for about 1 in 2²⁹ values above 2⁵³. `Addr#` is a plain integer; a string literal is an immortal immobile bytevector in a runtime registry, because cp0 drops module variables that only feed an address. Small bodies are inlined by Chez across libraries; a hard test guards a hot set, because a later edit could silently stop it. Correctness is checked against GHC itself (`Oracle.hs`: 37,614 lines, 350 primops oracled), not by porting code. Differs from GHC: writes into literals succeed; `ByteArray#` out of bounds raises; `reallyUnsafePtrEquality#` is 1 on equal fixnums (§11). Left for M3: carry and double-word ops, bit counts, transcendentals, `decode*`/`cast*`, float min/max, fma, and the rest `docs/runtime.md` lists. Rejected: the occ itself as a name (can't be read in r6rs); z-encoding (unreadable); a hand-made name table (kept in step in two places); `$` (looks like Chez internals) |
| D202 | (Amended by D234 (5), D236 (1): panics raise `&haskell-panic`, which `catch#` never catches; a primcall reaches any exported `rts:L`. Amended by D215: a stub is an inline `error` at the site, and the names come from `(vhc runtime)`'s exports.) Foreign calls in the runtime (M2/S02.T07b; §8.7). `foreign-call` builds the procedure by `eval` of a `foreign-procedure` form at the first call, cached per process by name and Chez types; a missing symbol tries one `(load-shared-object #f)`, then is a Chez error (D116); the procedure is a plain lambda up to 4 args and an arity wrapper from 5. A primcall of label L calls `rts:` + L; the panic entries raise a catchable `&haskell-exception` in M2 (M3's `catch#` must exempt them). Coordinator's call (S02 stage review): a table primop or a primcall label with no runtime export becomes a procedure that raises "unsupported primop OCC" / "unsupported primcall L" when called, so the module loads (D116's rule); codegen gets the sets from `library-exports` at compile time. Human's decision (2026-11-27): keep `eval` (about 0.27 ms per distinct signature at its first call), and the standalone packaging embeds `scheme.boot` as well as `petite.boot` (§9.1; about 1.2 MB more per executable, and some boot load time). Amends D64 and D191 (7) 6 (primcall labels with no runtime entry). Rejected: a `(lambda () (foreign-procedure …))` maker per call site emitted by codegen (would drop the eval and keep petite only; kept as the fallback if a good reason appears) |
| D203 | Lowering rules (M2/S03.T01; §7.3 "Lowering rules"). Coordinator's calls (2026-11-26, plans/s03-t01-plan.md §11): (1) a `coarg` argument is the `void` atom, matching the zero-width `cobndr` parameter (D29; the stage text's "drops coarg in argument position" is superseded); (2) every constructor-worker occurrence is a `con` right-hand side, nullary included, so no use names a worker; (3) `apply`'s function is in WHNF: lowering writes the `eval`, and the runtime's `apply` never forces (D199). Arguments are atoms, bound left to right around the app, the head first; the rep of a non-trivial argument comes from the callee, else from the argument; lowering raises when none tells (no guessing lifted). Over-application binds every argument first (coordinator's call, S03.T03a). Imported functions are unknown until S04.T06, then the `imported-arity` hook converts the interface's flattened N to Core params. Differs from GHC: no demand-driven strict args (every lifted non-trivial argument is a thunk); no floating out of lambdas or to top level; constructor partial applications are eta-expanded lambdas; `apply` takes an evaluated function |
| D204 | Boxes, lists and erased constructors in lowering (M2/S03.T02a, T02b; §7.3 "Special cases", §6.1 "A unary class"). A case on a transparent box has no case node (`eval` of the field); a box is still built with `con`. A `List` case keeps Core's acons. A string alit stays unsupported in M2 (GHC makes none, D192 (3)). Existential binders are no IR binders; a REPARG cobndr stays a zero-width field, and a worker's existential coargs fill no field. Unary class ops are known by the `dictsel` mark or the `classop` kind (D196). Coordinator's call: an erased `acon` case is lazy (GHC never emits one); a `default`-only case on an erased type forces. Differs from GHC: a unary op with extra args is an `apply` of the dictionary's value, not one StgApp; a newtype worker or acon, which never occurs in Lint-clean Core, is erased rather than rejected |
| D205 | Primops, magic ids and foreign calls in lowering (M2/S03.T03a, T03b; §7.3, §6.1 "Reps from types"). Coordinator's calls: reps by substitution of the type args (no special cases); the ok-for-speculation float relaxation (GHC's `exprOkForSpeculation`, PrimOpId and div branches only); `nullAddr#` is `(lit nulladdr)`; the dataToTag ops keep their table occs (no VHC pseudo-op names); over-application binds all args first; capi stays unsupported; every static primcall lowers, and codegen makes a raising stub for a label with no `rts:` entry; `unsafeCoerce#` across reps is unsupported in M2; the `unsafeEqualityProof` case binder is an alias of the proof. The no-atom rule is shared (`no-atom-var?` in `(vhc backend rep)`): a worker, a primop, a `GHC.Internal.Prim` id other than `realWorld#`/`void#`/`proxy#`/`nullAddr#`, or `unsafeCoerce#`. Amends D191 (7) 6 (any static primcall lowers; "unsupported in M2" also covers a SIMD primop, a con of a type whose kind gives no rep, `unsafeCoerce#` across reps, a dynamic primcall) and D191 (7) 9 (`nullAddr#` is `(lit nulladdr)`; `dataToTag*#` on a box type is `0` after an eval, else the prim, an alias of `data->tag`; `tagToEnum#` is a rep-changing eval; `coerce` drops its evidence; `unsafeEqualityProof` cases drop, nested ones too) and D195 (4) (the no-atom rule of the provisional `.vbi`'s `static_con` is the shared one) |
| D206 | (Amended by D214: a pointer sum slot's dummy is `void` cast to the slot's rep, not a bare `void`.) Unboxed tuples and sums in lowering (M2/S03.T04a, T04b; §7.3). Flattening happens in lowering, by type. Coordinator's calls: zero leaves stay as zero-width IR variables (erased by codegen; GHC drops them and keeps one void for an all-zero binder); one return convention for every producer (non-zero leaves as values, none → one unspecified value, as the runtime's primops); a `let-values` binder is known-evaluated only when not lifted (amends D123); `void` is the dummy of a pointer sum slot; casts at construction are kept (an atom's rep is its slot's). A known function counts Core params, and the S04.T06 hook converts the interface's N. `(##)` is `void`, and static tops still count it as no atom. Sums use GHC's `ubxSumRepType` slots, a word tag literal (GHC: an Int# literal), `void` dummies (GHC: `absentSumFieldError`), and bind a lone alternative without a tag test. Differs from GHC: zero leaves inside tuples and con fields stay; the IR arity agrees with our interface and runtime, never with GHC's RepArity. Amends D89 (b) (a sum is GHC's slots, not "the slots of its widest alternative") |
| D207 | Join points on the IR (M2/S03.T05; §7.3 "Join points"). Coordinator's calls: an IR→IR pass `(vhc backend join-points)` after lowering, a port of GHC's tail-call info (OccurAnal) followed by a rewrite, with no fresh names; unlifted nullary joins only behind an IR ok-for-speculation guard (an IR `eval` may hold a call that must run); no joins for nullary con, pap or fun values or for tuples; rec groups all or none, no SCC split; `known_calls` on local funs whose every use is a `call` anywhere, never on tops; a join has no flag, and codegen may drop all its zero-width params (a 0-ary join is fine). Differs from GHC: more joins, since IR tails include seq, erased cases, box and tuple cases, and aliases; the extra-lambda join (a `pap` in tail) is missed. Amends D53 (a join may drop every zero-width param and be 0-ary), D89 (c) and D91 (found on the IR, not by lowering), and D101 (joins drop dummies with no mark). Rejected: tops with `known_calls` (unfoldings let other modules call them, D192 (7)) |
| D208 | (Amended by D213 (8): a static pap needs no patch; by D216: imported heads and imported lifted vars in strict fields stay cafs by design, not until S04.T06.) Literals, strings and top-level bindings (M2/S03.T01c, T06a, T06b; §7.3). Coordinator's calls: string literals are `str` atoms anywhere, the table built by lowering in Core order, deduplicated by bytes per module (unused entries allowed); a `string` rhs only for a top whose rhs is exactly the literal; a bignat literal is an unlifted atom, a shared constant bytevector (GHC allocates one each time); one kind rule, `top-kind` in `(vhc backend rep)`, for the provisional interface and lowering (Note [One rule for both sides]); own funs under-applied to static atoms are `static_pap` (N = 0 is a caf), imported heads cafs until S04.T06. A static atom is an IR atom var, an `atom-lit?` literal (string and bignat included), a coarg, or a cast of one; no top-level hoisting (`wantFloatTop` is not ported), so `$trModule`, `$tc…` and `$krep…` are CAFs. An erased-con top `x = N y` has the kind of `(var y)` alone. Static cycles have a lazy field or pap arg on each; codegen builds along strict fields first and patches the lazy fields at load (a pap reads its args when called: no patch, D213). S04.T06's interface from the IR: `pap` → `static_pap` (IR params of fn − atoms), `con C` → `static_con C`, `thunk` → caf, `string` → unlifted. Differs from GHC: a top pap is static data (GHC: a CAF). Amends D195 (the provisional interface's `static_con` rule and its `static_pap`), D194 (3) (erased-con binders), D192 (8) (top-level cycles) |
| D209 | Recursive local lets (M2/S03.T06c; §7.3 "Recursive data in `letrec`"). A local `let rec` is one `letrec`, each def classified as fun, value or thunk before any rhs is lowered. A value needs only lazy let floats (no eval or let-values float: GHC's Note [wantFloatLocal] Wrinkle (W1)). Coordinator's call: all of a value def's floats join the group before it, as GHC's `add_float`. A strict field holds an outside value, an earlier float, or a group fun in any order, never a group con, pap or thunk def; codegen fills fun closures before anything reads a strict field. Differs from GHC: `xs = I# (y +# 1#) : xs` stays a value with a thunk float for the `I#` (GHC: `xs` a thunk; neither speculates `y +# 1#`); `value?` does not look through a `let`, so `xs = let a = … in a : xs` is a thunk (GHC floats the let; speed only). Details D192 (8) for a local `letrec` |
| D210 | (Amended by D217: a file that needs a given module that failed is skipped with a note, not compiled; an older `.vbi` stays but the run never reads a given module's `.vbi`; the `.so` goes through a `.tmp` file, and it is deleted if the `.vbi` then can't be written, so a failed module gets neither new file. Amended by D211: `--dump-scheme` is implemented.) The IR lint and compile errors (M2/S03.T07a, T07b; §7.3 "IR lint", "Compile errors", §9.1 `--dump-ir`, §2.2). Coordinator's calls: the lint has its own env, built from the `.vcore`, sharing rules only through `(vhc backend rep)`; a zero-width scrutinee only for a default-only case or an EmptyCase; a box con is built with `con` (codegen: the field itself); an apply may return a tuple; a letrec strict field may hold an earlier float. `compile` runs the lint after lowering and join points: a problem is an internal error. A per-file internal error (the interface phase and i/o errors too) does not stop the run; only the first unsupported construct per module is reported; `--dump-ir` uses `(vhc core pretty)` and is timed as `driver`; "unsupported" is found by its message prefix. Amends D191 (7) 6 (the diag format `PATH:LINE:1: error: unsupported in M2: WHAT`, LINE the entry's line; no new `.vbi`; exit 1) and D195 (4) (only an unreadable or non-UTF-8 file stops the run; an older `.vbi` stays; `--dump-ir` is implemented, `--dump-scheme` still "not yet") |
| D211 | (Amended by D218: the umbrella has a signature table with only the names the tools use. Amended by D215: prims and foreign calls are done; by D212: thunks and forces are done; by D213: data is done, and the forms are wrapped in one `let-syntax`; by D214: joins and tuples are done.) The codegen contract (M2/S04.T01; §9.1 "The module's code", "Names", §8.3, `docs/runtime.md`). Coordinator's calls: a module is a Chez top-level program (D78), its forms `(import (vhc runtime))`, a define per strings entry, a define per top; `compile` makes it in the `codegen` phase and compiles it with `compile-to-port` (no source file) into `PATH.tmp`, renamed to `PATH` (no partial `.so`), in the `chez` phase, at `optimize-level` from `--level` (3, or 2 for a checked build), no inspector or source information; `--dump-scheme` pretty-prints the forms before the Chez compile. `void` and every use of a zero-width var are the fixnum 0; dummies (D29) stay, but a `known_calls` fun drops its zero-width params, keeping at least one (D53), and a call picks its args by the callee's param reps; `apply` passes every arg; a primop call drops its mono-zero args. Strings entry K is the top-level variable `U:M.%sK` (names.sls suffix `s`), holding the literal's address; a `string` top is an alias. Float literals are rounded by hand to binary32 (`flsingle` of `inexact` rounds twice), doubles by `inexact`; a bignat is a quoted bytevector constant. A case on float or double literals compares with `fl=`, as GHC's `==` (-0.0 matches 0.0), the others with Chez `case`. A pap is a lambda of the rest. The umbrella `(vhc runtime)` (`vhc/runtime.sls`) re-exports exception, thunk, apply, data, ffi and the primops-* libraries, with an explicit list checked by `rt-umbrella.ss`; it is trusted with no table (amends D132, D137). D149's unquote takes a `bytevector` too (fix the checker, not the code). Forms not done yet (thunks, forces, data, joins, tuples, foreign calls, imported callees) are an internal error "not yet: FORM (S04.T0N)". Supersedes D210's and D195 (4)'s "`--dump-scheme` not yet" |
| D212 | (Amended by D213: the write-back table of (6) is passed down explicitly.) Thunks and forces in generated code (M2/S04.T02; §9.1 "The module's code", §8.2, `docs/runtime.md`, Note [Thunks] and Note [Recursive groups] in `(vhc backend codegen)`). Coordinator's calls on the plan. (1) Each thunk site gets one static code procedure `U:M.OCC%tK`: OCC the enclosing top, K from 0 per top in pre-order in IR field order (let rhs before body, letrec binds in order, eval rhs before body, alts in order); a CAF's own code is `%t0`. A top's code procedures come before its define, in K order. (2) The slots are the free variables of the thunk body: vars with an `l` name and a non-zero rep that it uses and does not bind (tops, imports, `str` atoms, literals and zero-width vars are not slots), in ascending serial order. The code procedure is `(lambda (%t FV1) …)`, or `(lambda (%t %n) …)` with no free variable; it reads slots 2 and up into their local symbols, clears them all with the fixnum 0, then runs the body; a `thunkv` reads `fvs` into `%s`, clears it, then reads the vector. `%t`, `%n`, `%s` are codegen temporaries. (3) A CAF is `(define U:M.x (make-thunk1 U:M.x%t0 0))`; its body has no free variable; nothing is forced at load. (4) `whnf` is the only forcing form, made in one place (`force-datum`; Chez inlines it, and makes it a direct `force-thunk` on a local thunk). `eval x = rhs` is a `let` of rhs compiled with a forcing tail: a lifted, not evaluated tail atom is `(whnf x)`, in an atom rhs and in the tails of a bigger rhs (the lint allows such atoms, lowering makes none); fun and thunk bodies have a plain tail. Codegen reads only the evaluated flag at the use. Rejected: a new lint rule instead of the forcing tail. (5) A recursive group with a thunk (or, from S04.T03, a con) is `(let* (ALLOCATIONS) (letrec (FUNS AND PAPS) PATCHES … BODY))`, in group order, the `letrec` left out when empty. An allocation fills a slot that names a group binder only if the `let*` already bound it; else it gets 0 and a patch (`thunk-s1-set!`, `thunkK-sJ-set!`, `vector-set!` on `thunkv-fvs`), all before the body. S04.T03's cons follow the same rule. Rejected: `letrec*` (Chez boxes a thunk binder and checks it in the lambdas). (6) Write-back (§8.2) is at the forcing `eval` of a lazy field's binder, in the same Scheme procedure as the `case` that bound it, through `force-datum` (S04.T03 adds the table field binder → scrutinee and field; empty in a fun or thunk body); never at the read. The T02 acceptance items "a long lazy list in constant memory" and "write-back observed" move to S04.T03; T02 tests slot clearing with a weak pair, `bytes-allocated` and a negative control. Amends D211 |
| D213 | (Amended by D214: joins keep the write-back table of (5), they don't reset it.) Data in generated code (M2/S04.T03a, T03b; §7.3, §8.1, §9.1, `docs/runtime.md` "What codegen emits", Note [Data], Note [Write-back] and Note [Static cons] in `(vhc backend codegen)`). Coordinator's calls on the plan. (1) Reprs come from one rule, `decl->tycon` in `(vhc backend core-iface)` (the iface's): codegen takes the IR module and the imported tycons (`module->forms m imports`), own decls from the IR, imported ones from the vcore's extdecls until S04.T06 reads them from the `.vbi` (no codegen change). (2) rtds are quoted constants: every module is `(import (vhc runtime))` then one `(let-syntax ([%rtd …]) FORM …)`, uniform; `(%rtd UID NAME N)` calls `make-con-rtd` while Chez expands the module and gives `(quote #<rtd>)`; the fasl loader interns it by uid (D102) and the record ops on it are inline (`$record`, `$object-ref`, `$object-set!`). The backend never imports the runtime, so the checker is unchanged. Own record cons also get `(define U:M.C%rtd RTD)`, for tools and tests; code never reads it. A con's module need not be loaded to build or match its values. Rejected: an rtd define read at use (no inlining, a static ref per user); codegen calling `make-con-rtd` (the checker can't type the runtime's imports; unreadable dumps). (3) A con's fields are its non-zero flattened leaves, in order; a `void` atom in a stored slot is 0. `con` is the fixnum TAG−1 (repr `tag`), `((record-constructor RTD) a …)`, the one stored atom (`box`), `(cons a b)` or `'()`. (4) `case` on a data type: the decl is the first acon's; its tag cons are a fixnum `case`, its record cons an `eq?` chain on `(record-rtd s)` (`%r`), no test for one record con, both under `(if (fixnum? s) …)` when the type has both; a list is `(if (pair? s) …)`. When the alts cover a part, its last alt is the else; else the default, or unreachable. A default two parts need is bound once, `(let ([%d (lambda () DEFAULT)]) …)`. An alt binds each stored field with the record accessor (or `car`/`cdr`); zero binders are not bound; a strict field's binder is evaluated, never forced. (5) Write-back (D212 (6)): `expr->datum` takes a table of the lazy field binders of the enclosing acon alts (serial → scrutinee code, con, field), reset to empty in fun, thunk-code and pap bodies, and in joins until S04.T04; the `%d` lambda is no boundary (it runs inside the case, so it keeps the table). `force-datum` of a binder in it is `(if (thunk? b) (let ([%w (force-thunk b)]) (STORE s %w) %w) b)`, STORE the record mutator, `set-car!` or `set-cdr!`. (6) Tag tables: `(register-tag-table! 'U:M.T (list (cons KEY TAG) …))` for each own `data` decl with at least one record con, after its rtd defines; a type of tag cons only gets none (amends D200). Classes, newtypes, List and box types get none. (7) In a recursive group a con is an allocation in the `let*`; a field that names a group binder not yet bound gets 0 and a patch with the record mutator, `set-car!` or `set-cdr!`, before the body (D212 (5)); a strict field is late only for a group fun (IR-N4). (8) Static con tops (S04.T03b): defined after the other tops (funs, paps, CAFs, string tops, which read no top at load), in module order but depth first along stored strict fields (a tuple or sum leaf is lazy, as IR-N5), so a strict field never holds a placeholder; a strict cycle (IR-N5) is an internal error. A field that names an own con top not built yet (itself or a later one) gets 0 and a patch after all the con defines: the record mutator, `set-car!` or `set-cdr!`. A static pap is a lambda that reads its args when called, so it needs no patch (corrects §7.3's "pap args at load"). An imported top in a con field is read at load: the one static dependency left (S05 orders the loads). (9) Static refs (amends D194 (6), `iface.chr` Note [Static refs]): with quoted rtds a con's defining module is not a static ref, and a static pap reads nothing at load, so it is not one either; a ref is static only when a con top's field names a top of that module. S04.T06's refs count con names (in `con` and `acon`) as non-static refs, so the defining module gets loaded and its tag table registered. The all-zero-tuple REPARG edge case stays a 0-field record. Amends D194, D200, D208, D211, D212 |
| D214 | Multiple values and joins in generated code (M2/S04.T04a, T04b; §7.3, §8.5, §9.1, Note [Joins and values] in `(vhc backend codegen)`, `ir.chr` Notes [Multiple values] and [Reps after flattening], Note [Unboxed sums] in `(vhc backend lower)`). Coordinator's calls (S04.T04 plan §0). (1) `void` meant two things: a zero leaf and the dummy of a pointer sum slot. A fun body has no result reps, so codegen could not tell them apart in its `values` (`\x -> (# (##) \| #)` would return 1 value where its caller binds 2). Lowering now makes a pointer-slot dummy a cast of void, like any cast at construction: `eval c = (atom void) in …`, `c` fresh, of the slot's rep, evaluated (IR-E1). An atom's rep is then its slot's for dummies too, `void` in `values` is always a zero leaf, and codegen erases `values` atoms by their rep. The lint's IR-R5 lets a `values` `void` fill only a zero binder; IR-R4 (args, con fields) stays lenient, since codegen picks those by param and slot reps. Chez folds the extra `let`. Rejected: a new IR atom for the dummy (churn in every atom match); result reps on IR `fun` (a large schema change); returning zero leaves too (`IO a` would return 2 values, against §8.4). (2) Values (S04.T04b): `values` keeps its non-zero atoms (not `void`, not a use of a zero var): none is one unspecified value, the fixnum 0 (as `void`); one is the plain atom; more is `(values A …)`. Atoms are never forced there. A fun whose body is `values` returns many values, and a tail call or `apply` passes them through. (3) `let-values xs = rhs in b` binds the non-zero binders: none is `(let ([%u RHS]) B)` (`%u` a codegen temporary, one value, which level 2 checks; `begin` would not), one is `(let ([X RHS]) B)`, more is Chez's `let-values`. The rhs has a plain tail and keeps the write-back table: Chez makes `let-values` a `call-with-values` with lambda producer and consumer, in the same frame, with no allocation (probed). A prim there returns the runtime's count, the same convention. (4) Joins: `join l ps = rhs in b` is `(let ([L (lambda (P …) RHS)]) B)`, `joinrec` a `letrec` of such lambdas, `jump l as` is `(L A …)`. L is the label's local symbol (serials are unique in a top). P are the non-zero params, so a join may be 0-ary; a jump picks its args by the label's param reps, never the atoms' (IR-R4 lets `void` fill a lifted param), from a per-top table filled with the other tables. A join's rhs and body take the join's tail mode, so a join in an `eval` rhs gets a forcing tail in its rhs. (5) Joins become Chez labels: probed at levels 2 and 3, a join with free vars and two jumps, a `joinrec` loop and a join in a non-tail position allocate 0 bytes (an escaping lambda as control allocates), and cp0 inlines small ones. So no lambda lifting, and joins keep the enclosing write-back table (amends D213 (5)): they are in the same frame, the scrutinee is in scope where the join is bound, and retention is that of inlined code. A `joinrec` forces and stores again each round, as cheap as `whnf`. The `%d` default lambda of D213 (4) is a nullary join in all but name, and needs nothing more. Amends D206, D211, D213 |
| D215 | Prims in generated code (M2/S04.T05; §7.3, §8.3, §9.1, Note [Prims] in `(vhc backend codegen)`). Coordinator's calls on the plan. (1) No open-coding table: Chez inlines the small runtime primop procedures through the umbrella into a top-level program at level 3 (probed). (2) The runtime's names are an argument of `module->forms`; `vhc-backend compile` reads them once per run with `(environment '(vhc runtime))` and `library-exports` (a checker signature for `environment`, an opaque type), before the timer. (3) A primop or primcall label with no runtime export is an inline `(error 'vhc "unsupported primop OCC")` / `"unsupported primcall L"` at the site, with no args: a Chez error, not a `&haskell-exception`, so `catch#` won't swallow it. The choice is made at compile time. (4) One `(define U:M.%fK (foreign-call "L" '(R …) 'RES))` per distinct (label, kept arg reps, result rep) per module, K in first-use order (tops in module order, IR field order in a top), after the strings; conv and safety are ignored in M2. Args are kept by the op's flat signature reps, never the atoms'. RES is `void` with no non-zero result leaf, else the one leaf. (5) A rep `foreign-call` would reject at load (lifted, an unlifted result, two non-zero results) is an internal error at compile time, so a module always loads (D116). (6) IR lint IR-P1: "tagToEnum# in a prim". No split golden FFI fixture. Amends D202 and D211. Rejected: a module-level `%p` stub define (a new suffix and dedup for nothing: a primop is never a value); an expansion-time `%prim` macro (`--dump-scheme` and the datum tests would not show stubs); a build-time list of names (a second source of truth); importing the runtime into the backend (checker and build order) |
| D216 | (Amended by D217: (5), a module given in the same run comes only from the run, never from `--out` or an `--iface-dir`; before it compiles, from its Core-only interface (2); by D228: (3) the format is version 3, with the static entries and the capi stub flag.) The interface from the IR, reading the imports, and imported calls (M2/S04.T06a, T06b, T06c; §9.2, §7.3, `iface.chr` Note [Static refs] and Note [Runtime hash], Note [Interface from the IR] and Note [Refs from the IR] in `(vhc backend ir-iface)`, Note [Interface search] and Note [Built-in Prim interface] in `(vhc backend imports)`, Note [Cross-check] and Note [Arity from TYPE] in `(vhc backend cross-check)`, Note [Imported functions] in `(vhc backend lower-env)`). Human's answers (2026-11-29, S04.T06 questions 1 to 4; 1 is (9)) and coordinator's calls on the plan (plans/s04-t06-plan.md D1 to D6). (1) `compile` writes the `.vbi` from the IR with `ir->iface m core-hash runtime`: `fun` gives `fun (length params)`, `con C` `static_con C`, `pap f as` `static_pap` (f's IR params less the atoms; f is an own fun top), `thunk` `caf`, `string` `unlifted`; the rep is the top var's, `exported` comes from the IR's exports, `:Main.main` gives no binder (its uses are still refs), tycons come from the IR's decls by `decl->tycon`. It runs in the `iface` phase. (2) One rule, two views: `top-kind` gets no imported relaxation (coordinator's D1), so imported pap heads and imported lifted vars in strict fields stay cafs, by design. Binder kinds then need no imported facts, and `vcore->iface` (now "the Core-only interface", refs `'()`) gives the same binders and tycons; tests compare both, binder by binder, over the tests/lower fixtures, every golden entry and every fixture that lowers whole. It is kept for S04.T07's interfaces-first pass on hs-boot cycles. (3) Format version 2: the body gets `runtime :: int` after `core_hash`, the 64-bit FNV-1a of the names `(vhc runtime)` exports, sorted, each followed by a newline (`runtime-fingerprint` in `(vhc backend iface)`, shared with S05). `compile` computes it once per run from the names it already loads (D215 (2)). S05's loader compares it with the running runtime, since a stub choice is made at compile time. `(vhc runtime version)` is not used: it is a constant nobody bumps. A version 1 file is rejected ("compile the module again"). (4) Refs: the modules of the `e` names in use atoms, `call`, `apply` and `pap` fns, and `con` and `acon` names, over every top, `:Main.main` included; not the module itself, not `GHC.Internal.Prim`; one per (unit, module), sorted. Static only when a field atom of a con top names a top of that module (lazy or strict field; D213 (9)); con names and anything inside a fun, thunk or pap are not static. Rejected: relaxing `top-kind` with imported kinds (breaks the Core-only view T07 needs); refs from Core (lowering drops and adds references); deferring the runtime field to S05 (a second version bump). (5) Reading (T06b): `compile` reads the `.vbi` of each module the Core takes facts from (the modules of `vanilla`, `classop` and `worker` extids and of `data`, `newtype`, `class` and `prim` extdecls; not the module itself, not `GHC.Internal.Prim`; `family`-, `abstract`- or `axiom`-only modules need none). Search: `--out` first (the human's answer 3: like GHC's home package; without it, A then B in one run needs `--iface-dir OUT`, which may not exist yet), then each `--iface-dir` in order; the first file found wins, a bad file is an error with no fall-through; one cache per run by (unit, module), and each `.vbi` written goes in it. Errors, exit 2, per file, the run goes on: `PATH: no interface for UNIT:MODULE (needed by NAME)` (NAME `UNIT:MODULE.occ`, the module's first extid, else first extdecl; the first missing module only); a bad `.vbi` is `PATH: ` and the reader's message. Reading and the cross-check are timed as the `iface` phase. (6) `GHC.Internal.Prim`'s iface is built in from the primop table, once per run (D191 (7) 8): primops and pseudoops of arity > 0 `fun ARITY` lifted, pseudoops of arity 0 `unlifted` with the table's rep (`unlifted` now means a non-lifted top value, never forced: an `Addr#` string or a Prim value of rep addr or zero; D194 (3)), tycons `prim` with no cons for each primtype and for the wired-in `TYPE`, `CONSTRAINT`, `~#`, `~R#` (not in `primops.txt`); never searched, written or a ref. (7) Lowering, the IR lint (`vcore->lint-env v imports`) and codegen (`module->forms m imports runtime`) take the imports; codegen's imported cons now come from the `.vbi` (`imports-tycons`), not from the extdecls. Lowering and the lint read the kinds since S04.T06c, (9). (8) The cross-check (§14 item 25; D191 (7) 13): after reading, before lowering; `vanilla`, `classop` and `primop` extids against their binder (exists, REP equals the rep, `fun N` fits the TYPE by `arity-mismatch?`: an error only when the arrow widths skip N or a data or prim result comes before N; a primop the table lacks is skipped), `worker` extids not, `data`/`newtype`/`class`/`prim` extdecls by `decl->tycon` against the iface tycon (dkind, con count, per con occ, tag, fields with rep and strict mark, repr class; not the record uid, which hashes type var occs that the two views may spell apart: 73 such cases in the boot store, `TrApp`'s `a1` for `a`). The first problem is `PATH: interface mismatch with VBI: WHAT`, exit 2, nothing written. On the boot store (a probe of the Core-only ifaces of all 508 modules) the check finds 55 extids whose binder is not in the defining module's Core at all, for two causes (§14 item 25, kept open): the importer's desugarer inlines GHC's compulsory `$dm` unfoldings from the optimized `.hi`, which name binders the exported desugared Core lacks (`fromJust1`, `$wreadS_to_P`, `$fApplicativeP_$cpure`, `readS_to_Prec1`; M3 fixes the export), and `GHC.Internal.Magic.nospec` is a wired-in magic id with no binder (fixed in S04.T06c, (9)). Human's decision (2026-11-30): the "no binder" error stays. Tests compile against stub ifaces built from the importers' own extids and extdecls (`tests/iface-stubs.sls`: every imported value a `caf`), so `ci`'s check of ghc-internal is vacuous until S05's run-check. Rejected: searching only `--iface-dir`; reporting every problem; an arity rule through newtypes (IO hides arrows); comparing record uids (false mismatches). (9) Imported calls (T06c; the human's answer 2026-11-29, which replaces S03's plan to turn N into Core params through the TYPE's arrows, §7.3 "Imported functions"): `how-of` stays `unknown` for imported names, and `imported-fun-arity` gives N for a `vanilla` or `classop` extid whose iface kind is `fun N`. Its args are lowered to atoms (slots from the TYPE), and m atoms are a `call` (m = N), a `pap` (m < N) or a `call` of N then an `apply` of the rest (m > N); the same in `lower-ucm-apply`. An extid's var is evaluated when not lifted or its kind is a value (`imports-evaluated?` in `(vhc backend imports)`, which lowering and the IR lint share); a `caf` or a name with no binder is not. The lint's IR-S2 reads that flag, IR-C1, C2 and C5 accept an imported `fun N` (N atoms; a pap 1 ≤ atoms < N), IR-R4 skips imported callees (no param reps). Codegen's callee of an imported `fun N` keeps all N params (a top never has `known_calls`), so a call passes every atom and a pap is a lambda of N − atoms params; the "not yet: call of an imported fun" error is gone. `top-kind` is unchanged ((2)), so an imported pap at the top (`p = M.f x`) stays a caf. `GHC.Internal.Magic.nospec` (wired in, no binder: GHC's Note [nospecId magic]) is an identity head of arity 1 in lowering (a new `lower:head` `nospec`; `no-atom-var?` names it), and the cross-check skips its extid; another missing binder is still an error. A `(# #)` param has rep zero and width 1, and no store module has a `(tuple)` rep, so a `(# #)`-only function is `fun 1`, never `fun 0` (the plan's risk does not arise). Rejected: turning N into Core params through the TYPE (fails at every IO function, ambiguous with zero-width params); relaxing `top-kind` for imported paps (breaks (2)). Amends D191 (7) 7, 8 and 13 (done), D194 (version 2, the `runtime` field, `unlifted` for Prim values), D195 (4) (the provisional `.vbi` is gone) and D208 (imported heads and imported lifted vars in strict fields stay cafs by design). |
| D217 | The driver: many files, compile order, Core-only interfaces, skips (M2/S04.T07; §2.2, §9.1, §9.2, Note [Compile order] in `(vhc backend order)`, Note [Given modules] in `(vhc backend imports)`, Note [Core-only check] and Note [Imports in compile] in `(vhc backend main)`). Human's answer (2026-11-29, S04.T06 question 4: interfaces first for hs-boot cycles with the Core-only builder, kept, tests check it agrees) and coordinator's calls on the plan (plans/s04-t07-plan.md). (1) Order: `compile` reads line 2 (the header) of each file up front (a bad line gives no header: the file's own read reports it at its turn). Such a file is no given module: an importer is compiled against that module's `.vbi` found on disk (an old one in `--out`, or a stub), which may be stale; the run still exits non-zero, since the bad file fails (the pre-read and the full read use the same line rules). A file's deps are its header `dep`s that name another given module. The walk takes the files in command-line order and puts each file's deps first, depth first, deps in command-line order; an order that already has deps first is kept. No SCC pass: in a cycle the walk skips a file it is still visiting, so the file reached first is compiled last. Diags, notes, dumps and module timing lines come in compile order. S05's `run-check` gives the files in any order and relies on this. (2) Interfaces first, on demand: a module given in the run is never read from disk (an old `.vbi` in `--out` may be stale: closes the S04.T06b review's F3; amends D216 (5), whose search no longer covers a given module). Before it compiles, a file that needs it gets its Core-only interface (`vcore->iface`, D216 (2)), built once from its `.vcore`, kept in the run's cache, not written; its source in messages is "the Core-only interface of PATH". When the module compiles, its IR interface replaces it, after a check that the binder and tycon lines agree (else "internal error: the Core-only interface disagrees with the IR one: LINE", exit 2, nothing written). Why on demand: an eager pass over the cycles' direct back-edge targets is unsound on the boot store (in the 178-module ghc-internal SCC 88 (importer, needed) pairs name a module that is no direct back-edge target: inlined unfoldings bring in extids such as `GHC.Internal.Err`'s); eager over whole SCCs is sound but reads 109 MB more. A Core-only build is timed in the importer's `iface` phase. (3) A given module that fails (a diag, a problem, or skipped) makes every file that needs it skip: the note `PATH: not compiled: needs UNIT:MODULE, which did not compile` on stderr, which sets no status (the failed module already set 1 or 2); the skipped file counts as failed in turn. A Core-only build that can't read the file (a diag, no externals, an i/o or UTF-8 error) fails the module too. Inside a cycle, a file compiled against a Core-only interface keeps its output if that module then fails; the run exits non-zero anyway. (4) Two given files with the same unit and module: exit 2 up front, `PATH2: module UNIT:MODULE is also given as PATH1`, nothing compiled, no totals (amends D195 (4)'s "the second overwrites the first"). (5) No partial or mismatched output: the `.vbi` is built from the IR before codegen; the `.so` goes to `PATH.tmp` and is renamed, then the `.vbi` is written (through its own `.tmp` and rename, D194 (9)); a raise deletes the `.tmp`, or the new `.so` if the `.vbi` write fails, so a module that fails gets neither file (amends D210). A Core-only build that raises an internal error marks the module failed, so later importers skip instead of reading the file again. (6) `--timings` keeps S01.T06's lines: the header pre-read is one span with no module (`read` and `driver` rows, totals only); a skipped file has no module lines. Rejected: requiring the caller's order (the hs-boot pairs need each other both ways); an eager Core-only pass over direct back-edge targets (unsound, above); exit 2 for a skipped file (one unsupported construct would turn a whole run into a tool error); reading a given module's `.vbi` from `--out` (stale after a failure). |
| D218 | (Amended by D219: (5) the stand-in text is replaced by the printer, a function or dictionary NAME is not forced, and a raise keeps the text so far; (6) the umbrella's table also types `data->tag`, `force-field!`, `force-car!`, `force-cdr!` and the new `value->number`, and `print-graph` leaves the checker's Chez table again (2026-11-30, S05 stage review: the stand-in printer was its only user); by D247: (1) `vhc-run --main` is a second mode, with its own usage line; `plan-load` takes root names (none in NAMEs mode).) The loader and `vhc-run` (M2/S05.T01b; §2.3, §9.1, `docs/backend.md` "vhc-run", Note [Load order] and Note [Load checks] in `(vhc backend load)`, Note [Running] in `(vhc backend run)`). Coordinator's calls on the plan (plans/s05-t01-plan.md). (1) CLI: `vhc-run [--obj DIR]… [--trace] --core FILE.vcore [--] [NAME…]`. `--obj` defaults to `.`; the dirs are searched in order, the first `<dir>/<unit>/<Module>.vbi` wins, and its `.so` must be beside it. `--trace` prints `load UNIT:MODULE SO` on stderr. No `--level` (a compile-time choice): "unknown option". Zero NAMEs only loads. A NAME is an occ of the root module (the `--core` header), else `PATH: no binder NAME in U:M`. `--` ends the options (a NAME like `-->`). Amends D191 (2). (2) Closure and order: the root and its `.vbi` refs (D99), transitively; a depth-first post-order over all refs, then each module after its static deps (`hs-boot` edges are recorded nowhere). No placeholders: a cycle of static refs is "cycle with static data: U:A -> U:B -> U:A" (amends D78 and §9.1, for M2). (3) Checks before loading, exit 2, the first problem stops: a missing `.vbi` ("no object for U:M (needed by U:N)"), a bad one (the reader's message), a static cycle, a root `core_hash` that is not the hash of the `--core` bytes ("compile it again": S05.T02 prints values of the `.so` with the types of the `.vcore`), a `.vbi` with no `.so`, a runtime hash that is not this run's (D216). Chez also refuses a `.so` compiled against another build of `(vhc runtime)` ("different compilation instance"): that is "run make build, then compile it again". So any runtime rebuild makes every object stale, and S05.T04's up-to-date rule must include the runtime's objects. Any other raise while loading is "SO: load failed: TEXT". (4) "unresolved external U:M.occ", exit 2: before loading, for a vanilla or classop extid of the root whose module is in the plan but whose `.vbi` has no such binder (not `nospec`; the same at level 2 and 3, before a static con of the root reads it); while loading, for Chez's "variable X is not bound" when X decodes as a top (static data of a stale module that is not the root, level 2 only); after loading, before forcing, for a NAME whose variable is not `top-level-bound?`. References between the other modules are not checked before loading: at level 3 a stale one is undefined behaviour. (5) Forcing: each NAME in order with `whnf`, printed `NAME = TEXT` on stdout. TEXT is a stand-in (`write` with `print-graph` on) until S05.T02's printer. A raise prints `NAME = *** exception: MSG` (a Haskell exception's message, else Chez's text), the next NAME still runs, and the status is 1. Exit codes: 0 ok, 1 a NAME raised, 2 anything else (internal errors included). (6) Typed tool code reaches the runtime through the umbrella `(vhc runtime)`, which gets a signature table, `checker/prims/vhc-runtime.scm`, with only the names the tools use (`whnf` now; S05.T02 adds its own); exceptions come from `(vhc runtime exception)`'s table (amends D137 and D211). Typed code never imports a runtime part such as `(vhc runtime thunk)` (untyped, `parent` records). The import also loads the runtime instance the objects link against. `load`, `top-level-bound?`, `top-level-value` and `print-graph` join the checker's Chez table. `read-core` and `load-runtime-exports!` move to `(vhc backend iface)`, shared by compile and run. Rejected: the dynamic route (`environment` and `top-level-value`, with an `unsafe-cast` for each runtime procedure); placeholders for static cycles (no fixture needs them); a per-library untyped flag in the checker; exit 1 for an unresolved external (it is found before any NAME runs). |
| D219 | `vhc-run`'s printer (M2/S05.T02; §2.3, `docs/backend.md` "vhc-run", Note [Show] in `(vhc backend show)`, Note [Literal text] in `(vhc backend show-lit)`). Coordinator's calls on the plan (plans/s05-t02-plan.md). (1) The text of a NAME is GHC 9.14.1's `show` with derived `Show` instances, found from the binder's TYPE and the `.vcore`'s decls and extdecls; no `Show` instance is needed. Derived Show's format: precedence 11 for con args, record syntax when every field has a label, tuples `(a,b)`, lists `[a,b]`, a list of GHC's `Char` as a string literal (GHC's `showLitString`, ASCII out). Core has no fixity and no "declared infix" bit, so an operator con with two fields prints infix as derived Show does for `infixl 9` (`showParen (d > 9)`, both args at 10), also when it was declared prefix; a con declared infix with backticks (``Int `Bt` Int``) prints prefix, `Bt 1 2` (GHC: ``1 `Bt` 2``). A fixity and "declared infix" mark on CON is for M3. (2) Boxes: only GHC's own print as their literal, by name (`Int`, `Word`, `Char`, `Double`, `Float` of `GHC.Internal.Types`, `Int8`…`Int64` of `GHC.Internal.Int`, `Word8`…`Word64` of `GHC.Internal.Word`): `3`, `(-3)` at precedence 11, `'c'`, `1.0e-2`. Any other box prints as derived Show does: `data N = N Int#` gives `N 5#`. Unlifted numeric fields use derived Show's text at precedence 0, no parens: `-1#`, `3##`, `'c'#`, `-1.5##`, `-3#Int8`, `7#Word8` (settled by a GHC oracle, `tests/unit/show-oracle.ss`). Doubles and Floats use a copy of GHC's `floatToDigits`. Other unlifted values (`Addr#`, arrays, `State#`, source-level unboxed tuples and sums, zero-width fields): `<#>`. An unpacked field prints the value it holds: a product from its REPARGs, a sum (`{-# UNPACK #-}` on a type with more cons) from its tag leaf and the slots `sum-layout` gives, the rule lowering builds them by: `US (Jj 7) 8`. (3) Markers, never forced: `<function>` (a function type), `<dictionary>` (a class), `<?>` (an unbound or existential type variable, a family, an abstract tycon, a missing decl). Integer and Natural have no rule yet: they print as their cons (`IS 3#`) until M3. Data family instances print `<?>`. A field whose type is a family app prints `<?>` (no reduction: GHC `TF 3 4`, here `TF <?> 4`). A top of type `forall a. a` prints `<?>` and is not forced (GHC would raise). (4) Forcing: the printer forces what it prints and nothing else (a function NAME is not forced, so a raising CAF of function type prints `<function>`, status 0). Evaluated thunks are written back (`force-field!`, `force-car!`, `force-cdr!`). A raise while printing gives the text so far then `*** exception: MSG` on the same line, as GHCi does (`[1,2,*** exception: divide by zero` when an element raises, `[1,2*** exception: divide by zero` when the tail does); the next NAME still runs and the status is 1. A string is written as GHC's `showList` and `showLitString` do: the opening quote before the spine is forced, each char's escape at once, then `\&` once the next char is forced (`protectEsc`), so a raise gives `"a\200*** exception: …` as GHC. (5) Limits, for cyclic and infinite values: 100 elements a list, then `,...]` (a string: `"abc"...`); 10000 values a NAME, then `...` ends the line, closing parens included. No CLI option. (6) Typed code: `(vhc backend show)` is checked and uses the runtime through the umbrella's table, which gets `data->tag`, `force-field!`, `force-car!`, `force-cdr!` and `value->number` (new in `(vhc runtime data)`: a number, else an error); no `unsafe-cast`. The repr classes come from `decl->tycon`, and `leaf-slots` moves to `(vhc backend rep)`, so the printer reads records by codegen's layout. The layout is the `.vcore`'s: the loader does not check it against the loaded objects and `force-field!` reads unchecked, so a stale import's layout is undefined behaviour. Amends D191 (4), (7) 5 and D218 (5), (6). Rejected: whole-line exceptions (they drop what GHCi shows); a `value-kind` view (the type always says what a value is); printing in untyped runtime code (it would import the Core schema); own boxes as their number (GHC's `show` gives `N 5#`). |
| D220 | (Amended by D234: (1), the status is also 1 when a line has `*** panic: `; (6), two NAMEs may force one raising CAF: both print the exception, except after a Chez error or a panic (`<<loop>>`). Amended by D233: (4)'s up-to-date key also holds the content of `$(BOOT_DIR)/stamps/ghc-internal` (the export's run id), so a re-export recompiles the 11; a new plugin alone does not. A coordinator's call from the S01.T03 review; see `tests/run-hs.sls` and `docs/backend.md` "After a plugin change".) The run programs and `make run-check` (M2/S05.T04; `docs/backend.md` "run-check", `tests/run/hs/README.md`, `tools/run-check.ss`, `(tests run-hs)`). Coordinator's calls on the plan (plans/s05-t04-plan.md). (1) Programs: `tests/run/hs/P.hs`, one module each, `NoImplicitPrelude`, importing only the 11 primitive modules and `GHC.Internal.Prim`. Line 1 is `-- vhc-run: NAME…` (default `result`). No `-- vhc:` line: a first line that mentions vhc and is not `-- vhc-run:` is an error. `P.expected` is `vhc-run`'s stdout, hand-written (D191 (4), D219); the status is 1 when a line has `*** exception: `, else 0; stderr is empty. (2) Levels: each program exports at `-O0` and at `-O1 -fno-enable-rewrite-rules`, both against the one `.expected`. The plugin exports desugared Core, before the simplifier, so the two levels give almost the same Core in M2; the `-O1` leg still covers the desugarer's flags (rewrite rules on gives `build`). `-O2` adds nothing in M2 (D191 (7) 16); rules need `GHC.Internal.Base` (§14 item 30). (3) `make test` (`tests/unit/run-hs.ss`) exports every program at both levels with the installed GHC and the plugin (no boot store needed) and checks: one `.vcore` that reads; the closed set (every module of its header's deps and of its `needed-modules` is one of the 11 or `GHC.Internal.Prim`); a bad `-- vhc-run:` line fails that program only; the NAMEs are distinct top-level binders; the `.expected` has one line per NAME, in order; no `.expected` without a `.hs` and the reverse. (4) `make run-check` (needs `build plugin`, not in `ci`, capped by `RUN_CHECK_TIMEOUT`, 1800 s; inside, GHC and a program's compile get 300 s each, the 11 1200 s, a load or run 120 s) runs `tools/run-check.ss CORE-DIR OBJ-DIR WORK-DIR` on `$(BOOT_DIR)/core`, `RUN_CHECK_OBJ ?= $(BOOT_DIR)/obj` and `build/run-check`. When the 11 are stale it compiles them in one `vhc-backend compile --timings` run (the driver orders them, D217); then it loads each with `vhc-run` and no NAME; then, per program and level, it exports, compiles against OBJ-DIR and runs, and compares. The up-to-date rule is a key in `OBJ-DIR/ghc-internal/run-check.stamp`, written after a compile with status 0: the repo root, then path, size and mtime of every `.so` under `build/obj/vhc` and `build/gen`, then path, size and mtime of the 11 `.vcore`. Stale when the key differs or one of the 22 `.so`/`.vbi` is missing. Not "newer than": a `BOOT_DIR` shared by worktrees holds objects newer than a checkout's runtime that Chez still refuses (another compilation instance, D218 (3)). No `boot-export.sh verify` first (a plugin rebuild would ask for a 3 h export), and nothing printed about it. Output: a table of the 11 (compiled or reused, CPU ms per phase, load ms, status ok, compile (no `.so` or `.vbi` after the compile) or load) and one of the programs (export, compile and run ms, status ok, names (a bad `-- vhc-run:` line, a failed row), export, compile, run, diff or skipped), the summed `timing-total` phases, the peak RSS of the `vhc-backend` and `vhc-run` runs; TSVs in WORK-DIR; diffs and stderr after the table, on stderr. Exit 0 all ok, 1 a failed row, 2 a tool problem (usage, no boot store, no GHC or plugin, `vhc-backend` status 2 on the 11, an internal error); 2 wins. Tools may import `(tests …)` libraries: `(tests run-hs)` is shared by the tool and the test, and builds its GHC command with `(tests core-util)`. (5) Known limits (§14 items 29 to 31): derived `Eq` on a sum with fields calls `GHC.Internal.Control.Exception.Base.patError` (M3), so such a type gets a hand-written `Eq` and a derived `Ord`; rewrite rules at `-O1` need `GHC.Internal.Base` (M3); `quotInt#` by 0 raises "divide by zero" (§8.3) where GHC traps, so that `.expected` line is not GHC's. (6) Rules for programs: each raising NAME has its own raising expression and no other NAME uses a raising CAF (a shared one can print `<<loop>>`, D191 (7) 5); a raising top has a concrete type (D219 (3)); inputs are `NOINLINE` tops, so the primops stay in if the export ever runs after the simplifier (today nothing folds). The `.expected` lines were checked once against GHC 9.14.1 by the implementer (a scratch `Main` with derived `Show`), not by a test. Rejected: "newer than" (above); verify as a gate; a committed GHC oracle for the programs (a generated `Main` and `Show` instances: not worth it in M2). |
| D221 | Spike S2, M2 part (M2/S06.T01a, T01b; `spikes/s2-dispatch/`, its README, `reference.tsv` and `sandbox.tsv`; §7.3, §8.1, §8.5, §9.1, §13). Method: the m2-bench harness (S06.T00): hand-written Core kernels compiled by today's codegen (`baseline/`), variants made mechanically from them (`variants/edit.ss`), 3 copies per loop, 1 warm-up and 5 rounds, results checked, bytes and GC per step; generated code at level 3, the runtime at level 2 unless said. Numbers are from the human's reference run (`reference.tsv`, 2026-12-01, pinned, commit d0bd179); relative only (D117). A change gets its own S06 task when it gains ≥ 10% on its kernel with disjoint min/max ranges, a gap ≥ 0.5 ns, is local and changes no contract; else a §14 item. (1) Dispatch: the `eq?` chain on `record-rtd` stays (§8.1): about 0.19 ns per failed test with predicted branches, 5–7 ns per element over the loop floor (1.42 ns) on a random stream (K = 5 and 20). `record?` chains, `data->tag` (a call) and a module eq-hashtable are slower. The numbers that follow are gross, the floor included. A fixnum tag with a tree wins at K = 20 on predictable or late-skewed streams (uniform 3.31 → 1.90 ns, skewed last 5.01 → 2.17, random skewed last 5.24 → 3.44) and loses on a uniform random one (8.41 → 12.82, +52%); a parent-rtd tree sits between. The tag field (reference, against §8.1) is as fast as a tag stored in the rtd and adds 16 bytes to every con with an odd number of fields. It is not a stop-and-ask: no variant beats the chain on every stream, and the tag field buys nothing over the rtd tag, which §8.1 allows. Coordinator's call (2026-12-01, not the human's): §8.1 confirmed; a tag in the rtd with a tree, or a K-dependent hybrid, carried to M3 (§14 item 32). Not T01c. (2) Forcing: `whnf` on a value 0.18 ns, on an evaluated thunk about 1.1 ns more. A cheap thunk built and forced costs about 5.5 ns over a direct call: 1.2 ns to allocate its 32 bytes, 4.2 ns to claim, link and update. A lazy field's `thunk?` test costs about 0.16 ns (whnf over a plain read), which a strict field saves; write-back has no measurable cost when not taken (0.24 ns over a plain whnf, overlapping ranges, under the 0.5 ns floor). (3) Thunk slot reads: unsafe accessors in the code gain 5% on thunk3 and 9.1% on thunk8 in the reference run (8.7–11% across sandbox runs), not a stable 10%, and tie codegen to the thunk layout; the level-3 runtime gains 5.5% on thunk3 and 13% on thunk8 with no codegen change but drops the runtime's checks. Carried to M3 (§14 item 33). Not T01c. (4) Eval/apply (D199 holds): an exact `apply1` or `apply2` costs about 1.4 ns over a direct call by name (the rows with a direct reference); `apply-fn` (5 args) about 9.5 ns and 80 bytes over it; a table PAP built and called about 5 ns over an exact `apply1` (32 bytes); wrapper PAPs 41–43 ns (270–350 bytes); every PAP of 5 or more args is a wrapper. Over-application: 6.41 ns (`apply2` on arity 1), 26.07 (`apply-fn` on arity 3). Carried as an idea (§14 item 35). (5) Linkage (D78 holds): two calls of a small fun per step, 6.74 ns through another module's variable, 7.13 through the own module's, 6.23 known (`letrec`), 5.65 inlined. A known call is 7.5% faster than a call through the variable (about 0.25 ns per call, ranges disjoint): small but stable, under the 10% line, so D78 stays. (In the sandbox the ranges overlapped and `known` was slower in 2 of 4 runs.) The callee also calls `prim:remInt^` out of line, the same in all variants. Inlining saves 1.1 ns per step (16%, ranges disjoint); inlining across modules is the simplifier's (interface unfoldings, M5), not a linkage change. (6) Paps of imported funs: lowering makes `let h = M.f x` a thunk whose code builds the pap (`value-app?` is false for an unknown head). As a value: 21.54 → 13.34 ns per step (38% faster, ranges disjoint, a gap of 8.20 ns), 80 → 48 bytes, the same as an own fun's pap (14.02); in `map (f x) xs` over 3 elements 80.44 → 67.56 (−16%). Local (lowering's `value-app?` and `lower-value-app` for an imported head), top kinds unchanged (D216 (2)): in S06 (T01d, done). (7) Alias CAFs: any top whose rhs is a var with no args (`inc = M.add1`), or a primop pap (`plusOne = (+#) 1#`), is a CAF, each call `whnf` + `apply1`: 3.84 ns against 1.50 calling the target (61% faster) and 2.04 with an eta lambda top (47% faster); ranges disjoint, about 2.3 ns. Calls from the same module: lowering can call the target, as `alias-target` does for local aliases, and the top stays a `caf` in the `.vbi`. Local, no contract change. Coordinator's call (2026-12-01, not the human's; the S06 detail had planned a carry): in S06 (T01e, done for bare-var aliases: a var, a type app or cast of one, an erased worker of one). Pap alias tops (`plusOne = (+#) 1#`, `p = M.f x`) are not aliases there and stay carried (coordinator's call, 2026-12-01). Calls from other modules need the top's interface kind to change, a contract change: carried to M5 (§14 item 34). (8) Not measured: unknown calls at a site that sees many funs (an indirect mispredict; the apply rows are a lower bound); a jump-table analogue (a vector of per-alt procedures); unknown calls at `-O0 -flive` (§8.5). Rejected: the tag field (against §8.1, bigger objects, no faster than the rtd tag); a module eq-hashtable or `data->tag` for dispatch (a call or a hash per `case`). |
| D222 | Spike S3, M2 part (M2/S06.T02; `spikes/s3-int64/`, its README, `reference.tsv` and `sandbox.tsv`; §8.3, §13). Method: the m2-bench harness as D221 (3 copies, 1 warm-up and 5 rounds, results checked, bytes per step; generated code at level 3, the runtime at level 2). Hand-written Core kernels: knights- and treejoin-shaped loops (`bench/a`), the same knights loop with only int ops (an upper bound), VGen's `mix64`/`rnd` and `fnvI` in `Word64#`, text-2.1.3's `measure_off_naive` 8-byte loop translated by hand (C in `text`'s `cbits`), a `Word#` knights, one loop per primop, a Mandelbrot loop in `Float#` and `Double#`. Inputs are 4096-word arrays, regular and random. Variants: today's runtime (`base`); every int primop as an explicit `#3%` fx op (`fx`, the lower bound; on the hash and SWAR loops it computes a 61-bit function, checked against its own model); one class of primops as fx at a time (the breakdown); runtime copies built in scratch with `fixnum?`-guarded bodies for `+ - *`, quot, rem and the shifts and an out-of-line slow path (`guarded`), or with Int# `+ -` that skip the wrap test on fixnum args (`nowrap`: a fixnum plus a fixnum is always in 64 bits); `Float#` ops as `Double#` ones (`noflsingle`); plain-Chez `flsingle` probes. Expected values and the slow share come from a plain-Scheme model. Numbers are from the human's reference run (`reference.tsv`, 2026-12-01, pinned, commit d0bd179); relative only (D117). The four sandbox runs are quoted where they differ. (1) Fast path: knights 1.06–1.16× `fx` (sandbox 1.11–1.25×; the `Word#` knights 1.16–1.23×), treejoin lookups 0.97–1.00× (0.99–1.03×), inserts 1.20× (1.16–1.21×), slow share 0, no bytes: below the threshold set for this task (1.25× on knights or treejoin). The knights step is mostly a `notElem` list walk; with only int ops it is 2.0–2.4× `fx`. Of that gap (15.5 ns on random tiles), `+ - *` make 9.7 ns, compares 2.1, quot/rem 2.4, loads 0.7, logic 0; a level-3 runtime saves 0.6. The `Word#` knights ratio is unstable (0.72–1.33× over six runs, the reference run's 1.16 and 1.23 included). Exact 64-bit is kept: coordinator's call (2026-12-01, not the human's), the threshold was not crossed. (2) Slow path: `mix64` 163 ns vs 1.3 `fx` (128×), 255 bytes per step; its chain 35×; `fnvI` 32–44×, 62–78 bytes; the SWAR loop 52–56×, 96–131 bytes, also on words below 2⁶⁰ (`not#` of a word is always a bignum). Slow share 0.32–0.85. Treejoin with keys over the full 64-bit range: 2.2× its fixnum-key lookups, 14 bytes per lookup (the key loads). (3) Runtime bodies. `guarded`: per op on fixnums, quot 4.7 → 3.8 ns, rem 4.4 → 3.9, shifts 3.8–11.7 → 3.1–4.7, over a 2.5 ns loop floor; `+ - *` no change. No kernel gains 10%; knights 3.5–6.7% (the rand one with disjoint ranges); the `Word#` knights is up to 9% slower, not reproducible. `nowrap`: the int-only knights −8.5 to −11%, treejoin inserts −10.5% against base and −10.7% against the score-40 control `base-score` (disjoint ranges), knights −1 to −2%, but lookups slower: +5 to +9% (lookup.rand +7.5%, disjoint); `+ -` alone −0.2 ns per op. A mixed result. Both need `cp0-score-limit` 40 for the runtime build (at 20 most of their bodies don't inline). `guarded` also needs a slow path reached through a fixed symbol: a call to a procedure of the same library stops Chez's cross-library inlining. `top-level-value` costs 7–9 ns and 16 bytes more per slow call than `#%$top-level-value`. Not adopted, and not an S06 task: the result is mixed. `nowrap` keeps Int semantics (a fixnum plus a fixnum always fits in Int#, so it gives what the wrap gives); its cost is `cp0-score-limit` 40 for the whole runtime build, which changes what else Chez inlines (`addIntC`, `addWordC`, `subIntC`, `subWordC`, `plusWord2`, `timesWord2`, `mulIntMayOflo`, `byteSwap32`, `uncheckedIShiftL`, `uncheckedIShiftL64`, `uncheckedIShiftRL`, `uncheckedIShiftRL64` inline at 40, not at 20); `whnf` and `apply` not checked) (amended by D258: this said `nowrap` changes the Int contract). Kept open for M3 as §14 item 36, `nowrap` first. (4) `Float#`: `flsingle` after each op makes the VHC Mandelbrot step 7.3 ns vs 3.7–4.0 without (1.84×, 1.98× with a level-3 runtime; sandbox 1.86–1.89×), same bytes (37 per step, flonum boxing); `Double#` 4.0. In plain Chez code: 2.93× on the same loop with unboxed flonums (a latency chain), 1.05× on a throughput-bound flvector map. Chez's `flsingle` is `cvtsd2ss` + `cvtss2sd`; rounding after every op is needed for GHC-exact results (rounding only at compares or stores changes them), and codegen can't fuse ops (§8.3). A level-3 runtime gains 6% on `Double#`, 0% on `Float#` with `flsingle` (7% without it; sandbox 7–9% and 0–4%). This crossed the threshold set for the task (1.5×), so it was put to the human with the range 1.1–3.2× (the review's probes). The human's call (2026-12-01): keep `flsingle` after every op; `Float#` stays GHC-exact; the cost is accepted. Rejected: open-coding primops in codegen (against §8.3); plain `fx` (wrong beyond 61 bits); `Float#` as a double (not GHC-exact). |
| D223 | Spike S6, M2 part (M2/S06.T03; `spikes/s6-compile/`, its README, `reference.tsv` and `sandbox.tsv`; §1.2, §2.1 H3, §9.1, §13, §14 items 38 and 39; amends D39). Method: one `vhc-backend --dump-scheme` of the 11 primitive modules, split per module; each dump compiled by m2-bench's `compile.ss` (`compile-to-port` as `write-object!`, plus `run-cp0` and `collect-trip-bytes`), one fresh process per run, 3 runs, median of CPU. Compiled against the product runtime, each dump gives the product `.so` byte for byte, so the dumps are faithful. The matrix: code level 2/3 × `cp0` off/once/default × trip 8/64 MiB (8 MiB is Chez's default). The compile, load and driver groups run round by round (run 1 of every config, then run 2, …; not the kernel and pass groups), since in the first full runs a slow spell of the machine (possibly a power or thermal limit) hit all 3 runs of one config. Also: `gen-program.ss` modules of 300/3000/30000 functions (D182's unit, one `library` form); Classes cut into pieces; Chez's own pass timing; `vhc-backend --timings` with the settings set from outside (a wrapper, no product change); `make run-check`'s programs with `cp0` off; S2 and S3 kernels compiled at each `cp0`; load of the 11. Numbers are from the human's reference run (`reference.tsv`, 2026-12-01, pinned, commit d0bd179, one full run); relative only (D117). The sandbox run (`sandbox.tsv`, merged from several runs) is quoted where it differs. (1) The Chez phase alone, level 3, defaults: 5.20 s CPU for the 11 (Classes 3.16 s, Types 1.73, Tuple 0.29, the other 8 about 11 ms or less each); Classes peaks at 479 MiB of heap. In `vhc-backend` the same phase is 5.42 s of a 9.47 s total, at 2.47 GiB RSS. Level 2 costs 1.58× (8.20 s). Chez compiles each top-level form separately, and a module's defines are top-level forms: about 2 chunks per define (Types 14,554 defines, 29,098 chunks; Classes 8,179 and 16,360). On Classes the passes after cp0 (cpnanopass, register allocation) take 56% of the time, cp0 and cptypes 12%, expand 7%, writing the fasl 7%. (2) `cp0` off: on 10 of the 11 modules the compile costs the same (Types 1.73 vs 1.73 s, Tuple 0.30 vs 0.29, the 8 small ones about 11 ms or less); Classes takes 47% more (4.65 vs 3.16 s), with more allocation and GC, mostly in the passes after cp0 (allocation 6.3 → 9.4 GiB, GC 1.02 → 2.14 s; peak 738 MiB). So the 11 take 29% more (6.70 s; 23% at trip 64). Only on one big `library` form (gen-30000) does skipping help (25%; sandbox 18–23% over two runs; once 25%, sandbox 25–27%). `cp0` once saves 3.5–3.6% on the 11 at level 3 with disjoint ranges, not reproducible in the sandbox (another run: −2%). At run time, `cp0` off makes the S2 kernels 3.12× slower (geomean; 1.9× the bytes; it includes S2's `S2Calls` baseline from before T01d/T01e) and the S3 kernels 1.78× (7.9× the bytes); once costs nothing (1.00×). Loading the 11 takes 175 vs 164 ms and keeps 86 vs 56 MiB. The `tests/run/hs` programs give their `.expected` output with `cp0` off (12 of 12): generated code does not depend on cp0 for its meaning. With `cp0` off, `vhc-backend`'s codegen and lower phases also take 67% and 13% more (no cp0 in them: likely GC timing), so the driver total with `cp0` off (10.87 vs 9.47 s) overstates the Chez part. By the rule (off if it saves ≥ 25% with disjoint ranges, once if ≥ 15% at ≤ 1.1× run time; thresholds are the coordinator's calls), `cp0` stays at every level; §1.2's `-O0` row says so. §2.1 H3's fallback "skip `cp0`" stays, with a note: no gain on the 11, 25% on one big form (sandbox 18–23%). Coordinator's call (2026-12-01, not the human's): H3 is gated at M5 and nothing about it is decided now, so the fallback is kept and this is not a stop-and-ask. S6's stop rule for this case needs both savings under 10%. It does not fire: gen-30000 saves 25% (sandbox 18%). Coordinator's call (2026-12-01, not the human's): not a stop either, since skipping cp0 is neutral on 10 modules, worse on Classes and better on one big form. (3) `collect-trip-bytes` 64 MiB in `vhc-backend`: total CPU 0.0% different (9476 vs 9474 ms; from 6.7% worse to 4.7% better over the min/max ranges, overlapping: no difference; sandbox runs: 1.8% higher, and 1.1% less in a noisy one), RSS 2.79 vs 2.47 GiB (+13%); Chez alone: the same. The rule (64 MiB if ≤ 0.97× with disjoint ranges and ≤ 5% more RSS; coordinator's call) keeps the default; §9.1 says so. (4) Scaling: over a module the cost adds up per define. Classes' defines after the first 4000, compiled alone, take 1.04× the CPU (0.89–1.27; sandbox 1.01×, 0.98–1.07) and 1.00× the allocation they add to the whole module; prefixes of 1000, 2000, 4000 and all 8,179 defines take 0.33, 0.68, 1.83 and 3.21 s (later defines are bigger in object code and cost more per pair of dump). Inside one form the cost grows faster: gen modules take 23–28× per 10× functions at `cp0` default and once (33× from 3000 to 30000 with `cp0` off); from 3000 to 30000, 28× (sandbox 27–28× in two runs, 36× with `cp0` off). S6's stop line is 15×. Coordinator's call (2026-12-01, not the human's): not a stop, since gen-program's module is one `library` form while codegen emits one chunk per define; one huge Haskell binding would be one form (§14 item 39). (5) `%rtd`: caching `make-con-rtd` by uid, or one binding per rtd, gives the same `.so` and saves at most 1% of Classes' compile (sandbox: one binding per rtd 0.9%, disjoint; nothing in the reference run: 3.5% slower, overlapping): §14 item 38. (6) H3, orientation only: GHC's Code generation per module of group B is 28 ms median, 145 ms p90, 1.15 s max (734 modules; Code generation' 53.4 s, D189); there is no common input, so no ratio. (7) T03b (driver settings) is not triggered: neither rule fires, so `vhc-backend` keeps Chez's defaults. |
| D224 | The M2 numbers (M2/S06.T04; `spikes/s6-compile/numbers.sh`, the README's "M2 numbers", `numbers-reference.tsv` and `numbers.tsv`, where the details are; §4, §14 items 10 and 22). Numbers are from the human's reference run (`numbers-reference.tsv`, 2026-12-02, pinned, commit d0bd179); relative only (D117). `numbers.tsv` is the sandbox run. Method: 3 rounds, median. Each round runs `vhc-backend compile --timings` on the 11 primitive modules in one process (as `make run-check`), then each module in its own process (`--iface-dir` = the earlier outputs; it gives the same `.so`), the load of the objects, a probe of Classes' read, and a fresh process per fasl file. No product change. (1) Phases, CPU: 8.94 s for the 11 in the reference run (Chez 5.21 s, 58%; read 2.78 s, 31%; lower 0.55 s; codegen 0.36 s; iface 30 ms), at 2.49 GiB RSS. Over four sandbox runs of this measure (D223's, three of T04) the total was 9.2–9.9 s, so the reference run is a bit under; the slowest sandbox run was 3–10% slower in every phase at a higher load, likely the machine. Classes takes 6.35 s (read 2.59, Chez 3.18), Types 2.13 s, Tuple 0.39 s, the other 8 under 15 ms each. Alone, Classes takes 2.03 GiB RSS, Types 281 MiB, Tuple 109 MiB, the small ones about 50 MiB (the process's base). (2) Sizes: `.vcore` 108.4 MiB for the 11 (Classes 99.6), `.so` 27.3 MiB (Types 13.6, Classes 11.0), `.vbi` 118 KiB. The 11 load in 153 ms in compile order and keep 30.7 MiB. (3) The read timer covers bytes, hash, decode and parse together, so a probe calls `read-core`'s four functions one by one, from outside. Classes: bytes 79 ms (3%), FNV-1a hash 416 ms (16%), UTF-8 decode 798 ms (32%), parse 1239 ms (49%). `read-core` in one call takes 2.52 s, 42% of it GC; the value is 275 MiB. The read sets Classes' memory: 2.03 GiB RSS for the module alone, against 475 MiB RSS for Chez's compile of it (D223). (4) §14 item 10's option A, priced. `fasl-write` of the read value, then `fasl-read`, gives an equal tree in the same process and in a fresh one (a walk that finds a one-char change checks it). The file is 1.2 MiB with Chez's default lz4, 70.9 MiB without; both read in the same time. A fresh `fasl-read` takes 0.46 s, 60% of it one collection; the write takes 6.3 s. The human's option A keys the cache by the `.vcore`'s hash, so a hit still reads and hashes the bytes: 0.96 s, 2.6× faster than `read-core`. With a free key (not measured) a hit is 0.46 s, 5.4×. A miss is `read-core` plus the write, 8.8 s, 3.5× a plain read. (5) Nothing is decided. The human's call (2026-11-26) was option A: no Core format change in M2, the read measured here. At M3 decide a name table or shared types, and whether to build the cache; §14 items 10 and 22 stay open until then. |
| D225 | Division by zero in §11 (M2/S07.T01; §8.3, §11, §14 item 31). Human's decision (2026-12-02, S07 Q1 = A). `quotInt#`, `remInt#`, `quotRemInt#` by zero, and the `Word#`, sized and `remAddr#` forms, raise a catchable `divide by zero` (D201); GHC traps with SIGFPE and the process dies. GHC leaves the case undefined, and `base`'s `div` and `quot` test for zero first, but it is still a difference a user can see, so §11 lists it. The behaviour is unchanged. Rejected: C, emulate GHC and kill the process (it makes a case GHC leaves undefined worse for a dev tool, and the run program `Arith` checks the raise, line `divZero`). |
| D226 | (Amended by D246: (5) GHC's rts include dir comes from `ghc-pkg field rts include-dirs`; `$(ghc --print-libdir)/rts-1.0.3/include` does not exist with 9.14.1's layout.) M3 plan (goals/m3). Human's decision (2026-12-02, M3 breakdown): the plan approved, every recommendation accepted. Eight stages. Order: S01 (§14 item 25's export fix, then the re-export) and S02 (runtime control) in parallel; then S03 (runtime primops) and S04 (backend) in parallel; then S05 to S08 in series. The spec text of S02, S03 and S04 was written in S05.T01a's commit (D234 to D239). The points the human answered one by one are D227 to D232. Item 25's fix is the human's pick after S01.T01's diagnosis; it gets its own entry in S01.T04. The other points of the breakdown are the coordinator's defaults, accepted as drafted: (1) the `&haskell-exception` payload is the Haskell `SomeException` value; the runtime's own raises build `base`'s CAFs by name (`divZeroException`, `overflowException`, `underflowException`, `nonTermination`, `blockedIndefinitelyOnMVar`, `blockedIndefinitelyOnSTM`; D234 (7) adds `nestedAtomically`, `displayException` and `$fExceptionSomeException`, nine in all), which are roots (D99), with placeholders when `base` is not loaded; panics raise `&haskell-panic`, which `catch#` does not catch; nor does it catch a Chez error. (2) Sparks, cost centres, tracing and prefetch are cheap no-ops with GHC's results; heap inspection, stack cloning, compact regions and BCOs stay Chez errors (§11). (3) `safe` and `interruptible` calls stay `unsafe` until M4 (§11). (4) A capi stub and the native library need a C compiler: `make ci` builds them only when `cc` is on PATH and prints a skip line otherwise. (5) C include dirs: the package's `include/`, `$(BOOT_DIR)/dist/<pkg>/build/include` (so C agrees with the Core's CPP values, item 26), and GHC's `rts-1.0.3/include` from `ghc --print-libdir`; M8 ships its own (§5.5). (6) The overlay (§5.3) is a mechanism with no member in M3, unless S06 finds a module an RTS function can't serve. (7) Static pointer keys are 128 bits from a hash of `unit:module:K`, not GHC's fingerprints; the floated top has no free variables (closedness: M7, D124). (8) `newAlignedPinnedByteArray#` with an alignment over 8 is a Chez error unless `base`'s path needs it (then stop-and-ask); a growing `resizeMutableByteArray#` returns a new array. (9) The roots list (D99) is in `(vhc backend roots)`; a new name is a code change with a test. (10) §14 items: 26, the runtime's constants come from the boot store's `HsBaseConfig.h` through a generated table with committed x86_64-linux defaults; 27, `boot-export.sh prune` keeps S06.T07's list; 29 and 30 close with `base` built, `trunk-check` exports at `-O1` with rules on and `tests/run/hs` keeps `-fno-enable-rewrite-rules`; 40, `vhc-run`'s printer stays for hand-written Core and `tests/run/hs`, `main` programs print through `show`; 41 carried to M6 (fingerprints). (11) `trunk-build` and `trunk-check` need the boot store, so they are not in `make ci` (like `run-check`). Text with each task. |
| D227 | (Amended by D239: `base` has capi stubs too (`System.CPUTime.Posix.ClockGetTime` and `RUsage`), so it gets a `libvhc-base.so` as well and `vhc-link` loads both; the stubs and the library are rebuilt together; by D246: a third file kind, `<out>/libvhcrts.so`, the C seed that each `libvhc-<unit>.so` needs; by D247: (2) the form is `vhc-run --main [--obj DIR]… [--native LIB]… [--trace] --core FILE.vcore [--] [ARG…]`, the human's decision of 2026-12-07; by D248: (1) is implemented, with `--` allowed before ROOT, and the `#!` names the resolved binary of the Chez that runs `vhc-link`.) Trunk tooling CLI and new file kinds (M3; §5.5, §9.1, D86, D99). Human's decision (2026-12-02, M3 breakdown). (1) `bin/vhc-link [--obj DIR]… [--native LIB]… --out EXE ROOT.vcore` writes the development executable (D86): one file with a `#!` line naming the pinned Chez, the runtime's objects, the objects of the closure from the roots (D99) in dependency order, and a trailer that loads each `--native` library and runs the program. (2) `vhc-run --main [--native LIB]… --core Main.vcore` runs a program in the launcher's process. Both are developer tools until `vhc` (M8). (3) Two new file kinds next to the `.so`: `<out>/<unit>/<Module>.capi.c`, the module's C stub for its `capi` imports (§5.5, D61), and `<out>/<unit>/libvhc-<unit>.so`, the package's native library (its C sources and the stubs). Only `ghc-internal` has one in M3. `vhc-link` takes the `--native` paths explicitly; M8's driver finds them. Text in §5.5, §9.1 and D239 (S04.T05), and in S05.T04, S05.T05 and S05.T06. Rejected: a `link` subcommand of `vhc-backend`. |
| D228 | The backend interface, version 3 (M3; §9.2, D124; amends D194 and D216 (3)). Human's decision (2026-12-02, M3 breakdown). The `.vbi` body gains the module's static entries (key → top binder; a module with any is a root, D124) and a flag that says whether the module has a capi stub (D227). A version 2 file gets the version error; the stamps recompile everything. Text in §9.2, D238 (S04.T02) and D239 (S04.T05). |
| D229 | `dataToTag#` at a type variable (M3; §7.3, §11, §14 item 28). Human's decision (2026-12-02, M3 breakdown). At a type variable, `dataToTagSmall#` and `dataToTagLarge#` lower to `data->tag` on the forced value. `tagToEnum#` at a type variable stays an internal error: GHC's typechecker rejects it, and the store has none (M3/S04.T03; the breakdown had said "the identity"). A box whose field is a fixnum gives the field, not 0 (GHC gives 0 for `dataToTag# (I# 5)`); other boxes give 0, as GHC (D240). Only `GHC.Internal.PrimopWrappers`' wrappers can reach it, so §11 has a line (added by D240). Text in §7.3 "Saturated primops" (S04.T03). |
| D230 | (Detailed by D245.) `errno` in M3 (§8.7; amends §8.7's M2 note, D115). Human's decision (2026-12-02, M3 breakdown). `errno` is virtualized from M3, not M4: every `foreign-procedure` uses Chez's `__errno` convention and the thread's cached `errno` (D115). Without it, `base`'s `EAGAIN` tests after `read` or `write` can see the `errno` left by Chez's allocator (ENOMEM) and misreport. The cost per call is measured once and noted for S11 (M4). Text in S05.T03. |
| D231 | (Amended by D234 and D235: the MVar and STM details, the C finalizers, the mask after a retry; and the M4 primops' error, per the code; bound threads corrected per the code (coordinator's call, M3/S08.T01); by D272: `MVar#` blocks from M4/S01.T04, the raise is gone.) One thread in M3 (§8.6, §11; D103, D116). Human's decision (2026-12-02, M3 breakdown; the STM log: 2026-12-02, S02.T04 question). An empty `takeMVar#` or `readMVar#`, or a full `putMVar#`, raises `BlockedIndefinitelyOnMVar` at once. A `retry#` that reaches `atomically#` rolls back and raises `BlockedIndefinitelyOnSTM`. STM keeps a small undo log for one thread: writes are in place and are undone on an exception or a retry; M4's log replaces it. `delay#`, `waitRead#` and `waitWrite#` block the process; `yield#` and `noDuplicate#` do nothing. `fork#`, `forkOn#`, `killThread#`, `newPromptTag#`, `prompt#` and `control0#` are not in the runtime, so a call is codegen's Chez error "unsupported primop OCC" (D215); bound threads are not supported, as in GHC's non-threaded RTS: `rtsSupportsBoundThreads` is 0, so `forkOS` and `runInBoundThread` fail with "RTS doesn't support multiple OS threads" (§8.7). `Weak#` finalizers are recorded and run only by `finalizeWeak#` (D116), C finalizers included (and by the poll from M4); none runs at exit. §11 lists these. Text in §8.6 and D234 (S02.T01 to T05), and in D236 (10) (S03.T07); the §11 lines. |
| D232 | Core size and S2's `lambda` (M3; §13 S2, §14 items 10 and 22; D191 (5) and (6), D224). Human's decision (2026-12-02, M3 breakdown). (1) Items 10 and 22 are decided in S06.T06, from `trunk-build`'s read cost on the three packages: keep option A (no format change, no cache) or build D224's `fasl` cache (a new file kind: a stop-and-ask there). A name table (B) and shared types (C) change the format: carried to M5. (2) S2's M3 part (D191 (6)) runs five of group A's interpreters on the trunk: `anna`, `infer`, `prolog`, `rewrite`, `veritas`. `lambda` needs `transformers`, so it goes to M5. Text in S06.T06 and S07.T01. |
| D233 | Imported unfoldings are stripped (M3/S01.T02, T03, T04; §4 Boot-package export, §6, §6.1, §10.6, §14 items 25 and 42; D41, D69, D175, D216; `plugin/src/VHC/Export/Strip.hs`, Note [Imported unfoldings]). Human's decision (2026-12-02, M3/S01.T02: option D, widened). (1) The importer's desugarer must not use the exporter's optimized unfoldings. In `typeCheckResultAction` the plugin strips, at every `HsVar` of the module's bindings, the unfolding of an imported Id: the compulsory `$dm` unfoldings and the imported vanilla unfoldings. It keeps compulsory unfoldings other than `$dm` (`unsafeCoerce#`, `coerce`, wired-in and magic ids), ids with no binding, and data-constructor workers and wrappers; the shipped keep list adds class-op selectors and `OtherCon` unfoldings (see (6) and `Strip.hs`). (2) So `$cop = $dmop @T $dfun` stays a call (as in the class's own module, D175) and a `case` on an imported CAF stays a `case`. This fixes both paths of §14 item 25 cause 1: the compulsory `$dm` unfoldings (52 references in 33 modules) and the `-O1` path through `exprIsConApp_maybe` on arity-0 imported Ids. (3) Numbers: before, 52 real leaks in 33 modules; after the re-export, 0 bad references, 11832 checked in 508 modules (`make extid-sweep`; not in `ci`); `boot-check` and `run-check` status 0. (4) Effects beyond the export: the hook now changes the `TcGblEnv` GHC desugars, so GHC's own `.o` and `.hi` of a module compiled with the plugin get less cross-module inlining, and its `-ddump-ds` differs from plain GHC's. VHC never uses the `.o`; the next package's export reads the `.hi` and strips its unfoldings anyway; a program linked with GHC against these `.o` still ran in a probe of the S01.T02 plan (not a test). The Facts golden changes (`$cshowList` and `$cshowsPrec` become `$dm` calls). No format, reader, Lint or backend change. (5) Not covered: a `case` on a nullary imported pattern synonym at `-O1` (known trigger; `dsHsConLike` has no `HsVar`) and the DFun branch of `exprIsConApp_maybe` (no known trigger). Neither is in the store. §14 item 42. (6) Coordinator's calls (2026-12-02, not the human's), made in the S01 reviews and triage: class-op selectors are kept (the T02 plan's predicate); stable `INLINE` and `INLINABLE` unfoldings are stripped (the coordinator's reading of the human's "vanilla"); `tcg_rules` is walked too, `tcg_imp_specs` and evidence are not; `OtherCon` unfoldings (`realWorld#`, `proxy#`) are kept, since the predicate needs `hasCoreUnfolding` (S01.T02 review); the pattern-synonym gap is left unfixed; the new `make extid-sweep`; `run-check`'s stamp key also holds the content of `$(BOOT_DIR)/stamps/ghc-internal` (S01.T03 review; D220 amended). (7) Rejected (T01 report §6): A, export flags (no exporter flag fixes path 1: own-module names leak even at exporter `-O0` (`$dmitems1`); it still exports GHC-optimized `$dm` bodies, changes headers and `dsImpSpecs`, and does nothing for path 2); B, re-inlining absent binders from the `.hi` in the importer (`fromJust1` has no unfolding, it is bottoming (`Tidy.hs:723-747`); it would need transitive re-inlining and a real-binder list, a new sidecar format, and keeps optimized code in the export); C, exporting the extra optimized binders (CoreTidy names them after the last plugin pass and plugins have no hook after tidy; against D41); E, resetting the `$dm` unfoldings in the exporter (fragile: the template can name binders the simplifier dropped); D for `$dm` only (leaves the `-O1` path open for `trunk-check` and user programs). §14 item 25: fixed in M3/S01, closed in M3/S08 after the sweep. |
| D234 | (Amended by D241: (7) the roots are ten, with `flushStdHandles`; by D247: (7) with `runMainIO` the roots are `program-roots` in `(vhc backend roots)`, 11 names; by D263: (10) the weak `ThreadId` is decided: dead, as GHC; by D271: (2) a Haskell exception that no frame catches in a forked thread gives the re-raise update before the thread dies; by D272: (8) `MVar#` blocks, with a queue of waiters, uid `vhc:mvar-2`.) Runtime control in M3 (M3/S02.T01–T07 and stage fixes; §8.2, §8.3, §8.6, §8.7, §9.1, §11; amends D191 (7) 5, D220 (1) and (6), D231; D57, D99, D103, D116, D226 (1); `docs/runtime.md` sections thread, control, mvar, stm, weak and stable). Coordinator's calls on the plans and reviews (2026-12-02 to 2026-12-04). (1) Handler stack: the thread's `handlers` field, a list of `handler-frame` records (handler, update-list head, mask, `call/1cc` escape), innermost first. `raise-haskell-exception` is the one funnel; no `guard` or `with-exception-handler`. The landing order is: pop, the re-raise walk, head, mask, handler. A `b_levpoly` payload is passed as is. Control exports `re-raise-update!` and `restore-mask!` for stm. M4: the landing needs `disable-interrupts`/`enable-interrupts`, and async delivery reuses it by calling the frame's escape with a `thrown` record. (2) The re-raise update (§8.2): when `catch#` catches a Haskell exception, the thunks above the frame's head get one shared code that raises the same payload again; forced again, they raise it, never `<<loop>>`. A Chez error, a panic, or a raise that no frame catches leaves them blackholed. (3) Mask: the handler runs masked as `stg_raisezh` (1 stays 1, else 2), set before the handler is forced; a saved mask of 0 comes back after the handler returns, so the call is in tail position only when the saved mask is not 0. The mask primops restore the old mask on a normal return and call `io` in tail position when it already has the new value; a raw `maskAsyncExceptions#` from 1 gives 2. Invariant: every IO action returns normally with the mask it was entered with. So the `catch#` frame's saved mask equals GHC 9.14's replay of mask frames, and every later writer (`catchSTM#`, M4's resumption) must save and restore the mask like `catch#`. `restore-mask!` is M4's one delivery point. GHC's frame-popping optimisation is not ported: a deep mask/unmask alternation in tail position grows the Chez stack (about 2 frames per iteration, heap memory, nothing else visible); a raw mask-in-mask loop is flat here and grows GHC's stack. (4) One value: `catch#`, `mask*#` and `keepAlive#` return one value (D237). (5) Panics: `stg_paniczh` and `stg_absentErrorzh` raise `&haskell-panic`, a separate condition that `catch#` never catches, as GHC's `barf`; a Chez error passes `catch#` too. This closes the panic half of §11's M2 line. (6) The tool rule: a Scheme-level escape across `catch#` frames leaves the frames, the head, the mask and the transaction. A crossed frame's escape stays live, so the next Haskell raise would resume a dead `catch#`. A tool calls `reset-haskell-state!` (no frames, head `#f`, mask 0, no transaction) before it runs more Haskell. It drops the transaction without rolling it back, so the writes of an `atomically#` that a Chez error or a panic left stay in the TVars (tools only; GHC would abort). `tests/run.ss` resets after each file. `check-error!` in `tests/harness.sls` does not, so a unit test that crosses `catch#` resets itself. (7) `base` by name: the runtime's raises use `top-level-value` of mangled names, or a placeholder symbol when `base` is not loaded. `runtime-roots` in `(vhc runtime exception)` lists the nine, the roots of S05.T06 (D99): `nonTermination` and `nestedAtomically` (`GHC.Internal.Control.Exception.Base`); `divZeroException`, `overflowException`, `underflowException`, `displayException` and `$fExceptionSomeException` (`GHC.Internal.Exception.Type`); `blockedIndefinitelyOnMVar` and `blockedIndefinitelyOnSTM` (`GHC.Internal.IO.Exception`). (8) `MVar#`: a sealed record with one mutable slot; a private marker that no Haskell value is `eq?` to means empty; payloads are stored unforced. An empty take or read, or a full put, raises `BlockedIndefinitelyOnMVar` at once, by name, before any write. A failed `tryTakeMVar#`/`tryReadMVar#` gives flag 0 and the fixnum 0. M4 adds the queue and bumps the record uid. (9) STM (D231 as amended): `TVar#` is a sealed record (uid `vhc:tvar`). The thread field `trec` is `#f` or the transaction (undo log and retry list); M4 changes what it holds, not the field. The landings are in §8.6. `atomically#`'s frame has handler `#f`: it rolls back and passes the exception on with its message. `catchSTM#` restores the retry list it saw at entry and puts the mask back through `restore-mask!` only when it differs. A retry landing with a moved update-list head is a Chez error. Differences: writes are in place, so `readTVarIO#` inside `unsafeIOToSTM` sees uncommitted writes; `unsafeIOToSTM` effects are not undone (nor are they in GHC). `catchRetry#`/`catchSTM#` outside a transaction are a Chez error, and `retry#` outside raises `BlockedIndefinitelyOnSTM`; types forbid both. Not handled: an IO `catch#` (through `unsafeIOToSTM`) inside a transaction that catches an exception from inside a nested `catchRetry#`; a later `retry#` calls that dead escape, which is undefined (`alt` runs, then a silent resume or a Chez error). GHC asserts there is no catch frame on the retry path. The mask after a retry: D235. D57 (M4): capture fails when `thread-trec` is not `#f`. (10) `Weak#` (§8.3): the key table, the cell and the guardian. `finalizeWeak#` runs the C finalizers at once, as GHC. In M3 `deRefWeak#` does no guardian drain, nothing polls and nothing runs at exit. M4: an interrupt guard around `finalizeWeak#`, `addCFinalizerToWeak#` and the poll; guard each cell against a C finalizer that raises; cache `call-c-finalizer`'s procedures by `fptr`; decide whether a weak `ThreadId` to a thread the thread guardian handed back is dead (GHC says yes). (11) `StablePtr#` and `StableName#` (§8.3). Stable-name numbers are never reused where GHC reuses table indices; `hashStableName` promises only a hash, so this is not visible. `rts:hs_free_stable_ptr` is reached by `ccall` from S05.T01b; in M8 the C `hs_free_stable_ptr` forwards to it. M4: `disable-interrupts` around make, free, growth and the name lookup-then-insert. M12: a mutex on the free list and the names table. (12) `vhc-run`: an uncaught Haskell exception gets the re-raise update (`re-raise-update!` with stop `#f`) before `reset-haskell-state!`, so a later NAME that shares the thunk raises the same exception. It prints `*** exception: MSG`. MSG is `displayException`'s text (the selector applied to `$fExceptionSomeException`) when the payload is not a symbol and both names are bound; otherwise, or when displaying raises, it is the condition's message. A newline prints as `\n`, and the text is capped at 10000 chars. A `&haskell-panic` prints `*** panic: MSG`. Either sets status 1, and the next NAMEs still run. NAMEs are not wrapped in `catch#`, whose handler would lose the message. GHC's default handler prints `displayExceptionWithInfo`. (13) Tests: `tests/run/core/control/` runs thread, weak, `keepAlive#` at an unboxed tuple, stable, and mask with `MVar#` and STM through lowering and codegen; its output was checked against GHC 9.14.1 at `-O0`. `(tests rt-util)` holds the shared rt- helpers. `tests/core-src.sls` has the prim decls of `MVar#`, `ThreadId#`, `Weak#` and `StablePtr#`, and `Tuple3#`/`Tuple4#`. (14) The §11 lines of D231 and of (8) to (11). |
| D235 | The mask after a retry (M3/S02.T04b; §8.6, §11; D234 (3), (9); Note [STM frames] in `(vhc runtime stm)`). Human's decision (2026-12-02, S02 hand-off): keep VHC's behaviour. A retry that lands in `catchRetry#` or `atomically#` restores the mask saved when that primop was entered, as D234 (3)'s invariant asks. GHC 9.14.1's `findRetryFrameHelper` skips mask frames without applying them. So in GHC a `retry#` from inside `mask_` (through `unsafeIOToSTM`) leaves the thread masked, even after `atomically` returns; in VHC it is unmasked again. Only reachable through `unsafeIOToSTM`. A §11 line. Rejected: GHC's behaviour, which would break the invariant that the `catch#` landing and M4's delivery rely on. |
| D236 | (Amended by D240: (1) the eight `ccall` entries are reached through the `rts:` dispatch; (9) the allocation limit calls set and clear the thread's `alloc-limit?` field, and nothing enforces it; by D243: (11) the §11 list gains `installHandler` having no effect before M4; by D244: (9) `spt-insert!` in `(vhc runtime spt)` makes the index; by D245: (10) `wait-fd` reads the `errno` cache, not `__errno_location`, and restores the caller's `errno`; by D265: (9) the allocation limit is enforced from M4.) Runtime primops (M3/S03.T01–T07 and stage fixes; §8.2, §8.3, §8.6, §8.7, §8.8, §11; amends D109; D28, D58, D201, D215, D225, D226 (8), D231; Note [Interrupt windows] in `(vhc runtime primops-bytearray)`, `docs/runtime.md`). Coordinator's calls on the plans and reviews; the human's decisions in (6) and (7). (1) 711 of the 735 table primops have a `prim:` export: `primops-int` 135, `primops-narrow` 120, `primops-float` 87, `primops-addr` 120, `primops-bytearray` 127, `primops-array` 31, `primops-misc` 33, thread 14, control 7, mvar 8, mutvar 7, stm 8, weak 7, stable 7. The other 24 (`docs/runtime.md` "Not in the runtime"; `primops-contract.ss` checks the list, and only `prim:` names): `fork#`, `forkOn#`, `killThread#`, `newPromptTag#`, `prompt#`, `control0#` (M4); `shrinkSmallMutableArray#` (M5, (7)); `mkApUpd0#`, `newBCO#`, `unpackClosure#`, `closureSize#`, `getApStackVal#` and the 11 `compact*#` (left out, §11); `tagToEnum#` (lowered away). Codegen's stub covers them (D215). There are 13 `rts:` entries. Five are reached by primcall: the two panics, `reallyUnsafePtrEqualityUpToTag`, `stg_getThreadAllocationCounterzh` and `stg_getOtherThreadAllocationCounterzh`. The other eight are `ccall` targets, which S05.T01b's `rts:` dispatch reaches: `rintDouble`, `rintFloat`, `__int_encodeDouble`, `__word_encodeDouble` (C types `double(double)`, `float(float)`, `double(I_, I_)`, `double(W_, I_)`), `eq_thread`, `cmp_thread`, `rts_getThreadId` and `hs_free_stable_ptr`. (2) Interrupt windows, one rule (amends D109's tier 2): a single Chez CAS (`box-cas!`, `vector-cas!`) needs no window. A read followed by a write, or taking and using the address of an unpinned object, runs between `disable-interrupts` and `enable-interrupts`, never `with-interrupts-disabled` (a `dynamic-wind`). Nothing in a window may raise, so every check and every lazy lookup runs before it (`wait-fd` warms up `poll` with no fds and a zero timeout). The args are assumed canonical. (3) Atomics: `casArray#` and `casSmallArray#` use `vector-cas!` with no window. `MutVar#`'s read-modify-write ops are `box-cas!` loops with no window, also under M4 (an exception to D109's tier 2). The 29 atomic ops on `MutableByteArray#` (13) and `Addr#` (16) read or write one element; the read-modify-write ones (cas of every width, exchange, fetch) each run in a window. At level 2 the 16 and 32-bit bytevector refs and `foreign-ref`/`foreign-set!` are library calls, and an event check can come after the first read; a race test writes the cell from a timer interrupt. Array atomics check the index at every build level. `Addr#` atomics take an unchecked address that must be aligned to the width. Cas, exchange and fetch give the old value, and a failed cas writes nothing. Add and sub wrap to 64 bits; nand stores `~(old & v)`. A cas compares with `eq?`; a failure while the slot still holds `old` is spurious and retried. No memory ordering until M12. (4) Where GHC is undefined: §8.3's table. Carries and `timesInt2#`'s `needed` are exactly 0 or 1, and `timesInt2#` returns (needed, hi, lo) with lo signed. The N-bit bit ops, and both args of `pdep`/`pext`, read only the low N bits. The carry and double-word ops are calls: they are over cp0's score limit (D222). (5) `Float#` transcendentals and `powerFloat#` round the libm double result once, up to 1 ulp from GHC. The oracle accepts 1 ulp for these 17 ops, at most 5 lines (1 with glibc 2.42). A binary32 signalling NaN turns quiet when it becomes a flonum: `castWord32ToFloat#`/`castFloatToWord32#` and `writeFloatArray#` give 7fc00001 for 7f800001, where GHC gives the bits back. (6) Human's decision (2026-12-04, S03.T04 question, option A): the Chez-layout code goes in `(vhc runtime prims)`: `pinned-bytevector?`, and `bytevector-shrink!`, whose shrink to 0 writes the bytevector header, checked at load (§8.8). Pinned arrays are 8-byte aligned (GHC: 16), because Chez's immobile data is 8 mod 16. `newAlignedPinnedByteArray#` with an alignment above 8 is a Chez error (D226 (8): `base` never asks for more than 8). A §11 line. (7) Human's decision (2026-12-07, S03.T05a question): `shrinkSmallMutableArray#` stays unexported in M3 (D215's stub). Chez can't shorten a vector, only `resizeSmallMutableArray#` calls it, and nothing in `base` uses that. Revisit in M5 for group B. Fresh empty arrays share Chez's `#()`. A §11 line. (8) `MutVar#` (§8.3): the runtime-made thunks of `atomicModifyMutVar2#` (`make-thunk1`, `make-thunk2`) follow §8.2's code-procedure contract, so they re-raise. `sel_0` on a constructor record with no stored field is not caught (it reads an unchecked slot; `base` never does it). Anything else that is neither a record nor a pair is a Chez error, and a later force of `y` says `<<loop>>`. GHC takes the first pointer field, which is the same for every shape the primop allows. `y` is a plain thunk, so it keeps all of `z` alive until forced: at most one result per `MutVar#`. M5's selector thunks should cover it. (9) `primops-misc` and the counters: the stubs by policy (§8.3); no spark pool, and nothing is forced. Allocation counter: "allocated so far" is `(+ (bytes-allocated) (bytes-deallocated))`. The counter counts down. On the running thread, set stores `c` plus the allocated bytes, and get gives the field minus them, wrapped to Int64; "Other" on the running thread is the self version, and on another thread the raw field. The main thread's field is seeded at load. No limit: `AllocationLimitExceeded` is never raised (`rts_enableThreadAllocationLimit` and `rts_disableThreadAllocationLimit` are S05.T01b's). M4 re-bases the counter on each switch. `addrToAny#` is `deRefStablePtr#`, so `hs_spt_lookup` must return a stable-pointer index (S05.T02 makes one per entry at `spt-insert!`). `anyToAddr#` is `makeStablePtr#`: each call takes a slot that nothing frees, the object stays alive, and the same object gives a new `Addr#` each call. (10) `delay# us` sleeps with Chez's `sleep` to a deadline on the monotonic clock, and sleeps again after an early wake-up; zero or less returns at once. `waitRead#`/`waitWrite#` call libc `poll` on one `pollfd` (POLLIN 1, POLLOUT 4) with no timeout, and return on any result: ready, hang-up, or `POLLNVAL`. A negative fd raises a Chez error before `poll`. A result of −1 is retried only on `EINTR`; `poll` and the read of the real `errno` (`__errno_location`) run in one window (S05.T03 virtualizes `errno`). Differences: a bad fd or another `poll` error returns, where GHC raises `blockedOnBadFD` or exits. All three block the process (D231). (11) §11: the lines of (6) and (7) now. In §11 too: the `Float#` 1 ulp and the sNaN; `isByteArrayWeaklyPinned#`; `resizeMutableByteArray#` always moving when it grows; out-of-range array and atomic accesses as Chez errors; `sel_0`; the `anyToAddr#` leak; the waits on a bad fd; no allocation limit; `installHandler` having no effect before M4 (D243 (4)). |
| D237 | One-value results of continuation-style primops (M3/S04.T01; §7.3, §8.3, §11; D234 (4); Note [One-value results] in `(vhc backend primops)`, Note [Primops] in `(vhc backend lower)`). Coordinator's calls (2026-12-04, S04 re-detail and review). (1) The result of `catch#`, `maskAsyncExceptions#`, `maskUninterruptible#`, `unmaskAsyncExceptions#`, `atomically#`, `catchRetry#`, `catchSTM#`, `keepAlive#`, `annotateStack#` and `control0#` (`one-value-occs`) is one value, as GHC (primops.txt.pp "RuntimeRep polymorphism in continuation-style primops", #21868). Zero-width leaves don't count. (2) Lowering reads the result rep from the primop's TYPE and the type args. More than one non-zero leaf is the diag "unsupported in M2: OCC with a result of more than one value (#21868)", exit 1. A rep with an unknown part passes, even in a tuple with two known leaves; the IR lint checks a let-values that binds it (IR-P7). A tail position is not checked. (3) `raise#`, `raiseIO#`, `raiseDivZero#`, `raiseOverflow#` and `raiseUnderflow#` are exempt: they never return. (4) VHC is stricter than GHC, which calls the shape unsupported but compiles it (at `-O0` it may even run). A let-values of a call to a rep-polymorphic wrapper of such a primop at two values is not caught: it is undefined, as in GHC. §11 line. (5) This replaces the M3 plan's "must pass every value through" (§7.3). |
| D238 | (Amended by D244: (9) the runtime table is done, `(vhc runtime spt)`.) Static forms, backend half (M3/S04.T02a, T02b, T02c; §7.3, §9.1, §9.2; details D124 and D228; amends D194 (7); Note [Static forms] and Note [Closed local lets] in `(vhc backend statics)`, Note [Static entries] in `vhc/chr/iface.chr`). Coordinator's calls on the plans and reviews (2026-12-04). (1) `float-statics` (§7.3) runs before anything else reads the module, at every level. The top is the `StaticPtr` value itself, a caf. (2) tvs, K and the extids as in §7.3. The module then needs `GHC.Internal.CString`; when that is given in the same run and not compiled yet, its Core-only interface serves it (D217). (3) LETS: closed local lets are copied, not moved, as GHC accepts a variable let-bound to something closed (GHC-88431). A strict let is copied as its case, so forcing the top (a lookup by key forces it without passing the site) evaluates `rhs` first. Strict pattern bindings are a lazy let plus a case and need nothing more. (4) Internal errors (exit 2), as in §7.3. (5) Key: FNV-1a 128 (`fnv1a-128` in `(vhc backend iface)`: prime 2⁸⁸ + 0x13b, the standard offset basis) of the UTF-8 of `UNIT:MODULE:K`. K1 is the high 64 bits and K2 the low 64 bits. It is not GHC's MD5 fingerprint: Chez has no MD5, and the table needs distinct keys, not well-spread ones. Keys of one module differ only in K, so they differ in few bits; no collision follows. Amends D194 (7): this hash is 128-bit, computed on exact integers (the input is short). (6) The `.vbi` (version 3, D228) has one static entry `(K1, K2, "$static:K")` per top, in K order, from the tops' occs in both the IR and the Core-only interface; the Core-only check compares them. (7) Codegen: one `(spt-insert! K1 K2 U:M.$static:K)` per entry, in K order, after the con patches, only when the runtime exports `spt-insert!` (D215's rule); the codegen load test hides the runtime's `spt-insert!`. The S05.T02 contract: `k1` and `k2` are exact integers in [0, 2⁶⁴); the value is an unevaluated CAF thunk whose WHNF is the `StaticPtr` record; `hs_spt_lookup addr` reads k1 at `addr+0` and k2 at `addr+8` (native-endian u64) and returns a stable-pointer index (`addrToAny#`, D236 (9)) or null; `hs_spt_keys keys n` fills up to n pointers to 16-byte key blocks that stay valid after the call; `hs_spt_key_count` counts the entries. (8) Differences from GHC: FNV-1a, not MD5; K in discovery order, not FloatOut's; the table value is a CAF thunk, not a static con; every type binder in scope is abstracted, not only the free ones; closed lets are copied, not moved; a free variable is an internal error (closedness: M7, D124). §11 lines. (9) Not yet: the runtime table (S05.T02) and the `vhc-link` roots (S05.T06). In the store, `makeStatic` appears only in `GHC.Internal.StaticPtr.Internal`, and `GHC.Internal.StaticPtr` waits for label literals (S05.T01c). |
| D239 | capi stubs (M3/S04.T05; §5.5, §7.3, §8.7, §9.1, §9.2, §14 item 19; details D61, D169, D227 (3) and D228; amends D227; Note [capi calls] in `(vhc backend lower)`, Note [capi stubs] in `(vhc backend capi)`, Note [capi names] in `(vhc backend names)`). Coordinator's calls on the plan and review (2026-12-04). (1) A static capi call lowers to a ccall of `vhc_capi_<zU>_<zM>_<K>` with the same reps and safety. zU and zM are GHC's z-encoding of the unit and the module, without the tuple case and the leading-digit escape. The encoding has no `_`, so the name is injective and unique across units. The C prefix `vhc_capi_` is reserved. (2) There is one entry per distinct (label, header, function or value, C arg reps, C result rep); K counts from 0 in lowering order. The entries are the IR module's `capis`. A dynamic capi call, a header that can't go in `#include "…"`, and a label that is not an ASCII C identifier are diags (GHC's `isCLabelString` also takes unicode letters, `.` and `@`). A capi value with args, a lifted arg, or a lifted, unlifted or two-part result is an internal error. IR lint: IR-P8 and IR-M1 (§7.3). (3) `vhc-backend compile` writes `<out>/<unit>/<Module>.capi.c` next to the `.so`, through a `.tmp` and a rename. Unchanged bytes are not written again, so the mtime stays. A module with no capi call gets no stub, and a stale one is deleted. A failed module gets none of its files. The backend never runs cc. (4) The text is a comment, `#define _GNU_SOURCE 1` inside `#ifndef _GNU_SOURCE`, `#include <stdint.h>`, one `#include "H"` per distinct header in K order, then the wrappers. C types are the `<stdint.h>` ones that `foreign-call` passes. A function is called with `a1 … an`, and a value is read. The result is cast to its type; the args are not cast. A void result is a statement. No `HsFFI.h`, so no GHC include dir is needed unless a header asks for one. (5) The `.vbi` capi flag (D228) is `#t` when the IR has an entry. The Core-only interface says `#f` and the flag is not compared: nothing reads it at compile time, and lowering may drop dead code. (6) Until the library with the stubs is loaded, the module loads, and the first call raises Chez's `foreign-call: unresolved foreign symbol vhc_capi_…`, which is not a Haskell exception. The stubs go through `foreign-call`, so `errno` virtualization (D230) applies to them too. (7) The stubs and `libvhc-<unit>.so` are rebuilt together: K has no hash, so a stale library calls the wrong wrapper with no error. S06's build keys the library on every `.capi.c` of the unit. (8) `base` has capi calls too, in `System.CPUTime.Posix.ClockGetTime` and `System.CPUTime.Posix.RUsage` (4 entries). So S05.T04 builds `libvhc-base.so` as well, and `vhc-link` loads both (amends D227 (3), "only `ghc-internal`"). If D169's "a capi call no import owns" rule is ever relaxed, any unit (Main too) can get stubs: then build them for every unit whose `.vbi` has the capi flag. (9) Differences from GHC: one wrapper per distinct entry, not per import, with another name; stdint types, not CTYPE names, and result casts; this prelude instead of `Rts.h`; only the import's header, no CTYPE headers; safety ignored until M4. §11 lines. |
| D240 | (Amended by D241: (2) the entry count grows to 42; by D242: (2) 44, two of them data, and `libdwPoolRelease`, `backtraceFree` have no C address; by D245: ffi gains `__hscore_get_errno` and `__hscore_set_errno`, 71 `rts:` entries in the umbrella in all; by D265: (3) the limit is enforced from M4.) The `rts:` dispatch and the first RTS functions (M3/S05.T01b1; §7.3, §8.1, §8.7, §8.8, §11; amends D229 and D236 (1) and (9); Note [RTS dispatch] in `(vhc runtime ffi)`, `docs/runtime.md` "(vhc runtime rts)"). Coordinator's calls on the plan (2026-12-07). (1) Dispatch: at its first call, a `foreign-call` of label L looks up `rts:L` by name in `(vhc runtime)` (`environment`, made once and cached; `top-level-bound?`, `top-level-value`). If it is there, the call site keeps it and C is never touched: no `foreign-entry?`, `load-shared-object` or `eval`, so it works under petite. Otherwise the C path is unchanged. Codegen is unchanged. The umbrella is the one list, since `rts:` entries live in several libraries and ffi can't import them (they import ffi). The lookup is at the first call, not at bind time, so D116 holds and nothing asks for the umbrella while the runtime loads. The rep list is checked when `foreign-call` is called, as for C; the arg values go to the entry as they are, unchecked, and an `unlifted` arg is the Scheme object itself. If `(vhc runtime)` can't be loaded, the lookup remembers it and every call goes to C, so libc calls work without the umbrella. An entry returns one value: an integer in range for the result rep (not checked), or `(void)`. If `rts:L` is not a procedure of the ccall's arg count, the first call raises the Chez error "rts:L does not take N args" (a link failure). `rts:L` wins over a C function L, so an `rts:` export is never named after a libc function; `rt-ffi.ss` checks that none names a C symbol of the process. D236 (1)'s eight `ccall` entries are now reached. Rejected: a registry filled by each library at load (work at load, and Chez invokes libraries lazily); choosing at codegen time (a stale library would keep the C path); ffi importing the entry libraries (a cycle). (2) `(vhc runtime rts)` has 34 entries, with GHC's non-threaded RTS values: `rtsSupportsBoundThreads`, `rts_isThreaded`, `getRTSStatsEnabled` 0; `getNumberOfProcessors` 1; `rts_setMainThread` keeps the Weak#; `setAllocLimitKill` keeps its two flags (a non-libc RTS ccall of `base` that the task did not list); `forkOS_createThread` -1 (the task said "error"); `getMonotonicNSec` from Chez's monotonic clock; `performGC` `(collect 0)`, `performMajorGC` and `performBlockingMajorGC` a full collection; `getRTSStats` writes 376 zero bytes (`sizeof(RTSStats)`); the five `getOrSet*Store` slots (the first non-0 writer wins, as `rts/Globals.c`); the three IO manager fd setters keep the fd; the profiler and eventlog no-ops (7); `lookupIPE` 0; `libdwGetBacktrace` and `libdwPoolTake` 0, `libdwLookupLocation` 1, `libdwPoolClear`, `libdwPoolRelease` and `backtraceFree` no-ops, as GHC without libdw. (3) thread has an `alloc-limit?` field and `rts_enableThreadAllocationLimit`/`rts_disableThreadAllocationLimit`, which set and clear it. Nothing enforces a limit (D236 (9), §11). (4) `data->tag` gives 0 for any value that is not a fixnum, `'()`, a pair or a record with a tag table: a box's payload (flonum, bignum, bytevector, runtime record…), as GHC for a one-constructor type. A constructor record with no table and a procedure stay internal errors. A constructor record is told by its rtd's uid, which has a `%` (`RTD%HASH`, D194 (5) as amended by D195); the runtime's record types have `vhc:NAME` uids, with no `%`. The uid works on an rtd that comes from a compiled module's `.so` as a fasl constant, where no `make-con-rtd` ran. (5) The portable `record-cas!/unchecked` finds the field's accessor and mutator before the window (an immutable field raises with interrupts on), then compares and sets with interrupts off (D236 (2)). |
| D241 | (Amended by D242: (1) 44 entries in all, `RtsFlags` and `enabled_capabilities` being data; by D243: (4) the signal numbers, `SIG_UNBLOCK` and the `sigset_t` size now come from `(vhc runtime platform)`; by D247: (4) `hs-main` ends a program through these entries, and `error-belch!` is exported; by D254: (2) `hs-main` builds the two images at start with `split-program-arguments!`, the prog image without the `+RTS` blocks; (4) the shutdown entries write the `-s` report around their flush.) The process entries of `(vhc runtime rts)` (M3/S05.T01b2; §9.1; amends D234 (7) and D240 (2); `docs/runtime.md` "(vhc runtime rts)"). Coordinator's calls on the plan (2026-12-07). (1) Eight more entries, 42 in all: `getProgArgv`, `setProgArgv`, `getFullProgArgv`, `reportStackOverflow`, `reportHeapOverflow`, `setNumCapabilities`, `shutdownHaskellAndExit`, `shutdownHaskellAndSignal`. Plus four exports that are not entries: `set-program-arguments!` and `flush-std-handles!` for S05.T05, and `cmdline->argv` and `reset-argv-for-tests!` for the tests. (2) argv: two images of pinned C strings and a pinned table with a final NULL, built at the first use. `getProgArgv` and `getFullProgArgv` skip a NULL pointer, as GHC. `setProgArgv` reads its strings before it replaces the prog image (they may be in it); the full image never changes. The default args are the raw bytes of `/proc/self/cmdline`, its last `(length (command-line))` entries, when each one decodes as UTF-8 (bad bytes as U+FFFD, as Chez) to the matching `(command-line)` string; so `base` decodes the bytes itself, as with GHC, and no §11 line is needed. Precondition: `(command-line)` comes from `scheme --script EXE args` or `--program` (EXE and the args), the only places Chez sets it from the real argv; a standalone `main` (§9.1) must set it or call `set-program-arguments!`. If `/proc` can't be read, has fewer entries or an entry differs (the REPL's `("")`, a parameterized `command-line`), `(command-line)` as UTF-8 (Chez has decoded it, so bytes that are not UTF-8 are lost there). `set-program-arguments!` (UTF-8) works only before the first use and raises after. No `+RTS` stripping: one source, two images (§8.9 is not implemented in M3). The program name is the basename of argv[0] of the prog image, as GHC's `setProgName`. (3) Messages: a helper writes `<prog>: <msg>` and a newline to fd 2 with `write(2)`, as GHC's `errorBelch`. `reportHeapOverflow` writes `Out of memory\n` (so an empty line follows), GHC's text with no `-M`. `reportStackOverflow` writes GHC's hook text for `-rtsopts=some` with size 0: M3 has no stack size and never raises `StackOverflow`, so only a user `throw` gets there. `setNumCapabilities` with any n but 1 writes GHC's non-threaded message (`setNumCapabilities: not supported in the non-threaded RTS`), not silence (the task said "ignored"). (4) Exit: exception's `flush-std-handles-name` is `ghc-internal:GHC.Internal.TopHandler.flushStdHandles`, and `runtime-roots` lists ten names (amends D234 (7)), so S05.T06's closure keeps `TopHandler`. `flush-std-handles!` looks it up by name, does nothing when it is not bound, and runs it under the tool form of `catch#` with a handler that drops the exception: one from the flush lands in this frame, not in `topHandler`'s `catch#` under it, as GHC ignores `rts_evalIO`'s result in `hs_exit`. A Chez error or a panic goes through. `shutdownHaskellAndExit code fast` flushes unless `fast`, then `(exit code)`. `shutdownHaskellAndSignal sig fast` flushes unless `fast`, then follows GHC's `exitBySignal`: a signal that stops or continues the process (SIGSTOP, SIGTSTP, SIGTTIN, SIGTTOU, SIGCONT) gives exit 255; any other gets its default action (`signal`), is unblocked (`sigprocmask`) and sent with `kill`, then exit 255 if the process is still alive. Chez's console output port is flushed before `kill`, which skips Chez's own exit. The signal numbers, `SIG_UNBLOCK` and the `sigset_t` size are x86_64 Linux values in rts.sls until S05.T02's item 26 table replaces them. |
| D242 | Label literals (M3/S05.T01c; §7.3, §8.7, §9.1, §11; amends D240 (2) and D241 (1); Note [Label atoms] in `(vhc backend rep)`, Note [Label defines] in `(vhc backend codegen)`, Note [Labels] in `vhc/chr/ir.chr`, Note [Label literals] in `(vhc runtime ffi)`, `docs/runtime.md`). Coordinator's calls on the plan (2026-12-07). Human's decisions (2026-12-07, S05.T01c questions), both as recommended: `RtsFlags` is zero-filled, with a §11 clause (3); `&L` of a Scheme-only `rts:` function raises "rts:L has no C address", with a §11 line (2). (1) A label `(lit (label "S" FOD))` is an IR `lit` atom of rep addr; the §7.3 grammar does not change. It is never a static atom (`static-lit?`): a top that holds one (`finalizerFree = FunPtr &free`) is a caf, so the Core-only and IR interfaces agree. IR-G3 is now "string lit" only; IR-G4 "label lit in a top con or pap": a con top is built at load; a pap is kept out too, for one simple rule. Codegen binds `(define U:M.%lK (foreign-label "S" 'data\|'function))` per distinct (S, FOD), K from 0 in first-use order (tops in module order, IR field order in a top, as D215 (4)), after the `%fK` defines; each use is the call `(U:M.%lK)`. An fwrapper label stays "unsupported in M2". (2) `foreign-label` checks its args and returns a procedure; nothing is looked up at load. At the first call: `rts:S` in `(vhc runtime)` that is a pinned bytevector, for `'data`, gives its address; any other `rts:S` raises "rts:S has no C address" (`rts:S` wins over C for a ccall, D240, so `&S` must not give another C `S`; a Scheme procedure has no C address; §11 line); else `foreign-entry` after `(load-shared-object #f)` once; else the Chez error "unresolved foreign symbol S" (D116). A found address is kept, a failure is not. `rts-value` is factored out of `rts-entry`. In the store, `&backtraceFree` and `&libdwPoolRelease` are reached only after a non-NULL `libdwGetBacktrace` or `libdwPoolTake`, which return 0. (3) Data entries in `(vhc runtime rts)`, pinned bytevectors kept by their library variable: `rts:RtsFlags`, 504 zero bytes (`sizeof(RTS_FLAGS)` on x86_64: GcFlags 192, ConcFlags 16, MiscFlags 40, DebugFlags 24, CcFlags 24, ProfFlags 96, TraceFlags 48, TickyFlags 16, ParFlags 40, HpcFlags 8; the store's Core reads every part, offsets 0 to 503; checked with cc against GHC 9.14.1's headers); and `rts:enabled_capabilities`, a `uint32_t` 1 (4 bytes, as GHC). Zero is valid for every `RTS_FLAGS` field, and `TraceFlags.user` 0 is GHC's default, but `getRTSFlags` differs from GHC's defaults (§11). The size is fixed for GHC 9.14.1 on x86_64 (rts/include/rts/Flags.h): it changes only with the pinned GHC, and a GHC upgrade checks it again. 44 entries in all (amends D240 (2) and D241 (1)). (4) Load order: nothing is resolved at load and label tops are cafs, so a label is first read when Haskell code runs, after `vhc-link`'s trailer (D227 (1)) has loaded the `--native` libraries; a test loads a module before the `.so` that has its symbol. Lowering may speculate a label use earlier than GHC; only a missing symbol shows it, which GHC would refuse at link time. Rejected: resolving at load with 0 for a missing symbol (a later peek or finalizer segfaults); raising at load (breaks D116); an "unresolved" non-integer value (wrong errors by accident, and a label resolved before a `--native` library loads stays unresolved); a new IR prim op or a `$label:K` caf top (changes the grammar or the interface); a labels table in the IR module (codegen collects them, as ccall signatures); an inline lookup at each use (a name lookup per use); a `foreign-callable` for an `rts:` procedure label (no C signature, and the code object locked for good). |
| D243 | (Amended by D247: (2) `hs-main` calls `install-default-signal-handlers!` at start; the platform table gains `lc-ctype`.) RTS functions 2: signals, file locks, arenas, `freeHaskellFunctionPtr`, and the platform table (M3/S05.T02a; §8.7, §14 item 26; amends D236 (11) and D241 (4); `docs/runtime.md` "(vhc runtime rts)" and "(vhc runtime platform)"). Coordinator's calls on the plan (2026-12-07). (1) Seven entries in `(vhc runtime rts)`, 51 in all: `stg_sig_install`, `lockFile`, `unlockFile`, `newArena`, `arenaAlloc`, `arenaFree`, `freeHaskellFunctionPtr`. Plus exports that are not entries: `install-default-signal-handlers!` for S05.T05, and `reset-signals-for-tests!` and `reset-locks-for-tests!` for the tests. (2) `install-default-signal-handlers!` is the SIGPIPE part of GHC's `initDefaultHandlers`: `register-signal-handler` with a handler that does nothing. Chez already sets SIGPIPE to `SIG_IGN` at boot, but `SIG_IGN` is kept across `exec` and a handler is not, so with the handler a program's children get the default back, as GHC's (#1619). It is not run at load (no work at load; it would touch the tools and the test process): `vhc-run --main` calls it at program start, as `hs_init`. Calling it twice is fine. M4 adds SIGINT. No §11 line. (3) `(vhc runtime platform)` is the item 26 table: `const-sigint`, `const-eintr`, `stg-sig-dfl`/`-ign`/`-err`/`-han`/`-rst`, `sigpipe`, `sigkill`, `sigstop`, `sigtstp`, `sigttin`, `sigttou`, `sigcont`, `sig-dfl`, `sig-unblock`, `sizeof-sigset`, `pollin`, `pollout`. `tools/rts-platform.sh BOOT_DIR FILE` writes it to `build/gen/vhc/runtime/platform.sls` in `make build` (and `build/portable/gen` in the portable pass), only when its text changes. The `CONST_*` values come from `$(BOOT_DIR)/dist/ghc-internal/build/include/HsBaseConfig.h` when it is there (a missing name is an error; CRLF and spaces around `#` are fine), else from the script's fallback values (x86_64-linux). The C-header values and `STG_SIG_*` are always fixed in the script: `make build` must not need `cc`, and `$(BOOT_DIR)/src` may not hold GHC's tree (`VHC_GHC_SRC`). `tests/unit/rts-platform.ss` checks them against the C headers (with `cc`), the installed GHC's `rts/Signals.h` and the store's `HsBaseConfig.h` (`VHC_BOOT_DIR`, now in the tests' environment). The generated file is not in git: the runtime must agree with the store it runs. A FILE outside build/ or with `..` is refused. rts.sls and primops-misc import it and drop their own values (amends D241 (4)); the fixed GHC 9.14.1 sizes (`RTS_FLAGS` 504, `RTSStats` 376) stay in rts.sls (D242 (3)). (4) `stg_sig_install sig spi mask` keeps an action per signal (`STG_SIG_DFL` when unset, as GHC's `more_handlers`) and returns the old one. A sig that libc's `sigaddset` refuses (below 1, over 64, glibc's 32 and 33) gives `STG_SIG_ERR`, GHC's own check; so do SIGKILL and SIGSTOP, where GHC's `sigaction` fails; then a bad spi is a `&haskell-panic` (GHC `barf`s), and nothing is recorded. `mask` is ignored. Nothing is delivered and no OS disposition changes until M4, so `installHandler` has no effect yet: a milestone gap, a §11 line (amends D236 (11)). `base`'s one call is `runMainIO`'s `stg_sig_install SIGINT STG_SIG_RST NULL`. (5) Arenas, as rts/Arena.c: the handle (GHC's `Arena*`) is a number from a counter, non-zero and never given twice (`base` only passes it back); a table maps it to its blocks, `next` and `lim`. `newArena` takes one block. A block is a `foreign-alloc` of n * 4096 bytes (`BLOCK_SIZE`). `arenaAlloc` rounds the size up to 8 (`MIN_ALIGN`) and uses the current block if `free + size < lim` (GHC's strict test), else a new block of enough 4096s, at least one, wasting the old tail. The memory is not zeroed. `arenaFree` frees every block and drops the entry. An unknown or freed handle is always a Chez error (GHC: undefined), as is a failed `foreign-alloc`. (6) File locks, as rts/FileLock.c: one table from (dev . ino) to a lock with a count (readers above 0, -1 a writer), one from the id to its locks, newest first: GHC's hash table keeps a duplicate key and finds the newest first. `lockFile` returns 0 or -1 (a writer, or anyone while a writer holds it, is refused); `unlockFile` drops the id's newest lock and returns 0, or 1 when the id has none (normal: `base` calls it on every close). `for-writing` is a C int: non-zero is a writer. (7) `freeHaskellFunctionPtr` is always a Chez error naming M4: there are no `"wrapper"` imports before it, and `base` never calls it. (8) The tables are top-level, as stable's: M3 has one thread, so no window; M4 adds one, M12 a lock. |
| D244 | The static pointer table, runtime half (M3/S05.T02b; §7.3; amends D236 (9) and D238 (9); Note [Static pointer table] in `(vhc runtime spt)`, `docs/runtime.md` "(vhc runtime spt)"). Coordinator's calls on the plan (2026-12-07). (1) `(vhc runtime spt)`, an umbrella part, exports `spt-insert!` (so codegen now emits the inserts, D238 (7)), the entries `hs_spt_lookup`, `hs_spt_keys`, `hs_spt_key_count`, and `reset-spt-for-tests!`. (2) An equal hashtable from `(k1 . k2)` to an entry: a pinned 16-byte key block (k1 at 0, k2 at 8, native-endian) and a stable-pointer index; a list keeps the insertion order. (3) `spt-insert! k1 k2 v` checks that k1 and k2 are exact integers in [0, 2⁶⁴) (else a Chez error), never forces `v`, and calls `makeStablePtr#` once per entry (D236 (9)), so a lookup takes no slot. (4) A key inserted again (a module loaded again) replaces the value: a new stable pointer, then the old one freed, the block and the place kept, the count unchanged. GHC keeps both and finds the newest; there a duplicate only comes from loading a module twice without unloading it (each module's C destructor calls `hs_spt_remove` when it is unloaded). (5) `hs_spt_lookup addr` gives the index or 0; `hs_spt_keys keys n` writes min(n, count) block addresses (0 when n < 0), in insertion order (GHC: unspecified), valid while the entry lives; `hs_spt_key_count` the count. `hs_spt_lookup` gives a stable-pointer index, not the closure's address as GHC (D236 (9)): only `addrToAny#` can read it. (6) Top-level state, as stable's: M3 has one thread, so no window; M4 adds one around insert and reset, M12 a mutex. (7) `tests/run/core/static` runs two static forms and reads the table through the three ccalls with the store's reps. Its `ghc-internal` part gains small `GHC.Internal.CString` (a real `unpackCString#`) and `GHC.Internal.StaticPtr`, which `vhc-run` needs as objects, and `GHC.Internal.StaticPtr.Internal`, needed only for `makeStatic`'s interface at compile time. |
| D245 | `errno` through Chez's `__errno` convention (M3/S05.T03; §8.7, §13; details D115 and D230; amends D236 (10) and D240; Note [errno] in `(vhc runtime ffi)`, `docs/runtime.md` "(vhc runtime ffi): errno"). Coordinator's calls on the plan (2026-12-07). (1) Mechanism: a C call of `foreign-call` goes through a wrapper built by `eval` and cached per signature: it writes the cache to the real `errno` with `($primitive 3 foreign-set!)` (the wrapper is eval'd at run time at the caller's optimize level, so the build's safety setting doesn't reach it, and the checked version costs about 13 ns per call; the check can't fail: the address is the fetched one and the cache holds an int32), calls a `(foreign-procedure __errno …)`, stores the second value in the cache and returns the first. Chez 10.4.1 captures `errno` in the machine code right after the C call (`add-deactivate/errno`, `s/x86_64.ss`; `S_save_errno`, `c/schsig.c`), also under `__collect_safe`, and event checks (`np-insert-trap-check`, `np-place-overflow-and-trap`, `s/cpnanopass.ss`: procedure entries, loops, some branches that call) are never inside that sequence, so no Scheme handler runs in between. The gap before the call is wider: the arg checks run after the write (a bignum arg calls a library compare), and under `__collect_safe` so does `deactivate-thread`; GHC writes `errno` right before the call too. (2) The cache is a box, `errno-cell`, in `(vhc runtime ffi)`, 0 at start; `current-errno` and `set-current-errno!` read and write it. The thread record's `errno` field holds the value while the thread is not running: M4's context switch moves it, M3 never switches. The `errno` address (`__errno_location`, or `__error` on macOS) is fetched once per process at the first build; M12 needs one per OS thread, and a cache per capability. (3) `rts:__hscore_get_errno` (`'() 'int32`) reads the cache, `rts:__hscore_set_errno` (`'(int32) 'void`) writes it; GHC has them as INLINE C in `HsBase.h`. (4) Haskell C calls carry `errno`: every C call of `foreign-call` (codegen's ccalls, capi stubs, primops-float's libm calls, primops-addr's `memmove`/`memset`, `wait-fd`'s `poll`). The runtime's own calls don't (primops-bytearray's `memmove`, `memset` and `memcmp` stay raw: they never set `errno`), as GHC's RTS work runs with `errno` saved in the TSO: `foreign-procedure-for` and `call-c-finalizer` are raw, `rts:` entries and `foreign-label` make no C call. An `rts:` entry sets the cache only if it models a C function documented to set `errno`; none does. No §11 line: POSIX leaves `errno` unspecified after success. `wait-fd` reads the cache in its window and restores the caller's `errno` at the end, since GHC's scheduler `poll` is invisible to the thread. (5) Cost: about 3 ns per call through `foreign-call` on the sandbox (`spikes/s05-errno/sandbox.tsv`, differences of medians; the `__errno` convention alone is about 0.5 ns, at the noise level; the rest is the write, the box and one more closure call); S11 measures again under M4. (6) M4: an interrupt handler that runs Haskell code must run on its own thread's `errno`, or save and restore the cache, else it may change the cache between a ccall and `getErrno` or between the write and the C call. A raise from a handler between `wait-fd`'s tries skips its restore. Rejected: the cache in the thread record (a `current-thread` read and a record access per call; §8.7 already says per capability); `errno` on the runtime's internal calls (RTS work would leak into the Haskell `errno`, unlike GHC); `foreign-ref` after the call (D115). |
| D246 | (Amended by D247: (3) `hs-main` builds argv and calls `sync-prog-name-to-c!` after loading the LIBs.) The C seed `libvhcrts` and `tools/native-lib.sh` (M3/S05.T04; §5.5, §9.1; amends D226 (5) and D227 (3); details D61 and D239 (8); `docs/runtime.md` "libvhcrts", `docs/backend.md` "The package's C library"). Coordinator's calls on the plan (2026-12-07); (2) is the human's decision (2026-12-07). (1) The seed is one file, `vhc/runtime/c/vhcrts.c`. It includes no GHC header (M8 ships no `Rts.h`); its prototypes are GHC 9.14.1's (a test compiles it after `Rts.h`). A trial link of `ghc-internal`'s cbits and the store's capi stubs with `--no-undefined` left four symbols outside libc and libm: `errorBelch`, `debugBelch` (`PrelIOUtils.c`), `_assertFail` and `getProcessElapsedTime` (`inputReady.c`'s `fdReady`). The seed has those, `verrorBelch` and `vdebugBelch`, `hs_init` and `hs_exit` (§5.5), the data `prog_name` (GHC's `Rts.h` name) and `vhc_rts_set_prog_name`. Nothing else. (2) It is built to `<out>/libvhcrts.so`, SONAME `libvhcrts.so`. Each `libvhc-<unit>.so` links it by path (DT_NEEDED) with a RUNPATH to its absolute dir, `base`'s too. Chez's `load-shared-object` is `dlopen` with RTLD_LOCAL: one library's symbols don't resolve another's, so "load the seed first" does not work, and `dlsym` on a library also searches its DT_NEEDED, so `foreign-entry` finds the seed's names. The link uses `--enable-new-dtags` (RUNPATH, not RPATH); a seed dir with `,`, `:` or `$` is refused (exit 2), since `-Wl,` splits at commas and ld.so reads the others. Rejected: a copy of the seed in each package library (two `prog_name`s and two counters), and the seed only in `libvhc-ghc-internal.so` (it does not carry over to M5 packages whose cbits call `errorBelch`). The seed's place and link are in one spot of the script. An absolute RUNPATH breaks when `<out>` moves, as D86's paths do. (3) Messages are GHC's `rtsErrorMsgFn` and `rtsDebugMsgFn`: `errorBelch` writes `<prog_name>: `, the message and a newline to C's stderr (no prefix while `prog_name` is NULL); `debugBelch` writes the message and flushes. `vhc_rts_set_prog_name` copies its argument (NULL clears) and frees only its own earlier copy, since C code may set `prog_name` itself. One OS thread in M3: the free has no lock, so M12 needs one (or never frees). The Scheme runtime pushes `(prog-name)` with `sync-prog-name-to-c!` (`(vhc runtime rts)`). It does nothing when the seed is not loaded or while argv's images are not built, and it never builds them, so `set-program-arguments!` still works after it. The images push when they are first built, `rts:setProgArgv` after each change, and `vhc-run`/`vhc-link` call it after loading the `--native` libraries (S05.T05), for images built before. The `vhc_rts_` prefix is reserved, as `vhc_capi_` (D239). Seed names and `rts:` names are disjoint (a unit test checks it); M8's forwarding C API must keep it so (`hs_free_stable_ptr` is already an `rts:` entry). (4) `hs_init` and `hs_exit` count with atomic builtins and ignore their arguments; one `hs_exit` too many prints GHC's `warning: too many hs_exit()s` and leaves the count negative. `_assertFail` prints `<prog>: internal error: ASSERTION FAILED: file F, line N`, an empty line, and aborts; GHC's two version and bug-report lines are dropped (internal errors only, no §11 line). `getProcessElapsedTime` is `CLOCK_MONOTONIC` in nanoseconds, GHC's `Time`. (5) `tools/native-lib.sh seed -o OUT` and `native-lib.sh lib --seed SEED [--pkg PKGDIR] [-I DIR]… [--rts-include DIR] -o OUT [FILE.c]…` (subcommands, not the task's single form). `lib` compiles `PKGDIR/cbits/*.c` in C order and the FILE.c given (the stubs) with `cc -fPIC -O2 -fno-strict-aliasing -include ghcversion.h` (as GHC's `runCcPhase`), the package's include dir first, then the extra dirs, then the rts dir, and links with `-shared -Wl,--no-undefined` and `-lm`. The seed is compiled with `-Wall -Wextra` but no `-Werror` (a new compiler's warning must not break a build; the unit test has `-Werror`). GHC's rts include dir comes from `${GHC_PKG:-ghc-pkg} field rts include-dirs` (amends D226 (5): `$(ghc --print-libdir)/rts-1.0.3/include` does not exist; with 9.14.1 it is under `x86_64-linux-ghc-9.14.1-<hash>/`). Skipped by basename: `consUtils.c`, `Win32Utils.c`, `IOutils.c` (Windows), `DarwinUtils.c` (macOS), `Stack_c.c`, `RtsIface.c` (GHC's stack decoding and RTS→`ghc-internal` closure table: VHC finds roots by name, D99, D234 (7)), `gmp_wrappers.c` (D30); `.cmm` is never globbed. C++ and assembly files in `cbits/` are refused (exit 2) until M5/M8. OUT is replaced by a rename only when all worked, every run rebuilds all, and no temp dir is left (also on HUP, INT, TERM). A bad `--rts-include` is exit 2; a failed `ghc-pkg` is exit 1. (6) A real `ghc-internal` library exports four names that are also `rts:` entries: `__hscore_get_errno`, `__hscore_set_errno` (`PrelIOUtils.c` defines `INLINE` empty), `rintDouble` and `rintFloat`. `rts:` wins (D240), but `rt-ffi.ss`'s disjointness check would fail with it loaded, and all unit tests share one process: no unit test loads it, and the seed is loaded only in child processes. |
| D247 | (Amended by D248: (2) the static-entry modules are roots too, after the root names, for both tools; the checks before load are `plan-program`'s, in `(vhc backend program)`; by D254: (3) right after `set-program-arguments!` the start splits off the `+RTS` blocks and acts on the RTS options (exit 1 on an error, 0 on `--info`), and its last step is the end of INIT for `-s`; by D271: (3) `main` runs as a scheduled thread in an empty continuation, and the exit rows are `base-exception-handler`'s, with the same codes.) Program entry: `vhc-run --main` and the exit sequence (M3/S05.T05; §9.1, §11, §14 item 40; amends D218 (1), D227 (2), D234 (7), D241 (4), D243 (2) and D246 (3); `docs/backend.md` "vhc-run --main", `docs/runtime.md` "(vhc runtime entry)", Note [Program entry] in `(vhc backend run)`, Note [Program start] and Note [Program exit] in `(vhc runtime entry)`). Coordinator's calls on the plan (2026-12-07); (1)'s CLI is the human's decision (2026-12-07, S05.T05 question; it extends gap 1). (1) CLI: `vhc-run --main [--obj DIR]… [--native LIB]… [--trace] --core FILE.vcore [--] [ARG…]`. `--main` may come anywhere among the options; the rest, or what follows `--`, are the ARGs. `--native` without `--main` is a usage error, and so is `--native` with no LIB. A missing LIB or a directory is "LIB: no such file or directory" or "is a directory", exit 2. A LIB is made absolute against the current directory, so `dlopen` never searches. `--trace` also prints `load native LIB` for each LIB, after the module lines. Each mode has its usage line: an error after `--main` was seen prints the `--main` one, so NAMEs mode is unchanged byte for byte. The parsing is `main` in `(vhc backend run)`; the options it shares with vhc-link (`--obj`, `--native`, `--`) are `parse-program-options` in `(vhc cli)` (S05 stage review). argv is the `--core` path without `.vcore`, then the ARGs: `Main.vcore` runs as `Main`, the name `ghc Main.hs` gives its executable (the basename rule of D241 (2) gives the prog name). The ARGs come decoded from Chez's `(command-line)` and are encoded again as UTF-8, so a byte that is not UTF-8 reaches the program as U+FFFD; GHC, and vhc-link's argv from `/proc`, pass the raw bytes (a known difference of the development runner). (2) The entry is `:Main.main` by its symbol (D195 (5)): GHC's `runMainIO main`, as `hs_main` runs `ZCMain_main_closure`, so `-main-is` works and the acceptance's `(apply1 (apply1 runMainIO main) 0)` holds by construction. No fallback: a `--core` file with no `:Main.main` is "PATH: no :Main.main in U:M (not a main module)", exit 2. The roots are `program-roots` in the new `(vhc backend roots)`: `ghc-internal:GHC.Internal.TopHandler.runMainIO`, then the 10 `runtime-roots`: 11 names. `plan-load` takes them; their modules join the closure after the root, in list order, with the hs-boot rule of D218 unchanged. Before load: a root module with no `.vbi` is "no object for U:M (a runtime root)"; a root with no binder in its `.vbi` is "unresolved external U:M.occ", as are the root's extids (D218). After load, `:Main.main` and each root must be bound. NAMEs mode passes no roots. The roots list is fixed: the fixtures provide all 11. Modules with static entries as roots are S05.T06's, for both tools. (3) `hs-main natives argv main-sym who` in the new `(vhc runtime entry)`, our `rts/RtsMain.c`, in the umbrella (T06's executable has the runtime but not the backend). It never returns. Start: `set-program-arguments!` (when argv is given; vhc-link passes `#f`, `(command-line)`), `setlocale(LC_CTYPE, "")` as `hs_init_ghc` (`lc-ctype` joins the platform table, D243; without it `base`'s locale encoding would be ASCII), `install-default-signal-handlers!`, `load-shared-object` of each LIB in order (a failure: "WHO: LIB: load failed: TEXT", exit 2, no flush), `(rts:getProgArgv 0 0)` to build argv, which pushes the prog name, then `sync-prog-name-to-c!`, then `(apply1 (whnf main) 0)` with no `catch#` frame of its own. Any other raise during the start is "WHO: internal error: TEXT", exit 2, so a caller (vhc-link's trailer) needs no guard of its own. The LIBs load after the modules, as in vhc-link's trailer (D242 (4)); module load runs no C, so the order is not seen. (4) Exit. `main` returns: `rts:shutdownHaskellAndExit 0 0` (flush, `(exit 0)`, `hs_exit`'s order). `exitWith` and an uncaught exception go through `base`'s `topHandler`, in Haskell, with the existing `rts:` entries: exit n, 0, or 1 after `Uncaught exception …` through C's `errorBelch2` and the seed's `errorBelch`. A Haskell exception that escapes `:Main.main` (no `runMainIO`) is GHC's Killed status: `reset-haskell-state!`, `<prog>: main thread exited (uncaught exception)` through `error-belch!` (now exported by `(vhc runtime rts)`), then `shutdownHaskellAndExit 250 0` (GHC's `EXIT_KILLED`; the message comes before the flush, as GHC's). A panic or a Chez error: the tool rule, a flush whose raises are dropped, "WHO: internal error: panic: MSG" or "WHO: internal error: TEXT" (Chez's text), exit 2 (§11: GHC's `barf` aborts without a flush). A panic or Chez error in the exit's own flush takes the same path; that flush may write part of a buffer twice (accepted). `guard` with `else` also catches a continuable warning, which then ends the program as an internal error. hs-main's own messages go to fd 2 with `write(2)`, best effort, as GHC's `errorBelch`: a stderr that can't be written doesn't change the exit code. (5) Tests: `make ci` has no `base`, so `tests/run/core/ghc-internal` gains small Exception.Type, Control.Exception.Base, IO.Exception and TopHandler modules: a closed `SomeException = ErrorMsg Addr# | ExitOk | ExitFail Int#`, the root names, and a TopHandler shaped like `base`'s, with stdout block-buffered in a pinned array that only `flushStdHandles` writes. `tests/run/core/main/<case>` has nine Mains (normal, exit-failure, exit-success, loop, panic, chez-error, killed, args, uncaught; later static-root, D248, and native-label, a label from a `--native` LIB), run by `tests/unit/run-core.ss` at levels 3 and 2 with stdout, stderr and status checked, and the stdout/stderr order with `2>&1`. `uncaught` needs a C library (the seed and a one-function `errorBelch2`), built when `cc` is on PATH, else skipped. |
| D248 | (Amended by D251 (10): the entry and the `:Main.main` check use unit `main`, not the root module's unit (GHC's `rOOT_MAIN`), so the trailer's entry is `'main::Main.main`.) `vhc-link`: the development executable (M3/S05.T06; §9.1, §14 item 40; amends D86, D99, D124, D138, D227 (1) and D247 (2); `docs/backend.md` "vhc-link"; Note [Executable] and Note [Runtime objects] in `(vhc backend link)`; Note [Program plan] in `(vhc backend program)`). Coordinator's calls on the plan (2026-12-08). (1) CLI (D227 (1)): `vhc-link [--obj DIR]… [--native LIB]… --out EXE [--] ROOT.vcore`. Options first, in any order, then exactly one ROOT. No `--obj` means `.`. LIBs and ROOT must be files; LIBs are made absolute. EXE must not be a directory, and its directory must exist. Usage errors print the usage line: `--obj needs a DIR`, `--native needs a LIB`, `--out needs an EXE`, `--out given twice`, `no --out EXE given`, `no ROOT.vcore given`, `more than one ROOT.vcore: X`, `unknown option X`. ROOT is read as `vhc-run` reads `--core`. EXE is written as `EXE.tmp`, made 755, then renamed; on failure `EXE.tmp` is deleted and EXE is untouched. Silent and exit 0, or `vhc-link: MSG` and exit 2; the plan's messages are `vhc-run --main`'s, with the tool's name where one names it ("this vhc-link has #x…"). No `--trace`. (2) File: `#!S --script`, S the readlink of `/proc/self/exe` of the Chez that runs `vhc-link` (symlinks resolved; S must be a regular file, else "can't find the path of Chez", exit 2, say after an upgrade deleted it); the line, in bytes without the newline, is at most 255, and S has no space, tab or newline, else exit 2. Then the runtime's library objects (`library-object-filename`), in a depth-first post-order over each library's direct imports, sorted by name for stable bytes; `(vhc runtime version)`, imported by nobody, is left out; a runtime library with no object is "(vhc runtime X): no compiled object: run make build". Then the closure's objects in load order, then a trailer compiled at link time: `(hs-main (list LIB…) #f 'U:Main.main (path-last (car (command-line))))`, so WHO and the prog name are the exe's basename at run time (a renamed exe says its new name, as GHC's `prog_name`). The objects are copied byte for byte: Chez's `load` skips a `#!` line and reads fasl objects to the end, a header anywhere included; `concatenate-object-files` refuses a `#!` input. (3) Roots (amends D247 (2)): `program-roots`, then the static-entry modules: every `<unit>/<module>.vbi` of the `--obj` dirs whose `statics` is not empty, the first dir wins as in the loader's lookup, sorted by module; their needs say "(it has static forms)". For both `vhc-run --main` and `vhc-link`; NAMEs mode is unchanged. The scan reads every `.vbi` in the dirs, so a bad one anywhere is the reader's message, exit 2 (we can't tell whether it has static forms); a dir it can't read is "DIR: can't read the directory", exit 2; a `.vbi` whose module part is "." or ".." is skipped. A static module of another program that shares an `--obj` dir is loaded too. (4) Shared code: `plan-program` in the new `(vhc backend program)` (the `:Main.main` check, the static scan, the runtime hash, `plan-load`, the extid and root checks), with `read-vcore-then`, `find-binder` and `missing-extids` moved from `(vhc backend run)`; `absolute-path` moved to `(vhc cli)`. Two trusted exports in `(vhc std)` (amends D138): `library-imports` (`library-requirements` with the `import` option: the 1-argument form needs run-time information the tools don't load; versions are dropped from the names, so the type is `list(list(symbol))`) and `self-executable-path`; `chmod` and `library-object-filename` join the Chez table. (5) Trial load: before writing, `vhc-link` loads the objects in its own process and checks that `:Main.main` and the roots are bound (`load-program!`, shared with `vhc-run --main`). So a module compiled against another build of the runtime with the same exports (the runtime hash passes) is exit 2 at link time with `vhc-run`'s message, not Chez's "different compilation instance", exit 255, at the exe's start. The exe at run time: self-contained except Chez and the natives (absolute paths, D86); it holds its own copy of the runtime, so a later runtime rebuild doesn't touch it; a moved native is "PROG: LIB: load failed: TEXT", exit 2 (`hs-main`'s; the rebuild hint is M8's). A load error before the trailer is Chez's message, exit 255 (only from another Chez at the same path). argv is the raw `/proc` bytes (D241 (2)). (6) Tests: `tests/unit/run-core.ss` links every `tests/run/core/main` case at levels 3 and 2 (native ones when `cc` exists) and runs the exe from the repo root, against the case files with `vhc-run: ` made `main: ` and argv[0] the exe's path; the `#!` line and mode; a renamed exe run from another cwd (killed, panic, exit-failure); a deleted native; the problems (a missing root module or binder, a bad `.vbi` in the dirs, not a main module, `--out` in a missing dir, a module `.so` that doesn't load, `EXE.tmp` a directory), none leaving `EXE.tmp`, and an EXE that was there keeps its bytes. The new `main/static-root` case (a Lib that nothing names, with one static form) prints the table size, 1, through both tools; without Lib it is 0. `tests/unit/vhc-link.ss`: usage and path problems, the `#!` check at 255 and 256 bytes and with a space, the runtime order, the static scan on fake dirs (with a `..vbi` and an unreadable unit dir). |
| D249 | (Amended by D250: (1) a WORK-DIR that is or holds the current dir, or is inside the store (`CORE-DIR/..`: its db, pkg, src) or OBJ-DIR, is exit 2 too; the key and library-key code is in `(tests trunk)`, shared with `trunk-check`. Amended by the S06 stage review: so are the db and unit dir checks (`module-packages`, `units-problem`), the per-package key inputs (`key-modules`, `key-vcores`, `key-errors`, `module-deps`, `overlay-modules`), the cbits sources run (`run-cbits-sources`) and the library paths and key (`library-path`, `unit-stubs`, `has-c?`, `unit-library-key`); trunk-build and trunk-check both call them, and the keys did not change.) `trunk-build`: the boot packages in order, with stamps (M3/S06.T01a; §4, §14 item 41; details D83, D217 and D220; `docs/backend.md` "trunk-build"; Note [Package stamp] in `tools/trunk-build.ss`; `(tests trunk)`). Coordinator's calls on the plan (2026-12-09, plans/s06-t01-decisions.md). (1) CLI: `tools/trunk-build.ss CORE-DIR OBJ-DIR WORK-DIR`, run from the repo root, as `run-check` (D220); `make trunk-build` passes `$(BOOT_DIR)/core`, `TRUNK_OBJ ?= $(BOOT_DIR)/obj` and `build/trunk-build`, needs `build plugin`, is not in `ci`, and is capped by `TRUNK_BUILD_TIMEOUT` (14400 s). The db is `CORE-DIR/../db`. Environment: `SCHEME`, `TIMEOUT` (the timeout command), `TRUNK_COMPILE_TIMEOUT` (the cap of one package's compile, one overlay export or one C library, default 7200 s; not a positive integer is exit 2); `VHC_OVERLAY_DIR`, `VHC_OVERLAY_EXPORT`, `VHC_PLUGIN`, `GHC` (8) and `CC` (10). WORK-DIR is wiped first; OBJ-DIR never is. A WORK-DIR that is CORE-DIR, `CORE-DIR/..`, OBJ-DIR or a dir above one of them (paths resolved by `realpath -m`) is exit 2 before any work. (2) Packages: every `db/*.conf`, read by our own parser of Cabal's InstalledPackageInfo text (no `ghc-pkg`): `name`, `id`, `depends`, `include-dirs`, `exposed-modules` and `hidden-modules`; field names ignore case; an indented line goes on the field before it; module lists split on blanks and commas; a reexport (`M from unit:N`) is not a module of the package. A package with no module of its own (rts) has nothing to compile. The order is Kahn's, ties by id; a `depends` id with no conf, a cycle, a conf with no name or id, two confs with one id, an id or name that is empty, `.`, `..` or has a `/`, and a package with modules but no unit dir are exit 2 before any work. The unit dir is `CORE-DIR/<id>`, else `CORE-DIR/<name>` (`ghc-internal`'s unit is its name); the unit is that dir's name, and the objects go to `OBJ-DIR/<unit>`. (3) The compile: one `vhc-backend compile --timings --out OBJ-DIR --iface-dir OBJ-DIR` over every `.vcore` of the unit dir, hidden modules included (so the `.vbi` of `GHC.Internal.StaticPtr.Internal` is there for user compiles), through `timeout` and `/usr/bin/time` (peak RSS). Before it, the stamps (`trunk-build.stamp`, `run-check.stamp`) and every `.so` (not `libvhc-*.so`), `.vbi`, `.capi.c` and `.tmp` of `OBJ-DIR/<unit>` are deleted: a failed module keeps no old pair, and a module gone from the store leaves no stray `.vbi`. Stdout and stderr go to `WORK-DIR/<unit>.compile.out` and `.err`. A package whose deps are not all ok is skipped. A `<M>.error` in the store is a row with status `export` (the package is then not ok); the rest of the package compiles. So is a module the conf lists that has neither a `.vcore` nor a `.error` (with a note), except GHC's virtual modules, `GHC.Internal.Prim` and `GHC.Prim`, which have no file (a coordinator's call on the second review). (4) The stamp, `OBJ-DIR/<unit>/trunk-build.stamp`, holds the key's text, one fact per line, then the output lines: `trunk-build 1`, `root` (the repo root), `runtime` (the runtime hash), `backend SHA PATH` per `.so` under `build/obj/vhc` and `build/gen`, `plugin` (`none`, or for a package with an overlay the plugin's sha, (8)), `dep UNIT SHA` per dep with modules (the sha256 of its stamp: the chain of §14 item 41), `vcore M store SHA` per `.vcore` (`store`: where the file comes from; `overlay` for an overlay, (8)) and `error M SHA` per `.error`. Content hashes, by `sha256sum`. The output lines are `output FILE SIZE MTIME` per `.so` and `.vbi`, then per `.capi.c` stub of the dir, so a file another tool rewrote, or a stub changed or gone, makes the package stale (a coordinator's call on the review; stubs: on T01b's review). A package compiles when the stamp is missing or is not the key followed by the current output lines (a missing output included); the stamp is written after a compile with status 0 that gave every module its `.so` and `.vbi`. A module with neither after status 0 (say, a header that names another unit) makes the package `compile`: no stamp, dependents skipped. Per package, never per module, no interface hash (GHC and Cabal decide per module). The plugin's hash is in the key only of a package with an overlay (8); store `.vcore` files don't depend on the current plugin (D233). This narrows S06.T01's acceptance, which puts it in every key: a coordinator's call, so a plugin rebuild alone doesn't recompile 508 modules. (5) A dir of OBJ-DIR that is not a unit of the db is removed when it holds a `trunk-build.stamp` whose `root` is this checkout, else left with a note; plain files stay. `run-check`'s 11 are modules of `ghc-internal` and share its dir by default: a trunk-build compile deletes `run-check.stamp`, and a run-check compile changes the output lines, so neither reuses the other's files. (6) Output: a module table (unit, module, action `compiled`, `reused` or `skipped`, read/lower/codegen/chez/iface ms, status `ok`, `compile`, `export` or `skipped`), a package table (unit, modules, action, CPU ms (the `timing-total` sum), wall ms, peak RSS MB (`-`, or empty in the TSV, with no `/usr/bin/time`), native (10), status `ok`, `export`, `compile`, `native` (10), `error`, `timeout`, `killed` (exit 124, or a signal at the cap, is `timeout`; a signal before the cap, an OOM kill say, or a negative status from Chez's `system` (the shell died from a signal), is `killed`) or `skipped`) and totals on stdout; notes on stderr after them. `WORK-DIR/modules.tsv`: unit, module, source (`store` or `overlay`), action, the five phase ms, status. `WORK-DIR/packages.tsv`: unit, id, modules, action, CPU ms, wall ms, peak RSS MB, native, status. (7) Exit status: 0 all ok, 1 a row not ok, 2 a tool problem (the setup problems of (2), `vhc-backend` status 2, a timeout or a kill, an internal error); 2 wins. The test is `tests/unit/trunk-build.ss`, on a fake store with small packages (hand-written Core in `tests/trunk-build`; C only when `cc` is on PATH). (8) to (10) are T01b's (coordinator's calls on the plan, 2026-12-09). (8) Overlays (Note [Overlays] in the tool). `VHC_OVERLAY_DIR` (default `overlay`; `""` for none; a dir that is set but missing is exit 2). `<dir>/<name>/<M>.hs` replaces module M of the package whose conf `name:` is name (not the id: no rename when the hash changes). Exit 2 before any work: a dir with a `.hs` that names no package of the db, two packages or one with no modules; an `<M>.hs` with neither `<M>.vcore` nor `<M>.error` in the unit dir; no hook file. An overlay may replace a module the store has as `<M>.error` (fixing a failed export): its `.vcore` is compiled and the module gets no `export` row (a coordinator's call on T01b's review). Other files (`ghc-options`) are not looked at. On each run, for a package whose deps are ok, the hook `VHC_OVERLAY_EXPORT` (default `tools/overlay-export.sh`) runs as `sh HOOK OUTDIR UNIT NAME M SRC DEP-ID…` (the conf's direct `depends`), with `BOOT_DIR` (`CORE-DIR/..`, absolute) and `VHC_PLUGIN` (default `build/plugin/libvhc-export.so`, absolute) set; capped by `TRUNK_COMPILE_TIMEOUT`; its output goes to `WORK-DIR/<unit>.<M>.export.log`. OUTDIR is `WORK-DIR/overlay`, and the hook writes `OUTDIR/<UNIT>/<M>.vcore` (the plugin's layout). Hook status 1: the module's row is `export`, the package is not compiled (action `skipped`, status `export`, exit 1) and its dependents are skipped. Status 0 with no file, a header (line 2) that names another unit or module, or another status: package `error` (or `timeout`, `killed`; exit 2). The file goes into the compile instead of the store's (the backend refuses two files of one module); its key line is `vcore M overlay SHA` of what the hook wrote this run, and the `plugin` line has the plugin's sha (`missing` when there is no file). So a hook must write the same bytes for the same input. Nothing reads a `.vcore` next to the `.hs`: the test's hook is a sh stand-in that copies `tests/overlay/fake-b/Fake.B.vcore` (no GHC in the test). (9) `tools/overlay-export.sh`, the default hook: one-shot `$GHC -c -O2 -XHaskell2010 -XNoImplicitPrelude -this-unit-id UNIT -clear-package-db -package-db BOOT/db -hide-all-packages -package-id DEP…` with `-i BOOT/dist/NAME/build` (the other modules' `.hi`), the package's include dirs and `cabal_macros.h`, `-DBIGNUM_NATIVE` for `ghc-internal` (boot-export's configure flag), the plugin with `["OUTDIR","externals"]`, then one flag per line of `<dir>/<name>/ghc-options`. GHC writes only to a temp dir under OUTDIR. Exit 1 when GHC or the plugin fails, GHC's status when it is above 128 (a signal, or one of the GHC RTS's own exits, 251-254; trunk-build says `killed`, exit 2 either way), 2 for a usage error or the script's own failure (mkdir, cp, cd). GHC puts the source path into the Core (call stacks), so the copy is compiled as `src/<M as path>.hs` from that temp dir, as Cabal did. A module with an hs-boot file gets its `.hi-boot` from the build dir. The identity probe (decision 11): each store module with a source under `pkg/<name>/src` (481 of `ghc-internal` and `base`) exported against the real db gives the store's `.vcore` byte for byte for 474. The other 7 modules (`GHC.Internal.ST`, `Data.Functor.Utils`, `Conc.Sync`, `Event.Thread`, `IO.Encoding`, `IO.FD`, `Weak.Finalize`) have the same Core; only their `extdecl`s are narrower. They reach a type defined through an hs-boot cycle (`Enum`, `Ratio`, `Handle`), which one-shot GHC sees as `abstract` where `--make` had the full declaration, and the extdecls reached through that type go too. That is harmless for the compile: the type stays lifted, and D216 (8)'s cross-check skips an abstract extdecl (a weaker check, not a wrong one). The 26 modules made from `.hsc` have their source in the build dir and were not tried; an overlay of one gets another source path in its Core. (10) C libraries (Note [C libraries] in the tool). After a package is ok (compiled or reused), its library `OBJ-DIR/<unit>/libvhc-<unit>.so` is made by `tools/native-lib.sh lib` when it has C: a source that `native-lib.sh` compiles, or a `.capi.c` stub in `OBJ-DIR/<unit>` (D239). The sources come from `native-lib.sh sources --pkg BOOT/pkg/<name>` (`cbits/*.c` minus its skip list), so "has C" and the key's file list match what `lib` compiles. `--pkg` (and the `cbits/*.h` key lines) when `native-lib.sh sources` lists a file; `-I` for the conf `include-dirs` of the package and of all its deps, rts left out, no repeat (as Cabal); `--rts-include` the rts package's first include dir (none: native-lib asks `ghc-pkg`). Before the first library of a run, the seed `OBJ-DIR/libvhcrts.so` (`native-lib.sh seed`). Each has a stamp like the package's, a key and then the `.so`'s output line: `libvhcrts.stamp` (`native-seed 1`, the sha of `vhcrts.c` and of `native-lib.sh`, `cc`), `libvhc-<unit>.stamp` (`native-lib 1`, the seed's sha, the script's sha, `cc`, `rts-include`, `pkg`, `include` per dir, then `c SHA PATH` per source, `h SHA PATH` per `.h` under `cbits/` and the `-I` dirs, `capi SHA FILE` per stub). The stubs are deleted and written again by every compile (D239 (7)), so their content is what counts. `cc` is `$CC`, else `cc`. GHC's rts headers are not hashed (GHC's install; the path is in the key). packages.tsv's native column: `none` (no C: an old library and stamp are removed), `built`, `reused`, `failed`, `removed` (the package compiled but is not ok: its old library and stamp are deleted, since its stubs are new; on T01b's review) or `skipped` (the package is not ok, and there was no library to remove, or it did not compile). A failed build leaves no library (an old one with new stubs would call the wrong wrapper) and makes the package `native` (native-lib status 1) or `error` (2), `timeout` or `killed`; its dependents still compile, since their compile doesn't need the library. A failed `sources` run makes the package `error` (or `timeout`, `killed`), and its library goes. Stdout ends with the seed's action when one was needed. |
| D250 | (Amended by D257: (9) the exes are about 26 MB since D257 (vfasl).) `trunk-check`: the programs of `tests/run/main` as executables against the boot objects (M3/S06.T04a, T04b and its review; §4, §11, §14 items 29 and 30; details D247, D248 and D249; `docs/backend.md` "trunk-check"; `tests/run/main/README.md`; `(tests run-main)`). Coordinator's calls on the plan (2026-12-09, plans/s06-t04-decisions.md). (1) CLI: `tools/trunk-check.ss CORE-DIR OBJ-DIR WORK-DIR`, run from the repo root, as `run-check` (D220) and `trunk-build` (D249); `make trunk-check` passes `$(BOOT_DIR)/core`, `$(TRUNK_OBJ)` and `build/trunk-check`, needs `build plugin` (not `trunk-build`), is not in `ci`, and is capped by `TRUNK_CHECK_TIMEOUT` (21600 s: 52 rows that each hit every step's cap, 52 × 360 s, plus the kills). Environment: `SCHEME`, `GHC`, `TIMEOUT`, `TRUNK_CHECK_KEEP`, `CC` (in the library key), `VHC_OVERLAY_DIR` (which modules have an overlay, in the stamp check (7): a build made with another overlay dir looks stale) and `VHC_PLUGIN` (the export's plugin; default `build/plugin/libvhc-export.so`, resolved; not empty, as trunk-lib.sh's `[ -s ]`; no `;`), each as trunk-build's. (2) Programs: `tests/run/main/P.hs` (`module Main`; its other modules in `P/`, which holds only `.hs` modules not named like a program) with `P.stdout` (required), `P.stdin` (through a pipe; none: `/dev/null`), `P.exit` (a decimal from 0 to 255 and maybe a newline; none: 0), `P.stderr` (none: stderr must be empty, GHC's testsuite rule) and `P.args` (one argument per line, each line ending with a newline, UTF-8, no NUL). Any other file is a problem. A run is `cd CWD && [cat P.stdin |] timeout 60 env -i LC_ALL=C.UTF-8 EXE ARGS… [</dev/null]` in a fresh dir, the executable named `P`; stdout, the exit status and stderr must match byte for byte. The outputs are GHC 9.14.1's: `tests/unit/run-main-ghc.ss` builds and runs each program natively at both levels in `make test` when that GHC is there. No `.stderr` may hold a library call site (§11). (3) Levels: `O0` (`-O0`) and `O1` (`-O1`, rules on); one set of files serves both. (4) The db: the export runs `-clear-package-db -package-db CORE-DIR/../db`, the db the store was built from, as `tools/overlay-export.sh`; `make test` exports against GHC's global db (no store in `ci`). So the tooling needs the `.hi` files under the store's `dist/*/build` (§14 item 27). (5) The `--native` libraries come from the db, not from trunk-build's `packages.tsv` (its WORK-DIR is wiped): for each package with modules, in trunk-build's order (D249 (2)), a unit has C when `OBJ-DIR/<unit>` has a `.capi.c` stub or `native-lib.sh sources --pkg BOOT/pkg/<name>` lists a file (D249 (10)). Such a unit must have `OBJ-DIR/<unit>/libvhc-<unit>.so` whose `libvhc-<unit>.stamp` is the key trunk-build would compute now followed by the library's output line (`unit-library-key`, with the paths, the stubs and the cbits sources, in `(tests trunk)`, the code trunk-build uses), else exit 2; it is passed as an absolute path. A unit with no C gives none. When there is a library, the seed `OBJ-DIR/libvhcrts.so` must be there and its stamp current (`seed-key`), else exit 2. On the store: `ghc-internal`, then `base`. (6) Steps, for each level, then each program, in `WORK-DIR/<lvl>/<P>/`: export into `out/` (GHC's files in `ghc/`; 120 s; exactly one `out/main/Main.vcore`, every `.vcore` in unit `main`, and no `.error`), `vhc-backend compile --timings --out obj --iface-dir OBJ-DIR` over all of `out/main/*.vcore` (120 s), `vhc-link --obj obj --obj OBJ-DIR --native LIB… --out P out/main/Main.vcore` (60 s; the program's own obj dir first keeps its static roots out of other programs' links), the run in `cwd/` with stdout and stderr in `run/` (60 s; on the store each step takes under 1 s), then the compare: stdout, the exit status, stderr. (7) Exit 2 before any program. First, with WORK-DIR untouched: usage; a WORK-DIR that is or holds the current dir (the checkout), CORE-DIR, `CORE-DIR/..` or OBJ-DIR, or is inside the store or OBJ-DIR (`realpath -m`; `work-problem` in `(tests trunk)`, which trunk-build uses too); no db or a bad one (D249 (2)'s problems). Then WORK-DIR is wiped (its capture files serve the hashes) and: a package with modules whose store export failed (a `.error` with no overlay, or a module of the conf with no file; trunk-build makes it `export`, gives it no library and skips its dependents, so the message says "fix the export or add an overlay", not "run make trunk-build"); with no `OBJ-DIR/<unit>/trunk-build.stamp`, or whose stamp is not the key trunk-build would compute now followed by the current output lines (the inputs from `key-modules`, `key-vcores`, `key-errors` and `module-deps`, then `package-key-input`, `key-text`, `output-lines`, all in `(tests trunk)`, the code trunk-build uses; "run make trunk-build"). So a change to the store, an overlay, the backend or the runtime, or a rewritten object, is caught before any program. Two parts are not checked: an overlay module's `vcore` line and the `plugin` line are taken from the stamp, since checking them would mean exporting the overlay again; which modules have an overlay is checked. Then a missing or stale library or seed (5), no plugin, no GHC or a GHC other than 9.14.1, a problem with the program files. OBJ-DIR is only read. (8) Output: a table on stdout (program, level, export ms, compile ms (CPU, the `timing-total` sum), link ms, run ms, executable MB, status), then the summed `timing-total` phases, the peak RSS of the `vhc-backend` and `vhc-link` runs and the ok count; `WORK-DIR/programs.tsv` with the same columns, the size in bytes; diffs and the first stderr lines on stderr. Each row's table line, tsv line and notes are written as soon as the row is done, so a killed run keeps them. Status: `ok`, `export`, `compile`, `link`, `diff` (stdout), `run` (the exit status or stderr). A step's status 124 or 137 is noted as a timeout. Exit status: 0 all ok, 1 a failed row, 2 a tool problem or an internal error; 2 wins. (9) Disk: an `ok` row's executable (about 80 MB) is deleted unless `TRUNK_CHECK_KEEP=1`; a failed row's stays. (10) Tests: `tests/unit/run-main.ss` checks the files, exports every program at both levels (global db) and one into a path with a space (`ghc-export-command` quotes every path and flag), the Core shapes of §14 items 29 and 30, `stamp-problem` and `native-libs` on a fake store (stale stamps, an overlay, stubs, the seed, cbits), and the tool's exit 2 problems; `tests/unit/trunk-build.ss` checks the WORK-DIR guard; `make trunk-check` runs the real thing. Items 29 and 30 close after a real `ok` run (S06.T05). |
| D251 | (Amended by D254: (5) the executable takes `+RTS … -RTS` with `-s[<file>]`, `--info` and `-?`; (6) `bench-run` works, and the probe's way is `vhc`.) `tools/trunk-hc.sh`: a `ghc` for the trunk, and the `BENCH_HC` hook; `tools/trunk-cabal.sh` and the `:Main.main` unit, (9) and (10) (M3/S06.T07a and its review, T07b; §4; details D248, D249 and D250; `docs/backend.md` "trunk-hc"; `bench/README.md` "For M2"). Coordinator's calls on the plan (2026-12-09, plans/s06-t07-decisions.md, plans/s06-t07a-fixes.md). (1) CLI: `tools/trunk-hc.sh GHC-ARG…`, POSIX sh, with `tools/trunk-lib.sh` (sourced: the store, GHC, the root, compile and link) and the helper `tools/trunk-native.ss CORE-DIR OBJ-DIR WORK-DIR` (run from the repo root: D250's `stamp-problem`, then `native-libs`; prints the `--native` libraries one per line, exit 0, or the problem, exit 2). Environment: `BOOT_DIR` (absolute; default `build/boot`), `TRUNK_OBJ` (absolute; default `$BOOT_DIR/obj`), `VHC_PLUGIN` (absolute, no `"`, `\` or `;`; default `build/plugin/libvhc-export.so`), `VHC_OVERLAY_DIR` (as trunk-build's: the stamp check reads which modules have an overlay, so a build made with another overlay dir looks stale), `GHC` (9.14.1), `SCHEME`, and `VHC_TRUNK_DB` (default `$BOOT_DIR/db`; for the tests, which have no store). `GHC_ENVIRONMENT`, `GHCRTS` and `GHC_PACKAGE_PATH` are unset. `VHC_TRUNK_HC` is set for GHC's process: a `GHC` that is trunk-hc itself is exit 2, not a loop. The library paths are the Makefile's `LIBDIRS`, with YCHR's dir from `build/.toolchain`. (2) The arguments, as GHC reads them. Everything from `+RTS` to `-RTS` is skipped. GHC's mode flags are read first, even right after a flag that wants a value (GHC's own mode pass): `--numeric-version`, `--version`, `-V`, `--info`, `--supported-languages`, `--supported-extensions`, `--print-*`, `--show-options`, `--help`, `-?` run GHC as it is, with no check; `--show-packages`, `--backpack`, `-M`, `-E`, `-S`, `-C`, `--interactive`, `-e`, `--run`, `--frontend`, `--abi-hash`, `--show-iface` run GHC with the boot db and no VHC step (the exit status is GHC's); `@FILE`, `-unit` and `-c` are exit 2. Known limit: exotic mix-ups of this pass (`--make` or a mode flag as another flag's value, `--show-iface=F`) refuse or end in a GHC error, never a wrong build. Then `-fno-code` (an ordinary flag, read in this second pass) runs GHC like the modes above; a flag of GHC 9.14.1's table that takes a separate value (`HasArg` and `SepArg` in `GHC.Driver.Session`: `-o`, `-package`, `-main-is`, `-optc`, `-pgml`, `-fplugin`, `-with-rtsopts`, `-#include`, ..., and `-x`) has that value skipped; `-working-dir`, `-l` and GHC's other inputs and objects on the command line (by extension, from `GHC.Driver.Phases`: `.c .cc .cpp .cxx .m .mm .S .s .cmm .cmmcpp .hc .js .ll .bc .C .M .lm_s .o .a .so`) are exit 2; anything else is a build (`--make` is GHC's default). (3) A build. The VHC dir V: `-outputdir D`, else `-odir D`, gives `D/vhc-trunk`; else `-o EXE` gives `EXE.vhc-trunk`; else the one `.hs`/`.lhs` source S gives `S.vhc-trunk` (no extension); else exit 2. The executable: `-o`, else S without its extension (GHC's rule), made absolute; last occurrence wins. V holds the marker `.trunk-hc`, written when trunk-hc makes V; an existing V without it is exit 2 and nothing is removed (so `-odir .` never touches a real `vhc/` dir). Steps: wipe `V/core`, `V/obj`, `V/work`; the store check (the helper, about 0.3 s, on every call: a stale store never links silently); GHC: `-package-env - -clear-package-db -package-db DB -no-link -fplugin-trustworthy` and the plugin writing to `V/core`, then the user's arguments (ours first: a user `-package-db` stacks on top, and a user `+RTS` with no `-RTS` can't take ours; GHC never links: its link needs the store's `libHS*.a`); the root: the `.vcore` files under `V/core/*/` that hold `(e "main" ":Main" "main")` (GHC's `rOOT_MAIN`); `vhc-backend compile --out V/obj --iface-dir TRUNK_OBJ` over every `.vcore`, sorted, in one run; `vhc-link --obj V/obj --obj TRUNK_OBJ --native LIB… --out EXE -- ROOT`, unless the user gave `-no-link`. No root and an `-o` (no `-no-link`): GHC 9.14.1's error text ("Output was redirected with -o, but no output will be generated."), exit 1, no compile. No root, no `-o`: no link, exit 0. More than one: exit 2. (4) Output and exit: stdout is GHC's; trunk-hc's messages (`trunk-hc:`), the helper's and the VHC tools' go to stderr. 0 done; 1 GHC failed, a `vhc-backend` diag (its status 1), or no Main with `-o`; 2 bad usage, a refused flag, a V that is not ours, a missing build, store, db, `TRUNK_OBJ` or plugin, a stale stamp or C library, not GHC 9.14.1, two roots, any other `vhc-backend` failure, a `vhc-link` failure (which leaves the old executable). A GHC status above 128 is passed on, as `tools/overlay-export.sh`. In GHC's modes the status is GHC's own. (5) Where it differs from GHC (no §11 line: a developer tool): the boot db replaces the global db and no package environment is read by default; `-outputdir` and `-odir` count only as separate arguments (GHC's `-o` is separate-only too); no `-o` with several sources and a Main is exit 2; `@FILE`, `-c`, `-unit`, `-working-dir`, `-l` and GHC's other inputs and objects (list in (2)) are refused, and a file with any other extension goes to GHC's linker, so VHC drops it; the executable takes no `+RTS` (`-rtsopts`, `-with-rtsopts` do nothing); `-dynamic`, `-prof` and Template Haskell fail; a build pays GHC's own code generation, then ours. (6) The bench: `make bench-*` also passes `SCHEME`, `BOOT_DIR`, `TRUNK_OBJ` and `VHC_PLUGIN`, so `BENCH_HC=tools/trunk-hc.sh` works for `bench-build` (ghc and compile-only shapes; not cabal projects). The script never names the bench's hc shim, which the runner refuses. `bench-build` runs each executable once as `<prog> +RTS --info -RTS </dev/null` from the repo root (60 s cap) for the RTS way: a VHC program really runs, and the way is `unknown`. `bench-run` does not work yet: the runner passes `+RTS -s<stats> -RTS` and wants an `INIT` line (an open question for S07). (7) No `trunk-check` rows for it (D250 unchanged): the coordinator runs it by hand. (8) Tests: `tests/unit/trunk-hc.ss` runs the real GHC and plugin against GHC's global db (`VHC_TRUNK_DB`) with a fake `SCHEME` for the helper, `vhc-backend` and `vhc-link`: the bench's command line on `tests/run/main/Modules` in paths with a space (each tool's arguments, the helper's library paths and cwd, the `--obj` and `--native` order, a stray `.vcore` gone from a V with the marker), a user `+RTS` with no `-RTS`, `-no-link`, the exit status of each failing step, no Main with and without `-o`, the default executable, a relative `-o`, a GHC error, V never wiped without the marker and `-odir` beside a `vhc/core`, values that look like a source or a mode flag, `-c` after a flag that wants a value, `--numeric-version`, `--print-libdir`, `-fno-code` (no call, no V), the refused flags and setups (a relative `BOOT_DIR` or `TRUNK_OBJ`); the helper runs for real on a store with no db and on bad usage. Its success path needs a store: the coordinator's runs cover it. (9) `tools/trunk-cabal.sh PROJECT-DIR WORK-DIR EXE-NAME [CABAL-ARG…]` (M3/S06.T07b; `docs/backend.md` "trunk-cabal"): one executable of a cabal project. POSIX sh, with `tools/trunk-lib.sh` and `ghc_pkg_of` of `tools/boot-lib.sh`. Environment as (1), plus `GHC_PKG` (default: the one next to `GHC`; it must say 9.14.1) and `CABAL` (default `cabal`); `CABAL_CONFIG` is unset too. EXE-NAME is made of `A-Za-z0-9._-`, not `.`, `..`, a leading `-` or one of WORK-DIR's own entries (`cabal`, `dist`, `hc`, `store`, `vhc`, `.trunk-cabal`). `GHC` and `GHC_PKG` must resolve to absolute paths; a `GHC` that is trunk-hc (it refuses to run with `VHC_TRUNK_HC` set, which is tried up front) is exit 2, and `VHC_TRUNK_HC` is then set for cabal's process. WORK-DIR is made absolute, with no `"`, `\`, `;` or `'`; it holds the marker `.trunk-cabal`, as V in (3): an existing WORK-DIR without it is exit 2, nothing removed. Steps: wipe and make `WORK-DIR/{dist,vhc,hc,cabal,store}`, and remove the old `WORK-DIR/EXE-NAME` (a failed run leaves no exe); the store check, as (3); the shims `WORK-DIR/hc/ghc` (`exec GHC -clear-package-db -package-db DB "$@"`) and `WORK-DIR/hc/ghc-pkg` (`exec GHC_PKG --global-package-db=DB "$@"`, boot-export's form), so the boot db is cabal's global db (cabal's own `--package-db=clear --package-db=DB` builds an exe-only package, but a library fails at register: "unexpected package db stack" from Cabal's `HcPkg.packageDbStackOpts`); in PROJECT-DIR, with `CABAL_DIR=WORK-DIR/cabal` (its config has no repository): `cabal --store-dir=WORK-DIR/store build --offline --builddir=WORK-DIR/dist --with-compiler=WORK-DIR/hc/ghc --with-hc-pkg=WORK-DIR/hc/ghc-pkg --disable-shared --disable-executable-dynamic --disable-library-profiling --disable-tests --disable-benchmarks --ghc-options=-no-link --ghc-options=-fplugin-trustworthy` and the plugin writing to `WORK-DIR/vhc/core` (one `--ghc-options` in quotes, with `\"` inside, as cabal's `splitArgs` reads it), then the CABAL-ARGs and `exe:EXE-NAME`. GHC never links, as (3). cabal's exe build is two GHC calls, compile then link; the plugin forces recompilation, so both export the exe's modules (the same files). Then the root, as (3): exactly one, else exit 2; compile into `WORK-DIR/vhc/obj`; link into `WORK-DIR/EXE-NAME`. stdout is cabal's; messages start with `trunk-cabal:`. Exit 0 done; 1 cabal failed or a `vhc-backend` diag; 2 as (4), and no root; a cabal status above 128 is passed on. Limits: dependencies are the boot packages only (a Hackage package built in the store would not get the plugin: M5); one exe per run; no `c-sources` or other C of the project (no per-package C library: M5); no Template Haskell (M5, M9); static only (the store has no `.dyn_hi`); each run builds everything again. No `trunk-check` rows, as (7). Tests: `tests/unit/trunk-cabal.ss` on `tests/run/cabal/hello/` (a library `Greet` and an exe `hello`, deps `base` only; `hello.stdout` is its output, for the coordinator's real runs): real cabal, GHC and plugin, offline, against GHC's global db, with the fake `SCHEME` of (8): two unit dirs and one root (the exe's `Main`, unit `hello-0.1-inplace-hello`), each tool's arguments, a stray `.vcore` gone, no exe linked by GHC, cabal's dir and store in WORK-DIR (a caller's `CABAL_DIR` unused), the project dir untouched, the shims, each failing step, a cabal failure, two roots (a library module `Main`), usage (a taken EXE-NAME, a relative `GHC_PKG`, `GHC` set to trunk-hc), a WORK-DIR that is not ours, the old exe gone after a failed run. (10) The root rule (amends D195 and D248): GHC puts `:Main.main` in unit `main` whatever the module's unit (`rOOT_MAIN`), and cabal compiles an exe with `-this-unit-id hello-0.1-inplace-hello`. The backend compared the name's unit with the module's, so `vhc-backend compile` failed on every cabal exe ("IR lint: top of another module"). Following GHC's rule is a bug fix, not a contract change: `root-main?` takes only the name, and the entry of `vhc-run --main` and `vhc-link` is `main::Main.main`. Programs in unit `main` are unchanged. A library module `Main` gets a `main::Main.main` too, and `vhc-run`/`vhc-link` have no duplicate-top check, so loading two such modules would let one silently redefine the other (GHC fails at link); trunk-cabal refuses two roots. Fixture: `tests/run/core/main/other-unit` (main/normal moved to unit `hello-0.1-inplace-hello`), run by both tools in `tests/unit/run-core.ss`. |
| D252 | The Core read cost: §14 items 10 and 22 decided for M3 (M3/S06.T06 and its review; details D176, D224 and D232; `make trunk-build`, D249). Human's decision (2026-12-09): option A. No product change. Sizes and RSS in MiB (the tools' "MB" is KiB/1024). (1) The rule (proposed in S06.T06, approved): keep option A (no Core format change, no `fasl` cache, so no `.vcache` file) if the read is under 25% of `trunk-build`'s compile CPU and no module needs more RSS than Classes did in M2; else build D224's cache. (2) `trunk-build`: six full `make trunk-build` runs of the three boot packages (sandbox, 2026-12-09, loads 0.9 to 4.6; relative only, D117). The read is 21.8, 22.4, 22.8, 22.9, 23.0 and 23.4% of the compile CPU (`timing-total`): 7417-8954 ms of 32477-41014 ms. Chez's compile is about 65% (64.7-65.9%). Peak RSS per package: `ghc-internal` 2450-2454 MiB, `base` 269-273 MiB, `ghc-prim` 52-53 MiB. Heaviest modules in the last run (read/lower/codegen/chez ms): `GHC.Internal.Classes` 3233/310/378/4027; `GHC.Internal.LanguageExtensions` (a 34.8 MiB `.vcore`; its `$cfrom` alone is 34 MB, §14 item 22) 985/21/6/239. (3) Per module: the coordinator compiled each heavy module alone (`vhc-backend compile --timings` on one `.vcore`, `--iface-dir` the objects of a fresh `trunk-build`, under `/usr/bin/time`, 2026-12-09; `.vcore` size, peak RSS, read ms): `GHC.Internal.Classes` 99.6 MiB, 2076 MiB, 2532 ms; `GHC.Internal.TH.Syntax` 38.9 MiB, 965 MiB, 935 ms; `GHC.Internal.LanguageExtensions` 34.8 MiB, 788 MiB, 772 ms; `GHC.Internal.Generics` 16.5 MiB, 383 MiB, 365 ms; `GHC.Internal.Heap.Closures` 16.4 MiB, 383 MiB, 359 ms. Classes alone in M2 took 2.03 GiB, about 2079 MiB (D224 (1)). So Classes is where it was, and every other module is under half of it. For the record, M2's peaks of the 11 primitive modules in one process: 2531 MiB (M2's final sandbox `run-check`, dbe7124, 2026-12-02), 2.49 GiB (D224's reference run), 2.47 GiB (D224's sandbox run). (4) Both parts of the rule hold: the read is under 25% in every run, and no module needs more RSS than Classes did in M2. Option A stays: Core stays text, read by `read-core` on each compile. (5) Option B (a per-file name table) and option C (shared types) change the format (D232 (1)): carried to M5, with (2) and (3) as the baseline. D224's cache design (`fasl` keyed by the `.vcore`'s hash) stays on file, not built. |
| D253 | `tools/boot-prune.sh`: removes what no tool reads from the boot store (M3/S06.T07c; §4 Boot-package export, §14 item 27; D173 (7); `docs/backend.md` "The boot store"). Human's choice (2026-12-09): P2, a separate script; `boot-export.sh` is not changed, since any change to it makes every export stamp stale (its sha is in the keys). (1) CLI: `tools/boot-prune.sh [-n] BOOT_DIR` (POSIX sh). `BOOT_DIR` is absolute and has only `A-Z a-z 0-9 / . _ + -` (else exit 2), since its paths go through `rm`. It runs `boot-export.sh verify` first, which writes nothing, and refuses when it fails (exit 1, nothing removed). `-n` lists each entry it would remove with its KB, and the total; it is read-only (verify writes nothing). A prune removes them, prints the MB freed, and runs verify again (exit 1 if that fails). Exit 0 done, 1 verify failed or a remove failed, 2 usage. `make boot-prune` (`BOOT_DIR`, `PRUNE_ARGS=-n`) builds the plugin first (verify checks its sha); its last line is `boot-prune: status N`, like the other store targets; not in `ci`. The human runs the prune; agents never do. (An agent ran `-n` once on the real store in S06.T07c: it stopped at verify, since the store was stale, and a full snapshot before and after showed no change.) (2) It removes: the contents of `src/ghc-9.14.1`, only when `src/.done` is a sha and `src/ghc-9.14.1-src.tar.xz` has that sha. The tree is moved to `src/.prune-old`, an empty dir takes its place, then `.prune-old` goes; so a killed run never leaves a half tree that `boot-source` would take as whole, and the next prune removes a leftover `.prune-old` (on any failure it says to run it again). The empty dir stays because verify's start wants it to be a dir, and `boot-source` extracts the tarball again when the tree's files are gone (same stamp, so no key changes). After a prune, re-export with `make boot-export`, which runs `boot-source` first, not with a `tools/boot-export.sh` step (a step would find the tree empty). A tree stamp: nothing in `src/` but a leftover `.prune-old`. It never follows a symlink: a symlinked `src`, tree, `dist`, `dist/<x>` or `dist/<x>/build` stays, and so does its target. It also removes, in `dist/*/build`, the object files (`*.o`, `*.o-boot`, `*.dyn_o`, `*.dyn_o-boot`, `*.p_o`, `*.p_o-boot`; a name with a newline is skipped) but the three verify checks (`GHC/Internal/Base.o`, `Dummy.o`, `Prelude.o`). Nothing reads the others: the trunk tools pass `-no-link`, and GHC reads only `.hi` files from a package. (3) It keeps: `core/`, `db/`, `obj/`, `pkg/`, `gen/`, `setup/`, `stamps/`, `logs/`, `check/`, `src/.done` and the tarball, and in `dist/` all but those objects: the `.a` files and `Setup` binaries (verify checks them), `.hi`, `.hi-boot`, `.dyn_hi` and `.p_hi` (interfaces), `include/` and `autogen/` (headers in the C library keys and `overlay-export.sh`'s flags), `vhc-modules`, `setup-config` and the configure outputs. (4) So verify still passes, and the keys of `trunk-build`, `trunk-check` and `run-check` don't change: they hash `.vcore` files, stamps and headers. A second prune removes nothing. On the store of 2026-12-02 it would remove the tree's contents (47 entries, 168 MB) and 546 objects (29 MB). (5) Rejected: P1, a `prune` step in `boot-export.sh` that also removes `setup/` and the `.a` files and makes verify accept a pruned store (about 285 MB, but a stamp churn and new verify rules). (6) The human's prune (2026-12-12, M3/S08), after a re-export of the store: 547 entries, 197.1 MB freed; `boot-check`, `trunk-build`, `trunk-check` (56 of 56) and `run-check` status 0. §14 item 27 is closed. |
| D254 | (Amended by D264: M4 adds `-C` and `--install-signal-handlers` with `-K`.) Minimal RTS options: `+RTS … -RTS`, `-s[<file>]`, `--info` (M3/S07.T01; §8.9, §11, §14 item 44; amends D241 (2) and (4), D247 (3), D251 (5) and (6); `docs/runtime.md` "Program arguments", "(vhc runtime rtsflags)", "(vhc runtime stats)" and "(vhc runtime entry)"; Note [RTS args] in `(vhc runtime rtsflags)`, Note [The -s report] in `(vhc runtime stats)`). Human's calls on the plan (2026-12-10): other options are errors; item 44 is M8 (`-K` M4, `-N` M12); the extras and divergences below are accepted, each divergence with its §11 line. (1) The split, GHC 9.14.1's `setupRtsFlags` (rts/RtsFlags.c): argv[0] stays with the program and is never looked at; `--RTS` is dropped and every later arg goes to the program; `--` is kept and stops the split; `+RTS` and `-RTS` switch mode and are dropped (a stray `-RTS` goes away; a `+RTS` with no `-RTS` runs to the end); any other arg goes to the RTS in a block, else to the program. `hs-main` does it first, right after `set-program-arguments!`, for `vhc-run --main` (argv from the tool) and vhc-link executables (argv from `/proc`), before setlocale, the natives or anything that reads argv: `split-program-arguments!` in `(vhc runtime rts)` builds the prog image (`getArgs`, `getProgName`, the prog name in messages) without the blocks and the full image (`getFullProgArgv`, `GHC.Environment.getFullArgs`) with them, as GHC's `setFullProgArgv` and `setProgArgv`. Other users (NAMEs mode, the tests) keep the lazy images with every arg. (2) The options, `procRtsOpts`: `-s` and `-sstderr` report on stderr, `-s<file>` in the file (the last `-s` wins); `--info` stops the parse; `-?` is an error with no message; an arg not starting with `-` is `unexpected RTS argument: X`; every other option is `unknown RTS option: X` (GHC's default branch). Each message goes out as `<prog>: MSG`; then `--info` prints and exits 0, an error prints GHC's usage lines (our options only, each `<prog>: LINE`) and exits 1, `-s` starts the stats; a file that `fopen(path, "w+")` can't open is `Can't open stats file F` and an empty line, the usage, exit 1. All before `main`. Rule: an error for every option outside the set, not D84's table, since nothing is silently ignored, checking each option against the user's guide belongs to the full §8.9, and no group A program passes RTS options (the bench passes only `-s<file>` and `--info`). (3) The `-s` text is GHC's `report_summary` (non-threaded): bytes allocated (`sstats-bytes`), max residency (`(bytes-allocated)` minus `(bytes-allocated 'static)` after each collection since the end of INIT, through a wrapped `collect-request-handler` and the `perform*GC` entries; only with a sample), MiB in use (`maximum-memory-bytes`), one `All` GC row (Chez's count, GC cpu and real since the end of INIT, so it equals the GC line; avg and max pause), then INIT, MUT, GC, EXIT, Total, `%GC`, `Alloc rate` and `Productivity`. CPU is `time-process`, elapsed is Chez's monotonic clock (it starts in `Sscheme_init`, about 1.25-1.57 ms after exec in a probe). Snapshots at the end of INIT (`hs-main`'s last step before `main`), the exit's start (before the flush) and the end (after it): INIT = init; MUT = (exit − init) − (g(exit) − g(init)); GC = g(end) − g(init); EXIT = (end − exit) − (g(end) − g(exit)); Total = end; g is Chez's GC time. They add up to Total. MUT cpu below 0 is 0 and a Total of 0 is 1 ns, as GHC. Lines with no Chez number are left out (bytes copied, slop, fragmentation), never written as 0. A file gets GHC's `initStatsFile` first line (each prog arg `'ARG' `, a `'` as `'\''`, `+RTS `, each RTS arg) at start; stderr gets no such line. The report goes to the file with `fwrite`, then `fclose`, or to fd 2 with `write(2)` and no prefix; write errors are dropped. (4) When: in `shutdownHaskellAndExit` and `shutdownHaskellAndSignal`, only when `fast` is 0, after the flush (`hs_exit_`): `main` returns, `exitWith`, an uncaught exception, 250 (after its message), a death by signal (the file is closed before the kill). Not on an internal error (a panic or a Chez error, also in the exit's flush), as GHC's `barf`: a `-s<file>` keeps only its first line. Not on an option error or `--info`. (5) `--info` is GHC's `printRtsInfo` format on stdout: `GHC RTS` YES, version 9.14.1, way `vhc` (one runtime; no `rts_` prefix so nothing takes it for a GHC way), x86_64-unknown-linux, word size 64, unregisterised NO, tables next to code NO, `-with-rtsopts` empty, I/O manager `none`. `bench-build`'s probe gets `vhc`. (6) Tests in `make ci`: `rt-rtsflags.ss` (the split, the parse, the texts, the bench's `rts_way` sed), `rt-stats.ss` (the exact text, commas, rounding, the 1 ns floor, `snapshots->summary`, the bench's INIT awk), `rt-rts.ss` (the in-process split, `-s` with a death by signal, `-s` with fast set writes nothing), `rt-ffi.ss` (`write-fd!`), `run-core.ss` (`main/rts-args` at both levels and linked; `-s<file>`, `-s`, exit-success, exit-failure, uncaught, killed, panic, `--info`, `-?`, an unknown option and a bad stats file through `vhc-run --main`, each report once and adding up to Total; `-s<file>` and `--info` through a linked exe), and `tests/run/main/RtsArgs` (GHC's output, `run-main-ghc.ss`; `trunk-check`). (7) Beyond the minimal set, accepted: `-?`, `-sstderr`, the `--` rule, the stats file's first line, the `%GC`, `Alloc rate` and `Productivity` lines. GHC divergences, each with a §11 line: tuning options are errors; `-with-rtsopts` and `GHCRTS` not read; every exe takes `-s<file>`; `getRTSStatsEnabled` 0 under `-s`; the `-s` content; the `--info` values; two `-s<file>` create only the last file. |
| D255 | Argument reps from the argument's own type, as GHC's `exprType` (M3/S07.T02; §7.3 "Lowering rules", "Argument reps"; within D203; Note [ANF and floats] in `(vhc backend lower)`). veritas's `Display` failed with `arg of unknown rep`: `(case …) ((case …) x)`, two `where`-bound `case` funs inlined by GHC's simple optimizer. The outer head is no var, so `lower-head-app` gives every arg an unknown slot, and `expr-rep` read only a var head. (1) Rule, `expr-rep`: a lambda with a value binder is lifted; a `let` has its body's rep (its binders in scope); else the app's head, found through `app` nodes only, with the rest of its type once the args are taken off (`inst-reps`, type args kept): a var (a con: its decl's rep when saturated, else lifted; else its TYPE, from a `let` or lambda binder on the way first, then the env), a `case` (its TYPE), a `cast` (the coercion's right type: `coercionRKind`), an `fcall` (its TYPE), a `let` (`(let b in f) a` is `let b in f a`), a lambda (its value binders take the value args in order; a type binder is bound to itself, never substituted, so its kind gives the rep, and a type arg next to it is only skipped; if the value args run out first, the app is a fun: lifted). A var found among those `let` and lambda binders with no args left has its binder's REP, which can tell where its TYPE can't (`y :: a`, `a :: TYPE r`). A literal, type or coercion head: none. A spine cast now gives its right type where the old code read the var's TYPE (none at a newtype). (2) No lifted fallback: since GHC dropped the let/app invariant (GHC.Core, Historical Note [The let/app invariant]), an app arg may be unlifted and not ok-for-speculation (`exprOkForSpeculation` is false for a non-var head), so a guess would thunk an `Int#`. (3) Still a loud error: a rep that depends on a type arg dropped at a lambda or `let` head (rep-polymorphic), a type family of kind `TYPE r`, an unbound type var. Core has no tick node (D162), so no tick head. (4) `lower-head-app`'s unknown slots (and those of an erased con with more args, `callee-slots` at a newtype, a type var or a spine cast, `lower-ucm-apply`) hid only these shapes, each the same error. Tests: `tests/lower/heads.vcore` (case heads at lifted, `Int#`, tuple and forall results; let head, let arg, an `Int#` let arg, a `rec` let head, two shadowing let heads, cast heads, lam heads, type lam heads, one where only the binder's REP tells), `tests/run/core/heads` (the values, an `Int#` let arg too; a lifted arg that divides by zero stays lazy), `tests/run/main/Heads` (`-O0` and `-O1`; `run-main.ss` checks its Core has a case-headed app as an arg of another, in `bump` and `render`). |
| D256 | Spike S2, M3 part (M3/S07.T04; `spikes/s2-trunk/`, its README, `sandbox.tsv`, `profile.tsv` and the reference files `reference.tsv`, `reference-profile.tsv` and `reference-variants.tsv`; §13 S2; D100, D117, D191 (6), D251 (5)). Method: `run.sh` drives `make bench-build` and `bench-run` for GHC `-O1` and for `tools/trunk-hc.sh` into one scratch dir, one `BENCH_OUT` and one `BENCH_BUILD_DIR` per compiler. All builds first (GHC, then trunk-hc; 3 each), then the runs program by program, GHC then VHC, each 1 warm-up and 5 runs in the program's measured mode (`slow`), pinned to one CPU. Finer rounds are not done: the runner's unit is one program's warm-up and runs, so a round per run would pay a warm-up each time. R per program is VHC `run_minus_init_s` / GHC `run_minus_init_s` of the same session and pin; the mean is geometric. That is `bench-report`'s definition; the spike's `rows.awk` computes it again and `run.sh` exits 1 if the two differ at 2 decimals. trunk-hc's `compile_s` is shown, never read as S (it includes GHC's frontend and code generation with the plugin, D251 (5)); `bench-report`'s S column is ignored. The runner takes INIT off, at most 0.5 s (D100): ours is 0.267–0.300 s (medians), under that cap since vfasl objects (D257), so all of it; GHC's is 0.000. Sandbox numbers, relative (D117); the human's reference run is folded in by M3/S07.T09. (1) R (full run, 2026-12-10, pinned, 5 runs, 3 builds, load 1.9 to 1.7): anna 5.53, infer 6.74, prolog 10.53, rewrite 23.28, veritas 7.95; geometric mean 9.38; `bench-report` gives the same (the cross-check passed). Every program is over R 5. RSS 194–484 MiB against GHC's 8–24 (rewrite 484 against 8). T03's single runs (before vfasl, with 0.12–0.18 s of start-up left in R): 6.2, 6.2, 11.1, 22.4, 8.8; 9.7. Reference machine (human, 2026-12-11, commit 3839a1d, pinned, `spikes/s07-reference.sh`; `reference.tsv`, GHC rows from the same session): R anna 5.71, infer 6.80, prolog 10.40, rewrite 23.49, veritas 7.87; geometric mean 9.43 (sandbox 9.38). INIT 0.259–0.276 s (medians; sandbox 0.267–0.300). RSS 195–484 MiB against GHC's 8–24. Same verdict: every program over R 5, the same order. No requirement on R at M3: it is M5's. (2) Profile method (M3/S07.T04b, `profile.sh`, `profile.tsv`): Chez's `compile-profile 'source` on the runtime libraries, in a scratch trunk root (`trunk-root.sh`: a fake checkout with its own runtime, tool and trunk objects; nothing of `build/` or the store touched). Chez counts an inlined copy of a runtime procedure only in code compiled with the profiler on, and registers counters only from plain fasl: so in that root the trunk objects and programs are compiled under the profiler too (a `scheme` wrapper) and written as plain fasl, not vfasl. A fasl object before the exe's runtime wraps `exit-handler` to dump the counters. Counts per runtime definition (calls, inlined ones included) are exact: two quick runs give the same dump, the `-s` report's own code aside; and they check each other (`force-thunk` = claims + evaluated, `apply1..3-slow` = `function-arity`, `pap1` = `apply1-slow`). GC, MUT and allocation from the unprofiled `+RTS -s` of (1), `run.sh` and `profile.sh` in the same scratch dir; with none (quick), the profiled run's, whose MUT is about 9–10% longer. Time shares are counts × D221 (2) and (4) unit costs (thunk forced 5.5 ns, evaluated 1.1, value 0.18; `apply1..4` 1.4, an over-application 6.4 for its two entries, `apply-fn` 9.5, table PAP 5, wrapper PAP 42), good to about a factor 1.5, summed against MUT; no path is charged twice. D222 gives no cost per primop: compares 1 ns and other primops 2 ns are assumptions, the least sure part. Generated code gets no counters (no source annotations from `compile-to-port`), nor do record constructors (thunks built but never forced). `case` dispatch shares are not measured here: sites are counted statically by K from `--dump-scheme`; dynamic counts need each module's dump compiled as a source file with the profiler on, M3/S07.T08's. (3) Results (full run, 2026-12-10, commit 062d58f, pinned, load 1.6 to 1.3; `run.sh` then `profile.sh` in one scratch dir, so shares are of the unprofiled MUT; `run.sh`'s rows in `sandbox-2.tsv`, geomean 9.31). GC 2.6–23.5% of MUT + GC (anna 15.2, infer 23.5, prolog 5.7, rewrite 2.6, veritas 5.1); allocation 1.9–12.1× GHC's (anna 5.0, infer 7.1, prolog 3.5, rewrite 12.1, veritas 1.9). Modelled, as % of MUT (anna, infer, prolog, rewrite, veritas): forcing 29.2, 45.6, 29.1, 44.6, 28.4 (first-time forces alone 19.9–38.2: the biggest part everywhere); eval/apply 5.7, 10.6, 8.5, 9.9, 2.7; PAPs 0.40, 0.03, 0.40, 0.71, 1.21; primops 1.9, 2.7, 3.3, 1.9, 2.0 (Int `+ -` 0.26, 0.02, 0.39, 0.04, 0.49); sum 37.2, 58.9, 41.4, 57.1, 34.3. On rewrite per run: `whnf` 13,389,453,763, `force-thunk` 7,644,301,447 (4,704,165,306 claims), `apply1` 2,679,055,178, `apply2` 2,040,084,467. Rewrite's 12× allocation is over plan §12's 10× line: an M5 finding, reported, not a stop. Quick runs (rewrite, `norm`, four runs, same counts each time; shares against the profiled MUT, 6.55–6.84 s): forcing 36.8–38.4%, eval/apply 8.8–9.2%, primops 1.6–1.7% (Int `+ -` 0.04%), sum 47.2–49.3% of MUT; GC 4.0–4.4%; record sites only on types with K ≤ 3. Reference machine (`reference-profile.tsv`, 2026-12-11, commit 3839a1d, pinned, `run.sh` then `profile.sh` in one scratch dir): the counts are the same (exact; three counts of `stats.sls` in prolog differ by 2–4) and so is the allocation (5.0, 7.1, 3.5, 12.1, 1.9×). Shares of its unprofiled MUT (16.6, 11.9, 17.2, 77.3, 15.2 s): GC 2.1–20.2% (anna 14.3, infer 20.2, prolog 5.0, rewrite 2.1, veritas 4.8); forcing 29.5, 42.7, 28.5, 39.1, 27.7 (first-time forces alone 20.1–33.5); eval/apply 5.7, 9.9, 8.3, 8.7, 2.7; PAPs 0.41, 0.03, 0.39, 0.62, 1.19; primops 2.0, 2.5, 3.3, 1.7, 1.9 (Int `+ -` 0.26, 0.02, 0.38, 0.04, 0.48); sum 37.5, 55.1, 40.5, 50.1, 33.5. Forcing is still the biggest part everywhere. Rewrite's and infer's shares are lower than the sandbox's: the counts and the unit costs are the same, and the reference MUT is longer (rewrite 77.3 against 67.8 s, infer 11.9 against 11.1). Allocation on rewrite (T04a data, `slow`): 253.4 GB against GHC's 21.0, 12×: an M5 finding, reported, not a stop. (4) For T06–T08, per program (anna, infer, prolog, rewrite, veritas): `apply-fn` calls past `apply4` 20,115, 203, 238, 3, 80,006; wrapper PAP builds 0 everywhere; Int `+ -` calls 21,926,906, 1,084,302, 32,639,042, 15,003,229, 36,460,855 (0.02–0.49% of MUT at an assumed 2 ns; 0.02–0.48% against the reference MUT); record sites with K ≥ 12: veritas `ITrm` K = 12 (121 sites, 243 tests) and `Attribute_Value` K = 24 (16 sites, 25 tests), anna `Flag` K = 15 (16 sites, 19 tests), none in the other three; chains are short (1.2–2.0 `eq?` tests per site). What they suggest, not decided here: item 32, only veritas and anna have big types and how often their sites run is unknown (T08 needs dynamic counts); item 33, forcing is the biggest modelled part (28–46% of MUT), so a level-3 runtime is the most likely to matter, rewrite and infer first; item 35, `apply-fn` and wrapper PAPs are under 0.01% of MUT, no gain in sight; item 36, Int `+ -` is under 0.5% of MUT, so `nowrap` can't reach 10% on group A. (5) Not changed: product code, the runner. `trunk-root.sh` serves T06–T08's variants (level 3, another runtime body, a build wrapper). Rejected: per-round interleaving through the runner; `perf` (Scheme code not symbolized; GC is in `-s`); a hand-counted runtime (the same counts, more work). |
| D257 | H10 measured at M3 (M3/S07.T05; `spikes/h10-startup/`; §13 H10, §14 item 1; D99, D100, D117). Method: `run.sh` on the sandbox, pinned to CPU 0, 20 runs and 5 builds, with `Hello` and `Heavy` (`printf`, `read`, `show`) built by `tools/trunk-hc.sh` and by `ghc -O1`, `rewrite` of group A, and an exe of the runtime objects only. Wall is `date +%s%N` around the process; INIT is T01's `+RTS -s`. **Start-up** (median): Hello 0.577 s wall, INIT 0.568 s; Heavy 0.580 s, 0.571; `rewrite` INIT 0.573 s; so over D100's 0.5 s, and the same for every program, because the closure is the same. `ghc -O1`: 0.003 s, INIT 0.000. The runtime alone: 0.040 s. Chez with an empty script: 0.033 s. The exe is 83.3 MB, RSS 161 MiB. **Closure** (D99): Hello 166 modules of the 508 in the store (165 of `ghc-internal`, none of `base`, `Main`), 82.8 MB; Heavy adds one `base` module; `rewrite` 167. The stage said about 550; there are 508 `.vbi`. **Where it goes** (a walk of the exe's fasl entries, one by one): reading 146,100 entries 425 ms, running them 79 ms, the runtime objects 4 ms, 52 collections (GC is not the driver). Seven modules are 254 ms: `GHC.Internal.Types` 86 ms (14 MB, 29k entries), `Classes` 64, `Foreign.C.Types` 27, `System.Posix.Types` 25, `Generics` 17, `Tuple` 16, `Heap.Closures` 14; Hello uses few of their bindings. The static scan over every `.vbi` is 14 ms and runs only in `vhc-run --main` and `vhc-link`, not at exe start. **vfasl per module object** (`vfasl-convert-file`): all 508 store objects convert in 9.0 s, 131 MB to 42 MB, 0 failures; Hello 0.268 s wall, INIT 0.258, exe 26.3 MB, RSS 179 MiB; Heavy 0.272 s; `rewrite` INIT 0.261 s; `vhc-link` 0.717 s to 0.340 s. Uncompressed vfasl: 0.238 s, 155 MB (the store 245 MB): not worth it. Whole-exe vfasl (planner's probe, not in the script): 0.34 s, 480 MiB RSS, 9 s and 1.9 GB per link: rejected. **Applied** (S07.T05b): `vhc-backend compile` compiles each module to `<M>.so.fasl.tmp`, converts it with `vfasl-convert-file` (compressed) to `<M>.so.tmp`, deletes the first and renames the second (`write-object!`), so every object (user modules, `trunk-hc`, `trunk-build`, tests) is vfasl. The conversion is timed in the `chez` phase (`--timings` keeps its columns). A failed conversion is an internal (or i/o) error of the file (exit 2, no new `.so`), not a fallback to plain fasl, which would hide a slow start-up. The runtime's objects (`build/obj`) stay plain fasl: Chez's library manager reads a library object's first entry for its recompile-info, and with `compile-imported-libraries` it quietly recompiled a vfasl library and wrote a plain one over it (the gain would be a few ms). The exe keeps its layout (plain runtime objects, vfasl module objects, a plain trailer). trunk-build's key needs no change: the backend's `.so` is in it, so the store rebuilds. run-check's key has the path, size and mtime of every `.so` of the build, the backend's too, so run-check recompiles its 11 modules as well. Bench exes built before stay plain until `make bench-build` runs again: the bench build stamp keys on the hc, its version and options, not on the objects (a cache: they still run). **Measured after** (full run on the vfasl store, `sandbox-vfasl.tsv`, pinned, 20 runs, 5 builds; the INIT figures are its medians; its H commit `af1a803-dirty` is the scripts at af1a803 plus T05b's uncommitted spike edits, committed as 8a2c905): Hello 0.271 s wall, INIT 0.262 s, exe 26.3 MB, RSS 171 MiB; Heavy INIT 0.259 s; `rewrite` INIT 0.267 s; the five group A programs on the trunk INIT 0.27 to 0.29 s (one run each; D256's 0.267 to 0.300 s are medians of the S2 full run): under D100's 0.5 s for every program measured. `vhc-link` 0.717 s to 0.337 s; D117 ratio 0.80 (ours 0.409 s against `ghc -O1` 0.330 s), and 1.91 (range 1.65 to 2.02) without the trial load, an estimate: still under 2. **Where the load goes now** (the walk, 3 runs; on a vfasl object an entry is a whole module, 166 entries; read is `S_vfasl` inside `fasl-read`, which unpacks the image, interns the symbols and fixes the code relocations, and run is the module's top-level init, so compare read + run): read 84 ms and run 131 ms against 425 and 79, 215 ms against 504; `Types` 33 ms, `Classes` 23, the seven biggest 88 ms (41%, 51% before), the other 159 modules 127 ms; the walk's total 0.22 s against 0.585 s. `make trunk-build`: `ghc-internal` 38.3 s of CPU, peak RSS 2.49 GB; `base` 4.1 s. `make trunk-check`: 56 of 56, peak RSS 189 MB (272 MB before). **D117, Hello from clean** (5 builds): `ghc -O1` 0.325 s; trunk-hc 1.147 s, of which the store check 0.264 s and GHC with the plugin 0.066 s (not ours), `vhc-backend compile` 0.069 s, `vhc-link` 0.717 s (the trial load is 0.538 s of it). Ours is 0.788 s: ratio 0.41 against the wanted 2. With vfasl 0.81; without the trial load (an estimate: the load timed in another process) 1.30; with both 1.82. **Decided** (human, 2026-12-10): (1) vfasl per module object is applied, as S07.T05b: `vhc-backend compile` writes the objects in vfasl form; D257 is amended by T05b with the result. (2) D117's compiler criterion is carried to M5/M8: the trial load is `vhc-link`'s safety check (it finds at link time what would make the exe fail at its start), and even both levers estimate 1.82, under 2; a fix needs the driver work (M8) and finer dead code elimination (§14 item 1). **Reference machine** (human, 2026-12-11, commit 3839a1d, clean, pinned to CPU 0, 20 runs and 5 builds, vfasl store; `spikes/h10-startup/reference.tsv`; the sandbox figures above are kept): Hello 0.265 s wall, INIT 0.255 s (range 0.252–0.263), exe 26.3 MB, RSS 172 MiB; Heavy 0.267 s, INIT 0.254 s; `rewrite` INIT 0.255 s (wall 6.74 s, `ghc -O1` 0.284 s); the runtime alone 0.039 s; `ghc -O1` Hello 0.0035 s, INIT 0.000. Chez with an empty script 0.032 s. Closure as in the sandbox: Hello 166 modules, Heavy and `rewrite` 167, 508 `.vbi` in the store (509 with `Main`); the static scan 13.5 ms. The walk: read 82 ms and run 126 ms (208 ms; sandbox 215), the seven biggest modules 86 ms; total 0.214 s. Every program is under D100's 0.5 s and above 0.25 s ("near"), as in the sandbox. **D117, Hello from clean** (5 builds): `ghc -O1` 0.325 s; trunk-hc 0.762 s; `vhc-backend compile` 0.070 s, `vhc-link` 0.329 s (ours 0.399 s); ratio 0.817 (range 0.801–0.827; sandbox 0.80); without the trial load 1.90 (range 1.84–1.94; sandbox 1.91, range 1.65–2.02), an estimate: under 2 in every build here, so it is firmer than in the sandbox. The conclusions stand: start-up met, D117's compiler criterion carried to M5/M8. |
| D258 | Spike S2, M3 runtime variants (M3/S07.T06; `spikes/s2-trunk/variants.sh`, its README "Variants (T06)"; §9.1, §14 items 33 and 36; D221 (3), D222 (3), D256). Method: one scratch trunk root per variant (`trunk-root.sh`: its own runtime, tool and trunk objects; nothing of `build/` or the store touched), built one at a time; the five built against each root with `make bench-build`, then run directly, not through `bench-run`. Round by round: every root runs each program once per round, the root order rotated each round; 1 untimed warm-up per root and program, 5 rounds, measured mode (`slow`), pinned to one CPU. Metric: wall minus INIT, at most 0.5 s off (the runner's `run_minus_init`); median, min and max per program and root. The baseline is an `l2` root built the same way, not `build/trunk-obj`, so only the variant differs. Took-effect checks, with S3's inline probe on each root (exit 2 if one fails): `l3`'s expansions have no checked `#2%` call (`l2`'s have some); at score 40 (`s40`, `nowrap`) fewer `primops-int` exports stay calls than in `l2` (24 against 36 at both levels); `nowrap`'s `+ -` inline with the no-wrap branch (`$fxx+`, `$fxx-`), and S3's edge test passes. The runtime `.so` bytes are info only (they move a little between builds of the same source). Bar: M2's, a stable gain of 10% or more on a program with disjoint ranges. (1) Item 33, the runtime at level 3 against level 2 (trunk objects and programs at level 3 in both). Full run (`spikes/s2-trunk/variants.sh`'s `variants.tsv`; 2026-12-10, commit 992651d, vfasl store; slow, 1 warm-up and 5 rounds, root order rotated, runs pinned to CPU 0, builds on 0–3; load 3.4 at the start, above the workflow's 3, and 1.2 at the end). `run_minus_init` medians, l2 → l3 (s): anna 20.77 → 18.82 (+9.4%), infer 15.67 → 15.14 (+3.4%), prolog 18.27 → 17.76 (+2.8%), rewrite 74.44 → 70.64 (+5.1%), veritas 16.08 → 15.09 (+6.2%); geometric mean +5.4%; no program's min–max ranges are disjoint. Under the bar: carried to M5 (coordinator, by the plan's bar); the runtime stays at level 2 and keeps its checks (§9.1). It agrees with D221 (3) (thunk3 5.5%, thunk8 13% on the micro kernels). anna's 9.4% is near the bar, with overlapping ranges: the human's reference run (M3/S07.T09) includes `variants.sh … l3` to confirm. **Reference machine** (human, 2026-12-11, commit 3839a1d, same method, pinned, builds on 0–3, load 1.0; `reference-variants.tsv`): l2 → l3 (s): anna 19.47 → 18.37 (+5.7%), infer 14.71 → 14.65 (+0.4%), prolog 18.31 → 16.78 (+8.3%), rewrite 79.22 → 74.54 (+5.9%), veritas 15.70 → 15.22 (+3.1%); geometric mean +4.7%. The ranges are disjoint on all programs but infer (the sandbox had none disjoint), but no gain reaches 10%: under the bar, the carry to M5 stands. anna's gain (5.7%) is no longer near the bar. Prolog is now the closest (+8.3%, disjoint ranges; sandbox +2.8%). The gains moved a lot between the two sessions (anna 9.4 to 5.7, prolog 2.8 to 8.3, infer 3.4 to 0.4), more than the ranges inside one session, so disjoint ranges in one session do not prove a repeatable gain. The carry stands. It still agrees with D221 (3). (2) Item 36, `nowrap` Int `+ -`: not measured; the profile's exact counts bound it (D256 (4)). Int `+ -` calls per run: anna 21.9M, infer 1.1M, prolog 32.6M, rewrite 15.0M, veritas 36.5M; against the unprofiled MUT (16.8, 11.1, 16.8, 67.8, 14.9 s) at most 0.2–4.9% even at 20 ns a call (far above D222's per-op costs; 0.2–4.8% against the reference MUT of D256 (3)), at most 0.05% at the 0.2 ns a call `nowrap` saves (D222 (3)). It can't reach the bar on group A: carried to M5, for Int-heavy programs of groups B and C (the human, 2026-12-10). `nowrap` keeps Int semantics: its fast branch takes only fixnum + fixnum, whose sum (in [−2^61, 2^61)) always fits in Int#, and gives what the wrap gives (S3's edge test). Its cost is `cp0-score-limit` 40 for the whole runtime build, which changes what else Chez inlines (`addIntC`, `addWordC`, `subIntC`, `subWordC`, `plusWord2`, `timesWord2`, `mulIntMayOflo`, `byteSwap32`, `uncheckedIShiftL`, `uncheckedIShiftL64`, `uncheckedIShiftRL`, `uncheckedIShiftRL64` inline at 40, not at 20); `whnf` and `apply` not checked): D222 and §14 item 36 reworded. `variants.sh` keeps `nowrap` and an `s40` control (today's runtime at score 40) for quick runs and later. (3) Score 40 alone (`s40`): not measured. (4) Rejected: runs through the runner (its unit is one program's warm-up and runs, D256); `nowrap` against `l2` alone (score and body mixed; S3 used a score control, here `s40`); S3's committed `nowrap` `primops-int.sls` (older than M3/S03.T01's carry, double-word and bit primops; the body is made at run time with `rt-edit.ss nowrap` from today's file); a `nowrap`/`s40` run on group A (the counts settle item 36). |
| D259 | Items 35 and 38 at M3: carried, no code (M3/S07.T07; `spikes/s6-compile/m3-expand.sh`, `m3-expand.tsv`, the README "M3: expand on the trunk store"; `spikes/s2-trunk/README.md`; §14 items 35 and 38; D221, D223, D256). (1) Item 35, by counts, no experiment: T04b's profile (D256) counts every call with 5 args or more (they all go through `apply-fn`; its `apply-list` count is the same) and every wrapper PAP (`pap-rest` builds them all), exact. Group A per run: `apply-fn` anna 20,115, infer 203, prolog 238, rewrite 3, veritas 80,006; `pap-rest` 0 on all. At D221's 9.5 ns and 42 ns that is 0.0011%, 0.00002%, 0.00001%, ~0 and 0.0051% of MUT (veritas 0.76 ms of 14.9 s). At 10× the unit cost the worst case is 0.05%, about 200× under the M2 bar. So `apply5`… and a bigger PAP table are not tried; carried to M5, to look again if group B makes such calls. (2) Item 38: `m3-expand.sh` captures each module with `vhc-backend compile --level 3 --dump-scheme --timings` against the trunk store (`--iface-dir build/trunk-obj`, read only), counts the `%rtd` uses and distinct uids (`prep.ss sizes`), then runs `passes.ss` (Chez's `#%$enable-pass-timing`, level 3, `cp0` default, the repo's runtime) on the dump, one fresh process per module and round. Sandbox, pinned to CPU 0, 3 runs (median). Pass timing made the M2 compiles 1.2× to 1.9× slower, but here the timed total is about the untimed backend `chez` phase (Classes 3980 timed against 3961 ms untimed), so each module has two shares: expand / timed total and expand / the untimed `chez` row (`expand-share-untimed`, which also includes the vfasl conversion, so it can only be smaller). The ceiling is the highest of both. Heavy set: `ghc-internal` Classes, TH.Syntax, Types, TH.Lift, Data.Data and `base` GHC.RTS.Flags, Data.Complex. Expand share: of the timed total (expand ms / total ms; in brackets, over the untimed `chez` row): Classes 6.98% (277.9 / 3979.8 ms; 7.02%), TH.Syntax 3.74% (104.3 / 2787.5; 3.37%), Types 3.38% (99.7 / 2949.6; 3.31%), TH.Lift 2.56% (54.6 / 2132.8; 2.62%), Data.Data 2.52% (24.3 / 965.2; 2.61%), GHC.RTS.Flags 3.03% (12.7 / 419.0; 3.38%), Data.Complex 2.46% (9.7 / 394.4; 2.65%); highest 7.02% (Classes, untimed); the set 4.28% (2026-12-10, load 1.0, a fresh trunk build; `m3-expand.tsv`). `%rtd` uses and distinct uids: Classes 92,970 / 87 (as at M2), TH.Syntax 10,267 / 223, Types 7,420 / 16, TH.Lift 1,288 / 210, Data.Data 729 / 36, GHC.RTS.Flags 3,067 / 35, Data.Complex 614 / 28. Caching by uid gives the same `.so` (D223), so it saves at most part of expand: under 10% on every module, so it is not tried. Whole trunk build (`modules.tsv` of the build of 2026-12-10): `chez` is about 73% of the summed module phases (30.6 s of 42.1 s; `ghc-internal` 27.3 s), so expand is about 2 to 5% of the module phases; D252 has `chez` at about 65% of the build's CPU, which makes expand 1.6 to 4.6% of it. Carried to M5: look again if a module's expand share passes 10%. (3) No runtime or codegen change. |
| D260 | Item 32 at M3: `case` dispatch on big types, carried (M3/S07.T08; `spikes/s2-trunk/profile.sh --gen`, `dispatch-counts.ss`, `dispatch.tsv`, the README "Dispatch counts (T08)"; §8.1, §14 item 32; D221, D256). Method: T04b's profiled trunk root (D256 (2)) with one more guarded edit of its copy of `write-object!`: the forms go through `s2-gen-forms` (defined by the root's `prof-launch.ss` wrapper). With `S2_GEN_PROFILE=1`, set only on the programs' build, it pretty-prints the forms to `X.gen.ss` next to the object and compiles the forms read back from it with annotations, so under `compile-profile 'source` every expression of the generated code gets a counter. The `.so` path, the `.vbi`, the runtime and the compile instance are unchanged, so `vhc-link` links as before. The text read back must be `equal?` to the forms. `dispatch-counts.ss` finds the record sites (`(cond [(eq? %r RTD) …] … [else …])` on `record-rtd`) in each `.gen.ss`, with K the type's record constructors from the tag tables (only those are in the chain or would be in a tag tree; nullary ones are fixnums), and per site takes dispatches D = count of the first test and failed tests F = the later tests' counts plus the `else` code's. Checks (exit 1): on every site, what reaches each test is what reached the one before minus its arm, the arms' counts sum to D, F ≤ tests × D; the quick run's two dumps are equal, generated code included. Shares of the unprofiled MUT (T04b's `R/stats`): chain cost F × 0.19 ns (D221 (1), predicted branches: a lower bound, no mispredicts); the most a tree saves on a site is max(0, F − D × (⌈log2 K⌉ − 1)) tests (`tree-bound`: ⌈log2 K⌉ compares plus a tag load against the chain); a worst case D × 2.8 ns (D221 (1)'s biggest tree gain per dispatch, skewed to the last con, 5.01 → 2.17); cross-check D on K ≥ 20 × D221 (1)'s 1.41 ns tree gain. A plain `profile.sh` gives T04b's counts unchanged. (1) Static (T04b's dumps, D256 (4); its `K` rows count all constructors): veritas `ITrm` (12 record constructors of 12) 121 sites, 103 with 1 test, 1 with 2, 2 with 3, then 15 with 5-11; `Attribute_Value` 3 records of 24 (16 sites, 1-2 tests); anna `Flag` 5 records of 15 (15 sites with 1 test, 1 with 4). So group A's only type with K ≥ 12 record constructors is `ITrm`, and none has K ≥ 20. Chains are short because codegen tests only the `case`'s own arms and `else` covers the rest. (2) Dynamic, full run (coordinator, 2026-12-10, slow mode, pinned, `dispatch.tsv`; shares of T04b's unprofiled MUT, anna 16.780 s, veritas 14.901 s; all checks pass): veritas 1,380,000 dispatches on K ≥ 12 (all `ITrm`), 3,440,000 failed tests (2.49 per dispatch); 12,360,005 record dispatches in all, 5,320,008 failed. Chain cost (predicted) 0.0068% of MUT over all record sites, 0.0044% on K ≥ 12; tree bound 220,000 tests, 0.0003%, from four late-skewed sites (top arm 100%; `Sub_Core3` ×2, `Build_Tm`, `Sub_Core1`); the busiest site (`Unparse`, 11 tests, 1,000,000 dispatches, 2,560,000 failed, top arm 44%) gives none. Worst case 0.23% (all record dispatches), 0.026% (K ≥ 12). anna: no K ≥ 12 dispatch (`Flag` 1,700 dispatches, 900 failed); 109,666,900 record dispatches, 80,920,700 failed; chain cost 0.092%, worst case 1.83%. Quick runs (`norm`) give the same picture (veritas exactly 1/5 of the counts). (3) Decision: far under the gates (chain cost ≥ 30% of MUT a stop-and-ask; a variant only if 1.5 × the tree bound ≥ 10% of MUT; even the worst case is under 2%), so the tag-in-rtd tree variant is not built and item 32 is carried to M5, to look again if bigger programs have long chains on hot paths; §8.1 holds. Rejected: recompiling the `--dump-scheme` text and re-linking it with `vhc-link` (rebuilds `write-object!`'s compile context by hand; a different compile instance); counters emitted by codegen (more code, and it changes the measured code). No runtime or codegen change. |
| D261 | `trunk-build` and `trunk-check` costs at the end of M3 (M3/S07.T09; sandbox, relative numbers (D117), commit 3839a1d, one run each; data in the stage's `plans/s07-t09-data/`; D252, D257). Method: `make trunk-build` into an empty `TRUNK_OBJ`, then `make trunk-check`, each under `/usr/bin/time -v`; load 1.4 at the start of the first, 1.5 at the second (not pinned; the sandbox, not the reference machine; the YCHR checkout is not the pinned commit, and the backend imports YCHR-generated ground types, so that may play a part in the 16% below: not checked). **trunk-build** (exit 0; 3 packages compiled, 508 of 508 modules ok): wall 53.55 s, user 50.08 s, sys 3.22 s (CPU 53.30 s), peak RSS 2,550,696 KB (2.43 GiB; the build's own table says 2490 MB for the biggest compile). Per package (the `unit` table: CPU, wall, peak RSS; its CPU is the sum of the backend's phase timers (`timing-total`), not rusage, and its RSS is that unit's `vhc-backend` process, `/usr/bin/time -f %M` in `run-compile` of `tools/trunk-build.ss`; the top-level peak RSS above is the `ghc-internal` compile): `ghc-internal` (266 modules) 44.45 s CPU, 44.76 s wall, 2490 MB; `base` (241) 4.76 s, 4.89 s, 259 MB; `ghc-prim` (1) 0.013 s, 0.085 s, 53 MB. The per-module columns summed (ms; read, lower, codegen, chez, iface): `ghc-internal` 8369, 2521, 1040, 31710, 705, in all 44.35 s; `base` 577, 221, 89, 3550, 122, in all 4.56 s; `ghc-prim` 0, 0, 0, 11, 2, in all 0.013 s. All packages: read 9.09 s, lower 2.76, codegen 1.17, chez 35.31, iface 0.87, driver 0.03: of the backend's phase CPU (49.22 s) chez is about 72% and read 18.5% (under D252's 25% rule). Chez was 65% in D252; it went up because, since T05b, the vfasl conversion is timed in the `chez` phase (D257; D259 says about 73%). The rest of the wall (about 4 s) is outside the package compiles (the log shows the checker, the plugin and the runtime seed). Against D257 (T05b's run): `ghc-internal` 38.3 s of CPU and `base` 4.1 s, peak 2.49 GB: now 16% and 16% more, the same peak. The runs were on different loads and unpinned; the cause is not looked for. **trunk-check** (exit 0; 56 of 56 ok: 28 programs at `O0` and at `O1`): wall 57.62 s, user 43.42 s, sys 13.86 s (CPU 57.28 s), peak RSS 193,844 KB (189 MB in its own line, the max of `vhc-backend` and `vhc-link`; D257: 189 MB). Per program, ms from `tc.log` (median, min–max over the 56): export 187 (87–423), compile 24 (15–82), link 383 (367–420), run 312.5 (289–411); the sums over the 56: export 10.8 s, compile 1.7 s, link 21.6 s, run 17.7 s. The exes are about 26.3 MB each (the MB column of `tc.log` rounds down MiB). The link is about 380 ms for each, as the closure is always about the same; `Show` at `O1` is the slowest export (423 ms) and `Show` at `O0` (82 ms) and at `O1` (81 ms) the slowest compiles, then `Lists` at `O1` (69 ms); `O0` and `O1` differ by less than 2% in total (link 10.74 s and 10.82 s, run 8.84 s and 8.81 s). The programs' total phases: read 147 ms, lower 54, codegen 16, chez 745, iface 692, driver 8. What it says: `trunk-build` is dominated by Chez's compile of `ghc-internal` and by its 2.5 GB peak; `trunk-check` by the link (each program loads the same 26 MB closure, D257), not by the programs' own compile. No decision changes. |
| D262 | M4 plan (goals/m4). Human's decision (2026-12-12, M4 breakdown): the plan approved, every recommendation accepted. Eight stages. Order: S01 (scheduler, S4) → S02 (async exceptions, `-K`) → S03 (STM), with S04 (finalizers, unreachable threads, deadlock, signals) in parallel with S05 (delimited continuations) after S02 (answer 9: provided S01.T02 adds every M4 thread-record field up front) → S06 (safe FFI, callbacks) → S07 (measurements) → S08 (close). The points the human answered one by one are D263 to D269. The other points are the breakdown's defaults, accepted as drafted (answer 8), by gap number: (6) `"wrapper"` and `"dynamic"` imports in M4; (8) the deadlock message and exit 1; (9) a full collection at deadlock; (10) the zero `siginfo_t` block (a §11 row when S04.T04 implements it); (12) `interruptible` is `safe`; (13) safe calls take pinned arrays; (14) `noDuplicate#` stays a no-op; (15) threads run in an empty continuation, confined to prims; (16) the quantum is 20 ms of monotonic time, with S4's tick count; (17) `-K` default 80%, `-K0` no limit, the portable variant unchecked; (18) the STM global lock is `disable-interrupts`; (19) exit without waiting for other threads; (20) flaky vendored tests; (21) the new roots; (22) `.vbi` and IR unchanged, record uids bumped. Text with each task. |
| D263 | The weak `ThreadId` of a resurrected thread (M4; §8.6; human's answer 1, option (a), 2026-12-12; decides D234 (10)). As GHC's order in `MarkWeak.c`: the collection that finds a blocked thread unreachable also kills every `Weak#` keyed on it, so `deRefWeak (mkWeakThreadId t)` is `Nothing` while t runs its handler. Cost: one `key-table` lookup per resurrected thread. No §11 row: this is GHC's behaviour. Option (b), alive until the thread is collected, would have needed one. Text in S04.T05. |
| D264 | `-C` and `--install-signal-handlers` in M4 (§8.9, §14 item 44; human's answer 2, gap 2, 2026-12-12; amends D84, which put `-C` in the tuning class, and D254). `-C<s>` sets the scheduler's quantum: 20 ms by default as GHC, 0 switches at every timer expiry; stored in `rtsflags` (S01.T03). `--install-signal-handlers=yes\|no` is parsed in M4 (D107 needs it, S04.T03). Every other option stays "unknown RTS option" until §14 item 44 (M8). conc007's `-H128M` and cont_stack_overflow's `-ki`, `-kc` and `-kb` are dropped from the vendored `.args`, with a note in `SOURCES.tsv` (D269). |
| D265 | The allocation limit in M4 (§8.3, §11; human's answer 3, gap 3, 2026-12-12; amends D236 (9) and D240 (3)). Checked at the same timer expiry as `-K` (S02.T06), with GHC's 100 KiB grace, fixed. `-xq` stays an error. `AllocationLimitExceeded` is found by name, a new root (D99). |
| D266 | The FFI completed in M4 (§8.7; human's answer 4, gap 5, with gap 6, 2026-12-12). `safe` and `interruptible` calls, `"wrapper"` and `"dynamic"` imports (S06.T03), and `foreign export ccall` stubs (S06.T04; conc021, conc039). The program's `.capi.c` is built into a library by `trunk-check`. |
| D267 | (By D270: the rule was run, the reference run was `near`, and the human decided; S became the IQR; the deciding config left out the allocation read.) S4's decision rule (§8.6, §13 S4; human's answer 5, gap 7, 2026-12-12; qualifies D93 and D126). The timer stays armed in every program unless it costs more than 2% of group A's geometric-mean R. On one machine that is the change in VHC's geometric-mean `run_minus_init`, since GHC's time is the same denominator. (1) The sandbox runs first. If the sandbox run is unreliable, or the result is within the noise of the threshold (`near`), the human runs `spikes/s4-timer/reference.sh` on a quiet machine, and that run's verdict decides, even if it is itself flagged unreliable; its E and S are reported, and `near` or `above` on it is a stop-and-ask. Coordinator's calls (M4/S01.T01a): sending `near` to the reference run, the rule for the reference run's verdict above, the reliability test and the deciding config. Reliable iff 5 rounds or more and the round-to-round spread of the paired effect is 2% or less; the load just before the rounds is reported (the scripts wait up to 20 min for it to go under 1), with a warning, but does not decide. The deciding config is `link`: T03's one-thread path (the monotonic clock read at each expiry, a new 20 ms slice when one is over) plus D125's stack check as a walk from `$current-stack-link`, with no capture. `arm`, `clock` and `walk` (a capture at each expiry) are reported for information. (2) Over the threshold: the fallback. The timer is armed at the second live thread (`fork#`), and the stack and allocation checks also run at every blocking primop and at `fork#` (S02.T05, S02.T06). (3) Either way it is a stop-and-ask with the numbers. |
| D268 | The second SIGINT (§8.7, §11; human's answer 6, gap 11, 2026-12-12). Corrected by the coordinator (M4/S01.T01a review): the draft's gap 11 premise was wrong; the human's choice, die by the signal, is GHC's. GHC: `runMainIO` installs base's SIGINT handler with `stg_sig_install sig STG_SIG_RST` (`GHC.Internal.TopHandler`, "the second ^C kills us for real"), which sets `SA_RESETHAND` (`rts/posix/Signals.c`), so the second SIGINT kills the process by the signal: status 130 in a shell, no flush. Exit 252 (`shutdown_handler`) is only for a SIGINT before `runMainIO` installs its handler. VHC: `stg_sig_install` with `STG_SIG_RST` resets SIGINT to `SIG_DFL` (`signal(2)` through `foreign-call`) when the runtime's Scheme handler runs, at Chez's next event check, not at delivery. Two differences, one §11 row: a second SIGINT that comes before that safe point (say, during a long C call) is not yet fatal; and there is no exit 252. |
| D269 | `tests/run/ghc/`, the vendored GHC tests (a test-layout contract; §4 M4 row; human's answer 7, gap 4, 2026-12-12). (1) The dir holds the `.hs` files unchanged, the testsuite's `.stdout` byte for byte, `.exit`, `.args` minus the dropped tuning flags (D264), the `.stderr` files regenerated natively with GHC 9.14.1, and `P/`. (2) Plus `SOURCES.tsv` (testsuite path, the `all.T` line, every change made) and GHC's testsuite `LICENSE`. (3) Two markers: `P.ignore-stdout` and `P.levels`. (4) `(tests run-main)` takes the program dir as a parameter, and `trunk-check` runs both dirs. (5) `tests/run/main/README.md`'s "No M4 features" rule becomes "concurrency programs go in `tests/run/ghc`". Rejected: mixing them into `tests/run/main`. Text in S01.T08. |
| D270 | Spike S4 done (M4/S01.T01b; `spikes/s4-timer/`, README "Result", `sandbox.tsv`, `reference.tsv`; §8.5, §8.6, §13 S4; human's decision 2026-12-15; amends D125; notes on D93, D126, D267; D108, D265). Method: group A's five programs built with `tools/trunk-hc.sh`; a hook object spliced after each exe's `#!` line reads `S4_TIMER`, so every config runs the same bytes (`base`, `arm`: a handler that only re-arms, `clock`: also reads the monotonic clock, `link`: also walks the stack segments from `$current-stack-link`, no capture, `walk`: captures and walks); slow mode, 1 warm-up and 10 rounds, the config order rotated each round, `BENCH_CPU=0`, commit 99d9182; metric `run_minus_init`, so a p% change of VHC's geometric mean is a p% change of the geometric-mean R (GHC's time is the same denominator). Two full runs: the sandbox (2026-12-12, load 0.61 before the rounds) and the human's reference run on a quiet machine (2026-12-14, load 0.43 to 0.61, Chez 10.4.1). (1) Tick rate: N = 20 x ticks per ms of `anna` = 4078848 (sandbox), 3967987 (reference); 204k to 315k ticks/ms over the programs (max/min 1.54 and 1.53); ms per slice at N, median per program 12.7 to 20.2 (collections do not tick, so some slices are longer). (2) Effect E per config, sandbox / reference: `link` (decides) +0.18% / +1.31%; for information `arm` +1.15% / -0.08%, `clock` -0.02% / +1.57%, `walk` +1.84% / +2.58%. S as first defined (the range of the paired per-round ratios): `link` 3.9 / 5.3, `arm` 6.0 / 6.5, `clock` 2.7 / 3.7, `walk` 1.9 / 5.9, so only the sandbox `walk` was reliable and `link` was `near` in both runs (D267). S changed (the coordinator's call, T01b): S is now the interquartile range (q3 - q1) of the paired per-round ratios, because single outliers blew up the range (prolog `base`, round 2 of the reference run: 23.8 s against 18.0 to 18.5 in the others); `rows.awk` keeps the range as an extra column. Recomputed, S (IQR) sandbox / reference: `link` 1.00 / 0.67, `arm` 1.03 / 1.04, `clock` 0.42 / 1.16, `walk` 1.01 / 0.97; all reliable; `link` `below` in both, `clock` `near` and `walk` `above` on the reference. The decision below was taken on the range numbers and stands; the IQR numbers are information, and S07 uses the IQR. Memory (sandbox / reference): RSS `link` -0.12% / +0.05%, `walk` +2.9% / +3.4%; GC time `link` +0.5% / -0.5%. Per program, reference run (median of the paired ratios): `arm` about 0 everywhere; `clock` / `link` `rewrite` +4.5% / +3.9% (above +3.2% / +1.4% in every round), `prolog` +2.7% / +2.7%, `infer` +1.4% / +1.3%, `anna` and `veritas` about 0; `walk` `rewrite` +7.2%. So the cost is the 10x check rate (an expiry every N/10 ticks, about 2 ms, with a clock read), not arming and not the walk. (3) Walk: 3 ns, 7 ns, 340 to 365 ns at depth 10^2, 10^4, 10^6 (1, 3, 126 segments), no allocation. `$continuation-stack-clength` is the used stack in words (1.01, 1.0001, 1.000001 per one-word frame); `$continuation-stack-length` is the allocated segment (485, 10529, 1018097 words in total), so D125 sums the first. The link walk plus the current segment's clength equals the capture's walk at every depth and in place (200 expiries, 0 differences). In place at depth 10^6 with N = 10^4, per expiry over base: re-arm only 0.3 to 1.9 us, link walk 0.3 to 2.1 us, capture 24.8 to 26.8 us, capture and walk 27.3 to 30.0 us: the capture is the cost, not the walk. (4) A one-shot continuation is not promoted by a walk and a collect (segment length and clength unchanged); resuming it gives the right result and it is then shot; a full `call/cc` on top promotes it. (5) The `collect-request-handler` (gc.ss): a `(collect)` inside it runs; it runs in a critical section (disable count 1) where a timer expiry does not fire until the handler is left; its continuation cannot be returned to ("cannot return to the collect-request-handler"); it must always collect: a handler that does not is called again within a few KiB (28, 28, 4, 15). D108's sequence works inside one handler call: collect, drain the guardian, register again through a helper, then a collection of "their generation" reports the object again, where "their generation" is the object's generation after the first collect (1), not the one just collected; a younger collection does not report it; an object still held in a local is not reported. The timer handler runs with disable count 0 and the timer off (not measured by the spike; from Chez `s/library.ss`, `(event)`, about line 1216). (6) Decision A (human, 2026-12-15; the reference `link` was `near`): the timer is armed in every program, one expiry per slice, as GHC's tick (D93, D126: the fallback is not used). The clock read, the `-K` walk and the allocation check (D265) run only at that expiry, not every N/10 ticks. T03 picks tick-count slices (N ticks, about 20 ms, from S4's calibration) or real-time slices (an OS interval timer through `register-signal-handler`, as GHC; poll/`EINTR` and S04's signals to be checked) in its plan. S07 re-measures with the real handler. The `link` config measured the clock read and the walk 10x more often than this, so it is an upper bound for option A. It also left out the allocation-limit counter read (D265), one read per expiry (the coordinator's call, T01a), which makes it slightly low, by a small amount next to the walk. The IQR is only round-to-round noise inside one run, and the two runs differ by more than their IQRs (`arm` +1.15 / -0.08, `clock` -0.02 / +1.57, `link` +0.18 / +1.31), so "reliable" is weaker than it sounds and S07 must not trust the IQR alone: it also compares against these runs. The sandbox run does not show the reference's pattern (`arm` cost more than `link` there), so the attribution to the check rate rests on the reference run. The reference cost per expiry (`link` over base: about 49 us on `rewrite`, 39 us on `prolog`, 18 us on `infer`, about 0 on `anna`) is 10 to 25 times the in-place micro's 0.3 to 2 us and is unexplained; no config separates the extra expiries from the clock read. It matters for `-C0` and many threads, not for option A; T03 and S07 should look. GHC 9.14.1, for comparison: an OS timer ticks every 10 ms of real time; `handle_tick` (`rts/Timer.c`) sets a context-switch flag every `ctxtSwitchTicks` = 2 ticks, and the thread sees it at its next heap check; `-K` is checked when the stack grows a chunk (`rts/Threads.c:553`); the allocation limit when a thread returns to the scheduler (`rts/Schedule.c:1135`); the timer is on all the time; the threaded RTS stops it after an idle GC, the non-threaded RTS (`doIdleGC` false, `rts/RtsFlags.c:181`) after `idleGCDelayTime` with no activity, without a GC (`rts/Timer.c`); GHC takes two ticks per 20 ms slice and the thread sees the flag once per slice. Amends D125 and §8.5: the stack check walks from `$current-stack-link` and adds the current segment's `$continuation-stack-clength`, in words, with no capture, at the one expiry per slice. Consequences: T02/T03 (one expiry per slice; with one runnable thread no capture), S02.T05 and S02.T06 (the `-K` walk and the allocation check at that expiry, not at blocking primops), S04.T02/T03 (the collect handler always collects and may not be returned to; D108's sequence in one call). |
| D271 | (Amended by D272: (5) `block!` takes the status code and sets it, `wake!` sets status running.) The scheduler kernel and program exit through the base handler (M4/S01.T02a, T02b; §8.6; amends D234 (2); notes on D93 and D247 (3); `docs/runtime.md` sections prims, entry, thread, control; Note [The switch] and Note [Windows in sched] in `(vhc runtime sched)`, Note [The empty continuation] in `(vhc runtime prims)`, Note [Program exit] in `(vhc runtime entry)`, Note [Running] in `(vhc backend run)`). Coordinator's calls on the plan and the reviews (2026-12-12 to 2026-12-15). (1) The empty continuation: every thread runs in an empty Chez continuation, through `run-in-empty-continuation` in prims: `call-in-continuation` of `$null-continuation` (internal), a `call/cc` base taken at the first call (portable). A thread never returns: it ends in `thread-exit!`, which jumps to the next thread; if the thunk returns, it is a Chez error. Only `call/1cc` captures a thread. Portable: the base holds the first caller's frames (`hs-main`'s in a program; in a tool, the tool thread's first suspension, kept for the life of the process: no exact D103 reachability, no stack limit, D126), and the thunk runs under a `with-exception-handler` that passes every raise to `base-exception-handler`, so raises go where the internal variant sends them. That wrap is the one `dynamic-wind` on purpose (two small winders per switch). (2) Uncaught raises: no handler of the caller is on a thread's stack, so a raise no `catch#` takes goes to `base-exception-handler`. Set it, don't parameterize it: a parameterize is undone in the empty continuation. `handle-uncaught! c fallback` (in control, since it needs `re-raise-update!` and sched can't import control): a Haskell exception in a forked thread gets the re-raise update with stop `#f`, then the thread ends with status died (17), silently, as GHC's RTS (`forkIO`'s `childHandler` prints in Haskell; a raw `fork#` child that raises prints nothing, checked with GHC 9.14.1). So no thunk stays blackholed by a dead thread (amends D234 (2)). Anything else goes to the fallback: a Chez error, a panic, a raise in the main thread, a raise with no thread current, a raise in the update. A base handler must never raise (internal: Chez's default handler stack is circular, so the raise calls it again; portable: the raise reaches the first forker's handlers), so each step that can raise is guarded. (3) Program exit: `hs-main` sets `base-exception-handler` to `handle-uncaught!` with Note [Program exit]'s rows as the fallback, then `run-main-thread!` switches the main thread out, queues it and starts it in an empty continuation like a forked thread. The rows and codes of D247 (3) are unchanged. New rows: a forked thread's uncaught Haskell exception (died, silent, the program goes on); a Chez error or a panic in any thread or in the scheduler (internal error, exit 2). `main`'s return runs `shutdownHaskellAndExit 0 0` as the main thread, unmasked. Before the flush the other runnable threads get one turn: the current thread yields once when the run queue is not empty (`exit-turn!` in rts), as GHC's `hs_exit` runs the flush in a new thread at the back of the run queue (`rts_evalIO`, `Schedule.c` `appendToRunQueue`). Then they are dropped, not waited for (gap 19, GHC's `exitScheduler`). The same holds for `topHandler`'s exits. Kept difference: on the 250 path (no `runMainIO`, core tests only) the reset empties the run queue before the flush, so queued threads get no turn. Until S04.T03, a program whose threads all block stops with "internal error: …: no threads to run", exit 2 (M3 raised `BlockedIndefinitelyOnMVar` at once). (4) Tools: the tool's thread is the main thread and never starts in an empty continuation. vhc-run's NAMEs mode sets `base-exception-handler` before the first NAME: a forked Haskell exception ends the thread silently; anything else is "vhc-run: internal error: TEXT", exit 2. A test that forks sets it too. `reset-haskell-state!` calls `reset-scheduler!` first: the main thread is current again (a main that is not current is taken as switched out), the run queue is emptied and its threads dropped, the timer is off. (5) The switch: the thread record has every M4 field (`cont`, `blocked-on`, `wake-value`, `pending`, `blackhole`, `metacont`, `wake-at`, `fd`, `locked?`; uid `vhc:thread-2`; `handler-frame` gets the metacontinuation depth, uid `vhc:handler-frame-2`). `wake-value` is what a waker hands a blocked thread (GHC writes it on the TSO's stack); `switch-in!` passes it to `cont` and clears it. `locked?` is GHC's `TSO_LOCKED`, set by `forkOn#`. The switch moves the update-list head, errno and the allocation counter; mask, handlers, trec, pending and metacont are read through `(current-thread)`, which is `#f` while the scheduler runs. The run queue is FIFO; `yield#` goes to the back; the child of `fork#` inherits the mask (GHC). The scheduler holds strongly only the run queue, and the main thread weakly (D103, D107). Windows: `disable-interrupts`/`enable-interrupts` pairs, never `with-interrupts-disabled`; `suspend!` and `block!` need a disable count of exactly 1; nothing in a window raises. `switch-in!` arms the timer (`arm-timer!`; the D267 switch is `timer-wanted?`, the quantum 0 until S01.T03). `fork#` sets `context-switch?` (GHC's `context_switch`): the child runs at a later switch, not at once. (6) The idle rule: any idle loop of the scheduler (sleepers and IO waiters, S01.T06; the collection, detection and signal wait, S04.T03) runs in an empty continuation too. Else the last blocked thread's frames stay reachable through `$current-stack-link`, and S04's guardian never reports it (a silent D103 failure). (7) Differences from GHC kept: `main`'s `ThreadId` is 1; `fork#` switches at the next timer expiry, not at the next heap check; a Chez error in a forked thread ends the program (exit 2). |
| D272 | (Amended by D273: (8) from S01.T05 another forcer of a shared thunk blocks on it, no `<<loop>>`.) Blocking `MVar#` (M4/S01.T04; §8.3, §8.6, §11; amends D231, D234 (8), D271 (5); `docs/runtime.md` sections mvar and thread; Note [MVar queue] in `(vhc runtime mvar)`, Note [Windows in sched] in `(vhc runtime sched)`). Coordinator's calls on the plan (2026-12-15). (1) The protocol is GHC 9.14.1's (`rts/PrimOps.cmm` `stg_takeMVarzh`, `stg_putMVarzh`, `stg_readMVarzh` and the try forms; `rts/Threads.c` `tryWakeupThread`). Each `MVar#` has one intrusive FIFO queue of waiter records (GHC's `StgMVarTSOQueue`: thread, kind, a put's value). An empty `MVar#`'s queue holds readers and takers, readers first; a full one's holds putters. `readMVar#` on empty pushes at the front, so one put wakes the readers newest first, then the first taker: GHC's order, checked with GHC 9.14.1 (three readers and a taker wake as r3, r2, r1, t); do not make it FIFO. A take on a full `MVar#` does the first putter's put (the `MVar#` stays full). A put on an empty one wakes every reader at the head, then hands the value to the first taker (the `MVar#` stays empty); with no taker it stores the value. Woken threads go to the back of the run queue and the waker keeps running. A woken thread got its value already, so nothing can take it first (no barging); takers and putters are served FIFO. The try forms never block but wake others the same way. Status: `takeMVar#` and `putMVar#` block with 1 (`BlockedOnMVar`), `readMVar#` with 14 (`BlockedOnMVarRead`). (2) `block!` takes the status code and sets the `status` field with `blocked-on`; `wake!` sets 0 (amends D271 (5)). So `threadStatus#` reads the field, and later block reasons (S01.T05, T06, S02, S03) pass their own code; S01.T07 reads the field, not `blocked-on`. `wake!`'s "not blocked" error turns interrupts fully on before it raises, as it may come from inside a caller's window. (3) `blocked-on` holds the thread's own waiter, which points to the `MVar#` (GHC's `block_info` and `_link`). A waiter is live while its thread's `blocked-on` is that waiter; a walk drops the others. Only the tool reset leaves a stale one (`reset-scheduler!` clears main's `blocked-on`). (4) `remove-from-mvar-queue! t` (GHC's `removeFromMVarBlockedQueue`), for S02's `throwTo`, lands now: interrupts off; if `t`'s waiter is live it is unlinked for real (a put's value dropped) and the result is `#t`, `t` stays blocked and the caller wakes it; else `#f`, the op already committed. A tombstone would keep the thread reachable through a live `MVar#` and hide a later deadlock (D103). The unlink is O(n) in the `MVar#`'s queue (it scans for the predecessor), where GHC's tombstone is O(1); a `prev` field would make it O(1) if S02 or S06 workloads need it. (5) Windows (D109, D236 (2)): each primop body is one `disable-interrupts`/`enable-interrupts` pair; `block!` is called last, in tail position, with the count at exactly 1 and the waiter already queued. Nothing in a window raises. So an `MVar#` primop must not be called with interrupts off. (6) D103: only the `MVar#`'s queue holds a blocked thread (thread, waiter and `MVar#` form a cycle the collector drops whole); a test checks a thread blocked on its own `MVar#` is collected, in both variants. (7) Until S04.T03 a deadlock is not found: sched's `no-runnable!` raises a Chez error. A program stops with "internal error", exit 2 (GHC: `BlockedIndefinitelyOnMVar`, exit 1). In vhc-run, if main blocks last the NAME prints `*** exception: ...` and vhc-run resets; if a forked thread blocks last it is "vhc-run: internal error", exit 2. `raise-blocked-on-mvar` stays, unused until S04. The three deadlock rows of `tests/run/core/mvar` (`takeEmptyCaught`, `putFullCaught`, `takeEmpty`; GHC gives `Dflt`, `Dflt` and the uncaught `BlockedIndefinitelyOnMVar`) move to S04.T03. control's `maskTake` raises with `raiseIO#` instead of an empty take (the same output, GHC's too). (8) Kept for later: a forked thread blocked in a reachable `MVar#` survives a tool reset and can run in a later NAME (tools only); until S01.T05, a thread blocked inside a shared thunk makes another forcer see `<<loop>>`. |
| D273 | Blackholes per thread, waiters, the wake at update (M4/S01.T05; §8.2, §8.6; amends D272 (8); D89, D103, D109; `docs/runtime.md` sections thunk and thread; Note [Blackholes and waiters] in `(vhc runtime thunk)`, Note [The switch] in `(vhc runtime sched)`, Note [The re-raise update] in `(vhc runtime control)`). Coordinator's calls on the plan (2026-12-15). (1) The `blackhole` record (uid `vhc:blackhole`, field `owner`) moves to `(vhc runtime thread)`; `new-thread!` gives every thread its own, owned by it. `the-blackhole` stays the name the claim writes and the update tests, now a top-level variable of thunk that is `set!` (not exported: Chez can't export an assigned variable); `current-blackhole` reads it, `switch-blackhole!` sets it. sched's `switch-in!` and `reset-scheduler!` set the thread's; `switch-out!` sets a private blackhole with owner `#f`, so the variable never pins a thread that is not running (D103). The window shapes are unchanged (`rt-window.ss` passes as it is). Hot path: no measurable cost (force of a fresh `thunk1`, 5·10⁶ forces, 15 rounds, two copies each compiled in memory at level 2; medians before 8.34/8.42 ns, after 8.22/8.30 ns internal; before 8.32/8.40, after 8.32/8.28 portable). (2) A force of a thunk being evaluated (`force-slow`, which reads `code` again in a window): our own blackhole, or a waiters record holding it, is `NonTermination` as before (GHC blocks on itself and finds the loop at GC); another thread's makes the first forcer put a `blackhole-waiters` record (GHC's `BLOCKING_QUEUE`: the owner's blackhole and the newest waiter) in `code`, allocated then (D89). Each forcer pushes its waiter (GHC's `MSG_BLACKHOLE`) at the head and blocks with status 2; its `blocked-on` is the waiter, live while it stays so (as D272 (3)). Before blocking, the owner moves to the front of the run queue when it is runnable and queued (GHC's `messageBlackHole` → `promoteInRunQueue`). A woken forcer forces again: the value, the re-raise code (it raises the same payload), or a new owner's blackhole (it blocks again). Blocking with a caller's window open, or with no current thread, is a Chez error, raised with interrupts fully on. (3) The wake: the update's state test sees a waiters record and wakes it after the writes, outside the window; `re-raise-update!` accepts the thread's own blackhole or a waiters record, does each thunk's read and write in its own `disable-interrupts`/`enable-interrupts` window (D109 tier 2: a switch between them could let waiters in that the write would drop) and wakes the waiters after it. So `catch#`, `catchSTM#`, vhc-run's uncaught path and `handle-uncaught!` (a forked thread that dies) all wake them. `wake-thunk-waiters!` walks the waiters in one window, newest first (GHC's `wakeBlockingQueue`: checked with GHC 9.14.1, three waiters wake D, C, B), skipping stale ones; woken threads go to the back of the run queue. Both orders, and the promote, are in `tests/run/core/blackhole`, checked with GHC 9.14.1 at `-O0` and `-O1`. (4) Orphans (coordinator's call; no GHC equivalent): a blackhole whose owner is `#f` (claimed with no thread current), finished or died gives `NonTermination` instead of a hang. It arises only after a Chez error, a panic or a tool's escape. It helps new forcers only: waiters already queued when such an owner died without the re-raise update are never woken (S04's deadlock detection finds them). (5) thunk can't import sched, so `force-slow` blocks and the wake wakes through two hooks, set by sched at load (`set-blackhole-hooks!`); their defaults are a Chez error. (6) For S02: `remove-from-blackhole-queue! t` (GHC's `removeFromQueues` for `BlockedOnBlackHole`) lands now, shaped like D272 (4); a freeze over a waiters record must call `wake-thunk-waiters!` after its write (GHC's `raiseAsync`); `force-slow` forces again whatever the wake value is, so an async exception for a thread blocked on a blackhole is raised in or right after `block!`. For S04: blocking needs the disable count at exactly 1, so Haskell code run from a handler (a collect-request handler, a finalizer callback) that forces a thunk another thread evaluates gets a Chez error, not a block. (7) Kept differences: forcing one's own blackhole raises at once; a deadlock through blackholes is the "no threads to run" error until S04 (GHC: `NonTermination` from the GC); a thread dropped by a tool reset while it holds a thunk leaves the thunk blocked for others (the run ends in "no threads to run", where it used to be `<<loop>>`); GHC's lazy blackholing, `WHITEHOLE` and the owner's blocking-queue list are not ported (one capability, eager blackholing). |


## Appendix A. Parked: the GHC path

GHC as frontend (it stops after desugaring) and our backend, packaged as
a product that requires a GHC installation. Parked by D32: building it
alongside the Chez path is not reasonable, and it serves neither the
installation experience nor the YCHR research. It would have given
Hackage compatibility, GHC's diagnostics and tooling for free; its
compile speedup would have been bounded by GHC's frontend time (§2.2).

The analysis below was verified against the GHC 9.14.1 and Cabal 3.16.1
sources (2026-11-09) and is kept so that it does not have to be redone.

### A.1 User interface and artifacts (D31)

**Entry point.** `vhc-ghc`, a GHC-compatible shim, used as
`cabal -w vhc-ghc --with-hc-pkg <real ghc-pkg>`. Cabal must call our
program, not GHC with a plugin: GHC must not run its simplifier or code
generator (THC's model, a wrapper around a normal cabal build, does not
fit). A `vhc build` / `vhc run` wrapper that sets these flags is an
optional convenience.

| Cabal asks for | `vhc-ghc` does |
|---|---|
| `--info`, `--numeric-version`, `--supported-languages`, … | Forwards to the real GHC 9.14.1, with overrides below |
| Compiling Haskell modules (`--make` or one-shot) | The GHC API driver: GHC's frontend, then our backend |
| C sources, `Setup.hs`, preprocessors | Delegates to the real GHC |
| Linking an executable | Concatenation (below) |
| Any flag or mode it does not recognize | **Fails loudly**; never guesses |

`--info` overrides: GHC is reported as not dynamic and without
`-dynamic-too`, so Cabal builds only the static way (no `.dyn_hi`, no
`ghc -shared`). This interacts with Template Haskell (A.2).

**Per module, the driver** typechecks, writes the `.hi` directly from the
typechecker's output (GHC's `-fno-code -fwrite-interface` path,
`mkIfaceTc`), desugars, and runs our backend. The `.hi` needs no
unfoldings: downstream modules only go through GHC's frontend, which
never inlines. GHC's recompilation check only sees the frontend half, so
the driver also checks our backend-half fingerprints itself, and recompiles a
dependent when they changed even if GHC considers it up to date.

**Artifacts live inside the files Cabal already installs.** Cabal
installs only the `.hi` files and the library archives
(`Distribution.Simple.GHC.installLib`), so anything written next to them
would be lost for dependencies in the store.

- **Backend half of the interface** (§9.2): an **extensible field** of
  the `.hi` (`GHC.Iface.Ext.Fields`), ignored by GHC. It must stay small:
  GHC reads the whole `.hi` and copies every extensible field when it
  loads an interface, so the field costs GHC frontend time for each
  importing module.
- **Chez objects**: each `<odir>/M.o` is a **genuine native relocatable
  object** (ELF on Linux, Mach-O on macOS) with no symbols and one
  non-allocated section holding the Chez object. Each blob carries a
  header (module, unit, length), so blobs can still be separated after
  `ld -r` merges same-named sections. Cabal then builds
  `libHS<unit>.a` with the real `ar`, and `strip` and `ld -r` work
  unmodified. The objects are produced by our own minimal ELF / Mach-O
  writer, not by running `cc` for each module (process start-up would
  cost too much on projects with many small modules).

The only Cabal behaviour relied on is that it archives `<odir>/<M>.o`
and installs the archive and the `.hi` files. Tool redirection through
`--info` (`ar`, `ld`, `strip` command) is not needed.

**Executables.** When Cabal links an executable, `vhc-ghc` reads the
archives of the transitive closure and separates the members carrying
the VHC section from real C objects (cbits). It concatenates the Chez
objects into one program file (Chez accepts concatenated object files)
plus a launcher, and links the C objects into a shared library loaded
with `load-shared-object`. The executable does not depend on the cabal
store at run time.

**Robustness against Cabal upgrades:**

1. Only the static way is built (above).
2. `vhc-ghc` rejects anything it does not recognize.
3. A declared supported range of cabal-install versions (3.16 to the
   latest), with a CI matrix that builds fixture projects with each.
4. Spike S8 (below) before building the driver.

Spike S8:

| Id | Question | Decides |
|---|---|---|
| S8 (GHC-path version; reinstated, adapted, in §13) | **Cabal integration**: prototype `vhc-ghc` plus the minimal ELF / Mach-O object writer on cabal-install 3.16. Builds a package with dependencies in the store, a package with cbits, with `library-stripping` on (the default) and `library-for-ghci` on. Checks that the VHC section survives `strip --strip-unneeded`, `ld -r` and macOS `ar -s`, and that only the static way is built | D31 |

### A.2 Template Haskell

GHC runs splices with its own interpreter. In 9.14.1, bytecode can be
generated from interfaces only for **home-package** modules
(`-fprefer-byte-code`, `-fbyte-code-and-object-code`,
`-fwrite-if-simplified-core`); external packages need GHC native code
(`.gbc` files and bytecode libraries exist only after the 9.14 fork).
The installed GHC is dynamic, so its internal interpreter needs the
dynamic way, against the static-only choice of A.1.

Building GHC native code for every library would destroy S. The
candidate was a **Chez Scheme `iserv`** (`-fexternal-interpreter -pgmi
vhc-iserv`) implementing GHC's `GHCi.Message` protocol: `LoadObj` /
`LoadArchive` load our wrapped objects, `LookupClosure` /
`LookupSymbol` map names to our values through a handle table,
`CreateBCOs` passes the splice expression as GHC bytecode (interpreted
in Scheme; THC shows a GHC bytecode interpreter outside GHC is
feasible), and `RunTH` runs the splice with reification callbacks to
GHC. The server side (`GHCi.Server`, `GHCi.Run`, `GHCi.TH`) is ordinary
Haskell in the `ghci` package, compiled by VHC itself.
