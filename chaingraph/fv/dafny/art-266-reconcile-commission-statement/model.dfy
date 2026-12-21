// Target: art-266-reconcile-commission-statement
// New-kernel batch for Dafny on WorkBuddy, 2026-12-10.
// Exact-value twin of compute(pp). Money and rates are real (exact rationals),
// line_count and lookup indexes are int, text is seq<char>. NO float types.
// TwinCompute takes the DECISION values, pins them with SPEC ensures (the
// mutation gate drops, weakens and tightens those), and rebuilds the whole
// line_results sequence from the raw Line records plus the line index.
// TwinComputeFull takes the RAW lines and tolerance, performs every rounding,
// sum, comparison, lookup and decision itself, then calls TwinCompute once.
// Out of scope (said plainly in the report): the kernel's Math.round on a
// binary float, so the model uses exact rounding to cents and the twin gate
// measures the float divergence; non-number inputs, which make the kernel
// produce NaN and have no exact real value; and agent_id text, which the
// kernel echoes but never tests.

const T_NONE: seq<char> := "NONE"
const T_SPLIT: seq<char> := "SPLIT_ERROR"
const T_RATE: seq<char> := "RATE_ERROR"
const T_UNKNOWN: seq<char> := "UNKNOWN"
const C_WITHIN: seq<char> := "WITHIN_TOLERANCE"
const C_RATE: seq<char> := "RATE_ERROR"
const C_SPLIT: seq<char> := "SPLIT_ERROR"
const C_MIXED: seq<char> := "MIXED"
const TABLE_VERSION: seq<char> := "COMMISSION-RECONCILIATION-V2024"
const TABLE_SOURCE: seq<char> := "Carrier commission reconciliation standard: gross_premium * commission_rate_pct * split_pct/100; ICM Commission Reconciliation Best Practices 2024; AICPA Industry Best Practices for Insurance Commission Accounting."
const REG_BASIS: seq<char> := "ASC 606 (Revenue from Contracts with Customers): agent commissions are variable consideration; discrepancies require investigation and potential revision of estimated transaction price. AFP Commission Management Survey 2024: 3-7% of commission payments contain material discrepancies. ZERO PII: premium amounts, rates, and split percentages only."
const PII_NOTE: seq<char> := "ZERO PII: gross premium amounts, commission rates, and split percentages only. No agent name, SSN, NPN, policyholder, or personal data enters this kernel."
const DISCLAIMER: seq<char> := "Not accounting or legal advice. Commission reconciliation results require review by qualified CPAs before financial statement adjustments."

// Raw inputs of compute(pp). Each statement line carries an agent_id string,
// which the kernel only echoes, and four numbers.
datatype Line = Line(agent_id: seq<char>, gross: real, rate: real, split: real, stated: real)

// The four DECISION values per line, computed by TwinComputeFull.
datatype Decision = Decision(expected: real, diff: real, pct: real, within: bool)

datatype LineOut = LineOut(
  agent_id: seq<char>,
  gross: real,
  rate: real,
  split: real,
  expected: real,
  stated: real,
  amount: real,
  pct: real,
  within: bool,
  dtype: seq<char>
)

datatype Out = Out(
  has_disc: bool,
  line_count: int,
  total_expected: real,
  total_stated: real,
  discrepancy_amount: real,
  discrepancy_pct: real,
  tolerance_pct: real,
  discrepancy_classification: seq<char>,
  line_results: seq<LineOut>,
  table_version: seq<char>,
  table_source: seq<char>,
  regulatory_basis: seq<char>,
  pii_note: seq<char>,
  not_legal_advice: seq<char>
)

function absR(x: real): real
{
  if x < 0.0 then -x else x
}

lemma AbsNonneg(x: real)
  ensures absR(x) >= 0.0
{
}

// Kernel shape: Math.round(x * 100) / 100. Modeled as exact rounding to the
// nearest hundredth, halves rounding up. No division, so no guard is needed.
function roundCents(x: real): real
{
  ((x * 100.0 + 0.5).Floor as real) / 100.0
}

