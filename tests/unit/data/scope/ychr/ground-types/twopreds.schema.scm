(ychr-schema 2
  (module twopreds)
  (library (ychr ground-types twopreds))
  (type t ()
    (scheme t-type? t-type2?)
    (constructor c twopreds__c (scheme c c?))))
