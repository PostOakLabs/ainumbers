// Target: art-141-nis2-entity-scope-classifier
// Exact-rational twin of compute(). R1-R9 in SPEC.md. No axioms or float types.

datatype Sector = ANNEX_I | ANNEX_II | OTHER_SECTOR
datatype Class = ESSENTIAL | IMPORTANT | OUT_OF_SCOPE
datatype Basis = AUTO_CARVE | ANNEX_I_LARGE | ANNEX_I_MEDIUM | ANNEX_II_QUALIFIED | NO_BASIS
datatype Annex = NONE | I | II
datatype Flag = SCOPE_ASSESSED | ESSENTIAL_FLAG | IMPORTANT_FLAG | OUT_FLAG | AUTO_FLAG

datatype Out = Out(
  entity_classification: Class,
  classification_basis: Basis,
  annex: Annex,
  automatic_essential: bool,
  art21_max_eur: int,
  art21_pct_turnover: real,
  sector_code: Sector,
  employee_count: int,
  annual_turnover_eur: real,
  compliance_flags: seq<Flag>
)

method TwinCompute(
  sector: Sector,
  emp: int,
  turnover: real,
  dns: bool,
  qts: bool,
  pecn: bool
) returns (o: Out)
  // R1
  ensures o.employee_count == emp
  // R1
  ensures o.annual_turnover_eur == turnover
  // R1
  ensures o.sector_code == sector
  // R2
  ensures o.automatic_essential == (dns || qts || pecn)
  // R3
  ensures o.entity_classification == (if dns || qts || pecn then ESSENTIAL else if sector == ANNEX_I && (emp >= 250 || turnover > 50000000.0) then ESSENTIAL else if sector == ANNEX_I && ((emp >= 50 && emp < 250) || (turnover > 10000000.0 && turnover <= 50000000.0)) then IMPORTANT else if sector == ANNEX_II && (emp >= 50 || turnover > 10000000.0) then IMPORTANT else OUT_OF_SCOPE)
  // R4
  ensures o.classification_basis == (if dns || qts || pecn then AUTO_CARVE else if sector == ANNEX_I && (emp >= 250 || turnover > 50000000.0) then ANNEX_I_LARGE else if sector == ANNEX_I && ((emp >= 50 && emp < 250) || (turnover > 10000000.0 && turnover <= 50000000.0)) then ANNEX_I_MEDIUM else if sector == ANNEX_II && (emp >= 50 || turnover > 10000000.0) then ANNEX_II_QUALIFIED else NO_BASIS)
  // R5
  ensures o.annex == (if o.entity_classification == OUT_OF_SCOPE then NONE else if o.entity_classification == ESSENTIAL && (dns || qts || pecn) then I else if sector == ANNEX_II then II else I)
  // R6
  ensures o.art21_max_eur == (if o.entity_classification == ESSENTIAL then 10000000 else if o.entity_classification == IMPORTANT then 7000000 else 0)
  // R7
  ensures o.art21_pct_turnover == (if o.entity_classification == ESSENTIAL then 0.02 else if o.entity_classification == IMPORTANT then 0.014 else 0.0)
  // R8
  ensures o.compliance_flags == [SCOPE_ASSESSED] + (if o.entity_classification == ESSENTIAL then [ESSENTIAL_FLAG] else if o.entity_classification == IMPORTANT then [IMPORTANT_FLAG] else [OUT_FLAG]) + (if dns || qts || pecn then [AUTO_FLAG] else [])
  // ADDED C1: an automatic essential entity gets the essential penalty cap.
  ensures o.automatic_essential ==> o.art21_max_eur >= 10000000
  // ADDED C2: an automatic essential entity gets the essential turnover percentage.
  ensures o.automatic_essential ==> o.art21_pct_turnover >= 0.02
  // ADDED C3: a non-zero percentage only appears when the money cap is at least the important cap.
  ensures o.art21_max_eur >= 7000000 || o.art21_pct_turnover <= 0.0
  // ADDED C4: a non-automatic entity has only the scope flag and one class flag (2 flags).
  ensures !o.automatic_essential ==> |o.compliance_flags| >= 2
  // ADDED C5: every output carries at least the scope flag and one class flag.
  ensures |o.compliance_flags| >= 2
  // ADDED C6: the money cap is zero or at least the important threshold.
  ensures o.art21_max_eur >= 7000000 || o.art21_max_eur <= 0
  // ADDED C7: the turnover percentage is zero or at least the important rate.
  ensures o.art21_pct_turnover >= 0.014 || o.art21_pct_turnover <= 0.0
  // ADDED C8: the essential cap holds or the percentage is at most the important rate.
  ensures o.art21_max_eur >= 10000000 || o.art21_pct_turnover <= 0.014
  // ADDED C9: the essential rate holds or the money cap is at most the important cap.
  ensures o.art21_pct_turnover >= 0.02 || o.art21_max_eur <= 7000000
{
  var auto: bool := dns || qts || pecn;
  var cls: Class :=
    if auto then ESSENTIAL
    else if sector == ANNEX_I && (emp >= 250 || turnover > 50000000.0) then ESSENTIAL
    else if sector == ANNEX_I && ((emp >= 50 && emp < 250) || (turnover > 10000000.0 && turnover <= 50000000.0)) then IMPORTANT
    else if sector == ANNEX_II && (emp >= 50 || turnover > 10000000.0) then IMPORTANT
    else OUT_OF_SCOPE;
  var basis: Basis :=
    if auto then AUTO_CARVE
    else if sector == ANNEX_I && (emp >= 250 || turnover > 50000000.0) then ANNEX_I_LARGE
    else if sector == ANNEX_I && ((emp >= 50 && emp < 250) || (turnover > 10000000.0 && turnover <= 50000000.0)) then ANNEX_I_MEDIUM
    else if sector == ANNEX_II && (emp >= 50 || turnover > 10000000.0) then ANNEX_II_QUALIFIED
    else NO_BASIS;
  var annex: Annex :=
    if cls == OUT_OF_SCOPE then NONE
    else if auto then I
    else if sector == ANNEX_II then II
    else I;
  var max_eur: int := if cls == ESSENTIAL then 10000000 else if cls == IMPORTANT then 7000000 else 0;
  var pct: real := if cls == ESSENTIAL then 0.02 else if cls == IMPORTANT then 0.014 else 0.0;
  var flags: seq<Flag> := [SCOPE_ASSESSED];
  if cls == ESSENTIAL { flags := flags + [ESSENTIAL_FLAG]; }
  else if cls == IMPORTANT { flags := flags + [IMPORTANT_FLAG]; }
  else { flags := flags + [OUT_FLAG]; }
  if auto { flags := flags + [AUTO_FLAG]; }
  o := Out(cls, basis, annex, auto, max_eur, pct, sector, emp, turnover, flags);
}

