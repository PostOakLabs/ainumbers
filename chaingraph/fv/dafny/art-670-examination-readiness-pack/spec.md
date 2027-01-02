# Proven properties

Partial proof.

It covers only inputs where no whole number is larger in size than 9007199254740991.

The properties state that an output equals a rule written in the same model.

1. An input containing a whole number larger in size than 9007199254740991 is outside the model, with reason "input_whole".
2. Otherwise a field that cannot be read as text throws a "TypeError" with the message "Cannot convert object to primitive value".
3. Otherwise invalid intake is declined, with its error list, valid false and the single flag "EXAMPACK_INTAKE_INVALID"; valid intake produces a pack.
4. total, delivered and open count all requests and those with status delivered and open.
5. overdueIds lists, in request order, open requests due before the as_of date, and overdueCount is how many there are.
6. The delivered share is kept in tenths of a percent, rounded with halves up.
7. findings holds one overdue_requests check, "FAIL" when anything is overdue and "PASS" otherwise, with the counts.
8. overall is "READY" at 1000 tenths with nothing overdue, "NOT_READY" at 0 tenths, and "AT_RISK" otherwise.
9. An annex appears only when a module checklist is supplied, and an evidence handoff only when evidence request ids are supplied.
10. The annex lists the module's three checklist items, marking unsupplied ones "NOT_ASSESSED", with pass, fail, not assessed and missing counts.
11. The annex verdict is "GAPS" with any fail, otherwise "INCOMPLETE" with any item not assessed, and "COMPLETE" otherwise.
12. An amla annex is marked pre-effective when as_of is before "2028-01-01".
13. Each evidence id is "ELIGIBLE" if delivered, "BLOCKED_OVERDUE" if overdue, and "BLOCKED_NOT_DELIVERED" otherwise; three binder tools are listed.
14. Flags record intake, module and overall status, then annex status and verdict, and "EXAMPACK_EVIDENCE_HANDBLOCKED" if any evidence id is blocked.
