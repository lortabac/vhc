(ychr-schema 2
  (module bad_scheme)
  (library (ychr ground-types bad_scheme))
  (type t (A)
    (scheme t-type?)
    (constructor c bad_scheme__c (scheme make-c c?)
      (field x scheme:nosuch (scheme c-x c-with-x)))))
