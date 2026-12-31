// Model of the plain-text-accounting verifier: journal text -> parse -> double-entry check ->
// balance assertions -> Merkle root and hashes. Text is a sequence of UTF-16 code units.
// The hash H (bytes to bytes) is a parameter: it is not proved, the logic around it is.
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt<T> = None | Some(v: T)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// ---------- input ----------
function Get(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> decreases |o| {
  if |o| == 0 then None else if o[|o| - 1].0 == k then Some(o[|o| - 1].1) else Get(o[..|o| - 1], k)
}
function JournalText(pp: Opt<J>): seq<int> {
  if pp.Some? && pp.v.JObj? then (var f := Get(pp.v.o, U("journal_text")); if f.Some? && f.v.JStr? then f.v.s else []) else []
}

// ---------- characters ----------
predicate IsWs(c: int) {
  c == 9 || c == 10 || c == 11 || c == 12 || c == 13 || c == 32 || c == 0xA0 || c == 0x1680 || (0x2000 <= c <= 0x200A)
  || c == 0x2028 || c == 0x2029 || c == 0x202F || c == 0x205F || c == 0x3000 || c == 0xFEFF
}
predicate IsLT(c: int) { c == 10 || c == 13 || c == 0x2028 || c == 0x2029 }
predicate IsDigit(c: int) { 48 <= c <= 57 }
predicate AllWs(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsWs(s[i]) }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function DVal(s: seq<int>): nat requires AllDigits(s) decreases |s| { if |s| == 0 then 0 else DVal(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) }
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }

// first index >= i whose unit is not a space or tab
function Lead(s: seq<int>, i: nat): nat requires i <= |s| ensures i <= Lead(s, i) <= |s| decreases |s| - i {
  if i < |s| && (s[i] == 32 || s[i] == 9) then Lead(s, i + 1) else i
}
// first index >= i whose unit is whitespace (or '=' when stopEq)
function TokEnd(s: seq<int>, i: nat, stopEq: bool): nat requires i <= |s| ensures i <= TokEnd(s, i, stopEq) <= |s| decreases |s| - i {
  if i < |s| && !IsWs(s[i]) && !(stopEq && s[i] == 61) then TokEnd(s, i + 1, stopEq) else i
}
function WsRun(s: seq<int>, i: nat): nat requires i <= |s| ensures i <= WsRun(s, i) <= |s| decreases |s| - i {
  if i < |s| && IsWs(s[i]) then WsRun(s, i + 1) else i
}
function DCRun(s: seq<int>, i: nat): nat requires i <= |s| ensures i <= DCRun(s, i) <= |s| decreases |s| - i {
  if i < |s| && (IsDigit(s[i]) || s[i] == 44) then DCRun(s, i + 1) else i
}

// ---------- lines ----------
function FirstNL(s: seq<int>, i: nat): nat requires i <= |s| ensures i <= FirstNL(s, i) <= |s| decreases |s| - i {
  if i < |s| && s[i] != 10 then FirstNL(s, i + 1) else i
}
function Split(s: seq<int>): seq<seq<int>> decreases |s| {
  var k := FirstNL(s, 0); if k == |s| then [s] else [s[..k]] + Split(s[k + 1..])
}

// ---------- the amount pattern  -?\+?[\d,]+\.?\d*  as a whole-token match ----------
predicate AmtPat(t: seq<int>) {
  var i0 := if |t| > 0 && t[0] == 45 then 1 else 0;
  var i1 := if i0 < |t| && t[i0] == 43 then i0 + 1 else i0;
  var j := DCRun(t, i1);
  j > i1 && (j == |t| || (t[j] == 46 && AllDigits(t[j + 1..])))
}
function NoCommas(s: seq<int>): seq<int> decreases |s| { if |s| == 0 then [] else (if s[0] == 44 then [] else [s[0]]) + NoCommas(s[1..]) }
function DotAt(s: seq<int>, i: nat): nat requires i <= |s| ensures i <= DotAt(s, i) <= |s| decreases |s| - i {
  if i < |s| && s[i] != 46 then DotAt(s, i + 1) else i
}
function Pad2(d: seq<int>): seq<int> { (d + [48, 48])[..2] }
lemma Pad2Digits(d: seq<int>) requires AllDigits(d) ensures AllDigits(Pad2(d)) { }
// amountToCents: None when the integer or decimal part is not digits
function Cents(t: seq<int>): Opt<int> {
  var c := NoCommas(t);
  var neg := |c| > 0 && c[0] == 45;
  var u := if neg || (|c| > 0 && c[0] == 43) then c[1..] else c;
  var d := DotAt(u, 0);
  var ip := if d == 0 then [48] else u[..d];
  var rest := if d < |u| then u[d + 1..] else [];
  var dp := rest[..DotAt(rest, 0)];
  if !AllDigits(ip) || |dp| > 2 || !AllDigits(dp) then None
  else (Pad2Digits(dp); var v := DVal(ip) * 100 + DVal(Pad2(dp)); Some(if neg then -v else v))
}

// ---------- POSTING_RE ----------
datatype PM = PM(acct: seq<int>, amt: seq<int>, asrt: Opt<seq<int>>)
// after the account: separator, amount, optional "= amount", trailing whitespace
function Tail(s: seq<int>, e: nat): Opt<(seq<int>, Opt<seq<int>>)> requires e <= |s| {
  var a := Lead(s, e);
  if !(a - e >= 2 || (a - e == 1 && s[e] == 9)) then None
  else
    var b := TokEnd(s, a, true);
    if !AmtPat(s[a..b]) then None
    else
      var r := s[b..];
      var i := WsRun(r, 0);
      var asrt: Opt<seq<int>> :=
        if i < |r| && r[i] == 61 then
          (var j := WsRun(r, i + 1); var k := TokEnd(r, j, false); if AmtPat(r[j..k]) && AllWs(r[k..]) then Some(r[j..k]) else None)
        else None;
      if asrt.Some? then Some((s[a..b], asrt)) else if AllWs(r) then Some((s[a..b], None)) else None
}
predicate NoTab(s: seq<int>) { forall i :: 0 <= i < |s| ==> s[i] != 9 }
// the lazy account: ends e = p+2, p+3, ... are tried first, then p+1
function SearchE(s: seq<int>, p: nat, e: nat): Opt<PM> requires p < |s| && p + 2 <= e decreases |s| + 1 - e {
  if e > |s| then (var t := Tail(s, p + 1); if t.Some? then Some(PM(s[p..p + 1], t.v.0, t.v.1)) else None)
  else if NoTab(s[p..e]) && !IsWs(s[e - 1]) && Tail(s, e).Some? then Some(PM(s[p..e], Tail(s, e).v.0, Tail(s, e).v.1))
  else SearchE(s, p, e + 1)
}
function PostingRE(s: seq<int>): Opt<PM> {
  var p := Lead(s, 0);
  if p == 0 || p >= |s| || IsWs(s[p]) then None else SearchE(s, p, p + 2)
}
// POSTING_NOAMOUNT_RE: ^[ \t]+(\S(?:.*\S)?)\s*$
function LastNonWs(s: seq<int>, i: int): int requires -1 <= i < |s| ensures -1 <= LastNonWs(s, i) <= i decreases i + 1 {
  if i < 0 then -1 else if !IsWs(s[i]) then i else LastNonWs(s, i - 1)
}
predicate NoLT(s: seq<int>) { forall i :: 0 <= i < |s| ==> !IsLT(s[i]) }
function NoAmt(s: seq<int>): Opt<seq<int>> {
  var p := Lead(s, 0);
  if p == 0 || p >= |s| || IsWs(s[p]) then None
  else var q := LastNonWs(s, |s| - 1);
    if q <= p then Some(s[p..p + 1]) else if NoLT(s[p + 1..q]) then Some(s[p..q + 1]) else None
}

// ---------- the parser ----------
datatype Post = Post(account: seq<int>, cents: Opt<int>, asserted: Opt<int>, line: int)
datatype Txn = Txn(date: seq<int>, desc: seq<int>, posts: seq<Post>)
datatype Dir = Dir(line: int, text: seq<int>)
datatype PState = PState(txns: seq<Txn>, unsup: seq<Dir>, cur: Opt<Txn>)

predicate DateMatch(s: seq<int>) {
  |s| >= 10 && IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) && (s[4] == 45 || s[4] == 47)
  && IsDigit(s[5]) && IsDigit(s[6]) && (s[7] == 45 || s[7] == 47) && IsDigit(s[8]) && IsDigit(s[9])
}
function Close(st: PState): PState { if st.cur.Some? then PState(st.txns + [st.cur.v], st.unsup, None) else st }
function AddPost(st: PState, p: Post): PState requires st.cur.Some? {
  PState(st.txns, st.unsup, Some(Txn(st.cur.v.date, st.cur.v.desc, st.cur.v.posts + [p])))
}
function Skip(st: PState, raw: seq<int>, n: int): PState { PState(st.txns, st.unsup + [Dir(n, raw)], st.cur) }
function Step(st: PState, raw: seq<int>, n: int): PState {
  if AllWs(raw) then Close(st)
  else if !(raw[0] == 32 || raw[0] == 9) then
    (var c := Close(st); if DateMatch(raw) then PState(c.txns, c.unsup, Some(Txn(raw[..10], Trim(raw[10..]), []))) else Skip(c, raw, n))
  else if st.cur.None? then Skip(st, raw, n)
  else
    var pm := PostingRE(raw);
    if pm.Some? then
      (var c := Cents(pm.v.amt);
       if c.None? then Skip(st, raw, n)
       else AddPost(st, Post(pm.v.acct, c, if pm.v.asrt.Some? then Cents(pm.v.asrt.v) else None, n)))
    else
      var na := NoAmt(raw);
      if na.Some? then AddPost(st, Post(na.v, None, None, n)) else Skip(st, raw, n)
}
function ParseLines(ls: seq<seq<int>>, i: nat, st: PState): PState requires i <= |ls| decreases |ls| - i {
  if i == |ls| then Close(st) else ParseLines(ls, i + 1, Step(st, ls[i], i + 1))
}
function Parse(text: seq<int>): PState { ParseLines(Split(text), 0, PState([], [], None)) }

// ---------- running balances, as a plain JavaScript object ----------
datatype BV = BNum(n: int) | BStr(s: seq<int>)
datatype Imb = Imb(index: int, date: seq<int>, desc: seq<int>, reason: seq<int>, cents: int)
datatype Fail = Fail(account: seq<int>, line: int, expected: int, actual: BV)

const PROTO_FNS: seq<seq<int>> := [U("__defineGetter__"), U("__defineSetter__"), U("hasOwnProperty"), U("__lookupGetter__"), U("__lookupSetter__"), U("isPrototypeOf"), U("propertyIsEnumerable"), U("toString"), U("valueOf"), U("toLocaleString")]
// what a missing key reads as: Object.prototype's own members, or 0
function Prev(bal: map<seq<int>, BV>, k: seq<int>): BV {
  if k in bal then bal[k]
  else if k == U("__proto__") then BStr(U("[object Object]"))
  else if k == U("constructor") then BStr(U("function Object() { [native code] }"))
  else if k in PROTO_FNS then BStr(U("function ") + k + U("() { [native code] }"))
  else BNum(0)
}
function Digits(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else Digits(n / 10) + [48 + n % 10] }
function NoTrailZeros(d: seq<int>): seq<int> decreases |d| { if |d| > 1 && d[|d| - 1] == 48 then NoTrailZeros(d[..|d| - 1]) else d }
// how JavaScript writes a whole number: plain digits below 10^21, exponent form from there on
function NumStr(n: nat): seq<int> {
  if n < 1000000000000000000000 then Digits(n)
  else
    var d := Digits(n); var m := NoTrailZeros(d);
    (if |m| > 1 then [m[0], 46] + m[1..] else m) + [101, 43] + Digits(if |d| > 0 then |d| - 1 else 0)
}
function IntStr(n: int): seq<int> { if n < 0 then [45] + NumStr(-n) else NumStr(n) }
function AddBV(b: BV, c: int): BV { match b case BNum(n) => BNum(n + c) case BStr(s) => BStr(s + IntStr(c)) }

datatype CState = CState(bal: map<seq<int>, BV>, keys: seq<seq<int>>, imb: seq<Imb>, fails: seq<Fail>, balanced: nat, checked: nat, leaves: seq<seq<int>>)

function ApplyPosts(st: CState, ps: seq<Post>): CState decreases |ps| {
  if |ps| == 0 then st
  else
    var p := ps[0];
    var c := if p.cents.Some? then p.cents.v else 0;
    var next := AddBV(Prev(st.bal, p.account), c);
    var stored := p.account != U("__proto__");
    var bal := if stored then st.bal[p.account := next] else st.bal;
    var keys := if stored && p.account !in st.bal then st.keys + [p.account] else st.keys;
    var checked := if p.asserted.Some? then st.checked + 1 else st.checked;
    var fails := if p.asserted.Some? && next != BNum(p.asserted.v) then st.fails + [Fail(p.account, p.line, p.asserted.v, next)] else st.fails;
    ApplyPosts(CState(bal, keys, st.imb, fails, st.balanced, checked, st.leaves), ps[1..])
}
function Elided(ps: seq<Post>): nat decreases |ps| { if |ps| == 0 then 0 else (if ps[0].cents.None? then 1 else 0) + Elided(ps[1..]) }
function Known(ps: seq<Post>): int decreases |ps| { if |ps| == 0 then 0 else (if ps[0].cents.Some? then ps[0].cents.v else 0) + Known(ps[1..]) }
function Fill(ps: seq<Post>, f: int): seq<Post> decreases |ps| {
  if |ps| == 0 then [] else [if ps[0].cents.None? then Post(ps[0].account, Some(f), ps[0].asserted, ps[0].line) else ps[0]] + Fill(ps[1..], f)
}

