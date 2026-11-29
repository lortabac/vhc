# VHC code explorer: specification

Status: draft, not approved yet.
Last change: 2026-11-29 (D1 to D24).

A tool for VHC developers. It turns the repo into a set of static web
pages where names are links: from a use to its definition, and from a
definition to its uses. It covers the Scheme dialect VHC is written in
and the YCHR (`.chr`) files.

It is an internal tool. It is not part of what a VHC user installs.

Contents:

1. Scope
2. Running it
3. Files and pages
4. Page features
5. Scheme
6. YCHR
7. Notes
8. References and the name index
9. The script
10. Architecture
11. Build, checks and CI
12. Tests
13. Performance
14. Milestones
15. Later work
16. Open questions
17. Decision log

## 1. Scope

In:

- Scheme: `.sls` libraries and `.ss` programs, tests and scripts.
- YCHR: `.chr` files, both the type declarations (schemas) and the
  rule programs.
- Links between the two: a Scheme name that a `.chr` file generates
  links to its `.chr` declaration, and back.
- Every other tracked file, as plain text.

Out (see §15 for what may come later):

- VHC Core and the VHC IR.
- Anything that needs the Scheme-checker, VHC or YCHR to run. The
  explorer only reads source files (D3).
- Types.
- Text search across files.
- Keyboard shortcuts, accessibility rules, user-defined highlighting.
- Editing. The explorer never writes outside its output directory.

Prior art: `haskell-reviewer`, for the idea of a source view where
every name is a link. No code is taken from it (D5).

## 2. Running it

```
make explorer
```

- Reads the tracked files of the current checkout or worktree.
- Writes the pages to `build/explorer/`.
- Prints the path of the entry page, `build/explorer/index.html`, and
  the number of unresolved names (§4.7).
- Does not open the browser and starts no server.

The pages work when opened from disk (`file://`). So the script never
uses `fetch`: data it needs is loaded with `<script src>`.

A run rewrites the whole output. After a run, `build/explorer/` has no
page of a file that is gone.

Exit status: 0 when the pages were written, even with unresolved
names. Not 0 when the generator itself fails.

The file list comes from the Makefile (`git ls-files`), not from the
generator. The generator gets the root, the file list and the output
directory, and runs no other program.

Browsers: current Firefox and current Chromium. Nothing older, no
Safari.

## 3. Files and pages

Every tracked file gets one page. What the page offers depends on the
file:

| File | Page |
|---|---|
| `.sls`, `.ss` | Highlighting and links (§5) |
| `.chr` | Highlighting and links (§6) |
| `.scm` | Scheme highlighting, no links |
| Other text | Plain text |
| Not UTF-8, or over 1 MiB | A stub: name, size and why it isn't shown |

A Scheme or YCHR file that can't be read (some test fixtures are
broken on purpose) gets a plain-text page with a banner that says so.

Output layout:

| Path under `build/explorer/` | What |
|---|---|
| `index.html` | Entry page: the full file tree |
| `src/<repo path>.html` | The page of a file |
| `refs/<repo path>.html` | The uses of that file's definitions (§8) |
| `names.html` | All definitions by name (§8) |
| `unresolved.html` | The unresolved names, by file (§4.7) |
| `assets/` | The style sheet, the script and its data |

Every page is one complete HTML document with the whole file in it.
There is no virtual scrolling. The browser's find, select and copy
work as on any page. Copying code must not pick up line numbers.

## 4. Page features

### 4.1 Frame

- A header: the path of the file as breadcrumbs, a link to the entry
  page, a link to `names.html`, and the search box (§9).
- A sidebar: the entries of the file's directory, and its parent
  directories. The full tree is on the entry page only, so pages stay
  small (D20).
- For a `.sls` file, the library name is shown next to the file name.
- Light or dark follows the OS setting. System fonts. No switch.

### 4.2 Lines

- Line numbers, each with an anchor `#L<n>`.
- Opening a page at `#L<n>` marks that line (CSS `:target`).

### 4.3 Highlighting

A fixed set of classes, the same for both languages where it makes
sense:

