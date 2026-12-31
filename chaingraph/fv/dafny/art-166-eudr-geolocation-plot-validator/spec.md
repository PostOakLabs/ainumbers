# Proven properties

Model provenance: model-written, text-only.

1. The model guarantees `o.valid == OutValid(micro, areaFinite, area, geoType, flat, ring, closed)`.
2. The model guarantees `o.geo_type == OutGeoType(micro, geoType)`.
3. The model guarantees `o.area_ha == area`.
4. The model guarantees `o.size_rule_met == OutSize(micro, areaFinite, area, geoType)`.
5. The model guarantees `o.coordinates_valid == OutCoord(micro, geoType, flat, ring)`.
6. The model guarantees `o.polygon_closed == OutClosed(micro, geoType, ring, closed)`.
7. The model guarantees `o.micro_operator_exemption == micro`.
8. The model guarantees `o.issues == OutIssues(micro, areaFinite, area, geoType, flat, ring, closed)`.
9. The model guarantees `o.compliance_flags == CfOut(micro, o.valid)`.

## Notes

Scope note: the twin driver calls TwinComputeRaw, which converts JSON into JVal and delegates all coercions, thresholds, ring extraction, and closure checks to Dafny, then calls TwinCompute. The mutation scorer scores TwinCompute and function bodies only, so the raw layer is covered by verification and the twin replay, not by mutation. Twin note: 4 vectors match the kernel on the current main bytes. Mutation note: 13 of 13 scored mutants killed (rate 1).