// ---------- amounts too large for the tool to hold ----------
// the smallest whole amount that reading a journal turns into infinity, and the same in cents
const LIM: int := 1797693134862315789226286812165035916520847142380016712479382223222035231341267111617628693504333954229321937673469181396880116314214761114064968745525117637389353411086789271262685364541748897965728618761797693718338450116129141710722260332606593031357723542743241130414168613636782190533317908994566651905
const BIG: int := LIM * 100
predicate Huge(x: int) { x >= BIG || x <= -BIG }
predicate ProtoName(a: seq<int>) { a == U("__proto__") || a == U("constructor") || a in PROTO_FNS }
function ReadHuge(ps: seq<Post>): bool decreases |ps| {
  |ps| > 0 && ((ps[0].cents.Some? && Huge(ps[0].cents.v)) || (ps[0].asserted.Some? && Huge(ps[0].asserted.v)) || ReadHuge(ps[1..]))
}
function SumHuge(ps: seq<Post>, acc: int): bool decreases |ps| {
  Huge(acc) || (|ps| > 0 && SumHuge(ps[1..], acc + (if ps[0].cents.Some? then ps[0].cents.v else 0)))
}
function Val(bal: map<seq<int>, int>, a: seq<int>): int { if a in bal then bal[a] else 0 }
// number balances only: a name that reads as an Object.prototype member holds text
function WalkHuge(ps: seq<Post>, bal: map<seq<int>, int>): (bool, map<seq<int>, int>) decreases |ps| {
  if |ps| == 0 then (false, bal)
  else if ProtoName(ps[0].account) then WalkHuge(ps[1..], bal)
  else
    var next := Val(bal, ps[0].account) + (if ps[0].cents.Some? then ps[0].cents.v else 0);
    var r := WalkHuge(ps[1..], bal[ps[0].account := next]);
    (Huge(next) || r.0, r.1)
}
function OutsideFrom(ts: seq<Txn>, i: nat, bal: map<seq<int>, int>): bool requires i <= |ts| decreases |ts| - i {
  if i == |ts| then false
  else if ReadHuge(ts[i].posts) then true
  else if Elided(ts[i].posts) > 1 then OutsideFrom(ts, i + 1, bal)
  else
    var w := WalkHuge(if Elided(ts[i].posts) == 1 then Fill(ts[i].posts, -Known(ts[i].posts)) else ts[i].posts, bal);
    SumHuge(ts[i].posts, 0) || w.0 || OutsideFrom(ts, i + 1, w.1)
}

// ---------- canonical JSON text ----------
function HexD(n: int): int { var d := n % 16; if d < 10 then 48 + d else 87 + d }
function Hex2(b: int): seq<int> { [HexD((b % 256) / 16), HexD(b)] }
function Hex(bs: seq<int>): seq<int> decreases |bs| { if |bs| == 0 then [] else Hex2(bs[0]) + Hex(bs[1..]) }
function UEsc(c: int): seq<int> { [92, 117, HexD(c / 4096), HexD(c / 256), HexD(c / 16), HexD(c)] }
predicate Lead16(c: int) { 0xD800 <= c <= 0xDBFF }
predicate Trail16(c: int) { 0xDC00 <= c <= 0xDFFF }
function Esc(s: seq<int>): seq<int> decreases |s| {
  if |s| == 0 then []
  else if Lead16(s[0]) && |s| > 1 && Trail16(s[1]) then [s[0], s[1]] + Esc(s[2..])
  else
    var c := s[0];
    (if c == 34 then [92, 34] else if c == 92 then [92, 92] else if c == 8 then [92, 98] else if c == 9 then [92, 116]
     else if c == 10 then [92, 110] else if c == 12 then [92, 102] else if c == 13 then [92, 114]
     else if 0 <= c < 32 || Lead16(c) || Trail16(c) then UEsc(c) else [c]) + Esc(s[1..])
}
function Q(s: seq<int>): seq<int> { [34] + Esc(s) + [34] }
function Join(xs: seq<seq<int>>): seq<int> decreases |xs| { if |xs| == 0 then [] else if |xs| == 1 then xs[0] else xs[0] + [44] + Join(xs[1..]) }
function CentsJ(c: Opt<int>): seq<int> { if c.Some? then IntStr(c.v) else U("null") }
function PostsJ(ps: seq<Post>): seq<seq<int>> decreases |ps| {
  if |ps| == 0 then [] else [U("{\"account\":") + Q(ps[0].account) + U(",\"cents\":") + CentsJ(ps[0].cents) + U("}")] + PostsJ(ps[1..])
}
opaque function LeafJ(idx: int, t: Txn, ps: seq<Post>): seq<int> {
  U("{\"date\":") + Q(t.date) + U(",\"description\":") + Q(t.desc) + U(",\"index\":") + IntStr(idx) + U(",\"postings\":[") + Join(PostsJ(ps)) + U("]}")
}

// ---------- UTF-8 as the kernel's utf8ToBytes ----------
function Utf8One(c: int): seq<int> {
  if c < 0x80 then [c]
  else if c < 0x800 then [0xC0 + c / 64, 0x80 + c % 64]
  else if c < 0x10000 then [0xE0 + c / 4096, 0x80 + (c / 64) % 64, 0x80 + c % 64]
  else [0xF0 + c / 262144, 0x80 + (c / 4096) % 64, 0x80 + (c / 64) % 64, 0x80 + c % 64]
}
function Utf8(s: seq<int>): seq<int> decreases |s| {
  if |s| == 0 then []
  else if Lead16(s[0]) && |s| > 1 && Trail16(s[1]) then Utf8One((s[0] - 0xD800) * 0x400 + (s[1] - 0xDC00) + 0x10000) + Utf8(s[2..])
  else if Lead16(s[0]) || Trail16(s[0]) then Utf8One(0xFFFD) + Utf8(s[1..])
  else Utf8One(s[0]) + Utf8(s[1..])
}

// ---------- RFC 6962 Merkle tree over the leaf texts ----------
function Pow2Below(k: nat, n: nat): nat requires 1 <= k < n ensures 1 <= Pow2Below(k, n) < n decreases n - k {
  if k * 2 < n then Pow2Below(k * 2, n) else k
}
opaque function Merkle(H: seq<int> -> seq<int>, ls: seq<seq<int>>): seq<int> decreases |ls| {
  if |ls| == 0 then H([])
  else if |ls| == 1 then H([0] + ls[0])
  else var k := Pow2Below(1, |ls|); H([1] + Merkle(H, ls[..k]) + Merkle(H, ls[k..]))
}

// ---------- one transaction ----------
const R_MULTI := U("unsupported_multiple_elided_postings")
const R_IMB := U("imbalanced")
function DoTxn(st: CState, idx: int, t: Txn): CState {
  if Elided(t.posts) > 1 then
    CState(st.bal, st.keys, st.imb + [Imb(idx, t.date, t.desc, R_MULTI, 0)], st.fails, st.balanced, st.checked, st.leaves + [Utf8(LeafJ(idx, t, t.posts))])
  else
    var sum := Known(t.posts);
    var rs := if Elided(t.posts) == 1 then Fill(t.posts, -sum) else t.posts;
    var imbc := if Elided(t.posts) == 1 then 0 else sum;
    var s1 := if imbc != 0 then CState(st.bal, st.keys, st.imb + [Imb(idx, t.date, t.desc, R_IMB, imbc)], st.fails, st.balanced, st.checked, st.leaves)
              else CState(st.bal, st.keys, st.imb, st.fails, st.balanced + 1, st.checked, st.leaves);
    var s2 := ApplyPosts(s1, rs);
    CState(s2.bal, s2.keys, s2.imb, s2.fails, s2.balanced, s2.checked, s2.leaves + [Utf8(LeafJ(idx, t, rs))])
}
function DoTxns(st: CState, ts: seq<Txn>, i: nat): CState requires i <= |ts| decreases |ts| - i {
  if i == |ts| then st else DoTxns(DoTxn(st, i, ts[i]), ts, i + 1)
}

// ---------- sorting account names ----------
predicate LexLt(a: seq<int>, b: seq<int>) decreases |a| {
  if |a| == 0 then |b| > 0 else if |b| == 0 then false else if a[0] != b[0] then a[0] < b[0] else LexLt(a[1..], b[1..])
}
// numeric order of canonical array-index texts: shorter first, then by units
predicate NumLt(a: seq<int>, b: seq<int>) { |a| < |b| || (|a| == |b| && LexLt(a, b)) }
function Insert(x: seq<int>, s: seq<seq<int>>, lt: (seq<int>, seq<int>) -> bool): seq<seq<int>> decreases |s| {
  if |s| == 0 then [x] else if lt(x, s[0]) then [x] + s else [s[0]] + Insert(x, s[1..], lt)
}
function Sort(s: seq<seq<int>>, lt: (seq<int>, seq<int>) -> bool): seq<seq<int>> decreases |s| {
  if |s| == 0 then [] else Insert(s[0], Sort(s[1..], lt), lt)
}
// a canonical array index ("0" or no leading zero, below 2^32 - 1) is listed first by JavaScript objects
predicate IsIndex(k: seq<int>) { |k| > 0 && AllDigits(k) && (k[0] != 48 || |k| == 1) && |k| <= 10 && DVal(k) < 4294967295 }
function Filter(s: seq<seq<int>>, want: bool): seq<seq<int>> decreases |s| {
  if |s| == 0 then [] else (if IsIndex(s[0]) == want then [s[0]] else []) + Filter(s[1..], want)
}

// ---------- the output ----------
datatype Out = Out(parsed: nat, balanced: nat, imb: seq<Imb>, checked: nat, fails: seq<Fail>, unsup: seq<Dir>,
                   accounts: seq<(seq<int>, BV)>, merkle: seq<int>, schema: seq<int>, eventType: seq<int>, adapter: seq<int>,
                   status: seq<int>, inputHash: seq<int>, outputHash: seq<int>,
                   xTxns: nat, xBalanced: nat, xImb: nat, xChecked: nat, xFails: nat, xUnsup: nat, outside: bool)

function BVJ(b: BV): seq<int> { match b case BNum(n) => IntStr(n) case BStr(s) => Q(s) }
function AccJ(ks: seq<seq<int>>, bal: map<seq<int>, BV>): seq<seq<int>> decreases |ks| {
  if |ks| == 0 then [] else [Q(ks[0]) + [58] + BVJ(if ks[0] in bal then bal[ks[0]] else BNum(0))] + AccJ(ks[1..], bal)
}
function FailsJ(fs: seq<Fail>): seq<seq<int>> decreases |fs| {
  if |fs| == 0 then [] else [U("{\"account\":") + Q(fs[0].account) + U(",\"actual_cents\":") + BVJ(fs[0].actual) + U(",\"expected_cents\":") + IntStr(fs[0].expected) + U(",\"line\":") + IntStr(fs[0].line) + U("}")] + FailsJ(fs[1..])
}
function ImbJ(xs: seq<Imb>): seq<seq<int>> decreases |xs| {
  if |xs| == 0 then [] else [U("{\"date\":") + Q(xs[0].date) + U(",\"description\":") + Q(xs[0].desc) + U(",\"imbalance_cents\":") + IntStr(xs[0].cents) + U(",\"index\":") + IntStr(xs[0].index) + U(",\"reason\":") + Q(xs[0].reason) + U("}")] + ImbJ(xs[1..])
}
function DirJ(ds: seq<Dir>): seq<seq<int>> decreases |ds| {
  if |ds| == 0 then [] else [U("{\"line\":") + IntStr(ds[0].line) + U(",\"text\":") + Q(ds[0].text) + U("}")] + DirJ(ds[1..])
}
opaque function FindingsJ(parsed: nat, c: CState, unsup: seq<Dir>, sorted: seq<seq<int>>, merkle: seq<int>): seq<int> {
  U("{\"accounts\":{") + Join(AccJ(Sort(Filter(sorted, true), NumLt) + Filter(sorted, false), c.bal)) + U("},\"balance_assertion_failures\":[") + Join(FailsJ(c.fails))
  + U("],\"balance_assertions_checked\":") + IntStr(c.checked) + U(",\"balanced_transaction_count\":") + IntStr(c.balanced)
  + U(",\"imbalanced_transactions\":[") + Join(ImbJ(c.imb)) + U("],\"merkle_root\":") + Q(merkle)
  + U(",\"parsed_transaction_count\":") + IntStr(parsed) + U(",\"unsupported_directives\":[") + Join(DirJ(unsup)) + U("]}")
}
function Pairs(ks: seq<seq<int>>, bal: map<seq<int>, BV>): seq<(seq<int>, BV)> decreases |ks| {
  if |ks| == 0 then [] else [(ks[0], if ks[0] in bal then bal[ks[0]] else BNum(0))] + Pairs(ks[1..], bal)
}
const PFX := U("sha256:")

