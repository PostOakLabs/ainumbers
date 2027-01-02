# Proven properties

Partial proof.

Most of its properties state that an output equals a rule written in the same model.

The driver turns each field into text with surrounding spaces removed, and reads an attributes value that is not a list as empty; this is done outside the model.

This is technical documentation, not legal or regulatory advice. The lineage is supplied and asserted by the caller; nothing is checked against any source system.

The properties state that an output equals a rule written in the same model.

1. model_id and as_of_date are returned as supplied to the model, or null when empty.
2. structural_error reports, in this order, a missing model_id, a missing as_of_date, an empty attribute list, or the first attribute that lacks a field_name, and is null otherwise.
3. run_ref is kept only when there is no structural error and it has an execution_hash.
4. attributes holds the attributes before the first one that lacks a field_name, with transformation_applied set to as-is when empty.
5. attribute_count is the number of attributes returned, and unmapped_attribute_count the number of those with no source_system.
6. Every returned attribute has a field_name and a transformation_applied value.
7. not_proven holds four fixed entries, and fence and regulatory_framework are fixed texts.
