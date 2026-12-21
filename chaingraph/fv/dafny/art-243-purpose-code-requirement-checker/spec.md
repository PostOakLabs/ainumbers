# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.jurisdiction_requires_purpose_code == Mandated(jur)`.
2. The model guarantees `o.jurisdiction_reason == (if Mandated(jur) then MandateReason(jur) else "No purpose code mandate identified in CPMI d218 country profiles for " + (if |country| == 0 then "unknown" else country) + ". Verify current CPMI d218 guidance as requirements evolve.")`.
3. The model guarantees `o.required_code_types == (if Mandated(jur) then ["PurpCd"] else [])`.
4. The model guarantees `o.code_type_required == (if Mandated(jur) then "PurpCd" else "none")`.
5. The model guarantees `o.purpose_code_provided == (|purpose| > 0)`.
6. The model guarantees `o.purpose_format_valid_present == (|purpose| > 0)`.
7. The model guarantees `o.purpose_format_valid == fmtValid`.
8. The model guarantees `o.purpose_code_compliant == (!(Mandated(jur) && !(|purpose| > 0)) && !((|purpose| > 0) && !fmtValid))`.
9. The model guarantees `o.category_purpose_code_provided == (|category| > 0)`.
10. The model guarantees `o.swiftgo_amount_ok == (amount > 0.0 && amount <= 12500.0)`.
11. The model guarantees `o.swiftgo_category_ok == ((|category| > 0) && catAccepted)`.
12. The model guarantees `o.swiftgo_eligible == (o.swiftgo_amount_ok && o.swiftgo_category_ok)`.
13. The model guarantees `o.swiftgo_notes == (if o.swiftgo_amount_ok then [] else if amount <= 0.0 then ["Amount not provided or zero -- SwiftGo eligibility cannot be determined."] else ["Amount USD " + amountTxt + " exceeds SwiftGo maximum of $12500."]) + (if o.swiftgo_category_ok then [] else if |category| == 0 then ["ExternalCategoryPurpose1Code (CtgyPurp/Cd) absent -- required for SwiftGo eligibility check."] else ["Category purpose code \"" + category + "\" not in SwiftGo accepted set: " + AcceptedJoin() + "."])`.
14. The model guarantees `o.issues == (if jur == JInvalid then [Issue("COUNTRY_INVALID", "ERROR", "beneficiary_country", "beneficiary_country must be a valid ISO 3166-1 alpha-2 country code.")] else []) + (if Mandated(jur) && !(|purpose| > 0) then [Issue("PURPOSE_CODE_REQUIRED", "ERROR", "Purp/Cd", "Beneficiary country " + country + " requires ExternalPurpose1Code. " + MandateReason(jur))] else []) + (if (|purpose| > 0) && !fmtValid then [Issue("PURPOSE_CODE_FORMAT_INVALID", "WARNING", "Purp/Cd", "Purpose code \"" + purpose + "\" not in 4-char alphanumeric ISO 20022 ExternalPurpose1Code format.")] else [])`.
15. The model guarantees `o.flags == (if o.purpose_code_compliant then [] else ["PURPOSE_CODE_NON_COMPLIANT"]) + (if Mandated(jur) && !(|purpose| > 0) then ["MANDATORY_PURPOSE_CODE_MISSING"] else [])`.
16. The model guarantees `o.constants == ConstantsTwin()`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, passing raw country, amount, purpose and category values into Dafny so trimming, upper-casing, jurisdiction classification and format checks live in Dafny, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only. Coercions: non-string maps to empty string, non-finite amount maps to 0, exponent-form numbers throw. Twin note: 3 vectors (thin); max divergence 0 on the current main kernel.
