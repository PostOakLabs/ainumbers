// Model of compute() in art-533-mra-remediation-closure-register.
// Text is a sequence of UTF-16 code units (seq<int>).

datatype Opt<T> = None | Some(v: T)
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

datatype Ms = Ms(mid: seq<int>, desc: seq<int>, req: seq<int>, mstatus: seq<int>, closedAt: Opt<seq<int>>, evidence: seq<(Opt<seq<int>>, Opt<seq<int>>)>)
datatype Det = Det(iid: seq<int>, ctext: seq<int>, cdate: Opt<seq<int>>, total: int, valid: int, ms: seq<Ms>, cstatus: seq<int>, odays: int, root: bool, decision: seq<int>, hanote: seq<int>)
datatype Rej = Rej(where: seq<int>, reason: seq<int>, supplied: J)
datatype Out = Unsupported | Out(gate: Opt<seq<int>>, ran: bool, reason: Opt<seq<int>>, regId: seq<int>, evalAt: Opt<seq<int>>, grace: Opt<real>, issueCount: int, dets: seq<Det>, closed: int, open: int, overdue: int, rejected: seq<Rej>, note: seq<int>)
datatype DR = DNull | DMs(ms: int) | DUnsup

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// ---- JSON member access (a value that is not a plain object has none of the members read)
function Look(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> decreases |o| { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Look(o[1..], k) }
function Get(v: Opt<J>, k: seq<int>): Opt<J> { if v.Some? && v.v.JObj? then Look(v.v.o, k) else None }
function ArrOf(v: Opt<J>): seq<J> { if v.Some? && v.v.JArr? then v.v.a else [] }

// ---- String.prototype.trim white space and line terminators
function WS(c: int): bool { c == 9 || c == 10 || c == 11 || c == 12 || c == 13 || c == 32 || c == 160 || c == 5760 || (8192 <= c <= 8202) || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279 }
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && WS(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && WS(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }
function NES(v: Opt<J>): Opt<seq<int>> { if v.Some? && v.v.JStr? && Trim(v.v.s) != [] then Some(Trim(v.v.s)) else None }
function TxtOr(v: Opt<J>): seq<int> { if NES(v).Some? then NES(v).v else [] }

// ---- /^sha256:[0-9a-f]{64}$/
function IsHex(c: int): bool { 48 <= c <= 57 || 97 <= c <= 102 }
function AllHex(s: seq<int>): bool decreases |s| { |s| == 0 || (IsHex(s[0]) && AllHex(s[1..])) }
function IsCommit(s: seq<int>): bool { |s| == 71 && s[..7] == U("sha256:") && AllHex(s[7..]) }

// ---- Date.parse for the ISO forms; DUnsup marks text the model does not read
function IsDig(c: int): bool { 48 <= c <= 57 }
function Digs(s: seq<int>, i: int, n: nat): bool requires 0 <= i { i + n <= |s| && forall k :: i <= k < i + n ==> IsDig(s[k]) }
function Num(s: seq<int>, i: int, n: nat): int requires 0 <= i && i + n <= |s| decreases n { if n == 0 then 0 else Num(s, i, n - 1) * 10 + (s[i + n - 1] - 48) }
function DigRun(s: seq<int>, i: int): nat requires 0 <= i <= |s| decreases |s| - i { if i < |s| && IsDig(s[i]) then 1 + DigRun(s, i + 1) else 0 }
lemma DigRunBound(s: seq<int>, i: int) requires 0 <= i <= |s| ensures i + DigRun(s, i) <= |s| decreases |s| - i { if i < |s| && IsDig(s[i]) { DigRunBound(s, i + 1); } }
function AllZero(s: seq<int>, i: int, n: nat): bool requires 0 <= i && i + n <= |s| { forall k :: i <= k < i + n ==> s[k] == 48 }
function HasDig(s: seq<int>): bool { exists i :: 0 <= i < |s| && IsDig(s[i]) }

function DaysFromCivil(y: int, m: int): int {
  var yy := if m <= 2 then y - 1 else y;
  var era := yy / 400;
  var yoe := yy - era * 400;
  var mp := if m > 2 then m - 3 else m + 9;
  var doy := (153 * mp + 2) / 5;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}
function Finish(y: int, mo: int, d: int, hh: int, mi: int, ss: int, frac: int, fz: bool, off: int): DR {
  if mo < 1 || mo > 12 || d < 1 || d > 31 || hh > 24 || mi > 59 || ss > 59 || (hh == 24 && (mi != 0 || ss != 0 || !fz)) then DNull
  else
    var ms := (DaysFromCivil(y, mo) + d - 1) * 86400000 + hh * 3600000 + mi * 60000 + ss * 1000 + frac - off * 60000;
    if ms < -8640000000000000 || ms > 8640000000000000 then DNull else DMs(ms)
}
function YearPart(s: seq<int>): Opt<(int, int)> {
  if Digs(s, 0, 4) then Some((Num(s, 0, 4), 4))
  else if |s| >= 7 && (s[0] == 43 || s[0] == 45) && Digs(s, 1, 6) then
    (if s[0] == 45 && Num(s, 1, 6) == 0 then None else Some(((if s[0] == 43 then 1 else -1) * Num(s, 1, 6), 7)))
  else None
}
function Frac(s: seq<int>, i: int, k: nat): int requires 0 <= i && i + k <= |s| && k >= 1 {
  if k >= 3 then Num(s, i, 3) else if k == 2 then Num(s, i, 2) * 10 else Num(s, i, 1) * 100
}
function ParseIso(s: seq<int>): DR {
  var yp := YearPart(s);
  if yp.None? then DUnsup else
  var y := yp.v.0; var p := yp.v.1;
  if p > |s| then DUnsup else
  var hasM := p < |s| && s[p] == 45;
  if hasM && !Digs(s, p + 1, 2) then DUnsup else
  var mo := if hasM then Num(s, p + 1, 2) else 1;
  var p2 := if hasM then p + 3 else p;
  var hasD := hasM && p2 < |s| && s[p2] == 45;
  if hasD && !Digs(s, p2 + 1, 2) then DUnsup else
  var d := if hasD then Num(s, p2 + 1, 2) else 1;
  var p3 := if hasD then p2 + 3 else p2;
  if p3 == |s| then Finish(y, mo, d, 0, 0, 0, 0, true, 0)
  else if s[p3] != 84 || !(Digs(s, p3 + 1, 2) && p3 + 6 <= |s| && s[p3 + 3] == 58 && Digs(s, p3 + 4, 2)) then DUnsup else
  var hh := Num(s, p3 + 1, 2); var mi := Num(s, p3 + 4, 2);
  var p4 := p3 + 6;
  var hasS := p4 < |s| && s[p4] == 58;
  if hasS && !Digs(s, p4 + 1, 2) then DUnsup else
  var ss := if hasS then Num(s, p4 + 1, 2) else 0;
  var p5 := if hasS then p4 + 3 else p4;
  var hasF := hasS && p5 < |s| && s[p5] == 46;
  var k := if hasF then DigRun(s, p5 + 1) else 0;
  DigRunBoundL(s, p5, hasF);
  if hasF && k == 0 then DUnsup else
  var frac := if hasF then Frac(s, p5 + 1, k) else 0;
  var fz := !hasF || AllZero(s, p5 + 1, k);
  var p6 := if hasF then p5 + 1 + k else p5;
  if p6 >= |s| then DUnsup
  else if s[p6] == 90 then (if p6 + 1 == |s| then Finish(y, mo, d, hh, mi, ss, frac, fz, 0) else DUnsup)
  else if (s[p6] == 43 || s[p6] == 45) && p6 + 6 == |s| && Digs(s, p6 + 1, 2) && s[p6 + 3] == 58 && Digs(s, p6 + 4, 2) then
    var oh := Num(s, p6 + 1, 2); var om := Num(s, p6 + 4, 2);
    if oh > 23 || om > 59 then DNull else Finish(y, mo, d, hh, mi, ss, frac, fz, (if s[p6] == 43 then 1 else -1) * (oh * 60 + om))
  else DUnsup
}
lemma DigRunBoundL(s: seq<int>, p5: int, hasF: bool) requires 0 <= p5 && (hasF ==> p5 < |s|) ensures hasF ==> p5 + 1 + DigRun(s, p5 + 1) <= |s| { if hasF { DigRunBound(s, p5 + 1); } }

function ParseDate(v: Opt<J>): DR {
  if v.None? || v.v.JNull? || v.v.JBool? then DNull
  else if v.v.JStr? then (if v.v.s == [] || !HasDig(v.v.s) then DNull else ParseIso(v.v.s))
  else if v.v.JNum? then (if v.v.r == v.v.r.Floor as real && 1000.0 <= v.v.r <= 9999.0 then Finish(v.v.r.Floor, 1, 1, 0, 0, 0, 0, true, 0) else DUnsup)
  else DUnsup
}

// ---- Date.prototype.toISOString
function Pad(n: int, w: nat): seq<int> decreases w { if w == 0 then [] else Pad(n / 10, w - 1) + [48 + n % 10] }
function IntText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else IntText(n / 10) + [48 + n % 10] }
function ToISO(ms: int): seq<int> {
  var z := ms / 86400000 + 719468; var r := ms % 86400000;
  var era := z / 146097; var doe := z - era * 146097;
  var yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
  var y0 := yoe + era * 400; var doy := doe - (365 * yoe + yoe / 4 - yoe / 100);
  var mp := (5 * doy + 2) / 153; var d := doy - (153 * mp + 2) / 5 + 1; var m := if mp < 10 then mp + 3 else mp - 9;
  var y := if m <= 2 then y0 + 1 else y0;
  var yt := if 0 <= y <= 9999 then Pad(y, 4) else (if y > 9999 then [43] + Pad(y, 6) else [45] + Pad(-y, 6));
  yt + [45] + Pad(m, 2) + [45] + Pad(d, 2) + [84] + Pad(r / 3600000, 2) + [58] + Pad((r / 60000) % 60, 2) + [58] + Pad((r / 1000) % 60, 2) + [46] + Pad(r % 1000, 3) + [90]
}

// ---- Math.floor((evalMs - committedMs) / 86400000), in exact arithmetic
function DaysLate(e: int, c: int): int requires e > c { (e - c) / 86400000 }

// ---- kernel
function SCHEME(): seq<int> { U("sha256-salted@1") }
function OPEN(): seq<int> { U("open") }
function CLOSED(): seq<int> { U("closed") }
function OVERDUE(): seq<int> { U("overdue") }
function S_OPEN(): seq<int> { U("open") }
function S_MISSING(): seq<int> { U("closed_missing_evidence") }
function S_INVALID(): seq<int> { U("closed_invalid_evidence") }
function S_VALID(): seq<int> { U("closed_valid_evidence") }
function HOLD(): seq<int> { U("hold") }
function ESC(): seq<int> { U("escalate") }
function REV(): seq<int> { U("review_required") }
function AUTO(): seq<int> { U("auto_pass") }

function Grace(pp: Opt<J>): Opt<real> { var g := Get(pp, U("overdue_grace_days")); if g.Some? && g.v.JNum? && g.v.r == g.v.r.Floor as real && g.v.r >= 0.0 then Some(g.v.r) else None }
function IdOf(r: J): seq<int> { TxtOr(Get(Some(r), U("issue_id"))) }
function KeyOf(r: J): seq<int> { TxtOr(Get(Some(r), U("milestone_id"))) }

function AccIss(iss: seq<J>): seq<J> decreases |iss| { if |iss| == 0 then [] else (if IsCommit(IdOf(iss[0])) then [iss[0]] else []) + AccIss(iss[1..]) }
function MatchRows(rem: seq<J>, iid: seq<int>, key: seq<int>): seq<J> decreases |rem| {
  if |rem| == 0 then [] else (if IsCommit(IdOf(rem[0])) && IdOf(rem[0]) == iid && KeyOf(rem[0]) == key then [rem[0]] else []) + MatchRows(rem[1..], iid, key)
}
function RejList(xs: seq<J>, i: nat, head: seq<int>): seq<Rej> decreases |xs| {
  if |xs| == 0 then [] else
  (if IsCommit(IdOf(xs[0])) then [] else [Rej(head + IntText(i) + U("].issue_id"), RC(), if IdOf(xs[0]) == [] then JNull else JStr(IdOf(xs[0])))]) + RejList(xs[1..], i + 1, head)
}
function Earliest(rows: seq<J>): Opt<(J, int)> decreases |rows| {
  if |rows| == 0 then None else
  var rest := Earliest(rows[1..]);
  var pd := ParseDate(Get(Some(rows[0]), U("closed_at")));
  if pd.DMs? && (rest.None? || pd.ms <= rest.v.1) then Some((rows[0], pd.ms)) else rest
}
function EvFilter(xs: seq<J>): seq<J> decreases |xs| { if |xs| == 0 then [] else (if xs[0].JObj? || xs[0].JArr? then [xs[0]] else []) + EvFilter(xs[1..]) }
function EvOut(e: J): (Opt<seq<int>>, Opt<seq<int>>) { (NES(Get(Some(e), U("evidence_id"))), NES(Get(Some(e), U("evidence_type")))) }

function ClOf(m: J, rem: seq<J>, iid: seq<int>): Opt<(J, int)> { Earliest(MatchRows(rem, iid, TxtOr(Get(Some(m), U("milestone_id"))))) }
function EvOf(cl: Opt<(J, int)>): seq<J> { if cl.Some? then EvFilter(ArrOf(Get(Some(cl.v.0), U("evidence")))) else [] }
function EvSeq(ev: seq<J>): seq<(Opt<seq<int>>, Opt<seq<int>>)> { seq(|ev|, k requires 0 <= k < |ev| => EvOut(ev[k])) }
predicate Hit(ev: seq<J>, req: seq<int>) { exists k :: 0 <= k < |ev| && NES(Get(Some(ev[k]), U("evidence_type"))) == Some(req) }
function StOf(cl: Opt<(J, int)>, ev: seq<J>, req: seq<int>): seq<int> { if cl.None? then S_OPEN() else if |ev| == 0 then S_MISSING() else if !Hit(ev, req) then S_INVALID() else S_VALID() }
opaque function MsOf(m: J, rem: seq<J>, iid: seq<int>): Ms {
  var req := TxtOr(Get(Some(m), U("required_evidence_type")));
  var cl := ClOf(m, rem, iid);
  var ev := EvOf(cl);
  Ms(TxtOr(Get(Some(m), U("milestone_id"))), TxtOr(Get(Some(m), U("description"))), req, StOf(cl, ev, req), if cl.Some? then Some(ToISO(cl.v.1)) else None, EvSeq(ev))
}
function CountValid(ms: seq<Ms>): int decreases |ms| { if |ms| == 0 then 0 else (if ms[0].mstatus == S_VALID() then 1 else 0) + CountValid(ms[1..]) }

opaque function DetOf(iss: J, rem: seq<J>, ev: DR, g: real): Det {
  var iid := IdOf(iss);
  var cd := ParseDate(Get(Some(iss), U("committed_date")));
  var mins := ArrOf(Get(Some(iss), U("milestones")));
  var ms := seq(|mins|, k requires 0 <= k < |mins| => MsOf(mins[k], rem, iid));
  var valid := CountValid(ms);
  var allv := |ms| > 0 && valid == |ms|;
  var overdue := !allv && cd.DMs? && ev.DMs? && ev.ms > cd.ms;
  var od := if overdue then DaysLate(ev.ms, cd.ms) else 0;
  var pastG := overdue && (od as real) > g;
  var cs := if allv then CLOSED() else if overdue then OVERDUE() else OPEN();
  var rv := Get(Some(iss), U("root_cause_identified"));
  var root := if rv.Some? && rv.v.JBool? then rv.v.b else true;
  var dec := if !root then HOLD() else if allv then AUTO() else if pastG then ESC() else REV();
  Det(iid, TxtOr(Get(Some(iss), U("commitment_text"))), if cd.DMs? then Some(ToISO(cd.ms)) else None, |ms|, valid, ms, cs, od, root, dec, HA())
}
function CountCS(ds: seq<Det>, c: seq<int>): int decreases |ds| { if |ds| == 0 then 0 else (if ds[0].cstatus == c then 1 else 0) + CountCS(ds[1..], c) }
function Rollup(ds: seq<Det>): seq<int> {
  if exists k :: 0 <= k < |ds| && ds[k].decision == HOLD() then HOLD()
  else if exists k :: 0 <= k < |ds| && ds[k].decision == ESC() then ESC()
  else if exists k :: 0 <= k < |ds| && ds[k].decision == REV() then REV()
  else AUTO()
}

predicate SupIss(iss: J, rem: seq<J>) {
  ParseDate(Get(Some(iss), U("committed_date"))) != DUnsup &&
  var mins := ArrOf(Get(Some(iss), U("milestones")));
  forall k :: 0 <= k < |mins| ==> var rows := MatchRows(rem, IdOf(iss), TxtOr(Get(Some(mins[k]), U("milestone_id")))); forall j :: 0 <= j < |rows| ==> ParseDate(Get(Some(rows[j]), U("closed_at"))) != DUnsup
}
predicate Sup(pp: Opt<J>) {
  ParseDate(Get(pp, U("evaluated_at"))) != DUnsup &&
  (Grace(pp).None? || (|ArrOf(Get(pp, U("issues")))| > 0 && NES(Get(pp, U("issue_id_commitment_scheme"))) != Some(SCHEME())) ||
   var acc := AccIss(ArrOf(Get(pp, U("issues")))); var rem := ArrOf(Get(pp, U("remediation_status"))); forall k :: 0 <= k < |acc| ==> SupIss(acc[k], rem))
}

opaque function Compute(pp: Opt<J>): Out {
  if !Sup(pp) then Unsupported else
  var reg := TxtOr(Get(pp, U("register_id")));
  var evd := ParseDate(Get(pp, U("evaluated_at")));
  var evText := if evd.DMs? then Some(ToISO(evd.ms)) else None;
  var g := Grace(pp);
  var gv := Get(pp, U("overdue_grace_days"));
  if g.None? then Out(None, false, Some(U("overdue_grace_days_not_declared")), reg, evText, None, 0, [], 0, 0, 0, [Rej(U("overdue_grace_days"), R1(), if gv.None? then JNull else gv.v)], NOTE())
  else
  var iss := ArrOf(Get(pp, U("issues")));
  var rem := ArrOf(Get(pp, U("remediation_status")));
  var sch := NES(Get(pp, U("issue_id_commitment_scheme")));
  if |iss| > 0 && sch != Some(SCHEME()) then Out(None, false, Some(U("issue_id_commitment_scheme_missing_or_invalid")), reg, evText, g, 0, [], 0, 0, 0, [Rej(U("issue_id_commitment_scheme"), R2(), if sch.None? then JNull else JStr(sch.v))], NOTE())
  else
  var acc := AccIss(iss);
  var dets := seq(|acc|, k requires 0 <= k < |acc| => DetOf(acc[k], rem, evd, g.v));
  Out(Some(Rollup(dets)), true, None, reg, evText, g, |dets|, dets, CountCS(dets, CLOSED()), CountCS(dets, OPEN()), CountCS(dets, OVERDUE()), RejList(rem, 0, U("remediation_status[")) + RejList(iss, 0, U("issues[")), NOTE())
}
function NOTE(): seq<int> { U("Deterministic consent-order/MRA remediation-closure register over a caller-declared issue/commitment set, milestone list, and remediation-status feed, evaluated against each issue\'s own committed_date. Reuses the art-491-ro-remediation-closure cutoff-vs-evaluated arithmetic unchanged, retargeted from a certification-period cut-off to a per-issue committed_date. This tool tracks closure and computes a routing decision only; it never itself determines that remediation was appropriate, timely, or sustainable -- that judgment is a named human\'s \U{00a7}27 approval record.") }
function HA(): seq<int> { U("Not yet an approval record. A human reviewer/approver MAY later create a separate, signed approval record over this artifact\'s execution_hash + this issue_id; this kernel does not fabricate or reserve a mutable slot for that record inside its own hashed output.") }
function R1(): seq<int> { U("absent or not a non-negative integer -- a grace window must be declared, never defaulted") }
function R2(): seq<int> { U("must be exactly \"sha256-salted@1\" (SPEC.md \U{00a7}25.1) -- an MRA/consent-order issue id is a low-entropy enumerable identifier and a bare digest is barred") }
function RC(): seq<int> { U("not a well-formed sha256-salted@1 commitment") }

// ================= specification helpers (separate from the model's functions)
function Iss(pp: Opt<J>): seq<J> { ArrOf(Get(pp, U("issues"))) }
function Rem(pp: Opt<J>): seq<J> { ArrOf(Get(pp, U("remediation_status"))) }
function EvD(pp: Opt<J>): DR { ParseDate(Get(pp, U("evaluated_at"))) }
function CdOf(x: J): DR { ParseDate(Get(Some(x), U("committed_date"))) }
predicate SHex(s: seq<int>) { |s| == 71 && s[..7] == U("sha256:") && forall j :: 7 <= j < 71 ==> (48 <= s[j] <= 57 || 97 <= s[j] <= 102) }
function SAcc(xs: seq<J>): seq<J> decreases |xs| { if |xs| == 0 then [] else SAcc(xs[..|xs| - 1]) + (if SHex(TxtOr(Get(Some(xs[|xs| - 1]), U("issue_id")))) then [xs[|xs| - 1]] else []) }
function SCnt(ds: seq<Det>, c: seq<int>): int decreases |ds| { if |ds| == 0 then 0 else SCnt(ds[..|ds| - 1], c) + (if ds[|ds| - 1].cstatus == c then 1 else 0) }
function SCntV(ms: seq<Ms>): int decreases |ms| { if |ms| == 0 then 0 else SCntV(ms[..|ms| - 1]) + (if ms[|ms| - 1].mstatus == U("closed_valid_evidence") then 1 else 0) }
function SMid(m: J): seq<int> { TxtOr(Get(Some(m), U("milestone_id"))) }
function SReq(m: J): seq<int> { TxtOr(Get(Some(m), U("required_evidence_type"))) }
function SMins(x: J): seq<J> { ArrOf(Get(Some(x), U("milestones"))) }
function SMatch(rem: seq<J>, iid: seq<int>, key: seq<int>): seq<J> decreases |rem| {
  if |rem| == 0 then [] else (if SHex(IdOf(rem[0])) && IdOf(rem[0]) == iid && KeyOf(rem[0]) == key then [rem[0]] else []) + SMatch(rem[1..], iid, key)
}
function SEarliest(rows: seq<J>): Opt<(J, int)> decreases |rows| {
  if |rows| == 0 then None else
  var rest := SEarliest(rows[1..]);
  var pd := ParseDate(Get(Some(rows[0]), U("closed_at")));
  if pd.DMs? && (rest.None? || pd.ms <= rest.v.1) then Some((rows[0], pd.ms)) else rest
}
function SEvFilter(xs: seq<J>): seq<J> decreases |xs| { if |xs| == 0 then [] else (if xs[0].JObj? || xs[0].JArr? then [xs[0]] else []) + SEvFilter(xs[1..]) }
function SEvOut(e: J): (Opt<seq<int>>, Opt<seq<int>>) { (NES(Get(Some(e), U("evidence_id"))), NES(Get(Some(e), U("evidence_type")))) }
function SEvSeq(ev: seq<J>): seq<(Opt<seq<int>>, Opt<seq<int>>)> { seq(|ev|, k requires 0 <= k < |ev| => SEvOut(ev[k])) }
predicate SHit(ev: seq<J>, req: seq<int>) { exists k :: 0 <= k < |ev| && NES(Get(Some(ev[k]), U("evidence_type"))) == Some(req) }
function SClOf(x: J, m: J, rem: seq<J>): Opt<(J, int)> { SEarliest(SMatch(rem, IdOf(x), SMid(m))) }
function SEvOf(cl: Opt<(J, int)>): seq<J> { if cl.Some? then SEvFilter(ArrOf(Get(Some(cl.v.0), U("evidence")))) else [] }
function SStatus(cl: Opt<(J, int)>, ev: seq<J>, req: seq<int>): seq<int> { if cl.None? then U("open") else if |ev| == 0 then U("closed_missing_evidence") else if !SHit(ev, req) then U("closed_invalid_evidence") else U("closed_valid_evidence") }
function SMs(x: J, m: J, rem: seq<J>): Ms {
  var req := SReq(m);
  var cl := SClOf(x, m, rem);
  var ev := SEvOf(cl);
  Ms(SMid(m), TxtOr(Get(Some(m), U("description"))), req, SStatus(cl, ev, req), if cl.Some? then Some(ToISO(cl.v.1)) else None, SEvSeq(ev))
}
function SMsList(x: J, rem: seq<J>): seq<Ms> { seq(|SMins(x)|, j requires 0 <= j < |SMins(x)| => SMs(x, SMins(x)[j], rem)) }
function SRejA(xs: seq<J>, i: nat, head: seq<int>): seq<Rej> decreases |xs| {
  if |xs| == 0 then [] else
  (if SHex(IdOf(xs[0])) then [] else [Rej(head + IntText(i) + U("].issue_id"), U("not a well-formed sha256-salted@1 commitment"), if IdOf(xs[0]) == [] then JNull else JStr(IdOf(xs[0])))]) + SRejA(xs[1..], i + 1, head)
}
function SRejs(pp: Opt<J>): seq<Rej> { SRejA(Rem(pp), 0, U("remediation_status[")) + SRejA(Iss(pp), 0, U("issues[")) }
function SNOTE(): seq<int> { U("Deterministic consent-order/MRA remediation-closure register over a caller-declared issue/commitment set, milestone list, and remediation-status feed, evaluated against each issue's own committed_date. Reuses the art-491-ro-remediation-closure cutoff-vs-evaluated arithmetic unchanged, retargeted from a certification-period cut-off to a per-issue committed_date. This tool tracks closure and computes a routing decision only; it never itself determines that remediation was appropriate, timely, or sustainable -- that judgment is a named human's \U{00a7}27 approval record.") }
function SHANOTE(): seq<int> { U("Not yet an approval record. A human reviewer/approver MAY later create a separate, signed approval record over this artifact's execution_hash + this issue_id; this kernel does not fabricate or reserve a mutable slot for that record inside its own hashed output.") }

// ================= lemmas
lemma HexEq(s: seq<int>) ensures AllHex(s) <==> forall j :: 0 <= j < |s| ==> IsHex(s[j]) decreases |s| { if |s| > 0 { HexEq(s[1..]); assert forall j :: 1 <= j < |s| ==> s[j] == s[1..][j - 1]; } }
lemma CommitEq(s: seq<int>) ensures IsCommit(s) <==> SHex(s) { if |s| == 71 { HexEq(s[7..]); assert forall j :: 7 <= j < 71 ==> s[j] == s[7..][j - 7]; } }
lemma AccSnoc(a: seq<J>, x: J) ensures AccIss(a + [x]) == AccIss(a) + (if IsCommit(IdOf(x)) then [x] else []) decreases |a| { if |a| > 0 { assert (a + [x])[1..] == a[1..] + [x]; AccSnoc(a[1..], x); } }
lemma AccEq(xs: seq<J>) ensures AccIss(xs) == SAcc(xs) decreases |xs| { if |xs| > 0 { var a := xs[..|xs| - 1]; assert xs == a + [xs[|xs| - 1]]; AccEq(a); AccSnoc(a, xs[|xs| - 1]); CommitEq(IdOf(xs[|xs| - 1])); } }
lemma RejLen(xs: seq<J>, i: nat, h: seq<int>) ensures |RejList(xs, i, h)| == |xs| - |AccIss(xs)| && forall j :: 0 <= j < |RejList(xs, i, h)| ==> RejList(xs, i, h)[j].reason == RC() decreases |xs| { if |xs| > 0 { RejLen(xs[1..], i + 1, h); } }
lemma CntSnoc(a: seq<Det>, x: Det, c: seq<int>) ensures CountCS(a + [x], c) == CountCS(a, c) + (if x.cstatus == c then 1 else 0) decreases |a| { if |a| > 0 { assert (a + [x])[1..] == a[1..] + [x]; CntSnoc(a[1..], x, c); } }
lemma CntEq(ds: seq<Det>, c: seq<int>) ensures CountCS(ds, c) == SCnt(ds, c) decreases |ds| { if |ds| > 0 { var a := ds[..|ds| - 1]; assert ds == a + [ds[|ds| - 1]]; CntEq(a, c); CntSnoc(a, ds[|ds| - 1], c); } }
lemma CntSum(ds: seq<Det>) requires forall k :: 0 <= k < |ds| ==> ds[k].cstatus == CLOSED() || ds[k].cstatus == OPEN() || ds[k].cstatus == OVERDUE() ensures CountCS(ds, CLOSED()) + CountCS(ds, OPEN()) + CountCS(ds, OVERDUE()) == |ds| decreases |ds| { if |ds| > 0 { CntSum(ds[1..]); } }
lemma VSnoc(a: seq<Ms>, x: Ms) ensures CountValid(a + [x]) == CountValid(a) + (if x.mstatus == S_VALID() then 1 else 0) decreases |a| { if |a| > 0 { assert (a + [x])[1..] == a[1..] + [x]; VSnoc(a[1..], x); } }
lemma VEq(ms: seq<Ms>) ensures CountValid(ms) == SCntV(ms) && 0 <= CountValid(ms) <= |ms| && (CountValid(ms) == |ms| <==> forall j :: 0 <= j < |ms| ==> ms[j].mstatus == S_VALID()) decreases |ms| { if |ms| > 0 { var a := ms[..|ms| - 1]; assert ms == a + [ms[|ms| - 1]]; VEq(a); VSnoc(a, ms[|ms| - 1]); } }
lemma TrimLFirst(s: seq<int>) ensures TrimL(s) == [] || !WS(TrimL(s)[0]) decreases |s| { if |s| > 0 && WS(s[0]) { TrimLFirst(s[1..]); } }
lemma TrimRProps(s: seq<int>) ensures |TrimR(s)| <= |s| && TrimR(s) == s[..|TrimR(s)|] && (TrimR(s) == [] || !WS(TrimR(s)[|TrimR(s)| - 1])) decreases |s| { if |s| > 0 && WS(s[|s| - 1]) { TrimRProps(s[..|s| - 1]); } }
lemma TrimEdge(s: seq<int>) ensures Trim(s) == [] || (!WS(Trim(s)[0]) && !WS(Trim(s)[|Trim(s)| - 1])) { TrimLFirst(s); TrimRProps(TrimL(s)); }
lemma NESEdge(v: Opt<J>) ensures NES(v).Some? ==> NES(v).v != [] && !WS(NES(v).v[0]) && !WS(NES(v).v[|NES(v).v| - 1]) { if v.Some? && v.v.JStr? { TrimEdge(v.v.s); } }
lemma TxtEdge(v: Opt<J>) ensures TxtOr(v) == [] || (!WS(TxtOr(v)[0]) && !WS(TxtOr(v)[|TxtOr(v)| - 1])) { NESEdge(v); }
lemma IdShape(x: J) requires IsCommit(IdOf(x)) ensures SHex(IdOf(x)) { CommitEq(IdOf(x)); }

predicate TrimmedOpt(t: Opt<seq<int>>) { t.Some? ==> t.v != [] && !WS(t.v[0]) && !WS(t.v[|t.v| - 1]) }
opaque predicate MsOK(x: Ms) {
  (x.mstatus == U("open") <==> x.closedAt.None?) && (x.closedAt.None? ==> x.evidence == []) &&
  (x.closedAt.Some? ==> (x.mstatus == U("closed_missing_evidence") <==> x.evidence == [])) &&
  (x.closedAt.Some? && x.evidence != [] ==> (x.mstatus == U("closed_valid_evidence") <==> exists i :: 0 <= i < |x.evidence| && x.evidence[i].1 == Some(x.req))) &&
  (x.mstatus == U("open") || x.mstatus == U("closed_missing_evidence") || x.mstatus == U("closed_invalid_evidence") || x.mstatus == U("closed_valid_evidence")) &&
  (forall i :: 0 <= i < |x.evidence| ==> TrimmedOpt(x.evidence[i].0) && TrimmedOpt(x.evidence[i].1))
}
lemma EvSeqTrim(ev: seq<J>) ensures forall i :: 0 <= i < |EvSeq(ev)| ==> TrimmedOpt(EvSeq(ev)[i].0) && TrimmedOpt(EvSeq(ev)[i].1) {
  forall i | 0 <= i < |ev| ensures TrimmedOpt(EvSeq(ev)[i].0) && TrimmedOpt(EvSeq(ev)[i].1) { NESEdge(Get(Some(ev[i]), U("evidence_id"))); NESEdge(Get(Some(ev[i]), U("evidence_type"))); }
}
lemma HitEq(ev: seq<J>, req: seq<int>) ensures Hit(ev, req) <==> exists i :: 0 <= i < |EvSeq(ev)| && EvSeq(ev)[i].1 == Some(req) {
  if Hit(ev, req) { var k :| 0 <= k < |ev| && NES(Get(Some(ev[k]), U("evidence_type"))) == Some(req); assert EvSeq(ev)[k].1 == Some(req); }
}
lemma MsFacts(m: J, rem: seq<J>, iid: seq<int>) ensures MsOK(MsOf(m, rem, iid)) {
  reveal MsOf(); reveal MsOK();
  var req := TxtOr(Get(Some(m), U("required_evidence_type")));
  var ev := EvOf(ClOf(m, rem, iid));
  EvSeqTrim(ev); HitEq(ev, req); StatusDistinct();
}
lemma StatusDistinct() ensures S_OPEN() != S_MISSING() && S_OPEN() != S_INVALID() && S_OPEN() != S_VALID() && S_MISSING() != S_INVALID() && S_MISSING() != S_VALID() && S_INVALID() != S_VALID() {
  assert |S_OPEN()| == 4 && |S_MISSING()| == 23 && |S_INVALID()| == 23 && |S_VALID()| == 21;
  assert S_MISSING()[7] == 109 && S_INVALID()[7] == 105;
}

lemma DetFacts(iss: J, rem: seq<J>, ev: DR, g: real)
  ensures var d := DetOf(iss, rem, ev, g); d.total == |ArrOf(Get(Some(iss), U("milestones")))| && d.total == |d.ms| && d.valid == SCntV(d.ms) && 0 <= d.valid <= d.total
  ensures var d := DetOf(iss, rem, ev, g); d.root == (Get(Some(iss), U("root_cause_identified")) != Some(JBool(false))) && d.iid == IdOf(iss)
  ensures var d := DetOf(iss, rem, ev, g); d.cstatus == U("closed") <==> d.ms != [] && forall j :: 0 <= j < |d.ms| ==> d.ms[j].mstatus == U("closed_valid_evidence")
  ensures var d := DetOf(iss, rem, ev, g); d.cstatus == U("overdue") <==> d.cstatus != U("closed") && CdOf(iss).DMs? && ev.DMs? && ev.ms > CdOf(iss).ms
  ensures var d := DetOf(iss, rem, ev, g); (d.cstatus == U("closed") || d.cstatus == U("overdue") || d.cstatus == U("open")) && d.odays >= 0 && (d.cstatus == U("overdue") || d.odays == 0)
  ensures var d := DetOf(iss, rem, ev, g); d.cstatus == U("overdue") && ev.DMs? && CdOf(iss).DMs? ==> d.odays == (ev.ms - CdOf(iss).ms) / 86400000
  ensures var d := DetOf(iss, rem, ev, g); (d.decision == U("hold") <==> !d.root) && (d.decision == U("auto_pass") <==> d.root && d.cstatus == U("closed")) && (d.decision == U("escalate") <==> d.root && d.cstatus == U("overdue") && d.odays as real > g)
  ensures var d := DetOf(iss, rem, ev, g); d.decision == U("hold") || d.decision == U("escalate") || d.decision == U("review_required") || d.decision == U("auto_pass")
  ensures var d := DetOf(iss, rem, ev, g); d.cdate.Some? <==> CdOf(iss).DMs?
  ensures var d := DetOf(iss, rem, ev, g); forall j :: 0 <= j < |d.ms| ==> d.ms[j] == MsOf(ArrOf(Get(Some(iss), U("milestones")))[j], rem, IdOf(iss))
{
  reveal DetOf();
  var d := DetOf(iss, rem, ev, g);
  VEq(d.ms);
}
lemma AccAll(xs: seq<J>) ensures forall k :: 0 <= k < |AccIss(xs)| ==> IsCommit(IdOf(AccIss(xs)[k])) decreases |xs| { if |xs| > 0 { AccAll(xs[1..]); } }
lemma DetMs(iss: J, rem: seq<J>, ev: DR, g: real) ensures var d := DetOf(iss, rem, ev, g); |d.ms| == |ArrOf(Get(Some(iss), U("milestones")))| && forall j :: 0 <= j < |d.ms| ==> d.ms[j] == MsOf(ArrOf(Get(Some(iss), U("milestones")))[j], rem, IdOf(iss)) { reveal DetOf(); }
lemma DetAllMs(iss: J, rem: seq<J>, ev: DR, g: real) ensures var d := DetOf(iss, rem, ev, g); forall j :: 0 <= j < |d.ms| ==> MsOK(d.ms[j]) {
  DetMs(iss, rem, ev, g);
  var mins := ArrOf(Get(Some(iss), U("milestones")));
  forall j | 0 <= j < |mins| { MsFacts(mins[j], rem, IdOf(iss)); }
}
lemma GTop(pp: Opt<J>)
  ensures var o := Compute(pp); o.Unsupported? <==> !Sup(pp)
  ensures var o := Compute(pp); o.Out? ==> (o.ran <==> o.grace.Some? && (Iss(pp) == [] || NES(Get(pp, U("issue_id_commitment_scheme"))) == Some(U("sha256-salted@1"))))
  ensures var o := Compute(pp); o.Out? ==> (o.grace.Some? <==> Get(pp, U("overdue_grace_days")).Some? && Get(pp, U("overdue_grace_days")).v.JNum? && Get(pp, U("overdue_grace_days")).v.r >= 0.0 && Get(pp, U("overdue_grace_days")).v.r.Floor as real == Get(pp, U("overdue_grace_days")).v.r)
  ensures var o := Compute(pp); o.Out? && o.grace.Some? ==> Get(pp, U("overdue_grace_days")) == Some(JNum(o.grace.v))
  ensures var o := Compute(pp); o.Out? && !o.ran ==> o.gate.None? && o.dets == [] && o.issueCount == 0 && o.closed == 0 && o.open == 0 && o.overdue == 0 && |o.rejected| == 1
  ensures var o := Compute(pp); o.Out? && !o.ran ==> o.reason == Some(if o.grace.None? then U("overdue_grace_days_not_declared") else U("issue_id_commitment_scheme_missing_or_invalid"))
  ensures var o := Compute(pp); o.Out? && o.ran ==> o.reason.None? && o.gate.Some?
  ensures var o := Compute(pp); o.Out? ==> o.issueCount == |o.dets| && o.closed + o.open + o.overdue == |o.dets|
  ensures var o := Compute(pp); o.Out? && o.ran ==> |o.dets| == |SAcc(Iss(pp))|
  ensures var o := Compute(pp); o.Out? && o.ran ==> |o.rejected| == |Iss(pp)| - |SAcc(Iss(pp))| + |Rem(pp)| - |SAcc(Rem(pp))|
  ensures var o := Compute(pp); o.Out? && o.ran ==> forall j :: 0 <= j < |o.rejected| ==> o.rejected[j].reason == U("not a well-formed sha256-salted@1 commitment")
  ensures var o := Compute(pp); o.Out? ==> (o.evalAt.Some? <==> EvD(pp).DMs?)
  ensures var o := Compute(pp); o.Out? ==> o.regId == [] || (!WS(o.regId[0]) && !WS(o.regId[|o.regId| - 1]))
  ensures var o := Compute(pp); o.Out? ==> o.closed == SCnt(o.dets, U("closed"))
  ensures var o := Compute(pp); o.Out? ==> o.overdue == SCnt(o.dets, U("overdue"))
{
  reveal Compute();
  if Sup(pp) && Grace(pp).Some? && !(|Iss(pp)| > 0 && NES(Get(pp, U("issue_id_commitment_scheme"))) != Some(SCHEME())) {
    var acc := AccIss(Iss(pp)); AccEq(Iss(pp));
    var o := Compute(pp);
    assert |o.dets| == |acc| && forall k :: 0 <= k < |acc| ==> o.dets[k] == DetOf(acc[k], Rem(pp), EvD(pp), Grace(pp).v);
    AccEq(Rem(pp)); RejLen(Rem(pp), 0, U("remediation_status[")); RejLen(Iss(pp), 0, U("issues["));
    forall k | 0 <= k < |acc| ensures o.dets[k].cstatus == CLOSED() || o.dets[k].cstatus == OPEN() || o.dets[k].cstatus == OVERDUE() { DetFacts(acc[k], Rem(pp), EvD(pp), Grace(pp).v); }
    CntSum(o.dets); CntEq(o.dets, CLOSED()); CntEq(o.dets, OVERDUE());
  }
  TxtEdge(Get(pp, U("register_id")));
}
lemma GGate(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? && o.ran ==> (o.gate == Some(U("hold")) <==> exists k :: 0 <= k < |o.dets| && o.dets[k].decision == U("hold"))
  ensures var o := Compute(pp); o.Out? && o.ran ==> (o.gate == Some(U("auto_pass")) <==> forall k :: 0 <= k < |o.dets| ==> o.dets[k].decision == U("auto_pass"))
  ensures var o := Compute(pp); o.Out? && o.ran ==> (o.gate == Some(U("escalate")) <==> (forall k :: 0 <= k < |o.dets| ==> o.dets[k].decision != U("hold")) && exists k :: 0 <= k < |o.dets| && o.dets[k].decision == U("escalate"))
  ensures var o := Compute(pp); o.Out? && o.gate.Some? ==> o.gate.v == U("hold") || o.gate.v == U("escalate") || o.gate.v == U("review_required") || o.gate.v == U("auto_pass")
{
  reveal Compute();
  if Sup(pp) && Grace(pp).Some? && !(|Iss(pp)| > 0 && NES(Get(pp, U("issue_id_commitment_scheme"))) != Some(SCHEME())) {
    var acc := AccIss(Iss(pp)); AccEq(Iss(pp));
    var o := Compute(pp);
    assert |o.dets| == |acc| && forall k :: 0 <= k < |acc| ==> o.dets[k] == DetOf(acc[k], Rem(pp), EvD(pp), Grace(pp).v);
    forall k | 0 <= k < |acc| ensures o.dets[k].decision == HOLD() || o.dets[k].decision == ESC() || o.dets[k].decision == REV() || o.dets[k].decision == AUTO() { DetFacts(acc[k], Rem(pp), EvD(pp), Grace(pp).v); }
  }
}
lemma GDet(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.dets| ==> |o.dets[k].iid| == 71 && o.dets[k].iid[..7] == U("sha256:") && forall j :: 7 <= j < 71 ==> (48 <= o.dets[k].iid[j] <= 57 || 97 <= o.dets[k].iid[j] <= 102)
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].total == |ArrOf(Get(Some(SAcc(Iss(pp))[k]), U("milestones")))| && o.dets[k].total == |o.dets[k].ms|
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].root == (Get(Some(SAcc(Iss(pp))[k]), U("root_cause_identified")) != Some(JBool(false)))
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.dets| ==> o.dets[k].valid == SCntV(o.dets[k].ms) && 0 <= o.dets[k].valid <= o.dets[k].total
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.dets| ==> (o.dets[k].cstatus == U("closed") <==> o.dets[k].ms != [] && forall j :: 0 <= j < |o.dets[k].ms| ==> o.dets[k].ms[j].mstatus == U("closed_valid_evidence"))
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> (o.dets[k].cstatus == U("overdue") <==> o.dets[k].cstatus != U("closed") && CdOf(SAcc(Iss(pp))[k]).DMs? && EvD(pp).DMs? && EvD(pp).ms > CdOf(SAcc(Iss(pp))[k]).ms)
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.dets| ==> (o.dets[k].cstatus == U("closed") || o.dets[k].cstatus == U("overdue") || o.dets[k].cstatus == U("open")) && o.dets[k].odays >= 0 && (o.dets[k].cstatus == U("overdue") || o.dets[k].odays == 0)
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].cstatus == U("overdue") && EvD(pp).DMs? && CdOf(SAcc(Iss(pp))[k]).DMs? ==> o.dets[k].odays == (EvD(pp).ms - CdOf(SAcc(Iss(pp))[k]).ms) / 86400000
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.dets| ==> (o.dets[k].decision == U("hold") <==> !o.dets[k].root)
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.dets| ==> (o.dets[k].decision == U("auto_pass") <==> o.dets[k].root && o.dets[k].cstatus == U("closed"))
  ensures var o := Compute(pp); o.Out? && o.grace.Some? ==> forall k :: 0 <= k < |o.dets| ==> (o.dets[k].decision == U("escalate") <==> o.dets[k].root && o.dets[k].cstatus == U("overdue") && o.dets[k].odays as real > o.grace.v)
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.dets| ==> o.dets[k].decision == U("hold") || o.dets[k].decision == U("escalate") || o.dets[k].decision == U("review_required") || o.dets[k].decision == U("auto_pass")
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> (o.dets[k].cdate.Some? <==> CdOf(SAcc(Iss(pp))[k]).DMs?)
{
  reveal Compute();
  if Sup(pp) && Grace(pp).Some? && !(|Iss(pp)| > 0 && NES(Get(pp, U("issue_id_commitment_scheme"))) != Some(SCHEME())) {
    var acc := AccIss(Iss(pp)); AccEq(Iss(pp));
    var o := Compute(pp);
    assert |o.dets| == |acc| && forall k :: 0 <= k < |acc| ==> o.dets[k] == DetOf(acc[k], Rem(pp), EvD(pp), Grace(pp).v);
    forall k | 0 <= k < |acc| { DetFacts(acc[k], Rem(pp), EvD(pp), Grace(pp).v); }
    AccAll(Iss(pp)); forall k | 0 <= k < |acc| { IdShape(acc[k]); }
  }
}
lemma AllMsOK(pp: Opt<J>) ensures var o := Compute(pp); o.Out? ==> forall k, j :: 0 <= k < |o.dets| && 0 <= j < |o.dets[k].ms| ==> MsOK(o.dets[k].ms[j])
{
  reveal Compute();
  if Sup(pp) && Grace(pp).Some? && !(|Iss(pp)| > 0 && NES(Get(pp, U("issue_id_commitment_scheme"))) != Some(SCHEME())) {
    var acc := AccIss(Iss(pp));
    var o := Compute(pp);
    assert |o.dets| == |acc| && forall k :: 0 <= k < |acc| ==> o.dets[k] == DetOf(acc[k], Rem(pp), EvD(pp), Grace(pp).v);
    forall k | 0 <= k < |acc| { DetAllMs(acc[k], Rem(pp), EvD(pp), Grace(pp).v); }
  }
}
lemma GMs0(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> forall k, j :: 0 <= k < |o.dets| && 0 <= j < |o.dets[k].ms| ==> (o.dets[k].ms[j].mstatus == U("open") <==> o.dets[k].ms[j].closedAt.None?) && (o.dets[k].ms[j].closedAt.None? ==> o.dets[k].ms[j].evidence == [])
{ AllMsOK(pp); reveal MsOK(); }
lemma GMs1(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> forall k, j :: 0 <= k < |o.dets| && 0 <= j < |o.dets[k].ms| ==> o.dets[k].ms[j].closedAt.Some? ==> (o.dets[k].ms[j].mstatus == U("closed_missing_evidence") <==> o.dets[k].ms[j].evidence == [])
{ AllMsOK(pp); reveal MsOK(); }
lemma GMs2(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> forall k, j :: 0 <= k < |o.dets| && 0 <= j < |o.dets[k].ms| ==> o.dets[k].ms[j].closedAt.Some? && o.dets[k].ms[j].evidence != [] ==> (o.dets[k].ms[j].mstatus == U("closed_valid_evidence") <==> exists i :: 0 <= i < |o.dets[k].ms[j].evidence| && o.dets[k].ms[j].evidence[i].1 == Some(o.dets[k].ms[j].req))
{ AllMsOK(pp); reveal MsOK(); }
lemma GMs3(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> forall k, j :: 0 <= k < |o.dets| && 0 <= j < |o.dets[k].ms| ==> o.dets[k].ms[j].mstatus == U("open") || o.dets[k].ms[j].mstatus == U("closed_missing_evidence") || o.dets[k].ms[j].mstatus == U("closed_invalid_evidence") || o.dets[k].ms[j].mstatus == U("closed_valid_evidence")
{ AllMsOK(pp); reveal MsOK(); }
lemma GMs4(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> forall k, j :: 0 <= k < |o.dets| && 0 <= j < |o.dets[k].ms| ==> forall i :: 0 <= i < |o.dets[k].ms[j].evidence| ==> (o.dets[k].ms[j].evidence[i].0.Some? ==> o.dets[k].ms[j].evidence[i].0.v != [] && !WS(o.dets[k].ms[j].evidence[i].0.v[0]) && !WS(o.dets[k].ms[j].evidence[i].0.v[|o.dets[k].ms[j].evidence[i].0.v| - 1])) && (o.dets[k].ms[j].evidence[i].1.Some? ==> o.dets[k].ms[j].evidence[i].1.v != [] && !WS(o.dets[k].ms[j].evidence[i].1.v[0]) && !WS(o.dets[k].ms[j].evidence[i].1.v[|o.dets[k].ms[j].evidence[i].1.v| - 1]))
{ AllMsOK(pp); reveal MsOK(); }


// ================= exact input-to-output lemmas
lemma MatchEq(rem: seq<J>, iid: seq<int>, key: seq<int>)
  ensures MatchRows(rem, iid, key) == SMatch(rem, iid, key)
  decreases |rem|
{
  if |rem| > 0 {
    CommitEq(IdOf(rem[0]));
    MatchEq(rem[1..], iid, key);
  }
}
lemma EarliestEq(rows: seq<J>)
  ensures Earliest(rows) == SEarliest(rows)
  decreases |rows|
{
  if |rows| > 0 { EarliestEq(rows[1..]); }
}
lemma EvFilterEq(xs: seq<J>)
  ensures EvFilter(xs) == SEvFilter(xs)
  decreases |xs|
{
  if |xs| > 0 { EvFilterEq(xs[1..]); }
}
lemma EvOutEq(e: J)
  ensures EvOut(e) == SEvOut(e)
{
}
lemma EvSeqEq(ev: seq<J>)
  ensures EvSeq(ev) == SEvSeq(ev)
{
  forall k | 0 <= k < |ev| ensures EvSeq(ev)[k] == SEvSeq(ev)[k] {
    EvOutEq(ev[k]);
    assert EvSeq(ev)[k] == EvOut(ev[k]);
    assert SEvSeq(ev)[k] == SEvOut(ev[k]);
  }
  assert forall k :: 0 <= k < |ev| ==> EvSeq(ev)[k] == SEvSeq(ev)[k];
  assert EvSeq(ev) == SEvSeq(ev);
}
lemma SHitEq(ev: seq<J>, req: seq<int>)
  ensures SHit(ev, req) <==> exists i :: 0 <= i < |SEvSeq(ev)| && SEvSeq(ev)[i].1 == Some(req)
{
  if SHit(ev, req) { var k :| 0 <= k < |ev| && NES(Get(Some(ev[k]), U("evidence_type"))) == Some(req); assert SEvSeq(ev)[k].1 == Some(req); }
  if exists i :: 0 <= i < |SEvSeq(ev)| && SEvSeq(ev)[i].1 == Some(req) { var i :| 0 <= i < |SEvSeq(ev)| && SEvSeq(ev)[i].1 == Some(req); assert NES(Get(Some(ev[i]), U("evidence_type"))) == Some(req); }
}
lemma StatusNames()
  ensures S_OPEN() == U("open") && S_MISSING() == U("closed_missing_evidence") && S_INVALID() == U("closed_invalid_evidence") && S_VALID() == U("closed_valid_evidence")
  ensures CLOSED() == U("closed") && OPEN() == U("open") && OVERDUE() == U("overdue") && HOLD() == U("hold") && ESC() == U("escalate") && REV() == U("review_required") && AUTO() == U("auto_pass")
  ensures HA() == SHANOTE() && NOTE() == SNOTE() && RC() == U("not a well-formed sha256-salted@1 commitment")
{
}
lemma MsEq(x: J, m: J, rem: seq<J>)
  ensures MsOf(m, rem, IdOf(x)) == SMs(x, m, rem)
{
  reveal MsOf();
  var req := TxtOr(Get(Some(m), U("required_evidence_type")));
  var cl := ClOf(m, rem, IdOf(x));
  var ev := EvOf(cl);
  var cl2 := SClOf(x, m, rem);
  var ev2 := SEvOf(cl2);
  assert SMid(m) == TxtOr(Get(Some(m), U("milestone_id")));
  MatchEq(rem, IdOf(x), SMid(m));
  EarliestEq(SMatch(rem, IdOf(x), SMid(m)));
  assert cl == cl2;
  if cl.Some? {
    EvFilterEq(ArrOf(Get(Some(cl.v.0), U("evidence"))));
  }
  assert ev == ev2;
  EvSeqEq(ev);
  HitEq(ev, req);
  SHitEq(ev, req);
  StatusNames();
  assert Hit(ev, req) <==> SHit(ev, req);
  assert StOf(cl, ev, req) == SStatus(cl2, ev2, req);
  assert EvSeq(ev) == SEvSeq(ev2);
  assert MsOf(m, rem, IdOf(x)) == SMs(x, m, rem);
}
lemma DetExact(iss: J, x: J, rem: seq<J>, ev: DR, g: real)
  requires iss == x
  ensures var d := DetOf(iss, rem, ev, g);
    d.iid == TxtOr(Get(Some(x), U("issue_id"))) &&
    d.ctext == TxtOr(Get(Some(x), U("commitment_text"))) &&
    d.cdate == (if CdOf(x).DMs? then Some(ToISO(CdOf(x).ms)) else None) &&
    d.total == |SMins(x)| && d.total == |d.ms| &&
    d.ms == SMsList(x, rem) &&
    d.valid == SCntV(SMsList(x, rem)) &&
    d.cstatus == (if |SMsList(x, rem)| > 0 && SCntV(SMsList(x, rem)) == |SMsList(x, rem)| then U("closed") else if CdOf(x).DMs? && ev.DMs? && ev.ms > CdOf(x).ms then U("overdue") else U("open")) &&
    d.odays == (if !(|SMsList(x, rem)| > 0 && SCntV(SMsList(x, rem)) == |SMsList(x, rem)|) && CdOf(x).DMs? && ev.DMs? && ev.ms > CdOf(x).ms then (ev.ms - CdOf(x).ms) / 86400000 else 0) &&
    d.hanote == SHANOTE()
{
  reveal DetOf();
  var mins := SMins(x);
  var ms := seq(|mins|, k requires 0 <= k < |mins| => MsOf(mins[k], rem, IdOf(iss)));
  forall k | 0 <= k < |mins| ensures ms[k] == SMs(x, mins[k], rem) { MsEq(x, mins[k], rem); }
  assert forall k :: 0 <= k < |mins| ==> ms[k] == SMs(x, mins[k], rem);
  assert ms == SMsList(x, rem);
  VEq(ms);
  StatusNames();
  var d := DetOf(iss, rem, ev, g);
  var cd := ParseDate(Get(Some(iss), U("committed_date")));
  assert d.iid == IdOf(iss) && d.ctext == TxtOr(Get(Some(iss), U("commitment_text"))) && d.ms == ms && d.total == |ms| && d.valid == CountValid(ms) && d.hanote == HA();
  assert d.cdate == (if cd.DMs? then Some(ToISO(cd.ms)) else None);
  assert d.cstatus == (if |ms| > 0 && CountValid(ms) == |ms| then CLOSED() else if !(|ms| > 0 && CountValid(ms) == |ms|) && cd.DMs? && ev.DMs? && ev.ms > cd.ms then OVERDUE() else OPEN());
  assert d.odays == (if !(|ms| > 0 && CountValid(ms) == |ms|) && cd.DMs? && ev.DMs? && ev.ms > cd.ms then DaysLate(ev.ms, cd.ms) else 0);
}
lemma RejEq(xs: seq<J>, i: nat, h: seq<int>)
  ensures RejList(xs, i, h) == SRejA(xs, i, h)
  decreases |xs|
{
  if |xs| > 0 {
    CommitEq(IdOf(xs[0]));
    StatusNames();
    RejEq(xs[1..], i + 1, h);
  }
}
lemma GExactRej(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? && o.ran ==> o.rejected == SRejs(pp)
{
  reveal Compute();
  if Sup(pp) && Grace(pp).Some? && !(|Iss(pp)| > 0 && NES(Get(pp, U("issue_id_commitment_scheme"))) != Some(SCHEME())) {
    RejEq(Rem(pp), 0, U("remediation_status["));
    RejEq(Iss(pp), 0, U("issues["));
  }
}
lemma GExactTopA(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> o.regId == TxtOr(Get(pp, U("register_id")))
  ensures var o := Compute(pp); o.Out? ==> o.evalAt == (if EvD(pp).DMs? then Some(ToISO(EvD(pp).ms)) else None)
  ensures var o := Compute(pp); o.Out? ==> o.note == SNOTE()
  ensures var o := Compute(pp); o.Out? ==> o.open == SCnt(o.dets, U("open"))
  ensures var o := Compute(pp); o.Out? && !o.ran && |o.rejected| > 0 ==> o.rejected[0].where == (if o.grace.None? then U("overdue_grace_days") else U("issue_id_commitment_scheme"))
  ensures var o := Compute(pp); o.Out? && !o.ran && o.grace.None? && |o.rejected| > 0 ==> o.rejected[0].supplied == (if Get(pp, U("overdue_grace_days")).Some? then Get(pp, U("overdue_grace_days")).v else JNull)
  ensures var o := Compute(pp); o.Out? && !o.ran && o.grace.Some? && |o.rejected| > 0 ==> o.rejected[0].supplied == (if NES(Get(pp, U("issue_id_commitment_scheme"))).Some? then JStr(NES(Get(pp, U("issue_id_commitment_scheme"))).v) else JNull)
{
  reveal Compute();
  var o := Compute(pp);
  StatusNames();
  if Sup(pp) {
    if Grace(pp).None? {
      assert o.rejected == [Rej(U("overdue_grace_days"), R1(), if Get(pp, U("overdue_grace_days")).Some? then Get(pp, U("overdue_grace_days")).v else JNull)];
    } else if |Iss(pp)| > 0 && NES(Get(pp, U("issue_id_commitment_scheme"))) != Some(SCHEME()) {
      assert o.rejected == [Rej(U("issue_id_commitment_scheme"), R2(), if NES(Get(pp, U("issue_id_commitment_scheme"))).Some? then JStr(NES(Get(pp, U("issue_id_commitment_scheme"))).v) else JNull)];
    } else {
      CntEq(o.dets, OPEN());
      assert o.open == CountCS(o.dets, OPEN());
    }
  } else {
    assert !o.Out?;
  }
}
lemma GExactDet(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].iid == TxtOr(Get(Some(SAcc(Iss(pp))[k]), U("issue_id")))
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].ctext == TxtOr(Get(Some(SAcc(Iss(pp))[k]), U("commitment_text")))
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].cdate == (if CdOf(SAcc(Iss(pp))[k]).DMs? then Some(ToISO(CdOf(SAcc(Iss(pp))[k]).ms)) else None)
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].valid == SCntV(SMsList(SAcc(Iss(pp))[k], Rem(pp)))
  ensures var o := Compute(pp); o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].hanote == SHANOTE()
{
  reveal Compute();
  StatusNames();
  if Sup(pp) && Grace(pp).Some? && !(|Iss(pp)| > 0 && NES(Get(pp, U("issue_id_commitment_scheme"))) != Some(SCHEME())) {
    var o := Compute(pp);
    var acc := AccIss(Iss(pp));
    AccEq(Iss(pp));
    assert |o.dets| == |acc| && |acc| == |SAcc(Iss(pp))|;
    forall k | 0 <= k < |acc| ensures
        o.dets[k].iid == TxtOr(Get(Some(SAcc(Iss(pp))[k]), U("issue_id"))) &&
        o.dets[k].ctext == TxtOr(Get(Some(SAcc(Iss(pp))[k]), U("commitment_text"))) &&
        o.dets[k].cdate == (if CdOf(SAcc(Iss(pp))[k]).DMs? then Some(ToISO(CdOf(SAcc(Iss(pp))[k]).ms)) else None) &&
        o.dets[k].valid == SCntV(SMsList(SAcc(Iss(pp))[k], Rem(pp))) &&
        o.dets[k].hanote == SHANOTE()
    {
      DetExact(acc[k], SAcc(Iss(pp))[k], Rem(pp), EvD(pp), Grace(pp).v);
      assert o.dets[k] == DetOf(acc[k], Rem(pp), EvD(pp), Grace(pp).v);
    }
    assert forall k :: 0 <= k < |acc| ==> o.dets[k].iid == TxtOr(Get(Some(SAcc(Iss(pp))[k]), U("issue_id")));
    assert forall k :: 0 <= k < |acc| ==> o.dets[k].ctext == TxtOr(Get(Some(SAcc(Iss(pp))[k]), U("commitment_text")));
    assert forall k :: 0 <= k < |acc| ==> o.dets[k].cdate == (if CdOf(SAcc(Iss(pp))[k]).DMs? then Some(ToISO(CdOf(SAcc(Iss(pp))[k]).ms)) else None);
    assert forall k :: 0 <= k < |acc| ==> o.dets[k].valid == SCntV(SMsList(SAcc(Iss(pp))[k], Rem(pp)));
    assert forall k :: 0 <= k < |acc| ==> o.dets[k].hanote == SHANOTE();
  }
}
lemma GExactMs(pp: Opt<J>)
  ensures var o := Compute(pp); o.Out? ==> forall k, j :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| && 0 <= j < |o.dets[k].ms| && j < |SMins(SAcc(Iss(pp))[k])| ==> o.dets[k].ms[j].mid == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).mid
  ensures var o := Compute(pp); o.Out? ==> forall k, j :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| && 0 <= j < |o.dets[k].ms| && j < |SMins(SAcc(Iss(pp))[k])| ==> o.dets[k].ms[j].desc == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).desc
  ensures var o := Compute(pp); o.Out? ==> forall k, j :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| && 0 <= j < |o.dets[k].ms| && j < |SMins(SAcc(Iss(pp))[k])| ==> o.dets[k].ms[j].req == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).req
  ensures var o := Compute(pp); o.Out? ==> forall k, j :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| && 0 <= j < |o.dets[k].ms| && j < |SMins(SAcc(Iss(pp))[k])| ==> o.dets[k].ms[j].mstatus == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).mstatus
  ensures var o := Compute(pp); o.Out? ==> forall k, j :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| && 0 <= j < |o.dets[k].ms| && j < |SMins(SAcc(Iss(pp))[k])| ==> o.dets[k].ms[j].closedAt == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).closedAt
  ensures var o := Compute(pp); o.Out? ==> forall k, j :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| && 0 <= j < |o.dets[k].ms| && j < |SMins(SAcc(Iss(pp))[k])| ==> o.dets[k].ms[j].evidence == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).evidence
{
  reveal Compute();
  StatusNames();
  if Sup(pp) && Grace(pp).Some? && !(|Iss(pp)| > 0 && NES(Get(pp, U("issue_id_commitment_scheme"))) != Some(SCHEME())) {
    var o := Compute(pp);
    var acc := AccIss(Iss(pp));
    AccEq(Iss(pp));
    assert |o.dets| == |acc| && |acc| == |SAcc(Iss(pp))|;
    forall k | 0 <= k < |acc| ensures o.dets[k].ms == SMsList(SAcc(Iss(pp))[k], Rem(pp)) {
      DetExact(acc[k], SAcc(Iss(pp))[k], Rem(pp), EvD(pp), Grace(pp).v);
      assert o.dets[k] == DetOf(acc[k], Rem(pp), EvD(pp), Grace(pp).v);
    }
    assert forall k :: 0 <= k < |acc| ==> o.dets[k].ms == SMsList(SAcc(Iss(pp))[k], Rem(pp));
    assert forall k, j :: 0 <= k < |acc| && 0 <= j < |o.dets[k].ms| ==> o.dets[k].ms[j].mid == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).mid;
    assert forall k, j :: 0 <= k < |acc| && 0 <= j < |o.dets[k].ms| ==> o.dets[k].ms[j].desc == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).desc;
    assert forall k, j :: 0 <= k < |acc| && 0 <= j < |o.dets[k].ms| ==> o.dets[k].ms[j].req == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).req;
    assert forall k, j :: 0 <= k < |acc| && 0 <= j < |o.dets[k].ms| ==> o.dets[k].ms[j].mstatus == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).mstatus;
    assert forall k, j :: 0 <= k < |acc| && 0 <= j < |o.dets[k].ms| ==> o.dets[k].ms[j].closedAt == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).closedAt;
    assert forall k, j :: 0 <= k < |acc| && 0 <= j < |o.dets[k].ms| ==> o.dets[k].ms[j].evidence == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).evidence;
  }
}

