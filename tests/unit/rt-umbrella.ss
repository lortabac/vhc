;;; The umbrella (vhc runtime) exports exactly the union of the
;;; runtime libraries it re-exports. So a new runtime export can't be
;;; left out of it. An rt- test: it runs against both variants.
(import (chezscheme) (tests harness) (only (tests unit-util) ends-with?))

(define parts
  '((vhc runtime exception) (vhc runtime thunk) (vhc runtime apply)
    (vhc runtime data) (vhc runtime ffi) (vhc runtime primops-int)
    (vhc runtime primops-narrow) (vhc runtime primops-float)
    (vhc runtime primops-addr) (vhc runtime primops-bytearray)
    (vhc runtime primops-array) (vhc runtime primops-misc) (vhc runtime thread)
    (vhc runtime sched) (vhc runtime async) (vhc runtime control)
    (vhc runtime cont) (vhc runtime mvar) (vhc runtime mutvar) (vhc runtime stm)
    (vhc runtime weak) (vhc runtime stable) (vhc runtime spt) (vhc runtime rtsflags)
    (vhc runtime stats) (vhc runtime rts) (vhc runtime gc) (vhc runtime callback)
    (vhc runtime entry)))

;; library-exports needs the library loaded.
(define (exports-of lib)
  (environment lib)
  (library-exports lib))

(define (sorted syms)
  (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b))) syms))

;; The names in syms more than once.
(define (dups syms)
  (let loop ([xs (sorted syms)] [acc '()])
    (cond
      [(or (null? xs) (null? (cdr xs))) (reverse acc)]
      [(eq? (car xs) (cadr xs)) (loop (cdr xs) (cons (car xs) acc))]
      [else (loop (cdr xs) acc)])))

(define union (apply append (map exports-of parts)))

(check-equal! "the parts export no name twice" '() (dups union))
(check-equal! "umbrella = union of the parts"
              (sorted union) (sorted (exports-of '(vhc runtime))))
(check! "no part is (vhc runtime prims)"
        (not (member '(vhc runtime prims) parts)))
(check-equal! "no export is also a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      (exports-of '(vhc runtime))))

(define files
  (map (lambda (f) (list 'vhc 'runtime
                         (string->symbol (substring f 0 (- (string-length f) 4)))))
       (filter (lambda (f) (ends-with? f ".sls")) (directory-list "vhc/runtime"))))

(check-equal! "the parts are the runtime files but prims and version"
              (sorted (map caddr parts))
              (sorted (filter (lambda (s) (not (memq s '(prims version))))
                              (map caddr files))))
