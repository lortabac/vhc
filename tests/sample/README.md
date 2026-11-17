# The sample compiler

A toy compiler for "mini", a tiny Scheme-like language (the language is
described in a comment at the top of `chr/sample_core.chr`). It has four
phases, one library each:

    reader.sls -> rename.sls -> codegen.sls -> driver.sls

- `reader.sls`: top-level data to the AST. Bad forms are diagnostics.
- `rename.sls`: gives every binder a unique name, finds unbound names,
  wrong argument counts, duplicates, unused names.
- `codegen.sls`: AST to one Scheme datum.
- `driver.sls`: text in, code and diagnostics out. Also the command
  line of `run.ss`.
- `util.sls`: two small polymorphic helpers.
- `chr/sample_core.chr`: the AST types. YCHR generates a library from
  it; every phase imports it with `(prefix ... core:)`.

The sample is written to be checked by the Scheme-checker (spec §2.3).
It uses most features of §2.3. The table below says where; the end of
this file lists what it leaves out.
`make check` checks it, typed, with no diags (it is in `make ci`). It
also runs and has tests.

## How to run

    export YCHR_DIR=...       # your YCHR checkout (see build/.toolchain)
    make build                # first, if build/ is not there
    make test                 # all tests, including tests/unit/sample-*.ss
    make check                # the typed checker on checker/, tests/sample, vhc/
    scheme --libdirs ".::build/obj:build/gen:$YCHR_DIR/scheme::build/ychr-rt" \
           --libexts .sls --program tests/sample/run.ss --run tests/sample/inputs/fact.mini

`run.ss [--werror] [--run] [--max-diags N] FILE...` prints the generated
code and the diagnostics of each file, and with `--run` the value of the
code. Status: 0 if all is well, 1 if a file has errors, is missing, or
fails when it runs, 2 for bad usage.
Inputs and expected outputs are in `inputs/` (`FILE.mini`,
`FILE.expected`). `tests/unit/sample-coverage.ss` checks most syntactic
rows of the table below by reading the sources.

## Where each feature is used

Lines are for the current files. `reader`, `rename`, `codegen`,
`driver`, `util` are the `.sls` files here; `chr` is
`chr/sample_core.chr`.

### Schema and accessors

| Feature | Where |
|---|---|
| Nullary constructors; used as values | chr:62 (`op`), chr:101 (`ty`), chr:106 (`severity`); `core:hole` rename.sls:186, `core:error` reader.sls:272 |
| Nested types, labelled fields | chr:72 (`expr` has a `lit`), chr:95 (`program` has `def`s) |
| Parametric type `slot(A)` | chr:91; taken apart in rename.sls:290 (`rename-main!`), driver.sls:109 (`print-result`) |
| Fields `box`, `opt`, `symbol`, `list`, `int`, `string`, `bool` | chr:55 `int`, chr:56 `string`, chr:57 `char`, chr:58 `bool`, chr:59 `symbol`, chr:73 `box(int)`, chr:74 `list(expr)`, chr:76 `opt(symbol)` |
| `C?` | driver.sls:41 (`error-diag?`), driver.sls:45 (`promote`), codegen.sls:92 (`gen-prim`) |
| `T-type?` | rename.sls:302 (`rename-program!`) |
| `C-field` (one-constructor types) | driver.sls:41 `core:diag-severity`; rename.sls:253 `core:def-name`; rename.sls:305 `core:program-defs` |
| `C-with-field` | driver.sls:46 (`promote`); rename.sls:241 (`rename-local!`) |
| Generated library with `prefix` | all four phases, e.g. reader.sls:10 |
| `only` import (one) | driver.sls:18 |
| Exported polymorphic helper at two types | `count-if`: on `diag` driver.sls:118 (`print-result`), on `expr` codegen.sls:92 (`gen-prim`). `map-in-order`: on `datum` reader.sls:132 (`read-exprs!`), on `expr` rename.sls:193 (`rename-list!`) |

### The checked subset (forms)

