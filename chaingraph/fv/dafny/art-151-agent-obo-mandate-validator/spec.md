# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.has_subject == has_subject`.
2. The model guarantees `o.has_intent == has_intent`.
3. The model guarantees `o.has_scope == has_scope`.
4. The model guarantees `o.not_expired == (if exp_finite && now_finite then now_unix <= valid_until_unix else !exp_null)`.
5. The model guarantees `o.verdict == (if has_subject && has_intent && has_scope && o.not_expired then "ACCEPT" else "REFUSE")`.
6. The model guarantees `o.gaps == (if has_subject then [] else ["SUBJECT"]) + (if has_intent then [] else ["INTENT"]) + (if has_scope then [] else ["SCOPE"]) + (if o.not_expired then [] else ["EXPIRED_OR_NO_VALIDITY"])`.
7. The model guarantees `o.flags == ["AGENT_OBO_MANDATE_ASSESSED"] + (if o.verdict == "ACCEPT" then ["OBO_MANDATE_VALID"] else ["OBO_MANDATE_REFUSED"])`.
8. The model guarantees `(o.verdict == "ACCEPT") == (o.gaps == [])`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which decides subject, intent and scope presence and the expiry test from raw text and tagged numeric values, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Known divergence outside the vectors: the model parses expiry and clock values as decimal text, booleans, null and undefined, while the kernel uses JavaScript number conversion, which also accepts other notations such as hexadecimal text; for such a value the two can disagree. In a generated run this class produced mismatches and, with that class removed, 0 mismatches over 3000 inputs. The claim below covers only the replayed vectors. Mutation note: 17 of 19 scored mutants killed; two survivors weaken a clause that restates the verdict-and-gaps equivalence and a bound on the marker search function. Twin note: only 3 vectors. A supplementary deep comparison that ignores key order was run over every compared path, against both the recorded output and the kernel on the current main bytes, and found 0 mismatches over 3 vectors.
