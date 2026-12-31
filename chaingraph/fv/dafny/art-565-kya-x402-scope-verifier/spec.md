# Proven properties

This tool compares the declared fields of a credential and a payment. It checks no signature, does not show that either is genuine, and makes no payment. IN_SCOPE means only that the declared fields agree.

It covers only inputs where the allowed networks, allowed assets, payee list and the payload network, asset and payee use plain ASCII characters.

The properties state that an output equals a rule written in the same model.

1. The verdict is INDETERMINATE when the credential or payload is absent or not an object; otherwise OUT_OF_SCOPE when any check fails, then INDETERMINATE when a check could not run, then IN_SCOPE.
2. The amount check passes exactly when the payload value is not above the credential spend cap, both read as whole numbers.
3. The network and asset checks pass when the payload value is in the allowed list, ignoring letter case, and the payee check does the same for the payee list.
4. The validity check passes when the payment window starts no earlier than the credential is issued and ends no later than it expires.
5. The scope check passes when the credential scope names the payment scheme or a wildcard covering it.
6. Only checks with both sides present are run, in a fixed order, each with its detail text.
7. A check that lacks a claim or payload value gives a named reason.
8. The credential subject, audience and seller service id and the payload scheme and network are returned when they are non-empty text.
9. A missing or non-object credential or payload is listed in rejected_inputs.
10. The rationale, claim basis and note follow from these results and fixed texts.
