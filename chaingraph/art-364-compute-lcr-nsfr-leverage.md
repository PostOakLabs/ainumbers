# LCR / NSFR / Leverage Ratio Calculator

Basel III point-in-time calculator for LCR (BCBS 238), NSFR (BCBS 295) and the leverage ratio (LEV20). It uses caller-supplied eligible Tier 1 capital and leverage exposure. Under LEV40.1–40.2 and RBC40.4 Table 1, the Basel G-SIB leverage buffer is 50% of the applicable risk-based HLA rate: 0.50%, 0.75%, 1.00%, 1.25% or 1.75% for buckets 1–5. For a known non-G-SIB, use 0 or omit the bucket. The kernel returns INDETERMINATE for a supplied bucket that is not an integer number from 0 to 5. Results compare modeled thresholds only; they do not determine regulatory compliance, distribution restrictions under LEV40.3–40.5, or US, UK or EU requirements. Single-scenario calculation, not the Monte Carlo liquidity stress simulation.

- Page: https://ainumbers.co/chaingraph/art-364-compute-lcr-nsfr-leverage.html
- Markdown twin: https://ainumbers.co/chaingraph/art-364-compute-lcr-nsfr-leverage.md
- MCP tool: compute_lcr_nsfr_leverage (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- lcr (any, required): type not evidenced by kernel source
- leverage (any, required): type not evidenced by kernel source
- nsfr (any, required): type not evidenced by kernel source

## Outputs

- lcr (object, optional)
- leverage (object, optional)
- note (string, optional)
- nsfr (object, optional)
- regulatory_basis (string, optional)

## Sample

```json
{
  "lcr": {
    "hqla_positions": [
      {
        "level": "l1",
        "market_value_musd": 5000
      },
      {
        "level": "l2a",
        "market_value_musd": 2000
      },
      {
        "level": "l2b",
        "category": "corporate_debt",
        "market_value_musd": 500
      }
    ],
    "outflows": [
      {
        "label": "Retail stable deposits",
        "balance_musd": 8000,
        "rate_pct": 5
      },
      {
        "label": "Retail less-stable deposits",
        "balance_musd": 3000,
        "rate_pct": 10
      },
      {
        "label": "Wholesale deposits - financial institution",
        "balance_musd": 500,
        "rate_pct": 100
      },
      {
        "label": "Committed credit facilities - non-financial corporates",
        "balance_musd": 2000,
        "rate_pct": 10
      }
    ],
    "inflows": [
      {
        "label": "Retail customer inflows",
        "balance_musd": 1000,
        "rate_pct": 50
      },
      {
        "label": "Non-financial corporate inflows",
        "balance_musd": 800,
        "rate_pct": 50
      }
    ]
  },
  "nsfr": {
    "asf_items": [
      {
        "label": "Tier 1 + Tier 2 regulatory capital",
        "amount_musd": 8000,
        "factor_pct": 100
      },
      {
        "label": "Retail stable deposits <1yr",
        "amount_musd": 5000,
        "factor_pct": 95
      },
      {
        "label": "Retail less-stable <1yr",
        "amount_musd": 2000,
        "factor_pct": 90
      },
      {
        "label": "Funding from financial institutions <6m",
        "amount_musd": 3000,
        "factor_pct": 0
      }
    ],
    "rsf_items": [
      {
        "label": "Unencumbered Level 1 HQLA",
        "amount_musd": 5000,
        "factor_pct": 5
      },
      {
        "label": "Loans to retail/SME <1yr",
        "amount_musd": 4000,
        "factor_pct": 50
      },
      {
        "label": "Loans to non-financial corporate >=1yr, RW <=35%",
        "amount_musd": 3000,
        "factor_pct": 65
      },
      {
        "label": "All other assets residual",
        "amount_musd": 2000,
        "factor_pct": 100
      }
    ]
  },
  "leverage": {
    "cet1_musd": 5000,
    "at1_musd": 500,
    "gsib_bucket": 0,
    "onbs_exposure_musd": 60000,
    "derivative_exposure_musd": 3000,
    "sft_exposure_musd": 5000,
    "offbs_exposure_musd": 2000,
    "other_exposure_musd": 0
  }
}
```

## Verify

Run the sample policy_parameters through MCP tool `compute_lcr_nsfr_leverage` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
