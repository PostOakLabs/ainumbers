// Target: art-411-ai-addendum-assembler
// Mechanical proof model; no human wrote the spec.
//
// Model of compute(pp)'s decision and variable-map layer over exact values:
// Key Terms are seq<char>, booleans are OptBool (null when absent), and the
// three checks are bool. NO float types anywhere. Inputs are POST-
// NORMALISATION: the twin driver applies _str(...).trim() and the None.
// defaults exactly as kernel.mjs:397-413 does.
// The vendored Standard Terms body is never modified; its SHA-256 is pinned
// as a constant. Clause ids: SPEC S1-S16.

const TEMPLATE_ID: seq<char> := "common-paper-ai-addendum-v1.0"
const SOURCE_URL: seq<char> := "https://commonpaper.com/standards/ai-addendum/1.0"
const LICENSE: seq<char> := "CC-BY-4.0"
const ATTRIBUTION: seq<char> := "Common Paper AI Addendum, Version 1.0, CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)"
const BODY_SHA256: seq<char> := "192a7dc6d7caea8dd49c519bca7d157c8618a66a8546fdff763d80019598ff16"
const ZERO_PII_NOTICE: seq<char> := "Party identity, signatures, and notice addresses are never filled by this tool and remain literal {{placeholder}} tokens for your own off-platform e-sign flow."
const DISCLAIMER: seq<char> := "Not legal advice. This tool assembles a fixed, vendored Standard Terms body with your Cover Page Key Terms; it does not draft, modify, or advise on the agreement. Consult a licensed attorney for your jurisdiction."

datatype OptBool = NoBool | SomeBool(b: bool)

function requiredOk(retentionWindow: seq<char>, outputOwnership: seq<char>, subprocessorAi: seq<char>, effectiveDate: seq<char>): bool
{
  |retentionWindow| > 0 && |outputOwnership| > 0 && |subprocessorAi| > 0 && |effectiveDate| > 0
}

function trainingOk(trainPresent: bool, trainValue: bool, trainingData: seq<char>, trainingPurposes: seq<char>): bool
{
  !(trainPresent && trainValue) || (|trainingData| > 0 && |trainingPurposes| > 0)
}

datatype Out = Out(
  templateId: seq<char>,
  sourceUrl: seq<char>,
  license: seq<char>,
  attribution: seq<char>,
  bodySha256: seq<char>,
  requiredOk: bool,
  booleansOk: bool,
  trainingOk: bool,
  allValid: bool,
  coverPresent: bool,
  assembledPresent: bool,
  contractTemplateId: seq<char>,
  contractBodySha256: seq<char>,
  contractAttribution: seq<char>,
  selectedClauseIds: seq<seq<char>>,
  zeroPiiNotice: seq<char>,
  disclaimer: seq<char>,
  trainEcho: OptBool,
  modelImprovementEcho: OptBool,
  trainingDataEcho: seq<char>,
  trainingPurposesEcho: seq<char>,
  trainingRestrictionsEcho: seq<char>,
  improvementRestrictionsEcho: seq<char>,
  retentionWindowEcho: seq<char>,
  outputOwnershipEcho: seq<char>,
  subprocessorAiEcho: seq<char>,
  effectiveDateEcho: seq<char>
)

lemma CheckConjunction(
  retentionWindow: seq<char>, outputOwnership: seq<char>,
  subprocessorAi: seq<char>, effectiveDate: seq<char>,
  trainPresent: bool, trainValue: bool,
  modelImprovementPresent: bool,
  trainingData: seq<char>, trainingPurposes: seq<char>
)
  ensures requiredOk(retentionWindow, outputOwnership, subprocessorAi, effectiveDate) &&
           trainPresent && modelImprovementPresent &&
           trainingOk(trainPresent, trainValue, trainingData, trainingPurposes)
  <==> (requiredOk(retentionWindow, outputOwnership, subprocessorAi, effectiveDate) &&
                 (trainPresent && modelImprovementPresent) &&
                 trainingOk(trainPresent, trainValue, trainingData, trainingPurposes))
{
}

