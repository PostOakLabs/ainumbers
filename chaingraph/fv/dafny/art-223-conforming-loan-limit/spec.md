# Proven properties

Partial proof.

It covers only inputs where any supplied year, loan amount, unit count and county override are well-formed numbers, as the driver builds them.

The properties state that an output equals a rule written in the same model.

1. loan_program is the supplied program text, trimmed, or "Conventional" when none is supplied.
2. year is 2027 when no year is supplied; otherwise it is the supplied number rounded with halves up, or empty when not numeric.
3. The privacy note is a fixed text.
4. A year other than 2026 or 2027 gives "year_not_in_table" with no classification, the available years, and the 2027 table texts.
5. Otherwise a missing or non-positive loan amount gives "loan_amount_missing_or_non_positive" with no classification and the 2027 table texts.
6. With a table year and a positive amount there is no error, available_years is omitted and the loan amount is passed through.
7. units is the supplied count rounded with halves up and held between 1 and 4, or 1 when missing.
8. The state code is trimmed and uppercased, or empty when absent; AK, HI, GU and VI count as high-cost territories.
9. The baseline limit comes from the table for the year and unit count, and the high cost ceiling is one and a half times it, rounded down.
10. The area baseline is that ceiling figure in those territories and the plain baseline elsewhere.
11. The applicable limit is a positive county override if given; otherwise the ceiling for a high-cost county outside the territories; otherwise the area baseline.
12. limit_tier is "county_override", "high_cost_ceiling", "ak_hi_territory_baseline" or "baseline", following the same order of cases.
13. conforming is true when the amount is at or below both the area baseline and the applicable limit.
14. super_conforming is true when the amount is above the area baseline and at or below a higher applicable limit.
15. jumbo is true when the amount is above the applicable limit.
16. classification is "jumbo" first, then "super_conforming", and "conforming" otherwise.
17. The table version, source, regulatory basis and note are fixed texts for the chosen year.
