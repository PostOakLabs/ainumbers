// Dafny model of compute() for art-830-eip3009-spend-exposure-reconciler.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// JSON objects keep their key order (the driver passes each key once, as JavaScript holds it).
// Amounts are canonical decimal text, as the kernel keeps them, and are added exactly.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype Opt = None | Some(v: J)

datatype MText = NoText | AText(t: seq<int>)

datatype Refusal = Refusal(code: seq<int>, field: seq<int>, detail: seq<int>)

datatype Entry = Entry(from: seq<int>, token: seq<int>, chain: seq<int>, nonce: seq<int>, to: seq<int>, value: seq<int>, after: seq<int>, before: seq<int>,
  signed_at: int, intent: MText, status: seq<int>)

datatype Event = Event(auth: seq<int>, nonce: seq<int>, token: MText, chain: MText)

datatype Row = Row(e: Entry, cls: seq<int>, used: bool, canceled: bool, discs: seq<seq<int>>, because: MText)

datatype Disc = Disc(code: seq<int>, auth: seq<int>, nonce: seq<int>, token: MText, chain: MText, status: MText, observed: seq<int>)

datatype Counts = Counts(settled: int, canceled: int, expired: int, outstanding: int, nyv: int, not_evaluated: int)

datatype MInt = NoInt | AnInt(n: int)

datatype Exposure = Exposure(total: MText, in_total: MInt, conflict_value: seq<int>, conflict_entries: int, nyv_value: seq<int>, nyv_entries: int, dup_entries: int)

datatype Aspect = Aspect(aspect: seq<int>, because: seq<int>)

datatype Out = Out(refused: bool, refusals: seq<Refusal>, rows: seq<Row>, counts: Counts, exposure: Exposure, discs: seq<Disc>, aspects: seq<Aspect>,
  warnings: seq<seq<int>>, ledger_n: int, used_n: int, canceled_n: int, used_applied: int, canceled_applied: int, now: Opt, note: seq<int>, tool: seq<int>, disc_total: int)

const SCOPE_NOTE: seq<int> := U("Reconciles a caller-pasted EIP-3009 authorization ledger against caller-pasted AuthorizationUsed and AuthorizationCanceled event rows on a caller clock: each entry is classified settled, canceled, not-yet-valid, expired-unspent or outstanding, the outstanding exposure is totaled (an entry is outstanding only while validAfter < now < validBefore), and disagreements between the pasted events and the ledger status are listed as discrepancies. All inputs are caller-attested and may be incomplete; the reconciler performs no chain reads, no signature recovery and no digest recomputation, and only the token contract enforces nonce uniqueness on chain. ERC-3009 is a Draft. The classification is not a conformance verdict about any token implementation, not an authorization to move funds and not proof that funds moved.")

const TOOL: seq<int> := U("art-830-eip3009-spend-exposure-reconciler")

const SAFE: int := 9007199254740991

function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt
  decreases |ps|
{
  if |ps| == 0 then None
  else if ps[0].0 == key then Some(ps[0].1)
  else LookupPairs(ps[1..], key)
}

predicate IsObj(x: Opt) { x.Some? && x.v.JObj? }

function Get(x: Opt, key: seq<int>): Opt { if IsObj(x) then LookupPairs(x.v.o, key) else None }

// v != null: absent or null both count as missing.
predicate Given(v: Opt) { v.Some? && v.v != JNull }

predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}

function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }

predicate IsHex(c: int) { ('0' as int <= c <= '9' as int) || ('a' as int <= c <= 'f' as int) || ('A' as int <= c <= 'F' as int) }
function Lower(c: int): int { if 'A' as int <= c <= 'Z' as int then c + 32 else c }

function StripPrefix(s: seq<int>): seq<int> { if |s| >= 2 && s[0] == '0' as int && (s[1] == 'x' as int || s[1] == 'X' as int) then s[2..] else s }

// normalizeAddress (n == 40) and normalizeBytes32 (n == 64)
function NormHex(v: Opt, n: nat): MText {
  if v.Some? && v.v.JStr? then
    var s := StripPrefix(Trim(v.v.s));
    if |s| == n && (forall i :: 0 <= i < |s| ==> IsHex(s[i])) then AText(U("0x") + seq(|s|, i requires 0 <= i < |s| => Lower(s[i]))) else NoText
  else NoText
}

predicate IsDec(c: int) { '0' as int <= c <= '9' as int }

function StripZeros(s: seq<int>): seq<int> decreases |s| { if |s| > 1 && s[0] == '0' as int then StripZeros(s[1..]) else s }

function Digits(s: seq<int>): int decreases |s| { if |s| == 0 then 0 else Digits(s[..|s| - 1]) * 10 + (s[|s| - 1] - '0' as int) }

function IntStr(n: nat): seq<int> decreases n { if n < 10 then ['0' as int + n] else IntStr(n / 10) + ['0' as int + n % 10] }

const U256_MAX: seq<int> := U("115792089237316195423570985008687907853269984665640564039457584007913129639935")

predicate SafeNat(v: Opt) { v.Some? && v.v.JNum? && v.v.r.Floor as real == v.v.r && 0 <= v.v.r.Floor <= SAFE }

// Text order, as JavaScript's < on strings compares UTF-16 code units.
function CmpText(a: seq<int>, b: seq<int>): int decreases |a| {
  if |a| == 0 && |b| == 0 then 0 else if |a| == 0 then -1 else if |b| == 0 then 1
  else if a[0] < b[0] then -1 else if a[0] > b[0] then 1 else CmpText(a[1..], b[1..])
}

// cmpDec: length first, then text order.
function CmpDec(a: seq<int>, b: seq<int>): int { if |a| != |b| then (if |a| < |b| then -1 else 1) else CmpText(a, b) }

// toUint256String
function ToU256(v: Opt): MText {
  if v.Some? && v.v.JNum? then (if SafeNat(v) then AText(IntStr(v.v.r.Floor)) else NoText)
  else if v.Some? && v.v.JStr? && |v.v.s| > 0 && (forall i :: 0 <= i < |v.v.s| ==> IsDec(v.v.s[i])) then
    var c := StripZeros(v.v.s);
    if |c| > |U256_MAX| || (|c| == |U256_MAX| && CmpText(c, U256_MAX) > 0) then NoText else AText(c)
  else NoText
}

predicate IsText(v: Opt, max: int) {
  v.Some? && v.v.JStr? && 1 <= |v.v.s| <= max && forall i :: 0 <= i < |v.v.s| ==> v.v.s[i] >= 32 && v.v.s[i] != 127
}

function UnknownKeys(ps: seq<(seq<int>, J)>, allowed: seq<seq<int>>, i: nat): seq<seq<int>>
  decreases |ps| - i
{
  if i >= |ps| || i >= 64 then [] else (if ps[i].0 in allowed then [] else [ps[i].0]) + UnknownKeys(ps, allowed, i + 1)
}

const LEDGER_KEYS: seq<seq<int>> := [U("from"), U("token"), U("chain_id"), U("nonce"), U("to"), U("value"), U("validAfter"), U("validBefore"), U("signed_at"), U("intent_ref"), U("status")]
const EVENT_KEYS: seq<seq<int>> := [U("authorizer"), U("nonce"), U("token"), U("chain_id")]
const TOP_KEYS: seq<seq<int>> := [U("ledger"), U("used_events"), U("canceled_events"), U("now_unix")]
const STATUSES: seq<seq<int>> := [U("signed"), U("settled"), U("canceled")]

function UnknownRefusals(ks: seq<seq<int>>, at: seq<int>): seq<Refusal> decreases |ks| {
  if |ks| == 0 then [] else [Refusal(U("UNKNOWN_FIELD"), at + ks[0], U("field is not part of the input schema"))] + UnknownRefusals(ks[1..], at)
}

function LedgerEntryRefusals(e: Opt, at: seq<int>): seq<Refusal> requires IsObj(e) {
  UnknownRefusals(UnknownKeys(e.v.o, LEDGER_KEYS, 0), at + U("."))
  + (if NormHex(Get(e, U("from")), 40).NoText? then [Refusal(U("BAD_ADDRESS"), at + U(".from"), U("entry from must be a 20-byte hex address"))] else [])
  + (if NormHex(Get(e, U("to")), 40).NoText? then [Refusal(U("BAD_ADDRESS"), at + U(".to"), U("entry to must be a 20-byte hex address"))] else [])
  + (if NormHex(Get(e, U("token")), 40).NoText? then [Refusal(U("BAD_ADDRESS"), at + U(".token"), U("entry token must be a 20-byte hex address"))] else [])
  + (if NormHex(Get(e, U("nonce")), 64).NoText? then [Refusal(U("BAD_NONCE"), at + U(".nonce"), U("entry nonce must be a 32-byte hex value"))] else [])
  + (if ToU256(Get(e, U("value"))).NoText? then [Refusal(U("BAD_AMOUNT"), at + U(".value"), U("entry value must be a uint256 decimal string"))] else [])
  + (if ToU256(Get(e, U("validAfter"))).NoText? then [Refusal(U("BAD_AMOUNT"), at + U(".validAfter"), U("entry validAfter must be a uint256 decimal string"))] else [])
  + (if ToU256(Get(e, U("validBefore"))).NoText? then [Refusal(U("BAD_AMOUNT"), at + U(".validBefore"), U("entry validBefore must be a uint256 decimal string"))] else [])
  + (if ToU256(Get(e, U("chain_id"))).NoText? then [Refusal(U("BAD_CHAIN_ID"), at + U(".chain_id"), U("entry chain_id must be a uint256 decimal string"))] else [])
  + (if !SafeNat(Get(e, U("signed_at"))) then [Refusal(U("BAD_CLOCK"), at + U(".signed_at"), U("entry signed_at must be a non-negative integer epoch second"))] else [])
  + (if !(Get(e, U("status")).Some? && Get(e, U("status")).v.JStr? && Get(e, U("status")).v.s in STATUSES) then [Refusal(U("BAD_STATUS"), at + U(".status"), U("entry status must be signed, settled or canceled"))] else [])
  + (if Given(Get(e, U("intent_ref"))) && !IsText(Get(e, U("intent_ref")), 128) then [Refusal(U("BAD_TEXT"), at + U(".intent_ref"), U("entry intent_ref must be a 1 to 128 character string without control characters when present"))] else [])
}

function LedgerRefusals(a: seq<J>, i: nat): seq<Refusal> decreases |a| - i {
  if i >= |a| || i >= 256 then []
  else
    var at := U("ledger[") + IntStr(i) + U("]");
    (if !a[i].JObj? then [Refusal(U("NOT_AN_OBJECT"), at, U("each ledger entry must be an object"))] else LedgerEntryRefusals(Some(a[i]), at)) + LedgerRefusals(a, i + 1)
}

function EventRefusals(e: Opt, at: seq<int>): seq<Refusal> requires IsObj(e) {
  UnknownRefusals(UnknownKeys(e.v.o, EVENT_KEYS, 0), at + U("."))
  + (if NormHex(Get(e, U("authorizer")), 40).NoText? then [Refusal(U("BAD_ADDRESS"), at + U(".authorizer"), U("event authorizer must be a 20-byte hex address"))] else [])
  + (if NormHex(Get(e, U("nonce")), 64).NoText? then [Refusal(U("BAD_NONCE"), at + U(".nonce"), U("event nonce must be a 32-byte hex value"))] else [])
  + (if Given(Get(e, U("token"))) && NormHex(Get(e, U("token")), 40).NoText? then [Refusal(U("BAD_ADDRESS"), at + U(".token"), U("event token must be a 20-byte hex address when present"))] else [])
  + (if Given(Get(e, U("chain_id"))) && ToU256(Get(e, U("chain_id"))).NoText? then [Refusal(U("BAD_CHAIN_ID"), at + U(".chain_id"), U("event chain_id must be a uint256 decimal string when present"))] else [])
}

function EventsRefusals(a: seq<J>, i: nat, name: seq<int>): seq<Refusal> decreases |a| - i {
  if i >= |a| || i >= 256 then []
  else
    var at := name + U("[") + IntStr(i) + U("]");
    (if !a[i].JObj? then [Refusal(U("NOT_AN_OBJECT"), at, U("each event row must be an object"))] else EventRefusals(Some(a[i]), at)) + EventsRefusals(a, i + 1, name)
}

function ListRefusals(v: Opt, name: seq<int>, isLedger: bool): seq<Refusal> {
  if Given(v) && !v.v.JArr? then [Refusal(U("NOT_AN_ARRAY"), name, if isLedger then U("ledger must be an array when present") else name + U(" must be an array when present"))]
  else if !Given(v) then []
  else
    (if |v.v.a| > 256 then [Refusal(U("BOUND_EXCEEDED"), name, if isLedger then U("the ledger carries at most 256 entries") else name + U(" carries at most 256 rows"))] else [])
    + (if isLedger then LedgerRefusals(v.v.a, 0) else EventsRefusals(v.v.a, 0, name))
}

function Validate(pp: Opt): seq<Refusal> {
  if !IsObj(pp) then [Refusal(U("NOT_AN_OBJECT"), U("policy_parameters"), U("policy_parameters must be an object"))]
  else
    UnknownRefusals(UnknownKeys(pp.v.o, TOP_KEYS, 0), [])
    + (if Given(Get(pp, U("now_unix"))) && !SafeNat(Get(pp, U("now_unix"))) then [Refusal(U("BAD_CLOCK"), U("now_unix"), U("now_unix must be a non-negative integer epoch second"))] else [])
    + ListRefusals(Get(pp, U("ledger")), U("ledger"), true)
    + ListRefusals(Get(pp, U("used_events")), U("used_events"), false)
    + ListRefusals(Get(pp, U("canceled_events")), U("canceled_events"), false)
}

function T(m: MText): seq<int> { if m.AText? then m.t else [] }

