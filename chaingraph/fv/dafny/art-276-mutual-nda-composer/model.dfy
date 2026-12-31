// Mutual NDA composer twin.
//
// Input: a policy-parameter object carrying the cover-page key terms -- purpose,
// effective date, the MNDA term mode with its optional year count, the
// confidentiality term mode with its optional year count, governing law,
// jurisdiction and modifications. A non-string reads as empty; a blank
// modifications value defaults to "None."; a missing year count is "no count".
// The kernel trims each text value and accepts any numeric year count that is
// above zero; a year count that is not a number fails the check that needs it.
//
// Output: the assembled output_payload -- fixed template metadata, five
// validation checks in a fixed order, the cover page, the full document (the
// cover page, a separator and the vendored standard-terms body) or null when
// any check fails, the contract API description with its variable map, and the
// two fixed notices. Every decision, default and branch is in this file.
//
// A year count is either not a number, or a number carrying its exact value as
// a real and the text JavaScript prints for it; the model does the "above 0"
// test and puts the supplied text into the cover page. The vendored standard-
// terms body is held as paragraph constants and joined back into one string;
// the cover page is a join of fixed chunks and trimmed values.
//
// TwinCompute is the scored contract method: its postconditions are the
// behavioural facts about the five checks, the null/assembled split, the
// check order and the API variable map. TwinComputeFull is the single-call
// entry point. AssertSpec consumes TwinCompute and re-checks the contract.
// The witness lemmas state concrete facts about the trim, the missing-field
// count and the year-text helper.

datatype OptStr = NoStr | Str(s: seq<char>)

datatype OptInt = NoInt | Int(n: int)

// A year count: either the input was not a number, or it is a number carrying
// its exact value and the text JavaScript prints for it.
datatype Year = NoYear | YearVal(value: real, text: seq<char>)

datatype Check = Check(name: seq<char>, pass: bool, detail: seq<char>)

datatype VarMap = VarMap(
  purpose: seq<char>,
  effectiveDate: seq<char>,
  mndaTermMode: seq<char>,
  mndaTermYears: Year,
  confidentialityTermMode: seq<char>,
  confidentialityTermYears: Year,
  governingLaw: seq<char>,
  jurisdiction: seq<char>,
  modifications: seq<char>
)

datatype ContractApi = ContractApi(
  templateId: seq<char>,
  bodySha256: seq<char>,
  variableMap: VarMap,
  selectedClauseIds: seq<seq<char>>,
  attribution: seq<char>
)

datatype Out = Out(
  templateId: seq<char>,
  sourceUrl: seq<char>,
  license: seq<char>,
  attribution: seq<char>,
  bodySha256: seq<char>,
  checks: seq<Check>,
  cover: OptStr,
  assembled: OptStr,
  api: ContractApi,
  zeroPiiNotice: seq<char>,
  disclaimer: seq<char>
)

datatype Pp = Pp(
  purpose: OptStr,
  effectiveDate: OptStr,
  mndaTermMode: OptStr,
  confidentialityTermMode: OptStr,
  governingLaw: OptStr,
  jurisdiction: OptStr,
  modifications: OptStr,
  mndaYears: Year,
  confidentialityYears: Year
)

