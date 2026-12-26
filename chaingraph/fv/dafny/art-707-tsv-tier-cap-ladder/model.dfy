// Model of compute() for art-707-tsv-tier-cap-ladder: output_payload.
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
const ASSUMPTIONS: seq<seq<int>> := [U("Reset-window assumption: the order states no reset or look-back window for the volume-breach ladder, so the node applies none — the first-breach pass is consumed once per stock across all supplied data (prior_breaches plus the replayed window) and is never restored (91 FR 60175)."), U("Pause arithmetic assumption: a pause starts on the breach date and the stock may resume trading three calendar months from that date (91 FR 60175), with month-end clamping when the day does not exist (31 Jan + 3 months = 30 Apr); the resume date itself is a trading day (the window is [start, resume_date))."), U("Rounding statement (the only rounding): the daily volume cap in integer shares is floor(prior_month_adv_shares x 25/10000) for tier_1 and floor(prior_month_adv_shares x 250/10000) for tier_2 (91 FR 60174); a breach is volume strictly greater than the cap (\"exceeds\"). The floor is the conservative direction — it never inflates a cap."), U("Ordering assumption: where a prior breach and an in-window breach share a date, the prior breach is treated as the earlier one."), U("Breach-during-pause assumption: a breach date falling inside an existing pause window is still recorded and still triggers its own three-month pause from that date; the order does not address trading that should not have occurred during a pause, so the node records rather than judges it."), U("Exclusions: tiers and prior-month ADV are caller-declared — the node performs no LULD Plan lookup and no effective-transaction-reporting-plan lookup (91 FR 60174 defines the ADV denominator as reported by such a plan); a stock with no declared prior-month ADV is reported INDETERMINATE rather than given an assumed ADV; aggregation covers only the declared tsv_id and affiliated_tsv_ids; the node never looks up LULD trading halts. This is an evidence artifact only: it never states or implies that the venue is, or is not, compliant.")]
const OBL1: seq<int> := U("Volume ladder (91 FR 60175): after the first time a TSV exceeds the volume threshold in a given Tokenized NMS Stock, each subsequent exceedance requires the TSV to immediately pause trading in that stock for three months, and affiliated TSVs must accordingly pause trading in the same stock (fn. 75). The first exceedance itself required no action beyond not exceeding the thresholds going forward.")
const OBL2: seq<int> := U("Pause record (91 FR 60175-76): each time the TSV has paused trading in a Tokenized NMS Stock in connection with the volume threshold — TSV-initiated or pursuant to the condition — it must immediately notify its TSV Participants through any regular means of communication and amend its public Notice within five business days.")
const OBL3: seq<int> := U("Symbol caps (91 FR 60174): Tier 1 Tokenized NMS Stock traded on a TSV cannot exceed 75 symbols and 0.25 percent of the prior month’s average daily share volume; Tier 2 cannot exceed 250 symbols and 2.5 percent. Volume and symbol counts are aggregated across the TSV and its affiliated TSVs.")
const OBL4: seq<int> := U("Symbol-count breach consequence (91 FR 60175, fn. 74): the stepped-compliance first-breach pass applies only to the volume limitations, not to the limitations on the number of symbols — a TSV that exceeds the symbol number thresholds would not meet the conditions of the TSV Exemption. The order states no pause for a symbol-count exceedance, so this node reports it and imposes none.")
const TRIGGER: seq<int> := U("subsequent volume breach — the TSV must immediately pause trading in this Tokenized NMS Stock for three months, affiliated TSVs included (91 FR 60175 and fn. 75)")
const PAUSE_OBL: seq<seq<int>> := [U("Immediately notify TSV Participants of the pause in trading through any regular means of communication (91 FR 60175-76)."), U("Amend the TSV’s public Notice within five business days of the pause (91 FR 60175-76).")]
const NOTE: seq<int> := U("Evidence replay only: breaches, pause windows and the obligations the order states, computed over caller-supplied data. It never states that the venue is compliant.")
// ---- art-707 model ----
function G(x: Opt<J>, k: seq<int>): Opt<J> { var v := Get(x, k); if v == Some(JNull) then None else v }
predicate NonBlank(v: Opt<J>) { v.Some? && v.v.JStr? && |Trim(v.v.s)| > 0 }
function HexD(d: int): int { if d < 10 then 48 + d else 87 + d }
function Hex4(c: int): seq<int> { [HexD((c / 4096) % 16), HexD((c / 256) % 16), HexD((c / 16) % 16), HexD(c % 16)] }
function EscAt(s: seq<int>, i: nat): seq<int> requires i < |s| {
  var c := s[i];
  if c == 34 then [92, 34] else if c == 92 then [92, 92] else if c == 8 then [92, 98] else if c == 12 then [92, 102]
  else if c == 10 then [92, 110] else if c == 13 then [92, 114] else if c == 9 then [92, 116]
  else if 0 <= c < 32 then [92, 117] + Hex4(c)
  else if 0xD800 <= c <= 0xDBFF && !(i + 1 < |s| && 0xDC00 <= s[i + 1] <= 0xDFFF) then [92, 117] + Hex4(c)
  else if 0xDC00 <= c <= 0xDFFF && !(i > 0 && 0xD800 <= s[i - 1] <= 0xDBFF) then [92, 117] + Hex4(c)
  else [c]
}
function EscFrom(s: seq<int>, i: nat): seq<int> decreases |s| - i { if i >= |s| then [] else EscAt(s, i) + EscFrom(s, i + 1) }
function Quote(s: seq<int>): seq<int> { [34] + EscFrom(s, 0) + [34] }
// JSON.stringify of a JSON value (numbers by String(), as JSON.stringify writes finite numbers)
function Js(x: J, NS: NumS): seq<int> decreases x, 1 {
  match x
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(r) => NumText(r, NS)
  case JStr(s) => Quote(s)
  case JArr(a) => [91] + JsA(a, NS) + [93]
  case JObj(o) => [123] + JsO(o, NS) + [125]
}
function JsA(a: seq<J>, NS: NumS): seq<int> decreases a, 0 { if |a| == 0 then [] else Js(a[0], NS) + (if |a| > 1 then [44] else []) + JsA(a[1..], NS) }
function JsO(o: seq<(seq<int>, J)>, NS: NumS): seq<int> decreases o, 0 {
  if |o| == 0 then [] else var p := o[0]; assert p in o; assert p.1 < p; Quote(p.0) + [58] + Js(p.1, NS) + (if |o| > 1 then [44] else []) + JsO(o[1..], NS)
}
function Fmt(v: Opt<J>, NS: NumS): seq<int> { if v.None? then U("null") else Js(v.v, NS) }
// dates
predicate Dg(c: int) { 48 <= c <= 57 }
predicate Shape(s: seq<int>) { |s| == 10 && Dg(s[0]) && Dg(s[1]) && Dg(s[2]) && Dg(s[3]) && s[4] == 45 && Dg(s[5]) && Dg(s[6]) && s[7] == 45 && Dg(s[8]) && Dg(s[9]) }
function Yr(s: seq<int>): int requires Shape(s) { 1000 * (s[0] - 48) + 100 * (s[1] - 48) + 10 * (s[2] - 48) + s[3] - 48 }
function Mo(s: seq<int>): int requires Shape(s) { 10 * (s[5] - 48) + s[6] - 48 }
function Dd(s: seq<int>): int requires Shape(s) { 10 * (s[8] - 48) + s[9] - 48 }
// Date.UTC reads a year 0-99 as 1900-1999
function JsYear(y: int): int { if 0 <= y <= 99 then 1900 + y else y }
predicate Leap(y: int) { (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }
function DIM(y: int, m: int): int { if m == 2 then (if Leap(JsYear(y)) then 29 else 28) else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31 }
predicate RealDate(v: Opt<J>) { v.Some? && v.v.JStr? && Shape(v.v.s) && 1 <= Mo(v.v.s) <= 12 && 1 <= Dd(v.v.s) <= DIM(Yr(v.v.s), Mo(v.v.s)) }
function Pad2(n: nat): seq<int> { if n < 10 then [48, 48 + n] else Digits(n) }
function Min(a: int, b: int): int { if a < b then a else b }
function AddM3(s: seq<int>): seq<int> {
  if !Shape(s) then s else
  var total := Yr(s) * 12 + (Mo(s) - 1) + 3; var ny := total / 12; var nm := total % 12;
  Digits(ny) + [45] + Pad2(nm + 1) + [45] + Pad2(Min(Dd(s), DIM(ny, nm + 1)))
}
predicate SLt(a: seq<int>, b: seq<int>) decreases |a| { if |a| == 0 then |b| > 0 else if |b| == 0 then false else if a[0] != b[0] then a[0] < b[0] else SLt(a[1..], b[1..]) }
function Ins(x: seq<int>, s: seq<seq<int>>): seq<seq<int>> decreases |s| { if |s| == 0 then [x] else if SLt(s[0], x) || s[0] == x then [s[0]] + Ins(x, s[1..]) else [x] + s }
function Sort(xs: seq<seq<int>>): seq<seq<int>> decreases |xs| { if |xs| == 0 then [] else Ins(xs[|xs| - 1], Sort(xs[..|xs| - 1])) }
function Dist<T(==)>(xs: seq<T>): seq<T> decreases |xs| { if |xs| == 0 then [] else var r := Dist(xs[..|xs| - 1]); if xs[|xs| - 1] in r then r else r + [xs[|xs| - 1]] }
predicate IsIntN(v: Opt<J>) { v.Some? && v.v.JNum? && v.v.r.Floor as real == v.v.r }
function Lower(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i] + 32 else s[i]) }

datatype Stock = Stock(sym: seq<int>, tier: seq<int>, adv: Opt<int>)
datatype VRow = VRow(tsv: seq<int>, sym: seq<int>, date: seq<int>, shares: int)
datatype SD = SD(date: seq<int>, sym: seq<int>)
datatype Ref = Ref(code: seq<int>, detail: seq<int>)
datatype R<T> = Err(e: Ref) | Fine(v: T)
const TIER1: seq<int> := U("tier_1")
const TIER2: seq<int> := U("tier_2")
function Bps(t: seq<int>): int { if t == TIER1 then 25 else 250 }
function SymCap(t: seq<int>): int { if t == TIER1 then 75 else 250 }
function At(pre: string, i: nat, post: string): seq<int> { U(pre) + Digits(i) + U(post) }
// one row of an input list
function Row(a: seq<J>, i: nat): Opt<J> requires i < |a| { Some(a[i]) }
function Str(v: Opt<J>): seq<int> { if v.Some? && v.v.JStr? then v.v.s else [] }
function Arr(v: Opt<J>): seq<J> { if v.Some? && v.v.JArr? then v.v.a else [] }
function Whole(v: Opt<J>): int { if v.Some? && v.v.JNum? then v.v.r.Floor else 0 }
function SStock(a: seq<J>, k: int): Stock requires 0 <= k < |a| {
  var r := Some(a[k]); var adv := G(r, U("prior_month_adv_shares"));
  Stock(Str(G(r, U("symbol"))), Str(G(r, U("tier"))), if IsIntN(adv) then Some(adv.v.r.Floor) else None)
}
function SVRow(a: seq<J>, k: int): VRow requires 0 <= k < |a| { var r := Some(a[k]); VRow(Str(G(r, U("tsv_id"))), Str(G(r, U("symbol"))), Str(G(r, U("date"))), Whole(G(r, U("shares")))) }
function SDRow(a: seq<J>, k: int): SD requires 0 <= k < |a| { var r := Some(a[k]); SD(Str(G(r, U("date"))), Str(G(r, U("symbol")))) }
function SStocks(a: seq<J>): seq<Stock> { seq(|a|, k requires 0 <= k < |a| => SStock(a, k)) }
function SVRows(a: seq<J>): seq<VRow> { seq(|a|, k requires 0 <= k < |a| => SVRow(a, k)) }
function SDRows(a: seq<J>): seq<SD> { seq(|a|, k requires 0 <= k < |a| => SDRow(a, k)) }

