;;; The Core printer (spec §6.1, D160): a core_file:vcore to its
;;; canonical text. Built on the atom writers of (vhc core text).
(library (vhc core print)
  (export
    ;; Files
    print-vcore for-each-vcore-line vcore->string
    ;; Fragments
    print-fragment
    ;; One printer per schema type: test hooks, and the uid text of
    ;; (vhc backend iface)
    print-format print-header print-flags print-dep print-export print-ns
    print-name print-rep print-bndr print-ty print-fun-flag print-mult print-vis
    print-co print-role print-extid print-idkind
    print-info print-pragma print-inline-spec print-activation print-rule-match
    print-unfolding print-unf-src print-guidance
    print-literal print-fod print-expr print-conv print-safety print-target
    print-bind print-def print-alt print-altcon
    print-decl print-tcb print-tcvis print-con print-reparg print-field
    print-srcbang print-unp print-str print-implbang print-branch print-extdecl
    print-dictsel print-rule print-spec print-fexport print-fwrapper)
  (import (chezscheme)
          (vhc core text)
          (vhc match)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:))

  #| Note [One printer per schema type]

  Each schema type T has a printer print-T (T's _ written as -), the
  twin of read-T in (vhc core read). (print-T out x) writes the
  canonical text of x to the port out, with no LF.

  - A sum type is one match that lists every constructor, with no
    else. So a constructor added to core.chr fails make check here.
  - A constructor's fields are written one statement each, in field
    order. Never put two print calls in the arguments of one call:
    Chez doesn't evaluate arguments in order.
  - An opt field goes through print-opt, never a match: a match on an
    opt is a type error.
  - The helpers that take a printer (field, list-field, opt-field,
    print-list, print-tail, print-opt, print-entries) sit outside the
    printers' recursive group, so they stay polymorphic.
  - The printers write to out, but their names have no !: print-T
    follows the schema type's name, as read-T does, and the schema
    test (tests/unit/core-conform.ss) finds the printers by that rule. The helpers above,
    print-file and print-vcore follow it too.
  - Everything goes to one port: no string is built per node.
  |#

  #| Note [The printer prints what it is given]

  The printer never normalizes: a value that breaks §6.1's shape rules
  (an (info #f nounf), an app with no argument, an empty tuple, a
  wrong serial, a num out of range) prints as it is, and the reader
  rejects the text. Only the reader checks canonical form (D163).

  A value with no spelling at all (an inexact number, a non-integer in
  an int field) is a bug in whoever made it: the atom writers raise an
  error, never a diag.
  |#

  ;;; Helpers that take a printer

  ;; Outside the printers' group: see Note [One printer per schema type].

  ;; A space, then x written with print-x.
  (define (field out print-x x)
    (put-char out #\space)
    (print-x out x))

  ;; (X …), each X written with print-x.
  (define (print-list out print-x xs)
    (put-char out #\()
    (unless (null? xs)
      (print-x out (car xs))
      (for-each (lambda (x) (field out print-x x)) (cdr xs)))
    (put-char out #\)))

  ;; A space, then (X …).
  (define (list-field out print-x xs)
    (put-char out #\space)
    (print-list out print-x xs))

  ;; The spliced tail " X …" of a form, each X written with print-x.
  (define (print-tail out print-x xs)
    (for-each (lambda (x) (field out print-x x)) xs))

  ;; #f for none, or the X written with print-x.
  (define (print-opt out print-x x)
    (cond
      [x => (lambda (v) (print-x out v))]
      [else (put-string out "#f")]))

  ;; A space, then an opt written with print-opt.
  (define (opt-field out print-x x)
    (put-char out #\space)
    (print-opt out print-x x))

  ;; Writes each x of xs with print-x, then calls (done) after each one.
  (define (print-entries out done print-x xs)
    (for-each (lambda (x)
                (print-x out x)
                (done))
              xs))

  ;; ( and the head.
  (define (open-form! out head)
    (put-char out #\()
    (put-string out head))

  (define (close! out)
    (put-char out #\)))

  ;;; Format line and header

  ;; The printers below: see Note [One printer per schema type].

  ;; The format line's form x, as it is.
  (define (print-format out x) (put-format! out x))

  (define (print-header out x)
    (match x
      [(core:header unit module flags deps exports externals?)
       (open-form! out "header")
       (field out put-string-atom! unit)
       (field out put-string-atom! module)
       (field out print-flags flags)
       (list-field out print-dep deps)
       (list-field out print-export exports)
       (field out put-bool! externals?)
       (close! out)]))

  (define (print-flags out x)
    (match x
      [(core:flags level on off)
       (open-form! out "flags")
       (field out put-int! level)
       (list-field out put-string-atom! on)
       (list-field out put-string-atom! off)
       (close! out)]))

  (define (print-dep out x)
    (match x
      [(core:dep unit module)
       (open-form! out "dep")
       (field out put-string-atom! unit)
       (field out put-string-atom! module)
       (close! out)]))

  (define (print-export out x)
    (match x
      [(core:export ns name)
       (open-form! out "export")
       (field out print-ns ns)
       (field out print-name name)
       (close! out)]))

  (define (print-ns out x)
    (match x
      [(core:nsvar) (put-string out "nsvar")]
      [(core:nsdata) (put-string out "nsdata")]
      [(core:nstc) (put-string out "nstc")]
      [(core:nsfield) (put-string out "nsfield")]))

  ;;; Names

  ;; The printers below: see Note [One printer per schema type].

  (define (print-name out x)
    (match x
      [(core:e unit module occ)
       (open-form! out "e")
       (field out put-string-atom! unit)
       (field out put-string-atom! module)
       (field out put-string-atom! occ)
       (close! out)]
      [(core:l occ serial)
       (open-form! out "l")
       (field out put-string-atom! occ)
       (field out put-int! serial)
       (close! out)]))

  ;;; Reps

  ;; The printers below: see Note [One printer per schema type].

  (define (print-rep out x)
    (match x
      [(core:lifted) (put-string out "lifted")]
      [(core:unlifted) (put-string out "unlifted")]
      [(core:int) (put-string out "int")]
      [(core:int8) (put-string out "int8")]
      [(core:int16) (put-string out "int16")]
      [(core:int32) (put-string out "int32")]
      [(core:int64) (put-string out "int64")]
      [(core:word) (put-string out "word")]
      [(core:word8) (put-string out "word8")]
      [(core:word16) (put-string out "word16")]
      [(core:word32) (put-string out "word32")]
      [(core:word64) (put-string out "word64")]
      [(core:addr) (put-string out "addr")]
      [(core:float) (put-string out "float")]
      [(core:double) (put-string out "double")]
      [(core:zero) (put-string out "zero")]
      [(core:tuple reps)
       (open-form! out "tuple")
       (print-tail out print-rep reps)
       (close! out)]
      [(core:sum reps)
       (open-form! out "sum")
       (print-tail out print-rep reps)
       (close! out)]))

  ;;; Binders

  ;; The printers below: see Note [One printer per schema type].

  ;; Top-level and local binders print the same.
  (define (print-bndr out x)
    (match x
      [(core:id name type rep info)
       (open-form! out "id")
       (field out print-name name)
       (field out print-ty type)
       (field out print-rep rep)
       (opt-field out print-info info)
       (close! out)]
      [(core:tybndr name kind)
       (open-form! out "tybndr")
       (field out print-name name)
       (field out print-ty kind)
       (close! out)]
      [(core:cobndr name type)
       (open-form! out "cobndr")
       (field out print-name name)
       (field out print-ty type)
       (close! out)]))

  ;;; Info

  ;; The printers below: see Note [One printer per schema type].

  (define (print-info out x)
    (match x
      [(core:info pragma unfolding)
       (open-form! out "info")
       (opt-field out print-pragma pragma)
       (field out print-unfolding unfolding)
       (close! out)]))

  (define (print-pragma out x)
    (match x
      [(core:pragma spec act sat rule-match)
       (open-form! out "pragma")
       (field out print-inline-spec spec)
       (field out print-activation act)
       (opt-field out put-int! sat)
       (field out print-rule-match rule-match)
       (close! out)]))

  (define (print-inline-spec out x)
    (match x
      [(core:inline) (put-string out "inline")]
      [(core:inlinable) (put-string out "inlinable")]
      [(core:noinline) (put-string out "noinline")]
      [(core:opaque) (put-string out "opaque")]
      [(core:nopragma) (put-string out "nopragma")]))

  (define (print-activation out x)
    (match x
      [(core:always) (put-string out "always")]
      [(core:never) (put-string out "never")]
      [(core:final) (put-string out "final")]
      [(core:before phase)
       (open-form! out "before")
       (field out put-int! phase)
       (close! out)]
      [(core:after phase)
       (open-form! out "after")
       (field out put-int! phase)
       (close! out)]))

  (define (print-rule-match out x)
    (match x
      [(core:conlike) (put-string out "conlike")]
      [(core:funlike) (put-string out "funlike")]))

  (define (print-unfolding out x)
    (match x
      [(core:nounf) (put-string out "nounf")]
      [(core:unfolding src top? guidance expr)
       (open-form! out "unfolding")
       (field out print-unf-src src)
       (field out put-bool! top?)
       (field out print-guidance guidance)
       (field out print-expr expr)
       (close! out)]
      [(core:dfun bndrs con args)
       (open-form! out "dfun")
       (list-field out print-bndr bndrs)
       (field out print-name con)
       (list-field out print-expr args)
       (close! out)]))

  (define (print-unf-src out x)
    (match x
      [(core:srcuser) (put-string out "srcuser")]
      [(core:srcsystem) (put-string out "srcsystem")]
      [(core:srccompulsory) (put-string out "srccompulsory")]))

  (define (print-guidance out x)
    (match x
      [(core:unfwhen arity unsat? boring?)
       (open-form! out "unfwhen")
       (field out put-int! arity)
       (field out put-bool! unsat?)
       (field out put-bool! boring?)
       (close! out)]
      [(core:unfifargs discounts size res)
       (open-form! out "unfifargs")
       (list-field out put-int! discounts)
       (field out put-int! size)
       (field out put-int! res)
       (close! out)]
      [(core:unfnever) (put-string out "unfnever")]))

  ;;; Types

  ;; The printers below: see Note [One printer per schema type].

  (define (print-ty out x)
    (match x
      [(core:tv name)
       (open-form! out "tv")
       (field out print-name name)
       (close! out)]
      [(core:tapp fn arg)
       (open-form! out "tapp")
       (field out print-ty fn)
       (field out print-ty arg)
       (close! out)]
      [(core:tcon con args)
       (open-form! out "tcon")
       (field out print-name con)
       (print-tail out print-ty args)
       (close! out)]
      [(core:tprom con args)
       (open-form! out "tprom")
       (field out print-name con)
       (print-tail out print-ty args)
       (close! out)]
      [(core:arrow flag mult arg res)
       (open-form! out "arrow")
       (field out print-fun-flag flag)
       (field out print-mult mult)
       (field out print-ty arg)
       (field out print-ty res)
       (close! out)]
      [(core:forall bndr vis body)
       (open-form! out "forall")
       (field out print-bndr bndr)
       (field out print-vis vis)
       (field out print-ty body)
       (close! out)]
      [(core:tnum n)
       (open-form! out "tnum")
       (field out put-int! n)
       (close! out)]
      [(core:tstr str)
       (open-form! out "tstr")
       (field out put-string-atom! str)
       (close! out)]
      [(core:tchar code)
       (open-form! out "tchar")
       (field out put-int! code)
       (close! out)]
      [(core:tcast type co)
       (open-form! out "tcast")
       (field out print-ty type)
       (field out print-co co)
       (close! out)]
      [(core:tco co)
       (open-form! out "tco")
       (field out print-co co)
       (close! out)]))

  (define (print-fun-flag out x)
    (match x
      [(core:tt) (put-string out "tt")]
      [(core:tc) (put-string out "tc")]
      [(core:ct) (put-string out "ct")]
      [(core:cc) (put-string out "cc")]))

  (define (print-mult out x)
    (match x
      [(core:many) (put-string out "many")]
      [(core:one) (put-string out "one")]
      [(core:mult type)
       (open-form! out "mult")
       (field out print-ty type)
       (close! out)]))

  (define (print-vis out x)
    (match x
      [(core:required) (put-string out "required")]
      [(core:specified) (put-string out "specified")]
      [(core:inferred) (put-string out "inferred")]))

  ;;; Coercions

  ;; The printers below: see Note [One printer per schema type].

  (define (print-co out x)
    (match x
      [(core:co role left right)
       (open-form! out "co")
       (field out print-role role)
       (field out print-ty left)
       (field out print-ty right)
       (close! out)]))

  (define (print-role out x)
    (match x
      [(core:nominal) (put-string out "nominal")]
      [(core:representational) (put-string out "representational")]
      [(core:phantom) (put-string out "phantom")]))

  ;;; Literals

  ;; The printers below: see Note [One printer per schema type].

  (define (print-literal out x)
    (match x
      [(core:num rep value)
       (open-form! out "num")
       (field out print-rep rep)
       (field out put-number! value)
       (close! out)]
      [(core:bignat n)
       (open-form! out "bignat")
       (field out put-int! n)
       (close! out)]
      [(core:char code)
       (open-form! out "char")
       (field out put-int! code)
       (close! out)]
      [(core:string bytes)
       (open-form! out "string")
       (field out put-bytes! bytes)
       (close! out)]
      [(core:nulladdr) (put-string out "nulladdr")]
      [(core:label name fod)
       (open-form! out "label")
       (field out put-string-atom! name)
       (field out print-fod fod)
       (close! out)]))

  (define (print-fod out x)
    (match x
      [(core:isfunction) (put-string out "isfunction")]
      [(core:isdata) (put-string out "isdata")]))

  ;;; Expressions

  ;; The printers below: see Note [One printer per schema type].

  (define (print-expr out x)
    (match x
      [(core:var name)
       (open-form! out "var")
       (field out print-name name)
       (close! out)]
      [(core:lit lit)
       (open-form! out "lit")
       (field out print-literal lit)
       (close! out)]
      [(core:app fn args)
       (open-form! out "app")
       (field out print-expr fn)
       (print-tail out print-expr args)
       (close! out)]
      [(core:lam bndrs body)
       (open-form! out "lam")
       (list-field out print-bndr bndrs)
       (field out print-expr body)
       (close! out)]
      [(core:let bind body)
       (open-form! out "let")
       (field out print-bind bind)
       (field out print-expr body)
       (close! out)]
      [(core:case scrut bndr type alts)
       (open-form! out "case")
       (field out print-expr scrut)
       (field out print-bndr bndr)
       (field out print-ty type)
       (list-field out print-alt alts)
       (close! out)]
      [(core:cast expr co)
       (open-form! out "cast")
       (field out print-expr expr)
       (field out print-co co)
       (close! out)]
      [(core:tyarg type)
       (open-form! out "tyarg")
       (field out print-ty type)
       (close! out)]
      [(core:coarg co)
       (open-form! out "coarg")
       (field out print-co co)
       (close! out)]
      [(core:fcall conv safety target header type)
       (open-form! out "fcall")
       (field out print-conv conv)
       (field out print-safety safety)
       (field out print-target target)
       (opt-field out put-string-atom! header)
       (field out print-ty type)
       (close! out)]))

  (define (print-conv out x)
    (match x
      [(core:ccall) (put-string out "ccall")]
      [(core:capi) (put-string out "capi")]
      [(core:primcall) (put-string out "primcall")]))

  (define (print-safety out x)
    (match x
      [(core:safe) (put-string out "safe")]
      [(core:unsafe) (put-string out "unsafe")]
      [(core:interruptible) (put-string out "interruptible")]))

  (define (print-target out x)
    (match x
      [(core:static label fun?)
       (open-form! out "static")
       (field out put-string-atom! label)
       (field out put-bool! fun?)
       (close! out)]
      [(core:dynamic) (put-string out "dynamic")]))

  ;;; Bindings and alternatives

  ;; The printers below: see Note [One printer per schema type].

  ;; Also the nonrec and rec entries.
  (define (print-bind out x)
    (match x
      [(core:nonrec bndr rhs)
       (open-form! out "nonrec")
       (field out print-bndr bndr)
       (field out print-expr rhs)
       (close! out)]
      [(core:rec defs)
       (open-form! out "rec")
       (print-tail out print-def defs)
       (close! out)]))

  (define (print-def out x)
    (match x
      [(core:def bndr rhs)
       (open-form! out "def")
       (field out print-bndr bndr)
       (field out print-expr rhs)
       (close! out)]))

  (define (print-alt out x)
    (match x
      [(core:alt con bndrs rhs)
       (open-form! out "alt")
       (field out print-altcon con)
       (list-field out print-bndr bndrs)
       (field out print-expr rhs)
       (close! out)]))

  (define (print-altcon out x)
    (match x
      [(core:acon con)
       (open-form! out "acon")
       (field out print-name con)
       (close! out)]
      [(core:alit lit)
       (open-form! out "alit")
       (field out print-literal lit)
       (close! out)]
      [(core:default) (put-string out "default")]))

  ;;; Type declarations

  ;; The printers below: see Note [One printer per schema type].

  ;; Also the declaration entries.
  (define (print-decl out x)
    (match x
      [(core:data name tcbs kind datacons)
       (open-form! out "data")
       (field out print-name name)
       (list-field out print-tcb tcbs)
       (field out print-ty kind)
       (list-field out print-con datacons)
       (close! out)]
      [(core:newtype name tcbs kind con axiom)
       (open-form! out "newtype")
       (field out print-name name)
       (list-field out print-tcb tcbs)
       (field out print-ty kind)
       (field out print-con con)
       (field out print-name axiom)
       (close! out)]
      [(core:class name tcbs kind nsc con unary?)
       (open-form! out "class")
       (field out print-name name)
       (list-field out print-tcb tcbs)
       (field out print-ty kind)
       (field out put-int! nsc)
       (field out print-con con)
       (field out put-bool! unary?)
       (close! out)]
      [(core:family name tcbs kind)
       (open-form! out "family")
       (field out print-name name)
       (list-field out print-tcb tcbs)
       (field out print-ty kind)
       (close! out)]
      [(core:prim name tcbs kind)
       (open-form! out "prim")
       (field out print-name name)
       (list-field out print-tcb tcbs)
       (field out print-ty kind)
       (close! out)]
      [(core:abstract name tcbs kind)
       (open-form! out "abstract")
       (field out print-name name)
       (list-field out print-tcb tcbs)
       (field out print-ty kind)
       (close! out)]
      [(core:axiom name role tycon branches)
       (open-form! out "axiom")
       (field out print-name name)
       (field out print-role role)
       (field out print-name tycon)
       (list-field out print-branch branches)
       (close! out)]))

  (define (print-tcb out x)
    (match x
      [(core:tcb bndr vis)
       (open-form! out "tcb")
       (field out print-bndr bndr)
       (field out print-tcvis vis)
       (close! out)]))

  (define (print-tcvis out x)
    (match x
      [(core:anon) (put-string out "anon")]
      [(core:named vis)
       (open-form! out "named")
       (field out print-vis vis)
       (close! out)]))

  (define (print-con out x)
    (match x
      [(core:con name tag ex theta con-fields res worker repargs wrapper)
       (open-form! out "con")
       (field out print-name name)
       (field out put-int! tag)
       (list-field out print-bndr ex)
       (list-field out print-ty theta)
       (list-field out print-field con-fields)
       (field out print-ty res)
       (field out print-name worker)
       (list-field out print-reparg repargs)
       (opt-field out print-name wrapper)
       (close! out)]))

  (define (print-reparg out x)
    (match x
      [(core:reparg type rep strict?)
       (open-form! out "reparg")
       (field out print-ty type)
       (field out print-rep rep)
       (field out put-bool! strict?)
       (close! out)]))

  (define (print-field out x)
    (match x
      [(core:field mult type rep srcbang implbang label)
       (open-form! out "field")
       (field out print-mult mult)
       (field out print-ty type)
       (field out print-rep rep)
       (field out print-srcbang srcbang)
       (field out print-implbang implbang)
       (opt-field out put-string-atom! label)
       (close! out)]))

  (define (print-srcbang out x)
    (match x
      [(core:srcbang unp str)
       (open-form! out "srcbang")
       (field out print-unp unp)
       (field out print-str str)
       (close! out)]))

  (define (print-unp out x)
    (match x
      [(core:unpnone) (put-string out "unpnone")]
      [(core:unpack) (put-string out "unpack")]
      [(core:nounpack) (put-string out "nounpack")]))

  (define (print-str out x)
    (match x
      [(core:strnone) (put-string out "strnone")]
      [(core:strlazy) (put-string out "strlazy")]
      [(core:strstrict) (put-string out "strstrict")]))

  (define (print-implbang out x)
    (match x
      [(core:lazy) (put-string out "lazy")]
      [(core:strict) (put-string out "strict")]
      [(core:unpacked) (put-string out "unpacked")]))

  (define (print-branch out x)
    (match x
      [(core:branch tvs eta-tvs cvs lhs rhs incomps)
       (open-form! out "branch")
       (list-field out print-bndr tvs)
       (list-field out print-bndr eta-tvs)
       (list-field out print-bndr cvs)
       (list-field out print-ty lhs)
       (field out print-ty rhs)
       (list-field out put-int! incomps)
       (close! out)]))

  ;;; Externals

  ;; The printers below: see Note [One printer per schema type].

  (define (print-extdecl out x)
    (match x
      [(core:extdecl decl)
       (open-form! out "extdecl")
       (field out print-decl decl)
       (close! out)]))

  (define (print-extid out x)
    (match x
      [(core:extid name type rep kind)
       (open-form! out "extid")
       (field out print-name name)
       (field out print-ty type)
       (field out print-rep rep)
       (field out print-idkind kind)
       (close! out)]))

  (define (print-idkind out x)
    (match x
      [(core:vanilla) (put-string out "vanilla")]
      [(core:worker) (put-string out "worker")]
      [(core:primop) (put-string out "primop")]
      [(core:classop) (put-string out "classop")]))

  ;;; Class-op marks

  ;; The printer below: see Note [One printer per schema type].

  (define (print-dictsel out x)
    (match x
      [(core:dictsel name cls index)
       (open-form! out "dictsel")
       (field out print-name name)
       (field out print-name cls)
       (field out put-int! index)
       (close! out)]))

  ;;; Rules and spec requests

  ;; The printers below: see Note [One printer per schema type].

  (define (print-rule out x)
    (match x
      [(core:rule name act fn bndrs args rhs auto? orphan?)
       (open-form! out "rule")
       (field out put-string-atom! name)
       (field out print-activation act)
       (field out print-name fn)
       (list-field out print-bndr bndrs)
       (list-field out print-expr args)
       (field out print-expr rhs)
       (field out put-bool! auto?)
       (field out put-bool! orphan?)
       (close! out)]))

  (define (print-spec out x)
    (match x
      [(core:spec fn bndrs call pragma name)
       (open-form! out "spec")
       (field out print-name fn)
       (list-field out print-bndr bndrs)
       (field out print-expr call)
       (opt-field out print-pragma pragma)
       (field out print-name name)
       (close! out)]))

  ;;; Foreign exports

  ;; The printers below: see Note [One printer per schema type].

  (define (print-fexport out x)
    (match x
      [(core:fexport name type cname conv)
       (open-form! out "fexport")
       (field out print-name name)
       (field out print-ty type)
       (field out put-string-atom! cname)
       (field out print-conv conv)
       (close! out)]))

  (define (print-fwrapper out x)
    (match x
      [(core:fwrapper label type conv)
       (open-form! out "fwrapper")
       (field out put-string-atom! label)
       (field out print-ty type)
       (field out print-conv conv)
       (close! out)]))

  ;;; Files

  ;; Writes the entries of v to out in §6.1's file order: the format
  ;; line, the header, then each section in turn. Calls (done) after
  ;; each entry.
  (define (print-file out done v)
    (match v
      [(cf:vcore header decls extids extdecls dictsels binds rules specs fexports
                 fwrappers)
       (put-format-line! out)
       (done)
       (print-header out header)
       (done)
       (print-entries out done print-decl decls)
       (print-entries out done print-extid extids)
       (print-entries out done print-extdecl extdecls)
       (print-entries out done print-dictsel dictsels)
       (print-entries out done print-bind binds)
       (print-entries out done print-rule rules)
       (print-entries out done print-spec specs)
       (print-entries out done print-fexport fexports)
       (print-entries out done print-fwrapper fwrappers)]))

  ;; Writes v, a core_file:vcore, to out as its canonical text: one
  ;; entry per line, each with its LF.
  (define (print-vcore out v)
    (print-file out (lambda () (newline out)) v))

  ;; Calls (f line) on the canonical text of each entry of v, in file
  ;; order, with no LF. One string port is reused, so the whole file is
  ;; never one string.
  (define (for-each-vcore-line f v)
    (let-values ([(out extract) (open-string-output-port)])
      (print-file out (lambda () (f (extract))) v)))

  ;; The canonical text of v, as a string. For tests.
  (define (vcore->string v)
    (call-with-string-output-port (lambda (out) (print-vcore out v))))

  ;;; Fragments

  ;; The text of x written with print-x (one of the print-T above, say
  ;; print-ty), with no LF. The twin of read-fragment. For tests.
  (define (print-fragment print-x x)
    (call-with-string-output-port (lambda (out) (print-x out x)))))
