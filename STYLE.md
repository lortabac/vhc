# Scheme Style Guide

Scheme conventions for VHC. Most rules are defaults with a reason, not laws.
Breaking one is fine when there's a reason, but write the reason down (a
comment or a `Note`). The rules that come from the checker are not
negotiable: the code is rejected.

The compiler is written in Chez Scheme, in the subset that the
Scheme-checker accepts (`docs/spec.md` §2.3). Many rules below exist to keep
the code inside that subset, so the checker can do its job. The runtime is
excluded from checking (or opt-in), and may break the checker rules where it
has to.

Test programs (`tests/**/*.ss`) and their support libraries
(`tests/*.sls`, like the harness) are never checked. Only the formatting,
naming and comment rules apply to them, not the ones that exist for the
checker. The sample corpus (`tests/sample/`) is checked code: all rules
apply.

The checker's rules are in `docs/spec.md` §2.3; how to run it is in
`docs/checker.md`.

## Simplicity over cleverness

Prefer direct, easy-to-read code over abstractions for needs we don't have
yet. If DRY would make code much harder to follow,
accept some duplication.

The test: can a reader new to the library follow the code without chasing
several layers of indirection? Three similar lines side by side beat a clever
higher-order helper nobody will use again.

Scheme makes cleverness cheap. Stay away from it:

- **No new macros.** Write a function. Every project macro needs its own
  typing rule in the checker, so a macro is a change to the tooling, not to
  one file. The few we have (`match`, …) are enough until proven otherwise.
- **No `call/cc`, `dynamic-wind` or `eval`** in compiler code. They belong to
  the runtime, and to the pieces whose job is to evaluate code (REPL,
  Template Haskell).
- **No `apply` on data.** `(apply f args)` is for forwarding a list to a
  function with a rest parameter. The checker accepts nothing else. A rest
  parameter is a list, so its elements have one type: a wrapper around
  `format` or `error` can't take mixed arguments. Format the message at the
  caller.

## Write for the checker

The checker infers types, ML style. There are no signatures to write, but the
code has to be typeable:

- **A variable has one type.** Don't reuse a name for a string and later for
  a symbol.
- **Lists are homogeneous.** A list is "many of the same thing". For "one of
  each" use a record. `(list name arity span)` as a poor man's struct doesn't
  typecheck, and `cadr`/`caddr` on it is unreadable anyway.
- **`if` wants a boolean.** Scheme treats everything but `#f` as true. We
  don't: write `(null? xs)`, `(pair? xs)`, `(> n 0)`. The only exception is
  `opt` (below).
- **Both arms of an `if` have the same type**, and there's always an `else`
  arm. `(if c x)` returns a useless "void" value when `c` is false, and the
  checker rejects it. For a side effect on one branch use `when` or `unless`:
  their value is `void`, so don't use it.
- **`cond` and `case` end with `else`.** Without it they also fall through
  to void, and the checker rejects them.
- **No `any`** unless the value really is untyped. `any` is an opaque type:
  the only way in and out is `unsafe-cast` from `(vhc std)`, and each call
  is a hole in the checking.
- **Only top-level functions are polymorphic**, and not inside their
  own recursive group. There a function has one type, and the calls
  in the group fix it for every caller. If the group needs it at two
  types (say, building two kinds of node), return the parts and let
  each caller build its node. A local helper (`let`, internal
  `define`, named `let`) has one type. If you need it at two types,
  move it to the top level.
- **Only the listed forms.** The checker rejects a form it doesn't know
  (`do`, `define-syntax`, `delay`, …) and a name it has no type for.
- **Quote is data, quasiquote is generated code.** A quote is typed like
  the data it builds: `'foo` is a symbol, `'(+ - *)` a list of symbols,
  `'((a . 1) (b . 2))` a list of pairs. Mixed elements are rejected, and
  `'((a 1 2))` is one of them: build an alist of lists with `pair`. A
  quasiquote always builds a `datum`, an opaque s-expression, even with no
  unquote in it. An empty `datum` is `` `() ``: `'()` is a list. Use it in
  codegen only. Don't build compiler data with it, and don't take a `datum`
  apart to recover information: keep it in a typed value until the last
  step. A codegen helper takes a `datum`: pass a symbol as `` `,name ``.
  The `datum-…` readers of `(vhc std)` are for code that reads
  s-expressions from a file (sources, schemas).

If the checker rejects code that looks right, fix the code or the checker.
Don't hide the code behind `unsafe-cast`.

## Make invalid states unrepresentable

Let the types carry the invariants, as far as the checker allows. Scheme
tradition goes the other way: tagged lists, symbols as flags,
`#f` or `'()` meaning three different things. Don't.

