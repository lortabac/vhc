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
;;;   sizes in (vhc runtime rts);
;;; - the -K value is #f (the default) or a size;
;;; - parse-stack-size gives a size or a message (a string): one
;;;   caller, which tells them apart with string?. A record for two
;;;   cases used once would be more code than the test.
(library (vhc runtime rtsflags)
  (export split-rts-args
          parse-rts-options rts-options-messages rts-options-error? rts-options-info?
          rts-options-stats rts-options-quantum
          rts-options-stack-limit rts-options-fatal? rts-options-install-signal-handlers?
          rts-info-text rts-usage-lines stats-header-line
          default-quantum-ns default-stack-limit-words)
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

  Then procRtsOpts parses the RTS args, in order. We know six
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
  - `-K<size>`: the stack limit in bytes (Note [The stack limit] in
    (vhc runtime sched)). GHC's decodeSize, ported: empty is 0 (no
    limit). Else spaces, a decimal as strtod reads it (the longest
    one), then a unit from the first byte after it: t/T, g/G, m/M,
    k/K (powers of 1024), w/W (8), b/B or the end (1). Later bytes
    are ignored. The value is (uint64)(number * unit), which on
    x86_64 is 0 from 2^64 up. It must be 0 to UINT32_MAX. A bad
    value prints GHC's text ("error in RTS option -Kfoo: unable to
    parse number 'foo'", "unknown unit suffix 'x'", "size outside
    allowed range (0 - 4294967295)") and exits 1 at once: no usage,
    later args not looked at. strtod's hex, inf and nan are not
    read (as -C): `-K0x10` is a bad suffix here, 16 bytes in GHC.
    The last one wins. GHC wants -rtsopts for it; we don't.
  - `--info`: print the info text and exit 0. Later args are never
    looked at; messages from earlier ones are printed first.
  - `-?`: an error with no message of its own: the usage, exit 1.
  - `--install-signal-handlers=yes` or `=no`: GHC's exact strings
    (D297). Any other text after `--install-signal-handlers` is
    "unknown RTS option". The last one wins. No -rtsopts needed, as
    -K.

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
    (bytes-from-to b start (bytevector-length b)))

  ;; The bytes of b from start to end (not included).
  (define (bytes-from-to b start end)
    (let* ([n (- end start)]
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
  ;; quantum: -C in ns, an exact integer >= 0. stack-limit: -K in
  ;; bytes, or #f (none: the default). fatal?: a bad -K stopped the
  ;; parse: exit 1, no usage. install-signal-handlers?:
  ;; --install-signal-handlers, #t (yes, the default) or #f (no).
  (define-record-type rts-options
    (fields messages error? info? stats quantum stack-limit fatal?
            install-signal-handlers?)
    (sealed #t))

  ;; The default quantum: 20 ms, as GHC. sched uses it too.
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

  ;; The end of the longest decimal at i in b (bytes), as strtod
  ;; reads one: [+-](d+[.d*]|.d+)([eE][+-]d+). #f if there is none.
  (define (decimal-end b i)
    (let ([n (bytevector-length b)])
      ;; Is there a byte at j, and does it pass ok as a char?
      (define (byte-at? j ok?)
        (and (< j n) (ok? (integer->char (bytevector-u8-ref b j)))))
      (define (sign? c) (or (char=? c #\+) (char=? c #\-)))
      (define (dot? c) (char=? c #\.))
      (define (e? c) (or (char=? c #\e) (char=? c #\E)))
      ;; The index after the digits at j.
      (define (digits-from j)
        (if (byte-at? j digit?) (digits-from (+ j 1)) j))
      (let* ([j (if (byte-at? i sign?) (+ i 1) i)]
             [int-end (digits-from j)]
             [point? (byte-at? int-end dot?)]
             [frac-end (if point? (digits-from (+ int-end 1)) int-end)]
             [mantissa-digits (- frac-end j (if point? 1 0))])
        (and (> mantissa-digits 0)
             (if (byte-at? frac-end e?)
                 (let* ([k (+ frac-end 1)]
                        [k (if (byte-at? k sign?) (+ k 1) k)]
                        [end (digits-from k)])
                   (if (> end k) end frac-end))
                 frac-end)))))

  ;; The largest -K value: UINT32_MAX bytes (GHC's decodeSize call).
  (define max-stack-size 4294967295)

  ;; The multiplier for the unit byte u of a -K value, or #f for a bad
  ;; one (decodeSize's switch). The end of the value is unit 1, the
  ;; caller's case.
  (define (size-unit u)
    (case (integer->char u)
      [(#\t #\T) (expt 1024 4)]
      [(#\g #\G) (expt 1024 3)]
      [(#\m #\M) (expt 1024 2)]
      [(#\k #\K) 1024]
      [(#\w #\W) 8]
      [(#\b #\B) 1]
      [else #f]))

  ;; GHC's decodeSize (rts/RtsFlags.c) for the arg a = -K<size>, min 0
  ;; and max UINT32_MAX: the size in bytes, or the message. See Note
  ;; [RTS args].
  (define (parse-stack-size a)
    (let* ([b (bytes-from a 2)]
           [n (bytevector-length b)]
           [prefix (string-append "error in RTS option " (utf8->string a) ": ")]
           [i (let skip ([i 0])
                (if (and (< i n) (space? (integer->char (bytevector-u8-ref b i))))
                    (skip (+ i 1))
                    i))]
           [end (and (> n 0) (decimal-end b i))]
           [unit (cond
                   [(not end) #f]
                   [(= end n) 1]
                   [else (size-unit (bytevector-u8-ref b end))])])
      (cond
        [(= n 0) 0]
        [(not end) (string-append prefix "unable to parse number '" (utf8->string b) "'")]
        [(not unit)
         (string-append prefix "unknown unit suffix '"
                        (utf8->string (bytevector (bytevector-u8-ref b end))) "'")]
        [else (size-in-range prefix (* (inexact (string->number
                                                  (utf8->string (bytes-from-to b i end))))
                                       (inexact unit)))])))

  ;; decodeSize's end: m bytes (a double) as the size, or the range
  ;; message after prefix. x86_64's (uint64) of a double from 2^64 up
  ;; (inf too) is 0: GHC takes it.
  (define (size-in-range prefix m)
    (let ([range-error (string-append prefix "size outside allowed range (0 - "
                                      (number->string max-stack-size) ")")])
      (cond
        [(< m 0.0) range-error]
        [(>= m (inexact (expt 2 64))) 0]
        [(> (exact (truncate m)) max-stack-size) range-error]
        [else (exact (truncate m))])))

  ;; GHC's default -K (initRtsFlagsDefaults, rts/RtsFlags.c), in
  ;; words: 80% of phys (bytes of physical memory), 8 MB if phys is
  ;; 0, at most UINT32_MAX words.
  (define (default-stack-limit-words phys)
    (let ([bytes (quotient (* 8 phys) 10)])
      (quotient (cond
                  [(= bytes 0) (* 8 1024 1024)]
                  [(> bytes (* max-stack-size 8)) (* max-stack-size 8)]
                  [else bytes])
                8)))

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
    (let loop ([xs args] [msgs '()] [failed? #f] [stats #f] [quantum default-quantum-ns]
               [stack #f] [install? #t])
      ;; The result, with --info and a bad -K as given.
      (define (done msgs info? fatal?)
        (make-rts-options (reverse msgs) failed? info? stats quantum stack fatal?
                          install?))
      ;; The next arg, with one message more and failed.
      (define (bad msg)
        (loop (cdr xs) (cons msg msgs) #t stats quantum stack install?))
      (cond
        [(null? xs) (done msgs #f #f)]
        [else
         (let ([a (car xs)])
           (cond
             [(not (starts-with-bytes? a "-"))
              (bad (string-append "unexpected RTS argument: " (utf8->string a)))]
             [(starts-with-bytes? a "-s")
              (let ([file (bytes-from a 2)])
                (loop (cdr xs) msgs failed?
                      (if (or (= (bytevector-length file) 0) (bytes=? file "stderr"))
                          #t
                          file)
                      quantum stack install?))]
             [(bytes=? a "-C") (loop (cdr xs) msgs failed? stats 0 stack install?)]
             [(starts-with-bytes? a "-C")
              (let ([ns (parse-quantum (bytes-from a 2))])
                (if ns
                    (loop (cdr xs) msgs failed? stats ns stack install?)
                    (bad "bad value for -C")))]
             [(starts-with-bytes? a "-K")
              (let ([size (parse-stack-size a)])
                (if (string? size)
                    (done (cons size msgs) #f #t)
                    (loop (cdr xs) msgs failed? stats quantum size install?)))]
             [(bytes=? a "--info") (done msgs #t #f)]
             [(starts-with-bytes? a "-?")
              (loop (cdr xs) msgs #t stats quantum stack install?)]
             [(bytes=? a "--install-signal-handlers=yes")
              (loop (cdr xs) msgs failed? stats quantum stack #t)]
             [(bytes=? a "--install-signal-handlers=no")
              (loop (cdr xs) msgs failed? stats quantum stack #f)]
             [else (bad (string-append "unknown RTS option: " (utf8->string a)))]))])))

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
      "  -K<size>  Sets the maximum stack size (default: 80% of the heap)"
      "            e.g.: -K32k -K512k -K8M"
      "  -s[<file>] Summary  GC statistics (if <file> omitted, uses stderr)"
      "  -C<secs>  Context-switch interval in seconds."
      "            0 or no argument means switch as often as possible."
      "            Default: 0.02 sec."
      "  --install-signal-handlers=<yes|no>"
      "             Install signal handlers (default: yes)"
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
