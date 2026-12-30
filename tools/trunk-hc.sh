#!/bin/sh
# A ghc for the trunk (D251, docs/backend.md "trunk-hc"): takes GHC's
# arguments, runs GHC with the plugin against the boot db, then
# compiles the exported Core with vhc-backend against TRUNK_OBJ and
# links the executable with vhc-link, into GHC's -o. So
#   trunk-hc.sh --make Main.hs -o prog
# gives a runnable prog. It is a BENCH_HC for make bench-build.
#
# Usage: trunk-hc.sh GHC-ARG...
#
# Environment:
#   BOOT_DIR      the boot store (absolute; default build/boot)
#   TRUNK_OBJ     the objects of make trunk-build (absolute; default
#                 $BOOT_DIR/obj)
#   VHC_PLUGIN    the plugin .so (absolute; default
#                 build/plugin/libvhc-export.so)
#   VHC_OVERLAY_DIR  as trunk-build's: the store check reads which
#                 modules have an overlay
#   GHC           the 9.14.1 compiler (default ghc)
#   SCHEME        the Chez of make build (default scheme)
#   VHC_TRUNK_DB  the package db (default $BOOT_DIR/db). For the tests.
#   VHC_TRUNK_HC  set by trunk-hc for GHC. If it is already set, exit 2:
#                 GHC is trunk-hc itself, which would loop.
#
# Modes, from the arguments:
# - --numeric-version, --version, -V, --info, --supported-languages,
#   --supported-extensions, --print-*, --show-options, --help, -?:
#   GHC itself, with the same arguments. No check.
# - --show-packages, --backpack, -fno-code, -M, -E, -S, -C,
#   --interactive, -e, --run, --frontend, --abi-hash, --show-iface:
#   GHC with the boot db, no VHC step. The exit status is GHC's.
# - @FILE, -unit, -c, -working-dir, -l, and other inputs on the
#   command line (.c .cc .cpp .cxx .m .mm .S .s .cmm .cmmcpp .hc .js
#   .ll .bc .C .M .lm_s .o .a .so): exit 2, not supported. A file with
#   any other extension goes to GHC's linker: VHC drops it.
# - else a build (--make is GHC's default).
# A flag that takes its value as the next argument (-o, -package,
# -hidir, ...) has that value skipped. So is all between +RTS and -RTS.
#
# A build, with V the VHC dir: -outputdir D, else -odir D gives
# D/vhc-trunk; else -o EXE gives EXE.vhc-trunk; else the one source
# file S.hs gives S.vhc-trunk. The executable is -o's, else S (GHC's
# rule). V holds the file .trunk-hc: an existing V without it is exit
# 2, never wiped.
# 1. Check the store: stamps and C libraries (tools/trunk-native.ss).
# 2. GHC with the plugin, -no-link; the .vcore go to V/core/<unit>/.
# 3. Find the root: the .vcore that defines :Main.main. None with -o:
#    GHC's error, exit 1. None without -o: no link.
# 4. vhc-backend compile of every .vcore into V/obj.
# 5. Build the program's C stubs (V/obj/<unit>/*.capi.c, if any) into
#    V/lib/libvhc-main.so, with -iquote for the dir of each source on
#    the command line, the -I dirs and the -optc flags, as GHC. Then
#    vhc-link with V/obj first, then TRUNK_OBJ, and the --native
#    libraries: the stub library first, then the boot ones. Not with
#    -no-link. The executable needs V/lib and TRUNK_OBJ at run time,
#    so a second build into the same V breaks the first one's stubs.
# V/core, V/obj, V/lib and V/work are wiped on each build.
#
# stdout is GHC's. Our messages and those of the VHC tools go to
# stderr. Exit status: 0 done; 1 GHC failed, a vhc-backend diag, or no
# Main with -o; 2 bad usage, a V that is not ours, a missing or stale
# store, OBJ or plugin, not GHC 9.14.1, a vhc-link failure, any other
# tool failure. A GHC status above 128 is passed on.
set -u

prog=trunk-hc
die() { echo "$prog: $1" >&2; exit 2; }

