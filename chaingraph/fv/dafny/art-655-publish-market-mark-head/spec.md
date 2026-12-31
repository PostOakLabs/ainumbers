# Proven properties

Partial proof.

It does not cover these output fields: head_hash.

Most of its properties state that an output equals a rule written in the same model.

The tool fills head_hash in a later step that is not modelled; in the modelled step it is empty, and that is all the model says about it.

This tool does not itself check any signature or chain: signature_valid and chain_valid repeat the caller's own claim. Do not rely on this result as a signature check.

The properties state that an output equals a rule written in the same model.

1. Which structural error is recorded for a head, prior head or verification claim of the wrong form, and when none is recorded.
2. The head fields that are copied to the output when there is no structural error, and left empty when there is one.
3. The signature and chain results repeat the caller's claim, and the fixed notice texts.
