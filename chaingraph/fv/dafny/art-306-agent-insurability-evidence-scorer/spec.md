# Proven properties

The tool adds the composite score in floating point, so it can differ from the exact value in the last digit. Example: with the aiuc profile, two execution claims that both have matching receipts and one of which is marked as under human oversight, the tool reports 0.7999999999999999 where the exact value is 0.8. The model gives the exact value. 2 of the 6 published examples differ this way, in composite only.

The properties state that an output equals a rule written in the same model.

1. The underwriter profile is aiuc, aisure or armilla when that exact text is given and generic otherwise, and the rubric version is rubric-2026-q1.
2. Determinism is the share of execution claims whose execution hash is among the receipt hashes, and is 0 with no claims.
3. Replayability is the share of receipts with a non-empty receipt hash, and is 0 with no receipts.
4. Oversight density is the share of execution claims marked as under human oversight, and is 0 with no claims.
5. Dispute history is 0 with no claims and no receipts. Otherwise it is the share of incidents with a closing time, or 0.5 with no incidents, averaged with the reputation score held between 0 and 1 when that score is a number marked receipt-derived.
6. The composite is the sum of the four values weighted by the profile.
7. The flags for incident history supplied, self-asserted reputation and insufficient evidence follow the input, the last being true exactly when there are no claims and no receipts.
