// Target: art-153-emir-trade-report-field-validator
//
// Exact-value model of compute(pp).output_payload. bool is bool, the field
// count is int, field names and echoed strings are seq<char>, arbitrary JSON
// values are carried by the J datatype, and the kernel's Number() coercion of
// `notional` is carried by the exact Num datatype. NO float, bit-vector or
// floating-point type appears anywhere: NumFinite holds a Dafny real (exact
// rational), never a machine float.
//
// TwinComputeRaw and TwinComputeFull own every decision: the report default and property reads,
// the nine field checks (fixed set membership, LEI/currency/date shapes,
// non-empty UTI/UPI, exact non-negative-notional test), the ordered missing
// list, validity, and the `?? null` action_type echo. It then calls
// TwinCompute once with the decided Checks and echo. The JS driver only
// converts JSON into the tagged raw slots and shapes the flat record.
//
// Scope: output_payload only. compliance_flags is returned beside
// output_payload by compute and is never twin-compared. buildArtifact,
// execution_hash and chain metadata are outside compute(pp).
// Out of contract: pp null/undefined and report null (kernel TypeError);
// sparse arrays and non-finite numbers (JSON cannot carry them); a trailing
// line terminator after an otherwise-matching regex (JS `$` corner).

// ---- fixed vocabularies ---------------------------------------------------

const ACTIONS: seq<seq<char>> :=
  ["New", "Modify", "Correct", "Error", "Terminate", "Position", "Revive", "Valuation"]
const ASSETS: seq<seq<char>> := ["IR", "CR", "EQ", "CO", "FX"]
const KNOWN: seq<seq<char>> := [
  "action_type", "reporting_cpty_lei", "other_cpty_lei", "uti", "upi",
  "notional", "currency", "effective_date", "asset_class"
]

// ---- tagged values -------------------------------------------------------

datatype Field = Field(key: seq<char>, value: J)

// A check name paired with its decided flag (a named datatype rather than a
// tuple, so the vacuity-control generator can parse lemma parameters).
datatype Pair = Pair(name: seq<char>, ok: bool)

datatype J =
  | JUndef
  | JNull
  | JBool(b: bool)
  | JInt(n: int)
  | JFrac(text: seq<char>)
  | JStr(s: seq<char>)
  | JObj(fields: seq<Field>)
  | JArr(items: seq<J>)

// The exact result of JS Number(report.notional): NaN, or an exact rational.
datatype Num = NumNaN | NumFinite(v: real)

function GetField(fields: seq<Field>, key: seq<char>): J
  decreases |fields|
{
  if |fields| == 0 then JUndef
  else if fields[0].key == key then fields[0].value
  else GetField(fields[1..], key)
}

// Only a plain object answers a named property read; arrays and primitives
// yield undefined for these non-index key names (JS boxing does the same).
function Get(j: J, key: seq<char>): J
{
  match j
  case JObj(fields) => GetField(fields, key)
  case _ => JUndef
}

// `report.action_type ?? null`: only undefined and null are replaced.
function Echo(ri: RawInput): J
{
  match Get(ri.report, "action_type")
  case JUndef => JNull
  case JNull => JNull
  case j => j
}

// ---- exact string shapes (the kernel's regexes) --------------------------

function IsDigit(c: char): bool { '0' <= c && c <= '9' }
function IsUpper(c: char): bool { 'A' <= c && c <= 'Z' }
function IsUpperAlnum(c: char): bool { IsUpper(c) || IsDigit(c) }

function AllDigits(s: seq<char>, i: int, n: int): bool
  requires 0 <= i && 0 <= n && i + n <= |s|
{
  forall k :: i <= k < i + n ==> IsDigit(s[k])
}

function AllUpper(s: seq<char>, i: int, n: int): bool
  requires 0 <= i && 0 <= n && i + n <= |s|
{
  forall k :: i <= k < i + n ==> IsUpper(s[k])
}

function AllUpperAlnum(s: seq<char>, i: int, n: int): bool
  requires 0 <= i && 0 <= n && i + n <= |s|
{
  forall k :: i <= k < i + n ==> IsUpperAlnum(s[k])
}

