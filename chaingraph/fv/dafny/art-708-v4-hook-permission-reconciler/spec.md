# Proven properties

1. The model guarantees `o.bits == bits_in`.
2. The model guarantees `o.flags == flagsFrom(bits_in, declared_in, 0)`.
3. The model guarantees `o.mismatches == mismatchesOf(o.flags)`.
4. The model guarantees `o.mismatch_count == |o.mismatches|`.
5. The model guarantees `o.rule_code == ruleCode(bits_in, zero_addr, poolDynamicFor(pool_fee_in))`.
6. The model guarantees `o.valid_hook_address == (o.rule_code == 0)`.
7. The model guarantees `o.fee_dynamic == (if pool_present then JustBool(poolDynamicFor(pool_fee_in)) else NoBool)`.
8. The model guarantees `o.agrees == agreesFor(declared_dynamic_in, pool_present, poolDynamicFor(pool_fee_in))`.
9. The model guarantees `o.declared_dynamic == declared_dynamic_in`.
10. The model guarantees `o.pool_fee == pool_fee_in`.
11. The model guarantees `o.declaration_source == declaration_source_in`.
12. The model guarantees `o.v4_core_commit == V4_CORE_COMMIT`.
13. The model guarantees `o.valid_hook_address ==> o.rule_code == 0`. Restatement of S6, kept only if gates keep it.

## Notes

Mutation note: the kill rate sits exactly on the 0.80 gate (16 of 20).
