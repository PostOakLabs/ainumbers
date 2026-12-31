# Proven properties

Partial proof.

The tool reads no chain or contract: every balance and claim is taken as given. A request id of 0x00 is treated as a discrete request although its value is zero.

It covers only inputs the driver can pass to the model.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. A refused call returns reasons and no claims; an accepted call returns no reasons.
2. The request is treated as aggregated by controller exactly when its id is written 0 or 0x0.
3. Each claim is either rejected with a reason or consumes from the open amounts at the opening rate with the declared rounding.
4. Closing amounts plus claimed amounts equal the opening amounts and are never negative, and pending amounts do not change.
