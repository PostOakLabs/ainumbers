# Proven properties

Known limit: the tool requires a provider LEI in cases where the official templates can allow another identifier. Use the code type allowed for that provider and jurisdiction, including EUID where applicable, and the separate rules for individuals acting in a business capacity. Do not replace a legitimate identifier to get a passing result; check the official templates and filing validation. The tool does not produce the official submission file.

The properties state that an output equals a rule written in the same model.

1. The entity, provider, function and contract records are the input values, trimmed, with identifiers filled in when missing.
2. Each record gets its mandatory-field, LEI and reference findings in order, with pass or fail by the stated rules; the LEI test is the ISO 17442 mod-97 check.
3. The LEI check-digit failure, dangling function reference and contract provider mismatch messages are as stated.
4. The pass and fail counts, the overall result and the list of flags follow from the findings.
