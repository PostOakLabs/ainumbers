datatype Tier = TGreen | TYellow | TRed
datatype Dim = Dim(name: seq<char>, score: int, status: seq<char>)
datatype Gap = Gap(dimension: seq<char>, cur: seq<char>, gapText: seq<char>)
datatype Out = Out(
  readiness_tier: Tier, tier_label: seq<char>, total_score: int, max_score: int,
  readiness_pct: int, dimension_scores: seq<Dim>, gaps: seq<Gap>, do_now: seq<seq<char>>,
  adopted_states_note: seq<char>, exam_pilot_note: seq<char>, regulatory_basis: seq<char>,
  table_version: seq<char>, table_source: seq<char>, compliance_flags: seq<seq<char>>
)

function Round0I(v: real): int { (v + 0.5).Floor }

function NameAt(i: int): seq<char>
{
  if i == 0 then "Governance & Accountability"
  else if i == 1 then "Risk Management Framework"
  else if i == 2 then "Data Governance & Bias Monitoring"
  else if i == 3 then "Testing & Validation"
  else if i == 4 then "Transparency & Explainability"
  else if i == 5 then "Complaint & Audit Readiness"
  else ""
}
function StatusOf(s: int): seq<char>
{
  if s == 0 then "NOT_STARTED"
  else if s == 1 then "PLANNING"
  else if s == 2 then "PARTIAL"
  else "IMPLEMENTED"
}
function TotalAt(s: seq<int>, i: int): int
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then 0 else s[i] + TotalAt(s, i + 1)
}
function Total(s: seq<int>): int { TotalAt(s, 0) }
function Pct(total: int): int { Round0I((total as real) * 100.0 / 18.0) }
function TierOf(p: int): Tier
{
  if p >= 78 then TGreen else if p >= 44 then TYellow else TRed
}
function LabelOf(t: Tier): seq<char>
{
  if t == TGreen then "EXAM_READY" else if t == TYellow then "IN_PROGRESS" else "SIGNIFICANT_GAPS"
}
function DimsAt(s: seq<int>, i: int): seq<Dim>
  requires |s| == 6
  requires 0 <= i <= 6
  decreases 6 - i
{
  if i >= 6 then [] else [Dim(NameAt(i), s[i], StatusOf(s[i]))] + DimsAt(s, i + 1)
}
function Dims(s: seq<int>): seq<Dim>
  requires |s| == 6
{ DimsAt(s, 0) }
function GapsAt(ds: seq<Dim>, i: int): seq<Gap>
  requires 0 <= i <= |ds|
  decreases |ds| - i
{
  if i >= |ds| then []
  else (if ds[i].score < 2 then [Gap(ds[i].name, ds[i].status, "Below Partially Implemented — address before market-conduct exam")] else []) +
       GapsAt(ds, i + 1)
}
function Gaps(ds: seq<Dim>): seq<Gap> { GapsAt(ds, 0) }
function DoNow(s: seq<int>, p: int): seq<seq<char>>
  requires |s| == 6
{
  var xs :=
    (if s[0] < 2 then ["Establish AI governance policy with named owner and board-level reporting line (NAIC AIS Bulletin §II.A)."] else []) +
    (if s[2] < 2 then ["Document training data sources and implement bias monitoring program (NAIC AIS Bulletin §II.C)."] else []) +
    (if s[5] < 2 then ["Build exam-ready audit evidence package: model documentation, validation reports, complaint log (NAIC AIS Bulletin §II.F)."] else []) +
    (if p < 44 then ["Engage outside counsel for NAIC AI Model Bulletin gap analysis before market-conduct exam."] else []);
  if |xs| == 0 then ["All dimensions at Partially Implemented or above — focus on documentation and exam-evidence preparation."] else xs
}
function Flags(t: Tier, gs: seq<Gap>): seq<seq<char>>
{
  (if t == TRed then ["SIGNIFICANT_GAPS_EXAM_NOT_READY"] else []) +
  (if t == TYellow then ["IN_PROGRESS_EXAM_RISK"] else []) +
  (if |gs| > 0 then ["READINESS_GAPS_PRESENT"] else [])
}