const TEMPLATE_ID: seq<char> := "common-paper-mnda-v1.0"
const SOURCE_URL: seq<char> := "https://commonpaper.com/standards/mutual-nda/1.0"
const LICENSE: seq<char> := "CC-BY-4.0"
const ATTRIBUTION: seq<char> := "Common Paper Mutual Non-Disclosure Agreement, Version 1.0, CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)"
const BODY_SHA256: seq<char> := "51accb97035821280371ff3088871e3866927ef0ce60e64ed5244883f11b6cfe"
const ZERO_PII: seq<char> := "Party identity, signatures, and notice addresses are never filled by this tool and remain literal {{placeholder}} tokens for your own off-platform e-sign flow."
const DISCLAIMER: seq<char> := "Not legal advice. This tool assembles a fixed, vendored Standard Terms body with your Cover Page Key Terms; it does not draft, modify, or advise on the agreement. Consult a licensed attorney for your jurisdiction."
const SEP: seq<char> := "\n\n---\n\n"
const NEWLINE: seq<char> := "\n"
const PARAGRAPH_GAP: seq<char> := "\n\n"
const ALL_PRESENT: seq<char> := "All required Key Terms present"
const NOT_PROVIDED: seq<char> := "[not provided]"
const NONE_MODS: seq<char> := "None."
const N_PLACEHOLDER: seq<char> := "[N]"
const MINUS: seq<char> := "-"
const BODY_PART0: seq<char> := "# Standard Terms"
const BODY_PART1: seq<char> := "1. **Introduction**. This Mutual Non-Disclosure Agreement (which incorporates these Standard Terms and the Cover Page (defined below)) (“**MNDA**”) allows each party (“**Disclosing Party**”) to disclose or make available information in connection with the <span class=\"coverpage_link\">Purpose</span> which (1) the Disclosing Party identifies to the receiving party (“**Receiving Party**”) as “confidential”, “proprietary”, or the like or (2) should be reasonably understood as confidential or proprietary due to its nature and the circumstances of its disclosure (“**Confidential Information**”). Each party’s Confidential Information also includes the existence and status of the parties’ discussions and information on the Cover Page. Confidential Information includes technical or business information, product designs or roadmaps, requirements, pricing, security and compliance documentation, technology, inventions and know-how. To use this MNDA, the parties must complete and sign a cover page incorporating these Standard Terms (“**Cover Page**”). Each party is identified on the Cover Page and capitalized terms have the meanings given herein or on the Cover Page."
const BODY_PART2: seq<char> := "2. **Use and Protection of Confidential Information**. The Receiving Party shall: (a) use Confidential Information solely for the <span class=\"coverpage_link\">Purpose</span>; (b) not disclose Confidential Information to third parties without the Disclosing Party’s prior written approval, except that the Receiving Party may disclose Confidential Information to its employees, agents, advisors, contractors and other representatives having a reasonable need to know for the <span class=\"coverpage_link\">Purpose</span>, provided these representatives are bound by confidentiality obligations no less protective of the Disclosing Party than the applicable terms in this MNDA and the Receiving Party remains responsible for their compliance with this MNDA; and (c) protect Confidential Information using at least the same protections the Receiving Party uses for its own similar information but no less than a reasonable standard of care."
const BODY_PART3: seq<char> := "3. **Exceptions**. The Receiving Party’s obligations in this MNDA do not apply to information that it can demonstrate: (a) is or becomes publicly available through no fault of the Receiving Party; (b) it rightfully knew or possessed prior to receipt from the Disclosing Party without confidentiality restrictions; (c) it rightfully obtained from a third party without confidentiality restrictions; or (d) it independently developed without using or referencing the Confidential Information."
const BODY_PART4: seq<char> := "4. **Disclosures Required by Law**. The Receiving Party may disclose Confidential Information to the extent required by law, regulation or regulatory authority, subpoena or court order, provided (to the extent legally permitted) it provides the Disclosing Party reasonable advance notice of the required disclosure and reasonably cooperates, at the Disclosing Party’s expense, with the Disclosing Party’s efforts to obtain confidential treatment for the Confidential Information."
const BODY_PART5: seq<char> := "5. **Term and Termination**. This MNDA commences on the <span class=\"coverpage_link\">Effective Date</span> and expires at the end of the <span class=\"coverpage_link\">MNDA Term</span>. Either party may terminate this MNDA for any or no reason upon written notice to the other party. The Receiving Party’s obligations relating to Confidential Information will survive for the <span class=\"coverpage_link\">Term of Confidentiality</span>, despite any expiration or termination of this MNDA."
const BODY_PART6: seq<char> := "6. **Return or Destruction of Confidential Information**. Upon expiration or termination of this MNDA or upon the Disclosing Party’s earlier request, the Receiving Party will: (a) cease using Confidential Information; (b) promptly after the Disclosing Party’s written request, destroy all Confidential Information in the Receiving Party’s possession or control or return it to the Disclosing Party; and (c) if requested by the Disclosing Party, confirm its compliance with these obligations in writing. As an exception to subsection (b), the Receiving Party may retain Confidential Information in accordance with its standard backup or record retention policies or as required by law, but the terms of this MNDA will continue to apply to the retained Confidential Information."
const BODY_PART7: seq<char> := "7. **Proprietary Rights**. The Disclosing Party retains all of its intellectual property and other rights in its Confidential Information and its disclosure to the Receiving Party grants no license under such rights."
const BODY_PART8: seq<char> := "8. **Disclaimer**. ALL CONFIDENTIAL INFORMATION IS PROVIDED “AS IS”, WITH ALL FAULTS, AND WITHOUT WARRANTIES, INCLUDING THE IMPLIED WARRANTIES OF TITLE, MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE."
const BODY_PART9: seq<char> := "9. **Governing Law and Jurisdiction**. This MNDA and all matters relating hereto are governed by, and construed in accordance with, the laws of the State of <span class=\"coverpage_link\">Governing Law</span>, without regard to the conflict of laws provisions of such <span class=\"coverpage_link\">Governing Law</span>. Any legal suit, action, or proceeding relating to this MNDA must be instituted in the federal or state courts located in <span class=\"coverpage_link\">Jurisdiction</span>. Each party irrevocably submits to the exclusive jurisdiction of such <span class=\"coverpage_link\">Jurisdiction</span> in any such suit, action, or proceeding."
const BODY_PART10: seq<char> := "10. **Equitable Relief**. A breach of this MNDA may cause irreparable harm for which monetary damages are an insufficient remedy. Upon a breach of this MNDA, the Disclosing Party is entitled to seek appropriate equitable relief, including an injunction, in addition to its other remedies."
const BODY_PART11: seq<char> := "11. **General**. Neither party has an obligation under this MNDA to disclose Confidential Information to the other or proceed with any proposed transaction. Neither party may assign this MNDA without the prior written consent of the other party, except that either party may assign this MNDA in connection with a merger, reorganization, acquisition or other transfer of all or substantially all its assets or voting securities. Any assignment in violation of this Section is null and void. This MNDA will bind and inure to the benefit of each party’s permitted successors and assigns. Waivers must be signed by the waiving party’s authorized representative and cannot be implied from conduct. If any provision of this MNDA is held unenforceable, it will be limited to the minimum extent necessary so the rest of this MNDA remains in effect. This MNDA (including the Cover Page) constitutes the entire agreement of the parties with respect to its subject matter, and supersedes all prior and contemporaneous understandings, agreements, representations, and warranties, whether written or oral, regarding such subject matter. This MNDA may only be amended, modified, waived, or supplemented by an agreement in writing signed by both parties. Notices, requests and approvals under this MNDA must be sent in writing to the email or postal addresses on the Cover Page and are deemed delivered on receipt. This MNDA may be executed in counterparts, including electronic copies, each of which is deemed an original and which together form the same agreement."
const BODY_PART12: seq<char> := "Common Paper Mutual Non-Disclosure Agreement [Version 1.0](https://commonpaper.com/standards/mutual-nda/1.0/) free to use under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)."
const BODY_PARTS: seq<seq<char>> := [BODY_PART0, BODY_PART1, BODY_PART2, BODY_PART3, BODY_PART4, BODY_PART5, BODY_PART6, BODY_PART7, BODY_PART8, BODY_PART9, BODY_PART10, BODY_PART11, BODY_PART12]

// JS String.prototype.trim whitespace: the spec's WhiteSpace and
// LineTerminator characters, including the non-ASCII space separators.
function IsWs(c: char): bool {
  if c == '\t' || c == '\n' || c == '\r' || c == '' || c == '' || c == ' ' then true
  else if c == ' ' || c == ' ' then true
  else if c >= ' ' && c <= ' ' then true
  else if c == ' ' || c == ' ' || c == ' ' || c == ' ' || c == '　' || c == '﻿' then true
  else false
}

