// Dafny model of compute() for art-805-agt-audit-chain-verifier.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// The link hash is a parameter H: the model builds the exact text that goes into it (the pinned
// subject serialisation) and every property holds for any H. The driver passes SHA-256 as hex text.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MBool = NoBool | ABool(b: bool)
datatype MInt = NoInt | AInt(i: int)
datatype MRef = NoRef | ARef(t: seq<int>)
datatype Brk = Brk(index: int, reason: seq<int>)
datatype Out = Out(entry_count: int, chain_intact: bool, first_break: MInt, breaks: seq<Brk>, root: MText, rmatch: MBool,
                   sig: seq<int>, rejected: bool, rejected_fields: seq<seq<int>>, issues: seq<seq<int>>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const MAXSAFE: real := 9007199254740991.0
const MAX_DEPTH: int := 504
const MAX_VALUES: int := 199000
const HASH: seq<int> := U("HASH_MISMATCH")
const CHAIN: seq<int> := U("CHAIN_BROKEN")
const REJ: seq<int> := U("AGT_AUDIT_INPUT_REJECTED_SCHEMA")
const EMPTY: seq<int> := U("AGT_AUDIT_EMPTY_CHAIN")
const MISMATCH: seq<int> := U("AGT_AUDIT_CLAIMED_ROOT_MISMATCH")
const SIG: seq<int> := U("no_keyed_signature_field_in_pinned_schema")
const TOP: seq<seq<int>> := [U("delta_id"), U("turn_id"), U("session_id"), U("agent_did"), U("timestamp"), U("parent_hash"), U("delta_hash"), U("changes")]
const CKEYS: seq<seq<int>> := [U("path"), U("operation"), U("content_hash"), U("previous_hash"), U("agent_did")]

function NatText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
function IntText(n: int): seq<int> { if n < 0 then [45] + NatText(-n) else NatText(n) }

function Get(ps: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |ps| { if |ps| == 0 then None else if ps[0].0 == k then Some(ps[0].1) else Get(ps[1..], k) }
function Keys(ps: seq<(seq<int>, J)>): seq<seq<int>> { seq(|ps|, i requires 0 <= i < |ps| => ps[i].0) }
function Obj(e: J): seq<(seq<int>, J)> { if e.JObj? then e.o else [] }

// ---- hashability walk: keys in sorted order (code-unit order), first refusal wins ----
predicate KeyLess(a: seq<int>, b: seq<int>) decreases |a| { |b| > 0 && (|a| == 0 || a[0] < b[0] || (a[0] == b[0] && KeyLess(a[1..], b[1..]))) }
function MinIdx(ps: seq<(seq<int>, J)>): nat requires |ps| > 0 ensures MinIdx(ps) < |ps| decreases |ps| {
  if |ps| == 1 then 0 else (var m := MinIdx(ps[1..]) + 1; if KeyLess(ps[m].0, ps[0].0) then m else 0)
}
predicate Unsafe(r: real) { r == r.Floor as real && (r > MAXSAFE || r < -MAXSAFE) }

function Walk(v: J, path: seq<int>, d: int, n: int): (MRef, int) decreases v, 2 {
  if d > MAX_DEPTH then (ARef(U("REFUSED_INPUT_HASH_LIMIT:") + path + U(": too_deep")), n)
  else if n + 1 > MAX_VALUES then (ARef(U("REFUSED_INPUT_HASH_LIMIT:") + path + U(": too_many_values")), n + 1)
  else match v
    case JNum(r) => if Unsafe(r) then (ARef(U("REFUSED_INPUT_UNSAFE_NUMBER:") + path + U(": unsafe_integer")), n + 1) else (NoRef, n + 1)
    case JArr(a) => WalkArr(v, a, 0, |a|, path, d + 1, (NoRef, n + 1))
    case JObj(ps) => WalkObj(v, ps, path, d + 1, (NoRef, n + 1))
    case _ => (NoRef, n + 1)
}
// The array walk splits the index range in halves (same left-to-right order) so the compiled twin's stack stays shallow.
function WalkArr(parent: J, a: seq<J>, lo: nat, hi: nat, path: seq<int>, d: int, w: (MRef, int)): (MRef, int)
  requires parent == JArr(a) && lo <= hi <= |a| decreases parent, 1, hi - lo {
  if w.0.ARef? || lo == hi then w
  else if hi - lo == 1 then Walk(a[lo], path + [91] + NatText(lo) + [93], d, w.1)
  else WalkArr(parent, a, (lo + hi) / 2, hi, path, d, WalkArr(parent, a, lo, (lo + hi) / 2, path, d, w))
}
function Drop(ps: seq<(seq<int>, J)>, m: nat): seq<(seq<int>, J)> requires m < |ps| { ps[..m] + ps[m + 1..] }
function WalkObj(parent: J, ps: seq<(seq<int>, J)>, path: seq<int>, d: int, w: (MRef, int)): (MRef, int)
  requires parent.JObj? && forall p :: p in ps ==> p in parent.o decreases parent, 1, |ps| {
  if w.0.ARef? || |ps| == 0 then w else
  assert ps[MinIdx(ps)] in parent.o;
  WalkObj(parent, Drop(ps, MinIdx(ps)), path, d, Walk(ps[MinIdx(ps)].1, path + [46] + ps[MinIdx(ps)].0, d, w.1))
}

// ---- field checks ----
predicate IsDig(c: int) { 48 <= c <= 57 }
predicate IsHex(c: int) { IsDig(c) || 97 <= c <= 102 }
predicate Hex64(s: seq<int>) { |s| == 64 && forall i :: 0 <= i < 64 ==> IsHex(s[i]) }
function D2(s: seq<int>, i: nat): int requires i + 1 < |s| { (s[i] - 48) * 10 + (s[i + 1] - 48) }
predicate Tz(t: seq<int>) { t == [90] || (|t| == 6 && (t[0] == 43 || t[0] == 45) && IsDig(t[1]) && IsDig(t[2]) && t[3] == 58 && IsDig(t[4]) && IsDig(t[5])) }
function DigEnd(s: seq<int>, i: nat): nat requires i <= |s| ensures i <= DigEnd(s, i) <= |s| decreases |s| - i { if i < |s| && IsDig(s[i]) then DigEnd(s, i + 1) else i }
// /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?([+-]\d{2}:\d{2}|Z)$/
predicate TsShape(s: seq<int>) {
  |s| >= 20 && IsDig(s[0]) && IsDig(s[1]) && IsDig(s[2]) && IsDig(s[3]) && s[4] == 45 && IsDig(s[5]) && IsDig(s[6]) && s[7] == 45 && IsDig(s[8]) && IsDig(s[9])
  && s[10] == 84 && IsDig(s[11]) && IsDig(s[12]) && s[13] == 58 && IsDig(s[14]) && IsDig(s[15]) && s[16] == 58 && IsDig(s[17]) && IsDig(s[18])
  && (Tz(s[19..]) || (s[19] == 46 && DigEnd(s, 20) > 20 && Tz(s[DigEnd(s, 20)..])))
}
function MonthDays(y: int, mo: int): int {
  var leap := y % 4 == 0 && (y % 100 != 0 || y % 400 == 0);
  if mo == 2 then (if leap then 29 else 28) else if mo == 4 || mo == 6 || mo == 9 || mo == 11 then 30 else 31
}
predicate IsoTs(s: seq<int>) {
  TsShape(s) && (var y := D2(s, 0) * 100 + D2(s, 2); var mo := D2(s, 5); var d := D2(s, 8);
  1 <= mo <= 12 && d >= 1 && D2(s, 11) <= 23 && D2(s, 14) <= 59 && D2(s, 17) <= 59 && d <= MonthDays(y, mo)
  && (s[|s| - 1] != 90 ==> D2(s, |s| - 5) <= 23 && D2(s, |s| - 2) <= 59))
}
predicate StrOk(v: J) { v.JStr? }
predicate IntOk(v: J) { v.JNum? && v.r == v.r.Floor as real && -MAXSAFE <= v.r <= MAXSAFE }
predicate TsOk(v: J) { v.JStr? && IsoTs(v.s) }
predicate PhOk(v: J) { v == JNull || (v.JStr? && Hex64(v.s)) }
predicate DhOk(v: J) { v.JStr? && Hex64(v.s) }
predicate NsOk(v: J) { v == JNull || v.JStr? }

function Dot(at: seq<int>, k: seq<int>): seq<int> { at + [46] + k }
function Extra(at: seq<int>, ps: seq<(seq<int>, J)>, allowed: seq<seq<int>>): seq<seq<int>> decreases |ps| {
  if |ps| == 0 then [] else (if ps[0].0 in allowed then [] else [Dot(at, ps[0].0)]) + Extra(at, ps[1..], allowed)
}
function Missing(at: seq<int>, ps: seq<(seq<int>, J)>, ks: seq<seq<int>>): seq<seq<int>> decreases |ks| {
  if |ks| == 0 then [] else (if ks[0] in Keys(ps) then [] else [Dot(at, ks[0]) + U("(missing)")]) + Missing(at, ps, ks[1..])
}
function Bad(at: seq<int>, ps: seq<(seq<int>, J)>, k: seq<int>, ok: J -> bool): seq<seq<int>> {
  var g := Get(ps, k); if g.Some? && !ok(g.v) then [Dot(at, k)] else []
}
function ChgRej(cat: seq<int>, c: J): seq<seq<int>> {
  if !c.JObj? then [cat] else
  Extra(cat, c.o, CKEYS) + Missing(cat, c.o, CKEYS) + Bad(cat, c.o, U("path"), StrOk) + Bad(cat, c.o, U("operation"), StrOk)
  + Bad(cat, c.o, U("content_hash"), NsOk) + Bad(cat, c.o, U("previous_hash"), NsOk) + Bad(cat, c.o, U("agent_did"), NsOk)
}
function ChgAcc(at: seq<int>, cs: seq<J>, j: nat, acc: seq<seq<int>>): seq<seq<int>> requires j <= |cs| decreases |cs| - j {
  if j == |cs| then acc else ChgAcc(at, cs, j + 1, acc + ChgRej(Dot(at, U("changes")) + [91] + NatText(j) + [93], cs[j]))
}
function ChangesRej(at: seq<int>, ps: seq<(seq<int>, J)>): seq<seq<int>> {
  var g := Get(ps, U("changes")); if g.None? then [] else if !g.v.JArr? then [Dot(at, U("changes"))] else ChgAcc(at, g.v.a, 0, [])
}
function At(i: nat): seq<int> { U("entries[") + NatText(i) + [93] }
function EntryRej(e: J, i: nat): seq<seq<int>> {
  var at := At(i);
  if !e.JObj? then [at] else
  Extra(at, e.o, TOP) + Missing(at, e.o, TOP) + Bad(at, e.o, U("delta_id"), StrOk) + Bad(at, e.o, U("turn_id"), IntOk) + Bad(at, e.o, U("session_id"), StrOk)
  + Bad(at, e.o, U("agent_did"), StrOk) + Bad(at, e.o, U("timestamp"), TsOk) + Bad(at, e.o, U("parent_hash"), PhOk) + Bad(at, e.o, U("delta_hash"), DhOk) + ChangesRej(at, e.o)
}
function ERAcc(es: seq<J>, i: nat, acc: seq<seq<int>>): seq<seq<int>> requires i <= |es| decreases |es| - i {
  if i == |es| then acc else ERAcc(es, i + 1, acc + EntryRej(es[i], i))
}
function TopExtra(ps: seq<(seq<int>, J)>): seq<seq<int>> decreases |ps| {
  if |ps| == 0 then [] else (if ps[0].0 == U("entries") || ps[0].0 == U("claimed_root") then [] else [ps[0].0]) + TopExtra(ps[1..])
}

// ---- subject serialisation: python json.dumps(..., sort_keys=True), ensure_ascii ----
function HexDig(d: int): int requires 0 <= d < 16 { if d < 10 then 48 + d else 87 + d }
function EscUnit(u: int): seq<int> {
  if u == 34 then [92, 34] else if u == 92 then [92, 92] else if u == 10 then [92, 110] else if u == 13 then [92, 114]
  else if u == 9 then [92, 116] else if u == 8 then [92, 98] else if u == 12 then [92, 102]
  else if 32 <= u < 127 then [u]
  else if 0 <= u < 65536 then [92, 117, HexDig(u / 4096), HexDig(u / 256 % 16), HexDig(u / 16 % 16), HexDig(u % 16)]
  else [u]
}
function EscBody(s: seq<int>): seq<int> decreases |s| { if |s| == 0 then [] else EscUnit(s[0]) + EscBody(s[1..]) }
function Esc(s: seq<int>): seq<int> { [34] + EscBody(s) + [34] }
function TextOf(o: Opt): seq<int> { if o.Some? && o.v.JStr? then o.v.s else [] }
function Val(o: Opt): seq<int> { if o.Some? && o.v.JStr? then Esc(o.v.s) else U("null") }
function Turn(o: Opt): int { if o.Some? && o.v.JNum? then o.v.r.Floor else 0 }
function ChangeText(c: J): seq<int> {
  var ps := Obj(c);
  U("{\"agent_did\": ") + Val(Get(ps, U("agent_did"))) + U(", \"content_hash\": ") + Val(Get(ps, U("content_hash")))
  + U(", \"operation\": ") + Esc(TextOf(Get(ps, U("operation")))) + U(", \"path\": ") + Esc(TextOf(Get(ps, U("path"))))
  + U(", \"previous_hash\": ") + Val(Get(ps, U("previous_hash"))) + U("}")
}
function CTAcc(cs: seq<J>, j: nat, acc: seq<int>): seq<int> requires j <= |cs| decreases |cs| - j {
  if j == |cs| then acc else CTAcc(cs, j + 1, acc + (if j == 0 then [] else U(", ")) + ChangeText(cs[j]))
}
function Subject(e: J): seq<int> {
  var ps := Obj(e);
  var ch := Get(ps, U("changes"));
  U("{\"agent_did\": ") + Esc(TextOf(Get(ps, U("agent_did")))) + U(", \"changes\": [") + CTAcc(if ch.Some? && ch.v.JArr? then ch.v.a else [], 0, []) + U("]")
  + U(", \"delta_id\": ") + Esc(TextOf(Get(ps, U("delta_id")))) + U(", \"parent_hash\": ") + Esc(TextOf(Get(ps, U("parent_hash"))))
  + U(", \"session_id\": ") + Esc(TextOf(Get(ps, U("session_id")))) + U(", \"timestamp\": ") + Esc(TextOf(Get(ps, U("timestamp"))))
  + U(", \"turn_id\": ") + IntText(Turn(Get(ps, U("turn_id")))) + U("}")
}

// ---- chain walk ----
function DhJ(e: J): J { var g := Get(Obj(e), U("delta_hash")); if g.Some? then g.v else JNull }
function PhJ(e: J): J { var g := Get(Obj(e), U("parent_hash")); if g.Some? then g.v else JNull }
function Step(e: J, i: int, prev: J, H: seq<int> -> seq<int>): seq<Brk> {
  (if JStr(H(Subject(e))) != DhJ(e) then [Brk(i, HASH)] else []) + (if PhJ(e) != prev then [Brk(i, CHAIN)] else [])
}
function ChainAcc(es: seq<J>, i: nat, prev: J, H: seq<int> -> seq<int>, acc: seq<Brk>): seq<Brk> requires i <= |es| decreases |es| - i {
  if i == |es| then acc else ChainAcc(es, i + 1, DhJ(es[i]), H, acc + Step(es[i], i, prev, H))
}
function BTAcc(bs: seq<Brk>, i: nat, acc: seq<seq<int>>): seq<seq<int>> requires i <= |bs| decreases |bs| - i {
  if i == |bs| then acc else BTAcc(bs, i + 1, acc + [U("AGT_AUDIT_CHAIN_BREAK:") + IntText(bs[i].index) + [58] + bs[i].reason])
}
function Lower(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i] + 32 else s[i]) }
function Strip(c: seq<int>): seq<int> { if |c| >= 7 && c[..7] == U("sha256:") then c[7..] else if |c| >= 2 && c[..2] == U("0x") then c[2..] else c }

