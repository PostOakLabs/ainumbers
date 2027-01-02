// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
// Output values, converted to JavaScript by the driver.
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }
predicate Truthy(v: Opt) {
  v.Some? && match v.v {
    case JNull => false
    case JBool(b) => b
    case JNum(r, _) => r != 0.0
    case JStr(s) => |s| != 0
    case JArr(_) => true
    case JObj(_) => true
  }
}
// String(x) throws a TypeError for an object with its own "toString" member, also inside an array.
predicate Throws(v: J) {
  match v
  case JObj(o) => Find(o, U("toString")).Some?
  case JArr(a) => exists i | 0 <= i < |a| :: Throws(a[i])
  case _ => false
}
function Join(parts: seq<str>, sep: str): str {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + Join(parts[1..], sep)
}
function ToStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
// String.prototype.trim: white space and line terminators.
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: str): str { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimR(TrimL(s)) }
function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
function MapO<T>(f: T -> O, s: seq<T>): seq<O> { seq(|s|, i requires 0 <= i < |s| => f(s[i])) }

// ---- art-656 compute() ----
// Exact real arithmetic. sq is Math.sqrt, a parameter of the model.

datatype Maybe<T> = Nothing | Just(value: T)
datatype Issue = Issue(field: str, reason: str)

opaque function Round6(v: real): real { (v * 1000000.0 + 0.5).Floor as real / 1000000.0 }
opaque function Round4(v: real): real { (v * 10000.0 + 0.5).Floor as real / 10000.0 }
function MinR(a: real, b: real): real { if a < b then a else b }
function MaxR(a: real, b: real): real { if a > b then a else b }
function Clamp(v: real, lo: Maybe<real>, hi: Maybe<real>): real {
  var a := if lo.Just? then MaxR(lo.value, v) else v;
  if hi.Just? then MinR(hi.value, a) else a
}
function Abs(v: real): real { if v < 0.0 then -v else v }

// What a number field must satisfy.
datatype Rule = Any | Positive | NonNegative | Fraction | Correlation | Unit
predicate Holds(r: Rule, x: real) {
  match r
  case Any => true
  case Positive => x > 0.0
  case NonNegative => x >= 0.0
  case Fraction => x > 0.0 && x <= 1.0
  case Correlation => x >= -1.0 && x <= 1.0
  case Unit => x >= 0.0 && x <= 1.0
}
function Why(r: Rule): str {
  match r
  case Any => []
  case Positive => U("must be greater than 0")
  case NonNegative => U("must be 0 or greater")
  case Fraction => U("must be a fraction in (0, 1] (e.g. 0.05 for 5%), not a percent")
  case Correlation => U("must be within [-1, 1]")
  case Unit => U("must be within [0, 1]")
}
predicate IsNum(v: Opt) { v.Some? && v.v.JNum? }
predicate NumOk(v: Opt, required: bool, r: Rule) { if v.None? then !required else v.v.JNum? && Holds(r, v.v.r) }
function NumIssues(v: Opt, path: string, required: bool, r: Rule): seq<Issue> {
  if v.None? then (if required then [Issue(U(path), U("required: a finite JSON number"))] else [])
  else if !v.v.JNum? then [Issue(U(path), U("must be a finite JSON number (strings, null and empty values are refused)"))]
  else if !Holds(r, v.v.r) then [Issue(U(path), Why(r))]
  else []
}
function NumOr(v: Opt, r: Rule, d: real): real { if v.Some? && v.v.JNum? && Holds(r, v.v.r) then v.v.r else d }
function Given(v: Opt, r: Rule): Maybe<real> { if v.Some? && v.v.JNum? && Holds(r, v.v.r) then Just(v.v.r) else Nothing }
predicate EnumOk(v: Opt, a: string, b: string) { v.Some? && v.v.JStr? && (v.v.s == U(a) || v.v.s == U(b)) }
function EnumIssues(v: Opt, path: string, a: string, b: string): seq<Issue> {
  if v.None? then [Issue(U(path), U("required: one of ") + U(a) + U(", ") + U(b))]
  else if !EnumOk(v, a, b) then [Issue(U(path), U("must be exactly one of ") + U(a) + U(", ") + U(b) + U(" (lowercase, no coercion)"))]
  else []
}
predicate Present(v: Opt) { v.Some? && !v.v.JNull? }
function ObjIssues(v: Opt, path: string, required: bool): seq<Issue> {
  if !Present(v) then (if required then [Issue(U(path), U("required: an object"))] else [])
  else if !v.v.JObj? then [Issue(U(path), U("must be an object"))]
  else []
}
// The object read from: the empty object when the field is missing or not an object.
function Sub(v: Opt): Opt { if v.Some? && v.v.JObj? then v else Some(JObj([])) }
function P(o: Opt, k: string): Opt { Prop(o, U(k)) }

function Em(pp: Opt): Opt { Sub(P(Sub(pp), "event_market")) }
function Mg(pp: Opt): Opt { Sub(P(Sub(pp), "margin")) }
function Vmm(pp: Opt): Opt { Sub(P(Mg(pp), "venue_margin_model")) }
function CmRaw(pp: Opt): Opt { P(Sub(pp), "cross_margin") }
predicate HasCm(pp: Opt) { CmRaw(pp).Some? && CmRaw(pp).v.JObj? }
function Cm(pp: Opt): Opt { Sub(CmRaw(pp)) }

