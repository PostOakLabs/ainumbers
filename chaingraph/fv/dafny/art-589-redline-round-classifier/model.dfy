// Dafny model of compute() for art-589-redline-round-classifier.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MNum = NoNum | ANum(r: real)
datatype Kind = Equal | Delete | Insert
datatype Op = Op(kind: Kind, text: seq<int>)
datatype MDiff = NoDiff | ADiff(ops: seq<Op>)
datatype Cls = Cls(id: seq<int>, cls: seq<int>, base: MText, prior: MText, cur: MText, changed: bool, diff: MDiff)
datatype Tr = Tr(id: seq<int>, cls: seq<int>, diff: seq<Op>)
datatype Rej = RejId(entry: J) | RejText(id: seq<int>)
datatype Out = Out(verdict: seq<int>, reason: MText, docId: MText, rn: MNum, lbl: MText, total: int, changedCount: int,
                   acc: int, rev: int, mod: int, nw: int, del: int, digest: MText, status: seq<int>,
                   cls: seq<Cls>, transcript: seq<Tr>, rejected: seq<Rej>, scope: seq<int>, attribution: seq<int>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const ACCEPTED: seq<int> := U("ACCEPTED")
const REVERTED: seq<int> := U("REVERTED")
const MODIFIED: seq<int> := U("MODIFIED")
const NEW: seq<int> := U("NEW")
const DELETED: seq<int> := U("DELETED")
const SCOPE: seq<int> := U("Classifies the TYPE of change per declared segment only (ACCEPTED, REVERTED, MODIFIED, NEW, DELETED). Never scores or evaluates the negotiating position of either side; not legal advice.")
const ATTRIB: seq<int> := U("Five-state enum (ACCEPTED/REVERTED/MODIFIED/NEW/DELETED) extends the four-state classification used by eigenlegal/counsel-os diff_rounds.py (MIT license), design-borrow only. That file was not read; no code was ported from it.")

function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else LookupPairs(ps[1..], key)
}
// A property read: only an object has the fields looked up here (pp || {} keeps any object).
function Get(v: J, key: seq<int>): Opt { if v.JObj? then LookupPairs(v.o, key) else None }
function Field(pp: Opt, key: seq<int>): Opt { if pp.Some? then Get(pp.v, key) else None }

// JavaScript's String.prototype.trim and the regular expression \s use the same set of code units.
predicate IsWs(c: int) { c == 9 || c == 10 || c == 11 || c == 12 || c == 13 || c == 32 || c == 160 || c == 5760 || (8192 <= c <= 8202) || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279 }
function TrimStart(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimStart(s[1..]) else s }
function TrimEnd(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimEnd(TrimStart(s)) }
// typeof v === 'string' && v.trim() !== '' ? v.trim() : null
function TrimmedText(x: Opt): MText { if x.Some? && x.v.JStr? && Trim(x.v.s) != [] then AText(Trim(x.v.s)) else NoText }
function TextOf(x: Opt): MText { if x.Some? && x.v.JStr? then AText(x.v.s) else NoText }

// Lower-casing: only ASCII letters are changed here. In JavaScript only two other characters lower-case to
// anything containing ASCII (U+0130 and U+212A, to "i" plus a mark and to "k"), and neither result passes the check.
function Lower(c: int): int { if 65 <= c <= 90 then c + 32 else c }
function LowerAll(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => Lower(s[i])) }
predicate LowHex(c: int) { (48 <= c <= 57) || (97 <= c <= 102) }
// /^[0-9a-f]{64}$/.test(v.trim().toLowerCase().replace(/^sha256:/, '')), for v already trimmed.
function StripSha(l: seq<int>): seq<int> { if |l| >= 7 && l[..7] == U("sha256:") then l[7..] else l }
predicate HexBody(r: seq<int>) { |r| == 64 && forall i :: 0 <= i < |r| ==> LowHex(r[i]) }
predicate DigestOk(t: seq<int>) { HexBody(StripSha(LowerAll(Trim(t)))) }

// The word split: maximal runs of whitespace and of other code units, in order (split(/(\s+)/) without empty parts).
function RunLen(s: seq<int>, ws: bool): nat ensures RunLen(s, ws) <= |s| decreases |s| {
  if |s| > 0 && IsWs(s[0]) == ws then 1 + RunLen(s[1..], ws) else 0
}
function Tokens(s: seq<int>): seq<seq<int>> decreases |s| {
  if |s| == 0 then [] else
  var k := 1 + RunLen(s[1..], IsWs(s[0]));
  [s[..k]] + Tokens(s[k..])
}
function Max(a: int, b: int): int { if a >= b then a else b }
// One row of the longest-common-subsequence table, from column j to the end.
function RowFrom(a: seq<int>, B: seq<seq<int>>, next: seq<int>, j: nat): seq<int>
  requires |next| == |B| + 1 && j <= |B| ensures |RowFrom(a, B, next, j)| == |B| + 1 - j decreases |B| - j {
  if j == |B| then [0] else
  var r := RowFrom(a, B, next, j + 1);
  [if a == B[j] then next[j + 1] + 1 else Max(next[j], r[0])] + r
}
function Zeros(n: nat): seq<int> ensures |Zeros(n)| == n { seq(n, i => 0) }
// Rows i..n of the table (row n is all zeros).
function Table(A: seq<seq<int>>, B: seq<seq<int>>, i: nat): seq<seq<int>>
  requires i <= |A| ensures |Table(A, B, i)| == |A| + 1 - i && forall r :: r in Table(A, B, i) ==> |r| == |B| + 1 decreases |A| - i {
  if i == |A| then [Zeros(|B| + 1)] else
  var t := Table(A, B, i + 1);
  [RowFrom(A[i], B, t[0], 0)] + t
}
predicate TableShape(A: seq<seq<int>>, B: seq<seq<int>>, T: seq<seq<int>>) { |T| == |A| + 1 && forall r :: r in T ==> |r| == |B| + 1 }
function Walk(A: seq<seq<int>>, B: seq<seq<int>>, T: seq<seq<int>>, i: nat, j: nat): seq<Op>
  requires TableShape(A, B, T) && i <= |A| && j <= |B| decreases |A| - i + |B| - j {
  if i < |A| && j < |B| then
    (if A[i] == B[j] then [Op(Equal, A[i])] + Walk(A, B, T, i + 1, j + 1)
     else if T[i + 1][j] >= T[i][j + 1] then [Op(Delete, A[i])] + Walk(A, B, T, i + 1, j)
     else [Op(Insert, B[j])] + Walk(A, B, T, i, j + 1))
  else if i < |A| then [Op(Delete, A[i])] + Walk(A, B, T, i + 1, j)
  else if j < |B| then [Op(Insert, B[j])] + Walk(A, B, T, i, j + 1)
  else []
}
// Adjacent parts with the same operation are joined.
function Merge(ops: seq<Op>): seq<Op> decreases |ops| {
  if |ops| == 0 then [] else
  var m := Merge(ops[1..]);
  if |m| > 0 && m[0].kind == ops[0].kind then [Op(ops[0].kind, ops[0].text + m[0].text)] + m[1..] else [ops[0]] + m
}
function WordDiff(a: MText, b: MText): seq<Op> {
  var A := if a.AText? then Tokens(a.t) else [];
  var B := if b.AText? then Tokens(b.t) else [];
  Merge(Walk(A, B, Table(A, B, 0), 0, 0))
}