// ---------- results worked out from the parsed transactions alone ----------
ghost function SpElided(ps: seq<Post>): nat decreases |ps| {
  if |ps| == 0 then 0 else if ps[0].cents.None? then 1 + SpElided(ps[1..]) else SpElided(ps[1..])
}
ghost function SpKnown(ps: seq<Post>): int decreases |ps| {
  if |ps| == 0 then 0 else (if ps[0].cents.Some? then ps[0].cents.v else 0) + SpKnown(ps[1..])
}
ghost function SpFill(ps: seq<Post>, f: int): seq<Post> decreases |ps| {
  if |ps| == 0 then [] else [if ps[0].cents.None? then Post(ps[0].account, Some(f), ps[0].asserted, ps[0].line) else ps[0]] + SpFill(ps[1..], f)
}
// a transaction is counted by the check when at most one posting has no amount
ghost function SpCounted(t: Txn): bool { SpElided(t.posts) <= 1 }
// a counted transaction balances when one posting is filled in, or no posting is missing and the amounts add to zero
ghost function SpBalancedTxn(t: Txn): bool { SpElided(t.posts) <= 1 && (SpElided(t.posts) == 1 || SpKnown(t.posts) == 0) }
// the postings after the missing amount is filled in
ghost function SpResolved(t: Txn): seq<Post> { if SpElided(t.posts) == 1 then SpFill(t.posts, -SpKnown(t.posts)) else t.posts }
// the entry for a transaction that does not balance
ghost function SpImbOne(i: nat, t: Txn): Imb {
  if SpElided(t.posts) > 1 then Imb(i, t.date, t.desc, R_MULTI, 0)
  else if SpElided(t.posts) == 1 then Imb(i, t.date, t.desc, R_IMB, 0)
  else Imb(i, t.date, t.desc, R_IMB, SpKnown(t.posts))
}
// count of balanced transactions among those from index i onward
ghost function SpBal(ts: seq<Txn>, i: nat, n: nat): nat decreases |ts| - i {
  if i >= |ts| then n
  else if SpBalancedTxn(ts[i]) then SpBal(ts, i + 1, n + 1)
  else SpBal(ts, i + 1, n)
}
// imbalanced transactions among those from index i onward, in order
ghost function SpImb(ts: seq<Txn>, i: nat, acc: seq<Imb>): seq<Imb> decreases |ts| - i {
  if i >= |ts| then acc
  else if SpBalancedTxn(ts[i]) then SpImb(ts, i + 1, acc)
  else SpImb(ts, i + 1, acc + [SpImbOne(i, ts[i])])
}
// apply postings in order: running balances, account keys, assertion failures and assertions checked
ghost function SpPosts(bal: map<seq<int>, BV>, keys: seq<seq<int>>, fs: seq<Fail>, ck: nat, ps: seq<Post>): (map<seq<int>, BV>, seq<seq<int>>, seq<Fail>, nat) decreases |ps| {
  if |ps| == 0 then (bal, keys, fs, ck)
  else
    var p := ps[0];
    var c := if p.cents.Some? then p.cents.v else 0;
    var next := AddBV(Prev(bal, p.account), c);
    var stored := p.account != U("__proto__");
    var bal2 := if stored then bal[p.account := next] else bal;
    var keys2 := if stored && p.account !in bal then keys + [p.account] else keys;
    var ck2 := if p.asserted.Some? then ck + 1 else ck;
    var fs2 := if p.asserted.Some? && next != BNum(p.asserted.v) then fs + [Fail(p.account, p.line, p.asserted.v, next)] else fs;
    SpPosts(bal2, keys2, fs2, ck2, ps[1..])
}
// walk the transactions in order; skipped transactions (several missing amounts) do not touch the balances or assertions
ghost function SpMachine(ts: seq<Txn>, i: nat, bal: map<seq<int>, BV>, keys: seq<seq<int>>, fs: seq<Fail>, ck: nat): (map<seq<int>, BV>, seq<seq<int>>, seq<Fail>, nat) decreases |ts| - i {
  if i >= |ts| then (bal, keys, fs, ck)
  else if SpElided(ts[i].posts) > 1 then SpMachine(ts, i + 1, bal, keys, fs, ck)
  else
    var r := SpPosts(bal, keys, fs, ck, SpResolved(ts[i]));
    SpMachine(ts, i + 1, r.0, r.1, r.2, r.3)
}

// one leaf text per transaction, in order, holding the postings after filling
ghost function SpLeafList(ts: seq<Txn>): seq<seq<int>> { seq(|ts|, k requires 0 <= k < |ts| => Utf8(LeafJ(k, ts[k], SpResolved(ts[k])))) }
// the postings the tool applies to the balances, in order
ghost function Applied(ts: seq<Txn>, i: nat): seq<Post> decreases |ts| - i {
  if i >= |ts| then [] else (if SpCounted(ts[i]) then SpResolved(ts[i]) else []) + Applied(ts, i + 1)
}
ghost function AcctSum(ps: seq<Post>, a: seq<int>): int decreases |ps| {
  if |ps| == 0 then 0 else (if ps[0].account == a && ps[0].cents.Some? then ps[0].cents.v else 0) + AcctSum(ps[1..], a)
}
// the running balance of the account posted at step n is too large
ghost predicate HugeAt(ps: seq<Post>, n: int) requires 0 < n <= |ps| { !ProtoName(ps[n - 1].account) && Huge(AcctSum(ps[..n], ps[n - 1].account)) }
ghost function BalancedCount(ts: seq<Txn>): nat { SpBal(ts, 0, 0) }
ghost function ImbList(ts: seq<Txn>): seq<Imb> { SpImb(ts, 0, []) }
ghost function BalMap(ts: seq<Txn>): map<seq<int>, BV> { SpMachine(ts, 0, map[], [], [], 0).0 }
ghost function AcctKeys(ts: seq<Txn>): seq<seq<int>> { SpMachine(ts, 0, map[], [], [], 0).1 }
ghost function FailsList(ts: seq<Txn>): seq<Fail> { SpMachine(ts, 0, map[], [], [], 0).2 }
ghost function CheckedCount(ts: seq<Txn>): nat { SpMachine(ts, 0, map[], [], [], 0).3 }
ghost function BalPairs(ts: seq<Txn>): seq<(seq<int>, BV)> { Pairs(Sort(AcctKeys(ts), LexLt), BalMap(ts)) }

opaque function Compute(H: seq<int> -> seq<int>, pp: Opt<J>): Out {
  var text := JournalText(pp);
  var ps := Parse(text);
  var c := DoTxns(CState(map[], [], [], [], 0, 0, []), ps.txns, 0);
  var sorted := Sort(c.keys, LexLt);
  var merkle := PFX + Hex(Merkle(H, c.leaves));
  var status := if |c.imb| == 0 && |c.fails| == 0 then U("success") else U("error");
  Out(|ps.txns|, c.balanced, c.imb, c.checked, c.fails, ps.unsup, Pairs(sorted, c.bal), merkle,
      U("ainumbers.evidence.v0.1"), U("journal_verification"), U("native-tool"), status,
      PFX + Hex(H(Utf8(text))), PFX + Hex(H(Utf8(FindingsJ(|ps.txns|, c, ps.unsup, sorted, merkle)))),
      |ps.txns|, c.balanced, |c.imb|, c.checked, |c.fails|, |ps.unsup|,
      OutsideFrom(ps.txns, 0, map[]))
}