function RootIssues(pp: Opt): seq<Issue> { if Present(pp) && !pp.v.JObj? then [Issue(U("policy_parameters"), U("must be an object"))] else [] }
function EmIssues(pp: Opt): seq<Issue> {
  var e := Em(pp);
  var lo := Given(P(e, "min_price"), Any);
  var hi := Given(P(e, "max_price"), Any);
  ObjIssues(P(Sub(pp), "event_market"), "event_market", true)
  + EnumIssues(P(e, "side"), "event_market.side", "long", "short")
  + NumIssues(P(e, "strike"), "event_market.strike", true, Any)
  + NumIssues(P(e, "settlement_value"), "event_market.settlement_value", true, Any)
  + NumIssues(P(e, "unit_value"), "event_market.unit_value", false, Positive)
  + NumIssues(P(e, "n_contracts"), "event_market.n_contracts", false, NonNegative)
  + NumIssues(P(e, "min_price"), "event_market.min_price", false, Any)
  + NumIssues(P(e, "max_price"), "event_market.max_price", false, Any)
  + (if lo.Just? && hi.Just? && lo.value > hi.value then [Issue(U("event_market.min_price"), U("must not exceed event_market.max_price"))] else [])
}
function LabelIssues(v: Opt): seq<Issue> {
  if v.Some? && !(v.v.JStr? && |v.v.s| > 0) then [Issue(U("margin.venue_margin_model.label"), U("when present must be a non-empty string"))] else []
}
predicate MmrAboveImr(pp: Opt) {
  var i := Given(P(Vmm(pp), "imr"), Fraction);
  var m := Given(P(Vmm(pp), "mmr"), Fraction);
  i.Just? && m.Just? && m.value > i.value
}
function MgIssues(pp: Opt): seq<Issue> {
  var m := Mg(pp);
  var v := Vmm(pp);
  ObjIssues(P(Sub(pp), "margin"), "margin", true)
  + ObjIssues(P(m, "venue_margin_model"), "margin.venue_margin_model", true)
  + EnumIssues(P(v, "class"), "margin.venue_margin_model.class", "regulated_dcm", "offshore_perp")
  + LabelIssues(P(v, "label"))
  + NumIssues(P(v, "imr"), "margin.venue_margin_model.imr", true, Fraction)
  + NumIssues(P(v, "mmr"), "margin.venue_margin_model.mmr", true, Fraction)
  + (if MmrAboveImr(pp) then [Issue(U("margin.venue_margin_model.mmr"), U("must not exceed margin.venue_margin_model.imr"))] else [])
  + EnumIssues(P(m, "side"), "margin.side", "long", "short")
  + EnumIssues(P(m, "margin_mode"), "margin.margin_mode", "isolated", "cross")
  + NumIssues(P(m, "entry_price"), "margin.entry_price", true, Positive)
  + NumIssues(P(m, "mark_price"), "margin.mark_price", true, Positive)
  + NumIssues(P(m, "notional"), "margin.notional", true, NonNegative)
  + NumIssues(P(m, "margin_posted"), "margin.margin_posted", true, NonNegative)
}
function CmIssues(pp: Opt): seq<Issue> {
  var c := Cm(pp);
  ObjIssues(CmRaw(pp), "cross_margin", false)
  + (if !HasCm(pp) then [] else
    NumIssues(P(c, "position_b_notional"), "cross_margin.position_b_notional", true, NonNegative)
    + NumIssues(P(c, "position_b_imr"), "cross_margin.position_b_imr", false, Fraction)
    + NumIssues(P(c, "correlation"), "cross_margin.correlation", true, Correlation)
    + NumIssues(P(c, "weight_a"), "cross_margin.weight_a", false, Unit)
    + NumIssues(P(c, "weight_b"), "cross_margin.weight_b", false, Unit))
}
function Issues(pp: Opt): seq<Issue> { RootIssues(pp) + EmIssues(pp) + MgIssues(pp) + CmIssues(pp) }

