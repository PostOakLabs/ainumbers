# Proven properties

Complete means only that the tool found its limited set of fields. It is not a confirmation of FSMA 204 compliance.

The properties state that an output equals a rule written in the same model.

1. The list of missing key data elements for the given event type.
2. The event type is valid exactly when it has required elements and none is missing.
3. The event type and food-list flag are echoed.

The conversion step reads a missing input object, or a missing `kdes`, as empty. A missing input object was not compared with the tool. A missing `kdes` was compared with the tool.