function ClassOf(base: MText, prior: MText, cur: MText): seq<int> {
  if prior.NoText? && cur.AText? then NEW
  else if prior.AText? && cur.NoText? then DELETED
  else if cur == prior then ACCEPTED
  else if base.AText? && cur == base && base != prior then REVERTED
  else MODIFIED
}
// entry && typeof entry === 'object' ? entry : {}
function EntryOf(e: J): J { if e.JObj? || e.JArr? then e else JObj([]) }
datatype One = Kept(c: Cls) | Dropped(r: Rej)
function Classify(e0: J): One {
  var e := EntryOf(e0);
  var id := TrimmedText(Get(e, U("segment_id")));
  var base := TextOf(Get(e, U("baseline_text")));
  var prior := TextOf(Get(e, U("prior_text")));
  var cur := TextOf(Get(e, U("current_text")));
  if id.NoText? then Dropped(RejId(e))
  else if prior.NoText? && cur.NoText? then Dropped(RejText(id.t))
  else
    var k := ClassOf(base, prior, cur);
    var changed := k != ACCEPTED;
    Kept(Cls(id.t, k, base, prior, cur, changed, if changed then ADiff(WordDiff(prior, cur)) else NoDiff))
}
function Process(segs: seq<J>): (seq<Cls>, seq<Rej>) decreases |segs| {
  if |segs| == 0 then ([], []) else
  var rest := Process(segs[1..]);
  match Classify(segs[0])
  case Kept(c) => ([c] + rest.0, rest.1)
  case Dropped(r) => (rest.0, [r] + rest.1)
}
function CountOf(cs: seq<Cls>, k: seq<int>): nat decreases |cs| {
  if |cs| == 0 then 0 else (if cs[0].cls == k then 1 else 0) + CountOf(cs[1..], k)
}
function Transcript(cs: seq<Cls>): seq<Tr> decreases |cs| {
  if |cs| == 0 then [] else
  (if cs[0].changed && cs[0].diff.ADiff? then [Tr(cs[0].id, cs[0].cls, cs[0].diff.ops)] else []) + Transcript(cs[1..])
}

function RoundNumber(pp: Opt): MNum {
  var r := Field(pp, U("round"));
  var n := if r.Some? then Get(r.v, U("number")) else None;
  if n.Some? && n.v.JNum? && n.v.r.Floor as real == n.v.r && n.v.r > 0.0 then ANum(n.v.r) else NoNum
}
// The chain state: status and reason.
function Chain(rn: MNum, digest: MText): (seq<int>, MText) {
  if rn == ANum(1.0) then
    (if digest.AText? then (U("REJECTED"), AText(U("round_1_must_not_declare_prior_round_digest"))) else (U("ROOT"), NoText))
  else if rn.ANum? && rn.r > 1.0 then
    (if digest.NoText? then (U("REJECTED"), AText(U("prior_round_digest_required_for_round_gt_1")))
     else if !DigestOk(digest.t) then (U("REJECTED"), AText(U("prior_round_digest_malformed")))
     else (U("LINKED"), NoText))
  else (U("REJECTED"), AText(U("round_number_missing_or_invalid")))
}

function Compute(pp: Opt): Out {
  var docId := TrimmedText(Field(pp, U("document_id")));
  var rn := RoundNumber(pp);
  var r := Field(pp, U("round"));
  var lbl := if r.Some? then TrimmedText(Get(r.v, U("label"))) else NoText;
  var digest := TrimmedText(Field(pp, U("prior_round_digest")));
  var segsIn := Field(pp, U("segments"));
  var segs := if segsIn.Some? && segsIn.v.JArr? then segsIn.v.a else [];
  var p := Process(segs);
  var cs := p.0;
  var ch := Chain(rn, digest);
  var total := |cs|;
  var acc := CountOf(cs, ACCEPTED);
  var vr := if ch.0 == U("REJECTED") then (U("INDETERMINATE"), ch.1)
            else if total == 0 then (U("INDETERMINATE"), AText(U("no_segments_declared")))
            else (U("CLASSIFIED"), NoText);
  Out(vr.0, vr.1, docId, rn, lbl, total, total - acc, acc, CountOf(cs, REVERTED), CountOf(cs, MODIFIED), CountOf(cs, NEW), CountOf(cs, DELETED),
      digest, ch.0, cs, Transcript(cs), p.1, SCOPE, ATTRIB)
}

