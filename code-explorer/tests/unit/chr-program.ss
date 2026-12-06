;;; Tests for (code-explorer chr-program): the programs of the run (spec §6.5)
;;; — the directory a program is, the modules it is made of, the exported
;;; constraints it offers as `MOD:NAME/ARITY`, the short names it offers beside
;;; them, and which of a name's programs a file means. The first section reads
;;; `build/gen`: YCHR's own export list is the oracle for the names, as it is
;;; for the schemas (`code-explorer/tests/unit/chr-schema.ss`), and the
;;; generator never reads it (D10).
;;;
;;; The tables are built here from the run's own `.chr` files and from the
;;; fixtures in code-explorer/tests/unit/data: `prog/` is a program with a maker
;;; file, `makerless/` one without, and `prog-guess/` two directories of one
;;; name.
;;;
;;; Everything is local to the let: run.ss loads every test file into one
;;; process over one body, so a top-level define here would shadow another
;;; file's. Every define comes before the first check, which is how a let body
;;; wants them.
(import (chezscheme) (code-explorer chr-program) (code-explorer chr-index)
        (code-explorer chr-read) (code-explorer chr-decl)
        (code-explorer text) (code-explorer note-lookup)
        (code-explorer tests harness)
        (vhc std) (vhc match)
        (prefix (ychr ground-types cx_chr) cr:))

