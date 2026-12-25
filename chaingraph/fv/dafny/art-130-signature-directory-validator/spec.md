# Proven properties

Known limit of the tool: it can report a key as found, and a directory as valid, when identifying data is incomplete. Check separately that the request and every key in the directory carry an identifier.

This is technical documentation, not legal advice. The tool checks the declared directory object only. It does not fetch the directory, verify any signature or check the key material, and it looks only at kty, crv and kid.

When directory_jwks is null the tool stops with an error; the model still answers, with no keys.

The properties state that an output equals a rule written in the same model.

1. The path check passes exactly when well_known_path is the text /.well-known/http-message-signatures-directory.
2. The key count is the number of entries in directory_jwks.keys, and 0 when directory_jwks is not an object or keys is not a list.
3. The algorithm check passes when there is at least one key and every entry has kty OKP and crv Ed25519, and fails when any entry does not or when there are no keys.
4. The key is found exactly when some non-empty entry has the same kid as keyid under the tool's own comparison; a list or object keyid never matches.
5. The directory is reported valid exactly when the path check, the algorithm check and the key match all pass.
