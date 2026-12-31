// Exact-integer twin of the response evidence pack calculation. The caller
// supplies a policy_parameters value, a letter date, asserted annual exposure,
// upstream results, disputed employee identifiers and an attestation; the tool
// value as a RawJson tree (JS numbers by their exact IEEE-754 binary64 bit
// pattern); Dafny makes every decision (IEEE finite gate, type gates, JS trim,
// ISO civil date parsing, Hinnant day arithmetic, response deadline, error
// priority, IEEE-754 round-to-nearest-even exposure delta, named-human
// attestation closure, disputed count and out-of-domain detection) and returns
// Out, which the driver shapes into output_payload only. compliance_flags is
// never returned.

datatype RawJson =
  JMissing | JNull | JBool(b: bool) | JStr(s: seq<char>) | JNum(bits: int)
  | JArr(items: seq<RawJson>) | JObj(fields: seq<(seq<char>, RawJson)>) | JExotic | JCyclic

datatype OptStr = NoStr | HasStr(s: seq<char>)
datatype OptInt = NoInt | HasInt(v: int)
datatype OptNum = NoNum | HasNum(bits: int)
datatype Attestation = Attestation(status: seq<char>, signer_name: OptStr, signer_title: OptStr, signed_at: OptStr)

datatype Out = Out(
  letter_date: OptStr,
  response_window_days: int,
  response_window_source: seq<char>,
  response_deadline: OptStr,
  recomputed_exposure_annual: OptNum,
  irs_asserted_esrp_annual: OptNum,
  exposure_delta: OptNum,
  disputed_employee_count: int,
  attestation: Attestation,
  error: OptStr,
  outOfDomain: bool)

const WINDOW_DAYS: int := 30
const WINDOW_SOURCE: seq<char> := "DRAFT-PIN 30 days (traditional Letter 226J response period; unconfirmed 90-day reports as of 2026-07-13 not yet reconciled to a cited Rev. Proc.)"
const E_DATE: seq<char> := "missing_or_malformed_letter_date"
const E_ESRP: seq<char> := "missing_irs_asserted_esrp_annual"
const E_UPSTREAM: seq<char> := "missing_upstream_affordability_or_esrp_result"
const ST_CLOSED: seq<char> := "closed"
const ST_PENDING: seq<char> := "pending_named_human_closure"
const K_LETTER: seq<char> := "letter_date"
const K_ASSERTED: seq<char> := "irs_asserted_esrp_annual"
const K_AFF: seq<char> := "affordability_result"
const K_ESRP: seq<char> := "esrp_result"
const K_CTRL: seq<char> := "controlling_exposure_annual"
const K_DISPUTED: seq<char> := "disputed_employee_ids"
const K_ATTEST: seq<char> := "attestation"
const K_NAME: seq<char> := "name"
const K_TITLE: seq<char> := "title"
const K_TIMESTAMP: seq<char> := "timestamp"

// ---------------- JSON primitives ----------------

function {:fuel 8} GetField(fs: seq<(seq<char>, RawJson)>, k: seq<char>): RawJson
  decreases |fs|
{
  if |fs| == 0 then JMissing
  else if fs[0].0 == k then fs[0].1
  else GetField(fs[1..], k)
}

function PpFields(inp: RawJson): seq<(seq<char>, RawJson)>
{ if inp.JObj? then inp.fields else [] }

function NumOf(j: RawJson): OptNum
{ if j.JNum? && IsFiniteNum(j.bits) then HasNum(j.bits) else NoNum }

function IsWsCode(c: char): bool {
  var x := c as int;
  x == 9 || x == 10 || x == 11 || x == 12 || x == 13 || x == 32 || x == 160
  || (x >= 0x2000 && x <= 0x200A) || x == 0x2028 || x == 0x2029 || x == 0x202F
  || x == 0x205F || x == 0x3000 || x == 0xFEFF
}

function Trim(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then []
  else if IsWsCode(s[0]) then Trim(s[1..])
  else if IsWsCode(s[|s|-1]) then Trim(s[0..|s|-1])
  else s
}

function TrimNonEmpty(j: RawJson): OptStr {
  if j.JStr? then
    var t := Trim(j.s);
    if |t| > 0 then HasStr(t) else NoStr
  else NoStr
}

