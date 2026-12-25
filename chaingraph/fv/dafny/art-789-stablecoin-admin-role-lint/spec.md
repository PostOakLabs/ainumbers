# Proven properties

Partial proof.

It reads no chain or contract, checks no signature or identity and does not show who holds any key or role.

Most of its properties state that an output equals a rule written in the same model.

This tool checks a declared map of administrator roles and holders.

The properties state that an output equals a rule written in the same model.

1. A profile other than fiattoken, usdp or generic, or a missing roles map or holder list, is refused with verdict "REFUSED" and manual review.
2. Every holder must be an object with a non-empty label.
3. Holder labels that look like key material, such as an address or long hex key, cause refusal and are listed.
4. Outside the generic profile every required role must be mapped, or the refusal names the missing ones.
5. Required roles are owner, proxy_admin, master_minter, pauser, blacklister and rescuer for fiattoken, and owner, pauser, asset_protection and supply_controller for usdp.
6. The generic profile refuses blank role names, and input passing all these checks is not refused.
7. Role pairs required to be distinct come from the profile and require_distinct; a pair sharing a label is a violation.
8. multi_role_labels lists labels holding more than one declared role.
9. single_signer_critical lists declared roles held by a single signer: kind eoa, or one signer without a threshold.
10. Each minter's allowance is compared with any single-minter ceiling, and is over it only when above.
11. total_breach is reported when a total ceiling is set and the summed allowances are above it.
12. cap_pause, cap_freeze and cap_upgrade show whether the pausing, freezing and upgrade role is held, and by whom.
13. Freeze uses asset_protection for usdp and blacklister otherwise; usdp has no upgrade role.
14. Unknown role names are warnings, and required-distinct roles sharing a label are failures.
15. A label with several declared roles is a warning, or a failure from 3 roles, and single-signer roles are warnings.
16. Minter allowances above a single or total ceiling are failures.
17. A role named in require_multisig_for whose holder does not qualify as multisig is a failure.
18. The verdict is "FAIL" with any failure, otherwise "PASS_WITH_FINDINGS" with any warning, and otherwise "PASS".
19. Manual review is required exactly when the verdict is not "PASS".