function EntryOf(e: Opt): Entry {
  var ir := Get(e, U("intent_ref"));
  var st := Get(e, U("status"));
  var sa := Get(e, U("signed_at"));
  Entry(T(NormHex(Get(e, U("from")), 40)), T(NormHex(Get(e, U("token")), 40)), T(ToU256(Get(e, U("chain_id")))), T(NormHex(Get(e, U("nonce")), 64)),
    T(NormHex(Get(e, U("to")), 40)), T(ToU256(Get(e, U("value")))), T(ToU256(Get(e, U("validAfter")))), T(ToU256(Get(e, U("validBefore")))),
    if sa.Some? && sa.v.JNum? then sa.v.r.Floor else 0, if ir.Some? && ir.v.JStr? then AText(ir.v.s) else NoText, if st.Some? && st.v.JStr? then st.v.s else [])
}

function EventOf(e: Opt): Event {
  var tk := Get(e, U("token")); var ch := Get(e, U("chain_id"));
  Event(T(NormHex(Get(e, U("authorizer")), 40)), T(NormHex(Get(e, U("nonce")), 64)), if Given(tk) then NormHex(tk, 40) else NoText, if Given(ch) then ToU256(ch) else NoText)
}

function Entries(a: seq<J>): seq<Entry> decreases |a| { if |a| == 0 then [] else [EntryOf(Some(a[0]))] + Entries(a[1..]) }
function Events(a: seq<J>): seq<Event> decreases |a| { if |a| == 0 then [] else [EventOf(Some(a[0]))] + Events(a[1..]) }

predicate Matches(ev: Event, e: Entry) {
  e.from == ev.auth && e.nonce == ev.nonce && (ev.token.NoText? || e.token == ev.token.t) && (ev.chain.NoText? || e.chain == ev.chain.t)
}

function MatchIdx(ev: Event, l: seq<Entry>, i: nat): seq<int> decreases |l| - i {
  if i >= |l| then [] else (if Matches(ev, l[i]) then [i] else []) + MatchIdx(ev, l, i + 1)
}

predicate OnePair(l: seq<Entry>, ms: seq<int>) {
  forall a, b :: 0 <= a < |ms| && 0 <= b < |ms| && 0 <= ms[a] < |l| && 0 <= ms[b] < |l| ==> l[ms[a]].token == l[ms[b]].token && l[ms[a]].chain == l[ms[b]].chain
}

datatype Apply = Apply(hits: seq<bool>, applied: int, discs: seq<Disc>, seen: seq<Event>)

function SetHits(h: seq<bool>, ms: seq<int>): seq<bool> { seq(|h|, k requires 0 <= k < |h| => h[k] || k in ms) }

predicate Fresh(h: seq<bool>, ms: seq<int>) { exists k :: 0 <= k < |h| && k in ms && !h[k] }

function ApplyList(evs: seq<Event>, i: nat, l: seq<Entry>, name: seq<int>, acc: Apply): Apply
  decreases |evs| - i
{
  if i >= |evs| then acc
  else
    var ev := evs[i];
    if ev in acc.seen then
      ApplyList(evs, i + 1, l, name, acc.(discs := acc.discs + [Disc(U("DUPLICATE_EVENT_ROW"), ev.auth, ev.nonce, ev.token, ev.chain, NoText, U("the same ") + name + U(" row is pasted more than once; only the first row is applied"))]))
    else
      var ms := MatchIdx(ev, l, 0);
      var acc2 := acc.(seen := acc.seen + [ev]);
      if |ms| == 0 then
        ApplyList(evs, i + 1, l, name, acc2.(discs := acc2.discs + [Disc(U("EVENT_WITHOUT_LEDGER_ENTRY"), ev.auth, ev.nonce, ev.token, ev.chain, NoText, name + U(" row matches no ledger entry with this authorizer and nonce"))]))
      else if !OnePair(l, ms) then
        ApplyList(evs, i + 1, l, name, acc2.(discs := acc2.discs + [Disc(U("AMBIGUOUS_EVENT_SCOPE"), ev.auth, ev.nonce, ev.token, ev.chain, NoText, U("event row without a declared token or chain scope matches ledger entries spanning more than one token and chain pair, so it is applied to none of them"))]))
      else
        ApplyList(evs, i + 1, l, name, acc2.(hits := SetHits(acc2.hits, ms), applied := acc2.applied + (if Fresh(acc2.hits, ms) then 1 else 0)))
}

// entryLess; withStatus is false for the emitted rows, whose status field is named ledger_status.
function EntryCmp(x: Entry, y: Entry, withStatus: bool): int {
  var c1 := CmpText(x.nonce, y.nonce);
  if c1 != 0 then c1 else
  var c2 := CmpText(x.from, y.from);
  if c2 != 0 then c2 else
  var c3 := CmpText(x.token, y.token);
  if c3 != 0 then c3 else
  var c4 := CmpText(x.chain, y.chain);
  if c4 != 0 then c4 else
  var c5 := CmpText(x.to, y.to);
  if c5 != 0 then c5 else
  var c6 := CmpDec(x.value, y.value);
  if c6 != 0 then c6 else
  var c7 := CmpDec(x.after, y.after);
  if c7 != 0 then c7 else
  var c8 := CmpDec(x.before, y.before);
  if c8 != 0 then c8 else
  if x.signed_at != y.signed_at then (if x.signed_at < y.signed_at then -1 else 1) else
  var c9 := if withStatus then CmpText(x.status, y.status) else 0;
  if c9 != 0 then c9 else
  CmpText(T(x.intent), T(y.intent))
}

predicate SameId(x: Entry, y: Entry) { x.from == y.from && x.token == y.token && x.chain == y.chain && x.nonce == y.nonce }

// An entry is a duplicate when another with the same identity sorts before it (the stable sort keeps index order on a tie).
predicate DupExtra(l: seq<Entry>, i: int) requires 0 <= i < |l| {
  exists j :: 0 <= j < |l| && j != i && SameId(l[j], l[i]) && (EntryCmp(l[j], l[i], true) < 0 || (EntryCmp(l[j], l[i], true) == 0 && j < i))
}

function Classify(l: seq<Entry>, i: int, uh: bool, ch: bool, now: MText): (seq<int>, seq<seq<int>>, MText)
  requires 0 <= i < |l|
{
  var e := l[i];
  if DupExtra(l, i) then (U("not_evaluated"), [U("DUPLICATE_NONCE_LEDGER")], AText(U("another ledger entry with the same authorizer, token, chain and nonce sorts first and is the only one counted")))
  else if uh && ch then (U("not_evaluated"), [U("EVENT_CONFLICT")], AText(U("pasted rows carry both a use event and a cancel event for this identity, and the pasted rows cannot be ordered")))
  else if uh then (U("settled"), if e.status == U("signed") then [U("LEDGER_SAYS_SIGNED_EVENTS_SETTLED")] else if e.status == U("canceled") then [U("LEDGER_SAYS_CANCELED_EVENTS_SETTLED")] else [], NoText)
  else if ch then (U("canceled"), if e.status == U("signed") then [U("LEDGER_SAYS_SIGNED_EVENTS_CANCELED")] else if e.status == U("settled") then [U("LEDGER_SAYS_SETTLED_EVENTS_CANCELED")] else [], NoText)
  else if e.status == U("settled") then (U("settled"), [], NoText)
  else if e.status == U("canceled") then (U("canceled"), [], NoText)
  else if now.NoText? then (U("not_evaluated"), [], AText(U("caller clock absent: a signed entry cannot be split between outstanding and expired-unspent")))
  else if CmpDec(e.after, now.t) >= 0 then (U("not_yet_valid"), [], NoText)
  else if CmpDec(e.before, now.t) > 0 then (U("outstanding"), [], NoText)
  else (U("expired_unspent"), [], NoText)
}

function Observed(code: seq<int>, cls: seq<int>, status: seq<int>): seq<int> {
  if code == U("DUPLICATE_NONCE_LEDGER") then U("this entry repeats the authorizer, token, chain and nonce of an earlier entry in canonical order; only that first entry is evaluated and counted")
  else if code == U("EVENT_CONFLICT") then U("pasted rows carry both a use event and a cancel event for this identity, so the terminal state cannot be reconciled")
  else U("reconciled class ") + cls + U(" disagrees with the ledger status ") + status
}

function EntryDiscs(e: Entry, cls: seq<int>, ds: seq<seq<int>>): seq<Disc> decreases |ds| {
  if |ds| == 0 then [] else [Disc(ds[0], e.from, e.nonce, AText(e.token), AText(e.chain), AText(e.status), Observed(ds[0], cls, e.status))] + EntryDiscs(e, cls, ds[1..])
}

function Rows(l: seq<Entry>, i: nat, uh: seq<bool>, ch: seq<bool>, now: MText): seq<Row>
  requires |uh| == |l| && |ch| == |l|
  decreases |l| - i
{
  if i >= |l| then []
  else var c := Classify(l, i, uh[i], ch[i], now); [Row(l[i], c.0, uh[i], ch[i], c.1, c.2)] + Rows(l, i + 1, uh, ch, now)
}

function AllDiscs(rs: seq<Row>): seq<Disc> decreases |rs| { if |rs| == 0 then [] else EntryDiscs(rs[0].e, rs[0].cls, rs[0].discs) + AllDiscs(rs[1..]) }

function CountCls(rs: seq<Row>, c: seq<int>): int decreases |rs| { if |rs| == 0 then 0 else (if rs[0].cls == c then 1 else 0) + CountCls(rs[1..], c) }

function SumCls(rs: seq<Row>, c: seq<int>): int decreases |rs| { if |rs| == 0 then 0 else (if rs[0].cls == c then Digits(rs[0].e.value) else 0) + SumCls(rs[1..], c) }

predicate IsDup(r: Row) { r.discs == [U("DUPLICATE_NONCE_LEDGER")] }
predicate IsConflict(r: Row) { r.discs == [U("EVENT_CONFLICT")] }

function CountWhere(rs: seq<Row>, dup: bool): int decreases |rs| { if |rs| == 0 then 0 else (if (if dup then IsDup(rs[0]) else IsConflict(rs[0])) then 1 else 0) + CountWhere(rs[1..], dup) }
function SumConflict(rs: seq<Row>): int decreases |rs| { if |rs| == 0 then 0 else (if IsConflict(rs[0]) then Digits(rs[0].e.value) else 0) + SumConflict(rs[1..]) }

predicate ClockBlocked(rs: seq<Row>) { exists k :: 0 <= k < |rs| && rs[k].cls == U("not_evaluated") && !IsDup(rs[k]) && !IsConflict(rs[k]) }

function NatText(n: int): seq<int> { if n >= 0 then IntStr(n) else U("-") + IntStr(-n) }

// Insertion sort, as the kernel's: each element moves left past those it sorts strictly before.
function InsertRow(xs: seq<Row>, x: Row): seq<Row> decreases |xs| {
  if |xs| == 0 then [x] else if EntryCmp(x.e, xs[|xs| - 1].e, false) < 0 then InsertRow(xs[..|xs| - 1], x) + [xs[|xs| - 1]] else xs + [x]
}
function SortRows(rs: seq<Row>): seq<Row> decreases |rs| { if |rs| == 0 then [] else InsertRow(SortRows(rs[..|rs| - 1]), rs[|rs| - 1]) }

function DiscCmp(x: Disc, y: Disc): int {
  var c1 := CmpText(x.code, y.code);
  if c1 != 0 then c1 else
  var c2 := CmpText(x.auth, y.auth);
  if c2 != 0 then c2 else
  var c3 := CmpText(x.nonce, y.nonce);
  if c3 != 0 then c3 else
  var c4 := CmpText(T(x.token), T(y.token));
  if c4 != 0 then c4 else CmpText(T(x.chain), T(y.chain))
}
function InsertDisc(xs: seq<Disc>, x: Disc): seq<Disc> decreases |xs| {
  if |xs| == 0 then [x] else if DiscCmp(x, xs[|xs| - 1]) < 0 then InsertDisc(xs[..|xs| - 1], x) + [xs[|xs| - 1]] else xs + [x]
}
function SortDiscs(ds: seq<Disc>): seq<Disc> decreases |ds| { if |ds| == 0 then [] else InsertDisc(SortDiscs(ds[..|ds| - 1]), ds[|ds| - 1]) }

function LedgerOf(pp: Opt): seq<Entry> { var lv := Get(pp, U("ledger")); if lv.Some? && lv.v.JArr? then Entries(lv.v.a) else [] }

function UsedOf(pp: Opt): seq<Event> { var uv := Get(pp, U("used_events")); if uv.Some? && uv.v.JArr? then Events(uv.v.a) else [] }

function CanceledOf(pp: Opt): seq<Event> { var cv := Get(pp, U("canceled_events")); if cv.Some? && cv.v.JArr? then Events(cv.v.a) else [] }

function ClockOf(pp: Opt): MText { var nowv := Get(pp, U("now_unix")); if SafeNat(nowv) then AText(IntStr(nowv.v.r.Floor)) else NoText }

function UA(pp: Opt): Apply { ApplyList(UsedOf(pp), 0, LedgerOf(pp), U("AuthorizationUsed"), Apply(seq(|LedgerOf(pp)|, k => false), 0, [], [])) }

function CA(pp: Opt): Apply { ApplyList(CanceledOf(pp), 0, LedgerOf(pp), U("AuthorizationCanceled"), Apply(seq(|LedgerOf(pp)|, k => false), 0, UA(pp).discs, [])) }

function HitsOf(a: Apply, n: nat): seq<bool> { if |a.hits| == n then a.hits else seq(n, k => false) }

function RowsOf(pp: Opt): seq<Row> { Rows(LedgerOf(pp), 0, HitsOf(UA(pp), |LedgerOf(pp)|), HitsOf(CA(pp), |LedgerOf(pp)|), ClockOf(pp)) }