// ---- Specification helpers (written separately from the model's functions) ----
const WS: set<int> := {9, 10, 11, 12, 13, 32, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288, 65279}
predicate SWs(c: int) { c in WS }
predicate SBlank(s: seq<int>) { forall i :: 0 <= i < |s| ==> SWs(s[i]) }
// t is s with its leading and trailing whitespace taken off, and t is not empty.
ghost predicate SSliceTrim(s: seq<int>, t: seq<int>) {
  |t| > 0 && !SWs(t[0]) && !SWs(t[|t| - 1]) &&
  exists p :: SAt(s, t, p)
}
ghost predicate SAt(s: seq<int>, t: seq<int>, p: int) {
  0 <= p && p + |t| <= |s| && s[p..p + |t|] == t && (forall i :: 0 <= i < p ==> SWs(s[i])) && (forall i :: p + |t| <= i < |s| ==> SWs(s[i]))
}
ghost predicate SHasText(x: Opt) { x.Some? && x.v.JStr? && !SBlank(x.v.s) }
predicate SHexCI(c: int) { c in {48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 97, 98, 99, 100, 101, 102, 65, 66, 67, 68, 69, 70} }
predicate SDigestOk(t: seq<int>) {
  (|t| == 64 && forall i :: 0 <= i < 64 ==> SHexCI(t[i])) ||
  (|t| == 71 && (forall i :: 0 <= i < 7 ==> t[i] == [115, 104, 97, 50, 53, 54, 58][i] || t[i] == [83, 72, 65, 50, 53, 54, 58][i]) && forall i :: 7 <= i < 71 ==> SHexCI(t[i]))
}
predicate SPosInt(x: Opt) { x.Some? && x.v.JNum? && x.v.r >= 1.0 && x.v.r == x.v.r.Floor as real }
function SObjField(x: Opt, key: seq<int>): Opt { if x.Some? && x.v.JObj? then LookupPairs(x.v.o, key) else None }
function SSegs(pp: Opt): seq<J> { var s := SObjField(pp, U("segments")); if s.Some? && s.v.JArr? then s.v.a else [] }
function SStrOf(x: Opt): MText { if x.Some? && x.v.JStr? then AText(x.v.s) else NoText }
// The classification echoes the entry's texts and its id is the entry's segment_id trimmed.
ghost predicate SFrom(e: J, c: Cls) {
  e.JObj? && SObjField(Some(e), U("segment_id")).Some? && SObjField(Some(e), U("segment_id")).v.JStr? && SSliceTrim(SObjField(Some(e), U("segment_id")).v.s, c.id) &&
  c.base == SStrOf(SObjField(Some(e), U("baseline_text"))) && c.prior == SStrOf(SObjField(Some(e), U("prior_text"))) && c.cur == SStrOf(SObjField(Some(e), U("current_text")))
}
ghost predicate SKeepable(e: J) {
  e.JObj? && SHasText(SObjField(Some(e), U("segment_id"))) && (SStrOf(SObjField(Some(e), U("prior_text"))).AText? || SStrOf(SObjField(Some(e), U("current_text"))).AText?)
}
function SOr(m: MText): seq<int> { if m.AText? then m.t else [] }
function SNonIns(ops: seq<Op>): seq<int> decreases |ops| { if |ops| == 0 then [] else (if ops[0].kind != Insert then ops[0].text else []) + SNonIns(ops[1..]) }
function SNonDel(ops: seq<Op>): seq<int> decreases |ops| { if |ops| == 0 then [] else (if ops[0].kind != Delete then ops[0].text else []) + SNonDel(ops[1..]) }
function SKinds(cs: seq<Cls>): seq<seq<int>> { seq(|cs|, i requires 0 <= i < |cs| => cs[i].cls) }

