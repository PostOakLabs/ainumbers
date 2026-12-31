# Proven properties

This proof does not cover the possession receipts or the Merkle root. They are added after the proved calculation.

The tool orders timestamps as text, not as points in time, so timestamps written with different time zone offsets or formats can be put in the wrong order. The model follows the tool.

The properties state that an output equals a rule written in the same model.

1. The document digest is the supplied text with surrounding spaces removed, and is empty when it is not text.
2. The event count is the number of events supplied.
3. The continuity breaks are exactly the events whose sending holder differs from the holder before them, and the chain is continuous exactly when there are none.
4. Each break names an event in the list.
5. The timestamp order result is true exactly when no timestamp sorts, as text, before the previous one.
6. The final holder is the receiving holder of the last event, or the initial holder when there are no events.
7. The receipts and Merkle root fields of the proved calculation are empty and the note is fixed.
