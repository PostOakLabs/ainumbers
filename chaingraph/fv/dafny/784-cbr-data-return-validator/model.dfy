// Dafny model of compute().output_payload for 784-cbr-data-return-validator.
// Text is a sequence of UTF-16 code units (seq<int>); numbers are exact reals.
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
datatype MText = NoText | AText(t: seq<int>)
datatype MInt = NoInt | AnInt(n: int)
datatype V = V(path: seq<int>, rule: seq<int>, src: seq<int>)
datatype F = FTop(path: seq<int>, cur: MText, share: real, thr: real) | FHhi(path: seq<int>, cur: MText, hhi: real, thr: real) | FKey(path: seq<int>, kcur: seq<int>, act: int)
datatype R = NotSupplied | Supplied(ml: real, fs: real, hy: real, un: real, lei: real, cov: real, band: seq<int>)
datatype Out = Throws | Out(valid: bool, refused: MText, rcode: seq<int>, violations: seq<V>, flags: seq<F>, warn: int, readiness: R, profile: MText, keyCur: seq<seq<int>>, reqCur: seq<seq<int>>, reported: int, days: MInt, rules: seq<seq<int>>, tv: seq<int>, topThr: real, hhiThr: real, vtp: real, ctol: int, mpd: int, pii: seq<int>, dis: seq<int>)
datatype Prof = PGen | PPac | PNone | PThrow
datatype DD = NoD | DD(y: int, n: int)

