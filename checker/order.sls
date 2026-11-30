;;; Library order: which libraries to check, and in what order (spec
;;; §2.3, Library order).
(library (checker order)
  (export library-order project-name? project-imports)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (checker util)
          (checker read)
          (checker header)
          (checker scope)
          (checker graph)
          (prefix (ychr ground-types sx) sx:)
          (prefix (ychr ground-types scope) scope:)
          (prefix (ychr ground-types check_diag) diag:))

  #| Note [Library order]

  library-order takes the headers the driver parsed and:

  - keeps the project libraries only. (vhc std), (vhc match), the
    trusted (ychr ...) libraries, (vhc runtime prims), (vhc runtime
    exception), (vhc runtime) and the built-ins are never checked,
    and neither is a library named like one of them ((rnrs mine));
  - reports a name that doesn't follow the path (library_path). The
    library is still checked. It is a suffix rule: a/b/c.sls or
    .../a/b/c.sls. It doesn't prove that Chez finds this file;
  - drops a second library with the same name (duplicate_library);
  - chases: a project library that a kept one imports, and that is not
    there, is read from the roots and checked too, and so on. If it is
    not found, doesn't read, has a bad header or holds another name,
    we add nothing: library-scope! reports it at the import. When the
    file doesn't read or has a bad header, we also report its own
    diags, as for a chased library that we keep;
  - sorts the libraries in dependency order, with strongly-connected.
    Each group of libraries that import each other (an SCC) gives one
    import_cycle, at the import of its first library, with a note at
    each other import of a shortest cycle through it. These libraries
    stay in the output, so their syntax is still checked.
  |#

  ;; The state of one run. roots: where to chase. found: name to
  ;; header. tried: the names chased, as a set. libs: the kept headers,
  ;; last first. diags: last first.
  (define-record-type work
    (fields roots found tried (mutable libs) (mutable diags))
    (sealed #t))

  ;; The libraries to check, in dependency order, and the diags.
  ;; headers: the libraries the driver read, in its order. roots: the
  ;; dirs to chase imports in ('() turns the chase off). The result
  ;; also holds the chased headers, and the diags hold their read and
  ;; header diags. See Note [Library order].
  (define (library-order roots headers)
    (let ([w (make-work roots (make-hashtable equal-hash equal?)
                        (make-hashtable equal-hash equal?) '() '())])
      (for-each (lambda (h) (add-given! w h)) headers)
      (chase-all! w)
      (let* ([libs (list->vector (reverse (work-libs w)))]
             [edges (library-edges libs)]
             [succs (vector-map (lambda (es) (map fst es)) edges)]
             [sccs (strongly-connected (vector-length libs) succs)])
        (for-each (lambda (scc)
                    (when (cyclic-scc? succs scc)
                      (report! w (cycle-diag libs edges (find-cycle succs scc)))))
                  sccs)
        (values (map (lambda (v) (vector-ref libs v)) (append-lists sccs))
                (reverse (work-diags w))))))

  ;;; Diags

  (define (report! w d)
    (work-diags-set! w (cons d (work-diags w))))

  (define (header-name h)
    (sx:at-node (scope:header-name h)))

  (define (name-loc h)
    (sx:at-loc (scope:header-name h)))

  ;;; Kept libraries

  (define (add! w h)
    (hashtable-set! (work-found w) (header-name h) h)
    (work-libs-set! w (cons h (work-libs w))))

  ;; Adds h, a header the driver gave, if it is a project library.
  (define (add-given! w h)
    (let* ([name (header-name h)]
           [first-h (hashtable-lookup (work-found w) name)])
      (cond
        [(not (project-name? name)) (void)]
        [first-h
         (report! w (diag:make-diag diag:error (name-loc h) diag:duplicate_library
                                    (format "library ~s is defined twice" name)
                                    (list (diag:make-note (name-loc first-h)
                                                          "first defined here"))))]
        [else
         (unless (path-follows-name? (scope:header-file h) name)
           (report! w (diag:make-diag
                       diag:error (name-loc h) diag:library_path
                       (format "library ~s must be in a file whose path ends in ~a.sls"
                               name (name->path name))
                       '())))
         (add! w h)])))

  ;; Is name a project library, one that is checked?
  (define (project-name? name)
    (match (library-kind name)
      [(scope:k_chez) #f]
      [(scope:k_rnrs) #f]
      [(scope:k_std) #f]
      [(scope:k_match) #f]
      [(scope:k_ground _) #f]
      [(scope:k_trusted) #f]
      [(scope:k_project) #t]))

  ;; Is path a/b/c.sls, or does it end in /a/b/c.sls, for (a b c)?
  (define (path-follows-name? path name)
    (let ([rel (string-append (name->path name) ".sls")])
      (or (string=? path rel)
          (ends-with? path (string-append "/" rel)))))

  (define (ends-with? str suffix)
    (let ([n (string-length str)]
          [k (string-length suffix)])
      (and (>= n k)
           (string=? (substring str (- n k) n) suffix))))

  ;;; Chase

  ;; Chases the imports of every kept library, the chased ones too, in
  ;; the order they are found. todo: the queue. later: what goes after
  ;; it, last first.
  (define (chase-all! w)
    (let loop ([todo (reverse (work-libs w))] [later '()])
      (match todo
        [() (unless (null? later) (loop (reverse later) '()))]
        [(cons h rest) (loop rest (chase-imports! w h later))])))

  ;; later with the headers chased for the imports of h in front, last
  ;; first.
  (define (chase-imports! w h later)
    (fold-left (lambda (acc e)
                 (let ([new (chase! w (fst e))])
                   (if new (cons new acc) acc)))
               later
               (project-imports h)))

  ;; Marks name as tried. Returns its header, and adds it, when name is
  ;; new and its file reads. Else none.
  (define (chase! w name)
    (cond
      [(or (hashtable-contains? (work-found w) name)
           (hashtable-contains? (work-tried w) name))
       none]
      [else
       (hashtable-set! (work-tried w) name #t)
       (let ([path (library-file (work-roots w) name)])
         (if path (read-header! w name path) none))]))

  ;; Reads the header of name at path, and adds it. none when it
  ;; doesn't read, its header doesn't parse or it holds another name.
  ;; The file's diags are reported, except when it holds another name.
  ;; Raises when the file can't be read (bad UTF-8).
  (define (read-header! w name path)
    (let-values ([(s read-diags) (read-library path (read-file->string path))])
      (cond
        [(not s) (report-all! w read-diags) none]
        [else
         (let-values ([(h header-diags) (parse-header path s)])
           (cond
             [(not h) (report-all! w (append read-diags header-diags)) none]
             [(not (equal? (header-name h) name)) none]
             [else
              (report-all! w (append read-diags header-diags))
              (add! w h)
              (some h)]))])))

  (define (report-all! w diags)
    (for-each (lambda (d) (report! w d)) diags))

  ;;; Graph

  ;; The project libraries h imports, as (name . loc), in import order.
  ;; loc is the library name in the import.
  (define (project-imports h)
    (filter (lambda (e) (project-name? (fst e)))
            (map spec-library (scope:header-imports h))))

  ;; The library of an import set, as (name . loc).
  (define (spec-library a)
    (match (sx:at-node a)
      [(sx:i_library name) (pair name (sx:at-loc a))]
      [(sx:i_only inner _) (spec-library inner)]
      [(sx:i_except inner _) (spec-library inner)]
      [(sx:i_prefix inner _) (spec-library inner)]
      [(sx:i_rename inner _) (spec-library inner)]))

  ;; For each library in libs, its imports of libraries in libs, as
  ;; (index . loc), in import order.
  (define (library-edges libs)
    (let ([index (make-hashtable equal-hash equal?)])
      (for-each-index (vector-length libs)
                      (lambda (v) (hashtable-set! index (lib-name libs v) v)))
      (vector-map (lambda (h)
                    (fold-right (lambda (e acc)
                                  (let ([v (hashtable-lookup index (fst e))])
                                    (if v (cons (pair v (snd e)) acc) acc)))
                                '()
                                (project-imports h)))
                  libs)))

  ;;; Cycles

  ;; The import_cycle diag of cycle, (v0 ... vk) as find-cycle gives it.
  ;; It sits at v0's import of v1, with a note at each other import.
  (define (cycle-diag libs edges cycle)
    (let* ([steps (map pair cycle (append (cdr cycle) (list (car cycle))))]
           [names (map (lambda (v) (lib-name libs v))
                       (append cycle (list (car cycle))))])
      (diag:make-diag diag:error (step-loc edges (car steps)) diag:import_cycle
                      (cycle-message names)
                      (map (lambda (step) (step-note libs edges step)) (cdr steps)))))

  ;; "(b) imports (a) here", for step, (from . to).
  (define (step-note libs edges step)
    (diag:make-note (step-loc edges step)
                    (format "~s imports ~s here"
                            (lib-name libs (fst step)) (lib-name libs (snd step)))))

  (define (lib-name libs v)
    (header-name (vector-ref libs v)))

  ;; Where the library (fst step) first imports (snd step).
  (define (step-loc edges step)
    (let ([e (find (lambda (e) (= (fst e) (snd step))) (vector-ref edges (fst step)))])
      (if e
          (snd e)
          (error 'step-loc "no such import" step))))

  ;; "import cycle: (a) imports (b), which imports (a)". names: the
  ;; libraries of the cycle, with the first one again at the end.
  (define (cycle-message names)
    (call-with-string-output-port
     (lambda (port)
       (display (format "import cycle: ~s imports ~s" (car names) (cadr names)) port)
       (for-each (lambda (name) (display (format ", which imports ~s" name) port))
                 (cddr names))))))
