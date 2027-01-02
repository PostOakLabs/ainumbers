// Model of an agent spend policy simulator.
// Text is a sequence of UTF-16 code units.
// Number inputs carry the computer's exact stored double value as a real.
// fl is the computer's rounding: it maps a real number to the nearest double value (ties to even).
// fl is supplied by the driver and taken as given. Every arithmetic step applies fl in tool order.
// The pseudo-random numbers are supplied by the driver as the list of draws the tool takes, in order.
type str = seq<int>
datatype J = JUndef | JNull | JBool(b: bool) | JNum(r: real) | JStr(s: str) | JArr(a: seq<J>) | JObj(ks: seq<str>, vs: seq<J>) | JNaN | JPosInf | JNegInf
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str decreases |t| ensures |U(t)| == |t| { if |t| == 0 then [] else [t[0] as int] + U(t[1..]) }
function FindK(ks: seq<str>, vs: seq<J>, k: str): J decreases |ks| {
  if |ks| == 0 then JUndef
  else if ks[0] == k then (if |vs| > 0 then vs[0] else JUndef)
  else FindK(ks[1..], if |vs| > 0 then vs[1..] else [], k)
}
function Prop(v: J, k: str): J { match v case JObj(ks, vs) => FindK(ks, vs, k) case _ => JUndef }

// ---- pools ----
const M0: str := U("Amazon Web Services")
const M1: str := U("Google Cloud")
const M2: str := U("Stripe")
const M3: str := U("Twilio")
const M4: str := U("Notion")
const M5: str := U("Slack")
const M6: str := U("GitHub")
const M7: str := U("Figma")
const M8: str := U("Zoom")
const M9: str := U("Salesforce")
const M10: str := U("Microsoft Azure")
const M11: str := U("OpenAI")
const M12: str := U("Anthropic")
const M13: str := U("Vercel")
const M14: str := U("PlanetScale")
const M15: str := U("Linear")
const M16: str := U("Retool")
const M17: str := U("Airtable")
const M18: str := U("Loom")
const M19: str := U("DocuSign")
const MERCHANTS: seq<str> := [M0, M1, M2, M3, M4, M5, M6, M7, M8, M9, M10, M11, M12, M13, M14, M15, M16, M17, M18, M19]
const CAT0: str := U("Cloud Infrastructure")
const CAT1: str := U("SaaS Subscription")
const CAT2: str := U("AI / ML Services")
const CAT3: str := U("Communication")
const CAT4: str := U("Developer Tools")
const CAT5: str := U("Design")
const CAT6: str := U("Analytics")
const CAT7: str := U("Security")
const CAT8: str := U("Payments Infrastructure")
const CAT9: str := U("HR / Ops")
const CATEGORIES: seq<str> := [CAT0, CAT1, CAT2, CAT3, CAT4, CAT5, CAT6, CAT7, CAT8, CAT9]
const METHOD0: str := U("x402")
const METHOD1: str := U("card")
const METHOD2: str := U("ACH")
const METHOD3: str := U("wire")
const METHOD4: str := U("stablecoin")
const METHODS: seq<str> := [METHOD0, METHOD1, METHOD2, METHOD3, METHOD4]
const F_PTX: str := U("EXCEEDS_PER_TX_LIMIT")
const F_DAILY: str := U("EXCEEDS_DAILY_LIMIT")
const F_MONTHLY: str := U("EXCEEDS_MONTHLY_LIMIT")
const F_BCAT: str := U("BLOCKED_CATEGORY")
const F_BMER: str := U("BLOCKED_MERCHANT")
const F_METHOD: str := U("METHOD_NOT_ALLOWED")
const F_HOUR: str := U("OUTSIDE_PERMITTED_HOURS")

function PAt(p: seq<str>, i: int): str { if 0 <= i < |p| then p[i] else [] }