function AttestationVerdict(j: RawJson): Attestation {
  if !j.JObj? then Attestation(ST_PENDING, NoStr, NoStr, NoStr)
  else
    var fs := j.fields;
    var name := TrimNonEmpty(GetField(fs, K_NAME));
    var title := TrimNonEmpty(GetField(fs, K_TITLE));
    var ts := TrimNonEmpty(GetField(fs, K_TIMESTAMP));
    if name.HasStr? && title.HasStr? && ts.HasStr? then Attestation(ST_CLOSED, name, title, ts)
    else Attestation(ST_PENDING, name, title, ts)
}

// ---------------- IEEE-754 binary64 as exact integers ----------------
// Every JS number is tagged by its 64-bit IEEE bit pattern (0 <= bits < 2^64).
// A finite bit pattern decodes to (-1)^s * mant * 2^exp with mant <= 2^53-1
// and exp in [-1074, 971]. The kernel's num() gate is typeof === 'number' &&
// Number.isFinite, i.e. exponent field != 2047 (rejects NaN and +/-Infinity).
// exposureDelta = recomputedExposure - irsAssertedEsrp is IEEE-754 binary64
// round-to-nearest-even subtraction, reproduced exactly on integer mantissas.

const P52: int := 4503599627370496      // 2^52
const P53: int := 9007199254740992      // 2^53
const P63: int := 9223372036854775808   // 2^63

function ExpField(bits: int): int { (bits / P52) % 2048 }
function IsFiniteNum(bits: int): bool { ExpField(bits) != 2047 }

function Pow2(k: int): int
  requires k >= 0
  decreases k
{ if k == 0 then 1 else 2 * Pow2(k - 1) }

function BitLen10(u: int): int
  requires 1 <= u < 1024
  decreases u
{ if u == 1 then 0 else 1 + BitLen10(u / 2) }

function BitLen(u: int): int
  requires u >= 1
  decreases u
{
  if u < 1024 then BitLen10(u)
  else if u < 1048576 then 10 + BitLen10(u / 1024)
  else if u < 1073741824 then 20 + BitLen10(u / 1048576)
  else 30 + BitLen(u / 1073741824)
}

function Decode(bits: int): (int, int, int) {
  var neg := if bits >= P63 then -1 else 1;
  var ef := ExpField(bits);
  var frac := bits % P52;
  if ef == 0 then (neg, frac, -1074)
  else (neg, P52 + frac, ef - 1075)
}

function ScaledVal(bits: int): int {
  var d := Decode(bits);
  var k := d.2 + 1074;
  if k >= 0 then d.0 * d.1 * Pow2(k) else 0
}

lemma Pow2Pos(k: int)
  requires k >= 0
  ensures Pow2(k) >= 1
{ if k > 0 { Pow2Pos(k - 1); } }

lemma Pow2Unfold(k: int)
  requires k >= 1
  ensures Pow2(k) == 2 * Pow2(k - 1)
{ }

function RoundTiesEven(u: int, sh: int): int
  requires sh >= 1
{
  var p := Pow2(sh);
  assert p >= 1 by { Pow2Pos(sh); }
  var quo := u / p;
  var rem := u % p;
  var half := Pow2(sh - 1);
  if rem > half then quo + 1
  else if rem < half then quo
  else quo + (quo % 2)
}

function JsSubBits(a: int, b: int): int {
  var da := Decode(a);
  var db := Decode(b);
  var e0 := if da.2 <= db.2 then da.2 else db.2;
  var t := da.0 * da.1 * Pow2(da.2 - e0) - db.0 * db.1 * Pow2(db.2 - e0);
  if t == 0 then (if a == P63 && b == 0 then P63 else 0)
  else
    var neg := if t < 0 then P63 else 0;
    var u := if t < 0 then -t else t;
    var k := BitLen(u);
    var ev := k + e0;
    var q := if ev - 52 >= -1074 then ev - 52 else -1074;
    var sh := q - e0;
    var n := if sh <= 0 then u * Pow2(-sh) else RoundTiesEven(u, sh);
    var n2 := if n == P53 then P52 else n;
    var q2 := if n == P53 then q + 1 else q;
    if q2 > 971 then neg + 2047 * P52
    else if q2 == -1074 && n2 < P52 then neg + n2
    else neg + (q2 + 1075) * P52 + (n2 - P52)
}

