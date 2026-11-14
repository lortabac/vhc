;;; The reader: the text of a library to a syn tree, with a position on
;;; every node. Problems come back as diags.
(library (checker read)
  (export read-library)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (prefix (ychr ground-types sx) sx:)
          (prefix (ychr ground-types syn) syn:)
          (prefix (ychr ground-types check_diag) diag:))

  #| Note [Reading as R6RS]

  compile-library reads every .sls in #!r6rs mode, so we do too: we read
  "#!r6rs" followed by the text. Chez then rejects Chez-only notation
  with its own message and position: #n= and #n# labels, #!eof, boxes,
  1+ and friends. So the checker fails where the build fails.

  Reader positions count from the start of that string, so a position
  in the file is the reader position minus its length.

  A file can still say #!chezscheme. Then #!eof ends the input, as in
  the build, and labels are back: see Note [Datum labels].
  |#

  #| Note [Datum labels]

  After #!chezscheme, #0=(a . #0#) reads as a cycle, and a plain walk
  over it never ends. With annotations, every #n# is an annotation that
  covers only the "#0#" text, and its expression is the shared object,
  whose parts sit elsewhere in the file. So we check that every
  annotation's range is strictly inside its parent's, and report the
  parent (the #n#) when it's not. Bare parts (list spines, the quote of
  'x) keep the range of their parent.

  The range shrinks at every annotation and bare parts are finite, so
  the check always ends. A label on an atom, (#0=a #0#), is not caught,
  and doesn't need to be: it's just the same atom twice. #0=#0# reads
  as an odd object that is not a datum, so it gets "this kind of datum
  is not supported".
  |#

  ;; What we read before the text. See Note [Reading as R6RS].
  (define r6rs-prefix "#!r6rs")

  ;; The file being read. starts holds the offset where each line
  ;; starts: 0, then one past each newline.
  (define-record-type source
    (fields path starts)
    (sealed #t))

  ;; Reads the text of the library at path. Returns the syn of the
  ;; first datum of text, or none, and the diags. none comes with
  ;; exactly one diag. The text must hold one datum only: anything
  ;; after it is a diag. A syntax error, a datum label or a datum of
  ;; another kind (a bytevector) is a read_error. Whether the datum is
  ;; a library form is not checked here.
  (define (read-library path text)
    (let ([src (make-source path (line-starts text))]
          [port (open-string-input-port (string-append r6rs-prefix text))]
          [sfd (path->sfd path)])
      (match (read-step! src port sfd 0)
        [(syn:r_end)
         (values none (list (error-diag (sx:make-loc path 0 0) diag:bad_library
                                        "empty file")))]
        [(syn:r_error d) (values none (list d))]
        [(syn:r_datum a next)
         (let ([problem (datum-problem src (annotation-expression a)
                                       (ann-bfp a) (ann-efp a))])
           (if problem
               (values none (list problem))
               (values (some (ann->syn src a))
                       (read-trailing! src port sfd next))))])))

  ;; The diags for what comes after the library form: none, or one for
  ;; the first datum or syntax error. Stops there, to avoid a cascade.
  (define (read-trailing! src port sfd pos)
    (match (read-step! src port sfd pos)
      [(syn:r_end) '()]
      [(syn:r_error d) (list d)]
      [(syn:r_datum a _)
       (list (error-diag (ann-loc src a) diag:bad_library
                         "data after the library form"))]))

  ;;; Reading one datum

  ;; Reads the next datum from port, at reader position pos. A syntax
  ;; error is an r_error. This is the only guard: Chez's reader raises.
  (define (read-step! src port sfd pos)
    (guard (e [(lexical-violation? e) (syn:make-r_error (lexical-diag src port e))])
      (let-values ([(a next) (get-annotated-datum-opt port sfd pos)])
        (if a (syn:make-r_datum a next) syn:r_end))))

  ;; The diag for the syntax error e. Without a position in e, use where
  ;; the port stopped.
  (define (lexical-diag src port e)
    (let ([pos (or (lexical-error-position e) (port-position port))])
      (error-diag (offset->loc src (reader->offset pos)) diag:read_error
                  (condition-text e))))

  ;; The message of e, as Chez would print it.
  (define (condition-text e)
    (cond
      [(and (message-condition? e) (irritants-condition? e))
       (apply format (condition-message e) (condition-irritants e))]
      [(message-condition? e) (condition-message e)]
      [else "syntax error"]))

  ;;; Positions

  ;; The offsets where the lines of text start.
  (define (line-starts text)
    (let ([n (string-length text)])
      (let loop ([i 0] [acc '(0)])
        (cond
          [(= i n) (list->vector (reverse acc))]
          [(char=? (string-ref text i) #\newline) (loop (+ i 1) (cons (+ i 1) acc))]
          [else (loop (+ i 1) acc)]))))

  ;; A reader position as an offset into the file text.
  (define (reader->offset pos)
    (max 0 (- pos (string-length r6rs-prefix))))

  ;; The loc of offset off. Lines and columns start at 1, columns count
  ;; characters. A tab is one column. Only \n ends a line, as in Chez's
  ;; $locate-source: in CRLF text the \r is the last char of a line.
  (define (offset->loc src off)
    (let ([starts (source-starts src)])
      ;; Binary search for the last line that starts at or before off.
      (let loop ([lo 0] [hi (- (vector-length starts) 1)])
        (cond
          [(= lo hi)
           (sx:make-loc (source-path src) (+ lo 1) (+ (- off (vector-ref starts lo)) 1))]
          [else
           (let ([mid (quotient (+ lo hi 1) 2)])
             (if (<= (vector-ref starts mid) off)
                 (loop mid hi)
                 (loop lo (- mid 1))))]))))

  ;; Start and end reader positions of annotation a.
  (define (ann-bfp a) (source-object-bfp (annotation-source a)))

  (define (ann-efp a) (source-object-efp (annotation-source a)))

  ;; The loc where annotation a starts.
  (define (ann-loc src a)
    (offset->loc src (reader->offset (ann-bfp a))))

  ;; An error diag with no notes.
  (define (error-diag loc code message)
    (diag:make-diag diag:error loc code message '()))

  ;;; Checking the annotations

  ;; The first problem in x, or none. x is the expression of an
  ;; annotation that covers lo..hi, or a bare part of it. A problem is a
  ;; datum label or a datum of a kind syn has no form for. See Note
  ;; [Datum labels].
  (define (datum-problem src x lo hi)
    (let ([a (datum-annotation x)]
          [p (datum-pair x)]
          [v (datum-vector x)])
      (cond
        [a
         (let ([b (ann-bfp a)] [e (ann-efp a)])
           (if (and (<= lo b) (<= e hi) (< (- e b) (- hi lo)))
               (datum-problem src (annotation-expression a) b e)
               (some (error-diag (offset->loc src (reader->offset lo)) diag:read_error
                                 "datum labels (#n= and #n#) are not allowed"))))]
        [p (or (datum-problem src (fst p) lo hi)
               (datum-problem src (snd p) lo hi))]
        [v (items-problem src (vector->list v) lo hi)]
        [(atom-datum? x) none]
        [else
         (some (error-diag (offset->loc src (reader->offset lo)) diag:read_error
                           "this kind of datum is not supported"))])))

  ;; The first problem in xs, or none.
  (define (items-problem src xs lo hi)
    (match xs
      [() none]
      [(cons x rest)
       (or (datum-problem src x lo hi) (items-problem src rest lo hi))]))

  ;; Is x a symbol, number, string, char, boolean or ()?
  (define (atom-datum? x)
    (or (some? (datum-symbol x))
        (some? (datum-number x))
        (some? (datum-string x))
        (some? (datum-char x))
        (datum-true? x)
        (datum-false? x)
        (datum-null? x)))

  ;;; Building the syn tree
  ;;; These run after datum-problem found nothing.

  ;; The syn of annotation a.
  (define (ann->syn src a)
    (let ([loc (ann-loc src a)])
      (syn:make-syn loc (annotation-stripped a)
                    (datum->form src (annotation-expression a) loc))))

  ;; The syn of x, an item of a list or vector. A bare item takes loc,
  ;; the loc of its parent. Only atoms are bare: the quote of 'x.
  (define (item->syn src x loc)
    (let ([a (datum-annotation x)])
      (if a
          (ann->syn src a)
          (syn:make-syn loc x (datum->form src x loc)))))

  ;; The form of x, at loc: the expression of an annotation, or a bare
  ;; item.
  (define (datum->form src x loc)
    (let ([a (datum-annotation x)]
          [sym (datum-symbol x)]
          [num (datum-number x)]
          [str (datum-string x)]
          [ch (datum-char x)]
          [p (datum-pair x)]
          [v (datum-vector x)])
      (cond
        [a (syn:syn-form (ann->syn src a))]
        [sym (syn:make-s_symbol sym)]
        [num (syn:make-s_number num)]
        [str (syn:make-s_string str)]
        [ch (syn:make-s_char ch)]
        [(datum-true? x) (syn:make-s_bool #t)]
        [(datum-false? x) (syn:make-s_bool #f)]
        [(datum-null? x) (syn:make-s_list '())]
        [p (list->form src x loc)]
        [v (syn:make-s_vector (map (lambda (y) (item->syn src y loc)) (vector->list v)))]
        [else (error 'datum->form "unsupported datum" x)])))

  ;; The form of x, a pair. Walks the spine. An annotated cdr that holds
  ;; a list or () is merged, and its bare items take its loc.
  (define (list->form src x loc)
    (let loop ([x x] [loc loc] [items '()])
      (let ([a (datum-annotation x)]
            [p (datum-pair x)])
        (cond
          [(datum-null? x) (syn:make-s_list (reverse items))]
          [p (loop (snd p) loc (cons (item->syn src (fst p) loc) items))]
          [(and a (list-datum? (annotation-expression a)))
           (loop (annotation-expression a) (ann-loc src a) items)]
          [else (syn:make-s_dotted (reverse items) (item->syn src x loc))]))))

  ;; Is x () or a pair?
  (define (list-datum? x)
    (or (datum-null? x) (some? (datum-pair x)))))
