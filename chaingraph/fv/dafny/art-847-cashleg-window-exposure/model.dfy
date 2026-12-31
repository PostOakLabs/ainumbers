// Exact-integer twin of the cash-leg window exposure node. Given the instant the
// token leg settles and a caller-declared rail calendar or list of UTC open
// windows, it measures how long the principal is unsettled on the cash side and
// the carry cost at a stated funding rate. All parsing, validation, refusals,
// calendar expansion, window selection and rounding are decided here.

datatype Opt<T> = None | Some(v: T)
datatype J = JNull | JBool(b: bool) | JInt(i: int) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>) | JNonFin | JUnsafeInt | JFloat
datatype Win = Win(o: int, c: int)
datatype Rule = Rule(wds: seq<int>, oo: int, co: int)
datatype Seg = Seg(f: int, t: int, off: int)
datatype Cal = Cal(railId: seq<int>, calVer: seq<int>, srcPin: seq<int>, covFrom: int, covTo: int, rules: seq<Rule>, segs: seq<Seg>, hols: seq<int>)

datatype Out = Out(validInput: bool, domainErrors: seq<seq<int>>, refusalCode: Opt<seq<int>>, verdict: Opt<seq<int>>,
                   exposureSeconds: Opt<int>, exposurePrincipalSeconds: Opt<seq<int>>, nextOpen: Opt<seq<int>>, nextClose: Opt<seq<int>>,
                   carry: Opt<seq<int>>, carryRounding: seq<int>, dayCount: seq<int>, crossesWeekend: Opt<bool>,
                   railId: Opt<seq<int>>, calendarVersion: Opt<seq<int>>, sourcePin: Opt<seq<int>>, cashInstrument: Opt<seq<int>>,
                   tokenLegTime: Opt<seq<int>>, asOf: Opt<seq<int>>, principalRaw: Opt<seq<int>>, fundingRateOut: Opt<int>,
                   horizonOut: Opt<int>, warnings: seq<seq<int>>)

const DAY: int := 86400
const YEAR_SECONDS: int := 31536000
const MAX_RATE_BP: int := 100000
const MAX_WINDOWS: int := 500
const MAX_HOLIDAYS: int := 400
const DEFAULT_HORIZON: int := 14
const MAX_HORIZON: int := 60

function U(t: string): seq<int>
{
  seq(|t|, i requires 0 <= i < |t| => t[i] as int)
}

