// Target: art-647-record-index-correction
//
// Model of compute(pp).output_payload over the raw input, tagged by JavaScript
// type. Truthiness, ?? null defaulting, the ref fallback, the first-error code
// and every message and constant are decided here; the driver only tags.
// JNum carries String(x) and a handle; JOther (object, array, function, symbol)
// is a handle. Handles are echoed back untouched.

datatype J = JUndef | JNull | JBool(b: bool) | JNum(text: string, h: int) | JStr(s: seq<int>) | JOther(h: int)

datatype Msg = NoMsg | SomeMsg(text: string)

datatype Caveat = Caveat(item: string, detail: string)

function Truthy(v: J): bool {
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(text, _) => text != "0" && text != "NaN"
  case JStr(s) => |s| > 0
  case JOther(_) => true
}

// v ?? null
function Coalesce(v: J): J {
  if v.JUndef? || v.JNull? then JNull else v
}

// (ref || {}).field ?? null
function RefField(ref: J, field: J): J {
  if Truthy(ref) then Coalesce(field) else JNull
}

function {:opaque} Missing(e: bool, t: bool, f: bool): string {
  var a := if e then "" else "execution_hash";
  var b := if t then a else if a == "" then "tool_id" else a + ", tool_id";
  if f then b else if b == "" then "field_path" else b + ", field_path"
}

function {:opaque} ErrorMessage(code: int, e: bool, t: bool, f: bool): Msg {
  if code == 1 then SomeMsg("index_id is required.")
  else if code == 2 then SomeMsg("original_value_ref is missing required field(s): " + Missing(e, t, f) + ".")
  else if code == 3 then SomeMsg("corrected_value is required.")
  else if code == 4 then SomeMsg("reason_code is required.")
  else if code == 5 then SomeMsg("correction_date is required.")
  else if code == 6 then SomeMsg("affected_period is required.")
  else NoMsg
}

function {:opaque} NotProven(): seq<Caveat> {
  [
    Caveat("Corrected-value re-verification",
      "This kernel attests that a correction was declared, by whom (the cited original_value_ref), and why (reason_code). It does not itself verify the corrected_value against a third-party recomputation."),
    Caveat("Original-artifact accuracy",
      "original_value_ref (execution_hash, tool_id, field_path) is caller-supplied and asserted; this kernel performs no lookup of the referenced artifact and does not verify the reference resolves to a real prior artifact."),
    Caveat("Reverse-link / status registry",
      "This kernel creates no reverse link or status registry. Per SPEC.md \U{A7}1, a supersession is discoverable only from the newer artifact (via its top-level supersedes field) or a log scan, never a lookup from the original artifact forward."),
    Caveat("Regulatory benchmark-administrator compliance",
      "EU Benchmark Regulation (BMR, Regulation (EU) 2016/1011) Art 12(1)(e) (traceable and verifiable) is cited as the traceability rationale for this attestation; SEBI (Index Providers) Regulations, 2024 has no located provision governing correction/restatement of a published index value (confirmed absent on retrieval -- N/A, not silently inherited). This kernel makes no claim of compliance under either regime.")
  ]
}

function {:opaque} Fence(): string {
  "original_value_ref, corrected_value, reason_code and the correction/affected-period dates are SUPPLIED, asserted, and digested into this receipt. This kernel attests THAT a correction was declared, by whom, and why -- never a verification of the corrected value against a third-party recomputation, and it creates no reverse link or status registry."
}

function {:opaque} Framework(): string {
  "EU Benchmark Regulation (BMR, Regulation (EU) 2016/1011) Art 12(1)(e) (traceable and verifiable) is the cited traceability rationale; SEBI (Index Providers) Regulations, 2024 has no located provision on correction/restatement of a published index value. This kernel makes no compliance claim under either regime."
}

function {:opaque} ErrCode(
  indexPresent: bool,
  execPresent: bool,
  toolPresent: bool,
  fieldPresent: bool,
  corrPresent: bool,
  reasonPresent: bool,
  datePresent: bool,
  periodPresent: bool
): int
{
  if !indexPresent then 1
  else if !execPresent || !toolPresent || !fieldPresent then 2
  else if !corrPresent then 3
  else if !reasonPresent then 4
  else if !datePresent then 5
  else if !periodPresent then 6
  else 0
}

