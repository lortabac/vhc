;;; tools/extid-sweep.ss on a tiny fake store: a good reference, a spec
;;; copy, a bad binder, a classop extid, a module with no file, a
;;; non-vanilla extid, GHC.Internal.Prim and nospec are told apart. The exit status is 1
;;; with a bad reference, 0 without, 2 on a missing store or usage.
(import (chezscheme) (tests harness) (tests unit-util))

(define work "build/test-extid-sweep")

(define (sweep args)
  (run-capture (string-append (scheme-command) " --program tools/extid-sweep.ss " args)))

(define (write-file path text)
  (call-with-output-file path (lambda (p) (display text p)) 'replace))

;; An extid line for the name unit module occ, with its kind.
(define (extid unit module occ kind)
  (string-append "(extid (e \"" unit "\" \"" module "\" \"" occ "\") (tcon (e \"x\" \"X\" \"T\")) lifted "
                 kind ")\n"))

(define core (string-append work "/core"))
(system (string-append "rm -rf " work " && mkdir -p " core "/ghc-internal " core "/base-1 "
                       core "/ghc-prim-1"))

;; A binds f (nonrec), g and h (rec), and has a spec request for $sf.
(write-file (string-append core "/ghc-internal/A.vcore")
            (string-append
             "(vhc-core 2)\n(header \"ghc-internal\" \"A\")\n"
             "(nonrec (id (e \"ghc-internal\" \"A\" \"f\") (tcon (e \"x\" \"X\" \"T\"))) (lit 1))\n"
             "(rec (def (id (e \"ghc-internal\" \"A\" \"g\") (tcon (e \"x\" \"X\" \"T\"))) (lit 1))"
             " (def (id (e \"ghc-internal\" \"A\" \"h\") (tcon (e \"x\" \"X\" \"T\"))) (lit 1)))\n"
             "(spec (e \"ghc-internal\" \"A\" \"f\") () (lit 1) #f (e \"ghc-internal\" \"A\" \"$sf\"))\n"))

;; B refers to all of them, and to leaks.
(define b-path (string-append core "/base-1/B.vcore"))
(write-file b-path
            (string-append
             "(vhc-core 2)\n(header \"base-1\" \"B\")\n"
             (extid "ghc-internal" "A" "f" "vanilla")
             (extid "ghc-internal" "A" "g" "vanilla")
             (extid "ghc-internal" "A" "$sf" "vanilla")
             (extid "ghc-internal" "A" "leak" "vanilla")
             (extid "ghc-internal" "A" "cls" "classop")
             (extid "ghc-internal" "GHC.Internal.Magic" "nospec" "vanilla")
             (extid "ghc-internal" "Gone" "k" "vanilla")
             (extid "ghc-internal" "A" "nobody" "worker")
             (extid "ghc-internal" "GHC.Internal.Prim" "seq#" "vanilla")))

;; The ghc-prim shell is an importer like the others.
(write-file (string-append core "/ghc-prim-1/Dummy.vcore")
            (string-append "(vhc-core 2)\n(header \"ghc-prim-1\" \"Dummy\")\n"
                           (extid "ghc-internal" "A" "leak2" "vanilla")))

(let-values ([(st o e) (sweep core)])
  (check-equal! "bad refs: status 1" 1 st)
  (check! "bad: a binder that is not there"
          (contains? o "base-1/B: ghc-internal A leak\n"))
  (check! "bad: a module with no file"
          (contains? o "base-1/B: ghc-internal Gone k\n"))
  (check! "good: top binder" (not (contains? o " A f\n")))
  (check! "good: rec binder" (not (contains? o " A g\n")))
  (check! "bad: a spec copy name" (contains? o "base-1/B: ghc-internal A $sf\n"))
  (check! "bad: a classop extid" (contains? o "base-1/B: ghc-internal A cls\n"))
  (check! "the bad lines of a module come in file order"
          (contains? o "A $sf\nbase-1/B: ghc-internal A leak\nbase-1/B: ghc-internal A cls\nbase-1/B: ghc-internal Gone k\n"))
  (check! "good: nospec" (not (contains? o "nospec")))
  (check! "good: not vanilla" (not (contains? o "nobody")))
  (check! "good: the virtual Prim" (not (contains? o "seq#")))
  (check! "bad: the ghc-prim shell is read" (contains? o "ghc-prim-1/Dummy: ghc-internal A leak2\n"))
  (check! "summary"
          (contains? o "extid-sweep: 5 bad references in 2 modules (7 references checked in 3 modules)\n")))

;; Without the leaks: status 0.
(write-file (string-append core "/ghc-prim-1/Dummy.vcore")
            "(vhc-core 2)\n(header \"ghc-prim-1\" \"Dummy\")\n")
(write-file b-path
            (string-append "(vhc-core 2)\n(header \"base-1\" \"B\")\n"
                           (extid "ghc-internal" "A" "h" "vanilla")))
(let-values ([(st o e) (sweep core)])
  (check-equal! "clean: status 0" 0 st)
  (check! "clean: summary"
          (contains? o "extid-sweep: 0 bad references in 0 modules (1 references checked in 3 modules)\n")))

(let-values ([(st o e) (sweep (string-append work "/none"))])
  (check-equal! "no store: status 2" 2 st)
  (check! "no store: message" (contains? e "extid-sweep:")))

(let-values ([(st o e) (sweep "a b")])
  (check-equal! "usage: status 2" 2 st)
  (check! "usage: message" (contains? e "usage: extid-sweep CORE-DIR")))
