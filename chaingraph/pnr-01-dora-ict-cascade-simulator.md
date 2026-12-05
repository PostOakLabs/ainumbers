# DORA ICT Cascade Simulator

Monte Carlo cascade simulation of ICT incident propagation across a financial-institution dependency graph under DORA (EU) 2022/2554. 500 stochastic BFS paths; models failure propagation, recovery, and concentration risk.

- Page: https://ainumbers.co/chaingraph/pnr-01-dora-ict-cascade-simulator.html
- Markdown twin: https://ainumbers.co/chaingraph/pnr-01-dora-ict-cascade-simulator.md
- MCP tool: simulate_ict_cascade (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- topology (string, optional)
- failure_node (string, optional)
- cascade_threshold (number, optional)
- mttr_profile (string, optional)
- n_paths (integer, optional)
- seed (number, optional)
- failure_node_2 (any, optional)

## Outputs

- clients_affected (number, optional)
- critical_path_node (string, optional)
- dora_reporting_probability (number, optional)
- error (string, optional)
- errors (array, required)
- median_nodes_affected (number, optional)
- n_paths (number, optional)
- node_cascade_probabilities (object, optional)
- p25_breach_h (number,null, optional)
- p50_breach_h (number,null, optional)
- p5_breach_h (number,null, optional)
- p75_breach_h (number,null, optional)
- p95_breach_h (number,null, optional)
- topology_id (string, optional)
- txn_affected (number, optional)
- unrecovered_count (number, optional)
- verdict (string, required)

## Sample

```json
{
  "topology": "bank_core",
  "failure_node": "nosuch_node",
  "n_paths": 50,
  "seed": 42
}
```

## Verify

Run the sample policy_parameters through MCP tool `simulate_ict_cascade` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
