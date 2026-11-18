(ychr-schema 2
  (module nocons)
  (library (ychr ground-types nocons))
  (type t ()
    (scheme t-type?))
  (type v ())
  (type u (A) opaque))