// The conditions under which the tool computes, stated on their own.
predicate EmValid(pp: Opt) {
  var e := Em(pp);
  var lo := Given(P(e, "min_price"), Any);
  var hi := Given(P(e, "max_price"), Any);
  Present(P(Sub(pp), "event_market")) && P(Sub(pp), "event_market").v.JObj?
  && EnumOk(P(e, "side"), "long", "short") && NumOk(P(e, "strike"), true, Any) && NumOk(P(e, "settlement_value"), true, Any)
  && NumOk(P(e, "unit_value"), false, Positive) && NumOk(P(e, "n_contracts"), false, NonNegative)
  && NumOk(P(e, "min_price"), false, Any) && NumOk(P(e, "max_price"), false, Any)
  && !(lo.Just? && hi.Just? && lo.value > hi.value)
}
predicate MgValid(pp: Opt) {
  var m := Mg(pp);
  var v := Vmm(pp);
  Present(P(Sub(pp), "margin")) && P(Sub(pp), "margin").v.JObj? && Present(P(m, "venue_margin_model")) && P(m, "venue_margin_model").v.JObj?
  && EnumOk(P(v, "class"), "regulated_dcm", "offshore_perp") && |LabelIssues(P(v, "label"))| == 0
  && NumOk(P(v, "imr"), true, Fraction) && NumOk(P(v, "mmr"), true, Fraction) && !MmrAboveImr(pp)
  && EnumOk(P(m, "side"), "long", "short") && EnumOk(P(m, "margin_mode"), "isolated", "cross")
  && NumOk(P(m, "entry_price"), true, Positive) && NumOk(P(m, "mark_price"), true, Positive)
  && NumOk(P(m, "notional"), true, NonNegative) && NumOk(P(m, "margin_posted"), true, NonNegative)
}
predicate CmValid(pp: Opt) {
  var c := Cm(pp);
  (Present(CmRaw(pp)) ==> HasCm(pp))
  && (HasCm(pp) ==> (NumOk(P(c, "position_b_notional"), true, NonNegative) && NumOk(P(c, "position_b_imr"), false, Fraction)
    && NumOk(P(c, "correlation"), true, Correlation) && NumOk(P(c, "weight_a"), false, Unit) && NumOk(P(c, "weight_b"), false, Unit)))
}
predicate Acceptable(pp: Opt) { (Present(pp) ==> pp.v.JObj?) && EmValid(pp) && MgValid(pp) && CmValid(pp) }

// ---- the three blocks ----
function PnlTerm(long: bool, delta: real, unit: real, n: real): real { (if long then 1.0 else -1.0) * delta * unit * n }
datatype Event = Event(long: bool, strike: real, settlement: real, inRange: bool, unit: real, n: real, delta: real, pnl: real)
function EventBlock(long: bool, strike: real, settlement: real, unit: real, n: real, lo: Maybe<real>, hi: Maybe<real>): Event {
  var inRange := (lo.Just? ==> settlement >= lo.value) && (hi.Just? ==> settlement <= hi.value);
  var delta := Round6(Clamp(settlement, lo, hi) - strike);
  var pnl := Round6(PnlTerm(long, delta, unit, n));
  Event(long, Round6(strike), Round6(settlement), inRange, Round6(unit), Round6(n), delta, pnl)
}

datatype Health = GREEN | AMBER | RED
datatype MarginIn = MarginIn(long: bool, cross: bool, entry: real, mark: real, notional: real, posted: real, imr: real, mmr: real)
datatype Margin = Margin(initial: real, unrealized: real, balance: real, threshold: real, buffer: real, bufferPct: real, liquidation: Maybe<real>, leverage: Maybe<real>, health: Health)
function Units(notional: real, entry: real): real
  requires entry > 0.0
{ if notional / entry == 0.0 then 1.0 else notional / entry }
function Unrealized(i: MarginIn): real
  requires i.entry > 0.0
{ (if i.long then 1.0 else -1.0) * (i.mark - i.entry) * (i.notional / i.entry) }
function MarginBlock(i: MarginIn): Margin
  requires i.entry > 0.0
{
  var sign := if i.long then 1.0 else -1.0;
  var initial := Round6(i.notional * i.imr);
  var threshold := Round6(i.notional * i.mmr);
  var unrealized := Round6(Unrealized(i));
  var balance := Round6(i.posted + unrealized);
  var buffer := Round6(balance - threshold);
  var bufferPct := if threshold > 0.0 then Round4(buffer / threshold * 100.0) else 0.0;
  var liquidation := Round6(i.entry - sign * (i.posted - threshold) / Units(i.notional, i.entry));
  Margin(initial, unrealized, balance, threshold, buffer, bufferPct, if i.cross then Nothing else Just(liquidation),
    if balance > 0.0 then Just(Round4(i.notional / balance)) else Nothing,
    if bufferPct > 100.0 then GREEN else if bufferPct > 0.0 then AMBER else RED)
}

datatype Benefit = SIGNIFICANT | MODERATE | MINIMAL | NONE
datatype CrossIn = CrossIn(notionalA: real, imrA: real, notionalB: real, imrB: real, corr: real, weightA: Maybe<real>, weightB: Maybe<real>)
datatype Cross = Cross(wa: real, wb: real, siloed: real, shared: real, ratio: real, saved: real, benefit: Benefit)
function SharedTerm(siloed: real, corr: real, wa: real, wb: real, sq: real -> real): real { siloed * sq(MaxR(0.0, 1.0 + 2.0 * corr * wa * wb)) }
function CrossBlock(i: CrossIn, sq: real -> real): Cross {
  var total := i.notionalA + i.notionalB;
  var wa := if i.weightA.Just? then i.weightA.value else if total > 0.0 then i.notionalA / total else 0.5;
  var wb := if i.weightB.Just? then i.weightB.value else Clamp(1.0 - wa, Just(0.0), Just(1.0));
  var siloed := Round6(i.notionalA * i.imrA + i.notionalB * i.imrB);
  var shared := Round6(SharedTerm(siloed, i.corr, wa, wb, sq));
  var ratio := if siloed > 0.0 then Round4(shared / siloed) else 1.0;
  Cross(wa, wb, siloed, shared, ratio, Round6(siloed - shared),
    if ratio < 0.75 then SIGNIFICANT else if ratio <= 0.90 then MODERATE else if ratio < 1.0 then MINIMAL else NONE)
}

