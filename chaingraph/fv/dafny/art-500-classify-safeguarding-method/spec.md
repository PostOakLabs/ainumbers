# Proven properties

Known limits of the tool: it works only on the facts typed into it. It does not check them against any record, or that a figure is sensible, or that a reference names a real account or provider. A result of coherent means the declared facts agree with each other, not that the firm meets CASS 15. Confirm the facts against your own books before relying on the result.

A missing or unrecognised funds category, method or account fact is reported as a question left open. A stream list that is missing or is not a list is treated as no streams. A high-water figure or number of weeks that is missing, given as text or not a whole number is treated as not supplied.

This is technical documentation, not legal advice.

The properties state that an output equals a rule written in the same model.

1. The stream count is the number of entries in the supplied stream list, and zero when there is no list.
2. The coherent, incoherent and open-question stream counts are the numbers of streams classified as coherent, classified as incoherent, and carrying at least one open question.
3. The open question count is the total of the streams' open questions, plus one when the audit exemption indicator is itself an open question.
4. The verdict is NO_STREAMS_SUPPLIED with no streams, otherwise INCOHERENCE_PRESENT when any stream is incoherent, otherwise JUDGMENT_REQUIRED when any question is open, and COHERENT_ON_SUPPLIED_FACTS when none is.
5. The audit exemption indicator is an open question when either figure is not a supplied whole number or fewer than 53 weeks were observed; otherwise it is indicated at or below 10000000 minor units and not indicated above that.
6. The as-of date is the supplied text when it has the shape of four digits, two digits and two digits joined by hyphens, and empty otherwise; the minor unit exponent is 2.
7. Each stream's determination equals the one the model's classification rule gives for that stream, in the order supplied.
8. The ruleset, citations and note are the stored values, and the rationale lines are those the model builds from the stream count, the counts above and the verdict.
