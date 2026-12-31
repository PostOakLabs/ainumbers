# Proven properties

Known limits: a chain depth so large that JavaScript writes it in exponent form (1e+21 and above) is outside the model; the tool accepts it. The tool does not check that the supplied hash values belong to anything.

The properties state that an output equals a rule written in the same model.

1. The status, refused field, reason, event time and domain errors follow the validation rules written in the model.
2. For an accepted receipt: the run event type, run identifier and inputs, and the envelope identifier, source and data.
3. For a refused receipt there is no run event and no envelope.
