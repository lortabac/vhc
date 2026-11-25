;;; tools/bench-report.awk and the report verb of tools/bench-suite.sh:
;;; the tables (BENCH_MODE files too), S and R and their geometric means,
;;; the R > 5 flag, the target line and why it fails, n/a and missing, the
;;; hc lines and warnings, GROUP=all and the errors (missing group file or
;;; ref dir, a bad row in a new or ref file, PROGS), the BS and RS rows
;;; (skipped), the compile-only table and its S with the small flag,
;;; hc_s and S_with_cabal (D190), and the committed 2026-11-20 files (byte for byte, tests/unit/data/
;;; bench-report/ has the output of the report before P/S04.T02).
;;; Hand-written TSV files with known numbers.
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

;; A compile-only program: its B row (cpu, rss and jn given), no R row.
(define (co-row group prog compile cpu rss jn)
  (tab-join (list "B" group prog compile cpu rss "-" "-" jn)))

;; str with each "(ref DIR):" as "(ref REF):" (DIR is an abs path).
(define (strip-ref str)
  (let ([i (index-of str "(ref ")])
    (if (not i)
        str
        (let* ([rest (substring str (+ i 5) (string-length str))]
               [j (index-of rest "):")])
          (if (not j)
              str
              (string-append (substring str 0 i) "(ref REF):"
                             (strip-ref (substring rest (+ j 2) (string-length rest)))))))))

;; The expected output in tests/unit/data/bench-report/.
(define (golden name) (slurp (string-append "tests/unit/data/bench-report/" name)))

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
             (list (b-row "a" "x" "1" "-" "-" "-")
                   (r-row "a" "x" "slow" "1" "1.000")))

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
  (check! "mode file: its row" (contains? out "| x | slow | 1.000 |")))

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
  (check-equal! "samples: same output as without them" plain-out out)
  (check-equal! "samples: same output as before T02"
                (golden "samples-ref.out") (strip-ref out)))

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
;; alone and as its own ref, with the same output as before T02.
(define ref-a "bench/results/2026-11-20")
(let-values ([(status out err) (report (string-append "BENCH_OUT=" ref-a) "a")])
  (check-equal! "2026-11-20: status 0" 0 status)
  (check! "2026-11-20: anna" (contains? out "| anna | slow | 3.700 |"))
  (check-equal! "2026-11-20: same as before T02" (golden "2026-11-20-a.out") out))
(let-values ([(status out err)
              (report (string-append "BENCH_OUT=" ref-a " BENCH_REF=" ref-a) "a")])
  (check-equal! "2026-11-20 as ref: status 0" 0 status)
  (check! "2026-11-20 as ref: S and R 1.00"
          (contains? out "| anna | slow | 1.00 | 1.00 |  |"))
  (check-equal! "2026-11-20 as ref: same as before T02"
                (golden "2026-11-20-a-ref.out") (strip-ref out)))

;;; cabal's own cost out of S (D190)

;; A 12-field B row: hc_s cabal_s probe_s at the end.
(define (b-row12 group prog compile noop hc cabal probe)
  (tab-join (list "B" group prog compile "1.000" "1000" noop "0.100" "-" hc cabal probe)))
;; A cabal program: its 12-field B row and its norm R row.
(define (cab-rows group prog compile hc rmi)
  (list (b-row12 group prog compile "0.500" hc
                 (number->string (- (string->number compile) (string->number hc))) "0.100")
        (r-row group prog "norm" compile rmi)))

;; b1: S 4 (hc 4/1), S_with_cabal 3 (6/2); b2: S 2 (4/2), S_with_cabal
;; 2 (6/3). S 2.83, S with cabal 2.45. R 1: target met.
(reset!)
(write-both! "b.tsv"
             (append (cab-rows "b" "b1" "2.000" "1.000" "1.000")
                     (cab-rows "b" "b2" "3.000" "2.000" "1.000"))
             (append (cab-rows "b" "b1" "6.000" "4.000" "1.000")
                     (cab-rows "b" "b2" "6.000" "4.000" "1.000")))
