// Target: art-38-tempo-onchain-aml
// Model of compute(pp).output_payload. The driver only tags the raw input as a JV
// and converts the result back; every test, coercion, default and string step is here.
// Numbers are the exact rational value of the double; +/-Infinity are +/-2^1024, which
// orders like Infinity and converts back to it. No rounding step exists in the kernel.
// bad == true: the kernel throws, or the input has a shape the model does not cover.

datatype NumT = Fin(x: real) | NaN | PInf | NInf | NegZ

datatype JV = JUndef | JNull | JBool(b: bool) | JNum(n: NumT) | JStr(s: string)
            | JArr(items: seq<JV>) | JObj(keys: seq<string>, vals: seq<JV>) | JOther

// ---------- JavaScript semantics (opaque: the contracts only name them) ----------

predicate IsWs(c: char)
{
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 160 || n == 5760 || (8192 <= n <= 8202) ||
  n == 8232 || n == 8233 || n == 8239 || n == 8287 || n == 12288 || n == 65279
}

function TrimStart(s: string, i: nat): nat
  requires i <= |s|
  ensures i <= TrimStart(s, i) <= |s|
  decreases |s| - i
{
  if i < |s| && IsWs(s[i]) then TrimStart(s, i + 1) else i
}

function TrimEnd(s: string, lo: nat, j: nat): nat
  requires lo <= j <= |s|
  ensures lo <= TrimEnd(s, lo, j) <= j
  decreases j
{
  if j > lo && IsWs(s[j - 1]) then TrimEnd(s, lo, j - 1) else j
}

function Trim(s: string): string
{
  var i := TrimStart(s, 0);
  s[i..TrimEnd(s, i, |s|)]
}

// Every code point whose toUpperCase() contains ASCII; all others never match the ASCII needles.
function UpChar(c: char): string
{
  var n := c as int;
  if 97 <= n <= 122 then [(n - 32) as char]
  else if n == 223 then "SS" else if n == 305 then "I" else if n == 329 then "\U{02BC}N"
  else if n == 383 then "S" else if n == 496 then "J\U{030C}" else if n == 7830 then "H\U{0331}"
  else if n == 7831 then "T\U{0308}" else if n == 7832 then "W\U{030A}" else if n == 7833 then "Y\U{030A}"
  else if n == 7834 then "A\U{02BE}" else if n == 64256 then "FF" else if n == 64257 then "FI"
  else if n == 64258 then "FL" else if n == 64259 then "FFI" else if n == 64260 then "FFL"
  else if n == 64261 || n == 64262 then "ST"
  else [c]
}

function UpFrom(s: string, i: nat, acc: string): string
  requires i <= |s|
  decreases |s| - i
{
  if i == |s| then acc else UpFrom(s, i + 1, acc + UpChar(s[i]))
}

function Digit(c: char): nat
{
  var n := c as int;
  if 48 <= n <= 57 then n - 48 else if 97 <= n <= 102 then n - 87 else if 65 <= n <= 70 then n - 55 else 99
}

function DigitsEnd(s: string, i: nat, base: nat): nat
  requires i <= |s|
  ensures i <= DigitsEnd(s, i, base) <= |s|
  decreases |s| - i
{
  if i < |s| && Digit(s[i]) < base then DigitsEnd(s, i + 1, base) else i
}

function DigitsVal(s: string, i: nat, j: nat, base: nat, acc: nat): nat
  requires i <= j <= |s|
  decreases j - i
{
  if i == j then acc else DigitsVal(s, i + 1, j, base, acc * base + Digit(s[i]))
}

function ExpVal(s: string, i: nat, j: nat, acc: nat): nat
  requires i <= j <= |s|
  decreases j - i
{
  if i == j then acc else ExpVal(s, i + 1, j, if acc > 100000000 then acc else acc * 10 + Digit(s[i]))
}

function Pow(b: nat, e: nat, acc: nat): nat
  requires b > 0 && acc > 0
  ensures Pow(b, e, acc) > 0
  decreases e
{
  if e == 0 then acc else Pow(b, e - 1, acc * b)
}

const Huge: real := Pow(2, 1024, 1) as real

