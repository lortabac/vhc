# Lowering fixtures

Hand-written Core for tests/unit/lower.ss. Each file reads and lints
clean; the test lowers it, compares each top with a datum, checks
that the module's decls are the file's, and runs a small scope walk
on the IR (every use carries its binding's record, evaluated flags of
binders, call and con arg counts, apply takes an evaluated fn,
tail atoms are in WHNF). Entries are one line each
(the canonical text, D163).

- erasure.vcore: casts, type args and type binders go; a cobndr is a
  zero-width param; a coarg body is void; a lam in expression position
  is let f = fun … in f.
- tail.vcore: the tail force (D123): lifted params and imported ids
  are forced; own funs, unlifted vars (int and unlifted) and literals
  are not; a top rec of lambdas is one fun per def.
- decls.vcore: an own data decl goes through to the IR module as is.
- calls.vcore: known funs (call, pap, over-application), unknown and
  imported heads (eval then apply), a head that is no var, a coarg
  arg (void), cast and type-lam heads.
- anf.vcore: args become atoms left to right: thunks, a lambda arg
  (fun), an under-applied fun (pap), an unlifted arg (eval); the rep
  of an unknown callee's param comes from its TYPE (a local fn, an
  imported fn, the extra arg of an over-application, a type lam's
  kind).

- cons.vcore: workers: nullary, lazy and strict fields, eta-expansion,
  I# of an Int# arg, cons as args (con rhs, or a thunk when a strict
  field needs a force or an unlifted arg needs an eval).
- reps.vcore: reps from types and decls: a State# param (zero), a
  type family param (lifted), an unlifted datatype (its con's var is
  unlifted, from the decl's kind).
