// Target: art-49-clearing-access-model-selector
// Exact-rational twin. Driver normalises Number(x)||default values and classifies
// strings into the datatypes below; toFixed is modelled as exact decimal rounding.
// String interpolation is abstracted to Memo; see SPEC.md.

datatype Firm = FBank | FNonbank | FMMF | FOther
datatype Model = MD | DSW | DSA | ADA
datatype Pref = PNoPref | PSome(s: seq<char>) | PNull
datatype SegRec = SMSeg | SMNonSeg | SMSome(s: seq<char>) | SMNull
datatype Params = Params(feeBps: real, imMult: real, capMult: real, opsFixed: real, exec: real, net: real, doneAway: bool)

function Round0I(v: real): int { (v + 0.5).Floor }
function Round0(v: real): real { Round0I(v) as real }
function Round1(v: real): real { (Round0I(v * 10.0) as real) / 10.0 }
function M2(v: real): int { Round0I(v * 100.0) }

function ModelAt(i: int): Model
{
  if i == 0 then MD else if i == 1 then DSW else if i == 2 then DSA else ADA
}

function ParamFor(m: Model): Params
{
  if m == MD then Params(1.0/10.0, 1.0, 1.0/10.0, 2000000.0, 1.0, 0.0, false)
  else if m == DSW then Params(3.0/10.0, 1.0, 1.0/10.0, 150000.0, 2.0/5.0, 0.0, false)
  else if m == DSA then Params(7.0/25.0, 17.0/20.0, 1.0/10.0, 250000.0, 9.0/10.0, 3.0/20.0, true)
  else Params(1.0/4.0, 4.0/5.0, 1.0/10.0, 400000.0, 19.0/20.0, 1.0/5.0, true)
}

function FeeBase(cash: real, repo: real): real { cash + repo * 250.0 }
function ImNotional(cash: real, repo: real): real { repo + cash / 250.0 }
function DirectEligible(firm: Firm, feeBase: real): bool
{
  (firm == FBank || firm == FNonbank) && feeBase > 50000000000.0
}
function DealerNet(dealers: int): real
{
  if dealers * 5 <= 30 then (dealers as real) * 5.0 / 100.0 else 30.0 / 100.0
}
function Netting(p: Params, dn: real): real { p.net + (if p.doneAway then dn else 0.0) }
function ImValue(notional: real, p: Params, netting: real): real
{
  notional * (1.0 / 100.0) * p.imMult * (1.0 - netting)
}
function TotalValue(feeBase: real, im: real, imRate: real, capConstrained: bool, capRate: real, p: Params): real
{
  feeBase * (p.feeBps / 10000.0) + im * imRate +
  (if capConstrained then feeBase * capRate * p.capMult else 0.0) + p.opsFixed
}

datatype Core = Core(
  m: Model, im: real, total: real, annual: int, imEst: int,
  exec0: real, margin0: real, ops0: real, netting: real, eligible: bool
)
datatype Scored = Scored(
  core: Core, raw: real, blended: real, costScore: int, execScore: int, marginScore: int
)
datatype ScoreOut = ScoreOut(blended: real, cost_score: int, exec_score: int, eligible: bool)
datatype CollateralOut = CollateralOut(
  eligible: bool, lien_required_usd: int, pledged_collateral_value: real,
  collateral_sufficient: bool, annual_funding_savings_usd: int, note: seq<char>
)
datatype Memo = Memo(
  best: Model, cost_m2: int, direct_cost_m2: int, dealers: int, uplift_pct: int, seg: SegRec
)
datatype Out = Out(
  recommended_model: Model, model_scores: seq<ScoreOut>, annual_cost_by_model: seq<int>,
  im_estimate_by_model: seq<int>, execution_access_score: int, netting_efficiency_pct: real,
  segregation_recommendation: SegRec, eligibility_gates: seq<seq<char>>,
  collateral_in_lieu: CollateralOut, cfo_memo: Memo, note: seq<char>, compliance_flags: seq<seq<char>>
)

opaque function CoreAt(firm: Firm, cash: real, repo: real, dealers: int, capConstrained: bool,
                imRate: real, capRate: real, i: int): Core
  requires 0 <= i <= 4
  decreases 4 - i
{
  if i >= 4 then Core(MD, 0.0, 0.0, 0, 0, 0.0, 0.0, 0.0, 0.0, false)
  else
    var m := ModelAt(i);
    var p := ParamFor(m);
    var dn := DealerNet(dealers);
    var nt := Netting(p, dn);
    var imv := ImValue(ImNotional(cash, repo), p, nt);
    var total := TotalValue(FeeBase(cash, repo), imv, imRate, capConstrained, capRate, p);
    Core(m, imv, total, Round0I(total), Round0I(imv), p.exec,
         1.0 - p.imMult * (1.0 - nt), p.opsFixed, nt,
         if m == MD then DirectEligible(firm, FeeBase(cash, repo)) else true)
}

