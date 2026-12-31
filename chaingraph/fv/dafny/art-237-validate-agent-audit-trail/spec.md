# Proven properties

Known limit of the tool: it checks a local record shape and does not establish conformance to the current Agent Audit Trail Internet-Draft. Validate against the exact draft revision your producer and consumer support, and verify any signatures and the audit chain separately. This is technical documentation, not legal advice. The tool does not verify any signature, identity or earlier record.

A field that is absent, or is not text (for ecdsa_present, neither text nor true or false), is treated as empty. The model's upper-casing table follows Node.js 24; a runtime with a different Unicode version could differ for newly cased characters.

The properties state that an output equals a rule written in the same model.

1. A record is checked in full exactly when agent_identity has a character other than white space; otherwise the result is EMPTY_INPUT, the chain position is unknown, the score is 0 and the only error says that agent_identity is required.
2. agent_identity is returned trimmed, and cut at 256 characters with a truncation mark.
3. In a full check, action_class, outcome and trust_level are returned trimmed and upper-cased.
4. In a full check, sha256_prev_record is returned trimmed and cut at 128 characters with a truncation mark; the chain position is first when it is empty and chained otherwise.
5. In a full check, the chain format is valid exactly when the returned sha256_prev_record is empty or is 64 lowercase hexadecimal characters.
6. The signature presence field is true exactly in a full check where ecdsa_present is true or the text true.
7. In a full check, the score is 25 for agent_identity plus 25 for each of action_class, outcome and trust_level that is not empty.
8. The required fields field is true exactly when the error list is empty.
9. In a full check, the error list names, in order, a missing or invalid action_class, a missing or invalid outcome, a missing trust_level, and an invalid sha256_prev_record.
10. The warning list names an unrecognised trust_level and an absent signature, in that order, in a full check.
11. In a full check, the result is CONFORMANT exactly when there are no errors; with errors it is PARTIAL when the score is at least 75 and NON_CONFORMANT otherwise.
12. In a full check, action_detail is trimmed and cut at 512 characters and record_id at 128, each with a truncation mark, and each is null when empty.
13. The alignment note, regulatory basis and table version are the tool's fixed texts for the empty or full result.
