# Proven properties

1. The model guarantees `o.population_tie_out_holds == (populationSize == sampleFramePopulationSize)`.
2. The model guarantees `o.sampled_item_count == itemCount`.
3. The model guarantees `o.missing_disposition_count == missingSupplied(ok0, d0, ok1, d1, itemCount) + (if sampleFrameSize > itemCount then sampleFrameSize - itemCount else 0)`.
4. The model guarantees `o.disposition_coverage_pct == coveragePct(withCount(ok0, d0, ok1, d1, itemCount), sampleFrameSize)`.
5. The model guarantees `o.rationale_presence_pct == rationalePct(ratOkCount(ok0, d0, rp0, ok1, d1, rp1, itemCount), reqCount(ok0, d0, ok1, d1, itemCount))`.
6. The model guarantees `o.items == itemsOf(ok0, d0, rp0, ok1, d1, rp1, itemCount)`.
7. The model guarantees `o.execution_state == "ran"`.
8. The model guarantees `o.gate_policy == gatePolicy(o.population_tie_out_holds, samplingFrameDiscrepancyFlag, o.missing_disposition_count == 0, reqCount(ok0, d0, ok1, d1, itemCount) == ratOkCount(ok0, d0, rp0, ok1, d1, rp1, itemCount), closeDatePassed)`.
9. The model guarantees `o.reason == gateReason(o.population_tie_out_holds, samplingFrameDiscrepancyFlag, o.missing_disposition_count == 0, reqCount(ok0, d0, ok1, d1, itemCount) == ratOkCount(ok0, d0, rp0, ok1, d1, rp1, itemCount), closeDatePassed)`.
10. The model guarantees `(o.gate_policy == "auto_pass") == (o.population_tie_out_holds && !samplingFrameDiscrepancyFlag && o.missing_disposition_count == 0 && reqCount(ok0, d0, ok1, d1, itemCount) == ratOkCount(ok0, d0, rp0, ok1, d1, rp1, itemCount))`.
11. The model guarantees `(o.gate_policy == "escalate") ==> closeDatePassed`.
12. The model guarantees `(o.gate_policy == "hold") == (!o.population_tie_out_holds || samplingFrameDiscrepancyFlag)`.
13. The model guarantees `o.lookback_id == (if |lookbackId| == 0 then NoStr else Str(lookbackId))`.
14. The model guarantees `o.lookback_close_date == (if |closeDate| == 0 then NoStr else Str(closeDate))`.
15. The model guarantees `o.as_of == (if |asOf| == 0 then NoStr else Str(asOf))`.
16. The model guarantees `o.population_size == populationSize && o.sample_frame_population_size == sampleFramePopulationSize && o.sample_frame_size == sampleFrameSize`.
17. The model guarantees `o.sampling_frame_discrepancy_flag == samplingFrameDiscrepancyFlag`.

## Notes

Model note: one ensures was added on the function repeatChar so that an existing lemma is well formed; no earlier clause changed.
