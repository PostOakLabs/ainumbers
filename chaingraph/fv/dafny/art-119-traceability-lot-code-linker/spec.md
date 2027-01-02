# Proven properties

Known limit: events with no lot codes count as linked, so a chain with missing codes can be reported as intact. Check that every event has its lot codes.

The properties state what each output is, in terms of rules written in the same model.

1. The lineage: one entry per event with its step number, event type and lot code, whether it links to the event before it (the first always does; a later one when its prior lot code is strictly equal to the lot code before), and whether it is a transformation.
2. The list of breaks: every later event that neither links nor is a transformation, with its position, lot code, expected prior code and given prior code.
3. The depth, which is the number of events.