// ---- number guards and conversions ----
// A numeric input is used only when it is a finite number; otherwise the default is used.
function NumOr(v: J, d: real): real { match v case JNum(r) => r case _ => d }
function K03(fl: real -> real): real { fl(3.0 / 10.0) }
function K09(fl: real -> real): real { fl(9.0 / 10.0) }
function K020(fl: real -> real): real { fl(2.0 / 10.0) }
function K040(fl: real -> real): real { fl(4.0 / 10.0) }
function K015(fl: real -> real): real { fl(15.0 / 100.0) }
function K005(fl: real -> real): real { fl(5.0 / 100.0) }
function K010(fl: real -> real): real { fl(1.0 / 10.0) }
function K050(fl: real -> real): real { fl(5.0 / 10.0) }

function HnpOf(pp: J, fl: real -> real): real { NumOr(Prop(pp, U("hnp_ratio")), K005(fl)) }
function ChaosOf(pp: J, fl: real -> real): real { NumOr(Prop(pp, U("chaos")), K020(fl)) }
function DripOf(pp: J, fl: real -> real): real { NumOr(Prop(pp, U("drip_freq")), K010(fl)) }
function NTotal(pp: J): real
  ensures NTotal(pp) >= 10.0 && NTotal(pp) <= 2000.0
{
  var g := NumOr(Prop(pp, U("n_txns")), 200.0);
  if g < 10.0 then 10.0 else if g > 2000.0 then 2000.0 else g
}
function CeilInt(r: real): int {
  var f := r.Floor;
  if (f as real) == r then f else f + 1
}
function FloorI(r: real): int { r.Floor }

// Round to two decimal places as (x).toFixed(2) converted back to a number.
function Round2(x: real, fl: real -> real): real {
  var t := fl(1000000000000000000000.0);
  if x >= t || x <= -t then x
  else
    var n := (x * 100.0 + 0.5).Floor;
    fl((n as real) / 100.0)
}

// ---- string helpers ----
function TrimSubstr(s: str, t: str, i: int): bool requires 0 <= i decreases |s| - i {
  if i + |t| > |s| then false else if s[i..i + |t|] == t then true else TrimSubstr(s, t, i + 1)
}
function ContainsSub(s: str, t: str): bool { if |t| == 0 then true else TrimSubstr(s, t, 0) }
function MemberStr(xs: seq<str>, s: str): bool { exists i :: 0 <= i < |xs| && xs[i] == s }
function IsStrEq(v: J, s: str): bool { match v case JStr(t) => t == s case _ => false }
function MemberJ(xs: seq<J>, s: str): bool { exists i :: 0 <= i < |xs| && IsStrEq(xs[i], s) }

