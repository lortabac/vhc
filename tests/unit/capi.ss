;;; (vhc backend capi): the C stub of a module's capi entries (Note
;;; [capi stubs]). The text of tests/lower/capi.vcore and
;;; tests/codegen/capisys.vcore against goldens, the C types, and no
;;; stub without entries. When cc is on PATH: vhc-backend compile
;;; writes Capisys's stub, cc accepts it and builds it into a .so, and
;;; its wrappers run through foreign-call, alone and from Capisys's own
;;; .so. UPDATE_GOLDEN=1 rewrites the goldens.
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

;;; The text

(golden! "Capi: the stub" capi-golden (stub-of "tests/lower/capi.vcore"))
(golden! "Capisys: the stub" capisys-golden (stub-of "tests/codegen/capisys.vcore"))
(check-equal! "no entries, no stub" #f (stub-of "tests/codegen/funs.vcore"))

;;; C types

(check-equal! "C types"
              '("int64_t" "int8_t" "int16_t" "int32_t" "int64_t" "uint64_t" "uint8_t"
                "uint16_t" "uint32_t" "uint64_t" "void *" "void *" "float" "double")
              (map capi-c-type
                   (list core:int core:int8 core:int16 core:int32 core:int64 core:word
                         core:word8 core:word16 core:word32 core:word64 core:addr
                         core:unlifted core:float core:double)))
(check-error! "C type of lifted" (lambda () (capi-c-type core:lifted)))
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

(if cc?
    (cc-part!)
    (printf "capi: no cc on PATH, C compile tests skipped\n"))
