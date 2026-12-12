# Proven properties

1. The model guarantees `(o.determination == "FAIL") == (anyFailChars(chars) || highWeightFail(dataW, dataA, 0) || highWeightFail(artW, artA, 0))`.
2. The model guarantees `(o.determination == "WARN") == ((o.determination != "FAIL") && (scoreOf(dataW, dataA) < 0.85 || scoreOf(artW, artA) < 0.85))`.
3. The model guarantees `(o.determination == "PASS") == ((o.determination != "FAIL") && 0.85 <= scoreOf(dataW, dataA) && 0.85 <= scoreOf(artW, artA))`.
4. The model guarantees `o.dataPct == pctW(dataW, dataA)`.
5. The model guarantees `o.artPct == pctW(artW, artA)`.
6. The model guarantees `0 <= o.dataPct <= 100 && 0 <= o.artPct <= 100`.
7. The model guarantees `(forall k: int :: 0 <= k < |dataA| ==> dataA[k] == 1) ==> o.dataPct == 100`.
8. The model guarantees `(forall k: int :: 0 <= k < |artA| ==> artA[k] == 1) ==> o.artPct == 100`.
9. The model guarantees `(forall k: int :: 0 <= k < |dataA| ==> dataA[k] != 1) ==> o.dataPct == 0`.
10. The model guarantees `(forall k: int :: 0 <= k < |artA| ==> artA[k] != 1) ==> o.artPct == 0`.
11. The model guarantees `|o.biasResults| == |chars|`.
12. The model guarantees `o.biasResults == allBres(chars)`.
13. The model guarantees `forall i: int :: 0 <= i < |chars| ==> bresSpec(chars[i])`.
14. The model guarantees `o.failCount == failCountChars(chars) + missing(dataW, dataA, 0) + missing(artW, artA, 0)`.
15. The model guarantees `o.deadline == DEADLINE`.
16. The model guarantees `o.framework == FRAMEWORK`.
17. The model guarantees `o.deadline == "2027-12-02"`.

## Notes

Provenance note: the base model came from a smaller-model lane, and ensures and assert lines were then added. The twin covers one vector only, so the float-twin evidence is thin. The failing-dimensions list is rebuilt in the driver from the model fail flags, and the deadline note is a constant string.