// ---- inputs of a valid request ----
function Num(v: Opt): real { if v.Some? && v.v.JNum? then v.v.r else 0.0 }
function EventOf(pp: Opt): Event {
  var e := Em(pp);
  EventBlock(P(e, "side") == Some(JStr(U("long"))), Num(P(e, "strike")), Num(P(e, "settlement_value")),
    NumOr(P(e, "unit_value"), Positive, 1.0), NumOr(P(e, "n_contracts"), NonNegative, 1.0), Given(P(e, "min_price"), Any), Given(P(e, "max_price"), Any))
}
function MarginInOf(pp: Opt): MarginIn {
  var m := Mg(pp);
  var v := Vmm(pp);
  MarginIn(P(m, "side") == Some(JStr(U("long"))), P(m, "margin_mode") == Some(JStr(U("cross"))), Num(P(m, "entry_price")), Num(P(m, "mark_price")),
    Num(P(m, "notional")), Num(P(m, "margin_posted")), Num(P(v, "imr")), Num(P(v, "mmr")))
}
function CrossInOf(pp: Opt): CrossIn {
  var m := MarginInOf(pp);
  var c := Cm(pp);
  CrossIn(m.notional, m.imr, Num(P(c, "position_b_notional")), NumOr(P(c, "position_b_imr"), Fraction, m.imr), Num(P(c, "correlation")),
    Given(P(c, "weight_a"), Unit), Given(P(c, "weight_b"), Unit))
}
function When(b: bool, s: string): seq<str> { if b then [U(s)] else [] }
function CrossFlags(ratio: real, corr: real): seq<str> {
  When(ratio < 1.0, "SUBOPTIMAL_MARGINING") + When(Abs(corr) < 0.2, "UNCORRELATED_POSITIONS") + When(corr > 0.5, "POSITIVE_CORRELATION")
}
function Flags(inRange: bool, posted: real, m: Margin, cross: seq<str>): seq<str> {
  When(!inRange, "EVENT_SETTLEMENT_OUT_OF_RANGE") + When(posted < m.initial, "MARGIN_BELOW_INITIAL")
  + When(m.balance < m.threshold, "MARGIN_BELOW_MAINTENANCE") + When(m.leverage.Just? && m.leverage.value > 10.0, "HIGH_LEVERAGE") + cross
}

datatype Out = Refused(issues: seq<Issue>) | Computed(event: Event, input: MarginIn, margin: Margin, crossIn: Maybe<CrossIn>, cross: Maybe<Cross>, flags: seq<str>)
function Compute(pp: Opt, sq: real -> real): Out {
  if |Issues(pp)| > 0 || !Acceptable(pp) || MarginInOf(pp).entry <= 0.0 then Refused(Issues(pp))
  else
    var e := EventOf(pp);
    var i := MarginInOf(pp);
    var m := MarginBlock(i);
    var ci := if HasCm(pp) then Just(CrossInOf(pp)) else Nothing;
    var c := if HasCm(pp) then Just(CrossBlock(CrossInOf(pp), sq)) else Nothing;
    Computed(e, i, m, ci, c, Flags(e.inRange, i.posted, m, if HasCm(pp) then CrossFlags(c.value.ratio, ci.value.corr) else []))
}

