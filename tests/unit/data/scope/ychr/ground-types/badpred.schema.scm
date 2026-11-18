(ychr-schema 2
  (module badpred)
  (library (ychr ground-types badpred))
  (type t ()
    (scheme t-type?)
    (constructor c badpred__c (scheme c c))))