// the refusal a row gives, if any (prev: the rows before it)
function StockErr(a: seq<J>, i: nat, prev: seq<Stock>, NS: NumS): Opt<Ref> requires i < |a| {
  var s := Row(a, i); var sym := G(s, U("symbol"));
  if !NonBlank(sym) then Some(Ref(U("STOCK_SYMBOL_REQUIRED"), At("stocks[", i, "].symbol must be a non-empty string; got ") + Fmt(sym, NS) + U(".")))
  else if exists k :: 0 <= k < |prev| && prev[k].sym == sym.v.s then Some(Ref(U("STOCK_SYMBOL_DUPLICATED"), At("stocks[", i, "] repeats symbol ") + sym.v.s + U("; each symbol must be declared once.")))
  else
    var t := G(s, U("tier"));
    if !(t == Some(JStr(TIER1)) || t == Some(JStr(TIER2))) then Some(Ref(U("STOCK_TIER_INVALID"), At("stocks[", i, "] (") + sym.v.s + U(") tier must be one of \"tier_1\" or \"tier_2\" (caller-declared, no LULD lookup); got ") + Fmt(t, NS) + U(".")))
    else
      var adv := G(s, U("prior_month_adv_shares"));
      if adv.Some? && !IsIntN(adv) then Some(Ref(U("STOCK_ADV_INVALID"), At("stocks[", i, "] (") + sym.v.s + U(") prior_month_adv_shares, when present, must be an integer share count; got ") + Fmt(adv, NS) + U(". Pass null or omit it to have the stock reported INDETERMINATE.")))
      else if adv.Some? && adv.v.r <= 0.0 then Some(Ref(U("STOCK_ADV_NOT_POSITIVE"), At("stocks[", i, "] (") + sym.v.s + U(") prior_month_adv_shares must be a positive integer when present; got ") + NumText(adv.v.r, NS) + U(".")))
      else None
}
function Stocks(a: seq<J>, i: nat, acc: seq<Stock>, NS: NumS): R<seq<Stock>> decreases |a| - i {
  if i >= |a| then Fine(acc) else var e := StockErr(a, i, acc, NS); if e.Some? then Err(e.v) else Stocks(a, i + 1, acc + [SStock(a, i)], NS)
}
predicate Declared(st: seq<Stock>, v: Opt<J>) { v.Some? && v.v.JStr? && exists k :: 0 <= k < |st| && st[k].sym == v.v.s }
predicate InGroup(g: seq<seq<int>>, v: Opt<J>) { v.Some? && v.v.JStr? && v.v.s in g }
function TierOf(st: seq<Stock>, s: seq<int>): seq<int> decreases |st| { if |st| == 0 then [] else if st[0].sym == s then st[0].tier else TierOf(st[1..], s) }

function VolErr(a: seq<J>, i: nat, g: seq<seq<int>>, st: seq<Stock>, prev: seq<VRow>, NS: NumS): Opt<Ref> requires i < |a| {
  var r := Row(a, i); var d := G(r, U("date")); var t := G(r, U("tsv_id")); var y := G(r, U("symbol")); var sh := G(r, U("shares"));
  if !RealDate(d) then Some(Ref(U("VOLUME_DATE_INVALID"), At("daily_volume[", i, "].date must be a YYYY-MM-DD date; got ") + Fmt(d, NS) + U(".")))
  else if !InGroup(g, t) then Some(Ref(U("VOLUME_TSV_UNKNOWN"), At("daily_volume[", i, "].tsv_id (") + Fmt(t, NS) + U(") is neither tsv_id nor a member of affiliated_tsv_ids; this node aggregates only the declared group.")))
  else if !Declared(st, y) then Some(Ref(U("VOLUME_SYMBOL_UNDECLARED"), At("daily_volume[", i, "] references symbol ") + Fmt(y, NS) + U(", which is not declared in stocks[]; declare every symbol before replaying its volume.")))
  else if !IsIntN(sh) || sh.v.r < 0.0 then Some(Ref(U("VOLUME_SHARES_INVALID"), At("daily_volume[", i, "].shares must be a non-negative integer share count; got ") + Fmt(sh, NS) + U(".")))
  else if exists k :: 0 <= k < |prev| && prev[k].tsv == t.v.s && prev[k].sym == y.v.s && prev[k].date == d.v.s then
    Some(Ref(U("VOLUME_ENTRY_DUPLICATED"), At("daily_volume[", i, "] repeats (tsv_id, date, symbol) (") + t.v.s + U(", ") + d.v.s + U(", ") + y.v.s + U("); submit one row per venue per day per symbol — rows for the venue and its affiliates are aggregated.")))
  else None
}
function Vols(a: seq<J>, i: nat, g: seq<seq<int>>, st: seq<Stock>, acc: seq<VRow>, NS: NumS): R<seq<VRow>> decreases |a| - i {
  if i >= |a| then Fine(acc) else var e := VolErr(a, i, g, st, acc, NS); if e.Some? then Err(e.v) else Vols(a, i + 1, g, st, acc + [SVRow(a, i)], NS)
}
function TrErr(a: seq<J>, i: nat, g: seq<seq<int>>, st: seq<Stock>, NS: NumS): Opt<Ref> requires i < |a| {
  var r := Row(a, i); var d := G(r, U("date")); var t := G(r, U("tsv_id")); var y := G(r, U("symbol"));
  if !RealDate(d) then Some(Ref(U("SYMBOL_DAY_DATE_INVALID"), At("symbols_traded[", i, "].date must be a YYYY-MM-DD date; got ") + Fmt(d, NS) + U(".")))
  else if !InGroup(g, t) then Some(Ref(U("SYMBOL_DAY_TSV_UNKNOWN"), At("symbols_traded[", i, "].tsv_id (") + Fmt(t, NS) + U(") is neither tsv_id nor a member of affiliated_tsv_ids.")))
  else if !Declared(st, y) then Some(Ref(U("SYMBOL_DAY_SYMBOL_UNDECLARED"), At("symbols_traded[", i, "] references symbol ") + Fmt(y, NS) + U(", which is not declared in stocks[].")))
  else None
}
function SymTr(a: seq<J>, i: nat, g: seq<seq<int>>, st: seq<Stock>, acc: seq<SD>, NS: NumS): R<seq<SD>> decreases |a| - i {
  if i >= |a| then Fine(acc) else var e := TrErr(a, i, g, st, NS); if e.Some? then Err(e.v) else SymTr(a, i + 1, g, st, acc + [SDRow(a, i)], NS)
}
function PrErr(a: seq<J>, i: nat, st: seq<Stock>, NS: NumS): Opt<Ref> requires i < |a| {
  var r := Row(a, i); var d := G(r, U("date")); var y := G(r, U("symbol"));
  if !RealDate(d) then Some(Ref(U("PRIOR_BREACH_DATE_INVALID"), At("prior_breaches[", i, "].date must be a YYYY-MM-DD date; got ") + Fmt(d, NS) + U(".")))
  else if !Declared(st, y) then Some(Ref(U("PRIOR_BREACH_SYMBOL_UNDECLARED"), At("prior_breaches[", i, "] references symbol ") + Fmt(y, NS) + U(", which is not declared in stocks[].")))
  else None
}
function Priors(a: seq<J>, i: nat, st: seq<Stock>, acc: seq<SD>, NS: NumS): R<seq<SD>> decreases |a| - i {
  if i >= |a| then Fine(acc) else var e := PrErr(a, i, st, NS); if e.Some? then Err(e.v) else Priors(a, i + 1, st, acc + [SDRow(a, i)], NS)
}
predicate AllNonBlank(a: seq<J>) { forall k :: 0 <= k < |a| ==> NonBlank(Some(a[k])) }
function Strs(a: seq<J>): seq<seq<int>> { seq(|a|, k requires 0 <= k < |a| => if a[k].JStr? then a[k].s else []) }

datatype Day = Day(date: seq<int>, vol: int, cap: Opt<int>, breached: bool)
datatype Win = Win(start: seq<int>, resume: seq<int>)
datatype PS = PS(sym: seq<int>, tier: seq<int>, adv: Opt<int>, bps: int, cap: Opt<int>, daily: seq<Day>, breaches: seq<seq<int>>, priors: seq<seq<int>>, count: int, pass: bool, wins: seq<Win>, status: seq<int>)
datatype SC = SC(date: seq<int>, tier: seq<int>, distinct: int, cap: int, breached: bool)
datatype Out = Refused(r: Ref) | Ok(tsv: seq<int>, aff: seq<J>, asOf: seq<int>, per: seq<PS>, sc: seq<SC>, obl: seq<seq<int>>)

function VolSum(v: seq<VRow>, s: seq<int>, d: seq<int>): int decreases |v| { if |v| == 0 then 0 else (if v[0].sym == s && v[0].date == d then v[0].shares else 0) + VolSum(v[1..], s, d) }
predicate HasVol(v: seq<VRow>, s: seq<int>, d: seq<int>) { exists k :: 0 <= k < |v| && v[k].sym == s && v[k].date == d }
function Dates(v: seq<VRow>): seq<seq<int>> { Sort(Dist(seq(|v|, k requires 0 <= k < |v| => v[k].date))) }
function DailyOf(v: seq<VRow>, ds: seq<seq<int>>, s: seq<int>, cap: Opt<int>): seq<Day> decreases |ds| {
  if |ds| == 0 then [] else (if HasVol(v, s, ds[0]) then [Day(ds[0], VolSum(v, s, ds[0]), cap, cap.Some? && VolSum(v, s, ds[0]) > cap.v)] else []) + DailyOf(v, ds[1..], s, cap)
}
function BreachD(ds: seq<Day>): seq<seq<int>> decreases |ds| { if |ds| == 0 then [] else (if ds[0].breached then [ds[0].date] else []) + BreachD(ds[1..]) }
function PriorOf(p: seq<SD>, s: seq<int>): seq<seq<int>> decreases |p| { if |p| == 0 then [] else (if p[0].sym == s then [p[0].date] else []) + PriorOf(p[1..], s) }
function WinsOf(b: seq<seq<int>>, first: seq<int>): seq<Win> decreases |b| {
  if |b| == 0 then [] else (if SLt(first, b[0]) then [Win(b[0], AddM3(b[0]))] else []) + WinsOf(b[1..], first)
}
predicate InW(w: Win, asOf: seq<int>) { !SLt(asOf, w.start) && SLt(asOf, w.resume) }
function Until(w: seq<Win>, asOf: seq<int>, pu: Opt<seq<int>>): Opt<seq<int>> decreases |w| {
  if |w| == 0 then pu
  else Until(w[1..], asOf, if InW(w[0], asOf) && (pu.None? || SLt(pu.v, w[0].resume)) then Some(w[0].resume) else pu)
}
function PerStock(st: Stock, v: seq<VRow>, ds: seq<seq<int>>, p: seq<SD>, asOf: seq<int>): PS {
  var bps := Bps(st.tier);
  var cap: Opt<int> := if st.adv.None? then None else Some((st.adv.v * bps) / 10000);
  var daily := DailyOf(v, ds, st.sym, cap);
  var b := BreachD(daily);
  var pr := Sort(PriorOf(p, st.sym));
  var first: Opt<seq<int>> := if |pr| > 0 then Some(pr[0]) else if |b| > 0 then Some(b[0]) else None;
  var wins := if first.None? then [] else WinsOf(b, first.v);
  var pu := Until(wins, asOf, None);
  var status := if cap.None? then U("INDETERMINATE") else if pu.None? then U("TRADING") else U("PAUSED_UNTIL ") + pu.v;
  PS(st.sym, st.tier, st.adv, bps, cap, daily, b, pr, |pr| + |b|, first.Some?, wins, status)
}
function Per(st: seq<Stock>, v: seq<VRow>, ds: seq<seq<int>>, p: seq<SD>, asOf: seq<int>): seq<PS> {
  seq(|st|, k requires 0 <= k < |st| => PerStock(st[k], v, ds, p, asOf))
}
function SDsOf(e: seq<SD>, st: seq<Stock>, t: seq<int>): seq<SD> decreases |e| { if |e| == 0 then [] else (if TierOf(st, e[0].sym) == t then [e[0]] else []) + SDsOf(e[1..], st, t) }
function DatesOf(e: seq<SD>): seq<seq<int>> { seq(|e|, k requires 0 <= k < |e| => e[k].date) }
function SymsOn(e: seq<SD>, d: seq<int>): seq<seq<int>> decreases |e| { if |e| == 0 then [] else (if e[0].date == d then [e[0].sym] else []) + SymsOn(e[1..], d) }
function SCTier(e: seq<SD>, st: seq<Stock>, t: seq<int>): seq<SC> {
  var et := SDsOf(e, st, t); var ds := Sort(Dist(DatesOf(et)));
  seq(|ds|, k requires 0 <= k < |ds| => SC(ds[k], t, |Dist(SymsOn(et, ds[k]))|, SymCap(t), |Dist(SymsOn(et, ds[k]))| > SymCap(t)))
}
predicate AnyWin(ps: seq<PS>) { exists k :: 0 <= k < |ps| && ps[k].wins != [] }
predicate AnySC(sc: seq<SC>) { exists k :: 0 <= k < |sc| && sc[k].breached }
function Derived(v: seq<VRow>): seq<SD> { seq(|v|, k requires 0 <= k < |v| => SD(v[k].date, v[k].sym)) }

