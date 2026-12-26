// Exact model of compute() for art-10-amla-transaction-typology-risk-scorer: output_payload without compliance_flags.
datatype Num = NNaN | NPosInf | NNegInf | NFin(n: int, d: int)
datatype V = VMiss | VNull | VBool(b: bool) | VNum(q: Num, txt: seq<int>) | VStr(s: seq<int>)
           | VArr(a: seq<V>, txt: seq<int>) | VObj(o: seq<(seq<int>, V)>, txt: seq<int>) | VOther(txt: seq<int>)
datatype Opt<T> = None | Some(v: T)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Q(n: int, d: int): Num { if d < 0 then NFin(-n, -d) else NFin(n, d) }
function IsWs(c: int): bool {
  c == 0x09 || c == 0x0A || c == 0x0B || c == 0x0C || c == 0x0D || c == 0x20 || c == 0xA0
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x2028 || c == 0x2029 || c == 0x202F || c == 0x205F || c == 0x3000 || c == 0xFEFF
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }
function Dg(c: int): bool { 48 <= c <= 57 }

// JavaScript whitespace trimming, sign, decimal digits, decimal point and exponent, as an exact fraction.
function ParseNum(s: seq<int>): Num {
  var t := Trim(s);
  if |t| == 0 then NFin(0, 1)
  else
    var neg := t[0] == 45;
    var i0 := if t[0] == 45 || t[0] == 43 then 1 else 0;
    var p := ScanMant(t, i0, 0, 0, false, false);
    if !p.3 then NNaN
    else
      var hasE := p.0 < |t| && (t[p.0] == 101 || t[p.0] == 69);
      var j0 := p.0 + 1;
      var esign := if j0 < |t| && t[j0] == 45 then -1 else 1;
      var j1 := if j0 < |t| && (t[j0] == 45 || t[j0] == 43) then j0 + 1 else j0;
      var e := ScanExp(t, j1, hasE, 0, false);
      var shift := esign * e.1 - p.1;
      if !e.2 then NNaN
      else if shift > 400 then (if neg then NNegInf else NPosInf)
      else if shift < -400 then NFin(0, 1)
      else
        var mag := if shift >= 0 then Q(p.2 * Pow10(shift), 1) else Q(p.2, Pow10(-shift));
        match mag case NFin(mn, md) => if neg then NFin(-mn, md) else mag case _ => NNaN
}
function Pow10(k: nat): int decreases k { if k == 0 then 1 else 10 * Pow10(k - 1) }
function ScanMant(t: seq<int>, i: nat, mant: int, frac: int, afterDot: bool, seen: bool): (nat, int, int, bool)
  decreases |t| - i
{
  if i >= |t| then (i, frac, mant, seen)
  else if t[i] == 46 && !afterDot then ScanMant(t, i + 1, mant, frac, true, seen)
  else if Dg(t[i]) then ScanMant(t, i + 1, mant * 10 + t[i] - 48, frac + (if afterDot then 1 else 0), afterDot, true)
  else (i, frac, mant, seen)
}
function ScanExp(t: seq<int>, i: nat, active: bool, e: int, digits: bool): (nat, int, bool)
  decreases |t| - i
{
  if !active then (i, 0, true)
  else if i >= |t| then (i, e, digits)
  else if Dg(t[i]) then ScanExp(t, i + 1, true, e * 10 + t[i] - 48, true)
  else (i, e, digits)
}

// Exact rational operations with IEEE-754 NaN / infinity tags.
function NAdd(a: Num, b: Num): Num {
  match a
  case NNaN => NNaN
  case NPosInf => if b.NNegInf? then NNaN else NPosInf
  case NNegInf => if b.NPosInf? then NNaN else NNegInf
  case NFin(an, ad) => match b
    case NNaN => NNaN
    case NPosInf => NPosInf
    case NNegInf => NNegInf
    case NFin(bn, bd) => Q(an * bd + bn * ad, ad * bd)
}
function NSub(a: Num, b: Num): Num { NAdd(a, NMul(b, NFin(-1, 1))) }
function NMul(a: Num, b: Num): Num {
  match a
  case NNaN => NNaN
  case NPosInf =>
    if b.NNaN? then NNaN else if b.NFin? && b.n == 0 then NNaN
    else if (b.NNegInf? || (b.NFin? && b.n < 0)) then NNegInf else NPosInf
  case NNegInf =>
    if b.NNaN? then NNaN else if b.NFin? && b.n == 0 then NNaN
    else if (b.NNegInf? || (b.NFin? && b.n < 0)) then NPosInf else NNegInf
  case NFin(an, ad) => match b
    case NNaN => NNaN
    case NPosInf => if an == 0 then NNaN else if an < 0 then NNegInf else NPosInf
    case NNegInf => if an == 0 then NNaN else if an < 0 then NPosInf else NNegInf
    case NFin(bn, bd) => Q(an * bn, ad * bd)
}
function NDiv(a: Num, b: Num): Num {
  match b
  case NNaN => NNaN
  case NPosInf => NFin(0, 1)
  case NNegInf => NFin(0, 1)
  case NFin(bn, bd) =>
    if bn == 0 then
      match a
      case NFin(an, _) => if an == 0 then NNaN else if an < 0 then NNegInf else NPosInf
      case NPosInf => NPosInf
      case NNegInf => NNegInf
      case NNaN => NNaN
    else NMul(a, Q(bd, bn))
}
function NCmp(a: Num, b: Num): int {
  match a
  case NNaN => 2
  case NPosInf =>
    match b {
      case NNaN => 2
      case NPosInf => 0
      case NNegInf => 1
      case NFin(_, _) => 1
    }
  case NNegInf =>
    match b {
      case NNaN => 2
      case NPosInf => -1
      case NNegInf => 0
      case NFin(_, _) => -1
    }
  case NFin(an, ad) =>
    match b {
      case NNaN => 2
      case NPosInf => -1
      case NNegInf => 1
      case NFin(bn, bd) => if an * bd < bn * ad then -1 else if an * bd > bn * ad then 1 else 0
    }
}
predicate NGe(a: Num, b: Num) { var c := NCmp(a, b); c == 0 || c == 1 }
predicate NLt(a: Num, b: Num) { NCmp(a, b) == -1 }
predicate NGt(a: Num, b: Num) { NCmp(a, b) == 1 }
function NMin(a: Num, b: Num): Num { if NGt(a, b) then b else a }

// Half away from zero, scaled by sc (Number.prototype.toFixed(4) on exact arithmetic).
function HalfUpScaled(n: int, d: int, sc: int): int {
  if d <= 0 then 0 else if n >= 0 then (2 * n * sc + d) / (2 * d) else -((2 * (-n) * sc + d) / (2 * d))
}
function HalfUpDiv(a: int, b: int): int {
  if b <= 0 then 0 else if a >= 0 then (2 * a + b) / (2 * b) else -((2 * (-a) + b) / (2 * b))
}
function Round4(x: Num): int {
  match x case NFin(n, d) => HalfUpScaled(n, d, 10000) case _ => 0
}

function Get(x: V, k: seq<int>): V {
  match x case VObj(o, _) =>
    var r := Find(o, k);
    if r.None? then VMiss else r.v
  case _ => VMiss
}
function Find(o: seq<(seq<int>, V)>, k: seq<int>): Opt<V> decreases |o| {
  if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Find(o[1..], k)
}
predicate Nullish(v: V) { v.VMiss? || v.VNull? }
function Truth(v: V): bool {
  match v
  case VMiss => false
  case VNull => false
  case VBool(b) => b
  case VNum(q, _) =>
    match q {
      case NNaN => false
      case NFin(n, _) => n != 0
      case NPosInf => true
      case NNegInf => true
    }
  case VStr(s) => |s| > 0
  case VArr(_, _) => true
  case VObj(_, _) => true
  case VOther(_) => true
}
function JsStr(v: V): seq<int> {
  match v
  case VMiss => U("undefined")
  case VNull => U("null")
  case VBool(b) => if b then U("true") else U("false")
  case VNum(_, txt) => txt
  case VStr(s) => s
  case VArr(_, txt) => txt
  case VObj(_, txt) => txt
  case VOther(txt) => txt
}
function ToNum(v: V): Num {
  match v
  case VMiss => NNaN
  case VNull => NFin(0, 1)
  case VBool(b) => if b then NFin(1, 1) else NFin(0, 1)
  case VNum(q, _) => q
  case VStr(s) => ParseNum(s)
  case VArr(a, _) => if |a| == 0 then NFin(0, 1) else if |a| == 1 then ToNum(a[0]) else NNaN
  case VObj(_, _) => NNaN
  case VOther(_) => NNaN
}
function Def(v: V, d: Num): Num { if Nullish(v) then d else ToNum(v) }

// ---- Scoring ----
datatype Sc = Sc(
  tx: V, acct: V, amt: Num,
  struct: Num, layer: Num, funnel: Num, roundTrip: Num, velocity: Num, travel: Num,
  comp: Num, comp4: int, risk: seq<int>, travViol: bool
)

function ParamST(pp: V): Num {
  if Nullish(Get(pp, U("structuring_threshold"))) then NFin(10000, 1) else ToNum(Get(pp, U("structuring_threshold")))
}

function ScoreTx(tx: V, st: Num): Sc {
  var amt := Def(Get(tx, U("amount")), NFin(0, 1));
  var st80 := NMul(st, NFin(8, 10));
  var st60 := NMul(st, NFin(6, 10));
  var sStruct := if NLt(st80, amt) && NLt(amt, st) then NAdd(NFin(8, 10), NMul(NDiv(amt, st), NFin(2, 10)))
                 else if NLt(st60, amt) && NLt(amt, st80) then NFin(4, 10)
                 else NFin(0, 1);
  var hopsV := Get(tx, U("hops"));
  var hops := if Nullish(hopsV) then Def(Get(tx, U("intermediaries")), NFin(0, 1)) else ToNum(hopsV);
  var sLayer := if NGe(hops, NFin(3, 1)) then NMin(NFin(1, 1), NMul(hops, NFin(25, 100)))
                else if NGe(hops, NFin(2, 1)) then NFin(5, 10)
                else NFin(0, 1);
  var cb := Truth(Get(tx, U("cross_border")));
  var scnt := Def(Get(tx, U("source_count")), NFin(1, 1));
  var sFunnel := if cb && NGe(scnt, NFin(2, 1)) then NMin(NFin(1, 1), NAdd(NFin(4, 10), NMul(NSub(scnt, NFin(2, 1)), NFin(2, 10))))
                 else NFin(0, 1);
  var sRound := if Truth(Get(tx, U("round_trip_detected"))) then NFin(9, 10)
                else if Truth(Get(tx, U("same_origin_dest"))) then NFin(5, 10)
                else NFin(0, 1);
  var tcnt := Def(Get(tx, U("tx_count_in_window")), NFin(1, 1));
  var sVel := if NGe(tcnt, NFin(10, 1)) then NMin(NFin(1, 1), NMul(tcnt, NFin(8, 100)))
              else if NGe(tcnt, NFin(5, 1)) then NFin(4, 10)
              else NFin(0, 1);
  var oi := Get(tx, U("originator_info"));
  var bi := Get(tx, U("beneficiary_info"));
  var sTravel := if NGe(amt, NFin(1000, 1)) && !(Truth(oi) && Truth(bi)) then NFin(9, 10)
                 else if NGe(amt, NFin(800, 1)) && !Truth(oi) then NFin(5, 10)
                 else NFin(0, 1);
  var comp := NAdd(NAdd(NAdd(NAdd(NAdd(
    NMul(sStruct, NFin(30, 100)),
    NMul(sLayer, NFin(25, 100))),
    NMul(sFunnel, NFin(20, 100))),
    NMul(sRound, NFin(15, 100))),
    NMul(sVel, NFin(5, 100))),
    NMul(sTravel, NFin(5, 100)));
  // scored objects carry id but not account_id, so input account_id is never seen here
  var acct := if Nullish(Get(tx, U("id"))) then VStr(U("unknown")) else Get(tx, U("id"));
  Sc(tx, acct, amt, sStruct, sLayer, sFunnel, sRound, sVel, sTravel, comp, Round4(comp),
     if NGe(comp, NFin(7, 10)) then U("HIGH") else if NGe(comp, NFin(4, 10)) then U("MEDIUM") else U("LOW"),
     NGe(sTravel, NFin(9, 10)))
}

