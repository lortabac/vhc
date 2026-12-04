;;; What a comment spells of a Note (spec §7): the title `Note [Title]` names,
;;; the run of the comment's lines that title is drawn on, and the target the
;;; words after the `]` give — a library, a file name, or none.
;;;
;;; The text half of §7, and no lookup: which Note a title means is
;;; (code-explorer note-lookup)'s, which asks the run's environment, and this
;;; file sees no file, no index and no token. A language's own walk hands it a
;;; comment's text and the text of the line after it, which is how one rule
;;; serves a `#|` block, a `;;` line and a `%` line alike.
;;;
;;; See Note [A citation is a use of a Note] and Note [A Note is a declaration
;;; and no definition] in (ychr ground-types cx_scheme), which argue the rules
;;; this file reads the words of.
(library (code-explorer note-text)
  (export
    ;; The words, and the text a title may run over
    note-prefix joined-title title-run-end two-line-text trim-space trim-open
    blank-char?
    ;; The citations a comment's text holds
    comment-citations
    citation-text-title citation-text-line citation-text-from
    citation-text-to citation-text-target
    ;; What a citation names after its titles, and the parse of it
    spelled-target note_target note_target-parts note_target-file
    ;; The tail a guessed citation's tooltip ends with (§4.6)
    note-guess-tail)
  (import (chezscheme) (vhc std) (vhc match)
          (code-explorer text))

  ;;; The words

  ;; What a Note opens with, after its comment's opening mark and any spaces —
  ;; the word a comment cites one title with too (§7, §8 item 9).
  (define note-prefix "Note [")

  ;; The word that cites a list of titles (§7, §8 item 9). The two words differ
  ;; at one character, which is what the scan reads them apart by.
  (define notes-word "Notes [")

  ;; Is ch a space or a tab?
  (define (blank-char? ch)
    (or (char=? ch #\space) (char=? ch #\tab)))

  ;; Is ch one of the characters a citation's words stand apart by (§7): the
  ;; blanks, and the line end between the two lines of a window.
  (define (gap-char? ch)
    (or (blank-char? ch) (char=? ch #\newline)))

  ;; str without its leading spaces and tabs.
  (define (trim-open str)
    (let ([len (string-length str)])
      (let loop ([start 0])
        (if (and (< start len) (blank-char? (string-ref str start)))
            (loop (+ start 1))
            (substring str start len)))))

  ;; str without its leading and trailing spaces and tabs: a title's lines are
  ;; trimmed of both, and so is the first line a run ends on.
  (define (trim-space str)
    (let ([started (trim-open str)])
      (let loop ([end (string-length started)])
        (if (and (> end 0) (blank-char? (string-ref started (- end 1))))
            (loop (- end 1))
            (substring started 0 end)))))

  ;; The text a title may run over: a line, and the line after it (§7, §8 item
  ;; 7). Two lines and no further, so a `]` in a third closes no title — a
  ;; Note's in its comment, a citation's in its comment's window.
  (define (two-line-text first next)
    (if next (string-append first "\n" next) first))

  ;; The index in str of its first character at or after from that is no gap.
  (define (skip-gaps str from)
    (let ([len (string-length str)])
      (let loop ([i from])
        (if (and (< i len) (gap-char? (string-ref str i))) (loop (+ i 1)) i))))

  ;; The first index in str at or after from where needle starts, or none.
  (define (search-from needle str from)
    (let ([last (- (string-length str) (string-length needle))])
      (let loop ([i from])
        (cond
          [(> i last) none]
          [(string=? (substring str i (+ i (string-length needle))) needle) (some i)]
          [else (loop (+ i 1))]))))

  ;;; The title

  ;; The title the characters between a `Note [` and its `]` spell: each of its
  ;; lines trimmed, one space between them (§7), so `AST` and `diags` name the
  ;; one title `AST diags`.
  (define (joined-title text)
    (let loop ([rest (split-lines text)] [found '()])
      (cond
        [(null? rest) (joined-words (reverse found))]
        [else
         (let ([line (trim-space (car rest))])
           (loop (cdr rest)
                 (if (string=? line "") found (cons line found))))])))

  ;; The words as one string, one space between them.
  (define (joined-words words)
    (if (null? words)
        ""
        (let loop ([rest (cdr words)] [joined (car words)])
          (if (null? rest)
              joined
              (loop (cdr rest) (string-append joined " " (car rest)))))))

  ;; The end of the run a title is drawn on (§4.3), in the coordinates of the
  ;; line the run starts on: just past the `]` when the `]` is on that line, and
  ;; that line's end — its trailing blanks dropped, its start kept, since the
  ;; run starts at an offset of that line — when the title runs on to the next.
  ;; closing is the `]`'s index in the window, whose first line is first-line.
  (define (title-run-end closing first-line)
    (if (< closing (string-length first-line))
        (+ closing 1)
        (string-length (trim-end first-line))))

  ;; str without the blanks its end holds, and with its start as it was: a
  ;; `.chr` comment's text starts at the `%`, and T05's run starts at the `N`.
  (define (trim-end str)
    (let loop ([end (string-length str)])
      (if (and (> end 0) (blank-char? (string-ref str (- end 1))))
          (loop (- end 1))
          (substring str 0 end))))

  ;;; The citations a comment holds

  ;; One citation as the scan of a comment's text finds it (§7): the title it
  ;; names, the line of that text its word is on and where the run starts and
  ;; ends in that line (0-based), and the target the words after its `]` spell,
  ;; as the comment writes it — none when they spell no `in`. The text and not
  ;; the parse, since what it names is one lookup and its reader may hold the
  ;; text (code-explorer chr-decl); `spelled-target` reads it.
  (define-record-type citation-text
    (fields title line from to target)
    (sealed #t))

  ;; The citations a comment's text holds, in file order (§7), its first line
  ;; scanned from column start. continuation is the text a first-line title may
  ;; run on to when the comment is a `;;` one, and none for a block comment or a
  ;; `%` line, whose own next line is its continuation.
  (define (comment-citations text start continuation)
    (let loop ([number 0] [rest (split-lines text)] [from start] [found '()])
      (cond
        [(null? rest) (reverse found)]
        [else
         (let ([next (if (pair? (cdr rest)) (some (car (cdr rest))) continuation)])
           (let-values ([(here resume) (line-citations number (car rest) next from)])
             (loop (+ number 1) (cdr rest) resume
                   (append (reverse here) found))))])))

  ;; The citations one line of a comment holds, in order, scanned from column
  ;; from, and the column its next line is scanned from: a title that closes on
  ;; the next line leaves that line's rest to be scanned after its `]`, so the
  ;; one title is no second citation (§7, §8 item 7).
  (define (line-citations number line next from)
    (let loop ([at from] [found '()])
      (let ([word (note-word-at line at)])
        (if word
            (let* ([index (note_word-index word)]
                   [window (citation-window line next index)]
                   [first-len (- (string-length line) index)]
                   [titles (window-titles window (note_word-plural? word))])
              (if (null? titles)
                  (loop (+ index 1) found)
                  (let-values ([(here end)
                                (window-citations number window first-len index
                                                  titles)])
                    (let ([known (append (reverse here) found)])
                      (if (<= end first-len)
                          (loop (+ index end) known)
                          (values (reverse known) (- end first-len 1)))))))
            (values (reverse found) 0)))))

  ;; A Note word of a comment (§7, §8 item 9): the column it starts at, and
  ;; whether it is the plural one.
  (define-record-type note_word
    (fields index plural?)
    (sealed #t))

  ;; The Note word line holds at or after from that begins a citation, or none
  ;; (§7): the two words differ at one character, so the earlier of them is the
  ;; word, and a word a writer quotes in backticks is prose about this rule and
  ;; not one (in-code-span?). The scan steps past it and looks again.
  (define (note-word-at line from)
    (let loop ([at from])
      (let ([plural (search-from notes-word line at)]
            [singular (search-from note-prefix line at)])
        (cond
          [(and plural (or (not singular) (< plural singular)))
           (if (in-code-span? line plural)
               (loop (+ plural 1))
               (some (make-note_word plural #t)))]
          [(and singular (in-code-span? line singular)) (loop (+ singular 1))]
          [singular (some (make-note_word singular #f))]
          [else none]))))

  ;; Is the Note word at index inside a code span, and so prose about the rule
  ;; and no citation (§7)? A span opens at a backtick and closes at the next, so
  ;; a word with an odd number of them before it on its line is inside one:
  ;; `` `Note [X]` `` and `` `see Note [X]` `` alike, while `see Note [X]` again
  ;; is a citation.
  (define (in-code-span? line index)
    (odd? (count-before #\` line index)))

  ;; How many of ch str holds before index.
  (define (count-before ch str index)
    (let loop ([i 0] [n 0])
      (cond
        [(>= i index) n]
        [(char=? (string-ref str i) ch) (loop (+ i 1) (+ n 1))]
        [else (loop (+ i 1) n)])))

  ;; The text a citation's title and its target may run over (§7, §8 item 7):
  ;; the rest of the line its word is on, and that line's next one when there is
  ;; one. Index 0 is the word's own start.
  (define (citation-window line next index)
    (two-line-text (substring line index (string-length line)) next))

  ;; The citations a Note word's window holds (§7), and the index of the
  ;; character just past the `]` that closes the word's last title: its titles
  ;; with the run each is drawn on, and the target the text after that `]`
  ;; spells.
  (define (window-citations number window first-len index titles)
    (let ([end (+ (title_span-close (last-title titles)) 1)])
      (values
       (map (lambda (title)
              (make-citation-text
               (joined-title (substring window (title_span-from title)
                                        (title_span-close title)))
               number
               (+ index (title_span-run title))
               (+ index (title-run-end (title_span-close title)
                                       (substring window 0 first-len)))
               (target-text window end)))
            titles)
       end)))

  ;; The last of a list of titles, which is the one whose `]` closes the word's
  ;; list (§7, §8 item 9): the list is never empty where this is asked.
  (define (last-title titles)
    (car (reverse titles)))

  ;; One title of a Note word's window (§7): the index its text starts at, the
  ;; index its `]` is at, and the index the run it is drawn on starts at, all in
  ;; the window's own coordinates. Text and run start apart: the word's `Note [`
  ;; is outside the first title's text and inside its run, and so is the `[` of
  ;; a title an `and` joins to it, which the link leaves out (§8 item 9).
  (define-record-type title_span
    (fields from close run)
    (sealed #t))

  ;; The titles a Note word's window holds (§7, §8 item 9): the word's own
  ;; title, and for `Notes [` each further `[title]` an `and` joins to it. Stops
  ;; at the first title that does not close in the window, or that is empty
  ;; (§8 item 7).
  (define (window-titles window plural?)
    (let loop ([pos (string-length (if plural? notes-word note-prefix))] [found '()])
      (let ([close (search-from "]" window pos)])
        (if close
            (if (string=? (joined-title (substring window pos close)) "")
                (reverse found)
                (let* ([next (if plural? (and-list-start window (+ close 1)) none)]
                       ;; The first title's run holds the word; a later one's
                       ;; starts at the `[` the `and` opened (§8 item 9).
                       [run (if (null? found) 0 (- pos 1))]
                       [span (make-title_span pos close run)])
                  (if next
                      (loop (+ next 1) (cons span found))
                      (reverse (cons span found)))))
            (reverse found)))))

  ;; The index of the `[` that opens the next title of a `Notes [` list, or none
  ;; when the `]` before it is followed by no `and [` (§7, §8 item 9).
  (define (and-list-start window from)
    (let ([word (skip-gaps window from)])
      (if (and (<= (+ word 3) (string-length window))
               (string=? (substring window word (+ word 3)) "and"))
          (let ([open (skip-gaps window (+ word 3))])
            (if (and (< open (string-length window))
                     (char=? (string-ref window open) #\[))
                (some open)
                none))
          none)))

  ;;; What a citation names after its titles

  ;; What a citation names after its titles (§7): the parts of the library an
  ;; `in (lib)` writes, none when it names no library, and the file name an `in
  ;; name.sls` writes, none when it names no file. Parts and not a library name,
  ;; so that this library needs no other module's type: (code-explorer
  ;; note-lookup) makes the library name where it looks one up.
  (define-record-type note_target
    (fields parts file)
    (sealed #t))

  ;; What a citation names after its titles (§7), from index end of the window:
  ;; the target the words after an `in` write, or none when they write no `in`.
  (define (target-text window end)
    (let ([rest (skip-gaps window end)])
      (if (and (<= (+ rest 2) (string-length window))
               (string=? (substring window rest (+ rest 2)) "in")
               (< (+ rest 2) (string-length window))
               (gap-char? (string-ref window (+ rest 2))))
          (some (target-word window (skip-gaps window (+ rest 2))))
          none)))

  ;; The target a citation's words hold at index from (§7), as the comment
  ;; writes it: the group of an `in (lib)`, and the word of an `in name.sls`
  ;; with the sentence's punctuation off it, "" for a word of no either shape —
  ;; which is a miss, and no guess (§7, §8 item 5).
  (define (target-word window from)
    (if (and (< from (string-length window))
             (char=? (string-ref window from) #\())
        (let ([close (group-end window from)])
          (if close (substring window from (+ close 1)) ""))
        (let ([word (word-at window from)])
          (if (source-name? (trim-punctuation word)) (trim-punctuation word) ""))))

  ;; The target a citation's text spells, read where the lookup is made (§7):
  ;; the library parts of an `in (lib)`, the file name of an `in name.sls` or an
  ;; `in name.chr`, and neither for any other word, which is a miss and no
  ;; guess.
  (define (spelled-target text)
    (cond
      [(and (> (string-length text) 0) (char=? (string-ref text 0) #\())
       (let ([close (group-end text 0)])
         (if close
             (make-note_target (split-gaps (substring text 1 close)) none)
             (make-note_target '() none)))]
      [(string=? text "") (make-note_target '() none)]
      [else (make-note_target '() (some (trim-punctuation text)))]))

  ;; The index of the `)` that closes the group opening at from, or none when it
  ;; does not close in the window (§7's one `in (` never closed).
  (define (group-end str from)
    (let ([len (string-length str)])
      (let loop ([i (+ from 1)] [depth 1])
        (cond
          [(>= i len) none]
          [(char=? (string-ref str i) #\() (loop (+ i 1) (+ depth 1))]
          [(char=? (string-ref str i) #\))
           (if (= depth 1) (some i) (loop (+ i 1) (- depth 1)))]
          [else (loop (+ i 1) depth)]))))

  ;; The words of str, the gaps between them dropped: the parts of a library
  ;; name, which a citation's group writes between its parentheses (§5.4).
  (define (split-gaps str)
    (let ([len (string-length str)])
      (let loop ([i 0] [from 0] [found '()])
        (cond
          [(= i len)
           (reverse (if (< from i) (cons (substring str from i) found) found))]
          [(gap-char? (string-ref str i))
           (loop (+ i 1) (+ i 1)
                 (if (< from i) (cons (substring str from i) found) found))]
          [else (loop (+ i 1) from found)]))))

  ;; The word str's target starts with at from: what no gap holds, and no `)`
  ;; either, since a citation may stand inside a sentence's brackets (§7).
  (define (word-at str from)
    (let ([len (string-length str)])
      (let loop ([i from])
        (cond
          [(or (>= i len) (gap-char? (string-ref str i))
               (char=? (string-ref str i) #\)))
           (substring str from i)]
          [else (loop (+ i 1))]))))

  ;; word without the punctuation a sentence puts after a name — `,`, `.`, `:`
  ;; and `;` — which is what `in iface.chr:` and `in thunk.sls.` end with (§7).
  (define (trim-punctuation word)
    (let loop ([end (string-length word)])
      (if (and (> end 0)
               (let ([ch (string-ref word (- end 1))])
                 (or (char=? ch #\,) (char=? ch #\.) (char=? ch #\:)
                     (char=? ch #\;))))
          (loop (- end 1))
          (substring word 0 end))))

  ;; Is word the name of a file a citation may point at (§7)? The three
  ;; extensions the run reads, in either language, so a `.chr` file's Note is a
  ;; target as a `.sls` file's is.
  (define (source-name? word)
    (or (ends-with? word ".sls") (ends-with? word ".ss") (ends-with? word ".chr")))

  ;;; The tail a guessed citation's tooltip ends with

  ;; The tail a citation's tooltip carries when §7's lookup had to leave the
  ;; citing file to find its Note (§4.6): one reason and one tail, and `in this
  ;; file` is what a citation that needed none says. takes-guess is a bool
  ;; because the two languages keep their reasons in types of their own
  ;; (cx_scheme's `note_guess`, cx_chr's `guess_reason`), and this tail is the
  ;; same for either.
  (define (note-guess-tail takes-guess)
    (if takes-guess " (guess: no Note of that title in this file)" "")))