method TwinCompute(
  trainPresent: bool, trainValue: bool,
  modelImprovementPresent: bool, modelImprovementValue: bool,
  trainingData: seq<char>, trainingPurposes: seq<char>,
  trainingRestrictions: seq<char>, improvementRestrictions: seq<char>,
  retentionWindow: seq<char>, outputOwnership: seq<char>,
  subprocessorAi: seq<char>, effectiveDate: seq<char>
) returns (o: Out)
  // SPEC S1
  ensures o.requiredOk == requiredOk(retentionWindow, outputOwnership, subprocessorAi, effectiveDate)
  // SPEC S2
  ensures o.booleansOk == (trainPresent && modelImprovementPresent)
  // SPEC S3
  ensures o.trainingOk == (!(trainPresent && trainValue) || (|trainingData| > 0 && |trainingPurposes| > 0))
  // SPEC S4
  ensures o.allValid == (o.requiredOk && o.booleansOk && o.trainingOk)
  // SPEC S5
  ensures o.coverPresent == o.allValid
  // SPEC S6
  ensures o.assembledPresent == o.coverPresent
  // SPEC S7
  ensures o.templateId == TEMPLATE_ID
  // SPEC S8
  ensures o.sourceUrl == SOURCE_URL
  // SPEC S9
  ensures o.license == LICENSE
  // SPEC S10
  ensures o.attribution == ATTRIBUTION
  // SPEC S11
  ensures o.bodySha256 == BODY_SHA256
  // SPEC S12
  ensures o.contractTemplateId == TEMPLATE_ID && o.contractBodySha256 == BODY_SHA256 &&
    o.contractAttribution == ATTRIBUTION
  // SPEC S13
  ensures o.selectedClauseIds == []
  // SPEC S14
  ensures o.zeroPiiNotice == ZERO_PII_NOTICE
  // SPEC S15
  ensures o.disclaimer == DISCLAIMER
  // SPEC S16
  ensures o.trainEcho == (if trainPresent then SomeBool(trainValue) else NoBool) &&
    o.trainingDataEcho == trainingData && o.trainingPurposesEcho == trainingPurposes &&
    o.trainingRestrictionsEcho == trainingRestrictions &&
    o.improvementRestrictionsEcho == improvementRestrictions &&
    o.modelImprovementEcho == (if modelImprovementPresent then SomeBool(modelImprovementValue) else NoBool) &&
    o.retentionWindowEcho == retentionWindow && o.outputOwnershipEcho == outputOwnership &&
    o.subprocessorAiEcho == subprocessorAi && o.effectiveDateEcho == effectiveDate
{
  var req: bool := requiredOk(retentionWindow, outputOwnership, subprocessorAi, effectiveDate);
  var bok: bool := trainPresent && modelImprovementPresent;
  var tok: bool := !(trainPresent && trainValue) || (|trainingData| > 0 && |trainingPurposes| > 0);
  var good: bool := req && bok && tok;
  var tea: OptBool := if trainPresent then SomeBool(trainValue) else NoBool;
  var mia: OptBool := if modelImprovementPresent then SomeBool(modelImprovementValue) else NoBool;
  CheckConjunction(retentionWindow, outputOwnership, subprocessorAi, effectiveDate,
                   trainPresent, trainValue, modelImprovementPresent, trainingData, trainingPurposes);
  o := Out(TEMPLATE_ID, SOURCE_URL, LICENSE, ATTRIBUTION, BODY_SHA256, req, bok, tok, good,
           good, good, TEMPLATE_ID, BODY_SHA256, ATTRIBUTION, [], ZERO_PII_NOTICE, DISCLAIMER,
           tea, mia, trainingData, trainingPurposes, trainingRestrictions, improvementRestrictions,
           retentionWindow, outputOwnership, subprocessorAi, effectiveDate);
}

method AssertSpec(
  trainPresent: bool, trainValue: bool,
  modelImprovementPresent: bool, modelImprovementValue: bool,
  trainingData: seq<char>, trainingPurposes: seq<char>,
  trainingRestrictions: seq<char>, improvementRestrictions: seq<char>,
  retentionWindow: seq<char>, outputOwnership: seq<char>,
  subprocessorAi: seq<char>, effectiveDate: seq<char>
)
{
  var o := TwinCompute(trainPresent, trainValue, modelImprovementPresent, modelImprovementValue,
             trainingData, trainingPurposes, trainingRestrictions, improvementRestrictions,
             retentionWindow, outputOwnership, subprocessorAi, effectiveDate);
  assert o.requiredOk == requiredOk(retentionWindow, outputOwnership, subprocessorAi, effectiveDate);
  assert o.booleansOk == (trainPresent && modelImprovementPresent);
  assert o.trainingOk == (!(trainPresent && trainValue) || (|trainingData| > 0 && |trainingPurposes| > 0));
  assert o.allValid == (o.requiredOk && o.booleansOk && o.trainingOk);
  assert o.coverPresent == o.allValid;
  assert o.assembledPresent == o.coverPresent;
  assert o.templateId == TEMPLATE_ID;
  assert o.sourceUrl == SOURCE_URL;
  assert o.license == LICENSE;
  assert o.attribution == ATTRIBUTION;
  assert o.bodySha256 == BODY_SHA256;
  assert o.contractTemplateId == TEMPLATE_ID && o.contractBodySha256 == BODY_SHA256 &&
    o.contractAttribution == ATTRIBUTION;
  assert o.selectedClauseIds == [];
  assert o.zeroPiiNotice == ZERO_PII_NOTICE;
  assert o.disclaimer == DISCLAIMER;
  assert o.trainEcho == (if trainPresent then SomeBool(trainValue) else NoBool) &&
    o.trainingDataEcho == trainingData && o.trainingPurposesEcho == trainingPurposes &&
    o.trainingRestrictionsEcho == trainingRestrictions &&
    o.improvementRestrictionsEcho == improvementRestrictions &&
    o.modelImprovementEcho == (if modelImprovementPresent then SomeBool(modelImprovementValue) else NoBool) &&
    o.retentionWindowEcho == retentionWindow && o.outputOwnershipEcho == outputOwnership &&
    o.subprocessorAiEcho == subprocessorAi && o.effectiveDateEcho == effectiveDate;
  CheckConjunction(retentionWindow, outputOwnership, subprocessorAi, effectiveDate,
                   trainPresent, trainValue, modelImprovementPresent, trainingData, trainingPurposes);
}
