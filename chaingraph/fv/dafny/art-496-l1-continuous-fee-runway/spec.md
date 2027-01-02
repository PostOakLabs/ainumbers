# Proven properties

Partial proof.

It does not cover these output fields: rationale.

It covers only inputs where validator_count, the target and horizon months and as_of are whole numbers, validator_count, the fee rate, the growth rate, infrastructure cost and balance are 0 or above, and the target and horizon months are between 0 and 1200.

For missing or wrong-type values the model can give a different answer from the tool. In testing 361 such inputs differed.

When the balance pays for an exact whole number of months, the tool's computer arithmetic can report the money lasting one month longer than it does. The runway can then show as OK when it is short of the target. Example: one validator, a monthly fee of 0.1, a balance of 0.4 and a target of 5 months gives 5 months and L1_RUNWAY_OK in the tool; the exact answer is 4 months and L1_RUNWAY_SHORT.

The fields that then change are months_to_depletion, depletion_offset_days (one month of days later), runway_flag, the rationale text and the L1_RUNWAY_SHORT and ESCALATION_RAISED flags. refill_amount_required does not depend on the month count and stays above 0. When the exact month is the last month of the horizon, months_to_depletion is empty instead.

The rationale text is not covered and compliance_flags are not compared. No proved property fixes the month in which the balance runs out or the refill amount beyond its being 0 or above.

The properties state that an output equals a rule written in the same model.

1. validatorCount, feeRate, growthPct, infraAnnual, balance, asOf, targetMonths, horizonMonths and feeRateDefaulted are returned unchanged.
2. feeComponentAnnual is validatorCount multiplied by feeRate multiplied by 12.0.
3. infraComponentAnnual is infraAnnual unchanged.
4. annualTco is feeComponentAnnual plus infraComponentAnnual.
5. monthsToDepletion is -1, or between 0 and horizonMonths.
6. monthsToDepletion is 0 only when balance is 0.0 or below and feeComponentAnnual or infraComponentAnnual is above 0.0.
7. When monthsToDepletion is above 0, depletionOffsetDays is monthsToDepletion multiplied by 30.4375, rounded down after adding 0.5.
8. When monthsToDepletion is 0, depletionOffsetDays is 0.
9. When monthsToDepletion is -1, depletionOffsetDays is -1.
10. When balance is 0.0 or below and feeComponentAnnual or infraComponentAnnual is above 0.0, runwayFlag is "L1_BALANCE_EXHAUSTED".
11. When runwayFlag is "L1_BALANCE_EXHAUSTED", monthsToDepletion is 0.
12. When runwayFlag is "L1_RUNWAY_SHORT", monthsToDepletion is not -1 and is below targetMonths.
13. When monthsToDepletion is above 0 and below targetMonths, runwayFlag is "L1_RUNWAY_SHORT".
14. When runwayFlag is "L1_RUNWAY_OK", balance is not 0.0 or below with feeComponentAnnual or infraComponentAnnual above 0.0, and monthsToDepletion is -1 or at or above targetMonths.
15. refillAmountRequired is 0.0 or above.
16. When validatorCount, feeRate and infraAnnual are all 0.0, monthsToDepletion is -1.