function CoresAt(firm: Firm, cash: real, repo: real, dealers: int, capConstrained: bool,
                 imRate: real, capRate: real, i: int): seq<Core>
  requires 0 <= i <= 4
  decreases 4 - i
{
  if i >= 4 then []
  else [CoreAt(firm, cash, repo, dealers, capConstrained, imRate, capRate, i)] +
       CoresAt(firm, cash, repo, dealers, capConstrained, imRate, capRate, i + 1)
}
opaque function Cores(firm: Firm, cash: real, repo: real, dealers: int, capConstrained: bool,
               imRate: real, capRate: real): seq<Core>
{
  CoresAt(firm, cash, repo, dealers, capConstrained, imRate, capRate, 0)
}

function MinTotal(cs: seq<Core>): real
  decreases |cs|
{
  if |cs| == 0 then 0.0
  else if |cs| == 1 then cs[0].total
  else if cs[0].total <= MinTotal(cs[1..]) then cs[0].total else MinTotal(cs[1..])
}
function MaxTotal(cs: seq<Core>): real
  decreases |cs|
{
  if |cs| == 0 then 0.0
  else if |cs| == 1 then cs[0].total
  else if cs[0].total >= MaxTotal(cs[1..]) then cs[0].total else MaxTotal(cs[1..])
}
function MinOps(cs: seq<Core>): real
  decreases |cs|
{
  if |cs| == 0 then 0.0
  else if |cs| == 1 then cs[0].ops0
  else if cs[0].ops0 <= MinOps(cs[1..]) then cs[0].ops0 else MinOps(cs[1..])
}
function MaxOps(cs: seq<Core>): real
  decreases |cs|
{
  if |cs| == 0 then 0.0
  else if |cs| == 1 then cs[0].ops0
  else if cs[0].ops0 >= MaxOps(cs[1..]) then cs[0].ops0 else MaxOps(cs[1..])
}

function NormInv(v: real, lo: real, hi: real): int
{
  if hi == lo then 100 else Round0I((1.0 - (v - lo) / (hi - lo)) * 100.0)
}

function ScoresAt(cs: seq<Core>, wantFlex: bool, dealers: int, i: int): seq<Scored>
  requires 0 <= i <= |cs|
  decreases |cs| - i
{
  if i >= |cs| then []
  else
    var c := cs[i];
    var cs0 := NormInv(c.total, MinTotal(cs), MaxTotal(cs));
    var os0 := NormInv(c.ops0, MinOps(cs), MaxOps(cs));
    var es0 := Round0I(c.exec0 * (if wantFlex then 1.0 else 7.0 / 10.0) *
                       (if dealers >= 3 then 1.0 else 85.0 / 100.0) * 100.0);
    var ms0 := Round0I(c.margin0 / (3.0 / 10.0) * 100.0);
    var raw0 := (2.0 / 5.0) * (cs0 as real) + (1.0 / 4.0) * (es0 as real) +
                (1.0 / 4.0) * (ms0 as real) + (1.0 / 10.0) * (os0 as real);
    [Scored(c, raw0, Round1(raw0), cs0, es0, ms0)] + ScoresAt(cs, wantFlex, dealers, i + 1)
}

opaque function Scores(cs: seq<Core>, wantFlex: bool, dealers: int): seq<Scored>
{
  ScoresAt(cs, wantFlex, dealers, 0)
}

function BestAt(ss: seq<Scored>, best: Model, bestScore: real): Model
  decreases |ss|
{
  if |ss| == 0 then best
  else if ss[0].core.eligible && ss[0].raw > bestScore
       then BestAt(ss[1..], ss[0].core.m, ss[0].raw)
       else BestAt(ss[1..], best, bestScore)
}
opaque function BestModel(ss: seq<Scored>): Model { BestAt(ss, MD, -1.0) }

function DummyCore(): Core { Core(MD, 0.0, 0.0, 0, 0, 0.0, 0.0, 0.0, 0.0, false) }
opaque function CoreFor(ss: seq<Scored>, m: Model): Core
{
  if |ss| < 4 then DummyCore()
  else if m == MD then ss[0].core
  else if m == DSW then ss[1].core
  else if m == DSA then ss[2].core
  else ss[3].core
}
function ScoreFor(ss: seq<Scored>, m: Model): Scored
{
  if |ss| < 4 then Scored(DummyCore(), 0.0, 0.0, 0, 0, 0)
  else if m == MD then ss[0]
  else if m == DSW then ss[1]
  else if m == DSA then ss[2]
  else ss[3]
}

