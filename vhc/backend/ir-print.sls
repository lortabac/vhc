;;; The IR printer (spec §7.3): an IR term as text. The IR lint's
;;; messages, vhc-backend compile --dump-ir and the tests use it. Core
;;; fields are written by (vhc core print).
(library (vhc backend ir-print)
  (export
    ;; Modules
    print-ir-module for-each-ir-line
    ;; One printer per IR type
    print-ir-var print-ir-atom print-ir-rhs print-ir-expr print-ir-alt
    print-ir-jbind print-ir-top print-ir-capi print-ir-fexport)
  (import (chezscheme)
          (vhc match)
          (only (vhc core text) put-int! put-string-atom! put-bool! put-bytes!)
          (only (vhc core print) print-name print-rep print-literal print-altcon
                print-conv print-safety print-target)
          (prefix (ychr ground-types ir) ir:))

  #| Note [IR text]

  A term is written as its head and its fields, in ir.chr's order, as
  Core's text is: (top (var (e "main" "Tail" "ident") lifted #t) (fun
  …)). A list field is (X …), a bool #t or #f, a nullary constructor
  its name (void, no_effect). Core values (names, reps, literals,
  altcons, the foreign enums) are Core's text, so a tuple rep is
  (tuple zero double). The text reads back with read.

  A module is a line (module UNIT MODULE LEVEL), a line (str INDEX
  BYTES) per strings entry, a line (capi K LABEL HEADER ISFUN (REP …)
  RES) per capi entry (HEADER and RES #f when missing), a line
  (fexport K CNAME (CTYPE …) RES IO BNDR) per foreign export (a
  CTYPE is a rep, or bool; RES is a CTYPE, or #f for void), then a
  line per top. Its exports and decls are left out: they are the
  vcore's, unchanged. There is no format line: the text is for
  people, not a stable format.
  vhc-backend compile --dump-ir prints it, each line laid out by
  pretty-entry of (vhc core pretty).

  The printers write to a port, as print-T in (vhc core print), and
  have no ! for the same reason (Note [One printer per schema type]
  there).
  |#

  ;;; Helpers

  (define (open-form! out head)
    (put-char out #\()
    (put-string out head))

  (define (close! out)
    (put-char out #\)))

  ;; A space, then x written with print-x.
  (define (field out print-x x)
    (put-char out #\space)
    (print-x out x))

  ;; A space, then (X …), each X written with print-x.
  (define (list-field out print-x xs)
    (put-string out " (")
    (unless (null? xs)
      (print-x out (car xs))
      (for-each (lambda (x) (field out print-x x)) (cdr xs)))
    (close! out))

  ;;; Modules

  ;; Writes the IR module m to out, one line per form, each with its LF
  ;; (Note [IR text]).
  (define (print-ir-module out m)
    (for-each-ir-line (lambda (line)
                        (put-string out line)
                        (newline out))
                      m))

  ;; Calls (f line) on each line of the text of the IR module m, in
  ;; order, with no LF. --dump-ir lays out each one.
  (define (for-each-ir-line f m)
    (f (line-text (lambda (out)
                    (open-form! out "module")
                    (field out put-string-atom! (ir:module-unit m))
                    (field out put-string-atom! (ir:module-module m))
                    (field out put-int! (ir:module-level m))
                    (close! out))))
    (let loop ([bvs (ir:module-strings m)] [i 0])
      (unless (null? bvs)
        (f (line-text (lambda (out)
                        (open-form! out "str")
                        (field out put-int! i)
                        (field out put-bytes! (car bvs))
                        (close! out))))
        (loop (cdr bvs) (+ i 1))))
    (for-each (lambda (x k) (f (line-text (lambda (out) (print-ir-capi out x k)))))
              (ir:module-capis m)
              (iota (length (ir:module-capis m))))
    (for-each (lambda (x k) (f (line-text (lambda (out) (print-ir-fexport out x k)))))
              (ir:module-fexports m)
              (iota (length (ir:module-fexports m))))
    (for-each (lambda (t) (f (line-text (lambda (out) (print-ir-top out t)))))
              (ir:module-binds m)))

  ;; Writes capi entry x, number k.
  (define (print-ir-capi out x k)
    (open-form! out "capi")
    (field out put-int! k)
    (field out put-string-atom! (ir:capi_entry-label x))
    (let ([h (ir:capi_entry-header x)])
      (if h
          (field out put-string-atom! h)
          (field out put-bool! #f)))
    (field out put-bool! (ir:capi_entry-isfun x))
    (list-field out print-rep (ir:capi_entry-args x))
    (let ([r (ir:capi_entry-res x)])
      (if r
          (field out print-rep r)
          (field out put-bool! #f)))
    (close! out))

  ;; Writes foreign export x, number k.
  (define (print-ir-fexport out x k)
    (open-form! out "fexport")
    (field out put-int! k)
    (field out put-string-atom! (ir:fexport_entry-cname x))
    (list-field out print-ctype (ir:fexport_entry-args x))
    (let ([r (ir:fexport_entry-res x)])
      (if r
          (field out print-ctype r)
          (field out put-bool! #f)))
    (field out put-bool! (ir:fexport_entry-io x))
    (field out print-ir-var (ir:fexport_entry-bndr x))
    (close! out))

  ;; A C type of a foreign export: its rep, or bool.
  (define (print-ctype out t)
    (match t
      [(ir:c_rep r) (print-rep out r)]
      [(ir:c_bool) (put-string out "bool")]))

  ;; The text that put! writes.
  (define (line-text put!)
    (call-with-string-output-port put!))

  ;;; Terms

  ;; The printers below: (print-ir-T out x) writes the IR term x of
  ;; type T to out, with no LF. See Note [IR text].

  (define (print-ir-var out x)
    (match x
      [(ir:var name rep evaluated?)
       (open-form! out "var")
       (field out print-name name)
       (field out print-rep rep)
       (field out put-bool! evaluated?)
       (close! out)]))

  (define (print-ir-atom out x)
    (match x
      [(ir:use v)
       (open-form! out "use")
       (field out print-ir-var v)
       (close! out)]
      [(ir:lit l)
       (open-form! out "lit")
       (field out print-literal l)
       (close! out)]
      [(ir:str i)
       (open-form! out "str")
       (field out put-int! i)
       (close! out)]
      [(ir:void) (put-string out "void")]))

  (define (print-ir-rhs out x)
    (match x
      [(ir:fun ps body known?)
       (open-form! out "fun")
       (list-field out print-ir-var ps)
       (field out print-ir-expr body)
       (field out put-bool! known?)
       (close! out)]
      [(ir:thunk body)
       (open-form! out "thunk")
       (field out print-ir-expr body)
       (close! out)]
      [(ir:con name as)
       (open-form! out "con")
       (field out print-name name)
       (list-field out print-ir-atom as)
       (close! out)]
      [(ir:pap f as)
       (open-form! out "pap")
       (field out print-ir-var f)
       (list-field out print-ir-atom as)
       (close! out)]
      [(ir:string i)
       (open-form! out "string")
       (field out put-int! i)
       (close! out)]))

  (define (print-effect out x)
    (match x
      [(ir:no_effect) (put-string out "no_effect")]
      [(ir:can_fail) (put-string out "can_fail")]
      [(ir:throws_exception) (put-string out "throws_exception")]
      [(ir:read_write_effect) (put-string out "read_write_effect")]))

  (define (print-op out x)
    (match x
      [(ir:primop name)
       (open-form! out "primop")
       (field out put-string-atom! name)
       (close! out)]
      [(ir:foreign conv safety target args res)
       (open-form! out "foreign")
       (field out print-conv conv)
       (field out print-safety safety)
       (field out print-target target)
       (list-field out print-rep args)
       (field out print-rep res)
       (close! out)]))

  (define (print-ir-expr out x)
    (match x
      [(ir:atom a)
       (open-form! out "atom")
       (field out print-ir-atom a)
       (close! out)]
      [(ir:call f as)
       (open-form! out "call")
       (field out print-ir-var f)
       (list-field out print-ir-atom as)
       (close! out)]
      [(ir:apply f as)
       (open-form! out "apply")
       (field out print-ir-var f)
       (list-field out print-ir-atom as)
       (close! out)]
      [(ir:prim op as effect out-of-line?)
       (open-form! out "prim")
       (field out print-op op)
       (list-field out print-ir-atom as)
       (field out print-effect effect)
       (field out put-bool! out-of-line?)
       (close! out)]
      [(ir:let b rhs body)
       (open-form! out "let")
       (field out print-ir-var b)
       (field out print-ir-rhs rhs)
       (field out print-ir-expr body)
       (close! out)]
      [(ir:letrec bs body)
       (open-form! out "letrec")
       (list-field out print-bind bs)
       (field out print-ir-expr body)
       (close! out)]
      [(ir:eval b rhs body)
       (open-form! out "eval")
       (field out print-ir-var b)
       (field out print-ir-expr rhs)
       (field out print-ir-expr body)
       (close! out)]
      [(ir:case a alts)
       (open-form! out "case")
       (field out print-ir-atom a)
       (list-field out print-ir-alt alts)
       (close! out)]
      [(ir:join l ps rhs body)
       (open-form! out "join")
       (field out print-name l)
       (list-field out print-ir-var ps)
       (field out print-ir-expr rhs)
       (field out print-ir-expr body)
       (close! out)]
      [(ir:joinrec js body)
       (open-form! out "joinrec")
       (list-field out print-ir-jbind js)
       (field out print-ir-expr body)
       (close! out)]
      [(ir:jump l as)
       (open-form! out "jump")
       (field out print-name l)
       (list-field out print-ir-atom as)
       (close! out)]
      [(ir:values as)
       (open-form! out "values")
       (list-field out print-ir-atom as)
       (close! out)]
      [(ir:let-values bs rhs body)
       (open-form! out "let-values")
       (list-field out print-ir-var bs)
       (field out print-ir-expr rhs)
       (field out print-ir-expr body)
       (close! out)]))

  (define (print-bind out x)
    (match x
      [(ir:bind b rhs)
       (open-form! out "bind")
       (field out print-ir-var b)
       (field out print-ir-rhs rhs)
       (close! out)]))

  (define (print-ir-jbind out x)
    (match x
      [(ir:jbind l ps rhs)
       (open-form! out "jbind")
       (field out print-name l)
       (list-field out print-ir-var ps)
       (field out print-ir-expr rhs)
       (close! out)]))

  (define (print-ir-alt out x)
    (match x
      [(ir:alt con bs rhs)
       (open-form! out "alt")
       (field out print-altcon con)
       (list-field out print-ir-var bs)
       (field out print-ir-expr rhs)
       (close! out)]))

  (define (print-ir-top out x)
    (match x
      [(ir:top b rhs)
       (open-form! out "top")
       (field out print-ir-var b)
       (field out print-ir-rhs rhs)
       (close! out)])))
