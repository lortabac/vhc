SCHEME ?= scheme
YCHR ?= ychr
YCHR_DIR ?= /home/lorenzo/Development/ychr
GHC ?= ghc
# The ghc-pkg next to $(GHC) (ghc-9.14.1 gives ghc-pkg-9.14.1), else
# ghc-pkg. For the boot export and tests/unit/plugin.ss.
ifeq ($(origin GHC_PKG),undefined)
GHC_PKG := $(shell . tools/boot-lib.sh && ghc_pkg_of '$(GHC)')
endif
CABAL ?= cabal
TIMEOUT ?= timeout -k 10
BUILD_TIMEOUT ?= 600
# Per test pass. The main pass takes about 5 min here, more than 10 on
# the 2-core CI runner.
TEST_TIMEOUT ?= 1200
GEN_TIMEOUT ?= 120
CHECK_TIMEOUT ?= 300
PLUGIN_TIMEOUT ?= 900
# The boot targets' caps, in seconds: boot-source (a download and an
# extract), boot-export (all its steps: 3 h), and boot-check (each of
# the verify and the check).
BOOT_SOURCE_TIMEOUT ?= 900
BOOT_EXPORT_TIMEOUT ?= 10800
BOOT_CHECK_TIMEOUT ?= 1800
# run-check's cap for the whole run, in seconds.
RUN_CHECK_TIMEOUT ?= 1800
# trunk-build's caps, in seconds: the whole run, and one package's
# compile.
TRUNK_BUILD_TIMEOUT ?= 14400
TRUNK_COMPILE_TIMEOUT ?= 7200
# trunk-check's cap for the whole run, in seconds: enough for 253 rows
# (tests/run/main's 70, tests/run/ghc's batch 1's 38, batch 2's 85,
# batch 3's 18, batch 4's 20, batch 5's 12 and batch 6's 10) where
# each step takes up to its cap (120 + 120 + 60 + 60 s; the C stubs
# share the link's cap).
# TRUNK_CHECK_KEEP=1 keeps the executables of ok rows (else deleted:
# about 26 MB each).
TRUNK_CHECK_TIMEOUT ?= 91080
TRUNK_CHECK_KEEP ?=
# Setup build -j for the boot packages.
BOOT_JOBS ?= 8
# The tools/boot-export.sh step boot-export runs (all: every step).
BOOT_STEP ?= all
VHC_GHC_SRC ?=
export VHC_GHC_SRC

