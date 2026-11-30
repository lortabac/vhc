;;; The YCHR pin test (spec §12, D26): code-explorer/ychr-commit holds the
;;; YCHR commit the explorer was checked against, and it must be the same
;;; commit as tools/ychr-commit. It fails when the two differ, when one of
;;; the files is not there, and when one of them is empty.
;;;
;;; No YCHR sources are needed, and only a pin change makes it fail. It reads
;;; the files from the repo root, where make runs.
;;;
;;; Everything is local to the let: run.ss loads every test file into one
;;; process, so a top-level define here would shadow another file's.
(import (chezscheme) (code-explorer tests harness) (vhc std))

(let ()

  ;;; Reading a pin

  ;; The two files.
  (define vhc-pin-file "tools/ychr-commit")
  (define explorer-pin-file "code-explorer/ychr-commit")

  ;; Is c a space, a tab or a line end? A pin is one commit and a newline;
  ;; anything else around it is noise.
  (define (blank? c)
    (some? (memv c '(#\space #\tab #\return #\newline #\page))))

  ;; Where str's first non-blank is, counting from start. The length when
  ;; there is none.
  (define (skip-blanks str start)
    (let ([len (string-length str)])
      (if (and (< start len) (blank? (string-ref str start)))
          (skip-blanks str (+ start 1))
          start)))

  ;; The index after str's last non-blank, starting the count at end.
  (define (drop-blanks str end)
    (if (and (> end 0) (blank? (string-ref str (- end 1))))
        (drop-blanks str (- end 1))
        end))

  ;; str without its leading and trailing blanks. A file of blanks gives "".
  (define (trim str)
    (let* ([start (skip-blanks str 0)]
           [end (drop-blanks str (string-length str))])
      (if (>= end start) (substring str start end) "")))

  ;; The commit in path, trimmed, or a note that the file is not there. The
  ;; note is a string too, so one check reports both a wrong pin and a
  ;; missing file. Whitespace around a commit is no failure.
  (define (commit-in path)
    (if (file-regular? path)
        (trim (read-file->string path))
        (string-append "<no file " path ">")))

  (define pin (commit-in vhc-pin-file))
  (define explorer-commit (commit-in explorer-pin-file))

  ;;; The checks

  ;; A blank pin compares equal to a blank one, so the check below alone
  ;; could pass while comparing nothing. Each file must hold a commit.
  (check! (string-append "pin: " vhc-pin-file " holds a commit")
          (not (string=? pin "")))
  (check! (string-append "pin: " explorer-pin-file " holds a commit")
          (not (string=? explorer-commit "")))

  (check-equal! "pin: the explorer's YCHR commit matches the pin"
                pin explorer-commit)

  ;; A failed run says how to fix it.
  (unless (string=? pin explorer-commit)
    (printf "pin: expected is ~a, got is ~a\n" vhc-pin-file explorer-pin-file)
    (printf "pin: to fix it, check YCHR's changes to the syntax, the name\n")
    (printf "pin: rules and libraries/*.chr, update the explorer, then update\n")
    (printf "pin: ~a (D26)\n" explorer-pin-file)))