function ScoresOutAt(ss: seq<Scored>, i: int): seq<ScoreOut>
  requires 0 <= i <= |ss|
  decreases |ss| - i
{
  if i >= |ss| then []
  else [ScoreOut(ss[i].blended, ss[i].costScore, ss[i].execScore, ss[i].core.eligible)] +
       ScoresOutAt(ss, i + 1)
}
opaque function ScoresOut(ss: seq<Scored>): seq<ScoreOut> { ScoresOutAt(ss, 0) }

function IntsAt(cs: seq<Core>, i: int, pick: int): seq<int>
  requires 0 <= i <= |cs|
  decreases |cs| - i
{
  if i >= |cs| then []
  else [(if pick == 0 then cs[i].annual else cs[i].imEst)] + IntsAt(cs, i + 1, pick)
}
opaque function AnnualCosts(cs: seq<Core>): seq<int> { IntsAt(cs, 0, 0) }
opaque function ImEstimates(cs: seq<Core>): seq<int> { IntsAt(cs, 0, 1) }

function DoneAway(m: Model): bool { m == DSA || m == ADA }
function PrefSeg(pref: Pref, best: Model): SegRec
{
  match pref
  case PNoPref => if best == ADA then SMNonSeg else SMSeg
  case PSome(s) => SMSome(s)
  case PNull => SMNull
}
function SegRecommendation(firm: Firm, pref: Pref, best: Model): SegRec
{
  if firm == FMMF then SMSeg else PrefSeg(pref, best)
}
function Gates(directEligible: bool): seq<seq<char>>
{
  if directEligible then [] else ["DIRECT_MEMBERSHIP_INELIGIBLE"]
}
function Flags(directEligible: bool, best: Model, firm: Firm,
               citEligible: bool, citSufficient: bool): seq<seq<char>>
{
  (if !directEligible then ["DIRECT_MEMBERSHIP_INELIGIBLE"] else []) +
  (if DoneAway(best) then ["DONE_AWAY_RECOMMENDED"] else []) +
  (if firm == FMMF then ["SEGREGATED_MARGIN_REQUIRED_2A7"] else []) +
  (if citEligible && !citSufficient then ["COLLATERAL_IN_LIEU_SHORTFALL"] else []) +
  (if citSufficient then ["COLLATERAL_IN_LIEU_APPLICABLE"] else [])
}

opaque function Collateral(flag: bool, repo: real, pledged: real, lien: int, imRate: real): CollateralOut
{
  var ok := flag && repo > 0.0;
  var suff := flag && pledged >= (lien as real) && repo > 0.0;
  CollateralOut(ok, lien, pledged, suff,
    if suff then Round0I((lien as real) * imRate) else 0,
    "FICC Collateral-in-Lieu: a lien on pledged repo collateral substitutes for cash IM, saving IM funding cost. Repo-only; requires sufficient pledged collateral. Educational, not clearing advice.")
}
opaque function MemoOf(ss: seq<Scored>, best: Model, dealers: int, seg: SegRec): Memo
{
  var bc := CoreFor(ss, best).annual;
  var dc := CoreFor(ss, MD).annual;
  Memo(best, Round0I((bc as real) / 10000.0), Round0I((dc as real) / 10000.0),
       dealers, Round0I(CoreFor(ss, best).netting * 100.0), seg)
}

opaque function AC(firm: Firm, cash: real, repo: real, dealers: int, capConstrained: bool, imRate: real, capRate: real): seq<Core>
{
  Cores(firm, cash, repo, dealers, capConstrained, imRate, capRate)
}
opaque function AS(firm: Firm, cash: real, repo: real, dealers: int, wantFlex: bool, capConstrained: bool, imRate: real, capRate: real): seq<Scored>
{
  Scores(AC(firm, cash, repo, dealers, capConstrained, imRate, capRate), wantFlex, dealers)
}
opaque function AB(firm: Firm, cash: real, repo: real, dealers: int, wantFlex: bool, capConstrained: bool, imRate: real, capRate: real): Model
{
  BestModel(AS(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate))
}
opaque function AColl(firm: Firm, cash: real, repo: real, dealers: int, wantFlex: bool, capConstrained: bool,
               pref: Pref, imRate: real, capRate: real, collateralEligible: bool, pledged: real): CollateralOut
{
  var ss := AS(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate);
  var best := AB(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate);
  Collateral(collateralEligible, repo, pledged, CoreFor(ss, best).imEst, imRate)
}

