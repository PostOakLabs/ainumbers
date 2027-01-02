// MLETR / eBL conformance and enforceability validation model (exact rational arithmetic with 1-decimal rounding).

type PosInt = x: int | x > 0 witness 1
datatype Rat = Rat(num: int, den: PosInt)
datatype OptStr = NoStr | SomeStr(s: string)

datatype JsVal =
  | JsUndefined
  | JsNull
  | JsBool(b: bool)
  | JsNum(r: Rat)
  | JsNaN
  | JsStr(s: string)
  | JsOther(json: string)

datatype Input = Input(
  singularity_mechanism: OptStr,
  control_method: OptStr,
  integrity_method: OptStr,
  reliability_standard: OptStr,
  origin_jurisdiction: JsVal,
  dest_jurisdiction: JsVal,
  governing_law: OptStr
)

datatype TestResult = TestResult(
  score: int,
  grade: string,
  result: string,
  article: string,
  remediation: OptStr
)

datatype RemediationItem = RemediationItem(
  test: string,
  grade: string,
  article: string,
  action: string
)

datatype CorridorMatrix = CorridorMatrix(
  origin: JsVal,
  dest: JsVal,
  origin_status: string,
  dest_status: string,
  verdict: string
)

datatype Output = Output(
  conformance_grade: string,
  conformance_score: Rat,
  singularity: TestResult,
  control: TestResult,
  integrity: TestResult,
  reliability: TestResult,
  enforceability_tier: string,
  corridor_matrix: CorridorMatrix,
  governing_law_recommendation: string,
  remediation_checklist: seq<RemediationItem>,
  status_table_asof: string,
  note: string
)

datatype Result = Outside | Computed(o: Output)

const JS_PROTO_KEYS: set<string> := {
  "constructor",
  "__defineGetter__",
  "__defineSetter__",
  "hasOwnProperty",
  "__lookupGetter__",
  "__lookupSetter__",
  "isPrototypeOf",
  "propertyIsEnumerable",
  "toString",
  "valueOf",
  "__proto__",
  "toLocaleString"
}

predicate IsProtoKeyStr(x: OptStr)
{
  x.SomeStr? && x.s in JS_PROTO_KEYS
}

predicate IsProtoKeyVal(v: JsVal)
{
  v.JsStr? && v.s in JS_PROTO_KEYS
}

predicate IsOutsideInput(inp: Input)
{
  IsProtoKeyStr(inp.singularity_mechanism) ||
  IsProtoKeyStr(inp.control_method) ||
  IsProtoKeyStr(inp.integrity_method) ||
  IsProtoKeyStr(inp.reliability_standard) ||
  IsProtoKeyVal(inp.origin_jurisdiction) ||
  IsProtoKeyVal(inp.dest_jurisdiction)
}

const DEFAULT_SINGULARITY: string := "registry-control"
const DEFAULT_CONTROL: string := "platform-custody"
const DEFAULT_INTEGRITY: string := "digital-signature"
const DEFAULT_RELIABILITY: string := "platform-attested"
const DEFAULT_JX: string := "mletr-adopted"
const DEFAULT_GL: string := "UK"
const ROUND1_SCALE: PosInt := 10

const STATUS_TABLE_ASOF: string := "2026-01-01"
const NOTE_TEXT: string := "Verify jurisdiction status against the current UNCITRAL MLETR status table before relying on this assessment. Educational tool — not legal advice."

const ART_SINGULARITY: string := "MLETR Art. 10 — singularity / authoritative copy"
const ART_CONTROL: string := "MLETR Art. 11 — exclusive control"
const ART_INTEGRITY: string := "MLETR Art. 10 — integrity of the electronic record"
const ART_RELIABILITY: string := "MLETR Art. 12 — reliability of the issuing system"

const REM_SINGULARITY: string := "Implement a single authoritative-copy mechanism — token-based registry or designated system of record per MLETR Art. 10."
const REM_CONTROL: string := "Establish exclusive control via cryptographic key assignment (not shared-platform access) per MLETR Art. 11."
const REM_INTEGRITY: string := "Add hash-chain or digital-signature integrity to the electronic record per MLETR Art. 10."
const REM_RELIABILITY: string := "Upgrade to a qualified trust service or platform-attested reliability standard per MLETR Art. 12."

function StrOr(x: OptStr, def: string): string
{
  if x.NoStr? then def else x.s
}

