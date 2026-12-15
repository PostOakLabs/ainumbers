# Proven properties

1. The model guarantees `o.score == maxInt(plain_score, token_score)`. Pins score as the higher of the two integer-scaled similarities (kernel line 552).
2. The model guarantees `o.band == bandFor(o.score, o.match_t, o.close_t)`. Pins match_band (kernel lines 524 to 528 and 553).
3. The model guarantees `o.version == ALGORITHM_VERSION`. Pins algorithm_version (kernel line 407).
4. The model guarantees `o.match_t == match_t_in`. Pins match_threshold echo (kernel line 542).
5. The model guarantees `o.close_t == close_t_in`. Pins close_match_threshold echo (kernel line 543).
6. The model guarantees `o.norm_account == norm_account_in`. Pins normalized_account_name (kernel line 545).
7. The model guarantees `o.norm_reference == norm_reference_in`. Pins normalized_reference_name (kernel line 546).
8. The model guarantees `o.suffix_stripped == suffix_stripped_in`. Pins entity_suffix_stripped (kernel lines 547 to 548).
9. The model guarantees `o.translit == false`. Pins transliteration_in_scope (kernel line 569).
10. The model guarantees `o.score >= plain_score && o.score >= token_score`. The declared score is never below either form.
11. The model guarantees `o.band == "MATCH" ==> o.score >= o.match_t`. A MATCH always meets the declared match threshold.