function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if IsWs(s[0]) then TrimLeft(s[1..])
  else s
}

function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if IsWs(s[|s|-1]) then TrimRight(s[0..|s|-1])
  else s
}

function Trim(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if IsWs(s[0]) then Trim(s[1..])
  else if IsWs(s[|s|-1]) then Trim(s[0..|s|-1])
  else s
}

function MatchStr(o: OptStr): seq<char> {
  match o
  case NoStr => ""
  case Str(s) => s
}

function Purpose(p: Pp): seq<char> { Trim(MatchStr(p.purpose)) }

function EffectiveDate(p: Pp): seq<char> { Trim(MatchStr(p.effectiveDate)) }

function MndaMode(p: Pp): seq<char> { Trim(MatchStr(p.mndaTermMode)) }

function ConfMode(p: Pp): seq<char> { Trim(MatchStr(p.confidentialityTermMode)) }

function GoverningLaw(p: Pp): seq<char> { Trim(MatchStr(p.governingLaw)) }

function Jurisdiction(p: Pp): seq<char> { Trim(MatchStr(p.jurisdiction)) }

function Modifications(p: Pp): seq<char> {
  var m := Trim(MatchStr(p.modifications));
  if m == "" then NONE_MODS else m
}

function MissingNames(p: Pp): seq<seq<char>>
{
  (if Purpose(p) == "" then ["purpose"] else []) +
  (if EffectiveDate(p) == "" then ["effective_date"] else []) +
  (if MndaMode(p) == "" then ["mnda_term_mode"] else []) +
  (if ConfMode(p) == "" then ["confidentiality_term_mode"] else []) +
  (if GoverningLaw(p) == "" then ["governing_law"] else []) +
  (if Jurisdiction(p) == "" then ["jurisdiction"] else [])
}

function MissingCount(p: Pp): int { |MissingNames(p)| }

// Recomputation of the same count from booleans, used by the
// contract to state that the list length and the boolean tally agree.
function AltMissingCount(p: Pp): int
{
  (if Purpose(p) == "" then 1 else 0) + (if EffectiveDate(p) == "" then 1 else 0) +
  (if MndaMode(p) == "" then 1 else 0) + (if ConfMode(p) == "" then 1 else 0) +
  (if GoverningLaw(p) == "" then 1 else 0) + (if Jurisdiction(p) == "" then 1 else 0)
}

function ModeValid(p: Pp): bool {
  MndaMode(p) == "expires_after_period" || MndaMode(p) == "continues_until_terminated"
}

function ConfValid(p: Pp): bool {
  ConfMode(p) == "fixed_period" || ConfMode(p) == "perpetuity"
}

function TermYearsOk(p: Pp): bool {
  if MndaMode(p) != "expires_after_period" then true
  else match p.mndaYears
    case NoYear => false
    case YearVal(v, _) => v > 0.0
}

function ConfYearsOk(p: Pp): bool {
  if ConfMode(p) != "fixed_period" then true
  else match p.confidentialityYears
    case NoYear => false
    case YearVal(v, _) => v > 0.0
}

function AllValid(p: Pp): bool {
  MissingCount(p) == 0 && ModeValid(p) && ConfValid(p) && TermYearsOk(p) && ConfYearsOk(p)
}

function JoinStr(xs: seq<seq<char>>, sep: seq<char>): seq<char>
  decreases |xs|
{
  if |xs| == 0 then ""
  else if |xs| == 1 then xs[0]
  else xs[0] + sep + JoinStr(xs[1..], sep)
}

function BodyMd(): seq<char> {
  JoinStr(BODY_PARTS, PARAGRAPH_GAP)
}

function DigitChar(d: int): char
{
  if d == 0 then '0' else if d == 1 then '1' else if d == 2 then '2'
  else if d == 3 then '3' else if d == 4 then '4' else if d == 5 then '5'
  else if d == 6 then '6' else if d == 7 then '7' else if d == 8 then '8'
  else '9'
}

function Digits(n: int): seq<char>
  requires n >= 0
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else Digits(n / 10) + [DigitChar(n % 10)]
}

function IntToStr(n: int): seq<char>
{
  if n < 0 then MINUS + Digits(-n) else Digits(n)
}

function YearsText(o: Year): seq<char> {
  match o
  case NoYear => N_PLACEHOLDER
  case YearVal(_, t) => t
}

function MndaTermLine(p: Pp): seq<char> {
  if MndaMode(p) == "expires_after_period"
  then "Expires " + YearsText(p.mndaYears) + " year(s) from Effective Date."
  else "Continues until terminated in accordance with the terms of the MNDA."
}

function ConfTermLine(p: Pp): seq<char> {
  if ConfMode(p) == "fixed_period"
  then YearsText(p.confidentialityYears) + " year(s) from Effective Date, but in the case of trade secrets until Confidential Information is no longer considered a trade secret under applicable laws."
  else "In perpetuity."
}

function OrDefault(s: seq<char>, d: seq<char>): seq<char> { if s == "" then d else s }

function RequiredDetail(p: Pp): seq<char> {
  if MissingCount(p) == 0 then ALL_PRESENT
  else "Missing required Key Terms: " + JoinStr(MissingNames(p), ", ")
}

function ModeDetail(p: Pp): seq<char> {
  if ModeValid(p) then MndaMode(p) else "invalid mnda_term_mode: " + MndaMode(p)
}

function ConfModeDetail(p: Pp): seq<char> {
  if ConfValid(p) then ConfMode(p) else "invalid confidentiality_term_mode: " + ConfMode(p)
}

function TermYearsDetail(p: Pp): seq<char> {
  if TermYearsOk(p) then "ok"
  else "mnda_term_years required and > 0 when mnda_term_mode is expires_after_period"
}

function ConfYearsDetail(p: Pp): seq<char> {
  if ConfYearsOk(p) then "ok"
  else "confidentiality_term_years required and > 0 when confidentiality_term_mode is fixed_period"
}

