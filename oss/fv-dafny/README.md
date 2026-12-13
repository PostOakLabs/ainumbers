# oss/fv-dafny -- portable scorers for the published Dafny proofs

Zero-dependency Node scripts (node: builtins only) so anyone can re-derive the
mutation kill rate published in a `chaingraph/fv/dafny/<tool_id>/proof-record.json`
without access to the pipeline that produced it.

| file | what it does |
|---|---|
| `dafny-mutate.mjs` | mutation scorer: generates S1/S2/S3/B mutants of `model.dfy`, applies the exclusion rules (R1 identity, R2 duplicate, R3 redundant spec, R4 malformed, R5 wrapper methods, R6 lemmas, R7 vacuous clauses), verifies each remaining mutant with Dafny, prints `killed/executed (rate, gate)`. Exit 0 when the rate is at least 0.80. |
| `vacuous-clauses.mjs` | the R7 probe: re-verifies each single-line TwinCompute ensures clause in a probe method whose outputs are arbitrary; a clause that still verifies says nothing about the computation and is excluded. |
| `dafny-vacuity.mjs` | vacuity controls: each lemma gets an `ensures false` control that must fail to verify; a control that verifies means the lemma's hypotheses are unsatisfiable (a live finding). |
| `rescore-v3.mjs` | re-scores an existing `mutation-log.v2.json` under the current rules without re-running Dafny. |

## Usage

```
dotnet tool install --global dafny --version 4.11.0
node dafny-mutate.mjs <folder-with-model.dfy> --out <scratch-dir> 60
```

`dafny-mutate.mjs` needs the `DAFNY` environment variable (or a `dafny` on
PATH) pointing at Dafny 4.x; the `--out` directory receives the log and the
generated mutants, so the published folder itself is never written to. A
published folder carries only `model.dfy`, so the scorer's optional
differential replay leg for B-family mutants is inactive there (no twin driver
present) and B mutants are judged by Dafny verify errors alone. Every kill
rate published to date was derived under exactly those conditions.

The per-kernel twin replay (the differential check against `fixtures.json`)
uses a small driver specific to each kernel's compiled twin; it is not generic
tooling and is not shipped here. The published `proof-record.json` states the
replay method, vector count and measured maximum divergence.