method TwinCompute(pp: Opt<J>) returns (o: Out)
  ensures o.Unsupported? <==> !Sup(pp)
  ensures o.Out? ==> (o.ran <==> o.grace.Some? && (Iss(pp) == [] || NES(Get(pp, U("issue_id_commitment_scheme"))) == Some(U("sha256-salted@1"))))
  ensures o.Out? ==> (o.grace.Some? <==> Get(pp, U("overdue_grace_days")).Some? && Get(pp, U("overdue_grace_days")).v.JNum? && Get(pp, U("overdue_grace_days")).v.r >= 0.0 && Get(pp, U("overdue_grace_days")).v.r.Floor as real == Get(pp, U("overdue_grace_days")).v.r)
  ensures o.Out? && o.grace.Some? ==> Get(pp, U("overdue_grace_days")) == Some(JNum(o.grace.v))
  ensures o.Out? && !o.ran ==> o.gate.None? && o.dets == [] && o.issueCount == 0 && o.closed == 0 && o.open == 0 && o.overdue == 0 && |o.rejected| == 1
  ensures o.Out? && !o.ran ==> o.reason == Some(if o.grace.None? then U("overdue_grace_days_not_declared") else U("issue_id_commitment_scheme_missing_or_invalid"))
  ensures o.Out? && o.ran ==> o.reason.None? && o.gate.Some?
  ensures o.Out? ==> o.issueCount == |o.dets| && o.closed + o.open + o.overdue == |o.dets|
  ensures o.Out? && o.ran ==> |o.dets| == |SAcc(Iss(pp))|
  ensures o.Out? && o.ran ==> |o.rejected| == |Iss(pp)| - |SAcc(Iss(pp))| + |Rem(pp)| - |SAcc(Rem(pp))|
  ensures o.Out? && o.ran ==> forall j :: 0 <= j < |o.rejected| ==> o.rejected[j].reason == U("not a well-formed sha256-salted@1 commitment")
  ensures o.Out? ==> (o.evalAt.Some? <==> EvD(pp).DMs?)
  ensures o.Out? ==> o.regId == [] || (!WS(o.regId[0]) && !WS(o.regId[|o.regId| - 1]))
  ensures o.Out? ==> o.closed == SCnt(o.dets, U("closed"))
  ensures o.Out? ==> o.overdue == SCnt(o.dets, U("overdue"))
  ensures o.Out? && o.ran ==> (o.gate == Some(U("hold")) <==> exists k :: 0 <= k < |o.dets| && o.dets[k].decision == U("hold"))
  ensures o.Out? && o.ran ==> (o.gate == Some(U("auto_pass")) <==> forall k :: 0 <= k < |o.dets| ==> o.dets[k].decision == U("auto_pass"))
  ensures o.Out? && o.ran ==> (o.gate == Some(U("escalate")) <==> (forall k :: 0 <= k < |o.dets| ==> o.dets[k].decision != U("hold")) && exists k :: 0 <= k < |o.dets| && o.dets[k].decision == U("escalate"))
  ensures o.Out? && o.gate.Some? ==> o.gate.v == U("hold") || o.gate.v == U("escalate") || o.gate.v == U("review_required") || o.gate.v == U("auto_pass")
  ensures o.Out? ==> forall k :: 0 <= k < |o.dets| ==> |o.dets[k].iid| == 71 && o.dets[k].iid[..7] == U("sha256:") && forall j :: 7 <= j < 71 ==> (48 <= o.dets[k].iid[j] <= 57 || 97 <= o.dets[k].iid[j] <= 102)
  ensures o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].total == |ArrOf(Get(Some(SAcc(Iss(pp))[k]), U("milestones")))| && o.dets[k].total == |o.dets[k].ms|
  ensures o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].root == (Get(Some(SAcc(Iss(pp))[k]), U("root_cause_identified")) != Some(JBool(false)))
  ensures o.Out? ==> forall k :: 0 <= k < |o.dets| ==> o.dets[k].valid == SCntV(o.dets[k].ms) && 0 <= o.dets[k].valid <= o.dets[k].total
  ensures o.Out? ==> forall k :: 0 <= k < |o.dets| ==> (o.dets[k].cstatus == U("closed") <==> o.dets[k].ms != [] && forall j :: 0 <= j < |o.dets[k].ms| ==> o.dets[k].ms[j].mstatus == U("closed_valid_evidence"))
  ensures o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> (o.dets[k].cstatus == U("overdue") <==> o.dets[k].cstatus != U("closed") && CdOf(SAcc(Iss(pp))[k]).DMs? && EvD(pp).DMs? && EvD(pp).ms > CdOf(SAcc(Iss(pp))[k]).ms)
  ensures o.Out? ==> forall k :: 0 <= k < |o.dets| ==> (o.dets[k].cstatus == U("closed") || o.dets[k].cstatus == U("overdue") || o.dets[k].cstatus == U("open")) && o.dets[k].odays >= 0 && (o.dets[k].cstatus == U("overdue") || o.dets[k].odays == 0)
  ensures o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].cstatus == U("overdue") && EvD(pp).DMs? && CdOf(SAcc(Iss(pp))[k]).DMs? ==> o.dets[k].odays == (EvD(pp).ms - CdOf(SAcc(Iss(pp))[k]).ms) / 86400000
  ensures o.Out? ==> forall k :: 0 <= k < |o.dets| ==> (o.dets[k].decision == U("hold") <==> !o.dets[k].root)
  ensures o.Out? ==> forall k :: 0 <= k < |o.dets| ==> (o.dets[k].decision == U("auto_pass") <==> o.dets[k].root && o.dets[k].cstatus == U("closed"))
  ensures o.Out? && o.grace.Some? ==> forall k :: 0 <= k < |o.dets| ==> (o.dets[k].decision == U("escalate") <==> o.dets[k].root && o.dets[k].cstatus == U("overdue") && o.dets[k].odays as real > o.grace.v)
  ensures o.Out? ==> forall k :: 0 <= k < |o.dets| ==> o.dets[k].decision == U("hold") || o.dets[k].decision == U("escalate") || o.dets[k].decision == U("review_required") || o.dets[k].decision == U("auto_pass")
  ensures o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> (o.dets[k].cdate.Some? <==> CdOf(SAcc(Iss(pp))[k]).DMs?)
  ensures o.Out? ==> forall k, j :: 0 <= k < |o.dets| && 0 <= j < |o.dets[k].ms| ==> (o.dets[k].ms[j].mstatus == U("open") <==> o.dets[k].ms[j].closedAt.None?) && (o.dets[k].ms[j].closedAt.None? ==> o.dets[k].ms[j].evidence == [])
  ensures o.Out? ==> forall k, j :: 0 <= k < |o.dets| && 0 <= j < |o.dets[k].ms| ==> o.dets[k].ms[j].closedAt.Some? ==> (o.dets[k].ms[j].mstatus == U("closed_missing_evidence") <==> o.dets[k].ms[j].evidence == [])
  ensures o.Out? ==> forall k, j :: 0 <= k < |o.dets| && 0 <= j < |o.dets[k].ms| ==> o.dets[k].ms[j].closedAt.Some? && o.dets[k].ms[j].evidence != [] ==> (o.dets[k].ms[j].mstatus == U("closed_valid_evidence") <==> exists i :: 0 <= i < |o.dets[k].ms[j].evidence| && o.dets[k].ms[j].evidence[i].1 == Some(o.dets[k].ms[j].req))
  ensures o.Out? ==> forall k, j :: 0 <= k < |o.dets| && 0 <= j < |o.dets[k].ms| ==> o.dets[k].ms[j].mstatus == U("open") || o.dets[k].ms[j].mstatus == U("closed_missing_evidence") || o.dets[k].ms[j].mstatus == U("closed_invalid_evidence") || o.dets[k].ms[j].mstatus == U("closed_valid_evidence")
  ensures o.Out? ==> forall k, j :: 0 <= k < |o.dets| && 0 <= j < |o.dets[k].ms| ==> forall i :: 0 <= i < |o.dets[k].ms[j].evidence| ==> (o.dets[k].ms[j].evidence[i].0.Some? ==> o.dets[k].ms[j].evidence[i].0.v != [] && !WS(o.dets[k].ms[j].evidence[i].0.v[0]) && !WS(o.dets[k].ms[j].evidence[i].0.v[|o.dets[k].ms[j].evidence[i].0.v| - 1])) && (o.dets[k].ms[j].evidence[i].1.Some? ==> o.dets[k].ms[j].evidence[i].1.v != [] && !WS(o.dets[k].ms[j].evidence[i].1.v[0]) && !WS(o.dets[k].ms[j].evidence[i].1.v[|o.dets[k].ms[j].evidence[i].1.v| - 1]))
  ensures o.Out? ==> o.regId == TxtOr(Get(pp, U("register_id")))
  ensures o.Out? ==> o.evalAt == (if EvD(pp).DMs? then Some(ToISO(EvD(pp).ms)) else None)
  ensures o.Out? ==> o.note == SNOTE()
  ensures o.Out? ==> o.open == SCnt(o.dets, U("open"))
  ensures o.Out? && !o.ran && |o.rejected| > 0 ==> o.rejected[0].where == (if o.grace.None? then U("overdue_grace_days") else U("issue_id_commitment_scheme"))
  ensures o.Out? && !o.ran && o.grace.None? && |o.rejected| > 0 ==> o.rejected[0].supplied == (if Get(pp, U("overdue_grace_days")).Some? then Get(pp, U("overdue_grace_days")).v else JNull)
  ensures o.Out? && !o.ran && o.grace.Some? && |o.rejected| > 0 ==> o.rejected[0].supplied == (if NES(Get(pp, U("issue_id_commitment_scheme"))).Some? then JStr(NES(Get(pp, U("issue_id_commitment_scheme"))).v) else JNull)
  ensures o.Out? && o.ran ==> o.rejected == SRejs(pp)
  ensures o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].iid == TxtOr(Get(Some(SAcc(Iss(pp))[k]), U("issue_id")))
  ensures o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].ctext == TxtOr(Get(Some(SAcc(Iss(pp))[k]), U("commitment_text")))
  ensures o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].cdate == (if CdOf(SAcc(Iss(pp))[k]).DMs? then Some(ToISO(CdOf(SAcc(Iss(pp))[k]).ms)) else None)
  ensures o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].valid == SCntV(SMsList(SAcc(Iss(pp))[k], Rem(pp)))
  ensures o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].hanote == SHANOTE()
  ensures o.Out? ==> forall k, j :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| && 0 <= j < |o.dets[k].ms| && j < |SMins(SAcc(Iss(pp))[k])| ==> o.dets[k].ms[j].mid == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).mid
  ensures o.Out? ==> forall k, j :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| && 0 <= j < |o.dets[k].ms| && j < |SMins(SAcc(Iss(pp))[k])| ==> o.dets[k].ms[j].desc == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).desc
  ensures o.Out? ==> forall k, j :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| && 0 <= j < |o.dets[k].ms| && j < |SMins(SAcc(Iss(pp))[k])| ==> o.dets[k].ms[j].req == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).req
  ensures o.Out? ==> forall k, j :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| && 0 <= j < |o.dets[k].ms| && j < |SMins(SAcc(Iss(pp))[k])| ==> o.dets[k].ms[j].mstatus == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).mstatus
  ensures o.Out? ==> forall k, j :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| && 0 <= j < |o.dets[k].ms| && j < |SMins(SAcc(Iss(pp))[k])| ==> o.dets[k].ms[j].closedAt == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).closedAt
  ensures o.Out? ==> forall k, j :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| && 0 <= j < |o.dets[k].ms| && j < |SMins(SAcc(Iss(pp))[k])| ==> o.dets[k].ms[j].evidence == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).evidence
{
  o := Compute(pp);
  GTop(pp); GGate(pp); GDet(pp); GMs0(pp); GMs1(pp); GMs2(pp); GMs3(pp); GMs4(pp); GExactTopA(pp); GExactRej(pp); GExactDet(pp); GExactMs(pp);
}
method TwinComputeFull(pp: Opt<J>) returns (o: Out) {
  o := TwinCompute(pp);
}
method AssertSpec(pp: Opt<J>)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.Unsupported? <==> !Sup(pp);
  assert o.Out? ==> (o.ran <==> o.grace.Some? && (Iss(pp) == [] || NES(Get(pp, U("issue_id_commitment_scheme"))) == Some(U("sha256-salted@1"))));
  assert o.Out? ==> (o.grace.Some? <==> Get(pp, U("overdue_grace_days")).Some? && Get(pp, U("overdue_grace_days")).v.JNum? && Get(pp, U("overdue_grace_days")).v.r >= 0.0 && Get(pp, U("overdue_grace_days")).v.r.Floor as real == Get(pp, U("overdue_grace_days")).v.r);
  assert o.Out? && o.grace.Some? ==> Get(pp, U("overdue_grace_days")) == Some(JNum(o.grace.v));
  assert o.Out? && !o.ran ==> o.gate.None? && o.dets == [] && o.issueCount == 0 && o.closed == 0 && o.open == 0 && o.overdue == 0 && |o.rejected| == 1;
  assert o.Out? && !o.ran ==> o.reason == Some(if o.grace.None? then U("overdue_grace_days_not_declared") else U("issue_id_commitment_scheme_missing_or_invalid"));
  assert o.Out? && o.ran ==> o.reason.None? && o.gate.Some?;
  assert o.Out? ==> o.issueCount == |o.dets| && o.closed + o.open + o.overdue == |o.dets|;
  assert o.Out? && o.ran ==> |o.dets| == |SAcc(Iss(pp))|;
  assert o.Out? && o.ran ==> |o.rejected| == |Iss(pp)| - |SAcc(Iss(pp))| + |Rem(pp)| - |SAcc(Rem(pp))|;
  assert o.Out? && o.ran ==> forall j :: 0 <= j < |o.rejected| ==> o.rejected[j].reason == U("not a well-formed sha256-salted@1 commitment");
  assert o.Out? ==> (o.evalAt.Some? <==> EvD(pp).DMs?);
  assert o.Out? ==> o.regId == [] || (!WS(o.regId[0]) && !WS(o.regId[|o.regId| - 1]));
  assert o.Out? ==> o.closed == SCnt(o.dets, U("closed"));
  assert o.Out? ==> o.overdue == SCnt(o.dets, U("overdue"));
  assert o.Out? && o.ran ==> (o.gate == Some(U("hold")) <==> exists k :: 0 <= k < |o.dets| && o.dets[k].decision == U("hold"));
  assert o.Out? && o.ran ==> (o.gate == Some(U("auto_pass")) <==> forall k :: 0 <= k < |o.dets| ==> o.dets[k].decision == U("auto_pass"));
  assert o.Out? && o.ran ==> (o.gate == Some(U("escalate")) <==> (forall k :: 0 <= k < |o.dets| ==> o.dets[k].decision != U("hold")) && exists k :: 0 <= k < |o.dets| && o.dets[k].decision == U("escalate"));
  assert o.Out? && o.gate.Some? ==> o.gate.v == U("hold") || o.gate.v == U("escalate") || o.gate.v == U("review_required") || o.gate.v == U("auto_pass");
  assert o.Out? ==> forall k :: 0 <= k < |o.dets| ==> |o.dets[k].iid| == 71 && o.dets[k].iid[..7] == U("sha256:") && forall j :: 7 <= j < 71 ==> (48 <= o.dets[k].iid[j] <= 57 || 97 <= o.dets[k].iid[j] <= 102);
  assert o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].total == |ArrOf(Get(Some(SAcc(Iss(pp))[k]), U("milestones")))| && o.dets[k].total == |o.dets[k].ms|;
  assert o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].root == (Get(Some(SAcc(Iss(pp))[k]), U("root_cause_identified")) != Some(JBool(false)));
  assert o.Out? ==> forall k :: 0 <= k < |o.dets| ==> o.dets[k].valid == SCntV(o.dets[k].ms) && 0 <= o.dets[k].valid <= o.dets[k].total;
  assert o.Out? ==> forall k :: 0 <= k < |o.dets| ==> (o.dets[k].cstatus == U("closed") <==> o.dets[k].ms != [] && forall j :: 0 <= j < |o.dets[k].ms| ==> o.dets[k].ms[j].mstatus == U("closed_valid_evidence"));
  assert o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> (o.dets[k].cstatus == U("overdue") <==> o.dets[k].cstatus != U("closed") && CdOf(SAcc(Iss(pp))[k]).DMs? && EvD(pp).DMs? && EvD(pp).ms > CdOf(SAcc(Iss(pp))[k]).ms);
  assert o.Out? ==> forall k :: 0 <= k < |o.dets| ==> (o.dets[k].cstatus == U("closed") || o.dets[k].cstatus == U("overdue") || o.dets[k].cstatus == U("open")) && o.dets[k].odays >= 0 && (o.dets[k].cstatus == U("overdue") || o.dets[k].odays == 0);
  assert o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].cstatus == U("overdue") && EvD(pp).DMs? && CdOf(SAcc(Iss(pp))[k]).DMs? ==> o.dets[k].odays == (EvD(pp).ms - CdOf(SAcc(Iss(pp))[k]).ms) / 86400000;
  assert o.Out? ==> forall k :: 0 <= k < |o.dets| ==> (o.dets[k].decision == U("hold") <==> !o.dets[k].root);
  assert o.Out? ==> forall k :: 0 <= k < |o.dets| ==> (o.dets[k].decision == U("auto_pass") <==> o.dets[k].root && o.dets[k].cstatus == U("closed"));
  assert o.Out? && o.grace.Some? ==> forall k :: 0 <= k < |o.dets| ==> (o.dets[k].decision == U("escalate") <==> o.dets[k].root && o.dets[k].cstatus == U("overdue") && o.dets[k].odays as real > o.grace.v);
  assert o.Out? ==> forall k :: 0 <= k < |o.dets| ==> o.dets[k].decision == U("hold") || o.dets[k].decision == U("escalate") || o.dets[k].decision == U("review_required") || o.dets[k].decision == U("auto_pass");
  assert o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> (o.dets[k].cdate.Some? <==> CdOf(SAcc(Iss(pp))[k]).DMs?);
  assert o.Out? ==> forall k, j :: 0 <= k < |o.dets| && 0 <= j < |o.dets[k].ms| ==> (o.dets[k].ms[j].mstatus == U("open") <==> o.dets[k].ms[j].closedAt.None?) && (o.dets[k].ms[j].closedAt.None? ==> o.dets[k].ms[j].evidence == []);
  assert o.Out? ==> forall k, j :: 0 <= k < |o.dets| && 0 <= j < |o.dets[k].ms| ==> o.dets[k].ms[j].closedAt.Some? ==> (o.dets[k].ms[j].mstatus == U("closed_missing_evidence") <==> o.dets[k].ms[j].evidence == []);
  assert o.Out? ==> forall k, j :: 0 <= k < |o.dets| && 0 <= j < |o.dets[k].ms| ==> o.dets[k].ms[j].closedAt.Some? && o.dets[k].ms[j].evidence != [] ==> (o.dets[k].ms[j].mstatus == U("closed_valid_evidence") <==> exists i :: 0 <= i < |o.dets[k].ms[j].evidence| && o.dets[k].ms[j].evidence[i].1 == Some(o.dets[k].ms[j].req));
  assert o.Out? ==> forall k, j :: 0 <= k < |o.dets| && 0 <= j < |o.dets[k].ms| ==> o.dets[k].ms[j].mstatus == U("open") || o.dets[k].ms[j].mstatus == U("closed_missing_evidence") || o.dets[k].ms[j].mstatus == U("closed_invalid_evidence") || o.dets[k].ms[j].mstatus == U("closed_valid_evidence");
  assert o.Out? ==> forall k, j :: 0 <= k < |o.dets| && 0 <= j < |o.dets[k].ms| ==> forall i :: 0 <= i < |o.dets[k].ms[j].evidence| ==> (o.dets[k].ms[j].evidence[i].0.Some? ==> o.dets[k].ms[j].evidence[i].0.v != [] && !WS(o.dets[k].ms[j].evidence[i].0.v[0]) && !WS(o.dets[k].ms[j].evidence[i].0.v[|o.dets[k].ms[j].evidence[i].0.v| - 1])) && (o.dets[k].ms[j].evidence[i].1.Some? ==> o.dets[k].ms[j].evidence[i].1.v != [] && !WS(o.dets[k].ms[j].evidence[i].1.v[0]) && !WS(o.dets[k].ms[j].evidence[i].1.v[|o.dets[k].ms[j].evidence[i].1.v| - 1]));
  assert o.Out? ==> o.regId == TxtOr(Get(pp, U("register_id")));
  assert o.Out? ==> o.evalAt == (if EvD(pp).DMs? then Some(ToISO(EvD(pp).ms)) else None);
  assert o.Out? ==> o.note == SNOTE();
  assert o.Out? ==> o.open == SCnt(o.dets, U("open"));
  assert o.Out? && !o.ran && |o.rejected| > 0 ==> o.rejected[0].where == (if o.grace.None? then U("overdue_grace_days") else U("issue_id_commitment_scheme"));
  assert o.Out? && !o.ran && o.grace.None? && |o.rejected| > 0 ==> o.rejected[0].supplied == (if Get(pp, U("overdue_grace_days")).Some? then Get(pp, U("overdue_grace_days")).v else JNull);
  assert o.Out? && !o.ran && o.grace.Some? && |o.rejected| > 0 ==> o.rejected[0].supplied == (if NES(Get(pp, U("issue_id_commitment_scheme"))).Some? then JStr(NES(Get(pp, U("issue_id_commitment_scheme"))).v) else JNull);
  assert o.Out? && o.ran ==> o.rejected == SRejs(pp);
  assert o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].iid == TxtOr(Get(Some(SAcc(Iss(pp))[k]), U("issue_id")));
  assert o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].ctext == TxtOr(Get(Some(SAcc(Iss(pp))[k]), U("commitment_text")));
  assert o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].cdate == (if CdOf(SAcc(Iss(pp))[k]).DMs? then Some(ToISO(CdOf(SAcc(Iss(pp))[k]).ms)) else None);
  assert o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].valid == SCntV(SMsList(SAcc(Iss(pp))[k], Rem(pp)));
  assert o.Out? ==> forall k :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| ==> o.dets[k].hanote == SHANOTE();
  assert o.Out? ==> forall k, j :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| && 0 <= j < |o.dets[k].ms| && j < |SMins(SAcc(Iss(pp))[k])| ==> o.dets[k].ms[j].mid == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).mid;
  assert o.Out? ==> forall k, j :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| && 0 <= j < |o.dets[k].ms| && j < |SMins(SAcc(Iss(pp))[k])| ==> o.dets[k].ms[j].desc == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).desc;
  assert o.Out? ==> forall k, j :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| && 0 <= j < |o.dets[k].ms| && j < |SMins(SAcc(Iss(pp))[k])| ==> o.dets[k].ms[j].req == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).req;
  assert o.Out? ==> forall k, j :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| && 0 <= j < |o.dets[k].ms| && j < |SMins(SAcc(Iss(pp))[k])| ==> o.dets[k].ms[j].mstatus == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).mstatus;
  assert o.Out? ==> forall k, j :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| && 0 <= j < |o.dets[k].ms| && j < |SMins(SAcc(Iss(pp))[k])| ==> o.dets[k].ms[j].closedAt == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).closedAt;
  assert o.Out? ==> forall k, j :: 0 <= k < |o.dets| && k < |SAcc(Iss(pp))| && 0 <= j < |o.dets[k].ms| && j < |SMins(SAcc(Iss(pp))[k])| ==> o.dets[k].ms[j].evidence == SMs(SAcc(Iss(pp))[k], SMins(SAcc(Iss(pp))[k])[j], Rem(pp)).evidence;
}

