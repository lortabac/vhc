# Checker fixtures

`pass/` holds libraries that `bin/vhc-check` accepts: no output,
status 0. `fail/` holds libraries it rejects: each `NAME.sls` has a
`NAME.expected` with the exact stderr, status 1.
`tests/unit/fixtures.ss` runs them. `tests/unit/fail-corpus.ss` checks
part 1 of this file against `checker/check_diag.chr` and the fail
fixtures. The fixtures test the checker. `make check` (in `make ci`)
types the checked set (`checker/`, `tests/sample/`, `vhc/`), which must
stay clean.

Fixture names below are files in `fail/` unless they say `pass:` or
`unit:`. `pass:` marks a rule that only accepts code: the pass fixture
shows it. `unit:` is a unit test in `tests/unit/`, for what a fixture
can't do (two files, a CLI setup, a tool error).

## 1. Diag codes

One row per code of `checker/check_diag.chr`. The fixture reports the
code at least once. `tests/unit/fail-corpus.ss` checks that every code
has a row, and that the fail fixtures report every code but the ones
marked `unit:`.

| Code | Covered by |
|---|---|
| `read_error` | syntax-read-label, syntax-read-unbalanced |
| `bad_library` | syntax-not-library, syntax-read-trailing, syntax-header |
| `bad_import` | syntax-import, syntax-import-forms, syntax-import-generated |
| `bad_export` | syntax-export, syntax-header |
| `duplicate_import` | syntax-import, syntax-import-both |
| `unknown_form` | syntax-unknown-form, syntax-trusted-keyword |
| `bad_form` | syntax-shapes (and most syntax-* files) |
| `syntax_name_bound` | syntax-bound-name, match-parens |
| `rest_not_bound` | syntax-rest-lambda |
| `bad_quote` | syntax-quote |
| `bad_quasiquote` | syntax-quasiquote |
| `bad_record` | syntax-record |
| `missing_library` | syntax-import, syntax-missing-import |
| `import_cycle` | syntax-import-cycle |
| `library_path` | syntax-library-path |
| `duplicate_library` | unit: order.ss, driver.ss (needs two files with one library name) |
| `unbound_name` | syntax-unbound, syntax-renamed |
| `duplicate_definition` | syntax-duplicate, syntax-define |
| `bad_pattern` | syntax-match, match-parens |
| `type_mismatch` | type-mismatch (and most type-* files) |
| `infinite_type` | type-infinite |
| `arg_count` | type-arg-count, type-case-lambda-count |
| `values_count` | type-values-count, type-values-let, type-values-arm |
| `values_rest` | type-values-rest |
| `no_type` | type-no-sig, type-no-type-for-name |
| `bad_field_type` | type-schema-field |
| `bad_case_key` | type-case-key-kind |
| `unsolved_top` | type-unsolved-top |
| `field_conflict` | type-record-field-conflict |
| `unsolved_field` | type-record-field-free |
| `bad_apply` | type-apply-fixed |
| `bad_set` | type-set-shaped |
| `not_a_test` | type-if-test |
| `bad_opt` | type-opt-bool |
| `bad_or_arg` | type-or-arg |
| `bad_unquote` | type-unquote |
| `bad_value_of` | type-value-of-ambiguous |
| `special_value` | type-special-value |
| `too_many_errors` | type-too-many-errors |
| `missing_case` | match-missing |
| `redundant_clause` | match-redundant |
| `redundant_else` | match-redundant |

## 2. Rules of spec §2.3

One row per rule of spec §2.3 that rejects code, in spec order. A few
rules that only accept are listed too, with `pass:`.

### Differences from YCHR

| Rule | Covered by |
|---|---|
| `eq?` is `α α → bool` | type-eq |
| `any` is opaque, `unsafe-cast` is the only way out | type-any |

### What is guaranteed

| Rule | Covered by |
|---|---|
| No primitive gets a value of the wrong type | type-mismatch |
| No accessor gets a value of the wrong type | type-record-cross, type-record-mutator |
| No function gets a value of the wrong type | type-arg-count, type-local-two-types, type-cross-mismatch |
| The trusted parts (signatures, macro rules, schemas, CHR terms, `unsafe-cast`) | not testable: the checker trusts them |

### Declarations and schema types

| Rule | Covered by |
|---|---|
| A name with no type is an error | type-no-sig, type-no-type-for-name |
| Primitives that mutate a pair have no type | type-no-sig |
| `make-vector`, `make-list` without a fill have no type | type-make-vector |
| A bad signature table is a tool error (exit 2, no diag) | unit: sigs.ss |
| A `type_name` field: an error at the import, its names get no type | type-schema-field |
| A schema field of type `opt(bool)` is rejected | type-schema-opt |

