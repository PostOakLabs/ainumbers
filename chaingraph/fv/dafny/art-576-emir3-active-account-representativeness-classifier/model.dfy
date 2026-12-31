// Dafny model of compute() for art-576-emir3-active-account-representativeness-classifier.
// policy_parameters goes in as one JSON value (None when absent). Text is a sequence of UTF-16 code units.
// Each input number is a double; the driver passes its exact value, and the model works in exact arithmetic.
// Layout: the model's functions, then TwinCompute with its ensures, then the specification's own copies of
// those functions (prefixed S), the lemmas tying them together, and a small shared library (JSON lookup,
// trim, digit text and JavaScript's number-to-text).

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MNum = NoNum | ANum(r: real)
datatype V = Exempt | Indet | NotMet | Met
datatype Rej = Rej(where: seq<int>, reason: seq<int>, supplied: J)
datatype Trade = Trade(id: seq<int>, cls: seq<int>, cat: seq<int>, bucket: seq<int>, cleared: bool)
datatype Desig = Desig(cls: seq<int>, bucket: seq<int>, rel: bool)
datatype Sub = Sub(cls: seq<int>, bucket: seq<int>, raw: int, rpm: real, ann: real, met: bool, basis: seq<int>, pk: int)
datatype Dt = Dt(y: int, m: int, d: int, iso: seq<int>)
datatype MDt = NoDt | ADt(dt: Dt)
datatype Out = Out(cp: seq<int>, asOf: MText, inPln: bool, inStir: bool, aa: V, aaReason: seq<int>, rep: V, repReason: seq<int>,
  notional: MNum, threshold: int, subs: seq<Sub>, rw: V, rwReason: seq<int>, deadline: MText, start: MText, end: MText, subDate: MText,
  trades: seq<Trade>, buckets: seq<(seq<int>, int)>, desigs: seq<Desig>, rejected: seq<Rej>, rationale: seq<seq<int>>,
  citations: J, notProven: J, fence: seq<int>, note: seq<int>)

// ---- Classes (RTS Annex I tables) ----
function ClassIdx(c: seq<int>): int {
  if c == U("eur_fixed_float") then 0 else if c == U("eur_ois") then 1 else if c == U("eur_fra") then 2 else if c == U("pln_fixed_float") then 3
  else if c == U("pln_fra") then 4 else if c == U("eur_stir_euribor") then 5 else if c == U("eur_stir_ester") then 6 else -1
}
function SizeBounds(i: int): seq<nat> { if i == 0 then [25, 50] else if i == 1 then [25, 100] else if i == 2 then [75, 200] else [] }
function MatBounds(i: int): seq<nat> { if i == 0 then [60, 120, 180] else if i == 1 then [12, 24, 60] else if i == 2 then [6, 12, 18] else if i >= 5 then [6, 12, 24] else [] }
function CatOf(i: int): seq<int> { if i <= 4 then U("eur_pln_ird") else U("eur_stir") }
function SizeLabel(b: seq<nat>, n: int): seq<int> requires |b| == 2 {
  if n <= b[0] * 100000000 then U("[0-") + Digits(b[0]) + U("M]") else if n <= b[1] * 100000000 then U("(") + Digits(b[0]) + U("-") + Digits(b[1]) + U("M]") else U("(") + Digits(b[1]) + U("M+)")
}
function MatLabel(b: seq<nat>, n: int): seq<int> requires |b| == 3 {
  if n <= b[0] then U("[0-") + Digits(b[0]) + U("mo]") else if n <= b[1] then U("(") + Digits(b[0]) + U("-") + Digits(b[1]) + U("mo]")
  else if n <= b[2] then U("(") + Digits(b[1]) + U("-") + Digits(b[2]) + U("mo]") else U("(") + Digits(b[2]) + U("mo+)")
}

// ---- Rejections ----
function IntRej(v: Opt, w: seq<int>): seq<Rej> {
  if SafeInt(v) then []
  else if v.None? || v.v == JNull || v.v == JStr([]) then [Rej(w, U("absent"), JNull)]
  else if v.v.JNum? then [Rej(w, U("not a safe integer"), v.v)]
  else [Rej(w, U("expected an integer, got ") + TypeOf(v.v), JStr(JSString(v.v)))]
}
function BoolRej(v: Opt, w: seq<int>, reason: seq<int>): seq<Rej> {
  if IsBool(v) then [] else [Rej(w, reason, if v.None? then JNull else JStr(JSString(v.v)))]
}
function Where(pre: seq<int>, i: nat, f: seq<int>): seq<int> { pre + U("[") + Digits(i) + U("].") + f }

// ---- Trades ----
function TradeRej(x: J, i: nat): seq<Rej> {
  var c := StrOr(GetJ(x, U("class")), []);
  var ci := ClassIdx(c);
  if ci < 0 then [Rej(Where(U("trades"), i, U("class")), if c == [] then U("absent") else U("not one of eur_fixed_float, eur_ois, eur_fra, pln_fixed_float, pln_fra, eur_stir_euribor, eur_stir_ester"), if c == [] then JNull else JStr(c))]
  else
    var nr := if |SizeBounds(ci)| > 0 then IntRej(GetJ(x, U("trade_notional_minor_units")), Where(U("trades"), i, U("trade_notional_minor_units"))) else [];
    if nr != [] then nr
    else if |MatBounds(ci)| > 0 then IntRej(GetJ(x, U("maturity_months")), Where(U("trades"), i, U("maturity_months"))) else []
}
function TradeOf(x: J, i: nat): Trade {
  var c := StrOr(GetJ(x, U("class")), []);
  var ci := ClassIdx(c);
  var n := GetJ(x, U("trade_notional_minor_units"));
  var m := GetJ(x, U("maturity_months"));
  var sl := if |SizeBounds(ci)| == 2 && SafeInt(n) then SizeLabel(SizeBounds(ci), n.v.r.Floor) else U("any");
  var ml := if |MatBounds(ci)| == 3 && SafeInt(m) then MatLabel(MatBounds(ci), m.v.r.Floor) else U("any");
  Trade(StrOr(GetJ(x, U("trade_id")), U("TRADE-") + Digits(i + 1)), c, CatOf(ci), c + U(":") + sl + U(":") + ml, GetJ(x, U("cleared")) == Some(JBool(true)))
}
function Trades(ts: seq<J>, i: nat): seq<Trade> decreases |ts| - i {
  if i >= |ts| then [] else (if TradeRej(ts[i], i) == [] then [TradeOf(ts[i], i)] else []) + Trades(ts, i + 1)
}
function TradesRej(ts: seq<J>, i: nat): seq<Rej> decreases |ts| - i {
  if i >= |ts| then [] else TradeRej(ts[i], i) + TradesRej(ts, i + 1)
}

// ---- Cleared-trade counts per bucket, in first-appearance order ----
function AddB(bs: seq<(seq<int>, int)>, b: seq<int>): seq<(seq<int>, int)> decreases |bs| {
  if |bs| == 0 then [(b, 1)] else if bs[0].0 == b then [(b, bs[0].1 + 1)] + bs[1..] else [bs[0]] + AddB(bs[1..], b)
}
function BucketsFrom(ts: seq<Trade>, i: nat, acc: seq<(seq<int>, int)>): seq<(seq<int>, int)> decreases |ts| - i {
  if i >= |ts| then acc else BucketsFrom(ts, i + 1, if ts[i].cleared then AddB(acc, ts[i].bucket) else acc)
}
function CountOf(bs: seq<(seq<int>, int)>, b: seq<int>): int decreases |bs| { if |bs| == 0 then 0 else if bs[0].0 == b then bs[0].1 else CountOf(bs[1..], b) }

// ---- Designations ----
function DesigRej(x: J, i: nat): seq<Rej> {
  var c := StrOr(GetJ(x, U("class")), []);
  if ClassIdx(c) < 0 then [Rej(Where(U("subcategory_designations"), i, U("class")), U("not a recognised class"), if c == [] then JNull else JStr(c))]
  else if StrOr(GetJ(x, U("bucket_id")), []) == [] then [Rej(Where(U("subcategory_designations"), i, U("bucket_id")), U("absent"), JNull)]
  else []
}
function Desigs(ds: seq<J>, i: nat): seq<Desig> decreases |ds| - i {
  if i >= |ds| then [] else
  (if DesigRej(ds[i], i) == [] then [Desig(StrOr(GetJ(ds[i], U("class")), []), StrOr(GetJ(ds[i], U("bucket_id")), []), GetJ(ds[i], U("most_relevant")) == Some(JBool(true)))] else []) + Desigs(ds, i + 1)
}
function DesigsRej(ds: seq<J>, i: nat): seq<Rej> decreases |ds| - i {
  if i >= |ds| then [] else DesigRej(ds[i], i) + DesigsRej(ds, i + 1)
}

// ---- Representativeness ----
predicate InScopeCls(c: seq<int>, pln: bool, stir: bool) { (pln && CatOf(ClassIdx(c)) == U("eur_pln_ird")) || (stir && CatOf(ClassIdx(c)) == U("eur_stir")) }
function Relevant(ds: seq<Desig>, pln: bool, stir: bool): seq<Desig> decreases |ds| {
  if |ds| == 0 then [] else (if ds[0].rel && InScopeCls(ds[0].cls, pln, stir) then [ds[0]] else []) + Relevant(ds[1..], pln, stir)
}
// The kernel looks counts up in a plain object, so a bucket_id naming a property of Object.prototype finds
// that property instead of a count: 1 for __proto__ (an object), 2 for the inherited functions, else 0.
function ProtoKind(b: seq<int>): int {
  if b == U("__proto__") then 1
  else if b in [U("constructor"), U("__defineGetter__"), U("__defineSetter__"), U("hasOwnProperty"), U("__lookupGetter__"), U("__lookupSetter__"), U("isPrototypeOf"), U("propertyIsEnumerable"), U("toString"), U("valueOf"), U("toLocaleString")] then 2
  else 0
}
function SubsOf(ds: seq<Desig>, bs: seq<(seq<int>, int)>, p: real): seq<Sub> requires p > 0.0 decreases |ds| {
  if |ds| == 0 then [] else
  (var raw := CountOf(bs, ds[0].bucket); [Sub(ds[0].cls, ds[0].bucket, raw, p, (raw * 12) as real / p, (raw * 12) as real / p >= 5.0, BASIS, ProtoKind(ds[0].bucket))]) + SubsOf(ds[1..], bs, p)
}
predicate AllMet(ss: seq<Sub>) { forall k :: 0 <= k < |ss| ==> ss[k].met }
function ClsWith(cs: seq<seq<int>>, ds: seq<Desig>): nat decreases |cs| {
  if |cs| == 0 then 0 else (if exists k :: 0 <= k < |ds| && ds[k].cls == cs[0] then 1 else 0) + ClsWith(cs[1..], ds)
}
predicate RpmOk(x: Opt) { SafeInt(x) && x.v.r > 0.0 }

