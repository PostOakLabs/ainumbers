// Model of a product lineage builder.
// Text is a sequence of UTF-16 code units.
// Number inputs carry the decimal JavaScript prints for them, as an exact fraction.
// Arithmetic is exact. The one rounding step the tool does on purpose (round to 6 decimals)
// is modeled exactly.
type str = seq<int>
datatype J = JUndef | JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(ks: seq<str>, vs: seq<J>) | JNaN | JPosInf | JNegInf
datatype Opt = None | Some(v: J)
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>) | ONaN | OInf | ONegInf | OUndef

function U(t: string): str decreases |t| ensures |U(t)| == |t| { if |t| == 0 then [] else [t[0] as int] + U(t[1..]) }
function FindK(ks: seq<str>, vs: seq<J>, k: str): Opt decreases |ks| { if |ks| == 0 then None else if ks[0] == k then Some(if |vs| > 0 then vs[0] else JUndef) else FindK(ks[1..], if |vs| > 0 then vs[1..] else [], k) }
function PropOpt(v: J, k: str): Opt { match v case JObj(ks, vs) => FindK(ks, vs, k) case _ => None }
function Prop(v: J, k: str): J { match PropOpt(v, k) case Some(x) => x case None => JUndef }

function IntOf(s: str, i: int): int requires 0 <= i decreases |s| - i { if i >= |s| then 0 else DigVal(s[i]) * Pow10(|s| - 1 - i) + IntOf(s, i + 1) }
function DigVal(c: int): int { if 48 <= c <= 57 then c - 48 else -1 }
function AllDig(s: str, i: int): bool requires 0 <= i decreases |s| - i { if i >= |s| then true else DigVal(s[i]) >= 0 && AllDig(s, i + 1) }
function Pow10(n: int): int decreases n { if n <= 0 then 1 else 10 * Pow10(n - 1) }
function Pow10E(n: int): real decreases n ensures Pow10E(n) > 0.0 { if n <= 0 then 1.0 else 10.0 * Pow10E(n - 1) }
function Pow10Real(e: int): real { if e >= 0 then Pow10E(e) else 1.0 / Pow10E(-e) }
function FirstNZ(s: str, i: int): int requires 0 <= i <= |s| ensures i <= FirstNZ(s, i) <= |s| decreases |s| - i {
  if i >= |s| then i else if s[i] == 48 then FirstNZ(s, i + 1) else i
}
function FindDot(s: str, i: int): int requires 0 <= i ensures FindDot(s, i) == -1 || (i <= FindDot(s, i) < |s|) decreases |s| - i { if i >= |s| then -1 else if s[i] == 46 then i else FindDot(s, i + 1) }
function FindE(s: str, i: int): int requires 0 <= i ensures FindE(s, i) == -1 || (i <= FindE(s, i) < |s|) decreases |s| - i { if i >= |s| then -1 else if s[i] == 101 || s[i] == 69 then i else FindE(s, i + 1) }

// ---- JavaScript Number(string) ----
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: str, i: int): int requires 0 <= i <= |s| ensures 0 <= TrimL(s, i) <= |s| decreases |s| - i {
  if i >= |s| then i
  else if Space(s[i]) then var r := TrimL(s, i + 1); r
  else i
}
function TrimR(s: str, i: int): int requires 0 <= i <= |s| ensures 0 <= TrimR(s, i) <= i decreases i { if i > 0 && Space(s[i - 1]) then TrimR(s, i - 1) else i }
function Trim(s: str): str { var a := TrimL(s, 0); var b := TrimR(s, |s|); var c := if b < a then a else b; s[a..c] }

