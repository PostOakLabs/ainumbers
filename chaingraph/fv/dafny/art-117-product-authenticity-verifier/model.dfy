// Model of a product authenticity verifier.
// Text is a sequence of UTF-16 code units. Numbers carry their exact value and text.
// No hash or signature is evaluated here: the tool compares pasted strings only.
type str = seq<int>
datatype J = JUndef | JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(ks: seq<str>, vs: seq<J>) | JNaN | JPosInf | JNegInf
datatype Opt = None | Some(v: J)
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>) | ONaN | OInf | ONegInf

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function PairSeq(ks: seq<str>, vs: seq<J>): seq<(str, J)> { seq(|ks|, i requires 0 <= i < |ks| => (ks[i], if i < |vs| then vs[i] else JUndef)) }
function PropOpt(v: J, k: str): Opt { match v case JObj(ks, vs) => Find(PairSeq(ks, vs), k) case _ => None }
function Prop(v: J, k: str): J { match PropOpt(v, k) case Some(x) => x case None => JUndef }
function DecPos(n: int): str requires n >= 0 decreases n { if n < 10 then [48 + n] else DecPos(n / 10) + [48 + (n % 10)] }
function DecInt(n: int): str { if n < 0 then U("-") + DecPos(-n) else DecPos(n) }

// JavaScript truthiness.
function Truthy(v: J): bool {
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(r, _) => r != 0.0
  case JStr(s) => |s| != 0
  case JArr(_) => true
  case JObj(_, _) => true
  case JNaN => false
  case JPosInf => true
  case JNegInf => true
}
function StartsSha(v: J): bool {
  match v
  case JStr(s) => |s| >= 7 && s[..7] == U("sha256:")
  case _ => false
}
// Strict equality of pasted JSON leaves. Two separate objects or arrays are never the same reference.
function JEq(a: J, b: J): bool {
  match a
  case JUndef => b.JUndef?
  case JNull => b.JNull?
  case JBool(x) => b.JBool? && x == b.b
  case JNum(x, _) => b.JNum? && x == b.r
  case JStr(x) => b.JStr? && x == b.s
  case JArr(_) => false
  case JObj(_, _) => false
  case JNaN => false
  case JPosInf => b.JPosInf?
  case JNegInf => b.JNegInf?
}
// JavaScript string indexing: one UTF-16 code unit.
function Idx(v: J, i: int): J {
  match v
  case JArr(a) => if 0 <= i < |a| then a[i] else JUndef
  case JStr(s) => if 0 <= i < |s| then JStr([s[i]]) else JUndef
  case JObj(_, _) => Prop(v, DecInt(i))
  case _ => JUndef
}
datatype LenV = LVNone | LVFin(r: real) | LVPInf | LVNInf
function Space(c: int): bool { c == 9 || (10 <= c <= 13) || c == 32 || c == 160 || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x2028 || c == 0x2029 || c == 0x202F || c == 0x205F || c == 0x3000 || c == 0xFEFF }
function TrimL(s: str, i: int): int requires 0 <= i <= |s| ensures 0 <= TrimL(s, i) <= |s| decreases |s| - i { if i < |s| && Space(s[i]) then TrimL(s, i + 1) else i }
function TrimR(s: str, i: int): int requires 0 <= i <= |s| ensures 0 <= TrimR(s, i) <= i decreases i { if i > 0 && Space(s[i - 1]) then TrimR(s, i - 1) else i }
function DigVal(c: int): int { if 48 <= c <= 57 then c - 48 else -1 }
function AllDigits(s: str, i: int): bool requires 0 <= i decreases |s| - i { if i >= |s| then true else DigVal(s[i]) >= 0 && AllDigits(s, i + 1) }
function NatVal(s: str, i: int): real requires 0 <= i decreases |s| - i { if i >= |s| then 0.0 else (DigVal(s[i]) as real) * 10.0 * Pow10R(|s| - 1 - i) + NatVal(s, i + 1) }
function Pow10R(n: int): real decreases n { if n <= 0 then 1.0 else 10.0 * Pow10R(n - 1) }
function ToNum(v: J): LenV {
  match v
  case JNum(r, _) => LVFin(r)
  case JNaN => LVNone
  case JPosInf => LVPInf
  case JNegInf => LVNInf
  case JNull => LVFin(0.0)
  case JBool(x) => LVFin(if x then 1.0 else 0.0)
  case JStr(s) => var a := TrimL(s, 0); var b := TrimR(s, |s|); var t := if a <= b then s[a..b] else [];
    if |t| == 0 then LVFin(0.0)
    else if t == U("Infinity") || t == U("+Infinity") then LVPInf
    else if t == U("-Infinity") then LVNInf
    else if AllDigits(t, 0) then LVFin(NatVal(t, 0)) else LVNone
  case _ => LVNone
}
function LengthOf(v: J): LenV {
  match v
  case JStr(s) => LVFin(|s| as real)
  case JArr(a) => LVFin(|a| as real)
  case JObj(_, _) => ToNum(Prop(v, U("length")))
  case _ => LVNone
}
function PosLen(l: LenV): bool { match l case LVFin(r) => r > 0.0 case LVPInf => true case _ => false }
function LessThan(i: int, l: LenV): bool { match l case LVFin(r) => (i as real) < r case LVPInf => true case _ => false }

