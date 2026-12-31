# Proven properties

1. The model guarantees `o.total == (if intake_valid then total_in else 0)`.
2. The model guarantees `o.owner_assigned == (if intake_valid then owner_in else 0)`.
3. The model guarantees `o.owner_pct_tenths == (if intake_valid then pctTenths(owner_in, total_in) else 0)`. Uses half-up rounding in the model; the tool can differ at a tie (see the claim).
4. The model guarantees `o.control_linked == (if intake_valid then control_in else 0)`.
5. The model guarantees `o.evidence_linked == (if intake_valid then evidence_in else 0)`.
6. The model guarantees `o.evidence_pct_tenths == (if intake_valid then pctTenths(evidence_in, total_in) else 0)`.
7. The model guarantees `o.unassigned == (if intake_valid then unassigned_in else [])`.
8. The model guarantees `o.findings == (if intake_valid then gatedFindings(total_in, evidence_in, unassigned_in) else [Finding(INTAKE_CODE)])`.
9. The model guarantees `o.overall == (if intake_valid then (if o.findings == [] then COVERED else GAPS_FOUND) else GAPS_FOUND)`.
10. The model guarantees `o.has_errors == !intake_valid`.
11. The model guarantees `intake_valid && owner_in == total_in && evidence_in == total_in ==> o.findings == []`.