// The entries that are classified, in input order: an object with a segment_id that is not all whitespace, and a prior or a current text.
ghost function SKept(segs: seq<J>): seq<J> decreases |segs| { if |segs| == 0 then [] else (if SKeepable(segs[0]) then [segs[0]] else []) + SKept(segs[1..]) }
// The changed classifications, in order, and a diff's parts.
function SChangedOf(cs: seq<Cls>): seq<Cls> decreases |cs| { if |cs| == 0 then [] else (if cs[0].changed then [cs[0]] else []) + SChangedOf(cs[1..]) }
function SOps(d: MDiff): seq<Op> { if d.ADiff? then d.ops else [] }

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.verdict == U("CLASSIFIED") <==> o.status != U("REJECTED") && o.total > 0
  ensures (o.verdict == U("CLASSIFIED") && o.reason == NoText) || (o.verdict == U("INDETERMINATE") && o.reason.AText?)
  ensures o.status != U("REJECTED") && o.total == 0 ==> o.reason == AText(U("no_segments_declared"))
  ensures o.rn == NoNum ==> o.status == U("REJECTED") && o.reason == AText(U("round_number_missing_or_invalid"))
  ensures o.rn == ANum(1.0) && o.digest == NoText ==> o.status == U("ROOT")
  ensures o.rn == ANum(1.0) && o.digest.AText? ==> o.status == U("REJECTED") && o.reason == AText(U("round_1_must_not_declare_prior_round_digest"))
  ensures o.rn.ANum? && o.rn.r > 1.0 && o.digest == NoText ==> o.status == U("REJECTED") && o.reason == AText(U("prior_round_digest_required_for_round_gt_1"))
  ensures o.rn.ANum? && o.rn.r > 1.0 && o.digest.AText? && SDigestOk(o.digest.t) ==> o.status == U("LINKED")
  ensures o.rn.ANum? && o.rn.r > 1.0 && o.digest.AText? && !SDigestOk(o.digest.t) ==> o.status == U("REJECTED") && o.reason == AText(U("prior_round_digest_malformed"))
  ensures (o.rn.ANum? <==> SPosInt(SObjField(SObjField(pp, U("round")), U("number")))) && (o.rn.ANum? ==> SObjField(SObjField(pp, U("round")), U("number")) == Some(JNum(o.rn.r)))
  ensures (o.docId.AText? <==> SHasText(SObjField(pp, U("document_id")))) && (o.docId.AText? ==> SSliceTrim(SObjField(pp, U("document_id")).v.s, o.docId.t))
  ensures (o.lbl.AText? <==> SHasText(SObjField(SObjField(pp, U("round")), U("label")))) && (o.lbl.AText? ==> SSliceTrim(SObjField(SObjField(pp, U("round")), U("label")).v.s, o.lbl.t))
  ensures (o.digest.AText? <==> SHasText(SObjField(pp, U("prior_round_digest")))) && (o.digest.AText? ==> SSliceTrim(SObjField(pp, U("prior_round_digest")).v.s, o.digest.t))
  ensures |o.cls| + |o.rejected| == |SSegs(pp)|
  ensures o.total == |o.cls|
  ensures o.acc == multiset(SKinds(o.cls))[ACCEPTED] && o.rev == multiset(SKinds(o.cls))[REVERTED] && o.mod == multiset(SKinds(o.cls))[MODIFIED] && o.nw == multiset(SKinds(o.cls))[NEW] && o.del == multiset(SKinds(o.cls))[DELETED]
  ensures o.changedCount == o.total - o.acc
  ensures o.changedCount == |o.transcript|
  ensures |o.transcript| == |SChangedOf(o.cls)| && forall i :: 0 <= i < |o.transcript| ==> o.transcript[i] == Tr(SChangedOf(o.cls)[i].id, SChangedOf(o.cls)[i].cls, SOps(SChangedOf(o.cls)[i].diff))
  ensures |o.cls| == |SKept(SSegs(pp))| && forall i :: 0 <= i < |o.cls| ==> SFrom(SKept(SSegs(pp))[i], o.cls[i])
  ensures forall c :: c in o.cls ==> c.prior.AText? || c.cur.AText?
  ensures forall c :: c in o.cls ==> (c.cls == NEW <==> c.prior == NoText) && (c.cls == DELETED <==> c.prior.AText? && c.cur == NoText)
  ensures forall c :: c in o.cls ==> (c.cls == ACCEPTED <==> c.cur.AText? && c.cur == c.prior) && (c.cls == REVERTED <==> c.prior.AText? && c.cur.AText? && c.cur != c.prior && c.cur == c.base)
  ensures forall c :: c in o.cls ==> (c.cls == MODIFIED <==> c.prior.AText? && c.cur.AText? && c.cur != c.prior && c.cur != c.base)
  ensures forall c :: c in o.cls ==> (c.changed <==> c.cls != ACCEPTED) && (c.diff.ADiff? <==> c.changed)
  ensures forall c :: c in o.cls && c.diff.ADiff? ==> SNonIns(c.diff.ops) == SOr(c.prior) && SNonDel(c.diff.ops) == SOr(c.cur)
  ensures forall c :: c in o.cls && c.diff.ADiff? ==> forall k :: 0 <= k < |c.diff.ops| ==> |c.diff.ops[k].text| > 0 && (k + 1 < |c.diff.ops| ==> c.diff.ops[k].kind != c.diff.ops[k + 1].kind)
  ensures forall r :: r in o.rejected ==> (r.RejId? ==> r.entry.JObj? || r.entry.JArr?) && (r.RejText? ==> |r.id| > 0 && !SWs(r.id[0]) && !SWs(r.id[|r.id| - 1]))
  ensures o.scope == SCOPE && o.attribution == ATTRIB
{
  o := Compute(pp);
  var segs := SSegs(pp);
  LProcess(segs);
  LCount(o.cls);
  LTrans(o.cls);
  LKept(segs);
  LTrOrder(o.cls);
  LText(Field(pp, U("document_id")));
  var r := Field(pp, U("round"));
  if r.Some? { LText(Get(r.v, U("label"))); }
  LText(Field(pp, U("prior_round_digest")));
  LRound(pp);
  if o.digest.AText? { LTrimFixed(o.digest.t); LDigest(o.digest.t); }
}

