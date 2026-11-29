# Proven properties

1. The collateral eligibility verdict equals the classification derived from the asset code.
2. The HQLA tier equals the tier derived from the asset code.
3. The base haircut nullness flag is true exactly when the asset has no base haircut.
4. The base haircut equals the base haircut defined for the asset code.
5. The haircut adjustment is five when the asset is transfer restricted and zero otherwise.
6. The final haircut equals the capped sum of the base haircut and the haircut adjustment.
7. The adjusted value equals the cent-rounded notional reduced by the final haircut.
8. The collateral verdict is the verify-eligible code exactly for gilt, EU sovereign, and agency mortgage-backed security assets.
9. The collateral verdict is the ineligible code exactly for money market fund, tokenized deposit, and stablecoin assets.
10. The collateral verdict is one of the three declared codes for every asset.
11. The HQLA tier is the level-one code exactly for US Treasury, gilt, and EU sovereign assets.
12. The final haircut lies between zero and one hundred inclusive.
13. The haircut adjustment is either zero or five.
14. For a non-negative notional, the adjusted value is non-negative.
15. When the base haircut is not null, the final haircut is at least the base haircut.
16. The base haircut nullness flag is true exactly when the HQLA tier is the non-HQLA code.
17. Every asset falls into exactly one of the three collateral verdict codes.
18. A money market fund asset takes the ineligible verdict and the non-HQLA tier through the dedicated branch.
19. The HQLA tier is level one exactly for the three named sovereign assets, and every other asset takes a lower tier or the non-HQLA tier.
20. The final haircut stays within its bounds and the adjustment stays within its two values, so a non-null base haircut is never increased past the cap.
21. For a non-negative notional, the cent-rounded adjusted value is non-negative because the haircut factor lies between zero and one.
