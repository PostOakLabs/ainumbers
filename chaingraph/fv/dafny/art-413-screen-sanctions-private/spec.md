# Proven properties

1. The model guarantees `o.screened == false`. Pins compute(pp).output_payload.screened; the committed-input echo never asserts a real screening verdict.
2. The model guarantees `o.hit_count == 0`. Pins compute(pp).output_payload.hit_count; the witness-dependent count is not recomputable from policy_parameters.
3. The model guarantees `o.clean == NoBool`. Pins compute(pp).output_payload.clean, which is null on the echo path.
4. The model guarantees `o.total_checked == 0`. Pins compute(pp).output_payload.coverage.total_checked.
5. The model guarantees `o.list_version == list_version_in`. Pins compute(pp).output_payload.list_version (driver applies p.list_version ?? DEFAULT_LIST_VERSION).
