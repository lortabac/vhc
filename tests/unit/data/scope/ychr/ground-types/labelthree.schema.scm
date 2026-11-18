(ychr-schema 2
  (module labelthree)
  (library (ychr ground-types labelthree))
  (type t ()
    (scheme t-type?)
    (constructor c labelthree__c (scheme make-c c?)
      (field x int (scheme c-x c-with-x c-y)))))
