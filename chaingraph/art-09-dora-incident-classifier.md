# DORA Major-Incident Classifier (2024/1772 Art. 8(1) Gateway)

Classifies an ICT-related incident as major or not-major under Commission Delegated Regulation (EU) 2024/1772 Art. 8(1): critical services (Art. 6) AND either the Art. 9(5)(b) successful-malicious-access condition or two or more of the other Art. 9(1)-(6) materiality thresholds, with their absolute and relative limbs, Art. 8(2) recurring-incident aggregation, and DORA Art. 18(1)(a)-(f) labels in statutory order. Consumes the 2025/301 clock result from art-467 (art-467 feeds art-09) and marks it binding only on a major determination; a caller-declared clock result of the same shape keeps it usable standalone; an origin mismatch yields not_evaluable stages, never silent precedence. Fast, deterministic.

- Page: https://ainumbers.co/chaingraph/art-09-dora-incident-classifier.html
- Markdown twin: https://ainumbers.co/chaingraph/art-09-dora-incident-classifier.md
- MCP tool: classify_dora_incident (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- critical_services_affected (boolean, optional): Art. 6 / Art. 8(1) gateway - the mandatory gate; absence yields not_evaluable
- clients_affected_pct (number, optional): Art. 9(1)(a): percentage of all clients using the affected service (threshold: higher than 10%)
- clients_affected_count (number, optional): Art. 9(1)(b): number of affected clients (threshold: higher than 100,000)
- financial_counterparts_affected_pct (number, optional): Art. 9(1)(c): percentage of financial counterparts on the affected service (threshold: higher than 30%)
- transactions_affected_number_pct (number, optional): Art. 9(1)(d): percentage of daily average transaction count (threshold: higher than 10%)
- transactions_affected_value_pct (number, optional): Art. 9(1)(e): percentage of daily average transaction value (threshold: higher than 10%)
- art_1_3_relevant_parties_affected (boolean, optional): Art. 9(1)(f): Art. 1(3)-relevant clients or financial counterparts affected
- reputational_impact (boolean, optional): Art. 9(2): reputational impact per Art. 2(a)-(d), caller-assessed
- duration_hours (number, optional): Art. 9(3)(a): incident duration in hours (threshold: longer than 24)
- critical_function_downtime_minutes (number, optional): Art. 9(3)(b): service downtime in minutes on critical/important functions (threshold: longer than 120)
- member_states_affected_count (number, optional): Art. 9(4): Member States impacted (threshold: two or more)
- data_loss_adverse_impact (boolean, optional): Art. 9(5)(a): data loss with adverse impact - two-other branch only, never standalone
- malicious_access_successful (boolean, optional): Art. 9(5)(b): successful, malicious, unauthorised access - the single-condition branch inside the gateway
- economic_impact_eur (number, optional): Art. 9(6): costs and losses in EUR (threshold: exceeding 100,000)
- recurring_incident_group_ref (string, optional): Art. 8(2) recurring-incident group reference; inputs carry the collective assessment when declared
- recurring_occurrences_within_6_months (number, optional): Art. 8(2)(a): occurrences within 6 months (threshold: at least twice)
- recurring_same_root_cause (boolean, optional): Art. 8(2)(b): same apparent root cause
- recurring_exemption_applies (boolean, optional): Art. 8(2) exemption: microenterprise or Art. 16(1) entity
- awareness_at (string, optional): ISO-8601 with explicit offset; cross-checked against the consumed clock result origin
- classification_at (string, optional): ISO-8601 with explicit offset; cross-checked against the consumed clock result origin
- reporting_clock (object, optional): The consumed art-467 2025/301 clock result (or a caller-declared one of the same shape)

## Outputs

- determination_code (string, optional)
- major_incident (boolean, optional)
- determination_reason_codes (array, optional)
- gateway (object, optional)
- malicious_access_single_condition (object, optional)
- other_thresholds_met_count (integer, optional)
- two_other_thresholds_branch_met (boolean, optional)
- qualifying_criteria (array, optional)
- criteria_detail (array, optional)
- recurring_incident_aggregation (object, optional)
- reporting_clock (object, optional)
- reporting_clock_notes (array, optional)
- malformed_inputs (array, optional)
- table_version (string, optional)
- table_source (string, optional)
- note (string, optional)
- warnings (array, optional)

## Sample

```json
{
  "critical_services_affected": true,
  "malicious_access_successful": true
}
```

## Verify

Run the sample policy_parameters through MCP tool `classify_dora_incident` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