datatype Num = NFin(r: real) | NPInf | NNInf | NNaN
function AddN(a: Num, b: Num): Num {
  match a
  case NNaN => NNaN
  case NPInf => (match b case NNInf => NNaN case NNaN => NNaN case _ => NPInf)
  case NNInf => (match b case NPInf => NNaN case NNaN => NNaN case _ => NNInf)
  case NFin(x) => (match b case NNaN => NNaN case NPInf => NPInf case NNInf => NNInf case NFin(y) => NFin(x + y))
}
function BoolN(b: bool): Num { if b then NFin(1.0) else NFin(0.0) }
// Math.round(x) then divide by 1e6.
function Round6(a: Num): Num {
  match a
  case NNaN => NNaN
  case NPInf => NPInf
  case NNInf => NNInf
  case NFin(x) => NFin((((x * 1000000.0) + 0.5).Floor) as real / 1000000.0)
}
// Number(string): decimal, 0x/0b/0o, Infinity, trimmed.
function NumStr(s: str): Num {
  var t := Trim(s);
  if |t| == 0 then NFin(0.0)
  else if |t| >= 2 && t[0] == 48 && (t[1] == 120 || t[1] == 88) && |t| > 2 && AllHex(t[2..], 0) then NFin(HexInt(t[2..], 0) as real)
  else if |t| >= 2 && t[0] == 48 && (t[1] == 98 || t[1] == 66) && |t| > 2 && AllBin(t[2..], 0) then NFin(BinVal(t[2..], 0) as real)
  else if |t| >= 2 && t[0] == 48 && (t[1] == 111 || t[1] == 79) && |t| > 2 && AllOct(t[2..], 0) then NFin(OctVal(t[2..], 0) as real)
  else
    var neg := t[0] == 45;
    var plus := t[0] == 43;
    var body := if neg || plus then t[1..] else t;
    if body == U("Infinity") then (if neg then NNInf else NPInf)
    else DecVal(body, neg)
}
function AllHex(s: str, i: int): bool requires 0 <= i decreases |s| - i { if i >= |s| then true else HexVal(s[i]) >= 0 && AllHex(s, i + 1) }
function HexVal(c: int): int { if 48 <= c <= 57 then c - 48 else if 65 <= c <= 70 then c - 55 else if 97 <= c <= 102 then c - 87 else -1 }
function AllBin(s: str, i: int): bool requires 0 <= i decreases |s| - i { if i >= |s| then true else (s[i] == 48 || s[i] == 49) && AllBin(s, i + 1) }
function AllOct(s: str, i: int): bool requires 0 <= i decreases |s| - i { if i >= |s| then true else 48 <= s[i] <= 55 && AllOct(s, i + 1) }
function HexInt(s: str, i: int): int requires 0 <= i decreases |s| - i { if i >= |s| then 0 else HexVal(s[i]) * P16(|s| - 1 - i) + HexInt(s, i + 1) }
function P16(n: int): int decreases n { if n <= 0 then 1 else 16 * P16(n - 1) }
function BinVal(s: str, i: int): int requires 0 <= i decreases |s| - i { if i >= |s| then 0 else (s[i] - 48) * P2(|s| - 1 - i) + BinVal(s, i + 1) }
function P2(n: int): int decreases n { if n <= 0 then 1 else 2 * P2(n - 1) }
function OctVal(s: str, i: int): int requires 0 <= i decreases |s| - i { if i >= |s| then 0 else (s[i] - 48) * P8(|s| - 1 - i) + OctVal(s, i + 1) }
function P8(n: int): int decreases n { if n <= 0 then 1 else 8 * P8(n - 1) }
function DecVal(body: str, neg: bool): Num {
  var ePos := FindE(body, 0);
  var mant := if ePos >= 0 then body[..ePos] else body;
  var ex := if ePos >= 0 then body[ePos + 1..] else [];
  var dot := FindDot(mant, 0);
  var whole := if dot >= 0 then mant[..dot] else mant;
  var frac := if dot >= 0 then mant[dot + 1..] else [];
  if (|whole| == 0 && |frac| == 0) || (|whole| > 0 && !AllDig(whole, 0)) || (|frac| > 0 && !AllDig(frac, 0)) then NNaN
  else if ePos >= 0 && |ex| == 0 then NNaN
  else
    var exNeg := |ex| > 0 && ex[0] == 45;
    var exBody := if |ex| > 0 && (ex[0] == 45 || ex[0] == 43) then ex[1..] else ex;
    if ePos >= 0 && (|exBody| == 0 || !AllDig(exBody, 0)) then NNaN
    else
      var ds := whole + frac;
      var ip := IntOf(ds, 0);
      var e2 := (if exNeg then -IntOf(exBody, 0) else IntOf(exBody, 0)) - |frac| as int;
      if ip == 0 then NFin(0.0)
      else
        var v := (ip as real) * Pow10Real(e2);
        NFin(if neg then -v else v)
}
// String(value) as number conversion sees it, for arrays.
function ValStr(v: J): str decreases v {
  match v
  case JUndef => []
  case JNull => []
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => ArrStr(a, 0)
  case JObj(_, _) => U("[object Object]")
  case JNaN => U("NaN")
  case JPosInf => U("Infinity")
  case JNegInf => U("-Infinity")
}
function ArrStr(a: seq<J>, i: int): str requires 0 <= i decreases a, |a| - i {
  if i >= |a| then [] else (if i > 0 then U(",") else []) + ValStr(a[i]) + ArrStr(a, i + 1)
}
function ToNum(v: J): Num decreases v {
  match v
  case JUndef => NNaN
  case JNull => NFin(0.0)
  case JBool(b) => BoolN(b)
  case JNum(r, _) => NFin(r)
  case JStr(s) => NumStr(s)
  case JArr(a) => NumStr(ArrStr(a, 0))
  case JObj(_, _) => NNaN
  case JNaN => NNaN
  case JPosInf => NPInf
  case JNegInf => NNInf
}
// String(x) throws when x is an object with its own "toString" member, also inside an array.
predicate Throws(v: J) {
  match v
  case JObj(ks, vs) => FindK(ks, vs, U("toString")).Some?
  case JArr(a) => exists i | 0 <= i < |a| :: Throws(a[i])
  case _ => false
}
// Number(x) || 0
function Term(v: J): Num {
  var n := ToNum(v);
  match n case NNaN => NFin(0.0) case NFin(r) => if r == 0.0 then NFin(0.0) else NFin(r) case _ => n
}

