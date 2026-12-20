// Target: art-144-nis2-incident-significance-scorer
// Exact-rational twin of compute(). R1-R8 in SPEC.md. No float types, no axioms.

datatype MaybeInt = MNONE | MSOME(v: int)
datatype Factor = F_DISRUPTION | F_USERS | F_LOSS | F_CASCADE | F_MALICIOUS | F_CROSS
datatype Verdict = NOT_SIGNIFICANT | SIGNIFICANT | CRITICAL
datatype Recipient = CSIRT | SUPERVISOR | SECTOR_REG
datatype Flag = ASSESSED | F_SIGNIFICANT | F_CRITICAL | CROSS_BORDER | BELOW

datatype Out = Out(
  triggering_factors: seq<Factor>,
  reporting_required: bool,
  early_warning_deadline_hours: MaybeInt,
  notification_deadline_hours: MaybeInt,
  final_report_deadline_days: MaybeInt,
  recipients: seq<Recipient>,
  service_disruption_hours: real,
  estimated_affected_users: int,
  estimated_financial_loss_eur: real,
  significance_verdict: Verdict,
  compliance_flags: seq<Flag>
)

method TwinCompute(
  disruption: real,
  users: int,
  loss: real,
  cascade: bool,
  malicious: bool,
  cross: bool,
  essential: bool
) returns (o: Out)
  // R1
  ensures o.service_disruption_hours == disruption
  // R1
  ensures o.estimated_affected_users == users
  // R1
  ensures o.estimated_financial_loss_eur == loss
  // R2
  ensures o.triggering_factors == (if disruption >= 1.0 then [F_DISRUPTION] else []) + (if users >= 1000 then [F_USERS] else []) + (if loss >= 100000.0 then [F_LOSS] else []) + (if cascade then [F_CASCADE] else []) + (if malicious then [F_MALICIOUS] else []) + (if cross then [F_CROSS] else [])
  // R3
  ensures o.reporting_required == (|o.triggering_factors| > 0)
  // R4
  ensures o.early_warning_deadline_hours == (if o.reporting_required then MSOME(24) else MNONE)
  // R4
  ensures o.notification_deadline_hours == (if o.reporting_required then MSOME(72) else MNONE)
  // R4
  ensures o.final_report_deadline_days == (if o.reporting_required then MSOME(30) else MNONE)
  // R5
  ensures o.recipients == (if o.reporting_required then (if essential then [CSIRT, SUPERVISOR, SECTOR_REG] else [CSIRT, SUPERVISOR]) else [])
  // R6
  ensures o.significance_verdict == (if !o.reporting_required then NOT_SIGNIFICANT else if |o.triggering_factors| >= 3 || (cascade && malicious) || loss >= 1000000.0 then CRITICAL else SIGNIFICANT)
  // R7
  ensures o.compliance_flags == [ASSESSED] + (if o.reporting_required then [F_SIGNIFICANT] else []) + (if o.significance_verdict == CRITICAL then [F_CRITICAL] else []) + (if cross then [CROSS_BORDER] else []) + (if !o.reporting_required then [BELOW] else [])
{
  var factors: seq<Factor> := [];
  if disruption >= 1.0 { factors := factors + [F_DISRUPTION]; }
  if users >= 1000 { factors := factors + [F_USERS]; }
  if loss >= 100000.0 { factors := factors + [F_LOSS]; }
  if cascade { factors := factors + [F_CASCADE]; }
  if malicious { factors := factors + [F_MALICIOUS]; }
  if cross { factors := factors + [F_CROSS]; }
  var reporting: bool := |factors| > 0;
  var ew: MaybeInt := if reporting then MSOME(24) else MNONE;
  var nd: MaybeInt := if reporting then MSOME(72) else MNONE;
  var fr: MaybeInt := if reporting then MSOME(30) else MNONE;
  var recipients: seq<Recipient> := [];
  if reporting {
    recipients := [CSIRT, SUPERVISOR];
    if essential { recipients := recipients + [SECTOR_REG]; }
  }
  var critical: bool := |factors| >= 3 || (cascade && malicious) || loss >= 1000000.0;
  var verdict: Verdict := if !reporting then NOT_SIGNIFICANT else if critical then CRITICAL else SIGNIFICANT;
  var flags: seq<Flag> := [ASSESSED];
  if reporting { flags := flags + [F_SIGNIFICANT]; }
  if critical { flags := flags + [F_CRITICAL]; }
  if cross { flags := flags + [CROSS_BORDER]; }
  if !reporting { flags := flags + [BELOW]; }
  o := Out(factors, reporting, ew, nd, fr, recipients, disruption, users, loss, verdict, flags);
}

