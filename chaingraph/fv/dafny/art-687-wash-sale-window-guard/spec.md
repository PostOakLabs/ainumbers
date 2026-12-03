# Proven properties

1. The model guarantees `o.window_start_day == sale_day - 30`. Pins output_payload.window_start; driver formats the integer epoch day back to ISO yyyy-mm-dd.
2. The model guarantees `o.window_end_day == sale_day + 30`. Pins output_payload.window_end; inclusive upper endpoint.
3. The model guarantees `o.replacements_in_window == countInWindow(purchase_days, purchase_types, o.window_start_day, o.window_end_day)`. Pins output_payload.replacements_in_window, including both endpoints and the sale date.
4. The model guarantees `o.flagged == (o.replacements_in_window > 0)`. Pins the branch that selects overall and disallowed_loss.
5. The model guarantees `o.disallowed_loss == (if o.flagged then round2(loss) else 0.0)`. Pins output_payload.disallowed_loss at 2dp half up.
6. The model guarantees `o.ira_trap == iraInWindow(purchase_days, purchase_types, o.window_start_day, o.window_end_day)`. Pins output_payload.ira_trap; a tax_deferred account inside the window.
7. The model guarantees `o.overall == overallOf(o.flagged)`. Pins output_payload.overall.
8. The model guarantees `o.ira_trap ==> o.flagged`. From the IraImpliesCount lemma; survives only if gates keep it.

## Notes

Twin replay note: the twin driver returned an object holding both the output payload and the compliance flags, while the compare paths address the output payload directly. Two lines were appended to the driver so that it returns the output payload. The model and the compare file are unchanged, and verification passes without the adaptation.