### Accessors and private records

| Rule | Covered by |
|---|---|
| `C-field` and `C-with-field` have a type only when `C` is the only constructor | type-accessor-sum |
| Every field has a concrete type at the end of the library | type-record-field-free |
| Field conflicts, reported per field | type-record-field-conflict, type-record-mutator |
| Only at the top level of a library | syntax-record |
| Only the `fields`, `sealed`, `nongenerative` and `parent` clauses (no `protocol`) | syntax-record; pass: records.sls |
| `parent` only with `--no-types`, a record of this library defined above | syntax-record; unit: driver.ss, vhc-check.ss |
| An importer knows a record by library and name | type-record-cross |
| A record type name is not a value (another library) | type-record-name-value |

### Generalization

| Rule | Covered by |
|---|---|
| Inside its group a name has one type | type-group-one-type, type-mixed-group |
| A quote with a vector in it is not generalized | type-vector-quote |
| Any other top-level variable has one type | type-mixed-group, type-value-of-ambiguous |
| ... and must be solved by the end of the library | type-unsolved-top |
| A `set!` target is not generalized | type-set-generalize |
| A variable in a constraint that waits for the library end is not generalized | unit: infer.ss ("defaulting: a test on an env variable waits for a later group", "records: a field is not generalized") |
| Local bindings are never generalized | type-local-two-types, type-rest-mixed |

### Results

| Rule | Covered by |
|---|---|
| Multiple values can't be bound by `let` or stored | type-values-let |
| `let-values` takes the right count | type-values-count |
| No rest formal in `let-values` | type-values-rest |
| The arms have one result | type-values-arm |
| No values through a polymorphic function | type-values-thunk |
| A project function that always raises can't stand next to `values` | type-values-raise-fn |
| `raise` and `error` can stand next to `values` | pass: values.sls |

### The checked subset and its libraries

| Rule | Covered by |
|---|---|
| Any form out of the subset is an error, never a call | syntax-unknown-form |
| Names are resolved through the imports (`rename`, `only`, ...) | syntax-renamed, syntax-import |
| A generated library is imported whole, with `prefix` only | syntax-import-generated |
| A library name has no version | syntax-header |
| An import has no version and no `(library ...)` wrapper | syntax-import-forms |
| `for` only at the top of an import | syntax-import-forms |
| An export is a plain name defined here: no `rename`, no re-export, not twice | syntax-header, syntax-export |
| Of `(ychr ...)`, only ground-types, runtime and generated | syntax-import |
| `(vhc runtime prims)` is trusted | pass: runtime-prims.sls; unit: driver.ss |
| `(vhc runtime exception)` is trusted | pass: runtime-exception.sls; unit: driver.ss |
| `r6rs:X` has its own, often fewer, argument counts | type-r6rs-count |
| `(rnrs)` forms like `case` have the same syntax | pass: rnrs-case.sls |
| `(chezscheme)` and `(rnrs)` whole is a duplicate import | syntax-import-both |

### Library order and the driver

| Rule | Covered by |
|---|---|
| Non-project libraries are not checked | unit: order.ss |
| A library's path follows its name (still checked) | syntax-library-path |
| Two libraries with one name: an error, the second dropped | unit: order.ss, driver.ss |
| A missing import is `missing_library` | syntax-import, syntax-missing-import |
| A chased file that doesn't read, has a bad header or another name | unit: driver.ss |
| An import cycle, once per SCC; its libraries are still checked for syntax | syntax-import-cycle |
| The notes of a longer cycle | unit: order.ss, vhc-check.ss |
| The AST step runs after scope errors | syntax-missing-import |
| A missing or bad import hides the file's `unbound_name` diags | syntax-missing-import |
| A library is typed only if its file has no error and its imports were typed | type-schema-field; unit: driver.ss |
| A library in an import cycle is never typed | syntax-import-cycle (its type error is not reported) |
| The match checks run after typing and count as type diags | match-missing |
| At most 50 type diags per library, then a warning | type-too-many-errors |
| `--max-type-errors`, `--no-types`, usage errors, bad paths, bad UTF-8: exit 2 | unit: vhc-check.ss |
| Diags sorted by file, line, col; format `path:line:col: error: ...` | every fail fixture; the all-files run of fixtures.ss |

