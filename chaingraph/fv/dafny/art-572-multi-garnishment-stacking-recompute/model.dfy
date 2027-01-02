// Model of compute() for art-572-multi-garnishment-stacking-recompute: output_payload and compliance_flags.
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt<T> = None | Some(v: T)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> decreases |o| {
  if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Find(o[1..], k)
}
// x.k: undefined unless x is a plain object holding k
function Get(x: Opt<J>, k: seq<int>): Opt<J> { match x case Some(JObj(o)) => Find(o, k) case _ => None }

predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }

function Digits(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else Digits(n / 10) + [48 + n % 10] }
function IntText(n: int): seq<int> { if n < 0 then [45] + Digits(-n) else Digits(n) }
predicate IsInt(r: real) { r.Floor as real == r }
const MAXSAFE: real := 9007199254740991.0
// typeof v === 'number' && Number.isSafeInteger(v)
predicate Safe(v: Opt<J>) { v.Some? && v.v.JNum? && IsInt(v.v.r) && -MAXSAFE <= v.v.r <= MAXSAFE }
// String(v) of a number: safe whole numbers are written here; any other number by NS, JavaScript's own number-to-text, taken as given
function NumText(r: real, NS: real -> seq<int>): seq<int> { if IsInt(r) && -MAXSAFE <= r <= MAXSAFE then IntText(r.Floor) else NS(r) }
function Str(x: J, NS: real -> seq<int>): seq<int> decreases x, 1 {
  match x
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(r) => NumText(r, NS)
  case JStr(s) => s
  case JObj(_) => U("[object Object]")
  case JArr(a) => Join(a, NS)
}
function Join(a: seq<J>, NS: real -> seq<int>): seq<int> decreases a, 0 {
  if |a| == 0 then []
  else (if a[0] == JNull then [] else Str(a[0], NS)) + (if |a| > 1 then [44] else []) + Join(a[1..], NS)
}
predicate NonEmptyStr(v: Opt<J>) { v.Some? && v.v.JStr? && |Trim(v.v.s)| > 0 }
predicate IsDig(c: int) { 48 <= c <= 57 }
// toUpperCase for Latin-1 and a few more letters; None when the text has a code unit the model does not map
function Up1(c: int): Opt<seq<int>> {
  if 97 <= c <= 122 || (0xE0 <= c <= 0xFE && c != 0xF7) then Some([c - 32])
  else if c == 0xDF then Some([83, 83]) else if c == 0xFF then Some([0x178]) else if c == 0xB5 then Some([0x39C]) else if c == 0x17F then Some([83])
  else if c < 0x100 || c == 0x130 || c == 0x178 || c == 0x39C || c == 0x20AC || c == 0x212A || 0xFF10 <= c <= 0xFF19 || c == 0xD83D || c == 0xDE00 then Some([c]) else None
}
function Upper(s: seq<int>): Opt<seq<int>> decreases |s| {
  if |s| == 0 then Some([])
  else var h := Up1(s[0]); var r := Upper(s[1..]); if h.None? || r.None? then None else Some(h.v + r.v)
}

// 2dp display of an integer number of minor units
function Pad2(n: nat): seq<int> requires n < 100 { if n < 10 then [48, 48 + n] else Digits(n) }
// whole part above 2^53 - 1 written by NS, as JavaScript writes the double
function Disp(m: int, NS: real -> seq<int>): seq<int> { var a := if m < 0 then -m else m; (if m < 0 then [45] else []) + (if a / 100 <= 9007199254740991 then Digits(a / 100) else NS((a / 100) as real)) + [46] + Pad2(a % 100) }

datatype Sup = SNull | SNum(r: real) | SText(t: seq<int>)
datatype Rej = Rej(where: seq<int>, reason: seq<int>, supplied: Sup)
function TypeOf(j: J): seq<int> { match j case JStr(_) => U("string") case JBool(_) => U("boolean") case _ => U("object") }
// toMinorUnits: the amount used, and the rejection if any
datatype MU = MU(amt: int, rej: seq<Rej>)
function ToMinor(v: Opt<J>, where: seq<int>, NS: real -> seq<int>): MU {
  if Safe(v) then MU(v.v.r.Floor, [])
  else if v.None? || v.v == JNull || v.v == JStr([]) then MU(0, [Rej(where, U("absent"), SNull)])
  else match v.v
    case JNum(r) => MU(0, [Rej(where, U("not a safe integer number of minor units"), SNum(r))])
    case _ => MU(0, [Rej(where, U("expected an integer number of minor units, got ") + TypeOf(v.v), SText(Str(v.v, NS)))])
}

function Min(a: int, b: int): int { if a < b then a else b }
function Pos(a: int): int { if a > 0 then a else 0 }
function StrOr(v: Opt<J>, fb: seq<int>): seq<int> { if NonEmptyStr(v) then Trim(v.v.s) else fb }
// obj(v) and arr(v)
function Obj(v: Opt<J>): Opt<J> { if v.Some? && v.v.JObj? then v else Some(JObj([])) }
function Arr(v: Opt<J>): seq<J> { if v.Some? && v.v.JArr? then v.v.a else [] }
predicate Filled(v: Opt<J>) { v.Some? && v.v != JNull && !(v.v.JStr? && |Trim(v.v.s)| == 0) }
predicate Blank(v: Opt<J>) { v.Some? && v.v.JStr? && |Trim(v.v.s)| == 0 }
function Bool(b: bool): seq<int> { if b then U("true") else U("false") }
// Math.round(m * p / 100)
function PctOf(m: int, p: real): int { (m as real * p / 100.0 + 0.5).Floor }
function Idx(pre: string, i: nat, post: string): seq<int> { U(pre) + Digits(i) + U(post) }
// pp || {}
function N(pp: Opt<J>): Opt<J> { if pp.None? || pp.v == JNull || pp.v == JBool(false) || pp.v == JNum(0.0) || pp.v == JStr([]) then Some(JObj([])) else pp }

const TYPES: seq<seq<int>> := [U("child_support"), U("federal_tax_levy"), U("state_levy"), U("hea_awg"), U("creditor"), U("other")]
const B_UNREC: seq<int> := U("Unrecognised order type; treated as zero cap.")
const B_FTL: seq<int> := U("Federal tax levy: exempt from the CCPA percentage limitations; capped here only at remaining disposable earnings. The IRS exempt-amount table is not computed by this kernel.")
const B_SLDEF: seq<int> := U("No state_overlay.state_levy_cap_percent was declared; defaulted to the general CCPA 25% / 30x-floor cap. This is not necessarily the governing state's figure.")
const B_HEA: seq<int> := U("HEA Administrative Wage Garnishment: lesser of 15% of disposable earnings and the amount by which disposable earnings exceed 30x the federal minimum wage.")
const B_GEN: seq<int> := U("General CCPA cap: lesser of 25% of disposable earnings and the amount by which disposable earnings exceed 30x the federal minimum wage.")
const R_SLDEF: seq<int> := U("no state_overlay.state_levy_cap_percent declared; defaulted to the general CCPA cap, which may not be the governing state figure")
const R_NOTTYPE: seq<int> := U("not one of child_support, federal_tax_levy, state_levy, hea_awg, creditor, other")
const R_NEG: seq<int> := U("legally-required deductions exceed gross earnings; disposable earnings floored at zero")
const DET_NOTIN: seq<int> := U("The notice names an order that is not in the order stack supplied. It is carried here rather than dropped; the stack may be incomplete.")
const DET_EQ: seq<int> := U("The independently recomputed withholding equals the amount the notice states for this order.")
const DET_NE: seq<int> := U("The independently recomputed withholding differs from the amount the notice states for this order.")
const DET_NONOTICE: seq<int> := U("The order stack has this order but the notice names no figure for it, so there is nothing to compare against.")
const IND_ORDERS: seq<int> := U("No garnishment orders were supplied, so no stack could be recomputed.")
const IND_GROSS: seq<int> := U("No gross earnings were supplied, so disposable earnings could not be established.")
const IND_NOTICE: seq<int> := U("No noticed withholding amounts were supplied, so the recomputed stack has nothing to compare against.")
const L_NEG: seq<int> := U("Legally-required deductions exceeded gross earnings; disposable earnings were floored at zero rather than allowed to go negative.")
const L_ALL: seq<int> := U("Every order was withheld in full against its own claimed amount, subject to its statutory cap.")
const EXPONENT: int := 2
const CITES: seq<(seq<int>, seq<int>, seq<int>)> := [(U("ccpa_support_tiers"), U("Consumer Credit Protection Act Title III, 15 U.S.C. Sec. 1673(b)"), U("Support-order withholding tiers of 50/55/60/65% of disposable earnings, keyed on whether the obligor supports another spouse/child and whether arrears exceed 12 weeks. Re-verify against primary text before relying on it (research findings, not facts).")),
  (U("ccpa_general_cap"), U("29 CFR Part 870 / CCPA Sec. 303"), U("General garnishment ceiling of 25% of disposable earnings, or the amount by which disposable earnings exceed 30 times the federal minimum wage, whichever is less.")),
  (U("federal_tax_levy_exemption"), U("26 U.S.C. Sec. 6334; CCPA Sec. 303(b)"), U("A federal tax levy is exempt from the CCPA percentage limitations that bind every other order type modelled here. The IRS Publication 1494 wage-bracket exempt-amount table is NOT computed by this kernel.")),
  (U("hea_awg"), U("34 CFR Part 34 (Administrative Wage Garnishment); DOL Fact Sheet 30"), U("Administrative Wage Garnishment on defaulted federal student loans is capped at 15% of disposable earnings, and may not reduce weekly pay below 30 times the federal minimum wage.")),
  (U("dol_fact_sheet_30"), U("U.S. DOL Wage and Hour Division, Fact Sheet 30"), U("General guidance on Title III of the CCPA, cited for the aggregate-ceiling pattern this kernel applies across a multi-order stack."))]
const NOT_PROVEN: seq<(seq<int>, seq<int>)> := [(U("Not legal advice"), U("This kernel recomputes statutory-cap arithmetic from caller-declared facts about one pay period. It is not a substitute for counsel, a state agency, or the employer's own legal review.")),
  (U("Federal tax levy exempt amount"), U("A federal_tax_levy order is capped only at remaining disposable earnings, not at the IRS Publication 1494 wage-bracket exempt-amount table, which this kernel does not compute.")),
  (U("State levy percentage"), U("No 50-state table is bundled. A state_levy order uses the caller-declared state_overlay.state_levy_cap_percent where supplied; absent that, it defaults to the general CCPA cap, which may not be the correct figure for the governing state.")),
  (U("Aggregate-ceiling simplification"), U("The combined cap across every order in the stack is modelled here as the single highest individual statutory cap present. This is a documented simplification of a fact-specific area of law, not a comprehensive multi-order interaction rule for every jurisdiction.")),
  (U("Priority ordering"), U("Orders are withheld in the order the caller lists orders[] in. This kernel infers no priority from order type and does not verify that the supplied order matches the governing statute or a court's instructions.")),
  (U("Input accuracy"), U("Gross earnings, legally-required deductions, and every order's claimed amount are caller-supplied and asserted, not independently verified against payroll records or a court order."))]
