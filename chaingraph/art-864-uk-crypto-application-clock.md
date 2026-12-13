# UK Crypto Application Clock

Where a firm's own declared dates sit against the UK cryptoasset application window, and which saving or transitional path follows. Given a regime snapshot id, an as-of timestamp with an offset, whether the firm carries on a UK cryptoasset activity today, an optional application-submitted timestamp, optional declared existing registrations and an optional due-soon day count, the node returns the window status at the as-of moment (before, open, in the closing minute, or closed), the time left while the window is open, the submission position (before the window opened, in the window, in the closing minute, or after the window), the provision path, docket records for window open, window close and full commencement in the shape the docket sweep node reads, and a fixed list of regime items to watch. The window runs from 09:00 BST on 30 September 2026 to 23:59 GMT on 28 February 2027, and the full commencement day is 25 October 2027, both from the pinned snapshot. Whether 23:59 includes the whole closing minute is not settled by the direction text, so a timestamp inside that minute is reported as indeterminate and routed to review rather than guessed. Timestamps are parsed with integer arithmetic; the offset is honoured. Declared registrations are echoed without any statement about whether they carry over. The node refuses an opinion, advice or prediction purpose, a different snapshot id, unknown fields (never echoing their values), naive or impossible timestamps and a submission later than the as-of moment. It reads only what the caller declares and never infers whether an activity is in scope. Fit read for the firm's own review; not an authorisation opinion, not legal advice, not a prediction of the FCA's decision. The snapshot carries a review-by date of 31 January 2027, after which the output is flagged for review.

- Page: https://ainumbers.co/chaingraph/art-864-uk-crypto-application-clock.html
- Markdown twin: https://ainumbers.co/chaingraph/art-864-uk-crypto-application-clock.md
- MCP tool: compute_uk_crypto_app_clock (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- purpose (string, required): Only own_fit_review computes. The other three are refused: this is a fit read for your own review.
- regime_snapshot (string, required): Exact id of the pinned regime snapshot: uk-crypto-2026-11-29. Any other value is refused.
- as_of (string, required): ISO-8601 date-time with an offset (Z or +hh:mm). Never defaulted. The moment the firm is reading its position at.
- currently_carrying_on_uk_activity (boolean, required): Declared fact: whether the firm carries on an in-scope UK cryptoasset activity today. The node never infers scope.
- application_submitted_at (string, optional): Optional. ISO-8601 date-time with an offset. Omit when the application has not been submitted. Must not be later than as_of.
- existing_registrations (array, optional): Optional declared registrations or permissions held today. Echoed only; no statement is made about whether they carry over.
- due_soon_days (integer, optional): Optional. Days used as a due-soon context for the docket records. Default 14 (a labelled default).

## Outputs

- refused (boolean, required)
- refusal_code (string,null, optional)
- field (string,null, optional)
- detail (string,null, optional)
- reason (string,null, optional)
- expected_regime_snapshot (string,null, optional)
- regime_snapshot (string, optional)
- window_status (string, optional)
- time_to_close (object,null, optional)
- submission_position (string,null, optional)
- provision_path (string, optional)
- restrictions (array,null, optional)
- expedition (string,null, optional)
- registration_notes (array, optional)
- docket_records (array, optional)
- due_soon_days (number, optional)
- due_soon_days_is_default (boolean, optional)
- regime_watch (array, optional)
- snapshot_expired (boolean, optional)
- as_of_after_commencement (boolean, optional)
- gate_policy (string, required)
- fit_read_only (boolean, required)
- not_legal_advice (boolean, required)
- not_an_authorisation_opinion (boolean, required)
- does_not_predict_fca_outcome (boolean, required)
- reliance_notice (string, required)
- caveats (array, optional)
- warnings (array, required)

## Sample

```json
{
  "purpose": "own_fit_review",
  "regime_snapshot": "uk-crypto-2026-11-29",
  "currently_carrying_on_uk_activity": true,
  "as_of": "2026-12-15T00:00:00Z",
  "application_submitted_at": "2026-12-01T10:00:00Z"
}
```

## Verify

Run the sample policy_parameters through MCP tool `compute_uk_crypto_app_clock` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
