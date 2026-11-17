(ychr-schema 2
  (module bad_param_args)
  (library (ychr ground-types bad_param_args))
  (type t (A)
    (scheme t-type?)
    (constructor c bad_param_args__c (scheme make-c c?)
      (field x (A int) (scheme c-x c-with-x)))))