method TwinComputeFull(pp: Opt) returns (o: Out) {
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt) {
  var o := TwinCompute(pp);
  assert o.verdict == U("CLASSIFIED") <==> o.status != U("REJECTED") && o.total > 0;
  assert (o.verdict == U("CLASSIFIED") && o.reason == NoText) || (o.verdict == U("INDETERMINATE") && o.reason.AText?);
  assert o.status != U("REJECTED") && o.total == 0 ==> o.reason == AText(U("no_segments_declared"));
  assert o.rn == NoNum ==> o.status == U("REJECTED") && o.reason == AText(U("round_number_missing_or_invalid"));
  assert o.rn == ANum(1.0) && o.digest == NoText ==> o.status == U("ROOT");
  assert o.rn == ANum(1.0) && o.digest.AText? ==> o.status == U("REJECTED") && o.reason == AText(U("round_1_must_not_declare_prior_round_digest"));
  assert o.rn.ANum? && o.rn.r > 1.0 && o.digest == NoText ==> o.status == U("REJECTED") && o.reason == AText(U("prior_round_digest_required_for_round_gt_1"));
  assert o.rn.ANum? && o.rn.r > 1.0 && o.digest.AText? && SDigestOk(o.digest.t) ==> o.status == U("LINKED");
  assert o.rn.ANum? && o.rn.r > 1.0 && o.digest.AText? && !SDigestOk(o.digest.t) ==> o.status == U("REJECTED") && o.reason == AText(U("prior_round_digest_malformed"));
  assert (o.rn.ANum? <==> SPosInt(SObjField(SObjField(pp, U("round")), U("number")))) && (o.rn.ANum? ==> SObjField(SObjField(pp, U("round")), U("number")) == Some(JNum(o.rn.r)));
  assert (o.docId.AText? <==> SHasText(SObjField(pp, U("document_id")))) && (o.docId.AText? ==> SSliceTrim(SObjField(pp, U("document_id")).v.s, o.docId.t));
  assert (o.lbl.AText? <==> SHasText(SObjField(SObjField(pp, U("round")), U("label")))) && (o.lbl.AText? ==> SSliceTrim(SObjField(SObjField(pp, U("round")), U("label")).v.s, o.lbl.t));
  assert (o.digest.AText? <==> SHasText(SObjField(pp, U("prior_round_digest")))) && (o.digest.AText? ==> SSliceTrim(SObjField(pp, U("prior_round_digest")).v.s, o.digest.t));
  assert |o.cls| + |o.rejected| == |SSegs(pp)|;
  assert o.total == |o.cls|;
  assert o.acc == multiset(SKinds(o.cls))[ACCEPTED] && o.rev == multiset(SKinds(o.cls))[REVERTED] && o.mod == multiset(SKinds(o.cls))[MODIFIED] && o.nw == multiset(SKinds(o.cls))[NEW] && o.del == multiset(SKinds(o.cls))[DELETED];
  assert o.changedCount == o.total - o.acc;
  assert o.changedCount == |o.transcript|;
  assert |o.transcript| == |SChangedOf(o.cls)| && forall i :: 0 <= i < |o.transcript| ==> o.transcript[i] == Tr(SChangedOf(o.cls)[i].id, SChangedOf(o.cls)[i].cls, SOps(SChangedOf(o.cls)[i].diff));
  assert |o.cls| == |SKept(SSegs(pp))| && forall i :: 0 <= i < |o.cls| ==> SFrom(SKept(SSegs(pp))[i], o.cls[i]);
  assert forall c :: c in o.cls ==> c.prior.AText? || c.cur.AText?;
  assert forall c :: c in o.cls ==> (c.cls == NEW <==> c.prior == NoText) && (c.cls == DELETED <==> c.prior.AText? && c.cur == NoText);
  assert forall c :: c in o.cls ==> (c.cls == ACCEPTED <==> c.cur.AText? && c.cur == c.prior) && (c.cls == REVERTED <==> c.prior.AText? && c.cur.AText? && c.cur != c.prior && c.cur == c.base);
  assert forall c :: c in o.cls ==> (c.cls == MODIFIED <==> c.prior.AText? && c.cur.AText? && c.cur != c.prior && c.cur != c.base);
  assert forall c :: c in o.cls ==> (c.changed <==> c.cls != ACCEPTED) && (c.diff.ADiff? <==> c.changed);
  assert forall c :: c in o.cls && c.diff.ADiff? ==> SNonIns(c.diff.ops) == SOr(c.prior) && SNonDel(c.diff.ops) == SOr(c.cur);
  assert forall c :: c in o.cls && c.diff.ADiff? ==> forall k :: 0 <= k < |c.diff.ops| ==> |c.diff.ops[k].text| > 0 && (k + 1 < |c.diff.ops| ==> c.diff.ops[k].kind != c.diff.ops[k + 1].kind);
  assert forall r :: r in o.rejected ==> (r.RejId? ==> r.entry.JObj? || r.entry.JArr?) && (r.RejText? ==> |r.id| > 0 && !SWs(r.id[0]) && !SWs(r.id[|r.id| - 1]));
  assert o.scope == SCOPE && o.attribution == ATTRIB;
}

// ---- Proofs ----
function SCat(xs: seq<seq<int>>): seq<int> decreases |xs| { if |xs| == 0 then [] else xs[0] + SCat(xs[1..]) }
ghost predicate CProps(c: Cls) {
  (c.prior.AText? || c.cur.AText?) &&
  (c.cls == NEW <==> c.prior == NoText) && (c.cls == DELETED <==> c.prior.AText? && c.cur == NoText) &&
  (c.cls == ACCEPTED <==> c.cur.AText? && c.cur == c.prior) && (c.cls == REVERTED <==> c.prior.AText? && c.cur.AText? && c.cur != c.prior && c.cur == c.base) &&
  (c.cls == MODIFIED <==> c.prior.AText? && c.cur.AText? && c.cur != c.prior && c.cur != c.base) &&
  (c.changed <==> c.cls != ACCEPTED) && (c.diff.ADiff? <==> c.changed) &&
  (c.diff.ADiff? ==> SNonIns(c.diff.ops) == SOr(c.prior) && SNonDel(c.diff.ops) == SOr(c.cur)) &&
  (c.diff.ADiff? ==> forall k :: 0 <= k < |c.diff.ops| ==> |c.diff.ops[k].text| > 0 && (k + 1 < |c.diff.ops| ==> c.diff.ops[k].kind != c.diff.ops[k + 1].kind))
}
ghost predicate RProps(r: Rej) { (r.RejId? ==> r.entry.JObj? || r.entry.JArr?) && (r.RejText? ==> |r.id| > 0 && !SWs(r.id[0]) && !SWs(r.id[|r.id| - 1])) }

lemma WsSame() ensures forall c :: IsWs(c) <==> SWs(c) {}
lemma Distinct()
  ensures ACCEPTED != REVERTED && ACCEPTED != MODIFIED && ACCEPTED != NEW && ACCEPTED != DELETED && REVERTED != MODIFIED && REVERTED != NEW && REVERTED != DELETED && MODIFIED != NEW && MODIFIED != DELETED && NEW != DELETED
{ assert ACCEPTED[0] == 65 && REVERTED[0] == 82 && MODIFIED[0] == 77 && NEW[0] == 78 && DELETED[0] == 68; }

