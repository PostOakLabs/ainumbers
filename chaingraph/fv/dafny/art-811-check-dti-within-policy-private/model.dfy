// Dafny model of the output_payload of art-811-check-dti-within-policy-private, in both of its modes.
// Private figures supplied (the input carries debts, income or either salt): the input is the private
// witness given to buildArtifact, as a JSON value; an absent value is None. A refused witness (the
// kernel throws) is Refused. All arithmetic is on exact integers, as the kernel's BigInt is.
// No private figures supplied (the input is the policy parameters only): the verdict is not
// recomputable there, so the payload has dti_within_policy null, unit equal to the input's unit
// unless that is missing or null (then null), and a fixed note.
// Text is a sequence of UTF-16 code units. JSON objects keep their key order, each key once.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype Out = Refused | Payload(within: bool, bps: int, unit: seq<int>, asOf: seq<int>, basis: seq<int>, privacy: seq<int>, notAdvice: seq<int>) | Echo(echo_unit: J, echo_note: seq<int>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const BASIS: seq<int> := U("Shows that the committed monthly debt obligations are at most the chosen share of the committed monthly income. The share comes from a fixed list. It does not show that every debt was listed or that the income is real.")
const PRIVACY: seq<int> := U("The verdict is public. The inputs are not in the receipt. A receipt made from inputs you gave a server was seen by that server. Each receipt answers one yes/no question; asking many questions about the same figures at different shares reveals more.")
const NOT_ADVICE: seq<int> := U("Not legal or regulatory advice. Ability-to-pay determinations require review by the issuer's qualified credit and compliance staff.")
const NOTE: seq<int> := U("Private-input node: verdict is not recomputable from policy_parameters alone (SPEC.md §18.3). Call buildArtifact with the private witness, or verify the existing artifact via validate_private_inputs.")

// raw.<key>: a member of an object; anything else (null, array, text, number) has none of these members.
function Find(ps: seq<(seq<int>, J)>, key: seq<int>): Opt
  decreases |ps|
{
  if |ps| == 0 then None
  else if ps[0].0 == key then Some(ps[0].1)
  else Find(ps[1..], key)
}

function Get(raw: Opt, key: seq<int>): Opt
{
  if raw.Some? && raw.v.JObj? then Find(raw.v.o, key) else None
}

// /^[A-Za-z0-9_]{1,16}$/
predicate WordChar(c: int)
{
  ('A' as int <= c <= 'Z' as int) || ('a' as int <= c <= 'z' as int) || ('0' as int <= c <= '9' as int) || c == '_' as int
}

predicate AllWord(s: seq<int>)
  decreases |s|
{
  |s| == 0 || (WordChar(s[0]) && AllWord(s[1..]))
}

predicate UnitOk(v: Opt)
{
  v.Some? && v.v.JStr? && 1 <= |v.v.s| && |v.v.s| <= 16 && AllWord(v.v.s)
}

predicate DigitChar(c: int)
{
  '0' as int <= c && c <= '9' as int
}

predicate AllDigits(s: seq<int>)
  decreases |s|
{
  |s| == 0 || (DigitChar(s[0]) && AllDigits(s[1..]))
}

// /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/
predicate AsOfOk(v: Opt)
{
  v.Some? && v.v.JStr? && |v.v.s| == 10 && AllDigits(v.v.s[..4]) && v.v.s[4] == '-' as int
  && AllDigits(v.v.s[5..7]) && v.v.s[7] == '-' as int && AllDigits(v.v.s[8..])
}

// DTI_ENUM.includes(bps)
predicate BpsOk(v: Opt)
{
  v.Some? && v.v.JNum? && (v.v.r == 3600.0 || v.v.r == 4300.0 || v.v.r == 4500.0 || v.v.r == 5000.0)
}

// amt(): exactly 20 decimal digits
predicate AmtOk(d: J)
{
  d.JStr? && |d.s| == 20 && AllDigits(d.s)
}

predicate AllAmt(a: seq<J>)
  decreases |a|
{
  |a| == 0 || (AmtOk(a[0]) && AllAmt(a[1..]))
}

predicate DebtsOk(v: Opt)
{
  v.Some? && v.v.JArr? && |v.v.a| == 16 && AllAmt(v.v.a)
}

// exactKeys(income, ['monthly_income_minor']) and amt() of that member
predicate IncomeOk(v: Opt)
{
  v.Some? && v.v.JObj? && |v.v.o| == 1 && v.v.o[0].0 == U("monthly_income_minor") && AmtOk(v.v.o[0].1)
}

