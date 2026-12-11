# Fuzzy-Match Calibration Scorer

Given a config (algorithm, threshold) and a synthetic labelled name-pair set, computes FPR/recall/F1, scores threshold quality, and recommends calibration. No real names - synthetic fixtures only.

- Page: https://ainumbers.co/chaingraph/art-93-fuzzy-match-calibration-scorer.html
- Markdown twin: https://ainumbers.co/chaingraph/art-93-fuzzy-match-calibration-scorer.md
- MCP tool: score_fuzzy_match_calibration (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- engine (any, optional): type not evidenced by kernel source
- synthetic_pairs (any, optional): type not evidenced by kernel source

## Outputs

- fpr (number,null, required)
- recall (number,null, required)
- precision (number, optional)
- f1 (number,null, required)
- confusion_matrix (object, optional)
- threshold_assessed (number, optional)
- threshold_recommendation (number, required)
- calibration_grade (string, required)
- pairs_evaluated (number, required)
- algorithm_assessed (string, optional)
- wolfsberg_note (string, optional)
- reference_version (string, required)
- note (string, required)

## Sample

```json
{}
```

## Verify

Run the sample policy_parameters through MCP tool `score_fuzzy_match_calibration` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
