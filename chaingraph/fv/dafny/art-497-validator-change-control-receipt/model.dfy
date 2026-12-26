// Validator change-control receipt model over exact rationals.
// Models compute(pp) output_payload fields including strict statedness for
// weights and quorum counts, exact half-up rounding to 2 decimals, calendar
// date validation, JavaScript whitespace trimming, authorization chain
// filtering, quorum evaluation, and ordered structural exceptions.

datatype StrInput =
  | SStr(s: seq<char>)
  | SMissing
  | SNull
  | SWrongType

datatype ValInput =
  | VNum(v: real)
  | VPosInf
  | VNegInf
  | VNaN
  | VStr(s: seq<char>)
  | VMissing
  | VNull
  | VWrongType

datatype ArrInput =
  | Arr(items: seq<StrInput>)
  | ArrMissing
  | ArrNull
  | ArrWrongType

datatype OptReal =
  | NoReal
  | SomeReal(v: real)

datatype OptInt =
  | NoInt
  | SomeInt(v: int)

datatype OptStr =
  | NoStr
  | SomeStr(s: seq<char>)

datatype WeightRead =
  | WUnstated
  | WUnsafe
  | WNegative(v: real)
  | WStated(v: real)

datatype CountRead =
  | CUnstated
  | CUnsafe
  | CNegative(v: int)
  | CStated(v: int)

datatype Out = Out(
  validator_ref: OptStr,
  change_type: seq<char>,
  change_type_valid: bool,
  prior_weight: OptReal,
  posterior_weight: OptReal,
  weight_delta: OptReal,
  total_stake_weight: OptReal,
  share_of_total_pct: OptReal,
  authorization_chain: seq<seq<char>>,
  authorized: bool,
  quorum_required: OptInt,
  quorum_achieved: OptInt,
  quorum_status: seq<char>,
  effective_epoch: OptStr,
  as_of: OptStr,
  exceptions: seq<seq<char>>
)

const MAX_SAFE_INT: int := 9007199254740991
const MAX_SAFE_REAL: real := 9007199254740991.0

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

function OptStrFromInput(x: StrInput): OptStr
{
  match x {
    case SStr(s) =>
      var t := JsTrim(s);
      if |t| == 0 then NoStr else SomeStr(t)
    case _ => NoStr
  }
}

function RawStrFromInput(x: StrInput): seq<char>
{
  match x {
    case SStr(s) => s
    case _ => ""
  }
}

function IsAsciiDigit(c: char): bool
{
  '0' <= c <= '9'
}

function DigitVal(c: char): int
{
  if '0' <= c <= '9' then (c as int) - ('0' as int) else 0
}

function AllDigits(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true
  else IsAsciiDigit(s[0]) && AllDigits(s[1..])
}

function ParseNat(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0
  else ParseNat(s[..|s| - 1]) * 10 + DigitVal(s[|s| - 1])
}

function Pow10(n: nat): real
  decreases n
  ensures Pow10(n) >= 1.0
{
  if n == 0 then 1.0
  else 10.0 * Pow10(n - 1)
}

function FindDot(s: seq<char>): int
  decreases |s|
  ensures -1 <= FindDot(s) < |s|
{
  if |s| == 0 then -1
  else if s[0] == '.' then 0
  else
    var rest := FindDot(s[1..]);
    if rest < 0 then -1 else rest + 1
}

function ParseDecimalStr(s: seq<char>): OptReal
{
  var t := JsTrim(s);
  if |t| == 0 then NoReal
  else
    var neg := t[0] == '-';
    var body := if neg then t[1..] else t;
    if |body| == 0 then NoReal
    else
      var dot := FindDot(body);
      if dot == -1 then
        if AllDigits(body) then
          var n := ParseNat(body);
          SomeReal(if neg then -(n as real) else (n as real))
        else NoReal
      else
        var intPart := body[..dot];
        var fracPart := body[dot + 1..];
        if |intPart| == 0 || |fracPart| == 0 || !AllDigits(intPart) || !AllDigits(fracPart) then NoReal
        else
          var mag := (ParseNat(intPart) as real) + (ParseNat(fracPart) as real) / Pow10(|fracPart|);
          SomeReal(if neg then -mag else mag)
}

function ParseIntStr(s: seq<char>): OptInt
{
  var t := JsTrim(s);
  if |t| == 0 then NoInt
  else
    var neg := t[0] == '-';
    var body := if neg then t[1..] else t;
    if |body| == 0 || !AllDigits(body) then NoInt
    else
      var n := ParseNat(body);
      SomeInt(if neg then -n else n)
}