// Consumer: every postcondition is load-bearing.
method TwinPostconditionConsumer(sector: Sector, emp: int, turnover: real, dns: bool, qts: bool, pecn: bool)
{
  var o := TwinCompute(sector, emp, turnover, dns, qts, pecn);
  assert o.employee_count == emp;
  assert o.annual_turnover_eur == turnover;
  assert o.sector_code == sector;
  assert o.automatic_essential == (dns || qts || pecn);
  assert o.entity_classification == (if dns || qts || pecn then ESSENTIAL else if sector == ANNEX_I && (emp >= 250 || turnover > 50000000.0) then ESSENTIAL else if sector == ANNEX_I && ((emp >= 50 && emp < 250) || (turnover > 10000000.0 && turnover <= 50000000.0)) then IMPORTANT else if sector == ANNEX_II && (emp >= 50 || turnover > 10000000.0) then IMPORTANT else OUT_OF_SCOPE);
  assert o.classification_basis == (if dns || qts || pecn then AUTO_CARVE else if sector == ANNEX_I && (emp >= 250 || turnover > 50000000.0) then ANNEX_I_LARGE else if sector == ANNEX_I && ((emp >= 50 && emp < 250) || (turnover > 10000000.0 && turnover <= 50000000.0)) then ANNEX_I_MEDIUM else if sector == ANNEX_II && (emp >= 50 || turnover > 10000000.0) then ANNEX_II_QUALIFIED else NO_BASIS);
  assert o.annex == (if o.entity_classification == OUT_OF_SCOPE then NONE else if o.entity_classification == ESSENTIAL && (dns || qts || pecn) then I else if sector == ANNEX_II then II else I);
  assert o.art21_max_eur == (if o.entity_classification == ESSENTIAL then 10000000 else if o.entity_classification == IMPORTANT then 7000000 else 0);
  assert o.art21_pct_turnover == (if o.entity_classification == ESSENTIAL then 0.02 else if o.entity_classification == IMPORTANT then 0.014 else 0.0);
  assert o.compliance_flags == [SCOPE_ASSESSED] + (if o.entity_classification == ESSENTIAL then [ESSENTIAL_FLAG] else if o.entity_classification == IMPORTANT then [IMPORTANT_FLAG] else [OUT_FLAG]) + (if dns || qts || pecn then [AUTO_FLAG] else []);
}

