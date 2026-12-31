# Proven properties

Known limits: rule R4 reads a function header from "function" to the first "{" after its first ")", so a declaration with no body runs on and can borrow a later function's gate. The R5 text says "no adjacent MAX-bound require(...)", but a MAX-bound require anywhere in the source clears the finding. The R6 texts speak of an "adjacent" "// UPGRADEABLE:" disclosure, but a disclosure anywhere in the source counts. The tool is a text scan, not a compiler: a pass does not show that a contract is safe.

The properties state that an output equals a rule written in the same model.

1. For a Solidity source, the severity of each of the six rules follows the source-text rule written in the model.
2. For an ABI artifact, the severity of rules 1 to 3 follows the ABI entries, and rules 4 to 6 are warnings.
3. The fail and warning counts, the overall verdict, the artifact kind and the ruleset profile.
4. The six findings' identifiers, severities, loci and texts, and the per-rule pass flags.
