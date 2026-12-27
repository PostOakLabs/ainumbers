# Proven properties

Partial proof.

The tool rounds the exposure percentage to two decimals before testing the limit, so a group just over the limit is not marked as breached. Example: Tier 1 capital 1000 with net exposure 250.04 is 25.004%, shown as 25 with breached false. The proof follows the tool here. applicable_limit_musd can also be one cent lower in the tool than in exact arithmetic. Example: Tier 1 capital 153.14 at 25% gives 38.28 in the tool and 38.29 in the proof. The proof covers only inputs whose names and IDs are text or empty and whose amounts and capital are numbers. When a name or ID is a number, list or object the tool keeps it and the proof treats it as blank, so groups and breached can differ; an amount given as text can also differ. 78,173 generated inputs of those kinds were set aside; the 1,874 compared and the published examples did not differ. It does not check that exposures, mitigation or capital are true or complete, that counterparties are connected as stated, or that any limit applies, and it is not regulatory or capital advice. The test harness types each input, reads the true or false marks, and turns the result back into the tool's output.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. Each counterparty's net exposure is its gross exposures less eligible risk mitigation, counterparties are grouped by connected group, and each group's total, share of Tier 1 capital, limit and breach mark follow the stated rules.
2. The breach list is exactly the groups marked as breached.