opaque function Compute(pp: Opt): Out {
  var rs := Validate(pp);
  var zc := Counts(0, 0, 0, 0, 0, 0);
  if |rs| > 0 then
    Out(true, rs, [], zc, Exposure(NoText, NoInt, [], 0, [], 0, 0), [], [], [U("INPUT_REFUSED")], 0, 0, 0, 0, 0, None, SCOPE_NOTE, TOOL, 0)
  else
    var nowv := Get(pp, U("now_unix"));
    var hasClock := SafeNat(nowv);
    var uv := Get(pp, U("used_events")); var cv := Get(pp, U("canceled_events"));
    var l := LedgerOf(pp);
    var ue := UsedOf(pp);
    var ce := CanceledOf(pp);
    var ua := UA(pp);
    var ca := CA(pp);
    var rows := RowsOf(pp);
    var discs := ca.discs + AllDiscs(rows);
    var counts := Counts(CountCls(rows, U("settled")), CountCls(rows, U("canceled")), CountCls(rows, U("expired_unspent")), CountCls(rows, U("outstanding")), CountCls(rows, U("not_yet_valid")), CountCls(rows, U("not_evaluated")));
    var blocked := ClockBlocked(rows);
    var conflictN := CountWhere(rows, false);
    var total := if blocked then NoText else AText(NatText(SumCls(rows, U("outstanding"))));
    var exposure := Exposure(total, if blocked then NoInt else AnInt(CountCls(rows, U("outstanding"))), NatText(SumConflict(rows)), conflictN, NatText(SumCls(rows, U("not_yet_valid"))), CountCls(rows, U("not_yet_valid")), CountWhere(rows, true));
    var aspects := (if !Given(uv) then [Aspect(U("used_events"), U("input absent: no use event rows were supplied, so use-event reconciliation is not evaluated"))] else [])
      + (if !Given(cv) then [Aspect(U("canceled_events"), U("input absent: no cancel event rows were supplied, so cancel-event reconciliation is not evaluated"))] else [])
      + (if !hasClock then [Aspect(U("now_unix"), U("input absent: caller clock missing, so expiry classification and the outstanding total are not evaluated"))] else []);
    var warnings := (if |discs| > 0 then [U("LEDGER_EVENT_DISCREPANCY")] else []) + (if conflictN > 0 then [U("EVENT_DATA_CONFLICT")] else [])
      + (if |aspects| > 0 || counts.not_evaluated > 0 then [U("INPUT_ASPECT_NOT_EVALUATED")] else [])
      + (if total.AText? && total.t != U("0") then [U("OUTSTANDING_EXPOSURE_PRESENT")] else []);
    Out(false, [], SortRows(rows), counts, exposure, SortDiscs(discs), aspects, warnings, |l|, |ue|, |ce|, ua.applied, ca.applied, if hasClock then nowv else None, SCOPE_NOTE, TOOL, |discs|)
}

lemma FactsAB(pp: Opt)
  ensures var o := Compute(pp); o.refused <==> |o.refusals| > 0
  ensures var o := Compute(pp); o.refused ==> o.rows == [] && o.discs == [] && o.aspects == [] && o.warnings == [U("INPUT_REFUSED")] && o.disc_total == 0 && o.now == None
  ensures var o := Compute(pp); !SObj(pp) ==> o.refusals == [Refusal(U("NOT_AN_OBJECT"), U("policy_parameters"), U("policy_parameters must be an object"))]
  ensures var o := Compute(pp); SObj(pp) && (exists k :: 0 <= k < |SKeysOf(pp)| && k < 64 && SKeysOf(pp)[k] !in STOPKEYS) ==> o.refused
  ensures var o := Compute(pp); SObj(pp) && SGiven(SIn(pp, U("now_unix"))) && !SSafeNat(SIn(pp, U("now_unix"))) ==> Refusal(U("BAD_CLOCK"), U("now_unix"), U("now_unix must be a non-negative integer epoch second")) in o.refusals
  ensures var o := Compute(pp); SObj(pp) && SIn(pp, U("ledger")).Some? && SGiven(SIn(pp, U("ledger"))) && !SIn(pp, U("ledger")).v.JArr? ==> Refusal(U("NOT_AN_ARRAY"), U("ledger"), U("ledger must be an array when present")) in o.refusals
  ensures var o := Compute(pp); forall x :: x in o.refusals ==> x.code in SCODES
  ensures var o := Compute(pp); !o.refused ==> o.ledger_n == |SArr(SIn(pp, U("ledger")))| && |o.rows| == o.ledger_n && o.used_n == |SArr(SIn(pp, U("used_events")))| && o.canceled_n == |SArr(SIn(pp, U("canceled_events")))|
  ensures var o := Compute(pp); !o.refused ==> o.counts == Counts(SClsN(o.rows, U("settled")), SClsN(o.rows, U("canceled")), SClsN(o.rows, U("expired_unspent")), SClsN(o.rows, U("outstanding")), SClsN(o.rows, U("not_yet_valid")), SClsN(o.rows, U("not_evaluated")))
  ensures var o := Compute(pp); !o.refused ==> o.counts.settled + o.counts.canceled + o.counts.expired + o.counts.outstanding + o.counts.nyv + o.counts.not_evaluated == |o.rows|
  ensures var o := Compute(pp); forall r :: r in o.rows ==> r.cls in SCLASSES && (r.cls != U("not_evaluated") ==> r.because == NoText)
  ensures var o := Compute(pp); forall r :: r in o.rows ==> SDup(r) ==> r.cls == U("not_evaluated") && r.because == AText(U("another ledger entry with the same authorizer, token, chain and nonce sorts first and is the only one counted"))
  ensures var o := Compute(pp); forall r :: r in o.rows ==> !SDup(r) && r.used && r.canceled ==> r.cls == U("not_evaluated") && r.discs == [U("EVENT_CONFLICT")]
  ensures var o := Compute(pp); forall r :: r in o.rows ==> !SDup(r) && r.used && !r.canceled ==> r.cls == U("settled") && r.discs == (if r.e.status == U("signed") then [U("LEDGER_SAYS_SIGNED_EVENTS_SETTLED")] else if r.e.status == U("canceled") then [U("LEDGER_SAYS_CANCELED_EVENTS_SETTLED")] else [])
  ensures var o := Compute(pp); forall r :: r in o.rows ==> !SDup(r) && r.canceled && !r.used ==> r.cls == U("canceled") && r.discs == (if r.e.status == U("signed") then [U("LEDGER_SAYS_SIGNED_EVENTS_CANCELED")] else if r.e.status == U("settled") then [U("LEDGER_SAYS_SETTLED_EVENTS_CANCELED")] else [])
  ensures var o := Compute(pp); forall r :: r in o.rows ==> !SDup(r) && !r.used && !r.canceled ==> r.discs == [] && (r.e.status == U("settled") ==> r.cls == U("settled")) && (r.e.status == U("canceled") ==> r.cls == U("canceled"))
  ensures var o := Compute(pp); forall r :: r in o.rows ==> !SDup(r) && !r.used && !r.canceled && r.e.status == U("signed") && SSafeNat(SIn(pp, U("now_unix"))) ==> r.cls == SClockClass(r.e, SNowOf(pp))
  ensures var o := Compute(pp); forall r :: r in o.rows ==> !SDup(r) && !r.used && !r.canceled && r.e.status == U("signed") && !SSafeNat(SIn(pp, U("now_unix"))) ==> r.cls == U("not_evaluated") && r.because == AText(U("caller clock absent: a signed entry cannot be split between outstanding and expired-unspent"))
  ensures var o := Compute(pp); !o.refused ==> o.exposure.total == (if exists r :: r in o.rows && SClockBlocked(r) then NoText else AText(SNumI(SClsSum(o.rows, U("outstanding"))))) && o.exposure.in_total == (if o.exposure.total.NoText? then NoInt else AnInt(o.counts.outstanding))
  ensures var o := Compute(pp); !o.refused ==> o.exposure.nyv_value == SNumI(SClsSum(o.rows, U("not_yet_valid"))) && o.exposure.nyv_entries == o.counts.nyv
{
  reveal Compute();
  reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI();
  ValidateFacts(pp);
  Post(pp);
  Extra(pp);
}