datatype Out = Out(
  errCode: int,
  indexId: J,
  refExecutionHash: J,
  refToolId: J,
  refFieldPath: J,
  correctedValue: J,
  hasCorrectedValue: bool,
  reasonCode: J,
  correctionDate: J,
  affectedPeriod: J,
  structuralError: Msg,
  notProven: seq<Caveat>,
  fence: string,
  framework: string
)

lemma ErrCodeIndexFirst(
  indexPresent: bool, execPresent: bool, toolPresent: bool, fieldPresent: bool,
  corrPresent: bool, reasonPresent: bool, datePresent: bool, periodPresent: bool
)
  requires !indexPresent
  ensures ErrCode(indexPresent, execPresent, toolPresent, fieldPresent, corrPresent, reasonPresent, datePresent, periodPresent) == 1
{
  reveal ErrCode();
}

lemma ErrCodeRefSecond(
  indexPresent: bool, execPresent: bool, toolPresent: bool, fieldPresent: bool,
  corrPresent: bool, reasonPresent: bool, datePresent: bool, periodPresent: bool
)
  requires indexPresent
  requires !execPresent || !toolPresent || !fieldPresent
  ensures ErrCode(indexPresent, execPresent, toolPresent, fieldPresent, corrPresent, reasonPresent, datePresent, periodPresent) == 2
{
  reveal ErrCode();
}

lemma ErrCodeAllPresent(
  indexPresent: bool, execPresent: bool, toolPresent: bool, fieldPresent: bool,
  corrPresent: bool, reasonPresent: bool, datePresent: bool, periodPresent: bool
)
  requires indexPresent && execPresent && toolPresent && fieldPresent && corrPresent && reasonPresent && datePresent && periodPresent
  ensures ErrCode(indexPresent, execPresent, toolPresent, fieldPresent, corrPresent, reasonPresent, datePresent, periodPresent) == 0
{
  reveal ErrCode();
}

lemma ErrCodeRange(
  indexPresent: bool, execPresent: bool, toolPresent: bool, fieldPresent: bool,
  corrPresent: bool, reasonPresent: bool, datePresent: bool, periodPresent: bool
)
  ensures 0 <= ErrCode(indexPresent, execPresent, toolPresent, fieldPresent, corrPresent, reasonPresent, datePresent, periodPresent)
  ensures ErrCode(indexPresent, execPresent, toolPresent, fieldPresent, corrPresent, reasonPresent, datePresent, periodPresent) <= 6
{
  reveal ErrCode();
}

