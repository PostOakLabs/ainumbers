# Proven properties

Partial proof.

The driver, not the model, fills in fedwire_chips_deadline, which is always null. The tool adds file_digest and per_record_findings_digest after the calculation proved here. They are not modelled and were not compared.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are rejection_risk_report.compliant_pct and risk_score. Differences seen: 0 of 6,003 compared inputs, so there is no example to show. The tool checks no address against any register. How CSV text becomes records or parse errors is not described by any property.

It covers only JSON inputs; the driver refuses text containing a capital sigma, non-finite numbers, negative zero and objects that are not plain.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. Each record is linted as fedwire or chips, and is compliant only under the conditions on its errors and type stated in the model.
2. The compliant and non compliant counts add up to the total, and the worst offenders are ordered by the stated rule.
3. The by rule table lists each of the seven codes that occurs, with its count.
