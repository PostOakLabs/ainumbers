// Dafny model of compute() for art-236-build-ai-decision-log-record.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// JSON objects keep their key order (the driver passes each key once, as JavaScript holds it).
// Numbers are exact reals: each input number is the exact value of its double, and a number
// written as text has the exact value of its decimal digits.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype Opt = None | Some(v: J)
datatype OT = NT | T(t: seq<int>)
datatype OL = NoList | List(l: seq<seq<int>>)
datatype Num = Fin(r: real) | PInf | NInf | NaN | Throws

// The evidence bundle; an empty list is a key the kernel leaves out.
datatype Bundle = NoB | B(subject: seq<int>, vr: OT, rationale: Opt, ann: seq<J>, rev: seq<J>, app: seq<J>, ts: seq<J>)
datatype Consts = Consts(surface: seq<int>, single: seq<int>, batch: seq<int>, note: OT, pii: seq<int>, basis: seq<int>, table: seq<int>, original: seq<int>, omnibus: seq<int>, enote: seq<int>)
// missing is NoList for the EMPTY_INPUT record, which has no missing_art12_fields key.
datatype Out = Rejected
  | Rec(status: seq<int>, model_id: seq<int>, version: seq<int>, in_d: seq<int>, out_d: seq<int>, dlabel: seq<int>, conf: real, oflag: bool, oby: OT,
        subj: seq<int>, ctx: seq<int>, prev: seq<int>, chain: seq<int>, missing: OL, present: bool, score: int, retention: int, operator: seq<int>,
        bundle: Bundle, k: Consts)

const SURFACE: seq<int> := U("anchor.ainumbers.co/mcp")
const ANOTE: seq<int> := U("Use anchor_hash for individual records; anchor_batch for high-volume agent log streams (Merkle tree over N leaf hashes).")
const PII_FULL: seq<int> := U("subject_ref is a STRUCTURAL field for synthetic/opaque case IDs only. MUST NOT contain real personal identifiers (names, SSN, NPI, or similar). Zero PII by construction.")
const PII_EMPTY: seq<int> := U("subject_ref is a STRUCTURAL field for synthetic/opaque case IDs only. No real personal identifiers.")
const BASIS_FULL: seq<int> := U("EU AI Act (Reg. 2024/1689) Art 12(2), Art 26(6), Annex III 5(b) creditworthiness / 5(c) life-health insurance pricing")
const BASIS_EMPTY: seq<int> := U("EU AI Act (Reg. 2024/1689) Art 12(2), Annex III 5(b)/(5)(c)")
const ENOTE: seq<int> := U("Digital Omnibus amendments (European Parliament final approval, 16 June 2026) confirm Annex III high-risk obligations move to 2 December 2027.")
const KFULL: Consts := Consts(SURFACE, U("anchor_hash"), U("anchor_batch"), T(ANOTE), PII_FULL, BASIS_FULL, U("EU-AIA-ART12-2024-1689-R1"), U("2026-08-02"), U("2027-12-02"), ENOTE)
const KEMPTY: Consts := Consts(SURFACE, U("anchor_hash"), U("anchor_batch"), NT, PII_EMPTY, BASIS_EMPTY, U("EU-AIA-ART12-2024-1689-R1"), U("2026-08-02"), U("2027-12-02"), ENOTE)
// The double nearest to 2^1024 - 2^970 and above is Infinity (round half to even).
const OVF: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0

// ---- JSON access ----
function Find(kv: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |kv| {
  if |kv| == 0 then None else if kv[0].0 == key then Some(kv[0].1) else Find(kv[1..], key)
}
// A property read; anything but an object (including pp || {} for a falsy pp) has none of these keys.
function Get(x: Opt, key: seq<int>): Opt { if x.Some? && x.v.JObj? then Find(x.v.o, key) else None }
predicate JTruthy(j: J) {
  match j
  case JNull => false
  case JBool(b) => b
  case JNum(r) => r != 0.0
  case JStr(s) => |s| > 0
  case _ => true
}
predicate Truthy(v: Opt) { v.Some? && JTruthy(v.v) }
function Or(v: Opt, d: seq<int>): Opt { if Truthy(v) then v else Some(JStr(d)) }

// ---- Text ----
predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function SafeStr(v: Opt): seq<int> { if v.Some? && v.v.JStr? then TrimR(TrimL(v.v.s)) else [] }
function Bounded(v: Opt, max: nat): seq<int> { var t := SafeStr(v); if |t| <= max then t else t[..max] + U("[TRUNCATED]") }

// ---- Number(value) ----
function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }
lemma Pow10Pos(n: nat)
  ensures Pow10(n) >= 1
{
}
predicate IsDigit(c: int) { '0' as int <= c <= '9' as int }
function DigitVal(c: int): nat requires IsDigit(c) { (c - '0' as int) as nat }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function DigitsVal(s: seq<int>): nat requires AllDigits(s) decreases |s| { if |s| == 0 then 0 else DigitsVal(s[..|s| - 1]) * 10 + DigitVal(s[|s| - 1]) }
function HexVal(c: int): int {
  if '0' as int <= c <= '9' as int then c - '0' as int
  else if 'a' as int <= c <= 'f' as int then c - 'a' as int + 10
  else if 'A' as int <= c <= 'F' as int then c - 'A' as int + 10
  else -1
}
function RadixVal(s: seq<int>, base: int): int requires 2 <= base decreases |s| {
  if |s| == 0 then 0
  else var d := HexVal(s[|s| - 1]); var rest := RadixVal(s[..|s| - 1], base);
    if d < 0 || d >= base || rest < 0 then -1 else rest * base + d
}
function IndexOf(s: seq<int>, c: int): int decreases |s| {
  if |s| == 0 then -1 else if s[0] == c then 0 else var k := IndexOf(s[1..], c); if k < 0 then -1 else k + 1
}
lemma IndexOfBound(s: seq<int>, c: int)
  ensures -1 <= IndexOf(s, c) < |s|
  decreases |s|
{
  if |s| > 0 { IndexOfBound(s[1..], c); }
}
datatype Opt2 = None2 | Some2(x: real)
function Mantissa(m: seq<int>): Opt2 {
  IndexOfBound(m, '.' as int);
  var dot := IndexOf(m, '.' as int);
  if dot < 0 then (if |m| > 0 && AllDigits(m) then Some2(DigitsVal(m) as real) else None2)
  else
    var ip := m[..dot]; var fp := m[dot + 1..];
    if (|ip| + |fp|) > 0 && AllDigits(ip) && AllDigits(fp) then (Pow10Pos(|fp|); Some2(DigitsVal(ip) as real + (DigitsVal(fp) as real) / (Pow10(|fp|) as real))) else None2
}
function Unsigned(s: seq<int>): Num ensures !Unsigned(s).Throws? {
  if s == U("Infinity") then PInf
  else
    var e1 := IndexOf(s, 'e' as int); var e2 := IndexOf(s, 'E' as int);
    IndexOfBound(s, 'e' as int); IndexOfBound(s, 'E' as int);
    var e := if e1 >= 0 then e1 else e2;
    if e < 0 then (match Mantissa(s) case Some2(x) => Fin(x) case None2 => NaN)
    else
      var m := s[..e]; var ex := s[e + 1..];
      var neg := |ex| > 0 && ex[0] == '-' as int;
      var digs := if |ex| > 0 && (ex[0] == '-' as int || ex[0] == '+' as int) then ex[1..] else ex;
      if IndexOf(m, 'e' as int) >= 0 || IndexOf(m, 'E' as int) >= 0 || |digs| == 0 || !AllDigits(digs) then NaN
      else match Mantissa(m)
        case None2 => NaN
        case Some2(x) => var p := DigitsVal(digs); Pow10Pos(p); Fin(if neg then x / (Pow10(p) as real) else x * (Pow10(p) as real))
}
function Neg(n: Num): Num { match n case Fin(r) => Fin(-r) case PInf => NInf case NInf => PInf case other => other }
function StringToNumber(s0: seq<int>): Num ensures !StringToNumber(s0).Throws? {
  var s := TrimR(TrimL(s0));
  if |s| == 0 then Fin(0.0)
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'x' as int || s[1] == 'X' as int) then (var v := RadixVal(s[2..], 16); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'o' as int || s[1] == 'O' as int) then (var v := RadixVal(s[2..], 8); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'b' as int || s[1] == 'B' as int) then (var v := RadixVal(s[2..], 2); if v < 0 then NaN else Fin(v as real))
  else if s[0] == '-' as int then Neg(Unsigned(s[1..]))
  else if s[0] == '+' as int then Unsigned(s[1..])
  else Unsigned(s)
}
// Text too large for a double reads as an infinity.
function Ovf(n: Num): Num { if n.Fin? && n.r >= OVF then PInf else if n.Fin? && n.r <= -OVF then NInf else n }
// String(x) throws when an object (here or inside an array) has its own toString key,
// which is not callable, so ToPrimitive finds no method to call.
predicate StrThrows(x: J) decreases x {
  match x
  case JObj(kv) => exists i :: 0 <= i < |kv| && kv[i].0 == U("toString")
  case JArr(a) => exists i :: 0 <= i < |a| && StrThrows(a[i])
  case _ => false
}
// Number(String(x)) for the single element of an array (null becomes "").
function ArrElemToNumber(x: J): Num ensures !ArrElemToNumber(x).Throws? {
  match x
  case JNull => Fin(0.0)
  case JBool(_) => NaN
  case JNum(r) => Fin(r)
  case JStr(s) => Ovf(StringToNumber(s))
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}
function NumberOf(v: Opt): Num {
  if v.None? then NaN
  else if StrThrows(v.v) then Throws
  else match v.v
    case JNull => Fin(0.0)
    case JBool(b) => Fin(if b then 1.0 else 0.0)
    case JNum(r) => Fin(r)
    case JStr(s) => Ovf(StringToNumber(s))
    case JObj(_) => NaN
    case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}