### Names a binding can't reuse

| Rule | Covered by |
|---|---|
| Forms, keywords, project macros, constructors, special primitives | syntax-bound-name |
| A binding named `C?` for a constructor `C` | syntax-bound-name |

### Details of the subset

| Rule | Covered by |
|---|---|
| Forms and names told apart by binding (`(rename (rnrs) (if iff))`) | syntax-renamed |
| The driver reports unbound names | syntax-unbound |
| `letrec*` is not in the subset | syntax-unknown-form |
| A keyword of a trusted library is not in the subset | syntax-trusted-keyword |
| A vector literal must be quoted | syntax-quote |
| `case` keys are a list | syntax-case |
| Quasiquote: no vector in a template, no `,@x` as the whole template | syntax-quasiquote |
| `quote` in a quasiquote is plain data | pass: quote.sls |
| `define-record-type`: name spec, field specs, each clause once, `(sealed BOOLEAN)`, `(nongenerative [UID])`, a field twice | syntax-record |
| `(begin)`, a `begin` with definitions | syntax-begin |
| `(case-lambda)` | syntax-shapes |
| `(define x)` | syntax-define |
| `(match e)` with no clauses | syntax-match |
| `set!` of an imported name | syntax-unbound |
| `set!` of a name a record makes | syntax-set-record |
| A record name used as a value | syntax-record |

### The forms table

| Rule | Covered by |
|---|---|
| Pattern matching: one `match`, with its own rule | see `match` below |
| `cons`, `car`, `cdr` are on lists only; pairs use `pair`, `fst`, `snd` | type-pair-car |
| The literal `#f` is always a `bool` | type-false-not-opt |
| A test is a `bool` or an `opt` | type-if-test, type-cond-test, type-when-test |
| One-armed forms give `void` | type-when-value, type-record-mutator |
| The arms of `if` and the clauses of `cond` have one type | type-if-arms, type-cond-arms |
| `if` without an else arm | syntax-if |
| `cond` and `case` without `else`, a `cond` clause with no body | syntax-cond, syntax-case |
| `case`: scrutinee and keys of one type, a symbol, number or char | type-case-keys, type-case-key-kind, type-case-scrutinee |
| Mutation: `set!` keeps the type; tables | type-set-local, type-set-top, type-cross-mismatch |
| `set!` of a name with several signatures | type-set-shaped |
| Overloading by argument count only | type-case-lambda-count, type-rest-mixed |
| A record name called with a wrong number of arguments | type-record-ctor-count |
| `filter` and friends take a `bool` predicate (`memq` gives an `opt`) | type-filter-memq |
| `apply` only to forward a list to a rest parameter | type-apply-fixed, type-apply-list |
| `format`, `printf`: the format string first; `error`: a symbol and a string | type-format-string, type-error-who |
| `raise` takes a `condition` only | type-raise-non-condition |
| `make-parameter` takes no filter | type-make-parameter-filter |
| A parameter is called with no args | type-parameter-arg |
| `parameterize`: a `parameter(τ)` and a `τ` | type-parameterize, type-parameterize-not-param |
| A Chez parameter gives its value | type-chez-parameter |

### Quote and quasiquote

| Rule | Covered by |
|---|---|
| Elements of different types, at the first that differs | type-quote-mixed |
| `'()` is a list, never a `datum` | type-quote-mixed |
| `,x` and `,@x` take a datum, symbol, number, string, char, bool or bytevector | type-unquote, quote |
| `,@x` after a dot | syntax-quasiquote |
| A nested quasiquote, a quasiquoted vector | syntax-quasiquote |
| `unquote` defaults to `datum` | type-unquote |
| A free tail after a dot is a `datum` | type-unquote-tail |

### Argument counts

| Rule | Covered by |
|---|---|
| A `case-lambda` or rest `lambda` only as the value of a `define`, `let`, `let*` or `letrec` binding | syntax-rest-lambda |
| The count picks the signature | type-case-lambda-count, type-cross-count |
| In `apply`, a fixed signature must take fewer args than the `a`s | type-cross-count |
| A name used as a value: the use's count picks, never known is an error | type-value-of-ambiguous, type-case-lambda-value |
| `values`, `apply`, `error`, `raise`, `format`, `printf` are not values | type-special-value |
| `apply` needs at least as many `a`s as fixed parameters | type-apply-values |
| `apply` needs a rest parameter; `(apply values xs)` | type-apply-fixed, type-apply-values |

### Deferred constraints

