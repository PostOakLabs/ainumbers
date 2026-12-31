# Proven properties

Known limits of the tool: at exactly 10^26 operations it treats a model as a frontier model, and at exactly 500 million dollars of revenue it treats a developer as a large one, although California law requires more than those amounts. For smaller frontier developers it lists a catastrophic risk summary duty that the law gives to large developers only, and leaves out their incident reporting duty. Compute entered as a plain number rather than text, or left unreadable, is shown as out of scope.

This is technical documentation, not legal advice.

The model does not cover a compute_flops text that reads as infinite, or a numeric annual_revenue_usd that is not finite or is beyond 9007199254740991 in size. The tool answers on those.

The properties state that an output equals a rule written in the same model.

1. The model is a frontier model exactly when compute_flops is text that reads as a number of at least 1e26; a compute figure that is not text counts as 0.
2. The developer is large exactly when the model is a frontier model and annual_revenue_usd is a number of at least 500000000; a revenue that is not a number counts as 0.
3. A large frontier developer is always a frontier model developer.
4. The duty list is empty below the frontier line, holds transparency_report_pre_deployment and catastrophic_risk_assessment_summary for a frontier developer that is not large, and adds four further duties in a fixed order for a large one.
5. compute_flops is returned as the supplied text, or 0 when it is not text.
6. The compute threshold is 1e26, the revenue threshold is 500000000 and the statute citation is the tool's fixed text.
