# Proven properties

1. The model guarantees `o.total_entries == |entry_ids|`. Pins total_entries after the truthy entry_id filter (kernel line 448).
2. The model guarantees `o.flagged_count == |o.flagged_ids|`. Pins flagged_entries.length (kernel line 479).
3. The model guarantees `o.trip_counts == [tripCount(trips, 0), tripCount(trips, 1), tripCount(trips, 2), tripCount(trips, 3), tripCount(trips, 4)]`. Pins rule_trip_counts (kernel lines 480 and 452).
4. The model guarantees `o.flagged_ids == flaggedIds(entry_ids, trips)`. Pins the ordered entry ids that appear in flagged_entries.
5. The model guarantees `o.sev_ranks == ranksFor(trips, ranks)`. Pins highest_severity per flagged entry (kernel line 488).
6. The model guarantees `o.version == ruleset_version`. Pins ruleset_version echo (kernel line 413).
7. The model guarantees `o.hash == (if hash_present then Str(hash_in) else NoStr)`. Pins extract_population_hash, null when absent (kernel line 414).
8. The model guarantees `o.active_rules == active_rules`. Pins active_rules echo (kernel lines 415 and 416).
9. The model guarantees `o.missing_inputs == missing_inputs`. Pins missing_policy_inputs echo (kernel lines 433 to 438).
10. The model guarantees `o.weekend_days == weekend_days`. Pins rule_params_used.weekend_days.
11. The model guarantees `o.holiday_dates == holiday_dates`. Pins rule_params_used.holiday_dates.
12. The model guarantees `o.round_increment == round_increment`. Pins rule_params_used.round_number_increment.
13. The model guarantees `o.suspense_accounts == suspense_accounts`. Pins rule_params_used.suspense_accounts.
14. The model guarantees `o.post_close == (if close_present then Str(close_in) else NoStr)`. Pins rule_params_used.post_close_date.
15. The model guarantees `o.pairs_count == pairs_count`. Pins rule_params_used.authorized_user_account_pairs_count.
16. The model guarantees `o.flagged_count <= o.total_entries`. A flagged entry is a subset of the screened entries.
17. The model guarantees `o.trip_counts[0] + o.trip_counts[1] + o.trip_counts[2] + o.trip_counts[3] + o.trip_counts[4] >= o.flagged_count`. One flagged entry trips at least one rule.
