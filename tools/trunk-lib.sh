# Shared by trunk-hc.sh and trunk-cabal.sh (sourced, not run): the
# store, the plugin and the VHC steps after GHC (docs/backend.md
# "trunk-hc" and "trunk-cabal", D251). The caller sets prog (its name,
# for messages) and root (the repo root, absolute), and defines die
# (prints "$prog: MSG", exit 2).

# trunk_env: reads the environment into trunk_boot, trunk_obj,
# trunk_db, trunk_plugin, trunk_ghc and trunk_scheme, with the
# defaults. Checks only what needs no file: the paths' form.
trunk_env() {
  trunk_boot=${BOOT_DIR:-$root/build/boot}
  trunk_obj=${TRUNK_OBJ:-$trunk_boot/obj}
  # Only for the tests: make test has no store.
  trunk_db=${VHC_TRUNK_DB:-$trunk_boot/db}
  trunk_plugin=${VHC_PLUGIN:-$root/build/plugin/libvhc-export.so}
  trunk_ghc=${GHC:-ghc}
  trunk_scheme=${SCHEME:-scheme}
  case $trunk_boot in
    /*) ;;
    *) die "BOOT_DIR must be absolute: $trunk_boot" ;;
  esac
  # A relative path would be read from the caller's dir: the bench
  # runs GHC from the program's dir.
  case $trunk_obj in
    /*) ;;
    *) die "TRUNK_OBJ must be absolute: $trunk_obj" ;;
  esac
  case $trunk_plugin in
    /*) ;;
    *) die "VHC_PLUGIN must be absolute: $trunk_plugin" ;;
  esac
  # -fplugin-library splits at ;, and its options are JSON.
  case $trunk_plugin in
    *[\"\\\;]*) die "VHC_PLUGIN must not have \", \\ or ;: $trunk_plugin" ;;
  esac
}

# trunk_store: the files trunk_env named must be there. Sets
# trunk_libdirs (the Makefile's LIBDIRS, for a run from root). GHC
# must be 9.14.1, the GHC of the boot db.
trunk_store() {
  [ -f "$root/build/.toolchain" ] || die "no build: run make build"
  ts_ychr=$(sed -n 's/^ychr dir: //p' "$root/build/.toolchain" | head -n 1)
  [ -n "$ts_ychr" ] || die "$root/build/.toolchain: no ychr dir line"
  trunk_libdirs=".::build/obj:build/gen:$ts_ychr/scheme::build/ychr-rt"
  [ -d "$trunk_db" ] || die "no package db: $trunk_db"
  [ -d "$trunk_obj" ] || die "no TRUNK_OBJ dir $trunk_obj: run make trunk-build"
  [ -s "$trunk_plugin" ] || die "no plugin $trunk_plugin: run make plugin"
  ts_v=$("$trunk_ghc" --numeric-version 2>/dev/null) || ts_v=
  [ "$ts_v" = 9.14.1 ] || die "GHC $trunk_ghc is ${ts_v:-not there}, not 9.14.1"
}

# trunk_check WORK: checks the store's stamps and C libraries
# (tools/trunk-native.ss) and sets trunk_libs to the --native
# libraries, one per line. WORK (absolute) holds the hash files. A
# problem: the helper says it, exit 2.
trunk_check() {
  trunk_libs=$(cd "$root" && "$trunk_scheme" --libdirs "$trunk_libdirs" --libexts .sls \
    --program tools/trunk-native.ss "$trunk_boot/core" "$trunk_obj" "$1")
  [ $? = 0 ] || die "TRUNK_OBJ $trunk_obj is not ready (see above)"
}

# trunk_stubs OBJ LIBDIR WORK: when vhc-backend wrote C stubs
# (OBJ/<unit>/*.capi.c), builds them into LIBDIR/libvhc-main.so, linked
# against trunk_libs, with the cc flags of trunk_cflags (one per line,
# maybe unset) (tools/trunk-native.ss --stubs), and puts it first in
# trunk_libs. WORK (absolute) holds the capture files. Call it after
# trunk_check and trunk_compile. A problem: the helper says it, exit 2.
trunk_stubs() {
  tst_obj=$1
  tst_dir=$2
  tst_work=$3
  tst_any=
  for tst_f in "$tst_obj"/*/*.capi.c; do
    if [ -f "$tst_f" ]; then
      tst_any=1
      break
    fi
  done
  [ -n "$tst_any" ] || return 0
  mkdir -p "$tst_dir" || exit 2
  # The boot libraries, --, then the cc flags as arguments, one per
  # line; no globbing.
  tst_ifs=$IFS
  IFS='
'
  set -f
  set -- $trunk_libs -- ${trunk_cflags:-}
  set +f
  IFS=$tst_ifs
  tst_lib=$(cd "$root" && "$trunk_scheme" --libdirs "$trunk_libdirs" --libexts .sls \
    --program tools/trunk-native.ss --stubs "$trunk_boot/core" "$trunk_obj" "$tst_work" \
    "$tst_obj" "$tst_dir/libvhc-main.so" "$@")
  [ $? = 0 ] || die "the program's C stubs did not build (see above)"
  [ -n "$tst_lib" ] || return 0
  if [ -n "$trunk_libs" ]; then
    trunk_libs=$tst_lib'
'$trunk_libs
  else
    trunk_libs=$tst_lib
  fi
}