lemma DealerNetMonotone(a: int, b: int)
  requires 1 <= a && a <= b
  ensures DealerNet(a) <= DealerNet(b)
{ }

lemma DirectEligibleMonotone(firm: Firm, a: real, b: real)
  requires (firm == FBank || firm == FNonbank) && a <= b && DirectEligible(firm, a)
  ensures DirectEligible(firm, b)
{ }

lemma CollateralSufficiencyImpliesEligibility(flag: bool, repo: real, pledged: real, lien: int, imRate: real)
  requires Collateral(flag, repo, pledged, lien, imRate).collateral_sufficient
  ensures Collateral(flag, repo, pledged, lien, imRate).eligible
{ reveal Collateral(); }

lemma GatesIneligibleLength(de: bool)
  requires !de
  ensures |Gates(de)| == 1 && Gates(de)[0] == "DIRECT_MEMBERSHIP_INELIGIBLE"
{ }

method TwinCompute(firm: Firm, cash: real, repo: real, dealers: int, wantFlex: bool,
                   capConstrained: bool, pref: Pref, imRate: real, capRate: real,
                   collateralEligible: bool, pledged: real) returns (o: Out)
  requires dealers >= 1
  ensures o.recommended_model == AB(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate) // R1
  ensures o.model_scores == ScoresOut(AS(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate)) // R2
  ensures o.annual_cost_by_model == AnnualCosts(AC(firm, cash, repo, dealers, capConstrained, imRate, capRate)) // R3
  ensures o.im_estimate_by_model == ImEstimates(AC(firm, cash, repo, dealers, capConstrained, imRate, capRate)) // R4
  ensures o.execution_access_score == Round0I(CoreFor(AS(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate), AB(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate)).exec0 * 100.0) // R5
  ensures o.netting_efficiency_pct == Round1(CoreFor(AS(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate), AB(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate)).netting * 100.0) // R6
  ensures o.segregation_recommendation == SegRecommendation(firm, pref, AB(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate)) // R7
  ensures o.eligibility_gates == Gates(DirectEligible(firm, FeeBase(cash, repo))) // R7
  ensures o.collateral_in_lieu == AColl(firm, cash, repo, dealers, wantFlex, capConstrained, pref, imRate, capRate, collateralEligible, pledged) // R8
  ensures o.compliance_flags == Flags(DirectEligible(firm, FeeBase(cash, repo)), AB(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate), firm, AColl(firm, cash, repo, dealers, wantFlex, capConstrained, pref, imRate, capRate, collateralEligible, pledged).eligible, AColl(firm, cash, repo, dealers, wantFlex, capConstrained, pref, imRate, capRate, collateralEligible, pledged).collateral_sufficient) // R9
  ensures o.cfo_memo == MemoOf(AS(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate), AB(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate), dealers, o.segregation_recommendation) // R10
  ensures o.note == "Educational access-model economics for the SEC US Treasury clearing mandate. Assumptions documented in-kernel; not clearing advice." // R10
{
  reveal AC(); reveal AS(); reveal AB(); reveal AColl();
  var cs := Cores(firm, cash, repo, dealers, capConstrained, imRate, capRate);
  var ss := Scores(cs, wantFlex, dealers);
  var best := BestModel(ss);
  var bc := CoreFor(ss, best);
  var sc := ScoreFor(ss, best);
  var directEligible := DirectEligible(firm, FeeBase(cash, repo));
  var seg := SegRecommendation(firm, pref, best);
  var col := Collateral(collateralEligible, repo, pledged, bc.imEst, imRate);
  o := Out(
    best, ScoresOut(ss), AnnualCosts(cs), ImEstimates(cs),
    Round0I(bc.exec0 * 100.0), Round1(bc.netting * 100.0), seg, Gates(directEligible),
    col, MemoOf(ss, best, dealers, seg),
    "Educational access-model economics for the SEC US Treasury clearing mandate. Assumptions documented in-kernel; not clearing advice.",
    Flags(directEligible, best, firm, col.eligible, col.collateral_sufficient));
}

