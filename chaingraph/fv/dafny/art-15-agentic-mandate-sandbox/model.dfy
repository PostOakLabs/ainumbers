// Target: art-15-agentic-mandate-sandbox
//
// Model of compute(pp).output_payload. The 22 raw fields of pp are tagged as J;
// every type test, default, JavaScript parseFloat / parseInt coercion, rounding
// to the nearest double, Number-to-text step and MCC filter is made here.
// Money is the exact value of a double held as `real`. NO float types.
// Clause ids: SPEC S1-S21 are AGREED in spec-reconciled.md.

// Long text and the MCC tables, exported so that no proof carries the literals.
module Text {
  export provides SCHEMA, NOTE, PREFIX, CODES, DEFAULTS, Facts

  const SCHEMA: seq<char> := "AP2-Agentic-Mandate"
  const PREFIX: seq<char> := "MANDATE-art-15-agentic-mandate-sandbox-"
  const NOTE: seq<char> := "Deterministic Agent Guardrail Mandate skeleton built from declared spend caps, velocity rules, time windows and approval thresholds. The browser tool additionally runs an interactive randomized synthetic-transaction simulator against this mandate; that exploratory step is not part of this deterministic server artifact."
  const CODES: seq<seq<char>> := ["5411", "5541", "5912", "5812", "5311", "7011", "4511", "7512", "4814", "7372", "8011", "4900", "6010", "6051", "7995", "5999"]
  const DEFAULTS: seq<seq<char>> := ["5411", "5541", "5912", "5812", "5311", "7011", "4511", "7512", "4814", "7372", "8011", "4900", "6010", "5999"]

  lemma Facts()
    ensures |CODES| == 16 && |DEFAULTS| == 14
    ensures forall c :: c in DEFAULTS ==> c in CODES
  {
  }
}
import opened Text

// 2^52 and 2^53, the bounds of a double's significand.
const TWO52: int := 4503599627370496
const TWO53: int := 9007199254740992

// JNum carries the exact value of a finite number and its String(x) text.
// JHole is a missing array slot. JHost is a value JSON cannot express.
datatype J =
  | JUndef
  | JNull
  | JBool(b: bool)
  | JNum(x: real, text: seq<char>)
  | JNonFinite
  | JStr(s: seq<char>)
  | JArr(items: seq<J>)
  | JObj
  | JHole
  | JHost

datatype In = In(
  capSingle: J, capDaily: J, capMonthly: J, capFlag: J,
  velHour: J, velDay: J, velCooldown: J,
  timeStart: J, timeEnd: J,
  allowWeekend: J, blockHoliday: J,
  singleSig: J, dualSig: J, boardSig: J,
  approvalTimeout: J,
  rail: J, origJurisdiction: J, destJurisdiction: J,
  kycCheck: J, ofacCheck: J,
  activeMCCs: J
)

// One rejected_inputs entry; index points at the supplied element.
datatype Rej = Rej(place: seq<char>, reason: seq<char>, index: int)

datatype Out = Out(
  single_amount: real,
  daily_amount: real,
  monthly_amount: real,
  flag_amount: real,
  vel_hour: int,
  vel_day: int,
  vel_cooldown: int,
  timeout_minutes: int,
  single_sig_auto: bool,
  dual_sig_required: bool,
  board_approval_gate: bool,
  allow_weekends: bool,
  block_holidays: bool,
  kyc_check: bool,
  ofac_screen: bool,
  single_rounded: int,
  daily_rounded: int,
  flag_rounded: int,
  rejected_count: int,
  allowlist_length: int,
  blocklist_length: int,
  mandate_id: seq<char>,
  schema: seq<char>,
  rail: seq<char>,
  origin: seq<char>,
  destination: seq<char>,
  currency: seq<char>,
  allowlist: seq<seq<char>>,
  blocklist: seq<seq<char>>,
  allowed_utc: seq<char>,
  rejected_inputs: seq<Rej>,
  note: seq<char>,
  out_of_domain: bool
)