(let-values ([(status out err) (report env-ref "b")])
  (check-equal! "hc_s: status 0" 0 status)
  (check! "hc_s: run table columns"
          (contains? out (string-append "| rss_kb | hc_s | cabal_s | probe_s |\n"
                                        "|---|---|---|---|---|---|---|---|---|---|---|---|---|\n")))
  (check! "hc_s: b1 row"
          (contains? out "| 5000 | 1.000 | 1.000 | 0.100 |\n"))
  (check! "hc_s: ratio header" (contains? out "| prog | mode | S | R | flag | S_with_cabal |\n"))
  (check! "hc_s: b1 S from hc_s" (contains? out "| b1 | norm | 4.00 | 1.00 |  | 3.00 |\n"))
  (check! "hc_s: b2 S from hc_s" (contains? out "| b2 | norm | 2.00 | 1.00 |  | 2.00 |\n"))
  (check! "hc_s: S line" (contains? out "- S (geometric mean over group b): 2.83\n"))
  (check! "hc_s: S with cabal line"
          (contains? out "- S with cabal's own cost (before D190), information: 2.45\n"))
  (check! "hc_s: target from S" (contains? out "per program): met (S 2.83, R 1.00)")))

;; b3 only on the new side: its missing row has the S_with_cabal cell.
(write-rows! (string-append out-dir "/b.tsv")
             (append (cab-rows "b" "b1" "2.000" "1.000" "1.000")
                     (cab-rows "b" "b2" "3.000" "2.000" "1.000")
                     (cab-rows "b" "b3" "3.000" "2.000" "1.000")))
(let-values ([(status out err) (report env-ref "b")])
  (check! "hc_s: missing row, 6 cells"
          (contains? out "| b3 | norm | missing | missing |  | missing |\n")))
(write-rows! (string-append out-dir "/b.tsv")
             (append (cab-rows "b" "b1" "2.000" "1.000" "1.000")
                     (cab-rows "b" "b2" "3.000" "2.000" "1.000")))

;; A new row against a ref from before D190 (9 fields, a cabal build):
;; S n/a with a note, S_with_cabal still there.
(write-rows! (string-append ref-dir "/b.tsv")
             (list (b-row "b" "b1" "6.000" "0.500" "0.100" "-")
                   (r-row "b" "b1" "norm" "6.000" "1.000")))
(let-values ([(status out err) (report env-ref "b")])
  (check-equal! "old ref: status 0" 0 status)
  (check! "old ref: no bad row" (not (contains? err "bad row")))
  (check! "old ref: S n/a, S_with_cabal" (contains? out "| b1 | norm | n/a | 1.00 |  | 3.00 |\n"))
  (check! "old ref: the note"
          (contains? out "cabal build without hc_s (file from before D190): b/b1\n"))
  (check! "old ref: no S" (contains? out "- S: n/a (no group b ratios)\n"))
  (check! "old ref: S with cabal line"
          (contains? out "- S with cabal's own cost (before D190), information: 3.00\n")))

;; Not cabal builds: 12-field rows with - (and 14-field BS rows) give
;; the same report as the 9-field ones.
(define (dash12 row) (string-append row "\t-\t-\t-"))
(define a9 (append (prog-rows "a" "a1" "1.000" "2.000") (prog-rows "a" "a2" "2.000" "8.000")))
(define a9-ref (append (prog-rows "a" "a1" "2.000" "1.000") (prog-rows "a" "a2" "2.000" "1.000")))
(define (to12 rows)
  (map (lambda (r) (if (starts-with? r "B\t") (dash12 r) r)) rows))
(reset!)
(write-both! "a.tsv" a9 a9-ref)
(define a9-out (let-values ([(status out err) (report env-ref "a")]) out))
(write-both! "a.tsv"
             (append (to12 a9) (list (dash12 (bs-row "a" "a1" "1"))))
             (to12 a9-ref))
