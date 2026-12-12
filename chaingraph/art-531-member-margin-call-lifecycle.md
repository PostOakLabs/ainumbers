# Member Margin Call Lifecycle

Tracks a clearing member's margin call through its declared lifecycle states - issued, confirmed, funded, or disputed and escalated as a contingency path - against a caller-declared SLA window, and attests whether the call was funded within the CCP's own published timing rule. Checks that the declared state timestamps are chronologically consistent and, for a still-open call, whether it has already run past its SLA as of a caller-declared evaluation point. Emits an informational suggested gate route (end, escalate, or hold) without itself implementing any escalation workflow. Region-portable: currency and the SLA window are caller-declared inputs, with no CCP or jurisdiction hardcoded. Deterministic arithmetic only. Zero network, zero PII - the member reference is an opaque caller-supplied string, never a raw identity.

- Page: https://ainumbers.co/chaingraph/art-531-member-margin-call-lifecycle.html
- Markdown twin: https://ainumbers.co/chaingraph/art-531-member-margin-call-lifecycle.md
- MCP tool: attest_margin_call_lifecycle (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- call_id (string, optional)
- member_ref (string, optional)
- currency (string, optional)
- amount_minor_units (number, optional)
- sla_minutes (number, optional)
- issued_at (string, optional)
- as_of (string, optional)
- dispute_reason (any, optional)

## Outputs

- amount_display (string, required)
- amount_minor_units (number, required)
- as_of (string, required)
- attested (boolean, required)
- call_id (string, required)
- confirmed_at (string,null, required)
- currency (string, required)
- current_state (string, required)
- dispute_reason (null,string, required)
- disputed_at (null,string, required)
- elapsed_to_asof_minutes (number, required)
- elapsed_to_funded_minutes (number,null, required)
- escalated_at (null,string, required)
- funded_at (string,null, required)
- issued_at (string, required)
- member_ref (string,null, required)
- met_within_sla (boolean,null, required)
- note (string, required)
- overdue (boolean, required)
- rationale (array, required)
- rejected_inputs (array, required)
- sequence_errors (array, required)
- sequence_valid (boolean, required)
- sla_minutes (number, required)
- suggested_gate_route (string, required)

## Sample

```json
{
  "call_id": "MC-0001",
  "member_ref": "MEMBER-REF-1042",
  "currency": "USD",
  "amount_minor_units": 250000000,
  "sla_minutes": 60,
  "issued_at": "2026-07-31T14:00:00Z",
  "as_of": "2026-07-31T15:30:00Z",
  "confirmed_at": "2026-07-31T14:10:00Z",
  "funded_at": "2026-07-31T14:45:00Z"
}
```

## Verify

Run the sample policy_parameters through MCP tool `attest_margin_call_lifecycle` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
