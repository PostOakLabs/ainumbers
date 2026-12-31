# Proven properties

Partial proof.

Most of its properties state that an output equals a rule written in the same model.

This tool checks reserve disclosure figures the caller supplies against its own rules. It is not a legal compliance determination, audits no reserves and verifies no officer, examiner, signature or identity.

Rounding note: for very large figures the tool's binary arithmetic can differ from the model's exact value. Example: with 1e21 tokens reported the tool shows liabilities of 999999999999999900000 and the model 1e21.

The properties state that an output equals a rule written in the same model.

1. The model rejects exactly the inputs its rejection rule names.
2. There is one result for each listed asset, with its eligibility and issues, and an asset that is not permitted fails.
3. The liabilities, reserves, coverage ratio and shortfall are the model's formulas over the supplied figures.
4. The certification, examiner and custody answers follow the model's reading of the supplied fields.
5. The determination is FAIL, WARN or PASS, and it is PASS only when it is not FAIL, there are no conditional assets, an examiner is named, custody is disclosed and there is no large monthly swing.
6. The supply cross-check and the month to month comparison appear only when the caller supplies them.
