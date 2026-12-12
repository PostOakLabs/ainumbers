# Proven properties

1. The model guarantees `o.independence_asserted == (declaration == Str(NONE_DECL))`. Pins independence_asserted: true only for a declared "none", never for "disclosed".
2. The model guarantees `o.relationship_declaration == (if declaration == Str(NONE_DECL) || declaration == Str(DISCLOSED_DECL) then declaration else NoStr)`. Pins relationship_declaration, null when not one of the two declared values.
3. The model guarantees `o.disclosure_note == (if declaration == Str(DISCLOSED_DECL) then disclosure_note_in else NoStr)`. Pins disclosure_note gating on a disclosed relationship.
4. The model guarantees `o.trigger_tool_id == (if validTool(tool_raw) then tool_raw else NoStr)`. Pins trigger_ref.tool_id against the three citable trigger tool_ids.
5. The model guarantees `o.trigger_execution_hash == trigger_execution_hash`. Pins trigger_ref.execution_hash echo, null when absent.
6. The model guarantees `o.calc_agent_id == calc_agent_id`. Pins calc_agent_id echo, null when absent.
7. The model guarantees `o.parties == partiesOut(parties_in)`. Pins each party_role, effective party_id, label and scheme echo.
8. The model guarantees `o.commitment_count == countCommitments(parties_in)`. Pins how many parties use a well-formed sha256-salted@1 commitment.
9. The model guarantees `o.rejected_count == totalRejects(calc_agent_id != NoStr, declaration == Str(NONE_DECL) || declaration == Str(DISCLOSED_DECL), trigger_execution_hash != NoStr, validTool(tool_raw), parties_in)`. Pins the number of rejected_inputs entries.
10. The model guarantees `o.commitment_count <= |parties_in|`. At most one private commitment per declared party.
