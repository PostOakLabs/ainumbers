# Proven properties

1. The model guarantees `o.member_count == |exposures|`. Pins member_count.
2. The model guarantees `o.scenario_count == |bpss|`. Pins scenario_count.
3. The model guarantees `o.per_scenario == cover2All(exposures, bpss)`. Pins each scenario's cover2_requirement_minor_units from trunc(exposure*bps/10000), top two summed.
4. The model guarantees `o.worst_index == firstMaxIndex(o.per_scenario, 0, -1)`. Pins the first worst scenario, matching the kernel's strict greater-than scan.
5. The model guarantees `0 <= o.worst_index < |o.per_scenario|`.
6. The model guarantees `o.worst_req == (if |o.per_scenario| == 0 then 0 else o.per_scenario[o.worst_index])`. On the admitted nonempty scenario set, the model fixes `worst_case_cover2_requirement_minor_units` to the requirement at the selected worst scenario.
7. The model guarantees `o.fund_adequate == (fund >= o.worst_req)`. For admitted inputs, the model fixes `fund_adequate` to whether the fund covers the worst scenario requirement.
8. The model guarantees `o.shortfall == (if o.fund_adequate then 0 else o.worst_req - fund)`. Pins shortfall_minor_units.