// ---- stages ----
function StagesV(pp: J): J { Prop(pp, U("stages")) }
predicate StagesIsDefault(pp: J) { StagesV(pp).JUndef? }
predicate StagesIsArr(pp: J) { StagesV(pp).JArr? }
function StageList(pp: J): seq<J> { if StagesIsArr(pp) then StagesV(pp).a else [] }
predicate StageBadFrom(a: seq<J>, i: int) requires 0 <= i decreases |a| - i {
  if i >= |a| then false else a[i].JNull? || a[i].JUndef? || Throws(Prop(a[i], U("carbon_value"))) || StageBadFrom(a, i + 1)
}
predicate StageBad(pp: J) { StagesIsArr(pp) && StageBadFrom(StageList(pp), 0) }
// The kernel throws and the call is Outside.
predicate ThrowsPP(pp: J) {
  pp.JNull? || pp.JUndef? || !(StagesIsDefault(pp) || StagesIsArr(pp)) || StageBad(pp)
}
function HasSha(x: str): bool { |x| >= 7 && x[0] == 115 && x[1] == 104 && x[2] == 97 && x[3] == 50 && x[4] == 53 && x[5] == 54 && x[6] == 58 }
function Anchored(s: J): bool {
  match Prop(s, U("supplier_hash")) case JStr(x) => HasSha(x) case _ => false
}
function CertOf(s: J): J { match PropOpt(s, U("certification")) case Some(x) => if x.JUndef? then JNull else x case None => JNull }
function DvOf(s: J): J { match PropOpt(s, U("dataVersion")) case Some(x) => if x.JUndef? then JNull else x case None => JNull }
function StageOf(s: J): J { Prop(s, U("stage")) }
datatype Line = Line(depth: int, stage: J, anchored: bool, cert: J, dv: J)
function BuildLines(a: seq<J>, i: int): seq<Line> requires 0 <= i decreases |a| - i {
  if i >= |a| then [] else [Line(i, StageOf(a[i]), Anchored(a[i]), CertOf(a[i]), DvOf(a[i]))] + BuildLines(a, i + 1)
}
function TotalFrom(a: seq<J>, i: int, acc: Num): Num requires 0 <= i decreases |a| - i {
  if i >= |a| then acc else TotalFrom(a, i + 1, AddN(acc, Term(Prop(a[i], U("carbon_value")))))
}
function TotalOf(pp: J): Num { Round6(TotalFrom(StageList(pp), 0, NFin(0.0))) }
function PidOf(pp: J): J { match PropOpt(pp, U("product_id")) case Some(x) => if x.JUndef? then JNull else x case None => JNull }
function Nullify(v: J): J { if v.JUndef? then JNull else v }