- comment, string, number or other literal, keyword;
- the name at a definition;
- a schema constructor;
- YCHR only: variable, directive, rule name, operator.

### 4.4 Links

- A use of a name is a link to its definition, in the same page or in
  another one.
- The name at a definition is a link to its entry in the references
  page (§8). Local binders are not: they have no references entry.
- A library name in an `import`, and a module name in `use_module`,
  link to that file's page.
- A link the resolver is not sure of is a **guess**. It has a dotted
  underline. §5 and §6 say when a link is a guess.

Anchors of definitions are built from names, not from line numbers
(e.g. the definition of `lower-top` in `vhc/backend/lower.sls` is
`src/vhc/backend/lower.sls.html#def:lower-top`). So a page doesn't
change when another file is edited without renaming anything. The
exact anchor scheme is the implementation's choice; it must give
different anchors to different definitions of one page.

### 4.5 History

Every jump is a real link, to another page or to an anchor. So the
browser's Back button returns to the place the jump started from, and
links can be opened in a new tab. Nothing navigates by script without
a history entry.

### 4.6 Hover and outline

- Hover: a link has a tooltip (`title`) that says what the name is and
  where it comes from: local, top-level, or library and file. For a
  schema name, the constructor with its fields and types. For a
  guess, why it is one.
- Outline: a list of the file's top-level definitions, in file order,
  each a link to its line. Exported ones are marked. For a `.chr`
  file: types, constructors, constraints, functions and rules.

### 4.7 Unresolved names

A name the resolver can't place is **unresolved**. It is shown with
its own style, so gaps in the resolver are easy to see.

Not counted as unresolved, and shown as plain text:

- names of `(chezscheme)` and `(rnrs ...)`. The explorer has a list
  of them;
- names from libraries with no source in the repo, e.g.
  `(ychr runtime)`.

`unresolved.html` lists the unresolved names by file, with links to
their lines. `make explorer` prints the total. Unresolved names never
fail a run or the CI (D14).

## 5. Scheme

The resolver is **shallow**: it works from the text of the files and
never runs the Scheme-checker (D3). This is good enough because the
dialect has no user macros apart from `match` (`STYLE.md`), so scope
follows from the forms.

### 5.1 Reading

One reader for all Scheme files. It keeps the position of every token
and keeps comments (for highlighting and for Notes, §7). It must not
stop at the first thing it doesn't know: Chez-only syntax in unchecked
files is read as far as possible.

### 5.2 Files

- A library: `(library NAME (export ...) (import ...) BODY ...)`.
- A program: an `(import ...)` form, then top-level forms.
- A file with no `import` is read as if it imported `(chezscheme)`.

### 5.3 Binding forms

