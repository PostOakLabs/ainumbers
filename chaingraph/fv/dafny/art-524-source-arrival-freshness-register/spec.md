# Proven properties

Partial proof.

Most of its properties state that an output equals a rule written in the same model.

The tool can mark a source stale when its age exactly equals the freshness threshold, because it subtracts with ordinary computer arithmetic: with reference_as_of 0.4, observed_as_of 0.1 and a threshold of 0.3 it reports review_required, while the exact figures give auto_pass. Check times that sit on the threshold.

The driver turns each time and threshold into an exact number the way the tool does; this is done outside the model.

This is technical documentation. The register reads the declared source list and arrival times; it does not contact any source.

The properties state that an output equals a rule written in the same model.

1. source_count is the number of expected_sources entries.
2. sources has one row per expected source in order. A source id is trimmed; a missing time or threshold stays empty, and a null one counts as zero.
3. An arrival matches a source with the same trimmed id, the last match wins, and an empty id matches nothing.
4. A source is missing when no arrival matches or arrived is false, and unknown_freshness when it arrived without a readable observed_as_of.
5. Otherwise it is late when observed_as_of is after expected_as_of, stale when reference_as_of minus observed_as_of is above the threshold, late_and_stale when both, and current when neither.
6. missing_sources, unknown_freshness_sources and late_or_stale_sources list those source ids in row order.
7. execution_state is did_not_run with no expected sources, ran_stale when none is missing and some freshness is unknown, and ran otherwise.
8. decision is reject when a source is missing, otherwise null when freshness is unknown, otherwise review_required when a source is late or stale, otherwise auto_pass; it is null with no expected sources.
9. reason says the expected source list was not declared when expected_sources is empty, and is null otherwise.
