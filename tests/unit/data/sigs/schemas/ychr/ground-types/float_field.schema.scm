(ychr-schema 2
  (module float_field)
  (library (ychr ground-types float_field))
  (type t (A)
    (scheme t-type?)
    (constructor c float_field__c (scheme make-c c?)
      (field x float (scheme c-x c-with-x)))))
