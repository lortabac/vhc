;;; Types of Chez primitives, from (chezscheme). (rnrs ...) names that
;;; differ from Chez's are r6rs:X. Format: Note [Signature tables] in
;;; (checker sigs). The choices come from spec §2.3 and D138.
(signatures (chezscheme)
  ;; Typed by rules of the checker (the special-kinds of (checker sigs)).
  (special not values apply error format printf raise)
  ;; Lists. cons, car, cdr and friends are on lists only (pairs are
  ;; (vhc std)'s pair, fst, snd).
  (cons (a (list a)) -> (list a))
  (car ((list a)) -> a)
  (cdr ((list a)) -> (list a))
  (caar ((list (list a))) -> a)
  (cdar ((list (list a))) -> (list a))
  (cadr ((list a)) -> a)
  (cddr ((list a)) -> (list a))
  (caddr ((list a)) -> a)
  (cdddr ((list a)) -> (list a))
  (cadddr ((list a)) -> a)
  (cddddr ((list a)) -> (list a))
  (list (a *) -> (list a))
  (length ((list a)) -> number)
  (append ((list a) *) -> (list a))            ; last arg a list too: no improper results
  (reverse ((list a)) -> (list a))
  (list-copy ((list a)) -> (list a))
  (list-head ((list a) number) -> (list a))
  (list-tail ((list a) number) -> (list a))
  (list-ref ((list a) number) -> a)
  (null? ((list a)) -> bool)                   ; is it empty
  (pair? ((list a)) -> bool)                   ; is it non-empty
  (iota (number) -> (list number))
  (make-list (number a) -> (list a))
  (map ((fun (a) b) (list a)) -> (list b)
       ((fun (a b) c) (list a) (list b)) -> (list c)
       ((fun (a b c) d) (list a) (list b) (list c)) -> (list d))
  (for-each ((fun (a) b) (list a)) -> void
            ((fun (a b) c) (list a) (list b)) -> void
            ((fun (a b c) d) (list a) (list b) (list c)) -> void)
  (fold-left ((fun (a b) a) a (list b)) -> a
             ((fun (a b c) a) a (list b) (list c)) -> a)
  (fold-right ((fun (b a) a) a (list b)) -> a
              ((fun (b c a) a) a (list b) (list c)) -> a)
  (filter ((fun (a) bool) (list a)) -> (list a))
  (remp ((fun (a) bool) (list a)) -> (list a))
  (partition ((fun (a) bool) (list a)) -> (values (list a) (list a)))
  (find ((fun (a) bool) (list a)) -> (opt a))
  (exists ((fun (a) bool) (list a)) -> bool
          ((fun (a b) bool) (list a) (list b)) -> bool)
  (for-all ((fun (a) bool) (list a)) -> bool
           ((fun (a b) bool) (list a) (list b)) -> bool)
  (memq (a (list a)) -> (opt (list a)))
  (memv (a (list a)) -> (opt (list a)))
  (member (a (list a)) -> (opt (list a)))
  (memp ((fun (a) bool) (list a)) -> (opt (list a)))
  (remq (a (list a)) -> (list a))
  (remv (a (list a)) -> (list a))
  (remove (a (list a)) -> (list a))
  (assq (a (list (pair a b))) -> (opt (pair a b)))   ; an alist is list(pair) (D127 a)
  (assv (a (list (pair a b))) -> (opt (pair a b)))
  (assoc (a (list (pair a b))) -> (opt (pair a b)))
  (assp ((fun (a) bool) (list (pair a b))) -> (opt (pair a b)))
  (list-sort ((fun (a a) bool) (list a)) -> (list a))
  (sort ((fun (a a) bool) (list a)) -> (list a))   ; predicate first, as list-sort

  ;; Numbers. One type, number.
  (+ (number *) -> number)
  (* (number *) -> number)
  (- (number number *) -> number)
  (/ (number number *) -> number)
  (= (number number number *) -> bool)         ; 2+ args: Chez takes 1, always #t
  (< (number number number *) -> bool)
  (<= (number number number *) -> bool)
  (> (number number number *) -> bool)
  (>= (number number number *) -> bool)
  (max (number number *) -> number)
  (min (number number *) -> number)
  (abs (number) -> number)
  (quotient (number number) -> number)
  (remainder (number number) -> number)
  (modulo (number number) -> number)
  (div (number number) -> number)
  (mod (number number) -> number)
  (div-and-mod (number number) -> (values number number))
  (div0 (number number) -> number)
  (mod0 (number number) -> number)
  (gcd (number *) -> number)
  (lcm (number *) -> number)
  (floor (number) -> number)
  (ceiling (number) -> number)
  (round (number) -> number)
  (truncate (number) -> number)
  (exact (number) -> number)
  (inexact (number) -> number)
  (exact->inexact (number) -> number)
  (inexact->exact (number) -> number)
  (sqrt (number) -> number)
  (exp (number) -> number)
  (log (number) -> number
       (number number) -> number)
  (expt (number number) -> number)
  (add1 (number) -> number)
  (sub1 (number) -> number)
  (zero? (number) -> bool)
  (positive? (number) -> bool)
  (negative? (number) -> bool)
  (odd? (number) -> bool)
  (even? (number) -> bool)
  (nonnegative? (number) -> bool)
  (exact? (number) -> bool)
  (inexact? (number) -> bool)
  (integer? (number) -> bool)                  ; a kind of number, not a type test
  (numerator (number) -> number)               ; of an exact rational
  (denominator (number) -> number)             ; > 0; 1 for an integer
  (bitwise-xor (number *) -> number)           ; exact integers; for hash functions
  (bitwise-and (number *) -> number)           ; exact integers; for hash functions
  (integer-length (number) -> number)          ; exact integers
  (number->string (number) -> string
                  (number number) -> string)
  (string->number (string) -> (opt number)     ; #f when not a number
                  (string number) -> (opt number))

  ;; Characters
  (char=? (char char char *) -> bool)
  (char<? (char char char *) -> bool)
  (char<=? (char char char *) -> bool)
  (char>? (char char char *) -> bool)
  (char>=? (char char char *) -> bool)
  (char-ci=? (char char char *) -> bool)
  (char-alphabetic? (char) -> bool)
  (char-numeric? (char) -> bool)
  (char-whitespace? (char) -> bool)
  (char-upper-case? (char) -> bool)
  (char-lower-case? (char) -> bool)
  (char-upcase (char) -> char)
  (char-downcase (char) -> char)
  (char->integer (char) -> number)
  (integer->char (number) -> char)

  ;; Strings
  (string (char *) -> string)
  (string-length (string) -> number)
  (string-ref (string number) -> char)
  (substring (string number number) -> string)
  (string-append (string *) -> string)
  (make-string (number) -> string              ; no fill is fine: it holds chars
               (number char) -> string)
  (string-copy (string) -> string)
  (string->list (string) -> (list char))
  (list->string ((list char)) -> string)
  (string=? (string string string *) -> bool)
  (string<? (string string string *) -> bool)
  (string<=? (string string string *) -> bool)
  (string>? (string string string *) -> bool)
  (string>=? (string string string *) -> bool)
  (string-ci=? (string string string *) -> bool)
  (string-upcase (string) -> string)
  (string-downcase (string) -> string)
  (string-for-each ((fun (char) a) string) -> void)

  ;; Symbols
  (string->symbol (string) -> symbol)
  (symbol->string (symbol) -> string)
  (gensym () -> symbol
          (string) -> symbol)
  (symbol-hash (symbol) -> number)

  ;; Vectors
  (vector (a *) -> (vector a))
  (make-vector (number a) -> (vector a))
  (vector-length ((vector a)) -> number)
  (vector-ref ((vector a) number) -> a)
  (vector-set! ((vector a) number a) -> void)
  (vector->list ((vector a)) -> (list a))
  (list->vector ((list a)) -> (vector a))
  (vector-fill! ((vector a) a) -> void)
  (vector-map ((fun (a) b) (vector a)) -> (vector b))
  (vector-for-each ((fun (a) b) (vector a)) -> void)
  (vector-copy ((vector a)) -> (vector a))

  ;; Bytevectors (Core string literals)
  (bytevector-length (bytevector) -> number)
  (bytevector-u8-ref (bytevector number) -> number)
  (make-bytevector (number number) -> bytevector)
  (bytevector-u64-native-set! (bytevector number number) -> void)
  (u8-list->bytevector ((list number)) -> bytevector)
  (bytevector->u8-list (bytevector) -> (list number))
  (string->utf8 (string) -> bytevector)

  ;; Boxes
  (box (a) -> (box a))
  (unbox ((box a)) -> a)
  (set-box! ((box a) a) -> void)

  ;; Hashtables. A lookup that may miss is (vhc std)'s hashtable-lookup.
  (make-eq-hashtable () -> (hashtable k v)
                     (number) -> (hashtable k v))
  (make-eqv-hashtable () -> (hashtable k v)
                      (number) -> (hashtable k v))
  (make-hashtable ((fun (k) number) (fun (k k) bool)) -> (hashtable k v)
                  ((fun (k) number) (fun (k k) bool) number) -> (hashtable k v))
  (hashtable-set! ((hashtable k v) k v) -> void)
  (hashtable-ref ((hashtable k v) k v) -> v)
  (hashtable-contains? ((hashtable k v) k) -> bool)
  (hashtable-delete! ((hashtable k v) k) -> void)
  (hashtable-update! ((hashtable k v) k (fun (v) v) v) -> void)
  (hashtable-clear! ((hashtable k v)) -> void)
  (hashtable-keys ((hashtable k v)) -> (vector k))
  (hashtable-values ((hashtable k v)) -> (vector v))
  (hashtable-entries ((hashtable k v)) -> (values (vector k) (vector v)))
  (hashtable-copy ((hashtable k v)) -> (hashtable k v)
                  ((hashtable k v) bool) -> (hashtable k v))
  (hashtable-size ((hashtable k v)) -> number)
  (string-hash (string) -> number)
  (equal-hash (a) -> number)

  ;; Equality
  (eq? (a a) -> bool)
  (eqv? (a a) -> bool)
  (equal? (a a) -> bool)

  ;; Ports and output. Textual ports only. Reads that can return the
  ;; EOF object have no type: use the wrappers of (vhc std).
  (display (a) -> void
           (a textual_port) -> void)
  (write (a) -> void
         (a textual_port) -> void)
  (newline () -> void
           (textual_port) -> void)
  (write-char (char) -> void
              (char textual_port) -> void)
  (put-string (textual_port string) -> void
              (textual_port string number) -> void
              (textual_port string number number) -> void)
  (put-char (textual_port char) -> void)
  ;; Chez parameters are values: parameterize works on them.
  (current-input-port : (parameter textual_port))
  (current-output-port : (parameter textual_port))
  (current-error-port : (parameter textual_port))
  (open-string-input-port (string) -> textual_port)
  (open-string-output-port () -> (values textual_port (fun () string)))
  (call-with-string-output-port ((fun (textual_port) a)) -> string)
  (call-with-output-file (string (fun (textual_port) a)) -> a)
  (flush-output-port () -> void
                     (textual_port) -> void)
  (port-position (textual_port) -> number)
  (port-name (textual_port) -> string)         ; Chez: any value; a string for ours
  ;; fasl on a binary port. Open the port with (vhc std)'s wrappers.
  ;; fasl-read gives an untyped value, or the EOF object at the end.
  (fasl-write (a binary_port) -> void)
  (fasl-read (binary_port) -> any)
  ;; Bytes to a binary port. The 2-argument form.
  (put-bytevector (binary_port bytevector) -> void)

  ;; Files and paths
  (file-exists? (string) -> bool
                (string bool) -> bool)
  (file-directory? (string) -> bool
                   (string bool) -> bool)
  (file-regular? (string) -> bool
                 (string bool) -> bool)
  (directory-list (string) -> (list string))
  (delete-file (string) -> bool)               ; #f when it fails
  (rename-file (string string) -> void)        ; replaces the target
  (current-directory : (parameter string))
  (path-extension (string) -> string)
  (path-parent (string) -> string)
  (path-root (string) -> string)
  (path-last (string) -> string)
  (chmod (string number) -> void)
  (getenv (string) -> (opt string))            ; #f when not set

  ;; Conditions. One opaque type, condition; raise takes only those, so
  ;; the predicates take a condition.
  (condition? (condition) -> bool)
  (message-condition? (condition) -> bool)
  (irritants-condition? (condition) -> bool)
  (who-condition? (condition) -> bool)
  (error? (condition) -> bool)
  (violation? (condition) -> bool)
  (assertion-violation? (condition) -> bool)
  (syntax-violation? (condition) -> bool)
  (lexical-violation? (condition) -> bool)
  (warning? (condition) -> bool)
  (serious-condition? (condition) -> bool)
  (i/o-error? (condition) -> bool)
  (i/o-decoding-error? (condition) -> bool)
  (i/o-filename-error? (condition) -> bool)
  (i/o-file-does-not-exist-error? (condition) -> bool)
  (condition-message (condition) -> string)    ; partial: test message-condition? first
  (condition-irritants (condition) -> (list any))   ; mixed types
  (condition-who (condition) -> datum)         ; a symbol, a string or #f
  (i/o-error-port (condition) -> textual_port) ; partial; trusted (D138)
  (i/o-error-filename (condition) -> string)   ; partial
  (display-condition (condition) -> void
                     (condition textual_port) -> void)
  (make-error () -> condition)
  (make-message-condition (string) -> condition)
  (make-irritants-condition ((list a)) -> condition)
  (make-who-condition (symbol) -> condition)   ; a symbol, as error's who (D128 note 8)
  (condition (condition *) -> condition)

  ;; Control
  (void () -> void)
  (exit () -> a                                ; never returns
        (number) -> a)
  (command-line : (parameter (list string)))
  ;; The handler for a raise that nothing caught. Typed as a getter and a
  ;; setter, not a parameter: vhc-run sets it, as a parameterize is
  ;; undone in the runtime's threads (Note [Running] in (vhc backend
  ;; run)). Chez passes any raised value: condition is what typed code
  ;; raises.
  (base-exception-handler () -> (fun (condition) void)
                          ((fun (condition) void)) -> void)
  (make-parameter (a) -> (parameter a))        ; no filter

  ;; Clocks and memory (vhc-check --stats)
  (opaque time)
  (current-time () -> time
                (symbol) -> time)              ; time-monotonic, time-process, ...
  (time-second (time) -> number)
  (time-nanosecond (time) -> number)
  (bytes-allocated () -> number)
  (bytes-deallocated () -> number)

  ;; Source annotations (the checker's reader)
  (annotation-expression (annotation) -> datum)     ; may hold annotations
  (annotation-stripped (annotation) -> datum)
  (annotation-source (annotation) -> source_object)
  (source-object-bfp (source_object) -> number)
  (source-object-efp (source_object) -> number)

  ;; Libraries (the checker's scope)
  (library-exports ((list symbol)) -> (list symbol))
  (library-list () -> (list (list symbol)))
  ;; vhc-link copies the runtime's objects. #f for a built-in library,
  ;; or one loaded from source.
  (library-object-filename ((list symbol)) -> (opt string))
  ;; vhc-backend loads (vhc runtime) with it, to read its exports. One
  ;; library name only; the environment is opaque (no eval).
  (opaque environment)
  (environment ((list symbol)) -> environment)

  ;; Compiling generated code (vhc-backend's driver). compile-to-port
  ;; only writes an object; it runs nothing. The forms are a top-level
  ;; program; the port is a fasl object file.
  (compile-to-port ((list datum) binary_port) -> void)
  ;; Rewrites a fasl file as a vfasl one (D257). The third argument is
  ;; the boot files of a boot header: none for an object.
  (vfasl-convert-file (string string (opt (list string))) -> void)
  (fasl-compressed : (parameter bool))
  (optimize-level : (parameter number))
  (generate-inspector-information : (parameter bool))
  (generate-procedure-source-information : (parameter bool))
  (pretty-print (datum) -> void
                (datum textual_port) -> void)

  ;; Running generated code (vhc-run). load runs an object file in the
  ;; interaction environment; the top-level-X read its variables.
  (load (string) -> void)
  (top-level-bound? (symbol) -> bool)
  (top-level-value (symbol) -> any)

  ;; r6rs:X versions (D132), for an X above. R6RS arg counts; the
  ;; parameters are plain procedures.
  (r6rs:= (number number number *) -> bool)
  (r6rs:< (number number number *) -> bool)
  (r6rs:<= (number number number *) -> bool)
  (r6rs:> (number number number *) -> bool)
  (r6rs:>= (number number number *) -> bool)
  (r6rs:char=? (char char char *) -> bool)
  (r6rs:char<? (char char char *) -> bool)
  (r6rs:char<=? (char char char *) -> bool)
  (r6rs:char>? (char char char *) -> bool)
  (r6rs:char>=? (char char char *) -> bool)
  (r6rs:char-ci=? (char char char *) -> bool)
  (r6rs:string=? (string string string *) -> bool)
  (r6rs:string<? (string string string *) -> bool)
  (r6rs:string<=? (string string string *) -> bool)
  (r6rs:string>? (string string string *) -> bool)
  (r6rs:string>=? (string string string *) -> bool)
  (r6rs:string-ci=? (string string string *) -> bool)
  (r6rs:number->string (number) -> string
                       (number number) -> string)
  (r6rs:string->number (string) -> (opt number)
                       (string number) -> (opt number))
  (r6rs:current-input-port () -> textual_port)
  (r6rs:current-output-port () -> textual_port)
  (r6rs:current-error-port () -> textual_port)
  (r6rs:flush-output-port (textual_port) -> void)
  (r6rs:file-exists? (string) -> bool)
  (r6rs:call-with-output-file (string (fun (textual_port) a)) -> a)
  (r6rs:delete-file (string) -> void)          ; always raises on failure
  (r6rs:exit () -> a
             (number) -> a)
  (r6rs:command-line () -> (list string))
  (r6rs:hashtable-keys ((hashtable k v)) -> (vector k))
  (r6rs:hashtable-entries ((hashtable k v)) -> (values (vector k) (vector v))))

;; Left out on purpose (no type, so a use is "no type for NAME"):
;; set-car! set-cdr! append! reverse! sort! merge! remq! remv! remove!
;;   subst! substq! substv!: they mutate pairs, and quoted lists are
;;   generalized.
;; make-vector, make-list with one arg: no fill, so no type for the
;;   contents.
;; call/cc call-with-current-continuation call/1cc dynamic-wind
;;   r6rs:dynamic-wind: not in the subset.
;; eval r6rs:eval interpret compile: code as data (compile-to-port is
;;   in, above).
;; with-exception-handler raise-continuable: not in the subset (guard).
;; letrec*: a form, not in the subset (use internal defines).
;; get-line get-char lookahead-char read-char peek-char get-string-all
;;   get-u8 get-datum read: return the EOF object; (vhc std) has the
;;   -opt wrappers and get-datum/eof.
;; cons* list*: a rest before the last list; use cons or append.
;; assertion-violation errorf warning warningf syntax-violation
;;   fprintf: like error or printf, they need a rule of their own.
;; make-record-type-descriptor record-constructor record? r6rs:record?:
;;   procedural records, not in the subset.
;; list? string? symbol? number? char? boolean? procedure? vector?
;;   box? hashtable?: a type test on a typed value is always #t or #f;
;;   for data use the datum-* readers of (vhc std).