| Form | Where |
|---|---|
| `define` (function, variable) | reader.sls:43 (`datum->list`), reader.sls:28 (`keywords`) |
| internal `define` | reader.sls:269, reader.sls:270 (`read-program`) |
| `lambda` | reader.sls:47 (`datum->list`) |
| `case-lambda`, optional argument | rename.sls:121 (`bind-local!`) |
| `let`, `let*` | reader.sls:54 (`form-head`), reader.sls:180 (`read-keyword-form!`) |
| `letrec` (in a `cond` arm) | driver.sls:154 (`parse-args`) |
| named `let` | reader.sls:77 (`name-problem`), rename.sls:133 (`duplicates`) |
| `let-values` | rename.sls:150 (`check-prim!`), codegen.sls:70 (`split-nums`) |
| `let*-values` | driver.sls:61 (`compile-data`) |
| `begin` (in an `if` arm) | driver.sls:221 (`run-main`) |
| `if` | reader.sls:49 (`datum->list`) |
| `cond` | reader.sls:44 (`datum->list`) |
| `case` on symbols, chars, numbers | reader.sls:171 (`read-keyword-form!`), reader.sls:65 (`name-char?`), rename.sls:56 (`arguments`) |
| `when`, `unless` | reader.sls:122 (`read-binder!`), rename.sls:143 (`check-unique!`) |
| `and`, `or` | reader.sls:59 (`define-form?`), reader.sls:63 (`name-char?`) |
| `set!` (a local) | rename.sls:281 (`unused-warnings`) |
| `quote` | reader.sls:28 (`keywords`) |
| `quasiquote` | codegen.sls:52 (`gen-call`) |
| `assert` | rename.sls:279 (`unused-warnings`) |
| `guard` | driver.sls:82 (`run-phases`), driver.sls:187 (`run-code`), driver.sls:195 (`read-text`) |
| `parameterize` | driver.sls:222 (`run-main`) |
| `define-record-type` (`fields`, `mutable`, `sealed`) | rename.sls:23 (`session`), driver.sls:37 (`result`) |
| Project macro `match` | every phase, e.g. rename.sls:97 (`value-ty`) |

### Rules of the table in §2.3

| Rule | Where |
|---|---|
| No overloading: `number` is one type; `eq?` | reader.sls:59 (`define-form?`), util.sls:12 (`count-if`) |
| `pair`, `fst`, `snd` | reader.sls:35 (`prim-ops`), reader.sls:49 (`datum->list`), rename.sls:263 (`bind-def!`), driver.sls:174 (`parse-args`) |
| An alist is a `list(pair)` | reader.sls:35 (`prim-ops`, built with `pair`), driver.sls:174 |
| `some`, `none`, `some?` | reader.sls:45 (`some`), reader.sls:49 (`none`, both in `datum->list`), reader.sls:40 (`keyword?`), driver.sls:141 (`flag?`) |
| One-armed forms: `void` | rename.sls:165 (`check-call!`, `(void)`), rename.sls:127 (`hashtable-set!`), driver.sls:183 (`for-each`, `display`) |
| `case` keys of one type | see `case` above |
| Mutation: `box`, `set-box!`, `unbox` | reader.sls:269 (`read-program`), rename.sls:189 (`rename-ref!`) |
| Mutation: hashtables | rename.sls:34 (`new-session`), rename.sls:127 (`bind-local-ty!`), rename.sls:226 (`hashtable-copy`) |
| Mutation: vector (read only) | codegen.sls:29 (`op-names`), codegen.sls:39 (`op-datum`) |
| Multiple values: `values`, `let-values` | rename.sls:72 (`op-info`), rename.sls:150, codegen.sls:66 (`split-nums`), reader.sls:293 (`read-program`) |
| `error` in an arm next to a `values` arm | codegen.sls:82 (`fold-args`) |
| Rest parameter, `apply` | rename.sls:44 (`strings->symbol`) |
| `(apply string-append ...)` | rename.sls:44 |
| `format`, `error` with irritants of mixed types | rename.sls:155 (`check-prim!`), rename.sls:300 (`rename-program!`), reader.sls:102 (`length-problem`) |
| Conditions: `message-condition?`, `display-condition` | driver.sls:86 (`run-phases`), driver.sls:187 (`run-code`), driver.sls:77 (`condition->string`) |
| Parameter: `make-parameter` (one argument) | driver.sls:29 (`current-werror?`), driver.sls:32 (`current-max-diags`) |
| Parameter called with no arguments | driver.sls:45 (`promote`), driver.sls:116 (`print-result`) |
| `parameterize` | driver.sls:222 (`run-main`) |