// ---- reading the input (shared by model and specification) ----
function Find(o: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |o| { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Find(o[1..], k) }
function Mem(j: J, k: seq<int>): Opt { if j.JObj? then Find(j.o, k) else None }
function MemO(v: Opt, k: seq<int>): Opt { if v.Some? then Mem(v.v, k) else None }
function Norm(pp: Opt): J { if pp == None || pp == Some(JNull) || pp == Some(JBool(false)) || pp == Some(JNum(0.0)) || pp == Some(JStr([])) then JObj([]) else pp.v }
predicate IsObj(v: Opt) { v.Some? && v.v.JObj? }
predicate IsStr(v: Opt) { v.Some? && v.v.JStr? }
function Sv(v: Opt): seq<int> { if IsStr(v) then v.v.s else [] }
predicate CountInt(v: Opt) { v.Some? && v.v.JNum? && v.v.r.Floor as real == v.v.r && v.v.r >= 0.0 }
predicate NonNeg(v: Opt) { v.Some? && v.v.JNum? && v.v.r >= 0.0 }
function Rv(v: Opt): real { if v.Some? && v.v.JNum? then v.v.r else 0.0 }
function NatText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
function KP(p: seq<int>, k: seq<int>): seq<int> { if p == [] then k else p + [46] + k }
function IP(p: seq<int>, i: nat): seq<int> { p + [91] + NatText(i) + [93] }
function Flat<T>(s: seq<seq<T>>): seq<T> decreases |s| { if |s| == 0 then [] else s[0] + Flat(s[1..]) }
function Leaves(j: J, p: seq<int>): seq<(seq<int>, J)> decreases j {
  match j
  case JArr(a) => Flat(seq(|a|, i requires 0 <= i < |a| => Leaves(a[i], IP(p, i))))
  case JObj(o) => Flat(seq(|o|, i requires 0 <= i < |o| => Leaves(o[i].1, KP(p, o[i].0))))
  case _ => [(p, j)]
}
function LexLt(a: seq<int>, b: seq<int>): bool decreases |a| { if |b| == 0 then false else if |a| == 0 then true else if a[0] != b[0] then a[0] < b[0] else LexLt(a[1..], b[1..]) }
predicate Dig(c: int) { 48 <= c <= 57 }
function Dec(s: seq<int>): int decreases |s| { if |s| == 0 then 0 else Dec(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) }
predicate DateShape(s: seq<int>) { |s| == 10 && Dig(s[0]) && Dig(s[1]) && Dig(s[2]) && Dig(s[3]) && s[4] == 45 && Dig(s[5]) && Dig(s[6]) && s[7] == 45 && Dig(s[8]) && Dig(s[9]) }
predicate CodeOk(s: seq<int>) { |s| == 6 && s[0] == 70 && s[1] == 73 && s[2] == 45 && Dig(s[3]) && Dig(s[4]) && Dig(s[5]) }
function Iso4217(): seq<int> { U("AED AFN ALL AMD ANG AOA ARS AUD AWG AZN BAM BBD BDT BGN BHD BIF BMD BND BOB BOV BRL BSD BTN BWP BYN BZD CAD CDF CHE CHF CHW CLF CLP CNY COP COU CRC CUC CUP CVE CZK DJF DKK DOP DZD EGP ERN ETB EUR FJD FKP GBP GEL GHS GIP GMD GNF GTQ GYD HKD HNL HRK HTG HUF IDR ILS INR IQD IRR ISK JMD JOD JPY KES KGS KHR KMF KPW KRW KWD KYD KZT LAK LBP LKR LRD LSL LYD MAD MDL MGA MKD MMK MNT MOP MRU MUR MVR MWK MXN MXV MYR MZN NAD NGN NIO NOK NPR NZD OMR PAB PEN PGK PHP PKR PLN PYG QAR RON RSD RUB RWF SAR SBD SCR SDG SEK SGD SHP SLE SLL SOS SRD SSP STN SVC SYP SZL THB TJS TMT TND TOP TRY TTD TWD TZS UAH UGX USD USN UYI UYU UYW UZS VED VES VND VUV WST XAF XAG XAU XBA XBB XBC XBD XCD XCG XDR XOF XPD XPF XPT XSU XTS XUA XXX YER ZAR ZMW ZWL") }
function Iso3166(): seq<int> { U("AD AE AF AG AI AL AM AO AQ AR AS AT AU AW AX AZ BA BB BD BE BF BG BH BI BJ BL BM BN BO BQ BR BS BT BV BW BY BZ CA CC CD CF CG CH CI CK CL CM CN CO CR CU CV CW CX CY CZ DE DJ DK DM DO DZ EC EE EG EH ER ES ET FI FJ FK FM FO FR GA GB GD GE GF GG GH GI GL GM GN GP GQ GR GS GT GU GW GY HK HM HN HR HT HU ID IE IL IM IN IO IQ IR IS IT JE JM JO JP KE KG KH KI KM KN KP KR KW KY KZ LA LB LC LI LK LR LS LT LU LV LY MA MC MD ME MF MG MH MK ML MM MN MO MP MQ MR MS MT MU MV MW MX MY MZ NA NC NE NF NG NI NL NO NP NR NU NZ OM PA PE PF PG PH PK PL PM PN PR PS PT PW PY QA RE RO RS RU RW SA SB SC SD SE SG SH SI SJ SK SL SM SN SO SR SS ST SV SX SY SZ TC TD TF TG TH TJ TK TL TM TN TO TR TT TV TW TZ UA UG UM US UY UZ VA VC VE VG VI VN VU WF WS YE YT ZA ZM ZW") }
function InTable(t: seq<int>, w: nat, s: seq<int>): bool decreases |t| { |t| >= w && (t[..w] == s || (|t| > w && InTable(t[w + 1..], w, s))) }
function Insts(): seq<seq<int>> { [U("bank"), U("mto"), U("other_non_bank")] }
function ProtoNames(): seq<seq<int>> { [U("constructor"), U("__defineGetter__"), U("__defineSetter__"), U("hasOwnProperty"), U("__lookupGetter__"), U("__lookupSetter__"), U("isPrototypeOf"), U("propertyIsEnumerable"), U("toString"), U("valueOf"), U("__proto__"), U("toLocaleString")] }
predicate EndsKey(p: seq<int>, k: seq<int>) { |p| >= |k| && p[|p| - |k|..] == k && (|p| == |k| || p[|p| - |k| - 1] == 46 || p[|p| - |k| - 1] == 93) }
predicate LeafOk(p: seq<int>, s: seq<int>) {
  if p == U("profile") then s == U("generic") || s == U("pacific")
  else if p == U("institution_type") then s in Insts()
  else if p == U("institution_code") then CodeOk(s)
  else if p == U("period.start") || p == U("period.end") then DateShape(s)
  else if EndsKey(p, U("currency")) then |s| == 3 && InTable(Iso4217(), 3, s)
  else if EndsKey(p, U("country")) then |s| == 2 && InTable(Iso3166(), 2, s)
  else false
}
predicate Leap(y: int) { y % 4 == 0 && (y % 100 != 0 || y % 400 == 0) }
function MLen(y: int, m: int): int { if m == 2 then (if Leap(y) then 29 else 28) else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31 }
function Cum(m: int): int { if m <= 1 then 0 else Cum(m - 1) + MLen(1, m - 1) }
function DayNum(y: int, m: int, d: int): int requires y >= 1 { 365 * y + (y - 1) / 4 - (y - 1) / 100 + (y - 1) / 400 + Cum(m) + (if m > 2 && Leap(y) then 1 else 0) + d }
function PD(s: seq<int>): DD {
  if !DateShape(s) then NoD
  else var y, m, d := Dec(s[..4]), Dec(s[5..7]), Dec(s[8..]);
  if m < 1 || m > 12 || d < 1 || d > 31 || y < 100 || d > MLen(y, m) then NoD else DD(y, DayNum(y, m, d))
}
function KeyCur(p: Prof): seq<seq<int>> { if p == PGen then [U("USD"), U("EUR"), U("GBP")] else if p == PPac then [U("USD"), U("AUD"), U("NZD")] else [] }
function ReqCur(p: Prof): seq<seq<int>> { if p == PPac then [U("USD"), U("AUD"), U("NZD")] else [] }
function CP(i: nat): seq<int> { IP(U("currencies"), i) }
function Abs(x: real): real { if x < 0.0 then -x else x }
function MaxR(a: real, b: real): real { if a >= b then a else b }
function Rnd(x: real): real { (x + 0.5).Floor as real }
function Pct(p: real, w: real): real { if w <= 0.0 then 0.0 else Rnd(1000.0 * p / w) / 10.0 }
function Round4(x: real): real { Rnd(x * 10000.0) / 10000.0 }
predicate VLt(a: V, b: V) { LexLt(a.path, b.path) || (a.path == b.path && LexLt(a.rule, b.rule)) }
function Fid(f: F): seq<int> { match f case FTop(_, _, _, _) => U("CONCENTRATION_TOP_CORRIDOR") case FHhi(_, _, _, _) => U("CONCENTRATION_HHI") case FKey(_, _, _) => U("KEY_CURRENCY_SINGLE_CORRESPONDENT") }
predicate FLt(a: F, b: F) { LexLt(Fid(a), Fid(b)) || (Fid(a) == Fid(b) && LexLt(a.path, b.path)) }
predicate Sorted<T>(lt: (T, T) -> bool, s: seq<T>) { forall i, j :: 0 <= i < j < |s| ==> !lt(s[j], s[i]) }

// ---- the model ----
function ProfOf(j: J): Prof {
  var v := Mem(j, U("profile"));
  if !IsStr(v) then PNone else if v.v.s == U("generic") then PGen else if v.v.s == U("pacific") then PPac else if v.v.s in ProtoNames() then PThrow else PNone
}
function ForeignOf(l: seq<(seq<int>, J)>): seq<seq<int>> decreases |l| { if |l| == 0 then [] else (if l[0].1.JStr? && !LeafOk(l[0].0, l[0].1.s) then [l[0].0] else []) + ForeignOf(l[1..]) }
function BoolsOf(l: seq<(seq<int>, J)>): seq<seq<int>> decreases |l| { if |l| == 0 then [] else (if l[0].1.JBool? then [l[0].0] else []) + BoolsOf(l[1..]) }
function TypeV(ps: seq<seq<int>>): seq<V> decreases |ps| { if |ps| == 0 then [] else [V(ps[0], U("TYPE_DISCIPLINE"), U("type"))] + TypeV(ps[1..]) }
function MinS(s: seq<seq<int>>): seq<int> requires |s| > 0 decreases |s| { if |s| == 1 then s[0] else var m := MinS(s[1..]); if LexLt(s[0], m) then s[0] else m }
function Ins<T>(lt: (T, T) -> bool, x: T, l: seq<T>): seq<T> decreases |l| { if |l| == 0 then [x] else if lt(x, l[0]) then [x] + l else [l[0]] + Ins(lt, x, l[1..]) }
function Sort<T>(lt: (T, T) -> bool, l: seq<T>): seq<T> decreases |l| { if |l| == 0 then [] else Ins(lt, l[|l| - 1], Sort(lt, l[..|l| - 1])) }
predicate PeriodOk(j: J) { var p := Mem(j, U("period")); IsObj(p) && IsStr(Mem(p.v, U("start"))) && IsStr(Mem(p.v, U("end"))) }
function ReqV(j: J, pr: Prof): seq<V> {
  var rf := U("required_fields");
  var c := Mem(j, U("currencies"));
  (if pr == PNone then [V(U("profile"), U("REQ-PROFILE"), rf)] else [])
  + (if !(IsStr(Mem(j, U("institution_type"))) && Sv(Mem(j, U("institution_type"))) in Insts()) then [V(U("institution_type"), U("REQ-INSTITUTION-TYPE"), rf)] else [])
  + (if !(IsStr(Mem(j, U("institution_code"))) && CodeOk(Sv(Mem(j, U("institution_code"))))) then [V(U("institution_code"), U("REQ-INSTITUTION-CODE"), rf)] else [])
  + (if !PeriodOk(j) then [V(U("period"), U("REQ-PERIOD"), rf)] else [])
  + (if !(c.Some? && c.v.JArr? && |c.v.a| > 0) then [V(U("currencies"), U("REQ-CURRENCY-BLOCK"), rf)] else [])
}
function PerV(j: J): (seq<V>, MInt) {
  if !PeriodOk(j) then ([], NoInt)
  else
    var p := Mem(j, U("period")).v;
    var s, e := PD(Sv(Mem(p, U("start")))), PD(Sv(Mem(p, U("end"))));
    var ps := U("PERIOD-SANITY");
    var a := (if s.NoD? then [V(U("period.start"), ps, U("period"))] else []) + (if e.NoD? then [V(U("period.end"), ps, U("period"))] else []);
    if s.NoD? || e.NoD? then (a, NoInt)
    else (a + (if e.n < s.n then [V(U("period.end"), ps, U("period"))] else [])
           + (if s.y < 2011 || s.y > 2100 || e.y < 2011 || e.y > 2100 then [V(U("period"), ps, U("period"))] else [])
           + (if e.n - s.n > 400 then [V(U("period"), ps, U("period"))] else []), AnInt(e.n - s.n))
}
function NumV(c: J, cp: seq<int>, fs: seq<seq<int>>): seq<V> decreases |fs| {
  if |fs| == 0 then [] else (if !CountInt(Mem(c, fs[0])) then [V(cp + [46] + fs[0], U("REQ-NUMERIC-FIELD"), U("required_fields"))] else []) + NumV(c, cp, fs[1..])
}
function RollV(c: J, cp: seq<int>): seq<V> {
  var o, a, n, t := Mem(c, U("opening_correspondents")), Mem(c, U("active_correspondents")), Mem(c, U("opened")), Mem(c, U("terminated_restricted"));
  if CountInt(o) && CountInt(n) && CountInt(t) && CountInt(a) && Rv(o) + Rv(n) - Rv(t) != Rv(a) then [V(cp + U(".active_correspondents"), U("COUNT-ROLLFORWARD"), U("internal_consistency"))] else []
}
datatype CA = CA(vs: seq<V>, seen: seq<seq<int>>, oc: real, ic: real, ov: real, iv: real, ok: bool, mx: real, sq: real)
function CPass(k: seq<J>, n: nat, cp: seq<int>): CA requires n <= |k| decreases n {
  if n == 0 then CA([], [], 0.0, 0.0, 0.0, 0.0, true, 0.0, 0.0)
  else
    var q := CPass(k, n - 1, cp);
    var x := k[n - 1];
    var kp := IP(cp + U(".corridors"), n - 1);
    var rf := U("required_fields");
    if !x.JObj? then q.(vs := q.vs + [V(kp, U("REQ-CORRIDORS"), rf)])
    else
      var cty := Mem(x, U("country"));
      var oc, ic, ov, iv := Mem(x, U("outbound_count")), Mem(x, U("inbound_count")), Mem(x, U("outbound_value")), Mem(x, U("inbound_value"));
      var add := (if IsStr(cty) && cty.v.s in q.seen then [V(kp + U(".country"), U("CORRIDOR-DUPLICATE"), U("internal_consistency"))] else [])
        + (if !CountInt(oc) then [V(kp + U(".outbound_count"), U("REQ-NUMERIC-FIELD"), rf)] else [])
        + (if !CountInt(ic) then [V(kp + U(".inbound_count"), U("REQ-NUMERIC-FIELD"), rf)] else [])
        + (if !NonNeg(ov) then [V(kp + U(".outbound_value"), U("REQ-NUMERIC-FIELD"), rf)] else [])
        + (if !NonNeg(iv) then [V(kp + U(".inbound_value"), U("REQ-NUMERIC-FIELD"), rf)] else []);
      CA(q.vs + add, if IsStr(cty) then q.seen + [cty.v.s] else q.seen,
         q.oc + (if CountInt(oc) then Rv(oc) else 0.0), q.ic + (if CountInt(ic) then Rv(ic) else 0.0),
         q.ov + (if NonNeg(ov) then Rv(ov) else 0.0), q.iv + (if NonNeg(iv) then Rv(iv) else 0.0),
         q.ok && NonNeg(ov) && NonNeg(iv), if NonNeg(ov) then MaxR(q.mx, Rv(ov)) else q.mx, q.sq + (if NonNeg(ov) then Rv(ov) * Rv(ov) else 0.0))
}
function CorV(c: J, cp: seq<int>): (seq<V>, seq<F>) {
  var kk := Mem(c, U("corridors"));
  if !(kk.Some? && kk.v.JArr? && |kk.v.a| > 0) then ([V(cp + U(".corridors"), U("REQ-CORRIDORS"), U("required_fields"))], [])
  else
    var q := CPass(kk.v.a, |kk.v.a|, cp);
    var t := Mem(c, U("totals"));
    var ic := U("internal_consistency");
    var tv := if !IsObj(t) then [] else
      var toc, tic, tov, tiv := Mem(t.v, U("outbound_count")), Mem(t.v, U("inbound_count")), Mem(t.v, U("outbound_value")), Mem(t.v, U("inbound_value"));
      (if CountInt(toc) && q.oc != Rv(toc) then [V(cp + U(".totals.outbound_count"), U("CORRIDOR-SUM-COUNT"), ic)] else [])
      + (if CountInt(tic) && q.ic != Rv(tic) then [V(cp + U(".totals.inbound_count"), U("CORRIDOR-SUM-COUNT"), ic)] else [])
      + (if q.ok && NonNeg(tov) && Abs(q.ov - Rv(tov)) > MaxR(1.0, Rv(tov) / 200.0) then [V(cp + U(".totals.outbound_value"), U("CORRIDOR-SUM-VALUE"), ic)] else [])
      + (if q.ok && NonNeg(tiv) && Abs(q.iv - Rv(tiv)) > MaxR(1.0, Rv(tiv) / 200.0) then [V(cp + U(".totals.inbound_value"), U("CORRIDOR-SUM-VALUE"), ic)] else []);
    var cur := if IsStr(Mem(c, U("currency"))) then AText(Mem(c, U("currency")).v.s) else NoText;
    var fl := if !(q.ok && q.ov > 0.0) then [] else
      (if q.mx / q.ov > 0.8 then [FTop(cp, cur, Round4(q.mx / q.ov), 0.8)] else []) + (if q.sq / q.ov / q.ov > 0.5 then [FHhi(cp, cur, Round4(q.sq / q.ov / q.ov), 0.5)] else []);
    (q.vs + tv, fl)
}
datatype BA = BA(vs: seq<V>, fs: seq<F>, seen: seq<seq<int>>)
function Blocks(a: seq<J>, n: nat): BA requires n <= |a| decreases n {
  if n == 0 then BA([], [], [])
  else
    var p := Blocks(a, n - 1);
    var c := a[n - 1];
    var cp := CP(n - 1);
    if !c.JObj? then p.(vs := p.vs + [V(cp, U("REQ-CURRENCY-BLOCK"), U("required_fields"))])
    else
      var cur := Mem(c, U("currency"));
      var dup := if IsStr(cur) && cur.v.s in p.seen then [V(cp + U(".currency"), U("CURRENCY-DUPLICATE"), U("internal_consistency"))] else [];
      var cr := CorV(c, cp);
      BA(p.vs + dup + NumV(c, cp, [U("opening_correspondents"), U("active_correspondents"), U("opened"), U("terminated_restricted")]) + RollV(c, cp) + cr.0, p.fs + cr.1, if IsStr(cur) then p.seen + [cur.v.s] else p.seen)
}
function KeyW(a: seq<J>, n: nat, pr: Prof): (seq<V>, seq<F>) requires n <= |a| decreases n {
  if n == 0 then ([], [])
  else
    var p := KeyW(a, n - 1, pr);
    var c := a[n - 1];
    var cur := Mem(c, U("currency"));
    var act := Mem(c, U("active_correspondents"));
    if !c.JObj? || !IsStr(cur) || cur.v.s !in KeyCur(pr) || !CountInt(act) then p
    else if Rv(act) == 1.0 then (p.0, p.1 + [FKey(CP(n - 1), cur.v.s, 1)])
    else if Rv(act) == 0.0 then (p.0 + [V(CP(n - 1) + U(".active_correspondents"), U("KEY-CURRENCY-NO-CORRESPONDENT"), U("key_currency_watch"))], p.1)
    else p
}
function MissingReq(rs: seq<seq<int>>, seen: seq<seq<int>>): bool decreases |rs| { |rs| > 0 && (rs[0] !in seen || MissingReq(rs[1..], seen)) }
function Band(fs: real, lei: real): seq<int> { if fs >= 85.0 && lei >= 70.0 then U("HIGH") else if fs >= 60.0 && lei >= 40.0 then U("MEDIUM") else U("LOW") }
function MqV(j: J): (seq<V>, R) {
  var mq := Mem(j, U("message_quality"));
  if mq == None || mq == Some(JNull) then ([], NotSupplied)
  else if !mq.v.JObj? then ([V(U("message_quality"), U("REQ-MESSAGE-QUALITY"), U("required_fields"))], NotSupplied)
  else
    var m := mq.v;
    var need := NumV(m, U("message_quality"), [U("messages_linted"), U("fully_structured"), U("hybrid"), U("unstructured"), U("lei_linted"), U("lei_valid")]);
    if need != [] then (need, NotSupplied)
    else
      var ml, fs, hy, un, ll, lv := Rv(Mem(m, U("messages_linted"))), Rv(Mem(m, U("fully_structured"))), Rv(Mem(m, U("hybrid"))), Rv(Mem(m, U("unstructured"))), Rv(Mem(m, U("lei_linted"))), Rv(Mem(m, U("lei_valid")));
      ((if fs + hy + un != ml then [V(U("message_quality"), U("MESSAGE-QUALITY-SUM"), U("message_quality"))] else []) + (if lv > ll then [V(U("message_quality.lei_valid"), U("MESSAGE-QUALITY-SUM"), U("message_quality"))] else []),
       Supplied(ml, Pct(fs, ml), Pct(hy, ml), Pct(un, ml), Pct(lv, ll), Pct(ll, ml), Band(Pct(fs, ml), Pct(lv, ll))))
}
function Rules(): seq<seq<int>> { [U("CONCENTRATION_HHI"), U("CONCENTRATION_TOP_CORRIDOR"), U("CORRIDOR-DUPLICATE"), U("CORRIDOR-SUM-COUNT"), U("CORRIDOR-SUM-VALUE"), U("COUNT-ROLLFORWARD"), U("CURRENCY-DUPLICATE"), U("ENUM_STRING_LEAVES"), U("KEY-CURRENCY-NO-CORRESPONDENT"), U("KEY_CURRENCY_SINGLE_CORRESPONDENT"), U("MESSAGE-QUALITY-SUM"), U("PERIOD-SANITY"), U("REQ-CORRIDORS"), U("REQ-CURRENCY-BLOCK"), U("REQ-INSTITUTION-CODE"), U("REQ-INSTITUTION-TYPE"), U("REQ-KEY-CURRENCY"), U("REQ-MESSAGE-QUALITY"), U("REQ-NUMERIC-FIELD"), U("REQ-PERIOD"), U("REQ-PROFILE"), U("TYPE_DISCIPLINE")] }
function Pii(): seq<int> { U("Aggregate-only return: counts, sums, currency codes, country codes, period dates and enumerated institution types. Institutions appear only as profile-local pseudonymous codes (FI-NNN form). No customer, counterparty, correspondent or institution names, BIC, LEI or account identifiers are accepted; any string leaf outside the enumerations is refused by JSON path with the value never echoed. Use synthetic or anonymised data only.") }
function Dis(): seq<int> { U("validate_cbr_data_return validates an AGGREGATE periodic data return against an illustrative profile-driven template. Per-message ISO 20022 address linting lives in lint_cbpr_structured_address (art-241) and per-message LEI/transparency linting in lint_lei_payment_binding (art-246); this node accepts only their aggregate summaries as input values and never reimplements their rules. This template is illustrative and is not any official project data collection template or resilience index.") }
function Arr(v: Opt): seq<J> { if v.Some? && v.v.JArr? then v.v.a else [] }
function Viols(j: J, pr: Prof): seq<V> {
  var l := Leaves(j, []);
  var a := Arr(Mem(j, U("currencies")));
  var b := Blocks(a, |a|);
  var kw := KeyW(a, |a|, pr);
  var kv := (if pr != PNone && MissingReq(ReqCur(pr), b.seen) then [V(U("currencies"), U("REQ-KEY-CURRENCY"), U("required_fields"))] else []) + kw.0;
  TypeV(BoolsOf(l)) + ReqV(j, pr) + PerV(j).0 + b.vs + kv + MqV(j).0
}
function Flags(j: J, pr: Prof): seq<F> { var a := Arr(Mem(j, U("currencies"))); Blocks(a, |a|).fs + KeyW(a, |a|, pr).1 }
opaque function Compute(pp: Opt): Out {
  var j := Norm(pp);
  var pr := ProfOf(j);
  if pr == PThrow then Throws
  else
    var fo := ForeignOf(Leaves(j, []));
    var refused := if |fo| > 0 then AText(MinS(fo)) else NoText;
    var a := Arr(Mem(j, U("currencies")));
    var vs := Sort(VLt, Viols(j, pr));
    var fs := Sort(FLt, Flags(j, pr));
    var pv := Mem(j, U("profile"));
    Out(refused == NoText && |vs| == 0, refused, U("STRING_LEAF_OUTSIDE_ENUMERATION"), vs, fs, |fs|, MqV(j).1, if IsStr(pv) && pv.v.s != [] then AText(pv.v.s) else NoText, KeyCur(pr), ReqCur(pr), |Blocks(a, |a|).seen|, PerV(j).1,
        Rules(), U("CBR-DATA-RETURN-ILLUSTRATIVE-V1"), 0.8, 0.5, 0.005, 0, 400, Pii(), Dis())
}

// ---- the specification (written apart from the model's functions; it shares only the input readers Mem, Leaves, LeafOk and PD, the path builders IP and KP, and the code-unit order LexLt) ----
ghost function SJ(pp: Opt): J { match pp case None => JObj([]) case Some(v) => if v.JNull? || v == JBool(false) || v == JNum(0.0) || v == JStr([]) then JObj([]) else v }
ghost function SM(pp: Opt, k: string): Opt { Mem(SJ(pp), U(k)) }
ghost function SL(pp: Opt): seq<(seq<int>, J)> { Leaves(SJ(pp), []) }
ghost function SForS(l: seq<(seq<int>, J)>): set<seq<int>> { set i | 0 <= i < |l| && l[i].1.JStr? && !LeafOk(l[i].0, l[i].1.s) :: l[i].0 }
ghost function SFor(pp: Opt): set<seq<int>> { SForS(SL(pp)) }
ghost function SBool(l: seq<(seq<int>, J)>): seq<V> decreases |l| { if |l| == 0 then [] else (if l[0].1.JBool? then [V(l[0].0, U("TYPE_DISCIPLINE"), U("type"))] else []) + SBool(l[1..]) }
ghost predicate SThrow(pp: Opt) { IsStr(SM(pp, "profile")) && SM(pp, "profile").v.s in ProtoNames() }
ghost predicate SProfOk(pp: Opt) { SM(pp, "profile") == Some(JStr(U("generic"))) || SM(pp, "profile") == Some(JStr(U("pacific"))) }
ghost function SKeyC(pp: Opt): seq<seq<int>> { if SM(pp, "profile") == Some(JStr(U("generic"))) then [U("USD"), U("EUR"), U("GBP")] else if SM(pp, "profile") == Some(JStr(U("pacific"))) then [U("USD"), U("AUD"), U("NZD")] else [] }
ghost function SReqC(pp: Opt): seq<seq<int>> { if SM(pp, "profile") == Some(JStr(U("pacific"))) then [U("USD"), U("AUD"), U("NZD")] else [] }
ghost function SA(pp: Opt): seq<J> { var c := SM(pp, "currencies"); if c.Some? && c.v.JArr? then c.v.a else [] }
ghost function SStart(pp: Opt): Opt { MemO(SM(pp, "period"), U("start")) }
ghost function SEnd(pp: Opt): Opt { MemO(SM(pp, "period"), U("end")) }
ghost predicate SPerGiven(pp: Opt) { IsObj(SM(pp, "period")) && IsStr(SStart(pp)) && IsStr(SEnd(pp)) }
ghost function SReq(pp: Opt): seq<V> {
  var rf := U("required_fields");
  (if SProfOk(pp) then [] else [V(U("profile"), U("REQ-PROFILE"), rf)])
  + (if SM(pp, "institution_type") in [Some(JStr(U("bank"))), Some(JStr(U("mto"))), Some(JStr(U("other_non_bank")))] then [] else [V(U("institution_type"), U("REQ-INSTITUTION-TYPE"), rf)])
  + (if IsStr(SM(pp, "institution_code")) && CodeOk(SM(pp, "institution_code").v.s) then [] else [V(U("institution_code"), U("REQ-INSTITUTION-CODE"), rf)])
  + (if SPerGiven(pp) then [] else [V(U("period"), U("REQ-PERIOD"), rf)])
  + (if |SA(pp)| > 0 then [] else [V(U("currencies"), U("REQ-CURRENCY-BLOCK"), rf)])
}
ghost function SPer(pp: Opt): seq<V> {
  var s, e, ps, pd := PD(Sv(SStart(pp))), PD(Sv(SEnd(pp))), U("PERIOD-SANITY"), U("period");
  if !SPerGiven(pp) then []
  else ((if s == NoD then [V(U("period.start"), ps, pd)] else []) + (if e == NoD then [V(U("period.end"), ps, pd)] else [])
    + (if s != NoD && e != NoD && e.n < s.n then [V(U("period.end"), ps, pd)] else [])
    + (if s != NoD && e != NoD && !(2011 <= s.y <= 2100 && 2011 <= e.y <= 2100) then [V(U("period"), ps, pd)] else [])
    + (if s != NoD && e != NoD && e.n > s.n + 400 then [V(U("period"), ps, pd)] else []))
}
ghost function SDays(pp: Opt): MInt { if SPerGiven(pp) && PD(SStart(pp).v.s) != NoD && PD(SEnd(pp).v.s) != NoD then AnInt(PD(SEnd(pp).v.s).n - PD(SStart(pp).v.s).n) else NoInt }
ghost predicate SCurDup(a: seq<J>, i: nat) requires i < |a| { IsStr(Mem(a[i], U("currency"))) && exists h :: 0 <= h < i && Mem(a[h], U("currency")) == Mem(a[i], U("currency")) }
ghost function SNum(c: J, cp: seq<int>, f: seq<int>): seq<V> { if CountInt(Mem(c, f)) then [] else [V(cp + [46] + f, U("REQ-NUMERIC-FIELD"), U("required_fields"))] }
ghost function SCnt(k: seq<J>, n: nat, f: string): real requires n <= |k| decreases n { if n == 0 then 0.0 else SCnt(k, n - 1, f) + (if CountInt(Mem(k[n - 1], U(f))) then Rv(Mem(k[n - 1], U(f))) else 0.0) }
ghost function SVal(k: seq<J>, n: nat, f: string): real requires n <= |k| decreases n { if n == 0 then 0.0 else SVal(k, n - 1, f) + (if NonNeg(Mem(k[n - 1], U(f))) then Rv(Mem(k[n - 1], U(f))) else 0.0) }
ghost function SSq(k: seq<J>, n: nat): real requires n <= |k| decreases n { if n == 0 then 0.0 else SSq(k, n - 1) + (if NonNeg(Mem(k[n - 1], U("outbound_value"))) then Rv(Mem(k[n - 1], U("outbound_value"))) * Rv(Mem(k[n - 1], U("outbound_value"))) else 0.0) }
ghost function SMax(k: seq<J>, n: nat): real requires n <= |k| decreases n { if n == 0 then 0.0 else var m := SMax(k, n - 1); var v := Mem(k[n - 1], U("outbound_value")); if NonNeg(v) && Rv(v) > m then Rv(v) else m }
ghost predicate SOkN(k: seq<J>, n: nat) requires n <= |k| { forall i :: 0 <= i < n && k[i].JObj? ==> NonNeg(Mem(k[i], U("outbound_value"))) && NonNeg(Mem(k[i], U("inbound_value"))) }
ghost function SCorr(k: seq<J>, n: nat, cp: seq<int>): seq<V> requires n <= |k| decreases n {
  if n == 0 then [] else
  var x, kp, rf := k[n - 1], IP(cp + U(".corridors"), n - 1), U("required_fields");
  SCorr(k, n - 1, cp) + (if !x.JObj? then [V(kp, U("REQ-CORRIDORS"), rf)]
    else ((if IsStr(Mem(x, U("country"))) && exists h :: 0 <= h < n - 1 && Mem(k[h], U("country")) == Mem(x, U("country")) then [V(kp + U(".country"), U("CORRIDOR-DUPLICATE"), U("internal_consistency"))] else [])
      + (if CountInt(Mem(x, U("outbound_count"))) then [] else [V(kp + U(".outbound_count"), U("REQ-NUMERIC-FIELD"), rf)])
      + (if CountInt(Mem(x, U("inbound_count"))) then [] else [V(kp + U(".inbound_count"), U("REQ-NUMERIC-FIELD"), rf)])
      + (if NonNeg(Mem(x, U("outbound_value"))) then [] else [V(kp + U(".outbound_value"), U("REQ-NUMERIC-FIELD"), rf)])
      + (if NonNeg(Mem(x, U("inbound_value"))) then [] else [V(kp + U(".inbound_value"), U("REQ-NUMERIC-FIELD"), rf)])))
}
ghost function SK(c: J): seq<J> { var v := Mem(c, U("corridors")); if v.Some? && v.v.JArr? then v.v.a else [] }
ghost function STolOut(s: real, t: real): bool { var tol := if 0.005 * t > 1.0 then 0.005 * t else 1.0; s > t + tol || s < t - tol }
ghost function STot(c: J, cp: seq<int>): seq<V> {
  var k, t, ic := SK(c), Mem(c, U("totals")), U("internal_consistency");
  var toc, tic, tov, tiv := MemO(t, U("outbound_count")), MemO(t, U("inbound_count")), MemO(t, U("outbound_value")), MemO(t, U("inbound_value"));
  (if CountInt(toc) && SCnt(k, |k|, "outbound_count") != Rv(toc) then [V(cp + U(".totals.outbound_count"), U("CORRIDOR-SUM-COUNT"), ic)] else [])
  + (if CountInt(tic) && SCnt(k, |k|, "inbound_count") != Rv(tic) then [V(cp + U(".totals.inbound_count"), U("CORRIDOR-SUM-COUNT"), ic)] else [])
  + (if SOkN(k, |k|) && NonNeg(tov) && STolOut(SVal(k, |k|, "outbound_value"), Rv(tov)) then [V(cp + U(".totals.outbound_value"), U("CORRIDOR-SUM-VALUE"), ic)] else [])
  + (if SOkN(k, |k|) && NonNeg(tiv) && STolOut(SVal(k, |k|, "inbound_value"), Rv(tiv)) then [V(cp + U(".totals.inbound_value"), U("CORRIDOR-SUM-VALUE"), ic)] else [])
}
ghost function SCV(c: J, cp: seq<int>): seq<V> { var k := SK(c); if |k| == 0 then [V(cp + U(".corridors"), U("REQ-CORRIDORS"), U("required_fields"))] else SCorr(k, |k|, cp) + (if IsObj(Mem(c, U("totals"))) then STot(c, cp) else []) }
ghost function SBlock(a: seq<J>, i: nat): seq<V> requires i < |a| {
  var c, cp := a[i], IP(U("currencies"), i);
  var o, ac, op, t := Mem(c, U("opening_correspondents")), Mem(c, U("active_correspondents")), Mem(c, U("opened")), Mem(c, U("terminated_restricted"));
  if !c.JObj? then [V(cp, U("REQ-CURRENCY-BLOCK"), U("required_fields"))]
  else ((if SCurDup(a, i) then [V(cp + U(".currency"), U("CURRENCY-DUPLICATE"), U("internal_consistency"))] else [])
    + SNum(c, cp, U("opening_correspondents")) + SNum(c, cp, U("active_correspondents")) + SNum(c, cp, U("opened")) + SNum(c, cp, U("terminated_restricted"))
    + (if CountInt(o) && CountInt(ac) && CountInt(op) && CountInt(t) && Rv(ac) != Rv(o) + Rv(op) - Rv(t) then [V(cp + U(".active_correspondents"), U("COUNT-ROLLFORWARD"), U("internal_consistency"))] else [])
    + SCV(c, cp))
}
ghost function SBlocks(a: seq<J>, n: nat): seq<V> requires n <= |a| decreases n { if n == 0 then [] else SBlocks(a, n - 1) + SBlock(a, n - 1) }
ghost predicate SHasCur(a: seq<J>, x: seq<int>) { exists h :: 0 <= h < |a| && Mem(a[h], U("currency")) == Some(JStr(x)) }
ghost function SKeyBlock(pp: Opt, i: nat): seq<V> requires i < |SA(pp)| {
  var c := SA(pp)[i];
  if IsStr(Mem(c, U("currency"))) && Mem(c, U("currency")).v.s in SKeyC(pp) && Mem(c, U("active_correspondents")) == Some(JNum(0.0)) then [V(IP(U("currencies"), i) + U(".active_correspondents"), U("KEY-CURRENCY-NO-CORRESPONDENT"), U("key_currency_watch"))] else []
}
ghost function SKeys(pp: Opt, n: nat): seq<V> requires n <= |SA(pp)| decreases n { if n == 0 then [] else SKeys(pp, n - 1) + SKeyBlock(pp, n - 1) }
ghost function SMqItems(m: J): seq<V> { var q := U("message_quality"); SNum(m, q, U("messages_linted")) + SNum(m, q, U("fully_structured")) + SNum(m, q, U("hybrid")) + SNum(m, q, U("unstructured")) + SNum(m, q, U("lei_linted")) + SNum(m, q, U("lei_valid")) }
ghost function SMqF(m: J, f: string): real { Rv(Mem(m, U(f))) }
ghost function SMq(pp: Opt): seq<V> {
  var mq := SM(pp, "message_quality");
  if !mq.Some? || mq.v.JNull? then [] else if !mq.v.JObj? then [V(U("message_quality"), U("REQ-MESSAGE-QUALITY"), U("required_fields"))]
  else if SMqItems(mq.v) != [] then SMqItems(mq.v)
  else ((if SMqF(mq.v, "messages_linted") != SMqF(mq.v, "fully_structured") + SMqF(mq.v, "hybrid") + SMqF(mq.v, "unstructured") then [V(U("message_quality"), U("MESSAGE-QUALITY-SUM"), U("message_quality"))] else [])
    + (if SMqF(mq.v, "lei_linted") < SMqF(mq.v, "lei_valid") then [V(U("message_quality.lei_valid"), U("MESSAGE-QUALITY-SUM"), U("message_quality"))] else []))
}
ghost function SV(pp: Opt): seq<V> {
  SBool(SL(pp)) + SReq(pp) + SPer(pp) + SBlocks(SA(pp), |SA(pp)|)
  + (if SProfOk(pp) && exists r :: r in SReqC(pp) && !SHasCur(SA(pp), r) then [V(U("currencies"), U("REQ-KEY-CURRENCY"), U("required_fields"))] else [])
  + SKeys(pp, |SA(pp)|) + SMq(pp)
}
ghost function SR4(x: real): real { ((10000.0 * x + 0.5).Floor as real) / 10000.0 }
ghost function SCur(c: J): MText { if IsStr(Mem(c, U("currency"))) then AText(Mem(c, U("currency")).v.s) else NoText }
ghost function STH(c: J, cp: seq<int>): seq<F> {
  var k := SK(c);
  var s := SVal(k, |k|, "outbound_value");
  (if SOkN(k, |k|) && s > 0.0 && SMax(k, |k|) > 0.8 * s then [FTop(cp, SCur(c), SR4(SMax(k, |k|) / s), 0.8)] else [])
  + (if SOkN(k, |k|) && s > 0.0 && SSq(k, |k|) > 0.5 * (s * s) then [FHhi(cp, SCur(c), SR4(SSq(k, |k|) / s / s), 0.5)] else [])
}
ghost function SFBlock(pp: Opt, i: nat): seq<F> requires i < |SA(pp)| {
  var c, cp := SA(pp)[i], IP(U("currencies"), i);
  if !c.JObj? then [] else (STH(c, cp)
    + (if IsStr(Mem(c, U("currency"))) && Mem(c, U("currency")).v.s in SKeyC(pp) && Mem(c, U("active_correspondents")) == Some(JNum(1.0)) then [FKey(cp, Mem(c, U("currency")).v.s, 1)] else []))
}
ghost function SF(pp: Opt, n: nat): seq<F> requires n <= |SA(pp)| decreases n { if n == 0 then [] else SF(pp, n - 1) + SFBlock(pp, n - 1) }
ghost function SPc(p: real, w: real): real { if w > 0.0 then ((1000.0 * p / w + 0.5).Floor as real) / 10.0 else 0.0 }
ghost function SR(pp: Opt): R {
  var mq := SM(pp, "message_quality");
  if !IsObj(mq) || SMqItems(mq.v) != [] then NotSupplied
  else
    var m := mq.v;
    var fs, lei := SPc(SMqF(m, "fully_structured"), SMqF(m, "messages_linted")), SPc(SMqF(m, "lei_valid"), SMqF(m, "lei_linted"));
    Supplied(SMqF(m, "messages_linted"), fs, SPc(SMqF(m, "hybrid"), SMqF(m, "messages_linted")), SPc(SMqF(m, "unstructured"), SMqF(m, "messages_linted")), lei, SPc(SMqF(m, "lei_linted"), SMqF(m, "messages_linted")),
      if fs >= 85.0 && lei >= 70.0 then U("HIGH") else if fs >= 60.0 && lei >= 40.0 then U("MEDIUM") else U("LOW"))
}
ghost function SCount(a: seq<J>, n: nat): nat requires n <= |a| decreases n { if n == 0 then 0 else SCount(a, n - 1) + (if IsStr(Mem(a[n - 1], U("currency"))) then 1 else 0) }
ghost function SProfOut(pp: Opt): MText { if IsStr(SM(pp, "profile")) && SM(pp, "profile").v.s != [] then AText(SM(pp, "profile").v.s) else NoText }
ghost predicate StrictOrd<T(!new)>(lt: (T, T) -> bool) { (forall a :: !lt(a, a)) && (forall a, b, c :: lt(a, b) && lt(b, c) ==> lt(a, c)) }

// ---- proof ----
lemma LexIrr(a: seq<int>) ensures !LexLt(a, a) decreases |a| { if |a| > 0 { LexIrr(a[1..]); } }
lemma LexTrans(a: seq<int>, b: seq<int>, c: seq<int>) requires LexLt(a, b) && LexLt(b, c) ensures LexLt(a, c) decreases |a| { if |a| > 0 && a[0] == b[0] && b[0] == c[0] { LexTrans(a[1..], b[1..], c[1..]); } }
lemma VOrd() ensures StrictOrd(VLt) {
  forall a: V ensures !VLt(a, a) { LexIrr(a.path); LexIrr(a.rule); }
  forall a: V, b: V, c: V | VLt(a, b) && VLt(b, c) ensures VLt(a, c) {
    LexIrr(a.path); LexIrr(b.path);
    if LexLt(a.path, b.path) && LexLt(b.path, c.path) { LexTrans(a.path, b.path, c.path); }
    else if a.path == b.path && b.path == c.path { LexTrans(a.rule, b.rule, c.rule); }
  }
}
lemma FOrd() ensures StrictOrd(FLt) {
  forall a: F ensures !FLt(a, a) { LexIrr(Fid(a)); LexIrr(a.path); }
  forall a: F, b: F, c: F | FLt(a, b) && FLt(b, c) ensures FLt(a, c) {
    LexIrr(Fid(a)); LexIrr(Fid(b));
    if LexLt(Fid(a), Fid(b)) && LexLt(Fid(b), Fid(c)) { LexTrans(Fid(a), Fid(b), Fid(c)); }
    else if Fid(a) == Fid(b) && Fid(b) == Fid(c) { LexTrans(a.path, b.path, c.path); }
  }
}
lemma InsL<T(!new)>(lt: (T, T) -> bool, x: T, l: seq<T>) requires StrictOrd(lt) && Sorted(lt, l) ensures Sorted(lt, Ins(lt, x, l)) && multiset(Ins(lt, x, l)) == multiset(l) + multiset{x} decreases |l| {
  if |l| > 0 {
    assert l == [l[0]] + l[1..];
    if lt(x, l[0]) {
      var r := [x] + l;
      forall i, j | 0 <= i < j < |r| ensures !lt(r[j], r[i]) { if i == 0 { assert r[j] == l[j - 1]; if lt(l[j - 1], x) { assert lt(l[j - 1], l[0]); } } else { assert r[j] == l[j - 1] && r[i] == l[i - 1]; } }
    } else {
      InsL(lt, x, l[1..]);
      var t := Ins(lt, x, l[1..]);
      var r := [l[0]] + t;
      forall i, j | 0 <= i < j < |r| ensures !lt(r[j], r[i]) {
        if i == 0 {
          var e := t[j - 1]; assert r[j] == e; assert e in multiset(t);
          if e != x { assert e in multiset(l[1..]); var m :| 0 <= m < |l[1..]| && l[1..][m] == e; assert l[m + 1] == e; }
        } else { assert r[j] == t[j - 1] && r[i] == t[i - 1]; }
      }
    }
  }
}
lemma SortL<T(!new)>(lt: (T, T) -> bool, l: seq<T>) requires StrictOrd(lt) ensures Sorted(lt, Sort(lt, l)) && multiset(Sort(lt, l)) == multiset(l) decreases |l| {
  if |l| > 0 { SortL(lt, l[..|l| - 1]); InsL(lt, l[|l| - 1], Sort(lt, l[..|l| - 1])); assert l == l[..|l| - 1] + [l[|l| - 1]]; }
}
lemma MinSL(s: seq<seq<int>>) requires |s| > 0 ensures MinS(s) in s && forall x :: x in s ==> !LexLt(x, MinS(s)) decreases |s| {
  LexIrr(s[0]);
  if |s| > 1 {
    MinSL(s[1..]); var m := MinS(s[1..]);
    assert s == [s[0]] + s[1..];
    forall x | x in s ensures !LexLt(x, MinS(s)) { if x == s[0] { LexIrr(x); } else { assert x in s[1..]; if LexLt(x, s[0]) && LexLt(s[0], m) { LexTrans(x, s[0], m); } } }
  }
}
lemma ForL(l: seq<(seq<int>, J)>) ensures forall p :: p in ForeignOf(l) <==> p in SForS(l) decreases |l| {
  if |l| > 0 {
    ForL(l[1..]);
    forall p ensures p in ForeignOf(l) <==> p in SForS(l) {
      if p in SForS(l[1..]) { var i :| 0 <= i < |l[1..]| && l[1..][i].1.JStr? && !LeafOk(l[1..][i].0, l[1..][i].1.s) && l[1..][i].0 == p; assert l[i + 1] == l[1..][i]; assert p in SForS(l); }
      if p in SForS(l) { var i :| 0 <= i < |l| && l[i].1.JStr? && !LeafOk(l[i].0, l[i].1.s) && l[i].0 == p; if i > 0 { assert l[1..][i - 1] == l[i]; assert p in SForS(l[1..]); } }
    }
  }
}
lemma TypeL(l: seq<(seq<int>, J)>) ensures TypeV(BoolsOf(l)) == SBool(l) decreases |l| {
  if |l| > 0 {
    TypeL(l[1..]);
    var r := BoolsOf(l[1..]);
    if l[0].1.JBool? { assert BoolsOf(l) == [l[0].0] + r; assert ([l[0].0] + r)[1..] == r; } else { assert BoolsOf(l) == r; }
  }
}
lemma ProfL(pp: Opt)
  ensures (ProfOf(SJ(pp)) == PThrow) == SThrow(pp)
  ensures (ProfOf(SJ(pp)) == PNone) == (!SThrow(pp) && !SProfOk(pp))
  ensures KeyCur(ProfOf(SJ(pp))) == SKeyC(pp) && ReqCur(ProfOf(SJ(pp))) == SReqC(pp)
{ assert U("generic")[0] == 103 && U("pacific")[0] == 112; assert U("generic") !in ProtoNames() && U("pacific") !in ProtoNames(); }
lemma NumV1(c: J, cp: seq<int>, fs: seq<seq<int>>) requires |fs| > 0 ensures NumV(c, cp, fs) == SNum(c, cp, fs[0]) + NumV(c, cp, fs[1..]) {}
lemma NumV4(c: J, cp: seq<int>) ensures NumV(c, cp, [U("opening_correspondents"), U("active_correspondents"), U("opened"), U("terminated_restricted")]) == SNum(c, cp, U("opening_correspondents")) + SNum(c, cp, U("active_correspondents")) + SNum(c, cp, U("opened")) + SNum(c, cp, U("terminated_restricted")) {
  var fs := [U("opening_correspondents"), U("active_correspondents"), U("opened"), U("terminated_restricted")];
  NumV1(c, cp, fs); NumV1(c, cp, fs[1..]); NumV1(c, cp, fs[2..]); NumV1(c, cp, fs[3..]); assert fs[4..] == [];
}
lemma NumV6(c: J) ensures NumV(c, U("message_quality"), [U("messages_linted"), U("fully_structured"), U("hybrid"), U("unstructured"), U("lei_linted"), U("lei_valid")]) == SMqItems(c) {
  var fs, cp := [U("messages_linted"), U("fully_structured"), U("hybrid"), U("unstructured"), U("lei_linted"), U("lei_valid")], U("message_quality");
  NumV1(c, cp, fs); NumV1(c, cp, fs[1..]); NumV1(c, cp, fs[2..]); NumV1(c, cp, fs[3..]); NumV1(c, cp, fs[4..]); NumV1(c, cp, fs[5..]); assert fs[6..] == [];
}
lemma PerL(pp: Opt) ensures PerV(SJ(pp)).0 == SPer(pp) && PerV(SJ(pp)).1 == SDays(pp) {}
lemma ReqL(pp: Opt) requires !SThrow(pp) ensures ReqV(SJ(pp), ProfOf(SJ(pp))) == SReq(pp) { ProfL(pp); }
lemma MqL(pp: Opt) ensures MqV(SJ(pp)).0 == SMq(pp) && MqV(SJ(pp)).1 == SR(pp) { var mq := Mem(SJ(pp), U("message_quality")); if IsObj(mq) { NumV6(mq.v); } }
lemma CPassL(k: seq<J>, n: nat, cp: seq<int>) requires n <= |k|
  ensures CPass(k, n, cp).vs == SCorr(k, n, cp)
  ensures CPass(k, n, cp).oc == SCnt(k, n, "outbound_count") && CPass(k, n, cp).ic == SCnt(k, n, "inbound_count") && CPass(k, n, cp).ov == SVal(k, n, "outbound_value") && CPass(k, n, cp).iv == SVal(k, n, "inbound_value")
  ensures CPass(k, n, cp).ok == SOkN(k, n) && CPass(k, n, cp).mx == SMax(k, n) && CPass(k, n, cp).sq == SSq(k, n)
  ensures forall x :: x in CPass(k, n, cp).seen <==> exists h :: 0 <= h < n && Mem(k[h], U("country")) == Some(JStr(x))
  decreases n
{
  if n > 0 {
    CPassL(k, n - 1, cp);
    var q := CPass(k, n - 1, cp);
    var x := k[n - 1];
    if x.JObj? {
      var cty := Mem(x, U("country"));
      if IsStr(cty) { assert cty == Some(JStr(cty.v.s)); assert (cty.v.s in q.seen) == (exists h :: 0 <= h < n - 1 && Mem(k[h], U("country")) == cty); }
    }
    forall x | true ensures x in CPass(k, n, cp).seen <==> exists h :: 0 <= h < n && Mem(k[h], U("country")) == Some(JStr(x)) {
      if Mem(k[n - 1], U("country")) == Some(JStr(x)) { assert k[n - 1].JObj?; }
    }
  }
}
lemma DivGt(a: real, d: real, t: real) requires d > 0.0 ensures (a / d > t) == (a > t * d) { var q := a / d; assert q * d == a; if q > t { assert q * d > t * d; } else { assert q * d <= t * d; } }
lemma CorL(c: J, cp: seq<int>) ensures CorV(c, cp).0 == SCV(c, cp) && CorV(c, cp).1 == STH(c, cp) {
  var k := SK(c);
  if |k| > 0 {
    CPassL(k, |k|, cp);
    var q := CPass(k, |k|, cp);
    if q.ok && q.ov > 0.0 { DivGt(q.mx, q.ov, 0.8); DivGt(q.sq / q.ov, q.ov, 0.5); DivGt(q.sq, q.ov, 0.5 * q.ov); assert (0.5 * q.ov) * q.ov == 0.5 * (q.ov * q.ov); }
  }
}
lemma BlockStep(a: seq<J>, n: nat) requires 0 < n <= |a|
  requires forall x :: x in Blocks(a, n - 1).seen <==> exists h :: 0 <= h < n - 1 && Mem(a[h], U("currency")) == Some(JStr(x))
  ensures Blocks(a, n).vs == Blocks(a, n - 1).vs + SBlock(a, n - 1)
{
  var p := Blocks(a, n - 1);
  var c, cp := a[n - 1], CP(n - 1);
  if c.JObj? {
    CorL(c, cp); NumV4(c, cp);
    var cur := Mem(c, U("currency"));
    if IsStr(cur) { assert cur == Some(JStr(cur.v.s)); assert (cur.v.s in p.seen) == SCurDup(a, n - 1); } else { assert !SCurDup(a, n - 1); }
  }
}
lemma BlocksL(a: seq<J>, n: nat) requires n <= |a|
  ensures Blocks(a, n).vs == SBlocks(a, n)
  ensures forall x :: x in Blocks(a, n).seen <==> exists h :: 0 <= h < n && Mem(a[h], U("currency")) == Some(JStr(x))
  ensures |Blocks(a, n).seen| == SCount(a, n)
  decreases n
{
  if n > 0 {
    BlocksL(a, n - 1);
    BlockStep(a, n);
    forall x | true ensures x in Blocks(a, n).seen <==> exists h :: 0 <= h < n && Mem(a[h], U("currency")) == Some(JStr(x)) {
      if Mem(a[n - 1], U("currency")) == Some(JStr(x)) { assert a[n - 1].JObj?; }
    }
  }
}
lemma KeyL(pp: Opt, n: nat) requires n <= |SA(pp)| && !SThrow(pp)
  ensures KeyW(SA(pp), n, ProfOf(SJ(pp))).0 == SKeys(pp, n)
  ensures multiset(Blocks(SA(pp), n).fs) + multiset(KeyW(SA(pp), n, ProfOf(SJ(pp))).1) == multiset(SF(pp, n))
  decreases n
{ ProfL(pp); if n > 0 { KeyL(pp, n - 1); var c := SA(pp)[n - 1]; if c.JObj? { CorL(c, CP(n - 1)); } } }
lemma MissL(rs: seq<seq<int>>, seen: seq<seq<int>>) ensures MissingReq(rs, seen) <==> exists r :: r in rs && r !in seen decreases |rs| { if |rs| > 0 { MissL(rs[1..], seen); assert rs == [rs[0]] + rs[1..]; } }
lemma {:isolate_assertions} ViolsL(pp: Opt) requires !SThrow(pp) ensures Viols(SJ(pp), ProfOf(SJ(pp))) == SV(pp) {
  var j := SJ(pp);
  var pr := ProfOf(j);
  var l := Leaves(j, []);
  var a := SA(pp);
  assert Arr(Mem(j, U("currencies"))) == a;
  ProfL(pp);
  var b := Blocks(a, |a|);
  var kw := KeyW(a, |a|, pr);
  BlocksL(a, |a|); KeyL(pp, |a|); PerL(pp); ReqL(pp); MqL(pp); TypeL(l);
  MissL(ReqCur(pr), b.seen);
  assert (exists r :: r in SReqC(pp) && !SHasCur(a, r)) == (exists r :: r in ReqCur(pr) && r !in b.seen);
  var kv := (if pr != PNone && MissingReq(ReqCur(pr), b.seen) then [V(U("currencies"), U("REQ-KEY-CURRENCY"), U("required_fields"))] else []) + kw.0;
  var sk := (if SProfOk(pp) && exists r :: r in SReqC(pp) && !SHasCur(SA(pp), r) then [V(U("currencies"), U("REQ-KEY-CURRENCY"), U("required_fields"))] else []) + SKeys(pp, |SA(pp)|);
  assert kv == sk;
  assert Viols(j, pr) == TypeV(BoolsOf(l)) + ReqV(j, pr) + PerV(j).0 + b.vs + kv + MqV(j).0;
  assert SV(pp) == SBool(SL(pp)) + SReq(pp) + SPer(pp) + SBlocks(SA(pp), |SA(pp)|) + sk + SMq(pp);
}
lemma FlagsL(pp: Opt) requires !SThrow(pp) ensures multiset(Flags(SJ(pp), ProfOf(SJ(pp)))) == multiset(SF(pp, |SA(pp)|)) {
  var a := SA(pp);
  assert Arr(Mem(SJ(pp), U("currencies"))) == a;
  KeyL(pp, |a|);
}
lemma RefL(pp: Opt) ensures var fo := ForeignOf(Leaves(SJ(pp), [])); (|fo| == 0 <==> SFor(pp) == {}) && (|fo| > 0 ==> MinS(fo) in SFor(pp) && forall p :: p in SFor(pp) ==> !LexLt(p, MinS(fo))) {
  var l := Leaves(SJ(pp), []);
  ForL(l);
  var fo := ForeignOf(l);
  if |fo| > 0 { MinSL(fo); assert fo[0] in fo; } else { assert forall p :: p !in SFor(pp); assert SFor(pp) == {}; }
}

lemma NormEq(pp: Opt) ensures Norm(pp) == SJ(pp) {}
lemma Proof(pp: Opt)
  ensures Compute(pp).Throws? <==> SThrow(pp)
  ensures Compute(pp).Out? ==> (Compute(pp).refused == NoText <==> SFor(pp) == {})
  ensures Compute(pp).Out? && Compute(pp).refused.AText? ==> Compute(pp).refused.t in SFor(pp) && forall p :: p in SFor(pp) ==> !LexLt(p, Compute(pp).refused.t)
  ensures Compute(pp).Out? ==> Sorted(VLt, Compute(pp).violations) && multiset(Compute(pp).violations) == multiset(SV(pp))
  ensures Compute(pp).Out? ==> Sorted(FLt, Compute(pp).flags) && multiset(Compute(pp).flags) == multiset(SF(pp, |SA(pp)|))
  ensures Compute(pp).Out? ==> Compute(pp).valid == (Compute(pp).refused == NoText && Compute(pp).violations == []) && Compute(pp).warn == |Compute(pp).flags|
  ensures Compute(pp).Out? ==> Compute(pp).readiness == SR(pp)
  ensures Compute(pp).Out? ==> Compute(pp).profile == SProfOut(pp) && Compute(pp).keyCur == SKeyC(pp) && Compute(pp).reqCur == SReqC(pp)
  ensures Compute(pp).Out? ==> Compute(pp).reported == SCount(SA(pp), |SA(pp)|) && Compute(pp).days == SDays(pp)
  ensures Compute(pp).Out? ==> Compute(pp).rcode == U("STRING_LEAF_OUTSIDE_ENUMERATION") && Compute(pp).rules == [U("CONCENTRATION_HHI"), U("CONCENTRATION_TOP_CORRIDOR"), U("CORRIDOR-DUPLICATE"), U("CORRIDOR-SUM-COUNT"), U("CORRIDOR-SUM-VALUE"), U("COUNT-ROLLFORWARD"), U("CURRENCY-DUPLICATE"), U("ENUM_STRING_LEAVES"), U("KEY-CURRENCY-NO-CORRESPONDENT"), U("KEY_CURRENCY_SINGLE_CORRESPONDENT"), U("MESSAGE-QUALITY-SUM"), U("PERIOD-SANITY"), U("REQ-CORRIDORS"), U("REQ-CURRENCY-BLOCK"), U("REQ-INSTITUTION-CODE"), U("REQ-INSTITUTION-TYPE"), U("REQ-KEY-CURRENCY"), U("REQ-MESSAGE-QUALITY"), U("REQ-NUMERIC-FIELD"), U("REQ-PERIOD"), U("REQ-PROFILE"), U("TYPE_DISCIPLINE")] && Compute(pp).tv == U("CBR-DATA-RETURN-ILLUSTRATIVE-V1") && Compute(pp).topThr == 0.8 && Compute(pp).hhiThr == 0.5 && Compute(pp).vtp == 0.005 && Compute(pp).ctol == 0 && Compute(pp).mpd == 400 && Compute(pp).pii == U("Aggregate-only return: counts, sums, currency codes, country codes, period dates and enumerated institution types. Institutions appear only as profile-local pseudonymous codes (FI-NNN form). No customer, counterparty, correspondent or institution names, BIC, LEI or account identifiers are accepted; any string leaf outside the enumerations is refused by JSON path with the value never echoed. Use synthetic or anonymised data only.") && Compute(pp).dis == U("validate_cbr_data_return validates an AGGREGATE periodic data return against an illustrative profile-driven template. Per-message ISO 20022 address linting lives in lint_cbpr_structured_address (art-241) and per-message LEI/transparency linting in lint_lei_payment_binding (art-246); this node accepts only their aggregate summaries as input values and never reimplements their rules. This template is illustrative and is not any official project data collection template or resilience index.")
{
  reveal Compute();
  NormEq(pp); ProfL(pp);
  if !SThrow(pp) {
    var j := SJ(pp);
    var a := SA(pp);
    assert Arr(Mem(j, U("currencies"))) == a;
    RefL(pp); ViolsL(pp); FlagsL(pp); BlocksL(a, |a|); PerL(pp); MqL(pp);
    VOrd(); FOrd();
    SortL(VLt, Viols(j, ProfOf(j))); SortL(FLt, Flags(j, ProfOf(j)));
  }
}

// ---- witness lemmas ----
lemma WitnessRounding() ensures Pct(1.0, 8.0) == 12.5 && Pct(1.0, 3.0) == 33.3 && Pct(5.0, 0.0) == 0.0 && Round4(0.80005) == 0.8001 && Round4(0.80004) == 0.8 {}
lemma WitnessDays() ensures DayNum(2024, 3, 1) - DayNum(2024, 2, 28) == 2 && DayNum(2023, 3, 1) - DayNum(2023, 2, 28) == 1 && MLen(1900, 2) == 28 && MLen(2000, 2) == 29 { assert Cum(2) == 31; assert Cum(3) == 59; }

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Throws? <==> SThrow(pp)
  ensures o.Out? ==> (o.refused == NoText <==> SFor(pp) == {})
  ensures o.Out? && o.refused.AText? ==> o.refused.t in SFor(pp) && forall p :: p in SFor(pp) ==> !LexLt(p, o.refused.t)
  ensures o.Out? ==> Sorted(VLt, o.violations) && multiset(o.violations) == multiset(SV(pp))
  ensures o.Out? ==> Sorted(FLt, o.flags) && multiset(o.flags) == multiset(SF(pp, |SA(pp)|))
  ensures o.Out? ==> o.valid == (o.refused == NoText && o.violations == []) && o.warn == |o.flags|
  ensures o.Out? ==> o.readiness == SR(pp)
  ensures o.Out? ==> o.profile == SProfOut(pp) && o.keyCur == SKeyC(pp) && o.reqCur == SReqC(pp)
  ensures o.Out? ==> o.reported == SCount(SA(pp), |SA(pp)|) && o.days == SDays(pp)
  ensures o.Out? ==> o.rcode == U("STRING_LEAF_OUTSIDE_ENUMERATION") && o.rules == [U("CONCENTRATION_HHI"), U("CONCENTRATION_TOP_CORRIDOR"), U("CORRIDOR-DUPLICATE"), U("CORRIDOR-SUM-COUNT"), U("CORRIDOR-SUM-VALUE"), U("COUNT-ROLLFORWARD"), U("CURRENCY-DUPLICATE"), U("ENUM_STRING_LEAVES"), U("KEY-CURRENCY-NO-CORRESPONDENT"), U("KEY_CURRENCY_SINGLE_CORRESPONDENT"), U("MESSAGE-QUALITY-SUM"), U("PERIOD-SANITY"), U("REQ-CORRIDORS"), U("REQ-CURRENCY-BLOCK"), U("REQ-INSTITUTION-CODE"), U("REQ-INSTITUTION-TYPE"), U("REQ-KEY-CURRENCY"), U("REQ-MESSAGE-QUALITY"), U("REQ-NUMERIC-FIELD"), U("REQ-PERIOD"), U("REQ-PROFILE"), U("TYPE_DISCIPLINE")] && o.tv == U("CBR-DATA-RETURN-ILLUSTRATIVE-V1") && o.topThr == 0.8 && o.hhiThr == 0.5 && o.vtp == 0.005 && o.ctol == 0 && o.mpd == 400 && o.pii == U("Aggregate-only return: counts, sums, currency codes, country codes, period dates and enumerated institution types. Institutions appear only as profile-local pseudonymous codes (FI-NNN form). No customer, counterparty, correspondent or institution names, BIC, LEI or account identifiers are accepted; any string leaf outside the enumerations is refused by JSON path with the value never echoed. Use synthetic or anonymised data only.") && o.dis == U("validate_cbr_data_return validates an AGGREGATE periodic data return against an illustrative profile-driven template. Per-message ISO 20022 address linting lives in lint_cbpr_structured_address (art-241) and per-message LEI/transparency linting in lint_lei_payment_binding (art-246); this node accepts only their aggregate summaries as input values and never reimplements their rules. This template is illustrative and is not any official project data collection template or resilience index.")
{
  Proof(pp);
  o := Compute(pp);
}
method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}
method AssertSpec(pp: Opt)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.Throws? <==> SThrow(pp);
  assert o.Out? ==> (o.refused == NoText <==> SFor(pp) == {});
  assert o.Out? && o.refused.AText? ==> o.refused.t in SFor(pp) && forall p :: p in SFor(pp) ==> !LexLt(p, o.refused.t);
  assert o.Out? ==> Sorted(VLt, o.violations) && multiset(o.violations) == multiset(SV(pp));
  assert o.Out? ==> Sorted(FLt, o.flags) && multiset(o.flags) == multiset(SF(pp, |SA(pp)|));
  assert o.Out? ==> o.valid == (o.refused == NoText && o.violations == []) && o.warn == |o.flags|;
  assert o.Out? ==> o.readiness == SR(pp);
  assert o.Out? ==> o.profile == SProfOut(pp) && o.keyCur == SKeyC(pp) && o.reqCur == SReqC(pp);
  assert o.Out? ==> o.reported == SCount(SA(pp), |SA(pp)|) && o.days == SDays(pp);
  assert o.Out? ==> o.rcode == U("STRING_LEAF_OUTSIDE_ENUMERATION") && o.rules == [U("CONCENTRATION_HHI"), U("CONCENTRATION_TOP_CORRIDOR"), U("CORRIDOR-DUPLICATE"), U("CORRIDOR-SUM-COUNT"), U("CORRIDOR-SUM-VALUE"), U("COUNT-ROLLFORWARD"), U("CURRENCY-DUPLICATE"), U("ENUM_STRING_LEAVES"), U("KEY-CURRENCY-NO-CORRESPONDENT"), U("KEY_CURRENCY_SINGLE_CORRESPONDENT"), U("MESSAGE-QUALITY-SUM"), U("PERIOD-SANITY"), U("REQ-CORRIDORS"), U("REQ-CURRENCY-BLOCK"), U("REQ-INSTITUTION-CODE"), U("REQ-INSTITUTION-TYPE"), U("REQ-KEY-CURRENCY"), U("REQ-MESSAGE-QUALITY"), U("REQ-NUMERIC-FIELD"), U("REQ-PERIOD"), U("REQ-PROFILE"), U("TYPE_DISCIPLINE")] && o.tv == U("CBR-DATA-RETURN-ILLUSTRATIVE-V1") && o.topThr == 0.8 && o.hhiThr == 0.5 && o.vtp == 0.005 && o.ctol == 0 && o.mpd == 400 && o.pii == U("Aggregate-only return: counts, sums, currency codes, country codes, period dates and enumerated institution types. Institutions appear only as profile-local pseudonymous codes (FI-NNN form). No customer, counterparty, correspondent or institution names, BIC, LEI or account identifiers are accepted; any string leaf outside the enumerations is refused by JSON path with the value never echoed. Use synthetic or anonymised data only.") && o.dis == U("validate_cbr_data_return validates an AGGREGATE periodic data return against an illustrative profile-driven template. Per-message ISO 20022 address linting lives in lint_cbpr_structured_address (art-241) and per-message LEI/transparency linting in lint_lei_payment_binding (art-246); this node accepts only their aggregate summaries as input values and never reimplements their rules. This template is illustrative and is not any official project data collection template or resilience index.");
}
