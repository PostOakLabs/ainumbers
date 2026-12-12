---
name: receipt-labelling
description: How to label an AINumbers receipt. An execution_hash proves that fixed inputs produced a fixed output under a named kernel; it does not prove the inputs were true, the policy was right, or anyone approved the result. Use when quoting, summarising or relaying a receipt.
license: CC-BY-4.0
metadata:
  openclaw:
    requires:
      bins: []
---

# Receipt labelling

An AINumbers receipt carries an execution_hash. Quote it with the label below so a reader knows what it covers.

## What the hash proves
- The same policy_parameters and the same output_payload hash to the same value on any machine.
- The result came from the named kernel and version, so anyone can recompute it and compare.
- The artifact was not edited after the hash was taken. Any changed byte changes the hash.

## What the hash leaves open
- Whether the input figures were true. The kernel computes on what it was given.
- Whether the policy parameters suit the reader's situation or the governing rule.
- Whether a person reviewed, approved or signed the result.
- Any statement about when the run happened, unless a separate time anchor is attached.

## How to word it
- Say "recomputed receipt" after you have run verify_execution_hash and it matched.
- Say "unverified receipt" when you only copied the hash from somewhere.
- Give the hash, the tool name and the ledger link together, so the reader can re-check offline.
- Keep the verdict and the receipt label in separate sentences. The label describes the run; the verdict describes the numbers.
