;;; The link step: the two trees, the style sheet, the script, and the
;;; check that every link a run wrote points at a page and an anchor it
;;; wrote (spec §3, §4.1, §10).
;;;
;;; It owns the output layout. The pages of (code-explorer page) build
;;; their hrefs from depth, and this library makes the paths those hrefs
;;; resolve to. Nothing ties the two at compile time, since this library
;;; imports that one: the run's self-check does, by failing on an href
;;; that resolves to no page, which is what a name that drifted gives.
(library (code-explorer link)
  (export
    ;; The output layout
    index-name tree-name unresolved-name names-name names-data-name
    style-name script-name page-name refs-name refs-href depth-of
    ;; The trees
    entry-page tree-page write-entry-page! write-tree-page!
    ;; A page's hrefs as the records the self-check reads
    links-of
    ;; The style sheet and the script
    copy-assets!
    ;; The self-check
    check-links)
  (import (chezscheme)
          (vhc std) (vhc match)
          (code-explorer text) (code-explorer page)
          (prefix (ychr ground-types cx_page) cx:))

  ;;; The output layout: the paths under the output dir (spec §3), which
  ;;; is where the pages' hrefs point. The two trees sit at the output
  ;;; root, so their own hrefs are always root-relative: they work inside
  ;;; the sidebar's frame (§4.1) whatever the page around it is.

  ;; The entry page: the whole tree, directories open.
  (define index-name "index.html")

  ;; The tree the sidebar shows: the same tree, directories closed.
  (define tree-name "tree.html")

  ;; The unresolved report (spec §4.7): at the output root, and no sidebar
  ;; (G9), like the two trees.
  (define unresolved-name "unresolved.html")

  ;; The name index (spec §8): every definition the references pages hold, at
  ;; the output root like the two trees, and no sidebar (D38).
  (define names-name "names.html")

  ;; The name index's rows again, as the script the search box reads (spec §9):
  ;; under assets/ beside the style sheet and the script, and generated rather
  ;; than copied, so it is not one of `assets` below.
  (define names-data-name "assets/names.js")

  ;; The style sheet and the script, in the assets/ dir (spec §3, §9).
  (define style-name "assets/style.css")
  (define script-name "assets/script.js")

  ;; The web files to copy, and the name each gets under the output root.
  (define assets (list (pair "style.css" style-name)
                       (pair "script.js" script-name)))

  ;; The dir of the web files in the repo.
  (define web-dir "code-explorer/web")

  ;; The page of the file at path, under src/.
  (define (page-name path) (string-append "src/" path ".html"))

  ;; The references page of the file at path, under refs/ (spec §8): the file's
  ;; own page's sibling, `refs/` where that one has `src/`, so the two sit at one
  ;; depth and take one number of steps up.
  (define (refs-name path) (string-append "refs/" path ".html"))

  ;; The href a definition's name writes (spec §4.4, §8): the entry the name has
  ;; on its own file's references page, from a page at depth. The references
  ;; page and the file's page stand at one depth, so one number of steps up
  ;; serves both, and the anchor is an id the file's page writes too (cx_page's
  ;; Note [A definition's name keeps its anchor]).
  (define (refs-href path depth anchor)
    (string-append (up-prefix depth) (refs-name path) "#" anchor))

  ;; The number of components of path: the number of directories between
  ;; its page and the output root. "Makefile" gives 1.
  (define (depth-of path)
    (let ([len (string-length path)])
      (let loop ([i 0] [n 1])
        (cond
          [(= i len) n]
          [(char=? (string-ref path i) #\/) (loop (+ i 1) (+ n 1))]
          [else (loop (+ i 1) n)]))))

  ;;; Paths

  ;; The components of path, split at "/": "" has none.
  (define (split-components path)
    (let ([len (string-length path)])
      (let loop ([i 0] [start 0] [parts '()])
        (cond
          [(= i len)
           (reverse (if (> i start) (cons (substring path start i) parts) parts))]
          [(char=? (string-ref path i) #\/)
           (loop (+ i 1) (+ i 1) (cons (substring path start i) parts))]
          [else (loop (+ i 1) start parts)]))))

  ;; The path of parts, "/" between them.
  (define (join-components parts)
    (call-with-string-output-port
     (lambda (port)
       (let loop ([parts parts] [first? #t])
         (unless (null? parts)
           (unless first? (put-string port "/"))
           (put-string port (car parts))
           (loop (cdr parts) #f))))))

  ;; The directory part of a page name: "" for a page at the root.
  (define (page-dir page-name)
    (let loop ([i (- (string-length page-name) 1)])
      (cond
        [(< i 0) ""]
        [(char=? (string-ref page-name i) #\/) (substring page-name 0 i)]
        [else (loop (- i 1))])))

  ;;; The trees
  ;;; Both write the same tree, in one pass per directory level over the
  ;;; paths still under it. Each sorts the paths it is given, so the paths
  ;;; of one subdirectory are next to each other and a level's paths split
  ;; with list-head and list-tail.

  ;; The number of leading paths of xs whose component at start is name.
  (define (group-length xs start name)
    (let loop ([paths xs] [n 0])
      (cond
        [(null? paths) n]
        [(string=? (component-at (car paths) start) name) (loop (cdr paths) (+ n 1))]
        [else n])))

  ;; The component of path that starts at start: up to its next "/", or
  ;; the rest.
  (define (component-at path start)
    (let ([tail (substring path start (string-length path))])
      (let ([i (char-index #\/ tail)])
        (if i (substring tail 0 i) tail))))

  ;; The path of dir name under prefix.
  (define (child-path prefix name)
    (if (string=? prefix "") name (string-append prefix "/" name)))

  ;; A link of the sidebar loads its page in the top window: the page
  ;; belongs in the browser's window, not inside the frame, and a plain
  ;; link keeps history and new tabs working (spec §4.5).
  (define top-target " target=\"_top\"")

  ;; Writes the entries of prefix, the given level of the tree: the
  ;; subdirectories in order, each recursed, and the files of the level.
  ;; A path of the level has no "/" left; the others group under their
  ;; next component. open-attr and target-attr are whole attributes, with
  ;; their leading space, or none: " open" opens a directory, top-target
  ;; sends a file's link to the top window.
  (define (write-level! port prefix paths open-attr target-attr)
    (let ([start (if (string=? prefix "") 0 (+ (string-length prefix) 1))])
      (let loop ([paths paths])
        (unless (null? paths)
          (let* ([path (car paths)]
                 [tail (substring path start (string-length path))]
                 [slash (char-index #\/ tail)])
            (if slash
                (let ([name (substring tail 0 slash)])
                  (let ([n (group-length paths start name)])
                    (put-string port "<details")
                    (when open-attr (put-string port open-attr))
                    (put-string port " id=\"d:")
                    (put-string port (escape-text (child-path prefix name)))
                    (put-string port "\"><summary>")
                    (put-string port (escape-text name))
                    (put-string port "</summary>\n")
                    (write-level! port (child-path prefix name)
                                  (list-head paths n) open-attr target-attr)
                    (put-string port "</details>\n")
                    (loop (list-tail paths n))))
                (let ([page (page-name path)])
                  (put-string port "<a href=\"")
                  (put-string port (escape-text page))
                  (put-string port "\" title=\"")
                  (put-string port (escape-text path))
                  (put-string port "\"")
                  (when target-attr (put-string port target-attr))
                  (put-string port ">")
                  (put-string port (escape-text tail))
                  (put-string port "</a>\n")
                  (loop (cdr paths)))))))))

  ;; The tree of the paths, between the nav tags.
  (define (write-tree! port paths open-attr target-attr)
    (put-string port "<nav class=\"tree\">\n")
    (write-level! port "" paths open-attr target-attr)
    (put-string port "</nav>\n"))

  (define (tree-hrefs paths) (map page-name paths))

  ;; The entry page: the count, the unresolved line and the whole tree, every
  ;; directory open (spec §3, §4.7, Q3). Second value: the hrefs it wrote, in
  ;; order: the style sheet's, the report's, then the page of each path.
  (define (entry-page paths unresolved)
    (let ([sorted (list-sort string<? paths)])
      (values
       (call-with-string-output-port
        (lambda (port)
          (put-page-head! port "VHC code explorer" style-name none)
          (put-string port "<header class=\"head\"><h1>VHC code explorer</h1></header>\n")
          (put-string port "<p>")
          (put-string port (number->string (length sorted)))
          (put-string port " files.</p>\n")
          (put-string port "<p class=\"unresolved\"><a href=\"")
          (put-string port unresolved-name)
          (put-string port "\">")
          (put-string port (number->string unresolved))
          (put-string port " unresolved names</a></p>\n")
          (write-tree! port sorted (some " open") none)
          (put-page-foot! port)))
       (append (list style-name unresolved-name) (tree-hrefs sorted)))))

  ;; The tree page: the same tree, every directory closed, the script that
  ;; opens the current file's path and marks its link (spec §4.1, §9), and
  ;; links that load their page in the top window (§4.5). The script is
  ;; the last thing in the body: nothing is drawn before the tree (spec §13).
  ;; Second value: the hrefs it wrote, in order: the style sheet's, the
  ;; entry page's, the page of each path, and the script's.
  (define (tree-page paths)
    (let ([sorted (list-sort string<? paths)])
      (values
       (call-with-string-output-port
        (lambda (port)
          (put-page-head! port "VHC code explorer: files" style-name none)
          ;; The frame's one way home (spec §4.1, D38): a link that loads the
          ;; entry page beside the tree, since a link inside the frame would
          ;; open there instead.
          (put-string port "<header class=\"head\"><a class=\"home\" href=\"")
          (put-string port index-name)
          (put-string port "\"")
          (put-string port top-target)
          (put-string port ">VHC code explorer</a></header>\n")
          (write-tree! port sorted none (some top-target))
          (put-string port "<script src=\"")
          (put-string port script-name)
          (put-string port "\"></script>\n")
          (put-page-foot! port)))
       (append (list style-name index-name) (tree-hrefs sorted)
               (list script-name)))))

  ;; The link records of the hrefs a page of owner wrote, in order: the
  ;; pages of a file and the trees record what they wrote with it.
  (define (links-of owner hrefs)
    (map (lambda (href) (cx:make-link owner href)) hrefs))

  ;; Writes index.html into out-dir, with the unresolved count the report
  ;; page holds (spec §4.7, Q3). Gives its links.
  (define (write-entry-page! out-dir paths unresolved)
    (let-values ([(html hrefs) (entry-page paths unresolved)])
      (write-utf8-file! (string-append out-dir "/" index-name) html)
      (links-of index-name hrefs)))

  ;; Writes tree.html into out-dir. Gives its links.
  (define (write-tree-page! out-dir paths)
    (let-values ([(html hrefs) (tree-page paths)])
      (write-utf8-file! (string-append out-dir "/" tree-name) html)
      (links-of tree-name hrefs)))

  ;;; The style sheet and the script

  ;; Copies the assets into out-dir: the pages' hrefs and the tree's
  ;; script point at them. The generator copies them, not make: the
  ;; generator writes the pages, and the check then covers them (spec §2).
  (define (copy-assets! root out-dir)
    (for-each
     (lambda (asset)
       (write-utf8-file! (string-append out-dir "/" (snd asset))
                         (read-file->string
                          (string-append root "/" web-dir "/" (fst asset)))))
     assets))

  ;;; The self-check
  ;;; Every link a run wrote must point at a page it wrote and at an
  ;; anchor of that page (spec §10, last paragraph).

  ;; The pages of the run, by page name: a link's target names one, and the
  ;; record it gives holds the page's line anchors (spec §4.2).
  (define (pages-by-name pages)
    (let ([table (make-hashtable string-hash string=?)])
      (for-each
       (lambda (page) (hashtable-set! table (page-name (cx:page-path page)) page))
       pages)
      table))

  ;; The names of the references pages, as a set (spec §8): a page the run wrote
  ;; is one of two kinds, and a link to either is a link to a page. Membership is
  ;; all the check asks of these — a references page has no lines and so no line
  ;; anchors.
  (define (refs-name-set refs-pages)
    (let ([table (make-hashtable string-hash string=?)])
      (for-each
       (lambda (page)
         (hashtable-set! table (refs-name (cx:refs_page-path page)) #t))
       refs-pages)
      table))

  ;; The ancestor directories of path: "vhc/backend/lower.sls" gives
  ;; "vhc" and "vhc/backend".
  (define (ancestor-dirs path)
    (let loop ([parts (split-components path)] [dir ""] [dirs '()])
      (cond
        [(or (null? parts) (null? (cdr parts))) (reverse dirs)]
        [else
         (let ([next (if (string=? dir "") (car parts)
                         (string-append dir "/" (car parts)))])
           (loop (cdr parts) next (cons next dirs)))])))

  ;; The directories of the run as a set: the targets of the trees'
  ;; d: anchors.
  (define (dir-set paths)
    (let ([table (make-hashtable string-hash string=?)])
      (for-each
       (lambda (path)
         (for-each (lambda (dir) (hashtable-set! table dir #t)) (ancestor-dirs path)))
       paths)
      table))

  ;; The n of an "L<n>" anchor, or none. Only an exact whole number
  ;; counts: "#L3" is one, "#L3.0", "#L1e1" and "#Lx" are not. Chez also
  ;; reads "#L+2" as 2 and "#L03" as 3, and both pass; no run writes
  ;; either, since number->string writes plain digits.
  (define (line-number fragment)
    (if (and (> (string-length fragment) 1) (char=? (string-ref fragment 0) #\L))
        (let ([n (string->number (substring fragment 1 (string-length fragment)))])
          (if (and n (exact? n) (integer? n)) (some n) none))
        none))

  ;; Is fragment an anchor of a page with those lines? A stub page has
  ;; none (spec §3). The line anchors are L1 to L<lines>, derived from
  ;; lines: a page doesn't store them, it writes one row per line.
  (define (line-anchor? page fragment)
    (match (cx:page-kind page)
      [(cx:text)
       (let ([n (line-number fragment)])
         (and n (>= n 1) (<= n (cx:page-lines page))))]
      [(cx:binary) #f]))

  ;; Is fragment a "d:<dir>" anchor of a directory the run wrote?
  (define (dir-anchor? dirs fragment)
    (and (starts-with? fragment "d:")
         (hashtable-contains? dirs (substring fragment 2 (string-length fragment)))))

  ;; Where the page part of href ends: at its first "#" or "?", or at the
  ;; end of the href. A "?" starts a query, which no page writes, so a "?"
  ;; inside a path leaves a target that is no page and the link dangles.
  ;; A "%" is left alone: it only breaks a browser when it begins a %XX
  ;; escape, and the check compares the run's own strings, so catching
  ;; that would be a different check (no tracked path has one).
  (define (href-end href)
    (let ([len (string-length href)])
      (let loop ([i 0])
        (cond
          [(= i len) len]
          [(char=? (string-ref href i) #\#) i]
          [(char=? (string-ref href i) #\?) i]
          [else (loop (+ i 1))]))))

  ;; The part of href before its first "#" or "?": the page it points at.
  ;; "" is the page itself.
  (define (href-target href)
    (substring href 0 (href-end href)))

  ;; The part of href after its first "#", or none.
  (define (href-fragment href)
    (let ([i (char-index #\# href)])
      (if i (some (substring href (+ i 1) (string-length href))) none)))

  ;; The page that target, written in the page of owner, points at. none
  ;; when it climbs above the output root: nothing is there.
  (define (resolve-href owner target)
    (if (string=? target "")
        (some owner)
        (let loop ([parts (split-components target)]
                   [dirs (reverse (split-components (page-dir owner)))])
          (cond
            [(null? parts) (if (null? dirs) none (some (join-components (reverse dirs))))]
            [(string=? (car parts) "..")
             (if (null? dirs) none (loop (cdr parts) (cdr dirs)))]
            [else (loop (cdr parts) (cons (car parts) dirs))]))))

  ;; Does the run have the page at path? The trees, the name index and the
  ;; assets are not files, so they have no page record: a name each, and a step
  ;; wrote them (spec §3, §8). A file's page and a references page each have a
  ;; record (spec §10): the run recorded the pages it wrote, and no other name
  ;; is one.
  (define (target-known? pages refs-names path)
    (or (string=? path index-name)
        (string=? path tree-name)
        (string=? path unresolved-name)
        (string=? path names-name)
        (string=? path names-data-name)
        (string=? path style-name)
        (string=? path script-name)
        (hashtable-contains? pages path)
        (hashtable-contains? refs-names path)))

  ;; The ids of the pages of one kind added to table: name-of gives a page's name
  ;; and anchors-of the ids it recorded, so the two kinds share one loop (§10).
  (define (add-anchor-ids! table pages name-of anchors-of)
    (for-each
     (lambda (page)
       (let ([name (name-of page)])
         (for-each (lambda (anchor)
                     (hashtable-set! table (string-append name "#" anchor) #t))
                   (anchors-of page))))
     pages))

  ;; The ids the run wrote, as one set: "path#anchor" for every anchor of
  ;; every page, a file's page and a references page alike (spec §10). A page's
  ;; line anchors are not in it: they follow from its line count, and the table
  ;; would carry a row per line of the repo. A references page has no lines and
  ;; so no line anchors at all: its ids are the entries it wrote (spec §8).
  (define (anchor-set pages refs-pages)
    (let ([table (make-hashtable string-hash string=?)])
      (add-anchor-ids! table pages
                       (lambda (page) (page-name (cx:page-path page)))
                       (lambda (page) (cx:page-anchors page)))
      (add-anchor-ids! table refs-pages
                       (lambda (page) (refs-name (cx:refs_page-path page)))
                       (lambda (page) (cx:refs_page-anchors page)))
      table))

  ;; Is fragment an anchor of the page at path? A definition's anchor is one
  ;; the page recorded, and a line's follows from its line count (§4.2, §4.4).
  (define (anchor-known? pages dirs anchors path fragment)
    (let ([page (hashtable-lookup pages path)])
      (cond
        [(or (string=? path style-name) (string=? path script-name)
             (string=? path names-data-name)) #f]
        [(string=? path index-name) (dir-anchor? dirs fragment)]
        [(string=? path tree-name) (dir-anchor? dirs fragment)]
        [(hashtable-contains? anchors (string-append path "#" fragment)) #t]
        [page (line-anchor? page fragment)]
        [else #f])))

  ;; Does link point at a page and an anchor the run wrote? An href with
  ;; no fragment is a link to the page alone.
  (define (resolves? pages refs-names dirs anchors link)
    (let ([target (resolve-href (cx:link-page link) (href-target (cx:link-href link)))])
      (cond
        [(not target) #f]
        [else
         (let ([fragment (href-fragment (cx:link-href link))])
           (cond
             [(not fragment) (target-known? pages refs-names target)]
             [else
              (and (target-known? pages refs-names target)
                   (anchor-known? pages dirs anchors target fragment))]))])))

  ;; The links of a run that don't resolve, in the order the run wrote
  ;; them: what main prints before it gives up. paths: the run's paths,
  ;; where the trees' d: anchors come from. pages: the (list cx:page) of the
  ;; run, and refs-pages its (list cx:refs_page): the two kinds of page it
  ;; wrote, each with the anchors it recorded (spec §10). links: every
  ;; (page, href) it wrote.
  (define (check-links paths pages refs-pages links)
    (let ([by-name (pages-by-name pages)]
          [refs-names (refs-name-set refs-pages)]
          [dirs (dir-set paths)]
          [anchors (anchor-set pages refs-pages)])
      (filter (lambda (link) (not (resolves? by-name refs-names dirs anchors link)))
              links))))
