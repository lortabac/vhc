#!/bin/sh
# Checks the tools we need. Prints all problems, then exits 1 if any.
# Reads SCHEME, YCHR, YCHR_DIR, GHC, CABAL from the environment. Never
# runs a bare ychr (it starts a REPL). YCHR_COMMIT overrides
# tools/ychr-commit. With --stamp it prints the toolchain description
# (for build/.toolchain) and nothing else.
set -u

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
SCHEME=${SCHEME:-scheme}
YCHR=${YCHR:-ychr}
YCHR_DIR=${YCHR_DIR:-/home/lorenzo/Development/ychr}
GHC=${GHC:-ghc}
CABAL=${CABAL:-cabal}
pin=${YCHR_COMMIT:-$(cat "$here/ychr-commit" 2>/dev/null)}
chez_pin=$(tr -d ' \t\r\n' < "$here/chez-version" 2>/dev/null)
bad=0

if [ -z "$pin" ]; then
  echo "error: no pinned commit: put one in tools/ychr-commit" >&2
  bad=1
fi

# Chez: exactly the version in tools/chez-version (tools/install-chez.sh).
chez_v=
chez_kind=
if [ -z "$chez_pin" ]; then
  echo "error: no Chez version: put one in tools/chez-version" >&2
  bad=1
elif ! command -v "$SCHEME" >/dev/null 2>&1; then
  echo "error: '$SCHEME' not found: install Chez $chez_pin" \
    "(tools/install-chez.sh) or set SCHEME" >&2
  bad=1
else
  chez_v=$("$SCHEME" --version 2>&1)
  if [ "$chez_v" != "$chez_pin" ]; then
    echo "error: $SCHEME is Chez $chez_v, need $chez_pin: set SCHEME" >&2
    bad=1
  else
    # Machine type and threads: a build of another kind wipes build/.
    chez_kind=$(timeout 30 "$SCHEME" --script "$here/chez-probe.ss" 2>/dev/null)
    case $chez_kind in
      *' threaded') ;;
      *)
        echo "error: $SCHEME is not a threaded Chez: rebuild with --threads" >&2
        bad=1
        ;;
    esac
  fi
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

# GHC: exactly 9.14.1 (the plugin is built against it). It loads the
# plugin with -fplugin-library, which needs a dynamic GHC with the
# internal interpreter.
ghc_v=
if ! command -v "$GHC" >/dev/null 2>&1; then
  echo "error: '$GHC' not found: install GHC 9.14.1 (ghcup) or set GHC" >&2
  bad=1
else
  ghc_v=$("$GHC" --numeric-version 2>/dev/null)
  if [ "$ghc_v" != 9.14.1 ]; then
    echo "error: $GHC is GHC $ghc_v, need 9.14.1: set GHC" >&2
    bad=1
  else
    info=$("$GHC" --info 2>/dev/null)
    case $info in
      *'"Have interpreter","YES"'*) interp=yes ;;
      *) interp=no ;;
    esac
    case $info in
      *'"GHC Dynamic","YES"'*) dyn=yes ;;
      *) dyn=no ;;
    esac
    if [ "$interp$dyn" != yesyes ]; then
      echo "error: $GHC can't load plugin libraries" \
        "(needs a dynamic GHC with the internal interpreter)" >&2
      bad=1
    fi
  fi
fi

# cabal: 3.16 or newer.
cabal_v=
if ! command -v "$CABAL" >/dev/null 2>&1; then
  echo "error: '$CABAL' not found: install cabal 3.16 or newer (ghcup) or set CABAL" >&2
  bad=1
else
  cabal_v=$("$CABAL" --numeric-version 2>/dev/null)
  if ! echo "$cabal_v" | awk -F. '{exit !(NF >= 2 && ($1 > 3 || ($1 == 3 && $2 >= 16)))}'; then
    echo "error: $CABAL is cabal $cabal_v, need 3.16 or newer" >&2
    bad=1
  fi
fi
[ "$bad" -eq 0 ] || exit 1

head=$(git -C "$YCHR_DIR" rev-parse HEAD 2>/dev/null)
if [ "${1:-}" = "--stamp" ]; then
  echo "chez: $chez_v $chez_kind"
  echo "ychr: $(command -v "$YCHR")"
  echo "ychr dir: $YCHR_DIR"
  echo "ychr head: $head"
  echo "ghc: $(command -v "$GHC") $ghc_v"
  echo "cabal: $(command -v "$CABAL") $cabal_v"
  exit 0
fi

echo "chez: $chez_v $chez_kind ($(command -v "$SCHEME"))"
echo "ychr: $(command -v "$YCHR")"
echo "ghc: $ghc_v ($(command -v "$GHC"))"
echo "cabal: $cabal_v ($(command -v "$CABAL"))"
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
