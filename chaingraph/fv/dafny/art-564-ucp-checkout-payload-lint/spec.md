# Proven properties

1. The model guarantees `o.errorCount == errorsOf(topMissing, versionAbsent, statusInvalid, currencyInvalid, linksNotArray, idInvalid, lineItemsNotArray, lineItemErrors, totalsNotArray, totalErrors)`.
2. The model guarantees `o.warningCount == warningsOf(versionUnknown(version), lineItemsEmpty, lineItemWarnings, totalWarnings)`.
3. The model guarantees `o.findingCount == o.errorCount + o.warningCount`.
4. The model guarantees `o.verdict == verdictOf(version, versionKnown, o.errorCount)`.
5. The model guarantees `(o.verdict == "CONFORMANT") == (|version| > 0 && versionKnown && o.errorCount == 0)`.
6. The model guarantees `(o.verdict == "UNKNOWN_VERSION") == (|version| == 0 || !versionKnown)`.
7. The model guarantees `(o.verdict == "NONCONFORMANT") == (|version| > 0 && versionKnown && o.errorCount > 0)`.
8. The model guarantees `o.versionDeclared == (if |version| == 0 then NoStr else Str(version))`.
9. The model guarantees `o.pinnedTag == PINNED_TAG`.
10. The model guarantees `o.pinnedSource == PINNED_SOURCE`.
11. The model guarantees `o.note == NOTE`.
12. The model guarantees `o.findingCount >= o.errorCount && o.findingCount >= o.warningCount`.
13. The model guarantees `0 <= o.errorCount && 0 <= o.warningCount`.
14. The model guarantees `(|version| == 0) ==> o.errorCount >= 1`.
15. The model guarantees `(|version| > 0 && !versionKnown) ==> o.warningCount >= 1`.

## Notes

Model note: four ensures continuation lines were re-indented to clear indentation warnings, with no change of meaning. The driver classifies JSON value kinds only.
