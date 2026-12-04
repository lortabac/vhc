;;; Stub interfaces for the tests (S04.T06b). compile needs a .vbi
;;; for each module a file imports (Note [Interface search] in (vhc
;;; backend imports)), and the test corpus imports ghc-internal
;;; modules that are never compiled. A stub is built from the
;;; importers' own view: their extids and extdecls.
;;;
;;; - a vanilla or classop extid gives a binder: caf, or unlifted when
;;;   its rep is not lifted, with the extid's rep;
;;; - a data, newtype, class or prim extdecl gives its tycon
;;;   (decl->tycon);
;;; - every module needed-modules names gets one, even with nothing in
;;;   it (a module seen only through workers).
;;; Merged over the files; two files that disagree are an error.
;;; With every imported value a caf, lowering is what it was before
;;; T06b.
(library (tests iface-stubs)
  (export stub-ifaces write-stub-ifaces! stub-imports stub-imports-with
          lower-with-stubs try-lower-with-stubs lower-env-with-stubs
          lint-env-with-stubs
          ;; Shared by the backend tests
          read-vcore golden-file)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (only (vhc core read) read-core-file)
          (only (vhc backend iface) write-iface! print-iface)
          (only (vhc backend names) iface-path unit-dir)
          (only (vhc backend core-iface) decl->tycon decl-name)
          (vhc backend imports)
          (only (vhc backend lower) lower-vcore try-lower-vcore)
          (only (vhc backend lower-env) make-lower-env)
          (only (vhc backend ir-lint) vcore->lint-env)
          (only (vhc backend statics) float-statics)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:)
          (prefix (ychr ground-types iface) iface:))

  ;; One stub being built: its unit, module, and binders and tycons by
  ;; occ.
  (define-record-type stub
    (fields unit module binders tycons)
    (sealed #t))

  ;; The stub ifaces of the modules the vcores import, sorted by unit
  ;; then module.
  (define (stub-ifaces vcores)
    (let ([table (make-hashtable string-hash string=?)])
      (for-each (lambda (v) (add-vcore! table v)) vcores)
      (list-sort (lambda (a b)
                   (or (string<? (iface:iface-unit a) (iface:iface-unit b))
                       (and (string=? (iface:iface-unit a) (iface:iface-unit b))
                            (string<? (iface:iface-module a) (iface:iface-module b)))))
                 (map stub->iface (vector->list (hashtable-values table))))))

  (define (key unit mname) (string-append unit "\x0;" mname))

  (define (add-vcore! table v)
    (for-each (lambda (n)
                (let ([k (key (need-unit n) (need-module n))])
                  (unless (hashtable-contains? table k)
                    (hashtable-set! table k
                                    (make-stub (need-unit n) (need-module n)
                                               (make-hashtable string-hash string=?)
                                               (make-hashtable string-hash string=?))))))
              (needed-modules v))
    (for-each (lambda (x)
                (let ([s (stub-of table (core:extid-name x))])
                  (when (and s (value-kind? (core:extid-kind x)))
                    (add-entry! (stub-binders s) (e-occ (core:extid-name x))
                                (extid-binder x) binder-text))))
              (cf:vcore-extids v))
    (for-each (lambda (x)
                (let ([t (decl->tycon (core:extdecl-decl x))])
                  (when t
                    (let ([s (stub-of table (decl-name (core:extdecl-decl x)))])
                      (when s
                        (add-entry! (stub-tycons s) (iface:tycon-occ t) t tycon-text))))))
              (cf:vcore-extdecls v)))

  (define (stub-of table name)
    (match name
      [(core:e u m _) (hashtable-lookup table (key u m))]
      [(core:l _ _) #f]))

  (define (value-kind? k)
    (or (core:vanilla? k) (core:classop? k)))

  (define (extid-binder x)
    (let ([rep (core:extid-rep x)])
      (iface:make-binder (e-occ (core:extid-name x))
                         (if (core:lifted? rep) iface:caf iface:unlifted)
                         rep #t)))

  ;; Puts x in table under occ. One already there must print the same.
  (define (add-entry! table occ x text)
    (let ([old (hashtable-lookup table occ)])
      (cond
        [(not old) (hashtable-set! table occ x)]
        [(string=? (text old) (text x)) (void)]
        [else (error 'add-entry! "stubs disagree" occ (text old) (text x))])))

  ;; The print-iface line of a binder or a tycon.
  (define (binder-text b) (entry-text (list b) '()))
  (define (tycon-text t) (entry-text '() (list t)))
  (define (entry-text bs ts)
    (call-with-string-output-port
     (lambda (out) (print-iface out (iface:make-iface "u" "M" 0 0 0 bs ts '() '() #f)))))

  (define (stub->iface s)
    (iface:make-iface (stub-unit s) (stub-module s) 0 0 0
                      (list-sort (lambda (a b)
                                   (string<? (iface:binder-occ a) (iface:binder-occ b)))
                                 (vector->list (hashtable-values (stub-binders s))))
                      (list-sort (lambda (a b)
                                   (string<? (iface:tycon-occ a) (iface:tycon-occ b)))
                                 (vector->list (hashtable-values (stub-tycons s))))
                      '() '() #f))

  (define (e-occ name)
    (match name
      [(core:e _ _ occ) occ]
      [(core:l occ _) occ]))

  ;; Writes the stub ifaces of the vcores under dir, as <dir>/<unit>/
  ;; <Module>.vbi. Returns dir.
  (define (write-stub-ifaces! dir vcores)
    (for-each (lambda (x)
                (ensure-directory! (unit-dir dir (iface:iface-unit x)))
                (write-iface! (iface-path dir (iface:iface-unit x) (iface:iface-module x))
                              x))
              (stub-ifaces vcores))
    dir)

  ;; The imports of v from its own stubs, with no file.
  (define (stub-imports v)
    (ifaces->imports v "stubs" (stub-ifaces (list v))))

  ;; The imports of v from its own stubs, but each of the ifaces in
  ;; place of the stub of its module (a real one, for imported funs).
  (define (stub-imports-with v ifaces)
    (ifaces->imports v "stubs"
                     (append ifaces
                             (filter (lambda (s)
                                       (not (exists (lambda (x) (same-module? s x))
                                                    ifaces)))
                                     (stub-ifaces (list v))))))

  (define (same-module? a b)
    (and (string=? (iface:iface-unit a) (iface:iface-unit b))
         (string=? (iface:iface-module a) (iface:iface-module b))))

  ;; The vcore at path, which must read, with its static forms floated
  ;; as compile does (Note [Static forms] in (vhc backend statics)). Not
  ;; in (tests unit-util): that one is built for the portable runtime
  ;; pass too, which has no Core reader.
  (define (read-vcore path)
    (let-values ([(v diags) (read-core-file path)])
      (unless v (error 'read-vcore "does not read" path))
      (let-values ([(fv origins) (float-statics v)])
        fv)))

  ;; The path of the golden Core file of main module m.
  (define (golden-file m) (string-append "tests/core/golden/main/" m ".vcore"))

  ;; Lowering, the lint env and the lower env of v against its stubs.
  (define (lower-with-stubs v) (lower-vcore v (stub-imports v)))
  (define (try-lower-with-stubs v) (try-lower-vcore v (stub-imports v)))
  (define (lower-env-with-stubs v) (make-lower-env v (stub-imports v)))
  (define (lint-env-with-stubs v) (vcore->lint-env v (stub-imports v))))
