---
type: DecisionTool
title: "EUDI Wallet Credential-Acceptance Readiness Checker"
description: "Educational EUDI Wallet readiness screening for synthetic PID, QEAA and EAA inputs against ARF v1.4 reference indicators. Flags selected input checks and gives conditional acceptance rules as reference; it does not verify credentials or determine compliance. Member-state wallet provision Dec 2026; Dec 2027 acceptance deadline for covered private relying parties."
resource: https://ainumbers.co/chaingraph/art-13-eudi-wallet-credential-readiness-checker.html
tags: ["compliance_mandate", "wave-2", "mcp:check_eudi_readiness"]
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
sources:
  - resource: https://ainumbers.co/chaingraph/graph/nodes/art-13-eudi-wallet-credential-readiness-checker.json
    title: "chaingraph.json shard entry"
  - resource: https://ainumbers.co/chaingraph/art-13-eudi-wallet-credential-readiness-checker.html
    title: "public tool page"
---

# EUDI Wallet Credential-Acceptance Readiness Checker

> Exports a decision via MCP `check_eudi_readiness` — mandate type `compliance_mandate`.

**Deadline:** 2026-12 — EUDI Wallet member-state provision 24 December 2026; Art. 5f(2) acceptance for covered private relying parties 24 December 2027; AMLR general application 10 July 2027 (separate from the eIDAS dates)

## Inputs

Typed `inputSchema` — see [tool page](https://ainumbers.co/chaingraph/art-13-eudi-wallet-credential-readiness-checker.html).

## Outputs

A hash-anchored OpenChainGraph artifact (decision, not context).

## Chains

**Consumes:** _none (root node)_

**Feeds:** [Agent Identity & Authorization Attestation Checker](./art-04-agent-identity-attestation-checker.md), [AP2 Prompt Template Generator](./ptg-01-ap2-prompt-template-generator.md)

## Attested computation

[executor + attester binding](../computations/art-13-eudi-wallet-credential-readiness-checker.md) — §10.2.
