# Proven properties

1. The model guarantees `o.chain_match == (expected_chain_id == signed_chain_id)`.
2. The model guarantees `o.contract_match == (expected_contract == signed_contract)`.
3. The model guarantees `o.within == (valid_after <= now_unix && now_unix <= valid_before)`.
4. The model guarantees `o.expired == (now_unix > valid_before)`.
5. The model guarantees `o.not_yet == (now_unix < valid_after)`.
6. The model guarantees `o.nonce_ok == (nonce != ZERO_BYTES32)`.
7. The model guarantees `o.hard_refuse == (!o.chain_match || !o.contract_match || !o.within || !o.nonce_ok || o.nonce_used == YesBool(true))`. Pins the hard-refuse disjunction.
8. The model guarantees `o.verdict == (if o.hard_refuse then "REFUSE" else "PASS")`. Pins verdict.
9. The model guarantees `o.expected_chain_s == intToStr(expected_chain_id)`.
10. The model guarantees `o.expected_contract_s == expected_contract`.
11. The model guarantees `o.signed_chain_s == intToStr(signed_chain_id)`.
12. The model guarantees `o.signed_contract_s == signed_contract`.
13. The model guarantees `o.valid_after_s == intToStr(valid_after)`.
14. The model guarantees `o.valid_before_s == intToStr(valid_before)`.
15. The model guarantees `o.now_s == intToStr(now_unix)`.
16. The model guarantees `o.nonce == nonce`.
17. The model guarantees `o.nonce_used == (if nonce_used_supplied then YesBool(nonce_used_value) else NoBool)`.
18. The model guarantees `o.disclosure == DISCLOSURE`. Pins disclosure (constant).
19. The model guarantees `o.verdict == "PASS" ==> (o.chain_match && o.contract_match && o.within && o.nonce_ok && o.nonce_used != YesBool(true))`.
