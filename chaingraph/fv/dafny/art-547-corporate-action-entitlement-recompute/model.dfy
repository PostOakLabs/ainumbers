// Corporate action entitlement recomputation model over exact rationals.
// Models compute(pp) output_payload fields including validation violations,
// cash and share entitlement modes, exact half-up rounding to 2 decimals,
// JavaScript whitespace trimming, and fixed metadata texts.

datatype StrInput =
  | SStr(s: seq<char>)
  | SMissing
  | SNull
  | SWrongType

datatype NumInput =
  | NFinite(v: real)
  | NPosInf
  | NNegInf
  | NNaN
  | NMissing
  | NNull

datatype OptReal =
  | NoReal
  | SomeReal(v: real)

datatype OptInt =
  | NoInt
  | SomeInt(v: int)

datatype OptStr =
  | NoStr
  | SomeStr(s: seq<char>)

datatype Violation = Violation(
  code: seq<char>,
  severity: seq<char>,
  field: seq<char>,
  message: seq<char>
)

datatype Out = Out(
  entitlement_computed: bool,
  corporate_action_type: seq<char>,
  entitlement_mode: OptStr,
  cash_entitlement: OptReal,
  whole_shares: OptInt,
  fractional_shares: OptReal,
  fractional_shares_present: bool,
  error_count: int,
  violations: seq<Violation>,
  reference_id: OptStr,
  dtcc_operator_mandate_basis: seq<char>,
  disambiguation: seq<char>,
  pii_note: seq<char>,
  not_legal_advice: seq<char>,
  table_version: seq<char>,
  table_source: seq<char>
)

const TABLE_VERSION: seq<char> := "DTC-CA-ISO20022-FIELDSET-23890-26-V1"
const TABLE_SOURCE: seq<char> := "DTCC Important Notice 23890-26 (legacy corporate-actions message format decommission -- DTCC operator mandate); ISO 20022 seev.031/seev.033/seev.035 corporate-action message family field set"
const MANDATE_BASIS: seq<char> := "DTCC Important Notice 23890-26 -- legacy corporate-actions message format decommission (DTCC operator mandate: PSE testing 2026-01, Test Facility 2026-03, PROD testing 2026-07, legacy decommission Q3 2027). This is a market-infrastructure migration deadline set by DTCC as CSD operator, NOT a regulatory or statutory deadline."
const DISAMBIGUATION_TEXT: seq<char> := "recompute_corporate_action_entitlement computes deterministic dividend/rights/split entitlement (entitlement = position_qty x ratio_or_rate, with per-type rounding/proration) for a single position at a record date. It does NOT validate DTC ISO 20022 message shape -- for structural message-shape validation use the DTC CA ISO 20022 message validator (art-546), which chains into this node's input. Fractional-share residue is FLAGGED, never priced -- this kernel fetches no market data and performs no security-master lookup."
const PII_NOTE_TEXT: seq<char> := "ZERO PII: position quantity, rate/ratio, corporate-action type, and record date only. No beneficial-owner name, account, or personal identifier enters this kernel -- use synthetic reference IDs."
const NOT_LEGAL_ADVICE_TEXT: seq<char> := "Not legal, tax, or accounting advice. Entitlement recompute output requires review by qualified operations staff before use in production DTC CA processing."

function IsJsSpace(c: char): bool
{
  var cp := c as int;
  (0x0009 <= cp <= 0x000D) ||
  cp == 0x0020 ||
  cp == 0x00A0 ||
  cp == 0x1680 ||
  (0x2000 <= cp <= 0x200A) ||
  cp == 0x2028 ||
  cp == 0x2029 ||
  cp == 0x202F ||
  cp == 0x205F ||
  cp == 0x3000 ||
  cp == 0xFEFF
}

function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else if IsJsSpace(s[0]) then TrimLeft(s[1..])
  else s
}

function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else if IsJsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1])
  else s
}

function {:opaque} JsTrim(s: seq<char>): seq<char>
{
  TrimRight(TrimLeft(s))
}

function SafeStr(x: StrInput): seq<char>
{
  match x {
    case SStr(s) => JsTrim(s)
    case _ => ""
  }
}

function UpperChar(c: char): char
{
  if 'a' <= c <= 'z' then ((c as int) - 32) as char else c
}

function {:opaque} ToUpperAscii(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else [UpperChar(s[0])] + ToUpperAscii(s[1..])
}

function FiniteNum(x: NumInput): OptReal
{
  match x {
    case NFinite(v) => SomeReal(v)
    case NNull => SomeReal(0.0)
    case _ => NoReal
  }
}

function ValidType(cat: seq<char>): bool
{
  cat == "DVCA" || cat == "DVSE" || cat == "RHDI" || cat == "SPLF" || cat == "SPLR"
}