// ---------------- civil date <-> exact integer day count ----------------

function IsDigit(c: char): bool { var x := c as int; 48 <= x <= 57 }

function TwoD(s: seq<char>, i: int): int
  requires 0 <= i && i + 2 <= |s|
{ (s[i] as int - 48) * 10 + (s[i+1] as int - 48) }

function FourD(s: seq<char>, i: int): int
  requires 0 <= i && i + 4 <= |s|
{ (s[i] as int - 48) * 1000 + (s[i+1] as int - 48) * 100 + (s[i+2] as int - 48) * 10 + (s[i+3] as int - 48) }

function DaysFromCivil(y0: int, m: int, d: int): int {
  var y := if m <= 2 then y0 - 1 else y0;
  var era := (if y >= 0 then y else y - 399) / 400;
  var yoe := y - era * 400;
  var mp := (m + 9) % 12;
  var doy := (153 * mp + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}

function CivilFromDays(z0: int): (int, int, int) {
  var z := z0 + 719468;
  var era := (if z >= 0 then z else z - 146096) / 146097;
  var doe := z - era * 146097;
  var yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
  var y := yoe + era * 400;
  var doy := doe - (365 * yoe + yoe / 4 - yoe / 100);
  var mp := (5 * doy + 2) / 153;
  var d := doy - (153 * mp + 2) / 5 + 1;
  var m := mp + (if mp < 10 then 3 else -9);
  (if m <= 2 then y + 1 else y, m, d)
}

function DigitChar(d: int): char requires 0 <= d <= 9 { (48 + d) as char }

function IntToString(n: int): seq<char>
  requires 0 <= n
  decreases n
{ if n < 10 then [DigitChar(n)] else IntToString(n / 10) + [DigitChar(n % 10)] }

function YearString(y: int): seq<char>
{ if y < 0 then "-" + IntToString(-y) else IntToString(y) }

function Pad2(n: int): seq<char>
  requires 0 <= n
{ if n < 10 then "0" + IntToString(n) else IntToString(n) }

function IsoDayCount(s: seq<char>): OptInt {
  var t := Trim(s);
  if |t| == 10 && t[4] == '-' && t[7] == '-'
     && IsDigit(t[0]) && IsDigit(t[1]) && IsDigit(t[2]) && IsDigit(t[3])
     && IsDigit(t[5]) && IsDigit(t[6])
     && IsDigit(t[8]) && IsDigit(t[9]) then
    var y := FourD(t, 0);
    var mo := TwoD(t, 5);
    var d := TwoD(t, 8);
    if 1 <= mo <= 12 && 1 <= d <= 31 then HasInt(DaysFromCivil(y, mo, d)) else NoInt
  else NoInt
}

function AddDaysIso(s: seq<char>, days: int): OptStr {
  var cd := IsoDayCount(s);
  if cd.NoInt? then NoStr
  else
    var t := CivilFromDays(cd.v + days);
    HasStr(YearString(t.0) + "-" + Pad2(t.1) + "-" + Pad2(t.2))
}

// ---------------- whole-input derivation ----------------

function RawLetterDate(inp: RawJson): OptStr {
  var ld := GetField(PpFields(inp), K_LETTER);
  if ld.JStr? then HasStr(ld.s) else NoStr
}

function RawDeadline(inp: RawJson): OptStr {
  var ld := RawLetterDate(inp);
  if ld.HasStr? && |ld.s| > 0 then AddDaysIso(ld.s, WINDOW_DAYS) else NoStr
}

function RawAsserted(inp: RawJson): OptNum
{ NumOf(GetField(PpFields(inp), K_ASSERTED)) }

function RawAffObj(inp: RawJson): bool
{ GetField(PpFields(inp), K_AFF).JObj? }

function RawEsrpObj(inp: RawJson): bool
{ GetField(PpFields(inp), K_ESRP).JObj? }

function RawDisputedCount(inp: RawJson): int {
  var d := GetField(PpFields(inp), K_DISPUTED);
  if d.JArr? then |d.items| else 0
}

function RawAttestation(inp: RawJson): Attestation
{ AttestationVerdict(GetField(PpFields(inp), K_ATTEST)) }

function RawError(inp: RawJson): OptStr {
  var ld := RawLetterDate(inp);
  var dl := RawDeadline(inp);
  if !(ld.HasStr? && |ld.s| > 0) || dl.NoStr? then HasStr(E_DATE)
  else if RawAsserted(inp).NoNum? then HasStr(E_ESRP)
  else if !RawAffObj(inp) || !RawEsrpObj(inp) then HasStr(E_UPSTREAM)
  else NoStr
}

function RawRecomputedVal(inp: RawJson): int {
  var esrp := GetField(PpFields(inp), K_ESRP);
  var ctrl := if esrp.JObj? then GetField(esrp.fields, K_CTRL) else JMissing;
  var c := NumOf(ctrl);
  if c.HasNum? then c.bits else 0
}

function RawRecomputed(inp: RawJson): OptNum
{ if RawError(inp).HasStr? then NoNum else HasNum(RawRecomputedVal(inp)) }

function RawDelta(inp: RawJson): OptNum {
  if RawError(inp).HasStr? then NoNum
  else match RawAsserted(inp)
       case HasNum(a) => HasNum(JsSubBits(RawRecomputedVal(inp), a))
       case NoNum => NoNum
}

function RawOutOfDomain(inp: RawJson): bool {
  inp.JMissing? || inp.JNull?
  || GetField(PpFields(inp), K_AFF).JCyclic?
  || GetField(PpFields(inp), K_ESRP).JCyclic?
  || GetField(PpFields(inp), K_ATTEST).JCyclic?
}

function {:opaque} LetterDateOf(inp: RawJson): OptStr { RawLetterDate(inp) }
function RawOutDeadline(inp: RawJson): OptStr
{ if RawError(inp).HasStr? then NoStr else RawDeadline(inp) }

function {:opaque} DeadlineOf(inp: RawJson): OptStr { RawOutDeadline(inp) }
function {:opaque} AssertedOf(inp: RawJson): OptNum { RawAsserted(inp) }
function {:opaque} RecomputedOf(inp: RawJson): OptNum { RawRecomputed(inp) }
function {:opaque} DeltaOf(inp: RawJson): OptNum { RawDelta(inp) }
function {:opaque} DisputedCountOf(inp: RawJson): int { RawDisputedCount(inp) }
function {:opaque} AttestationOf(inp: RawJson): Attestation { RawAttestation(inp) }
function {:opaque} ErrorOf(inp: RawJson): OptStr { RawError(inp) }
function {:opaque} OutOfDomainOf(inp: RawJson): bool { RawOutOfDomain(inp) }

// ---------------- scored contract ----------------

function Model(inp: RawJson): Out
{
  Out(LetterDateOf(inp), WINDOW_DAYS, WINDOW_SOURCE, DeadlineOf(inp),
      RecomputedOf(inp), AssertedOf(inp), DeltaOf(inp), DisputedCountOf(inp),
      AttestationOf(inp), ErrorOf(inp), RawOutOfDomain(inp))
}

method TwinCompute(inp: RawJson) returns (o: Out)
  ensures o.letter_date == LetterDateOf(inp)
  ensures o.response_window_days == WINDOW_DAYS
  ensures o.response_window_source == WINDOW_SOURCE
  ensures o.response_deadline == DeadlineOf(inp)
  ensures o.recomputed_exposure_annual == RecomputedOf(inp)
  ensures o.irs_asserted_esrp_annual == AssertedOf(inp)
  ensures o.exposure_delta == DeltaOf(inp)
  ensures o.disputed_employee_count == DisputedCountOf(inp)
  ensures o.attestation == AttestationOf(inp)
  ensures o.error == ErrorOf(inp)
{
  o := Model(inp);
}

method TwinComputeFull(inp: RawJson) returns (o: Out)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: RawJson)
{
  var o := TwinCompute(inp);
  assert o.letter_date == LetterDateOf(inp);
  assert o.response_window_days == WINDOW_DAYS;
  assert o.response_window_source == WINDOW_SOURCE;
  assert o.response_deadline == DeadlineOf(inp);
  assert o.recomputed_exposure_annual == RecomputedOf(inp);
  assert o.irs_asserted_esrp_annual == AssertedOf(inp);
  assert o.exposure_delta == DeltaOf(inp);
  assert o.disputed_employee_count == DisputedCountOf(inp);
  assert o.attestation == AttestationOf(inp);
  assert o.error == ErrorOf(inp);
}