function CheckSeq(p: Pp): seq<Check>
{
  [
    Check("required_fields_present", MissingCount(p) == 0, RequiredDetail(p)),
    Check("mnda_term_mode_valid", ModeValid(p), ModeDetail(p)),
    Check("confidentiality_term_mode_valid", ConfValid(p), ConfModeDetail(p)),
    Check("mnda_term_years_present_if_needed", TermYearsOk(p), TermYearsDetail(p)),
    Check("confidentiality_term_years_present_if_needed", ConfYearsOk(p), ConfYearsDetail(p))
  ]
}

function CoverPage(p: Pp): seq<char>
{
  JoinStr([
    "# Mutual Non-Disclosure Agreement",
    "",
    "This Mutual Non-Disclosure Agreement (the \"MNDA\") consists of: (1) this Cover Page and (2) the Common Paper Mutual NDA Standard Terms Version 1.0 identical to those posted at " + SOURCE_URL + ". Any modifications of the Standard Terms should be made on this Cover Page, which will control over conflicts with the Standard Terms.",
    "",
    "### Purpose",
    OrDefault(Purpose(p), NOT_PROVIDED),
    "",
    "### Effective Date",
    OrDefault(EffectiveDate(p), NOT_PROVIDED),
    "",
    "### MNDA Term",
    MndaTermLine(p),
    "",
    "### Term of Confidentiality",
    ConfTermLine(p),
    "",
    "### Governing Law & Jurisdiction",
    "Governing Law: " + OrDefault(GoverningLaw(p), NOT_PROVIDED),
    "Jurisdiction: " + OrDefault(Jurisdiction(p), NOT_PROVIDED),
    "",
    "### MNDA Modifications",
    Modifications(p),
    "",
    "By signing this Cover Page, each party agrees to enter into this MNDA as of the Effective Date.",
    "",
    "| | PARTY 1 | PARTY 2 |",
    "|---|---|---|",
    "| Signature | {{party_a_signature}} | {{party_b_signature}} |",
    "| Print Name | {{party_a_print_name}} | {{party_b_print_name}} |",
    "| Title | {{party_a_title}} | {{party_b_title}} |",
    "| Company | {{party_a_legal_name}} | {{party_b_legal_name}} |",
    "| Notice Address | {{party_a_notice_address}} | {{party_b_notice_address}} |",
    "| Date | {{party_a_signed_date}} | {{party_b_signed_date}} |",
    "",
    "Common Paper Mutual Non-Disclosure Agreement (Version 1.0) free to use under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)."
  ], NEWLINE)
}

function VarMapOf(p: Pp): VarMap {
  VarMap(Purpose(p), EffectiveDate(p), MndaMode(p), p.mndaYears, ConfMode(p),
         p.confidentialityYears, GoverningLaw(p), Jurisdiction(p), Modifications(p))
}

function ApiOf(p: Pp): ContractApi {
  ContractApi(TEMPLATE_ID, BODY_SHA256, VarMapOf(p), [], ATTRIBUTION)
}





