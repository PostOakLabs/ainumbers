# Proven properties

Model provenance: model-written, text-only.

1. TwinCompute postcondition. Dafny: ensures o.raw_timing == rt && o.raw_ssi == rs && o.raw_matching == rm && o.raw_funding == rf
2. TwinCompute postcondition. Dafny: ensures o.scores == scores_in
3. TwinCompute postcondition. Dafny: ensures o.grades == grades_in
4. TwinCompute postcondition. Dafny: ensures o.overall == overall_in
5. TwinCompute postcondition. Dafny: ensures o.readiness_grade == readiness_in
6. TwinCompute postcondition. Dafny: ensures o.alloc_status == alloc_in
7. TwinCompute postcondition. Dafny: ensures o.t1_status == t1_in
8. TwinCompute postcondition. Dafny: ensures o.gaps == gaps_in
9. TwinCompute postcondition. Dafny: ensures o.primary == primary_in
10. TwinCompute postcondition. Dafny: ensures o.secondary == secondary_in
11. TwinCompute postcondition. Dafny: ensures (o.primary == R_ALLOC) == (tokT != DSameDay)
12. TwinCompute postcondition. Dafny: ensures o.grades.partial == letterFor(scores_in.partial)
13. TwinCompute postcondition. Dafny: ensures o.firm_type == firm_type_in && o.jurisdictions == jurisdictions_in

## Notes

Scope note: the twin driver calls TwinComputeRaw, which passes raw JSON type tags and decimal texts into Dafny so defaults and checks live in Dafny. Mutation scores TwinCompute and function bodies only. Static binding_deadline date, rule, and source constants are shaped in the driver. Twin note: 6 vectors (thin); measured max divergence 0.
