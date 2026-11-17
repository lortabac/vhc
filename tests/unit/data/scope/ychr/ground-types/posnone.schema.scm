(ychr-schema 2
  (module posnone)
  (library (ychr ground-types posnone))
  (type t ()
    (scheme t-type?)
    (constructor c posnone__c (scheme make-c c?)
      (field #f int (scheme)))))