// /^[0-9a-f]+$/i with at least 64 characters
predicate HexChar(c: int)
{
  ('0' as int <= c <= '9' as int) || ('a' as int <= c <= 'f' as int) || ('A' as int <= c <= 'F' as int)
}

predicate AllHex(s: seq<int>)
  decreases |s|
{
  |s| == 0 || (HexChar(s[0]) && AllHex(s[1..]))
}

predicate SaltOk(v: Opt)
{
  v.Some? && v.v.JStr? && |v.v.s| >= 64 && AllHex(v.v.s)
}

// BigInt(s), read left to right
function Value(s: seq<int>, acc: int): int
  decreases |s|
{
  if |s| == 0 then acc
  else Value(s[1..], acc * 10 + (s[0] - '0' as int))
}

function Total(a: seq<J>): int
  decreases |a|
{
  if |a| == 0 then 0
  else (if a[0].JStr? then Value(a[0].s, 0) else 0) + Total(a[1..])
}

function Compute(raw: Opt): Out
{
  var unit := Get(raw, U("unit"));
  var asOf := Get(raw, U("as_of"));
  var bpsV := Get(raw, U("dti_max_bps"));
  var debts := Get(raw, U("debts"));
  var income := Get(raw, U("income"));
  var isalt := Get(raw, U("income_salt"));
  var dsalt := Get(raw, U("debts_salt"));
  if !UnitOk(unit) then Refused
  else if !AsOfOk(asOf) then Refused
  else if isalt == dsalt then Refused
  else if !BpsOk(bpsV) then Refused
  else if !DebtsOk(debts) then Refused
  else if !IncomeOk(income) then Refused
  else if !SaltOk(isalt) || !SaltOk(dsalt) then Refused
  else
    var bps := bpsV.v.r.Floor;
    var inc := Value(income.v.o[0].1.s, 0);
    var total := Total(debts.v.a);
    var within := if inc == 0 then false else total * 10000 <= bps * inc;
    Payload(within, bps, unit.v.s, asOf.v.s, BASIS, PRIVACY, NOT_ADVICE)
}

// The unit echoed when no private figures are supplied: the input's unit when it is present and not
// null, otherwise null.
function EchoUnit(raw: Opt): J
{
  if raw.Some? && raw.v.JObj? then (match Find(raw.v.o, U("unit")) case Some(v) => (if v.JNull? then JNull else v) case None => JNull) else JNull
}

method TwinCompute(priv: bool, raw: Opt) returns (o: Out)
  ensures o.Payload? ==> SMem(raw, U("unit")) == Some(JStr(o.unit)) && SUnitText(o.unit)
  ensures o.Payload? ==> SMem(raw, U("as_of")) == Some(JStr(o.asOf)) && SDateText(o.asOf)
  ensures o.Payload? ==> SMem(raw, U("dti_max_bps")) == Some(JNum(o.bps as real)) && o.bps in [3600, 4300, 4500, 5000]
  ensures o.Payload? ==> |SArr(SMem(raw, U("debts")))| == 16 && forall d :: d in SArr(SMem(raw, U("debts"))) ==> SAmount(d)
  ensures o.Payload? ==> |SPairs(SMem(raw, U("income")))| == 1 && SPairs(SMem(raw, U("income")))[0].0 == U("monthly_income_minor") && SAmount(SPairs(SMem(raw, U("income")))[0].1)
  ensures o.Payload? ==> SSalt(SMem(raw, U("income_salt"))) && SSalt(SMem(raw, U("debts_salt"))) && SMem(raw, U("income_salt")) != SMem(raw, U("debts_salt"))
  ensures priv && SUnitText(SText(SMem(raw, U("unit")))) && SDateText(SText(SMem(raw, U("as_of")))) && SMem(raw, U("dti_max_bps")) in [Some(JNum(3600.0)), Some(JNum(4300.0)), Some(JNum(4500.0)), Some(JNum(5000.0))] && |SArr(SMem(raw, U("debts")))| == 16 && (forall d :: d in SArr(SMem(raw, U("debts"))) ==> SAmount(d)) && |SPairs(SMem(raw, U("income")))| == 1 && SPairs(SMem(raw, U("income")))[0].0 == U("monthly_income_minor") && SAmount(SPairs(SMem(raw, U("income")))[0].1) && SSalt(SMem(raw, U("income_salt"))) && SSalt(SMem(raw, U("debts_salt"))) && SMem(raw, U("income_salt")) != SMem(raw, U("debts_salt")) ==> o.Payload?
  ensures o.Payload? ==> (o.within <==> SIncome(raw) > 0 && SDebtTotal(raw) * 10000 <= o.bps * SIncome(raw))
  ensures o.Payload? ==> o.basis == BASIS && o.privacy == PRIVACY && o.notAdvice == NOT_ADVICE
  ensures o.Echo? <==> !priv
  ensures o.Echo? ==> o.echo_unit == (if raw.Some? && raw.v.JObj? then (match Find(raw.v.o, U("unit")) case Some(v) => (if v.JNull? then JNull else v) case None => JNull) else JNull)
  ensures o.Echo? ==> o.echo_note == NOTE
{
  if priv {
    o := Compute(raw);
    Facts(raw);
  } else {
    o := Echo(EchoUnit(raw), NOTE);
  }
}

