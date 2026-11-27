;;; No export of a (vhc runtime ...) library looks like a mangled name
;;; (Note [Mangled names] in (vhc backend names)): no %, and no :
;;; followed later by a dot. Generated code imports these next to the
;;; mangled names. An rt- test: it runs against both variants.
(import (chezscheme) (tests harness))

;; Is the name one that could clash with a mangled name?
(define (bad-name? s)
  (let ([cs (string->list s)])
    (or (and (memv #\% cs) #t)
        (let ([after-colon (memv #\: cs)])
          (and after-colon (memv #\. after-colon) #t)))))

(check! "bad-name?: a:b.c" (bad-name? "a:b.c"))
(check! "bad-name?: a.b:c is fine" (not (bad-name? "a.b:c")))
(check! "bad-name?: x%y" (bad-name? "x%y"))
(check! "bad-name?: plain" (not (bad-name? "force-thunk")))

(define (ends-with? str suffix)
  (let ([n (string-length str)] [m (string-length suffix)])
    (and (>= n m) (string=? (substring str (- n m) n) suffix))))

;; The .sls files under dir, at any depth, sorted. Skips dot-files and
;; dot-dirs, like CHECK_RUNTIME in the Makefile.
(define (sls-files dir)
  (list-sort
   string<?
   (apply append
          (map (lambda (name)
                 (let ([path (string-append dir "/" name)])
                   (cond
                     [(char=? (string-ref name 0) #\.) '()]
                     [(file-directory? path) (sls-files path)]
                     [(ends-with? name ".sls") (list path)]
                     [else '()])))
               (directory-list dir)))))

;; "vhc/runtime/prims.sls" -> (vhc runtime prims)
(define (path->name path)
  (let loop ([cs (string->list (substring path 0 (- (string-length path) 4)))]
             [part '()]
             [parts '()])
    (cond
      [(null? cs)
       (map string->symbol (reverse (cons (list->string (reverse part)) parts)))]
      [(char=? (car cs) #\/)
       (loop (cdr cs) '() (cons (list->string (reverse part)) parts))]
      [else (loop (cdr cs) (cons (car cs) part) parts)])))

;; Every (vhc runtime ...) library: the files, the umbrella when it
;; exists, and the generated config.
(define libraries
  (append (map path->name (sls-files "vhc/runtime"))
          (if (file-exists? "vhc/runtime.sls") '((vhc runtime)) '())
          '((vhc runtime config))))

(check! "some runtime libraries" (> (length libraries) 2))

(for-each
 (lambda (lib)
   (let ([bad (filter (lambda (x) (bad-name? (symbol->string x)))
                      (environment-symbols (environment lib)))])
     (check-equal! (format "names: ~s" lib) '() bad)))
 libraries)