// nearest double (ties to even) of num/den, num > 0
function ScaleDown(num: nat, den: nat, k: int, fuel: nat): (nat, nat, int)
  requires den > 0
  ensures ScaleDown(num, den, k, fuel).1 > 0
  decreases fuel
{
  if fuel > 0 && num >= den * 9007199254740992 then ScaleDown(num, den * 2, k + 1, fuel - 1) else (num, den, k)
}

function ScaleUp(num: nat, den: nat, k: int, fuel: nat): (nat, nat, int)
  requires den > 0
  ensures ScaleUp(num, den, k, fuel).1 > 0
  decreases fuel
{
  if fuel > 0 && k > -1074 && num < den * 4503599627370496 then ScaleUp(num * 2, den, k - 1, fuel - 1) else (num, den, k)
}

function Nearest(num: nat, den: nat): NumT
  requires den > 0
{
  if num >= den * Pow(2, 1100, 1) then PInf
  else
    var d := ScaleDown(num, den, 0, 1200);
    var u := ScaleUp(d.0, d.1, d.2, 1200);
    var q := u.0 / u.1;
    var r := u.0 - q * u.1;
    var m := if 2 * r > u.1 || (2 * r == u.1 && q % 2 == 1) then q + 1 else q;
    var v := if u.2 >= 0 then (m * Pow(2, u.2, 1)) as real else m as real / Pow(2, -u.2, 1) as real;
    if v >= Huge then PInf else Fin(v)
}

function Negate(n: NumT): NumT
{
  match n
  case Fin(x) => Fin(-x)
  case PInf => NInf
  case NInf => PInf
  case NaN => NaN
  case NegZ => Fin(0.0)
}

function ParseDecimal(t: string, a: nat): NumT
  requires a <= |t|
{
  if t[a..] == "Infinity" then PInf
  else
    var j := DigitsEnd(t, a, 10);
    var dot := j < |t| && t[j] == '.';
    var fs: nat := if dot then j + 1 else j;
    var k := if dot then DigitsEnd(t, fs, 10) else j;
    var count := (j - a) + (k - fs);
    var hasE := k < |t| && (t[k] == 'e' || t[k] == 'E');
    var sg: nat := if hasE && k + 1 < |t| && (t[k + 1] == '+' || t[k + 1] == '-') then k + 2 else if hasE then k + 1 else k;
    var end := if hasE then DigitsEnd(t, sg, 10) else k;
    if count == 0 || end != |t| || (hasE && end == sg) then NaN
    else
      var mant := DigitsVal(t, fs, k, 10, DigitsVal(t, a, j, 10, 0));
      var ev: int := if !hasE then 0 else if t[k + 1] == '-' then -(ExpVal(t, sg, end, 0) as int) else ExpVal(t, sg, end, 0);
      var e10 := ev - (k - fs);
      if mant == 0 then Fin(0.0)
      else if e10 > 400 then PInf
      else if e10 + count < -400 then Fin(0.0)
      else if e10 >= 0 then Nearest(mant * Pow(10, e10, 1), 1)
      else Nearest(mant, Pow(10, -e10, 1))
}

function ParseNum(s: string): NumT
{
  var t := Trim(s);
  if |t| == 0 then Fin(0.0)
  else if |t| >= 2 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X' || t[1] == 'o' || t[1] == 'O' || t[1] == 'b' || t[1] == 'B') then
    var base: nat := if t[1] == 'x' || t[1] == 'X' then 16 else if t[1] == 'o' || t[1] == 'O' then 8 else 2;
    if |t| == 2 || DigitsEnd(t, 2, base) != |t| then NaN
    else
      var v := DigitsVal(t, 2, |t|, base, 0);
      if v == 0 then Fin(0.0) else Nearest(v, 1)
  else if t[0] == '-' then Negate(ParseDecimal(t, 1))
  else if t[0] == '+' then ParseDecimal(t, 1)
  else ParseDecimal(t, 0)
}

// Number(v). Arrays go through join(","): two or more elements always give NaN.
function ToNumber(v: JV): NumT
  decreases v
{
  match v
  case JUndef => NaN
  case JNull => Fin(0.0)
  case JBool(b) => Fin(if b then 1.0 else 0.0)
  case JNum(n) => n
  case JStr(s) => ParseNum(s)
  case JArr(a) =>
    if |a| == 0 then Fin(0.0)
    else if |a| > 1 then NaN
    else if a[0].JUndef? || a[0].JNull? then Fin(0.0)
    else if a[0].JBool? then NaN
    else ToNumber(a[0])
  case JObj(k, w) => NaN
  case JOther => NaN
}

