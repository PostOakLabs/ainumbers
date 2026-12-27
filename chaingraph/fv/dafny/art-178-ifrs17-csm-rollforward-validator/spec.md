# Proven properties

Partial proof.

When a release equals the whole balance, the tool's rounding can wrongly mark the contract as onerous and the roll-forward as not valid. Example: opening 660640.62, new business 40953.61, interest 9931.32, experience adjustments -5975.73, currency adjustments -754.11 and release 704795.71 come to exactly zero, but the tool gives a loss component of about 0.000000000014 with onerous true and csm_valid false, and the proof gives 0, false and true. This happened in 9,700 of 20,000 random full releases in cents and in none of 20,000 with other release amounts. With amounts in cents, closing_csm and loss_component can also differ from the proof in the last digits. The 4,000 inputs in the test below did not differ. It does not check that any movement is measured correctly, does not apply the rest of IFRS 17, and is not accounting or audit advice. The test harness reads the six figures the way the tool does and turns the result back into the tool's output. One generated input made the tool itself throw and was not compared.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The closing contractual service margin, the loss component, the onerous mark and the valid mark follow the stated roll-forward rules from the six supplied movements.