// ---------------- witness lemmas ----------------

lemma WitnessDeadline2026Aug03()
  ensures AddDaysIso("2026-08-03", 30) == HasStr("2026-09-02")
{
  assert IsoDayCount("2026-08-03") == HasInt(20668);
  assert CivilFromDays(20668 + 30) == (2026, 9, 2);
}
lemma WitnessDeadline2026Jan15()
  ensures AddDaysIso("2026-01-15", 30) == HasStr("2026-02-14")
{
  assert IsoDayCount("2026-01-15") == HasInt(20468);
  assert CivilFromDays(20468 + 30) == (2026, 2, 14);
}
lemma WitnessDeadlineFeb30()
  ensures AddDaysIso("2026-02-30", 30) == HasStr("2026-04-01")
{
  assert IsoDayCount("2026-02-30") == HasInt(20514);
  assert CivilFromDays(20514 + 30) == (2026, 4, 1);
}
lemma WitnessDeadline2025Feb29()
  ensures AddDaysIso("2025-02-29", 30) == HasStr("2025-03-31")
{
  assert IsoDayCount("2025-02-29") == HasInt(20148);
  assert CivilFromDays(20148 + 30) == (2025, 3, 31);
}
lemma WitnessDeadlineYear0000()
  ensures AddDaysIso("0000-12-20", 30) == HasStr("1-01-19")
{
  assert IsoDayCount("0000-12-20") == HasInt(-719174);
  assert CivilFromDays(-719174 + 30) == (1, 1, 19);
}
lemma WitnessDeadlineMonth13() ensures AddDaysIso("2026-13-01", 30) == NoStr { }