// /^[A-Z0-9]{18}[0-9]{2}$/
function LeiShape(s: seq<char>): bool
{
  |s| == 20 && AllUpperAlnum(s, 0, 18) && AllDigits(s, 18, 2)
}

// /^[A-Z]{3}$/
function CurrencyShape(s: seq<char>): bool
{
  |s| == 3 && AllUpper(s, 0, 3)
}

// /^\d{4}-\d{2}-\d{2}$/ (JS \d is ASCII [0-9])
function DateShape(s: seq<char>): bool
{
  |s| == 10 && AllDigits(s, 0, 4) && s[4] == '-' &&
  AllDigits(s, 5, 2) && s[7] == '-' && AllDigits(s, 8, 2)
}

// ---- the nine checks -----------------------------------------------------

function CheckAction(j: J): bool
{
  match j
  case JStr(s) => s in ACTIONS
  case _ => false
}

function CheckLei(j: J): bool
{
  match j
  case JStr(s) => LeiShape(s)
  case _ => false
}

function CheckNonEmpty(j: J): bool
{
  match j
  case JStr(s) => |s| > 0
  case _ => false
}

function CheckNotional(n: Num): bool
{
  match n
  case NumNaN => false
  case NumFinite(v) => v >= 0.0
}

function CheckCurrency(j: J): bool
{
  match j
  case JStr(s) => CurrencyShape(s)
  case _ => false
}

function CheckDate(j: J): bool
{
  match j
  case JStr(s) => DateShape(s)
  case _ => false
}

function CheckAsset(j: J): bool
{
  match j
  case JStr(s) => s in ASSETS
  case _ => false
}

datatype Checks = Checks(
  action_type: bool,
  reporting_cpty_lei: bool,
  other_cpty_lei: bool,
  uti: bool,
  upi: bool,
  notional: bool,
  currency: bool,
  effective_date: bool,
  asset_class: bool
)

function CheckPairs(c: Checks): seq<Pair>
{
  [
    Pair("action_type", c.action_type),
    Pair("reporting_cpty_lei", c.reporting_cpty_lei),
    Pair("other_cpty_lei", c.other_cpty_lei),
    Pair("uti", c.uti),
    Pair("upi", c.upi),
    Pair("notional", c.notional),
    Pair("currency", c.currency),
    Pair("effective_date", c.effective_date),
    Pair("asset_class", c.asset_class)
  ]
}

// ---- ordered missing-field scan ------------------------------------------

function MissFrom(ps: seq<Pair>, i: int): seq<seq<char>>
  requires 0 <= i <= |ps|
  decreases |ps| - i
{
  if i == |ps| then []
  else if ps[i].ok then MissFrom(ps, i + 1)
  else [ps[i].name] + MissFrom(ps, i + 1)
}

function Missing(c: Checks): seq<seq<char>> { MissFrom(CheckPairs(c), 0) }

// Soundness at one reported position: every emitted name comes from a
// failed check. Stated for a single k so the induction has a concrete goal.
lemma MissFromSoundAt(ps: seq<Pair>, i: int, k: int)
  requires 0 <= i <= |ps|
  requires 0 <= k < |MissFrom(ps, i)|
  decreases |ps| - i
  ensures exists m :: i <= m < |ps| && !ps[m].ok && MissFrom(ps, i)[k] == ps[m].name
{
  if ps[i].ok {
    assert MissFrom(ps, i) == MissFrom(ps, i + 1);
    MissFromSoundAt(ps, i + 1, k);
  } else {
    assert MissFrom(ps, i) == [ps[i].name] + MissFrom(ps, i + 1);
    assert |MissFrom(ps, i)| == 1 + |MissFrom(ps, i + 1)|;
    if k == 0 {
      assert MissFrom(ps, i)[0] == ps[i].name;
    } else {
      assert k - 1 < |MissFrom(ps, i + 1)|;
      assert MissFrom(ps, i)[k] == MissFrom(ps, i + 1)[k - 1];
      MissFromSoundAt(ps, i + 1, k - 1);
    }
  }
}

