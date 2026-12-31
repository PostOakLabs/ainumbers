# Proven properties

Properties marked [independent] relate output fields to each other or to the size of the input, without using the model's own rule functions. The others state that an output equals a rule written in the same model.

1. The tool refuses exactly when there is no input or the platform value is null.
2. The sector is echoed, as empty text when absent or null, and is eligible exactly when it is one of the two covered sectors.
3. The platform is the deemed supplier exactly when the sector is eligible, accommodation stays run from 1 to 30 nights, the supplier VAT flag is not true and the supply is within the EU.
4. The VAT flag is echoed, as null when absent, and the intra-EU flag is true only when given as true.
5. The night count is the number read from the input, or null when there is none.
6. The two dates are fixed.
7. [independent] A deemed supplier always has an eligible sector and an intra-EU supply.
8. [independent] A deemed supplier never has a supplier VAT flag of true.
9. [independent] A deemed supplier for accommodation always has a night count.
