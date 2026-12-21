// Target: art-541-best-execution-recompute
// Exact-rational twin. map/filter/reduce are recursive functions over seq.
// The 5,000-fill ceiling is a driver boolean; fixture seqs are length 0-3.

datatype OptR = NoneR | SomeR(v: real)
datatype OptB = NoB | SomeB(v: bool)
datatype SideT = NoSide | Buy | Sell
datatype Reason = InvalidSideR | InvalidExecR | MissingAskR | MissingBidR
datatype OptReason = NoReason | SomeReason(r: Reason)
datatype FillIn = FillIn(side: SideT, exec: OptR, bid: OptR, ask: OptR, qty: real)
datatype FillOut = FillOut(index: int, side: SideT, exec: OptR, bid: OptR, ask: OptR,
                           qty: real, improvement: OptR, at_or_better: OptB, reason: OptReason)
datatype Flag = NoFills | Truncated | SomeRejected | AllScoredAtOrBetter | SomeScoredWorseThanNbbo
datatype Out = Out(fills: seq<FillOut>, fill_count: int, scored_count: int,
                   rejected_count: int, pct_at_or_better: OptR, avg_price_improvement_bps: OptR,
                   fill_set_ceiling: int, fill_set_truncated: bool,
                   rules_version: seq<char>, flags: seq<Flag>)

function Round2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }
function OptRound(o: OptR): OptR { match o { case NoneR => NoneR case SomeR(v) => SomeR(Round2(v)) } }
function Val(o: OptR): real { match o { case NoneR => 0.0 case SomeR(v) => v } }
function NonPos(o: OptR): bool { match o { case NoneR => true case SomeR(v) => v <= 0.0 } }

function ImpBuy(e: real, ask: real): real
  requires ask > 0.0
{ (ask - e) / ask * 10000.0 }

function ImpSell(e: real, bid: real): real
  requires bid > 0.0
{ (e - bid) / bid * 10000.0 }

predicate ImpValid(f: FillIn)
{
  (f.side == Buy && !NonPos(f.ask)) || (f.side == Sell && !NonPos(f.bid))
}

function RawImpOf(f: FillIn): real
  requires ImpValid(f)
{
  if f.side == Buy then ImpBuy(Val(f.exec), Val(f.ask)) else ImpSell(Val(f.exec), Val(f.bid))
}

function FillResultOf(f: FillIn, idx: int): FillOut
{
  if f.side == NoSide then
    FillOut(idx, f.side, OptRound(f.exec), OptRound(f.bid), OptRound(f.ask), Round2(f.qty),
            NoneR, NoB, SomeReason(InvalidSideR))
  else if NonPos(f.exec) then
    FillOut(idx, f.side, OptRound(f.exec), OptRound(f.bid), OptRound(f.ask), Round2(f.qty),
            NoneR, NoB, SomeReason(InvalidExecR))
  else if f.side == Buy && NonPos(f.ask) then
    FillOut(idx, f.side, OptRound(f.exec), OptRound(f.bid), OptRound(f.ask), Round2(f.qty),
            NoneR, NoB, SomeReason(MissingAskR))
  else if f.side == Sell && NonPos(f.bid) then
    FillOut(idx, f.side, OptRound(f.exec), OptRound(f.bid), OptRound(f.ask), Round2(f.qty),
            NoneR, NoB, SomeReason(MissingBidR))
  else
    var raw := RawImpOf(f);
    FillOut(idx, f.side, OptRound(f.exec), OptRound(f.bid), OptRound(f.ask), Round2(f.qty),
            SomeR(Round2(raw)), SomeB(raw >= 0.0), NoReason)
}

function FillResults(fs: seq<FillIn>, i: int): seq<FillOut>
  decreases |fs| - i
{
  if i < 0 || i >= |fs| then [] else [FillResultOf(fs[i], i)] + FillResults(fs, i + 1)
}

function Scored(rs: seq<FillOut>, i: int): seq<FillOut>
  decreases |rs| - i
{
  if i < 0 || i >= |rs| then []
  else (if rs[i].improvement == NoneR then [] else [rs[i]]) + Scored(rs, i + 1)
}

function AtCount(rs: seq<FillOut>, i: int): int
  decreases |rs| - i
{
  if i < 0 || i >= |rs| then 0
  else (if rs[i].at_or_better == SomeB(true) then 1 else 0) + AtCount(rs, i + 1)
}