lemma FactsC(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> o.exposure.dup_entries == SSumF(o.rows, (r: Row) => if SDup(r) then 1 else 0) && o.exposure.conflict_entries == SSumF(o.rows, (r: Row) => if SConflict(r) then 1 else 0) && o.exposure.conflict_value == SNumI(SSumF(o.rows, (r: Row) => if SConflict(r) then SVal(r.e.value) else 0))
  ensures var o := Compute(pp); !o.refused ==> o.aspects == (if !SGiven(SIn(pp, U("used_events"))) then [Aspect(U("used_events"), U("input absent: no use event rows were supplied, so use-event reconciliation is not evaluated"))] else []) + (if !SGiven(SIn(pp, U("canceled_events"))) then [Aspect(U("canceled_events"), U("input absent: no cancel event rows were supplied, so cancel-event reconciliation is not evaluated"))] else []) + (if !SSafeNat(SIn(pp, U("now_unix"))) then [Aspect(U("now_unix"), U("input absent: caller clock missing, so expiry classification and the outstanding total are not evaluated"))] else [])
  ensures var o := Compute(pp); o.disc_total == |o.discs|
  ensures var o := Compute(pp); forall d :: d in o.discs ==> d.code in SDISCS
  ensures var o := Compute(pp); !o.refused ==> |o.discs| >= SSumF(o.rows, (r: Row) => |r.discs|)
  ensures var o := Compute(pp); o.note == U("Reconciles a caller-pasted EIP-3009 authorization ledger against caller-pasted AuthorizationUsed and AuthorizationCanceled event rows on a caller clock: each entry is classified settled, canceled, not-yet-valid, expired-unspent or outstanding, the outstanding exposure is totaled (an entry is outstanding only while validAfter < now < validBefore), and disagreements between the pasted events and the ledger status are listed as discrepancies. All inputs are caller-attested and may be incomplete; the reconciler performs no chain reads, no signature recovery and no digest recomputation, and only the token contract enforces nonce uniqueness on chain. ERC-3009 is a Draft. The classification is not a conformance verdict about any token implementation, not an authorization to move funds and not proof that funds moved.") && o.tool == U("art-830-eip3009-spend-exposure-reconciler")
  ensures var o := Compute(pp); !o.refused ==> o.now == (if SSafeNat(SIn(pp, U("now_unix"))) then SIn(pp, U("now_unix")) else None)
{
  reveal Compute();
  reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI();
  ValidateFacts(pp);
  Post(pp);
  Extra(pp);
}

lemma FactWarnings(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> o.warnings == (if |o.discs| > 0 then [U("LEDGER_EVENT_DISCREPANCY")] else []) + (if o.exposure.conflict_entries > 0 then [U("EVENT_DATA_CONFLICT")] else []) + (if |o.aspects| > 0 || o.counts.not_evaluated > 0 then [U("INPUT_ASPECT_NOT_EVALUATED")] else []) + (if o.exposure.total.AText? && o.exposure.total.t != [48] then [U("OUTSTANDING_EXPOSURE_PRESENT")] else [])
{
  reveal Compute();
  reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI();
  ValidateFacts(pp);
  Post(pp);
  Extra(pp);
}

lemma FactApplied(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> o.used_applied == SApplied(Events(SArr(SIn(pp, U("used_events")))), Entries(SArr(SIn(pp, U("ledger"))))) && o.canceled_applied == SApplied(Events(SArr(SIn(pp, U("canceled_events")))), Entries(SArr(SIn(pp, U("ledger")))))
{
  reveal Compute();
  AppliedSpec(pp);
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.refused <==> |o.refusals| > 0
  ensures o.refused ==> o.rows == [] && o.discs == [] && o.aspects == [] && o.warnings == [U("INPUT_REFUSED")] && o.disc_total == 0 && o.now == None
  ensures !SObj(pp) ==> o.refusals == [Refusal(U("NOT_AN_OBJECT"), U("policy_parameters"), U("policy_parameters must be an object"))]
  ensures SObj(pp) && (exists k :: 0 <= k < |SKeysOf(pp)| && k < 64 && SKeysOf(pp)[k] !in STOPKEYS) ==> o.refused
  ensures SObj(pp) && SGiven(SIn(pp, U("now_unix"))) && !SSafeNat(SIn(pp, U("now_unix"))) ==> Refusal(U("BAD_CLOCK"), U("now_unix"), U("now_unix must be a non-negative integer epoch second")) in o.refusals
  ensures SObj(pp) && SIn(pp, U("ledger")).Some? && SGiven(SIn(pp, U("ledger"))) && !SIn(pp, U("ledger")).v.JArr? ==> Refusal(U("NOT_AN_ARRAY"), U("ledger"), U("ledger must be an array when present")) in o.refusals
  ensures forall x :: x in o.refusals ==> x.code in SCODES
  ensures !o.refused ==> o.ledger_n == |SArr(SIn(pp, U("ledger")))| && |o.rows| == o.ledger_n && o.used_n == |SArr(SIn(pp, U("used_events")))| && o.canceled_n == |SArr(SIn(pp, U("canceled_events")))|
  ensures !o.refused ==> o.counts == Counts(SClsN(o.rows, U("settled")), SClsN(o.rows, U("canceled")), SClsN(o.rows, U("expired_unspent")), SClsN(o.rows, U("outstanding")), SClsN(o.rows, U("not_yet_valid")), SClsN(o.rows, U("not_evaluated")))
  ensures !o.refused ==> o.counts.settled + o.counts.canceled + o.counts.expired + o.counts.outstanding + o.counts.nyv + o.counts.not_evaluated == |o.rows|
  ensures forall r :: r in o.rows ==> r.cls in SCLASSES && (r.cls != U("not_evaluated") ==> r.because == NoText)
  ensures forall r :: r in o.rows ==> SDup(r) ==> r.cls == U("not_evaluated") && r.because == AText(U("another ledger entry with the same authorizer, token, chain and nonce sorts first and is the only one counted"))
  ensures forall r :: r in o.rows ==> !SDup(r) && r.used && r.canceled ==> r.cls == U("not_evaluated") && r.discs == [U("EVENT_CONFLICT")]
  ensures forall r :: r in o.rows ==> !SDup(r) && r.used && !r.canceled ==> r.cls == U("settled") && r.discs == (if r.e.status == U("signed") then [U("LEDGER_SAYS_SIGNED_EVENTS_SETTLED")] else if r.e.status == U("canceled") then [U("LEDGER_SAYS_CANCELED_EVENTS_SETTLED")] else [])
  ensures forall r :: r in o.rows ==> !SDup(r) && r.canceled && !r.used ==> r.cls == U("canceled") && r.discs == (if r.e.status == U("signed") then [U("LEDGER_SAYS_SIGNED_EVENTS_CANCELED")] else if r.e.status == U("settled") then [U("LEDGER_SAYS_SETTLED_EVENTS_CANCELED")] else [])
  ensures forall r :: r in o.rows ==> !SDup(r) && !r.used && !r.canceled ==> r.discs == [] && (r.e.status == U("settled") ==> r.cls == U("settled")) && (r.e.status == U("canceled") ==> r.cls == U("canceled"))
  ensures forall r :: r in o.rows ==> !SDup(r) && !r.used && !r.canceled && r.e.status == U("signed") && SSafeNat(SIn(pp, U("now_unix"))) ==> r.cls == SClockClass(r.e, SNowOf(pp))
  ensures forall r :: r in o.rows ==> !SDup(r) && !r.used && !r.canceled && r.e.status == U("signed") && !SSafeNat(SIn(pp, U("now_unix"))) ==> r.cls == U("not_evaluated") && r.because == AText(U("caller clock absent: a signed entry cannot be split between outstanding and expired-unspent"))
  ensures !o.refused ==> o.exposure.total == (if exists r :: r in o.rows && SClockBlocked(r) then NoText else AText(SNumI(SClsSum(o.rows, U("outstanding"))))) && o.exposure.in_total == (if o.exposure.total.NoText? then NoInt else AnInt(o.counts.outstanding))
  ensures !o.refused ==> o.exposure.nyv_value == SNumI(SClsSum(o.rows, U("not_yet_valid"))) && o.exposure.nyv_entries == o.counts.nyv
  ensures !o.refused ==> o.exposure.dup_entries == SSumF(o.rows, (r: Row) => if SDup(r) then 1 else 0) && o.exposure.conflict_entries == SSumF(o.rows, (r: Row) => if SConflict(r) then 1 else 0) && o.exposure.conflict_value == SNumI(SSumF(o.rows, (r: Row) => if SConflict(r) then SVal(r.e.value) else 0))
  ensures !o.refused ==> o.aspects == (if !SGiven(SIn(pp, U("used_events"))) then [Aspect(U("used_events"), U("input absent: no use event rows were supplied, so use-event reconciliation is not evaluated"))] else []) + (if !SGiven(SIn(pp, U("canceled_events"))) then [Aspect(U("canceled_events"), U("input absent: no cancel event rows were supplied, so cancel-event reconciliation is not evaluated"))] else []) + (if !SSafeNat(SIn(pp, U("now_unix"))) then [Aspect(U("now_unix"), U("input absent: caller clock missing, so expiry classification and the outstanding total are not evaluated"))] else [])
  ensures !o.refused ==> o.warnings == (if |o.discs| > 0 then [U("LEDGER_EVENT_DISCREPANCY")] else []) + (if o.exposure.conflict_entries > 0 then [U("EVENT_DATA_CONFLICT")] else []) + (if |o.aspects| > 0 || o.counts.not_evaluated > 0 then [U("INPUT_ASPECT_NOT_EVALUATED")] else []) + (if o.exposure.total.AText? && o.exposure.total.t != [48] then [U("OUTSTANDING_EXPOSURE_PRESENT")] else [])
  ensures o.disc_total == |o.discs|
  ensures forall d :: d in o.discs ==> d.code in SDISCS
  ensures !o.refused ==> |o.discs| >= SSumF(o.rows, (r: Row) => |r.discs|)
  ensures !o.refused ==> o.used_applied == SApplied(Events(SArr(SIn(pp, U("used_events")))), Entries(SArr(SIn(pp, U("ledger"))))) && o.canceled_applied == SApplied(Events(SArr(SIn(pp, U("canceled_events")))), Entries(SArr(SIn(pp, U("ledger")))))
  ensures o.note == U("Reconciles a caller-pasted EIP-3009 authorization ledger against caller-pasted AuthorizationUsed and AuthorizationCanceled event rows on a caller clock: each entry is classified settled, canceled, not-yet-valid, expired-unspent or outstanding, the outstanding exposure is totaled (an entry is outstanding only while validAfter < now < validBefore), and disagreements between the pasted events and the ledger status are listed as discrepancies. All inputs are caller-attested and may be incomplete; the reconciler performs no chain reads, no signature recovery and no digest recomputation, and only the token contract enforces nonce uniqueness on chain. ERC-3009 is a Draft. The classification is not a conformance verdict about any token implementation, not an authorization to move funds and not proof that funds moved.") && o.tool == U("art-830-eip3009-spend-exposure-reconciler")
  ensures !o.refused ==> o.now == (if SSafeNat(SIn(pp, U("now_unix"))) then SIn(pp, U("now_unix")) else None)
{
  hide *;
  FactsAB(pp);
  FactsC(pp);
  FactWarnings(pp);
  FactApplied(pp);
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
  assert o.refused <==> |o.refusals| > 0;
  assert o.refused ==> o.rows == [] && o.discs == [] && o.aspects == [] && o.warnings == [U("INPUT_REFUSED")] && o.disc_total == 0 && o.now == None;
  assert !SObj(pp) ==> o.refusals == [Refusal(U("NOT_AN_OBJECT"), U("policy_parameters"), U("policy_parameters must be an object"))];
  assert SObj(pp) && (exists k :: 0 <= k < |SKeysOf(pp)| && k < 64 && SKeysOf(pp)[k] !in STOPKEYS) ==> o.refused;
  assert SObj(pp) && SGiven(SIn(pp, U("now_unix"))) && !SSafeNat(SIn(pp, U("now_unix"))) ==> Refusal(U("BAD_CLOCK"), U("now_unix"), U("now_unix must be a non-negative integer epoch second")) in o.refusals;
  assert SObj(pp) && SIn(pp, U("ledger")).Some? && SGiven(SIn(pp, U("ledger"))) && !SIn(pp, U("ledger")).v.JArr? ==> Refusal(U("NOT_AN_ARRAY"), U("ledger"), U("ledger must be an array when present")) in o.refusals;
  assert forall x :: x in o.refusals ==> x.code in SCODES;
  assert !o.refused ==> o.ledger_n == |SArr(SIn(pp, U("ledger")))| && |o.rows| == o.ledger_n && o.used_n == |SArr(SIn(pp, U("used_events")))| && o.canceled_n == |SArr(SIn(pp, U("canceled_events")))|;
  assert !o.refused ==> o.counts == Counts(SClsN(o.rows, U("settled")), SClsN(o.rows, U("canceled")), SClsN(o.rows, U("expired_unspent")), SClsN(o.rows, U("outstanding")), SClsN(o.rows, U("not_yet_valid")), SClsN(o.rows, U("not_evaluated")));
  assert !o.refused ==> o.counts.settled + o.counts.canceled + o.counts.expired + o.counts.outstanding + o.counts.nyv + o.counts.not_evaluated == |o.rows|;
  assert forall r :: r in o.rows ==> r.cls in SCLASSES && (r.cls != U("not_evaluated") ==> r.because == NoText);
  assert forall r :: r in o.rows ==> SDup(r) ==> r.cls == U("not_evaluated") && r.because == AText(U("another ledger entry with the same authorizer, token, chain and nonce sorts first and is the only one counted"));
  assert forall r :: r in o.rows ==> !SDup(r) && r.used && r.canceled ==> r.cls == U("not_evaluated") && r.discs == [U("EVENT_CONFLICT")];
  assert forall r :: r in o.rows ==> !SDup(r) && r.used && !r.canceled ==> r.cls == U("settled") && r.discs == (if r.e.status == U("signed") then [U("LEDGER_SAYS_SIGNED_EVENTS_SETTLED")] else if r.e.status == U("canceled") then [U("LEDGER_SAYS_CANCELED_EVENTS_SETTLED")] else []);
  assert forall r :: r in o.rows ==> !SDup(r) && r.canceled && !r.used ==> r.cls == U("canceled") && r.discs == (if r.e.status == U("signed") then [U("LEDGER_SAYS_SIGNED_EVENTS_CANCELED")] else if r.e.status == U("settled") then [U("LEDGER_SAYS_SETTLED_EVENTS_CANCELED")] else []);
  assert forall r :: r in o.rows ==> !SDup(r) && !r.used && !r.canceled ==> r.discs == [] && (r.e.status == U("settled") ==> r.cls == U("settled")) && (r.e.status == U("canceled") ==> r.cls == U("canceled"));
  assert forall r :: r in o.rows ==> !SDup(r) && !r.used && !r.canceled && r.e.status == U("signed") && SSafeNat(SIn(pp, U("now_unix"))) ==> r.cls == SClockClass(r.e, SNowOf(pp));
  assert forall r :: r in o.rows ==> !SDup(r) && !r.used && !r.canceled && r.e.status == U("signed") && !SSafeNat(SIn(pp, U("now_unix"))) ==> r.cls == U("not_evaluated") && r.because == AText(U("caller clock absent: a signed entry cannot be split between outstanding and expired-unspent"));
  assert !o.refused ==> o.exposure.total == (if exists r :: r in o.rows && SClockBlocked(r) then NoText else AText(SNumI(SClsSum(o.rows, U("outstanding"))))) && o.exposure.in_total == (if o.exposure.total.NoText? then NoInt else AnInt(o.counts.outstanding));
  assert !o.refused ==> o.exposure.nyv_value == SNumI(SClsSum(o.rows, U("not_yet_valid"))) && o.exposure.nyv_entries == o.counts.nyv;
  assert !o.refused ==> o.exposure.dup_entries == SSumF(o.rows, (r: Row) => if SDup(r) then 1 else 0) && o.exposure.conflict_entries == SSumF(o.rows, (r: Row) => if SConflict(r) then 1 else 0) && o.exposure.conflict_value == SNumI(SSumF(o.rows, (r: Row) => if SConflict(r) then SVal(r.e.value) else 0));
  assert !o.refused ==> o.aspects == (if !SGiven(SIn(pp, U("used_events"))) then [Aspect(U("used_events"), U("input absent: no use event rows were supplied, so use-event reconciliation is not evaluated"))] else []) + (if !SGiven(SIn(pp, U("canceled_events"))) then [Aspect(U("canceled_events"), U("input absent: no cancel event rows were supplied, so cancel-event reconciliation is not evaluated"))] else []) + (if !SSafeNat(SIn(pp, U("now_unix"))) then [Aspect(U("now_unix"), U("input absent: caller clock missing, so expiry classification and the outstanding total are not evaluated"))] else []);
  assert !o.refused ==> o.warnings == (if |o.discs| > 0 then [U("LEDGER_EVENT_DISCREPANCY")] else []) + (if o.exposure.conflict_entries > 0 then [U("EVENT_DATA_CONFLICT")] else []) + (if |o.aspects| > 0 || o.counts.not_evaluated > 0 then [U("INPUT_ASPECT_NOT_EVALUATED")] else []) + (if o.exposure.total.AText? && o.exposure.total.t != [48] then [U("OUTSTANDING_EXPOSURE_PRESENT")] else []);
  assert o.disc_total == |o.discs|;
  assert forall d :: d in o.discs ==> d.code in SDISCS;
  assert !o.refused ==> |o.discs| >= SSumF(o.rows, (r: Row) => |r.discs|);
  assert !o.refused ==> o.used_applied == SApplied(Events(SArr(SIn(pp, U("used_events")))), Entries(SArr(SIn(pp, U("ledger"))))) && o.canceled_applied == SApplied(Events(SArr(SIn(pp, U("canceled_events")))), Entries(SArr(SIn(pp, U("ledger")))));
  assert o.note == U("Reconciles a caller-pasted EIP-3009 authorization ledger against caller-pasted AuthorizationUsed and AuthorizationCanceled event rows on a caller clock: each entry is classified settled, canceled, not-yet-valid, expired-unspent or outstanding, the outstanding exposure is totaled (an entry is outstanding only while validAfter < now < validBefore), and disagreements between the pasted events and the ledger status are listed as discrepancies. All inputs are caller-attested and may be incomplete; the reconciler performs no chain reads, no signature recovery and no digest recomputation, and only the token contract enforces nonce uniqueness on chain. ERC-3009 is a Draft. The classification is not a conformance verdict about any token implementation, not an authorization to move funds and not proof that funds moved.") && o.tool == U("art-830-eip3009-spend-exposure-reconciler");
  assert !o.refused ==> o.now == (if SSafeNat(SIn(pp, U("now_unix"))) then SIn(pp, U("now_unix")) else None);
}

// ---- Specification helpers, written independently of the functions above ----

opaque function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt
  decreases |ps|
{
  if |ps| == 0 then None else if ps[0].0 != key then SFind(ps[1..], key) else Some(ps[0].1)
}

opaque function SIn(x: Opt, key: seq<int>): Opt {
  match x
  case Some(JObj(ps)) => SFind(ps, key)
  case _ => None
}

opaque predicate SObj(x: Opt) { match x case Some(JObj(_)) => true case _ => false }

opaque predicate SGiven(v: Opt) { match v case None => false case Some(JNull) => false case _ => true }

opaque function SArr(v: Opt): seq<J> { match v case Some(JArr(a)) => a case _ => [] }

opaque predicate SSafeNat(v: Opt) { match v case Some(JNum(r)) => r >= 0.0 && r == r.Floor as real && r.Floor <= 9007199254740991 case _ => false }

opaque function SNowOf(pp: Opt): int { match SIn(pp, U("now_unix")) case Some(JNum(r)) => r.Floor case _ => 0 }

opaque function SKeys(ps: seq<(seq<int>, J)>): seq<seq<int>> decreases |ps| { if ps == [] then [] else [ps[0].0] + SKeys(ps[1..]) }

opaque function SVal(s: seq<int>): int decreases |s| { if s == [] then 0 else SVal(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) }

opaque function SNum(n: nat): seq<int> decreases n { if n <= 9 then [48 + n] else SNum(n / 10) + [48 + n % 10] }

opaque function SSumF(rs: seq<Row>, f: Row -> int): int decreases |rs| { if rs == [] then 0 else f(rs[0]) + SSumF(rs[1..], f) }

opaque function SClsN(rs: seq<Row>, c: seq<int>): int { SSumF(rs, (r: Row) => if r.cls == c then 1 else 0) }

opaque function SClsSum(rs: seq<Row>, c: seq<int>): int { SSumF(rs, (r: Row) => if r.cls == c then SVal(r.e.value) else 0) }

opaque predicate SDup(r: Row) { r.discs == [U("DUPLICATE_NONCE_LEDGER")] }

opaque predicate SConflict(r: Row) { r.discs == [U("EVENT_CONFLICT")] }

opaque predicate SClockBlocked(r: Row) { r.cls == U("not_evaluated") && !SDup(r) && !SConflict(r) }

const SCLASSES: set<seq<int>> := {U("settled"), U("canceled"), U("expired_unspent"), U("outstanding"), U("not_yet_valid"), U("not_evaluated")}

const SCODES: set<seq<int>> := {U("NOT_AN_OBJECT"), U("UNKNOWN_FIELD"), U("BAD_CLOCK"), U("NOT_AN_ARRAY"), U("BOUND_EXCEEDED"), U("BAD_ADDRESS"), U("BAD_NONCE"), U("BAD_AMOUNT"), U("BAD_CHAIN_ID"), U("BAD_STATUS"), U("BAD_TEXT")}

const SDISCS: set<seq<int>> := {U("DUPLICATE_EVENT_ROW"), U("EVENT_WITHOUT_LEDGER_ENTRY"), U("AMBIGUOUS_EVENT_SCOPE"), U("DUPLICATE_NONCE_LEDGER"), U("EVENT_CONFLICT"),
  U("LEDGER_SAYS_SIGNED_EVENTS_SETTLED"), U("LEDGER_SAYS_CANCELED_EVENTS_SETTLED"), U("LEDGER_SAYS_SIGNED_EVENTS_CANCELED"), U("LEDGER_SAYS_SETTLED_EVENTS_CANCELED")}

// The class a signed entry with no events takes on the caller clock, by value.
opaque function SClockClass(e: Entry, now: int): seq<int> {
  if SVal(e.after) >= now then U("not_yet_valid") else if SVal(e.before) > now then U("outstanding") else U("expired_unspent")
}

opaque function SKeysOf(pp: Opt): seq<seq<int>> { match pp case Some(JObj(ps)) => SKeys(ps) case _ => [] }

const STOPKEYS: set<seq<int>> := {U("ledger"), U("used_events"), U("canceled_events"), U("now_unix")}

opaque function SNumI(n: int): seq<int> { if n < 0 then [45] + SNum(-n) else SNum(n) }

opaque predicate SMatch(ev: Event, e: Entry) { e.from == ev.auth && e.nonce == ev.nonce && (ev.token == NoText || ev.token == AText(e.token)) && (ev.chain == NoText || ev.chain == AText(e.chain)) }

opaque predicate SApp(evs: seq<Event>, l: seq<Entry>, i: int) {
  0 <= i < |evs| && (forall j :: 0 <= j < i ==> evs[j] != evs[i]) && (exists k :: 0 <= k < |l| && SMatch(evs[i], l[k]))
  && (forall a, b :: 0 <= a < |l| && 0 <= b < |l| && SMatch(evs[i], l[a]) && SMatch(evs[i], l[b]) ==> l[a].token == l[b].token && l[a].chain == l[b].chain)
}

opaque predicate SNew(evs: seq<Event>, l: seq<Entry>, i: int) {
  0 <= i < |evs| && SApp(evs, l, i) && exists k :: 0 <= k < |l| && SMatch(evs[i], l[k]) && forall j :: 0 <= j < i && SApp(evs, l, j) ==> !SMatch(evs[j], l[k])
}

opaque function SAppTo(evs: seq<Event>, l: seq<Entry>, n: nat): int decreases n { if n == 0 then 0 else SAppTo(evs, l, n - 1) + (if SNew(evs, l, n - 1) then 1 else 0) }

opaque function SApplied(evs: seq<Event>, l: seq<Entry>): int { SAppTo(evs, l, |evs|) }

// ---- Lemmas tying the model's functions to the specification helpers ----

lemma FindSame(ps: seq<(seq<int>, J)>, key: seq<int>)
  ensures SFind(ps, key) == LookupPairs(ps, key)
  decreases |ps|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if |ps| > 0 && ps[0].0 != key { FindSame(ps[1..], key); }
}

lemma InSame(x: Opt, key: seq<int>)
  ensures SIn(x, key) == Get(x, key)
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if x.Some? && x.v.JObj? { FindSame(x.v.o, key); }
}

lemma KeysSame(ps: seq<(seq<int>, J)>, allowed: seq<seq<int>>, i: nat)
  requires i <= |ps|
  ensures (exists k :: i <= k < |SKeys(ps)| && k < 64 && SKeys(ps)[k] !in allowed) ==> UnknownKeys(ps, allowed, i) != []
  ensures |SKeys(ps)| == |ps| && forall k :: 0 <= k < |ps| ==> SKeys(ps)[k] == ps[k].0
  decreases |ps| - i
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  KeysShape(ps);
  if i < |ps| && i < 64 { KeysSame(ps, allowed, i + 1); }
}

lemma KeysShape(ps: seq<(seq<int>, J)>)
  ensures |SKeys(ps)| == |ps| && forall k :: 0 <= k < |ps| ==> SKeys(ps)[k] == ps[k].0
  decreases |ps|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if ps != [] { KeysShape(ps[1..]); }
}

