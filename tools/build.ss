;;; Compiles libraries into the object roots, in dependency order.
;;; Run it with --libdirs, --libexts, --compile-imported-libraries and
;;; --program (see the Makefile). Importing a library compiles it, and what
;;; it imports, when the object file is missing or old.
;;;
;;; Each argument is a library file (vhc/std.sls) or a library name written
;;; as a list, like "(ychr runtime)".
(import (chezscheme))

;; "vhc/foo/bar.sls" -> (vhc foo bar)
(define (path->library-name path)
  (let loop ([i 0] [start 0] [parts '()])
    (cond
      [(= i (string-length path))
       (let ([last (substring path start i)])
         (map string->symbol
              (reverse (cons (strip-extension last) parts))))]
      [(char=? (string-ref path i) #\/)
       (loop (+ i 1) (+ i 1) (cons (substring path start i) parts))]
      [else (loop (+ i 1) start parts)])))

(define (ends-with? str suffix)
  (let ([n (string-length str)] [m (string-length suffix)])
    (and (>= n m) (string=? (substring str (- n m) n) suffix))))

(define (strip-extension name)
  (if (ends-with? name ".sls")
      (substring name 0 (- (string-length name) 4))
      name))

(define (fail msg)
  (display msg (current-error-port))
  (newline (current-error-port))
  (exit 1))

(define (library-name-of-file path)
  (let ([form (call-with-input-file path read)])
    (cond
      [(and (pair? form) (eq? (car form) 'library) (pair? (cdr form)))
       (cadr form)]
      [else (fail (string-append path ": not a library"))])))

(define (build-file! path)
  (let ([expected (path->library-name path)]
        [found (library-name-of-file path)])
    (unless (equal? expected found)
      (fail (format "~a: library name ~s does not match its path, expected ~s"
                    path found expected)))
    (environment found)))

(define (build-arg! arg)
  (if (char=? (string-ref arg 0) #\()
      (environment (read (open-input-string arg)))
      (build-file! arg)))

(parameterize ([generate-inspector-information #f])
  (for-each build-arg! (cdr (command-line))))

;; Our object root: VHC_OBJ_DIR, or build/obj. It must hold the .so
;; files of the sources in ".", with the same layout. No trailing /.
(define obj-dir
  (let ([d (getenv "VHC_OBJ_DIR")])
    (cond
      [(or (not d) (= (string-length d) 0)) "build/obj"]
      [(ends-with? d "/") (substring d 0 (- (string-length d) 1))]
      [else d])))

;; Object files with no source (the source was deleted or renamed) would
;; still be loaded. Delete them. Only obj-dir: the other roots are not
;; ours to prune.
(define (remove-orphans! dir)
  (for-each
   (lambda (name)
     (let ([path (string-append dir "/" name)])
       (cond
         [(file-directory? path) (remove-orphans! path)]
         [(ends-with? name ".so")
          (let ([src (string-append
                      (substring path (+ (string-length obj-dir) 1)
                                 (- (string-length path) 3))
                      ".sls")])
            (unless (file-exists? src)
              (printf "removing orphan ~a\n" path)
              (delete-file path)))]
         [else (void)])))
   (directory-list dir)))

(when (file-directory? obj-dir)
  (remove-orphans! obj-dir))
