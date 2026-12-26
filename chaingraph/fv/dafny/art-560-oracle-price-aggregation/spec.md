# Proven properties

Partial proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. In the three-vote method one input with central votes 1167.6742947189 and 1224.4567543 gives 1196.0655245094 in the tool and 1196.0655245095 in the proof. Stale submissions, the previous-print link, private-input commitments and rejected-input explanations are left out of the proof, and submission ids declared as commitments are outside it. No hash or signature is checked.

It does not cover these output fields: chain_position, fence, not_proven, prev_print_hash, rejected_inputs, stale_submissions.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. A submission set with a structural error gives that error and no price or confidence.
2. Otherwise, each of the four aggregation methods gives the price, confidence and kept and removed lists by its stated rule.
