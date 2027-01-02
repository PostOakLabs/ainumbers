// Model of the tool's output_payload.
// Seven vendor slots are tagged by the driver as Absent, Null, Bool, Int,
// Dec (a decimal string), Other or Nan; the model applies the kernel's
// Number coercion, its destructuring defaults (undefined only), its floor for
// non-negative counts, its range clamp for availability, its SLA rule (null,
// non-finite or above 72 hours), its truthiness test for the three boolean
// flags, its seven risk weights, its tier thresholds, its remediate_ prefix
// mapping, and its round((7 - flags) / 7 * 100) as the integer formula
// (100 * (7 - n) + 3) / 7, which is exact for n = 0..7.
// Decimal text is also read in JavaScript exponent form (1e3, 1E-7, 1e+3),
// which is exact in the integer representation. Hex, binary and octal text,
// and arrays or objects in a number slot, are outside the model: the model
// returns an out-of-domain flag for them and no numeric result is claimed.
// Counts are ints, text is seq<char>, and every value is exact: no float
// arithmetic appears anywhere in the model.
// Only output_payload is modelled; the compliance flag list is outside it.

datatype Slot = Absent | Null | Bool(b: bool) | Int(n: int) | Dec(s: seq<char>) | Other | Nan

datatype RawIn = RawIn(iso: Slot, incidents: Slot, audit: Slot, sla: Slot, residency: Slot, subs: Slot, avail: Slot)

datatype Out = Out(
  riskScore: int,
  riskTier: seq<char>,
  activeFlags: seq<seq<char>>,
  remediationChecklist: seq<seq<char>>,
  coveragePct: int,
  incidentCount: int,
  outOfDomain: bool
)

datatype Parsed = Bad | Good(neg: bool, ip: int, fp: int, scale: nat)

datatype Mant = MantBad | MantGood(ip: int, fp: int, scale: nat, j: nat)

datatype ExpRes = ExpNone | ExpSome(e: int, j: nat)

function Ws(c: char): bool {
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
  || (c as int) == 11 || (c as int) == 12 || (c as int) == 160 || (c as int) == 65279
}

function Digit(c: char): bool {
  (c as int) >= 48 && (c as int) <= 57
}

function Dval(c: char): int {
  (c as int) - 48
}

function Pow10(n: nat): int
  ensures Pow10(n) != 0
  decreases n
{
  if n == 0 then 1 else 10 * Pow10(n - 1)
}

function Pow10N(e: int): int
  requires e >= 0
  ensures Pow10N(e) != 0
  decreases e
{
  if e == 0 then 1 else 10 * Pow10N(e - 1)
}

function TrimL(s: seq<char>, i: nat): seq<char>
  decreases |s| - i
{
  if i < |s| && Ws(s[i]) then TrimL(s, i + 1) else s[(if i < |s| then i else |s|)..]
}

function TrimR(s: seq<char>, i: nat): seq<char>
  decreases i
{
  if i > 0 && i <= |s| && Ws(s[i - 1]) then TrimR(s, i - 1) else s[0..(if i < |s| then i else |s|)]
}

function Trim(s: seq<char>): seq<char> {
  TrimR(TrimL(s, 0), |TrimL(s, 0)|)
}

// Mantissa scan: digits and at least one dot, stopping before an exponent
// marker. j is the index of the marker or of the first character that is
// not part of the mantissa.
function ParseMant(s: seq<char>, i: nat, ip: int, fp: int, scale: nat, seenDot: bool, dig: bool): Mant
  decreases |s| - i
{
  if i >= |s| then (if dig then MantGood(ip, fp, scale, i) else MantBad)
  else if s[i] == 'e' || s[i] == 'E' then (if dig then MantGood(ip, fp, scale, i) else MantBad)
  else if s[i] == '.' && !seenDot then ParseMant(s, i + 1, ip, fp, scale, true, dig)
  else if Digit(s[i]) then
    if seenDot then ParseMant(s, i + 1, ip, fp * 10 + Dval(s[i]), scale + 1, true, true)
    else ParseMant(s, i + 1, ip * 10 + Dval(s[i]), fp, scale, false, true)
  else MantBad
}

