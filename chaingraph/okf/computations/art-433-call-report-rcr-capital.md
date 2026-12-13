---
type: Attested Computation
title: "Call Report Schedule RC-R (Regulatory Capital) Mapper — attested computation"
runtime: server
computation: "Kernel-backed evaluation for the regulatory_reporting decision, producing a hash-anchored OpenChainGraph artifact."
executor:
  resource: https://ainumbers.co/chaingraph/kernels/art-433-call-report-rcr-capital.kernel.mjs
  receipt: ["type", "system", "receiptFormat", "imageId", "seal", "journal"]
attester:
  resource: https://ainumbers.co/chaingraph/graph/nodes/art-433-call-report-rcr-capital.json#compute_images
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
---

# Call Report Schedule RC-R (Regulatory Capital) Mapper — attested computation

> §10.2 Attested Computation binding for [Call Report Schedule RC-R (Regulatory Capital) Mapper](../tools/art-433-call-report-rcr-capital.md).

## Executor

Kernel source: `chaingraph/kernels/art-433-call-report-rcr-capital.kernel.mjs`. A §18 zkVM compute-integrity
proof, when attached to an artifact this kernel produced, carries these receipt fields:
`type`, `system`, `receiptFormat`, `imageId`, `seal`, `journal` (SPEC.md §18.0).

## Attester

Kernel identity: `sha256:fad4a486bb246337f3bb0edbf3bf5a386ff79d704fbedd5fed54c4891a7a2a6a` (SPEC.md §17.1 `compute_images`) — a
content-addressed digest of this node's deployed kernel source, already published in the
Graph Index. Static and dereferenceable; nothing in OpenChainGraph verification depends on
this OKF bundle, and this concept asserts no execution event or `verified:` status.