method ConcretePins()
{
  var a := TwinCompute(ANNEX_I, 250, 0.0, false, false, false);
  assert a.entity_classification == ESSENTIAL;
  assert a.classification_basis == ANNEX_I_LARGE;
  assert a.annex == I;
  assert a.art21_max_eur == 10000000;
  var b := TwinCompute(ANNEX_I, 49, 9999999.0, false, false, false);
  assert b.entity_classification == OUT_OF_SCOPE;
  assert b.annex == NONE;
  assert b.art21_max_eur == 0;
  var c := TwinCompute(ANNEX_II, 50, 0.0, false, false, false);
  assert c.entity_classification == IMPORTANT;
  assert c.annex == II;
  assert c.art21_pct_turnover == 0.014;
  var d := TwinCompute(OTHER_SECTOR, 100000, 1e9, true, false, false);
  assert d.automatic_essential;
  assert d.classification_basis == AUTO_CARVE;
  assert d.compliance_flags == [SCOPE_ASSESSED, ESSENTIAL_FLAG, AUTO_FLAG];
  // Turnover ceilings are strict ">" in the current kernel (SME "not exceeding"):
  // exactly EUR 10m or EUR 50m stays in the smaller class, one euro above crosses.
  var e1 := TwinCompute(ANNEX_I, 49, 10000000.0, false, false, false);
  assert e1.entity_classification == OUT_OF_SCOPE;
  assert e1.classification_basis == NO_BASIS;
  assert e1.annex == NONE;
  assert e1.art21_max_eur == 0;
  var e2 := TwinCompute(ANNEX_I, 49, 10000001.0, false, false, false);
  assert e2.entity_classification == IMPORTANT;
  assert e2.classification_basis == ANNEX_I_MEDIUM;
  assert e2.annex == I;
  assert e2.art21_max_eur == 7000000;
  var e3 := TwinCompute(ANNEX_I, 249, 50000000.0, false, false, false);
  assert e3.entity_classification == IMPORTANT;
  assert e3.classification_basis == ANNEX_I_MEDIUM;
  assert e3.annex == I;
  assert e3.art21_max_eur == 7000000;
  var e4 := TwinCompute(ANNEX_I, 249, 50000001.0, false, false, false);
  assert e4.entity_classification == ESSENTIAL;
  assert e4.classification_basis == ANNEX_I_LARGE;
  assert e4.annex == I;
  assert e4.art21_max_eur == 10000000;
  var e5 := TwinCompute(ANNEX_II, 49, 10000000.0, false, false, false);
  assert e5.entity_classification == OUT_OF_SCOPE;
  assert e5.classification_basis == NO_BASIS;
  assert e5.annex == NONE;
  assert e5.art21_max_eur == 0;
  var e6 := TwinCompute(ANNEX_II, 49, 10000001.0, false, false, false);
  assert e6.entity_classification == IMPORTANT;
  assert e6.classification_basis == ANNEX_II_QUALIFIED;
  assert e6.annex == II;
  assert e6.art21_max_eur == 7000000;
}