lemma LTrimStart(s: seq<int>) returns (p: nat)
  ensures p <= |s| && TrimStart(s) == s[p..] && (forall i :: 0 <= i < p ==> IsWs(s[i])) && (p < |s| ==> !IsWs(s[p]))
  decreases |s|
{
  if |s| > 0 && IsWs(s[0]) {
    var q := LTrimStart(s[1..]);
    p := q + 1;
    assert s[1..][q..] == s[p..];
    forall i | 1 <= i < p ensures IsWs(s[i]) { assert s[i] == s[1..][i - 1]; }
    if p < |s| { assert s[p] == s[1..][q]; }
  } else {
    p := 0;
  }
}

lemma LTrimEnd(s: seq<int>) returns (q: nat)
  ensures q <= |s| && TrimEnd(s) == s[..q] && (forall i :: q <= i < |s| ==> IsWs(s[i])) && (q > 0 ==> !IsWs(s[q - 1]))
  decreases |s|
{
  if |s| > 0 && IsWs(s[|s| - 1]) {
    var u := s[..|s| - 1];
    var r := LTrimEnd(u);
    q := r;
    assert u[..r] == s[..q];
    forall i | q <= i < |s| ensures IsWs(s[i]) { if i < |s| - 1 { assert s[i] == u[i]; } }
    if q > 0 { assert s[q - 1] == u[q - 1]; }
  } else {
    q := |s|;
    assert s[..|s|] == s;
  }
}

lemma LTrim(s: seq<int>)
  ensures (Trim(s) == []) <==> SBlank(s)
  ensures Trim(s) != [] ==> SSliceTrim(s, Trim(s)) && !IsWs(Trim(s)[0]) && !IsWs(Trim(s)[|Trim(s)| - 1])
{
  WsSame();
  var p := LTrimStart(s);
  var u := s[p..];
  var q := LTrimEnd(u);
  var t := Trim(s);
  assert t == u[..q];
  assert t == s[p..p + q];
  if q == 0 {
    forall i | 0 <= i < |s| ensures SWs(s[i]) { if i >= p { assert s[i] == u[i - p]; } }
  } else {
    assert t[q - 1] == s[p + q - 1];
    assert t[0] == s[p];
    forall i | p + q <= i < |s| ensures SWs(s[i]) { assert s[i] == u[i - p]; }
    assert !SBlank(s) by { assert !SWs(s[p + q - 1]); }
    assert s[p..p + |t|] == t;
    assert SAt(s, t, p);
  }
}

lemma LTrimFixed(t: seq<int>)
  requires |t| > 0 && !SWs(t[0]) && !SWs(t[|t| - 1])
  ensures Trim(t) == t
{
  WsSame();
  assert TrimStart(t) == t;
  assert TrimEnd(t) == t;
}

lemma LText(x: Opt)
  ensures TrimmedText(x).AText? <==> SHasText(x)
  ensures TrimmedText(x).AText? ==> SSliceTrim(x.v.s, TrimmedText(x).t)
{
  if x.Some? && x.v.JStr? { LTrim(x.v.s); }
}

lemma LDigest(t: seq<int>)
  requires Trim(t) == t
  ensures DigestOk(t) <==> SDigestOk(t)
{
  var l := LowerAll(t);
  var P := [115, 104, 97, 50, 53, 54, 58];
  var Q := [83, 72, 65, 50, 53, 54, 58];
  assert U("sha256:") == P;
  assert forall c :: LowHex(Lower(c)) <==> SHexCI(c);
  assert LowerAll(Trim(t)) == l;
  var pre := |t| >= 7 && l[..7] == P;
  if pre {
    assert StripSha(l) == l[7..];
    forall i | 0 <= i < 7 ensures t[i] == P[i] || t[i] == Q[i] { assert l[..7][i] == Lower(t[i]); }
    assert Lower(t[6]) == 58;
    assert !SHexCI(t[6]);
    if |t| == 71 {
      var r := l[7..];
      assert |r| == 64;
      forall i | 0 <= i < 64 ensures r[i] == Lower(t[i + 7]) {}
      if forall i :: 0 <= i < |r| ==> LowHex(r[i]) { forall i | 7 <= i < 71 ensures SHexCI(t[i]) { assert LowHex(r[i - 7]); } }
      if forall i :: 7 <= i < 71 ==> SHexCI(t[i]) { forall i | 0 <= i < 64 ensures LowHex(r[i]) { assert SHexCI(t[i + 7]); } }
    }
  } else {
    assert StripSha(l) == l;
    if |t| == 71 && (forall i :: 0 <= i < 7 ==> t[i] == P[i] || t[i] == Q[i]) {
      assert l[..7] == P by { forall i | 0 <= i < 7 ensures l[..7][i] == P[i] { assert l[i] == Lower(t[i]); } }
      assert false;
    }
    if |t| == 64 {
      forall i | 0 <= i < 64 ensures l[i] == Lower(t[i]) {}
      if forall i :: 0 <= i < |l| ==> LowHex(l[i]) { forall i | 0 <= i < 64 ensures SHexCI(t[i]) { assert LowHex(l[i]); } }
      if forall i :: 0 <= i < 64 ==> SHexCI(t[i]) { forall i | 0 <= i < 64 ensures LowHex(l[i]) { assert SHexCI(t[i]); } }
    }
  }
}

lemma LRound(pp: Opt)
  ensures RoundNumber(pp).ANum? <==> SPosInt(SObjField(SObjField(pp, U("round")), U("number")))
  ensures RoundNumber(pp).ANum? ==> SObjField(SObjField(pp, U("round")), U("number")) == Some(JNum(RoundNumber(pp).r))
{
  var x := SObjField(SObjField(pp, U("round")), U("number"));
}

