(ychr-schema 2
  (module ctorone)
  (library (ychr ground-types ctorone))
  (type t ()
    (scheme t-type?)
    (constructor c ctorone__c (scheme c?))))
