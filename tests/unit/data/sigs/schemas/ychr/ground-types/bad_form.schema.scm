(ychr-schema 1
  (module bad_form)
  (library (ychr ground-types bad_form))
  (type t (A)
    (constructor c bad_form__c (field x 1))))
