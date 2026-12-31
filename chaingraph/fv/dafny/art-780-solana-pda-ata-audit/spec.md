# Proven properties

Partial proof.

It does not check any account on any chain, that an address is owned or safe to pay, or that the program id belongs to the program a person has in mind; it is not a security audit. SHA-256 and the on-curve test are not proved: the proof takes them as given and covers the logic around them. The test harness turns the input into the model's form (including writing numbers as text), supplies the hash and curve functions, and turns the result back into the tool's output.

It does not cover these output fields: detail, domain_errors.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. An input is refused exactly when one of the stated checks fails (program id, seeds, bump, claimed address, token account fields), and each refusal carries its stated error code and text with every other field empty.
2. The canonical bump search returns the highest bump from 255 down to 1 whose derived address is off the curve, or says that none exists.
3. For accepted inputs the reported address, bump and token account fields follow the stated rules, including the side-by-side derivation under the declared token program and the classic one.