function Scored(tx: V, st: Num): Sc { ScoreTx(tx, st) }
function ScoreAll(txs: seq<V>, st: Num): seq<Sc> { seq(|txs|, k requires 0 <= k < |txs| => Scored(txs[k], st)) }

// ---- Built-in scenarios ----
function Obj(ks: seq<seq<int>>, vs: seq<V>): V requires |ks| == |vs| {
  VObj(seq(|ks|, k requires 0 <= k < |ks| => (ks[k], vs[k])), U("[object Object]"))
}
function NumV(n: int): V { VNum(NFin(n, 1), IntText(n)) }
function IntText(n: int): seq<int> { if n < 0 then [45] + Digits(-n) else Digits(n) }
function Digits(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else Digits(n / 10) + [48 + n % 10] }

function Scenario(name: seq<int>): V {
  if name == U("structuring_example") then
    VArr([
      VObj([(U("id"), VStr(U("TX001"))), (U("amount"), NumV(9500)), (U("hops"), NumV(0)), (U("cross_border"), VBool(false))], U("[object Object]")),
      VObj([(U("id"), VStr(U("TX002"))), (U("amount"), NumV(9800)), (U("hops"), NumV(0)), (U("cross_border"), VBool(false))], U("[object Object]")),
      VObj([(U("id"), VStr(U("TX003"))), (U("amount"), NumV(9200)), (U("hops"), NumV(0)), (U("cross_border"), VBool(false))], U("[object Object]"))
    ], U(""))
  else if name == U("layering_example") then
    VArr([
      VObj([(U("id"), VStr(U("TX001"))), (U("amount"), NumV(50000)), (U("hops"), NumV(4)), (U("cross_border"), VBool(true))], U("[object Object]")),
      VObj([(U("id"), VStr(U("TX002"))), (U("amount"), NumV(25000)), (U("hops"), NumV(3)), (U("cross_border"), VBool(true)), (U("source_count"), NumV(3))], U("[object Object]"))
    ], U(""))
  else if name == U("travel_rule_example") then
    VArr([
      VObj([(U("id"), VStr(U("TX001"))), (U("amount"), NumV(1500)), (U("cross_border"), VBool(true)), (U("originator_info"), VNull), (U("beneficiary_info"), VNull)], U("[object Object]")),
      VObj([(U("id"), VStr(U("TX002"))), (U("amount"), NumV(2000)), (U("cross_border"), VBool(true)), (U("originator_info"), VNull), (U("beneficiary_info"), VNull)], U("[object Object]"))
    ], U(""))
  else VStr(U("unknown"))
}

function Txs(pp: V): seq<V> {
  var t := Get(pp, U("transactions"));
  if !Nullish(t) && t.VArr? && |t.a| > 0 then t.a
  else
    var sn := Get(pp, U("scenario"));
    var name := if Nullish(sn) then U("structuring_example") else JsStr(sn);
    var sc := Scenario(name);
    if sc.VArr? then sc.a else Scenario(U("structuring_example")).a
}

// ---- Account profiles ----
datatype Acct = Acct(key: seq<int>, acctVal: V, count: int, total4: int, max4: int, avg4: int)

function FindAcct(acc: seq<Acct>, k: seq<int>): int
  ensures FindAcct(acc, k) == -1 || (0 <= FindAcct(acc, k) < |acc| && acc[FindAcct(acc, k)].key == k)
  decreases |acc|
{
  if |acc| == 0 then -1 else if acc[0].key == k then 0 else var r := FindAcct(acc[1..], k); if r < 0 then -1 else r + 1
}
function AddAcct(acc: seq<Acct>, s: Sc): seq<Acct> {
  var k := JsStr(s.acct);
  var idx := FindAcct(acc, k);
  if idx < 0 then acc + [Acct(k, s.acct, 1, s.comp4, s.comp4, 0)]
  else
    var a := acc[idx];
    var m := if s.comp4 > a.max4 then s.comp4 else a.max4;
    acc[..idx] + [Acct(k, a.acctVal, a.count + 1, a.total4 + s.comp4, m, 0)] + acc[idx + 1..]
}
function AddAllAccounts(sc: seq<Sc>): seq<Acct> decreases |sc| {
  if |sc| == 0 then [] else AddAcct(AddAllAccounts(sc[..|sc| - 1]), sc[|sc| - 1])
}
function WithAvg(acc: seq<Acct>): seq<Acct> {
  seq(|acc|, k requires 0 <= k < |acc| => Acct(acc[k].key, acc[k].acctVal, acc[k].count, acc[k].total4, acc[k].max4, HalfUpDiv(acc[k].total4, acc[k].count)))
}
function InsDesc(a: Acct, xs: seq<Acct>): seq<Acct> decreases |xs| {
  if |xs| == 0 then [a] else if a.max4 > xs[0].max4 then [a] + xs else [xs[0]] + InsDesc(a, xs[1..])
}
function SortDesc(xs: seq<Acct>): seq<Acct> decreases |xs| {
  if |xs| == 0 then [] else InsDesc(xs[|xs| - 1], SortDesc(xs[..|xs| - 1]))
}
function Take10(xs: seq<Acct>): seq<Acct> { if |xs| <= 10 then xs else xs[..10] }

// Object.values(accounts) enumerates canonical array-index keys first, in ascending numeric order, then the rest in insertion order.
function IndexVal(k: seq<int>): int {
  if |k| == 0 then -1
  else if k[0] == 48 && |k| > 1 then -1
  else if k[0] == 43 || k[0] == 45 then -1
  else if !(Dg(k[0]) && (|k| == 1 || forall j :: 1 <= j < |k| ==> Dg(k[j]))) then -1
  else match ParseNum(k) case NFin(n, 1) => if 0 <= n < 4294967295 then n else -1 case _ => -1
}
predicate IsIndexKey(k: seq<int>) { IndexVal(k) >= 0 }
function InsIdx(a: Acct, xs: seq<Acct>): seq<Acct> decreases |xs| {
  if |xs| == 0 then [a]
  else if IndexVal(a.key) < IndexVal(xs[0].key) then [a] + xs
  else [xs[0]] + InsIdx(a, xs[1..])
}
function SortIdx(xs: seq<Acct>): seq<Acct> decreases |xs| {
  if |xs| == 0 then [] else InsIdx(xs[|xs| - 1], SortIdx(xs[..|xs| - 1]))
}
function FilterIdx(acc: seq<Acct>): seq<Acct> decreases |acc| {
  if |acc| == 0 then [] else (if IsIndexKey(acc[0].key) then [acc[0]] else []) + FilterIdx(acc[1..])
}
function FilterNonIdx(acc: seq<Acct>): seq<Acct> decreases |acc| {
  if |acc| == 0 then [] else (if !IsIndexKey(acc[0].key) then [acc[0]] else []) + FilterNonIdx(acc[1..])
}
function ReorderKeys(acc: seq<Acct>): seq<Acct> { SortIdx(FilterIdx(acc)) + FilterNonIdx(acc) }

// ---- Aggregation ----
function Sum4(sc: seq<Sc>): int decreases |sc| { if |sc| == 0 then 0 else sc[0].comp4 + Sum4(sc[1..]) }
function Max4(sc: seq<Sc>): int decreases |sc| {
  if |sc| == 0 then 0 else var r := Max4(sc[1..]); if sc[0].comp4 > r then sc[0].comp4 else r
}
function CountRisk(sc: seq<Sc>, lvl: seq<int>): int decreases |sc| {
  if |sc| == 0 then 0 else (if sc[0].risk == lvl then 1 else 0) + CountRisk(sc[1..], lvl)
}
function CountTrav(sc: seq<Sc>): int decreases |sc| {
  if |sc| == 0 then 0 else (if sc[0].travViol then 1 else 0) + CountTrav(sc[1..])
}
function Hit(sc: seq<Sc>, f: Sc -> Num, k: int): int decreases |sc| {
  if |sc| == 0 then 0 else (if NGt(f(sc[0]), NFin(k, 10)) then 1 else 0) + Hit(sc[1..], f, k)
}

datatype Out = Out(
  overall: seq<int>, txCount: int, highCount: int, medCount: int,
  avg4: int, max4: int, travViol: int,
  hitStruct: int, hitLayer: int, hitFunnel: int, hitRound: int, hitVel: int, hitTravel: int,
  top: seq<Acct>
)

function {:opaque} ScAll(pp: V): seq<Sc> { ScoreAll(Txs(pp), ParamST(pp)) }

function Compute(pp: V): Out {
  var sc := ScAll(pp);
  var n := |sc|;
  var s4 := Sum4(sc);
  var a4 := if n > 0 then HalfUpDiv(s4, n) else 0;
  Out(
    if a4 >= 6000 then U("HIGH") else if a4 >= 3000 then U("MEDIUM") else U("LOW"),
    n, CountRisk(sc, U("HIGH")), CountRisk(sc, U("MEDIUM")),
    a4, Max4(sc), CountTrav(sc),
    Hit(sc, (x: Sc) => x.struct, 3), Hit(sc, (x: Sc) => x.layer, 3),
    Hit(sc, (x: Sc) => x.funnel, 3), Hit(sc, (x: Sc) => x.roundTrip, 3),
    Hit(sc, (x: Sc) => x.velocity, 3), Hit(sc, (x: Sc) => x.travel, 3),
    Take10(SortDesc(WithAvg(ReorderKeys(AddAllAccounts(sc)))))
  )
}

method TwinCompute(pp: V) returns (o: Out)
  ensures o.overall == (if o.avg4 >= 6000 then U("HIGH") else if o.avg4 >= 3000 then U("MEDIUM") else U("LOW"))
  ensures o.txCount == |Txs(pp)|
  ensures o.highCount == CountRisk(ScAll(pp), U("HIGH"))
  ensures o.medCount == CountRisk(ScAll(pp), U("MEDIUM"))
  ensures o.avg4 == (if o.txCount > 0 then HalfUpDiv(Sum4(ScAll(pp)), o.txCount) else 0)
  ensures o.max4 == Max4(ScAll(pp))
  ensures o.travViol == CountTrav(ScAll(pp))
  ensures o.hitStruct == Hit(ScAll(pp), (x: Sc) => x.struct, 3)
  ensures o.hitLayer == Hit(ScAll(pp), (x: Sc) => x.layer, 3)
  ensures o.hitFunnel == Hit(ScAll(pp), (x: Sc) => x.funnel, 3)
  ensures o.hitRound == Hit(ScAll(pp), (x: Sc) => x.roundTrip, 3)
  ensures o.hitVel == Hit(ScAll(pp), (x: Sc) => x.velocity, 3)
  ensures o.hitTravel == Hit(ScAll(pp), (x: Sc) => x.travel, 3)
  ensures o.top == Take10(SortDesc(WithAvg(ReorderKeys(AddAllAccounts(ScAll(pp))))))
  ensures |o.top| <= 10
  ensures forall k :: 0 <= k < |o.top| ==> o.top[k].avg4 == HalfUpDiv(o.top[k].total4, o.top[k].count)
  ensures SortedDesc(o.top)
{
  o := Compute(pp);
  LScAllLen(pp);
  var w := WithAvg(ReorderKeys(AddAllAccounts(ScAll(pp))));
  LSortDesc(w);
  LSortDescMem(w);
  LTake10Mem(SortDesc(w));
  assert forall k :: 0 <= k < |o.top| ==> o.top[k].avg4 == HalfUpDiv(o.top[k].total4, o.top[k].count);
  assert SortedDesc(o.top);
}