function SafeNum(n: Num, def: real): real { if n.Fin? then n.r else def }
function Clamp01(x: real): real { if x < 0.0 then 0.0 else if x > 1.0 then 1.0 else x }
// Math.round: the integer nearest, halves up.
function RoundHalfUp(x: real): int { (x + 0.5).Floor }

// ---- Human accountability records ----
function Concat(xs: seq<J>, f: J -> seq<J>): seq<J> decreases |xs| { if |xs| == 0 then [] else f(xs[0]) + Concat(xs[1..], f) }
function Records(pp: Opt): seq<J> { var r := Get(pp, U("human_accountability_records")); if r.Some? && r.v.JArr? then r.v.a else [] }
function KeepSubj(sh: seq<int>): J -> seq<J> { (r: J) => if Get(Some(r), U("subject_hash")) == Some(JStr(sh)) then [r] else [] }
function IdOf(r: J): Opt { var i := Get(Some(r), U("identity")); if i.Some? && i.v.JObj? then Get(i, U("id")) else None }
function IdsOf(reviewer: bool): J -> seq<J> {
  (r: J) => if Get(Some(r), U("record_type")) == Some(JStr(U("approval"))) && (Get(Some(r), U("role")) == Some(JStr(U("reviewer")))) == reviewer && Truthy(IdOf(r)) then [IdOf(r).v] else []
}
function AnnOf(r: J): seq<J> {
  var rc := Get(Some(r), U("reason_code"));
  var a := if Truthy(rc) then rc else Get(Some(r), U("decision"));
  if Get(Some(r), U("record_type")) == Some(JStr(U("annotation"))) && Truthy(a) then [a.v] else []
}
function TsOf(r: J): seq<J> { var t := Get(Some(r), U("timestamp")); if Truthy(t) then [t.v] else [] }
function FirstOverride(xs: seq<J>): Opt decreases |xs| {
  if |xs| == 0 then None else if Get(Some(xs[0]), U("record_type")) == Some(JStr(U("override"))) then Some(xs[0]) else FirstOverride(xs[1..])
}
// [...new Set(xs)]: a text, number or boolean already kept is dropped; objects and arrays are all distinct.
predicate Prim(x: J) { x.JStr? || x.JNum? || x.JBool? || x.JNull? }
function Dedup(xs: seq<J>): seq<J> decreases |xs| {
  if |xs| == 0 then [] else var d := Dedup(xs[..|xs| - 1]); var x := xs[|xs| - 1]; if Prim(x) && x in d then d else d + [x]
}
function MakeBundle(sh: seq<int>, recs: seq<J>, dlabel: seq<int>): Bundle {
  var fs := Concat(recs, KeepSubj(sh));
  var ov := FirstOverride(fs);
  var rc := if ov.Some? then Get(ov, U("reason_code")) else None;
  B(sh, if |dlabel| > 0 then T(dlabel) else NT, if Truthy(rc) then rc else None, Concat(fs, AnnOf), Dedup(Concat(fs, IdsOf(true))), Dedup(Concat(fs, IdsOf(false))), Concat(fs, TsOf))
}

// The missing Art 12 fields, in the kernel's order.
function Missing6(b0: bool, b1: bool, b2: bool, b3: bool, b4: bool, b5: bool): seq<seq<int>> {
  (if b0 then [U("model_version")] else []) + (if b1 then [U("input_digest")] else []) + (if b2 then [U("output_digest")] else [])
  + (if b3 then [U("decision_label")] else []) + (if b4 then [U("subject_ref")] else []) + (if b5 then [U("override_flag")] else [])
}