function IsDigit(c: char): bool
{
  '0' <= c <= '9'
}

function {:opaque} IsIsoDate(s: seq<char>): bool
{
  |s| == 10 &&
  IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) &&
  s[4] == '-' &&
  IsDigit(s[5]) && IsDigit(s[6]) &&
  s[7] == '-' &&
  IsDigit(s[8]) && IsDigit(s[9])
}

function Round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function {:opaque} ExpectedViolations(cat: seq<char>, qtyOpt: OptReal, rateOpt: OptReal, rdate: seq<char>): seq<Violation>
{
  (if !ValidType(cat) then [Violation("INVALID_CORPORATE_ACTION_TYPE", "ERROR", "corporate_action_type", "corporate_action_type \"" + (if cat == "" then "(empty)" else cat) + "\" is not one of DVCA, DVSE, RHDI, SPLF, SPLR (" + TABLE_VERSION + ").")] else [])
  + (match qtyOpt {
      case NoReal => [Violation("MISSING_POSITION_QTY", "ERROR", "position_qty", "position_qty is required and must be a finite number.")]
      case SomeReal(q) => if q < 0.0 then [Violation("NEGATIVE_POSITION_QTY", "ERROR", "position_qty", "position_qty cannot be negative.")] else []
    })
  + (match rateOpt {
      case NoReal => [Violation("MISSING_RATIO_OR_RATE", "ERROR", "ratio_or_rate", "ratio_or_rate is required and must be a finite number.")]
      case SomeReal(r) => if r <= 0.0 then [Violation("NON_POSITIVE_RATIO_OR_RATE", "ERROR", "ratio_or_rate", "ratio_or_rate must be positive.")] else []
    })
  + (if rdate == "" then [Violation("MISSING_RECORD_DATE", "ERROR", "record_date", "record_date is required to date the entitlement computation.")]
     else if !IsIsoDate(rdate) then [Violation("INVALID_DATE_FORMAT", "ERROR", "record_date", "record_date \"" + rdate + "\" must be an ISO 8601 date (YYYY-MM-DD).")]
     else [])
}