const FENCE: seq<int> := U("This is not legal advice. Orders are withheld in the priority order the caller supplies, subject to each order's own statutory cap and an aggregate ceiling equal to the single highest individual cap present in the stack. A federal tax levy is capped only at remaining disposable earnings, not the IRS exempt-amount table. A state levy uses a caller-declared percentage where supplied, otherwise the general CCPA cap. No 50-state table is bundled. A divergence against a supplied notice is an arithmetic finding about the figures supplied here, never a legal determination.")
const NOTE: seq<int> := U("Deterministic multi-garnishment stacking recomputation for one stated pay period. Single-run and stateless: it holds no records, runs on no schedule, and retains nothing. It performs no payroll processing and makes no assertion that any order is valid, enforceable, or correctly served.")
const BASIS: seq<int> := U("The recomputed side of every comparison is derived here from disposable earnings and the caller-declared order stack, allocated in the order the orders[] array was supplied. It is not read from a garnishment notice. A comparison is only meaningful because the two sides have independent provenance.")
const LAST_LINE: seq<int> := U("This is not legal advice. The statutory caps modelled here (CCPA support tiers, the general CCPA cap, the HEA AWG cap, and the federal-tax-levy CCPA exemption) are a simplification of a fact-specific area of law; a state's own wage-garnishment statute, a court's instructions, or counsel govern over this arithmetic.")
// ---- the model ----
type NumS = real -> seq<int>
datatype Ded = Ded(lab: seq<int>, amt: int, disp: seq<int>)
function DedOne(d0: J, i: nat, NS: NumS): (Ded, seq<Rej>) {
  var d := Obj(Some(d0));
  var mu := ToMinor(Get(d, U("amount_minor_units")), Idx("legally_required_deductions[", i, "].amount_minor_units"), NS);
  (Ded(StrOr(Get(d, U("label")), U("DEDUCTION-") + Digits(i + 1)), mu.amt, Disp(mu.amt, NS)), mu.rej)
}
function Deds(a: seq<J>, NS: NumS): seq<(Ded, seq<Rej>)> { seq(|a|, k requires 0 <= k < |a| => DedOne(a[k], k, NS)) }
function SumDB(d: seq<Ded>): int decreases |d| { if |d| == 0 then 0 else SumDB(d[..|d| - 1]) + d[|d| - 1].amt }

datatype OP = OP(id: seq<int>, lab: seq<int>, typ: Opt<seq<int>>, arrears: bool, second: bool, claimed: int)
function OrdOne(o0: J, i: nat, NS: NumS): (OP, seq<Rej>) {
  var o := Obj(Some(o0));
  var id := StrOr(Get(o, U("order_id")), U("ORDER-") + Digits(i + 1));
  var ts := StrOr(Get(o, U("type")), []);
  var typ: Opt<seq<int>> := if ts in TYPES then Some(ts) else None;
  var tr := if typ.Some? then [] else [Rej(Idx("orders[", i, "].type"), if ts == [] then U("absent") else R_NOTTYPE, if ts == [] then SNull else SText(ts))];
  var mu := ToMinor(Get(o, U("claimed_amount_minor_units")), Idx("orders[", i, "].claimed_amount_minor_units"), NS);
  (OP(id, StrOr(Get(o, U("label")), id), typ, Get(o, U("arrears_over_12wk")) == Some(JBool(true)), Get(o, U("second_family")) == Some(JBool(true)), mu.amt), tr + mu.rej)
}
function Ords(a: seq<J>, NS: NumS): seq<(OP, seq<Rej>)> { seq(|a|, k requires 0 <= k < |a| => OrdOne(a[k], k, NS)) }
function RejL<T>(ps: seq<(T, seq<Rej>)>): seq<Rej> decreases |ps| { if |ps| == 0 then [] else ps[0].1 + RejL(ps[1..]) }

datatype Cap = Cap(cap: int, basis: seq<int>, ccpa: bool, rej: seq<Rej>)
function CapOf(p: OP, i: nat, d: int, fl: int, ov: Opt<real>, NS: NumS): Cap {
  var nn := Pos(d - fl);
  var gen := Min(PctOf(d, 25.0), nn);
  if p.typ.None? then Cap(0, B_UNREC, true, [])
  else if p.typ.v == U("child_support") then
    var pct := if p.arrears then (if p.second then 55 else 65) else (if p.second then 50 else 60);
    Cap(PctOf(d, pct as real), U("CCPA Title III support tier: ") + Digits(pct) + U("% of disposable earnings (arrears>12wk=") + Bool(p.arrears) + U(", second_family=") + Bool(p.second) + U(")."), true, [])
  else if p.typ.v == U("federal_tax_levy") then Cap(d, B_FTL, false, [])
  else if p.typ.v == U("state_levy") then
    if ov.Some? then Cap(PctOf(d, ov.v), U("Declared state overlay: ") + NumText(ov.v, NS) + U("% of disposable earnings (caller-supplied state_levy_cap_percent)."), true, [])
    else Cap(gen, B_SLDEF, true, [Rej(Idx("orders[", i, "] (state_levy)"), R_SLDEF, SNull)])
  else if p.typ.v == U("hea_awg") then Cap(Min(PctOf(d, 15.0), nn), B_HEA, true, [])
  else Cap(gen, B_GEN, true, [])
}
function Caps(ps: seq<OP>, d: int, fl: int, ov: Opt<real>, NS: NumS): seq<Cap> { seq(|ps|, k requires 0 <= k < |ps| => CapOf(ps[k], k, d, fl, ov, NS)) }
function MaxC(cs: seq<Cap>): int decreases |cs| { if |cs| == 0 then 0 else var m := MaxC(cs[..|cs| - 1]); if cs[|cs| - 1].cap > m then cs[|cs| - 1].cap else m }
function RejCaps(cs: seq<Cap>): seq<Rej> decreases |cs| { if |cs| == 0 then [] else cs[0].rej + RejCaps(cs[1..]) }

datatype OrdOut = OrdOut(id: seq<int>, lab: seq<int>, typ: Opt<seq<int>>, arrears: Opt<bool>, second: Opt<bool>, claimed: int, claimedDisp: seq<int>,
  cap: int, capDisp: seq<int>, basis: seq<int>, ccpa: bool, withheld: int, withDisp: seq<int>, short: int, shortDisp: seq<int>, full: bool)
opaque function MkOut(p: OP, c: Cap, w: int, NS: NumS): OrdOut {
  var sh := Pos(p.claimed) - w;
  OrdOut(p.id, p.lab, p.typ, if p.typ == Some(U("child_support")) then Some(p.arrears) else None, if p.typ == Some(U("child_support")) then Some(p.second) else None,
    p.claimed, Disp(p.claimed, NS), c.cap, Disp(c.cap, NS), c.basis, c.ccpa, w, Disp(w, NS), Pos(sh), Disp(Pos(sh), NS), sh <= 0)
}
// withhold in the order supplied against each order's cap, the remaining disposable earnings and the remaining aggregate ceiling
opaque function Alloc(ps: seq<OP>, cs: seq<Cap>, rd: int, ra: int, NS: NumS): seq<OrdOut> requires |ps| == |cs| decreases |ps| {
  if |ps| == 0 then []
  else
    var w := Pos(Min(Min(Min(Pos(ps[0].claimed), Pos(cs[0].cap)), rd), ra));
    [MkOut(ps[0], cs[0], w, NS)] + Alloc(ps[1..], cs[1..], rd - w, ra - w, NS)
}
function FirstSh(os: seq<OrdOut>): Opt<seq<int>> decreases |os| { if |os| == 0 then None else if os[0].short > 0 then Some(os[0].id) else FirstSh(os[1..]) }
function SumWB(os: seq<OrdOut>): int decreases |os| { if |os| == 0 then 0 else os[0].withheld + SumWB(os[1..]) }
predicate HasT(os: seq<OrdOut>, t: seq<int>) decreases |os| { |os| > 0 && (os[0].typ == Some(t) || HasT(os[1..], t)) }

datatype DRow = DRow(id: seq<int>, inStack: bool, rec: Opt<int>, recDisp: Opt<seq<int>>, noticed: Opt<int>, notDisp: Opt<seq<int>>, diff: Opt<int>, diffDisp: Opt<seq<int>>, agrees: bool, detail: seq<int>)
function FindOrd(os: seq<OrdOut>, id: seq<int>): Opt<OrdOut> decreases |os| { if |os| == 0 then None else if os[0].id == id then Some(os[0]) else FindOrd(os[1..], id) }
function NRow(r0: J, i: nat, os: seq<OrdOut>, NS: NumS): (DRow, seq<Rej>) {
  var r := Obj(Some(r0));
  var id := StrOr(Get(r, U("order_id")), U("NOTICED-") + Digits(i + 1));
  var mu := ToMinor(Get(r, U("amount_minor_units")), Idx("noticed_amounts[", i, "].amount_minor_units"), NS);
  var m := FindOrd(os, id);
  if m.None? then (DRow(id, false, None, None, Some(mu.amt), Some(Disp(mu.amt, NS)), None, None, false, DET_NOTIN), mu.rej)
  else
    var df := m.v.withheld - mu.amt;
    (DRow(id, true, Some(m.v.withheld), Some(m.v.withDisp), Some(mu.amt), Some(Disp(mu.amt, NS)), Some(df), Some(Disp(df, NS)), df == 0, if df == 0 then DET_EQ else DET_NE), mu.rej)
}
function NRows(a: seq<J>, os: seq<OrdOut>, NS: NumS): seq<(DRow, seq<Rej>)> { seq(|a|, k requires 0 <= k < |a| => NRow(a[k], k, os, NS)) }
function Unseen(os: seq<OrdOut>, seen: seq<seq<int>>): seq<DRow> decreases |os| {
  if |os| == 0 then []
  else (if os[0].id in seen then [] else [DRow(os[0].id, true, Some(os[0].withheld), Some(os[0].withDisp), None, None, None, None, false, DET_NONOTICE)]) + Unseen(os[1..], seen)
}
function CountDis(d: seq<DRow>): nat decreases |d| { if |d| == 0 then 0 else (if d[0].agrees then 0 else 1) + CountDis(d[1..]) }

datatype Verdict = Matches | Diverges | Indeterminate
datatype Out = Out(empRef: seq<int>, period: seq<int>, currency: seq<int>, gross: int, grossDisp: seq<int>, deds: seq<Ded>, totDed: int, totDedDisp: seq<int>,
  disp: int, dispDisp: seq<int>, floored: bool, fmw: int, fmwDisp: seq<int>, override: bool, dated: seq<int>, floor: int, floorDisp: seq<int>, overlay: J,
  orders: seq<OrdOut>, agg: int, aggDisp: seq<int>, first: Opt<seq<int>>, totW: int, totWDisp: seq<int>, net: int, netDisp: seq<int>, noticed: bool,
  diff: seq<DRow>, verdict: Verdict, reason: Opt<seq<int>>, rejected: seq<Rej>, rationale: seq<seq<int>>, flags: seq<seq<int>>, missing: seq<seq<int>>, fits: bool)

function JoinC(s: seq<seq<int>>): seq<int> decreases |s| { if |s| == 0 then [] else if |s| == 1 then s[0] else s[0] + U(", ") + JoinC(s[1..]) }
function Plural(n: int): seq<int> { if n == 1 then [] else U("s") }

function Rationale(per: seq<int>, emp: seq<int>, cur: seq<int>, d: int, g: int, tot: int, neg: bool, fmw: int, ovr: bool, dated: seq<int>, fl: int,
  n: nat, agg: int, first: Opt<seq<int>>, tw: int, net: int, v: Verdict, reason: seq<int>, nd: nat, dis: nat, nrej: nat, NS: NumS): seq<seq<int>> {
  [U("Garnishment stack recomputed for period ") + per + U(" on employee reference ") + emp + U(".")]
  + [U("Disposable earnings of ") + Disp(d, NS) + [32] + cur + U(" were derived from gross earnings of ") + Disp(g, NS) + [32] + cur + U(" less ") + Disp(tot, NS) + [32] + cur + U(" of legally-required deductions.")]
  + (if neg then [L_NEG] else [])
  + [U("The federal minimum wage figure used was ") + Disp(fmw, NS) + [32] + cur + U("/hour (") + (if ovr then U("a caller override dated ") else U("a dated prefill from ")) + dated + U("), giving a 30x weekly floor of ") + Disp(fl, NS) + [32] + cur + U(".")]
  + [Digits(n) + U(" order") + Plural(n) + U(" were withheld in the priority order supplied, subject to each order's own statutory cap and an aggregate ceiling of ") + Disp(agg, NS) + [32] + cur + U(" (the single highest individual cap present in the stack).")]
  + [if first.None? then L_ALL else U("The stack ran out of capacity at order ") + first.v + U(", the first order whose claimed amount could not be withheld in full within its cap and the remaining disposable earnings and aggregate ceiling.")]
  + [U("Total withheld across the stack is ") + Disp(tw, NS) + [32] + cur + U(", leaving the employee ") + Disp(net, NS) + [32] + cur + U(" of disposable earnings for the period.")]
  + [if v == Indeterminate then U("Verdict is INDETERMINATE: ") + reason
     else if v == Matches then U("The independently recomputed withholding agrees with every one of the ") + Digits(nd) + U(" order") + Plural(nd) + U(" the notice states a figure for. The left-hand side was computed here from the order stack, not lifted from the notice.")
     else U("The independently recomputed withholding diverges from the notice on ") + Digits(dis) + U(" of ") + Digits(nd) + U(" order") + Plural(nd) + U(". Each difference is listed with both figures. A divergence is an arithmetic finding about the order stack and figures supplied here, not a legal determination.")]
  + (if nrej > 0 then [Digits(nrej) + U(" supplied value") + (if nrej == 1 then U(" was") else U("s were")) + U(" not usable and ") + (if nrej == 1 then U("was") else U("were")) + U(" treated as zero, ignored, or defaulted. Each one is named in rejected_inputs rather than silently dropped.")] else [])
  + [LAST_LINE]
}

