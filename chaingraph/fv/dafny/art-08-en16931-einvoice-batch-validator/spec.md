# Proven properties

1. The model guarantees `o.total_invoices == n`.
2. The model guarantees `o.pass_count == pass`.
3. The model guarantees `o.fail_count == fail && o.pass_count + o.fail_count == o.total_invoices`.
4. The model guarantees `o.compliance_rate == (rate_hundredths as real) / 100.0`.
5. The model guarantees `o.verdict == verdictFor(rate_hundredths)`.
6. The model guarantees `o.deadline_score == deadlineFor(rate_hundredths, error_rate_x10000)`.
7. The model guarantees `o.rule_counts == counts`.
8. The model guarantees `o.top_rules == take5(sortRules(counts))`.
9. The model guarantees `o.verdict == verdictFor(o.rate_hundredths) && o.deadline_score == deadlineFor(o.rate_hundredths, error_rate_x10000)`.