opaque function Compute(pp: Opt<J>, NS: NumS): Out {
  var tsv := G(pp, U("tsv_id"));
  if !NonBlank(tsv) then Refused(Ref(U("TSV_ID_REQUIRED"), U("tsv_id must be a non-empty string naming the venue being replayed; got ") + Fmt(tsv, NS) + U(".")))
  else
  var asOf := G(pp, U("as_of_date"));
  if !RealDate(asOf) then Refused(Ref(U("AS_OF_DATE_INVALID"), U("as_of_date must be a YYYY-MM-DD date; got ") + Fmt(asOf, NS) + U(".")))
  else
  var af := G(pp, U("affiliated_tsv_ids"));
  if af.Some? && !(af.v.JArr? && AllNonBlank(af.v.a)) then Refused(Ref(U("AFFILIATED_TSV_IDS_INVALID"), U("affiliated_tsv_ids, when present, must be an array of non-empty strings; got ") + Fmt(af, NS) + U(".")))
  else
  var aff := Strs(Arr(af));
  if tsv.v.s in aff then Refused(Ref(U("AFFILIATE_EQUALS_TSV"), U("affiliated_tsv_ids must not repeat the venue’s own tsv_id (") + tsv.v.s + U("); the venue’s volume is already included.")))
  else
  var g := [tsv.v.s] + aff;
  var sv := G(pp, U("stocks"));
  if !(sv.Some? && sv.v.JArr?) then Refused(Ref(U("STOCKS_REQUIRED"), U("stocks must be an array of { symbol, tier, prior_month_adv_shares }; got ") + Fmt(sv, NS) + U(".")))
  else
  var sr := Stocks(sv.v.a, 0, [], NS);
  if sr.Err? then Refused(sr.e) else
  var st := sr.v;
  var dv := G(pp, U("daily_volume"));
  if dv.Some? && !dv.v.JArr? then Refused(Ref(U("DAILY_VOLUME_INVALID"), U("daily_volume, when present, must be an array of { date, tsv_id, symbol, shares }; got ") + Fmt(dv, NS) + U(".")))
  else
  var vr := Vols(Arr(dv), 0, g, st, [], NS);
  if vr.Err? then Refused(vr.e) else
  var v := vr.v;
  var tv := G(pp, U("symbols_traded"));
  if tv.Some? && !tv.v.JArr? then Refused(Ref(U("SYMBOLS_TRADED_INVALID"), U("symbols_traded, when present, must be an array of { date, tsv_id, symbol }; got ") + Fmt(tv, NS) + U(".")))
  else
  var tr := if tv.None? then Fine(Derived(v)) else SymTr(tv.v.a, 0, g, st, [], NS);
  if tr.Err? then Refused(tr.e) else
  var pv := G(pp, U("prior_breaches"));
  if pv.Some? && !pv.v.JArr? then Refused(Ref(U("PRIOR_BREACHES_INVALID"), U("prior_breaches, when present, must be an array of { symbol, date }; got ") + Fmt(pv, NS) + U(".")))
  else
  var prr := Priors(Arr(pv), 0, st, [], NS);
  if prr.Err? then Refused(prr.e) else
  var per := Per(st, v, Dates(v), prr.v, asOf.v.s);
  var sc := SCTier(tr.v, st, TIER1) + SCTier(tr.v, st, TIER2);
  var obl := (if AnyWin(per) then [OBL1, OBL2] else []) + (if AnySC(sc) then [OBL3, OBL4] else []);
  Ok(tsv.v.s, Arr(af), asOf.v.s, per, sc, obl)
}

// ---- specification helpers: the input lists read row by row ----
function SA(pp: Opt<J>): seq<J> { Arr(G(pp, U("stocks"))) }
function SSt(pp: Opt<J>): seq<Stock> { SStocks(SA(pp)) }
function SV(pp: Opt<J>): seq<VRow> { SVRows(Arr(G(pp, U("daily_volume")))) }
function STr(pp: Opt<J>): seq<SD> { if G(pp, U("symbols_traded")).None? then Derived(SV(pp)) else SDRows(Arr(G(pp, U("symbols_traded")))) }
function SPr(pp: Opt<J>): seq<SD> { SDRows(Arr(G(pp, U("prior_breaches")))) }
function SGroup(pp: Opt<J>): seq<seq<int>> { [Str(G(pp, U("tsv_id")))] + Strs(Arr(G(pp, U("affiliated_tsv_ids")))) }
// the refusal of the first row that fails, rows read in order
function FirstStock(a: seq<J>, i: nat, NS: NumS): Opt<Ref> decreases |a| - i { if i >= |a| then None else var e := StockErr(a, i, SStocks(a)[..i], NS); if e.Some? then e else FirstStock(a, i + 1, NS) }
function FirstVol(a: seq<J>, i: nat, g: seq<seq<int>>, st: seq<Stock>, NS: NumS): Opt<Ref> decreases |a| - i { if i >= |a| then None else var e := VolErr(a, i, g, st, SVRows(a)[..i], NS); if e.Some? then e else FirstVol(a, i + 1, g, st, NS) }
function FirstTr(a: seq<J>, i: nat, g: seq<seq<int>>, st: seq<Stock>, NS: NumS): Opt<Ref> decreases |a| - i { if i >= |a| then None else var e := TrErr(a, i, g, st, NS); if e.Some? then e else FirstTr(a, i + 1, g, st, NS) }
function FirstPr(a: seq<J>, i: nat, st: seq<Stock>, NS: NumS): Opt<Ref> decreases |a| - i { if i >= |a| then None else var e := PrErr(a, i, st, NS); if e.Some? then e else FirstPr(a, i + 1, st, NS) }

lemma LStocks(a: seq<J>, i: nat, acc: seq<Stock>, NS: NumS) requires i <= |a| && acc == SStocks(a)[..i]
  ensures Stocks(a, i, acc, NS) == (if FirstStock(a, i, NS).Some? then Err(FirstStock(a, i, NS).v) else Fine(SStocks(a))) decreases |a| - i
{ if i < |a| { if StockErr(a, i, acc, NS).None? { assert acc + [SStock(a, i)] == SStocks(a)[..i + 1]; LStocks(a, i + 1, acc + [SStock(a, i)], NS); } } else { assert SStocks(a)[..i] == SStocks(a); } }
lemma LVols(a: seq<J>, i: nat, g: seq<seq<int>>, st: seq<Stock>, acc: seq<VRow>, NS: NumS) requires i <= |a| && acc == SVRows(a)[..i]
  ensures Vols(a, i, g, st, acc, NS) == (if FirstVol(a, i, g, st, NS).Some? then Err(FirstVol(a, i, g, st, NS).v) else Fine(SVRows(a))) decreases |a| - i
{ if i < |a| { if VolErr(a, i, g, st, acc, NS).None? { assert acc + [SVRow(a, i)] == SVRows(a)[..i + 1]; LVols(a, i + 1, g, st, acc + [SVRow(a, i)], NS); } } else { assert SVRows(a)[..i] == SVRows(a); } }
lemma LTr(a: seq<J>, i: nat, g: seq<seq<int>>, st: seq<Stock>, acc: seq<SD>, NS: NumS) requires i <= |a| && acc == SDRows(a)[..i]
  ensures SymTr(a, i, g, st, acc, NS) == (if FirstTr(a, i, g, st, NS).Some? then Err(FirstTr(a, i, g, st, NS).v) else Fine(SDRows(a))) decreases |a| - i
{ if i < |a| { if TrErr(a, i, g, st, NS).None? { assert acc + [SDRow(a, i)] == SDRows(a)[..i + 1]; LTr(a, i + 1, g, st, acc + [SDRow(a, i)], NS); } } else { assert SDRows(a)[..i] == SDRows(a); } }
lemma LPr(a: seq<J>, i: nat, st: seq<Stock>, acc: seq<SD>, NS: NumS) requires i <= |a| && acc == SDRows(a)[..i]
  ensures Priors(a, i, st, acc, NS) == (if FirstPr(a, i, st, NS).Some? then Err(FirstPr(a, i, st, NS).v) else Fine(SDRows(a))) decreases |a| - i
{ if i < |a| { if PrErr(a, i, st, NS).None? { assert acc + [SDRow(a, i)] == SDRows(a)[..i + 1]; LPr(a, i + 1, st, acc + [SDRow(a, i)], NS); } } else { assert SDRows(a)[..i] == SDRows(a); } }

// ---- text order ----
lemma LIrr(a: seq<int>) ensures !SLt(a, a) decreases |a| { if |a| > 0 { LIrr(a[1..]); } }
lemma LTrans(a: seq<int>, b: seq<int>, c: seq<int>) requires SLt(a, b) && SLt(b, c) ensures SLt(a, c) decreases |a| {
  if |a| > 0 && |b| > 0 && |c| > 0 && a[0] == b[0] && b[0] == c[0] { LTrans(a[1..], b[1..], c[1..]); }
}
lemma LTot(a: seq<int>, b: seq<int>) requires a != b ensures SLt(a, b) || SLt(b, a) decreases |a| {
  if |a| > 0 && |b| > 0 && a[0] == b[0] { assert a == [a[0]] + a[1..] && b == [b[0]] + b[1..]; LTot(a[1..], b[1..]); }
}
lemma LAsym(a: seq<int>, b: seq<int>) requires SLt(a, b) ensures !SLt(b, a) { if SLt(b, a) { LTrans(a, b, a); LIrr(a); } }
lemma LLe(a: seq<int>, b: seq<int>, c: seq<int>) requires !SLt(b, a) && !SLt(c, b) ensures !SLt(c, a) {
  if SLt(c, a) { if a == b { } else { LTot(a, b); LTrans(c, a, b); } }
}
predicate Sorted(s: seq<seq<int>>) { forall i, j :: 0 <= i < j < |s| ==> !SLt(s[j], s[i]) }
predicate Strict(s: seq<seq<int>>) { forall i, j :: 0 <= i < j < |s| ==> SLt(s[i], s[j]) }
predicate NoDup<T(==)>(s: seq<T>) { forall i, j :: 0 <= i < j < |s| ==> s[i] != s[j] }
lemma LCons(a: seq<int>, r: seq<seq<int>>) requires Sorted(r) && forall y :: y in r ==> !SLt(y, a) ensures Sorted([a] + r) {
  forall i, j | 0 <= i < j < |[a] + r| ensures !SLt(([a] + r)[j], ([a] + r)[i]) { if i == 0 { assert ([a] + r)[j] == r[j - 1]; } else { assert ([a] + r)[j] == r[j - 1] && ([a] + r)[i] == r[i - 1]; } }
}
lemma LConsS(a: seq<int>, r: seq<seq<int>>) requires Strict(r) && forall y :: y in r ==> SLt(a, y) ensures Strict([a] + r) {
  forall i, j | 0 <= i < j < |[a] + r| ensures SLt(([a] + r)[i], ([a] + r)[j]) { if i == 0 { assert ([a] + r)[j] == r[j - 1]; } else { assert ([a] + r)[j] == r[j - 1] && ([a] + r)[i] == r[i - 1]; } }
}
lemma LIns(x: seq<int>, s: seq<seq<int>>) requires Sorted(s) ensures Sorted(Ins(x, s)) && multiset(Ins(x, s)) == multiset(s) + multiset{x} decreases |s| {
  if |s| > 0 {
    assert s == [s[0]] + s[1..];
    if SLt(s[0], x) || s[0] == x {
      LIns(x, s[1..]); var r := Ins(x, s[1..]);
      forall y | y in r ensures !SLt(y, s[0]) {
        assert y in multiset(r); if y == x { if SLt(x, s[0]) { if s[0] == x { LIrr(x); } else { LAsym(x, s[0]); } } } else { assert y in s[1..]; var m :| 0 <= m < |s[1..]| && s[1..][m] == y; assert s[m + 1] == y; }
      }
      LCons(s[0], r);
    } else {
      forall y | y in s ensures !SLt(y, x) { var m :| 0 <= m < |s| && s[m] == y; if m > 0 { LLe(x, s[0], y); } }
      LCons(x, s);
    }
  }
}
lemma LInsS(x: seq<int>, s: seq<seq<int>>) requires Strict(s) && x !in s ensures Strict(Ins(x, s)) && forall y :: y in Ins(x, s) <==> y == x || y in s decreases |s| {
  if |s| > 0 {
    assert s == [s[0]] + s[1..];
    if SLt(s[0], x) || s[0] == x {
      LInsS(x, s[1..]); var r := Ins(x, s[1..]);
      forall y | y in r ensures SLt(s[0], y) { if y != x { var m :| 0 <= m < |s[1..]| && s[1..][m] == y; assert s[m + 1] == y; } }
      LConsS(s[0], r);
    } else {
      LTot(x, s[0]);
      forall y | y in s ensures SLt(x, y) { var m :| 0 <= m < |s| && s[m] == y; if m > 0 { LTrans(x, s[0], y); } }
      LConsS(x, s);
    }
  }
}
lemma LSort(xs: seq<seq<int>>) ensures Sorted(Sort(xs)) && multiset(Sort(xs)) == multiset(xs) decreases |xs| {
  if |xs| > 0 { var p := xs[..|xs| - 1]; LSort(p); LIns(xs[|xs| - 1], Sort(p)); assert xs == p + [xs[|xs| - 1]]; }
}
lemma LSortS(xs: seq<seq<int>>) requires NoDup(xs) ensures Strict(Sort(xs)) && forall y :: y in Sort(xs) <==> y in xs decreases |xs| {
  if |xs| > 0 { var p := xs[..|xs| - 1]; assert NoDup(p); LSortS(p); assert xs == p + [xs[|xs| - 1]]; assert xs[|xs| - 1] !in p; LInsS(xs[|xs| - 1], Sort(p)); }
}
lemma LDist<T>(xs: seq<T>) ensures NoDup(Dist(xs)) && forall y :: y in Dist(xs) <==> y in xs decreases |xs| {
  if |xs| > 0 { var p := xs[..|xs| - 1]; LDist(p); assert xs == p + [xs[|xs| - 1]]; }
}
lemma LCardNoDup(s: seq<seq<int>>) requires NoDup(s) ensures |set y | y in s| == |s| decreases |s| {
  if |s| > 0 { var p := s[..|s| - 1]; assert NoDup(p); LCardNoDup(p); assert s == p + [s[|s| - 1]]; assert (set y | y in s) == (set y | y in p) + {s[|s| - 1]}; assert s[|s| - 1] !in p; }
}
lemma LCardDist(xs: seq<seq<int>>) ensures |Dist(xs)| == |set y | y in xs| {
  LDist(xs); LCardNoDup(Dist(xs)); var A := set y | y in Dist(xs); var B := set y | y in xs;
  forall y ensures y in A <==> y in B { assert y in A <==> y in Dist(xs); assert y in B <==> y in xs; }
  assert A == B;
}

