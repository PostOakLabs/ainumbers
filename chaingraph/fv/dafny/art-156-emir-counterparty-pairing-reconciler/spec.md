# Proven properties

Partial proof.

Warning: a difference that is exactly at the tolerance can be reported as a break by the tool, because its arithmetic rounds; the proof, in exact arithmetic, says no break. Example: notional 100.00 against 99.99 at a tolerance of 0.01 percent is reported as a break. The break list, break count and reconciled mark can differ. Warning: if both reports leave out a matching field, the tool counts it as compared and matched, and can report the pair as reconciled. When a report is not an object (for example plain text), the tool can still read characters from it and report breaks the proof does not; this was 4 of 4,000 altered inputs. The test harness turns each matching field name into text, treats a missing list or report as empty and converts the values shown in each break back. It does not check that either report is true or complete, and it is not regulatory advice. Inputs on which the tool stops with an error were left out of the comparison (59 altered inputs).

Most of its properties state that an output equals a rule written in the same model.

1. The pairing mark, fields compared, break list, break count and reconciled mark follow the stated rules.