function Sz(v: J): nat decreases v {
  match v
  case JArr(a) => 1 + SumSz(a, 0)
  case JObj(ks, vs) => 1 + SumSz(vs, 0)
  case JStr(s) => |s|
  case _ => 1
}
function SumSz(a: seq<J>, i: int): nat requires 0 <= i decreases a, |a| - i { if i >= |a| then 0 else Sz(a[i]) + SumSz(a, i + 1) }

datatype StepB = StepVal(b: bool) | StepThrow
// The ownership loop: for i = 1..length-1, from of entry i must equal to of entry i-1.
function OwnerLoop(x: J, i: int, fuel: nat): StepB decreases fuel {
  if fuel == 0 then StepThrow
  else if !LessThan(i, LengthOf(x)) then StepVal(true)
  else
    var cur := Idx(x, i);
    if cur.JNull? || cur.JUndef? then StepThrow
    else
      var l := Prop(cur, U("from"));
      var prv := Idx(x, i - 1);
      if prv.JNull? || prv.JUndef? then StepThrow
      else
        var r := Prop(prv, U("to"));
        if !JEq(l, r) then StepVal(false) else OwnerLoop(x, i + 1, fuel - 1)
}
function Ownership(x: J): StepB {
  if x.JUndef? then StepVal(true)
  else if x.JNull? then StepThrow
  else OwnerLoop(x, 1, Sz(x) + 2)
}
function OwnershipOK(x: J): bool { match Ownership(x) case StepVal(b) => b case StepThrow => false }

function Chains117(rootOk: bool, claimed: J, lineage: J): bool {
  rootOk && PosLen(LengthOf(lineage)) && JEq(Idx(lineage, 0), claimed)
}
// JavaScript && short-circuit: presented_lineage_hashes.length is read only when the root looks valid.
function Throws117(pp: J): bool {
  if pp.JNull? || pp.JUndef? then true
  else
    var rootOk := StartsSha(Prop(pp, U("claimed_root_hash")));
    var lineage := Prop(pp, U("presented_lineage_hashes"));
    var xfers := Prop(pp, U("ownership_transfers"));
    (rootOk && lineage.JNull?) ||
    xfers.JNull? ||
    (match Ownership(xfers) case StepThrow => true case StepVal(_) => false)
}

datatype Core = Core(threw: bool, productId: J, authentic: bool, chainsToRoot: bool, ownershipContinuous: bool)

function Compute(pp: J): Core {
  if Throws117(pp) then Core(true, JNull, false, false, false)
  else
    var rootOk := StartsSha(Prop(pp, U("claimed_root_hash")));
    var lineage := Prop(pp, U("presented_lineage_hashes"));
    var xfers := Prop(pp, U("ownership_transfers"));
    var chains := Chains117(rootOk, Prop(pp, U("claimed_root_hash")), lineage);
    var oc := OwnershipOK(xfers);
    Core(false, Prop(pp, U("product_id")), chains && oc, chains, oc)
}

// ---- specification ----
lemma ThrowsProps(pp: J)
  ensures Compute(pp).threw <==> Throws117(pp)
{
}
lemma ChainProps(pp: J)
  ensures !Compute(pp).threw ==> Compute(pp).chainsToRoot == (StartsSha(Prop(pp, U("claimed_root_hash"))) && PosLen(LengthOf(Prop(pp, U("presented_lineage_hashes")))) && JEq(Idx(Prop(pp, U("presented_lineage_hashes")), 0), Prop(pp, U("claimed_root_hash"))))
{
}
lemma OwnerProps(pp: J)
  ensures !Compute(pp).threw ==> Compute(pp).ownershipContinuous == OwnershipOK(Prop(pp, U("ownership_transfers")))
  ensures !Compute(pp).threw ==> Compute(pp).authentic == (Compute(pp).chainsToRoot && Compute(pp).ownershipContinuous)
{
}

