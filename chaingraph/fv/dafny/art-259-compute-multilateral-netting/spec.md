# Proven properties

Partial proof.

It does not cover these output fields: compliance_flags, entity_net_positions.entity_name, refusal, refusal_cause, refusal_detail, refused_currency, verdict.

Most of its properties state that an output equals a rule written in the same model.

This is netting arithmetic, not legal or accounting advice. The proof does not check that any netting agreement is enforceable or that any payment was made.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. A value at an exact half of the fourth decimal place can differ by 0.0001 in net amounts, leg amounts, gross_volume and net_volume: for one EUR position of 0.01 with an fx rate of 1.6 and base USD the tool reports gross_volume 0.0062 and the model 0.0063.

Entity names and the refusal_detail text are filled in by the test harness from the input, not by the model.

verdict, refusal, refusal_cause and refused_currency are not in the record's list of compared fields; in the testing below they matched.

Inherited object keys (for example a currency code such as "constructor"), values whose text conversion throws and the settlement iteration-limit refusal are not modelled. Amounts near the largest floating-point numbers were not tested.

The properties state that an output equals a rule written in the same model.

1. An input is refused exactly when the model's status check fails: an unusable fx rate for a currency that is used, or an amount too large to net.
2. The base currency is the supplied text in capitals, or USD when none is supplied.
3. entity_count is the number of entities with an id and gross_count the number of gross positions.
4. net_count is the number of settlement legs and wire_count_savings is gross_count minus net_count, never below zero; the percentage is rounded to two decimals.
5. gross_volume is the sum of the converted position amounts and net_volume the sum of the leg amounts, each rounded to four decimals.
6. netting_efficiency_pct is one minus net_volume over gross_volume, as a percentage rounded to two decimals, or 0 when gross_volume is not positive.
7. Each entity row carries its net balance and is RECEIVER above 0.001, PAYER below minus 0.001 and FLAT otherwise; the legs follow the tool's greedy matching of payers to receivers.
8. The table, basis, privacy, advice and anchor texts are the tool's fixed texts.