function JsOrDefaultStr(x: JsVal, def: string): JsVal
{
  if x.JsUndefined? then JsStr(def) else x
}

function Round1(r: Rat): Rat
{
  Rat((2 * r.num * ROUND1_SCALE + r.den) / (2 * r.den), ROUND1_SCALE)
}

function SingularityScore(m: string): int
{
  if m == "single-authoritative-copy" || m == "token" then 4
  else if m == "registry-control" then 3
  else 0
}

function ControlScore(m: string): int
{
  if m == "exclusive-control-cryptographic" then 4
  else if m == "platform-custody" then 2
  else 0
}

function IntegrityScore(m: string): int
{
  if m == "hash-chain" || m == "digital-signature" then 4
  else if m == "platform-log" then 2
  else 0
}

function ReliabilityScore(m: string): int
{
  if m == "qualified-trust-service" then 4
  else if m == "platform-attested" then 2
  else 0
}

function JxStatusVal(v: JsVal): string
{
  match v
  case JsStr(jx) =>
    if jx == "UK" || jx == "Singapore" || jx == "UAE" || jx == "France" ||
       jx == "Bahrain" || jx == "Japan" || jx == "India" || jx == "other-adopted" then "adopted"
    else if jx == "US" || jx == "Germany" then "aligned"
    else "not-adopted"
  case _ => "not-adopted"
}

function LetterForInt(s: int): string
{
  if s >= 85 then "A"
  else if s >= 70 then "B"
  else if s >= 55 then "C"
  else if s >= 40 then "D"
  else "F"
}

function LetterForRat(r: Rat): string
{
  if r.num >= 85 * r.den then "A"
  else if r.num >= 70 * r.den then "B"
  else if r.num >= 55 * r.den then "C"
  else if r.num >= 40 * r.den then "D"
  else "F"
}

function BuildTestResult(score4: int, art: string, rem: string): TestResult
{
  var sc := score4 * 25;
  var gr := LetterForInt(sc);
  var res := if score4 >= 4 then "pass" else if score4 >= 2 then "partial" else "fail";
  TestResult(sc, gr, res, art, if res != "pass" then SomeStr(rem) else NoStr)
}

function EnforceabilityTier(ox: string, dx: string): string
{
  if ox == "adopted" && dx == "adopted" then "strong"
  else if ox == "not-adopted" || dx == "not-adopted" then "weak"
  else "conditional"
}

function GovLawRec(tier: string, gl: string): string
{
  if tier == "strong" then
    gl + " governing law is consistent with both MLETR-adopted jurisdictions — no change needed."
  else if tier == "conditional" then
    "Consider specifying UK or Singapore governing law to strengthen enforceability where one corridor is only MLETR-aligned."
  else
    "Weak corridor — specify UK, Singapore, or UAE governing law and ensure the eBL terms expressly incorporate MLETR-equivalent requirements. Paper fallback may be required."
}