The forms of the checked subset (`docs/checker.md`, "The closed
subset"): `define`, `lambda`, `case-lambda`, `let`, `let*`, `letrec`,
named `let`, `let-values`, `let*-values`, `guard`, `parameterize`,
`define-record-type` and `match`.

Also, since unchecked files use them: `letrec*`, `do`,
`define-values` and `define-syntax` (the name is a definition; the
body is not resolved).

Rules:

- A form head is a keyword only when no local or top-level definition
  of the file has that name.
- Quoted data is not resolved. In a quasiquote, only the unquoted
  parts are.
- Any other form is read as a call: its head and arguments are
  resolved as expressions. This is a best effort for forms the
  resolver doesn't know.
- `match` patterns (`vhc/match.sls`, Note [match expansion]): a
  variable in a pattern is a binder for the clause body. `_` and
  `else` are not. The head `C` of a pattern `(C p ...)` is a use of
  the constructor that `C?` belongs to (§6.4). `()`, `cons` and
  `pair` heads are keywords.
- `define-record-type`: the record name, the constructor, the
  predicate and each accessor and mutator are definitions. Both
  spellings are read: `(define-record-type name ...)` with the default
  names, and `(define-record-type (name make pred) ...)`, and field
  specs with explicit accessor names.

### 5.4 Imports

- `only`, `except`, `prefix` and `rename` are applied as R6RS says. A
  `for` wrapper is dropped.
- The file of a library `(a b c)` is `a/b/c.sls`. It is looked up
  from each parent directory of the importing file, nearest first, up
  to the repo root. This finds a fixture's own libraries before the
  repo's (D17).
- The exports of a project library are read from its header. An
  exported name that the library itself imports is followed one more
  step, to where it is defined.
- `(ychr ground-types M)` and `(ychr generated M)` are the generated
  libraries of the YCHR module `M` (§6.4, §6.5).
- A library with no file in the repo gives plain names (§4.7).

### 5.5 Results

Each identifier in a resolved position is one of:

- a local, with its binder;
- a top-level definition of the file;
- an imported definition, with its file;
- a generated name, with its `.chr` declaration;
- a primitive or external name;
- unresolved.

A Scheme link is a guess when a library or module name matches more
than one file at the same distance (§5.4, §6.3).

## 6. YCHR

YCHR is not a side language here. The checker is mostly CHR, and every
`core:` and `ir:` name in the compiler comes from a schema. A `.chr`
declaration is a definition like any other: it has an anchor, an
outline entry and a references entry.

### 6.1 Reading

A second reader, for Prolog syntax: atoms, quoted atoms, variables,
numbers, strings, operators, `%` comments, clauses that end with `.`.
It keeps positions and comments, like the Scheme reader.

### 6.2 Declarations

| Declaration | Defines |
|---|---|
| `:- module(M, [exports])` | The module. An export entry links to its declaration |
| `:- use_module(M)` | Nothing. `M` links to its file. `library(...)` modules are external |
| `:- chr_type T ---> C(...) ; ...` | The type `T`, each constructor `C`, each field label |
| `:- opaque_type T` | The type `T` |
| `:- chr_constraint c(...), ...` | Each constraint, by name and arity |
| `:- function (f(...) -> t), ...` | Each function, by name and arity |
| `name @ head <=> guard \| body.` (also `==>` and `\`) | The rule `name`, for the outline |

A type name inside a field, a constraint declaration or a function
declaration links to the type's declaration, in this module or in one
it uses.

### 6.3 Rules

Inside a rule or a function equation:

- a term `f(...)` is looked up by name and arity, in this module and
  the modules it uses, as a constraint, a function or a constructor.
  One match: a link. Several matches: a link to the first, marked as a
  guess. None: unresolved, unless it is a YCHR built-in. The explorer
  has a list of the built-ins;
- an atom alone is looked up the same way, as a nullary constructor;
- a variable is not a link. All occurrences of a variable in one rule
  share a mark, so the script can show them together (§9);
- `host:f(...)` calls the Scheme procedure `f`. The explorer can't
  know which library the build gives to the generated code, so it
  links `f` to the one top-level Scheme definition of that name in
  the repo, as a guess. Several or none: unresolved.

The file of a module `M` is `M.chr`. When several files have that
name, the one whose directory shares the longest prefix with the
using file wins. A tie gives a guess (D17).

### 6.4 Generated names: schemas

`(ychr ground-types M)` exports, for the types of module `M`
(`checker/schema.sls`, Note [Generated names]):

| Declaration | Scheme names |
|---|---|
| Type `T` | `T-type?` |
| Constructor `C` with fields | `make-C`, `C?` |
| Nullary constructor `C` | `C`, `C?` |
| Field `L` of `C` | `C-L`, `C-with-L` |
| Unlabelled field number `i` of `C` | `C-i` |

The explorer computes these names from the `.chr` source (D10). It
does not read the generated schema files under `build/`.

Each such name in Scheme, after the import's prefix is removed, links
to the type, constructor or field. A `match` pattern head `C` links to
the constructor.

YCHR escapes a source name that is not a valid R6RS identifier. The
explorer doesn't copy the escaping: such names stay unresolved and are
reported.

### 6.5 Generated names: programs

`(ychr generated M)` exports the session maker `M`, and constraints as
`MOD:NAME/ARITY` (e.g. `checker:check_library/4`). The maker links to
the module's file. A constraint name links to the `chr_constraint`
declaration of `NAME/ARITY` in module `MOD`.

## 7. Notes

`STYLE.md` sets the convention: a block comment `#| Note [Title] ...
|#` defines a Note, and comments cite it as `See Note [Title] in
(lib)` or, in the same file, `See Note [Title]`.

- A Note is a definition: anchor, outline entry, references entry.
- A citation is a link to the Note. With `in (lib)`, the Note is
  looked up in that library's file. Without, in the same file.
- A citation whose Note isn't found is unresolved.
- The same holds in `.chr` files, where Notes and citations are in
  `%` comments.

## 8. References and the name index

For each file with definitions, `refs/<repo path>.html` has one entry
per definition, with an anchor. An entry lists the uses of the
definition across the repo, grouped by file. Each use shows its line
number and the text of the line, and links to the line.

- Definitions with an entry: top-level Scheme definitions, record
  names, YCHR types, constructors, fields, constraints and functions,
  and Notes.
- Uses of a constructor include its Scheme generated names, `match`
  pattern heads and its uses in CHR rules.
- Uses that are guesses are marked.
- A local binder has no entry. Its uses are shown by the script (§9).

`names.html` lists every definition that has a references entry: name,
kind, file. Sorted by name. Each row links to the definition and to
its references entry.

## 9. The script

The pages must be fully usable with scripts off (D15). One
hand-written script adds comfort:

- **Search box.** Typing filters the definitions by name and shows the
  best matches as links. The data is the same as `names.html`, loaded
  from `assets/` with `<script src>` when the box is first used.
- **Hover card.** Shows the tooltip text at once, in a card, in place
  of the browser's slow tooltip.
- **Occurrences.** Hovering or clicking a local name (Scheme) or a
  variable (YCHR) marks its binder and all its uses.

Rules:

- Plain JavaScript, one file, no build step, no packages.
- The logic that can be tested without a page (matching and ranking
  names) is kept apart from the page glue, so `node --test` can run it
  (§12).
- No `fetch`, no storage, no network.

## 10. Architecture

The explorer is written in VHC's Scheme dialect and typed by the
Scheme-checker (D6). Data types are YCHR schemas, as in the rest of
the repo.

It may import `(vhc std)`, `(vhc match)` and other general VHC
libraries. It must not import checker internals such as
`(checker read)` or `(checker scope)`: the two tools stay independent
(D7).

Two phases, like separate compilation (D11):

1. **Per file.** Read, resolve what can be resolved from the file and
   the headers of what it imports, write the page, and produce a
   record: the file's definitions (with anchors) and its uses of
   definitions of other files.
2. **Link.** Merge the records. Write the references pages, the name
   index, the search data, the unresolved report and the entry page.

A page must not hold anything that changes when another file changes
its lines. That is why anchors are names (§4.4) and why uses are
listed in separate pages (§8).

There is no cache (D12). The two phases make one possible later: the
per-file output would be reused when the file and the headers it read
are unchanged.

At the end of a run the generator checks its own output: every link
it wrote points to a page and an anchor that it wrote. A dangling
link is a bug and fails the run.

Layout:

| Path | What |
|---|---|
| `code-explorer/*.sls` | The libraries, `(code-explorer NAME)` |
| `code-explorer/chr/` | Its schemas. Module names start with `cx_`, since module names are unique in the repo |
| `code-explorer/bin/` | The launcher |
| `code-explorer/web/` | The style sheet, the script, the script's tests |
| `code-explorer/tests/` | Scheme tests and fixtures |
| `code-explorer/docs/` | This file |

The language-specific parts (reading, resolving) and the shared parts
(pages, records, link phase) are kept apart, so another language can
be added without a redesign (§15).

## 11. Build, checks and CI

Targets, run from the repo root:

- `make explorer`: §2.
- `make explorer-ci`: builds the explorer, runs the Scheme-checker on
  it, runs its Scheme tests, the script tests and the smoke test
  (§12). It needs `node`, and says so when it's missing.

`make ci` doesn't run the explorer's checks, and `make explorer-ci`
doesn't run VHC's (D13). CI runs them as two jobs. The explorer job
still needs VHC's build (generated types, `(vhc std)`, the checker).

The explorer is kept out of what VHC ships: it lives outside `vhc/`,
and no install or packaging step may pick it up.

Shared files. The explorer can't be fully apart from VHC's build. The
first milestone (X0) does the needed edits in one stage:

- the root `Makefile`: the explorer's sources in the build and in the
  typed check, `code-explorer/chr` as a `.chr` group, the two targets;
- `tests/unit/self-typing.ss`, if it needs to know the new directory;
- `checker/prims/chez.scm`: signatures of Chez primitives the
  explorer needs and the table lacks;
- `.github/workflows/ci.yml`: the second job, with `nodejs`;
- `WORKFLOW.md` (in `vhc-dev`): the explorer's paths and ids.

After X0, a new primitive signature is the only planned reason to
touch a VHC file. Anything else is a stop-and-ask.

A VHC stage that changes the checker can break the explorer's typed
check. `make explorer-ci` is then red until the explorer is fixed.
The stage that made the change fixes it when the fix is small. Else
it tells the human.

Workflow ids: milestones `X0`, `X1`, ...; goals in
`vhc-dev/code-explorer/goals/<goal>/`; branches `x1/s02-name`;
worktrees `.worktrees/x1-s02`; commits `X1/S02.T01: ...`. Decisions
are the `D<n>` of this file, not of `docs/spec.md`. Scheme style is
the repo's `STYLE.md`.

## 12. Tests

- **Scheme unit tests** for the readers, the resolvers, the generated
  names, Note links and the link phase. They compare resolver results
  as data, not as HTML.
- **Fixtures**: small Scheme and `.chr` trees under
  `code-explorer/tests/`, with expected results. The build and the
  typed check must not pick up fixture files.
- **Page tests**: a few golden pages, to catch broken HTML, anchors
  and escaping.
- **Script tests**: `node --test` on the script's logic, and
  `node --check` on the file. No packages, no browser automation
  (D16). The page glue is tested by hand at each stage hand-off.
- **Smoke test**: a full run on the repo itself. It fails when the
  generator fails, when a tracked file has no page, or when a link
  dangles. It prints the run time and the unresolved count.

## 13. Performance

A full run on the whole repo takes under 10 seconds on the human's
machine (D12). The smoke test prints the time; it doesn't fail on it,
since CI machines differ.

When a full run is over the target, that is a stop-and-ask: optimise,
or add the cache (§10).

Size today: about 1,400 tracked files, of which 232 `.sls`, 114 `.ss`
and 34 `.chr`, about 77k lines in all.

## 14. Milestones

Each one ends with a tool the human can run and try.

### X0: skeleton

- The shared-file edits of §11.
- `make explorer`: a plain-text page for every tracked file, with line
  numbers and `#L` anchors, stubs for binary and large files, the
  sidebar, the entry page.
- `make explorer-ci`, with the smoke test and its timing.

Done when: both targets pass from a fresh clone, CI runs the two
jobs, and every tracked file has a page.

### X1: Scheme

- The Scheme reader, highlighting and the resolver of §5, without
  generated names.
- Links, guesses, tooltips, outline, import links.
- The unresolved report.

Done when: in `vhc/backend/lower.sls`, the human can follow locals,
top-level names and imported names to their definitions, and come
back with Back.

### X2: YCHR schemas

- The YCHR reader and highlighting.
- The declarations of §6.2, type links, `use_module` links.
- Generated schema names (§6.4): Scheme links into the schemas.

Done when: `ir:make-top`, `ir:top?`, a field accessor and a
`(core:nonrec ...)` pattern each link to `ir.chr` or `core.chr`.

### X3: references and search

- The link phase: references pages, the name index.
- Notes (§7).
- The script: search box and hover card, with its tests.

Done when: from a constructor in `ir.chr`, the human sees all its
Scheme uses; a `See Note [...]` comment links to the Note.

### X4: YCHR rule programs

- Rules and functions (§6.3), `host:` calls, occurrence marking.
- Generated program names (§6.5).
- References for constraints and functions.

Done when: in `checker/infer.chr`, a constraint in a rule body links
to its declaration, and `checker:check_library/4` in Scheme links to
`checker.chr`.

## 15. Later work

Not planned. Listed so the design leaves room.

- VHC Core (`.vcore`) and the VHC IR, read from files dumped by hand.
  Their names (`(e UNIT MODULE OCC)`, `(l OCC N)`) carry their own
  binding structure, so no guessing is needed.
- The Scheme that VHC generates.
- A cache per file (§10).
- Text search across files.
- Types in tooltips, from the Scheme-checker's interface dump.
- "Who imports this library".

## 16. Open questions

- **YCHR syntax.** §6 is written from the `.chr` files in the repo.
  The YCHR checkout was not readable when this was written, so the
  full grammar (function equations, built-ins, operators) must be
  checked against YCHR's docs when X2 is planned.
- **Fixtures and the build.** How fixture `.sls` and `.chr` files
  under `code-explorer/tests/` stay out of the build lists and of the
  unique-module-name check. For X0's plan.
- **Sidebar.** Whether the script should show the full tree in the
  sidebar. Left out for now (D20).

## 17. Decision log

All decided by the human on 2026-11-29, unless marked "default": a
default the human approved as part of a list, or that the draft
proposes.

| Id | Decision |
|---|---|
| D1 | The tool lives in `code-explorer/` in the VHC repo. It is an internal tool, not part of the user installation. Its goals live in `vhc-dev/code-explorer/goals/`. `WORKFLOW.md` is the only file shared with VHC's process |
| D2 | Only a source view. No docs view, no diff mode, no keyboard shortcuts, no accessibility rules, no user-defined highlighting |
| D3 | Shallow resolution only. The Scheme-checker and VHC are never run. Simpler, covers unchecked files too, and keeps the tool independent. Costs: no types, and some names stay unresolved |
| D4 | VHC Core and the IR are not in v1. Rejected for now: reading pre-dumped Core and IR files |
| D5 | No code from `haskell-reviewer`. The two tools are only alike on the surface; this one is simpler and tied to one code base. Rejected: a Haskell server with a SolidJS frontend ported from it |
| D6 | Written in VHC's Scheme dialect and typed by the Scheme-checker, so CI checks it |
| D7 | It may import VHC libraries such as `(vhc std)` and `(vhc match)`. Not checker internals (default) |
| D8 | YCHR is supported from the start and integrated with Scheme: schemas and rule programs, with links both ways |
| D9 | YCHR rule programs are fully supported, not only highlighted |
| D10 | Generated names are computed from the `.chr` source, not read from schema files under `build/`. Escaped names stay unresolved |
| D11 | Static pages, generated ahead. No server. Two phases: per file, then link |
| D12 | No cache at first. Target: a full run under 10 seconds. A cache per file is added only if a full run is too slow |
| D13 | `make explorer` writes to `build/explorer/` and prints the entry page's path. It doesn't open the browser. `make explorer-ci` is separate from `make ci`, and CI runs them as two jobs. It includes a smoke test on the whole repo |
| D14 | Unresolved names are reported, never an error |
| D15 | The pages work without scripts. One plain script adds comfort (search box, hover card, occurrences) |
| D16 | Node is a dev-only dependency, for the script's tests: the built-in test runner, no packages, no browser automation |
| D17 | Library and module files are looked up nearest first, so fixtures find their own. A tie is a guess (default) |
| D18 | Files shown: Scheme and YCHR with links, `.scm` with highlighting, everything else tracked as plain text |
| D19 | Features: sidebar, highlighting, go to definition, references, hover, outline, name search, line anchors, Note links, import links, browser history. No text search |
| D20 | The sidebar shows the file's directory and its parents; the full tree is on the entry page. A full tree in each page would add over 100 KiB to each of about 1,400 pages (default, proposed by the draft) |
| D21 | A file that is not UTF-8 or is over 1 MiB gets a stub page (default, proposed by the draft) |
| D22 | A broken Scheme or YCHR file gets a plain-text page with a banner. Guesses have a dotted underline. External libraries have no page. Light and dark follow the OS (defaults) |
| D23 | Browsers: current Firefox and Chromium |
| D24 | Milestones X0 to X4 (§14). Ids, branches and paths as in §11 |