// Number(v) || d
opaque function NumOr(v: JV, d: real): real
{
  match ToNumber(v)
  case Fin(x) => if x == 0.0 then d else x
  case PInf => Huge
  case NInf => -Huge
  case NaN => d
  case NegZ => d
}

opaque predicate Truthy(v: JV)
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(n) => !(n.NaN? || n.NegZ? || (n.Fin? && n.x == 0.0))
  case JStr(s) => |s| > 0
  case JArr(a) => true
  case JObj(k, w) => true
  case JOther => true
}

function Find(keys: seq<string>, vals: seq<JV>, k: string, i: nat): JV
  decreases |keys| - i
{
  if i >= |keys| || i >= |vals| then JUndef else if keys[i] == k then vals[i] else Find(keys, vals, k, i + 1)
}

opaque function Get(v: JV, k: string): JV
{
  if v.JObj? then Find(v.keys, v.vals, k, 0) else JUndef
}

// String(v).trim() === ''
predicate StrBlank(v: JV)
  decreases v
{
  match v
  case JStr(s) => |Trim(s)| == 0
  case JArr(a) => |a| == 0 || (|a| == 1 && (a[0].JUndef? || a[0].JNull? || StrBlank(a[0])))
  case _ => false
}

// !tx[f] || String(tx[f]).trim() === ''
opaque predicate FieldMissing(v: JV)
{
  !Truthy(v) || StrBlank(v)
}

// trimmed upper case of a party name; a truthy non-string name makes the kernel throw
opaque function NameText(v: JV): string
{
  if v.JStr? then Trim(UpFrom(v.s, 0, "")) else ""
}

// String(v) / Number(v) throw: an own "toString" key shadows the method
opaque predicate Throws(v: JV)
  decreases v
{
  match v
  case JObj(k, w) => "toString" in k
  case JArr(a) => exists i :: 0 <= i < |a| && Throws(a[i])
  case _ => false
}

opaque predicate Uncovered(v: JV)
  decreases v
{
  match v
  case JOther => true
  case JArr(a) => exists i :: 0 <= i < |a| && Uncovered(a[i])
  case JObj(k, w) => exists i :: 0 <= i < |w| && Uncovered(w[i])
  case _ => false
}

// ---------- the kernel ----------

datatype Tx = Tx(
  txref: JV,
  amount: real,
  oname: seq<char>,
  bname: seq<char>,
  omiss: bool,
  bmiss: bool,
  ovmiss: bool,
  bvmiss: bool,
  memopresent: bool,
  edd: bool
)

datatype Res = Res(
  txref: JV,
  amount: real,
  verdict: seq<char>,
  ofac: bool,
  trstat: seq<char>,
  sardet: seq<char>,
  flags: seq<seq<char>>
)

datatype Out = Out(
  bad: bool,
  batchverdict: seq<char>,
  total: int,
  escalates: int,
  flagn: int,
  passes: int,
  trused: real,
  sarused: real,
  results: seq<Res>
)

function Items(pp: JV): seq<JV>
{
  var t := Get(pp, "transfers");
  if t.JArr? then t.items else []
}

function RefOf(tx: JV): JV
{
  var v := Get(tx, "tx_ref");
  if v.JUndef? then JNull else v
}

function MkTx(tx: JV): Tx
{
  Tx(RefOf(tx), NumOr(Get(tx, "amount_usd"), 0.0),
     NameText(Get(tx, "originator_name")), NameText(Get(tx, "beneficiary_name")),
     FieldMissing(Get(tx, "originator_name")), FieldMissing(Get(tx, "beneficiary_name")),
     FieldMissing(Get(tx, "originator_vasp")), FieldMissing(Get(tx, "beneficiary_vasp")),
     Truthy(Get(tx, "memo")), Get(tx, "mode") == JStr("edd"))
}

