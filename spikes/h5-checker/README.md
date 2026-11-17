# h5-checker

H5 scale spike (throwaway, not in make build). Does the checker's time
grow linearly with the size of one library?

gen.ss writes one library per shape and size (1k-20k lines) under
build/h5-scale; run.sh runs tools/bench-check.ss on each one alone (3
rounds + warm-up, no compile except flat) and prints a table plus, per
shape, the marginal ms per 1000 lines at 2k-5k and 10k-20k, their
ratio (growth), for types_ms and front_ms, and a verdict on types_ms
only: <= 1.5 linear, 1.5-2 re-run with 5 rounds, more not linear.
front_ms is a few ms per 1000 lines and its growth flips with where
a GC lands, so it gets no verdict. The low marginal starts at 2k because one GC
(13-15 ms) is a big share of the 1k times. See the header of run.sh
for the shapes.

Run from the repo root: sh spikes/h5-checker/run.sh
Writes only under build/h5-scale. Results: spec D155.