function Blocks(v: J, s: str): bool {
  match v
  case JArr(a) => MemberJ(a, s)
  case JStr(t) => ContainsSub(t, s)
  case _ => false
}
function Truthy(v: J): bool {
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(r) => r != 0.0
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_, _) => true
  case JNaN => false
  case JPosInf => true
  case JNegInf => true
}
function IncludesVal(v: J, s: str): bool {
  match v
  case JArr(a) => MemberJ(a, s)
  case JStr(t) => ContainsSub(t, s)
  case _ => false
}
function AllowedNotMet(am: J, m: str): bool { Truthy(am) && !IncludesVal(am, m) }
// JavaScript number conversion for strings used in relational comparison.
datatype NR = NRNum(r: real) | NRNan | NRPosInf | NRNegInf
function IsWS(c: int): bool {
  c == 9 || c == 10 || c == 11 || c == 12 || c == 13 || c == 32 || c == 160 || c == 0x1680 || (0x2000 <= c && c <= 0x200A) || c == 0x2028 || c == 0x2029 || c == 0x202F || c == 0x205F || c == 0x3000 || c == 0xFEFF
}
function TrimLeadS(s: str): str decreases |s| { if |s| > 0 && IsWS(s[0]) then TrimLeadS(s[1..]) else s }
function TrimTrailS(s: str): str decreases |s| { if |s| > 0 && IsWS(s[|s| - 1]) then TrimTrailS(s[..|s| - 1]) else s }
function TrimJS(s: str): str { TrimLeadS(TrimTrailS(s)) }
function DigV(c: int): int { if 48 <= c <= 57 then c - 48 else -1 }
function AllDigS(s: str, i: int): bool requires 0 <= i decreases |s| - i { if i >= |s| then true else DigV(s[i]) >= 0 && AllDigS(s, i + 1) }
function FindE2(s: str, i: int): int requires 0 <= i ensures FindE2(s, i) == -1 || (i <= FindE2(s, i) < |s|) decreases |s| - i { if i >= |s| then -1 else if s[i] == 101 || s[i] == 69 then i else FindE2(s, i + 1) }
function FindD2(s: str, i: int): int requires 0 <= i ensures FindD2(s, i) == -1 || (i <= FindD2(s, i) < |s|) decreases |s| - i { if i >= |s| then -1 else if s[i] == 46 then i else FindD2(s, i + 1) }
function Pow10Int(n: int): int decreases n { if n <= 0 then 1 else 10 * Pow10Int(n - 1) }
function Pow10R(n: int): real decreases n ensures Pow10R(n) > 0.0 { if n <= 0 then 1.0 else 10.0 * Pow10R(n - 1) }
function Pow10RS(e: int): real { if e >= 0 then Pow10R(e) else 1.0 / Pow10R(-e) }
function NatVal(s: str, i: int): int requires 0 <= i decreases |s| - i { if i >= |s| then 0 else DigV(s[i]) * Pow10Int(|s| - 1 - i) + NatVal(s, i + 1) }
function FirstNZ2(s: str, i: int): int requires 0 <= i <= |s| ensures i <= FirstNZ2(s, i) <= |s| decreases |s| - i { if i >= |s| then i else if s[i] == 48 then FirstNZ2(s, i + 1) else i }
function IntOf2(s: str, i: int): int requires 0 <= i decreases |s| - i { if i >= |s| then 0 else DigV(s[i]) * Pow10Int(|s| - 1 - i) + IntOf2(s, i + 1) }
function LitCI2(s: str, t: string, i: int): bool requires 0 <= i decreases |s| - i {
  if i >= |s| then true else i < |t| && LowerCh2(s[i]) == LowerCh2(t[i] as int) && LitCI2(s, t, i + 1)
}
function LowerCh2(c: int): int { if 65 <= c <= 90 then c + 32 else c }
function EqLit(s: str, t: string): bool { |s| == |t| && LitCI2(s, t, 0) }
function HexV(c: int): int { if 48 <= c <= 57 then c - 48 else if 65 <= c <= 70 then c - 55 else if 97 <= c <= 102 then c - 87 else -1 }
function AllHex(s: str, i: int): bool requires 0 <= i decreases |s| - i { if i >= |s| then true else HexV(s[i]) >= 0 && AllHex(s, i + 1) }
function Pow16(n: int): int decreases n { if n <= 0 then 1 else 16 * Pow16(n - 1) }
function HexVal(s: str, i: int): int requires 0 <= i decreases |s| - i { if i >= |s| then 0 else HexV(s[i]) * Pow16(|s| - 1 - i) + HexVal(s, i + 1) }
function ParseDecJS(body: str, neg: bool, fl: real -> real): NR {
  var ep := FindE2(body, 0);
  var mant := if ep >= 0 then body[..ep] else body;
  var ex := if ep >= 0 then body[ep + 1..] else [];
  var dp := FindD2(mant, 0);
  var whole := if dp >= 0 then mant[..dp] else mant;
  var frac := if dp >= 0 then mant[dp + 1..] else [];
  if (|whole| == 0 && |frac| == 0) || (|whole| > 0 && !AllDigS(whole, 0)) || (|frac| > 0 && !AllDigS(frac, 0)) then NRNan
  else
    var exNeg := |ex| > 0 && ex[0] == 45;
    var exBody := if |ex| > 0 && (ex[0] == 45 || ex[0] == 43) then ex[1..] else ex;
    if ep >= 0 && (|exBody| == 0 || !AllDigS(exBody, 0)) then NRNan
    else
      var ds := whole + frac;
      var k := FirstNZ2(ds, 0);
      if k >= |ds| then NRNum(0.0)
      else
        var ne := if exNeg then -NatVal(exBody, 0) else NatVal(exBody, 0);
        var e2 := ne - |frac| as int;
        if e2 > 400 then (if neg then NRNegInf else NRPosInf)
        else if e2 < -400 then NRNum(0.0)
        else
          var ip := IntOf2(ds, k);
          var v := (ip as real) * Pow10RS(e2);
          var w := fl(v);
          NRNum(if neg then -w else w)
}
function ParseJS(s: str, fl: real -> real): NR {
  var t := TrimJS(s);
  if |t| == 0 then NRNum(0.0)
  else
    var neg := t[0] == 45;
    var body := if t[0] == 45 || t[0] == 43 then t[1..] else t;
    if EqLit(body, "Infinity") then (if neg then NRNegInf else NRPosInf)
    else if EqLit(body, "NaN") then NRNan
    else if |body| >= 2 && body[0] == 48 && (body[1] == 120 || body[1] == 88) && AllHex(body, 2) then
      var hv := HexVal(body, 2);
      NRNum(if neg then -(hv as real) else (hv as real))
    else ParseDecJS(body, neg, fl)
}
function RelLT(h: int, v: J, fl: real -> real): bool {
  match v
  case JNum(r) => (h as real) < r
  case JNull => (h as real) < 0.0
  case JBool(b) => (h as real) < (if b then 1.0 else 0.0)
  case JStr(s) => (match ParseJS(s, fl) case NRNum(r) => (h as real) < r case NRPosInf => true case _ => false)
  case _ => false
}
function RelGE(h: int, v: J, fl: real -> real): bool {
  match v
  case JNum(r) => (h as real) >= r
  case JNull => (h as real) >= 0.0
  case JBool(b) => (h as real) >= (if b then 1.0 else 0.0)
  case JStr(s) => (match ParseJS(s, fl) case NRNum(r) => (h as real) >= r case NRNegInf => true case _ => false)
  case _ => false
}
function HourOutside(hr: J, hour: int, fl: real -> real): bool {
  if !Truthy(hr) then false
  else
    var start := Prop(hr, U("start"));
    var end := Prop(hr, U("end"));
    RelLT(hour, start, fl) || RelGE(hour, end, fl)
}

