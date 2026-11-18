(ychr-schema 2
  (module bad_form)
  (library (ychr ground-types bad_form))
  (type t (A)
    (scheme t-type?)
    (constructor c bad_form__c (scheme make-c c?)
      (field x 1 (scheme c-x c-with-x)))))
