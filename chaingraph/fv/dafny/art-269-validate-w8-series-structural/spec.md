# Proven properties

Partial proof.

It does not cover these output fields: validity_expiry_date.

It covers only inputs where the form, status, country and rate values are not lists or objects, and both dates are text with whole numbers between the dashes, or empty or absent.

What is not checked: the payee's identity or taxpayer number, the signature or content of the form, whether the form was really signed on the given date, or whether a treaty rate applies to this income. The treaty table holds dividend rates only. This is not tax or legal advice.

Known limit: when form_date or reference_date is missing or empty, no expiry error is raised, so a form can be reported structurally valid without any expiry check.

Known limit: dates are not checked to be real calendar dates, days_until_expiry is approximate (365 days a year and 30 a month), and a treaty country that is not in the table is not rate checked.

The properties state that an output equals a rule written in the same model.

1. form_type and the two status codes are returned as given, or empty when absent; treaty_country and treaty_rate_pct are returned as given, or null when empty, zero or false.
2. statutory_withholding_rate_pct is always 30.
3. The table version, table source, regulatory basis, privacy note and advice note are fixed texts.
4. form_ch3_compatible is false only when the form type is one of the five W-8 forms and the chapter 3 status is not in that form's built-in list; W-8BEN allows only Individual.
5. ch3_ch4_consistent is false exactly when a W-8BEN-E has status Individual with a chapter 4 status that is not an NFFE one, or an FFI, Participating_FFI or Nonparticipating_FFI status goes with Individual or Estate.
6. validity_window_ok is true exactly when both dates are read and the reference date is not after December 31 of the third year after the form year.
7. days_until_expiry is form year plus 3 times 365, plus 391, minus reference year times 365 plus reference month times 30 plus reference day.
8. treaty_rate_expected is the built-in dividend rate for the country, given when a country and a rate are supplied and the country is in the table.
9. treaty_rate_valid is true when treaty_rate_pct is a number at most that expected rate, false otherwise, and null when there is no expected rate.
10. violations lists, in a fixed order, an unknown form type, chapter 3 status or (for W-8BEN-E and W-8ECI) chapter 4 status, a form and status mismatch, each chapter 3 and 4 conflict, expiry, and a treaty rate that is too high or missing.
11. violation_count is the number of violations, and is_structurally_valid is true exactly when it is 0.