function ImpSum(rs: seq<FillOut>, i: int): real
  decreases |rs| - i
{
  if i < 0 || i >= |rs| then 0.0 else Val(rs[i].improvement) + ImpSum(rs, i + 1)
}

function FlagsOf(n: int, scoredN: int, rejectedN: int, pct: OptR, truncated: bool): seq<Flag>
{
  (if n == 0 then [NoFills] else []) +
  (if truncated then [Truncated] else []) +
  (if rejectedN > 0 then [SomeRejected] else []) +
  (if scoredN > 0 then (if Val(pct) >= 100.0 then [AllScoredAtOrBetter] else [SomeScoredWorseThanNbbo]) else [])
}

method TwinCompute(fills: seq<FillIn>, truncated: bool) returns (o: Out)
  ensures o.fills == FillResults(fills, 0) // R1
  ensures o.fill_count == |fills| // R2
  ensures o.scored_count == |Scored(FillResults(fills, 0), 0)| // R2
  ensures o.rejected_count == |fills| - |Scored(FillResults(fills, 0), 0)| // R2
  ensures o.pct_at_or_better == (if |Scored(FillResults(fills, 0), 0)| > 0 then SomeR(Round2((AtCount(FillResults(fills, 0), 0) as real) / (|Scored(FillResults(fills, 0), 0)| as real) * 100.0)) else NoneR) // R3
  ensures o.avg_price_improvement_bps == (if |Scored(FillResults(fills, 0), 0)| > 0 then SomeR(Round2(ImpSum(FillResults(fills, 0), 0) / (|Scored(FillResults(fills, 0), 0)| as real))) else NoneR) // R3
  ensures o.fill_set_ceiling == 5000 && o.fill_set_truncated == truncated && o.rules_version == "best-execution-nbbo-recompute-2026.1" // R4
  ensures o.flags == FlagsOf(|fills|, |Scored(FillResults(fills, 0), 0)|, |fills| - |Scored(FillResults(fills, 0), 0)|, o.pct_at_or_better, truncated) // R4
{
  var results := FillResults(fills, 0);
  var scored := Scored(results, 0);
  var sn := |scored|;
  var pct: OptR := if sn > 0 then SomeR(Round2((AtCount(results, 0) as real) / (sn as real) * 100.0)) else NoneR;
  var avg: OptR := if sn > 0 then SomeR(Round2(ImpSum(results, 0) / (sn as real))) else NoneR;
  var flags := FlagsOf(|fills|, sn, |fills| - sn, pct, truncated);
  o := Out(results, |fills|, sn, |fills| - sn, pct, avg, 5000, truncated,
           "best-execution-nbbo-recompute-2026.1", flags);
}

// Consumer: verbatim mirrors of every TwinCompute postcondition.
method TwinPostconditionConsumer(fills: seq<FillIn>, truncated: bool)
{
  var o := TwinCompute(fills, truncated);
  assert o.fills == FillResults(fills, 0); // R1
  assert o.fill_count == |fills|; // R2
  assert o.scored_count == |Scored(FillResults(fills, 0), 0)|; // R2
  assert o.rejected_count == |fills| - |Scored(FillResults(fills, 0), 0)|; // R2
  assert o.pct_at_or_better == (if |Scored(FillResults(fills, 0), 0)| > 0 then SomeR(Round2((AtCount(FillResults(fills, 0), 0) as real) / (|Scored(FillResults(fills, 0), 0)| as real) * 100.0)) else NoneR); // R3
  assert o.avg_price_improvement_bps == (if |Scored(FillResults(fills, 0), 0)| > 0 then SomeR(Round2(ImpSum(FillResults(fills, 0), 0) / (|Scored(FillResults(fills, 0), 0)| as real))) else NoneR); // R3
  assert o.fill_set_ceiling == 5000 && o.fill_set_truncated == truncated && o.rules_version == "best-execution-nbbo-recompute-2026.1"; // R4
  assert o.flags == FlagsOf(|fills|, |Scored(FillResults(fills, 0), 0)|, |fills| - |Scored(FillResults(fills, 0), 0)|, o.pct_at_or_better, truncated); // R4
}

// Additive raw-input repair. Every declaration below is new. The kernel's
// Number() coercion, SIDES membership, 5,000-fill ceiling and quantity clamp
// are decided here. The driver only supplies JSON type tags and text.