# GHC set to this script would call it again forever.
[ -z "${VHC_TRUNK_HC:-}" ] || die "GHC runs trunk-hc again: set GHC to the real GHC"
VHC_TRUNK_HC=1
export VHC_TRUNK_HC

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd) || exit 2
root=$(dirname "$here")
. "$here/trunk-lib.sh"

# Adds $1 to trunk_cflags, the cc flags of the program's stubs (one
# per line).
add_cflag() {
  case $1 in
    *'
'*) die "no newlines in C flags: $1" ;;
  esac
  trunk_cflags=$trunk_cflags$1'
'
}

# Adds the -I flags of GHC's -I$1: a list split at :, each dir made
# absolute (native-lib.sh runs from the repo root).
add_includes() {
  ai_ifs=$IFS
  IFS=:
  set -f
  for ai_d in $1; do
    case $ai_d in
      '') ;;
      /*) add_cflag "-I$ai_d" ;;
      *) add_cflag "-I$PWD/$ai_d" ;;
    esac
  done
  set +f
  IFS=$ai_ifs
}

# The arguments: the mode, and what the build needs. Last one wins.
# want: the next argument is a flag's value (o, outputdir, odir, optc
# or skip). rts: inside +RTS ... -RTS. trunk_cflags: what GHC gives cc
# for a stub: -iquote for each source's dir, the -I dirs and the -optc
# flags.
mode=build
rts=
o=
outputdir=
odir=
nolink=
nsrc=0
src=
want=
trunk_cflags=
for a do
  if [ -n "$rts" ]; then
    [ "$a" = -RTS ] && rts=
    continue
  fi
  # GHC reads its mode flags in a pass of their own, before the other
  # flags: one counts even after a flag that wants a value.
  case $a in
    --numeric-version|--version|-V|--info|--supported-languages|\
    --supported-extensions|--print-*|--show-options|--help|-\?)
      exec "${GHC:-ghc}" "$@" ;;
    +RTS) rts=1; continue ;;
    @*) die "response files are not supported: $a" ;;
    -unit) die "-unit (several home units) is not supported" ;;
    -c) die "-c is not supported: use --make" ;;
    --show-packages|--backpack|-M|-E|-S|-C|--interactive|--run|--abi-hash)
      mode=ghc; continue ;;
    -e|--frontend|--show-iface) mode=ghc; want=skip; continue ;;
  esac
  if [ -n "$want" ]; then
    case $want in
      o) o=$a ;;
      outputdir) outputdir=$a ;;
      odir) odir=$a ;;
      optc) add_cflag "$a" ;;
    esac
    want=
    continue
  fi
  case $a in
    -working-dir) die "-working-dir is not supported" ;;
    -l|-l?*) die "-l is not supported: no C libraries in a VHC link" ;;
    -fno-code) mode=ghc ;;
    -o) want=o ;;
    -outputdir) want=outputdir ;;
    -odir) want=odir ;;
    -no-link) nolink=1 ;;
    -optc) want=optc ;;
    -optcxx) want=skip ;;
    -optcxx?*) ;;
    -optc?*) add_cflag "${a#-optc}" ;;
    -I?*) add_includes "${a#-I}" ;;
    # GHC 9.14.1's flags that also take a separate value (HasArg and
    # SepArg in GHC.Driver.Session), and -x.
    -hidir|-hiedir|-stubdir|-dumpdir|-tmpdir|-ohi|-osuf|-hisuf|-hcsuf|-hiesuf|\
    -dyno|-dynohi|-dynosuf|-dynhisuf|-x|-main-is|-this-unit-id|-this-component-id|\
    -this-package-name|-base-unit-id|-package|-package-id|-package-name|\
    -hide-package|-ignore-package|-trust|-distrust|-package-db|-package-conf|\
    -package-env|-plugin-package|-plugin-package-id|-fplugin|-fplugin-opt|\
    -fplugin-library|-ffrontend-opt|-fblock-layout-weights|-fprof-callers|\
    -dinline-check|-drule-check|-ddump-file-prefix|-dep-makefile|-dep-suffix|\
    -exclude-module|-hidden-module|-reexported-module|-instantiated-with|\
    -with-rtsopts|-ghcversion-file|-ghci-script|-interactive-print|-haddock-opts|\
    -hpcdir|-dylib-install-name|-dynload|-framework|-framework-path|-syslib|-H|\
    -jsem|-\#include|-fghci-browser-host|-fghci-browser-playwright-browser-type|\
    -fghci-browser-playwright-launch-opts|-fghci-browser-puppeteer-launch-opts|\
    -opta|-optCmmP|-optF|-opti|-optJSP|-optl|-optL|-optlas|-optlc|\
    -optlm|-optlo|-optP|-optwindres|\
    -pgma|-pgmar|-pgmc|-pgmCmmP|-pgmcxx|-pgmF|-pgmi|-pgminstall_name_tool|-pgmJSP|\
    -pgml|-pgmL|-pgmlas|-pgmlc|-pgmlm|-pgmlo|-pgmotool|-pgmP|-pgmranlib|-pgms|\
    -pgmwindres)
      want=skip ;;
    -*) ;;
    *.hs|*.lhs)
      nsrc=$((nsrc + 1))
      src=$a
      case $a in
        /*) add_cflag "-iquote$(dirname "$a")" ;;
        *) add_cflag "-iquote$PWD/$(dirname "$a")" ;;
      esac ;;
    # GHC's other inputs (GHC.Driver.Phases), and objects and libraries.
    *.c|*.cc|*.cpp|*.cxx|*.m|*.mm|*.S|*.s|*.cmm|*.cmmcpp|*.hc|*.js|*.ll|*.bc|\
    *.C|*.M|*.lm_s|*.o|*.a|*.so)
      die "C, asm and object files are not supported: $a" ;;
    *) ;;
  esac
done

trunk_env
unset GHC_ENVIRONMENT GHCRTS GHC_PACKAGE_PATH

if [ $mode = ghc ]; then
  [ -d "$trunk_db" ] || die "no package db: $trunk_db"
  exec "$trunk_ghc" -package-env - -clear-package-db -package-db "$trunk_db" "$@"
fi

# The VHC dir and the executable.
if [ -n "$outputdir" ]; then
  v=$outputdir/vhc-trunk
elif [ -n "$odir" ]; then
  v=$odir/vhc-trunk
elif [ -n "$o" ]; then
  v=$o.vhc-trunk
elif [ $nsrc = 1 ]; then
  v=${src%.*}.vhc-trunk
else
  die "no place for the VHC files: give -outputdir or -o"
fi
if [ -n "$o" ]; then
  exe=$o
elif [ $nsrc = 1 ]; then
  exe=${src%.*}
else
  exe=
fi
case $exe in
  ''|/*) ;;
  *) exe=$PWD/$exe ;;
esac

trunk_store
# Wipe only a V that trunk-hc made: it has our marker.
if [ -e "$v" ] || [ -L "$v" ]; then
  [ -d "$v" ] && [ -f "$v/.trunk-hc" ] ||
    die "$v exists and is not ours (no .trunk-hc in it): remove it or use another dir"
else
  mkdir -p "$v" && : > "$v/.trunk-hc" || exit 2
fi
v=$(CDPATH= cd -- "$v" && pwd) || exit 2
rm -rf "$v/core" "$v/obj" "$v/lib" "$v/work" || exit 2
mkdir -p "$v/core" "$v/obj" "$v/lib" "$v/work" || exit 2
trunk_check "$v/work"
trunk_ghc_run "$v/core" "$@"

if [ -z "$nolink" ]; then
  trunk_root "$v/core"
  case $trunk_roots in
    0)
      if [ -n "$o" ]; then
        # GHC's own error (it never sees our -o without a link).
        printf '%s\n' "<no location info>: error: [GHC-95379]" \
          "    Output was redirected with -o, but no output will be generated." \
          "    There is no module named ‘Main’." >&2
        exit 1
      fi ;;
    1) [ -n "$exe" ] || die "no -o and not one source file: give -o" ;;
    *) die "$trunk_roots modules define :Main.main under $v/core" ;;
  esac
fi
trunk_compile "$v/core" "$v/obj"
if [ -z "$nolink" ] && [ $trunk_roots = 1 ]; then
  trunk_stubs "$v/obj" "$v/lib" "$v/work"
  trunk_link "$v/obj" "$exe" "$trunk_main"
fi
exit 0