function Missing(pp: Opt<J>): seq<seq<int>> {
  (if Filled(Get(pp, U("currency"))) then [] else [U("currency")]) + (if Filled(Get(pp, U("employee_ref"))) then [] else [U("employee_ref")])
    + (if Blank(Get(pp, U("federal_minimum_wage_dated"))) then [U("federal_minimum_wage_dated")] else []) + (if Blank(Get(pp, U("federal_minimum_wage_minor_units"))) then [U("federal_minimum_wage_minor_units")] else [])
    + (if Filled(Get(pp, U("gross_minor_units"))) then [] else [U("gross_minor_units")]) + (if Blank(Get(pp, U("legally_required_deductions"))) then [U("legally_required_deductions")] else [])
    + (if Blank(Get(pp, U("noticed_amounts"))) then [U("noticed_amounts")] else []) + (if Filled(Get(pp, U("orders"))) then [] else [U("orders")])
    + (if Filled(Get(pp, U("period_label"))) then [] else [U("period_label")]) + (if Blank(Get(pp, U("state_overlay"))) then [U("state_overlay")] else [])
}

datatype St = St(missing: seq<seq<int>>, emp: seq<int>, per: seq<int>, up: Opt<seq<int>>, cur: seq<int>, g: MU, ds: seq<(Ded, seq<Rej>)>, dl: seq<Ded>, tot: int, raw: int, neg: bool, d: int,
  fsup: bool, fm: MU, dated: seq<int>, fl: int, ov: Opt<J>, sp: Opt<J>, ovp: Opt<real>, os: seq<(OP, seq<Rej>)>, ps: seq<OP>, cs: seq<Cap>, agg: int, al: seq<OrdOut>,
  first: Opt<seq<int>>, tw: int, net: int, noticed: bool, nt: Opt<J>, nr: seq<(DRow, seq<Rej>)>, rows: seq<DRow>, diff: seq<DRow>, dis: nat, reason: seq<int>, v: Verdict, rej: seq<Rej>, flags: seq<seq<int>>)

opaque function Stage(pp0: Opt<J>, NS: NumS): St {
  var pp := N(pp0);
  var missing := Missing(pp);
  var emp := StrOr(Get(pp, U("employee_ref")), U("UNSTATED"));
  var per := StrOr(Get(pp, U("period_label")), U("UNSTATED"));
  var cu := Get(pp, U("currency"));
  var up := if NonEmptyStr(cu) then Upper(Trim(cu.v.s)) else Some(U("USD"));
  var cur := if up.Some? then up.v else [];
  var g := ToMinor(Get(pp, U("gross_minor_units")), U("gross_minor_units"), NS);
  var ds := Deds(Arr(Get(pp, U("legally_required_deductions"))), NS);
  var dl := seq(|ds|, i requires 0 <= i < |ds| => ds[i].0);
  var tot := SumDB(dl);
  var raw := g.amt - tot;
  var neg := raw < 0;
  var d := if neg then 0 else raw;
  var fw := Get(pp, U("federal_minimum_wage_minor_units"));
  var fsup := fw.Some? && fw.v != JNull;
  var fm := if fsup then ToMinor(fw, U("federal_minimum_wage_minor_units"), NS) else MU(725, []);
  var dated := if fsup then StrOr(Get(pp, U("federal_minimum_wage_dated")), U("UNSTATED")) else U("2009-07-24");
  var fl := 30 * fm.amt;
  var ov := Obj(Get(pp, U("state_overlay")));
  var sp := Get(ov, U("state_levy_cap_percent"));
  var ovp := if sp.Some? && sp.v.JNum? then Some(sp.v.r) else None;
  var os := Ords(Arr(Get(pp, U("orders"))), NS);
  var ps := seq(|os|, i requires 0 <= i < |os| => os[i].0);
  var cs := Caps(ps, d, fl, ovp, NS);
  var agg := MaxC(cs);
  var al := Alloc(ps, cs, d, agg, NS);
  var first := FirstSh(al);
  var tw := SumWB(al);
  var net := d - tw;
  var nt := Get(pp, U("noticed_amounts"));
  var noticed := nt.Some? && nt.v != JNull && |Arr(nt)| > 0;
  var nr := if noticed then NRows(Arr(nt), al, NS) else [];
  var rows := seq(|nr|, i requires 0 <= i < |nr| => nr[i].0);
  var diff := rows + (if noticed then Unseen(al, seq(|rows|, i requires 0 <= i < |rows| => rows[i].id)) else []);
  var dis := CountDis(diff);
  var reason := if |missing| > 0 then U("Required input ") + (if |missing| == 1 then U("field") else U("fields")) + U(" missing or blank: ") + JoinC(missing) + U(". The stack cannot be certified without the caller-declared evidence the contract requires.")
    else if |ps| == 0 then IND_ORDERS else if d == 0 && !neg && g.amt == 0 then IND_GROSS else IND_NOTICE;
  var v := if |missing| > 0 || |ps| == 0 || (d == 0 && !neg && g.amt == 0) || !noticed then Indeterminate else if dis == 0 then Matches else Diverges;
  var rej := g.rej + RejL(ds) + (if neg then [Rej(U("disposable_earnings"), R_NEG, SNum(raw as real))] else []) + fm.rej + RejL(os) + RejCaps(cs) + RejL(nr);
  var flags := [U("GARNISH_STACK_RECOMPUTED"), if v == Indeterminate then U("GARNISH_STACK_INDETERMINATE") else if v == Matches then U("GARNISH_STACK_MATCHES") else U("GARNISH_STACK_DIVERGES")]
    + (if first.Some? then [U("GARNISH_STACK_SHORTFALL")] else []) + (if v == Diverges then [U("ESCALATION_RAISED")] else []) + (if neg then [U("GARNISH_DISPOSABLE_NEGATIVE")] else [])
    + (if |ps| == 0 then [U("GARNISH_ORDER_STACK_EMPTY")] else []) + (if HasT(al, U("federal_tax_levy")) then [U("GARNISH_TAX_LEVY_NOT_CCPA_CAPPED")] else [])
    + (if HasT(al, U("state_levy")) && (sp.None? || sp == Some(JNull)) then [U("GARNISH_STATE_LEVY_DEFAULTED_TO_CCPA")] else [])
    + (if |rej| > 0 then [U("GARNISH_STACK_INPUTS_REJECTED")] else []) + (if |missing| > 0 then [U("GARNISH_REQUIRED_INPUTS_MISSING")] else []);
  St(missing, emp, per, up, cur, g, ds, dl, tot, raw, neg, d, fsup, fm, dated, fl, ov, sp, ovp, os, ps, cs, agg, al, first, tw, net, noticed, nt, nr, rows, diff, dis, reason, v, rej, flags)
}

opaque function Compute(pp: Opt<J>, NS: NumS): Out {
  var s := Stage(pp, NS);
  Out(s.emp, s.per, s.cur, s.g.amt, Disp(s.g.amt, NS), s.dl, s.tot, Disp(s.tot, NS), s.d, Disp(s.d, NS), s.neg, s.fm.amt, Disp(s.fm.amt, NS), s.fsup, s.dated, s.fl, Disp(s.fl, NS), if s.ov.Some? then s.ov.v else JNull,
    s.al, s.agg, Disp(s.agg, NS), s.first, s.tw, Disp(s.tw, NS), s.net, Disp(s.net, NS), s.noticed, s.diff, s.v, if s.v == Indeterminate then Some(s.reason) else None, s.rej,
    Rationale(s.per, s.emp, s.cur, s.d, s.g.amt, s.tot, s.neg, s.fm.amt, s.fsup, s.dated, s.fl, |s.ps|, s.agg, s.first, s.tw, s.net, s.v, s.reason, |s.diff|, s.dis, |s.rej|, NS), s.flags, s.missing, s.up.Some?)
}

