;;; bin/vhc-run and its loader (spec §9.1, D218): the load order on
;;; in-memory ifaces, then the CLI on the fixtures loadlib, loaduse,
;;; cyca and cycb of tests/codegen, compiled here with bin/vhc-backend:
;;; usage, printing (D219), the trace, an hs-boot cycle, and each
;;; problem before forcing (a missing or bad file, a stale object, a
;;; static cycle, an unresolved external).
(import (chezscheme) (tests harness) (tests unit-util) (tests iface-stubs)
        (vhc std)
        (only (vhc backend iface) read-iface-file write-iface! hash-hex)
        (vhc backend load)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types iface) iface:))

(define work "build/test-run")

(system (string-append "rm -rf " work " && mkdir -p " work))

;;; The load order (Note [Load order] in (vhc backend load))

;; An obj of main:m with refs, each (module . static?).
(define (fake m refs)
  (make-obj (iface:make-iface "main" m 0 0 0 '() '()
                              (map (lambda (r) (iface:make-ref (core:make-dep "main" (car r))
                                                               (cdr r)))
                                   refs)
                              '() #f)
            (string-append m ".vbi") (string-append m ".so")))

;; A lookup over the objs.
(define (lookup-in objs)
  (lambda (unit module)
    (make-found (find (lambda (o) (string=? (iface:iface-module (obj-iface o)) module))
                      objs)
                #f)))

;; The module names of the plan from root, or its problem.
(define (closure-order-problem root lookup)
  (plan-problem (closure-order "main" root "the root" lookup)))

(define (order root objs)
  (let ([p (closure-order "main" root "the root" (lookup-in objs))])
    (or (plan-problem p)
        (map (lambda (o) (iface:iface-module (obj-iface o))) (plan-objs p)))))

(check-equal! "order: deps first"
              '("C" "A" "B" "R")
              (order "R" (list (fake "R" '(("A" . #f) ("B" . #f)))
                               (fake "A" '(("C" . #f)))
                               (fake "B" '(("C" . #f)))
                               (fake "C" '()))))

;; hs-boot: A refers to B in code, B's static data reads A.
(check-equal! "order: a static ref wins in a cycle"
              '("A" "B")
              (order "A" (list (fake "A" '(("B" . #f))) (fake "B" '(("A" . #t))))))
(check-equal! "order: the same cycle from B"
              '("A" "B")
              (order "B" (list (fake "A" '(("B" . #f))) (fake "B" '(("A" . #t))))))

(check-equal! "order: a static cycle"
              "cycle with static data: main:C -> main:B -> main:C"
              (order "A" (list (fake "A" '(("B" . #f)))
                               (fake "B" '(("C" . #t)))
                               (fake "C" '(("B" . #t))))))

(check-equal! "order: a missing module"
              "no object for main:C (needed by main:B)"
              (order "A" (list (fake "A" '(("B" . #f))) (fake "B" '(("C" . #f))))))
(check-equal! "order: a missing root"
              "no object for main:A (the root)"
              (order "A" '()))

;; Four modules: B and C are read at load by C and A, and B refers to
;; A lazily (a cycle broken by a lazy edge).
(check-equal! "order: static deps over four modules"
              '("B" "C" "A" "R")
              (order "R" (list (fake "R" '(("A" . #f) ("B" . #f) ("C" . #f)))
                               (fake "A" '(("C" . #t)))
                               (fake "C" '(("B" . #t)))
                               (fake "B" '(("A" . #f))))))
(check-equal! "order: a static chain"
              '("C" "B" "A")
              (order "A" (list (fake "A" '(("B" . #t))) (fake "B" '(("C" . #t)))
                               (fake "C" '()))))
(check-equal! "order: a static cycle of three"
              "cycle with static data: main:C -> main:A -> main:B -> main:C"
              (order "A" (list (fake "A" '(("B" . #t))) (fake "B" '(("C" . #t)))
                               (fake "C" '(("A" . #t))))))
;; A bad .vbi found by the lookup is the problem.
(check-equal! "order: a bad module"
              "B.vbi: bad"
              (closure-order-problem "A" (lambda (unit module)
                                           (if (string=? module "A")
                                               (make-found (fake "A" '(("B" . #f))) #f)
                                               (make-found #f "B.vbi: bad")))))

;;; The fixtures, compiled

(define (fixture n) (string-append "tests/codegen/" n ".vcore"))

;; Stub ifaces of the ghc-internal modules the fixtures name in their
;; extdecls (compile needs them).
(define stubs (string-append work "/stubs"))
(write-stub-ifaces! stubs (map read-vcore (map fixture '("loadlib" "loaduse" "cyca" "cycb"))))

(define (vhc-backend args)
  (run-capture (string-append "timeout 300 " (scheme-bin) " --script bin/vhc-backend " args)))

(define (compile! out . files)
  (let-values ([(st o e)
                (vhc-backend (apply string-append "compile --out " out " --iface-dir " stubs
                                    (map (lambda (f) (string-append " " f)) files)))])
    (check-equal! (string-append "compile into " out) '(0 "") (list st e))))

;; compile! at Chez's optimize-level level.
(define (compile-at! level out . files)
  (let-values ([(st o e)
                (vhc-backend (apply string-append "compile --level " level " --out " out
                                    " --iface-dir " stubs
                                    (map (lambda (f) (string-append " " f)) files)))])
    (check-equal! (string-append "compile at " level " into " out) '(0 "") (list st e))))

(define out (string-append work "/out"))
(define cyc-out (string-append work "/cyc"))
(compile! out (fixture "loaduse") (fixture "loadlib"))
(compile! cyc-out (fixture "cyca") (fixture "cycb"))

;; Runs bin/vhc-run with args. Returns the status, stdout and stderr.
(define (vhc-run args)
  (run-capture (string-append "timeout 120 " (scheme-bin) " --script bin/vhc-run " args)))

;; Checks that vhc-run with args gives status, stdout and stderr.
(define (check-run! name args status stdout stderr)
  (let-values ([(st o e) (vhc-run args)])
    (check-equal! name (list status stdout stderr) (list st o e))))

(define loaduse (fixture "loaduse"))
(define use-args (string-append "--obj " out " --core " loaduse))

(define (so-of dir m) (string-append dir "/main/" m ".so"))
(define (vbi-of dir m) (string-append dir "/main/" m ".vbi"))

;; s with the one place of from replaced by to. Raises unless from is
;; there exactly once.
;; s with each place of from replaced by to. Raises unless from is
;; there.
(define (replace-all s from to)
  (let ([n (string-length s)] [k (string-length from)])
    (let loop ([i 0] [start 0] [acc '()] [found? #f])
      (cond
        [(> (+ i k) n)
         (unless found? (error 'replace-all "not found" from))
         (apply string-append (reverse (cons (substring s start n) acc)))]
        [(string=? (substring s i (+ i k)) from)
         (loop (+ i k) (+ i k) (cons to (cons (substring s start i) acc)) #t)]
        [else (loop (+ i 1) start acc found?)]))))

(define (replace-once s from to)
  (let ([n (string-length s)] [k (string-length from)])
    (let loop ([i 0] [found #f])
      (cond
        [(> (+ i k) n)
         (unless found (error 'replace-once "not found" from))
         (string-append (substring s 0 found) to
                        (substring s (+ found k) n))]
        [(string=? (substring s i (+ i k)) from)
         (when found (error 'replace-once "found twice" from))
         (loop (+ i 1) i)]
        [else (loop (+ i 1) found)]))))

;; A copy of the dir from, at to.
(define (copy-dir! from to)
  (system (string-append "rm -rf " to " && cp -r " from " " to)))

;;; Usage

(define usage-text
  "usage: vhc-run [--obj DIR]... [--trace] --core FILE.vcore [--] [NAME...]\n")

(check-run! "usage: no args" "" 2 "" (string-append "vhc-run: no --core FILE given\n"
                                                     usage-text))
(check-run! "usage: no --core" "r" 2 "" (string-append "vhc-run: no --core FILE given\n"
                                                        usage-text))
(check-run! "usage: --level is gone" (string-append "--level 2 --core " loaduse) 2 ""
            (string-append "vhc-run: unknown option --level\n" usage-text))
(check-run! "usage: --core twice" (string-append "--core " loaduse " --core " loaduse) 2 ""
            (string-append "vhc-run: --core given twice\n" usage-text))
(check-run! "usage: --obj with no DIR" "--obj" 2 ""
            (string-append "vhc-run: --obj needs a DIR\n" usage-text))
(check-run! "usage: an --obj that is no dir"
            (string-append "--obj " work "/nope --core " loaduse) 2 ""
            (string-append "vhc-run: " work "/nope: no such directory\n"))
(check-run! "usage: a missing --core"
            (string-append "--obj " out " --core " work "/nope.vcore") 2 ""
            (string-append "vhc-run: " work "/nope.vcore: no such file or directory\n"))

;;; --main usage (D247). The runs that need a main program are in
;;; tests/unit/run-core.ss, with tests/run/core/main.

(define main-usage-text
  (string-append "usage: vhc-run --main [--obj DIR]... [--native LIB]... [--trace]"
                 " --core FILE.vcore [--] [ARG...]\n"))

(check-run! "main usage: --native without --main"
            (string-append "--native x.so --core " loaduse) 2 ""
            (string-append "vhc-run: --native needs --main\n" usage-text))
(check-run! "main usage: --native after --core, no --main"
            (string-append "--core " loaduse " --native x.so") 2 ""
            (string-append "vhc-run: --native needs --main\n" usage-text))
(check-run! "main usage: --native with no LIB" "--main --native" 2 ""
            (string-append "vhc-run: --native needs a LIB\n" main-usage-text))
(check-run! "main usage: --native before --main has no LIB" "--native" 2 ""
            (string-append "vhc-run: --native needs a LIB\n" usage-text))
(check-run! "main usage: no --core" "--main" 2 ""
            (string-append "vhc-run: no --core FILE given\n" main-usage-text))
(check-run! "main usage: an unknown option" (string-append "--main --level 2 --core " loaduse)
            2 "" (string-append "vhc-run: unknown option --level\n" main-usage-text))
(check-run! "main usage: a missing LIB"
            (string-append "--main --obj " out " --native " work "/nope.so --core " loaduse) 2 ""
            (string-append "vhc-run: " work "/nope.so: no such file or directory\n"))
(check-run! "main usage: a LIB that is a dir"
            (string-append "--main --obj " out " --native " work " --core " loaduse) 2 ""
            (string-append "vhc-run: " work ": is a directory\n"))
(check-run! "main: no :Main.main" (string-append "--main " use-args) 2 ""
            (string-append "vhc-run: " loaduse ": no :Main.main in main:LoadUse"
                           " (not a main module)\n"))

;;; Running

(check-run! "run: a CAF across modules" (string-append use-args " r") 0 "r = N 5#\n" "")
(check-run! "run: no NAME only loads" use-args 0 "" "")
(check-run! "run: names after --" (string-append use-args " -- r two") 0
            "r = N 5#\ntwo = N 2#\n" "")

(check-run! "run: a static con of a static ref" (string-append use-args " sq") 0
            "sq = Q (N 3#)\n" "")

(check-run! "run: an exception, then the next NAME"
            (string-append use-args " r boom after") 1
            "r = N 5#\nboom = *** exception: divide by zero\nafter = N 4#\n" "")

(check-run! "run: --trace, LoadLib first (a static ref)"
            (string-append "--trace " use-args " r") 0 "r = N 5#\n"
            (string-append "load main:LoadLib " (so-of out "LoadLib") "\n"
                           "load main:LoadUse " (so-of out "LoadUse") "\n"))

;; --obj defaults to ".".
(let-values ([(st o e)
              (run-capture (string-append "cd " out " && timeout 120 " (scheme-bin)
                                          " --script ../../../bin/vhc-run --core ../../../"
                                          loaduse " r"))])
  (check-equal! "run: --obj defaults to ." '(0 "r = N 5#\n" "") (list st o e)))

;; The first --obj that has the module wins.
(check-run! "run: --obj order" (string-append "--obj " cyc-out " " use-args " r") 0
            "r = N 5#\n" "")

;; hs-boot: CycA reads CycB only in a CAF, CycB's static qb reads CycA.
(check-run! "run: a cycle, CycA first"
            (string-append "--trace --obj " cyc-out " --core " (fixture "cyca") " ra a") 0
            "ra = N 1#\na = N 1#\n"
            (string-append "load main:CycA " (so-of cyc-out "CycA") "\n"
                           "load main:CycB " (so-of cyc-out "CycB") "\n"))

;;; Problems before forcing: exit 2

(check-run! "problem: no binder" (string-append use-args " r nope") 2 ""
            (string-append "vhc-run: " loaduse ": no binder nope in main:LoadUse\n"))

(check-run! "problem: no externals"
            (string-append "--obj " out " --core tests/core/sexp/pass/header.vcore") 2 ""
            (string-append "vhc-run: tests/core/sexp/pass/header.vcore: no externals"
                           " section: run the exporter with the externals option\n"))

(let ([dir (string-append work "/empty")])
  (system (string-append "mkdir -p " dir))
  (check-run! "problem: no object for the root"
              (string-append "--obj " dir " --core " loaduse) 2 ""
              (string-append "vhc-run: no object for main:LoadUse (the module of "
                             loaduse ")\n")))

;; A missing .so, then a missing .vbi too.
(let ([dir (string-append work "/no-so")])
  (copy-dir! out dir)
  (delete-file (so-of dir "LoadLib"))
  (check-run! "problem: a .vbi with no .so" (string-append "--obj " dir " --core " loaduse) 2
              "" (string-append "vhc-run: " (vbi-of dir "LoadLib") ": no object beside it ("
                                (so-of dir "LoadLib") ")\n"))
  (delete-file (vbi-of dir "LoadLib"))
  (check-run! "problem: a missing import" (string-append "--obj " dir " --core " loaduse) 2
              "" "vhc-run: no object for main:LoadLib (needed by main:LoadUse)\n"))

;; A bad .vbi gives the reader's message.
(let ([dir (string-append work "/bad-vbi")])
  (copy-dir! out dir)
  (call-with-output-file (vbi-of dir "LoadLib")
    (lambda (p) (display "junk" p)) 'truncate)
  (check-run! "problem: a bad .vbi" (string-append "--obj " dir " --core " loaduse) 2 ""
              (string-append "vhc-run: " (vbi-of dir "LoadLib")
                             ": not a backend interface\n")))

;; Rewrites the .vbi at path with f applied to its iface.
(define (rewrite-vbi! path f)
  (write-iface! path (f (read-iface-file path))))

;; An object of another runtime.
(let ([dir (string-append work "/stale")])
  (copy-dir! out dir)
  (let ([rhash (iface:iface-runtime (read-iface-file (vbi-of dir "LoadLib")))])
    (rewrite-vbi! (vbi-of dir "LoadLib") (lambda (x) (iface:iface-with-runtime x 0)))
    (check-run! "problem: another runtime" (string-append "--obj " dir " --core " loaduse)
                2 ""
                (string-append "vhc-run: " (vbi-of dir "LoadLib") ": compiled against"
                               " another runtime (#x0000000000000000, this vhc-run has #x"
                               (hash-hex rhash) "): compile it again\n"))))

;; A --core that is not the one the root was compiled from.
(let ([edited (string-append work "/edited.vcore")])
  (call-with-output-file edited
    (lambda (p)
      (display (replace-once (slurp loaduse) "(lit (num int 1))" "(lit (num int 9))") p)))
  (check-run! "problem: another .vcore" (string-append "--obj " out " --core " edited " r")
              2 ""
              (string-append "vhc-run: " (vbi-of out "LoadUse") ": compiled from another"
                             " .vcore than " edited ": compile it again\n")))

;; Static refs both ways: a cycle with static data.
(let ([dir (string-append work "/static-cycle")])
  (copy-dir! cyc-out dir)
  (rewrite-vbi! (vbi-of dir "CycA")
                (lambda (x)
                  (iface:iface-with-refs
                   x (map (lambda (r) (iface:make-ref (iface:ref-dep r) #t))
                          (iface:iface-refs x)))))
  (check-run! "problem: a static cycle"
              (string-append "--obj " dir " --core " (fixture "cyca") " ra") 2 ""
              (string-append "vhc-run: cycle with static data: main:CycB -> main:CycA"
                             " -> main:CycB\n")))

;; LoadLib compiled again without add: LoadUse's extid is unbound.
(let ([dir (string-append work "/renamed")]
      [src (string-append work "/loadlib-renamed.vcore")])
  (copy-dir! out dir)
  (call-with-output-file src
    (lambda (p)
      (display (replace-once (slurp (fixture "loadlib")) "(e \"main\" \"LoadLib\" \"add\")"
                             "(e \"main\" \"LoadLib\" \"plus\")")
               p)))
  (compile! dir src)
  (check-run! "problem: an unresolved external"
              (string-append "--obj " dir " --core " loaduse " r") 2 ""
              "vhc-run: unresolved external main:LoadLib.add\n"))

;; LoadLib compiled again without k, which LoadUse's sq reads at load:
;; found from the .vbi before any load, at level 2 and 3.
(for-each
 (lambda (level)
   (let ([base (string-append work "/l" level)]
         [dir (string-append work "/no-k-" level)]
         [src (string-append work "/loadlib-no-k.vcore")])
     (compile-at! level base loaduse (fixture "loadlib"))
     (copy-dir! base dir)
     (call-with-output-file src
       (lambda (p)
         (display (replace-all (slurp (fixture "loadlib")) "(e \"main\" \"LoadLib\" \"k\")"
                               "(e \"main\" \"LoadLib\" \"kk\")")
                  p))
       'truncate)
     (compile-at! level dir src)
     (check-run! (string-append "problem: a missing static read at level " level)
                 (string-append "--obj " dir " --core " loaduse " r") 2 ""
                 "vhc-run: unresolved external main:LoadLib.k\n")))
 '("2" "3"))

;; A stale module that is not the root: CycA compiled again without a,
;; which CycB's qb reads at load. At level 2 Chez's unbound variable
;; error maps to "unresolved external".
(let ([dir (string-append work "/cyc-l2")]
      [src (string-append work "/cyca-no-a.vcore")])
  (compile-at! "2" dir (fixture "cyca") (fixture "cycb"))
  (call-with-output-file src
    (lambda (p)
      (display (replace-all (slurp (fixture "cyca")) "(e \"main\" \"CycA\" \"a\")"
                            "(e \"main\" \"CycA\" \"aa\")")
               p)))
  (compile-at! "2" dir src)
  (check-run! "problem: a stale static read in a module that is not the root"
              (string-append "--obj " dir " --core " src " ra") 2 ""
              "vhc-run: unresolved external main:CycA.a\n"))

;;; A LoadLib.so that is Scheme source text (load runs it too), for
;;; raises that compiled fixtures don't make.

;; A copy of out whose LoadLib.so is text.
(define (fake-lib! name text)
  (let ([dir (string-append work "/" name)])
    (copy-dir! out dir)
    (call-with-output-file (so-of dir "LoadLib") (lambda (p) (display text p)) 'truncate)
    dir))

(let ([dir (fake-lib! "chez-raise"
                      (string-append "(define main:LoadLib.k 3)"
                                     " (define (main:LoadLib.add a b) (vector-ref (vector) 0))"))])
  (check-run! "force: a Chez condition"
              (string-append "--obj " dir " --core " loaduse " r two") 1
              (string-append "r = *** exception: Exception in vector-ref: 0 is not a"
                             " valid index for #()\ntwo = N 2#\n")
              ""))

(let ([dir (fake-lib! "raise-symbol"
                      (string-append "(define main:LoadLib.k 3)"
                                     " (define (main:LoadLib.add a b) (raise 'oops))"))])
  (check-run! "force: a raise of a non-condition"
              (string-append "--obj " dir " --core " loaduse " r") 1
              "r = *** exception: Exception occurred with non-condition value oops\n" ""))

(let ([dir (fake-lib! "junk" "junk")])
  (check-run! "problem: load failed"
              (string-append "--obj " dir " --core " loaduse) 2 ""
              (string-append "vhc-run: " (so-of dir "LoadLib")
                             ": load failed: Exception: variable junk is not bound\n")))

;; A panic: its own line, and the next NAME still runs.
(let ([dir (fake-lib! "panic"
                      (string-append
                       "(import (vhc runtime))"
                       " (define main:LoadLib.k 3)"
                       " (define (main:LoadLib.add a b) (raise-haskell-panic \"boom\"))"))])
  (check-run! "force: a panic"
              (string-append "--obj " dir " --core " loaduse " r two") 1
              "r = *** panic: boom\ntwo = N 2#\n" ""))

;; r panics inside catch# and mask, so it leaves a stale frame. after
;; raises with no frame. Without the reset in between, that raise
;; would resume r's dead catch#.
(let ([dir (fake-lib! "panic-in-catch"
                      (string-append
                       "(import (vhc runtime))"
                       " (define main:LoadLib.k 3)"
                       " (define calls 0)"
                       " (define (main:LoadLib.add a b)"
                       "   (set! calls (+ calls 1))"
                       "   (if (= calls 1)"
                       "       (prim:catch^ (lambda (s)"
                       "                      (prim:maskAsyncExceptions^"
                       "                       (lambda (s) (raise-haskell-panic \"boom\"))))"
                       "                    (lambda (e s) 'stale))"
                       "       (raise-haskell-exception (list 'later) \"later\")))"))])
  (check-run! "force: a panic in catch#, then an uncaught raise"
              (string-append "--obj " dir " --core " loaduse " r after") 1
              "r = *** panic: boom\nafter = *** exception: later\n" ""))

;; base loaded (faked here: its two names, a selector and a
;; dictionary): the text is displayException's. payload is the
;; raise's payload, Scheme text.
(define (base-text method payload)
  (string-append
   "(import (vhc runtime))"
   " (define main:LoadLib.k 3)"
   " (define ghc-internal:GHC.Internal.Exception.Type.displayException"
   "   (lambda (d) (car d)))"
   " (define ghc-internal:GHC.Internal.Exception.Type.$fExceptionSomeException"
   "   (list " method "))"
   " (define (main:LoadLib.add a b)"
   "   (raise-haskell-exception " payload " \"Haskell exception\"))"))

;; The method's text has a newline: it prints as \n.
(define shown-method
  (string-append "(lambda (e) (map char->integer (string->list"
                 " (string-append \"shown\" (string #\\newline) e))))"))

(let ([dir (fake-lib! "base-display" (base-text shown-method "\"pay\""))])
  (check-run! "force: base gives displayException's text, on one line"
              (string-append "--obj " dir " --core " loaduse " r two") 1
              "r = *** exception: shown\\npay\ntwo = N 2#\n" ""))

;; A symbol payload is a placeholder, not a SomeException: the message.
(let ([dir (fake-lib! "base-placeholder" (base-text shown-method "'divZero"))])
  (check-run! "force: base, a placeholder payload: the message"
              (string-append "--obj " dir " --core " loaduse " r two") 1
              "r = *** exception: Haskell exception\ntwo = N 2#\n" ""))

(let ([dir (fake-lib! "base-display-raises"
                      (base-text "(lambda (e) (raise-haskell-exception 'x \"inner\"))"
                                 "\"pay\""))])
  (check-run! "force: displayException raises: the message"
              (string-append "--obj " dir " --core " loaduse " r two") 1
              "r = *** exception: Haskell exception\ntwo = N 2#\n" ""))

;; A thunk left under evaluation by an uncaught raise gets the re-raise
;; update: the next force raises the same again, not <<loop>>.
(check-run! "force: the same exception after a raise"
            (string-append use-args " boom boom r") 1
            (string-append "boom = *** exception: divide by zero\n"
                           "boom = *** exception: divide by zero\nr = N 5#\n")
            "")

;; A lazy field that raises: the text so far, then the exception.
(check-run! "print: a lazy field raises" (string-append use-args " lazyBoom after") 1
            "lazyBoom = Q *** exception: divide by zero\nafter = N 4#\n" "")