# The boot package export lives in BOOT_DIR. It must be absolute and
# have no space, quote, colon, semicolon or backslash. BOOT_DIR_CHECK
# below gives the early error; the scripts check it again, with
# VHC_GHC_SRC and VHC_PLUGIN (check_path in tools/boot-lib.sh).
# make clean deletes all of build/. A toolchain change (see toolchain)
# deletes build/ except build/boot (the default BOOT_DIR; another dir
# under build/ goes), build/bench/cabal and build/bench/out: the boot
# steps' own keys (GHC version, plugin sha, the scripts' sha, ...) say
# what runs again. A worktree can share the
# main checkout's with BOOT_DIR=/abs/path.
#   make boot-check   first tools/boot-export.sh verify: every step up
#                     to date and each core/<unit> holds exactly its
#                     registered modules. Then it reads, prints+compares
#                     and lints every .vcore under $(BOOT_DIR)/core, one
#                     file at a time. Prints a table per unit, writes
#                     $(BOOT_DIR)/check/modules.tsv and diags.txt. The
#                     tool exits 0 all ok, 1 a diag or a .error file, 2
#                     a problem file or a tool problem. A failed verify
#                     is 2 too. Make fails on any non-zero (always as 2),
#                     so the last line is "boot-check: status N" (the
#                     real code). Builds the plugin first (its sha is
#                     in the keys verify checks). Not in ci.
#   make boot-prune   removes what no tool reads (see the target).
#                     PRUNE_ARGS=-n only lists. Not in ci.
#   make extid-sweep  checks that every vanilla/classop extid of $(BOOT_DIR)/core
#                     names a top binder of its module's .vcore (see the
#                     target). Run it after a re-export. Not in ci.
#   make run-check    runs tests/run/hs on the 11 primitive modules
#                     of $(BOOT_DIR)/core (see the target). Not in ci.
#   make trunk-build  compiles every package of $(BOOT_DIR)/core into
#                     $(TRUNK_OBJ), in dependency order (see the
#                     target). Not in ci.
#   make trunk-check  runs the programs of tests/run/main and tests/run/ghc
#                     as executables against $(TRUNK_OBJ) (see the
#                     target). Not in ci.
#   make boot-source  gets the GHC 9.14.1 source into $(BOOT_DIR)/src:
#                     VHC_GHC_SRC=tarball or tree; else a tree stamp in
#                     src/.done is used again; a sha stamp with the
#                     tarball gone in src/ is an error; with no stamp
#                     and no tarball it downloads the pinned tarball. Checks sha256,
#                     writes src/.done.
#   make boot-export  boot-source, then tools/boot-export.sh all:
#                     genprim, ghc-internal configure, and ghc-internal,
#                     ghc-prim and base built with the plugin into
#                     $(BOOT_DIR)/core/<unit> and registered in
#                     $(BOOT_DIR)/db. A step whose stamp is current says
#                     "up to date"; a new plugin .so runs the three
#                     package steps again. BOOT_JOBS=N for -j.
#                     BOOT_STEP=ghc-prim (any step) runs one step and
#                     what it needs. Logs in $(BOOT_DIR)/logs. GHC_PKG
#                     must be $(GHC)'s. Not in ci.
BOOT_DIR ?= $(CURDIR)/build/boot
# GHC's preprocessed primops.txt, from the boot export's genprim step.
# make gen-primops reads it; tests/unit/primop-table.ss uses it when it
# exists (VHC_PRIMOPS_TXT).
PRIMOPS_TXT ?= $(BOOT_DIR)/gen/primops.txt
define BOOT_DIR_CHECK
case '$(BOOT_DIR)' in \
  /*) ;; \
  *) echo "error: BOOT_DIR must be absolute: $(BOOT_DIR)" >&2; exit 2;; \
esac; \
case '$(BOOT_DIR)' in \
  *[\ \'\":\;\\]*) echo "error: BOOT_DIR has a space, quote, colon, semicolon or backslash" >&2; exit 2;; \
esac
endef

# Source root is the repo root. Object roots are all under build/, so
# nothing is written into YCHR_DIR. "src::obj" is a (src . obj) pair; a
# single "dir" means source and object in the same dir.
#   .::build/obj            our sources, objects in build/obj
#   build/gen               generated sources and their objects
#   $(YCHR_DIR)/scheme::build/ychr-rt   YCHR runtime, objects in build/ychr-rt
# Paths must not have spaces, colons or quotes. bin/vhc-check uses the
# same three roots.
LIBDIRS := .::build/obj:build/gen:$(YCHR_DIR)/scheme::build/ychr-rt
CHEZ := $(SCHEME) --libdirs '$(LIBDIRS)' --libexts .sls

# The variant of (vhc runtime prims) (docs/runtime.md): empty or 0 is
# internal, 1 is portable. The build writes it to
# build/gen/vhc/runtime/config.sls (tools/rts-config.sh). A flip
# recompiles prims and its users. The build also writes
# build/gen/vhc/runtime/platform.sls, the C constants of the runtime
# (tools/rts-platform.sh): from $(BOOT_DIR) when it has a store, else
# the committed values.
VHC_PORTABLE_RTS ?=
ifneq ($(filter-out 0 1,$(VHC_PORTABLE_RTS))$(word 2,$(VHC_PORTABLE_RTS)),)
$(error VHC_PORTABLE_RTS must be empty, 0 or 1: $(VHC_PORTABLE_RTS))
endif
RTS_VARIANT := $(if $(filter 1,$(VHC_PORTABLE_RTS)),portable,internal)

# GNU make has no **, so use find.
SLS := $(sort $(shell find vhc checker tests/sample -name '*.sls' 2>/dev/null)) \
       $(wildcard tests/*.sls)

# .chr files. chr/ is shared: every group sees it. A group is checker/,
# vhc/chr or any dir named chr under tests/. The file name is the module
# name, and module names must be unique (tools/gen-types.sh checks). Generated
# libraries are (ychr ground-types NAME), under build/gen. Every .chr
# file gets one, so checker.chr (no chr_types) gives an empty one.
CHR_GROUPS := checker vhc/chr $(sort $(shell find tests -type d -name chr 2>/dev/null))
CHR := $(wildcard chr/*.chr) $(foreach g,$(CHR_GROUPS),$(wildcard $(g)/*.chr))
GEN_LIBS := $(foreach f,$(CHR),'(ychr ground-types $(basename $(notdir $(f))))')

# This group is also compiled to a CHR program, (ychr generated
# $(CHR_PROG)). Its host functions come from (checker hosts).
CHR_PROG := checker
GEN_PROGS := '(ychr generated $(CHR_PROG))'

.PHONY: all build tools toolchain plugin test check print-check-typed print-check-runtime ci clean bench-check bench-core bench-fetch bench-build bench-run bench-record bench-step0 bench-report bench-import boot-check boot-prune run-check trunk-build trunk-check extid-sweep boot-source boot-export gen-primops gen-vcore-fixtures

all: build

tools:
	@SCHEME='$(SCHEME)' YCHR='$(YCHR)' YCHR_DIR='$(YCHR_DIR)' \
	  GHC='$(GHC)' CABAL='$(CABAL)' sh tools/check-tools.sh

# Cleans build/ when a tool changed (build/.toolchain). build and plugin
# both need it, so it is its own step: neither wipes what the other made.
# Only build/boot, build/bench/cabal and build/bench/out stay (a YCHR
# commit doesn't touch them): the boot steps' keys decide what runs
# again; cabal's store is split per GHC; the TSV files name their hc.
# make clean removes them too.
toolchain: tools
	@new=$$(SCHEME='$(SCHEME)' YCHR='$(YCHR)' YCHR_DIR='$(YCHR_DIR)' \
	  GHC='$(GHC)' CABAL='$(CABAL)' sh tools/check-tools.sh --stamp); \
	old=$$(cat build/.toolchain 2>/dev/null); \
	if [ "$$new" != "$$old" ]; then \
	  if [ -n "$$old" ]; then \
	    echo "toolchain changed: cleaning build/ except build/boot," \
	      "build/bench/cabal and build/bench/out"; \
	  fi; \
	  if [ -d build ]; then \
	    find build -mindepth 1 -maxdepth 1 ! -name boot ! -name bench \
	      -exec rm -rf {} + || exit 1; \
	  fi; \
	  if [ -d build/bench ]; then \
	    find build/bench -mindepth 1 -maxdepth 1 ! -name cabal ! -name out \
	      -exec rm -rf {} + || exit 1; \
	  fi; \
	  mkdir -p build; echo "$$new" > build/.toolchain; \
	fi

# Chez only compiles what is stale, so this runs every time.
build: toolchain
	@mkdir -p build/obj build/gen build/ychr-rt
	@sh tools/rts-config.sh $(RTS_VARIANT) build/gen/vhc/runtime/config.sls
	@sh tools/rts-platform.sh '$(BOOT_DIR)' build/gen/vhc/runtime/platform.sls
	YCHR='$(YCHR)' TIMEOUT='$(TIMEOUT)' GEN_TIMEOUT='$(GEN_TIMEOUT)' \
	  sh tools/gen-types.sh --program $(CHR_PROG) \
	  --import '(only (checker hosts) vhc_log vhc_symbol_text vhc_int_text)' \
	  build/gen chr $(CHR_GROUPS)
	VHC_OBJ_DIR= $(TIMEOUT) $(BUILD_TIMEOUT) $(CHEZ) --compile-imported-libraries \
	  --optimize-level 2 --program tools/build.ss $(SLS) '(ychr runtime)' $(GEN_LIBS) \
	  $(GEN_PROGS)

# The Core exporter plugin (plugin/), built by cabal into
# build/plugin/dist and copied to build/plugin/libvhc-export.so. Cabal
# gets its own CABAL_DIR under build/ (and no CABAL_CONFIG), so it skips
# the user's config and writes nothing outside build/. Boot packages
# only, so --offline works. Cabal is quick when nothing changed, so this
# runs every time.
PLUGIN_CABAL_DIR := $(CURDIR)/build/plugin/cabal
plugin: toolchain
	@mkdir -p build/plugin
	cd plugin && env -u CABAL_CONFIG CABAL_DIR='$(PLUGIN_CABAL_DIR)' \
	  $(TIMEOUT) $(PLUGIN_TIMEOUT) \
	  '$(CABAL)' build --offline --with-compiler='$(GHC)' \
	  --builddir='$(CURDIR)/build/plugin/dist' lib:vhc-export
	@so=$$(find build/plugin/dist -name 'libHSvhc-export-*-ghc*.so'); \
	n=$$(printf '%s\n' "$$so" | grep -c .); \
	if [ "$$n" -ne 1 ]; then \
	  echo "error: want one plugin .so in build/plugin/dist, found $$n (try make clean)" >&2; \
	  exit 1; \
	fi; \
	cmp -s "$$so" build/plugin/libvhc-export.so || cp -f "$$so" build/plugin/libvhc-export.so

# TESTS: test files to run instead of all of tests/unit, e.g.
# make test TESTS=tests/unit/std.ss
# UPDATE_GOLDEN=1 rewrites the Core goldens (tests/core/golden), e.g.
# make test TESTS=tests/unit/export.ss UPDATE_GOLDEN=1
# Not ?=, so the environment can't turn on update mode by accident.
UPDATE_GOLDEN =
# The tests/unit/rt-*.ss files run twice: against the variant of the
# build, then (when that is internal) against portable. The second
# pass has its own trees, build/portable/obj and build/portable/gen,
# so it never writes over build/obj. Both passes always run.
# The portable pass has no build/gen: --compile-imported-libraries
# could rebuild a .so there against build/portable/obj.
RT_TESTS = $(if $(TESTS),$(filter tests/unit/rt-%,$(patsubst ./%,%,$(TESTS))),$(sort $(wildcard tests/unit/rt-*.ss)))
LIBDIRS_PORTABLE := .::build/portable/obj:build/portable/gen:$(YCHR_DIR)/scheme::build/ychr-rt
TEST_ENV = SCHEME='$(SCHEME)' GHC='$(GHC)' GHC_PKG='$(GHC_PKG)' CABAL='$(CABAL)' UPDATE_GOLDEN='$(UPDATE_GOLDEN)' \
  YCHR_DIR='$(YCHR_DIR)' YCHR='$(YCHR)' \
  TIMEOUT='$(TIMEOUT)' GEN_TIMEOUT='$(GEN_TIMEOUT)' \
  VHC_PRIMOPS_TXT='$(PRIMOPS_TXT)' VHC_BOOT_DIR='$(BOOT_DIR)'
test: build plugin
	st=0; \
	$(TEST_ENV) VHC_LIBDIRS='$(LIBDIRS)' VHC_RTS_VARIANT='$(RTS_VARIANT)' \
	  $(TIMEOUT) $(TEST_TIMEOUT) $(CHEZ) \
	  --program tests/run.ss $(TESTS) || st=1; \
	$(if $(and $(filter internal,$(RTS_VARIANT)),$(RT_TESTS)), \
	echo "-- portable pass: $(RT_TESTS)"; \
	echo "-- libdirs: $(LIBDIRS_PORTABLE)"; \
	mkdir -p build/portable/obj && \
	sh tools/rts-config.sh portable build/portable/gen/vhc/runtime/config.sls && \
	sh tools/rts-platform.sh '$(BOOT_DIR)' build/portable/gen/vhc/runtime/platform.sls && \
	VHC_OBJ_DIR=build/portable/obj $(TIMEOUT) $(BUILD_TIMEOUT) \
	  $(SCHEME) --libdirs '$(LIBDIRS_PORTABLE)' --libexts .sls \
	  --compile-imported-libraries --optimize-level 2 --program tools/build.ss \
	  $(filter vhc/runtime%,$(SLS)) tests/harness.sls tests/unit-util.sls tests/rt-util.sls && \
	$(TEST_ENV) VHC_LIBDIRS='$(LIBDIRS_PORTABLE)' VHC_RTS_VARIANT=portable \
	  $(TIMEOUT) $(TEST_TIMEOUT) $(SCHEME) --libdirs '$(LIBDIRS_PORTABLE)' --libexts .sls \
	  --program tests/run.ss $(RT_TESTS) || st=1;) \
	exit $$st

# Extra flags for vhc-check, e.g. CHECK_FLAGS=--no-types.
CHECK_FLAGS ?=

# Runs the checker (spec §2.3, The driver). It is the required check:
# make ci runs it. Calls $(SCHEME), not the shebang, so make SCHEME=...
# works.
# Two runs. The typed list is explicit: a new typed dir or file must be
# added to CHECK_TYPED here (tests/unit/self-typing.ss fails if a .sls
# is in neither list). vhc/runtime is checked with --no-types: lifted
# Haskell values are untyped there. vhc/runtime/prims.sls (Chez
# internals), vhc/runtime/exception.sls (define-condition-type) and the
# umbrella vhc/runtime.sls (re-exports) are trusted libraries: the
# checker drops them, like vhc/std.sls in the typed run. CHECK_FLAGS
# goes to the typed run only: the runtime run already has --no-types.
CHECK_TYPED := checker tests/sample vhc/chr vhc/core vhc/backend vhc/std.sls vhc/match.sls \
               vhc/cli.sls
CHECK_RUNTIME := $(sort $(shell find vhc/runtime -name '.*' -prune -o -name '*.sls' -print 2>/dev/null)) \
                 $(wildcard vhc/runtime.sls)

check: build
	$(TIMEOUT) $(CHECK_TIMEOUT) $(SCHEME) --script bin/vhc-check $(CHECK_FLAGS) \
	  $(CHECK_TYPED)
	$(if $(CHECK_RUNTIME),$(TIMEOUT) $(CHECK_TIMEOUT) $(SCHEME) --script bin/vhc-check --no-types \
	  $(CHECK_RUNTIME))

# For the tests: the two lists, one per line.
print-check-typed:
	@printf '%s\n' $(CHECK_TYPED)
print-check-runtime:
	@printf '%s\n' $(CHECK_RUNTIME)

ci: build plugin test check

# The code explorer (code-explorer/docs/spec.md): a separate tool in this
# repo. Its sources are not in SLS or CHECK_TYPED, so make build and make
# check never see them: the targets below are its own (D13). make ci does
# not run them, and they do not run make ci.
EXPLORER_DIR := code-explorer
# The libraries. bin/explore.ss is a program, not a library: tools/build.ss
# refuses one. The second wildcard is tests/*.sls, not everything under
# tests: fixtures (tests/fixtures/…) are in neither this list nor
# EXPLORER_TYPED, so the build and the typed check never pick them up
# (spec §12).
EXPLORER_SLS := $(sort $(wildcard $(EXPLORER_DIR)/*.sls) \
                       $(wildcard $(EXPLORER_DIR)/tests/*.sls))
# The files the checker gets. Files, never a dir: it takes every .sls under
# a dir it is given, fixtures included.
EXPLORER_TYPED := $(EXPLORER_SLS)
# Its own .chr group: the page schema, cx_page (spec §10). Not in
# CHR_GROUPS, so VHC's build never generates it and a broken cx_*.chr cannot
# break make ci; the gen-types.sh call below passes it (D27).
EXPLORER_CHR := $(EXPLORER_DIR)/chr
# The pages: index.html, tree.html, src/, assets/.
EXPLORER_OUT := build/explorer
# The file list, from git ls-files. Not under EXPLORER_OUT: the run
# removes that dir.
EXPLORER_FILES := build/explorer-files.txt
# The style sheet, the script and the script's tests. The generator copies
# the style sheet and the script into assets/; explorer-script-test runs the
# tests (spec §9, §10, §12).
EXPLORER_WEB := $(EXPLORER_DIR)/web
# The script's tests. Named files, not a directory: node --test exits 0 when
# a pattern matches nothing, which would be a silent pass (D16).
EXPLORER_SCRIPT_TESTS := $(sort $(wildcard $(EXPLORER_WEB)/test/*.test.js))
# A run over the whole repo takes under 10 seconds (spec §13, D12).
EXPLORER_TIMEOUT ?= 60

.PHONY: explorer explorer-build explorer-check explorer-test explorer-script-test explorer-ci

# Builds the explorer's libraries, into build/obj with the rest: Chez writes
# no .so next to a source. The gen-types.sh call is build's with the
# explorer's group added, and it must keep all of it: gen-types.sh removes
# the libraries of the groups it isn't given, and every program but
# --program's. Keep it in step with build.
explorer-build: build
	YCHR='$(YCHR)' TIMEOUT='$(TIMEOUT)' GEN_TIMEOUT='$(GEN_TIMEOUT)' \
	  sh tools/gen-types.sh --program $(CHR_PROG) \
	  --import '(only (checker hosts) vhc_log vhc_symbol_text vhc_int_text)' \
	  build/gen chr $(CHR_GROUPS) $(EXPLORER_CHR)
	VHC_OBJ_DIR= $(TIMEOUT) $(BUILD_TIMEOUT) $(CHEZ) --compile-imported-libraries \
	  --optimize-level 2 --program tools/build.ss $(EXPLORER_SLS)

# The Scheme-checker on the explorer's sources (spec §11). bin/vhc-check
# finds the signature tables and the schema dir from its own path.
explorer-check: explorer-build
	$(TIMEOUT) $(CHECK_TIMEOUT) $(SCHEME) --script bin/vhc-check $(EXPLORER_TYPED)

# The explorer's Scheme tests. code-explorer/tests/run.ss has tests/run.ss's
# shape; it needs $(CHEZ)'s library paths, like test does. Two of the tests
# run the generator again (spec §12): the smoke test on this repo, and the
# golden page test on the fixture tree.
# A test can't see make's variables, so these five are passed the way test
# passes TEST_ENV to VHC's suite: SCHEME and VHC_LIBDIRS rebuild $(CHEZ),
# TIMEOUT and EXPLORER_TIMEOUT cap the two runs as explorer's recipe does (so
# a hung run is one failure in $(EXPLORER_TIMEOUT) s, not a suite killed at
# $(TEST_TIMEOUT)), and UPDATE_GOLDEN reaches the golden test like it reaches
# the Core goldens: make explorer-test UPDATE_GOLDEN=1.
explorer-test: explorer-build
	SCHEME='$(SCHEME)' VHC_LIBDIRS='$(LIBDIRS)' \
	  TIMEOUT='$(TIMEOUT)' EXPLORER_TIMEOUT='$(EXPLORER_TIMEOUT)' \
	  UPDATE_GOLDEN='$(UPDATE_GOLDEN)' \
	  $(TIMEOUT) $(TEST_TIMEOUT) $(CHEZ) --program $(EXPLORER_DIR)/tests/run.ss

# The script's tests (spec §12, D16): node --check on the script, node --test
# on its logic. No packages, no browser, no build: it reads code-explorer/web
# as it is. A missing node is an error, not a skip: CI installs it (§11).
# At least two passing tests are wanted: node counts one entry per test file
# even when the file holds no cases, so 1 is what an empty file gives.
explorer-script-test:
	@command -v node >/dev/null 2>&1 || \
	  { echo 'error: node not found: make explorer-ci runs the script tests (spec §12, D16)' >&2; exit 1; }
	@if [ -z '$(EXPLORER_SCRIPT_TESTS)' ]; then \
	  echo 'error: no script tests: $(EXPLORER_WEB)/test/*.test.js' >&2; exit 1; fi
	node --check $(EXPLORER_WEB)/script.js
	@out=$$($(TIMEOUT) $(TEST_TIMEOUT) node --test $(EXPLORER_SCRIPT_TESTS) 2>&1); st=$$?; \
	  printf '%s\n' "$$out"; \
	  [ $$st -eq 0 ] || exit $$st; \
	  passed=$$(printf '%s\n' "$$out" | sed -n 's/^# pass \([0-9][0-9]*\)$$/\1/p'); \
	  if [ -z "$$passed" ] || [ "$$passed" -lt 2 ]; then \
	    echo 'error: node --test reported no passing test (spec §12, D16)' >&2; \
	    exit 1; \
	  fi

# Writes $(EXPLORER_OUT) (spec §2). The list comes from git, with
# core.quotePath=false so a path with a non-ASCII byte is written as it is:
# git would otherwise C-quote it, and the page would take the quoted name.
# The old output goes first, so no page of a file that is gone stays. Prints
# the entry page and the unresolved count. $(CHEZ) sets the library paths, and
# the generator compiles nothing.
explorer: explorer-build
	git -c core.quotePath=false ls-files > $(EXPLORER_FILES)
	rm -rf $(EXPLORER_OUT)
	$(TIMEOUT) $(EXPLORER_TIMEOUT) $(CHEZ) \
	  --program $(EXPLORER_DIR)/bin/explore.ss . $(EXPLORER_FILES) $(EXPLORER_OUT)

# What CI runs for the explorer (spec §11, §12). Not in ci (D13).
explorer-ci: explorer-check explorer-test explorer-script-test

# Times the checker against Chez compiling the same files (spec §2.1,
# H5; D155). Not in ci: it is slow and its numbers need an idle
# machine. Prints a report on stdout; scratch in build/bench.
BENCH_RUNS ?= 5
BENCH_PATHS ?= $(CHECK_TYPED)
BENCH_COMPILE ?= 1
BENCH_TIMEOUT ?= 900
bench-check: build
	SCHEME='$(SCHEME)' VHC_LIBDIRS='$(LIBDIRS)' BENCH_RUNS='$(BENCH_RUNS)' \
	  BENCH_COMPILE='$(BENCH_COMPILE)' \
	  $(TIMEOUT) $(BENCH_TIMEOUT) $(CHEZ) --program tools/bench-check.ss $(BENCH_PATHS)

# Reader/printer throughput on a 20 MB synthetic module (M1/S02.T08).
# Not in ci. Writes only under build/spikes/core-size. RUNS: rounds.
CORE_SIZE_TIMEOUT ?= 600
CORE_SIZE_BYTES ?=
CORE_SIZE_OUT ?= build/spikes/core-size/big.vcore
bench-core: build
	$(TIMEOUT) $(CORE_SIZE_TIMEOUT) $(SCHEME) --script spikes/core-size/gen-big.ss $(CORE_SIZE_OUT) $(CORE_SIZE_BYTES)
	RUNS='$(RUNS)' $(TIMEOUT) $(CORE_SIZE_TIMEOUT) $(CHEZ) --program spikes/core-size/run.ss $(CORE_SIZE_OUT)

# The benchmark suite (bench/README.md, spec §2.4). Not in ci: runs are
# long and their numbers need an idle machine. GROUP is a dir under
# bench/ (a, b, c, smoke). PROGS="p1 p2" picks programs (default: all).
# Each target is tools/bench-suite.sh VERB GROUP PROGS, VERB the target
# name without bench-. bench-fetch (cabal update, then the dependencies
# into BENCH_CABAL_DIR's store; for group b first the upstream tarballs,
# then bench-import) is the only network step: the coordinator runs it,
# agents never; BENCH_OFFLINE=1 makes it refuse.
# BENCH_JOBS=N also times each build with -jN. BENCH_RUNS and
# BENCH_TIMEOUT are bench-check's (above). Here BENCH_TIMEOUT caps each
# build or run of one program. BENCH_MODE empty: each program's measured
# mode (the first line of its args). bench-step0: timing builds with
# -ddump-timings, in their own build root and output dir (step0/), never
# a B row (bench/README.md, "Step 0").
# SCHEME, BOOT_DIR, TRUNK_OBJ and VHC_PLUGIN are for
# BENCH_HC=tools/trunk-hc.sh (docs/backend.md "trunk-hc").
GROUP ?=
PROGS ?=
BENCH_HC ?= $(GHC)
BENCH_HC_OPTS ?= -O1
BENCH_BUILD_RUNS ?= 3
BENCH_MODE ?=
BENCH_OUT ?= build/bench/out
BENCH_CABAL_DIR ?= $(CURDIR)/build/bench/cabal
BENCH_RUN_PREFIX ?=
BENCH_REF ?=
BENCH_OFFLINE ?=
BENCH_JOBS ?=
BENCH_FETCH_TIMEOUT ?= 3600
BENCH_TARGETS := bench-fetch bench-build bench-run bench-record bench-step0 bench-report
$(BENCH_TARGETS):
	@BENCH_HC='$(BENCH_HC)' BENCH_HC_OPTS='$(BENCH_HC_OPTS)' \
	  BENCH_BUILD_RUNS='$(BENCH_BUILD_RUNS)' BENCH_RUNS='$(BENCH_RUNS)' \
	  BENCH_MODE='$(BENCH_MODE)' BENCH_TIMEOUT='$(BENCH_TIMEOUT)' \
	  BENCH_OUT='$(BENCH_OUT)' BENCH_CABAL_DIR='$(BENCH_CABAL_DIR)' \
	  BENCH_RUN_PREFIX='$(BENCH_RUN_PREFIX)' \
	  BENCH_REF='$(BENCH_REF)' BENCH_OFFLINE='$(BENCH_OFFLINE)' \
	  BENCH_JOBS='$(BENCH_JOBS)' BENCH_FETCH_TIMEOUT='$(BENCH_FETCH_TIMEOUT)' \
	  GHC='$(GHC)' CABAL='$(CABAL)' BENCH_TIMEOUT_CMD='$(TIMEOUT)' \
	  SCHEME='$(SCHEME)' BOOT_DIR='$(BOOT_DIR)' TRUNK_OBJ='$(TRUNK_OBJ)' \
	  VHC_PLUGIN='$(CURDIR)/build/plugin/libvhc-export.so' \
	  YCHR_DIR='$(YCHR_DIR)' sh tools/bench-suite.sh $(@:bench-%=%) '$(GROUP)' '$(PROGS)'

# Makes bench/a from the nofib checkout in NOFIB_DIR and bench/nofib/
# (tools/bench-import.sh), or the upstream/ dirs of bench/b from the
# tarballs in BENCH_CABAL_DIR and YCHR_DIR's commits (PROGS picks
# programs, for b only). It reads only local files: no network, so agents may run
# it. In a worktree, set NOFIB_DIR to the main checkout's deps/nofib
# (nothing sets it for you).
NOFIB_DIR ?= deps/nofib
bench-import:
	@NOFIB_DIR='$(NOFIB_DIR)' BENCH_CABAL_DIR='$(BENCH_CABAL_DIR)' \
	  YCHR_DIR='$(YCHR_DIR)' sh tools/bench-import.sh import '$(GROUP)' \
	  $(if $(filter b,$(GROUP)),$(PROGS))

# Checks the boot Core under $(BOOT_DIR)/core, after a verify of the
# export (status 2 when it fails, and no check). Not in ci.
boot-check: build plugin
	@$(BOOT_DIR_CHECK); \
	st=0; \
	GHC='$(GHC)' GHC_PKG='$(GHC_PKG)' BOOT_DIR='$(BOOT_DIR)' \
	  VHC_PLUGIN='$(CURDIR)/build/plugin/libvhc-export.so' \
	  $(TIMEOUT) $(BOOT_CHECK_TIMEOUT) sh tools/boot-export.sh verify || st=2; \
	if [ $$st = 0 ]; then \
	  $(TIMEOUT) $(BOOT_CHECK_TIMEOUT) $(CHEZ) --program tools/boot-check.ss \
	    '$(BOOT_DIR)/core' '$(BOOT_DIR)/check' || st=$$?; \
	fi; \
	echo "boot-check: status $$st"; \
	exit $$st

# Removes from $(BOOT_DIR) what no tool reads (tools/boot-prune.sh,
# D253): the src tree (when the tarball is kept) and the objects under
# dist/*/build that verify doesn't check. Runs verify before and after.
# PRUNE_ARGS=-n only lists them, with the MB. Builds the plugin first
# (verify checks its sha). The last line is "boot-prune: status N".
# Not in ci.
PRUNE_ARGS ?=
boot-prune: plugin
	@$(BOOT_DIR_CHECK); \
	st=0; \
	GHC='$(GHC)' GHC_PKG='$(GHC_PKG)' \
	  VHC_PLUGIN='$(CURDIR)/build/plugin/libvhc-export.so' \
	  $(TIMEOUT) $(BOOT_CHECK_TIMEOUT) sh tools/boot-prune.sh $(PRUNE_ARGS) '$(BOOT_DIR)' \
	  || st=$$?; \
	echo "boot-prune: status $$st"; \
	exit $$st