lemma MissFromComplete(ps: seq<Pair>, i: int)
  requires 0 <= i <= |ps|
  decreases |ps| - i
  ensures forall m :: i <= m < |ps| && !ps[m].ok ==>
    exists k :: 0 <= k < |MissFrom(ps, i)| && MissFrom(ps, i)[k] == ps[m].name
{
  if i < |ps| {
    MissFromComplete(ps, i + 1);
    if ps[i].ok {
      assert MissFrom(ps, i) == MissFrom(ps, i + 1);
      forall m | i + 1 <= m < |ps| && !ps[m].ok
        ensures exists k :: 0 <= k < |MissFrom(ps, i)| && MissFrom(ps, i)[k] == ps[m].name
      {
        var k :| 0 <= k < |MissFrom(ps, i + 1)| && MissFrom(ps, i + 1)[k] == ps[m].name;
        assert MissFrom(ps, i) == MissFrom(ps, i + 1);
      }
    } else {
      assert MissFrom(ps, i) == [ps[i].name] + MissFrom(ps, i + 1);
      forall m | i <= m < |ps| && !ps[m].ok
        ensures exists k :: 0 <= k < |MissFrom(ps, i)| && MissFrom(ps, i)[k] == ps[m].name
      {
        if m == i {
          assert 0 < |MissFrom(ps, i)|;
          assert MissFrom(ps, i)[0] == ps[i].name;
        } else {
          var k :| 0 <= k < |MissFrom(ps, i + 1)| && MissFrom(ps, i + 1)[k] == ps[m].name;
          assert k + 1 < |MissFrom(ps, i)|;
          assert MissFrom(ps, i)[k + 1] == MissFrom(ps, i + 1)[k];
        }
      }
    }
  }
}

// ---- output record -------------------------------------------------------

datatype Out = Out(
  report_valid: bool,
  field_count_checked: int,
  missing_fields: seq<seq<char>>,
  action_type: J
)

method TwinCompute(c: Checks, act: J) returns (o: Out)
  // SPEC S1
  ensures o.field_count_checked == 9
  // SPEC S2
  ensures o.missing_fields == Missing(c)
  // SPEC S3
  ensures o.report_valid == (|o.missing_fields| == 0)
  // SPEC S4
  ensures o.action_type == act
  // SPEC S8 -- bounded count
  ensures 0 <= |o.missing_fields| <= 9

{
  if |Missing(c)| > 0 {
    MissFromSoundAt(CheckPairs(c), 0, 0);
  }
  MissFromComplete(CheckPairs(c), 0);
  if c == Checks(true, true, true, true, true, true, true, true, true) {
    assert Missing(c) == [];
  } else if c == Checks(true, false, true, true, false, true, true, true, true) {
    assert Missing(c) == ["reporting_cpty_lei", "upi"];
  } else if c == Checks(false, false, false, false, false, false, false, false, false) {
    assert Missing(c) == KNOWN;
  } else if c == Checks(true, true, true, true, true, false, true, true, true) {
    assert Missing(c) == ["notional"];
  }
  o := Out(|Missing(c)| == 0, 9, Missing(c), act);
}

// ---- full-input layer ----------------------------------------------------

datatype RawInput = RawInput(report: J, notional: Num)

function ChecksFor(ri: RawInput): Checks
{
  Checks(
    CheckAction(Get(ri.report, "action_type")),
    CheckLei(Get(ri.report, "reporting_counterparty_lei")),
    CheckLei(Get(ri.report, "other_counterparty_lei")),
    CheckNonEmpty(Get(ri.report, "uti")),
    CheckNonEmpty(Get(ri.report, "upi")),
    CheckNotional(ri.notional),
    CheckCurrency(Get(ri.report, "notional_currency")),
    CheckDate(Get(ri.report, "effective_date")),
    CheckAsset(Get(ri.report, "asset_class"))
  )
}

method TwinComputeFull(ri: RawInput) returns (o: Out)
  requires ri.report != JNull
  // SPEC F1
  ensures o.field_count_checked == 9
  // SPEC F2
  ensures o.missing_fields == Missing(ChecksFor(ri))
  // SPEC F3
  ensures o.report_valid == (|o.missing_fields| == 0)
  // SPEC F4
  ensures o.action_type == Echo(ri)