lemma ResultFacts(H: seq<int> -> seq<int>, pp: Opt<J>)
  ensures Compute(H, pp).parsed == |Parse(JournalText(pp)).txns|
  ensures var ts := Parse(JournalText(pp)).txns; Compute(H, pp).balanced == BalancedCount(ts)
  ensures var ts := Parse(JournalText(pp)).txns; Compute(H, pp).imb == ImbList(ts)
  ensures var ts := Parse(JournalText(pp)).txns; Compute(H, pp).checked == CheckedCount(ts)
  ensures var ts := Parse(JournalText(pp)).txns; Compute(H, pp).fails == FailsList(ts)
  ensures Compute(H, pp).unsup == Parse(JournalText(pp)).unsup
  ensures var ts := Parse(JournalText(pp)).txns; Compute(H, pp).accounts == BalPairs(ts)
  ensures var ts := Parse(JournalText(pp)).txns; Compute(H, pp).status == (if |ImbList(ts)| == 0 && |FailsList(ts)| == 0 then U("success") else U("error"))
  ensures Compute(H, pp).inputHash == PFX + Hex(H(Utf8(JournalText(pp))))
  ensures Compute(H, pp).schema == U("ainumbers.evidence.v0.1")
  ensures Compute(H, pp).eventType == U("journal_verification")
  ensures Compute(H, pp).adapter == U("native-tool")
  ensures Compute(H, pp).xTxns == |Parse(JournalText(pp)).txns|
  ensures var ts := Parse(JournalText(pp)).txns; Compute(H, pp).xBalanced == BalancedCount(ts)
  ensures var ts := Parse(JournalText(pp)).txns; Compute(H, pp).xImb == |ImbList(ts)|
  ensures var ts := Parse(JournalText(pp)).txns; Compute(H, pp).xChecked == CheckedCount(ts)
  ensures var ts := Parse(JournalText(pp)).txns; Compute(H, pp).xFails == |FailsList(ts)|
  ensures Compute(H, pp).xUnsup == |Parse(JournalText(pp)).unsup|
  ensures Compute(H, pp).parsed == Compute(H, pp).balanced + |Compute(H, pp).imb|
  ensures forall i :: 0 <= i < |Compute(H, pp).imb| ==> ((Compute(H, pp).imb[i].reason == U("imbalanced") && Compute(H, pp).imb[i].cents != 0) || (Compute(H, pp).imb[i].reason == U("unsupported_multiple_elided_postings") && Compute(H, pp).imb[i].cents == 0))
  ensures forall f :: f in Compute(H, pp).fails ==> f.actual != BNum(f.expected)
{
  reveal Compute();
  var text := JournalText(pp);
  var ps := Parse(text);
  var ts := ps.txns;
  var st := CState(map[], [], [], [], 0, 0, []);
  var c := DoTxns(st, ts, 0);
  DoTxnsSpecRec(ts, 0, st);
  DoTxnsBalSpec(ts, 0, st);
  DoTxnsImbSpec(ts, 0, st);
  assert c.bal == BalMap(ts) && c.keys == AcctKeys(ts) && c.fails == FailsList(ts) && c.checked == CheckedCount(ts);
  assert c.imb == ImbList(ts) && c.balanced == BalancedCount(ts);
  SpImbOK(ts, 0, []);
  SpBalImbCount(ts, 0, 0, []);
  SpMachineFailsOK(ts, 0, st.bal, st.keys, st.fails, st.checked);
}
lemma HashFacts(H: seq<int> -> seq<int>, pp: Opt<J>)
  ensures var ts := Parse(JournalText(pp)).txns; Compute(H, pp).merkle == PFX + Hex(Merkle(H, SpLeafList(ts)))
  ensures var ts := Parse(JournalText(pp)).txns; var sorted := Sort(AcctKeys(ts), LexLt); var merkle := PFX + Hex(Merkle(H, SpLeafList(ts))); Compute(H, pp).outputHash == PFX + Hex(H(Utf8(FindingsJ(|ts|, CState(BalMap(ts), AcctKeys(ts), ImbList(ts), FailsList(ts), BalancedCount(ts), CheckedCount(ts), SpLeafList(ts)), Parse(JournalText(pp)).unsup, sorted, merkle))))
{
  reveal Compute();
  var text := JournalText(pp);
  var ps := Parse(text);
  var ts := ps.txns;
  var st := CState(map[], [], [], [], 0, 0, []);
  var c := DoTxns(st, ts, 0);
  DoTxnsSpecRec(ts, 0, st);
  DoTxnsBalSpec(ts, 0, st);
  DoTxnsImbSpec(ts, 0, st);
  assert c.bal == BalMap(ts) && c.keys == AcctKeys(ts) && c.fails == FailsList(ts) && c.checked == CheckedCount(ts);
  assert c.imb == ImbList(ts) && c.balanced == BalancedCount(ts);
  LeafSpec(ts, 0, st);
  assert c.leaves == SpLeafList(ts);
  var specState := CState(BalMap(ts), AcctKeys(ts), ImbList(ts), FailsList(ts), BalancedCount(ts), CheckedCount(ts), SpLeafList(ts));
  assert c == specState;
  var sorted := Sort(c.keys, LexLt);
  var merkle := PFX + Hex(Merkle(H, c.leaves));
  assert sorted == Sort(AcctKeys(ts), LexLt);
  assert FindingsJ(|ts|, c, ps.unsup, sorted, merkle) == FindingsJ(|ts|, specState, ps.unsup, sorted, merkle);
}
lemma OutsideFacts(H: seq<int> -> seq<int>, pp: Opt<J>)
  ensures Compute(H, pp).outside == (var ts := Parse(JournalText(pp)).txns; (exists t, p :: t in ts && p in t.posts && ((p.cents.Some? && Huge(p.cents.v)) || (p.asserted.Some? && Huge(p.asserted.v)))) || (exists t, n :: t in ts && SpCounted(t) && 0 <= n <= |t.posts| && Huge(SpKnown(t.posts[..n]))) || (exists n :: 0 < n <= |Applied(ts, 0)| && HugeAt(Applied(ts, 0), n)))
{
  reveal Compute();
  var ts := Parse(JournalText(pp)).txns;
  assert Compute(H, pp).outside == OutsideFrom(ts, 0, map[]);
  OutsideSpec(ts);
}
method TwinCompute(H: seq<int> -> seq<int>, pp: Opt<J>) returns (o: Out)
  ensures o.parsed == |Parse(JournalText(pp)).txns|
  ensures var ts := Parse(JournalText(pp)).txns; o.balanced == BalancedCount(ts)
  ensures var ts := Parse(JournalText(pp)).txns; o.imb == ImbList(ts)
  ensures var ts := Parse(JournalText(pp)).txns; o.checked == CheckedCount(ts)
  ensures var ts := Parse(JournalText(pp)).txns; o.fails == FailsList(ts)
  ensures o.unsup == Parse(JournalText(pp)).unsup
  ensures var ts := Parse(JournalText(pp)).txns; o.accounts == BalPairs(ts)
  ensures var ts := Parse(JournalText(pp)).txns; o.merkle == PFX + Hex(Merkle(H, SpLeafList(ts)))
  ensures var ts := Parse(JournalText(pp)).txns; o.status == (if |ImbList(ts)| == 0 && |FailsList(ts)| == 0 then U("success") else U("error"))
  ensures o.inputHash == PFX + Hex(H(Utf8(JournalText(pp))))
  ensures var ts := Parse(JournalText(pp)).txns; var sorted := Sort(AcctKeys(ts), LexLt); var merkle := PFX + Hex(Merkle(H, SpLeafList(ts))); o.outputHash == PFX + Hex(H(Utf8(FindingsJ(|ts|, CState(BalMap(ts), AcctKeys(ts), ImbList(ts), FailsList(ts), BalancedCount(ts), CheckedCount(ts), SpLeafList(ts)), Parse(JournalText(pp)).unsup, sorted, merkle))))
  ensures o.schema == U("ainumbers.evidence.v0.1")
  ensures o.eventType == U("journal_verification")
  ensures o.adapter == U("native-tool")
  ensures o.xTxns == |Parse(JournalText(pp)).txns|
  ensures var ts := Parse(JournalText(pp)).txns; o.xBalanced == BalancedCount(ts)
  ensures var ts := Parse(JournalText(pp)).txns; o.xImb == |ImbList(ts)|
  ensures var ts := Parse(JournalText(pp)).txns; o.xChecked == CheckedCount(ts)
  ensures var ts := Parse(JournalText(pp)).txns; o.xFails == |FailsList(ts)|
  ensures o.xUnsup == |Parse(JournalText(pp)).unsup|
  ensures o.parsed == o.balanced + |o.imb|
  ensures forall i :: 0 <= i < |o.imb| ==> ((o.imb[i].reason == U("imbalanced") && o.imb[i].cents != 0) || (o.imb[i].reason == U("unsupported_multiple_elided_postings") && o.imb[i].cents == 0))
  ensures forall f :: f in o.fails ==> f.actual != BNum(f.expected)
  ensures o.outside == (var ts := Parse(JournalText(pp)).txns; (exists t, p :: t in ts && p in t.posts && ((p.cents.Some? && Huge(p.cents.v)) || (p.asserted.Some? && Huge(p.asserted.v)))) || (exists t, n :: t in ts && SpCounted(t) && 0 <= n <= |t.posts| && Huge(SpKnown(t.posts[..n]))) || (exists n :: 0 < n <= |Applied(ts, 0)| && HugeAt(Applied(ts, 0), n)))
{
  o := Compute(H, pp);
  ResultFacts(H, pp);
  HashFacts(H, pp);
  OutsideFacts(H, pp);
}
method TwinComputeFull(H: seq<int> -> seq<int>, pp: Opt<J>) returns (o: Out)
{
  o := TwinCompute(H, pp);
}
method AssertSpec(H: seq<int> -> seq<int>, pp: Opt<J>)
{
  var o := TwinCompute(H, pp);
  var ts := Parse(JournalText(pp)).txns;
  assert o.parsed == |ts|;
  assert o.balanced == BalancedCount(ts);
  assert o.imb == ImbList(ts);
  assert o.checked == CheckedCount(ts);
  assert o.fails == FailsList(ts);
  assert o.unsup == Parse(JournalText(pp)).unsup;
  assert o.accounts == BalPairs(ts);
  assert o.merkle == PFX + Hex(Merkle(H, SpLeafList(ts)));
  assert o.status == (if |ImbList(ts)| == 0 && |FailsList(ts)| == 0 then U("success") else U("error"));
  assert o.inputHash == PFX + Hex(H(Utf8(JournalText(pp))));
  assert o.outputHash == PFX + Hex(H(Utf8(FindingsJ(|ts|, CState(BalMap(ts), AcctKeys(ts), ImbList(ts), FailsList(ts), BalancedCount(ts), CheckedCount(ts), SpLeafList(ts)), Parse(JournalText(pp)).unsup, Sort(AcctKeys(ts), LexLt), PFX + Hex(Merkle(H, SpLeafList(ts)))))));
  assert o.schema == U("ainumbers.evidence.v0.1");
  assert o.eventType == U("journal_verification");
  assert o.adapter == U("native-tool");
  assert o.xTxns == |ts|;
  assert o.xBalanced == BalancedCount(ts);
  assert o.xImb == |ImbList(ts)|;
  assert o.xChecked == CheckedCount(ts);
  assert o.xFails == |FailsList(ts)|;
  assert o.xUnsup == |Parse(JournalText(pp)).unsup|;
  assert o.parsed == o.balanced + |o.imb|;
  assert forall i :: 0 <= i < |o.imb| ==> ((o.imb[i].reason == U("imbalanced") && o.imb[i].cents != 0) || (o.imb[i].reason == U("unsupported_multiple_elided_postings") && o.imb[i].cents == 0));
  assert forall f :: f in o.fails ==> f.actual != BNum(f.expected);
  assert o.outside == ((exists t, p :: t in ts && p in t.posts && ((p.cents.Some? && Huge(p.cents.v)) || (p.asserted.Some? && Huge(p.asserted.v)))) || (exists t, n :: t in ts && SpCounted(t) && 0 <= n <= |t.posts| && Huge(SpKnown(t.posts[..n]))) || (exists n :: 0 < n <= |Applied(ts, 0)| && HugeAt(Applied(ts, 0), n)));
}

// ---------- specification helpers (separate from the model's own functions) ----------
ghost predicate SIsWs(c: int) { c in {9, 10, 11, 12, 13, 32, 160, 5760, 8232, 8233, 8239, 8287, 12288, 65279} || 8192 <= c <= 8202 }
ghost predicate SBlank(s: seq<int>) { forall i :: 0 <= i < |s| ==> SIsWs(s[i]) }
// a before b in UTF-16 code-unit order: a shared prefix, then a ends or has the smaller unit
ghost predicate SLt(a: seq<int>, b: seq<int>) { exists k :: 0 <= k < |b| && k <= |a| && a[..k] == b[..k] && (k == |a| || a[k] < b[k]) }
ghost function SDig(d: int): int { if d < 10 then 48 + d else 97 + (d - 10) }
ghost function SHex(bs: seq<int>): seq<int> { seq(2 * |bs|, i requires 0 <= i < 2 * |bs| => SDig(if i % 2 == 0 then (bs[i / 2] % 256) / 16 else bs[i / 2] % 16)) }

// ---------- proofs ----------
ghost predicate PostsOK(ps: seq<Post>) { forall p :: p in ps ==> p.line >= 1 }
ghost predicate PInv(st: PState, i: nat) {
  (forall a, b :: 0 <= a < b < |st.unsup| ==> st.unsup[a].line < st.unsup[b].line)
  && (forall d :: d in st.unsup ==> 1 <= d.line <= i && !AllWs(d.text))
  && (forall t :: t in st.txns ==> PostsOK(t.posts)) && (st.cur.Some? ==> PostsOK(st.cur.v.posts))
}
lemma StepInv(st: PState, raw: seq<int>, i: nat) requires PInv(st, i) ensures PInv(Step(st, raw, i + 1), i + 1) { }
lemma ParseLinesInv(ls: seq<seq<int>>, i: nat, st: PState) requires i <= |ls| && PInv(st, i) ensures PInv(ParseLines(ls, i, st), |ls|) decreases |ls| - i {
  if i < |ls| { StepInv(st, ls[i], i); ParseLinesInv(ls, i + 1, Step(st, ls[i], i + 1)); }
}
ghost predicate ImbOK(x: Imb) { (x.reason == R_IMB && x.cents != 0) || (x.reason == R_MULTI && x.cents == 0) }
ghost predicate FailsOK(fs: seq<Fail>) { forall f :: f in fs ==> f.actual != BNum(f.expected) && f.line >= 1 }
ghost predicate KeysOK(keys: seq<seq<int>>, bal: map<seq<int>, BV>) {
  (forall a, b :: 0 <= a < b < |keys| ==> keys[a] != keys[b]) && (forall k :: k in keys <==> k in bal) && U("__proto__") !in bal
}
ghost predicate CInv(st: CState, i: nat) {
  st.balanced + |st.imb| == i && |st.leaves| == i
  && (forall a, b :: 0 <= a < b < |st.imb| ==> st.imb[a].index < st.imb[b].index)
  && (forall a :: 0 <= a < |st.imb| ==> 0 <= st.imb[a].index < i && ImbOK(st.imb[a]))
  && FailsOK(st.fails) && |st.fails| <= st.checked && KeysOK(st.keys, st.bal)
}
lemma ApplyInv(st: CState, ps: seq<Post>)
  requires FailsOK(st.fails) && |st.fails| <= st.checked && KeysOK(st.keys, st.bal) && PostsOK(ps)
  ensures var r := ApplyPosts(st, ps); FailsOK(r.fails) && |r.fails| <= r.checked && KeysOK(r.keys, r.bal) && r.imb == st.imb && r.balanced == st.balanced && r.leaves == st.leaves
  decreases |ps|
{
  if |ps| > 0 {
    var p := ps[0];
    var c := if p.cents.Some? then p.cents.v else 0;
    var next := AddBV(Prev(st.bal, p.account), c);
    var stored := p.account != U("__proto__");
    var bal := if stored then st.bal[p.account := next] else st.bal;
    var keys := if stored && p.account !in st.bal then st.keys + [p.account] else st.keys;
    var checked := if p.asserted.Some? then st.checked + 1 else st.checked;
    var fails := if p.asserted.Some? && next != BNum(p.asserted.v) then st.fails + [Fail(p.account, p.line, p.asserted.v, next)] else st.fails;
    assert p in ps;
    assert KeysOK(keys, bal) by {
      if stored && p.account !in st.bal { forall a, b | 0 <= a < b < |keys| ensures keys[a] != keys[b] { if b == |keys| - 1 { assert keys[a] in st.keys; } } }
    }
    assert PostsOK(ps[1..]) by { forall q | q in ps[1..] ensures q.line >= 1 { assert q in ps; } }
    ApplyInv(CState(bal, keys, st.imb, fails, st.balanced, checked, st.leaves), ps[1..]);
  }
}
lemma FillOK(ps: seq<Post>, f: int) requires PostsOK(ps) ensures PostsOK(Fill(ps, f)) decreases |ps| {
  if |ps| > 0 { assert ps[0] in ps; assert PostsOK(ps[1..]) by { forall q | q in ps[1..] ensures q.line >= 1 { assert q in ps; } } FillOK(ps[1..], f); }
}
lemma DoTxnInv(st: CState, i: nat, t: Txn) requires CInv(st, i) && PostsOK(t.posts) ensures CInv(DoTxn(st, i, t), i + 1) {
  if Elided(t.posts) <= 1 {
    var sum := Known(t.posts);
    var rs := if Elided(t.posts) == 1 then Fill(t.posts, -sum) else t.posts;
    var imbc := if Elided(t.posts) == 1 then 0 else sum;
    var s1 := if imbc != 0 then CState(st.bal, st.keys, st.imb + [Imb(i, t.date, t.desc, R_IMB, imbc)], st.fails, st.balanced, st.checked, st.leaves)
              else CState(st.bal, st.keys, st.imb, st.fails, st.balanced + 1, st.checked, st.leaves);
    FillOK(t.posts, -sum);
    ApplyInv(s1, rs);
  }
}
lemma DoTxnsInv(st: CState, ts: seq<Txn>, i: nat) requires i <= |ts| && CInv(st, i) && forall t :: t in ts ==> PostsOK(t.posts) ensures CInv(DoTxns(st, ts, i), |ts|) decreases |ts| - i {
  if i < |ts| { assert ts[i] in ts; DoTxnInv(st, i, ts[i]); DoTxnsInv(DoTxn(st, i, ts[i]), ts, i + 1); }
}

