# Shared by boot-source.sh and boot-export.sh (sourced, not run), and
# by the Makefile for the GHC_PKG default. The caller defines die. Its
# sha is in boot-export's stamp keys, so a change here reruns the steps.

# check_path NAME VALUE: VALUE must be absolute, with no space, quote,
# colon, semicolon or backslash. It is the rule for BOOT_DIR, VHC_GHC_SRC
# and VHC_PLUGIN: the paths go into the -fplugin-library string (split
# on ";", and a Haskell string inside). The Makefile checks BOOT_DIR
# too, for an early error.
check_path() {
  case $2 in
    /*) ;;
    *) die "$1 must be absolute: $2" ;;
  esac
  case $2 in
    *[\ \'\":\;\\]*) die "$1 has a space, quote, colon, semicolon or backslash: $2" ;;
  esac
}

# ghc_pkg_of GHC: the ghc-pkg next to GHC (same dir, same suffix:
# ghc-9.14.1 gives ghc-pkg-9.14.1), else plain ghc-pkg.
ghc_pkg_of() {
  gpo_ghc=$(command -v "$1" 2>/dev/null) || gpo_ghc=
  gpo_name=${1##*/}
  case $gpo_ghc in
    */*) gpo_pkg=${gpo_ghc%/*}/ghc-pkg${gpo_name#ghc} ;;
    *) gpo_pkg= ;;
  esac
  if [ -n "$gpo_pkg" ] && [ -x "$gpo_pkg" ]; then
    echo "$gpo_pkg"
  else
    echo ghc-pkg
  fi
}