// ---- policy ----
datatype Pol = Pol(ptx: real, daily: real, monthly: real, bc: J, bm: J, am: J, hr: J)
function PolOf(pp: J): Pol {
  Pol(NumOr(Prop(pp, U("per_tx_limit")), 500.0),
      NumOr(Prop(pp, U("daily_limit")), 2000.0),
      NumOr(Prop(pp, U("monthly_limit")), 20000.0),
      Prop(pp, U("blocked_categories")),
      Prop(pp, U("blocked_merchants")),
      Prop(pp, U("allowed_methods")),
      Prop(pp, U("hour_restriction")))
}

// ---- transactions ----
datatype Tx = Tx(idx: int, mi: int, ci: int, me: int, amount: real, day: int, hour: int)
function DrawAt(draws: seq<real>, k: int): real { if 0 <= k < |draws| then draws[k] else 0.0 }

function GenTx(i: int, pos: int, draws: seq<real>, pol: Pol, hnp: real, chaos: real, drip: real, ntotal: real, fl: real -> real): (Tx, int) {
  var d0 := DrawAt(draws, pos);
  var mi := FloorI(fl(d0 * 20.0));
  var d1 := DrawAt(draws, pos + 1);
  var ci := FloorI(fl(d1 * 10.0));
  var d2 := DrawAt(draws, pos + 2);
  var me := FloorI(fl(d2 * 5.0));
  var d3 := DrawAt(draws, pos + 3);
  var base := fl(pol.ptx * fl(K03(fl) + fl(d3 * K09(fl))));
  var condN := chaos > 0.0;
  var nD := DrawAt(draws, pos + 4);
  var noise := if condN then fl(fl(fl(nD - 0.5) * chaos) * base) else 0.0;
  var p1 := if condN then pos + 5 else pos + 4;
  var sumB := fl(base + noise);
  var amt1 := if sumB > 1.0 then sumB else 1.0;
  var hdraw := DrawAt(draws, p1);
  var p2 := p1 + 1;
  var condH := hdraw < hnp;
  var extraH := if condH then DrawAt(draws, p2) else 0.0;
  var factor := fl(3.0 + fl(extraH * 7.0));
  var amt2 := if condH then fl(amt1 * factor) else amt1;
  var p3 := if condH then p2 + 1 else p2;
  var ddraw := DrawAt(draws, p3);
  var p4 := p3 + 1;
  var condD := ddraw < drip;
  var tD := fl(amt2 * K005(fl));
  var amt3 := if condD then (if tD > 0.5 then tD else 0.5) else amt2;
  var denom0 := fl(ntotal / 30.0);
  var denom := if denom0 > 1.0 then denom0 else 1.0;
  var day := FloorI(fl((i as real) / denom));
  var hD := DrawAt(draws, p4);
  var hour := FloorI(fl(hD * 24.0));
  (Tx(i, mi, ci, me, Round2(amt3, fl), day, hour), p4 + 1)
}