lemma LCatCons(x: seq<int>, r: seq<seq<int>>) ensures SCat([x] + r) == x + SCat(r) { assert ([x] + r)[1..] == r; }
lemma LOpCons(x: Op, r: seq<Op>)
  ensures SNonIns([x] + r) == (if x.kind != Insert then x.text else []) + SNonIns(r)
  ensures SNonDel([x] + r) == (if x.kind != Delete then x.text else []) + SNonDel(r)
{ assert ([x] + r)[1..] == r; }

lemma LTok(s: seq<int>) ensures SCat(Tokens(s)) == s && forall x :: x in Tokens(s) ==> |x| > 0 decreases |s|
{
  if |s| > 0 {
    var k := 1 + RunLen(s[1..], IsWs(s[0]));
    LTok(s[k..]);
    LCatCons(s[..k], Tokens(s[k..]));
    assert s[..k] + s[k..] == s;
  }
}

lemma LWalk(A: seq<seq<int>>, B: seq<seq<int>>, T: seq<seq<int>>, i: nat, j: nat)
  requires TableShape(A, B, T) && i <= |A| && j <= |B|
  requires forall x :: x in A ==> |x| > 0
  requires forall x :: x in B ==> |x| > 0
  ensures SNonIns(Walk(A, B, T, i, j)) == SCat(A[i..]) && SNonDel(Walk(A, B, T, i, j)) == SCat(B[j..])
  ensures forall op :: op in Walk(A, B, T, i, j) ==> |op.text| > 0
  decreases |A| - i + |B| - j
{
  if i < |A| { assert A[i..] == [A[i]] + A[i + 1..]; LCatCons(A[i], A[i + 1..]); assert A[i] in A; }
  if j < |B| { assert B[j..] == [B[j]] + B[j + 1..]; LCatCons(B[j], B[j + 1..]); assert B[j] in B; }
  if i < |A| && j < |B| {
    if A[i] == B[j] { LWalk(A, B, T, i + 1, j + 1); LOpCons(Op(Equal, A[i]), Walk(A, B, T, i + 1, j + 1)); }
    else if T[i + 1][j] >= T[i][j + 1] { LWalk(A, B, T, i + 1, j); LOpCons(Op(Delete, A[i]), Walk(A, B, T, i + 1, j)); }
    else { LWalk(A, B, T, i, j + 1); LOpCons(Op(Insert, B[j]), Walk(A, B, T, i, j + 1)); }
  } else if i < |A| {
    LWalk(A, B, T, i + 1, j); LOpCons(Op(Delete, A[i]), Walk(A, B, T, i + 1, j));
  } else if j < |B| {
    LWalk(A, B, T, i, j + 1); LOpCons(Op(Insert, B[j]), Walk(A, B, T, i, j + 1));
  }
}

lemma LMerge(ops: seq<Op>)
  requires forall op :: op in ops ==> |op.text| > 0
  ensures SNonIns(Merge(ops)) == SNonIns(ops) && SNonDel(Merge(ops)) == SNonDel(ops)
  ensures forall k :: 0 <= k < |Merge(ops)| ==> |Merge(ops)[k].text| > 0 && (k + 1 < |Merge(ops)| ==> Merge(ops)[k].kind != Merge(ops)[k + 1].kind)
  ensures |ops| > 0 ==> |Merge(ops)| > 0 && Merge(ops)[0].kind == ops[0].kind
  decreases |ops|
{
  if |ops| > 0 {
    var x := ops[0];
    var r := ops[1..];
    assert ops == [x] + r;
    assert forall op :: op in r ==> op in ops;
    LMerge(r);
    var m := Merge(r);
    LOpCons(x, r);
    if |m| > 0 && m[0].kind == x.kind {
      var y := Op(x.kind, x.text + m[0].text);
      assert Merge(ops) == [y] + m[1..];
      assert m == [m[0]] + m[1..];
      LOpCons(y, m[1..]);
      LOpCons(m[0], m[1..]);
      var n := Merge(ops);
      forall k | 1 <= k < |n| ensures n[k] == m[k] {}
    } else {
      assert Merge(ops) == [x] + m;
      LOpCons(x, m);
    }
  }
}

lemma LDiff(a: MText, b: MText)
  ensures SNonIns(WordDiff(a, b)) == SOr(a) && SNonDel(WordDiff(a, b)) == SOr(b)
  ensures forall k :: 0 <= k < |WordDiff(a, b)| ==> |WordDiff(a, b)[k].text| > 0 && (k + 1 < |WordDiff(a, b)| ==> WordDiff(a, b)[k].kind != WordDiff(a, b)[k + 1].kind)
{
  var A := if a.AText? then Tokens(a.t) else [];
  var B := if b.AText? then Tokens(b.t) else [];
  if a.AText? { LTok(a.t); }
  if b.AText? { LTok(b.t); }
  assert A[0..] == A && B[0..] == B;
  var T := Table(A, B, 0);
  LWalk(A, B, T, 0, 0);
  LMerge(Walk(A, B, T, 0, 0));
}

lemma LClassify(e0: J)
  ensures Classify(e0).Kept? ==> SFrom(e0, Classify(e0).c) && CProps(Classify(e0).c)
  ensures Classify(e0).Dropped? ==> RProps(Classify(e0).r)
  ensures SKeepable(e0) ==> Classify(e0).Kept?
{
  WsSame();
  Distinct();
  var e := EntryOf(e0);
  LText(Get(e, U("segment_id")));
  var prior := TextOf(Get(e, U("prior_text")));
  var cur := TextOf(Get(e, U("current_text")));
  LDiff(prior, cur);
}