method TwinComputeFull(priv: bool, raw: Opt) returns (o: Out)
{
  o := TwinCompute(priv, raw);
}

method AssertSpec(priv: bool, raw: Opt)
{
  hide *;
  var o := TwinCompute(priv, raw);
  assert o.Payload? ==> SMem(raw, U("unit")) == Some(JStr(o.unit)) && SUnitText(o.unit);
  assert o.Payload? ==> SMem(raw, U("as_of")) == Some(JStr(o.asOf)) && SDateText(o.asOf);
  assert o.Payload? ==> SMem(raw, U("dti_max_bps")) == Some(JNum(o.bps as real)) && o.bps in [3600, 4300, 4500, 5000];
  assert o.Payload? ==> |SArr(SMem(raw, U("debts")))| == 16 && forall d :: d in SArr(SMem(raw, U("debts"))) ==> SAmount(d);
  assert o.Payload? ==> |SPairs(SMem(raw, U("income")))| == 1 && SPairs(SMem(raw, U("income")))[0].0 == U("monthly_income_minor") && SAmount(SPairs(SMem(raw, U("income")))[0].1);
  assert o.Payload? ==> SSalt(SMem(raw, U("income_salt"))) && SSalt(SMem(raw, U("debts_salt"))) && SMem(raw, U("income_salt")) != SMem(raw, U("debts_salt"));
  assert priv && SUnitText(SText(SMem(raw, U("unit")))) && SDateText(SText(SMem(raw, U("as_of")))) && SMem(raw, U("dti_max_bps")) in [Some(JNum(3600.0)), Some(JNum(4300.0)), Some(JNum(4500.0)), Some(JNum(5000.0))] && |SArr(SMem(raw, U("debts")))| == 16 && (forall d :: d in SArr(SMem(raw, U("debts"))) ==> SAmount(d)) && |SPairs(SMem(raw, U("income")))| == 1 && SPairs(SMem(raw, U("income")))[0].0 == U("monthly_income_minor") && SAmount(SPairs(SMem(raw, U("income")))[0].1) && SSalt(SMem(raw, U("income_salt"))) && SSalt(SMem(raw, U("debts_salt"))) && SMem(raw, U("income_salt")) != SMem(raw, U("debts_salt")) ==> o.Payload?;
  assert o.Payload? ==> (o.within <==> SIncome(raw) > 0 && SDebtTotal(raw) * 10000 <= o.bps * SIncome(raw));
  assert o.Payload? ==> o.basis == BASIS && o.privacy == PRIVACY && o.notAdvice == NOT_ADVICE;
  assert o.Echo? <==> !priv;
  assert o.Echo? ==> o.echo_unit == (if raw.Some? && raw.v.JObj? then (match Find(raw.v.o, U("unit")) case Some(v) => (if v.JNull? then JNull else v) case None => JNull) else JNull);
  assert o.Echo? ==> o.echo_note == NOTE;
}

// ---- Specification helpers (separate from the model's functions) ----