- A choice between cases is a **sum type**, checked by `match`. Not a symbol
  (`'strict` / `'lazy`): to the checker all symbols are one type, so a typo
  or a missing case goes unnoticed. An enumeration is a sum type whose
  constructors have no arguments. In the generated library such a
  constructor is a plain value, `C`, with a predicate `C?`.
- No boolean arguments whose meaning you can't read at the call site.
  `(lower e #t #f)` says nothing. Use an enumeration.
- No tagged lists or vectors as data (`'(app f x)`, `(vector 'app f x)`).
  Use a constructor.
- No sentinel values (`-1`, `'none`, `""`). Use `opt`, or a constructor.

This rule gives way to *Simplicity over cleverness*. When a precise encoding
costs more than it protects, use a looser type and a comment that names the
invariant.

## Data types

There are two ways to define a type (spec §2.3, D71).

**`chr_type`**, with the Scheme library generated by `ychr scheme-types`.
Required for every sum type, every type with parameters, and every type
shared between components (AST, Core, IR, interfaces, diagnostics). The
generated names are fixed: `make-C`, `C?`, `C-field`, `C-with-field`, and
`T-type?` for the whole type. A constructor with no arguments is the plain
value `C`, with no `make-C`. Label the fields: without labels the accessors
are `C-1`, `C-2`, …

**`define-record-type`**, for a record with one constructor and no type
parameters that is not shared between components:

```scheme
(define-record-type job
  (fields id deps (mutable state))
  (sealed #t))
```

- Use the short form above, so the names are the standard ones: `make-job`,
  `job?`, `job-id`, `job-state-set!`. The checker only accepts the clauses
  `fields`, `sealed` and `nongenerative`.
- No `parent`: the checker has no subtyping. `(sealed #t)` then costs
  nothing and makes `job?` cheaper. The untyped runtime (`--no-types`)
  may use `parent`, with a parent record defined above in the same
  library (docs/checker.md).
- Fields are immutable by default. Mark `mutable` only the ones that need it.
- Define records at the top level of a library. Inside a function, each call
  would create a new type, and the checker rejects it.

Prefer records over pairs and lists for product types. Field names document
the code. Pairs are fine for structural things: an association list, a local
zip. To the checker a pair is not a list: build it with `pair` and read it
with `fst` and `snd`, from `(vhc std)`. `cons`, `car` and `cdr` are for lists
only.

```scheme
(define env (list (pair 'x 1) (pair 'y 2)))  ; list(pair(symbol, number))
(define env2 '((x . 1) (y . 2)))             ; the same type
(let ([p (assq 'x env)])
  (if p (snd p) 0))
```

Since accessors carry the type name (`job-id`), keep type and constructor
names short. No extra prefix on field names.

## Pattern matching

Take a sum type apart with `match`, not with a chain of predicates:

```scheme
;; No: the checker can't tell if a case is missing.
(cond
  [(var? e) …]
  [(app? e) …]
  [else …])
```

```scheme
;; Yes.
(match e
  [(core:var v) …]
  [(core:app (core:var f) arg) …]  ; patterns nest
  [(core:app _ arg) …]             ; _ skips a field
  [(core:unit) …])                 ; no fields: still in parens
```

Fields are matched by position, not by label. A bare name is always a
variable, never a constructor: that's why `(core:unit)` needs its parens.

Exhaustiveness is checked on `match` only. The checker also rejects a clause
that can never match. A catch-all is `[else …]`, as the last clause. Avoid it
when listing the constructors is feasible: when someone adds a constructor,
the checker should point at every `match` that needs a new case.

Plain accessors are for a type with one constructor. On a type with several,
the checker has no type for them: they don't check the constructor, and
would read a wrong field.

A bare constructor name in a pattern is rejected, so a forgotten pair of
parens can't turn into a variable that matches everything.

`match` also takes lists and pairs apart, and checks that no case is
missing:

```scheme
(match bindings
  [() …]
  [(cons (pair name ty) rest) …])
```

There is no `(list a b)` pattern: nest `cons`. `null?` with `car` and `cdr`
is still fine for a simple loop.

## `#f` as "nothing"

