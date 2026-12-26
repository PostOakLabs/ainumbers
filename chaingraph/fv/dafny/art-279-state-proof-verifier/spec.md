# Proven properties

Partial proof.

The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it. It does not check that the block_state_root you give belongs to any real chain; verifying block headers or consensus is outside the tool.

Most of its properties state that an output equals a rule written in the same model.

The proof does not show that every valid proof is accepted. The diagnostic text, the node count, the echoed address and root, the limits and the notes are modelled and were compared with the tool, but no property covers them. The compliance flags, including the storage mismatch flag, are modelled but were not compared with the tool; no property covers the other flags. The tool reads hex leniently: a two-character pair whose second character is not a hex digit, such as 1z, is read as its first digit, so a mistyped input can still be accepted. Extra nodes added after the end of an account proof are ignored.

The properties state that an output equals a rule written in the same model.

1. A Verified verdict is given only when the account proof links, hash by hash, from the given state root to the account returned. Input errors give InvalidProof and are listed. NotFound is given only when the walk ends in a non-inclusion. For a Verified result, each storage result follows the stated checking rule, for at most 8 slots, and the storage mismatch flag is set exactly when one of them does not match. A result that is not Verified carries no account, storage results or receipt.