method AssertHelpers()
{
  // Concrete facts for the shared helpers.
  assert U("A") == [65];
  assert U("20") == [50, 48];
  var jo: J := JObj([(U("issue_id"), JStr(U("sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")))]);
  assert Look([(U("issue_id"), JStr(U("sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")))], U("issue_id")) == Some(JStr(U("sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")));
  assert Get(Some(jo), U("issue_id")) == Some(JStr(U("sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")));
  assert Get(Some(JNum(1.0)), U("issue_id")).None?;
  assert IdOf(JObj([(U("issue_id"), JStr(U(" x ")))])) == U("x");
  assert IdOf(JNum(1.0)) == [];
  var jm: J := JObj([(U("milestone_id"), JStr(U("MS-1")))]);
  assert KeyOf(jm) == U("MS-1");
  assert NES(Some(JStr(U("   ")))) == None;
  assert TxtOr(Some(JStr(U("x")))) == U("x");
  assert TxtOr(None) == [];
  assert TxtOr(Some(JNum(5.0))) == [];
  assert WS(9) && WS(10) && WS(11) && WS(12) && WS(13) && WS(32) && WS(160) && WS(5760) && WS(8192) && WS(8202) && WS(8232) && WS(8233) && WS(8239) && WS(8287) && WS(12288) && WS(65279);
  assert !WS(8) && !WS(31) && !WS(33) && !WS(127) && !WS(8191) && !WS(8203);
  assert TrimL(U(" x")) == U("x");
  assert TrimL(U("x")) == U("x");
  assert TrimL(U("x ")) == U("x ");
  assert TrimR(U("x ")) == U("x");
  assert TrimR(U("x")) == U("x");
  assert TrimR(U(" x")) == U(" x");
  assert Trim(U(" x ")) == U("x");
  assert IsDig(48) && IsDig(57) && !IsDig(47) && !IsDig(58);
  assert Num([50, 48, 50, 52], 0, 4) == 2024;
  assert !IsCommit(U("sha256:"));
  assert !IsCommit(U("sha256:" + "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcde"));
  assert IntText(0) == U("0");
  assert IntText(9) == U("9");
  assert IntText(10) == U("10");
  assert IntText(123) == U("123");
  assert ParseDate(None) == DNull;
  assert ParseDate(Some(JNull)) == DNull;
  assert ParseDate(Some(JBool(true))) == DNull;
  assert ParseDate(Some(JStr(U("abc")))) == DNull;
  assert ParseDate(Some(JStr(U("")))) == DNull;
  assert ParseDate(Some(JNum(2024.0))) == DMs(1704067200000);
  assert ParseDate(Some(JNum(999.0))) == DUnsup;
  assert ParseDate(Some(JArr([]))) == DUnsup;
  assert R1() == U("absent or not a non-negative integer -- a grace window must be declared, never defaulted");
  assert R2() == U("must be exactly \"sha256-salted@1\" (SPEC.md \U{00a7}25.1) -- an MRA/consent-order issue id is a low-entropy enumerable identifier and a bare digest is barred");
  assert OPEN() == U("open");
  assert CLOSED() == U("closed");
  assert OVERDUE() == U("overdue");
  assert HOLD() == U("hold");
  assert ESC() == U("escalate");
  assert REV() == U("review_required");
  assert AUTO() == U("auto_pass");
  assert S_OPEN() == U("open");
  assert S_MISSING() == U("closed_missing_evidence");
  assert S_INVALID() == U("closed_invalid_evidence");
  assert S_VALID() == U("closed_valid_evidence");
}

