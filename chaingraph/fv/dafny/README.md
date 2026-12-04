# Dafny proofs for ChainGraph kernels

This directory publishes, for each kernel that carries a Dafny proof, the four
artifacts a reader needs in order to re-check the claim without trusting us:

```
chaingraph/fv/dafny/
  README.md                       this file
  proof-record.schema.json        the shape every proof-record.json must have
  <tool_id>/
    model.dfy                     the Dafny model (self-contained, no includes)
    spec.md                       the properties the model proves, in plain English
    fixtures.json                 the golden vectors used for the differential twin replay
    proof-record.json             the "receipt": verify, vacuity, mutation, twin numbers
```

## What is claimed, and what is not

Every claim here is about the **Dafny model**, proved by machine over exact
rationals (`real` in Dafny is exact, not IEEE-754). The link from the model to
the shipped JavaScript kernel is **measured, not proved**: a differential twin
replay compares the Dafny-compiled twin against the kernel's recorded outputs
on the published golden vectors, and `proof-record.json` states the measured
maximum divergence. No file in this tree says or implies that any shipped
kernel is "proved correct".

Each `proof-record.json` also states the mutation kill rate: the share of
small specification and body mutants of the model that verification catches.
The publish gate is at least 0.80 under the scorer's exclusion rules (malformed
mutants, wrapper methods, lemmas and vacuous clauses are excluded from the
denominator), so the number cannot be padded by trivial mutants.

## Re-check a proof locally, three commands

```
dotnet tool install --global dafny --version 4.11.0
git clone https://github.com/PostOakLabs/ainumbers && cd ainumbers
dafny verify chaingraph/fv/dafny/<tool_id>/model.dfy
```

`dafny verify` must print `0 errors` on the pinned toolchain (Dafny 4.11.0 with
its bundled Z3).

## Deeper checks

- **Record shape and digests**: `node scripts/check-fv-pilot-badge.mjs --check`
  re-validates every `proof-record.json` against `proof-record.schema.json` and
  re-computes the `model_digest`, `spec_digest` and kernel digests against the
  files in the tree.
- **Mutation kill rate**: `oss/fv-dafny/` ships the zero-dependency scorer and
  twin driver, so the kill rate can be re-derived from a published folder.
- **CI**: the `dafny-verify` workflow re-runs `dafny verify` on every model with
  the pinned toolchain. A red on an *unchanged* proof is a non-blocking
  quarantine for review, never a merge blocker; a kernel edit drops the badge
  instead, through the digest check in `scripts/check-fv-pilot-badge.mjs`.

## Badges

The class C badge "Machine-checked proof (Dafny)" is derived, never authored,
from `chaingraph/fv-pilot/<tool_id>.json` records: the badge shows only while
the recorded kernel digest still matches the kernel's current bytes. Which
kernels carry a proof, and which do not, is stated on the methods page; the
absence of a folder here means the kernel has no machine proof.

## Proof folders published without a badge

The following 37 folders are published as proof folders only. Their
`chaingraph/fv-pilot/` records are unchanged, so none of them carries the class
C badge. Each `proof-record.json` was produced by a fresh re-run of the four
gates on the exact published bytes.

`art-58`, `art-651`, `art-394`, `art-287`, `art-558`, `art-433`, `art-601`,
`art-224`, `art-418`, `art-199`, `art-393`, `art-85`, `art-413`, `art-293`,
`art-213`, `art-491`, `art-362`, `art-241`, `art-687`, `art-47`, `art-206`,
`art-401`, `art-673`, `art-208`, `art-82`, `art-192`, `art-397`, `art-193`,
`art-194`, `art-550`, `art-349`, `art-676`, `art-674`, `art-678`, `art-677`,
`art-57`, `art-657`.

Where a folder's replay needed an adaptation, the adaptation is named in the
`claim` field of its `proof-record.json` and in a Notes section of its
`spec.md`:

- `art-558`: one compare path outside the replayed output payload was removed.
- `art-687`, `art-47`, `art-206`, `art-401`: the twin driver was adapted to
  return the output payload.
- `art-676`, `art-674`, `art-678`, `art-677`, `art-57`: the twin driver was
  wrapped in a Proxy that maps double-underscore field names to the
  quadruple-underscore names Dafny generates.
- `art-82`: two commented-out ensures blocks were deleted from the model, each
  duplicating an active clause; see `DEADCOMMENT-DISCLOSURE.json` in its folder.

The driver and compare-file adaptations touch only the replay harness; the
model's verification result does not depend on them.
