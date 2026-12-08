;;; The shared body of the launchers (bin/vhc-check, bin/vhc-core,
;;; bin/vhc-backend, bin/vhc-run, bin/vhc-link). A launcher defines
;;; tool (its name, for messages) and loads this file, then imports
;;; its main library and calls main.
;;; This file sets root and the library paths.
;;;
;;; It can't be a library (the paths must be set before the import),
;;; so the checker never looks at it or at the launchers, and they
;;; break some STYLE rules (parameters set by a call, cons for pairs,
;;; car, a bare #f from find-line, top-level names shared through the
;;; interaction environment).
;;;
;;; The tools need make build. They load the objects from build/ and
;;; never compile: compile-imported-libraries is #f. A source newer
;;; than its object is loaded in memory instead, and nothing is
;;; written. So after an edit, run make build, or a tool may run old
;;; code.

;; The repo root: the parent of the launcher's dir. "." when the
;; launcher is bin/vhc-check, ".." when it is ./vhc-check. Symlinks to
;; the launcher are not followed: a link in another dir finds no
;; launch.ss next to it, an uncaught Chez error (exit 255). A dir that
;; ends in . or .. (bin/./vhc-check) gives a wrong root: then it says
;; "no build". Not worth handling.
(define root
  (let ([dir (path-parent (car (command-line)))])
    (cond
      [(or (string=? dir "") (string=? dir ".")) ".."]
      [else
       (let ([parent (path-parent dir)])
         (if (string=? parent "") "." parent))])))

;; Writes "TOOL: msg" to stderr and exits with 2.
(define (die! msg)
  (display (string-append tool ": " msg "\n") (current-error-port))
  (exit 2))

;; The text after prefix on the first line of path that starts with
;; it, or #f.
(define (find-line path prefix)
  (call-with-input-file path
    (lambda (p)
      (let loop ()
        (let ([line (get-line p)])
          (cond
            [(eof-object? line) #f]
            [(and (>= (string-length line) (string-length prefix))
                  (string=? (substring line 0 (string-length prefix)) prefix))
             (substring line (string-length prefix) (string-length line))]
            [else (loop)]))))))

;; The YCHR runtime the objects were built against: make writes it to
;; build/.toolchain.
(define ychr-dir
  (let ([stamp (string-append root "/build/.toolchain")])
    (unless (file-exists? stamp)
      (die! "no build: run make build"))
    (or (find-line stamp "ychr dir: ")
        (die! (string-append stamp ": no ychr dir line")))))

;; The same roots as LIBDIRS in the Makefile.
(library-directories
 (list (cons root (string-append root "/build/obj"))
       (cons (string-append root "/build/gen") (string-append root "/build/gen"))
       (cons (string-append ychr-dir "/scheme") (string-append root "/build/ychr-rt"))))
(library-extensions '((".sls" . ".so")))
(compile-imported-libraries #f)