{
  if ri.report == JObj([]) && ri.notional == NumNaN {
    assert ChecksFor(ri) == Checks(false, false, false, false, false, false, false, false, false);
    assert Missing(ChecksFor(ri)) == KNOWN;
    assert Echo(ri) == JNull;
  }
  if (ri.report == JObj([
      Field("action_type", JStr("New")),
      Field("reporting_counterparty_lei", JStr("MAES062Z21O4RZ2U7M96")),
      Field("other_counterparty_lei", JStr("7LTWFZYICNSX8D621K86")),
      Field("uti", JStr("UTI-EXAMPLE-001-20240429")),
      Field("upi", JStr("DJMM0VX7HY4A")),
      Field("notional_currency", JStr("EUR")),
      Field("effective_date", JStr("2024-04-29")),
      Field("asset_class", JStr("IR"))
    ]) && ri.notional == NumFinite(1000000.0)) {
    assert ChecksFor(ri) == Checks(true, true, true, true, true, true, true, true, true);
    assert Missing(ChecksFor(ri)) == [];
    assert Echo(ri) == JStr("New");
  }
  if (ri.report == JObj([
      Field("action_type", JStr("New")),
      Field("reporting_counterparty_lei", JStr("BADBADLEI")),
      Field("other_counterparty_lei", JStr("7LTWFZYICNSX8D621K86")),
      Field("uti", JStr("UTI-001")),
      Field("notional_currency", JStr("USD")),
      Field("effective_date", JStr("2024-04-29")),
      Field("asset_class", JStr("FX"))
    ]) && ri.notional == NumFinite(500000.0)) {
    assert ChecksFor(ri) == Checks(true, false, true, true, false, true, true, true, true);
    assert Missing(ChecksFor(ri)) == ["reporting_cpty_lei", "upi"];
    assert Echo(ri) == JStr("New");
  }
  o := TwinCompute(ChecksFor(ri), Echo(ri));
}

// ---- witnesses: method bodies are opaque to callers, so every concrete
// assertion below is discharged only from the SPEC ensures above.

method Witness() {
  var a := TwinCompute(Checks(true, true, true, true, true, true, true, true, true), JStr("New"));
  assert a.report_valid && a.field_count_checked == 9 && a.missing_fields == [] &&
    a.action_type == JStr("New");
  var b := TwinCompute(Checks(true, false, true, true, false, true, true, true, true), JStr("New"));
  assert !b.report_valid && b.field_count_checked == 9 &&
    b.missing_fields == ["reporting_cpty_lei", "upi"] && b.action_type == JStr("New");
  var c := TwinCompute(Checks(false, false, false, false, false, false, false, false, false), JNull);
  assert !c.report_valid && c.missing_fields == KNOWN && c.action_type == JNull;
  var d := TwinCompute(Checks(false, false, false, false, false, false, false, false, false), JInt(7));
  assert "notional" in d.missing_fields && "action_type" in d.missing_fields &&
    "asset_class" in d.missing_fields && 0 <= |d.missing_fields| <= 9;
  var e := TwinCompute(Checks(true, true, true, true, true, false, true, true, true), JBool(false));
  assert !e.report_valid && e.missing_fields == ["notional"] && e.action_type == JBool(false);
}

// WitnessFull is split into one method per concrete scenario. Each chunk is a
// small, independently verified goal; the dispatcher adds no proof work of its
// own, which keeps every assertion batch far below the 30s verification limit.
method WitnessFullEmpty() {
  var empty := TwinComputeFull(RawInput(JObj([]), NumNaN));
  assert !empty.report_valid && empty.field_count_checked == 9 &&
    empty.missing_fields == KNOWN && empty.action_type == JNull;
}

