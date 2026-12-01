# Shared shell part of spike S6 (S06.T03), for run.sh and T04's
# numbers.sh. Sourced after spikes/m2-bench/common.sh and m2_init.
# POSIX sh.
#
# Sets S6_SPIKE (this dir), S6_BUILD (the repo's build dir: the
# runtime the product .so files are compiled against), S6_MODULES (the
# 11 primitive modules, not in vhc-backend's compile order).

S6_SPIKE=$M2_ROOT/spikes/s6-compile
S6_BUILD=$M2_ROOT/build
export S6_SPIKE

# The 11 of tests/run-hs.sls primitive-modules (s6_check_modules checks
# it).
S6_MODULES="GHC.Internal.Types GHC.Internal.Classes GHC.Internal.CString
GHC.Internal.Magic GHC.Internal.Magic.Dict GHC.Internal.Tuple
GHC.Internal.Debug GHC.Internal.Prim.Ext GHC.Internal.Prim.Panic
GHC.Internal.Prim.Exception GHC.Internal.Prim.PtrEq"

# s6_short MODULE: GHC.Internal.Magic.Dict -> Magic-Dict. A dotted
# name would break the tag's dot count.
s6_short() {
  echo "${1#GHC.Internal.}" | tr . -
}

# Each of S6_MODULES is in run-hs.sls's list, and the list has 11.
s6_check_modules() {
  for m in $S6_MODULES; do
    grep -q "\"$m\"" "$M2_ROOT/tests/run-hs.sls" ||
      m2_die "$m is not in tests/run-hs.sls primitive-modules"
  done
  [ "$(echo $S6_MODULES | wc -w)" -eq 11 ] || m2_die "S6_MODULES is not 11 modules"
}

