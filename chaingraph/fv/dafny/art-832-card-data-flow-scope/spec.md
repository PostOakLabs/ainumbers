# Proven properties

Partial proof.

It checks no system or network, sees no card data, does not assess segmentation and makes no payment. It is not a PCI DSS assessment.

Most of its properties state that an output equals a rule written in the same model.

This tool sorts declared system components into scope groups.

No property fixes which components appear in the component lists; only the rules below about them are proved.

When a capture list holds a nested list where a component name belongs, the detail text can differ from the tool's.

The properties state that an output equals a rule written in the same model.

1. A run is either a worksheet or a refusal, and it is refused exactly when the input fails the stated input checks.
2. A refusal carries only the INPUT_REFUSED warning and empty component lists.
3. segmentation_adequacy_evaluated is always false.
4. Every component with a capture leak is listed among those that store, process or transmit.
5. Every component with conflicting declarations is listed among those that store, process or transmit.
6. Every token-only component with a declared path is listed as unrestricted connectivity or security impacting.
7. The warnings report each kind of capture leak, declared card number storage, conflicting inputs and token-only paths exactly when there is at least one.