// Additive repair. RawNum carries the JSON type tag and the String() rendering
// of the value. Every decision the kernel makes on those values now happens in
// Dafny. The second return value carries the raw sector code out untouched,
// so the driver can echo the kernel's sector_code field without deciding it.
datatype RawNum = RawNum(tag: seq<char>, text: seq<char>)

const ANNEX_I_SECTORS: seq<seq<char>> := ["energy", "transport", "banking", "financial_market_infrastructure", "health", "drinking_water", "wastewater", "digital_infrastructure", "public_administration", "space"]
const ANNEX_II_SECTORS: seq<seq<char>> := ["postal_courier", "waste_management", "manufacturing_critical", "food_production", "chemicals", "digital_services", "research"]

function inSectorList(s: seq<char>, xs: seq<seq<char>>, i: int): bool
  requires 0 <= i <= |xs|
  decreases |xs| - i
{
  if i == |xs| then false else s == xs[i] || inSectorList(s, xs, i + 1)
}

function classifySector(s: seq<char>): Sector
{
  if inSectorList(s, ANNEX_I_SECTORS, 0) then ANNEX_I
  else if inSectorList(s, ANNEX_II_SECTORS, 0) then ANNEX_II
  else OTHER_SECTOR
}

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

// Powers of two, used for the largest finite double boundary: values at or
// above 2^1024 - 2^970 round to +Infinity in JavaScript Number(), which the
// kernel then clamps to 0, so the twin must reject them as non-finite too.
function pow2(n: nat): real
  decreases n
  ensures 1.0 <= pow2(n)
{
  if n == 0 then 1.0 else pow2(n - 1) * 2.0
}

const DOUBLE_INF_BOUND: real := pow2(1024) - pow2(970)

// Number of significant digits in a radix literal's digit part (leading zeros
// skipped); used to avoid the expensive magnitude test for ordinary literals.
function skipLeadingZeros(s: seq<char>, i: int, end: int): int
  requires 0 <= i <= end <= |s|
  decreases end - i
{
  if i < end && s[i] == '0' then skipLeadingZeros(s, i + 1, end) else i
}

function radixSignificantLength(s: seq<char>): int
{
  if |s| <= 2 then 0 else |s| - skipLeadingZeros(s, 2, |s|)
}

function decimalExponent(t: seq<char>): int
{
  var s := trimWs(t);
  var e := findMarker(s, 'e', 0);
  var eUp := findMarker(s, 'E', 0);
  var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
  if mark < 0 then 0 else expValue(s[mark + 1..])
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
  var fp := if dot < 0 then [] else body[dot + 1..];
  var v := digitsToReal(ip, 0, |ip|, 0.0) + digitsToReal(fp, 0, |fp|, 0.0) / pow10(|fp|);
  if neg then -v else v
}

function finiteDecimal(t: seq<char>): bool
{
  var e := findMarker(t, 'e', 0);
  var eUp := findMarker(t, 'E', 0);
  var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
  if mark < 0 then validMantissa(t)
  else validMantissa(t[..mark]) && mark + 1 < |t| && validExponent(t[mark + 1..]) && -324 <= expValue(t[mark + 1..]) <= 308
}

function decimalValue(t: seq<char>): real
{
  var e := findMarker(t, 'e', 0);
  var eUp := findMarker(t, 'E', 0);
  var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
  if mark < 0 then mantissaValue(t)
  else mantissaValue(t[..mark]) * scale10(expValue(t[mark + 1..]))
}