// ---- specification helpers (separate from the model's functions) ----
function SOr(v: Opt<J>, fb: seq<int>): seq<int> { if v.Some? && v.v.JStr? && Trim(v.v.s) != [] then Trim(v.v.s) else fb }
predicate SSafe(v: Opt<J>) { v.Some? && v.v.JNum? && v.v.r.Floor as real == v.v.r && -9007199254740991.0 <= v.v.r <= 9007199254740991.0 }
function SAmt(v: Opt<J>): int { if SSafe(v) then v.v.r.Floor else 0 }
function SRej1(v: Opt<J>, w: seq<int>, NS: NumS): seq<Rej> {
  if SSafe(v) then []
  else if v.None? || v.v == JNull || v.v == JStr([]) then [Rej(w, U("absent"), SNull)]
  else if v.v.JNum? then [Rej(w, U("not a safe integer number of minor units"), SNum(v.v.r))]
  else [Rej(w, U("expected an integer number of minor units, got ") + (if v.v.JStr? then U("string") else if v.v.JBool? then U("boolean") else U("object")), SText(Str(v.v, NS)))]
}
function SDisp(m: int, NS: NumS): seq<int> {
  var a := if m >= 0 then m else -m;
  var w := a / 100;
  (if m >= 0 then [] else U("-")) + (if w > 9007199254740991 then NS(w as real) else Digits(w)) + U(".") + [48 + (a % 100) / 10, 48 + a % 10]
}
function SRow(a: seq<J>, i: int): Opt<J> { if 0 <= i < |a| && a[i].JObj? then Some(a[i]) else Some(JObj([])) }
function SPos(a: int): int { if a < 0 then 0 else a }
function SMin(a: int, b: int): int { if b < a then b else a }
function SRound(x: real): int { (x + 1.0 / 2.0).Floor }
function DIn(q: Opt<J>): seq<J> { Arr(Get(q, U("legally_required_deductions"))) }
function OIn(q: Opt<J>): seq<J> { Arr(Get(q, U("orders"))) }
function NIn(q: Opt<J>): seq<J> { Arr(Get(q, U("noticed_amounts"))) }
function SOvp(q: Opt<J>): Opt<real> { var sp := Get(Obj(Get(q, U("state_overlay"))), U("state_levy_cap_percent")); if sp.Some? && sp.v.JNum? then Some(sp.v.r) else None }
predicate SBlankS(v: Opt<J>) { v.Some? && v.v.JStr? && Trim(v.v.s) == [] }
predicate SAbsent(v: Opt<J>) { v.None? || v.v == JNull || SBlankS(v) }
function SMiss(q: Opt<J>): seq<seq<int>> {
  (if SAbsent(Get(q, U("currency"))) then [U("currency")] else []) + (if SAbsent(Get(q, U("employee_ref"))) then [U("employee_ref")] else [])
  + (if SBlankS(Get(q, U("federal_minimum_wage_dated"))) then [U("federal_minimum_wage_dated")] else []) + (if SBlankS(Get(q, U("federal_minimum_wage_minor_units"))) then [U("federal_minimum_wage_minor_units")] else [])
  + (if SAbsent(Get(q, U("gross_minor_units"))) then [U("gross_minor_units")] else []) + (if SBlankS(Get(q, U("legally_required_deductions"))) then [U("legally_required_deductions")] else [])
  + (if SBlankS(Get(q, U("noticed_amounts"))) then [U("noticed_amounts")] else []) + (if SAbsent(Get(q, U("orders"))) then [U("orders")] else [])
  + (if SAbsent(Get(q, U("period_label"))) then [U("period_label")] else []) + (if SBlankS(Get(q, U("state_overlay"))) then [U("state_overlay")] else [])
}
function SCur(q: Opt<J>): Opt<seq<int>> { var c := Get(q, U("currency")); if c.Some? && c.v.JStr? && Trim(c.v.s) != [] then Upper(Trim(c.v.s)) else Some(U("USD")) }
function SType(r: Opt<J>): Opt<seq<int>> { var t := SOr(Get(r, U("type")), []); if t in TYPES then Some(t) else None }
function STF(b: bool): seq<int> { if b then U("true") else U("false") }
function SPct(ar: bool, se: bool): int { if ar && se then 55 else if ar then 65 else if se then 50 else 60 }
function SCap(o: OrdOut, d: int, fl: int, ov: Opt<real>): int {
  if o.typ == Some(U("child_support")) && o.arrears.Some? && o.second.Some? then SRound(d as real * SPct(o.arrears.v, o.second.v) as real / 100.0)
  else if o.typ == Some(U("federal_tax_levy")) then d
  else if o.typ == Some(U("state_levy")) && ov.Some? then SRound(d as real * ov.v / 100.0)
  else if o.typ == Some(U("hea_awg")) then SMin(SRound(d as real * 3.0 / 20.0), SPos(d - fl))
  else if o.typ.Some? then SMin(SRound(d as real / 4.0), SPos(d - fl))
  else 0
}
function SBasis(o: OrdOut, ov: Opt<real>, NS: NumS): seq<int> {
  if o.typ == Some(U("child_support")) && o.arrears.Some? && o.second.Some? then
    U("CCPA Title III support tier: ") + Digits(SPct(o.arrears.v, o.second.v)) + U("% of disposable earnings (arrears>12wk=") + STF(o.arrears.v) + U(", second_family=") + STF(o.second.v) + U(").")
  else if o.typ == Some(U("federal_tax_levy")) then B_FTL
  else if o.typ == Some(U("state_levy")) && ov.Some? then U("Declared state overlay: ") + NumText(ov.v, NS) + U("% of disposable earnings (caller-supplied state_levy_cap_percent).")
  else if o.typ == Some(U("state_levy")) then B_SLDEF
  else if o.typ == Some(U("hea_awg")) then B_HEA
  else if o.typ.Some? then B_GEN
  else B_UNREC
}
function SWith(os: seq<OrdOut>, i: int, d: int, agg: int): int requires 0 <= i < |os| {
  SPos(SMin(SMin(SMin(SPos(os[i].claimed), SPos(os[i].cap)), d - SumWB(os[..i])), agg - SumWB(os[..i])))
}
function SNRow(a: seq<J>, i: int, os: seq<OrdOut>, NS: NumS): DRow requires 0 <= i < |a| {
  var r := SRow(a, i);
  var id := SOr(Get(r, U("order_id")), U("NOTICED-") + Digits(i + 1));
  var n := SAmt(Get(r, U("amount_minor_units")));
  var m := FindOrd(os, id);
  if m.None? then DRow(id, false, None, None, Some(n), Some(SDisp(n, NS)), None, None, false, DET_NOTIN)
  else DRow(id, true, Some(m.v.withheld), Some(m.v.withDisp), Some(n), Some(SDisp(n, NS)), Some(m.v.withheld - n), Some(SDisp(m.v.withheld - n, NS)), m.v.withheld == n, if m.v.withheld == n then DET_EQ else DET_NE)
}
function SUnseen(os: seq<OrdOut>, seen: seq<seq<int>>, NS: NumS): seq<DRow> decreases |os| {
  if os == [] then [] else (if os[0].id !in seen then [DRow(os[0].id, true, Some(os[0].withheld), Some(SDisp(os[0].withheld, NS)), None, None, None, None, false, DET_NONOTICE)] else []) + SUnseen(os[1..], seen, NS)
}
function SJoin(s: seq<seq<int>>): seq<int> decreases |s| { if |s| <= 1 then (if |s| == 1 then s[0] else []) else s[0] + U(", ") + SJoin(s[1..]) }
predicate SAllAgree(d: seq<DRow>) { forall k :: 0 <= k < |d| ==> d[k].agrees }
function SVerdict(o: Out): Verdict {
  if |o.missing| > 0 || |o.orders| == 0 || (o.gross == 0 && o.totDed == 0) || !o.noticed then Indeterminate else if SAllAgree(o.diff) then Matches else Diverges
}
function SReason(o: Out): seq<int> {
  if |o.missing| > 0 then U("Required input ") + (if |o.missing| > 1 then U("fields") else U("field")) + U(" missing or blank: ") + SJoin(o.missing) + U(". The stack cannot be certified without the caller-declared evidence the contract requires.")
  else if |o.orders| == 0 then IND_ORDERS else if o.gross == 0 && o.totDed == 0 then IND_GROSS else IND_NOTICE
}
function SSumD(d: seq<Ded>): int decreases |d| { if d == [] then 0 else SSumD(d[..|d| - 1]) + d[|d| - 1].amt }
function SDedRej(a: seq<J>, k: nat, NS: NumS): seq<Rej> decreases |a| - k {
  if k >= |a| then [] else SRej1(Get(SRow(a, k), U("amount_minor_units")), U("legally_required_deductions[") + Digits(k) + U("].amount_minor_units"), NS) + SDedRej(a, k + 1, NS)
}
function SOrdRej(a: seq<J>, k: nat, NS: NumS): seq<Rej> decreases |a| - k {
  if k >= |a| then []
  else
    var t := SOr(Get(SRow(a, k), U("type")), []);
    (if t in TYPES then [] else [Rej(U("orders[") + Digits(k) + U("].type"), if t == [] then U("absent") else R_NOTTYPE, if t == [] then SNull else SText(t))])
    + SRej1(Get(SRow(a, k), U("claimed_amount_minor_units")), U("orders[") + Digits(k) + U("].claimed_amount_minor_units"), NS) + SOrdRej(a, k + 1, NS)
}
function SLevyRej(os: seq<OrdOut>, k: nat, ov: Opt<real>): seq<Rej> decreases |os| - k {
  if k >= |os| then [] else (if os[k].typ == Some(U("state_levy")) && ov.None? then [Rej(U("orders[") + Digits(k) + U("] (state_levy)"), R_SLDEF, SNull)] else []) + SLevyRej(os, k + 1, ov)
}
function SNotRej(a: seq<J>, k: nat, NS: NumS): seq<Rej> decreases |a| - k {
  if k >= |a| then [] else SRej1(Get(SRow(a, k), U("amount_minor_units")), U("noticed_amounts[") + Digits(k) + U("].amount_minor_units"), NS) + SNotRej(a, k + 1, NS)
}
function SRejAll(q: Opt<J>, o: Out, NS: NumS): seq<Rej> {
  SRej1(Get(q, U("gross_minor_units")), U("gross_minor_units"), NS) + SDedRej(DIn(q), 0, NS)
  + (if o.floored then [Rej(U("disposable_earnings"), R_NEG, SNum((o.gross - o.totDed) as real))] else [])
  + (if o.override then SRej1(Get(q, U("federal_minimum_wage_minor_units")), U("federal_minimum_wage_minor_units"), NS) else [])
  + SOrdRej(OIn(q), 0, NS) + SLevyRej(o.orders, 0, SOvp(q)) + (if o.noticed then SNotRej(NIn(q), 0, NS) else [])
}
function SS(n: int): seq<int> { if n != 1 then U("s") else [] }
function SRat(o: Out, NS: NumS): seq<seq<int>> {
  var nd := |o.diff|;
  [U("Garnishment stack recomputed for period ") + o.period + U(" on employee reference ") + o.empRef + U(".")]
  + [U("Disposable earnings of ") + SDisp(o.disp, NS) + [32] + o.currency + U(" were derived from gross earnings of ") + SDisp(o.gross, NS) + [32] + o.currency + U(" less ") + SDisp(o.totDed, NS) + [32] + o.currency + U(" of legally-required deductions.")]
  + (if o.floored then [L_NEG] else [])
  + [U("The federal minimum wage figure used was ") + SDisp(o.fmw, NS) + [32] + o.currency + U("/hour (") + (if o.override then U("a caller override dated ") else U("a dated prefill from ")) + o.dated + U("), giving a 30x weekly floor of ") + SDisp(o.floor, NS) + [32] + o.currency + U(".")]
  + [Digits(|o.orders|) + U(" order") + SS(|o.orders|) + U(" were withheld in the priority order supplied, subject to each order's own statutory cap and an aggregate ceiling of ") + SDisp(o.agg, NS) + [32] + o.currency + U(" (the single highest individual cap present in the stack).")]
  + [if o.first.Some? then U("The stack ran out of capacity at order ") + o.first.v + U(", the first order whose claimed amount could not be withheld in full within its cap and the remaining disposable earnings and aggregate ceiling.") else L_ALL]
  + [U("Total withheld across the stack is ") + SDisp(o.totW, NS) + [32] + o.currency + U(", leaving the employee ") + SDisp(o.net, NS) + [32] + o.currency + U(" of disposable earnings for the period.")]
  + [if o.verdict == Indeterminate then U("Verdict is INDETERMINATE: ") + SReason(o)
     else if o.verdict == Matches then U("The independently recomputed withholding agrees with every one of the ") + Digits(nd) + U(" order") + SS(nd) + U(" the notice states a figure for. The left-hand side was computed here from the order stack, not lifted from the notice.")
     else U("The independently recomputed withholding diverges from the notice on ") + Digits(SDisagree(o.diff)) + U(" of ") + Digits(nd) + U(" order") + SS(nd) + U(". Each difference is listed with both figures. A divergence is an arithmetic finding about the order stack and figures supplied here, not a legal determination.")]
  + (if |o.rejected| == 0 then [] else [Digits(|o.rejected|) + U(" supplied value") + (if |o.rejected| != 1 then U("s were") else U(" was")) + U(" not usable and ") + (if |o.rejected| != 1 then U("were") else U("was")) + U(" treated as zero, ignored, or defaulted. Each one is named in rejected_inputs rather than silently dropped.")])
  + [LAST_LINE]
}
function SDisagree(d: seq<DRow>): nat decreases |d| { if d == [] then 0 else (if d[0].agrees then 0 else 1) + SDisagree(d[1..]) }
predicate SHas(o: Out, t: seq<int>) { exists i :: 0 <= i < |o.orders| && o.orders[i].typ == Some(t) }
function SFlags(o: Out, q: Opt<J>): seq<seq<int>> {
  var sp := Get(Obj(Get(q, U("state_overlay"))), U("state_levy_cap_percent"));
  [U("GARNISH_STACK_RECOMPUTED")] + [if o.verdict == Matches then U("GARNISH_STACK_MATCHES") else if o.verdict == Diverges then U("GARNISH_STACK_DIVERGES") else U("GARNISH_STACK_INDETERMINATE")]
  + (if o.first.None? then [] else [U("GARNISH_STACK_SHORTFALL")]) + (if o.verdict != Diverges then [] else [U("ESCALATION_RAISED")]) + (if !o.floored then [] else [U("GARNISH_DISPOSABLE_NEGATIVE")])
  + (if |o.orders| != 0 then [] else [U("GARNISH_ORDER_STACK_EMPTY")]) + (if !SHas(o, U("federal_tax_levy")) then [] else [U("GARNISH_TAX_LEVY_NOT_CCPA_CAPPED")])
  + (if SHas(o, U("state_levy")) && (sp.None? || sp.v == JNull) then [U("GARNISH_STATE_LEVY_DEFAULTED_TO_CCPA")] else [])
  + (if |o.rejected| == 0 then [] else [U("GARNISH_STACK_INPUTS_REJECTED")]) + (if |o.missing| == 0 then [] else [U("GARNISH_REQUIRED_INPUTS_MISSING")])
}
function SIds(d: seq<DRow>): seq<seq<int>> { seq(|d|, k requires 0 <= k < |d| => d[k].id) }
function SRows(a: seq<J>, os: seq<OrdOut>, NS: NumS): seq<DRow> { seq(|a|, i requires 0 <= i < |a| => SNRow(a, i, os, NS)) }
lemma LS1(pp0: Opt<J>, NS: NumS)
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.missing == (Missing(q))
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.emp == (StrOr(Get(q, U("employee_ref")), U("UNSTATED")))
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.per == (StrOr(Get(q, U("period_label")), U("UNSTATED")))
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.up == (if NonEmptyStr(Get(q, U("currency"))) then Upper(Trim(Get(q, U("currency")).v.s)) else Some(U("USD")))
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.cur == (if s.up.Some? then s.up.v else [])
{ reveal Stage(); }
lemma LS2(pp0: Opt<J>, NS: NumS)
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.g == (ToMinor(Get(q, U("gross_minor_units")), U("gross_minor_units"), NS))
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.ds == (Deds(Arr(Get(q, U("legally_required_deductions"))), NS))
  ensures var s := Stage(pp0, NS); |s.dl| == |s.ds| && forall i :: 0 <= i < |s.ds| ==> s.dl[i] == s.ds[i].0
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.tot == (SumDB(s.dl))
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.raw == (s.g.amt - s.tot)
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.neg == (s.raw < 0)
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.d == (if s.neg then 0 else s.raw)
{ reveal Stage(); }
lemma LS3(pp0: Opt<J>, NS: NumS)
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.fsup == (Get(q, U("federal_minimum_wage_minor_units")).Some? && Get(q, U("federal_minimum_wage_minor_units")).v != JNull)
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.fm == (if s.fsup then ToMinor(Get(q, U("federal_minimum_wage_minor_units")), U("federal_minimum_wage_minor_units"), NS) else MU(725, []))
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.dated == (if s.fsup then StrOr(Get(q, U("federal_minimum_wage_dated")), U("UNSTATED")) else U("2009-07-24"))
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.fl == (30 * s.fm.amt)
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.ov == (Obj(Get(q, U("state_overlay"))))
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.sp == (Get(s.ov, U("state_levy_cap_percent")))
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.ovp == (if s.sp.Some? && s.sp.v.JNum? then Some(s.sp.v.r) else None)
{ reveal Stage(); }
lemma LS4(pp0: Opt<J>, NS: NumS)
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.os == (Ords(Arr(Get(q, U("orders"))), NS))
  ensures var s := Stage(pp0, NS); |s.ps| == |s.os| && forall i :: 0 <= i < |s.os| ==> s.ps[i] == s.os[i].0
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.cs == (Caps(s.ps, s.d, s.fl, s.ovp, NS))
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.agg == (MaxC(s.cs))
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.al == (Alloc(s.ps, s.cs, s.d, s.agg, NS))
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.first == (FirstSh(s.al))
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.tw == (SumWB(s.al))
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.net == (s.d - s.tw)
{ reveal Stage(); }
lemma LS5(pp0: Opt<J>, NS: NumS)
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.nt == (Get(q, U("noticed_amounts")))
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.noticed == (s.nt.Some? && s.nt.v != JNull && |Arr(s.nt)| > 0)
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.nr == (if s.noticed then NRows(Arr(s.nt), s.al, NS) else [])
  ensures var s := Stage(pp0, NS); |s.rows| == |s.nr| && forall i :: 0 <= i < |s.nr| ==> s.rows[i] == s.nr[i].0
  ensures var s := Stage(pp0, NS); s.diff == s.rows + (if s.noticed then Unseen(s.al, SIds(s.rows)) else [])
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.dis == (CountDis(s.diff))
{ reveal Stage(); var s := Stage(pp0, NS); assert SIds(s.rows) == seq(|s.rows|, i requires 0 <= i < |s.rows| => s.rows[i].id); }
lemma LS6(pp0: Opt<J>, NS: NumS)
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.reason == (if |s.missing| > 0 then U("Required input ") + (if |s.missing| == 1 then U("field") else U("fields")) + U(" missing or blank: ") + JoinC(s.missing) + U(". The stack cannot be certified without the caller-declared evidence the contract requires.") else if |s.ps| == 0 then IND_ORDERS else if s.d == 0 && !s.neg && s.g.amt == 0 then IND_GROSS else IND_NOTICE)
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.v == (if |s.missing| > 0 || |s.ps| == 0 || (s.d == 0 && !s.neg && s.g.amt == 0) || !s.noticed then Indeterminate else if s.dis == 0 then Matches else Diverges)
{ reveal Stage(); }
lemma LS7(pp0: Opt<J>, NS: NumS)
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.rej == (s.g.rej + RejL(s.ds) + (if s.neg then [Rej(U("disposable_earnings"), R_NEG, SNum(s.raw as real))] else []) + s.fm.rej + RejL(s.os) + RejCaps(s.cs) + RejL(s.nr))
{ reveal Stage(); }
lemma LS8(pp0: Opt<J>, NS: NumS)
  ensures var s := Stage(pp0, NS); var q := N(pp0); s.flags == ([U("GARNISH_STACK_RECOMPUTED"), if s.v == Indeterminate then U("GARNISH_STACK_INDETERMINATE") else if s.v == Matches then U("GARNISH_STACK_MATCHES") else U("GARNISH_STACK_DIVERGES")] + (if s.first.Some? then [U("GARNISH_STACK_SHORTFALL")] else []) + (if s.v == Diverges then [U("ESCALATION_RAISED")] else []) + (if s.neg then [U("GARNISH_DISPOSABLE_NEGATIVE")] else []) + (if |s.ps| == 0 then [U("GARNISH_ORDER_STACK_EMPTY")] else []) + (if HasT(s.al, U("federal_tax_levy")) then [U("GARNISH_TAX_LEVY_NOT_CCPA_CAPPED")] else []) + (if HasT(s.al, U("state_levy")) && (s.sp.None? || s.sp == Some(JNull)) then [U("GARNISH_STATE_LEVY_DEFAULTED_TO_CCPA")] else []) + (if |s.rej| > 0 then [U("GARNISH_STACK_INPUTS_REJECTED")] else []) + (if |s.missing| > 0 then [U("GARNISH_REQUIRED_INPUTS_MISSING")] else []))
{ reveal Stage(); }