function Find(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J>
  decreases |o|
{
  if |o| == 0 then None
  else if o[0].0 == k then Some(o[0].1)
  else Find(o[1..], k)
}

function Get(o: J, k: string): Opt<J>
{
  if o.JObj? then Find(o.o, U(k)) else None
}

function Has(o: J, k: string): bool
{
  Get(o, k).Some?
}

function Val(x: Opt<J>): J
{
  if x.Some? then x.v else JNull
}

function ints(xs: seq<int>): seq<int> { xs }

// ── number and date helpers ──
function Dig(c: int): bool { 48 <= c <= 57 }

function DigVal(c: int): int { c - 48 }

function NumDigits(s: seq<int>, a: int, b: int): bool
  requires 0 <= a && a <= b && b <= |s|
  decreases b - a
{
  if a == b then true else Dig(s[a]) && NumDigits(s, a + 1, b)
}

function Dim(y: int, m: int): int
{
  if m == 2 then (if (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 then 29 else 28)
  else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31
}

function DaysFromCivil(y: int, m: int, d: int): int
{
  var yy := if m <= 2 then y - 1 else y;
  var era := yy / 400;
  var yoe := yy - era * 400;
  var doy := (153 * (m + (if m > 2 then -3 else 9)) + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}

function CivilFromDays(z0: int): (int, int, int)
{
  var z := z0 + 719468;
  var era := z / 146097;
  var doe := z - era * 146097;
  var yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
  var y := yoe + era * 400;
  var doy := doe - (365 * yoe + yoe / 4 - yoe / 100);
  var mp := (5 * doy + 2) / 153;
  var d := doy - (153 * mp + 2) / 5 + 1;
  var m := mp + (if mp < 10 then 3 else -9);
  var yr := y + (if m <= 2 then 1 else 0);
  (yr, m, d)
}

function ParseDate(s: seq<int>): Opt<int>
{
  if |s| != 10 || s[4] != 45 || s[7] != 45 then None
  else if !(NumDigits(s, 0, 4) && NumDigits(s, 5, 7) && NumDigits(s, 8, 10)) then None
  else
    var y := DigVal(s[0]) * 1000 + DigVal(s[1]) * 100 + DigVal(s[2]) * 10 + DigVal(s[3]);
    var mo := DigVal(s[5]) * 10 + DigVal(s[6]);
    var d := DigVal(s[8]) * 10 + DigVal(s[9]);
    if y < 1970 || y > 2999 || mo < 1 || mo > 12 || d < 1 || d > Dim(y, mo) then None
    else Some(DaysFromCivil(y, mo, d))
}

function ParseInstant(s: seq<int>): Opt<int>
{
  if |s| != 20 || s[10] != 84 || s[19] != 90 || s[13] != 58 || s[16] != 58 then None
  else if !NumDigits(s, 11, 13) || !NumDigits(s, 14, 16) || !NumDigits(s, 17, 19) then None
  else
    match ParseDate(s[0..10])
    case None => None
    case Some(dn) =>
      var hh := DigVal(s[11]) * 10 + DigVal(s[12]);
      var mi := DigVal(s[14]) * 10 + DigVal(s[15]);
      var ss := DigVal(s[17]) * 10 + DigVal(s[18]);
      if hh > 23 || mi > 59 || ss > 59 then None
      else Some(dn * DAY + hh * 3600 + mi * 60 + ss)
}

function ParseClock(s: seq<int>): Opt<int>
{
  if |s| != 5 || s[2] != 58 then None
  else if !NumDigits(s, 0, 2) || !NumDigits(s, 3, 5) then None
  else
    var hh := DigVal(s[0]) * 10 + DigVal(s[1]);
    var mi := DigVal(s[3]) * 10 + DigVal(s[4]);
    if hh > 23 || mi > 59 then None else Some(hh * 3600 + mi * 60)
}

function NatText(n: nat): seq<int>
  decreases n
{
  if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10]
}

function IntText(n: int): seq<int>
{
  if n < 0 then [45] + NatText((-n) as nat) else NatText(n as nat)
}

function PadN(n: int, w: int): seq<int>
{
  var t := IntText(n);
  if |t| >= w then t else seq(w - |t|, _ => 48) + t
}

function Cat3(a: seq<int>, b: seq<int>, c: seq<int>): seq<int> { a + b + c }

// ── messages ──
function Concat(xs: seq<seq<int>>): seq<int>
  decreases |xs|
{
  if |xs| == 0 then [] else xs[0] + Concat(xs[1..])
}

function CodeOf(e: seq<int>): seq<int>
  decreases |e|
{
  if |e| == 0 || e[0] == 58 then [] else [e[0]] + CodeOf(e[1..])
}

function MsgWrongType(): seq<int> { U("REFUSED_INPUT_WRONG_TYPE: policy_parameters must be an object") }
function MsgTime(k: string): seq<int> { U("REFUSED_INPUT_TIME: " + k + " must be a strict UTC instant YYYY-MM-DDTHH:MM:SSZ with a valid calendar date") }
function MsgPrincipal(): seq<int> { U("REFUSED_INPUT_PRINCIPAL: principal_minor_units must be a positive integer string of at most 18 digits (a JSON number or a float is never accepted)") }
function MsgRate(): seq<int> { U("REFUSED_INPUT_RATE: funding_rate_bp must be an integer from 0 to 100000 basis points when present (a float or null is never accepted)") }
function MsgHorizon(): seq<int> { U("REFUSED_INPUT_HORIZON: horizon_days must be an integer from 1 to 60 when present") }
function MsgEnum(): seq<int> { U("REFUSED_INPUT_ENUM: cash_instrument must be exactly one of fiat_bank_money, stablecoin, deposit_token, future_instrument when present") }
function MsgCalMissing(): seq<int> { U("REFUSED_CALENDAR_MISSING: declare exactly one of cash_leg_open_windows or rail_calendar; the node carries no default rail calendar") }
function MsgCalAmb(): seq<int> { U("REFUSED_CALENDAR_AMBIGUOUS: declare cash_leg_open_windows or rail_calendar, not both") }
function MsgWinsArray(): seq<int> { U("REFUSED_CALENDAR_INVALID: cash_leg_open_windows must be an array of 1 to 500 windows") }
function MsgWinAt(i: int): seq<int> { U("REFUSED_CALENDAR_INVALID: cash_leg_open_windows[") + IntText(i) + U("] needs strict UTC open_utc < close_utc") }
function MsgCalObj(): seq<int> { U("REFUSED_CALENDAR_INVALID: rail_calendar must be an object") }
function MsgCalField(k: string): seq<int> { U("REFUSED_CALENDAR_INVALID: " + k + " must be a non-empty string up to 200 characters") }
function MsgCovers(): seq<int> { U("REFUSED_CALENDAR_INVALID: covers_from and covers_to must be valid YYYY-MM-DD dates with covers_from <= covers_to") }
function MsgRulesArray(): seq<int> { U("REFUSED_CALENDAR_INVALID: window_rules must be an array of 1 to 50 rules") }
function MsgRuleAt(i: int): seq<int> { U("REFUSED_CALENDAR_INVALID: window_rules[") + IntText(i) + U("] must carry weekdays (distinct integers 0 to 6), open_day_offset -1 or 0, close_day_offset 0 or 1, HH:MM open_local and close_local, and close strictly after open") }
function MsgSegsArray(): seq<int> { U("REFUSED_CALENDAR_INVALID: utc_offset_segments must be an array of 1 to 100 segments") }
function MsgSegAt(i: int): seq<int> { U("REFUSED_CALENDAR_INVALID: utc_offset_segments[") + IntText(i) + U("] must carry valid from_date <= to_date and an integer offset_minutes from -720 to 840") }
function MsgOverlap(): seq<int> { U("REFUSED_CALENDAR_INVALID: utc_offset_segments overlap") }
function MsgHolsArray(): seq<int> { U("REFUSED_CALENDAR_INVALID: holidays must be an array of at most 400 YYYY-MM-DD dates (empty is allowed)") }
function MsgHolAt(i: int): seq<int> { U("REFUSED_CALENDAR_INVALID: holidays[") + IntText(i) + U("] is not a valid YYYY-MM-DD date") }
function MsgNotCovered(a: seq<int>, b: seq<int>): seq<int> { U("REFUSED_CALENDAR_NOT_COVERED: the calendar covers ") + a + U(" to ") + b + U(", which does not reach the token leg day plus the horizon") }
function MsgOffset(d: seq<int>): seq<int> { U("REFUSED_CALENDAR_OFFSET_UNDECLARED: no utc_offset_segments entry covers a window endpoint near ") + d }

function VText(s: string): seq<int> { U(s) }
function VSafe(s: string): seq<int> { U(s) }
function VDay(s: string): seq<int> { U(s) }
function VCarryRound(): seq<int> { U("half-even") }
function VDayCount(): seq<int> { U("ACT/365") }
function VAtomicPossible(): seq<int> { U("ATOMIC_POSSIBLE") }
function VWindowed(): seq<int> { U("WINDOWED") }
function VNoWindow(): seq<int> { U("NO_WINDOW_IN_HORIZON") }
function WRefused(): seq<int> { U("INPUT_REFUSED") }
function WLag(): seq<int> { U("CASH_LEG_LAGS_TOKEN_LEG") }
function WWeekend(): seq<int> { U("EXPOSURE_CROSSES_WEEKEND") }
function WNoWindow(): seq<int> { U("NO_CASH_WINDOW_IN_HORIZON") }
function WAfterAsOf(): seq<int> { U("TOKEN_LEG_AFTER_AS_OF") }
// ── principal text ──
function Pow10(n: int): int
  decreases n
  ensures Pow10(n) >= 1
{
  if n <= 0 then 1 else 10 * Pow10(n - 1)
}

function PValAt(s: seq<int>, i: int): int
  requires 0 <= i <= |s|
  decreases |s| - i
  ensures (forall j :: i <= j < |s| ==> 48 <= s[j] <= 57) ==> PValAt(s, i) >= 0
{
  if i == |s| then 0 else DigVal(s[i]) * Pow10(|s| - 1 - i) + PValAt(s, i + 1)
}

function PVal(s: seq<int>): int { PValAt(s, 0) }

function PrincipalOk(s: seq<int>): bool
{
  1 <= |s| && |s| <= 18 && 49 <= s[0] <= 57 && NumDigits(s, 1, |s|)
}

function Instrs(): seq<seq<int>>
{
  [U("fiat_bank_money"), U("stablecoin"), U("deposit_token"), U("future_instrument")]
}

function FloorDiv(a: int, b: int): int
  requires b > 0
{
  if a >= 0 then a / b else -((-a + b - 1) / b)
}

function IsoOf(sec: int): seq<int>
{
  var dn := FloorDiv(sec, DAY);
  var rem := sec - dn * DAY;
  var (y, mo, d) := CivilFromDays(dn);
  var hh := rem / 3600;
  var mi := (rem % 3600) / 60;
  var ss := rem % 60;
  PadN(y, 4) + [45] + PadN(mo, 2) + [45] + PadN(d, 2) + [84] + PadN(hh, 2) + [58] + PadN(mi, 2) + [58] + PadN(ss, 2) + [90]
}

function Weekday(dn: int): int { (dn + 4) % 7 }

function CrossesWeekend(a: int, b: int): bool
  decreases (if b > a then 1 else 0) + 1
{
  if b <= a then false
  else
    var d0 := FloorDiv(a, DAY);
    var d1 := FloorDiv(b - 1, DAY);
    ExistsWeekend(d0, d1)
}

function ExistsWeekend(d: int, d1: int): bool
  decreases (if d1 >= d then d1 - d + 1 else 0)
{
  if d > d1 then false
  else if Weekday(d) == 0 || Weekday(d) == 6 then true
  else ExistsWeekend(d + 1, d1)
}

// ── validation ──
datatype V1 = V1(errs: seq<seq<int>>, tokenT: Opt<int>, asOf: Opt<int>, principal: Opt<seq<int>>, rate: Opt<int>, horizon: int, instr: Opt<seq<int>>)

function InstantOf(x: Opt<J>): Opt<int>
{
  match x
  case None => None
  case Some(v) => if v.JStr? then ParseInstant(v.s) else None
}

function DateOf(x: Opt<J>): Opt<int>
{
  match x
  case None => None
  case Some(v) => if v.JStr? then ParseDate(v.s) else None
}

function ClockOf(x: Opt<J>): Opt<int>
{
  match x
  case None => None
  case Some(v) => if v.JStr? then ParseClock(v.s) else None
}

function V1of(pp: J): V1
{
  var tk := InstantOf(Get(pp, "token_leg_time"));
  var e1 := if tk.None? then [MsgTime("token_leg_time")] else [];
  var ao := InstantOf(Get(pp, "as_of"));
  var e2 := if ao.None? then [MsgTime("as_of")] else [];
  var prRaw := Get(pp, "principal_minor_units");
  var pr := match prRaw
            case None => None
            case Some(v) => if v.JStr? && PrincipalOk(v.s) then Some(v.s) else None;
  var e3 := if pr.None? then [MsgPrincipal()] else [];
  var rtRaw := Get(pp, "funding_rate_bp");
  var rt := match rtRaw
            case None => None
            case Some(v) => if v.JInt? && 0 <= v.i && v.i <= MAX_RATE_BP then Some(v.i) else None;
  var e4 := if rtRaw.Some? && rt.None? then [MsgRate()] else [];
  var hRaw := Get(pp, "horizon_days");
  var hz := match hRaw
            case None => DEFAULT_HORIZON
            case Some(v) => if v.JInt? && 1 <= v.i && v.i <= MAX_HORIZON then v.i else DEFAULT_HORIZON;
  var e5 := if hRaw.Some? && !(hRaw.v.JInt? && 1 <= hRaw.v.i && hRaw.v.i <= MAX_HORIZON) then [MsgHorizon()] else [];
  var inRaw := Get(pp, "cash_instrument");
  var ins := match inRaw
             case None => None
             case Some(v) => if v.JStr? && v.s in Instrs() then Some(v.s) else None;
  var e6 := if inRaw.Some? && ins.None? then [MsgEnum()] else [];
  V1(e1 + e2 + e3 + e4 + e5 + e6, tk, ao, pr, rt, hz, ins)
}

datatype WinRes = WinRes(errs: seq<seq<int>>, wins: Opt<seq<Win>>)

function ParseWinElt(e: J): Opt<Win>
{
  if !e.JObj? then None
  else
    var o := InstantOf(Get(e, "open_utc"));
    var c := InstantOf(Get(e, "close_utc"));
    if o.Some? && c.Some? && o.v < c.v then Some(Win(o.v, c.v)) else None
}

function ValWinsSeq(ws: seq<Win>, a: seq<J>, i: nat): WinRes
  decreases |a| - i
  ensures ValWinsSeq(ws, a, i).wins.Some? <==> ValWinsSeq(ws, a, i).errs == []
{
  if i >= |a| then WinRes([], Some(ws))
  else
    match ParseWinElt(a[i])
    case None => WinRes([MsgWinAt(i)], None)
    case Some(w) => ValWinsSeq(ws + [w], a, i + 1)
}

function ValWinsJ(w: J): WinRes
{
  if !(w.JArr? && 1 <= |w.a| && |w.a| <= MAX_WINDOWS) then WinRes([MsgWinsArray()], None)
  else ValWinsSeq([], w.a, 0)
}

function WdVal(j: J): int { if j.JInt? then j.i else 0 }

function WdVals(a: seq<J>): seq<int>
  decreases |a|
{
  if |a| == 0 then [] else [WdVal(a[0])] + WdVals(a[1..])
}

function WdValid(a: seq<J>): bool
{
  WdValidAt(a, 0)
}

function WdValidAt(a: seq<J>, i: nat): bool
  decreases |a| - i
{
  if i >= |a| then true
  else a[i].JInt? && 0 <= a[i].i && a[i].i <= 6 && WdValidAt(a, i + 1)
}

function WdDistinct(xs: seq<int>): bool
{
  (forall i, j :: 0 <= i < j < |xs| ==> xs[i] != xs[j])
}

function ParseRule(r: J): Opt<Rule>
{
  if !r.JObj? then None
  else
    var wds := Get(r, "weekdays");
    var odo := Get(r, "open_day_offset");
    var cdo := Get(r, "close_day_offset");
    var op := ClockOf(Get(r, "open_local"));
    var cl := ClockOf(Get(r, "close_local"));
    if wds.Some? && wds.v.JArr? && 1 <= |wds.v.a| && |wds.v.a| <= 7 && WdValid(wds.v.a)
       && odo.Some? && odo.v.JInt? && (odo.v.i == -1 || odo.v.i == 0)
       && cdo.Some? && cdo.v.JInt? && (cdo.v.i == 0 || cdo.v.i == 1)
       && op.Some? && cl.Some?
    then
      var wd := WdVals(wds.v.a);
      var oo := odo.v.i * DAY + op.v;
      var co := cdo.v.i * DAY + cl.v;
      if WdDistinct(wd) && co > oo then Some(Rule(wd, oo, co)) else None
    else None
}

function ValRulesSeq(rs: seq<Rule>, errs: seq<seq<int>>, a: seq<J>, i: nat): (seq<seq<int>>, seq<Rule>)
  decreases |a| - i
{
  if i >= |a| then (errs, rs)
  else
    match ParseRule(a[i])
    case Some(r) => ValRulesSeq(rs + [r], errs, a, i + 1)
    case None => ValRulesSeq(rs, errs + [MsgRuleAt(i)], a, i + 1)
}

function ValRulesJ(x: Opt<J>): (seq<seq<int>>, seq<Rule>)
{
  if !(x.Some? && x.v.JArr? && 1 <= |x.v.a| && |x.v.a| <= 50) then ([MsgRulesArray()], [])
  else ValRulesSeq([], [], x.v.a, 0)
}

function ParseSeg(s: J): Opt<Seg>
{
  if !s.JObj? then None
  else
    var f := DateOf(Get(s, "from_date"));
    var t := DateOf(Get(s, "to_date"));
    var off := Get(s, "offset_minutes");
    if f.Some? && t.Some? && f.v <= t.v && off.Some? && off.v.JInt? && -720 <= off.v.i && off.v.i <= 840
    then Some(Seg(f.v, t.v, off.v.i * 60))
    else None
}

function ValSegsSeq(ss: seq<Seg>, errs: seq<seq<int>>, a: seq<J>, i: nat): (seq<seq<int>>, seq<Seg>)
  decreases |a| - i
{
  if i >= |a| then (errs, ss)
  else
    match ParseSeg(a[i])
    case Some(s) => ValSegsSeq(ss + [s], errs, a, i + 1)
    case None => ValSegsSeq(ss, errs + [MsgSegAt(i)], a, i + 1)
}

function InsSeg(s: Seg, xs: seq<Seg>): seq<Seg>
  decreases |xs|
{
  if |xs| == 0 then [s]
  else if s.f < xs[0].f then [s] + xs
  else [xs[0]] + InsSeg(s, xs[1..])
}

function SortSegs(xs: seq<Seg>): seq<Seg>
  decreases |xs|
{
  if |xs| == 0 then []
  else InsSeg(xs[0], SortSegs(xs[1..]))
}

function SegOverlapAt(segs: seq<Seg>, i: nat): bool
  decreases |segs| - i
{
  if i + 1 >= |segs| then false
  else if segs[i + 1].f <= segs[i].t then true
  else SegOverlapAt(segs, i + 1)
}

function ValSegsJ(x: Opt<J>): (seq<seq<int>>, seq<Seg>)
{
  if !(x.Some? && x.v.JArr? && 1 <= |x.v.a| && |x.v.a| <= 100) then ([MsgSegsArray()], [])
  else
    var r := ValSegsSeq([], [], x.v.a, 0);
    var sorted := SortSegs(r.1);
    if SegOverlapAt(sorted, 0) then (r.0 + [MsgOverlap()], sorted) else (r.0, sorted)
}

function ValHolsSeq(ds: seq<int>, a: seq<J>, i: nat): (seq<seq<int>>, seq<int>)
  decreases |a| - i
{
  if i >= |a| then ([], ds)
  else
    var p := if a[i].JStr? then ParseDate(a[i].s) else None;
    match p
    case Some(d) => ValHolsSeq(ds + [d], a, i + 1)
    case None => ([MsgHolAt(i)], ds)
}

function ValHolsJ(x: Opt<J>): (seq<seq<int>>, seq<int>)
{
  if !(x.Some? && x.v.JArr? && |x.v.a| <= MAX_HOLIDAYS) then ([MsgHolsArray()], [])
  else ValHolsSeq([], x.v.a, 0)
}

function StrErrOf(c: J, k: string): seq<seq<int>>
{
  var g := Get(c, k);
  if g.Some? && g.v.JStr? && 1 <= |g.v.s| && |g.v.s| <= 200 then [] else [MsgCalField(k)]
}

function StrOf(c: J, k: string): seq<int>
{
  match Get(c, k)
  case Some(v) => if v.JStr? then v.s else []
  case None => []
}

datatype CalRes = CalRes(errs: seq<seq<int>>, cal: Opt<Cal>)

function ValCal(c: J): CalRes
{
  if !c.JObj? then CalRes([MsgCalObj()], None)
  else
    var eA := StrErrOf(c, "rail_id") + StrErrOf(c, "calendar_version") + StrErrOf(c, "source_pin");
    var cf := DateOf(Get(c, "covers_from"));
    var ct := DateOf(Get(c, "covers_to"));
    var eC := if cf.Some? && ct.Some? && cf.v <= ct.v then [] else [MsgCovers()];
    var wr := ValRulesJ(Get(c, "window_rules"));
    var sg := ValSegsJ(Get(c, "utc_offset_segments"));
    var hl := ValHolsJ(Get(c, "holidays"));
    var all := eA + eC + wr.0 + sg.0 + hl.0;
    if |all| > 0 then CalRes(all, None)
    else CalRes([], Some(Cal(StrOf(c, "rail_id"), StrOf(c, "calendar_version"), StrOf(c, "source_pin"), cf.v, ct.v, wr.1, sg.1, hl.1)))
}


function ValCalBranch(pp: J): (seq<seq<int>>, Opt<seq<Win>>, Opt<Cal>)
{
  var hw := Get(pp, "cash_leg_open_windows");
  var hc := Get(pp, "rail_calendar");
  if hw.None? && hc.None? then ([MsgCalMissing()], None, None)
  else if hw.Some? && hc.Some? then ([MsgCalAmb()], None, None)
  else if hw.Some? then
    var r := ValWinsJ(hw.v);
    (r.errs, r.wins, None)
  else
    var c := ValCal(hc.v);
    (c.errs, None, c.cal)
}

datatype VRes = VRes(errs: seq<seq<int>>, tokenT: Opt<int>, asOf: Opt<int>, principal: Opt<seq<int>>, rate: Opt<int>, horizon: int, instr: Opt<seq<int>>, wins: Opt<seq<Win>>, cal: Opt<Cal>)

function Validate(pp: J): VRes
{
  var a := V1of(pp);
  var b := ValCalBranch(pp);
  VRes(a.errs + b.0, a.tokenT, a.asOf, a.principal, a.rate, a.horizon, a.instr, b.1, b.2)
}

// hashability check that can be refused before validation: walks the whole value
// in sorted-key depth-first order, refusing a non-finite number or an unsafe integer,
// a depth past 504 or more than 199000 visited values
function MsgHashLimit(path: seq<int>, why: seq<int>): seq<int>
{ U("REFUSED_INPUT_HASH_LIMIT: ") + path + U(": ") + why }

function MsgHashUnsafe(path: seq<int>, why: seq<int>): seq<int>
{ U("REFUSED_INPUT_UNSAFE_NUMBER: ") + path + U(": ") + why }

function HWalkF(v: J, path: seq<int>, depth: int, n: int, fuel: nat): (Opt<seq<int>>, int)
  decreases fuel, 0
{
  if depth > 504 then (Some(MsgHashLimit(path, U("too_deep"))), n)
  else if fuel == 0 then (Some(MsgHashLimit(path, U("too_deep"))), n)
  else if n + 1 > 199000 then (Some(MsgHashLimit(path, U("too_many_values"))), n + 1)
  else if v.JNonFin? then (Some(MsgHashUnsafe(path, U("non_finite"))), n + 1)
  else if v.JUnsafeInt? then (Some(MsgHashUnsafe(path, U("unsafe_integer"))), n + 1)
  else if v.JArr? then HWalkSeqF(v.a, path, depth + 1, n + 1, 0, fuel - 1)
  else if v.JObj? then HWalkObjF(v.o, path, depth + 1, n + 1, 0, fuel - 1)
  else (None, n + 1)
}

function HWalkSeqF(a: seq<J>, path: seq<int>, depth: int, n: int, i: nat, fuel: nat): (Opt<seq<int>>, int)
  decreases fuel, |a| - i + 1
{
  if i >= |a| then (None, n)
  else
    match HWalkF(a[i], path + [91] + IntText(i) + [93], depth, n, fuel)
    case (Some(err), n2) => (Some(err), n2)
    case (None, n2) => HWalkSeqF(a, path, depth, n2, i + 1, fuel)
}

function HWalkObjF(o: seq<(seq<int>, J)>, path: seq<int>, depth: int, n: int, i: nat, fuel: nat): (Opt<seq<int>>, int)
  decreases fuel, |o| - i + 1
{
  if i >= |o| then (None, n)
  else
    match HWalkF(o[i].1, path + [46] + o[i].0, depth, n, fuel)
    case (Some(err), n2) => (Some(err), n2)
    case (None, n2) => HWalkObjF(o, path, depth, n2, i + 1, fuel)
}

function TopUnsafe(pp: J): Opt<seq<int>>
{
  HWalkF(pp, U("pp"), 1, 0, 504).0
}

// ── calendar expansion ──
function OffsetFor(segs: seq<Seg>, dn: int): Opt<int>
  decreases |segs|
{
  if |segs| == 0 then None
  else if segs[0].f <= dn && dn <= segs[0].t then Some(segs[0].off)
  else OffsetFor(segs[1..], dn)
}

function InInts(x: int, xs: seq<int>): bool
{
  x in xs
}

datatype CwRes = CwOk(wins: seq<Win>) | CwBad(day: int)

function DayWins(cal: Cal, d: int, wd: int, i: nat, acc: seq<Win>): CwRes
  decreases |cal.rules| - i
{
  if i >= |cal.rules| then CwOk(acc)
  else if !InInts(wd, cal.rules[i].wds) then DayWins(cal, d, wd, i + 1, acc)
  else
    var ol := d * DAY + cal.rules[i].oo;
    var cl := d * DAY + cal.rules[i].co;
    var od := FloorDiv(ol, DAY);
    var cd := FloorDiv(cl, DAY);
    var ro := OffsetFor(cal.segs, od);
    var rc := OffsetFor(cal.segs, cd);
    if ro.Some? && rc.Some? then DayWins(cal, d, wd, i + 1, acc + [Win(ol - ro.v, cl - rc.v)])
    else CwBad(od)
}

function CalWins(cal: Cal, d: int, hi: int, acc: seq<Win>): CwRes
  decreases hi - d + 1
{
  if d > hi then CwOk(acc)
  else if InInts(d, cal.hols) then CalWins(cal, d + 1, hi, acc)
  else
    match DayWins(cal, d, Weekday(d), 0, [])
    case CwBad(x) => CwBad(x)
    case CwOk(ws) => CalWins(cal, d + 1, hi, acc + ws)
}

// ── window selection and rounding ──
function InsWin(w: Win, xs: seq<Win>): seq<Win>
  decreases |xs|
{
  if |xs| == 0 then [w]
  else if w.o < xs[0].o || (w.o == xs[0].o && w.c <= xs[0].c) then [w] + xs
  else [xs[0]] + InsWin(w, xs[1..])
}

function SortWins(xs: seq<Win>): seq<Win>
  decreases |xs|
{
  if |xs| == 0 then []
  else InsWin(xs[0], SortWins(xs[1..]))
}

datatype Sel = Sel(v: seq<int>, op: Opt<int>, cl: Opt<int>)

function SelectWin(ws: seq<Win>, t: int, end: int, i: nat): Sel
  decreases |ws| - i
  ensures SelectWin(ws, t, end, i).op.Some? ==> SelectWin(ws, t, end, i).op.v >= t
{
  if i >= |ws| then Sel(VNoWindow(), None, None)
  else
    var w := ws[i];
    if w.o <= t && t < w.c then Sel(VAtomicPossible(), Some(t), Some(w.c))
    else if w.o > t && w.o <= end then Sel(VWindowed(), Some(w.o), Some(w.c))
    else if w.o > end then Sel(VNoWindow(), None, None)
    else SelectWin(ws, t, end, i + 1)
}

// The window choice rule written out separately from the body's helper:
// take the first window in open order that either contains t (open <= t < close,
// verdict ATOMIC_POSSIBLE with open = t and that window's close) or opens after t
// and no later than the horizon end (WINDOWED with that open and close); a window
// opening past the horizon ends the search. No window gives NO_WINDOW_IN_HORIZON.
function Pick(ws: seq<Win>, t: int, end: int, i: nat): Sel
  decreases |ws| - i
{
  if i >= |ws| then Sel(VNoWindow(), None, None)
  else
    var w := ws[i];
    if w.o <= t && t < w.c then Sel(VAtomicPossible(), Some(t), Some(w.c))
    else if w.o > t && w.o <= end then Sel(VWindowed(), Some(w.o), Some(w.c))
    else if w.o > end then Sel(VNoWindow(), None, None)
    else Pick(ws, t, end, i + 1)
}

lemma SelectWinIsPick(ws: seq<Win>, t: int, end: int, i: nat)
  ensures SelectWin(ws, t, end, i) == Pick(ws, t, end, i)
  decreases |ws| - i
{
  if i < |ws| {
    var w := ws[i];
    if w.o <= t && t < w.c {
    } else if w.o > t && w.o <= end {
    } else if w.o > end {
    } else {
      SelectWinIsPick(ws, t, end, i + 1);
    }
  }
}

function {:opaque} DivHalfEven(num: int, den: int): int
{
  if den <= 0 then 0
  else if num < 0 then -1
  else
    var q := num / den;
    var r := num % den;
    if r * 2 > den then q + 1
    else if r * 2 < den then q
    else if q % 2 == 0 then q else q + 1
}

// Carry cost text: half-even rounding of principal * exposure * rate / (10000 * 31536000).
function {:opaque} CarryText(pv: int, expo: int, rate: int): seq<int>
{
  IntText(DivHalfEven(pv * expo * rate, 10000 * YEAR_SECONDS))
}

lemma CarryTextOk(pv: int, expo: int, rate: int)
  ensures CarryText(pv, expo, rate) == IntText(DivHalfEven(pv * expo * rate, 10000 * YEAR_SECONDS))
{
  reveal CarryText();
}

// ── output construction ──
function RefusedOut(errs: seq<seq<int>>): Out
  requires |errs| > 0
{
  Out(false, errs, Some(CodeOf(errs[0])), None, None, None, None, None, None, VCarryRound(), VDayCount(), None,
      None, None, None, None, None, None, None, None, None, [WRefused()])
}

function EchoStr(pp: J, k: string): Opt<seq<int>>
{
  match Get(pp, k)
  case Some(v) => if v.JStr? then Some(v.s) else None
  case None => None
}

function OptStr(x: Opt<seq<int>>): Opt<seq<int>> { x }

function CalRailId(v: VRes): Opt<seq<int>> { if v.cal.Some? then Some(v.cal.v.railId) else None }
function CalVer(v: VRes): Opt<seq<int>> { if v.cal.Some? then Some(v.cal.v.calVer) else None }
function CalPin(v: VRes): Opt<seq<int>> { if v.cal.Some? then Some(v.cal.v.srcPin) else None }

lemma NumDigitsRange(s: seq<int>, a: int, b: int)
  requires 0 <= a && a <= b && b <= |s|
  requires NumDigits(s, a, b)
  ensures forall j :: a <= j < b ==> Dig(s[j])
  decreases b - a
{
  if a < b {
    NumDigitsRange(s, a + 1, b);
  }
}

lemma PrincipalDigits(s: seq<int>)
  requires PrincipalOk(s)
  ensures forall j :: 0 <= j < |s| ==> 48 <= s[j] <= 57
{
  NumDigitsRange(s, 1, |s|);
}

// ── specification view of the accepted path ──
function SpecT(pp: J): int
{
  match Validate(pp).tokenT
  case Some(t) => t
  case None => 0
}

function SpecHorizon(pp: J): int { Validate(pp).horizon }

function SpecEnd(pp: J): int { SpecT(pp) + SpecHorizon(pp) * DAY }

function SpecAsOf(pp: J): int
{
  match Validate(pp).asOf
  case Some(a) => a
  case None => 0
}

function SpecPrincipalText(pp: J): seq<int>
{
  match Validate(pp).principal
  case Some(s) => s
  case None => []
}

function SpecPrinc(pp: J): int { PVal(SpecPrincipalText(pp)) }

// Field rules written out separately from the body's validator: what each input
// field must satisfy for the request to be accepted.
function SpecV1of(pp: J): V1
{
  var tk := InstantOf(Get(pp, "token_leg_time"));
  var e1 := if tk.None? then [MsgTime("token_leg_time")] else [];
  var ao := InstantOf(Get(pp, "as_of"));
  var e2 := if ao.None? then [MsgTime("as_of")] else [];
  var prRaw := Get(pp, "principal_minor_units");
  var pr := match prRaw
            case None => None
            case Some(v) => if v.JStr? && 1 <= |v.s| && |v.s| <= 18 && 49 <= v.s[0] <= 57 && NumDigits(v.s, 1, |v.s|) then Some(v.s) else None;
  var e3 := if pr.None? then [MsgPrincipal()] else [];
  var rtRaw := Get(pp, "funding_rate_bp");
  var rt := match rtRaw
            case None => None
            case Some(v) => if v.JInt? && 0 <= v.i && v.i <= 100000 then Some(v.i) else None;
  var e4 := if rtRaw.Some? && rt.None? then [MsgRate()] else [];
  var hRaw := Get(pp, "horizon_days");
  var hz := match hRaw
            case None => 14
            case Some(v) => if v.JInt? && 1 <= v.i && v.i <= 60 then v.i else 14;
  var e5 := if hRaw.Some? && !(hRaw.v.JInt? && 1 <= hRaw.v.i && hRaw.v.i <= 60) then [MsgHorizon()] else [];
  var inRaw := Get(pp, "cash_instrument");
  var ins := match inRaw
             case None => None
             case Some(v) => if v.JStr? && v.s in Instrs() then Some(v.s) else None;
  var e6 := if inRaw.Some? && ins.None? then [MsgEnum()] else [];
  V1(e1 + e2 + e3 + e4 + e5 + e6, tk, ao, pr, rt, hz, ins)
}

lemma SpecV1ofEq(pp: J)
  ensures SpecV1of(pp) == V1of(pp)
{
}

function AcceptCond(pp: J): bool
{
  var v := Validate(pp);
  var t := SpecT(pp);
  var he := t + SpecHorizon(pp) * DAY;
  pp.JObj? && TopUnsafe(pp).None? && SpecV1of(pp).errs == [] &&
  (match v.wins
   case Some(w) => true
   case None =>
     match v.cal
     case Some(c) => !(t / DAY < c.covFrom || he / DAY > c.covTo) && CalWins(c, t / DAY - 2, he / DAY + 2, []).CwOk?
     case None => false)
}

lemma CalBranchOk(pp: J)
  ensures ValCalBranch(pp).1.Some? ==> ValCalBranch(pp).0 == []
  ensures ValCalBranch(pp).2.Some? ==> ValCalBranch(pp).0 == []
{
  var hw := Get(pp, "cash_leg_open_windows");
  var hc := Get(pp, "rail_calendar");
  if hw.None? && hc.None? {
  } else if hw.Some? && hc.Some? {
  } else if hw.Some? {
    var r := ValWinsJ(hw.v);
  } else {
    var c := ValCal(hc.v);
  }
}

lemma AcceptCondValid(pp: J)
  ensures AcceptCond(pp) ==> pp.JObj? && TopUnsafe(pp).None? && Validate(pp).errs == []
{
  if AcceptCond(pp) {
    SpecV1ofEq(pp);
    CalBranchOk(pp);
    var v := Validate(pp);
    var b := ValCalBranch(pp);
    assert v.errs == V1of(pp).errs + b.0;
    assert v.wins == b.1 && v.cal == b.2;
    if v.wins.Some? {
      assert b.0 == [];
    } else {
      assert v.cal.Some?;
      assert b.0 == [];
    }
    assert v.errs == [];
  }
}

function SpecWins(pp: J): seq<Win>
{
  var v := Validate(pp);
  var t := SpecT(pp);
  var he := t + SpecHorizon(pp) * DAY;
  match v.wins
  case Some(w) => SortWins(w)
  case None =>
    match v.cal
    case Some(c) =>
      SortWins(match CalWins(c, t / DAY - 2, he / DAY + 2, [])
                case CwOk(ws) => ws
                case CwBad(x) => [])
    case None => []
}

function SpecSel(pp: J): Sel { Pick(SpecWins(pp), SpecT(pp), SpecEnd(pp), 0) }

function SpecExpo(pp: J): Opt<int>
{
  match SpecSel(pp).op
  case Some(o) => Some(o - SpecT(pp))
  case None => None
}

function SpecPrincSec(pp: J): Opt<seq<int>>
{
  match SpecSel(pp).op
  case Some(o) => Some(IntText(SpecPrinc(pp) * (o - SpecT(pp))))
  case None => None
}

function SpecOpen(pp: J): Opt<seq<int>>
{
  match SpecSel(pp).op
  case Some(o) => Some(IsoOf(o))
  case None => None
}

function SpecClose(pp: J): Opt<seq<int>>
{
  match SpecSel(pp).cl
  case Some(c) => Some(IsoOf(c))
  case None => None
}

function SpecCarry(pp: J): Opt<seq<int>>
{
  match SpecSel(pp).op
  case Some(o) =>
    (match Validate(pp).rate
     case Some(r) => Some(IntText(DivHalfEven(SpecPrinc(pp) * (o - SpecT(pp)) * r, 10000 * YEAR_SECONDS)))
     case None => None)
  case None => None
}

function SpecWeekend(pp: J): Opt<bool>
{
  match SpecSel(pp).op
  case Some(o) => Some(CrossesWeekend(SpecT(pp), o))
  case None => None
}

function SpecRail(pp: J): Opt<seq<int>>
{
  match Validate(pp).cal
  case Some(c) => Some(c.railId)
  case None => None
}

function SpecCalVer(pp: J): Opt<seq<int>>
{
  match Validate(pp).cal
  case Some(c) => Some(c.calVer)
  case None => None
}

function SpecPin(pp: J): Opt<seq<int>>
{
  match Validate(pp).cal
  case Some(c) => Some(c.srcPin)
  case None => None
}

function SpecInstr(pp: J): Opt<seq<int>> { Validate(pp).instr }

function SpecRate(pp: J): Opt<int> { Validate(pp).rate }

function SpecWarns(pp: J): seq<seq<int>>
{
  (if SpecSel(pp).v == VWindowed() then [WLag()] else []) +
  (if SpecWeekend(pp) == Some(true) then [WWeekend()] else []) +
  (if SpecSel(pp).v == VNoWindow() then [WNoWindow()] else []) +
  (if SpecT(pp) > SpecAsOf(pp) then [WAfterAsOf()] else [])
}


function AcceptedLimits(pp: J): bool
{
  (match Get(pp, "cash_leg_open_windows")
   case Some(w) => w.JArr? && 1 <= |w.a| && |w.a| <= 500
   case None => true) &&
  (match Get(pp, "rail_calendar")
   case Some(c) => c.JObj? &&
     (match Get(c, "window_rules")
      case Some(r) => r.JArr? && 1 <= |r.a| && |r.a| <= 50
      case None => false) &&
     (match Get(c, "utc_offset_segments")
      case Some(sg) => sg.JArr? && 1 <= |sg.a| && |sg.a| <= 100
      case None => false) &&
     (match Get(c, "holidays")
      case Some(h) => h.JArr? && |h.a| <= 400
      case None => false)
   case None => true)
}

function SpecRateDirect(pp: J): Opt<int>
{
  match Get(pp, "funding_rate_bp")
  case Some(v) => if v.JInt? && 0 <= v.i && v.i <= 100000 then Some(v.i) else None
  case None => None
}

function SpecHorizonDirect(pp: J): int
{
  match Get(pp, "horizon_days")
  case Some(v) => if v.JInt? && 1 <= v.i && v.i <= 60 then v.i else 14
  case None => 14
}


lemma AcceptLimitsLemma(pp: J)
  requires Validate(pp).errs == []
  ensures AcceptedLimits(pp)
{
  var hw := Get(pp, "cash_leg_open_windows");
  var hc := Get(pp, "rail_calendar");
  if hw.Some? {
    if !(hw.v.JArr? && 1 <= |hw.v.a| && |hw.v.a| <= MAX_WINDOWS) {
      assert ValWinsJ(hw.v).errs != [];
    }
  }
  if hc.Some? {
    var c := hc.v;
    if !c.JObj? { assert ValCal(c).errs != []; }
    else {
      var wr := Get(c, "window_rules");
      var sg := Get(c, "utc_offset_segments");
      var hl := Get(c, "holidays");
      if !(wr.Some? && wr.v.JArr? && 1 <= |wr.v.a| && |wr.v.a| <= 50) { assert ValRulesJ(wr).0 != []; }
      if !(sg.Some? && sg.v.JArr? && 1 <= |sg.v.a| && |sg.v.a| <= 100) { assert ValSegsJ(sg).0 != []; }
      if !(hl.Some? && hl.v.JArr? && |hl.v.a| <= MAX_HOLIDAYS) { assert ValHolsJ(hl).0 != []; }
    }
  }
}

method TwinCompute(pp: J) returns (o: Out)
  // refusal for a non-object policy_parameters
  ensures !pp.JObj? ==> o.validInput == false && o.domainErrors == [MsgWrongType()] && o.refusalCode == Some(CodeOf(MsgWrongType()))
  // refusal for non-finite or unsafe numbers in the top-level numeric fields
  ensures pp.JObj? && TopUnsafe(pp).Some? ==> o.validInput == false && o.domainErrors == [TopUnsafe(pp).v] && o.refusalCode == Some(CodeOf(TopUnsafe(pp).v))
  // refusal for field and calendar validation errors
  ensures pp.JObj? && TopUnsafe(pp).None? && Validate(pp).errs != [] ==> o.validInput == false && o.domainErrors == Validate(pp).errs && o.refusalCode == Some(CodeOf(Validate(pp).errs[0]))
  // every refusal mirrors the refused payload shape
  ensures !o.validInput ==> o.warnings == [WRefused()] && o.carryRounding == VCarryRound() && o.dayCount == VDayCount() && o.verdict.None? && o.exposureSeconds.None? && o.exposurePrincipalSeconds.None? && o.nextOpen.None? && o.nextClose.None? && o.carry.None? && o.crossesWeekend.None? && o.railId.None? && o.calendarVersion.None? && o.sourcePin.None? && o.cashInstrument.None? && o.tokenLegTime.None? && o.asOf.None? && o.principalRaw.None? && o.fundingRateOut.None? && o.horizonOut.None? && o.domainErrors != []
  // constant fields
  ensures o.carryRounding == VCarryRound()
  ensures o.dayCount == VDayCount()
  // accepted path: envelope and verdict
  ensures AcceptCond(pp) ==> o.validInput == true && o.domainErrors == [] && o.refusalCode == None && o.verdict == Some(SpecSel(pp).v)
  // accepted path: exposure in seconds
  ensures AcceptCond(pp) ==> o.exposureSeconds == SpecExpo(pp)
  // accepted path: principal-seconds product as a decimal string
  ensures AcceptCond(pp) ==> o.exposurePrincipalSeconds == SpecPrincSec(pp)
  // accepted path: next cash window open instant
  ensures AcceptCond(pp) ==> o.nextOpen == SpecOpen(pp)
  // accepted path: next cash window close instant
  ensures AcceptCond(pp) ==> o.nextClose == SpecClose(pp)
  // accepted path: carry cost, round half-even over 10000 * 31536000
  ensures AcceptCond(pp) ==> o.carry == SpecCarry(pp)
  // accepted path: whether the exposure spans a Saturday or Sunday (UTC)
  ensures AcceptCond(pp) ==> o.crossesWeekend == SpecWeekend(pp)
  // accepted path: warnings list in kernel order
  ensures AcceptCond(pp) ==> o.warnings == SpecWarns(pp)
  // accepted path: calendar pass-through fields
  ensures AcceptCond(pp) ==> o.railId == SpecRail(pp)
  ensures AcceptCond(pp) ==> o.calendarVersion == SpecCalVer(pp)
  ensures AcceptCond(pp) ==> o.sourcePin == SpecPin(pp)
  // accepted path: echoed input fields
  ensures AcceptCond(pp) ==> o.cashInstrument == SpecInstr(pp)
  ensures AcceptCond(pp) ==> o.tokenLegTime == EchoStr(pp, "token_leg_time")
  ensures AcceptCond(pp) ==> o.asOf == EchoStr(pp, "as_of")
  ensures AcceptCond(pp) ==> o.principalRaw == EchoStr(pp, "principal_minor_units")
  ensures AcceptCond(pp) ==> o.fundingRateOut == SpecRateDirect(pp)
  ensures AcceptCond(pp) ==> o.horizonOut == Some(SpecHorizonDirect(pp))
  ensures AcceptCond(pp) ==> AcceptedLimits(pp)
{
  if !pp.JObj? {
    o := RefusedOut([MsgWrongType()]);
  } else if TopUnsafe(pp).Some? {
    o := RefusedOut([TopUnsafe(pp).v]);
  } else {
    var v := Validate(pp);
    if v.errs != [] {
      o := RefusedOut(v.errs);
    } else {
      var t := v.tokenT.v;
      var asOf := v.asOf.v;
      var prStr := v.principal.v;
      var horizon := v.horizon;
      var horizonEnd := t + horizon * DAY;
      var winsOpt: Opt<seq<Win>> := v.wins;
      var refused := false;
      if winsOpt.None? {
        var cal := v.cal.v;
        if t / DAY < cal.covFrom || horizonEnd / DAY > cal.covTo {
          o := RefusedOut([MsgNotCovered(IsoOf(cal.covFrom * DAY)[..10], IsoOf(cal.covTo * DAY)[..10])]);
          refused := true;
        } else {
          match CalWins(cal, t / DAY - 2, horizonEnd / DAY + 2, [])
          case CwBad(x) =>
            o := RefusedOut([MsgOffset(IsoOf(x * DAY)[..10])]);
            refused := true;
          case CwOk(ws) => winsOpt := Some(ws);
        }
      }
      if !refused {
        var sorted := SortWins(winsOpt.v);
        var sel := SelectWin(sorted, t, horizonEnd, 0);
        var expo := if sel.op.Some? then sel.op.v - t else 0;
        var weekend: Opt<bool> := if sel.op.Some? then Some(CrossesWeekend(t, sel.op.v)) else None;
        PrincipalDigits(prStr);
        var pv := PVal(prStr);
        assert pv >= 0;
        assert sel.op.Some? ==> expo >= 0;
        assert expo >= 0;
        // Connect the computed selection and values to the separate specification.
        assert t == SpecT(pp) && horizon == SpecHorizon(pp) && horizonEnd == SpecEnd(pp);
        assert asOf == SpecAsOf(pp);
        assert prStr == SpecPrincipalText(pp);
        assert pv == SpecPrinc(pp);
        assert sorted == SpecWins(pp);
        SelectWinIsPick(sorted, t, horizonEnd, 0);
        assert sel == Pick(sorted, t, horizonEnd, 0);
        assert sel == SpecSel(pp);
        assert sel.op == SpecSel(pp).op && sel.cl == SpecSel(pp).cl && sel.v == SpecSel(pp).v;
        if sel.op.Some? {
          assert expo == sel.op.v - SpecT(pp);
          assert sel.op.v == SpecSel(pp).op.v;
          if v.rate.Some? {
            assert pv * expo * v.rate.v == SpecPrinc(pp) * (SpecSel(pp).op.v - SpecT(pp)) * v.rate.v;
          }
        }
        if sel.op.Some? && v.rate.Some? {
          CarryTextOk(pv, expo, v.rate.v);
        }
        var psec: Opt<seq<int>> := if sel.op.Some? then Some(IntText(pv * expo)) else None;
        var carry: Opt<seq<int>> := if sel.op.Some? && v.rate.Some? then Some(CarryText(pv, expo, v.rate.v)) else None;
        AcceptLimitsLemma(pp);
        var ws: seq<seq<int>> := (if sel.v == VWindowed() then [WLag()] else []) + (if weekend == Some(true) then [WWeekend()] else []) + (if sel.v == VNoWindow() then [WNoWindow()] else []) + (if t > asOf then [WAfterAsOf()] else []);
        o := Out(true, [], None, Some(sel.v),
                 if sel.op.Some? then Some(expo) else None,
                 psec,
                 if sel.op.Some? then Some(IsoOf(sel.op.v)) else None,
                 if sel.cl.Some? then Some(IsoOf(sel.cl.v)) else None,
                 carry, VCarryRound(), VDayCount(), weekend,
                 CalRailId(v), CalVer(v), CalPin(v), OptStr(v.instr),
                 EchoStr(pp, "token_leg_time"), EchoStr(pp, "as_of"), EchoStr(pp, "principal_minor_units"),
                 v.rate, Some(horizon), ws);
      }
    }
  }
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  hide *;
  var o := TwinCompute(pp);
  assert !pp.JObj? ==> o.validInput == false && o.domainErrors == [MsgWrongType()] && o.refusalCode == Some(CodeOf(MsgWrongType()));
  assert pp.JObj? && TopUnsafe(pp).Some? ==> o.validInput == false && o.domainErrors == [TopUnsafe(pp).v] && o.refusalCode == Some(CodeOf(TopUnsafe(pp).v));
  assert pp.JObj? && TopUnsafe(pp).None? && Validate(pp).errs != [] ==> o.validInput == false && o.domainErrors == Validate(pp).errs && o.refusalCode == Some(CodeOf(Validate(pp).errs[0]));
  assert !o.validInput ==> o.warnings == [WRefused()] && o.carryRounding == VCarryRound() && o.dayCount == VDayCount() && o.verdict.None? && o.exposureSeconds.None? && o.exposurePrincipalSeconds.None? && o.nextOpen.None? && o.nextClose.None? && o.carry.None? && o.crossesWeekend.None? && o.railId.None? && o.calendarVersion.None? && o.sourcePin.None? && o.cashInstrument.None? && o.tokenLegTime.None? && o.asOf.None? && o.principalRaw.None? && o.fundingRateOut.None? && o.horizonOut.None? && o.domainErrors != [];
  assert o.carryRounding == VCarryRound();
  assert o.dayCount == VDayCount();
  assert AcceptCond(pp) ==> o.validInput == true && o.domainErrors == [] && o.refusalCode == None && o.verdict == Some(SpecSel(pp).v);
  assert AcceptCond(pp) ==> o.exposureSeconds == SpecExpo(pp);
  assert AcceptCond(pp) ==> o.exposurePrincipalSeconds == SpecPrincSec(pp);
  assert AcceptCond(pp) ==> o.nextOpen == SpecOpen(pp);
  assert AcceptCond(pp) ==> o.nextClose == SpecClose(pp);
  assert AcceptCond(pp) ==> o.carry == SpecCarry(pp);
  assert AcceptCond(pp) ==> o.crossesWeekend == SpecWeekend(pp);
  assert AcceptCond(pp) ==> o.warnings == SpecWarns(pp);
  assert AcceptCond(pp) ==> o.railId == SpecRail(pp);
  assert AcceptCond(pp) ==> o.calendarVersion == SpecCalVer(pp);
  assert AcceptCond(pp) ==> o.sourcePin == SpecPin(pp);
  assert AcceptCond(pp) ==> o.cashInstrument == SpecInstr(pp);
  assert AcceptCond(pp) ==> o.tokenLegTime == EchoStr(pp, "token_leg_time");
  assert AcceptCond(pp) ==> o.asOf == EchoStr(pp, "as_of");
  assert AcceptCond(pp) ==> o.principalRaw == EchoStr(pp, "principal_minor_units");
  assert AcceptCond(pp) ==> o.fundingRateOut == SpecRateDirect(pp);
  assert AcceptCond(pp) ==> o.horizonOut == Some(SpecHorizonDirect(pp));
  assert AcceptCond(pp) ==> AcceptedLimits(pp);
}

// ── witness lemmas on concrete example values ──
lemma WitnessCalendarDays()
  ensures ParseDate(U("1970-01-01")) == Some(0)
  ensures ParseDate(U("2026-10-01")) == Some(20727)
  ensures ParseDate(U("2026-10-06")) == Some(20732)
  ensures ParseDate(U("2026-02-29")) == None
  ensures Weekday(20732) == 2
{
}

lemma WitnessClocksAndInstants()
  ensures ParseInstant(U("2026-10-06T12:00:00Z")) == Some(1791288000)
  ensures ParseInstant(U("2026-10-06T24:00:00Z")) == None
  ensures ParseClock(U("19:00")) == Some(68400)
  ensures ParseClock(U("24:00")) == None
{
}

lemma WitnessRoundingAndExposure()
  ensures DivHalfEven(438000 * 3600 * 100, 10000 * 31536000) == 0
  ensures DivHalfEven(438000 * 3600 * 300, 10000 * 31536000) == 2
  ensures PVal(U("438000")) == 438000
{
  reveal DivHalfEven();
  assert DivHalfEven(438000 * 3600 * 100, 10000 * 31536000) == 0;
  assert DivHalfEven(438000 * 3600 * 300, 10000 * 31536000) == 2;
}

lemma WitnessExposureRest()
  ensures PVal(U("438000")) == 438000
  ensures CrossesWeekend(1790985600, 1791162000) == true
  ensures CrossesWeekend(1791288000, 1791288000) == false
{
}

lemma WitnessRouting()
  ensures SelectWin([Win(1791291600, 1791295200)], 1791288000, 1791288000 + 14 * DAY, 0) == Sel(VWindowed(), Some(1791291600), Some(1791295200))
  ensures SelectWin(SortWins([Win(1791286800, 1791295200), Win(1791210000, 1791288000)]), 1791283200, 1791283200 + 14 * DAY, 0) == Sel(VAtomicPossible(), Some(1791283200), Some(1791288000))
  ensures SelectWin([], 1791283200, 1791283200 + 14 * DAY, 0) == Sel(VNoWindow(), None, None)
{
}