// Consumer: every postcondition is load-bearing.
method TwinPostconditionConsumer(disruption: real, users: int, loss: real,
  cascade: bool, malicious: bool, cross: bool, essential: bool)
{
  var o := TwinCompute(disruption, users, loss, cascade, malicious, cross, essential);
  assert o.service_disruption_hours == disruption;
  assert o.estimated_affected_users == users;
  assert o.estimated_financial_loss_eur == loss;
  assert o.triggering_factors == (if disruption >= 1.0 then [F_DISRUPTION] else []) + (if users >= 1000 then [F_USERS] else []) + (if loss >= 100000.0 then [F_LOSS] else []) + (if cascade then [F_CASCADE] else []) + (if malicious then [F_MALICIOUS] else []) + (if cross then [F_CROSS] else []);
  assert o.reporting_required == (|o.triggering_factors| > 0);
  assert o.early_warning_deadline_hours == (if o.reporting_required then MSOME(24) else MNONE);
  assert o.notification_deadline_hours == (if o.reporting_required then MSOME(72) else MNONE);
  assert o.final_report_deadline_days == (if o.reporting_required then MSOME(30) else MNONE);
  assert o.recipients == (if o.reporting_required then (if essential then [CSIRT, SUPERVISOR, SECTOR_REG] else [CSIRT, SUPERVISOR]) else []);
  assert o.significance_verdict == (if !o.reporting_required then NOT_SIGNIFICANT else if |o.triggering_factors| >= 3 || (cascade && malicious) || loss >= 1000000.0 then CRITICAL else SIGNIFICANT);
  assert o.compliance_flags == [ASSESSED] + (if o.reporting_required then [F_SIGNIFICANT] else []) + (if o.significance_verdict == CRITICAL then [F_CRITICAL] else []) + (if cross then [CROSS_BORDER] else []) + (if !o.reporting_required then [BELOW] else []);
}

method ConcretePins()
{
  var a := TwinCompute(0.0, 0, 0.0, false, false, false, false);
  assert !a.reporting_required;
  assert a.significance_verdict == NOT_SIGNIFICANT;
  assert a.early_warning_deadline_hours == MNONE;
  assert a.recipients == [];
  assert a.compliance_flags == [ASSESSED, BELOW];
  var b := TwinCompute(1.0, 0, 0.0, false, false, false, true);
  assert b.reporting_required;
  assert b.significance_verdict == SIGNIFICANT;
  assert b.early_warning_deadline_hours == MSOME(24);
  assert b.notification_deadline_hours == MSOME(72);
  assert b.final_report_deadline_days == MSOME(30);
  assert b.recipients == [CSIRT, SUPERVISOR, SECTOR_REG];
  var c := TwinCompute(0.0, 0, 0.0, true, true, false, false);
  assert c.significance_verdict == CRITICAL;
  assert c.compliance_flags == [ASSESSED, F_SIGNIFICANT, F_CRITICAL];
  var d := TwinCompute(0.0, 0, 1000000.0, false, false, true, false);
  assert d.significance_verdict == CRITICAL;
  assert d.compliance_flags == [ASSESSED, F_SIGNIFICANT, F_CRITICAL, CROSS_BORDER];
}

// Additive raw-input repair. Every declaration below is new. RawNum and
// RawBool carry the JSON type tag and the String() rendering of the value.
// RawStr carries a string only when the JSON field is a string, so the strict
// entity_classification === 'essential' test is decided here, not in the driver.
datatype RawNum = RawNum(tag: seq<char>, text: seq<char>)
datatype RawBool = RawBool(tag: seq<char>, text: seq<char>)
datatype RawStr = NoStr | SomeStr(s: seq<char>)

function isWs(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == (12 as char) || c == (11 as char)
}

function isDigit(c: char): bool
{
  '0' <= c <= '9'
}

function trimWs(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if isWs(s[0]) then trimWs(s[1..])
  else if isWs(s[|s| - 1]) then trimWs(s[..|s| - 1])
  else s
}

function digitVal(c: char): int
{
  if '0' <= c <= '9' then (c as int) - ('0' as int) else 0
}

lemma DigitValNonneg(c: char)
  ensures 0 <= digitVal(c)
{
}

function digitsToInt(t: seq<char>, i: int, end: int, acc: int): int
  requires 0 <= i <= end <= |t|
  decreases end - i
{
  if i == end then acc else digitsToInt(t, i + 1, end, acc * 10 + digitVal(t[i]))
}

