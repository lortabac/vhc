;;; (vhc backend rep): flat-reps, rep-width, box-rep? and the sum
;;; slots.
(import (chezscheme) (tests harness)
        (vhc backend rep)
        (prefix (ychr ground-types core) core:))

;;; rep-width

(check-equal! "width lifted" 1 (rep-width core:lifted))
(check-equal! "width int" 1 (rep-width core:int))
(check-equal! "width double" 1 (rep-width core:double))
(check-equal! "width zero" 1 (rep-width core:zero))
(check-equal! "width tuple" 2 (rep-width (core:make-tuple (list core:int core:lifted))))
(check-equal! "width tuple with zero" 3
              (rep-width (core:make-tuple (list core:zero core:int core:lifted))))
(check-equal! "width nested tuple" 3
              (rep-width (core:make-tuple
                          (list core:int (core:make-tuple (list core:word core:double))))))
(check-equal! "width sum: its slots" 3
              (rep-width (core:make-sum (list core:word core:lifted core:int))))
(check-equal! "width tuple of a sum" 4
              (rep-width (core:make-tuple
                          (list core:lifted
                                (core:make-sum (list core:word core:lifted core:int))))))

;;; flat-reps

(check-equal! "flat lifted" (list core:lifted) (flat-reps core:lifted))
(check-equal! "flat zero" (list core:zero) (flat-reps core:zero))
(check-equal! "flat tuple, zero kept" (list core:zero core:lifted)
              (flat-reps (core:make-tuple (list core:zero core:lifted))))
(check-equal! "flat nested tuple" (list core:int core:zero core:double)
              (flat-reps (core:make-tuple
                          (list core:int
                                (core:make-tuple (list core:zero core:double))))))
(check-equal! "flat all-zero tuple" (list core:zero core:zero)
              (flat-reps (core:make-tuple (list core:zero core:zero))))
(check-equal! "flat sum: its slots" (list core:word core:lifted)
              (flat-reps (core:make-sum (list core:word core:lifted))))

;;; box-rep?

(check! "box int" (box-rep? core:int))
(check! "box addr" (box-rep? core:addr))
(check! "box unlifted" (box-rep? core:unlifted))
(check! "box double" (box-rep? core:double))
(check! "no box lifted" (not (box-rep? core:lifted)))
(check! "no box zero" (not (box-rep? core:zero)))
(check! "no box tuple" (not (box-rep? (core:make-tuple (list core:int)))))
(check! "no box sum" (not (box-rep? (core:make-sum (list core:int core:word)))))

;;; Sum slots (GHC's ubxSumRepType and layoutUbxSum)

(check-equal! "leaf-slot int" core:word (leaf-slot core:int))
(check-equal! "leaf-slot addr" core:word (leaf-slot core:addr))
(check-equal! "leaf-slot int64" core:word64 (leaf-slot core:int64))
(check-equal! "leaf-slot unlifted" core:unlifted (leaf-slot core:unlifted))
(check-equal! "leaf-slot zero" #f (leaf-slot core:zero))
;; GHC's doc example: [[Int],[Lifted],[Int,Float]].
(check-equal! "slots of the doc example"
              (list core:word core:lifted core:word core:float)
              (sum-slot-reps (list (list core:int) (list core:lifted)
                                   (list core:int core:float))))
;; Reps.hs sumA: (# Int | Double# | Word8# #).
(check-equal! "slots of sumA" (list core:word core:lifted core:word core:double)
              (sum-slot-reps (list (list core:lifted) (list core:double)
                                   (list core:word8))))
;; Reps.hs sumB: (# (# Int#, ByteArray# #) | Float# | Int64# | (# #) #):
;; the Int# goes in the word64 slot.
(check-equal! "slots of sumB" (list core:word core:unlifted core:word64 core:float)
              (sum-slot-reps (list (list core:int core:unlifted) (list core:float)
                                   (list core:int64) (list core:zero))))
;; Ext sumInc: (# Int# | () #).
(check-equal! "slots of sumInc" (list core:word core:lifted core:word)
              (sum-slot-reps (list (list core:int) (list core:lifted))))
(check-equal! "lifted and unlifted don't share" (list core:word core:lifted core:unlifted)
              (sum-slot-reps (list (list core:lifted) (list core:unlifted))))
(check-equal! "float and double don't share" (list core:word core:float core:double)
              (sum-slot-reps (list (list core:float) (list core:double))))
(check-equal! "one alternative: the tag" (list core:word)
              (sum-slot-reps (list (list core:int))))
;; Note [Translating unboxed sums to unboxed tuples] in GHC.Stg.Unarise:
;; (# (# Int#, Float# #) | Int# #) has a word and a float slot after
;; the tag; the Int# of the second alt goes in the word slot.
(check-equal! "slots of the Note's example" (list core:word core:word core:float)
              (sum-slot-reps (list (list core:int core:float) (list core:int))))
(check-equal! "layout of the first alt" '(0 1)
              (sum-layout (list core:word core:float) (list core:word core:float)))
(check-equal! "layout of the second alt" '(0)
              (sum-layout (list core:word core:float) (list core:word)))
;; Two word leaves take two slots: a word fits in word64.
(check-equal! "layout into word64 and word" '(0 1)
              (sum-layout (list core:word64 core:word) (list core:word core:word)))
(check-equal! "layout skips a slot that is not the leaf's" '(2)
              (sum-layout (list core:lifted core:word core:double) (list core:double)))
