(ychr-schema 1
  (module bad_fun)
  (library (ychr ground-types bad_fun))
  (type t (A)
    (constructor c bad_fun__c (field x ("->" x)))))