lemma DigitsToIntNonneg(t: seq<char>, i: int, end: int, acc: int)
  requires 0 <= i <= end <= |t| && 0 <= acc
  ensures 0 <= digitsToInt(t, i, end, acc)
  decreases end - i
{
  if i < end {
    DigitValNonneg(t[i]);
    DigitsToIntNonneg(t, i + 1, end, acc * 10 + digitVal(t[i]));
  }
}

function digitsToReal(t: seq<char>, i: int, end: int, acc: real): real
  requires 0 <= i <= end <= |t|
  decreases end - i
{
  if i == end then acc else digitsToReal(t, i + 1, end, acc * 10.0 + (digitVal(t[i]) as real))
}

function allDigits(t: seq<char>, i: int): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then true else isDigit(t[i]) && allDigits(t, i + 1)
}

function findMarker(t: seq<char>, marker: char, i: int): int
  requires 0 <= i <= |t|
  decreases |t| - i
  ensures 0 <= findMarker(t, marker, i) < |t| || findMarker(t, marker, i) == -1
{
  if i == |t| then -1
  else if t[i] == marker then i
  else findMarker(t, marker, i + 1)
}

function mantDigits(m: seq<char>, i: int, seenDot: bool, seenDigit: bool): bool
  requires 0 <= i <= |m|
  decreases |m| - i
{
  if i == |m| then seenDigit
  else if isDigit(m[i]) then mantDigits(m, i + 1, seenDot, true)
  else if m[i] == '.' && !seenDot then mantDigits(m, i + 1, true, seenDigit)
  else false
}

function validMantissa(m: seq<char>): bool
{
  if |m| == 0 then false
  else if m[0] == '+' || m[0] == '-' then mantDigits(m, 1, false, false)
  else mantDigits(m, 0, false, false)
}

function validExponent(e: seq<char>): bool
{
  if |e| == 0 then false
  else if e[0] == '+' || e[0] == '-' then |e| > 1 && allDigits(e, 1)
  else allDigits(e, 0)
}

function expValue(e: seq<char>): int
{
  var start := if |e| > 0 && (e[0] == '+' || e[0] == '-') then 1 else 0;
  var mag := digitsToInt(e, start, |e|, 0);
  if |e| > 0 && e[0] == '-' then -mag else mag
}

function pow10(n: nat): real
  decreases n
  ensures 1.0 <= pow10(n)
{
  if n == 0 then 1.0 else pow10(n - 1) * 10.0
}

function pow10i(n: nat): int
  decreases n
  ensures 1 <= pow10i(n)
{
  if n == 0 then 1 else 10 * pow10i(n - 1)
}

function scale10(k: int): real
{
  if k >= 0 then pow10(k as nat) else 1.0 / pow10((-k) as nat)
}

function mantissaValue(m: seq<char>): real
{
  var neg := |m| > 0 && m[0] == '-';
  var body := if |m| > 0 && (m[0] == '+' || m[0] == '-') then m[1..] else m;
  var dot := findMarker(body, '.', 0);
  var ip := if dot < 0 then body else body[..dot];
  var fp: seq<char> := if dot < 0 then [] else body[dot + 1..];
  var v := digitsToReal(ip, 0, |ip|, 0.0) + digitsToReal(fp, 0, |fp|, 0.0) / pow10(|fp|);
  if neg then -v else v
}

function finiteDecimal(t: seq<char>): bool
{
  var e := findMarker(t, 'e', 0);
  var eUp := findMarker(t, 'E', 0);
  var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
  if mark < 0 then validMantissa(t)
  else validMantissa(t[..mark]) && mark + 1 < |t| && validExponent(t[mark + 1..]) && -308 <= expValue(t[mark + 1..]) <= 308
}

function decimalValue(t: seq<char>): real
{
  var e := findMarker(t, 'e', 0);
  var eUp := findMarker(t, 'E', 0);
  var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
  if mark < 0 then mantissaValue(t)
  else mantissaValue(t[..mark]) * scale10(expValue(t[mark + 1..]))
}

function numericFinite(t: seq<char>): bool
{
  var s := trimWs(t);
  s == "" || s == "true" || s == "false" || finiteDecimal(s)
}

function numericValue(t: seq<char>): real
{
  var s := trimWs(t);
  if s == "" then 0.0
  else if s == "true" then 0.0
  else if s == "false" then 0.0
  else decimalValue(s)
}

