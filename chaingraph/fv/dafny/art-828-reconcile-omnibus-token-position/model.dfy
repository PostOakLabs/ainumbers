// Dafny model of compute() for art-828-reconcile-omnibus-token-position.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// JSON objects keep their key order (the driver passes each key once, as JavaScript holds it).
// All arithmetic is on exact integers, as the kernel's BigInt arithmetic is.
// The SHA-256 function is a parameter H (bytes to bytes): nothing here depends on what H is.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MInt = NoInt | AnInt(n: int)
datatype MBool = NoBool | ABool(b: bool)
datatype Legs = NoLegs | Legs(wl: bool, bl: bool, ww: MBool, wb: MBool)
datatype Counts = NoCounts | Counts(mint: int, burn: int, forced: int, transfer: int)
datatype Ref = Ref(field: seq<int>, because: seq<int>)
datatype MRef = NoRef | ARef(r: Ref)
datatype RU = RAbsent | ROk(n: int, text: seq<int>) | RRef(because: seq<int>)
datatype LR = LOk(lab: seq<int>) | LRef(because: seq<int>)
datatype W = W(lab: seq<int>, units: int, reg: bool)
datatype E = E(sq: nat, kind: seq<int>, amount: seq<int>, lab: seq<int>)
datatype WP = WPRef(r: Ref) | WPOk(ws: seq<W>)
datatype EP = EPRef(r: Ref) | EPOk(es: seq<E>)
datatype Out = Out(verdict: seq<int>, because: MText, field: MText, profile: MText, asOf: MText, tol: MInt, omnibus: MInt, book: MInt,
  wc: MInt, rc: MInt, uc: MInt, uh: MInt, sum: MInt, dW: MInt, dB: MInt, legs: Legs, head: MText, ec: MInt, counts: Counts, ftc: MInt,
  warnings: seq<seq<int>>, evidence: J, manual: bool)

// ---- shared text primitives (number text, digit value, hex, the hash preimage) ----
function NatText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
function DecVal(s: seq<int>): int decreases |s| { if |s| == 0 then 0 else DecVal(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) }
function HexDigit(d: int): int requires 0 <= d < 16 { if d < 10 then 48 + d else 87 + d }
function Hex(b: seq<int>): seq<int> decreases |b| { if |b| == 0 then [] else [HexDigit((b[0] % 256) / 16), HexDigit(b[0] % 16)] + Hex(b[1..]) }
// What goes into the hash: JSON.stringify of the key-sorted entry {amount, kind, prev, seq, wallet_label}.
// Every part is ASCII (digits, the four kinds, labels of [A-Za-z0-9_-], 'sha256:' and hex), so its UTF-8 bytes are its code units.
function SPre(prev: MText, e: E): seq<int> {
  U("{\"amount\":\"") + e.amount + U("\",\"kind\":\"") + e.kind + U("\",\"prev\":") + (if prev.NoText? then U("null") else U("\"") + prev.t + U("\"")) + U(",\"seq\":") + NatText(e.sq) + U(",\"wallet_label\":\"") + e.lab + U("\"}")
}
function SDig(H: seq<int> -> seq<int>, pre: seq<int>): seq<int> { U("sha256:") + Hex(H(pre)) }
const MAXSAFE: int := 9007199254740991