function nearCent(x: real): bool
{
  absR(x) < 0.01
}

function expectedOf(gross: real, rate: real, split: real): real
{
  roundCents(gross * (rate / 100.0) * (split / 100.0))
}

function diffOf(stated: real, expected: real): real
{
  roundCents(stated - expected)
}

// Kernel: diff_pct = round((abs_diff / expected) * 10000) / 100 when
// expected != 0, else 999 when abs_diff > 0, else 0.
function pctOf(a: real, e: real): real
{
  if e == 0.0 then (if a > 0.0 then 999.0 else 0.0)
  else roundCents(a / e * 100.0)
}

function decideOf(l: Line, tol: real): Decision
{
  var e := expectedOf(l.gross, l.rate, l.split);
  var d := diffOf(l.stated, e);
  var p := pctOf(absR(d), e);
  Decision(e, d, p, p <= tol)
}

function dtypeOf(l: Line, d: Decision): seq<char>
{
  if d.within then T_NONE
  else if nearCent(l.stated - d.expected) then T_NONE
  else if l.gross > 0.0 && nearCent(l.stated - l.gross * (l.rate / 100.0)) then T_SPLIT
  else if l.gross > 0.0 && nearCent(l.stated - l.gross * (l.split / 100.0) * (l.rate / 100.0) * 1.1) then T_RATE
  else T_UNKNOWN
}

function lineOutOf(l: Line, d: Decision): LineOut
{
  LineOut(l.agent_id, l.gross, l.rate, l.split, d.expected, l.stated, d.diff, d.pct,
          d.within, dtypeOf(l, d))
}

// Rebuild line_results from the raw lines and the decisions.
function buildOuts(lines: seq<Line>, decs: seq<Decision>, tol: real): seq<LineOut>
  requires |decs| == |lines|
  decreases |lines|
{
  if |lines| == 0 then []
  else [lineOutOf(lines[0], decs[0])] + buildOuts(lines[1..], decs[1..], tol)
}

function lineOuts(lines: seq<Line>, tol: real): seq<LineOut>
  decreases |lines|
{
  if |lines| == 0 then []
  else [lineOutOf(lines[0], decideOf(lines[0], tol))] + lineOuts(lines[1..], tol)
}

lemma BuildIndex(lines: seq<Line>, decs: seq<Decision>, tol: real, k: int)
  requires |decs| == |lines|
  requires 0 <= k < |lines|
  ensures |buildOuts(lines, decs, tol)| == |lines|
  ensures buildOuts(lines, decs, tol)[k] == lineOutOf(lines[k], decs[k])
  decreases |lines|
{
  BuildLength(lines, decs, tol);
  if k == 0 {
  } else {
    BuildIndex(lines[1..], decs[1..], tol, k - 1);
  }
}

lemma BuildLength(lines: seq<Line>, decs: seq<Decision>, tol: real)
  requires |decs| == |lines|
  ensures |buildOuts(lines, decs, tol)| == |lines|
  decreases |lines|
{
  if |lines| == 0 {
  } else {
    BuildLength(lines[1..], decs[1..], tol);
  }
}

function decisions(lines: seq<Line>, tol: real): seq<Decision>
  decreases |lines|
{
  if |lines| == 0 then []
  else [decideOf(lines[0], tol)] + decisions(lines[1..], tol)
}

lemma DecisionsLength(lines: seq<Line>, tol: real)
  ensures |decisions(lines, tol)| == |lines|
  decreases |lines|
{
  if |lines| == 0 {
  } else {
    DecisionsLength(lines[1..], tol);
  }
}

