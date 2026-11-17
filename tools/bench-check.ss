;;; make bench-check: times vhc-check on PATHS against Chez compiling
;;; the same files, for H5 (spec §2.1, D155). Not in make ci.
;;;
;;;   bench-check.ss PATH...                 the bench (run by make)
;;;   bench-check.ss --compile-child FILE... compiles FILE... (run by the bench)
;;;
;;; Env: SCHEME, VHC_LIBDIRS (the Makefile's LIBDIRS), BENCH_RUNS
;;; (counted rounds, default 5), BENCH_COMPILE (1 or 0, default 1),
;;; BENCH_DIR (scratch, default build/bench), BENCH_CHILD_TIMEOUT (a
;;; prefix for each child, like "timeout -k 5 120"; none by default).
;;; Writes only under BENCH_DIR.
;;;
;;; Each round runs, one after the other: the plain check (what make
;;; check runs), the same with --stats, the same with --no-types, then
;;; the compile child on a fresh object dir. Round 0 is a warm-up, not
;;; counted. Values are medians over the counted rounds. Times are wall
;;; clock, read around each child, so start-up counts (spec §1.1).
;;;
;;; The compile child compiles vhc/match.sls first, then the units in
;;; check order, each with compile-library, timed alone. So each file
;;; finds its imports compiled. The generated libraries and the YCHR
;;; runtime come from make build and are not counted (D117: deps
;;; prebuilt). So are the files in prebuilt, see below. The compile
;;; sum counts the compiled units and given files.
;;; Per 1000 lines uses the units' lines only, so vhc/match.sls is in
;;; the compile sum but not in the lines: a bit conservative.
;;;
;;; Exit: 0 done, 1 a child failed or a typed run printed something
;;; (the timing would be of another workload), 2 bad usage, 3 a child
;;; timed out.
(import (chezscheme))

(define trusted '("vhc/std.sls" "vhc/match.sls"))

;; Our files that the generated CHR program imports: (checker hosts),
;; and (vhc std) through it. Compiling them again gives them new
;; library ids, and then Chez compiles the 2.35 MB generated program
;; again too (about 7 s, and into build/gen). So their objects are
;; copied from build/obj: prebuilt, not compiled, not counted. They
;; are small (about 10 ms of compile each).
(define prebuilt '("vhc/std.sls" "checker/hosts.sls"))

;; vhc/match.sls first: every unit imports it.
(define compile-first '("vhc/match.sls"))

;;; Small helpers

(define (env name default)
  (let ([v (getenv name)])
    (if (and v (not (string=? v ""))) v default)))

(define (die! status msg)
  (display (string-append "bench-check: " msg "\n") (current-error-port))
  (exit status))

(define (slurp path)
  (if (file-exists? path)
      (call-with-input-file path
        (lambda (p)
          (let ([s (get-string-all p)])
            (if (eof-object? s) "" s))))
      ""))

(define (starts-with? s prefix)
  (and (>= (string-length s) (string-length prefix))
       (string=? (substring s 0 (string-length prefix)) prefix)))

(define (ends-with? s suffix)
  (let ([n (string-length s)] [m (string-length suffix)])
    (and (>= n m) (string=? (substring s (- n m) n) suffix))))

;; s split on ch, empty parts dropped.
(define (split s ch)
  (let loop ([i 0] [start 0] [acc '()])
    (cond
      [(= i (string-length s))
       (reverse (if (> i start) (cons (substring s start i) acc) acc))]
      [(char=? (string-ref s i) ch)
       (loop (+ i 1) (+ i 1) (if (> i start) (cons (substring s start i) acc) acc))]
      [else (loop (+ i 1) start acc)])))

(define (lines-of s) (split s #\newline))

(define (first-line s)
  (let ([ls (lines-of s)])
    (if (null? ls) "?" (car ls))))

(define (now-us)
  (let ([t (current-time 'time-monotonic)])
    (+ (* (time-second t) 1000000) (quotient (time-nanosecond t) 1000))))

;; The wall time of running cmd, in µs, and its exit status.
(define (timed-system cmd)
  (let* ([t0 (now-us)]
         [status (system cmd)])
    (values (- (now-us) t0) status)))

;; The output of a shell command, first line, or "?".
(define (shell-line cmd dir)
  (let ([out (string-append dir "/shell.txt")])
    (system (string-append "(" cmd ") >" out " 2>/dev/null"))
    (let ([s (first-line (slurp out))])
      (delete-file out)
      s)))

;;; The compile child

(define (compile-child! files)
  (let ([obj (env "BENCH_DIR" "build/bench")])
    (parameterize ([generate-inspector-information #f])
      (for-each
       (lambda (f)
         (let* ([out (string-append obj "/obj/" (substring f 0 (- (string-length f) 4))
                                    ".so")]
                [t0 (now-us)])
           (system (string-append "mkdir -p " (path-parent out)))
           (compile-library f out)
           (printf "compile ~a ~a\n" f (- (now-us) t0))))
       files))))

;;; Stats lines

;; A --stats line as (head . fields), fields an alist of key to the
;; number, or #f for "-". head is the path, or 'total.
(define (parse-stats line)
  (let ([ws (split line #\space)])
    (define (fields kvs)
      (if (or (null? kvs) (null? (cdr kvs)))
          '()
          (cons (cons (string->symbol (car kvs)) (string->number (cadr kvs)))
                (fields (cddr kvs)))))
    (cond
      [(and (pair? ws) (string=? (car ws) "stats") (pair? (cdr ws)))
       (cons (cadr ws) (fields (cddr ws)))]
      [(and (pair? ws) (string=? (car ws) "stats-total"))
       (cons 'total (fields (cdr ws)))]
      [else #f])))

(define (field rec key)
  (let ([p (assq key (cdr rec))])
    (and p (cdr p))))

;;; One round

(define-record-type run
  (fields plain-us untyped-us stats compile-us compile-files)
  (sealed #t))
;; stats: the parsed --stats lines, units then total. compile-files:
;; an alist path to µs, or '(). compile-us: the whole child, or #f.

(define (run-round! r cfg)
  (let* ([dir (cfg-dir cfg)]
         [check (string-append (cfg-prefix cfg) (cfg-scheme cfg) " --script bin/vhc-check ")]
         [paths (cfg-paths-arg cfg)])
    (define (child! name cmd typed?)
      (let ([out (format "~a/~a-~a.txt" dir name r)]
            [err (format "~a/~a-~a.err" dir name r)])
        (let-values ([(us status) (timed-system (string-append cmd " >" out " 2>" err))])
          (cond
            [(= status 124)
             (die! 3 (format "~a run timed out: ~a" name cmd))]
            [(not (= status 0))
             (display (slurp err) (current-error-port))
             (die! 1 (format "~a run exited ~a: ~a" name status cmd))]
            [(and typed? (not (string=? (slurp err) "")))
             (display (slurp err) (current-error-port))
             (die! 1 (format "~a run printed on stderr: ~a" name cmd))]
            [else us]))))
    (let* ([plain (child! "plain" (string-append check paths) #t)]
           [stats-us (child! "stats" (string-append check "--stats " paths) #t)]
           [stats (filter (lambda (x) x)
                          (map parse-stats
                               (lines-of (slurp (format "~a/stats-~a.txt" dir r)))))]
           [untyped (child! "untyped" (string-append check "--no-types " paths) #f)])
      (unless (string=? (slurp (format "~a/plain-~a.txt" dir r)) "")
        (die! 1 "the plain run printed diags: fix them first"))
      (if (cfg-compile? cfg)
          (let* ([units (map car (filter (lambda (s) (string? (car s))) stats))]
                 [files (append compile-first
                                (filter (lambda (f) (not (or (member f compile-first)
                                                             (member f prebuilt))))
                                        (append units
                                                (filter (lambda (f) (not (member f units)))
                                                        (cfg-given cfg)))))])
            (system (string-append "rm -rf " dir "/obj"))
            (for-each (lambda (f)
                        (let ([so (string-append (substring f 0 (- (string-length f) 4))
                                                 ".so")])
                          (system (string-append "mkdir -p " dir "/obj/" (path-parent so)
                                                 " && cp -p build/obj/" so " " dir "/obj/"
                                                 so))))
                      prebuilt)
            (let* ([us (child! "compile"
                               (string-append (cfg-prefix cfg) (cfg-scheme cfg)
                                              " --libdirs '" (cfg-child-libdirs cfg)
                                              "' --libexts .sls --compile-imported-libraries"
                                              " --optimize-level 2 --program"
                                              " tools/bench-check.ss --compile-child "
                                              (join files " "))
                               #f)]
                   [lines (lines-of (slurp (format "~a/compile-~a.txt" dir r)))]
                   [times (map (lambda (l)
                                 (let ([ws (split l #\space)])
                                   (cons (cadr ws) (string->number (caddr ws)))))
                               (filter (lambda (l) (starts-with? l "compile ")) lines))])
              (make-run plain untyped stats us times)))
          (make-run plain untyped stats #f '())))))

(define (join strs sep)
  (if (null? strs)
      ""
      (fold-left (lambda (acc s) (string-append acc sep s)) (car strs) (cdr strs))))

;;; Config

(define-record-type cfg
  (fields scheme prefix dir runs compile? paths-arg given child-libdirs)
  (sealed #t))

;; The .sls files under path (a file or a dir), sorted.
(define (sls-under path)
  (cond
    [(file-directory? path)
     (apply append
            (map (lambda (n) (sls-under (string-append path "/" n)))
                 (list-sort string<? (directory-list path))))]
    [(ends-with? path ".sls") (list path)]
    [else '()]))

(define (strip-slash p)
  (if (and (> (string-length p) 1) (ends-with? p "/"))
      (strip-slash (substring p 0 (- (string-length p) 1)))
      p))

(define (make-config paths)
  (let* ([libdirs (env "VHC_LIBDIRS" "")]
         [ours ".::build/obj:"]
         [dir (env "BENCH_DIR" "build/bench")]
         [runs (string->number (env "BENCH_RUNS" "5"))]
         [prefix (env "BENCH_CHILD_TIMEOUT" "")])
    (unless (starts-with? libdirs ours)
      (die! 2 (string-append "VHC_LIBDIRS must start with " ours)))
    (unless (and runs (exact? runs) (> runs 0))
      (die! 2 "BENCH_RUNS must be a positive integer"))
    (make-cfg (env "SCHEME" "scheme")
              (if (string=? prefix "") "" (string-append prefix " "))
              dir
              runs
              (string=? (env "BENCH_COMPILE" "1") "1")
              (join paths " ")
              (apply append (map (lambda (p) (sls-under (strip-slash p))) paths))
              (string-append ".::" dir "/obj:"
                             (substring libdirs (string-length ours)
                                        (string-length libdirs))))))

;;; Numbers

(define (median xs)
  (let* ([s (list-sort < xs)] [n (length s)])
    (if (odd? n)
        (list-ref s (quotient n 2))
        (/ (+ (list-ref s (- (quotient n 2) 1)) (list-ref s (quotient n 2))) 2))))

;; The median of the values that are numbers, or #f if none.
(define (median-or-false xs)
  (let ([ns (filter number? xs)])
    (if (null? ns) #f (median ns))))

(define (sec us) (/ us 1000000.0))

;; x with d decimals.
(define (fix x d)
  (let* ([m (expt 10 d)]
         [n (exact (round (* (abs x) m)))]
         [int (number->string (quotient n m))]
         [frac (number->string (remainder n m))])
    (string-append (if (< x 0) "-" "")
                   int
                   (if (= d 0)
                       ""
                       (string-append "."
                                      (make-string (- d (string-length frac)) #\0)
                                      frac)))))

(define (num-or-dash x d)
  (if x (fix x d) "-"))

(define (pad-right s n)
  (if (>= (string-length s) n) s (string-append s (make-string (- n (string-length s)) #\space))))

(define (pad-left s n)
  (if (>= (string-length s) n) s (string-append (make-string (- n (string-length s)) #\space) s)))

;;; The report

(define (machine-lines dir)
  (let* ([load (let ([s (slurp "/proc/loadavg")])
                 (if (string=? s "") (shell-line "uptime" dir)
                     (join (list-head (split (first-line s) #\space) 3) " ")))]
         [cpu (let ([s (shell-line "grep -m1 'model name' /proc/cpuinfo" dir)])
                (if (string=? s "?")
                    (shell-line "sysctl -n machdep.cpu.brand_string" dir)
                    (let ([i (char-index s #\:)])
                      (if i (string-trim (substring s (+ i 1) (string-length s))) s))))]
         [ychr (let ([l (find (lambda (l) (starts-with? l "ychr head: "))
                              (lines-of (slurp "build/.toolchain")))])
                 (if l (substring l 11 (min (string-length l) 19)) "?"))]
         [head (shell-line "git rev-parse --short HEAD" dir)]
         [dirty (shell-line "git status --porcelain --untracked-files=no | head -1" dir)])
    (values (shell-line "uname -a" dir) cpu load
            (format "chez: ~a ~a   ychr: ~a   vhc: ~a~a"
                    (scheme-version-number-string) (machine-type) ychr head
                    (if (string=? dirty "?") "" " (dirty)")))))

(define (scheme-version-number-string)
  (call-with-values scheme-version-number
    (lambda (a b c) (format "~a.~a.~a" a b c))))

(define (char-index s ch)
  (let loop ([i 0])
    (cond
      [(= i (string-length s)) #f]
      [(char=? (string-ref s i) ch) i]
      [else (loop (+ i 1))])))

(define (string-trim s)
  (let loop ([i 0])
    (if (and (< i (string-length s)) (char=? (string-ref s i) #\space))
        (loop (+ i 1))
        (substring s i (string-length s)))))

(define (iso-now)
  (let ([d (current-date)])
    (format "~a-~a-~aT~a:~a:~a"
            (date-year d) (two (date-month d)) (two (date-day d))
            (two (date-hour d)) (two (date-minute d)) (two (date-second d)))))

(define (two n)
  (if (< n 10) (format "0~a" n) (number->string n)))

;; The stats record of path in a round, or #f.
(define (unit-stat rd path)
  (find (lambda (s) (equal? (car s) path)) (run-stats rd)))

(define (total-stat rd)
  (let ([t (find (lambda (s) (eq? (car s) 'total)) (run-stats rd))])
    (unless t (die! 1 "no stats-total line"))
    t))

(define (bench! paths)
  (let* ([cfg (make-config paths)]
         [dir (cfg-dir cfg)])
    (system (string-append "mkdir -p " dir))
    (let-values ([(uname cpu load0 versions) (machine-lines dir)])
      (run-round! 0 cfg)
      (let* ([rounds (map (lambda (r) (run-round! r cfg)) (iota-from 1 (cfg-runs cfg)))]
             [load1 (let ([s (slurp "/proc/loadavg")])
                      (if (string=? s "") "?"
                          (join (list-head (split (first-line s) #\space) 3) " ")))])
        (report cfg rounds uname cpu load0 load1 versions)))))

(define (iota-from from n)
  (map (lambda (i) (+ i from)) (iota n)))

;; A line of the table. Times in ms, #f for -.
(define (row w-path name ln fr ty ma st al co)
  (printf "~a~a~a~a~a~a~a~a~a\n"
          (pad-right name w-path) (pad-left (num-or-dash ln 0) 6)
          (pad-left (num-or-dash fr 0) 7) (pad-left (num-or-dash ty 0) 7)
          (pad-left (num-or-dash ma 0) 6) (pad-left (num-or-dash st 0) 7)
          (pad-left (num-or-dash al 0) 9) (pad-left (num-or-dash co 0) 8)
          (pad-left (if (and co fr (> co 0))
                        (fix (/ (+ fr (or ty 0) (or ma 0)) co) 2)
                        "-")
                    7)))

(define (report cfg rounds uname cpu load0 load1 versions)
  (let* ([compile? (cfg-compile? cfg)]
         [first (car rounds)]
         [units (map car (filter (lambda (s) (string? (car s))) (run-stats first)))]
         ;; Files whose compile counts (the prebuilt ones have none).
         [counted (append units (filter (lambda (f) (not (member f units))) (cfg-given cfg)))]
         ;; The median over rounds of (f round).
         [med (lambda (f) (median-or-false (map f rounds)))]
         [unit-med (lambda (path key)
                     (med (lambda (rd) (let ([s (unit-stat rd path)]) (and s (field s key))))))]
         [total-med (lambda (key) (med (lambda (rd) (field (total-stat rd) key))))]
         [compile-of (lambda (rd path)
                       (let ([p (assoc path (run-compile-files rd))]) (and p (cdr p))))]
         [compile-med (lambda (path) (med (lambda (rd) (compile-of rd path))))]
         [compile-sum (lambda (rd)
                        (fold-left + 0 (map (lambda (f) (or (compile-of rd f) 0)) counted)))]
         [plain (map run-plain-us rounds)]
         [untyped (map run-untyped-us rounds)]
         [csum (if compile? (map compile-sum rounds) '())]
         [cwhole (if compile? (map run-compile-us rounds) '())]
         [lines (total-med 'lines)]
         [w-path 26])
    (printf "bench-check ~a\n" (iso-now))
    (printf "machine: ~a\n" uname)
    (printf "cpu: ~a   load: ~a / ~a\n" cpu load0 load1)
    (printf "~a\n" versions)
    (printf "paths: ~a\n" (cfg-paths-arg cfg))
    (printf "runs: ~a (+1 warm-up), medians; [min max] in brackets for totals\n\n"
            (cfg-runs cfg))
    (printf "~a~a~a~a~a~a~a~a~a\n"
            (pad-right "path" w-path) (pad-left "lines" 6) (pad-left "front" 7)
            (pad-left "types" 7) (pad-left "match" 6) (pad-left "store" 7)
            (pad-left "alloc_kb" 9) (pad-left "compile" 8) (pad-left "ratio" 7))
    (when compile?
      (for-each (lambda (f)
                  (let ([c (compile-med f)])
                    (row w-path (cond
                                  [(member f prebuilt) (string-append f " (prebuilt)")]
                                  [(member f counted) f]
                                  [else (string-append f " (not counted)")])
                         #f #f #f #f #f #f (and c (/ c 1000.0)))))
                trusted))
    (for-each (lambda (u)
                (let ([c (and compile? (compile-med u))])
                  (row w-path u (unit-med u 'lines) (unit-med u 'front_ms) (unit-med u 'types_ms)
                       (unit-med u 'match_ms) (unit-med u 'store) (unit-med u 'alloc_kb)
                       (and c (/ c 1000.0)))))
              units)
    (row w-path (format "total (~a units)" (length units))
         lines (total-med 'front_ms) (total-med 'types_ms) (total-med 'match_ms)
         (total-med 'store_max) (total-med 'alloc_kb)
         (and compile? (/ (median csum) 1000.0)))
    (newline)
    (let* ([p (median plain)]
           [u (median untyped)]
           [types-ms (total-med 'types_ms)]
           [front-ms (total-med 'front_ms)]
           [kl (/ lines 1000.0)]
           [c (and compile? (median csum))]
           [range (lambda (xs) (format "[~a ~a]" (fix (sec (apply min xs)) 2)
                                       (fix (sec (apply max xs)) 2)))]
           ;; The unit with the biggest front_ms: the first import of a
           ;; big library lands there (for the checker, its generated
           ;; CHR program), a cost per run, not per line.
           [top (and (pair? units)
                     (fold-left (lambda (best u)
                                  (if (> (or (unit-med u 'front_ms) 0)
                                         (or (unit-med best 'front_ms) 0))
                                      u best))
                                (car units) (cdr units)))]
           [top-ms (if top (or (unit-med top 'front_ms) 0) 0)]
           [busy? (exists (lambda (rd)
                            (let ([t (total-stat rd)])
                              (> (field t 'run_ms) (* 1.2 (field t 'cpu_ms)))))
                          rounds)]
           [over? (or (and c (> (/ p c) 10)) (> (/ (sec p) kl) 2))])
      (printf "plain typed     ~a s  ~a\n" (fix (sec p) 2) (range plain))
      (printf "untyped         ~a s  ~a\n" (fix (sec u) 2) (range untyped))
      (printf "typing cost     ~a s  (typed - untyped)\n" (fix (sec (- p u)) 2))
      (if compile?
          (printf "compile sum     ~a s  ~a  (whole process ~a s)\n"
                  (fix (sec c) 2) (range csum) (fix (sec (median cwhole)) 2))
          (printf "compile sum     -\n"))
      (printf "run_ms / cpu_ms ~a / ~a  gc_ms ~a\n"
              (fix (total-med 'run_ms) 0) (fix (total-med 'cpu_ms) 0)
              (fix (total-med 'gc_ms) 0))
      (if compile?
          (begin
            (printf "ratio  plain / compile sum     ~a  (flag if > 10)\n" (fix (/ p c) 2))
            (printf "ratio  types / compile sum     ~a  (CHR part only, not decisive)\n"
                    (fix (/ (* types-ms 1000) c) 2)))
          (begin
            (printf "ratio  plain / compile sum     -\n")
            (printf "ratio  types / compile sum     -\n")))
      (printf "s per 1000 lines (plain)       ~a (flag if > 2; reference machine only)\n"
              (fix (/ (sec p) kl) 3))
      (printf "s per 1000 lines (types)       ~a\n" (fix (/ types-ms 1000.0 kl) 3))
      (printf "s per 1000 lines (front)       ~a\n" (fix (/ front-ms 1000.0 kl) 3))
      (when top
        (printf "  without ~a (~a ms)    ~a\n" top (fix top-ms 0)
                (fix (/ (- front-ms top-ms) 1000.0 kl) 3)))
      (when busy?
        (printf "note: run_ms > 1.2 x cpu_ms in some run: machine busy, numbers are noisy\n"))
      (printf "H5 threshold: ~a~a\n"
              (if over? "OVER (stop and ask)" "under")
              (if compile? "" " (per-line rule only: no compile)"))
      ;; For scripts: the medians as key value pairs.
      (let ([path (string-append (cfg-dir cfg) "/summary.txt")])
        (when (file-exists? path) (delete-file path))
        (call-with-output-file path
        (lambda (port)
          (fprintf port "lines ~a plain_ms ~a untyped_ms ~a front_ms ~a types_ms ~a match_ms ~a store ~a alloc_kb ~a run_ms ~a cpu_ms ~a gc_ms ~a compile_ms ~a\n"
                   lines (fix (/ p 1000.0) 1) (fix (/ u 1000.0) 1)
                   (fix front-ms 1) (fix types-ms 1) (fix (total-med 'match_ms) 1)
                   (num-or-dash (total-med 'store_max) 0) (fix (total-med 'alloc_kb) 0)
                   (fix (total-med 'run_ms) 0) (fix (total-med 'cpu_ms) 0)
                   (fix (total-med 'gc_ms) 0) (if c (fix (/ c 1000.0) 1) "-"))))))))

;;; Main

(let ([args (command-line-arguments)])
  (cond
    [(and (pair? args) (string=? (car args) "--compile-child"))
     (compile-child! (cdr args))]
    [(null? args) (die! 2 "usage: bench-check.ss PATH...")]
    [else (bench! args)]))
