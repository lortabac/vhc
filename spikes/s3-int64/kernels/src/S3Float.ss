;;; The source of kernels/S3Float.vcore (spike S3, S06.T02). regen.sh
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; Module S3Float: a Mandelbrot loop in Float# (mandelF) and the same
;;; in Double# (mandelD). Pixel (px, py) has c = (px * 3/1024 - 2,
;;; py / 512 - 1); z <- z^2 + c until |z|^2 > 4 or 32 steps. Each
;;; gives the sum of the step counts. Three copies A, B, C of each.
;;;   rows py h w acc   the rows py ... h - 1
;;;   cols px w py acc  the pixels px ... w - 1 of row py
;;;   iter cr ci zr zi k
(import (chezscheme) (tests core-src) (s3 decls))

;; set-module! returns nothing: the define is only there because a
;; body can't have an expression before its defines.
(define module-set (set-module! "S3Float"))

(define copies '("A" "B" "C"))

;; The ops of one float type: rep, plus, minus, times, gt, from int,
;; literal rep, name part.
(define-record-type float-type (fields rep plus minus times gt from-int lit name))

(define float-ty
  (make-float-type 'float "plusFloat#" "minusFloat#" "timesFloat#" "gtFloat#" "int2Float#"
                   'float "F"))
(define double-ty
  (make-float-type 'double "+##" "-##" "*##" ">##" "int2Double#" 'double "D"))

(define (mandel f copy)
  (let* ([r (float-type-rep f)]
         [lit (lambda (v) `(lit ,(float-type-lit f) ,v))]
         [name (lambda (part) (string-append "mandel" (float-type-name f) part copy))]
         [plus (lambda (a b) `(prim ,(float-type-plus f) ,a ,b))]
         [minus (lambda (a b) `(prim ,(float-type-minus f) ,a ,b))]
         [times (lambda (a b) `(prim ,(float-type-times f) ,a ,b))]
         [gt (lambda (a b) `(prim ,(float-type-gt f) ,a ,b))]
         [from-int (lambda (a) `(prim ,(float-type-from-int f) ,a))])
    (list
     (deftop! (name "Rows") '((py int) (h int) (w int) (acc int)) 'int
       `(if (prim "==#" py h)
            acc
            (let ((a int (call ,(name "Cols") 0 w py acc)))
              (call ,(name "Rows") (prim "+#" py 1) h w a))))
     (deftop! (name "Cols") '((px int) (w int) (py int) (acc int)) 'int
       `(if (prim "==#" px w)
            acc
            (let ((cr ,r ,(plus (times (from-int 'px) (lit 3/1024)) (lit -2)))
                  (ci ,r ,(plus (times (from-int 'py) (lit 1/512)) (lit -1)))
                  (k int (call ,(name "Iter") cr ci ,(lit 0) ,(lit 0) 0)))
              (call ,(name "Cols") (prim "+#" px 1) w py (prim "+#" acc k)))))
     (deftop! (name "Iter") `((cr ,r) (ci ,r) (zr ,r) (zi ,r) (k int)) 'int
       `(if (prim "==#" k 32)
            k
            (let ((zr2 ,r ,(times 'zr 'zr))
                  (zi2 ,r ,(times 'zi 'zi)))
              (if ,(gt (plus 'zr2 'zi2) (lit 4))
                  k
                  (let ((zr3 ,r ,(plus (minus 'zr2 'zi2) 'cr))
                        (zi3 ,r ,(plus (times (times (lit 2) 'zr) 'zi) 'ci)))
                    (call ,(name "Iter") cr ci zr3 zi3 (prim "+#" k 1))))))))))

`((vhc-core 2)
  (header "main" "S3Float" (flags 1 () ()) () () #t)
  ,@(op-extids '("+#" "==#" "plusFloat#" "minusFloat#" "timesFloat#" "gtFloat#" "int2Float#"
                 "+##" "-##" "*##" ">##" "int2Double#"))
  ,@(sorted-extdecls (append ghc-extdecls (map (lambda (d) `(extdecl ,d)) s3-prim-decls)))
  ,@(apply append (map (lambda (c) (mandel float-ty c)) copies))
  ,@(apply append (map (lambda (c) (mandel double-ty c)) copies)))
