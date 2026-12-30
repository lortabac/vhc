;;; Names in generated code and where compiled files go (spec §9.1,
;;; D78, D191 (1), D195), and the runtime names of primops (§8.3) and
;;; RTS entries (§8.7).
(library (vhc backend names)
  (export
    ;; Symbols
    top-symbol rtd-symbol thunk-code-symbol string-symbol foreign-symbol dynamic-symbol
    label-symbol local-symbol
    ;; Decoders
    decode-top decode-rtd decode-thunk-code decode-string decode-foreign decode-dynamic
    decode-label decode-local
    ;; Primops
    primop-symbol decode-primop
    ;; RTS entries
    rts-symbol
    ;; capi stubs
    z-encode capi-c-name export-slot-name
    ;; Layout
    unit-dir iface-path object-path capi-path
    ;; Table keys
    module-key
    ;; GHC's root main
    root-main-name root-main?)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (prefix (ychr ground-types core) core:))

  #| Note [Mangled names]

  A top-level binding of module M in unit U is the Chez top-level
  variable U:M.OCC (D78). Plain text is not injective: occs can have
  `.`, `%` and `:` in them (`.`, `%`, `C:Eq`, and TH's mkName takes
  any string), and modules have `.`. Module A with occ B.c and module
  A.B with occ c would clash. So each part escapes the characters
  that could end it, with `%` as the escape character:

  - the unit escapes `%` as `%%` and `:` as `%:`;
  - the module escapes `%` as `%%` (its `.` and the `:` of `:Main`
    stay raw);
  - the occ escapes `%` as `%%` and `.` as `%.`.

  The forms:

    top          U:M.OCC        a top-level binding
    rtd          U:M.OCC%rtd    a constructor's record type
    thunk code   U:M.OCC%tK     the K-th thunk code of a binder, K from 0
    string       U:M.%sK        entry K of the module's strings table
                                (its address), K from 0; no occ
    foreign      U:M.%fK        the K-th foreign-call procedure of the
                                module, K from 0; no occ
    dynamic      U:M.%dK        the K-th foreign-call-dynamic procedure
                                of the module, K from 0; no occ
    label        U:M.%lK        the K-th label literal resolver of the
                                module, K from 0; no occ
    local        OCC%N          an l name, serial N; the occ also
                                escapes `:` as `%:`

  Common names read plainly: `ghc-internal:GHC.Internal.Base.map`,
  `C:Eq`, `$fld:T:x`, `main::Main.main`. Only occs with `.` or `%`
  change: `(.)` is `GHC.Internal.Base.%.`.

  Why it is injective: every `%` starts a two-char pair, so reading
  left to right is deterministic. The unit has no raw `:`, so the
  first raw `:` ends it. The occ and the suffix have no raw `.`, so
  the last raw `.` ends the module. The first pair after that which
  is not `%%` or `%.` starts the suffix. So the decoders give back
  the parts, for any strings. They accept only what the encoders
  write, so encode after decode gives the same symbol too.

  The forms don't overlap: top, rtd, thunk code, string, foreign,
  dynamic and label have a raw `:`, locals have none, and the
  suffixes differ in their first char after `%` (none, `r`, `t`, `s`,
  `f`, `d`, `l`, a digit). A string, a foreign, a dynamic or a label
  has an empty occ, but the suffix tells it from a top anyway.

  Chez names: no symbol of (scheme-environment) has `%` in it, and the
  ones with `:` (r6rs:*, csv7:*) have no `.` after it, so none
  decodes (tests/unit/names.ss checks it). (vhc runtime) exports
  must keep it so: no `%`, and no `:` followed later by a `.`.

  Reserved: a symbol that starts with `%` and a lower-case letter
  (`%v1`) is a codegen temporary. No encoder writes one: a local's
  occ escapes `%`.

  Primop procedures are `prim:OCC` with `#` as `^` (Note [Primop
  names]). They have a raw `:` but no `.` and no `%`, so no decoder
  above takes them.

  A new suffix is a new letter after `%` (not `r`, `t`, `s`, `f`, `d`,
  `l` or a digit), with its encoder and decoder here. A module-level
  helper gets a new suffix letter too, as the strings, the foreign
  calls, the dynamic calls and the labels do (`U:M.%s0`, `U:M.%f0`,
  `U:M.%d0`, `U:M.%l0`).

  Chez writes these symbols with no bars and with `\x5B;`-style
  escapes (`u:M.\x5B;\x5D;` for `[]`). They read back the same.
  |#

  #| Note [Primop names]

  A primop is a procedure of a (vhc runtime primops-…) library. Its
  name is `prim:` then the occ, with each `#` written `^`:

    +#            prim:+^
    /=##          prim:/=^^
    quotRemInt8#  prim:quotRemInt8^

  Why not the occ itself: the runtime is read in r6rs mode. There
  `+#` reads as `+` and then `#`, and bars around it are an error.
  `^` is fine in an identifier, and no GHC occ has one, so the rule
  goes both ways. The prefix makes `+^` an identifier, and keeps
  primops apart from Chez names (none starts with `prim:`) and from
  mangled names (above).

  Occs have only ASCII letters, digits and `# = _ > < * / - +`
  (tests/unit/names.ss checks every occ of the table). primop-symbol
  refuses anything else.
  |#

  #| Note [RTS names]

  A primcall (`foreign import prim`) of RTS label L calls the runtime
  procedure `rts:L`: stg_paniczh is rts:stg_paniczh, in (vhc runtime
  ffi). A label is a C name: ASCII letters, digits and `_`, so the
  symbol has no `.` and no `%` and no decoder above takes it. No Chez
  name starts with `rts:` (tests/unit/names.ss checks it).
  |#

  #| Note [capi names]

  Each capi entry of a module (Note [capi calls] in (vhc backend
  lower)) is a C function of the module's stub, named

    vhc_capi_<zU>_<zM>_<K>

  zU and zM are the unit and the module z-encoded, as GHC's
  zEncodeString (GHC.Utils.Encoding) does, but without the tuple case
  and without GHC's escape of a leading digit (GHC writes 9pH as
  z39pH). The vhc_capi_ prefix comes first, so a digit there is fine.
  K is the entry's index, from 0. z-encoding turns `_` into `zu`, so zU and zM
  have no `_`: the `_` separators split the name back into its parts.
  So two modules never share a name, also across units. The output is
  ASCII letters and digits only, so the name is a C identifier.

    ghc-internal:GHC.Internal.System.Posix.Internals, K 0
      vhc_capi_ghczminternal_GHCziInternalziSystemziPosixziInternals_0

  The C prefix vhc_capi_ is reserved: no other C symbol may start with
  it. The IR lint takes a ccall of such a label for a stub call.

  Each foreign export K of a module has a slot in the same stub: a
  global C function pointer that the runtime fills with the Haskell
  side (Note [Export stubs] in (vhc backend capi)). It is named

    vhc_export_<zU>_<zM>_<K>

  the same way. ghc-internal:GHC.Internal.Conc.Bound, K 0:
  vhc_export_ghczminternal_GHCziInternalziConcziBound_0. The prefix
  vhc_export_ is reserved too. A foreign export's C name with either
  prefix is a diag (reserved-c-name? in (vhc backend capi)): its C
  function could clash with a stub's, and the runtime finds a slot
  by name.
  |#

  #| Note [Object layout]

  A compiled module is <out>/<unit>/<Module>.so (the Chez object) and
  <Module>.vbi (the backend interface), D191 (1). A module with capi
  calls also gets <Module>.capi.c, its C stub (Note [capi stubs] in
  (vhc backend capi)). The same tree as the Core store. Unit and
  module go into the path as they are, so they must be one path
  component: not empty, not `.` or `..`, no `/`. Anything else
  raises: it is a bug in whoever made the name.
  |#

  ;;; Symbols

  (define unit-specials '(#\% #\:))
  (define module-specials '(#\%))
  (define occ-specials '(#\% #\.))
  (define local-specials '(#\% #\. #\:))

  ;; str with a `%` before each char of specials. str itself when
  ;; nothing needs it: codegen calls this per reference.
  (define (escape str specials)
    (if (needs-escape? str specials)
        (call-with-string-output-port
         (lambda (out)
           (string-for-each
            (lambda (c)
              (when (some? (memv c specials)) (put-char out #\%))
              (put-char out c))
            str)))
        str))

  ;; Does str have a char of specials?
  (define (needs-escape? str specials)
    (let ([n (string-length str)])
      (let loop ([i 0])
        (cond
          [(= i n) #f]
          [(some? (memv (string-ref str i) specials)) #t]
          [else (loop (+ i 1))]))))

  ;; The text U:M.OCC of an e name. who names the caller.
  (define (top-text who name)
    (match name
      [(core:e unit module occ)
       (string-append (escape unit unit-specials) ":"
                      (escape module module-specials) "."
                      (escape occ occ-specials))]
      [(core:l _ _) (error who "local name" name)]))

  ;; Raises unless n is an exact integer >= 0.
  (define (check-index who n)
    (unless (and (integer? n) (exact? n) (>= n 0))
      (error who "not an index" n)))

  ;; The variable of a top-level binding: U:M.OCC. name is an e name.
  ;; See Note [Mangled names].
  (define (top-symbol name)
    (string->symbol (top-text 'top-symbol name)))

  ;; The variable holding a constructor's record type: U:M.C%rtd. con
  ;; is the con's e name.
  (define (rtd-symbol con)
    (string->symbol (string-append (top-text 'rtd-symbol con) "%rtd")))

  ;; The k-th thunk code of top-level binder name: U:M.OCC%tK. k counts
  ;; from 0 per binder.
  (define (thunk-code-symbol name k)
    (check-index 'thunk-code-symbol k)
    (string->symbol
     (string-append (top-text 'thunk-code-symbol name) "%t" (number->string k))))

  ;; The variable of entry k of the strings table of module module of
  ;; unit unit: U:M.%sK. It holds the entry's address.
  (define (string-symbol unit module k)
    (check-index 'string-symbol k)
    (module-entry-symbol unit module "%s" k))

  ;; The variable of the k-th foreign-call procedure of module module
  ;; of unit unit: U:M.%fK.
  (define (foreign-symbol unit module k)
    (check-index 'foreign-symbol k)
    (module-entry-symbol unit module "%f" k))

  ;; The variable of the k-th foreign-call-dynamic procedure of module
  ;; module of unit unit: U:M.%dK.
  (define (dynamic-symbol unit module k)
    (check-index 'dynamic-symbol k)
    (module-entry-symbol unit module "%d" k))

  ;; The variable of the k-th label literal of module module of unit
  ;; unit: U:M.%lK. It holds the label's resolver (foreign-label).
  (define (label-symbol unit module k)
    (check-index 'label-symbol k)
    (module-entry-symbol unit module "%l" k))

  ;; U:M.SUFFIXK, a module-level variable with no occ.
  (define (module-entry-symbol unit module suffix k)
    (string->symbol
     (string-append (escape unit unit-specials) ":" (escape module module-specials)
                    "." suffix (number->string k))))

  ;; The variable of an l name in generated code: OCC%N. Unique within
  ;; its entry, as the serial is.
  (define (local-symbol name)
    (match name
      [(core:l occ serial)
       (check-index 'local-symbol serial)
       (string->symbol
        (string-append (escape occ local-specials) "%" (number->string serial)))]
      [(core:e _ _ _) (error 'local-symbol "external name" name)]))

  ;;; Decoders
  ;;; Each one gives back the name its encoder took, or none when the
  ;;; symbol is not of its form.

  ;; Text read up to end: the unescaped text and where reading stopped.
  (define-record-type cut
    (fields text end)
    (sealed #t))

  ;; Reads s from i up to to. Takes `%c` with c in allowed as c, and any
  ;; other char raw. Stops at to, at a raw char where stop? holds, and at
  ;; a `%` that is not followed by a char of allowed.
  (define (scan s i to allowed stop?)
    (let-values ([(out get) (open-string-output-port)])
      (let loop ([i i])
        (cond
          [(= i to) (make-cut (get) i)]
          [else
           (let ([c (string-ref s i)])
             (cond
               [(char=? c #\%)
                (cond
                  [(and (< (+ i 1) to) (some? (memv (string-ref s (+ i 1)) allowed)))
                   (put-char out (string-ref s (+ i 1)))
                   (loop (+ i 2))]
                  [else (make-cut (get) i)])]
               [(stop? c) (make-cut (get) i)]
               [else
                (put-char out c)
                (loop (+ i 1))]))]))))

  ;; The index of the last raw `.` in s from i, or none. Also none when
  ;; a `%` ends s.
  (define (last-raw-dot s i)
    (let ([n (string-length s)])
      (let loop ([i i] [dot none])
        (cond
          [(= i n) dot]
          [(char=? (string-ref s i) #\%)
           (if (< (+ i 1) n) (loop (+ i 2) dot) none)]
          [(char=? (string-ref s i) #\.) (loop (+ i 1) (some i))]
          [else (loop (+ i 1) dot)]))))

  (define (never c) #f)

  (define (colon? c) (char=? c #\:))

  ;; A top-level form, read: the e name and the suffix (the text after
  ;; its `%`), none when there is none.
  (define-record-type top-parts
    (fields name suffix)
    (sealed #t))

  ;; Reads U:M.OCC with an optional suffix. none when sym is not of
  ;; that shape. See Note [Mangled names].
  (define (parse-top sym)
    (let* ([s (symbol->string sym)]
           [n (string-length s)]
           [u (scan s 0 n unit-specials colon?)]
           [j (+ (cut-end u) 1)])
      (cond
        [(or (= (cut-end u) n) (not (colon? (string-ref s (cut-end u))))) none]
        [(last-raw-dot s j)
         => (lambda (dot)
              (let* ([m (scan s j dot module-specials never)]
                     [o (scan s (+ dot 1) n occ-specials never)]
                     [name (core:make-e (cut-text u) (cut-text m) (cut-text o))])
                (cond
                  [(not (= (cut-end m) dot)) none]
                  [(= (cut-end o) n) (some (make-top-parts name none))]
                  [else
                   (let ([suffix (substring s (+ (cut-end o) 1) n)])
                     (if (string-has-char? suffix #\%)
                         none
                         (some (make-top-parts name (some suffix)))))])))]
        [else none])))

  ;; Does str have c in it?
  (define (string-has-char? str c)
    (needs-escape? str (list c)))

  ;; Is str a number as number->string writes it: digits, no leading 0?
  (define (index-text? str)
    (let ([n (string-length str)])
      (and (> n 0)
           (or (= n 1) (not (char=? (string-ref str 0) #\0)))
           (not (exists (lambda (c) (not (char<=? #\0 c #\9))) (string->list str))))))

  ;; The e name of a top symbol (top-symbol), or none.
  (define (decode-top sym)
    (let ([p (parse-top sym)])
      (cond
        [(not p) none]
        [(top-parts-suffix p) none]
        [else (some (top-parts-name p))])))

  ;; The con name of a record type symbol (rtd-symbol), or none.
  (define (decode-rtd sym)
    (let ([p (parse-top sym)])
      (cond
        [(not p) none]
        [(rtd-suffix? (top-parts-suffix p)) (some (top-parts-name p))]
        [else none])))

  ;; Is suffix (an opt) the text "rtd"?
  (define (rtd-suffix? suffix)
    (and suffix (string=? suffix "rtd")))

  ;; The binder name and k of a thunk code symbol
  ;; (thunk-code-symbol), or none.
  (define (decode-thunk-code sym)
    (let ([p (parse-top sym)])
      (cond
        [(not p) none]
        [(thunk-suffix-k (top-parts-suffix p))
         => (lambda (k) (some (pair (top-parts-name p) k)))]
        [else none])))

  ;; K when suffix (an opt) is tK, else none.
  (define (thunk-suffix-k suffix) (letter-suffix-k suffix #\t))

  ;; K when suffix (an opt) is the char c then K, else none.
  (define (letter-suffix-k suffix c)
    (cond
      [(not suffix) none]
      [(and (> (string-length suffix) 1) (char=? (string-ref suffix 0) c))
       (let ([k (substring suffix 1 (string-length suffix))])
         (if (index-text? k) (some (index-text->number k)) none))]
      [else none]))

  ;; The number of an index-text? string.
  (define (index-text->number str)
    (let ([k (string->number str)])
      (assert k)
      k))

  ;; The module, as an e name with an empty occ, and k of a string
  ;; symbol (string-symbol), or none. The same shape as
  ;; decode-thunk-code.
  (define (decode-string sym) (decode-module-entry sym #\s))

  ;; The module and k of a foreign symbol (foreign-symbol), or none.
  ;; As decode-string.
  (define (decode-foreign sym) (decode-module-entry sym #\f))

  ;; The module and k of a dynamic symbol (dynamic-symbol), or none.
  ;; As decode-string.
  (define (decode-dynamic sym) (decode-module-entry sym #\d))

  ;; The module and k of a label symbol (label-symbol), or none. As
  ;; decode-string.
  (define (decode-label sym) (decode-module-entry sym #\l))

  ;; The module and k of U:M.%cK (module-entry-symbol), or none.
  (define (decode-module-entry sym c)
    (let ([p (parse-top sym)])
      (cond
        [(not p) none]
        [(letter-suffix-k (top-parts-suffix p) c)
         => (lambda (k)
              (match (top-parts-name p)
                [(core:e _ _ occ)
                 (if (string=? occ "") (some (pair (top-parts-name p) k)) none)]
                [(core:l _ _) none]))]
        [else none])))

  ;; The l name of a local symbol (local-symbol), or none.
  (define (decode-local sym)
    (let* ([s (symbol->string sym)]
           [n (string-length s)]
           [o (scan s 0 n local-specials
                    (lambda (c) (or (char=? c #\.) (char=? c #\:))))]
           [i (cut-end o)]
           [serial (substring s (min (+ i 1) n) n)])
      (cond
        [(not (< i n)) none]
        [(not (char=? (string-ref s i) #\%)) none]
        [(index-text? serial)
         (some (core:make-l (cut-text o) (index-text->number serial)))]
        [else none])))

  ;;; Primops
  ;;; See Note [Primop names].

  (define primop-specials (string->list "=_><*/-+"))

  ;; Is c an ASCII letter or digit, or one of primop-specials?
  (define (primop-char? c)
    (or (char<=? #\a c #\z) (char<=? #\A c #\Z) (char<=? #\0 c #\9)
        (some? (memv c primop-specials))))

  ;; The runtime procedure of the primop with occ occ ("+#"):
  ;; prim:+^. Raises on an occ that is empty or has another char.
  (define (primop-symbol occ)
    (unless (and (> (string-length occ) 0)
                 (for-all (lambda (c) (or (char=? c #\#) (primop-char? c)))
                          (string->list occ)))
      (error 'primop-symbol "not a primop occ" occ))
    (string->symbol
     (string-append "prim:"
                    (list->string
                     (map (lambda (c) (if (char=? c #\#) #\^ c)) (string->list occ))))))

  ;; The occ of a primop symbol (primop-symbol), or none.
  (define (decode-primop sym)
    (let* ([s (symbol->string sym)]
           [n (string-length s)])
      (if (and (> n 5) (string=? (substring s 0 5) "prim:"))
          (let ([cs (string->list (substring s 5 n))])
            (if (for-all (lambda (c) (or (char=? c #\^) (primop-char? c))) cs)
                (some (list->string (map (lambda (c) (if (char=? c #\^) #\# c)) cs)))
                none))
          none)))

  ;;; RTS entries
  ;;; See Note [RTS names].

  ;; Is c an ASCII letter or digit, or `_`?
  (define (label-char? c)
    (or (char<=? #\a c #\z) (char<=? #\A c #\Z) (char<=? #\0 c #\9) (char=? c #\_)))

  ;; The runtime procedure of the RTS entry with label label
  ;; ("stg_paniczh"): rts:stg_paniczh. Raises on a label that is empty
  ;; or has another char.
  (define (rts-symbol label)
    (unless (and (> (string-length label) 0)
                 (for-all label-char? (string->list label)))
      (error 'rts-symbol "not an RTS label" label))
    (string->symbol (string-append "rts:" label)))

  ;;; capi stubs
  ;;; See Note [capi names].

  ;; str z-encoded, as GHC's zEncodeString but with no tuple case and
  ;; no leading-digit escape (Note [capi names]).
  (define (z-encode str)
    (call-with-string-output-port
     (lambda (out)
       (string-for-each (lambda (c) (put-string out (z-char c))) str))))

  ;; The z-encoding of one char.
  (define (z-char c)
    (cond
      [(char=? c #\z) "zz"]
      [(char=? c #\Z) "ZZ"]
      [(or (char<=? #\a c #\z) (char<=? #\A c #\Z) (char<=? #\0 c #\9)) (string c)]
      [else
       (let ([p (assv c z-pairs)])
         (if p
             (snd p)
             (let ([hex (string-downcase (number->string (char->integer c) 16))])
               (string-append "z" (if (char<=? #\0 (string-ref hex 0) #\9) "" "0")
                              hex "U"))))]))

  (define z-pairs
    (list (pair #\( "ZL") (pair #\) "ZR") (pair #\[ "ZM") (pair #\] "ZN")
          (pair #\: "ZC") (pair #\& "za") (pair #\| "zb") (pair #\^ "zc")
          (pair #\$ "zd") (pair #\= "ze") (pair #\> "zg") (pair #\# "zh")
          (pair #\. "zi") (pair #\< "zl") (pair #\- "zm") (pair #\! "zn")
          (pair #\+ "zp") (pair #\' "zq") (pair #\\ "zr") (pair #\/ "zs")
          (pair #\* "zt") (pair #\_ "zu") (pair #\% "zv")))

  ;; The C name of the k-th capi entry of unit:module:
  ;; vhc_capi_<zU>_<zM>_<K>.
  (define (capi-c-name unit module k)
    (check-index 'capi-c-name k)
    (string-append "vhc_capi_" (z-encode unit) "_" (z-encode module) "_"
                   (number->string k)))

  ;; The C name of the slot of the k-th foreign export of unit:module:
  ;; vhc_export_<zU>_<zM>_<K>.
  (define (export-slot-name unit module k)
    (check-index 'export-slot-name k)
    (string-append "vhc_export_" (z-encode unit) "_" (z-encode module) "_"
                   (number->string k)))

  ;;; Layout
  ;;; See Note [Object layout].

  ;; Raises unless part (a unit or a module) is one path component.
  (define (check-part who part)
    (when (or (string=? part "") (string=? part ".") (string=? part "..")
              (string-has-char? part #\/))
      (error who "not a path component" part)))

  ;; The key of the module unit:mname in a string table (the
  ;; backend's caches and the compile order). A NUL can't be in a
  ;; unit.
  (define (module-key unit mname)
    (string-append unit "\x0;" mname))

  ;; GHC's root main, main::Main.main (D195). GHC puts it in unit main
  ;; whatever the module's unit (its rOOT_MAIN), so cabal's exe units
  ;; have it too. It is no binder of the iface, and the lint lets any
  ;; module define it.
  (define root-main-name (core:make-e "main" ":Main" "main"))

  ;; Is name root-main-name?
  (define (root-main? name)
    (match name
      [(core:e u m occ)
       (and (string=? u "main") (string=? m ":Main") (string=? occ "main"))]
      [(core:l _ _) #f]))

  ;; The directory of unit's compiled modules: <out>/<unit>.
  (define (unit-dir out unit)
    (check-part 'unit-dir unit)
    (string-append out "/" unit))

  ;; The backend interface of a module: <out>/<unit>/<module>.vbi.
  (define (iface-path out unit module)
    (check-part 'iface-path unit)
    (check-part 'iface-path module)
    (string-append out "/" unit "/" module ".vbi"))

  ;; The Chez object of a module: <out>/<unit>/<module>.so.
  (define (object-path out unit module)
    (check-part 'object-path unit)
    (check-part 'object-path module)
    (string-append out "/" unit "/" module ".so"))

  ;; The C stub of a module: <out>/<unit>/<module>.capi.c.
  (define (capi-path out unit module)
    (check-part 'capi-path unit)
    (check-part 'capi-path module)
    (string-append out "/" unit "/" module ".capi.c")))