function AdoptedNote(): seq<char> { "NAIC AI Model Bulletin adopted or substantially adopted by 24+ states as of mid-2026. 12-state market-conduct exam pilot ran Jan-Sep 2026 (verify current adoption status with NAIC and state regulator before relying on this count)." }
function ExamNote(): seq<char> { "12-state market-conduct exam pilot ran Jan-Sep 2026 per NAIC. Verify current exam schedule with your state regulator." }
function Basis(): seq<char> { "NAIC Model Bulletin on the Use of Artificial Intelligence Systems by Insurers (adopted 4 Dec 2023); NAIC Principles on Artificial Intelligence (adopted 14 Aug 2020); NAIC AI Systems Evaluation Tool (exposure draft v4.0, Sep 2025; 12-state pilot, not yet adopted); NAIC Market Regulation Handbook (2024)" }
function TableVersion(): seq<char> { "NAIC-AIS-BULLETIN-2023-R1" }
function TableSource(): seq<char> { "NAIC Model Bulletin on the Use of Artificial Intelligence Systems by Insurers (adopted 4 Dec 2023, naic.org); NAIC AI Systems Evaluation Tool (exposure draft v4.0, Sep 2025; anticipated adoption 2026 Fall National Meeting, naic.org)" }

// Raw input layer.
// RawScore carries the JSON type tag and the String() rendering of one pp score.
// Number conversion, finite classification, rounding and clamping are decided here.
// The driver only builds these pairs and converts outputs back.

datatype RawScore = RawScore(tag: seq<char>, text: seq<char>)

function IsWs(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == (12 as char) || c == (11 as char) ||
  c == (160 as char) || c == (5760 as char) || ((8192 as char) <= c <= (8202 as char)) ||
  c == (8232 as char) || c == (8233 as char) || c == (8239 as char) || c == (8287 as char) ||
  c == (12288 as char) || c == (65279 as char)
}

function TrimWs(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if IsWs(s[0]) then TrimWs(s[1..])
  else if IsWs(s[|s| - 1]) then TrimWs(s[..|s| - 1])
  else s
}

function IsDigit(c: char): bool
{
  '0' <= c <= '9'
}

function IsHex(c: char): bool
{
  '0' <= c <= '9' || 'a' <= c <= 'f' || 'A' <= c <= 'F'
}

function DigitVal(c: char): int
{
  if IsDigit(c) then (c as int) - ('0' as int) else 0
}

function HexVal(c: char): int
{
  if '0' <= c <= '9' then (c as int) - ('0' as int)
  else if 'a' <= c <= 'f' then (c as int) - ('a' as int) + 10
  else if 'A' <= c <= 'F' then (c as int) - ('A' as int) + 10
  else 0
}

lemma DigitValNonneg(c: char)
  ensures 0 <= DigitVal(c)
{
}

lemma HexValNonneg(c: char)
  ensures 0 <= HexVal(c)
{
}

function DigitsToInt(t: seq<char>, i: int, end: int, acc: int): int
  requires 0 <= i <= end <= |t|
  decreases end - i
{
  if i == end then acc else DigitsToInt(t, i + 1, end, acc * 10 + DigitVal(t[i]))
}

lemma DigitsToIntNonneg(t: seq<char>, i: int, end: int, acc: int)
  requires 0 <= i <= end <= |t| && 0 <= acc
  ensures 0 <= DigitsToInt(t, i, end, acc)
  decreases end - i
{
  if i < end {
    DigitValNonneg(t[i]);
    DigitsToIntNonneg(t, i + 1, end, acc * 10 + DigitVal(t[i]));
  }
}

function HexDigitsToInt(t: seq<char>, i: int, end: int, acc: int): int
  requires 0 <= i <= end <= |t|
  decreases end - i
{
  if i == end then acc else HexDigitsToInt(t, i + 1, end, acc * 16 + HexVal(t[i]))
}

function FindChar(t: seq<char>, ch: char, i: int): int
  requires 0 <= i <= |t|
  decreases |t| - i
  ensures 0 <= FindChar(t, ch, i) < |t| || FindChar(t, ch, i) == -1
{
  if i == |t| then -1 else if t[i] == ch then i else FindChar(t, ch, i + 1)
}

function MantValid(t: seq<char>, i: int, seenDot: bool, seenDigit: bool): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then seenDigit
  else if IsDigit(t[i]) then MantValid(t, i + 1, seenDot, true)
  else if t[i] == '.' && !seenDot then MantValid(t, i + 1, true, seenDigit)
  else false
}

function ExpValid(t: seq<char>, i: int, seenDigit: bool): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then seenDigit
  else if IsDigit(t[i]) then ExpValid(t, i + 1, true)
  else false
}

function ExpStart(t: seq<char>): int
  ensures 0 <= ExpStart(t) <= |t|
{
  if |t| > 0 && (t[0] == '+' || t[0] == '-') then 1 else 0
}

function ExpValue(t: seq<char>): int
{
  var start := ExpStart(t);
  var mag := DigitsToInt(t, start, |t|, 0);
  if |t| > 0 && t[0] == '-' then -mag else mag
}

