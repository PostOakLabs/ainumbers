// Dafny model of compute(pp).output_payload for a report-to-general-ledger
// reconciliation. The raw parameter object is tagged by value kind; JUndef
// marks an absent property. Finite numbers arrive as decimal text and are read
// as exact integers or truncated integers; non-finite numbers carry their own
// tags. All arithmetic is exact integer arithmetic. JS trim and String
// conversions of rejected values are modelled here. compliance_flags is
// outside output_payload and is not modelled.

datatype J = JUndef | JNull | JBool(b: bool) | JNum(text: seq<char>) | JNotANum | JPosInf | JNegInf | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<(seq<char>, J)>) | JOther(kind: seq<char>, text: seq<char>)
datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptInt = NoInt | JustInt(n: int)
datatype NumRes = NBad | NOk(num: int, scale: int)
datatype IRes = IBad | IOk(v: int)
datatype Rej = Rej(w: seq<char>, reason: seq<char>, supplied: J)
datatype AcctOut = AcctOut(
  account_id: seq<char>,
  reported_figure_minor_units: int,
  gl_figure_minor_units: int,
  designed_plug_minor_units: int,
  designed_plug_display: seq<char>,
  designed_plug_reason_code: OptStr,
  tolerance_minor_units: int,
  residual_minor_units: int,
  residual_display: seq<char>,
  within_tolerance: bool
)
datatype Decision = Decision(gate_policy: OptStr, execution_state: seq<char>, reason: OptStr)
datatype Out = Out(
  as_of: OptStr,
  currency: seq<char>,
  appendix_schedule_version: OptStr,
  appendix_schedule_source: OptStr,
  reporting_cadence: OptStr,
  schedule_cadence: OptStr,
  cadence_refused: bool,
  gl_closed_declared: bool,
  gl_closed: bool,
  gl_as_of: OptStr,
  account_count: int,
  accounts: seq<AcctOut>,
  breaking_account_count: int,
  plugged_account_count: int,
  decision: Decision,
  rejected_inputs: seq<Rej>,
  rationale: seq<seq<char>>,
  note: seq<char>
)

const DIG: seq<char> := "0123456789"
const MAX_SAFE_INT: int := 9007199254740991
const NOTE_TEXT: seq<char> := "Deterministic tie-out of a caller-declared reported figure to a caller-declared general-ledger figure, by account, against the general ledger as an independent book of record -- unlike sibling nodes in this programme that compare only declared-vs-declared. A designed plug is a first-class declared input, netted before the residual and never counted as a break. A daily-cadence request against a less-frequent underlying schedule, or a GL not yet declared closed, refuses to run rather than emit a misleading pass or a false break; the two are reported as distinct did_not_run reasons."
const DISCLAIMER_TEXT: seq<char> := "This is an arithmetic tie-out over the figures supplied for this cycle against a caller-declared general-ledger figure, the only independent witness in this reconciliation program. It does not itself pull the GL balance and is not a determination that any underlying control has been met."
const NOT_CLOSED_TEXT: seq<char> := "gl_not_yet_closed: the general ledger for this as-of period has not been declared closed"
const STALE_TEXT: seq<char> := "gl_figure_supplied_without_as_of: one or more accounts carry a non-zero GL figure but no gl_as_of was declared"

function AbsI(x: int): int
{
  if x < 0 then -x else x
}

function {:fuel 8} Look(o: seq<(seq<char>, J)>, k: seq<char>): J
  decreases |o|
{
  if |o| == 0 then JUndef
  else if o[0].0 == k then o[0].1
  else Look(o[1..], k)
}

function Get(v: J, k: seq<char>): J
{
  if v.JObj? then Look(v.entries, k) else JUndef
}

function Rows(pp: J): seq<J>
{
  match Get(pp, "accounts")
  case JArr(items) => items
  case _ => []
}

// ---- JS trim and uppercase ----

function IsWsC(c: char): bool
{
  var x := c as int;
  9 <= x <= 13 || x == 32 || x == 160 || x == 5760 || (8192 <= x <= 8202) || x == 8232 || x == 8233 || x == 8239 || x == 8287 || x == 12288 || x == 65279
}

function {:fuel 8} TrimL(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWsC(s[0]) then TrimL(s[1..]) else s
}

