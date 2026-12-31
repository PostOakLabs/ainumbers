# Dafny proofs for ChainGraph kernels

This directory publishes, for each kernel that carries a Dafny proof, the four
artifacts a reader needs in order to re-check the claim without trusting us:

```
chaingraph/fv/dafny/
  README.md                       this file
  proof-record.schema.json        the shape every proof-record.json must have
  <tool_id>/
    model.dfy                     the Dafny model (self-contained, no includes)
    spec.md                       the properties the model proves, in plain English
    fixtures.json                 the golden vectors used for the differential twin replay
    proof-record.json             the "receipt": verify, vacuity, mutation, twin numbers
```

## What is claimed, and what is not

Every claim here is about the **Dafny model**, proved by machine over exact
rationals (`real` in Dafny is exact, not IEEE-754). The link from the model to
the shipped JavaScript kernel is **measured, not proved**: a differential twin
replay compares the Dafny-compiled twin against the kernel's recorded outputs
on the published golden vectors, and `proof-record.json` states the measured
maximum divergence. No file in this tree says or implies that any shipped
kernel is "proved correct".

Each `proof-record.json` also states the mutation kill rate: the share of
small specification and body mutants of the model that verification catches.
The publish gate is at least 0.80 under the scorer's exclusion rules (malformed
mutants, wrapper methods, lemmas and vacuous clauses are excluded from the
denominator), so the number cannot be padded by trivial mutants.

## Re-check a proof locally, three commands

```
dotnet tool install --global dafny --version 4.11.0
git clone https://github.com/PostOakLabs/ainumbers && cd ainumbers
dafny verify chaingraph/fv/dafny/<tool_id>/model.dfy
```

`dafny verify` must print `0 errors` on the pinned toolchain (Dafny 4.11.0 with
its bundled Z3).

## Deeper checks

- **Record shape and digests**: `node scripts/check-fv-pilot-badge.mjs --check`
  re-validates every `proof-record.json` against `proof-record.schema.json` and
  re-computes the `model_digest`, `spec_digest` and kernel digests against the
  files in the tree.
- **Mutation kill rate**: `oss/fv-dafny/` ships the zero-dependency scorer and
  twin driver, so the kill rate can be re-derived from a published folder.
- **CI**: the `dafny-verify` workflow re-runs `dafny verify` on every model with
  the pinned toolchain. A red on an *unchanged* proof is a non-blocking
  quarantine for review, never a merge blocker; a kernel edit drops the badge
  instead, through the digest check in `scripts/check-fv-pilot-badge.mjs`.

## Badges

The class C badge "Machine-checked proof (Dafny)" is derived, never authored,
from `chaingraph/fv-pilot/<tool_id>.json` records: the badge shows only while
the recorded kernel digest still matches the kernel's current bytes. Which
kernels carry a proof, and which do not, is stated on the methods page; the
absence of a folder here means the kernel has no machine proof.

## Proof folders published without a badge

The following 37 folders are published as proof folders only. Their
`chaingraph/fv-pilot/` records are unchanged, so none of them carries the class
C badge. Each `proof-record.json` was produced by a fresh re-run of the four
gates on the exact published bytes.

`art-58`, `art-651`, `art-394`, `art-287`, `art-558`, `art-433`, `art-601`,
`art-224`, `art-418`, `art-199`, `art-393`, `art-85`, `art-413`, `art-293`,
`art-213`, `art-491`, `art-362`, `art-241`, `art-687`, `art-47`, `art-206`,
`art-401`, `art-673`, `art-208`, `art-82`, `art-192`, `art-397`, `art-193`,
`art-194`, `art-550`, `art-349`, `art-676`, `art-674`, `art-678`, `art-677`,
`art-57`, `art-657`.

Where a folder's replay needed an adaptation, the adaptation is named in the
`claim` field of its `proof-record.json` and in a Notes section of its
`spec.md`:

- `art-558`: one compare path outside the replayed output payload was removed.
- `art-687`, `art-47`, `art-206`, `art-401`: the twin driver was adapted to
  return the output payload.
- `art-676`, `art-674`, `art-678`, `art-677`, `art-57`: the twin driver was
  wrapped in a Proxy that maps double-underscore field names to the
  quadruple-underscore names Dafny generates.
- `art-82`: two commented-out ensures blocks were deleted from the model, each
  duplicating an active clause; see `DEADCOMMENT-DISCLOSURE.json` in its folder.