// ================= witness lemmas (concrete dates, as the kernel reads and writes them)
lemma WitnessDayOverflow()
  ensures Finish(2024, 2, 30, 0, 0, 0, 0, true, 0) == DMs(1709251200000)
  ensures Finish(2024, 1, 1, 24, 0, 0, 0, false, 0) == DNull
  ensures Finish(-271821, 4, 19, 23, 0, 0, 0, true, -60) == DMs(-8640000000000000)
  ensures Finish(275760, 9, 13, 0, 0, 0, 1, true, 0) == DNull
{
}
// "2024-03-01T10:30:15.5+05:30"
lemma WitnessParseOffset() ensures ParseIso([50, 48, 50, 52, 45, 48, 51, 45, 48, 49, 84, 49, 48, 58, 51, 48, 58, 49, 53, 46, 53, 43, 48, 53, 58, 51, 48]) == DMs(1709269215500) {
  var s: seq<int> := [50, 48, 50, 52, 45, 48, 51, 45, 48, 49, 84, 49, 48, 58, 51, 48, 58, 49, 53, 46, 53, 43, 48, 53, 58, 51, 48];
  assert YearPart(s) == Some((2024, 4));
  assert Num(s, 5, 2) == 3 && Num(s, 8, 2) == 1 && Num(s, 11, 2) == 10 && Num(s, 14, 2) == 30 && Num(s, 17, 2) == 15;
  assert DigRun(s, 21) == 0 && DigRun(s, 20) == 1 && Frac(s, 20, 1) == 500 && s[20] != 48;
  assert Num(s, 22, 2) == 5 && Num(s, 25, 2) == 30;
  assert Finish(2024, 3, 1, 10, 30, 15, 500, false, 330) == DMs(1709269215500);
}
// "2024-01-01T24:00Z"
lemma WitnessParseMidnight() ensures ParseIso([50, 48, 50, 52, 45, 48, 49, 45, 48, 49, 84, 50, 52, 58, 48, 48, 90]) == DMs(1704153600000) {}
// "2024-01-01T10:30Z"
lemma WitnessParseNoSeconds() ensures ParseIso([50, 48, 50, 52, 45, 48, 49, 45, 48, 49, 84, 49, 48, 58, 51, 48, 90]) == DMs(1704105000000) {}
// "2024-01-01T24:00:01Z"
lemma WitnessParsePastMidnight() ensures ParseIso([50, 48, 50, 52, 45, 48, 49, 45, 48, 49, 84, 50, 52, 58, 48, 48, 58, 48, 49, 90]) == DNull {}
// "2024-01-01T00:00:00+24:00"
lemma WitnessParseOffset24() ensures ParseIso([50, 48, 50, 52, 45, 48, 49, 45, 48, 49, 84, 48, 48, 58, 48, 48, 58, 48, 48, 43, 50, 52, 58, 48, 48]) == DNull {}
// "2024-01-01T00:00:00+0530" (an offset form the model does not read)
lemma WitnessParseShortOffset() ensures ParseIso([50, 48, 50, 52, 45, 48, 49, 45, 48, 49, 84, 48, 48, 58, 48, 48, 58, 48, 48, 43, 48, 53, 51, 48]) == DUnsup {}
// "2024-01-01"
lemma WitnessParseDay() ensures ParseIso([50, 48, 50, 52, 45, 48, 49, 45, 48, 49]) == DMs(1704067200000) {}
// "-000001-12-31T23:59:59.999Z"
lemma WitnessParseNegativeYear() ensures ParseIso([45, 48, 48, 48, 48, 48, 49, 45, 49, 50, 45, 51, 49, 84, 50, 51, 58, 53, 57, 58, 53, 57, 46, 57, 57, 57, 90]) == DMs(-62167219200001) {
  var s: seq<int> := [45, 48, 48, 48, 48, 48, 49, 45, 49, 50, 45, 51, 49, 84, 50, 51, 58, 53, 57, 58, 53, 57, 46, 57, 57, 57, 90];
  assert s[0] == 45;
  assert Digs(s, 1, 6);
  assert Num(s, 1, 1) == 0 && Num(s, 1, 2) == 0 && Num(s, 1, 3) == 0 && Num(s, 1, 4) == 0 && Num(s, 1, 5) == 0 && Num(s, 1, 6) == 1;
  assert YearPart(s) == Some((-1, 7));
  assert DaysFromCivil(-1, 12) == -719559;
  assert Finish(-1, 12, 31, 23, 59, 59, 999, false, 0) == DMs(-62167219200001);
}
// ToISO(-62167219200001) is "-000001-12-31T23:59:59.999Z"
lemma WitnessIsoNegativeYear() ensures ToISO(-62167219200001) == [45, 48, 48, 48, 48, 48, 49, 45, 49, 50, 45, 51, 49, 84, 50, 51, 58, 53, 57, 58, 53, 57, 46, 57, 57, 57, 90] {}
// ToISO(1709269215500) is "2024-03-01T05:00:15.500Z"
lemma WitnessIsoOffset() ensures ToISO(1709269215500) == [50, 48, 50, 52, 45, 48, 51, 45, 48, 49, 84, 48, 53, 58, 48, 48, 58, 49, 53, 46, 53, 48, 48, 90] {
  assert 1709269215500 / 86400000 == 19783 && 1709269215500 % 86400000 == 18015500;
  assert 739251 / 146097 == 5 && 739251 - 5 * 146097 == 8766;
  assert (8766 - 8766 / 1460 + 8766 / 36524 - 8766 / 146096) / 365 == 24;
  assert 8766 - (365 * 24 + 24 / 4 - 24 / 100) == 0;
  assert Pad(2024, 4) == [50, 48, 50, 52];
}
