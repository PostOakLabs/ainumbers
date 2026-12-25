# Proven properties

Warning: a statement can be reported conformant with no geolocation data, on the statement's own say-so, and names, codes and the country are checked for presence or shape only. Do not treat a conformant result as proof that any identifier, place or product is real or that the statement meets the law.

A claimed exemption is also taken on the statement's own say-so. The quantity check accepts some values that are not plain numbers, and the quantity shown can be rounded.

The properties state that an output equals or satisfies a rule written in the same model.

1. The number of fields checked is 8; passed fields plus missing fields is 8; the result is conformant exactly when nothing is missing.
2. Each of the eight field names is in the missing list exactly when its rule fails, and the list is as long as the number of failed rules.
3. The quantity is never negative, is above zero exactly when quantity is not listed as missing, and equals the number the model reads from the input.
4. The country of production is returned exactly when it is non-blank text, trimmed.
5. The micro operator exemption is true exactly when the input field is the value true.

A quantity nested in more than 1000 lists is read differently by the model and the tool.