// Exponent scan: an optional sign and at least one digit. j is the index of
// the first character that is not part of the exponent.
function ParseExp(s: seq<char>, i: nat, neg: bool, seen: bool, e: int): ExpRes
  decreases |s| - i
{
  if i >= |s| then (if seen then ExpSome(if neg then -e else e, i) else ExpNone)
  else if s[i] == '+' || s[i] == '-' then ParseExp(s, i + 1, neg || s[i] == '-', seen, e)
  else if Digit(s[i]) then ParseExp(s, i + 1, neg, true, e * 10 + Dval(s[i]))
  else if seen then ExpSome(if neg then -e else e, i)
  else ExpNone
}

// Combine a mantissa (ip + fp / 10^scale0) with an integer exponent e into
// the canonical (ip, fp, scale) form, value = (ip * 10^scale + fp) / 10^scale.
function Combine(neg: bool, ip: int, fp: int, scale0: nat, e: int): Parsed
{
  if e >= 0 then
    (if scale0 == 0 then Good(neg, (ip * Pow10N(scale0 as int) + fp) * Pow10N(e), 0, 0)
    else Good(neg,
      ((ip * Pow10N(scale0 as int) + fp) * Pow10N(e)) / Pow10N(scale0 as int),
      ((ip * Pow10N(scale0 as int) + fp) * Pow10N(e)) % Pow10N(scale0 as int),
      scale0))
  else
    Good(neg,
      (ip * Pow10N(scale0 as int) + fp) / Pow10N(scale0 as int + (-e)),
      (ip * Pow10N(scale0 as int) + fp) % Pow10N(scale0 as int + (-e)),
      (scale0 as int + (-e)) as nat)
}

function ParseFull(s: seq<char>, i: nat, neg: bool): Parsed
  decreases |s| - i
{
  if i < |s| && (s[i] == '-' || s[i] == '+') then ParseFull(s, i + 1, neg || s[i] == '-')
  else
    match ParseMant(s, i, 0, 0, 0, false, false)
    case MantBad => Bad
    case MantGood(ip, fp, scale, j) =>
      if j < |s| && (s[j] == 'e' || s[j] == 'E') then
        match ParseExp(s, j + 1, false, false, 0)
        case ExpNone => Bad
        case ExpSome(e, k) => if k == |s| then Combine(neg, ip, fp, scale, e) else Bad
      else if j == |s| then Good(neg, ip, fp, scale)
      else Bad
}

// Decimal text, trimmed, with optional sign, digits, one dot and one
// exponent; the value is exact in the (ip, fp, scale) form.
function ParseDec(s: seq<char>): Parsed
{
  if |Trim(s)| == 0 then Good(false, 0, 0, 0) else ParseFull(Trim(s), 0, false)
}

function NumOf(s: Slot): Parsed {
  match s
  case Absent => Bad
  case Null => Bad
  case Bool(b) => Good(false, if b then 1 else 0, 0, 0)
  case Int(n) => if n < 0 then Good(true, -n, 0, 0) else Good(false, n, 0, 0)
  case Other => Bad
  case Nan => Bad
  case Dec(t) => ParseDec(t)
}

function IncidentCount(s: Slot): int {
  match NumOf(s)
  case Bad => 0
  case Good(neg, ip, fp, scale) => if neg then 0 else (ip * Pow10(scale) + fp) / Pow10(scale)
}

function Truthy(s: Slot): bool {
  match s
  case Absent => false
  case Null => false
  case Bool(b) => b
  case Int(n) => n != 0
  case Dec(t) => |t| > 0
  case Other => true
  case Nan => false
}

function SlaRisk(s: Slot): int {
  match s
  case Absent => 1
  case Null => 1
  case Other => 1
  case Nan => 1
  case Bool(_) => 0
  case Int(n) => if n > 72 then 1 else 0
  case Dec(t) => match ParseDec(t)
    case Bad => 1
    case Good(neg, ip, fp, scale) => if neg then 0 else (if (ip * Pow10(scale) + fp) > 72 * Pow10(scale) then 1 else 0)
}

function AvailRisk(s: Slot): int {
  match s
  case Absent => 1
  case Null => 1
  case Other => 1
  case Nan => 1
  case Bool(_) => 1
  case Int(n) => if n < 0 || n > 100 || 2 * n < 199 then 1 else 0
  case Dec(t) => match ParseDec(t)
    case Bad => 1
    case Good(neg, ip, fp, scale) =>
      if neg then 1
      else if (ip * Pow10(scale) + fp) > 100 * Pow10(scale) then 1
      else if 2 * (ip * Pow10(scale) + fp) < 199 * Pow10(scale) then 1
      else 0
}

