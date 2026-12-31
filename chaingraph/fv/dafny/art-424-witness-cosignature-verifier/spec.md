# Proven properties

Partial proof.

The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it. The SHA-256, Ed25519 and ML-DSA checks are taken as given. It does not check that any witness, log or key is trustworthy or belongs to anyone, that a checkpoint is current, or that anything recorded in the log is true, and it is not security or legal advice. The test harness types each input, supplies those checks and turns the result back into the tool's output.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. In cosignature mode the parsed note fields, the match marks, the count of valid witnesses, each cosignature entry, the threshold result and the stated errors follow the stated rules, given the hash and signature checks.
2. In consistency proof mode the two notes, the order of their sizes, the proof check result and the stated errors follow the stated rules, given the hash.