method TwinCompute(pp: J) returns (c: Core)
  ensures c.threw <==> Throws117(pp)
  ensures !c.threw ==> c.chainsToRoot == (StartsSha(Prop(pp, U("claimed_root_hash"))) && PosLen(LengthOf(Prop(pp, U("presented_lineage_hashes")))) && JEq(Idx(Prop(pp, U("presented_lineage_hashes")), 0), Prop(pp, U("claimed_root_hash"))))
  ensures !c.threw ==> c.ownershipContinuous == OwnershipOK(Prop(pp, U("ownership_transfers")))
  ensures !c.threw ==> c.authentic == (c.chainsToRoot && c.ownershipContinuous)
  ensures !c.threw ==> c.productId == Prop(pp, U("product_id"))
{
  c := Compute(pp);
  ThrowsProps(pp);
  ChainProps(pp);
  OwnerProps(pp);
}

function ToO(v: J): O {
  match v
  case JUndef => ONull
  case JNull => ONull
  case JBool(b) => OBool(b)
  case JNum(r, _) => OReal(r)
  case JStr(s) => OStr(s)
  case JArr(a) => OArr(seq(|a|, i requires 0 <= i < |a| => ToO(a[i])))
  case JObj(ks, vs) => OObj(seq(|ks|, i requires 0 <= i < |ks| => (ks[i], if i < |vs| then ToO(vs[i]) else ONull)))
  case JNaN => ONaN
  case JPosInf => OInf
  case JNegInf => ONegInf
}
function Render(c: Core): O {
  if c.threw then OStr(U("Outside"))
  else OObj([(U("product_id"), ToO(c.productId)), (U("authentic"), OBool(c.authentic)), (U("chains_to_root"), OBool(c.chainsToRoot)), (U("ownership_continuous"), OBool(c.ownershipContinuous))])
}
method TwinComputeFull(pp: J) returns (o: O) {
  var c := TwinCompute(pp);
  o := Render(c);
}
method AssertSpec(pp: J) {
  hide *;
  var c := TwinCompute(pp);
  assert c.threw <==> Throws117(pp);
  assert !c.threw ==> c.chainsToRoot == (StartsSha(Prop(pp, U("claimed_root_hash"))) && PosLen(LengthOf(Prop(pp, U("presented_lineage_hashes")))) && JEq(Idx(Prop(pp, U("presented_lineage_hashes")), 0), Prop(pp, U("claimed_root_hash"))));
  assert !c.threw ==> c.ownershipContinuous == OwnershipOK(Prop(pp, U("ownership_transfers")));
  assert !c.threw ==> c.authentic == (c.chainsToRoot && c.ownershipContinuous);
  assert !c.threw ==> c.productId == Prop(pp, U("product_id"));
}

// ---- witness lemmas ----
lemma ULen(t: string)
  ensures |U(t)| == |t|
{
}
lemma WitnessChains()
  ensures Chains117(true, JStr(U("sha256:aa")), JArr([JStr(U("sha256:aa"))])) == true
  ensures Chains117(false, JStr(U("sha256:aa")), JArr([JStr(U("sha256:aa"))])) == false
  ensures Chains117(true, JStr(U("sha256:aa")), JArr([])) == false
  ensures StartsSha(JStr(U("sha256:"))) && !StartsSha(JStr(U("sha25"))) && !StartsSha(JStr([])) && !StartsSha(JNull)
{
  ULen("sha256:");
  assert |U("sha256:")| == 7;
}
lemma WitnessOwner()
  ensures OwnershipOK(JArr([])) == true
  ensures Ownership(JNull) == StepThrow
  ensures Ownership(JUndef) == StepVal(true)
  ensures Ownership(JNum(5.0, U("5"))) == StepVal(true)
{
}
lemma WitnessOutput()
  ensures ToO(JUndef) == ONull
  ensures ToO(JStr(U("p1"))) == OStr(U("p1"))
  ensures Truthy(JArr([]))
  ensures !Truthy(JStr([]))
  ensures !Truthy(JNum(0.0, U("0")))
{
}