method TwinComputeFull(pp: V) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: V)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.overall == (if o.avg4 >= 6000 then U("HIGH") else if o.avg4 >= 3000 then U("MEDIUM") else U("LOW"));
  assert o.txCount == |Txs(pp)|;
  assert o.highCount == CountRisk(ScAll(pp), U("HIGH"));
  assert o.medCount == CountRisk(ScAll(pp), U("MEDIUM"));
  assert o.avg4 == (if o.txCount > 0 then HalfUpDiv(Sum4(ScAll(pp)), o.txCount) else 0);
  assert o.max4 == Max4(ScAll(pp));
  assert o.travViol == CountTrav(ScAll(pp));
  assert o.hitStruct == Hit(ScAll(pp), (x: Sc) => x.struct, 3);
  assert o.hitLayer == Hit(ScAll(pp), (x: Sc) => x.layer, 3);
  assert o.hitFunnel == Hit(ScAll(pp), (x: Sc) => x.funnel, 3);
  assert o.hitRound == Hit(ScAll(pp), (x: Sc) => x.roundTrip, 3);
  assert o.hitVel == Hit(ScAll(pp), (x: Sc) => x.velocity, 3);
  assert o.hitTravel == Hit(ScAll(pp), (x: Sc) => x.travel, 3);
  assert o.top == Take10(SortDesc(WithAvg(ReorderKeys(AddAllAccounts(ScAll(pp))))));
  assert |o.top| <= 10;
  assert forall k :: 0 <= k < |o.top| ==> o.top[k].avg4 == HalfUpDiv(o.top[k].total4, o.top[k].count);
  assert SortedDesc(o.top);
}

predicate SortedDesc(xs: seq<Acct>) { forall i, j :: 0 <= i < j < |xs| ==> xs[i].max4 >= xs[j].max4 }
lemma LSortedTail(xs: seq<Acct>) requires SortedDesc(xs) && |xs| > 0 ensures SortedDesc(xs[1..]) {
  assert forall i, j :: 0 <= i < j < |xs[1..]| ==> xs[1..][i].max4 >= xs[1..][j].max4;
}
lemma HeadMax(xs: seq<Acct>) requires SortedDesc(xs) ensures forall k :: 0 <= k < |xs| ==> xs[0].max4 >= xs[k].max4 decreases |xs| {
  if |xs| > 1 {
    LSortedTail(xs);
    HeadMax(xs[1..]);
    assert forall k :: 1 <= k < |xs| ==> xs[k] == xs[1..][k - 1];
  }
}
lemma LConsDesc(x: Acct, xs: seq<Acct>) requires SortedDesc(xs) && forall y :: y in xs ==> x.max4 >= y.max4
  ensures SortedDesc([x] + xs) && forall y :: y in [x] + xs ==> x.max4 >= y.max4
{
  assert forall y :: y in [x] + xs ==> y == x || y in xs;
  assert forall i, j :: 0 <= i < j < |[x] + xs| ==> ([x] + xs)[i].max4 >= ([x] + xs)[j].max4;
}
lemma LInsDescMem(a: Acct, xs: seq<Acct>) ensures forall y :: y in InsDesc(a, xs) ==> y == a || y in xs decreases |xs| {
  if |xs| > 0 {
    if a.max4 > xs[0].max4 { } else { LInsDescMem(a, xs[1..]); }
  }
}
lemma LInsDesc(a: Acct, xs: seq<Acct>) requires SortedDesc(xs) ensures SortedDesc(InsDesc(a, xs)) decreases |xs| {
  if |xs| > 0 {
    if a.max4 > xs[0].max4 {
      HeadMax(xs);
      LConsDesc(a, xs);
    } else {
      LSortedTail(xs);
      LInsDesc(a, xs[1..]);
      LInsDescMem(a, xs[1..]);
      HeadMax(xs);
      assert forall y :: y in InsDesc(a, xs[1..]) ==> xs[0].max4 >= y.max4;
      LConsDesc(xs[0], InsDesc(a, xs[1..]));
    }
  }
}
lemma LSortDesc(xs: seq<Acct>) ensures SortedDesc(SortDesc(xs)) decreases |xs| {
  if |xs| > 0 {
    var r := SortDesc(xs[..|xs| - 1]);
    LSortDesc(xs[..|xs| - 1]);
    LInsDesc(xs[|xs| - 1], r);
  }
}

lemma LScAllLen(pp: V) ensures |ScAll(pp)| == |Txs(pp)| { reveal ScAll(); }
lemma LSortDescMem(xs: seq<Acct>) ensures forall y :: y in SortDesc(xs) ==> y in xs decreases |xs| {
  if |xs| > 0 {
    var r := SortDesc(xs[..|xs| - 1]);
    LSortDescMem(xs[..|xs| - 1]);
    LInsDescMem(xs[|xs| - 1], r);
  }
}
lemma LTake10Mem(xs: seq<Acct>) ensures forall k :: 0 <= k < |Take10(xs)| ==> Take10(xs)[k] in xs { }

lemma UInj(a: string, b: string) requires a != b ensures U(a) != U(b) decreases |a| {
  if |a| == |b| {
    if |a| > 0 {
      if a[0] != b[0] { assert U(a)[0] != U(b)[0]; }
      else {
        assert a[1..] != b[1..];
        UInj(a[1..], b[1..]);
        assert U(a)[1..] == U(a[1..]) && U(b)[1..] == U(b[1..]);
        assert U(a) != U(b);
      }
    }
  } else { assert |U(a)| != |U(b)|; }
}


lemma LTake10Cap(xs: seq<Acct>)
  ensures |Take10(xs)| == (if |xs| <= 10 then |xs| else 10)
{
  if |xs| > 10 { assert |Take10(xs)| == 10; }
}

lemma LInsDescTie(a: Acct, b: Acct)
  requires a.max4 == b.max4
  ensures InsDesc(a, [b]) == [b, a]
{
  assert !(a.max4 > b.max4);
  assert InsDesc(a, []) == [a];
}

lemma LReorderIdxFirst(ia: Acct, na: Acct)
  requires IndexVal(ia.key) >= 0 && IndexVal(na.key) < 0
  ensures ReorderKeys([na, ia]) == [ia, na]
{
  assert IsIndexKey(ia.key);
  assert !IsIndexKey(na.key);
  assert FilterIdx([ia]) == [ia];
  assert FilterIdx([]) == [];
  assert FilterIdx([na, ia]) == [ia];
  assert FilterNonIdx([ia]) == [];
  assert FilterNonIdx([na, ia]) == [na];
  assert SortIdx([ia]) == [ia];
}

lemma LAddAcctMergesSameKey(s1: Sc, s2: Sc)
  requires JsStr(s1.acct) == JsStr(s2.acct)
  ensures var r := AddAcct(AddAcct([], s1), s2);
          |r| == 1 && r[0].count == 2 && r[0].total4 == s1.comp4 + s2.comp4 && r[0].key == JsStr(s1.acct)
{
  var a0 := Acct(JsStr(s1.acct), s1.acct, 1, s1.comp4, s1.comp4, 0);
  assert AddAcct([], s1) == [a0];
  assert FindAcct([a0], JsStr(s2.acct)) == 0;
  var r := AddAcct([a0], s2);
  assert r == [Acct(JsStr(s2.acct), a0.acctVal, 2, a0.total4 + s2.comp4, (if s2.comp4 > a0.max4 then s2.comp4 else a0.max4), 0)];
}

// ---- Witness lemmas on real example inputs ----

function Tx_T9500(): V { VObj([(U("id"), VStr(U("TX001"))), (U("amount"), NumV(9500)), (U("hops"), NumV(0)), (U("cross_border"), VBool(false))], U("[object Object]")) }
function Sc_T9500(): Sc { Sc(Tx_T9500(), VStr(U("TX001")), NFin(9500, 1), NFin(990000, 1000000), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(9, 10), NFin(3420000000000000000, 10000000000000000000), 3420, U("LOW"), true) }
lemma W_T9500()
  ensures ScoreTx(Tx_T9500(), NFin(10000, 1)) == Sc_T9500()
{
  var tx := Tx_T9500();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("hops", "id");
  UInj("hops", "amount");
  UInj("hops", "intermediaries");
  UInj("hops", "cross_border");
  UInj("hops", "source_count");
  UInj("hops", "round_trip_detected");
  UInj("hops", "same_origin_dest");
  UInj("hops", "tx_count_in_window");
  UInj("hops", "originator_info");
  UInj("hops", "beneficiary_info");
  UInj("hops", "account_id");
  UInj("cross_border", "id");
  UInj("cross_border", "amount");
  UInj("cross_border", "hops");
  UInj("cross_border", "intermediaries");
  UInj("cross_border", "source_count");
  UInj("cross_border", "round_trip_detected");
  UInj("cross_border", "same_origin_dest");
  UInj("cross_border", "tx_count_in_window");
  UInj("cross_border", "originator_info");
  UInj("cross_border", "beneficiary_info");
  UInj("cross_border", "account_id");
  assert Get(tx, U("id")) == VStr(U("TX001"));
  assert Get(tx, U("amount")) == NumV(9500);
  assert Get(tx, U("hops")) == NumV(0);
  assert Get(tx, U("cross_border")) == VBool(false);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_T9500();
}

function Tx_T9800(): V { VObj([(U("id"), VStr(U("TX002"))), (U("amount"), NumV(9800)), (U("hops"), NumV(0)), (U("cross_border"), VBool(false))], U("[object Object]")) }
function Sc_T9800(): Sc { Sc(Tx_T9800(), VStr(U("TX002")), NFin(9800, 1), NFin(996000, 1000000), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(9, 10), NFin(3438000000000000000, 10000000000000000000), 3438, U("LOW"), true) }
lemma W_T9800()
  ensures ScoreTx(Tx_T9800(), NFin(10000, 1)) == Sc_T9800()
{
  var tx := Tx_T9800();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("hops", "id");
  UInj("hops", "amount");
  UInj("hops", "intermediaries");
  UInj("hops", "cross_border");
  UInj("hops", "source_count");
  UInj("hops", "round_trip_detected");
  UInj("hops", "same_origin_dest");
  UInj("hops", "tx_count_in_window");
  UInj("hops", "originator_info");
  UInj("hops", "beneficiary_info");
  UInj("hops", "account_id");
  UInj("cross_border", "id");
  UInj("cross_border", "amount");
  UInj("cross_border", "hops");
  UInj("cross_border", "intermediaries");
  UInj("cross_border", "source_count");
  UInj("cross_border", "round_trip_detected");
  UInj("cross_border", "same_origin_dest");
  UInj("cross_border", "tx_count_in_window");
  UInj("cross_border", "originator_info");
  UInj("cross_border", "beneficiary_info");
  UInj("cross_border", "account_id");
  assert Get(tx, U("id")) == VStr(U("TX002"));
  assert Get(tx, U("amount")) == NumV(9800);
  assert Get(tx, U("hops")) == NumV(0);
  assert Get(tx, U("cross_border")) == VBool(false);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_T9800();
}

function Tx_T9200(): V { VObj([(U("id"), VStr(U("TX003"))), (U("amount"), NumV(9200)), (U("hops"), NumV(0)), (U("cross_border"), VBool(false))], U("[object Object]")) }
function Sc_T9200(): Sc { Sc(Tx_T9200(), VStr(U("TX003")), NFin(9200, 1), NFin(984000, 1000000), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(9, 10), NFin(3402000000000000000, 10000000000000000000), 3402, U("LOW"), true) }
lemma W_T9200()
  ensures ScoreTx(Tx_T9200(), NFin(10000, 1)) == Sc_T9200()
{
  var tx := Tx_T9200();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("hops", "id");
  UInj("hops", "amount");
  UInj("hops", "intermediaries");
  UInj("hops", "cross_border");
  UInj("hops", "source_count");
  UInj("hops", "round_trip_detected");
  UInj("hops", "same_origin_dest");
  UInj("hops", "tx_count_in_window");
  UInj("hops", "originator_info");
  UInj("hops", "beneficiary_info");
  UInj("hops", "account_id");
  UInj("cross_border", "id");
  UInj("cross_border", "amount");
  UInj("cross_border", "hops");
  UInj("cross_border", "intermediaries");
  UInj("cross_border", "source_count");
  UInj("cross_border", "round_trip_detected");
  UInj("cross_border", "same_origin_dest");
  UInj("cross_border", "tx_count_in_window");
  UInj("cross_border", "originator_info");
  UInj("cross_border", "beneficiary_info");
  UInj("cross_border", "account_id");
  assert Get(tx, U("id")) == VStr(U("TX003"));
  assert Get(tx, U("amount")) == NumV(9200);
  assert Get(tx, U("hops")) == NumV(0);
  assert Get(tx, U("cross_border")) == VBool(false);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_T9200();
}

