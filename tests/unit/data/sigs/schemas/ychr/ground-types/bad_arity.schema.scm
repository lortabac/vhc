(ychr-schema 1
  (module bad_arity)
  (library (ychr ground-types bad_arity))
  (type t (A)
    (constructor c bad_arity__c (field x (scheme:opt)))))
