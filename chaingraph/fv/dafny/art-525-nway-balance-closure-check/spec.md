# Proven properties

Partial proof.

This tool checks that balances supplied by the caller from several systems close against each other. It reads no system, does not check the balances and is not a regulatory determination.

When the same pair of systems is declared twice with different amounts, the tool uses the last amount and the model uses the first, so closure_holds can be false in the tool and true in the model, or true in the tool and false in the model.

It does not cover these output fields: authoritative_system_id, boundary_note, closure_tolerance_minor, decision.reason, measure_label, rejected_inputs, scope_note, systems.

Of the break_pairs, declared_disagreements, suspect_systems and as_of_values lists only the number of entries is covered. The names inside pairwise and triples and the fields balance_difference_minor and declared_vs_balance_delta_minor are not covered.

It covers only inputs where tolerance is 0.0 or above, systems has 3 to 12 entries with non-empty unique ids, authoritative is the id of one of the systems, and declared pairs connect two different known systems with no pair declared twice.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. system_count is the number of systems and triple_count is the number of groups of three of them.
2. Each pair difference is the declared difference when there is one, and otherwise the first balance less the second.
3. Each pair records whether a difference was declared, whether the difference is within the tolerance and whether the pair involves the authoritative system.
4. Each group of three records whether its differences are declared, taken from balances or mixed, its residual and whether that is within the tolerance.
5. A declared difference read the other way round has the opposite sign, and a residual taken wholly from balances is zero.
6. max_abs_residual_minor is the largest absolute residual.
7. closure_holds is true exactly when every residual is within the tolerance, and then the largest residual is within it too.
8. The model counts the pairs outside the tolerance, the declared differences that disagree with the balances, and the systems that appear in every pair outside the tolerance.
9. as_of_consistent is true when every system has the same declared as-of time.
10. The gate is auto_pass only when the times agree, closure holds, every pair is within tolerance and no declared difference disagrees; otherwise it is review_required.
11. execution_state is ran when the times agree and ran_stale otherwise.
12. The model counts the distinct as-of times.
