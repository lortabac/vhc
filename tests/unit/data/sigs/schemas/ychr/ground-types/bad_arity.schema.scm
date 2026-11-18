(ychr-schema 2
  (module bad_arity)
  (library (ychr ground-types bad_arity))
  (type t (A)
    (scheme t-type?)
    (constructor c bad_arity__c (scheme make-c c?)
      (field x (scheme:opt) (scheme c-x c-with-x)))))
