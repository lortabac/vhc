;;; (vhc backend order): the compile order of vhc-backend's files and
;;; the header pre-read (Note [Compile order]). tests/unit/order.ss is
;;; the checker's.
(import (chezscheme) (tests harness) (tests unit-util)
        (vhc std)
        (vhc backend order)
        (prefix (ychr ground-types core) core:))

(define work "build/test-backend-order")

(system (string-append "rm -rf " work " && mkdir -p " work))

;; The entry of a file named m, module main:m, with deps on the main
;; modules ds.
(define (file m . ds)
  (make-entry m (some (core:make-header "main" m (core:make-flags 1 '() '())
                                        (map (lambda (d) (core:make-dep "main" d)) ds)
                                        '() #t))))

;; A file with no header.
(define (bad m) (make-entry m none))

(define (order . entries) (map entry-path (compile-order entries)))

(check-equal! "empty" '() (order))
(check-equal! "independent files keep their order" '("A" "B" "C")
              (order (file "A") (file "B") (file "C")))
(check-equal! "a chain given backwards" '("C" "B" "A")
              (order (file "A" "B") (file "B" "C") (file "C")))
(check-equal! "deps first already: unchanged" '("C" "B" "A")
              (order (file "C") (file "B" "C") (file "A" "B")))
;; A needs B and C; B and C need D. Ties go in command-line order.
(check-equal! "diamond" '("D" "C" "B" "A")
              (order (file "A" "B" "C") (file "D") (file "C" "D") (file "B" "D")))
(check-equal! "diamond, deps in command-line order" '("C" "B" "A")
              (order (file "A" "B" "C") (file "C") (file "B")))
(check-equal! "deps outside the set are ignored" '("A" "B")
              (order (file "A" "X") (file "B" "Y")))
;; A dep of another unit is another module.
(check-equal! "another unit" '("A" "B")
              (order (file "A")
                     (make-entry "B" (some (core:make-header
                                            "other" "A" (core:make-flags 1 '() '()) '()
                                            '() #t)))))
(check-equal! "2-cycle [A, B]" '("B" "A") (order (file "A" "B") (file "B" "A")))
(check-equal! "2-cycle [B, A]" '("A" "B") (order (file "B" "A") (file "A" "B")))
(check-equal! "3-cycle" '("C" "B" "A")
              (order (file "A" "B") (file "B" "C") (file "C" "A")))
(check-equal! "a cycle plus a tail" '("T" "B" "A" "U")
              (order (file "U" "A") (file "A" "B") (file "B" "A" "T") (file "T")))
(check-equal! "a file with no header has no deps and is no dep" '("B" "A" "x" "C")
              (order (file "A" "B") (bad "x") (file "B") (file "C" "x")))

;;; Duplicates

(define (dup-paths . entries)
  (let ([d (duplicate-modules entries)])
    (if d (list (entry-path (fst d)) (entry-path (snd d))) '())))

(check-equal! "no duplicates" '() (dup-paths (file "A") (file "B") (bad "x") (bad "x")))
(check-equal! "a duplicate" '("A" "A2")
              (dup-paths (file "A") (file "B")
                         (make-entry "A2" (entry-header (file "A")))))
(check-equal! "the first pair" '("B" "B2")
              (dup-paths (file "A") (file "B")
                         (make-entry "B2" (entry-header (file "B")))
                         (make-entry "A2" (entry-header (file "A")))))

;;; The header pre-read

(define (header-of path)
  (let ([h (read-header-line path)])
    (and h (list (core:header-unit h) (core:header-module h)
                 (map (lambda (d) (list (core:dep-unit d) (core:dep-module d)))
                      (core:header-deps h))))))

(check-equal! "Boot.vcore"
              '("main" "Boot" (("base-4.22.0.0-2cc2" "Prelude") ("main" "Boot.Use")))
              (header-of "tests/core/golden/main/Boot.vcore"))
;; Line 1 is the diag of this fixture; line 2 is fine.
(check-equal! "fail/version.vcore: the header"
              '("main" "M" ())
              (let ([h (header-of "tests/core/sexp/fail/version.vcore")])
                (and h (list (car h) (cadr h) (caddr h)))))
(check-equal! "read-entry" "main"
              (let ([h (entry-header (read-entry "tests/core/golden/main/Boot.vcore"))])
                (and h (core:header-unit h))))

;; Writes the bytes to work/name. Returns the path.
(define (bytes-file name bytes)
  (let ([path (string-append work "/" name)])
    (call-with-port (open-file-output-port path (file-options no-fail))
      (lambda (p) (put-bytevector p (u8-list->bytevector bytes))))
    path))

(define (text-bytes s) (bytevector->u8-list (string->utf8 s)))

(define line1 (text-bytes "(vhc-core 2)\n"))

(check-equal! "junk on line 2" #f
              (header-of (bytes-file "junk.vcore"
                                     (append line1 (text-bytes "(junk)\n")))))
(check-equal! "no line 2" #f (header-of (bytes-file "one.vcore" line1)))
(check-equal! "no LF after line 2" #f
              (header-of (bytes-file "nolf.vcore"
                                     (append line1 (text-bytes "(header \"main\"")))))
(check-equal! "bad UTF-8 on line 2" #f
              (header-of (bytes-file "utf8.vcore"
                                     (append line1 (text-bytes "(header \"m")
                                             '(255 254) (text-bytes "\"\n")))))
(check-equal! "a missing file" #f (header-of (string-append work "/none.vcore")))