method TwinCompute(pp: Pp) returns (o: Out)

  ensures o.templateId == TEMPLATE_ID
  ensures o.sourceUrl == SOURCE_URL
  ensures o.license == LICENSE
  ensures o.attribution == ATTRIBUTION
  ensures o.bodySha256 == BODY_SHA256
  ensures o.zeroPiiNotice == ZERO_PII
  ensures o.disclaimer == DISCLAIMER
  ensures |o.checks| == 5
  ensures o.checks[0].name == "required_fields_present" && o.checks[0].detail == (if Trim(MatchStr(pp.purpose)) != "" && Trim(MatchStr(pp.effectiveDate)) != "" && Trim(MatchStr(pp.mndaTermMode)) != "" && Trim(MatchStr(pp.confidentialityTermMode)) != "" && Trim(MatchStr(pp.governingLaw)) != "" && Trim(MatchStr(pp.jurisdiction)) != "" then "All required Key Terms present" else "Missing required Key Terms: " + JoinStr(MissingNames(pp), ", "))
  ensures o.checks[1].name == "mnda_term_mode_valid" && o.checks[1].detail == (if Trim(MatchStr(pp.mndaTermMode)) == "expires_after_period" || Trim(MatchStr(pp.mndaTermMode)) == "continues_until_terminated" then Trim(MatchStr(pp.mndaTermMode)) else "invalid mnda_term_mode: " + Trim(MatchStr(pp.mndaTermMode)))
  ensures o.checks[2].name == "confidentiality_term_mode_valid" && o.checks[2].detail == (if Trim(MatchStr(pp.confidentialityTermMode)) == "fixed_period" || Trim(MatchStr(pp.confidentialityTermMode)) == "perpetuity" then Trim(MatchStr(pp.confidentialityTermMode)) else "invalid confidentiality_term_mode: " + Trim(MatchStr(pp.confidentialityTermMode)))
  ensures o.checks[3].name == "mnda_term_years_present_if_needed" && o.checks[3].detail == (if Trim(MatchStr(pp.mndaTermMode)) != "expires_after_period" || (match pp.mndaYears case NoYear => false case YearVal(v, _) => v > 0.0) then "ok" else "mnda_term_years required and > 0 when mnda_term_mode is expires_after_period")
  ensures o.checks[4].name == "confidentiality_term_years_present_if_needed" && o.checks[4].detail == (if Trim(MatchStr(pp.confidentialityTermMode)) != "fixed_period" || (match pp.confidentialityYears case NoYear => false case YearVal(v, _) => v > 0.0) then "ok" else "confidentiality_term_years required and > 0 when confidentiality_term_mode is fixed_period")
  ensures o.checks[0].pass == (Trim(MatchStr(pp.purpose)) != "" && Trim(MatchStr(pp.effectiveDate)) != "" && Trim(MatchStr(pp.mndaTermMode)) != "" && Trim(MatchStr(pp.confidentialityTermMode)) != "" && Trim(MatchStr(pp.governingLaw)) != "" && Trim(MatchStr(pp.jurisdiction)) != "")
  ensures o.checks[1].pass == (Trim(MatchStr(pp.mndaTermMode)) == "expires_after_period" || Trim(MatchStr(pp.mndaTermMode)) == "continues_until_terminated")
  ensures o.checks[2].pass == (Trim(MatchStr(pp.confidentialityTermMode)) == "fixed_period" || Trim(MatchStr(pp.confidentialityTermMode)) == "perpetuity")
  ensures o.checks[3].pass == (Trim(MatchStr(pp.mndaTermMode)) != "expires_after_period" || (match pp.mndaYears case NoYear => false case YearVal(v, _) => v > 0.0))
  ensures o.checks[4].pass == (Trim(MatchStr(pp.confidentialityTermMode)) != "fixed_period" || (match pp.confidentialityYears case NoYear => false case YearVal(v, _) => v > 0.0))
  ensures AllValid(pp) ==> o.cover == Str(JoinStr(["# Mutual Non-Disclosure Agreement", "", "This Mutual Non-Disclosure Agreement (the \"MNDA\") consists of: (1) this Cover Page and (2) the Common Paper Mutual NDA Standard Terms Version 1.0 identical to those posted at " + SOURCE_URL + ". Any modifications of the Standard Terms should be made on this Cover Page, which will control over conflicts with the Standard Terms.", "", "### Purpose", (if Trim(MatchStr(pp.purpose)) == "" then NOT_PROVIDED else Trim(MatchStr(pp.purpose))), "", "### Effective Date", (if Trim(MatchStr(pp.effectiveDate)) == "" then NOT_PROVIDED else Trim(MatchStr(pp.effectiveDate))), "", "### MNDA Term", (if Trim(MatchStr(pp.mndaTermMode)) == "expires_after_period" then "Expires " + (match pp.mndaYears case NoYear => "[N]" case YearVal(_, t) => t) + " year(s) from Effective Date." else "Continues until terminated in accordance with the terms of the MNDA."), "", "### Term of Confidentiality", (if Trim(MatchStr(pp.confidentialityTermMode)) == "fixed_period" then (match pp.confidentialityYears case NoYear => "[N]" case YearVal(_, t) => t) + " year(s) from Effective Date, but in the case of trade secrets until Confidential Information is no longer considered a trade secret under applicable laws." else "In perpetuity."), "", "### Governing Law & Jurisdiction", "Governing Law: " + (if Trim(MatchStr(pp.governingLaw)) == "" then NOT_PROVIDED else Trim(MatchStr(pp.governingLaw))), "Jurisdiction: " + (if Trim(MatchStr(pp.jurisdiction)) == "" then NOT_PROVIDED else Trim(MatchStr(pp.jurisdiction))), "", "### MNDA Modifications", (if Trim(MatchStr(pp.modifications)) == "" then NONE_MODS else Trim(MatchStr(pp.modifications))), "", "By signing this Cover Page, each party agrees to enter into this MNDA as of the Effective Date.", "", "| | PARTY 1 | PARTY 2 |", "|---|---|---|", "| Signature | {{party_a_signature}} | {{party_b_signature}} |", "| Print Name | {{party_a_print_name}} | {{party_b_print_name}} |", "| Title | {{party_a_title}} | {{party_b_title}} |", "| Company | {{party_a_legal_name}} | {{party_b_legal_name}} |", "| Notice Address | {{party_a_notice_address}} | {{party_b_notice_address}} |", "| Date | {{party_a_signed_date}} | {{party_b_signed_date}} |", "", "Common Paper Mutual Non-Disclosure Agreement (Version 1.0) free to use under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)."], NEWLINE))
  ensures !AllValid(pp) ==> o.cover == NoStr
  ensures AllValid(pp) ==> o.assembled == Str(JoinStr(["# Mutual Non-Disclosure Agreement", "", "This Mutual Non-Disclosure Agreement (the \"MNDA\") consists of: (1) this Cover Page and (2) the Common Paper Mutual NDA Standard Terms Version 1.0 identical to those posted at " + SOURCE_URL + ". Any modifications of the Standard Terms should be made on this Cover Page, which will control over conflicts with the Standard Terms.", "", "### Purpose", (if Trim(MatchStr(pp.purpose)) == "" then NOT_PROVIDED else Trim(MatchStr(pp.purpose))), "", "### Effective Date", (if Trim(MatchStr(pp.effectiveDate)) == "" then NOT_PROVIDED else Trim(MatchStr(pp.effectiveDate))), "", "### MNDA Term", (if Trim(MatchStr(pp.mndaTermMode)) == "expires_after_period" then "Expires " + (match pp.mndaYears case NoYear => "[N]" case YearVal(_, t) => t) + " year(s) from Effective Date." else "Continues until terminated in accordance with the terms of the MNDA."), "", "### Term of Confidentiality", (if Trim(MatchStr(pp.confidentialityTermMode)) == "fixed_period" then (match pp.confidentialityYears case NoYear => "[N]" case YearVal(_, t) => t) + " year(s) from Effective Date, but in the case of trade secrets until Confidential Information is no longer considered a trade secret under applicable laws." else "In perpetuity."), "", "### Governing Law & Jurisdiction", "Governing Law: " + (if Trim(MatchStr(pp.governingLaw)) == "" then NOT_PROVIDED else Trim(MatchStr(pp.governingLaw))), "Jurisdiction: " + (if Trim(MatchStr(pp.jurisdiction)) == "" then NOT_PROVIDED else Trim(MatchStr(pp.jurisdiction))), "", "### MNDA Modifications", (if Trim(MatchStr(pp.modifications)) == "" then NONE_MODS else Trim(MatchStr(pp.modifications))), "", "By signing this Cover Page, each party agrees to enter into this MNDA as of the Effective Date.", "", "| | PARTY 1 | PARTY 2 |", "|---|---|---|", "| Signature | {{party_a_signature}} | {{party_b_signature}} |", "| Print Name | {{party_a_print_name}} | {{party_b_print_name}} |", "| Title | {{party_a_title}} | {{party_b_title}} |", "| Company | {{party_a_legal_name}} | {{party_b_legal_name}} |", "| Notice Address | {{party_a_notice_address}} | {{party_b_notice_address}} |", "| Date | {{party_a_signed_date}} | {{party_b_signed_date}} |", "", "Common Paper Mutual Non-Disclosure Agreement (Version 1.0) free to use under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)."], NEWLINE) + SEP + JoinStr([BODY_PART0, BODY_PART1, BODY_PART2, BODY_PART3, BODY_PART4, BODY_PART5, BODY_PART6, BODY_PART7, BODY_PART8, BODY_PART9, BODY_PART10, BODY_PART11, BODY_PART12], PARAGRAPH_GAP))
  ensures !AllValid(pp) ==> o.assembled == NoStr
  ensures o.api.templateId == TEMPLATE_ID
  ensures o.api.bodySha256 == BODY_SHA256
  ensures o.api.attribution == ATTRIBUTION
  ensures o.api.selectedClauseIds == []
  ensures o.api.variableMap.purpose == Trim(MatchStr(pp.purpose))
  ensures o.api.variableMap.effectiveDate == Trim(MatchStr(pp.effectiveDate))
  ensures o.api.variableMap.mndaTermMode == Trim(MatchStr(pp.mndaTermMode))
  ensures o.api.variableMap.mndaTermYears == pp.mndaYears
  ensures o.api.variableMap.confidentialityTermMode == Trim(MatchStr(pp.confidentialityTermMode))
  ensures o.api.variableMap.confidentialityTermYears == pp.confidentialityYears
  ensures o.api.variableMap.governingLaw == Trim(MatchStr(pp.governingLaw))
  ensures o.api.variableMap.jurisdiction == Trim(MatchStr(pp.jurisdiction))
  ensures o.api.variableMap.modifications == (if Trim(MatchStr(pp.modifications)) == "" then NONE_MODS else Trim(MatchStr(pp.modifications)))
{
  assert AltMissingCount(pp) == MissingCount(pp);
  var checks := CheckSeq(pp);
  assert |checks| == 5;
  assert checks[0].name == "required_fields_present";
  assert checks[1].name == "mnda_term_mode_valid";
  assert checks[2].name == "confidentiality_term_mode_valid";
  assert checks[3].name == "mnda_term_years_present_if_needed";
  assert checks[4].name == "confidentiality_term_years_present_if_needed";
  var cover := if AllValid(pp) then Str(CoverPage(pp)) else NoStr;
  var assembled := match cover
    case NoStr => NoStr
    case Str(c) => Str(c + SEP + BodyMd())
  ;
  o := Out(TEMPLATE_ID, SOURCE_URL, LICENSE, ATTRIBUTION, BODY_SHA256, checks, cover, assembled, ApiOf(pp), ZERO_PII, DISCLAIMER);
}