A value that may be missing is an `opt`: the value or `#f`. This is what
`memq`, `assq`, `find`, `string->number` and friends return. For a table,
use `(hashtable-lookup h k)` from `(vhc std)`, not `hashtable-ref` with a
`#f` default.

Your own function returns one with `some` and `none` (also from `(vhc std)`).
A bare `#f` is a boolean, so it doesn't work there:

```scheme
(define (find-binding name bs)
  (cond
    [(null? bs) none]
    [(eq? (binding-name (car bs)) name) (some (car bs))]
    [else (find-binding name (cdr bs))]))
```

The checker narrows the type only when you test a **variable**. Testing
anything else is fine, but narrows nothing. Bind first, then test:

```scheme
(let ([ty (env-lookup env name)])
  (if ty
      (instantiate ty)
      (unbound-error name)))
```

Narrowing works through `if`, `when`, `unless`, `cond`, `and`, `or` and `not`.
In a `cond`, a clause knows the earlier tests failed, so
`(cond [(not ty) …] [else (instantiate ty)])` works. `(or x default)` works
too, and so does `cond`'s `=>`. `(assert ty)` narrows `ty` for the rest of
the body. A variable that is `set!` is never narrowed.

A few things to know:

- `(unless b (error …))` doesn't narrow `b` for what follows. Write
  `(let ([b (or (assq k env) (error …))]) (snd b))`, or `(assert b)`.
- `(and p (snd p))` is rejected when `snd p` is not a boolean or an `opt`:
  the result may be `#f`. Write `(and p (some (snd p)))`.
- A predicate must return a boolean: `(filter (lambda (x) (memq x live)) xs)`
  is rejected. Use `some?` from `(vhc std)`: `(some? (memq x live))`.
- Where the test holds, `x` has the inner type, not the `opt`. To
  pass it on as an `opt`, wrap it again: `(loop (some x))`, not
  `(loop x)`.

A function that only tests its argument takes a boolean:
`(define (opt->list x) (if x (list x) '()))` is inferred as taking a `bool`,
and the error shows up at the caller. Helpers that work on any `opt` go in
`(vhc std)`.

The same goes for any value you test and then use at no particular
type, like the result of a function passed in:
`(let ([r (f x)]) (if r (cons r acc) acc))` makes `f` return a
`bool`. Keep the `opt` with `=>`:
`(cond [(f x) => (lambda (r) (cons r acc))] [else acc])`. For a test
on something that is not a variable, like `(car xs)`, write
`(some? (car xs))`.

Don't put a value that can be `#f` in an `opt` (an optional boolean): you can't
tell "missing" from "false". The checker rejects an `opt` of a `bool`, an
`opt`, a `datum` or an `any` when it sees one, but it can't see inside a
polymorphic function. Use a sum type. For a table used as a set, test with
`hashtable-contains?`.

## Errors as data

Problems the user can hit (a parse error, a type error, a missing file) are
**diagnostics**: values of a `chr_type`, returned or collected by the phase.
The caller decides what to do with them. Don't `raise` them and don't print
them from the middle of a phase.

Keep `error` and `assert` for truly unexpected failures: broken invariants,
impossible cases. The first argument of `error` is the name of the function,
as a symbol:

```scheme
(error 'lower-alt "unboxed sum without a tag" alt)
```

Don't use `guard` for control flow. Catch conditions only at the edges (the
driver, a worker's main loop). `raise` only conditions (`error` and `assert`
make them): the checker rejects raising anything else.

## State and mutation

Functional by default. Compiler passes take a value and return a new one.

Mutation is fine when it's local and it pays: a counter for fresh names, a
hash table filled by one pass, an accumulator in a loop. Rules:

- A function that mutates one of its arguments, or state that outlives the
  call, has a name ending in `!`.
- No mutable global state: no top-level variable that is `set!` (Chez
  refuses to export one anyway), and no top-level hash table or box either.
  State belongs to a record that is created by whoever starts the work (a
  session, a pass) and passed down. The counter for fresh names lives there
  too. For context that many functions read, a parameter is fine
  (`make-parameter`, set with `parameterize`, never by calling it with an
  argument: the checker rejects it).
- **Arguments are not evaluated left to right.** Chez picks the order, for
  the arguments of a call and for the bindings of a `let`. So
  `(list (next-token! p) (next-token! p))` may read the tokens backwards.
  When order matters, bind with `let*`, one effect per binding.
