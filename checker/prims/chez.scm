;;; Types of Chez primitives, from (chezscheme). (rnrs ...) names that
;;; differ from Chez's are r6rs:X. Format: Note [Signature tables] in
;;; (checker sigs).
(signatures (chezscheme)
  ;; Typed by rules of the checker (the special names of (checker ast)).
  (special not values apply error format printf raise)
  (car ((list a)) -> a)
  (cdr ((list a)) -> (list a))
  (cons (a (list a)) -> (list a))
  (list (a *) -> (list a))
  (+ (number *) -> number)
  (- (number number *) -> number)
  (map ((fun (a) b) (list a)) -> (list b)
       ((fun (a b) c) (list a) (list b)) -> (list c))
  (void () -> void)
  (eq? (a a) -> bool)
  (r6rs:= (number number number *) -> bool))