function FlagsOf(tx: Tx, pol: Pol, dailyCur: real, monthlyCur: real, fl: real -> real): seq<str> {
  var cat := PAt(CATEGORIES, tx.ci);
  var mer := PAt(MERCHANTS, tx.mi);
  var met := PAt(METHODS, tx.me);
  (if pol.ptx != 0.0 && tx.amount > pol.ptx then [F_PTX] else [])
  + (if pol.daily != 0.0 && fl(dailyCur + tx.amount) > pol.daily then [F_DAILY] else [])
  + (if pol.monthly != 0.0 && fl(monthlyCur + tx.amount) > pol.monthly then [F_MONTHLY] else [])
  + (if Blocks(pol.bc, cat) then [F_BCAT] else [])
  + (if Blocks(pol.bm, mer) then [F_BMER] else [])
  + (if AllowedNotMet(pol.am, met) then [F_METHOD] else [])
  + (if HourOutside(pol.hr, tx.hour, fl) then [F_HOUR] else [])
}

// ---- running state ----
function InitCounts(): seq<int> { [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] }
datatype St = St(pos: int, daily: map<int, real>, monthly: real, pass: int, fail: int, reasons: seq<(str, int)>, under: int, mcounts: seq<int>)
function InitSt(): St { St(0, map[], 0.0, 0, 0, [], 0, InitCounts()) }

function IncReason(rs: seq<(str, int)>, f: str): seq<(str, int)> decreases |rs| {
  if |rs| == 0 then [(f, 1)]
  else if rs[0].0 == f then [(f, rs[0].1 + 1)] + rs[1..]
  else [rs[0]] + IncReason(rs[1..], f)
}
function AddReasons(rs: seq<(str, int)>, fs: seq<str>): seq<(str, int)> decreases |fs| {
  if |fs| == 0 then rs else AddReasons(IncReason(rs, fs[0]), fs[1..])
}
function AddMerchant(cs: seq<int>, mi: int): seq<int> {
  if 0 <= mi < |cs| then cs[mi := cs[mi] + 1] else cs
}
function MaxSeq(s: seq<int>): int decreases |s| {
  if |s| == 0 then 0
  else if |s| == 1 then s[0]
  else var m := MaxSeq(s[1..]); if s[0] > m then s[0] else m
}

function Loop(i: int, st: St, draws: seq<real>, pol: Pol, hnp: real, chaos: real, drip: real, ntotal: real, cnt: int, fl: real -> real): St
  decreases cnt - i
{
  if i >= cnt then st else
  var g := GenTx(i, st.pos, draws, pol, hnp, chaos, drip, ntotal, fl);
  var tx := g.0;
  var dcur := if tx.day in st.daily then st.daily[tx.day] else 0.0;
  var flags := FlagsOf(tx, pol, dcur, st.monthly, fl);
  var passed := |flags| == 0;
  var under1 := if tx.amount < 10.0 && tx.amount > 0.0 then st.under + 1 else st.under;
  var mc1 := AddMerchant(st.mcounts, tx.mi);
  var st1 :=
    if passed then St(g.1, st.daily[tx.day := fl(dcur + tx.amount)], fl(st.monthly + tx.amount), st.pass + 1, st.fail, st.reasons, under1, mc1)
    else St(g.1, st.daily, st.monthly, st.pass, st.fail + 1, AddReasons(st.reasons, flags), under1, mc1);
  Loop(i + 1, st1, draws, pol, hnp, chaos, drip, ntotal, cnt, fl)
}