// sets named in the properties
ghost function Elems(b: seq<seq<int>>): set<seq<int>> { set d | d in b }
ghost function DayDates(d: seq<Day>): set<seq<int>> { set j | 0 <= j < |d| :: d[j].date }
ghost function VolDates(v: seq<VRow>, s: seq<int>): set<seq<int>> { set r | 0 <= r < |v| && v[r].sym == s :: v[r].date }
ghost function OverDates(v: seq<VRow>, s: seq<int>, cap: Opt<int>): set<seq<int>> { set r | 0 <= r < |v| && v[r].sym == s && cap.Some? && VolSum(v, s, v[r].date) > cap.v :: v[r].date }
ghost function Starts(w: seq<Win>): set<seq<int>> { set j | 0 <= j < |w| :: w[j].start }
ghost function After(b: seq<seq<int>>, f: seq<int>): set<seq<int>> { set d | d in b && SLt(f, d) }
ghost function SymsDay(e: seq<SD>, st: seq<Stock>, t: seq<int>, d: seq<int>): set<seq<int>> { set r | 0 <= r < |e| && e[r].date == d && TierOf(st, e[r].sym) == t :: e[r].sym }
ghost function TierDates(e: seq<SD>, st: seq<Stock>, t: seq<int>): set<seq<int>> { set r | 0 <= r < |e| && TierOf(st, e[r].sym) == t :: e[r].date }
ghost function DayDatesC(c: seq<SC>): set<seq<int>> { set j | 0 <= j < |c| :: c[j].date }
ghost function SCKeys(sc: seq<SC>): set<(seq<int>, seq<int>)> { set j | 0 <= j < |sc| :: (sc[j].tier, sc[j].date) }
ghost function TrKeys(e: seq<SD>, st: seq<Stock>): set<(seq<int>, seq<int>)> { set r | 0 <= r < |e| && (TierOf(st, e[r].sym) == U("tier_1") || TierOf(st, e[r].sym) == U("tier_2")) :: (TierOf(st, e[r].sym), e[r].date) }

// ---- per stock ----
predicate StrictD(d: seq<Day>) { forall i, j :: 0 <= i < j < |d| ==> SLt(d[i].date, d[j].date) }
predicate StrictW(w: seq<Win>) { forall i, j :: 0 <= i < j < |w| ==> SLt(w[i].start, w[j].start) }
lemma LDates(v: seq<VRow>) ensures Strict(Dates(v)) && forall d :: d in Dates(v) <==> exists k :: 0 <= k < |v| && v[k].date == d {
  var xs := seq(|v|, k requires 0 <= k < |v| => v[k].date); LDist(xs); LSortS(Dist(xs));
  forall d ensures d in xs <==> exists k :: 0 <= k < |v| && v[k].date == d { if exists k :: 0 <= k < |v| && v[k].date == d { var k :| 0 <= k < |v| && v[k].date == d; assert xs[k] == d; } }
}
lemma LDaily(v: seq<VRow>, ds: seq<seq<int>>, s: seq<int>, cap: Opt<int>) requires Strict(ds)
  ensures var D := DailyOf(v, ds, s, cap); StrictD(D) && (forall j :: 0 <= j < |D| ==> D[j].vol == VolSum(v, s, D[j].date) && D[j].cap == cap && D[j].breached == (cap.Some? && D[j].vol > cap.v))
  ensures var D := DailyOf(v, ds, s, cap); forall d :: (exists j :: 0 <= j < |D| && D[j].date == d) <==> d in ds && HasVol(v, s, d)
  decreases |ds|
{
  if |ds| > 0 {
    assert ds == [ds[0]] + ds[1..]; assert Strict(ds[1..]); LDaily(v, ds[1..], s, cap); var T := DailyOf(v, ds[1..], s, cap);
    forall d | d in ds && d != ds[0] ensures d in ds[1..] { }
    if HasVol(v, s, ds[0]) {
      var h := Day(ds[0], VolSum(v, s, ds[0]), cap, cap.Some? && VolSum(v, s, ds[0]) > cap.v); var D := [h] + T; assert DailyOf(v, ds, s, cap) == D;
      forall j | 0 < j < |D| ensures SLt(h.date, D[j].date) {
        assert D[j] == T[j - 1]; assert exists jj :: 0 <= jj < |T| && T[jj].date == T[j - 1].date; assert T[j - 1].date in ds[1..];
        var m :| 0 <= m < |ds[1..]| && ds[1..][m] == D[j].date; assert ds[m + 1] == D[j].date;
      }
      forall i, j | 0 <= i < j < |D| ensures SLt(D[i].date, D[j].date) { if i > 0 { assert D[i] == T[i - 1] && D[j] == T[j - 1]; } }
      forall j | 0 <= j < |D| ensures D[j].vol == VolSum(v, s, D[j].date) && D[j].cap == cap && D[j].breached == (cap.Some? && D[j].vol > cap.v) { if j > 0 { assert D[j] == T[j - 1]; } }
      forall d ensures (exists j :: 0 <= j < |D| && D[j].date == d) <==> d in ds && HasVol(v, s, d) {
        if exists j :: 0 <= j < |D| && D[j].date == d { var j :| 0 <= j < |D| && D[j].date == d; if j > 0 { assert D[j] == T[j - 1]; assert exists jj :: 0 <= jj < |T| && T[jj].date == d; } }
        if d in ds && HasVol(v, s, d) { if d == ds[0] { assert D[0].date == d; } else { var j :| 0 <= j < |T| && T[j].date == d; assert D[j + 1].date == d; } }
      }
    } else {
      assert DailyOf(v, ds, s, cap) == T;
      forall d ensures (exists j :: 0 <= j < |T| && T[j].date == d) <==> d in ds && HasVol(v, s, d) { }
    }
  }
}
lemma LBreach(D: seq<Day>) requires StrictD(D) ensures var b := BreachD(D); Strict(b) && forall d :: d in b <==> exists j :: 0 <= j < |D| && D[j].date == d && D[j].breached decreases |D| {
  if |D| > 0 {
    assert D == [D[0]] + D[1..]; var T := D[1..]; assert StrictD(T); LBreach(T); var r := BreachD(T);
    forall d ensures d in r <==> exists j :: 0 <= j < |D| && j > 0 && D[j].date == d && D[j].breached { if d in r { var j :| 0 <= j < |T| && T[j].date == d && T[j].breached; assert D[j + 1] == T[j]; } }
    if D[0].breached { forall y | y in r ensures SLt(D[0].date, y) { var j :| 0 <= j < |D| && j > 0 && D[j].date == y && D[j].breached; } LConsS(D[0].date, r); }
  }
}
lemma LWins(b: seq<seq<int>>, f: seq<int>) requires Strict(b)
  ensures var w := WinsOf(b, f); StrictW(w) && (forall j :: 0 <= j < |w| ==> w[j].resume == AddM3(w[j].start)) && forall d :: (exists j :: 0 <= j < |w| && w[j].start == d) <==> d in b && SLt(f, d)
  decreases |b|
{
  if |b| > 0 {
    assert b == [b[0]] + b[1..]; assert Strict(b[1..]); LWins(b[1..], f); var T := WinsOf(b[1..], f);
    forall d | d in b && d != b[0] ensures d in b[1..] { }
    if SLt(f, b[0]) {
      var w := [Win(b[0], AddM3(b[0]))] + T; assert WinsOf(b, f) == w;
      forall j | 0 < j < |w| ensures SLt(b[0], w[j].start) {
        assert w[j] == T[j - 1]; assert exists jj :: 0 <= jj < |T| && T[jj].start == T[j - 1].start; assert T[j - 1].start in b[1..];
        var m :| 0 <= m < |b[1..]| && b[1..][m] == T[j - 1].start; assert b[m + 1] == w[j].start;
      }
      forall i, j | 0 <= i < j < |w| ensures SLt(w[i].start, w[j].start) { if i > 0 { assert w[i] == T[i - 1] && w[j] == T[j - 1]; } }
      forall j | 0 <= j < |w| ensures w[j].resume == AddM3(w[j].start) { if j > 0 { assert w[j] == T[j - 1]; } }
      forall d ensures (exists j :: 0 <= j < |w| && w[j].start == d) <==> d in b && SLt(f, d) {
        if exists j :: 0 <= j < |w| && w[j].start == d { var j :| 0 <= j < |w| && w[j].start == d; if j > 0 { assert w[j] == T[j - 1]; assert exists jj :: 0 <= jj < |T| && T[jj].start == d; } }
        if d in b && SLt(f, d) { if d == b[0] { assert w[0].start == d; } else { var j :| 0 <= j < |T| && T[j].start == d; assert w[j + 1].start == d; } }
      }
    } else {
      assert WinsOf(b, f) == T;
      forall d ensures (exists j :: 0 <= j < |T| && T[j].start == d) <==> d in b && SLt(f, d) { }
    }
  }
}
lemma LUntil(w: seq<Win>, asOf: seq<int>, pu: Opt<seq<int>>)
  ensures var r := Until(w, asOf, pu); (r.None? <==> pu.None? && forall j :: 0 <= j < |w| ==> !InW(w[j], asOf))
  ensures var r := Until(w, asOf, pu); r.Some? ==> ((pu.Some? && r.v == pu.v) || exists j :: 0 <= j < |w| && InW(w[j], asOf) && r.v == w[j].resume) && (pu.Some? ==> !SLt(r.v, pu.v)) && forall j :: 0 <= j < |w| && InW(w[j], asOf) ==> !SLt(r.v, w[j].resume)
  decreases |w|
{
  if |w| > 0 {
    var t := w[1..]; forall j | 0 <= j < |t| ensures t[j] == w[j + 1] { }
    var take := InW(w[0], asOf) && (pu.None? || SLt(pu.v, w[0].resume));
    var q := if take then Some(w[0].resume) else pu;
    LUntil(t, asOf, q); var r := Until(w, asOf, pu); assert r == Until(t, asOf, q);
    if r.Some? {
      assert q.Some? ==> !SLt(r.v, q.v);
      if take {
        if pu.Some? { LAsym(pu.v, w[0].resume); LLe(pu.v, w[0].resume, r.v); }
      } else if InW(w[0], asOf) {
        assert pu.Some? && !SLt(pu.v, w[0].resume); LLe(w[0].resume, pu.v, r.v);
      }
      if take && r.v == q.v { assert InW(w[0], asOf) && r.v == w[0].resume; }
      forall j | 0 <= j < |w| && InW(w[j], asOf) ensures !SLt(r.v, w[j].resume) { if j > 0 { assert InW(t[j - 1], asOf); } }
      if exists j :: 0 <= j < |t| && InW(t[j], asOf) && r.v == t[j].resume { var j :| 0 <= j < |t| && InW(t[j], asOf) && r.v == t[j].resume; assert w[j + 1] == t[j]; }
    }
    if forall j :: 0 <= j < |t| ==> !InW(t[j], asOf) { if !InW(w[0], asOf) { forall j | 0 <= j < |w| ensures !InW(w[j], asOf) { if j > 0 { assert w[j] == t[j - 1]; } } } }
    if exists j :: 0 <= j < |w| && InW(w[j], asOf) { var j :| 0 <= j < |w| && InW(w[j], asOf); if j > 0 { assert InW(t[j - 1], asOf); } }
    if exists j :: 0 <= j < |t| && InW(t[j], asOf) { var j :| 0 <= j < |t| && InW(t[j], asOf); assert InW(w[j + 1], asOf); }
  } else { if pu.Some? { LIrr(pu.v); } }
}
ghost predicate PSOk(o: PS, st: Stock, v: seq<VRow>, p: seq<SD>, asOf: seq<int>) {
  ((forall d :: (exists j :: 0 <= j < |o.daily| && o.daily[j].date == d) <==> HasVol(v, o.sym, d)) && StrictD(o.daily) && forall j :: 0 <= j < |o.daily| ==> o.daily[j].vol == VolSum(v, o.sym, o.daily[j].date) && o.daily[j].cap == o.cap && o.daily[j].breached == (o.cap.Some? && o.daily[j].vol > o.cap.v))
  && ((forall d :: d in o.breaches <==> HasVol(v, o.sym, d) && o.cap.Some? && VolSum(v, o.sym, d) > o.cap.v) && Strict(o.breaches))
  && (multiset(o.priors) == multiset(PriorOf(p, o.sym)) && Sorted(o.priors))
  && (StrictW(o.wins) && (forall j :: 0 <= j < |o.wins| ==> o.wins[j].resume == AddM3(o.wins[j].start)) && forall d :: (exists j :: 0 <= j < |o.wins| && o.wins[j].start == d) <==> d in o.breaches && SLt(if o.priors != [] then o.priors[0] else o.breaches[0], d))
  && (if o.cap.None? then o.status == U("INDETERMINATE") else if forall j :: 0 <= j < |o.wins| ==> !InW(o.wins[j], asOf) then o.status == U("TRADING") else exists j :: 0 <= j < |o.wins| && InW(o.wins[j], asOf) && o.status == U("PAUSED_UNTIL ") + o.wins[j].resume && forall i :: 0 <= i < |o.wins| && InW(o.wins[i], asOf) ==> !SLt(o.wins[j].resume, o.wins[i].resume))
  && DayDates(o.daily) == VolDates(v, o.sym)
  && Elems(o.breaches) == OverDates(v, o.sym, o.cap)
  && Starts(o.wins) == (if o.priors != [] then After(o.breaches, o.priors[0]) else if o.breaches != [] then After(o.breaches, o.breaches[0]) else {})
  && (o.sym == st.sym && o.tier == st.tier && o.adv == st.adv && o.bps == Bps(st.tier) && o.cap == (if st.adv.None? then None else Some(st.adv.v * Bps(st.tier) / 10000)) && o.count == |o.priors| + |o.breaches| && o.pass == (o.priors != [] || o.breaches != []))
}
lemma LPS(st: Stock, v: seq<VRow>, p: seq<SD>, asOf: seq<int>) ensures PSOk(PerStock(st, v, Dates(v), p, asOf), st, v, p, asOf)
{
  var o := PerStock(st, v, Dates(v), p, asOf);
  LDates(v); LDaily(v, Dates(v), st.sym, o.cap); LBreach(o.daily); LSort(PriorOf(p, st.sym));
  forall d ensures d in o.breaches <==> HasVol(v, o.sym, d) && o.cap.Some? && VolSum(v, o.sym, d) > o.cap.v {
    if HasVol(v, o.sym, d) { var k :| 0 <= k < |v| && v[k].sym == o.sym && v[k].date == d; assert d in Dates(v); }
  }
  if o.priors != [] || o.breaches != [] { LWins(o.breaches, if o.priors != [] then o.priors[0] else o.breaches[0]); }
  LUntil(o.wins, asOf, None);
  forall d ensures d in DayDates(o.daily) <==> d in VolDates(v, o.sym) { if d in VolDates(v, o.sym) { var r :| 0 <= r < |v| && v[r].sym == o.sym && v[r].date == d; assert HasVol(v, o.sym, d); } if d in DayDates(o.daily) { var j :| 0 <= j < |o.daily| && o.daily[j].date == d; assert HasVol(v, o.sym, d); } }
  forall d ensures d in Elems(o.breaches) <==> d in OverDates(v, o.sym, o.cap) { if d in o.breaches { assert HasVol(v, o.sym, d); var r :| 0 <= r < |v| && v[r].sym == o.sym && v[r].date == d; } if d in OverDates(v, o.sym, o.cap) { var r :| 0 <= r < |v| && v[r].sym == o.sym && o.cap.Some? && VolSum(v, o.sym, v[r].date) > o.cap.v && v[r].date == d; assert HasVol(v, o.sym, d); } }
  var F := if o.priors != [] then After(o.breaches, o.priors[0]) else if o.breaches != [] then After(o.breaches, o.breaches[0]) else {};
  forall d ensures d in Starts(o.wins) <==> d in F { if d in Starts(o.wins) { var j :| 0 <= j < |o.wins| && o.wins[j].start == d; } }
}
lemma LPSAll(per: seq<PS>, st: seq<Stock>, v: seq<VRow>, p: seq<SD>, asOf: seq<int>) requires per == Per(st, v, Dates(v), p, asOf)
  ensures forall k :: 0 <= k < |per| ==> DayDates(per[k].daily) == VolDates(v, per[k].sym)
  ensures forall k, i, j :: 0 <= k < |per| && 0 <= i < j < |per[k].daily| ==> SLt(per[k].daily[i].date, per[k].daily[j].date)
  ensures forall k, j :: 0 <= k < |per| && 0 <= j < |per[k].daily| ==> per[k].daily[j].vol == VolSum(v, per[k].sym, per[k].daily[j].date) && per[k].daily[j].cap == per[k].cap && per[k].daily[j].breached == (per[k].cap.Some? && per[k].daily[j].vol > per[k].cap.v)
  ensures forall k :: 0 <= k < |per| ==> Elems(per[k].breaches) == OverDates(v, per[k].sym, per[k].cap)
  ensures forall k, i, j :: 0 <= k < |per| && 0 <= i < j < |per[k].breaches| ==> SLt(per[k].breaches[i], per[k].breaches[j])
  ensures forall k :: 0 <= k < |per| ==> multiset(per[k].priors) == multiset(PriorOf(p, per[k].sym)) && forall i, j :: 0 <= i < j < |per[k].priors| ==> !SLt(per[k].priors[j], per[k].priors[i])
  ensures forall k :: 0 <= k < |per| ==> (forall j :: 0 <= j < |per[k].wins| ==> per[k].wins[j].resume == AddM3(per[k].wins[j].start)) && Starts(per[k].wins) == (if per[k].priors != [] then After(per[k].breaches, per[k].priors[0]) else if per[k].breaches != [] then After(per[k].breaches, per[k].breaches[0]) else {})
  ensures forall k, i, j :: 0 <= k < |per| && 0 <= i < j < |per[k].wins| ==> SLt(per[k].wins[i].start, per[k].wins[j].start)
  ensures forall k :: 0 <= k < |per| ==> if per[k].cap.None? then per[k].status == U("INDETERMINATE") else if forall j :: 0 <= j < |per[k].wins| ==> !(!SLt(asOf, per[k].wins[j].start) && SLt(asOf, per[k].wins[j].resume)) then per[k].status == U("TRADING") else exists j :: 0 <= j < |per[k].wins| && !SLt(asOf, per[k].wins[j].start) && SLt(asOf, per[k].wins[j].resume) && per[k].status == U("PAUSED_UNTIL ") + per[k].wins[j].resume && forall i :: 0 <= i < |per[k].wins| && !SLt(asOf, per[k].wins[i].start) && SLt(asOf, per[k].wins[i].resume) ==> !SLt(per[k].wins[j].resume, per[k].wins[i].resume)
  ensures forall k :: 0 <= k < |per| ==> per[k].sym == st[k].sym && per[k].tier == st[k].tier && per[k].adv == st[k].adv && per[k].bps == (if per[k].tier == U("tier_1") then 25 else 250) && per[k].cap == (if per[k].adv.None? then None else Some(per[k].adv.v * per[k].bps / 10000)) && per[k].count == |per[k].priors| + |per[k].breaches| && per[k].pass == (per[k].priors != [] || per[k].breaches != [])
{ forall k | 0 <= k < |per| ensures PSOk(per[k], st[k], v, p, asOf) { LPS(st[k], v, p, asOf); } }

