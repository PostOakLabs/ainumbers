# Proven properties

1. The model guarantees `o.licensor_present == (|licensor| > 0)`. Pins checks.0.pass after the driver's trim-to-empty normalization.
2. The model guarantees `o.licensee_present == (|licensee| > 0)`. Pins checks.1.pass.
3. The model guarantees `o.asset_ref_present == (|asset_ref| > 0)`. Pins checks.2.pass.
4. The model guarantees `o.license_id_present == (|license_id| > 0)`. Pins checks.3.pass.
5. The model guarantees `o.term_ok == (term_years > 0)`. Pins checks.4.pass; term_years is the driver's integer coercion.
6. The model guarantees `o.all_pass == (o.licensor_present && o.licensee_present && o.term_ok)`. Pins output_payload.all_checks_pass; asset_ref and license_id are optional.
7. The model guarantees `o.asset_ref == nullable(asset_ref)`.
8. The model guarantees `o.licensor == nullable(licensor)`.
9. The model guarantees `o.licensee == nullable(licensee)`.
10. The model guarantees `o.license_id == nullable(license_id)`.
11. The model guarantees `o.territory == territory`. Pins rights_row.territory, defaulted to Worldwide by the driver.
12. The model guarantees `o.term_years == term_years`. Pins rights_row.term_years.
13. The model guarantees `o.renewal == renewal`. Pins rights_row.renewal, defaulted to none by the driver.
14. The model guarantees `o.rv_copy == rv_copy`. Pins rights_vector.copy.
15. The model guarantees `o.rv_display == rv_display`. Pins rights_vector.display.
16. The model guarantees `o.rv_commercial == rv_commercial`. Pins rights_vector.commercial.
17. The model guarantees `o.rv_exclusive == rv_exclusive`. Pins rights_vector.exclusive.
18. The model guarantees `o.rv_modify == rv_modify`. Pins rights_vector.modify.
19. The model guarantees `o.rv_sublicense == rv_sublicense`. Pins rights_vector.sublicense.
20. The model guarantees `o.rv_share_alike == rv_share_alike`. Pins rights_vector.share_alike.
21. The model guarantees `o.rv_attribution == rv_attribution`. Pins rights_vector.attribution.
22. The model guarantees `o.rv_revocable == rv_revocable`. Pins rights_vector.revocable.
23. The model guarantees `!o.term_ok ==> !o.all_pass`. Contrapositive from the restricted conjunction; survives only if gates keep it.

## Notes

Twin replay note: the twin driver returned an object holding both the output payload and the compliance flags, while the compare paths address the output payload directly. Two lines were appended to the driver so that it returns the output payload. The model and the compare file are unchanged, and verification passes without the adaptation.