datatype Core =
  COutside
| CBuilt(product_id: J, lineage: seq<Line>, total: Num, depth: int)

function Compute(pp: J): Core {
  if ThrowsPP(pp) then COutside
  else
    var a := StageList(pp);
    CBuilt(PidOf(pp), BuildLines(a, 0), TotalOf(pp), |a|)
}

// ---- rendering ----
function SeqO(a: seq<J>, i: int, fuel: nat): seq<O> requires 0 <= i decreases fuel {
  if fuel == 0 || i >= |a| then [] else [JtoO(a[i], fuel - 1)] + SeqO(a, i + 1, fuel - 1)
}
function PairO(ks: seq<str>, vs: seq<J>, i: int, fuel: nat): seq<(str, O)> requires 0 <= i decreases fuel {
  if fuel == 0 || i >= |ks| then [] else [(ks[i], JtoO(if i < |vs| then vs[i] else JUndef, fuel - 1))] + PairO(ks, vs, i + 1, fuel - 1)
}
function JtoO(v: J, fuel: nat): O decreases fuel {
  if fuel == 0 then ONull else
  match v
  case JUndef => OUndef
  case JNull => ONull
  case JBool(b) => OBool(b)
  case JNum(r, _) => OReal(r)
  case JStr(s) => OStr(s)
  case JArr(a) => OArr(SeqO(a, 0, fuel - 1))
  case JObj(ks, vs) => OObj(PairO(ks, vs, 0, fuel - 1))
  case JNaN => ONaN
  case JPosInf => OInf
  case JNegInf => ONegInf
}
function NumO(n: Num): O { match n case NFin(r) => OReal(r) case NPInf => OInf case NNInf => ONegInf case NNaN => ONaN }
function LineO(l: Line): O {
  OObj([(U("depth"), OInt(l.depth)), (U("stage"), JtoO(l.stage, 1000000)), (U("anchored"), OBool(l.anchored)), (U("certification"), JtoO(l.cert, 1000000)), (U("dataVersion"), JtoO(l.dv, 1000000))])
}
function Render(c: Core): O {
  match c
  case COutside => OStr(U("Outside"))
  case CBuilt(pid, lin, tot, dep) => OObj([(U("product_id"), JtoO(pid, 1000000)), (U("lineage"), OArr(seq(|lin|, i requires 0 <= i < |lin| => LineO(lin[i])))), (U("total_carbon"), NumO(tot)), (U("depth"), OInt(dep))])
}

lemma LinesOK(a: seq<J>, i: int)
  requires 0 <= i <= |a|
  ensures |BuildLines(a, i)| == |a| - i
  ensures forall k | 0 <= k < |a| - i :: BuildLines(a, i)[k] == Line(i + k, StageOf(a[i + k]), Anchored(a[i + k]), CertOf(a[i + k]), DvOf(a[i + k]))
  decreases |a| - i
{
  hide *;
  reveal BuildLines;
  if i < |a| {
    LinesOK(a, i + 1);
    var rest := BuildLines(a, i + 1);
    forall k | 0 <= k < |a| - i ensures BuildLines(a, i)[k] == Line(i + k, StageOf(a[i + k]), Anchored(a[i + k]), CertOf(a[i + k]), DvOf(a[i + k])) {
      if k > 0 {
        assert BuildLines(a, i)[k] == rest[k - 1];
        assert a[i + 1 + (k - 1)] == a[i + k];
      }
    }
  }
}