// ---- lemmas ----
lemma LDisp(m: int, NS: NumS) ensures Disp(m, NS) == SDisp(m, NS) {
  var a := if m < 0 then -m else m;
  var r := a % 100;
  if r >= 10 { assert Digits(r) == Digits(r / 10) + [48 + r % 10]; assert Digits(r / 10) == [48 + r / 10]; }
}
lemma LMinor(v: Opt<J>, w: seq<int>, NS: NumS) ensures ToMinor(v, w, NS).amt == SAmt(v) && ToMinor(v, w, NS).rej == SRej1(v, w, NS) { }
lemma LSumD(d: seq<Ded>) ensures SumDB(d) == SSumD(d) decreases |d| { if |d| > 0 { LSumD(d[..|d| - 1]); } }
lemma LJoin(s: seq<seq<int>>) ensures JoinC(s) == SJoin(s) decreases |s| { if |s| > 1 { LJoin(s[1..]); } }
lemma LCount(d: seq<DRow>) ensures CountDis(d) == SDisagree(d) && (CountDis(d) == 0 <==> SAllAgree(d)) decreases |d| {
  if |d| > 0 { LCount(d[1..]); if SAllAgree(d[1..]) && d[0].agrees { forall k | 0 <= k < |d| ensures d[k].agrees { if k > 0 { assert d[k] == d[1..][k - 1]; } } } }
}
lemma LMax(cs: seq<Cap>) ensures 0 <= MaxC(cs) && (forall k :: 0 <= k < |cs| ==> cs[k].cap <= MaxC(cs)) && (MaxC(cs) == 0 || exists k :: 0 <= k < |cs| && cs[k].cap == MaxC(cs)) decreases |cs| {
  if |cs| > 0 {
    var p := cs[..|cs| - 1];
    LMax(p);
    forall k | 0 <= k < |cs| - 1 ensures cs[k].cap <= MaxC(cs) { assert cs[k] == p[k]; }
    if MaxC(cs) != 0 && MaxC(cs) != cs[|cs| - 1].cap { var k :| 0 <= k < |p| && p[k].cap == MaxC(p); assert cs[k] == p[k]; }
  }
}
lemma LFirstNone(os: seq<OrdOut>) ensures FirstSh(os).None? <==> forall i :: 0 <= i < |os| ==> os[i].short <= 0 decreases |os| {
  if |os| > 0 { LFirstNone(os[1..]); assert forall i :: 0 <= i < |os[1..]| ==> os[1..][i] == os[i + 1]; }
}
lemma LFirstSome(os: seq<OrdOut>, i: int) requires 0 <= i < |os| && os[i].short > 0 && forall j :: 0 <= j < i ==> os[j].short <= 0 ensures FirstSh(os) == Some(os[i].id) decreases i {
  if i > 0 { assert os[0].short <= 0; assert forall j :: 0 <= j < i - 1 ==> os[1..][j] == os[j + 1]; LFirstSome(os[1..], i - 1); }
}
lemma LOrdRow(r: J, k: nat, c: Cap, w: int, NS: NumS)
  ensures var p := OrdOne(r, k, NS).0; var a := MkOut(p, c, w, NS); var x := Obj(Some(r)); a.id == SOr(Get(x, U("order_id")), U("ORDER-") + Digits(k + 1)) && a.lab == SOr(Get(x, U("label")), a.id) && a.typ == SType(x) && a.claimed == SAmt(Get(x, U("claimed_amount_minor_units")))
{ reveal MkOut(); LMinor(Get(Obj(Some(r)), U("claimed_amount_minor_units")), Idx("orders[", k, "].claimed_amount_minor_units"), NS); }
lemma LCapRow(p: OP, k: nat, d: int, fl: int, ov: Opt<real>, w: int, NS: NumS)
  ensures var a := MkOut(p, CapOf(p, k, d, fl, ov, NS), w, NS); a.cap == SCap(a, d, fl, ov) && a.basis == SBasis(a, ov, NS) && a.ccpa == (a.typ != Some(U("federal_tax_levy")))
{ reveal MkOut(); }
lemma LHasT(os: seq<OrdOut>, t: seq<int>) ensures HasT(os, t) <==> exists i :: 0 <= i < |os| && os[i].typ == Some(t) decreases |os| {
  if |os| > 0 {
    LHasT(os[1..], t);
    if exists i :: 0 <= i < |os| && os[i].typ == Some(t) { var i :| 0 <= i < |os| && os[i].typ == Some(t); if i > 0 { assert os[1..][i - 1] == os[i]; } }
    if HasT(os[1..], t) { var i :| 0 <= i < |os[1..]| && os[1..][i].typ == Some(t); assert os[i + 1] == os[1..][i]; }
  }
}
lemma LSumCons(x: OrdOut, t: seq<OrdOut>, k: int) requires 1 <= k <= |t| + 1 ensures SumWB(([x] + t)[..k]) == x.withheld + SumWB(t[..k - 1]) {
  assert ([x] + t)[..k] == [x] + t[..k - 1]; assert ([x] + t[..k - 1])[1..] == t[..k - 1];
}
lemma LMkW(p: OP, c: Cap, w: int, NS: NumS) ensures MkOut(p, c, w, NS).withheld == w { reveal MkOut(); }
lemma LAlloc(ps: seq<OP>, cs: seq<Cap>, rd: int, ra: int, NS: NumS) requires |ps| == |cs|
  ensures var al := Alloc(ps, cs, rd, ra, NS); |al| == |ps| && forall k :: 0 <= k < |ps| ==> al[k] == MkOut(ps[k], cs[k], Pos(Min(Min(Min(Pos(ps[k].claimed), Pos(cs[k].cap)), rd - SumWB(al[..k])), ra - SumWB(al[..k]))), NS)
  decreases |ps|
{
  reveal Alloc();
  if |ps| > 0 {
    var w := Pos(Min(Min(Min(Pos(ps[0].claimed), Pos(cs[0].cap)), rd), ra));
    var x := MkOut(ps[0], cs[0], w, NS);
    var t := Alloc(ps[1..], cs[1..], rd - w, ra - w, NS);
    LMkW(ps[0], cs[0], w, NS);
    LAlloc(ps[1..], cs[1..], rd - w, ra - w, NS);
    var al := Alloc(ps, cs, rd, ra, NS);
    assert al == [x] + t;
    assert al[..0] == [];
    forall k | 1 <= k < |ps| ensures al[k] == MkOut(ps[k], cs[k], Pos(Min(Min(Min(Pos(ps[k].claimed), Pos(cs[k].cap)), rd - SumWB(al[..k])), ra - SumWB(al[..k]))), NS) {
      assert al[k] == t[k - 1] && ps[k] == ps[1..][k - 1] && cs[k] == cs[1..][k - 1];
      LSumCons(x, t, k);
      assert rd - SumWB(al[..k]) == (rd - w) - SumWB(t[..k - 1]) && ra - SumWB(al[..k]) == (ra - w) - SumWB(t[..k - 1]);
    }
  }
}
lemma LAllocAt(ps: seq<OP>, cs: seq<Cap>, rd: int, ra: int, NS: NumS, al: seq<OrdOut>) requires |ps| == |cs| && al == Alloc(ps, cs, rd, ra, NS)
  ensures |al| == |ps| && forall k :: 0 <= k < |ps| ==> al[k] == MkOut(ps[k], cs[k], Pos(Min(Min(Min(Pos(ps[k].claimed), Pos(cs[k].cap)), rd - SumWB(al[..k])), ra - SumWB(al[..k]))), NS)
{ LAlloc(ps, cs, rd, ra, NS); }
lemma LUnseen(os: seq<OrdOut>, seen: seq<seq<int>>, NS: NumS) requires forall k :: 0 <= k < |os| ==> os[k].withDisp == SDisp(os[k].withheld, NS)
  ensures Unseen(os, seen) == SUnseen(os, seen, NS) decreases |os|
{
  if |os| > 0 { assert forall k :: 0 <= k < |os[1..]| ==> os[1..][k] == os[k + 1]; LUnseen(os[1..], seen, NS); }
}
lemma LRejD(a: seq<J>, k: nat, NS: NumS) requires k <= |a| ensures RejL(Deds(a, NS)[k..]) == SDedRej(a, k, NS) decreases |a| - k {
  if k < |a| { LRejD(a, k + 1, NS); assert Deds(a, NS)[k..][1..] == Deds(a, NS)[k + 1..]; LMinor(Get(SRow(a, k), U("amount_minor_units")), U("legally_required_deductions[") + Digits(k) + U("].amount_minor_units"), NS); }
}
lemma LRejO(a: seq<J>, k: nat, NS: NumS) requires k <= |a| ensures RejL(Ords(a, NS)[k..]) == SOrdRej(a, k, NS) decreases |a| - k {
  if k < |a| { LRejO(a, k + 1, NS); assert Ords(a, NS)[k..][1..] == Ords(a, NS)[k + 1..]; LMinor(Get(SRow(a, k), U("claimed_amount_minor_units")), U("orders[") + Digits(k) + U("].claimed_amount_minor_units"), NS); }
}
lemma LRejN(a: seq<J>, os: seq<OrdOut>, k: nat, NS: NumS) requires k <= |a| ensures RejL(NRows(a, os, NS)[k..]) == SNotRej(a, k, NS) decreases |a| - k {
  if k < |a| { LRejN(a, os, k + 1, NS); assert NRows(a, os, NS)[k..][1..] == NRows(a, os, NS)[k + 1..]; LMinor(Get(SRow(a, k), U("amount_minor_units")), U("noticed_amounts[") + Digits(k) + U("].amount_minor_units"), NS); }
}
lemma LRejC(ps: seq<OP>, os: seq<OrdOut>, d: int, fl: int, ov: Opt<real>, k: nat, NS: NumS) requires k <= |ps| == |os| && forall i :: 0 <= i < |ps| ==> os[i].typ == ps[i].typ
  ensures RejCaps(Caps(ps, d, fl, ov, NS)[k..]) == SLevyRej(os, k, ov) decreases |ps| - k
{
  if k < |ps| { LRejC(ps, os, d, fl, ov, k + 1, NS); assert Caps(ps, d, fl, ov, NS)[k..][1..] == Caps(ps, d, fl, ov, NS)[k + 1..]; }
}

