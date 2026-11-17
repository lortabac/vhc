(ychr-schema 2
  (module ctorthree)
  (library (ychr ground-types ctorthree))
  (type t ()
    (scheme t-type?)
    (constructor c ctorthree__c (scheme make-c c? c-x)
      (field x int (scheme c-x c-with-x)))))
