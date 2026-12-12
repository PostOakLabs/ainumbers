# Proven properties

1. The model guarantees `o.v1 == ncaVerdict(subject, safeModelType(model_type), safeModelStatus(model_status), ca_declared)`.
2. The model guarantees `o.v2 == ebaVerdict(safeModelType(model_type))`.
3. The model guarantees `o.v3 == annualVerdict(safeModelType(model_type), safeModelStatus(model_status))`.
4. The model guarantees `o.v4 == onboardingVerdict(safeModelType(model_type), safeModelStatus(model_status), safeDate(date))`.
5. The model guarantees `o.counterparty == counterparty_echo`.
6. The model guarantees `o.subject == subject`.
7. The model guarantees `o.model_type == safeModelType(model_type)`.
8. The model guarantees `o.model_status == safeModelStatus(model_status)`.
9. The model guarantees `o.ca_declared == ca_declared`.
10. The model guarantees `o.date == safeDate(date)`.
11. The model guarantees `o.methodology == METHODOLOGY`.
12. The model guarantees `o.isda_endorsement == false`. Pins isda_endorsement (constant).
13. The model guarantees `o.v1 == Indeterminate ==> o.ca_declared == false`.
