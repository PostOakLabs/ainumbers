# Proven properties

Partial proof.

Three steps are done outside the model: sorting the controls by control number, deciding which controls apply to the given architecture type, and finding the status supplied for each control. "Input order" below therefore means order by control number. The architecture type, the CSCF version and the component inventory are copied through and are not covered.

It checks no control, signature or identity and sends no message or payment. It is not a SWIFT attestation or assessment.

It covers only inputs with one status per control, a mandatory or advisory tier, a non-empty control number, and a reason whenever a control is marked not applicable.

Most of its properties state that an output equals a rule written in the same model.

This tool works out which declared controls apply and where the gaps are, from statuses the caller supplies.

The properties state that an output equals a rule written in the same model.

1. The evidence index has one entry, in input order, for every applicable control, with its tier, evidence reference and whether evidence was provided.
2. The not-applicable set lists each applicable control marked not applicable, with its reason.
3. The gap list holds each applicable control that is neither marked not applicable nor implemented.
4. Every applicable control is therefore exactly one of a gap, not applicable or implemented.
5. applicable_mandatory_count and applicable_advisory_count count applicable controls by tier, and together equal the size of the evidence index.
6. Each tier's coverage is its implemented controls over its applicable controls less not-applicable ones, times 100, rounded to two decimal places.
7. A tier with no controls left after removing not-applicable ones has a coverage of 100.
8. mandatory_gap_count is the number of gaps in the mandatory tier.
9. overall_status is "gaps_present" when there is any mandatory gap, and the passing status otherwise; advisory gaps do not change it.
10. Every gap is either mandatory or advisory.
11. Every control number in the three lists is non-empty, and so is every not-applicable reason.