// What every order row holds, for the lemmas below.
lemma LOrdA(pp: Opt<J>, NS: NumS) ensures var s := Stage(pp, NS); var o := Compute(pp, NS); o.orders == s.al && o.disp == s.d && o.floor == s.fl && o.agg == s.agg && o.diff == s.diff && o.noticed == s.noticed { reveal Compute(); }
lemma LOrdB1(pp: Opt<J>, NS: NumS) ensures var s := Stage(pp, NS); |s.al| == |s.ps| == |s.cs| == |OIn(N(pp))| && s.ovp == SOvp(N(pp))
{ LS3(pp, NS); LS4(pp, NS); var s := Stage(pp, NS); LAlloc(s.ps, s.cs, s.d, s.agg, NS); }
lemma LOrdB2(pp: Opt<J>, NS: NumS) ensures var s := Stage(pp, NS); |s.al| == |s.ps| == |s.cs| == |OIn(N(pp))| && forall k :: 0 <= k < |s.ps| ==> s.ps[k] == OrdOne(OIn(N(pp))[k], k, NS).0 && s.cs[k] == CapOf(s.ps[k], k, s.d, s.fl, s.ovp, NS)
{ LS4(pp, NS); LOrdB1(pp, NS); }
lemma LOrdB3(pp: Opt<J>, NS: NumS) ensures var s := Stage(pp, NS); |s.al| == |s.ps| == |s.cs| && forall k :: 0 <= k < |s.ps| ==> s.al[k] == MkOut(s.ps[k], s.cs[k], Pos(Min(Min(Min(Pos(s.ps[k].claimed), Pos(s.cs[k].cap)), s.d - SumWB(s.al[..k])), s.agg - SumWB(s.al[..k]))), NS)
{ LS4(pp, NS); LOrdB1(pp, NS); var s := Stage(pp, NS); LAllocAt(s.ps, s.cs, s.d, s.agg, NS, s.al); }
lemma LOrders(pp: Opt<J>, NS: NumS)
  ensures var s := Stage(pp, NS); var o := Compute(pp, NS); o.orders == s.al && |s.al| == |s.ps| == |s.cs| == |OIn(N(pp))| && o.disp == s.d && o.floor == s.fl && o.agg == s.agg && s.ovp == SOvp(N(pp))
  ensures var s := Stage(pp, NS); forall k :: 0 <= k < |s.ps| ==> s.al[k] == MkOut(s.ps[k], s.cs[k], Pos(Min(Min(Min(Pos(s.ps[k].claimed), Pos(s.cs[k].cap)), s.d - SumWB(s.al[..k])), s.agg - SumWB(s.al[..k]))), NS)
  ensures var s := Stage(pp, NS); forall k :: 0 <= k < |s.ps| ==> s.ps[k] == OrdOne(OIn(N(pp))[k], k, NS).0 && s.cs[k] == CapOf(s.ps[k], k, s.d, s.fl, s.ovp, NS)
  ensures var s := Stage(pp, NS); forall k :: 0 <= k < |s.al| ==> s.al[k].typ == s.ps[k].typ && s.al[k].withDisp == SDisp(s.al[k].withheld, NS)
{
  reveal MkOut();
  LOrdA(pp, NS); LOrdB1(pp, NS); LOrdB2(pp, NS); LOrdB3(pp, NS);
  var s := Stage(pp, NS);
  forall k | 0 <= k < |s.al| ensures s.al[k].withDisp == SDisp(s.al[k].withheld, NS) { LDisp(s.al[k].withheld, NS); }
}

