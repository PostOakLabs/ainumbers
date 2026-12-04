# Proven properties

1. The model guarantees `o.modified_premium == premium`.
2. The model guarantees `o.gate == gate`.
3. The model guarantees `o.errors == errs`.
4. The model guarantees `o.mod == m`. Pins the mod echo; finite value or null.
5. The model guarantees `o.subject_premium == s`. Pins the subject_premium echo; finite value or null.
6. The model guarantees `o.regulatory_basis == REG_BASIS`. Pins the pinned NCCI basis text.
7. The model guarantees `o.note == NOTE`. Pins the pinned scope and out-of-scope text.