method TwinCompute(inp: Input) returns (res: Result)
  ensures res.Outside? <==> IsOutsideInput(inp)
  ensures res.Computed? ==> res.o.singularity == BuildTestResult(SingularityScore(StrOr(inp.singularity_mechanism, DEFAULT_SINGULARITY)), ART_SINGULARITY, REM_SINGULARITY)
  ensures res.Computed? ==> res.o.control == BuildTestResult(ControlScore(StrOr(inp.control_method, DEFAULT_CONTROL)), ART_CONTROL, REM_CONTROL)
  ensures res.Computed? ==> res.o.integrity == BuildTestResult(IntegrityScore(StrOr(inp.integrity_method, DEFAULT_INTEGRITY)), ART_INTEGRITY, REM_INTEGRITY)
  ensures res.Computed? ==> res.o.reliability == BuildTestResult(ReliabilityScore(StrOr(inp.reliability_standard, DEFAULT_RELIABILITY)), ART_RELIABILITY, REM_RELIABILITY)
  ensures res.Computed? ==> res.o.conformance_score == Round1(Rat((SingularityScore(StrOr(inp.singularity_mechanism, DEFAULT_SINGULARITY)) + ControlScore(StrOr(inp.control_method, DEFAULT_CONTROL)) + IntegrityScore(StrOr(inp.integrity_method, DEFAULT_INTEGRITY)) + ReliabilityScore(StrOr(inp.reliability_standard, DEFAULT_RELIABILITY))) * 100, 16))
  ensures res.Computed? ==> res.o.conformance_grade == LetterForRat(res.o.conformance_score)
  ensures res.Computed? ==> res.o.corridor_matrix == CorridorMatrix(JsOrDefaultStr(inp.origin_jurisdiction, DEFAULT_JX), JsOrDefaultStr(inp.dest_jurisdiction, DEFAULT_JX), JxStatusVal(JsOrDefaultStr(inp.origin_jurisdiction, DEFAULT_JX)), JxStatusVal(JsOrDefaultStr(inp.dest_jurisdiction, DEFAULT_JX)), EnforceabilityTier(JxStatusVal(JsOrDefaultStr(inp.origin_jurisdiction, DEFAULT_JX)), JxStatusVal(JsOrDefaultStr(inp.dest_jurisdiction, DEFAULT_JX))))
  ensures res.Computed? ==> res.o.enforceability_tier == res.o.corridor_matrix.verdict
  ensures res.Computed? ==> res.o.governing_law_recommendation == GovLawRec(res.o.enforceability_tier, StrOr(inp.governing_law, DEFAULT_GL))
  ensures res.Computed? ==> res.o.remediation_checklist == (if res.o.singularity.result != "pass" then [RemediationItem("singularity", res.o.singularity.grade, ART_SINGULARITY, REM_SINGULARITY)] else []) + (if res.o.control.result != "pass" then [RemediationItem("control", res.o.control.grade, ART_CONTROL, REM_CONTROL)] else []) + (if res.o.integrity.result != "pass" then [RemediationItem("integrity", res.o.integrity.grade, ART_INTEGRITY, REM_INTEGRITY)] else []) + (if res.o.reliability.result != "pass" then [RemediationItem("reliability", res.o.reliability.grade, ART_RELIABILITY, REM_RELIABILITY)] else [])
  ensures res.Computed? ==> res.o.status_table_asof == STATUS_TABLE_ASOF
  ensures res.Computed? ==> res.o.note == NOTE_TEXT
{
  if IsOutsideInput(inp) {
    res := Outside;
    return;
  }

  var sMech := if inp.singularity_mechanism.NoStr? then DEFAULT_SINGULARITY else inp.singularity_mechanism.s;
  var cMeth := if inp.control_method.NoStr? then DEFAULT_CONTROL else inp.control_method.s;
  var iMeth := if inp.integrity_method.NoStr? then DEFAULT_INTEGRITY else inp.integrity_method.s;
  var rStd := if inp.reliability_standard.NoStr? then DEFAULT_RELIABILITY else inp.reliability_standard.s;
  var orig := if inp.origin_jurisdiction.JsUndefined? then JsStr(DEFAULT_JX) else inp.origin_jurisdiction;
  var dest := if inp.dest_jurisdiction.JsUndefined? then JsStr(DEFAULT_JX) else inp.dest_jurisdiction;
  var gl := if inp.governing_law.NoStr? then DEFAULT_GL else inp.governing_law.s;

  var rS := SingularityScore(sMech);
  var rC := ControlScore(cMeth);
  var rI := IntegrityScore(iMeth);
  var rR := ReliabilityScore(rStd);

  var tS := BuildTestResult(rS, ART_SINGULARITY, REM_SINGULARITY);
  var tC := BuildTestResult(rC, ART_CONTROL, REM_CONTROL);
  var tI := BuildTestResult(rI, ART_INTEGRITY, REM_INTEGRITY);
  var tR := BuildTestResult(rR, ART_RELIABILITY, REM_RELIABILITY);

  var avgScore := Round1(Rat((rS + rC + rI + rR) * 100, 16));
  var grade := if avgScore.num >= 85 * avgScore.den then "A"
               else if avgScore.num >= 70 * avgScore.den then "B"
               else if avgScore.num >= 55 * avgScore.den then "C"
               else if avgScore.num >= 40 * avgScore.den then "D"
               else "F";

  var ox := JxStatusVal(orig);
  var dx := JxStatusVal(dest);
  var tier := if ox == "adopted" && dx == "adopted" then "strong"
              else if ox == "not-adopted" || dx == "not-adopted" then "weak"
              else "conditional";

  var glRec := if tier == "strong" then gl + " governing law is consistent with both MLETR-adopted jurisdictions — no change needed."
               else if tier == "conditional" then "Consider specifying UK or Singapore governing law to strengthen enforceability where one corridor is only MLETR-aligned."
               else "Weak corridor — specify UK, Singapore, or UAE governing law and ensure the eBL terms expressly incorporate MLETR-equivalent requirements. Paper fallback may be required.";

  var checklist: seq<RemediationItem> := [];
  if tS.result != "pass" { checklist := checklist + [RemediationItem("singularity", tS.grade, ART_SINGULARITY, REM_SINGULARITY)]; }
  var c1 := if tS.result != "pass" then [RemediationItem("singularity", tS.grade, ART_SINGULARITY, REM_SINGULARITY)] else [];
  assert checklist == c1;
  if tC.result != "pass" { checklist := checklist + [RemediationItem("control", tC.grade, ART_CONTROL, REM_CONTROL)]; }
  var c2 := c1 + (if tC.result != "pass" then [RemediationItem("control", tC.grade, ART_CONTROL, REM_CONTROL)] else []);
  assert checklist == c2;
  if tI.result != "pass" { checklist := checklist + [RemediationItem("integrity", tI.grade, ART_INTEGRITY, REM_INTEGRITY)]; }
  var c3 := c2 + (if tI.result != "pass" then [RemediationItem("integrity", tI.grade, ART_INTEGRITY, REM_INTEGRITY)] else []);
  assert checklist == c3;
  if tR.result != "pass" { checklist := checklist + [RemediationItem("reliability", tR.grade, ART_RELIABILITY, REM_RELIABILITY)]; }

  res := Computed(Output(
    grade, avgScore, tS, tC, tI, tR,
    tier, CorridorMatrix(orig, dest, ox, dx, tier),
    glRec, checklist, STATUS_TABLE_ASOF, NOTE_TEXT
  ));
}