// A number slot is out of domain when the text is a hex, binary or octal
// literal (which the exact decimal grammar does not take) or when the slot
// carries an array or object, which the driver tags as Other.
function SkipSign(t: seq<char>, i: nat): nat
  decreases |t| - i
{
  if i < |t| && (t[i] == '-' || t[i] == '+') then SkipSign(t, i + 1) else i
}

function RadixDigit(c: char, radix: int): bool
{
  if radix == 16 then
    (Digit(c) || ((c as int) >= 97 && (c as int) <= 102) || ((c as int) >= 65 && (c as int) <= 70))
  else if radix == 2 then Digit(c) && (c as int) <= 49
  else Digit(c) && (c as int) <= 55
}

function RadixDigits(t: seq<char>, i: nat, radix: int, any: bool): bool
  decreases |t| - i
{
  if i >= |t| then any
  else if RadixDigit(t[i], radix) then RadixDigits(t, i + 1, radix, true)
  else false
}

function OobText(t: seq<char>): bool
{
  OobRadix(Trim(t), SkipSign(Trim(t), 0))
}

function OobRadix(u: seq<char>, i: nat): bool
{
  if i < |u| && i + 2 < |u| && u[i] == '0' && (u[i + 1] == 'x' || u[i + 1] == 'X') then RadixDigits(u, i + 2, 16, false)
  else if i < |u| && i + 2 < |u| && u[i] == '0' && (u[i + 1] == 'b' || u[i + 1] == 'B') then RadixDigits(u, i + 2, 2, false)
  else if i < |u| && i + 2 < |u| && u[i] == '0' && (u[i + 1] == 'o' || u[i + 1] == 'O') then RadixDigits(u, i + 2, 8, false)
  else false
}

function OobSlot(s: Slot): bool {
  match s
  case Dec(t) => OobText(t)
  case Other => true
  case _ => false
}

function FlagsOf(r: RawIn): seq<seq<char>> {
  (if Truthy(r.iso) then [] else ["no_iso27001"])
  + (if IncidentCount(r.incidents) > 0 then ["vendor_recent_incidents"] else [])
  + (if Truthy(r.audit) then [] else ["no_audit_clause"])
  + (if SlaRisk(r.sla) == 1 then ["slow_breach_notification"] else [])
  + (if Truthy(r.residency) then [] else ["non_eu_data_residency"])
  + (if IncidentCount(r.subs) > 3 then ["unmapped_subcontractors"] else [])
  + (if AvailRisk(r.avail) == 1 then ["low_availability_sla"] else [])
}

function MapRemediate(f: seq<seq<char>>): seq<seq<char>>
  decreases |f|
{
  if |f| == 0 then [] else ["remediate_" + f[0]] + MapRemediate(f[1..])
}

function TierOf(score: int): seq<char> {
  if score <= 20 then "low" else if score <= 50 then "medium" else if score <= 80 then "high" else "critical"
}

function CoverageOf(n: int): int {
  (100 * (7 - n) + 3) / 7
}

function ScoreOf(r: RawIn): int {
  20 * (if Truthy(r.iso) then 0 else 1)
  + (if IncidentCount(r.incidents) > 0 then (if IncidentCount(r.incidents) * 30 < 60 then IncidentCount(r.incidents) * 30 else 60) else 0)
  + 25 * (if Truthy(r.audit) then 0 else 1)
  + 20 * SlaRisk(r.sla)
  + 15 * (if Truthy(r.residency) then 0 else 1)
  + 10 * (if IncidentCount(r.subs) > 3 then 1 else 0)
  + 15 * AvailRisk(r.avail)
}

lemma MapRemediateSpec(f: seq<seq<char>>)
  ensures |MapRemediate(f)| == |f|
  ensures forall i: nat :: 0 <= i < |f| ==> MapRemediate(f)[i] == "remediate_" + f[i]
{
  if |f| == 0 {
  } else {
    MapRemediateSpec(f[1..]);
  }
}

