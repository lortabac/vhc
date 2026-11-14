;;; Small helpers that many checker libraries use. No checker imports
;;; here, so anyone can import it.
(library (checker util)
  (export syn-symbol syn-items symbol-join error-diag append-lists)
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

  ;; An error diag with no notes.
  (define (error-diag loc code message)
    (diag:make-diag diag:error loc code message '()))

  ;; The lists of xss, one after the other.
  (define (append-lists xss)
    (fold-right append '() xss)))