function Tx_StructMid(): V { VObj([(U("id"), VStr(U("SM"))), (U("amount"), NumV(7000))], U("[object Object]")) }
function Sc_StructMid(): Sc { Sc(Tx_StructMid(), VStr(U("SM")), NFin(7000, 1), NFin(4, 10), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(9, 10), NFin(16500000000000, 100000000000000), 1650, U("LOW"), true) }
lemma W_StructMid()
  ensures ScoreTx(Tx_StructMid(), NFin(10000, 1)) == Sc_StructMid()
{
  var tx := Tx_StructMid();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  assert Get(tx, U("id")) == VStr(U("SM"));
  assert Get(tx, U("amount")) == NumV(7000);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_StructMid();
}

function Tx_StructHigh(): V { VObj([(U("id"), VStr(U("SH"))), (U("amount"), NumV(9999))], U("[object Object]")) }
function Sc_StructHigh(): Sc { Sc(Tx_StructHigh(), VStr(U("SH")), NFin(9999, 1), NFin(999980, 1000000), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(9, 10), NFin(3449940000000000000, 10000000000000000000), 3450, U("LOW"), true) }
lemma W_StructHigh()
  ensures ScoreTx(Tx_StructHigh(), NFin(10000, 1)) == Sc_StructHigh()
{
  var tx := Tx_StructHigh();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  assert Get(tx, U("id")) == VStr(U("SH"));
  assert Get(tx, U("amount")) == NumV(9999);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_StructHigh();
}