(let-values ([(status out err) (report env-ref "a")])
  (check-equal! "12 fields, not cabal: status 0" 0 status)
  (check-equal! "12 fields, not cabal: same report" a9-out out)
  (check! "12 fields, not cabal: no hc_s columns" (not (contains? out "hc_s"))))

;;; Compile only (group c, and smoke's compile-only program)

(define run-head "| prog | mode | compile_s | noop_s |")
(define co-head
  "| prog | compile_s | compile_cpu_s | compile_rss_kb | compile_jn_s |")

;; A mixed group: hello runs, co is compile only. In the ref, co2 has
;; an R row (another shape): missing. co3 is the other way round: it
;; runs, the ref is compile only.
(reset!)
(write-both! "smoke.tsv"
             (append (list (i-row "smoke" "co" "shape" "compile-only")
                           (co-row "smoke" "co" "2.000" "1.500" "90000" "1.200"))
                     (list (co-row "smoke" "co2" "2.000" "1.000" "1000" "-"))
                     (prog-rows "smoke" "co3" "1.000" "1.000")
                     (prog-rows "smoke" "hello" "1.000" "1.000"))
             (append (list (co-row "smoke" "co" "4.000" "3.000" "80000" "-"))
                     (prog-rows "smoke" "co2" "2.000" "1.000")
                     (list (co-row "smoke" "co3" "1.000" "1.000" "1000" "-"))
                     (prog-rows "smoke" "hello" "2.000" "1.000")))
(let-values ([(status out err) (report env "smoke")])
  (check-equal! "mixed: status 0" 0 status)
  (check! "mixed: run table has hello"
          (contains? out "| hello | norm | 1.000 | - | - | - | 2.000 "))
  (check! "mixed: co not in the run table" (not (contains? out "| co | - | 2.000 |")))
  (check! "mixed: run table, then the compile-only table"
          (let ([a (index-of out run-head)] [b (index-of out "Compile only:")])
            (and a b (< a b))))
  (check! "mixed: compile-only header" (contains? out co-head))
  (check! "mixed: co row" (contains? out "| co | 2.000 | 1.500 | 90000 | 1.200 |\n"))
  (check! "mixed: co2 row, - stays" (contains? out "| co2 | 2.000 | 1.000 | 1000 | - |\n"))
  (check! "mixed: hello not compile only" (not (contains? out "| hello | 1.000 | 1.000 |"))))
(let-values ([(status out err) (report env-ref "smoke")])
  (check-equal! "mixed with ref: status 0" 0 status)
  (check! "mixed with ref: hello S and R"
          (contains? out "| hello | norm | 2.00 | 1.00 |  |"))
  (check! "mixed with ref: S table" (contains? out "| prog | S | flag |"))
  (check! "mixed with ref: co S 2.00" (contains? out "| co | 2.00 |  |\n"))
  (check! "mixed with ref: co2 has R in the ref: missing"
          (contains? out "| co2 | missing |  |\n"))
  (check! "mixed with ref: co3 is compile only in the ref: missing"
          (contains? out "| co3 | norm | missing | missing |  |\n"))
  (check! "mixed with ref: missing note" (contains? out "means: smoke/co3, smoke/co2\n"))
  (check! "mixed with ref: no R for co" (not (contains? out "| co | 2.00 | n/a"))))

;; A compile-only program in group a: its S is shown, but a's S mean
;; is a1's alone (2.00, not 2.83 with aco's 4).
(reset!)
(write-both! "a.tsv"
             (append (prog-rows "a" "a1" "1.000" "1.000")
                     (list (co-row "a" "aco" "1.000" "1.000" "1000" "-")))
             (append (prog-rows "a" "a1" "2.000" "1.000")
                     (list (co-row "a" "aco" "4.000" "4.000" "1000" "-"))))
