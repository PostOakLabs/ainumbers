# Proven properties

This tool is an educational check of a payment receipt after payment. It does not verify any signature and does not check any mandate against its issuer; it reads the identifiers and the signature type the caller supplies.

The properties state that an output equals a rule written in the same model.

1. The mandate chain is intact exactly when the intent, cart and payment mandate identifiers are all given.
2. The receipt is valid exactly when the chain is intact, the receipt names the payment mandate of that chain and the declared signature type is one that counts.
3. The signature result is the fixed label for the declared signature type.
4. When a human is present the findings are the chain, reference and signature findings only, the guardrail verdict is na and there is no headroom.
5. Otherwise the findings are followed by the guardrail findings for amount, category, mandate age and cart freshness as configured, the headroom follows the amount check, and the verdict is authorized exactly when none of those findings fails and blocked otherwise.
6. The receipt id is the supplied value, the human-present field repeats the input, and the note and status date are fixed.
7. The model gives no answer for inputs on which the tool stops with an error before the guardrail checks.