method TwinCompute(
  corporate_action_type_in: StrInput,
  position_qty_in: NumInput,
  ratio_or_rate_in: NumInput,
  record_date_in: StrInput,
  reference_id_in: StrInput
) returns (o: Out)
  ensures o.violations == ExpectedViolations(ToUpperAscii(SafeStr(corporate_action_type_in)), FiniteNum(position_qty_in), FiniteNum(ratio_or_rate_in), SafeStr(record_date_in))
  ensures o.error_count == |o.violations|
  ensures o.entitlement_computed == (o.error_count == 0)
  ensures o.corporate_action_type == (if ValidType(ToUpperAscii(SafeStr(corporate_action_type_in))) then ToUpperAscii(SafeStr(corporate_action_type_in)) else "UNKNOWN")
  ensures o.entitlement_mode == (if !o.entitlement_computed then NoStr else if ToUpperAscii(SafeStr(corporate_action_type_in)) == "DVCA" then SomeStr("CASH") else SomeStr("SHARES"))
  ensures o.cash_entitlement == (if o.entitlement_computed && ToUpperAscii(SafeStr(corporate_action_type_in)) == "DVCA" && FiniteNum(position_qty_in).SomeReal? && FiniteNum(ratio_or_rate_in).SomeReal? then SomeReal(Round2(FiniteNum(position_qty_in).v * FiniteNum(ratio_or_rate_in).v)) else NoReal)
  ensures o.whole_shares == (if o.entitlement_computed && ToUpperAscii(SafeStr(corporate_action_type_in)) != "DVCA" && FiniteNum(position_qty_in).SomeReal? && FiniteNum(ratio_or_rate_in).SomeReal? then SomeInt((FiniteNum(position_qty_in).v * FiniteNum(ratio_or_rate_in).v).Floor) else NoInt)
  ensures o.fractional_shares == (if o.entitlement_computed && ToUpperAscii(SafeStr(corporate_action_type_in)) != "DVCA" && FiniteNum(position_qty_in).SomeReal? && FiniteNum(ratio_or_rate_in).SomeReal? then SomeReal(Round2(FiniteNum(position_qty_in).v * FiniteNum(ratio_or_rate_in).v - ((FiniteNum(position_qty_in).v * FiniteNum(ratio_or_rate_in).v).Floor as real))) else NoReal)
  ensures o.fractional_shares_present == (o.fractional_shares.SomeReal? && o.fractional_shares.v > 0.0)
  ensures o.reference_id == (if SafeStr(reference_id_in) == "" then NoStr else SomeStr(SafeStr(reference_id_in)))
  ensures o.dtcc_operator_mandate_basis == MANDATE_BASIS
  ensures o.disambiguation == DISAMBIGUATION_TEXT
  ensures o.pii_note == PII_NOTE_TEXT
  ensures o.not_legal_advice == NOT_LEGAL_ADVICE_TEXT
  ensures o.table_version == TABLE_VERSION
  ensures o.table_source == TABLE_SOURCE
{
  reveal ExpectedViolations;
  var cat := ToUpperAscii(SafeStr(corporate_action_type_in));
  var qtyOpt := FiniteNum(position_qty_in);
  var rateOpt := FiniteNum(ratio_or_rate_in);
  var rdate := SafeStr(record_date_in);
  var refId := SafeStr(reference_id_in);

  var violations: seq<Violation> := [];
  var isCash := cat == "DVCA";
  var validType := ValidType(cat);

  if !validType {
    var shown := if cat == "" then "(empty)" else cat;
    violations := violations + [Violation("INVALID_CORPORATE_ACTION_TYPE", "ERROR", "corporate_action_type", "corporate_action_type \"" + shown + "\" is not one of DVCA, DVSE, RHDI, SPLF, SPLR (" + TABLE_VERSION + ").")];
  }

  match qtyOpt {
    case NoReal =>
      violations := violations + [Violation("MISSING_POSITION_QTY", "ERROR", "position_qty", "position_qty is required and must be a finite number.")];
    case SomeReal(q) =>
      if q < 0.0 {
        violations := violations + [Violation("NEGATIVE_POSITION_QTY", "ERROR", "position_qty", "position_qty cannot be negative.")];
      }
  }

  match rateOpt {
    case NoReal =>
      violations := violations + [Violation("MISSING_RATIO_OR_RATE", "ERROR", "ratio_or_rate", "ratio_or_rate is required and must be a finite number.")];
    case SomeReal(r) =>
      if r <= 0.0 {
        violations := violations + [Violation("NON_POSITIVE_RATIO_OR_RATE", "ERROR", "ratio_or_rate", "ratio_or_rate must be positive.")];
      }
  }

  if rdate == "" {
    violations := violations + [Violation("MISSING_RECORD_DATE", "ERROR", "record_date", "record_date is required to date the entitlement computation.")];
  } else if !IsIsoDate(rdate) {
    violations := violations + [Violation("INVALID_DATE_FORMAT", "ERROR", "record_date", "record_date \"" + rdate + "\" must be an ISO 8601 date (YYYY-MM-DD).")];
  }

  var errorCount := |violations|;
  var computable := errorCount == 0;

  var entMode := NoStr;
  var cashEnt := NoReal;
  var wholeShares := NoInt;
  var fracShares := NoReal;
  var fracPresent := false;

  if computable {
    var q := qtyOpt.v;
    var r := rateOpt.v;
    var prod := q * r;
    if isCash {
      entMode := SomeStr("CASH");
      cashEnt := SomeReal(Round2(prod));
      assert prod == FiniteNum(position_qty_in).v * FiniteNum(ratio_or_rate_in).v;
      assert cashEnt == SomeReal(Round2(FiniteNum(position_qty_in).v * FiniteNum(ratio_or_rate_in).v));
    } else {
      entMode := SomeStr("SHARES");
      var w := prod.Floor;
      wholeShares := SomeInt(w);
      var f := Round2(prod - (w as real));
      fracShares := SomeReal(f);
      fracPresent := f > 0.0;
      assert prod == FiniteNum(position_qty_in).v * FiniteNum(ratio_or_rate_in).v;
      assert fracShares == SomeReal(Round2(FiniteNum(position_qty_in).v * FiniteNum(ratio_or_rate_in).v - ((FiniteNum(position_qty_in).v * FiniteNum(ratio_or_rate_in).v).Floor as real)));
    }
  }

  o := Out(
    computable,
    if validType then cat else "UNKNOWN",
    entMode,
    cashEnt,
    wholeShares,
    fracShares,
    fracPresent,
    errorCount,
    violations,
    if refId == "" then NoStr else SomeStr(refId),
    MANDATE_BASIS,
    DISAMBIGUATION_TEXT,
    PII_NOTE_TEXT,
    NOT_LEGAL_ADVICE_TEXT,
    TABLE_VERSION,
    TABLE_SOURCE
  );
}

method TwinComputeFull(
  corporate_action_type_in: StrInput,
  position_qty_in: NumInput,
  ratio_or_rate_in: NumInput,
  record_date_in: StrInput,
  reference_id_in: StrInput
) returns (o: Out)
{
  o := TwinCompute(corporate_action_type_in, position_qty_in, ratio_or_rate_in, record_date_in, reference_id_in);
}

