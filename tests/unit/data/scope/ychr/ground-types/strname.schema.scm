(ychr-schema 2
  (module strname)
  (library (ychr ground-types strname))
  (type t ()
    (scheme t-type?)
    (constructor "a b" strname__a (scheme make-a__u20__b a__u20__b?)
      (field x int (scheme a__u20__b-x a__u20__b-with-x)))))
