# Proven properties

Partial proof. The tool's success result does not show that a payment is valid and new. Do not use this result to establish payment; use a maintained verifier that enforces the current protocol and its state requirements. This proof covers the tool's own logic and does not change that.

It does not check anything on a blockchain or that any payment happened. The hash (or signature check) itself is not proved. The proof takes it as given and covers the logic around it. The test harness supplies the typed-data digest of the voucher (voucher digest) and the signature recovery, including the high-s mark and the signer address, using the hash and signature code copied from the tool's own file. The harness also writes the challenge verdict name, the fixed receipt fields (status, method and the copied reference) and the fixed method in the challenge header. Inputs with an extremely large signature v or chain id are outside the proof. The compliance_flags list is not covered.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The voucher reasons and verdict, the memo checks, the challenge fields and the receipt decision follow the stated rules, given the digest and signature recovery functions.
