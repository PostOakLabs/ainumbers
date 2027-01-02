# Proven properties

Partial proof.

Known fault in the tool: when the batch share and the long-context share are both above 0 and the price entry lists a combined batch and long-context price, part of the usage is priced at nothing. With 10000 input tokens, both shares at 50 percent and every price at 1 micro-unit a token, the tool gives a monthly cost of 5000 instead of 10000. The proof follows the tool and does not correct this. Also: a model with zero tokens is ranked even when its prices are missing; with zero requests a model can still be ranked cheapest; an empty slot in the compare list gives a refusal naming "undefined"; and a price date later than the as-of date gives a negative age and no stale warning. The prices and usage figures are taken as declared and are not checked against any provider. The arithmetic on the compared inputs is whole-number arithmetic.

Most of its properties state that an output equals a rule written in the same model.

1. The per-model monthly and per-request costs and their four parts, the ranking, the cheapest choice and the other covered fields follow the stated rules.
