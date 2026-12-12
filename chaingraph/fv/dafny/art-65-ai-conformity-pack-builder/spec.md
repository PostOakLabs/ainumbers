# Proven properties

1. The model guarantees `o.annex_score == (sumSeq(o.annex_scores) as real) * 100.0 / 40.0`. Pins annex_iv_score: ten sections at four points each (kernel lines 415 to 431).
2. The model guarantees `o.annex_grade == grade(o.annex_score)`. Pins annex_iv_grade (kernel line 432 and letter at line 393).
3. The model guarantees `o.art_score == (sumSeq(o.art_scores) as real) * 100.0 / 16.0`. Pins art_score via art_score mean over four articles (kernel lines 435 to 442).
4. The model guarantees `o.art_grade == grade(o.art_score)`. Pins art_grade (kernel line 443).
5. The model guarantees `o.overall == (roundDiv(550 * sumSeq(o.annex_scores) + 1125 * sumSeq(o.art_scores), 40) as real) / 10.0`. Pins overall_score as the one-decimal rounding of annex_score * 0.55 + art_score * 0.45 (kernel line 488).
6. The model guarantees `o.overall_grade == grade(o.overall)`. Pins conformity_grade (kernel line 489).
7. The model guarantees `o.ce_ready == (o.annex_score >= 85.0 && o.art_score >= 70.0 && o.doc_count >= 10)`. Pins ce_ready (kernel lines 453 to 455).
8. The model guarantees `o.gap_flags == gapsFor(o.annex_scores)`. Pins one annex_iv_gaps entry per section whose status is not complete (kernel lines 421 to 429).
9. The model guarantees `o.annex_scores == annex_scores`. Pins the ten per-section status scores.
10. The model guarantees `o.art_scores == art_scores`. Pins the four per-article status scores.
11. The model guarantees `o.route == conformity_route`. Pins conformity_route echo.
12. The model guarantees `o.sys_name == system_name`. Pins system.name.
13. The model guarantees `o.role == system_role`. Pins system.role.
14. The model guarantees `o.use_case == system_use_case`. Pins system.annex_iii_use_case.
15. The model guarantees `o.ce_ready ==> o.doc_count >= 10`. A CE-ready pack carries at least one technical-documentation row per Annex IV section.
