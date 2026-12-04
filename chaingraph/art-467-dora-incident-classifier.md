# DORA Major-Incident Reporting Clock (2025/301 Art. 5 Stage Deadlines)

Computes the DORA 2025/301 Art. 5 report-stage deadline schedule from caller-declared timestamps: initial = min(classification + 4h, awareness + 24h), whichever earlier; intermediate = initial submission + 72h; final = one month from the intermediate submission or the latest updated intermediate (Regulation 1182/71 month arithmetic); weekend/bank-holiday extension to noon next working day, denied on initial/intermediate for credit institutions, CCPs, trading-venue operators, NIS2 essential/important and NCA-notified entities, kept on final. Upstream clock producer of dora-escalation-demo (art-467 feeds art-09; art-09 consumes this clock result). Does not classify; classification lives in art-09 (2024/1772 Art. 8(1)). Not legal advice.

- Page: https://ainumbers.co/chaingraph/art-467-dora-incident-classifier.html
- Markdown twin: https://ainumbers.co/chaingraph/art-467-dora-incident-classifier.md
- MCP tool: classify_dora_ict_incident_and_clock_deadlines (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- entity_class (string, required)
- awareness_at (string, required): ISO-8601 with explicit offset; 24h initial-report limb starts here
- classification_at (string, required): ISO-8601 with explicit offset; 4h initial-report limb starts here
- initial_submitted_at (string, optional): ISO-8601 with explicit offset; intermediate 72h limb starts here
- intermediate_submitted_at (string, optional): ISO-8601 with explicit offset; final one-month limb starts here
- latest_intermediate_update_at (string, optional): ISO-8601 with explicit offset; re-bases the final deadline when later than the intermediate submission
- logical_date (string, optional): ISO-8601 with explicit offset; the declared as-of instant for stage states (never a wall clock)
- bank_holiday_calendar_ref (string, optional): Declared calendar id; never inferred
- bank_holiday_dates (array, optional): YYYY-MM-DD dates observed under the declared calendar
- member_state_utc_offset (string, optional): Member State UTC offset (Z or +/-hh:mm) for weekends and the noon cut-off. Absent: UTC applied and flagged.
- extension_withdrawn_by_nca (boolean, optional): NCA withdrew the Art. 5 extension after notice
- tpp_aggregated_submission (boolean, optional): 2025/302 Art. 7 TPP aggregated reporting path declared

## Outputs

- schedule_state (string, optional)
- entity_class (string, optional)
- reporting_clock (object, optional)
- tpp_aggregated_submission (boolean, optional)
- reporting_path_note (string, optional)
- table_version (string, optional)
- table_source (string, optional)
- note (string, optional)

## Sample

```json
{
  "entity_class": "other",
  "awareness_at": "2026-07-20T09:00:00Z",
  "classification_at": "2026-07-20T10:00:00Z",
  "logical_date": "2026-07-20T11:00:00Z"
}
```

## Verify

Run the sample policy_parameters through MCP tool `classify_dora_ict_incident_and_clock_deadlines` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
