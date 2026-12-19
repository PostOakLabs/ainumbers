# Verify Document Span

Checks that one input value is bound to a stated place in a supplied document, using a span record of profile ocg-document-span@1. It runs four steps in order: the document digest and byte count equal the record, the named locator resolves (an RFC 4180 cell by record, column and header with an optional unique row key, or an RFC 6901 pointer into a JSON document), the extracted string equals the recorded lexical byte for byte, and the lexical, after one of four declared normalizations (string-exact, decimal-plain, integer-plain, date-iso), equals the value at the record pointer in the supplied policy parameters. It returns the section 23.2 report shape: verified only when all four steps ran and passed, external only when no document was supplied and the record is complete, failed otherwise, with a named reason code. A repeated row key, a duplicate header, a grouped number, a currency symbol, an exponent, a non-calendar date and an unknown extractor digest are all refused, never guessed. Declared split: the zkVM guest has no document hash, so the caller supplies the document sha256 (the page computes it with WebCrypto) and the published kernel digest list, and the receipt says so. A passing result means the value is bound to this document at this location; it does not show that the document is accurate, genuine or from any particular origin. Sending a document to the hosted tool sends it to a server; the page path needs none.

- Page: https://ainumbers.co/chaingraph/art-859-verify-document-span.html
- Markdown twin: https://ainumbers.co/chaingraph/art-859-verify-document-span.md
- MCP tool: compute_verify_document_span (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- record (object, required): One ocg-document-span@1 span record: pointer, source_ref (file name), and a proof with digest, locator, extractor, lexical text, normalization.
- document_text (string, optional): Optional. The document as text. Sending it to the hosted tool sends it to a server. When supplied, document_sha256_computed is required.
- document_sha256_computed (string, optional): sha256 of the document UTF-8 bytes, computed by the caller. The kernel does not hash documents.
- target_policy_parameters (object, optional): Optional. The policy parameters the record pointer binds into (step 4).
- published_kernel_digests (array, optional): Optional. Published kernel digests (hex, no sha256: prefix) the extractor digest must be in. Absent with a document: failed.

## Outputs

- pointer (string,null, optional)
- type (string,null, optional)
- profile (string,null, optional)
- structural (string, required)
- verifiable (string, required)
- reason_code (string, required)
- detail (object, required)
- digest_split (string, optional)
- warnings (array, required)

## Sample

```json
{
  "record": {
    "type": "document-span",
    "pointer": "/reserve_usd",
    "source_ref": "bank-statement.csv",
    "proof": {
      "profile": "ocg-document-span@1",
      "document": {
        "sha256": "d1607e4dc9d86f6d6e791621c7412308d3e87a6aad78ebca43f64aca57eead46",
        "media_type": "text/csv",
        "bytes": 135
      },
      "locator": {
        "scheme": "csv-rfc4180-cell",
        "record": 0,
        "column": 2,
        "header": "balance"
      },
      "extractor": {
        "tool_id": "art-788-csv-rfc4180-parser",
        "kernel_digest": "sha256:c34b449deffbcaba90e9e3d2df644f2bf51f90b1f9b31a00025de8ab6a836152"
      },
      "lexical": "1250000.00",
      "normalization": "decimal-plain"
    }
  },
  "published_kernel_digests": [
    "c34b449deffbcaba90e9e3d2df644f2bf51f90b1f9b31a00025de8ab6a836152"
  ],
  "document_text": "account_id,date,balance,note\r\nOP-003,2026-10-31,42.50,adjustment\r\nOP-001,2026-10-31,1250000.00,opening\r\nOP-002,2026-10-31,900,payment\r\n",
  "document_sha256_computed": "d1607e4dc9d86f6d6e791621c7412308d3e87a6aad78ebca43f64aca57eead46",
  "target_policy_parameters": {
    "reserve_usd": 1250000
  }
}
```

## Verify

Run the sample policy_parameters through MCP tool `compute_verify_document_span` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