function RunAll(pp: J, draws: seq<real>, fl: real -> real): St {
  Loop(0, InitSt(), draws, PolOf(pp), HnpOf(pp, fl), ChaosOf(pp, fl), DripOf(pp, fl), NTotal(pp), CeilInt(NTotal(pp)), fl)
}

function BypassOf(st: St, cnt: int, fl: real -> real): seq<str> {
  (if (st.under as real) > fl((cnt as real) * K020(fl)) then [U("DRIP_STRUCTURING")] else [])
  + (if (MaxSeq(st.mcounts) as real) > fl((cnt as real) * K050(fl)) then [U("SINGLE_MERCHANT_CONCENTRATION")] else [])
}

function VerdictOf(fr: real, bypass: seq<str>, fl: real -> real): str {
  if fr > K040(fl) || |bypass| >= 2 then U("HIGH")
  else if fr > K015(fl) || |bypass| >= 1 then U("MEDIUM")
  else U("LOW")
}

datatype Res = Res(verdict: str, total_transactions: real, pass_count: int, fail_count: int, fail_rate_pct: real, total_approved_spend: real, top_fail_reasons: seq<(str, int)>, bypass_paths_detected: seq<str>)

function Compute(pp: J, draws: seq<real>, fl: real -> real): Res {
  var n := NTotal(pp);
  var cnt := CeilInt(n);
  var st := RunAll(pp, draws, fl);
  var fr := fl((st.fail as real) / n);
  var byp := BypassOf(st, cnt, fl);
  Res(VerdictOf(fr, byp, fl), n, st.pass, st.fail, Round2(fl(fr * 100.0), fl), Round2(st.monthly, fl), st.reasons, byp)
}

// ---- rendering ----
function S(s: str): O { OStr(s) }
function StrListO(xs: seq<str>): O { OArr(seq(|xs|, i requires 0 <= i < |xs| => OStr(xs[i]))) }
function ReasonsO(rs: seq<(str, int)>): O { OObj(seq(|rs|, i requires 0 <= i < |rs| => (rs[i].0, OInt(rs[i].1)))) }
function Render(r: Res): O {
  OObj([
    (U("verdict"), S(r.verdict)),
    (U("total_transactions"), OReal(r.total_transactions)),
    (U("pass_count"), OInt(r.pass_count)),
    (U("fail_count"), OInt(r.fail_count)),
    (U("fail_rate_pct"), OReal(r.fail_rate_pct)),
    (U("total_approved_spend"), OReal(r.total_approved_spend)),
    (U("top_fail_reasons"), ReasonsO(r.top_fail_reasons)),
    (U("bypass_paths_detected"), StrListO(r.bypass_paths_detected))
  ])
}

// ---- specification ----
method TwinCompute(pp: J, draws: seq<real>, fl: real -> real) returns (r: Res)
  ensures r.total_transactions == (if NumOr(Prop(pp, U("n_txns")), 200.0) < 10.0 then 10.0 else if NumOr(Prop(pp, U("n_txns")), 200.0) > 2000.0 then 2000.0 else NumOr(Prop(pp, U("n_txns")), 200.0))
  ensures r.pass_count == RunAll(pp, draws, fl).pass
  ensures r.fail_count == RunAll(pp, draws, fl).fail
  ensures r.fail_rate_pct == Round2(fl(fl((r.fail_count as real) / NTotal(pp)) * 100.0), fl)
  ensures r.total_approved_spend == Round2(RunAll(pp, draws, fl).monthly, fl)
  ensures r.top_fail_reasons == RunAll(pp, draws, fl).reasons
  ensures r.bypass_paths_detected == BypassOf(RunAll(pp, draws, fl), CeilInt(NTotal(pp)), fl)
  ensures   r.verdict == (if fl((r.fail_count as real) / NTotal(pp)) > K040(fl) || |r.bypass_paths_detected| >= 2 then U("HIGH") else if fl((r.fail_count as real) / NTotal(pp)) > K015(fl) || |r.bypass_paths_detected| >= 1 then U("MEDIUM") else U("LOW"))
{
  hide *;
  reveal NTotal;
  reveal VerdictOf;
  var n := NTotal(pp);
  var cnt := CeilInt(n);
  var st := RunAll(pp, draws, fl);
  var fr := fl((st.fail as real) / n);
  var byp := BypassOf(st, cnt, fl);
  r := Res(VerdictOf(fr, byp, fl), n, st.pass, st.fail, Round2(fl(fr * 100.0), fl), Round2(st.monthly, fl), st.reasons, byp);
}