function floorNonnegDecimal(t: seq<char>): int
{
  var s := trimWs(t);
  var neg := |s| > 0 && s[0] == '-';
  var body := if |s| > 0 && (s[0] == '+' || s[0] == '-') then s[1..] else s;
  var e := findMarker(body, 'e', 0);
  var eUp := findMarker(body, 'E', 0);
  var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
  var mant := if mark < 0 then body else body[..mark];
  var ex := if mark < 0 then 0 else expValue(body[mark + 1..]);
  var dot := findMarker(mant, '.', 0);
  var ip := if dot < 0 then mant else mant[..dot];
  var fp: seq<char> := if dot < 0 then [] else mant[dot + 1..];
  var all := digitsToInt(ip + fp, 0, |ip| + |fp|, 0);
  var scale := |fp| - ex;
  if neg then 0
  else if scale <= 0 then all * pow10i((-scale) as nat)
  else all / pow10i(scale as nat)
}

function floorNonnegRaw(r: RawNum): int
{
  if r.tag == "boolean" then (if r.text == "true" then 1 else 0)
  else if r.tag == "null" || r.tag == "undefined" then 0
  else floorNonnegDecimal(r.text)
}

function rawFinite(r: RawNum): bool
{
  if r.tag == "undefined" then false
  else if r.tag == "null" then true
  else if r.tag == "boolean" then true
  else if r.tag == "number" then numericFinite(r.text)
  else if r.tag == "string" then numericFinite(r.text)
  else false
}

function rawValue(r: RawNum): real
{
  if r.tag == "null" then 0.0
  else if r.tag == "boolean" then (if r.text == "true" then 1.0 else 0.0)
  else numericValue(r.text)
}

function safeNum(r: RawNum): real
{
  if rawFinite(r) && rawValue(r) >= 0.0 then rawValue(r) else 0.0
}

function safeFloor(r: RawNum): int
{
  if rawFinite(r) && rawValue(r) >= 0.0 then floorNonnegRaw(r) else 0
}

function rawTrue(r: RawBool): bool
{
  var s := trimWs(r.text);
  if r.tag == "undefined" then false
  else if r.tag == "null" then false
  else if r.tag == "boolean" then s == "true"
  else if r.tag == "number" then
    (if s == "NaN" then false
     else if numericFinite(s) then numericValue(s) != 0.0
     else s == "Infinity" || s == "-Infinity")
  else if r.tag == "string" then |r.text| > 0
  else true
}

function rawEssential(r: RawStr): bool
{
  if r.SomeStr? then r.s == "essential" else false
}

lemma SafeClampBridge()
  ensures safeNum(RawNum("undefined", "undefined")) == 0.0
  ensures safeFloor(RawNum("undefined", "undefined")) == 0
  ensures safeNum(RawNum("number", "-5")) == 0.0
{
}

lemma RawTruthyBridge()
  ensures rawTrue(RawBool("boolean", "true"))
  ensures !rawTrue(RawBool("boolean", "false"))
  ensures !rawTrue(RawBool("undefined", "undefined"))
  ensures rawEssential(SomeStr("essential"))
  ensures !rawEssential(SomeStr("important"))
  ensures !rawEssential(NoStr)
{
}

method RawHelperConsumer()
{
  DigitValNonneg('7');
  assert 0 <= digitVal('7');
  DigitsToIntNonneg("150075", 0, 6, 0);
  assert 0 <= digitsToInt("150075", 0, 6, 0);
  SafeClampBridge();
  assert safeNum(RawNum("undefined", "undefined")) == 0.0;
  assert safeFloor(RawNum("undefined", "undefined")) == 0;
  assert safeNum(RawNum("number", "-5")) == 0.0;
  assert safeFloor(RawNum("number", "1500.75")) == 1500;
  RawTruthyBridge();
  assert rawTrue(RawBool("boolean", "true"));
  assert !rawTrue(RawBool("boolean", "false"));
  assert !rawTrue(RawBool("undefined", "undefined"));
  assert rawEssential(SomeStr("essential"));
  assert !rawEssential(SomeStr("important"));
  assert !rawEssential(NoStr);
}

