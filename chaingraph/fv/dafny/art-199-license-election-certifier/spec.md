# Proven properties

1. The model guarantees `o.asset_ref_present == (|asset_ref| > 0)`. Pins checks.0.pass after the driver's trim-to-empty normalization.
2. The model guarantees `o.licensor_present == (|licensor_did| > 0)`. Pins checks.1.pass.
3. The model guarantees `o.family_known == knownFamily(family)`. Pins checks.2.pass; cc/cbe/pil/embedded after lowercase+trim.
4. The model guarantees `o.id_present == (|id| > 0)`. Pins checks.3.pass.
5. The model guarantees `o.all_pass == (o.asset_ref_present && o.licensor_present && o.family_known && o.id_present)`. Pins output_payload.all_checks_pass, the checks.every conjunction.
6. The model guarantees `o.asset_ref == asset_ref`. Pins certificate.asset_ref echo.
7. The model guarantees `o.licensor_did == licensor_did`. Pins certificate.licensor_did echo.
8. The model guarantees `o.family == family`. Pins certificate.license_election.family echo.
9. The model guarantees `o.id == id`. Pins certificate.license_election.id echo.