# BOOT_DIR set, absolute, with the 11 .vcore files. Read only: it may
# be under the main checkout's build/ (the default boot store).
s6_check_boot() {
  [ -n "${BOOT_DIR:-}" ] || m2_die "BOOT_DIR not set"
  case $BOOT_DIR in
    /*) ;;
    *) m2_die "BOOT_DIR must be absolute: $BOOT_DIR" ;;
  esac
  case $BOOT_DIR in
    *[\ :\;\'\"\\]*) m2_die "BOOT_DIR has a bad char: $BOOT_DIR" ;;
  esac
  for m in $S6_MODULES; do
    [ -f "$BOOT_DIR/core/ghc-internal/$m.vcore" ] ||
      m2_die "no $BOOT_DIR/core/ghc-internal/$m.vcore"
  done
}

# m2_libdirs RT, extended: RT = $S6_BUILD gives the repo's own build
# (build/obj, build/gen), read only. Replaces common.sh's version.
m2_libdirs() {
  if [ "$1" = "$S6_BUILD" ]; then
    echo "$M2_ROOT::$S6_BUILD/obj:$S6_BUILD/gen"
  else
    echo "$M2_ROOT::$1/obj:$1/build/gen"
  fi
}

# s6_capture BIN OUT SECS [--dump] [--level N] [--arg X]... MODULE...
# One bin/vhc-backend compile --timings run of the MODULEs (full names)
# from BOOT_DIR, with BIN as scheme, from the repo root, under timeout
# and /usr/bin/time (and the pin).
#   --dump     also --dump-scheme; the dump is split per module
#   --level N  vhc-backend's --level (default 3)
#   --arg X    one more vhc-backend option word, before the files
#              (T04: --arg --iface-dir --arg DIR)
# Writes, in OUT:
#   obj/ghc-internal/  the objects
#   stdout, stderr, time (the /usr/bin/time line)
#   order              "MODULE SHORT" per module, in compile order
#   timings.mod        the modules' timing lines
#   timings.txt        the timing-total lines
#   dump/SHORT.ss      with --dump: each module's dump
# OUT is wiped first only if it is an empty dir or one of ours (it has
# .s6-capture). Returns 2 if OUT is not ours (or not a dir), an option
# has no value, the run fails or a module is missing.
s6_capture() {
  sc_bin=$1 sc_out=$2 sc_secs=$3
  shift 3
  sc_dump=
  sc_level=3
  sc_args=
  while :; do
    case ${1:-} in
      --dump) sc_dump=--dump-scheme; shift ;;
      --level|--arg)
        if [ $# -lt 2 ]; then
          echo "s6: s6_capture: $1 needs a value" >&2
          return 2
        fi
        case $1 in
          --level) sc_level=$2 ;;
          *) sc_args="$sc_args $2" ;;
        esac
        shift 2 ;;
      *) break ;;
    esac
  done
  if [ -e "$sc_out" ] && [ ! -d "$sc_out" ]; then
    echo "s6: $sc_out exists and is not a directory: not wiped" >&2
    return 2
  fi
  sc_n=$#
  sc_files=
  for m in "$@"; do
    sc_files="$sc_files $BOOT_DIR/core/ghc-internal/$m.vcore"
  done
  if [ -d "$sc_out" ] && [ ! -f "$sc_out/.s6-capture" ] &&
     [ -n "$(ls -A "$sc_out")" ]; then
    echo "s6: $sc_out is not empty and not ours: not wiped" >&2
    return 2
  fi
  rm -rf "$sc_out" || return 2
  mkdir -p "$sc_out/obj" "$sc_out/dump" || return 2
  : > "$sc_out/.s6-capture" || return 2
  # $pin, $sc_args and $sc_files: no space in a part (m2_init,
  # s6_check_boot; --arg words are the caller's).
  (cd "$M2_ROOT" &&
     timeout -k 10 "$sc_secs" /usr/bin/time -f '%e %U %S %M' -o "$sc_out/time" \
       $pin "$sc_bin" --script bin/vhc-backend compile --level "$sc_level" $sc_dump \
       --timings --out "$sc_out/obj" $sc_args $sc_files \
       > "$sc_out/stdout" 2> "$sc_out/stderr")
  sc_rc=$?
  if [ $sc_rc -ne 0 ]; then
    echo "s6: vhc-backend exit $sc_rc, see $sc_out/stderr" >&2
    return 2
  fi
  # A module's dump comes before its timing lines (§9.1, Note [Lowering
  # in compile] in vhc/backend/main.sls).
  (cd "$sc_out" && awk '
    /^timing-total / { print > "timings.txt"; next }
    /^timing / {
      if ($3 != cur) {
        cur = $3
        short = cur
        sub(/^GHC\.Internal\./, "", short)
        gsub(/\./, "-", short)
        if (dump) {
          f = "dump/" short ".ss"
          printf "%s", buf > f
          close(f)
        }
        buf = ""
        print cur, short > "order"
      }
      print > "timings.mod"
      next
    }
    { buf = buf $0 "\n" }
    END {
      if (buf != "") {
        print "s6: text after the last module" > "/dev/stderr"
        exit 1
      }
    }
  ' dump="$sc_dump" stdout) || return 2
  [ "$(wc -l < "$sc_out/order")" -eq "$sc_n" ] || {
    echo "s6: $sc_n modules given, $(wc -l < "$sc_out/order") compiled" >&2
    return 2
  }
  for m in "$@"; do
    [ -f "$sc_out/obj/ghc-internal/$m.so" ] || {
      echo "s6: no $sc_out/obj/ghc-internal/$m.so" >&2
      return 2
    }
  done
  return 0
}

# s6_wrapper DIR: writes DIR/scheme-s6, a scheme that puts settings.ss
# (S6_CP0, S6_TRIP) in front of every --script. Other uses pass
# through. Prints its path.
s6_wrapper() {
  mkdir -p "$1" || m2_die "cannot make $1"
  cat > "$1/scheme-s6" <<END
#!/bin/sh
# Written by spikes/s6-compile/lib.sh s6_wrapper.
if [ "\$1" = --script ]; then
  shift
  exec "$SCHEME" --script "$S6_SPIKE/settings.ss" "\$@"
fi
exec "$SCHEME" "\$@"
END
  chmod +x "$1/scheme-s6" || m2_die "cannot chmod $1/scheme-s6"
  echo "$1/scheme-s6"
}

# s6_timing_rows TAGBASE CFG FILE: rows TAGBASE.PHASE.CFG (CPU ms) of
# the timing-total lines in FILE, plus TAGBASE.total.CFG (their sum).
s6_timing_rows() {
  awk -v base="$1" -v cfg="$2" -v chez="$CHEZ" '
    function row(t, v, note) {
      printf "%s\t%s\t%.3f\t%.3f\t%.3f\tms\t1\t%s\n", t, chez, v, v, v, note
    }
    $1 == "timing-total" {
      row(base "." $2 "." cfg, $3, "vhc-backend phase CPU")
      s += $3
      n++
    }
    END {
      if (n == 0) exit 1
      row(base ".total." cfg, s, "sum of the phases")
    }
  ' "$3" || m2_die "no timing-total lines in $3"
}

# s6_retag OLDPREFIX NEWPREFIX CFG: on stdin, rows; rewrites each tag
# OLDPREFIX.X[-SUFFIX] to NEWPREFIX.X.CFG[-SUFFIX], for the metric
# suffixes of m2-bench and the kernels. Other rows are dropped. Variant
# names have hyphens, so the suffix list is explicit. CFG is a cp0
# part: if X ends in an rt part (.rtl2), CFG goes before it, as in
# config-tag (X.cp0off.rtl2).
s6_retag() {
  awk -v old="$1." -v new="$2." -v cfg="$3" '
    BEGIN { FS = OFS = "\t" }
    index($1, old) == 1 {
      t = substr($1, length(old) + 1)
      sfx = ""
      sfxs = "bytes|gc-count|gc|slowshare|ops|rss|proc-cpu|proc-wall|load-alloc|load"
      sfxs = sfxs "|retained|so|cpu|alloc|peak"
      if (match(t, "-(" sfxs ")$")) {
        sfx = substr(t, RSTART)
        t = substr(t, 1, RSTART - 1)
      }
      rt = ""
      if (match(t, /\.rt[a-z0-9]+$/)) {
        rt = substr(t, RSTART)
        t = substr(t, 1, RSTART - 1)
      }
      $1 = new t "." cfg rt sfx
      print
    }
  '
}

# s6_merge3 OUT FILE...: compile.ss merge of the row files into OUT.
# Uses m2_scheme with no root.
s6_merge3() {
  sm_out=$1
  shift
  # $@: paths with no space.
  m2_scheme 2 "" 120 "$sm_out" "$sm_out.time" "$M2_BENCH/compile.ss" merge "$@"
}
