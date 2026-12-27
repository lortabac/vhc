;;; The primop libraries against the primop table (docs/runtime.md):
;;; each export is a table primop by Note [Primop names] in (vhc
;;; backend names), with the table's arity (State# args dropped) and
;;; result count. Only the prim: exports are checked: rts: entries and
;;; helpers (thread's records, control's reset-haskell-state!, ...)
;;; are skipped. Not an rt- test: it needs the backend, which the
;;; portable pass can't load.
(import (chezscheme) (tests harness)
        (vhc std)
        (vhc match)
        (vhc backend names)
        (vhc backend primops)
        (vhc runtime prims)
        (vhc runtime exception)
        (only (vhc runtime ffi) foreign-call)
        (only (vhc runtime mvar) prim:newMVar^ prim:putMVar^)
        (only (vhc runtime stm) prim:atomically^ prim:catchRetry^ prim:newTVar^)
        (only (vhc runtime control) prim:catch^)
        (only (vhc runtime weak) prim:mkWeakNoFinalizer^ prim:finalizeWeak^)
        (only (vhc runtime stable) prim:makeStablePtr^ prim:makeStableName^)
        (only (vhc runtime cont) prim:newPromptTag^ prim:prompt^)
        (only (vhc runtime thread) current-thread thread-label-set!
              thread-alloc-counter-set!)
        (only (vhc runtime sched) reset-scheduler!)
        (only (tests unit-util) starts-with?)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types ir) ir:)
        (prefix (ychr ground-types primops) p:))

;; The libraries under test. A new primop library goes here.
(define libraries
  '((vhc runtime primops-int) (vhc runtime primops-narrow) (vhc runtime primops-float)
    (vhc runtime primops-addr) (vhc runtime primops-bytearray)
    (vhc runtime primops-array) (vhc runtime primops-misc) (vhc runtime thread)
    (vhc runtime sched) (vhc runtime async) (vhc runtime control)
    (vhc runtime mvar) (vhc runtime mutvar) (vhc runtime stm)
    (vhc runtime weak) (vhc runtime stable) (vhc runtime cont)))

(define env (apply environment libraries))

(define (exports-of lib) (environment-symbols (environment lib)))

;; The exports checked here: the prim: ones of each library.
(define exports
  (apply append
         (map (lambda (lib)
                (filter (lambda (s) (starts-with? (symbol->string s) "prim:"))
                        (exports-of lib)))
              libraries)))

(define (sort-strings xs) (list-sort string<? xs))

;;; Each export is a primop

(check-equal! "every export decodes to a table primop" '()
              (filter (lambda (s)
                        (let ([occ (decode-primop s)])
                          (not (and occ (lookup-primop occ)))))
                      exports))