// ---- compute() ----
opaque function Compute(pp: Opt): Out {
  var cn := NumberOf(Get(pp, U("confidence")));
  var rn := NumberOf(Get(pp, U("retention_months")));
  if cn.Throws? || rn.Throws? then Rejected
  else
    var model_id := Bounded(Or(Get(pp, U("model_id")), U("unknown-model")), 128);
    var prev := Bounded(Or(Get(pp, U("sha256_prev_record")), []), 128);
    var chain := if |prev| > 0 then U("chained") else U("first");
    if |model_id| == 0 || model_id == U("unknown-model") then
      Rec(U("EMPTY_INPUT"), U("unknown-model"), U("0.0.0"), [], [], [], 0.0, false, NT, [], [], [], chain, NoList, false, 0, 6, [], NoB, KEMPTY)
    else
      var in_d := Bounded(Or(Get(pp, U("input_digest")), []), 128);
      var out_d := Bounded(Or(Get(pp, U("output_digest")), []), 128);
      var dlabel := Bounded(Or(Get(pp, U("decision_label")), []), 128);
      var subj := Bounded(Or(Get(pp, U("subject_ref")), []), 128);
      var oflag := Get(pp, U("override_flag")) == Some(JBool(true)) || Get(pp, U("override_flag")) == Some(JStr(U("true"))) || Get(pp, U("override_flag")) == Some(JNum(1.0));
      var missing := Missing6(!Truthy(Get(pp, U("model_version"))), |in_d| == 0, |out_d| == 0, |dlabel| == 0, |subj| == 0, Get(pp, U("override_flag")).None?);
      var shv := Get(pp, U("subject_hash"));
      var sh := if shv.Some? && shv.v.JStr? then shv.v.s else [];
      var cc := Clamp01(SafeNum(cn, 0.0));
      var r := RoundHalfUp(SafeNum(rn, 6.0));
      Rec(if |missing| == 0 then U("COMPLETE") else U("INCOMPLETE"), model_id, Bounded(Or(Get(pp, U("model_version")), U("0.0.0")), 64), in_d, out_d, dlabel,
        (RoundHalfUp(cc * 1000.0) as real) / 1000.0, oflag, if oflag then T(Bounded(Or(Get(pp, U("override_by")), U("human-reviewer")), 128)) else NT,
        subj, Bounded(Or(Get(pp, U("system_context")), []), 256), prev, chain, List(missing), |missing| == 0,
        RoundHalfUp((6 - |missing|) as real / 6.0 * 100.0), if r < 6 then 6 else r, Bounded(Or(Get(pp, U("operator_id")), []), 128),
        if |sh| > 0 then MakeBundle(sh, Records(pp), dlabel) else NoB, KFULL)
}

// ---- Specification helpers (written apart from the model's functions) ----
predicate SWs(c: int) { c in {9, 10, 11, 12, 13, 32, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288, 65279} }
function SLead(s: seq<int>): nat ensures SLead(s) <= |s| decreases |s| { if |s| > 0 && SWs(s[0]) then 1 + SLead(s[1..]) else 0 }
function STrail(s: seq<int>): nat ensures STrail(s) <= |s| decreases |s| { if |s| > 0 && SWs(s[|s| - 1]) then 1 + STrail(s[..|s| - 1]) else 0 }
function STrim(s: seq<int>): seq<int> { var t := s[SLead(s)..]; t[..|t| - STrail(t)] }
predicate SFalsy(v: Opt) { v.None? || v.v in {JNull, JBool(false), JNum(0.0), JStr([])} }
// `value || default`, then a text is trimmed and anything else reads as empty.
function STxt(v: Opt, d: seq<int>): seq<int> { if SFalsy(v) then d else if v.v.JStr? then STrim(v.v.s) else [] }
function SCut(t: seq<int>, max: nat): seq<int> { if |t| > max then t[..max] + U("[TRUNCATED]") else t }
function SStr(v: Opt): seq<int> { match v case Some(JStr(s)) => s case _ => [] }
predicate SHasToString(j: J) decreases j {
  (j.JObj? && U("toString") in (set i | 0 <= i < |j.o| :: j.o[i].0)) || (j.JArr? && exists i :: 0 <= i < |j.a| && SHasToString(j.a[i]))
}
predicate SThrows(v: Opt) { v.Some? && SHasToString(v.v) }
function SFin(n: Num, d: real): real { match n case Fin(x) => x case _ => d }
function SClamp(x: real): real { if x <= 0.0 then 0.0 else if 1.0 <= x then 1.0 else x }
function SRank(name: seq<int>): int {
  if name == U("model_version") then 0 else if name == U("input_digest") then 1 else if name == U("output_digest") then 2
  else if name == U("decision_label") then 3 else if name == U("subject_ref") then 4 else if name == U("override_flag") then 5 else 6
}
function SRecs(pp: Opt): seq<J> { match Get(pp, U("human_accountability_records")) case Some(JArr(a)) => a case _ => [] }
function SField(r: J, k: string): Opt { match r case JObj(kv) => Find(kv, U(k)) case _ => None }
predicate SIs(r: J, k: string, t: string) { SField(r, k) == Some(JStr(U(t))) }
function SSubj(sh: seq<int>): J -> seq<J> { (r: J) => if SField(r, "subject_hash") == Some(JStr(sh)) then [r] else [] }
function SId(r: J): Opt { match SField(r, "identity") case Some(JObj(kv)) => Find(kv, U("id")) case _ => None }
function SApprovals(rev: bool): J -> seq<J> { (r: J) => if !SIs(r, "record_type", "approval") || SIs(r, "role", "reviewer") != rev || SFalsy(SId(r)) then [] else [SId(r).v] }
function SAnn(r: J): seq<J> {
  if !SIs(r, "record_type", "annotation") then [] else if !SFalsy(SField(r, "reason_code")) then [SField(r, "reason_code").v] else if SFalsy(SField(r, "decision")) then [] else [SField(r, "decision").v]
}
function STs(r: J): seq<J> { if SFalsy(SField(r, "timestamp")) then [] else [SField(r, "timestamp").v] }
function SOverride(xs: seq<J>): Opt decreases |xs| { if |xs| == 0 then None else if SIs(xs[0], "record_type", "override") then SField(xs[0], "reason_code") else SOverride(xs[1..]) }

