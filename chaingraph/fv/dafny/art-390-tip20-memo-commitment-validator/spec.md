# Proven properties

1. The model guarantees `o.memo_length_valid == (|memo_in| == 64)`. Pins memo_length_valid; TIP-20 memo is 32 bytes, so 64 lowercase hex characters.
2. The model guarantees `o.memo_hex_valid == memoHexValid(memo_in)`. Pins memo_hex_valid; correct length and every character in 0-9 or a-f.
3. The model guarantees `o.memo_hex == optFrom(memo_out_present, memo_in)`. Pins memo_hex; the driver applies trim, strips a leading 0x and lowercases.
4. The model guarantees `o.payload_match == matchOf(payload_present, o.memo_hex_valid, payload_commitment_in, memo_in)`. Pins payload_commitment_match; null without a supplied payload, else the recomputed digest equals the memo.
5. The model guarantees `o.invoice_match == matchOf(invoice_present, o.memo_hex_valid, invoice_commitment_in, memo_in)`. Pins invoice_locator_match with the same equality rule.
6. The model guarantees `o.source_supplied == (payload_present || invoice_present)`. Pins commitment_source_supplied.
7. The model guarantees `o.overall_valid == overallOf(o.memo_hex_valid, o.source_supplied, o.payload_match, o.invoice_match)`. Pins overall_valid; with a source it is enough that either commitment matches.
8. The model guarantees `o.payload_commitment == optFrom(payload_present, payload_commitment_in)`. Pins the echoed payload digest.
9. The model guarantees `o.invoice_locator == optFrom(invoice_present, invoice_locator_in) && o.invoice_commitment == optFrom(invoice_present, invoice_commitment_in)`.
10. The model guarantees `!o.memo_hex_valid ==> o.overall_valid == false`. An invalid memo hex can never produce an overall valid result.
