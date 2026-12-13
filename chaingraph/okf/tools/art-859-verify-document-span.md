---
type: DecisionTool
title: "Verify Document Span"
description: "Checks that one input value is bound to a stated place in a supplied document, using a span record of profile ocg-document-span@1. It runs four steps in order: the document digest and byte count equal the record, the named locator resolves (an RFC 4180 cell by record, column and header with an optional unique row key, or an RFC 6901 pointer into a JSON document), the extracted string equals the recorded lexical byte for byte, and the lexical, after one of four declared normalizations (string-exact, decimal-plain, integer-plain, date-iso), equals the value at the record pointer in the supplied policy parameters. It returns the section 23.2 report shape: verified only when all four steps ran and passed, external only when no document was supplied and the record is complete, failed otherwise, with a named reason code. A repeated row key, a duplicate header, a grouped number, a currency symbol, an exponent, a non-calendar date and an unknown extractor digest are all refused, never guessed. Declared split: the zkVM guest has no document hash, so the caller supplies the document sha256 (the page computes it with WebCrypto) and the published kernel digest list, and the receipt says so. A passing result means the value is bound to this document at this location; it does not show that the document is accurate, genuine or from any particular origin. Sending a document to the hosted tool sends it to a server; the page path needs none."
resource: https://ainumbers.co/chaingraph/art-859-verify-document-span.html
tags: ["compliance_control", "wave-154", "mcp:compute_verify_document_span"]
timestamp: 2026-07-14
generated: { by: "ainumbers/generate-okf", at: "2026-07-14" }
status: stable
sources:
  - resource: https://ainumbers.co/chaingraph/graph/nodes/art-859-verify-document-span.json
    title: "chaingraph.json shard entry"
  - resource: https://ainumbers.co/chaingraph/art-859-verify-document-span.html
    title: "public tool page"
---

# Verify Document Span

> Exports a decision via MCP `compute_verify_document_span` — mandate type `compliance_control`.

## Inputs

Typed `inputSchema` — see [tool page](https://ainumbers.co/chaingraph/art-859-verify-document-span.html).

## Outputs

A hash-anchored OpenChainGraph artifact (decision, not context).

## Chains

**Consumes:** _none (root node)_

**Feeds:** _terminal node_

## Attested computation

[executor + attester binding](../computations/art-859-verify-document-span.md) — §10.2.