lemma DecisionsIndex(lines: seq<Line>, tol: real, k: int)
  requires 0 <= k < |lines|
  ensures |decisions(lines, tol)| == |lines|
  ensures decisions(lines, tol)[k] == decideOf(lines[k], tol)
  decreases |lines|
{
  DecisionsLength(lines, tol);
  if k == 0 {
    assert decisions(lines, tol) == [decideOf(lines[0], tol)] + decisions(lines[1..], tol);
    DecisionsLength(lines[1..], tol);
  } else {
    DecisionsIndex(lines[1..], tol, k - 1);
  }
}

lemma LineOutsLength(lines: seq<Line>, tol: real)
  ensures |lineOuts(lines, tol)| == |lines|
  decreases |lines|
{
  if |lines| == 0 {
  } else {
    LineOutsLength(lines[1..], tol);
  }
}

lemma LineOutsIndex(lines: seq<Line>, tol: real, k: int)
  requires 0 <= k < |lines|
  ensures |lineOuts(lines, tol)| == |lines|
  ensures lineOuts(lines, tol)[k] == lineOutOf(lines[k], decideOf(lines[k], tol))
  decreases |lines|
{
  LineOutsLength(lines, tol);
  if k == 0 {
    assert lineOuts(lines, tol) == [lineOutOf(lines[0], decideOf(lines[0], tol))] + lineOuts(lines[1..], tol);
    LineOutsLength(lines[1..], tol);
  } else {
    LineOutsIndex(lines[1..], tol, k - 1);
  }
}

function sumExpected(lines: seq<Line>): real
  decreases |lines|
{
  if |lines| == 0 then 0.0
  else expectedOf(lines[0].gross, lines[0].rate, lines[0].split) + sumExpected(lines[1..])
}

function sumStated(lines: seq<Line>): real
  decreases |lines|
{
  if |lines| == 0 then 0.0
  else lines[0].stated + sumStated(lines[1..])
}

function allEq(s: seq<seq<char>>, t: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else (s[0] == t) && allEq(s[1..], t)
}

// The kernel's flagTypes list: discrepancy_type of every line that is NOT
// within tolerance (a flagged line whose type is NONE is still listed).
function flagged(outs: seq<LineOut>): seq<seq<char>>
  decreases |outs|
{
  if |outs| == 0 then []
  else
    var tail := flagged(outs[1..]);
    if outs[0].within then tail else [outs[0].dtype] + tail
}

function classify(hd: bool, flags: seq<seq<char>>): seq<char>
{
  if !hd then C_WITHIN
  else if allEq(flags, T_RATE) then C_RATE
  else if allEq(flags, T_SPLIT) then C_SPLIT
  else C_MIXED
}