function Txs(pp: JV): seq<Tx>
{
  var a := Items(pp);
  seq(|a|, i requires 0 <= i < |a| => MkTx(a[i]))
}

predicate BadName(v: JV)
{
  Truthy(v) && !v.JStr?
}

predicate TxThrows(tx: JV, trT: real)
{
  tx.JUndef? || tx.JNull? || Throws(Get(tx, "amount_usd")) ||
  BadName(Get(tx, "originator_name")) || BadName(Get(tx, "beneficiary_name")) ||
  (NumOr(Get(tx, "amount_usd"), 0.0) >= trT && (Throws(Get(tx, "originator_vasp")) || Throws(Get(tx, "beneficiary_vasp"))))
}

predicate Rejects(pp: JV, trT: real)
{
  Uncovered(pp) || pp.JUndef? || pp.JNull? || Throws(Get(pp, "tr_threshold")) || Throws(Get(pp, "sar_threshold")) ||
  (var a := Items(pp); exists i :: 0 <= i < |a| && TxThrows(a[i], trT))
}

predicate hasSub(hay: seq<char>, needle: seq<char>)
  decreases |hay|
{
  if |needle| == 0 then true
  else if |hay| < |needle| then false
  else if hay[..|needle|] == needle then true
  else hasSub(hay[1..], needle)
}

predicate ofacHit(tx: Tx)
{
  hasSub(tx.oname, "SANCTIONED ENTITY") || hasSub(tx.oname, "OFAC_TEST_SDN") ||
  hasSub(tx.oname, "BLOCKED_PARTY") || hasSub(tx.bname, "SANCTIONED ENTITY") ||
  hasSub(tx.bname, "OFAC_TEST_SDN") || hasSub(tx.bname, "BLOCKED_PARTY")
}

predicate blankish(s: seq<char>)
{
  s == "" || s == "UNKNOWN" || s == "N/A"
}

predicate trMissing(tx: Tx)
{
  tx.omiss || tx.ovmiss || tx.bmiss || tx.bvmiss
}

predicate structF(tx: Tx)
{
  tx.amount >= 9000.0 && tx.amount < 10000.0
}

predicate unusualF(tx: Tx)
{
  !tx.memopresent && tx.amount >= 5000.0
}

predicate missingIdF(tx: Tx)
{
  blankish(tx.oname) || blankish(tx.bname)
}

predicate eddNoMemoF(tx: Tx)
{
  tx.edd && !tx.memopresent
}

function flagCount(tx: Tx, trT: real): int
{
  (if tx.amount >= trT && trMissing(tx) then 1 else 0) +
  (if structF(tx) then 1 else 0) +
  (if unusualF(tx) then 1 else 0) +
  (if missingIdF(tx) then 1 else 0) +
  (if eddNoMemoF(tx) then 1 else 0)
}

function trStatus(tx: Tx, trT: real): seq<char>
{
  if tx.amount < trT then "NOT_REQUIRED"
  else if trMissing(tx) then "INCOMPLETE"
  else "COMPLETE"
}

function sarDet(tx: Tx, sarT: real): seq<char>
{
  if ofacHit(tx) then "SAR_REQUIRED"
  else if tx.amount >= sarT && (structF(tx) || missingIdF(tx)) then "SAR_RECOMMENDED"
  else "NOT_REQUIRED"
}

function txClass(tx: Tx, trT: real): int
{
  if ofacHit(tx) then 2
  else if flagCount(tx, trT) > 0 then 1
  else 0
}

function classVerdict(c: int): seq<char>
{
  if c == 2 then "ESCALATE" else if c == 1 then "FLAG" else "PASS"
}

function batchClass(e: int, f: int): int
{
  if e > 0 then 2 else if f > 0 then 1 else 0
}

function countClass(txs: seq<Tx>, trT: real, i: int, c: int): int
  decreases |txs| - i
{
  if i < 0 || i >= |txs| then 0
  else (if txClass(txs[i], trT) == c then 1 else 0) + countClass(txs, trT, i + 1, c)
}

