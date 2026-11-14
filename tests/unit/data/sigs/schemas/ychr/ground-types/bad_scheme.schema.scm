(ychr-schema 1
  (module bad_scheme)
  (library (ychr ground-types bad_scheme))
  (type t (A)
    (constructor c bad_scheme__c (field x scheme:nosuch))))