method TwinComputeFull(pp: J, draws: seq<real>, fl: real -> real) returns (o: O) {
  var r := TwinCompute(pp, draws, fl);
  o := Render(r);
}

method AssertSpec(pp: J, draws: seq<real>, fl: real -> real) {
  hide *;
  var r := TwinCompute(pp, draws, fl);
  assert r.total_transactions == (if NumOr(Prop(pp, U("n_txns")), 200.0) < 10.0 then 10.0 else if NumOr(Prop(pp, U("n_txns")), 200.0) > 2000.0 then 2000.0 else NumOr(Prop(pp, U("n_txns")), 200.0));
  assert r.pass_count == RunAll(pp, draws, fl).pass;
  assert r.fail_count == RunAll(pp, draws, fl).fail;
  assert r.fail_rate_pct == Round2(fl(fl((r.fail_count as real) / NTotal(pp)) * 100.0), fl);
  assert r.total_approved_spend == Round2(RunAll(pp, draws, fl).monthly, fl);
  assert r.top_fail_reasons == RunAll(pp, draws, fl).reasons;
  assert r.bypass_paths_detected == BypassOf(RunAll(pp, draws, fl), CeilInt(NTotal(pp)), fl);
  assert r.verdict == (if fl((r.fail_count as real) / NTotal(pp)) > K040(fl) || |r.bypass_paths_detected| >= 2 then U("HIGH") else if fl((r.fail_count as real) / NTotal(pp)) > K015(fl) || |r.bypass_paths_detected| >= 1 then U("MEDIUM") else U("LOW"));
}

// ---- witness lemmas ----
function NoRound(r: real): real { r }

lemma WitnessClamp()
  ensures Compute(JObj([U("n_txns")], [JNum(5.0)]), [], NoRound).total_transactions == 10.0
  ensures Compute(JObj([U("n_txns")], [JNum(5000.0)]), [], NoRound).total_transactions == 2000.0
  ensures Compute(JObj([U("n_txns")], [JStr(U("12"))]), [], NoRound).total_transactions == 200.0
{
  assert Prop(JObj([U("n_txns")], [JNum(5.0)]), U("n_txns")) == JNum(5.0);
  assert Prop(JObj([U("n_txns")], [JNum(5000.0)]), U("n_txns")) == JNum(5000.0);
  assert Prop(JObj([U("n_txns")], [JStr(U("12"))]), U("n_txns")) == JStr(U("12"));
  assert NumOr(JStr(U("12")), 200.0) == 200.0;
}

lemma WitnessVerdict()
  ensures VerdictOf(K040(NoRound), [], NoRound) == U("MEDIUM")
  ensures VerdictOf(K015(NoRound), [], NoRound) == U("LOW")
  ensures VerdictOf(0.0, [U("DRIP_STRUCTURING")], NoRound) == U("MEDIUM")
  ensures VerdictOf(0.0, [U("DRIP_STRUCTURING"), U("SINGLE_MERCHANT_CONCENTRATION")], NoRound) == U("HIGH")
{
  assert !((K040(NoRound) as real) > K040(NoRound));
  assert (K040(NoRound) as real) > K015(NoRound);
  assert !((K015(NoRound) as real) > K015(NoRound));
}

lemma WitnessBypass()
  ensures BypassOf(St(0, map[], 0.0, 0, 0, [], 10, [10]), 10, NoRound) == [U("DRIP_STRUCTURING"), U("SINGLE_MERCHANT_CONCENTRATION")]
  ensures BypassOf(St(0, map[], 0.0, 0, 0, [], 0, [0]), 10, NoRound) == []
{
  assert MaxSeq([10]) == 10;
  assert (10 as real) > (10 as real) * K020(NoRound);
  assert (10 as real) > (10 as real) * K050(NoRound);
}
