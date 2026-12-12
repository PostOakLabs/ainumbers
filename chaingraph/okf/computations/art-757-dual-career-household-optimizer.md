---
type: Attested Computation
title: "Dual-Career Household Optimizer — attested computation"
runtime: server
computation: "Kernel-backed evaluation for the career_workforce decision, producing a hash-anchored OpenChainGraph artifact."
executor:
  resource: https://ainumbers.co/chaingraph/kernels/art-757-dual-career-household-optimizer.kernel.mjs
  receipt: ["type", "system", "receiptFormat", "imageId", "seal", "journal"]
attester:
  resource: https://ainumbers.co/chaingraph/graph/nodes/art-757-dual-career-household-optimizer.json#compute_images
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
---

# Dual-Career Household Optimizer — attested computation

> §10.2 Attested Computation binding for [Dual-Career Household Optimizer](../tools/art-757-dual-career-household-optimizer.md).

## Executor

Kernel source: `chaingraph/kernels/art-757-dual-career-household-optimizer.kernel.mjs`. A §18 zkVM compute-integrity
proof, when attached to an artifact this kernel produced, carries these receipt fields:
`type`, `system`, `receiptFormat`, `imageId`, `seal`, `journal` (SPEC.md §18.0).

## Attester

Kernel identity: `sha256:14a399874014fc371a016873faa3104ec8df691ee9dc067ce383d2fade71e325` (SPEC.md §17.1 `compute_images`) — a
content-addressed digest of this node's deployed kernel source, already published in the
Graph Index. Static and dereferenceable; nothing in OpenChainGraph verification depends on
this OKF bundle, and this concept asserts no execution event or `verified:` status.
