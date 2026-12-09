;;; bin/vhc-link (D248): the CLI's usage and path problems, the #!
;;; line check, the runtime's load order and the static module scan.
;;; The runs that link real programs are in tests/unit/run-core.ss,
;;; with tests/run/core/main.
(import (chezscheme) (tests harness) (tests unit-util)
        (vhc std)
        (only (vhc backend iface) write-iface!)
        (only (vhc backend load) static-modules)
        (only (vhc backend link) shebang-line shebang-problem runtime-libraries)
        (prefix (ychr ground-types iface) iface:))

(define work "build/test-link")

(system (string-append "rm -rf " work " && mkdir -p " work))

;; Runs bin/vhc-link with args. Returns the status, stdout and stderr.
(define (vhc-link args)
  (run-capture (string-append "timeout 120 " (scheme-bin) " --script bin/vhc-link "
                              args)))

;; Checks that vhc-link with args gives status, stdout and stderr.
(define (check-link! name args status stdout stderr)
  (let-values ([(st o e) (vhc-link args)])
    (check-equal! name (list status stdout stderr) (list st o e))))

;;; Usage

(define usage-text
  "usage: vhc-link [--obj DIR]... [--native LIB]... --out EXE [--] ROOT.vcore\n")

(define root "tests/run/core/main/normal/main.vcore")
(define exe (string-append work "/main"))

;; "vhc-link: problem" and the usage.
(define (usage problem)
  (string-append "vhc-link: " problem "\n" usage-text))

(check-link! "usage: no args" "" 2 "" (usage "no --out EXE given"))
(check-link! "usage: no --out" root 2 "" (usage "no --out EXE given"))
(check-link! "usage: no ROOT" (string-append "--out " exe) 2 ""
             (usage "no ROOT.vcore given"))
(check-link! "usage: no ROOT after --" (string-append "--out " exe " --") 2 ""
             (usage "no ROOT.vcore given"))
(check-link! "usage: two ROOTs" (string-append "--out " exe " " root " b.vcore") 2 ""
             (usage "more than one ROOT.vcore: b.vcore"))
(check-link! "usage: --obj with no DIR" "--obj" 2 "" (usage "--obj needs a DIR"))
(check-link! "usage: --native with no LIB" (string-append "--native --out " exe) 2 ""
             (usage "--native needs a LIB"))
(check-link! "usage: --out with no EXE" "--out" 2 "" (usage "--out needs an EXE"))
(check-link! "usage: --out with an empty EXE" "--out ''" 2 ""
             (usage "--out needs an EXE"))
(check-link! "usage: --out twice" (string-append "--out " exe " --out " exe " " root) 2 ""
             (usage "--out given twice"))
(check-link! "usage: an unknown option" (string-append "--main --out " exe " " root) 2 ""
             (usage "unknown option --main"))
(check-link! "usage: an option after ROOT"
             (string-append "--out " exe " " root " --obj x")
             2 "" (usage "more than one ROOT.vcore: --obj"))

;;; Paths

(check-link! "paths: an --obj that is no dir"
             (string-append "--obj " work "/nope --out " exe " " root) 2 ""
             (string-append "vhc-link: " work "/nope: no such directory\n"))
(check-link! "paths: a missing ROOT"
             (string-append "--out " exe " " work "/nope.vcore") 2 ""
             (string-append "vhc-link: " work "/nope.vcore: no such file or directory\n"))
(check-link! "paths: a missing LIB"
             (string-append "--native " work "/nope.so --out " exe " " root) 2 ""
             (string-append "vhc-link: " work "/nope.so: no such file or directory\n"))
(check-link! "paths: a LIB that is a dir"
             (string-append "--native " work " --out " exe " " root) 2 ""
             (string-append "vhc-link: " work ": is a directory\n"))
(check-link! "paths: --out is a dir"
             (string-append "--out " work " " root) 2 ""
             (string-append "vhc-link: " work ": is a directory\n"))

