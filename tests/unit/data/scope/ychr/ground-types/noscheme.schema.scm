(ychr-schema 2
  (module noscheme)
  (library (ychr ground-types noscheme))
  (type t ()
    (scheme t-type?)
    (constructor c noscheme__c (field x int (scheme c-x c-with-x)))))
