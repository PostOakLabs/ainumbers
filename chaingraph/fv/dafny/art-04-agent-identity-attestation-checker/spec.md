# Proven properties

1. The model guarantees `o.statuses == statusList(cred_type, agent_id, issuer, issued_at, expires_at, now, total_days, scopes, signature, eu_class)`.
2. The model guarantees `o.pass_count == statusCount(o.statuses, Pass)`. Covers the model's root checks only; see the claim.
3. The model guarantees `o.fail_count == statusCount(o.statuses, Fail)`. Covers the model's root checks only; see the claim.
4. The model guarantees `o.warn_count == statusCount(o.statuses, Warn)`. Covers the model's root checks only; see the claim.
5. The model guarantees `o.overall == (if o.fail_count > 0 then "fail" else (if o.warn_count > 0 then "warn" else "pass"))`. Covers the model's root checks only; see the claim.
6. The model guarantees `o.root_agent_id == (if |agent_id| > 0 then Str(agent_id) else NoStr)`.
7. The model guarantees `o.scopes == dedup(scopes)`.
8. The model guarantees `o.fail_count == 0 ==> o.overall != "fail"`.
9. The model guarantees `o.overall == "pass" ==> (o.warn_count == 0 && o.fail_count == 0)`.
10. The model guarantees `o.delegation_statuses == delegationStatuses(max_depth, has_escalation, has_expired_delegate, has_unsigned_delegate, has_delegates)`.
11. The model guarantees `o.all_statuses == o.statuses + o.delegation_statuses`.
12. The model guarantees `o.all_pass_count == statusCount(o.all_statuses, Pass)`.
13. The model guarantees `o.all_fail_count == statusCount(o.all_statuses, Fail)`.
14. The model guarantees `o.all_warn_count == statusCount(o.all_statuses, Warn)`.
15. The model guarantees `o.all_overall == (if o.all_fail_count > 0 then "fail" else (if o.all_warn_count > 0 then "warn" else "pass"))`.
16. The model guarantees `o.all_scopes == dedup(all_scopes)`.

## Notes

Mutation note: the kill rate sits exactly on the 0.80 gate.
