# VHC code explorer: specification

Status: approved (2026-11-30).
Last change: 2026-12-06 (D1 to D57).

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
- Keyboard shortcuts, but for the script's `Ctrl-K` and `Escape` (D39);
  accessibility rules; user-defined highlighting.
- Editing. The explorer never writes outside its output directory.

Prior art: `haskell-reviewer`, for the idea of a source view where
every name is a link. No code is taken from it (D5).

## 2. Running it

```
make explorer
```

- Reads the tracked files of the current checkout or worktree.
- Writes the pages to `build/explorer/`.
- Prints three lines on stdout, and nothing else: the path of the entry
  page, `build/explorer/index.html`; the number of unresolved names
  (§4.7); and the run's own wall time, `explorer: 1.3 s`, one decimal,
  off a monotonic clock (D36). §13's target is read from that line.
- Writes `build/explorer/unresolved.html`, the report itself (§4.7), and
  one line at the top of the entry page linking it.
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
| No extension, first line a `scheme --script` shebang (`bin/vhc-backend`, `bin/vhc-check`, `bin/vhc-core`, `bin/vhc-run`, and the fixture `nested/script`) | As `.ss` |
| `.chr` | Highlighting and links (§6) |
| `.scm` | Scheme highlighting, no links, no outline (D33); broken, a banner page like any Scheme file |
| Other text | Plain text |
| Not UTF-8, or a NUL byte (binaries) | A stub: name, size and why it isn't shown |

A text file is shown in full, whatever its size (D21).

Some test fixtures are broken on purpose. A Scheme or YCHR file gets a
plain-text page with a banner when the reader can't split it into
tokens, or when its brackets don't balance (for YCHR: when a clause
has no end). Anything else is read as far as possible (§5.1).

Output layout:

| Path under `build/explorer/` | What |
|---|---|
| `index.html` | Entry page: the full file tree |
| `tree.html` | The same tree, for the sidebar of every page (§4.1) |
| `src/<repo path>.html` | The page of a file |
| `refs/<repo path>.html` | The uses of the definitions of a file that has an entry (§8) |
| `names.html` | Every entry, by name (§8) |
| `unresolved.html` | The unresolved names, by file (§4.7) |
| `assets/` | The style sheet, the script and its data |

Every page is one complete HTML document with the whole file in it.
There is no virtual scrolling. The browser's find, select and copy
work as on any page. Copying code must not pick up line numbers.

## 4. Page features

### 4.1 Frame

- A header: the path of the file as breadcrumbs, a link to the entry
  page, a link to `names.html`, and the search box (§9). The header's
  first item is the entry link, and the report and the tree carry it too
  (D38): the tree's loads it in the top window, and the entry page's own
  title is no link, a link to itself being noise.
- A sidebar: the full file tree, with directories that open and
  close (D20). The tree is written once and shared by all pages (e.g.
  in a frame), not copied into each one: a copy is over 200 KiB, and
  there are some 2,400 pages. It must work with scripts off. With
  scripts on, it opens at the current file and marks it. A directory's
  contents sit one step right of its own summary, so a path reads as
  its depth (D37).
- For a `.sls` file, the library name is shown next to the file name;
  for a `.chr` file its module name, bare and without parentheses
  (`ir`, not `(ir)`), since a YCHR module has no parenthesised name to
  show. A `.chr` file the reader gave up on shows neither (D22, D45).
- Light or dark follows the OS setting. System fonts. No switch.

### 4.2 Lines

- Line numbers, each with an anchor `#L<n>`.
- Opening a page at `#L<n>` marks that line (CSS `:target`).

### 4.3 Highlighting

A fixed set of classes, the same for both languages where it makes
sense:

- comment, string, number or other literal, keyword — both languages;
- the name at a definition, `def`, and `def schema` for a schema
  constructor and a field label, whose generated names §6.4 builds from
  them;
- YCHR only: variable, directive, rule name, operator;
- unresolved (§4.7).

A page writes a marked run as `<span class="tok CLASS">`; CLASS is one of
eleven, and `page.sls`'s `highlight->class` is the only place they are
spelled: `comment`, `string`, `literal`, `keyword`, `variable`,
`directive`, `rule`, `operator`, `def`, `def schema` and `unresolved`.
The same function spells the five link classes, `use`, `use local`,
`use guess`, `use schema` and `use schema guess` (D45), and a second
place spells the sixth, `refs` (§4.4): a definition's name sits inside
`<a class="refs" href="HREF">`, around the anchored span, so the anchor
stays on the run and the link wraps it (D49). `literal` covers
a number, a char literal and an other literal such as `#t`; five marks
are filed as other literals, `#'`, `` #` ``, `#,`, `#,@` and `#;`, and
they stay plain, as the bare `'`, `` ` ``, `,` and `,@` do: none of them
is a value. The name at a definition is
`<span class="tok def" id="ANCHOR">`, or
`<span class="tok def schema" id="ANCHOR">` for a schema constructor and
a field label (D45), the id being the anchor a link to that definition
goes to (§4.4): a jump lands on the name and not on its line, so the ids
are on runs and the rows keep their `#L<n>` (D32). An unresolved name is
`<span class="tok unresolved">` (§4.7); a name from a library with no
file in the repo is plain text, with no class and no link. A use is
written as `<a class="use" href="HREF" title="TOOLTIP">` around the
name's own text, and one the file itself binds is `<a class="use local"
href="#L<n>" title="local: bound at line N">`: the tooltip says which
kind of link it is (§4.6), and the markup adds nothing to the text, so a
copy of the code takes the code alone (§3). A use of a name §6.4 or
§6.5 generates is `use schema`, `use schema guess` when it is a guess,
and a `.chr` page's guessed link is `use guess` (D42, D22). A class added
later is one more word there.

A variable's run is `<span class="tok variable" data-occ="N">`: a
variable is no link, so the run holds no `href` and no `title`, and
`data-occ` is the one attribute beside its `class`. N is the clause's
own place among the file's clauses from 1 (§6.3), and the script reads
the number and the name together, so one group is one name in one
clause (§9, D57).

Every class a page writes has a rule in `code-explorer/web/style.css`,
but for two words: `file`, on the report's file headings, which says
nothing the `<h3>` beside it does not, and `schema`, which only qualifies
`def` and `use`. The sheet names no class no page writes either, and the
script's own classes are its: `current` on the tree's link for the file
being read (§4.1, D31), `box` and `hits` with `kind` for the search box
(§9), `card` for the hover card and `occ` for the group a hover marks,
and `tree-box`, `hidden` and `reached` for the tree's filter and the
directory a crumb opened (D53 to D55). Each has its rule for the same
reason a page's has one: a reader who sees no mark has lost the sign.

### 4.4 Links

- A use of a name is a link to its definition, in the same page or in
  another one.
- The name at a definition is a link to its entry in the references
  page (§8). A local binder is not a link to a references entry: it has
  none. Its own name and its uses are links to its row, `#L<n>`, so a
  jump to a local is a history entry like any other (§4.5). The
  wrapper is §4.3's `a.refs`: one class for the link a page writes and
  for the page it leads to (§8, D49).
- A use of a local binder links to the row its binder is on, never to a
  `def:` anchor: a `def:` anchor belongs to a top-level definition,
  whose name one page holds once, and a local's scope is a few lines of
  one page (D32).
- A library name in an `import`, and a module name in `use_module`,
  link to that file's page.
- A link the resolver is not sure of is a **guess**. It has a dotted
  underline. §5 and §6 say when a link is a guess.

Anchors of definitions are built from names, not from line numbers
(e.g. the definition of `lower-top` in `vhc/backend/lower.sls` is
`src/vhc/backend/lower.sls.html#def:lower-top`). So a page doesn't
change when another file is edited without renaming anything. The
exact anchor scheme is the implementation's choice; it must give
different anchors to different definitions of one page. Here it is
`def:` and the name, with one `%HH` per byte of every character an
anchor can't hold, `:2`, `:3` and so on from a name's second definition
on, and `exp:` in place of `def:` for a name the file exports and does
not define, so the export list holds that anchor (§5.4, D32).

An anchor can hold a character a fragment must escape, and then the id and
the fragment are written escaped — `%HH` a byte, the same text on both
sides — and the link lands because a browser tries the raw fragment before
the percent-decoded one. Escaping the `%` itself, so that the href reads
`%25` and the two sides differ, is its own decision and was not taken.
Today 940 of the run's 13,476 definition links carry such a fragment and
18,095 use links carry it too: 642 distinct fragments, on the pages of 102
files for a definition's link and 209 for a use's, 215 pages in all. No
check can see the question, a check reading the href the page wrote (D56).

### 4.5 History

Every jump is a real link, to another page or to an anchor. So the
browser's Back button returns to the place the jump started from, and
links can be opened in a new tab. Nothing navigates by script without
a history entry.

### 4.6 Hover and outline

- Hover: the link on a *name* has a tooltip (`title`) that says what
  the name is and where it comes from: `top-level: defined in this
  file`, `local: bound at line N`, `(library name) path` for a name an
  import brings in, and `library (library name)` for a library name in
  an `import` (D32). On a `.chr` page they are the rows its links reach
  (§6.2, D45): `type: defined in this file` for a type the file itself
  declares, `type: defined in core` — the target file's own module in
  place of `this file` — for another file's, `constructor of T: defined
  in this file` and `constructor of top: defined in sx` for a
  constructor's, which name the type it belongs to, `constraint c/N:
  defined in this file` and `function f/N: defined in this file` for an
  entry the module's own export list holds, and `module M: path` for a
  module name in a `use_module`. A body's names are sites now, so a
  constructor's row reaches pages: on this repo's 57 `.chr` pages 90 of
  the 909 constructor tooltips are the file's own and 819 another
  module's (§6.3, D57). No `use_module` of this repo lists a `c/N` or a
  `fun f/N` entry; one that did would name the target file's module in
  place of `this file` (§6.2, §6.3). A rule's name and an export-list
  name are no link's target, so their two rows reach no page yet (§8),
  and a field's reaches none either: a field's own name is no name site
  anywhere (§6.1, D45). A `host:` call's
  row is the Scheme definition's: `top-level: defined in (checker hosts)`,
  the library's name where its file declares one and its path where not,
  with its guess's tail after it, ` (guess: one top-level definition of
  that name in the repo)` (§6.3, D57). A name a schema generates says the
  declaration it lands on: `type T`, `constructor C(f :: t, …) of type
  T` — `C()` when the constructor has no field —, `field L of
  constructor C` for a labelled field and `field i of constructor C` for
  a positional one, each followed by ` in (ychr ground-types M)` (§5.5,
  D42). A program's names the same: `constraint check_library/4 in
  (ychr generated checker)` and `program checker in (ychr generated
  checker)` (§6.5, D57). A guess says why, after the tooltip:
  ` (guess: N files named M.chr)`,
  ` (guess: no M.chr outside a test data directory)` on a Scheme page —
  ` (guess: N directories named P)` and ` (guess: no P outside a test
  data directory)` for a program's, whose third step counted directories
  and not files —, ` (guess: no M.chr in this directory or chr/)` on a
  `.chr` page, and ` (guess: another import provides it too)` where two
  imports of different files both provide the name (D42, D57).
- Outline: a list of the file's top-level definitions, in file order,
  each a link to its line. Exported ones are marked. For a `.chr`
  file: its types, constructors, field labels, constraints, functions
  and rules in file order, and the names its export list holds that it
  does not declare. A field is listed by the name §6.4 builds its names
  from — `mix-of` for the label `of`, `pt-1` for a positional field —
  and stands on its constructor's line (D45).
  The markup is `<details class="outline"><summary>Outline</summary>
  <ol>` above the code, before `<main>`, one `<li>` per definition:
  `<a href="#L<n>" title="TITLE">NAME</a>`, and
  `<span class="exp">exported</span>` after an exported one. TITLE is
  `definition at line N`, or `export at line N` for a name the file
  exports and does not define: the shallow resolver sees no definition
  of that name, and the outline says what the export list holds rather
  than call it a definition (D32). A name the file defines twice is
  listed twice and marked once, on its first entry. A file with no
  top-level definition gets no `<details>` at all: an outline to open
  with nothing in it is worse than none (D32).

### 4.7 Unresolved names

A name the resolver can't place is **unresolved**. It is shown with
its own style, so gaps in the resolver are easy to see.

Not counted as unresolved, and shown as plain text:

- names of `(chezscheme)` and `(rnrs)`: the explorer has a list of them,
  `code-explorer/data/{chezscheme,rnrs}-names.txt` (D30);
- names from libraries with no source in the repo, e.g. the
  `(rnrs lists)` of `tests/unit/data/scope/sets.sls`. A
  `(ychr ground-types M)` import is no such library while `M.chr` is in
  the repo: that file is the source, so its names link (§5.4, §6.4) and
  a file that imports it is judged like any other (D43). A
  `(ychr generated P)` import is no such library either while a
  directory of the run is that program: its names link to the rows their
  own files declare (§6.5, D57).
- not a `host:` call's name, whatever the file leans on: its only answer
  is a Scheme definition, and no Scheme use of a name nothing defines is
  reported anywhere else, so the leaning question would hide a name the
  repo has nowhere (§6.3's last bullet, D57).

`unresolved.html` lists the unresolved names by file, with links to
their lines: one row per site, so a name two places on one line is two
rows, and today's page holds 46,954 of them in all — 46,918 of names, in
46,617 distinct line-and-name pairs, and 36 of citations. It has three
sections (D29, D52): the **counted**
ones, every name that resolves to nothing except the case below; the ones
that are **not counted** — a name of a file that imports a library the repo
has no source for, when no file of the repo defines it, because such a
name may be that library's as easily as a typo, and the page says so: a
typo in such a file is invisible; and the **citations that find no
Note** (§7), by file, each a link to the line that cites it and the title
it names. The third section is not a gap in the resolver but a Note the
repo has not got, so it stands outside the total and inside no other
count.

`make explorer` prints the total of the first two sections, and writes
the page even at 0. The entry page carries one line linking it.
Unresolved names never fail a run or the CI (D14). Today the page's
three headings read `Counted: 46916`, `Not counted: 2` and `Citations
that find no Note: 36`, and the total line `46918 unresolved names:
46916 counted, 2 not counted.`

## 5. Scheme

The resolver is **shallow**: it works from the text of the files and
never runs the Scheme-checker (D3). This is good enough because the
dialect has no user macros apart from `match` (`STYLE.md`), so scope
follows from the forms.

That holds for `vhc/`, `checker/` and the tests. `spikes/` and a few
fixtures define their own macros (about 20 `define-syntax` forms).
Their uses are read as calls, so some names in them resolve wrongly
or not at all. That is accepted.

### 5.1 Reading

One reader for all Scheme files. It keeps the position of every token
and keeps comments (for highlighting and for Notes, §7). It must not
stop at the first thing it doesn't know: Chez-only syntax in unchecked
files is read as far as possible.

A `;` comment ends at the line's `\n`, so it keeps the `\r` of a CRLF
line end, unlike the YCHR reader's `%` (§6.1): such a comment's token is
one character longer than the line a page draws it on. No tracked Scheme
file shows it: the one file of the repo with CRLF line ends,
`tests/unit/data/crlf.txt`, is plain text.

### 5.2 Files

- A library: `(library NAME (export ...) (import ...) BODY ...)`.
- A program: an `(import ...)` form, then top-level forms. A later
  top-level `(import ...)` adds its names from there on (the `bin/`
  launchers have two).
- A file with no `import` is read as if it imported `(chezscheme)`.

### 5.3 Binding forms

The forms of the checked subset (`docs/checker.md`, "The closed
subset"): `define`, `lambda`, `case-lambda`, `let`, `let*`, `letrec`,
named `let`, `let-values`, `let*-values`, `guard`, `parameterize`,
`define-record-type` and `match`.

Also, since unchecked files use them: `letrec*`, `do`,
`define-values`, `define-syntax` (the name is a definition; the body
is not resolved) and `define-condition-type` (the condition name, the
constructor, the predicate and the accessors are definitions;
`vhc/runtime/exception.sls` exports such names).

The other forms of the subset bind nothing, but some of their parts
are not expressions:

- `case`: the keys of a clause (`[(pair quote) ...]`) are data;
- `cond`, `case` and `guard` clauses: `else` and `=>` are keywords;
- `quote`: all data. `quasiquote`: only the unquoted parts are
  resolved;
- `define-record-type`: the clause heads (`fields`, `mutable`,
  `sealed`, ...) are keywords.

Rules:

- A form head is a keyword only when no local or top-level definition
  of the file has that name.
- Any other form is read as a call: its head and arguments are
  resolved as expressions. This is a best effort for forms the
  resolver doesn't know.
- `match` patterns (`vhc/match.sls`, Note [match expansion]): a
  variable in a pattern is a binder for the clause body. `_` and
  `else` are not. The head `C` of a pattern `(C p ...)` is a use of a
  constructor, resolved as the paragraph below says. `()`, `cons` and
  `pair` heads are keywords.
- `define-record-type`: the record name, the constructor, the
  predicate and each accessor and mutator are definitions. Both
  spellings are read: `(define-record-type name ...)` with the default
  names, and `(define-record-type (name make pred) ...)`, and field
  specs with explicit accessor names.

The head `C` of a pattern `(C p ...)` is a use of a constructor: the
file's own top-level definition of that name first — a record's own name
is what a pattern over it spells — else the name a
`(ychr ground-types M)` import brings in, which is the constructor's own
name (§6.4's table offers `make-C` and `C?`, never `C`), else unresolved
(D44). No local binding and no builtin is asked about a head, so `list`
in a pattern is nobody's.

### 5.4 Imports

- `only`, `except`, `prefix` and `rename` are applied as R6RS says. A
  `for` wrapper is dropped.
- The file of a library `(a b c)` is `a/b/c.sls`. It is looked up
  from each parent directory of the importing file, nearest first, up
  to the repo root. This finds a fixture's own libraries before the
  repo's (D17).
- The exports of a project library are read from its header. An
  imported name links to its definition in that library. When the
  library imports the name itself, the link follows one more step.
  When the library exports a name it doesn't define (a fixture, or a
  form the resolver doesn't know), the link goes to the name in the
  export list.
- A name in an `(export ...)` list is a use of the file's definition.
  A name in an `only`, `except` or `rename` set is a use of the
  imported library's definition.
- `(ychr ground-types M)` is the generated library of the YCHR module
  `M` (§6.4). `(ychr generated P)` is the one of the CHR program `P`
  (§6.5).
- A library with no file in the repo gives plain names (§4.7).

### 5.5 Results

Each identifier in a resolved position is one of:

- a local, with its binder;
- a top-level definition of the file;
- an imported definition, with its file;
- a generated name, with its `.chr` declaration and the library name
  the import spells — which may be the constructor's own (D44);
- a primitive or external name;
- unresolved.

A `match` pattern's head takes the second or the fourth row and never
the third, as §5.3 says (D44). A link to a generated name is a guess
when the lookup of its YCHR module ends at step 3 of §6.3, or when two
imports of different files both provide it (§6.3). A program's maker is
the one generated name with no declaration of any file: its link is a
page and no anchor, and it is a guess when its directory was one of
several (§6.5, D57). A library name can't tie: the lookup of §5.4 stops
at the first file, and a program's `P` names one library (§6.5).

## 6. YCHR

YCHR is not a side language here. The checker is mostly CHR, and every
`core:` and `ir:` name in the compiler comes from a schema. A `.chr`
declaration is a definition like any other: it has an anchor, an
outline entry and a references entry.

### 6.1 Reading

A second reader. It keeps positions and comments, like the Scheme
reader. YCHR's syntax is a small part of Prolog's
(YCHR `docs/reference/language.md`, checked at the pinned commit):

- Comments: `%` to the end of the line. No block comments. The `\r` of a
  CRLF line end is no part of a comment's token, so a page's comment is
  never longer than the line it draws.
- Numbers: digits, or `digits.digits`. A `-` right before a number
  makes it negative. No hex, no exponent, no `0'c`.
