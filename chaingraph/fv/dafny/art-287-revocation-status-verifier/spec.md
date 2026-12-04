# Proven properties

1. The model guarantees `o.no_cs == no_cs`. Pins the absence-of-credentialStatus state, never treated as active.
2. The model guarantees `o.error_kind == errorKind(no_cs, type_ok, index_ok, list_present, decode_ok, len_ok, range_ok)`. Pins structural_error classification with the kernel's precedence; the driver formats the message text.
3. The model guarantees `o.status == statusFor(no_cs, o.error_kind, bit)`. Pins output_payload.status: no-signal, active or revoked.
4. The model guarantees `o.revoked_for_purpose == revokedFor(no_cs, o.error_kind, bit)`. Pins output_payload.revoked_for_purpose nullability and value.
5. The model guarantees `o.has_index == index_is_int`. Pins status_list_index nullability.
6. The model guarantees `o.index_out == index`. Pins status_list_index value when present.
7. The model guarantees `o.url == url`. Pins status_list_credential_url echo, informational only.
8. The model guarantees `o.escalation == (o.revoked_for_purpose == YesB(true))`. Pins ESCALATION_RAISED and the REVOKE_STATUS_ACTIVE/REVOKED choice.
9. The model guarantees `o.error_kind != 0 ==> o.status == NO_SIGNAL`.
10. The model guarantees `(o.revoked_for_purpose == YesB(true)) ==> o.status == REVOKED`.
11. The model guarantees `no_cs ==> o.error_kind == 0`. Absence is its own state, not a structural error.
