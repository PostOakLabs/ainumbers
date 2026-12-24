# Proven properties

Identical means only that the hashes, versions, accountability records and verdicts match. Other changes in the bundles are not reported.

The properties state that an output equals or satisfies a rule written in the same model.

1. The input class of each bundle and whether the two differ; the changed-section count is the number of sections with a difference (hash, version or accountability difference rows, or two different verdict values), and the bundles are identical exactly when it is 0.
2. The hash and version sections: the entry count on each side, when each section is absent or changed, and the hash and version difference rows, in order, by rules written in the model.
3. The human accountability section: the shape, subject hash, approval count and threshold count on each side, when the section is changed or absent, and the accountability difference rows, in order, by a rule written in the model.
4. The two verdict values, when the verdict is absent, unchanged or regressed, and that each changed section or regressed verdict raises the changed-section count to at least 1.
