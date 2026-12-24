# Proven properties

1. The model guarantees `o.annex_score == (sumSeq(o.annex_scores) as real) * 100.0 / 40.0`. Pins annex_iv_score: ten sections at four points each (kernel lines 415 to 431).
2. The model guarantees `o.annex_grade == grade(o.annex_score)`. Pins annex_iv_grade (kernel line 432 and letter at line 393).
3. The model guarantees `o.art_score == (sumSeq(o.art_scores) as real) * 100.0 / 16.0`. Internal model score from supplied points (see the claim).
4. The model guarantees `o.art_grade == grade(o.art_score)`. Internal model grade from supplied points (see the claim).
5. The model guarantees `o.overall == (roundDiv(550 * sumSeq(o.annex_scores) + 1125 * sumSeq(o.art_scores), 40) as real) / 10.0`. Internal model composite from supplied points (see the claim).
6. The model guarantees `o.overall_grade == grade(o.overall)`. Internal model grade from supplied points (see the claim).
7. The model guarantees `o.ce_ready == (o.annex_score >= 85.0 && o.art_score >= 70.0 && o.doc_count >= 10)`. Pins ce_ready (kernel lines 453 to 455).
8. The model guarantees `o.gap_flags == gapsFor(o.annex_scores)`. Pins one annex_iv_gaps entry per section whose status is not complete (kernel lines 421 to 429).
9. The model guarantees `o.annex_scores == annex_scores`. Pins the ten per-section status scores.
10. The model guarantees `o.art_scores == art_scores`. Pins the four per-article status scores.
11. The model guarantees `o.route == conformity_route`. Pins conformity_route echo.
12. The model guarantees `o.sys_name == system_name`. Pins system.name.
13. The model guarantees `o.role == system_role`. Pins system.role.
14. The model guarantees `o.use_case == system_use_case`. Pins system.annex_iii_use_case.
15. The model guarantees `o.ce_ready ==> o.doc_count >= 10`. Row count only; does not prove every Annex IV section is covered (see the claim).