// ---- Output layout ----
function S(s: string): O { OStr(U(s)) }
function MR(m: Maybe<real>): O { if m.Just? then OReal(m.value) else ONull }
function WarningText(code: str): str {
  if code == U("EVENT_SETTLEMENT_OUT_OF_RANGE") then U("Event-market settlement value was outside the declared [min_price, max_price] range and was clamped before computing PnL.")
  else if code == U("MARGIN_BELOW_INITIAL") then U("Margin posted is below the initial margin required by the declared venue margin model.")
  else if code == U("MARGIN_BELOW_MAINTENANCE") then U("Margin balance is below the maintenance threshold; this position is eligible for liquidation.")
  else if code == U("HIGH_LEVERAGE") then U("Effective leverage exceeds 10x.")
  else if code == U("SUBOPTIMAL_MARGINING") then U("Cross-margining raises the combined requirement above the siloed total for this correlation and weighting.")
  else if code == U("UNCORRELATED_POSITIONS") then U("Correlation magnitude is below 0.2; cross-margining benefit is minimal for uncorrelated positions.")
  else if code == U("POSITIVE_CORRELATION") then U("Correlation exceeds 0.5; same-direction risk is not diversified away by cross-margining.")
  else code
}
function Strs(s: seq<str>): O { OArr(MapO((x: str) => OStr(x), s)) }
function EventO(e: Event): O {
  OObj([(U("side"), if e.long then S("long") else S("short")), (U("strike"), OReal(e.strike)), (U("settlement_value"), OReal(e.settlement)),
    (U("settlement_in_range"), OBool(e.inRange)), (U("unit_value"), OReal(e.unit)), (U("n_contracts"), OReal(e.n)), (U("settlement_delta"), OReal(e.delta)), (U("pnl"), OReal(e.pnl))])
}
function MarginO(pp: Opt, i: MarginIn, m: Margin): O {
  var v := Vmm(pp);
  var cls := if P(v, "class") == Some(JStr(U("offshore_perp"))) then U("offshore_perp") else U("regulated_dcm");
  var lbl := if P(v, "label").Some? && P(v, "label").v.JStr? then P(v, "label").v.s
    else if cls == U("offshore_perp") then U("Offshore perpetual venue class") else U("Regulated designated contract market class");
  OObj([(U("side"), if i.long then S("long") else S("short")), (U("margin_mode"), if i.cross then S("cross") else S("isolated")),
    (U("entry_price"), OReal(Round6(i.entry))), (U("mark_price"), OReal(Round6(i.mark))), (U("notional"), OReal(Round6(i.notional))), (U("margin_posted"), OReal(Round6(i.posted))),
    (U("venue_margin_model"), OObj([(U("class"), OStr(cls)), (U("label"), OStr(lbl)), (U("imr_pct"), OReal(Round4(i.imr * 100.0))), (U("mmr_pct"), OReal(Round4(i.mmr * 100.0)))])),
    (U("initial_margin_required"), OReal(m.initial)), (U("unrealized_pnl"), OReal(m.unrealized)), (U("margin_balance"), OReal(m.balance)),
    (U("maintenance_threshold"), OReal(m.threshold)), (U("buffer"), OReal(m.buffer)), (U("buffer_pct"), OReal(m.bufferPct)),
    (U("liquidation_price"), MR(m.liquidation)), (U("leverage_ratio"), MR(m.leverage)),
    (U("health"), match m.health case GREEN => S("GREEN") case AMBER => S("AMBER") case RED => S("RED")),
    (U("cross_margin_note"), if i.cross then S("Cross-margin: account-level liquidation fires when account value (incl. unrealized PnL) falls below the sum of each position's maintenance requirement. Leverage sets how much collateral is drawn, not the liquidation trigger.") else ONull)])
}
function CrossO(i: CrossIn, c: Cross): O {
  OObj([(U("position_a_notional"), OReal(Round6(i.notionalA))), (U("position_a_imr_pct"), OReal(Round4(i.imrA * 100.0))),
    (U("position_b_notional"), OReal(Round6(i.notionalB))), (U("position_b_imr_pct"), OReal(Round4(i.imrB * 100.0))), (U("correlation"), OReal(Round4(i.corr))),
    (U("weight_a"), OReal(Round4(c.wa))), (U("weight_b"), OReal(Round4(c.wb))), (U("siloed_margin"), OReal(c.siloed)), (U("shared_margin"), OReal(c.shared)),
    (U("efficiency_ratio"), OReal(c.ratio)), (U("capital_saved"), OReal(c.saved)),
    (U("benefit"), match c.benefit case SIGNIFICANT => S("SIGNIFICANT") case MODERATE => S("MODERATE") case MINIMAL => S("MINIMAL") case NONE => S("NONE"))])
}
function Render(pp: Opt, sq: real -> real): O {
  match Compute(pp, sq)
  case Refused(issues) => OObj([(U("input_valid"), OBool(false)),
    (U("input_issues"), OArr(MapO((x: Issue) => OObj([(U("field"), OStr(x.field)), (U("reason"), OStr(x.reason))]), issues))),
    (U("event_market"), ONull), (U("margin"), ONull), (U("cross_margin"), ONull),
    (U("warnings"), OArr([S("One or more inputs failed strict validation; no PnL, margin or cross-margin figure is computed. Correct every field named in input_issues and resubmit.")])),
    (U("compliance_flags"), OArr([S("INPUT_REFUSED")]))])
  case Computed(e, i, m, ci, c, flags) => OObj([(U("input_valid"), OBool(true)), (U("input_issues"), OArr([])),
    (U("event_market"), EventO(e)), (U("margin"), MarginO(pp, i, m)),
    (U("cross_margin"), if ci.Just? && c.Just? then CrossO(ci.value, c.value) else ONull),
    (U("warnings"), Strs(seq(|flags|, k requires 0 <= k < |flags| => WarningText(flags[k])))), (U("compliance_flags"), Strs(flags))])
}

