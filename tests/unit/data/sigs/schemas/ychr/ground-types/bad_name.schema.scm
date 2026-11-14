(ychr-schema 1
  (module bad_name)
  (library (ychr ground-types bad_name))
  (type t (A)
    (constructor c bad_name__c (field x foo))))