// ---- Lemmas ----
lemma TrimEq(s: seq<int>)
  ensures TrimR(TrimL(s)) == STrim(s)
{
  assert forall c :: IsWs(c) <==> SWs(c);
  LeadEq(s); TrailEq(s[SLead(s)..]);
}
lemma LeadEq(s: seq<int>)
  ensures TrimL(s) == s[SLead(s)..]
  decreases |s|
{
  assert forall c :: IsWs(c) <==> SWs(c);
  if |s| > 0 && IsWs(s[0]) { LeadEq(s[1..]); assert s[1..][SLead(s[1..])..] == s[1 + SLead(s[1..])..]; }
}
lemma TrailEq(s: seq<int>)
  ensures TrimR(s) == s[..|s| - STrail(s)]
  decreases |s|
{
  assert forall c :: IsWs(c) <==> SWs(c);
  if |s| > 0 && IsWs(s[|s| - 1]) { TrailEq(s[..|s| - 1]); }
}
lemma TextEq(v: Opt, d: seq<int>, max: nat)
  requires forall c :: c in d ==> !SWs(c)
  ensures Bounded(Or(v, d), max) == SCut(STxt(v, d), max) && SafeStr(Or(v, d)) == STxt(v, d)
{
  if Truthy(v) { if v.v.JStr? { TrimEq(v.v.s); } } else { TrimEq(d); LeadEq(d); TrailEq(d); assert SLead(d) == 0; assert STrail(d) == 0 by { if |d| > 0 { assert !SWs(d[|d| - 1]); } } }
}
lemma ThrowsEq(j: J)
  ensures StrThrows(j) == SHasToString(j)
  decreases j
{
  match j
  case JObj(kv) => { if StrThrows(j) { var i :| 0 <= i < |kv| && kv[i].0 == U("toString"); assert kv[i].0 in (set i | 0 <= i < |j.o| :: j.o[i].0); } }
  case JArr(a) => { forall i | 0 <= i < |a| { ThrowsEq(a[i]); } }
  case _ => { }
}
lemma ConcatEq(xs: seq<J>, f: J -> seq<J>, g: J -> seq<J>)
  requires forall r :: f(r) == g(r)
  ensures Concat(xs, f) == Concat(xs, g)
  decreases |xs|
{
  if |xs| > 0 { ConcatEq(xs[1..], f, g); }
}
lemma OverrideEq(xs: seq<J>)
  ensures (var ov := FirstOverride(xs); if ov.Some? then Get(ov, U("reason_code")) else None) == SOverride(xs)
  decreases |xs|
{
  if |xs| > 0 { OverrideEq(xs[1..]); }
}
lemma NamesDistinct()
  ensures U("model_version") != U("input_digest") && U("model_version") != U("output_digest") && U("model_version") != U("decision_label") && U("model_version") != U("subject_ref") && U("model_version") != U("override_flag")
  ensures U("input_digest") != U("output_digest") && U("input_digest") != U("decision_label") && U("input_digest") != U("subject_ref") && U("input_digest") != U("override_flag")
  ensures U("output_digest") != U("decision_label") && U("output_digest") != U("subject_ref") && U("output_digest") != U("override_flag")
  ensures U("decision_label") != U("subject_ref") && U("decision_label") != U("override_flag") && U("subject_ref") != U("override_flag")
{
  assert U("model_version")[0] == 'm' as int && U("input_digest")[0] == 'i' as int && U("output_digest")[0] == 'o' as int && U("decision_label")[0] == 'd' as int;
  assert U("subject_ref")[0] == 's' as int && U("override_flag")[0] == 'o' as int && U("output_digest")[1] == 'u' as int && U("override_flag")[1] == 'v' as int;
}
lemma SubjEq(pp: Opt, sh: seq<int>)
  ensures Concat(Records(pp), KeepSubj(sh)) == Concat(SRecs(pp), SSubj(sh))
{
  ConcatEq(Records(pp), KeepSubj(sh), SSubj(sh));
}
lemma BundleRat(pp: Opt, sh: seq<int>, dlabel: seq<int>)
  requires |sh| > 0
  ensures var b := MakeBundle(sh, Records(pp), dlabel); var fs := Concat(SRecs(pp), SSubj(sh));
    b.rationale == (if SFalsy(SOverride(fs)) then None else SOverride(fs))
{
  SubjEq(pp, sh);
  OverrideEq(Concat(SRecs(pp), SSubj(sh)));
}
lemma BundleAnn(pp: Opt, sh: seq<int>, dlabel: seq<int>)
  requires |sh| > 0
  ensures var b := MakeBundle(sh, Records(pp), dlabel); var fs := Concat(SRecs(pp), SSubj(sh));
    b.ann == Concat(fs, SAnn)
{
  SubjEq(pp, sh);
  ConcatEq(Concat(SRecs(pp), SSubj(sh)), AnnOf, SAnn);
}
lemma IdsOne(r: J, rev: bool)
  ensures IdsOf(rev)(r) == SApprovals(rev)(r)
{
}
lemma DedupCong(xs: seq<J>, ys: seq<J>)
  requires xs == ys
  ensures Dedup(xs) == Dedup(ys)
{
}
lemma BundleRev(pp: Opt, sh: seq<int>, dlabel: seq<int>)
  requires |sh| > 0
  ensures var b := MakeBundle(sh, Records(pp), dlabel); var fs := Concat(SRecs(pp), SSubj(sh));
    b.rev == Dedup(Concat(fs, SApprovals(true)))
{
  SubjEq(pp, sh);
  var fs := Concat(SRecs(pp), SSubj(sh));
  forall r ensures IdsOf(true)(r) == SApprovals(true)(r) { IdsOne(r, true); }
  ConcatEq(fs, IdsOf(true), SApprovals(true));
  DedupCong(Concat(fs, IdsOf(true)), Concat(fs, SApprovals(true)));
}
lemma BundleApp(pp: Opt, sh: seq<int>, dlabel: seq<int>)
  requires |sh| > 0
  ensures var b := MakeBundle(sh, Records(pp), dlabel); var fs := Concat(SRecs(pp), SSubj(sh));
    b.app == Dedup(Concat(fs, SApprovals(false)))
{
  SubjEq(pp, sh);
  var fs := Concat(SRecs(pp), SSubj(sh));
  forall r ensures IdsOf(false)(r) == SApprovals(false)(r) { IdsOne(r, false); }
  ConcatEq(fs, IdsOf(false), SApprovals(false));
  DedupCong(Concat(fs, IdsOf(false)), Concat(fs, SApprovals(false)));
}
lemma BundleTs(pp: Opt, sh: seq<int>, dlabel: seq<int>)
  requires |sh| > 0
  ensures var b := MakeBundle(sh, Records(pp), dlabel); var fs := Concat(SRecs(pp), SSubj(sh));
    b.ts == Concat(fs, STs)
{
  SubjEq(pp, sh);
  ConcatEq(Concat(SRecs(pp), SSubj(sh)), TsOf, STs);
}
lemma BundleEq(pp: Opt, sh: seq<int>, dlabel: seq<int>)
  requires |sh| > 0
  ensures var b := MakeBundle(sh, Records(pp), dlabel); var fs := Concat(SRecs(pp), SSubj(sh));
    b.rationale == (if SFalsy(SOverride(fs)) then None else SOverride(fs)) && b.ann == Concat(fs, SAnn) && b.rev == Dedup(Concat(fs, SApprovals(true))) && b.app == Dedup(Concat(fs, SApprovals(false))) && b.ts == Concat(fs, STs)
{
  BundleRat(pp, sh, dlabel); BundleAnn(pp, sh, dlabel); BundleRev(pp, sh, dlabel); BundleApp(pp, sh, dlabel); BundleTs(pp, sh, dlabel);
}