function FlagList(tx: Tx, trT: real): seq<seq<char>>
{
  (if tx.amount >= trT && trMissing(tx) then ["TRAVEL_RULE_INCOMPLETE"] else []) +
  (if structF(tx) then ["STRUCTURING_INDICATOR"] else []) +
  (if unusualF(tx) then ["UNUSUAL_TRANSACTION"] else []) +
  (if missingIdF(tx) then ["MISSING_IDENTITY"] else []) +
  (if eddNoMemoF(tx) then ["EDD_NO_MEMO"] else [])
}

function Screen(tx: Tx, trT: real, sarT: real): Res
{
  Res(tx.txref, tx.amount, classVerdict(txClass(tx, trT)), ofacHit(tx), trStatus(tx, trT), sarDet(tx, sarT), FlagList(tx, trT))
}

lemma ClassRange(tx: Tx, trT: real)
  ensures txClass(tx, trT) == 0 || txClass(tx, trT) == 1 || txClass(tx, trT) == 2
{
  if ofacHit(tx) {
  } else if flagCount(tx, trT) > 0 {
  } else {
  }
}

lemma FlagCountNonneg(tx: Tx, trT: real)
  ensures flagCount(tx, trT) >= 0
{
  assert (if tx.amount >= trT && trMissing(tx) then 1 else 0) >= 0;
  assert (if structF(tx) then 1 else 0) >= 0;
  assert (if unusualF(tx) then 1 else 0) >= 0;
  assert (if missingIdF(tx) then 1 else 0) >= 0;
  assert (if eddNoMemoF(tx) then 1 else 0) >= 0;
}

lemma CountNonneg(txs: seq<Tx>, trT: real, i: int, c: int)
  requires 0 <= i <= |txs|
  ensures 0 <= countClass(txs, trT, i, c)
  decreases |txs| - i
{
  if i < |txs| {
    CountNonneg(txs, trT, i + 1, c);
    assert (if txClass(txs[i], trT) == c then 1 else 0) >= 0;
  }
}

lemma CountUpper(txs: seq<Tx>, trT: real, i: int, c: int)
  requires 0 <= i <= |txs|
  ensures countClass(txs, trT, i, c) <= |txs| - i
  decreases |txs| - i
{
  if i < |txs| {
    CountUpper(txs, trT, i + 1, c);
    assert (if txClass(txs[i], trT) == c then 1 else 0) <= 1;
  }
}

lemma CountSum(txs: seq<Tx>, trT: real, i: int)
  requires 0 <= i <= |txs|
  ensures countClass(txs, trT, i, 0) + countClass(txs, trT, i, 1) + countClass(txs, trT, i, 2) == |txs| - i
  decreases |txs| - i
{
  if i < |txs| {
    CountSum(txs, trT, i + 1);
    ClassRange(txs[i], trT);
    if txClass(txs[i], trT) == 0 {
    } else if txClass(txs[i], trT) == 1 {
    } else {
    }
  }
}

lemma BatchVerdictEsc(e: int, f: int)
  requires classVerdict(batchClass(e, f)) == "ESCALATE"
  ensures e > 0
{
}

lemma BatchVerdictPass(e: int, f: int)
  requires e >= 0
  requires f >= 0
  requires classVerdict(batchClass(e, f)) == "PASS"
  ensures e == 0 && f == 0
{
  if e > 0 {
  } else if f > 0 {
  } else {
  }
}

