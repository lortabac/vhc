;;; vhc-link's main (spec §9.1, D248): writes the development
;;; executable of a main program, one file that runs under Chez's
;;; --script. bin/vhc-link sets the library paths and calls main. See
;;; Note [Executable] and Note [Runtime objects].
;;;
;;; The plan is (vhc backend program)'s, as for vhc-run --main.
(library (vhc backend link)
  (export
    ;; The tool
    main
    ;; Parts, for the tests
    shebang-line shebang-problem runtime-libraries)
  (import (chezscheme)
          (vhc std)
          (vhc cli)
          (only (vhc backend load) obj-so)
          (vhc backend program)
          (only (vhc backend roots) program-roots))

  #| Note [Executable]

  vhc-link writes EXE as:

  1. "#!S --script" and a newline. S is the binary of the Chez that
     runs vhc-link (/proc/self/exe, symlinks resolved), so the exe
     runs on the Chez its objects were made for. If S is no regular
     file (say "... (deleted)" after an upgrade), exit 2. Linux reads
     at most 255 bytes of the line and splits it at spaces, so a
     longer line, or an S with a space, a tab or a newline, is exit 2;
  2. the runtime's library objects (Note [Runtime objects]);
  3. the objects of the program, in plan-program's load order (Note
     [Program plan] in (vhc backend program));
  4. a trailer compiled here: (hs-main (list LIB...) #f 'U:Main.main
     (path-last (car (command-line)))). The LIBs are the --native
     paths, made absolute. argv #f: hs-main takes it from
     (command-line) and /proc. hs-main's last argument, the name in
     its messages and the C prog name, is the exe's own basename when
     it runs: a renamed exe says its new name, as GHC's.

  Before it writes anything, vhc-link loads the program's objects in
  its own process and checks the entry and roots are bound, as
  vhc-run --main does (load-program!). So an object that would not
  load in the exe, say one compiled against another build of the
  runtime with the same exports (the runtime hash can't tell), is
  exit 2 at link time, not Chez's "different compilation instance",
  exit 255, when the exe starts. The objects copied are the ones that
  loaded, and the runtime's are this process's.

  Chez's load skips a #! line and reads fasl objects up to the end of
  the file, even past a second fasl header, so the objects are copied
  as they are: no concatenate-object-files (it refuses a #! input). A
  library object registers its library; a later import of it finds
  it with no disk lookup. Libraries are invoked when first needed, so
  even a wrong runtime order loads (checked once by hand), but we keep
  each after its imports, as the CSUG asks.

  The file is written as EXE.tmp, made 755, then renamed to EXE. On
  any failure EXE.tmp is deleted and EXE is left as it was.
  |#

  #| Note [Runtime objects]

  The runtime's objects are those of (vhc runtime) and every (vhc ...)
  library it imports, transitively: a depth-first post-order over
  library-imports, each library's imports sorted by name, so the
  bytes are stable. (vhc runtime version) is imported by nobody, so
  it is left out. Chez's own libraries ((chezscheme), (rnrs ...),
  (scheme ...)) are skipped; any other is an internal error.

  The object of each is library-object-filename's: the build that
  this vhc-link runs, the one the modules were compiled against. A
  (vhc ...) library with no object (launch.ss loaded it from source,
  newer than its object) is "(vhc runtime X): no compiled object: run
  make build", exit 2.
  |#

  ;; The usage line.
  (define usage-line
    "usage: vhc-link [--obj DIR]... [--native LIB]... --out EXE [--] ROOT.vcore")

  ;; Linux's limit on the #! line, in bytes, without the newline.
  (define shebang-limit 255)

  ;; The options of a run. dirs and natives newest first.
  (define-record-type opts
    (fields dirs natives out)
    (sealed #t))

  ;; No dirs, no natives, no out.
  (define no-opts (make-opts '() '() none))

  ;; o with a dir or a native added, or out set.
  (define (opts-add-dir o dir)
    (make-opts (cons dir (opts-dirs o)) (opts-natives o) (opts-out o)))
  (define (opts-add-native o lib)
    (make-opts (opts-dirs o) (cons lib (opts-natives o)) (opts-out o)))
  (define (opts-with-out o out)
    (make-opts (opts-dirs o) (opts-natives o) (some out)))

  ;; Runs vhc-link. args: the command-line arguments. Returns the exit
  ;; status: 0 written, 2 anything else. Options come first, in any
  ;; order; then ROOT.vcore, or after --.
  (define (main args)
    (let loop ([args args] [o no-opts])
      (cond
        [(null? args) (start! o '())]
        [(string=? (car args) "--obj")
         (if (dir-arg? (cdr args))
             (loop (cddr args) (opts-add-dir o (cadr args)))
             (usage! "--obj needs a DIR"))]
        [(string=? (car args) "--native")
         ;; dir-arg? fits a LIB too: not empty, not an option.
         (if (dir-arg? (cdr args))
             (loop (cddr args) (opts-add-native o (cadr args)))
             (usage! "--native needs a LIB"))]
        [(string=? (car args) "--out")
         (cond
           [(opts-out o) (usage! "--out given twice")]
           [(dir-arg? (cdr args)) (loop (cddr args) (opts-with-out o (cadr args)))]
           [else (usage! "--out needs an EXE")])]
        [(string=? (car args) "--") (start! o (cdr args))]
        [(option-arg? (car args)) (usage! (string-append "unknown option " (car args)))]
        [else (start! o args)])))

  ;; Prints the problem and the usage. Returns 2.
  (define (usage! problem)
    (tool-usage! "vhc-link" usage-line problem))

  ;; Checks the options and paths, then links. rest: the ROOT.vcore.
  (define (start! o rest)
    (let ([out (opts-out o)])
      (cond
        [(not out) (usage! "no --out EXE given")]
        [(null? rest) (usage! "no ROOT.vcore given")]
        [(pair? (cdr rest))
         (usage! (string-append "more than one ROOT.vcore: " (cadr rest)))]
        [else
         (let ([dirs (if (null? (opts-dirs o)) '(".") (reverse (opts-dirs o)))]
               [natives (reverse (opts-natives o))]
               [root (car rest)]
               [out-dir (path-parent out)]
               [bad (path-problems (cons (car rest) (reverse (opts-natives o))))])
           (cond
             [(find (lambda (d) (not (file-directory? d))) dirs)
              => (lambda (d) (say! (string-append d ": no such directory")) 2)]
             [(pair? bad)
              (for-each say! bad)
              2]
             [(file-directory? out) (say! (string-append out ": is a directory")) 2]
             [(and (not (string=? out-dir "")) (not (file-directory? out-dir)))
              (say! (string-append out-dir ": no such directory"))
              2]
             [else
              (tool-edge! "vhc-link"
                          (lambda ()
                            (read-vcore-then
                             "vhc-link" root
                             (lambda (v hash)
                               (link! dirs natives out root hash v)))))]))])))

  ;; Plans the program v, read from path with hash hash, loads it as a
  ;; trial and writes out (Note [Executable]). natives: the LIBs as
  ;; given.
  (define (link! dirs natives out path hash v)
    (let ([prog (plan-program "vhc-link" dirs path hash v program-roots)])
      (cond
        [(pair? (program-problems prog))
         (for-each say! (program-problems prog))
         2]
        [else
         (let ([bad (load-program! prog program-roots #f)])
           (cond
             [(pair? bad)
              (for-each say! bad)
              2]
             [else (write-program! natives out prog)]))])))

  ;; Writes out for prog, which loaded: finds the Chez binary and the
  ;; runtime's objects first. Gives the exit status.
  (define (write-program! natives out prog)
    (let ([scheme (self-executable-path)]
          [libs (runtime-libraries)])
      (cond
        [(not (and scheme (file-regular? scheme)))
         (say! "can't find the path of Chez (/proc/self/exe)")
         2]
        [(shebang-problem scheme) => (lambda (p) (say! p) 2)]
        [(find (lambda (lib) (not (library-object-filename lib))) libs)
         => (lambda (lib)
              (say! (string-append (library-text lib)
                                   ": no compiled object: run make build"))
              2)]
        [else
         (let ([sos (append (map library-so libs) (map obj-so (program-objs prog)))])
           (write-exe! out (shebang-line scheme) sos (trailer-forms natives prog))
           0)])))

  ;; The #! line for the Chez binary at scheme, without the newline.
  (define (shebang-line scheme)
    (string-append "#!" scheme " --script"))

  ;; Why shebang-line can't hold scheme, or none (Note [Executable]).
  (define (shebang-problem scheme)
    (let ([n (bytevector-length (string->utf8 (shebang-line scheme)))])
      (cond
        [(exists (lambda (ch) (some? (memv ch '(#\space #\tab #\newline))))
                 (string->list scheme))
         (some (string-append "the #! line for " scheme
                              " has a space, a tab or a newline, which Linux splits:"
                              " install Chez at a path without one"))]
        [(> n shebang-limit)
         (some (string-append "the #! line for " scheme " is " (number->string n)
                              " bytes, over Linux's limit of "
                              (number->string shebang-limit)
                              ": install Chez at a shorter path"))]
        [else none])))

  ;; The runtime's libraries, each after its imports (Note [Runtime
  ;; objects]). (vhc runtime) must be loaded.
  (define (runtime-libraries)
    (let ([seen (make-hashtable string-hash string=?)]
          [acc (box '())])
      (define (visit! lib)
        (unless (hashtable-contains? seen (library-text lib))
          (hashtable-set! seen (library-text lib) #t)
          (for-each visit!
                    (list-sort (lambda (a b) (string<? (library-text a) (library-text b)))
                               (filter runtime-library? (library-imports lib))))
          (set-box! acc (cons lib (unbox acc)))))
      (visit! '(vhc runtime))
      (reverse (unbox acc))))

  ;; Is lib, an import of the runtime, one of ours? #f for Chez's own.
  (define (runtime-library? lib)
    (cond
      [(null? lib) (error 'runtime-library? "empty library name")]
      [(eq? (car lib) 'vhc) #t]
      [(memq (car lib) '(chezscheme rnrs scheme)) #f]
      [else
       (error 'runtime-library? "not a runtime or Chez library" (library-text lib))]))

  ;; "(vhc runtime x)" for lib.
  (define (library-text lib)
    (call-with-string-output-port
      (lambda (port)
        (put-string port "(")
        (put-string port (symbol->string (car lib)))
        (for-each (lambda (s)
                    (put-string port " ")
                    (put-string port (symbol->string s)))
                  (cdr lib))
        (put-string port ")"))))

  ;; The object of lib, which has one.
  (define (library-so lib)
    (or (library-object-filename lib)
        (error 'library-so "no object" (library-text lib))))

  ;; The trailer: runs prog's entry with the natives, made absolute
  ;; (Note [Executable]).
  (define (trailer-forms natives prog)
    (let ([libs (map absolute-path natives)]
          [entry (program-entry prog)])
      (list `(import (only (vhc runtime) hs-main))
            `(hs-main (list ,@libs) #f (quote ,entry) (path-last (car (command-line)))))))

  ;; Writes the exe at out: line, the objects at sos, then forms
  ;; compiled. Through out.tmp, deleted when something raises.
  (define (write-exe! out line sos forms)
    (let ([tmp (string-append out ".tmp")])
      ;; Not control flow: cleanup, and the raise goes on to the edge.
      (guard (c [else (delete-file tmp) (raise c)])
        (call-with-binary-output-file tmp
          (lambda (port)
            (put-bytevector port (string->utf8 (string-append line "\n")))
            (for-each (lambda (so) (put-bytevector port (read-file->bytevector so))) sos)
            (parameterize ([generate-inspector-information #f]
                           [generate-procedure-source-information #f])
              (compile-to-port forms port))))
        (chmod tmp #o755)
        (rename-file tmp out))))

  ;; Writes "vhc-link: msg" to stderr.
  (define (say! msg)
    (tool-say! "vhc-link" msg)))