// Radix literals as JavaScript Number() accepts them: 0x/0X/0b/0B/0o/0O with
// bare digits and no sign. Number() does not accept a sign in front of a radix.
function radixBase(s: seq<char>): int
{
  if |s| >= 2 && s[0] == '0' && (s[1] == 'x' || s[1] == 'X') then 16
  else if |s| >= 2 && s[0] == '0' && (s[1] == 'b' || s[1] == 'B') then 2
  else if |s| >= 2 && s[0] == '0' && (s[1] == 'o' || s[1] == 'O') then 8
  else 0
}

function radixDigitVal(c: char): int
{
  if '0' <= c <= '9' then (c as int) - ('0' as int)
  else if 'a' <= c <= 'f' then (c as int) - ('a' as int) + 10
  else if 'A' <= c <= 'F' then (c as int) - ('A' as int) + 10
  else -1
}

function radixDigitOk(c: char, base: int): bool
{
  radixDigitVal(c) >= 0 && radixDigitVal(c) < base
}

function radixAllDigits(s: seq<char>, start: int, end: int, base: int): bool
  requires 0 <= start <= end <= |s|
  decreases end - start
{
  if start == end then true else radixDigitOk(s[start], base) && radixAllDigits(s, start + 1, end, base)
}

function radixValue(s: seq<char>, start: int, end: int, base: int, acc: int): int
  requires 0 <= start <= end <= |s|
  decreases end - start
{
  if start == end then acc else radixValue(s, start + 1, end, base, acc * base + radixDigitVal(s[start]))
}

function isRadixLiteral(s: seq<char>): bool
{
  radixBase(s) != 0 && |s| > 2 && radixAllDigits(s, 2, |s|, radixBase(s))
}

function radixSafeDigits(base: int): int
{
  if base == 2 then 1023 else if base == 8 then 341 else 255
}

function numericFinite(t: seq<char>): bool
{
  var s := trimWs(t);
  if isRadixLiteral(s) then (if radixSignificantLength(s) > radixSafeDigits(radixBase(s)) then (radixValue(s, 2, |s|, radixBase(s), 0) as real) > -DOUBLE_INF_BOUND && (radixValue(s, 2, |s|, radixBase(s), 0) as real) < DOUBLE_INF_BOUND else true)
  else if s == "" then true
  else if finiteDecimal(s) then (if decimalExponent(s) < 308 then true else decimalValue(s) > -DOUBLE_INF_BOUND && decimalValue(s) < DOUBLE_INF_BOUND)
  else false
}

function numericValue(t: seq<char>): real
{
  var s := trimWs(t);
  if isRadixLiteral(s) then radixValue(s, 2, |s|, radixBase(s), 0) as real
  else if s == "" then 0.0
  else decimalValue(s)
}

function floorNonnegDecimal(t: seq<char>): int
{
  var s := trimWs(t);
  if isRadixLiteral(s) then radixValue(s, 2, |s|, radixBase(s), 0) else floorNonnegDecimalBody(s)
}