lemma LRat(per: seq<int>, emp: seq<int>, cur: seq<int>, d: int, g: int, tot: int, neg: bool, fmw: int, ovr: bool, dated: seq<int>, fl: int,
  n: nat, agg: int, first: Opt<seq<int>>, tw: int, net: int, v: Verdict, reason: seq<int>, nd: nat, dis: nat, nrej: nat, NS: NumS, o: Out)
  requires o.period == per && o.empRef == emp && o.currency == cur && o.disp == d && o.gross == g && o.totDed == tot && o.floored == neg && o.fmw == fmw && o.override == ovr && o.dated == dated && o.floor == fl
  requires |o.orders| == n && o.agg == agg && o.first == first && o.totW == tw && o.net == net && o.verdict == v && (v == Indeterminate ==> reason == SReason(o)) && |o.diff| == nd && SDisagree(o.diff) == dis && |o.rejected| == nrej
  ensures Rationale(per, emp, cur, d, g, tot, neg, fmw, ovr, dated, fl, n, agg, first, tw, net, v, reason, nd, dis, nrej, NS) == SRat(o, NS)
{ LDisp(g, NS); LDisp(tot, NS); LDisp(d, NS); LDisp(fmw, NS); LDisp(fl, NS); LDisp(agg, NS); LDisp(tw, NS); LDisp(net, NS); }
lemma G1(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); o.missing == SMiss(N(pp))
  ensures var o := Compute(pp, NS); o.empRef == SOr(Get(N(pp), U("employee_ref")), U("UNSTATED")) && o.period == SOr(Get(N(pp), U("period_label")), U("UNSTATED"))
  ensures var o := Compute(pp, NS); o.fits == SCur(N(pp)).Some? && (o.fits ==> o.currency == SCur(N(pp)).v)
{
  reveal Compute(); LS1(pp, NS);
  reveal Compute(); LS1(pp, NS);
  reveal Compute(); LS1(pp, NS);
}
lemma G2(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); o.gross == SAmt(Get(N(pp), U("gross_minor_units")))
  ensures var o := Compute(pp, NS); var a := DIn(N(pp)); |o.deds| == |a| && forall i :: 0 <= i < |o.deds| ==> o.deds[i].lab == SOr(Get(SRow(a, i), U("label")), U("DEDUCTION-") + Digits(i + 1)) && o.deds[i].amt == SAmt(Get(SRow(a, i), U("amount_minor_units"))) && o.deds[i].disp == SDisp(o.deds[i].amt, NS)
  ensures var o := Compute(pp, NS); o.totDed == SSumD(o.deds) && o.floored == (o.gross < o.totDed) && o.disp == SPos(o.gross - o.totDed)
{
  reveal Compute(); LS2(pp, NS); LMinor(Get(N(pp), U("gross_minor_units")), U("gross_minor_units"), NS);
  reveal Compute(); LS2(pp, NS);
  var a5 := DIn(N(pp));
  forall i | 0 <= i < |a5| ensures DedOne(a5[i], i, NS).0.amt == SAmt(Get(SRow(a5, i), U("amount_minor_units"))) && DedOne(a5[i], i, NS).0.disp == SDisp(DedOne(a5[i], i, NS).0.amt, NS) {
    LMinor(Get(SRow(a5, i), U("amount_minor_units")), Idx("legally_required_deductions[", i, "].amount_minor_units"), NS); LDisp(DedOne(a5[i], i, NS).0.amt, NS);
  }
  reveal Compute(); LS2(pp, NS); LSumD(Stage(pp, NS).dl);
}
lemma G3(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); var f := Get(N(pp), U("federal_minimum_wage_minor_units")); o.override == (f.Some? && f.v != JNull) && o.fmw == (if o.override then SAmt(f) else 725) && o.floor == 30 * o.fmw && o.dated == (if o.override then SOr(Get(N(pp), U("federal_minimum_wage_dated")), U("UNSTATED")) else U("2009-07-24"))
  ensures var o := Compute(pp, NS); var x := Get(N(pp), U("state_overlay")); o.overlay == (if x.Some? && x.v.JObj? then x.v else JObj([]))
  ensures var o := Compute(pp, NS); o.grossDisp == SDisp(o.gross, NS) && o.totDedDisp == SDisp(o.totDed, NS) && o.dispDisp == SDisp(o.disp, NS) && o.fmwDisp == SDisp(o.fmw, NS) && o.floorDisp == SDisp(o.floor, NS) && o.aggDisp == SDisp(o.agg, NS) && o.totWDisp == SDisp(o.totW, NS) && o.netDisp == SDisp(o.net, NS)
{
  reveal Compute(); LS3(pp, NS); LMinor(Get(N(pp), U("federal_minimum_wage_minor_units")), U("federal_minimum_wage_minor_units"), NS);
  reveal Compute(); LS3(pp, NS);
  reveal Compute();  var o9 := Compute(pp, NS);
  LDisp(o9.gross, NS); LDisp(o9.totDed, NS); LDisp(o9.disp, NS); LDisp(o9.fmw, NS); LDisp(o9.floor, NS); LDisp(o9.agg, NS); LDisp(o9.totW, NS); LDisp(o9.net, NS);
}
lemma G4(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); var a := OIn(N(pp)); |o.orders| == |a| && forall i :: 0 <= i < |o.orders| ==> o.orders[i].id == SOr(Get(SRow(a, i), U("order_id")), U("ORDER-") + Digits(i + 1)) && o.orders[i].lab == SOr(Get(SRow(a, i), U("label")), o.orders[i].id) && o.orders[i].typ == SType(SRow(a, i)) && o.orders[i].claimed == SAmt(Get(SRow(a, i), U("claimed_amount_minor_units")))
  ensures var o := Compute(pp, NS); var a := OIn(N(pp)); forall i :: 0 <= i < |o.orders| ==> o.orders[i].arrears == (if o.orders[i].typ == Some(U("child_support")) then Some(Get(SRow(a, i), U("arrears_over_12wk")) == Some(JBool(true))) else None) && o.orders[i].second == (if o.orders[i].typ == Some(U("child_support")) then Some(Get(SRow(a, i), U("second_family")) == Some(JBool(true))) else None)
{
  reveal MkOut();
  LOrders(pp, NS); var a10 := OIn(N(pp)); var s10 := Stage(pp, NS);
  forall i | 0 <= i < |a10| ensures var x10 := SRow(a10, i); s10.al[i].id == SOr(Get(x10, U("order_id")), U("ORDER-") + Digits(i + 1)) && s10.al[i].lab == SOr(Get(x10, U("label")), s10.al[i].id) && s10.al[i].typ == SType(x10) && s10.al[i].claimed == SAmt(Get(x10, U("claimed_amount_minor_units"))) {
    assert SRow(a10, i) == Obj(Some(a10[i])); LOrdRow(a10[i], i, s10.cs[i], Pos(Min(Min(Min(Pos(s10.ps[i].claimed), Pos(s10.cs[i].cap)), s10.d - SumWB(s10.al[..i])), s10.agg - SumWB(s10.al[..i]))), NS);
  }
  LOrders(pp, NS);
}
lemma G5(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); forall i :: 0 <= i < |o.orders| ==> o.orders[i].cap == SCap(o.orders[i], o.disp, o.floor, SOvp(N(pp)))
  ensures var o := Compute(pp, NS); forall i :: 0 <= i < |o.orders| ==> o.orders[i].basis == SBasis(o.orders[i], SOvp(N(pp)), NS) && o.orders[i].ccpa == (o.orders[i].typ != Some(U("federal_tax_levy")))
  ensures var o := Compute(pp, NS); 0 <= o.agg && (forall i :: 0 <= i < |o.orders| ==> o.orders[i].cap <= o.agg) && (o.agg == 0 || exists i :: 0 <= i < |o.orders| && o.orders[i].cap == o.agg)
{
  reveal MkOut();
  LOrders(pp, NS); var s12 := Stage(pp, NS);
  forall i | 0 <= i < |s12.al| ensures s12.al[i].cap == SCap(s12.al[i], s12.d, s12.fl, s12.ovp) { LCapRow(s12.ps[i], i, s12.d, s12.fl, s12.ovp, Pos(Min(Min(Min(Pos(s12.ps[i].claimed), Pos(s12.cs[i].cap)), s12.d - SumWB(s12.al[..i])), s12.agg - SumWB(s12.al[..i]))), NS); }
  LOrders(pp, NS); var s13 := Stage(pp, NS);
  forall i | 0 <= i < |s13.al| ensures s13.al[i].basis == SBasis(s13.al[i], s13.ovp, NS) && s13.al[i].ccpa == (s13.al[i].typ != Some(U("federal_tax_levy"))) { LCapRow(s13.ps[i], i, s13.d, s13.fl, s13.ovp, Pos(Min(Min(Min(Pos(s13.ps[i].claimed), Pos(s13.cs[i].cap)), s13.d - SumWB(s13.al[..i])), s13.agg - SumWB(s13.al[..i]))), NS); }
  LOrders(pp, NS); LS4(pp, NS); var s14 := Stage(pp, NS); LMax(s14.cs);
  if s14.agg != 0 { var k :| 0 <= k < |s14.cs| && s14.cs[k].cap == s14.agg; assert s14.al[k].cap == s14.cs[k].cap; }
}
lemma G6(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); forall i :: 0 <= i < |o.orders| ==> o.orders[i].withheld == SWith(o.orders, i, o.disp, o.agg)
  ensures var o := Compute(pp, NS); forall i :: 0 <= i < |o.orders| ==> o.orders[i].short == SPos(SPos(o.orders[i].claimed) - o.orders[i].withheld) && o.orders[i].full == (SPos(o.orders[i].claimed) <= o.orders[i].withheld) && o.orders[i].claimedDisp == SDisp(o.orders[i].claimed, NS) && o.orders[i].capDisp == SDisp(o.orders[i].cap, NS) && o.orders[i].withDisp == SDisp(o.orders[i].withheld, NS) && o.orders[i].shortDisp == SDisp(o.orders[i].short, NS)
{
  reveal MkOut();
  LOrders(pp, NS);
  LOrders(pp, NS); var o16 := Compute(pp, NS);
  forall i | 0 <= i < |o16.orders| ensures o16.orders[i].claimedDisp == SDisp(o16.orders[i].claimed, NS) && o16.orders[i].capDisp == SDisp(o16.orders[i].cap, NS) && o16.orders[i].shortDisp == SDisp(o16.orders[i].short, NS) {
    LDisp(o16.orders[i].claimed, NS); LDisp(o16.orders[i].cap, NS); LDisp(o16.orders[i].short, NS);
  }
}
lemma G7(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); (o.first.None? <==> forall i :: 0 <= i < |o.orders| ==> o.orders[i].short <= 0) && (forall i :: 0 <= i < |o.orders| && o.orders[i].short > 0 && (forall j :: 0 <= j < i ==> o.orders[j].short <= 0) ==> o.first == Some(o.orders[i].id))
  ensures var o := Compute(pp, NS); o.totW == SumWB(o.orders) && o.net == o.disp - o.totW
{
  LOrders(pp, NS); reveal Compute(); LS4(pp, NS); var s17 := Stage(pp, NS); LFirstNone(s17.al);
  forall i | 0 <= i < |s17.al| && s17.al[i].short > 0 && (forall j :: 0 <= j < i ==> s17.al[j].short <= 0) ensures s17.first == Some(s17.al[i].id) { LFirstSome(s17.al, i); }
  reveal Compute(); LS4(pp, NS);
}
lemma LOutF(pp: Opt<J>, NS: NumS) ensures var s := Stage(pp, NS); var o := Compute(pp, NS); o.flags == s.flags && o.verdict == s.v && o.first == s.first && o.floored == s.neg && o.orders == s.al && o.rejected == s.rej && o.missing == s.missing && o.diff == s.diff && o.noticed == s.noticed { reveal Compute(); }
lemma G8(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); var nt := Get(N(pp), U("noticed_amounts")); o.noticed == (nt.Some? && nt.v != JNull && |NIn(N(pp))| > 0)
  ensures var o := Compute(pp, NS); var a := NIn(N(pp)); o.diff == (if o.noticed then SRows(a, o.orders, NS) + SUnseen(o.orders, SIds(SRows(a, o.orders, NS)), NS) else [])
{
  LOutF(pp, NS); LS5(pp, NS);
  var s21 := Stage(pp, NS); var a21 := NIn(N(pp));
  if s21.noticed {
    LOrders(pp, NS);
    forall i | 0 <= i < |a21| ensures s21.rows[i] == SNRow(a21, i, s21.al, NS) {
      assert s21.rows[i] == NRow(a21[i], i, s21.al, NS).0;
      var n21 := Get(SRow(a21, i), U("amount_minor_units"));
      LMinor(n21, Idx("noticed_amounts[", i, "].amount_minor_units"), NS); LDisp(SAmt(n21), NS);
      var m21 := FindOrd(s21.al, SOr(Get(SRow(a21, i), U("order_id")), U("NOTICED-") + Digits(i + 1)));
      if m21.Some? { LDisp(m21.v.withheld - SAmt(n21), NS); }
    }
    assert s21.rows == SRows(a21, s21.al, NS);
    LUnseen(s21.al, SIds(s21.rows), NS);
  }
}
lemma G9(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); o.verdict == SVerdict(o)
  ensures var o := Compute(pp, NS); o.reason == (if o.verdict == Indeterminate then Some(SReason(o)) else None)
{
  reveal Compute(); LOrdB1(pp, NS); LS1(pp, NS); LS2(pp, NS); LS4(pp, NS); LS5(pp, NS); LS6(pp, NS); LCount(Stage(pp, NS).diff);
  reveal Compute(); LS1(pp, NS); LS2(pp, NS); LS4(pp, NS); LS6(pp, NS); LJoin(Stage(pp, NS).missing);
}
lemma G10(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); o.rejected == SRejAll(N(pp), o, NS)
{
  LOrders(pp, NS); reveal Compute(); LS2(pp, NS); LS3(pp, NS); LS4(pp, NS); LS5(pp, NS); LS7(pp, NS);
  var s25 := Stage(pp, NS); var q25 := N(pp);
  LMinor(Get(q25, U("gross_minor_units")), U("gross_minor_units"), NS);
  LMinor(Get(q25, U("federal_minimum_wage_minor_units")), U("federal_minimum_wage_minor_units"), NS);
  LRejD(DIn(q25), 0, NS); LRejO(OIn(q25), 0, NS); LRejC(s25.ps, s25.al, s25.d, s25.fl, s25.ovp, 0, NS);
  if s25.noticed { LRejN(NIn(q25), s25.al, 0, NS); }
  assert Deds(DIn(q25), NS)[0..] == Deds(DIn(q25), NS); assert Ords(OIn(q25), NS)[0..] == Ords(OIn(q25), NS); assert s25.cs[0..] == s25.cs; assert NRows(NIn(q25), s25.al, NS)[0..] == NRows(NIn(q25), s25.al, NS);
}
lemma G11(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); o.rationale == SRat(o, NS)
{
  reveal Compute(); LS5(pp, NS); LOrdB1(pp, NS); var o26 := Compute(pp, NS); var s26 := Stage(pp, NS);
  LCount(s26.diff); G9(pp, NS);
  LRat(s26.per, s26.emp, s26.cur, s26.d, s26.g.amt, s26.tot, s26.neg, s26.fm.amt, s26.fsup, s26.dated, s26.fl, |s26.ps|, s26.agg, s26.first, s26.tw, s26.net, s26.v, s26.reason, |s26.diff|, s26.dis, |s26.rej|, NS, o26);
}
lemma G12(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); o.flags == SFlags(o, N(pp))
{
  LOutF(pp, NS); LS3(pp, NS); LS8(pp, NS); LOrdB1(pp, NS); var s := Stage(pp, NS); var o := Compute(pp, NS);
  LHasT(s.al, U("federal_tax_levy")); LHasT(s.al, U("state_levy"));
  var sp := Get(Obj(Get(N(pp), U("state_overlay"))), U("state_levy_cap_percent"));
  assert sp == s.sp;
  var v1 := if s.v == Indeterminate then U("GARNISH_STACK_INDETERMINATE") else if s.v == Matches then U("GARNISH_STACK_MATCHES") else U("GARNISH_STACK_DIVERGES");
  assert v1 == (if o.verdict == Matches then U("GARNISH_STACK_MATCHES") else if o.verdict == Diverges then U("GARNISH_STACK_DIVERGES") else U("GARNISH_STACK_INDETERMINATE"));
  assert [U("GARNISH_STACK_RECOMPUTED"), v1] == [U("GARNISH_STACK_RECOMPUTED")] + [v1];
  assert (s.first.Some? ==> o.first.Some?) && (s.first.None? ==> o.first.None?);
  assert (sp.None? || sp.v == JNull) == (s.sp.None? || s.sp == Some(JNull));
}
method TwinCompute(pp: Opt<J>, NS: NumS) returns (o: Out)
  ensures o.missing == SMiss(N(pp))
  ensures o.empRef == SOr(Get(N(pp), U("employee_ref")), U("UNSTATED")) && o.period == SOr(Get(N(pp), U("period_label")), U("UNSTATED"))
  ensures o.fits == SCur(N(pp)).Some? && (o.fits ==> o.currency == SCur(N(pp)).v)
  ensures o.gross == SAmt(Get(N(pp), U("gross_minor_units")))
  ensures var a := DIn(N(pp)); |o.deds| == |a| && forall i :: 0 <= i < |o.deds| ==> o.deds[i].lab == SOr(Get(SRow(a, i), U("label")), U("DEDUCTION-") + Digits(i + 1)) && o.deds[i].amt == SAmt(Get(SRow(a, i), U("amount_minor_units"))) && o.deds[i].disp == SDisp(o.deds[i].amt, NS)
  ensures o.totDed == SSumD(o.deds) && o.floored == (o.gross < o.totDed) && o.disp == SPos(o.gross - o.totDed)
  ensures var f := Get(N(pp), U("federal_minimum_wage_minor_units")); o.override == (f.Some? && f.v != JNull) && o.fmw == (if o.override then SAmt(f) else 725) && o.floor == 30 * o.fmw && o.dated == (if o.override then SOr(Get(N(pp), U("federal_minimum_wage_dated")), U("UNSTATED")) else U("2009-07-24"))
  ensures var x := Get(N(pp), U("state_overlay")); o.overlay == (if x.Some? && x.v.JObj? then x.v else JObj([]))
  ensures o.grossDisp == SDisp(o.gross, NS) && o.totDedDisp == SDisp(o.totDed, NS) && o.dispDisp == SDisp(o.disp, NS) && o.fmwDisp == SDisp(o.fmw, NS) && o.floorDisp == SDisp(o.floor, NS) && o.aggDisp == SDisp(o.agg, NS) && o.totWDisp == SDisp(o.totW, NS) && o.netDisp == SDisp(o.net, NS)
  ensures var a := OIn(N(pp)); |o.orders| == |a| && forall i :: 0 <= i < |o.orders| ==> o.orders[i].id == SOr(Get(SRow(a, i), U("order_id")), U("ORDER-") + Digits(i + 1)) && o.orders[i].lab == SOr(Get(SRow(a, i), U("label")), o.orders[i].id) && o.orders[i].typ == SType(SRow(a, i)) && o.orders[i].claimed == SAmt(Get(SRow(a, i), U("claimed_amount_minor_units")))
  ensures var a := OIn(N(pp)); forall i :: 0 <= i < |o.orders| ==> o.orders[i].arrears == (if o.orders[i].typ == Some(U("child_support")) then Some(Get(SRow(a, i), U("arrears_over_12wk")) == Some(JBool(true))) else None) && o.orders[i].second == (if o.orders[i].typ == Some(U("child_support")) then Some(Get(SRow(a, i), U("second_family")) == Some(JBool(true))) else None)
  ensures forall i :: 0 <= i < |o.orders| ==> o.orders[i].cap == SCap(o.orders[i], o.disp, o.floor, SOvp(N(pp)))
  ensures forall i :: 0 <= i < |o.orders| ==> o.orders[i].basis == SBasis(o.orders[i], SOvp(N(pp)), NS) && o.orders[i].ccpa == (o.orders[i].typ != Some(U("federal_tax_levy")))
  ensures 0 <= o.agg && (forall i :: 0 <= i < |o.orders| ==> o.orders[i].cap <= o.agg) && (o.agg == 0 || exists i :: 0 <= i < |o.orders| && o.orders[i].cap == o.agg)
  ensures forall i :: 0 <= i < |o.orders| ==> o.orders[i].withheld == SWith(o.orders, i, o.disp, o.agg)
  ensures forall i :: 0 <= i < |o.orders| ==> o.orders[i].short == SPos(SPos(o.orders[i].claimed) - o.orders[i].withheld) && o.orders[i].full == (SPos(o.orders[i].claimed) <= o.orders[i].withheld) && o.orders[i].claimedDisp == SDisp(o.orders[i].claimed, NS) && o.orders[i].capDisp == SDisp(o.orders[i].cap, NS) && o.orders[i].withDisp == SDisp(o.orders[i].withheld, NS) && o.orders[i].shortDisp == SDisp(o.orders[i].short, NS)
  ensures (o.first.None? <==> forall i :: 0 <= i < |o.orders| ==> o.orders[i].short <= 0) && (forall i :: 0 <= i < |o.orders| && o.orders[i].short > 0 && (forall j :: 0 <= j < i ==> o.orders[j].short <= 0) ==> o.first == Some(o.orders[i].id))
  ensures o.totW == SumWB(o.orders) && o.net == o.disp - o.totW
  ensures var nt := Get(N(pp), U("noticed_amounts")); o.noticed == (nt.Some? && nt.v != JNull && |NIn(N(pp))| > 0)
  ensures var a := NIn(N(pp)); o.diff == (if o.noticed then SRows(a, o.orders, NS) + SUnseen(o.orders, SIds(SRows(a, o.orders, NS)), NS) else [])
  ensures o.verdict == SVerdict(o)
  ensures o.reason == (if o.verdict == Indeterminate then Some(SReason(o)) else None)
  ensures o.rejected == SRejAll(N(pp), o, NS)
  ensures o.rationale == SRat(o, NS)
  ensures o.flags == SFlags(o, N(pp))
{
  o := Compute(pp, NS);
  G1(pp, NS); G2(pp, NS); G3(pp, NS); G4(pp, NS); G5(pp, NS); G6(pp, NS); G7(pp, NS); G8(pp, NS); G9(pp, NS); G10(pp, NS); G11(pp, NS); G12(pp, NS);
}

