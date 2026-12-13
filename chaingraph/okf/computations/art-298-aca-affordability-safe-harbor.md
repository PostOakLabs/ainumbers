---
type: Attested Computation
title: "ACA Affordability Safe-Harbor Calculator — attested computation"
runtime: server
computation: "Kernel-backed evaluation for the compliance_mandate decision, producing a hash-anchored OpenChainGraph artifact."
executor:
  resource: https://ainumbers.co/chaingraph/kernels/art-298-aca-affordability-safe-harbor.kernel.mjs
  receipt: ["type", "system", "receiptFormat", "imageId", "seal", "journal"]
attester:
  resource: https://ainumbers.co/chaingraph/graph/nodes/art-298-aca-affordability-safe-harbor.json#compute_images
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
---

# ACA Affordability Safe-Harbor Calculator — attested computation

> §10.2 Attested Computation binding for [ACA Affordability Safe-Harbor Calculator](../tools/art-298-aca-affordability-safe-harbor.md).

## Executor

Kernel source: `chaingraph/kernels/art-298-aca-affordability-safe-harbor.kernel.mjs`. A §18 zkVM compute-integrity
proof, when attached to an artifact this kernel produced, carries these receipt fields:
`type`, `system`, `receiptFormat`, `imageId`, `seal`, `journal` (SPEC.md §18.0).

## Attester

Kernel identity: `sha256:22a80b6d301b03e2e72fdd148358f2ec4855bbfe907d845e7a5d8d4c42c5edfd` (SPEC.md §17.1 `compute_images`) — a
content-addressed digest of this node's deployed kernel source, already published in the
Graph Index. Static and dereferenceable; nothing in OpenChainGraph verification depends on
this OKF bundle, and this concept asserts no execution event or `verified:` status.
