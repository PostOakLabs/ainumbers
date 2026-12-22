# Model properties

The driver must supply rounded nonnegative asset cents, per-row eligibility and maturity decisions, and a rounded liability amount. A conditional classification is unconfirmed eligibility, not a counted reserve. The model does not prove that the driver classified an instrument correctly or reproduce IEEE-754 rounding.

1. **S1:** FAIL for measured shortfall, a hard asset failure, or a high-weight AICPA failure; otherwise INDETERMINATE when inputs are absent or rounded liabilities are nonpositive; otherwise WARN for conditional assets or score below 80%; otherwise PASS.
2. **S2:** Coverage percentage is the rounded ratio of counted reserves to rounded liabilities, only when measurable. There is no fallback denominator.
3. **S3:** Shortfall is the rounded nonnegative difference only when coverage is measurable; otherwise absent.
4. **S4:** AICPA percentage remains `(earned * 100 + 9) / 19`.
5. **S5:** Counted reserves equal `CountedCents(rows) / 100`; `CountedCents` folds only nonfailed, nonconditional rows. Total liabilities, prohibited value and conditional value are still echoed unchanged.
6. **S6:** Coverage is absent if and only if the original presence/positive-token checks or the positive rounded liability check fail.
7. **S7:** PASS implies positive liabilities and no hard-failed or conditional rows.

The kernel supplies the named liability flag/warning; the model proves refusal at the nullable coverage and shortfall outputs, not presentation text.
