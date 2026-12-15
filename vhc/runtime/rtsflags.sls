;;; RTS options (spec §8.9, D254): our rts/RtsFlags.c, the minimal
;;; part. Pure: the split of argv into program and RTS args, the parse
;;; of the RTS args, and the texts (--info, usage, the stats file's
;;; first line). hs-main ((vhc runtime entry)) runs them at start.
;;;
;;; Args are bytevectors (raw argv bytes), as C has them.
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; STYLE rules, and does:
;;; - the stats request is #f, or a bytevector (a file), or #t
;;;   (stderr): three states in one field;
;;; - the --info rows are fixed for x86_64 Linux, like the struct
;;;   sizes in (vhc runtime rts).
(library (vhc runtime rtsflags)
  (export split-rts-args
          parse-rts-options rts-options-messages rts-options-error? rts-options-info?
          rts-options-stats rts-options-quantum
          rts-info-text rts-usage-lines stats-header-line)
  (import (chezscheme))

  #| Note [RTS args]

  GHC's setupRtsFlags (rts/RtsFlags.c) splits argv. argv[0] always
  goes to the program and is never looked at. Then, from the left:

  - `--RTS`: dropped. Every later arg goes to the program as is.
  - `--`: kept. Every later arg goes to the program as is.
  - `+RTS`: RTS mode. `-RTS`: program mode. Both dropped, in either
    mode: a stray `-RTS` just goes away.
  - any other arg: to the RTS in RTS mode, else to the program.

  A `+RTS` with no `-RTS` runs to the end.

  Then procRtsOpts parses the RTS args, in order. We know four
  options:

  - `-s`, `-sstderr`: the -s report on stderr. `-s<file>`: in that
    file. The last one wins.
  - `-C<secs>`: the scheduler's quantum (Note [The timer] in (vhc
    runtime sched)). `-C` alone is 0: switch as often as possible.
    The number is a decimal as C's strtod reads it (ASCII digits),
    with spaces around allowed (GHC's parseDouble). It becomes ns as GHC's
    fsecondsToTime does: times 10^9 as a double, truncated. Below 0
    acts as 0. Anything else (hex, inf, nan, junk, a value too big
    for a double) is "bad value for -C". The last one wins.
  - `--info`: print the info text and exit 0. Later args are never
    looked at; messages from earlier ones are printed first.
  - `-?`: an error with no message of its own: the usage, exit 1.

  An arg that doesn't start with `-` is "unexpected RTS argument: X".
  Any other option is "unknown RTS option: X" (GHC's default branch).
  So a tuning option like -A1m is an error here, not ignored (D254
  (2)). After an error: the usage lines and exit 1.
  |#

  (define (bv s) (string->utf8 s))

  ;; True if bytevector b starts with the bytes of string s.
  (define (starts-with-bytes? b s)
    (let ([p (bv s)])
      (and (>= (bytevector-length b) (bytevector-length p))
           (let loop ([i 0])
             (or (= i (bytevector-length p))
                 (and (= (bytevector-u8-ref b i) (bytevector-u8-ref p i))
                      (loop (+ i 1))))))))

  (define (bytes=? b s) (bytevector=? b (bv s)))

  ;; The bytes of b from start on.
  (define (bytes-from b start)
    (let* ([n (- (bytevector-length b) start)]
           [r (make-bytevector n)])
      (bytevector-copy! b start r 0 n)
      r))

  ;; Splits args (argv, argv[0] first) as Note [RTS args]. Gives two
  ;; values: the program's args (argv[0] first) and the RTS args.
  (define (split-rts-args args)
    (if (null? args)
        (values '() '())
        (let loop ([xs (cdr args)] [rts? #f] [prog (list (car args))] [rts '()])
          (cond
            [(null? xs) (values (reverse prog) (reverse rts))]
            [(bytes=? (car xs) "--RTS")
             (values (append (reverse prog) (cdr xs)) (reverse rts))]
            [(bytes=? (car xs) "--")
             (values (append (reverse prog) xs) (reverse rts))]
            [(bytes=? (car xs) "+RTS") (loop (cdr xs) #t prog rts)]
            [(bytes=? (car xs) "-RTS") (loop (cdr xs) #f prog rts)]
            [rts? (loop (cdr xs) rts? prog (cons (car xs) rts))]
            [else (loop (cdr xs) rts? (cons (car xs) prog) rts)]))))

  ;; What the parse found. messages: errorBelch texts, in order.
  ;; error?: exit 1 after the usage. info?: --info was reached. stats:
  ;; #f (no -s), #t (stderr) or the file's name (a bytevector).
  ;; quantum: -C in ns, an exact integer >= 0.
  (define-record-type rts-options
    (fields messages error? info? stats quantum)
    (sealed #t))

  ;; The default quantum: 20 ms, as GHC. The same as
  ;; default-quantum-ns in (vhc runtime sched).
  (define default-quantum-ns 20000000)

  ;; The largest quantum we keep, in ns: about 146 years.
  (define max-quantum-ns (expt 2 62))

  ;; C's isspace in the "C" locale.
  (define (space? c)
    (and (memv c '(#\space #\tab #\newline #\vtab #\page #\return)) #t))

  ;; An ASCII digit. char-numeric? would take other scripts' digits.
  (define (digit? c) (char<=? #\0 c #\9))

  ;; Does text match [+-](d+[.d*]|.d+)([eE][+-]d+)? It is what strtod
  ;; reads as a decimal.
  (define (decimal-text? text)
    (let ([n (string-length text)])
      ;; Is there a char at i, and does it pass ok?
      (define (char-at? i ok?) (and (< i n) (ok? (string-ref text i))))
      (define (sign? c) (or (char=? c #\+) (char=? c #\-)))
      (define (dot? c) (char=? c #\.))
      (define (e? c) (or (char=? c #\e) (char=? c #\E)))
      ;; The index after the digits at i.
      (define (digits-from i)
        (if (char-at? i digit?) (digits-from (+ i 1)) i))
      (let* ([i (if (char-at? 0 sign?) 1 0)]
             [int-end (digits-from i)]
             [point? (char-at? int-end dot?)]
             [frac-end (if point? (digits-from (+ int-end 1)) int-end)]
             [mantissa-digits (- frac-end i (if point? 1 0))])
        (and (> mantissa-digits 0)
             (or (= frac-end n)
                 (and (char-at? frac-end e?)
                      (let* ([j (+ frac-end 1)]
                             [j (if (char-at? j sign?) (+ j 1) j)]
                             [end (digits-from j)])
                        (and (> end j) (= end n)))))))))

  ;; The chars of cs without the spaces at the front.
  (define (drop-spaces cs)
    (if (and (pair? cs) (space? (car cs))) (drop-spaces (cdr cs)) cs))

  ;; The -C value in b (the bytes after -C) in ns, or #f (none) if it
  ;; is bad. The runtime has no (vhc std), so none is a bare #f.
  (define (parse-quantum b)
    (let* ([chars (drop-spaces (string->list (utf8->string b)))]
           [core (list->string (reverse (drop-spaces (reverse chars))))]
           [x (and (decimal-text? core) (string->number core))])
      (cond
        [(not x) #f]
        [(not (finite? (inexact x))) #f]
        [else
         (let ([ns (* (inexact x) 1e9)])
           (cond
             [(<= ns 0.0) 0]
             [(>= ns (inexact max-quantum-ns)) max-quantum-ns]
             [else (exact (truncate ns))]))])))

  ;; Parses the RTS args as Note [RTS args]. A message shows the arg
  ;; as UTF-8 (bad bytes as U+FFFD).
  (define (parse-rts-options args)
    (let loop ([xs args] [msgs '()] [failed? #f] [stats #f] [quantum default-quantum-ns])
      (cond
        [(null? xs) (make-rts-options (reverse msgs) failed? #f stats quantum)]
        [else
         (let ([a (car xs)])
           (cond
             [(not (starts-with-bytes? a "-"))
              (loop (cdr xs) (cons (string-append "unexpected RTS argument: "
                                                  (utf8->string a))
                                   msgs)
                    #t stats quantum)]
             [(starts-with-bytes? a "-s")
              (let ([file (bytes-from a 2)])
                (loop (cdr xs) msgs failed?
                      (if (or (= (bytevector-length file) 0) (bytes=? file "stderr"))
                          #t
                          file)
                      quantum))]
             [(bytes=? a "-C") (loop (cdr xs) msgs failed? stats 0)]
             [(starts-with-bytes? a "-C")
              (let ([ns (parse-quantum (bytes-from a 2))])
                (cond
                  [ns (loop (cdr xs) msgs failed? stats ns)]
                  [else (loop (cdr xs) (cons "bad value for -C" msgs) #t stats quantum)]))]
             [(bytes=? a "--info")
              (make-rts-options (reverse msgs) failed? #t stats quantum)]
             [(starts-with-bytes? a "-?") (loop (cdr xs) msgs #t stats quantum)]
             [else
              (loop (cdr xs) (cons (string-append "unknown RTS option: " (utf8->string a))
                                   msgs)
                    #t stats quantum)]))])))

  ;; GHC's printRtsInfo (rts/RtsUtils.c) text, for x86_64 Linux. The
  ;; way is "vhc": one runtime, and no rts_ prefix, so nothing takes
  ;; it for a GHC way.
  (define rts-info-text
    (string-append
     " [(\"GHC RTS\", \"YES\")\n"
     " ,(\"GHC version\", \"9.14.1\")\n"
     " ,(\"RTS way\", \"vhc\")\n"
     " ,(\"Host platform\", \"x86_64-unknown-linux\")\n"
     " ,(\"Host architecture\", \"x86_64\")\n"
     " ,(\"Host OS\", \"linux\")\n"
     " ,(\"Host vendor\", \"unknown\")\n"
     " ,(\"Word size\", \"64\")\n"
     " ,(\"Compiler unregisterised\", \"NO\")\n"
     " ,(\"Tables next to code\", \"NO\")\n"
     " ,(\"Flag -with-rtsopts\", \"\")\n"
     " ,(\"I/O manager default\", \"none\")\n"
     " ]\n"))

  ;; GHC's usage_text (rts/RtsFlags.c), with our options only. Each
  ;; line goes out through errorBelch.
  (define rts-usage-lines
    '(""
      "Usage: <prog> <args> [+RTS <rtsopts> | -RTS <args>] ... --RTS <args>"
      ""
      "   +RTS     Indicates run time system options follow"
      "   -RTS     Indicates program arguments follow"
      "  --RTS     Indicates that ALL subsequent arguments will be given to the"
      "            program (including any of these RTS flags)"
      ""
      "The following run time system options are available:"
      ""
      "  -?        Prints this message and exits; the program is not executed"
      "  --info    Print information about the RTS used by this program"
      "  -s[<file>] Summary  GC statistics (if <file> omitted, uses stderr)"
      "  -C<secs>  Context-switch interval in seconds."
      "            0 or no argument means switch as often as possible."
      "            Default: 0.02 sec."
      ""))

  ;; GHC's initStatsFile line: each program arg as 'ARG' and a space
  ;; (a ' inside as '\''), then "+RTS ", then each RTS arg the same
  ;; way, then a newline. Raw bytes.
  (define (stats-header-line prog rts)
    (call-with-bytevector-output-port
     (lambda (p)
       (define (quoted! a)
         (put-u8 p (char->integer #\'))
         (let loop ([i 0])
           (when (< i (bytevector-length a))
             (let ([b (bytevector-u8-ref a i)])
               (if (= b (char->integer #\'))
                   (put-bytevector p (bv "'\\''"))
                   (put-u8 p b)))
             (loop (+ i 1))))
         (put-bytevector p (bv "' ")))
       (for-each quoted! prog)
       (put-bytevector p (bv "+RTS "))
       (for-each quoted! rts)
       (put-u8 p (char->integer #\newline))))))