(let ()

  ;;; The tables these checks read

  ;; The 13 `.chr` files of the checker's group and the repo's `chr/`, which is
  ;; every module of the program `checker`: written out, because a test that
  ;; walked the repo would be a second opinion about what the build compiles.
  (define checker-paths
    (list "checker/check_diag.chr" "checker/checker.chr" "checker/check_schema.chr"
          "checker/cli.chr" "checker/infer.chr" "checker/scope.chr"
          "checker/sigs.chr" "checker/sx.chr" "checker/syn.chr" "checker/ty.chr"
          "checker/ty_print.chr" "checker/unify.chr" "checker/xpat.chr"
          "chr/scheme.chr"))

  ;; The run's programs for a list of `.chr` files, keyed by the name the build
  ;; gives each, each name's programs in path order: what (code-explorer
  ;; scheme-index)'s index-add-programs! does with the list chr-index hands the
  ;; run.
  (define (programs-of paths)
    (programs-table (chr-programs (build-chr-index "." paths))))

  ;; The same table over a list of programs.
  (define (programs-table programs)
    (let ([table (make-hashtable string-hash string=?)])
      (for-each
       (lambda (program)
         (let* ([name (cr:program-name program)]
                [old (hashtable-lookup table name)])
           (hashtable-set! table name (append (if old old '()) (list program)))))
       programs)
      table))

  ;; The program of a name in a table, or none.
  (define (program-of table name)
    (let ([programs (hashtable-lookup table name)])
      (if programs (car programs) none)))

  ;; The names a program's modules offer, in the program's order.
  (define (program-names program)
    (let loop ([rest (cr:program-modules program)] [done '()])
      (cond
        [(null? rest) done]
        [else
         (loop (cdr rest)
               (append done
                       (map cr:schema_name-name
                            (cr:schema_module-names (car rest)))))])))

  ;; The modules a program is made of, by name, in its order.
  (define (program-modules-named program)
    (map cr:schema_module-module (cr:program-modules program)))

  ;; The file a program's maker links to, as a name, or "none".
  (define (maker-file-of program)
    (let ([file (cr:program-path program)])
      (if file (base-name file) "none")))

  ;; A guess reason as the checks compare it, #f for none. Every constructor of
  ;; the type is here, so a new reason fails a check rather than the matcher.
  (define (guess-view reason)
    (if reason
        (match reason
          [(cr:guess_third_step count) (list 'third-step count)]
          [(cr:guess_ambiguous) 'ambiguous]
          [(cr:guess_note_elsewhere) 'note-elsewhere]
          [(cr:guess_one_top_level) 'one-top-level])
        #f))

  ;; What find-program makes of a file and a name's programs, as the checks
  ;; compare it: the maker's file and the guess.
  (define (placed-view importer programs)
    (call-with-values (lambda () (find-program importer programs))
      (lambda (program guess)
        (list (cr:program-path program) (guess-view guess)))))

  ;; One name of a program as the checks compare it: its name, the file it lands
  ;; on, its anchor and the words its tooltip opens with.
  (define (name-view-of program name)
    (let loop ([rest (cr:program-modules program)])
      (cond
        [(null? rest) (list "none")]
        [else
         (let ([entry (hashtable-lookup (cr:schema_module-by_name (car rest)) name)])
           (if entry
               (list (cr:schema_name-name entry)
                     (cr:schema_module-path (car rest))
                     (cr:schema_name-anchor entry)
                     (cr:schema_name-title entry))
               (loop (cdr rest))))])))

  ;;; YCHR's own export list, the oracle

  ;; Where `make explorer-build` writes the generated library of the program.
  (define oracle-path "build/gen/ychr/generated/checker.sls")

  ;; The export list of a `.sls` file, in order: the names of its `(export …)`
  ;; form, which is the third element of `(library NAME (export …) …)`. Nothing
  ;; else of the file is read.
  (define (export-names path)
    (let ([port (open-string-input-port (read-file->string path))])
      (let ([form (read port)])
        (if (and (pair? form) (eq? (car form) 'library))
            (map atom->string (cdr (car (cdr (cdr form)))))
            '()))))

  ;; A name YCHR writes as an identifier is a symbol, and one it could not is a
  ;; string.
  (define (atom->string atom) (if (string? atom) atom (symbol->string atom)))

  ;; The `MOD:NAME/ARITY` names of an export list whose MOD is one of the
  ;; program's modules, in the list's order: `prelude:tell_list/1` is YCHR's own
  ;; library and no module of the run, so it is not one (§4.7).
  (define (program-names-of-export names modules)
    (filter (lambda (name)
              (some? (memp (lambda (module)
                             (starts-with? name (string-append module ":")))
                           modules)))
            names))

  ;; The makers an export list's names hold: the bare names before the first
  ;; `MOD:NAME/ARITY` one, which is where §6.5 puts the maker.
  (define (makers-of-export names)
    (let loop ([rest names] [done '()])
      (cond
        [(null? rest) (reverse done)]
        [(modular? (car rest)) (reverse done)]
        [else (loop (cdr rest) (cons (car rest) done))])))

  ;; Does a name carry a module: is a `:` in it?
  (define (modular? name)
    (some? (memp (lambda (c) (char=? c #\:)) (string->list name))))

  ;; The short names an export list holds for a program (§6.5): the entries that
  ;; carry no module and are the `NAME/ARITY` half of one of the program's
  ;; names.
  ;; YCHR prints the pair for every constraint it exports, `prelude`'s with the
  ;; rest, so the program's own names are what says which short names are the
  ;; program's.
  (define (short-names-of-export names mod-names)
    (filter (lambda (name)
              (and (not (modular? name))
                   (some? (memp (lambda (mod-name)
                                  (string=? (short-label mod-name) name))
                                mod-names))))
            names))

  ;; The `NAME/ARITY` half of a `MOD:NAME/ARITY` name.
  (define (short-label name)
    (let loop ([rest (string->list name)])
      (cond
        [(null? rest) name]
        [(char=? (car rest) #\:) (list->string (cdr rest))]
        [else (loop (cdr rest))])))

  ;; The names of a that are none of b, in a's order: the diff two ways is the
  ;; check that two lists of names hold the same ones.
  (define (not-in a b)
    (filter (lambda (name)
              (not (some? (memp (lambda (other) (string=? other name)) b))))
            a))

  ;; Does str start with prefix?
  (define (starts-with? str prefix)
    (and (>= (string-length str) (string-length prefix))
         (string=? (substring str 0 (string-length prefix)) prefix)))

  ;; The `.chr` record of one fabricated file: a module, its export list and one
  ;; exported constraint.
  (define (probe-info path module constraint)
    (let ([text (string-append ":- module(" module ", [" constraint "/0]).\n"
                               ":- chr_constraint " constraint ".\n")])
      (chr-info text (read-chr text) path)))

  ;; The program `checker` and its modules, and the names both sides give it.
  (define checker-program (program-of (programs-of checker-paths) "checker"))

  (define checker-modules (program-modules-named checker-program))

  (define ours (program-names checker-program))

  (define oracle-export (export-names oracle-path))

  (define theirs (program-names-of-export oracle-export checker-modules))

  (define oracle-short (short-names-of-export oracle-export theirs))

  (define oracle-makers (makers-of-export oracle-export))

  ;; The program `prog` and the program `makerless`, from the fixtures, and the
  ;; two programs of the name `prog2`.
  (define prog-program
    (program-of (programs-of (list "code-explorer/tests/unit/data/prog/prog.chr"
                                   "code-explorer/tests/unit/data/prog/alpha.chr"))
                "prog"))

  (define makerless-program
    (program-of (programs-of (list "code-explorer/tests/unit/data/makerless/beta.chr"))
                "makerless"))

  (define tie-programs
    (hashtable-lookup
     (programs-of
      (list "code-explorer/tests/unit/data/prog-guess/prog2/prog2.chr"
            "code-explorer/tests/unit/data/prog-guess/deep/prog2/prog2.chr"))
     "prog2"))

  ;; A run of two files, one in a program's directory and one in the repo's
  ;; `chr/`, each with an exported constraint: a group sees both (the root
  ;; Makefile's `.chr` groups), so a program's names are of both. No fixture is
  ;; this, so the two `.chr` records are made from their text and given to
  ;; build-programs by path.
  (define fabricated
    (build-programs
     (list "checker/probe.chr" "chr/probe_shared.chr")
     (let ([table (make-hashtable string-hash string=?)])
       (hashtable-set! table "checker/probe.chr"
                       (probe-info "checker/probe.chr" "probe" "own"))
       (hashtable-set! table "chr/probe_shared.chr"
                       (probe-info "chr/probe_shared.chr" "probe_shared" "shared"))
       table)))

  ;;; 1. The corpus against YCHR's own output

  (printf "chr-program: ~a modules, ~a names, ~a maker, ~a short\n"
          (length checker-modules) (length ours) (length oracle-makers)
          (length (cr:program-short_names checker-program)))

  ;; The program is the 13 files of `checker/` and the repo's one module of
  ;; `chr/`: the build's group sees `chr/` and no other directory.
  (check-equal! "chr-program: the checker's 13 modules and the shared one"
                (list 14 #t)
                (list (length checker-modules)
                      (some? (memp (lambda (module) (string=? module "scheme"))
                                   checker-modules))))

  ;; Every name of the program is one YCHR exports for it, and every name YCHR
  ;; exports for a module of the run is one of the program's — which is the
  ;; check that a Scheme file's use of one is never a gap.
  (check-equal! "chr-program: the program's names are YCHR's own export list"
                '()
                (append (filter (lambda (name)
                                  (not (some? (memp (lambda (other) (string=? other name))
                                                    theirs))))
                                ours)
                        (filter (lambda (name)
                                  (not (some? (memp (lambda (other) (string=? other name))
                                                    ours))))
                                theirs)))

  ;; The maker is a name like any other of the list, and the list is where the
  ;; program's name comes from: the build's own word for it, not a literal here.
  (check-equal! "chr-program: the maker the export list names is the program's"
                (list '("checker") "checker" "checker")
                (list oracle-makers (car oracle-makers)
                      (cr:program-name checker-program)))

  (check-equal! "chr-program: 34 names, 34 short names and a name"
                (list 34 34 "checker")
                (list (length ours)
                      (length (cr:program-short_names checker-program))
                      (cr:program-name checker-program)))

  ;; §6.5's short names are the list's own: the export list holds a short
  ;; `NAME/ARITY` beside each `MOD:NAME/ARITY`, and the program offers one for
  ;; each pair unique across it. A missing or an extra one is a name a Scheme
  ;; file's use would leave plain when it is the program's, or link when it is
  ;; not.
  (check-equal! "chr-program: the short names are YCHR's own, both ways"
                '()
                (let ([mine (cr:program-short_names checker-program)])
                  (append (not-in mine oracle-short)
                          (not-in oracle-short mine))))

  ;; The two names §6.5 spells: `checker:check_library/4` is checker.chr's
  ;; declaration, and `sigs:tell_sigs/1` is sigs.chr's.
  (check-equal! "chr-program: a name of each module, its file and its anchor"
                (list (list "checker:check_library/4" "checker/checker.chr"
                            "def:check_library/4" "constraint check_library/4")
                      (list "sigs:tell_sigs/1" "checker/sigs.chr"
                            "def:tell_sigs/1" "constraint tell_sigs/1")
                      (list "infer:infer_groups/2" "checker/infer.chr"
                            "def:infer_groups/2" "constraint infer_groups/2"))
                (list (name-view-of checker-program "checker:check_library/4")
                      (name-view-of checker-program "sigs:tell_sigs/1")
                      (name-view-of checker-program "infer:infer_groups/2")))

  ;;; 2. The `chr/` clause, fabricated

  (check-equal! "chr-program: a program's modules are its directory's and chr/"
                (list (list "probe" "probe_shared")
                      '("probe:own/0" "probe_shared:shared/0"))
                (let ([program (program-of (programs-table fabricated) "checker")])
                  (list (program-modules-named program) (program-names program))))

  ;;; 3. A program with a `P.chr`

  (check-equal! "chr-program: a program with a P.chr names it as its maker's file"
                (list "prog" "prog.chr" (list "alpha" "prog")
                      '("alpha:go/1" "prog:start/1"))
                (list (cr:program-name prog-program)
                      (maker-file-of prog-program)
                      (program-modules-named prog-program)
                      (program-names prog-program)))

  ;; `alpha`'s constraint is the name `alpha.chr` holds, at the anchor its
  ;; declaration minted: the file is the module's own, and no lookup chose it.
  (check-equal! "chr-program: a module's name is its own file's"
                (list "alpha:go/1" "code-explorer/tests/unit/data/prog/alpha.chr"
                      "def:go/1" "constraint go/1")
                (name-view-of prog-program "alpha:go/1"))

  ;; The choice of a program under a test data directory is §6.3's third step's
  ;; and a guess, with the count of the programs it chose among.
  (check-equal! "chr-program: a program under a test directory is a guess of one"
                (list "code-explorer/tests/unit/data/prog/prog.chr"
                      (list 'third-step 1))
                (placed-view "code-explorer/tests/unit/match.ss"
                             (list prog-program)))

  ;;; 4. A program with no `P.chr`

  (check-equal! "chr-program: a program with no P.chr has no maker file"
                (list "makerless" "none" (list "beta") '("beta:finish/0"))
                (list (cr:program-name makerless-program)
                      (maker-file-of makerless-program)
                      (program-modules-named makerless-program)
                      (program-names makerless-program)))

  (check-equal! "chr-program: its maker has no file, and the program is a guess"
                (list #f #t)
                (let-values ([(program guess) (find-program "code-explorer/tests/unit/x.ss"
                                                             (list makerless-program))])
                  (list (cr:program-path program) (some? guess))))

  ;;; 5. A tie

  (check-equal! "chr-program: two directories of one name are a guess of two"
                (list 2
                      "code-explorer/tests/unit/data/prog-guess/deep/prog2/prog2.chr"
                      (list 'third-step 2))
                (list (length tie-programs)
                      (car (placed-view "code-explorer/tests/unit/data/prog-guess/x.ss"
                                        tie-programs))
                      (cadr (placed-view "code-explorer/tests/unit/data/prog-guess/x.ss"
                                         tie-programs))))

  (check-equal! "chr-program: two directories of one name are two programs"
                (list '("prog2:two/1") '("prog2:one/1") '("two/1") '("one/1"))
                (list (program-names (car tie-programs))
                      (program-names (cadr tie-programs))
                      (cr:program-short_names (car tie-programs))
                      (cr:program-short_names (cadr tie-programs))))

  ;;; 6. The short names

  ;; §6.5 says the library exports a short `NAME/ARITY` for a name that is
  ;; unique in the program, and the explorer does not resolve it: `go/1` is
  ;; `alpha`'s one name, and `nothing/1` is no name of the program's.
  (check-equal! "chr-program: the short names are the program's, once each"
                (list '("go/1" "start/1") '("finish/0") #f)
                (list (cr:program-short_names prog-program)
                      (cr:program-short_names makerless-program)
                      (some? (memp (lambda (name) (string=? name "nothing/1"))
                                   (cr:program-short_names prog-program)))))

  ;;; 7. No program at all

  ;; `(ychr generated h5)` is the library of `spikes/h5-unify/h5.ss` and there is
  ;; no `h5/` directory: no program of the run has that name, and the library is
  ;; the open one it was (§4.7).
  (check-equal! "chr-program: a name no directory holds is no program"
                (list #f #f)
                (list (some? (memp (lambda (program)
                                     (string=? (cr:program-name program) "h5"))
                                   (chr-programs (build-chr-index "." checker-paths))))
                      (some? (hashtable-lookup (programs-of checker-paths)
                                               "h5")))))
