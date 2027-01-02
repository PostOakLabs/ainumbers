# Proven properties

The tool averages the measured values in floating point, so it can differ from the exact average in the last digit, and that can change the breach decision. Example: values 0.1, 0.2 and 0.3 with threshold 0.2 and direction above: the tool reports an average of 0.20000000000000004 and a breach, where the exact average is 0.2 and there is no breach. The model gives the exact result.

The claim, challenge, receipts and measured values are the caller's statements; the tool does not check that they are genuine.

The properties state that an output equals a rule written in the same model.

1. The claim digest and challenge digest are the supplied hash texts, and are empty otherwise.
2. The replay instructions are built from the claim digest, the tool name and the number of receipts kept.
3. The receipts are exactly the claim receipts that carry a non-empty receipt hash.
4. The breach entry is present only when a metric name and a numeric threshold are given, and repeats that name and threshold.
5. The measured value is the average of the finite numbers among the breach receipts, and is empty with none.
6. A breach is reported exactly when the average is above the threshold for direction above, and below it otherwise.
7. The claim strength is missing with no claim digest, receipt-backed when every claim receipt has a hash and there is at least one, and attestation-only otherwise.
8. Insufficient evidence is reported exactly when both digests are empty.
9. The flags record that the bundle was built and whether a breach was recorded.
