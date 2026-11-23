;;; tools/bench-report.awk and the report verb of tools/bench-suite.sh:
;;; the tables (BENCH_MODE files too), S and R and their geometric means,
;;; the R > 5 flag, the target line and why it fails, n/a and missing, the
;;; hc lines and warnings, GROUP=all and the errors (missing group file or
;;; ref dir, a bad row in a new or ref file, PROGS), the BS and RS rows
;;; (skipped) and the committed 2026-11-20 files. Hand-written TSV files
;;; with known numbers.
(import (chezscheme) (tests harness) (tests unit-util))

(define work "build/test-bench-report")
(define out-dir (string-append work "/out"))
(define ref-dir (string-append work "/ref"))

;; Runs the report verb with extra env settings (a string) and arguments.
(define (report env args)
  (run-capture
   (string-append bench-clean-env " " env " sh tools/bench-suite.sh report " args)))

;; Runs a setup command. A failure is a failed check, not odd errors later.
(define (setup! cmd)
  (check! (string-append "setup: " cmd) (= 0 (system cmd))))

;; The index of sub in str, or #f.
(define (index-of str sub)
  (let ([n (string-length str)] [m (string-length sub)])
    (let loop ([i 0])
      (cond
        [(> (+ i m) n) #f]
        [(string=? (substring str i (+ i m)) sub) i]
        [else (loop (+ i 1))]))))

;; The fields as one tab separated line.
(define (tab-join fields)
  (let loop ([fields fields] [acc ""])
    (cond
      [(null? fields) acc]
      [(string=? acc "") (loop (cdr fields) (car fields))]
      [else (loop (cdr fields) (string-append acc "\t" (car fields)))])))

;; A B row. The cpu time and the rss are fixed.
(define (b-row group prog compile noop plan jn)
  (tab-join (list "B" group prog compile "1.000" "1000" noop plan jn)))

;; An R row. The run, init and rss are fixed.
(define (r-row group prog mode compile rmi)
  (tab-join (list "R" group prog mode compile "2.000" "0.100" rmi "5000")))

;; An I row of the program's hc settings.
(define (i-row group prog key value)
  (tab-join (list "I" group prog key value)))

;; A program: its B row (no noop, plan or jn) and its norm R row.
(define (prog-rows group prog compile rmi)
  (list (b-row group prog compile "-" "-" "-")
        (r-row group prog "norm" compile rmi)))

(define (write-rows! path rows)
  (call-with-output-file path
    (lambda (port)
      (for-each (lambda (line) (display line port) (newline port)) rows))
    'replace))

;; Empty out and ref dirs.
(define (reset!)
  (setup! (string-append "rm -rf " work " && mkdir -p " out-dir " " ref-dir)))

;; Writes the group file name in the out dir and in the ref dir.
(define (write-both! name new-rows ref-rows)
  (write-rows! (string-append out-dir "/" name) new-rows)
  (write-rows! (string-append ref-dir "/" name) ref-rows))

(define env (string-append "BENCH_OUT=" out-dir))
(define env-ref (string-append env " BENCH_REF=" ref-dir))

;;; Tables only

(reset!)
;; The a files: a1 has a noop, plan and jn; a.slow.tsv is a mode file.
(write-rows! (string-append out-dir "/a.tsv")
             (list (b-row "a" "a1" "1.000" "0.500" "0.250" "-")
                   (r-row "a" "a1" "norm" "1.000" "2.000")))
(write-rows! (string-append out-dir "/a.slow.tsv")
             (list (b-row "a" "x" "1" "-" "-" "-")))

(let-values ([(status out err) (report env "a")])
  (check-equal! "a: status 0" 0 status)
  (check! "a: header" (contains? out "## Group a"))
  (check! "a: a1 row, - stays, 3 decimals"
          (contains? out
                     (string-append "| a1 | norm | 1.000 | 0.500 | 0.250 | - | 2.000 "
                                    "| 0.100 | 2.000 | 5000 |")))
  (check! "a: no ratios without a ref" (not (contains? out "Ratios")))
  (check! "a: no summary without a ref" (not (contains? out "Summary"))))

(let-values ([(status out err) (report (string-append env " BENCH_MODE=slow") "a")])
  (check-equal! "mode file: status 0" 0 status)
  (check! "mode file: its row" (contains? out "| x | - | 1.000 |")))

;;; Ratios and means

;; New: a1 R 2 S 2, a2 R 8 S 1 (a: R geomean 4); b1 R 1 S 4, b2 R 4 S 1,
;; b3 has a - ref compile_s and a zero run_minus_init_s (n/a), b4 is not
;; in the ref; c1 S 3 and R 6 (c is information). The ref also has a3.
;; The ref has no a.slow.tsv.
(reset!)
(write-both!
 "a.tsv"
 (append (prog-rows "a" "a1" "1.000" "2.000") (prog-rows "a" "a2" "2.000" "8.000"))
 (append (prog-rows "a" "a1" "2.000" "1.000") (prog-rows "a" "a2" "2.000" "1.000")
         (prog-rows "a" "a3" "2.000" "1.000")))
(write-both!
 "b.tsv"
 (append (prog-rows "b" "b1" "1.000" "1.000") (prog-rows "b" "b2" "4.000" "4.000")
         (prog-rows "b" "b3" "1.000" "0.000") (prog-rows "b" "b4" "1.000" "1.000"))
 (append (prog-rows "b" "b1" "4.000" "1.000") (prog-rows "b" "b2" "4.000" "1.000")
         (list (b-row "b" "b3" "-" "-" "-" "-")
               (r-row "b" "b3" "norm" "4.000" "1.000"))))
(write-both! "c.tsv"
             (prog-rows "c" "c1" "1.000" "6.000")
             (prog-rows "c" "c1" "3.000" "1.000"))
(write-rows! (string-append out-dir "/a.slow.tsv")
             (list (b-row "a" "x" "1" "-" "-" "-")))

(let-values ([(status out err) (report env-ref "all")])
  (check-equal! "all with ref: status 0" 0 status)
  (check! "all: groups in name order"
          (let ([a (index-of out "## Group a")] [c (index-of out "## Group c")])
            (and a c (< a c))))
  (check! "all: a mode file is not a group file" (not (contains? out "| x |")))
  (check! "a1: S 2.00, R 2.00" (contains? out "| a1 | norm | 2.00 | 2.00 |  |"))
  (check! "a2: S 1.00, R 8.00 flagged"
          (contains? out "| a2 | norm | 1.00 | 8.00 | R > 5 |"))
  (check! "b1: S 4.00, R 1.00" (contains? out "| b1 | norm | 4.00 | 1.00 |  |"))
  (check! "b2: S 1.00, R 4.00" (contains? out "| b2 | norm | 1.00 | 4.00 |  |"))
  (check! "b3: S and R n/a" (contains? out "| b3 | norm | n/a | n/a |  |"))
  (check! "b4: missing" (contains? out "| b4 | norm | missing | missing |  |"))
  (check! "c1: S 3.00, R 6.00 flagged in c"
          (contains? out "| c1 | norm | 3.00 | 6.00 | R > 5 |"))
  (check! "n/a note" (contains? out "(n/a): b/b3 (S), b/b3 (R)"))
  (check! "missing note: b4 and a3"
          (and (contains? out "b/b4") (contains? out "a/a3")))
  (check! "S over b only" (contains? out "- S (geometric mean over group b): 2.00"))
  (check! "a's S as fixed costs"
          (contains? out "fixed costs (H10), not in the target: 1.41"))
  (check! "c's S is information" (contains? out "Group c S, information only: 3.00"))
  (check! "a and b R" (and (contains? out "Group a R (geometric mean): 4.00")
                           (contains? out "Group b R (geometric mean): 2.00")))
  (check! "R is the geomean of a and b: 2.83"
          (contains? out "geometric means of a and b): 2.83"))
  (check! "R > 5 line: a2, not c1"
          (contains? out "a and b: a/a2\n"))
  (check! "target not met: S, per-program"
          (contains? out (string-append "per program): not met: S < 2*max(R,1), "
                                        "per-program R > 5: a/a2 (S 2.00, R 2.83)"))))

;; R < 1, and 2R <= S < 2: not met (max(R,1)).
(reset!)
(write-both! "a.tsv"
             (prog-rows "a" "a1" "1.000" "0.500")
             (prog-rows "a" "a1" "1.500" "1.000"))
(write-both! "b.tsv"
             (prog-rows "b" "b1" "1.000" "0.500")
             (prog-rows "b" "b1" "1.500" "1.000"))
(let-values ([(status out err) (report env-ref "all")])
  (check! "R < 1: target not met, S < 2"
          (contains? out "not met: S < 2*max(R,1) (S 1.50, R 0.50)")))

;; S 4 and R 1 over b alone: met. Group a is not there.
(reset!)
(write-both! "b.tsv"
             (prog-rows "b" "b1" "1.000" "1.000")
             (prog-rows "b" "b1" "4.000" "1.000"))
(let-values ([(status out err) (report env-ref "b")])
  (check-equal! "b only: status 0" 0 status)
  (check! "b only: R from b alone, a is not there"
          (contains? out "; only b, a is not there): 1.00"))
  (check! "b only: target met" (contains? out "per program): met (S 4.00, R 1.00)"))
  (check! "b only: S 4.00" (contains? out "geometric mean over group b): 4.00")))

;; Group a there but with no R ratio (a zero): "has no R ratios".
(write-both! "a.tsv"
             (prog-rows "a" "a1" "1.000" "0.000")
             (prog-rows "a" "a1" "1.000" "1.000"))
(let-values ([(status out err) (report env-ref "all")])
  (check! "a without R ratios: wording"
          (contains? out "; only b, a has no R ratios): 1.00")))

;; The aggregate R > 5 (and each program): not met, both reasons.
(reset!)
(write-both! "a.tsv"
             (prog-rows "a" "a1" "1.000" "6.000")
             (prog-rows "a" "a1" "1.000" "1.000"))
(write-both! "b.tsv"
             (prog-rows "b" "b1" "1.000" "6.000")
             (prog-rows "b" "b1" "20.000" "1.000"))
(let-values ([(status out err) (report env-ref "all")])
  (check! "aggregate R > 5: reasons"
          (contains? out
                     "not met: R > 5, per-program R > 5: a/a1, b/b1")))

;; One program with R > 5 while the aggregate R is fine: not met.
(reset!)
(write-both! "a.tsv"
             (append (prog-rows "a" "a1" "1.000" "6.000")
                     (prog-rows "a" "a2" "1.000" "1.000"))
             (append (prog-rows "a" "a1" "1.000" "1.000")
                     (prog-rows "a" "a2" "1.000" "1.000")))
(write-both! "b.tsv"
             (prog-rows "b" "b1" "1.000" "1.000")
             (prog-rows "b" "b1" "20.000" "1.000"))
(let-values ([(status out err) (report env-ref "all")])
  (check! "one program R > 5: not met, named"
          (contains? out "not met: per-program R > 5: a/a1 (S 20.00, R 1.57)")))

;; A mode mismatch between new and ref: missing.
(reset!)
(write-both! "a.tsv"
             (prog-rows "a" "a1" "1.000" "1.000")
             (list (b-row "a" "a1" "1.000" "-" "-" "-")
                   (r-row "a" "a1" "slow" "1.000" "1.000")))
(let-values ([(status out err) (report env-ref "a")])
  (check! "mode mismatch: missing"
          (contains? out "| a1 | norm | missing | missing |  |")))

;;; The hc lines

(reset!)
(define (hc-rows hc version opts)
  (list (i-row "a" "a1" "hc" hc) (i-row "a" "a1" "hc_version" version)
        (i-row "a" "a1" "hc_opts" opts)))
(write-both! "a.tsv"
             (append (hc-rows "ghc" "9.14.1" "-O1") (prog-rows "a" "a1" "1.000" "1.000"))
             (append (hc-rows "ghc" "9.14.1" "-O0") (prog-rows "a" "a1" "1.000" "1.000")))
(let-values ([(status out err) (report env-ref "a")])
  (check! "hc line"
          (contains? out (string-append "New: hc ghc 9.14.1, opts '-O1'. "
                                        "Ref: hc ghc 9.14.1, opts '-O0'.")))
  (check! "same hc warning" (contains? out "Warning: same hc and version"))
  (check! "opts warning" (contains? out "Warning: hc_opts differ.")))

(write-both! "a.tsv"
             (append (hc-rows "vhc" "1" "-O1") (prog-rows "a" "a1" "1.000" "1.000"))
             (append (hc-rows "ghc" "9.14.1" "-O1") (prog-rows "a" "a1" "1.000" "1.000")))
(let-values ([(status out err) (report env-ref "a")])
  (check! "different hc: no warning" (not (contains? out "Warning"))))

;;; Errors

(let-values ([(status out err) (report env "none")])
  (check-equal! "missing group file: status 2" 2 status)
  (check! "missing group file: its path"
          (contains? err (string-append out-dir "/none.tsv"))))

(let-values ([(status out err)
              (report (string-append env " BENCH_REF=" ref-dir "/nope") "a")])
  (check-equal! "missing ref dir: status 2" 2 status))

(let-values ([(status out err) (report env "a PROGS")])
  (check-equal! "PROGS: status 2" 2 status)
  (check! "PROGS: message" (contains? err "PROGS")))

(setup! (string-append "rm -f " ref-dir "/a.tsv"))
(let-values ([(status out err) (report env-ref "a")])
  (check-equal! "missing ref file: status 0" 0 status)
  (check! "missing ref file: said" (contains? out "No ref file for a.tsv"))
  (check! "missing ref file: program missing" (contains? out "| a1 | norm | missing |")))

;; A bad row names its file and line, in a new file and in a ref file.
;; A whitespace-only line is fine in both.
(write-rows! (string-append ref-dir "/a.tsv")
             (list "  " (b-row "a" "a1" "1.000" "-" "-" "-") "X\tfoo"))
(let-values ([(status out err) (report env-ref "a")])
  (check-equal! "bad ref row: status 1" 1 status)
  (check! "bad ref row: file and line"
          (contains? err (string-append ref-dir "/a.tsv:3: bad row"))))

(write-rows! (string-append out-dir "/bad.tsv") (list "" "X\tfoo"))
(let-values ([(status out err) (report env "bad")])
  (check-equal! "bad row: status 1" 1 status)
  (check! "bad row: file and line"
          (contains? err (string-append out-dir "/bad.tsv:2: bad row"))))

;; A file with no B or R row (a failed run) is an error.
(write-rows! (string-append out-dir "/empty.tsv") (list (i-row "empty" "e" "hc" "ghc")))
(let-values ([(status out err) (report env "empty")])
  (check-equal! "no rows: status 1" 1 status)
  (check! "no rows: says so"
          (and (contains? err "no rows in ")
               (contains? err (string-append out-dir "/empty.tsv")))))

;; A file that is not a group name is skipped, with a warning.
(reset!)
(write-rows! (string-append out-dir "/Foo.tsv") (prog-rows "Foo" "f" "1.000" "1.000"))
(write-rows! (string-append out-dir "/z.tsv") (prog-rows "z" "z1" "1.000" "1.000"))
(let-values ([(status out err) (report env "all")])
  (check-equal! "bad file name: status 0" 0 status)
  (check! "bad file name: warning" (contains? err "Foo.tsv: not a group file name"))
  (check! "bad file name: skipped" (not (contains? out "Group Foo")))
  (check! "other file still reported" (contains? out "## Group z")))

(setup! (string-append "rm -f " out-dir "/*.tsv"))
(let-values ([(status out err) (report env "all")])
  (check-equal! "all with no files: status 2" 2 status))

;;; The single samples (BS, RS) are skipped

;; A BS row with i, an RS row with i.
(define (bs-row group prog i)
  (tab-join (list "BS" group prog i "1.00" "0.50" "0.50" "1000" "-" "-" "-")))
(define (rs-row group prog mode i)
  (tab-join (list "RS" group prog mode i "2.00" "0.100" "5000")))

;; The same a and b files without and with samples, as new and as ref.
(define plain-a (append (hc-rows "vhc" "1" "-O1") (prog-rows "a" "a1" "1.000" "2.000")))
(define plain-b (prog-rows "b" "b1" "2.000" "1.000"))
(define (with-samples rows group prog)
  (append rows
          (list (bs-row group prog "1") (bs-row group prog "2")
                (rs-row group prog "norm" "0") (rs-row group prog "norm" "1"))))
(reset!)
(write-both! "a.tsv" plain-a plain-a)
(write-both! "b.tsv" plain-b plain-b)
(define plain-out
  (let-values ([(status out err) (report env-ref "all")]) out))
(write-both! "a.tsv" (with-samples plain-a "a" "a1") (with-samples plain-a "a" "a1"))
(write-both! "b.tsv" (with-samples plain-b "b" "b1") (with-samples plain-b "b" "b1"))
(let-values ([(status out err) (report env-ref "all")])
  (check-equal! "samples: status 0" 0 status)
  (check! "samples: a report" (contains? out "## Summary"))
  (check-equal! "samples: same output as without them" plain-out out))

;; A sample row with the wrong field count is a bad row.
(write-rows! (string-append out-dir "/a.tsv")
             (append plain-a (list (tab-join (list "BS" "a" "a1" "1" "1.00")))))
(let-values ([(status out err) (report env "a")])
  (check-equal! "short BS: status 1" 1 status)
  (check! "short BS: file and line"
          (contains? err (string-append out-dir "/a.tsv:6: bad row: BS with 5 fields"))))
(write-rows! (string-append ref-dir "/b.tsv")
             (append plain-b (list (string-append (rs-row "b" "b1" "norm" "1") "\tx"))))
(let-values ([(status out err) (report env-ref "b")])
  (check-equal! "long RS in a ref: status 1" 1 status)
  (check! "long RS in a ref: file and line"
          (contains? err (string-append ref-dir "/b.tsv:3: bad row: RS with 9 fields"))))

;; The committed group a reference (pre-T14: no samples) still reads,
;; alone and as its own ref.
(define ref-a "bench/results/2026-11-20")
(let-values ([(status out err) (report (string-append "BENCH_OUT=" ref-a) "a")])
  (check-equal! "2026-11-20: status 0" 0 status)
  (check! "2026-11-20: anna" (contains? out "| anna | slow | 3.700 |")))
(let-values ([(status out err)
              (report (string-append "BENCH_OUT=" ref-a " BENCH_REF=" ref-a) "a")])
  (check-equal! "2026-11-20 as ref: status 0" 0 status)
  (check! "2026-11-20 as ref: S and R 1.00"
          (contains? out "| anna | slow | 1.00 | 1.00 |  |")))