# Runs the programs of tests/run/hs on the 11 primitive modules
# (tools/run-check.ss, D220). Compiles the 11 from
# $(BOOT_DIR)/core/ghc-internal into $(RUN_CHECK_OBJ)/ghc-internal when
# its stamp is stale, loads each, then exports, compiles and runs each
# program at -O0 and -O1 -fno-enable-rewrite-rules in build/run-check.
# Prints a table. The tool exits 0 all ok, 1 a failed row, 2 a tool
# problem; the last line is "run-check: status N". No boot-export.sh
# verify: a plugin rebuild would ask for a new export. A worktree
# passes the main checkout's BOOT_DIR, and its own RUN_CHECK_OBJ to
# keep the shared obj dir as it is. When RUN_CHECK_TIMEOUT fires, an
# inner timeout's job (a GHC, compile or run) can live on until its own
# cap (300 s at most). Not in ci.
RUN_CHECK_OBJ ?= $(BOOT_DIR)/obj
run-check: build plugin
	@$(BOOT_DIR_CHECK); \
	st=0; \
	SCHEME='$(SCHEME)' GHC='$(GHC)' TIMEOUT='$(TIMEOUT)' \
	  $(TIMEOUT) $(RUN_CHECK_TIMEOUT) $(CHEZ) --program tools/run-check.ss \
	    '$(BOOT_DIR)/core' '$(RUN_CHECK_OBJ)' build/run-check || st=$$?; \
	echo "run-check: status $$st"; \
	exit $$st