function Tx_StructLow(): V { VObj([(U("id"), VStr(U("SL"))), (U("amount"), NumV(6000))], U("[object Object]")) }
function Sc_StructLow(): Sc { Sc(Tx_StructLow(), VStr(U("SL")), NFin(6000, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(9, 10), NFin(450000000000, 10000000000000), 450, U("LOW"), true) }
lemma W_StructLow()
  ensures ScoreTx(Tx_StructLow(), NFin(10000, 1)) == Sc_StructLow()
{
  var tx := Tx_StructLow();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  assert Get(tx, U("id")) == VStr(U("SL"));
  assert Get(tx, U("amount")) == NumV(6000);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_StructLow();
}

function Tx_StructAt8000(): V { VObj([(U("id"), VStr(U("S8"))), (U("amount"), NumV(8000))], U("[object Object]")) }
function Sc_StructAt8000(): Sc { Sc(Tx_StructAt8000(), VStr(U("S8")), NFin(8000, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(9, 10), NFin(450000000000, 10000000000000), 450, U("LOW"), true) }
lemma W_StructAt8000()
  ensures ScoreTx(Tx_StructAt8000(), NFin(10000, 1)) == Sc_StructAt8000()
{
  var tx := Tx_StructAt8000();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  assert Get(tx, U("id")) == VStr(U("S8"));
  assert Get(tx, U("amount")) == NumV(8000);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_StructAt8000();
}

function Tx_Struct8200(): V { VObj([(U("id"), VStr(U("S82"))), (U("amount"), NumV(8200))], U("[object Object]")) }
function Sc_Struct8200(): Sc { Sc(Tx_Struct8200(), VStr(U("S82")), NFin(8200, 1), NFin(964000, 1000000), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(9, 10), NFin(3342000000000000000, 10000000000000000000), 3342, U("LOW"), true) }
lemma W_Struct8200()
  ensures ScoreTx(Tx_Struct8200(), NFin(10000, 1)) == Sc_Struct8200()
{
  var tx := Tx_Struct8200();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  assert Get(tx, U("id")) == VStr(U("S82"));
  assert Get(tx, U("amount")) == NumV(8200);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_Struct8200();
}

function Tx_Struct6200(): V { VObj([(U("id"), VStr(U("S62"))), (U("amount"), NumV(6200))], U("[object Object]")) }
function Sc_Struct6200(): Sc { Sc(Tx_Struct6200(), VStr(U("S62")), NFin(6200, 1), NFin(4, 10), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(9, 10), NFin(16500000000000, 100000000000000), 1650, U("LOW"), true) }
lemma W_Struct6200()
  ensures ScoreTx(Tx_Struct6200(), NFin(10000, 1)) == Sc_Struct6200()
{
  var tx := Tx_Struct6200();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  assert Get(tx, U("id")) == VStr(U("S62"));
  assert Get(tx, U("amount")) == NumV(6200);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_Struct6200();
}

function Tx_StructAt10000(): V { VObj([(U("id"), VStr(U("S10"))), (U("amount"), NumV(10000))], U("[object Object]")) }
function Sc_StructAt10000(): Sc { Sc(Tx_StructAt10000(), VStr(U("S10")), NFin(10000, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(9, 10), NFin(450000000000, 10000000000000), 450, U("LOW"), true) }
lemma W_StructAt10000()
  ensures ScoreTx(Tx_StructAt10000(), NFin(10000, 1)) == Sc_StructAt10000()
{
  var tx := Tx_StructAt10000();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  assert Get(tx, U("id")) == VStr(U("S10"));
  assert Get(tx, U("amount")) == NumV(10000);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_StructAt10000();
}

function Tx_Layering2(): V { VObj([(U("id"), VStr(U("L2"))), (U("amount"), NumV(100)), (U("hops"), NumV(2))], U("[object Object]")) }
function Sc_Layering2(): Sc { Sc(Tx_Layering2(), VStr(U("L2")), NFin(100, 1), NFin(0, 1), NFin(5, 10), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(1250000000000, 10000000000000), 1250, U("LOW"), false) }
lemma W_Layering2()
  ensures ScoreTx(Tx_Layering2(), NFin(10000, 1)) == Sc_Layering2()
{
  var tx := Tx_Layering2();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("hops", "id");
  UInj("hops", "amount");
  UInj("hops", "intermediaries");
  UInj("hops", "cross_border");
  UInj("hops", "source_count");
  UInj("hops", "round_trip_detected");
  UInj("hops", "same_origin_dest");
  UInj("hops", "tx_count_in_window");
  UInj("hops", "originator_info");
  UInj("hops", "beneficiary_info");
  UInj("hops", "account_id");
  assert Get(tx, U("id")) == VStr(U("L2"));
  assert Get(tx, U("amount")) == NumV(100);
  assert Get(tx, U("hops")) == NumV(2);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_Layering2();
}

function Tx_Layering3(): V { VObj([(U("id"), VStr(U("L3"))), (U("amount"), NumV(100)), (U("hops"), NumV(3))], U("[object Object]")) }
function Sc_Layering3(): Sc { Sc(Tx_Layering3(), VStr(U("L3")), NFin(100, 1), NFin(0, 1), NFin(75, 100), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(18750000000000, 100000000000000), 1875, U("LOW"), false) }
lemma W_Layering3()
  ensures ScoreTx(Tx_Layering3(), NFin(10000, 1)) == Sc_Layering3()
{
  var tx := Tx_Layering3();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("hops", "id");
  UInj("hops", "amount");
  UInj("hops", "intermediaries");
  UInj("hops", "cross_border");
  UInj("hops", "source_count");
  UInj("hops", "round_trip_detected");
  UInj("hops", "same_origin_dest");
  UInj("hops", "tx_count_in_window");
  UInj("hops", "originator_info");
  UInj("hops", "beneficiary_info");
  UInj("hops", "account_id");
  assert Get(tx, U("id")) == VStr(U("L3"));
  assert Get(tx, U("amount")) == NumV(100);
  assert Get(tx, U("hops")) == NumV(3);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_Layering3();
}

function Tx_Layering8(): V { VObj([(U("id"), VStr(U("L8"))), (U("amount"), NumV(100)), (U("hops"), NumV(8))], U("[object Object]")) }
function Sc_Layering8(): Sc { Sc(Tx_Layering8(), VStr(U("L8")), NFin(100, 1), NFin(0, 1), NFin(1, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(250000000000, 1000000000000), 2500, U("LOW"), false) }
lemma W_Layering8()
  ensures ScoreTx(Tx_Layering8(), NFin(10000, 1)) == Sc_Layering8()
{
  var tx := Tx_Layering8();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("hops", "id");
  UInj("hops", "amount");
  UInj("hops", "intermediaries");
  UInj("hops", "cross_border");
  UInj("hops", "source_count");
  UInj("hops", "round_trip_detected");
  UInj("hops", "same_origin_dest");
  UInj("hops", "tx_count_in_window");
  UInj("hops", "originator_info");
  UInj("hops", "beneficiary_info");
  UInj("hops", "account_id");
  assert Get(tx, U("id")) == VStr(U("L8"));
  assert Get(tx, U("amount")) == NumV(100);
  assert Get(tx, U("hops")) == NumV(8);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_Layering8();
}

function Tx_Intermediaries(): V { VObj([(U("id"), VStr(U("IM"))), (U("amount"), NumV(100)), (U("intermediaries"), NumV(4))], U("[object Object]")) }
function Sc_Intermediaries(): Sc { Sc(Tx_Intermediaries(), VStr(U("IM")), NFin(100, 1), NFin(0, 1), NFin(1, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(250000000000, 1000000000000), 2500, U("LOW"), false) }
lemma W_Intermediaries()
  ensures ScoreTx(Tx_Intermediaries(), NFin(10000, 1)) == Sc_Intermediaries()
{
  var tx := Tx_Intermediaries();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("intermediaries", "id");
  UInj("intermediaries", "amount");
  UInj("intermediaries", "hops");
  UInj("intermediaries", "cross_border");
  UInj("intermediaries", "source_count");
  UInj("intermediaries", "round_trip_detected");
  UInj("intermediaries", "same_origin_dest");
  UInj("intermediaries", "tx_count_in_window");
  UInj("intermediaries", "originator_info");
  UInj("intermediaries", "beneficiary_info");
  UInj("intermediaries", "account_id");
  assert Get(tx, U("id")) == VStr(U("IM"));
  assert Get(tx, U("amount")) == NumV(100);
  assert Get(tx, U("intermediaries")) == NumV(4);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_Intermediaries();
}

function Tx_Funnel2(): V { VObj([(U("id"), VStr(U("F2"))), (U("amount"), NumV(100)), (U("cross_border"), VBool(true)), (U("source_count"), NumV(2))], U("[object Object]")) }
function Sc_Funnel2(): Sc { Sc(Tx_Funnel2(), VStr(U("F2")), NFin(100, 1), NFin(0, 1), NFin(0, 1), NFin(40, 100), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(8000000000000, 100000000000000), 800, U("LOW"), false) }
lemma W_Funnel2()
  ensures ScoreTx(Tx_Funnel2(), NFin(10000, 1)) == Sc_Funnel2()
{
  var tx := Tx_Funnel2();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("cross_border", "id");
  UInj("cross_border", "amount");
  UInj("cross_border", "hops");
  UInj("cross_border", "intermediaries");
  UInj("cross_border", "source_count");
  UInj("cross_border", "round_trip_detected");
  UInj("cross_border", "same_origin_dest");
  UInj("cross_border", "tx_count_in_window");
  UInj("cross_border", "originator_info");
  UInj("cross_border", "beneficiary_info");
  UInj("cross_border", "account_id");
  UInj("source_count", "id");
  UInj("source_count", "amount");
  UInj("source_count", "hops");
  UInj("source_count", "intermediaries");
  UInj("source_count", "cross_border");
  UInj("source_count", "round_trip_detected");
  UInj("source_count", "same_origin_dest");
  UInj("source_count", "tx_count_in_window");
  UInj("source_count", "originator_info");
  UInj("source_count", "beneficiary_info");
  UInj("source_count", "account_id");
  assert Get(tx, U("id")) == VStr(U("F2"));
  assert Get(tx, U("amount")) == NumV(100);
  assert Get(tx, U("cross_border")) == VBool(true);
  assert Get(tx, U("source_count")) == NumV(2);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_Funnel2();
}

function Tx_Funnel3(): V { VObj([(U("id"), VStr(U("F3"))), (U("amount"), NumV(100)), (U("cross_border"), VBool(true)), (U("source_count"), NumV(3))], U("[object Object]")) }
function Sc_Funnel3(): Sc { Sc(Tx_Funnel3(), VStr(U("F3")), NFin(100, 1), NFin(0, 1), NFin(0, 1), NFin(60, 100), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(12000000000000, 100000000000000), 1200, U("LOW"), false) }
lemma W_Funnel3()
  ensures ScoreTx(Tx_Funnel3(), NFin(10000, 1)) == Sc_Funnel3()
{
  var tx := Tx_Funnel3();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("cross_border", "id");
  UInj("cross_border", "amount");
  UInj("cross_border", "hops");
  UInj("cross_border", "intermediaries");
  UInj("cross_border", "source_count");
  UInj("cross_border", "round_trip_detected");
  UInj("cross_border", "same_origin_dest");
  UInj("cross_border", "tx_count_in_window");
  UInj("cross_border", "originator_info");
  UInj("cross_border", "beneficiary_info");
  UInj("cross_border", "account_id");
  UInj("source_count", "id");
  UInj("source_count", "amount");
  UInj("source_count", "hops");
  UInj("source_count", "intermediaries");
  UInj("source_count", "cross_border");
  UInj("source_count", "round_trip_detected");
  UInj("source_count", "same_origin_dest");
  UInj("source_count", "tx_count_in_window");
  UInj("source_count", "originator_info");
  UInj("source_count", "beneficiary_info");
  UInj("source_count", "account_id");
  assert Get(tx, U("id")) == VStr(U("F3"));
  assert Get(tx, U("amount")) == NumV(100);
  assert Get(tx, U("cross_border")) == VBool(true);
  assert Get(tx, U("source_count")) == NumV(3);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_Funnel3();
}

function Tx_Funnel8(): V { VObj([(U("id"), VStr(U("F8"))), (U("amount"), NumV(100)), (U("cross_border"), VBool(true)), (U("source_count"), NumV(8))], U("[object Object]")) }
function Sc_Funnel8(): Sc { Sc(Tx_Funnel8(), VStr(U("F8")), NFin(100, 1), NFin(0, 1), NFin(0, 1), NFin(1, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(200000000000, 1000000000000), 2000, U("LOW"), false) }
lemma W_Funnel8()
  ensures ScoreTx(Tx_Funnel8(), NFin(10000, 1)) == Sc_Funnel8()
{
  var tx := Tx_Funnel8();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("cross_border", "id");
  UInj("cross_border", "amount");
  UInj("cross_border", "hops");
  UInj("cross_border", "intermediaries");
  UInj("cross_border", "source_count");
  UInj("cross_border", "round_trip_detected");
  UInj("cross_border", "same_origin_dest");
  UInj("cross_border", "tx_count_in_window");
  UInj("cross_border", "originator_info");
  UInj("cross_border", "beneficiary_info");
  UInj("cross_border", "account_id");
  UInj("source_count", "id");
  UInj("source_count", "amount");
  UInj("source_count", "hops");
  UInj("source_count", "intermediaries");
  UInj("source_count", "cross_border");
  UInj("source_count", "round_trip_detected");
  UInj("source_count", "same_origin_dest");
  UInj("source_count", "tx_count_in_window");
  UInj("source_count", "originator_info");
  UInj("source_count", "beneficiary_info");
  UInj("source_count", "account_id");
  assert Get(tx, U("id")) == VStr(U("F8"));
  assert Get(tx, U("amount")) == NumV(100);
  assert Get(tx, U("cross_border")) == VBool(true);
  assert Get(tx, U("source_count")) == NumV(8);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_Funnel8();
}

function Tx_RoundTripHi(): V { VObj([(U("id"), VStr(U("RH"))), (U("amount"), NumV(100)), (U("round_trip_detected"), VBool(true))], U("[object Object]")) }
function Sc_RoundTripHi(): Sc { Sc(Tx_RoundTripHi(), VStr(U("RH")), NFin(100, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(9, 10), NFin(0, 1), NFin(0, 1), NFin(1350000000000, 10000000000000), 1350, U("LOW"), false) }
lemma W_RoundTripHi()
  ensures ScoreTx(Tx_RoundTripHi(), NFin(10000, 1)) == Sc_RoundTripHi()
{
  var tx := Tx_RoundTripHi();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("round_trip_detected", "id");
  UInj("round_trip_detected", "amount");
  UInj("round_trip_detected", "hops");
  UInj("round_trip_detected", "intermediaries");
  UInj("round_trip_detected", "cross_border");
  UInj("round_trip_detected", "source_count");
  UInj("round_trip_detected", "same_origin_dest");
  UInj("round_trip_detected", "tx_count_in_window");
  UInj("round_trip_detected", "originator_info");
  UInj("round_trip_detected", "beneficiary_info");
  UInj("round_trip_detected", "account_id");
  assert Get(tx, U("id")) == VStr(U("RH"));
  assert Get(tx, U("amount")) == NumV(100);
  assert Get(tx, U("round_trip_detected")) == VBool(true);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_RoundTripHi();
}

function Tx_RoundTripLo(): V { VObj([(U("id"), VStr(U("RL"))), (U("amount"), NumV(100)), (U("same_origin_dest"), VBool(true))], U("[object Object]")) }
function Sc_RoundTripLo(): Sc { Sc(Tx_RoundTripLo(), VStr(U("RL")), NFin(100, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(5, 10), NFin(0, 1), NFin(0, 1), NFin(750000000000, 10000000000000), 750, U("LOW"), false) }
lemma W_RoundTripLo()
  ensures ScoreTx(Tx_RoundTripLo(), NFin(10000, 1)) == Sc_RoundTripLo()
{
  var tx := Tx_RoundTripLo();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("same_origin_dest", "id");
  UInj("same_origin_dest", "amount");
  UInj("same_origin_dest", "hops");
  UInj("same_origin_dest", "intermediaries");
  UInj("same_origin_dest", "cross_border");
  UInj("same_origin_dest", "source_count");
  UInj("same_origin_dest", "round_trip_detected");
  UInj("same_origin_dest", "tx_count_in_window");
  UInj("same_origin_dest", "originator_info");
  UInj("same_origin_dest", "beneficiary_info");
  UInj("same_origin_dest", "account_id");
  assert Get(tx, U("id")) == VStr(U("RL"));
  assert Get(tx, U("amount")) == NumV(100);
  assert Get(tx, U("same_origin_dest")) == VBool(true);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_RoundTripLo();
}

function Tx_Velocity5(): V { VObj([(U("id"), VStr(U("V5"))), (U("amount"), NumV(100)), (U("tx_count_in_window"), NumV(5))], U("[object Object]")) }
function Sc_Velocity5(): Sc { Sc(Tx_Velocity5(), VStr(U("V5")), NFin(100, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(4, 10), NFin(0, 1), NFin(200000000000, 10000000000000), 200, U("LOW"), false) }
lemma W_Velocity5()
  ensures ScoreTx(Tx_Velocity5(), NFin(10000, 1)) == Sc_Velocity5()
{
  var tx := Tx_Velocity5();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("tx_count_in_window", "id");
  UInj("tx_count_in_window", "amount");
  UInj("tx_count_in_window", "hops");
  UInj("tx_count_in_window", "intermediaries");
  UInj("tx_count_in_window", "cross_border");
  UInj("tx_count_in_window", "source_count");
  UInj("tx_count_in_window", "round_trip_detected");
  UInj("tx_count_in_window", "same_origin_dest");
  UInj("tx_count_in_window", "originator_info");
  UInj("tx_count_in_window", "beneficiary_info");
  UInj("tx_count_in_window", "account_id");
  assert Get(tx, U("id")) == VStr(U("V5"));
  assert Get(tx, U("amount")) == NumV(100);
  assert Get(tx, U("tx_count_in_window")) == NumV(5);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_Velocity5();
}

function Tx_Velocity10(): V { VObj([(U("id"), VStr(U("V10"))), (U("amount"), NumV(100)), (U("tx_count_in_window"), NumV(10))], U("[object Object]")) }
function Sc_Velocity10(): Sc { Sc(Tx_Velocity10(), VStr(U("V10")), NFin(100, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(80, 100), NFin(0, 1), NFin(4000000000000, 100000000000000), 400, U("LOW"), false) }
lemma W_Velocity10()
  ensures ScoreTx(Tx_Velocity10(), NFin(10000, 1)) == Sc_Velocity10()
{
  var tx := Tx_Velocity10();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("tx_count_in_window", "id");
  UInj("tx_count_in_window", "amount");
  UInj("tx_count_in_window", "hops");
  UInj("tx_count_in_window", "intermediaries");
  UInj("tx_count_in_window", "cross_border");
  UInj("tx_count_in_window", "source_count");
  UInj("tx_count_in_window", "round_trip_detected");
  UInj("tx_count_in_window", "same_origin_dest");
  UInj("tx_count_in_window", "originator_info");
  UInj("tx_count_in_window", "beneficiary_info");
  UInj("tx_count_in_window", "account_id");
  assert Get(tx, U("id")) == VStr(U("V10"));
  assert Get(tx, U("amount")) == NumV(100);
  assert Get(tx, U("tx_count_in_window")) == NumV(10);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_Velocity10();
}

function Tx_Velocity13(): V { VObj([(U("id"), VStr(U("V13"))), (U("amount"), NumV(100)), (U("tx_count_in_window"), NumV(13))], U("[object Object]")) }
function Sc_Velocity13(): Sc { Sc(Tx_Velocity13(), VStr(U("V13")), NFin(100, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(1, 1), NFin(0, 1), NFin(50000000000, 1000000000000), 500, U("LOW"), false) }
lemma W_Velocity13()
  ensures ScoreTx(Tx_Velocity13(), NFin(10000, 1)) == Sc_Velocity13()
{
  var tx := Tx_Velocity13();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("tx_count_in_window", "id");
  UInj("tx_count_in_window", "amount");
  UInj("tx_count_in_window", "hops");
  UInj("tx_count_in_window", "intermediaries");
  UInj("tx_count_in_window", "cross_border");
  UInj("tx_count_in_window", "source_count");
  UInj("tx_count_in_window", "round_trip_detected");
  UInj("tx_count_in_window", "same_origin_dest");
  UInj("tx_count_in_window", "originator_info");
  UInj("tx_count_in_window", "beneficiary_info");
  UInj("tx_count_in_window", "account_id");
  assert Get(tx, U("id")) == VStr(U("V13"));
  assert Get(tx, U("amount")) == NumV(100);
  assert Get(tx, U("tx_count_in_window")) == NumV(13);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_Velocity13();
}

function Tx_Travel800(): V { VObj([(U("id"), VStr(U("TR8"))), (U("amount"), NumV(800))], U("[object Object]")) }
function Sc_Travel800(): Sc { Sc(Tx_Travel800(), VStr(U("TR8")), NFin(800, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(5, 10), NFin(250000000000, 10000000000000), 250, U("LOW"), false) }
lemma W_Travel800()
  ensures ScoreTx(Tx_Travel800(), NFin(10000, 1)) == Sc_Travel800()
{
  var tx := Tx_Travel800();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  assert Get(tx, U("id")) == VStr(U("TR8"));
  assert Get(tx, U("amount")) == NumV(800);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_Travel800();
}

function Tx_Travel1000(): V { VObj([(U("id"), VStr(U("TR10"))), (U("amount"), NumV(1000))], U("[object Object]")) }
function Sc_Travel1000(): Sc { Sc(Tx_Travel1000(), VStr(U("TR10")), NFin(1000, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(9, 10), NFin(450000000000, 10000000000000), 450, U("LOW"), true) }
lemma W_Travel1000()
  ensures ScoreTx(Tx_Travel1000(), NFin(10000, 1)) == Sc_Travel1000()
{
  var tx := Tx_Travel1000();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  assert Get(tx, U("id")) == VStr(U("TR10"));
  assert Get(tx, U("amount")) == NumV(1000);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_Travel1000();
}

function Tx_TravelInfo(): V { VObj([(U("id"), VStr(U("TI"))), (U("amount"), NumV(1500)), (U("originator_info"), VStr(U("yes"))), (U("beneficiary_info"), VBool(true))], U("[object Object]")) }
function Sc_TravelInfo(): Sc { Sc(Tx_TravelInfo(), VStr(U("TI")), NFin(1500, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1000000000000), 0, U("LOW"), false) }
lemma W_TravelInfo()
  ensures ScoreTx(Tx_TravelInfo(), NFin(10000, 1)) == Sc_TravelInfo()
{
  var tx := Tx_TravelInfo();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("originator_info", "id");
  UInj("originator_info", "amount");
  UInj("originator_info", "hops");
  UInj("originator_info", "intermediaries");
  UInj("originator_info", "cross_border");
  UInj("originator_info", "source_count");
  UInj("originator_info", "round_trip_detected");
  UInj("originator_info", "same_origin_dest");
  UInj("originator_info", "tx_count_in_window");
  UInj("originator_info", "beneficiary_info");
  UInj("originator_info", "account_id");
  UInj("beneficiary_info", "id");
  UInj("beneficiary_info", "amount");
  UInj("beneficiary_info", "hops");
  UInj("beneficiary_info", "intermediaries");
  UInj("beneficiary_info", "cross_border");
  UInj("beneficiary_info", "source_count");
  UInj("beneficiary_info", "round_trip_detected");
  UInj("beneficiary_info", "same_origin_dest");
  UInj("beneficiary_info", "tx_count_in_window");
  UInj("beneficiary_info", "originator_info");
  UInj("beneficiary_info", "account_id");
  assert Get(tx, U("id")) == VStr(U("TI"));
  assert Get(tx, U("amount")) == NumV(1500);
  assert Get(tx, U("originator_info")) == VStr(U("yes"));
  assert Get(tx, U("beneficiary_info")) == VBool(true);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_TravelInfo();
}

function Tx_TravelHalfInfo(): V { VObj([(U("id"), VStr(U("TH"))), (U("amount"), NumV(1500)), (U("originator_info"), VStr(U("yes")))], U("[object Object]")) }
function Sc_TravelHalfInfo(): Sc { Sc(Tx_TravelHalfInfo(), VStr(U("TH")), NFin(1500, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(9, 10), NFin(450000000000, 10000000000000), 450, U("LOW"), true) }
lemma W_TravelHalfInfo()
  ensures ScoreTx(Tx_TravelHalfInfo(), NFin(10000, 1)) == Sc_TravelHalfInfo()
{
  var tx := Tx_TravelHalfInfo();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("originator_info", "id");
  UInj("originator_info", "amount");
  UInj("originator_info", "hops");
  UInj("originator_info", "intermediaries");
  UInj("originator_info", "cross_border");
  UInj("originator_info", "source_count");
  UInj("originator_info", "round_trip_detected");
  UInj("originator_info", "same_origin_dest");
  UInj("originator_info", "tx_count_in_window");
  UInj("originator_info", "beneficiary_info");
  UInj("originator_info", "account_id");
  assert Get(tx, U("id")) == VStr(U("TH"));
  assert Get(tx, U("amount")) == NumV(1500);
  assert Get(tx, U("originator_info")) == VStr(U("yes"));
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_TravelHalfInfo();
}

function Tx_HighRisk(): V { VObj([(U("id"), VStr(U("TX-HIGH-01"))), (U("account_id"), VStr(U("ACCT-001"))), (U("amount"), NumV(9999)), (U("hops"), NumV(4)), (U("cross_border"), VBool(true)), (U("source_count"), NumV(2)), (U("round_trip_detected"), VBool(true)), (U("tx_count_in_window"), NumV(10)), (U("originator_info"), VNull), (U("beneficiary_info"), VNull)], U("[object Object]")) }
function Sc_HighRisk(): Sc { Sc(Tx_HighRisk(), VStr(U("TX-HIGH-01")), NFin(9999, 1), NFin(999980, 1000000), NFin(1, 1), NFin(40, 100), NFin(9, 10), NFin(80, 100), NFin(9, 10), NFin(849994000000000000000000, 1000000000000000000000000), 8500, U("HIGH"), true) }
lemma W_HighRisk()
  ensures ScoreTx(Tx_HighRisk(), NFin(10000, 1)) == Sc_HighRisk()
{
  var tx := Tx_HighRisk();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("account_id", "id");
  UInj("account_id", "amount");
  UInj("account_id", "hops");
  UInj("account_id", "intermediaries");
  UInj("account_id", "cross_border");
  UInj("account_id", "source_count");
  UInj("account_id", "round_trip_detected");
  UInj("account_id", "same_origin_dest");
  UInj("account_id", "tx_count_in_window");
  UInj("account_id", "originator_info");
  UInj("account_id", "beneficiary_info");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("hops", "id");
  UInj("hops", "amount");
  UInj("hops", "intermediaries");
  UInj("hops", "cross_border");
  UInj("hops", "source_count");
  UInj("hops", "round_trip_detected");
  UInj("hops", "same_origin_dest");
  UInj("hops", "tx_count_in_window");
  UInj("hops", "originator_info");
  UInj("hops", "beneficiary_info");
  UInj("hops", "account_id");
  UInj("cross_border", "id");
  UInj("cross_border", "amount");
  UInj("cross_border", "hops");
  UInj("cross_border", "intermediaries");
  UInj("cross_border", "source_count");
  UInj("cross_border", "round_trip_detected");
  UInj("cross_border", "same_origin_dest");
  UInj("cross_border", "tx_count_in_window");
  UInj("cross_border", "originator_info");
  UInj("cross_border", "beneficiary_info");
  UInj("cross_border", "account_id");
  UInj("source_count", "id");
  UInj("source_count", "amount");
  UInj("source_count", "hops");
  UInj("source_count", "intermediaries");
  UInj("source_count", "cross_border");
  UInj("source_count", "round_trip_detected");
  UInj("source_count", "same_origin_dest");
  UInj("source_count", "tx_count_in_window");
  UInj("source_count", "originator_info");
  UInj("source_count", "beneficiary_info");
  UInj("source_count", "account_id");
  UInj("round_trip_detected", "id");
  UInj("round_trip_detected", "amount");
  UInj("round_trip_detected", "hops");
  UInj("round_trip_detected", "intermediaries");
  UInj("round_trip_detected", "cross_border");
  UInj("round_trip_detected", "source_count");
  UInj("round_trip_detected", "same_origin_dest");
  UInj("round_trip_detected", "tx_count_in_window");
  UInj("round_trip_detected", "originator_info");
  UInj("round_trip_detected", "beneficiary_info");
  UInj("round_trip_detected", "account_id");
  UInj("tx_count_in_window", "id");
  UInj("tx_count_in_window", "amount");
  UInj("tx_count_in_window", "hops");
  UInj("tx_count_in_window", "intermediaries");
  UInj("tx_count_in_window", "cross_border");
  UInj("tx_count_in_window", "source_count");
  UInj("tx_count_in_window", "round_trip_detected");
  UInj("tx_count_in_window", "same_origin_dest");
  UInj("tx_count_in_window", "originator_info");
  UInj("tx_count_in_window", "beneficiary_info");
  UInj("tx_count_in_window", "account_id");
  UInj("originator_info", "id");
  UInj("originator_info", "amount");
  UInj("originator_info", "hops");
  UInj("originator_info", "intermediaries");
  UInj("originator_info", "cross_border");
  UInj("originator_info", "source_count");
  UInj("originator_info", "round_trip_detected");
  UInj("originator_info", "same_origin_dest");
  UInj("originator_info", "tx_count_in_window");
  UInj("originator_info", "beneficiary_info");
  UInj("originator_info", "account_id");
  UInj("beneficiary_info", "id");
  UInj("beneficiary_info", "amount");
  UInj("beneficiary_info", "hops");
  UInj("beneficiary_info", "intermediaries");
  UInj("beneficiary_info", "cross_border");
  UInj("beneficiary_info", "source_count");
  UInj("beneficiary_info", "round_trip_detected");
  UInj("beneficiary_info", "same_origin_dest");
  UInj("beneficiary_info", "tx_count_in_window");
  UInj("beneficiary_info", "originator_info");
  UInj("beneficiary_info", "account_id");
  assert Get(tx, U("id")) == VStr(U("TX-HIGH-01"));
  assert Get(tx, U("account_id")) == VStr(U("ACCT-001"));
  assert Get(tx, U("amount")) == NumV(9999);
  assert Get(tx, U("hops")) == NumV(4);
  assert Get(tx, U("cross_border")) == VBool(true);
  assert Get(tx, U("source_count")) == NumV(2);
  assert Get(tx, U("round_trip_detected")) == VBool(true);
  assert Get(tx, U("tx_count_in_window")) == NumV(10);
  assert Get(tx, U("originator_info")) == VNull;
  assert Get(tx, U("beneficiary_info")) == VNull;
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_HighRisk();
}

function Tx_RiskHiGap(): V { VObj([(U("id"), VStr(U("RHI"))), (U("amount"), NumV(6200)), (U("hops"), NumV(4)), (U("cross_border"), VBool(true)), (U("source_count"), NumV(4)), (U("round_trip_detected"), VBool(true)), (U("tx_count_in_window"), NumV(10)), (U("originator_info"), VStr(U("x"))), (U("beneficiary_info"), VBool(true))], U("[object Object]")) }
function Sc_RiskHiGap(): Sc { Sc(Tx_RiskHiGap(), VStr(U("RHI")), NFin(6200, 1), NFin(4, 10), NFin(1, 1), NFin(80, 100), NFin(9, 10), NFin(80, 100), NFin(0, 1), NFin(705000000000000000, 1000000000000000000), 7050, U("HIGH"), false) }
lemma W_RiskHiGap()
  ensures ScoreTx(Tx_RiskHiGap(), NFin(10000, 1)) == Sc_RiskHiGap()
{
  var tx := Tx_RiskHiGap();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("hops", "id");
  UInj("hops", "amount");
  UInj("hops", "intermediaries");
  UInj("hops", "cross_border");
  UInj("hops", "source_count");
  UInj("hops", "round_trip_detected");
  UInj("hops", "same_origin_dest");
  UInj("hops", "tx_count_in_window");
  UInj("hops", "originator_info");
  UInj("hops", "beneficiary_info");
  UInj("hops", "account_id");
  UInj("cross_border", "id");
  UInj("cross_border", "amount");
  UInj("cross_border", "hops");
  UInj("cross_border", "intermediaries");
  UInj("cross_border", "source_count");
  UInj("cross_border", "round_trip_detected");
  UInj("cross_border", "same_origin_dest");
  UInj("cross_border", "tx_count_in_window");
  UInj("cross_border", "originator_info");
  UInj("cross_border", "beneficiary_info");
  UInj("cross_border", "account_id");
  UInj("source_count", "id");
  UInj("source_count", "amount");
  UInj("source_count", "hops");
  UInj("source_count", "intermediaries");
  UInj("source_count", "cross_border");
  UInj("source_count", "round_trip_detected");
  UInj("source_count", "same_origin_dest");
  UInj("source_count", "tx_count_in_window");
  UInj("source_count", "originator_info");
  UInj("source_count", "beneficiary_info");
  UInj("source_count", "account_id");
  UInj("round_trip_detected", "id");
  UInj("round_trip_detected", "amount");
  UInj("round_trip_detected", "hops");
  UInj("round_trip_detected", "intermediaries");
  UInj("round_trip_detected", "cross_border");
  UInj("round_trip_detected", "source_count");
  UInj("round_trip_detected", "same_origin_dest");
  UInj("round_trip_detected", "tx_count_in_window");
  UInj("round_trip_detected", "originator_info");
  UInj("round_trip_detected", "beneficiary_info");
  UInj("round_trip_detected", "account_id");
  UInj("tx_count_in_window", "id");
  UInj("tx_count_in_window", "amount");
  UInj("tx_count_in_window", "hops");
  UInj("tx_count_in_window", "intermediaries");
  UInj("tx_count_in_window", "cross_border");
  UInj("tx_count_in_window", "source_count");
  UInj("tx_count_in_window", "round_trip_detected");
  UInj("tx_count_in_window", "same_origin_dest");
  UInj("tx_count_in_window", "originator_info");
  UInj("tx_count_in_window", "beneficiary_info");
  UInj("tx_count_in_window", "account_id");
  UInj("originator_info", "id");
  UInj("originator_info", "amount");
  UInj("originator_info", "hops");
  UInj("originator_info", "intermediaries");
  UInj("originator_info", "cross_border");
  UInj("originator_info", "source_count");
  UInj("originator_info", "round_trip_detected");
  UInj("originator_info", "same_origin_dest");
  UInj("originator_info", "tx_count_in_window");
  UInj("originator_info", "beneficiary_info");
  UInj("originator_info", "account_id");
  UInj("beneficiary_info", "id");
  UInj("beneficiary_info", "amount");
  UInj("beneficiary_info", "hops");
  UInj("beneficiary_info", "intermediaries");
  UInj("beneficiary_info", "cross_border");
  UInj("beneficiary_info", "source_count");
  UInj("beneficiary_info", "round_trip_detected");
  UInj("beneficiary_info", "same_origin_dest");
  UInj("beneficiary_info", "tx_count_in_window");
  UInj("beneficiary_info", "originator_info");
  UInj("beneficiary_info", "account_id");
  assert Get(tx, U("id")) == VStr(U("RHI"));
  assert Get(tx, U("amount")) == NumV(6200);
  assert Get(tx, U("hops")) == NumV(4);
  assert Get(tx, U("cross_border")) == VBool(true);
  assert Get(tx, U("source_count")) == NumV(4);
  assert Get(tx, U("round_trip_detected")) == VBool(true);
  assert Get(tx, U("tx_count_in_window")) == NumV(10);
  assert Get(tx, U("originator_info")) == VStr(U("x"));
  assert Get(tx, U("beneficiary_info")) == VBool(true);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_RiskHiGap();
}

function Tx_RiskMedGap(): V { VObj([(U("id"), VStr(U("RMG"))), (U("amount"), NumV(6000)), (U("hops"), NumV(2)), (U("cross_border"), VBool(true)), (U("source_count"), NumV(2)), (U("round_trip_detected"), VBool(true)), (U("tx_count_in_window"), NumV(5))], U("[object Object]")) }
function Sc_RiskMedGap(): Sc { Sc(Tx_RiskMedGap(), VStr(U("RMG")), NFin(6000, 1), NFin(0, 1), NFin(5, 10), NFin(40, 100), NFin(9, 10), NFin(4, 10), NFin(9, 10), NFin(405000000000000000, 1000000000000000000), 4050, U("MEDIUM"), true) }
lemma W_RiskMedGap()
  ensures ScoreTx(Tx_RiskMedGap(), NFin(10000, 1)) == Sc_RiskMedGap()
{
  var tx := Tx_RiskMedGap();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("hops", "id");
  UInj("hops", "amount");
  UInj("hops", "intermediaries");
  UInj("hops", "cross_border");
  UInj("hops", "source_count");
  UInj("hops", "round_trip_detected");
  UInj("hops", "same_origin_dest");
  UInj("hops", "tx_count_in_window");
  UInj("hops", "originator_info");
  UInj("hops", "beneficiary_info");
  UInj("hops", "account_id");
  UInj("cross_border", "id");
  UInj("cross_border", "amount");
  UInj("cross_border", "hops");
  UInj("cross_border", "intermediaries");
  UInj("cross_border", "source_count");
  UInj("cross_border", "round_trip_detected");
  UInj("cross_border", "same_origin_dest");
  UInj("cross_border", "tx_count_in_window");
  UInj("cross_border", "originator_info");
  UInj("cross_border", "beneficiary_info");
  UInj("cross_border", "account_id");
  UInj("source_count", "id");
  UInj("source_count", "amount");
  UInj("source_count", "hops");
  UInj("source_count", "intermediaries");
  UInj("source_count", "cross_border");
  UInj("source_count", "round_trip_detected");
  UInj("source_count", "same_origin_dest");
  UInj("source_count", "tx_count_in_window");
  UInj("source_count", "originator_info");
  UInj("source_count", "beneficiary_info");
  UInj("source_count", "account_id");
  UInj("round_trip_detected", "id");
  UInj("round_trip_detected", "amount");
  UInj("round_trip_detected", "hops");
  UInj("round_trip_detected", "intermediaries");
  UInj("round_trip_detected", "cross_border");
  UInj("round_trip_detected", "source_count");
  UInj("round_trip_detected", "same_origin_dest");
  UInj("round_trip_detected", "tx_count_in_window");
  UInj("round_trip_detected", "originator_info");
  UInj("round_trip_detected", "beneficiary_info");
  UInj("round_trip_detected", "account_id");
  UInj("tx_count_in_window", "id");
  UInj("tx_count_in_window", "amount");
  UInj("tx_count_in_window", "hops");
  UInj("tx_count_in_window", "intermediaries");
  UInj("tx_count_in_window", "cross_border");
  UInj("tx_count_in_window", "source_count");
  UInj("tx_count_in_window", "round_trip_detected");
  UInj("tx_count_in_window", "same_origin_dest");
  UInj("tx_count_in_window", "originator_info");
  UInj("tx_count_in_window", "beneficiary_info");
  UInj("tx_count_in_window", "account_id");
  assert Get(tx, U("id")) == VStr(U("RMG"));
  assert Get(tx, U("amount")) == NumV(6000);
  assert Get(tx, U("hops")) == NumV(2);
  assert Get(tx, U("cross_border")) == VBool(true);
  assert Get(tx, U("source_count")) == NumV(2);
  assert Get(tx, U("round_trip_detected")) == VBool(true);
  assert Get(tx, U("tx_count_in_window")) == NumV(5);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_RiskMedGap();
}

function Tx_LayeringTx1(): V { VObj([(U("id"), VStr(U("TX001"))), (U("amount"), NumV(50000)), (U("hops"), NumV(4)), (U("cross_border"), VBool(true))], U("[object Object]")) }
function Sc_LayeringTx1(): Sc { Sc(Tx_LayeringTx1(), VStr(U("TX001")), NFin(50000, 1), NFin(0, 1), NFin(1, 1), NFin(0, 1), NFin(0, 1), NFin(0, 1), NFin(9, 10), NFin(2950000000000, 10000000000000), 2950, U("LOW"), true) }
lemma W_LayeringTx1()
  ensures ScoreTx(Tx_LayeringTx1(), NFin(10000, 1)) == Sc_LayeringTx1()
{
  var tx := Tx_LayeringTx1();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("hops", "id");
  UInj("hops", "amount");
  UInj("hops", "intermediaries");
  UInj("hops", "cross_border");
  UInj("hops", "source_count");
  UInj("hops", "round_trip_detected");
  UInj("hops", "same_origin_dest");
  UInj("hops", "tx_count_in_window");
  UInj("hops", "originator_info");
  UInj("hops", "beneficiary_info");
  UInj("hops", "account_id");
  UInj("cross_border", "id");
  UInj("cross_border", "amount");
  UInj("cross_border", "hops");
  UInj("cross_border", "intermediaries");
  UInj("cross_border", "source_count");
  UInj("cross_border", "round_trip_detected");
  UInj("cross_border", "same_origin_dest");
  UInj("cross_border", "tx_count_in_window");
  UInj("cross_border", "originator_info");
  UInj("cross_border", "beneficiary_info");
  UInj("cross_border", "account_id");
  assert Get(tx, U("id")) == VStr(U("TX001"));
  assert Get(tx, U("amount")) == NumV(50000);
  assert Get(tx, U("hops")) == NumV(4);
  assert Get(tx, U("cross_border")) == VBool(true);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_LayeringTx1();
}

function Tx_LayeringTx2(): V { VObj([(U("id"), VStr(U("TX002"))), (U("amount"), NumV(25000)), (U("hops"), NumV(3)), (U("cross_border"), VBool(true)), (U("source_count"), NumV(3))], U("[object Object]")) }
function Sc_LayeringTx2(): Sc { Sc(Tx_LayeringTx2(), VStr(U("TX002")), NFin(25000, 1), NFin(0, 1), NFin(75, 100), NFin(60, 100), NFin(0, 1), NFin(0, 1), NFin(9, 10), NFin(35250000000000000, 100000000000000000), 3525, U("LOW"), true) }
lemma W_LayeringTx2()
  ensures ScoreTx(Tx_LayeringTx2(), NFin(10000, 1)) == Sc_LayeringTx2()
{
  var tx := Tx_LayeringTx2();
  UInj("id", "amount");
  UInj("id", "hops");
  UInj("id", "intermediaries");
  UInj("id", "cross_border");
  UInj("id", "source_count");
  UInj("id", "round_trip_detected");
  UInj("id", "same_origin_dest");
  UInj("id", "tx_count_in_window");
  UInj("id", "originator_info");
  UInj("id", "beneficiary_info");
  UInj("id", "account_id");
  UInj("amount", "id");
  UInj("amount", "hops");
  UInj("amount", "intermediaries");
  UInj("amount", "cross_border");
  UInj("amount", "source_count");
  UInj("amount", "round_trip_detected");
  UInj("amount", "same_origin_dest");
  UInj("amount", "tx_count_in_window");
  UInj("amount", "originator_info");
  UInj("amount", "beneficiary_info");
  UInj("amount", "account_id");
  UInj("hops", "id");
  UInj("hops", "amount");
  UInj("hops", "intermediaries");
  UInj("hops", "cross_border");
  UInj("hops", "source_count");
  UInj("hops", "round_trip_detected");
  UInj("hops", "same_origin_dest");
  UInj("hops", "tx_count_in_window");
  UInj("hops", "originator_info");
  UInj("hops", "beneficiary_info");
  UInj("hops", "account_id");
  UInj("cross_border", "id");
  UInj("cross_border", "amount");
  UInj("cross_border", "hops");
  UInj("cross_border", "intermediaries");
  UInj("cross_border", "source_count");
  UInj("cross_border", "round_trip_detected");
  UInj("cross_border", "same_origin_dest");
  UInj("cross_border", "tx_count_in_window");
  UInj("cross_border", "originator_info");
  UInj("cross_border", "beneficiary_info");
  UInj("cross_border", "account_id");
  UInj("source_count", "id");
  UInj("source_count", "amount");
  UInj("source_count", "hops");
  UInj("source_count", "intermediaries");
  UInj("source_count", "cross_border");
  UInj("source_count", "round_trip_detected");
  UInj("source_count", "same_origin_dest");
  UInj("source_count", "tx_count_in_window");
  UInj("source_count", "originator_info");
  UInj("source_count", "beneficiary_info");
  UInj("source_count", "account_id");
  assert Get(tx, U("id")) == VStr(U("TX002"));
  assert Get(tx, U("amount")) == NumV(25000);
  assert Get(tx, U("hops")) == NumV(3);
  assert Get(tx, U("cross_border")) == VBool(true);
  assert Get(tx, U("source_count")) == NumV(3);
  reveal ScoreTx();
  var s := ScoreTx(tx, NFin(10000, 1));
  assert s == Sc_LayeringTx2();
}

lemma WitnessDefault()
{
  var pp := VObj([], U("[object Object]"));
  UInj("TX001", "TX002"); UInj("TX001", "TX003"); UInj("TX002", "TX003");
  assert IndexVal(U("TX001")) == -1 && IndexVal(U("TX002")) == -1 && IndexVal(U("TX003")) == -1;
  W_T9500(); W_T9800(); W_T9200();
  reveal ScAll();
  assert ScAll(pp) == [Sc_T9500(), Sc_T9800(), Sc_T9200()];
  assert AddAllAccounts([]) == [];
  assert AddAllAccounts([Sc_T9500()]) == [Acct(U("TX001"), VStr(U("TX001")), 1, 3420, 3420, 0)];
  assert AddAllAccounts([Sc_T9500(), Sc_T9800()]) == [Acct(U("TX001"), VStr(U("TX001")), 1, 3420, 3420, 0),
                                                      Acct(U("TX002"), VStr(U("TX002")), 1, 3438, 3438, 0)];
  assert AddAllAccounts(ScAll(pp)) == [Acct(U("TX001"), VStr(U("TX001")), 1, 3420, 3420, 0),
                                       Acct(U("TX002"), VStr(U("TX002")), 1, 3438, 3438, 0),
                                       Acct(U("TX003"), VStr(U("TX003")), 1, 3402, 3402, 0)];
  assert ReorderKeys([Acct(U("TX001"), VStr(U("TX001")), 1, 3420, 3420, 0),
                      Acct(U("TX002"), VStr(U("TX002")), 1, 3438, 3438, 0),
                      Acct(U("TX003"), VStr(U("TX003")), 1, 3402, 3402, 0)]) ==
         [Acct(U("TX001"), VStr(U("TX001")), 1, 3420, 3420, 0),
          Acct(U("TX002"), VStr(U("TX002")), 1, 3438, 3438, 0),
          Acct(U("TX003"), VStr(U("TX003")), 1, 3402, 3402, 0)];
  assert WithAvg(ReorderKeys(AddAllAccounts(ScAll(pp)))) ==
         [Acct(U("TX001"), VStr(U("TX001")), 1, 3420, 3420, 3420),
          Acct(U("TX002"), VStr(U("TX002")), 1, 3438, 3438, 3438),
          Acct(U("TX003"), VStr(U("TX003")), 1, 3402, 3402, 3402)];
  assert InsDesc(Acct(U("TX003"), VStr(U("TX003")), 1, 3402, 3402, 3402), []) ==
         [Acct(U("TX003"), VStr(U("TX003")), 1, 3402, 3402, 3402)];
  assert SortDesc([Acct(U("TX001"), VStr(U("TX001")), 1, 3420, 3420, 3420)]) ==
         [Acct(U("TX001"), VStr(U("TX001")), 1, 3420, 3420, 3420)];
  assert InsDesc(Acct(U("TX003"), VStr(U("TX003")), 1, 3402, 3402, 3402),
                 [Acct(U("TX001"), VStr(U("TX001")), 1, 3420, 3420, 3420)]) ==
         [Acct(U("TX001"), VStr(U("TX001")), 1, 3420, 3420, 3420),
          Acct(U("TX003"), VStr(U("TX003")), 1, 3402, 3402, 3402)];
  assert SortDesc([Acct(U("TX003"), VStr(U("TX003")), 1, 3402, 3402, 3402)]) ==
         [Acct(U("TX003"), VStr(U("TX003")), 1, 3402, 3402, 3402)];
  assert SortDesc([Acct(U("TX001"), VStr(U("TX001")), 1, 3420, 3420, 3420),
                   Acct(U("TX003"), VStr(U("TX003")), 1, 3402, 3402, 3402)]) ==
         [Acct(U("TX001"), VStr(U("TX001")), 1, 3420, 3420, 3420),
          Acct(U("TX003"), VStr(U("TX003")), 1, 3402, 3402, 3402)];
  assert InsDesc(Acct(U("TX002"), VStr(U("TX002")), 1, 3438, 3438, 3438),
                 [Acct(U("TX001"), VStr(U("TX001")), 1, 3420, 3420, 3420),
                  Acct(U("TX003"), VStr(U("TX003")), 1, 3402, 3402, 3402)]) ==
         [Acct(U("TX002"), VStr(U("TX002")), 1, 3438, 3438, 3438),
          Acct(U("TX001"), VStr(U("TX001")), 1, 3420, 3420, 3420),
          Acct(U("TX003"), VStr(U("TX003")), 1, 3402, 3402, 3402)];
  assert SortDesc([Acct(U("TX001"), VStr(U("TX001")), 1, 3420, 3420, 3420),
                   Acct(U("TX002"), VStr(U("TX002")), 1, 3438, 3438, 3438),
                   Acct(U("TX003"), VStr(U("TX003")), 1, 3402, 3402, 3402)]) ==
         [Acct(U("TX002"), VStr(U("TX002")), 1, 3438, 3438, 3438),
          Acct(U("TX001"), VStr(U("TX001")), 1, 3420, 3420, 3420),
          Acct(U("TX003"), VStr(U("TX003")), 1, 3402, 3402, 3402)];
  assert SortDesc(WithAvg(ReorderKeys(AddAllAccounts(ScAll(pp))))) ==
         [Acct(U("TX002"), VStr(U("TX002")), 1, 3438, 3438, 3438),
          Acct(U("TX001"), VStr(U("TX001")), 1, 3420, 3420, 3420),
          Acct(U("TX003"), VStr(U("TX003")), 1, 3402, 3402, 3402)];
  assert Take10(SortDesc(WithAvg(ReorderKeys(AddAllAccounts(ScAll(pp)))))) ==
         [Acct(U("TX002"), VStr(U("TX002")), 1, 3438, 3438, 3438),
          Acct(U("TX001"), VStr(U("TX001")), 1, 3420, 3420, 3420),
          Acct(U("TX003"), VStr(U("TX003")), 1, 3402, 3402, 3402)];
  var o := Compute(pp);
  assert o.overall == U("MEDIUM");
  assert o.txCount == 3 && o.highCount == 0 && o.medCount == 0;
  assert o.avg4 == 3420 && o.max4 == 3438 && o.travViol == 3;
  assert o.hitStruct == 3 && o.hitLayer == 0 && o.hitFunnel == 0;
  assert o.hitRound == 0 && o.hitVel == 0 && o.hitTravel == 3;
  assert |o.top| == 3;
  assert o.top[0].acctVal == VStr(U("TX002")) && o.top[0].max4 == 3438 && o.top[0].total4 == 3438 && o.top[0].avg4 == 3438;
  assert o.top[1].acctVal == VStr(U("TX001")) && o.top[1].max4 == 3420 && o.top[1].total4 == 3420 && o.top[1].avg4 == 3420;
  assert o.top[2].acctVal == VStr(U("TX003")) && o.top[2].max4 == 3402 && o.top[2].total4 == 3402 && o.top[2].avg4 == 3402;
}

lemma WitnessHighRisk()
{
  var pp := VObj([(U("transactions"), VArr([Tx_HighRisk()], U("")))], U("[object Object]"));
  assert IndexVal(U("TX-HIGH-01")) == -1;
  W_HighRisk();
  reveal ScAll();
  assert ScAll(pp) == [Sc_HighRisk()];
  assert AddAllAccounts(ScAll(pp)) == [Acct(U("TX-HIGH-01"), VStr(U("TX-HIGH-01")), 1, 8500, 8500, 0)];
  assert ReorderKeys([Acct(U("TX-HIGH-01"), VStr(U("TX-HIGH-01")), 1, 8500, 8500, 0)]) ==
         [Acct(U("TX-HIGH-01"), VStr(U("TX-HIGH-01")), 1, 8500, 8500, 0)];
  assert WithAvg(ReorderKeys(AddAllAccounts(ScAll(pp)))) ==
         [Acct(U("TX-HIGH-01"), VStr(U("TX-HIGH-01")), 1, 8500, 8500, 8500)];
  assert SortDesc(WithAvg(ReorderKeys(AddAllAccounts(ScAll(pp))))) ==
         [Acct(U("TX-HIGH-01"), VStr(U("TX-HIGH-01")), 1, 8500, 8500, 8500)];
  assert Take10(SortDesc(WithAvg(ReorderKeys(AddAllAccounts(ScAll(pp)))))) ==
         [Acct(U("TX-HIGH-01"), VStr(U("TX-HIGH-01")), 1, 8500, 8500, 8500)];
  var o := Compute(pp);
  assert o.overall == U("HIGH");
  assert o.txCount == 1 && o.highCount == 1 && o.medCount == 0;
  assert o.avg4 == 8500 && o.max4 == 8500 && o.travViol == 1;
  assert o.hitStruct == 1 && o.hitLayer == 1 && o.hitFunnel == 1;
  assert o.hitRound == 1 && o.hitVel == 1 && o.hitTravel == 1;
  assert |o.top| == 1 && o.top[0].acctVal == VStr(U("TX-HIGH-01"));
  assert o.top[0].total4 == 8500 && o.top[0].max4 == 8500 && o.top[0].avg4 == 8500;
}

lemma WitnessLayeringRounding()
{
  var pp := VObj([(U("scenario"), VStr(U("layering_example")))], U("[object Object]"));
  UInj("TX001", "TX002");
  assert IndexVal(U("TX001")) == -1 && IndexVal(U("TX002")) == -1;
  W_LayeringTx1(); W_LayeringTx2();
  reveal ScAll();
  assert ScAll(pp) == [Sc_LayeringTx1(), Sc_LayeringTx2()];
  assert AddAllAccounts([]) == [];
  assert AddAllAccounts([Sc_LayeringTx1()]) == [Acct(U("TX001"), VStr(U("TX001")), 1, 2950, 2950, 0)];
  assert AddAllAccounts(ScAll(pp)) == [Acct(U("TX001"), VStr(U("TX001")), 1, 2950, 2950, 0),
                                       Acct(U("TX002"), VStr(U("TX002")), 1, 3525, 3525, 0)];
  assert ReorderKeys([Acct(U("TX001"), VStr(U("TX001")), 1, 2950, 2950, 0),
                      Acct(U("TX002"), VStr(U("TX002")), 1, 3525, 3525, 0)]) ==
         [Acct(U("TX001"), VStr(U("TX001")), 1, 2950, 2950, 0),
          Acct(U("TX002"), VStr(U("TX002")), 1, 3525, 3525, 0)];
  assert WithAvg(ReorderKeys(AddAllAccounts(ScAll(pp)))) ==
         [Acct(U("TX001"), VStr(U("TX001")), 1, 2950, 2950, 2950),
          Acct(U("TX002"), VStr(U("TX002")), 1, 3525, 3525, 3525)];
  assert SortDesc([Acct(U("TX001"), VStr(U("TX001")), 1, 2950, 2950, 2950),
                   Acct(U("TX002"), VStr(U("TX002")), 1, 3525, 3525, 3525)]) ==
         [Acct(U("TX002"), VStr(U("TX002")), 1, 3525, 3525, 3525),
          Acct(U("TX001"), VStr(U("TX001")), 1, 2950, 2950, 2950)];
  assert SortDesc(WithAvg(ReorderKeys(AddAllAccounts(ScAll(pp))))) ==
         [Acct(U("TX002"), VStr(U("TX002")), 1, 3525, 3525, 3525),
          Acct(U("TX001"), VStr(U("TX001")), 1, 2950, 2950, 2950)];
  assert Take10(SortDesc(WithAvg(ReorderKeys(AddAllAccounts(ScAll(pp)))))) ==
         [Acct(U("TX002"), VStr(U("TX002")), 1, 3525, 3525, 3525),
          Acct(U("TX001"), VStr(U("TX001")), 1, 2950, 2950, 2950)];
  var o := Compute(pp);
  assert o.txCount == 2 && o.avg4 == 3238 && o.max4 == 3525;
  assert o.top[0].acctVal == VStr(U("TX002")) && o.top[0].avg4 == 3525;
  assert o.top[1].acctVal == VStr(U("TX001")) && o.top[1].avg4 == 2950;
}
