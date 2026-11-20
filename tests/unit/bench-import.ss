;;; tools/bench-import.sh on a fake nofib git repo: the import (args,
;;; hc-opts, SOURCE, a patch, an own expected file, the marker), sums,
;;; digest, and the failures, which leave bench/a as it was. No GHC, no
;;; network, no nofib checkout.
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
;; CI runs as another user than the owner. The ls-files output goes to a
;; file, so a git failure is not hidden by the pipe.
(define vhc-git "git -c safe.directory=\"$PWD\"")
(define (vhc-state)
  (let ([f (string-append work "/vhc-index")])
    (string-append
     (output (string-append vhc-git " ls-files --stage > " f
                            " && sha256sum < " f))
     (output (string-append "GIT_OPTIONAL_LOCKS=0 " vhc-git
                            " status --porcelain")))))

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

(let-values ([(status out err) (bench-import "" "import b")])
  (check-equal! "group b: status 2" 2 status)
  (check! "group b: message" (contains? err "nothing to import for group b")))

(let-values ([(status out err)
              (run-capture (string-append bench-clean-env " -u NOFIB_DIR -u MAKEFLAGS"
                                          " -u MAKELEVEL -u MFLAGS " dirs
                                          " make -s bench-import GROUP=b"))])
  (check! "make GROUP=b: fails" (not (= 0 status)))
  (check! "make GROUP=b: message" (contains? err "nothing to import for group b")))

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

(check-equal! "fake nofib untouched at the end" fake-before (fake-state))
(check-equal! "vhc index and status untouched" vhc-before (vhc-state))