;; A ROOT that is not Core: the reader's diag, nothing written.
(let ([junk (string-append work "/junk.vcore")])
  (with-output-to-file junk (lambda () (display "junk")) 'replace)
  (let-values ([(st o e) (vhc-link (string-append "--out " exe " " junk))])
    (check-equal! "paths: a ROOT that doesn't read: status, stdout" '(2 "") (list st o))
    (check! "paths: a ROOT that doesn't read: the diag" (starts-with? e junk))
    (check! "paths: a ROOT that doesn't read: no EXE" (not (file-exists? exe)))))

;;; The #! line

;; A path of n bytes, made of a's.
(define (path-of n)
  (string-append "/" (make-string (- n 1) #\a)))

;; "#!" and " --script" are 11 bytes.
(check-equal! "shebang: the line" "#!/x/scheme --script" (shebang-line "/x/scheme"))
(check-equal! "shebang: 255 bytes is fine" #f (shebang-problem (path-of 244)))
(check-equal! "shebang: 255 bytes" 255 (string-length (shebang-line (path-of 244))))
(check-equal! "shebang: 256 bytes"
              (string-append "the #! line for " (path-of 245)
                             " is 256 bytes, over Linux's limit of 255:"
                             " install Chez at a shorter path")
              (shebang-problem (path-of 245)))
;; Bytes, not chars: é is two.
(check! "shebang: bytes count"
        (string? (shebang-problem (string-append (path-of 243) "\x00e9;"))))
(check-equal! "shebang: a space"
              (string-append "the #! line for /a b/scheme has a space, a tab or a"
                             " newline, which Linux splits: install Chez at a path"
                             " without one")
              (shebang-problem "/a b/scheme"))
(check! "shebang: a tab" (string? (shebang-problem "/a\tb/scheme")))

;;; The runtime's libraries (Note [Runtime objects] in (vhc backend link))

(environment '(vhc runtime))

(define libs (runtime-libraries))

;; Does a come before b in libs?
(define (before? a b)
  (let ([ta (member a libs)] [tb (member b libs)])
    (and ta tb (> (length ta) (length tb)))))

(check! "runtime: each library after its imports"
        (for-all (lambda (lib)
                   (for-all (lambda (dep) (before? dep lib))
                            (filter (lambda (d) (eq? (car d) 'vhc))
                                    (library-imports lib))))
                 libs))
(check-equal! "runtime: the umbrella last" '(vhc runtime) (car (reverse libs)))
(check! "runtime: has entry" (pair? (member '(vhc runtime entry) libs)))
(check! "runtime: has platform" (pair? (member '(vhc runtime platform) libs)))
(check! "runtime: has config" (pair? (member '(vhc runtime config) libs)))
(check! "runtime: no version" (not (member '(vhc runtime version) libs)))
(check! "runtime: no duplicates"
        (= (length libs)
           (length (fold-left (lambda (acc l) (if (member l acc) acc (cons l acc)))
                              '() libs))))
(check! "runtime: each has an object"
        (for-all (lambda (l) (string? (library-object-filename l))) libs))
(check-equal! "runtime: the same order twice" libs (runtime-libraries))

;;; The static scan

;; Writes the .vbi of unit:m into dir, with n static entries.
(define (fake-vbi! dir unit m n)
  (system (string-append "mkdir -p " dir "/" unit))
  (write-iface! (string-append dir "/" unit "/" m ".vbi")
                (iface:make-iface unit m 0 0 0 '() '() '()
                                  (map (lambda (k) (iface:make-static k k "s")) (iota n))
                                  #f)))

(define d1 (string-append work "/d1"))
(define d2 (string-append work "/d2"))
(fake-vbi! d1 "main" "B" 1)
(fake-vbi! d1 "main" "A" 0)
(fake-vbi! d1 "lib" "Z" 2)
;; Shadowed by d1's: d2's B has none, so B stays a static module.
(fake-vbi! d2 "main" "B" 0)
;; Only d2 has C.
(fake-vbi! d2 "main" "C" 1)
;; d1's A has none; d2's would, but d1 comes first.
(fake-vbi! d2 "main" "A" 1)
;; Writes "x" to path.
(define (junk-file! path)
  (with-output-to-file path (lambda () (display "x")) 'replace))

;; Not a unit dir, nor a .vbi, nor a module: skipped.
(junk-file! (string-append d1 "/stdout"))
(junk-file! (string-append d1 "/main/B.so"))
(junk-file! (string-append d1 "/main/..vbi"))
(junk-file! (string-append d1 "/main/...vbi.not"))

(let-values ([(mods problem) (static-modules (list d1 d2))])
  (check-equal! "statics: first dir wins, sorted"
                '(("lib" . "Z") ("main" . "B") ("main" . "C"))
                mods)
  (check-equal! "statics: no problem" #f problem))
(let-values ([(mods problem) (static-modules (list d2 d1))])
  (check-equal! "statics: the other dir first"
                '(("lib" . "Z") ("main" . "A") ("main" . "C"))
                mods))
(let-values ([(mods problem) (static-modules '())])
  (check-equal! "statics: no dirs" '(() #f) (list mods problem)))

(junk-file! (string-append d2 "/main/Bad.vbi"))
(let-values ([(mods problem) (static-modules (list d1 d2))])
  (check-equal! "statics: a bad .vbi"
                (list '() (string-append d2 "/main/Bad.vbi: not a backend interface"))
                (list mods problem)))

;; A unit dir it can't read. Skipped as root.
(unless (root?)
  (let ([d3 (string-append work "/d3")])
    (system (string-append "mkdir -p " d3 "/locked && chmod 000 " d3 "/locked"))
    (let-values ([(mods problem) (static-modules (list d1 d3))])
      (check-equal! "statics: a dir it can't read"
                    (list '() (string-append d3 "/locked: can't read the directory"))
                    (list mods problem)))
    (system (string-append "chmod 755 " d3 "/locked"))))