// ---- symbol counts ----
lemma LSDs(e: seq<SD>, st: seq<Stock>, t: seq<int>) ensures forall z :: z in SDsOf(e, st, t) <==> z in e && TierOf(st, z.sym) == t decreases |e| {
  if |e| > 0 { LSDs(e[1..], st, t); assert e == [e[0]] + e[1..]; }
}
lemma LSymsOn(x: seq<SD>, d: seq<int>) ensures forall y :: y in SymsOn(x, d) <==> exists z :: z in x && z.date == d && z.sym == y decreases |x| {
  if |x| > 0 { LSymsOn(x[1..], d); assert x == [x[0]] + x[1..]; }
}
lemma LSCT1(e: seq<SD>, st: seq<Stock>, t: seq<int>, j: int) requires 0 <= j < |SCTier(e, st, t)|
  ensures var c := SCTier(e, st, t); c[j].tier == t && c[j].cap == SymCap(t) && c[j].breached == (c[j].distinct > c[j].cap) && c[j].distinct == |SymsDay(e, st, t, c[j].date)|
{
  var et := SDsOf(e, st, t); var ds := Sort(Dist(DatesOf(et))); var c := SCTier(e, st, t);
  var d := ds[j]; assert c[j] == SC(d, t, |Dist(SymsOn(et, d))|, SymCap(t), |Dist(SymsOn(et, d))| > SymCap(t));
  LSDs(e, st, t); LSymsOn(et, d); LCardDist(SymsOn(et, d));
  var A := set y | y in SymsOn(et, d); var B := SymsDay(e, st, t, d);
  forall y ensures y in A <==> y in B {
    if y in A { assert y in SymsOn(et, d); var z :| z in et && z.date == d && z.sym == y; assert z in e; var r :| 0 <= r < |e| && e[r] == z; assert e[r].date == d && TierOf(st, e[r].sym) == t; }
    if y in B { var r :| 0 <= r < |e| && e[r].date == d && TierOf(st, e[r].sym) == t && e[r].sym == y; assert e[r] in e; assert e[r] in et; assert y in SymsOn(et, d); }
  }
  assert A == B; assert c[j].distinct == |A|; assert c[j].date == d;
}
lemma LSCT2(e: seq<SD>, st: seq<Stock>, t: seq<int>) ensures var c := SCTier(e, st, t); forall i, j :: 0 <= i < j < |c| ==> SLt(c[i].date, c[j].date) {
  var et := SDsOf(e, st, t); var xs := DatesOf(et); LDist(xs); LSortS(Dist(xs));
}
lemma LSCT3(e: seq<SD>, st: seq<Stock>, t: seq<int>) ensures var c := SCTier(e, st, t); DayDatesC(c) == TierDates(e, st, t) {
  var et := SDsOf(e, st, t); var xs := DatesOf(et); var ds := Sort(Dist(xs)); var c := SCTier(e, st, t);
  LSDs(e, st, t); LDist(xs); LSortS(Dist(xs));
  var A := DayDatesC(c); var B := TierDates(e, st, t);
  forall d ensures d in A <==> d in B {
    if d in A { var j :| 0 <= j < |c| && c[j].date == d; assert ds[j] == d; assert d in ds; assert d in xs; var m :| 0 <= m < |xs| && xs[m] == d; assert et[m] in et; assert et[m] in e; var r :| 0 <= r < |e| && e[r] == et[m]; assert e[r].date == d; }
    if d in B { var r :| 0 <= r < |e| && TierOf(st, e[r].sym) == t && e[r].date == d; assert e[r] in e; assert e[r] in et; var m :| 0 <= m < |et| && et[m] == e[r]; assert xs[m] == d; assert d in ds; var j :| 0 <= j < |ds| && ds[j] == d; assert c[j].date == d; }
  }
  assert A == B;
}
lemma LSCT(e: seq<SD>, st: seq<Stock>, t: seq<int>)
  ensures var c := SCTier(e, st, t); forall j :: 0 <= j < |c| ==> c[j].tier == t && c[j].cap == SymCap(t) && c[j].breached == (c[j].distinct > c[j].cap) && c[j].distinct == |SymsDay(e, st, t, c[j].date)|
  ensures var c := SCTier(e, st, t); forall i, j :: 0 <= i < j < |c| ==> SLt(c[i].date, c[j].date)
  ensures var c := SCTier(e, st, t); DayDatesC(c) == TierDates(e, st, t)
{ forall j | 0 <= j < |SCTier(e, st, t)| ensures var c := SCTier(e, st, t); c[j].tier == t && c[j].cap == SymCap(t) && c[j].breached == (c[j].distinct > c[j].cap) && c[j].distinct == |SymsDay(e, st, t, c[j].date)| { LSCT1(e, st, t, j); } LSCT2(e, st, t); LSCT3(e, st, t); }
lemma LSCAll(sc: seq<SC>, e: seq<SD>, st: seq<Stock>) requires sc == SCTier(e, st, TIER1) + SCTier(e, st, TIER2)
  ensures forall j :: 0 <= j < |sc| ==> sc[j].cap == (if sc[j].tier == U("tier_1") then 75 else 250) && sc[j].breached == (sc[j].distinct > sc[j].cap) && sc[j].distinct == |SymsDay(e, st, sc[j].tier, sc[j].date)|
  ensures SCKeys(sc) == TrKeys(e, st)
  ensures forall i, j :: 0 <= i < j < |sc| ==> (sc[i].tier == U("tier_1") && sc[j].tier == U("tier_2")) || (sc[i].tier == sc[j].tier && SLt(sc[i].date, sc[j].date))
{
  var c1 := SCTier(e, st, TIER1); var c2 := SCTier(e, st, TIER2); LSCT(e, st, TIER1); LSCT(e, st, TIER2);
  assert TIER1[5] == 49 && TIER2[5] == 50; assert TIER1 != TIER2;
  forall j | 0 <= j < |sc| ensures sc[j] == (if j < |c1| then c1[j] else c2[j - |c1|]) { }
  var P := SCKeys(sc); var Q := TrKeys(e, st);
  var D1 := DayDatesC(c1); var D2 := DayDatesC(c2);
  forall x ensures x in P <==> x in Q {
    if x in P { var j :| 0 <= j < |sc| && x == (sc[j].tier, sc[j].date); if j < |c1| { assert c1[j].date in D1; } else { assert c2[j - |c1|].date in D2; } }
    if x in Q {
      var r :| 0 <= r < |e| && (TierOf(st, e[r].sym) == U("tier_1") || TierOf(st, e[r].sym) == U("tier_2")) && x == (TierOf(st, e[r].sym), e[r].date);
      if TierOf(st, e[r].sym) == TIER1 { assert e[r].date in D1; var j :| 0 <= j < |c1| && c1[j].date == e[r].date; assert sc[j] == c1[j]; } else { assert e[r].date in D2; var j :| 0 <= j < |c2| && c2[j].date == e[r].date; assert sc[j + |c1|] == c2[j]; }
    }
  }
}

