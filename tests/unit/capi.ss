;;; (vhc backend capi): the C stub of a module's capi entries and
;;; foreign exports (Notes [capi stubs] and [Export stubs]). The text
;;; of tests/lower/capi.vcore, tests/codegen/capisys.vcore,
;;; tests/lower/fexports.vcore and the golden FFI.vcore (capi entries
;;; and exports) against goldens, the C types, and no stub without
;;; entries. When cc is on PATH: vhc-backend compile writes Capisys's
;;; stub, cc accepts it and builds it into a .so, and its wrappers run
;;; through foreign-call, alone and from Capisys's own .so. cc accepts
;;; the export stubs too, FFI's builds into a .so with the seed, and
;;; an export called before its slot is filled exits 1 with a message.
;;; UPDATE_GOLDEN=1 rewrites the goldens.
(import (chezscheme) (tests harness) (tests unit-util) (tests iface-stubs)
        (vhc std)
        (vhc backend capi)
        (only (vhc runtime ffi) foreign-call)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types ir) ir:))

(define work (string-append (current-directory) "/build/test-capi"))
(system (string-append "rm -rf " work " && mkdir -p " work))

(define update? (equal? (getenv "UPDATE_GOLDEN") "1"))

;; Checks text against the golden file path, or rewrites it.
(define (golden! what path text)
  (if update?
      (call-with-output-file path (lambda (p) (display text p)) 'replace)
      (check-equal! what (slurp path) text)))

;; The stub text of the fixture path, lowered against stub ifaces.
(define (stub-of path)
  (capi-stub-text (lower-with-stubs (read-vcore path))))

(define capi-golden "tests/codegen/Capi.capi.c.golden")
(define capisys-golden "tests/codegen/Capisys.capi.c.golden")
(define fexports-golden "tests/codegen/Fexports.capi.c.golden")
(define ffi-golden "tests/codegen/FFI.capi.c.golden")
(define ffi-vcore "tests/core/golden/main/FFI.vcore")

;;; The text

(golden! "Capi: the stub" capi-golden (stub-of "tests/lower/capi.vcore"))
(golden! "Capisys: the stub" capisys-golden (stub-of "tests/codegen/capisys.vcore"))
(golden! "Fexports: the stub" fexports-golden (stub-of "tests/lower/fexports.vcore"))
(golden! "FFI: the stub" ffi-golden (stub-of ffi-vcore))
(check-equal! "no entries, no stub" #f (stub-of "tests/codegen/funs.vcore"))

;; FFI has both: stdlib.h before the capi headers, the errorBelch
;; prototype after them, the wrappers before the export stubs.
(let* ([lines (split-lines (stub-of ffi-vcore))]
       [pos (lambda (prefix)
              (let loop ([ls lines] [i 0])
                (cond
                  [(null? ls) -1]
                  [(starts-with? (car ls) prefix) i]
                  [else (loop (cdr ls) (+ i 1))])))])
  (check-equal! "FFI: the prelude and the order"
                '(#t #t #t #t)
                (list (< (pos "#include <stdint.h>") (pos "#include <stdlib.h>"))
                      (< (pos "#include <stdlib.h>") (pos "#include \""))
                      (< (pos "#include \"") (pos "void errorBelch("))
                      (< (pos "double vhc_capi_main_FFI_")
                         (pos "int32_t (*vhc_export_")))))

;;; C types

(check-equal! "C types"
              '("int64_t" "int8_t" "int16_t" "int32_t" "int64_t" "uint64_t" "uint8_t"
                "uint16_t" "uint32_t" "uint64_t" "void *" "void *" "float" "double")
              (map capi-c-type
                   (list core:int core:int8 core:int16 core:int32 core:int64 core:word
                         core:word8 core:word16 core:word32 core:word64 core:addr
                         core:unlifted core:float core:double)))
(check-error! "C type of lifted" (lambda () (capi-c-type core:lifted)))
(check-equal! "C types of an export" '("int32_t" "int64_t")
              (map ctype-c-type (list (ir:make-c_rep core:int32) ir:c_bool)))
(check-error! "C type of zero" (lambda () (capi-c-type core:zero)))

;;; Headers and labels

(check! "header ok" (capi-header-ok? "sys/stat.h"))
(check! "header with a space ok" (capi-header-ok? "my header.h"))
(check! "empty header" (not (capi-header-ok? "")))
(check! "header with a quote" (not (capi-header-ok? "a\"b.h")))
(check! "header with a backslash" (not (capi-header-ok? "a\\b.h")))
(check! "header with a LF" (not (capi-header-ok? "a\nb.h")))
(check! "header not ASCII" (not (capi-header-ok? "\xe9;.h")))
(check! "C identifier" (c-identifier? "S_ISDIR"))
(check! "C identifier with _ first" (c-identifier? "_x1"))
(check! "not a C identifier: digit first" (not (c-identifier? "1x")))
(check! "not a C identifier: empty" (not (c-identifier? "")))
(check! "not a C identifier: &" (not (c-identifier? "&x")))
(check! "reserved: vhc_capi_" (reserved-c-name? "vhc_capi_main_M_0"))
(check! "reserved: vhc_export_" (reserved-c-name? "vhc_export_main_M_0"))
(check! "not reserved: vhc_" (not (reserved-c-name? "vhc_x")))
(check! "not reserved: short" (not (reserved-c-name? "vhc")))

;;; With cc: compile, load and call

(define cc? (zero? (system "command -v cc >/dev/null 2>&1")))

(define (cc-part!)
  (let* ([stubs (string-append work "/stubs")]
         [out (string-append work "/out")]
         [src (string-append (current-directory) "/tests/codegen/capisys.vcore")]
         [stub (string-append out "/main/Capisys.capi.c")]
         [lib (string-append work "/libcapisys.so")]
         [log-file (string-append work "/cc.log")])
    (write-stub-ifaces! stubs (list (read-vcore src)))
    (let-values ([(status o e)
                  (run-capture (string-append "timeout 120 " (scheme-bin)
                                              " --script bin/vhc-backend compile"
                                              " --out " out
                                              " --iface-dir " stubs " " src))])
      (check-equal! "cc: compile status 0" 0 status)
      (check-equal! "cc: compile stderr" "" e))
    (check-equal! "cc: the stub written is the golden"
                  (slurp capisys-golden) (slurp stub))
    (check-equal! "cc: -fsyntax-only" 0
                  (system (string-append "cc -fsyntax-only " stub " >" log-file " 2>&1")))
    (check-equal! "cc: the .so" 0
                  (system (string-append "cc -shared -fPIC -o " lib " " stub
                                         " >>" log-file " 2>&1")))
    (load-shared-object lib)
    (let ([is-dir (foreign-call "vhc_capi_main_Capisys_2" '(word32) 'int32)]
          [seek-end (foreign-call "vhc_capi_main_Capisys_3" '() 'int32)])
      (check-equal! "cc: S_ISDIR of a dir" 1 (is-dir #o040000))
      (check-equal! "cc: S_ISDIR of a file" 0 (is-dir #o100000))
      (check-equal! "cc: SEEK_END" 2 (seek-end)))
    ;; Capisys's own .so calls the same stubs: lowering, codegen and
    ;; the stub agree on the ABI.
    (load (string-append out "/main/Capisys.so"))
    (check-equal! "cc: Capisys.isDir of a dir" 1
                  ((top-level-value 'main:Capisys.isDir) #o040000))
    (check-equal! "cc: Capisys.isDir of a file" 0
                  ((top-level-value 'main:Capisys.isDir) #o100000))
    (check-equal! "cc: Capisys.seekEnd" 2 ((top-level-value 'main:Capisys.seekEnd) 0))))

;; The export stubs: cc accepts Fexports's and FFI's; FFI's builds
;; into a .so with the seed (errorBelch is the seed's). In a fresh
;; process, vhc_twice called before its slot is filled exits 1 with
;; the message, no program name before it.
(define (cc-export-part!)
  (let* ([dir (string-append work "/exports")]
         [native (string-append dir "/native")]
         [seed (string-append native "/libvhcrts.so")]
         [fexports-c (string-append dir "/Fexports.capi.c")]
         [ffi-c (string-append dir "/FFI.capi.c")]
         [lib (string-append dir "/libffi.so")]
         [log-file (string-append dir "/cc.log")]
         [script (string-append dir "/c10.ss")]
         [native-lib (lambda (what args)
                       (let-values ([(st o e)
                                     (run-capture
                                      (string-append "timeout -s KILL 60"
                                                     " sh tools/native-lib.sh " args))])
                         (check-equal! what '(0 "") (list st e))))])
    (system (string-append "mkdir -p " native))
    (call-with-output-file fexports-c
      (lambda (p) (display (stub-of "tests/lower/fexports.vcore") p)) 'replace)
    (call-with-output-file ffi-c (lambda (p) (display (stub-of ffi-vcore) p)) 'replace)
    (check-equal! "cc: Fexports's stub, -fsyntax-only -Wall" '(0 "")
                  (call-with-values
                   (lambda () (run-capture (string-append "cc -fsyntax-only -Wall "
                                                          fexports-c " 2>&1")))
                   (lambda (st o e) (list st o))))
    (check-equal! "cc: FFI's stub, -fsyntax-only -Wall" '(0 "")
                  (call-with-values
                   (lambda () (run-capture (string-append "cc -fsyntax-only -Wall "
                                                          ffi-c " 2>&1")))
                   (lambda (st o e) (list st o))))
    (native-lib "cc: the seed" (string-append "seed -o " seed))
    (native-lib "cc: FFI's .so with the seed"
                (string-append "lib --seed " seed " -o " lib " " ffi-c))
    (call-with-output-file script
      (lambda (p)
        (write `(load-shared-object ,lib) p)
        (newline p)
        (write '((foreign-procedure "vhc_twice" (integer-32) integer-32) 3) p)
        (newline p)
        (write '(display "returned") p))
      'replace)
    (let-values ([(st o e) (run-capture (string-append "timeout 60 " (scheme-bin)
                                                       " --script " script))])
      (check-equal! "cc: an export before its slot is filled"
                    (list 1 "" (string-append "vhc_twice: foreign export called before"
                                              " the Haskell side is loaded\n"))
                    (list st o e)))))

(if cc?
    (begin (cc-part!) (cc-export-part!))
    (printf "capi: no cc on PATH, C compile tests skipped\n"))