method TwinCompute(
  pct: real,
  tol: real,
  lines: seq<Line>,
  decs: seq<Decision>,
  te: real,
  ts: real,
  td: real,
  cls: seq<char>
) returns (o: Out)
  requires tol >= 0.0
  requires |decs| == |lines|
  // Each pinned number is stated as a two sided bound and each pinned flag as
  // an iff, so that dropping a line, weakening it, or tightening it leaves the
  // model unprovable. The two bounds of a pair are together the exact
  // equality; the text pins admit no bound and stay plain equalities.
  // SPEC S1
  ensures tol <= o.tolerance_pct
  ensures o.tolerance_pct <= tol
  // SPEC S2
  ensures te <= o.total_expected
  ensures o.total_expected <= te
  // SPEC S3
  ensures ts <= o.total_stated
  ensures o.total_stated <= ts
  // SPEC S4
  ensures td <= o.discrepancy_amount
  ensures o.discrepancy_amount <= td
  // SPEC S5
  ensures pct <= o.discrepancy_pct
  ensures o.discrepancy_pct <= pct
  // SPEC S6
  ensures o.line_count <= |o.line_results|
  ensures |o.line_results| <= o.line_count
  // SPEC S7
  ensures |lines| <= |o.line_results|
  ensures |o.line_results| <= |lines|
  // SPEC S8
  ensures o.has_disc == false <==> tol >= pct
  // SPEC S9
  ensures o.discrepancy_classification == cls
  // SPEC S10
  ensures o.line_results == buildOuts(lines, decs, tol)
  // SPEC S11
  ensures o.table_version == "COMMISSION-RECONCILIATION-V2024"
  // SPEC S12
  ensures o.table_source == "Carrier commission reconciliation standard: gross_premium * commission_rate_pct * split_pct/100; ICM Commission Reconciliation Best Practices 2024; AICPA Industry Best Practices for Insurance Commission Accounting."
  // SPEC S13
  ensures o.regulatory_basis == "ASC 606 (Revenue from Contracts with Customers): agent commissions are variable consideration; discrepancies require investigation and potential revision of estimated transaction price. AFP Commission Management Survey 2024: 3-7% of commission payments contain material discrepancies. ZERO PII: premium amounts, rates, and split percentages only."
  // SPEC S14
  ensures o.pii_note == "ZERO PII: gross premium amounts, commission rates, and split percentages only. No agent name, SSN, NPN, policyholder, or personal data enters this kernel."
  // SPEC S15
  ensures o.not_legal_advice == "Not accounting or legal advice. Commission reconciliation results require review by qualified CPAs before financial statement adjustments."
{
  var hd: bool := pct > tol;
  var outs := buildOuts(lines, decs, tol);
  BuildLength(lines, decs, tol);
  for k: int := 0 to |lines|
    invariant forall j: int :: 0 <= j < k ==> outs[j] == lineOutOf(lines[j], decs[j])
  {
    BuildIndex(lines, decs, tol, k);
  }
  o := Out(hd, |lines|, te, ts, td, pct, tol, cls, outs,
           TABLE_VERSION, TABLE_SOURCE, REG_BASIS, PII_NOTE, DISCLAIMER);
}

method TwinComputeFull(lines: seq<Line>, tol: real) returns (o: Out)
  requires tol >= 0.0
  ensures o.line_count == |lines|
  ensures |o.line_results| == |lines|
  ensures o.discrepancy_pct == pctOf(absR(roundCents(roundCents(sumStated(lines)) - roundCents(sumExpected(lines)))),
                                     roundCents(sumExpected(lines)))
  ensures o.has_disc == (o.discrepancy_pct > tol)
  ensures forall k: int :: 0 <= k < |lines| ==> o.line_results[k] == lineOutOf(lines[k], decideOf(lines[k], tol))
{
  DecisionsLength(lines, tol);
  var decs := decisions(lines, tol);
  var outs := lineOuts(lines, tol);
  var te := roundCents(sumExpected(lines));
  var ts := roundCents(sumStated(lines));
  var td := roundCents(ts - te);
  var p := pctOf(absR(td), te);
  var cls := classify(p > tol, flagged(outs));
  o := TwinCompute(p, tol, lines, decs, te, ts, td, cls);
  DecisionsLength(lines, tol);
  LineOutsLength(lines, tol);
  BuildLength(lines, decs, tol);
  var j: int := 0;
  while j < |lines|
    invariant 0 <= j <= |lines|
    invariant |o.line_results| == |lines|
    invariant |lineOuts(lines, tol)| == |lines|
    invariant |decs| == |lines|
    invariant |buildOuts(lines, decs, tol)| == |lines|
    invariant forall k: int :: 0 <= k < j ==>
                o.line_results[k] == lineOutOf(lines[k], decideOf(lines[k], tol))
  {
    LineOutsIndex(lines, tol, j);
    BuildIndex(lines, decs, tol, j);
    assert buildOuts(lines, decs, tol)[j] == lineOutOf(lines[j], decs[j]);
    DecisionsIndex(lines, tol, j);
    assert decs[j] == decideOf(lines[j], tol);
    assert o.line_results[j] == lineOutOf(lines[j], decideOf(lines[j], tol));
    j := j + 1;
  }
}

