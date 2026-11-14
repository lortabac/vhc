;;; The library header: name, exports and import sets, from the syn of
;;; a whole library form. Names are not resolved here.
(library (checker header)
  (export parse-header checked-imports)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (prefix (ychr ground-types sx) sx:)
          (prefix (ychr ground-types syn) syn:)
          (prefix (ychr ground-types scope) scope:)
          (prefix (ychr ground-types check_diag) diag:))

  #| Note [Header diags]

  A header can have many problems, and we report each one, so the
  author fixes them in one go. But one bad import spec gives one diag
  only: the first problem in it. The diags go to a sink, and a parser
  that hits a problem reports it and returns none. Its callers then
  return none too, without a diag of their own. Every function that
  reports to the sink ends in !.

  The head symbols (library, export, import, only, for, ...) are
  compared by name: there is no scope yet.
  |#

  #| Note [Libraries checked code can import]

  Spec §2.3, D131, D132. parse-header only checks the grammar, so it
  also reads the headers of trusted libraries: (vhc match) imports
  (ychr var). checked-imports adds the rules for checked code. Of the
  (ychr ...) libraries, only these are allowed:

  - (ychr ground-types X), as (prefix (ychr ground-types X) p) only,
    maybe under a top-level for. match needs p:C? next to p:C, so no
    only, except or rename on it, and no prefix of a prefix: a name
    would get two prefixes and match would not find it.
  - (ychr runtime) and (ychr generated X), in any import set.

  (ychr types X) is not built in M0. Everything else under (ychr), and
  (scheme), is not for checked code.
  |#

  ;; Where the diags go. See Note [Header diags].
  (define-record-type sink
    (fields (mutable diags))
    (sealed #t))

  ;; Parses the header of s, the syn of a whole library form read from
  ;; path. Returns the header, or none, and the diags in source order.
  ;; It is none when the form or its name is bad. Else the header leaves
  ;; out the bad exports and imports, and there is one diag for each.
  ;; Grammar only: see checked-imports.
  (define (parse-header path s)
    (let* ([sink (make-sink '())]
           [h (parse-library! sink path s)])
      (values h (reverse (sink-diags sink)))))

  ;;; Diags

  ;; An error diag with no notes.
  (define (error-diag loc code message)
    (diag:make-diag diag:error loc code message '()))

  (define (report! sink d)
    (sink-diags-set! sink (cons d (sink-diags sink))))

  ;; Reports an error. Returns none, for the parser that hit it.
  (define (bad! sink loc code message)
    (report! sink (error-diag loc code message))
    none)

  ;;; syn helpers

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

  ;; The head symbol of items, or none.
  (define (head-symbol items)
    (match items
      [() none]
      [(cons x _) (syn-symbol x)]))

  ;; The items after the head of s, when s is a list headed by the
  ;; symbol sym. Else none.
  (define (clause-args s sym)
    (let ([items (syn-items s)])
      (cond
        [(not items) none]
        [else
         (let ([head (head-symbol items)])
           (if (and head (eq? head sym))
               (some (cdr items))
               none))])))

  ;;; The library form

  (define not-a-library-message
    "expected (library NAME (export NAME ...) (import IMPORT ...) BODY ...)")

  ;; The header of s, or none. See parse-header.
  (define (parse-library! sink path s)
    (let ([items (syn-items s)]
          [loc (syn:syn-loc s)])
      (cond
        [(not items) (bad! sink loc diag:bad_library not-a-library-message)]
        [else
         (match items
           [(cons head (cons name-s (cons exports-s (cons imports-s body))))
            (let ([head-sym (syn-symbol head)]
                  [export-args (clause-args exports-s 'export)]
                  [import-args (clause-args imports-s 'import)])
              (cond
                [(not (and head-sym (eq? head-sym 'library)))
                 (bad! sink loc diag:bad_library not-a-library-message)]
                [(not export-args)
                 (bad! sink (syn:syn-loc exports-s) diag:bad_library
                       "expected (export NAME ...)")]
                [(not import-args)
                 (bad! sink (syn:syn-loc imports-s) diag:bad_library
                       "expected (import IMPORT ...)")]
                [else
                 (let* ([name (parse-name! sink diag:bad_library name-s)]
                        [exports (parse-exports! sink export-args)]
                        [imports (parse-imports! sink import-args)])
                   (if name
                       (some (scope:make-header path
                                                (sx:make-at (syn:syn-loc name-s) name)
                                                exports imports body))
                       none))]))]
           [else (bad! sink loc diag:bad_library not-a-library-message)])])))

  (define bad-name-message "a library name is a list of symbols")

  ;; The library name in s: one or more symbols, no version. Or none,
  ;; with a diag of code. Used for the library's own name and for
  ;; library references in imports.
  (define (parse-name! sink code s)
    (let ([items (syn-items s)]
          [loc (syn:syn-loc s)])
      (cond
        [(or (not items) (null? items)) (bad! sink loc code bad-name-message)]
        [else
         (let* ([rev (reverse items)]
                [last-item (car rev)]
                [names (symbols-of items)])
           (cond
             [names names]
             ;; (a b VERSION): symbols, then a list.
             [(and (some? (syn-items last-item))
                   (pair? (cdr rev))
                   (some? (symbols-of (cdr rev))))
              (bad! sink (syn:syn-loc last-item) code
                    "library versions are not supported")]
             [else (bad! sink loc code bad-name-message)]))])))

  ;; The symbols of items, or none if one is something else.
  (define (symbols-of items)
    (match items
      [() (some '())]
      [(cons x rest)
       (let ([sym (syn-symbol x)]
             [more (symbols-of rest)])
         (if (and sym more) (some (cons sym more)) none))]))

  ;;; Exports

  ;; The exported names, in order. A bad or repeated one gets a diag and
  ;; is left out.
  (define (parse-exports! sink items)
    (let ([seen (make-eq-hashtable)])
      (let loop ([items items] [acc '()])
        (match items
          [() (reverse acc)]
          [(cons x rest)
           (let ([sym (syn-symbol x)]
                 [loc (syn:syn-loc x)])
             (cond
               [(not sym)
                (report! sink (export-problem x))
                (loop rest acc)]
               [else
                (let ([first-loc (hashtable-lookup seen sym)])
                  (cond
                    [first-loc
                     (report! sink (diag:make-diag
                                    diag:error loc diag:bad_export
                                    (format "~s is exported twice" sym)
                                    (list (diag:make-note first-loc
                                                          "first exported here"))))
                     (loop rest acc)]
                    [else
                     (hashtable-set! seen sym loc)
                     (loop rest (cons (sx:make-at loc sym) acc))]))]))]))))

  ;; The diag for x, an export that is not a name.
  (define (export-problem x)
    (let* ([items (syn-items x)]
           [head (if items (head-symbol items) none)])
      (error-diag (syn:syn-loc x) diag:bad_export
                  (if (and head (eq? head 'rename))
                      "rename in export is not supported in M0"
                      "an export must be a name"))))

  ;;; Imports

  ;; The import specs that parse, in order. Each bad one gets one diag.
  (define (parse-imports! sink items)
    (let loop ([items items] [acc '()])
      (match items
        [() (reverse acc)]
        [(cons x rest)
         (let ([set (parse-spec! sink x)])
           (loop rest (if set (cons set acc) acc)))])))

  ;; One import spec: an import set, maybe under for. for is dropped,
  ;; but the set keeps the loc of the whole spec. Or none.
  (define (parse-spec! sink s)
    (let ([for-args (clause-args s 'for)]
          [loc (syn:syn-loc s)])
      (cond
        [for-args
         (match for-args
           [() (bad! sink loc diag:bad_import (set-usage 'for))]
           [(cons set-s levels)
            (let ([set (parse-set! sink set-s)])
              (cond
                [(not set) none]
                [(not (check-levels! sink levels)) none]
                [else (some (sx:make-at loc (sx:at-node set)))]))])]
        [else (parse-set! sink s)])))

  ;; Are levels all run, expand or (meta N)? Reports the first bad one.
  (define (check-levels! sink levels)
    (match levels
      [() #t]
      [(cons x rest)
       (cond
         [(level? x) (check-levels! sink rest)]
         [else
          (report! sink (error-diag (syn:syn-loc x) diag:bad_import
                                    "an import level is run, expand or (meta N)"))
          #f])]))

  ;; Is x run, expand or (meta N), N an exact integer?
  (define (level? x)
    (let ([sym (syn-symbol x)]
          [meta-args (clause-args x 'meta)])
      (cond
        [sym (or (eq? sym 'run) (eq? sym 'expand))]
        [meta-args
         (match meta-args
           [(cons n ()) (exact-integer-syn? n)]
           [else #f])]
        [else #f])))

  ;; Is s an exact integer?
  (define (exact-integer-syn? s)
    (match (syn:syn-form s)
      [(syn:s_number value) (and (integer? value) (exact? value))]
      [else #f]))

  ;; The usage line of an import form, by its head.
  (define (set-usage head)
    (case head
      [(only) "expected (only IMPORT-SET NAME ...)"]
      [(except) "expected (except IMPORT-SET NAME ...)"]
      [(prefix) "expected (prefix IMPORT-SET PREFIX)"]
      [(rename) "expected (rename IMPORT-SET (FROM TO) ...)"]
      [(for) "expected (for IMPORT-SET LEVEL ...)"]
      [else bad-name-message]))

  ;; The message for s, an import set that is not a proper list.
  (define (not-a-list-message s)
    (match (syn:syn-form s)
      [(syn:s_dotted items _)
       (let ([head (head-symbol items)])
         (if head (set-usage head) bad-name-message))]
      [else "an import is a library name in parens, or an import form"]))

  ;; An import set, or none.
  (define (parse-set! sink s)
    (let ([items (syn-items s)]
          [loc (syn:syn-loc s)])
      (cond
        [(not items) (bad! sink loc diag:bad_import (not-a-list-message s))]
        [else
         (let ([head (head-symbol items)]
               [args (cdr-or-empty items)])
           (cond
             [(not head) (parse-reference! sink s)]
             [else
              (case head
                [(only) (parse-only! sink loc args)]
                [(except) (parse-except! sink loc args)]
                [(prefix) (parse-prefix! sink loc args)]
                [(rename) (parse-rename! sink loc args)]
                [(for)
                 (bad! sink loc diag:bad_import
                       "for is only allowed at the top of an import")]
                [(library)
                 (bad! sink loc diag:bad_import
                       "(library ...) in an import is not supported")]
                [(add-prefix drop-prefix alias)
                 (bad! sink loc diag:bad_import
                       (format "~s is a Chez-only import form" head))]
                [else (parse-reference! sink s)])]))])))

  ;; items without the head, or () when there is none.
  (define (cdr-or-empty items)
    (match items
      [() '()]
      [(cons _ rest) rest]))

  ;; A library reference: (a b ...).
  (define (parse-reference! sink s)
    (let ([name (parse-name! sink diag:bad_import s)])
      (if name
          (some (sx:make-at (syn:syn-loc s) (sx:make-i_library name)))
          none)))

  ;; (only SET NAME ...), from loc and the args after only.
  (define (parse-only! sink loc args)
    (match args
      [() (bad! sink loc diag:bad_import (set-usage 'only))]
      [(cons set-s names-s)
       (let ([set (parse-set! sink set-s)])
         (cond
           [(not set) none]
           [else
            (let ([names (parse-names! sink names-s)])
              (if names
                  (some (sx:make-at loc (sx:make-i_only set names)))
                  none))]))]))

  ;; (except SET NAME ...). Same as only.
  (define (parse-except! sink loc args)
    (match args
      [() (bad! sink loc diag:bad_import (set-usage 'except))]
      [(cons set-s names-s)
       (let ([set (parse-set! sink set-s)])
         (cond
           [(not set) none]
           [else
            (let ([names (parse-names! sink names-s)])
              (if names
                  (some (sx:make-at loc (sx:make-i_except set names)))
                  none))]))]))

  ;; The names of only or except. A repeated name is kept once.
  (define (parse-names! sink items)
    (let ([seen (make-eq-hashtable)])
      (let loop ([items items] [acc '()])
        (match items
          [() (some (reverse acc))]
          [(cons x rest)
           (let ([sym (syn-symbol x)])
             (cond
               [(not sym) (bad! sink (syn:syn-loc x) diag:bad_import "expected a name")]
               [(hashtable-contains? seen sym) (loop rest acc)]
               [else
                (hashtable-set! seen sym #t)
                (loop rest (cons (sx:make-at (syn:syn-loc x) sym) acc))]))]))))

  ;; (prefix SET PREFIX).
  (define (parse-prefix! sink loc args)
    (match args
      [(cons set-s (cons prefix-s ()))
       (let ([set (parse-set! sink set-s)])
         (cond
           [(not set) none]
           [else
            (let ([p (syn-symbol prefix-s)])
              (if p
                  (some (sx:make-at loc (sx:make-i_prefix set p)))
                  (bad! sink (syn:syn-loc prefix-s) diag:bad_import
                        (set-usage 'prefix))))]))]
      [else (bad! sink loc diag:bad_import (set-usage 'prefix))]))

  ;; (rename SET (FROM TO) ...). A FROM may come only once.
  (define (parse-rename! sink loc args)
    (match args
      [() (bad! sink loc diag:bad_import (set-usage 'rename))]
      [(cons set-s pairs-s)
       (let ([set (parse-set! sink set-s)])
         (cond
           [(not set) none]
           [else
            (let ([renames (parse-renamings! sink pairs-s)])
              (if renames
                  (some (sx:make-at loc (sx:make-i_rename set renames)))
                  none))]))]))

  ;; The (FROM TO) pairs of a rename, or none.
  (define (parse-renamings! sink items)
    (let ([seen (make-eq-hashtable)])
      (let loop ([items items] [acc '()])
        (match items
          [() (some (reverse acc))]
          [(cons x rest)
           (let ([r (parse-renaming x)]
                 [loc (syn:syn-loc x)])
             (cond
               [(not r) (bad! sink loc diag:bad_import "expected (FROM TO)")]
               [(hashtable-contains? seen (sx:renaming-from r))
                (bad! sink loc diag:bad_import
                      (format "~s is renamed twice" (sx:renaming-from r)))]
               [else
                (hashtable-set! seen (sx:renaming-from r) #t)
                (loop rest (cons (sx:make-at loc r) acc))]))]))))

  ;; (FROM TO) as a renaming, or none.
  (define (parse-renaming x)
    (let ([items (syn-items x)])
      (cond
        [(not items) none]
        [else
         (match items
           [(cons from-s (cons to-s ()))
            (let ([from (syn-symbol from-s)]
                  [to (syn-symbol to-s)])
              (if (and from to) (some (sx:make-renaming from to)) none))]
           [else none])])))

  ;;; Which libraries checked code can import

  ;; The imports of h that checked code may have, and one bad_import
  ;; diag for each other one. Call it only for a library that is
  ;; checked. See Note [Libraries checked code can import].
  (define (checked-imports h)
    (let loop ([specs (scope:header-imports h)] [ok '()] [diags '()])
      (match specs
        [() (values (reverse ok) (reverse diags))]
        [(cons spec rest)
         (let ([d (spec-problem spec)])
           (if d
               (loop rest ok (cons d diags))
               (loop rest (cons spec ok) diags)))])))

  ;; The diag for the first library in spec that is not allowed there,
  ;; or none.
  (define (spec-problem spec)
    (match (sx:at-node spec)
      [(sx:i_prefix inner _)
       (match (sx:at-node inner)
         [(sx:i_library name) (if (ground-name? name) none (set-problem spec))]
         [else (set-problem spec)])]
      [else (set-problem spec)]))

  ;; The same, for a library anywhere in set.
  (define (set-problem set)
    (match (sx:at-node set)
      [(sx:i_library name)
       (let ([message (name-problem name)])
         (if message
             (some (error-diag (sx:at-loc set) diag:bad_import message))
             none))]
      [(sx:i_only inner _) (set-problem inner)]
      [(sx:i_except inner _) (set-problem inner)]
      [(sx:i_prefix inner _) (set-problem inner)]
      [(sx:i_rename inner _) (set-problem inner)]))

  ;; Why name can't be imported here, or none. Not called for the one
  ;; allowed place of a ground-types library.
  (define (name-problem name)
    (cond
      [(ground-name? name)
       (some (format "~s must be imported as (prefix ~s p:): match needs p:C? next to p:C"
                     name name))]
      [(ychr-name? name 'types)
       (some (format "~s is not built in M0: use (ychr ground-types ~s)"
                     name (caddr name)))]
      [(or (ychr-name? name 'generated) (equal? name '(ychr runtime))) none]
      [(or (eq? (car name) 'ychr) (equal? name '(scheme)))
       (some (format "~s is not available to checked code" name))]
      [else none]))

  ;; Is name (ychr ground-types X)?
  (define (ground-name? name)
    (ychr-name? name 'ground-types))

  ;; Is name (ychr kind X)?
  (define (ychr-name? name kind)
    (and (= (length name) 3)
         (eq? (car name) 'ychr)
         (eq? (cadr name) kind))))