lemma AllFacts(pp: Opt)
  ensures var o := Compute(pp);
    (o.Rejected? <==> SThrows(Get(pp, U("confidence"))) || SThrows(Get(pp, U("retention_months"))))
    && (o.Rec? ==> (o.missing.NoList? <==> STxt(Get(pp, U("model_id")), U("unknown-model")) in {[], U("unknown-model")}))
    && (o.Rec? ==> o.chain == (if STxt(Get(pp, U("sha256_prev_record")), []) == [] then U("first") else U("chained")))
    && (o.Rec? && o.missing.List? ==> (o.model_id == SCut(STxt(Get(pp, U("model_id")), U("unknown-model")), 128) && o.version == SCut(STxt(Get(pp, U("model_version")), U("0.0.0")), 64)
       && o.in_d == SCut(STxt(Get(pp, U("input_digest")), []), 128) && o.out_d == SCut(STxt(Get(pp, U("output_digest")), []), 128) && o.dlabel == SCut(STxt(Get(pp, U("decision_label")), []), 128)
       && o.subj == SCut(STxt(Get(pp, U("subject_ref")), []), 128) && o.ctx == SCut(STxt(Get(pp, U("system_context")), []), 256) && o.prev == SCut(STxt(Get(pp, U("sha256_prev_record")), []), 128)
       && o.operator == SCut(STxt(Get(pp, U("operator_id")), []), 128)
       && o.oby == (if o.oflag then T(SCut(STxt(Get(pp, U("override_by")), U("human-reviewer")), 128)) else NT)))
    && (o.Rec? && o.missing.List? && o.bundle.B? ==> (var fs := Concat(SRecs(pp), SSubj(o.bundle.subject));
       o.bundle.rationale == (if SFalsy(SOverride(fs)) then None else SOverride(fs)) && o.bundle.ann == Concat(fs, SAnn) && o.bundle.rev == Dedup(Concat(fs, SApprovals(true))) && o.bundle.app == Dedup(Concat(fs, SApprovals(false))) && o.bundle.ts == Concat(fs, STs)))
{
  reveal Compute();
  var cn := Get(pp, U("confidence")); var rn := Get(pp, U("retention_months"));
  if cn.Some? { ThrowsEq(cn.v); }
  if rn.Some? { ThrowsEq(rn.v); }
  var o := Compute(pp);
  NamesDistinct();
  TextEq(Get(pp, U("model_id")), U("unknown-model"), 128);
  TextEq(Get(pp, U("sha256_prev_record")), [], 128);
  if o.Rec? && o.missing.List? {
    TextEq(Get(pp, U("model_version")), U("0.0.0"), 64); TextEq(Get(pp, U("input_digest")), [], 128); TextEq(Get(pp, U("output_digest")), [], 128);
    TextEq(Get(pp, U("decision_label")), [], 128); TextEq(Get(pp, U("subject_ref")), [], 128); TextEq(Get(pp, U("system_context")), [], 256);
    TextEq(Get(pp, U("operator_id")), [], 128); TextEq(Get(pp, U("override_by")), U("human-reviewer"), 128);
    if o.bundle.B? { BundleEq(pp, o.bundle.subject, o.dlabel); }
  }
}

lemma Fact1(pp: Opt)
  ensures var o := Compute(pp); (o.Rec? && o.missing.NoList? ==> o.status == U("EMPTY_INPUT") && o.model_id == U("unknown-model") && o.version == U("0.0.0") && o.in_d == o.out_d == o.dlabel == o.subj == o.ctx == o.prev == o.operator == [] && o.conf == 0.0 && !o.oflag && !o.present && o.oby == NT && o.score == 0 && o.retention == 6 && o.bundle == NoB && o.k == KEMPTY)
{
  reveal Compute();
  NamesDistinct();
}
lemma Fact2(pp: Opt)
  ensures var o := Compute(pp); (o.Rec? && o.missing.List? ==> o.k == KFULL)
{
  reveal Compute();
  NamesDistinct();
}
lemma Fact3(pp: Opt)
  ensures var o := Compute(pp); (o.Rec? && o.missing.List? ==> (o.oflag <==> Get(pp, U("override_flag")) in {Some(JBool(true)), Some(JStr(U("true"))), Some(JNum(1.0))}))
{
  reveal Compute();
  NamesDistinct();
}
lemma Fact4(pp: Opt)
  ensures var o := Compute(pp); (o.Rec? && o.missing.List? ==> (U("model_version") in o.missing.l <==> SFalsy(Get(pp, U("model_version")))))
{
  reveal Compute();
  NamesDistinct();
}
lemma Fact5(pp: Opt)
  ensures var o := Compute(pp); (o.Rec? && o.missing.List? ==> (U("input_digest") in o.missing.l <==> o.in_d == []))
{
  reveal Compute();
  NamesDistinct();
}
lemma Fact6(pp: Opt)
  ensures var o := Compute(pp); (o.Rec? && o.missing.List? ==> (U("output_digest") in o.missing.l <==> o.out_d == []))
{
  reveal Compute();
  NamesDistinct();
}
lemma Fact7(pp: Opt)
  ensures var o := Compute(pp); (o.Rec? && o.missing.List? ==> (U("decision_label") in o.missing.l <==> o.dlabel == []))
{
  reveal Compute();
  NamesDistinct();
}
lemma Fact8(pp: Opt)
  ensures var o := Compute(pp); (o.Rec? && o.missing.List? ==> (U("subject_ref") in o.missing.l <==> o.subj == []))
{
  reveal Compute();
  NamesDistinct();
}
lemma Fact9(pp: Opt)
  ensures var o := Compute(pp); (o.Rec? && o.missing.List? ==> (U("override_flag") in o.missing.l <==> Get(pp, U("override_flag")).None?))
{
  reveal Compute();
  NamesDistinct();
}
predicate RankedBelow(l: seq<seq<int>>, hi: int) { (forall i, j :: 0 <= i < j < |l| ==> SRank(l[i]) < SRank(l[j])) && forall i :: 0 <= i < |l| ==> SRank(l[i]) < hi }
lemma Snoc(l: seq<seq<int>>, b: bool, x: seq<int>, hi: int)
  requires RankedBelow(l, SRank(x)) && SRank(x) < hi
  ensures RankedBelow(l + (if b then [x] else []), hi)
{
}
lemma SortedSix(b0: bool, b1: bool, b2: bool, b3: bool, b4: bool, b5: bool)
  ensures RankedBelow(Missing6(b0, b1, b2, b3, b4, b5), 6)
{
  NamesDistinct();
  assert SRank(U("model_version")) == 0 && SRank(U("input_digest")) == 1 && SRank(U("output_digest")) == 2 && SRank(U("decision_label")) == 3 && SRank(U("subject_ref")) == 4 && SRank(U("override_flag")) == 5;
  var l0: seq<seq<int>> := [];
  Snoc(l0, b0, U("model_version"), 1); var l1 := l0 + (if b0 then [U("model_version")] else []);
  Snoc(l1, b1, U("input_digest"), 2); var l2 := l1 + (if b1 then [U("input_digest")] else []);
  Snoc(l2, b2, U("output_digest"), 3); var l3 := l2 + (if b2 then [U("output_digest")] else []);
  Snoc(l3, b3, U("decision_label"), 4); var l4 := l3 + (if b3 then [U("decision_label")] else []);
  Snoc(l4, b4, U("subject_ref"), 5); var l5 := l4 + (if b4 then [U("subject_ref")] else []);
  Snoc(l5, b5, U("override_flag"), 6);
  assert l1 == (if b0 then [U("model_version")] else []);
}
lemma Fact10(pp: Opt)
  ensures var o := Compute(pp); (o.Rec? && o.missing.List? ==> RankedBelow(o.missing.l, 6))
{
  reveal Compute();
  var o := Compute(pp);
  if o.Rec? && o.missing.List? {
    var m := Missing6(!Truthy(Get(pp, U("model_version"))), |o.in_d| == 0, |o.out_d| == 0, |o.dlabel| == 0, |o.subj| == 0, Get(pp, U("override_flag")).None?);
    assert o.missing.l == m;
    SortedSix(!Truthy(Get(pp, U("model_version"))), |o.in_d| == 0, |o.out_d| == 0, |o.dlabel| == 0, |o.subj| == 0, Get(pp, U("override_flag")).None?);
    assert RankedBelow(m, 6);
  }
}
lemma Fact11(pp: Opt)
  ensures var o := Compute(pp); (o.Rec? && o.missing.List? ==> (o.present <==> o.missing.l == []) && o.status == (if o.present then U("COMPLETE") else U("INCOMPLETE")))
{
  reveal Compute();
  NamesDistinct();
}
lemma Fact12(pp: Opt)
  ensures var o := Compute(pp); (o.Rec? && o.missing.List? ==> -3 < 6 * o.score - 100 * (6 - |o.missing.l|) <= 3)
{
  reveal Compute();
  NamesDistinct();
}
lemma Fact13a(pp: Opt)
  ensures var o := Compute(pp); (o.Rec? && o.missing.List? ==> (o.conf * 1000.0).Floor as real == o.conf * 1000.0)
{
  reveal Compute();
}
lemma Fact13b(pp: Opt)
  ensures var o := Compute(pp); (o.Rec? && o.missing.List? ==> o.conf * 1000.0 - 0.5 <= SClamp(SFin(NumberOf(Get(pp, U("confidence"))), 0.0)) * 1000.0 < o.conf * 1000.0 + 0.5)
{
  reveal Compute();
}
lemma Fact14(pp: Opt)
  ensures var o := Compute(pp); (o.Rec? && o.missing.List? ==> (o.retention == 6 && SFin(NumberOf(Get(pp, U("retention_months"))), 6.0) < 6.5) || (o.retention > 6 && o.retention as real - 0.5 <= SFin(NumberOf(Get(pp, U("retention_months"))), 6.0) < o.retention as real + 0.5))
{
  reveal Compute();
  NamesDistinct();
}
lemma Fact15(pp: Opt)
  ensures var o := Compute(pp); (o.Rec? && o.missing.List? ==> (o.bundle.B? <==> SStr(Get(pp, U("subject_hash"))) != []) && (o.bundle.B? ==> o.bundle.subject == SStr(Get(pp, U("subject_hash"))) && o.bundle.vr == (if o.dlabel == [] then NT else T(o.dlabel))))
{
  reveal Compute();
  NamesDistinct();
}