| Rule | Covered by |
|---|---|
| `test`: no alternative left | type-if-test, type-and |
| `or-arg`: no alternative left | type-or-arg |
| `unquote`: no alternative left | type-unquote |
| `value-of`: a mismatch, or no default | type-case-lambda-value, type-value-of-ambiguous |
| An alternative that makes an `opt` of a type that can be `#f` is dropped | type-opt-bool, type-refine-twice |
| Open constraints default to their first alternative | type-test-default |
| A constraint on an env variable waits for the library end | unit: infer.ss ("waits for the library end"); pass: deferred-user.sls |

### Tests and `opt`

| Rule | Covered by |
|---|---|
| Test positions: `if`, `cond`, `when`, `unless`, `not`, `assert`, `and` | type-if-test, type-cond-test, type-when-test, type-assert, type-and |
| The last argument of `and` is a test | type-and-value |
| `not` takes one argument | type-not-count |
| `not` as a value takes a test | type-not-value |
| `opt(τ)`: `τ` is never a type that can be `#f` | type-opt-bool |
| ... that includes `datum` and `any` | unit: infer.ss ("opt(datum) is not allowed") |
| Port reads (`get-line`, `get-char`, ...) have no type: use the `-opt` versions of `(vhc std)` | unit: prims.ss ("excluded names have no type"), std.ss |
| `or` outside a test position (`or-arg`) | type-or-arg |
| An `opt` inside a polymorphic function escapes it (known limit) | pass: opt-limit.sls |

### Refinement

| Rule | Covered by |
|---|---|
| An expression that is not a variable refines nothing | type-refine-expr |
| A top-level name is never refined | type-refine-top |
| The fail side is refined only through `not`, `or` and earlier clauses | type-refine-unless |
| `[e => f]` in `cond` needs an `opt` | type-cond-arrow |
| A variable that is `set!` is never refined | type-refine-set |
| A test on a refined variable tests the refined type | type-refine-twice |
| `not`, `and`, `or`, `assert`, `cond` refine | pass: refine.sls, narrowing.sls |

### `guard`

| Rule | Covered by |
|---|---|
| `c` is a `condition` | type-guard-var |
| The clauses and the body have one type | type-guard-arms |
| `raise-continuable`, `with-exception-handler` are not in the subset | type-no-handler |

### `match`

| Rule | Covered by |
|---|---|
| A nullary constructor in parens; a bare constructor name is an error | match-parens, syntax-bound-name |
| A clause pattern is a constructor, not a variable or `_`; `else` last | syntax-match |
| A variable at most once in a pattern | syntax-match |
| No literals, no `(list p ...)`, no unknown constructor | syntax-match |
| The number of sub-patterns (with `--no-types` too) | syntax-match, match-parens; unit: ast.ss |
| The subject and the patterns have one type | type-match, match-type-error |
| No test of `#f`: an `opt` subject is a mismatch | type-match-opt |
| The clauses have one type | type-match |
| A missing case | match-missing |
| A clause that can never match | match-redundant |
| An `else` that is never used | match-redundant |
| A `match` with a type diag at a pattern is not checked | match-type-error |

### Reading

| Rule | Covered by |
|---|---|
| Files are read in `#!r6rs` mode: Chez-only notation is a read error | syntax-read-label |
| A read error | syntax-read-unbalanced |
| A file holds one library form, nothing after it | syntax-not-library, syntax-read-trailing |

## 3. Adding a fixture

1. Write `fail/NAME.sls`. The library name is
   `(tests checker fail NAME)`, so the path follows the name. Start
   with a `;;;` comment that says what is wrong. Keep one rule per
   file, or a few close ones.
2. Run `bin/vhc-check tests/checker/fail/NAME.sls 2> tests/checker/fail/NAME.expected`
   after `make build`. Read the `.expected` by eye: each line is a diag
   you want, at the right place.
3. Add a row in part 2 (and in part 1 for a new code).
4. `make test`. `fixtures.ss` runs each file in its own process, then
   all the fail files in one run: their `.expected` texts must come in
   file order, so a fixture must not import another fail fixture. A
   self-import is fine: `syntax-import-cycle` does it on purpose.

A pass fixture is the same in `pass/`, with no `.expected`: no output,
status 0. A pass fixture may be imported by others (`cross-lib.sls`).

A new diag code in `check_diag.chr` needs a row in part 1 and a fixture
that reports it, or `fail-corpus.ss` fails. If no fixture can report
it, name the unit test in the row and add the code to `unit-only` in
`fail-corpus.ss`.
