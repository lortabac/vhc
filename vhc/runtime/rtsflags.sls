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
          rts-options-stats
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

  Then procRtsOpts parses the RTS args, in order. M3 knows three
  options:

  - `-s`, `-sstderr`: the -s report on stderr. `-s<file>`: in that
    file. The last one wins.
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
  (define-record-type rts-options
    (fields messages error? info? stats)
    (sealed #t))

  ;; Parses the RTS args as Note [RTS args]. A message shows the arg
  ;; as UTF-8 (bad bytes as U+FFFD).
  (define (parse-rts-options args)
    (let loop ([xs args] [msgs '()] [failed? #f] [stats #f])
      (cond
        [(null? xs) (make-rts-options (reverse msgs) failed? #f stats)]
        [else
         (let ([a (car xs)])
           (cond
             [(not (starts-with-bytes? a "-"))
              (loop (cdr xs) (cons (string-append "unexpected RTS argument: "
                                                  (utf8->string a))
                                   msgs)
                    #t stats)]
             [(starts-with-bytes? a "-s")
              (let ([file (bytes-from a 2)])
                (loop (cdr xs) msgs failed?
                      (if (or (= (bytevector-length file) 0) (bytes=? file "stderr"))
                          #t
                          file)))]
             [(bytes=? a "--info") (make-rts-options (reverse msgs) failed? #t stats)]
             [(starts-with-bytes? a "-?") (loop (cdr xs) msgs #t stats)]
             [else
              (loop (cdr xs) (cons (string-append "unknown RTS option: " (utf8->string a))
                                   msgs)
                    #t stats)]))])))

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
