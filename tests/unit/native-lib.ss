;;; Tests for tools/native-lib.sh and the C seed vhc/runtime/c/vhcrts.c
;;; (spec §5.5, D246). Not an rt- test: it runs shell commands. The C
;;; part needs cc on PATH and is skipped otherwise. Scratch files go in
;;; build/test-native-lib.
;;;
;;; All tests/unit files share one process, so no library is loaded
;;; here: each load runs in a child process. A seed loaded here would
;;; stay for the later files (rt-rts.ss checks that the prog name push
;;; does nothing without it). Never load the real ghc-internal library
;;; in a test: it defines names that are also rts: entries (D246).
(import (chezscheme) (tests harness)
        (only (tests unit-util) run-capture slurp contains? starts-with?
              split-lines scheme-bin scheme-command ghc-pkg-bin)
        (only (tests trunk) seed-src))

(define dir "build/test-native-lib")

(system (string-append "rm -rf " dir " && mkdir -p " dir))

;; Runs the script with args (a shell string), with env (shell
;; assignments, or "") in front. Its exit status, stdout and stderr.
(define (run-script-env env args)
  (run-capture (string-append env " timeout -s KILL 60 sh tools/native-lib.sh " args)))

(define (run-script args)
  (run-script-env "" args))

;; Writes lines to file, making its dir.
(define (write-lines! file lines)
  (system (string-append "mkdir -p '" (path-parent file) "'"))
  (with-output-to-file file
    (lambda () (for-each (lambda (l) (display l) (newline)) lines))
    'replace))

;; The names in d that start with .native-lib (leftover temp dirs).
(define (leftovers d)
  (filter (lambda (f) (starts-with? f ".native-lib")) (directory-list d)))

;; Is the command cmd on PATH?
(define (on-path? cmd)
  (zero? (system (string-append "command -v " cmd " >/dev/null 2>&1"))))

;; str up to its first newline ("" for "").
(define (first-line str)
  (let ([ls (split-lines str)])
    (if (null? ls) "" (car ls))))

;;; Usage errors (no cc needed)

;; An empty file named as the seed: enough for the checks before cc.
(define dummy-seed (string-append dir "/dummy/libvhcrts.so"))
(write-lines! dummy-seed '())

;; The args of lib with the dummy seed, then rest.
(define (dummy-lib rest)
  (string-append "lib --seed " dummy-seed " " rest))

(define (check-usage! name args message)
  (let-values ([(st out err) (run-script args)])
    (check-equal! (string-append "usage: " name ": exit 2, nothing on stdout")
                  '(2 "") (list st out))
    (check! (string-append "usage: " name ": the message") (contains? err message))))

(check-usage! "no args" "" "usage: native-lib.sh seed")
(check-usage! "bad subcommand" "build -o x.so" "usage:")
(check-usage! "seed without -o" "seed" "usage:")
(check-usage! "seed not named libvhcrts.so"
              (string-append "seed -o " dir "/libfoo.so")
              "the seed must be named libvhcrts.so")
(check-usage! "lib without -o" (dummy-lib "a.c") "usage:")
(check-usage! "lib without --seed" (string-append "lib -o " dir "/x.so a.c")
              "--seed is required")
(check-usage! "--seed not named libvhcrts.so"
              (string-append "lib --seed " dir "/libfoo.so -o " dir "/x.so a.c")
              "the seed must be named libvhcrts.so")
(check-usage! "--seed missing"
              (string-append "lib --seed " dir "/none/libvhcrts.so -o " dir "/x.so a.c")
              "no seed:")
(check-usage! "OUT not .so"
              (dummy-lib (string-append "-o " dir "/x.a a.c"))
              "OUT must end in .so")
(check-usage! "OUT's dir missing"
              (dummy-lib (string-append "-o " dir "/none/x.so a.c"))
              "no dir for OUT")
(check-usage! "missing -I dir"
              (dummy-lib (string-append "-I " dir "/none -o " dir "/x.so a.c"))
              "no include dir")
(check-usage! "missing --rts-include dir"
              (dummy-lib (string-append "--rts-include " dir "/none -o " dir "/x.so a.c"))
              "no rts include dir")
(check-usage! "no sources"
              (dummy-lib (string-append "-o " dir "/x.so"))
              "no sources")
(check-usage! "no sources: a package with no cbits"
              (dummy-lib (string-append "--pkg " dir "/dummy -o " dir "/x.so"))
              "no sources")
;; A comma would split -Wl, and ld.so reads : and $ in a RUNPATH.
(define comma-seed (string-append dir "/a,b/libvhcrts.so"))
(write-lines! comma-seed '())
(check-usage! "a seed dir with a comma"
              (string-append "lib --seed " comma-seed " -o " dir "/x.so a.c")
              "the seed's dir must not have")
(check-usage! "--lib missing"
              (dummy-lib (string-append "--lib " dir "/none/libx.so -o " dir "/x.so a.c"))
              "no library:")
(check-usage! "--lib not .so"
              (dummy-lib (string-append "--lib " dummy-seed ".a -o " dir "/x.so a.c"))
              "--lib must end in .so")
(define comma-lib (string-append dir "/a,b/libx.so"))
(write-lines! comma-lib '())
(check-usage! "a --lib dir with a comma"
              (dummy-lib (string-append "--lib " comma-lib " -o " dir "/x.so a.c"))
              "a --lib dir must not have")
;; No ghc-pkg answer and no --rts-include: exit 1.
(let-values ([(st out err)
              (run-script-env "GHC_PKG=false"
                              (dummy-lib (string-append "-o " dir "/x.so a.c")))])
  (check-equal! "no rts include dir: exit 1" 1 st)
  (check! "no rts include dir: the message" (contains? err "no rts include dir"))
  (check-equal! "no rts include dir: no temp dir left" '() (leftovers dir)))

;;; sources: the cbits files lib compiles (no cc needed)

(define src-pkg (string-append dir "/src-pkg"))
(for-each (lambda (f) (write-lines! (string-append src-pkg "/" f) '("int x;")))
          '("cbits/b.c" "cbits/a.c" "cbits/Win32Utils.c" "cbits/h.h" "cbits/sub/n.c"))
(let-values ([(st out err) (run-script (string-append "sources --pkg " src-pkg))])
  (check-equal! "sources: exit 0" 0 st)
  (check-equal! "sources: cbits/*.c in order, no skipped file, no subdir"
                (string-append src-pkg "/cbits/a.c\n" src-pkg "/cbits/b.c\n")
                out))
(let-values ([(st out err) (run-script (string-append "sources --pkg " dir "/dummy"))])
  (check-equal! "sources: no cbits: nothing" '(0 "") (list st out)))
(check-usage! "sources without --pkg" "sources" "usage:")
(check-usage! "sources: no package dir" (string-append "sources --pkg " dir "/none")
              "no package dir")
(write-lines! (string-append src-pkg "/cbits/y.cpp") '("int y;"))
(check-usage! "sources: C++" (string-append "sources --pkg " src-pkg)
              "C++/assembly sources are not supported yet")

;;; With cc

;; GHC's rts include dir, from ghc-pkg as the script finds it, or #f.
(define rts-include
  (let-values ([(st out err)
                (run-capture (string-append (ghc-pkg-bin)
                                            " field rts include-dirs --simple-output"))])
    (let ([d (if (= st 0) (first-line out) "")])
      (and (file-directory? d) d))))

(define seed (string-append dir "/libvhcrts.so"))
(define abs-dir (string-append (current-directory) "/" dir))

;; The seed compiles with no warning, alone and after GHC's Rts.h (so
;; its prototypes are GHC's). The script leaves out -Werror; this
;; test has it.
(define (check-seed-compiles! cc)
  (let ([cmd (string-append "timeout -s KILL 60 " cc
                            " -Wall -Wextra -Werror -Wmissing-prototypes -fPIC -c "
                            seed-src " -o " dir "/seed-" cc ".o")])
    (let-values ([(st out err) (run-capture cmd)])
      (check-equal! (string-append cc ": the seed compiles cleanly") '(0 "")
                    (list st err)))
    (when rts-include
      (let-values ([(st out err)
                    (run-capture (string-append cmd " -I '" rts-include
                                                "' -include Rts.h"))])
        (check-equal! (string-append cc ": the seed compiles after Rts.h") '(0 "")
                      (list st err))))))

;; The fake package: two cbits files, a skipped Windows file that
;; would not compile, a .cmm that is never globbed, an include dir, an
;; extra -I dir and a stub. a.c checks that ghcversion.h came in.
(define fake (string-append dir "/fake"))
(define (fake-package!)
  (write-lines! (string-append fake "/include/fake.h") '("#define FAKE_ZERO 0"))
  (write-lines! (string-append dir "/extra/fakeconfig.h")
                '("#define FAKE_CONFIG_ZERO 0"))
  (write-lines! (string-append fake "/cbits/a.c")
                '("#include \"HsFFI.h\""
                  "#include \"fake.h\""
                  "#include \"fakeconfig.h\""
                  "#if !defined(__GLASGOW_HASKELL__)"
                  "#error no ghcversion.h"
                  "#endif"
                  "HsInt fake_add(HsInt a, HsInt b);"
                  "HsInt fake_add(HsInt a, HsInt b) {"
                  "  return a + b + FAKE_ZERO + FAKE_CONFIG_ZERO;"
                  "}"))
  (write-lines! (string-append fake "/cbits/b.c")
                '("#include \"Rts.h\""
                  "void fake_belch(const char *t);"
                  "void fake_debug(const char *t);"
                  "long long fake_elapsed(void);"
                  "void fake_belch(const char *t) { errorBelch(\"%s\", t); }"
                  "void fake_debug(const char *t) { debugBelch(\"%s\\n\", t); }"
                  "long long fake_elapsed(void) { return getProcessElapsedTime(); }"))
  (write-lines! (string-append fake "/cbits/Win32Utils.c") '("#error not skipped"))
  (write-lines! (string-append fake "/cbits/x.cmm") '("junk"))
  (write-lines! (string-append dir "/stubs/Fake.capi.c")
                '("#include <stdint.h>"
                  "int64_t vhc_capi_fake_Fake_0(void);"
                  "int64_t vhc_capi_fake_Fake_0(void) { return 42; }")))

(define fake-lib (string-append dir "/out/fake/libvhc-fake.so"))

(define (lib-args pkg out extra)
  (string-append "lib --seed " seed " --pkg " pkg " -I " dir "/extra -o " out " " extra))

;; Writes forms to script and runs it with cmd (a Chez command line).
;; Status, stdout, stderr.
(define (run-child! cmd script forms)
  (with-output-to-file script
    (lambda () (for-each (lambda (f) (write f) (newline)) forms))
    'replace)
  (run-capture (string-append "timeout -s KILL 60 " cmd " --script " script)))

;; Child forms: belch writes its string through the fake library's
;; errorBelch. A procedure, so it can be defined before the load.
(define belch-form
  '(define (belch s) ((foreign-procedure "fake_belch" (string) void) s)))

;; Child forms: (c-string s), a malloc'd C string of s.
(define c-string-form
  '(define (c-string s)
     (let* ([bv (string->utf8 s)]
            [n (bytevector-length bv)]
            [p (foreign-alloc (+ n 1))])
       (for-each (lambda (i) (foreign-set! 'unsigned-8 p i (bytevector-u8-ref bv i)))
                 (iota n))
       (foreign-set! 'unsigned-8 p n 0)
       p)))

(define (c-part!)
  (check-seed-compiles! "cc")
  (when (on-path? "clang") (check-seed-compiles! "clang"))
  (check! "ghc-pkg: the rts include dir" (string? rts-include))

  ;; seed
  (let-values ([(st out err) (run-script (string-append "seed -o " seed))])
    (check-equal! "seed: exit 0, quiet" '(0 "" "") (list st out err)))
  (when (on-path? "readelf")
    (let-values ([(st out err) (run-capture (string-append "readelf -d " seed))])
      (check! "seed: SONAME libvhcrts.so"
              (contains? out "Library soname: [libvhcrts.so]"))))

  ;; lib on the fake package
  (fake-package!)
  (system (string-append "mkdir -p " dir "/out/fake"))
  (let-values ([(st out err)
                (run-script
                 (lib-args fake fake-lib (string-append dir "/stubs/Fake.capi.c")))])
    (check-equal! "lib: exit 0, quiet" '(0 "" "") (list st out err)))
  (check-equal! "lib: no temp dir left" '() (leftovers (string-append dir "/out/fake")))
  (when (on-path? "readelf")
    (let-values ([(st out err) (run-capture (string-append "readelf -d " fake-lib))])
      (check! "lib: NEEDED libvhcrts.so"
              (contains? out "Shared library: [libvhcrts.so]"))
      (check! "lib: SONAME is OUT's name"
              (contains? out "Library soname: [libvhc-fake.so]"))
      (check! "lib: RUNPATH is the seed's absolute dir"
              (contains? out (string-append "Library runpath: [" abs-dir "]")))))
  (when (on-path? "nm")
    (let-values ([(st out err)
                  (run-capture (string-append "nm -D --undefined-only " fake-lib))])
      (check! "lib: errorBelch is left to the seed" (contains? out " errorBelch"))))

  ;; --rts-include wins over ghc-pkg.
  (when rts-include
    (let-values ([(st out err)
                  (run-script-env
                   "GHC_PKG=false"
                   (lib-args fake (string-append dir "/out/fake/libvhc-rts.so")
                             (string-append "--rts-include " rts-include)))])
      (check-equal! "lib: --rts-include, no ghc-pkg" '(0 "" "") (list st out err))))

  ;; --lib: a library whose stub calls the fake library's fake_add.
  ;; Without --lib the link fails (--no-undefined). With it, the fake
  ;; library is NEEDED, and loading the new one alone resolves the call.
  (let ([user-lib (string-append dir "/out/user/libvhc-user.so")]
        [stub (string-append dir "/stubs/User.capi.c")]
        [abs-fake (string-append abs-dir "/out/fake")])
    (write-lines! stub '("#include <stdint.h>"
                         "int64_t fake_add(int64_t a, int64_t b);"
                         "int64_t vhc_capi_user_User_0(void);"
                         "int64_t vhc_capi_user_User_0(void) {"
                         "  return fake_add(1, 2) + 1;"
                         "}"))
    (system (string-append "mkdir -p " dir "/out/user"))
    (let-values ([(st out err)
                  (run-script
                   (string-append "lib --seed " seed " -o " user-lib " " stub))])
      (check-equal! "lib: no --lib: exit 1" 1 st)
      (check! "lib: no --lib: link failed" (contains? err "link failed")))
    (let-values ([(st out err)
                  (run-script (string-append "lib --seed " seed " --lib " fake-lib
                                             " -o " user-lib " " stub))])
      (check-equal! "lib: --lib: exit 0, quiet" '(0 "" "") (list st out err)))
    (when (on-path? "readelf")
      (let-values ([(st out err) (run-capture (string-append "readelf -d " user-lib))])
        (check! "lib: --lib: NEEDED libvhc-fake.so"
                (contains? out "Shared library: [libvhc-fake.so]"))
        (check! "lib: --lib: NEEDED libvhcrts.so"
                (contains? out "Shared library: [libvhcrts.so]"))
        (check! "lib: --lib: RUNPATH has the --lib's dir"
                (contains? out abs-fake))))
    (let-values ([(st out err)
                  (run-child!
                   (scheme-bin) (string-append dir "/child-user.ss")
                   `((import (chezscheme))
                     (load-shared-object ,user-lib)
                     (write
                      ((foreign-procedure "vhc_capi_user_User_0" () integer-64)))))])
      (check-equal! "lib: --lib: the call resolves at load" '(0 "4") (list st out))))

  ;; --cflag: each flag reaches cc.
  (let ([flag-lib (string-append dir "/out/user/libvhc-flag.so")]
        [stub (string-append dir "/stubs/Flag.capi.c")])
    (write-lines! stub '("#ifndef FLAG_ON"
                         "#error no FLAG_ON"
                         "#endif"
                         "int flag_on(void);"
                         "int flag_on(void) { return FLAG_VALUE; }"))
    (let-values ([(st out err)
                  (run-script (string-append "lib --seed " seed " -o " flag-lib " " stub))])
      (check-equal! "lib: no --cflag: exit 1" 1 st))
    (let-values ([(st out err)
                  (run-script (string-append "lib --seed " seed " --cflag -DFLAG_ON"
                                             " --cflag '-DFLAG_VALUE=7' -o " flag-lib
                                             " " stub))])
      (check-equal! "lib: --cflag: exit 0, quiet" '(0 "" "") (list st out err))))

  ;; A failed link leaves OUT as it was, and no temp dir.
  (let ([bad (string-append dir "/bad")]
        [old (string-append dir "/out/bad/libvhc-bad.so")])
    (write-lines! (string-append bad "/cbits/c.c")
                  '("void vhc_no_such_symbol(void);"
                    "void bad(void);"
                    "void bad(void) { vhc_no_such_symbol(); }"))
    (write-lines! old '("old"))
    (let-values ([(st out err) (run-script (lib-args bad old ""))])
      (check-equal! "lib: undefined symbol: exit 1" 1 st)
      (check! "lib: undefined symbol: the message"
              (contains? err (string-append "native-lib.sh: link failed: " old)))
      (check-equal! "lib: undefined symbol: OUT unchanged" "old\n" (slurp old))
      (check-equal! "lib: undefined symbol: no temp dir left" '()
                    (leftovers (string-append dir "/out/bad")))))

  ;; C++ is refused.
  (let ([cpp (string-append dir "/cpp")])
    (write-lines! (string-append cpp "/cbits/a.c")
                  '("int cpp_a(void);" "int cpp_a(void) { return 0; }"))
    (write-lines! (string-append cpp "/cbits/y.cpp") '("int y;"))
    (let-values ([(st out err)
                  (run-script (lib-args cpp (string-append dir "/x.so") ""))])
      (check-equal! "lib: C++: exit 2" 2 st)
      (check! "lib: C++: the message"
              (contains? err "C++/assembly sources are not supported yet"))))

  ;; A missing header: cc fails.
  (let ([miss (string-append dir "/miss")])
    (write-lines! (string-append miss "/cbits/m.c") '("#include \"no-such-header.h\""))
    (let-values ([(st out err)
                  (run-script (lib-args miss (string-append dir "/x.so") ""))])
      (check-equal! "lib: missing header: exit 1" 1 st)
      (check! "lib: missing header: the message"
              (contains? err "native-lib.sh: cc failed on"))
      (check-equal! "lib: missing header: no temp dir left" '() (leftovers dir))))

  ;; Load the fake library in a child: the calls, and C's stderr.
  (let-values ([(st out err)
                (run-child!
                 (scheme-bin) (string-append dir "/child.ss")
                 `((import (chezscheme))
                   (load-shared-object ,fake-lib)
                   ,belch-form
                   (define set-name
                     (foreign-procedure "vhc_rts_set_prog_name" (string) void))
                   (define (call0 name) ((foreign-procedure name () integer-64)))
                   (define results
                     (list (map foreign-entry?
                                '("fake_add" "errorBelch" "vhc_rts_set_prog_name"))
                           ((foreign-procedure "fake_add" (integer-64 integer-64)
                                               integer-64)
                            1 2)
                           (call0 "vhc_capi_fake_Fake_0")
                           (> (call0 "fake_elapsed") 0)))
                   (belch "hello")
                   (set-name "prog")
                   (belch "hello")
                   ((foreign-procedure "fake_debug" (string) void) "dbg")
                   ((foreign-procedure "hs_init" (uptr uptr) void) 0 0)
                   ((foreign-procedure "hs_exit" () void))
                   ((foreign-procedure "hs_exit" () void))
                   (set-name #f)
                   (belch "bye")
                   (write results)))])
    (check-equal! "child: entries, fake_add, the stub, elapsed time"
                  '(0 ((#t #t #t) 3 42 #t))
                  (list st (read (open-input-string out))))
    (check-equal! "child: C stderr"
                  (string-append "hello\n" "prog: hello\n" "dbg\n"
                                 "prog: warning: too many hs_exit()s\n" "bye\n")
                  err))

  ;; With the runtime, in T05's order: set-program-arguments!, load,
  ;; push. No rts: export names a symbol of the library or the seed
  ;; (Note [RTS dispatch]). The push never builds argv, so a push
  ;; before set-program-arguments! doesn't make it raise; it pushes
  ;; once argv is built, and setProgArgv pushes the new name.
  (let-values ([(st out err)
                (run-child!
                 (scheme-command) (string-append dir "/child-rts.ss")
                 `((import (chezscheme) (vhc runtime))
                   ,belch-form
                   ,c-string-form
                   (define clash
                     (filter
                      (lambda (sym)
                        (let ([s (symbol->string sym)])
                          (and (> (string-length s) 4)
                               (string=? (substring s 0 4) "rts:")
                               (foreign-entry?
                                (substring s 4 (string-length s))))))
                      (library-exports '(vhc runtime))))
                   (define table (foreign-alloc 16))
                   (define set-args-ok?
                     (begin
                       (sync-prog-name-to-c!)
                       (load-shared-object ,fake-lib)
                       (sync-prog-name-to-c!)
                       (guard (c [#t #f])
                         (set-program-arguments! '("/x/y/myprog"))
                         #t)))
                   (sync-prog-name-to-c!)
                   (belch "not built")
                   (rts:getProgArgv 0 0)
                   (belch "built")
                   (foreign-set! 'uptr table 0 (c-string "/z/other"))
                   (foreign-set! 'uptr table 8 0)
                   (rts:setProgArgv 1 table)
                   (belch "set")
                   (write (list set-args-ok? clash))))])
    (check-equal! "child rts: set-program-arguments! works, no rts: clash"
                  '(0 (#t ()))
                  (list st (read (open-input-string out))))
    (check-equal! "child rts: the prog name push"
                  "not built\nmyprog: built\nother: set\n" err))

  ;; argv built before the seed is loaded: the push after the load
  ;; sends it.
  (let-values ([(st out err)
                (run-child!
                 (scheme-command) (string-append dir "/child-early.ss")
                 `((import (chezscheme) (vhc runtime))
                   ,belch-form
                   (set-program-arguments! '("/p/q/early"))
                   (rts:getProgArgv 0 0)
                   (load-shared-object ,fake-lib)
                   (belch "before")
                   (sync-prog-name-to-c!)
                   (belch "after")))])
    (check-equal! "child rts: argv built first, then load and push"
                  '(0 "before\nearly: after\n") (list st err))))

(if (on-path? "cc")
    (c-part!)
    (printf "native-lib: no cc on PATH, C tests skipped\n"))

(system (string-append "rm -rf " dir))
