;;; Types of (vhc std). Each export's comment in vhc/std.sls gives the
;;; same type. Format: Note [Signature tables] in (checker sigs).
(signatures (vhc std)
  ;; Pairs
  (pair (a b) -> (pair a b))
  (fst ((pair a b)) -> a)
  (snd ((pair a b)) -> b)
  ;; Optional values
  (some (a) -> (opt a))
  (none : (opt a))
  (some? ((opt a)) -> bool)
  (hashtable-lookup ((hashtable k v) k) -> (opt v))
  ;; Escape hatch
  (unsafe-cast (a) -> b)
  ;; Reading data
  (datum-symbol (datum) -> (opt symbol))
  (datum-number (datum) -> (opt number))
  (datum-string (datum) -> (opt string))
  (datum-char (datum) -> (opt char))
  (datum-pair (datum) -> (opt (pair datum datum)))
  (datum-vector (datum) -> (opt (vector datum)))
  (datum-annotation (datum) -> (opt annotation))
  (datum-null? (datum) -> bool)
  (datum-true? (datum) -> bool)
  (datum-false? (datum) -> bool)
  ;; Ports
  (get-char-opt (textual_port) -> (opt char))
  (lookahead-char-opt (textual_port) -> (opt char))
  (get-line-opt (textual_port) -> (opt string))
  (get-u8-opt (binary_port) -> (opt number))
  (get-datum/eof (textual_port) -> datum)
  (eof-datum? (datum) -> bool)
  (get-annotated-datum-opt (textual_port sfd number) -> (values (opt annotation) number))
  (read-file->string (string) -> string)
  (read-file->bytevector (string) -> bytevector)
  (call-with-binary-input-file (string (fun (binary_port) a)) -> a)
  (call-with-binary-output-file (string (fun (binary_port) a)) -> a)
  (bytevector->string/strict (bytevector string) -> string)
  ;; Files
  (ensure-directory! (string) -> void)
  ;; The running Chez
  (library-imports ((list symbol)) -> (list (list symbol)))
  (self-executable-path () -> (opt string))
  ;; Source positions
  (lexical-error-position (condition) -> (opt number))
  (path->sfd (string) -> sfd))
