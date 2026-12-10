# hello: a cabal project for trunk-cabal

A library (`Greet`, in `src/`) and an exe (`hello`, in `app/`) that
uses it. Dependencies: `base` only, so it builds offline against the
boot db (`cabal.project` turns off the repositories).

- `make test` builds it with `tools/trunk-cabal.sh` and a fake
  backend and link (`tests/unit/trunk-cabal.ss`).
- With a store and a current `make trunk-build`:

      tools/trunk-cabal.sh tests/run/cabal/hello /tmp/w hello
      /tmp/w/hello | diff - tests/run/cabal/hello/hello.stdout

`hello.stdout` is what the exe prints.