function RejFields(pp: Opt): seq<seq<int>> {
  var isObj := pp.Some? && pp.v.JObj?;
  var ps := if isObj then pp.v.o else [];
  var hr := Walk(JObj(ps), U("pp"), 1, 0).0;
  var cr := Get(ps, U("claimed_root"));
  var ent := Get(ps, U("entries"));
  (if isObj then [] else [U("policy_parameters(wrong_type)")]) + (if hr.ARef? then [hr.t] else []) + TopExtra(ps)
  + (if cr.Some? && cr.v != JNull && !cr.v.JStr? then [U("claimed_root")] else [])
  + (if ent.Some? && ent.v.JArr? then ERAcc(ent.v.a, 0, []) else [U("entries")])
}

opaque function Compute(pp: Opt, H: seq<int> -> seq<int>): Out {
  var rf := RejFields(pp);
  if |rf| > 0 then Out(0, false, NoInt, [], NoText, NoBool, SIG, true, rf, [REJ]) else
  var ps := pp.v.o;
  var es := Get(ps, U("entries")).v.a;
  var n := |es|;
  var breaks := ChainAcc(es, 0, JNull, H, []);
  var intact := n > 0 && breaks == [];
  var root := if n > 0 then AText(H(Subject(es[n - 1]))) else NoText;
  var cr := Get(ps, U("claimed_root"));
  var rm := if cr.Some? && cr.v.JStr? then ABool(root.AText? && Lower(Strip(cr.v.s)) == root.t) else NoBool;
  var iss := (if n == 0 then [EMPTY] else if intact then [] else BTAcc(breaks, 0, [])) + (if rm == ABool(false) then [MISMATCH] else []);
  Out(n, intact, if breaks == [] then NoInt else AInt(breaks[0].index), breaks, root, rm, SIG, false, [], iss)
}