datatype RawNum = RawNum(tag: seq<char>, text: seq<char>)
datatype RawFill = RawFill(side: seq<char>, exec: RawNum, bid: RawNum, ask: RawNum, qty: RawNum)
datatype RawFills = RawFills(tag: seq<char>, items: seq<RawFill>)

function isWs(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == (12 as char) || c == (11 as char)
}

function isDigit(c: char): bool
{
  '0' <= c <= '9'
}

function trimWs(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if isWs(s[0]) then trimWs(s[1..])
  else if isWs(s[|s| - 1]) then trimWs(s[..|s| - 1])
  else s
}

function digitVal(c: char): int
{
  if '0' <= c <= '9' then (c as int) - ('0' as int) else 0
}

lemma DigitValNonneg(c: char)
  ensures 0 <= digitVal(c)
{
}

function digitsToInt(t: seq<char>, i: int, end: int, acc: int): int
  requires 0 <= i <= end <= |t|
  decreases end - i
{
  if i == end then acc else digitsToInt(t, i + 1, end, acc * 10 + digitVal(t[i]))
}

lemma DigitsToIntNonneg(t: seq<char>, i: int, end: int, acc: int)
  requires 0 <= i <= end <= |t| && 0 <= acc
  ensures 0 <= digitsToInt(t, i, end, acc)
  decreases end - i
{
  if i < end {
    DigitValNonneg(t[i]);
    DigitsToIntNonneg(t, i + 1, end, acc * 10 + digitVal(t[i]));
  }
}

function digitsToReal(t: seq<char>, i: int, end: int, acc: real): real
  requires 0 <= i <= end <= |t|
  decreases end - i
{
  if i == end then acc else digitsToReal(t, i + 1, end, acc * 10.0 + (digitVal(t[i]) as real))
}

function allDigits(t: seq<char>, i: int): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then true else isDigit(t[i]) && allDigits(t, i + 1)
}

function findMarker(t: seq<char>, marker: char, i: int): int
  requires 0 <= i <= |t|
  decreases |t| - i
  ensures 0 <= findMarker(t, marker, i) < |t| || findMarker(t, marker, i) == -1
{
  if i == |t| then -1
  else if t[i] == marker then i
  else findMarker(t, marker, i + 1)
}

function mantDigits(m: seq<char>, i: int, seenDot: bool, seenDigit: bool): bool
  requires 0 <= i <= |m|
  decreases |m| - i
{
  if i == |m| then seenDigit
  else if isDigit(m[i]) then mantDigits(m, i + 1, seenDot, true)
  else if m[i] == '.' && !seenDot then mantDigits(m, i + 1, true, seenDigit)
  else false
}

function validMantissa(m: seq<char>): bool
{
  if |m| == 0 then false
  else if m[0] == '+' || m[0] == '-' then mantDigits(m, 1, false, false)
  else mantDigits(m, 0, false, false)
}

function validExponent(e: seq<char>): bool
{
  if |e| == 0 then false
  else if e[0] == '+' || e[0] == '-' then |e| > 1 && allDigits(e, 1)
  else allDigits(e, 0)
}

function expValue(e: seq<char>): int
{
  var start := if |e| > 0 && (e[0] == '+' || e[0] == '-') then 1 else 0;
  var mag := digitsToInt(e, start, |e|, 0);
  if |e| > 0 && e[0] == '-' then -mag else mag
}

function pow10(n: nat): real
  decreases n
  ensures 1.0 <= pow10(n)
{
  if n == 0 then 1.0 else pow10(n - 1) * 10.0
}

function scale10(k: int): real
{
  if k >= 0 then pow10(k as nat) else 1.0 / pow10((-k) as nat)
}

function mantissaValue(m: seq<char>): real
{
  var neg := |m| > 0 && m[0] == '-';
  var body := if |m| > 0 && (m[0] == '+' || m[0] == '-') then m[1..] else m;
  var dot := findMarker(body, '.', 0);
  var ip := if dot < 0 then body else body[..dot];
  var fp: seq<char> := if dot < 0 then [] else body[dot + 1..];
  var v := digitsToReal(ip, 0, |ip|, 0.0) + digitsToReal(fp, 0, |fp|, 0.0) / pow10(|fp|);
  if neg then -v else v
}

