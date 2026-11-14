#!/bin/sh
# Checks the tools we need. Prints all problems, then exits 1 if any.
# Reads SCHEME, YCHR, YCHR_DIR from the environment. Never runs a bare
# ychr (it starts a REPL). YCHR_COMMIT overrides tools/ychr-commit.
# With --stamp it prints the toolchain description (for build/.toolchain)
# and nothing else.
set -u

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
SCHEME=${SCHEME:-scheme}
YCHR=${YCHR:-ychr}
YCHR_DIR=${YCHR_DIR:-/home/lorenzo/Development/ychr}
pin=${YCHR_COMMIT:-$(cat "$here/ychr-commit" 2>/dev/null)}
bad=0

if [ -z "$pin" ]; then
  echo "error: no pinned commit: put one in tools/ychr-commit" >&2
  bad=1
fi

if ! command -v "$SCHEME" >/dev/null 2>&1; then
  echo "error: '$SCHEME' not found: install Chez Scheme or set SCHEME" >&2
  bad=1
fi
if ! command -v "$YCHR" >/dev/null 2>&1; then
  echo "error: '$YCHR' not found: install YCHR or set YCHR" >&2
  bad=1
fi
if [ ! -f "$YCHR_DIR/scheme/ychr/runtime.sls" ]; then
  echo "error: YCHR_DIR=$YCHR_DIR has no scheme/ychr/runtime.sls:" \
    "set YCHR_DIR to a YCHR checkout" >&2
  bad=1
fi
[ "$bad" -eq 0 ] || exit 1

head=$(git -C "$YCHR_DIR" rev-parse HEAD 2>/dev/null)
if [ "${1:-}" = "--stamp" ]; then
  echo "chez: $("$SCHEME" --version 2>&1)"
  echo "ychr: $(command -v "$YCHR")"
  echo "ychr dir: $YCHR_DIR"
  echo "ychr head: $head"
  exit 0
fi

echo "chez: $("$SCHEME" --version 2>&1) ($(command -v "$SCHEME"))"
echo "ychr: $(command -v "$YCHR")"
if [ -n "$head" ]; then
  echo "ychr checkout: $YCHR_DIR at $head"
  case $head in
    "$pin"*) ;;
    *) echo "warning: YCHR HEAD is not the pinned commit $pin" >&2 ;;
  esac
else
  echo "warning: $YCHR_DIR is not a git checkout, can't check the pin" >&2
fi
exit 0
