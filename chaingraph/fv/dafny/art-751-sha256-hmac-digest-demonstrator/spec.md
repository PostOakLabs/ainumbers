# Proven properties

The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it.

Warning: with mode omitted the tool computes a plain SHA-256 and ignores any key supplied. Text is encoded as UTF-8 with each unpaired surrogate replaced by U+FFFD, so two different texts can give the same digest.

The properties state that an output equals a rule written in the same model.

1. algorithm_id is always sha-256; status is ok exactly when there is no rejection reason, and a rejected result carries no byte lengths and no digest.
2. A request is accepted exactly when the mode is omitted, sha256 or hmac_sha256, the encoding is omitted, utf8 or hex, the input is a string within the size limit (at most 131072 characters; valid hex in hex mode, otherwise at most 65536 UTF-8 bytes) and, for hmac_sha256, key_hex is a non-empty even-length hex string of at most 131072 characters.
3. Each rejection reason and the echoed mode follow from the input in the order the tool checks them.
4. input_byte_length is half the text length for hex input and the UTF-8 byte count otherwise; key_byte_length is half the key length for hmac_sha256 and absent for sha256.
5. digest_hex is the lower-case hex of the hash of the input bytes, or, for hmac_sha256, of the HMAC construction (64-byte block, longer keys hashed first) built over the same hash, for any hash function.