# Compiles every package of the boot store (tools/trunk-build.ss,
# D249): the packages and their order come from $(BOOT_DIR)/db, each
# compiles from $(BOOT_DIR)/core/<unit> into $(TRUNK_OBJ)/<unit> in
# one vhc-backend run, only when its stamp is stale, then its C library
# (tools/native-lib.sh). Overlays (overlay/<name>/<M>.hs) are exported
# with tools/overlay-export.sh (GHC, the plugin) and replace the store's
# .vcore. Prints a module and a package table; the rows also go to
# build/trunk-build. The tool
# exits 0 all ok, 1 a failed row, 2 a tool problem; the last line is
# "trunk-build: status N". A worktree passes the main checkout's
# BOOT_DIR and its own TRUNK_OBJ. TRUNK_COMPILE_TIMEOUT caps one
# package's compile. Not in ci.
TRUNK_OBJ ?= $(BOOT_DIR)/obj
trunk-build: build plugin
	@$(BOOT_DIR_CHECK); \
	st=0; \
	SCHEME='$(SCHEME)' TIMEOUT='$(TIMEOUT)' TRUNK_COMPILE_TIMEOUT='$(TRUNK_COMPILE_TIMEOUT)' \
	  GHC='$(GHC)' \
	  $(TIMEOUT) $(TRUNK_BUILD_TIMEOUT) $(CHEZ) --program tools/trunk-build.ss \
	    '$(BOOT_DIR)/core' '$(TRUNK_OBJ)' build/trunk-build || st=$$?; \
	echo "trunk-build: status $$st"; \
	exit $$st

