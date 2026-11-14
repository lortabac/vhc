;;; The syntax keywords that (chezscheme) and the trusted libraries
;;; export.
(library (checker keywords)
  (export chez-keywords runtime-keywords)
  (import (chezscheme))

  ;; Every syntax keyword (chezscheme) exports, sorted. Chez can't tell
  ;; us which exports are keywords without eval, so the list is data.
  ;; tests/unit/ast.ss recomputes it, so a Chez upgrade that changes it
  ;; fails there. (rnrs ...) adds only r6rs:case and r6rs:syntax-rules,
  ;; which are in (chezscheme) too.
  (define chez-keywords
    '($primitive $system &assertion &condition &continuation &error &format &i/o
      &i/o-decoding &i/o-encoding &i/o-file-already-exists &i/o-file-does-not-exist
      &i/o-file-is-read-only &i/o-file-protection &i/o-filename &i/o-invalid-position
      &i/o-port &i/o-read &i/o-write &implementation-restriction &irritants &lexical
      &message &no-infinities &no-nans &non-continuable &serious &source &syntax
      &undefined &violation &warning &who ... => _ add-prefix alias and
      annotation-options assert begin buffer-mode case case-lambda cond constructor
      critical-section datum define define-condition-type define-enumeration
      define-ftype define-property define-record define-record-type define-structure
      define-syntax define-values delay do drop-prefix else endianness eol-style
      error-handling-mode eval-when except exclusive-cond export expression-editor
      extend-syntax fasl-strip-options fields file-options fluid-let fluid-let-syntax
      foreign-callable foreign-procedure ftype-&ref ftype-any-ref ftype-any-set!
      ftype-guardian ftype-init-lock! ftype-lock! ftype-locked-decr!
      ftype-locked-incr! ftype-pointer? ftype-ref ftype-scheme-object-pointer?
      ftype-set! ftype-sizeof ftype-spin-lock! ftype-unlock! guard identifier-syntax
      ieee if immutable implicit-exports import import-only include indirect-export
      lambda let let* let*-values let-syntax let-values letrec letrec* letrec-syntax
      library library-requirements-options make-ftype-pointer
      make-ftype-scheme-object-pointer meta meta-cond module mutable nongenerative
      only opaque or parameterize parent parent-rtd pariah predicate prefix profile
      protocol quasiquote quasisyntax quote quote-syntax r5rs r5rs-syntax r6rs:case
      r6rs:syntax-rules rec record-case record-constructor-descriptor
      record-type-descriptor rename scheme sealed set! syntax syntax-case syntax-rules
      time top-level-program trace trace-case-lambda trace-define trace-define-syntax
      trace-do trace-lambda trace-let type-descriptor unless unquote unquote-splicing
      unsyntax unsyntax-splicing untrace when with-continuation-mark with-implicit
      with-interrupts-disabled with-mutex with-syntax))

  ;; The syntax keywords (ychr runtime) exports. (ychr generated X)
  ;; exports none. tests/unit/ast.ss checks both, as for chez-keywords.
  (define runtime-keywords
    '(compound1 compound2 compound3 compound4 compound5 compound6 compound7
      compound8)))
