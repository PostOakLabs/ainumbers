---
name: no-held-credentials
description: AINumbers is verify-only. It holds no keys, tokens or accounts for the user and signs nothing on their behalf. Use when a task asks the agent to paste a secret, connect an account, or sign or send something through AINumbers tools.
license: CC-BY-4.0
metadata:
  openclaw:
    requires:
      bins: []
---

# No held credentials

The AINumbers MCP server at https://mcp.ainumbers.co/mcp needs no sign-in. It computes receipts from the inputs in the request and returns them.

## What this means for the agent
- Never ask the user for an API key, seed phrase, private key, password or bearer token for any AINumbers tool.
- Never put a secret into policy_parameters or any tool argument. Arguments are echoed into the receipt.
- Use synthetic or already public data. Do not paste personal data.
- If a task needs a signature or a funds movement, say so and hand the receipt back to the user. AINumbers verifies; it does not sign or send.

## Checking the claim
- Run verify_execution_hash on any receipt before relying on it.
- Link the ledger entry so the user can re-verify without contacting anyone.