### Quote and quasiquote

| Kind | Where |
|---|---|
| `'sym` | reader.sls:59 (`define-form?`) |
| `'()` | reader.sls:129 (`read-params!`) |
| Quoted proper list (`list(symbol)`) | reader.sls:28 (`keywords`) |
| Quoted alist (`list(pair)`) | reader.sls:31 (`form-lengths`), driver.sls:123 (`flag-help`), driver.sls:128 (`number-defaults`) |
| Quoted vector, top level, read only | codegen.sls:29 (`op-names`) |
| Quasiquote with no unquote | codegen.sls:114 (`expr->datum`) |
| `,x` of number, string, char, bool | codegen.sls:45 to 48 (`gen-lit`) |
| `,x` of a symbol, inside a quote | codegen.sls:49 (`gen-lit`) |
| `,x` of a `datum` | codegen.sls:52 (`gen-call`, a helper that takes a datum) |
| `` `,name `` (symbol to datum) | codegen.sls:39 (`op-datum`), codegen.sls:102 (`expr->datum`) |
| `,@xs` | codegen.sls:54 (`gen-list`), codegen.sls:105 (`expr->datum`) |
| `,x` after a dot | codegen.sls:52 (`gen-call`) |
| `datum` readers: `datum-symbol`, `-number`, `-string`, `-char`, `-pair`, `-vector`, `-null?`, `-true?`, `-false?` | reader.sls:134 (`read-expr!`) |
| `get-datum/eof`, `eof-datum?` | driver.sls:54, driver.sls:55 (`read-data`) |

### Generalization

| Rule | Where |
|---|---|
| Generalized: a `define` of a lambda | util.sls:11 (`count-if`), driver.sls:137 (`lookup-option`, used at string and number: driver.sls:160, driver.sls:162) |
| Generalized: a quote with no vector | reader.sls:28 (`keywords`), driver.sls:128 (`number-defaults`) |
| Not generalized: a quoted vector | codegen.sls:29 (`op-names`): one type for the library |
| Not generalized: a parameter | driver.sls:29, driver.sls:32: one type for the library |
| Not generalized: a top-level call result | reader.sls:34 (`prim-ops`) |
| Groups of mutually recursive definitions: one type inside the group, generalized after it | reader.sls:134 (`read-expr!`), reader.sls:159 (`read-form!`), reader.sls:166 (`read-keyword-form!`); rename.sls:195 (`rename-expr!`) and `rename-call!` rename.sls:217; codegen.sls:99 (`expr->datum`) and `gen-prim` codegen.sls:91; the `next` and `number-after` lambdas of the `letrec` driver.sls:154 |
| Locals are never generalized; a helper needed at two types is at the top level | `lookup-option` driver.sls:137, `count-if` and `map-in-order` in util.sls; the locals are `reporter` reader.sls:270, `next` driver.sls:154 |
| No top-level `set!` | none: the only `set!` is on a local, rename.sls:281 |

### Results (§2.3 "Results")

| Case | Where |
|---|---|
| `values` of several values taken apart by `let-values` | rename.sls:72 and rename.sls:150; codegen.sls:66 and codegen.sls:70 |
| Result variable of an arm: `match` arms with `values` | rename.sls:72 (`op-info`) |
| Result variable of an `if` with `values` arms, taken apart by `let*-values` | driver.sls:61 (`compile-data`) |
| Result variable of a function body | codegen.sls:77 (`fold-args`, returns `values`) |
| Result variable of `guard` and `parameterize` | driver.sls:82 (`run-phases`), driver.sls:222 (`run-main`) |
| Result variable left open: the function is polymorphic in it | driver.sls:218 (`run-main`: the result of `evaluate`) |
| `error` next to `values` | codegen.sls:82 (`fold-args`) |

### Deferred constraints

| Constraint, alternative | Where |
|---|---|
| `test`, `bool` alternative | reader.sls:148 (`read-number!`), rename.sls:162 (`check-call!`) |
| `test`, `opt` alternative | reader.sls:49 (`datum->list`), reader.sls:55 (`form-head`) |
| `or-arg`, `bool` (`α = γ = bool`) | reader.sls:63 (`name-char?`) |
| `or-arg`, `opt(γ)`: `(or x default)` | rename.sls:164 (`check-call!`) |
| `or-arg`, `error` as the last argument, fixed by a later `snd` | driver.sls:144 (`option-number`) |
| `or-arg`, `opt(δ)`: `(or (f a) (f b))` | rename.sls:92 (`lookup`) |
| `or` in a test position | rename.sls:151 (`check-prim!`), codegen.sls:92 (`gen-prim`) |
| `unquote` (alternatives: `datum`, `symbol`, `number`, `string`, `char`, `bool`) | codegen.sls:45 to 52, see above |
| `value-of`: `(fold-left + 0 ...)`, `(fold-left * 1 ...)` | codegen.sls:80, codegen.sls:81 (`fold-args`) |
| `value-of`: `(sort < ...)`, `(for-all = ...)` | codegen.sls:141 (`program->datum`) |
| `value-of`: `(for-each display ...)` | driver.sls:183 (`print-usage`) |
| Rest and per-count signatures: `map` over two lists | codegen.sls:110 (`expr->datum`) |

### Tests and refinement of `opt`

| Rule | Where |
|---|---|
| A variable `x : opt(τ)` is `τ` where the test holds (`if`) | reader.sls:49 (`datum->list`), reader.sls:55 (`form-head`) |
| `when`, refines its body | reader.sls:122 (`read-binder!`), rename.sls:259 (`bind-def!`) |
| `unless` (a `bool` test, no refinement) | rename.sls:143 (`check-unique!`) |
| `(not t)` in `cond`: `[(not x) ...] [else ... x]` | reader.sls:119 (`read-binder!`), driver.sls:204 (`run-file`), rename.sls:186 (`rename-ref!`) |
| `(and t1 ...)` refines for the later arguments | reader.sls:59 (`define-form?`), reader.sls:163 (`read-form!`), driver.sls:173 (`parse-args`) |
| `(or (not x) (p x))` | rename.sls:151 (`check-prim!`) |
| `[e => f]` in `cond` | reader.sls:47 (`datum->list`), reader.sls:89 (`binder-problem`), reader.sls:136 (`read-expr!`) |
| `(assert t)` refines the rest of the body | rename.sls:279 (`unused-warnings`) |
| A test that is not a variable: valid, refines nothing | driver.sls:160 (`parse-args`, `lookup-option` call) |
| `(and ... en)` last argument is a test | driver.sls:172 (`parse-args`: `string->number`) |
| Primitives that return an `opt`: `memq`, `memp`, `assq`, `assp`, `string->number` | reader.sls:40, driver.sls:141, reader.sls:97, driver.sls:138, driver.sls:172 |
| `hashtable-lookup` | rename.sls:92 (`lookup`), rename.sls:278 (`unused-warnings`) |
| A type that can be `#f` goes in `slot`, not `opt` | chr:91; `slot(datum)` in driver.sls:109 (`print-result`) |
| `opt` field | chr:76 (`lam` name); read in codegen.sls:125 (`gen-def`) |