// ---- the checked properties ----
lemma LOk(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); var tsv := G(pp, U("tsv_id")); var asOf := G(pp, U("as_of_date")); var af := G(pp, U("affiliated_tsv_ids")); var sv := G(pp, U("stocks")); var dv := G(pp, U("daily_volume")); var tv := G(pp, U("symbols_traded")); var pv := G(pp, U("prior_breaches")); var g := SGroup(pp); var st := SSt(pp); if !NonBlank(tsv) then o == Refused(Ref(U("TSV_ID_REQUIRED"), U("tsv_id must be a non-empty string naming the venue being replayed; got ") + Fmt(tsv, NS) + U("."))) else if !RealDate(asOf) then o == Refused(Ref(U("AS_OF_DATE_INVALID"), U("as_of_date must be a YYYY-MM-DD date; got ") + Fmt(asOf, NS) + U("."))) else if af.Some? && !(af.v.JArr? && AllNonBlank(af.v.a)) then o == Refused(Ref(U("AFFILIATED_TSV_IDS_INVALID"), U("affiliated_tsv_ids, when present, must be an array of non-empty strings; got ") + Fmt(af, NS) + U("."))) else if Str(tsv) in Strs(Arr(af)) then o == Refused(Ref(U("AFFILIATE_EQUALS_TSV"), U("affiliated_tsv_ids must not repeat the venue’s own tsv_id (") + Str(tsv) + U("); the venue’s volume is already included."))) else if !(sv.Some? && sv.v.JArr?) then o == Refused(Ref(U("STOCKS_REQUIRED"), U("stocks must be an array of { symbol, tier, prior_month_adv_shares }; got ") + Fmt(sv, NS) + U("."))) else if FirstStock(sv.v.a, 0, NS).Some? then o == Refused(FirstStock(sv.v.a, 0, NS).v) else if dv.Some? && !dv.v.JArr? then o == Refused(Ref(U("DAILY_VOLUME_INVALID"), U("daily_volume, when present, must be an array of { date, tsv_id, symbol, shares }; got ") + Fmt(dv, NS) + U("."))) else if FirstVol(Arr(dv), 0, g, st, NS).Some? then o == Refused(FirstVol(Arr(dv), 0, g, st, NS).v) else if tv.Some? && !tv.v.JArr? then o == Refused(Ref(U("SYMBOLS_TRADED_INVALID"), U("symbols_traded, when present, must be an array of { date, tsv_id, symbol }; got ") + Fmt(tv, NS) + U("."))) else if tv.Some? && FirstTr(tv.v.a, 0, g, st, NS).Some? then o == Refused(FirstTr(tv.v.a, 0, g, st, NS).v) else if pv.Some? && !pv.v.JArr? then o == Refused(Ref(U("PRIOR_BREACHES_INVALID"), U("prior_breaches, when present, must be an array of { symbol, date }; got ") + Fmt(pv, NS) + U("."))) else if FirstPr(Arr(pv), 0, st, NS).Some? then o == Refused(FirstPr(Arr(pv), 0, st, NS).v) else o.Ok?
  ensures var o := Compute(pp, NS); o.Ok? ==> o.tsv == Str(G(pp, U("tsv_id"))) && o.aff == Arr(G(pp, U("affiliated_tsv_ids"))) && o.asOf == Str(G(pp, U("as_of_date"))) && o.per == Per(SSt(pp), SV(pp), Dates(SV(pp)), SPr(pp), o.asOf) && o.sc == SCTier(STr(pp), SSt(pp), TIER1) + SCTier(STr(pp), SSt(pp), TIER2) && o.obl == (if AnyWin(o.per) then [OBL1, OBL2] else []) + (if AnySC(o.sc) then [OBL3, OBL4] else [])
{
  reveal Compute();
  var sv := G(pp, U("stocks")); if sv.Some? && sv.v.JArr? { LStocks(sv.v.a, 0, [], NS); }
  var dv := G(pp, U("daily_volume")); var g := SGroup(pp); var st := SSt(pp); assert SStocks(Arr(sv))[..0] == [] && SVRows(Arr(dv))[..0] == [];
  LVols(Arr(dv), 0, g, st, [], NS);
  var tv := G(pp, U("symbols_traded")); if tv.Some? && tv.v.JArr? { assert SDRows(tv.v.a)[..0] == []; LTr(tv.v.a, 0, g, st, [], NS); }
  var pv := G(pp, U("prior_breaches")); assert SDRows(Arr(pv))[..0] == []; LPr(Arr(pv), 0, st, [], NS);
}
lemma LSpec1(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); o.Ok? ==> o.tsv == Str(G(pp, U("tsv_id"))) && o.aff == Arr(G(pp, U("affiliated_tsv_ids"))) && o.asOf == Str(G(pp, U("as_of_date")))
  ensures var o := Compute(pp, NS); o.Ok? ==> |o.per| == |SA(pp)| && forall k :: 0 <= k < |o.per| ==> o.per[k].sym == SStock(SA(pp), k).sym && o.per[k].tier == SStock(SA(pp), k).tier && o.per[k].adv == SStock(SA(pp), k).adv
  ensures var o := Compute(pp, NS); o.Ok? ==> forall k :: 0 <= k < |o.per| ==> o.per[k].bps == (if o.per[k].tier == U("tier_1") then 25 else 250) && o.per[k].cap == (if o.per[k].adv.None? then None else Some(o.per[k].adv.v * o.per[k].bps / 10000))
  ensures var o := Compute(pp, NS); o.Ok? ==> forall k :: 0 <= k < |o.per| ==> DayDates(o.per[k].daily) == VolDates(SV(pp), o.per[k].sym)
  ensures var o := Compute(pp, NS); o.Ok? ==> forall k, i, j :: 0 <= k < |o.per| && 0 <= i < j < |o.per[k].daily| ==> SLt(o.per[k].daily[i].date, o.per[k].daily[j].date)
  ensures var o := Compute(pp, NS); o.Ok? ==> forall k, j :: 0 <= k < |o.per| && 0 <= j < |o.per[k].daily| ==> o.per[k].daily[j].vol == VolSum(SV(pp), o.per[k].sym, o.per[k].daily[j].date) && o.per[k].daily[j].cap == o.per[k].cap && o.per[k].daily[j].breached == (o.per[k].cap.Some? && o.per[k].daily[j].vol > o.per[k].cap.v)
{ var o := Compute(pp, NS); LOk(pp, NS); if o.Ok? { LPSAll(o.per, SSt(pp), SV(pp), SPr(pp), o.asOf); } }
lemma LSpec2(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); o.Ok? ==> forall k :: 0 <= k < |o.per| ==> Elems(o.per[k].breaches) == OverDates(SV(pp), o.per[k].sym, o.per[k].cap)
  ensures var o := Compute(pp, NS); o.Ok? ==> forall k, i, j :: 0 <= k < |o.per| && 0 <= i < j < |o.per[k].breaches| ==> SLt(o.per[k].breaches[i], o.per[k].breaches[j])
  ensures var o := Compute(pp, NS); o.Ok? ==> forall k :: 0 <= k < |o.per| ==> multiset(o.per[k].priors) == multiset(PriorOf(SPr(pp), o.per[k].sym)) && forall i, j :: 0 <= i < j < |o.per[k].priors| ==> !SLt(o.per[k].priors[j], o.per[k].priors[i])
  ensures var o := Compute(pp, NS); o.Ok? ==> forall k :: 0 <= k < |o.per| ==> o.per[k].count == |o.per[k].priors| + |o.per[k].breaches| && o.per[k].pass == (o.per[k].priors != [] || o.per[k].breaches != [])
  ensures var o := Compute(pp, NS); o.Ok? ==> forall k :: 0 <= k < |o.per| ==> (forall j :: 0 <= j < |o.per[k].wins| ==> o.per[k].wins[j].resume == AddM3(o.per[k].wins[j].start)) && Starts(o.per[k].wins) == (if o.per[k].priors != [] then After(o.per[k].breaches, o.per[k].priors[0]) else if o.per[k].breaches != [] then After(o.per[k].breaches, o.per[k].breaches[0]) else {})
  ensures var o := Compute(pp, NS); o.Ok? ==> forall k, i, j :: 0 <= k < |o.per| && 0 <= i < j < |o.per[k].wins| ==> SLt(o.per[k].wins[i].start, o.per[k].wins[j].start)
{ var o := Compute(pp, NS); LOk(pp, NS); if o.Ok? { LPSAll(o.per, SSt(pp), SV(pp), SPr(pp), o.asOf); } }
lemma LSpec3(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); o.Ok? ==> forall k :: 0 <= k < |o.per| ==> if o.per[k].cap.None? then o.per[k].status == U("INDETERMINATE") else if forall j :: 0 <= j < |o.per[k].wins| ==> !(!SLt(o.asOf, o.per[k].wins[j].start) && SLt(o.asOf, o.per[k].wins[j].resume)) then o.per[k].status == U("TRADING") else exists j :: 0 <= j < |o.per[k].wins| && !SLt(o.asOf, o.per[k].wins[j].start) && SLt(o.asOf, o.per[k].wins[j].resume) && o.per[k].status == U("PAUSED_UNTIL ") + o.per[k].wins[j].resume && forall i :: 0 <= i < |o.per[k].wins| && !SLt(o.asOf, o.per[k].wins[i].start) && SLt(o.asOf, o.per[k].wins[i].resume) ==> !SLt(o.per[k].wins[j].resume, o.per[k].wins[i].resume)
{ var o := Compute(pp, NS); LOk(pp, NS); if o.Ok? { LPSAll(o.per, SSt(pp), SV(pp), SPr(pp), o.asOf); } }
lemma LSpec4(pp: Opt<J>, NS: NumS)
  ensures var o := Compute(pp, NS); o.Ok? ==> forall j :: 0 <= j < |o.sc| ==> o.sc[j].cap == (if o.sc[j].tier == U("tier_1") then 75 else 250) && o.sc[j].breached == (o.sc[j].distinct > o.sc[j].cap) && o.sc[j].distinct == |SymsDay(STr(pp), SSt(pp), o.sc[j].tier, o.sc[j].date)|
  ensures var o := Compute(pp, NS); o.Ok? ==> SCKeys(o.sc) == TrKeys(STr(pp), SSt(pp))
  ensures var o := Compute(pp, NS); o.Ok? ==> forall i, j :: 0 <= i < j < |o.sc| ==> (o.sc[i].tier == U("tier_1") && o.sc[j].tier == U("tier_2")) || (o.sc[i].tier == o.sc[j].tier && SLt(o.sc[i].date, o.sc[j].date))
  ensures var o := Compute(pp, NS); o.Ok? ==> o.obl == (if exists k :: 0 <= k < |o.per| && o.per[k].wins != [] then [OBL1, OBL2] else []) + (if exists j :: 0 <= j < |o.sc| && o.sc[j].breached then [OBL3, OBL4] else [])
{ var o := Compute(pp, NS); LOk(pp, NS); if o.Ok? { LSCAll(o.sc, STr(pp), SSt(pp)); } }
method TwinCompute(pp: Opt<J>, NS: NumS) returns (o: Out)
  ensures var tsv := G(pp, U("tsv_id")); var asOf := G(pp, U("as_of_date")); var af := G(pp, U("affiliated_tsv_ids")); var sv := G(pp, U("stocks")); var dv := G(pp, U("daily_volume")); var tv := G(pp, U("symbols_traded")); var pv := G(pp, U("prior_breaches")); var g := SGroup(pp); var st := SSt(pp); if !NonBlank(tsv) then o == Refused(Ref(U("TSV_ID_REQUIRED"), U("tsv_id must be a non-empty string naming the venue being replayed; got ") + Fmt(tsv, NS) + U("."))) else if !RealDate(asOf) then o == Refused(Ref(U("AS_OF_DATE_INVALID"), U("as_of_date must be a YYYY-MM-DD date; got ") + Fmt(asOf, NS) + U("."))) else if af.Some? && !(af.v.JArr? && AllNonBlank(af.v.a)) then o == Refused(Ref(U("AFFILIATED_TSV_IDS_INVALID"), U("affiliated_tsv_ids, when present, must be an array of non-empty strings; got ") + Fmt(af, NS) + U("."))) else if Str(tsv) in Strs(Arr(af)) then o == Refused(Ref(U("AFFILIATE_EQUALS_TSV"), U("affiliated_tsv_ids must not repeat the venue’s own tsv_id (") + Str(tsv) + U("); the venue’s volume is already included."))) else if !(sv.Some? && sv.v.JArr?) then o == Refused(Ref(U("STOCKS_REQUIRED"), U("stocks must be an array of { symbol, tier, prior_month_adv_shares }; got ") + Fmt(sv, NS) + U("."))) else if FirstStock(sv.v.a, 0, NS).Some? then o == Refused(FirstStock(sv.v.a, 0, NS).v) else if dv.Some? && !dv.v.JArr? then o == Refused(Ref(U("DAILY_VOLUME_INVALID"), U("daily_volume, when present, must be an array of { date, tsv_id, symbol, shares }; got ") + Fmt(dv, NS) + U("."))) else if FirstVol(Arr(dv), 0, g, st, NS).Some? then o == Refused(FirstVol(Arr(dv), 0, g, st, NS).v) else if tv.Some? && !tv.v.JArr? then o == Refused(Ref(U("SYMBOLS_TRADED_INVALID"), U("symbols_traded, when present, must be an array of { date, tsv_id, symbol }; got ") + Fmt(tv, NS) + U("."))) else if tv.Some? && FirstTr(tv.v.a, 0, g, st, NS).Some? then o == Refused(FirstTr(tv.v.a, 0, g, st, NS).v) else if pv.Some? && !pv.v.JArr? then o == Refused(Ref(U("PRIOR_BREACHES_INVALID"), U("prior_breaches, when present, must be an array of { symbol, date }; got ") + Fmt(pv, NS) + U("."))) else if FirstPr(Arr(pv), 0, st, NS).Some? then o == Refused(FirstPr(Arr(pv), 0, st, NS).v) else o.Ok?
  ensures o.Ok? ==> o.tsv == Str(G(pp, U("tsv_id"))) && o.aff == Arr(G(pp, U("affiliated_tsv_ids"))) && o.asOf == Str(G(pp, U("as_of_date")))
  ensures o.Ok? ==> |o.per| == |SA(pp)| && forall k :: 0 <= k < |o.per| ==> o.per[k].sym == SStock(SA(pp), k).sym && o.per[k].tier == SStock(SA(pp), k).tier && o.per[k].adv == SStock(SA(pp), k).adv
  ensures o.Ok? ==> forall k :: 0 <= k < |o.per| ==> o.per[k].bps == (if o.per[k].tier == U("tier_1") then 25 else 250) && o.per[k].cap == (if o.per[k].adv.None? then None else Some(o.per[k].adv.v * o.per[k].bps / 10000))
  ensures o.Ok? ==> forall k :: 0 <= k < |o.per| ==> DayDates(o.per[k].daily) == VolDates(SV(pp), o.per[k].sym)
  ensures o.Ok? ==> forall k, i, j :: 0 <= k < |o.per| && 0 <= i < j < |o.per[k].daily| ==> SLt(o.per[k].daily[i].date, o.per[k].daily[j].date)
  ensures o.Ok? ==> forall k, j :: 0 <= k < |o.per| && 0 <= j < |o.per[k].daily| ==> o.per[k].daily[j].vol == VolSum(SV(pp), o.per[k].sym, o.per[k].daily[j].date) && o.per[k].daily[j].cap == o.per[k].cap && o.per[k].daily[j].breached == (o.per[k].cap.Some? && o.per[k].daily[j].vol > o.per[k].cap.v)
  ensures o.Ok? ==> forall k :: 0 <= k < |o.per| ==> Elems(o.per[k].breaches) == OverDates(SV(pp), o.per[k].sym, o.per[k].cap)
  ensures o.Ok? ==> forall k, i, j :: 0 <= k < |o.per| && 0 <= i < j < |o.per[k].breaches| ==> SLt(o.per[k].breaches[i], o.per[k].breaches[j])
  ensures o.Ok? ==> forall k :: 0 <= k < |o.per| ==> multiset(o.per[k].priors) == multiset(PriorOf(SPr(pp), o.per[k].sym)) && forall i, j :: 0 <= i < j < |o.per[k].priors| ==> !SLt(o.per[k].priors[j], o.per[k].priors[i])
  ensures o.Ok? ==> forall k :: 0 <= k < |o.per| ==> o.per[k].count == |o.per[k].priors| + |o.per[k].breaches| && o.per[k].pass == (o.per[k].priors != [] || o.per[k].breaches != [])
  ensures o.Ok? ==> forall k :: 0 <= k < |o.per| ==> (forall j :: 0 <= j < |o.per[k].wins| ==> o.per[k].wins[j].resume == AddM3(o.per[k].wins[j].start)) && Starts(o.per[k].wins) == (if o.per[k].priors != [] then After(o.per[k].breaches, o.per[k].priors[0]) else if o.per[k].breaches != [] then After(o.per[k].breaches, o.per[k].breaches[0]) else {})
  ensures o.Ok? ==> forall k, i, j :: 0 <= k < |o.per| && 0 <= i < j < |o.per[k].wins| ==> SLt(o.per[k].wins[i].start, o.per[k].wins[j].start)
  ensures o.Ok? ==> forall k :: 0 <= k < |o.per| ==> if o.per[k].cap.None? then o.per[k].status == U("INDETERMINATE") else if forall j :: 0 <= j < |o.per[k].wins| ==> !(!SLt(o.asOf, o.per[k].wins[j].start) && SLt(o.asOf, o.per[k].wins[j].resume)) then o.per[k].status == U("TRADING") else exists j :: 0 <= j < |o.per[k].wins| && !SLt(o.asOf, o.per[k].wins[j].start) && SLt(o.asOf, o.per[k].wins[j].resume) && o.per[k].status == U("PAUSED_UNTIL ") + o.per[k].wins[j].resume && forall i :: 0 <= i < |o.per[k].wins| && !SLt(o.asOf, o.per[k].wins[i].start) && SLt(o.asOf, o.per[k].wins[i].resume) ==> !SLt(o.per[k].wins[j].resume, o.per[k].wins[i].resume)
  ensures o.Ok? ==> forall j :: 0 <= j < |o.sc| ==> o.sc[j].cap == (if o.sc[j].tier == U("tier_1") then 75 else 250) && o.sc[j].breached == (o.sc[j].distinct > o.sc[j].cap) && o.sc[j].distinct == |SymsDay(STr(pp), SSt(pp), o.sc[j].tier, o.sc[j].date)|
  ensures o.Ok? ==> SCKeys(o.sc) == TrKeys(STr(pp), SSt(pp))
  ensures o.Ok? ==> forall i, j :: 0 <= i < j < |o.sc| ==> (o.sc[i].tier == U("tier_1") && o.sc[j].tier == U("tier_2")) || (o.sc[i].tier == o.sc[j].tier && SLt(o.sc[i].date, o.sc[j].date))
  ensures o.Ok? ==> o.obl == (if exists k :: 0 <= k < |o.per| && o.per[k].wins != [] then [OBL1, OBL2] else []) + (if exists j :: 0 <= j < |o.sc| && o.sc[j].breached then [OBL3, OBL4] else [])
{
  hide *;
  o := Compute(pp, NS); LOk(pp, NS); LSpec1(pp, NS); LSpec2(pp, NS); LSpec3(pp, NS); LSpec4(pp, NS);
}
method TwinComputeFull(pp: Opt<J>, NS: NumS) returns (o: Out)
{
  o := TwinCompute(pp, NS);
}

