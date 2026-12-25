# Proven properties

Partial proof.

Most of its properties state that an output equals a rule written in the same model.

When prior_quarter.pass_rate is the unrounded rate the tool itself reported, the model can read it as very slightly above an equal rate this quarter and report a regression where the tool correctly reports none; with 5 of 6 passing in both quarters this happens.

For empty text values, a draws value that is not a number, or a list where an object is expected, the model can give a different answer from the tool.

The driver reads text fields as opaque values that are copied through; this is done outside the model.

This is technical documentation, not a certification or an underwriting decision. Test results are as declared; no test is run.

The properties state that an output equals a rule written in the same model.

1. quarter, aiuc_version, suite, prior_quarter and declared_prior_pack_digest are returned as supplied.
2. per_test has one row per test in order; a determinism class outside the allowed list becomes estimated and is marked as changed, and random generator details are kept only for estimated and seeded-stochastic rows.
3. total is the number of tests, passed the number with status pass, and pass_rate their ratio, empty when there are no tests.
4. chain_intact is true with no prior quarter, and otherwise only when the declared digest equals the prior pack digest; tamper_detected is true when a prior quarter exists and the chain is not intact.
5. regression.delta is this pass rate minus the prior one, empty when either is missing, and regression.regressed is true only when delta is below zero.
6. pack_claim_strength is chain-broken on tampering, otherwise insufficient with no tests, otherwise evidence-backed.
7. ha_evidence_bundle exists only when a subject is supplied, holding the subject, the receipts present, the suite version, aiuc_version and the claim strength.