method TwinConsumer(firm: Firm, cash: real, repo: real, dealers: int, wantFlex: bool,
                    capConstrained: bool, pref: Pref, imRate: real, capRate: real,
                    collateralEligible: bool, pledged: real)
  requires dealers >= 1
{
  var o := TwinCompute(firm, cash, repo, dealers, wantFlex, capConstrained, pref, imRate, capRate, collateralEligible, pledged);
  reveal AC(); reveal AS(); reveal AB(); reveal AColl();
  var cs := Cores(firm, cash, repo, dealers, capConstrained, imRate, capRate);
  var ss := Scores(cs, wantFlex, dealers);
  var best := BestModel(ss);
  var col := Collateral(collateralEligible, repo, pledged, CoreFor(ss, best).imEst, imRate);
  assert o.recommended_model == best;                                             // R1
  assert o.model_scores == ScoresOut(ss);                                         // R2
  assert o.annual_cost_by_model == AnnualCosts(cs);                               // R3
  assert o.im_estimate_by_model == ImEstimates(cs);                               // R4
  assert o.execution_access_score == Round0I(CoreFor(ss, best).exec0 * 100.0);    // R5
  assert o.netting_efficiency_pct == Round1(CoreFor(ss, best).netting * 100.0);  // R6
  assert o.segregation_recommendation == SegRecommendation(firm, pref, best);    // R7
  assert o.eligibility_gates == Gates(DirectEligible(firm, FeeBase(cash, repo))); // R7
  assert o.collateral_in_lieu == col;                                             // R8
  assert o.compliance_flags == Flags(DirectEligible(firm, FeeBase(cash, repo)), best, firm, col.eligible, col.collateral_sufficient); // R9
  assert o.cfo_memo == MemoOf(ss, best, dealers, o.segregation_recommendation);    // R10
  assert o.note == "Educational access-model economics for the SEC US Treasury clearing mandate. Assumptions documented in-kernel; not clearing advice."; // R10
}

method ConcreteConsumer()
{
  reveal AC(); reveal AS(); reveal AB(); reveal AColl(); reveal CoreFor(); reveal Cores(); reveal Scores(); reveal BestModel(); reveal CoreAt();
  var z := TwinCompute(FOther, 0.0, 0.0, 1, true, false, PNoPref, 0.05, 0.005, false, 0.0);
  assert z.recommended_model == ADA;
  assert z.execution_access_score == 95;
}
// ===========================================================================
// RAW LAYER (part 513). Everything below is additive. TwinCompute receives
// values that compute() itself derives from raw JSON, so the old boundary made
// kernel decisions in JavaScript. TwinComputeRaw takes the raw JSON shapes and
// performs the coercion, default, classification, clamp and threshold inside
// Dafny. The old file above is the exact prefix of this one.
// ===========================================================================

// A JSON value as it reaches compute(). JMissing is an absent key and is
// distinct from JNull because destructuring defaults apply to undefined only.
datatype JVal =
  | JMissing
  | JNull
  | JBool(b: bool)
  | JNum(n: real)
  | JStr(s: seq<char>)
  | JArr(items: seq<JVal>)

// Number(v) is either a finite exact value or NaN.
datatype RNum = RFinite(v: real) | RNaN

function IsDigit(c: char): bool
{
  '0' <= c && c <= '9'
}

function DigitVal(c: char): real
{
  if c == '0' then 0.0 else if c == '1' then 1.0 else if c == '2' then 2.0
  else if c == '3' then 3.0 else if c == '4' then 4.0 else if c == '5' then 5.0
  else if c == '6' then 6.0 else if c == '7' then 7.0 else if c == '8' then 8.0
  else 9.0
}

function IsSpace(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

function {:fuel 4} TrimLeft(s: seq<char>): seq<char>
  decreases s
{
  if |s| == 0 then s
  else if IsSpace(s[0]) then TrimLeft(s[1..])
  else s
}

function {:fuel 4} TrimRight(s: seq<char>): seq<char>
  decreases s
{
  if |s| == 0 then s
  else if IsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1])
  else s
}

function Trim(s: seq<char>): seq<char>
{
  TrimRight(TrimLeft(s))
}

function IsNonFiniteText(s: seq<char>): bool
{
  s == "NaN" || s == "Infinity" || s == "+Infinity" || s == "-Infinity"
}

function {:fuel 8} ScanNum(s: seq<char>, acc: real, frac: bool, fd: real, seen: bool): RNum
  requires fd > 0.0
  decreases s
{
  if |s| == 0 then (if seen then RFinite(acc) else RNaN)
  else if IsDigit(s[0]) then
    (if frac then ScanNum(s[1..], acc + DigitVal(s[0]) / fd, true, fd * 10.0, true)
     else ScanNum(s[1..], acc * 10.0 + DigitVal(s[0]), false, 1.0, true))
  else if s[0] == '.' && !frac then ScanNum(s[1..], acc, true, 10.0, seen)
  else RNaN
}