method TwinCompute(
  indexId: J, ref: J,
  execHash: J, toolId: J, fieldPath: J,
  corrPresent: bool, correctedValue: J,
  reasonCode: J, correctionDate: J, affectedPeriod: J
) returns (o: Out)
  // SPEC S1
  ensures o.errCode == ErrCode(Truthy(indexId), Truthy(RefField(ref, execHash)), Truthy(RefField(ref, toolId)), Truthy(RefField(ref, fieldPath)), corrPresent, Truthy(reasonCode), Truthy(correctionDate), Truthy(affectedPeriod))
  // SPEC S2
  ensures Truthy(indexId) && (!Truthy(RefField(ref, execHash)) || !Truthy(RefField(ref, toolId)) || !Truthy(RefField(ref, fieldPath))) ==> o.errCode == 2
  // SPEC S3
  ensures Truthy(indexId) && Truthy(RefField(ref, execHash)) && Truthy(RefField(ref, toolId)) && Truthy(RefField(ref, fieldPath)) && !corrPresent ==> o.errCode == 3
  // SPEC S4
  ensures Truthy(indexId) && Truthy(RefField(ref, execHash)) && Truthy(RefField(ref, toolId)) && Truthy(RefField(ref, fieldPath)) && corrPresent && !Truthy(reasonCode) ==> o.errCode == 4
  // SPEC S5
  ensures Truthy(indexId) && Truthy(RefField(ref, execHash)) && Truthy(RefField(ref, toolId)) && Truthy(RefField(ref, fieldPath)) && corrPresent && Truthy(reasonCode) && !Truthy(correctionDate) ==> o.errCode == 5
  // SPEC S6
  ensures Truthy(indexId) && Truthy(RefField(ref, execHash)) && Truthy(RefField(ref, toolId)) && Truthy(RefField(ref, fieldPath)) && corrPresent && Truthy(reasonCode) && Truthy(correctionDate) && !Truthy(affectedPeriod) ==> o.errCode == 6
  // SPEC S7
  ensures Truthy(indexId) && Truthy(RefField(ref, execHash)) && Truthy(RefField(ref, toolId)) && Truthy(RefField(ref, fieldPath)) && corrPresent && Truthy(reasonCode) && Truthy(correctionDate) && Truthy(affectedPeriod) ==> o.errCode == 0
  // SPEC S8
  ensures o.indexId == Coalesce(indexId)
  // SPEC S9
  ensures o.refExecutionHash == RefField(ref, execHash)
  // SPEC S10
  ensures o.refToolId == RefField(ref, toolId)
  // SPEC S11
  ensures o.refFieldPath == RefField(ref, fieldPath)
  // SPEC S12
  ensures o.hasCorrectedValue == corrPresent
  // SPEC S13
  ensures o.correctedValue == (if corrPresent then correctedValue else JNull)
  // SPEC S14
  ensures o.reasonCode == Coalesce(reasonCode)
  // SPEC S15
  ensures o.correctionDate == Coalesce(correctionDate)
  // SPEC S16
  ensures o.affectedPeriod == Coalesce(affectedPeriod)
  // CANDIDATE S17
  ensures 0 <= o.errCode && o.errCode <= 6
  // S18 message text
  ensures o.structuralError == ErrorMessage(o.errCode, Truthy(RefField(ref, execHash)), Truthy(RefField(ref, toolId)), Truthy(RefField(ref, fieldPath)))
  // S19 caveats
  ensures o.notProven == NotProven()
  // S20 fence
  ensures o.fence == Fence()
  // S21 framework
  ensures o.framework == Framework()
{
  var i, e, t, f := Truthy(indexId), Truthy(RefField(ref, execHash)), Truthy(RefField(ref, toolId)), Truthy(RefField(ref, fieldPath));
  var code := ErrCode(i, e, t, f, corrPresent, Truthy(reasonCode), Truthy(correctionDate), Truthy(affectedPeriod));
  o := Out(
    code,
    Coalesce(indexId),
    RefField(ref, execHash),
    RefField(ref, toolId),
    RefField(ref, fieldPath),
    if corrPresent then correctedValue else JNull,
    corrPresent,
    Coalesce(reasonCode),
    Coalesce(correctionDate),
    Coalesce(affectedPeriod),
    ErrorMessage(code, e, t, f),
    NotProven(),
    Fence(),
    Framework()
  );
  if !Truthy(indexId) { ErrCodeIndexFirst(Truthy(indexId), Truthy(RefField(ref, execHash)), Truthy(RefField(ref, toolId)), Truthy(RefField(ref, fieldPath)), corrPresent, Truthy(reasonCode), Truthy(correctionDate), Truthy(affectedPeriod)); }
  if Truthy(indexId) && (!Truthy(RefField(ref, execHash)) || !Truthy(RefField(ref, toolId)) || !Truthy(RefField(ref, fieldPath))) { ErrCodeRefSecond(Truthy(indexId), Truthy(RefField(ref, execHash)), Truthy(RefField(ref, toolId)), Truthy(RefField(ref, fieldPath)), corrPresent, Truthy(reasonCode), Truthy(correctionDate), Truthy(affectedPeriod)); }
  if Truthy(indexId) && Truthy(RefField(ref, execHash)) && Truthy(RefField(ref, toolId)) && Truthy(RefField(ref, fieldPath)) && corrPresent && Truthy(reasonCode) && Truthy(correctionDate) && Truthy(affectedPeriod) {
    ErrCodeAllPresent(Truthy(indexId), Truthy(RefField(ref, execHash)), Truthy(RefField(ref, toolId)), Truthy(RefField(ref, fieldPath)), corrPresent, Truthy(reasonCode), Truthy(correctionDate), Truthy(affectedPeriod));
  }
  ErrCodeRange(Truthy(indexId), Truthy(RefField(ref, execHash)), Truthy(RefField(ref, toolId)), Truthy(RefField(ref, fieldPath)), corrPresent, Truthy(reasonCode), Truthy(correctionDate), Truthy(affectedPeriod));
  reveal ErrCode();
}

