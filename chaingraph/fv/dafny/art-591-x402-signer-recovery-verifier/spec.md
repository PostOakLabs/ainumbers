# Proven properties

Partial proof.

The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it. This includes secp256k1 signer recovery, which the proof's test harness takes from the tool. The tool recovers from a digest it is given; it does not check what that digest was built from, and it moves no payment. When v or chainId is above 9007199254740991, the reason text can show the number differently from the tool; the verdict and every other field are the same.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The status is indeterminate when there is a refusal reason, recovery failed when signature recovery reports failure, and recovered otherwise.
2. The match flag is set only when a signer was recovered and a claimed address was supplied, and is true exactly when the two are equal.