method AssertSpec(lines: seq<Line>, tol: real)
  requires tol >= 0.0
{
  DecisionsLength(lines, tol);
  var decs := decisions(lines, tol);
  var o := TwinCompute(0.0, tol, lines, decs, 0.0, 0.0, 0.0, C_WITHIN);
  assert o.has_disc == false;
  assert !o.has_disc ==> o.discrepancy_pct <= tol;
  assert o.discrepancy_pct == 0.0;
  assert o.total_expected == 0.0;
  assert o.total_stated == 0.0;
  assert o.discrepancy_amount == 0.0;
  assert o.tolerance_pct == tol;
  assert o.discrepancy_classification == C_WITHIN;
  assert |o.line_results| == |lines|;
  assert o.line_count == |lines|;
  assert o.line_count == |o.line_results|;
  var j: int := 0;
  while j < |lines|
    invariant 0 <= j <= |lines|
    invariant |o.line_results| == |lines|
    invariant forall k: int :: 0 <= k < j ==>
                o.line_results[k] == lineOutOf(lines[k], decideOf(lines[k], tol))
  {
    BuildIndex(lines, decs, tol, j);
    DecisionsIndex(lines, tol, j);
    assert o.line_results[j] == lineOutOf(lines[j], decideOf(lines[j], tol));
    j := j + 1;
  }
  assert o.table_version == TABLE_VERSION;
  assert o.table_source == TABLE_SOURCE;
  assert o.regulatory_basis == REG_BASIS;
  assert o.pii_note == PII_NOTE;
  assert o.not_legal_advice == DISCLAIMER;
}

method Witness()
{
  var o1 := TwinComputeFull([Line("AGT001", 10000.0, 10.0, 100.0, 1000.0)], 1.0);
  assert o1.line_count == 1;
  assert !o1.has_disc;
  assert o1.discrepancy_pct == 0.0;
  var o2 := TwinComputeFull([Line("AGT002", 10000.0, 10.0, 100.0, 1200.0)], 1.0);
  assert o2.has_disc;
  assert o2.discrepancy_pct == 20.0;
  assert o2.line_results[0].dtype == "UNKNOWN";
}

// ===========================================================================
// RAW SLOT LAYER, part 579. Everything below is additive. The frozen core
// above, including TwinCompute, TwinComputeFull and every ensures, requires,
// lemma, assert and SPEC line above, is untouched and in its original order.
//
// A raw numeric field crosses as Slot(isUndefined, isNumber, value):
//   isUndefined -- the key was absent, so the destructuring default applies;
//   isNumber    -- Number(v) is finite, so value is the exact real the
//                  kernel's arithmetic uses;
//   otherwise   -- the key was present with a value that is not a finite
//                  Number(v): a non-numeric string, NaN, Infinity, or an
//                  object or array that does not coerce to a finite number.
//                  Number() yields NaN, which has no exact real value. The
//                  slot is not defaulted; the model pins it to 0.0 and
//                  records that the kernel's NaN is outside the exact-real
//                  fragment.
// A null and a numeric string are finite coercions (Number(null) is 0 and
// Number("100") is 100), so they cross with isNumber true and the coerced
// value; they are not defaults.
// agent_id crosses as RawAgent(isStr, text): the text is used exactly when
// isStr holds; a non-string agent_id becomes empty text because LineOut
// carries seq<char> while the kernel only echoes the raw value.
// ===========================================================================

datatype Slot = Slot(
  isUndefined: bool,
  isNumber: bool,
  value: real
)

datatype RawAgent = RawAgent(
  isStr: bool,
  text: seq<char>
)

datatype RawLine = RawLine(
  agent_id: RawAgent,
  gross: Slot,
  rate: Slot,
  split: Slot,
  stated: Slot
)

// The default is used exactly when the key was absent. A present null, a
// boolean, a non-numeric string and a non-finite number are all present, so
// none of them takes the default.
function defaultUsed(s: Slot): bool
{
  s.isUndefined
}

// The real the kernel's arithmetic uses. An absent key takes the default; a
// finite Number(v) crosses as value; any other present value is not
// representable as an exact real and is pinned to 0.0 without taking the
// default.
function slotValue(s: Slot, d: real): real
{
  if s.isUndefined then d
  else if s.isNumber then s.value
  else 0.0
}