// sorting
ghost predicate StrictSorted(s: seq<seq<int>>) { forall i, j :: 0 <= i < j < |s| ==> LexLt(s[i], s[j]) }
lemma LexIrrefl(a: seq<int>) ensures !LexLt(a, a) decreases |a| { if |a| > 0 { LexIrrefl(a[1..]); } }
lemma LexTotal(a: seq<int>, b: seq<int>) requires a != b ensures LexLt(a, b) || LexLt(b, a) decreases |a| {
  if |a| > 0 && |b| > 0 && a[0] == b[0] { assert a[1..] != b[1..] by { if a[1..] == b[1..] { assert a == [a[0]] + a[1..]; assert b == [b[0]] + b[1..]; } } LexTotal(a[1..], b[1..]); }
}
lemma LexTrans(a: seq<int>, b: seq<int>, c: seq<int>) requires LexLt(a, b) && LexLt(b, c) ensures LexLt(a, c) decreases |a| {
  if |a| > 0 && |b| > 0 && |c| > 0 && a[0] == b[0] && b[0] == c[0] { LexTrans(a[1..], b[1..], c[1..]); }
}
lemma InsertSorted(x: seq<int>, s: seq<seq<int>>) requires StrictSorted(s) && x !in s
  ensures StrictSorted(Insert(x, s, LexLt)) && multiset(Insert(x, s, LexLt)) == multiset(s) + multiset{x} decreases |s|
{
  if |s| > 0 {
    if LexLt(x, s[0]) {
      forall j | 0 < j < |s| ensures LexLt(x, s[j]) { LexTrans(x, s[0], s[j]); }
    } else {
      assert x != s[0]; LexTotal(x, s[0]);
      assert StrictSorted(s[1..]);
      InsertSorted(x, s[1..]);
      var r := Insert(x, s[1..], LexLt);
      forall k | 0 <= k < |r| ensures LexLt(s[0], r[k]) {
        assert r[k] in multiset(r);
        if r[k] != x { assert r[k] in multiset(s[1..]); assert r[k] in s[1..]; }
      }
      assert s == [s[0]] + s[1..];
    }
  }
}
lemma SortSorted(s: seq<seq<int>>) requires forall a, b :: 0 <= a < b < |s| ==> s[a] != s[b]
  ensures StrictSorted(Sort(s, LexLt)) && multiset(Sort(s, LexLt)) == multiset(s) decreases |s|
{
  if |s| > 0 {
    SortSorted(s[1..]);
    assert s[0] !in s[1..];
    assert s[0] !in Sort(s[1..], LexLt) by { if s[0] in Sort(s[1..], LexLt) { assert s[0] in multiset(Sort(s[1..], LexLt)); } }
    InsertSorted(s[0], Sort(s[1..], LexLt));
    assert s == [s[0]] + s[1..];
  }
}
lemma LexToS(a: seq<int>, b: seq<int>) requires LexLt(a, b) ensures SLt(a, b) decreases |a| {
  if |a| == 0 { assert a[..0] == b[..0]; }
  else if a[0] != b[0] { assert a[..0] == b[..0]; }
  else {
    LexToS(a[1..], b[1..]);
    var k :| 0 <= k < |b[1..]| && k <= |a[1..]| && a[1..][..k] == b[1..][..k] && (k == |a[1..]| || a[1..][k] < b[1..][k]);
    assert a[..k + 1] == [a[0]] + a[1..][..k];
    assert b[..k + 1] == [b[0]] + b[1..][..k];
  }
}
lemma PairsKeys(ks: seq<seq<int>>, bal: map<seq<int>, BV>) ensures |Pairs(ks, bal)| == |ks| && forall i :: 0 <= i < |ks| ==> Pairs(ks, bal)[i].0 == ks[i] decreases |ks| {
  if |ks| > 0 { PairsKeys(ks[1..], bal); }
}
lemma HexIsS(bs: seq<int>) ensures Hex(bs) == SHex(bs) decreases |bs| {
  if |bs| > 0 {
    HexIsS(bs[1..]);
    assert Hex2(bs[0]) == [SDig((bs[0] % 256) / 16), SDig(bs[0] % 16)];
    forall i | 0 <= i < 2 * |bs| ensures Hex(bs)[i] == SHex(bs)[i] {
      if i >= 2 { assert Hex(bs)[i] == SHex(bs[1..])[i - 2]; assert (i - 2) / 2 == i / 2 - 1; assert (i - 2) % 2 == i % 2; }
    }
  }
}
lemma WsSame(s: seq<int>) ensures AllWs(s) == SBlank(s) { }
lemma EmptyText() ensures Parse([]) == PState([], [], None) {
  assert Split([]) == [[]];
  assert Step(PState([], [], None), [], 1) == PState([], [], None);
}

// ---------- proofs that the separate helpers equal the model fields ----------
lemma SpElidedEq(ps: seq<Post>) ensures SpElided(ps) == Elided(ps) decreases |ps| {
  if |ps| > 0 { SpElidedEq(ps[1..]); }
}
lemma SpKnownEq(ps: seq<Post>) ensures SpKnown(ps) == Known(ps) decreases |ps| {
  if |ps| > 0 { SpKnownEq(ps[1..]); }
}
lemma SpFillEq(ps: seq<Post>, f: int) ensures SpFill(ps, f) == Fill(ps, f) decreases |ps| {
  if |ps| > 0 { SpFillEq(ps[1..], f); }
}
lemma SpPostsEq(st: CState, ps: seq<Post>)
  ensures var r := SpPosts(st.bal, st.keys, st.fails, st.checked, ps); var a := ApplyPosts(st, ps); a.bal == r.0 && a.keys == r.1 && a.fails == r.2 && a.checked == r.3 && a.imb == st.imb && a.balanced == st.balanced && a.leaves == st.leaves
  decreases |ps|
{
  if |ps| > 0 {
    var p := ps[0];
    var c := if p.cents.Some? then p.cents.v else 0;
    var next := AddBV(Prev(st.bal, p.account), c);
    var stored := p.account != U("__proto__");
    var bal := if stored then st.bal[p.account := next] else st.bal;
    var keys := if stored && p.account !in st.bal then st.keys + [p.account] else st.keys;
    var checked := if p.asserted.Some? then st.checked + 1 else st.checked;
    var fails := if p.asserted.Some? && next != BNum(p.asserted.v) then st.fails + [Fail(p.account, p.line, p.asserted.v, next)] else st.fails;
    SpPostsEq(CState(bal, keys, st.imb, fails, st.balanced, checked, st.leaves), ps[1..]);
    assert SpPosts(st.bal, st.keys, st.fails, st.checked, ps) == SpPosts(bal, keys, fails, checked, ps[1..]);
  }
}
lemma DoTxnSpec(st: CState, i: nat, t: Txn)
  ensures var r := DoTxn(st, i, t); var m := if SpElided(t.posts) > 1 then (st.bal, st.keys, st.fails, st.checked) else SpPosts(st.bal, st.keys, st.fails, st.checked, SpResolved(t)); r.bal == m.0 && r.keys == m.1 && r.fails == m.2 && r.checked == m.3 && r.imb == (if SpBalancedTxn(t) then st.imb else st.imb + [SpImbOne(i, t)]) && r.balanced == (if SpBalancedTxn(t) then st.balanced + 1 else st.balanced)
{
  SpElidedEq(t.posts); SpKnownEq(t.posts);
  if Elided(t.posts) > 1 {
    assert SpElided(t.posts) > 1;
    assert !SpBalancedTxn(t);
    assert SpImbOne(i, t) == Imb(i, t.date, t.desc, R_MULTI, 0);
  } else if Elided(t.posts) == 1 {
    var sum := Known(t.posts);
    SpFillEq(t.posts, -sum);
    var s1 := CState(st.bal, st.keys, st.imb, st.fails, st.balanced + 1, st.checked, st.leaves);
    SpPostsEq(s1, Fill(t.posts, -sum));
    assert DoTxn(st, i, t) == (var s2 := ApplyPosts(s1, Fill(t.posts, -sum)); CState(s2.bal, s2.keys, s2.imb, s2.fails, s2.balanced, s2.checked, s2.leaves + [Utf8(LeafJ(i, t, Fill(t.posts, -sum)))]));
    assert SpResolved(t) == Fill(t.posts, -sum);
    assert SpBalancedTxn(t);
    assert SpImbOne(i, t) == Imb(i, t.date, t.desc, R_IMB, 0);
    assert SpPosts(st.bal, st.keys, st.fails, st.checked, SpResolved(t)) == SpPosts(s1.bal, s1.keys, s1.fails, s1.checked, Fill(t.posts, -sum));
  } else {
    var sum := Known(t.posts);
    assert Elided(t.posts) == 0;
    assert SpResolved(t) == t.posts;
    if sum != 0 {
      var s1 := CState(st.bal, st.keys, st.imb + [Imb(i, t.date, t.desc, R_IMB, sum)], st.fails, st.balanced, st.checked, st.leaves);
      SpPostsEq(s1, t.posts);
      assert !SpBalancedTxn(t);
      assert SpImbOne(i, t) == Imb(i, t.date, t.desc, R_IMB, sum);
      assert DoTxn(st, i, t) == (var s2 := ApplyPosts(s1, t.posts); CState(s2.bal, s2.keys, s2.imb, s2.fails, s2.balanced, s2.checked, s2.leaves + [Utf8(LeafJ(i, t, t.posts))]));
      assert SpPosts(st.bal, st.keys, st.fails, st.checked, SpResolved(t)) == SpPosts(s1.bal, s1.keys, s1.fails, s1.checked, t.posts);
    } else {
      var s1 := CState(st.bal, st.keys, st.imb, st.fails, st.balanced + 1, st.checked, st.leaves);
      SpPostsEq(s1, t.posts);
      assert SpBalancedTxn(t);
      assert SpImbOne(i, t) == Imb(i, t.date, t.desc, R_IMB, 0);
      assert DoTxn(st, i, t) == (var s2 := ApplyPosts(s1, t.posts); CState(s2.bal, s2.keys, s2.imb, s2.fails, s2.balanced, s2.checked, s2.leaves + [Utf8(LeafJ(i, t, t.posts))]));
      assert SpPosts(st.bal, st.keys, st.fails, st.checked, SpResolved(t)) == SpPosts(s1.bal, s1.keys, s1.fails, s1.checked, t.posts);
    }
  }
}
lemma DoTxnsSpecRec(ts: seq<Txn>, i: nat, st: CState)
  requires i <= |ts|
  ensures var r := DoTxns(st, ts, i); var m := SpMachine(ts, i, st.bal, st.keys, st.fails, st.checked); r.bal == m.0 && r.keys == m.1 && r.fails == m.2 && r.checked == m.3
  decreases |ts| - i
{
  if i < |ts| {
    var st1 := DoTxn(st, i, ts[i]);
    DoTxnSpec(st, i, ts[i]);
    DoTxnsSpecRec(ts, i + 1, st1);
    if SpElided(ts[i].posts) > 1 {
      assert SpMachine(ts, i, st.bal, st.keys, st.fails, st.checked) == SpMachine(ts, i + 1, st1.bal, st1.keys, st1.fails, st1.checked);
    } else {
      var r := SpPosts(st.bal, st.keys, st.fails, st.checked, SpResolved(ts[i]));
      assert st1.bal == r.0 && st1.keys == r.1 && st1.fails == r.2 && st1.checked == r.3;
      assert SpMachine(ts, i, st.bal, st.keys, st.fails, st.checked) == SpMachine(ts, i + 1, st1.bal, st1.keys, st1.fails, st1.checked);
    }
  }
}
lemma DoTxnsBalSpec(ts: seq<Txn>, i: nat, st: CState)
  requires i <= |ts|
  ensures DoTxns(st, ts, i).balanced == SpBal(ts, i, st.balanced)
  decreases |ts| - i
{
  if i < |ts| {
    var st1 := DoTxn(st, i, ts[i]);
    DoTxnSpec(st, i, ts[i]);
    DoTxnsBalSpec(ts, i + 1, st1);
    if SpBalancedTxn(ts[i]) {
      assert st1.balanced == st.balanced + 1;
      assert SpBal(ts, i, st.balanced) == SpBal(ts, i + 1, st.balanced + 1);
    } else {
      assert st1.balanced == st.balanced;
      assert SpBal(ts, i, st.balanced) == SpBal(ts, i + 1, st.balanced);
    }
  }
}
lemma DoTxnsImbSpec(ts: seq<Txn>, i: nat, st: CState)
  requires i <= |ts|
  ensures DoTxns(st, ts, i).imb == SpImb(ts, i, st.imb)
  decreases |ts| - i
{
  if i < |ts| {
    var st1 := DoTxn(st, i, ts[i]);
    DoTxnSpec(st, i, ts[i]);
    DoTxnsImbSpec(ts, i + 1, st1);
    if SpBalancedTxn(ts[i]) {
      assert st1.imb == st.imb;
      assert SpImb(ts, i, st.imb) == SpImb(ts, i + 1, st.imb);
    } else {
      assert st1.imb == st.imb + [SpImbOne(i, ts[i])];
      assert SpImb(ts, i, st.imb) == SpImb(ts, i + 1, st.imb + [SpImbOne(i, ts[i])]);
    }
  }
}
lemma SpImbOK(ts: seq<Txn>, i: nat, acc: seq<Imb>)
  requires i <= |ts|
  requires forall x :: x in acc ==> ((x.reason == R_IMB && x.cents != 0) || (x.reason == R_MULTI && x.cents == 0))
  ensures forall x :: x in SpImb(ts, i, acc) ==> ((x.reason == R_IMB && x.cents != 0) || (x.reason == R_MULTI && x.cents == 0))
  decreases |ts| - i
{
  if i < |ts| {
    if SpBalancedTxn(ts[i]) {
      SpImbOK(ts, i + 1, acc);
    } else {
      var e := SpImbOne(i, ts[i]);
      if SpElided(ts[i].posts) > 1 {
        assert e.reason == R_MULTI && e.cents == 0;
      } else {
        assert SpElided(ts[i].posts) == 0 && SpKnown(ts[i].posts) != 0;
        assert e.reason == R_IMB && e.cents != 0;
      }
      SpImbOK(ts, i + 1, acc + [e]);
    }
  }
}
lemma SpBalImbCount(ts: seq<Txn>, i: nat, b: nat, acc: seq<Imb>)
  requires i <= |ts|
  ensures SpBal(ts, i, b) + |SpImb(ts, i, acc)| + i == b + |acc| + |ts|
  decreases |ts| - i
{
  if i < |ts| {
    if SpBalancedTxn(ts[i]) {
      assert SpImb(ts, i, acc) == SpImb(ts, i + 1, acc);
      SpBalImbCount(ts, i + 1, b + 1, acc);
    } else {
      var acc2 := acc + [SpImbOne(i, ts[i])];
      assert SpImb(ts, i, acc) == SpImb(ts, i + 1, acc2);
      assert |acc2| == |acc| + 1;
      SpBalImbCount(ts, i + 1, b, acc2);
    }
  }
}
lemma SpPostsFailsOK(bal: map<seq<int>, BV>, keys: seq<seq<int>>, fs: seq<Fail>, ck: nat, ps: seq<Post>)
  requires forall f :: f in fs ==> f.actual != BNum(f.expected)
  ensures forall f :: f in SpPosts(bal, keys, fs, ck, ps).2 ==> f.actual != BNum(f.expected)
  decreases |ps|
{
  if |ps| > 0 {
    var p := ps[0];
    var c := if p.cents.Some? then p.cents.v else 0;
    var next := AddBV(Prev(bal, p.account), c);
    var stored := p.account != U("__proto__");
    var bal2 := if stored then bal[p.account := next] else bal;
    var keys2 := if stored && p.account !in bal then keys + [p.account] else keys;
    var ck2 := if p.asserted.Some? then ck + 1 else ck;
    var fs2 := if p.asserted.Some? && next != BNum(p.asserted.v) then fs + [Fail(p.account, p.line, p.asserted.v, next)] else fs;
    assert forall f :: f in fs2 ==> f.actual != BNum(f.expected);
    SpPostsFailsOK(bal2, keys2, fs2, ck2, ps[1..]);
    assert SpPosts(bal, keys, fs, ck, ps) == SpPosts(bal2, keys2, fs2, ck2, ps[1..]);
  }
}
lemma SpMachineFailsOK(ts: seq<Txn>, i: nat, bal: map<seq<int>, BV>, keys: seq<seq<int>>, fs: seq<Fail>, ck: nat)
  requires i <= |ts|
  requires forall f :: f in fs ==> f.actual != BNum(f.expected)
  ensures forall f :: f in SpMachine(ts, i, bal, keys, fs, ck).2 ==> f.actual != BNum(f.expected)
  decreases |ts| - i
{
  if i < |ts| {
    if SpElided(ts[i].posts) > 1 {
      SpMachineFailsOK(ts, i + 1, bal, keys, fs, ck);
    } else {
      var r := SpPosts(bal, keys, fs, ck, SpResolved(ts[i]));
      SpPostsFailsOK(bal, keys, fs, ck, SpResolved(ts[i]));
      SpMachineFailsOK(ts, i + 1, r.0, r.1, r.2, r.3);
      assert SpMachine(ts, i, bal, keys, fs, ck) == SpMachine(ts, i + 1, r.0, r.1, r.2, r.3);
    }
  }
}