- Strings: in `"`, with the escapes `\"`, `\\`, `\n`, `\t`. Any other
  `\c` is `c`.
- Atoms: a lower-case word, or anything in `'`. In a quoted atom `''`
  is one quote, and the string escapes hold.
- Variables: a word that starts with an upper-case letter or `_`.
- Operators: the longest run of the characters `\:=<>+-*/#@^~!&?`.
  `,`, `|` and `;` are tokens of their own.
- A `.` ends a clause, with or without a space after it, unless it is
  inside a number.
- Word operators and keywords: `is`, `when`, `mod`, `div`, `rem`,
  `fun`, `end`, `requiring`, `refining`, and the sixteen directive
  words of §6.2. `fun`, `end`, `is`, `when`, `requiring` and `refining`
  are YCHR's own operator table — `fun` a prefix operator at 500, `end`
  the reserved word past `maxPrec`, the other four infix — while `mod`,
  `div` and `rem` are the prelude's: it declares them with
  `op(400, yfx, …)` (`libraries/prelude.chr` at the pin), so YCHR's
  parser takes them as atoms, and a page classes them as the keywords
  they are in practice (D45).

The reader records whether an atom was quoted. A keyword is only a
keyword when it is not quoted: `'fun'(...)` is a term named `fun`,
not a lambda (`vhc/chr/core.chr` has such constructors).

A declaration is read, and so is a rule's or an equation's body: a
body's names are name sites, and §6.3 says what each links to. Two
things in a body are no site: the rule's own name, which is a
declaration and no use, and a variable, which is no link at all (§6.3).

### 6.2 Declarations