// The same decision as a value, so the SPEC lines can name the branch.
datatype Resolved = Resolved(
  fromDefault: bool,
  value: real
)

function resolveSlot(s: Slot, d: real): Resolved
{
  if s.isUndefined then Resolved(true, d)
  else if s.isNumber then Resolved(false, s.value)
  else Resolved(false, 0.0)
}

// The agent text of a raw line: the string when isStr holds, otherwise empty
// text, which is the model's representation of a non-string agent_id.
function agentText(a: RawAgent): seq<char>
{
  if a.isStr then a.text else ""
}

// The frozen Line a raw line becomes after the defaults and the coercion.
function lineOf(r: RawLine): Line
{
  Line(agentText(r.agent_id),
       slotValue(r.gross, 0.0),
       slotValue(r.rate, 0.0),
       slotValue(r.split, 100.0),
       slotValue(r.stated, 0.0))
}

// The frozen Line sequence of a raw line sequence.
function linesOf(rs: seq<RawLine>): seq<Line>
  decreases rs
{
  if |rs| == 0 then [] else [lineOf(rs[0])] + linesOf(rs[1..])
}

// The total helpers over the raw lines, in the same shape TwinComputeFull
// builds its own totals.
function totalExpectedOf(rs: seq<RawLine>): real
{
  roundCents(sumExpected(linesOf(rs)))
}

function totalStatedOf(rs: seq<RawLine>): real
{
  roundCents(sumStated(linesOf(rs)))
}

function totalDiffOf(rs: seq<RawLine>): real
{
  roundCents(totalStatedOf(rs) - totalExpectedOf(rs))
}

function totalPctOf(rs: seq<RawLine>): real
{
  pctOf(absR(totalDiffOf(rs)), totalExpectedOf(rs))
}

// The rebuilt line_results and the classification, both over the raw lines.
function lineResultsOf(rs: seq<RawLine>, tol: Slot): seq<LineOut>
{
  DecisionsLength(linesOf(rs), slotValue(tol, 1.0));
  buildOuts(linesOf(rs), decisions(linesOf(rs), slotValue(tol, 1.0)),
            slotValue(tol, 1.0))
}

function classificationOf(rs: seq<RawLine>, tol: Slot): seq<char>
{
  classify(totalPctOf(rs) > slotValue(tol, 1.0),
           flagged(lineOuts(linesOf(rs), slotValue(tol, 1.0))))
}

// The default is used exactly when the slot is undefined.
lemma DefaultExactlyUndefined(s: Slot, d: real)
  ensures defaultUsed(s) == s.isUndefined
{
}

// A finite slot crosses as its value and takes no default; an absent slot
// takes the default and no other branch does.
lemma ResolveSpec(s: Slot, d: real)
  ensures resolveSlot(s, d).fromDefault == s.isUndefined
  ensures (s.isUndefined ==> resolveSlot(s, d).value == d)
  ensures (s.isNumber && !s.isUndefined ==> resolveSlot(s, d).value == s.value)
{
  if s.isUndefined {
  } else if s.isNumber {
  }
}

// A non-finite slot is present, so it is not defaulted, and the model pins
// it to 0.0, the only exact real it can carry.
lemma NonFiniteNotDefaulted(s: Slot, d: real)
  requires !s.isUndefined && !s.isNumber
  ensures !resolveSlot(s, d).fromDefault
  ensures resolveSlot(s, d).value == 0.0
{
}

// The line sequence has one frozen Line per raw line, in the same order.
lemma LinesOfLength(rs: seq<RawLine>)
  ensures |linesOf(rs)| == |rs|
  decreases rs
{
  if |rs| == 0 {
  } else {
    LinesOfLength(rs[1..]);
  }
}