// ---- Dates (Date.UTC day numbers; a two-digit year 0-99 counts as 1900-1999, days past a month's end roll over) ----
predicate IsoShape(s: seq<int>) { |s| == 10 && s[4] == 45 && s[7] == 45 && forall i :: 0 <= i < 10 && i != 4 && i != 7 ==> IsDigit(s[i]) }
function Dg(c: int): int { c - 48 }
function YearOf(s: seq<int>): int requires |s| == 10 { Dg(s[0]) * 1000 + Dg(s[1]) * 100 + Dg(s[2]) * 10 + Dg(s[3]) }
function MonthOf(s: seq<int>): int requires |s| == 10 { Dg(s[5]) * 10 + Dg(s[6]) }
function DayOf(s: seq<int>): int requires |s| == 10 { Dg(s[8]) * 10 + Dg(s[9]) }
predicate ShapeOk(x: Opt) { x.Some? && x.v.JStr? && IsoShape(Trim(x.v.s)) }
predicate RangeOk(s: seq<int>) requires |s| == 10 { 1 <= MonthOf(s) <= 12 && 1 <= DayOf(s) <= 31 }
function DateOf(x: Opt): MDt {
  if ShapeOk(x) && RangeOk(Trim(x.v.s)) then (var t := Trim(x.v.s); ADt(Dt(YearOf(t), MonthOf(t), DayOf(t), t))) else NoDt
}
function DateRej(x: Opt, w: seq<int>): seq<Rej> {
  if !ShapeOk(x) then [Rej(w, U("not an ISO YYYY-MM-DD date string"), if x.None? || x.v == JNull then JNull else JStr(JSString(x.v)))]
  else if !RangeOk(Trim(x.v.s)) then [Rej(w, U("month/day out of range"), x.v)]
  else []
}
function DN(y0: int, m: int, d: int): int {
  var yy := if 0 <= y0 <= 99 then 1900 + y0 else y0;
  var y := if m <= 2 then yy - 1 else yy;
  var era := y / 400;
  var yoe := y - era * 400;
  var mp := (m + 9) % 12;
  era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + (153 * mp + 2) / 5 + d - 1 - 719468
}
function Day(t: Dt): int { DN(t.y, t.m, t.d) }
function Cand(y: int, m: int): Dt { Dt(y, m, 31, IntText(y) + (if m == 1 then U("-01-31") else U("-07-31"))) }
const ANCHOR: Dt := Dt(2026, 7, 31, U("2026-07-31"))
// The smallest candidate on or after the day, else the largest candidate.
function MinGe(cs: seq<Dt>, t: int, best: MDt): MDt decreases |cs| {
  if |cs| == 0 then best else MinGe(cs[1..], t, if Day(cs[0]) >= t && (best.NoDt? || Day(cs[0]) < Day(best.dt)) then ADt(cs[0]) else best)
}
function MaxOf(cs: seq<Dt>, best: Dt): Dt decreases |cs| { if |cs| == 0 then best else MaxOf(cs[1..], if Day(cs[0]) > Day(best) then cs[0] else best) }
function NextDl(a: Dt): Dt {
  var cs := [Cand(a.y, 1), Cand(a.y, 7), Cand(a.y + 1, 1), Cand(a.y + 1, 7)];
  var g := MinGe(cs, Day(a), NoDt);
  var n := if g.ADt? then g.dt else MaxOf(cs, cs[0]);
  if Day(n) < Day(ANCHOR) then ANCHOR else n
}
function Six(d: Dt): Dt { if d.m == 1 then Cand(d.y - 1, 7) else Cand(d.y, 1) }

// ---- Texts ----
function VT(v: V): seq<int> { match v case Exempt => U("EXEMPT") case Indet => U("INDETERMINATE") case NotMet => U("NOT_MET") case Met => U("MET") }
function BT(b: bool): seq<int> { if b then U("true") else U("false") }
function AAReason(v: V, estTrue: bool): seq<int> {
  match v
  case Exempt => U("Neither in-scope category (Art 7a(6)(a) EUR/PLN IRD, (b) EUR STIR) is declared as exceeding the clearing threshold, so the Article 7a(1) active-account obligation does not apply.")
  case Indet => if !estTrue then U("active_account.established was not declared as a boolean, so active-account status cannot be classified.") else U("An active account is declared established but whether the CCP is Article-14-authorised was not declared as a boolean.")
  case NotMet => if estTrue then U("An active account is declared established, but the CCP holding it is declared NOT Article-14-authorised, so Article 7a(1) is not satisfied.") else U("The counterparty is in scope of Article 7a(1) and no active account is declared as established.")
  case Met => U("An active account is declared established at an Article-14-authorised CCP.")
}

