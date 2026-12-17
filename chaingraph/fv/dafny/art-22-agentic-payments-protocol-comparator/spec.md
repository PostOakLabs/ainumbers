# Proven properties

1. The model guarantees `o.compared == filterValid(requested_ids)`. Pins protocols_compared after the known-id filter (kernel lines 451 to 456).
2. The model guarantees `o.names == namesFor(o.compared)`. Pins protocol_names from the static protocol table (kernel line 498).
3. The model guarantees `o.scenario == scenario_in`. Pins the scenario echo (kernel line 458 and 502); the driver maps JSON null to the empty string.
4. The model guarantees `o.has_rec == knownScenario(scenario_in)`. Pins whether recommendation is emitted (kernel lines 474 to 484).
5. The model guarantees `o.note == NOTE`. Pins the static note (kernel line 503).
6. The model guarantees `o.pick == rec_pick`. Pins recommendation.primary_pick.
7. The model guarantees `o.pick_names == rec_names`. Pins recommendation.primary_names.
8. The model guarantees `o.also == rec_also`. Pins recommendation.also_consider.
9. The model guarantees `o.also_names == rec_also_names`. Pins recommendation.also_names.
10. The model guarantees `|o.compared| == |o.names|`. One name per selected protocol.
11. The model guarantees `!o.has_rec ==> o.pick == []`. No recommendation means no primary pick.