# Runs the programs of tests/run/main and tests/run/ghc as executables
# (tools/trunk-check.ss, D250, D269): each is exported at -O0 and -O1
# (or the levels of its P.levels) against $(BOOT_DIR)/db, compiled
# against $(TRUNK_OBJ), linked with vhc-link
# and the packages' C libraries, run under env -i LC_ALL=C.UTF-8 and
# compared with its files. Work files and executables go in
# build/trunk-check/<lvl>/<P>; an ok row's executable is deleted unless
# TRUNK_CHECK_KEEP=1. Prints a table; the rows also go to
# build/trunk-check/programs.tsv, a row's notes to stderr, as each row
# is done. Does not run trunk-build: a missing or stale stamp (package
# or C library) is a tool problem. The tool exits 0 all ok, 1 a failed
# row, 2 a tool problem; the last line is "trunk-check: status N". Not
# in ci.
trunk-check: build plugin
	@$(BOOT_DIR_CHECK); \
	st=0; \
	SCHEME='$(SCHEME)' GHC='$(GHC)' TIMEOUT='$(TIMEOUT)' TRUNK_CHECK_KEEP='$(TRUNK_CHECK_KEEP)' \
	  $(TIMEOUT) $(TRUNK_CHECK_TIMEOUT) $(CHEZ) --program tools/trunk-check.ss \
	    '$(BOOT_DIR)/core' '$(TRUNK_OBJ)' build/trunk-check || st=$$?; \
	echo "trunk-check: status $$st"; \
	exit $$st