function Pow10(n: nat): int
  decreases n
  ensures 1 <= Pow10(n)
{
  if n == 0 then 1 else 10 * Pow10(n - 1)
}

function ValidDecimalText(s: seq<char>): bool
{
  var t := TrimWs(s);
  if |t| == 0 then true
  else
    var body := if t[0] == '+' || t[0] == '-' then t[1..] else t;
    var e := FindChar(body, 'e', 0);
    var eUp := FindChar(body, 'E', 0);
    var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
    if mark < 0 then MantValid(body, 0, false, false)
    else MantValid(body[..mark], 0, false, false) &&
         mark + 1 < |body| &&
         ExpValid(body[mark + 1..], ExpStart(body[mark + 1..]), false)
}

function HexDigitsValid(t: seq<char>, i: int, seen: bool): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then seen
  else if IsHex(t[i]) then HexDigitsValid(t, i + 1, true)
  else false
}

function ValidHexText(s: seq<char>): bool
{
  var t := TrimWs(s);
  |t| >= 2 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X') && HexDigitsValid(t, 2, false)
}

function DecimalReal(s: seq<char>): real
{
  var t := TrimWs(s);
  if |t| == 0 then 0.0
  else
    var neg := t[0] == '-';
    var body := if t[0] == '+' || t[0] == '-' then t[1..] else t;
    var e := FindChar(body, 'e', 0);
    var eUp := FindChar(body, 'E', 0);
    var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
    var mant := if mark < 0 then body else body[..mark];
    var ex := if mark < 0 then 0 else ExpValue(body[mark + 1..]);
    var dot := FindChar(mant, '.', 0);
    var ip := if dot < 0 then mant else mant[..dot];
    var fp: seq<char> := if dot < 0 then [] else mant[dot + 1..];
    var all := DigitsToInt(ip + fp, 0, |ip| + |fp|, 0);
    var scale := |fp| - ex;
    var mag: real := if scale <= 0 then (all * Pow10((-scale) as nat)) as real
                     else (all as real) / (Pow10(scale as nat) as real);
    if neg then -mag else mag
}

function HexReal(s: seq<char>): real
{
  var t := TrimWs(s);
  if |t| < 2 then 0.0 else HexDigitsToInt(t, 2, |t|, 0) as real
}

// Number() also reads unsigned binary and octal literals.
function RadixOf(c: char): int
{
  if c == 'b' || c == 'B' then 2 else if c == 'o' || c == 'O' then 8 else 0
}

function RadixDigitsValid(t: seq<char>, i: int, base: int): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then true
  else IsDigit(t[i]) && DigitVal(t[i]) < base && RadixDigitsValid(t, i + 1, base)
}

function ValidRadixText(s: seq<char>): bool
{
  var t := TrimWs(s);
  |t| > 2 && t[0] == '0' && RadixOf(t[1]) != 0 && RadixDigitsValid(t, 2, RadixOf(t[1]))
}

function RadixToInt(t: seq<char>, i: int, base: int, acc: int): int
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then acc else RadixToInt(t, i + 1, base, acc * base + DigitVal(t[i]))
}

function RadixReal(s: seq<char>): real
{
  var t := TrimWs(s);
  if |t| < 2 then 0.0 else RadixToInt(t, 2, RadixOf(t[1]), 0) as real
}

function Pow2(n: nat): int
  decreases n
{
  if n == 0 then 1 else 2 * Pow2(n - 1)
}

// Text at or above this magnitude converts to Infinity, which is not finite.
function OverflowAt(): real { (Pow2(1024) - Pow2(970)) as real }

function Finite(v: real): bool { -OverflowAt() < v < OverflowAt() }

function FiniteText(s: seq<char>): bool
{
  var t := TrimWs(s);
  if |t| == 0 then true
  else if t == "NaN" || t == "Infinity" || t == "+Infinity" || t == "-Infinity" then false
  else if ValidHexText(t) then Finite(HexReal(t))
  else if ValidRadixText(t) then Finite(RadixReal(t))
  else ValidDecimalText(t) && Finite(DecimalReal(t))
}

function NumOf(r: RawScore): real
{
  var t := TrimWs(r.text);
  if r.tag == "null" then 0.0
  else if r.tag == "boolean" then (if t == "true" then 1.0 else 0.0)
  else if r.tag == "undefined" then 0.0
  else if |t| == 0 then 0.0
  else if t == "NaN" || t == "Infinity" || t == "+Infinity" || t == "-Infinity" then 0.0
  else if ValidHexText(r.text) then HexReal(r.text)
  else if ValidRadixText(r.text) then RadixReal(r.text)
  else if ValidDecimalText(r.text) then DecimalReal(r.text)
  else 0.0
}