lemma UnknownNonEmpty(ks: seq<seq<int>>, at: seq<int>)
  ensures |UnknownRefusals(ks, at)| == |ks|
  ensures forall r :: r in UnknownRefusals(ks, at) ==> r.code == U("UNKNOWN_FIELD")
  decreases |ks|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if ks != [] { UnknownNonEmpty(ks[1..], at); }
}

lemma EntryCodes(e: Opt, at: seq<int>)
  requires IsObj(e)
  ensures forall r :: r in LedgerEntryRefusals(e, at) ==> r.code in SCODES
  ensures LedgerEntryRefusals(e, at) == [] ==> (ToU256(Get(e, U("validAfter"))).AText? && ToU256(Get(e, U("validBefore"))).AText? && ToU256(Get(e, U("value"))).AText?
    && Get(e, U("status")).Some? && Get(e, U("status")).v.JStr? && Get(e, U("status")).v.s in STATUSES)
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  UnknownNonEmpty(UnknownKeys(e.v.o, LEDGER_KEYS, 0), at + U("."));
}

lemma EventCodes(e: Opt, at: seq<int>)
  requires IsObj(e)
  ensures forall r :: r in EventRefusals(e, at) ==> r.code in SCODES
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  UnknownNonEmpty(UnknownKeys(e.v.o, EVENT_KEYS, 0), at + U("."));
}

predicate EntryOk(j: J) {
  j.JObj? && ToU256(Get(Some(j), U("validAfter"))).AText? && ToU256(Get(Some(j), U("validBefore"))).AText? && ToU256(Get(Some(j), U("value"))).AText?
    && Get(Some(j), U("status")).Some? && Get(Some(j), U("status")).v.JStr? && Get(Some(j), U("status")).v.s in STATUSES
}

lemma LedgerCodes(a: seq<J>, i: nat)
  ensures forall r :: r in LedgerRefusals(a, i) ==> r.code in SCODES
  ensures LedgerRefusals(a, i) == [] ==> forall k :: i <= k < |a| && k < 256 ==> EntryOk(a[k])
  decreases |a| - i
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if i < |a| && i < 256 {
    var at := U("ledger[") + IntStr(i) + U("]");
    if a[i].JObj? { EntryCodes(Some(a[i]), at); }
    LedgerCodes(a, i + 1);
  }
}

lemma EventsCodes(a: seq<J>, i: nat, name: seq<int>)
  ensures forall r :: r in EventsRefusals(a, i, name) ==> r.code in SCODES
  decreases |a| - i
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if i < |a| && i < 256 {
    var at := name + U("[") + IntStr(i) + U("]");
    if a[i].JObj? { EventCodes(Some(a[i]), at); }
    EventsCodes(a, i + 1, name);
  }
}

lemma ValidateFacts(pp: Opt)
  ensures forall r :: r in Validate(pp) ==> r.code in SCODES
  ensures !SObj(pp) ==> Validate(pp) == [Refusal(U("NOT_AN_OBJECT"), U("policy_parameters"), U("policy_parameters must be an object"))]
  ensures SObj(pp) && (exists k :: 0 <= k < |SKeysOf(pp)| && k < 64 && SKeysOf(pp)[k] !in STOPKEYS) ==> Validate(pp) != []
  ensures SObj(pp) && SGiven(SIn(pp, U("now_unix"))) && !SSafeNat(SIn(pp, U("now_unix"))) ==> Refusal(U("BAD_CLOCK"), U("now_unix"), U("now_unix must be a non-negative integer epoch second")) in Validate(pp)
  ensures SObj(pp) && SIn(pp, U("ledger")).Some? && SGiven(SIn(pp, U("ledger"))) && !SIn(pp, U("ledger")).v.JArr? ==> Refusal(U("NOT_AN_ARRAY"), U("ledger"), U("ledger must be an array when present")) in Validate(pp)
  ensures Validate(pp) == [] ==> SObj(pp) && (!SGiven(SIn(pp, U("ledger"))) || (SIn(pp, U("ledger")).Some? && SIn(pp, U("ledger")).v.JArr? && |SIn(pp, U("ledger")).v.a| <= 256 && forall k :: 0 <= k < |SIn(pp, U("ledger")).v.a| ==> EntryOk(SIn(pp, U("ledger")).v.a[k])))
  ensures Validate(pp) == [] ==> (!SGiven(SIn(pp, U("used_events"))) || (SIn(pp, U("used_events")).Some? && SIn(pp, U("used_events")).v.JArr?)) && (!SGiven(SIn(pp, U("canceled_events"))) || (SIn(pp, U("canceled_events")).Some? && SIn(pp, U("canceled_events")).v.JArr?))
  ensures Validate(pp) == [] ==> (!SGiven(SIn(pp, U("now_unix"))) || SSafeNat(SIn(pp, U("now_unix"))))
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  InSame(pp, U("now_unix")); InSame(pp, U("ledger")); InSame(pp, U("used_events")); InSame(pp, U("canceled_events"));
  assert STOPKEYS == set k | k in TOP_KEYS;
  if IsObj(pp) {
    KeysSame(pp.v.o, TOP_KEYS, 0);
    UnknownNonEmpty(UnknownKeys(pp.v.o, TOP_KEYS, 0), []);
    var lv := Get(pp, U("ledger")); var uv := Get(pp, U("used_events")); var cv := Get(pp, U("canceled_events"));
    if Given(lv) && lv.v.JArr? { LedgerCodes(lv.v.a, 0); }
    if Given(uv) && uv.v.JArr? { EventsCodes(uv.v.a, 0, U("used_events")); }
    if Given(cv) && cv.v.JArr? { EventsCodes(cv.v.a, 0, U("canceled_events")); }
  }
}

lemma SumCat(a: seq<Row>, b: seq<Row>, f: Row -> int)
  ensures SSumF(a + b, f) == SSumF(a, f) + SSumF(b, f)
  decreases |a|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if a != [] { assert (a + b)[1..] == a[1..] + b; assert (a + b)[0] == a[0]; SumCat(a[1..], b, f); }
  else { assert a + b == b; }
}

lemma One(x: Row, f: Row -> int) ensures SSumF([x], f) == f(x) { reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI();  assert [x][1..] == []; }

lemma InsertFacts(xs: seq<Row>, x: Row, f: Row -> int)
  ensures multiset(InsertRow(xs, x)) == multiset(xs) + multiset{x}
  ensures SSumF(InsertRow(xs, x), f) == SSumF(xs, f) + f(x)
  decreases |xs|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if xs == [] { One(x, f); } else {
    var n := |xs|;
    assert xs == xs[..n - 1] + [xs[n - 1]];
    One(xs[n - 1], f); One(x, f);
    if EntryCmp(x.e, xs[n - 1].e, false) < 0 {
      InsertFacts(xs[..n - 1], x, f);
      SumCat(InsertRow(xs[..n - 1], x), [xs[n - 1]], f);
      SumCat(xs[..n - 1], [xs[n - 1]], f);
    } else {
      SumCat(xs, [x], f);
    }
  }
}

lemma SortFacts(rs: seq<Row>, f: Row -> int)
  ensures multiset(SortRows(rs)) == multiset(rs) && |SortRows(rs)| == |rs|
  ensures SSumF(SortRows(rs), f) == SSumF(rs, f)
  decreases |rs|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if rs != [] {
    var n := |rs|;
    SortFacts(rs[..n - 1], f);
    InsertFacts(SortRows(rs[..n - 1]), rs[n - 1], f);
    assert rs == rs[..n - 1] + [rs[n - 1]];
    SumCat(rs[..n - 1], [rs[n - 1]], f);
    One(rs[n - 1], f);
    assert |SortRows(rs)| == |multiset(SortRows(rs))|;
  }
}

