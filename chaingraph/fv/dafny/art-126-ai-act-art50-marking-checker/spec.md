# Proven properties

Partial proof.

It covers only inputs where the digitalSourceType of the first c2pa.created action is not a list or an object.

Most of its properties state that an output equals a rule written in the same model.

The driver reads an actions value that is not a list as empty, an action name that is not text as empty, and each yes/no field as yes only when it is exactly true; this is done outside the model.

This is technical documentation, not legal advice. The check reads declared fields only; it does not inspect any content or marking.

The properties state that an output equals a rule written in the same model.

1. source_type is the digitalSourceType of the first c2pa.created action, or null when there is no such action or it has no value.
2. source_type_recognized is true exactly when source_type is one of the three recognised AI source type names, written short or as the full IPTC address.
3. ai_marking_present is true exactly when the source type is recognised and machine_readable_marking_present is true.
4. deepfake_disclosure_ok is true unless is_deepfake is true and deepfake_disclosure_present is not.
5. art50_conformant is true exactly when ai_marking_present and deepfake_disclosure_ok are both true.
6. gaps lists, in order, the unrecognised source type, the missing machine-readable marking and the missing deepfake disclosure codes that apply.
