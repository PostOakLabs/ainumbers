# Proven properties

Two different sets of producer inputs can sometimes get the same digest, so compare the inputs themselves too. The tool sorts whole-number member names by number, which RFC 8785 does not.

The proof does not check the hash function itself: it holds for any function put in its place.

The properties state that an output equals a rule written in the same model.

1. The six text members of the subject (tool id, tool version, entry, manifest digest, content type and content digest): each is its input text with surrounding white space removed, or null.
2. The inputs digest and its source: derived from the supplied producer inputs when they are given, otherwise the declared digest or null, with the source derived, declared or absent. The subject hash and member count are taken over the subject built from these members.
3. Whether the producer is pinned, whether the binding is complete, every finding with its code, field, detail and order, the four rationale lines and both fixed notes.