;; The table entry of export sym.
(define (entry sym)
  (let* ([occ (decode-primop sym)]
         [op (and occ (lookup-primop occ))])
    (or op (error 'entry "not a primop" sym))))

;; Is prep p the zero rep (State#, (# #))? Codegen drops those args:
;; State# is erased (docs/runtime.md, The contract).
(define (zero-prep? p)
  (match p
    [(p:mono r) (core:zero? r)]
    [else #f]))

;; A 64-byte buffer the GC never moves: addr args point into it.
(define buffer (make-pinned-bytevector 64 0))

;; A new MVar# holding 0.
(define (full-mvar)
  (let ([m (prim:newMVar^)])
    (prim:putMVar^ m 0)
    m))

;; A weak that finalizeWeak# has killed.
(define (dead-weak)
  (let ([w (prim:mkWeakNoFinalizer^ 0 0)])
    (prim:finalizeWeak^ w)
    w))

;; A read-only fd of /dev/null: always ready. Closed after the loop.
(define null-fd
  ((foreign-call "open" '(unlifted int32) 'int32)
   (bytevector 47 100 101 118 47 110 117 108 108 0) 0))

(check! "open /dev/null" (>= null-fd 0))

;; The Array# and SmallArray# primops: their unlifted args are vectors.
;; Not matched by name: casIntArray# and Word8ArrayAs... have "Array#"
;; too.
(define array-occs
  (append
   '("newArray#" "readArray#" "writeArray#" "sizeofArray#" "sizeofMutableArray#"
     "indexArray#" "unsafeFreezeArray#" "unsafeThawArray#" "copyArray#"
     "copyMutableArray#" "cloneArray#" "cloneMutableArray#" "freezeArray#"
     "thawArray#" "casArray#")
   '("newSmallArray#" "readSmallArray#" "writeSmallArray#" "sizeofSmallArray#"
     "sizeofSmallMutableArray#" "getSizeofSmallMutableArray#" "indexSmallArray#"
     "unsafeFreezeSmallArray#" "unsafeThawSmallArray#" "copySmallArray#"
     "copySmallMutableArray#" "cloneSmallArray#" "cloneSmallMutableArray#"
     "freezeSmallArray#" "thawSmallArray#" "casSmallArray#")))

;; The prompt tag of prompt# and control0#.
(define cont-tag (prim:newPromptTag^))

;; Sample args by occ, for primops whose unlifted args must be a
;; given kind of object. Else sample-arg below.
(define special-args
  (list (cons "threadStatus#" (list (current-thread)))
        (cons "labelThread#" (list (current-thread) (make-bytevector 0)))
        (cons "threadLabel#" (list (current-thread)))
        ;; The action returns 1. The new thread is queued. If yield#
        ;; comes after, it runs then and ends, with no
        ;; base-exception-handler set: fine, it can't raise. The end
        ;; of the file drops the ones that never ran.
        (cons "fork#" (list (lambda (s) 1)))
        (cons "forkOn#" (list 0 (lambda (s) 1)))
        ;; io returns 1, the handler is never run.
        (cons "catch#" (list (lambda (s) 1) (lambda (e s) 0)))
        ;; The action returns 1.
        (cons "clearCCS#" (list (lambda (s) 1)))
        (cons "annotateStack#" (list 0 (lambda (s) 1)))
        ;; A live index: the sample Addr# is the buffer, not an index.
        ;; Leaks a slot.
        (cons "addrToAny#" (list (prim:makeStablePtr^ 0)))
        ;; The sample fd 1 would be stdout. A ready fd: the round wakes
        ;; main to the front, so no queued thread runs first.
        (cons "waitRead#" (list null-fd))
        (cons "waitWrite#" (list null-fd))
        ;; ThreadId#'s sample would be a bytevector.
        (cons "setOtherThreadAllocationCounter#" (list 1 (current-thread)))
        ;; The current thread, so it raises at once. See call.
        (cons "killThread#" (list (current-thread) 0))
        ;; io returns 1; the mask is restored after.
        (cons "maskAsyncExceptions#" (list (lambda (s) 1)))
        (cons "maskUninterruptible#" (list (lambda (s) 1)))
        (cons "unmaskAsyncExceptions#" (list (lambda (s) 1)))
        ;; A fresh MVar for each: full, but empty for putMVar#, so
        ;; none of them blocks (raises).
        (cons "takeMVar#" (list (full-mvar)))
        (cons "readMVar#" (list (full-mvar)))
        (cons "putMVar#" (list (prim:newMVar^) 0))
        (cons "tryTakeMVar#" (list (full-mvar)))
        (cons "tryReadMVar#" (list (full-mvar)))
        (cons "tryPutMVar#" (list (full-mvar) 0))
        (cons "isEmptyMVar#" (list (full-mvar)))
        ;; A MutVar# is a box. f is never called: nothing forces the
        ;; results.
        (cons "readMutVar#" (list (box 0)))
        (cons "writeMutVar#" (list (box 0) 0))
        (cons "atomicSwapMutVar#" (list (box 0) 0))
        (cons "casMutVar#" (list (box 0) 0 1))
        (cons "atomicModifyMutVar2#" (list (box 0) 0))
        (cons "atomicModifyMutVar_#" (list (box 0) 0))
        ;; The actions return 1, the handlers are never run.
        (cons "atomically#" (list (lambda (s) 1)))
        (cons "catchRetry#" (list (lambda (s) 1) (lambda (s) 1)))
        (cons "catchSTM#" (list (lambda (s) 1) (lambda (e s) 0)))
        (cons "readTVar#" (list (prim:newTVar^ 0)))
        (cons "readTVarIO#" (list (prim:newTVar^ 0)))
        (cons "writeTVar#" (list (prim:newTVar^ 0) 0))
        ;; A fixnum key never dies, so the guardian never hands the
        ;; finalizer back.
        (cons "mkWeak#" (list 0 0 (lambda (s) 0)))
        (cons "deRefWeak#" (list (prim:mkWeakNoFinalizer^ 0 0)))
        (cons "finalizeWeak#" (list (prim:mkWeakNoFinalizer^ 0 0)))
        ;; A dead weak: it gives 0 and records nothing. A garbage C
        ;; function must never be recorded: a later poll in this
        ;; process would call it.
        (cons "addCFinalizerToWeak#"
              (let ([a (pinned-bytevector-address buffer)])
                (list a a 0 a (dead-weak))))
        (cons "keepAlive#" (list 0 (lambda (s) 1)))
        ;; hi < d: hi >= d is undefined (Note [Undefined primops]).
        (cons "quotRemWord2#" (list 0 1 1))
        ;; The sample Addr# is the buffer address: not an index. A
        ;; fresh pointer and name. Making a pointer leaks one slot.
        (cons "deRefStablePtr#" (list (prim:makeStablePtr^ 0)))
        (cons "stableNameToInt#" (list (prim:makeStableName^ (box 0))))
        ;; The body returns 1.
        (cons "prompt#" (list cont-tag (lambda (s) 1)))
        ;; f resumes k with an action that returns 1. See call.
        (cons "control0#" (list cont-tag (lambda (k s) (k (lambda (s) 1) 0))))))

;; The STM primops that only run inside a transaction: the test calls
;; them inside atomically#.
(define transactional
  '("catchRetry#" "catchSTM#" "retry#" "readTVar#" "writeTVar#"))

;; Calls f on args, inside atomically# if occ is transactional.
;; killThread# on the current thread raises at once: it runs under a
;; catch# whose handler gives 0. control0# runs inside a prompt# of
;; its tag: its one value comes back through the prompt.
(define (call occ f args)
  (cond
    [(string=? occ "control0#")
     (prim:prompt^ cont-tag (lambda (s) (apply f args)))]
    [(memp (lambda (x) (string=? x occ)) transactional)
     (prim:atomically^ (lambda (s) (apply f args)))]
    [(string=? occ "killThread#")
     (prim:catch^ (lambda (s) (apply f args)) (lambda (e s) 0))]
    [else (apply f args)]))

;; A sample argument of prep p of the primop occ: 1 for the integer
;; reps, 1.0 for Double# and Float#, a fresh 64-element vector for
;; unlifted if occ is in array-occs, else a fresh 64-byte bytevector,
;; the buffer's address for Addr#, 0 for lifted and for a
;; levity-polymorphic arg (a lifted arg is never forced here). Index
;; 1 of any element type is inside 64 bytes. A new rep needs a case
;; here.
(define (sample-arg occ p)
  (match p
    [(p:mono r)
     (cond
       [(or (core:int? r) (core:int8? r) (core:int16? r) (core:int32? r)
            (core:int64? r) (core:word? r) (core:word8? r) (core:word16? r)
            (core:word32? r) (core:word64? r))
        1]
       [(or (core:double? r) (core:float? r)) 1.0]
       [(core:unlifted? r)
        (if (memp (lambda (o) (string=? o occ)) array-occs) (make-vector 64 0) (make-bytevector 64 0))]
       [(core:addr? r) (pinned-bytevector-address buffer)]
       [(core:lifted? r) 0]
       [else (error 'sample-arg "no sample for rep" r)])]
    [(p:levpoly _) 0]
    [else (error 'sample-arg "no sample for prep" p)]))

;; The number of values of a primop's result: the tuple's non-zero
;; parts, else 1. With no non-zero part it is still 1: one
;; unspecified value, never zero values.
(define (result-count op)
  (match (p:primop-res op)
    [(p:mono r)
     (if (core:tuple? r)
         (max 1 (length (filter (lambda (x) (not (core:zero? x))) (core:tuple-reps r))))
         1)]
    ;; A reppoly part counts as one value: the special-args actions
    ;; (catch#'s io, ...) return one.
    [(p:utup parts)
     (max 1 (length (filter (lambda (p) (not (zero-prep? p))) parts)))]
    [else 1]))

;; Does the primop never return? One with effect throws_exception
;; and a result that is not mono must raise: raise#, raiseDivZero#
;; (rep-polymorphic), raiseIO# (an unboxed tuple with a
;; rep-polymorphic part). dataToTag# has that effect too, but a mono
;; result: it returns. keepAlive# has a rep-polymorphic result, but
;; read_write: it returns k's result. retry# never returns either,
;; but it is not a raise: a retry at atomically# waits (D287), so the
;; test runs it under orElse and checks that alt runs.
(define (raises? op)
  (match (p:primop-res op)
    [(p:mono _) #f]
    [else (ir:throws_exception? (p:primop-effect op))]))

(for-each
 (lambda (sym)
   (when (decode-primop sym)
     (let* ([op (entry sym)]
            [f (eval sym env)]
            [preps (filter (lambda (p) (not (zero-prep? p))) (p:primop-args op))]
            [occ (decode-primop sym)]
            [special (assp (lambda (o) (string=? o occ)) special-args)]
            [args (if special
                      (cdr special)
                      (map (lambda (p) (sample-arg occ p)) preps))])
       ;; The arity comes from the table, never from special-args.
       (check-equal! (format "~a: arity" sym) (expt 2 (length preps))
                     (procedure-arity-mask f))
       (when special
         (check-equal! (format "~a: special-args arity" sym) (length preps)
                       (length args)))
       (cond
         [(string=? occ "retry#")
          (check-equal! (format "~a: goes to orElse's alt" sym) 'alt
                        (prim:atomically^
                         (lambda (s)
                           (prim:catchRetry^ (lambda (s) (apply f args) 'returned)
                                             (lambda (s) 'alt)))))]
         [(raises? op)
          (check! (format "~a: raises" sym)
                   (guard (c [(haskell-exception? c) #t] [else #f])
                     (call (decode-primop sym) f args)
                     #f))]
         [else
          (check-equal! (format "~a: result count" sym) (result-count op)
                        (length (call-with-values
                                 (lambda () (call (decode-primop sym) f args))
                                 list)))]))))
 exports)

;; Close the /dev/null fd.
((foreign-call "close" '(int32) 'int32) null-fd)

;; Addr# sample args point into buffer: keep it alive until here.
(keep-live buffer)

;; labelThread# above labelled the main thread. Tests share one
;; process: clear it.
(thread-label-set! (current-thread) #f)
;; The two set primops changed the main thread's counter.
(thread-alloc-counter-set! (current-thread) 0)
;; fork# and forkOn# queued threads: drop them.
(reset-scheduler!)

;;; The exports

(define int-occs
  '("+#" "-#" "*#" "quotInt#" "remInt#" "quotRemInt#" "andI#" "orI#" "xorI#" "notI#"
    "negateInt#" ">#" ">=#" "==#" "/=#" "<#" "<=#" "chr#" "int2Word#"
    "uncheckedIShiftL#" "uncheckedIShiftRA#" "uncheckedIShiftRL#"
    "timesInt2#" "mulIntMayOflo#" "addIntC#" "subIntC#"))

(define word-occs
  '("plusWord#" "minusWord#" "timesWord#" "quotWord#" "remWord#" "quotRemWord#"
    "and#" "or#" "xor#" "not#" "uncheckedShiftL#" "uncheckedShiftRL#" "word2Int#"
    "gtWord#" "geWord#" "eqWord#" "neWord#" "ltWord#" "leWord#"
    "addWordC#" "subWordC#" "plusWord2#" "timesWord2#" "quotRemWord2#"))

(define char-occs
  '("ord#" "gtChar#" "geChar#" "eqChar#" "neChar#" "ltChar#" "leChar#"))

(define narrow-occs
  '("narrow8Int#" "narrow16Int#" "narrow32Int#"
    "narrow8Word#" "narrow16Word#" "narrow32Word#"))

(define int64-occs
  '("int64ToInt#" "intToInt64#" "negateInt64#" "plusInt64#" "subInt64#" "timesInt64#"
    "quotInt64#" "remInt64#" "uncheckedIShiftL64#" "uncheckedIShiftRA64#"
    "uncheckedIShiftRL64#" "int64ToWord64#" "eqInt64#" "geInt64#" "gtInt64#"
    "leInt64#" "ltInt64#" "neInt64#"))

(define word64-occs
  '("word64ToWord#" "wordToWord64#" "plusWord64#" "subWord64#" "timesWord64#"
    "quotWord64#" "remWord64#" "and64#" "or64#" "xor64#" "not64#"
    "uncheckedShiftL64#" "uncheckedShiftRL64#" "word64ToInt64#" "eqWord64#"
    "geWord64#" "gtWord64#" "leWord64#" "ltWord64#" "neWord64#"))

;; popCnt, clz, ctz, pdep, pext, byteSwap and bitReverse.
(define bit-occs
  (append
   (apply append
          (map (lambda (op) (map (lambda (n) (format "~a~a#" op n)) '(8 16 32 64 "")))
               '("popCnt" "clz" "ctz" "pdep" "pext" "bitReverse")))
   '("byteSwap16#" "byteSwap32#" "byteSwap64#" "byteSwap#")))

(check-equal! "34 bit primops" 34 (length bit-occs))

;; The IntN# and WordN# occs of width n (8, 16 or 32).
(define (intn-occs n)
  (map (lambda (f) (format f n))
       '("int~aToInt#" "intToInt~a#" "negateInt~a#" "plusInt~a#" "subInt~a#"
         "timesInt~a#" "quotInt~a#" "remInt~a#" "quotRemInt~a#"
         "uncheckedShiftLInt~a#" "uncheckedShiftRAInt~a#" "uncheckedShiftRLInt~a#"
         "eqInt~a#" "geInt~a#" "gtInt~a#" "leInt~a#" "ltInt~a#" "neInt~a#")))

(define (wordn-occs n)
  (map (lambda (f) (format f n))
       '("word~aToWord#" "wordToWord~a#" "plusWord~a#" "subWord~a#" "timesWord~a#"
         "quotWord~a#" "remWord~a#" "quotRemWord~a#" "andWord~a#" "orWord~a#"
         "xorWord~a#" "notWord~a#" "uncheckedShiftLWord~a#" "uncheckedShiftRLWord~a#"
         "eqWord~a#" "geWord~a#" "gtWord~a#" "leWord~a#" "ltWord~a#" "neWord~a#")))

;; The two conversions between IntN# and WordN#.
(define (int-word-occs n)
  (list (format "int~aToWord~a#" n n) (format "word~aToInt~a#" n n)))

(define sized-occs
  (apply append
         (map (lambda (n) (append (intn-occs n) (wordn-occs n) (int-word-occs n)))
              '(8 16 32))))

(check-equal! "120 IntN# and WordN# primops" 120 (length sized-occs))

;; The transcendentals, the same for both widths.
(define math-names
  '("exp" "log" "sin" "cos" "tan" "asin" "acos" "atan" "sinh" "cosh" "tanh" "asinh"
    "acosh" "atanh" "expm1" "log1p"))

(define double-occs
  (append
   '("==##" "/=##" "<##" "<=##" ">##" ">=##" "+##" "-##" "*##" "/##"
     "negateDouble#" "fabsDouble#" "sqrtDouble#" "double2Int#" "double2Float#"
     "**##" "minDouble#" "maxDouble#" "decodeDouble_2Int#" "decodeDouble_Int64#"
     "castDoubleToWord64#" "castWord64ToDouble#")
   (map (lambda (n) (format "~aDouble#" n)) math-names)))

(define float-occs
  (append
   '("eqFloat#" "neFloat#" "ltFloat#" "leFloat#" "gtFloat#" "geFloat#"
     "plusFloat#" "minusFloat#" "timesFloat#" "divideFloat#" "negateFloat#"
     "fabsFloat#" "sqrtFloat#" "float2Int#" "float2Double#"
     "powerFloat#" "minFloat#" "maxFloat#" "decodeFloat_Int#"
     "castFloatToWord32#" "castWord32ToFloat#")
   (map (lambda (n) (format "~aFloat#" n)) math-names)))

(define conversion-occs '("int2Double#" "int2Float#" "word2Double#" "word2Float#"))

(define fma-occs
  '("fmaddDouble#" "fmsubDouble#" "fnmaddDouble#" "fnmsubDouble#"
    "fmaddFloat#" "fmsubFloat#" "fnmaddFloat#" "fnmsubFloat#"))

(check-equal! "87 float primops" 87
              (length (append double-occs float-occs conversion-occs fma-occs)))

;; The element types of the index, read and write families.
(define elem-types
  '("Char" "WideChar" "Int" "Word" "Addr" "Float" "Double" "Int8" "Word8"
    "Int16" "Word16" "Int32" "Word32" "Int64" "Word64" "StablePtr"))

;; The index, read and write occs of each element type: format f
;; with the op and the type gives the occ.
(define (elem-occs f)
  (apply append
         (map (lambda (op) (map (lambda (t) (format f op t)) elem-types))
              '("index" "read" "write"))))

;; The Word8As ops have no Int8 and Word8.
(define unaligned-types
  (filter (lambda (t) (not (member t '("Int8" "Word8")))) elem-types))

(define (unaligned-occs f)
  (apply append
         (map (lambda (op) (map (lambda (t) (format f op t)) unaligned-types))
              '("index" "read" "write"))))

(define addr-occs
  (append '("plusAddr#" "minusAddr#" "remAddr#" "addr2Int#" "int2Addr#"
            "gtAddr#" "geAddr#" "eqAddr#" "neAddr#" "ltAddr#" "leAddr#")
          (elem-occs "~a~aOffAddr#")
          (unaligned-occs "~aWord8OffAddrAs~a#")
          '("copyAddrToAddr#" "copyAddrToAddrNonOverlapping#" "setAddrRange#"
            "atomicReadWordAddr#" "atomicWriteWordAddr#" "atomicExchangeAddrAddr#"
            "atomicExchangeWordAddr#" "atomicCasAddrAddr#" "atomicCasWordAddr#"
            "atomicCasWord8Addr#" "atomicCasWord16Addr#" "atomicCasWord32Addr#"
            "atomicCasWord64Addr#" "fetchAddWordAddr#" "fetchSubWordAddr#"
            "fetchAndWordAddr#" "fetchNandWordAddr#" "fetchOrWordAddr#"
            "fetchXorWordAddr#")))

(define bytearray-occs
  (append '("newByteArray#" "newPinnedByteArray#" "byteArrayContents#"
            "mutableByteArrayContents#" "unsafeFreezeByteArray#"
            "unsafeThawByteArray#" "sizeofByteArray#" "sizeofMutableByteArray#"
            "getSizeofMutableByteArray#")
          (elem-occs "~a~aArray#")
          (unaligned-occs "~aWord8ArrayAs~a#")
          '("copyByteArray#" "copyMutableByteArray#"
            "copyMutableByteArrayNonOverlapping#" "copyByteArrayToAddr#"
            "copyMutableByteArrayToAddr#" "copyAddrToByteArray#" "compareByteArrays#"
            "setByteArray#" "shrinkMutableByteArray#" "resizeMutableByteArray#"
            "newAlignedPinnedByteArray#" "isByteArrayPinned#"
            "isMutableByteArrayPinned#" "isByteArrayWeaklyPinned#"
            "isMutableByteArrayWeaklyPinned#" "atomicReadIntArray#"
            "atomicWriteIntArray#" "casIntArray#" "casInt8Array#" "casInt16Array#"
            "casInt32Array#" "casInt64Array#" "fetchAddIntArray#" "fetchSubIntArray#"
            "fetchAndIntArray#" "fetchNandIntArray#" "fetchOrIntArray#"
            "fetchXorIntArray#")))

;; prefetch{ByteArray,MutableByteArray,Addr,Value}{0..3}.
(define prefetch-occs
  (apply append
         (map (lambda (kind)
                (map (lambda (n) (format "prefetch~a~a#" kind n)) '(0 1 2 3)))
              '("ByteArray" "MutableByteArray" "Addr" "Value"))))

(check-equal! "16 prefetch primops" 16 (length prefetch-occs))

(define misc-occs
  (append
   '("raiseDivZero#" "raiseOverflow#" "raiseUnderflow#" "reallyUnsafePtrEquality#"
     "dataToTagSmall#" "dataToTagLarge#" "getCCSOf#" "getCurrentCCS#" "clearCCS#"
     "traceEvent#" "traceMarker#" "traceBinaryEvent#" "whereFrom#" "annotateStack#")
   prefetch-occs))

(define thread-occs
  '("myThreadId#" "threadStatus#" "labelThread#" "threadLabel#" "listThreads#"
    "isCurrentThreadBound#" "noDuplicate#" "par#" "spark#" "getSpark#"
    "numSparks#" "setThreadAllocationCounter#" "setOtherThreadAllocationCounter#"))

(define sched-occs
  '("fork#" "forkOn#" "yield#" "delay#" "waitRead#" "waitWrite#"))

(define async-occs '("killThread#"))

(define control-occs
  '("catch#" "raise#" "raiseIO#" "maskAsyncExceptions#" "maskUninterruptible#"
    "unmaskAsyncExceptions#" "getMaskingState#"))

(define mvar-occs
  '("newMVar#" "takeMVar#" "readMVar#" "putMVar#" "tryTakeMVar#" "tryPutMVar#"
    "tryReadMVar#" "isEmptyMVar#"))

(define mutvar-occs
  '("newMutVar#" "readMutVar#" "writeMutVar#" "atomicSwapMutVar#"
    "atomicModifyMutVar2#" "atomicModifyMutVar_#" "casMutVar#"))

(define stm-occs
  '("atomically#" "retry#" "catchRetry#" "catchSTM#" "newTVar#" "readTVar#"
    "readTVarIO#" "writeTVar#"))

(define weak-occs
  '("mkWeak#" "mkWeakNoFinalizer#" "addCFinalizerToWeak#" "deRefWeak#"
    "finalizeWeak#" "touch#" "keepAlive#"))

(define stable-occs
  '("makeStablePtr#" "deRefStablePtr#" "eqStablePtr#" "makeStableName#"
    "stableNameToInt#" "anyToAddr#" "addrToAny#"))

(define cont-occs '("newPromptTag#" "prompt#" "control0#"))

(check-equal! "120 Addr# primops" 120 (length addr-occs))
(check-equal! "127 ByteArray# primops" 127 (length bytearray-occs))
(check-equal! "31 Array# and SmallArray# primops" 31 (length array-occs))

(define expected
  (append int-occs word-occs char-occs narrow-occs int64-occs word64-occs bit-occs
          sized-occs double-occs float-occs conversion-occs fma-occs addr-occs
          bytearray-occs array-occs misc-occs thread-occs sched-occs async-occs
          control-occs mvar-occs mutvar-occs stm-occs weak-occs stable-occs cont-occs))

(check-equal! "717 expected primops" 717 (length expected))

(check-equal! "exports are the expected primops" (sort-strings expected)
              (sort-strings
               (map (lambda (s) (or (decode-primop s) "?")) exports)))

;;; The primops with no export
;;; The table minus the exports. docs/runtime.md, "Not in the runtime",
;;; gives a reason for each.

(define not-exported
  '(;; M5: Chez can't shorten a vector
    "shrinkSmallMutableArray#"
    ;; Left out on purpose
    "mkApUpd0#" "newBCO#" "unpackClosure#" "closureSize#" "getApStackVal#"
    "compactNew#" "compactResize#" "compactContains#" "compactContainsAny#"
    "compactGetFirstBlock#" "compactGetNextBlock#" "compactAllocateBlock#"
    "compactFixupPointers#" "compactAdd#" "compactAddWithSharing#" "compactSize#"
    ;; Lowered
    "tagToEnum#"))

(check-equal! "18 not exported" 18 (length not-exported))

(check-equal! "the table minus the exports is the not-exported list"
              (sort-strings not-exported)
              (sort-strings
               (filter (lambda (o) (not (memp (lambda (e) (string=? e o)) expected)))
                       (map p:primop-occ all-primops))))

;; The primops that test programs use first.
(define first-names
  '("indexCharOffAddr#" "plusAddr#" "minusAddr#" "eqAddr#" "newByteArray#"
    "writeCharArray#" "readCharArray#" "sizeofByteArray#" "indexCharArray#"
    "+#" "-#" "<#" "<=#" "==#" "/=#" ">#" ">=#" "quotInt#" "remInt#" "quotRemInt#"
    "andI#" "orI#" "notI#" "uncheckedIShiftL#" "eqWord#" "neWord#" "ltWord#"
    "leWord#" "gtWord#" "geWord#" "and#" "or#" "xor#" "int2Word#" "word2Int#"
    "chr#" "ord#" "eqChar#" "neChar#" "ltChar#" "leChar#" "gtChar#" "geChar#"))

(check-equal! "the first names are exported" '()
              (filter (lambda (o) (not (memp (lambda (e) (string=? e o)) expected)))
                      first-names))

;;; The oracle's name rule

;; rt-primops-oracle.ss has its own copy of primop-symbol's rule (an
;; rt- test can't load the backend). No check here: if the copy
;; drifts, its "every export is in the output" check fails.