### `guard`

| Rule | Where |
|---|---|
| `guard` with no `else`: an unmatched condition is raised again | driver.sls:82 (`run-phases`), driver.sls:187 (`run-code`), driver.sls:195 (`read-text`, an `i/o-error?` gives `none`) |

### `match`

| Pattern kind | Where |
|---|---|
| Nested constructor patterns | rename.sls:102 (`value-ty`), codegen.sls:62 (`num-lit?`) |
| `_` | rename.sls:99 (`value-ty`), rename.sls:65 (`lit-ty`) |
| Nullary in parens `(C)` | rename.sls:82 (`ty-word`), rename.sls:215 (`rename-expr!`) |
| `else` (the clauses above are not exhaustive) | rename.sls:166 (`check-call!`), rename.sls:175 (`callee-label`), codegen.sls:63 (`num-lit?`) |
| No `else` (exhaustive) | rename.sls:63 (`lit-ty`), rename.sls:195 (`rename-expr!`), codegen.sls:99 (`expr->datum`) |
| `()` | rename.sls:49 (`names->string`), codegen.sls:68 (`split-nums`) |
| `(cons p q)` | rename.sls:50 (`names->string`), codegen.sls:69 (`split-nums`) |
| `(cons (pair k v) rest)` | rename.sls:268 (`rename-defs!`) |
| `(cons (ctor ...) rest)` then `(cons e rest)` | codegen.sls:69 and codegen.sls:72 (`split-nums`) |
| A clause for a literal callee before the generic `app` clause | rename.sls:203, rename.sls:206 (`rename-expr!`) |
| `()` as a field pattern | codegen.sls:114 (`expr->datum`: `(core:seq ())`) |
| A variable as a field | rename.sls:208 (`rename-expr!`) |