function Negate(n: RNum): RNum
{
  match n
  case RFinite(x) => RFinite(-x)
  case RNaN => RNaN
}

opaque function {:fuel 8} CoerceText(s: seq<char>): RNum
{
  var t := Trim(s);
  if IsNonFiniteText(t) then RNaN
  else if |t| == 0 then RFinite(0.0)
  else if t[0] == '-' then Negate(ScanNum(t[1..], 0.0, false, 1.0, false))
  else if t[0] == '+' then ScanNum(t[1..], 0.0, false, 1.0, false)
  else ScanNum(t, 0.0, false, 1.0, false)
}

// Number(v): numbers, booleans, null and numeric text coerce, absent keys do not.
function CoerceNum(v: JVal): RNum
{
  match v
  case JNum(n) => RFinite(n)
  case JBool(b) => RFinite((if b then 1.0 else 0.0))
  case JNull => RFinite(0.0)
  case JStr(s) => CoerceText(s)
  case JMissing => RNaN
  case JArr(items) => (if |items| == 0 then RFinite(0.0) else RNaN)
}

// The kernel's Number(v) || default form. Zero and NaN both take the default.
function OrNum(v: JVal, def: real): real
{
  var n := CoerceNum(v);
  match n
  case RFinite(x) => if x == 0.0 then def else x
  case RNaN => def
}

// Logical conversion. Missing and null are false, any nonempty text is true.
function Truthy(v: JVal): bool
{
  match v
  case JMissing => false
  case JNull => false
  case JBool(b) => b
  case JNum(n) => n != 0.0
  case JStr(s) => |s| > 0
  case JArr(_) => true
}

// Strict comparisons against the raw token strings, with the kernel defaults.
function RawFirm(v: JVal): Firm
{
  match v
  case JStr(s) =>
    if s == "bank-dealer" then FBank
    else if s == "nonbank-dealer" then FNonbank
    else if s == "mmf" then FMMF
    else FOther
  case _ => FOther
}

function RawPref(v: JVal): Pref
{
  match v
  case JNull => PNull
  case JMissing => PNoPref
  case JStr(s) => if s == "no-pref" then PNoPref else PSome(s)
  case _ => PNoPref
}

// Destructuring gives want_execution_flexibility the default true only for
// undefined. Every other raw shape follows JavaScript truthiness.
function RawFlex(v: JVal): bool
{
  match v
  case JMissing => true
  case _ => Truthy(v)
}

function RawBool(v: JVal): bool
{
  Truthy(v)
}

// Math.max(1, Number(v) || 1) with the floor that makes an int parameter
// possible. A fractional raw count is floored before the 30 percent cap.
function RawDealers(v: JVal): int
{
  var n := OrNum(v, 1.0);
  var k := n.Floor;
  if k < 1 then 1 else k
}

function RawCash(v: JVal): real { OrNum(v, 0.0) }
function RawRepo(v: JVal): real { OrNum(v, 0.0) }
function RawImRate(v: JVal): real { OrNum(v, 0.05) }
function RawCapRate(v: JVal): real { OrNum(v, 0.005) }
function RawPledged(v: JVal): real { OrNum(v, 0.0) }