function finiteDecimal(t: seq<char>): bool
{
  var e := findMarker(t, 'e', 0);
  var eUp := findMarker(t, 'E', 0);
  var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
  if mark < 0 then validMantissa(t)
  else validMantissa(t[..mark]) && mark + 1 < |t| && validExponent(t[mark + 1..]) && -308 <= expValue(t[mark + 1..]) <= 308
}

function decimalValue(t: seq<char>): real
{
  var e := findMarker(t, 'e', 0);
  var eUp := findMarker(t, 'E', 0);
  var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
  if mark < 0 then mantissaValue(t)
  else mantissaValue(t[..mark]) * scale10(expValue(t[mark + 1..]))
}

function numericFinite(t: seq<char>): bool
{
  var s := trimWs(t);
  s == "" || finiteDecimal(s)
}

function numericValue(t: seq<char>): real
{
  var s := trimWs(t);
  decimalValue(s)
}

function rawFinite(r: RawNum): bool
{
  if r.tag == "undefined" then false
  else if r.tag == "null" then true
  else if r.tag == "boolean" then true
  else if r.tag == "number" then numericFinite(r.text)
  else if r.tag == "string" then numericFinite(r.text)
  else false
}

function rawValue(r: RawNum): real
{
  if r.tag == "null" then 0.0
  else if r.tag == "boolean" then (if r.text == "true" then 1.0 else 0.0)
  else numericValue(r.text)
}

function safeOpt(r: RawNum): OptR
{
  if rawFinite(r) then SomeR(rawValue(r)) else NoneR
}

function qtyOf(r: RawNum): real
{
  if rawFinite(r) then (if rawValue(r) < 0.0 then 0.0 else rawValue(r)) else 0.0
}

function sideOf(t: seq<char>): SideT
{
  if t == "buy" then Buy else if t == "sell" then Sell else NoSide
}

function classify(r: RawFill): FillIn
{
  FillIn(sideOf(r.side), safeOpt(r.exec), safeOpt(r.bid), safeOpt(r.ask), qtyOf(r.qty))
}

function fillsOf(r: RawFills): seq<RawFill>
{
  if r.tag == "array" then r.items else []
}

function rawTruncated(r: RawFills): bool
{
  |fillsOf(r)| > 5000
}

function ceilingFills(r: RawFills): seq<RawFill>
{
  var fs := fillsOf(r);
  if |fs| <= 5000 then fs else fs[..5000]
}

function classifyFrom(fs: seq<RawFill>, i: int): seq<FillIn>
  requires 0 <= i <= |fs|
  decreases |fs| - i
{
  if i == |fs| then [] else [classify(fs[i])] + classifyFrom(fs, i + 1)
}

lemma ClassifyFromLen(fs: seq<RawFill>, i: int)
  requires 0 <= i <= |fs|
  ensures |classifyFrom(fs, i)| == |fs| - i
  decreases |fs| - i
{
  if i < |fs| {
    ClassifyFromLen(fs, i + 1);
  }
}

function classified(r: RawFills): seq<FillIn>
{
  var fs := ceilingFills(r);
  classifyFrom(fs, 0)
}

function repeatFill(n: nat, f: RawFill): seq<RawFill>
  decreases n
{
  if n == 0 then [] else [f] + repeatFill(n - 1, f)
}

lemma RepeatFillLen(n: nat, f: RawFill)
  ensures |repeatFill(n, f)| == n
  decreases n
{
  if n > 0 {
    RepeatFillLen(n - 1, f);
  }
}

function sampleFill(): RawFill
{
  RawFill("buy", RawNum("number", "100"), RawNum("number", "99"), RawNum("number", "110"), RawNum("number", "10"))
}


lemma CeilingBridge()
  ensures !rawTruncated(RawFills("array", repeatFill(5000, sampleFill())))
  ensures |ceilingFills(RawFills("array", repeatFill(5000, sampleFill())))| == 5000
  ensures rawTruncated(RawFills("array", repeatFill(5001, sampleFill())))
  ensures |ceilingFills(RawFills("array", repeatFill(5001, sampleFill())))| == 5000
  ensures fillsOf(RawFills("null", [])) == []
  ensures !rawTruncated(RawFills("null", []))
{
  RepeatFillLen(5000, sampleFill());
  RepeatFillLen(5001, sampleFill());
}