method TwinCompute(pp: JV) returns (o: Out)
  // SPEC S1
  ensures o.total == |Txs(pp)|
  // SPEC S2
  ensures o.escalates + o.flagn + o.passes == o.total
  // SPEC S3
  ensures o.escalates >= 0 && o.flagn >= 0 && o.passes >= 0
  // SPEC S4
  ensures o.escalates <= o.total && o.flagn <= o.total && o.passes <= o.total
  // SPEC S5
  ensures o.escalates == countClass(Txs(pp), NumOr(Get(pp, "tr_threshold"), 3000.0), 0, 2)
  // SPEC S6
  ensures o.flagn == countClass(Txs(pp), NumOr(Get(pp, "tr_threshold"), 3000.0), 0, 1)
  // SPEC S7
  ensures o.passes == countClass(Txs(pp), NumOr(Get(pp, "tr_threshold"), 3000.0), 0, 0)
  // SPEC S8
  ensures o.batchverdict == classVerdict(batchClass(o.escalates, o.flagn))
  // SPEC S9
  ensures o.trused == NumOr(Get(pp, "tr_threshold"), 3000.0) && o.sarused == NumOr(Get(pp, "sar_threshold"), 5000.0)
  // SPEC S10
  ensures o.batchverdict == "ESCALATE" ==> o.escalates > 0
  // SPEC S11
  ensures o.batchverdict == "PASS" ==> o.escalates == 0 && o.flagn == 0
  // SPEC N1 rejected / uncovered input
  ensures o.bad == Rejects(pp, o.trused)
  // SPEC N2
  ensures |o.results| == o.total
  // SPEC N3
  ensures forall i {:trigger o.results[i]} :: 0 <= i < |o.results| ==> o.results[i].txref == RefOf(Items(pp)[i])
  // SPEC N4
  ensures forall i {:trigger o.results[i]} :: 0 <= i < |o.results| ==> o.results[i].amount == NumOr(Get(Items(pp)[i], "amount_usd"), 0.0)
  // SPEC N5
  ensures forall i {:trigger o.results[i]} :: 0 <= i < |o.results| ==> o.results[i].ofac == ofacHit(MkTx(Items(pp)[i]))
  // SPEC N6
  ensures forall i {:trigger o.results[i]} :: 0 <= i < |o.results| ==> o.results[i].trstat == (if o.results[i].amount < o.trused then "NOT_REQUIRED" else if FieldMissing(Get(Items(pp)[i], "originator_name")) || FieldMissing(Get(Items(pp)[i], "originator_vasp")) || FieldMissing(Get(Items(pp)[i], "beneficiary_name")) || FieldMissing(Get(Items(pp)[i], "beneficiary_vasp")) then "INCOMPLETE" else "COMPLETE")
  // SPEC N7
  ensures forall i {:trigger o.results[i]} :: 0 <= i < |o.results| ==> o.results[i].flags == (if o.results[i].trstat == "INCOMPLETE" then ["TRAVEL_RULE_INCOMPLETE"] else []) + (if 9000.0 <= o.results[i].amount < 10000.0 then ["STRUCTURING_INDICATOR"] else []) + (if !Truthy(Get(Items(pp)[i], "memo")) && o.results[i].amount >= 5000.0 then ["UNUSUAL_TRANSACTION"] else []) + (if blankish(NameText(Get(Items(pp)[i], "originator_name"))) || blankish(NameText(Get(Items(pp)[i], "beneficiary_name"))) then ["MISSING_IDENTITY"] else []) + (if Get(Items(pp)[i], "mode") == JStr("edd") && !Truthy(Get(Items(pp)[i], "memo")) then ["EDD_NO_MEMO"] else [])
  // SPEC N8
  ensures forall i {:trigger o.results[i]} :: 0 <= i < |o.results| ==> o.results[i].sardet == (if o.results[i].ofac then "SAR_REQUIRED" else if o.results[i].amount >= o.sarused && ("STRUCTURING_INDICATOR" in o.results[i].flags || "MISSING_IDENTITY" in o.results[i].flags) then "SAR_RECOMMENDED" else "NOT_REQUIRED")
  // SPEC N9
  ensures forall i {:trigger o.results[i]} :: 0 <= i < |o.results| ==> o.results[i].verdict == (if o.results[i].ofac then "ESCALATE" else if |o.results[i].flags| > 0 then "FLAG" else "PASS")
{
  var txs := Txs(pp);
  var trT := NumOr(Get(pp, "tr_threshold"), 3000.0);
  var sarT := NumOr(Get(pp, "sar_threshold"), 5000.0);
  var e: int := countClass(txs, trT, 0, 2);
  var f: int := countClass(txs, trT, 0, 1);
  var p: int := countClass(txs, trT, 0, 0);
  var results := seq(|txs|, i requires 0 <= i < |txs| => Screen(txs[i], trT, sarT));
  o := Out(Rejects(pp, trT), classVerdict(batchClass(e, f)), |txs|, e, f, p, trT, sarT, results);
  CountSum(txs, trT, 0);
  CountNonneg(txs, trT, 0, 2);
  CountNonneg(txs, trT, 0, 1);
  CountNonneg(txs, trT, 0, 0);
  CountUpper(txs, trT, 0, 2);
  CountUpper(txs, trT, 0, 1);
  CountUpper(txs, trT, 0, 0);
  if o.batchverdict == "ESCALATE" {
    BatchVerdictEsc(e, f);
  }
  if o.batchverdict == "PASS" {
    BatchVerdictPass(e, f);
  }
}