lemma DiscSortFacts(ds: seq<Disc>)
  ensures multiset(SortDiscs(ds)) == multiset(ds) && |SortDiscs(ds)| == |ds|
  decreases |ds|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if ds != [] {
    var n := |ds|;
    DiscSortFacts(ds[..n - 1]);
    DiscInsert(SortDiscs(ds[..n - 1]), ds[n - 1]);
    assert ds == ds[..n - 1] + [ds[n - 1]];
    assert |SortDiscs(ds)| == |multiset(SortDiscs(ds))|;
  }
}

lemma DiscInsert(xs: seq<Disc>, x: Disc)
  ensures multiset(InsertDisc(xs, x)) == multiset(xs) + multiset{x}
  decreases |xs|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if xs != [] {
    var n := |xs|;
    assert xs == xs[..n - 1] + [xs[n - 1]];
    if DiscCmp(x, xs[n - 1]) < 0 { DiscInsert(xs[..n - 1], x); }
  }
}

lemma DigitsSame(s: seq<int>)
  ensures SVal(s) == Digits(s)
  decreases |s|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if s != [] { DigitsSame(s[..|s| - 1]); }
}

lemma CountSame(rs: seq<Row>, c: seq<int>)
  ensures CountCls(rs, c) == SClsN(rs, c)
  ensures SumCls(rs, c) == SClsSum(rs, c)
  ensures CountWhere(rs, true) == SSumF(rs, (r: Row) => if SDup(r) then 1 else 0)
  ensures CountWhere(rs, false) == SSumF(rs, (r: Row) => if SConflict(r) then 1 else 0)
  ensures SumConflict(rs) == SSumF(rs, (r: Row) => if SConflict(r) then SVal(r.e.value) else 0)
  decreases |rs|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if rs != [] { CountSame(rs[1..], c); DigitsSame(rs[0].e.value); }
}

lemma SumNonneg(rs: seq<Row>, f: Row -> int)
  requires forall r :: r in rs ==> f(r) >= 0
  ensures SSumF(rs, f) >= 0
  decreases |rs|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if rs != [] { SumNonneg(rs[1..], f); }
}

// A decimal text with no leading zeros, as ToU256 and IntStr give.
predicate Canon(s: seq<int>) { |s| >= 1 && (forall i :: 0 <= i < |s| ==> IsDec(s[i])) && (|s| > 1 ==> s[0] != '0' as int) }

lemma StripCanon(s: seq<int>)
  requires |s| >= 1 && forall i :: 0 <= i < |s| ==> IsDec(s[i])
  ensures Canon(StripZeros(s)) && Digits(StripZeros(s)) == Digits(s)
  decreases |s|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if |s| > 1 && s[0] == '0' as int {
    StripCanon(s[1..]);
    DigitsFront(s);
  }
}

lemma IntCanon(n: nat)
  ensures Canon(IntStr(n)) && Digits(IntStr(n)) == n
  decreases n
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if n >= 10 {
    IntCanon(n / 10);
    var a := IntStr(n / 10);
    assert IntStr(n) == a + ['0' as int + n % 10];
    assert (a + ['0' as int + n % 10])[..|a|] == a;
  }
}

function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }

lemma Dist(a: int, b: int, c: int) ensures (a + b) * c == a * c + b * c { reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); }

lemma Assoc(a: int, b: int, c: int) ensures a * b * c == a * (c * b) { reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); }

lemma DigitsFront(s: seq<int>)
  requires |s| >= 1
  ensures Digits(s) == (s[0] - '0' as int) * Pow10(|s| - 1) + Digits(s[1..])
  decreases |s|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if |s| > 1 {
    var n := |s|;
    var init := s[..n - 1];
    DigitsFront(init);
    assert init[1..] == s[1..][..n - 2];
    assert init[0] == s[0];
    var d0 := s[0] - '0' as int; var dl := s[n - 1] - '0' as int;
    var x := Digits(init[1..]);
    assert Digits(init) == d0 * Pow10(n - 2) + x;
    assert Digits(s) == Digits(init) * 10 + dl;
    assert Digits(s[1..]) == Digits(s[1..][..n - 2]) * 10 + s[1..][n - 2] - '0' as int;
    assert s[1..][n - 2] == s[n - 1];
    assert Digits(s[1..]) == x * 10 + dl;
    assert Pow10(n - 1) == 10 * Pow10(n - 2);
    var p := Pow10(n - 2);
    Dist(d0 * p, x, 10);
    assert d0 * p * 10 == d0 * (10 * p) by { Assoc(d0, p, 10); }
  } else {
    assert s[1..] == [];
  }
}

lemma DigitsBound(s: seq<int>)
  requires forall i :: 0 <= i < |s| ==> IsDec(s[i])
  ensures 0 <= Digits(s) < Pow10(|s|)
  decreases |s|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if s != [] { DigitsBound(s[..|s| - 1]); }
}

lemma CanonLow(s: seq<int>)
  requires Canon(s) && |s| > 1
  ensures Digits(s) >= Pow10(|s| - 1)
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  DigitsFront(s); DigitsBound(s[1..]);
  assert s[0] - '0' as int >= 1;
}

lemma PowMono(a: nat, b: nat) requires a <= b ensures Pow10(a) <= Pow10(b) decreases b { reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI();  if a < b { PowMono(a, b - 1); } }

lemma LexNum(a: seq<int>, b: seq<int>)
  requires |a| == |b| && (forall i :: 0 <= i < |a| ==> IsDec(a[i])) && (forall i :: 0 <= i < |b| ==> IsDec(b[i]))
  ensures (CmpText(a, b) < 0 <==> Digits(a) < Digits(b)) && (CmpText(a, b) == 0 <==> a == b) && (CmpText(a, b) > 0 <==> Digits(a) > Digits(b))
  decreases |a|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if |a| > 0 {
    DigitsFront(a); DigitsFront(b);
    DigitsBound(a[1..]); DigitsBound(b[1..]);
    var p := Pow10(|a| - 1);
    var da := a[0] - '0' as int; var db := b[0] - '0' as int;
    if a[0] < b[0] {
      assert da * p + Digits(a[1..]) < (da + 1) * p;
      assert (da + 1) * p <= db * p by { MulLe(da + 1, db, p); }
    } else if a[0] > b[0] {
      assert db * p + Digits(b[1..]) < (db + 1) * p;
      assert (db + 1) * p <= da * p by { MulLe(db + 1, da, p); }
    } else {
      LexNum(a[1..], b[1..]);
      if a[1..] == b[1..] { assert a == [a[0]] + a[1..] && b == [b[0]] + b[1..]; }
      if a == b { assert a[1..] == b[1..]; }
    }
  }
}

lemma MulLe(x: int, y: int, p: nat) requires x <= y ensures x * p <= y * p { reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); }

lemma DecNum(a: seq<int>, b: seq<int>)
  requires Canon(a) && Canon(b)
  ensures CmpDec(a, b) >= 0 <==> Digits(a) >= Digits(b)
  ensures CmpDec(a, b) > 0 <==> Digits(a) > Digits(b)
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if |a| < |b| {
    DigitsBound(a); CanonLow(b); PowMono(|a|, |b| - 1);
  } else if |a| > |b| {
    DigitsBound(b); CanonLow(a); PowMono(|b|, |a| - 1);
  } else {
    LexNum(a, b);
  }
}

lemma U256Canon(v: Opt)
  ensures ToU256(v).AText? ==> Canon(ToU256(v).t)
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if v.Some? && v.v.JNum? && SafeNat(v) { IntCanon(v.v.r.Floor); }
  else if v.Some? && v.v.JStr? && |v.v.s| > 0 && (forall i :: 0 <= i < |v.v.s| ==> IsDec(v.v.s[i])) { StripCanon(v.v.s); }
}

predicate EntryValid(e: Entry) { Canon(e.after) && Canon(e.before) && Canon(e.value) && e.status in STATUSES }

lemma EntriesShape(a: seq<J>)
  ensures |Entries(a)| == |a| && forall k :: 0 <= k < |a| ==> Entries(a)[k] == EntryOf(Some(a[k]))
  decreases |a|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if a != [] { EntriesShape(a[1..]); }
}

lemma EventsShape(a: seq<J>)
  ensures |Events(a)| == |a|
  decreases |a|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if a != [] { EventsShape(a[1..]); }
}

lemma EntryValidOf(j: J)
  requires EntryOk(j)
  ensures EntryValid(EntryOf(Some(j)))
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  U256Canon(Get(Some(j), U("validAfter"))); U256Canon(Get(Some(j), U("validBefore"))); U256Canon(Get(Some(j), U("value")));
}

lemma LedgerValid(pp: Opt)
  requires Validate(pp) == []
  ensures forall e :: e in LedgerOf(pp) ==> EntryValid(e)
  ensures |LedgerOf(pp)| == |SArr(SIn(pp, U("ledger")))| && |UsedOf(pp)| == |SArr(SIn(pp, U("used_events")))| && |CanceledOf(pp)| == |SArr(SIn(pp, U("canceled_events")))|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  ValidateFacts(pp);
  InSame(pp, U("ledger")); InSame(pp, U("used_events")); InSame(pp, U("canceled_events"));
  var lv := Get(pp, U("ledger"));
  if lv.Some? && lv.v.JArr? {
    EntriesShape(lv.v.a);
    forall e | e in LedgerOf(pp) ensures EntryValid(e) {
      var k :| 0 <= k < |lv.v.a| && Entries(lv.v.a)[k] == e;
      EntryValidOf(lv.v.a[k]);
    }
  }
  var uv := Get(pp, U("used_events")); var cv := Get(pp, U("canceled_events"));
  if uv.Some? && uv.v.JArr? { EventsShape(uv.v.a); }
  if cv.Some? && cv.v.JArr? { EventsShape(cv.v.a); }
}

lemma RowsShape(l: seq<Entry>, i: nat, uh: seq<bool>, ch: seq<bool>, now: MText)
  requires |uh| == |l| && |ch| == |l| && i <= |l|
  ensures |Rows(l, i, uh, ch, now)| == |l| - i
  ensures forall k :: i <= k < |l| ==> Rows(l, i, uh, ch, now)[k - i] == (var c := Classify(l, k, uh[k], ch[k], now); Row(l[k], c.0, uh[k], ch[k], c.1, c.2))
  decreases |l| - i
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if i < |l| { RowsShape(l, i + 1, uh, ch, now); }
}

// What each row says, from its own fields and the clock.
predicate RowSpec(r: Row, now: MText) {
  r.cls in SCLASSES && (r.cls != U("not_evaluated") ==> r.because == NoText)
  && (SDup(r) ==> r.cls == U("not_evaluated") && r.because == AText(U("another ledger entry with the same authorizer, token, chain and nonce sorts first and is the only one counted")))
  && (!SDup(r) && r.used && r.canceled ==> r.cls == U("not_evaluated") && r.discs == [U("EVENT_CONFLICT")])
  && (!SDup(r) && r.used && !r.canceled ==> r.cls == U("settled") && r.discs == (if r.e.status == U("signed") then [U("LEDGER_SAYS_SIGNED_EVENTS_SETTLED")] else if r.e.status == U("canceled") then [U("LEDGER_SAYS_CANCELED_EVENTS_SETTLED")] else []))
  && (!SDup(r) && r.canceled && !r.used ==> r.cls == U("canceled") && r.discs == (if r.e.status == U("signed") then [U("LEDGER_SAYS_SIGNED_EVENTS_CANCELED")] else if r.e.status == U("settled") then [U("LEDGER_SAYS_SETTLED_EVENTS_CANCELED")] else []))
  && (!SDup(r) && !r.used && !r.canceled ==> r.discs == [] && (r.e.status == U("settled") ==> r.cls == U("settled")) && (r.e.status == U("canceled") ==> r.cls == U("canceled")))
  && (!SDup(r) && !r.used && !r.canceled && r.e.status == U("signed") && now.AText? ==> r.cls == SClockClass(r.e, SVal(now.t)))
  && (!SDup(r) && !r.used && !r.canceled && r.e.status == U("signed") && now.NoText? ==> r.cls == U("not_evaluated") && r.because == AText(U("caller clock absent: a signed entry cannot be split between outstanding and expired-unspent")))
}

lemma ClassifySpec(l: seq<Entry>, k: int, uh: bool, ch: bool, now: MText)
  requires 0 <= k < |l| && EntryValid(l[k]) && (now.AText? ==> Canon(now.t))
  ensures var c := Classify(l, k, uh, ch, now); RowSpec(Row(l[k], c.0, uh, ch, c.1, c.2), now)
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  var e := l[k];
  assert U("signed") != U("settled") && U("signed") != U("canceled") && U("settled") != U("canceled") by { assert U("signed")[1] != U("settled")[1]; assert U("signed")[0] != U("canceled")[0]; assert U("settled")[0] != U("canceled")[0]; }
  assert U("DUPLICATE_NONCE_LEDGER") != U("EVENT_CONFLICT") by { assert U("DUPLICATE_NONCE_LEDGER")[0] != U("EVENT_CONFLICT")[0]; }
  assert [U("EVENT_CONFLICT")] != [U("DUPLICATE_NONCE_LEDGER")];
  assert forall x: seq<int> :: x in [U("LEDGER_SAYS_SIGNED_EVENTS_SETTLED"), U("LEDGER_SAYS_CANCELED_EVENTS_SETTLED"), U("LEDGER_SAYS_SIGNED_EVENTS_CANCELED"), U("LEDGER_SAYS_SETTLED_EVENTS_CANCELED")] ==> x != U("DUPLICATE_NONCE_LEDGER") by {
    assert U("LEDGER_SAYS_SIGNED_EVENTS_SETTLED")[0] != U("DUPLICATE_NONCE_LEDGER")[0];
    assert U("LEDGER_SAYS_CANCELED_EVENTS_SETTLED")[0] != U("DUPLICATE_NONCE_LEDGER")[0];
    assert U("LEDGER_SAYS_SIGNED_EVENTS_CANCELED")[0] != U("DUPLICATE_NONCE_LEDGER")[0];
    assert U("LEDGER_SAYS_SETTLED_EVENTS_CANCELED")[0] != U("DUPLICATE_NONCE_LEDGER")[0];
  }
  if now.AText? {
    DecNum(e.after, now.t); DecNum(e.before, now.t);
    DigitsSame(e.after); DigitsSame(e.before); DigitsSame(now.t);
  }
}