The driver and compare-file adaptations touch only the replay harness; the
model's verification result does not depend on them.

## Corrections, December 2026

We compared the published models with their kernels again. The 14 records below claimed more than that comparison supports. Their `claim` text has been corrected; for `art-463-recalc-suite` the `max_divergence` number and for `art-705-bond-ladder-builder` the `tolerance` text are corrected too. No model, specification, test case or digest has changed.

- `art-06-genius-act-reserve-attestation`: Measured against an earlier kernel version; no difference found on the same inputs with the kernel as of 22 December 2026.
- `art-08-en16931-einvoice-batch-validator`: On 1 of 4 test cases, two rules with equal counts are listed in the opposite order.
- `art-60-agent-economy-runtime-fit-diagnostic`: One remediation sentence differs: an arrow is written as the word "to".
- `art-193-metadata-sanitization-prover`: One warning sentence comes back empty on 1 of 3 test cases, and the record hash is not reproduced.
- `art-224-fha-mip-eligibility`: On the kernel as of 22 December 2026 the table version, table source and short-term high-balance rate differ.
- `art-374-test-nav-error-materiality`: The disclaimer sentence differs from the kernel in punctuation on all 4 test cases.
- `art-413-screen-sanctions-private`: Only the list version is compared with the 2 published test cases; their screening results came from a private list and cannot be replayed.
- `art-433-call-report-rcr-capital`: On the kernel as of 22 December 2026, 1 of 2 test cases differs: the kernel refuses a leverage buffer value that the model still calculates.
- `art-463-recalc-suite`: The maximum difference is 0.01, not 0: one prepaid variance percentage is -8.33 in the kernel and -8.34 in the model.
- `art-543-csdr-penalty-recompute`: On the kernel as of 22 December 2026, 2 of 3 test cases differ: the kernel now declines to calculate them.
- `art-569-muni-arbitrage-spending-exception-checker`: On 1 of 3 test cases the model does not return the reason code for incomplete inputs.
- `art-582-genius-reserve-disclosure-conformance-monitor`: The model uses an earlier 30-day rule and covers 2 of 6 requirements, so attestation and overall verdicts can differ.
- `art-617-m3p-monthly-cap-calculator`: Measured against an earlier kernel version; on invalid input the current tool can still display the numerator.
- `art-705-bond-ladder-builder`: Two counts are returned as text rather than numbers, and the error details for a refused input are not reproduced.

The replay check compared values that are not numeric-tolerance fields by their text form. A list of records was therefore checked for its length only, not for the contents of each record, a single record was not checked at all, and a number and the same digits as text counted as equal.

The models of the following 54 records do not return every field the kernel returns, so agreement was not measured for the missing fields:

`508-repo-haircut-collateral-calculator`, `817-eth-l2-stage-classifier`, `844-workload-identity-claims`, `art-08-en16931-einvoice-batch-validator`, `art-179-ifrs17-risk-adjustment-checker`, `art-183-irrbb-eve-shock-calculator`, `art-193-metadata-sanitization-prover`, `art-205-license-terms-assembler`, `art-209-nft-metadata-validator`, `art-217-trid-apr-accuracy`, `art-24-mastercard-agentic-token-builder`, `art-252-validate-cat-bond-trigger-terms`, `art-253-run-illustration-selfsupport-test`, `art-255-compute-lcm-rate-derivation`, `art-290-check-linea-l2-finality-window`, `art-327-tvm-annuity`, `art-329-tvm-bond-duration`, `art-330-tvm-dv01`, `art-331-tvm-convexity`, `art-336-compute-ltv-ratios`, `art-363-compute-dscr`, `art-365-compute-globe-topup-tax`, `art-370-supervisory-scenario-replay`, `art-373-recompute-fund-nav`, `art-397-lint-trace-cat-reports`, `art-411-ai-addendum-assembler`, `art-42-arc-fit-diagnostic`, `art-428-cyber-incident-clock`, `art-433-call-report-rcr-capital`, `art-517-audit-trail-completeness`, `art-530-default-fund-cover2-sizing`, `art-531-member-margin-call-lifecycle`, `art-534-aml-lookback-disposition-rollup`, `art-54-digital-trade-rules-checker`, `art-541-best-execution-recompute`, `art-543-csdr-penalty-recompute`, `art-546-dtcc-ca-iso20022-validator`, `art-550-reg-e-remittance-disclosure-check`, `art-564-ucp-checkout-payload-lint`, `art-569-muni-arbitrage-spending-exception-checker`, `art-582-genius-reserve-disclosure-conformance-monitor`, `art-583-beacon-seeded-fair-sampling-deriver`, `art-617-m3p-monthly-cap-calculator`, `art-621-summa-mst-liability-aggregator`, `art-63-agent-service-metering-modeler`, `art-657-forecast-accuracy-scorer`, `art-672-fx-funding-sequencer`, `art-673-lending-recall-prioritizer`, `art-68-carbon-compliance-fit-diagnostic`, `art-686-ltc-funding-comparator`, `art-705-bond-ladder-builder`, `art-706-yield-curve-gspread`, `art-84-settlement-efficiency-kpi`, `rca-03-iso20022-address-migration-verifier`.

