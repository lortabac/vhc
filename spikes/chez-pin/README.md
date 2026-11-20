# Chez pin spikes

Checks done when the project pins its Chez version (spec §8.8). Not part
of `make ci`. S07 adds its own sections here.

## Primitive tables (§14 item 6)

`prims-diff.ss` compares the exports of a Chez with the tables of
`checker/prims/chez.scm`. It imports only `(chezscheme)`, needs no
`build/`, and runs from the repo root. Always run it with `--script`
under `timeout`: piping forms into the REPL can loop on a broken pipe.

    timeout 300 scheme --script spikes/chez-pin/prims-diff.ss list
    timeout 300 scheme --script spikes/chez-pin/prims-diff.ss check

- `list`: one line per export, `LIB NAME KIND MASK`, tab separated and
  sorted. LIB is `(chezscheme)`, `(scheme)`, `(chezscheme csv7)`,
  `(scheme csv7)` or an `(rnrs …)` library; KIND is proc or syntax
  (`value` for a non-procedure, which does not happen today); MASK is
  `procedure-arity-mask`. Two header lines give the version and the
  `(scheme-environment)` count.
- `check`: the table names are exported, the counts of every signature
  are accepted by the arity mask, and every `r6rs:X` twin of a table name
  is in the table. It prints the number of table names and of `r6rs:`
  exports, and exits 1 on a problem. With no argument the script runs
  both modes.

To compare two Chez versions:

    timeout 300 OLD --script spikes/chez-pin/prims-diff.ss list > build/old.txt
    timeout 300 NEW --script spikes/chez-pin/prims-diff.ss list > build/new.txt
    diff build/old.txt build/new.txt

`check` reads the table with its own copy of the §2.3 grammar, so it can
drift from `(checker sigs)`. `tests/unit/prims.ss` is the real test.

### Result: Chez 10.3.0 against 10.4.1 (the pinned one)

| change | names |
|---|---|
| new, in `(chezscheme)` and `(scheme)` | `char-indic-break-property` (mask 2), `cost-center-name` (mask 2), `current-errno-source` (mask 3, a parameter) |
| removed | none |
| arity | `make-cost-center`: mask 1 to 3 (an optional name) |
| `(rnrs …)` libraries | no change; 57 `r6rs:` names in both |
| syntax keywords | no change |

1712 names in `(scheme-environment)` on 10.3.0, 1715 on 10.4.1. None of
the new names is in the tables or used, so the tables and
`tests/unit/prims.ss` are unchanged. `check` exits 0 on both versions.
(The 10.4.0 release notes do not add the `flfma` flonum procedures:
those are 10.5.0.)
