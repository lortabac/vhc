SCHEME ?= scheme
YCHR ?= ychr
YCHR_DIR ?= /home/lorenzo/Development/ychr
GHC ?= ghc
CABAL ?= cabal
TIMEOUT ?= timeout -k 10
BUILD_TIMEOUT ?= 600
TEST_TIMEOUT ?= 600
GEN_TIMEOUT ?= 120
CHECK_TIMEOUT ?= 300
PLUGIN_TIMEOUT ?= 900
BOOT_CHECK_TIMEOUT ?= 1800
BOOT_TIMEOUT ?= 900
# Per package step (configure, build with the plugin).
BOOT_PKG_TIMEOUT ?= 3600
# Setup build -j for the boot packages.
BOOT_JOBS ?= 8
VHC_GHC_SRC ?=
export VHC_GHC_SRC

# The boot package export lives in BOOT_DIR. It must be absolute and
# have no space, quote, colon, semicolon or backslash (checked by
# boot-check, boot-source, boot-genprim, boot-configure and
# boot-ghc-internal).
# make clean deletes it only when it is under build/ (the default). A
# worktree can share the main checkout's with BOOT_DIR=/abs/path.
#   make boot-check   reads, prints+compares and lints every .vcore under
#                     $(BOOT_DIR)/core, one file at a time. Prints a table
#                     per unit, writes $(BOOT_DIR)/check/modules.tsv and
#                     diags.txt. The tool exits 0 all ok, 1 a diag or a
#                     .error file, 2 a problem file or a tool problem.
#                     Make fails on any non-zero (always as 2), so the
#                     last line is "boot-check: status N" (the tool's
#                     code). Not in ci.
#   make boot-source  gets the GHC 9.14.1 source into $(BOOT_DIR)/src:
#                     VHC_GHC_SRC=tarball or tree, else downloads the
#                     pinned tarball. Checks sha256, writes src/.done.
#   make boot-genprim runs tools/boot-export.sh genprim. Helper:
#                     boot-export will replace it. Needs boot-source
#                     first. Not in ci.
#   make boot-configure runs tools/boot-export.sh ghc-internal-configure
#                     (genprim first, then ghc-internal's Setup
#                     configure). Helper, like boot-genprim. Not in ci.
#   make boot-ghc-internal runs tools/boot-export.sh ghc-internal
#                     (configure first, then Setup build with the plugin
#                     into $(BOOT_DIR)/core/ghc-internal, register in
#                     $(BOOT_DIR)/db, module check). BOOT_JOBS=N for -j.
#                     Helper, like boot-genprim. Not in ci.
BOOT_DIR ?= $(CURDIR)/build/boot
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

.PHONY: all build tools toolchain plugin test check ci clean bench-check bench-core boot-check boot-source boot-genprim boot-configure boot-ghc-internal

all: build

tools:
	@SCHEME='$(SCHEME)' YCHR='$(YCHR)' YCHR_DIR='$(YCHR_DIR)' \
	  GHC='$(GHC)' CABAL='$(CABAL)' sh tools/check-tools.sh

# Cleans build/ when a tool changed (build/.toolchain). build and plugin
# both need it, so it is its own step: neither wipes what the other made.
toolchain: tools
	@new=$$(SCHEME='$(SCHEME)' YCHR='$(YCHR)' YCHR_DIR='$(YCHR_DIR)' \
	  GHC='$(GHC)' CABAL='$(CABAL)' sh tools/check-tools.sh --stamp); \
	old=$$(cat build/.toolchain 2>/dev/null); \
	if [ "$$new" != "$$old" ]; then \
	  if [ -n "$$old" ]; then echo "toolchain changed: cleaning build/"; fi; \
	  $(MAKE) --no-print-directory clean; \
	  mkdir -p build; echo "$$new" > build/.toolchain; \
	fi