opaque function SAt(ps: seq<(seq<int>, J)>, key: seq<int>, i: nat): Opt decreases |ps| - i { if i >= |ps| then None else if ps[i].0 == key then Some(ps[i].1) else SAt(ps, key, i + 1) }
opaque function SMem(raw: Opt, key: seq<int>): Opt { if raw.Some? && raw.v.JObj? then SAt(raw.v.o, key, 0) else None }
opaque function SText(v: Opt): seq<int> { if v.Some? && v.v.JStr? then v.v.s else [] }
opaque function SArr(v: Opt): seq<J> { if v.Some? && v.v.JArr? then v.v.a else [] }
opaque function SPairs(v: Opt): seq<(seq<int>, J)> { if v.Some? && v.v.JObj? then v.v.o else [] }
opaque predicate SWord(c: int) { 65 <= c <= 90 || 97 <= c <= 122 || 48 <= c <= 57 || c == 95 }
opaque predicate SDigit(c: int) { 48 <= c <= 57 }
opaque predicate SHex(c: int) { 48 <= c <= 57 || 65 <= c <= 70 || 97 <= c <= 102 }
opaque predicate SUnitText(s: seq<int>) { 1 <= |s| <= 16 && forall i :: 0 <= i < |s| ==> SWord(s[i]) }
opaque predicate SDateText(s: seq<int>) { |s| == 10 && s[4] == 45 && s[7] == 45 && forall i :: 0 <= i < 10 && i != 4 && i != 7 ==> SDigit(s[i]) }
opaque predicate SAmount(d: J) { d.JStr? && |d.s| == 20 && forall i :: 0 <= i < 20 ==> SDigit(d.s[i]) }
opaque predicate SSalt(v: Opt) { v.Some? && v.v.JStr? && |v.v.s| >= 64 && forall i :: 0 <= i < |v.v.s| ==> SHex(v.v.s[i]) }
opaque function SPow10(n: nat): int { if n == 0 then 1 else 10 * SPow10(n - 1) }
opaque function SNum(s: seq<int>): int decreases |s| { if |s| == 0 then 0 else (s[0] - 48) * SPow10(|s| - 1) + SNum(s[1..]) }
opaque function SSum(a: seq<J>): int decreases |a| { if |a| == 0 then 0 else SSum(a[..|a| - 1]) + (if a[|a| - 1].JStr? then SNum(a[|a| - 1].s) else 0) }
opaque function SIncome(raw: Opt): int { var p := SPairs(SMem(raw, U("income"))); if |p| == 1 && p[0].1.JStr? then SNum(p[0].1.s) else 0 }
opaque function SDebtTotal(raw: Opt): int { SSum(SArr(SMem(raw, U("debts")))) }

// ---- Lemmas ----

lemma FindSame(ps: seq<(seq<int>, J)>, key: seq<int>, i: nat)
  requires i <= |ps|
  ensures Find(ps[i..], key) == SAt(ps, key, i)
  decreases |ps| - i
{
  reveal SAt();
  if i < |ps| { assert ps[i..][1..] == ps[i + 1..]; FindSame(ps, key, i + 1); }
}

lemma GetSame(raw: Opt, key: seq<int>)
  ensures Get(raw, key) == SMem(raw, key)
{
  reveal SMem();
  if raw.Some? && raw.v.JObj? { FindSame(raw.v.o, key, 0); assert raw.v.o[0..] == raw.v.o; }
}

lemma WordSame(s: seq<int>)
  ensures AllWord(s) <==> forall i :: 0 <= i < |s| ==> SWord(s[i])
  decreases |s|
{
  reveal SWord();
  if |s| > 0 { WordSame(s[1..]); assert forall i :: 1 <= i < |s| ==> s[1..][i - 1] == s[i]; }
}

lemma DigitsSame(s: seq<int>)
  ensures AllDigits(s) <==> forall i :: 0 <= i < |s| ==> SDigit(s[i])
  decreases |s|
{
  reveal SDigit();
  if |s| > 0 { DigitsSame(s[1..]); assert forall i :: 1 <= i < |s| ==> s[1..][i - 1] == s[i]; }
}

lemma HexSame(s: seq<int>)
  ensures AllHex(s) <==> forall i :: 0 <= i < |s| ==> SHex(s[i])
  decreases |s|
{
  reveal SHex();
  if |s| > 0 { HexSame(s[1..]); assert forall i :: 1 <= i < |s| ==> s[1..][i - 1] == s[i]; }
}

lemma AmtSame(d: J)
  ensures AmtOk(d) <==> SAmount(d)
{
  reveal SAmount();
  if d.JStr? { DigitsSame(d.s); }
}

