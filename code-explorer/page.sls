;;; The pages: one HTML document per file (spec §3, §4.1, §4.2).
;;; The tree pages live in (code-explorer link); they start and end with
;;; put-page-head! and put-page-foot!.
(library (code-explorer page)
  (export
    ;; Escaping
    escape-text
    ;; A page's head and foot
    put-page-head! put-page-foot!
    ;; The page of one file
    file-page)
  (import (chezscheme) (vhc std))

  ;;; Escaping
  ;;; One escaper for text and attribute values: a path goes into an
  ;;; href, and a line of code into a .src span.

  ;; The entity of ch, or none for a character that needs no escaping.
  (define (escape-of ch)
    (case ch
      [(#\&) (some "&amp;")]
      [(#\<) (some "&lt;")]
      [(#\>) (some "&gt;")]
      [(#\") (some "&quot;")]
      [else none]))

  ;; Writes str to port with & < > " escaped. It writes the runs between
  ;; them as they are, one put-string each.
  (define (put-escaped! port str)
    (let ([len (string-length str)])
      (let loop ([start 0] [i 0])
        (cond
          [(= i len) (when (> i start) (put-string port (substring str start i)))]
          [else
           (let ([entity (escape-of (string-ref str i))])
             (if entity
                 (begin
                   (when (< start i) (put-string port (substring str start i)))
                   (put-string port entity)
                   (loop (+ i 1) (+ i 1)))
                 (loop start (+ i 1))))]))))

  ;; str with & < > " escaped.
  (define (escape-text str)
    (call-with-string-output-port (lambda (port) (put-escaped! port str))))

  ;;; The frame of a page

  ;; The head of a page and its opening body tag. title and style-href
  ;; go through the escaper, like every other value a page writes.
  (define (put-page-head! port title style-href)
    (put-string port "<!DOCTYPE html>\n")
    (put-string port "<html lang=\"en\">\n<head>\n")
    (put-string port "<meta charset=\"utf-8\">\n")
    (put-string port "<meta name=\"viewport\" content=\"width=device-width,")
    (put-string port " initial-scale=1\">\n")
    (put-string port "<title>")
    (put-escaped! port title)
    (put-string port "</title>\n<link rel=\"stylesheet\" href=\"")
    (put-escaped! port style-href)
    (put-string port "\">\n</head>\n<body>\n"))

  ;; The end of every page.
  (define (put-page-foot! port)
    (put-string port "</body>\n</html>\n"))

  ;;; The page of one file

  ;; depth copies of "../": the way up from a page to the output root.
  (define (up-prefix depth)
    (call-with-string-output-port
     (lambda (port)
       (let loop ([n depth])
         (when (> n 0)
           (put-string port "../")
           (loop (- n 1)))))))

  ;; The hrefs file-page writes, in the order it writes them: the style
  ;; sheet, the entry page, then one per ancestor directory, pointing at
  ;; that directory's node in the tree (spec §4.1).
  (define (page-hrefs path depth)
    (let ([up (up-prefix depth)]
          [len (string-length path)])
      (let loop ([i 0] [start 0] [dir ""] [hrefs '()])
        (cond
          [(= i len)
           (append (list (string-append up "assets/style.css")
                         (string-append up "index.html"))
                   (reverse hrefs))]
          [(char=? (string-ref path i) #\/)
           (let ([name (substring path start i)])
             (let ([next (if (string=? dir "") name (string-append dir "/" name))])
               (loop (+ i 1) (+ i 1) next
                     (cons (string-append up "index.html#d:" next) hrefs))))]
          [else (loop (+ i 1) start dir hrefs)]))))

  ;; The header: the link to the entry page, then the path as
  ;; breadcrumbs. A root file has no crumb but its own name (spec §4.1).
  (define (put-header! port path home-href crumb-hrefs)
    (put-string port "<header class=\"head\"><a class=\"home\" href=\"")
    (put-escaped! port home-href)
    (put-string port "\">VHC code explorer</a> <nav class=\"crumbs\">")
    (let ([len (string-length path)])
      (let loop ([i 0] [start 0] [hrefs crumb-hrefs])
        (cond
          [(= i len)
           (put-string port "<span class=\"last\">")
           (put-escaped! port (substring path start i))
           (put-string port "</span>")]
          [(char=? (string-ref path i) #\/)
           (put-string port "<a href=\"")
           (put-escaped! port (car hrefs))
           (put-string port "\">")
           (put-escaped! port (substring path start i))
           (put-string port "</a><span class=\"sep\">/</span>")
           (loop (+ i 1) (+ i 1) (cdr hrefs))]
          [else (loop (+ i 1) start hrefs)])))
    (put-string port "</nav></header>\n"))

  ;; One row of code: the number, as a link to the row, then the line.
  ;; The number is its own element, so a copy takes no numbers (spec §3).
  (define (put-line! port n line)
    (put-string port "<div class=\"line\" id=\"L")
    (put-string port (number->string n))
    (put-string port "\"><a class=\"ln\" href=\"#L")
    (put-string port (number->string n))
    (put-string port "\">")
    (put-string port (number->string n))
    (put-string port "</a><span class=\"src\">")
    (put-escaped! port line)
    (put-string port "</span></div>\n"))

  ;; The text of the file, one row per line. An empty file gives an empty
  ;; main (spec §4.2).
  (define (put-code! port lines)
    (put-string port "<main class=\"code\">\n")
    (let loop ([n 1] [rest lines])
      (unless (null? rest)
        (put-line! port n (car rest))
        (loop (+ n 1) (cdr rest))))
    (put-string port "</main>\n"))

  ;; The stub of a file that isn't shown: its name and why (spec §3).
  (define (put-stub! port path)
    (put-string port "<main class=\"stub\">\n<p class=\"name\">")
    (put-escaped! port path)
    (put-string port "</p>\n<p class=\"why\">")
    (put-string port "Not shown: not UTF-8 (a binary file, spec §3, D21).</p>\n</main>\n"))

  ;; The page of one file, and the hrefs it wrote in the order it wrote
  ;; them. lines is none for a stub. depth is the number of directories
  ;; between the page and the output root: 1 for a file at the repo root.
  (define (file-page path lines depth)
    (let* ([hrefs (page-hrefs path depth)]
           [style-href (car hrefs)]
           [home-href (cadr hrefs)]
           [crumb-hrefs (cddr hrefs)])
      (values
       (call-with-string-output-port
        (lambda (port)
          (put-page-head! port (string-append path " - VHC code explorer") style-href)
          (put-header! port path home-href crumb-hrefs)
          (if lines
              (put-code! port lines)
              (put-stub! port path))
          (put-page-foot! port)))
       hrefs))))