# Chez only compiles what is stale, so this runs every time.
build: toolchain
	@mkdir -p build/obj build/gen build/ychr-rt
	YCHR='$(YCHR)' TIMEOUT='$(TIMEOUT)' GEN_TIMEOUT='$(GEN_TIMEOUT)' \
	  sh tools/gen-types.sh --program $(CHR_PROG) \
	  --import '(only (checker hosts) vhc_log vhc_symbol_text vhc_int_text)' \
	  build/gen chr $(CHR_GROUPS)
	$(TIMEOUT) $(BUILD_TIMEOUT) $(CHEZ) --compile-imported-libraries \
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
test: build plugin
	SCHEME='$(SCHEME)' GHC='$(GHC)' CABAL='$(CABAL)' UPDATE_GOLDEN='$(UPDATE_GOLDEN)' VHC_LIBDIRS='$(LIBDIRS)' \
	  YCHR_DIR='$(YCHR_DIR)' YCHR='$(YCHR)' \
	  TIMEOUT='$(TIMEOUT)' GEN_TIMEOUT='$(GEN_TIMEOUT)' \
	  $(TIMEOUT) $(TEST_TIMEOUT) $(CHEZ) \
	  --program tests/run.ss $(TESTS)

# Extra flags for vhc-check, e.g. CHECK_FLAGS=--no-types.
CHECK_FLAGS ?=

# Runs the checker on the checked set, typed (spec §2.3, The driver).
# It is the required check: make ci runs it. Calls $(SCHEME), not the
# shebang, so make SCHEME=... works.
check: build
	$(TIMEOUT) $(CHECK_TIMEOUT) $(SCHEME) --script bin/vhc-check $(CHECK_FLAGS) \
	  checker tests/sample vhc

ci: build plugin test check

# Times the checker against Chez compiling the same files (spec §2.1,
# H5; D155). Not in ci: it is slow and its numbers need an idle
# machine. Prints a report on stdout; scratch in build/bench.
BENCH_RUNS ?= 5
BENCH_PATHS ?= checker tests/sample vhc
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

# Checks the boot Core under $(BOOT_DIR)/core. Not in ci.
boot-check: build
	@$(BOOT_DIR_CHECK); \
	st=0; \
	$(TIMEOUT) $(BOOT_CHECK_TIMEOUT) $(CHEZ) --program tools/boot-check.ss \
	  '$(BOOT_DIR)/core' '$(BOOT_DIR)/check' || st=$$?; \
	echo "boot-check: status $$st"; \
	exit $$st

# Gets the GHC 9.14.1 source into $(BOOT_DIR)/src (tools/boot-source.sh).
# VHC_GHC_SRC (make or environment): a release tarball or an extracted tree (used in place,
# read only). Without it, downloads the pinned tarball. Not in ci.
boot-source:
	@$(BOOT_DIR_CHECK); \
	$(TIMEOUT) $(BOOT_TIMEOUT) \
	  sh tools/boot-source.sh '$(BOOT_DIR)'

# genprimopcode, primops.txt, PrimopWrappers.hs, Prim.hs in $(BOOT_DIR)/gen.
boot-genprim:
	@$(BOOT_DIR_CHECK); \
	GHC='$(GHC)' BOOT_DIR='$(BOOT_DIR)' $(TIMEOUT) $(BOOT_TIMEOUT) \
	  sh tools/boot-export.sh genprim

# genprim, then ghc-internal copied to $(BOOT_DIR)/pkg and configured.
boot-configure:
	@$(BOOT_DIR_CHECK); \
	GHC='$(GHC)' BOOT_DIR='$(BOOT_DIR)' $(TIMEOUT) $(BOOT_PKG_TIMEOUT) \
	  sh tools/boot-export.sh ghc-internal-configure

# configure, then ghc-internal built with the plugin and registered.
# One BOOT_PKG_TIMEOUT covers it all.
boot-ghc-internal: plugin
	@$(BOOT_DIR_CHECK); \
	GHC='$(GHC)' BOOT_DIR='$(BOOT_DIR)' BOOT_JOBS='$(BOOT_JOBS)' \
	  VHC_PLUGIN='$(CURDIR)/build/plugin/libvhc-export.so' \
	  $(TIMEOUT) $(BOOT_PKG_TIMEOUT) sh tools/boot-export.sh ghc-internal

clean:
	rm -rf build