// ---- Witness lemmas ----
lemma WTrim25()
  ensures TrimR(TrimL([50, 46, 53])) == [50, 46, 53]
{
  assert [50, 46, 53][..2] == [50, 46] && [50, 46][..1] == [50];
}
lemma WIndexOf25()
  ensures IndexOf([50, 46, 53], '.' as int) == 1 && IndexOf([50, 46, 53], 'e' as int) == -1 && IndexOf([50, 46, 53], 'E' as int) == -1
{
  assert [50, 46, 53][1..] == [46, 53];
  assert [46, 53][1..] == [53];
  assert [53][1..] == [];
}
lemma WMantissa25()
  ensures Mantissa([50, 46, 53]) == Some2(2.5)
{
  WIndexOf25();
  assert [50, 46, 53][..1] == [50] && [50, 46, 53][2..] == [53];
  assert DigitsVal([50]) == 2 by { assert [50][..0] == []; }
  assert DigitsVal([53]) == 5 by { assert [53][..0] == []; }
}
lemma WUnsigned25()
  ensures Unsigned([50, 46, 53]) == Fin(2.5)
{
  WIndexOf25(); WMantissa25();
  assert |U("Infinity")| == 8;
}
lemma WStringToNumber25()
  ensures StringToNumber([50, 46, 53]) == Fin(2.5)
{
  WTrim25(); WUnsigned25();
}
lemma WStrThrows25()
  ensures !StrThrows(JStr([50, 46, 53])) && !StrThrows(JArr([JStr([50, 46, 53])]))
{
  assert [JStr([50, 46, 53])][0] == JStr([50, 46, 53]);
}
lemma WOvf25()
  ensures Ovf(Fin(2.5)) == Fin(2.5)
{
}
lemma WArrElem25()
  ensures ArrElemToNumber(JStr([50, 46, 53])) == Fin(2.5)
{
  WStringToNumber25(); WOvf25();
}
lemma WitnessArrayText()
  ensures NumberOf(Some(JArr([JStr([50, 46, 53])]))) == Fin(2.5)
{
  WStrThrows25(); WArrElem25();
  assert [JStr([50, 46, 53])][0] == JStr([50, 46, 53]);
}
lemma WitnessHex()
  ensures NumberOf(Some(JStr([32, 48, 120, 49, 70, 10]))) == Fin(31.0)
{
  assert TrimR(TrimL([32, 48, 120, 49, 70, 10])) == [48, 120, 49, 70] by { assert TrimL([32, 48, 120, 49, 70, 10]) == [48, 120, 49, 70, 10]; assert [48, 120, 49, 70, 10][..4] == [48, 120, 49, 70]; }
  assert [48, 120, 49, 70][2..] == [49, 70];
  assert RadixVal([49, 70], 16) == 31 by { assert [49, 70][..1] == [49]; assert [49][..0] == []; }
}
lemma WitnessThrows()
  ensures NumberOf(Some(JArr([JNum(1.0), JObj([(U("toString"), JNum(1.0))])]))) == Throws
  ensures NumberOf(Some(JArr([JNum(1.0), JNum(2.0)]))) == NaN && NumberOf(Some(JObj([]))) == NaN && NumberOf(Some(JBool(true))) == Fin(1.0)
{
  assert JObj([(U("toString"), JNum(1.0))]).o[0].0 == U("toString");
  assert StrThrows(JArr([JNum(1.0), JObj([(U("toString"), JNum(1.0))])]).a[1]);
}
lemma WitnessRecord()
  ensures var o := Compute(Some(JObj([(U("model_id"), JStr([32, 109, 32])), (U("confidence"), JNum(0.0005)), (U("retention_months"), JNum(6.5)), (U("override_flag"), JNum(1.0))])));
    o.Rec? && o.model_id == [109] && o.conf == 0.001 && o.retention == 7 && o.oflag && o.oby == T(U("human-reviewer")) && o.missing == List([U("model_version"), U("input_digest"), U("output_digest"), U("decision_label"), U("subject_ref")]) && o.score == 17 && o.status == U("INCOMPLETE")
{
  reveal Compute();
  var kv := [(U("model_id"), JStr([32, 109, 32])), (U("confidence"), JNum(0.0005)), (U("retention_months"), JNum(6.5)), (U("override_flag"), JNum(1.0))];
  NamesDistinct();
  assert U("model_id")[0] == 'm' as int && U("confidence")[0] == 'c' as int && U("retention_months")[0] == 'r' as int && U("override_flag")[0] == 'o' as int;
  assert U("model_version")[6] == 'v' as int && U("model_id")[6] == 'i' as int && U("override_by")[9] == 'b' as int && U("override_flag")[9] == 'f' as int;
  assert U("input_digest")[0] == 'i' as int && U("output_digest")[1] == 'u' as int && U("decision_label")[0] == 'd' as int && U("subject_ref")[0] == 's' as int && U("subject_hash")[0] == 's' as int;
  assert U("sha256_prev_record")[0] == 's' as int && U("sha256_prev_record")[1] == 'h' as int && U("subject_hash")[1] == 'u' as int && U("system_context")[1] == 'y' as int && U("operator_id")[1] == 'p' as int;
  assert Find(kv, U("model_id")) == Some(JStr([32, 109, 32]));
  assert TrimR(TrimL([32, 109, 32])) == [109] by { assert TrimL([32, 109, 32]) == [109, 32]; assert [109, 32][..1] == [109]; }
  assert [109] != U("unknown-model");
}

