;;; Small helpers that many checker libraries use. No checker imports
;;; here, so anyone can import it.
(library (checker util)
  (export syn-symbol syn-items symbol-join name-prefix error-diag append-lists
          map-in-order)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (prefix (ychr ground-types syn) syn:)
          (prefix (ychr ground-types check_diag) diag:))

  ;; The symbol of s, or none.
  (define (syn-symbol s)
    (match (syn:syn-form s)
      [(syn:s_symbol name) (some name)]
      [else none]))

  ;; The items of s when it is a proper list, or none.
  (define (syn-items s)
    (match (syn:syn-form s)
      [(syn:s_list items) (some items)]
      [else none]))

  ;; The symbol of sym's name followed by str.
  (define (symbol-join sym str)
    (string->symbol (string-append (symbol->string sym) str)))

  ;; name without suffix at its end, as a string: (name-prefix 'core:app
  ;; 'app) is "core:". Raises when name doesn't end with suffix.
  (define (name-prefix name suffix)
    (let* ([s (symbol->string name)]
           [x (symbol->string suffix)]
           [n (- (string-length s) (string-length x))])
      (if (and (>= n 0) (string=? (substring s n (string-length s)) x))
          (substring s 0 n)
          (error 'name-prefix "name does not end with its suffix" name suffix))))

  ;; An error diag with no notes.
  (define (error-diag loc code message)
    (diag:make-diag diag:error loc code message '()))

  ;; The lists of xss, one after the other.
  (define (append-lists xss)
    (fold-right append '() xss))

  ;; Like map with one list, but calls f from left to right. For an f
  ;; that reads files or raises: the first error is the first in order.
  (define (map-in-order f xs)
    (reverse (fold-left (lambda (acc x) (cons (f x) acc)) '() xs))))