- **`map` has no order either.** Chez's `map` may call its function on the
  elements in any order. `for-each` goes left to right. For a loop with
  effects (reading tokens, counting, printing) use `for-each`, `fold-left`,
  `let*` or a named `let`.
- **Hash tables have no order.** `hashtable-keys` and friends return the
  entries in an order that can change from run to run. Never let it reach
  the output (generated code, interfaces, diagnostics): sort, or keep a list
  next to the table.
- Treat pairs, strings and literal constants as immutable: no `set-car!`,
  `string-set!`, or mutation of anything that came from a `quote`.
- A mutable field in a `chr_type` is a field of type `box`.
- A library's top level only defines things. No work at load time: no
  output, no file access, no filling of tables with side effects.

## Naming

- `kebab-case`, lower case, whole words: `binding-group`, not `bndGrp`.
- Predicates end in `?`: `strict?`, `empty-env?`. This includes boolean
  variables and fields.
- Functions with side effects on state end in `!` (see above).
- Conversions are `a->b`: `name->string`, `core->ir`.
- Constructors are `make-x`, accessors `x-field`. These names are taken by
  the record definition, so a function that builds an `x` with some work
  gets a verb (`parse-x`, `lower-x`) or `y->x`.
- Parameters are `current-x`, as in Chez (`current-output-port`). No
  `*earmuffs*`.
- No `$` or `%` prefixes. `$name` is how Chez names its internals.
- The only loop of a function is called `loop`. If there are two, give them
  real names.
- **Don't shadow primitives.** Scheme lets you call an argument `list`,
  `string`, `length` or `vector`, and then the function is gone in that
  scope. Use `xs`, `names`, `str`, `len`, `vec`. The checker rejects a
  variable named like a form (`when`, `match`, `else`), a constructor, or a
  primitive it has a special rule for (`not`, `error`, `apply`, …).

## Functions and control flow

- `(define (f x) …)`, not `(define f (lambda (x) …))`.
- Local helpers are internal `define`s at the top of the body. Definitions
  come before expressions; Chez rejects a `define` after an expression.
  They are evaluated in order, so a definition's value can't use a later
  one (calling a later function from inside a function body is fine).
  Don't nest helpers more than one level: move them to the top level of the
  library and don't export them.
- `let` for independent bindings, `let*` when one needs the previous one.
  `letrec` only when internal `define` doesn't fit.
- `cond` instead of nested `if`s. `case` to dispatch on literal numbers or
  characters.