lemma LProcess(segs: seq<J>)
  ensures |Process(segs).0| + |Process(segs).1| == |segs|
  ensures forall c :: c in Process(segs).0 ==> CProps(c) && exists e :: e in segs && SFrom(e, c)
  ensures forall r :: r in Process(segs).1 ==> RProps(r)
  ensures forall e :: e in segs && SKeepable(e) ==> exists c :: c in Process(segs).0 && SFrom(e, c)
  decreases |segs|
{
  if |segs| > 0 {
    LProcess(segs[1..]);
    LClassify(segs[0]);
    assert segs[0] in segs;
    assert forall e :: e in segs[1..] ==> e in segs;
    var P := Process(segs);
    forall e | e in segs && SKeepable(e) ensures exists c :: c in P.0 && SFrom(e, c) {
      if e == segs[0] { assert Classify(e).c in P.0; }
      else { assert e in segs[1..]; var c :| c in Process(segs[1..]).0 && SFrom(e, c); assert c in P.0; }
    }
  }
}

lemma LCount(cs: seq<Cls>) ensures forall k :: CountOf(cs, k) == multiset(SKinds(cs))[k] decreases |cs|
{
  if |cs| > 0 {
    LCount(cs[1..]);
    assert SKinds(cs) == [cs[0].cls] + SKinds(cs[1..]);
  }
}

lemma LTrans(cs: seq<Cls>)
  requires forall c :: c in cs ==> (c.changed <==> c.cls != ACCEPTED) && (c.diff.ADiff? <==> c.changed)
  ensures |Transcript(cs)| == |cs| - CountOf(cs, ACCEPTED)
  ensures forall x :: x in Transcript(cs) ==> exists c :: c in cs && c.changed && c.id == x.id && c.cls == x.cls && c.diff == ADiff(x.diff)
  decreases |cs|
{
  if |cs| > 0 {
    assert cs[0] in cs;
    assert forall c :: c in cs[1..] ==> c in cs;
    LTrans(cs[1..]);
  }
}

lemma LKeepIff(e0: J)
  ensures Classify(e0).Kept? <==> SKeepable(e0)
{
  LClassify(e0);
  if Classify(e0).Kept? {
    var c := Classify(e0).c;
    var s := SObjField(Some(e0), U("segment_id")).v.s;
    var p :| SAt(s, c.id, p);
    assert s[p] == c.id[0];
    assert !SBlank(s);
  }
}

lemma LKept(segs: seq<J>)
  ensures |Process(segs).0| == |SKept(segs)| && forall i :: 0 <= i < |Process(segs).0| ==> SFrom(SKept(segs)[i], Process(segs).0[i])
  decreases |segs|
{
  if |segs| > 0 {
    LKept(segs[1..]);
    LKeepIff(segs[0]);
    LClassify(segs[0]);
  }
}

lemma LTrOrder(cs: seq<Cls>)
  requires forall c :: c in cs ==> (c.changed <==> c.cls != ACCEPTED) && (c.diff.ADiff? <==> c.changed)
  ensures |Transcript(cs)| == |SChangedOf(cs)| && forall i :: 0 <= i < |Transcript(cs)| ==> Transcript(cs)[i] == Tr(SChangedOf(cs)[i].id, SChangedOf(cs)[i].cls, SOps(SChangedOf(cs)[i].diff))
  decreases |cs|
{
  if |cs| > 0 {
    assert forall c :: c in cs[1..] ==> c in cs;
    assert cs[0] in cs;
    LTrOrder(cs[1..]);
  }
}

// ---- Witness lemmas ----
// A tie in the table deletes before it inserts: "x" to "y" is a deletion of "x" then an insertion of "y".
lemma WitnessTie()
  ensures WordDiff(AText(U("x")), AText(U("y"))) == [Op(Delete, U("x")), Op(Insert, U("y"))]
{
  var sx := U("x");
  var sy := U("y");
  assert sx == [120] && sy == [121];
  assert sx[1..] == [] && sy[1..] == [];
  assert RunLen([], false) == 0;
  assert RunLen(sx[1..], IsWs(sx[0])) == 0 && RunLen(sy[1..], IsWs(sy[0])) == 0;
  assert sx[..1] == [120] && sy[..1] == [121];
  assert Tokens(sx) == [sx[..1]] + Tokens(sx[1..]);
  assert Tokens(sy) == [sy[..1]] + Tokens(sy[1..]);
  assert Tokens([]) == [];
  var A := Tokens(sx);
  var B := Tokens(sy);
  assert A == [[120]];
  assert B == [[121]];
  assert Zeros(2) == [0, 0];
  var T := Table(A, B, 0);
  assert Table(A, B, 1) == [[0, 0]];
  assert RowFrom(A[0], B, [0, 0], 1) == [0];
  assert RowFrom(A[0], B, [0, 0], 0) == [0, 0];
  assert T == [[0, 0], [0, 0]];
  assert Walk(A, B, T, 1, 1) == [];
  assert Walk(A, B, T, 1, 0) == [Op(Insert, [121])];
  assert Walk(A, B, T, 0, 0) == [Op(Delete, [120]), Op(Insert, [121])];
  assert Merge([Op(Insert, [121])]) == [Op(Insert, [121])];
}

// Round 2 with an upper-case "SHA256:" prefix and upper-case hex is linked; with 63 hex digits it is malformed.
lemma WitnessDigest()
  ensures Chain(ANum(2.0), AText(U("SHA256:") + seq(64, i => 65))) == (U("LINKED"), NoText)
  ensures Chain(ANum(2.0), AText(U("SHA256:") + seq(63, i => 65))) == (U("REJECTED"), AText(U("prior_round_digest_malformed")))
  ensures Chain(ANum(1.0), AText(seq(64, i => 65))) == (U("REJECTED"), AText(U("round_1_must_not_declare_prior_round_digest")))
{
  var t := U("SHA256:") + seq(64, i => 65);
  var t2 := U("SHA256:") + seq(63, i => 65);
  assert U("SHA256:") == [83, 72, 65, 50, 53, 54, 58];
  WsSame();
  LTrimFixed(t); LDigest(t);
  assert SDigestOk(t);
  LTrimFixed(t2); LDigest(t2);
  assert !SDigestOk(t2);
}