method AssertSpec(pp: Opt<J>, NS: NumS)
{
  hide *;
  var o := TwinCompute(pp, NS);
  assert (var tsv := G(pp, U("tsv_id")); var asOf := G(pp, U("as_of_date")); var af := G(pp, U("affiliated_tsv_ids")); var sv := G(pp, U("stocks")); var dv := G(pp, U("daily_volume")); var tv := G(pp, U("symbols_traded")); var pv := G(pp, U("prior_breaches")); var g := SGroup(pp); var st := SSt(pp); if !NonBlank(tsv) then o == Refused(Ref(U("TSV_ID_REQUIRED"), U("tsv_id must be a non-empty string naming the venue being replayed; got ") + Fmt(tsv, NS) + U("."))) else if !RealDate(asOf) then o == Refused(Ref(U("AS_OF_DATE_INVALID"), U("as_of_date must be a YYYY-MM-DD date; got ") + Fmt(asOf, NS) + U("."))) else if af.Some? && !(af.v.JArr? && AllNonBlank(af.v.a)) then o == Refused(Ref(U("AFFILIATED_TSV_IDS_INVALID"), U("affiliated_tsv_ids, when present, must be an array of non-empty strings; got ") + Fmt(af, NS) + U("."))) else if Str(tsv) in Strs(Arr(af)) then o == Refused(Ref(U("AFFILIATE_EQUALS_TSV"), U("affiliated_tsv_ids must not repeat the venue’s own tsv_id (") + Str(tsv) + U("); the venue’s volume is already included."))) else if !(sv.Some? && sv.v.JArr?) then o == Refused(Ref(U("STOCKS_REQUIRED"), U("stocks must be an array of { symbol, tier, prior_month_adv_shares }; got ") + Fmt(sv, NS) + U("."))) else if FirstStock(sv.v.a, 0, NS).Some? then o == Refused(FirstStock(sv.v.a, 0, NS).v) else if dv.Some? && !dv.v.JArr? then o == Refused(Ref(U("DAILY_VOLUME_INVALID"), U("daily_volume, when present, must be an array of { date, tsv_id, symbol, shares }; got ") + Fmt(dv, NS) + U("."))) else if FirstVol(Arr(dv), 0, g, st, NS).Some? then o == Refused(FirstVol(Arr(dv), 0, g, st, NS).v) else if tv.Some? && !tv.v.JArr? then o == Refused(Ref(U("SYMBOLS_TRADED_INVALID"), U("symbols_traded, when present, must be an array of { date, tsv_id, symbol }; got ") + Fmt(tv, NS) + U("."))) else if tv.Some? && FirstTr(tv.v.a, 0, g, st, NS).Some? then o == Refused(FirstTr(tv.v.a, 0, g, st, NS).v) else if pv.Some? && !pv.v.JArr? then o == Refused(Ref(U("PRIOR_BREACHES_INVALID"), U("prior_breaches, when present, must be an array of { symbol, date }; got ") + Fmt(pv, NS) + U("."))) else if FirstPr(Arr(pv), 0, st, NS).Some? then o == Refused(FirstPr(Arr(pv), 0, st, NS).v) else o.Ok?);
  assert (o.Ok? ==> o.tsv == Str(G(pp, U("tsv_id"))) && o.aff == Arr(G(pp, U("affiliated_tsv_ids"))) && o.asOf == Str(G(pp, U("as_of_date"))));
  assert (o.Ok? ==> |o.per| == |SA(pp)| && forall k :: 0 <= k < |o.per| ==> o.per[k].sym == SStock(SA(pp), k).sym && o.per[k].tier == SStock(SA(pp), k).tier && o.per[k].adv == SStock(SA(pp), k).adv);
  assert (o.Ok? ==> forall k :: 0 <= k < |o.per| ==> o.per[k].bps == (if o.per[k].tier == U("tier_1") then 25 else 250) && o.per[k].cap == (if o.per[k].adv.None? then None else Some(o.per[k].adv.v * o.per[k].bps / 10000)));
  assert (o.Ok? ==> forall k :: 0 <= k < |o.per| ==> DayDates(o.per[k].daily) == VolDates(SV(pp), o.per[k].sym));
  assert (o.Ok? ==> forall k, i, j :: 0 <= k < |o.per| && 0 <= i < j < |o.per[k].daily| ==> SLt(o.per[k].daily[i].date, o.per[k].daily[j].date));
  assert (o.Ok? ==> forall k, j :: 0 <= k < |o.per| && 0 <= j < |o.per[k].daily| ==> o.per[k].daily[j].vol == VolSum(SV(pp), o.per[k].sym, o.per[k].daily[j].date) && o.per[k].daily[j].cap == o.per[k].cap && o.per[k].daily[j].breached == (o.per[k].cap.Some? && o.per[k].daily[j].vol > o.per[k].cap.v));
  assert (o.Ok? ==> forall k :: 0 <= k < |o.per| ==> Elems(o.per[k].breaches) == OverDates(SV(pp), o.per[k].sym, o.per[k].cap));
  assert (o.Ok? ==> forall k, i, j :: 0 <= k < |o.per| && 0 <= i < j < |o.per[k].breaches| ==> SLt(o.per[k].breaches[i], o.per[k].breaches[j]));
  assert (o.Ok? ==> forall k :: 0 <= k < |o.per| ==> multiset(o.per[k].priors) == multiset(PriorOf(SPr(pp), o.per[k].sym)) && forall i, j :: 0 <= i < j < |o.per[k].priors| ==> !SLt(o.per[k].priors[j], o.per[k].priors[i]));
  assert (o.Ok? ==> forall k :: 0 <= k < |o.per| ==> o.per[k].count == |o.per[k].priors| + |o.per[k].breaches| && o.per[k].pass == (o.per[k].priors != [] || o.per[k].breaches != []));
  assert (o.Ok? ==> forall k :: 0 <= k < |o.per| ==> (forall j :: 0 <= j < |o.per[k].wins| ==> o.per[k].wins[j].resume == AddM3(o.per[k].wins[j].start)) && Starts(o.per[k].wins) == (if o.per[k].priors != [] then After(o.per[k].breaches, o.per[k].priors[0]) else if o.per[k].breaches != [] then After(o.per[k].breaches, o.per[k].breaches[0]) else {}));
  assert (o.Ok? ==> forall k, i, j :: 0 <= k < |o.per| && 0 <= i < j < |o.per[k].wins| ==> SLt(o.per[k].wins[i].start, o.per[k].wins[j].start));
  assert (o.Ok? ==> forall k :: 0 <= k < |o.per| ==> if o.per[k].cap.None? then o.per[k].status == U("INDETERMINATE") else if forall j :: 0 <= j < |o.per[k].wins| ==> !(!SLt(o.asOf, o.per[k].wins[j].start) && SLt(o.asOf, o.per[k].wins[j].resume)) then o.per[k].status == U("TRADING") else exists j :: 0 <= j < |o.per[k].wins| && !SLt(o.asOf, o.per[k].wins[j].start) && SLt(o.asOf, o.per[k].wins[j].resume) && o.per[k].status == U("PAUSED_UNTIL ") + o.per[k].wins[j].resume && forall i :: 0 <= i < |o.per[k].wins| && !SLt(o.asOf, o.per[k].wins[i].start) && SLt(o.asOf, o.per[k].wins[i].resume) ==> !SLt(o.per[k].wins[j].resume, o.per[k].wins[i].resume));
  assert (o.Ok? ==> forall j :: 0 <= j < |o.sc| ==> o.sc[j].cap == (if o.sc[j].tier == U("tier_1") then 75 else 250) && o.sc[j].breached == (o.sc[j].distinct > o.sc[j].cap) && o.sc[j].distinct == |SymsDay(STr(pp), SSt(pp), o.sc[j].tier, o.sc[j].date)|);
  assert (o.Ok? ==> SCKeys(o.sc) == TrKeys(STr(pp), SSt(pp)));
  assert (o.Ok? ==> forall i, j :: 0 <= i < j < |o.sc| ==> (o.sc[i].tier == U("tier_1") && o.sc[j].tier == U("tier_2")) || (o.sc[i].tier == o.sc[j].tier && SLt(o.sc[i].date, o.sc[j].date)));
  assert (o.Ok? ==> o.obl == (if exists k :: 0 <= k < |o.per| && o.per[k].wins != [] then [OBL1, OBL2] else []) + (if exists j :: 0 <= j < |o.sc| && o.sc[j].breached then [OBL3, OBL4] else []));
}