opaque function SNatText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else SNatText(n / 10) + [48 + n % 10] }
predicate SIsDig(c: int) { 48 <= c <= 57 }
predicate SIsHex(c: int) { SIsDig(c) || 97 <= c <= 102 }
opaque predicate SHex64(s: seq<int>) { |s| == 64 && forall i :: 0 <= i < 64 ==> SIsHex(s[i]) }
function SD2(s: seq<int>, i: nat): int requires i + 1 < |s| { (s[i] - 48) * 10 + (s[i + 1] - 48) }
predicate STz(t: seq<int>) { t == [90] || (|t| == 6 && (t[0] == 43 || t[0] == 45) && SIsDig(t[1]) && SIsDig(t[2]) && t[3] == 58 && SIsDig(t[4]) && SIsDig(t[5])) }
function SDigEnd(s: seq<int>, i: nat): nat requires i <= |s| ensures i <= SDigEnd(s, i) <= |s| decreases |s| - i { if i < |s| && SIsDig(s[i]) then SDigEnd(s, i + 1) else i }
predicate STsShape(s: seq<int>) {
  |s| >= 20 && SIsDig(s[0]) && SIsDig(s[1]) && SIsDig(s[2]) && SIsDig(s[3]) && s[4] == 45 && SIsDig(s[5]) && SIsDig(s[6]) && s[7] == 45 && SIsDig(s[8]) && SIsDig(s[9])
  && s[10] == 84 && SIsDig(s[11]) && SIsDig(s[12]) && s[13] == 58 && SIsDig(s[14]) && SIsDig(s[15]) && s[16] == 58 && SIsDig(s[17]) && SIsDig(s[18])
  && (STz(s[19..]) || (s[19] == 46 && SDigEnd(s, 20) > 20 && STz(s[SDigEnd(s, 20)..])))
}
function SMonthDays(y: int, mo: int): int {
  var leap := y % 4 == 0 && (y % 100 != 0 || y % 400 == 0);
  if mo == 2 then (if leap then 29 else 28) else if mo == 4 || mo == 6 || mo == 9 || mo == 11 then 30 else 31
}
opaque predicate SIsoTs(s: seq<int>) {
  STsShape(s) && (var y := SD2(s, 0) * 100 + SD2(s, 2); var mo := SD2(s, 5); var d := SD2(s, 8);
  1 <= mo <= 12 && d >= 1 && SD2(s, 11) <= 23 && SD2(s, 14) <= 59 && SD2(s, 17) <= 59 && d <= SMonthDays(y, mo)
  && (s[|s| - 1] != 90 ==> SD2(s, |s| - 5) <= 23 && SD2(s, |s| - 2) <= 59))
}
function SHexDig(d: int): int requires 0 <= d < 16 { if d < 10 then 48 + d else 87 + d }
function SEscUnit(u: int): seq<int> {
  if u == 34 then [92, 34] else if u == 92 then [92, 92] else if u == 10 then [92, 110] else if u == 13 then [92, 114]
  else if u == 9 then [92, 116] else if u == 8 then [92, 98] else if u == 12 then [92, 102]
  else if 32 <= u < 127 then [u]
  else if 0 <= u < 65536 then [92, 117, SHexDig(u / 4096), SHexDig(u / 256 % 16), SHexDig(u / 16 % 16), SHexDig(u % 16)]
  else [u]
}
function SEscBody(s: seq<int>): seq<int> decreases |s| { if |s| == 0 then [] else SEscUnit(s[0]) + SEscBody(s[1..]) }
opaque function SEsc(s: seq<int>): seq<int> { [34] + SEscBody(s) + [34] }
opaque function SLower(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i] + 32 else s[i]) }
opaque function SStrip(c: seq<int>): seq<int> { if |c| >= 7 && c[..7] == U("sha256:") then c[7..] else if |c| >= 2 && c[..2] == U("0x") then c[2..] else c }
opaque function SDot(at: seq<int>, k: seq<int>): seq<int> { at + [46] + k }
opaque function SGet(ps: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |ps| { if |ps| == 0 then None else if ps[0].0 == k then Some(ps[0].1) else SGet(ps[1..], k) }

// ---- specification helpers (separate from the model's functions) ----
opaque predicate SObj(pp: Opt) { pp.Some? && pp.v.JObj? }
opaque function SPs(pp: Opt): seq<(seq<int>, J)> { if pp.Some? && pp.v.JObj? then pp.v.o else [] }
opaque predicate SEntriesArr(pp: Opt) { var g := SGet(SPs(pp), U("entries")); g.Some? && g.v.JArr? }
opaque function SEs(pp: Opt): seq<J> { var g := SGet(SPs(pp), U("entries")); if g.Some? && g.v.JArr? then g.v.a else [] }
opaque function SEo(pp: Opt, i: int): seq<(seq<int>, J)> { if 0 <= i < |SEs(pp)| && SEs(pp)[i].JObj? then SEs(pp)[i].o else [] }
opaque function SDH(pp: Opt, i: int): seq<int> { var g := SGet(SEo(pp, i), U("delta_hash")); if g.Some? && g.v.JStr? then g.v.s else [] }
opaque function SPH(pp: Opt, i: int): J { var g := SGet(SEo(pp, i), U("parent_hash")); if g.Some? then g.v else JNull }
opaque function SChg(pp: Opt, i: int): seq<J> { var g := SGet(SEo(pp, i), U("changes")); if g.Some? && g.v.JArr? then g.v.a else [] }
opaque predicate SClaimStr(pp: Opt) { var g := SGet(SPs(pp), U("claimed_root")); g.Some? && g.v.JStr? }
opaque function SClaim(pp: Opt): seq<int> { var g := SGet(SPs(pp), U("claimed_root")); if g.Some? && g.v.JStr? then g.v.s else [] }
opaque function SAt(i: nat): seq<int> { U("entries[") + SNatText(i) + U("]") }
opaque function SCat(i: nat, j: nat): seq<int> { SAt(i) + U(".changes[") + SNatText(j) + U("]") }
opaque function SInt(n: int): seq<int> { if n < 0 then U("-") + SNatText(-n) else SNatText(n) }
const STOP: seq<seq<int>> := [U("delta_id"), U("turn_id"), U("session_id"), U("agent_did"), U("timestamp"), U("parent_hash"), U("delta_hash"), U("changes")]
const SFIELDS: seq<seq<int>> := [U("delta_id"), U("turn_id"), U("session_id"), U("agent_did"), U("timestamp"), U("parent_hash"), U("delta_hash")]
const SCK: seq<seq<int>> := [U("path"), U("operation"), U("content_hash"), U("previous_hash"), U("agent_did")]
opaque predicate SFieldOk(k: seq<int>, v: J) {
  if k == U("turn_id") then v.JNum? && v.r == v.r.Floor as real && -9007199254740991.0 <= v.r <= 9007199254740991.0
  else if k == U("timestamp") then v.JStr? && SIsoTs(v.s)
  else if k == U("parent_hash") then v == JNull || (v.JStr? && SHex64(v.s))
  else if k == U("delta_hash") then v.JStr? && SHex64(v.s)
  else v.JStr?
}
opaque predicate SChgOk(k: seq<int>, v: J) { if k == U("path") || k == U("operation") then v.JStr? else v == JNull || v.JStr? }
opaque predicate SChangeOk(c: J) {
  c.JObj? && (forall j :: 0 <= j < |c.o| ==> c.o[j].0 in SCK) && forall k :: k in SCK ==> SGet(c.o, k).Some? && SChgOk(k, SGet(c.o, k).v)
}
opaque predicate SEntryOk(e: J) {
  e.JObj? && (forall j :: 0 <= j < |e.o| ==> e.o[j].0 in STOP) && (forall k :: k in STOP ==> SGet(e.o, k).Some?)
  && (forall k :: k in SFIELDS ==> SFieldOk(k, SGet(e.o, k).v))
  && SGet(e.o, U("changes")).v.JArr? && forall c :: c in SGet(e.o, U("changes")).v.a ==> SChangeOk(c)
}
// The whole input is well formed: an object with only entries and claimed_root, a text or null claimed root, and well-formed entries.
opaque predicate SValid(pp: Opt) {
  SObj(pp) && (forall j :: 0 <= j < |SPs(pp)| ==> SPs(pp)[j].0 == U("entries") || SPs(pp)[j].0 == U("claimed_root"))
  && (var c := SGet(SPs(pp), U("claimed_root")); c.None? || c.v == JNull || c.v.JStr?)
  && SEntriesArr(pp) && forall i :: 0 <= i < |SEs(pp)| ==> SEntryOk(SEs(pp)[i])
}
// Every object in the value has distinct keys (always so for a JavaScript object).
opaque predicate SDistinct(v: J) decreases v {
  match v
  case JArr(a) => forall i :: 0 <= i < |a| ==> SDistinct(a[i])
  case JObj(ps) => (forall i, j :: 0 <= i < j < |ps| ==> ps[i].0 != ps[j].0) && forall i :: 0 <= i < |ps| ==> SDistinct(ps[i].1)
  case _ => true
}
// Number of JSON values in v, v included.
opaque function SCount(v: J): nat decreases v, 1 {
  match v
  case JArr(a) => 1 + SCountA(v, 0, |a|)
  case JObj(ps) => 1 + SCountP(v, ps)
  case _ => 1
}
function SCountA(p: J, lo: nat, hi: nat): nat requires p.JArr? && lo <= hi <= |p.a| decreases p, 0, hi - lo {
  if lo == hi then 0 else SCount(p.a[lo]) + SCountA(p, lo + 1, hi)
}
function SCountP(p: J, ps: seq<(seq<int>, J)>): nat requires p.JObj? && forall q :: q in ps ==> q in p.o decreases p, 0, |ps| {
  if |ps| == 0 then 0 else (assert ps[0] in p.o; SCount(ps[0].1) + SCountP(p, ps[1..]))
}
function SVal(ps: seq<(seq<int>, J)>, k: seq<int>): seq<int> { var g := SGet(ps, k); if g.Some? && g.v.JStr? then SEsc(g.v.s) else U("null") }
function STxt(ps: seq<(seq<int>, J)>, k: seq<int>): seq<int> { var g := SGet(ps, k); SEsc(if g.Some? && g.v.JStr? then g.v.s else []) }
opaque function SChangeText(c: J): seq<int> {
  var ps := if c.JObj? then c.o else [];
  U("{\"agent_did\": ") + SVal(ps, U("agent_did")) + U(", \"content_hash\": ") + SVal(ps, U("content_hash")) + U(", \"operation\": ") + STxt(ps, U("operation"))
  + U(", \"path\": ") + STxt(ps, U("path")) + U(", \"previous_hash\": ") + SVal(ps, U("previous_hash")) + U("}")
}
opaque function SJoin(cs: seq<J>): seq<int> decreases |cs| { if |cs| == 0 then [] else if |cs| == 1 then SChangeText(cs[0]) else SJoin(cs[..|cs| - 1]) + U(", ") + SChangeText(cs[|cs| - 1]) }
// The exact text that goes into the link hash: python json.dumps of the fixed subject with sorted keys.
opaque function SSubject(ps: seq<(seq<int>, J)>): seq<int> {
  var ch := SGet(ps, U("changes"));
  var turn := SGet(ps, U("turn_id"));
  U("{\"agent_did\": ") + STxt(ps, U("agent_did")) + U(", \"changes\": [") + SJoin(if ch.Some? && ch.v.JArr? then ch.v.a else []) + U("], \"delta_id\": ") + STxt(ps, U("delta_id"))
  + U(", \"parent_hash\": ") + STxt(ps, U("parent_hash")) + U(", \"session_id\": ") + STxt(ps, U("session_id")) + U(", \"timestamp\": ") + STxt(ps, U("timestamp"))
  + U(", \"turn_id\": ") + SInt(if turn.Some? && turn.v.JNum? then turn.v.r.Floor else 0) + U("}")
}
opaque function SBreakTexts(bs: seq<Brk>): seq<seq<int>> { seq(|bs|, k requires 0 <= k < |bs| => U("AGT_AUDIT_CHAIN_BREAK:") + SInt(bs[k].index) + U(":") + bs[k].reason) }

// ---- proofs: the specification helpers agree with the model's functions ----
lemma GetEq(ps: seq<(seq<int>, J)>, k: seq<int>) ensures SGet(ps, k) == Get(ps, k) decreases |ps| { reveal SGet(); if |ps| > 0 { GetEq(ps[1..], k); } }
lemma GetKeys(ps: seq<(seq<int>, J)>, k: seq<int>) ensures Get(ps, k).Some? <==> k in Keys(ps) decreases |ps| {
  if |ps| > 0 { GetKeys(ps[1..], k); assert Keys(ps) == [ps[0].0] + Keys(ps[1..]); }
}
lemma GetDistinct(ps: seq<(seq<int>, J)>, j: nat) requires j < |ps| && forall a, b :: 0 <= a < b < |ps| ==> ps[a].0 != ps[b].0 ensures Get(ps, ps[j].0) == Some(ps[j].1) decreases |ps| {
  if j > 0 { assert ps[0].0 != ps[j].0; GetDistinct(ps[1..], j - 1); }
}
lemma NatEq(n: nat) ensures SNatText(n) == NatText(n) decreases n { reveal SNatText(); if n >= 10 { NatEq(n / 10); } }
lemma IntEq(n: int) ensures SInt(n) == IntText(n) { reveal SInt(); if n < 0 { NatEq(-n); } else { NatEq(n); } }
lemma DigEndEq(s: seq<int>, i: nat) requires i <= |s| ensures SDigEnd(s, i) == DigEnd(s, i) decreases |s| - i { if i < |s| && IsDig(s[i]) { DigEndEq(s, i + 1); } }
lemma IsoEq(s: seq<int>) ensures SIsoTs(s) == IsoTs(s) { reveal SIsoTs(); if |s| >= 20 { DigEndEq(s, 20); } }
lemma EscBodyEq(s: seq<int>) ensures SEscBody(s) == EscBody(s) decreases |s| { if |s| > 0 { EscBodyEq(s[1..]); } }
lemma EscEq(s: seq<int>) ensures SEsc(s) == Esc(s) { reveal SEsc(); EscBodyEq(s); }
lemma TxtEq(ps: seq<(seq<int>, J)>, k: seq<int>) ensures STxt(ps, k) == Esc(TextOf(Get(ps, k))) && SVal(ps, k) == Val(Get(ps, k)) {
  GetEq(ps, k); EscEq(TextOf(Get(ps, k)));
}
lemma ChangeEq(c: J) ensures SChangeText(c) == ChangeText(c) {
  reveal SChangeText(); var ps := Obj(c);
  TxtEq(ps, U("agent_did")); TxtEq(ps, U("content_hash")); TxtEq(ps, U("operation")); TxtEq(ps, U("path")); TxtEq(ps, U("previous_hash"));
}
lemma CTEq(cs: seq<J>, j: nat) requires j <= |cs| ensures CTAcc(cs, j, SJoin(cs[..j])) == SJoin(cs) decreases |cs| - j {
  if j < |cs| {
    reveal SJoin(); ChangeEq(cs[j]);
    assert cs[..j + 1][..j] == cs[..j];
    assert SJoin(cs[..j + 1]) == SJoin(cs[..j]) + (if j == 0 then [] else U(", ")) + ChangeText(cs[j]);
    CTEq(cs, j + 1);
  } else { assert cs[..j] == cs; }
}
lemma SubjectEq(e: J) ensures SSubject(Obj(e)) == Subject(e) {
  reveal SSubject(); var ps := Obj(e);
  TxtEq(ps, U("agent_did")); TxtEq(ps, U("delta_id")); TxtEq(ps, U("parent_hash")); TxtEq(ps, U("session_id")); TxtEq(ps, U("timestamp"));
  GetEq(ps, U("changes")); GetEq(ps, U("turn_id")); IntEq(Turn(Get(ps, U("turn_id"))));
  var ch := Get(ps, U("changes")); var cs := if ch.Some? && ch.v.JArr? then ch.v.a else [];
  reveal SJoin(); assert cs[..0] == []; CTEq(cs, 0);
}
lemma BTEq(bs: seq<Brk>, i: nat) requires i <= |bs| ensures |SBreakTexts(bs)| == |bs| && BTAcc(bs, i, SBreakTexts(bs)[..i]) == SBreakTexts(bs) decreases |bs| - i {
  reveal SBreakTexts();
  if i < |bs| { IntEq(bs[i].index); assert U(":") == [58]; assert SBreakTexts(bs)[i] == U("AGT_AUDIT_CHAIN_BREAK:") + IntText(bs[i].index) + [58] + bs[i].reason; assert SBreakTexts(bs)[..i] + [SBreakTexts(bs)[i]] == SBreakTexts(bs)[..i + 1]; BTEq(bs, i + 1); }
  else { assert SBreakTexts(bs)[..i] == SBreakTexts(bs); }
}

// ---- proofs: the lists of rejected fields ----
lemma ExtraIn(at: seq<int>, ps: seq<(seq<int>, J)>, allowed: seq<seq<int>>, j: nat) requires j < |ps| && ps[j].0 !in allowed ensures Dot(at, ps[j].0) in Extra(at, ps, allowed) decreases |ps| {
  if j > 0 { ExtraIn(at, ps[1..], allowed, j - 1); }
}
lemma ExtraNil(at: seq<int>, ps: seq<(seq<int>, J)>, allowed: seq<seq<int>>) ensures Extra(at, ps, allowed) == [] <==> forall j :: 0 <= j < |ps| ==> ps[j].0 in allowed decreases |ps| {
  if |ps| > 0 { ExtraNil(at, ps[1..], allowed); assert forall j :: 1 <= j < |ps| ==> ps[j] == ps[1..][j - 1]; }
}
lemma TopIn(ps: seq<(seq<int>, J)>, j: nat) requires j < |ps| && ps[j].0 != U("entries") && ps[j].0 != U("claimed_root") ensures ps[j].0 in TopExtra(ps) decreases |ps| {
  if j > 0 { TopIn(ps[1..], j - 1); }
}
lemma TopNil(ps: seq<(seq<int>, J)>) ensures TopExtra(ps) == [] <==> forall j :: 0 <= j < |ps| ==> ps[j].0 == U("entries") || ps[j].0 == U("claimed_root") decreases |ps| {
  if |ps| > 0 { TopNil(ps[1..]); assert forall j :: 1 <= j < |ps| ==> ps[j] == ps[1..][j - 1]; }
}
lemma MissingIn(at: seq<int>, ps: seq<(seq<int>, J)>, ks: seq<seq<int>>, k: seq<int>) requires k in ks && k !in Keys(ps) ensures Dot(at, k) + U("(missing)") in Missing(at, ps, ks) decreases |ks| {
  if ks[0] != k { MissingIn(at, ps, ks[1..], k); }
}
lemma MissingNil(at: seq<int>, ps: seq<(seq<int>, J)>, ks: seq<seq<int>>) ensures Missing(at, ps, ks) == [] <==> forall k :: k in ks ==> k in Keys(ps) decreases |ks| {
  if |ks| > 0 { MissingNil(at, ps, ks[1..]); }
}
lemma ERKeep(es: seq<J>, i: nat, acc: seq<seq<int>>, x: seq<int>) requires i <= |es| && x in acc ensures x in ERAcc(es, i, acc) decreases |es| - i {
  if i < |es| { ERKeep(es, i + 1, acc + EntryRej(es[i], i), x); }
}
lemma ERIn(es: seq<J>, i: nat, acc: seq<seq<int>>, j: nat, x: seq<int>) requires i <= j < |es| && x in EntryRej(es[j], j) ensures x in ERAcc(es, i, acc) decreases |es| - i {
  if i < j { ERIn(es, i + 1, acc + EntryRej(es[i], i), j, x); } else { ERKeep(es, i + 1, acc + EntryRej(es[i], i), x); }
}
lemma ERNil(es: seq<J>, i: nat, acc: seq<seq<int>>) requires i <= |es| ensures ERAcc(es, i, acc) == [] <==> acc == [] && forall j :: i <= j < |es| ==> EntryRej(es[j], j) == [] decreases |es| - i {
  if i < |es| { ERNil(es, i + 1, acc + EntryRej(es[i], i)); }
}
function CatOf(at: seq<int>, j: nat): seq<int> { Dot(at, U("changes")) + [91] + NatText(j) + [93] }
lemma CHKeep(at: seq<int>, cs: seq<J>, j: nat, acc: seq<seq<int>>, x: seq<int>) requires j <= |cs| && x in acc ensures x in ChgAcc(at, cs, j, acc) decreases |cs| - j {
  if j < |cs| { CHKeep(at, cs, j + 1, acc + ChgRej(CatOf(at, j), cs[j]), x); }
}
lemma CHIn(at: seq<int>, cs: seq<J>, j: nat, acc: seq<seq<int>>, q: nat, x: seq<int>) requires j <= q < |cs| && x in ChgRej(CatOf(at, q), cs[q]) ensures x in ChgAcc(at, cs, j, acc) decreases |cs| - j {
  if j < q { CHIn(at, cs, j + 1, acc + ChgRej(CatOf(at, j), cs[j]), q, x); } else { CHKeep(at, cs, j + 1, acc + ChgRej(CatOf(at, j), cs[j]), x); }
}
lemma CHNil(at: seq<int>, cs: seq<J>, j: nat, acc: seq<seq<int>>) requires j <= |cs| ensures ChgAcc(at, cs, j, acc) == [] <==> acc == [] && forall q :: j <= q < |cs| ==> ChgRej(CatOf(at, q), cs[q]) == [] decreases |cs| - j {
  if j < |cs| { CHNil(at, cs, j + 1, acc + ChgRej(CatOf(at, j), cs[j])); }
}
lemma ChgRejNil(cat: seq<int>, c: J) ensures ChgRej(cat, c) == [] <==> SChangeOk(c) {
  reveal SChangeOk(), SChgOk();
  if c.JObj? {
    ExtraNil(cat, c.o, CKEYS); MissingNil(cat, c.o, CKEYS);
    forall k ensures Get(c.o, k).Some? <==> k in Keys(c.o) { GetKeys(c.o, k); }
    forall k ensures SGet(c.o, k) == Get(c.o, k) { GetEq(c.o, k); }
  }
}
lemma EntryRejNil(e: J, i: nat) ensures EntryRej(e, i) == [] <==> SEntryOk(e) {
  reveal SEntryOk(), SFieldOk();
  if e.JObj? {
    var at := At(i);
    ExtraNil(at, e.o, TOP); MissingNil(at, e.o, TOP);
    forall k ensures Get(e.o, k).Some? <==> k in Keys(e.o) { GetKeys(e.o, k); }
    forall k ensures SGet(e.o, k) == Get(e.o, k) { GetEq(e.o, k); }
    var g := Get(e.o, U("timestamp")); if g.Some? && g.v.JStr? { IsoEq(g.v.s); }
    reveal SHex64();
    var ch := Get(e.o, U("changes"));
    if ch.Some? && ch.v.JArr? {
      CHNil(at, ch.v.a, 0, []);
      forall q | 0 <= q < |ch.v.a| ensures ChgRej(CatOf(at, q), ch.v.a[q]) == [] <==> SChangeOk(ch.v.a[q]) { ChgRejNil(CatOf(at, q), ch.v.a[q]); }
      assert (forall c :: c in ch.v.a ==> SChangeOk(c)) <==> forall q :: 0 <= q < |ch.v.a| ==> SChangeOk(ch.v.a[q]);
    }
  }
}

// ---- proofs: the hashability walk counts every value once ----
ghost predicate Clean(v: J, d: int) decreases v {
  d <= MAX_DEPTH && (v.JNum? ==> !Unsafe(v.r)) && (v.JArr? ==> forall i :: 0 <= i < |v.a| ==> Clean(v.a[i], d + 1))
  && (v.JObj? ==> forall i :: 0 <= i < |v.o| ==> Clean(v.o[i].1, d + 1))
}
lemma SumSplit(p: J, lo: nat, mid: nat, hi: nat) requires p.JArr? && lo <= mid <= hi <= |p.a| ensures SCountA(p, lo, hi) == SCountA(p, lo, mid) + SCountA(p, mid, hi) decreases mid - lo {
  if lo < mid { SumSplit(p, lo + 1, mid, hi); }
}
lemma DropSum(p: J, ps: seq<(seq<int>, J)>, m: nat) requires p.JObj? && (forall q :: q in ps ==> q in p.o) && m < |ps|
  ensures (forall q :: q in Drop(ps, m) ==> q in p.o) && SCountP(p, ps) == SCount(ps[m].1) + SCountP(p, Drop(ps, m)) decreases m {
  assert forall q :: q in Drop(ps, m) ==> q in ps;
  if m == 0 { assert Drop(ps, 0) == ps[1..]; } else {
    DropSum(p, ps[1..], m - 1);
    assert Drop(ps, m) == [ps[0]] + Drop(ps[1..], m - 1);
    assert Drop(ps, m)[1..] == Drop(ps[1..], m - 1);
  }
}
lemma WalkL(v: J, path: seq<int>, d: int, n: int) requires Clean(v, d)
  ensures (Walk(v, path, d, n).0.NoRef? <==> n + SCount(v) <= MAX_VALUES) && (Walk(v, path, d, n).0.NoRef? ==> Walk(v, path, d, n).1 == n + SCount(v)) decreases v, 2 {
  reveal SCount();
  if n + 1 <= MAX_VALUES {
    match v
    case JArr(a) => WalkArrL(v, a, 0, |a|, path, d + 1, (NoRef, n + 1));
    case JObj(ps) => WalkObjL(v, ps, path, d + 1, (NoRef, n + 1));
    case _ =>
  }
}
lemma WalkArrL(parent: J, a: seq<J>, lo: nat, hi: nat, path: seq<int>, d: int, w: (MRef, int))
  requires parent == JArr(a) && lo <= hi <= |a| && (forall i :: lo <= i < hi ==> Clean(a[i], d)) && w.0.NoRef? && w.1 <= MAX_VALUES
  ensures var r := WalkArr(parent, a, lo, hi, path, d, w); (r.0.NoRef? <==> w.1 + SCountA(parent, lo, hi) <= MAX_VALUES) && (r.0.NoRef? ==> r.1 == w.1 + SCountA(parent, lo, hi))
  decreases parent, 1, hi - lo {
  if lo == hi {
  } else if hi - lo == 1 {
    WalkL(a[lo], path + [91] + NatText(lo) + [93], d, w.1);
  } else {
    var mid := (lo + hi) / 2;
    WalkArrL(parent, a, lo, mid, path, d, w);
    SumSplit(parent, lo, mid, hi);
    var inner := WalkArr(parent, a, lo, mid, path, d, w);
    if inner.0.NoRef? { WalkArrL(parent, a, mid, hi, path, d, inner); }
  }
}
lemma WalkObjL(parent: J, ps: seq<(seq<int>, J)>, path: seq<int>, d: int, w: (MRef, int))
  requires parent.JObj? && (forall q :: q in ps ==> q in parent.o) && (forall q :: q in ps ==> Clean(q.1, d)) && w.0.NoRef? && w.1 <= MAX_VALUES
  ensures var r := WalkObj(parent, ps, path, d, w); (r.0.NoRef? <==> w.1 + SCountP(parent, ps) <= MAX_VALUES) && (r.0.NoRef? ==> r.1 == w.1 + SCountP(parent, ps))
  decreases parent, 1, |ps| {
  if |ps| > 0 {
    var m := MinIdx(ps);
    assert ps[m] in parent.o;
    WalkL(ps[m].1, path + [46] + ps[m].0, d, w.1);
    DropSum(parent, ps, m);
    var inner := Walk(ps[m].1, path + [46] + ps[m].0, d, w.1);
    assert forall q :: q in Drop(ps, m) ==> q in ps;
    if inner.0.NoRef? { WalkObjL(parent, Drop(ps, m), path, d, inner); }
  }
}
lemma ValidClean(pp: Opt) requires SValid(pp) && pp.Some? && SDistinct(pp.v) ensures Clean(JObj(SPs(pp)), 1) {
  reveal SValid(), SObj(), SPs(), SDistinct(), SEntriesArr(), SEs();
  var ps := pp.v.o;
  forall j | 0 <= j < |ps| ensures Clean(ps[j].1, 2) {
    GetDistinct(ps, j); GetEq(ps, ps[j].0);
    if ps[j].0 == U("entries") {
      assert SGet(SPs(pp), U("entries")) == Some(ps[j].1);
      var es := ps[j].1.a; assert es == SEs(pp);
      forall i | 0 <= i < |es| ensures Clean(es[i], 3) {
        var e := es[i];
        assert SEntryOk(e); reveal SEntryOk(), SFieldOk(), SChangeOk(), SChgOk();
        assert SDistinct(ps[j].1); assert SDistinct(e);
        forall q | 0 <= q < |e.o| ensures Clean(e.o[q].1, 4) {
          GetDistinct(e.o, q); GetEq(e.o, e.o[q].0);
          var k := e.o[q].0;
          if k == U("changes") {
            var cs := e.o[q].1.a;
            forall t | 0 <= t < |cs| ensures Clean(cs[t], 5) {
              var c := cs[t]; assert c in cs; assert SChangeOk(c);
              forall z | 0 <= z < |c.o| ensures Clean(c.o[z].1, 6) {
                assert SDistinct(e.o[q].1); assert SDistinct(c);
                GetDistinct(c.o, z); GetEq(c.o, c.o[z].0);
                assert c.o[z].0 in SCK;
              }
            }
          } else { assert k in SFIELDS; }
        }
      }
    }
  }
}

// ---- proofs: the chain walk ----
function Prev(es: seq<J>, i: nat): J requires i <= |es| { if i == 0 then JNull else DhJ(es[i - 1]) }
function ChainFrom(es: seq<J>, i: nat, H: seq<int> -> seq<int>): seq<Brk> requires i <= |es| decreases |es| - i {
  if i == |es| then [] else Step(es[i], i, Prev(es, i), H) + ChainFrom(es, i + 1, H)
}
lemma ChainEq(es: seq<J>, i: nat, H: seq<int> -> seq<int>, acc: seq<Brk>) requires i <= |es| ensures ChainAcc(es, i, Prev(es, i), H, acc) == acc + ChainFrom(es, i, H) decreases |es| - i {
  if i < |es| { ChainEq(es, i + 1, H, acc + Step(es[i], i, Prev(es, i), H)); }
}
lemma ChainFacts(es: seq<J>, i: nat, H: seq<int> -> seq<int>) requires i <= |es|
  ensures forall b :: b in ChainFrom(es, i, H) ==> i <= b.index < |es| && (b.reason == HASH || b.reason == CHAIN)
  ensures forall j :: i <= j < |es| ==> (Brk(j, HASH) in ChainFrom(es, i, H) <==> JStr(H(Subject(es[j]))) != DhJ(es[j]))
  ensures forall j :: i <= j < |es| ==> (Brk(j, CHAIN) in ChainFrom(es, i, H) <==> PhJ(es[j]) != Prev(es, j))
  ensures var c := ChainFrom(es, i, H); forall a, b :: 0 <= a < b < |c| ==> c[a].index < c[b].index || (c[a].index == c[b].index && c[a].reason == HASH && c[b].reason == CHAIN)
  decreases |es| - i {
  if i < |es| {
    ChainFacts(es, i + 1, H);
    var s := Step(es[i], i, Prev(es, i), H); var rest := ChainFrom(es, i + 1, H); var c := s + rest;
    assert HASH != CHAIN;
    forall a, b | 0 <= a < b < |c| ensures c[a].index < c[b].index || (c[a].index == c[b].index && c[a].reason == HASH && c[b].reason == CHAIN) {
      if b < |s| { } else if a < |s| { assert c[b] == rest[b - |s|]; assert c[b] in rest; } else { assert c[a] == rest[a - |s|] && c[b] == rest[b - |s|]; }
    }
  }
}

// ---- proofs: facts about Compute ----
lemma Basics(pp: Opt)
  ensures SObj(pp) == (pp.Some? && pp.v.JObj?) && SPs(pp) == (if pp.Some? && pp.v.JObj? then pp.v.o else [])
  ensures var g := Get(SPs(pp), U("entries")); SEntriesArr(pp) == (g.Some? && g.v.JArr?) && SEs(pp) == (if g.Some? && g.v.JArr? then g.v.a else [])
  ensures forall i :: SEo(pp, i) == (if 0 <= i < |SEs(pp)| && SEs(pp)[i].JObj? then SEs(pp)[i].o else [])
  ensures var c := Get(SPs(pp), U("claimed_root")); SGet(SPs(pp), U("claimed_root")) == c && SClaimStr(pp) == (c.Some? && c.v.JStr?) && SClaim(pp) == (if c.Some? && c.v.JStr? then c.v.s else [])
  ensures forall i: nat :: SAt(i) == At(i)
  ensures forall a, k :: SDot(a, k) == Dot(a, k)
{
  reveal SObj(), SPs(), SEntriesArr(), SEs(), SEo(), SClaimStr(), SClaim(), SAt(), SDot();
  GetEq(SPs(pp), U("entries")); GetEq(SPs(pp), U("claimed_root"));
  forall i: nat ensures SAt(i) == At(i) { NatEq(i); }
}
lemma CatEq(i: nat, j: nat) ensures SCat(i, j) == CatOf(At(i), j) { reveal SCat(), SAt(); NatEq(i); NatEq(j); }
lemma RejTop(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); !SObj(pp) ==> o.rejected_fields == [U("policy_parameters(wrong_type)"), U("entries")]
  ensures var o := Compute(pp, H); SObj(pp) && !SEntriesArr(pp) ==> U("entries") in o.rejected_fields
  ensures var o := Compute(pp, H); forall j :: 0 <= j < |SPs(pp)| && SPs(pp)[j].0 != U("entries") && SPs(pp)[j].0 != U("claimed_root") ==> SPs(pp)[j].0 in o.rejected_fields
  ensures var o := Compute(pp, H); SGet(SPs(pp), U("claimed_root")).Some? && SGet(SPs(pp), U("claimed_root")).v != JNull && !SGet(SPs(pp), U("claimed_root")).v.JStr? ==> U("claimed_root") in o.rejected_fields
{
  reveal Compute(); Basics(pp);
  var ps := SPs(pp);
  forall j | 0 <= j < |ps| && ps[j].0 != U("entries") && ps[j].0 != U("claimed_root") ensures ps[j].0 in RejFields(pp) { TopIn(ps, j); }
}
lemma RejEntries(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); forall i :: 0 <= i < |SEs(pp)| && !SEs(pp)[i].JObj? ==> SAt(i) in o.rejected_fields
  ensures var o := Compute(pp, H); forall i, j :: 0 <= i < |SEs(pp)| && 0 <= j < |SEo(pp, i)| && SEo(pp, i)[j].0 !in STOP ==> SDot(SAt(i), SEo(pp, i)[j].0) in o.rejected_fields
  ensures var o := Compute(pp, H); forall i, k :: 0 <= i < |SEs(pp)| && SEs(pp)[i].JObj? && k in STOP ==> (SGet(SEo(pp, i), k).None? ==> SDot(SAt(i), k) + U("(missing)") in o.rejected_fields) && (k in SFIELDS && SGet(SEo(pp, i), k).Some? && !SFieldOk(k, SGet(SEo(pp, i), k).v) ==> SDot(SAt(i), k) in o.rejected_fields)
  ensures var o := Compute(pp, H); forall i :: 0 <= i < |SEs(pp)| && SGet(SEo(pp, i), U("changes")).Some? && !SGet(SEo(pp, i), U("changes")).v.JArr? ==> SDot(SAt(i), U("changes")) in o.rejected_fields
  ensures var o := Compute(pp, H); forall i, j :: 0 <= i < |SEs(pp)| && 0 <= j < |SChg(pp, i)| && !SChg(pp, i)[j].JObj? ==> SCat(i, j) in o.rejected_fields
  ensures var o := Compute(pp, H); forall i, j, q :: 0 <= i < |SEs(pp)| && 0 <= j < |SChg(pp, i)| && SChg(pp, i)[j].JObj? && 0 <= q < |SChg(pp, i)[j].o| && SChg(pp, i)[j].o[q].0 !in SCK ==> SDot(SCat(i, j), SChg(pp, i)[j].o[q].0) in o.rejected_fields
  ensures var o := Compute(pp, H); forall i, j, k :: 0 <= i < |SEs(pp)| && 0 <= j < |SChg(pp, i)| && SChg(pp, i)[j].JObj? && k in SCK ==> (SGet(SChg(pp, i)[j].o, k).None? ==> SDot(SCat(i, j), k) + U("(missing)") in o.rejected_fields) && (SGet(SChg(pp, i)[j].o, k).Some? && !SChgOk(k, SGet(SChg(pp, i)[j].o, k).v) ==> SDot(SCat(i, j), k) in o.rejected_fields)
{
  reveal Compute(); Basics(pp);
  var es := SEs(pp);
  if SEntriesArr(pp) {
    assert RejFields(pp) == (if pp.Some? && pp.v.JObj? then [] else [U("policy_parameters(wrong_type)")]) + (if Walk(JObj(SPs(pp)), U("pp"), 1, 0).0.ARef? then [Walk(JObj(SPs(pp)), U("pp"), 1, 0).0.t] else []) + TopExtra(SPs(pp))
      + (var cr := Get(SPs(pp), U("claimed_root")); if cr.Some? && cr.v != JNull && !cr.v.JStr? then [U("claimed_root")] else []) + ERAcc(es, 0, []);
    forall i, x | 0 <= i < |es| && x in EntryRej(es[i], i) ensures x in RejFields(pp) { ERIn(es, 0, [], i, x); }
    forall i | 0 <= i < |es| && es[i].JObj? ensures forall k :: SGet(es[i].o, k) == Get(es[i].o, k) && (Get(es[i].o, k).Some? <==> k in Keys(es[i].o)) {
      forall k ensures SGet(es[i].o, k) == Get(es[i].o, k) && (Get(es[i].o, k).Some? <==> k in Keys(es[i].o)) { GetEq(es[i].o, k); GetKeys(es[i].o, k); }
    }
    forall i, j | 0 <= i < |es| && 0 <= j < |SEo(pp, i)| && SEo(pp, i)[j].0 !in STOP ensures Dot(At(i), SEo(pp, i)[j].0) in EntryRej(es[i], i) { ExtraIn(At(i), es[i].o, TOP, j); }
    forall i, k | 0 <= i < |es| && es[i].JObj? && k in STOP && Get(es[i].o, k).None? ensures Dot(At(i), k) + U("(missing)") in EntryRej(es[i], i) { MissingIn(At(i), es[i].o, TOP, k); }
    forall i, k | 0 <= i < |es| && es[i].JObj? && k in SFIELDS && Get(es[i].o, k).Some? && !SFieldOk(k, Get(es[i].o, k).v) ensures Dot(At(i), k) in EntryRej(es[i], i) {
      reveal SFieldOk(), SHex64(); var g := Get(es[i].o, k); if g.v.JStr? { IsoEq(g.v.s); }
    }
    forall i | 0 <= i < |es| && es[i].JObj? ensures SChg(pp, i) == (var g := Get(es[i].o, U("changes")); if g.Some? && g.v.JArr? then g.v.a else []) { reveal SChg(); }
    forall i, j, x | 0 <= i < |es| && es[i].JObj? && 0 <= j < |SChg(pp, i)| && x in ChgRej(CatOf(At(i), j), SChg(pp, i)[j]) ensures x in EntryRej(es[i], i) {
      CHIn(At(i), SChg(pp, i), 0, [], j, x);
    }
    forall i, j | 0 <= i < |es| && 0 <= j < |SChg(pp, i)| ensures es[i].JObj? && SCat(i, j) == CatOf(At(i), j) { reveal SChg(), SGet(); CatEq(i, j); }
    forall i, j | 0 <= i < |es| && 0 <= j < |SChg(pp, i)| && SChg(pp, i)[j].JObj? ensures forall k :: SGet(SChg(pp, i)[j].o, k) == Get(SChg(pp, i)[j].o, k) && (Get(SChg(pp, i)[j].o, k).Some? <==> k in Keys(SChg(pp, i)[j].o)) {
      forall k ensures SGet(SChg(pp, i)[j].o, k) == Get(SChg(pp, i)[j].o, k) && (Get(SChg(pp, i)[j].o, k).Some? <==> k in Keys(SChg(pp, i)[j].o)) { GetEq(SChg(pp, i)[j].o, k); GetKeys(SChg(pp, i)[j].o, k); }
    }
    forall i, j, q | 0 <= i < |es| && 0 <= j < |SChg(pp, i)| && SChg(pp, i)[j].JObj? && 0 <= q < |SChg(pp, i)[j].o| && SChg(pp, i)[j].o[q].0 !in SCK
      ensures Dot(CatOf(At(i), j), SChg(pp, i)[j].o[q].0) in ChgRej(CatOf(At(i), j), SChg(pp, i)[j]) { ExtraIn(CatOf(At(i), j), SChg(pp, i)[j].o, CKEYS, q); }
    forall i, j, k | 0 <= i < |es| && 0 <= j < |SChg(pp, i)| && SChg(pp, i)[j].JObj? && k in SCK && Get(SChg(pp, i)[j].o, k).None?
      ensures Dot(CatOf(At(i), j), k) + U("(missing)") in ChgRej(CatOf(At(i), j), SChg(pp, i)[j]) { MissingIn(CatOf(At(i), j), SChg(pp, i)[j].o, CKEYS, k); }
    forall i, j, k | 0 <= i < |es| && 0 <= j < |SChg(pp, i)| && SChg(pp, i)[j].JObj? && k in SCK && Get(SChg(pp, i)[j].o, k).Some? && !SChgOk(k, Get(SChg(pp, i)[j].o, k).v)
      ensures Dot(CatOf(At(i), j), k) in ChgRej(CatOf(At(i), j), SChg(pp, i)[j]) { reveal SChgOk(); }
    forall i | 0 <= i < |es| && es[i].JObj? && Get(es[i].o, U("changes")).Some? && !Get(es[i].o, U("changes")).v.JArr? ensures Dot(At(i), U("changes")) in EntryRej(es[i], i) { }
    forall i | 0 <= i < |es| && !es[i].JObj? ensures SGet(SEo(pp, i), U("changes")).None? { reveal SGet(); }
    forall i, j | 0 <= i < |es| && 0 <= j < |SChg(pp, i)| && !SChg(pp, i)[j].JObj? ensures CatOf(At(i), j) in ChgRej(CatOf(At(i), j), SChg(pp, i)[j]) { }
  } else { reveal SEs(); }
}
lemma LowerEq(s: seq<int>) ensures SLower(s) == Lower(s) { reveal SLower(); }
lemma StripEq(s: seq<int>) ensures SStrip(s) == Strip(s) { reveal SStrip(); }
lemma Valid7(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); (pp.Some? ==> SDistinct(pp.v)) ==> (o.rejected <==> !(SValid(pp) && SCount(JObj(SPs(pp))) <= 199000))
{
  reveal Compute(); Basics(pp);
  var ps := SPs(pp); var g := Get(ps, U("entries"));
  TopNil(ps);
  if g.Some? && g.v.JArr? {
    ERNil(g.v.a, 0, []);
    forall i | 0 <= i < |g.v.a| ensures EntryRej(g.v.a[i], i) == [] <==> SEntryOk(g.v.a[i]) { EntryRejNil(g.v.a[i], i); }
  }
  var wc := (pp.Some? ==> SDistinct(pp.v));
  if wc && SValid(pp) {
    reveal SValid(); ValidClean(pp); WalkL(JObj(ps), U("pp"), 1, 0);
  }
  if RejFields(pp) == [] { reveal SValid(); }
  if !SValid(pp) { reveal SValid(); }
}
// The valid branch of Compute, spelled out.
lemma CV(pp: Opt, H: seq<int> -> seq<int>) requires RejFields(pp) == []
  ensures pp.Some? && pp.v.JObj? && Get(pp.v.o, U("entries")).Some? && Get(pp.v.o, U("entries")).v.JArr?
  ensures var es := Get(pp.v.o, U("entries")).v.a; var o := Compute(pp, H); var b := ChainAcc(es, 0, JNull, H, []); var cr := Get(pp.v.o, U("claimed_root"));
    o.entry_count == |es| && o.breaks == b && o.chain_intact == (|es| > 0 && b == []) && o.first_break == (if b == [] then NoInt else AInt(b[0].index)) && !o.rejected && o.rejected_fields == [] && o.sig == SIG
    && o.root == (if |es| > 0 then AText(H(Subject(es[|es| - 1]))) else NoText)
    && o.rmatch == (if cr.Some? && cr.v.JStr? then ABool(o.root.AText? && Lower(Strip(cr.v.s)) == o.root.t) else NoBool)
    && o.issues == (if |es| == 0 then [EMPTY] else if o.chain_intact then [] else BTAcc(b, 0, [])) + (if o.rmatch == ABool(false) then [MISMATCH] else [])
{ reveal Compute(); }
lemma CR(pp: Opt, H: seq<int> -> seq<int>) requires RejFields(pp) != []
  ensures Compute(pp, H) == Out(0, false, NoInt, [], NoText, NoBool, SIG, true, RejFields(pp), [REJ]) { reveal Compute(); }
lemma Shape1(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); (o.rejected <==> |o.rejected_fields| > 0) && (o.rejected ==> o.entry_count == 0 && !o.chain_intact && o.breaks == [] && o.root == NoText && o.rmatch == NoBool && o.issues == [U("AGT_AUDIT_INPUT_REJECTED_SCHEMA")])
  ensures var o := Compute(pp, H); o.first_break == (if o.breaks == [] then NoInt else AInt(o.breaks[0].index)) && (o.chain_intact <==> o.entry_count > 0 && o.breaks == []) && o.sig == U("no_keyed_signature_field_in_pinned_schema")
  ensures var o := Compute(pp, H); !o.rejected ==> o.entry_count == |SEs(pp)|
{
  Basics(pp);
  if RejFields(pp) == [] { CV(pp, H); } else { CR(pp, H); }
}
lemma EntryFacts(pp: Opt) requires RejFields(pp) == [] && pp.Some? && pp.v.JObj? && Get(pp.v.o, U("entries")).Some? && Get(pp.v.o, U("entries")).v.JArr?
  ensures var es := Get(pp.v.o, U("entries")).v.a; es == SEs(pp) && forall i :: 0 <= i < |es| ==> SSubject(SEo(pp, i)) == Subject(es[i]) && DhJ(es[i]) == JStr(SDH(pp, i)) && PhJ(es[i]) == SPH(pp, i)
{
  Basics(pp); var es := SEs(pp);
  ERNil(es, 0, []);
  forall i | 0 <= i < |es| ensures SSubject(SEo(pp, i)) == Subject(es[i]) && DhJ(es[i]) == JStr(SDH(pp, i)) && PhJ(es[i]) == SPH(pp, i) {
    EntryRejNil(es[i], i);
    SubjectEq(es[i]); reveal SEntryOk(), SFieldOk(), SDH(), SPH();
    GetEq(es[i].o, U("delta_hash")); GetEq(es[i].o, U("parent_hash"));
    assert U("delta_hash") in SFIELDS;
  }
}
lemma Shape2(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); !o.rejected ==> forall i :: 0 <= i < o.entry_count ==> (Brk(i, U("HASH_MISMATCH")) in o.breaks <==> H(SSubject(SEo(pp, i))) != SDH(pp, i))
  ensures var o := Compute(pp, H); !o.rejected ==> forall i :: 0 <= i < o.entry_count ==> (Brk(i, U("CHAIN_BROKEN")) in o.breaks <==> SPH(pp, i) != (if i == 0 then JNull else JStr(SDH(pp, i - 1))))
  ensures var o := Compute(pp, H); forall a :: 0 <= a < |o.breaks| ==> 0 <= o.breaks[a].index < o.entry_count && (o.breaks[a].reason == U("HASH_MISMATCH") || o.breaks[a].reason == U("CHAIN_BROKEN"))
  ensures var o := Compute(pp, H); forall a, b :: 0 <= a < b < |o.breaks| ==> o.breaks[a].index < o.breaks[b].index || (o.breaks[a].index == o.breaks[b].index && o.breaks[a].reason == U("HASH_MISMATCH") && o.breaks[b].reason == U("CHAIN_BROKEN"))
{
  if RejFields(pp) == [] {
    CV(pp, H); EntryFacts(pp);
    var es := Get(pp.v.o, U("entries")).v.a;
    ChainEq(es, 0, H, []); ChainFacts(es, 0, H);
  } else { CR(pp, H); }
}
lemma Shape3(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); o.root == (if o.rejected || o.entry_count == 0 then NoText else AText(H(SSubject(SEo(pp, o.entry_count - 1)))))
  ensures var o := Compute(pp, H); o.rmatch == (if o.rejected || !SClaimStr(pp) then NoBool else ABool(o.root.AText? && SLower(SStrip(SClaim(pp))) == o.root.t))
  ensures var o := Compute(pp, H); !o.rejected ==> o.issues == (if o.entry_count == 0 then [U("AGT_AUDIT_EMPTY_CHAIN")] else if o.chain_intact then [] else SBreakTexts(o.breaks)) + (if o.rmatch == ABool(false) then [U("AGT_AUDIT_CLAIMED_ROOT_MISMATCH")] else [])
{
  Basics(pp);
  if RejFields(pp) == [] {
    CV(pp, H); EntryFacts(pp);
    var es := Get(pp.v.o, U("entries")).v.a;
    var breaks := ChainAcc(es, 0, JNull, H, []);
    BTEq(breaks, 0); assert SBreakTexts(breaks)[..0] == [];
    var cr := Get(pp.v.o, U("claimed_root"));
    if cr.Some? && cr.v.JStr? { LowerEq(Strip(cr.v.s)); StripEq(cr.v.s); }
  } else { CR(pp, H); }
}

// ---- the twin ----
method TwinCompute(pp: Opt, H: seq<int> -> seq<int>) returns (o: Out)
  ensures o.rejected <==> |o.rejected_fields| > 0
  ensures o.rejected ==> o.entry_count == 0 && !o.chain_intact && o.breaks == [] && o.root == NoText && o.rmatch == NoBool && o.issues == [U("AGT_AUDIT_INPUT_REJECTED_SCHEMA")]
  ensures o.first_break == (if o.breaks == [] then NoInt else AInt(o.breaks[0].index))
  ensures o.chain_intact <==> o.entry_count > 0 && o.breaks == []
  ensures o.sig == U("no_keyed_signature_field_in_pinned_schema")
  ensures !SObj(pp) ==> o.rejected_fields == [U("policy_parameters(wrong_type)"), U("entries")]
  ensures (pp.Some? ==> SDistinct(pp.v)) ==> (o.rejected <==> !(SValid(pp) && SCount(JObj(SPs(pp))) <= 199000))
  ensures SObj(pp) && !SEntriesArr(pp) ==> U("entries") in o.rejected_fields
  ensures forall j :: 0 <= j < |SPs(pp)| && SPs(pp)[j].0 != U("entries") && SPs(pp)[j].0 != U("claimed_root") ==> SPs(pp)[j].0 in o.rejected_fields
  ensures SGet(SPs(pp), U("claimed_root")).Some? && SGet(SPs(pp), U("claimed_root")).v != JNull && !SGet(SPs(pp), U("claimed_root")).v.JStr? ==> U("claimed_root") in o.rejected_fields
  ensures forall i :: 0 <= i < |SEs(pp)| && !SEs(pp)[i].JObj? ==> SAt(i) in o.rejected_fields
  ensures forall i, j :: 0 <= i < |SEs(pp)| && 0 <= j < |SEo(pp, i)| && SEo(pp, i)[j].0 !in STOP ==> SDot(SAt(i), SEo(pp, i)[j].0) in o.rejected_fields
  ensures forall i, k :: 0 <= i < |SEs(pp)| && SEs(pp)[i].JObj? && k in STOP ==> (SGet(SEo(pp, i), k).None? ==> SDot(SAt(i), k) + U("(missing)") in o.rejected_fields) && (k in SFIELDS && SGet(SEo(pp, i), k).Some? && !SFieldOk(k, SGet(SEo(pp, i), k).v) ==> SDot(SAt(i), k) in o.rejected_fields)
  ensures forall i :: 0 <= i < |SEs(pp)| && SGet(SEo(pp, i), U("changes")).Some? && !SGet(SEo(pp, i), U("changes")).v.JArr? ==> SDot(SAt(i), U("changes")) in o.rejected_fields
  ensures forall i, j :: 0 <= i < |SEs(pp)| && 0 <= j < |SChg(pp, i)| && !SChg(pp, i)[j].JObj? ==> SCat(i, j) in o.rejected_fields
  ensures forall i, j, q :: 0 <= i < |SEs(pp)| && 0 <= j < |SChg(pp, i)| && SChg(pp, i)[j].JObj? && 0 <= q < |SChg(pp, i)[j].o| && SChg(pp, i)[j].o[q].0 !in SCK ==> SDot(SCat(i, j), SChg(pp, i)[j].o[q].0) in o.rejected_fields
  ensures forall i, j, k :: 0 <= i < |SEs(pp)| && 0 <= j < |SChg(pp, i)| && SChg(pp, i)[j].JObj? && k in SCK ==> (SGet(SChg(pp, i)[j].o, k).None? ==> SDot(SCat(i, j), k) + U("(missing)") in o.rejected_fields) && (SGet(SChg(pp, i)[j].o, k).Some? && !SChgOk(k, SGet(SChg(pp, i)[j].o, k).v) ==> SDot(SCat(i, j), k) in o.rejected_fields)
  ensures !o.rejected ==> o.entry_count == |SEs(pp)|
  ensures !o.rejected ==> forall i :: 0 <= i < o.entry_count ==> (Brk(i, U("HASH_MISMATCH")) in o.breaks <==> H(SSubject(SEo(pp, i))) != SDH(pp, i))
  ensures !o.rejected ==> forall i :: 0 <= i < o.entry_count ==> (Brk(i, U("CHAIN_BROKEN")) in o.breaks <==> SPH(pp, i) != (if i == 0 then JNull else JStr(SDH(pp, i - 1))))
  ensures forall a :: 0 <= a < |o.breaks| ==> 0 <= o.breaks[a].index < o.entry_count && (o.breaks[a].reason == U("HASH_MISMATCH") || o.breaks[a].reason == U("CHAIN_BROKEN"))
  ensures forall a, b :: 0 <= a < b < |o.breaks| ==> o.breaks[a].index < o.breaks[b].index || (o.breaks[a].index == o.breaks[b].index && o.breaks[a].reason == U("HASH_MISMATCH") && o.breaks[b].reason == U("CHAIN_BROKEN"))
  ensures o.root == (if o.rejected || o.entry_count == 0 then NoText else AText(H(SSubject(SEo(pp, o.entry_count - 1)))))
  ensures o.rmatch == (if o.rejected || !SClaimStr(pp) then NoBool else ABool(o.root.AText? && SLower(SStrip(SClaim(pp))) == o.root.t))
  ensures !o.rejected ==> o.issues == (if o.entry_count == 0 then [U("AGT_AUDIT_EMPTY_CHAIN")] else if o.chain_intact then [] else SBreakTexts(o.breaks)) + (if o.rmatch == ABool(false) then [U("AGT_AUDIT_CLAIMED_ROOT_MISMATCH")] else [])
{
  Shape1(pp, H); Shape2(pp, H); Shape3(pp, H); RejTop(pp, H); RejEntries(pp, H); Valid7(pp, H);
  o := Compute(pp, H);
}

method TwinComputeFull(pp: Opt, H: seq<int> -> seq<int>) returns (o: Out)
{
  o := TwinCompute(pp, H);
}

method AssertSpec(pp: Opt, H: seq<int> -> seq<int>)
{
  var o := TwinCompute(pp, H);
  assert o.rejected <==> |o.rejected_fields| > 0;
  assert o.rejected ==> o.entry_count == 0 && !o.chain_intact && o.breaks == [] && o.root == NoText && o.rmatch == NoBool && o.issues == [U("AGT_AUDIT_INPUT_REJECTED_SCHEMA")];
  assert o.first_break == (if o.breaks == [] then NoInt else AInt(o.breaks[0].index));
  assert o.chain_intact <==> o.entry_count > 0 && o.breaks == [];
  assert o.sig == U("no_keyed_signature_field_in_pinned_schema");
  assert !SObj(pp) ==> o.rejected_fields == [U("policy_parameters(wrong_type)"), U("entries")];
  assert (pp.Some? ==> SDistinct(pp.v)) ==> (o.rejected <==> !(SValid(pp) && SCount(JObj(SPs(pp))) <= 199000));
  assert SObj(pp) && !SEntriesArr(pp) ==> U("entries") in o.rejected_fields;
  assert forall j :: 0 <= j < |SPs(pp)| && SPs(pp)[j].0 != U("entries") && SPs(pp)[j].0 != U("claimed_root") ==> SPs(pp)[j].0 in o.rejected_fields;
  assert SGet(SPs(pp), U("claimed_root")).Some? && SGet(SPs(pp), U("claimed_root")).v != JNull && !SGet(SPs(pp), U("claimed_root")).v.JStr? ==> U("claimed_root") in o.rejected_fields;
  assert forall i :: 0 <= i < |SEs(pp)| && !SEs(pp)[i].JObj? ==> SAt(i) in o.rejected_fields;
  assert forall i, j :: 0 <= i < |SEs(pp)| && 0 <= j < |SEo(pp, i)| && SEo(pp, i)[j].0 !in STOP ==> SDot(SAt(i), SEo(pp, i)[j].0) in o.rejected_fields;
  assert forall i, k :: 0 <= i < |SEs(pp)| && SEs(pp)[i].JObj? && k in STOP ==> (SGet(SEo(pp, i), k).None? ==> SDot(SAt(i), k) + U("(missing)") in o.rejected_fields) && (k in SFIELDS && SGet(SEo(pp, i), k).Some? && !SFieldOk(k, SGet(SEo(pp, i), k).v) ==> SDot(SAt(i), k) in o.rejected_fields);
  assert forall i :: 0 <= i < |SEs(pp)| && SGet(SEo(pp, i), U("changes")).Some? && !SGet(SEo(pp, i), U("changes")).v.JArr? ==> SDot(SAt(i), U("changes")) in o.rejected_fields;
  assert forall i, j :: 0 <= i < |SEs(pp)| && 0 <= j < |SChg(pp, i)| && !SChg(pp, i)[j].JObj? ==> SCat(i, j) in o.rejected_fields;
  assert forall i, j, q :: 0 <= i < |SEs(pp)| && 0 <= j < |SChg(pp, i)| && SChg(pp, i)[j].JObj? && 0 <= q < |SChg(pp, i)[j].o| && SChg(pp, i)[j].o[q].0 !in SCK ==> SDot(SCat(i, j), SChg(pp, i)[j].o[q].0) in o.rejected_fields;
  assert forall i, j, k :: 0 <= i < |SEs(pp)| && 0 <= j < |SChg(pp, i)| && SChg(pp, i)[j].JObj? && k in SCK ==> (SGet(SChg(pp, i)[j].o, k).None? ==> SDot(SCat(i, j), k) + U("(missing)") in o.rejected_fields) && (SGet(SChg(pp, i)[j].o, k).Some? && !SChgOk(k, SGet(SChg(pp, i)[j].o, k).v) ==> SDot(SCat(i, j), k) in o.rejected_fields);
  assert !o.rejected ==> o.entry_count == |SEs(pp)|;
  assert !o.rejected ==> forall i :: 0 <= i < o.entry_count ==> (Brk(i, U("HASH_MISMATCH")) in o.breaks <==> H(SSubject(SEo(pp, i))) != SDH(pp, i));
  assert !o.rejected ==> forall i :: 0 <= i < o.entry_count ==> (Brk(i, U("CHAIN_BROKEN")) in o.breaks <==> SPH(pp, i) != (if i == 0 then JNull else JStr(SDH(pp, i - 1))));
  assert forall a :: 0 <= a < |o.breaks| ==> 0 <= o.breaks[a].index < o.entry_count && (o.breaks[a].reason == U("HASH_MISMATCH") || o.breaks[a].reason == U("CHAIN_BROKEN"));
  assert forall a, b :: 0 <= a < b < |o.breaks| ==> o.breaks[a].index < o.breaks[b].index || (o.breaks[a].index == o.breaks[b].index && o.breaks[a].reason == U("HASH_MISMATCH") && o.breaks[b].reason == U("CHAIN_BROKEN"));
  assert o.root == (if o.rejected || o.entry_count == 0 then NoText else AText(H(SSubject(SEo(pp, o.entry_count - 1)))));
  assert o.rmatch == (if o.rejected || !SClaimStr(pp) then NoBool else ABool(o.root.AText? && SLower(SStrip(SClaim(pp))) == o.root.t));
  assert !o.rejected ==> o.issues == (if o.entry_count == 0 then [U("AGT_AUDIT_EMPTY_CHAIN")] else if o.chain_intact then [] else SBreakTexts(o.breaks)) + (if o.rmatch == ABool(false) then [U("AGT_AUDIT_CLAIMED_ROOT_MISMATCH")] else []);
}

// ---- witness lemmas ----
// An object with an empty entries list is accepted: no entries, no root, and the empty-chain issue; an array is refused.
lemma WitnessEmptyAndArray(H: seq<int> -> seq<int>)
  ensures Compute(Some(JObj([(U("entries"), JArr([]))])), H) == Out(0, false, NoInt, [], NoText, NoBool, SIG, false, [], [U("AGT_AUDIT_EMPTY_CHAIN")])
  ensures Compute(Some(JArr([])), H).rejected_fields == [U("policy_parameters(wrong_type)"), U("entries")]
{
  reveal Compute();
  assert Walk(JObj([(U("entries"), JArr([]))]), U("pp"), 1, 0).0.NoRef?;
  assert ERAcc([], 0, []) == [];
}
// 2^53 under an unknown key is named by the hash walk first, then the key, then the missing entries; 2^53 - 1 is not named.
lemma WitnessUnsafeNumber(H: seq<int> -> seq<int>)
  ensures Compute(Some(JObj([(U("x"), JNum(9007199254740992.0))])), H).rejected_fields == [U("REFUSED_INPUT_UNSAFE_NUMBER:pp.x: unsafe_integer"), U("x"), U("entries")]
  ensures Compute(Some(JObj([(U("x"), JNum(9007199254740991.0))])), H).rejected_fields == [U("x"), U("entries")]
{
  reveal Compute();
  var qs := [(U("x"), JNum(9007199254740992.0))];
  assert MinIdx(qs) == 0 && Drop(qs, 0) == [];
  assert Unsafe(9007199254740992.0);
  var t := U("REFUSED_INPUT_UNSAFE_NUMBER:") + (U("pp") + [46] + U("x")) + U(": unsafe_integer");
  assert t == U("REFUSED_INPUT_UNSAFE_NUMBER:pp.x: unsafe_integer");
  assert Walk(JNum(9007199254740992.0), U("pp") + [46] + U("x"), 2, 1) == (ARef(t), 2);
  assert WalkObj(JObj(qs), qs, U("pp"), 2, (NoRef, 1)) == (ARef(t), 2);
  assert TopExtra(qs) == [U("x")] && Get(qs, U("entries")) == None && Get(qs, U("claimed_root")) == None;
  assert RejFields(Some(JObj(qs))) == [t, U("x"), U("entries")];
  var ps := [(U("x"), JNum(9007199254740991.0))];
  assert MinIdx(ps) == 0 && Drop(ps, 0) == [];
  assert !Unsafe(9007199254740991.0);
  assert Walk(JNum(9007199254740991.0), U("pp") + [46] + U("x"), 2, 1) == (NoRef, 2);
  assert WalkObj(JObj(ps), [], U("pp"), 2, (NoRef, 2)) == (NoRef, 2);
  assert Walk(JObj(ps), U("pp"), 1, 0).0.NoRef?;
  assert TopExtra(ps) == [U("x")] && Get(ps, U("entries")) == None && Get(ps, U("claimed_root")) == None;
  assert RejFields(Some(JObj(ps))) == [U("x"), U("entries")];
}
// The subject text escapes a quote and a non-ASCII unit the way python json.dumps with ensure_ascii does.
lemma WitnessEscape() ensures Esc([97, 34, 233]) == U("\"a\\\"\\u00e9\"") && Esc([10, 127]) == U("\"\\n\\u007f\"") {}