// ---- Specification ----
lemma IssuesIff(pp: Opt)
  ensures Issues(pp) == [] <==> Acceptable(pp)
{
  EmIff(pp); MgIff(pp); CmIff(pp);
}
lemma EmIff(pp: Opt)
  ensures EmIssues(pp) == [] <==> EmValid(pp)
{
}
lemma MgIff(pp: Opt)
  ensures MgIssues(pp) == [] <==> MgValid(pp)
{
}
lemma CmIff(pp: Opt)
  ensures CmIssues(pp) == [] <==> CmValid(pp)
{
}
ghost predicate Near6(a: real, b: real) { -0.0000005 < a - b <= 0.0000005 }
ghost predicate Near4(a: real, b: real) { -0.00005 < a - b <= 0.00005 }
lemma R6(v: real)
  ensures Near6(Round6(v), v)
{
  reveal Round6();
}
lemma R4(v: real)
  ensures Near4(Round4(v), v)
{
  reveal Round4();
}
lemma Zero()
  ensures Round6(0.0) == 0.0
{
  reveal Round6();
}
ghost predicate EventOK(e: Event, pp: Opt) {
  var lo := Given(P(Em(pp), "min_price"), Any);
  var hi := Given(P(Em(pp), "max_price"), Any);
  var s := Num(P(Em(pp), "settlement_value"));
  var clamped := if lo.Just? && s < lo.value then lo.value else if hi.Just? && s > hi.value then hi.value else s;
  Near6(e.delta, clamped - Num(P(Em(pp), "strike")))
  && (e.inRange <==> clamped == s)
  && Near6(e.pnl, PnlTerm(e.long, e.delta, NumOr(P(Em(pp), "unit_value"), Positive, 1.0), NumOr(P(Em(pp), "n_contracts"), NonNegative, 1.0)))
}
lemma EventLemma(pp: Opt)
  requires EmValid(pp)
  ensures EventOK(EventOf(pp), pp)
{
  var e := EventOf(pp);
  var lo := Given(P(Em(pp), "min_price"), Any);
  var hi := Given(P(Em(pp), "max_price"), Any);
  var s := Num(P(Em(pp), "settlement_value"));
  var k := Num(P(Em(pp), "strike"));
  var u := NumOr(P(Em(pp), "unit_value"), Positive, 1.0);
  var n := NumOr(P(Em(pp), "n_contracts"), NonNegative, 1.0);
  BlockLemma(e.long, k, s, u, n, lo, hi);
}
lemma BlockLemma(long: bool, k: real, s: real, u: real, n: real, lo: Maybe<real>, hi: Maybe<real>)
  requires lo.Just? && hi.Just? ==> lo.value <= hi.value
  ensures var e := EventBlock(long, k, s, u, n, lo, hi);
    var clamped := if lo.Just? && s < lo.value then lo.value else if hi.Just? && s > hi.value then hi.value else s;
    e.long == long && Near6(e.delta, clamped - k) && (e.inRange <==> clamped == s) && Near6(e.pnl, PnlTerm(long, e.delta, u, n))
{
  var e := EventBlock(long, k, s, u, n, lo, hi);
  var d := Clamp(s, lo, hi) - k;
  R6(d);
  var y := PnlTerm(long, e.delta, u, n);
  R6(y);
  assert e.pnl == Round6(y);
}
ghost predicate FiguresOK(i: MarginIn, m: Margin) {
  Near6(m.initial, i.notional * i.imr) && Near6(m.threshold, i.notional * i.mmr)
  && Near6(m.balance, i.posted + m.unrealized) && Near6(m.buffer, m.balance - m.threshold)
  && (i.mark == i.entry ==> m.unrealized == 0.0)
}
ghost predicate HealthOK(m: Margin) {
  (m.threshold > 0.0 ==> Near4(m.bufferPct, m.buffer / m.threshold * 100.0)) && (m.threshold <= 0.0 ==> m.health == RED)
  && (m.health == GREEN <==> m.bufferPct > 100.0) && (m.health == RED <==> m.bufferPct <= 0.0)
}
ghost predicate LiquidationOK(i: MarginIn, m: Margin)
  requires i.entry > 0.0
{
  (m.liquidation.Nothing? <==> i.cross)
  && (m.liquidation.Just? ==> Near6(m.liquidation.value, i.entry - (if i.long then 1.0 else -1.0) * (i.posted - m.threshold) / Units(i.notional, i.entry)))
}
ghost predicate LeverageOK(i: MarginIn, m: Margin) {
  (m.leverage.Just? <==> m.balance > 0.0) && (m.leverage.Just? ==> Near4(m.leverage.value, i.notional / m.balance))
}
lemma FlatPrice(i: MarginIn)
  requires i.entry > 0.0 && i.mark == i.entry
  ensures Unrealized(i) == 0.0
{
  var sign := if i.long then 1.0 else -1.0;
  assert sign * (i.mark - i.entry) == 0.0;
}
lemma FiguresLemma(i: MarginIn)
  requires i.entry > 0.0
  ensures FiguresOK(i, MarginBlock(i))
{
  var m := MarginBlock(i);
  var x := i.notional * i.imr;
  var y := i.notional * i.mmr;
  R6(x); R6(y); R6(i.posted + m.unrealized); R6(m.balance - m.threshold);
  assert m.initial == Round6(x);
  assert m.threshold == Round6(y);
  assert m.unrealized == Round6(Unrealized(i));
  assert m.balance == Round6(i.posted + m.unrealized);
  assert m.buffer == Round6(m.balance - m.threshold);
  if i.mark == i.entry { FlatPrice(i); Zero(); }
}
lemma HealthLemma(i: MarginIn)
  requires i.entry > 0.0
  ensures HealthOK(MarginBlock(i))
{
  var m := MarginBlock(i);
  if m.threshold > 0.0 { var q := m.buffer / m.threshold * 100.0; R4(q); }
}
lemma LiquidationLemma(i: MarginIn)
  requires i.entry > 0.0
  ensures LiquidationOK(i, MarginBlock(i))
{
  var m := MarginBlock(i);
  var x := i.entry - (if i.long then 1.0 else -1.0) * (i.posted - m.threshold) / Units(i.notional, i.entry);
  R6(x);
}
lemma LeverageLemma(i: MarginIn)
  requires i.entry > 0.0
  ensures LeverageOK(i, MarginBlock(i))
{
  var m := MarginBlock(i);
  if m.balance > 0.0 { var q := i.notional / m.balance; R4(q); }
}
ghost predicate CrossOK(i: CrossIn, c: Cross, sq: real -> real) {
  Near6(c.siloed, i.notionalA * i.imrA + i.notionalB * i.imrB)
  && Near6(c.shared, SharedTerm(c.siloed, i.corr, c.wa, c.wb, sq))
  && (c.siloed > 0.0 ==> Near4(c.ratio, c.shared / c.siloed)) && (c.siloed <= 0.0 ==> c.ratio == 1.0)
  && Near6(c.saved, c.siloed - c.shared)
}
ghost predicate WeightsOK(i: CrossIn, c: Cross) {
  (i.weightA.Just? ==> c.wa == i.weightA.value) && (i.weightB.Just? ==> c.wb == i.weightB.value)
  && (i.weightA.Nothing? && i.notionalA + i.notionalB > 0.0 ==> c.wa == i.notionalA / (i.notionalA + i.notionalB))
  && (i.weightB.Nothing? && 0.0 <= c.wa <= 1.0 ==> c.wa + c.wb == 1.0)
}
ghost predicate BenefitOK(c: Cross) {
  (c.benefit == SIGNIFICANT <==> c.ratio < 0.75) && (c.benefit == MODERATE <==> 0.75 <= c.ratio <= 0.90)
  && (c.benefit == MINIMAL <==> 0.90 < c.ratio < 1.0) && (c.benefit == NONE <==> c.ratio >= 1.0)
}
lemma CrossLemma(i: CrossIn, sq: real -> real)
  ensures CrossOK(i, CrossBlock(i, sq), sq)
{
  var c := CrossBlock(i, sq);
  var x := i.notionalA * i.imrA + i.notionalB * i.imrB;
  R6(x);
  assert c.siloed == Round6(x);
  var y := SharedTerm(c.siloed, i.corr, c.wa, c.wb, sq);
  R6(y);
  assert c.shared == Round6(y);
  R6(c.siloed - c.shared);
  assert c.saved == Round6(c.siloed - c.shared);
  if c.siloed > 0.0 { var q := c.shared / c.siloed; R4(q); assert c.ratio == Round4(q); }
}
lemma WeightsLemma(i: CrossIn, sq: real -> real)
  ensures WeightsOK(i, CrossBlock(i, sq)) && BenefitOK(CrossBlock(i, sq))
{
}
ghost predicate FlagsOK(flags: seq<str>, inRange: bool, posted: real, m: Margin) {
  (U("EVENT_SETTLEMENT_OUT_OF_RANGE") in flags <==> !inRange)
  && (U("MARGIN_BELOW_INITIAL") in flags <==> posted < m.initial)
  && (U("MARGIN_BELOW_MAINTENANCE") in flags <==> m.balance < m.threshold)
  && (U("HIGH_LEVERAGE") in flags <==> m.leverage.Just? && m.leverage.value > 10.0)
}
ghost predicate CrossFlagsOK(flags: seq<str>, ci: CrossIn, c: Cross) {
  (U("SUBOPTIMAL_MARGINING") in flags <==> c.ratio < 1.0)
  && (U("UNCORRELATED_POSITIONS") in flags <==> -0.2 < ci.corr < 0.2)
  && (U("POSITIVE_CORRELATION") in flags <==> ci.corr > 0.5)
}
lemma Lengths()
  ensures |U("EVENT_SETTLEMENT_OUT_OF_RANGE")| == 29 && |U("MARGIN_BELOW_INITIAL")| == 20 && |U("MARGIN_BELOW_MAINTENANCE")| == 24 && |U("HIGH_LEVERAGE")| == 13
  ensures |U("SUBOPTIMAL_MARGINING")| == 20 && |U("UNCORRELATED_POSITIONS")| == 22 && |U("POSITIVE_CORRELATION")| == 20
  ensures U("MARGIN_BELOW_INITIAL")[0] == 77 && U("SUBOPTIMAL_MARGINING")[0] == 83 && U("POSITIVE_CORRELATION")[0] == 80
{
}
lemma FlagLemma(inRange: bool, posted: real, m: Margin, ratio: real, corr: real, has: bool)
  ensures var cross := if has then CrossFlags(ratio, corr) else []; var f := Flags(inRange, posted, m, cross);
    (U("EVENT_SETTLEMENT_OUT_OF_RANGE") in f <==> !inRange) && (U("MARGIN_BELOW_INITIAL") in f <==> posted < m.initial)
    && (U("MARGIN_BELOW_MAINTENANCE") in f <==> m.balance < m.threshold) && (U("HIGH_LEVERAGE") in f <==> m.leverage.Just? && m.leverage.value > 10.0)
    && (has ==> (U("SUBOPTIMAL_MARGINING") in f <==> ratio < 1.0) && (U("UNCORRELATED_POSITIONS") in f <==> -0.2 < corr < 0.2) && (U("POSITIVE_CORRELATION") in f <==> corr > 0.5))
{
  Lengths();
}