- Loops: `map`, `for-each`, `fold-left`, `filter` when the loop is that
  simple (`map` only when order doesn't matter); a named `let` otherwise.
  No `do` loops. Mind the argument order: `fold-left` calls `(f acc x)`,
  `fold-right` calls `(f x acc)`.
- Integer division is `quotient` and `remainder` (or `div` and `mod`).
  `(/ 1 2)` is the exact fraction `1/2`, not `0`.
- **Plain recursion is fine.** Chez grows the stack on the heap, so a
  non-tail-recursive walk over a ten-million-element list just works. Don't
  rewrite a clear recursion into accumulate-and-`reverse` to save stack. Do
  it only where it's measurably faster.
- Optional arguments: `case-lambda`, with one or two extra clauses at most.
  More than that needs an options record. Avoid rest arguments except for
  real variadic functions.
- Multiple values (`values`, `let-values`) are fine for a helper that
  returns two or three things to a nearby caller. When the group travels
  further, make it a record. Multiple values can't be stored or passed
  through a generic function: the checker rejects it. A helper that
  always raises still returns one value, so it can't be an arm next to
  `values`. Call `error` there and let the helper build the message:
  `(error 'who (bad-text …))`.

**Equality.** Pick the narrowest test that is right:

| Values | Test |
|---|---|
| symbols, booleans, `'()`, identity of a record | `eq?` |
| numbers | `=` |
| characters | `char=?` |
| strings | `string=?` |
| a number or a character, in generic code | `eqv?` |

Don't use `eq?` on numbers or strings: it compares identity, and the answer
depends on how the value was made. Avoid `equal?` on compiler data: it walks
whole structures, and two records with the same fields are *not* `equal?`.
Write an equality function for the type.

Lookups follow the same choice:

| Keys | List | Association list | Hash table |
|---|---|---|---|
| symbols | `memq` | `assq` | `make-eq-hashtable` |
| numbers, characters | `memv` | `assv` | `make-eqv-hashtable` |
| strings | `memp` with `string=?` | `assp` with `string=?` | `(make-hashtable string-hash string=?)` |
| anything else | `memp`, `find`, `exists` | `assp` | `make-hashtable` with your hash and test |

`member` and `assoc` use `equal?`, so the warning above applies to them.
`case` compares with `eqv?`: it works on symbols, numbers and characters,
not on strings.

## Libraries

One R6RS library per file. The name follows the path: `(vhc core lint)` is
`vhc/core/lint.sls`. Programs and scripts are `.ss`.

Files are read as R6RS. Chez-only notation (`1+`, `#3%car`) is a read error
there, and we don't need it: don't add `#!chezscheme` to get it.

```scheme
;;; Core Lint: checks that a Core module is well formed.
(library (vhc core lint)
  (export
    ;; Checking
    lint-module lint-expr
    ;; Reporting
    lint-error->diagnostic)
  (import (chezscheme)
          (prefix (ychr ground-types core) core:)
          (vhc diagnostics))

  …)
```

- The export list is the library's public contract. Keep it small and group
  it with comments. Everything else is private: no need for a naming trick.
- Import `(chezscheme)` whole: we only target Chez.
- Always import generated type libraries whole, with `(prefix … x:)` (spec
  §10.2, D131). Their names clash with Chez (`make-error`, `error?`,
  `null?`) and with each other, and Chez rejects a clashing import. No
  `only`, `except` or `rename` on them: `match` needs `x:C?` next to
  `x:C`.
- Import other project libraries open when their names already say where
  they come from, with a prefix when names are generic. Use `only` and
  `except` sparingly, `rename` almost never.
- No import cycles: R6RS forbids them. A cycle means two libraries should be
  one, or a third one is missing.

## Mind compile times

VHC's goal is to compile fast, so the compiler's own code is on the hot path.
But measure before optimizing (spec §2), and let Chez do the low-level work.

- Watch for quadratic list code. `append`, `length`, `list-ref` and `memq`
  are linear: inside a loop over the same list they make it quadratic. Cons
  and `reverse` once, or use a vector or a hash table.
- Build strings through a port (`call-with-string-output-port`), not with
  `string-append` in a loop.
- Use generic arithmetic (`+`, `<`). `fx+`, `fl+` and friends only in a hot
  spot that a profile points at, with a comment.
- No unsafe operations by hand (a local `optimize-level 3`). Safety is a
  build setting.

## Documentation

Comment levels, by Lisp convention:

- `;;;` the header of a file or of a section;
- `;;` a comment on its own line, indented like the code;
- `;` a short remark at the end of a line.

Every exported definition gets a `;;` comment above it that says what it is
and, when it's not obvious, why it exists. There are no signatures to read,
so say what goes in and out when names don't make it clear. Don't restate
the code.

For decisions that span several definitions, use GHC-style notes:

```scheme
#| Note [Join points are found by lowering]

Core has no join construct. Lowering recognizes local functions that are
only used in saturated tail calls...
|#
```

Put a `Note [Title]` in one library and point to it from others:

```scheme
;; See Note [Join points are found by lowering] in (vhc backend lower).
```

Describe the code as it is now. How it got there doesn't matter. Short
history notes are OK, sparingly, to stop people from trying again something
that already failed or was rejected.

Don't commit commented-out code (`#;` or `#| |#`).

## Formatting

There is no formatter for Scheme that we can trust with comments, so this is
on the author. Use an editor that indents Lisp.

- Two spaces for a body (`define`, `let`, `lambda`, `when`, `match`, …).
  Arguments of a call line up under the first argument.
- Closing parentheses stay together at the end of the last line. Never on a
  line of their own.
- Square brackets for `let` bindings and for the clauses of `cond`, `case`
  and `match`. Parentheses everywhere else.
- One blank line between top-level definitions. No tabs.
- Keep lines to about 90 characters or less. A deeply nested expression that
  doesn't fit wants a `let` or a helper, not a narrower indent.

```scheme
;; The values of the names that are bound in env, in order.
(define (lookup-all names env)
  (let loop ([names names] [found '()])
    (cond
      [(null? names) (reverse found)]
      [else
       (let ([v (env-lookup env (car names))])
         (loop (cdr names)
               (if v (cons v found) found)))])))
```

## Natural language

Keep comments and docs simple, short and natural. No heavy AI style. Imagine
you're a lazy programmer who wants to minimize typing.
