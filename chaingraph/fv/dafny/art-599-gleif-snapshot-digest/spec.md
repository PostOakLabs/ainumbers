# Proven properties

1. The model guarantees `o.lei == optFrom(lei_present, lei_in)`. Pins lei; the driver applies trim().toUpperCase() and sets null for the empty string.
2. The model guarantees `o.lei_checksum_valid == checkValid(lei_present, lei_in)`. Pins lei_checksum_valid; null when not provided, else ISO 17442 mod-97 over 20 alphanumeric characters.
3. The model guarantees `o.lei_checksum_note == noteOut(lei_present, lei_in, checkValid(lei_present, lei_in), lei_note)`.
4. The model guarantees `o.last_update_date == dateChoice(extracted_present, extracted, caller_present, caller)`. Checks supplied date precedence only (see the claim).
5. The model guarantees `o.last_update_date_source == sourceChoice(extracted_present, caller_present)`. Pins last_update_date_source as record_xml, caller_supplied or null.
6. The model guarantees `o.last_update_date_found == (extracted_present || caller_present)`. Does not verify XML parsing or whether the date is usable (see the claim).
7. The model guarantees `o.source_sha256 == optFrom(sha_present, sha_hex) && o.snapshot_captured == sha_present`.
8. The model guarantees `o.source_bytes == source_bytes_in`. Echoes the supplied byte count (see the claim).
9. The model guarantees `o.source_format == format_in`. Pins source_format; the driver maps to xml, csv or other using trim().toLowerCase().
10. The model guarantees `o.golden_copy_as_of == optFrom(golden_present, golden) && o.captured_at == optFrom(captured_present, captured)`.
11. The model guarantees `extracted_present ==> o.last_update_date_source == Str("record_xml")`.
