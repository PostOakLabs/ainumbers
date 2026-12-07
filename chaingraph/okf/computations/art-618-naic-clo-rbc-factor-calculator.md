---
type: Attested Computation
title: "NAIC CLO/CBO/CDO Tranche RBC Factor Calculator — attested computation"
runtime: server
computation: "Kernel-backed evaluation for the compliance_control decision, producing a hash-anchored OpenChainGraph artifact."
executor:
  resource: https://ainumbers.co/chaingraph/kernels/art-618-naic-clo-rbc-factor-calculator.kernel.mjs
  receipt: ["type", "system", "receiptFormat", "imageId", "seal", "journal"]
attester:
  resource: https://ainumbers.co/chaingraph/graph/nodes/art-618-naic-clo-rbc-factor-calculator.json#compute_images
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
---

# NAIC CLO/CBO/CDO Tranche RBC Factor Calculator — attested computation

> §10.2 Attested Computation binding for [NAIC CLO/CBO/CDO Tranche RBC Factor Calculator](../tools/art-618-naic-clo-rbc-factor-calculator.md).

## Executor

Kernel source: `chaingraph/kernels/art-618-naic-clo-rbc-factor-calculator.kernel.mjs`. A §18 zkVM compute-integrity
proof, when attached to an artifact this kernel produced, carries these receipt fields:
`type`, `system`, `receiptFormat`, `imageId`, `seal`, `journal` (SPEC.md §18.0).

## Attester

Kernel identity: `sha256:b276ab0180f43c84228abc5e3ef91dac0d7b208f6e1288fa5a620a7dee6a3a21` (SPEC.md §17.1 `compute_images`) — a
content-addressed digest of this node's deployed kernel source, already published in the
Graph Index. Static and dereferenceable; nothing in OpenChainGraph verification depends on
this OKF bundle, and this concept asserts no execution event or `verified:` status.