# Checks that every vanilla and classop extid of the boot Core under $(BOOT_DIR)/core
# names a top binder of its defining module
# (tools/extid-sweep.ss). Prints each bad reference and a count. Exit 0
# none, 1 some, 2 a tool problem. Reads files only. Not in ci.
extid-sweep: build
	@$(BOOT_DIR_CHECK); \
	st=0; \
	$(TIMEOUT) $(BOOT_CHECK_TIMEOUT) $(CHEZ) --program tools/extid-sweep.ss \
	  '$(BOOT_DIR)/core' || st=$$?; \
	echo "extid-sweep: status $$st"; \
	exit $$st

# Gets the GHC 9.14.1 source into $(BOOT_DIR)/src (tools/boot-source.sh).
# VHC_GHC_SRC (make or environment): a release tarball or an extracted
# tree (used in place, read only). Without it, a tree stamp in src/.done
# is used again. A sha stamp and no tarball in src/ is an error (set
# VHC_GHC_SRC, or remove src/.done to download). With no stamp and no
# tarball in src/, the pinned tarball is downloaded. To go back to the tarball, remove
# $(BOOT_DIR)/src/.done. Not in ci.
boot-source:
	@$(BOOT_DIR_CHECK); \
	$(TIMEOUT) $(BOOT_SOURCE_TIMEOUT) \
	  sh tools/boot-source.sh '$(BOOT_DIR)'

