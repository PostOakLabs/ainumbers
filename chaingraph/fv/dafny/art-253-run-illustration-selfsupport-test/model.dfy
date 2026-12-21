// Target: art-253-run-illustration-selfsupport-test
// Exact-rational twin. reduce/loop become recursive functions over seq<real>.

datatype OptR = NoneR | SomeR(v: real)
datatype OptB = NoB | SomeB(v: bool)
datatype Issue = Year15Fail | Year20Fail | LapseConcern | MissingY15 | MissingY20 | BadFace
datatype Out = Out(
  illustration_valid: bool, self_support_pass: OptB,
  self_support_yr15_pass: OptB, self_support_yr20_pass: OptB,
  account_value_yr15: OptR, account_value_yr20: OptR,
  lapse_support_flag: bool, lapse_adjusted_av_yr20: OptR,
  cumulative_net: real, total_premiums: real, total_coi: real,
  total_expenses: real, total_interest: real, face_amount: real,
  policy_years_provided: int, issues: seq<Issue>)

function Round2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }
function Clamp01(v: real): real { if v < 0.0 then 0.0 else if v > 1.0 then 1.0 else v }
function Val(o: OptR): real { match o { case NoneR => 0.0 case SomeR(v) => v } }
function AvAt(s: seq<real>, idx: int): OptR
{ if idx >= 0 && idx < |s| then SomeR(s[idx]) else NoneR }
function PassOf(o: OptR): OptB
{ match o { case NoneR => NoB case SomeR(v) => SomeB(v >= 0.0) } }
function OverallPass(a15: OptR, a20: OptR): OptB
{
  if a15 != NoneR && a20 != NoneR then
    (if Val(a15) >= 0.0 && Val(a20) >= 0.0 then SomeB(true) else SomeB(false))
  else if a15 != NoneR then PassOf(a15)
  else NoB
}
function Sum(s: seq<real>, i: int): real
  decreases |s| - i
{
  if i < 0 || i >= |s| then 0.0 else s[i] + Sum(s, i + 1)
}
function Persistence(s: seq<real>, i: int, limit: int): real
  decreases |s| - i
{
  if i < 0 || i >= |s| || i >= limit then 1.0
  else (1.0 - Clamp01(s[i])) * Persistence(s, i + 1, limit)
}
function ScaleOf(av20: real, p: real): real
  requires p > 0.0
{ av20 / p }
function AdjustedOf(av20: OptR, lr: seq<real>): OptR
{
  if av20 == NoneR || |lr| == 0 then av20
  else
    var p := Persistence(lr, 0, 20);
    if p > 0.0 then SomeR(Round2(ScaleOf(Val(av20), p))) else SomeR(Round2(Val(av20)))
}
function LapseFlagOf(av20: OptR, lr: seq<real>): bool
{
  if av20 == NoneR || |lr| == 0 then false
  else
    var p := Persistence(lr, 0, 20);
    var scale := if p > 0.0 then ScaleOf(Val(av20), p) else Val(av20);
    scale > Val(av20) * 1.1 && Val(av20) > 0.0
}
function IssuesOf(p15: OptB, p20: OptB, lapse: bool, a15: OptR, a20: OptR, face: real): seq<Issue>
{
  (if p15 == SomeB(false) then [Year15Fail] else []) +
  (if p20 == SomeB(false) then [Year20Fail] else []) +
  (if lapse then [LapseConcern] else []) +
  (if a15 == NoneR then [MissingY15] else []) +
  (if a20 == NoneR then [MissingY20] else []) +
  (if face <= 0.0 then [BadFace] else [])
}

lemma AvAtMissingWhenTooShort(s: seq<real>)
  requires |s| < 20
  ensures AvAt(s, 19) == NoneR
{ }

lemma PassOfNonNegative(v: real)
  requires v >= 0.0
  ensures PassOf(SomeR(v)) == SomeB(true)
{ }

lemma OverallPassNeedsYear15(a20: OptR)
  requires a20 != NoneR
  ensures OverallPass(NoneR, a20) == NoB
{ }

lemma LapseFlagNeverWhenValueNonPositive(v: real, lr: seq<real>)
  requires v <= 0.0
  ensures !LapseFlagOf(SomeR(v), lr)
{ }