method TwinComputeFull(pp: Opt<J>, NS: NumS) returns (o: Out) { o := TwinCompute(pp, NS); }

method AssertSpec(pp: Opt<J>, NS: NumS)
{
  hide *;
  var o := TwinCompute(pp, NS);
  assert (o.missing == SMiss(N(pp)));
  assert (o.empRef == SOr(Get(N(pp), U("employee_ref")), U("UNSTATED")) && o.period == SOr(Get(N(pp), U("period_label")), U("UNSTATED")));
  assert (o.fits == SCur(N(pp)).Some? && (o.fits ==> o.currency == SCur(N(pp)).v));
  assert (o.gross == SAmt(Get(N(pp), U("gross_minor_units"))));
  assert (var a := DIn(N(pp)); |o.deds| == |a| && forall i :: 0 <= i < |o.deds| ==> o.deds[i].lab == SOr(Get(SRow(a, i), U("label")), U("DEDUCTION-") + Digits(i + 1)) && o.deds[i].amt == SAmt(Get(SRow(a, i), U("amount_minor_units"))) && o.deds[i].disp == SDisp(o.deds[i].amt, NS));
  assert (o.totDed == SSumD(o.deds) && o.floored == (o.gross < o.totDed) && o.disp == SPos(o.gross - o.totDed));
  assert (var f := Get(N(pp), U("federal_minimum_wage_minor_units")); o.override == (f.Some? && f.v != JNull) && o.fmw == (if o.override then SAmt(f) else 725) && o.floor == 30 * o.fmw && o.dated == (if o.override then SOr(Get(N(pp), U("federal_minimum_wage_dated")), U("UNSTATED")) else U("2009-07-24")));
  assert (var x := Get(N(pp), U("state_overlay")); o.overlay == (if x.Some? && x.v.JObj? then x.v else JObj([])));
  assert (o.grossDisp == SDisp(o.gross, NS) && o.totDedDisp == SDisp(o.totDed, NS) && o.dispDisp == SDisp(o.disp, NS) && o.fmwDisp == SDisp(o.fmw, NS) && o.floorDisp == SDisp(o.floor, NS) && o.aggDisp == SDisp(o.agg, NS) && o.totWDisp == SDisp(o.totW, NS) && o.netDisp == SDisp(o.net, NS));
  assert (var a := OIn(N(pp)); |o.orders| == |a| && forall i :: 0 <= i < |o.orders| ==> o.orders[i].id == SOr(Get(SRow(a, i), U("order_id")), U("ORDER-") + Digits(i + 1)) && o.orders[i].lab == SOr(Get(SRow(a, i), U("label")), o.orders[i].id) && o.orders[i].typ == SType(SRow(a, i)) && o.orders[i].claimed == SAmt(Get(SRow(a, i), U("claimed_amount_minor_units"))));
  assert (var a := OIn(N(pp)); forall i :: 0 <= i < |o.orders| ==> o.orders[i].arrears == (if o.orders[i].typ == Some(U("child_support")) then Some(Get(SRow(a, i), U("arrears_over_12wk")) == Some(JBool(true))) else None) && o.orders[i].second == (if o.orders[i].typ == Some(U("child_support")) then Some(Get(SRow(a, i), U("second_family")) == Some(JBool(true))) else None));
  assert (forall i :: 0 <= i < |o.orders| ==> o.orders[i].cap == SCap(o.orders[i], o.disp, o.floor, SOvp(N(pp))));
  assert (forall i :: 0 <= i < |o.orders| ==> o.orders[i].basis == SBasis(o.orders[i], SOvp(N(pp)), NS) && o.orders[i].ccpa == (o.orders[i].typ != Some(U("federal_tax_levy"))));
  assert (0 <= o.agg && (forall i :: 0 <= i < |o.orders| ==> o.orders[i].cap <= o.agg) && (o.agg == 0 || exists i :: 0 <= i < |o.orders| && o.orders[i].cap == o.agg));
  assert (forall i :: 0 <= i < |o.orders| ==> o.orders[i].withheld == SWith(o.orders, i, o.disp, o.agg));
  assert (forall i :: 0 <= i < |o.orders| ==> o.orders[i].short == SPos(SPos(o.orders[i].claimed) - o.orders[i].withheld) && o.orders[i].full == (SPos(o.orders[i].claimed) <= o.orders[i].withheld) && o.orders[i].claimedDisp == SDisp(o.orders[i].claimed, NS) && o.orders[i].capDisp == SDisp(o.orders[i].cap, NS) && o.orders[i].withDisp == SDisp(o.orders[i].withheld, NS) && o.orders[i].shortDisp == SDisp(o.orders[i].short, NS));
  assert ((o.first.None? <==> forall i :: 0 <= i < |o.orders| ==> o.orders[i].short <= 0) && (forall i :: 0 <= i < |o.orders| && o.orders[i].short > 0 && (forall j :: 0 <= j < i ==> o.orders[j].short <= 0) ==> o.first == Some(o.orders[i].id)));
  assert (o.totW == SumWB(o.orders) && o.net == o.disp - o.totW);
  assert (var nt := Get(N(pp), U("noticed_amounts")); o.noticed == (nt.Some? && nt.v != JNull && |NIn(N(pp))| > 0));
  assert (var a := NIn(N(pp)); o.diff == (if o.noticed then SRows(a, o.orders, NS) + SUnseen(o.orders, SIds(SRows(a, o.orders, NS)), NS) else []));
  assert (o.verdict == SVerdict(o));
  assert (o.reason == (if o.verdict == Indeterminate then Some(SReason(o)) else None));
  assert (o.rejected == SRejAll(N(pp), o, NS));
  assert (o.rationale == SRat(o, NS));
  assert (o.flags == SFlags(o, N(pp)));
}

lemma WitnessDisp(NS: NumS) ensures SDisp(-5, NS) == U("-0.05") && SDisp(1234, NS) == U("12.34") && SDisp(0, NS) == U("0.00") { assert Digits(12) == Digits(1) + [50]; }
lemma WitnessRound() ensures SRound(1.5) == 2 && SRound(0.5) == 1 && SRound(2.4) == 2 && SRound(-0.5) == 0 && SPct(true, false) == 65 && SPct(false, true) == 50 { }