method TwinComputeFull(pp: Pp) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Pp)
{
  var o := TwinCompute(pp);
  assert o.templateId == TEMPLATE_ID;
  assert o.sourceUrl == SOURCE_URL;
  assert o.license == LICENSE;
  assert o.attribution == ATTRIBUTION;
  assert o.bodySha256 == BODY_SHA256;
  assert o.zeroPiiNotice == ZERO_PII;
  assert o.disclaimer == DISCLAIMER;
  assert |o.checks| == 5;
  assert o.checks[0].name == "required_fields_present" && o.checks[0].detail == (if Trim(MatchStr(pp.purpose)) != "" && Trim(MatchStr(pp.effectiveDate)) != "" && Trim(MatchStr(pp.mndaTermMode)) != "" && Trim(MatchStr(pp.confidentialityTermMode)) != "" && Trim(MatchStr(pp.governingLaw)) != "" && Trim(MatchStr(pp.jurisdiction)) != "" then "All required Key Terms present" else "Missing required Key Terms: " + JoinStr(MissingNames(pp), ", "));
  assert o.checks[1].name == "mnda_term_mode_valid" && o.checks[1].detail == (if Trim(MatchStr(pp.mndaTermMode)) == "expires_after_period" || Trim(MatchStr(pp.mndaTermMode)) == "continues_until_terminated" then Trim(MatchStr(pp.mndaTermMode)) else "invalid mnda_term_mode: " + Trim(MatchStr(pp.mndaTermMode)));
  assert o.checks[2].name == "confidentiality_term_mode_valid" && o.checks[2].detail == (if Trim(MatchStr(pp.confidentialityTermMode)) == "fixed_period" || Trim(MatchStr(pp.confidentialityTermMode)) == "perpetuity" then Trim(MatchStr(pp.confidentialityTermMode)) else "invalid confidentiality_term_mode: " + Trim(MatchStr(pp.confidentialityTermMode)));
  assert o.checks[3].name == "mnda_term_years_present_if_needed" && o.checks[3].detail == (if Trim(MatchStr(pp.mndaTermMode)) != "expires_after_period" || (match pp.mndaYears case NoYear => false case YearVal(v, _) => v > 0.0) then "ok" else "mnda_term_years required and > 0 when mnda_term_mode is expires_after_period");
  assert o.checks[4].name == "confidentiality_term_years_present_if_needed" && o.checks[4].detail == (if Trim(MatchStr(pp.confidentialityTermMode)) != "fixed_period" || (match pp.confidentialityYears case NoYear => false case YearVal(v, _) => v > 0.0) then "ok" else "confidentiality_term_years required and > 0 when confidentiality_term_mode is fixed_period");
  assert o.checks[0].pass == (Trim(MatchStr(pp.purpose)) != "" && Trim(MatchStr(pp.effectiveDate)) != "" && Trim(MatchStr(pp.mndaTermMode)) != "" && Trim(MatchStr(pp.confidentialityTermMode)) != "" && Trim(MatchStr(pp.governingLaw)) != "" && Trim(MatchStr(pp.jurisdiction)) != "");
  assert o.checks[1].pass == (Trim(MatchStr(pp.mndaTermMode)) == "expires_after_period" || Trim(MatchStr(pp.mndaTermMode)) == "continues_until_terminated");
  assert o.checks[2].pass == (Trim(MatchStr(pp.confidentialityTermMode)) == "fixed_period" || Trim(MatchStr(pp.confidentialityTermMode)) == "perpetuity");
  assert o.checks[3].pass == (Trim(MatchStr(pp.mndaTermMode)) != "expires_after_period" || (match pp.mndaYears case NoYear => false case YearVal(v, _) => v > 0.0));
  assert o.checks[4].pass == (Trim(MatchStr(pp.confidentialityTermMode)) != "fixed_period" || (match pp.confidentialityYears case NoYear => false case YearVal(v, _) => v > 0.0));
  assert AllValid(pp) ==> o.cover == Str(JoinStr(["# Mutual Non-Disclosure Agreement", "", "This Mutual Non-Disclosure Agreement (the \"MNDA\") consists of: (1) this Cover Page and (2) the Common Paper Mutual NDA Standard Terms Version 1.0 identical to those posted at " + SOURCE_URL + ". Any modifications of the Standard Terms should be made on this Cover Page, which will control over conflicts with the Standard Terms.", "", "### Purpose", (if Trim(MatchStr(pp.purpose)) == "" then NOT_PROVIDED else Trim(MatchStr(pp.purpose))), "", "### Effective Date", (if Trim(MatchStr(pp.effectiveDate)) == "" then NOT_PROVIDED else Trim(MatchStr(pp.effectiveDate))), "", "### MNDA Term", (if Trim(MatchStr(pp.mndaTermMode)) == "expires_after_period" then "Expires " + (match pp.mndaYears case NoYear => "[N]" case YearVal(_, t) => t) + " year(s) from Effective Date." else "Continues until terminated in accordance with the terms of the MNDA."), "", "### Term of Confidentiality", (if Trim(MatchStr(pp.confidentialityTermMode)) == "fixed_period" then (match pp.confidentialityYears case NoYear => "[N]" case YearVal(_, t) => t) + " year(s) from Effective Date, but in the case of trade secrets until Confidential Information is no longer considered a trade secret under applicable laws." else "In perpetuity."), "", "### Governing Law & Jurisdiction", "Governing Law: " + (if Trim(MatchStr(pp.governingLaw)) == "" then NOT_PROVIDED else Trim(MatchStr(pp.governingLaw))), "Jurisdiction: " + (if Trim(MatchStr(pp.jurisdiction)) == "" then NOT_PROVIDED else Trim(MatchStr(pp.jurisdiction))), "", "### MNDA Modifications", (if Trim(MatchStr(pp.modifications)) == "" then NONE_MODS else Trim(MatchStr(pp.modifications))), "", "By signing this Cover Page, each party agrees to enter into this MNDA as of the Effective Date.", "", "| | PARTY 1 | PARTY 2 |", "|---|---|---|", "| Signature | {{party_a_signature}} | {{party_b_signature}} |", "| Print Name | {{party_a_print_name}} | {{party_b_print_name}} |", "| Title | {{party_a_title}} | {{party_b_title}} |", "| Company | {{party_a_legal_name}} | {{party_b_legal_name}} |", "| Notice Address | {{party_a_notice_address}} | {{party_b_notice_address}} |", "| Date | {{party_a_signed_date}} | {{party_b_signed_date}} |", "", "Common Paper Mutual Non-Disclosure Agreement (Version 1.0) free to use under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)."], NEWLINE));
  assert !AllValid(pp) ==> o.cover == NoStr;
  assert AllValid(pp) ==> o.assembled == Str(JoinStr(["# Mutual Non-Disclosure Agreement", "", "This Mutual Non-Disclosure Agreement (the \"MNDA\") consists of: (1) this Cover Page and (2) the Common Paper Mutual NDA Standard Terms Version 1.0 identical to those posted at " + SOURCE_URL + ". Any modifications of the Standard Terms should be made on this Cover Page, which will control over conflicts with the Standard Terms.", "", "### Purpose", (if Trim(MatchStr(pp.purpose)) == "" then NOT_PROVIDED else Trim(MatchStr(pp.purpose))), "", "### Effective Date", (if Trim(MatchStr(pp.effectiveDate)) == "" then NOT_PROVIDED else Trim(MatchStr(pp.effectiveDate))), "", "### MNDA Term", (if Trim(MatchStr(pp.mndaTermMode)) == "expires_after_period" then "Expires " + (match pp.mndaYears case NoYear => "[N]" case YearVal(_, t) => t) + " year(s) from Effective Date." else "Continues until terminated in accordance with the terms of the MNDA."), "", "### Term of Confidentiality", (if Trim(MatchStr(pp.confidentialityTermMode)) == "fixed_period" then (match pp.confidentialityYears case NoYear => "[N]" case YearVal(_, t) => t) + " year(s) from Effective Date, but in the case of trade secrets until Confidential Information is no longer considered a trade secret under applicable laws." else "In perpetuity."), "", "### Governing Law & Jurisdiction", "Governing Law: " + (if Trim(MatchStr(pp.governingLaw)) == "" then NOT_PROVIDED else Trim(MatchStr(pp.governingLaw))), "Jurisdiction: " + (if Trim(MatchStr(pp.jurisdiction)) == "" then NOT_PROVIDED else Trim(MatchStr(pp.jurisdiction))), "", "### MNDA Modifications", (if Trim(MatchStr(pp.modifications)) == "" then NONE_MODS else Trim(MatchStr(pp.modifications))), "", "By signing this Cover Page, each party agrees to enter into this MNDA as of the Effective Date.", "", "| | PARTY 1 | PARTY 2 |", "|---|---|---|", "| Signature | {{party_a_signature}} | {{party_b_signature}} |", "| Print Name | {{party_a_print_name}} | {{party_b_print_name}} |", "| Title | {{party_a_title}} | {{party_b_title}} |", "| Company | {{party_a_legal_name}} | {{party_b_legal_name}} |", "| Notice Address | {{party_a_notice_address}} | {{party_b_notice_address}} |", "| Date | {{party_a_signed_date}} | {{party_b_signed_date}} |", "", "Common Paper Mutual Non-Disclosure Agreement (Version 1.0) free to use under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)."], NEWLINE) + SEP + JoinStr([BODY_PART0, BODY_PART1, BODY_PART2, BODY_PART3, BODY_PART4, BODY_PART5, BODY_PART6, BODY_PART7, BODY_PART8, BODY_PART9, BODY_PART10, BODY_PART11, BODY_PART12], PARAGRAPH_GAP));
  assert !AllValid(pp) ==> o.assembled == NoStr;
  assert o.api.templateId == TEMPLATE_ID;
  assert o.api.bodySha256 == BODY_SHA256;
  assert o.api.attribution == ATTRIBUTION;
  assert o.api.selectedClauseIds == [];
  assert o.api.variableMap.purpose == Trim(MatchStr(pp.purpose));
  assert o.api.variableMap.effectiveDate == Trim(MatchStr(pp.effectiveDate));
  assert o.api.variableMap.mndaTermMode == Trim(MatchStr(pp.mndaTermMode));
  assert o.api.variableMap.mndaTermYears == pp.mndaYears;
  assert o.api.variableMap.confidentialityTermMode == Trim(MatchStr(pp.confidentialityTermMode));
  assert o.api.variableMap.confidentialityTermYears == pp.confidentialityYears;
  assert o.api.variableMap.governingLaw == Trim(MatchStr(pp.governingLaw));
  assert o.api.variableMap.jurisdiction == Trim(MatchStr(pp.jurisdiction));
  assert o.api.variableMap.modifications == (if Trim(MatchStr(pp.modifications)) == "" then NONE_MODS else Trim(MatchStr(pp.modifications)));
}