lemma WitnessBundle()
  ensures var a := JObj([(U("record_type"), JStr(U("approval"))), (U("role"), JStr(U("reviewer"))), (U("identity"), JObj([(U("id"), JStr([65]))]))]);
    Dedup(Concat([a, a, JNum(1.0)], IdsOf(true))) == [JStr([65])] && Dedup([JStr([65]), JObj([]), JStr([65]), JObj([])]) == [JStr([65]), JObj([]), JObj([])]
{
  var a := JObj([(U("record_type"), JStr(U("approval"))), (U("role"), JStr(U("reviewer"))), (U("identity"), JObj([(U("id"), JStr([65]))]))]);
  assert U("record_type")[0] == 'r' as int && U("role")[0] == 'r' as int && U("record_type")[1] == 'e' as int && U("role")[1] == 'o' as int && U("identity")[0] == 'i' as int;
  assert U("approval") != U("annotation") by { assert U("approval")[1] == 'p' as int && U("annotation")[1] == 'n' as int; }
  assert IdOf(a) == Some(JStr([65]));
  assert IdsOf(true)(a) == [JStr([65])];
  assert IdsOf(true)(JNum(1.0)) == [];
  assert Concat([JNum(1.0)], IdsOf(true)) == [];
  assert Concat([a, JNum(1.0)], IdsOf(true)) == [JStr([65])];
  assert Concat([a, a, JNum(1.0)], IdsOf(true)) == [JStr([65]), JStr([65])] by { assert [a, a, JNum(1.0)][1..] == [a, JNum(1.0)]; assert [a, JNum(1.0)][1..] == [JNum(1.0)]; assert [JNum(1.0)][1..] == []; }
  assert [JStr([65]), JStr([65])][..1] == [JStr([65])];
  var xs := [JStr([65]), JObj([]), JStr([65]), JObj([])];
  assert xs[..3][..2] == [JStr([65]), JObj([])] && xs[..3][..2][..1] == [JStr([65])] && xs[..3] == [JStr([65]), JObj([]), JStr([65])];
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Rejected? <==> SThrows(Get(pp, U("confidence"))) || SThrows(Get(pp, U("retention_months")))
  ensures o.Rec? ==> (o.missing.NoList? <==> STxt(Get(pp, U("model_id")), U("unknown-model")) in {[], U("unknown-model")})
  ensures o.Rec? ==> o.chain == (if STxt(Get(pp, U("sha256_prev_record")), []) == [] then U("first") else U("chained"))
  ensures o.Rec? && o.missing.NoList? ==> o.status == U("EMPTY_INPUT") && o.model_id == U("unknown-model") && o.version == U("0.0.0") && o.in_d == o.out_d == o.dlabel == o.subj == o.ctx == o.prev == o.operator == [] && o.conf == 0.0 && !o.oflag && !o.present && o.oby == NT && o.score == 0 && o.retention == 6 && o.bundle == NoB && o.k == KEMPTY
  ensures o.Rec? && o.missing.List? ==> o.k == KFULL
  ensures o.Rec? && o.missing.List? ==> o.model_id == SCut(STxt(Get(pp, U("model_id")), U("unknown-model")), 128)
  ensures o.Rec? && o.missing.List? ==> o.version == SCut(STxt(Get(pp, U("model_version")), U("0.0.0")), 64)
  ensures o.Rec? && o.missing.List? ==> o.in_d == SCut(STxt(Get(pp, U("input_digest")), []), 128)
  ensures o.Rec? && o.missing.List? ==> o.out_d == SCut(STxt(Get(pp, U("output_digest")), []), 128)
  ensures o.Rec? && o.missing.List? ==> o.dlabel == SCut(STxt(Get(pp, U("decision_label")), []), 128)
  ensures o.Rec? && o.missing.List? ==> o.subj == SCut(STxt(Get(pp, U("subject_ref")), []), 128)
  ensures o.Rec? && o.missing.List? ==> o.ctx == SCut(STxt(Get(pp, U("system_context")), []), 256)
  ensures o.Rec? && o.missing.List? ==> o.prev == SCut(STxt(Get(pp, U("sha256_prev_record")), []), 128)
  ensures o.Rec? && o.missing.List? ==> o.operator == SCut(STxt(Get(pp, U("operator_id")), []), 128)
  ensures o.Rec? && o.missing.List? ==> (o.oflag <==> Get(pp, U("override_flag")) in {Some(JBool(true)), Some(JStr(U("true"))), Some(JNum(1.0))})
  ensures o.Rec? && o.missing.List? ==> o.oby == (if o.oflag then T(SCut(STxt(Get(pp, U("override_by")), U("human-reviewer")), 128)) else NT)
  ensures o.Rec? && o.missing.List? ==> (U("model_version") in o.missing.l <==> SFalsy(Get(pp, U("model_version"))))
  ensures o.Rec? && o.missing.List? ==> (U("input_digest") in o.missing.l <==> o.in_d == [])
  ensures o.Rec? && o.missing.List? ==> (U("output_digest") in o.missing.l <==> o.out_d == [])
  ensures o.Rec? && o.missing.List? ==> (U("decision_label") in o.missing.l <==> o.dlabel == [])
  ensures o.Rec? && o.missing.List? ==> (U("subject_ref") in o.missing.l <==> o.subj == [])
  ensures o.Rec? && o.missing.List? ==> (U("override_flag") in o.missing.l <==> Get(pp, U("override_flag")).None?)
  ensures o.Rec? && o.missing.List? ==> forall i, j :: 0 <= i < j < |o.missing.l| ==> SRank(o.missing.l[i]) < SRank(o.missing.l[j]) < 6
  ensures o.Rec? && o.missing.List? ==> (o.present <==> o.missing.l == []) && o.status == (if o.present then U("COMPLETE") else U("INCOMPLETE"))
  ensures o.Rec? && o.missing.List? ==> -3 < 6 * o.score - 100 * (6 - |o.missing.l|) <= 3
  ensures o.Rec? && o.missing.List? ==> (o.conf * 1000.0).Floor as real == o.conf * 1000.0 && o.conf * 1000.0 - 0.5 <= SClamp(SFin(NumberOf(Get(pp, U("confidence"))), 0.0)) * 1000.0 < o.conf * 1000.0 + 0.5
  ensures o.Rec? && o.missing.List? ==> (o.retention == 6 && SFin(NumberOf(Get(pp, U("retention_months"))), 6.0) < 6.5) || (o.retention > 6 && o.retention as real - 0.5 <= SFin(NumberOf(Get(pp, U("retention_months"))), 6.0) < o.retention as real + 0.5)
  ensures o.Rec? && o.missing.List? ==> (o.bundle.B? <==> SStr(Get(pp, U("subject_hash"))) != []) && (o.bundle.B? ==> o.bundle.subject == SStr(Get(pp, U("subject_hash"))) && o.bundle.vr == (if o.dlabel == [] then NT else T(o.dlabel)))
  ensures o.Rec? && o.missing.List? && o.bundle.B? ==> o.bundle.rationale == (var ov := SOverride(Concat(SRecs(pp), SSubj(o.bundle.subject))); if SFalsy(ov) then None else ov)
  ensures o.Rec? && o.missing.List? && o.bundle.B? ==> o.bundle.ann == Concat(Concat(SRecs(pp), SSubj(o.bundle.subject)), SAnn)
  ensures o.Rec? && o.missing.List? && o.bundle.B? ==> o.bundle.rev == Dedup(Concat(Concat(SRecs(pp), SSubj(o.bundle.subject)), SApprovals(true)))
  ensures o.Rec? && o.missing.List? && o.bundle.B? ==> o.bundle.app == Dedup(Concat(Concat(SRecs(pp), SSubj(o.bundle.subject)), SApprovals(false)))
  ensures o.Rec? && o.missing.List? && o.bundle.B? ==> o.bundle.ts == Concat(Concat(SRecs(pp), SSubj(o.bundle.subject)), STs)
{
  o := Compute(pp);
  AllFacts(pp);
  Fact1(pp); Fact2(pp); Fact3(pp); Fact4(pp); Fact5(pp); Fact6(pp); Fact7(pp); Fact8(pp); Fact9(pp); Fact10(pp); Fact11(pp); Fact12(pp); Fact13a(pp); Fact13b(pp); Fact14(pp); Fact15(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out) {
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt) {
  var o := TwinCompute(pp);
  assert o.Rejected? <==> SThrows(Get(pp, U("confidence"))) || SThrows(Get(pp, U("retention_months")));
  assert o.Rec? ==> (o.missing.NoList? <==> STxt(Get(pp, U("model_id")), U("unknown-model")) in {[], U("unknown-model")});
  assert o.Rec? ==> o.chain == (if STxt(Get(pp, U("sha256_prev_record")), []) == [] then U("first") else U("chained"));
  assert o.Rec? && o.missing.NoList? ==> o.status == U("EMPTY_INPUT") && o.model_id == U("unknown-model") && o.version == U("0.0.0") && o.in_d == o.out_d == o.dlabel == o.subj == o.ctx == o.prev == o.operator == [] && o.conf == 0.0 && !o.oflag && !o.present && o.oby == NT && o.score == 0 && o.retention == 6 && o.bundle == NoB && o.k == KEMPTY;
  assert o.Rec? && o.missing.List? ==> o.k == KFULL;
  assert o.Rec? && o.missing.List? ==> o.model_id == SCut(STxt(Get(pp, U("model_id")), U("unknown-model")), 128);
  assert o.Rec? && o.missing.List? ==> o.version == SCut(STxt(Get(pp, U("model_version")), U("0.0.0")), 64);
  assert o.Rec? && o.missing.List? ==> o.in_d == SCut(STxt(Get(pp, U("input_digest")), []), 128);
  assert o.Rec? && o.missing.List? ==> o.out_d == SCut(STxt(Get(pp, U("output_digest")), []), 128);
  assert o.Rec? && o.missing.List? ==> o.dlabel == SCut(STxt(Get(pp, U("decision_label")), []), 128);
  assert o.Rec? && o.missing.List? ==> o.subj == SCut(STxt(Get(pp, U("subject_ref")), []), 128);
  assert o.Rec? && o.missing.List? ==> o.ctx == SCut(STxt(Get(pp, U("system_context")), []), 256);
  assert o.Rec? && o.missing.List? ==> o.prev == SCut(STxt(Get(pp, U("sha256_prev_record")), []), 128);
  assert o.Rec? && o.missing.List? ==> o.operator == SCut(STxt(Get(pp, U("operator_id")), []), 128);
  assert o.Rec? && o.missing.List? ==> (o.oflag <==> Get(pp, U("override_flag")) in {Some(JBool(true)), Some(JStr(U("true"))), Some(JNum(1.0))});
  assert o.Rec? && o.missing.List? ==> o.oby == (if o.oflag then T(SCut(STxt(Get(pp, U("override_by")), U("human-reviewer")), 128)) else NT);
  assert o.Rec? && o.missing.List? ==> (U("model_version") in o.missing.l <==> SFalsy(Get(pp, U("model_version"))));
  assert o.Rec? && o.missing.List? ==> (U("input_digest") in o.missing.l <==> o.in_d == []);
  assert o.Rec? && o.missing.List? ==> (U("output_digest") in o.missing.l <==> o.out_d == []);
  assert o.Rec? && o.missing.List? ==> (U("decision_label") in o.missing.l <==> o.dlabel == []);
  assert o.Rec? && o.missing.List? ==> (U("subject_ref") in o.missing.l <==> o.subj == []);
  assert o.Rec? && o.missing.List? ==> (U("override_flag") in o.missing.l <==> Get(pp, U("override_flag")).None?);
  forall i, j | o.Rec? && o.missing.List? && 0 <= i < j < |o.missing.l| ensures SRank(o.missing.l[i]) < SRank(o.missing.l[j]) < 6 { }
  assert o.Rec? && o.missing.List? ==> forall i, j :: 0 <= i < j < |o.missing.l| ==> SRank(o.missing.l[i]) < SRank(o.missing.l[j]) < 6;
  assert o.Rec? && o.missing.List? ==> (o.present <==> o.missing.l == []) && o.status == (if o.present then U("COMPLETE") else U("INCOMPLETE"));
  assert o.Rec? && o.missing.List? ==> -3 < 6 * o.score - 100 * (6 - |o.missing.l|) <= 3;
  assert o.Rec? && o.missing.List? ==> (o.conf * 1000.0).Floor as real == o.conf * 1000.0 && o.conf * 1000.0 - 0.5 <= SClamp(SFin(NumberOf(Get(pp, U("confidence"))), 0.0)) * 1000.0 < o.conf * 1000.0 + 0.5;
  assert o.Rec? && o.missing.List? ==> (o.retention == 6 && SFin(NumberOf(Get(pp, U("retention_months"))), 6.0) < 6.5) || (o.retention > 6 && o.retention as real - 0.5 <= SFin(NumberOf(Get(pp, U("retention_months"))), 6.0) < o.retention as real + 0.5);
  assert o.Rec? && o.missing.List? ==> (o.bundle.B? <==> SStr(Get(pp, U("subject_hash"))) != []) && (o.bundle.B? ==> o.bundle.subject == SStr(Get(pp, U("subject_hash"))) && o.bundle.vr == (if o.dlabel == [] then NT else T(o.dlabel)));
  assert o.Rec? && o.missing.List? && o.bundle.B? ==> o.bundle.rationale == (var ov := SOverride(Concat(SRecs(pp), SSubj(o.bundle.subject))); if SFalsy(ov) then None else ov);
  assert o.Rec? && o.missing.List? && o.bundle.B? ==> o.bundle.ann == Concat(Concat(SRecs(pp), SSubj(o.bundle.subject)), SAnn);
  assert o.Rec? && o.missing.List? && o.bundle.B? ==> o.bundle.rev == Dedup(Concat(Concat(SRecs(pp), SSubj(o.bundle.subject)), SApprovals(true)));
  assert o.Rec? && o.missing.List? && o.bundle.B? ==> o.bundle.app == Dedup(Concat(Concat(SRecs(pp), SSubj(o.bundle.subject)), SApprovals(false)));
  assert o.Rec? && o.missing.List? && o.bundle.B? ==> o.bundle.ts == Concat(Concat(SRecs(pp), SSubj(o.bundle.subject)), STs);
}
