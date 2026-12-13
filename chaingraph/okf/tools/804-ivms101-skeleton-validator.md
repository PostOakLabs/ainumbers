---
type: DecisionTool
title: "IVMS101 Skeleton Validator"
description: "Structural and code-list validation of an IVMS 101.2023 travel-rule payload supplied as a ZERO-PII skeleton: every free-text leaf must be the literal SYNTHETIC or a {\"len\": n} max-length marker; country/name/address/identifier type codes are validated against the pinned code lists; cardinality, max-length, edition and the C1-C12 constraints (required entities, mutually exclusive natural/legal person branches, legal-name-present, valid address, national-identifier completeness, LEI/RA formats, transfer-path sequence integrity) are checked per the pinned standard. Output is paths, rule ids and verdicts only - the kernel never echoes a leaf value, and any real free-text leaf is refused by path. Exclusions: full ISO-3166 and GLEIF Registration Authority lists are checked at format level only; LEI convention is length-checked only on len markers; C2 date-in-past is evaluated against the pinned 2026-11-01 build date, not a runtime clock."
resource: https://ainumbers.co/chaingraph/804-ivms101-skeleton-validator.html
tags: ["compliance_control", "wave-141", "mcp:validate_ivms101_skeleton"]
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
sources:
  - resource: https://ainumbers.co/chaingraph/graph/nodes/804-ivms101-skeleton-validator.json
    title: "chaingraph.json shard entry"
  - resource: https://ainumbers.co/chaingraph/804-ivms101-skeleton-validator.html
    title: "public tool page"
---

# IVMS101 Skeleton Validator

> Exports a decision via MCP `validate_ivms101_skeleton` — mandate type `compliance_control`.

## Inputs

Typed `inputSchema` — see [tool page](https://ainumbers.co/chaingraph/804-ivms101-skeleton-validator.html).

## Outputs

A hash-anchored OpenChainGraph artifact (decision, not context).

## Chains

**Consumes:** _none (root node)_

**Feeds:** _terminal node_

## Attested computation

[executor + attester binding](../computations/804-ivms101-skeleton-validator.md) — §10.2.
