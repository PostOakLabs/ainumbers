# Proven properties

Partial proof.

It covers only inputs where send_amount, exchange_rate, provider_fee, third_party_fees and taxes are no larger in size than 9007199254740991.

The tool can show an amount one cent lower than the proved result, because ordinary computer arithmetic rounds a half cent down where exact arithmetic rounds it up. Example: a send amount of 1000, a rate of 17.15, a provider fee of 2.5 and third party fees of 1 give an amount received of 17089.97 in the tool and 17089.98 in the proved result. The fields affected are amount_received_dest, total_to_sender_usd and the four fees amounts.

What is not checked: whether the disclosure meets Regulation E, whether the fees, taxes, rate or estimate conditions entered are true or complete, and who the sender or recipient is. accounting_identity_ok compares a figure with itself and is always true, so it does not confirm the arithmetic.

Known limit: fees and taxes larger than the send amount give a transfer amount of 0 without a warning, and a missing or unreadable exchange rate counts as 1.

The properties state that an output equals a rule written in the same model.

1. The calculation is outside this proof exactly when the send amount, rate, provider fee, third party fees or taxes is infinite or larger in size than 9007199254740991.
2. transfer_amount_usd is the send amount less the provider fee, third party fees and taxes, never below zero, rounded to six decimal places; a missing or unreadable amount counts as zero.
3. exchange_rate_disclosed is the rate rounded to six decimal places, using 1 when no number is given.
4. amount_received_dest is the transfer amount times the disclosed rate, rounded to two decimal places.
5. destination_currency and destination_country are the supplied texts, or MXN and MX when no text is given.
6. The provider fee, third party fees, taxes and their total are each shown rounded to two places.
7. total_to_sender_usd is the send amount rounded to two places.
8. disclosure_type is ESTIMATED, and estimate_permissible is true, exactly when the estimate input is the boolean true; otherwise disclosure_type is EXACT.
9. required_fields_complete is true exactly when the send amount and rate (1 when missing) are above zero and the currency and country texts (with their defaults) are not empty.
10. accounting_identity_delta is always 0 and accounting_identity_ok is therefore always true.
11. The table version, table source, regulatory basis, privacy note and anchoring note are fixed texts.
