---
type: Attested Computation
title: "CSDR Penalty Recompute (Caller Reference Price) — attested computation"
runtime: server
computation: "Kernel-backed evaluation for the compliance_mandate decision, producing a hash-anchored OpenChainGraph artifact."
executor:
  resource: https://ainumbers.co/chaingraph/kernels/art-543-csdr-penalty-recompute.kernel.mjs
  receipt: ["type", "system", "receiptFormat", "imageId", "seal", "journal"]
attester:
  resource: https://ainumbers.co/chaingraph/graph/nodes/art-543-csdr-penalty-recompute.json#compute_images
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
---

# CSDR Penalty Recompute (Caller Reference Price) — attested computation

> §10.2 Attested Computation binding for [CSDR Penalty Recompute (Caller Reference Price)](../tools/art-543-csdr-penalty-recompute.md).

## Executor

Kernel source: `chaingraph/kernels/art-543-csdr-penalty-recompute.kernel.mjs`. A §18 zkVM compute-integrity
proof, when attached to an artifact this kernel produced, carries these receipt fields:
`type`, `system`, `receiptFormat`, `imageId`, `seal`, `journal` (SPEC.md §18.0).

## Attester

Kernel identity: `sha256:1df69a141445ea8850287ee7f3b93d7cade802623af90dda066e9bbdcdf6c823` (SPEC.md §17.1 `compute_images`) — a
content-addressed digest of this node's deployed kernel source, already published in the
Graph Index. Static and dereferenceable; nothing in OpenChainGraph verification depends on
this OKF bundle, and this concept asserts no execution event or `verified:` status.