lemma FactsA(H: seq<int> -> seq<int>, pp: Opt<J>)
  ensures var o := Compute(H, pp); o.parsed == o.balanced + |o.imb| && (forall i, j :: 0 <= i < j < |o.imb| ==> o.imb[i].index < o.imb[j].index)
  ensures var o := Compute(H, pp); forall i :: 0 <= i < |o.imb| ==> 0 <= o.imb[i].index < o.parsed && ((o.imb[i].reason == U("imbalanced") && o.imb[i].cents != 0) || (o.imb[i].reason == U("unsupported_multiple_elided_postings") && o.imb[i].cents == 0))
  ensures var o := Compute(H, pp); (forall f :: f in o.fails ==> f.actual != BNum(f.expected) && f.line >= 1) && |o.fails| <= o.checked
  ensures var o := Compute(H, pp); o.status == (if |o.imb| == 0 && |o.fails| == 0 then U("success") else U("error"))
  ensures var o := Compute(H, pp); o.xTxns == o.parsed && o.xBalanced == o.balanced && o.xImb == |o.imb| && o.xChecked == o.checked && o.xFails == |o.fails| && o.xUnsup == |o.unsup|
{
  reveal Compute();
  var text := JournalText(pp);
  var ps := Parse(text);
  var c := DoTxns(CState(map[], [], [], [], 0, 0, []), ps.txns, 0);
  var o := Compute(H, pp);
  assert o.unsup == ps.unsup && o.parsed == |ps.txns| && o.imb == c.imb && o.fails == c.fails && o.balanced == c.balanced && o.checked == c.checked;
  ParseLinesInv(Split(text), 0, PState([], [], None));
  DoTxnsInv(CState(map[], [], [], [], 0, 0, []), ps.txns, 0);
}
lemma FactsB(H: seq<int> -> seq<int>, pp: Opt<J>)
  ensures var o := Compute(H, pp); (forall i, j :: 0 <= i < j < |o.accounts| ==> SLt(o.accounts[i].0, o.accounts[j].0)) && (forall i :: 0 <= i < |o.accounts| ==> o.accounts[i].0 != U("__proto__"))
{
  reveal Compute();
  var text := JournalText(pp);
  var ps := Parse(text);
  var c := DoTxns(CState(map[], [], [], [], 0, 0, []), ps.txns, 0);
  var o := Compute(H, pp);
  assert o.unsup == ps.unsup && o.parsed == |ps.txns| && o.imb == c.imb && o.fails == c.fails && o.balanced == c.balanced && o.checked == c.checked;
  ParseLinesInv(Split(text), 0, PState([], [], None));
  DoTxnsInv(CState(map[], [], [], [], 0, 0, []), ps.txns, 0);
  var sorted := Sort(c.keys, LexLt);
  SortSorted(c.keys);
  PairsKeys(sorted, c.bal);
  assert o.accounts == Pairs(sorted, c.bal);
  forall i, j | 0 <= i < j < |o.accounts| ensures SLt(o.accounts[i].0, o.accounts[j].0) { LexToS(sorted[i], sorted[j]); }
  forall i | 0 <= i < |o.accounts| ensures o.accounts[i].0 != U("__proto__") { assert sorted[i] in multiset(c.keys); assert sorted[i] in c.keys; }
}
lemma UnsupFacts(text: seq<int>)
  ensures var u := Parse(text).unsup; forall i :: 0 <= i < |u| ==> 1 <= u[i].line && (i > 0 ==> u[i - 1].line < u[i].line)
  ensures var u := Parse(text).unsup; forall k :: 0 <= k < |u| ==> !SBlank(u[k].text)
{
  ParseLinesInv(Split(text), 0, PState([], [], None));
  var u := Parse(text).unsup;
  forall i | 0 <= i < |u| ensures 1 <= u[i].line && (i > 0 ==> u[i - 1].line < u[i].line) { assert u[i] in u; }
  forall k | 0 <= k < |u| ensures !SBlank(u[k].text) { assert u[k] in u; WsSame(u[k].text); }
}
lemma UnsupIs(H: seq<int> -> seq<int>, pp: Opt<J>) ensures Compute(H, pp).unsup == Parse(JournalText(pp)).unsup { reveal Compute(); }
lemma FactsD(H: seq<int> -> seq<int>, pp: Opt<J>)
  ensures var o := Compute(H, pp); o.inputHash == U("sha256:") + SHex(H(Utf8(JournalText(pp)))) && (o.parsed == 0 ==> o.merkle == U("sha256:") + SHex(H([])))
{
  reveal Compute();
  var text := JournalText(pp);
  var ps := Parse(text);
  var c := DoTxns(CState(map[], [], [], [], 0, 0, []), ps.txns, 0);
  var o := Compute(H, pp);
  assert o.unsup == ps.unsup && o.parsed == |ps.txns| && o.imb == c.imb && o.fails == c.fails && o.balanced == c.balanced && o.checked == c.checked;
  ParseLinesInv(Split(text), 0, PState([], [], None));
  DoTxnsInv(CState(map[], [], [], [], 0, 0, []), ps.txns, 0);
  HexIsS(H(Utf8(text)));
  HexIsS(Merkle(H, c.leaves));
  reveal Merkle();
}
lemma FactsE(H: seq<int> -> seq<int>, pp: Opt<J>)
  ensures var o := Compute(H, pp); JournalText(pp) == [] ==> o.parsed == 0 && o.unsup == [] && o.accounts == [] && o.checked == 0
  ensures var o := Compute(H, pp); o.schema == U("ainumbers.evidence.v0.1") && o.eventType == U("journal_verification") && o.adapter == U("native-tool")
{
  reveal Compute();
  var text := JournalText(pp);
  var ps := Parse(text);
  var c := DoTxns(CState(map[], [], [], [], 0, 0, []), ps.txns, 0);
  var o := Compute(H, pp);
  assert o.unsup == ps.unsup && o.parsed == |ps.txns| && o.imb == c.imb && o.fails == c.fails && o.balanced == c.balanced && o.checked == c.checked;
  if text == [] { EmptyText(); }
}
lemma Facts(H: seq<int> -> seq<int>, pp: Opt<J>)
  ensures var o := Compute(H, pp); o.parsed == o.balanced + |o.imb| && (forall i, j :: 0 <= i < j < |o.imb| ==> o.imb[i].index < o.imb[j].index)
  ensures var o := Compute(H, pp); forall i :: 0 <= i < |o.imb| ==> 0 <= o.imb[i].index < o.parsed && ((o.imb[i].reason == U("imbalanced") && o.imb[i].cents != 0) || (o.imb[i].reason == U("unsupported_multiple_elided_postings") && o.imb[i].cents == 0))
  ensures var o := Compute(H, pp); (forall f :: f in o.fails ==> f.actual != BNum(f.expected) && f.line >= 1) && |o.fails| <= o.checked
  ensures var o := Compute(H, pp); o.status == (if |o.imb| == 0 && |o.fails| == 0 then U("success") else U("error"))
  ensures var o := Compute(H, pp); o.xTxns == o.parsed && o.xBalanced == o.balanced && o.xImb == |o.imb| && o.xChecked == o.checked && o.xFails == |o.fails| && o.xUnsup == |o.unsup|
  ensures var o := Compute(H, pp); (forall i, j :: 0 <= i < j < |o.accounts| ==> SLt(o.accounts[i].0, o.accounts[j].0)) && (forall i :: 0 <= i < |o.accounts| ==> o.accounts[i].0 != U("__proto__"))
  ensures var o := Compute(H, pp); o.inputHash == U("sha256:") + SHex(H(Utf8(JournalText(pp)))) && (o.parsed == 0 ==> o.merkle == U("sha256:") + SHex(H([])))
  ensures var o := Compute(H, pp); JournalText(pp) == [] ==> o.parsed == 0 && o.unsup == [] && o.accounts == [] && o.checked == 0
  ensures var o := Compute(H, pp); o.schema == U("ainumbers.evidence.v0.1") && o.eventType == U("journal_verification") && o.adapter == U("native-tool")
{
  FactsA(H, pp); FactsB(H, pp); FactsD(H, pp); FactsE(H, pp);
}

