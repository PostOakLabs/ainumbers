# TDMRep AI Training Reservation Builder

Builds W3C TDMRep AI-training rights reservation records from a reservation flag, optional location scope pattern, optional policy URL, and optional ISCC content reference. Outputs a tdmrep.json rule array, HTTP Content-Usage header equivalents, and HTML meta-tag equivalents per the W3C TDM Reservation Protocol and IETF AIPREF draft.

- Page: https://ainumbers.co/chaingraph/art-202-tdmrep-reservation-builder.html
- Markdown twin: https://ainumbers.co/chaingraph/art-202-tdmrep-reservation-builder.md
- MCP tool: build_tdm_reservation (endpoint https://mcp.ainumbers.co/mcp)

## Inputs

- reserved (any, optional)
- location (any, optional)
- policy_url (any, optional)
- iscc_ref (any, optional)

## Outputs

- aipref_spec (string, required)
- all_checks_pass (boolean, required)
- content_usage_header (string, required)
- iscc_ref (null,string, required)
- location (string, required)
- meta_tag_html (string, required)
- schema_checks (array, required)
- tdm_reservation (number, required)
- tdmrep_json (array, required)
- tdmrep_spec (string, required)

## Sample

```json
{}
```

## Verify

Run the sample policy_parameters through MCP tool `build_tdm_reservation` at https://mcp.ainumbers.co/mcp (or the page form) and check the returned receipt's execution hash against the ledger at https://ledger.ainumbers.co/. Use synthetic inputs only; never send real personal data.
