# Proven properties

Partial proof.

The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it. This includes keccak-256 and secp256k1 signer recovery, which the proof's test harness takes from the tool. The signature only shows which key signed the three fields; it does not show that the delegate address is safe, and the tool does not look at any contract or chain. When v or chainId is above 9007199254740991, the reason text can show the number differently from the tool; the verdict and every other field are the same.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The chain id, address and nonce are read, and the refusal reasons listed, by the stated format rules; the authorization hash and signer appear only when there are no reasons, built from the stated byte layout with keccak-256 and signature recovery taken as given.
2. The cross-chain flag is set exactly when the chain id is 0, and the recovery id comes from yParity, v or the signature by the stated rules.