// ---------- the leaf list and the too-large flag ----------
lemma LeafStep(st: CState, i: nat, t: Txn)
  ensures DoTxn(st, i, t).leaves == st.leaves + [Utf8(LeafJ(i, t, SpResolved(t)))]
{
  SpElidedEq(t.posts); SpKnownEq(t.posts); SpFillEq(t.posts, -Known(t.posts));
  if Elided(t.posts) <= 1 {
    var sum := Known(t.posts);
    var rs := if Elided(t.posts) == 1 then Fill(t.posts, -sum) else t.posts;
    var imbc := if Elided(t.posts) == 1 then 0 else sum;
    var s1 := if imbc != 0 then CState(st.bal, st.keys, st.imb + [Imb(i, t.date, t.desc, R_IMB, imbc)], st.fails, st.balanced, st.checked, st.leaves)
              else CState(st.bal, st.keys, st.imb, st.fails, st.balanced + 1, st.checked, st.leaves);
    SpPostsEq(s1, rs);
    assert rs == SpResolved(t);
    assert DoTxn(st, i, t).leaves == ApplyPosts(s1, rs).leaves + [Utf8(LeafJ(i, t, rs))];
  }
}
lemma LeafSpec(ts: seq<Txn>, i: nat, st: CState)
  requires i <= |ts|
  ensures DoTxns(st, ts, i).leaves == st.leaves + SpLeafList(ts)[i..]
  decreases |ts| - i
{
  if i < |ts| {
    var st1 := DoTxn(st, i, ts[i]);
    LeafStep(st, i, ts[i]);
    LeafSpec(ts, i + 1, st1);
    assert SpLeafList(ts)[i..] == [SpLeafList(ts)[i]] + SpLeafList(ts)[i + 1..];
  }
}
lemma ReadHugeSpec(ps: seq<Post>)
  ensures ReadHuge(ps) <==> exists p :: p in ps && ((p.cents.Some? && Huge(p.cents.v)) || (p.asserted.Some? && Huge(p.asserted.v)))
  decreases |ps|
{
  if |ps| > 0 {
    ReadHugeSpec(ps[1..]);
    assert ps == [ps[0]] + ps[1..];
  }
}
lemma SumHugeSpec(ps: seq<Post>, acc: int)
  ensures SumHuge(ps, acc) <==> exists n :: 0 <= n <= |ps| && Huge(acc + SpKnown(ps[..n]))
  decreases |ps|
{
  assert ps[..0] == [];
  if |ps| > 0 {
    var c := if ps[0].cents.Some? then ps[0].cents.v else 0;
    SumHugeSpec(ps[1..], acc + c);
    forall n | 0 < n <= |ps| ensures SpKnown(ps[..n]) == c + SpKnown(ps[1..][..n - 1]) {
      assert ps[..n][1..] == ps[1..][..n - 1];
    }
    if SumHuge(ps[1..], acc + c) {
      var m :| 0 <= m <= |ps[1..]| && Huge(acc + c + SpKnown(ps[1..][..m]));
      assert Huge(acc + SpKnown(ps[..m + 1]));
    }
    if exists n :: 0 <= n <= |ps| && Huge(acc + SpKnown(ps[..n])) {
      var n :| 0 <= n <= |ps| && Huge(acc + SpKnown(ps[..n]));
      if n > 0 { assert Huge(acc + c + SpKnown(ps[1..][..n - 1])); }
    }
  }
}
// the running balance after the first n postings, starting from bal, is too large
ghost predicate Over(ps: seq<Post>, bal: map<seq<int>, int>, n: int) {
  0 < n <= |ps| && !ProtoName(ps[n - 1].account) && Huge(Val(bal, ps[n - 1].account) + AcctSum(ps[..n], ps[n - 1].account))
}
lemma AcctSumCat(a: seq<Post>, b: seq<Post>, k: seq<int>)
  ensures AcctSum(a + b, k) == AcctSum(a, k) + AcctSum(b, k)
  decreases |a|
{
  if |a| == 0 { assert a + b == b; }
  else {
    assert (a + b)[1..] == a[1..] + b;
    AcctSumCat(a[1..], b, k);
  }
}
lemma WalkSpec(ps: seq<Post>, bal: map<seq<int>, int>)
  ensures WalkHuge(ps, bal).0 <==> exists n :: Over(ps, bal, n)
  ensures forall k :: !ProtoName(k) ==> Val(WalkHuge(ps, bal).1, k) == Val(bal, k) + AcctSum(ps, k)
  decreases |ps|
{
  if |ps| > 0 {
    var p := ps[0];
    var c := if p.cents.Some? then p.cents.v else 0;
    var next := Val(bal, p.account) + c;
    var bal2 := if ProtoName(p.account) then bal else bal[p.account := next];
    WalkSpec(ps[1..], bal2);
    forall n | 0 < n <= |ps| ensures Over(ps, bal, n) <==> (if n == 1 then !ProtoName(p.account) && Huge(next) else Over(ps[1..], bal2, n - 1)) {
      var k := ps[n - 1].account;
      assert ps[..n][0] == p;
      assert ps[..n][1..] == ps[1..][..n - 1];
      assert AcctSum(ps[..n], k) == (if p.account == k then c else 0) + AcctSum(ps[1..][..n - 1], k);
      if n == 1 {
        assert ps[1..][..n - 1] == [];
        assert k == p.account;
      } else {
        assert ps[1..][n - 2] == ps[n - 1];
        if !ProtoName(k) {
          assert Val(bal2, k) == Val(bal, k) + (if p.account == k then c else 0);
        }
      }
    }
    if WalkHuge(ps, bal).0 {
      if !ProtoName(p.account) && Huge(next) { assert Over(ps, bal, 1); }
      else { var m :| Over(ps[1..], bal2, m); assert Over(ps, bal, m + 1); }
    }
    if exists n :: Over(ps, bal, n) {
      var n :| Over(ps, bal, n);
      if n > 1 { assert Over(ps[1..], bal2, n - 1); }
    }
  }
}
ghost predicate ReadBig(t: Txn) { exists p :: p in t.posts && ((p.cents.Some? && Huge(p.cents.v)) || (p.asserted.Some? && Huge(p.asserted.v))) }
ghost predicate SumBig(t: Txn) { SpCounted(t) && exists n :: 0 <= n <= |t.posts| && Huge(SpKnown(t.posts[..n])) }
ghost predicate Beyond(ts: seq<Txn>, i: nat, bal: map<seq<int>, int>) {
  (exists k :: i <= k < |ts| && (ReadBig(ts[k]) || SumBig(ts[k]))) || (exists n :: Over(Applied(ts, i), bal, n))
}
lemma OverCat(r: seq<Post>, s: seq<Post>, bal: map<seq<int>, int>, bal2: map<seq<int>, int>)
  requires forall k :: !ProtoName(k) ==> Val(bal2, k) == Val(bal, k) + AcctSum(r, k)
  ensures (exists n :: Over(r + s, bal, n)) <==> (exists n :: Over(r, bal, n)) || (exists n :: Over(s, bal2, n))
{
  forall n | 0 < n <= |r| ensures Over(r + s, bal, n) <==> Over(r, bal, n) {
    assert (r + s)[..n] == r[..n];
    assert (r + s)[n - 1] == r[n - 1];
  }
  forall m | 0 < m <= |s| ensures Over(r + s, bal, |r| + m) <==> Over(s, bal2, m) {
    var k := s[m - 1].account;
    assert (r + s)[|r| + m - 1] == s[m - 1];
    assert (r + s)[..|r| + m] == r + s[..m];
    AcctSumCat(r, s[..m], k);
  }
  if exists n :: Over(r + s, bal, n) {
    var n :| Over(r + s, bal, n);
    if n <= |r| { assert Over(r, bal, n); } else { assert Over(s, bal2, n - |r|); }
  }
  if exists n :: Over(r, bal, n) { var n :| Over(r, bal, n); assert Over(r + s, bal, n); }
  if exists n :: Over(s, bal2, n) { var m :| Over(s, bal2, m); assert Over(r + s, bal, |r| + m); }
}
lemma OutsideFromSpec(ts: seq<Txn>, i: nat, bal: map<seq<int>, int>)
  requires i <= |ts|
  ensures OutsideFrom(ts, i, bal) <==> Beyond(ts, i, bal)
  decreases |ts| - i
{
  if i < |ts| {
    var t := ts[i];
    SpElidedEq(t.posts); SpKnownEq(t.posts); SpFillEq(t.posts, -Known(t.posts));
    ReadHugeSpec(t.posts);
    assert ReadHuge(t.posts) <==> ReadBig(t);
    assert (exists k :: i <= k < |ts| && (ReadBig(ts[k]) || SumBig(ts[k]))) <==> ReadBig(t) || SumBig(t) || (exists k :: i + 1 <= k < |ts| && (ReadBig(ts[k]) || SumBig(ts[k])));
    if Elided(t.posts) > 1 {
      OutsideFromSpec(ts, i + 1, bal);
      assert Applied(ts, i) == Applied(ts, i + 1);
    } else {
      var rs := if Elided(t.posts) == 1 then Fill(t.posts, -Known(t.posts)) else t.posts;
      var w := WalkHuge(rs, bal);
      assert rs == SpResolved(t);
      assert Applied(ts, i) == rs + Applied(ts, i + 1);
      WalkSpec(rs, bal);
      OverCat(rs, Applied(ts, i + 1), bal, w.1);
      OutsideFromSpec(ts, i + 1, w.1);
      SumHugeSpec(t.posts, 0);
      assert SumHuge(t.posts, 0) <==> SumBig(t);
    }
  }
}
lemma OutsideSpec(ts: seq<Txn>)
  ensures OutsideFrom(ts, 0, map[]) <==> (exists t, p :: t in ts && p in t.posts && ((p.cents.Some? && Huge(p.cents.v)) || (p.asserted.Some? && Huge(p.asserted.v)))) || (exists t, n :: t in ts && SpCounted(t) && 0 <= n <= |t.posts| && Huge(SpKnown(t.posts[..n]))) || (exists n :: 0 < n <= |Applied(ts, 0)| && HugeAt(Applied(ts, 0), n))
{
  OutsideFromSpec(ts, 0, map[]);
  var ap := Applied(ts, 0);
  if exists t, p :: t in ts && p in t.posts && ((p.cents.Some? && Huge(p.cents.v)) || (p.asserted.Some? && Huge(p.asserted.v))) {
    var t, p :| t in ts && p in t.posts && ((p.cents.Some? && Huge(p.cents.v)) || (p.asserted.Some? && Huge(p.asserted.v)));
    var k :| 0 <= k < |ts| && ts[k] == t;
    assert ReadBig(ts[k]);
    assert Beyond(ts, 0, map[]);
  }
  if exists t, n :: t in ts && SpCounted(t) && 0 <= n <= |t.posts| && Huge(SpKnown(t.posts[..n])) {
    var t, n :| t in ts && SpCounted(t) && 0 <= n <= |t.posts| && Huge(SpKnown(t.posts[..n]));
    var k :| 0 <= k < |ts| && ts[k] == t;
    assert SumBig(ts[k]);
    assert Beyond(ts, 0, map[]);
  }
  if exists n :: 0 < n <= |ap| && HugeAt(ap, n) {
    var n :| 0 < n <= |ap| && HugeAt(ap, n);
    assert Val(map[], ap[n - 1].account) == 0;
    assert Over(ap, map[], n);
    assert Beyond(ts, 0, map[]);
  }
  if Beyond(ts, 0, map[]) {
    if exists k :: 0 <= k < |ts| && (ReadBig(ts[k]) || SumBig(ts[k])) {
      var k :| 0 <= k < |ts| && (ReadBig(ts[k]) || SumBig(ts[k]));
      var t := ts[k];
      assert t in ts;
      if ReadBig(t) {
        var p :| p in t.posts && ((p.cents.Some? && Huge(p.cents.v)) || (p.asserted.Some? && Huge(p.asserted.v)));
        assert t in ts && p in t.posts && ((p.cents.Some? && Huge(p.cents.v)) || (p.asserted.Some? && Huge(p.asserted.v)));
      } else {
        var n :| 0 <= n <= |t.posts| && Huge(SpKnown(t.posts[..n]));
        assert t in ts && SpCounted(t) && 0 <= n <= |t.posts| && Huge(SpKnown(t.posts[..n]));
      }
    } else {
      var n :| Over(ap, map[], n);
      assert Val(map[], ap[n - 1].account) == 0;
      assert 0 < n <= |ap| && HugeAt(ap, n);
      assert exists m :: 0 < m <= |Applied(ts, 0)| && HugeAt(Applied(ts, 0), m);
      assert OutsideFrom(ts, 0, map[]);
    }
  }
}