lemma AllAmtSame(a: seq<J>)
  ensures AllAmt(a) <==> forall d :: d in a ==> SAmount(d)
  decreases |a|
{
  if |a| > 0 { AmtSame(a[0]); AllAmtSame(a[1..]); assert forall d :: d in a <==> d == a[0] || d in a[1..]; }
}

lemma DateSame(s: seq<int>)
  ensures (|s| == 10 && AllDigits(s[..4]) && s[4] == '-' as int && AllDigits(s[5..7]) && s[7] == '-' as int && AllDigits(s[8..])) <==> SDateText(s)
{
  reveal SDateText();
  if |s| == 10 {
    DigitsSame(s[..4]); DigitsSame(s[5..7]); DigitsSame(s[8..]);
    assert forall i :: 0 <= i < 4 ==> s[..4][i] == s[i];
    assert forall i :: 5 <= i < 7 ==> s[5..7][i - 5] == s[i];
    assert forall i :: 8 <= i < 10 ==> s[8..][i - 8] == s[i];
  }
}

lemma ValueSame(s: seq<int>, acc: int)
  ensures Value(s, acc) == acc * SPow10(|s|) + SNum(s)
  decreases |s|
{
  reveal SPow10(), SNum();
  if |s| > 0 {
    var d := s[0] - 48;
    ValueSame(s[1..], acc * 10 + d);
    var p := SPow10(|s| - 1);
    assert SPow10(|s|) == 10 * p;
    calc {
      (acc * 10 + d) * p + SNum(s[1..]);
      acc * (10 * p) + d * p + SNum(s[1..]);
    }
  }
}

lemma TotalSame(a: seq<J>)
  ensures Total(a) == SSum(a)
  decreases |a|
{
  reveal SSum();
  if |a| > 0 {
    TotalSame(a[1..]);
    if a[0].JStr? { ValueSame(a[0].s, 0); }
    SumFront(a);
  }
}

// SSum adds from the end; the model adds from the front.
lemma SumFront(a: seq<J>)
  requires |a| > 0
  ensures SSum(a) == (if a[0].JStr? then SNum(a[0].s) else 0) + SSum(a[1..])
  decreases |a|
{
  reveal SSum();
  if |a| > 1 {
    SumFront(a[..|a| - 1]);
    assert a[..|a| - 1][1..] == a[1..][..|a[1..]| - 1];
    assert a[..|a| - 1][0] == a[0];
    assert a[1..][|a[1..]| - 1] == a[|a| - 1];
  } else {
    assert a[..0] == [] && a[1..] == [];
  }
}