lemma WitnessAttestationNameTrim()
  ensures TrimNonEmpty(JStr("  Jordan  ")) == HasStr("Jordan")
  ensures TrimNonEmpty(JStr("  ")) == NoStr
{
  assert Trim("  Jordan  ") == Trim(" Jordan  ");
  assert Trim(" Jordan  ") == Trim("Jordan  ");
  assert Trim("Jordan  ") == Trim("Jordan ");
  assert Trim("Jordan ") == Trim("Jordan");
  assert Trim("  ") == Trim(" ");
}

lemma WitnessAttestationNull()
  ensures AttestationVerdict(JNull) == Attestation(ST_PENDING, NoStr, NoStr, NoStr)
{ }

lemma WitnessErrorDate()
  ensures RawError(JObj([(K_LETTER, JStr("bad"))])) == HasStr(E_DATE)
{ }

lemma WitnessNonFiniteGate()
  ensures NumOf(JNum(9218868437227405312)) == NoNum
  ensures NumOf(JNum(18442240474082181120)) == NoNum
  ensures NumOf(JNum(9221120237041090560)) == NoNum
  ensures NumOf(JNum(4616752568008179712)) == HasNum(4616752568008179712)
{ }

lemma WitnessDecimalDelta1()
  ensures JsSubBits(4672341822570569400, 4645111171911778304) == 4672241767012441784
{
  Pow2Unfold(6); Pow2Unfold(5); Pow2Unfold(4); Pow2Unfold(3); Pow2Unfold(2); Pow2Unfold(1);
  assert Decode(4672341822570569400) == (1, 6612608614735544, -38);
  assert Decode(4645111171911778304) == (1, 6403555720167424, -44);
  assert BitLen(416803395622907392) == 58;
  assert RoundTiesEven(416803395622907392, 6) == 6512553056607928;
}

lemma WitnessDecimalDelta2()
  ensures JsSubBits(4693124576954023936, 4616752568008179712) == 4693124538299318272
{
  Pow2Unfold(17); Pow2Unfold(16); Pow2Unfold(15); Pow2Unfold(14); Pow2Unfold(13);
  Pow2Unfold(12); Pow2Unfold(11); Pow2Unfold(10); Pow2Unfold(9); Pow2Unfold(8);
  Pow2Unfold(7); Pow2Unfold(6); Pow2Unfold(5); Pow2Unfold(4); Pow2Unfold(3);
  Pow2Unfold(2); Pow2Unfold(1);
  assert Decode(4693124576954023936) == (1, 4877364861337600, -33);
  assert Decode(4616752568008179712) == (1, 5066549580791808, -50);
  assert BitLen(639280900555661115392) == 69;
  assert RoundTiesEven(639280900555661115392, 17) == 4877326206631936;
}

