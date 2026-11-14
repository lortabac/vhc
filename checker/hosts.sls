;;; Host functions: Scheme code that the checker's CHR code calls with
;;; host:.
;;; The generated program imports this library (--import in the Makefile).
(library (checker hosts)
  (export
    ;; Called from CHR
    vhc_log vhc_symbol_text vhc_int_text
    ;; Settings
    current-log-port)
  (import (chezscheme) (vhc std))

  #| Note [Host function names]

  host:f(X) compiles to a plain call (f X) in the generated library, so:
  - names are snake_case: YCHR names can't have a -;
  - they start with vhc_, so they don't clash with (rnrs),
    (ychr runtime) or the generated code. Chez refuses to load a
    clashing import;
  - a function gets its arguments dereferenced at the top level only.
    One that takes a term must deep-deref it itself;
  - a function doesn't get the session.
  The Makefile imports only the host functions:
  (only (checker hosts) vhc_log ...). The other exports don't reach the
  generated code.
  |#

  ;; Where vhc_log writes. none means nowhere.
  (define current-log-port (make-parameter none))

  ;; Writes "label: value" to current-log-port, if set. Returns value.
  (define (vhc_log label value)
    (let ([port (current-log-port)])
      (when port
        (display (format "~a: ~a\n" label value) port))
      value))

  ;; The name of a symbol. For type names in messages.
  (define (vhc_symbol_text s) (symbol->string s))

  ;; An int as text. For counts in messages and variable names.
  (define (vhc_int_text n) (number->string n)))
