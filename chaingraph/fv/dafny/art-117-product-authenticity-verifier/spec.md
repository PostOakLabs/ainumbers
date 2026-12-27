# Proven properties

Partial proof.

The tool compares and looks for hashes and signatures but checks none of them, and so does the proof. It does not check that a product, issuer or owner is real, or that any record is genuine. Some malformed inputs make the tool stop with an error; the proof marks those inputs as outside it. The compliance_flags list is not covered.

Most of its properties state that an output equals a rule written in the same model.

1. The product identifier, the authentic result and the two chain and ownership fields follow the stated rules from the supplied inputs.
