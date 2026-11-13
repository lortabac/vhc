SCHEME ?= scheme
YCHR ?= ychr
YCHR_DIR ?= /home/lorenzo/Development/ychr
TIMEOUT ?= timeout -k 10
BUILD_TIMEOUT ?= 600
TEST_TIMEOUT ?= 600

# Source root is the repo root. Object roots are all under build/, so
# nothing is written into YCHR_DIR. "src::obj" is a (src . obj) pair; a
# single "dir" means source and object in the same dir.
#   .::build/obj            our sources, objects in build/obj
#   build/gen               generated sources and their objects
#   $(YCHR_DIR)/scheme::build/ychr-rt   YCHR runtime, objects in build/ychr-rt
# Paths must not have spaces, colons or quotes.
LIBDIRS := .::build/obj:build/gen:$(YCHR_DIR)/scheme::build/ychr-rt
CHEZ := $(SCHEME) --libdirs '$(LIBDIRS)' --libexts .sls

# GNU make has no **, so use find.
SLS := $(sort $(shell find vhc checker tests/sample -name '*.sls' 2>/dev/null)) \
       tests/harness.sls tests/unit-util.sls

.PHONY: all build tools test check ci clean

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
	  echo "toolchain changed: cleaning build/"; \
	  $(MAKE) --no-print-directory clean; \
	  mkdir -p build; echo "$$new" > build/.toolchain; \
	fi
	@mkdir -p build/obj build/gen build/ychr-rt
	$(TIMEOUT) $(BUILD_TIMEOUT) $(CHEZ) --compile-imported-libraries \
	  --optimize-level 2 --program tools/build.ss $(SLS) '(ychr runtime)'

test: build
	SCHEME='$(SCHEME)' VHC_LIBDIRS='$(LIBDIRS)' YCHR_DIR='$(YCHR_DIR)' \
	  $(TIMEOUT) $(TEST_TIMEOUT) $(CHEZ) \
	  --program tests/run.ss $(TESTS)

# Not bin/vhc-check on purpose: when that prints ok, this would look green.
check:
	@echo "checker not built yet" >&2; exit 1

ci: build test

clean:
	rm -rf build