# The boot export (tools/boot-export.sh), after boot-source. One
# BOOT_EXPORT_TIMEOUT covers all steps.
boot-export: plugin boot-source
	@$(BOOT_DIR_CHECK); \
	GHC='$(GHC)' GHC_PKG='$(GHC_PKG)' BOOT_DIR='$(BOOT_DIR)' BOOT_JOBS='$(BOOT_JOBS)' \
	  VHC_PLUGIN='$(CURDIR)/build/plugin/libvhc-export.so' \
	  $(TIMEOUT) $(BOOT_EXPORT_TIMEOUT) sh tools/boot-export.sh '$(BOOT_STEP)'

# Writes vhc/backend/primop-table.sls from $(PRIMOPS_TXT)
# (tools/gen-primops.ss, spec §7.3 "Primop table"). Not in ci: ci has
# no boot store, so the table is committed. No build first: the tool
# imports only (chezscheme), so a broken table can't stop it.
gen-primops:
	$(TIMEOUT) $(GEN_TIMEOUT) $(SCHEME) --program tools/gen-primops.ss \
	  '$(PRIMOPS_TXT)' vhc/backend/primop-table.sls

# Writes each DIR/NAME.vcore from DIR/src/NAME.ss
# (tools/vcore-build.ss), for every DIR with a src/: tests/DIR,
# tests/run/core/DIR, tests/run/core/fail/DIR,
# tests/run/core/main/DIR and tests/overlay/UNIT. Not in ci:
# tests/unit/vcore-build.ss builds them again and compares. Goes on
# after a bad source; fails at the end.
VCORE_SRC := $(sort $(wildcard tests/*/src/*.ss tests/run/core/*/src/*.ss \
                               tests/run/core/fail/*/src/*.ss \
                               tests/run/core/main/*/src/*.ss \
                               tests/overlay/*/src/*.ss))
gen-vcore-fixtures: build
	@st=0; \
	for f in $(VCORE_SRC); do \
	  d=$$(dirname "$$(dirname "$$f")"); \
	  n=$$(basename "$$f" .ss); \
	  echo "vcore-build $$f"; \
	  $(TIMEOUT) $(GEN_TIMEOUT) $(CHEZ) --program tools/vcore-build.ss \
	    "$$f" "$$d/$$n.vcore" || st=1; \
	done; \
	exit $$st

clean:
	rm -rf build
