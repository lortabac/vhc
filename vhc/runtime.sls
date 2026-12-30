;;; (vhc runtime): the one library generated code imports (spec §9.1).
;;; It re-exports the runtime libraries that generated code uses. R6RS
;;; has no "export all", so the list is written out:
;;; tests/unit/rt-umbrella.ss checks it is exactly the union of their
;;; exports. A new export there must be added here too.
;;;
;;; Not here: (vhc runtime prims) (Chez internals, for the runtime
;;; only), (vhc runtime version) and (vhc runtime platform) (the C
;;; constants, generated under build/gen).
;;;
;;; The checker treats it as trusted, like prims and exception: it is
;;; never checked (re-exports are not in the subset, D132). Its
;;; signature table, checker/prims/vhc-runtime.scm, has only the names
;;; the tools use (vhc-run); the others have no type in checked code
;;; (docs/checker.md). The runtime libraries must not import it: that
;;; would be a cycle.
(library (vhc runtime)
  (export
    ;; (vhc runtime exception)
    display-exception-name flush-std-handles-name haskell-exception-payload
    haskell-exception?
    haskell-panic-message haskell-panic? make-haskell-exception make-haskell-panic
    raise-base-exception
    raise-blocked-on-mvar raise-blocked-on-stm raise-div-zero raise-haskell-exception
    raise-haskell-exception-in-window take-landing-window!
    raise-haskell-panic raise-nested-atomically raise-non-termination raise-overflow
    raise-underflow runtime-roots some-exception-dict-name
    blocked-on-mvar-value blocked-on-stm-value non-termination-value
    blocked-on-mvar-message blocked-on-stm-message non-termination-message
    stack-overflow-name allocation-limit-exceeded-name run-finalizer-batch-name
    run-handlers-ptr-name no-matching-continuation-prompt-name run-io-name run-non-io-name
    atomically-frame-tag catch-stm-frame-tag catch-retry-frame-tag stm-frame?
    stm-rerun-mark
    ;; (vhc runtime thunk)
    force-thunk make-thunk1 make-thunk2 make-thunk3 make-thunk4 make-thunk5
    make-thunk6 make-thunk7 make-thunk8 make-thunkv set-update-list-head!
    current-blackhole switch-blackhole! set-blackhole-hooks! wake-thunk-waiters!
    remove-from-blackhole-queue! blackhole-waiters? blackhole-waiters-blackhole
    blackhole-waiters-length
    frozen? frozen-resume frozen-dhead frozen-stop frozen-running frozen-waiters
    frozen-metacont frozen-frames
    freeze-update-list! resumed? resumed-owner resumed-rec resumed-outer retire-record!
    thunk-code thunk-code-set! thunk-s1 thunk-s1-set! thunk-state thunk1? thunk2-s2
    thunk2-s2-set! thunk2? thunk3-s2 thunk3-s2-set! thunk3-s3 thunk3-s3-set! thunk3?
    thunk4-s2 thunk4-s2-set! thunk4-s3 thunk4-s3-set! thunk4-s4 thunk4-s4-set! thunk4?
    thunk5-s2 thunk5-s2-set! thunk5-s3 thunk5-s3-set! thunk5-s4 thunk5-s4-set! thunk5-s5
    thunk5-s5-set! thunk5? thunk6-s2 thunk6-s2-set! thunk6-s3 thunk6-s3-set! thunk6-s4
    thunk6-s4-set! thunk6-s5 thunk6-s5-set! thunk6-s6 thunk6-s6-set! thunk6? thunk7-s2
    thunk7-s2-set! thunk7-s3 thunk7-s3-set! thunk7-s4 thunk7-s4-set! thunk7-s5
    thunk7-s5-set! thunk7-s6 thunk7-s6-set! thunk7-s7 thunk7-s7-set! thunk7? thunk8-s2
    thunk8-s2-set! thunk8-s3 thunk8-s3-set! thunk8-s4 thunk8-s4-set! thunk8-s5
    thunk8-s5-set! thunk8-s6 thunk8-s6-set! thunk8-s7 thunk8-s7-set! thunk8-s8
    thunk8-s8-set! thunk8? thunk? thunkv-fvs thunkv-fvs-set! thunkv? update-list-head
    whnf window-open?
    ;; (vhc runtime apply)
    apply-fn apply1 apply2 apply3 apply4
    ;; (vhc runtime data)
    data->tag force-car! force-cdr! force-field! make-con-rtd register-tag-table!
    value->number
    ;; (vhc runtime ffi)
    c-string->bytevector call-c-finalizer c-finalizer-cache-count set-safe-call-hooks!
    foreign-procedure-cache-count current-errno
    foreign-call foreign-call-dynamic dynamic-maker-cache-count dynamic-maker-form
    foreign-label
    foreign-procedure-for make-string-literal rts:__hscore_get_errno
    rep->arg-type rep->result-type c-finalizer-running? reset-c-finalizer-count!
    rts:__hscore_set_errno rts:stg_absentErrorzh rts:stg_paniczh set-current-errno!
    string-literal-address write-fd!
    ;; (vhc runtime primops-int)
    prim:*^ prim:+^ prim:-^ prim:/=^ prim:<=^ prim:<^ prim:==^ prim:>=^ prim:>^
    prim:addIntC^ prim:addWordC^ prim:and64^ prim:andI^ prim:and^ prim:bitReverse16^
    prim:bitReverse32^ prim:bitReverse64^ prim:bitReverse8^ prim:bitReverse^
    prim:byteSwap16^ prim:byteSwap32^ prim:byteSwap64^ prim:byteSwap^ prim:chr^
    prim:clz16^ prim:clz32^ prim:clz64^ prim:clz8^ prim:clz^ prim:ctz16^ prim:ctz32^
    prim:ctz64^ prim:ctz8^ prim:ctz^ prim:eqChar^ prim:eqInt64^ prim:eqWord64^
    prim:eqWord^ prim:geChar^ prim:geInt64^ prim:geWord64^ prim:geWord^ prim:gtChar^
    prim:gtInt64^ prim:gtWord64^ prim:gtWord^ prim:int2Word^ prim:int64ToInt^
    prim:int64ToWord64^ prim:intToInt64^ prim:leChar^ prim:leInt64^ prim:leWord64^
    prim:leWord^ prim:ltChar^ prim:ltInt64^ prim:ltWord64^ prim:ltWord^ prim:minusWord^
    prim:mulIntMayOflo^ prim:narrow16Int^ prim:narrow16Word^ prim:narrow32Int^
    prim:narrow32Word^ prim:narrow8Int^ prim:narrow8Word^ prim:neChar^ prim:neInt64^
    prim:neWord64^ prim:neWord^ prim:negateInt64^ prim:negateInt^ prim:not64^ prim:notI^
    prim:not^ prim:or64^ prim:orI^ prim:or^ prim:ord^ prim:pdep16^ prim:pdep32^
    prim:pdep64^ prim:pdep8^ prim:pdep^ prim:pext16^ prim:pext32^ prim:pext64^
    prim:pext8^ prim:pext^ prim:plusInt64^ prim:plusWord2^ prim:plusWord64^
    prim:plusWord^ prim:popCnt16^ prim:popCnt32^ prim:popCnt64^ prim:popCnt8^
    prim:popCnt^ prim:quotInt64^ prim:quotInt^ prim:quotRemInt^ prim:quotRemWord2^
    prim:quotRemWord^ prim:quotWord64^ prim:quotWord^ prim:remInt64^ prim:remInt^
    prim:remWord64^ prim:remWord^ prim:subInt64^ prim:subIntC^ prim:subWord64^
    prim:subWordC^ prim:timesInt2^ prim:timesInt64^ prim:timesWord2^ prim:timesWord64^
    prim:timesWord^ prim:uncheckedIShiftL64^ prim:uncheckedIShiftL^
    prim:uncheckedIShiftRA64^ prim:uncheckedIShiftRA^ prim:uncheckedIShiftRL64^
    prim:uncheckedIShiftRL^ prim:uncheckedShiftL64^ prim:uncheckedShiftL^
    prim:uncheckedShiftRL64^ prim:uncheckedShiftRL^ prim:word2Int^ prim:word64ToInt64^
    prim:word64ToWord^ prim:wordToWord64^ prim:xor64^ prim:xorI^ prim:xor^
    ;; (vhc runtime primops-narrow)
    prim:andWord16^ prim:andWord32^ prim:andWord8^ prim:eqInt16^ prim:eqInt32^
    prim:eqInt8^ prim:eqWord16^ prim:eqWord32^ prim:eqWord8^ prim:geInt16^ prim:geInt32^
    prim:geInt8^ prim:geWord16^ prim:geWord32^ prim:geWord8^ prim:gtInt16^ prim:gtInt32^
    prim:gtInt8^ prim:gtWord16^ prim:gtWord32^ prim:gtWord8^ prim:int16ToInt^
    prim:int16ToWord16^ prim:int32ToInt^ prim:int32ToWord32^ prim:int8ToInt^
    prim:int8ToWord8^ prim:intToInt16^ prim:intToInt32^ prim:intToInt8^ prim:leInt16^
    prim:leInt32^ prim:leInt8^ prim:leWord16^ prim:leWord32^ prim:leWord8^ prim:ltInt16^
    prim:ltInt32^ prim:ltInt8^ prim:ltWord16^ prim:ltWord32^ prim:ltWord8^ prim:neInt16^
    prim:neInt32^ prim:neInt8^ prim:neWord16^ prim:neWord32^ prim:neWord8^
    prim:negateInt16^ prim:negateInt32^ prim:negateInt8^ prim:notWord16^ prim:notWord32^
    prim:notWord8^ prim:orWord16^ prim:orWord32^ prim:orWord8^ prim:plusInt16^
    prim:plusInt32^ prim:plusInt8^ prim:plusWord16^ prim:plusWord32^ prim:plusWord8^
    prim:quotInt16^ prim:quotInt32^ prim:quotInt8^ prim:quotRemInt16^ prim:quotRemInt32^
    prim:quotRemInt8^ prim:quotRemWord16^ prim:quotRemWord32^ prim:quotRemWord8^
    prim:quotWord16^ prim:quotWord32^ prim:quotWord8^ prim:remInt16^ prim:remInt32^
    prim:remInt8^ prim:remWord16^ prim:remWord32^ prim:remWord8^ prim:subInt16^
    prim:subInt32^ prim:subInt8^ prim:subWord16^ prim:subWord32^ prim:subWord8^
    prim:timesInt16^ prim:timesInt32^ prim:timesInt8^ prim:timesWord16^
    prim:timesWord32^ prim:timesWord8^ prim:uncheckedShiftLInt16^
    prim:uncheckedShiftLInt32^ prim:uncheckedShiftLInt8^ prim:uncheckedShiftLWord16^
    prim:uncheckedShiftLWord32^ prim:uncheckedShiftLWord8^ prim:uncheckedShiftRAInt16^
    prim:uncheckedShiftRAInt32^ prim:uncheckedShiftRAInt8^ prim:uncheckedShiftRLInt16^
    prim:uncheckedShiftRLInt32^ prim:uncheckedShiftRLInt8^ prim:uncheckedShiftRLWord16^
    prim:uncheckedShiftRLWord32^ prim:uncheckedShiftRLWord8^ prim:word16ToInt16^
    prim:word16ToWord^ prim:word32ToInt32^ prim:word32ToWord^ prim:word8ToInt8^
    prim:word8ToWord^ prim:wordToWord16^ prim:wordToWord32^ prim:wordToWord8^
    prim:xorWord16^ prim:xorWord32^ prim:xorWord8^
    ;; (vhc runtime primops-float)
    prim:**^^ prim:*^^ prim:+^^ prim:-^^ prim:/=^^ prim:/^^ prim:<=^^ prim:<^^ prim:==^^
    prim:>=^^ prim:>^^ prim:acosDouble^ prim:acosFloat^ prim:acoshDouble^
    prim:acoshFloat^ prim:asinDouble^ prim:asinFloat^ prim:asinhDouble^ prim:asinhFloat^
    prim:atanDouble^ prim:atanFloat^ prim:atanhDouble^ prim:atanhFloat^
    prim:castDoubleToWord64^ prim:castFloatToWord32^ prim:castWord32ToFloat^
    prim:castWord64ToDouble^ prim:cosDouble^ prim:cosFloat^ prim:coshDouble^
    prim:coshFloat^ prim:decodeDouble_2Int^ prim:decodeDouble_Int64^
    prim:decodeFloat_Int^ prim:divideFloat^ prim:double2Float^ prim:double2Int^
    prim:eqFloat^ prim:expDouble^ prim:expFloat^ prim:expm1Double^ prim:expm1Float^
    prim:fabsDouble^ prim:fabsFloat^ prim:float2Double^ prim:float2Int^
    prim:fmaddDouble^ prim:fmaddFloat^ prim:fmsubDouble^ prim:fmsubFloat^
    prim:fnmaddDouble^ prim:fnmaddFloat^ prim:fnmsubDouble^ prim:fnmsubFloat^
    prim:geFloat^ prim:gtFloat^ prim:int2Double^ prim:int2Float^ prim:leFloat^
    prim:log1pDouble^ prim:log1pFloat^ prim:logDouble^ prim:logFloat^ prim:ltFloat^
    prim:maxDouble^ prim:maxFloat^ prim:minDouble^ prim:minFloat^ prim:minusFloat^
    prim:neFloat^ prim:negateDouble^ prim:negateFloat^ prim:plusFloat^ prim:powerFloat^
    prim:sinDouble^ prim:sinFloat^ prim:sinhDouble^ prim:sinhFloat^ prim:sqrtDouble^
    prim:sqrtFloat^ prim:tanDouble^ prim:tanFloat^ prim:tanhDouble^ prim:tanhFloat^
    prim:timesFloat^ prim:word2Double^ prim:word2Float^ rts:__int_encodeDouble
    rts:__word_encodeDouble rts:rintDouble rts:rintFloat
    ;; (vhc runtime primops-addr)
    prim:addr2Int^ prim:eqAddr^ prim:geAddr^ prim:gtAddr^ prim:indexAddrOffAddr^
    prim:indexCharOffAddr^ prim:indexDoubleOffAddr^ prim:indexFloatOffAddr^
    prim:indexInt16OffAddr^ prim:indexInt32OffAddr^ prim:indexInt64OffAddr^
    prim:indexInt8OffAddr^ prim:indexIntOffAddr^ prim:indexStablePtrOffAddr^
    prim:indexWideCharOffAddr^
    prim:indexWord16OffAddr^ prim:indexWord32OffAddr^ prim:indexWord64OffAddr^
    prim:indexWord8OffAddr^ prim:indexWordOffAddr^ prim:int2Addr^ prim:leAddr^
    prim:ltAddr^ prim:minusAddr^ prim:neAddr^ prim:plusAddr^ prim:readAddrOffAddr^
    prim:readCharOffAddr^ prim:readDoubleOffAddr^ prim:readFloatOffAddr^
    prim:readInt16OffAddr^ prim:readInt32OffAddr^ prim:readInt64OffAddr^
    prim:readInt8OffAddr^ prim:readIntOffAddr^ prim:readStablePtrOffAddr^
    prim:readWideCharOffAddr^
    prim:readWord16OffAddr^ prim:readWord32OffAddr^ prim:readWord64OffAddr^
    prim:readWord8OffAddr^ prim:readWordOffAddr^ prim:remAddr^ prim:writeAddrOffAddr^
    prim:writeCharOffAddr^ prim:writeDoubleOffAddr^ prim:writeFloatOffAddr^
    prim:writeInt16OffAddr^ prim:writeInt32OffAddr^ prim:writeInt64OffAddr^
    prim:writeInt8OffAddr^ prim:writeIntOffAddr^ prim:writeStablePtrOffAddr^
    prim:writeWideCharOffAddr^
    prim:writeWord16OffAddr^ prim:writeWord32OffAddr^ prim:writeWord64OffAddr^
    prim:writeWord8OffAddr^ prim:writeWordOffAddr^
    prim:indexWord8OffAddrAsAddr^ prim:indexWord8OffAddrAsChar^
    prim:indexWord8OffAddrAsDouble^ prim:indexWord8OffAddrAsFloat^
    prim:indexWord8OffAddrAsInt16^ prim:indexWord8OffAddrAsInt32^
    prim:indexWord8OffAddrAsInt64^ prim:indexWord8OffAddrAsInt^
    prim:indexWord8OffAddrAsStablePtr^ prim:indexWord8OffAddrAsWideChar^
    prim:indexWord8OffAddrAsWord16^ prim:indexWord8OffAddrAsWord32^
    prim:indexWord8OffAddrAsWord64^ prim:indexWord8OffAddrAsWord^
    prim:readWord8OffAddrAsAddr^ prim:readWord8OffAddrAsChar^
    prim:readWord8OffAddrAsDouble^ prim:readWord8OffAddrAsFloat^
    prim:readWord8OffAddrAsInt16^ prim:readWord8OffAddrAsInt32^
    prim:readWord8OffAddrAsInt64^ prim:readWord8OffAddrAsInt^
    prim:readWord8OffAddrAsStablePtr^ prim:readWord8OffAddrAsWideChar^
    prim:readWord8OffAddrAsWord16^ prim:readWord8OffAddrAsWord32^
    prim:readWord8OffAddrAsWord64^ prim:readWord8OffAddrAsWord^
    prim:writeWord8OffAddrAsAddr^ prim:writeWord8OffAddrAsChar^
    prim:writeWord8OffAddrAsDouble^ prim:writeWord8OffAddrAsFloat^
    prim:writeWord8OffAddrAsInt16^ prim:writeWord8OffAddrAsInt32^
    prim:writeWord8OffAddrAsInt64^ prim:writeWord8OffAddrAsInt^
    prim:writeWord8OffAddrAsStablePtr^ prim:writeWord8OffAddrAsWideChar^
    prim:writeWord8OffAddrAsWord16^ prim:writeWord8OffAddrAsWord32^
    prim:writeWord8OffAddrAsWord64^ prim:writeWord8OffAddrAsWord^
    prim:copyAddrToAddr^ prim:copyAddrToAddrNonOverlapping^ prim:setAddrRange^
    prim:atomicReadWordAddr^ prim:atomicWriteWordAddr^
    prim:atomicExchangeAddrAddr^ prim:atomicExchangeWordAddr^
    prim:atomicCasAddrAddr^ prim:atomicCasWordAddr^ prim:atomicCasWord64Addr^
    prim:atomicCasWord8Addr^ prim:atomicCasWord16Addr^ prim:atomicCasWord32Addr^
    prim:fetchAddWordAddr^ prim:fetchSubWordAddr^ prim:fetchAndWordAddr^
    prim:fetchNandWordAddr^ prim:fetchOrWordAddr^ prim:fetchXorWordAddr^
    ;; (vhc runtime primops-bytearray)
    prim:byteArrayContents^ prim:getSizeofMutableByteArray^ prim:indexAddrArray^
    prim:indexCharArray^ prim:indexDoubleArray^ prim:indexFloatArray^
    prim:indexInt16Array^ prim:indexInt32Array^ prim:indexInt64Array^
    prim:indexInt8Array^ prim:indexIntArray^ prim:indexStablePtrArray^
    prim:indexWideCharArray^
    prim:indexWord16Array^ prim:indexWord32Array^ prim:indexWord64Array^
    prim:indexWord8Array^ prim:indexWordArray^ prim:mutableByteArrayContents^
    prim:newByteArray^ prim:newPinnedByteArray^ prim:readAddrArray^ prim:readCharArray^
    prim:readDoubleArray^ prim:readFloatArray^ prim:readInt16Array^ prim:readInt32Array^
    prim:readInt64Array^ prim:readInt8Array^ prim:readIntArray^
    prim:readStablePtrArray^ prim:readWideCharArray^
    prim:readWord16Array^ prim:readWord32Array^ prim:readWord64Array^
    prim:readWord8Array^ prim:readWordArray^ prim:sizeofByteArray^
    prim:sizeofMutableByteArray^ prim:unsafeFreezeByteArray^ prim:unsafeThawByteArray^
    prim:writeAddrArray^ prim:writeCharArray^ prim:writeDoubleArray^
    prim:writeFloatArray^ prim:writeInt16Array^ prim:writeInt32Array^
    prim:writeInt64Array^ prim:writeInt8Array^ prim:writeIntArray^
    prim:writeStablePtrArray^
    prim:writeWideCharArray^ prim:writeWord16Array^ prim:writeWord32Array^
    prim:writeWord64Array^ prim:writeWord8Array^ prim:writeWordArray^
    prim:indexWord8ArrayAsAddr^ prim:indexWord8ArrayAsChar^
    prim:indexWord8ArrayAsDouble^ prim:indexWord8ArrayAsFloat^
    prim:indexWord8ArrayAsInt16^ prim:indexWord8ArrayAsInt32^
    prim:indexWord8ArrayAsInt64^ prim:indexWord8ArrayAsInt^
    prim:indexWord8ArrayAsStablePtr^ prim:indexWord8ArrayAsWideChar^
    prim:indexWord8ArrayAsWord16^ prim:indexWord8ArrayAsWord32^
    prim:indexWord8ArrayAsWord64^ prim:indexWord8ArrayAsWord^ prim:readWord8ArrayAsAddr^
    prim:readWord8ArrayAsChar^ prim:readWord8ArrayAsDouble^ prim:readWord8ArrayAsFloat^
    prim:readWord8ArrayAsInt16^ prim:readWord8ArrayAsInt32^ prim:readWord8ArrayAsInt64^
    prim:readWord8ArrayAsInt^ prim:readWord8ArrayAsStablePtr^
    prim:readWord8ArrayAsWideChar^ prim:readWord8ArrayAsWord16^
    prim:readWord8ArrayAsWord32^ prim:readWord8ArrayAsWord64^ prim:readWord8ArrayAsWord^
    prim:writeWord8ArrayAsAddr^ prim:writeWord8ArrayAsChar^
    prim:writeWord8ArrayAsDouble^ prim:writeWord8ArrayAsFloat^
    prim:writeWord8ArrayAsInt16^ prim:writeWord8ArrayAsInt32^
    prim:writeWord8ArrayAsInt64^ prim:writeWord8ArrayAsInt^
    prim:writeWord8ArrayAsStablePtr^ prim:writeWord8ArrayAsWideChar^
    prim:writeWord8ArrayAsWord16^ prim:writeWord8ArrayAsWord32^
    prim:writeWord8ArrayAsWord64^ prim:writeWord8ArrayAsWord^
    prim:compareByteArrays^ prim:copyAddrToByteArray^ prim:copyByteArray^
    prim:copyByteArrayToAddr^ prim:copyMutableByteArray^
    prim:copyMutableByteArrayNonOverlapping^ prim:copyMutableByteArrayToAddr^
    prim:isByteArrayPinned^ prim:isByteArrayWeaklyPinned^
    prim:isMutableByteArrayPinned^ prim:isMutableByteArrayWeaklyPinned^
    prim:newAlignedPinnedByteArray^ prim:resizeMutableByteArray^
    prim:setByteArray^ prim:shrinkMutableByteArray^
    prim:atomicReadIntArray^ prim:atomicWriteIntArray^
    prim:casIntArray^ prim:casInt8Array^ prim:casInt16Array^
    prim:casInt32Array^ prim:casInt64Array^
    prim:fetchAddIntArray^ prim:fetchSubIntArray^ prim:fetchAndIntArray^
    prim:fetchNandIntArray^ prim:fetchOrIntArray^ prim:fetchXorIntArray^
    ;; (vhc runtime primops-array)
    prim:newArray^ prim:readArray^ prim:writeArray^ prim:sizeofArray^
    prim:sizeofMutableArray^ prim:indexArray^ prim:unsafeFreezeArray^
    prim:unsafeThawArray^ prim:copyArray^ prim:copyMutableArray^
    prim:cloneArray^ prim:cloneMutableArray^ prim:freezeArray^ prim:thawArray^
    prim:casArray^ prim:newSmallArray^ prim:readSmallArray^ prim:writeSmallArray^
    prim:sizeofSmallArray^ prim:sizeofSmallMutableArray^
    prim:getSizeofSmallMutableArray^ prim:indexSmallArray^
    prim:unsafeFreezeSmallArray^ prim:unsafeThawSmallArray^ prim:copySmallArray^
    prim:copySmallMutableArray^ prim:cloneSmallArray^ prim:cloneSmallMutableArray^
    prim:freezeSmallArray^ prim:thawSmallArray^ prim:casSmallArray^
    ;; (vhc runtime primops-misc)
    prim:annotateStack^ prim:clearCCS^ prim:dataToTagLarge^ prim:dataToTagSmall^
    prim:getCCSOf^ prim:getCurrentCCS^ prim:prefetchAddr0^ prim:prefetchAddr1^
    prim:prefetchAddr2^ prim:prefetchAddr3^ prim:prefetchByteArray0^
    prim:prefetchByteArray1^ prim:prefetchByteArray2^ prim:prefetchByteArray3^
    prim:prefetchMutableByteArray0^ prim:prefetchMutableByteArray1^
    prim:prefetchMutableByteArray2^ prim:prefetchMutableByteArray3^ prim:prefetchValue0^
    prim:prefetchValue1^ prim:prefetchValue2^ prim:prefetchValue3^ prim:raiseDivZero^
    prim:raiseOverflow^ prim:raiseUnderflow^ prim:reallyUnsafePtrEquality^
    prim:traceBinaryEvent^ prim:traceEvent^ prim:traceMarker^ prim:whereFrom^
    rts:reallyUnsafePtrEqualityUpToTag
    ;; (vhc runtime thread)
    current-thread handler-frame-escape handler-frame-handler handler-frame-head
    handler-frame-mask handler-frame? haskell-thread? make-handler-frame make-thrown
    new-thread! reset-thread-registry! drain-unreachable-threads! register-thread!
    prim:getSpark^ prim:isCurrentThreadBound^
    prim:labelThread^ prim:listThreads^ prim:myThreadId^ prim:noDuplicate^
    prim:numSparks^ prim:par^
    prim:setOtherThreadAllocationCounter^ prim:setThreadAllocationCounter^ prim:spark^
    prim:threadLabel^ prim:threadStatus^ rts:cmp_thread rts:eq_thread
    rts:rts_disableThreadAllocationLimit rts:rts_enableThreadAllocationLimit
    rts:rts_getThreadId rts:stg_getOtherThreadAllocationCounterzh
    rts:stg_getThreadAllocationCounterzh set-current-thread! status-died
    status-finished status-running status-blocked-on-mvar status-blocked-on-mvar-read
    status-blocked-on-read status-blocked-on-write status-blocked-on-delay
    thread-alloc-counter thread-alloc-counter-set!
    thread-alloc-limit?
    thread-cont thread-cont-set! thread-blocked-on thread-blocked-on-set!
    thread-wake-value thread-wake-value-set! thread-pending thread-pending-set!
    thread-blackhole thread-blackhole-set! thread-metacont thread-metacont-set!
    make-blackhole blackhole? blackhole-owner status-blocked-on-black-hole
    thread-wake-at thread-wake-at-set! thread-fd thread-fd-set!
    thread-locked? thread-locked?-set! save-alloc-counter! load-alloc-counter!
    handler-frame-depth all-interrupts-on!
    thread-errno thread-errno-set! thread-handlers thread-handlers-set! thread-id
    thread-label thread-label-set! thread-mask thread-mask-set! thread-saved-head
    thread-saved-head-set! thread-status thread-status-set! thread-trec thread-trec-set!
    thrown-frame thrown-message thrown-payload thrown?
    handler-frame-outer copy-handler-frames landing-frame pop-to-frame!
    mask-frame-tag mask-frame? splice-handler-frames! splice-prompt-frames!
    make-prompt-tag prompt-tag? prompt-tag-id
    make-prompt-frame prompt-frame? prompt-frame-tag prompt-frame-outer
    prompt-frame-head prompt-frame-hdepth prompt-frame-mdepth
    prompt-frame-mask prompt-frame-trec
    make-end-of-region-frame end-of-region-frame?
    metacont-depth push-prompt-frame! pop-prompt-frame! cut-metacont!
    find-prompt-frame copy-prompt-frame
    status-blocked-on-msg-throw-to status-blocked-on-stm
    status-blocked-on-foreign-call status-blocked-on-foreign-call-interruptible
    make-throwto-msg throwto-msg? throwto-msg-source throwto-msg-target
    throwto-msg-payload throwto-msg-message throwto-msg-raised?
    ;; (vhc runtime sched)
    prim:fork^ prim:forkOn^ prim:yield^ enqueue! switch-out! switch-in! run-next!
    suspend! block! wake! fork! fork-on! spawn-thread! thread-exit! finish-thread!
    run-main-thread! set-thread-died-hook! set-reset-hook!
    set-deadlock-hooks! safe-call-enter! safe-call-leave!
    reset-scheduler! run-queue-length live-thread-count main-thread?
    timer-expired! set-scheduler-quantum! scheduler-quantum timer-counts
    set-stack-limit-words! stack-limit-words check-expiry-count slice-state thread-stack-words
    last-walk-hops set-alloc-limit-flags! alloc-limit-flags check-alloc-limit!
    bring-check-forward!
    scheduler-tick-rate next-tick-rate
    prim:delay^ prim:waitRead^ prim:waitWrite^ remove-from-waiters!
    sleeper-count io-waiter-count waiter-rounds deadlock-hooks
    deliver-pending! throw-to-self! raise-async-self! queue-throwto! raise-in!
    async-marker interruptible-now? remove-blocked! set-mvar-remove-hook!
    set-stm-remove-hook! set-stm-switch-in-hook! set-stm-abort-hook! restart-transaction!
    restart-count has-handler-frame?
    ;; (vhc runtime async)
    prim:killThread^
    ;; (vhc runtime control)
    display-exception-text prim:catch^ prim:getMaskingState^ prim:maskAsyncExceptions^
    prim:maskUninterruptible^ prim:raiseIO^ prim:raise^ prim:unmaskAsyncExceptions^
    re-raise-update! re-raise-update-in-window! reset-haskell-state! restore-mask!
    handle-uncaught!
    ;; (vhc runtime cont)
    prim:newPromptTag^ prim:prompt^ prim:control0^
    ;; (vhc runtime mvar)
    prim:isEmptyMVar^ prim:newMVar^ prim:putMVar^ prim:readMVar^ prim:takeMVar^
    prim:tryPutMVar^ prim:tryReadMVar^ prim:tryTakeMVar^
    remove-from-mvar-queue! mvar-queue-length
    ;; (vhc runtime mutvar)
    prim:atomicModifyMutVar2^ prim:atomicModifyMutVar_^ prim:atomicSwapMutVar^
    prim:casMutVar^ prim:newMutVar^ prim:readMutVar^ prim:writeMutVar^
    ;; (vhc runtime stm)
    prim:atomically^ prim:catchRetry^ prim:catchSTM^ prim:newTVar^ prim:readTVarIO^
    prim:readTVar^ prim:retry^ prim:writeTVar^
    remove-from-tvar-queues! tvar-watcher-count
    ;; (vhc runtime weak)
    haskell-weak? prim:addCFinalizerToWeak^ prim:deRefWeak^ prim:finalizeWeak^
    prim:keepAlive^ prim:mkWeakNoFinalizer^ prim:mkWeak^ prim:touch^
    take-dead-weaks! drain-dead-cells! kill-dead-cells! run-c-work! detach-live-c-work!
    cells-undecided? reregister-cells!
    ;; (vhc runtime stable)
    prim:addrToAny^ prim:anyToAddr^ prim:deRefStablePtr^ prim:eqStablePtr^
    prim:makeStableName^ prim:makeStablePtr^ prim:stableNameToInt^ rts:hs_free_stable_ptr
    ;; (vhc runtime spt)
    spt-insert! rts:hs_spt_lookup rts:hs_spt_keys rts:hs_spt_key_count
    reset-spt-for-tests!
    ;; (vhc runtime rts)
    rts:backtraceFree rts:flushEventLog rts:forkOS_createThread rts:getMonotonicNSec
    rts:getNumberOfProcessors rts:getOrSetGHCConcSignalSignalHandlerStore
    rts:getOrSetSystemEventThreadEventManagerStore
    rts:getOrSetSystemEventThreadIOManagerThreadStore
    rts:getOrSetSystemTimerThreadEventManagerStore
    rts:getOrSetSystemTimerThreadIOManagerThreadStore rts:getRTSStats
    rts:getRTSStatsEnabled rts:libdwGetBacktrace rts:libdwLookupLocation
    rts:libdwPoolClear rts:libdwPoolRelease rts:libdwPoolTake rts:lookupIPE
    rts:requestHeapCensus
    rts:requestTickyCounterSamples rts:rtsSupportsBoundThreads rts:rts_isThreaded
    rts:rts_setMainThread rts:setAllocLimitKill rts:setIOManagerControlFd
    rts:setIOManagerWakeupFd rts:setTimerManagerControlFd rts:startHeapProfTimer
    rts:startProfTimer rts:stopHeapProfTimer rts:stopProfTimer reset-stores-for-tests!
    rts:getProgArgv rts:setProgArgv rts:getFullProgArgv set-program-arguments!
    split-program-arguments!
    cmdline->argv reset-argv-for-tests! sync-prog-name-to-c!
    write-stderr-line! error-belch! rts:reportStackOverflow rts:reportHeapOverflow
    rts:setNumCapabilities physical-memory-bytes flush-std-handles!
    set-exit-c-finalizers! no-threads-exit! reset-exit-for-tests! exit-state
    rts:shutdownHaskellAndExit
    rts:shutdownHaskellAndSignal rts:stg_sig_install install-default-signal-handlers!
    reset-signals-for-tests! any-user-handlers? install-signal-handlers?
    set-install-signal-handlers! reset-default-signal-handlers! init-signal-handlers!
    rts:lockFile rts:unlockFile reset-locks-for-tests!
    rts:newArena rts:arenaAlloc rts:arenaFree
    rts:RtsFlags rts:enabled_capabilities
    ;; (vhc runtime rtsflags)
    split-rts-args parse-rts-options rts-options-messages rts-options-error?
    rts-options-info? rts-options-stats rts-options-quantum rts-options-stack-limit
    rts-options-fatal? rts-options-install-signal-handlers? rts-info-text
    rts-usage-lines stats-header-line default-quantum-ns default-stack-limit-words
    ;; (vhc runtime stats)
    stats-start! stats-init-done! stats-exit-start! stats-report! stats-collect!
    make-stats-snapshot snapshots->summary make-stats-summary stats-text
    time->ns monotonic-ns
    ;; (vhc runtime gc)
    gc-collect! gc-request-handler run-exit-c-finalizers! deadlock-step!
    rts:performGC rts:performMajorGC
    rts:performBlockingMajorGC pending-c-finalizer-count run-finalizers-fallback
    reset-gc-for-tests!
    ;; (vhc runtime callback)
    rts:createAdjustor rts:freeHaskellFunctionPtr
    register-foreign-export! fill-foreign-exports! pending-export-count
    wait-for-incalls! set-callback-exits! incall-depth
    make-callback-entry callback-entry-count top-incall-thread
    ;; (vhc runtime entry)
    hs-main)
  (import (vhc runtime exception)
          (vhc runtime thunk)
          (vhc runtime apply)
          (vhc runtime data)
          (vhc runtime ffi)
          (vhc runtime primops-int)
          (vhc runtime primops-narrow)
          (vhc runtime primops-float)
          (vhc runtime primops-addr)
          (vhc runtime primops-bytearray)
          (vhc runtime primops-array)
          (vhc runtime primops-misc)
          (vhc runtime thread)
          (vhc runtime sched)
          (vhc runtime async)
          (vhc runtime control)
          (vhc runtime cont)
          (vhc runtime mvar)
          (vhc runtime mutvar)
          (vhc runtime stm)
          (vhc runtime weak)
          (vhc runtime stable)
          (vhc runtime spt)
          (vhc runtime rtsflags)
          (vhc runtime stats)
          (vhc runtime rts)
          (vhc runtime gc)
          (vhc runtime callback)
          (vhc runtime entry)))
