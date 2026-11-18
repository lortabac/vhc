(ychr-schema 2
  (module posset)
  (library (ychr ground-types posset))
  (type t ()
    (scheme t-type?)
    (constructor c posset__c (scheme make-c c?)
      (field #f int (scheme c-1 c-with-1)))))
