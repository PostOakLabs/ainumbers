// Model of compute() for art-573-section16b-short-swing-profit-recompute: output_payload and compliance_flags.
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
type NumS = real -> seq<int>
// String(v) of a number: safe whole numbers are written here; any other number by NS, JavaScript's own number-to-text, taken as given
function NumText(r: real, NS: NumS): seq<int> { if IsInt(r) && -MAXSAFE <= r <= MAXSAFE then IntText(r.Floor) else NS(r) }
function Str(x: J, NS: NumS): seq<int> decreases x, 1 {
  match x
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(r) => NumText(r, NS)
  case JStr(s) => s
  case JObj(_) => U("[object Object]")
  case JArr(a) => Join(a, NS)
}
function Join(a: seq<J>, NS: NumS): seq<int> decreases a, 0 {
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
function Disp(m: int, NS: NumS): seq<int> { var a := if m < 0 then -m else m; (if m < 0 then [45] else []) + (if a / 100 <= 9007199254740991 then Digits(a / 100) else NS((a / 100) as real)) + [46] + Pad2(a % 100) }

datatype Sup = SNull | SNum(r: real) | SText(t: seq<int>)
datatype Rej = Rej(where: seq<int>, reason: seq<int>, supplied: Sup)
function TypeOf(v: Opt<J>): seq<int> { match v case None => U("undefined") case Some(JStr(_)) => U("string") case Some(JBool(_)) => U("boolean") case Some(JNum(_)) => U("number") case _ => U("object") }
function Shown(v: Opt<J>, NS: NumS): seq<int> { if v.None? then U("undefined") else Str(v.v, NS) }
// toMinorUnits: the amount used, and the rejection if any
datatype MU = MU(amt: int, rej: seq<Rej>)
function ToMinor(v: Opt<J>, where: seq<int>, NS: NumS): MU {
  if Safe(v) then MU(v.v.r.Floor, [])
  else if v.None? || v.v == JNull || v.v == JStr([]) then MU(0, [Rej(where, U("absent"), SNull)])
  else match v.v
    case JNum(r) => MU(0, [Rej(where, U("not a safe integer number of minor units"), SNum(r))])
    case _ => MU(0, [Rej(where, U("expected an integer number of minor units, got ") + TypeOf(v), SText(Str(v.v, NS)))])
}
// toShares
function ToShares(v: Opt<J>, where: seq<int>, NS: NumS): MU {
  if Safe(v) && v.v.r >= 0.0 then MU(v.v.r.Floor, [])
  else if v.Some? && v.v.JNum? then MU(0, [Rej(where, U("not a non-negative safe integer share count"), SNum(v.v.r))])
  else MU(0, [Rej(where, U("expected a non-negative integer share count, got ") + TypeOf(v), SText(Shown(v, NS)))])
}

function Min(a: int, b: int): int { if a < b then a else b }
function Abs(a: int): int { if a < 0 then -a else a }
function StrOr(v: Opt<J>, fb: seq<int>): seq<int> { if NonEmptyStr(v) then Trim(v.v.s) else fb }
function Obj(v: Opt<J>): Opt<J> { if v.Some? && v.v.JObj? then v else Some(JObj([])) }
function Arr(v: Opt<J>): seq<J> { if v.Some? && v.v.JArr? then v.v.a else [] }
predicate Filled(v: Opt<J>) { v.Some? && v.v != JNull && !(v.v.JStr? && |Trim(v.v.s)| == 0) }
function Idx(pre: string, i: nat, post: string): seq<int> { U(pre) + Digits(i) + U(post) }
// pp || {}
function N(pp: Opt<J>): Opt<J> { if pp.None? || pp.v == JNull || pp.v == JBool(false) || pp.v == JNum(0.0) || pp.v == JStr([]) then Some(JObj([])) else pp }
function JoinC(s: seq<seq<int>>): seq<int> decreases |s| { if |s| == 0 then [] else if |s| == 1 then s[0] else s[0] + U(", ") + JoinC(s[1..]) }

// ---- dates: /^\d{4}-\d{2}-\d{2}$/ on the trimmed text, then Date.parse(text + 'T00:00:00Z') / 86400000 ----
predicate Iso(t: seq<int>) { |t| == 10 && IsDig(t[0]) && IsDig(t[1]) && IsDig(t[2]) && IsDig(t[3]) && t[4] == 45 && IsDig(t[5]) && IsDig(t[6]) && t[7] == 45 && IsDig(t[8]) && IsDig(t[9]) }
function D2(a: int, b: int): int { (a - 48) * 10 + (b - 48) }
// days from 1970-01-01 to y-m-d (proleptic Gregorian); Date.parse takes day 1 to 31 in any month and runs on into the next
function Civil(y: int, m: int, d: int): int { var y2 := if m <= 2 then y - 1 else y; 365 * y2 + y2 / 4 - y2 / 100 + y2 / 400 + (153 * ((m + 9) % 12) + 2) / 5 + d - 1 - 719468 }
datatype DT = DT(ok: Opt<(seq<int>, int)>, rej: seq<Rej>)
function DateOf(v: Opt<J>, where: seq<int>, NS: NumS): DT {
  if !(v.Some? && v.v.JStr? && Iso(Trim(v.v.s))) then DT(None, [Rej(where, U("expected an ISO date string YYYY-MM-DD"), if v.None? || v.v == JNull then SNull else SText(Str(v.v, NS)))])
  else
    var t := Trim(v.v.s);
    var m := D2(t[5], t[6]); var d := D2(t[8], t[9]);
    if 1 <= m <= 12 && 1 <= d <= 31 then DT(Some((t, Civil(D2(t[0], t[1]) * 100 + D2(t[2], t[3]), m, d))), [])
    else DT(None, [Rej(where, U("unparseable ISO date"), SText(v.v.s))])
}

const BUY: seq<int> := U("buy")
const SELL: seq<int> := U("sell")
const THRESH: int := 183
const EXPONENT: int := 2
datatype Row = Row(id: seq<int>, typ: Opt<seq<int>>, date: Opt<seq<int>>, days: Opt<int>, price: int, pdisp: seq<int>, shares: int, flags: seq<seq<int>>)
datatype Ex = Ex(row: Row, reason: seq<int>)
datatype Cls = Usable | Exempt | Unusable(why: seq<int>)
datatype TX = TX(row: Row, rej: seq<Rej>, pv: bool, cls: Cls)
function Flags(a: seq<J>): seq<seq<int>> decreases |a| { if |a| == 0 then [] else (if a[0].JStr? && |Trim(a[0].s)| > 0 then [Trim(a[0].s)] else []) + Flags(a[1..]) }
function TxOne(t0: J, i: nat, NS: NumS): TX {
  var t := Obj(Some(t0));
  var id := StrOr(Get(t, U("txn_id")), U("TXN-") + Digits(i + 1));
  var ts := StrOr(Get(t, U("type")), []);
  var typ: Opt<seq<int>> := if ts == BUY || ts == SELL then Some(ts) else None;
  var trj := if typ.Some? then [] else [Rej(Idx("transactions[", i, "].type"), if ts == [] then U("absent") else U("not one of buy, sell"), if ts == [] then SNull else SText(ts))];
  var dt := DateOf(Get(t, U("date")), Idx("transactions[", i, "].date"), NS);
  var mu := ToMinor(Get(t, U("price_minor_units")), Idx("transactions[", i, "].price_minor_units"), NS);
  var pv := Safe(Get(t, U("price_minor_units")));
  var sh := ToShares(Get(t, U("shares")), Idx("transactions[", i, "].shares"), NS);
  var fl := Flags(Arr(Get(t, U("exemption_flags"))));
  var row := Row(id, typ, if dt.ok.Some? then Some(dt.ok.v.0) else None, if dt.ok.Some? then Some(dt.ok.v.1) else None, mu.amt, Disp(mu.amt, NS), sh.amt, fl);
  var cls := if typ.None? then Unusable(U("unusable: unrecognised type")) else if dt.ok.None? then Unusable(U("unusable: unparseable date"))
    else if !pv then Unusable(U("unusable: invalid price")) else if sh.amt == 0 then Unusable(U("unusable: zero shares")) else if |fl| > 0 then Exempt else Usable;
  TX(row, trj + dt.rej + mu.rej + sh.rej, pv, cls)
}
function Txs(a: seq<J>, NS: NumS): seq<TX> { seq(|a|, k requires 0 <= k < |a| => TxOne(a[k], k, NS)) }
function Excl(xs: seq<TX>): seq<Ex> decreases |xs| {
  if |xs| == 0 then [] else (match xs[0].cls case Usable => [] case Exempt => [Ex(xs[0].row, U("declared exemption: ") + JoinC(xs[0].row.flags))] case Unusable(w) => [Ex(xs[0].row, w)]) + Excl(xs[1..])
}
function Use(xs: seq<TX>): seq<Row> decreases |xs| { if |xs| == 0 then [] else (if xs[0].cls == Usable then [xs[0].row] else []) + Use(xs[1..]) }
function RejTx(xs: seq<TX>): seq<Rej> decreases |xs| { if |xs| == 0 then [] else xs[0].rej + RejTx(xs[1..]) }
function BadP(xs: seq<TX>): nat decreases |xs| { if |xs| == 0 then 0 else (if xs[0].pv then 0 else 1) + BadP(xs[1..]) }
function OfType(rs: seq<Row>, t: seq<int>): seq<Row> decreases |rs| { if |rs| == 0 then [] else (if rs[0].typ == Some(t) then [rs[0]] else []) + OfType(rs[1..], t) }

// stable sorts: purchases by price up then date, sales by price down then date
function Dy(r: Row): int { if r.days.Some? then r.days.v else 0 }
predicate LtB(x: Row, y: Row) { x.price < y.price || (x.price == y.price && Dy(x) < Dy(y)) }
predicate LtS(x: Row, y: Row) { x.price > y.price || (x.price == y.price && Dy(x) < Dy(y)) }
function InsB(x: Row, s: seq<Row>): seq<Row> decreases |s| { if |s| == 0 then [x] else if LtB(x, s[0]) then [x] + s else [s[0]] + InsB(x, s[1..]) }
function InsS(x: Row, s: seq<Row>): seq<Row> decreases |s| { if |s| == 0 then [x] else if LtS(x, s[0]) then [x] + s else [s[0]] + InsS(x, s[1..]) }
function SortB(xs: seq<Row>, acc: seq<Row>): seq<Row> decreases |xs| { if |xs| == 0 then acc else SortB(xs[1..], InsB(xs[0], acc)) }
function SortS(xs: seq<Row>, acc: seq<Row>): seq<Row> decreases |xs| { if |xs| == 0 then acc else SortS(xs[1..], InsS(xs[0], acc)) }

datatype Pair = Pair(pid: seq<int>, pdate: Opt<seq<int>>, pprice: int, pdisp: seq<int>, sid: seq<int>, sdate: Opt<seq<int>>, sprice: int, sdisp: seq<int>,
  m: int, profit: int, profDisp: seq<int>, gap: int, basis: seq<int>)
function MkPair(p: Row, s: Row, m: int, NS: NumS): Pair {
  var g := Abs(Dy(s) - Dy(p));
  Pair(p.id, p.date, p.price, Disp(p.price, NS), s.id, s.date, s.price, Disp(s.price, NS), m, (s.price - p.price) * m, Disp((s.price - p.price) * m, NS), g,
    Digits(g) + U(" day(s) apart, matched against a 183-day approximation of the statutory less-than-six-months window (day-count approximation, not calendar-month arithmetic; see not_proven)."))
}
type Tri = (Row, Row, int)
datatype MR = MR(t: seq<Tri>, pr: seq<int>, r: int)
// one sale against every purchase in order: stop when the sale is used up, skip used purchases, losses and out-of-window pairs
function MatchOne(s: Row, P: seq<Row>, pr: seq<int>, j: nat, r: int): MR requires |pr| == |P| ensures |MatchOne(s, P, pr, j, r).pr| == |P| decreases |P| - j {
  if j >= |P| || r <= 0 then MR([], pr, r)
  else if pr[j] <= 0 || s.price <= P[j].price || Abs(Dy(s) - Dy(P[j])) >= THRESH then MatchOne(s, P, pr, j + 1, r)
  else
    var m := Min(r, pr[j]);
    var t := MatchOne(s, P, pr[j := pr[j] - m], j + 1, r - m);
    MR([(P[j], s, m)] + t.t, t.pr, t.r)
}
datatype MA = MA(t: seq<Tri>, pr: seq<int>, rs: seq<int>)
function MatchAll(S: seq<Row>, P: seq<Row>, pr: seq<int>): MA requires |pr| == |P| decreases |S| {
  if |S| == 0 then MA([], pr, [])
  else
    var a := MatchOne(S[0], P, pr, 0, S[0].shares);
    var b := MatchAll(S[1..], P, a.pr);
    MA(a.t + b.t, b.pr, [a.r] + b.rs)
}
function MapP(t: seq<Tri>, NS: NumS): seq<Pair> { seq(|t|, k requires 0 <= k < |t| => MkPair(t[k].0, t[k].1, t[k].2, NS)) }
function Sum(s: seq<int>): int decreases |s| { if |s| == 0 then 0 else s[0] + Sum(s[1..]) }
function SumPr(s: seq<Pair>): int decreases |s| { if |s| == 0 then 0 else s[0].profit + SumPr(s[1..]) }
function Shares(rs: seq<Row>): seq<int> { seq(|rs|, k requires 0 <= k < |rs| => rs[k].shares) }

const BAS_DOM: seq<int> := U("Domestic insider: officer/director or 10%-owner status makes this insider both a Section 16(a) filer and subject to Section 16(b) short-swing profit-recovery liability.")
const BAS_NONE: seq<int> := U("No officer/director or 10%-owner status was declared; this insider is not a Section 16(a) filer or Section 16(b)-liable insider on the facts declared.")
const BAS_FPI_OD: seq<int> := U("Foreign private issuer officer/director: HFIAA (signed 2025-12-18) makes this insider a Section 16(a) reporting filer for the first time, but expressly does NOT extend Section 16(b) short-swing profit-recovery liability to this population -- the matched-pair figure above is informational only for this insider.")
const BAS_FPI_TEN: seq<int> := U("Foreign private issuer 10%-owner who is not an officer or director: Rule 3a12-3(b) exemption from Section 16 (both (a) and (b)) is undisturbed by HFIAA, which reaches only FPI officers and directors.")
const BAS_FPI_NONE: seq<int> := U("No officer/director or 10%-owner status was declared for this foreign private issuer insider; not a Section 16 filer on the facts declared.")
const IND_NOUSE: seq<int> := U("No usable, non-exempt transactions were supplied, so no matchable pairs could be computed.")
const IND_NOCLAIM: seq<int> := U("No demand-letter claimed profit was supplied, so the recomputed matched-pair total has nothing to compare against.")
const L_NOPAIR: seq<int> := U("No profitable, in-window pairing was found.")
const L_LAST: seq<int> := U("This is not legal advice. The six-month window applied here is a day-count approximation of the statutory calendar-month boundary, and no exemption was independently determined -- both are named in not_proven. No computed figure resolves a matchability or exemption dispute.")
const L_METHOD: seq<int> := U(" sale(s) were eligible for matching. Matching applied the lowest-in/highest-out construction: the lowest-priced eligible purchase was paired against the highest-priced eligible sale, repeatedly, within a 183-day approximation of the statutory less-than-six-months window, and a pairing that would produce a loss was skipped rather than netted.")
const L_DIV_TAIL: seq<int> := U(". This is an arithmetic finding about the transactions supplied here, not a determination of matchability or exemption, which is counsel's.")
const COMPARISON_BASIS: seq<int> := U("The recomputed matched-pair total is derived here from the declared transaction list using the lowest-in/highest-out construction; it is not read from the demand letter. A comparison is only meaningful because the two sides have independent provenance.")
const FENCE: seq<int> := U("This is not legal advice. It does not compute a Rule 144 volume-limitation check (a named follow-on tool). Matching uses the lowest-in/highest-out construction over caller-declared transactions and a day-count approximation of the six-month window; a declared exemption excludes a transaction from matching without this kernel independently determining whether that exemption applies. No computed figure resolves a matchability or exemption dispute, which is counsel's.")
const NOTE: seq<int> := U("Deterministic Section 16(b) matchable-pair short-swing profit recompute over a caller-declared transaction list. Single-run and stateless: it holds no records, runs on no schedule, and retains nothing.")
const CITES: seq<(seq<int>, seq<int>, seq<int>)> := [
  (U("section_16b"), U("Securities Exchange Act of 1934 Sec. 16(b), 15 U.S.C. Sec. 78p(b)"), U("Strict-liability disgorgement of any profit realized by a Section 16 insider from any purchase and sale, or sale and purchase, of the issuer's equity security within a period of less than six months.")),
  (U("smolowe_maximal_recovery"), U("Smolowe v. Delvag Reinsurance Co., 136 F.2d 231 (2d Cir. 1943); Gratz v. Claughton, 187 F.2d 46 (2d Cir. 1951)"), U("The \"lowest price in, highest price out\" matching construction, maximizing recovery to the corporation rather than measuring the insider's actual realized gain; losses on other pairings are never netted against a profitable pairing. Re-verify against primary case text before relying on it (research finding, not fact).")),
  (U("rule_16b3"), U("17 CFR 240.16b-3"), U("Exempts certain transactions between an issuer and its officers/directors under an approved plan (e.g. grants, tax-withholding transactions) from Section 16(b) matching. This kernel excludes a transaction from matching only when the caller declares an exemption_flags entry for it; it makes no independent exemption determination.")),
  (U("section_16a_general"), U("Securities Exchange Act of 1934 Sec. 16(a), 15 U.S.C. Sec. 78p(a)"), U("Reporting obligation for officers, directors, and beneficial owners of more than 10% of a registered equity security.")),
  (U("rule_3a12_3"), U("17 CFR 240.3a12-3(b)"), U("Historically exempted a foreign private issuer and its officers, directors, and 10%-owners from Section 16 (both (a) and (b)) entirely.")),
  (U("hfiaa"), U("Holding Foreign Insiders Accountable Act, FY2026 NDAA, signed 2025-12-18"), U("Makes officers and directors of a foreign private issuer Section 16(a) reporting filers for the first time. Expressly does NOT extend Section 16(b) short-swing profit-recovery liability to that population, and does not disturb the Rule 3a12-3(b) exemption for a 10%-owner who is not also an officer or director. Re-verify against primary text before relying on it (research finding, not fact)."))]
const NOT_PROVEN: seq<(seq<int>, seq<int>)> := [
  (U("Not legal advice"), U("This kernel recomputes a matchable-pair short-swing profit figure from caller-declared transaction facts. It is not a substitute for counsel, and no computed figure resolves a matchability or exemption dispute.")),
  (U("Six-month window is a day-count approximation"), U("The statutory \"less than six months\" boundary is approximated here as strictly less than 183 days apart rather than true calendar-month arithmetic. A pair straddling the 182/183-day boundary needs independent calendar-month verification.")),
  (U("Algorithm re-verification"), U("The lowest-in/highest-out maximal-recovery construction is the widely cited Smolowe/Gratz heuristic, but this kernel's citation of it was not re-derived from primary case text at build time (research finding, not fact per the build row).")),
  (U("Exemption determinations are caller-declared"), U("A transaction is excluded from matching only because the caller declared an exemption_flags entry for it (e.g. Rule 16b-3). This kernel makes no independent determination that any exemption in fact applies.")),
  (U("Rule 144 volume limitation"), U("Whether a sale complies with Rule 144 volume limitations is out of scope; it is a named follow-on tool, not computed here.")),
  (U("Input accuracy"), U("Every transaction's date, price, and share count, and the insider_status flags, are caller-supplied and asserted, not independently verified against EDGAR Form 4/5 filings."))]

datatype Verdict = Matches | Diverges | Indeterminate
datatype Out = Out(insider: seq<int>, issuer: seq<int>, currency: seq<int>, fits: bool, txCount: nat, usable: nat, excluded: seq<Ex>, nBuy: nat, nSell: nat,
  pairs: seq<Pair>, unP: int, unS: int, total: int, totalDisp: seq<int>, od: bool, ten: bool, fpi: bool, is16a: bool, is16b: bool, basis: seq<int>,
  supplied: bool, claimed: Opt<int>, claimedDisp: Opt<seq<int>>, diff: Opt<int>, diffDisp: Opt<seq<int>>, verdict: Verdict, reason: Opt<seq<int>>,
  failClosed: bool, missing: seq<seq<int>>, rejected: seq<Rej>, rationale: seq<seq<int>>, flags: seq<seq<int>>)

function Missing(pp: Opt<J>): seq<seq<int>> {
  (if Filled(Get(pp, U("currency"))) then [] else [U("currency")]) + (if Filled(Get(pp, U("demand_letter_claimed_profit_minor_units"))) then [] else [U("demand_letter_claimed_profit_minor_units")])
  + (if Filled(Get(pp, U("insider_ref"))) then [] else [U("insider_ref")]) + (if Filled(Get(pp, U("insider_status"))) then [] else [U("insider_status")])
  + (if Filled(Get(pp, U("issuer_ref"))) then [] else [U("issuer_ref")]) + (if Filled(Get(pp, U("transactions"))) then [] else [U("transactions")])
}
function Plural(n: int, one: string, many: string): seq<int> { if n == 1 then U(one) else U(many) }

datatype St = St(q: Opt<J>, ins: seq<int>, iss: seq<int>, up: Opt<seq<int>>, cur: seq<int>, a: seq<J>, xs: seq<TX>, use: seq<Row>, P: seq<Row>, S: seq<Row>, ma: MA, pairs: seq<Pair>,
  total: int, od: bool, ten: bool, fpi: bool, a16: bool, b16: bool, basis: seq<int>, sup: bool, cl: MU, diff: int, v0: Verdict, r0: seq<int>,
  missing: seq<seq<int>>, fc: bool, nbad: nat, pr: bool, v: Verdict, reason: seq<int>, rej: seq<Rej>)

opaque function Stage(pp0: Opt<J>, NS: NumS): St {
  var q := N(pp0);
  var ins := StrOr(Get(q, U("insider_ref")), U("UNSTATED"));
  var iss := StrOr(Get(q, U("issuer_ref")), U("UNSTATED"));
  var cu := Get(q, U("currency"));
  var up := if NonEmptyStr(cu) then Upper(Trim(cu.v.s)) else Some(U("USD"));
  var cur := if up.Some? then up.v else [];
  var a := Arr(Get(q, U("transactions")));
  var xs := Txs(a, NS);
  var use := Use(xs);
  var P := SortB(OfType(use, BUY), []);
  var S := SortS(OfType(use, SELL), []);
  var ma := MatchAll(S, P, Shares(P));
  var pairs := MapP(ma.t, NS);
  var total := SumPr(pairs);
  var st := Obj(Get(q, U("insider_status")));
  var od := Get(st, U("officer_or_director")) == Some(JBool(true));
  var ten := Get(st, U("ten_pct_owner")) == Some(JBool(true));
  var fpi := Get(st, U("foreign_private_issuer")) == Some(JBool(true));
  var a16 := if !fpi then od || ten else od;
  var b16 := !fpi && (od || ten);
  var basis := if !fpi then (if a16 then BAS_DOM else BAS_NONE) else if od then BAS_FPI_OD else if ten then BAS_FPI_TEN else BAS_FPI_NONE;
  var cv := Get(q, U("demand_letter_claimed_profit_minor_units"));
  var sup := cv.Some? && cv.v != JNull && cv.v != JStr([]);
  var cl := if sup then ToMinor(cv, U("demand_letter_claimed_profit_minor_units"), NS) else MU(0, []);
  var diff := total - cl.amt;
  var v0 := if |use| == 0 || !sup then Indeterminate else if diff == 0 then Matches else Diverges;
  var r0 := if |use| == 0 then IND_NOUSE else IND_NOCLAIM;
  var missing := Missing(q);
  var fc := |missing| > 0 && v0 != Indeterminate;
  var nbad := BadP(xs);
  var pr := nbad > 0 && !fc && v0 != Indeterminate;
  var v := if fc || pr then Indeterminate else v0;
  var reason := if fc then U("Required input field(s) missing, null, empty or whitespace-only: ") + JoinC(missing) + U(". The recompute cannot state agreement or divergence on incomplete evidence.")
    else if pr then Digits(nbad) + U(" transaction price(s) were not an integer number of minor units (for example a sub-cent price) and were excluded from matching. The recompute rests on an incomplete transaction list and cannot state agreement or divergence.")
    else r0;
  var rej := RejTx(xs) + cl.rej;
  St(q, ins, iss, up, cur, a, xs, use, P, S, ma, pairs, total, od, ten, fpi, a16, b16, basis, sup, cl, diff, v0, r0, missing, fc, nbad, pr, v, reason, rej)
}

function Rationale(s: St, NS: NumS): seq<seq<int>> {
  var np := |s.pairs|; var nr := |s.rej|; var uP := Sum(s.ma.pr); var uS := Sum(s.ma.rs);
  [U("Section 16(b) matchable-pair recompute for insider reference ") + s.ins + U(" on issuer reference ") + s.iss + U(".")]
  + [Digits(|s.use|) + U(" of ") + Digits(|s.a|) + U(" declared transaction(s) were usable and non-exempt; ") + Digits(|Excl(s.xs)|) + U(" were excluded (unusable input or a declared exemption).")]
  + [Digits(|s.P|) + U(" purchase(s) and ") + Digits(|s.S|) + L_METHOD]
  + [if np == 0 then L_NOPAIR else Digits(np) + U(" matched pair(s) were found, for a total recomputed profit of ") + Disp(s.total, NS) + [32] + s.cur + U(".")]
  + (if uP > 0 || uS > 0 then [NumText(uP as real, NS) + U(" purchased share(s) and ") + NumText(uS as real, NS) + U(" sold share(s) remained unmatched (no eligible profitable in-window counterparty).")] else [])
  + [s.basis]
  + [if s.v == Indeterminate then U("Verdict is INDETERMINATE: ") + s.reason
     else if s.v == Matches then U("The independently recomputed matched-pair total agrees with the demand letter's claimed profit of ") + Disp(s.cl.amt, NS) + [32] + s.cur + U(".")
     else U("The independently recomputed matched-pair total of ") + Disp(s.total, NS) + [32] + s.cur + U(" diverges from the demand letter's claimed profit of ") + Disp(s.cl.amt, NS) + [32] + s.cur + U(" by ") + Disp(s.diff, NS) + [32] + s.cur + L_DIV_TAIL]
  + (if nr > 0 then [Digits(nr) + U(" supplied value") + Plural(nr, " was", "s were") + U(" not usable and ") + Plural(nr, "was", "were") + U(" treated as zero, ignored, or excluded. Each one is named in rejected_inputs rather than silently dropped.")] else [])
  + (if s.fc then [U("Verdict forced to INDETERMINATE because required input field(s) ") + JoinC(s.missing) + U(" were deleted, null, empty or whitespace-only; no agreement or divergence is stated on incomplete evidence.")] else [])
  + [L_LAST]
}
predicate AnyFlags(e: seq<Ex>) decreases |e| { |e| > 0 && (|e[0].row.flags| > 0 || AnyFlags(e[1..])) }
function FlagsOut(s: St): seq<seq<int>> {
  [U("SEC16B_MATCHED_PAIRS_COMPUTED"), if s.v == Indeterminate then U("SEC16B_INDETERMINATE") else if s.v == Matches then U("SEC16B_MATCHES") else U("SEC16B_DIVERGES")]
  + (if s.v == Diverges then [U("ESCALATION_RAISED")] else []) + (if |s.pairs| == 0 && |s.use| > 0 then [U("SEC16B_NO_MATCHABLE_PAIR")] else [])
  + (if AnyFlags(Excl(s.xs)) then [U("SEC16B_EXEMPT_TRANSACTIONS_EXCLUDED")] else []) + (if s.fpi && s.od then [U("SEC16B_HFIAA_16A_ONLY_NOT_16B_LIABLE")] else [])
  + (if |s.rej| > 0 then [U("SEC16B_INPUTS_REJECTED")] else []) + (if s.fc then [U("SEC16B_MISSING_REQUIRED_FIELDS")] else [])
}

opaque function Compute(pp: Opt<J>, NS: NumS): Out {
  var s := Stage(pp, NS);
  Out(s.ins, s.iss, s.cur, s.up.Some?, |s.a|, |s.use|, Excl(s.xs), |s.P|, |s.S|, s.pairs, Sum(s.ma.pr), Sum(s.ma.rs), s.total, Disp(s.total, NS),
    s.od, s.ten, s.fpi, s.a16, s.b16, s.basis, s.sup, if s.sup then Some(s.cl.amt) else None, if s.sup then Some(Disp(s.cl.amt, NS)) else None,
    if s.sup then Some(s.diff) else None, if s.sup then Some(Disp(s.diff, NS)) else None, s.v, if s.v == Indeterminate then Some(s.reason) else None,
    s.fc, s.missing, s.rej, Rationale(s, NS), FlagsOut(s))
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
function SSh(v: Opt<J>): int { if SSafe(v) && v.v.r >= 0.0 then v.v.r.Floor else 0 }
function SShRej(v: Opt<J>, w: seq<int>, NS: NumS): seq<Rej> {
  if SSafe(v) && v.v.r >= 0.0 then []
  else if v.Some? && v.v.JNum? then [Rej(w, U("not a non-negative safe integer share count"), SNum(v.v.r))]
  else if v.None? then [Rej(w, U("expected a non-negative integer share count, got ") + U("undefined"), SText(U("undefined")))]
  else [Rej(w, U("expected a non-negative integer share count, got ") + (if v.v.JStr? then U("string") else if v.v.JBool? then U("boolean") else U("object")), SText(Str(v.v, NS)))]
}
function SDisp(m: int, NS: NumS): seq<int> {
  var a := if m >= 0 then m else -m;
  var w := a / 100;
  (if m >= 0 then [] else U("-")) + (if w > 9007199254740991 then NS(w as real) else Digits(w)) + U(".") + [48 + (a % 100) / 10, 48 + a % 10]
}
function SRow(a: seq<J>, i: int): Opt<J> { if 0 <= i < |a| && a[i].JObj? then Some(a[i]) else Some(JObj([])) }
function SAbs(a: int): nat { if a >= 0 then a else -a }
function SMin(a: int, b: int): int { if b < a then b else a }
function TIn(q: Opt<J>): seq<J> { Arr(Get(q, U("transactions"))) }
predicate SAbsent(v: Opt<J>) { v.None? || v.v == JNull || (v.v.JStr? && Trim(v.v.s) == []) }
function SMiss(q: Opt<J>): seq<seq<int>> {
  var f := [U("currency"), U("demand_letter_claimed_profit_minor_units"), U("insider_ref"), U("insider_status"), U("issuer_ref"), U("transactions")];
  (if SAbsent(Get(q, f[0])) then [f[0]] else []) + (if SAbsent(Get(q, f[1])) then [f[1]] else []) + (if SAbsent(Get(q, f[2])) then [f[2]] else [])
  + (if SAbsent(Get(q, f[3])) then [f[3]] else []) + (if SAbsent(Get(q, f[4])) then [f[4]] else []) + (if SAbsent(Get(q, f[5])) then [f[5]] else [])
}
function SCur(q: Opt<J>): Opt<seq<int>> { var c := Get(q, U("currency")); if c.Some? && c.v.JStr? && Trim(c.v.s) != [] then Upper(Trim(c.v.s)) else Some(U("USD")) }
// the date: the trimmed text and its day number, when it has the shape and a month 1-12 and day 1-31
function SNum2(t: seq<int>, k: int): int requires 0 <= k < |t| - 1 { 10 * (t[k] - 48) + t[k + 1] - 48 }
function SDate(v: Opt<J>): Opt<(seq<int>, int)> {
  if v.Some? && v.v.JStr? && Iso(Trim(v.v.s)) && 1 <= SNum2(Trim(v.v.s), 5) <= 12 && 1 <= SNum2(Trim(v.v.s), 8) <= 31 then
    var t := Trim(v.v.s); var y := 100 * SNum2(t, 0) + SNum2(t, 2); var m := SNum2(t, 5);
    var y2 := y - (if m < 3 then 1 else 0);
    Some((t, 365 * y2 + y2 / 4 - y2 / 100 + y2 / 400 + (153 * ((m + 9) % 12) + 2) / 5 - 719468 + SNum2(t, 8) - 1))
  else None
}
function SDateRej(v: Opt<J>, w: seq<int>, NS: NumS): seq<Rej> {
  if !(v.Some? && v.v.JStr? && Iso(Trim(v.v.s))) then [Rej(w, U("expected an ISO date string YYYY-MM-DD"), if v.None? || v.v == JNull then SNull else SText(Str(v.v, NS)))]
  else if SDate(v).None? then [Rej(w, U("unparseable ISO date"), SText(v.v.s))] else []
}
function SFl(a: seq<J>, k: nat): seq<seq<int>> decreases |a| - k { if k >= |a| then [] else (if a[k].JStr? && Trim(a[k].s) != [] then [Trim(a[k].s)] else []) + SFl(a, k + 1) }
function SType(r: Opt<J>): Opt<seq<int>> { var t := SOr(Get(r, U("type")), []); if t == U("buy") || t == U("sell") then Some(t) else None }
// transaction k as the kernel's row
function SRowAt(a: seq<J>, k: nat, NS: NumS): Row {
  var r := SRow(a, k); var d := SDate(Get(r, U("date"))); var p := SAmt(Get(r, U("price_minor_units")));
  Row(SOr(Get(r, U("txn_id")), U("TXN-") + Digits(k + 1)), SType(r), if d.None? then None else Some(d.v.0), if d.None? then None else Some(d.v.1), p, SDisp(p, NS), SSh(Get(r, U("shares"))), SFl(Arr(Get(r, U("exemption_flags"))), 0))
}
// why transaction k is left out of matching, or None when it is matched
function SWhy(a: seq<J>, k: nat, NS: NumS): Opt<seq<int>> {
  var x := SRowAt(a, k, NS);
  if x.typ.None? then Some(U("unusable: unrecognised type")) else if x.date.None? then Some(U("unusable: unparseable date"))
  else if !SSafe(Get(SRow(a, k), U("price_minor_units"))) then Some(U("unusable: invalid price")) else if x.shares == 0 then Some(U("unusable: zero shares"))
  else if x.flags != [] then Some(U("declared exemption: ") + JoinC(x.flags)) else None
}
function SExcl(a: seq<J>, k: nat, NS: NumS): seq<Ex> decreases |a| - k { if k >= |a| then [] else (if SWhy(a, k, NS).Some? then [Ex(SRowAt(a, k, NS), SWhy(a, k, NS).v)] else []) + SExcl(a, k + 1, NS) }
function SUse(a: seq<J>, k: nat, NS: NumS): seq<Row> decreases |a| - k { if k >= |a| then [] else (if SWhy(a, k, NS).None? then [SRowAt(a, k, NS)] else []) + SUse(a, k + 1, NS) }
function SKind(rs: seq<Row>, t: seq<int>): seq<Row> decreases |rs| { if rs == [] then [] else SKind(rs[..|rs| - 1], t) + (if rs[|rs| - 1].typ == Some(t) then [rs[|rs| - 1]] else []) }
function SBad(a: seq<J>, k: nat): nat decreases |a| - k { if k >= |a| then 0 else (if SSafe(Get(SRow(a, k), U("price_minor_units"))) then 0 else 1) + SBad(a, k + 1) }
function SRejAt(a: seq<J>, k: nat, NS: NumS): seq<Rej> decreases |a| - k {
  if k >= |a| then []
  else
    var r := SRow(a, k); var t := SOr(Get(r, U("type")), []);
    (if SType(r).Some? then [] else [Rej(U("transactions[") + Digits(k) + U("].type"), if t == [] then U("absent") else U("not one of buy, sell"), if t == [] then SNull else SText(t))])
    + SDateRej(Get(r, U("date")), U("transactions[") + Digits(k) + U("].date"), NS) + SRej1(Get(r, U("price_minor_units")), U("transactions[") + Digits(k) + U("].price_minor_units"), NS)
    + SShRej(Get(r, U("shares")), U("transactions[") + Digits(k) + U("].shares"), NS) + SRejAt(a, k + 1, NS)
}
// stable sorts, written as insertion of each row, last first, into the sorted rest
predicate SBefB(x: Row, y: Row) { y.price > x.price || (y.price == x.price && Dy(y) > Dy(x)) }
predicate SBefS(x: Row, y: Row) { y.price < x.price || (y.price == x.price && Dy(y) > Dy(x)) }
function SInsB(x: Row, s: seq<Row>): seq<Row> decreases |s| { if s == [] then [x] else if SBefB(x, s[0]) then [x] + s else [s[0]] + SInsB(x, s[1..]) }
function SInsS(x: Row, s: seq<Row>): seq<Row> decreases |s| { if s == [] then [x] else if SBefS(x, s[0]) then [x] + s else [s[0]] + SInsS(x, s[1..]) }
function SSortB(xs: seq<Row>): seq<Row> decreases |xs| { if xs == [] then [] else SInsB(xs[|xs| - 1], SSortB(xs[..|xs| - 1])) }
function SSortS(xs: seq<Row>): seq<Row> decreases |xs| { if xs == [] then [] else SInsS(xs[|xs| - 1], SSortS(xs[..|xs| - 1])) }
// the greedy matching as a walk over (sale i, purchase j) with the sale's shares left r and every purchase's shares left pr;
// it yields (purchase, sale, shares) triples, the purchases' shares left and each sale's shares left
datatype SW = SW(t: seq<(Row, Row, int)>, pr: seq<int>, rs: seq<int>)
function SWalk(S: seq<Row>, P: seq<Row>, i: nat, j: nat, r: int, pr: seq<int>): SW requires |pr| == |P| decreases |S| - i, |P| - j {
  if i >= |S| then SW([], pr, [])
  else if j >= |P| || r <= 0 then
    var w := SWalk(S, P, i + 1, 0, if i + 1 < |S| then S[i + 1].shares else 0, pr); SW(w.t, w.pr, [r] + w.rs)
  else if pr[j] > 0 && S[i].price > P[j].price && SAbs(Dy(S[i]) - Dy(P[j])) < 183 then
    var m := SMin(r, pr[j]); var w := SWalk(S, P, i, j + 1, r - m, pr[j := pr[j] - m]); SW([(P[j], S[i], m)] + w.t, w.pr, w.rs)
  else SWalk(S, P, i, j + 1, r, pr)
}
function SM(S: seq<Row>, P: seq<Row>): SW { SWalk(S, P, 0, 0, if |S| > 0 then S[0].shares else 0, seq(|P|, k requires 0 <= k < |P| => P[k].shares)) }
function SSum(s: seq<int>): int decreases |s| { if s == [] then 0 else SSum(s[..|s| - 1]) + s[|s| - 1] }
function SProf(s: seq<Pair>): int decreases |s| { if s == [] then 0 else SProf(s[..|s| - 1]) + s[|s| - 1].profit }
function SBasisOf(od: bool, ten: bool, fpi: bool): seq<int> {
  if fpi && od then BAS_FPI_OD else if fpi && ten then BAS_FPI_TEN else if fpi then BAS_FPI_NONE else if od || ten then BAS_DOM else BAS_NONE
}
function SReason(o: Out, a: seq<J>): Opt<seq<int>> {
  if o.usable == 0 then Some(IND_NOUSE) else if !o.supplied then Some(IND_NOCLAIM)
  else if o.failClosed then Some(U("Required input field(s) missing, null, empty or whitespace-only: ") + JoinC(o.missing) + U(". The recompute cannot state agreement or divergence on incomplete evidence."))
  else if SBad(a, 0) > 0 then Some(Digits(SBad(a, 0)) + U(" transaction price(s) were not an integer number of minor units (for example a sub-cent price) and were excluded from matching. The recompute rests on an incomplete transaction list and cannot state agreement or divergence."))
  else None
}
function OI(x: Opt<int>): int { if x.Some? then x.v else 0 }
function OT(x: Opt<seq<int>>): seq<int> { if x.Some? then x.v else [] }
function SS(n: int, one: string, many: string): seq<int> { if n != 1 then U(many) else U(one) }
function SRat(o: Out, NS: NumS): seq<seq<int>> {
  [U("Section 16(b) matchable-pair recompute for insider reference ") + o.insider + U(" on issuer reference ") + o.issuer + U(".")]
  + [Digits(o.usable) + U(" of ") + Digits(o.txCount) + U(" declared transaction(s) were usable and non-exempt; ") + Digits(|o.excluded|) + U(" were excluded (unusable input or a declared exemption).")]
  + [Digits(o.nBuy) + U(" purchase(s) and ") + Digits(o.nSell) + L_METHOD]
  + [if o.pairs != [] then Digits(|o.pairs|) + U(" matched pair(s) were found, for a total recomputed profit of ") + SDisp(o.total, NS) + [32] + o.currency + U(".") else L_NOPAIR]
  + (if o.unP <= 0 && o.unS <= 0 then [] else [NumText(o.unP as real, NS) + U(" purchased share(s) and ") + NumText(o.unS as real, NS) + U(" sold share(s) remained unmatched (no eligible profitable in-window counterparty).")])
  + [o.basis]
  + [if o.verdict == Matches then U("The independently recomputed matched-pair total agrees with the demand letter's claimed profit of ") + SDisp(OI(o.claimed), NS) + [32] + o.currency + U(".")
     else if o.verdict == Diverges then U("The independently recomputed matched-pair total of ") + SDisp(o.total, NS) + [32] + o.currency + U(" diverges from the demand letter's claimed profit of ") + SDisp(OI(o.claimed), NS) + [32] + o.currency + U(" by ") + SDisp(OI(o.diff), NS) + [32] + o.currency + L_DIV_TAIL
     else U("Verdict is INDETERMINATE: ") + OT(o.reason)]
  + (if o.rejected == [] then [] else [Digits(|o.rejected|) + U(" supplied value") + SS(|o.rejected|, " was", "s were") + U(" not usable and ") + SS(|o.rejected|, "was", "were") + U(" treated as zero, ignored, or excluded. Each one is named in rejected_inputs rather than silently dropped.")])
  + (if !o.failClosed then [] else [U("Verdict forced to INDETERMINATE because required input field(s) ") + JoinC(o.missing) + U(" were deleted, null, empty or whitespace-only; no agreement or divergence is stated on incomplete evidence.")])
  + [L_LAST]
}
function SFlags(o: Out): seq<seq<int>> {
  [U("SEC16B_MATCHED_PAIRS_COMPUTED")] + [if o.verdict == Matches then U("SEC16B_MATCHES") else if o.verdict == Diverges then U("SEC16B_DIVERGES") else U("SEC16B_INDETERMINATE")]
  + (if o.verdict != Diverges then [] else [U("ESCALATION_RAISED")]) + (if o.pairs != [] || o.usable == 0 then [] else [U("SEC16B_NO_MATCHABLE_PAIR")])
  + (if exists k :: 0 <= k < |o.excluded| && o.excluded[k].row.flags != [] then [U("SEC16B_EXEMPT_TRANSACTIONS_EXCLUDED")] else [])
  + (if o.fpi && o.od then [U("SEC16B_HFIAA_16A_ONLY_NOT_16B_LIABLE")] else []) + (if o.rejected == [] then [] else [U("SEC16B_INPUTS_REJECTED")]) + (if o.failClosed then [U("SEC16B_MISSING_REQUIRED_FIELDS")] else [])
}

// ---- lemmas ----
lemma LDisp(m: int, NS: NumS) ensures Disp(m, NS) == SDisp(m, NS) {
  var a := if m < 0 then -m else m;
  var r := a % 100;
  if r >= 10 { assert Digits(r) == Digits(r / 10) + [48 + r % 10]; assert Digits(r / 10) == [48 + r / 10]; }
}
lemma LMinor(v: Opt<J>, w: seq<int>, NS: NumS) ensures ToMinor(v, w, NS).amt == SAmt(v) && ToMinor(v, w, NS).rej == SRej1(v, w, NS) { }
lemma LSh(v: Opt<J>, w: seq<int>, NS: NumS) ensures ToShares(v, w, NS).amt == SSh(v) && ToShares(v, w, NS).rej == SShRej(v, w, NS) { }
lemma LDate(v: Opt<J>, w: seq<int>, NS: NumS) ensures DateOf(v, w, NS).ok == SDate(v) && DateOf(v, w, NS).rej == SDateRej(v, w, NS) { }
lemma LFl(a: seq<J>, k: nat) requires k <= |a| ensures Flags(a[k..]) == SFl(a, k) decreases |a| - k { if k < |a| { LFl(a, k + 1); assert a[k..][1..] == a[k + 1..]; } }
function SRejK(a: seq<J>, k: nat, NS: NumS): seq<Rej> requires k < |a| { SRejAt(a, k, NS)[..|SRejAt(a, k, NS)| - |SRejAt(a, k + 1, NS)|] }
lemma LTx(a: seq<J>, k: nat, NS: NumS) requires k < |a|
  ensures var x := TxOne(a[k], k, NS); x.row == SRowAt(a, k, NS) && x.pv == SSafe(Get(SRow(a, k), U("price_minor_units")))
  ensures var x := TxOne(a[k], k, NS); (x.cls == Usable) == SWhy(a, k, NS).None? && (x.cls == Exempt ==> SWhy(a, k, NS) == Some(U("declared exemption: ") + JoinC(x.row.flags))) && (x.cls.Unusable? ==> SWhy(a, k, NS) == Some(x.cls.why))
  ensures TxOne(a[k], k, NS).rej + SRejAt(a, k + 1, NS) == SRejAt(a, k, NS)
{
  var r := SRow(a, k);
  assert Obj(Some(a[k])) == r;
  LDate(Get(r, U("date")), Idx("transactions[", k, "].date"), NS);
  LMinor(Get(r, U("price_minor_units")), Idx("transactions[", k, "].price_minor_units"), NS);
  LSh(Get(r, U("shares")), Idx("transactions[", k, "].shares"), NS);
  LFl(Arr(Get(r, U("exemption_flags"))), 0); assert Arr(Get(r, U("exemption_flags")))[0..] == Arr(Get(r, U("exemption_flags")));
  LDisp(SAmt(Get(r, U("price_minor_units"))), NS);
}
lemma LList(a: seq<J>, k: nat, NS: NumS) requires k <= |a|
  ensures var xs := Txs(a, NS)[k..]; Use(xs) == SUse(a, k, NS) && Excl(xs) == SExcl(a, k, NS) && RejTx(xs) == SRejAt(a, k, NS) && BadP(xs) == SBad(a, k)
  decreases |a| - k
{
  if k < |a| {
    LList(a, k + 1, NS); LTx(a, k, NS);
    var xs := Txs(a, NS)[k..];
    assert xs[0] == TxOne(a[k], k, NS); assert xs[1..] == Txs(a, NS)[k + 1..];
  }
}
lemma LOfApp(a: seq<Row>, b: seq<Row>, t: seq<int>) ensures OfType(a + b, t) == OfType(a, t) + OfType(b, t) decreases |a| {
  if |a| > 0 { assert (a + b)[1..] == a[1..] + b; LOfApp(a[1..], b, t); } else { assert a + b == b; }
}
lemma LKind(rs: seq<Row>, t: seq<int>) ensures OfType(rs, t) == SKind(rs, t) decreases |rs| {
  if |rs| > 0 { var p := rs[..|rs| - 1]; LKind(p, t); assert rs == p + [rs[|rs| - 1]]; LOfApp(p, [rs[|rs| - 1]], t); assert [rs[|rs| - 1]][1..] == []; }
}
lemma LSumApp(a: seq<int>, b: seq<int>) ensures Sum(a + b) == Sum(a) + Sum(b) decreases |a| {
  if |a| > 0 { assert (a + b)[1..] == a[1..] + b; LSumApp(a[1..], b); } else { assert a + b == b; }
}
lemma LSum(s: seq<int>) ensures Sum(s) == SSum(s) decreases |s| {
  if |s| > 0 { var p := s[..|s| - 1]; LSum(p); assert s == p + [s[|s| - 1]]; LSumApp(p, [s[|s| - 1]]); }
}
lemma LPrApp(a: seq<Pair>, b: seq<Pair>) ensures SumPr(a + b) == SumPr(a) + SumPr(b) decreases |a| {
  if |a| > 0 { assert (a + b)[1..] == a[1..] + b; LPrApp(a[1..], b); } else { assert a + b == b; }
}
lemma LPr(s: seq<Pair>) ensures SumPr(s) == SProf(s) decreases |s| {
  if |s| > 0 { var p := s[..|s| - 1]; LPr(p); assert s == p + [s[|s| - 1]]; LPrApp(p, [s[|s| - 1]]); }
}
lemma LInsB(x: Row, s: seq<Row>) ensures InsB(x, s) == SInsB(x, s) decreases |s| { if |s| > 0 { LInsB(x, s[1..]); } }
lemma LInsS(x: Row, s: seq<Row>) ensures InsS(x, s) == SInsS(x, s) decreases |s| { if |s| > 0 { LInsS(x, s[1..]); } }
lemma LSortB(xs: seq<Row>, k: nat) requires k <= |xs| ensures SortB(xs[k..], SSortB(xs[..k])) == SSortB(xs) decreases |xs| - k {
  if k == |xs| { assert xs[k..] == []; assert xs[..k] == xs; }
  else { LSortB(xs, k + 1); assert xs[k..][1..] == xs[k + 1..]; assert xs[..k + 1][..k] == xs[..k]; LInsB(xs[k], SSortB(xs[..k])); }
}
lemma LSortS(xs: seq<Row>, k: nat) requires k <= |xs| ensures SortS(xs[k..], SSortS(xs[..k])) == SSortS(xs) decreases |xs| - k {
  if k == |xs| { assert xs[k..] == []; assert xs[..k] == xs; }
  else { LSortS(xs, k + 1); assert xs[k..][1..] == xs[k + 1..]; assert xs[..k + 1][..k] == xs[..k]; LInsS(xs[k], SSortS(xs[..k])); }
}
lemma LSorts(xs: seq<Row>) ensures SortB(xs, []) == SSortB(xs) && SortS(xs, []) == SSortS(xs) { LSortB(xs, 0); LSortS(xs, 0); assert xs[..0] == []; assert xs[0..] == xs; }
lemma LWalk(S: seq<Row>, P: seq<Row>, i: nat, j: nat, r: int, pr: seq<int>) requires i < |S| && |pr| == |P|
  ensures var a := MatchOne(S[i], P, pr, j, r); var w := SWalk(S, P, i + 1, 0, if i + 1 < |S| then S[i + 1].shares else 0, a.pr); SWalk(S, P, i, j, r, pr) == SW(a.t + w.t, w.pr, [a.r] + w.rs)
  decreases |P| - j
{
  if j >= |P| || r <= 0 { }
  else if pr[j] > 0 && S[i].price > P[j].price && SAbs(Dy(S[i]) - Dy(P[j])) < 183 { var m := Min(r, pr[j]); LWalk(S, P, i, j + 1, r - m, pr[j := pr[j] - m]); }
  else { LWalk(S, P, i, j + 1, r, pr); }
}
lemma LAll(S: seq<Row>, P: seq<Row>, i: nat, pr: seq<int>) requires i <= |S| && |pr| == |P|
  ensures var w := SWalk(S, P, i, 0, if i < |S| then S[i].shares else 0, pr); MatchAll(S[i..], P, pr) == MA(w.t, w.pr, w.rs)
  decreases |S| - i
{
  if i < |S| {
    var a := MatchOne(S[i], P, pr, 0, S[i].shares);
    LAll(S, P, i + 1, a.pr); LWalk(S, P, i, 0, S[i].shares, pr);
    assert S[i..][0] == S[i]; assert S[i..][1..] == S[i + 1..];
  } else { assert S[i..] == []; }
}
lemma LAny(e: seq<Ex>) ensures AnyFlags(e) <==> exists k :: 0 <= k < |e| && e[k].row.flags != [] decreases |e| {
  if |e| > 0 {
    LAny(e[1..]);
    if exists k :: 0 <= k < |e| && e[k].row.flags != [] { var k :| 0 <= k < |e| && e[k].row.flags != []; if k > 0 { assert e[1..][k - 1] == e[k]; } }
    if AnyFlags(e[1..]) { var k :| 0 <= k < |e[1..]| && e[1..][k].row.flags != []; assert e[k + 1] == e[1..][k]; }
  }
}

lemma LSt(pp: Opt<J>, NS: NumS)
  ensures var s := Stage(pp, NS); s.q == N(pp) && s.a == TIn(N(pp)) && s.xs == Txs(s.a, NS) && s.use == Use(s.xs) && s.P == SortB(OfType(s.use, BUY), []) && s.S == SortS(OfType(s.use, SELL), [])
  ensures var s := Stage(pp, NS); |s.P| == |Shares(s.P)| && s.ma == MatchAll(s.S, s.P, Shares(s.P)) && s.pairs == MapP(s.ma.t, NS) && s.total == SumPr(s.pairs)
  ensures var s := Stage(pp, NS); s.ins == StrOr(Get(s.q, U("insider_ref")), U("UNSTATED")) && s.iss == StrOr(Get(s.q, U("issuer_ref")), U("UNSTATED"))
  ensures var s := Stage(pp, NS); s.up == (if NonEmptyStr(Get(s.q, U("currency"))) then Upper(Trim(Get(s.q, U("currency")).v.s)) else Some(U("USD"))) && s.cur == (if s.up.Some? then s.up.v else [])
  ensures var s := Stage(pp, NS); var st := Obj(Get(s.q, U("insider_status"))); s.od == (Get(st, U("officer_or_director")) == Some(JBool(true))) && s.ten == (Get(st, U("ten_pct_owner")) == Some(JBool(true))) && s.fpi == (Get(st, U("foreign_private_issuer")) == Some(JBool(true)))
  ensures var s := Stage(pp, NS); s.a16 == (if !s.fpi then s.od || s.ten else s.od) && s.b16 == (!s.fpi && (s.od || s.ten)) && s.basis == (if !s.fpi then (if s.a16 then BAS_DOM else BAS_NONE) else if s.od then BAS_FPI_OD else if s.ten then BAS_FPI_TEN else BAS_FPI_NONE)
  ensures var s := Stage(pp, NS); var cv := Get(s.q, U("demand_letter_claimed_profit_minor_units")); s.sup == (cv.Some? && cv.v != JNull && cv.v != JStr([])) && s.cl == (if s.sup then ToMinor(cv, U("demand_letter_claimed_profit_minor_units"), NS) else MU(0, [])) && s.diff == s.total - s.cl.amt
  ensures var s := Stage(pp, NS); s.v0 == (if |s.use| == 0 || !s.sup then Indeterminate else if s.diff == 0 then Matches else Diverges) && s.r0 == (if |s.use| == 0 then IND_NOUSE else IND_NOCLAIM)
  ensures var s := Stage(pp, NS); s.missing == Missing(s.q) && s.fc == (|s.missing| > 0 && s.v0 != Indeterminate) && s.nbad == BadP(s.xs) && s.pr == (s.nbad > 0 && !s.fc && s.v0 != Indeterminate) && s.v == (if s.fc || s.pr then Indeterminate else s.v0)
  ensures var s := Stage(pp, NS); s.reason == (if s.fc then U("Required input field(s) missing, null, empty or whitespace-only: ") + JoinC(s.missing) + U(". The recompute cannot state agreement or divergence on incomplete evidence.") else if s.pr then Digits(s.nbad) + U(" transaction price(s) were not an integer number of minor units (for example a sub-cent price) and were excluded from matching. The recompute rests on an incomplete transaction list and cannot state agreement or divergence.") else s.r0)
  ensures var s := Stage(pp, NS); s.rej == RejTx(s.xs) + s.cl.rej
{ reveal Stage(); }
// the lists of rows, the sorted purchases and sales and the walk, from the inputs
lemma LRows(pp: Opt<J>, NS: NumS)
  ensures var s := Stage(pp, NS); var u := SUse(TIn(N(pp)), 0, NS); s.use == u && Excl(s.xs) == SExcl(TIn(N(pp)), 0, NS) && RejTx(s.xs) == SRejAt(TIn(N(pp)), 0, NS) && BadP(s.xs) == SBad(TIn(N(pp)), 0)
  ensures var s := Stage(pp, NS); var u := SUse(TIn(N(pp)), 0, NS); s.P == SSortB(SKind(u, BUY)) && s.S == SSortS(SKind(u, SELL)) && |s.P| == |SKind(u, BUY)| && |s.S| == |SKind(u, SELL)|
  ensures var s := Stage(pp, NS); var w := SM(s.S, s.P); s.ma == MA(w.t, w.pr, w.rs)
{
  LSt(pp, NS); var s := Stage(pp, NS); var a := TIn(N(pp));
  LList(a, 0, NS); assert Txs(a, NS)[0..] == Txs(a, NS);
  LKind(s.use, BUY); LKind(s.use, SELL); LSorts(OfType(s.use, BUY)); LSorts(OfType(s.use, SELL));
  LSortLen(OfType(s.use, BUY)); LSortLen(OfType(s.use, SELL));
  LAll(s.S, s.P, 0, Shares(s.P)); assert s.S[0..] == s.S;
  assert Shares(s.P) == seq(|s.P|, k requires 0 <= k < |s.P| => s.P[k].shares);
}
lemma LInsLen(x: Row, s: seq<Row>) ensures |SInsB(x, s)| == |s| + 1 && |SInsS(x, s)| == |s| + 1 decreases |s| { if |s| > 0 { LInsLen(x, s[1..]); } }
lemma LSortLen(xs: seq<Row>) ensures |SSortB(xs)| == |xs| && |SSortS(xs)| == |xs| decreases |xs| { if |xs| > 0 { LSortLen(xs[..|xs| - 1]); LInsLen(xs[|xs| - 1], SSortB(xs[..|xs| - 1])); LInsLen(xs[|xs| - 1], SSortS(xs[..|xs| - 1])); } }

lemma G1(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); var q := N(pp); o.insider == SOr(Get(q, U("insider_ref")), U("UNSTATED")) && o.issuer == SOr(Get(q, U("issuer_ref")), U("UNSTATED"))
  ensures var o := Compute(pp, NS); o.fits == SCur(N(pp)).Some? && (o.fits ==> o.currency == SCur(N(pp)).v)
  ensures var o := Compute(pp, NS); var a := TIn(N(pp)); o.txCount == |a| && o.excluded == SExcl(a, 0, NS)
  ensures var o := Compute(pp, NS); var u := SUse(TIn(N(pp)), 0, NS); o.usable == |u| && o.nBuy == |SKind(u, BUY)| && o.nSell == |SKind(u, SELL)|
{ LSt(pp, NS); LOutA(pp, NS); LRows(pp, NS); }
lemma LPairs(T: seq<Tri>, NS: NumS)
  ensures var o := MapP(T, NS); |o| == |T| && forall k :: 0 <= k < |T| ==> o[k].pid == T[k].0.id && o[k].pdate == T[k].0.date && o[k].pprice == T[k].0.price && o[k].pdisp == SDisp(T[k].0.price, NS) && o[k].sid == T[k].1.id && o[k].sdate == T[k].1.date && o[k].sprice == T[k].1.price && o[k].sdisp == SDisp(T[k].1.price, NS) && o[k].m == T[k].2 && o[k].profit == (T[k].1.price - T[k].0.price) * T[k].2 && o[k].profDisp == SDisp((T[k].1.price - T[k].0.price) * T[k].2, NS) && o[k].gap == SAbs(Dy(T[k].1) - Dy(T[k].0)) && o[k].basis == Digits(SAbs(Dy(T[k].1) - Dy(T[k].0))) + U(" day(s) apart, matched against a 183-day approximation of the statutory less-than-six-months window (day-count approximation, not calendar-month arithmetic; see not_proven).")
{
  forall k | 0 <= k < |T| ensures Disp(T[k].0.price, NS) == SDisp(T[k].0.price, NS) && Disp(T[k].1.price, NS) == SDisp(T[k].1.price, NS) && Disp((T[k].1.price - T[k].0.price) * T[k].2, NS) == SDisp((T[k].1.price - T[k].0.price) * T[k].2, NS) {
    LDisp(T[k].0.price, NS); LDisp(T[k].1.price, NS); LDisp((T[k].1.price - T[k].0.price) * T[k].2, NS);
  }
}
// the output's fields one by one
lemma LOutA(pp: Opt<J>, NS: NumS)
  ensures var s := Stage(pp, NS); var o := Compute(pp, NS); o.insider == s.ins && o.issuer == s.iss && o.currency == s.cur && o.fits == s.up.Some? && o.txCount == |s.a| && o.usable == |s.use| && o.excluded == Excl(s.xs) && o.nBuy == |s.P| && o.nSell == |s.S|
  ensures var s := Stage(pp, NS); var o := Compute(pp, NS); o.pairs == s.pairs && o.unP == Sum(s.ma.pr) && o.unS == Sum(s.ma.rs) && o.total == s.total && o.totalDisp == Disp(s.total, NS)
  ensures var s := Stage(pp, NS); var o := Compute(pp, NS); o.od == s.od && o.ten == s.ten && o.fpi == s.fpi && o.is16a == s.a16 && o.is16b == s.b16 && o.basis == s.basis && o.supplied == s.sup
  ensures var s := Stage(pp, NS); var o := Compute(pp, NS); o.claimed == (if s.sup then Some(s.cl.amt) else None) && o.claimedDisp == (if s.sup then Some(Disp(s.cl.amt, NS)) else None) && o.diff == (if s.sup then Some(s.diff) else None) && o.diffDisp == (if s.sup then Some(Disp(s.diff, NS)) else None)
  ensures var s := Stage(pp, NS); var o := Compute(pp, NS); o.verdict == s.v && o.reason == (if s.v == Indeterminate then Some(s.reason) else None) && o.failClosed == s.fc && o.missing == s.missing && o.rejected == s.rej
  ensures var s := Stage(pp, NS); var o := Compute(pp, NS); o.rationale == Rationale(s, NS) && o.flags == FlagsOut(s)
{ reveal Compute(); }
lemma G2(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); var u := SUse(TIn(N(pp)), 0, NS); var T := SM(SSortS(SKind(u, SELL)), SSortB(SKind(u, BUY))).t; |o.pairs| == |T| && forall k :: 0 <= k < |T| ==> o.pairs[k].pid == T[k].0.id && o.pairs[k].pdate == T[k].0.date && o.pairs[k].pprice == T[k].0.price && o.pairs[k].pdisp == SDisp(T[k].0.price, NS) && o.pairs[k].sid == T[k].1.id && o.pairs[k].sdate == T[k].1.date && o.pairs[k].sprice == T[k].1.price && o.pairs[k].sdisp == SDisp(T[k].1.price, NS) && o.pairs[k].m == T[k].2 && o.pairs[k].profit == (T[k].1.price - T[k].0.price) * T[k].2 && o.pairs[k].profDisp == SDisp((T[k].1.price - T[k].0.price) * T[k].2, NS) && o.pairs[k].gap == SAbs(Dy(T[k].1) - Dy(T[k].0)) && o.pairs[k].basis == Digits(SAbs(Dy(T[k].1) - Dy(T[k].0))) + U(" day(s) apart, matched against a 183-day approximation of the statutory less-than-six-months window (day-count approximation, not calendar-month arithmetic; see not_proven).")
  ensures var o := Compute(pp, NS); var u := SUse(TIn(N(pp)), 0, NS); var W := SM(SSortS(SKind(u, SELL)), SSortB(SKind(u, BUY))); o.unP == SSum(W.pr) && o.unS == SSum(W.rs)
  ensures var o := Compute(pp, NS); o.total == SProf(o.pairs) && o.totalDisp == SDisp(o.total, NS)
{
  LSt(pp, NS); LOutA(pp, NS); LRows(pp, NS);
  var s := Stage(pp, NS);
  LPairs(s.ma.t, NS);
  LSum(s.ma.pr); LSum(s.ma.rs); LPr(s.pairs); LDisp(s.total, NS);
}
lemma G3(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); var st := Obj(Get(N(pp), U("insider_status"))); o.od == (Get(st, U("officer_or_director")) == Some(JBool(true))) && o.ten == (Get(st, U("ten_pct_owner")) == Some(JBool(true))) && o.fpi == (Get(st, U("foreign_private_issuer")) == Some(JBool(true)))
  ensures var o := Compute(pp, NS); o.is16a == (o.od || (o.ten && !o.fpi)) && o.is16b == (!o.fpi && (o.od || o.ten)) && o.basis == SBasisOf(o.od, o.ten, o.fpi)
  ensures var o := Compute(pp, NS); var c := Get(N(pp), U("demand_letter_claimed_profit_minor_units")); o.supplied == (c.Some? && c.v != JNull && c.v != JStr([])) && o.claimed == (if o.supplied then Some(SAmt(c)) else None) && o.claimedDisp == (if o.supplied then Some(SDisp(SAmt(c), NS)) else None)
  ensures var o := Compute(pp, NS); var c := Get(N(pp), U("demand_letter_claimed_profit_minor_units")); o.diff == (if o.supplied then Some(o.total - SAmt(c)) else None) && o.diffDisp == (if o.supplied then Some(SDisp(o.total - SAmt(c), NS)) else None)
{
  LSt(pp, NS); LOutA(pp, NS); var s := Stage(pp, NS);
  LMinor(Get(N(pp), U("demand_letter_claimed_profit_minor_units")), U("demand_letter_claimed_profit_minor_units"), NS); LDisp(s.cl.amt, NS); LDisp(s.diff, NS);
}
lemma LMiss(q: Opt<J>) ensures Missing(q) == SMiss(q) { }
lemma G4(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); o.missing == SMiss(N(pp)) && o.failClosed == (SMiss(N(pp)) != [] && o.usable > 0 && o.supplied)
  ensures var o := Compute(pp, NS); var c := Get(N(pp), U("demand_letter_claimed_profit_minor_units")); o.verdict == (if o.usable == 0 || !o.supplied || o.failClosed || SBad(TIn(N(pp)), 0) > 0 then Indeterminate else if o.total == SAmt(c) then Matches else Diverges)
  ensures var o := Compute(pp, NS); o.reason == SReason(o, TIn(N(pp)))
  ensures var o := Compute(pp, NS); o.rejected == SRejAt(TIn(N(pp)), 0, NS) + (if o.supplied then SRej1(Get(N(pp), U("demand_letter_claimed_profit_minor_units")), U("demand_letter_claimed_profit_minor_units"), NS) else [])
{
  LSt(pp, NS); LOutA(pp, NS); LRows(pp, NS); LMiss(N(pp));
  LMinor(Get(N(pp), U("demand_letter_claimed_profit_minor_units")), U("demand_letter_claimed_profit_minor_units"), NS);
}
lemma LRat(s: St, o: Out, NS: NumS)
  requires o.insider == s.ins && o.issuer == s.iss && o.currency == s.cur && o.usable == |s.use| && o.txCount == |s.a| && |o.excluded| == |Excl(s.xs)| && o.nBuy == |s.P| && o.nSell == |s.S|
  requires |o.pairs| == |s.pairs| && o.unP == Sum(s.ma.pr) && o.unS == Sum(s.ma.rs) && o.total == s.total && o.basis == s.basis && o.verdict == s.v && o.failClosed == s.fc && o.missing == s.missing && o.rejected == s.rej
  requires (s.v == Matches || s.v == Diverges) ==> o.claimed == Some(s.cl.amt) && o.diff == Some(s.diff)
  requires s.v == Indeterminate ==> o.reason == Some(s.reason)
  ensures Rationale(s, NS) == SRat(o, NS)
{
  LDisp(s.total, NS); LDisp(s.cl.amt, NS); LDisp(s.diff, NS);
  var np := |s.pairs|; var nr := |s.rej|; var uP := Sum(s.ma.pr); var uS := Sum(s.ma.rs);
  var L4 := if np == 0 then L_NOPAIR else Digits(np) + U(" matched pair(s) were found, for a total recomputed profit of ") + Disp(s.total, NS) + [32] + s.cur + U(".");
  assert L4 == (if o.pairs != [] then Digits(|o.pairs|) + U(" matched pair(s) were found, for a total recomputed profit of ") + SDisp(o.total, NS) + [32] + o.currency + U(".") else L_NOPAIR);
  var L5: seq<seq<int>> := if uP > 0 || uS > 0 then [NumText(uP as real, NS) + U(" purchased share(s) and ") + NumText(uS as real, NS) + U(" sold share(s) remained unmatched (no eligible profitable in-window counterparty).")] else [];
  assert L5 == (if o.unP <= 0 && o.unS <= 0 then [] else [NumText(o.unP as real, NS) + U(" purchased share(s) and ") + NumText(o.unS as real, NS) + U(" sold share(s) remained unmatched (no eligible profitable in-window counterparty).")]);
  var L7 := if s.v == Indeterminate then U("Verdict is INDETERMINATE: ") + s.reason
     else if s.v == Matches then U("The independently recomputed matched-pair total agrees with the demand letter's claimed profit of ") + Disp(s.cl.amt, NS) + [32] + s.cur + U(".")
     else U("The independently recomputed matched-pair total of ") + Disp(s.total, NS) + [32] + s.cur + U(" diverges from the demand letter's claimed profit of ") + Disp(s.cl.amt, NS) + [32] + s.cur + U(" by ") + Disp(s.diff, NS) + [32] + s.cur + L_DIV_TAIL;
  assert L7 == (if o.verdict == Matches then U("The independently recomputed matched-pair total agrees with the demand letter's claimed profit of ") + SDisp(OI(o.claimed), NS) + [32] + o.currency + U(".")
     else if o.verdict == Diverges then U("The independently recomputed matched-pair total of ") + SDisp(o.total, NS) + [32] + o.currency + U(" diverges from the demand letter's claimed profit of ") + SDisp(OI(o.claimed), NS) + [32] + o.currency + U(" by ") + SDisp(OI(o.diff), NS) + [32] + o.currency + L_DIV_TAIL
     else U("Verdict is INDETERMINATE: ") + OT(o.reason));
  assert Plural(nr, " was", "s were") == SS(|o.rejected|, " was", "s were") && Plural(nr, "was", "were") == SS(|o.rejected|, "was", "were");
  var L1 := U("Section 16(b) matchable-pair recompute for insider reference ") + s.ins + U(" on issuer reference ") + s.iss + U(".");
  var L2 := Digits(|s.use|) + U(" of ") + Digits(|s.a|) + U(" declared transaction(s) were usable and non-exempt; ") + Digits(|Excl(s.xs)|) + U(" were excluded (unusable input or a declared exemption).");
  var L3 := Digits(|s.P|) + U(" purchase(s) and ") + Digits(|s.S|) + L_METHOD;
  var L8: seq<seq<int>> := if nr > 0 then [Digits(nr) + U(" supplied value") + Plural(nr, " was", "s were") + U(" not usable and ") + Plural(nr, "was", "were") + U(" treated as zero, ignored, or excluded. Each one is named in rejected_inputs rather than silently dropped.")] else [];
  var L9: seq<seq<int>> := if s.fc then [U("Verdict forced to INDETERMINATE because required input field(s) ") + JoinC(s.missing) + U(" were deleted, null, empty or whitespace-only; no agreement or divergence is stated on incomplete evidence.")] else [];
  assert Rationale(s, NS) == [L1] + [L2] + [L3] + [L4] + L5 + [s.basis] + [L7] + L8 + L9 + [L_LAST];
  assert L8 == (if o.rejected == [] then [] else [Digits(|o.rejected|) + U(" supplied value") + SS(|o.rejected|, " was", "s were") + U(" not usable and ") + SS(|o.rejected|, "was", "were") + U(" treated as zero, ignored, or excluded. Each one is named in rejected_inputs rather than silently dropped.")]);
  assert L2 == Digits(o.usable) + U(" of ") + Digits(o.txCount) + U(" declared transaction(s) were usable and non-exempt; ") + Digits(|o.excluded|) + U(" were excluded (unusable input or a declared exemption).");
  assert SRat(o, NS) == [L1] + [L2] + [L3] + [L4] + L5 + [s.basis] + [L7] + L8 + L9 + [L_LAST];
}
lemma G5(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); o.rationale == SRat(o, NS)
{
  LSt(pp, NS); LOutA(pp, NS);
  var s := Stage(pp, NS); var o := Compute(pp, NS);
  assert s.v != Indeterminate ==> s.sup;
  LRat(s, o, NS);
}
lemma LFlg(s: St, o: Out)
  requires o.verdict == s.v && o.pairs == s.pairs && o.usable == |s.use| && o.excluded == Excl(s.xs) && o.fpi == s.fpi && o.od == s.od && o.rejected == s.rej && o.failClosed == s.fc
  ensures FlagsOut(s) == SFlags(o)
{ LAny(Excl(s.xs)); }
lemma G6(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); o.flags == SFlags(o)
{ LOutA(pp, NS); LFlg(Stage(pp, NS), Compute(pp, NS)); }

method TwinCompute(pp: Opt<J>, NS: NumS) returns (o: Out)
  ensures o.insider == SOr(Get(N(pp), U("insider_ref")), U("UNSTATED")) && o.issuer == SOr(Get(N(pp), U("issuer_ref")), U("UNSTATED"))
  ensures o.fits == SCur(N(pp)).Some? && (o.fits ==> o.currency == SCur(N(pp)).v)
  ensures var a := TIn(N(pp)); o.txCount == |a| && o.excluded == SExcl(a, 0, NS)
  ensures var u := SUse(TIn(N(pp)), 0, NS); o.usable == |u| && o.nBuy == |SKind(u, BUY)| && o.nSell == |SKind(u, SELL)|
  ensures var u := SUse(TIn(N(pp)), 0, NS); var T := SM(SSortS(SKind(u, SELL)), SSortB(SKind(u, BUY))).t; |o.pairs| == |T| && forall k :: 0 <= k < |T| ==> o.pairs[k].pid == T[k].0.id && o.pairs[k].pdate == T[k].0.date && o.pairs[k].pprice == T[k].0.price && o.pairs[k].pdisp == SDisp(T[k].0.price, NS) && o.pairs[k].sid == T[k].1.id && o.pairs[k].sdate == T[k].1.date && o.pairs[k].sprice == T[k].1.price && o.pairs[k].sdisp == SDisp(T[k].1.price, NS) && o.pairs[k].m == T[k].2 && o.pairs[k].profit == (T[k].1.price - T[k].0.price) * T[k].2 && o.pairs[k].profDisp == SDisp((T[k].1.price - T[k].0.price) * T[k].2, NS) && o.pairs[k].gap == SAbs(Dy(T[k].1) - Dy(T[k].0)) && o.pairs[k].basis == Digits(SAbs(Dy(T[k].1) - Dy(T[k].0))) + U(" day(s) apart, matched against a 183-day approximation of the statutory less-than-six-months window (day-count approximation, not calendar-month arithmetic; see not_proven).")
  ensures var u := SUse(TIn(N(pp)), 0, NS); var W := SM(SSortS(SKind(u, SELL)), SSortB(SKind(u, BUY))); o.unP == SSum(W.pr) && o.unS == SSum(W.rs)
  ensures o.total == SProf(o.pairs) && o.totalDisp == SDisp(o.total, NS)
  ensures var st := Obj(Get(N(pp), U("insider_status"))); o.od == (Get(st, U("officer_or_director")) == Some(JBool(true))) && o.ten == (Get(st, U("ten_pct_owner")) == Some(JBool(true))) && o.fpi == (Get(st, U("foreign_private_issuer")) == Some(JBool(true)))
  ensures o.is16a == (o.od || (o.ten && !o.fpi)) && o.is16b == (!o.fpi && (o.od || o.ten)) && o.basis == SBasisOf(o.od, o.ten, o.fpi)
  ensures var c := Get(N(pp), U("demand_letter_claimed_profit_minor_units")); o.supplied == (c.Some? && c.v != JNull && c.v != JStr([])) && o.claimed == (if o.supplied then Some(SAmt(c)) else None) && o.claimedDisp == (if o.supplied then Some(SDisp(SAmt(c), NS)) else None)
  ensures var c := Get(N(pp), U("demand_letter_claimed_profit_minor_units")); o.diff == (if o.supplied then Some(o.total - SAmt(c)) else None) && o.diffDisp == (if o.supplied then Some(SDisp(o.total - SAmt(c), NS)) else None)
  ensures o.missing == SMiss(N(pp)) && o.failClosed == (SMiss(N(pp)) != [] && o.usable > 0 && o.supplied)
  ensures var c := Get(N(pp), U("demand_letter_claimed_profit_minor_units")); o.verdict == (if o.usable == 0 || !o.supplied || o.failClosed || SBad(TIn(N(pp)), 0) > 0 then Indeterminate else if o.total == SAmt(c) then Matches else Diverges)
  ensures o.reason == SReason(o, TIn(N(pp)))
  ensures o.rejected == SRejAt(TIn(N(pp)), 0, NS) + (if o.supplied then SRej1(Get(N(pp), U("demand_letter_claimed_profit_minor_units")), U("demand_letter_claimed_profit_minor_units"), NS) else [])
  ensures o.rationale == SRat(o, NS)
  ensures o.flags == SFlags(o)
{
  o := Compute(pp, NS);
  G1(pp, NS); G2(pp, NS); G3(pp, NS); G4(pp, NS); G5(pp, NS); G6(pp, NS);
}

method TwinComputeFull(pp: Opt<J>, NS: NumS) returns (o: Out) { o := TwinCompute(pp, NS); }

method AssertSpec(pp: Opt<J>, NS: NumS)
{
  hide *;
  var o := TwinCompute(pp, NS);
  assert (o.insider == SOr(Get(N(pp), U("insider_ref")), U("UNSTATED")) && o.issuer == SOr(Get(N(pp), U("issuer_ref")), U("UNSTATED")));
  assert (o.fits == SCur(N(pp)).Some? && (o.fits ==> o.currency == SCur(N(pp)).v));
  assert (var a := TIn(N(pp)); o.txCount == |a| && o.excluded == SExcl(a, 0, NS));
  assert (var u := SUse(TIn(N(pp)), 0, NS); o.usable == |u| && o.nBuy == |SKind(u, BUY)| && o.nSell == |SKind(u, SELL)|);
  assert (var u := SUse(TIn(N(pp)), 0, NS); var T := SM(SSortS(SKind(u, SELL)), SSortB(SKind(u, BUY))).t; |o.pairs| == |T| && forall k :: 0 <= k < |T| ==> o.pairs[k].pid == T[k].0.id && o.pairs[k].pdate == T[k].0.date && o.pairs[k].pprice == T[k].0.price && o.pairs[k].pdisp == SDisp(T[k].0.price, NS) && o.pairs[k].sid == T[k].1.id && o.pairs[k].sdate == T[k].1.date && o.pairs[k].sprice == T[k].1.price && o.pairs[k].sdisp == SDisp(T[k].1.price, NS) && o.pairs[k].m == T[k].2 && o.pairs[k].profit == (T[k].1.price - T[k].0.price) * T[k].2 && o.pairs[k].profDisp == SDisp((T[k].1.price - T[k].0.price) * T[k].2, NS) && o.pairs[k].gap == SAbs(Dy(T[k].1) - Dy(T[k].0)) && o.pairs[k].basis == Digits(SAbs(Dy(T[k].1) - Dy(T[k].0))) + U(" day(s) apart, matched against a 183-day approximation of the statutory less-than-six-months window (day-count approximation, not calendar-month arithmetic; see not_proven)."));
  assert (var u := SUse(TIn(N(pp)), 0, NS); var W := SM(SSortS(SKind(u, SELL)), SSortB(SKind(u, BUY))); o.unP == SSum(W.pr) && o.unS == SSum(W.rs));
  assert (o.total == SProf(o.pairs) && o.totalDisp == SDisp(o.total, NS));
  assert (var st := Obj(Get(N(pp), U("insider_status"))); o.od == (Get(st, U("officer_or_director")) == Some(JBool(true))) && o.ten == (Get(st, U("ten_pct_owner")) == Some(JBool(true))) && o.fpi == (Get(st, U("foreign_private_issuer")) == Some(JBool(true))));
  assert (o.is16a == (o.od || (o.ten && !o.fpi)) && o.is16b == (!o.fpi && (o.od || o.ten)) && o.basis == SBasisOf(o.od, o.ten, o.fpi));
  assert (var c := Get(N(pp), U("demand_letter_claimed_profit_minor_units")); o.supplied == (c.Some? && c.v != JNull && c.v != JStr([])) && o.claimed == (if o.supplied then Some(SAmt(c)) else None) && o.claimedDisp == (if o.supplied then Some(SDisp(SAmt(c), NS)) else None));
  assert (var c := Get(N(pp), U("demand_letter_claimed_profit_minor_units")); o.diff == (if o.supplied then Some(o.total - SAmt(c)) else None) && o.diffDisp == (if o.supplied then Some(SDisp(o.total - SAmt(c), NS)) else None));
  assert (o.missing == SMiss(N(pp)) && o.failClosed == (SMiss(N(pp)) != [] && o.usable > 0 && o.supplied));
  assert (var c := Get(N(pp), U("demand_letter_claimed_profit_minor_units")); o.verdict == (if o.usable == 0 || !o.supplied || o.failClosed || SBad(TIn(N(pp)), 0) > 0 then Indeterminate else if o.total == SAmt(c) then Matches else Diverges));
  assert (o.reason == SReason(o, TIn(N(pp))));
  assert (o.rejected == SRejAt(TIn(N(pp)), 0, NS) + (if o.supplied then SRej1(Get(N(pp), U("demand_letter_claimed_profit_minor_units")), U("demand_letter_claimed_profit_minor_units"), NS) else []));
  assert (o.rationale == SRat(o, NS));
  assert (o.flags == SFlags(o));
}

lemma WitnessDisp(NS: NumS) ensures SDisp(-5, NS) == U("-0.05") && SDisp(1234, NS) == U("12.34") && SDisp(0, NS) == U("0.00") { assert Digits(12) == Digits(1) + [50]; }
lemma WitnessDate() ensures SDate(Some(JStr(U("1970-01-01")))) == Some((U("1970-01-01"), 0)) && SDate(Some(JStr(U("2026-02-30")))) == Some((U("2026-02-30"), 20514)) && SDate(Some(JStr(U("2026-13-01")))).None? { }