// ---- the model ----
function Find(o: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |o| { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Find(o[1..], k) }
function MemJ(j: J, k: seq<int>): Opt { if j.JObj? then Find(j.o, k) else None }
function Mem(pp: Opt, k: seq<int>): Opt { if pp.Some? then MemJ(pp.v, k) else None }
predicate Given(v: Opt) { v.Some? && !v.v.JNull? }
predicate IsWs(c: int) { c == 9 || c == 10 || c == 11 || c == 12 || c == 13 || c == 32 || c == 0xA0 || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x2028 || c == 0x2029 || c == 0x202F || c == 0x205F || c == 0x3000 || c == 0xFEFF }
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
predicate Dig(c: int) { 48 <= c <= 57 }
predicate Upper(c: int) { 65 <= c <= 90 }
predicate AllDig(s: seq<int>) { forall i :: 0 <= i < |s| ==> Dig(s[i]) }
predicate AllUpDig(s: seq<int>) { forall i :: 0 <= i < |s| ==> Upper(s[i]) || Dig(s[i]) }
predicate IsDecText(s: seq<int>) { s == [48] || (|s| >= 1 && 49 <= s[0] <= 57 && AllDig(s[1..])) }
predicate LabelChar(c: int) { Upper(c) || (97 <= c <= 122) || Dig(c) || c == 95 || c == 45 }
predicate IsAsOf(s: seq<int>) { |s| == 10 && Dig(s[0]) && Dig(s[1]) && Dig(s[2]) && Dig(s[3]) && s[4] == 45 && Dig(s[5]) && Dig(s[6]) && s[7] == 45 && Dig(s[8]) && Dig(s[9]) }
predicate SafeNat(r: real) { r == r.Floor as real && 0.0 <= r && r <= MAXSAFE as real }

function ReadUnits(v: Opt): RU {
  if !Given(v) then RAbsent
  else if v.v.JNum? then RRef(U("number_not_decimal_string"))
  else if !v.v.JStr? then RRef(U("malformed_decimal_string"))
  else
    var s := TrimR(TrimL(v.v.s));
    if |s| > 0 && s[0] == 45 then RRef(U("negative_balance_refused"))
    else if 46 in s || 101 in s || 69 in s then RRef(U("fractional_units_refused"))
    else if !IsDecText(s) then RRef(U("malformed_decimal_string"))
    else ROk(DecVal(s), s)
}

function ReadLabel(v: Opt): LR {
  if !(v.Some? && v.v.JStr?) then LRef(U("wallet_label_charset_invalid"))
  else
    var s := v.v.s;
    if 64 in s then LRef(U("pii_email_shaped_label"))
    else if |s| == 20 && AllUpDig(s) then LRef(U("pii_lei_shaped_label"))
    else if 15 <= |s| <= 34 && Upper(s[0]) && Upper(s[1]) && Dig(s[2]) && Dig(s[3]) && AllUpDig(s[4..]) then LRef(U("pii_iban_shaped_label"))
    else if |s| >= 9 && AllDig(s) then LRef(U("pii_account_number_shaped_label"))
    else if !(1 <= |s| <= 40 && forall i :: 0 <= i < |s| ==> LabelChar(s[i])) then LRef(U("wallet_label_charset_invalid"))
    else LOk(s)
}

function HasLabel(ws: seq<W>, l: seq<int>): bool decreases |ws| { |ws| > 0 && (ws[0].lab == l || HasLabel(ws[1..], l)) }
function HasSeq(es: seq<E>, q: int): bool decreases |es| { |es| > 0 && (es[0].sq == q || HasSeq(es[1..], q)) }

function ParseWallets(a: seq<J>, i: nat, acc: seq<W>): WP requires i <= |a| decreases |a| - i {
  if i == |a| then WPOk(acc)
  else
    var w := a[i];
    var wf := U("wallets[") + NatText(i) + U("]");
    if !w.JObj? then WPRef(Ref(wf, U("wallet_entry_not_object")))
    else match ReadLabel(MemJ(w, U("wallet_label")))
      case LRef(b) => WPRef(Ref(wf + U(".wallet_label"), b))
      case LOk(l) =>
        if HasLabel(acc, l) then WPRef(Ref(wf + U(".wallet_label"), U("wallet_label_duplicate")))
        else match ReadUnits(MemJ(w, U("balance")))
          case RRef(b) => WPRef(Ref(wf + U(".balance"), b))
          case RAbsent => WPRef(Ref(wf + U(".balance"), U("wallet_balance_absent")))
          case ROk(n, _) =>
            var r := MemJ(w, U("registered"));
            if !(r.Some? && r.v.JBool?) then WPRef(Ref(wf + U(".registered"), U("wallet_registered_not_boolean")))
            else ParseWallets(a, i + 1, acc + [W(l, n, r.v.b)])
}

function ParseEvents(a: seq<J>, i: nat, acc: seq<E>): EP requires i <= |a| decreases |a| - i {
  if i == |a| then EPOk(acc)
  else
    var ev := a[i];
    var ef := U("events[") + NatText(i) + U("]");
    if !ev.JObj? then EPRef(Ref(ef, U("event_entry_not_object")))
    else
      var q := MemJ(ev, U("seq"));
      if !(q.Some? && q.v.JNum? && SafeNat(q.v.r)) then EPRef(Ref(ef + U(".seq"), U("event_seq_out_of_domain")))
      else if HasSeq(acc, q.v.r.Floor) then EPRef(Ref(ef + U(".seq"), U("event_seq_duplicate")))
      else
        var k := MemJ(ev, U("kind"));
        if !(k.Some? && k.v.JStr? && k.v.s in [U("mint"), U("burn"), U("forced_transfer"), U("transfer")]) then EPRef(Ref(ef + U(".kind"), U("event_kind_not_in_enum")))
        else match ReadUnits(MemJ(ev, U("amount")))
          case RRef(b) => EPRef(Ref(ef + U(".amount"), b))
          case RAbsent => EPRef(Ref(ef + U(".amount"), U("event_amount_absent")))
          case ROk(_, t) =>
            match ReadLabel(MemJ(ev, U("wallet_label")))
              case LRef(b) => EPRef(Ref(ef + U(".wallet_label"), b))
              case LOk(l) => ParseEvents(a, i + 1, acc + [E(q.v.r.Floor, k.v.s, t, l)])
}

function Ins(e: E, l: seq<E>): seq<E> decreases |l| { if |l| == 0 then [e] else if e.sq <= l[0].sq then [e] + l else [l[0]] + Ins(e, l[1..]) }
function Sort(l: seq<E>): seq<E> decreases |l| { if |l| == 0 then [] else Ins(l[0], Sort(l[1..])) }
function Chain(H: seq<int> -> seq<int>, l: seq<E>, prev: MText): MText decreases |l| { if |l| == 0 then prev else Chain(H, l[1..], AText(SDig(H, SPre(prev, l[0])))) }

// (sum of balances, registered, unregistered, unregistered holding a balance)
function Tally(ws: seq<W>): (int, int, int, int) decreases |ws| {
  if |ws| == 0 then (0, 0, 0, 0)
  else var t := Tally(ws[1..]); (t.0 + ws[0].units, t.1 + (if ws[0].reg then 1 else 0), t.2 + (if ws[0].reg then 0 else 1), t.3 + (if !ws[0].reg && ws[0].units > 0 then 1 else 0))
}
function KindCounts(es: seq<E>): (int, int, int, int) decreases |es| {
  if |es| == 0 then (0, 0, 0, 0)
  else var t := KindCounts(es[1..]); var k := es[0].kind;
    (t.0 + (if k == U("mint") then 1 else 0), t.1 + (if k == U("burn") then 1 else 0), t.2 + (if k == U("forced_transfer") then 1 else 0), t.3 + (if k == U("transfer") then 1 else 0))
}

function Evidence(refused: bool): J {
  JObj([(U("record_type"), JStr(U("omnibus_token_reconciliation"))), (U("tool_id"), JStr(U("art-828-reconcile-omnibus-token-position"))), (U("tool_version"), JStr(U("1.0.0"))),
    (U("method"), JStr(U("declared_state_recompute"))), (U("balances_caller_asserted"), JBool(true)), (U("reads_no_ledger"), JBool(true)), (U("arithmetic_only"), JBool(true)),
    (U("pii_carried"), JBool(false)), (U("refused"), JBool(refused))])
}

function RefusedOut(r: Ref): Out {
  Out(U("refused"), AText(r.because), AText(r.field), NoText, NoText, NoInt, NoInt, NoInt, NoInt, NoInt, NoInt, NoInt, NoInt, NoInt, NoInt, NoLegs, NoText, NoInt, NoCounts, NoInt,
    [U("INPUT_REFUSED")], Evidence(true), true)
}

datatype Parsed = PRef(r: Ref) | POk(profile: seq<int>, asOf: MText, tol: int, om: MInt, bk: MInt, hasW: bool, ws: seq<W>, hasE: bool, es: seq<E>, flags: seq<seq<int>>)

function Parse(pp: Opt): Parsed {
  var p := Mem(pp, U("profile"));
  if Given(p) && !(p.v.JStr? && p.v.s in [U("dtc_dts"), U("generic_omnibus")]) then PRef(Ref(U("profile"), U("profile_not_in_declared_enum")))
  else
  var a := Mem(pp, U("as_of"));
  if Given(a) && !(a.v.JStr? && IsAsOf(a.v.s)) then PRef(Ref(U("as_of"), U("as_of_malformed")))
  else
  var t := Mem(pp, U("tolerance_units"));
  if Given(t) && !(t.v.JNum? && SafeNat(t.v.r)) then PRef(Ref(U("tolerance_units"), U("tolerance_out_of_domain")))
  else
  var om := ReadUnits(Mem(pp, U("omnibus_balance")));
  if om.RRef? then PRef(Ref(U("omnibus_balance"), om.because))
  else
  var bk := ReadUnits(Mem(pp, U("book_entry_position")));
  if bk.RRef? then PRef(Ref(U("book_entry_position"), bk.because))
  else
  var wv := Mem(pp, U("wallets"));
  if Given(wv) && !wv.v.JArr? then PRef(Ref(U("wallets"), U("wallets_not_an_array")))
  else
  var wp := if Given(wv) then ParseWallets(wv.v.a, 0, []) else WPOk([]);
  if wp.WPRef? then PRef(wp.r)
  else
  var evv := Mem(pp, U("events"));
  if Given(evv) && !evv.v.JArr? then PRef(Ref(U("events"), U("events_not_an_array")))
  else
  var ep := if Given(evv) then ParseEvents(evv.v.a, 0, []) else EPOk([]);
  if ep.EPRef? then PRef(ep.r)
  else
  var flags := (if Given(p) then [] else [U("PROFILE_ABSENT")]) + (if Given(a) then [] else [U("AS_OF_ABSENT")])
    + (if om.RAbsent? then [U("OMNIBUS_ABSENT")] else []) + (if bk.RAbsent? then [U("BOOK_LEG_ABSENT")] else [])
    + (if !Given(wv) then [U("WALLET_LEG_ABSENT")] else if |wv.v.a| == 0 then [U("WALLET_LEG_EMPTY")] else [])
    + (if Given(evv) then [] else [U("EVENTS_ABSENT")]);
  POk(if Given(p) then p.v.s else U("generic_omnibus"), if Given(a) then AText(a.v.s) else NoText, if Given(t) then t.v.r.Floor else 0,
    if om.ROk? then AnInt(om.n) else NoInt, if bk.ROk? then AnInt(bk.n) else NoInt, Given(wv), wp.ws, Given(evv), ep.es, flags)
}

function Abs(x: int): int { if x < 0 then -x else x }

function Computed(q: Parsed, H: seq<int> -> seq<int>): Out requires q.POk? {
  var t := Tally(q.ws);
  var wl := q.om.AnInt? && q.hasW;
  var bl := q.om.AnInt? && q.bk.AnInt?;
  var dW := if wl then AnInt(q.om.n - t.0) else NoInt;
  var dB := if bl then AnInt(q.om.n - q.bk.n) else NoInt;
  var ww := if dW.AnInt? then ABool(Abs(dW.n) <= q.tol) else NoBool;
  var wb := if dB.AnInt? then ABool(Abs(dB.n) <= q.tol) else NoBool;
  var flags := q.flags + (if q.profile == U("dtc_dts") && q.hasW && t.3 > 0 then [U("UNREGISTERED_WALLET_BALANCE")] else []);
  var kc := KindCounts(q.es);
  var verdict := if !wl && !bl then U("UNDECIDABLE")
    else if ww == ABool(false) || wb == ABool(false) || U("UNREGISTERED_WALLET_BALANCE") in flags then U("MISMATCH") else U("RECONCILED");
  Out(verdict, NoText, NoText, AText(q.profile), q.asOf, AnInt(q.tol), q.om, q.bk,
    if q.hasW then AnInt(|q.ws|) else NoInt, if q.hasW then AnInt(t.1) else NoInt, if q.hasW then AnInt(t.2) else NoInt, if q.hasW then AnInt(t.3) else NoInt,
    if q.hasW then AnInt(t.0) else NoInt, dW, dB, Legs(wl, bl, ww, wb), Chain(H, Sort(q.es), NoText),
    if q.hasE then AnInt(|q.es|) else NoInt, if q.hasE then Counts(kc.0, kc.1, kc.2, kc.3) else NoCounts, if q.hasE then AnInt(kc.2) else NoInt,
    flags, Evidence(false), |flags| > 0)
}

opaque function Compute(pp: Opt, H: seq<int> -> seq<int>): Out {
  var q := Parse(pp);
  if q.PRef? then RefusedOut(q.r) else Computed(q, H)
}

// ---- specification helpers, written apart from the model ----
ghost function SFindS(o: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |o| { if |o| == 0 then None else if o[0].0 != k then SFindS(o[1..], k) else Some(o[0].1) }
opaque ghost function SMemJ(j: J, k: seq<int>): Opt { match j case JObj(o) => SFindS(o, k) case _ => None }
opaque ghost function SMem(pp: Opt, k: seq<int>): Opt { match pp case None => None case Some(j) => SMemJ(j, k) }
ghost predicate SGiven(v: Opt) { v != None && v != Some(JNull) }
ghost function SStr(v: Opt): seq<int> { if v.Some? && v.v.JStr? then v.v.s else [] }
ghost function SArr(v: Opt): seq<J> { if v.Some? && v.v.JArr? then v.v.a else [] }
ghost function SNum(v: Opt): real { if v.Some? && v.v.JNum? then v.v.r else -1.0 }
ghost predicate SWsp(c: int) { c in {9, 10, 11, 12, 13, 32, 160, 5760, 8232, 8233, 8239, 8287, 12288, 65279} || 8192 <= c <= 8202 }
opaque ghost function STrim(s: seq<int>): seq<int> decreases |s| { if |s| == 0 then s else if SWsp(s[0]) then STrim(s[1..]) else if SWsp(s[|s| - 1]) then STrim(s[..|s| - 1]) else s }
ghost predicate SDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> 48 <= s[i] <= 57 }
ghost predicate SDecOk(s: seq<int>) { |s| >= 1 && SDigits(s) && (s[0] == 48 ==> |s| == 1) }
ghost predicate SIntIn(r: real, hi: int) { (r.Floor as real) == r && 0 <= r.Floor && r.Floor <= hi }
opaque ghost function SUnits(v: Opt): RU {
  if !SGiven(v) then RAbsent
  else match v.v
    case JNum(_) => RRef(U("number_not_decimal_string"))
    case JStr(s0) =>
      var s := STrim(s0);
      if |s| >= 1 && s[0] == 45 then RRef(U("negative_balance_refused"))
      else if exists i :: 0 <= i < |s| && s[i] in {46, 69, 101} then RRef(U("fractional_units_refused"))
      else if SDecOk(s) then ROk(DecVal(s), s) else RRef(U("malformed_decimal_string"))
    case _ => RRef(U("malformed_decimal_string"))
}
ghost predicate SUpDig(s: seq<int>) { forall i :: 0 <= i < |s| ==> 65 <= s[i] <= 90 || 48 <= s[i] <= 57 }
opaque ghost function SLabel(v: Opt): LR {
  if !(v.Some? && v.v.JStr?) then LRef(U("wallet_label_charset_invalid"))
  else
    var s := v.v.s;
    if exists i :: 0 <= i < |s| && s[i] == 64 then LRef(U("pii_email_shaped_label"))
    else if |s| == 20 && SUpDig(s) then LRef(U("pii_lei_shaped_label"))
    else if 15 <= |s| <= 34 && 65 <= s[0] <= 90 && 65 <= s[1] <= 90 && SDigits(s[2..4]) && SUpDig(s[4..]) then LRef(U("pii_iban_shaped_label"))
    else if 9 <= |s| && SDigits(s) then LRef(U("pii_account_number_shaped_label"))
    else if 1 <= |s| <= 40 && forall i :: 0 <= i < |s| ==> 65 <= s[i] <= 90 || 48 <= s[i] <= 57 || 97 <= s[i] <= 122 || s[i] == 95 || s[i] == 45 then LOk(s)
    else LRef(U("wallet_label_charset_invalid"))
}
ghost function SPath(pre: string, i: nat, sub: string): seq<int> { U(pre) + NatText(i) + U("]") + U(sub) }

ghost function SWOf(j: J): W { W(SStr(SMemJ(j, U("wallet_label"))), DecVal(STrim(SStr(SMemJ(j, U("balance"))))), SMemJ(j, U("registered")) == Some(JBool(true))) }
// The refusal of wallet entry i, if any, given the entries before it.
ghost function SWAt(a: seq<J>, i: nat): MRef requires i < |a| {
  var w := a[i];
  if !w.JObj? then ARef(Ref(SPath("wallets[", i, ""), U("wallet_entry_not_object")))
  else if SLabel(SMemJ(w, U("wallet_label"))).LRef? then ARef(Ref(SPath("wallets[", i, ".wallet_label"), SLabel(SMemJ(w, U("wallet_label"))).because))
  else if exists k :: 0 <= k < i && SWOf(a[k]).lab == SWOf(w).lab then ARef(Ref(SPath("wallets[", i, ".wallet_label"), U("wallet_label_duplicate")))
  else if SUnits(SMemJ(w, U("balance"))).RRef? then ARef(Ref(SPath("wallets[", i, ".balance"), SUnits(SMemJ(w, U("balance"))).because))
  else if SUnits(SMemJ(w, U("balance"))).RAbsent? then ARef(Ref(SPath("wallets[", i, ".balance"), U("wallet_balance_absent")))
  else if !(SMemJ(w, U("registered")) in {Some(JBool(true)), Some(JBool(false))}) then ARef(Ref(SPath("wallets[", i, ".registered"), U("wallet_registered_not_boolean")))
  else NoRef
}
ghost function SWFirst(a: seq<J>, i: nat): MRef decreases |a| - i { if i >= |a| then NoRef else if SWAt(a, i).ARef? then SWAt(a, i) else SWFirst(a, i + 1) }

ghost function SSeqOf(j: J): nat { var r := SNum(SMemJ(j, U("seq"))); if r >= 0.0 then r.Floor else 0 }
ghost function SEOf(j: J): E { E(SSeqOf(j), SStr(SMemJ(j, U("kind"))), STrim(SStr(SMemJ(j, U("amount")))), SStr(SMemJ(j, U("wallet_label")))) }
ghost function SEAt(a: seq<J>, i: nat): MRef requires i < |a| {
  var ev := a[i];
  if !ev.JObj? then ARef(Ref(SPath("events[", i, ""), U("event_entry_not_object")))
  else if !(SMemJ(ev, U("seq")).Some? && SMemJ(ev, U("seq")).v.JNum? && SIntIn(SNum(SMemJ(ev, U("seq"))), MAXSAFE)) then ARef(Ref(SPath("events[", i, ".seq"), U("event_seq_out_of_domain")))
  else if exists k :: 0 <= k < i && SNum(SMemJ(a[k], U("seq"))) == SNum(SMemJ(ev, U("seq"))) then ARef(Ref(SPath("events[", i, ".seq"), U("event_seq_duplicate")))
  else if !(SMemJ(ev, U("kind")) in {Some(JStr(U("mint"))), Some(JStr(U("burn"))), Some(JStr(U("forced_transfer"))), Some(JStr(U("transfer")))}) then ARef(Ref(SPath("events[", i, ".kind"), U("event_kind_not_in_enum")))
  else if SUnits(SMemJ(ev, U("amount"))).RRef? then ARef(Ref(SPath("events[", i, ".amount"), SUnits(SMemJ(ev, U("amount"))).because))
  else if SUnits(SMemJ(ev, U("amount"))).RAbsent? then ARef(Ref(SPath("events[", i, ".amount"), U("event_amount_absent")))
  else if SLabel(SMemJ(ev, U("wallet_label"))).LRef? then ARef(Ref(SPath("events[", i, ".wallet_label"), SLabel(SMemJ(ev, U("wallet_label"))).because))
  else NoRef
}
ghost function SEFirst(a: seq<J>, i: nat): MRef decreases |a| - i { if i >= |a| then NoRef else if SEAt(a, i).ARef? then SEAt(a, i) else SEFirst(a, i + 1) }

// The first refusal, in the kernel's order, or none.
opaque ghost function SRef(pp: Opt): MRef {
  var p := SMem(pp, U("profile")); var a := SMem(pp, U("as_of")); var t := SMem(pp, U("tolerance_units"));
  var om := SMem(pp, U("omnibus_balance")); var bk := SMem(pp, U("book_entry_position")); var w := SMem(pp, U("wallets")); var e := SMem(pp, U("events"));
  if SGiven(p) && !(p in {Some(JStr(U("dtc_dts"))), Some(JStr(U("generic_omnibus")))}) then ARef(Ref(U("profile"), U("profile_not_in_declared_enum")))
  else if SGiven(a) && !(a.v.JStr? && |a.v.s| == 10 && SDigits(a.v.s[..4]) && SDigits(a.v.s[5..7]) && SDigits(a.v.s[8..]) && a.v.s[4] == 45 && a.v.s[7] == 45) then ARef(Ref(U("as_of"), U("as_of_malformed")))
  else if SGiven(t) && !(t.v.JNum? && SIntIn(t.v.r, MAXSAFE)) then ARef(Ref(U("tolerance_units"), U("tolerance_out_of_domain")))
  else if SUnits(om).RRef? then ARef(Ref(U("omnibus_balance"), SUnits(om).because))
  else if SUnits(bk).RRef? then ARef(Ref(U("book_entry_position"), SUnits(bk).because))
  else if SGiven(w) && !w.v.JArr? then ARef(Ref(U("wallets"), U("wallets_not_an_array")))
  else if SWFirst(SArr(w), 0).ARef? then SWFirst(SArr(w), 0)
  else if SGiven(e) && !e.v.JArr? then ARef(Ref(U("events"), U("events_not_an_array")))
  else SEFirst(SArr(e), 0)
}
opaque ghost function SWs(pp: Opt): seq<W> { var a := SArr(SMem(pp, U("wallets"))); seq(|a|, k requires 0 <= k < |a| => SWOf(a[k])) }
opaque ghost function SEs(pp: Opt): seq<E> { var a := SArr(SMem(pp, U("events"))); seq(|a|, k requires 0 <= k < |a| => SEOf(a[k])) }
ghost function SSum(ws: seq<W>): int decreases |ws| { if |ws| == 0 then 0 else ws[0].units + SSum(ws[1..]) }
ghost function SReg(ws: seq<W>): int decreases |ws| { if |ws| == 0 then 0 else (if ws[0].reg then 1 else 0) + SReg(ws[1..]) }
ghost function SHold(ws: seq<W>): int decreases |ws| { if |ws| == 0 then 0 else (if !ws[0].reg && ws[0].units >= 1 then 1 else 0) + SHold(ws[1..]) }
ghost function SKind(es: seq<E>, k: string): int decreases |es| { if |es| == 0 then 0 else (if es[0].kind == U(k) then 1 else 0) + SKind(es[1..], k) }
ghost predicate SSortOf(sl: seq<E>, l: seq<E>) { multiset(sl) == multiset(l) && forall i, j :: 0 <= i < j < |sl| ==> sl[i].sq <= sl[j].sq }
// The chain head: entry n is hashed with the digest of entry n - 1 as its prev (none for the first).
ghost function SHead(H: seq<int> -> seq<int>, sl: seq<E>): MText decreases |sl| { if |sl| == 0 then NoText else AText(SDig(H, SPre(SHead(H, sl[..|sl| - 1]), sl[|sl| - 1]))) }
ghost function SAbs(x: int): int { if x >= 0 then x else 0 - x }
opaque ghost function SFlagsIn(pp: Opt): seq<seq<int>> {
  (if SGiven(SMem(pp, U("profile"))) then [] else [U("PROFILE_ABSENT")]) + (if SGiven(SMem(pp, U("as_of"))) then [] else [U("AS_OF_ABSENT")])
  + (if SGiven(SMem(pp, U("omnibus_balance"))) then [] else [U("OMNIBUS_ABSENT")]) + (if SGiven(SMem(pp, U("book_entry_position"))) then [] else [U("BOOK_LEG_ABSENT")])
  + (if !SGiven(SMem(pp, U("wallets"))) then [U("WALLET_LEG_ABSENT")] else if |SArr(SMem(pp, U("wallets")))| == 0 then [U("WALLET_LEG_EMPTY")] else [])
  + (if SGiven(SMem(pp, U("events"))) then [] else [U("EVENTS_ABSENT")])
}

// ---- lemmas: the model's pieces equal the specification's ----
lemma FindEq(o: seq<(seq<int>, J)>, k: seq<int>) ensures Find(o, k) == SFindS(o, k) decreases |o| { if |o| > 0 { FindEq(o[1..], k); } }
lemma MemEq(j: J, k: seq<int>) ensures MemJ(j, k) == SMemJ(j, k) { reveal SMemJ(); if j.JObj? { FindEq(j.o, k); } }
lemma MemPP(pp: Opt, k: seq<int>) ensures Mem(pp, k) == SMem(pp, k) { reveal SMem(); if pp.Some? { MemEq(pp.v, k); } }
lemma WsEq(c: int) ensures IsWs(c) <==> SWsp(c) { }
lemma TrimEq(s: seq<int>) ensures TrimR(TrimL(s)) == STrim(s) decreases |s| {
  reveal STrim();
  if |s| == 0 {
  } else if SWsp(s[0]) {
    WsEq(s[0]); TrimEq(s[1..]);
  } else if SWsp(s[|s| - 1]) {
    WsEq(s[0]); WsEq(s[|s| - 1]);
    var t := s[..|s| - 1];
    assert |s| >= 2;
    assert t[0] == s[0];
    assert TrimL(t) == t;
    TrimEq(t);
  } else {
    WsEq(s[0]); WsEq(s[|s| - 1]);
  }
}
lemma DecOkEq(s: seq<int>) ensures IsDecText(s) <==> SDecOk(s) {
  if SDecOk(s) && s[0] != 48 { assert forall i :: 0 <= i < |s[1..]| ==> s[1..][i] == s[i + 1]; }
  if IsDecText(s) && s != [48] { assert forall i :: 1 <= i < |s| ==> s[i] == s[1..][i - 1]; }
}
lemma UnitsEq(v: Opt) ensures ReadUnits(v) == SUnits(v) {
  reveal SUnits();
  if Given(v) && v.v.JStr? {
    var s := TrimR(TrimL(v.v.s));
    TrimEq(v.v.s);
    DecOkEq(s);
    assert (46 in s || 101 in s || 69 in s) <==> exists i :: 0 <= i < |s| && s[i] in {46, 69, 101};
  }
}
lemma LabelEq(v: Opt) ensures ReadLabel(v) == SLabel(v) {
  reveal SLabel();
  if v.Some? && v.v.JStr? {
    var s := v.v.s;
    assert (64 in s) <==> exists i :: 0 <= i < |s| && s[i] == 64;
    if 15 <= |s| <= 34 { assert SDigits(s[2..4]) <==> Dig(s[2]) && Dig(s[3]); }
  }
}

lemma HasLabelIdx(ws: seq<W>, l: seq<int>) ensures HasLabel(ws, l) <==> exists k :: 0 <= k < |ws| && ws[k].lab == l decreases |ws| {
  if |ws| > 0 { HasLabelIdx(ws[1..], l); assert forall k :: 1 <= k < |ws| ==> ws[k] == ws[1..][k - 1]; }
}
lemma HasSeqIdx(es: seq<E>, q: int) ensures HasSeq(es, q) <==> exists k :: 0 <= k < |es| && es[k].sq == q decreases |es| {
  if |es| > 0 { HasSeqIdx(es[1..], q); assert forall k :: 1 <= k < |es| ==> es[k] == es[1..][k - 1]; }
}
lemma SafeEq(r: real) ensures SafeNat(r) <==> SIntIn(r, MAXSAFE) { }

ghost function SWPre(a: seq<J>, i: nat): seq<W> requires i <= |a| { seq(i, k requires 0 <= k < i => SWOf(a[k])) }
ghost function SEPre(a: seq<J>, i: nat): seq<E> requires i <= |a| { seq(i, k requires 0 <= k < i => SEOf(a[k])) }

lemma PW(a: seq<J>, i: nat, acc: seq<W>)
  requires i <= |a| && acc == SWPre(a, i)
  ensures ParseWallets(a, i, acc) == (if SWFirst(a, i).ARef? then WPRef(SWFirst(a, i).r) else WPOk(SWPre(a, |a|)))
  decreases |a| - i
{
  if i < |a| {
    var w := a[i];
    MemEq(w, U("wallet_label")); MemEq(w, U("balance")); MemEq(w, U("registered"));
    LabelEq(MemJ(w, U("wallet_label"))); UnitsEq(MemJ(w, U("balance")));
    reveal SUnits(); reveal SLabel();
    if w.JObj? && ReadLabel(MemJ(w, U("wallet_label"))).LOk? {
      var l := ReadLabel(MemJ(w, U("wallet_label"))).lab;
      assert SWOf(w).lab == l;
      HasLabelIdx(acc, l);
      forall k | 0 <= k < i ensures acc[k] == SWOf(a[k]) { }
      assert HasLabel(acc, l) <==> exists k :: 0 <= k < i && SWOf(a[k]).lab == SWOf(w).lab;
      if !HasLabel(acc, l) && ReadUnits(MemJ(w, U("balance"))).ROk? {
        var r := MemJ(w, U("registered"));
        if r.Some? && r.v.JBool? {
          assert r == Some(JBool(true)) || r == Some(JBool(false));
          var nw := W(l, ReadUnits(MemJ(w, U("balance"))).n, r.v.b);
          assert nw == SWOf(w);
          assert acc + [nw] == SWPre(a, i + 1);
          assert SWAt(a, i) == NoRef;
          PW(a, i + 1, acc + [nw]);
        }
      }
    }
  }
}

lemma PE(a: seq<J>, i: nat, acc: seq<E>)
  requires i <= |a| && acc == SEPre(a, i)
  requires forall k :: 0 <= k < i ==> SEAt(a, k) == NoRef
  ensures ParseEvents(a, i, acc) == (if SEFirst(a, i).ARef? then EPRef(SEFirst(a, i).r) else EPOk(SEPre(a, |a|)))
  decreases |a| - i
{
  if i < |a| {
    var ev := a[i];
    MemEq(ev, U("seq")); MemEq(ev, U("kind")); MemEq(ev, U("amount")); MemEq(ev, U("wallet_label"));
    LabelEq(MemJ(ev, U("wallet_label"))); UnitsEq(MemJ(ev, U("amount")));
    reveal SUnits(); reveal SLabel();
    var q := MemJ(ev, U("seq"));
    if ev.JObj? && q.Some? && q.v.JNum? {
      SafeEq(q.v.r);
      if SafeNat(q.v.r) {
        HasSeqIdx(acc, q.v.r.Floor);
        forall k | 0 <= k < i ensures (acc[k].sq == q.v.r.Floor) <==> (SNum(SMemJ(a[k], U("seq"))) == SNum(SMemJ(ev, U("seq")))) {
          assert SEAt(a, k) == NoRef;
          var rk := SNum(SMemJ(a[k], U("seq")));
          SafeEq(rk);
          assert acc[k].sq == rk.Floor;
        }
        var kd := MemJ(ev, U("kind"));
        var okKind := kd.Some? && kd.v.JStr? && kd.v.s in [U("mint"), U("burn"), U("forced_transfer"), U("transfer")];
        assert okKind <==> SMemJ(ev, U("kind")) in {Some(JStr(U("mint"))), Some(JStr(U("burn"))), Some(JStr(U("forced_transfer"))), Some(JStr(U("transfer")))};
        if !HasSeq(acc, q.v.r.Floor) && okKind && ReadUnits(MemJ(ev, U("amount"))).ROk? && ReadLabel(MemJ(ev, U("wallet_label"))).LOk? {
          var ne := E(q.v.r.Floor, kd.v.s, ReadUnits(MemJ(ev, U("amount"))).text, ReadLabel(MemJ(ev, U("wallet_label"))).lab);
          assert ne == SEOf(ev);
          assert acc + [ne] == SEPre(a, i + 1);
          assert SEAt(a, i) == NoRef;
          PE(a, i + 1, acc + [ne]);
        }
      }
    }
  }
}

lemma AsOfEq(s: seq<int>) ensures IsAsOf(s) <==> (|s| == 10 && SDigits(s[..4]) && SDigits(s[5..7]) && SDigits(s[8..]) && s[4] == 45 && s[7] == 45) {
  if |s| == 10 { assert s[..4] == [s[0], s[1], s[2], s[3]]; assert s[5..7] == [s[5], s[6]]; assert s[8..] == [s[8], s[9]]; }
}

lemma ParseSpecRefusal(pp: Opt)
  ensures Parse(pp).PRef? <==> SRef(pp).ARef?
  ensures Parse(pp).PRef? ==> Parse(pp).r == SRef(pp).r
{
  reveal SRef(); reveal SWs(); reveal SEs(); reveal SFlagsIn(); reveal SUnits();
  MemPP(pp, U("profile")); MemPP(pp, U("as_of")); MemPP(pp, U("tolerance_units")); MemPP(pp, U("omnibus_balance")); MemPP(pp, U("book_entry_position")); MemPP(pp, U("wallets")); MemPP(pp, U("events"));
  UnitsEq(Mem(pp, U("omnibus_balance"))); UnitsEq(Mem(pp, U("book_entry_position")));
  var p := Mem(pp, U("profile"));
  assert (p.Some? && p.v.JStr? && p.v.s in [U("dtc_dts"), U("generic_omnibus")]) <==> p in {Some(JStr(U("dtc_dts"))), Some(JStr(U("generic_omnibus")))};
  var a := Mem(pp, U("as_of"));
  if a.Some? && a.v.JStr? { AsOfEq(a.v.s); }
  var t := Mem(pp, U("tolerance_units"));
  if t.Some? && t.v.JNum? { SafeEq(t.v.r); }
  var w := Mem(pp, U("wallets"));
  if Given(w) && w.v.JArr? { PW(w.v.a, 0, []); }
  var e := Mem(pp, U("events"));
  if Given(e) && e.v.JArr? { PE(e.v.a, 0, []); }

}
lemma ParseSpecLists(pp: Opt)
  ensures |SWs(pp)| == |SArr(SMem(pp, U("wallets")))| && |SEs(pp)| == |SArr(SMem(pp, U("events")))|
  ensures Parse(pp).POk? ==> Parse(pp).ws == SWs(pp) && Parse(pp).es == SEs(pp) && Parse(pp).hasW == SGiven(SMem(pp, U("wallets"))) && Parse(pp).hasE == SGiven(SMem(pp, U("events"))) && Parse(pp).flags == SFlagsIn(pp)
{
  reveal SRef(); reveal SWs(); reveal SEs(); reveal SFlagsIn(); reveal SUnits();
  MemPP(pp, U("profile")); MemPP(pp, U("as_of")); MemPP(pp, U("tolerance_units")); MemPP(pp, U("omnibus_balance")); MemPP(pp, U("book_entry_position")); MemPP(pp, U("wallets")); MemPP(pp, U("events"));
  UnitsEq(Mem(pp, U("omnibus_balance"))); UnitsEq(Mem(pp, U("book_entry_position")));
  var p := Mem(pp, U("profile"));
  assert (p.Some? && p.v.JStr? && p.v.s in [U("dtc_dts"), U("generic_omnibus")]) <==> p in {Some(JStr(U("dtc_dts"))), Some(JStr(U("generic_omnibus")))};
  var a := Mem(pp, U("as_of"));
  if a.Some? && a.v.JStr? { AsOfEq(a.v.s); }
  var t := Mem(pp, U("tolerance_units"));
  if t.Some? && t.v.JNum? { SafeEq(t.v.r); }
  var w := Mem(pp, U("wallets"));
  if Given(w) && w.v.JArr? { PW(w.v.a, 0, []); }
  var e := Mem(pp, U("events"));
  if Given(e) && e.v.JArr? { PE(e.v.a, 0, []); }

}
lemma ParseSpecHead(pp: Opt)
  ensures Parse(pp).POk? ==> Parse(pp).profile == (if SGiven(SMem(pp, U("profile"))) then SStr(SMem(pp, U("profile"))) else U("generic_omnibus")) && Parse(pp).asOf == (if SGiven(SMem(pp, U("as_of"))) then AText(SStr(SMem(pp, U("as_of")))) else NoText)
  ensures Parse(pp).POk? ==> Parse(pp).tol == (if SGiven(SMem(pp, U("tolerance_units"))) then SNum(SMem(pp, U("tolerance_units"))).Floor else 0) && Parse(pp).tol >= 0
{
  reveal SRef(); reveal SWs(); reveal SEs(); reveal SFlagsIn(); reveal SUnits();
  MemPP(pp, U("profile")); MemPP(pp, U("as_of")); MemPP(pp, U("tolerance_units")); MemPP(pp, U("omnibus_balance")); MemPP(pp, U("book_entry_position")); MemPP(pp, U("wallets")); MemPP(pp, U("events"));
  UnitsEq(Mem(pp, U("omnibus_balance"))); UnitsEq(Mem(pp, U("book_entry_position")));
  var p := Mem(pp, U("profile"));
  assert (p.Some? && p.v.JStr? && p.v.s in [U("dtc_dts"), U("generic_omnibus")]) <==> p in {Some(JStr(U("dtc_dts"))), Some(JStr(U("generic_omnibus")))};
  var a := Mem(pp, U("as_of"));
  if a.Some? && a.v.JStr? { AsOfEq(a.v.s); }
  var t := Mem(pp, U("tolerance_units"));
  if t.Some? && t.v.JNum? { SafeEq(t.v.r); }
  var w := Mem(pp, U("wallets"));
  if Given(w) && w.v.JArr? { PW(w.v.a, 0, []); }
  var e := Mem(pp, U("events"));
  if Given(e) && e.v.JArr? { PE(e.v.a, 0, []); }

}
lemma ParseSpecBalances(pp: Opt)
  ensures Parse(pp).POk? ==> Parse(pp).om == (if SGiven(SMem(pp, U("omnibus_balance"))) then AnInt(DecVal(STrim(SStr(SMem(pp, U("omnibus_balance")))))) else NoInt) && Parse(pp).bk == (if SGiven(SMem(pp, U("book_entry_position"))) then AnInt(DecVal(STrim(SStr(SMem(pp, U("book_entry_position")))))) else NoInt)
{
  reveal SRef(); reveal SWs(); reveal SEs(); reveal SFlagsIn(); reveal SUnits();
  MemPP(pp, U("profile")); MemPP(pp, U("as_of")); MemPP(pp, U("tolerance_units")); MemPP(pp, U("omnibus_balance")); MemPP(pp, U("book_entry_position")); MemPP(pp, U("wallets")); MemPP(pp, U("events"));
  UnitsEq(Mem(pp, U("omnibus_balance"))); UnitsEq(Mem(pp, U("book_entry_position")));
  var p := Mem(pp, U("profile"));
  assert (p.Some? && p.v.JStr? && p.v.s in [U("dtc_dts"), U("generic_omnibus")]) <==> p in {Some(JStr(U("dtc_dts"))), Some(JStr(U("generic_omnibus")))};
  var a := Mem(pp, U("as_of"));
  if a.Some? && a.v.JStr? { AsOfEq(a.v.s); }
  var t := Mem(pp, U("tolerance_units"));
  if t.Some? && t.v.JNum? { SafeEq(t.v.r); }
  var w := Mem(pp, U("wallets"));
  if Given(w) && w.v.JArr? { PW(w.v.a, 0, []); }
  var e := Mem(pp, U("events"));
  if Given(e) && e.v.JArr? { PE(e.v.a, 0, []); }

}
lemma ParseSpec(pp: Opt)
  ensures Parse(pp).PRef? <==> SRef(pp).ARef?
  ensures Parse(pp).PRef? ==> Parse(pp).r == SRef(pp).r
  ensures |SWs(pp)| == |SArr(SMem(pp, U("wallets")))| && |SEs(pp)| == |SArr(SMem(pp, U("events")))|
  ensures Parse(pp).POk? ==> Parse(pp).ws == SWs(pp) && Parse(pp).es == SEs(pp) && Parse(pp).hasW == SGiven(SMem(pp, U("wallets"))) && Parse(pp).hasE == SGiven(SMem(pp, U("events"))) && Parse(pp).flags == SFlagsIn(pp)
  ensures Parse(pp).POk? ==> Parse(pp).profile == (if SGiven(SMem(pp, U("profile"))) then SStr(SMem(pp, U("profile"))) else U("generic_omnibus")) && Parse(pp).asOf == (if SGiven(SMem(pp, U("as_of"))) then AText(SStr(SMem(pp, U("as_of")))) else NoText)
  ensures Parse(pp).POk? ==> Parse(pp).tol == (if SGiven(SMem(pp, U("tolerance_units"))) then SNum(SMem(pp, U("tolerance_units"))).Floor else 0) && Parse(pp).tol >= 0
  ensures Parse(pp).POk? ==> Parse(pp).om == (if SGiven(SMem(pp, U("omnibus_balance"))) then AnInt(DecVal(STrim(SStr(SMem(pp, U("omnibus_balance")))))) else NoInt) && Parse(pp).bk == (if SGiven(SMem(pp, U("book_entry_position"))) then AnInt(DecVal(STrim(SStr(SMem(pp, U("book_entry_position")))))) else NoInt)
{
  ParseSpecRefusal(pp);
  ParseSpecLists(pp);
  ParseSpecHead(pp);
  ParseSpecBalances(pp);
}

lemma TallyEq(ws: seq<W>) ensures Tally(ws).0 == SSum(ws) && Tally(ws).1 == SReg(ws) && Tally(ws).2 == |ws| - SReg(ws) && Tally(ws).3 == SHold(ws) decreases |ws| { if |ws| > 0 { TallyEq(ws[1..]); } }
lemma KindEq(es: seq<E>) ensures KindCounts(es) == (SKind(es, "mint"), SKind(es, "burn"), SKind(es, "forced_transfer"), SKind(es, "transfer")) decreases |es| { if |es| > 0 { KindEq(es[1..]); } }

ghost predicate Sorted(l: seq<E>) { forall i, j :: 0 <= i < j < |l| ==> l[i].sq <= l[j].sq }
lemma InsProps(e: E, l: seq<E>) requires Sorted(l) ensures Sorted(Ins(e, l)) && multiset(Ins(e, l)) == multiset(l) + multiset{e} && |Ins(e, l)| == |l| + 1 decreases |l| {
  if |l| > 0 && e.sq > l[0].sq {
    InsProps(e, l[1..]);
    var r := Ins(e, l[1..]);
    assert l == [l[0]] + l[1..];
    forall x | x in r ensures l[0].sq <= x.sq { assert x in multiset(r); assert x == e || x in multiset(l[1..]); if x != e { var k :| 0 <= k < |l[1..]| && l[1..][k] == x; assert l[k + 1] == x; } }
    assert forall j :: 0 <= j < |r| ==> r[j] in r;
  }
}
lemma SortProps(l: seq<E>) ensures SSortOf(Sort(l), l) && |Sort(l)| == |l| decreases |l| {
  if |l| > 0 { SortProps(l[1..]); InsProps(l[0], Sort(l[1..])); assert l == [l[0]] + l[1..]; }
}
lemma ChainSnoc(H: seq<int> -> seq<int>, l: seq<E>, e: E, prev: MText) ensures Chain(H, l + [e], prev) == AText(SDig(H, SPre(Chain(H, l, prev), e))) decreases |l| {
  if |l| > 0 { assert (l + [e])[1..] == l[1..] + [e]; ChainSnoc(H, l[1..], e, AText(SDig(H, SPre(prev, l[0])))); }
}
lemma ChainHead(H: seq<int> -> seq<int>, l: seq<E>) ensures Chain(H, l, NoText) == SHead(H, l) decreases |l| {
  if |l| > 0 { var n := |l| - 1; ChainHead(H, l[..n]); assert l == l[..n] + [l[n]]; ChainSnoc(H, l[..n], l[n], NoText); }
}
lemma G0(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); o.verdict == U("refused") <==> SRef(pp).ARef?
  ensures var o := Compute(pp, H); SRef(pp).ARef? ==> o.because == AText(SRef(pp).r.because) && o.field == AText(SRef(pp).r.field)
  ensures var o := Compute(pp, H); SRef(pp).ARef? ==> o.profile == NoText && o.asOf == NoText && o.tol == NoInt && o.omnibus == NoInt && o.book == NoInt && o.wc == NoInt && o.rc == NoInt && o.uh == NoInt && o.sum == NoInt && o.legs == NoLegs && o.head == NoText && o.ec == NoInt && o.counts == NoCounts && o.warnings == [U("INPUT_REFUSED")]
  ensures var o := Compute(pp, H); o.evidence == JObj([(U("record_type"), JStr(U("omnibus_token_reconciliation"))), (U("tool_id"), JStr(U("art-828-reconcile-omnibus-token-position"))), (U("tool_version"), JStr(U("1.0.0"))), (U("method"), JStr(U("declared_state_recompute"))), (U("balances_caller_asserted"), JBool(true)), (U("reads_no_ledger"), JBool(true)), (U("arithmetic_only"), JBool(true)), (U("pii_carried"), JBool(false)), (U("refused"), JBool(SRef(pp).ARef?))])
  ensures var o := Compute(pp, H); o.manual <==> |o.warnings| > 0
  ensures var o := Compute(pp, H); SRef(pp).NoRef? ==> o.because == NoText && o.field == NoText
{
  reveal Compute(); ParseSpec(pp);
  var q := Parse(pp);
  if q.POk? { TallyEq(q.ws); KindEq(q.es); SortProps(q.es); ChainHead(H, Sort(q.es)); }
}

lemma G1(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); SRef(pp).NoRef? ==> o.profile == AText(if SGiven(SMem(pp, U("profile"))) then SStr(SMem(pp, U("profile"))) else U("generic_omnibus"))
  ensures var o := Compute(pp, H); SRef(pp).NoRef? ==> o.asOf == (if SGiven(SMem(pp, U("as_of"))) then AText(SStr(SMem(pp, U("as_of")))) else NoText)
  ensures var o := Compute(pp, H); SRef(pp).NoRef? ==> o.tol == AnInt(if SGiven(SMem(pp, U("tolerance_units"))) then SNum(SMem(pp, U("tolerance_units"))).Floor else 0)
  ensures var o := Compute(pp, H); SRef(pp).NoRef? ==> o.omnibus == (if SGiven(SMem(pp, U("omnibus_balance"))) then AnInt(DecVal(STrim(SStr(SMem(pp, U("omnibus_balance")))))) else NoInt)
  ensures var o := Compute(pp, H); SRef(pp).NoRef? ==> o.book == (if SGiven(SMem(pp, U("book_entry_position"))) then AnInt(DecVal(STrim(SStr(SMem(pp, U("book_entry_position")))))) else NoInt)
  ensures var o := Compute(pp, H); SRef(pp).NoRef? ==> o.wc == (if SGiven(SMem(pp, U("wallets"))) then AnInt(|SArr(SMem(pp, U("wallets")))|) else NoInt)
{
  reveal Compute(); ParseSpec(pp);
  var q := Parse(pp);
  if q.POk? { TallyEq(q.ws); KindEq(q.es); SortProps(q.es); ChainHead(H, Sort(q.es)); }
}

lemma G2(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); SRef(pp).NoRef? ==> o.rc == (if o.wc.AnInt? then AnInt(SReg(SWs(pp))) else NoInt)
  ensures var o := Compute(pp, H); o.uc == (if o.wc.AnInt? && o.rc.AnInt? then AnInt(o.wc.n - o.rc.n) else NoInt)
  ensures var o := Compute(pp, H); SRef(pp).NoRef? ==> o.uh == (if o.wc.AnInt? then AnInt(SHold(SWs(pp))) else NoInt)
  ensures var o := Compute(pp, H); SRef(pp).NoRef? ==> o.sum == (if o.wc.AnInt? then AnInt(SSum(SWs(pp))) else NoInt)
  ensures var o := Compute(pp, H); SRef(pp).NoRef? ==> o.legs.Legs? && (o.legs.wl <==> o.omnibus.AnInt? && o.wc.AnInt?) && (o.legs.bl <==> o.omnibus.AnInt? && o.book.AnInt?)
{
  reveal Compute(); ParseSpec(pp);
  var q := Parse(pp);
  if q.POk? { TallyEq(q.ws); KindEq(q.es); SortProps(q.es); ChainHead(H, Sort(q.es)); }
}

lemma G3(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); o.dW == (if o.legs.Legs? && o.legs.wl && o.omnibus.AnInt? && o.sum.AnInt? then AnInt(o.omnibus.n - o.sum.n) else NoInt)
  ensures var o := Compute(pp, H); o.dB == (if o.legs.Legs? && o.legs.bl && o.omnibus.AnInt? && o.book.AnInt? then AnInt(o.omnibus.n - o.book.n) else NoInt)
  ensures var o := Compute(pp, H); o.legs.Legs? ==> o.legs.ww == (if o.dW.AnInt? && o.tol.AnInt? then ABool(SAbs(o.dW.n) <= o.tol.n) else NoBool)
  ensures var o := Compute(pp, H); o.legs.Legs? ==> o.legs.wb == (if o.dB.AnInt? && o.tol.AnInt? then ABool(SAbs(o.dB.n) <= o.tol.n) else NoBool)
  ensures var o := Compute(pp, H); SRef(pp).NoRef? ==> o.warnings == SFlagsIn(pp) + (if o.profile == AText(U("dtc_dts")) && o.uh.AnInt? && o.uh.n > 0 then [U("UNREGISTERED_WALLET_BALANCE")] else [])
  ensures var o := Compute(pp, H); SRef(pp).NoRef? && o.legs.Legs? ==> o.verdict == (if !o.legs.wl && !o.legs.bl then U("UNDECIDABLE") else if o.legs.ww == ABool(false) || o.legs.wb == ABool(false) || U("UNREGISTERED_WALLET_BALANCE") in o.warnings then U("MISMATCH") else U("RECONCILED"))
{
  reveal Compute(); ParseSpec(pp);
  var q := Parse(pp);
  if q.POk? { TallyEq(q.ws); KindEq(q.es); SortProps(q.es); ChainHead(H, Sort(q.es)); }
}

lemma G4(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); SRef(pp).NoRef? ==> o.ec == (if SGiven(SMem(pp, U("events"))) then AnInt(|SArr(SMem(pp, U("events")))|) else NoInt)
  ensures var o := Compute(pp, H); SRef(pp).NoRef? ==> o.counts == (if o.ec.AnInt? then Counts(SKind(SEs(pp), "mint"), SKind(SEs(pp), "burn"), SKind(SEs(pp), "forced_transfer"), SKind(SEs(pp), "transfer")) else NoCounts)
  ensures var o := Compute(pp, H); o.ftc == (if o.counts.Counts? then AnInt(o.counts.forced) else NoInt)
  ensures var o := Compute(pp, H); SRef(pp).NoRef? ==> exists sl :: SSortOf(sl, SEs(pp)) && o.head == SHead(H, sl)
{
  reveal Compute(); ParseSpec(pp);
  var q := Parse(pp);
  if q.POk? { TallyEq(q.ws); KindEq(q.es); SortProps(q.es); ChainHead(H, Sort(q.es)); }
}

method TwinCompute(pp: Opt, H: seq<int> -> seq<int>) returns (o: Out)
  ensures o.verdict == U("refused") <==> SRef(pp).ARef?
  ensures SRef(pp).ARef? ==> o.because == AText(SRef(pp).r.because) && o.field == AText(SRef(pp).r.field)
  ensures SRef(pp).ARef? ==> o.profile == NoText && o.asOf == NoText && o.tol == NoInt && o.omnibus == NoInt && o.book == NoInt && o.wc == NoInt && o.rc == NoInt && o.uh == NoInt && o.sum == NoInt && o.legs == NoLegs && o.head == NoText && o.ec == NoInt && o.counts == NoCounts && o.warnings == [U("INPUT_REFUSED")]
  ensures o.evidence == JObj([(U("record_type"), JStr(U("omnibus_token_reconciliation"))), (U("tool_id"), JStr(U("art-828-reconcile-omnibus-token-position"))), (U("tool_version"), JStr(U("1.0.0"))), (U("method"), JStr(U("declared_state_recompute"))), (U("balances_caller_asserted"), JBool(true)), (U("reads_no_ledger"), JBool(true)), (U("arithmetic_only"), JBool(true)), (U("pii_carried"), JBool(false)), (U("refused"), JBool(SRef(pp).ARef?))])
  ensures o.manual <==> |o.warnings| > 0
  ensures SRef(pp).NoRef? ==> o.because == NoText && o.field == NoText
  ensures SRef(pp).NoRef? ==> o.profile == AText(if SGiven(SMem(pp, U("profile"))) then SStr(SMem(pp, U("profile"))) else U("generic_omnibus"))
  ensures SRef(pp).NoRef? ==> o.asOf == (if SGiven(SMem(pp, U("as_of"))) then AText(SStr(SMem(pp, U("as_of")))) else NoText)
  ensures SRef(pp).NoRef? ==> o.tol == AnInt(if SGiven(SMem(pp, U("tolerance_units"))) then SNum(SMem(pp, U("tolerance_units"))).Floor else 0)
  ensures SRef(pp).NoRef? ==> o.omnibus == (if SGiven(SMem(pp, U("omnibus_balance"))) then AnInt(DecVal(STrim(SStr(SMem(pp, U("omnibus_balance")))))) else NoInt)
  ensures SRef(pp).NoRef? ==> o.book == (if SGiven(SMem(pp, U("book_entry_position"))) then AnInt(DecVal(STrim(SStr(SMem(pp, U("book_entry_position")))))) else NoInt)
  ensures SRef(pp).NoRef? ==> o.wc == (if SGiven(SMem(pp, U("wallets"))) then AnInt(|SArr(SMem(pp, U("wallets")))|) else NoInt)
  ensures SRef(pp).NoRef? ==> o.rc == (if o.wc.AnInt? then AnInt(SReg(SWs(pp))) else NoInt)
  ensures o.uc == (if o.wc.AnInt? && o.rc.AnInt? then AnInt(o.wc.n - o.rc.n) else NoInt)
  ensures SRef(pp).NoRef? ==> o.uh == (if o.wc.AnInt? then AnInt(SHold(SWs(pp))) else NoInt)
  ensures SRef(pp).NoRef? ==> o.sum == (if o.wc.AnInt? then AnInt(SSum(SWs(pp))) else NoInt)
  ensures SRef(pp).NoRef? ==> o.legs.Legs? && (o.legs.wl <==> o.omnibus.AnInt? && o.wc.AnInt?) && (o.legs.bl <==> o.omnibus.AnInt? && o.book.AnInt?)
  ensures o.dW == (if o.legs.Legs? && o.legs.wl && o.omnibus.AnInt? && o.sum.AnInt? then AnInt(o.omnibus.n - o.sum.n) else NoInt)
  ensures o.dB == (if o.legs.Legs? && o.legs.bl && o.omnibus.AnInt? && o.book.AnInt? then AnInt(o.omnibus.n - o.book.n) else NoInt)
  ensures o.legs.Legs? ==> o.legs.ww == (if o.dW.AnInt? && o.tol.AnInt? then ABool(SAbs(o.dW.n) <= o.tol.n) else NoBool)
  ensures o.legs.Legs? ==> o.legs.wb == (if o.dB.AnInt? && o.tol.AnInt? then ABool(SAbs(o.dB.n) <= o.tol.n) else NoBool)
  ensures SRef(pp).NoRef? ==> o.warnings == SFlagsIn(pp) + (if o.profile == AText(U("dtc_dts")) && o.uh.AnInt? && o.uh.n > 0 then [U("UNREGISTERED_WALLET_BALANCE")] else [])
  ensures SRef(pp).NoRef? && o.legs.Legs? ==> o.verdict == (if !o.legs.wl && !o.legs.bl then U("UNDECIDABLE") else if o.legs.ww == ABool(false) || o.legs.wb == ABool(false) || U("UNREGISTERED_WALLET_BALANCE") in o.warnings then U("MISMATCH") else U("RECONCILED"))
  ensures SRef(pp).NoRef? ==> o.ec == (if SGiven(SMem(pp, U("events"))) then AnInt(|SArr(SMem(pp, U("events")))|) else NoInt)
  ensures SRef(pp).NoRef? ==> o.counts == (if o.ec.AnInt? then Counts(SKind(SEs(pp), "mint"), SKind(SEs(pp), "burn"), SKind(SEs(pp), "forced_transfer"), SKind(SEs(pp), "transfer")) else NoCounts)
  ensures o.ftc == (if o.counts.Counts? then AnInt(o.counts.forced) else NoInt)
  ensures SRef(pp).NoRef? ==> exists sl :: SSortOf(sl, SEs(pp)) && o.head == SHead(H, sl)
{
  G0(pp, H);
  G1(pp, H);
  G2(pp, H);
  G3(pp, H);
  G4(pp, H);
  o := Compute(pp, H);
}

method TwinComputeFull(pp: Opt, H: seq<int> -> seq<int>) returns (o: Out)
{
  o := TwinCompute(pp, H);
}

method AssertSpec(pp: Opt, H: seq<int> -> seq<int>)
{
  hide *;
  var o := TwinCompute(pp, H);
  assert o.verdict == U("refused") <==> SRef(pp).ARef?;
  assert SRef(pp).ARef? ==> o.because == AText(SRef(pp).r.because) && o.field == AText(SRef(pp).r.field);
  assert SRef(pp).ARef? ==> o.profile == NoText && o.asOf == NoText && o.tol == NoInt && o.omnibus == NoInt && o.book == NoInt && o.wc == NoInt && o.rc == NoInt && o.uh == NoInt && o.sum == NoInt && o.legs == NoLegs && o.head == NoText && o.ec == NoInt && o.counts == NoCounts && o.warnings == [U("INPUT_REFUSED")];
  assert o.evidence == JObj([(U("record_type"), JStr(U("omnibus_token_reconciliation"))), (U("tool_id"), JStr(U("art-828-reconcile-omnibus-token-position"))), (U("tool_version"), JStr(U("1.0.0"))), (U("method"), JStr(U("declared_state_recompute"))), (U("balances_caller_asserted"), JBool(true)), (U("reads_no_ledger"), JBool(true)), (U("arithmetic_only"), JBool(true)), (U("pii_carried"), JBool(false)), (U("refused"), JBool(SRef(pp).ARef?))]);
  assert o.manual <==> |o.warnings| > 0;
  assert SRef(pp).NoRef? ==> o.because == NoText && o.field == NoText;
  assert SRef(pp).NoRef? ==> o.profile == AText(if SGiven(SMem(pp, U("profile"))) then SStr(SMem(pp, U("profile"))) else U("generic_omnibus"));
  assert SRef(pp).NoRef? ==> o.asOf == (if SGiven(SMem(pp, U("as_of"))) then AText(SStr(SMem(pp, U("as_of")))) else NoText);
  assert SRef(pp).NoRef? ==> o.tol == AnInt(if SGiven(SMem(pp, U("tolerance_units"))) then SNum(SMem(pp, U("tolerance_units"))).Floor else 0);
  assert SRef(pp).NoRef? ==> o.omnibus == (if SGiven(SMem(pp, U("omnibus_balance"))) then AnInt(DecVal(STrim(SStr(SMem(pp, U("omnibus_balance")))))) else NoInt);
  assert SRef(pp).NoRef? ==> o.book == (if SGiven(SMem(pp, U("book_entry_position"))) then AnInt(DecVal(STrim(SStr(SMem(pp, U("book_entry_position")))))) else NoInt);
  assert SRef(pp).NoRef? ==> o.wc == (if SGiven(SMem(pp, U("wallets"))) then AnInt(|SArr(SMem(pp, U("wallets")))|) else NoInt);
  assert SRef(pp).NoRef? ==> o.rc == (if o.wc.AnInt? then AnInt(SReg(SWs(pp))) else NoInt);
  assert o.uc == (if o.wc.AnInt? && o.rc.AnInt? then AnInt(o.wc.n - o.rc.n) else NoInt);
  assert SRef(pp).NoRef? ==> o.uh == (if o.wc.AnInt? then AnInt(SHold(SWs(pp))) else NoInt);
  assert SRef(pp).NoRef? ==> o.sum == (if o.wc.AnInt? then AnInt(SSum(SWs(pp))) else NoInt);
  assert SRef(pp).NoRef? ==> o.legs.Legs? && (o.legs.wl <==> o.omnibus.AnInt? && o.wc.AnInt?) && (o.legs.bl <==> o.omnibus.AnInt? && o.book.AnInt?);
  assert o.dW == (if o.legs.Legs? && o.legs.wl && o.omnibus.AnInt? && o.sum.AnInt? then AnInt(o.omnibus.n - o.sum.n) else NoInt);
  assert o.dB == (if o.legs.Legs? && o.legs.bl && o.omnibus.AnInt? && o.book.AnInt? then AnInt(o.omnibus.n - o.book.n) else NoInt);
  assert o.legs.Legs? ==> o.legs.ww == (if o.dW.AnInt? && o.tol.AnInt? then ABool(SAbs(o.dW.n) <= o.tol.n) else NoBool);
  assert o.legs.Legs? ==> o.legs.wb == (if o.dB.AnInt? && o.tol.AnInt? then ABool(SAbs(o.dB.n) <= o.tol.n) else NoBool);
  assert SRef(pp).NoRef? ==> o.warnings == SFlagsIn(pp) + (if o.profile == AText(U("dtc_dts")) && o.uh.AnInt? && o.uh.n > 0 then [U("UNREGISTERED_WALLET_BALANCE")] else []);
  assert SRef(pp).NoRef? && o.legs.Legs? ==> o.verdict == (if !o.legs.wl && !o.legs.bl then U("UNDECIDABLE") else if o.legs.ww == ABool(false) || o.legs.wb == ABool(false) || U("UNREGISTERED_WALLET_BALANCE") in o.warnings then U("MISMATCH") else U("RECONCILED"));
  assert SRef(pp).NoRef? ==> o.ec == (if SGiven(SMem(pp, U("events"))) then AnInt(|SArr(SMem(pp, U("events")))|) else NoInt);
  assert SRef(pp).NoRef? ==> o.counts == (if o.ec.AnInt? then Counts(SKind(SEs(pp), "mint"), SKind(SEs(pp), "burn"), SKind(SEs(pp), "forced_transfer"), SKind(SEs(pp), "transfer")) else NoCounts);
  assert o.ftc == (if o.counts.Counts? then AnInt(o.counts.forced) else NoInt);
  assert SRef(pp).NoRef? ==> exists sl :: SSortOf(sl, SEs(pp)) && o.head == SHead(H, sl);
}

// ---- witnesses ----
method WitnessRefused()
{
  var pp := Some(JObj([(U("profile"), JStr(U("x")))]));
  var H := (b: seq<int>) => b;
  var o := TwinCompute(pp, H);
  reveal SRef(); reveal SMem(); reveal SMemJ();
  assert SMem(pp, U("profile")) == Some(JStr(U("x")));
  assert U("x") != U("dtc_dts") && U("x") != U("generic_omnibus");
  assert SRef(pp) == ARef(Ref(U("profile"), U("profile_not_in_declared_enum")));
  assert o.verdict == U("refused") && o.field == AText(U("profile")) && o.because == AText(U("profile_not_in_declared_enum")) && o.manual;
}

method WitnessBookLeg()
{
  var pp := Some(JObj([(U("omnibus_balance"), JStr(U("5"))), (U("book_entry_position"), JStr(U("7")))]));
  var H := (b: seq<int>) => b;
  var o := TwinCompute(pp, H);
  reveal SRef(); reveal SMem(); reveal SMemJ(); reveal SUnits(); reveal STrim(); reveal SFlagsIn();
  assert U("omnibus_balance")[0] != U("tolerance_units")[0];
  assert SMem(pp, U("profile")) == None && SMem(pp, U("as_of")) == None && SMem(pp, U("tolerance_units")) == None && SMem(pp, U("wallets")) == None && SMem(pp, U("events")) == None;
  assert SMem(pp, U("omnibus_balance")) == Some(JStr(U("5"))) && SMem(pp, U("book_entry_position")) == Some(JStr(U("7")));
  assert STrim(U("5")) == U("5") && STrim(U("7")) == U("7");
  assert SUnits(Some(JStr(U("5")))) == ROk(5, U("5")) && SUnits(Some(JStr(U("7")))) == ROk(7, U("7"));
  assert SRef(pp) == NoRef;
  assert o.omnibus == AnInt(5) && o.book == AnInt(7) && o.dB == AnInt(-2) && o.dW == NoInt;
  assert o.legs.wb == ABool(false) && o.verdict == U("MISMATCH");
  assert o.warnings == [U("PROFILE_ABSENT"), U("AS_OF_ABSENT"), U("WALLET_LEG_ABSENT"), U("EVENTS_ABSENT")];
}
