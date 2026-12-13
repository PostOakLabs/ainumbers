# Proven properties

1. The GENIUS Act applies field equals the classification derived from the asset, jurisdiction, and transfer value inputs.
2. The GENIUS Act applies field is EXEMPT if and only if the asset is the exempt asset code.
3. The GENIUS Act applies field is APPLIES if and only if the asset is the stablecoin code, the jurisdiction is the US code, and the transfer value flag is true.
4. The GENIUS Act applies field is NOT APPLICABLE if and only if neither the exempt case nor the APPLIES case holds.
5. The GENIUS Act flag field equals the GENIUS Act flag code for the same inputs.
6. The MiFID II applies field equals the classification derived from the asset, issuer, and economic rights inputs.
7. The MiFID II applies field is APPLIES if and only if the asset is the financial instrument code and either economic rights are present or the issuer is one of the two qualifying issuer codes.
8. The MiFID II applies field is NOT APPLICABLE if and only if the MiFID II APPLIES condition does not hold.
9. The MiFID II flag field equals the MiFID II flag code for the same inputs.
10. The MiCA applies field equals the classification derived from asset, jurisdiction, issuer, economic rights, and transfer value inputs.
11. The MiCA applies field is NOT APPLICABLE if and only if MiFID II applies or the jurisdiction is not the EU code.
12. The MiCA applies field is APPLIES if and only if MiFID II does not apply, the jurisdiction is the EU code, and the asset is not the note asset code.
13. The MiCA applies field is NOTE if and only if MiFID II does not apply, the jurisdiction is the EU code, and the asset is the note asset code.
14. The MiCA flag field equals the MiCA flag code for the same inputs.
15. The DLT pilot applies field equals the classification derived from asset, jurisdiction, on-chain status, market-cap availability, and market cap inputs.
16. The DLT pilot applies field is ELIGIBLE if and only if the asset is the tokenized security code, the asset is on a DLT network, the jurisdiction is the EU code, the market cap is known, and the market cap is at most 500000000.
17. The DLT pilot applies field is NOT ELIGIBLE if and only if the same base conditions hold and the market cap is greater than 500000000.
18. The DLT pilot applies field is UNKNOWN if and only if the same base conditions hold and the market cap is not known.
19. The DLT pilot applies field is N/A if and only if the base conditions do not hold.
20. The DLT pilot flag field equals the DLT pilot flag code for the same inputs.
21. The result count is four.
22. Each applies field takes only its declared outcomes: GENIUS Act is EXEMPT, APPLIES, or NOT APPLICABLE; MiFID II is APPLIES or NOT APPLICABLE; MiCA is APPLIES, NOTE, or NOT APPLICABLE; DLT pilot is ELIGIBLE, NOT ELIGIBLE, UNKNOWN, or N/A.
23. If the DLT pilot applies field is ELIGIBLE then MiFID II applies or MiCA applies.
