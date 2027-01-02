# Proven properties

Properties marked [independent] relate output fields to each other or to the size of the input, without using the model's own rule functions. The others state that an output equals a rule written in the same model.

1. The tool refuses exactly when a required field is absent or malformed, or a named person has no identity record.
2. The architecture type, assessment route and dates are echoed.
3. The route is eligible exactly when it is one of the permitted routes.
4. The certification check passes exactly when no certification is required or the assessor claims a required one.
5. The independence check passes exactly when no assessor identity overlaps an implementer identity.
6. The date check passes exactly when both dates are ISO dates and the assessment is not after the deadline.
7. The assessment is eligible exactly when all four checks pass.
8. The overlapping identities are the assessors who are also implementers, sorted.
9. The failing reason names the first check that did not pass.
10. [independent] The assessment is eligible exactly when no failing reason is given.