// ---------------------------------------------------------------------------
// Witness lemmas: concrete, non-vacuous facts about the helpers.
// ---------------------------------------------------------------------------

lemma WitnessTrim()
  ensures Trim("") == ""
  ensures TrimLeft("  ab") == "ab"
  ensures TrimRight("ab  ") == "ab"
  ensures Trim("   ") == ""
  ensures Trim("a") == "a"
{
  assert Trim("") == "";
  assert TrimLeft("  ab") == "ab";
  assert TrimRight("ab  ") == "ab";
  assert Trim("   ") == "";
  assert Trim("a") == "a";
}

lemma WitnessMissingCounts()
  ensures MissingCount(Pp(Str("a"), Str("b"), Str("c"), Str("d"), Str("e"), Str("f"), NoStr, NoYear, NoYear)) == 0
  ensures MissingCount(Pp(NoStr, NoStr, NoStr, NoStr, NoStr, NoStr, NoStr, NoYear, NoYear)) == 6
  ensures AltMissingCount(Pp(NoStr, NoStr, NoStr, NoStr, NoStr, NoStr, NoStr, NoYear, NoYear)) == 6
  ensures MissingNames(Pp(NoStr, NoStr, NoStr, NoStr, NoStr, NoStr, NoStr, NoYear, NoYear)) == ["purpose", "effective_date", "mnda_term_mode", "confidentiality_term_mode", "governing_law", "jurisdiction"]
  ensures MissingCount(Pp(Str("a"), NoStr, Str("c"), Str("d"), Str("e"), Str("f"), NoStr, NoYear, NoYear)) == 1
  ensures AltMissingCount(Pp(Str("a"), NoStr, Str("c"), Str("d"), Str("e"), Str("f"), NoStr, NoYear, NoYear)) == 1
{
  assert MissingCount(Pp(Str("a"), Str("b"), Str("c"), Str("d"), Str("e"), Str("f"), NoStr, NoYear, NoYear)) == 0;
  assert MissingCount(Pp(NoStr, NoStr, NoStr, NoStr, NoStr, NoStr, NoStr, NoYear, NoYear)) == 6;
  assert AltMissingCount(Pp(NoStr, NoStr, NoStr, NoStr, NoStr, NoStr, NoStr, NoYear, NoYear)) == 6;
  assert MissingNames(Pp(NoStr, NoStr, NoStr, NoStr, NoStr, NoStr, NoStr, NoYear, NoYear)) == ["purpose", "effective_date", "mnda_term_mode", "confidentiality_term_mode", "governing_law", "jurisdiction"];
  assert MissingCount(Pp(Str("a"), NoStr, Str("c"), Str("d"), Str("e"), Str("f"), NoStr, NoYear, NoYear)) == 1;
  assert AltMissingCount(Pp(Str("a"), NoStr, Str("c"), Str("d"), Str("e"), Str("f"), NoStr, NoYear, NoYear)) == 1;
}

lemma WitnessYearsAndTerms()
  ensures IntToStr(0) == "0"
  ensures IntToStr(7) == "7"
  ensures IntToStr(-12) == "-12"
  ensures IntToStr(123) == "123"
  ensures YearsText(NoYear) == "[N]"
  ensures YearsText(YearVal(3.0, "3")) == "3"
  ensures MndaTermLine(Pp(Str("a"), Str("b"), Str("expires_after_period"), Str("fixed_period"), Str("c"), Str("d"), NoStr, YearVal(1.0, "1"), YearVal(3.0, "3"))) == "Expires 1 year(s) from Effective Date."
{
  assert IntToStr(0) == "0";
  assert IntToStr(7) == "7";
  assert IntToStr(-12) == "-12";
  assert IntToStr(123) == "123";
  assert YearsText(NoYear) == "[N]";
  assert YearsText(YearVal(3.0, "3")) == "3";
  assert MndaTermLine(Pp(Str("a"), Str("b"), Str("expires_after_period"), Str("fixed_period"), Str("c"), Str("d"), NoStr, YearVal(1.0, "1"), YearVal(3.0, "3"))) == "Expires 1 year(s) from Effective Date.";
}
