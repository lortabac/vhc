;;; vhc-run's printer: a value as GHC's show prints it, found from its
;;; Core TYPE and the decls of the program's .vcore. See Note [Show].
(library (vhc backend show)
  (export
    ;; Setup
    make-show-env make-show-limits default-show-limits
    ;; Printing
    show-value!)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (only (vhc backend core-iface) decl->tycon decl-name e-occ)
          (only (vhc backend names) top-symbol)
          (only (vhc backend rep) flat-reps rep-width leaf-slots leaf-slot sum-layout
                box-con?)
          (only (vhc backend imports) name-text)
          (vhc backend show-lit)
          (only (vhc runtime) whnf data->tag force-field! force-car! force-cdr!
                value->number)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types iface) iface:))

  #| Note [Show]

  vhc-run prints a NAME as GHC's show would with derived Show
  instances (D219). It has the NAME's Core TYPE and the decls of the
  .vcore (own decls and extdecls: §6.1 makes them closed, so every
  type a value can reach is there), and walks the value and the type
  together.

  Types. A type is read in a scope: the tvs bound so far, each to a
  type and the scope that type was written in, as Note [Reps from
  types] in (vhc backend lower-env). Nothing is rewritten. A con's
  TCB binders stand for its tycon's args, by position. A forall's tv,
  an existential and a tv with no binding are unknown.

  What prints, by the type:
  - a function: <function>. A class (a dictionary): <dictionary>. An
    unknown type, a family, an abstract tycon, an axiom or a missing
    decl: <?>. None of these is forced.
  - a numeric prim (Int#, Word8#, Char#, Double#, ...): derived
    Show's text for an unlifted field: 3#, 3##, 'c'#, -1.5##, no
    parens (Note [Literal text] in (vhc backend show-lit)). Any other
    prim (Addr#, arrays, State#, unboxed tuples), and a field of rep
    zero, tuple or sum: <#>.
  - GHC's own boxes, by name: Int, Word, Char, Double, Float of
    GHC.Internal.Types, Int8 ... Int64 of GHC.Internal.Int, Word8 ...
    Word64 of GHC.Internal.Word. They print as their literal: 3,
    (-3) at precedence 11, 'c', 1.5. Any other box (data N = N Int#)
    prints as derived Show does: N 3#.
  - GHC.Internal.Types.List: [1,2,3]. A list of GHC's Char is a
    string literal, "abc".
  - a tuple con ((,), (,,), ...): (1,'a').
  - any other data or newtype con, as derived Show:
    - a nullary con is its name;
    - a con whose fields all have labels uses record syntax, C {f =
      1, g = 2}, fields at 0, parens when d >= 11;
    - an operator con (":+") with two fields is infix, a :+ b, parens
      when d > 9, both sides at 10. Core has no fixity, so this is
      derived Show for infixl 9. An operator con declared prefix
      prints infix too, and a con declared infix with backticks
      (Int `Bt` Int) prints prefix: Core has no "declared infix" bit
      (M3);
    - else prefix, C a b, parens when d >= 11, args at 11. An
      operator con there gets parens: (:+) a b c.
  Integer and Natural have no rule yet (M3): IS 3#. A field whose type
  is a family app prints <?> (no reduction), so does a top of type
  forall a. a (not forced: GHC would raise).

  Fields. A con's REPARGs are its theta, then its fields: one REPARG
  for a lazy or strict field, and for an unpacked one the REPARGs of
  the con it holds (newtypes looked through), or one (an unboxed sum)
  when the type has more cons. What is left at the front is the
  theta. A record has one slot per leaf that is not zero (leaf-slots
  in (vhc backend rep), codegen's rule). An unpacked field prints as
  the value it holds, read from its leaves: an unpacked Int is 3. An
  unpacked sum is a word tag leaf (the con's TAG), then GHC's slots:
  the con's leaves sit where sum-layout in (vhc backend rep) puts
  them, the rule lowering builds them by.

  The layout is the one in the .vcore. The loader doesn't check it
  against the loaded objects, and force-field! reads unchecked: a
  stale import's layout is undefined behaviour.

  Forcing. Printing forces what it prints, as show does: a data value
  to WHNF before its con is picked (data->tag), a field or list cell
  when it is printed. force-field!, force-car! and force-cdr! write
  the values back, so a later NAME sees them and a shared thunk runs
  once. Markers force nothing: a lazy field of function type stays a
  thunk. A string is written as it is forced, as GHC's showList and
  showLitString do: the opening quote before the spine is forced,
  each char's escape at once, and \& (\1234\&5) once the next char
  is forced. So when a force raises, the text written so far is
  GHC's too; the raise escapes show-value!.

  Limits (show-limits). A list prints list-cap elements at most, then
  ",...]"; a string then has "..." after its closing quote. The whole
  value prints budget values at most (each field, element, marker);
  then "..." and nothing more, closing parens neither. These cut
  infinite and cyclic values.
  |#

  ;;; Setup

  ;; How much of one value to print (Note [Show]): list-cap elements
  ;; of a list, budget values in all.
  (define-record-type show-limits
    (fields list-cap budget)
    (sealed #t))

  ;; 100 elements a list, 10000 values in all.
  (define default-show-limits (make-show-limits 100 10000))

  ;; What printing knows of a program: its decls (info) by symbol.
  (define-record-type env
    (fields decls)
    (sealed #t))

  ;; A decl, its cons sorted by tag and the repr class of each (from
  ;; decl->tycon in (vhc backend core-iface), the .vbi's rule).
  (define-record-type info
    (fields decl cons reprs)
    (sealed #t))

  ;; The env of the decls ds: a program's own decls and those of its
  ;; extdecls.
  (define (make-show-env ds)
    (let ([t (make-eq-hashtable)])
      (for-each (lambda (d) (hashtable-set! t (top-symbol (decl-name d)) (decl->info d)))
                ds)
      (make-env t)))

  (define (decl->info d)
    (let ([t (decl->tycon d)])
      (if t
          (make-info d
                     (list-sort (lambda (a b) (< (core:con-tag a) (core:con-tag b)))
                                (decl-cons d))
                     (map iface:dcon-repr (iface:tycon-cons t)))
          (make-info d '() '()))))

  ;; The info of the tycon name, or none.
  (define (lookup-info env name)
    (match name
      [(core:e _ _ _) (hashtable-lookup (env-decls env) (top-symbol name))]
      [(core:l _ _) none]))

  (define (decl-cons d)
    (match d
      [(core:data _ _ _ cs) cs]
      [(core:newtype _ _ _ con _) (list con)]
      [(core:class _ _ _ _ con _) (list con)]
      [(core:prim _ _ _) '()]
      [(core:family _ _ _) '()]
      [(core:abstract _ _ _) '()]
      [(core:axiom _ _ _ _) '()]))

  (define (decl-tcbs d)
    (match d
      [(core:data _ tcbs _ _) tcbs]
      [(core:newtype _ tcbs _ _ _) tcbs]
      [(core:class _ tcbs _ _ _ _) tcbs]
      [(core:prim _ tcbs _) tcbs]
      [(core:family _ tcbs _) tcbs]
      [(core:abstract _ tcbs _) tcbs]
      [(core:axiom _ _ _ _) '()]))

  ;;; Types

  ;; A type and the scope it is read in. A scope is a list of
  ;; bindings, innermost first.
  (define-record-type clo
    (fields ty scope)
    (sealed #t))

  ;; A tv of a scope: the type it stands for, or none (unknown).
  (define-record-type binding
    (fields name clo)
    (sealed #t))

  ;; A tycon applied to its args (clos).
  (define-record-type tyapp
    (fields name args)
    (sealed #t))

  ;; A data or newtype at its args.
  (define-record-type dtype
    (fields info args)
    (sealed #t))

  (define (bndr-name b)
    (match b
      [(core:id name _ _ _) name]
      [(core:tybndr name _) name]
      [(core:cobndr name _) name]))

  (define (name=? a b)
    (match a
      [(core:l o n)
       (match b
         [(core:l o2 n2) (and (= n n2) (string=? o o2))]
         [(core:e _ _ _) #f])]
      [(core:e u m o)
       (match b
         [(core:e u2 m2 o2) (and (string=? o o2) (string=? m m2) (string=? u u2))]
         [(core:l _ _) #f])]))

  ;; c with tvs looked up, foralls entered and casts dropped. The type
  ;; of the result is none of these, or a tv that stands for nothing.
  (define (head-clo c)
    (let ([s (clo-scope c)])
      (match (clo-ty c)
        [(core:tv name)
         (let ([b (find (lambda (b) (name=? (binding-name b) name)) s)])
           (cond
             [(not b) c]
             [(binding-clo b) => head-clo]
             [else c]))]
        [(core:forall bndr _ body)
         (head-clo (make-clo body (cons (make-binding (bndr-name bndr) none) s)))]
        [(core:tcast t _) (head-clo (make-clo t s))]
        [else c])))

  ;; Is c a function type?
  (define (fun-clo? c)
    (core:arrow? (clo-ty (head-clo c))))

  ;; c as a tycon applied to args, or none (a function, an unknown
  ;; type, a promoted or literal type).
  (define (resolve c)
    (let* ([h (head-clo c)]
           [s (clo-scope h)])
      (match (clo-ty h)
        [(core:tcon name args)
         (some (make-tyapp name (map (lambda (a) (make-clo a s)) args)))]
        [(core:tapp f x)
         (let ([a (resolve (make-clo f s))])
           (if a
               (some (make-tyapp (tyapp-name a)
                                 (append (tyapp-args a) (list (make-clo x s)))))
               none))]
        [else none])))

  ;; The scope of the con c of i's decl at the tycon args: the TCB
  ;; binders stand for the args (a missing one for nothing), the
  ;; existentials for nothing.
  (define (con-scope i c args)
    (append (map (lambda (b) (make-binding (bndr-name b) none)) (core:con-ex c))
            (let loop ([tcbs (decl-tcbs (info-decl i))] [args args])
              (cond
                [(null? tcbs) '()]
                [(null? args)
                 (cons (make-binding (bndr-name (core:tcb-bndr (car tcbs))) none)
                       (loop (cdr tcbs) '()))]
                [else
                 (cons (make-binding (bndr-name (core:tcb-bndr (car tcbs)))
                                     (some (car args)))
                       (loop (cdr tcbs) (cdr args)))]))))

  ;; Is name ghc-internal:GHC.Internal.<m>.<occ>?
  (define (ghc-name? name m occ)
    (match name
      [(core:e u m2 occ2)
       (and (string=? occ occ2) (string=? m m2) (string=? u "ghc-internal"))]
      [(core:l _ _) #f]))

  ;; GHC's boxes that print as their literal, as "module.occ".
  (define ghc-box-names
    '("GHC.Internal.Types.Int" "GHC.Internal.Types.Word" "GHC.Internal.Types.Char"
      "GHC.Internal.Types.Double" "GHC.Internal.Types.Float"
      "GHC.Internal.Int.Int8" "GHC.Internal.Int.Int16" "GHC.Internal.Int.Int32"
      "GHC.Internal.Int.Int64"
      "GHC.Internal.Word.Word8" "GHC.Internal.Word.Word16" "GHC.Internal.Word.Word32"
      "GHC.Internal.Word.Word64"))

  ;; Is i one of GHC's boxes (ghc-box-names), with its box con?
  (define (ghc-box? i)
    (let ([d (info-decl i)]
          [cs (info-cons i)])
      (match (decl-name d)
        [(core:e u m occ)
         (let ([key (string-append m "." occ)])
           (and (string=? u "ghc-internal")
                (some? (memp (lambda (k) (string=? k key)) ghc-box-names))
                (pair? cs)
                (null? (cdr cs))
                (box-con? d (car cs))))]
        [(core:l _ _) #f])))

  ;;; Printing

  ;; One printing: where it goes, and how much budget is left.
  (define-record-type st
    (fields env limits port (mutable left) (mutable stopped?))
    (sealed #t))

  ;; Writes value, of Core type ty, to port as show would (Note
  ;; [Show]). value may be a thunk: printing forces it, and what it
  ;; prints. A raise while forcing escapes, after the text so far.
  (define (show-value! env limits ty value port)
    (show-at! (make-st env limits port (show-limits-budget limits) #f)
              0 (make-clo ty '()) (lambda () value)))

  (define (emit! st text)
    (unless (st-stopped? st)
      (put-string (st-port st) text)))

  ;; Counts one value against the budget. #f when nothing more
  ;; prints: the first time, "..." is written.
  (define (tick! st)
    (cond
      [(st-stopped? st) #f]
      [(= (st-left st) 0)
       (emit! st "...")
       (st-stopped?-set! st #t)
       #f]
      [else
       (st-left-set! st (- (st-left st) 1))
       #t]))

  ;; Writes the value get gives, of type c, at precedence d. get is
  ;; called only when the value is needed: a marker forces nothing.
  (define (show-at! st d c get)
    (when (tick! st)
      (cond
        [(fun-clo? c) (emit! st "<function>")]
        [(resolve c) => (lambda (a) (show-tyapp! st d a get))]
        [else (emit! st "<?>")])))

  (define (show-tyapp! st d a get)
    (let ([i (lookup-info (st-env st) (tyapp-name a))])
      (if i
          (match (info-decl i)
            [(core:data name _ _ _)
             (if (ghc-name? name "GHC.Internal.Types" "List")
                 (show-list! st (list-elem a) get)
                 (show-data! st d (make-dtype i (tyapp-args a)) (whnf (get))))]
            [(core:newtype _ _ _ con _)
             ;; Erased: the value is the field.
             (show-con! st d (make-dtype i (tyapp-args a)) con (lambda (j) (get)))]
            [(core:class _ _ _ _ _ _) (emit! st "<dictionary>")]
            [(core:prim name _ _) (emit! st (prim-text name get))]
            [(core:family _ _ _) (emit! st "<?>")]
            [(core:abstract _ _ _) (emit! st "<?>")]
            [(core:axiom _ _ _ _) (emit! st "<?>")])
          (emit! st "<?>"))))

  ;; The text of an unlifted value of the prim tycon name: 3#, or <#>.
  (define (prim-text name get)
    (match name
      [(core:e u m occ)
       (if (and (prim-module? u m) (numeric-prim? occ))
           (or (unlifted-lit occ (value->number (get))) "<#>")
           "<#>")]
      [(core:l _ _) "<#>"]))

  (define (prim-module? u m)
    (and (string=? u "ghc-internal") (string=? m "GHC.Internal.Prim")))

  ;; Writes v, a data value in WHNF of type t.
  (define (show-data! st d t v)
    (let* ([i (dtype-info t)]
           [cs (info-cons i)]
           [k (if (and (pair? cs) (null? (cdr cs))) 0 (data->tag v))])
      (unless (and (>= k 0) (< k (length cs)))
        (error 'show "value does not fit its type"
               (name-text (decl-name (info-decl i))) k))
      (let ([c (list-ref cs k)])
        (show-con! st d t c (leaf-reader c (list-ref (info-reprs i) k) v)))))

  ;; A reader of the leaves of v, a value of the con c of repr class
  ;; repr: leaf j (of the con's REPARGs, flattened) in WHNF. A leaf of
  ;; a record is read with force-field!.
  (define (leaf-reader c repr v)
    (match repr
      [(iface:record _)
       (let ([slots (list->vector (leaf-slots (con-leaves c)))])
         (lambda (j)
           (let ([s (vector-ref slots j)])
             (if s
                 (force-field! v s)
                 (error 'show "read of a zero leaf" j)))))]
      [(iface:box) (lambda (j) v)]
      [(iface:erased) (lambda (j) v)]
      [(iface:tag) (lambda (j) (error 'show "read of a field of a tag con" j))]
      [(iface:pair) (lambda (j) (error 'show "read of a list con" j))]
      [(iface:nil) (lambda (j) (error 'show "read of a list con" j))]))

  ;; The reps of the leaves of c's REPARGs, in order.
  (define (con-leaves c)
    (fold-right (lambda (a acc) (append (flat-reps (core:reparg-rep a)) acc))
                '()
                (core:con-repargs c)))

  ;; Writes the con c of type t at precedence d, its leaves read by
  ;; read-leaf.
  (define (show-con! st d t c read-leaf)
    (let ([scope (con-scope (dtype-info t) c (dtype-args t))])
      (cond
        [(and (ghc-box? (dtype-info t)) (box-lit c scope d read-leaf))
         => (lambda (text) (emit! st text))]
        [else
         (write-con! st d (e-occ (core:con-name c)) (core:con-fields c)
                     (field-writers st c scope read-leaf))])))

  ;; The literal of c, the con of a GHC box, at precedence d: 3,
  ;; (-3). none when its field is no numeric prim.
  (define (box-lit c scope d read-leaf)
    (let ([a (resolve (make-clo (core:field-type (car (core:con-fields c))) scope))])
      (if a
          (match (tyapp-name a)
            [(core:e u m occ)
             (and (prim-module? u m)
                  (numeric-prim? occ)
                  (prim-lit occ (value->number (read-leaf 0)) d))]
            [(core:l _ _) none])
          none)))

  ;; A writer for each field of c: (w d) writes it at precedence d.
  ;; Each field knows its REPARGs (Note [Show]). If an unpacked
  ;; field's type is not known, nor are the others' places: all <?>.
  (define (field-writers st c scope read-leaf)
    (let ([args (core:con-repargs c)]
          [counts (field-counts (st-env st) c scope)])
      (if counts
          (let ([theta (- (length args) (fold-left + 0 counts))])
            (unless (>= theta 0)
              (error 'show "con with fewer REPARGs than its fields need"
                     (name-text (core:con-name c))))
            (let loop ([fs (core:con-fields c)] [ns counts] [k theta])
              (cond
                [(null? fs) '()]
                [else
                 (cons (field-writer st (car fs) scope args k read-leaf)
                       (loop (cdr fs) (cdr ns) (+ k (car ns))))])))
          (map (lambda (f) (lambda (d) (show-mark! st "<?>"))) (core:con-fields c)))))

  ;; The writer of field f, whose REPARGs start at k.
  (define (field-writer st f scope args k read-leaf)
    (let ([c (make-clo (core:field-type f) scope)]
          [base (leaf-base args k)])
      (match (core:field-implbang f)
        [(core:unpacked)
         (let ([rep (core:reparg-rep (list-ref args k))])
           (lambda (d) (show-unpacked! st d c rep (lambda (j) (read-leaf (+ base j))))))]
        [(core:lazy) (one-writer st c (list-ref args k) base read-leaf)]
        [(core:strict) (one-writer st c (list-ref args k) base read-leaf)])))

  ;; The writer of a field of type c that is one REPARG, a, whose
  ;; leaf is base.
  (define (one-writer st c a base read-leaf)
    (if (one-leaf? (core:reparg-rep a))
        (lambda (d) (show-at! st d c (lambda () (read-leaf base))))
        (lambda (d) (show-mark! st "<#>"))))

  ;; Writes a marker, as a value.
  (define (show-mark! st text)
    (when (tick! st)
      (emit! st text)))

  ;; Is a value of rep one leaf that holds something?
  (define (one-leaf? rep)
    (match rep
      [(core:zero) #f]
      [(core:tuple _) #f]
      [(core:sum _) #f]
      [else #t]))

  ;; The first leaf of the REPARG k of args.
  (define (leaf-base args k)
    (let loop ([args args] [k k] [n 0])
      (if (= k 0)
          n
          (loop (cdr args) (- k 1) (+ n (rep-width (core:reparg-rep (car args))))))))

  ;; How many REPARGs each field of c takes, or none when an unpacked
  ;; field's type is not known.
  (define (field-counts env c scope)
    (let loop ([fs (core:con-fields c)] [acc '()])
      (cond
        [(null? fs) (some (reverse acc))]
        [else
         (let ([n (field-count env (car fs) scope)])
           (if n (loop (cdr fs) (cons n acc)) none))])))

  (define (field-count env f scope)
    (match (core:field-implbang f)
      [(core:lazy) (some 1)]
      [(core:strict) (some 1)]
      [(core:unpacked)
       (let ([t (unpacked-type env (make-clo (core:field-type f) scope))])
         (if t (some (unpacked-width t)) none))]))

  ;; The data type an unpacked field of type c holds, through
  ;; newtypes (as GHC unpacks), or none.
  (define (unpacked-type env c)
    (let loop ([c c] [depth 0])
      (let ([a (resolve c)])
        (cond
          [(or (not a) (> depth 100)) none]
          [(lookup-info env (tyapp-name a))
           => (lambda (i)
                (match (info-decl i)
                  [(core:data _ _ _ _) (some (make-dtype i (tyapp-args a)))]
                  [(core:newtype _ _ _ con _)
                   (loop (make-clo (core:field-type (car (core:con-fields con)))
                                   (con-scope i con (tyapp-args a)))
                         (+ depth 1))]
                  [else none]))]
          [else none]))))

  ;; How many REPARGs an unpacked t takes: its con's, or one (an
  ;; unboxed sum) when it has more cons.
  (define (unpacked-width t)
    (let ([cs (info-cons (dtype-info t))])
      (if (and (pair? cs) (null? (cdr cs)))
          (length (core:con-repargs (car cs)))
          1)))

  ;; Writes an unpacked field of type c at precedence d, its leaves
  ;; read by read-leaf. rep is its first REPARG's: a sum rep for a
  ;; type with more cons. A newtype on the way prints its con.
  (define (show-unpacked! st d c rep read-leaf)
    (when (tick! st)
      (let ([a (resolve c)])
        (cond
          [(not a) (emit! st "<?>")]
          [(lookup-info (st-env st) (tyapp-name a))
           => (lambda (i)
                (let ([t (make-dtype i (tyapp-args a))])
                  (match (info-decl i)
                    [(core:data _ _ _ cs)
                     (if (and (pair? cs) (null? (cdr cs)))
                         (show-con! st d t (car (info-cons i)) read-leaf)
                         (show-sum! st d t rep read-leaf))]
                    [(core:newtype _ _ _ con _)
                     (let ([inner (make-clo (core:field-type (car (core:con-fields con)))
                                            (con-scope i con (tyapp-args a)))])
                       (write-con! st d (e-occ (core:con-name con)) (core:con-fields con)
                                   (list (lambda (d2)
                                           (show-unpacked! st d2 inner rep read-leaf)))))]
                    [else (emit! st "<?>")])))]
          [else (emit! st "<?>")]))))

  ;; Writes an unpacked sum of type t and rep rep at precedence d: its
  ;; leaf 0 is the tag, the con's TAG, the others the sum's slots
  ;; (Note [Show]).
  (define (show-sum! st d t rep read-leaf)
    (match rep
      [(core:sum _)
       (let* ([tag (value->number (read-leaf 0))]
              [c (find (lambda (c) (= (core:con-tag c) tag)) (info-cons (dtype-info t)))])
         (if c
             (show-con! st d t c (sum-reader c rep read-leaf))
             (error 'show "unpacked sum tag does not fit its type" tag)))]
      [else (emit! st "<#>")]))

  ;; A reader of the leaves of the con c in an unpacked sum of rep
  ;; rep: each leaf that is not zero is in the slot sum-layout gives
  ;; it, after the tag.
  (define (sum-reader c rep read-leaf)
    (let* ([leaves (con-leaves c)]
           [layout (sum-layout (cdr (flat-reps rep))
                               (fold-right (lambda (r acc)
                                             (let ([s (leaf-slot r)])
                                               (if s (cons s acc) acc)))
                                           '()
                                           leaves))]
           [where (list->vector (sum-places leaves layout))])
      (lambda (j)
        (let ([i (vector-ref where j)])
          (if i
              (read-leaf (+ i 1))
              (error 'show "read of a zero leaf" j))))))

  ;; The sum slot of each of leaves: none for a zero one, else the next
  ;; of layout.
  (define (sum-places leaves layout)
    (cond
      [(null? leaves) '()]
      [(core:zero? (car leaves)) (cons none (sum-places (cdr leaves) layout))]
      [else (cons (some (car layout)) (sum-places (cdr leaves) (cdr layout)))]))

  ;;; Con text

  ;; Writes a con occ with the FIELDs fs at precedence d, each written
  ;; by its writer, as derived Show (Note [Show]).
  (define (write-con! st d occ fs writers)
    (cond
      [(null? writers) (emit! st (prefix-name occ))]
      [(tuple-occ? occ)
       (emit! st "(")
       (write-args! st "," 0 writers)
       (emit! st ")")]
      [(all-labels fs)
       => (lambda (labels)
            (when (>= d 11) (emit! st "("))
            (emit! st (string-append (prefix-name occ) " {"))
            (let loop ([ls labels] [ws writers] [first? #t])
              (unless (null? ls)
                (unless first? (emit! st ", "))
                (emit! st (string-append (label-name (car ls)) " = "))
                ((car ws) 0)
                (loop (cdr ls) (cdr ws) #f)))
            (emit! st "}")
            (when (>= d 11) (emit! st ")")))]
      [(and (operator? occ) (= (length writers) 2))
       (when (> d 9) (emit! st "("))
       ((car writers) 10)
       (emit! st (string-append " " occ " "))
       ((cadr writers) 10)
       (when (> d 9) (emit! st ")"))]
      [else
       (when (>= d 11) (emit! st "("))
       (emit! st (prefix-name occ))
       (for-each (lambda (w)
                   (emit! st " ")
                   (w 11))
                 writers)
       (when (>= d 11) (emit! st ")"))]))

  ;; Calls each writer at precedence d, with sep between.
  (define (write-args! st sep d writers)
    (let loop ([ws writers] [first? #t])
      (unless (null? ws)
        (unless first? (emit! st sep))
        ((car ws) d)
        (loop (cdr ws) #f))))

  ;; Is occ an operator con (:+)?
  (define (operator? occ)
    (and (> (string-length occ) 0) (char=? (string-ref occ 0) #\:)))

  ;; Is occ a tuple con ((,), (,,), ...)?
  (define (tuple-occ? occ)
    (and (>= (string-length occ) 3)
         (char=? (string-ref occ 0) #\()
         (char=? (string-ref occ 1) #\,)))

  ;; occ as a prefix name: an operator in parens.
  (define (prefix-name occ)
    (if (operator? occ) (string-append "(" occ ")") occ))

  ;; A field label as derived Show writes it: an operator in parens.
  (define (label-name label)
    (cond
      [(and (> (string-length label) 0)
            (let ([ch (string-ref label 0)])
              (or (char-alphabetic? ch) (char=? ch #\_))))
       label]
      [else (string-append "(" label ")")]))

  ;; The labels of the FIELDs fs, when they all have one.
  (define (all-labels fs)
    (let loop ([fs fs] [acc '()])
      (cond
        [(null? fs) (some (reverse acc))]
        [(core:field-label (car fs)) => (lambda (l) (loop (cdr fs) (cons l acc)))]
        [else none])))

  ;;; Lists

  ;; The element type of a List tyapp.
  (define (list-elem a)
    (let ([args (tyapp-args a)])
      (if (pair? args)
          (car args)
          (error 'show "List with no element type"))))

  ;; Writes the list get gives, with elements of type elem. A string's
  ;; quote comes before the list is forced, as in GHC.
  (define (show-list! st elem get)
    (let ([a (resolve elem)])
      (cond
        [(and a (ghc-name? (tyapp-name a) "GHC.Internal.Types" "Char"))
         (emit! st "\"")
         (show-string! st (whnf (get)))]
        [else (show-elems! st elem (whnf (get)))])))

  (define (show-elems! st elem v)
    (let ([cap (show-limits-list-cap (st-limits st))])
      (cond
        [(= (data->tag v) 0) (emit! st "[]")]
        [else
         (emit! st "[")
         (let loop ([cell v] [n 0])
           (cond
             [(st-stopped? st) (void)]
             [(= n cap) (emit! st "...]")]
             [else
              (show-at! st 0 elem (lambda () (force-car! cell)))
              (unless (st-stopped? st)
                (let ([next (force-cdr! cell)])
                  (cond
                    [(= (data->tag next) 0) (emit! st "]")]
                    [else
                     (emit! st ",")
                     (loop next (+ n 1))])))]))])))

  ;; Writes the rest of a string literal, its quote written: v, a
  ;; [Char] in WHNF, each char as it is forced (Note [Show]).
  (define (show-string! st v)
    (let ([cap (show-limits-list-cap (st-limits st))])
      (let loop ([cell v] [n 0] [prev none])
        (cond
          [(st-stopped? st) (void)]
          [(= (data->tag cell) 0) (emit! st "\"")]
          [(= n cap) (emit! st "\"...")]
          [else
           (let ([code (value->number (force-car! cell))])
             (when prev (emit! st (string-protect prev code)))
             (emit! st (string-char-lit code none))
             (loop (force-cdr! cell) (+ n 1) (some code)))])))))