lemma LPre(a: seq<int>, b: seq<int>, k: nat) requires k < |a| && k < |b| && a[..k] == b[..k] && a[k] < b[k] ensures SLt(a, b) decreases k {
  if k > 0 { assert a[0] == a[..k][0] && b[0] == b[..k][0]; assert a[1..][..k - 1] == a[..k][1..] && b[1..][..k - 1] == b[..k][1..]; LPre(a[1..], b[1..], k - 1); }
}
lemma WitnessDates() ensures AddM3([50, 48, 50, 54, 45, 48, 49, 45, 51, 49]) == [50, 48, 50, 54, 45, 48, 52, 45, 51, 48] && AddM3([50, 48, 50, 55, 45, 49, 49, 45, 50, 57]) == [50, 48, 50, 56, 45, 48, 50, 45, 50, 57] {
  assert Digits(2026) == [50, 48, 50, 54] by { assert Digits(202) == [50, 48, 50] by { assert Digits(20) == [50, 48]; } }
  assert Digits(2028) == [50, 48, 50, 56] by { assert Digits(202) == [50, 48, 50] by { assert Digits(20) == [50, 48]; } }
  assert Pad2(30) == [51, 48] && Pad2(29) == [50, 57];
}
lemma WitnessLadder() ensures var a := [50, 48, 50, 54, 45, 48, 49, 45, 48, 53]; var b := [50, 48, 50, 54, 45, 48, 49, 45, 48, 54]; var asOf := [50, 48, 50, 54, 45, 48, 50, 45, 48, 49]; var w := WinsOf([a, b], a); w == [Win(b, AddM3(b))] && Until(w, asOf, None) == Some(AddM3(b)) {
  var a := [50, 48, 50, 54, 45, 48, 49, 45, 48, 53]; var b := [50, 48, 50, 54, 45, 48, 49, 45, 48, 54]; var asOf := [50, 48, 50, 54, 45, 48, 50, 45, 48, 49];
  LIrr(a); LPre(a, b, 9); LPre(b, asOf, 6);
  assert Digits(2026) == [50, 48, 50, 54] by { assert Digits(202) == [50, 48, 50] by { assert Digits(20) == [50, 48]; } }
  var r := AddM3(b); assert r == [50, 48, 50, 54, 45, 48, 52, 45, 48, 54] by { assert Pad2(4) == [48, 52] && Pad2(6) == [48, 54]; }
  LPre(asOf, r, 6); LAsym(b, asOf);
  assert WinsOf([b], a) == [Win(b, r)];
}
lemma WitnessDateHelpers()
{
  assert Leap(2024) && !Leap(2023) && Leap(2000) && !Leap(1900);
  assert DIM(2024, 2) == 29 && DIM(2023, 2) == 28 && DIM(2026, 4) == 30 && DIM(2026, 1) == 31;
  assert JsYear(0) == 1900 && JsYear(99) == 1999 && JsYear(100) == 100 && JsYear(2026) == 2026;
  assert Pad2(0) == [48, 48] && Pad2(9) == [48, 57] && Pad2(10) == [49, 48] && Pad2(12) == [49, 50];
  assert !RealDate(Some(JStr([50, 48, 50, 54, 45, 49, 51, 45, 48, 49])));
  assert RealDate(Some(JStr([50, 48, 50, 52, 45, 48, 50, 45, 50, 57])));
}
lemma WitnessTextHelpers()
{
  assert IsWs(0xA0) && IsWs(0x3000) && IsWs(0xFEFF) && !IsWs(0xA1) && !IsWs(65);
  assert TrimL([0xA0, 32, 65, 32, 0xA0]) == [65, 32, 0xA0];
  assert TrimR([32, 65, 32, 0xA0]) == [32, 65];
  assert TrimR([65, 32, 0xA0]) == [65];
  assert Trim([0xA0, 32, 65, 32, 0xA0]) == [65];
  assert !NonBlank(Some(JStr([0xA0, 0x20]))) && NonBlank(Some(JStr([65])));
  assert Safe(Some(JNum(9007199254740991.0))) && !Safe(Some(JNum(9007199254740992.0)));
  assert Lower([65, 66, 67]) == [97, 98, 99] && Lower([90]) == [122];
}
lemma WitnessRefusalDetails()
{
  var dummy: NumS := (r: real) => [];
  var aaa := [65, 65, 65];
  assert Trim(aaa) == aaa;
  assert |U("symbol")| == 6 && |U("tsv_id")| == 6 && |U("shares")| == 6 && |U("date")| == 4;
  assert U("symbol")[0] == 115 && U("tsv_id")[0] == 116 && U("shares")[0] == 115 && U("shares")[1] == 104 && U("date")[0] == 100;
  assert U("symbol") != U("tsv_id") && U("symbol") != U("shares") && U("symbol") != U("date");
  assert U("tsv_id") != U("shares") && U("tsv_id") != U("date") && U("shares") != U("date");
  var r0 := JObj([(U("symbol"), JStr(aaa))]);
  assert Find(r0.o, U("symbol")) == Some(JStr(aaa));
  assert G(Some(r0), U("symbol")) == Some(JStr(aaa));
  assert NonBlank(G(Some(r0), U("symbol")));
  assert [Stock(aaa, TIER1, None)][0].sym == aaa;
  assert exists k :: 0 <= k < 1 && [Stock(aaa, TIER1, None)][k].sym == aaa by {
    assert 0 <= 0 < 1;
  }
  var e0 := StockErr([r0], 0, [Stock(aaa, TIER1, None)], dummy);
  assert e0.Some?;
  assert e0.v.code == U("STOCK_SYMBOL_DUPLICATED");
  assert e0.v.detail == At("stocks[", 0, "] repeats symbol ") + aaa + U("; each symbol must be declared once.");
  var dt := [50, 48, 50, 54, 45, 49, 48, 45, 48, 49];
  var tsv := [84, 83, 86, 45, 65];
  var v0 := JObj([(U("date"), JStr(dt)), (U("tsv_id"), JStr(tsv)), (U("symbol"), JStr(aaa)), (U("shares"), JNum(1.0))]);
  var v1 := JObj([(U("date"), JStr(dt)), (U("tsv_id"), JStr(tsv)), (U("symbol"), JStr(aaa)), (U("shares"), JNum(2.0))]);
  assert Find(v1.o[2..], U("symbol")) == Some(JStr(aaa));
  assert Find(v1.o[1..], U("symbol")) == Some(JStr(aaa));
  assert Find(v1.o, U("symbol")) == Some(JStr(aaa));
  assert Find(v1.o[2..], U("shares")) == Some(JNum(2.0));
  assert Find(v1.o[1..], U("shares")) == Some(JNum(2.0));
  assert Find(v1.o, U("shares")) == Some(JNum(2.0));
  assert Find(v1.o, U("date")) == Some(JStr(dt));
  assert Find(v1.o[1..], U("tsv_id")) == Some(JStr(tsv));
  assert Find(v1.o, U("tsv_id")) == Some(JStr(tsv));
  assert G(Some(v1), U("date")) == Some(JStr(dt));
  assert G(Some(v1), U("tsv_id")) == Some(JStr(tsv));
  assert G(Some(v1), U("symbol")) == Some(JStr(aaa));
  assert G(Some(v1), U("shares")) == Some(JNum(2.0));
  assert RealDate(Some(JStr(dt)));
  assert InGroup([tsv], Some(JStr(tsv)));
  var k0 := 0;
  assert 0 <= k0 < 1;
  assert [Stock(aaa, TIER1, Some(400000))][k0].sym == aaa;
  assert [VRow(tsv, aaa, dt, 1)][k0].tsv == tsv && [VRow(tsv, aaa, dt, 1)][k0].sym == aaa && [VRow(tsv, aaa, dt, 1)][k0].date == dt;
  assert exists k :: 0 <= k < 1 && [Stock(aaa, TIER1, Some(400000))][k].sym == aaa;
  assert Declared([Stock(aaa, TIER1, Some(400000))], Some(JStr(aaa)));
  assert exists k :: 0 <= k < 1 && [VRow(tsv, aaa, dt, 1)][k].tsv == tsv && [VRow(tsv, aaa, dt, 1)][k].sym == aaa && [VRow(tsv, aaa, dt, 1)][k].date == dt;
  assert VolErr([v0, v1], 1, [tsv], [Stock(aaa, TIER1, Some(400000))], [VRow(tsv, aaa, dt, 1)], dummy) ==
    Some(Ref(U("VOLUME_ENTRY_DUPLICATED"), At("daily_volume[", 1, "] repeats (tsv_id, date, symbol) (") + tsv + U(", ") + dt + U(", ") + aaa + U("); submit one row per venue per day per symbol — rows for the venue and its affiliates are aggregated.")));
}

lemma WitnessStatus()
{
  var aaa := [65, 65, 65];
  var tsv := [84, 83, 86, 45, 65];
  var a := [50, 48, 50, 54, 45, 48, 49, 45, 48, 53];
  var c := [50, 48, 50, 53, 45, 49, 50, 45, 48, 49];
  var asOf := [50, 48, 50, 54, 45, 48, 50, 45, 48, 49];
  var st := Stock(aaa, TIER1, Some(400000));
  var v := [VRow(tsv, aaa, a, 2000)];
  var p := [SD(c, aaa)];
  assert Bps(TIER1) == 25;
  assert st.adv.v * Bps(TIER1) / 10000 == 1000;
  assert Dist([a]) == [a];
  assert Sort([]) == [] && Ins(a, []) == [a];
  assert Sort([a]) == [a];
  assert Dates(v) == [a];
  assert VolSum(v, aaa, a) == 2000;
  assert DailyOf(v, [a], aaa, Some(1000)) == [Day(a, 2000, Some(1000), true)];
  assert BreachD(DailyOf(v, [a], aaa, Some(1000))) == [a];
  assert PriorOf(p, aaa) == [c];
  assert Sort([c]) == [c];
  assert SLt(c, a);
  assert WinsOf([a], c) == [Win(a, AddM3(a))];
  assert Digits(2026) == [50, 48, 50, 54] by { assert Digits(202) == [50, 48, 50] by { assert Digits(20) == [50, 48]; } }
  assert Pad2(4) == [48, 52] && Pad2(5) == [48, 53];
  assert AddM3(a) == [50, 48, 50, 54, 45, 48, 52, 45, 48, 53];
  assert !SLt(asOf, a) && SLt(asOf, AddM3(a));
  assert Until([Win(a, AddM3(a))], asOf, None) == Some(AddM3(a));
  assert PerStock(st, v, [a], p, asOf).status == U("PAUSED_UNTIL ") + AddM3(a);
}
