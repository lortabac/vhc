(ychr-schema 1
  (module bad_param_args)
  (library (ychr ground-types bad_param_args))
  (type t (A)
    (constructor c bad_param_args__c (field x (A int)))))