// ---- The output, field by field ----
function InPln(pp: Opt): bool { Get(Get(pp, U("clearing_threshold_exceeded")), U("eur_pln_ird")) == Some(JBool(true)) }
function InStir(pp: Opt): bool { Get(Get(pp, U("clearing_threshold_exceeded")), U("eur_stir")) == Some(JBool(true)) }
function AnyIn(pp: Opt): bool { InPln(pp) || InStir(pp) }
function Est(pp: Opt): Opt { Get(Get(pp, U("active_account")), U("established")) }
function Ccp(pp: Opt): Opt { Get(Get(pp, U("active_account")), U("ccp_article14_authorised")) }
opaque function AAOf(pp: Opt): V {
  if !AnyIn(pp) then Exempt else if !IsBool(Est(pp)) then Indet else if Est(pp) == Some(JBool(false)) then NotMet else if !IsBool(Ccp(pp)) then Indet else if Ccp(pp) == Some(JBool(false)) then NotMet else Met
}
function AARej(pp: Opt): seq<Rej> {
  if !AnyIn(pp) then [] else if !IsBool(Est(pp)) then BoolRej(Est(pp), U("active_account.established"), U("absent or not boolean"))
  else if Est(pp) == Some(JBool(false)) then [] else BoolRej(Ccp(pp), U("active_account.ccp_article14_authorised"), U("absent or not boolean"))
}
opaque function TradesOf(pp: Opt): seq<Trade> { Trades(Arr(Get(pp, U("trades"))), 0) }
opaque function BucketsOf(pp: Opt): seq<(seq<int>, int)> { BucketsFrom(TradesOf(pp), 0, []) }
opaque function DesigsOf(pp: Opt): seq<Desig> { Desigs(Arr(Get(pp, U("subcategory_designations"))), 0) }
function Rpm(pp: Opt): Opt { Get(pp, U("reference_period_months")) }
function Nv(pp: Opt): Opt { Get(pp, U("notional_clearing_volume_minor_units")) }
function RelOf(pp: Opt): seq<Desig> { Relevant(DesigsOf(pp), InPln(pp), InStir(pp)) }
opaque function SubsF(pp: Opt): seq<Sub> {
  if AnyIn(pp) && SafeInt(Nv(pp)) && Nv(pp).v.r >= 600000000000.0 && |RelOf(pp)| > 0 && RpmOk(Rpm(pp)) then SubsOf(RelOf(pp), BucketsOf(pp), Rpm(pp).v.r) else []
}
opaque function RepOf(pp: Opt): V {
  if !AnyIn(pp) then Exempt else if !SafeInt(Nv(pp)) then Indet else if Nv(pp).v.r < 600000000000.0 then Exempt else if |RelOf(pp)| == 0 then Indet else if !RpmOk(Rpm(pp)) then Indet else if AllMet(SubsF(pp)) then Met else NotMet
}
opaque function RepReason(pp: Opt): seq<int> {
  if !AnyIn(pp) then U("No in-scope category is declared as exceeding the clearing threshold, so the Article 7a(4) representativeness obligation does not apply.")
  else if !SafeInt(Nv(pp)) then U("notional_clearing_volume_minor_units was not declared, so the EUR 6 billion Article 7a(4) threshold gate cannot be evaluated.")
  else if Nv(pp).v.r < 600000000000.0 then U("Declared notional clearing volume outstanding is below the EUR 6 billion Article 7a(4) threshold, so the representativeness obligation does not apply.")
  else if |RelOf(pp)| == 0 then U("The counterparty is above the EUR 6 billion threshold and in scope, but no most-relevant subcategory designations were declared for any in-scope class, so representativeness cannot be classified.")
  else if !RpmOk(Rpm(pp)) then U("reference_period_months was not declared, so the annual-average trade count cannot be computed.")
  else if AllMet(SubsF(pp)) then U("Every declared most-relevant subcategory across the ") + Digits(ClsWith(CLASSES, RelOf(pp))) + U(" in-scope class(es) with a designation reaches an annualized average of at least five cleared trades.")
  else U("At least one declared most-relevant subcategory falls below an annualized average of five cleared trades.")
}
function AsOfDt(pp: Opt): MDt { DateOf(Get(pp, U("as_of_date"))) }
function Sx(pp: Opt): Opt { Get(pp, U("reporting_submission_date")) }
predicate SGiven(pp: Opt) { !(Sx(pp).None? || Sx(pp).v == JNull || Sx(pp).v == JStr([])) }
function SubDt(pp: Opt): MDt { if SGiven(pp) then DateOf(Sx(pp)) else NoDt }
function Dl(pp: Opt): Dt { if AsOfDt(pp).ADt? then NextDl(AsOfDt(pp).dt) else ANCHOR }
opaque function RwOf(pp: Opt): V {
  if AsOfDt(pp).NoDt? then Indet else if !AnyIn(pp) then Exempt else if SubDt(pp).NoDt? then Indet else if Day(SubDt(pp).dt) <= Day(Dl(pp)) then Met else NotMet
}
opaque function RwReason(pp: Opt): seq<int> {
  if AsOfDt(pp).NoDt? then U("as_of_date was not a usable ISO date, so the applicable RTS Article 10 reporting deadline cannot be located.")
  else if !AnyIn(pp) then U("No in-scope category is declared as exceeding the clearing threshold, so no RTS Article 10 reporting obligation applies.")
  else if SubDt(pp).NoDt? then U("No reporting_submission_date was declared to check against the applicable deadline of ") + Dl(pp).iso + U(".")
  else if Day(SubDt(pp).dt) <= Day(Dl(pp)) then U("The declared submission date ") + SubDt(pp).dt.iso + U(" is on or before the applicable RTS Article 10 deadline of ") + Dl(pp).iso + U(".")
  else U("The declared submission date ") + SubDt(pp).dt.iso + U(" is after the applicable RTS Article 10 deadline of ") + Dl(pp).iso + U(".")
}
function Supp(x: Opt): J { if x.None? then JNull else JStr(JSString(x.v)) }
opaque function RejOf(pp: Opt): seq<Rej> {
  DateRej(Get(pp, U("as_of_date")), U("as_of_date"))
  + BoolRej(Get(Get(pp, U("clearing_threshold_exceeded")), U("eur_pln_ird")), U("clearing_threshold_exceeded.eur_pln_ird"), U("absent or not boolean; treated as not exceeded"))
  + BoolRej(Get(Get(pp, U("clearing_threshold_exceeded")), U("eur_stir")), U("clearing_threshold_exceeded.eur_stir"), U("absent or not boolean; treated as not exceeded"))
  + AARej(pp) + TradesRej(Arr(Get(pp, U("trades"))), 0)
  + (if RpmOk(Rpm(pp)) then [] else [Rej(U("reference_period_months"), U("absent or not a positive integer"), Supp(Rpm(pp)))])
  + DesigsRej(Arr(Get(pp, U("subcategory_designations"))), 0)
  + (if !SafeInt(Nv(pp)) && AnyIn(pp) then [Rej(U("notional_clearing_volume_minor_units"), U("absent or not a safe integer"), Supp(Nv(pp)))] else [])
  + (if SGiven(pp) then DateRej(Sx(pp), U("reporting_submission_date")) else [])
}
opaque function CpOf(pp: Opt): seq<int> { StrOr(Get(pp, U("counterparty_ref")), U("UNSTATED")) }
opaque function RatOf(pp: Opt): (r: seq<seq<int>>) ensures |r| == (if |RejOf(pp)| > 0 then 7 else 6) {
  var nr := |RejOf(pp)|;
  [U("EMIR Article 7a Active Account Requirement posture classified for counterparty reference ") + CpOf(pp) + (if AsOfDt(pp).ADt? then U(" as of ") + AsOfDt(pp).dt.iso else []) + U("."),
    U("In-scope categories: EUR/PLN interest rate derivatives = ") + BT(InPln(pp)) + U(", EUR short-term interest rate derivatives = ") + BT(InStir(pp)) + U(" (Article 7a(6))."),
    U("Active-account obligation (Article 7a(1)): ") + VT(AAOf(pp)) + U(". ") + AAReason(AAOf(pp), Est(pp) == Some(JBool(true))),
    U("Representativeness obligation (Article 7a(4)): ") + VT(RepOf(pp)) + U(". ") + RepReason(pp),
    U("Reporting window (RTS Article 10): ") + VT(RwOf(pp)) + U(". ") + RwReason(pp)]
  + (if nr > 0 then [Digits(nr) + (if nr == 1 then U(" supplied value was") else U(" supplied values were")) + U(" not usable and ") + (if nr == 1 then U("was") else U("were")) + U(" treated as absent or excluded, never silently guessed toward a MET/EXEMPT verdict. Each one is named in rejected_inputs.")] else [])
  + [LAST_LINE]
}
opaque function AsOfT(pp: Opt): MText { if AsOfDt(pp).ADt? then AText(AsOfDt(pp).dt.iso) else NoText }
opaque function AAReasonOf(pp: Opt): seq<int> { AAReason(AAOf(pp), Est(pp) == Some(JBool(true))) }
opaque function NotionalOf(pp: Opt): MNum { if SafeInt(Nv(pp)) then ANum(Nv(pp).v.r) else NoNum }
opaque function DlT(pp: Opt): MText { if AsOfDt(pp).ADt? then AText(Dl(pp).iso) else NoText }
opaque function StartT(pp: Opt): MText { if AsOfDt(pp).ADt? then AText(if Day(Dl(pp)) == Day(ANCHOR) then U("2026-02-26") else Six(Dl(pp)).iso) else NoText }
opaque function SubT(pp: Opt): MText { if SubDt(pp).ADt? then AText(SubDt(pp).dt.iso) else NoText }

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.cp == StrOr(Get(pp, U("counterparty_ref")), U("UNSTATED"))
  ensures o.asOf == (if AS(pp).Some? && AS(pp).v.JStr? && SDateOf(AS(pp)).ADt? then AText(Trim(AS(pp).v.s)) else NoText)
  ensures o.inPln == (PL(pp) == Some(JBool(true)))
  ensures o.inStir == (STR(pp) == Some(JBool(true)))
  ensures o.aa == (if !(o.inPln || o.inStir) then Exempt else if !IsBool(EST(pp)) then Indet else if EST(pp) == Some(JBool(false)) then NotMet else if !IsBool(CCP(pp)) then Indet else if CCP(pp) == Some(JBool(false)) then NotMet else Met)
  ensures o.aaReason == SAAReason(o.aa, EST(pp) == Some(JBool(true)))
  ensures o.trades == STrades(TS(pp), 0)
  ensures forall k :: 0 <= k < |o.trades| ==> 0 <= SClassIdx(o.trades[k].cls) && o.trades[k].cat == (if SClassIdx(o.trades[k].cls) <= 4 then U("eur_pln_ird") else U("eur_stir"))
  ensures o.buckets == SBucketsFrom(o.trades, 0, [])
  ensures o.desigs == SDesigs(DS(pp), 0)
  ensures forall k :: 0 <= k < |o.desigs| ==> 0 <= SClassIdx(o.desigs[k].cls) && o.desigs[k].bucket != []
  ensures o.notional == (if SafeInt(NV(pp)) then ANum(NV(pp).v.r) else NoNum)
  ensures o.threshold == 600000000000
  ensures o.rep == (if !(o.inPln || o.inStir) then Exempt else if o.notional.NoNum? then Indet else if o.notional.r < 600000000000.0 then Exempt else if |SRelevant(o.desigs, o.inPln, o.inStir)| == 0 then Indet else if !SRpmOk(RPM(pp)) then Indet else if forall k :: 0 <= k < |o.subs| ==> o.subs[k].met then Met else NotMet)
  ensures o.subs == (if (o.inPln || o.inStir) && o.notional.ANum? && o.notional.r >= 600000000000.0 && SRpmOk(RPM(pp)) then SSubsOf(SRelevant(o.desigs, o.inPln, o.inStir), o.buckets, RPM(pp).v.r) else [])
  ensures forall k :: 0 <= k < |o.subs| ==> o.subs[k].rpm > 0.0 && o.subs[k].ann * o.subs[k].rpm == (12 * o.subs[k].raw) as real && o.subs[k].met == (o.subs[k].ann >= 5.0)
  ensures forall k :: 0 <= k < |o.subs| ==> o.subs[k].raw == SCountOf(o.buckets, o.subs[k].bucket) && o.subs[k].basis == BASIS && o.subs[k].pk == SProtoKind(o.subs[k].bucket)
  ensures o.repReason == SRepText(o.rep, o.inPln || o.inStir, o.notional, |SRelevant(o.desigs, o.inPln, o.inStir)|, SClsWith(CLASSES, SRelevant(o.desigs, o.inPln, o.inStir)))
  ensures o.deadline == (if SDateOf(AS(pp)).ADt? then AText(SNextDl(SDateOf(AS(pp)).dt).iso) else NoText)
  ensures o.end == o.deadline
  ensures o.start == (if SDateOf(AS(pp)).NoDt? then NoText else if SDay(SNextDl(SDateOf(AS(pp)).dt)) == SDay(SANCHOR) then AText(U("2026-02-26")) else AText(SSix(SNextDl(SDateOf(AS(pp)).dt)).iso))
  ensures o.subDate == (if SSubDt(pp).ADt? then AText(SSubDt(pp).dt.iso) else NoText)
  ensures o.rw == (if SDateOf(AS(pp)).NoDt? then Indet else if !(o.inPln || o.inStir) then Exempt else if SSubDt(pp).NoDt? then Indet else if SDay(SSubDt(pp).dt) <= SDay(SNextDl(SDateOf(AS(pp)).dt)) then Met else NotMet)
  ensures o.rwReason == SRwText(o.rw, o.asOf.NoText?, o.inPln || o.inStir, o.subDate, if o.deadline.AText? then o.deadline.t else [])
  ensures o.rejected == SDateRej(AS(pp), U("as_of_date")) + SBoolRej(PL(pp), U("clearing_threshold_exceeded.eur_pln_ird"), U("absent or not boolean; treated as not exceeded")) + SBoolRej(STR(pp), U("clearing_threshold_exceeded.eur_stir"), U("absent or not boolean; treated as not exceeded")) + AARejSpec(o.inPln || o.inStir, EST(pp), CCP(pp)) + STradesRej(TS(pp), 0) + SRpmRej(RPM(pp)) + SDesigsRej(DS(pp), 0) + SNvRej(NV(pp), o.inPln || o.inStir) + SSubRej(pp)
  ensures |o.rationale| == (if |o.rejected| > 0 then 7 else 6)
  ensures o.rationale[0] == U("EMIR Article 7a Active Account Requirement posture classified for counterparty reference ") + o.cp + (if o.asOf.AText? then U(" as of ") + o.asOf.t else []) + U(".")
  ensures o.rationale[1] == U("In-scope categories: EUR/PLN interest rate derivatives = ") + SBT(o.inPln) + U(", EUR short-term interest rate derivatives = ") + SBT(o.inStir) + U(" (Article 7a(6)).")
  ensures o.rationale[2] == U("Active-account obligation (Article 7a(1)): ") + SVT(o.aa) + U(". ") + o.aaReason
  ensures o.rationale[3] == U("Representativeness obligation (Article 7a(4)): ") + SVT(o.rep) + U(". ") + o.repReason
  ensures o.rationale[4] == U("Reporting window (RTS Article 10): ") + SVT(o.rw) + U(". ") + o.rwReason
  ensures |o.rejected| > 0 ==> o.rationale[5] == Digits(|o.rejected|) + (if |o.rejected| == 1 then U(" supplied value was") else U(" supplied values were")) + U(" not usable and ") + (if |o.rejected| == 1 then U("was") else U("were")) + U(" treated as absent or excluded, never silently guessed toward a MET/EXEMPT verdict. Each one is named in rejected_inputs.")
  ensures o.rationale[|o.rationale| - 1] == LAST_LINE
  ensures o.citations == CITATIONS && o.notProven == NOT_PROVEN && o.fence == FENCE && o.note == NOTE
{
  o := Out(CpOf(pp), AsOfT(pp), InPln(pp), InStir(pp), AAOf(pp), AAReasonOf(pp), RepOf(pp), RepReason(pp), NotionalOf(pp), 600000000000, SubsF(pp), RwOf(pp), RwReason(pp),
    DlT(pp), StartT(pp), DlT(pp), SubT(pp), TradesOf(pp), BucketsOf(pp), DesigsOf(pp), RejOf(pp), RatOf(pp), CITATIONS, NOT_PROVEN, FENCE, NOTE);
  C1(pp);
  C2(pp);
  C3(pp);
  C4(pp);
  C5(pp);
  C6(pp);
  C7(pp);
  C9(pp);
  C10(pp);
  C11(pp);
  C12(pp);
  C13(pp);
  C15(pp);
  C16(pp);
  C17(pp);
  C18(pp);
  C19(pp);
  C20(pp);
  C22(pp);
  C23(pp);
  C24(pp);
  C25(pp);
  C26(pp);
  C27(pp);
  C28(pp);
  C29(pp);
  C30(pp);
  C31(pp);
  C32(pp);
  C33(pp);
  C34(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.cp == StrOr(Get(pp, U("counterparty_ref")), U("UNSTATED"));
  assert o.asOf == (if AS(pp).Some? && AS(pp).v.JStr? && SDateOf(AS(pp)).ADt? then AText(Trim(AS(pp).v.s)) else NoText);
  assert o.inPln == (PL(pp) == Some(JBool(true)));
  assert o.inStir == (STR(pp) == Some(JBool(true)));
  assert o.aa == (if !(o.inPln || o.inStir) then Exempt else if !IsBool(EST(pp)) then Indet else if EST(pp) == Some(JBool(false)) then NotMet else if !IsBool(CCP(pp)) then Indet else if CCP(pp) == Some(JBool(false)) then NotMet else Met);
  assert o.aaReason == SAAReason(o.aa, EST(pp) == Some(JBool(true)));
  assert o.trades == STrades(TS(pp), 0);
  assert forall k :: 0 <= k < |o.trades| ==> 0 <= SClassIdx(o.trades[k].cls) && o.trades[k].cat == (if SClassIdx(o.trades[k].cls) <= 4 then U("eur_pln_ird") else U("eur_stir"));
  assert o.buckets == SBucketsFrom(o.trades, 0, []);
  assert o.desigs == SDesigs(DS(pp), 0);
  assert forall k :: 0 <= k < |o.desigs| ==> 0 <= SClassIdx(o.desigs[k].cls) && o.desigs[k].bucket != [];
  assert o.notional == (if SafeInt(NV(pp)) then ANum(NV(pp).v.r) else NoNum);
  assert o.threshold == 600000000000;
  assert o.rep == (if !(o.inPln || o.inStir) then Exempt else if o.notional.NoNum? then Indet else if o.notional.r < 600000000000.0 then Exempt else if |SRelevant(o.desigs, o.inPln, o.inStir)| == 0 then Indet else if !SRpmOk(RPM(pp)) then Indet else if forall k :: 0 <= k < |o.subs| ==> o.subs[k].met then Met else NotMet);
  assert o.subs == (if (o.inPln || o.inStir) && o.notional.ANum? && o.notional.r >= 600000000000.0 && SRpmOk(RPM(pp)) then SSubsOf(SRelevant(o.desigs, o.inPln, o.inStir), o.buckets, RPM(pp).v.r) else []);
  assert forall k :: 0 <= k < |o.subs| ==> o.subs[k].rpm > 0.0 && o.subs[k].ann * o.subs[k].rpm == (12 * o.subs[k].raw) as real && o.subs[k].met == (o.subs[k].ann >= 5.0);
  assert forall k :: 0 <= k < |o.subs| ==> o.subs[k].raw == SCountOf(o.buckets, o.subs[k].bucket) && o.subs[k].basis == BASIS && o.subs[k].pk == SProtoKind(o.subs[k].bucket);
  assert o.repReason == SRepText(o.rep, o.inPln || o.inStir, o.notional, |SRelevant(o.desigs, o.inPln, o.inStir)|, SClsWith(CLASSES, SRelevant(o.desigs, o.inPln, o.inStir)));
  assert o.deadline == (if SDateOf(AS(pp)).ADt? then AText(SNextDl(SDateOf(AS(pp)).dt).iso) else NoText);
  assert o.end == o.deadline;
  assert o.start == (if SDateOf(AS(pp)).NoDt? then NoText else if SDay(SNextDl(SDateOf(AS(pp)).dt)) == SDay(SANCHOR) then AText(U("2026-02-26")) else AText(SSix(SNextDl(SDateOf(AS(pp)).dt)).iso));
  assert o.subDate == (if SSubDt(pp).ADt? then AText(SSubDt(pp).dt.iso) else NoText);
  assert o.rw == (if SDateOf(AS(pp)).NoDt? then Indet else if !(o.inPln || o.inStir) then Exempt else if SSubDt(pp).NoDt? then Indet else if SDay(SSubDt(pp).dt) <= SDay(SNextDl(SDateOf(AS(pp)).dt)) then Met else NotMet);
  assert o.rwReason == SRwText(o.rw, o.asOf.NoText?, o.inPln || o.inStir, o.subDate, if o.deadline.AText? then o.deadline.t else []);
  assert o.rejected == SDateRej(AS(pp), U("as_of_date")) + SBoolRej(PL(pp), U("clearing_threshold_exceeded.eur_pln_ird"), U("absent or not boolean; treated as not exceeded")) + SBoolRej(STR(pp), U("clearing_threshold_exceeded.eur_stir"), U("absent or not boolean; treated as not exceeded")) + AARejSpec(o.inPln || o.inStir, EST(pp), CCP(pp)) + STradesRej(TS(pp), 0) + SRpmRej(RPM(pp)) + SDesigsRej(DS(pp), 0) + SNvRej(NV(pp), o.inPln || o.inStir) + SSubRej(pp);
  assert |o.rationale| == (if |o.rejected| > 0 then 7 else 6);
  assert o.rationale[0] == U("EMIR Article 7a Active Account Requirement posture classified for counterparty reference ") + o.cp + (if o.asOf.AText? then U(" as of ") + o.asOf.t else []) + U(".");
  assert o.rationale[1] == U("In-scope categories: EUR/PLN interest rate derivatives = ") + SBT(o.inPln) + U(", EUR short-term interest rate derivatives = ") + SBT(o.inStir) + U(" (Article 7a(6)).");
  assert o.rationale[2] == U("Active-account obligation (Article 7a(1)): ") + SVT(o.aa) + U(". ") + o.aaReason;
  assert o.rationale[3] == U("Representativeness obligation (Article 7a(4)): ") + SVT(o.rep) + U(". ") + o.repReason;
  assert o.rationale[4] == U("Reporting window (RTS Article 10): ") + SVT(o.rw) + U(". ") + o.rwReason;
  assert |o.rejected| > 0 ==> o.rationale[5] == Digits(|o.rejected|) + (if |o.rejected| == 1 then U(" supplied value was") else U(" supplied values were")) + U(" not usable and ") + (if |o.rejected| == 1 then U("was") else U("were")) + U(" treated as absent or excluded, never silently guessed toward a MET/EXEMPT verdict. Each one is named in rejected_inputs.");
  assert o.rationale[|o.rationale| - 1] == LAST_LINE;
  assert o.citations == CITATIONS && o.notProven == NOT_PROVEN && o.fence == FENCE && o.note == NOTE;
}

// ======== Specification: its own copies of the functions above ========
// ---- (specification copy) Classes (RTS Annex I tables) ----
function SClassIdx(c: seq<int>): int {
  if c == U("eur_fixed_float") then 0 else if c == U("eur_ois") then 1 else if c == U("eur_fra") then 2 else if c == U("pln_fixed_float") then 3
  else if c == U("pln_fra") then 4 else if c == U("eur_stir_euribor") then 5 else if c == U("eur_stir_ester") then 6 else -1
}
function SSizeBounds(i: int): seq<nat> { if i == 0 then [25, 50] else if i == 1 then [25, 100] else if i == 2 then [75, 200] else [] }
function SMatBounds(i: int): seq<nat> { if i == 0 then [60, 120, 180] else if i == 1 then [12, 24, 60] else if i == 2 then [6, 12, 18] else if i >= 5 then [6, 12, 24] else [] }
function SCatOf(i: int): seq<int> { if i <= 4 then U("eur_pln_ird") else U("eur_stir") }
function SSizeLabel(b: seq<nat>, n: int): seq<int> requires |b| == 2 {
  if n <= b[0] * 100000000 then U("[0-") + Digits(b[0]) + U("M]") else if n <= b[1] * 100000000 then U("(") + Digits(b[0]) + U("-") + Digits(b[1]) + U("M]") else U("(") + Digits(b[1]) + U("M+)")
}
function SMatLabel(b: seq<nat>, n: int): seq<int> requires |b| == 3 {
  if n <= b[0] then U("[0-") + Digits(b[0]) + U("mo]") else if n <= b[1] then U("(") + Digits(b[0]) + U("-") + Digits(b[1]) + U("mo]")
  else if n <= b[2] then U("(") + Digits(b[1]) + U("-") + Digits(b[2]) + U("mo]") else U("(") + Digits(b[2]) + U("mo+)")
}

// ---- Rejections ----
function SIntRej(v: Opt, w: seq<int>): seq<Rej> {
  if SafeInt(v) then []
  else if v.None? || v.v == JNull || v.v == JStr([]) then [Rej(w, U("absent"), JNull)]
  else if v.v.JNum? then [Rej(w, U("not a safe integer"), v.v)]
  else [Rej(w, U("expected an integer, got ") + TypeOf(v.v), JStr(JSString(v.v)))]
}
function SBoolRej(v: Opt, w: seq<int>, reason: seq<int>): seq<Rej> {
  if IsBool(v) then [] else [Rej(w, reason, if v.None? then JNull else JStr(JSString(v.v)))]
}
function SWhere(pre: seq<int>, i: nat, f: seq<int>): seq<int> { pre + U("[") + Digits(i) + U("].") + f }

// ---- STrades ----
function STradeRej(x: J, i: nat): seq<Rej> {
  var c := StrOr(GetJ(x, U("class")), []);
  var ci := SClassIdx(c);
  if ci < 0 then [Rej(SWhere(U("trades"), i, U("class")), if c == [] then U("absent") else U("not one of eur_fixed_float, eur_ois, eur_fra, pln_fixed_float, pln_fra, eur_stir_euribor, eur_stir_ester"), if c == [] then JNull else JStr(c))]
  else
    var nr := if |SSizeBounds(ci)| > 0 then SIntRej(GetJ(x, U("trade_notional_minor_units")), SWhere(U("trades"), i, U("trade_notional_minor_units"))) else [];
    if nr != [] then nr
    else if |SMatBounds(ci)| > 0 then SIntRej(GetJ(x, U("maturity_months")), SWhere(U("trades"), i, U("maturity_months"))) else []
}
function STradeOf(x: J, i: nat): Trade {
  var c := StrOr(GetJ(x, U("class")), []);
  var ci := SClassIdx(c);
  var n := GetJ(x, U("trade_notional_minor_units"));
  var m := GetJ(x, U("maturity_months"));
  var sl := if |SSizeBounds(ci)| == 2 && SafeInt(n) then SSizeLabel(SSizeBounds(ci), n.v.r.Floor) else U("any");
  var ml := if |SMatBounds(ci)| == 3 && SafeInt(m) then SMatLabel(SMatBounds(ci), m.v.r.Floor) else U("any");
  Trade(StrOr(GetJ(x, U("trade_id")), U("TRADE-") + Digits(i + 1)), c, SCatOf(ci), c + U(":") + sl + U(":") + ml, GetJ(x, U("cleared")) == Some(JBool(true)))
}
opaque function STrades(ts: seq<J>, i: nat): seq<Trade> decreases |ts| - i {
  if i >= |ts| then [] else (if STradeRej(ts[i], i) == [] then [STradeOf(ts[i], i)] else []) + STrades(ts, i + 1)
}
opaque function STradesRej(ts: seq<J>, i: nat): seq<Rej> decreases |ts| - i {
  if i >= |ts| then [] else STradeRej(ts[i], i) + STradesRej(ts, i + 1)
}

// ---- Cleared-trade counts per bucket, in first-appearance order ----
function SAddB(bs: seq<(seq<int>, int)>, b: seq<int>): seq<(seq<int>, int)> decreases |bs| {
  if |bs| == 0 then [(b, 1)] else if bs[0].0 == b then [(b, bs[0].1 + 1)] + bs[1..] else [bs[0]] + SAddB(bs[1..], b)
}
opaque function SBucketsFrom(ts: seq<Trade>, i: nat, acc: seq<(seq<int>, int)>): seq<(seq<int>, int)> decreases |ts| - i {
  if i >= |ts| then acc else SBucketsFrom(ts, i + 1, if ts[i].cleared then SAddB(acc, ts[i].bucket) else acc)
}
opaque function SCountOf(bs: seq<(seq<int>, int)>, b: seq<int>): int decreases |bs| { if |bs| == 0 then 0 else if bs[0].0 == b then bs[0].1 else SCountOf(bs[1..], b) }

// ---- Designations ----
function SDesigRej(x: J, i: nat): seq<Rej> {
  var c := StrOr(GetJ(x, U("class")), []);
  if SClassIdx(c) < 0 then [Rej(SWhere(U("subcategory_designations"), i, U("class")), U("not a recognised class"), if c == [] then JNull else JStr(c))]
  else if StrOr(GetJ(x, U("bucket_id")), []) == [] then [Rej(SWhere(U("subcategory_designations"), i, U("bucket_id")), U("absent"), JNull)]
  else []
}
opaque function SDesigs(ds: seq<J>, i: nat): seq<Desig> decreases |ds| - i {
  if i >= |ds| then [] else
  (if SDesigRej(ds[i], i) == [] then [Desig(StrOr(GetJ(ds[i], U("class")), []), StrOr(GetJ(ds[i], U("bucket_id")), []), GetJ(ds[i], U("most_relevant")) == Some(JBool(true)))] else []) + SDesigs(ds, i + 1)
}
opaque function SDesigsRej(ds: seq<J>, i: nat): seq<Rej> decreases |ds| - i {
  if i >= |ds| then [] else SDesigRej(ds[i], i) + SDesigsRej(ds, i + 1)
}

// ---- Representativeness ----
predicate SInScopeCls(c: seq<int>, pln: bool, stir: bool) { (pln && SCatOf(SClassIdx(c)) == U("eur_pln_ird")) || (stir && SCatOf(SClassIdx(c)) == U("eur_stir")) }
opaque function SRelevant(ds: seq<Desig>, pln: bool, stir: bool): seq<Desig> decreases |ds| {
  if |ds| == 0 then [] else (if ds[0].rel && SInScopeCls(ds[0].cls, pln, stir) then [ds[0]] else []) + SRelevant(ds[1..], pln, stir)
}
// The kernel looks counts up in a plain object, so a bucket_id naming a property of Object.prototype finds
// that property instead of a count: 1 for __proto__ (an object), 2 for the inherited functions, else 0.
function SProtoKind(b: seq<int>): int {
  if b == U("__proto__") then 1
  else if b in [U("constructor"), U("__defineGetter__"), U("__defineSetter__"), U("hasOwnProperty"), U("__lookupGetter__"), U("__lookupSetter__"), U("isPrototypeOf"), U("propertyIsEnumerable"), U("toString"), U("valueOf"), U("toLocaleString")] then 2
  else 0
}
opaque function SSubsOf(ds: seq<Desig>, bs: seq<(seq<int>, int)>, p: real): seq<Sub> requires p > 0.0 decreases |ds| {
  if |ds| == 0 then [] else
  (var raw := SCountOf(bs, ds[0].bucket); [Sub(ds[0].cls, ds[0].bucket, raw, p, (raw * 12) as real / p, (raw * 12) as real / p >= 5.0, BASIS, SProtoKind(ds[0].bucket))]) + SSubsOf(ds[1..], bs, p)
}
predicate SAllMet(ss: seq<Sub>) { forall k :: 0 <= k < |ss| ==> ss[k].met }
opaque function SClsWith(cs: seq<seq<int>>, ds: seq<Desig>): nat decreases |cs| {
  if |cs| == 0 then 0 else (if exists k :: 0 <= k < |ds| && ds[k].cls == cs[0] then 1 else 0) + SClsWith(cs[1..], ds)
}
predicate SRpmOk(x: Opt) { SafeInt(x) && x.v.r > 0.0 }

// ---- Dates (Date.UTC day numbers; a two-digit year 0-99 counts as 1900-1999, days past a month's end roll over) ----
predicate SIsoShape(s: seq<int>) { |s| == 10 && s[4] == 45 && s[7] == 45 && forall i :: 0 <= i < 10 && i != 4 && i != 7 ==> IsDigit(s[i]) }
function SDg(c: int): int { c - 48 }
function SYearOf(s: seq<int>): int requires |s| == 10 { SDg(s[0]) * 1000 + SDg(s[1]) * 100 + SDg(s[2]) * 10 + SDg(s[3]) }
function SMonthOf(s: seq<int>): int requires |s| == 10 { SDg(s[5]) * 10 + SDg(s[6]) }
function SDayOf(s: seq<int>): int requires |s| == 10 { SDg(s[8]) * 10 + SDg(s[9]) }
predicate SShapeOk(x: Opt) { x.Some? && x.v.JStr? && SIsoShape(Trim(x.v.s)) }
predicate SRangeOk(s: seq<int>) requires |s| == 10 { 1 <= SMonthOf(s) <= 12 && 1 <= SDayOf(s) <= 31 }
opaque function SDateOf(x: Opt): MDt {
  if SShapeOk(x) && SRangeOk(Trim(x.v.s)) then (var t := Trim(x.v.s); ADt(Dt(SYearOf(t), SMonthOf(t), SDayOf(t), t))) else NoDt
}
opaque function SDateRej(x: Opt, w: seq<int>): seq<Rej> {
  if !SShapeOk(x) then [Rej(w, U("not an ISO YYYY-MM-DD date string"), if x.None? || x.v == JNull then JNull else JStr(JSString(x.v)))]
  else if !SRangeOk(Trim(x.v.s)) then [Rej(w, U("month/day out of range"), x.v)]
  else []
}
function SDN(y0: int, m: int, d: int): int {
  var yy := if 0 <= y0 <= 99 then 1900 + y0 else y0;
  var y := if m <= 2 then yy - 1 else yy;
  var era := y / 400;
  var yoe := y - era * 400;
  var mp := (m + 9) % 12;
  era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + (153 * mp + 2) / 5 + d - 1 - 719468
}
function SDay(t: Dt): int { SDN(t.y, t.m, t.d) }
function SCand(y: int, m: int): Dt { Dt(y, m, 31, IntText(y) + (if m == 1 then U("-01-31") else U("-07-31"))) }
const SANCHOR: Dt := Dt(2026, 7, 31, U("2026-07-31"))
// The smallest candidate on or after the day, else the largest candidate.
function SMinGe(cs: seq<Dt>, t: int, best: MDt): MDt decreases |cs| {
  if |cs| == 0 then best else SMinGe(cs[1..], t, if SDay(cs[0]) >= t && (best.NoDt? || SDay(cs[0]) < SDay(best.dt)) then ADt(cs[0]) else best)
}
function SMaxOf(cs: seq<Dt>, best: Dt): Dt decreases |cs| { if |cs| == 0 then best else SMaxOf(cs[1..], if SDay(cs[0]) > SDay(best) then cs[0] else best) }
opaque function SNextDl(a: Dt): Dt {
  var cs := [SCand(a.y, 1), SCand(a.y, 7), SCand(a.y + 1, 1), SCand(a.y + 1, 7)];
  var g := SMinGe(cs, SDay(a), NoDt);
  var n := if g.ADt? then g.dt else SMaxOf(cs, cs[0]);
  if SDay(n) < SDay(SANCHOR) then SANCHOR else n
}
function SSix(d: Dt): Dt { if d.m == 1 then SCand(d.y - 1, 7) else SCand(d.y, 1) }

// ---- Texts ----
function SVT(v: V): seq<int> { match v case Exempt => U("EXEMPT") case Indet => U("INDETERMINATE") case NotMet => U("NOT_MET") case Met => U("MET") }
function SBT(b: bool): seq<int> { if b then U("true") else U("false") }
opaque function SAAReason(v: V, estTrue: bool): seq<int> {
  match v
  case Exempt => U("Neither in-scope category (Art 7a(6)(a) EUR/PLN IRD, (b) EUR STIR) is declared as exceeding the clearing threshold, so the Article 7a(1) active-account obligation does not apply.")
  case Indet => if !estTrue then U("active_account.established was not declared as a boolean, so active-account status cannot be classified.") else U("An active account is declared established but whether the CCP is Article-14-authorised was not declared as a boolean.")
  case NotMet => if estTrue then U("An active account is declared established, but the CCP holding it is declared NOT Article-14-authorised, so Article 7a(1) is not satisfied.") else U("The counterparty is in scope of Article 7a(1) and no active account is declared as established.")
  case Met => U("An active account is declared established at an Article-14-authorised CCP.")
}

// ---- The output, field by field ----
function SInPln(pp: Opt): bool { Get(Get(pp, U("clearing_threshold_exceeded")), U("eur_pln_ird")) == Some(JBool(true)) }
function SInStir(pp: Opt): bool { Get(Get(pp, U("clearing_threshold_exceeded")), U("eur_stir")) == Some(JBool(true)) }
function SAnyIn(pp: Opt): bool { SInPln(pp) || SInStir(pp) }
function SEst(pp: Opt): Opt { Get(Get(pp, U("active_account")), U("established")) }
function SCcp(pp: Opt): Opt { Get(Get(pp, U("active_account")), U("ccp_article14_authorised")) }
opaque function SAAOf(pp: Opt): V {
  if !SAnyIn(pp) then Exempt else if !IsBool(SEst(pp)) then Indet else if SEst(pp) == Some(JBool(false)) then NotMet else if !IsBool(SCcp(pp)) then Indet else if SCcp(pp) == Some(JBool(false)) then NotMet else Met
}
function SAARej(pp: Opt): seq<Rej> {
  if !SAnyIn(pp) then [] else if !IsBool(SEst(pp)) then SBoolRej(SEst(pp), U("active_account.established"), U("absent or not boolean"))
  else if SEst(pp) == Some(JBool(false)) then [] else SBoolRej(SCcp(pp), U("active_account.ccp_article14_authorised"), U("absent or not boolean"))
}
opaque function STradesOf(pp: Opt): seq<Trade> { STrades(Arr(Get(pp, U("trades"))), 0) }
opaque function SBucketsOf(pp: Opt): seq<(seq<int>, int)> { SBucketsFrom(STradesOf(pp), 0, []) }
opaque function SDesigsOf(pp: Opt): seq<Desig> { SDesigs(Arr(Get(pp, U("subcategory_designations"))), 0) }
function SRpm(pp: Opt): Opt { Get(pp, U("reference_period_months")) }
function SNv(pp: Opt): Opt { Get(pp, U("notional_clearing_volume_minor_units")) }
function SRelOf(pp: Opt): seq<Desig> { SRelevant(SDesigsOf(pp), SInPln(pp), SInStir(pp)) }
opaque function SSubsF(pp: Opt): seq<Sub> {
  if SAnyIn(pp) && SafeInt(SNv(pp)) && SNv(pp).v.r >= 600000000000.0 && |SRelOf(pp)| > 0 && SRpmOk(SRpm(pp)) then SSubsOf(SRelOf(pp), SBucketsOf(pp), SRpm(pp).v.r) else []
}
opaque function SRepOf(pp: Opt): V {
  if !SAnyIn(pp) then Exempt else if !SafeInt(SNv(pp)) then Indet else if SNv(pp).v.r < 600000000000.0 then Exempt else if |SRelOf(pp)| == 0 then Indet else if !SRpmOk(SRpm(pp)) then Indet else if SAllMet(SSubsF(pp)) then Met else NotMet
}
opaque function SRepReason(pp: Opt): seq<int> {
  if !SAnyIn(pp) then U("No in-scope category is declared as exceeding the clearing threshold, so the Article 7a(4) representativeness obligation does not apply.")
  else if !SafeInt(SNv(pp)) then U("notional_clearing_volume_minor_units was not declared, so the EUR 6 billion Article 7a(4) threshold gate cannot be evaluated.")
  else if SNv(pp).v.r < 600000000000.0 then U("Declared notional clearing volume outstanding is below the EUR 6 billion Article 7a(4) threshold, so the representativeness obligation does not apply.")
  else if |SRelOf(pp)| == 0 then U("The counterparty is above the EUR 6 billion threshold and in scope, but no most-relevant subcategory designations were declared for any in-scope class, so representativeness cannot be classified.")
  else if !SRpmOk(SRpm(pp)) then U("reference_period_months was not declared, so the annual-average trade count cannot be computed.")
  else if SAllMet(SSubsF(pp)) then U("Every declared most-relevant subcategory across the ") + Digits(SClsWith(CLASSES, SRelOf(pp))) + U(" in-scope class(es) with a designation reaches an annualized average of at least five cleared trades.")
  else U("At least one declared most-relevant subcategory falls below an annualized average of five cleared trades.")
}
function SAsOfDt(pp: Opt): MDt { SDateOf(Get(pp, U("as_of_date"))) }
function SSx(pp: Opt): Opt { Get(pp, U("reporting_submission_date")) }
predicate SSGiven(pp: Opt) { !(SSx(pp).None? || SSx(pp).v == JNull || SSx(pp).v == JStr([])) }
function SSubDt(pp: Opt): MDt { if SSGiven(pp) then SDateOf(SSx(pp)) else NoDt }
function SDl(pp: Opt): Dt { if SAsOfDt(pp).ADt? then SNextDl(SAsOfDt(pp).dt) else SANCHOR }
opaque function SRwOf(pp: Opt): V {
  if SAsOfDt(pp).NoDt? then Indet else if !SAnyIn(pp) then Exempt else if SSubDt(pp).NoDt? then Indet else if SDay(SSubDt(pp).dt) <= SDay(SDl(pp)) then Met else NotMet
}
opaque function SRwReason(pp: Opt): seq<int> {
  if SAsOfDt(pp).NoDt? then U("as_of_date was not a usable ISO date, so the applicable RTS Article 10 reporting deadline cannot be located.")
  else if !SAnyIn(pp) then U("No in-scope category is declared as exceeding the clearing threshold, so no RTS Article 10 reporting obligation applies.")
  else if SSubDt(pp).NoDt? then U("No reporting_submission_date was declared to check against the applicable deadline of ") + SDl(pp).iso + U(".")
  else if SDay(SSubDt(pp).dt) <= SDay(SDl(pp)) then U("The declared submission date ") + SSubDt(pp).dt.iso + U(" is on or before the applicable RTS Article 10 deadline of ") + SDl(pp).iso + U(".")
  else U("The declared submission date ") + SSubDt(pp).dt.iso + U(" is after the applicable RTS Article 10 deadline of ") + SDl(pp).iso + U(".")
}
function SSupp(x: Opt): J { if x.None? then JNull else JStr(JSString(x.v)) }
opaque function SRejOf(pp: Opt): seq<Rej> {
  SDateRej(Get(pp, U("as_of_date")), U("as_of_date"))
  + SBoolRej(Get(Get(pp, U("clearing_threshold_exceeded")), U("eur_pln_ird")), U("clearing_threshold_exceeded.eur_pln_ird"), U("absent or not boolean; treated as not exceeded"))
  + SBoolRej(Get(Get(pp, U("clearing_threshold_exceeded")), U("eur_stir")), U("clearing_threshold_exceeded.eur_stir"), U("absent or not boolean; treated as not exceeded"))
  + SAARej(pp) + STradesRej(Arr(Get(pp, U("trades"))), 0)
  + (if SRpmOk(SRpm(pp)) then [] else [Rej(U("reference_period_months"), U("absent or not a positive integer"), SSupp(SRpm(pp)))])
  + SDesigsRej(Arr(Get(pp, U("subcategory_designations"))), 0)
  + (if !SafeInt(SNv(pp)) && SAnyIn(pp) then [Rej(U("notional_clearing_volume_minor_units"), U("absent or not a safe integer"), SSupp(SNv(pp)))] else [])
  + (if SSGiven(pp) then SDateRej(SSx(pp), U("reporting_submission_date")) else [])
}
opaque function SCpOf(pp: Opt): seq<int> { StrOr(Get(pp, U("counterparty_ref")), U("UNSTATED")) }
opaque function SRatOf(pp: Opt): (r: seq<seq<int>>) ensures |r| == (if |SRejOf(pp)| > 0 then 7 else 6) {
  var nr := |SRejOf(pp)|;
  [U("EMIR Article 7a Active Account Requirement posture classified for counterparty reference ") + SCpOf(pp) + (if SAsOfDt(pp).ADt? then U(" as of ") + SAsOfDt(pp).dt.iso else []) + U("."),
    U("In-scope categories: EUR/PLN interest rate derivatives = ") + SBT(SInPln(pp)) + U(", EUR short-term interest rate derivatives = ") + SBT(SInStir(pp)) + U(" (Article 7a(6))."),
    U("Active-account obligation (Article 7a(1)): ") + SVT(SAAOf(pp)) + U(". ") + SAAReason(SAAOf(pp), SEst(pp) == Some(JBool(true))),
    U("Representativeness obligation (Article 7a(4)): ") + SVT(SRepOf(pp)) + U(". ") + SRepReason(pp),
    U("Reporting window (RTS Article 10): ") + SVT(SRwOf(pp)) + U(". ") + SRwReason(pp)]
  + (if nr > 0 then [Digits(nr) + (if nr == 1 then U(" supplied value was") else U(" supplied values were")) + U(" not usable and ") + (if nr == 1 then U("was") else U("were")) + U(" treated as absent or excluded, never silently guessed toward a MET/EXEMPT verdict. Each one is named in rejected_inputs.")] else [])
  + [LAST_LINE]
}
opaque function SAsOfT(pp: Opt): MText { if SAsOfDt(pp).ADt? then AText(SAsOfDt(pp).dt.iso) else NoText }
opaque function SAAReasonOf(pp: Opt): seq<int> { SAAReason(SAAOf(pp), SEst(pp) == Some(JBool(true))) }
opaque function SNotionalOf(pp: Opt): MNum { if SafeInt(SNv(pp)) then ANum(SNv(pp).v.r) else NoNum }
opaque function SDlT(pp: Opt): MText { if SAsOfDt(pp).ADt? then AText(SDl(pp).iso) else NoText }
opaque function SStartT(pp: Opt): MText { if SAsOfDt(pp).ADt? then AText(if SDay(SDl(pp)) == SDay(SANCHOR) then U("2026-02-26") else SSix(SDl(pp)).iso) else NoText }
opaque function SSubT(pp: Opt): MText { if SSubDt(pp).ADt? then AText(SSubDt(pp).dt.iso) else NoText }

// ---- Input fields read by the specification ----
function AS(pp: Opt): Opt { Get(pp, U("as_of_date")) }
function PL(pp: Opt): Opt { Get(Get(pp, U("clearing_threshold_exceeded")), U("eur_pln_ird")) }
function STR(pp: Opt): Opt { Get(Get(pp, U("clearing_threshold_exceeded")), U("eur_stir")) }
function EST(pp: Opt): Opt { Get(Get(pp, U("active_account")), U("established")) }
function CCP(pp: Opt): Opt { Get(Get(pp, U("active_account")), U("ccp_article14_authorised")) }
function TS(pp: Opt): seq<J> { Arr(Get(pp, U("trades"))) }
function DS(pp: Opt): seq<J> { Arr(Get(pp, U("subcategory_designations"))) }
function NV(pp: Opt): Opt { Get(pp, U("notional_clearing_volume_minor_units")) }
function RPM(pp: Opt): Opt { Get(pp, U("reference_period_months")) }
function SSubRej(pp: Opt): seq<Rej> { if SSGiven(pp) then SDateRej(SSx(pp), U("reporting_submission_date")) else [] }
function Supplied(x: Opt): J { if x.None? then JNull else JStr(JSString(x.v)) }
function AARejSpec(any: bool, est: Opt, ccp: Opt): seq<Rej> {
  if !any || est == Some(JBool(false)) then []
  else if !IsBool(est) then [Rej(U("active_account.established"), U("absent or not boolean"), Supplied(est))]
  else if !IsBool(ccp) then [Rej(U("active_account.ccp_article14_authorised"), U("absent or not boolean"), Supplied(ccp))]
  else []
}
function SRpmRej(x: Opt): seq<Rej> { if SRpmOk(x) then [] else [Rej(U("reference_period_months"), U("absent or not a positive integer"), Supplied(x))] }
function SNvRej(x: Opt, any: bool): seq<Rej> { if SafeInt(x) || !any then [] else [Rej(U("notional_clearing_volume_minor_units"), U("absent or not a safe integer"), Supplied(x))] }
function SRepText(v: V, any: bool, nv: MNum, nrel: int, ncls: nat): seq<int> {
  if !any then U("No in-scope category is declared as exceeding the clearing threshold, so the Article 7a(4) representativeness obligation does not apply.")
  else if nv.NoNum? then U("notional_clearing_volume_minor_units was not declared, so the EUR 6 billion Article 7a(4) threshold gate cannot be evaluated.")
  else if v == Exempt then U("Declared notional clearing volume outstanding is below the EUR 6 billion Article 7a(4) threshold, so the representativeness obligation does not apply.")
  else if nrel == 0 then U("The counterparty is above the EUR 6 billion threshold and in scope, but no most-relevant subcategory designations were declared for any in-scope class, so representativeness cannot be classified.")
  else if v == Indet then U("reference_period_months was not declared, so the annual-average trade count cannot be computed.")
  else if v == Met then U("Every declared most-relevant subcategory across the ") + Digits(ncls) + U(" in-scope class(es) with a designation reaches an annualized average of at least five cleared trades.")
  else U("At least one declared most-relevant subcategory falls below an annualized average of five cleared trades.")
}
function SRwText(v: V, noAsOf: bool, any: bool, sub: MText, dl: seq<int>): seq<int> {
  if noAsOf then U("as_of_date was not a usable ISO date, so the applicable RTS Article 10 reporting deadline cannot be located.")
  else if !any then U("No in-scope category is declared as exceeding the clearing threshold, so no RTS Article 10 reporting obligation applies.")
  else if sub.NoText? then U("No reporting_submission_date was declared to check against the applicable deadline of ") + dl + U(".")
  else if v == Met then U("The declared submission date ") + sub.t + U(" is on or before the applicable RTS Article 10 deadline of ") + dl + U(".")
  else U("The declared submission date ") + sub.t + U(" is after the applicable RTS Article 10 deadline of ") + dl + U(".")
}

// ======== Lemmas: the model's functions equal the specification's copies ========
lemma EqTrades(ts: seq<J>, i: nat) ensures Trades(ts, i) == STrades(ts, i) && TradesRej(ts, i) == STradesRej(ts, i) decreases |ts| - i { reveal STrades(), STradesRej(); 
  if i < |ts| { EqTrades(ts, i + 1); }
}
lemma EqAddB(bs: seq<(seq<int>, int)>, b: seq<int>) ensures AddB(bs, b) == SAddB(bs, b) decreases |bs| {  if |bs| > 0 { EqAddB(bs[1..], b); } }
lemma EqBuckets(ts: seq<Trade>, i: nat, acc: seq<(seq<int>, int)>) ensures BucketsFrom(ts, i, acc) == SBucketsFrom(ts, i, acc) decreases |ts| - i { reveal SBucketsFrom(); 
  if i < |ts| { EqAddB(acc, ts[i].bucket); EqBuckets(ts, i + 1, if ts[i].cleared then AddB(acc, ts[i].bucket) else acc); }
}
lemma EqCount(bs: seq<(seq<int>, int)>, b: seq<int>) ensures CountOf(bs, b) == SCountOf(bs, b) decreases |bs| { reveal SCountOf();  if |bs| > 0 { EqCount(bs[1..], b); } }
lemma EqDesigs(ds: seq<J>, i: nat) ensures Desigs(ds, i) == SDesigs(ds, i) && DesigsRej(ds, i) == SDesigsRej(ds, i) decreases |ds| - i { reveal SDesigs(), SDesigsRej(); 
  if i < |ds| { EqDesigs(ds, i + 1); }
}
lemma EqRel(ds: seq<Desig>, pln: bool, stir: bool) ensures Relevant(ds, pln, stir) == SRelevant(ds, pln, stir) decreases |ds| { reveal SRelevant();  if |ds| > 0 { EqRel(ds[1..], pln, stir); } }
lemma EqSubs(ds: seq<Desig>, bs: seq<(seq<int>, int)>, p: real) requires p > 0.0 ensures SubsOf(ds, bs, p) == SSubsOf(ds, bs, p) decreases |ds| { reveal SSubsOf(); 
  if |ds| > 0 { EqCount(bs, ds[0].bucket); EqSubs(ds[1..], bs, p); }
}
lemma EqCls(cs: seq<seq<int>>, ds: seq<Desig>) ensures ClsWith(cs, ds) == SClsWith(cs, ds) decreases |cs| { reveal SClsWith();  if |cs| > 0 { EqCls(cs[1..], ds); } }
lemma EqMinGe(cs: seq<Dt>, t: int, best: MDt) ensures MinGe(cs, t, best) == SMinGe(cs, t, best) decreases |cs| { 
  if |cs| > 0 { EqMinGe(cs[1..], t, if Day(cs[0]) >= t && (best.NoDt? || Day(cs[0]) < Day(best.dt)) then ADt(cs[0]) else best); }
}
lemma EqMax(cs: seq<Dt>, best: Dt) ensures MaxOf(cs, best) == SMaxOf(cs, best) decreases |cs| {  if |cs| > 0 { EqMax(cs[1..], if Day(cs[0]) > Day(best) then cs[0] else best); } }
lemma EqNext(a: Dt) ensures NextDl(a) == SNextDl(a) { reveal SNextDl(); 
  var cs := [Cand(a.y, 1), Cand(a.y, 7), Cand(a.y + 1, 1), Cand(a.y + 1, 7)];
  EqMinGe(cs, Day(a), NoDt); EqMax(cs, cs[0]);
}

// ---- Facts about the specification's lists ----
lemma TradesLen(ts: seq<J>, i: nat) requires i <= |ts| ensures |STrades(ts, i)| <= |ts| - i decreases |ts| - i { reveal STrades();  if i < |ts| { TradesLen(ts, i + 1); } }
lemma TradesCls(ts: seq<J>, i: nat) ensures forall k :: 0 <= k < |STrades(ts, i)| ==> 0 <= SClassIdx(STrades(ts, i)[k].cls) && STrades(ts, i)[k].cat == (if SClassIdx(STrades(ts, i)[k].cls) <= 4 then U("eur_pln_ird") else U("eur_stir")) decreases |ts| - i { reveal STrades(); 
  if i < |ts| { TradesCls(ts, i + 1); }
}
lemma DesigsCls(ds: seq<J>, i: nat) ensures forall k :: 0 <= k < |SDesigs(ds, i)| ==> 0 <= SClassIdx(SDesigs(ds, i)[k].cls) && SDesigs(ds, i)[k].bucket != [] decreases |ds| - i { reveal SDesigs(); 
  if i < |ds| { DesigsCls(ds, i + 1); }
}
lemma SubsFacts(ds: seq<Desig>, bs: seq<(seq<int>, int)>, p: real) requires p > 0.0
  ensures forall k :: 0 <= k < |SSubsOf(ds, bs, p)| ==> SSubsOf(ds, bs, p)[k].rpm > 0.0 && SSubsOf(ds, bs, p)[k].ann * SSubsOf(ds, bs, p)[k].rpm == (12 * SSubsOf(ds, bs, p)[k].raw) as real && SSubsOf(ds, bs, p)[k].met == (SSubsOf(ds, bs, p)[k].ann >= 5.0) && SSubsOf(ds, bs, p)[k].raw == SCountOf(bs, SSubsOf(ds, bs, p)[k].bucket) && SSubsOf(ds, bs, p)[k].basis == BASIS && SSubsOf(ds, bs, p)[k].pk == SProtoKind(SSubsOf(ds, bs, p)[k].bucket)
  decreases |ds|
{ reveal SSubsOf(), SCountOf(); 
  if |ds| > 0 { SubsFacts(ds[1..], bs, p); }
}


lemma Base(pp: Opt)
  ensures TradesOf(pp) == STrades(TS(pp), 0) && TradesRej(TS(pp), 0) == STradesRej(TS(pp), 0)
  ensures BucketsOf(pp) == SBucketsFrom(TradesOf(pp), 0, [])
  ensures DesigsOf(pp) == SDesigs(DS(pp), 0) && DesigsRej(DS(pp), 0) == SDesigsRej(DS(pp), 0)
  ensures RelOf(pp) == SRelevant(DesigsOf(pp), InPln(pp), InStir(pp))
  ensures ClsWith(CLASSES, RelOf(pp)) == SClsWith(CLASSES, RelOf(pp))
  ensures RpmOk(Rpm(pp)) ==> SubsOf(RelOf(pp), BucketsOf(pp), Rpm(pp).v.r) == SSubsOf(RelOf(pp), BucketsOf(pp), Rpm(pp).v.r)
  ensures AsOfDt(pp).ADt? ==> NextDl(AsOfDt(pp).dt) == SNextDl(AsOfDt(pp).dt)
  ensures |STrades(TS(pp), 0)| <= |TS(pp)|
  ensures forall k :: 0 <= k < |STrades(TS(pp), 0)| ==> 0 <= SClassIdx(STrades(TS(pp), 0)[k].cls) && STrades(TS(pp), 0)[k].cat == (if SClassIdx(STrades(TS(pp), 0)[k].cls) <= 4 then U("eur_pln_ird") else U("eur_stir"))
  ensures forall k :: 0 <= k < |SDesigs(DS(pp), 0)| ==> 0 <= SClassIdx(SDesigs(DS(pp), 0)[k].cls) && SDesigs(DS(pp), 0)[k].bucket != []
{ reveal STrades(), STradesRej(), SBucketsFrom(), SDesigs(), SDesigsRej(), SRelevant(), SSubsOf(), SNextDl(), SClsWith(); 
  reveal TradesOf(), BucketsOf(), DesigsOf();
  EqTrades(TS(pp), 0); TradesLen(TS(pp), 0); TradesCls(TS(pp), 0);
  EqBuckets(TradesOf(pp), 0, []);
  EqDesigs(DS(pp), 0); DesigsCls(DS(pp), 0);
  EqRel(DesigsOf(pp), InPln(pp), InStir(pp));
  EqCls(CLASSES, RelOf(pp));
  if RpmOk(Rpm(pp)) { EqSubs(RelOf(pp), BucketsOf(pp), Rpm(pp).v.r); }
  if AsOfDt(pp).ADt? { EqNext(AsOfDt(pp).dt); }
}

// ---- One lemma per ensures of TwinCompute, about Compute(pp) ----
lemma C1(pp: Opt) ensures CpOf(pp) == StrOr(Get(pp, U("counterparty_ref")), U("UNSTATED")) {  reveal CpOf(); Base(pp); }
lemma C2(pp: Opt) ensures AsOfT(pp) == (if AS(pp).Some? && AS(pp).v.JStr? && SDateOf(AS(pp)).ADt? then AText(Trim(AS(pp).v.s)) else NoText) { reveal SDateOf();  reveal AsOfT(); Base(pp); }
lemma C3(pp: Opt) ensures InPln(pp) == (PL(pp) == Some(JBool(true))) {  Base(pp); }
lemma C4(pp: Opt) ensures InStir(pp) == (STR(pp) == Some(JBool(true))) {  Base(pp); }
lemma C5(pp: Opt) ensures AAOf(pp) == (if !(InPln(pp) || InStir(pp)) then Exempt else if !IsBool(EST(pp)) then Indet else if EST(pp) == Some(JBool(false)) then NotMet else if !IsBool(CCP(pp)) then Indet else if CCP(pp) == Some(JBool(false)) then NotMet else Met) {  reveal AAOf(); Base(pp); }
lemma C6(pp: Opt) ensures AAReasonOf(pp) == SAAReason(AAOf(pp), EST(pp) == Some(JBool(true))) { reveal SAAReason();  reveal AAOf(), AAReasonOf(); Base(pp); }
lemma C7(pp: Opt) ensures TradesOf(pp) == STrades(TS(pp), 0) { reveal STrades();  reveal TradesOf(); Base(pp); }
lemma C9(pp: Opt) ensures forall k :: 0 <= k < |TradesOf(pp)| ==> 0 <= SClassIdx(TradesOf(pp)[k].cls) && TradesOf(pp)[k].cat == (if SClassIdx(TradesOf(pp)[k].cls) <= 4 then U("eur_pln_ird") else U("eur_stir")) {  reveal TradesOf(); Base(pp); }
lemma C10(pp: Opt) ensures BucketsOf(pp) == SBucketsFrom(TradesOf(pp), 0, []) { reveal SBucketsFrom();  reveal TradesOf(), BucketsOf(); Base(pp); }
lemma C11(pp: Opt) ensures DesigsOf(pp) == SDesigs(DS(pp), 0) { reveal SDesigs();  reveal DesigsOf(); Base(pp); }
lemma C12(pp: Opt) ensures forall k :: 0 <= k < |DesigsOf(pp)| ==> 0 <= SClassIdx(DesigsOf(pp)[k].cls) && DesigsOf(pp)[k].bucket != [] {  reveal DesigsOf(); Base(pp); }
lemma C13(pp: Opt) ensures NotionalOf(pp) == (if SafeInt(NV(pp)) then ANum(NV(pp).v.r) else NoNum) {  reveal NotionalOf(); Base(pp); }
lemma C15(pp: Opt) ensures RepOf(pp) == (if !(InPln(pp) || InStir(pp)) then Exempt else if NotionalOf(pp).NoNum? then Indet else if NotionalOf(pp).r < 600000000000.0 then Exempt else if |SRelevant(DesigsOf(pp), InPln(pp), InStir(pp))| == 0 then Indet else if !SRpmOk(RPM(pp)) then Indet else if forall k :: 0 <= k < |SubsF(pp)| ==> SubsF(pp)[k].met then Met else NotMet) { reveal SRelevant();  reveal RepOf(), SubsF(), DesigsOf(), NotionalOf(); Base(pp); if RpmOk(Rpm(pp)) { SubsFacts(RelOf(pp), BucketsOf(pp), Rpm(pp).v.r); } }
lemma C16(pp: Opt) ensures SubsF(pp) == (if (InPln(pp) || InStir(pp)) && NotionalOf(pp).ANum? && NotionalOf(pp).r >= 600000000000.0 && SRpmOk(RPM(pp)) then SSubsOf(SRelevant(DesigsOf(pp), InPln(pp), InStir(pp)), BucketsOf(pp), RPM(pp).v.r) else []) { reveal SRelevant(), SSubsOf();  reveal SubsF(), BucketsOf(), DesigsOf(), NotionalOf(); Base(pp); }
lemma C17(pp: Opt) ensures forall k :: 0 <= k < |SubsF(pp)| ==> SubsF(pp)[k].rpm > 0.0 && SubsF(pp)[k].ann * SubsF(pp)[k].rpm == (12 * SubsF(pp)[k].raw) as real && SubsF(pp)[k].met == (SubsF(pp)[k].ann >= 5.0) {  reveal AAOf(), AAReasonOf(), RepOf(), RepReason(), SubsF(), RwOf(), RwReason(), RejOf(), RatOf(), TradesOf(), BucketsOf(), DesigsOf(), AsOfT(), DlT(), StartT(), SubT(), NotionalOf(), CpOf(); Base(pp); if RpmOk(Rpm(pp)) { SubsFacts(RelOf(pp), BucketsOf(pp), Rpm(pp).v.r); } }
lemma C18(pp: Opt) ensures forall k :: 0 <= k < |SubsF(pp)| ==> SubsF(pp)[k].raw == SCountOf(BucketsOf(pp), SubsF(pp)[k].bucket) && SubsF(pp)[k].basis == BASIS && SubsF(pp)[k].pk == SProtoKind(SubsF(pp)[k].bucket) { reveal SCountOf();  reveal SubsF(), BucketsOf(); Base(pp); if RpmOk(Rpm(pp)) { SubsFacts(RelOf(pp), BucketsOf(pp), Rpm(pp).v.r); } }
lemma C19(pp: Opt) ensures RepReason(pp) == SRepText(RepOf(pp), InPln(pp) || InStir(pp), NotionalOf(pp), |SRelevant(DesigsOf(pp), InPln(pp), InStir(pp))|, SClsWith(CLASSES, SRelevant(DesigsOf(pp), InPln(pp), InStir(pp)))) { reveal SRelevant(), SClsWith();  reveal RepOf(), RepReason(), DesigsOf(), NotionalOf(); Base(pp); }
lemma C20(pp: Opt) ensures DlT(pp) == (if SDateOf(AS(pp)).ADt? then AText(SNextDl(SDateOf(AS(pp)).dt).iso) else NoText) { reveal SNextDl(), SDateOf();  reveal DlT(); Base(pp); }
lemma C22(pp: Opt) ensures StartT(pp) == (if SDateOf(AS(pp)).NoDt? then NoText else if SDay(SNextDl(SDateOf(AS(pp)).dt)) == SDay(SANCHOR) then AText(U("2026-02-26")) else AText(SSix(SNextDl(SDateOf(AS(pp)).dt)).iso)) { reveal SNextDl(), SDateOf();  reveal StartT(); Base(pp); }
lemma C23(pp: Opt) ensures SubT(pp) == (if SSubDt(pp).ADt? then AText(SSubDt(pp).dt.iso) else NoText) { reveal SDateOf();  reveal SubT(), SDateOf(); Base(pp); }
lemma C24(pp: Opt) ensures RwOf(pp) == (if SDateOf(AS(pp)).NoDt? then Indet else if !(InPln(pp) || InStir(pp)) then Exempt else if SSubDt(pp).NoDt? then Indet else if SDay(SSubDt(pp).dt) <= SDay(SNextDl(SDateOf(AS(pp)).dt)) then Met else NotMet) { reveal SNextDl(), SDateOf();  reveal RwOf(); Base(pp); }
lemma C25(pp: Opt) ensures RwReason(pp) == SRwText(RwOf(pp), AsOfT(pp).NoText?, InPln(pp) || InStir(pp), SubT(pp), if DlT(pp).AText? then DlT(pp).t else []) {  reveal RwOf(), RwReason(), AsOfT(), DlT(), SubT(); Base(pp); }
lemma C26(pp: Opt) ensures RejOf(pp) == SDateRej(AS(pp), U("as_of_date")) + SBoolRej(PL(pp), U("clearing_threshold_exceeded.eur_pln_ird"), U("absent or not boolean; treated as not exceeded")) + SBoolRej(STR(pp), U("clearing_threshold_exceeded.eur_stir"), U("absent or not boolean; treated as not exceeded")) + AARejSpec(InPln(pp) || InStir(pp), EST(pp), CCP(pp)) + STradesRej(TS(pp), 0) + SRpmRej(RPM(pp)) + SDesigsRej(DS(pp), 0) + SNvRej(NV(pp), InPln(pp) || InStir(pp)) + SSubRej(pp) { reveal STradesRej(), SDesigsRej(), SDateRej(); 
  reveal RejOf();
  Base(pp);
  assert DateRej(Get(pp, U("as_of_date")), U("as_of_date")) == SDateRej(AS(pp), U("as_of_date"));
  assert AARej(pp) == AARejSpec(InPln(pp) || InStir(pp), EST(pp), CCP(pp));
  assert (if RpmOk(Rpm(pp)) then [] else [Rej(U("reference_period_months"), U("absent or not a positive integer"), Supp(Rpm(pp)))]) == SRpmRej(RPM(pp));
  assert (if !SafeInt(Nv(pp)) && AnyIn(pp) then [Rej(U("notional_clearing_volume_minor_units"), U("absent or not a safe integer"), Supp(Nv(pp)))] else []) == SNvRej(NV(pp), InPln(pp) || InStir(pp));
  assert (if SGiven(pp) then DateRej(Sx(pp), U("reporting_submission_date")) else []) == SSubRej(pp);
}
lemma C27(pp: Opt) ensures |RatOf(pp)| == (if |RejOf(pp)| > 0 then 7 else 6) {  reveal RejOf(), RatOf(); Base(pp); }
lemma C28(pp: Opt) ensures RatOf(pp)[0] == U("EMIR Article 7a Active Account Requirement posture classified for counterparty reference ") + CpOf(pp) + (if AsOfT(pp).AText? then U(" as of ") + AsOfT(pp).t else []) + U(".") {  reveal RatOf(), AsOfT(), CpOf(); Base(pp); }
lemma C29(pp: Opt) ensures RatOf(pp)[1] == U("In-scope categories: EUR/PLN interest rate derivatives = ") + SBT(InPln(pp)) + U(", EUR short-term interest rate derivatives = ") + SBT(InStir(pp)) + U(" (Article 7a(6)).") {  reveal RatOf(); Base(pp); }
lemma C30(pp: Opt) ensures RatOf(pp)[2] == U("Active-account obligation (Article 7a(1)): ") + SVT(AAOf(pp)) + U(". ") + AAReasonOf(pp) {  reveal AAOf(), AAReasonOf(), RatOf(); Base(pp); }
lemma C31(pp: Opt) ensures RatOf(pp)[3] == U("Representativeness obligation (Article 7a(4)): ") + SVT(RepOf(pp)) + U(". ") + RepReason(pp) {  reveal RepOf(), RepReason(), RatOf(); Base(pp); }
lemma C32(pp: Opt) ensures RatOf(pp)[4] == U("Reporting window (RTS Article 10): ") + SVT(RwOf(pp)) + U(". ") + RwReason(pp) {  reveal RwOf(), RwReason(), RatOf(); Base(pp); }
lemma C33(pp: Opt) ensures |RejOf(pp)| > 0 ==> RatOf(pp)[5] == Digits(|RejOf(pp)|) + (if |RejOf(pp)| == 1 then U(" supplied value was") else U(" supplied values were")) + U(" not usable and ") + (if |RejOf(pp)| == 1 then U("was") else U("were")) + U(" treated as absent or excluded, never silently guessed toward a MET/EXEMPT verdict. Each one is named in rejected_inputs.") {  reveal RatOf(); }
lemma C34(pp: Opt) ensures RatOf(pp)[|RatOf(pp)| - 1] == LAST_LINE {  reveal RatOf(); Base(pp); }

// ---- Witnesses ----
// Five cleared trades in a 12-month period average exactly five a year and meet the test; four over 12 months, or two over 6, do not.
lemma W1()
  ensures |SSubsOf([Desig(U("pln_fra"), U("pln_fra:any:any"), true)], [(U("pln_fra:any:any"), 5)], 12.0)| == 1 && SSubsOf([Desig(U("pln_fra"), U("pln_fra:any:any"), true)], [(U("pln_fra:any:any"), 5)], 12.0)[0].met
  ensures |SSubsOf([Desig(U("pln_fra"), U("pln_fra:any:any"), true)], [(U("pln_fra:any:any"), 4)], 12.0)| == 1 && !SSubsOf([Desig(U("pln_fra"), U("pln_fra:any:any"), true)], [(U("pln_fra:any:any"), 4)], 12.0)[0].met
  ensures |SSubsOf([Desig(U("pln_fra"), U("pln_fra:any:any"), true)], [(U("pln_fra:any:any"), 2)], 6.0)| == 1 && SSubsOf([Desig(U("pln_fra"), U("pln_fra:any:any"), true)], [(U("pln_fra:any:any"), 2)], 6.0)[0].ann == 4.0
  ensures |SSubsOf([Desig(U("pln_fra"), U("__proto__"), true)], [], 12.0)| == 1 && SSubsOf([Desig(U("pln_fra"), U("__proto__"), true)], [], 12.0)[0].pk == 1 && |SSubsOf([Desig(U("pln_fra"), U("toString"), true)], [], 12.0)| == 1 && SSubsOf([Desig(U("pln_fra"), U("toString"), true)], [], 12.0)[0].pk == 2
{ reveal SSubsOf(), SCountOf(); 
  reveal SCountOf();
  var b := U("pln_fra:any:any");
  assert SCountOf([(b, 5)], b) == 5 && SCountOf([(b, 4)], b) == 4 && SCountOf([(b, 2)], b) == 2;
  assert U("toString")[0] != U("__proto__")[0];
  assert U("toString") in [U("constructor"), U("__defineGetter__"), U("__defineSetter__"), U("hasOwnProperty"), U("__lookupGetter__"), U("__lookupSetter__"), U("isPrototypeOf"), U("propertyIsEnumerable"), U("toString"), U("valueOf"), U("toLocaleString")];
}
// As of 2026-08-07 the deadline is 2027-01-31; as of 2026-02-01 it is the first deadline, 2026-07-31.
lemma W2()
  ensures SNextDl(Dt(2026, 8, 7, U("2026-08-07"))).iso == U("2027-01-31")
  ensures SNextDl(Dt(2026, 2, 1, U("2026-02-01"))).iso == U("2026-07-31")
{ reveal SNextDl(); 
}

// ---- Shared library ----
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Lookup(ps[1..], key)
}
// A property read: only a (non-array) object has fields; any other value, and a missing one, reads as undefined.
function Get(x: Opt, key: seq<int>): Opt { if x.Some? && x.v.JObj? then Lookup(x.v.o, key) else None }
function GetJ(x: J, key: seq<int>): Opt { Get(Some(x), key) }
function Arr(x: Opt): seq<J> { if x.Some? && x.v.JArr? then x.v.a else [] }
// String.prototype.trim: WhiteSpace and LineTerminator code units.
predicate IsWs(k: int) {
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029
  || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }
