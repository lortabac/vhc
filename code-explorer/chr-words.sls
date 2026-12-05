;;; The words of YCHR's dialect that a page classes and a declaration parser
;;; reads (spec §6.1, §6.2): the sixteen a directive may head with, the six
;;; of those §6.2 gives a row, the nine word operators of the dialect, and the
;;; seven reserved names a goal may be.
;;;
;;; The code reads the spellings from here and nowhere else: a page classes
;;; all sixteen and a declaration parser reads six, so a test keeps the
;;; second set inside the first and the two cannot drift apart in silence.
;;; See Note [Which words are directives] for where the words come from, and
;;; Note [The reserved names] for the seven.
(library (code-explorer chr-words)
  (export directive-word? declaring-directive-word? module-word? keyword-word?
          reserved-name?)
  (import (chezscheme) (vhc std))

  #| Note [Which words are directives]

  Two sources, both read at the pin `YCHR f425e2a4`:

  - `src/YCHR/Internal/Parser.hs`'s `builtinOps`, whose fourteen prefix
    words at priority 1180 are reserved: `atomP` refuses a word the table
    holds, so none of them can be a name.
  - the same table and `libraries/prelude.chr`, for the nine keywords: `fun`
    and `end` are reserved there, `is`, `when`, `requiring` and `refining`
    are infix, and the prelude declares three more as operators of its own
    with `op(400, yfx, …)`. Those last are valid atoms to YCHR's parser and
    operator words in practice; the page classes them as keywords (§6.1's
    bullet, T01's correction).

  `module` and `use_module` are in neither table: they are ordinary atoms
  that make a directive only by standing after `:-` (§6.2). They are in the
  sixteen because §6.2 gives them a row, and in the six as well: `module`
  names the module and `use_module` brings names in, which is what T03's
  declaration parser reads.

  These predicates take a name, quotes off (atom-name's one rule, §6.2), and
  whether a quoted atom may be one is the caller's decision:

  - a directive word is: YCHR drops the quotes when it builds an `Atom`, so
    `'chr_type'(T)` is the directive `chr_type(T)`, and (code-explorer
    chr-decl) compares the unquoted name — which is why a position it finds
    can fall on a quoted atom (Note [A declaration is a position, too] there);
  - a keyword word is not: `'fun'(X)` is a *term* named `fun`, not the
    keyword, so (code-explorer chr-markup)'s `atom-kind` asks its `quoted?`
    before it asks `keyword-word?` (§6.1).

  T02b had it the other way for the directive words as well; no tracked file
  writes a quoted head, so no page moved.

  The YCHR a run has installed is not always the pin: `builtinOps` and the
  prelude's `op` declarations are the same at the commits seen so far, so
  these lists hold either way, and a `make explorer` pin warning is no
  syntax change (D26).
  |#

  #| Note [The reserved names]

  §6.3's miss rule keeps a goal plain text when it is a built-in. Seven
  names are built in by being reserved: no `:- module` list of the run
  declares them, and no list file holds them.

  Six of them are in YCHR's `reservedSymbolSet` (`src/YCHR/Internal/Rename/
  Types.hs` at the pin), the names its renamer never resolves as a name of
  the module: `true`, `tell`, `quote`, `get_field`, `set_field`,
  `new_record`.

  The seventh, `false`, is the prelude's other constructor of `bool`
  (`libraries/prelude.chr`). No `name/arity` entry of that header carries it:
  `type(bool/0)` does, and §6.2 gives a `type(T/N)` entry the type with its
  constructors. So the prelude's list holds neither.

  The other six of `reservedSymbolSet` are no name here. `=` and `is` are
  operators, `->` and `;` are tokens of their own, and `fun` is one of the
  nine keywords above. `$call` is the name the prelude's own bodies compile
  to, and no source of the run writes one. `|`, `$compound` and `$atom` are
  in YCHR's macro head table (`reservedMacroHeadNames`), not in this set:
  `|` is a token, and the other two are names no source writes.

  A name here is matched alone, with no arity: `tell` takes as many arguments
  as the goal writes, and `quote` one.
  |#

  ;;; The directives

  ;; The sixteen words a `:-` sentence may head with, sorted.
  (define directive-words
    '("chr_constraint" "chr_type" "class" "constraint_use" "extend_class"
      "extend_class_type" "extend_function" "function" "inline" "macro"
      "macro_decls" "module" "opaque_type" "open_class" "open_function"
      "use_module"))

  ;; The six §6.2 gives a row, sorted.
  (define declaring-directive-words
    '("chr_constraint" "chr_type" "function" "module" "opaque_type"
      "use_module"))

  ;;; The keywords

  ;; The nine word operators and keywords of the dialect, sorted.
  (define keyword-words
    '("div" "end" "fun" "is" "mod" "refining" "rem" "requiring" "when"))

  ;;; The reserved names

  ;; The seven names a goal may be that no declaration of the run claims,
  ;; sorted (Note [The reserved names]).
  (define reserved-names
    '("false" "get_field" "new_record" "quote" "set_field" "tell" "true"))

  ;;; The predicates

  ;; Is name one of the sixteen a directive heads with?
  (define (directive-word? name)
    (some? (memp (lambda (word) (string=? word name)) directive-words)))

  ;; Is name one of the six §6.2's table declares, and so one T03 parses?
  (define (declaring-directive-word? name)
    (some? (memp (lambda (word) (string=? word name)) declaring-directive-words)))

  ;; Is name the word a `:- module(...)` directive heads with? The header's
  ;; own word: `module` is in no operator table, so it is an atom that makes a
  ;; directive by standing after `:-` (§6.2).
  (define (module-word? name) (string=? name "module"))

  ;; Is name one of the nine word operators and keywords of the dialect?
  (define (keyword-word? name)
    (some? (memp (lambda (word) (string=? word name)) keyword-words)))

  ;; Is name one of the seven reserved names (Note [The reserved names])?
  (define (reserved-name? name)
    (some? (memp (lambda (word) (string=? word name)) reserved-names))))
