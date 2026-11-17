(ychr-schema 2
  (module bad_fun)
  (library (ychr ground-types bad_fun))
  (type t (A)
    (scheme t-type?)
    (constructor c bad_fun__c (scheme make-c c?)
      (field x ("->" x) (scheme c-x c-with-x)))))