method TwinCompute(pp: J) returns (c: Core)
  ensures c.COutside? <==> ThrowsPP(pp)
  ensures !c.COutside? ==> c.depth == |StageList(pp)|
  ensures !c.COutside? ==> c.product_id == (match PropOpt(pp, U("product_id")) case Some(x) => if x.JUndef? then JNull else x case None => JNull)
  ensures !c.COutside? ==> |c.lineage| == |StageList(pp)|
  ensures !c.COutside? ==> forall k | 0 <= k < |StageList(pp)| :: c.lineage[k].depth == k
  ensures !c.COutside? ==> forall k | 0 <= k < |StageList(pp)| :: c.lineage[k].stage == Prop(StageList(pp)[k], U("stage"))
  ensures !c.COutside? ==> forall k | 0 <= k < |StageList(pp)| :: c.lineage[k].anchored == (match Prop(StageList(pp)[k], U("supplier_hash")) case JStr(x) => |x| >= 7 && x[0] == 115 && x[1] == 104 && x[2] == 97 && x[3] == 50 && x[4] == 53 && x[5] == 54 && x[6] == 58 case _ => false)
  ensures !c.COutside? ==> forall k | 0 <= k < |StageList(pp)| :: c.lineage[k].cert == (match PropOpt(StageList(pp)[k], U("certification")) case Some(x) => if x.JUndef? then JNull else x case None => JNull)
  ensures !c.COutside? ==> forall k | 0 <= k < |StageList(pp)| :: c.lineage[k].dv == (match PropOpt(StageList(pp)[k], U("dataVersion")) case Some(x) => if x.JUndef? then JNull else x case None => JNull)
  ensures !c.COutside? ==> c.total == Round6(TotalFrom(StageList(pp), 0, NFin(0.0)))
{
  hide *;
  reveal Compute, PidOf, StageOf, Anchored, HasSha, CertOf, DvOf, TotalOf;
  c := Compute(pp);
  if !c.COutside? {
    LinesOK(StageList(pp), 0);
  }
}

method TwinComputeFull(pp: J) returns (o: O) {
  var c := TwinCompute(pp);
  o := Render(c);
}

method AssertSpec(pp: J) {
  hide *;
  var c := TwinCompute(pp);
  assert c.COutside? <==> ThrowsPP(pp);
  assert !c.COutside? ==> c.depth == |StageList(pp)|;
  assert !c.COutside? ==> c.product_id == (match PropOpt(pp, U("product_id")) case Some(x) => if x.JUndef? then JNull else x case None => JNull);
  assert !c.COutside? ==> |c.lineage| == |StageList(pp)|;
  assert !c.COutside? ==> forall k | 0 <= k < |StageList(pp)| :: c.lineage[k].depth == k;
  assert !c.COutside? ==> forall k | 0 <= k < |StageList(pp)| :: c.lineage[k].stage == Prop(StageList(pp)[k], U("stage"));
  assert !c.COutside? ==> forall k | 0 <= k < |StageList(pp)| :: c.lineage[k].anchored == (match Prop(StageList(pp)[k], U("supplier_hash")) case JStr(x) => |x| >= 7 && x[0] == 115 && x[1] == 104 && x[2] == 97 && x[3] == 50 && x[4] == 53 && x[5] == 54 && x[6] == 58 case _ => false);
  assert !c.COutside? ==> forall k | 0 <= k < |StageList(pp)| :: c.lineage[k].cert == (match PropOpt(StageList(pp)[k], U("certification")) case Some(x) => if x.JUndef? then JNull else x case None => JNull);
  assert !c.COutside? ==> forall k | 0 <= k < |StageList(pp)| :: c.lineage[k].dv == (match PropOpt(StageList(pp)[k], U("dataVersion")) case Some(x) => if x.JUndef? then JNull else x case None => JNull);
  assert !c.COutside? ==> c.total == Round6(TotalFrom(StageList(pp), 0, NFin(0.0)));
}