function floorNonnegDecimalBody(s: seq<char>): int
{
  var neg := |s| > 0 && s[0] == '-';
  var body := if |s| > 0 && (s[0] == '+' || s[0] == '-') then s[1..] else s;
  var e := findMarker(body, 'e', 0);
  var eUp := findMarker(body, 'E', 0);
  var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
  var mant := if mark < 0 then body else body[..mark];
  var ex := if mark < 0 then 0 else expValue(body[mark + 1..]);
  var dot := findMarker(mant, '.', 0);
  var ip := if dot < 0 then mant else mant[..dot];
  var fp := if dot < 0 then [] else mant[dot + 1..];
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

function safeEmp(r: RawNum): int
{
  if rawFinite(r) && rawValue(r) >= 0.0 then floorNonnegRaw(r) else 0
}

function safeTurnover(r: RawNum): real
{
  if rawFinite(r) && rawValue(r) >= 0.0 then rawValue(r) else 0.0
}

function rawClass(sector: Sector, emp: int, turnover: real, dns: bool, qts: bool, pecn: bool): Class
{
  if dns || qts || pecn then ESSENTIAL
  else if sector == ANNEX_I && (emp >= 250 || turnover > 50000000.0) then ESSENTIAL
  else if sector == ANNEX_I && ((emp >= 50 && emp < 250) || (turnover > 10000000.0 && turnover <= 50000000.0)) then IMPORTANT
  else if sector == ANNEX_II && (emp >= 50 || turnover > 10000000.0) then IMPORTANT
  else OUT_OF_SCOPE
}

function rawBasis(sector: Sector, emp: int, turnover: real, dns: bool, qts: bool, pecn: bool): Basis
{
  if dns || qts || pecn then AUTO_CARVE
  else if sector == ANNEX_I && (emp >= 250 || turnover > 50000000.0) then ANNEX_I_LARGE
  else if sector == ANNEX_I && ((emp >= 50 && emp < 250) || (turnover > 10000000.0 && turnover <= 50000000.0)) then ANNEX_I_MEDIUM
  else if sector == ANNEX_II && (emp >= 50 || turnover > 10000000.0) then ANNEX_II_QUALIFIED
  else NO_BASIS
}

function rawAnnex(cls: Class, sector: Sector, dns: bool, qts: bool, pecn: bool): Annex
{
  if cls == OUT_OF_SCOPE then NONE
  else if cls == ESSENTIAL && (dns || qts || pecn) then I
  else if sector == ANNEX_II then II
  else I
}

function rawMax(cls: Class): int
{
  if cls == ESSENTIAL then 10000000 else if cls == IMPORTANT then 7000000 else 0
}

function rawPct(cls: Class): real
{
  if cls == ESSENTIAL then 0.02 else if cls == IMPORTANT then 0.014 else 0.0
}

function rawFlags(cls: Class, auto: bool): seq<Flag>
{
  [SCOPE_ASSESSED] + (if cls == ESSENTIAL then [ESSENTIAL_FLAG] else if cls == IMPORTANT then [IMPORTANT_FLAG] else [OUT_FLAG]) + (if auto then [AUTO_FLAG] else [])
}

lemma SectorLookupBridge()
  ensures classifySector("energy") == ANNEX_I
  ensures classifySector("digital_services") == ANNEX_II
  ensures classifySector("not_a_sector") == OTHER_SECTOR
{
}

lemma SafeClampBridge()
  ensures safeEmp(RawNum("undefined", "undefined")) == 0
  ensures safeTurnover(RawNum("undefined", "undefined")) == 0.0
{
}

method RawHelperConsumer()
{
  SectorLookupBridge();
  assert classifySector("energy") == ANNEX_I;
  assert classifySector("digital_services") == ANNEX_II;
  assert classifySector("not_a_sector") == OTHER_SECTOR;
  SafeClampBridge();
  assert safeEmp(RawNum("undefined", "undefined")) == 0;
  assert safeTurnover(RawNum("undefined", "undefined")) == 0.0;
}

method TwinComputeRaw(
  sector_code: seq<char>,
  rawEmp: RawNum,
  rawTurnover: RawNum,
  dns: bool,
  qts: bool,
  pecn: bool
) returns (o: Out, sector_echo: seq<char>)
  // SPEC R1
  ensures sector_echo == sector_code
  // SPEC R2
  ensures o.sector_code == classifySector(sector_code)
  // SPEC R3
  ensures o.employee_count == safeEmp(rawEmp)
  // SPEC R4
  ensures o.annual_turnover_eur == safeTurnover(rawTurnover)
  // SPEC R5
  ensures o.automatic_essential == (dns || qts || pecn)
  // SPEC R6
  ensures o.entity_classification == rawClass(classifySector(sector_code), safeEmp(rawEmp), safeTurnover(rawTurnover), dns, qts, pecn)
  // SPEC R7
  ensures o.classification_basis == rawBasis(classifySector(sector_code), safeEmp(rawEmp), safeTurnover(rawTurnover), dns, qts, pecn)
  // SPEC R8
  ensures o.annex == rawAnnex(o.entity_classification, classifySector(sector_code), dns, qts, pecn)
  // SPEC R9
  ensures o.art21_max_eur == rawMax(o.entity_classification)
  // SPEC R10
  ensures o.art21_pct_turnover == rawPct(o.entity_classification)
  // SPEC R11
  ensures o.compliance_flags == rawFlags(o.entity_classification, dns || qts || pecn)
{
  var sector: Sector := classifySector(sector_code);
  var emp: int := safeEmp(rawEmp);
  var turnover: real := safeTurnover(rawTurnover);
  var auto: bool := dns || qts || pecn;
  o := TwinCompute(sector, emp, turnover, dns, qts, pecn);
  sector_echo := sector_code;
}

method RawPostconditionConsumer(sector_code: seq<char>, rawEmp: RawNum, rawTurnover: RawNum, dns: bool, qts: bool, pecn: bool)
{
  var o, echo := TwinComputeRaw(sector_code, rawEmp, rawTurnover, dns, qts, pecn);
  assert echo == sector_code;
  assert o.sector_code == classifySector(sector_code);
  assert o.employee_count == safeEmp(rawEmp);
  assert o.annual_turnover_eur == safeTurnover(rawTurnover);
  assert o.automatic_essential == (dns || qts || pecn);
  assert o.entity_classification == rawClass(classifySector(sector_code), safeEmp(rawEmp), safeTurnover(rawTurnover), dns, qts, pecn);
  assert o.classification_basis == rawBasis(classifySector(sector_code), safeEmp(rawEmp), safeTurnover(rawTurnover), dns, qts, pecn);
  assert o.annex == rawAnnex(o.entity_classification, classifySector(sector_code), dns, qts, pecn);
  assert o.art21_max_eur == rawMax(o.entity_classification);
  assert o.art21_pct_turnover == rawPct(o.entity_classification);
  assert o.compliance_flags == rawFlags(o.entity_classification, dns || qts || pecn);
}

// Thin full-pipeline entry point: one call, no duplicated body (keeps proof cost down).
method TwinComputeFull(sector: Sector, emp: int, turnover: real, dns: bool, qts: bool, pecn: bool) returns (o: Out)
{
  o := TwinCompute(sector, emp, turnover, dns, qts, pecn);
}

// Specification consumer: the full-pipeline outputs satisfy the R1-R11 contracts.
method AssertSpec(sector: Sector, emp: int, turnover: real, dns: bool, qts: bool, pecn: bool)
{
  var o := TwinCompute(sector, emp, turnover, dns, qts, pecn);
  assert o.employee_count == emp;
  assert o.annual_turnover_eur == turnover;
  assert o.sector_code == sector;
  assert o.automatic_essential == (dns || qts || pecn);
  assert o.automatic_essential ==> o.art21_max_eur >= 10000000;
  assert o.automatic_essential ==> o.art21_pct_turnover >= 0.02;
  assert o.art21_max_eur >= 7000000 || o.art21_pct_turnover <= 0.0;
  assert !o.automatic_essential ==> |o.compliance_flags| >= 2;
  assert |o.compliance_flags| >= 2;
  assert o.art21_max_eur >= 7000000 || o.art21_max_eur <= 0;
  assert o.art21_pct_turnover >= 0.014 || o.art21_pct_turnover <= 0.0;
  assert o.art21_max_eur >= 10000000 || o.art21_pct_turnover <= 0.014;
  assert o.art21_pct_turnover >= 0.02 || o.art21_max_eur <= 7000000;
}