lemma WitnessDecimalDelta3()
  ensures JsSubBits(4596373779694328218, 4591870180066957722) == 4591870180066957722
{ }

lemma WitnessZeroAndOverflow()
  ensures JsSubBits(0, 0) == 0
  ensures JsSubBits(9223372036854775808, 0) == 9223372036854775808
  ensures JsSubBits(9218868437227405311, 18442240474082181119) == 9218868437227405312
{
  Pow2Unfold(1);
  assert Decode(9218868437227405311) == (1, 9007199254740991, 971);
  assert Decode(18442240474082181119) == (-1, 9007199254740991, 971);
  assert BitLen(18014398509481982) == 53;
  assert RoundTiesEven(18014398509481982, 1) == 9007199254740991;
}

// ---------------- input-branch and whole-output witnesses ----------------

lemma WitnessInputBranches()
  ensures RawLetterDate(JObj([(K_LETTER, JStr("2026-08-03"))])) == HasStr("2026-08-03")
  ensures RawLetterDate(JObj([(K_LETTER, JNum(0))])) == NoStr
  ensures RawAsserted(JObj([(K_ASSERTED, JNum(4693124576954023936))])) == HasNum(4693124576954023936)
  ensures RawAsserted(JObj([(K_ASSERTED, JStr("1"))])) == NoNum
  ensures RawDisputedCount(JObj([(K_DISPUTED, JArr([JStr("A"), JStr("A")]))])) == 2
  ensures RawDisputedCount(JObj([(K_DISPUTED, JStr("A"))])) == 0
  ensures RawAffObj(JObj([(K_AFF, JObj([]))])) && !RawAffObj(JObj([(K_AFF, JArr([]))]))
  ensures RawEsrpObj(JObj([(K_ESRP, JObj([]))])) && !RawEsrpObj(JObj([(K_ESRP, JNull)]))
  ensures RawOutOfDomain(JMissing) && RawOutOfDomain(JNull)
  ensures !RawOutOfDomain(JObj([]))
{ }

lemma WitnessErrorEsrp()
  ensures RawError(JObj([(K_LETTER, JStr("2026-08-03"))])) == HasStr(E_ESRP)
{
  assert IsoDayCount("2026-08-03") == HasInt(20668);
  assert CivilFromDays(20668 + WINDOW_DAYS) == (2026, 9, 2);
}
lemma WitnessErrorUpstream()
  ensures RawError(JObj([(K_LETTER, JStr("2026-08-03")), (K_ASSERTED, JNum(4693124576954023936))])) == HasStr(E_UPSTREAM)
{
  assert IsoDayCount("2026-08-03") == HasInt(20668);
  assert CivilFromDays(20668 + WINDOW_DAYS) == (2026, 9, 2);
}
lemma WitnessErrorNone()
  ensures RawError(JObj([(K_LETTER, JStr("2026-08-03")), (K_ASSERTED, JNum(4693124576954023936)), (K_AFF, JObj([])), (K_ESRP, JObj([]))])) == NoStr
{
  assert IsoDayCount("2026-08-03") == HasInt(20668);
  assert CivilFromDays(20668 + WINDOW_DAYS) == (2026, 9, 2);
}

lemma WitnessAttestationClosed()
  ensures AttestationVerdict(JObj([(K_NAME, JStr("  A  ")), (K_TITLE, JStr(" T ")), (K_TIMESTAMP, JStr("2026-01-01"))])) == Attestation(ST_CLOSED, HasStr("A"), HasStr("T"), HasStr("2026-01-01"))
{
  assert Trim("  A  ") == "A";
  assert Trim(" T ") == "T";
  assert TrimNonEmpty(JStr("  A  ")) == HasStr("A");
  assert TrimNonEmpty(JStr(" T ")) == HasStr("T");
  assert TrimNonEmpty(JStr("2026-01-01")) == HasStr("2026-01-01");
}
lemma WitnessAttestationPending()
  ensures AttestationVerdict(JObj([(K_NAME, JStr("A")), (K_TITLE, JStr("B"))])) == Attestation(ST_PENDING, HasStr("A"), HasStr("B"), NoStr)
{ }

