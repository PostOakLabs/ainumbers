# Proven properties

Partial proof.

Faults in the tool: a step or ledger named "constructor" is mishandled (a step is never paid, or a ledger's funds disappear from the totals); if two steps share a step_id, one asserted row is compared with the first only; ratio tests multiply in floating point, so very large ratios that differ can report pass. This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. Near or above 9,000,000,000,000,000 minor units a display amount or total can differ in the last digits (for example total_available_display 179999999999999.96 in the tool and 179999999999999.97 in the proof), and a test outcome can differ.

It does not cover these output fields: basis, citations, comparison_basis, no_template_claim, note, rationale, recompute_only_note.

The explanation texts called detail and basis_detail inside the result lists are supplied by the test harness, copied from the tool. The model does not produce them and they are not proved.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The ledger funds, each step's paid and shortfall amounts, the residual, the tests, the comparison with asserted allocations and the rejected inputs follow the stated rules.