function ClassifyWeight(v: real): WeightRead
{
  if v > MAX_SAFE_REAL || v < -MAX_SAFE_REAL then WUnsafe
  else if v < 0.0 then WNegative(v)
  else WStated(v)
}

function {:opaque} ReadWeight(x: ValInput): WeightRead
{
  match x {
    case VNum(v) => ClassifyWeight(v)
    case VStr(s) =>
      match ParseDecimalStr(s) {
        case NoReal => WUnstated
        case SomeReal(v) => ClassifyWeight(v)
      }
    case _ => WUnstated
  }
}

function ClassifyCount(n: int): CountRead
{
  if n > MAX_SAFE_INT || n < -MAX_SAFE_INT then CUnsafe
  else if n < 0 then CNegative(n)
  else CStated(n)
}

function {:opaque} ReadCount(x: ValInput): CountRead
{
  match x {
    case VNum(v) =>
      if (v.Floor as real) == v then ClassifyCount(v.Floor)
      else CUnstated
    case VStr(s) =>
      match ParseIntStr(s) {
        case NoInt => CUnstated
        case SomeInt(n) => ClassifyCount(n)
      }
    case _ => CUnstated
  }
}

function WeightVal(w: WeightRead): OptReal
{
  match w {
    case WStated(v) => SomeReal(v)
    case WNegative(v) => SomeReal(v)
    case _ => NoReal
  }
}

function CountVal(c: CountRead): OptInt
{
  match c {
    case CStated(v) => SomeInt(v)
    case CNegative(v) => SomeInt(v)
    case _ => NoInt
  }
}

function IdentityItems(x: ArrInput): seq<StrInput>
{
  match x {
    case Arr(items) => items
    case _ => []
  }
}

function {:opaque} FilterChain(items: seq<StrInput>): seq<seq<char>>
  decreases |items|
{
  if |items| == 0 then []
  else
    var last := match items[|items| - 1] {
      case SStr(s) =>
        var t := JsTrim(s);
        if |t| > 0 then [t] else []
      case _ => []
    };
    FilterChain(items[..|items| - 1]) + last
}

function {:opaque} HasNonString(items: seq<StrInput>): bool
  decreases |items|
{
  if |items| == 0 then false
  else HasNonString(items[..|items| - 1]) || (!items[|items| - 1].SStr?)
}