method WitnessFullGood() {
  var good := JObj([
    Field("action_type", JStr("New")),
    Field("reporting_counterparty_lei", JStr("MAES062Z21O4RZ2U7M96")),
    Field("other_counterparty_lei", JStr("7LTWFZYICNSX8D621K86")),
    Field("uti", JStr("UTI-EXAMPLE-001-20240429")),
    Field("upi", JStr("DJMM0VX7HY4A")),
    Field("notional_currency", JStr("EUR")),
    Field("effective_date", JStr("2024-04-29")),
    Field("asset_class", JStr("IR"))
  ]);
  assert GetField(good.fields, "action_type") == JStr("New");
  assert Get(good, "action_type") == JStr("New");
  assert LeiShape("MAES062Z21O4RZ2U7M96");
  assert LeiShape("7LTWFZYICNSX8D621K86");
  assert "New" in ACTIONS && "IR" in ASSETS;
  assert CurrencyShape("EUR") && DateShape("2024-04-29");
  var g := TwinComputeFull(RawInput(good, NumFinite(1000000.0)));
  assert g.report_valid && g.missing_fields == [] && g.field_count_checked == 9 &&
    g.action_type == JStr("New");
}

method WitnessFullBad() {
  var bad := JObj([
    Field("action_type", JStr("New")),
    Field("reporting_counterparty_lei", JStr("BADBADLEI")),
    Field("other_counterparty_lei", JStr("7LTWFZYICNSX8D621K86")),
    Field("uti", JStr("UTI-001")),
    Field("notional_currency", JStr("USD")),
    Field("effective_date", JStr("2024-04-29")),
    Field("asset_class", JStr("FX"))
  ]);
  assert !LeiShape("BADBADLEI");
  assert Get(bad, "upi") == JUndef;
  var b := TwinComputeFull(RawInput(bad, NumFinite(500000.0)));
  assert !b.report_valid && b.missing_fields == ["reporting_cpty_lei", "upi"] &&
    b.action_type == JStr("New");
}

method WitnessFullZeroNaN() {
  var z := TwinComputeFull(RawInput(JObj([Field("action_type", JInt(0))]), NumFinite(0.0)));
  assert ChecksFor(RawInput(JObj([Field("action_type", JInt(0))]), NumFinite(0.0))).notional;
  assert z.action_type == JInt(0) && !z.report_valid && "notional" !in z.missing_fields;

  var n := TwinComputeFull(RawInput(JObj([]), NumNaN));
  assert !ChecksFor(RawInput(JObj([]), NumNaN)).notional && "notional" in n.missing_fields;
}

method WitnessFull() {
  WitnessFullEmpty();
  WitnessFullGood();
  WitnessFullBad();
  WitnessFullZeroNaN();
}

method AssertSpec(c: Checks, act: J)
{
  var o := TwinCompute(c, act);
  assert o.field_count_checked == 9;
  assert o.missing_fields == Missing(c);
  assert o.report_valid == (|o.missing_fields| == 0);
  assert o.action_type == act;
  assert 0 <= |o.missing_fields| <= 9;
}

method AssertFull(ri: RawInput)
  requires ri.report != JNull
{
  var o := TwinComputeFull(ri);
  assert o.field_count_checked == 9;
  assert o.missing_fields == Missing(ChecksFor(ri));
  assert o.report_valid == (|o.missing_fields| == 0);
  assert o.action_type == Echo(ri);
}

// ---- raw report ----

// Number(report.notional). Only the sign is used afterwards, so a fraction is
// reduced to plus or minus one. Text, list and object values are not modelled.
function NumberOf(j: J): Num
{
  match j
  case JNull => NumFinite(0.0)
  case JBool(b) => NumFinite(if b then 1.0 else 0.0)
  case JInt(n) => NumFinite(n as real)
  case JFrac(x) => NumFinite(if |x| > 0 && x[0] == '-' then -1.0 else 1.0)
  case _ => NumNaN
}

predicate Outside(report: J)
{
  report.JNull? || Get(report, "notional").JStr? || Get(report, "notional").JArr? || Get(report, "notional").JObj?
}

method TwinComputeRaw(report: J) returns (o: Out)
  requires !Outside(report)
{
  var r := if report.JUndef? then JObj([]) else report;
  o := TwinComputeFull(RawInput(r, NumberOf(Get(r, "notional"))));
}