(let-values ([(status out err) (report env-ref "a")])
  (check-equal! "co in a: status 0" 0 status)
  (check! "co in a: its S shown" (contains? out "| aco | 4.00 |  |\n"))
  (check! "co in a: not in a's S mean"
          (contains? out "fixed costs (H10), not in the target: 2.00\n")))

;; Group c only: c1 S 3; c2 small new, c3 small ref, c4 not in the ref,
;; c5 only in the ref, c6 a - in the ref (n/a), c7 0.5 on both sides
;; (not small). S of c: (3 * 3 * 0.4 * 1)^(1/4) = 1.38.
(reset!)
(write-both! "c.tsv"
             (list (co-row "c" "c1" "2.000" "2.000" "1000" "-")
                   (co-row "c" "c2" "0.300" "0.300" "1000" "-")
                   (co-row "c" "c3" "1.000" "1.000" "1000" "-")
                   (co-row "c" "c4" "1.000" "1.000" "1000" "-")
                   (co-row "c" "c6" "1.000" "1.000" "1000" "-")
                   (co-row "c" "c7" "0.500" "0.500" "1000" "-"))
             (list (co-row "c" "c1" "6.000" "6.000" "1000" "-")
                   (co-row "c" "c2" "0.900" "0.900" "1000" "-")
                   (co-row "c" "c3" "0.400" "0.400" "1000" "-")
                   (co-row "c" "c5" "1.000" "1.000" "1000" "-")
                   (co-row "c" "c6" "-" "-" "1000" "-")
                   (co-row "c" "c7" "0.500" "0.500" "1000" "-")))
(let-values ([(status out err) (report env "c")])
  (check-equal! "c only: status 0" 0 status)
  (check! "c only: no run table" (not (contains? out run-head)))
  (check-equal! "c only: the whole table"
                (string-append
                 "## Group c\n\nCompile only:\n\n" co-head "\n|---|---|---|---|---|\n"
                 "| c1 | 2.000 | 2.000 | 1000 | - |\n"
                 "| c2 | 0.300 | 0.300 | 1000 | - |\n"
                 "| c3 | 1.000 | 1.000 | 1000 | - |\n"
                 "| c4 | 1.000 | 1.000 | 1000 | - |\n"
                 "| c6 | 1.000 | 1.000 | 1000 | - |\n"
                 "| c7 | 0.500 | 0.500 | 1000 | - |\n\n")
                out))
(let-values ([(status out err) (report env-ref "c")])
  (check-equal! "c with ref: status 0" 0 status)
  (check! "c with ref: no R table" (not (contains? out "| prog | mode | S | R |")))
  (check! "c with ref: c1 S 3.00" (contains? out "| c1 | 3.00 |  |\n"))
  (check! "c with ref: c2 small new" (contains? out "| c2 | 3.00 | small |\n"))
  (check! "c with ref: c3 small ref" (contains? out "| c3 | 0.40 | small |\n"))
  (check! "c with ref: c4 missing" (contains? out "| c4 | missing |  |\n"))
  (check! "c with ref: c6 n/a" (contains? out "| c6 | n/a |  |\n"))
  (check! "c with ref: 0.5 is not small" (contains? out "| c7 | 1.00 |  |\n"))
  (check! "c with ref: n/a note, S only"
          (contains? out "Left out of the means (n/a): c/c6 (S)\n"))
  (check! "c with ref: no R n/a" (not (contains? out "(R)")))
  (check! "c with ref: missing note" (contains? out "means: c/c4, c/c5\n"))
  (check! "c with ref: c's S is information"
          (contains? out "- Group c S, information only: 1.38\n"))
  (check! "c with ref: c not in the target line"
          (contains? out
                     (string-append "Target (S >= 2*max(R,1), R <= 5, and R <= 5 "
                                    "per program): not evaluated (needs S and R)\n"))))