function DaysInMonth(y: int, mo: int): int
{
  if mo == 1 || mo == 3 || mo == 5 || mo == 7 || mo == 8 || mo == 10 || mo == 12 then 31
  else if mo == 4 || mo == 6 || mo == 9 || mo == 11 then 30
  else if mo == 2 then
    if (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 then 29 else 28
  else 0
}

function {:opaque} IsRealCalendarDate(s: seq<char>): bool
{
  |s| == 10 &&
  IsAsciiDigit(s[0]) && IsAsciiDigit(s[1]) && IsAsciiDigit(s[2]) && IsAsciiDigit(s[3]) &&
  s[4] == '-' &&
  IsAsciiDigit(s[5]) && IsAsciiDigit(s[6]) &&
  s[7] == '-' &&
  IsAsciiDigit(s[8]) && IsAsciiDigit(s[9]) &&
  var y := DigitVal(s[0]) * 1000 + DigitVal(s[1]) * 100 + DigitVal(s[2]) * 10 + DigitVal(s[3]);
  var mo := DigitVal(s[5]) * 10 + DigitVal(s[6]);
  var d := DigitVal(s[8]) * 10 + DigitVal(s[9]);
  1 <= mo <= 12 && 1 <= d <= DaysInMonth(y, mo)
}

function Round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function {:opaque} ExType(rawType: seq<char>): seq<seq<char>>
{
  (if !(rawType == "add" || rawType == "remove" || rawType == "weight_change") then ["UNKNOWN_CHANGE_TYPE"] else [])
}

function {:opaque} ExPrior(prior: WeightRead): seq<seq<char>>
{
  (match prior {
      case WUnsafe => ["PRIOR_WEIGHT_UNSAFE_INTEGER"]
      case WNegative(_) => ["PRIOR_WEIGHT_NEGATIVE"]
      case WUnstated => ["PRIOR_WEIGHT_NOT_STATED"]
      case WStated(_) => []
    })
}

function {:opaque} ExPosterior(posterior: WeightRead): seq<seq<char>>
{
  (match posterior {
      case WUnsafe => ["POSTERIOR_WEIGHT_UNSAFE_INTEGER"]
      case WNegative(_) => ["POSTERIOR_WEIGHT_NEGATIVE"]
      case WUnstated => ["POSTERIOR_WEIGHT_NOT_STATED"]
      case WStated(_) => []
    })
}

function {:opaque} ExTotal(total: WeightRead): seq<seq<char>>
{
  (match total {
      case WUnsafe => ["TOTAL_STAKE_WEIGHT_UNSAFE_INTEGER"]
      case WNegative(_) => ["TOTAL_STAKE_WEIGHT_NEGATIVE"]
      case WUnstated => ["TOTAL_STAKE_WEIGHT_NOT_STATED"]
      case WStated(tv) => if tv == 0.0 then ["TOTAL_STAKE_WEIGHT_ZERO_OR_ABSENT"] else []
    })
}

function {:opaque} ExEvent(rawType: seq<char>, prior: WeightRead, posterior: WeightRead): seq<seq<char>>
{
  (if rawType == "add" then
      (if prior.WStated? && prior.v != 0.0 then ["ADD_WITH_NONZERO_PRIOR_WEIGHT"] else [])
      + (if posterior.WStated? && posterior.v <= 0.0 then ["ADD_WITH_NONPOSITIVE_POSTERIOR_WEIGHT"] else [])
    else if rawType == "remove" then
      (if posterior.WStated? && posterior.v != 0.0 then ["REMOVE_WITH_NONZERO_POSTERIOR_WEIGHT"] else [])
      + (if prior.WStated? && prior.v <= 0.0 then ["REMOVE_WITH_NONPOSITIVE_PRIOR_WEIGHT"] else [])
    else if rawType == "weight_change" then
      (if prior.WStated? && posterior.WStated? && prior.v == posterior.v then ["WEIGHT_CHANGE_WITH_NO_DELTA"] else [])
    else [])
}

function {:opaque} ExNonString(hasNonStr: bool): seq<seq<char>>
{
  (if hasNonStr then ["AUTHORIZING_IDENTITY_NOT_A_STRING"] else [])
}

function {:opaque} ExNoIdentity(chainLen: int): seq<seq<char>>
{
  (if chainLen <= 0 then ["NO_AUTHORIZING_IDENTITY"] else [])
}

function {:opaque} ExQuorum(qr: CountRead, qa: CountRead, chainLen: int): seq<seq<char>>
{
  (if qr.CUnsafe? then ["QUORUM_REQUIRED_UNSAFE_INTEGER"]
    else if qr.CNegative? then ["QUORUM_REQUIRED_NEGATIVE"]
    else if !(qr.CStated? && qr.v > 0) then ["QUORUM_REQUIRED_NOT_STATED"]
    else if qa.CUnsafe? then ["QUORUM_ACHIEVED_UNSAFE_INTEGER"]
    else if qa.CNegative? then ["QUORUM_ACHIEVED_NEGATIVE"]
    else if !qa.CStated? then ["QUORUM_ACHIEVED_NOT_STATED"]
    else if qa.v > chainLen then ["QUORUM_ACHIEVED_EXCEEDS_NAMED_AUTHORIZERS"]
    else [])
}

function {:opaque} ExEpoch(effectiveEpoch: OptStr): seq<seq<char>>
{
  (if effectiveEpoch.NoStr? then ["EFFECTIVE_EPOCH_MISSING"] else [])
}

function {:opaque} ExAsOf(asOfStated: OptStr): seq<seq<char>>
{
  (match asOfStated {
      case NoStr => ["AS_OF_MISSING"]
      case SomeStr(s) => if !IsRealCalendarDate(s) then ["AS_OF_INVALID_DATE"] else []
    })
}

function {:opaque} ExValidator(validatorRef: OptStr): seq<seq<char>>
{
  (if validatorRef.NoStr? then ["VALIDATOR_REF_MISSING"] else [])
}

function {:opaque} ExpectedExceptions(
  rawType: seq<char>,
  prior: WeightRead,
  posterior: WeightRead,
  total: WeightRead,
  hasNonStr: bool,
  chainLen: int,
  qr: CountRead,
  qa: CountRead,
  effectiveEpoch: OptStr,
  asOfStated: OptStr,
  validatorRef: OptStr
): seq<seq<char>>
{
  ExType(rawType)
  + ExPrior(prior)
  + ExPosterior(posterior)
  + ExTotal(total)
  + ExEvent(rawType, prior, posterior)
  + ExNonString(hasNonStr)
  + ExNoIdentity(chainLen)
  + ExQuorum(qr, qa, chainLen)
  + ExEpoch(effectiveEpoch)
  + ExAsOf(asOfStated)
  + ExValidator(validatorRef)
}

method StepPrior(prior: WeightRead) returns (r: seq<seq<char>>)
  ensures r == ExPrior(prior)
{
  reveal ExPrior;
  var e2: seq<seq<char>> := [];
  match prior {
    case WUnsafe => e2 := ["PRIOR_WEIGHT_UNSAFE_INTEGER"];
    case WNegative(_) => e2 := ["PRIOR_WEIGHT_NEGATIVE"];
    case WUnstated => e2 := ["PRIOR_WEIGHT_NOT_STATED"];
    case WStated(_) =>
  }
  r := e2;
}

method StepPosterior(posterior: WeightRead) returns (r: seq<seq<char>>)
  ensures r == ExPosterior(posterior)
{
  reveal ExPosterior;
  var e3: seq<seq<char>> := [];
  match posterior {
    case WUnsafe => e3 := ["POSTERIOR_WEIGHT_UNSAFE_INTEGER"];
    case WNegative(_) => e3 := ["POSTERIOR_WEIGHT_NEGATIVE"];
    case WUnstated => e3 := ["POSTERIOR_WEIGHT_NOT_STATED"];
    case WStated(_) =>
  }
  r := e3;
}

method StepTotal(total: WeightRead) returns (r: seq<seq<char>>)
  ensures r == ExTotal(total)
{
  reveal ExTotal;
  var e4: seq<seq<char>> := [];
  match total {
    case WUnsafe => e4 := ["TOTAL_STAKE_WEIGHT_UNSAFE_INTEGER"];
    case WNegative(_) => e4 := ["TOTAL_STAKE_WEIGHT_NEGATIVE"];
    case WUnstated => e4 := ["TOTAL_STAKE_WEIGHT_NOT_STATED"];
    case WStated(tv) =>
      if tv == 0.0 {
        e4 := ["TOTAL_STAKE_WEIGHT_ZERO_OR_ABSENT"];
      }
  }
  r := e4;
}

method StepEvent(rawType: seq<char>, prior: WeightRead, posterior: WeightRead) returns (r: seq<seq<char>>)
  ensures r == ExEvent(rawType, prior, posterior)
{
  reveal ExEvent;
  var e5: seq<seq<char>> := [];
  if rawType == "add" {
    if prior.WStated? && prior.v != 0.0 {
      e5 := e5 + ["ADD_WITH_NONZERO_PRIOR_WEIGHT"];
    }
    if posterior.WStated? && posterior.v <= 0.0 {
      e5 := e5 + ["ADD_WITH_NONPOSITIVE_POSTERIOR_WEIGHT"];
    }
  } else if rawType == "remove" {
    if posterior.WStated? && posterior.v != 0.0 {
      e5 := e5 + ["REMOVE_WITH_NONZERO_POSTERIOR_WEIGHT"];
    }
    if prior.WStated? && prior.v <= 0.0 {
      e5 := e5 + ["REMOVE_WITH_NONPOSITIVE_PRIOR_WEIGHT"];
    }
  } else if rawType == "weight_change" {
    if prior.WStated? && posterior.WStated? && prior.v == posterior.v {
      e5 := ["WEIGHT_CHANGE_WITH_NO_DELTA"];
    }
  }
  r := e5;
}

method StepChain(items: seq<StrInput>) returns (rc: seq<seq<char>>, rn: bool)
  ensures rc == FilterChain(items)
  ensures rn == HasNonString(items)
{
  var chain: seq<seq<char>> := [];
  var hasNonStr := false;
  var i := 0;
  assert chain == FilterChain(items[..0]) && hasNonStr == HasNonString(items[..0]) by { reveal FilterChain, HasNonString; }
  while i < |items|
    invariant 0 <= i <= |items|
    invariant chain == FilterChain(items[..i])
    invariant hasNonStr == HasNonString(items[..i])
  {
    var prefix := items[..i + 1];
    assert |prefix| == i + 1;
    assert prefix[..i] == items[..i];
    assert prefix[i] == items[i];
    match items[i] {
      case SStr(s) =>
        var t := JsTrim(s);
        if |t| > 0 {
          chain := chain + [t];
        } else {
          chain := chain + [];
        }
      case _ =>
        hasNonStr := true;
        chain := chain + [];
    }
    assert chain == FilterChain(prefix) by { reveal FilterChain; }
    assert hasNonStr == HasNonString(prefix) by { reveal HasNonString; }
    i := i + 1;
  }
  assert items[..|items|] == items;
  rc := chain;
  rn := hasNonStr;
}

method StepQuorum(qr: CountRead, qa: CountRead, chainLen: int) returns (st: seq<char>, r: seq<seq<char>>)
  ensures st == (if qr.CStated? && qr.v > 0 && qa.CStated? then (if qa.v >= qr.v then "MET" else "SHORT") else "UNQUANTIFIED")
  ensures r == ExQuorum(qr, qa, chainLen)
{
  reveal ExQuorum;
  var quorumStatus: seq<char> := "UNQUANTIFIED";
  var e8: seq<seq<char>> := [];
  if qr.CUnsafe? {
    e8 := ["QUORUM_REQUIRED_UNSAFE_INTEGER"];
  } else if qr.CNegative? {
    e8 := ["QUORUM_REQUIRED_NEGATIVE"];
  } else if !(qr.CStated? && qr.v > 0) {
    e8 := ["QUORUM_REQUIRED_NOT_STATED"];
  } else if qa.CUnsafe? {
    e8 := ["QUORUM_ACHIEVED_UNSAFE_INTEGER"];
  } else if qa.CNegative? {
    e8 := ["QUORUM_ACHIEVED_NEGATIVE"];
  } else if !qa.CStated? {
    e8 := ["QUORUM_ACHIEVED_NOT_STATED"];
  } else {
    quorumStatus := if qa.v >= qr.v then "MET" else "SHORT";
    if qa.v > chainLen {
      e8 := ["QUORUM_ACHIEVED_EXCEEDS_NAMED_AUTHORIZERS"];
    }
  }
  st := quorumStatus;
  r := e8;
}

method StepAsOf(asOfStated: OptStr) returns (ro: OptStr, r: seq<seq<char>>)
  ensures ro == (if asOfStated.SomeStr? && IsRealCalendarDate(asOfStated.s) then asOfStated else NoStr)
  ensures r == ExAsOf(asOfStated)
{
  reveal ExAsOf;
  var asOf := NoStr;
  var e10: seq<seq<char>> := [];
  match asOfStated {
    case NoStr =>
      e10 := ["AS_OF_MISSING"];
    case SomeStr(s) =>
      if IsRealCalendarDate(s) {
        asOf := SomeStr(s);
      } else {
        e10 := ["AS_OF_INVALID_DATE"];
      }
  }
  ro := asOf;
  r := e10;
}

method TwinCompute(
  validator_ref_in: StrInput,
  change_type_in: StrInput,
  prior_weight_in: ValInput,
  posterior_weight_in: ValInput,
  total_stake_weight_in: ValInput,
  authorizing_identities_in: ArrInput,
  quorum_required_in: ValInput,
  quorum_achieved_in: ValInput,
  effective_epoch_in: StrInput,
  as_of_in: StrInput
) returns (o: Out)
  ensures o.validator_ref == OptStrFromInput(validator_ref_in)
  ensures o.change_type_valid == (RawStrFromInput(change_type_in) == "add" || RawStrFromInput(change_type_in) == "remove" || RawStrFromInput(change_type_in) == "weight_change")
  ensures o.change_type == (if RawStrFromInput(change_type_in) == "" then "unstated" else RawStrFromInput(change_type_in))
  ensures o.prior_weight == WeightVal(ReadWeight(prior_weight_in))
  ensures o.posterior_weight == WeightVal(ReadWeight(posterior_weight_in))
  ensures o.weight_delta == (if ReadWeight(prior_weight_in).WStated? && ReadWeight(posterior_weight_in).WStated? then SomeReal(ReadWeight(posterior_weight_in).v - ReadWeight(prior_weight_in).v) else NoReal)
  ensures o.total_stake_weight == WeightVal(ReadWeight(total_stake_weight_in))
  ensures o.share_of_total_pct == (if ReadWeight(prior_weight_in).WStated? && ReadWeight(posterior_weight_in).WStated? && ReadWeight(total_stake_weight_in).WStated? && ReadWeight(total_stake_weight_in).v > 0.0 then SomeReal(Round2(((ReadWeight(posterior_weight_in).v - ReadWeight(prior_weight_in).v) / ReadWeight(total_stake_weight_in).v) * 100.0)) else NoReal)
  ensures o.authorization_chain == FilterChain(IdentityItems(authorizing_identities_in))
  ensures o.authorized == (|o.authorization_chain| > 0)
  ensures o.quorum_required == CountVal(ReadCount(quorum_required_in))
  ensures o.quorum_achieved == CountVal(ReadCount(quorum_achieved_in))
  ensures o.quorum_status == (if ReadCount(quorum_required_in).CStated? && ReadCount(quorum_required_in).v > 0 && ReadCount(quorum_achieved_in).CStated? then (if ReadCount(quorum_achieved_in).v >= ReadCount(quorum_required_in).v then "MET" else "SHORT") else "UNQUANTIFIED")
  ensures o.effective_epoch == OptStrFromInput(effective_epoch_in)
  ensures o.as_of == (if OptStrFromInput(as_of_in).SomeStr? && IsRealCalendarDate(OptStrFromInput(as_of_in).s) then OptStrFromInput(as_of_in) else NoStr)
  ensures o.exceptions == ExpectedExceptions(
    RawStrFromInput(change_type_in),
    ReadWeight(prior_weight_in),
    ReadWeight(posterior_weight_in),
    ReadWeight(total_stake_weight_in),
    HasNonString(IdentityItems(authorizing_identities_in)),
    |o.authorization_chain|,
    ReadCount(quorum_required_in),
    ReadCount(quorum_achieved_in),
    OptStrFromInput(effective_epoch_in),
    OptStrFromInput(as_of_in),
    OptStrFromInput(validator_ref_in)
  )
{
  var validatorRef := OptStrFromInput(validator_ref_in);
  var rawType := RawStrFromInput(change_type_in);
  var changeTypeValid := rawType == "add" || rawType == "remove" || rawType == "weight_change";
  var changeType := if changeTypeValid then rawType else if rawType == "" then "unstated" else rawType;

  var e1: seq<seq<char>> := [];
  if !changeTypeValid {
    e1 := ["UNKNOWN_CHANGE_TYPE"];
  }
  assert e1 == ExType(rawType) by { reveal ExType; }

  var prior := ReadWeight(prior_weight_in);
  var posterior := ReadWeight(posterior_weight_in);
  var e2 := StepPrior(prior);

  var e3 := StepPosterior(posterior);

  var priorWeight := WeightVal(prior);
  var posteriorWeight := WeightVal(posterior);
  var weightDelta := if prior.WStated? && posterior.WStated? then SomeReal(posterior.v - prior.v) else NoReal;

  var total := ReadWeight(total_stake_weight_in);
  var e4 := StepTotal(total);

  var totalStakeWeight := WeightVal(total);
  var shareOfTotalPct := if total.WStated? && total.v > 0.0 && weightDelta.SomeReal?
    then SomeReal(Round2((weightDelta.v / total.v) * 100.0))
    else NoReal;

  var e5 := StepEvent(rawType, prior, posterior);

  var items := IdentityItems(authorizing_identities_in);
  var chain, hasNonStr := StepChain(items);

  var e6: seq<seq<char>> := [];
  if hasNonStr {
    e6 := ["AUTHORIZING_IDENTITY_NOT_A_STRING"];
  }
  var authorized := |chain| > 0;
  var e7: seq<seq<char>> := [];
  if !authorized {
    e7 := ["NO_AUTHORIZING_IDENTITY"];
  }
  assert e6 == ExNonString(hasNonStr) by { reveal ExNonString; }
  assert e7 == ExNoIdentity(|chain|) by { reveal ExNoIdentity; }

  var qr := ReadCount(quorum_required_in);
  var qa := ReadCount(quorum_achieved_in);
  var quorumRequired := CountVal(qr);
  var quorumAchieved := CountVal(qa);
  var quorumStatus, e8 := StepQuorum(qr, qa, |chain|);

  var effectiveEpoch := OptStrFromInput(effective_epoch_in);
  var e9: seq<seq<char>> := [];
  if effectiveEpoch.NoStr? {
    e9 := ["EFFECTIVE_EPOCH_MISSING"];
  }
  assert e9 == ExEpoch(effectiveEpoch) by { reveal ExEpoch; }

  var asOfStated := OptStrFromInput(as_of_in);
  var asOf, e10 := StepAsOf(asOfStated);

  var e11: seq<seq<char>> := [];
  if validatorRef.NoStr? {
    e11 := ["VALIDATOR_REF_MISSING"];
  }
  assert e11 == ExValidator(validatorRef) by { reveal ExValidator; }

  var exceptions := e1 + e2 + e3 + e4 + e5 + e6 + e7 + e8 + e9 + e10 + e11;
  assert exceptions == ExpectedExceptions(rawType, prior, posterior, total, hasNonStr, |chain|, qr, qa, effectiveEpoch, asOfStated, validatorRef) by { reveal ExpectedExceptions; }

  o := Out(
    validatorRef,
    changeType,
    changeTypeValid,
    priorWeight,
    posteriorWeight,
    weightDelta,
    totalStakeWeight,
    shareOfTotalPct,
    chain,
    authorized,
    quorumRequired,
    quorumAchieved,
    quorumStatus,
    effectiveEpoch,
    asOf,
    exceptions
  );
}

method TwinComputeFull(
  validator_ref_in: StrInput,
  change_type_in: StrInput,
  prior_weight_in: ValInput,
  posterior_weight_in: ValInput,
  total_stake_weight_in: ValInput,
  authorizing_identities_in: ArrInput,
  quorum_required_in: ValInput,
  quorum_achieved_in: ValInput,
  effective_epoch_in: StrInput,
  as_of_in: StrInput
) returns (o: Out)
{
  o := TwinCompute(
    validator_ref_in,
    change_type_in,
    prior_weight_in,
    posterior_weight_in,
    total_stake_weight_in,
    authorizing_identities_in,
    quorum_required_in,
    quorum_achieved_in,
    effective_epoch_in,
    as_of_in
  );
}

method AssertSpec(
  validator_ref_in: StrInput,
  change_type_in: StrInput,
  prior_weight_in: ValInput,
  posterior_weight_in: ValInput,
  total_stake_weight_in: ValInput,
  authorizing_identities_in: ArrInput,
  quorum_required_in: ValInput,
  quorum_achieved_in: ValInput,
  effective_epoch_in: StrInput,
  as_of_in: StrInput
)
{
  var o := TwinCompute(
    validator_ref_in,
    change_type_in,
    prior_weight_in,
    posterior_weight_in,
    total_stake_weight_in,
    authorizing_identities_in,
    quorum_required_in,
    quorum_achieved_in,
    effective_epoch_in,
    as_of_in
  );
  assert o.validator_ref == OptStrFromInput(validator_ref_in);
  assert o.change_type_valid == (RawStrFromInput(change_type_in) == "add" || RawStrFromInput(change_type_in) == "remove" || RawStrFromInput(change_type_in) == "weight_change");
  assert o.change_type == (if RawStrFromInput(change_type_in) == "" then "unstated" else RawStrFromInput(change_type_in));
  assert o.prior_weight == WeightVal(ReadWeight(prior_weight_in));
  assert o.posterior_weight == WeightVal(ReadWeight(posterior_weight_in));
  assert o.weight_delta == (if ReadWeight(prior_weight_in).WStated? && ReadWeight(posterior_weight_in).WStated? then SomeReal(ReadWeight(posterior_weight_in).v - ReadWeight(prior_weight_in).v) else NoReal);
  assert o.total_stake_weight == WeightVal(ReadWeight(total_stake_weight_in));
  assert o.share_of_total_pct == (if ReadWeight(prior_weight_in).WStated? && ReadWeight(posterior_weight_in).WStated? && ReadWeight(total_stake_weight_in).WStated? && ReadWeight(total_stake_weight_in).v > 0.0 then SomeReal(Round2(((ReadWeight(posterior_weight_in).v - ReadWeight(prior_weight_in).v) / ReadWeight(total_stake_weight_in).v) * 100.0)) else NoReal);
  assert o.authorization_chain == FilterChain(IdentityItems(authorizing_identities_in));
  assert o.authorized == (|o.authorization_chain| > 0);
  assert o.quorum_required == CountVal(ReadCount(quorum_required_in));
  assert o.quorum_achieved == CountVal(ReadCount(quorum_achieved_in));
  assert o.quorum_status == (if ReadCount(quorum_required_in).CStated? && ReadCount(quorum_required_in).v > 0 && ReadCount(quorum_achieved_in).CStated? then (if ReadCount(quorum_achieved_in).v >= ReadCount(quorum_required_in).v then "MET" else "SHORT") else "UNQUANTIFIED");
  assert o.effective_epoch == OptStrFromInput(effective_epoch_in);
  assert o.as_of == (if OptStrFromInput(as_of_in).SomeStr? && IsRealCalendarDate(OptStrFromInput(as_of_in).s) then OptStrFromInput(as_of_in) else NoStr);
  assert o.exceptions == ExpectedExceptions(
    RawStrFromInput(change_type_in),
    ReadWeight(prior_weight_in),
    ReadWeight(posterior_weight_in),
    ReadWeight(total_stake_weight_in),
    HasNonString(IdentityItems(authorizing_identities_in)),
    |o.authorization_chain|,
    ReadCount(quorum_required_in),
    ReadCount(quorum_achieved_in),
    OptStrFromInput(effective_epoch_in),
    OptStrFromInput(as_of_in),
    OptStrFromInput(validator_ref_in)
  );
}

lemma WitnessWeightChangeQuorumMet()
  ensures OptStrFromInput(SStr("VAL-07")) == SomeStr("VAL-07")
  ensures ReadWeight(VNum(1200.0)) == WStated(1200.0)
  ensures ReadWeight(VNum(1500.0)) == WStated(1500.0)
  ensures ReadWeight(VNum(50000.0)) == WStated(50000.0)
  ensures Round2(((1500.0 - 1200.0) / 50000.0) * 100.0) == 0.6
  ensures FilterChain([SStr("ID-A"), SStr("ID-B"), SStr("ID-C")]) == ["ID-A", "ID-B", "ID-C"]
  ensures !HasNonString([SStr("ID-A"), SStr("ID-B"), SStr("ID-C")])
  ensures ReadCount(VNum(3.0)) == CStated(3)
  ensures IsRealCalendarDate("2026-07-30")
  ensures ExpectedExceptions(
    "weight_change",
    WStated(1200.0), WStated(1500.0), WStated(50000.0),
    false, 3,
    CStated(3), CStated(3),
    SomeStr("epoch-4821"), SomeStr("2026-07-30"), SomeStr("VAL-07")
  ) == []
{
  reveal JsTrim, ReadWeight, ReadCount, FilterChain, HasNonString, IsRealCalendarDate, ExpectedExceptions, ExType, ExPrior, ExPosterior, ExTotal, ExEvent, ExNonString, ExNoIdentity, ExQuorum, ExEpoch, ExAsOf, ExValidator;
  assert ((1500.0 - 1200.0) / 50000.0) * 100.0 == 0.6;
  assert (0.6 * 100.0 + 0.5).Floor == 60;
  assert (3.0).Floor == 3;
  var items := [SStr("ID-A"), SStr("ID-B"), SStr("ID-C")];
  assert items[..0] == [];
  assert items[..1] == [SStr("ID-A")];
  assert items[..2] == [SStr("ID-A"), SStr("ID-B")];
  assert items[..3] == items;
  assert FilterChain(items[..1]) == ["ID-A"];
  assert FilterChain(items[..2]) == ["ID-A", "ID-B"];
  assert FilterChain(items[..3]) == ["ID-A", "ID-B", "ID-C"];
  assert !HasNonString(items[..1]);
  assert !HasNonString(items[..2]);
  assert !HasNonString(items[..3]);
}

lemma WitnessAddEventQuorumShort()
  ensures OptStrFromInput(SStr("VAL-19")) == SomeStr("VAL-19")
  ensures ReadWeight(VNum(0.0)) == WStated(0.0)
  ensures ReadWeight(VNum(800.0)) == WStated(800.0)
  ensures Round2(((800.0 - 0.0) / 50000.0) * 100.0) == 1.6
  ensures FilterChain([SStr("ID-X")]) == ["ID-X"]
  ensures ReadCount(VNum(2.0)) == CStated(2)
  ensures ReadCount(VNum(1.0)) == CStated(1)
  ensures ExpectedExceptions(
    "add",
    WStated(0.0), WStated(800.0), WStated(50000.0),
    false, 1,
    CStated(2), CStated(1),
    SomeStr("epoch-4822"), SomeStr("2026-07-30"), SomeStr("VAL-19")
  ) == []
{
  reveal JsTrim, ReadWeight, ReadCount, FilterChain, IsRealCalendarDate, ExpectedExceptions, ExType, ExPrior, ExPosterior, ExTotal, ExEvent, ExNonString, ExNoIdentity, ExQuorum, ExEpoch, ExAsOf, ExValidator;
  assert ((800.0 - 0.0) / 50000.0) * 100.0 == 1.6;
  assert (1.6 * 100.0 + 0.5).Floor == 160;
  assert (2.0).Floor == 2;
  assert (1.0).Floor == 1;
  var items := [SStr("ID-X")];
  assert items[..0] == [];
  assert items[..1] == items;
}

lemma WitnessValidationAndTrimming()
  ensures !IsRealCalendarDate("2026-02-31")
  ensures IsRealCalendarDate("2024-02-29")
  ensures ReadWeight(VNum(9007199254740992.0)) == WUnsafe
  ensures ReadWeight(VNum(-9.0)) == WNegative(-9.0)
  ensures WeightVal(WNegative(-9.0)) == SomeReal(-9.0)
  ensures OptStrFromInput(SStr([0x00A0 as char])) == NoStr
{
  reveal JsTrim, ReadWeight, IsRealCalendarDate;
  var sp := [0x00A0 as char];
  assert IsJsSpace(sp[0]);
  assert sp[1..] == "";
  assert TrimLeft(sp) == "";
}
