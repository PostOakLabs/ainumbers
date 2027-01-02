# Proven properties

Partial proof.

Most of its properties state that an output equals a rule written in the same model.

This tool maps the text of an MT9xx bank message to the matching camt fields. It sends nothing, is not endorsed by SWIFT and does not check that the message is genuine.

The properties state that an output equals a rule written in the same model.

1. The target message type is the requested one when it is allowed, and otherwise the default for the detected type.
2. The account id, message id, statement, notification, mappings, truncation findings, unmappable tags and rejected inputs are those of the model's parsing rules over the message text.
3. A balance check is made exactly when both balances are present, and it passes exactly when the currencies agree and opening plus entries equals closing.
4. The warnings and verdict follow the model's rules, and the explanation texts are fixed.
