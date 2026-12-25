# Proven properties

Partial proof.

Outside the whole-number limit below, a segment at exactly 10 percent can be reported as below the threshold. Example: external revenue of 0.1 and intersegment revenue of 0.7 against combined revenue of 8 is exactly 10 percent, and the tool reports the segment as not reportable.

It does not cover these output fields: aggregation_criteria, comparison_basis, coverage_75_pct.note, note, oracle, regulatory_basis, rounding_steps, tests, unanswered_aggregation_criteria.

It covers only inputs where every amount is a whole number no larger in size than 1000000000000, given as a number or left absent.

What is not checked: whether the amounts entered are true or complete, how operating segments were identified or combined, and any judgment the accounting standard leaves to management.

The properties state that an output equals a rule written in the same model.

1. The revenue test is not assessable when combined revenue is not above 0; otherwise it is met when 10 times external plus intersegment revenue is at least combined revenue.
2. The profit or loss test is measured against the larger in size of the combined profit and combined loss; it is met when 10 times the size of the segment's profit or loss is at least that, and is not assessable when both are 0.
3. The assets test is not assessable when combined assets are not above 0; otherwise it is met when 10 times segment assets is at least combined assets.
4. tests_met and tests_not_assessable name the tests with those results, and is_reportable_by_quantitative_threshold is true exactly when at least one test is met.
5. The 75 percent coverage check is not assessable when total consolidated revenue is not above 0; otherwise it is satisfied exactly when 4 times reportable external revenue is at least 3 times the total, and additional segments are required exactly when it is not satisfied.
6. The coverage amounts are returned as given, and the coverage ratio and percentage (rounded to six places) are reportable external revenue over the total.
7. The answered and met counts count the five aggregation criteria, judgment is required when fewer than five are answered, and a majority is met when more than two are.
8. reportable_segment_count is returned as given, and the practical limit is advised exactly when it is above 10.
9. threshold_pct is always 10 and coverage_threshold_pct always 75.