function {:fuel 8} TrimR(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWsC(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s
}

function Trim(s: seq<char>): seq<char>
{
  TrimR(TrimL(s))
}

function {:fuel 8} Upper(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then []
  else
    var c := s[0];
    var u := if 'a' <= c && c <= 'z' then ((c as int) - 32) as char else c;
    [u] + Upper(s[1..])
}

function Txt(v: J): seq<char>
{
  match v
  case JStr(s) => s
  case _ => ""
}

function IsNonEmptyTrim(v: J): bool
{
  match v
  case JStr(s) => |Trim(s)| > 0
  case _ => false
}

// ---- exact decimal text of a finite number ----

function IsDigC(c: char): bool { '0' <= c <= '9' }

function {:fuel 8} AllDig(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else IsDigC(s[0]) && AllDig(s[1..])
}

function {:fuel 8} DVal(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0
  else DVal(s[..|s| - 1]) * 10 + ((s[|s| - 1] as int) - 48)
}

function {:opaque} FindDot(s: seq<char>): int
  decreases |s|
  ensures -1 <= FindDot(s) < |s|
{
  if |s| == 0 then -1
  else if s[0] == '.' then 0
  else
    var r := FindDot(s[1..]);
    if r < 0 then -1 else r + 1
}

function {:opaque} FindE(s: seq<char>): int
  decreases |s|
  ensures -1 <= FindE(s) < |s|
{
  if |s| == 0 then -1
  else if s[0] == 'e' || s[0] == 'E' then 0
  else
    var r := FindE(s[1..]);
    if r < 0 then -1 else r + 1
}

function {:fuel 8} Pow10(n: nat): int
  decreases n
  ensures Pow10(n) >= 1
{
  if n == 0 then 1 else 10 * Pow10(n - 1)
}

function ParseExp(s: seq<char>): IRes
{
  if |s| == 0 then IBad
  else
    var sign := if s[0] == '-' then -1 else 1;
    var body := if s[0] == '+' || s[0] == '-' then s[1..] else s;
    if |body| == 0 || !AllDig(body) then IBad
    else IOk(sign * DVal(body))
}

function ParseMant(s: seq<char>): NumRes
{
  if |s| == 0 then NBad
  else
    var neg := s[0] == '-';
    var body := if neg then s[1..] else s;
    var d := FindDot(body);
    var ip := if d < 0 then body else body[..d];
    var fp := if d < 0 then "" else body[d + 1..];
    if (|ip| == 0 && |fp| == 0) || !AllDig(ip) || !AllDig(fp) then NBad
    else
      var fracLen := |fp|;
      var digits := DVal(ip) * Pow10(fracLen) + DVal(fp);
      NOk(if neg then -digits else digits, -fracLen)
}

function ParseNum(s: seq<char>): NumRes
{
  var e := FindE(s);
  if e < 0 then ParseMant(s)
  else
    (match ParseMant(s[..e])
     case NBad => NBad
     case NOk(num, scale) =>
       (match ParseExp(s[e + 1..])
        case IBad => NBad
        case IOk(ev) => NOk(num, scale + ev)))
}

function IsSafeRes(r: NumRes): bool
{
  match r
  case NOk(num, scale) =>
    if scale >= 0 then AbsI(num * Pow10(scale as nat)) <= MAX_SAFE_INT
    else num % Pow10((-scale) as nat) == 0 && AbsI(num / Pow10((-scale) as nat)) <= MAX_SAFE_INT
  case NBad => false
}

function SafeResVal(r: NumRes): int
{
  match r
  case NOk(num, scale) =>
    if scale >= 0 then num * Pow10(scale as nat) else num / Pow10((-scale) as nat)
  case NBad => 0
}

function IsSafeMinor(v: J): bool
{
  match v
  case JNum(text) => IsSafeRes(ParseNum(text))
  case _ => false
}

function MinorVal(v: J): int
{
  match v
  case JNum(text) =>
    var r := ParseNum(text);
    if IsSafeRes(r) then SafeResVal(r) else 0
  case _ => 0
}

function TruncNonNeg(v: J): OptInt
{
  match v
  case JNum(text) =>
    (match ParseNum(text)
     case NBad => NoInt
     case NOk(num, scale) =>
       if num < 0 then NoInt
       else if scale >= 0 then JustInt(num * Pow10(scale as nat))
       else JustInt(num / Pow10((-scale) as nat)))
  case _ => NoInt
}

// ---- JS value text and type names ----

function {:fuel 8} JsStrF(v: J, fuel: nat): seq<char>
  decreases fuel
{
  if fuel == 0 then ""
  else
    match v
    case JUndef => "undefined"
    case JNull => "null"
    case JBool(b) => if b then "true" else "false"
    case JNum(t) => t
    case JNotANum => "NaN"
    case JPosInf => "Infinity"
    case JNegInf => "-Infinity"
    case JStr(s) => s
    case JObj(_) => "[object Object]"
    case JArr(items) => JoinElemsF(items, fuel - 1)
    case JOther(kind, text) => text
}

function {:fuel 8} JoinElemsF(items: seq<J>, fuel: nat): seq<char>
  decreases fuel
{
  if |items| == 0 || fuel == 0 then ""
  else
    var head := if items[0].JUndef? || items[0].JNull? then "" else JsStrF(items[0], fuel - 1);
    if |items| == 1 then head else head + "," + JoinElemsF(items[1..], fuel - 1)
}

function JsStr(v: J): seq<char>
{
  JsStrF(v, 100)
}

function JsType(v: J): seq<char>
{
  match v
  case JNum(_) => "number"
  case JNotANum => "number"
  case JPosInf => "number"
  case JNegInf => "number"
  case JStr(_) => "string"
  case JBool(_) => "boolean"
  case JUndef => "undefined"
  case JNull => "object"
  case JArr(_) => "object"
  case JObj(_) => "object"
  case JOther(kind, text) => kind
}

function IsNumTag(v: J): bool
{
  match v
  case JNum(_) => true
  case JNotANum => true
  case JPosInf => true
  case JNegInf => true
  case _ => false
}

function IsEmptyText(v: J): bool
{
  match v
  case JStr(s) => |s| == 0
  case _ => false
}

// ---- display and field conversion helpers ----

function {:fuel 8} AbsDigits(n: nat): seq<char>
  decreases n
{
  if n < 10 then [DIG[n]] else AbsDigits(n / 10) + [DIG[n % 10]]
}

function IntText(n: int): seq<char>
{
  if n == 0 then "0"
  else if n < 0 then "-" + AbsDigits((-n) as nat)
  else AbsDigits(n as nat)
}

function Pad2(n: int): seq<char>
{
  if 0 <= n < 100 then [DIG[n / 10], DIG[n % 10]] else "00"
}

function DisplayOf(n: int): seq<char>
{
  var neg := n < 0;
  var a := if neg then -n else n;
  (if neg then "-" else "") + IntText(a / 100) + "." + Pad2(a % 100)
}

function IsIsoText(s: seq<char>): bool
{
  if |s| != 10 then false
  else
    IsDigC(s[0]) && IsDigC(s[1]) && IsDigC(s[2]) && IsDigC(s[3]) && s[4] == '-' &&
    IsDigC(s[5]) && IsDigC(s[6]) && s[7] == '-' && IsDigC(s[8]) && IsDigC(s[9])
}

function IsIsoV(v: J): bool
{
  match v
  case JStr(s) => IsIsoText(s)
  case _ => false
}

function InCad(s: seq<char>): bool
{
  s == "daily" || s == "weekly" || s == "monthly" || s == "quarterly"
}

function CadV(v: J): bool
{
  IsNonEmptyTrim(v) && InCad(Trim(Txt(v)))
}

function Rank(s: seq<char>): int
{
  if s == "daily" then 0
  else if s == "weekly" then 1
  else if s == "monthly" then 2
  else if s == "quarterly" then 3
  else -1
}

// ---- top-level field rules ----

function AsOf(pp: J): OptStr
{
  var v := Get(pp, "as_of");
  if IsIsoV(v) then Str(Txt(v)) else NoStr
}

function CurOf(pp: J): seq<char>
{
  var v := Get(pp, "currency");
  if IsNonEmptyTrim(v) then Upper(Trim(Txt(v))) else "USD"
}

function VerOf(pp: J): OptStr
{
  var v := Get(pp, "appendix_schedule_version");
  if IsNonEmptyTrim(v) then Str(Trim(Txt(v))) else NoStr
}

function SrcOf(pp: J): OptStr
{
  var v := Get(pp, "appendix_schedule_source");
  if IsNonEmptyTrim(v) then Str(Trim(Txt(v))) else NoStr
}

function CadOpt(v: J): OptStr
{
  if CadV(v) then Str(Trim(Txt(v))) else NoStr
}

function RepCadOf(pp: J): OptStr
{
  CadOpt(Get(pp, "reporting_cadence"))
}

function SchCadOf(pp: J): OptStr
{
  CadOpt(Get(pp, "schedule_cadence"))
}

function CadRefused(pp: J): bool
{
  var r := Get(pp, "reporting_cadence");
  var s := Get(pp, "schedule_cadence");
  CadV(r) && CadV(s) && Rank(Trim(Txt(r))) < Rank(Trim(Txt(s)))
}

function GlClosedDecl(pp: J): bool
{
  var v := Get(pp, "gl_closed");
  v == JBool(true) || v == JBool(false)
}

function GlClosed(pp: J): bool
{
  Get(pp, "gl_closed") == JBool(true)
}

function GlAsOf(pp: J): OptStr
{
  var v := Get(pp, "gl_as_of");
  if IsIsoV(v) then Str(Txt(v)) else NoStr
}

function DefTol(pp: J): int
{
  match TruncNonNeg(Get(pp, "tolerance_minor_units"))
  case JustInt(n) => n
  case NoInt => 0
}

// ---- account rows ----

function AcctId(row: J, idx: int): seq<char>
{
  var v := Get(row, "account_id");
  if IsNonEmptyTrim(v) then Trim(Txt(v)) else "UNLABELLED-" + IntText(idx + 1)
}

function MinorOf(row: J, key: seq<char>): int
{
  MinorVal(Get(row, key))
}

function PlugOfRow(row: J): int
{
  var v := Get(row, "designed_plug_minor_units");
  if v.JUndef? || v.JNull? then 0 else MinorVal(v)
}

function ReasonOfRow(row: J): OptStr
{
  var v := Get(row, "designed_plug_reason_code");
  if IsNonEmptyTrim(v) then Str(Trim(Txt(v))) else NoStr
}

function TolRow(row: J, defTol: int): int
{
  match TruncNonNeg(Get(row, "tolerance_minor_units"))
  case JustInt(n) => n
  case NoInt => defTol
}

function ResRow(row: J): int
{
  MinorOf(row, "reported_figure_minor_units") - (MinorOf(row, "gl_figure_minor_units") + PlugOfRow(row))
}

function WithinRow(row: J, defTol: int): bool
{
  AbsI(ResRow(row)) <= TolRow(row, defTol)
}

function AcctOutOf(row: J, idx: int, defTol: int): AcctOut
{
  var rep := MinorOf(row, "reported_figure_minor_units");
  var gl := MinorOf(row, "gl_figure_minor_units");
  var plug := PlugOfRow(row);
  var tol := TolRow(row, defTol);
  var res := rep - (gl + plug);
  AcctOut(AcctId(row, idx), rep, gl, plug, DisplayOf(plug), ReasonOfRow(row),
          tol, res, DisplayOf(res), AbsI(res) <= tol)
}

function AcctsOf(rows: seq<J>, idx: int, defTol: int): seq<AcctOut>
{
  seq(|rows|, i requires 0 <= i < |rows| => AcctOutOf(rows[i], idx + i, defTol))
}

function AcctSpec(row: J, idx: int, defTol: int): AcctOut
{
  AcctOut(AcctId(row, idx),
          MinorVal(Get(row, "reported_figure_minor_units")),
          MinorVal(Get(row, "gl_figure_minor_units")),
          PlugOfRow(row),
          DisplayOf(PlugOfRow(row)),
          ReasonOfRow(row),
          TolRow(row, defTol),
          MinorVal(Get(row, "reported_figure_minor_units")) - (MinorVal(Get(row, "gl_figure_minor_units")) + PlugOfRow(row)),
          DisplayOf(MinorVal(Get(row, "reported_figure_minor_units")) - (MinorVal(Get(row, "gl_figure_minor_units")) + PlugOfRow(row))),
          AbsI(MinorVal(Get(row, "reported_figure_minor_units")) - (MinorVal(Get(row, "gl_figure_minor_units")) + PlugOfRow(row))) <= TolRow(row, defTol))
}

lemma AcctsOfEq(rows: seq<J>, idx: int, defTol: int)
  ensures AcctsOf(rows, idx, defTol) == seq(|rows|, i requires 0 <= i < |rows| => AcctSpec(rows[i], idx + i, defTol))
{
  forall i | 0 <= i < |rows|
    ensures AcctOutOf(rows[i], idx + i, defTol) == AcctSpec(rows[i], idx + i, defTol)
  {
  }
}

function BreakCount(pp: J): int
{
  |set i | 0 <= i < |Rows(pp)| && !WithinRow(Rows(pp)[i], DefTol(pp)) :: i|
}

function PlugCount(pp: J): int
{
  |set i | 0 <= i < |Rows(pp)| && PlugOfRow(Rows(pp)[i]) != 0 :: i|
}

function AnyGlRows(rows: seq<J>): bool
{
  |set i | 0 <= i < |rows| && MinorVal(Get(rows[i], "gl_figure_minor_units")) != 0 :: i| > 0
}

function Stale(pp: J): bool
{
  AnyGlRows(Rows(pp)) && GlAsOf(pp) == NoStr && GlClosedDecl(pp) && GlClosed(pp)
}

function CadReason(pp: J): seq<char>
{
  "cadence_refused: reconciliation requested at " + Trim(Txt(Get(pp, "reporting_cadence"))) +
  " cadence but the underlying GL supplemental schedule is only produced " + Trim(Txt(Get(pp, "schedule_cadence")))
}

function DecisionOf(pp: J): Decision
{
  if CadRefused(pp) then
    Decision(NoStr, "did_not_run", Str(CadReason(pp)))
  else if GlClosedDecl(pp) && !GlClosed(pp) then
    Decision(NoStr, "did_not_run", Str(NOT_CLOSED_TEXT))
  else if Stale(pp) then
    Decision(NoStr, "ran_stale", Str(STALE_TEXT))
  else if |Rows(pp)| == 0 then
    Decision(Str("auto_pass"), "ran", NoStr)
  else if BreakCount(pp) > 0 then
    Decision(Str("review_required"), "ran", NoStr)
  else
    Decision(Str("auto_pass"), "ran", NoStr)
}

// ---- rejected input records ----

function NullIfAbsent(v: J): J
{
  if v.JUndef? || v.JNull? then JNull else v
}

function MinorRej(v: J, w: seq<char>): seq<Rej>
{
  if IsSafeMinor(v) then []
  else if v.JUndef? || v.JNull? || IsEmptyText(v) then [Rej(w, "absent", JNull)]
  else if IsNumTag(v) then
    [Rej(w, "not a safe integer number of minor units", if v.JNum? then v else JStr(JsStr(v)))]
  else
    [Rej(w, "expected an integer number of minor units, got " + JsType(v), JStr(JsStr(v)))]
}

function PlugRej(v: J, w: seq<char>): seq<Rej>
{
  if v.JUndef? || v.JNull? then [] else MinorRej(v, w)
}

function ReasonRej(plug: int, raw: J, w: seq<char>): seq<Rej>
{
  if plug != 0 && !IsNonEmptyTrim(raw) then
    [Rej(w, "a non-zero designed plug requires a reason_code", JNull)]
  else []
}

function GlobalRejs(pp: J): seq<Rej>
{
  var verV := Get(pp, "appendix_schedule_version");
  var srcV := Get(pp, "appendix_schedule_source");
  var repV := Get(pp, "reporting_cadence");
  var schV := Get(pp, "schedule_cadence");
  var glcV := Get(pp, "gl_closed");
  (if IsNonEmptyTrim(verV) then [] else [Rej("appendix_schedule_version", "absent -- a versioned policy input citation is required", JNull)]) +
  (if IsNonEmptyTrim(srcV) then [] else [Rej("appendix_schedule_source", "absent -- a source citation is required", JNull)]) +
  (if CadV(repV) then [] else [Rej("reporting_cadence", "absent or not one of daily/weekly/monthly/quarterly", NullIfAbsent(repV))]) +
  (if CadV(schV) then [] else [Rej("schedule_cadence", "absent or not one of daily/weekly/monthly/quarterly", NullIfAbsent(schV))]) +
  (if GlClosedDecl(pp) then [] else [Rej("gl_closed", "absent -- must be explicitly declared true or false, never assumed", NullIfAbsent(glcV))])
}

function AcctRejs(row: J, idx: int): seq<Rej>
{
  var w0 := "accounts[" + IntText(idx) + "].reported_figure_minor_units";
  var w1 := "accounts[" + IntText(idx) + "].gl_figure_minor_units";
  var w2 := "accounts[" + IntText(idx) + "].designed_plug_minor_units";
  var w3 := "accounts[" + IntText(idx) + "].designed_plug_reason_code";
  MinorRej(Get(row, "reported_figure_minor_units"), w0) +
  MinorRej(Get(row, "gl_figure_minor_units"), w1) +
  PlugRej(Get(row, "designed_plug_minor_units"), w2) +
  ReasonRej(PlugOfRow(row), Get(row, "designed_plug_reason_code"), w3)
}

function AcctRejsAll(rows: seq<J>, idx: int): seq<Rej>
  decreases |rows|
{
  if |rows| == 0 then []
  else AcctRejs(rows[0], idx) + AcctRejsAll(rows[1..], idx + 1)
}

function RejectsOf(pp: J): seq<Rej>
{
  GlobalRejs(pp) + AcctRejsAll(Rows(pp), 0)
}

// ---- rationale lines ----

function BreakListFrom(rows: seq<J>, idx: int, defTol: int, cur: seq<char>): seq<char>
  decreases |rows|
{
  if |rows| == 0 then ""
  else
    var row := rows[0];
    var here := if WithinRow(row, defTol) then "" else AcctId(row, idx) + " (" + DisplayOf(ResRow(row)) + " " + cur + ")";
    var rest := BreakListFrom(rows[1..], idx + 1, defTol, cur);
    if here == "" then rest else if rest == "" then here else here + ", " + rest
}

function BranchLines(pp: J): seq<seq<char>>
{
  var rows := Rows(pp);
  if CadRefused(pp) then [CadReason(pp)]
  else if GlClosedDecl(pp) && !GlClosed(pp) then [NOT_CLOSED_TEXT]
  else if Stale(pp) then [STALE_TEXT]
  else if |rows| == 0 then ["No accounts declared; vacuously auto_pass under the finite gate."]
  else EvalLines(pp)
}

function EvalLines(pp: J): seq<seq<char>>
{
  var rows := Rows(pp);
  var bc := BreakCount(pp);
  var pc := PlugCount(pp);
  var evalLine := IntText(|rows|) + " account(s) evaluated, " + IntText(bc) + " outside tolerance after the declared plug, " + IntText(pc) + " carrying a non-zero designed plug.";
  var tieLine := if bc == 0 then "Every account ties out within its declared tolerance after netting the designed plug." else "Break account(s): " + BreakListFrom(rows, 0, DefTol(pp), CurOf(pp)) + ".";
  [evalLine, tieLine]
}

function PolVerLine(pp: J): seq<char>
{
  var verTxt := if IsNonEmptyTrim(Get(pp, "appendix_schedule_version")) then Trim(Txt(Get(pp, "appendix_schedule_version"))) else "MISSING";
  var srcTxt := if IsNonEmptyTrim(Get(pp, "appendix_schedule_source")) then Trim(Txt(Get(pp, "appendix_schedule_source"))) else "MISSING";
  "Versioned policy inputs: appendix/schedule version " + verTxt + ", source " + srcTxt + "."
}

function PolCadLine(pp: J): seq<char>
{
  var repTxt := if CadV(Get(pp, "reporting_cadence")) then Trim(Txt(Get(pp, "reporting_cadence"))) else "MISSING";
  var schTxt := if CadV(Get(pp, "schedule_cadence")) then Trim(Txt(Get(pp, "schedule_cadence"))) else "MISSING";
  "Reporting cadence " + repTxt + " against underlying schedule cadence " + schTxt + "."
}

function RationaleOf(pp: J): seq<seq<char>>
{
  [PolVerLine(pp), PolCadLine(pp)] + BranchLines(pp) + [DISCLAIMER_TEXT]
}

// ---- the published contract ----

method TwinCompute(pp: J) returns (o: Out)
  // as_of is the declared date text when it has the YYYY-MM-DD shape, else null.
  ensures o.as_of == (if IsIsoV(Get(pp, "as_of")) then Str(Txt(Get(pp, "as_of"))) else NoStr)
  // currency is the trimmed upper-cased non-empty currency text, else USD.
  ensures o.currency == (if IsNonEmptyTrim(Get(pp, "currency")) then Upper(Trim(Txt(Get(pp, "currency")))) else "USD")
  // appendix_schedule_version is the trimmed non-empty version text, else null.
  ensures o.appendix_schedule_version == (if IsNonEmptyTrim(Get(pp, "appendix_schedule_version")) then Str(Trim(Txt(Get(pp, "appendix_schedule_version")))) else NoStr)
  // appendix_schedule_source is the trimmed non-empty source text, else null.
  ensures o.appendix_schedule_source == (if IsNonEmptyTrim(Get(pp, "appendix_schedule_source")) then Str(Trim(Txt(Get(pp, "appendix_schedule_source")))) else NoStr)
  // reporting_cadence is the trimmed recognized cadence text, else null.
  ensures o.reporting_cadence == (if CadV(Get(pp, "reporting_cadence")) then Str(Trim(Txt(Get(pp, "reporting_cadence")))) else NoStr)
  // schedule_cadence is the trimmed recognized cadence text, else null.
  ensures o.schedule_cadence == (if CadV(Get(pp, "schedule_cadence")) then Str(Trim(Txt(Get(pp, "schedule_cadence")))) else NoStr)
  // cadence_refused when both cadences are recognized and the reporting cadence is finer than the schedule cadence.
  ensures o.cadence_refused == (CadV(Get(pp, "reporting_cadence")) && CadV(Get(pp, "schedule_cadence")) && Rank(Trim(Txt(Get(pp, "reporting_cadence")))) < Rank(Trim(Txt(Get(pp, "schedule_cadence")))))
  // gl_closed_declared when gl_closed is an explicit boolean.
  ensures o.gl_closed_declared == (Get(pp, "gl_closed") == JBool(true) || Get(pp, "gl_closed") == JBool(false))
  // gl_closed when gl_closed is explicitly true.
  ensures o.gl_closed == (Get(pp, "gl_closed") == JBool(true))
  // gl_as_of is the declared date text when it has the YYYY-MM-DD shape, else null.
  ensures o.gl_as_of == (if IsIsoV(Get(pp, "gl_as_of")) then Str(Txt(Get(pp, "gl_as_of"))) else NoStr)
  // account_count is the number of declared account entries.
  ensures o.account_count == |Rows(pp)|
  // accounts holds one entry per declared account in order with its netted residual, display and tolerance test.
  ensures o.accounts == seq(|Rows(pp)|, i requires 0 <= i < |Rows(pp)| => AcctSpec(Rows(pp)[i], i, DefTol(pp)))
  // breaking_account_count is the number of accounts whose residual exceeds their effective tolerance in absolute value.
  ensures o.breaking_account_count == |set i | 0 <= i < |Rows(pp)| && !WithinRow(Rows(pp)[i], DefTol(pp)) :: i|
  // plugged_account_count is the number of accounts with a non-zero designed plug.
  ensures o.plugged_account_count == |set i | 0 <= i < |Rows(pp)| && PlugOfRow(Rows(pp)[i]) != 0 :: i|
  // decision covers cadence refusal, unclosed GL, stale GL figure, no accounts, breaks and clean tie-out in that order.
  ensures o.decision == (if (CadV(Get(pp, "reporting_cadence")) && CadV(Get(pp, "schedule_cadence")) && Rank(Trim(Txt(Get(pp, "reporting_cadence")))) < Rank(Trim(Txt(Get(pp, "schedule_cadence"))))) then Decision(NoStr, "did_not_run", Str("cadence_refused: reconciliation requested at " + Trim(Txt(Get(pp, "reporting_cadence"))) + " cadence but the underlying GL supplemental schedule is only produced " + Trim(Txt(Get(pp, "schedule_cadence"))))) else if Get(pp, "gl_closed") == JBool(false) then Decision(NoStr, "did_not_run", Str(NOT_CLOSED_TEXT)) else if (|set i | 0 <= i < |Rows(pp)| && MinorVal(Get(Rows(pp)[i], "gl_figure_minor_units")) != 0 :: i| > 0 && !IsIsoV(Get(pp, "gl_as_of")) && Get(pp, "gl_closed") == JBool(true)) then Decision(NoStr, "ran_stale", Str(STALE_TEXT)) else if |Rows(pp)| == 0 then Decision(Str("auto_pass"), "ran", NoStr) else if |set i | 0 <= i < |Rows(pp)| && !WithinRow(Rows(pp)[i], DefTol(pp)) :: i| > 0 then Decision(Str("review_required"), "ran", NoStr) else Decision(Str("auto_pass"), "ran", NoStr))
  // rejected_inputs lists missing or malformed policy inputs and amounts in declaration order.
  ensures o.rejected_inputs == GlobalRejs(pp) + AcctRejsAll(Rows(pp), 0)
  // rationale holds the policy, cadence, branch and disclaimer lines in order.
  ensures o.rationale == [PolVerLine(pp), PolCadLine(pp)] + BranchLines(pp) + [DISCLAIMER_TEXT]
  // note is the fixed explanatory text.
  ensures o.note == NOTE_TEXT
{
  var defTol := DefTol(pp);
  var rows := Rows(pp);
  AcctsOfEq(rows, 0, defTol);
  o := Out(AsOf(pp), CurOf(pp), VerOf(pp), SrcOf(pp), RepCadOf(pp), SchCadOf(pp),
           CadRefused(pp), GlClosedDecl(pp), GlClosed(pp), GlAsOf(pp),
           |rows|, AcctsOf(rows, 0, defTol), BreakCount(pp), PlugCount(pp),
           DecisionOf(pp), RejectsOf(pp), RationaleOf(pp), NOTE_TEXT);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.as_of == (if IsIsoV(Get(pp, "as_of")) then Str(Txt(Get(pp, "as_of"))) else NoStr);
  assert o.currency == (if IsNonEmptyTrim(Get(pp, "currency")) then Upper(Trim(Txt(Get(pp, "currency")))) else "USD");
  assert o.appendix_schedule_version == (if IsNonEmptyTrim(Get(pp, "appendix_schedule_version")) then Str(Trim(Txt(Get(pp, "appendix_schedule_version")))) else NoStr);
  assert o.appendix_schedule_source == (if IsNonEmptyTrim(Get(pp, "appendix_schedule_source")) then Str(Trim(Txt(Get(pp, "appendix_schedule_source")))) else NoStr);
  assert o.reporting_cadence == (if CadV(Get(pp, "reporting_cadence")) then Str(Trim(Txt(Get(pp, "reporting_cadence")))) else NoStr);
  assert o.schedule_cadence == (if CadV(Get(pp, "schedule_cadence")) then Str(Trim(Txt(Get(pp, "schedule_cadence")))) else NoStr);
  assert o.cadence_refused == (CadV(Get(pp, "reporting_cadence")) && CadV(Get(pp, "schedule_cadence")) && Rank(Trim(Txt(Get(pp, "reporting_cadence")))) < Rank(Trim(Txt(Get(pp, "schedule_cadence")))));
  assert o.gl_closed_declared == (Get(pp, "gl_closed") == JBool(true) || Get(pp, "gl_closed") == JBool(false));
  assert o.gl_closed == (Get(pp, "gl_closed") == JBool(true));
  assert o.gl_as_of == (if IsIsoV(Get(pp, "gl_as_of")) then Str(Txt(Get(pp, "gl_as_of"))) else NoStr);
  assert o.account_count == |Rows(pp)|;
  assert o.accounts == seq(|Rows(pp)|, i requires 0 <= i < |Rows(pp)| => AcctSpec(Rows(pp)[i], i, DefTol(pp)));
  assert o.breaking_account_count == |set i | 0 <= i < |Rows(pp)| && !WithinRow(Rows(pp)[i], DefTol(pp)) :: i|;
  assert o.plugged_account_count == |set i | 0 <= i < |Rows(pp)| && PlugOfRow(Rows(pp)[i]) != 0 :: i|;
  assert o.decision == (if (CadV(Get(pp, "reporting_cadence")) && CadV(Get(pp, "schedule_cadence")) && Rank(Trim(Txt(Get(pp, "reporting_cadence")))) < Rank(Trim(Txt(Get(pp, "schedule_cadence"))))) then Decision(NoStr, "did_not_run", Str("cadence_refused: reconciliation requested at " + Trim(Txt(Get(pp, "reporting_cadence"))) + " cadence but the underlying GL supplemental schedule is only produced " + Trim(Txt(Get(pp, "schedule_cadence"))))) else if Get(pp, "gl_closed") == JBool(false) then Decision(NoStr, "did_not_run", Str(NOT_CLOSED_TEXT)) else if (|set i | 0 <= i < |Rows(pp)| && MinorVal(Get(Rows(pp)[i], "gl_figure_minor_units")) != 0 :: i| > 0 && !IsIsoV(Get(pp, "gl_as_of")) && Get(pp, "gl_closed") == JBool(true)) then Decision(NoStr, "ran_stale", Str(STALE_TEXT)) else if |Rows(pp)| == 0 then Decision(Str("auto_pass"), "ran", NoStr) else if |set i | 0 <= i < |Rows(pp)| && !WithinRow(Rows(pp)[i], DefTol(pp)) :: i| > 0 then Decision(Str("review_required"), "ran", NoStr) else Decision(Str("auto_pass"), "ran", NoStr));
  assert o.rejected_inputs == GlobalRejs(pp) + AcctRejsAll(Rows(pp), 0);
  assert o.rationale == [PolVerLine(pp), PolCadLine(pp)] + BranchLines(pp) + [DISCLAIMER_TEXT];
  assert o.note == NOTE_TEXT;
}

// ---- example witnesses ----

function EmptyPolicy(): J
{
  JObj([
    ("reporting_cadence", JStr("monthly")),
    ("schedule_cadence", JStr("monthly")),
    ("gl_closed", JBool(true)),
    ("appendix_schedule_version", JStr("v1")),
    ("appendix_schedule_source", JStr("src")),
    ("as_of", JStr("2026-07-31")),
    ("currency", JStr("USD")),
    ("gl_as_of", JStr("2026-07-31")),
    ("accounts", JArr([]))
  ])
}

function RefusedPolicy(): J
{
  JObj([
    ("reporting_cadence", JStr("daily")),
    ("schedule_cadence", JStr("monthly")),
    ("gl_closed", JBool(true)),
    ("appendix_schedule_version", JStr("v1")),
    ("appendix_schedule_source", JStr("src")),
    ("accounts", JArr([]))
  ])
}

function NotClosedPolicy(): J
{
  JObj([
    ("reporting_cadence", JStr("monthly")),
    ("schedule_cadence", JStr("monthly")),
    ("gl_closed", JBool(false)),
    ("appendix_schedule_version", JStr("v1")),
    ("appendix_schedule_source", JStr("src")),
    ("accounts", JArr([]))
  ])
}

function BlankAccountPolicy(): J
{
  JObj([
    ("accounts", JArr([JObj([])])),
    ("reporting_cadence", JStr("monthly")),
    ("schedule_cadence", JStr("monthly")),
    ("gl_closed", JBool(true)),
    ("appendix_schedule_version", JStr("v1")),
    ("appendix_schedule_source", JStr("src"))
  ])
}

lemma ExampleDefaultPolicy()
  ensures CurOf(JObj([])) == "USD"
  ensures |RejectsOf(JObj([]))| == 5
  ensures DecisionOf(JObj([])) == Decision(Str("auto_pass"), "ran", NoStr)
{
}

lemma ExampleEmptyAccountsRefusal()
  ensures !CadRefused(EmptyPolicy())
{
}

lemma ExampleEmptyAccountsGate()
  ensures |Rows(EmptyPolicy())| == 0
{
}

lemma ExampleEmptyAccountsDecision()
  ensures DecisionOf(EmptyPolicy()) == Decision(Str("auto_pass"), "ran", NoStr)
{
}

lemma ExampleEmptyAccountsRejects()
  ensures RejectsOf(EmptyPolicy()) == []
{
}

lemma ExampleCadenceRefused()
  ensures CadRefused(RefusedPolicy())
  ensures DecisionOf(RefusedPolicy()).execution_state == "did_not_run"
  ensures RejectsOf(RefusedPolicy()) == []
{
}

lemma ExampleGlNotClosed()
  ensures DecisionOf(NotClosedPolicy()).execution_state == "did_not_run"
  ensures RejectsOf(NotClosedPolicy()) == []
{
}

lemma ExampleBlankAccountRows()
  ensures |Rows(BlankAccountPolicy())| == 1
{
}

lemma ExampleBlankAccountCounts()
  ensures BreakCount(BlankAccountPolicy()) == 0
  ensures PlugCount(BlankAccountPolicy()) == 0
{
}

lemma ExampleBlankAccountTolerance()
  ensures DefTol(BlankAccountPolicy()) == 0
{
}

lemma ExampleBlankAccountRecord()
  ensures AcctOutOf(JObj([]), 0, 0) == AcctOut("UNLABELLED-1", 0, 0, 0, "0.00", NoStr, 0, 0, "0.00", true)
{
}

lemma ExampleArrayRawText()
  ensures JsStr(JArr([JNum("5")])) == "5"
  ensures JsType(JArr([JNum("5")])) == "object"
{
}