method TwinCompute(account: seq<real>, premiums: seq<real>, coi: seq<real>,
                   expenses: seq<real>, interest: seq<real>, lapseRates: seq<real>,
                   face: real) returns (o: Out)
  ensures o.account_value_yr15 == AvAt(account, 14) && o.account_value_yr20 == AvAt(account, 19) // R1
  ensures o.self_support_yr15_pass == PassOf(AvAt(account, 14)) && o.self_support_yr20_pass == PassOf(AvAt(account, 19)) // R2
  ensures o.self_support_pass == OverallPass(AvAt(account, 14), AvAt(account, 19)) // R2
  ensures o.lapse_adjusted_av_yr20 == AdjustedOf(AvAt(account, 19), lapseRates) // R4
  ensures o.lapse_support_flag == LapseFlagOf(AvAt(account, 19), lapseRates) // R4
  ensures o.total_premiums == Round2(Sum(premiums, 0)) && o.total_coi == Round2(Sum(coi, 0)) // R5
  ensures o.total_expenses == Round2(Sum(expenses, 0)) && o.total_interest == Round2(Sum(interest, 0)) // R5
  ensures o.cumulative_net == Round2(Sum(premiums, 0) + Sum(interest, 0) - Sum(coi, 0) - Sum(expenses, 0)) // R5
  ensures o.illustration_valid == (OverallPass(AvAt(account, 14), AvAt(account, 19)) == SomeB(true) && !LapseFlagOf(AvAt(account, 19), lapseRates)) // R6
  ensures o.face_amount == face && o.policy_years_provided == |account| // R6
  ensures o.issues == IssuesOf(PassOf(AvAt(account, 14)), PassOf(AvAt(account, 19)), LapseFlagOf(AvAt(account, 19), lapseRates), AvAt(account, 14), AvAt(account, 19), face) // R7
{
  var a15 := AvAt(account, 14);
  var a20 := AvAt(account, 19);
  var p15 := PassOf(a15);
  var p20 := PassOf(a20);
  var pass := OverallPass(a15, a20);
  var lapse := LapseFlagOf(a20, lapseRates);
  o := Out(pass == SomeB(true) && !lapse, pass, p15, p20, a15, a20, lapse,
           AdjustedOf(a20, lapseRates),
           Round2(Sum(premiums, 0) + Sum(interest, 0) - Sum(coi, 0) - Sum(expenses, 0)),
           Round2(Sum(premiums, 0)), Round2(Sum(coi, 0)), Round2(Sum(expenses, 0)),
           Round2(Sum(interest, 0)), face, |account|, IssuesOf(p15, p20, lapse, a15, a20, face));
}

// Consumer: verbatim mirrors of every TwinCompute postcondition.
method TwinPostconditionConsumer(account: seq<real>, premiums: seq<real>, coi: seq<real>,
                                 expenses: seq<real>, interest: seq<real>, lapseRates: seq<real>,
                                 face: real)
{
  var o := TwinCompute(account, premiums, coi, expenses, interest, lapseRates, face);
  assert o.account_value_yr15 == AvAt(account, 14) && o.account_value_yr20 == AvAt(account, 19); // R1
  assert o.self_support_yr15_pass == PassOf(AvAt(account, 14)) && o.self_support_yr20_pass == PassOf(AvAt(account, 19)); // R2
  assert o.self_support_pass == OverallPass(AvAt(account, 14), AvAt(account, 19)); // R2
  assert o.lapse_adjusted_av_yr20 == AdjustedOf(AvAt(account, 19), lapseRates); // R4
  assert o.lapse_support_flag == LapseFlagOf(AvAt(account, 19), lapseRates); // R4
  assert o.total_premiums == Round2(Sum(premiums, 0)) && o.total_coi == Round2(Sum(coi, 0)); // R5
  assert o.total_expenses == Round2(Sum(expenses, 0)) && o.total_interest == Round2(Sum(interest, 0)); // R5
  assert o.cumulative_net == Round2(Sum(premiums, 0) + Sum(interest, 0) - Sum(coi, 0) - Sum(expenses, 0)); // R5
  assert o.illustration_valid == (OverallPass(AvAt(account, 14), AvAt(account, 19)) == SomeB(true) && !LapseFlagOf(AvAt(account, 19), lapseRates)); // R6
  assert o.face_amount == face && o.policy_years_provided == |account|; // R6
  assert o.issues == IssuesOf(PassOf(AvAt(account, 14)), PassOf(AvAt(account, 19)), LapseFlagOf(AvAt(account, 19), lapseRates), AvAt(account, 14), AvAt(account, 19), face); // R7
}
