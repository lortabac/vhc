;;; The anchor of a definition and of an export-list name (spec §4.4, D32):
;;; `def:` or `exp:`, the name with every unsafe character as %HH, and the
;;; `:2`, `:3` of a repeat. One scheme for both languages — a Scheme
;;; definition and a YCHR declaration are anchored by the same two functions,
;;; and a copy is the one thing that would let them drift apart (§10,
;;; "shared parts kept apart").
;;;
;;; Nothing here reads a file or keeps a count: the caller counts the
;;; declarations of one anchor base, in file order, and passes 1 for the
;;; first. See Note [Why % is encoded too].
(library (code-explorer anchor)
  (export
    ;; The two anchors
    def-anchor exp-anchor)
  (import (chezscheme) (vhc std))

  #| Note [Why % is encoded too]

  The safe set is A-Z a-z 0-9 and ! $ % & * + - . / < = > ? @ ^ _ ~ (G2),
  but `%` is encoded anyway: G2 keeps it, and then a name that holds
  `%3A` would give the anchor of a name that holds `:`. Encoding it too
  makes the mapping injective, and D32 records the change.

  `encode-char` writes one %HH per UTF-8 byte, upper case, so a name
  outside ASCII has an anchor a URL can hold and a page can compare.
  |#

  ;;; The anchors

  ;; The anchor of the n-th declaration of a name (spec §4.4, G2): `def:`,
  ;; the name encoded, and `:N` from the second on. n is 1-based and counts
  ;; the declarations of this same anchor base, in file order (D32).
  (define (def-anchor name n)
    (anchored "def:" name n))

  ;; The same for a name an export list holds and the file does not define
  ;; (§4.4, §5.4): `exp:`, the name encoded, and `:N` from the second on.
  (define (exp-anchor name n)
    (anchored "exp:" name n))

  ;; The prefix, the name as an anchor holds it, and the suffix of a repeat.
  ;; The base is the whole string before the suffix, so `def:top` and
  ;; `def:top/2` never count each other's declarations.
  (define (anchored prefix name n)
    (let ([base (string-append prefix (encode-name name))])
      (if (= n 1) base (string-append base ":" (number->string n)))))

  ;;; The name as an anchor holds it

  ;; The name with every unsafe character as %HH, upper case, one %HH per
  ;; UTF-8 byte. The rest of an anchor's spelling is the caller's: G2's
  ;; safe set does not depend on what is being anchored.
  (define (encode-name name)
    (let-values ([(port done) (open-string-output-port)])
      (let ([len (string-length name)])
        (let loop ([i 0])
          (unless (= i len)
            (let ([ch (string-ref name i)])
              (if (anchor-char? ch)
                  (put-string port (string ch))
                  (encode-char port ch)))
            (loop (+ i 1)))))
      (done)))

  ;; Is ch kept as it is in an anchor (G2)? Not `%`, the one character of the
  ;; safe set that is encoded anyway (Note [Why % is encoded too]).
  (define (anchor-char? ch)
    (or (and (char>=? ch #\a) (char<=? ch #\z))
        (and (char>=? ch #\A) (char<=? ch #\Z))
        (and (char>=? ch #\0) (char<=? ch #\9))
        (some? (memv ch (list #\! #\$ #\& #\* #\+ #\- #\. #\/ #\< #\= #\>
                              #\? #\@ #\^ #\_ #\~)))))

  ;; One character, as %HH per byte of its UTF-8 encoding, to port.
  (define (encode-char port ch)
    (let ([bytes (string->utf8 (string ch))])
      (let ([len (bytevector-length bytes)])
        (let loop ([i 0])
          (unless (= i len)
            (put-string port "%")
            (put-string port (hex-byte (bytevector-u8-ref bytes i)))
            (loop (+ i 1)))))))

  ;; One byte as two upper-case hex digits.
  (define (hex-byte byte)
    (string (hex-digit (quotient byte 16)) (hex-digit (remainder byte 16))))

  ;; The digit of a value below 16.
  (define (hex-digit n)
    (if (< n 10)
        (integer->char (+ (char->integer #\0) n))
        (integer->char (+ (char->integer #\A) (- n 10))))))
