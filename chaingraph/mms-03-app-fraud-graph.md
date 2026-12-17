# APP Fraud Graph Simulator

Monte Carlo BFS simulation of Authorised Push Payment (APP) fraud propagation across a payment-account graph. UK PSR reimbursement framing. Zero-egress.

- Page: https://ainumbers.co/chaingraph/mms-03-app-fraud-graph.html
- Markdown twin: https://ainumbers.co/chaingraph/mms-03-app-fraud-graph.md
- MCP tool: simulate_app_fraud_graph (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- detection_rate (any, required): type not evidenced by kernel source
- n_paths (any, required): type not evidenced by kernel source
- psr_threshold (any, required): type not evidenced by kernel source
- seed (any, required): type not evidenced by kernel source
- topology (any, optional): type not evidenced by kernel source

## Outputs

- fraud_verdict (string, required)
- error (string, optional)
- mean_loss_at_risk (number, optional)
- loss_p95 (number, optional)
- psr_threshold_breach_probability (number, optional)
- mean_detection_hop (number, optional)
- node_reach_probabilities (object, optional)
- n_paths (number, optional)
- compliance_flags (array, required)
- input_guards (array, optional)

## Sample

```json
{}
```

## Verify

Run the sample policy_parameters through MCP tool `simulate_app_fraud_graph` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
