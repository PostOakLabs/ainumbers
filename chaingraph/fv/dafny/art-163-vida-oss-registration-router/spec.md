# Proven properties

Partial proof.

It covers only inputs where the seller and destination country codes are plain ASCII text or are not text.

Most of its properties state that an output equals a rule written in the same model.

Known limits of the tool: it can name a registration scheme when the seller or destination location is not given, treating an unknown seller as outside the EU. It can send non-digital services from a seller outside the EU to IOSS, a scheme for low value imported goods. It labels transfers of a seller's own goods as Union OSS instead of the separate scheme for them.

The trimming and upper-casing of the two country codes are part of the model but no property states them.

This is technical documentation, not tax or legal advice. Check the actual transaction, the locations and the date each scheme takes effect before registering.

The properties state that an output equals a rule written in the same model.

1. The scheme is Union_OSS for a stock transfer, and also for a business to consumer supply between two different member states.
2. It is Domestic_VAT for such a supply within one member state.
3. For a seller outside the EU supplying a member state it is Non_Union_OSS for digital and platform-facilitated supplies and IOSS for other business to consumer supplies; in all other cases there is no scheme.
4. The rationale is the fixed sentence for the branch taken, and null when no branch applies.
5. eligible_for_oss is true exactly when there is a scheme other than Domestic_VAT.
6. seller_in_eu and dest_in_eu are true exactly when the code is one of the 27 member state codes.
7. A supply counts as business to consumer when its type starts with B2C or is deemed_supplier or stock_transfer.
8. supply_type, seller_establishment and destination_member_state are returned as the model reads them.