The programs that feed inputs to each compiled model are not published. For 16 records, the copy used in this comparison could not be tied to the published model by file digest, so what this comparison says about them is unconfirmed. Three of them are in the list of 54 (`art-183-irrbb-eve-shock-calculator`, `art-209-nft-metadata-validator`, `rca-03-iso20022-address-migration-verifier`). None of the 14 corrected records is affected.

### Second correction, December 2026

We checked 57 more published records against their model contracts and current kernels. One record (`art-05-eu-ai-act-credit-scoring-conformity`) is withdrawn; the other 56 have corrected wording in `claim` and, where needed, in `spec.md` and `properties`. No model or test case was changed.

- `art-05-eu-ai-act-credit-scoring-conformity`: Withdrawn: the published contract has a condition no input can meet, so it does not establish any guarantee.
- `art-224-fha-mip-eligibility`: Omits the 0.15% short-term rate for loans above $726,200 at LTV 78% or lower; table metadata also differs.
- `art-213-perp-liquidation-calculator`: At exactly zero buffer the model reports RED while the tool reports AMBER.
- `827-agent-cred-class-matrix`: Echoes a modeled review list; does not prove identical entries, order or count in the tool.
- `art-04-agent-identity-attestation-checker`: Root-only check counts were described like the tool's combined root and delegation totals.
- `art-136-slsa-provenance-verifier`: Build level is normalized from the declared value alone, separately from predicate checks.
- `art-183-irrbb-eve-shock-calculator`: Uppercases ASCII letters only, so currency normalization and lookup can differ on Unicode input.
- `art-193-metadata-sanitization-prover`: Residual counts are lower bounds, not exact, and byte equality is conditional; record hash is omitted.
- `art-208-royalty-split-validator`: Address format is checked on normalized lowercase strings, not raw input spelling.
- `art-209-nft-metadata-validator`: Counts only ten recognized top-level keys and ignores custom keys the tool counts.
- `art-241-cbpr-structured-address-linter`: Uses a Boolean compliant flag and omits the tool's indeterminate result for incomplete inputs.
- `art-293-einvoice-format-validator`: Internal missing count includes VAT failures that the tool reports outside missing_fields.
- `art-31-a2a-x402-extension-mandate-validator`: Model check list does not guarantee identical warning entries or counts in the tool.
- `art-256-validate-openids-homeowners-record`: Inner contract pins PII keys, warnings and section results; raw contract does not guarantee them.
- `art-283-pension-lump-sum-vs-annuity-decision-engine`: Raw contract guarantees the two returned rates match, not that either solves present value.
- `art-592-x402-domain-nonce-window-checker`: Does not verify signatures or on-chain nonce reuse; result wording overclaimed verification.
- `art-651-authzen-conformance-fixture`: Covers local fixture decision rules only, not live authentication or access approval.
- `art-68-carbon-compliance-fit-diagnostic`: Takes the threshold decision as input and does not validate tool scoring tables or declarant status.
- `art-92-screening-list-coverage-checker`: Scope text tightened: checks declared list settings only, not live screening or malformed inputs.
- `art-58-cross-network-settlement-validator`: Uses supplied leg summaries and whole-second timeouts, not raw leg parsing or fractional timeouts.
- `art-582-genius-reserve-disclosure-conformance-monitor`: Stale 30-day attestation model; disagrees with current month-end deadline and 6-rule overall result.
- `art-583-beacon-seeded-fair-sampling-deriver`: Checks error and selection counts only, not text cleanup, draw derivation or row order.
- `art-597-c2pa-aiml-assertion-decoder`: Said all entries, but empty placeholders are skipped when listing actions and source types.
- `art-599-gleif-snapshot-digest`: Checks supplied date precedence and echoed byte count, not XML parsing or date validity.
- `art-60-agent-economy-runtime-fit-diagnostic`: Computes scores from supplied points; warning and remediation text differ slightly in punctuation.
- `art-601-dora-roi-gleif-preflight-pack`: Model returns empty rollup lists on early stop, while the tool can omit those fields.
- `art-602-mica-register-presence-check`: Does not prove full CSV parsing, match contents or JS vs character length on non-ASCII text.
- `art-608-erc2981-royalty-calculator`: Properties read as applying on all branches, but the tool skips calculation on refused inputs.
- `art-617-m3p-monthly-cap-calculator`: On invalid input the model hides the numerator, while the current tool can still display it.
- `art-621-summa-mst-liability-aggregator`: Model reports error index and count from supplied leaves; tool may omit them on container refusal.
- `art-63-agent-service-metering-modeler`: USDC-only property describes the older entry point; the tool and raw model preserve supplied currency.
- `art-65-ai-conformity-pack-builder`: Some named scores are internal, and doc_count does not prove coverage of every Annex IV section.
- `art-657-forecast-accuracy-scorer`: Model does not prove the tool's 500-forecast batch cap or its logarithm calculation.
- `art-672-fx-funding-sequencer`: Wrapper properties echo supplied results and do not prove ordering, margins or duplicate refusal.
- `art-673-lending-recall-prioritizer`: Queue-length property applies only to accepted batches, not requests the tool refuses; tied recalls with different ids can come out in another order.
- `art-674-eba-im-model-validation-tracker`: Does not prove input validation refusals or age calculation from raw dates.
- `art-676-proxy-voting-record`: Tool can round very large share totals, and proof omits positions the tool refuses.
- `art-678-consultation-response-tracker`: Properties cover accepted records only, not empty or duplicate registers rejected by the tool.
- `art-686-ltc-funding-comparator`: Tool can round differently at a half-cent tie and print calculation amounts with different precision.
- `art-691-regulatory-obligations-register`: Owner coverage percentage can differ by one tenth at a rounding tie.
- `art-692-close-posting-lineage`: Omitted the nonempty valid-intake condition; empty gap lists do not cover refused submissions.
- `art-701-three-way-invoice-match`: Scope note tightened: accepted records only, not input validation or very large amount precision.
- `art-706-yield-curve-gspread`: Covers linear interpolation only, not the tool's cubic option or negative tie rounding.
- `art-77-t1-settlement-readiness-diagnostic`: Wrapper properties echo supplied scores; raw defaults can differ from tool handling of null values.
- `art-782-modified-premium`: Properties echo supplied fields; exact calculation and tool can round boundary amounts differently.
- `art-791-check-je-multicurrency-balance`: Properties cover processed entries only, not validation refusals or very large residual precision.
- `art-84-settlement-efficiency-kpi`: Empty-batch benchmark gap, separate flags and half-cent penalty tie rounding differ in the tool.
- `art-842-soc-report-coverage-gap`: Properties echo supplied coverage results and do not prove when the tool declines invalid inputs.
- `art-85-pqc-timeline-fit-diagnostic`: Model returns a short grade label, while the tool displays different recommendation text.
- `art-99-mica-transitional-deadline-router`: Model checks valid calendar dates only; invalid date handling in the tool is not established.
- `rca-03-iso20022-address-migration-verifier`: Tool can round readiness differently at a cutoff and emits flags inside and outside output_payload.
- `sim-07-open-banking-consent-flow-stress`: Model computes unrounded ratios, while the tool rounds success rate and average steps for display.
- `art-437-fr2052a-inflow-outflow-classifier`: Model does not reproduce the tool's text-to-number conversion or per-row rounding before totaling.
- `art-463-recalc-suite`: Tolerance percentage is truncated to hundredths, so small variances can differ; prepaid pct differs by 0.01.
- `art-530-default-fund-cover2-sizing`: Needs at least one member and one scenario; the tool's answer for an empty set is not proved.
- `art-531-member-margin-call-lifecycle`: Does not cover which inputs the tool rejects, or how many.
- `art-82-securities-settlement-message-linter`: Does not prove the flag for a settlement date before the trade date, or its effect on the status.

Kernels change after a proof is published. A record describes the kernel only while its kernel_digest matches the kernel file; if they differ, treat the proof as being about the earlier version.
