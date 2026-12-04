# Proven properties

1. The model guarantees `o.spec == SPEC_TEXT`. Pins output_payload.spec.
2. The model guarantees `o.decision_count == |reqs|`. Pins output_payload.decision_count.
3. The model guarantees `o.decisions == buildDecisions(reqs, 0)`. Pins output_payload.decisions, including the read/write/delete/other branches and the nullability of expected and matches_expected.
4. The model guarantees `|o.decisions| == o.decision_count`. Pins decisions length.
5. The model guarantees `forall d | d in o.decisions :: d.context_invariant == true`. Pins decisions[i].context_invariant, the context-is-OPTIONAL invariant.
6. The model guarantees `forall d | d in o.decisions :: (d.expected == NoB) == (d.matches_expected == NoB)`. Pins decisions[i].expected and decisions[i].matches_expected nullability.
7. The model guarantees `o.all_match_expected == allMatchesExpected(reqs)`. Pins output_payload.all_match_expected, null when no decision carries a boolean expected.
8. The model guarantees `o.all_context_invariant == true`. Pins output_payload.all_context_invariant.
9. The model guarantees `o.decision_count >= 0`.
