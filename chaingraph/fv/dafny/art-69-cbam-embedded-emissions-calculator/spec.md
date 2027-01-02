# Proven properties

Partial proof.

It does not cover these output fields: caveats, cn_code, country_of_origin, good_category, reference.

Rounding differences of one last-digit unit occur: for cement with emissions_basis actual, direct_emissions_factor 8.56665, indirect_emissions_factor 2 and quantity_tonnes 6.9885, see_total is 9.3186 in the tool and 9.3187 in exact arithmetic, and total_embedded_emissions_tco2e is 65.123 against 65.124.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here.

The properties state that an output equals a rule written in the same model.

1. A category is indirect-eligible when it is cement or fertiliser, or when it is iron/steel (or unknown) and the CN code digits start with 72022, 720230, 720250, 720270, 720280, 720291, 720292, 720293, 720299 or 7204; aluminium, hydrogen and electricity are never indirect-eligible.
2. When the basis is "actual" and a direct value is present, seeDirect is directEF.
3. When the basis is "actual", a direct value is present, the category is indirect-eligible and an indirect value is present, seeIndirect is indirectEF multiplied by 0.376, rounded to four decimal places with halves rounded up.
4. When the basis is "actual" and a direct value is present, but the category is not indirect-eligible or no indirect value is present, seeIndirect is 0.0.
5. When the basis is "actual" and a direct value is present, defaultMarkupApplied is false.
6. Otherwise seeDirect is the default direct value for the category: 0.766 for cement, 1.894 for iron/steel or unknown, 1.503 for aluminium, 2.340 for fertiliser, 10.90 for hydrogen and 0.000 for electricity.
7. Otherwise, when the category is indirect-eligible, seeIndirect is 0.376 multiplied by 0.5, rounded to four decimal places with halves rounded up.
8. Otherwise defaultMarkupApplied is true.
9. seeTotal is seeDirect plus seeIndirect, rounded to four decimal places with halves rounded up.
10. precursorContribution is precSEE when a precursor value is present, otherwise 0.0.
11. totalEmbedded is the sum of seeTotal times qty, rounded to three decimal places, and precursorContribution, then rounded to three decimal places with halves rounded up.
12. dataQualityFlag is "HIGH" when the basis is "actual", otherwise "DEFAULT_VALUES".
13. quantityTonnes is qty, monitoringMethod is monitoring, and basis is the basis input.
14. When precursorContribution is 0.0, totalEmbedded is at least seeTotal times qty rounded to three decimal places and rounded again to three decimal places.
15. When seeIndirect is 0.0, seeTotal is at or above seeDirect rounded to four decimal places.
16. When quantityTonnes is 0.0, totalEmbedded is at or above precursorContribution rounded to three decimal places.
17. When seeDirect equals directEF, seeTotal is at or above directEF plus seeIndirect, rounded to four decimal places.
