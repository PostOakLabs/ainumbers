---
type: Attested Computation
title: "HOEPA High-Cost Mortgage Trigger Test — attested computation"
runtime: server
computation: "Kernel-backed evaluation for the compliance_mandate decision, producing a hash-anchored OpenChainGraph artifact."
executor:
  resource: https://ainumbers.co/chaingraph/kernels/art-234-test-hoepa-high-cost.kernel.mjs
  receipt: ["type", "system", "receiptFormat", "imageId", "seal", "journal"]
attester:
  resource: https://ainumbers.co/chaingraph/graph/nodes/art-234-test-hoepa-high-cost.json#compute_images
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
---

# HOEPA High-Cost Mortgage Trigger Test — attested computation

> §10.2 Attested Computation binding for [HOEPA High-Cost Mortgage Trigger Test](../tools/art-234-test-hoepa-high-cost.md).

## Executor

Kernel source: `chaingraph/kernels/art-234-test-hoepa-high-cost.kernel.mjs`. A §18 zkVM compute-integrity
proof, when attached to an artifact this kernel produced, carries these receipt fields:
`type`, `system`, `receiptFormat`, `imageId`, `seal`, `journal` (SPEC.md §18.0).

## Attester

Kernel identity: `sha256:cb48e3115d0088a95b4a2e117c24ab0457141484faf604e704bf4c9d534a087c` (SPEC.md §17.1 `compute_images`) — a
content-addressed digest of this node's deployed kernel source, already published in the
Graph Index. Static and dereferenceable; nothing in OpenChainGraph verification depends on
this OKF bundle, and this concept asserts no execution event or `verified:` status.
