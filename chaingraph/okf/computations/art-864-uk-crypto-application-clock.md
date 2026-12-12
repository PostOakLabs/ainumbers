---
type: Attested Computation
title: "UK Crypto Application Clock — attested computation"
runtime: server
computation: "Kernel-backed evaluation for the compliance_control decision, producing a hash-anchored OpenChainGraph artifact."
executor:
  resource: https://ainumbers.co/chaingraph/kernels/art-864-uk-crypto-application-clock.kernel.mjs
  receipt: ["type", "system", "receiptFormat", "imageId", "seal", "journal"]
attester:
  resource: https://ainumbers.co/chaingraph/graph/nodes/art-864-uk-crypto-application-clock.json#compute_images
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
---

# UK Crypto Application Clock — attested computation

> §10.2 Attested Computation binding for [UK Crypto Application Clock](../tools/art-864-uk-crypto-application-clock.md).

## Executor

Kernel source: `chaingraph/kernels/art-864-uk-crypto-application-clock.kernel.mjs`. A §18 zkVM compute-integrity
proof, when attached to an artifact this kernel produced, carries these receipt fields:
`type`, `system`, `receiptFormat`, `imageId`, `seal`, `journal` (SPEC.md §18.0).

## Attester

Kernel identity: `sha256:9fefbdbf948504e631723c956e6b92e9c870111013baf9d3cc8f640f4e2490e0` (SPEC.md §17.1 `compute_images`) — a
content-addressed digest of this node's deployed kernel source, already published in the
Graph Index. Static and dereferenceable; nothing in OpenChainGraph verification depends on
this OKF bundle, and this concept asserts no execution event or `verified:` status.
