;;; tools/bench-import.sh on a fake nofib git repo: the import (args,
;;; hc-opts, SOURCE, a patch, an own expected file, the marker), sums,
;;; digest, and the failures, which leave bench/a as it was. Then group
;;; b (bench-import-b.sh) on a fake cabal cache and a fake YCHR repo. No
;;; GHC, no network, no nofib checkout.
(import (chezscheme) (tests harness) (tests unit-util))

(define work "build/test-bench-import")
(define fake (string-append work "/nofib"))
(define root (string-append work "/root"))
(define inputs (string-append root "/nofib"))

;; Runs a setup command. A failure is a failed check, not odd errors later.
(define (setup! cmd)
  (check! (string-append "setup: " cmd) (= 0 (system cmd))))

;; Writes text to path (no newline added), making its dir first.
(define (put! path text)
  (setup! (string-append "mkdir -p $(dirname " path ")"))
  (call-with-output-file path (lambda (p) (put-string p text)) 'replace))

;; Text without its last newline.
(define (chomp s)
  (let ([n (string-length s)])
    (if (and (> n 0) (char=? (string-ref s (- n 1)) #\newline))
        (substring s 0 (- n 1))
        s)))

;; Stdout of a command that must work, without the last newline.
(define (output cmd)
  (let-values ([(status out err) (run-capture cmd)])
    (check-equal! (string-append "setup: " cmd) 0 status)
    (chomp out)))

;; git on the fake repo, with no user or system config.
(define git
  (string-append "env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE"
                 " GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git"
                 " -c user.name=t -c user.email=t@t -c commit.gpgsign=false"
                 " -c init.defaultBranch=main -C " fake))

;; The test's dirs.
(define dirs
  (string-append "BENCH_ROOT=" root " BENCH_BUILD_DIR=" work "/build"
                 " NOFIB_DIR=" fake))

;; No BENCH_* or NOFIB_DIR from the user; the test's dirs.
(define env (string-append bench-clean-env " -u NOFIB_DIR " dirs))

;; Runs the script with extra env settings (a string) and arguments.
(define (bench-import extra args)
  (run-capture (string-append env " " extra " sh tools/bench-import.sh " args)))

;; The text of file f of bench/a, "" if it is not there.
(define (a-file f) (slurp-or-empty (string-append root "/a/" f)))

;; The state of the vhc repo: its index and its status. safe.directory:
;; CI runs as another user than the owner. ls-files goes to a shell
;; variable, so a git failure is not hidden by the pipe.
(define vhc-git "git -c safe.directory=\"$PWD\"")
(define (vhc-state)
  (string-append
   (output (string-append "out=$(" vhc-git " ls-files --stage)"
                          " && printf '%s\\n' \"$out\" | sha256sum"))
   (output (string-append "GIT_OPTIONAL_LOCKS=0 " vhc-git
                          " status --porcelain"))))

(define vhc-before (vhc-state))

;;; The fake nofib: p1 with a parent-dir include, p2, p5 with slow=norm
;;; and noref (we give its stdout);
;;; p3 holds a bare repo layout, p4 has boot.sh. Two commits, then an
;;; edit and an untracked file in the work tree.

(setup! (string-append "rm -rf " work " && mkdir -p " work))
(put! (string-append fake "/nofib-common/NofibUtils.hs") "module NofibUtils where\n")
(put! (string-append fake "/spectral/grp/Common.hs") "common = 1\n")
(put! (string-append fake "/spectral/grp/p1/Makefile")
      "NORM_OPTS = 1\nSLOW_OPTS = 2\nSRC_DEPS = array\n")
(put! (string-append fake "/spectral/grp/p1/Main.hs")
      "{-# LANGUAGE CPP #-}\n#include \"../Common.hs\"\nmain = print common\n")
(put! (string-append fake "/spectral/grp/p1/p1.stdout") "1\n")
(put! (string-append fake "/spectral/grp/p1/p1.slowstdout") "2\n")
(put! (string-append fake "/spectral/p2/Makefile")
      "NORM_OPTS = 3\nSLOW_OPTS = 4\nSRC_RUNTEST_OPTS += +RTS -K1m -RTS\n")
(put! (string-append fake "/spectral/p2/Main.hs") "main = putStrLn \"p2\"\n")
(put! (string-append fake "/spectral/p2/p2.stdout") "old\n")
(put! (string-append fake "/spectral/p5/Makefile") "NORM_OPTS = 1\nSLOW_OPTS = 1\n")
(put! (string-append fake "/spectral/p5/Main.hs") "main = return ()\n")
(put! (string-append fake "/spectral/p3/Makefile") "NORM_OPTS = 1\n")
(put! (string-append fake "/spectral/p3/Main.hs") "main = return ()\n")
(put! (string-append fake "/spectral/p3/HEAD") "ref: refs/heads/main\n")
(put! (string-append fake "/spectral/p3/objects/x") "x\n")
(put! (string-append fake "/spectral/p3/refs/x") "x\n")
(put! (string-append fake "/spectral/p4/Makefile") "NORM_OPTS = 1\n")
(put! (string-append fake "/spectral/p4/Main.hs") "main = return ()\n")
(put! (string-append fake "/spectral/p4/boot.sh") "exit 1\n")
(setup! (string-append git " init -q && " git " add -A && " git " commit -q -m c1"))
(define c1 (output (string-append git " rev-parse HEAD")))
(put! (string-append fake "/spectral/p2/p2.stdout") "p2\n")
(setup! (string-append git " commit -q -a -m c2"))
(define c2 (output (string-append git " rev-parse HEAD")))
(put! (string-append fake "/spectral/grp/p1/Main.hs") "main = print dirty\n")
(put! (string-append fake "/spectral/grp/p1/junk.txt") "junk\n")

;; The state of the fake nofib: status (no index refresh), index, HEAD.
(define (fake-state)
  (string-append (output (string-append "GIT_OPTIONAL_LOCKS=0 " git
                                        " status --porcelain"))
                 (output (string-append "sha256sum " fake "/.git/index"))
                 (output (string-append git " rev-parse HEAD"))))
(define fake-before (fake-state))

;;; bench/nofib: the commit, the list, a patch, an own expected file.

(define programs
  (string-append "name\tpath\tfirst\tnorm_args\tslow_args\tpkgs\n"
                 "p1\tspectral/grp/p1\tslow\t-\t7\tarray\n"
                 "p2\tspectral/p2\tnorm\t5 6\t-\t-\n"
                 "p5\tspectral/p5\tnorm\t-\t9\t-\n"))

(define patch
  (string-append "diff --git a/Main.hs b/Main.hs\n"
                 "--- a/Main.hs\n+++ b/Main.hs\n"
                 "@@ -2,2 +2,2 @@\n"
                 " #include \"Common.hs\"\n"
                 "-main = print common\n"
                 "+main = print (common + 1)\n"
                 "diff --git a/Digest.hs b/Digest.hs\n"
                 "new file mode 100644\n"
                 "--- /dev/null\n+++ b/Digest.hs\n"
                 "@@ -0,0 +1 @@\n"
                 "+digest = 1\n"))

(define header "name\tmode\tfile\tbytes\tsha256\n")

;; Writes bench/nofib with this expected.tsv.
(define (inputs! expected)
  (setup! (string-append "rm -rf " inputs))
  (put! (string-append inputs "/commit") (string-append c2 "\n"))
  (put! (string-append inputs "/programs.tsv") programs)
  (put! (string-append inputs "/expected.tsv") expected)
  (put! (string-append inputs "/patches/p1.patch") patch)
  (put! (string-append inputs "/expected/p1/slow/stdout") "own slow\n")
  (put! (string-append inputs "/expected/p5/norm/stdout") "own p5\n")
  (put! (string-append inputs "/expected/p5/slow/stdout") "own p5 slow\n"))

;;; The happy path

(inputs! header)
(let-values ([(status out err) (bench-import "" "import a --unchecked")])
  (check-equal! "unchecked: status 0" 0 status)
  (check! "unchecked: says so" (contains? out "3 programs, nofib ")))
(check! "unchecked: marker" (contains? (a-file ".import") "sums unchecked"))

(define sums
  (let-values ([(status out err) (bench-import "" "sums a")])
    (check-equal! "sums: status 0" 0 status)
    out))
(let-values ([(status out err) (bench-import "" "sums a")])
  (check-equal! "sums: stable" sums out))
(check-equal! "sums: header and order"
              '("name\tmode\tfile" "p1\tnorm\texit" "p1\tnorm\tstdout" "p1\tslow\texit"
                "p1\tslow\tstdout" "p2\tnorm\texit" "p2\tnorm\tstdout" "p2\tslow\texit"
                "p2\tslow\tstdout" "p5\tnorm\texit" "p5\tnorm\tstdout" "p5\tslow\texit"
                "p5\tslow\tstdout")
              (map (lambda (l)
                     ;; The first 3 fields: name, mode, file.
                     (let* ([f (split-tabs l)]
                            [name (list-ref f 0)]
                            [mode (list-ref f 1)]
                            [file (list-ref f 2)])
                       (string-append name "\t" mode "\t" file)))
                   (split-lines sums)))
(let ([h (output "printf 'own slow\\n' | sha256sum | cut -c 1-64")])
  (check! "sums: bytes and sha256 of p1 slow stdout"
          (contains? sums (string-append "p1\tslow\tstdout\t9\t" h))))

(inputs! sums)
(let-values ([(status out err) (bench-import "" "import a")])
  (check-equal! "import: status 0" 0 status)
  (check-equal! "import: output"
                (string-append "a/p1: spectral/grp/p1\na/p2: spectral/p2\n"
                               "a/p5: spectral/p5\n"
                               "bench-import: a: 3 programs, nofib " (substring c2 0 12)
                               ", sums ok\n")
                out))
(check-equal! "p1: args, first on top, slow changed" "slow 7\nnorm 1\n"
              (a-file "p1/args"))
(check-equal! "p2: args, norm changed" "norm 5 6\nslow 4\n" (a-file "p2/args"))
(check-equal! "p1: hc-opts" "-hide-all-packages -package base -package array\n"
              (a-file "p1/hc-opts"))
(check-equal! "p2: hc-opts" "-hide-all-packages -package base\n" (a-file "p2/hc-opts"))
(check-equal! "p1: Common.hs copied" "common = 1\n" (a-file "p1/Common.hs"))
(check-equal! "p1: include rewritten, patched, from the commit"
              "{-# LANGUAGE CPP #-}\n#include \"Common.hs\"\nmain = print (common + 1)\n"
              (a-file "p1/Main.hs"))
(check-equal! "p1: Digest.hs made" "digest = 1\n" (a-file "p1/Digest.hs"))
(check! "Digest.hs not at the vhc root or in work"
        (not (or (file-exists? "Digest.hs")
                 (file-exists? (string-append work "/Digest.hs"))
                 (file-exists? (string-append work "/build/import/a/Digest.hs")))))
(check! "p1: no untracked file"
        (not (file-exists? (string-append root "/a/p1/junk.txt"))))
(check-equal! "p1: own slow stdout" "own slow\n" (a-file "p1/expected/slow/stdout"))
(check-equal! "p1: nofib's norm stdout" "1\n" (a-file "p1/expected/norm/stdout"))
(check-equal! "p2: stdout of c2" "p2\n" (a-file "p2/expected/slow/stdout"))
(let ([s1 (a-file "p1/SOURCE")] [s2 (a-file "p2/SOURCE")])
  (for-each
   (lambda (w) (check! (string-append "p1 SOURCE: " w) (contains? s1 w)))
   (list (string-append "nofib spectral/grp/p1, commit " c2
                        ", https://gitlab.haskell.org/ghc/nofib")
         "not in this repository" "Measured mode: slow."
         "Args scaled (D178 (3)): slow 7 (nofib: 2)"
         "Patched: bench/nofib/patches/p1.patch" "Own expected: slow/stdout"
         "patched:include" "bench/nofib/README.md"))
  (for-each
   (lambda (w) (check! (string-append "p2 SOURCE: " w) (contains? s2 w)))
   '("RTS flags dropped: -V0 -K1m" "Patched: no" "Own expected: -"
     "Measured mode: norm.")))
(check! "p5 SOURCE: slow=norm and noref dropped, args scaled"
        (contains? (a-file "p5/SOURCE") "Converter notes: rts:-V0\n"))
(check! "p5 SOURCE: own stdout"
        (contains? (a-file "p5/SOURCE") "Own expected: norm/stdout slow/stdout\n"))

(define digest
  (let-values ([(status out err) (bench-import "" "digest a")])
    (check-equal! "digest: status 0" 0 status)
    (chomp out)))
(check-equal! "marker" (string-append "commit " c2 "\ndigest " digest "\nsums checked\n")
              (a-file ".import"))
(check-equal! "fake nofib untouched" fake-before (fake-state))

;;; Failures: exit 2, the message, bench/a as it was.

;; What must not change in bench/a: the marker and a patched file.
(define (a-state) (string-append (a-file ".import") (a-file "p1/Main.hs")))
(define good (a-state))

;; Runs the import with extra env, wants status 2 and msg on stderr.
(define (fails! what extra msg)
  (let-values ([(status out err) (bench-import extra "import a")])
    (check-equal! (string-append what ": status 2") 2 status)
    (check! (string-append what ": message") (contains? err msg))
    (check-equal! (string-append what ": bench/a as it was") good (a-state))))

(put! (string-append inputs "/expected/p1/slow/stdout") "own slox\n")
(fails! "wrong sha" ""
        "a/p1/expected/slow/stdout: sha256 differs from bench/nofib/expected.tsv")
(put! (string-append inputs "/expected/p1/slow/stdout") "own slow!\n")
(fails! "bytes differ" "" "a/p1/expected/slow/stdout: bytes differ")

;; The lines joined, without p2's norm stdout row.
(define (without-row lines)
  (cond
    [(null? lines) ""]
    [(starts-with? (car lines) "p2\tnorm\tstdout") (without-row (cdr lines))]
    [else (string-append (car lines) "\n" (without-row (cdr lines)))]))
(inputs! (without-row (split-lines sums)))
(fails! "missing row" "" "a/p2/expected/norm/stdout: no row in expected.tsv")

(inputs! (string-append sums "p2\tnorm\tstderr\t0\t"
                        "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
                        "\n"))
(fails! "row without a file" "" "expected.tsv: p2 norm stderr: no such file")

(inputs! sums)
(put! (string-append inputs "/patches/p1.patch")
      "--- a/Main.hs\n+++ b/Main.hs\n@@ -1,1 +1,1 @@\n-nothing like this\n+x\n")
(fails! "bad patch" "" "p1: patches/p1.patch does not apply")

(inputs! sums)
(put! (string-append inputs "/patches/zz.patch") patch)
(fails! "patch for no program" "" "no program zz in programs.tsv")

(inputs! sums)
(put! (string-append inputs "/expected/zz/slow/stdout") "x\n")
(fails! "override for no program" "" "no program zz in programs.tsv")

(inputs! sums)
(put! (string-append inputs "/programs.tsv")
      (string-append "name\tpath\tfirst\tnorm_args\tslow_args\tpkgs\n"
                     "p1\tspectral/grp/p1\tfast\t-\t7\tarray\n"))
(fails! "bad first" "" "programs.tsv:2: first: want norm or slow, got fast")

(put! (string-append inputs "/programs.tsv")
      (string-append "name\tpath\tfirst\tnorm_args\tslow_args\tpkgs\n"
                     "p1\tspectral/grp/p1\tslow\t-\t7\t-\n"))
(setup! (string-append "rm -rf " inputs "/expected/p5"))
(fails! "SRC_DEPS not in pkgs" "" "p1: SRC_DEPS has array, not in pkgs")

;; The clone hint for commit c and dir.
(inputs! sums)
(put! (string-append inputs "/patches/p1.patch")
      (string-append "diff --git a/../evil b/../evil\nnew file mode 100644\n"
                     "--- /dev/null\n+++ b/../evil\n@@ -0,0 +1 @@\n+evil\n"))
(fails! "../ patch" "" "p1: patches/p1.patch does not apply")
(check! "../ patch: no evil file"
        (not (or (file-exists? (string-append work "/build/import/a/evil"))
                 (file-exists? (string-append work "/build/import/evil")))))

;; programs.tsv with this row only.
(define (one-row! row)
  (put! (string-append inputs "/programs.tsv")
        (string-append "name\tpath\tfirst\tnorm_args\tslow_args\tpkgs\n" row)))

(inputs! sums)
(one-row! "p3\tspectral/p3\tnorm\t-\t-\t-\n")
(put! (string-append inputs "/patches/p3.patch") patch)
(setup! (string-append "rm -rf " inputs "/patches/p1.patch " inputs "/expected"))
(fails! "repo in the program dir" ""
        "p3: git finds a repository at or above the staging dir")

(inputs! sums)
(one-row! "p4\tspectral/p4\tnorm\t-\t-\t-\n")
(setup! (string-append "rm -rf " inputs "/patches " inputs "/expected"))
(fails! "boot.sh" "" "p4: boot.sh program, the import needs no GHC")

(inputs! sums)
(one-row! "p2\tspectral/p2\tnorm\t-\t-\t-")
(fails! "programs.tsv: no final newline" "" "programs.tsv: no final newline")

(inputs! "name\tmode\tfile\n")
(fails! "bad expected.tsv header" "" "expected.tsv: line 1 is not the header")

(inputs! sums)
(put! (string-append inputs "/commit") "xyz\n")
(fails! "bad commit" "" "commit: want one line with 40 hex digits")

(inputs! sums)
(fails! "build dir in NOFIB_DIR" (string-append "BENCH_BUILD_DIR=" fake "/stage")
        "BENCH_BUILD_DIR is inside NOFIB_DIR")
(check! "build dir in NOFIB_DIR: nothing made"
        (not (file-exists? (string-append fake "/stage"))))
(fails! "build dir holds BENCH_ROOT" (string-append "BENCH_BUILD_DIR=" work)
        "BENCH_BUILD_DIR holds BENCH_ROOT")

(define (clone-line c dir)
  (string-append "clone nofib at " c " into " dir
                 ": git clone https://gitlab.haskell.org/ghc/nofib " dir
                 " && git -C " dir " checkout " c "\n"))

(inputs! sums)
(fails! "no NOFIB_DIR" "NOFIB_DIR=/nonexistent" (clone-line c2 "/nonexistent"))
(setup! (string-append "mkdir -p " work "/plain"))
(fails! "NOFIB_DIR not a repo" (string-append "NOFIB_DIR=" work "/plain")
        (clone-line c2 (string-append work "/plain")))
(put! (string-append inputs "/commit") (string-append c1 "\n"))
(fails! "wrong HEAD" ""
        (string-append "nofib in " fake " is at " c2 ", not " c1 ": git -C " fake
                       " fetch && git -C " fake " checkout " c1 "\n"))

(inputs! sums)
(setup! (string-append "mv " root "/a/.import " work "/marker"))
(let-values ([(status out err) (bench-import "" "import a")])
  (check-equal! "no marker: status 2" 2 status)
  (check! "no marker: refused" (contains? err "was not made by bench-import: refusing"))
  (check-equal! "no marker: bench/a intact" "digest = 1\n" (a-file "p1/Digest.hs")))
(setup! (string-append "mv " work "/marker " root "/a/.import"))

(setup! (string-append "mv " root "/a " root "/a-real && ln -s a-real " root "/a"))
(fails! "bench/a a symlink" "" "was not made by bench-import: refusing")
(check-equal! "bench/a a symlink: target intact" good
              (string-append (slurp-or-empty (string-append root "/a-real/.import"))
                             (slurp-or-empty (string-append root "/a-real/p1/Main.hs"))))
(setup! (string-append "rm " root "/a && mv " root "/a-real " root "/a"))

(let-values ([(status out err) (bench-import "" "import a --unchecked x")])
  (check-equal! "usage: status 2" 2 status)
  (check! "usage: message" (contains? err "usage: bench-import.sh")))

(let-values ([(status out err)
              (bench-import (string-append "BENCH_ROOT=" work "/empty") "sums a")])
  (check-equal! "sums, no bench/a: status 2" 2 status)
  (check! "sums, no bench/a: message"
          (contains? err (string-append "no " work "/empty/a: make bench-import"))))

(let-values ([(status out err) (bench-import "" "import c")])
  (check-equal! "group c: status 2" 2 status)
  (check! "group c: message" (contains? err "nothing to import for group c")))

(let-values ([(status out err)
              (run-capture (string-append bench-clean-env " -u NOFIB_DIR -u MAKEFLAGS"
                                          " -u MAKELEVEL -u MFLAGS " dirs
                                          " make -s bench-import GROUP=c"))])
  (check! "make GROUP=c: fails" (not (= 0 status)))
  (check! "make GROUP=c: message" (contains? err "nothing to import for group c")))

(define digest-cmd (string-append env " sh tools/bench-import.sh digest a"))
(put! (string-append inputs "/patches/p1.patch") (string-append patch "\n"))
(check! "digest: follows the inputs" (not (string=? digest (output digest-cmd))))
(inputs! sums)
(check-equal! "digest: back" digest (output digest-cmd))

;;; The runner's check (bench-import.sh check, from bench-suite.sh).

;; Runs bench-suite.sh list a. Returns status, stdout and stderr.
(define (list-a extra)
  (run-capture (string-append env " " extra " sh tools/bench-suite.sh list a")))

(let-values ([(status out err) (list-a "")])
  (check-equal! "list a, fresh: status 0" 0 status)
  (check-equal! "list a, fresh: programs" "p1\np2\np5\n" out))
(put! (string-append inputs "/programs.tsv")
      (string-append programs "p6\tx\tnorm\t-\t-\t-\n"))
(let-values ([(status out err) (list-a "")])
  (check-equal! "list a, stale: status 2" 2 status)
  (check! "list a, stale: message"
          (contains? err "/a is stale: make bench-import GROUP=a")))
(inputs! sums)
(setup! (string-append "mv " root "/a " work "/a-away"))
(let-values ([(status out err) (list-a "")])
  (check-equal! "list a, missing: status 2" 2 status)
  (check! "list a, missing: message"
          (contains? err "/a is missing: make bench-import GROUP=a")))
(setup! (string-append "mv " work "/a-away " root "/a"))
(setup! (string-append "mv " root "/a/.import " work "/marker"))
(let-values ([(status out err) (list-a "")])
  (check-equal! "list a, no marker: status 2" 2 status)
  (check! "list a, no marker: message"
          (contains? err "/a was not made by bench-import: remove it, then make")))
(setup! (string-append "mv " work "/marker " root "/a/.import"))
(let-values ([(status out err) (list-a (string-append "BENCH_ROOT=" work "/empty"))])
  (check-equal! "list a, no bench/nofib/commit: status 0" 0 status))
(let-values ([(status out err) (bench-import "" "check b")])
  (check-equal! "check b: status 0" 0 status))
(let-values ([(status out err) (bench-import "" "check a")])
  (check-equal! "check a, fresh: status 0" 0 status))

(setup! (string-append "cp " root "/a/.import " work "/marker && sed -i"
                       " 's/^sums checked$/sums unchecked/' " root "/a/.import"))
(let-values ([(status out err) (list-a "")])
  (check-equal! "list a, unchecked: status 2" 2 status)
  (check! "list a, unchecked: message"
          (contains? err "/a was imported unchecked: make bench-import GROUP=a")))
(setup! (string-append "mv " work "/marker " root "/a/.import"))

(setup! (string-append "mv " root "/a " root "/a-real && ln -s a-real " root "/a"))
(let-values ([(status out err) (list-a "")])
  (check-equal! "list a, symlink: status 2" 2 status)
  (check! "list a, symlink: message" (contains? err "/a was not made by bench-import")))
(setup! (string-append "rm " root "/a && mv " root "/a-real " root "/a"))

;; report reads only group files: no check, so its own error.
(setup! (string-append "mv " root "/a " work "/a-away"))
(let-values ([(status out err)
              (run-capture (string-append env " BENCH_OUT=" work "/out"
                                          " sh tools/bench-suite.sh report a"))])
  (check-equal! "report a, no bench/a: status 2" 2 status)
  (check! "report a: no check" (not (contains? err "is missing")))
  (check! "report a: its own error" (contains? err "no group file")))
(setup! (string-append "mv " work "/a-away " root "/a"))

;; A copy of the tools: the digest covers them too.
(define copy (string-append work "/copy"))
(setup! (string-append "mkdir -p " copy "/tools && cp tools/bench-import.sh"
                       " tools/nofib-convert.sh tools/nofib-lib.sh tools/nofib-vars.awk "
                       copy "/tools/"))
(define copy-cmd
  (string-append bench-clean-env " -u NOFIB_DIR BENCH_ROOT=" (current-directory) "/" root
                 " sh " copy "/tools/bench-import.sh digest a"))
(check-equal! "digest: same for a copy of the tools" digest (output copy-cmd))
(setup! (string-append "echo '# x' >> " copy "/tools/nofib-lib.sh"))
(check! "digest: covers the tools" (not (string=? digest (output copy-cmd))))


;;; Group b (tools/bench-import-b.sh): a fake BENCH_CABAL_DIR with two
;;; hand-made tarballs and a fake YCHR repo.

(define bw (string-append work "/b"))
(define bsrc (string-append bw "-src"))
(define btars (string-append bw "-tars"))
(define bcabal (string-append bw "-cabal"))
(define ychr (string-append bw "-ychr"))
(define broot (string-append bw "-root"))
(define bb (string-append broot "/b"))
(define hk (string-append bcabal "/packages/hackage.haskell.org"))
(define foo-tar (string-append hk "/foo/1.0/foo-1.0.tar.gz"))
(define bar-tar (string-append hk "/bar/2.0/bar-2.0.tar.gz"))

;; Sha256 of a file.
(define (sha f) (output (string-append "sha256sum " f " | cut -c 1-64")))

;; Makes btars/NAME.tar.gz from dir top under bsrc/from.
(define (tar! name from top)
  (setup! (string-append "mkdir -p " btars " && tar -czf " btars "/" name ".tar.gz -C "
                         bsrc "/" from " " top)))

(put! (string-append bsrc "/foo/foo-1.0/foo.cabal") "name: foo\n")
(put! (string-append bsrc "/foo/foo-1.0/src/Foo.hs") "module Foo where\n")
(put! (string-append bsrc "/bar/bar-2.0/data/a.json") "[1]\n")
(put! (string-append bsrc "/bar/bar-2.0/data/b.json") "[2]\n")
(put! (string-append bsrc "/top/other/data/a.json") "[1]\n")
(put! (string-append bsrc "/sym/bar-2.0/data/a.json") "[1]\n")
(setup! (string-append "ln -s a.json " bsrc "/sym/bar-2.0/data/l.json"))
(tar! "foo-1.0" "foo" "foo-1.0")
(tar! "bar-2.0" "bar" "bar-2.0")
(tar! "top" "top" "other")
(tar! "sym" "sym" "bar-2.0")
(put! (string-append bsrc "/hard/bar-2.0/data/a.json") "[1]\n")
(setup! (string-append "ln " bsrc "/hard/bar-2.0/data/a.json " bsrc "/hard/bar-2.0/data/h.json"))
(tar! "hard" "hard" "bar-2.0")
;; A member with an absolute name.
(setup! (string-append "tar -czPf " btars "/abs.tar.gz " (current-directory) "/" bsrc
                       "/bar/bar-2.0/data/a.json"))
(define foo-sha (sha (string-append btars "/foo-1.0.tar.gz")))
(define bar-sha (sha (string-append btars "/bar-2.0.tar.gz")))

;; git on the fake YCHR repo, as git above.
(define ygit
  (string-append "env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE"
                 " GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git"
                 " -c user.name=t -c user.email=t@t -c commit.gpgsign=false"
                 " -c init.defaultBranch=main -C " ychr))
(put! (string-append ychr "/src/A.hs") "a1\n")
(put! (string-append ychr "/LICENSE") "BSD\n")
(setup! (string-append ygit " init -q && " ygit " add -A && " ygit " commit -q -m c1"))
(define y1 (output (string-append ygit " rev-parse HEAD")))
(put! (string-append ychr "/src/A.hs") "a2\n")
(setup! (string-append ygit " commit -q -a -m c2"))
(put! (string-append ychr "/src/A.hs") "dirty\n")
(put! (string-append ychr "/junk.txt") "junk\n")
(define (ychr-state)
  (string-append (output (string-append "GIT_OPTIONAL_LOCKS=0 " ygit " status --porcelain"))
                 (output (string-append "sha256sum " ychr "/.git/index"))
                 (output (string-append ygit " rev-parse HEAD"))))
(define ychr-before (ychr-state))

(define bpatch
  (string-append "diff --git a/src/Foo.hs b/src/Foo.hs\n"
                 "--- a/src/Foo.hs\n+++ b/src/Foo.hs\n"
                 "@@ -1 +1,2 @@\n module Foo where\n+foo = 1\n"
                 "diff --git a/New.hs b/New.hs\n"
                 "new file mode 100644\n"
                 "--- /dev/null\n+++ b/New.hs\n"
                 "@@ -0,0 +1 @@\n+new = 1\n"))
(define p1-tsv
  (string-append "hackage\tfoo\t1.0\t" foo-sha "\ngit\tYCHR_DIR\t" y1 "\tychr\n"))
(define p2-tsv (string-append "hackage\tbar\t2.0\t" bar-sha "\tdata/a.json\n"))

;; The good cache and inputs: p1 (foo, ychr, a patch), p2 (a file of
;; bar), p3 (no upstream.tsv).
(define (b-reset!)
  (setup! (string-append "mkdir -p " hk "/foo/1.0 " hk "/bar/2.0 " bb "/p3"
                         " && cp " btars "/foo-1.0.tar.gz " foo-tar
                         " && cp " btars "/bar-2.0.tar.gz " bar-tar
                         " && rm -rf " bb "/p1/patches " bb "/p2/patches"))
  (put! (string-append bb "/p1/upstream.tsv") p1-tsv)
  (put! (string-append bb "/p1/patches/foo-1.0.patch") bpatch)
  (put! (string-append bb "/p2/upstream.tsv") p2-tsv)
  (put! (string-append bb "/p3/SOURCE") "ours\n"))
(b-reset!)
(define (cabal-state)
  (output (string-append "cd " bcabal " && find . -type f | LC_ALL=C sort"
                         " | xargs sha256sum | sha256sum")))
(define cabal-before (cabal-state))

(define bdirs
  (string-append "BENCH_ROOT=" broot " BENCH_BUILD_DIR=" bw "-build"
                 " BENCH_CABAL_DIR=" bcabal " YCHR_DIR=" ychr))
(define benv (string-append bench-clean-env " -u NOFIB_DIR -u YCHR_DIR " bdirs))
(define (bench-import-b extra args)
  (run-capture (string-append benv " " extra " sh tools/bench-import.sh " args)))
(define (b-file f) (slurp-or-empty (string-append bb "/" f)))
(define (b-digest p)
  (output (string-append benv " sh tools/bench-import.sh digest b " p)))

(define b-out
  (string-append "b/p1: foo-1.0 ychr\nb/p2: bar-2.0\n"
                 "bench-import: b: 2 projects with upstream code, ok\n"))
(let-values ([(status out err) (bench-import-b "" "import b")])
  (check-equal! "b: status 0" 0 status)
  (check-equal! "b: output" b-out out)
  (check-equal! "b: no stderr" "" err))
(check-equal! "b: foo patched" "module Foo where\nfoo = 1\n"
              (b-file "p1/upstream/foo-1.0/src/Foo.hs"))
(check-equal! "b: foo.cabal" "name: foo\n" (b-file "p1/upstream/foo-1.0/foo.cabal"))
(check-equal! "b: New.hs made" "new = 1\n" (b-file "p1/upstream/foo-1.0/New.hs"))
(check! "b: New.hs not at the vhc root or in staging"
        (not (or (file-exists? "New.hs")
                 (file-exists? (string-append bw "-build/import-b/p1/New.hs"))
                 (file-exists? (string-append bw "-build/import-b/p1/new/New.hs")))))
(check-equal! "b: ychr from c1" "a1\n" (b-file "p1/upstream/ychr/src/A.hs"))
(check-equal! "b: ychr LICENSE" "BSD\n" (b-file "p1/upstream/ychr/LICENSE"))
(check! "b: no untracked file" (not (file-exists? (string-append bb "/p1/upstream/ychr/junk.txt"))))
(check-equal! "b: p2 a.json" "[1]\n" (b-file "p2/upstream/bar-2.0/data/a.json"))
(check! "b: p2 only a.json" (not (file-exists? (string-append bb "/p2/upstream/bar-2.0/data/b.json"))))
(check! "b: p3 has no upstream" (not (file-exists? (string-append bb "/p3/upstream"))))

(define bdig (b-digest "p1"))
(check-equal! "b: marker" (string-append "digest " bdig "\n") (b-file "p1/upstream/.import"))
(check-equal! "b: digest stable" bdig (b-digest "p1"))
(put! (string-append bb "/p1/upstream.tsv") (string-append p1-tsv "\n"))
(check! "b: digest follows upstream.tsv" (not (string=? bdig (b-digest "p1"))))
(b-reset!)
(check-equal! "b: digest back" bdig (b-digest "p1"))
(put! (string-append bb "/p1/patches/foo-1.0.patch") (string-append bpatch "\n"))
(check! "b: digest follows the patch" (not (string=? bdig (b-digest "p1"))))
(b-reset!)
(define bcopy (string-append bw "-copy"))
(setup! (string-append "mkdir -p " bcopy "/tools && cp tools/bench-import-b.sh " bcopy "/tools/"))
(define bcopy-cmd
  (string-append bench-clean-env " BENCH_ROOT=" (current-directory) "/" broot
                 " sh " bcopy "/tools/bench-import-b.sh digest p1"))
(check-equal! "b: digest same for a copy of the tool" bdig (output bcopy-cmd))
(setup! (string-append "echo '# x' >> " bcopy "/tools/bench-import-b.sh"))
(check! "b: digest covers the tool" (not (string=? bdig (output bcopy-cmd))))

;; PROGS.
(put! (string-append bb "/p1/upstream/sentinel") "s\n")
(let-values ([(status out err) (bench-import-b "" "import b p2")])
  (check-equal! "b p2: status 0" 0 status)
  (check-equal! "b p2: output"
                "b/p2: bar-2.0\nbench-import: b: 1 projects with upstream code, ok\n" out))
(check-equal! "b p2: p1 left alone" "s\n" (b-file "p1/upstream/sentinel"))
(let-values ([(status out err) (bench-import-b "" "import b")])
  (check-equal! "b again: status 0" 0 status))
(check-equal! "b again: p1 replaced" "" (b-file "p1/upstream/sentinel"))
(let-values ([(status out err) (bench-import-b "" "import b zz")])
  (check-equal! "b zz: status 2" 2 status)
  (check! "b zz: message" (contains? err "no program b/zz")))
(let-values ([(status out err) (bench-import-b "" "import b foo.bar")])
  (check-equal! "b foo.bar: status 2" 2 status)
  (check! "b foo.bar: message" (contains? err "bad program name b/foo.bar")))
(let-values ([(status out err) (bench-import-b "" "import b p3")])
  (check-equal! "b p3: status 0" 0 status)
  (check! "b p3: skipped" (contains? err "b/p3: no upstream.tsv, skipped"))
  (check! "b p3: 0 projects" (contains? out "b: 0 projects")))

;;; check b: the markers, for bench-suite.sh. It never writes.

(define (b-marks)
  (string-append (b-file "p1/upstream/.import") (b-file "p2/upstream/.import")))
(define (b-check! what args want msg)
  (let ([before (b-marks)])
    (let-values ([(status out err) (bench-import-b "" args)])
      (check-equal! (string-append "check " what ": status") want status)
      (check! (string-append "check " what ": message") (contains? err msg))
      (check-equal! (string-append "check " what ": markers kept") before (b-marks)))))
(b-check! "b" "check b" 0 "")
(b-check! "b p2" "check b p2" 0 "")
(b-check! "b p3" "check b p3" 0 "")
(put! (string-append bb "/p1/upstream.tsv") (string-append p1-tsv "\n"))
(b-check! "b, p1 stale" "check b" 2 "b/p1/upstream is stale: make bench-import GROUP=b")
(b-check! "b p2, p1 stale" "check b p2" 0 "")
(b-reset!)
(setup! (string-append "mv " bb "/p1/upstream/.import " bw "-marker"))
(b-check! "b, no marker" "check b" 2
          "b/p1/upstream/.import is missing: make bench-import GROUP=b")
(setup! (string-append "mv " bw "-marker " bb "/p1/upstream/.import"))
(setup! (string-append "mv " bb "/p1/upstream " bb "/p1/real && ln -s real " bb "/p1/upstream"))
(b-check! "b, symlink" "check b" 2 "upstream/.import is missing")
(setup! (string-append "rm " bb "/p1/upstream && mv " bb "/p1/real " bb "/p1/upstream"))
(b-check! "b, back" "check b" 0 "")

;;; lint b: the row check only. No cache, no YCHR_DIR, writes nothing.

(let ([before (b-marks)])
  (let-values ([(status out err)
                (bench-import-b "BENCH_CABAL_DIR=/nonexistent YCHR_DIR=/nonexistent"
                                "lint b p1 p2 p3")])
    (check-equal! "lint b p1 p2 p3: status 0" 0 status)
    (check-equal! "lint b p1 p2 p3: quiet" "" (string-append out err))
    (check-equal! "lint b: markers kept" before (b-marks))))
(let-values ([(status out err) (bench-import-b "" "lint b")])
  (check-equal! "lint b, no PROG: status 2" 2 status))
(let-values ([(status out err) (bench-import-b "" "lint b zz")])
  (check-equal! "lint b zz: status 2" 2 status)
  (check! "lint b zz: message" (contains? err "no program b/zz")))

;;; Group b failures: exit 2, the message, every upstream/ as it was.

(put! (string-append bb "/p1/upstream/sentinel") "s\n")
(define (b-state)
  (apply string-append
         (map b-file '("p1/upstream/.import" "p1/upstream/foo-1.0/src/Foo.hs"
                       "p1/upstream/sentinel" "p2/upstream/.import"
                       "p2/upstream/bar-2.0/data/a.json"))))
(define bgood (b-state))
(define (b-fails! what extra msg)
  (let-values ([(status out err) (bench-import-b extra "import b")])
    (check-equal! (string-append "b " what ": status 2") 2 status)
    (check! (string-append "b " what ": message") (contains? err msg))
    (check-equal! (string-append "b " what ": upstream/ as it was") bgood (b-state)))
  (b-reset!))

;; Sets p2's upstream.tsv, or p1's.
(define (p2! tsv) (put! (string-append bb "/p2/upstream.tsv") tsv))
(define (p1! tsv) (put! (string-append bb "/p1/upstream.tsv") tsv))

(setup! (string-append "printf x | dd of=" bar-tar " bs=1 seek=20 conv=notrunc 2>/dev/null"))
(b-fails! "wrong sha" "" (string-append "/bar-2.0.tar.gz: sha256 is "
                                         (sha bar-tar) ", upstream.tsv wants " bar-sha))
(p2! (string-append "hackage\tbaz\t1.0\t" bar-sha "\n"))
(b-fails! "missing tarball" ""
          (string-append "b/p2: no " (current-directory) "/" hk
                         "/baz/1.0/baz-1.0.tar.gz: make bench-fetch GROUP=b PROGS=p2 (coordinator)"))
(b-fails! "YCHR_DIR unset" "YCHR_DIR=" "b/p1: YCHR_DIR is not set: set it to a YCHR clone")
(b-fails! "no YCHR_DIR" "YCHR_DIR=/nonexistent"
          "b/p1: YCHR_DIR /nonexistent is not a git repository: set YCHR_DIR to a YCHR clone")
(setup! (string-append "mkdir -p " bw "-plain"))
(b-fails! "YCHR_DIR a plain dir" (string-append "YCHR_DIR=" bw "-plain")
          "is not a git repository")
(define nocommit "0123456789abcdef0123456789abcdef01234567")
(p1! (string-append "git\tYCHR_DIR\t" nocommit "\tychr\n"))
(b-fails! "commit absent" ""
          (string-append "b/p1: commit " nocommit " is not in " ychr ": git -C " ychr " fetch"))
(p1! (string-append "git\tYCHR_DIR\t" y1 "\tychr\tsrc,nope\n"))
(b-fails! "git path absent" "" "b/p1: nope not in ")

(setup! (string-append "mv " bb "/p1/upstream/.import " bw "-marker"))
(let-values ([(status out err) (bench-import-b "" "import b")])
  (check-equal! "b no marker: status 2" 2 status)
  (check! "b no marker: refused"
          (contains? err "/b/p1/upstream was not made by bench-import: refusing to remove it"))
  (check-equal! "b no marker: content kept" "s\n" (b-file "p1/upstream/sentinel")))
(setup! (string-append "mv " bw "-marker " bb "/p1/upstream/.import"))
(setup! (string-append "mv " bb "/p1/upstream " bb "/p1/real && ln -s real " bb "/p1/upstream"))
(b-fails! "upstream a symlink" "" "was not made by bench-import: refusing")
(setup! (string-append "rm " bb "/p1/upstream && mv " bb "/p1/real " bb "/p1/upstream"))
(check-equal! "b symlink: target kept" bgood (b-state))

(put! (string-append bb "/p1/patches/foo-1.0.patch")
      "--- a/src/Foo.hs\n+++ b/src/Foo.hs\n@@ -1 +1 @@\n-nothing like this\n+x\n")
(b-fails! "bad patch" "" "b/p1: patches/foo-1.0.patch does not apply")
(put! (string-append bb "/p1/patches/zz.patch") bpatch)
(b-fails! "patch for no row" "" "/b/p1/patches/zz.patch: no row zz in upstream.tsv")
(put! (string-append bb "/p1/patches/foo-1.0.patch")
      (string-append "diff --git a/../evil b/../evil\nnew file mode 100644\n"
                     "--- /dev/null\n+++ b/../evil\n@@ -0,0 +1 @@\n+evil\n"))
(b-fails! "../ patch" "" "b/p1: patches/foo-1.0.patch does not apply")
(check! "b ../ patch: no evil file"
        (not (or (file-exists? (string-append bw "-build/import-b/p1/new/evil"))
                 (file-exists? (string-append bw "-build/import-b/p1/evil")))))

;; Each bad p2 row and its message. lint gives the row check's
;; messages too, and passes rows that only the unpack refuses.
(for-each
 (lambda (row+msg)
   (p2! (car row+msg))
   (let-values ([(status out err) (bench-import-b "" "lint b p2")])
     (if (starts-with? (cadr row+msg) "upstream.tsv")
         (begin
           (check-equal! (string-append "lint " (cadr row+msg) ": status 2") 2 status)
           (check! (string-append "lint " (cadr row+msg) ": message")
                   (contains? err (cadr row+msg))))
         (check-equal! "lint, row ok, unpack refuses: status 0" 0 status)))
   (b-fails! (cadr row+msg) "" (cadr row+msg)))
 (list (list (string-append "index\tbar\t2.0\t" bar-sha "\n") "upstream.tsv:1: unknown kind: index")
       (list "hackage\tbar\t2.0\n" "upstream.tsv:1: want 4 or 5 tab-separated fields")
       (list "hackage\tbar\t2.0\tabc\n" "upstream.tsv:1: bad sha256: abc")
       (list (string-append "hackage\tbar\t2.x\t" bar-sha "\n") "upstream.tsv:1: bad version: 2.x")
       (list "git\tYCHR_DIR\txyz\tn\n" "upstream.tsv:1: bad commit: xyz")
       (list (string-append "git\tNOFIB_DIR\t" y1 "\tn\n")
             "upstream.tsv:1: git source: want YCHR_DIR, got NOFIB_DIR")
       (list (string-append p2-tsv p2-tsv) "upstream.tsv:2: given twice: bar-2.0")
       (list (string-append "hackage\tbar\t2.0\t" bar-sha "\tdata/../x\n")
             "upstream.tsv:1: files: bad path: data/../x")
       (list (string-append "hackage\tbar\t2.0\t" bar-sha "\t/data\n")
             "upstream.tsv:1: files: bad path: /data")
       (list (string-append "hackage\tbar\t2.0\t" bar-sha "\tdata/c.json\n")
             "b/p2: data/c.json not in ")
       (list (string-append "hackage\tbar\t2.0\t" bar-sha) "upstream.tsv: no final newline")))

(setup! (string-append "cp " btars "/top.tar.gz " bar-tar))
(p2! (string-append "hackage\tbar\t2.0\t" (sha bar-tar) "\n"))
(b-fails! "wrong top dir" "" "bar-2.0.tar.gz: not all under bar-2.0/")
(setup! (string-append "cp " btars "/sym.tar.gz " bar-tar))
(p2! (string-append "hackage\tbar\t2.0\t" (sha bar-tar) "\n"))
(b-fails! "symlink member" "" "bar-2.0.tar.gz: links or special files")
(setup! (string-append "cp " btars "/hard.tar.gz " bar-tar))
(p2! (string-append "hackage\tbar\t2.0\t" (sha bar-tar) "\n"))
(b-fails! "hardlink member" "" "bar-2.0.tar.gz: links or special files")
(setup! (string-append "cp " btars "/abs.tar.gz " bar-tar))
(p2! (string-append "hackage\tbar\t2.0\t" (sha bar-tar) "\n"))
(b-fails! "absolute member" "" "bar-2.0.tar.gz: not all under bar-2.0/")
(setup! (string-append "rm -rf " bb "/p1/patches"))
(put! (string-append bb "/p1/patches") "x\n")
(b-fails! "patches not a dir" "" "/b/p1/patches: not a dir")

(b-fails! "build dir in YCHR_DIR" (string-append "BENCH_BUILD_DIR=" ychr "/stage")
          "BENCH_BUILD_DIR is inside YCHR_DIR")
(check! "b build dir in YCHR_DIR: nothing made"
        (not (file-exists? (string-append ychr "/stage"))))
(b-fails! "build dir holds BENCH_ROOT" (string-append "BENCH_BUILD_DIR=" work)
          "BENCH_BUILD_DIR holds BENCH_ROOT")

;;; Group b through make, .gitignore, isolation.

(let-values ([(status out err)
              (run-capture (string-append bench-clean-env " -u NOFIB_DIR -u YCHR_DIR"
                                          " -u MAKEFLAGS -u MAKELEVEL -u MFLAGS " bdirs
                                          " make -s bench-import GROUP=b PROGS=p2"))])
  (check-equal! "make GROUP=b PROGS=p2: status 0" 0 status)
  (check-equal! "make GROUP=b PROGS=p2: output"
                "b/p2: bar-2.0\nbench-import: b: 1 projects with upstream code, ok\n" out))
(let-values ([(status out err)
              (run-capture (string-append bench-clean-env " -u NOFIB_DIR -u YCHR_DIR"
                                          " -u MAKEFLAGS -u MAKELEVEL -u MFLAGS " bdirs
                                          " make -s bench-import GROUP=c PROGS=x"))])
  (check! "make GROUP=c PROGS=x: no PROGS passed"
          (contains? err "nothing to import for group c")))
(check-equal! "gitignore: bench/b/*/upstream/" 0
              (system (string-append vhc-git " check-ignore --no-index -q bench/b/x/upstream/y")))
(check! "gitignore: not upstream.tsv"
        (not (= 0 (system (string-append vhc-git " check-ignore --no-index -q"
                                         " bench/b/x/upstream.tsv")))))
(check-equal! "fake ychr untouched" ychr-before (ychr-state))
(check-equal! "fake cabal dir untouched" cabal-before (cabal-state))

(check-equal! "fake nofib untouched at the end" fake-before (fake-state))
(check-equal! "vhc index and status untouched" vhc-before (vhc-state))
