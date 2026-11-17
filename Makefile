SCHEME ?= scheme
YCHR ?= ychr
YCHR_DIR ?= /home/lorenzo/Development/ychr
TIMEOUT ?= timeout -k 10
BUILD_TIMEOUT ?= 600
TEST_TIMEOUT ?= 600
GEN_TIMEOUT ?= 120
CHECK_TIMEOUT ?= 300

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

# .chr files. chr/ is shared: every group sees it. A group is checker/ or
# any dir named chr under tests/. The file name is the module name, and
# module names must be unique (tools/gen-types.sh checks). Generated
# libraries are (ychr ground-types NAME), under build/gen. Every .chr
# file gets one, so checker.chr (no chr_types) gives an empty one.
CHR_GROUPS := checker $(sort $(shell find tests -type d -name chr 2>/dev/null))
CHR := $(wildcard chr/*.chr) $(foreach g,$(CHR_GROUPS),$(wildcard $(g)/*.chr))
GEN_LIBS := $(foreach f,$(CHR),'(ychr ground-types $(basename $(notdir $(f))))')

# This group is also compiled to a CHR program, (ychr generated
# $(CHR_PROG)). Its host functions come from (checker hosts).
CHR_PROG := checker
GEN_PROGS := '(ychr generated $(CHR_PROG))'

.PHONY: all build tools test check ci clean bench-check

all: build

tools:
	@SCHEME='$(SCHEME)' YCHR='$(YCHR)' YCHR_DIR='$(YCHR_DIR)' \
	  sh tools/check-tools.sh

# Chez only compiles what is stale, so this runs every time.
build: tools
	@new=$$(SCHEME='$(SCHEME)' YCHR='$(YCHR)' YCHR_DIR='$(YCHR_DIR)' \
	  sh tools/check-tools.sh --stamp); \
	old=$$(cat build/.toolchain 2>/dev/null); \
	if [ "$$new" != "$$old" ]; then \
	  if [ -n "$$old" ]; then echo "toolchain changed: cleaning build/"; fi; \
	  $(MAKE) --no-print-directory clean; \
	  mkdir -p build; echo "$$new" > build/.toolchain; \
	fi
	@mkdir -p build/obj build/gen build/ychr-rt
	YCHR='$(YCHR)' TIMEOUT='$(TIMEOUT)' GEN_TIMEOUT='$(GEN_TIMEOUT)' \
	  sh tools/gen-types.sh --program $(CHR_PROG) \
	  --import '(only (checker hosts) vhc_log vhc_symbol_text vhc_int_text)' \
	  build/gen chr $(CHR_GROUPS)
	$(TIMEOUT) $(BUILD_TIMEOUT) $(CHEZ) --compile-imported-libraries \
	  --optimize-level 2 --program tools/build.ss $(SLS) '(ychr runtime)' $(GEN_LIBS) \
	  $(GEN_PROGS)

# TESTS: test files to run instead of all of tests/unit, e.g.
# make test TESTS=tests/unit/std.ss
test: build
	SCHEME='$(SCHEME)' VHC_LIBDIRS='$(LIBDIRS)' YCHR_DIR='$(YCHR_DIR)' \
	  YCHR='$(YCHR)' TIMEOUT='$(TIMEOUT)' GEN_TIMEOUT='$(GEN_TIMEOUT)' \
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

ci: build test check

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

clean:
	rm -rf build