method TwinComputeRaw(
  firmRaw: JVal, cashRaw: JVal, repoRaw: JVal, dealersRaw: JVal,
  flexRaw: JVal, capRaw: JVal, prefRaw: JVal, imRateRaw: JVal,
  capRateRaw: JVal, colRaw: JVal, pledgedRaw: JVal) returns (o: Out)
  // SPEC R1
  ensures o.recommended_model == AB(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw))
  // SPEC R2
  ensures o.model_scores == ScoresOut(AS(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw)))
  // SPEC R3
  ensures o.annual_cost_by_model == AnnualCosts(AC(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw)))
  // SPEC R4
  ensures o.im_estimate_by_model == ImEstimates(AC(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw)))
  // SPEC R5
  ensures o.execution_access_score == Round0I(CoreFor(AS(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw)), AB(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw))).exec0 * 100.0)
  // SPEC R6
  ensures o.netting_efficiency_pct == Round1(CoreFor(AS(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw)), AB(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw))).netting * 100.0)
  // SPEC R7
  ensures o.segregation_recommendation == SegRecommendation(RawFirm(firmRaw), RawPref(prefRaw), AB(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw)))
  // SPEC R7
  ensures o.eligibility_gates == Gates(DirectEligible(RawFirm(firmRaw), FeeBase(RawCash(cashRaw), RawRepo(repoRaw))))
  // SPEC R8
  ensures o.collateral_in_lieu == AColl(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawPref(prefRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw), RawBool(colRaw), RawPledged(pledgedRaw))
  // SPEC R9
  ensures o.compliance_flags == Flags(DirectEligible(RawFirm(firmRaw), FeeBase(RawCash(cashRaw), RawRepo(repoRaw))),
             AB(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw)), RawFirm(firmRaw),
             AColl(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawPref(prefRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw), RawBool(colRaw), RawPledged(pledgedRaw)).eligible,
             AColl(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawPref(prefRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw), RawBool(colRaw), RawPledged(pledgedRaw)).collateral_sufficient)
  // SPEC R10
  ensures o.cfo_memo == MemoOf(AS(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw)),
             AB(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw)), RawDealers(dealersRaw), o.segregation_recommendation)
  // SPEC R10
  ensures o.note == "Educational access-model economics for the SEC US Treasury clearing mandate. Assumptions documented in-kernel; not clearing advice."
{
  // The clamp makes the old dealers >= 1 precondition hold without driver work.
  assert RawDealers(dealersRaw) >= 1;
  o := TwinCompute(
    RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw),
    RawFlex(flexRaw), RawBool(capRaw), RawPref(prefRaw), RawImRate(imRateRaw),
    RawCapRate(capRateRaw), RawBool(colRaw), RawPledged(pledgedRaw));
}

method TwinRawPostconditionConsumer(
  firmRaw: JVal, cashRaw: JVal, repoRaw: JVal, dealersRaw: JVal,
  flexRaw: JVal, capRaw: JVal, prefRaw: JVal, imRateRaw: JVal,
  capRateRaw: JVal, colRaw: JVal, pledgedRaw: JVal)
{
  var o := TwinComputeRaw(firmRaw, cashRaw, repoRaw, dealersRaw, flexRaw, capRaw, prefRaw, imRateRaw, capRateRaw, colRaw, pledgedRaw);
  assert o.recommended_model == AB(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw)); // SPEC R1
  assert o.model_scores == ScoresOut(AS(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw))); // SPEC R2
  assert o.annual_cost_by_model == AnnualCosts(AC(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw))); // SPEC R3
  assert o.im_estimate_by_model == ImEstimates(AC(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw))); // SPEC R4
  assert o.execution_access_score == Round0I(CoreFor(AS(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw)), AB(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw))).exec0 * 100.0); // SPEC R5
  assert o.netting_efficiency_pct == Round1(CoreFor(AS(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw)), AB(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw))).netting * 100.0); // SPEC R6
  assert o.segregation_recommendation == SegRecommendation(RawFirm(firmRaw), RawPref(prefRaw), AB(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw))); // SPEC R7
  assert o.eligibility_gates == Gates(DirectEligible(RawFirm(firmRaw), FeeBase(RawCash(cashRaw), RawRepo(repoRaw)))); // SPEC R7
  assert o.collateral_in_lieu == AColl(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawPref(prefRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw), RawBool(colRaw), RawPledged(pledgedRaw)); // SPEC R8
  assert o.compliance_flags == Flags(DirectEligible(RawFirm(firmRaw), FeeBase(RawCash(cashRaw), RawRepo(repoRaw))),
             AB(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw)), RawFirm(firmRaw),
             AColl(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawPref(prefRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw), RawBool(colRaw), RawPledged(pledgedRaw)).eligible,
             AColl(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawPref(prefRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw), RawBool(colRaw), RawPledged(pledgedRaw)).collateral_sufficient); // SPEC R9
  assert o.cfo_memo == MemoOf(AS(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw)),
             AB(RawFirm(firmRaw), RawCash(cashRaw), RawRepo(repoRaw), RawDealers(dealersRaw), RawFlex(flexRaw), RawBool(capRaw), RawImRate(imRateRaw), RawCapRate(capRateRaw)), RawDealers(dealersRaw), o.segregation_recommendation); // SPEC R10
  assert o.note == "Educational access-model economics for the SEC US Treasury clearing mandate. Assumptions documented in-kernel; not clearing advice."; // SPEC R10
}