// The frozen Line of a raw line is built from the slot defaults and the
// agent text, one field at a time.
lemma LineOfDefaultSpec(r: RawLine)
  ensures lineOf(r) == Line(agentText(r.agent_id),
                           slotValue(r.gross, 0.0),
                           slotValue(r.rate, 0.0),
                           slotValue(r.split, 100.0),
                           slotValue(r.stated, 0.0))
{
}

// An absent tolerance takes 1.0 and a finite tolerance crosses as its value.
lemma ToleranceDefaultSpec(tol: Slot)
  ensures (tol.isUndefined ==> slotValue(tol, 1.0) == 1.0)
  ensures (tol.isNumber && !tol.isUndefined ==> slotValue(tol, 1.0) == tol.value)
{
}

// ===========================================================================
// TwinComputeRaw. Takes the raw statement lines and the raw tolerance slot,
// applies the defaults and the coercion, and produces the same Out as
// TwinComputeFull by feeding the same decision values to the unchanged
// TwinCompute. The requires mirrors the frozen TwinCompute's non-negative
// tolerance precondition; the frozen core has no other precondition on the
// raw lines beyond the length of the decision sequence, which decisions
// supplies.
// ===========================================================================

method TwinComputeRaw(rawLines: seq<RawLine>, tol: Slot) returns (o: Out)
  requires slotValue(tol, 1.0) >= 0.0
  // SPEC W1
  ensures o.line_count == |rawLines|
  // SPEC W2
  ensures |o.line_results| == |rawLines|
  // SPEC W3
  ensures o.total_expected == totalExpectedOf(rawLines)
  // SPEC W4
  ensures o.total_stated == totalStatedOf(rawLines)
  // SPEC W5
  ensures o.discrepancy_amount == totalDiffOf(rawLines)
  // SPEC W6
  ensures o.discrepancy_pct == totalPctOf(rawLines)
  // SPEC W7
  ensures o.tolerance_pct == slotValue(tol, 1.0)
  // SPEC W8
  ensures o.has_disc == false <==> slotValue(tol, 1.0) >= o.discrepancy_pct
  // SPEC W9
  ensures o.discrepancy_classification == classificationOf(rawLines, tol)
  // SPEC W10
  ensures o.line_results == lineResultsOf(rawLines, tol)
  // SPEC W11
  ensures o.table_version == TABLE_VERSION
  // SPEC W12
  ensures o.table_source == TABLE_SOURCE
  // SPEC W13
  ensures o.regulatory_basis == REG_BASIS
  // SPEC W14
  ensures o.pii_note == PII_NOTE
  // SPEC W15
  ensures o.not_legal_advice == DISCLAIMER
  // SPEC W16
  ensures (tol.isUndefined ==> o.tolerance_pct == 1.0)
  // SPEC W17
  ensures (tol.isNumber && !tol.isUndefined ==> o.tolerance_pct == tol.value)
{
  var lines := linesOf(rawLines);
  var tolV := slotValue(tol, 1.0);
  var decs := decisions(lines, tolV);
  var outs := lineOuts(lines, tolV);
  var te := roundCents(sumExpected(lines));
  var ts := roundCents(sumStated(lines));
  var td := roundCents(ts - te);
  var p := pctOf(absR(td), te);
  var cls := classify(p > tolV, flagged(outs));
  assert lines == linesOf(rawLines);
  assert tolV == slotValue(tol, 1.0);
  assert te == totalExpectedOf(rawLines);
  assert ts == totalStatedOf(rawLines);
  assert td == roundCents(ts - te);
  assert p == pctOf(absR(td), te);
  assert td == totalDiffOf(rawLines);
  assert p == totalPctOf(rawLines);
  assert decs == decisions(lines, tolV);
  assert outs == lineOuts(lines, tolV);
  assert cls == classify(p > tolV, flagged(outs));
  assert cls == classificationOf(rawLines, tol);
  LinesOfLength(rawLines);
  DecisionsLength(lines, tolV);
  o := TwinCompute(p, tolV, lines, decs, te, ts, td, cls);
}
