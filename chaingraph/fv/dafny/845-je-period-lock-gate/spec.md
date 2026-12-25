# Proven properties

This is technical documentation, not accounting or audit advice. The tool applies the period table, roles and dates it is given; it does not check them against any ledger or post any entry.

The properties state that an output equals a rule written in the same model.

1. policy_version is the supplied version, and policy_digest is the canonical text of the declared period table, or null when the input is refused.
2. execution_state is did_not_run, with a reason code, when the input or the policy is faulty, and ran otherwise.
3. entry_count is the number of entries evaluated, 0 when the run did not happen, and entries has one record for each in the order given.
4. Each record's decision, period, lock state, exempt role, effective date, refusal code and self approval follow the model's period lock rules for that entry and the periods sorted by date.
5. totals_by_decision counts the records by allow, allow_exempt and refuse, and totals_by_period does the same for each declared period.
6. warnings lists refused entries and exempt use, or a policy fault when the run did not happen.