method TwinComputeFull(pp: JV) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: JV)
{
  var o := TwinCompute(pp);
  assert o.total == |Txs(pp)|;
  assert o.escalates + o.flagn + o.passes == o.total;
  assert o.escalates >= 0 && o.flagn >= 0 && o.passes >= 0;
  assert o.escalates <= o.total && o.flagn <= o.total && o.passes <= o.total;
  assert o.escalates == countClass(Txs(pp), NumOr(Get(pp, "tr_threshold"), 3000.0), 0, 2);
  assert o.flagn == countClass(Txs(pp), NumOr(Get(pp, "tr_threshold"), 3000.0), 0, 1);
  assert o.passes == countClass(Txs(pp), NumOr(Get(pp, "tr_threshold"), 3000.0), 0, 0);
  assert o.batchverdict == classVerdict(batchClass(o.escalates, o.flagn));
  assert o.trused == NumOr(Get(pp, "tr_threshold"), 3000.0) && o.sarused == NumOr(Get(pp, "sar_threshold"), 5000.0);
  assert o.batchverdict == "ESCALATE" ==> o.escalates > 0;
  assert o.batchverdict == "PASS" ==> o.escalates == 0 && o.flagn == 0;
  assert o.bad == Rejects(pp, o.trused);
  assert |o.results| == o.total;
  assert forall i {:trigger o.results[i]} :: 0 <= i < |o.results| ==> o.results[i].txref == RefOf(Items(pp)[i]);
  assert forall i {:trigger o.results[i]} :: 0 <= i < |o.results| ==> o.results[i].amount == NumOr(Get(Items(pp)[i], "amount_usd"), 0.0);
  assert forall i {:trigger o.results[i]} :: 0 <= i < |o.results| ==> o.results[i].ofac == ofacHit(MkTx(Items(pp)[i]));
  assert forall i {:trigger o.results[i]} :: 0 <= i < |o.results| ==> o.results[i].trstat == (if o.results[i].amount < o.trused then "NOT_REQUIRED" else if FieldMissing(Get(Items(pp)[i], "originator_name")) || FieldMissing(Get(Items(pp)[i], "originator_vasp")) || FieldMissing(Get(Items(pp)[i], "beneficiary_name")) || FieldMissing(Get(Items(pp)[i], "beneficiary_vasp")) then "INCOMPLETE" else "COMPLETE");
  assert forall i {:trigger o.results[i]} :: 0 <= i < |o.results| ==> o.results[i].flags == (if o.results[i].trstat == "INCOMPLETE" then ["TRAVEL_RULE_INCOMPLETE"] else []) + (if 9000.0 <= o.results[i].amount < 10000.0 then ["STRUCTURING_INDICATOR"] else []) + (if !Truthy(Get(Items(pp)[i], "memo")) && o.results[i].amount >= 5000.0 then ["UNUSUAL_TRANSACTION"] else []) + (if blankish(NameText(Get(Items(pp)[i], "originator_name"))) || blankish(NameText(Get(Items(pp)[i], "beneficiary_name"))) then ["MISSING_IDENTITY"] else []) + (if Get(Items(pp)[i], "mode") == JStr("edd") && !Truthy(Get(Items(pp)[i], "memo")) then ["EDD_NO_MEMO"] else []);
  assert forall i {:trigger o.results[i]} :: 0 <= i < |o.results| ==> o.results[i].sardet == (if o.results[i].ofac then "SAR_REQUIRED" else if o.results[i].amount >= o.sarused && ("STRUCTURING_INDICATOR" in o.results[i].flags || "MISSING_IDENTITY" in o.results[i].flags) then "SAR_RECOMMENDED" else "NOT_REQUIRED");
  assert forall i {:trigger o.results[i]} :: 0 <= i < |o.results| ==> o.results[i].verdict == (if o.results[i].ofac then "ESCALATE" else if |o.results[i].flags| > 0 then "FLAG" else "PASS");
}
