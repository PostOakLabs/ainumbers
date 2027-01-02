# Proven properties

This tool builds the skeleton of a spending mandate for a software agent from the settings the caller declares. It does not enforce anything, check any payment, or run any identity or sanctions screen; the screening entries are settings only.

Known limits: a setting that is not given in the expected form, or a merchant category list with no recognised entry, is replaced by the tool's defaults, which can be less strict than what the caller meant, so the returned settings should be checked. Amounts and limits are not checked for range.

The properties state that an output equals a rule written in the same model.

1. Each spend cap, velocity limit, timeout and yes or no setting is the supplied value read the way the tool reads it, or the stated default.
2. The rounded caps are the caps rounded to the nearest whole number, and the mandate identifier is the fixed prefix followed by the rounded single, daily and flag caps.
3. The allowed merchant codes are the recognised codes supplied, or the default list when none is recognised, so the list is never empty; the blocked codes are exactly the codes of the table that are not allowed.
4. Every element of a supplied code list that is not a recognised code is reported once, in order.
5. The schema, currency and note are fixed, and the rail, the two jurisdictions and the time window are the supplied texts or the stated defaults.