method TwinComputeFull(inp: Input) returns (res: Result)
{
  res := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (res: Result)
{
  res := TwinCompute(inp);
  assert res.Outside? <==> IsOutsideInput(inp);
  if res.Computed? {
    var o := res.o;
    assert o.singularity == BuildTestResult(SingularityScore(StrOr(inp.singularity_mechanism, DEFAULT_SINGULARITY)), ART_SINGULARITY, REM_SINGULARITY);
    assert o.control == BuildTestResult(ControlScore(StrOr(inp.control_method, DEFAULT_CONTROL)), ART_CONTROL, REM_CONTROL);
    assert o.integrity == BuildTestResult(IntegrityScore(StrOr(inp.integrity_method, DEFAULT_INTEGRITY)), ART_INTEGRITY, REM_INTEGRITY);
    assert o.reliability == BuildTestResult(ReliabilityScore(StrOr(inp.reliability_standard, DEFAULT_RELIABILITY)), ART_RELIABILITY, REM_RELIABILITY);
    assert o.conformance_score == Round1(Rat((SingularityScore(StrOr(inp.singularity_mechanism, DEFAULT_SINGULARITY)) + ControlScore(StrOr(inp.control_method, DEFAULT_CONTROL)) + IntegrityScore(StrOr(inp.integrity_method, DEFAULT_INTEGRITY)) + ReliabilityScore(StrOr(inp.reliability_standard, DEFAULT_RELIABILITY))) * 100, 16));
    assert o.conformance_grade == LetterForRat(o.conformance_score);
    assert o.corridor_matrix == CorridorMatrix(JsOrDefaultStr(inp.origin_jurisdiction, DEFAULT_JX), JsOrDefaultStr(inp.dest_jurisdiction, DEFAULT_JX), JxStatusVal(JsOrDefaultStr(inp.origin_jurisdiction, DEFAULT_JX)), JxStatusVal(JsOrDefaultStr(inp.dest_jurisdiction, DEFAULT_JX)), EnforceabilityTier(JxStatusVal(JsOrDefaultStr(inp.origin_jurisdiction, DEFAULT_JX)), JxStatusVal(JsOrDefaultStr(inp.dest_jurisdiction, DEFAULT_JX))));
    assert o.enforceability_tier == o.corridor_matrix.verdict;
    assert o.governing_law_recommendation == GovLawRec(o.enforceability_tier, StrOr(inp.governing_law, DEFAULT_GL));
    assert o.remediation_checklist == (if o.singularity.result != "pass" then [RemediationItem("singularity", o.singularity.grade, ART_SINGULARITY, REM_SINGULARITY)] else []) + (if o.control.result != "pass" then [RemediationItem("control", o.control.grade, ART_CONTROL, REM_CONTROL)] else []) + (if o.integrity.result != "pass" then [RemediationItem("integrity", o.integrity.grade, ART_INTEGRITY, REM_INTEGRITY)] else []) + (if o.reliability.result != "pass" then [RemediationItem("reliability", o.reliability.grade, ART_RELIABILITY, REM_RELIABILITY)] else []);
    assert o.status_table_asof == STATUS_TABLE_ASOF;
    assert o.note == NOTE_TEXT;
  }
}

lemma WitnessTablesAndConstants()
  ensures DEFAULT_SINGULARITY == "registry-control" && DEFAULT_CONTROL == "platform-custody" && DEFAULT_INTEGRITY == "digital-signature" && DEFAULT_RELIABILITY == "platform-attested" && DEFAULT_JX == "mletr-adopted" && DEFAULT_GL == "UK"
  ensures ROUND1_SCALE == 10 && STATUS_TABLE_ASOF == "2026-01-01"
  ensures NOTE_TEXT == "Verify jurisdiction status against the current UNCITRAL MLETR status table before relying on this assessment. Educational tool — not legal advice."
  ensures SingularityScore("single-authoritative-copy") == 4 && SingularityScore("token") == 4 && SingularityScore("registry-control") == 3 && SingularityScore("unclear") == 0
  ensures ControlScore("exclusive-control-cryptographic") == 4 && ControlScore("platform-custody") == 2 && ControlScore("multi-party-unclear") == 0
  ensures IntegrityScore("hash-chain") == 4 && IntegrityScore("digital-signature") == 4 && IntegrityScore("platform-log") == 2 && IntegrityScore("none") == 0
  ensures ReliabilityScore("qualified-trust-service") == 4 && ReliabilityScore("platform-attested") == 2 && ReliabilityScore("self-asserted") == 0
{}

lemma WitnessJurisdictionsRoundingAndGrades()
  ensures JxStatusVal(JsStr("UK")) == "adopted" && JxStatusVal(JsStr("Singapore")) == "adopted" && JxStatusVal(JsStr("UAE")) == "adopted" && JxStatusVal(JsStr("France")) == "adopted"
  ensures JxStatusVal(JsStr("Bahrain")) == "adopted" && JxStatusVal(JsStr("Japan")) == "adopted" && JxStatusVal(JsStr("India")) == "adopted" && JxStatusVal(JsStr("other-adopted")) == "adopted"
  ensures JxStatusVal(JsStr("US")) == "aligned" && JxStatusVal(JsStr("Germany")) == "aligned" && JxStatusVal(JsStr("other")) == "not-adopted"
  ensures JxStatusVal(JsNull) == "not-adopted" && JxStatusVal(JsNum(Rat(1, 1))) == "not-adopted"
  ensures JsOrDefaultStr(JsUndefined, DEFAULT_JX) == JsStr("mletr-adopted")
  ensures JsOrDefaultStr(JsNull, DEFAULT_JX) == JsNull
  ensures Round1(Rat(1100, 16)) == Rat(688, 10)
  ensures Round1(Rat(100, 16)) == Rat(63, 10)
  ensures Round1(Rat(1000, 16)) == Rat(625, 10)
  ensures LetterForInt(85) == "A" && LetterForInt(84) == "B" && LetterForInt(70) == "B" && LetterForInt(69) == "C" && LetterForInt(55) == "C" && LetterForInt(54) == "D" && LetterForInt(40) == "D" && LetterForInt(39) == "F"
  ensures LetterForRat(Rat(688, 10)) == "C" && LetterForRat(Rat(875, 10)) == "A" && LetterForRat(Rat(700, 10)) == "B" && LetterForRat(Rat(400, 10)) == "D" && LetterForRat(Rat(399, 10)) == "F"
  ensures IsProtoKeyStr(SomeStr("toString")) && IsProtoKeyStr(SomeStr("constructor")) && IsProtoKeyStr(SomeStr("__proto__")) && !IsProtoKeyStr(SomeStr("token"))
  ensures IsProtoKeyVal(JsStr("valueOf")) && !IsProtoKeyVal(JsStr("UK")) && !IsProtoKeyVal(JsNull)
{}
