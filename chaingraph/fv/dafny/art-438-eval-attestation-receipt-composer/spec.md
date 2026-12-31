# Proven properties

The receipt records hashes and names the caller supplies. The tool does not read the evaluation log, run the evaluation or check that the hash belongs to any log.

The hash itself is not proved.

The properties state that an output equals a rule written in the same model.

1. The result is attested exactly when the supplied log hash is in the sha256 form, and insufficient evidence otherwise, with the log hash repeated only when it has that form.
2. The log format is the supplied text, or inspect_ai_eval_log when none is given.
3. The evaluation id is the supplied text, and empty otherwise.
4. The mandate reference is present exactly when the supplied work mandate hash is in the sha256 form, with the policy id when it is text.
5. The claim strength is missing without a log hash, mandate-bound when a mandate reference is also present, and hash-only otherwise.
6. The verification instructions are built from the format and the log hash, and are empty without a log hash.
7. The list of things not proven is a fixed list of four items.
