# Proven properties

Partial proof.

The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it. This includes keccak-256 and secp256k1 signer recovery, which the proof's test harness takes from the tool. A matching signer does not show that the permit is unused, unexpired, or accepted by any token contract; nothing is read from a chain. When v or chainId is above 9007199254740991, the reason text can show the number differently from the tool; the verdict and every other field are the same.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The refusal reasons follow the stated format rules; when there are none, the digest is built from the stated EIP-712 layout with keccak-256 taken as given, and the signer is compared with the claimed owner.
2. The recovery id comes from yParity, v or the signature by the stated rules.
