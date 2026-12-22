// Target: art-242-pacs008-party-completeness-validator. Model of compute(pp).output_payload.
// compliance_flags, buildArtifact and the hash are not modelled.
// JSON values as the driver tags them. Every test on a value is made in this model.
// A number is carried as its JavaScript String() form: exact, and only compared or echoed.
datatype KV = KV(k: string, v: J)
datatype J = JU | JN | JB(b: bool) | JNum(s: string) | JS(s: string) | JA(xs: seq<J>) | JO(kvs: seq<KV>)

function Lookup(kvs: seq<KV>, k: string): J
  decreases |kvs|
{
  if |kvs| == 0 then JU else if kvs[0].k == k then kvs[0].v else Lookup(kvs[1..], k)
}
function Get(v: J, k: string): J { if v.JO? then Lookup(v.kvs, k) else JU }
predicate Nullish(v: J) { v.JU? || v.JN? }
predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(s) => s != "0"
  case JS(s) => s != ""
  case JA(_) => true
  case JO(_) => true
}
// JavaScript ===: two objects or arrays parsed from JSON are never the same reference.
predicate SEq(a: J, b: J) { !a.JA? && !a.JO? && a == b }
// destructuring default: applies to undefined only
function Def(v: J, d: J): J { if v.JU? then d else v }
// the ?? null operator
function OrNull(v: J): J { if Nullish(v) then JN else v }