### Names that are syntax

| Rule | Where |
|---|---|
| A binding may not reuse a syntax name (`else`, `_`, `values`, `error`, `format`, `not`, `when`, a constructor, ...) | no file does. The parameters and locals have other names (`head`, `rest`, `form`, `names`, ...). Not checked by a row |

### Other

| Feature | Where |
|---|---|
| Private records exported | rename.sls:7 (`session?`, `session-counter`), driver.sls:8 (`result?`, `result-code`) |
| Private record with a mutable field | rename.sls:24, rename.sls:116 (`fresh-name!`) |
| Record fields get their type from use | rename.sls:34 (`new-session`) |
| `call-with-string-output-port` | driver.sls:77 (`condition->string`) |
| `printf` | driver.sls:181, driver.sls:188, driver.sls:205 |
| `string->number` | driver.sls:172 |
| Port and file reads | driver.sls:51 (`read-data`), driver.sls:196 (`read-text`) |
| Fold for ordered output | driver.sls:225 (`run-main`) |

## Not used on purpose

- `raise`: no natural use. An unmatched `guard` clause already raises
  the condition again, in its original context.
- `unsafe-cast`: every use is a hole in the checking.
- `any`: no schema field has it. The checker uses it for values it
  knows nothing about (`eval`, `fasl-read`). `eval` is in `run.ss`,
  outside the checked code, and `evaluate` is passed in.
- `condition-message`, `condition-irritants`: its text is a format
  string for Chez's own errors, so a `~` in it with no irritant crashes
  `format`. The driver prints conditions with `display-condition`.
- `datum-annotation`: the sample reads plain data, no source positions.
- Other port wrappers (`get-char-opt`, `lookahead-char-opt`,
  `get-line-opt`, `get-u8-opt`, `get-annotated-datum-opt`): the sample
  reads whole `datum`s with `get-datum/eof`.
- `except` and `rename` in imports: nothing needs them. `prefix` and
  `only` are used. (The library `(tests sample rename)` has the name
  `rename`, that is not the import form.)
- `slot-or`: no natural use. It had a helper in `util.sls` once; it was
  dropped. `intersperse` and `numbered` went too: each had one use.
- `condition-who`: its type is not fixed (a symbol, a string, or no
  value).
- `set!` of a top-level name, `for` in an import, `r6rs:X` names,
  `lexical-error-position`, `path->sfd`: no need.
- Forms outside the subset (`do`, `define-syntax`, `delay`,
  `letrec*`), `call/cc` and `dynamic-wind` (no type), mutators of
  pairs, `with-exception-handler`, `raise-continuable`: the checker
  rejects them.
- Never used, because nothing needs them: `apply` with fixed arguments
  before the list; `(values e)` with one value; `hashtable-ref` with a
  default; `memv`, `member`, `assv`, `assoc`, `find`, `getenv`; schema
  fields of type `fun(...)`, `float`, `vector`, `hashtable`, `pair`.

Not a feature, only a remark: `run-main` is polymorphic in the result of
`evaluate` (the `eval` lives in `run.ss`).
