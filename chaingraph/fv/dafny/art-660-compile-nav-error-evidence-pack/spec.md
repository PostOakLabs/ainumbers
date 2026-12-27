# Proven properties

Partial proof.

Most of its properties state that an output equals a rule written in the same model.

This tool assembles an evidence pack that cites receipts and repeats what the caller supplies. It recomputes no net asset value or materiality test and makes no claim of compliance with CSSF Circular 24/856.

It does not cover these output fields: materiality_verdict, error, declared_policy, industry_convention, reprocessing_need_indicated, affected_period, correction, and the notified flag and notification date inside notification. The conversion step copies them from the input without the model, so the comparison says nothing about the proof for them.

Before the model sees them, the conversion step also turns the fund identifier, detection date, receipt hashes, tool names and roles into trimmed text, and decides from that text whether each reference is present. That step is tested, not proved.

The properties state that an output equals a rule written in the same model.

1. The structural error is the first of these that applies, on the values the model receives: fund identifier missing, detection date missing, value recomputation receipt missing, materiality test receipt missing; otherwise there is none.
2. The fund identifier and detection date are returned as the model receives them.
3. The cited receipts are the recomputation and materiality references when present, with a standard tool name when none is given, followed by each supplementary receipt that has a hash.
4. The warnings are the structural error alone, or else one for a materiality result without a recognised verdict and one when there are no supplementary receipts.
5. The notification window is 4 to 8 weeks with its stated basis, and the list of unproven items, the fence text and the regulatory framework text are fixed.