method ConcreteRawDefaultConsumer()
{
  reveal CoerceText();
  assert RawFirm(JMissing) == FOther;
  assert RawCash(JMissing) == 0.0;
  assert RawRepo(JMissing) == 0.0;
  assert RawDealers(JMissing) == 1;
  assert RawFlex(JMissing) == true;
  assert RawBool(JMissing) == false;
  assert RawPref(JMissing) == PNoPref;
  assert RawImRate(JMissing) == 0.05;
  assert RawCapRate(JMissing) == 0.005;
  assert RawPledged(JMissing) == 0.0;
  var z := TwinComputeRaw(JMissing, JMissing, JMissing, JMissing, JMissing, JMissing, JMissing, JMissing, JMissing, JMissing, JMissing);
  var t := TwinCompute(FOther, 0.0, 0.0, 1, true, false, PNoPref, 0.05, 0.005, false, 0.0);
  assert z.recommended_model == t.recommended_model;
  assert z.model_scores == t.model_scores;
  assert z.execution_access_score == t.execution_access_score;
  assert z.netting_efficiency_pct == t.netting_efficiency_pct;
}

method ConcreteRawDealerConsumer()
{
  reveal CoerceText();
  assert RawDealers(JMissing) == 1;
  assert RawDealers(JNull) == 1;
  assert RawDealers(JNum(0.0)) == 1;
  assert RawDealers(JNum(2.9)) == 2;
  assert RawDealers(JNum(3.0)) == 3;
  assert RawDealers(JStr("-2")) == 1;
  assert RawDealers(JStr("6")) == 6;
}

method ConcreteRawClassifyConsumer()
{
  assert RawFirm(JStr("bank-dealer")) == FBank;
  assert RawFirm(JStr("nonbank-dealer")) == FNonbank;
  assert RawFirm(JStr("mmf")) == FMMF;
  assert RawFirm(JMissing) == FOther;
  assert RawFirm(JNull) == FOther;
  assert RawPref(JNull) == PNull;
  assert RawPref(JMissing) == PNoPref;
  assert RawPref(JStr("no-pref")) == PNoPref;
  assert RawPref(JStr("segregated")) == PSome("segregated");
  assert RawFlex(JMissing) == true;
  assert RawFlex(JBool(false)) == false;
  assert RawFlex(JNum(0.0)) == false;
  assert RawFlex(JStr("")) == false;
  assert RawFlex(JStr("x")) == true;
  assert RawBool(JMissing) == false;
  assert RawBool(JBool(true)) == true;
}

method ConcreteRawRateConsumer()
{
  reveal CoerceText();
  assert RawCash(JMissing) == 0.0;
  assert RawImRate(JMissing) == 0.05;
  assert RawImRate(JNum(0.0)) == 0.05;
  assert RawImRate(JNum(0.07)) == 0.07;
  assert RawCapRate(JMissing) == 0.005;
  assert RawPledged(JStr("100")) == 100.0;
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(firm: Firm, cash: real, repo: real, dealers: int, wantFlex: bool, capConstrained: bool, pref: Pref, imRate: real, capRate: real, collateralEligible: bool, pledged: real)
  requires dealers >= 1
{
  var o := TwinCompute(firm, cash, repo, dealers, wantFlex, capConstrained, pref, imRate, capRate, collateralEligible, pledged);
  assert o.recommended_model == AB(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate);
  assert o.model_scores == ScoresOut(AS(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate));
  assert o.annual_cost_by_model == AnnualCosts(AC(firm, cash, repo, dealers, capConstrained, imRate, capRate));
  assert o.im_estimate_by_model == ImEstimates(AC(firm, cash, repo, dealers, capConstrained, imRate, capRate));
  assert o.execution_access_score == Round0I(CoreFor(AS(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate), AB(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate)).exec0 * 100.0);
  assert o.netting_efficiency_pct == Round1(CoreFor(AS(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate), AB(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate)).netting * 100.0);
  assert o.segregation_recommendation == SegRecommendation(firm, pref, AB(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate));
  assert o.eligibility_gates == Gates(DirectEligible(firm, FeeBase(cash, repo)));
  assert o.collateral_in_lieu == AColl(firm, cash, repo, dealers, wantFlex, capConstrained, pref, imRate, capRate, collateralEligible, pledged);
  assert o.compliance_flags == Flags(DirectEligible(firm, FeeBase(cash, repo)), AB(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate), firm, AColl(firm, cash, repo, dealers, wantFlex, capConstrained, pref, imRate, capRate, collateralEligible, pledged).eligible, AColl(firm, cash, repo, dealers, wantFlex, capConstrained, pref, imRate, capRate, collateralEligible, pledged).collateral_sufficient);
  assert o.cfo_memo == MemoOf(AS(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate), AB(firm, cash, repo, dealers, wantFlex, capConstrained, imRate, capRate), dealers, o.segregation_recommendation);
  assert o.note == "Educational access-model economics for the SEC US Treasury clearing mandate. Assumptions documented in-kernel; not clearing advice.";
}
