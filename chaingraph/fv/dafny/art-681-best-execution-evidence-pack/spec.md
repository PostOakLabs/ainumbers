# Proven properties

Partial proof.

It is not investment, legal or best-execution compliance advice, checks no trade, venue or data and files nothing.

Rounding note: the tool rounds binary numbers, so a weighted figure exactly halfway can be one hundredth lower in size, and very large figures lose their last digits. This affects weighted_improvement_bps and trace. Example: two venues with one fill each at 0.56 and 0.57 give 0.56 in the tool and 0.57 in the model.

It does not cover these output fields: domain_errors.

It covers only inputs where every fills value is a whole number and no figure is so large or small that it prints in scientific notation; other fills values are rejected by the tool and the model cannot run them; the inner step is taken as the model's own full run builds it.

Most of its properties state that an output equals a rule written in the same model.

This tool summarises price improvement figures that the caller supplies.

No property is proved about the value of weighted_improvement_bps; it was only compared. When the input has errors, the wording of trace can differ from the tool's.

The properties state that an output equals a rule written in the same model.

1. The error codes are the distinct errors found in the venue list, and the run fails when there is at least one.
2. When there is no error, negative_venues lists the venues whose average improvement is below zero, in input order.
3. When there is no error, overall is REVIEW_ITEM_FLAGGED if any venue is below zero and WITHIN_POLICY otherwise.
4. When there is an error, there is no weighted figure, venue list or overall result.
5. When there is an error, trace is the fail-closed message built from the error codes, and its length stays within fixed bounds for the number of codes.
