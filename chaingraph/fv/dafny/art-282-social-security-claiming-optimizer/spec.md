# Proven properties

Partial proof.

If you claim before full retirement age and enter earnings above the annual limit, the tool takes the withheld benefits off every year for the rest of your life, so the lifetime value, recommended claiming age and break-even age are unreliable; see Known differences. The proof follows the tool and does not correct this. The proof uses exact arithmetic for the sums it models, while the tool uses ordinary computer arithmetic, which rounds, so lifetimePV and monthlyBenefitAtClaimAge can differ in their last digits: for the published example claim-at-62-early the tool gives a lifetimePV of 284540.1995057521 and the proof 284540.1995057522. The test harness turns each input into its text form and the proof's fractions into numbers. The compliance_flags list is not covered. It does not check that any input is real.

Most of its properties state that an output equals a rule written in the same model.

1. The full retirement age, monthly benefit, lifetime value, recommended claiming age and break-even age follow the model's rules, which copy the tool.
