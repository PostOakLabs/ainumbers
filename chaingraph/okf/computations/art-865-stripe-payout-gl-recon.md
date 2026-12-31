---
type: Attested Computation
title: "Stripe Payout to GL and Bank Tie-Out — attested computation"
runtime: server
computation: "Kernel-backed evaluation for the attestation_mandate decision, producing a hash-anchored OpenChainGraph artifact."
executor:
  resource: https://ainumbers.co/chaingraph/kernels/art-865-stripe-payout-gl-recon.kernel.mjs
  receipt: ["type", "system", "receiptFormat", "imageId", "seal", "journal"]
attester:
  resource: https://ainumbers.co/chaingraph/graph/nodes/art-865-stripe-payout-gl-recon.json#compute_images
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
---

# Stripe Payout to GL and Bank Tie-Out — attested computation

> §10.2 Attested Computation binding for [Stripe Payout to GL and Bank Tie-Out](../tools/art-865-stripe-payout-gl-recon.md).

## Executor

Kernel source: `chaingraph/kernels/art-865-stripe-payout-gl-recon.kernel.mjs`. A §18 zkVM compute-integrity
proof, when attached to an artifact this kernel produced, carries these receipt fields:
`type`, `system`, `receiptFormat`, `imageId`, `seal`, `journal` (SPEC.md §18.0).

## Attester

Kernel identity: `sha256:5fa973b39dc35115057a0a746586c8297d45fce704c31715df3a0cce1ea49852` (SPEC.md §17.1 `compute_images`) — a
content-addressed digest of this node's deployed kernel source, already published in the
Graph Index. Static and dereferenceable; nothing in OpenChainGraph verification depends on
this OKF bundle, and this concept asserts no execution event or `verified:` status.