// ---- witness lemmas ----
function WS0(): J { JObj([U("stage"), U("supplier_hash"), U("carbon_value")], [JStr(U("raw_material_extraction")), JStr(U("sha256:a")), JNum(5.2, U("5.2"))]) }
function WS1(): J { JObj([U("stage"), U("supplier_hash"), U("carbon_value")], [JStr(U("manufacturing")), JStr(U("sha256:b")), JNum(3.8, U("3.8"))]) }
function WPP(): J { JObj([U("product_id"), U("stages")], [JStr(U("GS1-DL-8712345678901")), JArr([WS0(), WS1()])]) }
lemma WitnessPrefixA()
  ensures HasSha(U("sha256:a"))
{
}
lemma WitnessPrefixB()
  ensures HasSha(U("sha256:b"))
{
}
lemma WitnessHashes()
  ensures Anchored(WS0())
  ensures Anchored(WS1())
{
  hide U;
  WitnessPrefixA();
  WitnessPrefixB();
  assert Prop(WS0(), U("supplier_hash")) == JStr(U("sha256:a"));
  assert Prop(WS1(), U("supplier_hash")) == JStr(U("sha256:b"));
}
// Two fully anchored stages with carbon values 5.2 and 3.8.
lemma WitnessPublished()
  ensures Compute(WPP()).CBuilt?
  ensures Compute(WPP()).total == NFin(9.0)
  ensures Compute(WPP()).depth == 2 && Compute(WPP()).product_id == JStr(U("GS1-DL-8712345678901"))
  ensures |Compute(WPP()).lineage| == 2 && Compute(WPP()).lineage[0].anchored && Compute(WPP()).lineage[1].anchored
{
  hide U;
  var p := WPP();
  WitnessHashes();
  assert StagesIsArr(p);
  assert StageList(p) == [WS0(), WS1()];
  assert !Throws(Prop(WS0(), U("carbon_value"))) && !Throws(Prop(WS1(), U("carbon_value")));
  assert !StageBadFrom([WS0(), WS1()], 0);
  assert !ThrowsPP(p);
  assert Term(Prop(WS0(), U("carbon_value"))) == NFin(5.2);
  assert Term(Prop(WS1(), U("carbon_value"))) == NFin(3.8);
  assert TotalFrom(StageList(p), 0, NFin(0.0)) == NFin(9.0);
  assert (9.0 * 1000000.0 + 0.5).Floor == 9000000;
  assert Round6(NFin(9.0)) == NFin(9.0);
  assert Compute(p).total == NFin(9.0) && Compute(p).depth == 2 && Compute(p).product_id == JStr(U("GS1-DL-8712345678901"));
  assert |Compute(p).lineage| == 2 && Compute(p).lineage[0].anchored && Compute(p).lineage[1].anchored;
}
// An unanchored stage with a missing hash and nullish optional fields.
function UnPP(): J { JObj([U("stages")], [JArr([JObj([U("stage"), U("carbon_value")], [JStr(U("packaging")), JNum(5.0, U("5"))])])]) }
lemma WitnessUnanchored()
  ensures Compute(UnPP()).lineage[0].anchored == false
  ensures Compute(UnPP()).lineage[0].cert == JNull
  ensures Compute(UnPP()).total == NFin(5.0)
  ensures Compute(UnPP()).product_id == JNull
{
  hide U;
  var s := JObj([U("stage"), U("carbon_value")], [JStr(U("packaging")), JNum(5.0, U("5"))]);
  var p := UnPP();
  assert StagesIsArr(p);
  assert StageList(p) == [s];
  assert !Throws(Prop(s, U("carbon_value")));
  assert !StageBadFrom([s], 0);
  assert !ThrowsPP(p);
  assert Anchored(s) == false && CertOf(s) == JNull && DvOf(s) == JNull;
  assert Term(JNum(5.0, U("5"))) == NFin(5.0);
  assert TotalFrom([s], 0, NFin(0.0)) == NFin(5.0);
  assert (5.0 * 1000000.0 + 0.5).Floor == 5000000;
  assert Round6(NFin(5.0)) == NFin(5.0);
  assert Compute(p).total == NFin(5.0);
  assert Compute(p).lineage[0].anchored == false && Compute(p).lineage[0].cert == JNull && Compute(p).product_id == JNull;
}
// A carbon value given as text is read as a number.
lemma WitnessTextNumber()
  ensures Term(JStr(U("5"))) == NFin(5.0)
{
  assert Trim(U("5")) == U("5") && FindE(U("5"), 0) == -1 && FindDot(U("5"), 0) == -1;
  assert IntOf(U("5"), 0) == 5;
  assert NumStr(U("5")) == NFin(5.0);
}