method AssertSpec(
  corporate_action_type_in: StrInput,
  position_qty_in: NumInput,
  ratio_or_rate_in: NumInput,
  record_date_in: StrInput,
  reference_id_in: StrInput
)
{
  var o := TwinCompute(corporate_action_type_in, position_qty_in, ratio_or_rate_in, record_date_in, reference_id_in);
  assert o.violations == ExpectedViolations(ToUpperAscii(SafeStr(corporate_action_type_in)), FiniteNum(position_qty_in), FiniteNum(ratio_or_rate_in), SafeStr(record_date_in));
  assert o.error_count == |o.violations|;
  assert o.entitlement_computed == (o.error_count == 0);
  assert o.corporate_action_type == (if ValidType(ToUpperAscii(SafeStr(corporate_action_type_in))) then ToUpperAscii(SafeStr(corporate_action_type_in)) else "UNKNOWN");
  assert o.entitlement_mode == (if !o.entitlement_computed then NoStr else if ToUpperAscii(SafeStr(corporate_action_type_in)) == "DVCA" then SomeStr("CASH") else SomeStr("SHARES"));
  assert o.cash_entitlement == (if o.entitlement_computed && ToUpperAscii(SafeStr(corporate_action_type_in)) == "DVCA" && FiniteNum(position_qty_in).SomeReal? && FiniteNum(ratio_or_rate_in).SomeReal? then SomeReal(Round2(FiniteNum(position_qty_in).v * FiniteNum(ratio_or_rate_in).v)) else NoReal);
  assert o.whole_shares == (if o.entitlement_computed && ToUpperAscii(SafeStr(corporate_action_type_in)) != "DVCA" && FiniteNum(position_qty_in).SomeReal? && FiniteNum(ratio_or_rate_in).SomeReal? then SomeInt((FiniteNum(position_qty_in).v * FiniteNum(ratio_or_rate_in).v).Floor) else NoInt);
  assert o.fractional_shares == (if o.entitlement_computed && ToUpperAscii(SafeStr(corporate_action_type_in)) != "DVCA" && FiniteNum(position_qty_in).SomeReal? && FiniteNum(ratio_or_rate_in).SomeReal? then SomeReal(Round2(FiniteNum(position_qty_in).v * FiniteNum(ratio_or_rate_in).v - ((FiniteNum(position_qty_in).v * FiniteNum(ratio_or_rate_in).v).Floor as real))) else NoReal);
  assert o.fractional_shares_present == (o.fractional_shares.SomeReal? && o.fractional_shares.v > 0.0);
  assert o.reference_id == (if SafeStr(reference_id_in) == "" then NoStr else SomeStr(SafeStr(reference_id_in)));
  assert o.dtcc_operator_mandate_basis == MANDATE_BASIS;
  assert o.disambiguation == DISAMBIGUATION_TEXT;
  assert o.pii_note == PII_NOTE_TEXT;
  assert o.not_legal_advice == NOT_LEGAL_ADVICE_TEXT;
  assert o.table_version == TABLE_VERSION;
  assert o.table_source == TABLE_SOURCE;
}

lemma WitnessCashDividend()
  ensures ToUpperAscii(SafeStr(SStr("DVCA"))) == "DVCA"
  ensures IsIsoDate("2027-01-15")
  ensures Round2(1200.0 * 0.42) == 504.0
  ensures ExpectedViolations("DVCA", SomeReal(1200.0), SomeReal(0.42), "2027-01-15") == []
{
  reveal JsTrim, ToUpperAscii, IsIsoDate, ExpectedViolations;
  assert 1200.0 * 0.42 == 504.0;
  assert (504.0 * 100.0 + 0.5).Floor == 50400;
}

lemma WitnessRightsFractional()
  ensures (999.0 * 0.25).Floor == 249
  ensures Round2(999.0 * 0.25 - 249.0) == 0.75
  ensures ExpectedViolations("RHDI", SomeReal(999.0), SomeReal(0.25), "2027-03-10") == []
{
  reveal IsIsoDate, ExpectedViolations;
  assert 999.0 * 0.25 == 249.75;
  assert (0.75 * 100.0 + 0.5).Floor == 75;
}

lemma WitnessEmptyInput()
  ensures |ExpectedViolations("", NoReal, NoReal, "")| == 4
  ensures SafeStr(SStr([0x00A0 as char])) == ""
{
  reveal JsTrim, ExpectedViolations;
  var sp := [0x00A0 as char];
  assert IsJsSpace(sp[0]);
  assert sp[1..] == "";
  assert TrimLeft(sp) == "";
}
