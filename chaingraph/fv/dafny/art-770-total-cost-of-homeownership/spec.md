# Proven properties

Partial proof.

Terms or holding periods over 100 years and annual rates over 1,000% were not tested: the model did not finish on very large ones (the tool itself caps the term at 40 years), and at very large rates the tool returns empty values where the proof's exact arithmetic gives numbers. This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. 576 of 1,050 inputs differed in at least one of these fields: loanBalanceAtExit, oppCost, grossCost, netCost, costPerMonth, netCostPerMonth, breakEvenMonthlyRent, totalPropertyTax, totalMaintenance, totalHOA, totalUtilities and totalInsurance. All but one differed only in the last digits (for example loanBalanceAtExit 325498.9990509654 from the tool and 325498.9990509657 from the proof). In one, netCostPerMonth and breakEvenMonthlyRent differed by one cent (4093.58 from the tool, 4093.59 from the proof). It is not financial or tax advice and does not check any price, rate or tax figure supplied.

Most of its properties state that an output equals a rule written in the same model.

1. The payment, the cost totals, the exit values, the shares, the refusals and the input errors follow the stated rules in exact arithmetic.