lemma WitnessAcceptedBranches()
  ensures RawRecomputedVal(JObj([(K_ESRP, JObj([(K_CTRL, JNum(4693124576954023936))]))])) == 4693124576954023936
  ensures RawRecomputedVal(JObj([(K_ESRP, JObj([(K_CTRL, JStr("1"))]))])) == 0
  ensures RawRecomputed(JObj([(K_LETTER, JStr("bad"))])) == NoNum
  ensures RawDelta(JObj([(K_LETTER, JStr("bad"))])) == NoNum
  ensures DeadlineOf(JObj([(K_LETTER, JStr("bad"))])) == NoStr
  ensures RawOutOfDomain(JObj([(K_AFF, JCyclic)]))
  ensures RawOutOfDomain(JObj([(K_ESRP, JCyclic)]))
  ensures RawOutOfDomain(JObj([(K_ATTEST, JCyclic)]))
{
  reveal DeadlineOf();
  assert RawError(JObj([(K_LETTER, JStr("bad"))])) == HasStr(E_DATE);
}

lemma WitnessConstantsAndKeys()
  ensures WINDOW_DAYS == 30
  ensures WINDOW_SOURCE == "DRAFT-PIN 30 days (traditional Letter 226J response period; unconfirmed 90-day reports as of 2026-07-13 not yet reconciled to a cited Rev. Proc.)"
  ensures E_DATE == "missing_or_malformed_letter_date"
  ensures E_ESRP == "missing_irs_asserted_esrp_annual"
  ensures E_UPSTREAM == "missing_upstream_affordability_or_esrp_result"
  ensures ST_CLOSED == "closed"
  ensures ST_PENDING == "pending_named_human_closure"
  ensures K_LETTER == "letter_date"
  ensures K_ASSERTED == "irs_asserted_esrp_annual"
  ensures K_AFF == "affordability_result"
  ensures K_ESRP == "esrp_result"
  ensures K_CTRL == "controlling_exposure_annual"
  ensures K_DISPUTED == "disputed_employee_ids"
  ensures K_ATTEST == "attestation"
  ensures K_NAME == "name"
  ensures K_TITLE == "title"
  ensures K_TIMESTAMP == "timestamp"
{ }

lemma WitnessWhitespaceBoundaries()
  ensures IsWsCode(0x9 as char) && !IsWsCode(0x8 as char)
  ensures IsWsCode(0xFEFF as char) && !IsWsCode(0xFEFE as char)
{ }

lemma WitnessScaledValZeroExponent()
  ensures ScaledVal(1) == 1
{ }

lemma WitnessRoundTiesEvenBoundaries()
  ensures RoundTiesEven(1, 1) == 0
  ensures RoundTiesEven(3, 1) == 2
{ }

lemma WitnessErrorPartialUpstream()
  ensures RawError(JObj([(K_LETTER, JStr("2026-08-03")), (K_ASSERTED, JNum(4693124576954023936)), (K_AFF, JObj([]))])) == HasStr(E_UPSTREAM)
  ensures RawError(JObj([(K_LETTER, JStr("2026-08-03")), (K_ASSERTED, JNum(4693124576954023936)), (K_ESRP, JObj([]))])) == HasStr(E_UPSTREAM)
{
  assert IsoDayCount("2026-08-03") == HasInt(20668);
  assert CivilFromDays(20668 + WINDOW_DAYS) == (2026, 9, 2);
  assert NumOf(JMissing) == NoNum;
}

lemma WitnessDeltaOperandOrder()
  ensures RawDelta(JObj([(K_LETTER, JStr("2026-08-03")), (K_ASSERTED, JNum(4693124576954023936)), (K_AFF, JObj([])), (K_ESRP, JObj([(K_CTRL, JNum(4636737291354636288))]))])) == HasNum(JsSubBits(4636737291354636288, 4693124576954023936))
{
  assert IsoDayCount("2026-08-03") == HasInt(20668);
  assert CivilFromDays(20668 + WINDOW_DAYS) == (2026, 9, 2);
}

lemma WitnessYearZeroFormat()
  ensures YearString(0) == "0"
{ }