lemma Facts(raw: Opt)
  ensures var o := Compute(raw); o.Payload? ==> SMem(raw, U("unit")) == Some(JStr(o.unit)) && SUnitText(o.unit)
  ensures var o := Compute(raw); o.Payload? ==> SMem(raw, U("as_of")) == Some(JStr(o.asOf)) && SDateText(o.asOf)
  ensures var o := Compute(raw); o.Payload? ==> SMem(raw, U("dti_max_bps")) == Some(JNum(o.bps as real)) && o.bps in [3600, 4300, 4500, 5000]
  ensures var o := Compute(raw); o.Payload? ==> |SArr(SMem(raw, U("debts")))| == 16 && forall d :: d in SArr(SMem(raw, U("debts"))) ==> SAmount(d)
  ensures var o := Compute(raw); o.Payload? ==> |SPairs(SMem(raw, U("income")))| == 1 && SPairs(SMem(raw, U("income")))[0].0 == U("monthly_income_minor") && SAmount(SPairs(SMem(raw, U("income")))[0].1)
  ensures var o := Compute(raw); o.Payload? ==> SSalt(SMem(raw, U("income_salt"))) && SSalt(SMem(raw, U("debts_salt"))) && SMem(raw, U("income_salt")) != SMem(raw, U("debts_salt"))
  ensures var o := Compute(raw); SUnitText(SText(SMem(raw, U("unit")))) && SDateText(SText(SMem(raw, U("as_of")))) && SMem(raw, U("dti_max_bps")) in [Some(JNum(3600.0)), Some(JNum(4300.0)), Some(JNum(4500.0)), Some(JNum(5000.0))] && |SArr(SMem(raw, U("debts")))| == 16 && (forall d :: d in SArr(SMem(raw, U("debts"))) ==> SAmount(d)) && |SPairs(SMem(raw, U("income")))| == 1 && SPairs(SMem(raw, U("income")))[0].0 == U("monthly_income_minor") && SAmount(SPairs(SMem(raw, U("income")))[0].1) && SSalt(SMem(raw, U("income_salt"))) && SSalt(SMem(raw, U("debts_salt"))) && SMem(raw, U("income_salt")) != SMem(raw, U("debts_salt")) ==> o.Payload?
  ensures var o := Compute(raw); o.Payload? ==> (o.within <==> SIncome(raw) > 0 && SDebtTotal(raw) * 10000 <= o.bps * SIncome(raw))
  ensures var o := Compute(raw); o.Payload? ==> o.basis == BASIS && o.privacy == PRIVACY && o.notAdvice == NOT_ADVICE
{
  reveal SText(), SArr(), SPairs(), SUnitText(), SSalt(), SIncome(), SDebtTotal();
  GetSame(raw, U("unit")); GetSame(raw, U("as_of")); GetSame(raw, U("dti_max_bps")); GetSame(raw, U("debts"));
  GetSame(raw, U("income")); GetSame(raw, U("income_salt")); GetSame(raw, U("debts_salt"));
  var unit := Get(raw, U("unit")); var asOf := Get(raw, U("as_of")); var debts := Get(raw, U("debts"));
  var income := Get(raw, U("income")); var isalt := Get(raw, U("income_salt")); var dsalt := Get(raw, U("debts_salt"));
  if unit.Some? && unit.v.JStr? { WordSame(unit.v.s); }
  if asOf.Some? && asOf.v.JStr? { DateSame(asOf.v.s); } else { DateSame([]); }
  if debts.Some? && debts.v.JArr? { AllAmtSame(debts.v.a); TotalSame(debts.v.a); }
  if income.Some? && income.v.JObj? && |income.v.o| == 1 {
    AmtSame(income.v.o[0].1);
    if income.v.o[0].1.JStr? { ValueSame(income.v.o[0].1.s, 0); DigitsSame(income.v.o[0].1.s); if AllDigits(income.v.o[0].1.s) { NumNonNeg(income.v.o[0].1.s); } }
  }
  if isalt.Some? && isalt.v.JStr? { HexSame(isalt.v.s); }
  if dsalt.Some? && dsalt.v.JStr? { HexSame(dsalt.v.s); }
}

lemma NumNonNeg(s: seq<int>)
  requires forall i :: 0 <= i < |s| ==> SDigit(s[i])
  ensures SNum(s) >= 0
  decreases |s|
{
  reveal SNum(), SDigit();
  if |s| > 0 { PowPos(|s| - 1); NumNonNeg(s[1..]); }
}

lemma PowPos(n: nat)
  ensures SPow10(n) >= 1
{
  reveal SPow10();
  if n > 0 { PowPos(n - 1); }
}

// ---- Witnesses ----

// The published boundary: 5,400.00 of debts on 12,000.00 of income at 4500 is within (equal) and one minor unit more is not;
// text is read as decimal digits left to right.
lemma WitnessBoundary()
  ensures 540000 * 10000 <= 4500 * 1200000 && !(540001 * 10000 <= 4500 * 1200000)
  ensures Value(U("0120"), 0) == 120 && SNum(U("0120")) == 120
{
  reveal SNum(), SPow10();
  assert U("0120")[1..] == U("120") && U("120")[1..] == U("20") && U("20")[1..] == U("0") && U("0")[1..] == [];
}

// A unit of 16 word characters is accepted and 17 is not; a date with a slash is not a date.
lemma WitnessText()
  ensures SUnitText(U("ABCDEFGHIJKLMNOP")) && !SUnitText(U("ABCDEFGHIJKLMNOPQ")) && !SUnitText(U("USD-cents"))
  ensures SDateText(U("2026-10-31")) && !SDateText(U("2026/10/31"))
{
  reveal SUnitText(), SWord(), SDateText(), SDigit();
  assert U("USD-cents")[3] == 45;
  assert U("2026/10/31")[4] == 47;
}

// No private figures: the unit is echoed when present and not null, otherwise null.
lemma WitnessNoPrivateFigures()
  ensures EchoUnit(Some(JObj([(U("unit"), JStr(U("USD_cents")))]))) == JStr(U("USD_cents"))
  ensures EchoUnit(Some(JObj([(U("unit"), JNull)]))) == JNull
  ensures EchoUnit(Some(JObj([]))) == JNull
  ensures EchoUnit(Some(JNum(5.0))) == JNull
  ensures EchoUnit(None) == JNull
{
}
