# Recompute Book MTM

Trading-book market value and unrealised P&L recomputed from marks the caller declares. For a declared book (currency, minor-unit exponent, as-of time, staleness window in seconds) and up to 1,000 positions, each with a signed integer quantity and scale, a signed cost basis in book minor units and a declared mark (price and scale, currency, timestamp, source label, level L1, L2, L3 or not_declared), it returns exact per-position market value, unrealised P&L as market value minus cost basis, mark age and a stale flag, plus book totals, long and short market value, stale market value and per-level buckets. Integer arithmetic only, with no floating point: a quantity times price that is not a whole number of minor units is refused, never rounded. A mark in another currency, a future mark, an undeclared level, a duplicate position id or a request to fetch a mark, run a valuation model or compute NAV is refused with a named code and null numerics. A mark older than the declared window stays in every total and is listed. Short positions carry negative quantity and negative cost, so a falling price on a short is a positive P&L. The staleness window is the caller's own policy, not a rule of any standard. The level is carried exactly as declared and never inferred; a declared L1 is the caller's claim. Informative references, to paragraph numbers only, in the EU-endorsed IFRS text: IFRS 13 paragraphs 9 and 24 (fair value as an exit price), 72 and 73 (the three-level hierarchy), 76 and 77 (Level 1), 81 and 82 (Level 2), 86 and 87 (Level 3), 93(b) (the level is disclosed per measurement), and IFRS 9 paragraph 5.7.1 (gains and losses on fair-valued instruments are recognised in profit or loss, with exceptions). The node implements none of these paragraphs. It is not a fair-value measurement, a valuation-model choice, a level classification, fund NAV, P&L attribution or a financial-reporting disclosure, and it is not advice.

- Page: https://ainumbers.co/chaingraph/art-862-recompute-book-mtm.html
- Markdown twin: https://ainumbers.co/chaingraph/art-862-recompute-book-mtm.md
- MCP tool: recompute_book_mtm (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- book_id (string, optional): Optional label, echoed. A present null is refused.
- book_currency (string, required): Three uppercase letters, the one currency of the book.
- minor_unit_exponent (integer, required): Minor-unit exponent you declare for book_currency. No currency table is shipped.
- as_of (string, required): Book valuation time, strict YYYY-MM-DDTHH:MM:SSZ in UTC.
- staleness_window_seconds (integer, required): Your declared staleness policy in seconds. A mark whose age is greater than this is flagged stale; age equal to it is not.
- positions (array, required): One to 1,000 positions. Duplicate position ids are refused.

## Outputs

- aggregates (object,null, required)
- as_of (string,null, required)
- book_currency (string,null, required)
- book_id (string,null, required)
- errors (array, required)
- fence (string, required)
- minor_unit_exponent (number,null, required)
- not_proven (array, required)
- positions (array,null, required)
- refusal (object,null, required)
- regulatory_framework (string, required)
- staleness_window_seconds (number,null, required)
- stale_positions (array,null, required)
- warnings (array, required)

## Sample

```json
{
  "book_id": "SYNTH-BOOK-1",
  "book_currency": "USD",
  "minor_unit_exponent": 2,
  "as_of": "2026-06-30T16:00:00Z",
  "staleness_window_seconds": 86400,
  "positions": [
    {
      "position_id": "P-A",
      "quantity": 100,
      "quantity_scale": 0,
      "cost_basis_minor": 1400000,
      "mark": {
        "price_minor": 15025,
        "price_scale": 0,
        "currency": "USD",
        "as_of": "2026-06-30T15:30:00Z",
        "source_label": "desk-feed-A",
        "level": "L1",
        "source_artifact_hash": "sha256:abababababababababababababababababababababababababababababababab"
      },
      "instrument_ref": "SYNTH-EQ-A"
    },
    {
      "position_id": "P-B",
      "quantity": 50,
      "quantity_scale": 0,
      "cost_basis_minor": 520000,
      "mark": {
        "price_minor": 9990,
        "price_scale": 0,
        "currency": "USD",
        "as_of": "2026-06-30T15:30:00Z",
        "source_label": "desk-feed-A",
        "level": "L2"
      }
    },
    {
      "position_id": "P-C",
      "quantity": 10,
      "quantity_scale": 0,
      "cost_basis_minor": 1000000,
      "mark": {
        "price_minor": 125000,
        "price_scale": 0,
        "currency": "USD",
        "as_of": "2026-06-30T15:30:00Z",
        "source_label": "desk-feed-A",
        "level": "L3"
      }
    }
  ]
}
```

## Verify

Run the sample policy_parameters through MCP tool `recompute_book_mtm` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