method TwinCompute(r: RawIn) returns (o: Out)
  // Tier is the four-region score step: 20 or less low, 50 or less medium,
  // 80 or less high, above 80 critical.
  ensures !o.outOfDomain ==> (((o.riskScore <= 20) ==> (o.riskTier == "low")) && ((o.riskScore > 20 && o.riskScore <= 50) ==> (o.riskTier == "medium")) && ((o.riskScore > 50 && o.riskScore <= 80) ==> (o.riskTier == "high")) && ((o.riskScore > 80) ==> (o.riskTier == "critical")))
  // Coverage is the rounded share of the seven controls that passed.
  ensures !o.outOfDomain ==> |o.activeFlags| == 0 ==> o.coveragePct == 100
  ensures !o.outOfDomain ==> |o.activeFlags| == 1 ==> o.coveragePct == 86
  ensures !o.outOfDomain ==> |o.activeFlags| == 2 ==> o.coveragePct == 71
  ensures !o.outOfDomain ==> |o.activeFlags| == 3 ==> o.coveragePct == 57
  ensures !o.outOfDomain ==> |o.activeFlags| == 4 ==> o.coveragePct == 43
  ensures !o.outOfDomain ==> |o.activeFlags| == 5 ==> o.coveragePct == 29
  ensures !o.outOfDomain ==> |o.activeFlags| == 6 ==> o.coveragePct == 14
  ensures !o.outOfDomain ==> |o.activeFlags| == 7 ==> o.coveragePct == 0
  // The checklist mirrors the active flags one-for-one with the remediate_ prefix.
  ensures !o.outOfDomain ==> ((|o.remediationChecklist| == |o.activeFlags|) && (forall i: nat :: 0 <= i < |o.activeFlags| ==> o.remediationChecklist[i] == "remediate_" + o.activeFlags[i]))
  // The score is the weighted sum of the seven risk terms.
  ensures !o.outOfDomain ==> (o.riskScore == 20 * (if Truthy(r.iso) then 0 else 1) + (if IncidentCount(r.incidents) > 0 then (if IncidentCount(r.incidents) * 30 < 60 then IncidentCount(r.incidents) * 30 else 60) else 0) + 25 * (if Truthy(r.audit) then 0 else 1) + 20 * SlaRisk(r.sla) + 15 * (if Truthy(r.residency) then 0 else 1) + 10 * (if IncidentCount(r.subs) > 3 then 1 else 0) + 15 * AvailRisk(r.avail))
  // The active flags are the seven kernel-ordered terms present.
  ensures !o.outOfDomain ==> (o.activeFlags == (if Truthy(r.iso) then [] else ["no_iso27001"]) + (if IncidentCount(r.incidents) > 0 then ["vendor_recent_incidents"] else []) + (if Truthy(r.audit) then [] else ["no_audit_clause"]) + (if SlaRisk(r.sla) == 1 then ["slow_breach_notification"] else []) + (if Truthy(r.residency) then [] else ["non_eu_data_residency"]) + (if IncidentCount(r.subs) > 3 then ["unmapped_subcontractors"] else []) + (if AvailRisk(r.avail) == 1 then ["low_availability_sla"] else []))
  // The incident count is the safe integer coercion of the incident slot.
  ensures !o.outOfDomain ==> (o.incidentCount == (match r.incidents case Absent => 0 case Null => 0 case Bool(b) => (if b then 1 else 0) case Int(n) => if n < 0 then 0 else n case Dec(t) => (match ParseDec(t) case Bad => 0 case Good(neg, ip, fp, scale) => if neg then 0 else (ip * Pow10(scale) + fp) / Pow10(scale)) case Other => 0 case Nan => 0))
  // Exactly when the model flags the input as out of domain: a number slot
  // carrying hex, binary or octal text, or carrying an array or object
  // (tagged Other), and no other slot or value form.
  ensures o.outOfDomain == ((match r.incidents case Dec(t) => OobText(t) case Other => true case _ => false) || (match r.subs case Dec(t) => OobText(t) case Other => true case _ => false) || (match r.sla case Dec(t) => OobText(t) case Other => true case _ => false) || (match r.avail case Dec(t) => OobText(t) case Other => true case _ => false))
{
  var flags := FlagsOf(r);
  var score := ScoreOf(r);
  var incidents := IncidentCount(r.incidents);
  var checklist := MapRemediate(flags);
  var oob := OobSlot(r.incidents) || OobSlot(r.subs) || OobSlot(r.sla) || OobSlot(r.avail);
  MapRemediateSpec(flags);
  o := Out(score, TierOf(score), flags, checklist, CoverageOf(|flags|), incidents, oob);
}

method TwinComputeFull(r: RawIn) returns (o: Out)
{
  o := TwinCompute(r);
}