function FiniteRaw(r: RawScore): bool
{
  if r.tag == "undefined" then false
  else if r.tag == "null" || r.tag == "boolean" then true
  else if r.tag == "number" || r.tag == "string" || r.tag == "array" || r.tag == "object" then FiniteText(r.text)
  else false
}

function Clamp03(x: int): int
{
  if x < 0 then 0 else if x > 3 then 3 else x
}

lemma Clamp03Bounds(x: int)
  ensures 0 <= Clamp03(x) <= 3
{
}

function SafeNumRaw(r: RawScore): int
{
  if FiniteRaw(r) then Clamp03(Round0I(NumOf(r))) else 0
}

lemma SafeNumRawBounds(r: RawScore)
  ensures 0 <= SafeNumRaw(r) <= 3
{
  if FiniteRaw(r) {
    Clamp03Bounds(Round0I(NumOf(r)));
  }
}

function RawScores(
  rawG: RawScore, rawR: RawScore, rawD: RawScore,
  rawT: RawScore, rawTr: RawScore, rawA: RawScore
): seq<int>
{
  [SafeNumRaw(rawG), SafeNumRaw(rawR), SafeNumRaw(rawD),
   SafeNumRaw(rawT), SafeNumRaw(rawTr), SafeNumRaw(rawA)]
}

lemma TierEdges()
  ensures TierOf(78) == TGreen && TierOf(77) == TYellow
  ensures TierOf(44) == TYellow && TierOf(43) == TRed
{
}

lemma ClampEdges()
  ensures Clamp03(-1) == 0 && Clamp03(0) == 0
  ensures Clamp03(3) == 3 && Clamp03(4) == 3
{
}

method TwinCompute(
  rawG: RawScore, rawR: RawScore, rawD: RawScore,
  rawT: RawScore, rawTr: RawScore, rawA: RawScore
) returns (o: Out)
  // SPEC R1
  ensures o.dimension_scores == Dims(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA))
  // SPEC R2
  ensures o.total_score == Total(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA))
  // SPEC R2
  ensures o.max_score == 18
  // SPEC R3
  ensures o.readiness_pct == Pct(Total(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA)))
  // SPEC R4
  ensures o.readiness_tier == TierOf(Pct(Total(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA))))
  // SPEC R5
  ensures o.tier_label == LabelOf(TierOf(Pct(Total(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA)))))
  // SPEC R6
  ensures o.gaps == Gaps(Dims(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA)))
  // SPEC R7-R8
  ensures o.do_now == DoNow(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA), Pct(Total(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA))))
  // SPEC R9
  ensures o.compliance_flags == Flags(TierOf(Pct(Total(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA)))), Gaps(Dims(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA))))
  // SPEC R10
  ensures o.adopted_states_note == AdoptedNote()
  // SPEC R10
  ensures o.exam_pilot_note == ExamNote()
  // SPEC R10
  ensures o.regulatory_basis == Basis()
  // SPEC R10
  ensures o.table_version == TableVersion()
  // SPEC R10
  ensures o.table_source == TableSource()
{
  var s := RawScores(rawG, rawR, rawD, rawT, rawTr, rawA);
  var ds := Dims(s);
  var gs := Gaps(ds);
  var total := Total(s);
  var p := Pct(total);
  var t := TierOf(p);
  o := Out(t, LabelOf(t), total, 18, p, ds, gs, DoNow(s, p),
           AdoptedNote(), ExamNote(), Basis(), TableVersion(), TableSource(), Flags(t, gs));
}

method AssertSpec(
  rawG: RawScore, rawR: RawScore, rawD: RawScore,
  rawT: RawScore, rawTr: RawScore, rawA: RawScore
)
{
  var o := TwinCompute(rawG, rawR, rawD, rawT, rawTr, rawA);
  assert o.dimension_scores == Dims(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA));
  assert o.total_score == Total(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA));
  assert o.max_score == 18;
  assert o.readiness_pct == Pct(Total(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA)));
  assert o.readiness_tier == TierOf(Pct(Total(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA))));
  assert o.tier_label == LabelOf(TierOf(Pct(Total(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA)))));
  assert o.gaps == Gaps(Dims(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA)));
  assert o.do_now == DoNow(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA), Pct(Total(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA))));
  assert o.compliance_flags == Flags(TierOf(Pct(Total(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA)))), Gaps(Dims(RawScores(rawG, rawR, rawD, rawT, rawTr, rawA))));
  assert o.adopted_states_note == AdoptedNote();
  assert o.exam_pilot_note == ExamNote();
  assert o.regulatory_basis == Basis();
  assert o.table_version == TableVersion();
  assert o.table_source == TableSource();
}