method TwinCompute(pp: Opt, sq: real -> real) returns (o: Out)
  ensures o.Computed? <==> Acceptable(pp)
  ensures o.Refused? ==> o.issues == Issues(pp) && |o.issues| > 0
  ensures o.Computed? ==> o.input == MarginInOf(pp) && o.input.entry > 0.0
  ensures o.Computed? ==> EventOK(o.event, pp)
  ensures o.Computed? ==> FiguresOK(o.input, o.margin)
  ensures o.Computed? ==> HealthOK(o.margin)
  ensures o.Computed? ==> LiquidationOK(o.input, o.margin)
  ensures o.Computed? ==> LeverageOK(o.input, o.margin)
  ensures o.Computed? ==> (o.cross.Just? <==> HasCm(pp)) && (o.crossIn.Just? <==> HasCm(pp))
  ensures o.Computed? && HasCm(pp) ==> o.crossIn.value == CrossInOf(pp)
  ensures o.Computed? && HasCm(pp) ==> CrossOK(o.crossIn.value, o.cross.value, sq)
  ensures o.Computed? && HasCm(pp) ==> WeightsOK(o.crossIn.value, o.cross.value)
  ensures o.Computed? && HasCm(pp) ==> BenefitOK(o.cross.value)
  ensures o.Computed? ==> FlagsOK(o.flags, o.event.inRange, o.input.posted, o.margin)
  ensures o.Computed? && HasCm(pp) ==> CrossFlagsOK(o.flags, o.crossIn.value, o.cross.value)
{
  IssuesIff(pp);
  o := Compute(pp, sq);
  if o.Computed? {
    EventLemma(pp);
    FiguresLemma(o.input); HealthLemma(o.input); LiquidationLemma(o.input); LeverageLemma(o.input);
    if HasCm(pp) { CrossLemma(CrossInOf(pp), sq); WeightsLemma(CrossInOf(pp), sq); }
    FlagLemma(o.event.inRange, o.input.posted, o.margin, if HasCm(pp) then o.cross.value.ratio else 0.0, if HasCm(pp) then o.crossIn.value.corr else 0.0, HasCm(pp));
  }
}

