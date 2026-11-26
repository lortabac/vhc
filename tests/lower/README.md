# Lowering fixtures

Hand-written Core for tests/unit/lower.ss. Each file reads and lints
clean; the test lowers it, compares each top with a datum, and checks
that the module's decls are the file's. Entries are one line each
(the canonical text, D163).

- erasure.vcore: casts, type args and type binders go; a cobndr is a
  zero-width param; a coarg body is void; a lam in expression position
  is let f = fun … in f.
- tail.vcore: the tail force (D123): lifted params and imported ids
  are forced; own funs, unlifted vars (int and unlifted) and literals
  are not; a top rec of lambdas is one fun per def.
- decls.vcore: an own data decl goes through to the IR module as is.
