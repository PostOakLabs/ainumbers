# Proven properties

Known limit: an empty, false or negative breach notification time counts as fast enough and is not flagged.

Known limits of the tool: missing or unreadable incident and subcontractor counts are counted as none, so missing data can lower the risk score. The yes/no answers are not checked for type: any non-empty text counts as yes, whatever it says. All answers are the caller's own statements and none is verified. This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are risk_score, risk_tier, active_risk_flags, remediation_checklist, enisa_control_coverage_pct and vendor_incident_history_12mo; 2128 of the 13268 compared inputs, chosen to sit on the limits, differed. For example, availability given as the text 99.4999999999999999999 is read by the tool as 99.5 and is not flagged, while the model flags it.

The model also differs from the tool on some unusual number text, such as repeated signs, unusual leading spaces, or counts too large for the tool to hold. The model does not mark these inputs as outside its scope.

The properties state that an output equals or satisfies a rule written in the same model.

1. For an input inside the model: the risk tier follows from the score (up to 20 low, up to 50 medium, up to 80 high, above that critical).
2. The control coverage percentage follows from the number of active flags.
3. The risk score is the sum of the seven stated risk weights, and the active flags are the stated list in a fixed order.
4. The remediation list has one entry for each active flag, in the same order.
5. The incident count returned follows the stated conversion of the input.
6. Which number inputs the model treats as outside its scope: lists, objects, and hexadecimal, binary or octal text.