method AssertSpec(pp: Opt, sq: real -> real)
{
  hide *;
  var o := TwinCompute(pp, sq);
  assert o.Computed? <==> Acceptable(pp);
  assert o.Refused? ==> o.issues == Issues(pp) && |o.issues| > 0;
  assert o.Computed? ==> o.input == MarginInOf(pp) && o.input.entry > 0.0;
  assert o.Computed? ==> EventOK(o.event, pp);
  assert o.Computed? ==> FiguresOK(o.input, o.margin);
  assert o.Computed? ==> HealthOK(o.margin);
  assert o.Computed? ==> LiquidationOK(o.input, o.margin);
  assert o.Computed? ==> LeverageOK(o.input, o.margin);
  assert o.Computed? ==> (o.cross.Just? <==> HasCm(pp)) && (o.crossIn.Just? <==> HasCm(pp));
  assert o.Computed? && HasCm(pp) ==> o.crossIn.value == CrossInOf(pp);
  assert o.Computed? && HasCm(pp) ==> CrossOK(o.crossIn.value, o.cross.value, sq);
  assert o.Computed? && HasCm(pp) ==> WeightsOK(o.crossIn.value, o.cross.value);
  assert o.Computed? && HasCm(pp) ==> BenefitOK(o.cross.value);
  assert o.Computed? ==> FlagsOK(o.flags, o.event.inRange, o.input.posted, o.margin);
  assert o.Computed? && HasCm(pp) ==> CrossFlagsOK(o.flags, o.crossIn.value, o.cross.value);
}

// Witnesses: concrete values, so the definitions cannot be emptied.
lemma Witnesses()
  ensures Round6(0.0000015) == 0.000002 && Round4(-0.00015) == -0.0001 && Clamp(5.0, Just(6.0), Nothing) == 6.0 && Clamp(5.0, Nothing, Just(4.0)) == 4.0
  ensures Holds(Fraction, 1.0) && !Holds(Fraction, 0.0) && !Holds(Positive, 0.0) && Holds(NonNegative, 0.0) && !Holds(Correlation, 1.5) && !Holds(Unit, -0.5)
  ensures Units(0.0, 2.0) == 1.0 && !Holds(Correlation, -1.5) && PnlTerm(false, 1.0, 1.0, 1.0) == -1.0
  ensures SharedTerm(1.0, 1.0, 0.5, 0.5, x => x) == 1.5
  ensures Unrealized(MarginIn(true, false, 2.0, 3.0, 4.0, 0.0, 0.5, 0.5)) == 2.0
  ensures Near6(1.0, 1.0) && !Near6(1.0, 1.1) && !Near4(1.0, 1.1)
{
  reveal Round6(), Round4();
}