method AssertSpec(r: RawIn)
{
  var o := TwinCompute(r);
  assert o.outOfDomain == ((match r.incidents case Dec(t) => OobText(t) case Other => true case _ => false) || (match r.subs case Dec(t) => OobText(t) case Other => true case _ => false) || (match r.sla case Dec(t) => OobText(t) case Other => true case _ => false) || (match r.avail case Dec(t) => OobText(t) case Other => true case _ => false));
  if !o.outOfDomain {
    assert ((o.riskScore <= 20) ==> (o.riskTier == "low")) && ((o.riskScore > 20 && o.riskScore <= 50) ==> (o.riskTier == "medium")) && ((o.riskScore > 50 && o.riskScore <= 80) ==> (o.riskTier == "high")) && ((o.riskScore > 80) ==> (o.riskTier == "critical"));
    assert |o.activeFlags| == 0 ==> o.coveragePct == 100;
    assert |o.activeFlags| == 1 ==> o.coveragePct == 86;
    assert |o.activeFlags| == 2 ==> o.coveragePct == 71;
    assert |o.activeFlags| == 3 ==> o.coveragePct == 57;
    assert |o.activeFlags| == 4 ==> o.coveragePct == 43;
    assert |o.activeFlags| == 5 ==> o.coveragePct == 29;
    assert |o.activeFlags| == 6 ==> o.coveragePct == 14;
    assert |o.activeFlags| == 7 ==> o.coveragePct == 0;
    assert (|o.remediationChecklist| == |o.activeFlags|) && (forall i: nat :: 0 <= i < |o.activeFlags| ==> o.remediationChecklist[i] == "remediate_" + o.activeFlags[i]);
    assert o.riskScore == 20 * (if Truthy(r.iso) then 0 else 1) + (if IncidentCount(r.incidents) > 0 then (if IncidentCount(r.incidents) * 30 < 60 then IncidentCount(r.incidents) * 30 else 60) else 0) + 25 * (if Truthy(r.audit) then 0 else 1) + 20 * SlaRisk(r.sla) + 15 * (if Truthy(r.residency) then 0 else 1) + 10 * (if IncidentCount(r.subs) > 3 then 1 else 0) + 15 * AvailRisk(r.avail);
    assert o.activeFlags == (if Truthy(r.iso) then [] else ["no_iso27001"]) + (if IncidentCount(r.incidents) > 0 then ["vendor_recent_incidents"] else []) + (if Truthy(r.audit) then [] else ["no_audit_clause"]) + (if SlaRisk(r.sla) == 1 then ["slow_breach_notification"] else []) + (if Truthy(r.residency) then [] else ["non_eu_data_residency"]) + (if IncidentCount(r.subs) > 3 then ["unmapped_subcontractors"] else []) + (if AvailRisk(r.avail) == 1 then ["low_availability_sla"] else []);
    assert o.incidentCount == (match r.incidents case Absent => 0 case Null => 0 case Bool(b) => (if b then 1 else 0) case Int(n) => if n < 0 then 0 else n case Dec(t) => (match ParseDec(t) case Bad => 0 case Good(neg, ip, fp, scale) => if neg then 0 else (ip * Pow10(scale) + fp) / Pow10(scale)) case Other => 0 case Nan => 0);
  }
}

lemma WitnessIncidentFloor()
  ensures IncidentCount(Dec("2.9")) == 2
  ensures IncidentCount(Bool(true)) == 1
  ensures IncidentCount(Int(-3)) == 0
  ensures IncidentCount(Nan) == 0
{
}

lemma WitnessExponentPos()
  ensures IncidentCount(Dec("1e3")) == 1000
  ensures IncidentCount(Dec("2.9e1")) == 29
  ensures SlaRisk(Dec("1e3")) == 1
  ensures AvailRisk(Dec("1e2")) == 0
{
}

lemma WitnessSlaBoundary()
  ensures SlaRisk(Dec("72")) == 0
  ensures SlaRisk(Dec("72.0001")) == 1
{
}

lemma WitnessAvailBoundary()
  ensures AvailRisk(Dec("99.5")) == 0
  ensures AvailRisk(Dec("99.4999")) == 1
  ensures AvailRisk(Int(100)) == 0
  ensures AvailRisk(Int(101)) == 1
{
}

lemma WitnessOobText()
  ensures OobText("0x10") == true
  ensures OobText("0X1F") == true
  ensures OobText("-0b101") == true
  ensures OobText("+0o17") == true
  ensures OobText(" 0x10 ") == true
  ensures OobText("1e3") == false
  ensures OobText("1e-7") == false
  ensures OobText("abc") == false
  ensures OobText("0x") == false
  ensures OobText("") == false
  ensures OobText("0x1g") == false
{
}