# trunk_ghc_run OUTDIR ARG...: GHC with the plugin and the boot db
# alone, -no-link. The .vcore files go to OUTDIR/<unit>/. Our flags
# come first: a user -package-db stacks on top, and a user +RTS with
# no -RTS can't eat them. Exit 1 when GHC fails, or GHC's status when
# it is above 128 (a signal, or a GHC RTS exit).
trunk_ghc_run() {
  tg_out=$1
  shift
  case $tg_out in
    *[\"\\\;]*) die "the VHC dir must not have \", \\ or ;: $tg_out" ;;
  esac
  "$trunk_ghc" -package-env - -clear-package-db -package-db "$trunk_db" \
    -no-link -fplugin-trustworthy \
    "-fplugin-library=$trunk_plugin;vhc-export;VHC.Export.Plugin;[\"$tg_out\",\"externals\"]" \
    "$@"
  tg_st=$?
  if [ $tg_st -gt 128 ]; then
    exit $tg_st
  elif [ $tg_st != 0 ]; then
    exit 1
  fi
}

# trunk_root CORE: the .vcore files under CORE/<unit>/ that define
# :Main.main (GHC's root, always in unit main). Sets trunk_roots (how
# many) and trunk_main (the last one).
trunk_root() {
  trunk_roots=0
  trunk_main=
  for tr_f in "$1"/*/*.vcore; do
    if [ -f "$tr_f" ] && grep -qF '(e "main" ":Main" "main")' "$tr_f"; then
      trunk_roots=$((trunk_roots + 1))
      trunk_main=$tr_f
    fi
  done
}

# trunk_compile CORE OUT: vhc-backend compile of every .vcore under
# CORE/<unit>/ into OUT, in one run, against trunk_obj. Exit 1 on a
# diag (status 1), 2 on any other failure.
trunk_compile() {
  tc_core=$1
  tc_out=$2
  set --
  for tc_f in "$tc_core"/*/*.vcore; do
    [ -f "$tc_f" ] && set -- "$@" "$tc_f"
  done
  [ $# -gt 0 ] || die "GHC wrote no .vcore into $tc_core"
  "$trunk_scheme" --script "$root/bin/vhc-backend" compile --out "$tc_out" \
    --iface-dir "$trunk_obj" "$@" >&2
  case $? in
    0) ;;
    1) exit 1 ;;
    *) exit 2 ;;
  esac
}

# trunk_link OBJ EXE ROOT: vhc-link of ROOT into EXE, with OBJ first,
# then trunk_obj, and trunk_libs. Exit 2 when it fails (EXE is then
# left as it was).
trunk_link() {
  tl_obj=$1
  tl_exe=$2
  tl_main=$3
  set --
  # One library per line; no globbing of the paths.
  tl_ifs=$IFS
  IFS='
'
  set -f
  for tl_l in $trunk_libs; do
    set -- "$@" --native "$tl_l"
  done
  set +f
  IFS=$tl_ifs
  "$trunk_scheme" --script "$root/bin/vhc-link" --obj "$tl_obj" --obj "$trunk_obj" "$@" \
    --out "$tl_exe" -- "$tl_main" >&2 || exit 2
}
