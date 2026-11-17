(ychr-schema 2
  (module bad_name)
  (library (ychr ground-types bad_name))
  (type t (A)
    (scheme t-type?)
    (constructor c bad_name__c (scheme make-c c?)
      (field x foo (scheme c-x c-with-x)))))
