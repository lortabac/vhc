(ychr-schema 2
  (module noset)
  (library (ychr ground-types noset))
  (type t ()
    (scheme t-type?)
    (constructor c noset__c (scheme make-c c?)
      (field x int (scheme c-x)))))