// str(v, fallback): a text with something left after trim gives the trimmed text, anything else the fallback.
function StrOr(x: Opt, fb: seq<int>): seq<int> { if x.Some? && x.v.JStr? && |Trim(x.v.s)| > 0 then Trim(x.v.s) else fb }
predicate IsBool(x: Opt) { x.Some? && x.v.JBool? }
const MAXSAFE: int := 9007199254740991
predicate SafeInt(x: Opt) { x.Some? && x.v.JNum? && x.v.r == x.v.r.Floor as real && -(MAXSAFE as real) <= x.v.r <= MAXSAFE as real }
predicate IsDigit(c: int) { 48 <= c <= 57 }
function Digits(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else Digits(n / 10) + [48 + n % 10] }
function IntText(n: int): seq<int> { if n >= 0 then Digits(n) else [45] + Digits(-n) }
const CLASSES: seq<seq<int>> := [U("eur_fixed_float"), U("eur_ois"), U("eur_fra"), U("pln_fixed_float"), U("pln_fra"), U("eur_stir_euribor"), U("eur_stir_ester")]
const BASIS: seq<int> := U("Art 7a(4) EMIR: at least five cleared trades per most-relevant subcategory per class, on an annual average basis, per reference period.")
const LAST_LINE: seq<int> := U("This is not legal advice. The most-relevant subcategory designation per class is a caller-declared fact, not derived from market-wide data this kernel does not have access to; whether a trade genuinely cleared is likewise asserted, not independently verified.")