method TwinComputeRaw(
  rawDisruption: RawNum,
  rawUsers: RawNum,
  rawLoss: RawNum,
  rawCascade: RawBool,
  rawMalicious: RawBool,
  rawCross: RawBool,
  rawClassification: RawStr
) returns (o: Out)
  // SPEC R1
  ensures o.service_disruption_hours == safeNum(rawDisruption)
  // SPEC R1
  ensures o.estimated_affected_users == safeFloor(rawUsers)
  // SPEC R1
  ensures o.estimated_financial_loss_eur == safeNum(rawLoss)
  // SPEC R2
  ensures o.triggering_factors == (if safeNum(rawDisruption) >= 1.0 then [F_DISRUPTION] else []) + (if safeFloor(rawUsers) >= 1000 then [F_USERS] else []) + (if safeNum(rawLoss) >= 100000.0 then [F_LOSS] else []) + (if rawTrue(rawCascade) then [F_CASCADE] else []) + (if rawTrue(rawMalicious) then [F_MALICIOUS] else []) + (if rawTrue(rawCross) then [F_CROSS] else [])
  // SPEC R3
  ensures o.reporting_required == (|o.triggering_factors| > 0)
  // SPEC R4
  ensures o.early_warning_deadline_hours == (if o.reporting_required then MSOME(24) else MNONE)
  // SPEC R4
  ensures o.notification_deadline_hours == (if o.reporting_required then MSOME(72) else MNONE)
  // SPEC R4
  ensures o.final_report_deadline_days == (if o.reporting_required then MSOME(30) else MNONE)
  // SPEC R5
  ensures o.recipients == (if o.reporting_required then (if rawEssential(rawClassification) then [CSIRT, SUPERVISOR, SECTOR_REG] else [CSIRT, SUPERVISOR]) else [])
  // SPEC R6
  ensures o.significance_verdict == (if !o.reporting_required then NOT_SIGNIFICANT else if |o.triggering_factors| >= 3 || (rawTrue(rawCascade) && rawTrue(rawMalicious)) || safeNum(rawLoss) >= 1000000.0 then CRITICAL else SIGNIFICANT)
  // SPEC R7
  ensures o.compliance_flags == [ASSESSED] + (if o.reporting_required then [F_SIGNIFICANT] else []) + (if o.significance_verdict == CRITICAL then [F_CRITICAL] else []) + (if rawTrue(rawCross) then [CROSS_BORDER] else []) + (if !o.reporting_required then [BELOW] else [])
{
  var d: real := safeNum(rawDisruption);
  var u: int := safeFloor(rawUsers);
  var l: real := safeNum(rawLoss);
  var c: bool := rawTrue(rawCascade);
  var m: bool := rawTrue(rawMalicious);
  var x: bool := rawTrue(rawCross);
  var e: bool := rawEssential(rawClassification);
  o := TwinCompute(d, u, l, c, m, x, e);
}

method RawPostconditionConsumer(
  rawDisruption: RawNum,
  rawUsers: RawNum,
  rawLoss: RawNum,
  rawCascade: RawBool,
  rawMalicious: RawBool,
  rawCross: RawBool,
  rawClassification: RawStr)
{
  var o := TwinComputeRaw(rawDisruption, rawUsers, rawLoss, rawCascade, rawMalicious, rawCross, rawClassification);
  assert o.service_disruption_hours == safeNum(rawDisruption);
  assert o.estimated_affected_users == safeFloor(rawUsers);
  assert o.estimated_financial_loss_eur == safeNum(rawLoss);
  assert o.triggering_factors == (if safeNum(rawDisruption) >= 1.0 then [F_DISRUPTION] else []) + (if safeFloor(rawUsers) >= 1000 then [F_USERS] else []) + (if safeNum(rawLoss) >= 100000.0 then [F_LOSS] else []) + (if rawTrue(rawCascade) then [F_CASCADE] else []) + (if rawTrue(rawMalicious) then [F_MALICIOUS] else []) + (if rawTrue(rawCross) then [F_CROSS] else []);
  assert o.reporting_required == (|o.triggering_factors| > 0);
  assert o.early_warning_deadline_hours == (if o.reporting_required then MSOME(24) else MNONE);
  assert o.notification_deadline_hours == (if o.reporting_required then MSOME(72) else MNONE);
  assert o.final_report_deadline_days == (if o.reporting_required then MSOME(30) else MNONE);
  assert o.recipients == (if o.reporting_required then (if rawEssential(rawClassification) then [CSIRT, SUPERVISOR, SECTOR_REG] else [CSIRT, SUPERVISOR]) else []);
  assert o.significance_verdict == (if !o.reporting_required then NOT_SIGNIFICANT else if |o.triggering_factors| >= 3 || (rawTrue(rawCascade) && rawTrue(rawMalicious)) || safeNum(rawLoss) >= 1000000.0 then CRITICAL else SIGNIFICANT);
  assert o.compliance_flags == [ASSESSED] + (if o.reporting_required then [F_SIGNIFICANT] else []) + (if o.significance_verdict == CRITICAL then [F_CRITICAL] else []) + (if rawTrue(rawCross) then [CROSS_BORDER] else []) + (if !o.reporting_required then [BELOW] else []);
}

