;;; (vhc backend rep): flat-reps, rep-width and box-rep?.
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