// String(v) for a JSON value: arrays join their elements with commas (null as empty text), objects give [object Object].
function JSString(j: J): seq<int> decreases j, (if j.JArr? then |j.a| + 1 else 0) {
  match j
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(r) => NumText(r)
  case JStr(s) => s
  case JArr(a) => JoinFrom(j, 0)
  case JObj(_) => U("[object Object]")
}
function JoinFrom(j: J, i: nat): seq<int> requires j.JArr? && i <= |j.a| decreases j, |j.a| - i {
  if i == |j.a| then [] else
  (if i > 0 then [44] else []) + (if j.a[i] == JNull then [] else (assert j.a[i] in j.a; JSString(j.a[i]))) + JoinFrom(j, i + 1)
}
function TypeOf(j: J): seq<int> { match j case JBool(_) => U("boolean") case JNum(_) => U("number") case JStr(_) => U("string") case _ => U("object") }

// Number::toString for a double: the shortest digits that round back to the value (closest, then even, on a tie).
function P2(n: nat): (r: nat) ensures r >= 1 { if n == 0 then 1 else 2 * P2(n - 1) }
function P10(n: nat): (r: nat) ensures r >= 1 { if n == 0 then 1 else 10 * P10(n - 1) }
function Pow2R(e: int): (r: real) ensures r > 0.0 { if e >= 0 then P2(e) as real else 1.0 / (P2(-e) as real) }
function Pow10R(e: int): (r: real) ensures r > 0.0 { if e >= 0 then P10(e) as real else 1.0 / (P10(-e) as real) }
// Binary exponent e with r / 2^e in [2^52, 2^53), or -1074 for a subnormal value.
function BinUp(r: real, e: int, p: real): int decreases 971 - e { if e >= 971 || r < p then e else BinUp(r, e + 1, 2.0 * p) }
function BinDown(r: real, e: int, q: real): int decreases e + 1074 { if e <= -1074 || r >= q then e else BinDown(r, e - 1, q / 2.0) }
// Decimal exponent n with 10^(n-1) <= r < 10^n.
function DecUp(r: real, n: int, p: real): int decreases 310 - n { if n >= 310 || r < p then n else DecUp(r, n + 1, 10.0 * p) }
function DecDown(r: real, n: int, q: real): int decreases n + 330 { if n <= -330 || r >= q then n else DecDown(r, n - 1, q / 10.0) }
function Short(r: real, k: nat, n: int, lo: real, hi: real, incl: bool): (int, int) decreases 17 - k {
  var q := n - k;
  var sc := Pow10R(q);
  var s0 := (r / sc).Floor;
  var v0 := s0 as real * sc;
  var v1 := (s0 + 1) as real * sc;
  var c0 := if incl then lo <= v0 <= hi else lo < v0 < hi;
  var c1 := if incl then lo <= v1 <= hi else lo < v1 < hi;
  if k >= 17 || c0 || c1 then
    (if c0 && c1 then (if r - v0 < v1 - r then s0 else if v1 - r < r - v0 then s0 + 1 else if s0 % 2 == 0 then s0 else s0 + 1) else if c1 then s0 + 1 else s0, q)
  else Short(r, k + 1, n, lo, hi, incl)
}
function Zeros(n: nat): seq<int> { seq(n, _ => 48) }
function Strip(m: nat, z: nat): (nat, nat) decreases m { if m > 0 && m % 10 == 0 then Strip(m / 10, z + 1) else (m, z) }
function Fmt(s: nat, q: int): seq<int> {
  var sz := Strip(s, 0);
  var d := Digits(sz.0);
  var n := |d| + sz.1 + q;
  if |d| <= n <= 21 then d + Zeros(n - |d|)
  else if 0 < n <= 21 then d[..n] + [46] + d[n..]
  else if -6 < n <= 0 then U("0.") + Zeros(-n) + d
  else
    var e := n - 1;
    var es := (if e >= 0 then [43] else [45]) + Digits(if e >= 0 then e else -e);
    if |d| == 1 then d + [101] + es else d[..1] + [46] + d[1..] + [101] + es
}
function PosText(r: real): seq<int> requires r > 0.0 {
  var e := if r >= P2(52) as real then BinUp(r, 0, P2(53) as real) else BinDown(r, 0, P2(52) as real);
  var m := (r / Pow2R(e)).Floor;
  var lo := r - (if m == P2(52) && e > -1074 then Pow2R(e - 2) else Pow2R(e - 1));
  var hi := r + Pow2R(e - 1);
  var n := if r >= 1.0 then DecUp(r, 1, 10.0) else DecDown(r, 0, 0.1);
  var sq := Short(r, 1, n, lo, hi, m % 2 == 0);
  if sq.0 <= 0 then U("0") else Fmt(sq.0, sq.1)
}
function NumText(r: real): seq<int> { if r == 0.0 then U("0") else if r < 0.0 then [45] + PosText(-r) else PosText(r) }
const CITATIONS: J := JObj([(U("active_account_obligation"), JObj([(U("source"), JStr(U("Article 7a(1) and 7a(6) EMIR (inserted by Regulation (EU) 2024/2987)"))), (U("detail"), JStr(U("An in-scope counterparty shall hold at least one active account at an Article-14-authorised CCP for the categories in paragraph 6 (EUR/PLN interest rate derivatives; EUR short-term interest rate derivatives).")))])), (U("representativeness_threshold"), JObj([(U("source"), JStr(U("Article 7a(4) EMIR"))), (U("detail"), JStr(U("The representativeness obligation does not apply to counterparties with a notional clearing volume outstanding below EUR 6 billion in the paragraph-6 derivative contracts.")))])), (U("representativeness_test"), JObj([(U("source"), JStr(U("Article 7a(4) EMIR"))), (U("detail"), JStr(U("Counterparties above the threshold shall clear, on an annual average basis, at least five trades in each of the most relevant subcategories per class of derivative contracts and per reference period.")))])), (U("subcategory_tables"), JObj([(U("source"), JStr(U("Commission Delegated Regulation (EU) 2026/305, Articles 4-6 and Annex I"))), (U("detail"), JStr(U("Defines the size/maturity subcategory bucketing tables per class: EUR fixed-to-float, OIS, FRA (Article 4); PLN fixed-to-float and FRA, single any/any bucket (Article 5); EUR STIR Euribor and euro short-term rate, maturity-only buckets (Article 6).")))])), (U("reporting_window"), JObj([(U("source"), JStr(U("Commission Delegated Regulation (EU) 2026/305, Article 10"))), (U("detail"), JStr(U("Reports are due on the last day of January and the last day of July each year. The first submission falls no earlier than six months from the RTS entry into force of 2026-02-26; the spec states the first report as the dated fact 2026-07-31.")))]))])
const NOT_PROVEN: J := JArr([JObj([(U("item"), JStr(U("Not legal advice"))), (U("detail"), JStr(U("This kernel classifies an Article 7a active-account and representativeness posture from caller-declared facts. It is not a substitute for counsel, ESMA, or the counterparty's own compliance review.")))]), JObj([(U("item"), JStr(U("Most-relevant subcategory designation"))), (U("detail"), JStr(U("Which subcategories are the class's ESMA-designated \"most relevant\" ones for a reference period is a market-wide volume ranking published externally, not derivable from one counterparty's own trades. This kernel takes it as a caller-declared fact (subcategory_designations[].most_relevant) and does not verify it against any external source.")))]), JObj([(U("item"), JStr(U("Annualization is a linear simplification"))), (U("detail"), JStr(U("A trade count over a reference period shorter than 12 months is annualized by simple linear scaling (count * 12 / reference_period_months). This is a documented simplification, not a seasonally-aware estimate.")))]), JObj([(U("item"), JStr(U("Trade-level \"cleared\" status is asserted"))), (U("detail"), JStr(U("Whether a declared trade was in fact cleared at an authorised CCP, and its size/maturity/class classification, are caller-supplied and asserted, not independently verified against a CCP or trade repository record.")))]), JObj([(U("item"), JStr(U("Clearing-threshold exceedance is asserted"))), (U("detail"), JStr(U("Whether the counterparty exceeds the Article 4a EMIR clearing threshold for each category is a caller-declared boolean, not independently recomputed here.")))])])
const FENCE: seq<int> := U("This is not legal advice and is not an ESMA or CCP determination. The most-relevant subcategory designation per class is taken as a caller-declared fact; this kernel does not compute it from market-wide data. Whether a declared trade genuinely cleared, and whether the counterparty genuinely exceeds the Article 4a clearing threshold, are asserted by the caller, not independently verified.")
const NOTE: seq<int> := U("Deterministic EMIR Article 7a Active Account Requirement posture classification for one stated point in time. Single-run and stateless: it holds no records, runs on no schedule, and retains nothing.")