method TwinComputeFull(
  indexId: J, ref: J,
  execHash: J, toolId: J, fieldPath: J,
  corrPresent: bool, correctedValue: J,
  reasonCode: J, correctionDate: J, affectedPeriod: J
) returns (o: Out)
{
  o := TwinCompute(indexId, ref, execHash, toolId, fieldPath, corrPresent, correctedValue, reasonCode, correctionDate, affectedPeriod);
}

method AssertSpec(
  indexId: J, ref: J,
  execHash: J, toolId: J, fieldPath: J,
  corrPresent: bool, correctedValue: J,
  reasonCode: J, correctionDate: J, affectedPeriod: J
)
{
  var o := TwinCompute(indexId, ref, execHash, toolId, fieldPath, corrPresent, correctedValue, reasonCode, correctionDate, affectedPeriod);
  assert o.errCode == ErrCode(Truthy(indexId), Truthy(RefField(ref, execHash)), Truthy(RefField(ref, toolId)), Truthy(RefField(ref, fieldPath)), corrPresent, Truthy(reasonCode), Truthy(correctionDate), Truthy(affectedPeriod));
  assert Truthy(indexId) && (!Truthy(RefField(ref, execHash)) || !Truthy(RefField(ref, toolId)) || !Truthy(RefField(ref, fieldPath))) ==> o.errCode == 2;
  assert Truthy(indexId) && Truthy(RefField(ref, execHash)) && Truthy(RefField(ref, toolId)) && Truthy(RefField(ref, fieldPath)) && !corrPresent ==> o.errCode == 3;
  assert Truthy(indexId) && Truthy(RefField(ref, execHash)) && Truthy(RefField(ref, toolId)) && Truthy(RefField(ref, fieldPath)) && corrPresent && !Truthy(reasonCode) ==> o.errCode == 4;
  assert Truthy(indexId) && Truthy(RefField(ref, execHash)) && Truthy(RefField(ref, toolId)) && Truthy(RefField(ref, fieldPath)) && corrPresent && Truthy(reasonCode) && !Truthy(correctionDate) ==> o.errCode == 5;
  assert Truthy(indexId) && Truthy(RefField(ref, execHash)) && Truthy(RefField(ref, toolId)) && Truthy(RefField(ref, fieldPath)) && corrPresent && Truthy(reasonCode) && Truthy(correctionDate) && !Truthy(affectedPeriod) ==> o.errCode == 6;
  assert Truthy(indexId) && Truthy(RefField(ref, execHash)) && Truthy(RefField(ref, toolId)) && Truthy(RefField(ref, fieldPath)) && corrPresent && Truthy(reasonCode) && Truthy(correctionDate) && Truthy(affectedPeriod) ==> o.errCode == 0;
  assert o.indexId == Coalesce(indexId);
  assert o.refExecutionHash == RefField(ref, execHash);
  assert o.refToolId == RefField(ref, toolId);
  assert o.refFieldPath == RefField(ref, fieldPath);
  assert o.hasCorrectedValue == corrPresent;
  assert o.correctedValue == (if corrPresent then correctedValue else JNull);
  assert o.reasonCode == Coalesce(reasonCode);
  assert o.correctionDate == Coalesce(correctionDate);
  assert o.affectedPeriod == Coalesce(affectedPeriod);
  assert 0 <= o.errCode && o.errCode <= 6;
  assert o.structuralError == ErrorMessage(o.errCode, Truthy(RefField(ref, execHash)), Truthy(RefField(ref, toolId)), Truthy(RefField(ref, fieldPath)));
  assert o.notProven == NotProven();
  assert o.fence == Fence();
  assert o.framework == Framework();
}