predicate Ws(c: char)
{
  c == '\t' || c == '\n' || c == '\U{000B}' || c == '\U{000C}' || c == '\r' || c == ' ' || c == '\U{00A0}' || c == '\U{1680}' || ('\U{2000}' <= c <= '\U{200A}') || c == '\U{2028}' || c == '\U{2029}' || c == '\U{202F}' || c == '\U{205F}' || c == '\U{3000}' || c == '\U{FEFF}'
}
function TrimStart(s: string): string
  decreases |s|
{
  if |s| > 0 && Ws(s[0]) then TrimStart(s[1..]) else s
}
function TrimEnd(s: string): string
  decreases |s|
{
  if |s| > 0 && Ws(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
}
function Trim(s: string): string { TrimEnd(TrimStart(s)) }

// upper case for ASCII letters; other letters are outside the model
function Up(c: char): char { if 'a' <= c <= 'z' then (c as int - 32) as char else c }
function Upper(s: string): string
  decreases |s|
  ensures |Upper(s)| == |s|
{
  if |s| == 0 then "" else [Up(s[0])] + Upper(s[1..])
}
predicate Alnum(c: char) { 'A' <= c <= 'Z' || '0' <= c <= '9' }
predicate AllAlnum(s: string) { forall i :: 0 <= i < |s| ==> Alnum(s[i]) }
function Text(v: J): string { if v.JS? then Trim(v.s) else "" }

datatype Issue = Issue(code: string, severity: string, field: string, message: string)
datatype Out = Out(refused: bool, compliant: J, error_count: int, warning_count: int, score: int, uetr_present: bool, uetr_valid: bool, note: string, debtor_name: bool, creditor_name: bool, debtor_bic: bool, debtor_bic_valid: J, creditor_bic: bool, creditor_bic_valid: J, debtor_lei: bool, debtor_lei_valid: J, creditor_lei: bool, creditor_lei_valid: J, purpose: bool, purpose_valid: J, issues: seq<Issue>, disambiguation: string, pii_note: string, table_version: string, table_source: string, basis: string, indeterminate: bool, missing: seq<string>)
const DISAMBIGUATION: string := "validate_pacs008_party_completeness checks CPMI d218 structural completeness of pacs.008 party data (UETR UUIDv4, names, BIC format, LEI format). For full LEI mod-97 check-digit validation and Wolfsberg transparency scoring use lint_lei_payment_binding (art-246). For ML-DSA/PQC crypto readiness use check_iso20022_pqc_readiness (art-87). For PostalAddress24 structure use lint_cbpr_structured_address (art-241)."
const PII: string := "Operates on structural identifiers (UETR, BIC, LEI) and party name length only. No real PII processed -- use synthetic or anonymised party data."
const VERSION: string := "BIS-CPMI-D218-PARTY-COMPLETENESS-V1"
const SOURCE: string := "BIS CPMI Paper d218 \"Harmonised ISO 20022 data requirements for cross-border payments\" (bis.org/cpmi/publ/d218.htm); ISO 20022 External Code Set ExternalPurpose1Code (iso20022.org)"
const BASIS: string := "BIS CPMI d218 \"Harmonised ISO 20022 data requirements for cross-border payments\"; SWIFT CBPR+ structured-address requirement (deferred by Swift 27 Aug 2026; SR2025 remains in effect); ISO 9362 BIC; ISO 17442 LEI"
predicate Hex(c: char) { '0' <= c <= '9' || 'a' <= c <= 'f' || 'A' <= c <= 'F' }
predicate Uuid(s: string)
{
  |s| == 36 && s[8] == '-' && s[13] == '-' && s[18] == '-' && s[23] == '-' && s[14] == '4' && (s[19] == '8' || s[19] == '9' || s[19] == 'a' || s[19] == 'b' || s[19] == 'A' || s[19] == 'B')
  && forall i :: 0 <= i < 36 && i != 8 && i != 13 && i != 18 && i != 23 && i != 14 && i != 19 ==> Hex(s[i])
}
predicate Letter(c: char) { 'A' <= c <= 'Z' }
predicate Bic(s: string) { (|s| == 8 || |s| == 11) && (forall i :: 0 <= i < 6 ==> Letter(s[i])) && forall i :: 6 <= i < |s| ==> Alnum(s[i]) }
predicate LeiShape(s: string) { |s| == 20 && AllAlnum(s) }
predicate Purpose(s: string) { |s| == 4 && AllAlnum(s) }
function Code(pp: J, k: string): string { Upper(Text(Get(pp, k))) }
predicate Filled(pp: J, k: string) { var v := Get(pp, k); !Nullish(v) && !(v.JS? && Trim(v.s) == "") }
function Ok(s: string, good: bool): J { if s == "" then JN else JB(good) }
function UetrIssue(s: string): seq<Issue> { if s == "" then [Issue("UETR_ABSENT", "WARNING", "UETR", "UETR not provided. SWIFT GPI and CPMI d218 both require a UUIDv4 UETR per payment instruction.")] else if !Uuid(s) then [Issue("UETR_NOT_UUIDV4", "ERROR", "UETR", "UETR present but not a valid UUIDv4 (8-4-4-4-12 hex, version nibble=4, variant nibble in {8,9,a,b}).")] else [] }
function NameIssues(d: string, c: string): seq<Issue> { (if d == "" then [Issue("DEBTOR_NAME_ABSENT", "ERROR", "Dbtr/Nm", "Debtor name (Dbtr/Nm) absent. CPMI d218 requires structured debtor party data.")] else []) + (if c == "" then [Issue("CREDITOR_NAME_ABSENT", "ERROR", "Cdtr/Nm", "Creditor name (Cdtr/Nm) absent. CPMI d218 requires structured creditor party data.")] else []) }
function BicIssues(d: string, c: string): seq<Issue>
{
  (if d != "" && !Bic(d) then [Issue("DEBTOR_BIC_INVALID_FORMAT", "ERROR", "DbtrAgt/BICFI", "Debtor agent BIC \"" + d + "\" is not valid ISO 9362 format (4+2+2+optional 3 alphanumeric).")] else [])
  + (if c != "" && !Bic(c) then [Issue("CREDITOR_BIC_INVALID_FORMAT", "ERROR", "CdtrAgt/BICFI", "Creditor agent BIC \"" + c + "\" is not valid ISO 9362 format.")] else [])
}
function LeiIssues(d: string, c: string): seq<Issue>
{
  (if d != "" && !LeiShape(d) then [Issue("DEBTOR_LEI_FORMAT_INVALID", "ERROR", "Dbtr/Id/LEI", "Debtor LEI \"" + d + "\" is not 20 alphanumeric chars (ISO 17442 format). For full check-digit validation use lint_lei_payment_binding (art-246).")] else [])
  + (if c != "" && !LeiShape(c) then [Issue("CREDITOR_LEI_FORMAT_INVALID", "ERROR", "Cdtr/Id/LEI", "Creditor LEI \"" + c + "\" is not 20 alphanumeric chars (ISO 17442 format). For full check-digit validation use lint_lei_payment_binding (art-246).")] else [])
}
function PurposeIssue(s: string): seq<Issue>
{
  if s == "" then [Issue("PURPOSE_CODE_ABSENT", "WARNING", "Purp/Cd", "Purpose code (Purp/Cd) absent. Mandatory in several CPMI d218 jurisdictions (UAE, India, Bahrain, Jordan, China, Malaysia). Use check_purpose_code_requirement (art-243) to verify corridor requirement.")] else if !Purpose(s) then [Issue("PURPOSE_CODE_FORMAT_INVALID", "WARNING", "Purp/Cd", "Purpose code \"" + s + "\" is not 4 alphanumeric chars (ISO 20022 ExternalPurpose1Code format).")] else []
}
function Problems(pp: J): seq<Issue>
{
  UetrIssue(Text(Get(pp, "uetr"))) + NameIssues(Text(Get(pp, "debtor_name")), Text(Get(pp, "creditor_name")))
  + BicIssues(Code(pp, "debtor_agent_bic"), Code(pp, "creditor_agent_bic")) + LeiIssues(Code(pp, "debtor_lei"), Code(pp, "creditor_lei")) + PurposeIssue(Code(pp, "purpose_code"))
}
function Count(s: seq<Issue>, sev: string): int
  decreases |s|
  ensures 0 <= Count(s, sev) <= |s|
{
  if |s| == 0 then 0 else (if s[0].severity == sev then 1 else 0) + Count(s[1..], sev)
}
predicate Graded(s: seq<Issue>) { forall i :: 0 <= i < |s| ==> s[i].severity == "ERROR" || s[i].severity == "WARNING" }
lemma Split(s: seq<Issue>)
  requires Graded(s)
  ensures Count(s, "ERROR") + Count(s, "WARNING") == |s|
  decreases |s|
{
  if |s| > 0 {
    assert Graded(s[1..]);
    Split(s[1..]);
  }
}
lemma Grades(pp: J)
  ensures Graded(Problems(pp))
{ }
function Gap(b: bool, k: string): seq<string> { if b then [] else [k] }
function Missing(pp: J): seq<string> { Gap(Filled(pp, "creditor_agent_bic"), "creditor_agent_bic") + Gap(Filled(pp, "creditor_lei"), "creditor_lei") + Gap(Filled(pp, "creditor_name"), "creditor_name") + Gap(Filled(pp, "debtor_agent_bic"), "debtor_agent_bic") + Gap(Filled(pp, "debtor_lei"), "debtor_lei") + Gap(Filled(pp, "debtor_name"), "debtor_name") + Gap(Filled(pp, "purpose_code"), "purpose_code") + Gap(Filled(pp, "uetr"), "uetr") }
function Present(pp: J): int
{
  (if Text(Get(pp, "uetr")) != "" then 1 else 0) + (if Text(Get(pp, "debtor_name")) != "" then 1 else 0) + (if Text(Get(pp, "creditor_name")) != "" then 1 else 0) + (if Code(pp, "debtor_agent_bic") != "" then 1 else 0) + (if Code(pp, "creditor_agent_bic") != "" then 1 else 0)
}
function Note(s: string): string { if s == "" then "absent" else (if |s| < 8 then s else s[..8]) + "..." }
predicate UetrRule(pp: J, o: Out) { (o.uetr_present <==> Text(Get(pp, "uetr")) != "") && (o.uetr_valid <==> Uuid(Text(Get(pp, "uetr")))) }
predicate NoteRule(pp: J, o: Out) { o.note == Note(Text(Get(pp, "uetr"))) }
predicate NameRule(pp: J, o: Out) { (o.debtor_name <==> Text(Get(pp, "debtor_name")) != "") && (o.creditor_name <==> Text(Get(pp, "creditor_name")) != "") }
predicate DebtorBicRule(pp: J, o: Out) { (o.debtor_bic <==> Code(pp, "debtor_agent_bic") != "") && o.debtor_bic_valid == Ok(Code(pp, "debtor_agent_bic"), Bic(Code(pp, "debtor_agent_bic"))) }
predicate CreditorBicRule(pp: J, o: Out) { (o.creditor_bic <==> Code(pp, "creditor_agent_bic") != "") && o.creditor_bic_valid == Ok(Code(pp, "creditor_agent_bic"), Bic(Code(pp, "creditor_agent_bic"))) }
predicate DebtorLeiRule(pp: J, o: Out) { (o.debtor_lei <==> Code(pp, "debtor_lei") != "") && o.debtor_lei_valid == Ok(Code(pp, "debtor_lei"), LeiShape(Code(pp, "debtor_lei"))) }
predicate CreditorLeiRule(pp: J, o: Out) { (o.creditor_lei <==> Code(pp, "creditor_lei") != "") && o.creditor_lei_valid == Ok(Code(pp, "creditor_lei"), LeiShape(Code(pp, "creditor_lei"))) }
predicate PurposeRule(pp: J, o: Out) { (o.purpose <==> Code(pp, "purpose_code") != "") && o.purpose_valid == Ok(Code(pp, "purpose_code"), Purpose(Code(pp, "purpose_code"))) }
predicate IssueRule(pp: J, o: Out) { o.issues == Problems(pp) }
predicate ErrorRule(o: Out) { o.error_count == Count(o.issues, "ERROR") }
predicate WarningRule(o: Out) { o.warning_count == Count(o.issues, "WARNING") }
predicate ScoreRule(pp: J, o: Out) { o.score == 20 * Present(pp) }
predicate MissingRule(pp: J, o: Out) { o.missing == Missing(pp) }
predicate CountsAddUp(o: Out) { o.error_count + o.warning_count == |o.issues| }
predicate IndeterminateRule(o: Out) { o.indeterminate <==> |o.missing| > 0 && o.error_count == 0 }
predicate CompliantRule(o: Out) { o.compliant == (if o.indeterminate then JN else JB(o.error_count == 0)) }
predicate CompliantNeedsAll(o: Out) { o.compliant == JB(true) ==> o.error_count == 0 && |o.missing| == 0 }
predicate TextRule(o: Out) { o.disambiguation == DISAMBIGUATION && o.pii_note == PII && o.table_version == VERSION && o.table_source == SOURCE && o.basis == BASIS }

lemma WitnessPatterns()
  ensures !Uuid("x") && Bic("AAAABBCC") && !Bic("1") && Purpose("SALA")
{ }
lemma WitnessNote()
  ensures Note("") == "absent" && Note("ab") == "ab..."
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures !o.refused
  ensures (o.uetr_present <==> Text(Get(pp, "uetr")) != "") && (o.uetr_valid <==> Uuid(Text(Get(pp, "uetr"))))
  ensures o.note == Note(Text(Get(pp, "uetr")))
  ensures (o.debtor_name <==> Text(Get(pp, "debtor_name")) != "") && (o.creditor_name <==> Text(Get(pp, "creditor_name")) != "")
  ensures (o.debtor_bic <==> Code(pp, "debtor_agent_bic") != "") && o.debtor_bic_valid == Ok(Code(pp, "debtor_agent_bic"), Bic(Code(pp, "debtor_agent_bic")))
  ensures (o.creditor_bic <==> Code(pp, "creditor_agent_bic") != "") && o.creditor_bic_valid == Ok(Code(pp, "creditor_agent_bic"), Bic(Code(pp, "creditor_agent_bic")))
  ensures (o.debtor_lei <==> Code(pp, "debtor_lei") != "") && o.debtor_lei_valid == Ok(Code(pp, "debtor_lei"), LeiShape(Code(pp, "debtor_lei")))
  ensures (o.creditor_lei <==> Code(pp, "creditor_lei") != "") && o.creditor_lei_valid == Ok(Code(pp, "creditor_lei"), LeiShape(Code(pp, "creditor_lei")))
  ensures (o.purpose <==> Code(pp, "purpose_code") != "") && o.purpose_valid == Ok(Code(pp, "purpose_code"), Purpose(Code(pp, "purpose_code")))
  ensures o.issues == Problems(pp)
  ensures o.error_count == Count(o.issues, "ERROR")
  ensures o.warning_count == Count(o.issues, "WARNING")
  ensures o.score == 20 * Present(pp)
  ensures o.missing == Missing(pp)
  ensures o.error_count + o.warning_count == |o.issues|
  ensures o.indeterminate <==> |o.missing| > 0 && o.error_count == 0
  ensures o.compliant == (if o.indeterminate then JN else JB(o.error_count == 0))
  ensures o.compliant == JB(true) ==> o.error_count == 0 && |o.missing| == 0
  ensures o.disambiguation == DISAMBIGUATION && o.pii_note == PII && o.table_version == VERSION && o.table_source == SOURCE && o.basis == BASIS
{
  var u := Text(Get(pp, "uetr"));
  var db := Code(pp, "debtor_agent_bic");
  var cb := Code(pp, "creditor_agent_bic");
  var dl := Code(pp, "debtor_lei");
  var cl := Code(pp, "creditor_lei");
  var p := Code(pp, "purpose_code");
  var issues := Problems(pp);
  Grades(pp);
  Split(issues);
  var e := Count(issues, "ERROR");
  var w := Count(issues, "WARNING");
  var missing := Missing(pp);
  var ind := |missing| > 0 && e == 0;
  o := Out(false, if ind then JN else JB(e == 0), e, w, 20 * Present(pp), u != "", Uuid(u), Note(u), Text(Get(pp, "debtor_name")) != "", Text(Get(pp, "creditor_name")) != "", db != "", Ok(db, Bic(db)), cb != "", Ok(cb, Bic(cb)), dl != "", Ok(dl, LeiShape(dl)), cl != "", Ok(cl, LeiShape(cl)), p != "", Ok(p, Purpose(p)), issues, DISAMBIGUATION, PII, VERSION, SOURCE, BASIS, ind, missing);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert !o.refused;
  assert UetrRule(pp, o);
  assert NoteRule(pp, o);
  assert NameRule(pp, o);
  assert DebtorBicRule(pp, o);
  assert CreditorBicRule(pp, o);
  assert DebtorLeiRule(pp, o);
  assert CreditorLeiRule(pp, o);
  assert PurposeRule(pp, o);
  assert IssueRule(pp, o);
  assert ErrorRule(o);
  assert WarningRule(o);
  assert ScoreRule(pp, o);
  assert MissingRule(pp, o);
  assert CountsAddUp(o);
  assert IndeterminateRule(o);
  assert CompliantRule(o);
  assert CompliantNeedsAll(o);
  assert TextRule(o);
}