// ---------- witness lemmas ----------
// "5" is 500 cents: no decimal part reads as "00"
lemma WitnessCents()
  ensures Cents([53]) == Some(500)
{
  assert NoCommas([53]) == [53]; assert DotAt([53], 0) == 1; assert DVal([53]) == 5; assert Pad2([]) == [48, 48]; assert DVal([48, 48]) == 0;
}
// JSON text: a quote and a control unit are escaped, a lone surrogate is written as \ud800; UTF-8 joins a pair and replaces a lone trail
lemma WitnessText()
  ensures Esc([34, 1, 0xD800, 65]) == [92, 34, 92, 117, 48, 48, 48, 49, 92, 117, 100, 56, 48, 48, 65]
  ensures Utf8([0xD83D, 0xDE00, 0xDC00]) == [0xF0, 0x9F, 0x98, 0x80, 0xEF, 0xBF, 0xBD]
{
}
// three leaves split as two and one, with each leaf prefixed 0 and each inner node prefixed 1, for any hash
lemma WitnessMerkle(H: seq<int> -> seq<int>, a: seq<int>, b: seq<int>, c: seq<int>)
  ensures Merkle(H, [a, b, c]) == H([1] + H([1] + H([0] + a) + H([0] + b)) + H([0] + c))
{
  reveal Merkle();
  assert Pow2Below(1, 3) == 2;
  assert [a, b, c][..2] == [a, b]; assert [a, b, c][2..] == [c]; assert [a, b][..1] == [a]; assert [a, b][1..] == [b];
  assert Pow2Below(1, 2) == 1;
  assert Merkle(H, [a]) == H([0] + a); assert Merkle(H, [b]) == H([0] + b); assert Merkle(H, [c]) == H([0] + c);
  assert Merkle(H, [a, b]) == H([1] + Merkle(H, [a]) + Merkle(H, [b]));
}
// an account named toString starts from the text of Object.prototype.toString; __proto__ reads as [object Object]
lemma WitnessProto()
  ensures AddBV(Prev(map[], U("toString")), 5) == BStr(U("function toString() { [native code] }5"))
  ensures AddBV(Prev(map[], U("__proto__")), -5) == BStr(U("[object Object]-5"))
  ensures AddBV(Prev(map[U("A") := BNum(7)], U("A")), -5) == BNum(2)
{
  assert U("toString") in PROTO_FNS;
}
// a short journal whose one transaction holds 100 cents in a single account, so it does not balance
lemma {:fuel U, 20, Split, 10, FirstNL, 40, ParseLines, 10, Step, 10, AllWs, 20, IsWs, 20, DateMatch, 20, IsDigit, 20, Trim, 20, TrimL, 20, TrimR, 20, PostingRE, 20, Lead, 20, SearchE, 20, NoTab, 20, Tail, 20, TokEnd, 20, WsRun, 20, DCRun, 20, AmtPat, 20, AllDigits, 20, Cents, 20, NoCommas, 20, DotAt, 20, DVal, 20, Pad2, 20, NoAmt, 20, LastNonWs, 20, NoLT, 20, AddPost, 20, Close, 20, Parse, 10, ImbList, 10, SpImb, 10, SpElided, 20, SpKnown, 20, SpBalancedTxn, 20, SpImbOne, 20, BalancedCount, 10, SpBal, 10, CheckedCount, 10} WitnessImbalanced()
  ensures var ts := Parse(U("0000-00-00\n A  1\n")).txns; ImbList(ts) == [Imb(0, U("0000-00-00"), [], R_IMB, 100)] && BalancedCount(ts) == 0 && CheckedCount(ts) == 0
{
  var j := U("0000-00-00\n A  1\n");
  var line1 := U("0000-00-00");
  var line2 := U(" A  1");
  assert line1 == [48, 48, 48, 48, 45, 48, 48, 45, 48, 48];
  assert j[10] == 10;
  assert FirstNL(j, 10) == 10;
  assert FirstNL(j, 9) == 10;
  assert FirstNL(j, 8) == 10;
  assert FirstNL(j, 7) == 10;
  assert FirstNL(j, 6) == 10;
  assert FirstNL(j, 5) == 10;
  assert FirstNL(j, 4) == 10;
  assert FirstNL(j, 3) == 10;
  assert FirstNL(j, 2) == 10;
  assert FirstNL(j, 1) == 10;
  assert FirstNL(j, 0) == 10;
  assert j[..10] == line1;
  assert j[11..] == U(" A  1\n");
  assert FirstNL(U(" A  1\n"), 0) == 5;
  assert U(" A  1\n")[..5] == line2;
  assert U(" A  1\n")[6..] == [];
  assert Split(U(" A  1\n")) == [line2, []];
  assert Split(j) == [line1, line2, []];
  var st0 := PState([], [], None);
  var t0 := Txn(line1, [], []);
  var t := Txn(line1, [], [Post(U("A"), Some(100), None, 2)]);
  assert AllWs(line1) == false;
  assert DateMatch(line1);
  assert line1[..10] == line1;
  assert line1[10..] == [];
  assert Trim(line1[10..]) == [];
  assert Step(st0, line1, 1) == PState([], [], Some(t0));
  assert U("A") == [65] && U("1") == [49] && line2 == [32, 65, 32, 32, 49] && |line2| == 5;
  assert line2[0] == 32 && AllWs(line2) == false;
  assert NoCommas([49]) == [49] && DotAt([49], 0) == 1 && DotAt([], 0) == 0 && AllDigits([49]) && AllDigits([]);
  assert DVal([49]) == 1 && Pad2([]) == [48, 48] && DVal([48, 48]) == 0;
  assert Cents([49]) == Some(100);
  assert Lead(line2, 0) == 1 && Lead(line2, 2) == 4;
  assert IsWs(line2[2]) && IsWs(line2[3]) && !IsWs(line2[4]);
  assert NoTab(line2[1..5]);
  assert DCRun([49], 0) == 1 && AmtPat([49]);
  assert WsRun([], 0) == 0 && AllWs([]);
  assert TokEnd(line2, 4, true) == 5 && line2[4..5] == [49] && line2[5..] == [];
  assert !Tail(line2, 3).Some? && !Tail(line2, 4).Some? && !Tail(line2, 5).Some?;
  assert Tail(line2, 2) == Some(([49], None));
  assert SearchE(line2, 1, 3) == SearchE(line2, 1, 4);
  assert SearchE(line2, 1, 4) == SearchE(line2, 1, 5);
  assert SearchE(line2, 1, 5) == SearchE(line2, 1, 6);
  assert line2[1..2] == [65];
  assert SearchE(line2, 1, 6) == Some(PM([65], [49], None));
  assert PostingRE(line2) == Some(PM(U("A"), U("1"), None));
  var pm := PostingRE(line2);
  assert pm == Some(PM(U("A"), U("1"), None));
  assert pm.Some? && pm.v.acct == U("A") && pm.v.amt == U("1") && !pm.v.asrt.Some?;
  assert Cents(pm.v.amt) == Some(100);
  assert (if pm.v.asrt.Some? then Cents(pm.v.asrt.v) else None) == None;
  assert Post(pm.v.acct, Some(100), None, 2) == Post(U("A"), Some(100), None, 2);
  assert [] + [Post(U("A"), Some(100), None, 2)] == [Post(U("A"), Some(100), None, 2)];
  assert t0.date == line1 && t0.desc == [] && t0.posts == [];
  assert AddPost(PState([], [], Some(t0)), Post(pm.v.acct, Some(100), None, 2)) == PState([], [], Some(t));
  assert Step(PState([], [], Some(t0)), line2, 2) == PState([], [], Some(t));
  assert Step(PState([], [], Some(t)), [], 3) == PState([t], [], None);
  var s1 := [line1, line2, []];
  assert ParseLines(s1, 1, PState([], [], Some(t0))) == ParseLines(s1, 2, PState([], [], Some(t)));
  assert ParseLines(s1, 2, PState([], [], Some(t))) == ParseLines(s1, 3, PState([t], [], None));
  assert ParseLines(s1, 3, PState([t], [], None)) == PState([t], [], None);
  assert ParseLines(s1, 0, st0) == PState([t], [], None);
  assert Parse(j) == PState([t], [], None);
}
// a short journal whose balance assertion asks for 2 on an account that holds 1
lemma {:fuel U, 20, Split, 10, FirstNL, 40, ParseLines, 10, Step, 10, AllWs, 20, IsWs, 20, DateMatch, 20, IsDigit, 20, Trim, 20, TrimL, 20, TrimR, 20, PostingRE, 20, Lead, 20, SearchE, 20, NoTab, 20, Tail, 20, TokEnd, 20, WsRun, 20, DCRun, 20, AmtPat, 20, AllDigits, 20, Cents, 20, NoCommas, 20, DotAt, 20, DVal, 20, Pad2, 20, NoAmt, 20, LastNonWs, 20, NoLT, 20, AddPost, 20, Close, 20, Parse, 10, FailsList, 10, SpMachine, 10, SpPosts, 20, SpElided, 20, SpKnown, 20, SpBalancedTxn, 20, SpResolved, 20, SpFill, 20, SpImb, 10, SpImbOne, 20, ImbList, 10, SpBal, 10, BalancedCount, 10, CheckedCount, 10} WitnessAssertion()
  ensures var ts := Parse(U("0000-00-00\n A  1 = 2\n")).txns; FailsList(ts) == [Fail(U("A"), 2, 200, BNum(100))] && CheckedCount(ts) == 1 && ImbList(ts) == [Imb(0, U("0000-00-00"), [], R_IMB, 100)]
{
  var j := U("0000-00-00\n A  1 = 2\n");
  var line1 := U("0000-00-00");
  var line2 := U(" A  1 = 2");
  assert line1 == [48, 48, 48, 48, 45, 48, 48, 45, 48, 48];
  assert j[10] == 10;
  assert FirstNL(j, 10) == 10;
  assert FirstNL(j, 9) == 10;
  assert FirstNL(j, 8) == 10;
  assert FirstNL(j, 7) == 10;
  assert FirstNL(j, 6) == 10;
  assert FirstNL(j, 5) == 10;
  assert FirstNL(j, 4) == 10;
  assert FirstNL(j, 3) == 10;
  assert FirstNL(j, 2) == 10;
  assert FirstNL(j, 1) == 10;
  assert FirstNL(j, 0) == 10;
  assert j[..10] == line1;
  assert j[11..] == U(" A  1 = 2\n");
  assert FirstNL(U(" A  1 = 2\n"), 0) == 9;
  assert U(" A  1 = 2\n")[..9] == line2;
  assert U(" A  1 = 2\n")[10..] == [];
  assert Split(U(" A  1 = 2\n")) == [line2, []];
  assert Split(j) == [line1, line2, []];
  var st0 := PState([], [], None);
  var t0 := Txn(line1, [], []);
  var t := Txn(line1, [], [Post(U("A"), Some(100), Some(200), 2)]);
  assert AllWs(line1) == false;
  assert DateMatch(line1);
  assert line1[..10] == line1;
  assert line1[10..] == [];
  assert Trim(line1[10..]) == [];
  assert Step(st0, line1, 1) == PState([], [], Some(t0));
  assert U("A") == [65] && U("1") == [49] && U("2") == [50] && line2 == [32, 65, 32, 32, 49, 32, 61, 32, 50] && |line2| == 9;
  assert line2[0] == 32 && AllWs(line2) == false;
  assert NoCommas([49]) == [49] && NoCommas([50]) == [50] && DotAt([49], 0) == 1 && DotAt([50], 0) == 1 && DotAt([], 0) == 0;
  assert AllDigits([49]) && AllDigits([50]) && AllDigits([]);
  assert DVal([49]) == 1 && DVal([50]) == 2 && Pad2([]) == [48, 48] && DVal([48, 48]) == 0;
  assert Cents([49]) == Some(100) && Cents([50]) == Some(200);
  assert Lead(line2, 0) == 1 && Lead(line2, 2) == 4;
  assert IsWs(line2[2]) && IsWs(line2[3]) && !IsWs(line2[4]) && IsWs(line2[5]) && !IsWs(line2[6]) && IsWs(line2[7]) && !IsWs(line2[8]);
  assert NoTab(line2[1..9]);
  assert DCRun([49], 0) == 1 && DCRun([50], 0) == 1 && AmtPat([49]) && AmtPat([50]);
  assert TokEnd(line2, 4, true) == 5 && line2[4..5] == [49] && line2[5..] == [32, 61, 32, 50];
  var r := line2[5..];
  assert WsRun(r, 0) == 1 && r[1] == 61 && WsRun(r, 2) == 3 && TokEnd(r, 3, false) == 4 && r[3..4] == [50] && r[4..] == [];
  assert AllWs(r[4..]);
  assert !Tail(line2, 3).Some? && !Tail(line2, 4).Some? && !Tail(line2, 5).Some? && !Tail(line2, 6).Some? && !Tail(line2, 7).Some? && !Tail(line2, 9).Some?;
  assert Tail(line2, 2) == Some(([49], Some([50])));
  assert SearchE(line2, 1, 3) == SearchE(line2, 1, 4);
  assert SearchE(line2, 1, 4) == SearchE(line2, 1, 5);
  assert SearchE(line2, 1, 5) == SearchE(line2, 1, 6);
  assert SearchE(line2, 1, 6) == SearchE(line2, 1, 7);
  assert SearchE(line2, 1, 7) == SearchE(line2, 1, 8);
  assert SearchE(line2, 1, 8) == SearchE(line2, 1, 9);
  assert SearchE(line2, 1, 9) == SearchE(line2, 1, 10);
  assert line2[1..2] == [65];
  assert SearchE(line2, 1, 10) == Some(PM([65], [49], Some([50])));
  assert PostingRE(line2) == Some(PM(U("A"), U("1"), Some(U("2"))));
  var pm := PostingRE(line2);
  assert pm == Some(PM(U("A"), U("1"), Some(U("2"))));
  assert pm.Some? && pm.v.acct == U("A") && pm.v.amt == U("1") && pm.v.asrt == Some(U("2"));
  assert Cents(pm.v.amt) == Some(100) && Cents(pm.v.asrt.v) == Some(200);
  assert Post(pm.v.acct, Some(100), Some(200), 2) == Post(U("A"), Some(100), Some(200), 2);
  assert [] + [Post(U("A"), Some(100), Some(200), 2)] == [Post(U("A"), Some(100), Some(200), 2)];
  assert t0.date == line1 && t0.desc == [] && t0.posts == [];
  assert AddPost(PState([], [], Some(t0)), Post(pm.v.acct, Some(100), Some(200), 2)) == PState([], [], Some(t));
  assert Step(PState([], [], Some(t0)), line2, 2) == PState([], [], Some(t));
  assert Step(PState([], [], Some(t)), [], 3) == PState([t], [], None);
  var s1 := [line1, line2, []];
  assert ParseLines(s1, 1, PState([], [], Some(t0))) == ParseLines(s1, 2, PState([], [], Some(t)));
  assert ParseLines(s1, 2, PState([], [], Some(t))) == ParseLines(s1, 3, PState([t], [], None));
  assert ParseLines(s1, 3, PState([t], [], None)) == PState([t], [], None);
  assert ParseLines(s1, 0, st0) == PState([t], [], None);
  assert Parse(j) == PState([t], [], None);
}
