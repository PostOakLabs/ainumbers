# Proven properties

1. The model guarantees `o.mversion == "1.0"`.
2. The model guarantees `o.purpose == purposeIn`.
3. The model guarantees `o.sort == sortKey`.
4. The model guarantees `o.ecount == |entries|`.
5. The model guarantees `o.hastotal == (|entries| > 0 && AllHaveBytes(entries, 0))`.
6. The model guarantees `o.hastotal ==> o.total == SumBytes(entries, 0)`.
7. The model guarantees `!o.hastotal ==> o.total == 0`.
8. The model guarantees `o.c0 == hexOk && o.c1 == namesOk && o.c2 == digestsOk && o.c3 == pathOk`.
9. The model guarantees `o.allpass == (o.c0 && o.c1 && o.c2 && o.c3)`.
10. The model guarantees `o.entries == entries`.
11. The model guarantees `o.mhash == manifestHash`.