lemma RowsSpec(pp: Opt)
  requires Validate(pp) == []
  ensures forall r :: r in RowsOf(pp) ==> RowSpec(r, ClockOf(pp))
  ensures |RowsOf(pp)| == |LedgerOf(pp)|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  LedgerValid(pp);
  var l := LedgerOf(pp);
  var uh := HitsOf(UA(pp), |l|); var ch := HitsOf(CA(pp), |l|);
  var now := ClockOf(pp);
  var nowv := Get(pp, U("now_unix"));
  if SafeNat(nowv) { IntCanon(nowv.v.r.Floor); }
  RowsShape(l, 0, uh, ch, now);
  forall r | r in RowsOf(pp) ensures RowSpec(r, now) {
    var k :| 0 <= k < |l| && RowsOf(pp)[k] == r;
    assert l[k] in l;
    ClassifySpec(l, k, uh[k], ch[k], now);
  }
}

lemma SetHitsLen(h: seq<bool>, ms: seq<int>) ensures |SetHits(h, ms)| == |h| { reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); }

lemma ApplyFacts(evs: seq<Event>, i: nat, l: seq<Entry>, name: seq<int>, acc: Apply)
  requires i <= |evs|
  ensures var r := ApplyList(evs, i, l, name, acc); |r.hits| == |acc.hits| && acc.applied <= r.applied <= acc.applied + |evs| - i
  ensures var r := ApplyList(evs, i, l, name, acc); |r.discs| >= |acc.discs| && r.discs[..|acc.discs|] == acc.discs && forall k :: |acc.discs| <= k < |r.discs| ==> r.discs[k].code in SDISCS && r.discs[k].status == NoText
  decreases |evs| - i
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if i < |evs| {
    var ev := evs[i];
    var ms := MatchIdx(ev, l, 0);
    var acc2 := acc.(seen := acc.seen + [ev]);
    var d1 := Disc(U("DUPLICATE_EVENT_ROW"), ev.auth, ev.nonce, ev.token, ev.chain, NoText, U("the same ") + name + U(" row is pasted more than once; only the first row is applied"));
    var d2 := Disc(U("EVENT_WITHOUT_LEDGER_ENTRY"), ev.auth, ev.nonce, ev.token, ev.chain, NoText, name + U(" row matches no ledger entry with this authorizer and nonce"));
    var d3 := Disc(U("AMBIGUOUS_EVENT_SCOPE"), ev.auth, ev.nonce, ev.token, ev.chain, NoText, U("event row without a declared token or chain scope matches ledger entries spanning more than one token and chain pair, so it is applied to none of them"));
    var nxt := if ev in acc.seen then acc.(discs := acc.discs + [d1])
      else if |ms| == 0 then acc2.(discs := acc2.discs + [d2])
      else if !OnePair(l, ms) then acc2.(discs := acc2.discs + [d3])
      else acc2.(hits := SetHits(acc2.hits, ms), applied := acc2.applied + (if Fresh(acc2.hits, ms) then 1 else 0));
    SetHitsLen(acc2.hits, ms);
    assert ApplyList(evs, i, l, name, acc) == ApplyList(evs, i + 1, l, name, nxt);
    ApplyFacts(evs, i + 1, l, name, nxt);
    var r := ApplyList(evs, i, l, name, acc);
    assert r.discs[..|nxt.discs|] == nxt.discs;
    assert r.discs[..|acc.discs|] == nxt.discs[..|acc.discs|];
  }
}

ghost predicate AInv(evs: seq<Event>, i: nat, l: seq<Entry>, acc: Apply) {
  i <= |evs| && |acc.hits| == |l|
  && (forall e :: e in acc.seen <==> exists j :: 0 <= j < i && evs[j] == e)
  && (forall k :: 0 <= k < |l| ==> (acc.hits[k] <==> exists j :: 0 <= j < i && SApp(evs, l, j) && SMatch(evs[j], l[k])))
  && acc.applied == SAppTo(evs, l, i)
}

lemma MatchIdxFacts(ev: Event, l: seq<Entry>, i: nat)
  ensures forall k :: k in MatchIdx(ev, l, i) <==> i <= k < |l| && SMatch(ev, l[k])
  decreases |l| - i
{
  reveal SMatch();
  if i < |l| { MatchIdxFacts(ev, l, i + 1); }
}

lemma OnePairSpec(l: seq<Entry>, ms: seq<int>, ev: Event)
  requires forall k :: k in ms <==> 0 <= k < |l| && SMatch(ev, l[k])
  ensures OnePair(l, ms) <==> forall a, b :: 0 <= a < |l| && 0 <= b < |l| && SMatch(ev, l[a]) && SMatch(ev, l[b]) ==> l[a].token == l[b].token && l[a].chain == l[b].chain
{
  if OnePair(l, ms) {
    forall a, b | 0 <= a < |l| && 0 <= b < |l| && SMatch(ev, l[a]) && SMatch(ev, l[b]) ensures l[a].token == l[b].token && l[a].chain == l[b].chain {
      assert a in ms && b in ms;
      var ia :| 0 <= ia < |ms| && ms[ia] == a; var ib :| 0 <= ib < |ms| && ms[ib] == b;
    }
  } else {
    var ia, ib :| 0 <= ia < |ms| && 0 <= ib < |ms| && 0 <= ms[ia] < |l| && 0 <= ms[ib] < |l| && !(l[ms[ia]].token == l[ms[ib]].token && l[ms[ia]].chain == l[ms[ib]].chain);
    assert ms[ia] in ms && ms[ib] in ms;
  }
}

lemma ApplyCount(evs: seq<Event>, i: nat, l: seq<Entry>, name: seq<int>, acc: Apply)
  requires AInv(evs, i, l, acc)
  ensures ApplyList(evs, i, l, name, acc).applied == SAppTo(evs, l, |evs|)
  decreases |evs| - i
{
  if i < |evs| {
    var ev := evs[i];
    var ms := MatchIdx(ev, l, 0);
    MatchIdxFacts(ev, l, 0);
    var acc2 := acc.(seen := acc.seen + [ev]);
    var d1 := Disc(U("DUPLICATE_EVENT_ROW"), ev.auth, ev.nonce, ev.token, ev.chain, NoText, U("the same ") + name + U(" row is pasted more than once; only the first row is applied"));
    var d2 := Disc(U("EVENT_WITHOUT_LEDGER_ENTRY"), ev.auth, ev.nonce, ev.token, ev.chain, NoText, name + U(" row matches no ledger entry with this authorizer and nonce"));
    var d3 := Disc(U("AMBIGUOUS_EVENT_SCOPE"), ev.auth, ev.nonce, ev.token, ev.chain, NoText, U("event row without a declared token or chain scope matches ledger entries spanning more than one token and chain pair, so it is applied to none of them"));
    var nxt := if ev in acc.seen then acc.(discs := acc.discs + [d1])
      else if |ms| == 0 then acc2.(discs := acc2.discs + [d2])
      else if !OnePair(l, ms) then acc2.(discs := acc2.discs + [d3])
      else acc2.(hits := SetHits(acc2.hits, ms), applied := acc2.applied + (if Fresh(acc2.hits, ms) then 1 else 0));
    assert ApplyList(evs, i, l, name, acc) == ApplyList(evs, i + 1, l, name, nxt);
    assert SAppTo(evs, l, i + 1) == SAppTo(evs, l, i) + (if SNew(evs, l, i) then 1 else 0) by { reveal SAppTo(); }
    OnePairSpec(l, ms, ev);
    if ev in acc.seen {
      assert !SApp(evs, l, i) by { reveal SApp(); }
      assert !SNew(evs, l, i) by { reveal SNew(); }
    } else if |ms| == 0 {
      assert !SApp(evs, l, i) by { reveal SApp(); assert forall k :: 0 <= k < |l| ==> !SMatch(ev, l[k]); }
      assert !SNew(evs, l, i) by { reveal SNew(); }
    } else if !OnePair(l, ms) {
      assert !SApp(evs, l, i) by { reveal SApp(); }
      assert !SNew(evs, l, i) by { reveal SNew(); }
    } else {
      assert ms[0] in ms;
      assert SApp(evs, l, i) by { reveal SApp(); assert 0 <= ms[0] < |l| && SMatch(ev, l[ms[0]]); }
      SetHitsLen(acc2.hits, ms);
      assert Fresh(acc2.hits, ms) <==> SNew(evs, l, i) by { reveal SNew(); }
      forall k | 0 <= k < |l| ensures nxt.hits[k] <==> exists j :: 0 <= j < i + 1 && SApp(evs, l, j) && SMatch(evs[j], l[k]) {
        if SMatch(ev, l[k]) { assert k in ms; }
      }
    }
    assert AInv(evs, i + 1, l, nxt);
    ApplyCount(evs, i + 1, l, name, nxt);
  }
}

lemma AppliedSpec(pp: Opt)
  ensures var o := Compute(pp); Validate(pp) == [] ==> o.used_applied == SApplied(Events(SArr(SIn(pp, U("used_events")))), Entries(SArr(SIn(pp, U("ledger"))))) && o.canceled_applied == SApplied(Events(SArr(SIn(pp, U("canceled_events")))), Entries(SArr(SIn(pp, U("ledger")))))
{
  reveal Compute(), SArr(), SApplied();
  InSame(pp, U("used_events")); InSame(pp, U("canceled_events")); InSame(pp, U("ledger"));
  var l := LedgerOf(pp);
  assert l == Entries(SArr(SIn(pp, U("ledger"))));
  assert UsedOf(pp) == Events(SArr(SIn(pp, U("used_events"))));
  assert CanceledOf(pp) == Events(SArr(SIn(pp, U("canceled_events"))));
  assert SAppTo(UsedOf(pp), l, 0) == 0 by { reveal SAppTo(); }
  assert SAppTo(CanceledOf(pp), l, 0) == 0 by { reveal SAppTo(); }
  ApplyCount(UsedOf(pp), 0, l, U("AuthorizationUsed"), Apply(seq(|l|, k => false), 0, [], []));
  ApplyCount(CanceledOf(pp), 0, l, U("AuthorizationCanceled"), Apply(seq(|l|, k => false), 0, UA(pp).discs, []));
}

lemma EntryDiscsFacts(e: Entry, cls: seq<int>, ds: seq<seq<int>>)
  requires forall d :: d in ds ==> d in SDISCS
  ensures |EntryDiscs(e, cls, ds)| == |ds| && forall d :: d in EntryDiscs(e, cls, ds) ==> d.code in SDISCS && d.status.AText?
  decreases |ds|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if ds != [] { EntryDiscsFacts(e, cls, ds[1..]); }
}

predicate DiscsOk(r: Row) { forall d :: d in r.discs ==> d in SDISCS }

lemma AllDiscsFacts(rs: seq<Row>)
  requires forall r :: r in rs ==> DiscsOk(r)
  ensures |AllDiscs(rs)| == SSumF(rs, (r: Row) => |r.discs|) && forall d :: d in AllDiscs(rs) ==> d.code in SDISCS && d.status.AText?
  decreases |rs|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if rs != [] { assert rs[0] in rs; EntryDiscsFacts(rs[0].e, rs[0].cls, rs[0].discs); AllDiscsFacts(rs[1..]); }
}

lemma ClassifyCodes(l: seq<Entry>, k: int, uh: bool, ch: bool, now: MText)
  requires 0 <= k < |l|
  ensures var c := Classify(l, k, uh, ch, now); forall d :: d in c.1 ==> d in SDISCS
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
}

lemma RowsCodes(pp: Opt)
  ensures forall r :: r in RowsOf(pp) ==> DiscsOk(r)
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  var l := LedgerOf(pp);
  var uh := HitsOf(UA(pp), |l|); var ch := HitsOf(CA(pp), |l|);
  RowsShape(l, 0, uh, ch, ClockOf(pp));
  forall r | r in RowsOf(pp) ensures DiscsOk(r) {
    var k :| 0 <= k < |l| && RowsOf(pp)[k] == r;
    ClassifyCodes(l, k, uh[k], ch[k], ClockOf(pp));
  }
}

lemma ClsTotal(rs: seq<Row>)
  requires forall r :: r in rs ==> r.cls in SCLASSES
  ensures SClsN(rs, U("settled")) + SClsN(rs, U("canceled")) + SClsN(rs, U("expired_unspent")) + SClsN(rs, U("outstanding")) + SClsN(rs, U("not_yet_valid")) + SClsN(rs, U("not_evaluated")) == |rs|
  decreases |rs|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if rs != [] {
    ClsTotal(rs[1..]);
    assert U("settled") != U("canceled") && U("settled") != U("expired_unspent") && U("settled") != U("outstanding") && U("settled") != U("not_yet_valid") && U("settled") != U("not_evaluated") by {
      assert U("settled")[0] != U("canceled")[0] && U("settled")[0] != U("expired_unspent")[0] && U("settled")[0] != U("outstanding")[0] && U("settled")[0] != U("not_yet_valid")[0] && U("settled")[0] != U("not_evaluated")[0]; }
    assert U("canceled") != U("expired_unspent") && U("canceled") != U("outstanding") && U("canceled") != U("not_yet_valid") && U("canceled") != U("not_evaluated") by {
      assert U("canceled")[0] != U("expired_unspent")[0] && U("canceled")[0] != U("outstanding")[0] && U("canceled")[0] != U("not_yet_valid")[0] && U("canceled")[0] != U("not_evaluated")[0]; }
    assert U("expired_unspent") != U("outstanding") && U("expired_unspent") != U("not_yet_valid") && U("expired_unspent") != U("not_evaluated") by {
      assert U("expired_unspent")[0] != U("outstanding")[0] && U("expired_unspent")[0] != U("not_yet_valid")[0] && U("expired_unspent")[0] != U("not_evaluated")[0]; }
    assert U("outstanding") != U("not_yet_valid") && U("outstanding") != U("not_evaluated") by { assert U("outstanding")[0] != U("not_yet_valid")[0]; assert U("outstanding")[0] != U("not_evaluated")[0]; }
    assert U("not_yet_valid") != U("not_evaluated") by { assert U("not_yet_valid")[4] != U("not_evaluated")[4]; }
  }
}

