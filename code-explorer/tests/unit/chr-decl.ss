;;; Tests for (code-explorer chr-decl): the declarations of a `.chr` file,
;;; their anchors, the export marks, the name sites and the class positions
;;; (spec §6.2, §4.4). Every case here is a string: the page these declarations
;;; are drawn on is the fixture `tests/fixtures/tree/nested/decl.chr`, whose
;;; golden `tests/fixtures/golden/src/nested/decl.chr.html` the page tests
;;; compare, character for character.
;;;
;;; One check per row of §6.2's table, then the rules that are easy to get
;;; wrong (the `:2` of a repeat, the `C-i` of a positional field, what
;;; declares nothing), then a pass over every tracked `.chr` file.
;;;
;;; Everything is local to the let: run.ss loads every test file into one
;;; process, so a top-level define here would shadow another file's.
(import (chezscheme) (code-explorer chr-read) (code-explorer chr-decl)
        (code-explorer text) (code-explorer tests harness)
        (vhc std) (vhc match) (prefix (ychr ground-types cx_chr) cr:))

(let ()

  ;; A declaration as the checks compare it: its row, its name, its anchor,
  ;; the line it is on, the type it belongs to, the constructor a field
  ;; belongs to, its arity and whether the header exports it.
  (define (decl-view d)
    (list (cr:declaration-kind d) (cr:declaration-name d)
          (cr:declaration-anchor d) (cr:declaration-line d)
          (cr:declaration-ty d) (cr:declaration-owner d)
          (cr:declaration-arity d) (cr:declaration-exported d)))

  ;; The two things only a field carries: its label and its type as the source
  ;; spells it (§6.2, G5). Every other row has neither.
  (define (field-text-view d)
    (list (cr:declaration-label d) (cr:declaration-type_text d)))

  ;; The label and type text of the declarations called name in a text.
  (define (texts-named text name)
    (map field-text-view
         (filter (lambda (d) (string=? (cr:declaration-name d) name))
                 (decls-of text))))

  ;; The views of the declarations of a text that are no field.
  (define (non-field-texts text)
    (map field-text-view
         (filter (lambda (d) (not (cr:dk_field? (cr:declaration-kind d))))
                 (decls-of text))))

  ;; The values of values, once each, in the order they first appear.
  (define (distinct values)
    (let loop ([rest values] [done '()])
      (cond
        [(null? rest) (reverse done)]
        [(some? (memp (lambda (v) (equal? v (car rest))) done)) (loop (cdr rest) done)]
        [else (loop (cdr rest) (cons (car rest) done))])))

  ;; Where a declaration stands, as (line col).
  (define (decl-position d)
    (list (cr:declaration-line d) (cr:declaration-col d)))

  ;; A site as the checks compare it: its kind, where it stands, the name it
  ;; spells, the arguments it is given, the row it lands on and its anchor.
  (define (site-view s)
    (list (cr:site-kind s) (cr:site-line s) (cr:site-col s) (cr:site-name s)
          (cr:site-arity s) (cr:site-target s) (cr:site-anchor s)))

  ;; A site as the checks compare it when its position is not the point: its
  ;; kind, its name, its arity, the file it links to and whether that was a
  ;; guess. The last two are none and #f here: a declaration parser reads one
  ;; file, so §6.3's lookup is what fills them, and the checks below that care
  ;; read cr:site-path and cr:site-guess directly.
  (define (site-summary-view s)
    (list (cr:site-kind s) (cr:site-name s) (cr:site-arity s)
          (cr:site-path s) (cr:site-guess s)))

  ;; The imports of a text, in file order, as (module carries-a-list entries),
  ;; an entry being (kind name arity).
  (define (imports-of text)
    (map (lambda (import)
           (list (cr:chr_import-module import) (cr:chr_import-list import)
                 (map (lambda (entry)
                        (list (cr:chr_import_entry-kind entry)
                              (cr:chr_import_entry-name entry)
                              (cr:chr_import_entry-arity entry)))
                      (cr:chr_import-entries import))))
         (cr:chr_info-imports (info-of text))))

  ;; The sites of a text that a `use_module` makes — a module's name and the
  ;; entries of its list — in file order.
  (define (import-sites-of text)
    (map site-summary-view
         (filter (lambda (s)
                   (cr:module_site? (cr:site-kind s)))
                 (cr:chr_info-sites (info-of text)))))

  ;; Does one of these sites stand at (line, col)?
  (define (site-at? sites line col)
    (some? (memp (lambda (site) (and (= (cr:site-line site) line)
                                     (= (cr:site-col site) col)))
                 sites)))

  ;; The import entries of a text whose position is no site's: the two lists
  ;; must agree about where an entry stands, or a page would draw it nowhere
  ;; (§4.4).
  (define (entry-position-problems text)
    (let* ([info (info-of text)]
           [sites (cr:chr_info-sites info)])
      (let loop ([rest (cr:chr_info-imports info)] [bad '()])
        (cond
          [(null? rest) (reverse bad)]
          [else
           (loop (cdr rest)
                 (fold-left
                  (lambda (bad entry)
                    (if (site-at? sites (cr:chr_import_entry-line entry)
                                  (cr:chr_import_entry-col entry))
                        bad
                        (cons (cr:chr_import_entry-name entry) bad)))
                  bad
                  (cr:chr_import-entries (car rest))))]))))

  ;; The sites of a file whose new fields say the wrong thing: the lookup is
  ;; §6.3's, so a declaration parser places no name in another file and
  ;; guesses nothing, a module's name has no anchor and no row, every other
  ;; site has both, an unplaced one has the row it would land on, and a
  ;; `host:` call has neither. An entry of an import list names another file's
  ;; declaration and asks one row, so it is no body name whatever its kind
  ;; says: only `place-entry` reads it (§6.2).
  (define (site-field-problems path sites imports)
    (let loop ([rest sites] [bad '()])
      (cond
        [(null? rest) (reverse bad)]
        [else
         (let* ([site (car rest)]
                [kind (cr:site-kind site)]
                [entry? (import-entry-site? site imports)]
                [right?
                 (cond
                   ;; A body name asks two rows and lands on one: a placed site
                   ;; has cleared the fallback, and one nothing answered keeps
                   ;; both (Note [A body's names] in (code-explorer chr-decl)).
                   [(and (body-site? site) (not entry?) (cr:use_site? kind))
                    (and (some? (cr:site-anchor site))
                         (some? (cr:site-target site))
                         (not (cr:site-fallback site)))]
                   [(and (body-site? site) (not entry?))
                    (and (not (cr:site-anchor site))
                         (some? (cr:site-target site))
                         (some? (cr:site-fallback site)))]
                   [(cr:site-path site) #f]
                   [(cr:site-guess site) #f]
                   [(cr:module_site? kind)
                    (and (not (cr:site-anchor site))
                         (not (cr:site-target site)))]
                   [(cr:unplaced_site? kind)
                    (and (not (cr:site-anchor site))
                         (some? (cr:site-target site)))]
                   ;; A Note's title is anchored on its own run, and a citation
                   ;; is placed by §7's lookup, which one file's walk is not.
                   [(cr:note_site? kind)
                    (and (some? (cr:site-anchor site))
                         (some? (cr:site-target site))
                         (some? (cr:site-run site)))]
                   [(cr:citation_site? kind)
                    (and (not (cr:site-anchor site))
                         (not (cr:site-target site))
                         (some? (cr:site-run site)))]
                   ;; A `host:` call names a Scheme definition, which is no
                   ;; declaration of this language: the lookup gives it an
                   ;; anchor, a file and a guess, and one file's walk gives it
                   ;; none (§6.3).
                   [(cr:host_site? kind)
                    (and (not (cr:site-anchor site))
                         (not (cr:site-target site)))]
                   [else
                    (and (some? (cr:site-anchor site))
                         (some? (cr:site-target site)))])])
           (loop (cdr rest)
                 (if right?
                     bad
                     (cons (site-line-problem path site "a field of a site is wrong")
                           bad))))])))

  ;; The body sites of a file that stand on no atom token. §6.3 resolves no
  ;; variable, and a site on one would draw a link over a variable and put two
  ;; pieces where the markup's merge of the two lists expects one (§4.4, §6.3).
  (define (body-token-problems path table sites)
    (map (lambda (site)
           (site-line-problem path site "no atom token starts here"))
         (filter (lambda (site)
                   (let ([tok (hashtable-lookup
                               table (position-key (cr:site-line site)
                                                   (cr:site-col site)))])
                     (and (body-site? site)
                          (or (not tok) (not (cr:atom? (cr:token-kind tok)))))))
                 sites)))

  ;; The body sites of a file whose atom spells another name: the anchor, the
  ;; tooltip and the references row all carry the site's name, and YCHR reads the
  ;; atom's (Note [A body's names] in (code-explorer chr-decl)).
  (define (body-spelling-problems path table sites)
    (map (lambda (site)
           (site-line-problem path site "its token spells another name"))
         (filter (lambda (site)
                   (let ([tok (hashtable-lookup
                               table (position-key (cr:site-line site)
                                                   (cr:site-col site)))])
                     (and (body-site? site) tok
                          (cr:atom? (cr:token-kind tok))
                          (not (string=? (atom-name tok) (cr:site-name site))))))
                 sites)))

  ;; The body names whose row is not the one the declaration they link to
  ;; declares: placement overwrites the row a site asked with the row that
  ;; answered, so the tooltip and the references row name the row that landed
  ;; (§6.3).
  (define (body-target-problems path decls sites)
    (map (lambda (site)
           (site-line-problem path site "the row it links is not the row it landed on"))
         (filter (lambda (site)
                   (and (body-site? site) (cr:use_site? (cr:site-kind site))
                        (cr:site-anchor site)
                        (let ([decl (declaration-at decls (cr:site-anchor site))]
                              [row (cr:site-target site)])
                          (or (not decl)
                              (not row)
                              (not (eq? (cr:declaration-kind decl) row))))))
                 sites)))

  ;; The declaration of a file whose anchor is this one, or none.
  (define (declaration-at decls anchor)
    (find (lambda (decl)
            (let ([own (cr:declaration-anchor decl)])
              (and own (string=? own anchor))))
          decls))

  ;; A class position as the checks compare it: line, column, kind.
  (define (class-view c)
    (list (cr:class_position-line c) (cr:class_position-col c)
          (cr:class_position-kind c)))

  (define (decls-of text) (cr:chr_info-declarations (info-of text)))

  (define (sites-of text) (map site-view (cr:chr_info-sites (info-of text))))

  ;; A body site as the checks compare it: its kind, where it stands, the name
  ;; it spells, the arguments it is given, the two rows it asks — the first of
  ;; which a placement writes over — and its anchor (§6.3).
  (define (body-site-view site)
    (list (cr:site-kind site) (cr:site-line site) (cr:site-col site)
          (cr:site-name site) (cr:site-arity site) (cr:site-target site)
          (cr:site-fallback site) (cr:site-anchor site)))

  ;; The body sites of a text, in file order: no declaration's own name, no type
  ;; name and no entry of an import list.
  (define (body-sites-of text)
    (let ([info (info-of text)])
      (map body-site-view
           (filter (lambda (site)
                     (and (body-site? site)
                          (not (import-entry-site? site
                                                   (cr:chr_info-imports info)))))
                   (cr:chr_info-sites info)))))

  ;; The `host:` sites of a text, in file order.
  (define (host-sites-of text)
    (map body-site-view
         (filter (lambda (site) (cr:host_site? (cr:site-kind site)))
                 (cr:chr_info-sites (info-of text)))))

  ;; The run a site stands for, as (line from to), or 'none for a site that is
  ;; its token whole (§7): a Note's title and a citation's words are runs.
  (define (runs-of text)
    (map (lambda (s)
           (let ([run (cr:site-run s)])
             (if run
                 (list (cr:comment_run-line run) (cr:comment_run-from run)
                       (cr:comment_run-to run))
                 'none)))
         (cr:chr_info-sites (info-of text))))

  (define (classes-of text) (map class-view (cr:chr_info-positions (info-of text))))

  (define (module-of text) (cr:chr_info-module (info-of text)))

  ;; The info of a text read at a fixed path: a file with no `:- module`
  ;; takes the path's last component (G7), so the path is part of the check.
  (define (info-of text) (chr-info text (read-chr text) "vhc/chr/probe.chr"))

  (define (info-at path text) (chr-info text (read-chr text) path))

  ;; An occurrence of a variable as the checks compare it: the clause it stands in
  ;; and the name it spells (spec §6.3, §9).
  (define (occurrence-view occurred)
    (cons (cr:variable_occurrence-clause occurred)
          (cr:variable_occurrence-name occurred)))

  ;; The occurrences of a text's variables, in file order.
  (define (occurrences-of text)
    (map occurrence-view (cr:chr_info-variables (info-of text))))

  ;; An occurrence as the checks compare its position: line, column and name.
  (define (occurrence-place-view occurred)
    (list (cr:variable_occurrence-line occurred)
          (cr:variable_occurrence-col occurred)
          (cr:variable_occurrence-name occurred)))

  ;; The views of the declarations of a text.
  (define (views-of text) (map decl-view (decls-of text)))

  ;; An import whose list holds one entry of each shape §6.2 gives a row: a
  ;; type, a constraint and a function.
  (define import-text ":- use_module(core, [type(t/0), c/1, fun f/1]).\n")

  ;; The constructor declarations of a text: the `'vhc-core'` case needs one
  ;; where the type's own name is not what it looks for.
  (define (constructors-of text)
    (filter (lambda (d) (cr:dk_constructor? (cr:declaration-kind d)))
            (decls-of text)))

  ;; The anchors of the declarations of a text, in file order.
  (define (anchors-of text)
    (map (lambda (d) (cr:declaration-anchor d)) (decls-of text)))

  ;; The first declaration of a kind and name in these declarations, or none.
  (define (decl-named decls kind name)
    (find (lambda (d) (and (eq? (cr:declaration-kind d) kind)
                           (string=? (cr:declaration-name d) name)))
          decls))

  ;; The anchor of a declaration, or 'missing for one the text does not
  ;; declare: the one spelling of "no such declaration" in these checks.
  (define (anchor-of found)
    (if found (cr:declaration-anchor found) 'missing))

  ;; The anchor of the first declaration of a kind and name in a text.
  (define (anchor-named text kind name)
    (anchor-of (decl-named (decls-of text) kind name)))

  ;; One text with one row after another: a type of three nullary
  ;; constructors, a positional constructor, a function type, a quoted atom's
  ;; name, an opaque type, a built-in type name, the two constraint
  ;; spellings and the two function spellings. It has a module and no export
  ;; list, so everything in it is exported (G7).
  (define rows-text
    (string-append
     ":- module(ir).\n"
     ":- chr_type color ---> red ; green ; blue.\n"
     ":- chr_type pos ---> pt(int, int).\n"
     ":- chr_type fn ---> fn(cb :: fun(int) -> int end).\n"
     ":- chr_type format ---> 'vhc-core'(version :: int).\n"
     ":- opaque_type opaque.\n"
     ":- chr_type boxed ---> boxed(t :: type_name).\n"
     ":- chr_constraint c/1.\n"
     ":- chr_constraint note(color, string).\n"
     ":- function (size(list(color)) -> int), shade/1.\n"))

  (define positional-text ":- chr_type pos ---> pt(int, int).\n")

  ;; A function type's `fun`, `end` and its built-in argument and result are
  ;; no site: `int` is one of the seven built-ins, `fun` and `end` spell the
  ;; function type, and §6.2 says only its argument and result types are
  ;; type names. So this declaration carries none — and a type it declares
  ;; is found inside the same spelling, which is the half that could be
  ;; missed.
  (define fn-text ":- chr_type cb ---> cb(f :: fun(int) -> int end).\n")

  (define fn-type-text
    (string-append ":- chr_type color ---> red.\n"
                   ":- chr_type cb ---> cb(f :: fun(color) -> int end).\n"))

  ;; A constraint's arguments: a type of this file is a use site that links
  ;; to it, a built-in is plain text and no site.
  (define note-text
    (string-append ":- chr_type color ---> red.\n"
                   ":- chr_constraint note(color, string).\n"))

  ;; A function's signature: `list` is built-in (no site), the type inside it
  ;; is a use site.
  (define function-text
    (string-append ":- chr_type color ---> red.\n"
                   ":- function (size(list(color)) -> int), shade/1.\n"))

  (define top-text ":- chr_type top ---> top(bndr :: int, rhs :: int).\n")

  (define thrice-text (string-append ":- chr_type x ---> a.\n"
                                     ":- chr_type x ---> a.\n"
                                     ":- chr_type x ---> a.\n"))

  (define export-only-text ":- module(m, [type(loc/0), p/1]).\n")

  ;; A `type(T/N)` entry stands for the type and all its constructors and
  ;; labels; a `c/N` and a `fun f/N` entry for the name they spell, by name
  ;; and arity; a name in no list is not exported, and a rule is never in the
  ;; list at all.
  (define marks-text
    (string-append
     ":- module(m, [type(color/0), c/1, fun f/1]).\n"
     ":- chr_type color ---> red ; mix(v :: int).\n"
     ":- chr_type other ---> lone.\n"
     ":- chr_constraint c(any), d(int).\n"
     ":- function (f(int) -> int), g/1.\n"
     "paint @ c(_) <=> true.\n"))

  ;; Two types that declare one constructor name: a field's export mark comes
  ;; from its own type, and not from the first type to declare that owner.
  (define same-owner-text
    (string-append ":- module(m, [type(a/0)]).\n"
                   ":- chr_type a ---> c(x :: int).\n"
                   ":- chr_type b ---> c(y :: int).\n"))

  ;; An equation (with and without a guard), an unnamed rule, a comment, the
  ;; two `use_module` spellings and a directive §6.2 gives no row all declare
  ;; nothing of their own (G2) — an equation's head is a body name and its result
  ;; is no site (§6.3, Note [A body's names] in (code-explorer chr-decl)), which
  ;; the check below spells out.
  (define nothing-text
    (string-append
     "% a comment\n"
     ":- use_module(scheme).\n"
     ":- use_module(core, [type(loc/0)]).\n"
     ":- inline(double/1).\n"
     "f([]) -> 0.\n"
     "f([_|T]) when T == [] -> 1.\n"
     "<=> true.\n"
     "size(X) -> X >= 0.\n"))

  ;; A rule is one declaration for the outline and no anchor and no site
  ;; (§6.2, D31), and its name is a class position.
  (define rule-text ":- module(p, []).\npaint @ note(C, _) <=> C = red.\n")
  (define quoted-rule-text ":- module(p, []).\n'a b' @ note(C) <=> true.\n")

  ;; `module` is a directive head on the first line and a field label on the
  ;; second: one class position, and none at the label's own column.
  (define field-label-text ":- module(m, []).\n:- chr_type t ---> c(module :: int).\n")

  (define ir-info (info-at "vhc/chr/ir.chr"
                           (read-file->string "vhc/chr/ir.chr")))

  (define core-info (info-at "vhc/chr/core.chr"
                             (read-file->string "vhc/chr/core.chr")))

  ;; The tracked paths, git's answer: the pass sees the repo, not a list a
  ;; test kept. Its own list file, so that chr-read.ss's pass cannot race it.
  (define (tracked-paths!)
    (let ([status (system (string-append
                           "git -c core.quotePath=false ls-files > "
                           "build/explorer-chr-decl-files.txt"))])
      (if (= 0 status)
          (filter (lambda (path) (> (string-length path) 0))
                  (split-lines
                   (read-file->string "build/explorer-chr-decl-files.txt")))
          '())))

  ;; Does path name a YCHR file?
  (define (chr-path? path)
    (let ([len (string-length path)])
      (and (>= len 4) (string=? (substring path (- len 4) len) ".chr"))))

  ;; The token starting at each position of a read, keyed by "line:col".
  (define (position-table tokens)
    (let ([table (make-hashtable string-hash string=?)])
      (for-each
       (lambda (tok)
         (hashtable-set! table
                         (string-append (number->string (cr:token-line tok)) ":"
                                        (number->string (cr:token-col tok)))
                         tok))
       tokens)
      table))

  ;; The key a site's position is filed under.
  (define (position-key line col)
    (string-append (number->string line) ":" (number->string col)))

  ;; The token at a site's position, or none when no token starts there: a
  ;; site off its token is one of the pass's failures.
  (define (token-at table site)
    (hashtable-lookup table (position-key (cr:site-line site) (cr:site-col site))))

  ;; The text of the token at a site's position, or "" when there is none.
  (define (token-text-at table site)
    (let ([tok (token-at table site)])
      (if tok (cr:token-text tok) "")))

  ;; The name the token at a site's position spells, or "" when there is
  ;; none: atom-name's rule, so `'fun'` is `fun` (§6.2, §6.4).
  (define (token-name-at table site)
    (let ([tok (token-at table site)])
      (if tok (atom-name tok) "")))

  ;; Is every character of str a digit? The `i` of `C-i` is one.
  (define (all-digits? str)
    (let ([len (string-length str)])
      (and (> len 0)
           (let loop ([i 0])
             (cond
               [(= i len) #t]
               [(char-numeric? (string-ref str i)) (loop (+ i 1))]
               [else #f])))))

  ;; Is name the `C-i` whose token spells C? That is the one row whose
  ;; declaration is longer than the token it stands on (Note [Unlabelled
  ;; fields]) — the list is checked, not tolerated.
  (define (positional-name? token-text name)
    (let ([n (string-length token-text)])
      (and (> n 0)
           (> (string-length name) (+ n 1))
           (string=? (substring name 0 n) token-text)
           (char=? (string-ref name n) #\-)
           (all-digits? (substring name (+ n 1) (string-length name))))))

  ;; D32's safe set, written out here rather than asked of the library, so
  ;; that a change to the library is a failure and not a silent pass.
  (define (safe-char? ch)
    (or (and (char>=? ch #\a) (char<=? ch #\z))
        (and (char>=? ch #\A) (char<=? ch #\Z))
        (and (char>=? ch #\0) (char<=? ch #\9))
        (some? (memv ch (list #\! #\$ #\& #\* #\+ #\- #\. #\/ #\< #\= #\>
                              #\? #\@ #\^ #\_ #\~)))))

  ;; Is ch an upper-case hex digit? `encode-char` writes those only.
  (define (hex-digit? ch)
    (or (and (char>=? ch #\0) (char<=? ch #\9))
        (and (char>=? ch #\A) (char<=? ch #\F))))

  ;; Is anchor's body from index i on safe characters and %HH runs, ending
  ;; there or at a `:N` that ends the anchor?
  (define (anchor-body-ok? anchor i len)
    (cond
      [(= i len) #t]
      [else
       (let ([ch (string-ref anchor i)])
         (cond
           [(safe-char? ch) (anchor-body-ok? anchor (+ i 1) len)]
           [(char=? ch #\%)
            (and (< (+ i 2) len)
                 (hex-digit? (string-ref anchor (+ i 1)))
                 (hex-digit? (string-ref anchor (+ i 2)))
                 (anchor-body-ok? anchor (+ i 3) len))]
           [(char=? ch #\:)
            (and (< (+ i 1) len) (all-digits? (substring anchor (+ i 1) len)))]
           [else #f]))]))

  ;; Does anchor spell D32's scheme: `def:` or `exp:`, a non-empty body, and
  ;; the `:N` of a repeat where one is?
  (define (anchor-ok? anchor)
    (let ([len (string-length anchor)])
      (cond
        [(starts-with? anchor "def:") (and (> len 4) (anchor-body-ok? anchor 4 len))]
        [(starts-with? anchor "exp:") (and (> len 4) (anchor-body-ok? anchor 4 len))]
        [else #f])))

  ;; The anchors that more than one declaration of a file mints, each once:
  ;; two declarations minting `def:top` would write one id twice, and no page
  ;; check would see it (link.ss's Finding 3).
  (define (duplicate-anchors anchors)
    (let loop ([rest (list-sort string<? anchors)] [bad '()])
      (cond
        [(null? rest) (reverse bad)]
        [(null? (cdr rest)) (reverse bad)]
        [(string=? (car rest) (cadr rest)) (loop (cdr rest) (cons (car rest) bad))]
        [else (loop (cdr rest) bad)])))

  ;; The declarations of a file as its anchors alone, the none ones (a
  ;; rule's) left out.
  (define (declaration-anchors decls)
    (let loop ([rest decls] [done '()])
      (cond
        [(null? rest) (reverse done)]
        [else
         (let ([anchor (cr:declaration-anchor (car rest))])
           (loop (cdr rest) (if anchor (cons anchor done) done)))])))

  ;; The declaration a site's anchor is written on, or none: the def site
  ;; that mints it stands in the same file.
  (define (declaration-anchored decls anchor)
    (find (lambda (d)
            (let ([own (cr:declaration-anchor d)])
              (and own (string=? own anchor))))
          decls))

  ;; Is a def site's token the token its name was made from? A type, a
  ;; constructor, a constraint, a function and an export entry spell their
  ;; name in full; a labelled field's name is `C-L` and its token spells `L`
  ;; (the label's own token); a positional field's name is `C-i` and its
  ;; token spells `C` (Note [Unlabelled fields]).
  (define (def-site-agrees? table decls site)
    (let* ([token-name (token-name-at table site)]
           [name (cr:site-name site)]
           [anchor (cr:site-anchor site)]
           [decl (if anchor (declaration-anchored decls anchor) #f)])
      (cond
        [(not decl) #f]
        [(cr:dk_field? (cr:declaration-kind decl))
         (let ([owner (cr:declaration-owner decl)])
           (or (and owner
                    (string=? name (string-append owner "-" token-name)))
               (positional-name? token-name name)))]
        [else (string=? token-name name)])))

  ;; What one file's sites say is wrong: a def site whose token is not the
  ;; one its name was made from, a use site whose anchor is no
  ;; declaration's, and an anchor that is not D32's scheme.
  (define (site-problems path text table info)
    (let* ([decls (cr:chr_info-declarations info)]
           [anchors (declaration-anchors decls)])
      (let loop ([rest (cr:chr_info-sites info)] [bad '()])
        (cond
          [(null? rest) (reverse bad)]
          [else
           (let* ([site (car rest)]
                  [kind (cr:site-kind site)]
                  [name (cr:site-name site)]
                  [anchor (cr:site-anchor site)]
                  [line (cr:site-line site)])
             (loop
              (cdr rest)
              (append
               (reverse
                (cond
                  [(cr:def_site? kind)
                   (if (def-site-agrees? table decls site)
                       '()
                       (list (site-problem path text line "token"
                                           (token-text-at table site) name)))]
                  [(cr:use_site? kind)
                   (if (and anchor (some? (memp (lambda (a) (string=? a anchor))
                                                anchors)))
                       '()
                       (list (site-problem path text line "target" "" name)))]
                  [else '()]))
               bad)))]))))

  ;; One line of a failure, with the file and the line in it (D41).
  (define (site-problem path text line what got name)
    (string-append path ":" (number->string line) ": the " what " of a site "
                   "is not " name " (got " got ")" text))

  ;; The anchors of a file that are not D32's scheme.
  (define (bad-anchors path decls)
    (let loop ([rest decls] [bad '()])
      (cond
        [(null? rest) (reverse bad)]
        [else
         (let ([anchor (cr:declaration-anchor (car rest))])
           (loop (cdr rest)
                 (if (or (not anchor) (anchor-ok? anchor))
                     bad
                     (cons (string-append path ": " anchor) bad))))])))

  ;; The sites of a file that stand out of (line, col) order: the markup marks
  ;; one token after another, so a site behind the one before it would be marked
  ;; nowhere at all (§4.4), and a pass that reads the lines from the sites' own
  ;; numbers would ask for one it has already gone past (code-explorer
  ;; chr-index). The problem names the pair.
  (define (site-order-problems path sites)
    (let loop ([rest sites] [before #f] [bad '()])
      (cond
        [(null? rest) (reverse bad)]
        [else
         (let ([site (car rest)])
           (loop (cdr rest) site
                 (if (and before (site-behind? site before))
                     (cons (order-problem path before site) bad)
                     bad)))])))

  ;; The problem a site behind the one before it is, both positions named: line
  ;; and column, as the site list holds them.
  (define (order-problem path before site)
    (string-append path ": " (position-words site) " comes after "
                   (position-words before) ", out of (line, col) order"
                   " (the site of " (cr:site-name site) ")"))

  ;; Where a site stands, as line:column.
  (define (position-words site)
    (string-append (number->string (cr:site-line site)) ":"
                   (number->string (cr:site-col site))))

  ;; Is site a behind site b in reading order?
  (define (site-behind? a b)
    (or (< (cr:site-line a) (cr:site-line b))
        (and (= (cr:site-line a) (cr:site-line b))
             (< (cr:site-col a) (cr:site-col b)))))

  ;; The sites of a file that do not stand on the start of a token: the markup
  ;; looks for a site's token by its position, and a site off one would draw
  ;; the name plain, with no link and no word (§4.4, D32).
  (define (site-token-problems path table sites)
    (let loop ([rest sites] [bad '()])
      (cond
        [(null? rest) (reverse bad)]
        [else
         (let ([site (car rest)])
           (loop (cdr rest)
                 (if (token-at table site)
                     bad
                     (cons (site-line-problem path site "no token starts here")
                           bad))))])))

  ;; One line of a failure, with the file, the line and the column in it (D41).
  (define (site-line-problem path site problem)
    (string-append path ":" (number->string (cr:site-line site)) ":"
                   (number->string (cr:site-col site)) ": " problem
                   " (the site of " (cr:site-name site) ")"))

  ;; The declarations of a file that carry a label or a type text and are no
  ;; field: only a field sets either (§6.2, G5).
  (define (label-problems path decls)
    (map (lambda (decl)
           (string-append path ": " (cr:declaration-name decl)
                          ": only a field has a label or a type text"))
         (filter (lambda (decl)
                   (and (not (cr:dk_field? (cr:declaration-kind decl)))
                        (or (some? (cr:declaration-label decl))
                            (some? (cr:declaration-type_text decl)))))
                 decls)))

  ;; Where an occurrence stands, as line:column, and the name it spells.
  (define (occurrence-words occurred)
    (string-append (number->string (cr:variable_occurrence-line occurred)) ":"
                   (number->string (cr:variable_occurrence-col occurred))
                   " (the variable " (cr:variable_occurrence-name occurred) ")"))

  ;; The occurrences of a file that do not stand on a variable token of their own
  ;; name. The markup looks an occurrence's token up by its position (§4.4), so
  ;; one off its token would draw nothing and a page would lose a name.
  (define (occurrence-token-problems path table occurrences)
    (let loop ([rest occurrences] [bad '()])
      (cond
        [(null? rest) (reverse bad)]
        [else
         (let* ([occurred (car rest)]
                [tok (hashtable-lookup
                      table (position-key (cr:variable_occurrence-line occurred)
                                          (cr:variable_occurrence-col occurred)))])
           (loop (cdr rest)
                 (if (and tok
                          (cr:variable? (cr:token-kind tok))
                          (string=? (cr:token-text tok)
                                    (cr:variable_occurrence-name occurred)))
                     bad
                     (cons (string-append path ": " (occurrence-words occurred)
                                          ": no variable token starts here")
                           bad))))])))

  ;; The occurrences of a file that spell `_`: §6.3 gives each `_` a variable of
  ;; its own, so no `_` is an occurrence and no page may carry one. The markup
  ;; would draw it, and the script would mark every `_` of the clause as one name.
  (define (underscore-problems path occurrences)
    (map (lambda (occurred)
           (string-append path ": " (occurrence-words occurred) ": `_` is no run"))
         (filter (lambda (occurred)
                   (string=? (cr:variable_occurrence-name occurred) "_"))
                 occurrences)))

  ;; The occurrences of a file that a later one puts behind: the order the
  ;; markup's cursor and the script both read them in (§4.4, §9).
  (define (occurrence-order-problems path occurrences)
    (let loop ([rest occurrences] [before #f] [bad '()])
      (cond
        [(null? rest) (reverse bad)]
        [else
         (let ([occurred (car rest)])
           (loop (cdr rest) occurred
                 (if (and before (occurrence-before? occurred before))
                     (cons (string-append path ": " (occurrence-words occurred)
                                          " comes after " (occurrence-words before)
                                          ", out of order")
                           bad)
                     bad)))])))

  ;; Is a before b in reading order?
  (define (occurrence-before? a b)
    (or (< (cr:variable_occurrence-line a) (cr:variable_occurrence-line b))
        (and (= (cr:variable_occurrence-line a) (cr:variable_occurrence-line b))
             (< (cr:variable_occurrence-col a) (cr:variable_occurrence-col b)))))

  ;;; The clause rule, written a second time

  ;; A clause is a rule or an equation (§6.3, Note [A clause and its variables] in
  ;; (code-explorer chr-decl)). The data checks above read the walk's answer; this
  ;; copy is what the corpus pass reads it against, so a guard that goes dead or a
  ;; counter that drifts has two answers to disagree with.

  ;; The four operators a clause holds at its own top level.
  (define clause-arrows '("<=>" "==>" "\\" "->"))

  ;; Is the item the operator text?
  (define (operator-at? item text)
    (match item
      [(cr:leaf tok _) (and (cr:operator? (cr:token-kind tok))
                            (string=? (cr:token-text tok) text))]
      [(cr:group _ _ _) #f]))

  ;; Is one of the four operators an item of the sentence's own?
  (define (arrow-among? items)
    (cond
      [(null? items) #f]
      [(some? (memp (lambda (text) (operator-at? (car items) text)) clause-arrows)) #t]
      [else (arrow-among? (cdr items))]))

  ;; Is the sentence a clause? Its first item is no `:-`, and one arrow stands
  ;; among its own items.
  (define (clause-items? items)
    (and (pair? items)
         (not (operator-at? (car items) ":-"))
         (arrow-among? items)))

  ;; The variables of one sentence, as (line col name), in document order: the
  ;; second copy of the descent, a group at a time.
  (define (variable-items items)
    (cond
      [(null? items) '()]
      [else
       (let ([more (variable-items (cdr items))])
         (match (car items)
           [(cr:leaf tok _)
            (if (and (cr:variable? (cr:token-kind tok))
                     (not (string=? (cr:token-text tok) "_")))
                (cons (list (cr:token-line tok) (cr:token-col tok)
                            (cr:token-text tok))
                      more)
                more)]
           [(cr:group _ inner _) (append (variable-items inner) more)]))]))

  ;; The variables of each of a file's clauses, in file order.
  (define (file-clauses sentences)
    (map variable-items
         (filter clause-items? (map cr:sentence-items sentences))))

  ;; The numbers 1 to count, in order.
  (define (numbers-to count)
    (let loop ([n count] [done '()])
      (cond
        [(= n 0) done]
        [else (loop (- n 1) (cons n done))])))

  ;; A file's occurrences by clause: the i-th element is clause i+1's, as
  ;; (name line col).
  (define (clause-buckets occurrences count)
    (map (lambda (n)
           (map occurrence-place-view
                (filter (lambda (occurred)
                          (= n (cr:variable_occurrence-clause occurred)))
                        occurrences)))
         (numbers-to count)))

  ;; An occurrence numbered past the file's last clause: the counter drifted up,
  ;; or it counted a sentence this copy calls no clause.
  (define (clause-number-problems path occurrences count)
    (map (lambda (occurred)
           (string-append path ": " (occurrence-words occurred) ": clause "
                          (number->string (cr:variable_occurrence-clause occurred))
                          " where the file has " (number->string count) " clauses"))
         (filter (lambda (occurred)
                   (> (cr:variable_occurrence-clause occurred) count))
                 occurrences)))

  ;; A clause that holds variables while no occurrence carries its number: the
  ;; number was minted and lost.
  (define (clause-gap-problems path buckets clauses)
    (let loop ([n 1] [buckets buckets] [clauses clauses] [bad '()])
      (cond
        [(null? buckets) (reverse bad)]
        [(and (null? (car buckets)) (pair? (car clauses)))
         (loop (+ n 1) (cdr buckets) (cdr clauses)
               (cons (string-append path ": clause " (number->string n) " holds "
                                    (number->string (length (car clauses)))
                                    " variables and no occurrence carries it")
                     bad))]
        [else (loop (+ n 1) (cdr buckets) (cdr clauses) bad)])))

  ;; A clause whose occurrences are not its variables, name for name and position
  ;; for position: the number went to the wrong clause, or a sentence that is no
  ;; clause took one. The words are the two counts and the first pair they differ
  ;; on, not the lists: a file of 581 clauses would print its whole self.
  (define (clause-run-problems path buckets clauses)
    (let loop ([n 1] [buckets buckets] [clauses clauses] [bad '()])
      (cond
        [(null? buckets) (reverse bad)]
        [(equal? (car buckets) (car clauses))
         (loop (+ n 1) (cdr buckets) (cdr clauses) bad)]
        [else
         (loop (+ n 1) (cdr buckets) (cdr clauses)
               (cons (string-append path ": clause " (number->string n) " holds "
                                    (number->string (length (car clauses)))
                                    " variables and "
                                    (number->string (length (car buckets)))
                                    " occurrences; first difference, occurrences"
                                    " first: "
                                    (format "~s" (first-difference (car buckets)
                                                                   (car clauses))))
                     bad))])))

  ;; The first pair two such lists differ on, as (found expected), with '() for
  ;; the side that ran out first.
  (define (first-difference found expected)
    (cond
      [(null? found) (list '() expected)]
      [(null? expected) (list found '())]
      [(equal? (car found) (car expected))
       (first-difference (cdr found) (cdr expected))]
      [else (list (car found) (car expected))]))

  ;; The `:- module(...)` sentence of a file as the two points its words cover —
  ;; its first token's start and one past its last token's end — or '() for a file
  ;; with none. An export list's entry stands inside it and links to one of the
  ;; file's declarations, so it satisfies `body-site?` without being a body name
  ;; (§6.2, Note [A body's names] in (code-explorer chr-decl)).
  (define (header-span sentences)
    (let loop ([rest sentences])
      (cond
        [(null? rest) '()]
        [(header-sentence? (cr:sentence-items (car rest)))
         (let* ([items (cr:sentence-items (car rest))]
                [first (edge-token (car items) #t)]
                [last (edge-token (last-of items) #f)])
           (pair (list (cr:token-line first) (cr:token-col first))
                 (list (cr:token-line last)
                       (+ (cr:token-col last)
                          (string-length (cr:token-text last))))))]
        [else (loop (cdr rest))])))

  ;; Is this sentence the header? `module` is an atom that makes a directive by
  ;; standing after a `:-` (§6.2).
  (define (header-sentence? items)
    (match items
      [(cons first (cons second _))
       (and (operator-at? first ":-")
            (match second
              [(cr:leaf tok quoted)
               (and (not quoted) (cr:atom? (cr:token-kind tok))
                    (string=? (cr:token-text tok) "module"))]
              [(cr:group _ _ _) #f]))]
      [else #f]))

  ;; The token an item starts with, or the one it ends with.
  (define (edge-token item first?)
    (match item
      [(cr:leaf tok _) tok]
      [(cr:group open _ close) (if first? open close)]))

  ;; The last item of a list of them, which is not empty.
  (define (last-of items)
    (if (null? (cdr items)) (car items) (last-of (cdr items))))

  ;; Does this site stand inside the span? A site at the span's end does not.
  (define (inside-span? site span)
    (cond
      [(null? span) #f]
      [else
       (let ([point (list (cr:site-line site) (cr:site-col site))])
         (and (not (point-before? point (fst span)))
              (point-before? point (snd span))))]))

  ;; Is point a before point b, in (line, col) order?
  (define (point-before? a b)
    (or (< (car a) (car b))
        (and (= (car a) (car b)) (< (cadr a) (cadr b)))))

  ;; What one tracked file gave the pass: whether the read or the walk raised,
  ;; the counts it added, and everything it broke (D41: a raise is a value with
  ;; the path in it, not the end of the pass). The clause walk's failures are
  ;; lists of their own, so each check below names the one it is about.
  (define-record-type file-result
    (fields crashed? declarations anchors sites uses bodies unplaced problems
            labels body-tokens body-spellings body-targets
            order occurrences occurrence-tokens underscores
            occurrence-order clause-numbers clause-gaps clause-runs)
    (sealed #t))

  (define (corpus-file path)
    (guard (c [else (make-file-result
                     #t 0 0 0 0 0 0
                     (list (string-append path ": raised")) '() '() '() '() '()
                     0 '() '() '() '() '() '())])
      (let ([text (read-file->string path)])
        (let ([result (read-chr text)])
          (match result
            [(cr:read_failed err)
             (make-file-result #f 0 0 0 0 0 0 '() '() '() '() '() '()
                               0 '() '() '() '() '() '())]
            [(cr:read_ok tokens sentences)
             (let* ([info (chr-info text result path)]
                    [decls (cr:chr_info-declarations info)]
                    [sites (cr:chr_info-sites info)]
                    [table (position-table tokens)]
                    [anchors (declaration-anchors decls)]
                    [uses (filter cr:use_site? (map cr:site-kind sites))]
                    [header (header-span sentences)]
                    [bodies (filter (lambda (site)
                                      (and (body-site? site)
                                           (not (inside-span? site header))))
                                    sites)]
                    [unplaced (filter cr:unplaced_site? (map cr:site-kind sites))]
                    [occurrences (cr:chr_info-variables info)]
                    [clauses (file-clauses sentences)])
               (make-file-result
                #f
                (length decls) (length anchors) (length sites)
                (length uses) (length bodies) (length unplaced)
                (append
                 (map (lambda (anchor) (string-append path ": duplicate " anchor))
                      (duplicate-anchors anchors))
                 (bad-anchors path decls)
                 (site-problems path text table info)
                 (site-field-problems path sites (cr:chr_info-imports info))
                 (site-token-problems path table sites))
                (label-problems path decls)
                (body-token-problems path table sites)
                (body-spelling-problems path table sites)
                (body-target-problems path decls sites)
                (site-order-problems path sites)
                (length occurrences)
                (occurrence-token-problems path table occurrences)
                (underscore-problems path occurrences)
                (occurrence-order-problems path occurrences)
                (clause-number-problems path occurrences (length clauses))
                (clause-gap-problems path (clause-buckets occurrences (length clauses))
                                     clauses)
                (clause-run-problems path (clause-buckets occurrences (length clauses))
                                     clauses)))])))))

  ;; Where the pass is: the counts it printed, and what it found.
  (define corpus-files (filter chr-path? (tracked-paths!)))

  (define raises '())

  (define problems '())

  (define corpus-declarations 0)

  (define corpus-anchors 0)

  (define corpus-sites 0)

  (define corpus-uses 0)

  (define corpus-bodies 0)

  (define corpus-unplaced 0)

  (define corpus-occurrences 0)

  (define corpus-occurrence-tokens '())

  (define corpus-underscores '())

  (define corpus-occurrence-order '())

  (define corpus-clause-numbers '())

  (define corpus-clause-gaps '())

  (define corpus-clause-runs '())

  (define corpus-labels '())

  (define corpus-body-tokens '())

  (define corpus-body-spellings '())

  (define corpus-body-targets '())

  (define corpus-order '())

  ;; The pass over every tracked .chr file, run here and nowhere else. It is
  ;; a definition and not a bare expression: a let body defines before it
  ;; checks, so everything the checks read has to be defined first.
  (define corpus-count
    (begin
      (for-each
       (lambda (path)
         (let ([file (corpus-file path)])
           (set! corpus-declarations
                 (+ corpus-declarations (file-result-declarations file)))
           (set! corpus-anchors (+ corpus-anchors (file-result-anchors file)))
           (set! corpus-sites (+ corpus-sites (file-result-sites file)))
           (set! corpus-uses (+ corpus-uses (file-result-uses file)))
           (set! corpus-bodies (+ corpus-bodies (file-result-bodies file)))
           (set! corpus-unplaced (+ corpus-unplaced (file-result-unplaced file)))
           (set! corpus-occurrences
                 (+ corpus-occurrences (file-result-occurrences file)))
           (set! corpus-occurrence-tokens
                 (append (file-result-occurrence-tokens file)
                         corpus-occurrence-tokens))
           (set! corpus-underscores
                 (append (file-result-underscores file) corpus-underscores))
           (set! corpus-occurrence-order
                 (append (file-result-occurrence-order file) corpus-occurrence-order))
           (set! corpus-clause-numbers
                 (append (file-result-clause-numbers file) corpus-clause-numbers))
           (set! corpus-clause-gaps
                 (append (file-result-clause-gaps file) corpus-clause-gaps))
           (set! corpus-clause-runs
                 (append (file-result-clause-runs file) corpus-clause-runs))
           (when (file-result-crashed? file) (set! raises (cons path raises)))
           (set! corpus-labels (append (file-result-labels file) corpus-labels))
           (set! corpus-body-tokens
                 (append (file-result-body-tokens file) corpus-body-tokens))
           (set! corpus-body-spellings
                 (append (file-result-body-spellings file) corpus-body-spellings))
           (set! corpus-body-targets
                 (append (file-result-body-targets file) corpus-body-targets))
           (set! corpus-order (append (file-result-order file) corpus-order))
           (unless (null? (file-result-problems file))
             (set! problems (append (file-result-problems file) problems)))))
       corpus-files)
      (length corpus-files)))

  ;;; The rows of §6.2's table, as data

  (check-equal! "chr-decl: the module is the directive's name"
                '("ir") (list (module-of rows-text)))

  (check-equal! "chr-decl: every row of §6.2's table, in file order"
                (list
                 (list cr:dk_type "color" "def:color" 2 #f #f 0 #t)
                 (list cr:dk_constructor "red" "def:red" 2 "color" #f 0 #t)
                 (list cr:dk_constructor "green" "def:green" 2 "color" #f 0 #t)
                 (list cr:dk_constructor "blue" "def:blue" 2 "color" #f 0 #t)
                 (list cr:dk_type "pos" "def:pos" 3 #f #f 0 #t)
                 (list cr:dk_constructor "pt" "def:pt" 3 "pos" #f 2 #t)
                 (list cr:dk_field "pt-1" "def:pt-1" 3 "pos" "pt" 0 #t)
                 (list cr:dk_field "pt-2" "def:pt-2" 3 "pos" "pt" 0 #t)
                 (list cr:dk_type "fn" "def:fn" 4 #f #f 0 #t)
                 (list cr:dk_constructor "fn" "def:fn:2" 4 "fn" #f 1 #t)
                 (list cr:dk_field "fn-cb" "def:fn-cb" 4 "fn" "fn" 0 #t)
                 (list cr:dk_type "format" "def:format" 5 #f #f 0 #t)
                 (list cr:dk_constructor "vhc-core" "def:vhc-core" 5 "format" #f 1 #t)
                 (list cr:dk_field "vhc-core-version" "def:vhc-core-version" 5
                       "format" "vhc-core" 0 #t)
                 (list cr:dk_type "opaque" "def:opaque" 6 #f #f 0 #t)
                 (list cr:dk_type "boxed" "def:boxed" 7 #f #f 0 #t)
                 (list cr:dk_constructor "boxed" "def:boxed:2" 7 "boxed" #f 1 #t)
                 (list cr:dk_field "boxed-t" "def:boxed-t" 7 "boxed" "boxed" 0 #t)
                 (list cr:dk_constraint "c" "def:c/1" 8 #f #f 1 #t)
                 (list cr:dk_constraint "note" "def:note/2" 9 #f #f 2 #t)
                 (list cr:dk_function "size" "def:size/1" 10 #f #f 1 #t)
                 (list cr:dk_function "shade" "def:shade/1" 10 #f #f 1 #t))
                (views-of rows-text))

  ;; A quoted atom names its name without the quotes (§6.2): `'vhc-core'` is
  ;; `vhc-core`, in the declaration and in the anchor.
  (check-equal! "chr-decl: a quoted atom's name has no quotes"
                '("vhc-core" "def:vhc-core")
                (list "vhc-core" (anchor-named rows-text cr:dk_constructor
                                                "vhc-core")))

  ;; A type, a constructor and a field of one name get three anchors and no
  ;; collision (D32's `:2`): the three `fn` rows of rows-text.
  (check-equal! "chr-decl: a type, a constructor and a field of one name"
                (list "def:fn" "def:fn:2" "def:fn-cb")
                (list (anchor-named rows-text cr:dk_type "fn")
                      (anchor-named rows-text cr:dk_constructor "fn")
                      (anchor-named rows-text cr:dk_field "fn-cb")))

  ;;; The positional field (Note [Unlabelled fields], G14)


  ;; The two positional fields have no token of their own: their anchors
  ;; stand on the constructor's token, and their sites come after the
  ;; constructor's own — the order the markup's cursor needs (§4.4).
  (check-equal! "chr-decl: a positional field's anchor is on the constructor's token"
                (list (list 1 13) (list 1 22) (list 1 22) (list 1 22))
                (map decl-position (decls-of positional-text)))
  (check-equal! "chr-decl: the constructor's site comes before its fields'"
                (list (list cr:def_site 1 13 "pos" 0 (some cr:dk_type) "def:pos")
                      (list cr:def_site 1 22 "pt" 2 (some cr:dk_constructor) "def:pt")
                      (list cr:def_site 1 22 "pt-1" 0 (some cr:dk_field) "def:pt-1")
                      (list cr:def_site 1 22 "pt-2" 0 (some cr:dk_field) "def:pt-2"))
                (sites-of positional-text))
  ;; G14: a positional field mints `C-i` and no `C-with-i` — only the
  ;; accessor is generated (checker/schema.sls's Note [Generated names]).
  (check-equal! "chr-decl: a positional field mints C-i and no C-with-i"
                (list "pos" "pt" "pt-1" "pt-2")
                (map (lambda (d) (cr:declaration-name d)) (decls-of positional-text)))

  ;;; What is a type-name site and what is not (Note [What is no site])

  (check-equal! "chr-decl: no site on fun, end or a built-in type"
                '()
                (filter (lambda (s) (eq? (car s) cr:use_site)) (sites-of fn-text)))
  (check-equal! "chr-decl: a type name inside a function type is a site"
                (list (list cr:use_site 2 33 "color" 0 (some cr:dk_type) "def:color"))
                (filter (lambda (s) (eq? (car s) cr:use_site))
                        (sites-of fn-type-text)))

  (check-equal! "chr-decl: a constraint's type name links, its built-in does not"
                (list (list cr:use_site 2 24 "color" 0 (some cr:dk_type) "def:color"))
                (filter (lambda (s) (eq? (car s) cr:use_site))
                        (sites-of note-text)))

  (check-equal! "chr-decl: a function's signature resolves through list"
                (list (list cr:use_site 2 24 "color" 0 (some cr:dk_type) "def:color"))
                (filter (lambda (s) (eq? (car s) cr:use_site))
                        (sites-of function-text)))

  ;; A type name nothing in the file declares is held as an unplaced site,
  ;; not dropped: T04 turns it into a link or a mark in one place (§6.2,
  ;; §6.3). `use_module` is what would place it.
  (check-equal! "chr-decl: a type nothing declares stays unplaced"
                (list (list cr:unplaced_site 1 27 "number" 0 (some cr:dk_type) #f))
                (filter (lambda (s) (eq? (car s) cr:unplaced_site))
                        (sites-of ":- chr_type n ---> n(x :: number).\n")))

  ;;; The sites a `use_module` makes (Note [What a `use_module` gives a page])

  ;; The directive itself declares nothing: one site for the module's name, and
  ;; no file yet — §6.3's lookup is what fills `path`, and a one-file walk asks
  ;; no other file.
  (check-equal! "chr-decl: use_module(M) is one module site and no declaration"
                (list '() (list (list cr:module_site "base" 0 #f #f))
                      (map cr:site-path
                           (cr:chr_info-sites (info-of ":- use_module(base).\n")))
                      (map cr:site-guess
                           (cr:chr_info-sites (info-of ":- use_module(base).\n"))))
                (list (decls-of ":- use_module(base).\n")
                      (import-sites-of ":- use_module(base).\n")
                      (list #f) (list #f)))

  ;; `use_module(M)` and `use_module(M, [])` differ, and the import is where
  ;; that is written: no site says which one it was.
  (check-equal! "chr-decl: an import records whether it carries a list"
                (list (list (list "base" #f '()))
                      (list (list "base" #t '())))
                (list (imports-of ":- use_module(base).\n")
                      (imports-of ":- use_module(base, []).\n")))

  ;; One list, three shapes: the module's name first, then the entries in list
  ;; order, which is (line, col) order too (import-text, defined above).
  (check-equal! "chr-decl: an import list gives its module, its entries and their order"
                (list (list "core" #t (list (list cr:dk_type "t" 0)
                                            (list cr:dk_constraint "c" 1)
                                            (list cr:dk_function "f" 1))))
                (imports-of import-text))

  (check-equal! "chr-decl: the module's site comes before its entries'"
                (list (list cr:module_site "core" 0 #f #f)
                      (list cr:unplaced_site "t" 0 #f #f)
                      (list cr:unplaced_site "c" 1 #f #f)
                      (list cr:unplaced_site "f" 1 #f #f))
                (map site-summary-view (cr:chr_info-sites (info-of import-text))))

  (check-equal! "chr-decl: every entry's position is one of the file's sites"
                '()
                (entry-position-problems import-text))

  ;; A library is external (§6.2): the import says so and no site is minted,
  ;; since no page of the run is the library's.
  (check-equal! "chr-decl: a library import is recorded and gives no site"
                (list (list (list "library(lists)" #f '())) '())
                (list (imports-of ":- use_module(library(lists)).\n")
                      (map site-summary-view
                           (cr:chr_info-sites
                            (info-of ":- use_module(library(lists)).\n")))))

  ;; An entry names the other module's declaration and not this file's: a type
  ;; of the same name here does not claim its site (Note [What a `use_module`
  ;; gives a page]).
  (check-equal! "chr-decl: an entry of a type this file declares stays unplaced"
                (list (list cr:unplaced_site "thing" 0 #f #f))
                (map site-summary-view
                     (filter (lambda (s)
                               (and (cr:unplaced_site? (cr:site-kind s))
                                    (string=? "thing" (cr:site-name s))))
                             (cr:chr_info-sites
                              (info-of (string-append
                                        ":- use_module(mod, [type(thing/0)]).\n"
                                        ":- opaque_type thing.\n"))))))

  ;;; The repeat rule (D32's `:2`, `:3`)

  (check-equal! "chr-decl: a type and a constructor of one name get :2"
                (list "def:top" "def:top:2" "def:top-bndr" "def:top-rhs")
                (remq #f (anchors-of top-text)))

  (check-equal! "chr-decl: three declarations of one anchor base get :3"
                (list "def:x" "def:a" "def:x:2" "def:a:2" "def:x:3" "def:a:3")
                (remq #f (anchors-of thrice-text)))

  ;; The encoder pins D32's %HH from this side too: the string
  ;; scheme-resolve's own anchor test expects for a name with a colon, and
  ;; the `%` D32 encodes so that the map stays injective.
  (check-equal! "chr-decl: a name's colon is encoded"
                '("a:b" "def:a%3Ab")
                (let ([con (car (constructors-of ":- chr_type x ---> 'a:b'.\n"))])
                  (list (cr:declaration-name con) (cr:declaration-anchor con))))
  (check-equal! "chr-decl: a name's % is encoded too"
                "def:a%25b"
                (cr:declaration-anchor
                 (car (constructors-of ":- chr_type x ---> 'a%b'.\n"))))

  ;;; The export list (§6.2's first row, D32's `exp:`)

  (check-equal! "chr-decl: a name the export list holds alone is dk_export"
                (list (list cr:dk_export "loc" "exp:loc" 1 #f #f 0 #t)
                      (list cr:dk_export "p" "exp:p/1" 1 #f #f 1 #t))
                (views-of export-only-text))
  ;; Its anchor is written on the entry's own name token: `loc` at column 20
  ;; and `p` at column 28 of the header's line.
  (check-equal! "chr-decl: an exp: anchor stands on the entry's token"
                (list (list cr:def_site 1 20 "loc" 0 (some cr:dk_export) "exp:loc")
                      (list cr:def_site 1 28 "p" 1 (some cr:dk_export) "exp:p/1"))
                (sites-of export-only-text))

  ;; A name the export list holds twice and the file does not declare gets
  ;; the export list's own `:2`, as the Scheme resolver numbers its `exp:`s.
  (check-equal! "chr-decl: a repeated export name gets :2"
                (list "exp:g/1" "exp:g/1:2")
                (map (lambda (d) (cr:declaration-anchor d))
                     (decls-of ":- module(m, [g/1, g/1]).\n")))

  ;;; The export mark (§6.2, G7)

  (check-equal! "chr-decl: the mark a type(T/N) entry gives its constructors"
                (list cr:dk_type cr:dk_constructor cr:dk_constructor cr:dk_field
                      cr:dk_constraint cr:dk_function)
                (filter (lambda (k) k)
                        (map (lambda (d) (if (cr:declaration-exported d)
                                             (cr:declaration-kind d) #f))
                             (decls-of marks-text))))
  (check-equal! "chr-decl: the mark of each row, by name"
                (list #t #t #t #t #f #f #t #f #t #f #f)
                (map (lambda (d) (cr:declaration-exported d)) (decls-of marks-text)))

  ;; A `c/N` entry names a function when the file declares no constraint of that
  ;; name (§6.3), and the mark follows the same lookup as the link: one rule for
  ;; both, so a page cannot link an entry to a name it does not mark (§4.4).
  (check-equal! "chr-decl: a c/N entry marks the function it links to"
                (list #t)
                (map (lambda (d) (cr:declaration-exported d))
                     (decls-of (string-append ":- module(m, [shade/1]).\n"
                                              ":- function shade/1.\n"))))

  ;; A field's owner is its constructor's name, and two types may declare one
  ;; constructor name: the mark has to come from the type the field belongs to
  ;; (§6.2's `type(T/N)` entry), not from the first constructor of that name.
  (check-equal! "chr-decl: a field's mark is its own type's, not its owner's name"
                (list #t #t #t #f #f #f)
                (map (lambda (d) (cr:declaration-exported d))
                     (decls-of same-owner-text)))

  ;; A file with no export list exports everything it declares — the rule
  ;; G7 gives a `.chr` with no header, and YCHR's own reading of
  ;; `:- module(m).`.
  (check-equal! "chr-decl: a module with no export list exports everything"
                (list #t #t)
                (map (lambda (d) (cr:declaration-exported d))
                     (decls-of ":- module(m).\n:- chr_type t ---> a.\n")))

  ;;; What declares nothing

  (check-equal! "chr-decl: an equation and an unnamed rule declare nothing"
                '()
                (views-of nothing-text))

  ;; A `use_module` declares nothing either, and is no name site of its own but
  ;; the two its sentences make: the module's name and each entry (§6.2, Note
  ;; [What a use_module gives a page]). An `inline` and an unnamed rule make
  ;; none, and neither does an equation's result; its head does, and §6.3 asks it
  ;; a constraint and then a function (Note [A body's names] in (code-explorer
  ;; chr-decl)). `f` and `size` are declared nowhere in this text.
  (check-equal! "chr-decl: a use_module's sites, and the heads of the equations below"
                (list (list cr:module_site 2 15 "scheme" 0 #f #f)
                      (list cr:module_site 3 15 "core" 0 #f #f)
                      (list cr:unplaced_site 3 27 "loc" 0 (some cr:dk_type) #f)
                      (list cr:unplaced_site 5 1 "f" 1 (some cr:dk_constraint) #f)
                      (list cr:unplaced_site 6 1 "f" 1 (some cr:dk_constraint) #f)
                      (list cr:unplaced_site 8 1 "size" 1 (some cr:dk_constraint)
                            #f))
                (sites-of nothing-text))

  (check-equal! "chr-decl: a rule is a declaration with no anchor"
                (list (list cr:dk_rule "paint" #f 2 #f #f 0 #f))
                (views-of rule-text))
  (check-equal! "chr-decl: a rule's name is a class position"
                (list (list 1 4 cr:class_directive) (list 2 1 cr:class_rule))
                (classes-of rule-text))
  (check-equal! "chr-decl: a quoted rule name has no quotes"
                '("a b")
                (list (cr:declaration-name (car (decls-of quoted-rule-text)))))

  ;;; The Notes and the citations of them (spec §7, Note [What a `%` comment
  ;;; spells of a Note])

  ;; A `%` line holding only the words is a Note: a declaration of the file, of
  ;; its own row, anchored at its title, and a site standing for the run the
  ;; title is drawn on — the words from the `N` to the `]` on its own line.
  (check-equal! "chr-decl: a `%` line holding only the words is a Note"
                (list (list (list cr:dk_note "A title" (some "def:A%20title") 1
                                  #f #f 0 #f))
                      (list (list cr:note_site 1 1 "A title" 0
                                  (some cr:dk_note) (some "def:A%20title")))
                      (list (list 0 2 16)))
                (list (views-of "% Note [A title]\n")
                      (sites-of "% Note [A title]\n")
                      (runs-of "% Note [A title]\n")))

  ;; Two such lines are two Notes, in file order, each with its own anchor: one
  ;; block holds several Notes (§7).
  (check-equal! "chr-decl: each `%` line of a block holds its own Note"
                (list "def:One" "def:Two")
                (map cr:declaration-anchor
                     (decls-of "% Note [One]\n% Note [Two]\n")))

  ;; A title over two `%` lines is one title, and its run ends at the end of the
  ;; first line: a link holds one text (§7).
  (check-equal! "chr-decl: a title over two `%` lines joins"
                (list (list (list cr:dk_note "A title over two lines"
                                  (some "def:A%20title%20over%20two%20lines")
                                  1 #f #f 0 #f))
                      (list (list 0 2 15)))
                (list (views-of "% Note [A title\n% over two lines]\n")
                      (runs-of "% Note [A title\n% over two lines]\n")))

  ;; A `]` on a third line closes nothing (§7): the words are no Note and no
  ;; citation, and the page draws the comments plain.
  (check-equal! "chr-decl: a `]` on a third line is no Note"
                (list '() '())
                (list (views-of "% Note [A title\n% over two\n% lines]\n")
                      (sites-of "% Note [A title\n% over two\n% lines]\n")))

  ;; A `%` line with prose around the words cites a Note and defines none (§7).
  (check-equal! "chr-decl: prose around the words is a citation"
                (list '()
                      (list (list cr:citation_site 1 1 "A title" 0 #f #f))
                      (list (list 0 6 20)))
                (list (views-of "% See Note [A title] for why\n")
                      (sites-of "% See Note [A title] for why\n")
                      (runs-of "% See Note [A title] for why\n")))

  ;; A word quoted in backticks is prose about the rule, not a citation, and what
  ;; decides it is how many backticks stand before the word on its line: one
  ;; opens a code span, two close it again (§7).
  (check-equal! "chr-decl: the words in a code span are no citation"
                (list '() '())
                (list (views-of "% A `% Note [X]` is prose.\n")
                      (sites-of "% A `% Note [X]` is prose.\n")))

  ;; The words inside a string are no Note and no citation: a comment is the
  ;; only place either is written (§7).
  (check-equal! "chr-decl: the words in a string are no Note"
                (list '()
                      (list (list cr:unplaced_site 2 1 "foo" 0
                                  (some cr:dk_constraint) #f)
                            ;; `bar` is the left of an `=`, so a value (§6.3).
                            (list cr:unplaced_site 2 9 "bar" 0
                                  (some cr:dk_function) #f)))
                (list (views-of ":- module(m, []).\nfoo <=> bar = \"Note [X]\".\n")
                      (sites-of ":- module(m, []).\nfoo <=> bar = \"Note [X]\".\n")))

  ;;; The class positions (Note [A declaration is a position, too])

  ;; A directive's head is a position, whoever it is: the sixteen words, and
  ;; not a field label that shares a word with one (`module` is both in this
  ;; corpus).
  (check-equal! "chr-decl: a directive's head is a class position"
                (list (list 1 4 cr:class_directive) (list 2 4 cr:class_directive))
                (classes-of (string-append ":- module(m, []).\n"
                                           ":- use_module(scheme).\n")))
  (check-equal! "chr-decl: a field label is no class position"
                (list (list 1 4 cr:class_directive) (list 2 4 cr:class_directive))
                (filter (lambda (c) (eq? (list-ref c 2) cr:class_directive))
                        (classes-of field-label-text)))

  ;;; The clause walk (§6.3, §9): a rule is a clause, an equation is one, a
  ;;; directive is none, and a variable's occurrences are its clause's

  ;; One clause, `C` once, and the `_` in no occurrence at all.
  (check-equal! "chr-decl: a rule's variables, and `_` left out"
                '((1 . "C"))
                (occurrences-of "paint @ note(C, _) <=> true.\n"))

  ;; §6.3 names the character `_`, not the prefix: `_Foo` is a variable of the
  ;; clause like any other name.
  (check-equal! "chr-decl: `_Foo` is a variable and `_` is not"
                '((1 . "_Foo") (1 . "_Foo"))
                (occurrences-of "p @ c(_Foo) <=> _Foo = red.\n"))

  ;; A group is descended into, `[` as well as `(`.
  (check-equal! "chr-decl: a list's tail is a variable of the clause"
                '((1 . "Es"))
                (occurrences-of "p @ c([_ | Es]) <=> true.\n"))

  ;; The number counts clauses, in file order.
  (check-equal! "chr-decl: two rules, two numbers"
                '((1 . "C") (1 . "C") (2 . "X") (2 . "Y") (2 . "X") (2 . "Y"))
                (occurrences-of (string-append "paint @ note(C, _) <=> C = red.\n"
                                               "note(X, Y) <=> X = Y.\n")))

  ;; An equation is a clause, and a `when` guard is part of it.
  (check-equal! "chr-decl: an equation's variables are its own clause's"
                '((2 . "X") (2 . "X") (2 . "X"))
                (occurrences-of (string-append "size([]) -> 0.\n"
                                               "f(X) when X == 0 -> g(X).\n")))

  ;; A clause with no variable keeps its number: the second rule is clause 3, and
  ;; nothing carries 2. This is the number a file's gaps sit at (`sigs.chr` starts
  ;; at 2 for the same reason).
  (check-equal! "chr-decl: a variable-free clause keeps its number"
                '((1 . "A") (3 . "B"))
                (occurrences-of (string-append "p @ c(A) <=> true.\n"
                                               "size([]) -> 0.\n"
                                               "q @ d(B) <=> true.\n")))

  ;; A lambda is no clause of its own: its `->` is inside a rule, and `S` is the
  ;; rule's variable (§6.3's mark is per rule). A macro clause is no clause
  ;; either: `--->` is no rule's arrow, so its variables are in no group.
  (check-equal! "chr-decl: a lambda's variables are the rule's"
                '((1 . "X") (1 . "X") (1 . "S") (1 . "S"))
                (occurrences-of "p @ c(X) <=> X = fun(S) -> S end.\n"))
  (check-equal! "chr-decl: a macro clause's variables belong to no clause"
                '()
                (occurrences-of "pair(X, Y) ---> [X, Y].\n"))

  ;; A directive is no clause, and it does not shift the count. The three below
  ;; keep their arrows inside brackets, so the group guard alone keeps them out;
  ;; the unbracketed shape is the one that needs the `:-` test, and it is the
  ;; check after this one.
  (check-equal! "chr-decl: a directive's variables belong to no clause"
                (list '() '((1 . "Z")))
                (let ([text (string-append ":- chr_constraint c(X).\n"
                                           ":- function (f(Y) -> int).\n"
                                           ":- chr_type t ---> n(A).\n"
                                           "p @ c(Z) <=> true.\n")])
                  (list (occurrences-of (string-append ":- chr_constraint c(X).\n"
                                                       ":- function (f(Y) -> int).\n"))
                        (occurrences-of text))))

  ;; The shape only the first item's `:-` keeps out: a `:-` sentence whose word is
  ;; none of the sixteen and whose arrow stands at the top level. Count it as a
  ;; clause and the rule after it would be clause 2, and `X` a variable of a
  ;; directive.
  (check-equal! "chr-decl: any `:-` sentence is no clause, whatever its word"
                (list '() '((1 . "A")))
                (list (occurrences-of ":- unknown_word f(X) -> int.\n")
                      (occurrences-of (string-append ":- unknown_word f(X) -> int.\n"
                                                     "p @ c(A) <=> true.\n"))))

  ;; A `%` comment is one token and a string another (§6.1): neither holds a
  ;; variable, so the `C` and the `Y` in them are no occurrence.
  (check-equal! "chr-decl: a variable in a comment or a string is no run"
                '((1 . "X") (1 . "X"))
                (occurrences-of (string-append "p @ c(X) <=> X = \"C\" % C and Y\n"
                                               ".\n")))

  ;; The two numbers the markup merges an occurrence by (§4.4): the position of
  ;; the variable token itself, not of the sentence or of the name it is.
  (check-equal! "chr-decl: a run carries its name's line and column"
                (list (list 1 7 "X") (list 1 14 "X"))
                (map occurrence-place-view
                     (cr:chr_info-variables (info-of "p @ c(X) <=> X = red.\n"))))

  (let ()
    ;;; The `host:` calls of a clause (§6.3's last bullet)

    ;; The `host:` calls of a text, as (name arity): the walk's answer, in file
    ;; order.
    (define (host-calls-of text)
      (map (lambda (site)
             (list (cr:site-name site) (cr:site-arity site)))
           (filter (lambda (site) (cr:host_site? (cr:site-kind site)))
                   (cr:chr_info-sites (info-of text)))))

    ;; Only the atom `host` before a colon is a call (§6.3): `sx:loc(X)` is one of
    ;; the forms the repo does not use and this rule resolves nowhere, a quoted
    ;; `host` names a value, a `host` after another name is no call's head, and the
    ;; word in a comment or in a string is not a token of any body. The call at the
    ;; end is the only site. The module part is a lowercase atom on purpose:
    ;; `M:name` with a capital `M` is a variable to the reader, so only an atom
    ;; there puts the guard under test.
    (check-equal!
     "chr-decl: only the atom host before a colon is a host: call"
     (list (list "real" 1))
     (host-calls-of
      (string-append "% host:commented(X)\n"
                     "p @ c(X) <=> X = \"host:quoted(X)\", X = sx:loc(X),\n"
                     "    'host':f(X), sx:host(X), host:real(X).\n")))

    ;; The call stands on the procedure's name and nowhere else: `host` and its
    ;; colon are plain text, so the token after them is the whole site (the page
    ;; links that name and no more).
    (check-equal! "chr-decl: a host: site is the procedure's own token"
                  (list (list 1 19 "real" 1))
                  (map (lambda (site)
                         (list (cr:site-line site) (cr:site-col site)
                               (cr:site-name site) (cr:site-arity site)))
                       (filter (lambda (site)
                                 (cr:host_site? (cr:site-kind site)))
                               (cr:chr_info-sites
                                (info-of "p @ c(X) <=> host:real(X).\n")))))
    )

  ;;; A body's names (§6.3): a rule's head, its goals, its arguments and its
  ;;; guard's conjuncts ask the run's own rows, and the language's only when
  ;;; both miss (Note [A body's names] in (code-explorer chr-decl))

  ;; A head and a goal ask the same pair, and the file's own constraint answers
  ;; both: `note/2` links, and nothing else is a head's or a goal's site — the
  ;; rule's name, the `_` and the `C`. `red` stands right of an `=`, so it is a
  ;; value and asks the other pair.
  (check-equal! "chr-decl: a head and a goal ask a constraint, then a function"
                (list (list cr:use_site 2 9 "note" 2 (some cr:dk_constraint) #f
                            (some "def:note/2"))
                      (list cr:unplaced_site 2 28 "red" 0 (some cr:dk_function)
                            (some cr:dk_constructor) #f)
                      (list cr:unplaced_site 3 1 "p" 1 (some cr:dk_constraint)
                            (some cr:dk_function) #f)
                      (list cr:use_site 3 12 "note" 2 (some cr:dk_constraint) #f
                            (some "def:note/2")))
                (body-sites-of (string-append ":- chr_constraint note(color, string).\n"
                                              "paint @ note(C, _) <=> C = red.\n"
                                              "p(Col) <=> note(Col, \"a\").\n")))

  ;; An argument asks a function, then a constructor, and the constructor's row
  ;; is asked by name alone: the declaration has two fields and the call one
  ;; argument (§6.3).
  (check-equal! "chr-decl: an argument asks a function, then a constructor"
                (list (list cr:unplaced_site 2 1 "p" 1 (some cr:dk_constraint)
                            (some cr:dk_function) #f)
                      (list cr:use_site 2 14 "c" 1 (some cr:dk_constructor) #f
                            (some "def:c")))
                (body-sites-of (string-append ":- chr_type t ---> c(int, int).\n"
                                              "p(X) <=> X = c(1).\n")))

  ;; The two operands of an `=` are values: the right of it is a function this
  ;; file declares and a constructor of one, and neither is a head's name.
  (check-equal! "chr-decl: the right of `is` and of `=` is a value"
                (list (list cr:unplaced_site 3 1 "p" 1 (some cr:dk_constraint)
                            (some cr:dk_function) #f)
                      (list cr:use_site 3 15 "size" 1 (some cr:dk_function) #f
                            (some "def:size/1"))
                      (list cr:use_site 3 28 "red" 0 (some cr:dk_constructor) #f
                            (some "def:red")))
                (body-sites-of (string-append ":- chr_type color ---> red.\n"
                                              ":- function (size(color) -> int).\n"
                                              "p(X) <=> Y is size(X), Z = red.\n")))

  ;; The left of an `=` is an argument of it too, so the call of `pt` is a value
  ;; and not the file's second constraint: a walk that marked only the right
  ;; operand would ask `pt` for a constraint first.
  (check-equal! "chr-decl: the left of `=` is a value"
                (list (list cr:unplaced_site 2 1 "p" 1 (some cr:dk_constraint)
                            (some cr:dk_function) #f)
                      (list cr:use_site 2 10 "pt" 2 (some cr:dk_constructor) #f
                            (some "def:pt")))
                (body-sites-of (string-append ":- chr_type pair ---> pt(int, int).\n"
                                              "p(X) <=> pt(1, 2) = X.\n")))

  ;; A name with no group after it has no arguments: `letters()` is `letters/0`.
  (check-equal! "chr-decl: `f()` is `f` with no arguments"
                (list (list cr:unplaced_site 2 1 "p" 1 (some cr:dk_constraint)
                            (some cr:dk_function) #f)
                      (list cr:use_site 2 15 "letters" 0 (some cr:dk_function) #f
                            (some "def:letters/0")))
                (body-sites-of (string-append ":- function (letters() -> string).\n"
                                              "p(X) <=> Y is letters().\n")))

  ;; A goal may be a bare atom: the walk reads a name and the group after it, and
  ;; no group is arity 0.
  (check-equal! "chr-decl: an atom alone is looked up the same way"
                (list (list cr:unplaced_site 2 1 "p" 0 (some cr:dk_constraint)
                            (some cr:dk_function) #f)
                      (list cr:unplaced_site 2 7 "any_local" 0
                            (some cr:dk_constraint) (some cr:dk_function) #f))
                (body-sites-of (string-append ":- chr_constraint any_local(bool).\n"
                                              "p <=> any_local.\n")))

  ;; A lambda is no call of `fun`, and its body is a body: `maplist` is an
  ;; argument and a value, `close_scheme` is the term the lambda means and a
  ;; goal, and `fun`, `end`, `T` and `Xs` are no name of a body's (§6.3).
  (check-equal! "chr-decl: a lambda is no call of `fun`, and its body is a body"
                (list (list cr:unplaced_site 1 1 "p" 1 (some cr:dk_constraint)
                            (some cr:dk_function) #f)
                      (list cr:unplaced_site 1 15 "maplist" 2
                            (some cr:dk_function) (some cr:dk_constructor) #f)
                      (list cr:unplaced_site 1 33 "close_scheme" 1
                            (some cr:dk_constraint) (some cr:dk_function) #f))
                (body-sites-of
                 (string-append "p(X) <=> Y is maplist(fun(T) -> close_scheme(T)"
                                " end, Xs).\n")))

  ;; An equation's `->` ends no walk: what follows the arrow is the term the
  ;; equation means, so `c(1)` is a value and links to the constructor.
  (check-equal! "chr-decl: an equation's result is a term, and a value"
                (list (list cr:unplaced_site 2 1 "size" 1 (some cr:dk_constraint)
                            (some cr:dk_function) #f)
                      (list cr:use_site 2 13 "c" 1 (some cr:dk_constructor) #f
                            (some "def:c")))
                (body-sites-of (string-append ":- chr_type t ---> c(int).\n"
                                              "size([]) -> c(1).\n")))

  ;; `M:name(...)` is a form §6.3 resolves nowhere and `host:f(...)` is a Scheme
  ;; call: neither name is a body site, and the `host:` name has the one site of
  ;; its own. The whole of `M:g(1)` is descended into and mints nothing.
  (check-equal! "chr-decl: `M:name(...)` and `host:f(...)` are no body site"
                (list (list (list cr:unplaced_site 2 1 "p" 1
                                  (some cr:dk_constraint) (some cr:dk_function) #f))
                      (list (list cr:host_site 2 27 "h" 1 #f #f #f)))
                (let ([text (string-append ":- chr_type t ---> c(int).\n"
                                           "p(X) <=> X = M:g(1), host:h(X).\n")])
                  (list (body-sites-of text) (host-sites-of text))))

  ;; `fun f/1` is one of §6.3's forms this repo does not use, and `get_field`,
  ;; `set_field` and `new_record` are reserved names: neither half of the form
  ;; nor a reserved name is a body site. The form is accepted however its arity
  ;; is spelled, and `'fun'` is the same atom.
  (check-equal!
   "chr-decl: `fun f/1`, `get_field`, `set_field` and `new_record` are no body site"
   (list (list (list cr:unplaced_site 1 1 "p" 0 (some cr:dk_constraint)
                     (some cr:dk_function) #f))
         (list (list cr:unplaced_site 1 1 "q" 0 (some cr:dk_constraint)
                     (some cr:dk_function) #f)))
   (list (body-sites-of "p <=> fun f/1, F = fun g/1.5, G = fun h/A, 'fun' i/2.\n")
         (body-sites-of "q <=> get_field(1), set_field(2), new_record(3).\n")))

  ;; The order, which no page in this repo would show: the file's own function
  ;; answers before the prelude has a say. `length` is a prelude name, and §6.3
  ;; asks the run's rows first — the answer is the function, so the site's row is
  ;; the one that landed and not the one it asked.
  (check-equal!
   "chr-decl: the file's own function answers before the prelude"
   (list (list cr:unplaced_site 2 1 "p" 1 (some cr:dk_constraint)
               (some cr:dk_function) #f)
         (list cr:use_site 2 10 "length" 1 (some cr:dk_function) #f
               (some "def:length/1")))
   (body-sites-of (string-append ":- function (length(list(any)) -> int).\n"
                                 "p(X) <=> length(X).\n")))

  ;; The rule's name stands before its `@`, and it is no name of a body's.
  (check-equal! "chr-decl: the rule name is no site"
                (list (list cr:use_site 2 9 "note" 2 (some cr:dk_constraint) #f
                            (some "def:note/2")))
                (body-sites-of (string-append ":- chr_constraint note(color, string).\n"
                                              "paint @ note(C, _) <=> true.\n")))

  ;; Two reserved names and a keyword mint nothing: `true` and `false` are the
  ;; language's, and `fun` is a word of its dialect.
  (check-equal!
   "chr-decl: `true`, a keyword and a reserved name are no site"
   (list (list cr:use_site 2 5 "note" 2 (some cr:dk_constraint) #f
               (some "def:note/2")))
   (body-sites-of (string-append ":- chr_constraint note(any, any).\n"
                                 "p @ note(C,_) <=> true, false, fun.\n")))

  ;; A quoted atom is a name whatever it spells: YCHR drops the quotes, so
  ;; `'note'(X)` is a term named `note` and links like `note(X)`. The keyword and
  ;; reserved tests read the quotes, so a quoted `'true'` is a name too (§6.1).
  (check-equal! "chr-decl: a quoted atom in a head or a goal is a name"
                (list (list cr:use_site 2 1 "note" 1 (some cr:dk_constraint) #f
                            (some "def:note/1"))
                      (list cr:unplaced_site 2 15 "true" 1
                            (some cr:dk_constraint) (some cr:dk_function) #f))
                (body-sites-of (string-append ":- chr_constraint note(any).\n"
                                              "'note'(X) <=> 'true'(Y).\n")))

  ;; The same in a value position: `'fun'` is a keyword's spelling and no
  ;; keyword, so `X = 'fun'(1)` names `fun` with one argument.
  (check-equal! "chr-decl: a quoted atom in a value position is a name"
                (list (list cr:unplaced_site 1 1 "p" 1 (some cr:dk_constraint)
                            (some cr:dk_function) #f)
                      (list cr:unplaced_site 1 14 "fun" 1 (some cr:dk_function)
                            (some cr:dk_constructor) #f))
                (body-sites-of (string-append "p(X) <=> X = 'fun'(1).\n")))

  ;; A name nothing answers stays unplaced, with the two rows it asks: the page
  ;; and the report read that record (§4.7).
  (check-equal! "chr-decl: a body name nothing answers keeps the row it asks"
                (list (list cr:use_site 2 1 "p" 1 (some cr:dk_constraint) #f
                            (some "def:p/1"))
                      (list cr:unplaced_site 2 10 "q" 1 (some cr:dk_constraint)
                            (some cr:dk_function) #f))
                (body-sites-of (string-append ":- chr_constraint p(any).\n"
                                              "p(X) <=> q(X).\n")))

  ;; A head's `\` and a guard between the two `|`-less halves: `close_results`
  ;; and `open_res` are the file's constraints, the guard's `ok` is its
  ;; function, and the right of the guard's `=` is a value (§6.3). None of the
  ;; operators is a name.
  (check-equal! "chr-decl: a head's `\\` and a guard, and the right of its `=`"
                (list (list cr:use_site 3 14 "close_results" 0
                            (some cr:dk_constraint) #f (some "def:close_results/0"))
                      (list cr:use_site 3 30 "open_res" 1 (some cr:dk_constraint) #f
                            (some "def:open_res/1"))
                      (list cr:use_site 3 46 "ok" 1 (some cr:dk_function) #f
                            (some "def:ok/1"))
                      (list cr:use_site 3 58 "one" 1 (some cr:dk_constructor) #f
                            (some "def:one")))
                (body-sites-of
                 (string-append ":- chr_constraint close_results, open_res(any).\n"
                                ":- function (ok(int) -> bool).\n"
                                "close_open @ close_results \\ open_res(R) <=>"
                                " ok(R) | R = one(1).\n"
                                ":- chr_type t ---> one(int).\n")))

  ;; A list's tail: `[E | Es]` spells two variables and one operator, and no
  ;; name, so the clause's three goals are its only sites (§6.3).
  (check-equal! "chr-decl: a list's tail `[E | Es]` mints nothing"
                (list (list cr:unplaced_site 4 1 "p" 0 (some cr:dk_constraint)
                            (some cr:dk_function) #f)
                      (list cr:use_site 4 7 "push_refined" 1
                            (some cr:dk_constraint) #f
                            (some "def:push_refined/1"))
                      (list cr:use_site 4 24 "infer_seq" 2 (some cr:dk_function)
                            #f (some "def:infer_seq/2"))
                      (list cr:use_site 4 48 "pop_refined" 1
                            (some cr:dk_constraint) #f
                            (some "def:pop_refined/1")))
                (body-sites-of
                 (string-append ":- chr_constraint push_refined(any),"
                                " pop_refined(any).\n"
                                ":- function (infer_seq(list(any), any) -> any).\n"
                                "\n"
                                "p <=> push_refined(H), infer_seq([E | Es], R),"
                                " pop_refined(H).\n")))

  ;; A constructor inside a head's `[...]` is a value, not a goal: the head
  ;; asks `declare_tops` for a constraint, and the item of its list asks `at`
  ;; for a function and then a constructor, which answers (§6.3).
  (check-equal!
   "chr-decl: a constructor inside a head's list is a value"
   (list (list cr:use_site 3 15 "declare_tops" 2 (some cr:dk_constraint) #f
               (some "def:declare_tops/2"))
         (list cr:use_site 3 35 "at" 2 (some cr:dk_constructor) #f
               (some "def:at")))
   (body-sites-of
    (string-append ":- chr_constraint declare_tops(any, list(any)).\n"
                   ":- chr_type t ---> at(int, int).\n"
                   "decl_record @ declare_tops(Self, [at(1, 2) | Ts]) <=> true.\n")))

  ;; The other comparison operators are goals, and their operands are
  ;; arguments of a goal: `==`, `=<` and `\=` leave both sides at the goal
  ;; pair, unlike `=` and `is` (§6.3).
  (check-equal! "chr-decl: `==`, `=<` and `\\=` leave both operands goals"
                (list (list cr:unplaced_site 1 1 "p" 0 (some cr:dk_constraint)
                            (some cr:dk_function) #f)
                      (list cr:unplaced_site 1 7 "a" 0 (some cr:dk_constraint)
                            (some cr:dk_function) #f)
                      (list cr:unplaced_site 1 12 "b" 0 (some cr:dk_constraint)
                            (some cr:dk_function) #f)
                      (list cr:unplaced_site 1 15 "c" 0 (some cr:dk_constraint)
                            (some cr:dk_function) #f)
                      (list cr:unplaced_site 1 20 "d" 0 (some cr:dk_constraint)
                            (some cr:dk_function) #f)
                      (list cr:unplaced_site 1 23 "e" 0 (some cr:dk_constraint)
                            (some cr:dk_function) #f)
                      (list cr:unplaced_site 1 28 "f" 0 (some cr:dk_constraint)
                            (some cr:dk_function) #f))
                (body-sites-of "p <=> a == b, c =< d, e \\= f.\n"))

  ;; A lambda stands anywhere a term may: at a clause's own level its body is
  ;; still a goal's run, and what follows its `end` is a goal again, which is
  ;; the position the lambda stood in (§6.3). `fun` and `end` are no names.
  (check-equal! "chr-decl: a lambda at depth 0 leaves goals either side of it"
                (list (list cr:unplaced_site 1 1 "p" 1 (some cr:dk_constraint)
                            (some cr:dk_function) #f)
                      (list cr:unplaced_site 1 20 "q" 1 (some cr:dk_constraint)
                            (some cr:dk_function) #f)
                      (list cr:unplaced_site 1 30 "r" 1 (some cr:dk_constraint)
                            (some cr:dk_function) #f))
                (body-sites-of
                 (string-append "p(X) <=> fun(T) -> q(T) end, r(Y).\n")))

  ;;; A file with no module, and one the reader gave up on (G7, D22)

  (check-equal! "chr-decl: no module directive takes the path's last component"
                '("probe")
                (list (module-of ":- chr_type t ---> a.\n")))
  (check-equal! "chr-decl: the path's .chr comes off, a bare name keeps it"
                (list "ir" "nested" "x")
                (list (cr:chr_info-module (info-at "vhc/chr/ir.chr"
                                                   ":- chr_type t ---> a.\n"))
                      (cr:chr_info-module (info-at "ir/nested"
                                                   ":- chr_type t ---> a.\n"))
                      (cr:chr_info-module (info-at "x.chr" ""))))

  ;; A file the reader could not read declares nothing and has no module:
  ;; its page is plain text, and a guessed name in its header would be a lie
  ;; (D22, G7).
  (check-equal! "chr-decl: a file the reader gave up on declares nothing"
                (list #f '() '() '() '())
                (let ([info (info-at "vhc/chr/x.chr" ":- module(x, [type(t/0)].\n")])
                  (list (cr:chr_info-module info)
                        (cr:chr_info-declarations info)
                        (cr:chr_info-sites info)
                        (cr:chr_info-positions info)
                        (cr:chr_info-variables info))))

  ;;; Two real files, by name and not by line

  (check-equal! "chr-decl: ir.chr's top is a type and a constructor"
                (list "def:top" "def:top:2" "def:top-bndr")
                (let ([decls (cr:chr_info-declarations ir-info)])
                  (list (anchor-of (decl-named decls cr:dk_type "top"))
                        (anchor-of (decl-named decls cr:dk_constructor "top"))
                        (anchor-of (decl-named decls cr:dk_field "top-bndr")))))

  (check-equal! "chr-decl: core.chr's quoted constructor and its def pair"
                (list "def:vhc-core" "def:def" "def:def:2")
                (let ([decls (cr:chr_info-declarations core-info)])
                  (list (anchor-of (decl-named decls cr:dk_constructor "vhc-core"))
                        (anchor-of (decl-named decls cr:dk_type "def"))
                        (anchor-of (decl-named decls cr:dk_constructor "def")))))

  ;;; The two things only a field carries (G5)

  (check-equal! "chr-decl: a labelled field has its label and its source type"
                (list (list (list (some "rhs") (some "int"))))
                (list (texts-named ":- chr_type t ---> c(rhs :: int).\n" "c-rhs")))

  (check-equal! "chr-decl: a positional field has no label and its whole field"
                (list (list (list none (some "int")))
                      (list (list none (some "list(shape)"))))
                (list (texts-named ":- chr_type p ---> pt(int, list(shape)).\n" "pt-1")
                      (texts-named ":- chr_type p ---> pt(int, list(shape)).\n" "pt-2")))

  ;; The slice keeps what the source has and adds nothing: the indentation of a
  ;; second line is the source's, and so is the newline.
  (check-equal! "chr-decl: a type text that crosses a line keeps the newline"
                (list (list (list (some "t")
                                  (some (string-append "list(int," "\n" "int)")))))
                (list (texts-named ":- chr_type q ---> c(t :: list(int,\nint)).\n"
                                   "c-t")))

  ;; A type, a constructor, a constraint, a function, a rule and an export
  ;; entry: none of them has a label or a type text.
  (check-equal! "chr-decl: no non-field row carries a label or a type text"
                (list (list #f #f))
                (distinct
                 (non-field-texts
                  (string-append ":- module(m, [type(zz/0)]).\n"
                                 ":- chr_type t ---> c(rhs :: int).\n"
                                 ":- chr_constraint con/1.\n"
                                 ":- function (f(x) -> int).\n"
                                 "rule @ con(X) <=> true.\n"))))

  ;;; The corpus pass (spec §12, D41): every tracked .chr file, once
  ;;; (corpus-file and corpus-count, above, since a let defines before it
  ;;; checks)

  ;; The pass's own numbers, printed like the Scheme resolver's: a check
  ;; that says how much it read cannot pass on nothing.
  (printf (string-append "chr-decl: ~a files, ~a declarations, ~a anchors,"
                         " ~a sites (~a use, ~a unplaced, ~a body),"
                         " ~a occurrences\n")
          corpus-count corpus-declarations corpus-anchors corpus-sites
          corpus-uses corpus-unplaced corpus-bodies corpus-occurrences)

  (check-equal! "chr-decl: no tracked YCHR file makes the walk raise"
                '() raises)
  (check-equal! "chr-decl: every file's anchors are distinct, and D32's scheme"
                '() problems)

  (check-equal! "chr-decl: only a field carries a label or a type text"
                '() corpus-labels)

  ;; The three invariants of a body name, over the same 52 files: it stands on a
  ;; token, that token is an atom — never a variable, which §6.3 resolves
  ;; nowhere — the atom spells the name, and a placed one links to a declaration
  ;; of the row it landed on.
  (check-equal! "chr-decl: no body site stands on a variable token"
                '() corpus-body-tokens)
  (check-equal! "chr-decl: a body site spells the atom of the token it stands on"
                '() corpus-body-spellings)
  (check-equal! "chr-decl: a placed body site's row is the row that answered"
                '() corpus-body-targets)

  ;; The order the passes that walk the sites one line at a time rely on, as
  ;; data: every file's sites in (line, col) order, the fixture tree's among
  ;; them (code-explorer chr-index's `line-and-rest` cursor).
  (check-equal! "chr-decl: every file's sites come in (line, col) order"
                '() corpus-order)

  ;; Two invariants of a single file, over the same 52: an occurrence draws
  ;; nothing unless its token is where it says, and no `_` is a name (§6.3, §4.4).
  (check-equal! (string-append "chr-decl: every variable occurrence stands on a"
                               " variable token of its name")
                '() corpus-occurrence-tokens)
  (check-equal! "chr-decl: no variable occurrence spells `_`"
                '() corpus-underscores)

  ;; The order the markup's cursor reads them in (§4.4, §9).
  (check-equal! "chr-decl: a file's variable occurrences come in (line, col) order"
                '() corpus-occurrence-order)

  ;; The walk's clause numbers against the second copy of the rule (above): no
  ;; number past the file's last clause, no clause with variables and no number,
  ;; and each clause's occurrences exactly its own variables, name for name and
  ;; position for position (§6.3, §9). Together these are the counter and the
  ;; guard, read by something that is not the counter and the guard.
  (check-equal! "chr-decl: no clause number is past a file's last clause"
                '() corpus-clause-numbers)
  (check-equal! "chr-decl: a clause with variables always has its occurrences"
                '() corpus-clause-gaps)
  (check-equal! "chr-decl: each clause's occurrences are its own variables"
                '() corpus-clause-runs)
  ;; The corpus is a floor and not an equality: a new .chr file must not turn
  ;; a green suite red.
  (check-equal! (string-append "chr-decl: the corpus is at least 41 files,"
                               " 2,400 declarations, 4,000 occurrences,"
                               " 3,000 body names")
                (list #t #t #t #t)
                (list (>= corpus-count 41) (>= corpus-declarations 2400)
                      (>= corpus-occurrences 4000) (>= corpus-bodies 3000))))