method RawHelperConsumer()
{
  DigitValNonneg('7');
  assert 0 <= digitVal('7');
  DigitsToIntNonneg("25", 0, 2, 0);
  assert 0 <= digitsToInt("25", 0, 2, 0);
  assert sideOf("buy") == Buy;
  assert !rawFinite(RawNum("number", "NaN"));
  assert safeOpt(RawNum("number", "NaN")) == NoneR;
  assert qtyOf(RawNum("number", "-3")) == 0.0;
  CeilingBridge();
  assert rawTruncated(RawFills("array", repeatFill(5001, sampleFill())));
  assert |ceilingFills(RawFills("array", repeatFill(5001, sampleFill())))| == 5000;
  ClassifyFromLen(ceilingFills(RawFills("array", [sampleFill()])), 0);
  assert |classified(RawFills("array", [sampleFill()]))| == 1;
}

method TwinComputeRaw(rawFills: RawFills) returns (o: Out)
  // SPEC R1
  ensures o.fills == FillResults(classified(rawFills), 0)
  // SPEC R2
  ensures o.fill_count == |ceilingFills(rawFills)|
  // SPEC R2
  ensures o.scored_count == |Scored(FillResults(classified(rawFills), 0), 0)|
  // SPEC R2
  ensures o.rejected_count == |ceilingFills(rawFills)| - |Scored(FillResults(classified(rawFills), 0), 0)|
  // SPEC R3
  ensures o.pct_at_or_better == (if |Scored(FillResults(classified(rawFills), 0), 0)| > 0 then SomeR(Round2((AtCount(FillResults(classified(rawFills), 0), 0) as real) / (|Scored(FillResults(classified(rawFills), 0), 0)| as real) * 100.0)) else NoneR)
  // SPEC R3
  ensures o.avg_price_improvement_bps == (if |Scored(FillResults(classified(rawFills), 0), 0)| > 0 then SomeR(Round2(ImpSum(FillResults(classified(rawFills), 0), 0) / (|Scored(FillResults(classified(rawFills), 0), 0)| as real))) else NoneR)
  // SPEC R4
  ensures o.fill_set_ceiling == 5000 && o.fill_set_truncated == rawTruncated(rawFills) && o.rules_version == "best-execution-nbbo-recompute-2026.1"
  // SPEC R5
  ensures o.flags == FlagsOf(|ceilingFills(rawFills)|, |Scored(FillResults(classified(rawFills), 0), 0)|, |ceilingFills(rawFills)| - |Scored(FillResults(classified(rawFills), 0), 0)|, o.pct_at_or_better, rawTruncated(rawFills))
{
  var fs := classified(rawFills);
  var tr := rawTruncated(rawFills);
  ClassifyFromLen(ceilingFills(rawFills), 0);
  o := TwinCompute(fs, tr);
}

// Consumer: verbatim mirrors of every TwinComputeRaw postcondition.
method RawPostconditionConsumer(rawFills: RawFills)
{
  var o := TwinComputeRaw(rawFills);
  assert o.fills == FillResults(classified(rawFills), 0); // SPEC R1
  assert o.fill_count == |ceilingFills(rawFills)|; // SPEC R2
  assert o.scored_count == |Scored(FillResults(classified(rawFills), 0), 0)|; // SPEC R2
  assert o.rejected_count == |ceilingFills(rawFills)| - |Scored(FillResults(classified(rawFills), 0), 0)|; // SPEC R2
  assert o.pct_at_or_better == (if |Scored(FillResults(classified(rawFills), 0), 0)| > 0 then SomeR(Round2((AtCount(FillResults(classified(rawFills), 0), 0) as real) / (|Scored(FillResults(classified(rawFills), 0), 0)| as real) * 100.0)) else NoneR); // SPEC R3
  assert o.avg_price_improvement_bps == (if |Scored(FillResults(classified(rawFills), 0), 0)| > 0 then SomeR(Round2(ImpSum(FillResults(classified(rawFills), 0), 0) / (|Scored(FillResults(classified(rawFills), 0), 0)| as real))) else NoneR); // SPEC R3
  assert o.fill_set_ceiling == 5000 && o.fill_set_truncated == rawTruncated(rawFills) && o.rules_version == "best-execution-nbbo-recompute-2026.1"; // SPEC R4
  assert o.flags == FlagsOf(|ceilingFills(rawFills)|, |Scored(FillResults(classified(rawFills), 0), 0)|, |ceilingFills(rawFills)| - |Scored(FillResults(classified(rawFills), 0), 0)|, o.pct_at_or_better, rawTruncated(rawFills)); // SPEC R5
}

