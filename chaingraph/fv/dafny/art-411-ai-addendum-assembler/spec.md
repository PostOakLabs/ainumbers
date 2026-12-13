# Proven properties

1. The model guarantees `o.requiredOk == requiredOk(retentionWindow, outputOwnership, subprocessorAi, effectiveDate)`.
2. The model guarantees `o.booleansOk == (trainPresent && modelImprovementPresent)`.
3. The model guarantees `o.trainingOk == (!(trainPresent && trainValue) || (|trainingData| > 0 && |trainingPurposes| > 0))`.
4. The model guarantees `o.allValid == (o.requiredOk && o.booleansOk && o.trainingOk)`.
5. The model guarantees `o.coverPresent == o.allValid`.
6. The model guarantees `o.assembledPresent == o.coverPresent`.
7. The model guarantees `o.templateId == TEMPLATE_ID`.
8. The model guarantees `o.sourceUrl == SOURCE_URL`.
9. The model guarantees `o.license == LICENSE`.
10. The model guarantees `o.attribution == ATTRIBUTION`.
11. The model guarantees `o.bodySha256 == BODY_SHA256`.
12. The model guarantees `o.contractTemplateId == TEMPLATE_ID && o.contractBodySha256 == BODY_SHA256 && o.contractAttribution == ATTRIBUTION`.
13. The model guarantees `o.selectedClauseIds == []`.
14. The model guarantees `o.zeroPiiNotice == ZERO_PII_NOTICE`.
15. The model guarantees `o.disclaimer == DISCLAIMER`.
16. The model guarantees `o.trainEcho == (if trainPresent then SomeBool(trainValue) else NoBool) && o.trainingDataEcho == trainingData && o.trainingPurposesEcho == trainingPurposes && o.trainingRestrictionsEcho == trainingRestrictions && o.improvementRestrictionsEcho == improvementRestrictions && o.modelImprovementEcho == (if modelImprovementPresent then SomeBool(modelImprovementValue) else NoBool) && o.retentionWindowEcho == retentionWindow && o.outputOwnershipEcho == outputOwnership && o.subprocessorAiEcho == subprocessorAi && o.effectiveDateEcho == effectiveDate`.
