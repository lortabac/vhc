;;; Data values: constructor record types, tag tables, dataToTag#,
;;; field write-back, and a checked view for show (spec §8.1, §8.2,
;;; docs/runtime.md).
;;;
;;; Representation (§8.1):
;;; - a nullary constructor is its tag, a fixnum (0-based);
;;; - a constructor with fields is a record. Its rtd comes from
;;;   make-con-rtd: nongenerative (the uid from the interface, D102),
;;;   sealed, no parent, anonymous mutable fields, no tag field;
;;; - lists are pairs and '(). (:) and [] never get an rtd.
;;;
;;; Only make-con-rtd makes these rtds. Chez interns an rtd by uid and
;;; raises if a second one with the same uid has another layout (field
;;; count, mutability, names...). One maker, one layout, no clash.
;;;
;;; Tags: 0-based (Core TAG - 1). register-tag-table! fills one
;;; runtime-wide table rtd -> tag. data->tag reads it. dataToTag#,
;;; dataToTagSmall# and dataToTagLarge# are all data->tag. tagToEnum#
;;; has no export: it is the identity, lowering drops it.
;;;
;;; Write-back (§8.2): force-field! reads a field, and if it holds a
;;; thunk, forces it and stores the value in the field. That is a
;;; plain store after force-thunk returned, outside the D109 windows.
;;; An interrupt between the return and the store leaves an evaluated
;;; thunk in the field: still fine. force-car!/force-cdr! do the same
;;; on pairs. Codegen writes the same pattern out inline on the record
;;; type's own accessors (docs/runtime.md); these are for the runtime
;;; (show, tests, the REPL).
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; checker-only STYLE rules, and does:
;;; - a top-level mutable hashtable (the tag registry): one per process
;;;   by nature, like Chez's own uid registry. M12 needs a lock on it;
;;; - set-car!/set-cdr! on pairs (lists are pairs, §8.1);
;;; - a field that holds a thunk or a value;
;;; - guard in make-con-rtd, only to give Chez's "incompatible record
;;;   type" error a clearer message.
(library (vhc runtime data)
  (export ;; Record types
          make-con-rtd
          ;; Tags
          register-tag-table! data->tag
          ;; Write-back
          force-field! force-car! force-cdr!
          ;; For show
          value->number)
  (import (chezscheme) (vhc runtime prims) (vhc runtime thunk))

  ;;; Record types

  ;; Is n a fixnum >= 0?
  (define (index? n) (and (fixnum? n) (>= n 0)))

  ;; The rtd of a constructor with nfields fields. uid is the string
  ;; from the interface, name a symbol for printing. The same uid gives
  ;; the same (eq?) rtd, also across loads; name is ignored after the
  ;; first call. The same uid with another field count is an error.
  (define (make-con-rtd uid name nfields)
    (unless (and (string? uid) (> (string-length uid) 0))
      (error 'make-con-rtd "uid is not a non-empty string" uid))
    (unless (symbol? name)
      (error 'make-con-rtd "name is not a symbol" name))
    (unless (index? nfields)
      (error 'make-con-rtd "nfields is not a fixnum >= 0" nfields))
    ;; The arguments are fine, so Chez's only assertion violation here
    ;; is "incompatible record type": the uid has another layout.
    ;; Chez's own text says what differs: keep it.
    (guard (e [(assertion-violation? e)
               (error 'make-con-rtd "record type exists with another layout"
                      uid nfields (condition-text e))])
      ;; All fields mutable: the mask has nfields bits set.
      (make-record-type-descriptor
       name #f (string->symbol uid) #t #f
       (cons nfields (- (expt 2 nfields) 1)))))

  ;; The text of condition c, as Chez prints it.
  (define (condition-text c)
    (call-with-string-output-port (lambda (p) (display-condition c p))))

  ;;; Tags

  ;; rtd -> 0-based tag. Strong: nongenerative rtds are never
  ;; collected anyway. A reload overwrites an entry. No interrupt
  ;; window: codegen registers tables only in module bodies, which all
  ;; run before main (Note [RTS state windows] in (vhc runtime rts)).
  (define tags (make-eq-hashtable))

  ;; Registers the tags of one data type. name is a symbol for errors
  ;; (the type's mangled name). entries is a list of (key . tag), the
  ;; tags exactly 0...n-1 for n entries, in any order. key is the tag
  ;; itself (a nullary constructor: nothing stored) or the
  ;; constructor's rtd. All checks run before any store, so a bad table
  ;; registers nothing.
  (define (register-tag-table! name entries)
    (unless (list? entries)
      (error 'register-tag-table! "entries is not a list" name entries))
    (check-entries name (length entries) entries '() '())
    (for-each (lambda (e)
                (when (record-type-descriptor? (car e))
                  (eq-hashtable-set! tags (car e) (cdr e))))
              entries))

  ;; Raises on the first bad entry, with register-tag-table! as the
  ;; who (the name the user sees). Else returns void. n is the number
  ;; of entries: n distinct tags in 0...n-1 are exactly 0...n-1.
  ;; seen-tags and seen-rtds are those so far. memv/memq make it
  ;; quadratic on purpose: types are small and it runs once, at load.
  (define (check-entries name n entries seen-tags seen-rtds)
    (unless (null? entries)
      (let ([e (car entries)])
        (unless (and (pair? e) (index? (cdr e)))
          (error 'register-tag-table! "bad entry" name e))
        (unless (< (cdr e) n)
          (error 'register-tag-table! "tags are not 0...n-1" name (cdr e) n))
        (let ([key (car e)] [tag (cdr e)])
          (when (memv tag seen-tags)
            (error 'register-tag-table! "tag appears twice" name tag))
          (cond
            [(fixnum? key)
             (unless (= key tag)
               (error 'register-tag-table! "nullary key is not its tag"
                      name key tag))
             (check-entries name n (cdr entries) (cons tag seen-tags) seen-rtds)]
            [(and (record-type-descriptor? key)
                  (record-type-sealed? key)
                  (not (record-type-parent key)))
             (when (memq key seen-rtds)
               (error 'register-tag-table! "rtd appears twice" name key))
             (check-entries name n (cdr entries) (cons tag seen-tags)
                            (cons key seen-rtds))]
            [else
             (error 'register-tag-table! "key is not a tag or a constructor rtd"
                    name key)])))))

  ;; Is rtd a constructor's? Its uid is RTD%HASH (Note [Record uids]
  ;; in (vhc backend iface)), so it has a %. The runtime's own record
  ;; types have vhc:NAME uids, with no %. The uid is the one test that
  ;; works on an rtd from a compiled module: the .so holds the rtd as
  ;; a fasl constant, and that process never calls make-con-rtd.
  (define (con-rtd? rtd)
    (and (not (record-type-generative? rtd))
         (has-percent? (symbol->string (record-type-uid rtd)))))

  ;; Does str have a %?
  (define (has-percent? str)
    (let loop ([i 0])
      (cond
        [(= i (string-length str)) #f]
        [(char=? (string-ref str i) #\%) #t]
        [else (loop (+ i 1))])))

  ;; The 0-based tag of x, forced first (GHC forces too). A fixnum is
  ;; its own tag, '() is 0, a pair 1, a record the registered tag.
  ;; Anything else is a box's payload (Double, a big Integer, a
  ;; ThreadId, ...): 0, as GHC gives for a one-constructor type. A
  ;; box whose payload is a fixnum (Int, Char) gives the fixnum, but
  ;; only PrimopWrappers' dataToTag# wrappers can pass one.
  ;; Internal errors: a constructor record (con-rtd?) with no tag table, and a
  ;; procedure (a function is never a box payload).
  (define (data->tag x)
    (let ([v (whnf x)])
      (cond
        [(fixnum? v) v]
        [(null? v) 0]
        [(pair? v) 1]
        [(record? v)
         (let* ([rtd (record-rtd v)]
                [tag (eq-hashtable-ref tags rtd #f)])
           (cond
             [tag tag]
             [(con-rtd? rtd)
              (error 'data->tag "constructor record with no tag table"
                     (record-type-name rtd))]
             [else 0]))]
        [(procedure? v) (error 'data->tag "not a constructor value" v)]
        [else 0])))

  ;;; Write-back

  ;; Field i of record r, in WHNF. If it held a thunk, the value is
  ;; stored back in the field. A non-thunk is never stored again (no
  ;; write barrier). If the force raises, nothing is stored.
  (define (force-field! r i)
    (let ([x (record-ref/unchecked r i)])
      (if (thunk? x)
          (let ([v (force-thunk x)])
            (record-set!/unchecked r i v)
            v)
          x)))

  ;; The car of pair p, in WHNF, written back like force-field!.
  (define (force-car! p)
    (let ([x (car p)])
      (if (thunk? x)
          (let ([v (force-thunk x)])
            (set-car! p v)
            v)
          x)))

  ;; The cdr of pair p, in WHNF, written back like force-field!.
  (define (force-cdr! p)
    (let ([x (cdr p)])
      (if (thunk? x)
          (let ([v (force-thunk x)])
            (set-cdr! p v)
            v)
          x)))

  ;;; For show

  ;; x, if it is a number, else an error. vhc-run's printer is checked
  ;; code and sees a value as any: its type says x is a number (a box
  ;; or an unlifted field), and this makes sure.
  (define (value->number x)
    (if (number? x)
        x
        (error 'value->number "not a number" x))))
