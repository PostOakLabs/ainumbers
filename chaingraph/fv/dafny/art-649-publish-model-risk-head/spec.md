# Proven properties

The signature and chain results are the caller's own statements, which the tool does not verify. It checks only that the head has the required shape and passes those statements on; who produced them is free text.

head_hash is worked out in a later step. It is not modelled and was not compared.

The hash itself is not proved.

The properties state that an output equals a rule written in the same model.

1. The structural error is the first failing shape check of the head, the signature statement, the prior head and the chain statement, then the two genesis rules, and is empty when all pass.
2. With a structural error the stream, signer, sequence number, previous hash, root, timestamp and signature fields are empty.
3. Otherwise they are the values supplied, and the result is genesis exactly when the sequence number is 0.
4. The chain fields are the caller's chain statement only for a non-genesis head with a prior head, and empty otherwise.
5. The rotation field follows the supplied value.
6. The list of things not proven, the fence text and the framework text are fixed.