| Declaration | Defines |
|---|---|
| `:- module(M, [exports])` | The module. An export entry (`type(T/N)`, `c/N` or `fun f/N`) links to its declaration |
| `:- use_module(M)` | Nothing. `M` links to its file. `library(...)` modules are external |
| `:- use_module(M, [imports])` | The same, and only the listed entries come in. Each entry links to its declaration in `M` |
| `:- chr_type T ---> C(...) ; ...` | The type `T`, each constructor `C`, each field label |
| `:- opaque_type T` | The type `T` |
| `:- chr_constraint c(...), ...` (also `c/N`) | Each constraint, by name and arity. A constraint can have no arguments |
| `:- function (f(...) -> t), ...` | Each function, by name and arity |
| `name @ head <=> guard \| body.` (also `==>` and `\`) | The rule `name`, for the outline. A rule with no name has no outline entry |
| `f(...) -> body.` (also with `when guard`) | Nothing: an equation of the function `f` |

Exports and imports:

- A `type(T/N)` entry stands for the type and all its constructors
  and labels. `N` is the number of type parameters.
- A module sees its own declarations and what its `use_module`s bring
  in. Nothing else: names that a module doesn't export can't be
  reached, and imports are not exported again.
- The prelude is always in scope. A `library(L)` module brings in the
  names of that library only. Both are external (§6.3).

A type name inside a field, a constraint declaration or a function
declaration links to the type's declaration, in this module or in one
it uses. Types are looked up by name and number of parameters. YCHR's
own type names (`int`, `float`, `string`, `any`, `type_name`, `bool`,
`list`) are plain text. In a type, `fun(T, ...) -> R end` (or the
same in parentheses, without `end`) is a function type: only its
argument and result types are type names.

A quoted atom (`'vhc-core'`, `'let-values'`) is the name without the
quotes, here and in §6.4.

A declaration's anchor is §4.4's and takes the name the declaration is
known by (§4.4, D45): a type its name, a constructor its own, a field
`C-L` for the label `L` and `C-i` for the `i`th positional field, a
constraint and a function `name/arity`, a rule none at all — a rule is
no link's target — and a name the export list holds that the file does
not define `exp:` in place of `def:`. A field's anchor stands on the
label's own token, and a positional field's, which the source spells
nowhere, on its constructor's token after the constructor's own, with no
text of its own (`vhc/chr/ir.chr` writes `def:top-bndr` on its field's
`bndr`, and the fixture `nested/decl.chr`'s `pt(int, int)` gives
`def:pt-1` and `def:pt-2` on empty runs after `pt`) (§4.3, D35). A name
two declarations share takes `:2`, `:3` from the second, so
`vhc/chr/ir.chr`'s type and constructor `top` are `def:top` and
`def:top:2`.

YCHR has more directives, which the repo doesn't use: `open_function`,
`class`, `open_class`, `extend_function`, `extend_class`,
`extend_class_type`, `inline`, `constraint_use`, `macro`,
`macro_decls`, macro clauses `Head ---> [Goals].`, and other export
entry shapes (`type(T/N, [C, ...])`, `macro(N/A)`, `op(...)`). They
are highlighted as directives and define nothing. Names inside them
are not resolved.

### 6.3 Rules

Inside a rule or a function equation, a name is a site (§6.1):

- a term `f(...)` is looked up among the names in scope (§6.2). YCHR
  has one namespace for constraints and functions, by name and arity,
  and one for constructors, by name only. Where the term stands
  decides:
  - a rule's head, a goal of a body and a `when` guard's conjunct: a
    constraint or a function;
  - an argument, an item of `[...]`, an operand of `is` or `=`, and a
    term after an equation's `->`: a function, else a constructor;
- `f()` is `f` with no arguments. An atom alone is looked up the same
  way: a constraint or function with no arguments, or a nullary
  constructor;
- one match: a link. YCHR rejects a name with two providers, so
  several matches only happen in code that doesn't compile: the link
  goes to the first, as a guess. Two imports of the same file are one
  answer written twice and no guess; two of different files that both
  provide the name are (`(guess: another import provides it too)`,
  D44);
- no match: plain text when the language has the name, else
  unresolved (§4.7). The language's names are seven the renamer
  reserves — `true`, `false`, `tell`, `quote`, `get_field`,
  `set_field`, `new_record` — and three lists in `code-explorer/data/`:
  the prelude's, which every module has, and `lists`' and `strings'`,
  each for a module that imports it. They are copies of YCHR's
  `libraries/*.chr` at the pinned commit, and the run's own
  declarations are asked before them, never between a position's two
  rows: a name a file declares is the file's, and the language answers
  only what no declaration of the run holds (D57);
- a lambda `fun(X) -> ... end` binds its variables for its body. It
  is not a call of a function named `fun`;
- a variable is not a link: its run carries the clause's number, which
  §4.3 defines, and a mark is that number and the name together (§4.3,
  §9, D57). Not `_`: each `_` is a variable of its own and carries no
  number, and `_Foo` is a named variable;
- forms the repo doesn't use (`M:name(...)`, `fun name/arity`) are not
  resolved;
- `host:f(...)` calls the Scheme procedure `f`. The explorer can't
  know which library the build gives to the generated code, so it
  links `f` to the one top-level Scheme definition of that name in
  the repo, as a guess, and says so (§4.6). Several — two in one file
  as much as one in each of two — or none: unresolved.
- a quoted atom is the name it spells, the quotes no part of it:
  `'fun'(X)` is a term named `fun` and not a lambda (§6.1).

The file of a module `M` is `M.chr`. The lookup follows the build
(the `.chr` groups in the root `Makefile`: a group sees its own
directory and `chr/`), in this order:

1. the directory of the using file;
2. `chr/` at the repo root;
3. any other `M.chr` in the repo. With several, the one whose
   directory shares the longest prefix with the using file wins, the
   first in path order when two share as much, and the link is a guess.

For a Scheme file there is no "own directory" rule that fits: the
importer is rarely next to the `.chr` file. This is the lookup for
`M` in `(ychr ground-types M)`: when one such `.chr` file exists
outside test data directories, it wins, and the link is not a guess.
Else step 3 (D17). The `MOD` of a program's `MOD:NAME/ARITY` is no
such answer: it is the module whose file declares the name the
program's library exports, and no lookup chooses it (§6.5, D57). `P`
itself, `(ychr generated P)`, takes this rule over the run's
directories (§6.5).

A **test data directory** is one whose path has a component exactly
`tests`: `code-explorer/tests/...` is one, `code-explorer/chr/` is not
(D45). A module whose `.chr` the run does not have is a library with no
file, so its names stay plain text (§4.7), and a `.chr` the reader gave
up on is no module's file at all (§3). An entry a `use_module` lists is
admitted for a declaration of its own row — `type(T/N)` for the type
alone, not its constructors and labels, `c/N` for a constraint, `fun
f/N` for a function — so a constructor or a field label comes in only
with a `use_module` that has no list (D45).

### 6.4 Generated names: schemas

`(ychr ground-types M)` exports, for the types of module `M`
(`checker/schema.sls`, Note [Generated names]):

| Declaration | Scheme names |
|---|---|
| Type `T` that has at least one constructor (`typePredName` gives nothing for one that has none, which is also why an opaque type gets none) | `T-type?` |
| Constructor `C` with fields | `make-C`, `C?` |
| Nullary constructor `C` | `C`, `C?` |
| Field `L` of `C` | `C-L`, `C-with-L` |
| Unlabelled field number `i` of `C`, from 1 | `C-i`, and no `C-with-i`: a positional field has no updater |

The explorer computes these names from the `.chr` source (D10). It
does not read the generated schema files under `build/`.

The library exports every type the file declares, in its `:- module`
list or not: `tools/gen-types.sh` runs `ychr scheme-types` with `--all`.
`checker/infer.chr` declares seven such types — `dkey`, `or_pend`,
`rec_role`, `refine`, `rfield`, `tys_kind`, `uq_form` — and
`build/gen/ychr/ground-types/infer.schema.scm` carries their `T-type?`
names (D46).

Each such name in Scheme, after the import's prefix is removed, links
to the type, constructor or field. A `match` pattern head `C` links to
the constructor.

The table holds for every type, with one constructor or several, with
or without parameters. YCHR refuses a schema where two declarations
give the same Scheme name, so a name has one target. A positional field
gets `C-i` and no `C-with-i`, `i` counting the constructor's fields from
1, so `pt(int, int)` gives `pt-1` and `pt-2` (G14).

YCHR escapes a source name with a character outside ASCII letters,
digits and `! $ % & * < = > ? ^ _ ~ + - . @`, or that starts with a
digit or one of `+ - . @`. The explorer doesn't copy the escaping:
such names stay unresolved and are reported. The check is per name, not
per declaration: `q('a b' :: int)` keeps `q-type?`, `make-q` and `q?`,
and only the names that would spell the escaped label are left out. A
module whose own name needs escaping is out of scope: the library is
named `(ychr ground-types <escaped M>)` and the explorer does not decode
it (`chr-schema.ss`'s Note says so). The repo has none of either today
(D46).

### 6.5 Generated names: programs

`(ychr generated P)` is the library of a whole CHR program, not of one
module. A program is a directory, and `P` is the directory's base name:
the build names a group after it (`CHR_PROG := checker`). A directory
is a program only when a Scheme file of the run imports it as
`(ychr generated P)`: `checker/session.sls` is the run's one file that
imports a program, and `checker` is that program. A program need have
no `P.chr`, and a test's fixture may stand in for one the run has not
got: `code-explorer/tests/unit/data/makerless/` holds a program's one
module and no maker file, and no Scheme file imports it — the unit
tests pass its name in.

A program is made of its directory's `.chr` files and the repo's
`chr/`, which every group sees. One of those files is one of the
program's modules when its base name is the module it declares, the
rule §6.3's libraries follow, and a name is the library's when that
module's `:- module` export list holds it.

It exports the session maker `P`, and each exported constraint as
`MOD:NAME/ARITY`, where `MOD` is the module that declares it (e.g.
`checker:check_library/4` and `sigs:tell_sigs/1`, both from
`(ychr generated checker)`).

- A constraint name links to the `chr_constraint` declaration of
  `NAME/ARITY` in `MOD`'s own file, by membership and not by a
  lookup: the library has the name because that file's export list
  holds the declaration, so the link lands on the anchor that
  declaration minted and no such link is a guess (§4.4, D57).
- The maker links to `P.chr`'s page when the program has one
  (`checker/checker.chr`), and is plain text when it has none. A maker
  is no declaration of any file, so its link names the page and no
  fragment (§4.4, §5.5).
- The library name itself links to `P.chr`'s page too, and is plain
  text when the program has none (§4.4, §4.7).
- The library also exports a short `NAME/ARITY` for a name that is
  unique across the program, and internal names. No Scheme file of the
  repo writes one: they are not resolved, and a use of one is the
  plain text a library with no source gives (§4.7).
- Which of a name's programs a file means is §6.3's rule over the
  directories: one directory outside the test data directories is the
  program's and no guess; several, or none, are step 3's over all of
  them and a guess whose tail counts them — one for a lone candidate
  under a test data directory. The maker's link is the one that can be
  guessed — a constraint's file is its own module's — and the tooltip
  says why (§4.6, D57).

## 7. Notes

`STYLE.md` sets the convention: a block comment `#| Note [Title] ...
|#` defines a Note, and comments cite it, as in `See Note [Title] in
(lib)`. The code is looser than the guide, so the rules are:

**Definitions.**

- Scheme: a block comment that starts with `Note [Title]`.
- YCHR: a `%` comment line that holds only `Note [Title]`. The Note
  runs to the next such line or to the end of the comment block. One
  block often holds several Notes.
- A Note is a definition: anchor, outline entry, references entry.
- Notes in other files (Haskell, Markdown) are not definitions.

**Citations.** Any other `Note [Title]` in a comment of a Scheme or
YCHR file is a citation, with or without "See".

- A title can be split over two comment lines. The lines are joined
  before the title is read.
- `Notes [A] and [B]` cites both.
- The target is what follows `in`: a library `(lib)`, or a file name
  (`ty.chr`, `primops-narrow.sls`), looked up as in §5.4 and §6.3.
- With no `in`: the same file. When the Note isn't there, the one
  Note of that title in the repo, as a guess.
- A citation that finds no Note is plain text. This is common and
  not an error: GHC's Notes and the plugin's are cited too. The
  unresolved report lists such citations apart, and they don't count
  in the total (§4.7).
- A citation that finds its Note is a use of it, so the Note's
  references entry lists it, with the line's text, as a use of any
  definition is listed (§8, D52). A guessed one is marked on its row as
  any guessed use is. Today the run's 240 Note entries take 962 use rows,
  and 36 citations find no Note (D57).

## 8. References and the name index

For each file with definitions, `refs/<repo path>.html` has one entry
per definition, with an anchor. An entry lists the uses of the
definition across the repo, grouped by file. Each use shows its line
number and the text of the line, and links to the line.

- Definitions with an entry: every definition a page writes an
  anchor for, which includes the names a `define-record-type` mints —
  a use of `make-point` or `point-x` links to those. One anchored name
  has no entry: a name a file only exports, `exp:` (§4.4, §5.4). A
  `.chr` rule's name is not one of these, since it has no anchor at all:
  a rule is no site besides its own declaration (§6.2).
- Uses of a constructor include its Scheme generated names, `match`
  pattern heads, and the constructor names a rule body spells (§6.3,
  D57).
- A constraint's entry and a function's take a body's names too, and an
  import's: an entry of a `use_module` list links the declaration it
  names (§6.2).
- A `host:` call's procedure is a use of the one top-level Scheme
  definition the run found for it (§6.3).
- Uses that are guesses are marked, the row's link taking the class
  `guess`.
- A local binder has no entry. Its uses are shown by the script (§9).
- A Note (§7) has an entry like a definition's, and a citation of it is
  one of its uses.

A page is one document with the frame (§4.1) and a header: the two head
links, then `References:` and the file's own name, a link to the page
the entries belong to. The entries follow in the file's own order. An
entry's heading is its anchor and, after the name, the kind as one word
— `definition`, `record`, `condition`, `syntax`, `type`, `constructor`,
`field`, `constraint`, `function` or `note` — because two declarations
of one file may share a name and the word is what tells their entries
apart. Under the heading, one `<h3>` per using file and its rows. An
entry nothing uses keeps its heading and says `No use in the repo.`

`names.html` lists every definition that has a references entry: name,
kind, file. Sorted by name, ties by the file's path, then by the line,
then by the anchor, so one name defined twice in one file is two rows and
the order is the same in every run. A row links the name to its
definition and the file to its references entry. The page counts itself
above the table:
`14240 definitions.` The same rows are written again as
`assets/names.js`, one classic script assigning one global, which is the
data the search box reads (§9): it is generated from the index's own
rows rather than read back from the page, and a check compares the two.

## 9. The script

The pages must be fully usable with scripts off (D15). One
hand-written script adds comfort:

- **Search box.** Typing filters the definitions by name and shows the
  best matches as links. The data is the same as `names.html`, loaded
  from `assets/` with `<script src>` when the box is first used. A
  result ranks an exact name before a name the query opens before one
  the query sits inside, and breaks a tie by the shorter name, then by
  the name, then by the file; at most twenty are shown. The box is on
  the pages whose header holds the name index's link — a file's page and
  a references page, 2,371 of the 2,375 — since a reader one click from
  a definition should not have to go back for one; the link is the rule,
  a page that lacks it being no page of a file. The four pages without a
  box are the entry page, `tree.html`, the report and the name index
  itself, all four of which carry a header.
- **Hover card.** Shows the tooltip text at once, in a card, in place
  of the browser's slow tooltip. The card stands clear of the row the
  link is in and of the row it points at, above them or below them, and
  the link's own `title` is emptied while it shows, so the browser's
  tooltip cannot race it. One corner is excepted, and only that one:
  where the window has room on neither side the card is held inside the
  window and may cover code, since a card pushed off screen is no card at
  all. A page that moves under the card — a scroll, a resize, a page
  restored from the cache — takes the card away. The sidebar keeps the
  browser's own tooltip: `tree.html`'s links name a path, which the tree
  already says, and a card over it would be noise (D54).
- **Occurrences.** Hovering or clicking a local name (Scheme) or a
  variable (YCHR) marks its binder and all its uses. One group at a
  time, and leaving the link takes the mark away. A YCHR variable's
  group is its clause and its name, which is the run's `data-occ`
  (§4.3): a group of one still marks, since a name a clause writes once
  is a name to see (D57).
- **Tree filter.** A box at the top of `tree.html` that hides the paths
  that do not hold what is typed, opening the directories on the way to
  the ones that do, `Ctrl-K` to reach it and `Escape` to clear it (D39).
  The search box above finds a name; this finds a file, which is the
  other half of finding your way. The filter puts back the directories
  the reader had open before its first keystroke, on `Escape` and on a
  cleared box alike, so a search never shuts what a reader opened by
  hand. `Ctrl-K` reaches the box from the page as well: the page's
  script asks the frame for it, one document on `file://` being unable to
  focus another's control.
- **Crumbs into the tree.** A breadcrumb names a directory, so a click
  on one opens that directory in the sidebar beside the page and marks
  it, and the page stays where it is (D39). The page sends the frame one
  message, carrying the directory and nothing else, and takes the click
  itself only when the message went: a browser that refuses it, and a
  page with no frame to send to, both leave the default alone, so the
  page navigates and the crumb's href is the road — the same road as
  with scripts off, and never a dead click. The crumb keeps its
  `index.html#d:<path>` href: with scripts off, and with a modified
  click, that is the road to the same directory.

Rules:

- Plain JavaScript, one file, no build step, no packages.
- The logic that can be tested without a page is kept apart from the
  page glue, so `node --test` can run it (§12): ranking names, the
  occurrences of a page, where a card goes, and the tree's filter all
  are such functions, and the glue around them only reads and writes
  the document.
- No `fetch`, no storage, no network. A page and the frame it holds
  are one document tree: what one tells the other stays between them
  and nothing leaves the browser (§9's crumbs, D39).

## 10. Architecture

The explorer is written in VHC's Scheme dialect and typed by the
Scheme-checker (D6). Data types are YCHR schemas, as in the rest of
the repo.

It may import `(vhc std)`, `(vhc match)` and other general VHC
libraries. It must not import checker internals such as
`(checker read)` or `(checker scope)`: the two tools stay independent
(D7).

Three steps, like separate compilation (D11):

1. **Index.** Read every file and collect its interface: what it
   exports and defines at top level, its YCHR declarations, its
   Notes, each with its anchor.
2. **Pages.** For each file: resolve its names against its own text
   and the interfaces, write its page, and produce a record of its
   uses of definitions.
3. **Link.** Merge the records. Write the references pages, the name
   index, the search data, the unresolved report, the entry page and
   the sidebar's tree.

The steps grow with the milestones (§14): X0 has no index and its
link step writes only the entry page and the tree.

Lookups that need the whole repo (`host:` calls, a Note cited without
its file) use the interfaces of step 1.

A page must not hold anything that changes when another file changes
its lines. That is why anchors are names (§4.4) and why uses are
listed in separate pages (§8), and why the sidebar's tree is shared
(§4.1). A page does change when a file it refers to renames or
removes a definition.

There is no cache (D12). The steps make one possible later: a file's
page would be reused when the file and the interfaces it used are
unchanged.

At the end of a run the generator checks its own output: every link
it wrote points to a page and an anchor that it wrote. A dangling
link is a bug and fails the run.

Layout:

| Path | What |
|---|---|
| `code-explorer/*.sls` | The libraries, `(code-explorer NAME)` |
| `code-explorer/chr/` | Its schemas: `cx_page.chr`, the page's own records; `cx_scheme.chr` and `cx_chr.chr`, one per language. Module names start with `cx_`, since module names are unique in the repo |
| `code-explorer/bin/` | The launcher |
| `code-explorer/web/` | The style sheet, the script, the script's tests |
| `code-explorer/tests/` | Scheme tests and fixtures |
| `code-explorer/docs/` | This file |
| `code-explorer/ychr-commit` | The YCHR commit the explorer was checked against (§12) |

The language-specific parts (reading, resolving) and the shared parts
(pages, records, link step) are kept apart, so another language can
be added without a redesign (§15).

The shared half is `text`, `anchor`, `markup`, `page`, `link`,
`file-kind`, `unresolved`, `refs`, `note-text`, `note-lookup` and
`names`; the Scheme half is `scheme-read`, `scheme-import`,
`scheme-resolve`, `scheme-index` and `scheme-markup`; the YCHR half is
`chr-words`, `chr-builtins`, `chr-read`, `chr-decl`, `chr-schema`,
`chr-program`, `chr-index` and `chr-markup`. A language's layers only
ever go down — `chr-read` reads, `chr-decl` reads declarations,
`chr-index` places them across files, `chr-markup` draws — and `main` is
the one file that imports both halves' tops: `chr-read`, `chr-index` and
`chr-markup` beside `scheme-read`, `scheme-resolve`, `scheme-index` and
`scheme-markup`. Inside the YCHR half `chr-index` asks `chr-schema` for a
module's §6.4 names, `chr-program` for a program's §6.5 names and
`chr-builtins` for the language's, and one file crosses between the
halves: `scheme-import` asks `chr-index` for the file a
`(ychr ground-types M)` import names, and `chr-program` for the program
one names. `note-lookup` owns the walk up the directories the two halves
share, so a module's file is found once for both: `chr-index` and
`scheme-import` both ask it, and neither half writes the walk again. So
`chr-index` and `scheme-index` never import each other,
and `unresolved` is shared while it reads the Scheme half's resolved
names (§4.7).
The three schemas are `chr/cx_page.chr` (the page's own records, which
the shared half imports), `chr/cx_scheme.chr` and `chr/cx_chr.chr`
(D45).

## 11. Build, checks and CI

Targets, run from the repo root:

- `make explorer`: §2.
- `make explorer-ci`: builds the explorer, runs the Scheme-checker on
  it, runs its Scheme tests, the script tests and the smoke test
  (§12). It needs `node`, and says so when it's missing.

`make ci` doesn't run the explorer's checks, and `make explorer-ci`
doesn't run VHC's (D13). So the explorer's sources are not added to
the lists that `make build` and `make check` use (`SLS`,
`CHECK_TYPED`). They get their own lists, used only by the explorer
targets. The typed list names the source files: the checker takes
every `.sls` under a directory it is given, fixtures included.

CI runs the two as separate jobs. The explorer job still needs VHC's
build (generated types, `(vhc std)`, the checker), and `make build`
checks the whole toolchain, GHC and cabal included. So X0 must repeat
or share the setup steps of the first job.

The explorer is kept out of what VHC ships: it lives outside `vhc/`,
and no install or packaging step may pick it up.

Shared files. The explorer can't be fully apart from VHC's build. The
first milestone (X0) does the needed edits in one goal:

- the root `Makefile`: the two targets with their own source lists,
  and `code-explorer/chr` as a `.chr` group of its own, given only to
  the explorer's `gen-types.sh` call (D27);
- `checker/prims/chez.scm`: signatures of Chez primitives the
  explorer needs and the table lacks;
- `.github/workflows/ci.yml`: the second job, with `nodejs`;

After X0, any goal may edit the explorer's own part of the root
`Makefile` (its source lists and targets), e.g. to add a source file.
A new primitive signature is the only other planned reason to touch a
VHC file. Anything else is a stop-and-ask. A task that edits a VHC
file must also pass `make ci`.

A VHC change to the checker can break the explorer's typed check.
VHC's `make ci` doesn't see it: the explorer's CI job does, or the
next explorer goal. The human decides who fixes it.

The explorer has its own workflow, `EXPLORER_WORKFLOW.md` in
`vhc-dev`. VHC's `WORKFLOW.md` doesn't apply. A goal is one milestone
(`X0`, `X1`, ...), with tasks and no stages. Goals are in
`vhc-dev/code-explorer/goals/<goal>/`; branches `x1/name`; worktrees
`.worktrees/x1`; commits `X1/T01: ...`. Decisions
are the `D<n>` of this file, not of `docs/spec.md`. Scheme style is
the repo's `STYLE.md`.

## 12. Tests

- **Scheme unit tests** for the readers, the resolvers, the generated
  names, Note links and the link step. They compare resolver results
  as data, not as HTML.
- **Fixtures**: small Scheme and `.chr` trees under
  `code-explorer/tests/`, with expected results. The build and the
  typed check must not pick up fixture files.
- **Page tests**: a few golden pages, to catch broken HTML, anchors
  and escaping.
- **Script tests**: `node --test` on the script's logic, and
  `node --check` on the file. No packages, no browser automation
  (D16). The page glue is tested by hand at each goal hand-off. Today
  there are 39 cases over the four files of `web/test/`.
- **YCHR pin test**: `code-explorer/ychr-commit` holds the YCHR
  commit that §6 and the lists of built-ins were checked against. A
  test fails when it differs from `tools/ychr-commit`. To fix it:
  check YCHR's changes to the syntax, the name rules and
  `libraries/*.chr`, update the explorer, then the file (D26).
- **Smoke test**: a full run on the repo itself, through the generator
  that `make explorer` runs, into a scratch directory of its own, reading
  the file list from `git ls-files` itself. It fails when the run fails (a
  dangling link is the run's own failure, §10), when a tracked file has no
  page or a page belongs to no tracked file, when a page is empty, when a
  page's `?current=` is not a link in `tree.html`, when a file whose page
  holds a definition has no references page, or a references page's entries
  are not its file's definitions, or its `?current=` is not its file's page,
  when a definition's name is not a link to its own entry, when the name
  index's rows are not the run's entries, or one of them does not link a
  definition and the entry it belongs to, or the rows are out of name order,
  or `assets/names.js` is not the index's rows in the same order, when a
  page with a header does not link the index once at its own depth, or a
  page of a file or of references does not load the one script, or a root
  page does load one or links the index, or the index itself is not one
  document with no frame, when the entry page's count is not the tracked
  files or its report link is not the report's total, when the report's
  total is not its first two sections, not their sum, or not the count the
  run printed, or its third section is counted in that total, when a counted
  name is missing from the counted section or a report link is no page the
  run wrote, when a tree or an asset is missing, when a Scheme page carries
  no token span or a broken page and a broken `.scm` carry no banner, when a
  `.chr` page carries no token span or a broken `.chr` carries no banner,
  when a `.chr` page does not name its module in a `lib` span or loses its
  outline or its `def:` anchor, when a Note's title is not a link to its
  references entry, or is not drawn on its comment's first line, or a
  citation's word is not a link to the Note it names (D51, D52), when a
  `.chr` type name, a `use_module`'s module name or a guessed link does not
  reach the page it opens (and the anchor, where the link names one), when a
  generated schema name or a guessed one does not land on the element its
  declaration's anchor stands on, when a pattern head does not land on its
  constructor's, when a head nothing owns is not plain text, when
  `bin/launch.ss`'s `tool` is not counted or the `d:g` of
  `tests/unit/data/scope/sets.sls` is, and when any of the nine walks of
  the done-when fails: a local use to its binder's row, a top-level use to
  its definition, an imported one to the other page's anchor (D36), a
  generated schema name or a `match` pattern head to its `.chr` declaration
  (D48), a constructor in `ir.chr` to its references entry and a row of that
  entry to the Scheme line that uses it, a `See Note [...]` comment to its
  Note (D56), a rule body's goal to its declaration — in its own file,
  `checker/infer.chr` line 575's `env`, or another module's,
  `checker/checker.chr` line 27's `infer_groups` —, a program's
  `checker:check_library/4` to `checker.chr.html`'s `def:check_library/4` and
  its maker `checker` to that page with no fragment (D57). The fourth walk
  is the run's four names — `ir:make-top`, `ir:fun?` and `ir:top-rhs` of
  `src/tests/unit/ir-schema.ss.html` and `core:nonrec` of
  `src/tests/unit/lower.ss.html` — each a plain `<a class="use schema">`
  whose href resolves from its own page's directory to
  `ir.chr.html`/`core.chr.html`, whose fragment is the anchor its row names
  — `def:top:2`, the constructor's, and not the type's `def:top` — and
  whose element carries the name the tooltip's own words name (D48). Each
  of them a plain navigation, on whole pages, and the check asks both. Two
  checks stand beside the walks: a body variable's runs carry their
  clause's number and no anchor of the name is anywhere on the page, two
  clauses of one name being two groups (§4.3, §6.3), and a name the
  language has is plain text while a name nothing owns is counted (§4.7).
  It prints the page count, the file count, the run's time and the
  unresolved count, and warns when the run is over §13's target.

## 13. Performance

A full run on the whole repo takes under 10 seconds on the human's
machine (D12). The smoke test prints the time and doesn't fail on it,
since CI machines differ; over the target it warns, which one run did:
12.7 s while other builds shared the machine. Quiet, the runs print 3.7
to 5.5 s here against 3.6 to 3.8 s on the tree before X3 — the
references pages, the name index and its data are written by the same
pass — and 5.0 to 6.0 s back to back on another day. The range is the
machine's and not the run's.

When a full run is over the target, that is a stop-and-ask: optimise,
or add the cache (§10).

Size today: 1,832 tracked files. 292 `.sls`, 302 `.ss`, 57 `.chr` and
34 `.scm` files hold 319,279 lines; the 312,226 of the `.sls` and `.ss`
files are the ones X1 highlights, and the 6,359 of the `.chr` files join
them (D18). The 1,103 pages that write no marked run add 230,469 line
rows and 50,379,356 bytes of markup (mostly `.tsv` and `.vcore`; six
`.tsv` files are over 1 MiB each), and 47 files get a stub. A full run
writes 2,375 pages — 1,832 of files, 539 of references and 4 of
root — and
175,053,156 bytes in all: 141,662,164 of file pages, 24,022,560 of
references pages, 8,279,738 of the four root pages and 1,088,694 of the
three assets. The biggest pages are three `.tsv` files of 5,482,107,
5,473,424 and 3,776,350 bytes, then `unresolved.html`'s 4,787,145, the
largest references page's 3,107,060 (`refs/vhc/runtime/primops-int.sls.html`)
and `names.html`'s 2,991,803; `assets/names.js`, the same rows as the
last of those, is 1,040,625 bytes. Those totals count the page of this
document too, which is one of the pages the run writes: the figures are
what this tree measures to the byte, and this paragraph's own length is
inside them.

## 14. Milestones

Each one ends with a tool the human can run and try.

### X0: skeleton

- The shared-file edits of §11.
- `make explorer`: a plain-text page for every tracked file, with line
  numbers and `#L` anchors, stubs for binaries, the header with
  breadcrumbs, the sidebar, the entry page.
- `make explorer-ci`, with the smoke test and its timing, the YCHR
  pin test and a first golden page test.

Done when: both targets pass from a fresh clone, CI runs the two
jobs, and every tracked file has a page.

### X1: Scheme

- The Scheme reader, highlighting and the resolver of §5, without
  generated names.
- Links, tooltips, outline, import links. The library name next to
  the file name.
- `.scm` highlighting. The banner page for a broken file.
- The unresolved report.

Done when: in `vhc/backend/lower.sls`, the human can follow locals,
top-level names and imported names to their definitions, and come
back with Back.

### X2: YCHR schemas

- The YCHR reader and highlighting.
- The declarations of §6.2, type links, `use_module` links.
- Generated schema names (§6.4): Scheme links into the schemas, with
  the first guesses.

Done when: `ir:make-top`, a predicate such as `ir:fun?`, a field
accessor and a `(core:nonrec ...)` pattern each link to `ir.chr` or
`core.chr`.

The fourth walk of §12 is the check: on the run of this repo each of the
four names links to a `def:` anchor of `ir.chr.html` or `core.chr.html`
whose element carries the declaration's name as the source spells it —
`fun`, written `'fun'` — and the smoke test fails when one of them is not
written (D48).

### X3: references and search

- The link step: references pages, the name index. Definition names
  and the header's `names.html` link become links.
- Notes (§7).
- The script: search box, hover card and occurrences of Scheme
  locals, the sidebar's tree filter and keyboard, and crumbs that open
  their directory in the tree, with its tests.

Done when: from a constructor in `ir.chr`, the human sees all its
Scheme uses; a `See Note [...]` comment links to the Note.

The two walks of §12 are the check: on the run of this repo,
`vhc/chr/ir.chr`'s constructor `top` is a link to
`refs/vhc/chr/ir.chr.html#def:top:2` and a row of that entry leads back
into `src/tests/unit/ir-schema.ss.html` at the line that uses the name;
and `src/checker/ast.sls`'s citation, split over two lines, is a link to
its Note. Each is its own check, and each was proved red with its feature
removed — the constructor's references entry, and the two-line window a
citation's title is read over — and the smoke test fails when either is
not written (D56).

### X4: YCHR rule programs

- Rules and functions (§6.3): a body's names are sites, a `host:` call
  reaches its Scheme definition, and a variable's runs carry their
  clause for the script to mark (§4.3, §9).
- Generated program names (§6.5): the maker, and `MOD:NAME/ARITY` by
  membership.
- References entries for constraints and functions, and their uses in
  rules and in Scheme (§8).

Done when: in `checker/infer.chr`, a constraint in a rule body links
to its declaration, and `checker:check_library/4` in Scheme links to
`checker.chr`.

The three walks of §12 are the check, and on the run of this repo they
read: `checker/infer.chr` line 575's `env` a link to its own page's
`#def:env/1`, and `checker/checker.chr` line 27's `infer_groups` a link
to `infer.chr.html#def:infer_groups/2`; `checker/session.sls`'s
`checker:check_library/4` a link to `checker.chr.html`'s
`def:check_library/4`, an anchor whose element carries `check_library`
and whose page is the module the name's `MOD` spells; and its maker
`checker` a link to `checker.chr.html` with no fragment. The two checks
beside them pin what a variable's runs hold — their clause's number, a
second clause of the same name, and no anchor of the name anywhere on the
page — and that a name the language has is plain text while a name
nothing owns is counted. Each is its own check, and each was proved red
with its feature removed — the body's sites, the program's two names, the
`data-occ` run and the miss rule — and the smoke test fails when one of
them is not written (D57).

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

- **Fixtures and the build.** Fixture `.chr` files under
  `code-explorer/tests/` must stay out of the `.chr` groups and of
  the unique-module-name check. This holds: only `chr` directories
  under `tests/` are searched, and the fixture tree is not one. It is
  a check, not a hope: the golden page test fails when a `fixtures`
  path reaches make's build or the typed check (its check `golden: the
  build names no fixture`).
- **Large pages.** Six pages are over 2.5 MB: three `.tsv` files at 5.5,
  5.5 and 3.8 MB, `unresolved.html` at 4.8 MB (the `spikes/` counted
  section is most of it), the largest references page at 3.1 MB and
  `names.html` at 3.0 MB. If any of them makes the browser slow or a run
  miss its target, that is a stop-and-ask; none has been reported slow.

## 17. Decision log

All decided by the human on 2026-11-29, unless marked "default": a
default the human approved as part of a list, or that the draft
proposes. A row's id is the order the row was *written*, which is why
D45 to D47, the rows three middle tasks owed, follow D44: the last task
of X2 wrote them, from those tasks' measurements. D49 to D56 follow D48
for the same reason: X3's last task wrote them, from the branch's own
measurements. D57 follows D56 for the same reason: X4's last task wrote
it, from the branch's own. An addendum says which milestone wrote it, and
a figure an older row already states stays that row's own measurement.

| Id | Decision |
|---|---|
| D1 | The tool lives in `code-explorer/` in the VHC repo. It is an internal tool, not part of the user installation. Its goals live in `vhc-dev/code-explorer/goals/`. Its workflow is its own file, `EXPLORER_WORKFLOW.md`: lighter than VHC's, and nothing in `vhc-dev` is shared (2026-11-30; first: a shared `WORKFLOW.md`) |
| D2 | Only a source view. No docs view, no diff mode, no keyboard shortcuts, no accessibility rules, no user-defined highlighting |
| D3 | Shallow resolution only. The Scheme-checker and VHC are never run. Simpler, covers unchecked files too, and keeps the tool independent. Costs: no types, and some names stay unresolved |
| D4 | VHC Core and the IR are not in v1. Rejected for now: reading pre-dumped Core and IR files |
| D5 | No code from `haskell-reviewer`. The two tools are only alike on the surface; this one is simpler and tied to one code base. Rejected: a Haskell server with a SolidJS frontend ported from it |
| D6 | Written in VHC's Scheme dialect and typed by the Scheme-checker, so CI checks it |
| D7 | It may import VHC libraries such as `(vhc std)` and `(vhc match)`. Not checker internals (default) |
| D8 | YCHR is supported from the start and integrated with Scheme: schemas and rule programs, with links both ways |
| D9 | YCHR rule programs are fully supported, not only highlighted |
| D10 | Generated names are computed from the `.chr` source, not read from schema files under `build/`. Escaped names stay unresolved |
| D11 | Static pages, generated ahead. No server. Three steps: index, pages, link (the steps are the draft's design) |
| D12 | No cache at first. Target: a full run under 10 seconds. A cache per file is added only if a full run is too slow |
| D13 | `make explorer` writes to `build/explorer/` and prints the entry page's path. It doesn't open the browser. `make explorer-ci` is separate from `make ci`, and CI runs them as two jobs. It includes a smoke test on the whole repo |
| D14 | Unresolved names are reported, never an error |
| D15 | The pages work without scripts. One plain script adds comfort (search box, hover card, occurrences) |
| D16 | Node is a dev-only dependency, for the script's tests: the built-in test runner, no packages, no browser automation |
| D17 | Library files are looked up nearest first, so fixtures find their own (default). YCHR module files follow the build's groups: own directory, then `chr/`, then the nearest other file as a guess (changed after review: the nearest-first rule alone picked a fixture's `scheme.chr` for real code) |
| D18 | Files shown: Scheme and YCHR with links, `.scm` with highlighting, everything else tracked as plain text (binaries: a stub, D21) |
| D19 | Features: sidebar, highlighting, go to definition, references, hover, outline, name search, line anchors, Note links, import links, browser history. No text search |
| D20 | The sidebar shows the full tree (2026-11-30). The tree is one shared copy, not repeated in each page. Rejected: only the file's directory and its parents |
| D21 | Every text file of an unsupported type is shown as plain text, whatever its size (2026-11-30). Only files that are not UTF-8 get a stub. Rejected: stubs over 1 MiB |
| D22 | A broken Scheme or YCHR file gets a plain-text page with a banner. Guesses have a dotted underline. External libraries have no page. Light and dark follow the OS (defaults) |
| D23 | Browsers: current Firefox and Chromium |
| D24 | Milestones X0 to X4 (§14). Ids, branches and paths as in §11 |
| D25 | Notes: any `Note [Title]` in a comment that isn't a definition is a citation; targets can be a library, a file name or nothing. A citation with no Note in Scheme or YCHR files is plain text, listed apart (after review; the first draft only knew `See Note [X] in (lib)`, which is under half of the citations) |
| D26 | A test compares the YCHR commit the explorer was checked against with VHC's pin (2026-11-30). It catches every kind of YCHR change (syntax, name rules, built-ins), needs no YCHR sources, and costs one check per pin change. Rejected: comparing only the lists of built-ins |
| D27 | `code-explorer/chr` is not in `CHR_GROUPS`. The explorer's own `tools/gen-types.sh` call passes the whole group list, the same `--program` and `--import`, plus `$(EXPLORER_CHR)`, so VHC's `make build` and `make ci` never see the explorer's schemas and a broken `cx_*.chr` cannot break them. The whole list is repeated because the script removes the libraries of the groups it is not given, and every program but `--program`'s. One consequence: `explorer-build` depends on `build`, so VHC's own call runs first and removes the explorer's `build/gen/ychr/ground-types/cx_page.*` as an orphan, and each `make explorer` and `make explorer-ci` regenerates that group. Nothing breaks, and that is the answer to "why does the explorer regenerate when nothing changed" (2026-11-30) |
| D28 | A file that isn't UTF-8, or that holds a NUL byte, gets a stub (2026-11-30). A NUL is not text either: its page would show a raw control character. No tracked file was affected when this was written: each of the 44 files with a NUL was not UTF-8 already. The one tracked case now is the fixture `code-explorer/tests/fixtures/tree/nul.txt`, which is valid UTF-8 and holds a NUL: the fixture tree moved the stub count from 45 to 47 (that file, and one that is not UTF-8). Rejected: showing the text with the NULs dropped or replaced, which shows what the file does not hold |
| D29 | The unresolved report, X1's T07 (G4 and Q1 are coordinator calls). A name that resolves to nothing is counted and listed under the page's counted section, by file, each name a link `src/<path>.html#L<n>` to its line; the page's first line reads `N unresolved names: C counted, U not counted.` and N is the two sections together, and the files come in ascending path order, each file's names in line order. The one exception is Q1's: a file that imports a library the repo has no source for — a file with at least one `external` name of a library the index has no name list for (D30) — leaves a name uncounted when no file of the repo defines it at the top level, because such a name may be that library's as easily as a typo; those names are the page's second section, by file, and the section says that a typo in such a file is invisible. An `external` of `(chezscheme)` or `(rnrs)` is no such sign, the two lists being the explorer's own names (D30), so a file with no import that calls `car` counts the typo beside it, and a name of a file with no import is counted. Unresolved names never fail a run (D14) and `make explorer` exits 0 with any count. Measured on this repo, staged: 50,132 unresolved names, 47,238 counted in 60 files and 2,894 not counted in 65, the page 5,016,947 bytes. The counted section is master's `spikes/` directory now: 46,908 of them in 43 files, whose definitions stand inside a `(let-syntax (...) ...)` body and are therefore no top-level definitions of the file (§5.3), whose constructor names come from a `syntax-case` macro (`%rtd`), and whose pattern variables (`k`, `uid`, `name`) the resolver does not walk — the shallow resolution D3 chose and D14 accepts, at the size of a spike. The remaining 330 are the ones this report has always had: 263 `sx:`, `cx:` and `core:` `match` pattern heads in `checker/dump.sls`, `vhc/core/print.sls`, `vhc/backend/literal.sls` and four `code-explorer` files, 64 `sh:` names, `list` among them, in the eight `tests/checker/{fail,pass}` fixtures that match on `sh:` shapes, T08's fixture `box`, and the two that are no pattern head — `tool` in `bin/launch.ss`, a name that file uses and nothing defines, and the fixture tree's `ghost`, a deliberate typo in a file with no import at all. Under D35 the resolver recorded a pattern head unresolved without asking the file's imports, so a head the file's own prefix would claim was here too; D44's rule resolves such a head, and the figures above are this row's before-rule readings. The `external` sites those files do have are `(chezscheme)`'s, a library the index has a list for and which therefore judges no file (D30). The page said of its counted section that a name there has no binding of its file, no definition in the repo and no import that placed it, and that a `match` pattern's head was one of them until X2 (D35); T07's rule and D44 replace both sentences. Parenthesis: D32's and D35's `0 unresolved names` is the placeholder this task replaced, and their 1,503 pages is their own run's count. T08, on the finished branch: 46,915 unresolved names — 46,913 counted in 47 files and 2 in 1 — 1,758 pages of 1,758 files, 3.2 s, the page 4,779,591 bytes; the counted names outside `spikes/` are `bin/launch.ss`'s `tool`, the fixture tree's `nowhere` and `ghost`, and D44's two heads `list` and `sh:triangle`. X3's T06b added a third section under the two, for the citations that find no Note, and put it outside the total line (D52), which leaves this row's figures as they stand: on X3's branch 46,915 unresolved names, 46,913 counted and 2 not counted, and the page 4,788,347 bytes |
| D30 | The name lists, X1's T07 (G5 and Q2 are coordinator calls). `code-explorer/data/chezscheme-names.txt` and `rnrs-names.txt`, one name per line, sorted, unique, a first line naming the Chez they came from (Chez Scheme 10.4.1, 1,715 and 687 names), made once from `(library-exports '(chezscheme))` and `(library-exports '(rnrs))` and committed: no build step regenerates them, and they age only with a Chez bump. The index reads them from `<root>/code-explorer/data/` as it is built, so a root that has no such files — the golden fixture tree — has no lists and every such name stays unresolved there. A name either list holds, in a file whose own imports leave it unclaimed, is `external((chezscheme))` or `external((rnrs))`: plain text and no gap, which is what §4.7 asks for. `(chezscheme)` is asked first, since §5.2 reads a file with no import as if it imported `(chezscheme)`; every name of the rnrs list is in the chezscheme list on this Chez, so the rnrs file decides no name today and stays for a bump or a real rnrs-only name. A name an `only`, `except` or `rename` set of the file takes away stays unresolved, list or no list: the file said what it wants (D34), and all three work over a library that has no file, since the import env knows the two lists' names — an `only` set offers the listed ones and every other name of that library is one the file excluded, which is what `except` and `rename` already said. The split's "leans on a sourceless library" test is an `external` of a library the index has no list for, so a `(chezscheme)` or `(rnrs)` name never judges a file (D29) |
| D31 | The report in the UI, X1's T07 (G9 and Q3 are coordinator calls). `unresolved.html` sits at the output root beside `index.html` and `tree.html`, with no sidebar frame and root-relative links, and the self-check accepts its `src/<path>.html#L<n>` links as it accepts the trees' `d:` anchors. `index.html` gains one line above the tree, `<p class="unresolved"><a href="unresolved.html">N unresolved names</a></p>`, written at 0 too; §4.1's header list is unchanged, so no other page links the report. The smoke test's `?current=` check reads the pages under `src/` only, so the root pages need no exemption: the report is added to the assets it requires, and it compares the count the run printed with the page's total and the total with its two sections. The page's counted section is a `<ul class="unresolved-list">` per file under an `<h3>` linking that file's page, its headings are `Counted: C` and `Not counted: U`. X3's T06b added a third section under them (D52) — `Citations that find no Note: N` (§7), a row per citation with its title as the link to the line that cites it — and put it outside the total, so the page shows three sections while the total stays the first two's sum and the printed count stays the run's. An empty report is a sentence rather than an empty page. The classes the page writes are `head` on its header, `total` on the line that holds the count, `counted`, `uncounted` and `citations` on its three `<section>`s, `gap` on the sentence over a section, `file` on the link each `<h3>` holds and `unresolved-list` on each list; the style sheet names no class the page does not write |
| D32 | Page glue, X1's T05. A use is `<a class="use" href="HREF" title="TOOLTIP">NAME</a>` around the name's own text, and a use the file itself binds is `<a class="use local" href="#L<n>" title="local: bound at line N">`: one class for a top-level use and an imported one, because the tooltip says which, and no class of its own for the library names an `import` spells. A use of a local links to the row its binder is on, never to a `def:` anchor: a `def:` anchor is a top-level definition's, held once per page, and a local's scope is a few lines of one page. The tooltips are these, verbatim: `top-level: defined in this file`; `local: bound at line N`, N being the line the binding's name is on; `(library name) path` for a name an import brings in, the library as the form spells it and the exporting file's path; and `library (library name)` for a library name in an `import`, which is a link to the library's page — one link per identifier of the name, so `(vhc std)` in an `import` is two links — and plain text when the index has no file for it or it names the file's own library. The name at a definition is `<span class="tok def" id="ANCHOR">`, the id on the run: `.line:target` would not fire for a `#def:` jump, so `.tok.def:target` carries the mark. The anchors are `def:` and the name, `%HH` one byte at a time for every character that is not a letter, a digit or one of `!$&*+-./<=>?@^_~`, with `:2`, `:3` and so on from a name's second definition in the file, and `exp:` in place of `def:` for a name an export list holds and the file does not define (D34), with its `:N` too. A keyword is `<span class="tok keyword">`, an unresolved name `<span class="tok unresolved">`, and a name from a library with no file in the repo plain text, with no class and no link (§4.7). The outline is written after the header and before `<main>`, `<details class="outline"><summary>Outline</summary><ol>` and then one `<li>` per top-level definition in file order, `<a href="#L<n>" title="TITLE">NAME</a>` with `<span class="exp">exported</span>` after an exported one. TITLE is `definition at line N`, or `export at line N` for a name the export list holds and the file does not define: such a name is a definition of the file only through its export list (D34), so the outline says what it is at the line it is on, and the resolver's one blind spot is not written into every one of them as a definition it cannot see. It is a list of names, so its titles are its lines' and not §4.6's name tooltips, and a file with no definition gets no `<details>` at all. A name the file defines twice is listed twice and marked once, on its first entry. The header shows the library name as `<span class="lib">(vhc lib)</span>` after the last crumb, plain text and no link: it is the page's own name, so a link would lead to the page reading it, and the crumbs already say where the file is. The pages a run writes and the links a page holds are checked against the pages' own ids before the run ends (§10): a `#def:` or `#exp:` fragment is one the target page recorded, and a `d:` anchor still follows from the tree and an `L<n>` from the line count. The style sheet gains `--keyword` in both schemes, `.tok.keyword`, `.tok.def`, `.tok.def:target`, `.tok.unresolved`, `a.use`, `a.use:hover`, `a.use.local`, `a.use.local:hover`, `.outline`, `.outline summary`, `.outline ol`, `.outline .exp` and `.head .lib`. A use's rule is `text-decoration: underline solid var(--rule)` at `text-decoration-thickness: 1px`, not dotted: a dotted underline is a guess's mark (§4.4, D22), and this resolver makes no guess (G11), so the style sheet keeps that vocabulary for X2. A local's is none at rest and a rule on hover, since its binder is a few lines away. Measured on the corpus with this task's fixture in it: 1,503 pages, 0 unresolved names, the smoke test's run 1.3 s, and 707 outline entries that are export-list names; the page of `vhc/backend/lower.sls` is 819,277 bytes and holds 4,331 links (3,371 local, 557 top-level, 384 imported, 19 library names) and 190 `def:` anchors, against its 427,551 bytes before this task, and the output is 75,475,196 bytes against 63,786,152 |
| D33 | Scheme pages, X1's T02 (G8, G10 and G11 are coordinator calls). A Scheme file with a read error gets a plain-text page with a banner (spec §3, D22): its lines and their anchors, no token, and above the code one of these five sentences, verbatim, N being the line on which the unterminated token or the unmatched bracket starts (not the line where the reader noticed, and the column it also knows is not shown): `Not highlighted: line N opens a string that never ends. The page is plain text (spec §3, D22).`, `Not highlighted: line N opens a #\| comment that never ends. The page is plain text (spec §3, D22).`, `Not highlighted: line N opens a \|…\| symbol that never ends. The page is plain text (spec §3, D22).`, `Not highlighted: line N opens a bracket that never closes. The page is plain text (spec §3, D22).`, `Not highlighted: line N closes a bracket that was never opened. The page is plain text (spec §3, D22).` Nothing in the banner is a link: it is plain text about the page, saying nothing that an anchor or another page would have to resolve. A `.scm` page is marked up and nothing else (G10): no links, no outline, no library name, and a broken `.scm` gets the banner like any Scheme file. X1 writes no guess link (G11): a guess needs a generated name, which is X2's. `literal` covers a number, a char literal and an other literal such as `#t`; the five marks a reader files as other literals, `#'`, `` #` ``, `#,`, `#,@` and `#;`, stay plain, as the bare `'`, `` ` ``, `,` and `,@` do, none of them being a value. A token that crosses lines is drawn on every one of them from its one text. A `#!` at the first character of a file opens a line comment whatever follows it (D41): a script's first line is `#!/usr/bin/env scheme`, `#!r6rs` or `#!chezscheme`, which is no datum to mark and no token the resolver could place, and one of master's spikes opens with the last of them. A `#!` anywhere else is still an other literal, so `#!eof` and `#%foo` are tokens as before. §3's shebang row covers the five files that have one. G7: an internal define binds to the end of its body, wherever in it the define stands, so a body's run of definitions is one `letrec*` and an expression after the run sees the names too; T06's `define-record-type`, `define-condition-type`, `define-syntax` and `define-values` bind the same way in a body, and their names are binders of the body and no definitions of the file (D35) |
| D34 | Scheme imports, X1's T04a and T04b, the index and the imported role. A library name is looked up by path from each directory of the importing file up to the repo root, nearest first (D17), and the index is keyed by path, so two files claiming one name cannot tie. The sites of an `(import ...)` form: `import`, `export` and the five set words `only`, `except`, `prefix`, `rename` and `for` are keywords; each identifier of a library name is a `library_ref`, which carries the library's file when the index has one and nothing when it doesn't; a name written with a version list or wrapped in `library` is read as its identifiers alone, so neither the version nor the word is a site; the names an `only`, `except` or `rename` set spells are uses of the library's definitions, each taking the role it would get where the file uses the name, so a `rename` pair's two names both reach the library's old name, and one the library exports nothing for is unresolved; a prefix and a `for`'s levels have no site, since a prefix is no name and a level names a phase. A name that no binding and no top-level definition of the file gives is one an import brings in, or one from a library with no file in the repo: the second is `external(library)` (§4.7), and a prefix claims its names before a library imported whole claims the rest, so `sh:dot` from `(prefix (ychr ground-types shapes) sh:)` belongs to that library and not to `(chezscheme)`; when two prefixes both fit a name the longer one claims it, and a name two libraries imported whole both export, neither of them having a file in the repo, is attributed to the first of them in import order. A name imported from a library that does not export it stays unresolved, and so does every name a set of the file takes away, since such a name is nobody's from then on: the names an `except` set lists, a `rename` set's old names, and the names an `only` set spells of a library that has a file and exports none of them. An exclusion blocks a library's whole-import claim and a prefix claim, and never a name an earlier form of the file spelled out: `(import (vhc std))` then `(import (except (chezscheme) pair))` leaves `pair` from `(vhc std)`, while `(import (except (vhc std) fst) (chezscheme))` leaves `fst` unresolved. A library whose file exists but does not read is present with no exports rather than absent: the repo has it, and what it gives its importers is nothing. A `.scm` is never indexed (G10): no page of it has a link. A file with no `import` gets `external((chezscheme))` for every name Q2's lists hold, since T07 delivered it: `tests/unit/unresolved.ss`'s "a (chezscheme) name in a file with no import is no gap" pins it (D30). An exported name a library does not define is a definition of the file, kind `def_export`, anchored `exp:` and the encoded name in its own export list, with `:2` for a repeat; the index follows it one step to the library that does export it, and stops there, so a chain of re-exports holds the first library's anchor. The index is built in two stages, because the chase needs every file's header before it can start: the first reads each file once and keeps its header and the raw data of its imports, the second applies those imports against the interfaces the first made, and the pages resolve against the finished interfaces and not the first stage's. T04b's half is the role a use gets (§5.5): a name the file binds neither locally nor at the top level resolves through the file's imports to `imported(library, path, anchor)` — the library the import names, the anchor, and the file that anchor is in: the `def:` of the name when that library defines it, and the `exp:` of the export list the one-step chase stopped at when it does not — or to `external(library)` for a library with no file in the repo, and to unresolved when no import of the file claims it. The role carries the anchor and no token, because the index keeps strings (D12) and this read never holds another file's tokens. An `(import ...)` counts from where it stands: the forms above it hold none of its names (§5.2), and a leading `library` form's own header imports go on applying to the top-level forms after it, which is what a hybrid file of a program and a library is. `bound?` counts local and top-level bindings of the file and no import: `(vhc match)` exports the syntax `match`, so counting imports would make every `match` a call and its pattern atoms uses. A `(rename ...)` group in an `(export ...)` list mints nothing, and no corpus file has one |
| D35 | The rest of §5.3, X1's T06. Five forms mint a top-level file's names — `define`, `define-values`, `define-syntax`, `define-record-type` and `define-condition-type` — and each mints in the first pass and takes its name sites in the second from the one list of names it minted, so the two passes cannot disagree on the order. `define-values` mints one `def_value` per name and walks its value; a `define-syntax`'s name is `def_syntax` and its body is no site at all, however many groups it spans, `(syntax-case ...)` and its patterns included; a record's name, its constructor, its predicate and every accessor and mutator are `def_record`, and a condition's name, constructor, predicate and accessors `def_condition`. A record's names are the checker's: a name spec alone mints `make-NAME` and `NAME?`, `(NAME CTOR PRED)` spells all three, and a field spec — `NAME`, `(immutable NAME [ACCESSOR])`, `(mutable NAME [ACCESSOR [MUTATOR]])` — mints `REC-FIELD`, and `REC-FIELD-set!` for a mutable one, or the accessor and the mutator it spells. The clause heads `fields`, a field spec's `immutable` and `mutable`, `sealed`, `nongenerative` and `parent` are keywords, and a `parent`'s name is a use; a field's own name is no site, the accessor the spec mints being written at the spec's head, so a page has one `def:` anchor per name and D32's decode is unchanged. A record's constructor and predicate are written nowhere but at the record's own name, so one token holds more than one name site: `definition` and `binding` carry a name as well as a token — a body record's `make-box` is written at `box` — and the order among the sites at one position is the name, the one the token spells first and the rest by name; the one-position check admits any two name sites there, a body record's three binders included, and still stops the run on two that hold one name, which would be a name drawn twice. The page draws the token once, with the token's text on the first piece and an empty one for each anchor after it (§4.3, D32), and the outline lists the record's three names as three entries. A `do`'s variables bind its test, its results and its body, while its inits are outside them and its steps inside. `else` and `=>` in a `cond`, a `case` or a `guard` clause are keywords, and a `=>` is one only where the file binds no name of its own, so `(define (f =>) ...)` makes it a use; a `case` clause's keys are data and hold no site. A `quasiquote` resolves only the parts an `unquote` or an `unquote-splicing` hands back, one level of `quasiquote` deeper each way, and `(unquote x)` outside a quasiquote is no call but its `x` an expression. A `match` clause's pattern variables are binders of that clause's body alone, one clause reusing a name without tying to the other; `_` binds nothing and is no site; `else` is the clause keyword and `()` holds nothing; the `cons` and `pair` heads are keywords; a `quote` or a `quasiquote` in a pattern is data; and any other `(C p ...)` head is unresolved, because X2's schema is what links a constructor (§6.4); the resolver asks no import about a pattern head, so a head the file's own top level defines is unresolved too — T08's fixture record in its `match` pins that (§12, D36). (D44 has changed this: a head now takes the file's own top-level definition first, then a constructor's own name an import brings, so T08's fixture record's `box` links itself and only `list` and `sh:triangle` stay gaps.) A record of a shape the checker rejects mints nothing: only an identifier is a field's name, only `immutable` and `mutable` head a field spec, and a name spec that spells no record name mints no field name either, since `bad-field-x` off a record name nothing makes would be a link to nothing. A `(protocol ...)` clause is not walked at all: §5.3 makes the clause heads keywords and nothing else of a clause a name. Measured on the corpus with this task's fixture in it: 1,503 pages, 0 unresolved names, 460 tracked Scheme files, 454 resolved, 6 broken, 214,530 sites, 14,777 imported, 38,986 external and 5,793 unresolved — up from 2,537, of which 3,113 are pattern heads and 140 names inside the unquoted parts of quasiquotes in five `tests/codegen/src/*.ss` fixtures — and 590 `def_export`s in 4 files against 707 in 34 before this task, a record's, a condition's and a syntax's name being definitions now: 583 of them are `vhc/runtime.sls`'s re-exports. Both invariants hold over every tracked Scheme file that reads, with the import sites in it, the 6 that do not being the corpus's broken fixtures, and the smoke test's run is 1.3 s, 1.5 s on the slowest of these runs, and the page of `vhc/backend/lower.sls` is 854,118 bytes and holds 4,606 uses (3,669 local, 572 top-level, 365 imported) and 195 `def:` anchors, against its 819,277 bytes at T05, out of 76,893,661 bytes of output. Rejected: a field's own name as a site of its own |
| D36 | The done-when as a check, and the fixture tree's T06 forms, X1's T08. §12's smoke test walks three links of `src/vhc/backend/lower.sls.html` on its own run of this repo, and fails when any of them is missing — that is X1's done-when, a human following a local, a top-level name and an imported one to their definitions and coming back with Back. Each walk derives its use from the page and prints what it read (the page, the line, the name, and where the link led), so the log shows the walk. The local one takes the page's first `a.use.local` whose href names another row — the page's first of all is a `define`'s own parameter, on the line it is read — and asserts that the href's `#L<n>` and the title's `local: bound at line <N>` are one number, that the page has that line's `<div class="line" id="L<n>">`, and that the row it names holds the name as an element's text. The top-level one takes the first `a.use` whose href is a `#def:` one and whose title is `top-level: defined in this file`, and asserts that the page holds `id="ANCHOR"` on an element whose text is the name, and that ANCHOR is `def:NAME` — or `def:NAME:<n>`, which is what a name the file defines more than once gets (D32). The imported one takes the first `a.use` whose href carries a fragment and no leading `#` and whose title starts with `(`, resolves that href the way the browser does — from the page's own directory, each `..` walking up one, so `../../../src/…` on `src/vhc/backend/lower.sls.html` is `src/…` under the output root, which is why the test needs no path library and still reads the page the link opens — and asserts that that page exists, is not the page the use is on, carries the fragment's `id` on an element whose text is the name, and that the fragment is a `def:` or an `exp:` one. The Back claim is the plainness of the three links: no `onclick`, no `javascript:` and no `target=`, so a click replaces the page instead of opening another window or frame and Back returns to the page the reader was on; and both pages a walk opens are whole documents of their own, with their `<html>`, their header and their `tree.html?current=` frame. The run now says how long it took: `make explorer` prints `explorer: N.N s` after the unresolved count, one decimal, off the monotonic clock the smoke test measures with (`current-time 'time-monotonic`, never `(current-time)`, which NTP moves), and `main.ss` checks that line's shape on its own two-file run — a number with one dot and exactly one digit after it, so a run that printed `1 s` or `1.234 s` fails — and, on the page it writes, that every use anchor it holds is a link: a fragment the page has an id for and one of D32's four tooltips, with more than a hundred of them on a page of thousands of names, since one link would not be the glue working. The smoke test keeps its over-target warning. The fixture tree gains `nested/forms.sls`, a library that reads and resolves, and its golden page: a `define-record-type` with a mutable field, a `define-condition-type` with a parent and a second condition deriving from it, a `define-syntax`, a `define-values` pair, a `match` over the record with a pattern variable and `_`, a `do`, a `case` with `else`, a `cond` with `=>`, and a `quasiquote` with an unquote — so §5's forms are pinned end to end by a golden, not by unit tests alone. What that page pins is D35's reading of them: the record's three names at one position, drawn once as one token with an anchor per name after it, the accessors' and the mutator's anchors at the field specs' heads rather than on the field's own name, each condition's four names — its name, the constructor, the predicate and the field's accessor — as definitions written where they stand, with the second condition's parent a use of the first, the syntax's name as a definition with its body as text and no site at all, the `define-values` pair as two definitions on one line, the twenty-three outline entries the file's names give, `else` and `=>` as keywords, and a quasiquote's unquoted parts as its only names. `&serious`, the first condition's parent, is plain text: it is a `(chezscheme)` name and the fixture root has no lists (D30). Its `match`'s pattern head was the one unresolved name it left, which was exactly D35's rule — the resolver asked no import about a pattern head — and the fixture tree's `unresolved.html` recorded it beside `ghost` (D44 changed the rule; see D35). The report's files follow the list file's order — git's sorted one on this repo, so D29's ascending path order — and the fixture tree's `tests/fixtures/files.txt` is a hand list that puts `nested/forms.sls` last, which is why its `unresolved.html` lists that file after `uses.sls`. Measured on this repo, staged: 1,708 pages of 1,708 tracked files, `explorer: 2.7 s`, 50,132 unresolved names, and the fixture tree 15 pages with `nested/forms.sls.html` 18,539 bytes. T08, on the finished branch: 1,758 pages of 1,758 files, `explorer: 3.2 s`, 46,915 unresolved names, and the fixture tree 27 pages with `nested/forms.sls.html` 18,573 bytes |
| D37 | The tree's depth, X1's hand-off follow-up (asked for at the hand-off: every entry looked top-level). A directory's contents sit one step right of its own summary: the style sheet puts a `margin-left` of 0.8em on a `.tree details details`, so the step accumulates with the nesting and no rule is needed per depth. The markup does not change: the nesting is the depth, which is why no class and no attribute per node — a `data-depth` would say the same thing twice and would need the writer to keep it in step. The step is 0.8em and not 1em because the deepest path this repo has is six levels (`tests/unit/data/sigs/schemas/ychr/ground-types`), which spends 4em of the 20em sidebar and leaves the names their room; a deeper tree would still be right, only tighter. The entry page's tree is written with every directory open and the sidebar's with none, so the one rule is what turns `index.html` from a flat list of 1,597 links into an outline, and the sidebar from a column of summaries that all looked alike into levels. A top-level directory is the one that does not move: it stays flush with the nav's padding and lines up with the files beside it. Verified in a browser and not by a test: no test can compute a style, and a test that grepped this rule out of the style sheet would only restate it. Rejected: a class or a `data-depth` on every node |
| D38 | The header's way home (asked for at the hand-off). The header's first item is a link to `index.html` on every page that has a header: a file's page already had one, the report gains `<a class="home" href="index.html">VHC code explorer</a>` before its `<h1>`, and `tree.html` — which had no header at all — gains one whose link loads the entry page in the top window, since a link inside the frame would open there and the reader would get the entry page inside a 20em sidebar. The entry page's own header stays `<h1>VHC code explorer</h1>`: a page's title is no link to itself. No style sheet change was needed, `.head` already laying its children out in a row, and the tree's top bar costs one line of the sidebar. The tree now records the entry page among the hrefs it wrote, so the self-check resolves it like the rest (§10), and `link.ss`'s target check counts every anchor of the document rather than the `src/` ones, which is what it always meant. Rejected: a home link on the entry page's title, and a separate `Home` item outside the header |
| D39 | The sidebar's filter, planned for X3 and built in its T10 (asked for at the hand-off: the tree was hard to get around in). `tree.html` gains a box at its top that hides the paths not holding what is typed and opens the directories on the way to the ones that do, `Ctrl-K` to focus it and `Escape` to clear it. X3 and not X1 because it is the script's work and X3 owns the script (§9): it must live with the search box, which needs the same kind of code kept apart from the page glue so `node --test` can run it (§12). The two did not end up sharing a ranker: the box ranks a name against a query (`score`), while the filter asks whether a path holds the text (`filterTree`), and a rule over names answers the wrong question about paths — `vhc/std` is no name at all, and every file under `vhc` holds `vhc` (T10). With scripts off nothing changes: the tree is what it is today, every directory closed and every path reachable, so the filter is comfort and never the only road (D15). It is cheap because the tree is one shared document, 260,087 bytes on this repo (§4.1): filtering it is a pass over its own entries, no re-run of the generator. It is not the name search of §9 — that finds a definition, this finds a file — and it is not the cross-file text search §15 lists as not planned. The same milestone opens a crumb's directory in the tree beside the page (§9): the page's script hears the click, tells the frame, and the frame opens and marks that directory, so a crumb leads to the directory without losing the file. The crumb keeps its `index.html#d:<path>` href, which is the road with scripts off and with a modified click; making the href point at `tree.html` instead was rejected, since with scripts off that lands on a tree with every directory closed where today it lands on the entry page's open one. Rejected too: a filter baked into `tree.html` as more markup and pages (a static copy per prefix), and doing either in X1 |
| D40 | The sidebar's height (a bug found at the hand-off: the panel was 150px tall). An `<iframe>` is a replaced element, so `height: auto` gives it its intrinsic height — the 150px a browser defaults to — and the `bottom: 0` beside `top: 0` is ignored rather than stretching the box, which is what it does for a non-replaced box. The frame now says `height: 100%`, which is the viewport for a fixed box. The bug read as impossible because the same two declarations stretch any other box. No test and no golden can catch it: nothing in the output says a height, the style sheet is the only place it lives, and a test that read `height: 100%` out of it would restate the line. Rejected: a `height` attribute on the `<iframe>`, which would say the same thing twice and lose the viewport reference when the page is resized |
| D41 | A script's `#!` line, and the two passes' agreement, X1's rebase on M2/S06. `make explorer-ci` went red on the rebased head because one tracked file threw `Exception in cdr: () is not a pair`, and two defects made it. First, the reader counted `#!` as a line comment only at the first character *and* only when a `/` followed it, so `#!chezscheme` — `spikes/s3-int64/variants/rt/primops-int.sls`'s first line — became an other-literal token; a `#!` at the first character is now a line comment whatever follows it, because a script's first line is a header and no datum (D33), while `#!` anywhere else stays an other literal. Second, the resolver's two passes disagreed about which forms are top-level: pass 1 minted the definitions of `toplevel-forms`, which drops the header of a *leading* library and nothing else, while pass 2 walks a `library` form wherever it stands and goes on into its body — so for a file whose first form is not its library, pass 2 asked for a `definition_name` pass 1 had never made, and `next-definition!` took `cdr` of the empty list. The reading taken is that both passes walk the same forms: pass 1 now splices the body of *every* top-level `library` form into the file's top level, in order, so a file that opens with a form and goes on with its library resolves both bodies' names, and a library after another form is no half-read file. The file's own library is still the leading one: `file-header` reads that one's name and export list, so a later library's export list mints no `def_export` — a name it lists is a use of the file's definition when the file has one and no site at all otherwise, which is `next-export!` giving `none` instead of taking `cdr` of the empty list. D34's hybrid file (a program that opens with a library) reads as it did. The corpus test that walks every tracked Scheme file now guards each file and reports the paths the resolver raises on, as a failing check, instead of stopping at the first raise with no path in the message; that is the test that would have named this file, and it names it now. Tests: the reader's `#!chezscheme` and `#!r6rs` first lines as one line-comment token each, the three crashing texts and the two controls from the review as data, the later library's export list, and the corpus check above. Nothing in the corpus raises, and `spikes/` is where the unresolved names come from now (D29) |
| D42 | The guess class spent on Scheme names, X2's T06b (Q5, Q6 and Q7 are coordinator calls). A name §6.4 generates for `(ychr ground-types M)` links to the declaration of `M.chr` that minted it (§5.5), with G5's sentence and the library the import spells: `constructor top(bndr :: var, rhs :: rhs) of type top in (ychr ground-types ir)`. Its class is `use schema`, or `use schema guess` when §6.3's lookup ended at its third step: the second word qualifies the use as `schema` qualifies `def` (§4.3, G9), and D22's dotted guess already matches `use schema guess` through `a.use.guess`, so the sheet gains a comment and no rule. The four class-word enumerations go from fourteen to sixteen. A guess on a Scheme page says what §6.3 did and never the `.chr` pages' "in this directory or chr/", which is false for a Scheme file: ` (guess: no M.chr outside a test data directory)`, or ` (guess: N files named M.chr)`. The library name itself links to `M.chr.html`, and the tooltip's words are data the run builds once per module, not a page's reading of §6.4 backwards (`make-circle` meaning `circle`). Measured on this repo: `tests/unit/ir-schema.ss.html`'s `ir:make-top` opens `src/vhc/chr/ir.chr.html#def:top:2` — the constructor's own anchor, never the type's `def:top`, which is why every check reads the anchor's element and not the name it searched — and `tests/unit/match.ss.html`'s `sh:make-point` opens `src/tests/unit/chr/shapes.chr.html#def:point:2` with the guess tail, since a module of the test tree is test data (2026-12-03) |
| D43 | Q1(a) answered: the report's two sections follow a library's source, X2's T06b. The uncounted section holds a file whose imports name a library the repo has no source for (D29), so a name beside one may be that library's as easily as a typo. A schema module's `.chr` is a source now, so a file that imports `(ychr ground-types M)` stops leaning the moment M's file is in the repo and its unresolved names are counted. Measured on this repo: 47,240 counted in 61 files became 50,324 in 133, and 3,117 not counted in 76 files became 55 in 4 — `tests/unit/data/scope/sets.sls` 2, `tests/unit/lower.ss` 28, `tests/unit/prims.ss` 5 and `tests/unit/sigs.ss` 20, which lean on `(rnrs lists)`, `(ychr var)`, `(ychr runtime)` and `(ychr generated checker)`. The 3,062 names that moved are the planner's 3,058 plus the 4 the data half added in files that lean on `(ychr ground-types cx_chr)`. The swap places no name it could not: the total went from 50,357 to 50,379 only by this task's own 22 `match` pattern heads (D35), which T07 resolves. The counted section is the list X4 works down, and it stays the larger one for a while (2026-12-03). T08: 46,913 counted in 47 files and 2 in 1, after D44's heads and the swap's full effect |
| D44 | A `match` pattern head links, X2's T07 (Q1 to Q6 are coordinator calls). The head of a pattern `(C p ...)` is a name like any other: the file's own top-level definition of it when the file has one, else the name a `(ychr ground-types M)` import brings in, else unresolved (D35's fallback, now only for a head nothing claims). It is a use of a constructor, so §6.4's constructor name and D42's class answer it — `use schema`, or `use schema guess` where §6.3 guessed — and a head naming the file's own record links the record's own name, as the fixture tree's `box` does. The name an import brings in is the constructor's own name, which §6.4's table does not spell: a library offers `make-circle` and `circle?`, never `circle`. `chr-schema` holds one lane more for it, appended to the library's names, one entry per constructor that has a field — a nullary constructor's own name is the `C` §6.4 gave it, so the lane skips it, and that dedupe is what keeps one spelling in one library. No new role, class or record: a prefix, an `only`, an `except` and a `rename` apply to the lane as to any name of the library. No local binding and no builtin, a head being a constructor's name, so `list` in a pattern is nobody's and stays a gap. The lane changes what a use of such a name does too, once an import claims it, and no import of this repo claims one. Measured on this repo: the tree at HEAD holds 3,466 `match` pattern heads, 3,464 of them link and 2 stay unresolved — `list` and `sh:triangle` of `tests/checker/fail/syntax-match.sls` — and this tree holds 3,468, 3,466 of them linking, the two heads T07 writes included. The 46 schema libraries hold 3,734 names, 378 more, and `tests/unit/chr/shapes.chr`'s 80 are 88. The report's total went 50,379 to 46,915: counted 50,324 in 133 files to 46,913 in 47 (43 of them `spikes/`, whose 46,908 names do not move), not counted 55 in 4 to 2 in 1, and the counted names outside `spikes/` 3,416 to 5. 1,739 pages of 1,739 files, 3.5 s (2026-12-03) |
| D45 | A `.chr` file's page, X2's T02b, T03a, T03b and T04b (G7, G8 and G9 are coordinator calls). Kind `chr_code`; §4.3's eleven `tok` classes and five link classes, `def schema` on a constructor's and a field label's own name and `def` on a type's, a constraint's, a function's and an export-list name's; G7's header, the module name bare in `<span class="lib">` and never in parentheses, and the name its path gives (`chr-decl`'s `module-from-path`) when the file declares none; G8's four banner sentences, one per read reason, and a broken `.chr` gets no `lib` span and no outline; the outline's rows — types, constructors, field labels, constraints, functions, rules, and the export-list names the file does not declare — with a field under the name §6.4 builds its names from (`mix-of` for the label `of`, `pt-1` for a positional field) on its constructor's line; §4.6's `.chr` tooltips, which are the rows a link reaches and never a page's own declarations, a constructor's and a field's included, because a field's own name is no site anywhere and a constructor's stands only at its declaration or inside a body (`chr-markup`'s `declaration-tooltip` writes those two strings and nothing writes them yet); the anchors of §6.2, a field's on the label's own token and a positional field's on an empty run after its constructor's; `chr-markup`'s `guess-tail`, two sentences for a `.chr` page, and `target-module`, which falls back to the path when the target file declares no `:- module`; and the two readers' one difference, that a `%` comment drops the `\r` of a CRLF line end where a Scheme `;` comment keeps it (§5.1, §6.1) — no tracked Scheme file shows that, `tests/unit/data/crlf.txt` being plain text and the repo's only file with CRLF line ends. §6.1's word list keeps `mod`, `div` and `rem` because the prelude declares them `op(400, yfx, …)` at the pin: YCHR's parser takes them as atoms and a page classes them as the keywords they are in practice (F1). Measured on the tree of this task: 1,876 use links on the 52 `.chr` pages, 2,162 anchors over 2,575 declarations, and 454 lines holding `<=>` or `==>` with no use link among them, which is G2 (2026-12-03). X4's T08: on the branch's run the 57 `.chr` pages hold 4,946 use links, and `chr-decl`'s corpus print reads 57 files, 2,794 declarations and 2,381 anchors; five of those lines hold `<=>` or `==>` and no use link, one a comment and four an arrow whose head is on the next line, where X2's 454 were the bodies it left as text. The constructor's row is written now: 90 of the 909 constructor tooltips on those pages are the file's own and 819 another module's (§4.6) |
| D46 | §6.4's names, X2's T05 (`--all`, G14 and G15 are coordinator calls). `typePredName`'s "at least one constructor": a type with none gets no `T-type?`, which is also why an opaque type gets none; `ctorNames`' `C` for a nullary constructor, so such a constructor gives `C?` and `C` and no `make-C`; `C-L` and `C-with-L` for a label, `C-i` and no `C-with-i` for a positional field, `i` counting the constructor's fields from 1 (G14); `--all` in the build's `gen-types.sh` call, so a module's library exports every type its file declares, in the `:- module` list or not — `checker/infer.chr`'s seven are `dkey`, `or_pend`, `rec_role`, `refine`, `rfield`, `tys_kind` and `uq_form`; `plain-name?` and `plain-start-name?` as `encodeName` and `encodeNameStart` of `SchemeTypes.hs` at `f425e2a4`, the check per name and not per declaration, so `q('a b' :: int)` keeps `q-type?`, `make-q` and `q?`; and a module whose own name needs escaping left to a Note, the library being `(ychr ground-types <escaped M>)` and the explorer not decoding it (G15). Measured on the tree of this task: 30 modules, 3,310 names, 1,394 constructor names, 0 escaped; 49 libraries, 3,772 names (2026-12-03). X4's T08: `chr-schema`'s corpus print reads 30 modules, 3,557 names, 1,486 constructor names and 0 escaped, counting the run's `.chr` modules and the names §6.4 makes of them; this row's `49 libraries, 3,772 names` counted a library table instead, and the two figures count two things |
| D47 | The report's language-neutral input, X2's T04a (G11 is a coordinator call). `cx_page`'s `file_gaps(path, names, leans, citations)` replaces `cs:file_uses`, so the report takes one list of gaps from either language, the fourth field being the citations that found no Note, which the report lists apart from the names (`D52`); `split-unresolved` takes that list and `leans-outside?` is exported beside it; a `.chr` file's unplaced type names are gaps and the entries of its imports are not, so no import entry is ever reported as a name; and the lean is a rule about imports on the YCHR side and about resolved names on the Scheme side — `chr-leans?` asks whether an import's module has a file in the run (`library(L)` never does), `leans-outside?` whether a resolved name's library has a name list in the index (D30) — so either puts a file in the second section. Measured: the counted section of this repo's report holds `nowhere` for `code-explorer/tests/fixtures/tree/nested/undeclared.chr`, the one name a `.chr` file contributes (2026-12-03) |
| D48 | The fourth walk, X2's T08. §12's smoke test walks the done-when's four names on its own run of this repo — `ir:make-top`, `ir:fun?` and `ir:top-rhs` of `src/tests/unit/ir-schema.ss.html` and `core:nonrec` of `src/tests/unit/lower.ss.html` — and fails when one of them is not written. Each is a `use schema` link whose href resolves as a browser reads it, from its own page's directory, to a `def:` anchor of `ir.chr.html` or `core.chr.html`, and whose element carries the name the tooltip's own words name: `top`, `fun`, `rhs` and `nonrec`. A row also names the anchor it must land on — `def:top:2`, `def:fun`, `def:top-rhs` and `def:nonrec` — so the check asks the fragment rather than accepting a namesake, and it asks the two things §12 says of every walk, that the link is a plain navigation and the page it opens a document of its own. The one spelling that bites is `ir:fun?`: `vhc/chr/ir.chr` writes that constructor `'fun'`, so the anchor's element holds `'fun'` and the check takes the quoted spelling too (§6.2). Each row is its own check, since one boolean could not say which of the four broke, and the four are why §14's done-when is a check and not a hope. Proved able to fail before it was trusted: with `scheme-markup`'s generated-name arm returning `(cx:make-plain text)` the four checks fail — and so do the seven checks that pin the same arm, three in `scheme-markup.ss` and four in `smoke.ss` — and all four of these walk log lines read `nothing`; restored, green. Measured: 829 checks at T07, 833 with the four walks, 837 with T08's four fixture pages (2026-12-03). X4's T08: the four are still one check each on the branch's run, which is 1,222 checks in all, and §12 counts them as one walk among its nine |
| D49 | References pages, and a definition's name as a link to its entry — X3's T01 to T03 (Q1(a) is a coordinator call). A file that has an entry gets a references page at `refs/<path>.html`: one `<h2 id="ANCHOR">` per entry, the name then the kind as `<span class="kind">`, one `<h3>` per file that uses the name with a row per use — a link `L<n>` to the line and the line's text beside it — and `No use in the repo.` under the heading of an entry nothing uses. On the file's own page the definition's name is no longer bare text: `<a class="refs" href="HREF">` wraps the anchored `tok def` span, and `tok def schema` on a `.chr` constructor's or field's name, so a definition's name is the road to its own entries. The class word `refs` therefore names both a page and a link, which Q1(a) settled on the human's word rather than inventing a second: the sheet scopes its rules `main.refs` and keeps `a.refs` apart from them, and `main.refs :target` marks the entry a link arrived at, a references page being long enough that a reader needs to see where they landed. An href is relative to the page that holds it and resolves as a browser reads it, from that page's own directory, which is the one thing an offline page's link must get right (§2). Rejected: a page per definition, which would multiply the pages by the anchors; the three rules scoped without the ancestor, the word naming two things; a jump a script performs, since a link must work with scripts off (D15); an `<a>` around a run with no text, an empty anchor being a target a pointer cannot find; and a link on an `exp:` name, which no page anchors and whose entry would be empty. Measured on this repo: 532 references pages in 23,146,993 bytes, the largest 3,107,060 (`refs/vhc/runtime/primops-int.sls.html`); 14,031 entries in ten kinds — 9,533 definition, 1,971 record, 939 field, 727 constructor, 285 type, 232 note, 175 constraint, 136 function, 17 syntax and 16 condition — and 13,272 `a.refs` links on the 532 file pages that hold one (2026-12-04). X4's T08: on the branch's run the references pages are 539 in 24,022,560 bytes, the largest still 3,107,060 (`refs/vhc/runtime/primops-int.sls.html`); 14,240 entries in the same ten kinds — 9,673 definition, 1,987 record, 957 field, 743 constructor, 293 type, 240 note, 180 constraint, 136 function, 17 syntax and 16 condition — and 13,476 `a.refs` links on the 539 file pages that hold one |
| D50 | `names.html`, the data it carries, and the header's link to it — X3's T04, whose eight open points were coordinator calls. A fifth root page lists one row per entry: the name as a link to its definition on the file's page, the kind as a word, and the file as a link to the entry on the references page. The rows are in name order, ties by the file's path, then by the line, then by the anchor, so the last tiebreak is the anchor and the order does not rest on a sort's stability; the count line above the table is the run's own count of rows, derived and never written by hand. The same rows are written again as `assets/names.js`, one classic script assigning one global, because a page opened off the filesystem cannot fetch (§2); a check reads the two files and compares them row for row, so the index and its data cannot drift, and the script's rows are the four fields the search needs — name, kind, path, anchor — the line being no part of them. The header gains an `index` link beside `home`, written in one place and at each page's own depth, so every file page and every references page reaches the index while the entry page, the two trees, the report and the index itself stay as they were (D38). A name a file defines twice is two rows, since it is two entries, and an `exp:` name is no row. Rejected: a search box on the index page; a page per letter or a file per prefix; a hash table or JSON for the data, one script assigning one global being what `node` and a browser both read. Measured on this repo: 14,031 rows, `names.html` 2,940,948 bytes and `assets/names.js` 1,022,165, the header's link on 1,820 file pages and 532 references pages (2026-12-04). X4's T08: the branch's run has 14,240 rows, `names.html` 2,991,803 bytes and `assets/names.js` 1,040,625, and the header's link on 2,371 of the 2,375 pages (§4.1, §9) |
| D51 | A Note is a definition, and a token's text may hold several runs — X3's T05 and T06a. A Scheme block comment that starts `Note [Title]` defines a Note: its anchor is minted from the title like any definition's, its outline entry stands at the comment's first line in the outline's own words, and its references entry is of kind `note`. The title may be split over two comment lines (§7), and then the anchored run is the part of `Note [Title]` on the first line: the entry and the anchor are one thing, and the rest of the title is text after it. Only a comment's start defines a Note, a later `Note [` in the same block comment being a citation, and a Note is a declaration and no name to resolve — it shares the anchor counter and enters neither the resolver's cursor nor an export list. `.scm` files get no Notes. T05 left the Notes out of the index, nothing needing them yet; T06b put them there, where a citation is looked up by title. Drawing one needed a change under the markup: a token's text may hold several runs, on any of its lines, so a site's run carries its line inside the token and several runs at one position are drawn in order, each site's piece taking its own run's text with marked text between them and the token's remaining lines after it. A run on some but not all sites at one position, or runs out of order or overlapping, still stop the run: one anchor per definition is the structure the page wants, and a guess at a split it cannot see is worse than a plain token. Rejected: deriving the definitions from the declarations by a filter at its one use, which is a filter over thousands of names against one cons each; a Note's outline entry named by its title; and a token cut by a raw newline index instead of by the one rule that ends a line (§5.1), which a CRLF comment got wrong. Measured on this repo: 232 Note entries — 161 in `.sls`, 69 in `.chr` and 2 in `.ss` (2026-12-04) |
| D52 | Citations, and the report's third section — X3's T06b and T07. A `Note [Title]` in a comment that is no definition, Scheme or YCHR, is a citation, and it becomes a link to the Note it names when one lookup finds it: this file; the library named in `(lib)`, whose file is that library's own, `.chr` included; the file named after `in`, looked up as §5.4 and §6.3 look a path up, nearest first and by base name, with the nearest other file as the guess; and, with no `in` at all, the one Note of that title in the repo, as a guess and marked as one. A citation that finds its Note is a use of it: the Note's references entry lists the citation's line with its text, so a Note's entry is the whole conversation about it. A citation that finds none, or finds more than one, is plain text — the run never guesses between two Notes of one title. A target's trailing `.`, `,`, `:` or `;` is trimmed before the name is matched, an `in` that is spelled out searches only that file, and a candidate inside backticks — or after an odd number of backticks on its line — is prose about the machinery, not a citation, so it is no site and no row. The tooltip says where the Note is: the module name of a `.chr` target, the library's name for a `.sls` library, and the path when there is neither. Two runs at one position are ordered by the run's start, not only by its line, since `Notes [A] and [B]` on one line is otherwise two equal sites. The `.chr` targets are here rather than in T06b because a `.chr` file's Notes arrived with T07: until then a `.chr` target could not link at all. The report gains a third section for the misses, under the other two and outside the total line (D29): the total counts unresolved names, and a citation miss is neither counted nor uncounted, so the printed total and the sum the smoke test takes do not move. Rejected: a tooltip carrying a Note's title instead of the module or path it names; a fourth section per lookup step; and a run that guesses between two Notes of one title. Measured on this repo: 884 citations that find a Note, 52 that find none, 232 Note entries of the 14,031 (2026-12-04) |
| D53 | The script's pure core and the search box — X3's T08, with one coordinator overruling: the box is on references pages too. The script is one plain file, no build step and no packages (§9), with its pure part — `score`, `rank`, `hrefOf` — split off and exported for `node --test`, and its glue built when it runs. The box is created by the script and never written in a page, so a page with scripts off holds no control that would not work (D15), and a check pins that a page holds no box markup rather than leaving it to the goldens. The data arrives as a `<script src>` on the box's first use — one load per page, and a load that fails takes its element out of the document so a reader who keeps typing leaves no dead script behind — and the prefix comes from the script's own `src`, read while it runs, so a page at any depth finds the data with no markup telling it where it is. The box goes into the header beside the name index's link, the run's other way in, and only on a page that has that link: every file page and every references page, 2,352 of the 2,356, the entry page, the two trees, the report and the index having none. Ranking is `score`'s, ties by the shorter name, then by the name, then by the file's path, twenty rows shown, and the box passes its twenty, a limit past the count being every hit. Rejected: `fetch`, storage or any network call (§2); the box in the markup (D15); and a second ranker for the tree's filter, which D39 records. Measured on this repo: 35 node tests over four files, `assets/script.js` 30,273 bytes and `assets/style.css` 15,749 (2026-12-04). X4's T08: 39 node cases over the four files, `assets/script.js` 32,231 bytes and `assets/style.css` 15,838, and the box on the same 2,371 pages (§9) |
| D54 | The hover card and a local's occurrences — X3's T09. A hover on a local's link marks its group — one group at a time, `occ` on the binder and on every use of the same name — so a reader sees how far a local reaches without reading the code twice; a hover on a use raises a card that replaces the native tooltip: the script builds a `div` from the link's `title`, empties that title while the card shows so the browser's own tooltip cannot race it, places the card beside the link and never over the line it points at, and clamps it inside the window on both axes at an edge where it fits on neither side, which is the one corner where it may cover code. A `scroll`, captured so the panes count, and a `resize` or a `pageshow` hide the card, since a page that moves under a standing card would leave it over the line it names, and a back button out of the cache would restore one no pointer is on. A group is `occurrences`' answer: one group per name in one scope, keyed by the href and the name together, the binder first when some item's href is its own row and document order when none is. A YCHR variable is no site of `occurrences`': its groups are `variableGroups`', which X4 added (§6.3, D57). Rejected: a card written into the markup for something a pointer alone shows, and re-placing the card on scroll instead of dismissing it. Measured on this repo: 76,895 groups over 508 pages, 18 of which have no item whose href is its own row — a `define-record-type` constructor's name is never written in the row it is bound on — so a hover on one marks the uses and no binder; that is the data's limit and not the script's (2026-12-04). X4's T08: the branch's run makes 79,931 groups over 516 pages, 29 of them binderless among the 77,989 the local names alone make over 506 pages, and the other 1,942 are the variable groups X4's `.chr` pages make, which this row's 76,895 counted none of |
| D55 | The tree's filter and a crumb that opens its directory — X3's T10, which is D39 built. `tree.html` loads the script for a box of its own: typing hides the entries whose path does not hold the text and opens the directories on the way to the ones that do, `Ctrl-K` focuses the box and `Escape` clears it, and the reader's own open set is recorded before the first keystroke and restored exactly on `Escape` and on a cleared box, so filtering never closes a directory the reader opened. The pure answer to one query is `filterTree(items, query)`, giving the entries to keep and the directories to open, and the glue applies it. A crumb's click sends the frame one `postMessage` — `'*'`, a plain `{dir: path}` and nothing else — and the frame opens and marks that chain, clearing its own box and restoring the open set first, so a mark is never left inside a hidden directory; the crumb keeps its href, the message is sent before the default is prevented, and only a press of `detail` 1 takes the message, so a browser that refuses it, a keyboard `Enter` on a focused crumb, a double click and a modified click all navigate as they do with scripts off. A directory the frame cannot read out of the path does nothing. Rejected: a filter baked into the page as more markup with a static copy per prefix (D39); pointing the crumb's href at `tree.html`, which with scripts off would land on a tree with every directory closed; and decoding `%XX` in a directory's name, no directory among the 274 needing it. Measured on this repo: 274 directories, `tree.html` 260,087 bytes, and 2,353 pages loading the script — every file page, every references page and the tree (2026-12-04) |
| D56 | The done-when's two walks, X3's T11 — and the one thing no walk can see. §12's smoke test walks X3's two names on its own run of this repo: `vhc/chr/ir.chr`'s constructor `top`, whose definition name must be a link to `refs/vhc/chr/ir.chr.html#def:top:2` and a row of that entry a link back into `src/tests/unit/ir-schema.ss.html` at a line that really holds it; and `src/checker/ast.sls`'s citation split over two lines, `See Note [AST` and `diags]`, which must reach `#def:AST%20diags` — the split X3 had to close, a title's window being two lines. Each is one check, and each was proved red with its feature removed: with `chr-index.sls`'s `entry-kind-of` answering `none` for a constructor the suite read `1035 passed, 21 failed`, walk A failed and walk B stayed green; with `note-text.sls`'s citation window narrowed to one line it read `1049 passed, 7 failed`, walk B failed and walk A stayed green; both restored, the suite is green. A walk that would pass with its feature gone is no walk, and each asks the fragment rather than accepting a namesake. The one thing no walk can see: 932 `a.refs` links and 18,017 `a.use` links carry a `%HH` fragment — 634 distinct fragments over 211 pages, 932 of the index's 14,031 rows — and no percent-decoded form of any of them names an id in the run, 37,967 ids being there to name, so each resolves only because a browser tries the raw fragment before the decoded one. It is not a broken link today and no check can see the question, a check reading the href the page wrote; the fix would be `%` to `%25` in the hrefs, and that is its own decision, not taken here (2026-12-04). X4's T08: the branch's run has 940 `a.refs` links and 18,095 `a.use` links carrying a `%HH` fragment — 642 distinct fragments over 215 pages, 940 of the index's 14,240 rows — thirteen of the use links being the thirteen citations this task closed, each a Note's title in the fragment, and the question stands where this row left it |
| D57 | A body's names, a program's names, and X4's numbers — the milestone's last task wrote it, from the branch's own measurements (G7 to G10 and Q1(a) are coordinator calls). A rule's or an equation's body is not text: its names are sites, and the rule's own name and a variable are not (§6.1, §6.3). The positions split in two — a rule's head, a goal and a `when` guard's conjunct ask a constraint or a function, while an argument, an item of `[...]`, an operand of `is` or `=` and a term after an equation's `->` ask a function and then a constructor — and the run's own declarations are asked before the language's names and never between a position's two rows, so a name a file declares is the file's where the language has it too. The language's names are seven the renamer reserves and three copies of YCHR's `libraries/*.chr` under `code-explorer/data/`, the prelude's and one per imported library. A variable is no link: its run is `<span class="tok variable" data-occ="N">`, N the clause's own place in the file from 1, and the script groups by the number and the name together, `_` exempt and `_Foo` a name (Q1(a)). No link, because §6.3 says a variable is no name site and a run of links would have to name a binder the language has not; the attribute is the one a page writes on a run beside its class (§4.3). A `host:` call's procedure is a use of the one top-level Scheme definition the run has for it, a guess that says so, and two definitions in one file are as little an answer as one in each of two (§6.3, §4.6); a `host:` gap is counted whatever the file leans on, since the leaning question would hide a name the repo has nowhere (§4.7). A program is a directory whose base name a Scheme file of the run imports as `(ychr generated P)`, made of that directory's `.chr` files and the repo's `chr/` (§6.5); `MOD:NAME/ARITY` links by membership and never by a lookup — the build names a module's file after the module, and a name must not leave the file whose declaration minted it — while the maker is the one generated name with no declaration of any file, a whole page and no fragment. A program's one guess is its directory's, on the maker's link, and it counts directories and not files: ` (guess: N directories named P)`, or ` (guess: no P outside a test data directory)`, because a program need have no `P.chr`. A constructor's row reads `constructor of T: …` now that a body's names reach pages, and a name two declarations share reads two ways, the words saying which: `type: defined in this file` against `constructor of pt: defined in this file` (§4.6). A report row is one site and not one name: 46,954 rows in all, 46,918 of names for 46,617 distinct line-and-name pairs and 36 of citations, and the counted section's 46,916 names in 50 files with its 2 in 1. The citations' section read 53 at T07's head: T06 fixed the ones its own lines wrote, and this task the nine it left, in two rounds — its first two in `chr-index.sls` and two in `tests/unit/chr-index.ss`, and its second `chr-index.sls`'s other two, `chr-schema.sls`'s one, `note-lookup.sls`'s three and one in each of `chr/cx_scheme.chr` and `chr/cx_page.chr` — each `in (code-explorer …)` or `in (ychr ground-types …)` now, which is how §7 spells a library — and the branch review added a third round, four lines that cite `[What a `use_module` gives a page]` without its backticks, two in `chr-decl.sls` and two in `tests/unit/chr-decl.ss`, so the section reads 36. Measured on this branch: 1,222 checks, 39 node cases, 1,832 pages of 1,832 files and 2,375 pages in all, 46,918 unresolved names (46,916 counted, 2 not counted), 14,240 entries in the name index, 13,476 definition links over 539 references pages, and a full run of 3.7 to 4.0 s (2026-12-06) |
