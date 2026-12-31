# Proven properties

Model provenance: model-written, text-only.

1. Pins dual_layer_ok iff both C2PA metadata and watermark are present.
2. Pins layers_present and missing_layer from the two presence flags.
3. Pins watermark_method echo and method_recognized classification against the recognized watermarking methods list.

## Notes

Scope note: The twin driver maps c2pa_metadata_present, watermark_present, and optional watermark_method string into RawPP and calls TwinComputeFull once. Mutation scores TwinCompute and function bodies only. Twin note: 3 vectors; measured max divergence 0.
