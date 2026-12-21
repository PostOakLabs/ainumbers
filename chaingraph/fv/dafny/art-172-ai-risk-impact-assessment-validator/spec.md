# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.fields_checked == 7`.
2. The model guarantees `o.fields_passed == PassCount(ChecksOf(c1, c2, c3, c4, c5, c6, c7), 0)`.
3. The model guarantees `o.completeness_score == (((PassCount(ChecksOf(c1, c2, c3, c4, c5, c6, c7), 0) as real) * 100.0 / 7.0 + 0.5).Floor)`.
4. The model guarantees `o.complete == (PassCount(ChecksOf(c1, c2, c3, c4, c5, c6, c7), 0) == 7)`.
5. The model guarantees `o.gaps == GapSeq(ChecksOf(c1, c2, c3, c4, c5, c6, c7), 0)`.
6. The model guarantees `o.flags == [Assessed] + (if o.complete then [CompleteFlag] else [IncompleteFlag])`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which decides each of the seven checks from wrapped raw values (string, list or boolean present or absent) and then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Known divergence outside the vectors: the model treats a string as non-empty when it holds any character above the space character, while the kernel trims the string first and trim also removes non-ASCII whitespace such as the no-break space; a string made only of such characters is a gap in the kernel and passes in the model. In a generated run this class produced mismatches and, with that class removed, 0 mismatches over 3000 inputs. The claim below covers only the replayed vectors. Twin note: only 3 vectors. A supplementary deep comparison that ignores key order was run over every compared path, against both the recorded output and the kernel on the current main bytes, and found 0 mismatches over 3 vectors.