lemma BlockedSame(rs: seq<Row>, sorted: seq<Row>)
  requires multiset(sorted) == multiset(rs)
  ensures ClockBlocked(rs) <==> exists r :: r in sorted && SClockBlocked(r)
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  if ClockBlocked(rs) { var k :| 0 <= k < |rs| && rs[k].cls == U("not_evaluated") && !IsDup(rs[k]) && !IsConflict(rs[k]); assert rs[k] in multiset(rs); assert rs[k] in sorted; }
  if exists r :: r in sorted && SClockBlocked(r) { var r :| r in sorted && SClockBlocked(r); assert r in multiset(sorted); assert r in rs; var k :| 0 <= k < |rs| && rs[k] == r; }
}

lemma PostA(pp: Opt)
  ensures var o := Compute(pp); var rows := RowsOf(pp); Validate(pp) == [] ==>
    o.rows == SortRows(rows) && multiset(o.rows) == multiset(rows) && |o.rows| == |LedgerOf(pp)|
    && o.ledger_n == |SArr(SIn(pp, U("ledger")))| && o.used_n == |SArr(SIn(pp, U("used_events")))| && o.canceled_n == |SArr(SIn(pp, U("canceled_events")))|
    && (forall r :: r in o.rows ==> RowSpec(r, ClockOf(pp)) && DiscsOk(r))
    && (ClockBlocked(rows) <==> exists r :: r in o.rows && SClockBlocked(r))
  ensures (ClockOf(pp).AText? <==> SSafeNat(SIn(pp, U("now_unix")))) && (ClockOf(pp).AText? ==> SVal(ClockOf(pp).t) == SNowOf(pp))
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  reveal Compute();
  var o := Compute(pp); var rows := RowsOf(pp);
  InSame(pp, U("now_unix"));
  var nowv := Get(pp, U("now_unix"));
  if SafeNat(nowv) { IntCanon(nowv.v.r.Floor); DigitsSame(ClockOf(pp).t); }
  if Validate(pp) == [] {
    LedgerValid(pp); RowsSpec(pp); RowsCodes(pp);
    SortFacts(rows, (r: Row) => 0);
    forall r | r in o.rows ensures RowSpec(r, ClockOf(pp)) && DiscsOk(r) { assert r in multiset(o.rows); assert r in rows; }
    BlockedSame(rows, o.rows);
  }
}

lemma PostB(pp: Opt)
  ensures var o := Compute(pp); var rows := RowsOf(pp); Validate(pp) == [] ==>
    o.counts == Counts(SClsN(o.rows, U("settled")), SClsN(o.rows, U("canceled")), SClsN(o.rows, U("expired_unspent")), SClsN(o.rows, U("outstanding")), SClsN(o.rows, U("not_yet_valid")), SClsN(o.rows, U("not_evaluated")))
    && CountCls(rows, U("outstanding")) == SClsN(o.rows, U("outstanding")) && CountCls(rows, U("not_yet_valid")) == SClsN(o.rows, U("not_yet_valid"))
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  reveal Compute();
  var o := Compute(pp); var rows := RowsOf(pp);
  if Validate(pp) == [] {
    SortFacts(rows, (r: Row) => if r.cls == U("settled") then 1 else 0);
    SortFacts(rows, (r: Row) => if r.cls == U("canceled") then 1 else 0);
    SortFacts(rows, (r: Row) => if r.cls == U("expired_unspent") then 1 else 0);
    SortFacts(rows, (r: Row) => if r.cls == U("outstanding") then 1 else 0);
    SortFacts(rows, (r: Row) => if r.cls == U("not_yet_valid") then 1 else 0);
    SortFacts(rows, (r: Row) => if r.cls == U("not_evaluated") then 1 else 0);
    CountSame(rows, U("settled")); CountSame(rows, U("canceled")); CountSame(rows, U("expired_unspent")); CountSame(rows, U("outstanding")); CountSame(rows, U("not_yet_valid")); CountSame(rows, U("not_evaluated"));
  }
}

lemma PostC(pp: Opt)
  ensures var o := Compute(pp); var rows := RowsOf(pp); Validate(pp) == [] ==>
    SumCls(rows, U("outstanding")) == SClsSum(o.rows, U("outstanding")) && SumCls(rows, U("not_yet_valid")) == SClsSum(o.rows, U("not_yet_valid"))
    && CountWhere(rows, true) == SSumF(o.rows, (r: Row) => if SDup(r) then 1 else 0) && CountWhere(rows, false) == SSumF(o.rows, (r: Row) => if SConflict(r) then 1 else 0)
    && SumConflict(rows) == SSumF(o.rows, (r: Row) => if SConflict(r) then SVal(r.e.value) else 0)
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  reveal Compute();
  var o := Compute(pp); var rows := RowsOf(pp);
  if Validate(pp) == [] {
    SortFacts(rows, (r: Row) => if r.cls == U("outstanding") then SVal(r.e.value) else 0);
    SortFacts(rows, (r: Row) => if r.cls == U("not_yet_valid") then SVal(r.e.value) else 0);
    SortFacts(rows, (r: Row) => if SDup(r) then 1 else 0);
    SortFacts(rows, (r: Row) => if SConflict(r) then 1 else 0);
    SortFacts(rows, (r: Row) => if SConflict(r) then SVal(r.e.value) else 0);
    CountSame(rows, U("outstanding")); CountSame(rows, U("not_yet_valid"));
  }
}

lemma PostD(pp: Opt)
  ensures var o := Compute(pp); Validate(pp) == [] ==>
    |o.discs| == |CA(pp).discs| + SSumF(o.rows, (r: Row) => |r.discs|) && (forall d :: d in o.discs ==> d.code in SDISCS)
    && o.disc_total == |o.discs|
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  reveal Compute();
  var o := Compute(pp); var rows := RowsOf(pp);
  if Validate(pp) == [] {
    LedgerValid(pp); RowsCodes(pp);
    var l := LedgerOf(pp);
    SortFacts(rows, (r: Row) => |r.discs|);
    var e0 := Apply(seq(|l|, k => false), 0, [], []);
    ApplyFacts(UsedOf(pp), 0, l, U("AuthorizationUsed"), e0);
    ApplyFacts(CanceledOf(pp), 0, l, U("AuthorizationCanceled"), Apply(seq(|l|, k => false), 0, UA(pp).discs, []));
    AllDiscsFacts(rows);
    var discs := CA(pp).discs + AllDiscs(rows);
    DiscSortFacts(discs);
    assert forall d :: d in CA(pp).discs ==> d.code in SDISCS by {
      forall d | d in CA(pp).discs ensures d.code in SDISCS {
        var k :| 0 <= k < |CA(pp).discs| && CA(pp).discs[k] == d;
        if k < |UA(pp).discs| { assert CA(pp).discs[..|UA(pp).discs|] == UA(pp).discs; assert UA(pp).discs[k] == d; }
      }
    }
    forall d | d in o.discs ensures d.code in SDISCS { assert d in multiset(o.discs); assert d in discs; }
  }
}

lemma Post(pp: Opt)
  ensures var o := Compute(pp); var rows := RowsOf(pp); Validate(pp) == [] ==>
    o.rows == SortRows(rows) && multiset(o.rows) == multiset(rows) && |o.rows| == |LedgerOf(pp)|
    && o.ledger_n == |SArr(SIn(pp, U("ledger")))| && o.used_n == |SArr(SIn(pp, U("used_events")))| && o.canceled_n == |SArr(SIn(pp, U("canceled_events")))|
    && (forall r :: r in o.rows ==> RowSpec(r, ClockOf(pp)) && DiscsOk(r))
    && o.counts == Counts(SClsN(o.rows, U("settled")), SClsN(o.rows, U("canceled")), SClsN(o.rows, U("expired_unspent")), SClsN(o.rows, U("outstanding")), SClsN(o.rows, U("not_yet_valid")), SClsN(o.rows, U("not_evaluated")))
    && (ClockBlocked(rows) <==> exists r :: r in o.rows && SClockBlocked(r))
    && SumCls(rows, U("outstanding")) == SClsSum(o.rows, U("outstanding")) && SumCls(rows, U("not_yet_valid")) == SClsSum(o.rows, U("not_yet_valid"))
    && CountCls(rows, U("outstanding")) == SClsN(o.rows, U("outstanding")) && CountCls(rows, U("not_yet_valid")) == SClsN(o.rows, U("not_yet_valid"))
    && CountWhere(rows, true) == SSumF(o.rows, (r: Row) => if SDup(r) then 1 else 0) && CountWhere(rows, false) == SSumF(o.rows, (r: Row) => if SConflict(r) then 1 else 0)
    && SumConflict(rows) == SSumF(o.rows, (r: Row) => if SConflict(r) then SVal(r.e.value) else 0)
    && |o.discs| == |CA(pp).discs| + SSumF(o.rows, (r: Row) => |r.discs|) && (forall d :: d in o.discs ==> d.code in SDISCS)
    && o.disc_total == |o.discs|
  ensures (ClockOf(pp).AText? <==> SSafeNat(SIn(pp, U("now_unix")))) && (ClockOf(pp).AText? ==> SVal(ClockOf(pp).t) == SNowOf(pp))
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  PostA(pp); PostB(pp); PostC(pp); PostD(pp);
}

lemma Extra(pp: Opt)
  ensures var o := Compute(pp); Validate(pp) == [] ==> (forall r :: r in o.rows ==> r.cls in SCLASSES) && o.counts.settled + o.counts.canceled + o.counts.expired + o.counts.outstanding + o.counts.nyv + o.counts.not_evaluated == |o.rows|
  ensures var o := Compute(pp); Validate(pp) == [] ==> SSumF(o.rows, (r: Row) => |r.discs|) >= 0
  ensures SGiven(SIn(pp, U("used_events"))) == Given(Get(pp, U("used_events"))) && SGiven(SIn(pp, U("canceled_events"))) == Given(Get(pp, U("canceled_events")))
  ensures SIn(pp, U("now_unix")) == Get(pp, U("now_unix")) && SSafeNat(SIn(pp, U("now_unix"))) == SafeNat(Get(pp, U("now_unix")))
  ensures forall n: int {:trigger NatText(n)} :: NatText(n) == SNumI(n)
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  InSame(pp, U("now_unix"));
  forall n: int ensures NatText(n) == SNumI(n) { if n >= 0 { NatSame(n); } else { NatSame(-n); } }
  reveal Compute();
  InSame(pp, U("used_events")); InSame(pp, U("canceled_events"));
  var o := Compute(pp);
  if Validate(pp) == [] {
    Post(pp);
    forall r | r in o.rows ensures r.cls in SCLASSES { assert RowSpec(r, ClockOf(pp)); }
    ClsTotal(o.rows);
    SumNonneg(o.rows, (r: Row) => |r.discs|);
  }
}

// Witness: 9 sorts before 10 by value, though "9" > "1" as text.
lemma WitnessDec()
  ensures CmpDec(U("9"), U("10")) < 0 && CmpText(U("9"), U("10")) > 0
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  assert U("9") == [57]; assert U("10") == [49, 48];
}

// Witness: a signed entry valid from 100 to 200 is outstanding at 150 and expired at 200.
lemma WitnessClock()
  ensures var e := Entry([], [], [], [], [], U("5"), U("100"), U("200"), 0, NoText, U("signed"));
    Classify([e], 0, false, false, AText(U("150"))).0 == U("outstanding") && Classify([e], 0, false, false, AText(U("200"))).0 == U("expired_unspent")
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  var e := Entry([], [], [], [], [], U("5"), U("100"), U("200"), 0, NoText, U("signed"));
  assert U("100") == [49, 48, 48] && U("200") == [50, 48, 48] && U("150") == [49, 53, 48];
  assert !DupExtra([e], 0);
  assert U("signed") != U("settled") && U("signed") != U("canceled") by { assert U("signed")[1] != U("settled")[1]; assert U("signed")[0] != U("canceled")[0]; }
}

// Witness: two rows come out with the smaller nonce first.
lemma WitnessSort()
  ensures var a := Row(Entry([], [], [], [50], [], [], [], [], 0, NoText, []), [], false, false, [], NoText);
    var b := Row(Entry([], [], [], [49], [], [], [], [], 0, NoText, []), [], false, false, [], NoText);
    SortRows([a, b]) == [b, a]
{ reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI(); 
  var a := Row(Entry([], [], [], [50], [], [], [], [], 0, NoText, []), [], false, false, [], NoText);
  var b := Row(Entry([], [], [], [49], [], [], [], [], 0, NoText, []), [], false, false, [], NoText);
  assert [a, b][..1] == [a];
  assert SortRows([a]) == [a] by { assert [a][..0] == []; }
  assert EntryCmp(b.e, a.e, false) < 0;
  assert InsertRow([a], b) == InsertRow([], b) + [a] by { assert [a][..0] == []; }
}

lemma NatSame(n: nat) ensures IntStr(n) == SNum(n) decreases n { reveal SFind(), SIn(), SObj(), SGiven(), SArr(), SSafeNat(), SNowOf(), SKeys(), SVal(), SNum(), SSumF(), SClsN(), SClsSum(), SDup(), SConflict(), SClockBlocked(), SClockClass(), SKeysOf(), SNumI();  if n >= 10 { NatSame(n / 10); } }