// ---- Math.round ----

function {:opaque} roundHalf(v: real): int
{
  (v + 0.5).Floor
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma RoundHalfMono(a: real, b: real)
  requires a <= b
  ensures roundHalf(a) <= roundHalf(b)
{
  reveal roundHalf();
  assert a + 0.5 <= b + 0.5;
  FloorMono(a + 0.5, b + 0.5);
}

lemma RoundHalfInt(n: int)
  ensures roundHalf(n as real) == n
{
  reveal roundHalf();
  assert ((n as real) + 0.5).Floor == n;
}

lemma RoundHalfBounds(v: real)
  ensures roundHalf(v) as real - 0.5 <= v < roundHalf(v) as real + 0.5
{
  reveal roundHalf();
}

// ---- String to number ----

predicate isSpace(c: char)
{
  var k := c as int;
  (9 <= k <= 13) || k == 32 || k == 160 || k == 5760 || (8192 <= k <= 8202) ||
  k == 8232 || k == 8233 || k == 8239 || k == 8287 || k == 12288 || k == 65279
}

function trimL(s: seq<char>): seq<char>
{
  if |s| > 0 && isSpace(s[0]) then trimL(s[1..]) else s
}

predicate isDigit(c: char)
{
  '0' <= c <= '9'
}

// Length of the leading digit run of s, counted from i.
function run(s: seq<char>, i: nat): nat
  requires i <= |s|
  ensures i <= run(s, i) <= |s|
  decreases |s| - i
{
  if i < |s| && isDigit(s[i]) then run(s, i + 1) else i
}

function val(s: seq<char>, i: nat, acc: nat): nat
  requires i <= |s|
  decreases |s| - i
{
  if i == |s| then acc
  else val(s, i + 1, acc * 10 + (if isDigit(s[i]) then s[i] as int - '0' as int else 0))
}

function pow(b: int, e: nat): int
  requires b >= 1
  ensures pow(b, e) >= 1
{
  if e == 0 then 1 else b * pow(b, e - 1)
}

// ---- Round n / d to the nearest double, ties to even ----

datatype Num = Num(fin: bool, x: real)

function scaleDown(n: int, d: int, k: nat): (int, nat)
  decreases 1074 - k
{
  if k < 1074 && n < TWO52 * d then scaleDown(2 * n, d, k + 1) else (n, k)
}

function scaleUp(n: int, d: int, k: nat): (int, nat)
  requires d >= 1
  ensures scaleUp(n, d, k).0 >= 1
  decreases n - d
{
  if n >= TWO53 * d then scaleUp(n, 2 * d, k + 1) else (d, k)
}

function halfEven(n: int, d: int): int
  requires d >= 1
{
  var q := n / d;
  var r := n % d;
  if 2 * r > d || (2 * r == d && q % 2 == 1) then q + 1 else q
}

// fin is false when the value rounds to Infinity.
function toDouble(n: nat, d: int): Num
  requires d >= 1
{
  if n == 0 then Num(true, 0.0)
  else if d == 1 && n <= TWO53 then Num(true, n as real)
  else if n >= TWO53 * d then
    var up := scaleUp(n, d, 0);
    var q := halfEven(n, up.0);
    if up.1 > 971 || (up.1 == 971 && q >= TWO53) then Num(false, 0.0) else Num(true, (q * pow(2, up.1)) as real)
  else
    var dn := scaleDown(n, d, 0);
    Num(true, halfEven(dn.0, d) as real / pow(2, dn.1) as real)
}

function signed(neg: bool, p: Num): Num
{
  if neg then Num(p.fin, -p.x) else p
}

// The exponent part of a decimal literal; 0 when there is none.
function exponent(a: seq<char>): int
{
  if |a| < 2 || (a[0] != 'e' && a[0] != 'E') then 0
  else
    var t := a[1..];
    var u := if t[0] == '-' || t[0] == '+' then t[1..] else t;
    var v: int := val(u[..run(u, 0)], 0, 0);
    if t[0] == '-' then -v else v
}

function scaled(m: nat, e: int, len: nat): Num
{
  if m == 0 then Num(true, 0.0)
  else if e > 400 then Num(false, 0.0)
  else if e < -400 - len then Num(true, 0.0)
  else if e >= 0 then toDouble(m * pow(10, e), 1)
  else toDouble(m, pow(10, -e))
}

// parseFloat without its sign: the longest decimal literal at the start of u.
function unsignedFloat(u: seq<char>): Num
{
  var i := run(u, 0);
  var dot := i < |u| && u[i] == '.';
  var j := if dot then run(u, i + 1) else i;
  var frac := if dot then u[i + 1..j] else [];
  var m := val(u[..i] + frac, 0, 0);
  if i + |frac| == 0 then Num(false, 0.0) else scaled(m, exponent(u[j..]) - |frac|, |u|)
}

// fin is false for NaN and for Infinity: the kernel takes its fallback for both.
function parseF(s: seq<char>): Num
{
  var t := trimL(s);
  if |t| > 0 && (t[0] == '-' || t[0] == '+') then signed(t[0] == '-', unsignedFloat(t[1..]))
  else unsignedFloat(t)
}

function unsignedInt(u: seq<char>): Num
{
  var i := run(u, 0);
  if i == 0 then Num(false, 0.0) else toDouble(val(u[..i], 0, 0), 1)
}

function parseI(s: seq<char>): Num
{
  var t := trimL(s);
  if |t| > 0 && (t[0] == '-' || t[0] == '+') then signed(t[0] == '-', unsignedInt(t[1..]))
  else unsignedInt(t)
}

// The part of String(v) that parseFloat and parseInt can read: an array is its
// elements joined with commas, so only the first one counts. Booleans, null,
// undefined and objects read as NaN, like the empty text.
function headText(v: J): seq<char>
{
  match v
  case JStr(s) => s
  case JNum(_, t) => t
  case JArr(a) => if |a| > 0 then headText(a[0]) else []
  case _ => []
}

function trunc(x: real): int
{
  if x >= 0.0 then x.Floor else -((-x).Floor)
}

// num(v, fallback)
function {:opaque} numOr(v: J, fallback: real): real
{
  if v.JNum? then v.x
  else if v.JNonFinite? then fallback
  else var p := parseF(headText(v)); if p.fin then p.x else fallback
}

// intNum(v, fallback)
function {:opaque} intOr(v: J, fallback: int): int
{
  if v.JNum? then trunc(v.x)
  else if v.JNonFinite? then fallback
  else var p := parseI(headText(v)); if p.fin then trunc(p.x) else fallback
}

function boolOr(v: J, fallback: bool): bool
{
  if v.JBool? then v.b else fallback
}

function strOr(v: J, fallback: seq<char>): seq<char>
{
  if v.JStr? then v.s else fallback
}

// ---- Number to String, for integers ----

function natText(n: nat): seq<char>
{
  if n < 10 then ["0123456789"[n]] else natText(n / 10) + ["0123456789"[n % 10]]
}

function nDigits(n: nat): nat
  ensures nDigits(n) >= 1
{
  if n < 10 then 1 else 1 + nDigits(n / 10)
}

// The integer with the fewest significant digits that reads back as double n.
function shortest(n: nat, k: nat): nat
  decreases 18 - k
{
  if k >= 18 || nDigits(n) <= k then n
  else
    var p := pow(10, nDigits(n) - k);
    var lo: nat := n / p * p;
    var hi: nat := lo + p;
    var okLo := toDouble(lo, 1) == Num(true, n as real);
    var okHi := toDouble(hi, 1) == Num(true, n as real);
    if okLo && okHi then (if n - lo < hi - n || (n - lo == hi - n && (n / p) % 2 == 0) then lo else hi)
    else if okLo then lo
    else if okHi then hi
    else shortest(n, k + 1)
}

function strip(n: nat): nat
{
  if n > 0 && n % 10 == 0 then strip(n / 10) else n
}

function bigText(n: nat): seq<char>
{
  var c := shortest(n, 1);
  if nDigits(c) <= 21 then natText(c)
  else
    var m := natText(strip(c));
    (if |m| > 1 then [m[0]] + "." + m[1..] else m) + "e+" + natText(nDigits(c) - 1)
}

// `${r}` for the integer-valued double r.
function {:opaque} NumText(r: int): seq<char>
{
  if -TWO53 < r < TWO53 then (if r < 0 then "-" + natText(-r) else natText(r))
  else if r < 0 then "-" + bigText(-r)
  else bigText(r)
}

// ---- MCC lists ----

predicate isCode(v: J)
{
  v.JStr? && v.s in CODES
}

function itemsOf(v: J): seq<J>
{
  if v.JArr? then v.items else []
}

function requested(a: seq<J>): seq<seq<char>>
{
  if a == [] then [] else (if isCode(a[0]) then [a[0].s] else []) + requested(a[1..])
}

function rejectedFrom(a: seq<J>, i: nat): seq<Rej>
  requires i <= |a|
  decreases |a| - i
{
  if i == |a| then []
  else (if isCode(a[i]) || a[i].JHole? then [] else [Rej("activeMCCs", "unrecognised MCC code", i)]) + rejectedFrom(a, i + 1)
}

function notIn(all: seq<seq<char>>, active: seq<seq<char>>): seq<seq<char>>
{
  if all == [] then [] else (if all[0] in active then [] else [all[0]]) + notIn(all[1..], active)
}

function {:opaque} activeOf(v: J): seq<seq<char>>
{
  var r := requested(itemsOf(v));
  if |r| > 0 then r else DEFAULTS
}

function {:opaque} rejectedOf(v: J): seq<Rej>
{
  rejectedFrom(itemsOf(v), 0)
}

function {:opaque} blockedOf(v: J): seq<seq<char>>
{
  notIn(CODES, activeOf(v))
}

lemma RequestedFacts(a: seq<J>)
  ensures forall c :: c in requested(a) ==> c in CODES
  ensures forall k :: 0 <= k < |a| && isCode(a[k]) ==> a[k].s in requested(a)
{
  if a != [] {
    RequestedFacts(a[1..]);
    forall k | 0 <= k < |a| && isCode(a[k])
      ensures a[k].s in requested(a)
    {
      if k > 0 {
        assert a[1..][k - 1] == a[k];
      }
    }
  }
}

lemma ActiveFacts(v: J)
  ensures |activeOf(v)| > 0
  ensures forall c :: c in activeOf(v) ==> c in CODES
  ensures forall k :: 0 <= k < |itemsOf(v)| && isCode(itemsOf(v)[k]) ==> itemsOf(v)[k].s in activeOf(v)
{
  reveal activeOf();
  Facts();
  RequestedFacts(itemsOf(v));
}

lemma RejectedFacts(a: seq<J>, i: nat)
  requires i <= |a|
  ensures forall r :: r in rejectedFrom(a, i) ==> i <= r.index < |a| && !isCode(a[r.index]) && !a[r.index].JHole?
  ensures forall k :: i <= k < |a| && !isCode(a[k]) && !a[k].JHole? ==> Rej("activeMCCs", "unrecognised MCC code", k) in rejectedFrom(a, i)
  ensures forall p, q :: 0 <= p < q < |rejectedFrom(a, i)| ==> rejectedFrom(a, i)[p].index < rejectedFrom(a, i)[q].index
  decreases |a| - i
{
  if i < |a| {
    RejectedFacts(a, i + 1);
    var tail := rejectedFrom(a, i + 1);
    assert forall q :: 0 <= q < |tail| ==> tail[q] in tail;
  }
}

lemma NotInFacts(all: seq<seq<char>>, active: seq<seq<char>>)
  ensures forall c :: c in notIn(all, active) <==> c in all && c !in active
{
  if all != [] {
    NotInFacts(all[1..], active);
    assert all == [all[0]] + all[1..];
  }
}

// ---- Domain ----

predicate hasHost(v: J)
{
  match v
  case JHost => true
  case JArr(a) => exists i | 0 <= i < |a| :: hasHost(a[i])
  case _ => false
}

predicate anyHost(p: In)
{
  hasHost(p.capSingle) || hasHost(p.capDaily) || hasHost(p.capMonthly) || hasHost(p.capFlag) ||
  hasHost(p.velHour) || hasHost(p.velDay) || hasHost(p.velCooldown) || hasHost(p.timeStart) || hasHost(p.timeEnd) ||
  hasHost(p.allowWeekend) || hasHost(p.blockHoliday) || hasHost(p.singleSig) || hasHost(p.dualSig) || hasHost(p.boardSig) ||
  hasHost(p.approvalTimeout) || hasHost(p.rail) || hasHost(p.origJurisdiction) || hasHost(p.destJurisdiction) ||
  hasHost(p.kycCheck) || hasHost(p.ofacCheck) || hasHost(p.activeMCCs)
}

// ---- The kernel ----

method TwinCompute(p: In) returns (o: Out)
  // SPEC S1
  ensures o.single_amount == numOr(p.capSingle, 500.0)
  // SPEC S2
  ensures o.daily_amount == numOr(p.capDaily, 2000.0)
  // SPEC S3
  ensures o.monthly_amount == numOr(p.capMonthly, 20000.0)
  // SPEC S4
  ensures o.flag_amount == numOr(p.capFlag, 1000.0)
  // SPEC S5
  ensures o.vel_hour == intOr(p.velHour, 3)
  // SPEC S6
  ensures o.vel_day == intOr(p.velDay, 20)
  // SPEC S7
  ensures o.vel_cooldown == intOr(p.velCooldown, 5)
  // SPEC S8
  ensures o.timeout_minutes == intOr(p.approvalTimeout, 30)
  // SPEC S9
  ensures o.single_sig_auto == boolOr(p.singleSig, true)
  // SPEC S10
  ensures o.dual_sig_required == boolOr(p.dualSig, false)
  // SPEC S11
  ensures o.board_approval_gate == boolOr(p.boardSig, false)
  // SPEC S12
  ensures o.allow_weekends == boolOr(p.allowWeekend, false)
  // SPEC S13
  ensures o.block_holidays == boolOr(p.blockHoliday, true)
  // SPEC S14
  ensures o.kyc_check == boolOr(p.kycCheck, true)
  // SPEC S15
  ensures o.ofac_screen == boolOr(p.ofacCheck, true)
  // SPEC S16
  ensures o.single_rounded == roundHalf(numOr(p.capSingle, 500.0))
  // SPEC S17
  ensures o.daily_rounded == roundHalf(numOr(p.capDaily, 2000.0))
  // SPEC S18
  ensures o.flag_rounded == roundHalf(numOr(p.capFlag, 1000.0))
  // SPEC S19
  ensures o.rejected_count == |rejectedOf(p.activeMCCs)|
  // SPEC S20
  ensures o.allowlist_length == |activeOf(p.activeMCCs)|
  // SPEC S21 (a count derived from S20; the output blocklist is pinned by S24)
  ensures o.blocklist_length == 16 - |activeOf(p.activeMCCs)|
  // SPEC S22
  ensures o.allowlist == activeOf(p.activeMCCs)
  // SPEC S23
  ensures o.rejected_inputs == rejectedOf(p.activeMCCs)
  // SPEC S24
  ensures o.blocklist == blockedOf(p.activeMCCs)
  // SPEC S25
  ensures o.mandate_id == PREFIX + NumText(o.single_rounded) + "-" + NumText(o.daily_rounded) + "-" + NumText(o.flag_rounded)
  // SPEC S26
  ensures o.schema == SCHEMA
  // SPEC S27
  ensures o.note == NOTE
  // SPEC S28
  ensures o.currency == "USD"
  // SPEC S29
  ensures o.rail == strOr(p.rail, "a2a")
  // SPEC S30
  ensures o.origin == strOr(p.origJurisdiction, "US")
  // SPEC S31
  ensures o.destination == strOr(p.destJurisdiction, "US")
  // SPEC S32
  ensures o.allowed_utc == strOr(p.timeStart, "06:00") + "\U{2013}" + strOr(p.timeEnd, "22:00")
  // SPEC I1: each rounded segment is within half a unit of its amount
  ensures o.single_rounded as real - 0.5 <= o.single_amount < o.single_rounded as real + 0.5
  ensures o.daily_rounded as real - 0.5 <= o.daily_amount < o.daily_rounded as real + 0.5
  ensures o.flag_rounded as real - 0.5 <= o.flag_amount < o.flag_rounded as real + 0.5
  // SPEC I2: the two MCC lists split the code table, and the allowlist is never empty
  ensures forall c :: c in o.blocklist <==> c in CODES && c !in o.allowlist
  ensures forall c :: c in o.allowlist ==> c in CODES
  ensures |o.allowlist| > 0
  // SPEC I3: every recognised code supplied is allowed, every other element is reported once, in order
  ensures forall k :: 0 <= k < |itemsOf(p.activeMCCs)| && isCode(itemsOf(p.activeMCCs)[k]) ==> itemsOf(p.activeMCCs)[k].s in o.allowlist
  ensures forall r :: r in o.rejected_inputs ==> 0 <= r.index < |itemsOf(p.activeMCCs)| && !isCode(itemsOf(p.activeMCCs)[r.index])
  ensures forall k :: 0 <= k < |itemsOf(p.activeMCCs)| && !isCode(itemsOf(p.activeMCCs)[k]) && !itemsOf(p.activeMCCs)[k].JHole? ==> Rej("activeMCCs", "unrecognised MCC code", k) in o.rejected_inputs
  ensures forall a, b :: 0 <= a < b < |o.rejected_inputs| ==> o.rejected_inputs[a].index < o.rejected_inputs[b].index
  // SPEC I4
  ensures o.out_of_domain == anyHost(p)
{
  var s := numOr(p.capSingle, 500.0);
  var d := numOr(p.capDaily, 2000.0);
  var m := numOr(p.capMonthly, 20000.0);
  var f := numOr(p.capFlag, 1000.0);
  var rs := roundHalf(s);
  var rd := roundHalf(d);
  var rf := roundHalf(f);
  RoundHalfBounds(s);
  RoundHalfBounds(d);
  RoundHalfBounds(f);
  var active := activeOf(p.activeMCCs);
  var rej := rejectedOf(p.activeMCCs);
  var blocked := blockedOf(p.activeMCCs);
  ActiveFacts(p.activeMCCs);
  assert forall c :: c in blocked <==> c in CODES && c !in active by {
    reveal blockedOf();
    NotInFacts(CODES, active);
  }
  RejectedFacts(itemsOf(p.activeMCCs), 0);
  assert rej == rejectedFrom(itemsOf(p.activeMCCs), 0) by {
    reveal rejectedOf();
  }
  o := Out(s, d, m, f,
    intOr(p.velHour, 3), intOr(p.velDay, 20), intOr(p.velCooldown, 5), intOr(p.approvalTimeout, 30),
    boolOr(p.singleSig, true), boolOr(p.dualSig, false), boolOr(p.boardSig, false),
    boolOr(p.allowWeekend, false), boolOr(p.blockHoliday, true),
    boolOr(p.kycCheck, true), boolOr(p.ofacCheck, true),
    rs, rd, rf, |rej|, |active|, 16 - |active|,
    PREFIX + NumText(rs) + "-" + NumText(rd) + "-" + NumText(rf),
    SCHEMA,
    strOr(p.rail, "a2a"), strOr(p.origJurisdiction, "US"), strOr(p.destJurisdiction, "US"),
    "USD", active, blocked,
    strOr(p.timeStart, "06:00") + "\U{2013}" + strOr(p.timeEnd, "22:00"),
    rej, NOTE, anyHost(p));
}

method TwinComputeFull(p: In) returns (o: Out)
{
  o := TwinCompute(p);
}

method AssertSpec(p: In)
{
  var o := TwinCompute(p);
  assert o.single_amount == numOr(p.capSingle, 500.0);
  assert o.daily_amount == numOr(p.capDaily, 2000.0);
  assert o.monthly_amount == numOr(p.capMonthly, 20000.0);
  assert o.flag_amount == numOr(p.capFlag, 1000.0);
  assert o.vel_hour == intOr(p.velHour, 3);
  assert o.vel_day == intOr(p.velDay, 20);
  assert o.vel_cooldown == intOr(p.velCooldown, 5);
  assert o.timeout_minutes == intOr(p.approvalTimeout, 30);
  assert o.single_sig_auto == boolOr(p.singleSig, true);
  assert o.dual_sig_required == boolOr(p.dualSig, false);
  assert o.board_approval_gate == boolOr(p.boardSig, false);
  assert o.allow_weekends == boolOr(p.allowWeekend, false);
  assert o.block_holidays == boolOr(p.blockHoliday, true);
  assert o.kyc_check == boolOr(p.kycCheck, true);
  assert o.ofac_screen == boolOr(p.ofacCheck, true);
  assert o.single_rounded == roundHalf(numOr(p.capSingle, 500.0));
  assert o.daily_rounded == roundHalf(numOr(p.capDaily, 2000.0));
  assert o.flag_rounded == roundHalf(numOr(p.capFlag, 1000.0));
  assert o.rejected_count == |rejectedOf(p.activeMCCs)|;
  assert o.allowlist_length == |activeOf(p.activeMCCs)|;
  assert o.blocklist_length == 16 - |activeOf(p.activeMCCs)|;
  assert o.allowlist == activeOf(p.activeMCCs);
  assert o.rejected_inputs == rejectedOf(p.activeMCCs);
  assert o.blocklist == blockedOf(p.activeMCCs);
  assert o.mandate_id == PREFIX + NumText(o.single_rounded) + "-" + NumText(o.daily_rounded) + "-" + NumText(o.flag_rounded);
  assert o.schema == SCHEMA;
  assert o.note == NOTE;
  assert o.currency == "USD";
  assert o.rail == strOr(p.rail, "a2a");
  assert o.origin == strOr(p.origJurisdiction, "US");
  assert o.destination == strOr(p.destJurisdiction, "US");
  assert o.allowed_utc == strOr(p.timeStart, "06:00") + "\U{2013}" + strOr(p.timeEnd, "22:00");
  assert o.single_rounded as real - 0.5 <= o.single_amount < o.single_rounded as real + 0.5;
  assert o.daily_rounded as real - 0.5 <= o.daily_amount < o.daily_rounded as real + 0.5;
  assert o.flag_rounded as real - 0.5 <= o.flag_amount < o.flag_rounded as real + 0.5;
  assert forall c :: c in o.blocklist <==> c in CODES && c !in o.allowlist;
  assert forall c :: c in o.allowlist ==> c in CODES;
  assert |o.allowlist| > 0;
  assert forall k :: 0 <= k < |itemsOf(p.activeMCCs)| && isCode(itemsOf(p.activeMCCs)[k]) ==> itemsOf(p.activeMCCs)[k].s in o.allowlist;
  assert forall r :: r in o.rejected_inputs ==> 0 <= r.index < |itemsOf(p.activeMCCs)| && !isCode(itemsOf(p.activeMCCs)[r.index]);
  assert forall k :: 0 <= k < |itemsOf(p.activeMCCs)| && !isCode(itemsOf(p.activeMCCs)[k]) && !itemsOf(p.activeMCCs)[k].JHole? ==> Rej("activeMCCs", "unrecognised MCC code", k) in o.rejected_inputs;
  assert forall a, b :: 0 <= a < b < |o.rejected_inputs| ==> o.rejected_inputs[a].index < o.rejected_inputs[b].index;
  assert o.out_of_domain == anyHost(p);
}

method AssertRoundHalfMono(a: J, b: J, p: In)
  requires numOr(a, 500.0) <= numOr(b, 500.0)
{
  RoundHalfMono(numOr(a, 500.0), numOr(b, 500.0));
  var oa := TwinCompute(p.(capSingle := a));
  var ob := TwinCompute(p.(capSingle := b));
  assert oa.single_rounded <= ob.single_rounded;
}

// ---- Witnesses for the coercions ----

lemma LitTags()
  ensures numOr(JNum(7.5, "7.5"), 1.0) == 7.5
  ensures numOr(JNonFinite, 500.0) == 500.0
  ensures intOr(JNum(-7.5, "-7.5"), 1) == -7
  ensures intOr(JNonFinite, 30) == 30
  ensures headText(JArr([JArr([JStr("7"), JStr("8")])])) == "7"
{
  reveal numOr();
  reveal intOr();
}

lemma LitChars()
  ensures isSpace('\t') && isSpace('\r') && isSpace(' ') && !isSpace('0')
  ensures trimL(" 7") == "7"
  ensures isDigit('0') && isDigit('9') && !isDigit('.')
  ensures halfEven(5, 2) == 2 && halfEven(7, 2) == 4 && halfEven(9, 4) == 2 && halfEven(11, 4) == 3
  ensures toDouble(9007199254740993, 1) == Num(true, 9007199254740992.0)
{
}

lemma LitNumber()
  ensures parseF("-25") == Num(true, -25.0)
  ensures parseI("-25") == Num(true, -25.0)
{
  var t := "-25";
  assert trimL(t) == t && t[1..] == "25";
  var u := "25";
  assert run(u, 2) == 2 && run(u, 1) == 2 && run(u, 0) == 2;
  assert u[..2] == u && u + [] == u && u[2..] == [];
  assert val(u, 2, 25) == 25 && val(u, 1, 2) == 25 && val(u, 0, 0) == 25;
}

lemma LitExponent()
  ensures exponent("e-2") == -2 && exponent("") == 0
  ensures scaled(5, 0, 1) == Num(true, 5.0)
  ensures scaled(1, 401, 1) == Num(false, 0.0)
{
  var a := "e-2";
  assert a[1..] == "-2" && "-2"[1..] == "2";
  assert run("2", 1) == 1 && run("2", 0) == 1 && "2"[..1] == "2";
  assert val("2", 1, 2) == 2 && val("2", 0, 0) == 2;
  assert pow(10, 0) == 1;
}

lemma LitPick()
  ensures boolOr(JBool(true), false) && !boolOr(JBool(false), true) && boolOr(JNull, true) && !boolOr(JStr("true"), false)
  ensures strOr(JStr("a"), "b") == "a" && strOr(JNull, "b") == "b"
  ensures trunc(7.5) == 7 && trunc(-7.5) == -7
  ensures headText(JNum(1.0, "1")) == "1" && headText(JArr([])) == "" && headText(JBool(true)) == ""
  ensures hasHost(JArr([JNull, JHost])) && !hasHost(JObj)
  ensures itemsOf(JStr("5411")) == [] && itemsOf(JArr([JNull])) == [JNull]
{
  var a := [JNull, JHost];
  assert hasHost(a[1]);
}

lemma LitText()
  ensures natText(105) == "105"
  ensures NumText(-7) == "-7"
  ensures strip(1200) == 12 && nDigits(1200) == 4
{
  reveal NumText();
  assert natText(10) == "10";
}
