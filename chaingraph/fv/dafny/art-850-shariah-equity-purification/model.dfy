// Shariah equity screening and dividend purification model over exact integers.
// Models per-authority screening ratios, exact cross-multiplied basis-point
// thresholds, compliant-debt country carve-out, market-cap rolling averages,
// denominator fallback, dividend purification with floored minor units and
// exact remainders, and input-domain validation with domain error reporting.

datatype StrElem =
  | SEStr(s: seq<char>, jsonRepr: seq<char>)
  | SEWrongType(strRepr: seq<char>)

datatype StrArrayInput =
  | SAMissing
  | SANull
  | SAWrongType(typeTag: seq<char>)
  | SAArr(elems: seq<StrElem>)

datatype StrInput =
  | SMissing
  | SNull
  | SWrongType(typeTag: seq<char>, jsonRepr: seq<char>)
  | SStr(s: seq<char>, jsonRepr: seq<char>)

datatype BoolInput =
  | BMissing
  | BNull
  | BWrongType(typeTag: seq<char>)
  | BBool(b: bool)

datatype NumInput =
  | NMissing
  | NNull
  | NWrongType(typeTag: seq<char>)
  | NNaN
  | NPosInf
  | NNegInf
  | NNonInt
  | NInt(v: int)

datatype NumArrayInput =
  | NAMissing
  | NANull
  | NAWrongType(typeTag: seq<char>)
  | NAArr(elems: seq<NumInput>)

datatype OptInt =
  | NoInt
  | SomeInt(v: int)

datatype OptStr =
  | NoStr
  | SomeStr(s: seq<char>)

datatype OptBool =
  | NoBool
  | SomeBool(b: bool)

datatype RatioRow = RatioRow(
  ratio: seq<char>,
  numerator_minor: OptInt,
  denominator_minor: OptInt,
  denominator_used: OptStr,
  threshold_bp: OptInt,
  comparison: OptStr,
  compliant: OptBool,
  numerator_rounding: OptStr,
  denominator_rounding: OptStr
)

datatype Purification = Purification(
  rule: seq<char>,
  dividend_minor: int,
  factor_numerator_minor: int,
  factor_denominator_minor: int,
  purified_portion_minor: int,
  purification_remainder_minor: int,
  rounding: seq<char>
)

datatype OptPurif =
  | NoPurif
  | SomePurif(p: Purification)

datatype Verdict = Verdict(
  methodology_as_of: seq<char>,
  profile: seq<char>,
  is_current_constituent: OptBool,
  ratios: seq<RatioRow>,
  compliant: bool,
  purification: OptPurif
)

datatype OptVerdict =
  | NoVerdict
  | SomeVerdict(v: Verdict)

datatype Out = Out(
  valid_input: bool,
  not_a_shariah_ruling: bool,
  methodologies: seq<seq<char>>,
  domain_errors: seq<seq<char>>,
  verdict_msci_islamic: OptVerdict,
  verdict_msci_islamic_m: OptVerdict,
  verdict_ftse_idealratings: OptVerdict,
  verdict_nifty_tasis: OptVerdict,
  warnings: seq<seq<char>>
)

const MAX_SAFE_INT: int := 9007199254740991
const MAX_AMOUNT_MINOR: int := 1000000000000000
const MAX_SERIES_ELEMENT_MINOR: int := 10000000000000
const MAX_SERIES_LEN: int := 600
const MAX_MSCI_WINDOW_MONTHS: int := 36
const NIFTY_IMPUTED_RETURN_BP: int := 750

const AUTH_MSCI: seq<char> := "msci_islamic"
const AUTH_MSCI_M: seq<char> := "msci_islamic_m"
const AUTH_FTSE: seq<char> := "ftse_idealratings"
const AUTH_NIFTY: seq<char> := "nifty_tasis"

const PERIOD_MONTH_END: seq<char> := "month_end"
const PERIOD_DAY: seq<char> := "day"

const AS_OF_MSCI: seq<char> := "2024-10"
const AS_OF_FTSE: seq<char> := "2026-03"
const AS_OF_NIFTY: seq<char> := "2022-02"

const PROF_RETENTION: seq<char> := "retention"
const PROF_ENTRY: seq<char> := "entry"
const PROF_STANDARD: seq<char> := "standard"
const CMP_LTE: seq<char> := "lte"
const ROUND_FLOOR: seq<char> := "floor_minor_unit"

const DENOM_ASSETS: seq<char> := "total_assets"
const DENOM_MSCI_36M: seq<char> := "avg_market_cap_36m_month_end"
const DENOM_ADMC_24M: seq<char> := "admc_24m"
const DENOM_REVENUE: seq<char> := "total_revenue"
const DENOM_INCOME: seq<char> := "total_income"

const RATIO_TOTAL_DEBT: seq<char> := "total_debt"
const RATIO_CASH_IB: seq<char> := "cash_and_interest_bearing_securities"
const RATIO_RECV_CASH: seq<char> := "receivables_and_cash"
const RATIO_BUS_ACT: seq<char> := "business_activity"
const RATIO_NON_PERM_INC: seq<char> := "non_permissible_income"
const RATIO_INT_DEBT: seq<char> := "interest_based_debt"
const RATIO_INT_IMPUTED: seq<char> := "interest_income_plus_imputed"
const RATIO_RECV_CASH_BANK: seq<char> := "receivables_and_cash_bank"
const RULE_DIV_ADJ: seq<char> := "dividend_adjustment_factor"
const RULE_INC_PURIF: seq<char> := "income_purification_ratio"

const W_UNPINNED: seq<char> := "AUTHORITY_NOT_PINNED"
const W_OUT_OF_DOMAIN: seq<char> := "EQUITY_SCREEN_INPUT_OUT_OF_DECLARED_DOMAIN"
const W_MSCI_CARVEOUT: seq<char> := "MSCI_CARVEOUT_APPLIED"
const W_FTSE_MONTHLY: seq<char> := "FTSE_ADMC_FROM_MONTHLY_AVERAGES"
const W_FTSE_SWITCH: seq<char> := "FTSE_DENOMINATOR_SWITCHED_TO_TOTAL_ASSETS"
const W_MSCI_ENTRY: seq<char> := "MSCI_ENTRY_THRESHOLDS_APPLIED"
const W_FTSE_NO_PURIF: seq<char> := "PURIFICATION_NOT_PINNED_FTSE"
const W_MSCI_PURIF_INC: seq<char> := "PURIFICATION_INPUT_INCONSISTENT_MSCI"
const W_NIFTY_PURIF_INC: seq<char> := "PURIFICATION_INPUT_INCONSISTENT_NIFTY"

function MinInt(a: int, b: int): int
{
  if a <= b then a else b
}

function {:opaque} FloorDiv(a: int, b: int): int
  requires b > 0
{
  a / b
}

function {:opaque} DigitChar(d: int): char
  requires 0 <= d < 10
{
  (('0' as int) + d) as char
}

function {:opaque} IntToStr(n: int): seq<char>
  requires n >= 0
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else IntToStr(n / 10) + [DigitChar(n % 10)]
}

function IsAbsentNum(x: NumInput): bool
{
  x.NMissing? || x.NNull?
}

function IsAbsentStr(x: StrInput): bool
{
  x.SMissing? || x.SNull?
}

function IsAbsentBool(x: BoolInput): bool
{
  x.BMissing? || x.BNull?
}

function IsAbsentNumArr(x: NumArrayInput): bool
{
  x.NAMissing? || x.NANull?
}

function {:opaque} NumVal(x: NumInput): int
{
  if x.NInt? then x.v else 0
}

function {:opaque} BoolVal(x: BoolInput): bool
{
  if x.BBool? then x.b else false
}

function {:opaque} IsAmount(x: NumInput): bool
  ensures IsAmount(x) ==> x.NInt? && 0 <= NumVal(x) <= MAX_AMOUNT_MINOR
{
  x.NInt? && 0 <= NumVal(x) <= MAX_AMOUNT_MINOR
}

function {:opaque} IsPosAmount(x: NumInput): bool
  ensures IsPosAmount(x) ==> IsAmount(x) && x.NInt? && 1 <= NumVal(x) <= MAX_AMOUNT_MINOR
{
  IsAmount(x) && NumVal(x) > 0
}

function IsSeriesElement(x: NumInput): bool
{
  x.NInt? && 1 <= x.v <= MAX_SERIES_ELEMENT_MINOR
}

function {:opaque} AllSeriesValid(elems: seq<NumInput>): bool
{
  forall i | 0 <= i < |elems| :: IsSeriesElement(elems[i])
}

function {:opaque} IsAuthority(s: seq<char>): bool
{
  s == AUTH_MSCI || s == AUTH_MSCI_M || s == AUTH_FTSE || s == AUTH_NIFTY
}

function {:opaque} ValidMethodologies(m: StrArrayInput): bool
  ensures ValidMethodologies(m) ==> m.SAArr? && 1 <= |m.elems| <= 4
{
  m.SAArr? &&
  1 <= |m.elems| <= 4 &&
  (forall i | 0 <= i < |m.elems| :: m.elems[i].SEStr? && IsAuthority(m.elems[i].s)) &&
  (forall i, j | 0 <= i < j < |m.elems| :: m.elems[i].s != m.elems[j].s)
}

function {:opaque} HasUnpinnedAuthority(m: StrArrayInput): bool
{
  m.SAArr? &&
  1 <= |m.elems| <= 4 &&
  (exists i | 0 <= i < |m.elems| :: !(m.elems[i].SEStr? && IsAuthority(m.elems[i].s)))
}

function {:opaque} ExtractMethodologies(elems: seq<StrElem>): seq<seq<char>>
  ensures |ExtractMethodologies(elems)| == |elems|
  decreases |elems|
{
  if |elems| == 0 then []
  else [if elems[0].SEStr? then elems[0].s else ""] + ExtractMethodologies(elems[1..])
}

function IsUpperAscii(c: char): bool
{
  'A' <= c <= 'Z'
}

function {:opaque} ValidCountryCodeStr(s: seq<char>): bool
{
  |s| == 2 && IsUpperAscii(s[0]) && IsUpperAscii(s[1])
}

function {:opaque} IsCarveoutCountry(s: seq<char>): bool
{
  s == "BH" || s == "KW" || s == "OM" || s == "QA" || s == "AE" ||
  s == "BD" || s == "EG" || s == "ID" || s == "MY" || s == "PK" || s == "TR"
}

function {:opaque} ExtractSeriesInts(elems: seq<NumInput>): seq<int>
  ensures |ExtractSeriesInts(elems)| == |elems|
  decreases |elems|
{
  if |elems| == 0 then []
  else [NumVal(elems[0])] + ExtractSeriesInts(elems[1..])
}

function SeriesInts(x: NumArrayInput): seq<int>
{
  if x.NAArr? then ExtractSeriesInts(x.elems) else []
}

function {:opaque} SumInts(s: seq<int>): int
  decreases |s|
{
  if |s| == 0 then 0 else s[0] + SumInts(s[1..])
}

function {:opaque} PushUnique(ws: seq<seq<char>>, w: seq<char>): seq<seq<char>>
{
  if w in ws then ws else ws + [w]
}

function LoopWarnings(
  selected: seq<seq<char>>,
  isCurrentConstituent: bool,
  dividendPresent: bool,
  msciPurifInconsistent: bool,
  niftyPurifInconsistent: bool,
  acc: seq<seq<char>>
): seq<seq<char>>
  decreases |selected|
{
  if |selected| == 0 then acc
  else
    var a := selected[0];
    var acc1 :=
      if a == AUTH_MSCI || a == AUTH_MSCI_M then
        var t1 := if !isCurrentConstituent then PushUnique(acc, W_MSCI_ENTRY) else acc;
        if dividendPresent && msciPurifInconsistent then PushUnique(t1, W_MSCI_PURIF_INC) else t1
      else if a == AUTH_FTSE then
        if dividendPresent then PushUnique(acc, W_FTSE_NO_PURIF) else acc
      else if a == AUTH_NIFTY then
        if dividendPresent && niftyPurifInconsistent then PushUnique(acc, W_NIFTY_PURIF_INC) else acc
      else acc;
    LoopWarnings(selected[1..], isCurrentConstituent, dividendPresent, msciPurifInconsistent, niftyPurifInconsistent, acc1)
}

function {:opaque} BadNumDesc(x: NumInput): seq<char>
{
  match x {
    case NNull => "null"
    case NWrongType(t) => t
    case NInt(v) => if -MAX_SAFE_INT <= v <= MAX_SAFE_INT then "integer out of bounds" else "non-finite or unsafe integer"
    case _ => "non-finite or unsafe integer"
  }
}

function {:opaque} MoneyFieldError(fname: seq<char>, x: NumInput, req: bool, mustPos: bool): seq<seq<char>>
{
  if IsAbsentNum(x) then
    if req then [fname + " is required for the requested authority profile(s) but absent"] else []
  else if !IsAmount(x) then
    [fname + " must be an integer in [0, 1000000000000000] minor units, got " + BadNumDesc(x)]
  else if mustPos && NumVal(x) <= 0 then
    [fname + " must be a positive integer (it is a ratio denominator), got 0"]
  else
    []
}

function {:opaque} FilterValidUniqueMethodologies(elems: seq<StrElem>, seen: seq<seq<char>>): seq<seq<char>>
  decreases |elems|
{
  if |elems| == 0 then []
  else
    var e := elems[0];
    if e.SEStr? && IsAuthority(e.s) && !(e.s in seen) then
      [e.s] + FilterValidUniqueMethodologies(elems[1..], seen + [e.s])
    else
      FilterValidUniqueMethodologies(elems[1..], seen)
}

function {:opaque} MethElemErrors(elems: seq<StrElem>, seen: seq<seq<char>>): seq<seq<char>>
  decreases |elems|
{
  if |elems| == 0 then []
  else
    var e := elems[0];
    if e.SEStr? && IsAuthority(e.s) then
      if e.s in seen then
        ["methodologies entry " + e.jsonRepr + " appears more than once"] + MethElemErrors(elems[1..], seen)
      else
        MethElemErrors(elems[1..], seen + [e.s])
    else
      var repr := if e.SEStr? then e.jsonRepr else e.strRepr;
      ["methodologies entry " + repr + " is not a pinned authority for this node; supported authorities: msci_islamic, msci_islamic_m, ftse_idealratings, nifty_tasis"] + MethElemErrors(elems[1..], seen)
}

function {:opaque} FirstBadSeriesError(elems: seq<NumInput>, idx: int): seq<seq<char>>
  requires 0 <= idx <= |elems|
  decreases |elems| - idx
{
  if idx == |elems| then []
  else if !IsSeriesElement(elems[idx]) then
    ["market_cap_series_minor[" + IntToStr(idx) + "] must be an integer in [1, 10000000000000] minor units, got " + BadNumDesc(elems[idx])]
  else
    FirstBadSeriesError(elems, idx + 1)
}

function {:opaque} PerAuthSeriesErrors(
  sel: seq<seq<char>>,
  seriesIn: NumArrayInput,
  periodIn: StrInput
): seq<seq<char>>
  decreases |sel|
{
  if |sel| == 0 then []
  else
    var a := sel[0];
    var e1 := if (a == AUTH_MSCI_M || a == AUTH_FTSE) && IsAbsentNumArr(seriesIn)
              then ["market_cap_series_minor is required for authority profile " + a + " but absent"] else [];
    var e2 := if (a == AUTH_MSCI_M || a == AUTH_FTSE) && IsAbsentStr(periodIn)
              then ["market_cap_series_period is required for authority profile " + a + " but absent"] else [];
    var e3 := if a == AUTH_MSCI_M && !IsAbsentStr(periodIn) && !(periodIn.SStr? && periodIn.s == PERIOD_MONTH_END)
              then ["authority profile msci_islamic_m requires market_cap_series_period exactly \"month_end\", got " + (if periodIn.SStr? then periodIn.jsonRepr else if periodIn.SWrongType? then periodIn.jsonRepr else "")]
              else [];
    e1 + e2 + e3 + PerAuthSeriesErrors(sel[1..], seriesIn, periodIn)
}

function {:opaque} ExpectedDomainErrors(
  methodologies_in: StrArrayInput,
  is_current_constituent_in: BoolInput,
  country_code_in: StrInput,
  total_assets_minor_in: NumInput,
  total_debt_minor_in: NumInput,
  shariah_compliant_debt_minor_in: NumInput,
  cash_and_interest_bearing_securities_minor_in: NumInput,
  receivables_minor_in: NumInput,
  total_revenue_minor_in: NumInput,
  non_permissible_revenue_minor_in: NumInput,
  interest_income_minor_in: NumInput,
  interest_based_investments_minor_in: NumInput,
  total_income_minor_in: NumInput,
  dividend_minor_in: NumInput,
  market_cap_series_minor_in: NumArrayInput,
  market_cap_series_period_in: StrInput
): seq<seq<char>>
{
  var methBadShape := !methodologies_in.SAArr? || |methodologies_in.elems| < 1 || |methodologies_in.elems| > 4;
  var methErrs := if methBadShape then
      var got := match methodologies_in {
        case SAMissing => "absent"
        case SANull => "absent"
        case SAWrongType(t) => t
        case SAArr(es) => "array of length " + IntToStr(|es|)
      };
      ["methodologies must be a non-empty array of at most 4 authority keys, got " + got]
    else
      MethElemErrors(methodologies_in.elems, []);
  var sel := if methBadShape then [] else FilterValidUniqueMethodologies(methodologies_in.elems, []);
  var wantsMsci := (AUTH_MSCI in sel) || (AUTH_MSCI_M in sel);
  var ccOk := country_code_in.SStr? && ValidCountryCodeStr(country_code_in.s);
  var ccErrs := if !IsAbsentStr(country_code_in) && !ccOk then
      var got := if country_code_in.SStr? then country_code_in.jsonRepr else if country_code_in.SWrongType? then country_code_in.typeTag else "";
      ["country_code must be a two-letter uppercase ISO-3166-1 alpha-2 code, got " + got]
    else [];
  var carveout := wantsMsci && ccOk && IsCarveoutCountry(country_code_in.s);
  var divPresent := !IsAbsentNum(dividend_minor_in);
  var hasAny := |sel| > 0;
  var reqAssets := (AUTH_MSCI in sel) || (AUTH_FTSE in sel) || (AUTH_NIFTY in sel);
  var reqReceivables := (AUTH_MSCI in sel) || (AUTH_MSCI_M in sel) || (AUTH_NIFTY in sel);
  var reqRev := AUTH_FTSE in sel;
  var reqNonPermRev := (AUTH_FTSE in sel) || (divPresent && wantsMsci);
  var reqIntInc := (AUTH_FTSE in sel) || (AUTH_NIFTY in sel) || (divPresent && wantsMsci);
  var reqIntInv := AUTH_NIFTY in sel;
  var reqTotInc := (AUTH_FTSE in sel) || (AUTH_NIFTY in sel) || (divPresent && wantsMsci);
  var moneyErrs :=
    MoneyFieldError("total_assets_minor", total_assets_minor_in, reqAssets, true) +
    MoneyFieldError("total_debt_minor", total_debt_minor_in, hasAny, false) +
    MoneyFieldError("shariah_compliant_debt_minor", shariah_compliant_debt_minor_in, carveout, false) +
    MoneyFieldError("cash_and_interest_bearing_securities_minor", cash_and_interest_bearing_securities_minor_in, hasAny, false) +
    MoneyFieldError("receivables_minor", receivables_minor_in, reqReceivables, false) +
    MoneyFieldError("total_revenue_minor", total_revenue_minor_in, reqRev, false) +
    MoneyFieldError("non_permissible_revenue_minor", non_permissible_revenue_minor_in, reqNonPermRev, false) +
    MoneyFieldError("interest_income_minor", interest_income_minor_in, reqIntInc, false) +
    MoneyFieldError("interest_based_investments_minor", interest_based_investments_minor_in, reqIntInv, false) +
    MoneyFieldError("total_income_minor", total_income_minor_in, reqTotInc, true) +
    MoneyFieldError("dividend_minor", dividend_minor_in, divPresent, false) +
    (if IsAmount(total_debt_minor_in) && !IsAbsentNum(shariah_compliant_debt_minor_in) && IsAmount(shariah_compliant_debt_minor_in) && NumVal(shariah_compliant_debt_minor_in) > NumVal(total_debt_minor_in)
     then ["shariah_compliant_debt_minor must not exceed total_debt_minor"] else []);
  var constErrs :=
    if !IsAbsentBool(is_current_constituent_in) then
      if !is_current_constituent_in.BBool? then
        ["is_current_constituent must be a boolean, got " + (if is_current_constituent_in.BWrongType? then is_current_constituent_in.typeTag else "")]
      else []
    else if wantsMsci then
      ["is_current_constituent is required when a long-form or average-cap authority profile is requested but absent"]
    else [];
  var spPresent := !IsAbsentNumArr(market_cap_series_minor_in) || !IsAbsentStr(market_cap_series_period_in);
  var seriesErrs := if spPresent then
      (if !market_cap_series_minor_in.NAArr? || |market_cap_series_minor_in.elems| < 1 || |market_cap_series_minor_in.elems| > MAX_SERIES_LEN then
        var got := match market_cap_series_minor_in {
          case NAMissing => "absent"
          case NANull => "absent"
          case NAWrongType(t) => t
          case NAArr(es) => "array of length " + IntToStr(|es|)
        };
        ["market_cap_series_minor must be an array of 1 to 600 period market caps in minor units, got " + got]
      else
        FirstBadSeriesError(market_cap_series_minor_in.elems, 0)) +
      (if !(market_cap_series_period_in.SStr? && (market_cap_series_period_in.s == PERIOD_MONTH_END || market_cap_series_period_in.s == PERIOD_DAY)) then
        var got := match market_cap_series_period_in {
          case SMissing => "absent"
          case SNull => "absent"
          case SStr(_, j) => j
          case SWrongType(t, _) => t
        };
        ["market_cap_series_period must be exactly one of \"month_end\", \"day\", got " + got]
      else [])
    else [];
  methErrs + ccErrs + moneyErrs + constErrs + seriesErrs + PerAuthSeriesErrors(sel, market_cap_series_minor_in, market_cap_series_period_in)
}

method CollectDomainErrors(
  methodologies_in: StrArrayInput,
  is_current_constituent_in: BoolInput,
  country_code_in: StrInput,
  total_assets_minor_in: NumInput,
  total_debt_minor_in: NumInput,
  shariah_compliant_debt_minor_in: NumInput,
  cash_and_interest_bearing_securities_minor_in: NumInput,
  receivables_minor_in: NumInput,
  total_revenue_minor_in: NumInput,
  non_permissible_revenue_minor_in: NumInput,
  interest_income_minor_in: NumInput,
  interest_based_investments_minor_in: NumInput,
  total_income_minor_in: NumInput,
  dividend_minor_in: NumInput,
  market_cap_series_minor_in: NumArrayInput,
  market_cap_series_period_in: StrInput
) returns (errs: seq<seq<char>>)
  ensures errs == ExpectedDomainErrors(methodologies_in, is_current_constituent_in, country_code_in, total_assets_minor_in, total_debt_minor_in, shariah_compliant_debt_minor_in, cash_and_interest_bearing_securities_minor_in, receivables_minor_in, total_revenue_minor_in, non_permissible_revenue_minor_in, interest_income_minor_in, interest_based_investments_minor_in, total_income_minor_in, dividend_minor_in, market_cap_series_minor_in, market_cap_series_period_in)
{
  reveal ExpectedDomainErrors;
  errs := ExpectedDomainErrors(methodologies_in, is_current_constituent_in, country_code_in, total_assets_minor_in, total_debt_minor_in, shariah_compliant_debt_minor_in, cash_and_interest_bearing_securities_minor_in, receivables_minor_in, total_revenue_minor_in, non_permissible_revenue_minor_in, interest_income_minor_in, interest_based_investments_minor_in, total_income_minor_in, dividend_minor_in, market_cap_series_minor_in, market_cap_series_period_in);
}

method CollectLoopWarnings(
  sel: seq<seq<char>>,
  isConst: bool,
  divPresent: bool,
  msciPurifInconsistent: bool,
  niftyPurifInconsistent: bool,
  preLoopWarnings: seq<seq<char>>
) returns (warnings: seq<seq<char>>)
  ensures warnings == LoopWarnings(sel, isConst, divPresent, msciPurifInconsistent, niftyPurifInconsistent, preLoopWarnings)
{
  warnings := preLoopWarnings;
  var idx := 0;
  while idx < |sel|
    invariant 0 <= idx <= |sel|
    invariant LoopWarnings(sel[idx..], isConst, divPresent, msciPurifInconsistent, niftyPurifInconsistent, warnings) ==
              LoopWarnings(sel, isConst, divPresent, msciPurifInconsistent, niftyPurifInconsistent, preLoopWarnings)
  {
    var a := sel[idx];
    if a == AUTH_MSCI || a == AUTH_MSCI_M {
      if !isConst {
        warnings := PushUnique(warnings, W_MSCI_ENTRY);
      }
      if divPresent && msciPurifInconsistent {
        warnings := PushUnique(warnings, W_MSCI_PURIF_INC);
      }
    } else if a == AUTH_FTSE {
      if divPresent {
        warnings := PushUnique(warnings, W_FTSE_NO_PURIF);
      }
    } else if a == AUTH_NIFTY {
      if divPresent && niftyPurifInconsistent {
        warnings := PushUnique(warnings, W_NIFTY_PURIF_INC);
      }
    }
    assert sel[idx..][1..] == sel[idx + 1..];
    idx := idx + 1;
  }
}

method ComputeMsciVerdict(
  active: bool,
  isConst: bool,
  carveout: bool,
  shariahDebtIn: NumInput,
  debt: int,
  assets: int,
  cash: int,
  recv: int,
  divPresent: bool,
  nonPermRev: int,
  intInc: int,
  totInc: int,
  div: int
) returns (v: OptVerdict)
  requires (active && divPresent) ==> totInc > 0
  ensures v == (if active then var bp := if isConst then 3333 else 3000; var debtNum := if carveout && IsAmount(shariahDebtIn) && NumVal(shariahDebtIn) > 0 then debt - NumVal(shariahDebtIn) else debt; var recvCash := recv + cash; var ok0 := debtNum * 10000 <= bp * assets; var ok1 := cash * 10000 <= bp * assets; var ok2 := recvCash * 10000 <= bp * assets; var baseRatios := [RatioRow(RATIO_TOTAL_DEBT, SomeInt(debtNum), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(bp), SomeStr(CMP_LTE), SomeBool(ok0), NoStr, NoStr), RatioRow(RATIO_CASH_IB, SomeInt(cash), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(bp), SomeStr(CMP_LTE), SomeBool(ok1), NoStr, NoStr), RatioRow(RATIO_RECV_CASH, SomeInt(recvCash), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(bp), SomeStr(CMP_LTE), SomeBool(ok2), NoStr, NoStr)]; var nonPerm := nonPermRev + intInc; var purifInconsistent := divPresent && nonPerm > totInc; var ratios := if purifInconsistent then baseRatios + [RatioRow(RULE_DIV_ADJ, NoInt, NoInt, NoStr, NoInt, NoStr, NoBool, NoStr, NoStr)] else baseRatios; var purif := if !divPresent || purifInconsistent then NoPurif else var purified := FloorDiv(div * nonPerm, totInc); SomePurif(Purification(RULE_DIV_ADJ, div, totInc - nonPerm, totInc, purified, div * nonPerm - purified * totInc, ROUND_FLOOR)); SomeVerdict(Verdict(AS_OF_MSCI, if isConst then PROF_RETENTION else PROF_ENTRY, SomeBool(isConst), ratios, ok0 && ok1 && ok2, purif)) else NoVerdict)
{
  if !active {
    v := NoVerdict;
    return;
  }
  var bp := if isConst then 3333 else 3000;
  var debtNum := if carveout && IsAmount(shariahDebtIn) && NumVal(shariahDebtIn) > 0
                 then debt - NumVal(shariahDebtIn)
                 else debt;
  var recvCash := recv + cash;
  var ok0 := debtNum * 10000 <= bp * assets;
  var ok1 := cash * 10000 <= bp * assets;
  var ok2 := recvCash * 10000 <= bp * assets;
  var baseRatios := [
    RatioRow(RATIO_TOTAL_DEBT, SomeInt(debtNum), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(bp), SomeStr(CMP_LTE), SomeBool(ok0), NoStr, NoStr),
    RatioRow(RATIO_CASH_IB, SomeInt(cash), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(bp), SomeStr(CMP_LTE), SomeBool(ok1), NoStr, NoStr),
    RatioRow(RATIO_RECV_CASH, SomeInt(recvCash), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(bp), SomeStr(CMP_LTE), SomeBool(ok2), NoStr, NoStr)
  ];
  var nonPerm := nonPermRev + intInc;
  var purifInconsistent := divPresent && nonPerm > totInc;
  var ratios := if purifInconsistent
                then baseRatios + [RatioRow(RULE_DIV_ADJ, NoInt, NoInt, NoStr, NoInt, NoStr, NoBool, NoStr, NoStr)]
                else baseRatios;
  var purif := if !divPresent || purifInconsistent then NoPurif
               else
                 var purified := FloorDiv(div * nonPerm, totInc);
                 SomePurif(Purification(RULE_DIV_ADJ, div, totInc - nonPerm, totInc, purified, div * nonPerm - purified * totInc, ROUND_FLOOR));
  v := SomeVerdict(Verdict(AS_OF_MSCI, if isConst then PROF_RETENTION else PROF_ENTRY, SomeBool(isConst), ratios, ok0 && ok1 && ok2, purif));
}

method ComputeMsciMVerdict(
  active: bool,
  isConst: bool,
  carveout: bool,
  shariahDebtIn: NumInput,
  debt: int,
  series: seq<int>,
  cash: int,
  recv: int,
  divPresent: bool,
  nonPermRev: int,
  intInc: int,
  totInc: int,
  div: int
) returns (v: OptVerdict)
  requires active ==> |series| >= 1
  requires (active && divPresent) ==> totInc > 0
  ensures v == (if active then var bpDebtCash := if isConst then 3333 else 3000; var bpRecv := if isConst then 4900 else 4600; var debtNum := if carveout && IsAmount(shariahDebtIn) && NumVal(shariahDebtIn) > 0 then debt - NumVal(shariahDebtIn) else debt; var wLen := MinInt(MAX_MSCI_WINDOW_MONTHS, |series|); var wSum := SumInts(series[|series| - wLen..]); var denom := FloorDiv(wSum, wLen); var recvCash := recv + cash; var ok0 := debtNum * 10000 * wLen <= bpDebtCash * wSum; var ok1 := cash * 10000 * wLen <= bpDebtCash * wSum; var ok2 := recvCash * 10000 * wLen <= bpRecv * wSum; var baseRatios := [RatioRow(RATIO_TOTAL_DEBT, SomeInt(debtNum), SomeInt(denom), SomeStr(DENOM_MSCI_36M), SomeInt(bpDebtCash), SomeStr(CMP_LTE), SomeBool(ok0), NoStr, SomeStr(ROUND_FLOOR)), RatioRow(RATIO_CASH_IB, SomeInt(cash), SomeInt(denom), SomeStr(DENOM_MSCI_36M), SomeInt(bpDebtCash), SomeStr(CMP_LTE), SomeBool(ok1), NoStr, SomeStr(ROUND_FLOOR)), RatioRow(RATIO_RECV_CASH, SomeInt(recvCash), SomeInt(denom), SomeStr(DENOM_MSCI_36M), SomeInt(bpRecv), SomeStr(CMP_LTE), SomeBool(ok2), NoStr, SomeStr(ROUND_FLOOR))]; var nonPerm := nonPermRev + intInc; var purifInconsistent := divPresent && nonPerm > totInc; var ratios := if purifInconsistent then baseRatios + [RatioRow(RULE_DIV_ADJ, NoInt, NoInt, NoStr, NoInt, NoStr, NoBool, NoStr, NoStr)] else baseRatios; var purif := if !divPresent || purifInconsistent then NoPurif else var purified := FloorDiv(div * nonPerm, totInc); SomePurif(Purification(RULE_DIV_ADJ, div, totInc - nonPerm, totInc, purified, div * nonPerm - purified * totInc, ROUND_FLOOR)); SomeVerdict(Verdict(AS_OF_MSCI, if isConst then PROF_RETENTION else PROF_ENTRY, SomeBool(isConst), ratios, ok0 && ok1 && ok2, purif)) else NoVerdict)
{
  if !active {
    v := NoVerdict;
    return;
  }
  var bpDebtCash := if isConst then 3333 else 3000;
  var bpRecv := if isConst then 4900 else 4600;
  var debtNum := if carveout && IsAmount(shariahDebtIn) && NumVal(shariahDebtIn) > 0
                 then debt - NumVal(shariahDebtIn)
                 else debt;
  var wLen := MinInt(MAX_MSCI_WINDOW_MONTHS, |series|);
  var wSum := SumInts(series[|series| - wLen..]);
  var denom := FloorDiv(wSum, wLen);
  var recvCash := recv + cash;
  var ok0 := debtNum * 10000 * wLen <= bpDebtCash * wSum;
  var ok1 := cash * 10000 * wLen <= bpDebtCash * wSum;
  var ok2 := recvCash * 10000 * wLen <= bpRecv * wSum;
  var baseRatios := [
    RatioRow(RATIO_TOTAL_DEBT, SomeInt(debtNum), SomeInt(denom), SomeStr(DENOM_MSCI_36M), SomeInt(bpDebtCash), SomeStr(CMP_LTE), SomeBool(ok0), NoStr, SomeStr(ROUND_FLOOR)),
    RatioRow(RATIO_CASH_IB, SomeInt(cash), SomeInt(denom), SomeStr(DENOM_MSCI_36M), SomeInt(bpDebtCash), SomeStr(CMP_LTE), SomeBool(ok1), NoStr, SomeStr(ROUND_FLOOR)),
    RatioRow(RATIO_RECV_CASH, SomeInt(recvCash), SomeInt(denom), SomeStr(DENOM_MSCI_36M), SomeInt(bpRecv), SomeStr(CMP_LTE), SomeBool(ok2), NoStr, SomeStr(ROUND_FLOOR))
  ];
  var nonPerm := nonPermRev + intInc;
  var purifInconsistent := divPresent && nonPerm > totInc;
  var ratios := if purifInconsistent
                then baseRatios + [RatioRow(RULE_DIV_ADJ, NoInt, NoInt, NoStr, NoInt, NoStr, NoBool, NoStr, NoStr)]
                else baseRatios;
  var purif := if !divPresent || purifInconsistent then NoPurif
               else
                 var purified := FloorDiv(div * nonPerm, totInc);
                 SomePurif(Purification(RULE_DIV_ADJ, div, totInc - nonPerm, totInc, purified, div * nonPerm - purified * totInc, ROUND_FLOOR));
  v := SomeVerdict(Verdict(AS_OF_MSCI, if isConst then PROF_RETENTION else PROF_ENTRY, SomeBool(isConst), ratios, ok0 && ok1 && ok2, purif));
}

method ComputeFtseVerdict(
  active: bool,
  series: seq<int>,
  assets: int,
  nonPermRev: int,
  totRev: int,
  debt: int,
  cash: int,
  intInc: int,
  totInc: int
) returns (v: OptVerdict)
  requires active ==> |series| >= 1
  ensures v == (if active then var sLen := |series|; var sSum := SumInts(series); var switched := sSum < assets * sLen; var denom := if switched then assets else FloorDiv(sSum, sLen); var denomUsed := if switched then DENOM_ASSETS else DENOM_ADMC_24M; var denomRound := if switched then NoStr else SomeStr(ROUND_FLOOR); var nonPermInc := intInc + nonPermRev; var ok0 := nonPermRev * 10000 <= 500 * totRev; var ok1 := if switched then debt * 10000 <= 3300 * assets else debt * 10000 * sLen <= 3300 * sSum; var ok2 := if switched then cash * 10000 <= 3300 * assets else cash * 10000 * sLen <= 3300 * sSum; var ok3 := nonPermInc * 10000 <= 500 * totInc; var ratios := [RatioRow(RATIO_BUS_ACT, SomeInt(nonPermRev), SomeInt(totRev), SomeStr(DENOM_REVENUE), SomeInt(500), SomeStr(CMP_LTE), SomeBool(ok0), NoStr, NoStr), RatioRow(RATIO_TOTAL_DEBT, SomeInt(debt), SomeInt(denom), SomeStr(denomUsed), SomeInt(3300), SomeStr(CMP_LTE), SomeBool(ok1), NoStr, denomRound), RatioRow(RATIO_CASH_IB, SomeInt(cash), SomeInt(denom), SomeStr(denomUsed), SomeInt(3300), SomeStr(CMP_LTE), SomeBool(ok2), NoStr, denomRound), RatioRow(RATIO_NON_PERM_INC, SomeInt(nonPermInc), SomeInt(totInc), SomeStr(DENOM_INCOME), SomeInt(500), SomeStr(CMP_LTE), SomeBool(ok3), NoStr, NoStr)]; SomeVerdict(Verdict(AS_OF_FTSE, PROF_STANDARD, NoBool, ratios, ok0 && ok1 && ok2 && ok3, NoPurif)) else NoVerdict)
{
  if !active {
    v := NoVerdict;
    return;
  }
  var sLen := |series|;
  var sSum := SumInts(series);
  var switched := sSum < assets * sLen;
  var denom := if switched then assets else FloorDiv(sSum, sLen);
  var denomUsed := if switched then DENOM_ASSETS else DENOM_ADMC_24M;
  var denomRound := if switched then NoStr else SomeStr(ROUND_FLOOR);
  var nonPermInc := intInc + nonPermRev;
  var ok0 := nonPermRev * 10000 <= 500 * totRev;
  var ok1 := if switched then debt * 10000 <= 3300 * assets else debt * 10000 * sLen <= 3300 * sSum;
  var ok2 := if switched then cash * 10000 <= 3300 * assets else cash * 10000 * sLen <= 3300 * sSum;
  var ok3 := nonPermInc * 10000 <= 500 * totInc;
  var ratios := [
    RatioRow(RATIO_BUS_ACT, SomeInt(nonPermRev), SomeInt(totRev), SomeStr(DENOM_REVENUE), SomeInt(500), SomeStr(CMP_LTE), SomeBool(ok0), NoStr, NoStr),
    RatioRow(RATIO_TOTAL_DEBT, SomeInt(debt), SomeInt(denom), SomeStr(denomUsed), SomeInt(3300), SomeStr(CMP_LTE), SomeBool(ok1), NoStr, denomRound),
    RatioRow(RATIO_CASH_IB, SomeInt(cash), SomeInt(denom), SomeStr(denomUsed), SomeInt(3300), SomeStr(CMP_LTE), SomeBool(ok2), NoStr, denomRound),
    RatioRow(RATIO_NON_PERM_INC, SomeInt(nonPermInc), SomeInt(totInc), SomeStr(DENOM_INCOME), SomeInt(500), SomeStr(CMP_LTE), SomeBool(ok3), NoStr, NoStr)
  ];
  v := SomeVerdict(Verdict(AS_OF_FTSE, PROF_STANDARD, NoBool, ratios, ok0 && ok1 && ok2 && ok3, NoPurif));
}

method ComputeNiftyVerdict(
  active: bool,
  assets: int,
  debt: int,
  cash: int,
  recv: int,
  intInc: int,
  intInv: int,
  totInc: int,
  divPresent: bool,
  div: int
) returns (v: OptVerdict)
  requires active ==> totInc > 0
  ensures v == (if active then var recvCash := recv + cash; var exactLhs := intInc * 10000 + NIFTY_IMPUTED_RETURN_BP * intInv; var ok0 := debt * 10000 <= 2500 * assets; var ok1 := exactLhs <= 300 * totInc; var ok2 := recvCash * 10000 <= 9000 * assets; var baseRatios := [RatioRow(RATIO_INT_DEBT, SomeInt(debt), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(2500), SomeStr(CMP_LTE), SomeBool(ok0), NoStr, NoStr), RatioRow(RATIO_INT_IMPUTED, SomeInt(FloorDiv(exactLhs, 10000)), SomeInt(totInc), SomeStr(DENOM_INCOME), SomeInt(300), SomeStr(CMP_LTE), SomeBool(ok1), SomeStr(ROUND_FLOOR), NoStr), RatioRow(RATIO_RECV_CASH_BANK, SomeInt(recvCash), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(9000), SomeStr(CMP_LTE), SomeBool(ok2), NoStr, NoStr)]; var purifInconsistent := divPresent && intInc > totInc; var ratios := if purifInconsistent then baseRatios + [RatioRow(RULE_INC_PURIF, NoInt, NoInt, NoStr, NoInt, NoStr, NoBool, NoStr, NoStr)] else baseRatios; var purif := if !divPresent || purifInconsistent then NoPurif else var purified := FloorDiv(div * intInc, totInc); SomePurif(Purification(RULE_INC_PURIF, div, intInc, totInc, purified, div * intInc - purified * totInc, ROUND_FLOOR)); SomeVerdict(Verdict(AS_OF_NIFTY, PROF_STANDARD, NoBool, ratios, ok0 && ok1 && ok2, purif)) else NoVerdict)
{
  if !active {
    v := NoVerdict;
    return;
  }
  var recvCash := recv + cash;
  var exactLhs := intInc * 10000 + NIFTY_IMPUTED_RETURN_BP * intInv;
  var ok0 := debt * 10000 <= 2500 * assets;
  var ok1 := exactLhs <= 300 * totInc;
  var ok2 := recvCash * 10000 <= 9000 * assets;
  var baseRatios := [
    RatioRow(RATIO_INT_DEBT, SomeInt(debt), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(2500), SomeStr(CMP_LTE), SomeBool(ok0), NoStr, NoStr),
    RatioRow(RATIO_INT_IMPUTED, SomeInt(FloorDiv(exactLhs, 10000)), SomeInt(totInc), SomeStr(DENOM_INCOME), SomeInt(300), SomeStr(CMP_LTE), SomeBool(ok1), SomeStr(ROUND_FLOOR), NoStr),
    RatioRow(RATIO_RECV_CASH_BANK, SomeInt(recvCash), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(9000), SomeStr(CMP_LTE), SomeBool(ok2), NoStr, NoStr)
  ];
  var purifInconsistent := divPresent && intInc > totInc;
  var ratios := if purifInconsistent
                then baseRatios + [RatioRow(RULE_INC_PURIF, NoInt, NoInt, NoStr, NoInt, NoStr, NoBool, NoStr, NoStr)]
                else baseRatios;
  var purif := if !divPresent || purifInconsistent then NoPurif
               else
                 var purified := FloorDiv(div * intInc, totInc);
                 SomePurif(Purification(RULE_INC_PURIF, div, intInc, totInc, purified, div * intInc - purified * totInc, ROUND_FLOOR));
  v := SomeVerdict(Verdict(AS_OF_NIFTY, PROF_STANDARD, NoBool, ratios, ok0 && ok1 && ok2, purif));
}

method TwinCompute(
  pp_is_plain_obj: bool,
  pp_type_tag: seq<char>,
  methodologies_in: StrArrayInput,
  is_current_constituent_in: BoolInput,
  country_code_in: StrInput,
  total_assets_minor_in: NumInput,
  total_debt_minor_in: NumInput,
  shariah_compliant_debt_minor_in: NumInput,
  cash_and_interest_bearing_securities_minor_in: NumInput,
  receivables_minor_in: NumInput,
  total_revenue_minor_in: NumInput,
  non_permissible_revenue_minor_in: NumInput,
  interest_income_minor_in: NumInput,
  interest_based_investments_minor_in: NumInput,
  total_income_minor_in: NumInput,
  dividend_minor_in: NumInput,
  market_cap_series_minor_in: NumArrayInput,
  market_cap_series_period_in: StrInput
) returns (o: Out)
  ensures o.not_a_shariah_ruling == true
  ensures o.valid_input == (pp_is_plain_obj && ValidMethodologies(methodologies_in) && (var sel := ExtractMethodologies(methodologies_in.elems); var wantsMsci := (AUTH_MSCI in sel) || (AUTH_MSCI_M in sel); var countryOk := IsAbsentStr(country_code_in) || (country_code_in.SStr? && ValidCountryCodeStr(country_code_in.s)); var carveout := wantsMsci && country_code_in.SStr? && IsCarveoutCountry(country_code_in.s); var divPresent := !IsAbsentNum(dividend_minor_in); var reqAssets := (AUTH_MSCI in sel) || (AUTH_FTSE in sel) || (AUTH_NIFTY in sel); var reqReceivables := (AUTH_MSCI in sel) || (AUTH_MSCI_M in sel) || (AUTH_NIFTY in sel); var reqRev := AUTH_FTSE in sel; var reqNonPermRev := (AUTH_FTSE in sel) || (divPresent && wantsMsci); var reqIntInc := (AUTH_FTSE in sel) || (AUTH_NIFTY in sel) || (divPresent && wantsMsci); var reqIntInv := AUTH_NIFTY in sel; var reqTotInc := (AUTH_FTSE in sel) || (AUTH_NIFTY in sel) || (divPresent && wantsMsci); var needsSeries := (AUTH_MSCI_M in sel) || (AUTH_FTSE in sel); var seriesOrPeriodPresent := !IsAbsentNumArr(market_cap_series_minor_in) || !IsAbsentStr(market_cap_series_period_in); countryOk && (if wantsMsci then is_current_constituent_in.BBool? else (IsAbsentBool(is_current_constituent_in) || is_current_constituent_in.BBool?)) && (if IsAbsentNum(total_assets_minor_in) then !reqAssets else IsPosAmount(total_assets_minor_in)) && IsAmount(total_debt_minor_in) && (if IsAbsentNum(shariah_compliant_debt_minor_in) then !carveout else IsAmount(shariah_compliant_debt_minor_in)) && IsAmount(cash_and_interest_bearing_securities_minor_in) && (if IsAbsentNum(receivables_minor_in) then !reqReceivables else IsAmount(receivables_minor_in)) && (if IsAbsentNum(total_revenue_minor_in) then !reqRev else IsAmount(total_revenue_minor_in)) && (if IsAbsentNum(non_permissible_revenue_minor_in) then !reqNonPermRev else IsAmount(non_permissible_revenue_minor_in)) && (if IsAbsentNum(interest_income_minor_in) then !reqIntInc else IsAmount(interest_income_minor_in)) && (if IsAbsentNum(interest_based_investments_minor_in) then !reqIntInv else IsAmount(interest_based_investments_minor_in)) && (if IsAbsentNum(total_income_minor_in) then !reqTotInc else IsPosAmount(total_income_minor_in)) && (if IsAbsentNum(dividend_minor_in) then true else IsAmount(dividend_minor_in)) && ((IsAmount(total_debt_minor_in) && IsAmount(shariah_compliant_debt_minor_in)) ==> NumVal(shariah_compliant_debt_minor_in) <= NumVal(total_debt_minor_in)) && ((needsSeries || seriesOrPeriodPresent) ==> (market_cap_series_minor_in.NAArr? && 1 <= |market_cap_series_minor_in.elems| <= MAX_SERIES_LEN && AllSeriesValid(market_cap_series_minor_in.elems) && market_cap_series_period_in.SStr? && (market_cap_series_period_in.s == PERIOD_MONTH_END || market_cap_series_period_in.s == PERIOD_DAY))) && ((AUTH_MSCI_M in sel) ==> (market_cap_series_period_in.SStr? && market_cap_series_period_in.s == PERIOD_MONTH_END))))
  ensures o.methodologies == (if o.valid_input then ExtractMethodologies(methodologies_in.elems) else [])
  ensures o.domain_errors == (if o.valid_input then [] else if !pp_is_plain_obj then ["REFUSED_INPUT_WRONG_TYPE: policy_parameters must be a plain object, got " + pp_type_tag] else ExpectedDomainErrors(methodologies_in, is_current_constituent_in, country_code_in, total_assets_minor_in, total_debt_minor_in, shariah_compliant_debt_minor_in, cash_and_interest_bearing_securities_minor_in, receivables_minor_in, total_revenue_minor_in, non_permissible_revenue_minor_in, interest_income_minor_in, interest_based_investments_minor_in, total_income_minor_in, dividend_minor_in, market_cap_series_minor_in, market_cap_series_period_in))
  ensures o.verdict_msci_islamic == (if o.valid_input && (AUTH_MSCI in o.methodologies) then var isConst := BoolVal(is_current_constituent_in); var bp := if isConst then 3333 else 3000; var carveout := country_code_in.SStr? && IsCarveoutCountry(country_code_in.s); var debtNum := if carveout && IsAmount(shariah_compliant_debt_minor_in) && NumVal(shariah_compliant_debt_minor_in) > 0 then NumVal(total_debt_minor_in) - NumVal(shariah_compliant_debt_minor_in) else NumVal(total_debt_minor_in); var assets := NumVal(total_assets_minor_in); var cash := NumVal(cash_and_interest_bearing_securities_minor_in); var recvCash := NumVal(receivables_minor_in) + cash; var ok0 := debtNum * 10000 <= bp * assets; var ok1 := cash * 10000 <= bp * assets; var ok2 := recvCash * 10000 <= bp * assets; var baseRatios := [RatioRow(RATIO_TOTAL_DEBT, SomeInt(debtNum), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(bp), SomeStr(CMP_LTE), SomeBool(ok0), NoStr, NoStr), RatioRow(RATIO_CASH_IB, SomeInt(cash), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(bp), SomeStr(CMP_LTE), SomeBool(ok1), NoStr, NoStr), RatioRow(RATIO_RECV_CASH, SomeInt(recvCash), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(bp), SomeStr(CMP_LTE), SomeBool(ok2), NoStr, NoStr)]; var divPresent := !IsAbsentNum(dividend_minor_in); var nonPerm := NumVal(non_permissible_revenue_minor_in) + NumVal(interest_income_minor_in); var totInc := NumVal(total_income_minor_in); var div := NumVal(dividend_minor_in); var purifInconsistent := divPresent && nonPerm > totInc; var ratios := if purifInconsistent then baseRatios + [RatioRow(RULE_DIV_ADJ, NoInt, NoInt, NoStr, NoInt, NoStr, NoBool, NoStr, NoStr)] else baseRatios; var purif := if !divPresent || purifInconsistent then NoPurif else var purified := FloorDiv(div * nonPerm, totInc); SomePurif(Purification(RULE_DIV_ADJ, div, totInc - nonPerm, totInc, purified, div * nonPerm - purified * totInc, ROUND_FLOOR)); SomeVerdict(Verdict(AS_OF_MSCI, if isConst then PROF_RETENTION else PROF_ENTRY, SomeBool(isConst), ratios, ok0 && ok1 && ok2, purif)) else NoVerdict)
  ensures o.verdict_msci_islamic_m == (if o.valid_input && (AUTH_MSCI_M in o.methodologies) then var isConst := BoolVal(is_current_constituent_in); var bpDebtCash := if isConst then 3333 else 3000; var bpRecv := if isConst then 4900 else 4600; var carveout := country_code_in.SStr? && IsCarveoutCountry(country_code_in.s); var debtNum := if carveout && IsAmount(shariah_compliant_debt_minor_in) && NumVal(shariah_compliant_debt_minor_in) > 0 then NumVal(total_debt_minor_in) - NumVal(shariah_compliant_debt_minor_in) else NumVal(total_debt_minor_in); var series := SeriesInts(market_cap_series_minor_in); var wLen := MinInt(MAX_MSCI_WINDOW_MONTHS, |series|); var wSum := SumInts(series[|series| - wLen..]); var denom := FloorDiv(wSum, wLen); var cash := NumVal(cash_and_interest_bearing_securities_minor_in); var recvCash := NumVal(receivables_minor_in) + cash; var ok0 := debtNum * 10000 * wLen <= bpDebtCash * wSum; var ok1 := cash * 10000 * wLen <= bpDebtCash * wSum; var ok2 := recvCash * 10000 * wLen <= bpRecv * wSum; var baseRatios := [RatioRow(RATIO_TOTAL_DEBT, SomeInt(debtNum), SomeInt(denom), SomeStr(DENOM_MSCI_36M), SomeInt(bpDebtCash), SomeStr(CMP_LTE), SomeBool(ok0), NoStr, SomeStr(ROUND_FLOOR)), RatioRow(RATIO_CASH_IB, SomeInt(cash), SomeInt(denom), SomeStr(DENOM_MSCI_36M), SomeInt(bpDebtCash), SomeStr(CMP_LTE), SomeBool(ok1), NoStr, SomeStr(ROUND_FLOOR)), RatioRow(RATIO_RECV_CASH, SomeInt(recvCash), SomeInt(denom), SomeStr(DENOM_MSCI_36M), SomeInt(bpRecv), SomeStr(CMP_LTE), SomeBool(ok2), NoStr, SomeStr(ROUND_FLOOR))]; var divPresent := !IsAbsentNum(dividend_minor_in); var nonPerm := NumVal(non_permissible_revenue_minor_in) + NumVal(interest_income_minor_in); var totInc := NumVal(total_income_minor_in); var div := NumVal(dividend_minor_in); var purifInconsistent := divPresent && nonPerm > totInc; var ratios := if purifInconsistent then baseRatios + [RatioRow(RULE_DIV_ADJ, NoInt, NoInt, NoStr, NoInt, NoStr, NoBool, NoStr, NoStr)] else baseRatios; var purif := if !divPresent || purifInconsistent then NoPurif else var purified := FloorDiv(div * nonPerm, totInc); SomePurif(Purification(RULE_DIV_ADJ, div, totInc - nonPerm, totInc, purified, div * nonPerm - purified * totInc, ROUND_FLOOR)); SomeVerdict(Verdict(AS_OF_MSCI, if isConst then PROF_RETENTION else PROF_ENTRY, SomeBool(isConst), ratios, ok0 && ok1 && ok2, purif)) else NoVerdict)
  ensures o.verdict_ftse_idealratings == (if o.valid_input && (AUTH_FTSE in o.methodologies) then var series := SeriesInts(market_cap_series_minor_in); var sLen := |series|; var sSum := SumInts(series); var assets := NumVal(total_assets_minor_in); var switched := sSum < assets * sLen; var denom := if switched then assets else FloorDiv(sSum, sLen); var denomUsed := if switched then DENOM_ASSETS else DENOM_ADMC_24M; var denomRound := if switched then NoStr else SomeStr(ROUND_FLOOR); var nonPermRev := NumVal(non_permissible_revenue_minor_in); var totRev := NumVal(total_revenue_minor_in); var debt := NumVal(total_debt_minor_in); var cash := NumVal(cash_and_interest_bearing_securities_minor_in); var nonPermInc := NumVal(interest_income_minor_in) + nonPermRev; var totInc := NumVal(total_income_minor_in); var ok0 := nonPermRev * 10000 <= 500 * totRev; var ok1 := if switched then debt * 10000 <= 3300 * assets else debt * 10000 * sLen <= 3300 * sSum; var ok2 := if switched then cash * 10000 <= 3300 * assets else cash * 10000 * sLen <= 3300 * sSum; var ok3 := nonPermInc * 10000 <= 500 * totInc; var ratios := [RatioRow(RATIO_BUS_ACT, SomeInt(nonPermRev), SomeInt(totRev), SomeStr(DENOM_REVENUE), SomeInt(500), SomeStr(CMP_LTE), SomeBool(ok0), NoStr, NoStr), RatioRow(RATIO_TOTAL_DEBT, SomeInt(debt), SomeInt(denom), SomeStr(denomUsed), SomeInt(3300), SomeStr(CMP_LTE), SomeBool(ok1), NoStr, denomRound), RatioRow(RATIO_CASH_IB, SomeInt(cash), SomeInt(denom), SomeStr(denomUsed), SomeInt(3300), SomeStr(CMP_LTE), SomeBool(ok2), NoStr, denomRound), RatioRow(RATIO_NON_PERM_INC, SomeInt(nonPermInc), SomeInt(totInc), SomeStr(DENOM_INCOME), SomeInt(500), SomeStr(CMP_LTE), SomeBool(ok3), NoStr, NoStr)]; SomeVerdict(Verdict(AS_OF_FTSE, PROF_STANDARD, NoBool, ratios, ok0 && ok1 && ok2 && ok3, NoPurif)) else NoVerdict)
  ensures o.verdict_nifty_tasis == (if o.valid_input && (AUTH_NIFTY in o.methodologies) then var assets := NumVal(total_assets_minor_in); var debt := NumVal(total_debt_minor_in); var cash := NumVal(cash_and_interest_bearing_securities_minor_in); var recvCash := NumVal(receivables_minor_in) + cash; var intInc := NumVal(interest_income_minor_in); var intInv := NumVal(interest_based_investments_minor_in); var totInc := NumVal(total_income_minor_in); var exactLhs := intInc * 10000 + NIFTY_IMPUTED_RETURN_BP * intInv; var ok0 := debt * 10000 <= 2500 * assets; var ok1 := exactLhs <= 300 * totInc; var ok2 := recvCash * 10000 <= 9000 * assets; var baseRatios := [RatioRow(RATIO_INT_DEBT, SomeInt(debt), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(2500), SomeStr(CMP_LTE), SomeBool(ok0), NoStr, NoStr), RatioRow(RATIO_INT_IMPUTED, SomeInt(FloorDiv(exactLhs, 10000)), SomeInt(totInc), SomeStr(DENOM_INCOME), SomeInt(300), SomeStr(CMP_LTE), SomeBool(ok1), SomeStr(ROUND_FLOOR), NoStr), RatioRow(RATIO_RECV_CASH_BANK, SomeInt(recvCash), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(9000), SomeStr(CMP_LTE), SomeBool(ok2), NoStr, NoStr)]; var divPresent := !IsAbsentNum(dividend_minor_in); var div := NumVal(dividend_minor_in); var purifInconsistent := divPresent && intInc > totInc; var ratios := if purifInconsistent then baseRatios + [RatioRow(RULE_INC_PURIF, NoInt, NoInt, NoStr, NoInt, NoStr, NoBool, NoStr, NoStr)] else baseRatios; var purif := if !divPresent || purifInconsistent then NoPurif else var purified := FloorDiv(div * intInc, totInc); SomePurif(Purification(RULE_INC_PURIF, div, intInc, totInc, purified, div * intInc - purified * totInc, ROUND_FLOOR)); SomeVerdict(Verdict(AS_OF_NIFTY, PROF_STANDARD, NoBool, ratios, ok0 && ok1 && ok2, purif)) else NoVerdict)
  ensures o.warnings == (if !o.valid_input then (if pp_is_plain_obj && HasUnpinnedAuthority(methodologies_in) then [W_UNPINNED, W_OUT_OF_DOMAIN] else [W_OUT_OF_DOMAIN]) else var sel := o.methodologies; var wantsMsci := (AUTH_MSCI in sel) || (AUTH_MSCI_M in sel); var carveout := wantsMsci && country_code_in.SStr? && IsCarveoutCountry(country_code_in.s); var w1 := if carveout && IsAmount(shariah_compliant_debt_minor_in) && NumVal(shariah_compliant_debt_minor_in) > 0 then [W_MSCI_CARVEOUT] else []; var w2 := if (AUTH_FTSE in sel) && market_cap_series_period_in.SStr? && market_cap_series_period_in.s == PERIOD_MONTH_END then PushUnique(w1, W_FTSE_MONTHLY) else w1; var series := SeriesInts(market_cap_series_minor_in); var w3 := if (AUTH_FTSE in sel) && SumInts(series) < NumVal(total_assets_minor_in) * |series| then w2 + [W_FTSE_SWITCH] else w2; var divPresent := !IsAbsentNum(dividend_minor_in); var msciPurifInconsistent := NumVal(non_permissible_revenue_minor_in) + NumVal(interest_income_minor_in) > NumVal(total_income_minor_in); var niftyPurifInconsistent := NumVal(interest_income_minor_in) > NumVal(total_income_minor_in); LoopWarnings(sel, BoolVal(is_current_constituent_in), divPresent, msciPurifInconsistent, niftyPurifInconsistent, w3))
{
  var methValid := pp_is_plain_obj && ValidMethodologies(methodologies_in);
  var sel := if methValid then ExtractMethodologies(methodologies_in.elems) else [];
  var wantsMsci := (AUTH_MSCI in sel) || (AUTH_MSCI_M in sel);
  var countryOk := IsAbsentStr(country_code_in) || (country_code_in.SStr? && ValidCountryCodeStr(country_code_in.s));
  var carveout := wantsMsci && country_code_in.SStr? && IsCarveoutCountry(country_code_in.s);
  var divPresent := !IsAbsentNum(dividend_minor_in);
  var reqAssets := (AUTH_MSCI in sel) || (AUTH_FTSE in sel) || (AUTH_NIFTY in sel);
  var reqReceivables := (AUTH_MSCI in sel) || (AUTH_MSCI_M in sel) || (AUTH_NIFTY in sel);
  var reqRev := AUTH_FTSE in sel;
  var reqNonPermRev := (AUTH_FTSE in sel) || (divPresent && wantsMsci);
  var reqIntInc := (AUTH_FTSE in sel) || (AUTH_NIFTY in sel) || (divPresent && wantsMsci);
  var reqIntInv := AUTH_NIFTY in sel;
  var reqTotInc := (AUTH_FTSE in sel) || (AUTH_NIFTY in sel) || (divPresent && wantsMsci);
  var needsSeries := (AUTH_MSCI_M in sel) || (AUTH_FTSE in sel);
  var seriesOrPeriodPresent := !IsAbsentNumArr(market_cap_series_minor_in) || !IsAbsentStr(market_cap_series_period_in);

  var valid :=
    methValid &&
    countryOk &&
    (if wantsMsci then is_current_constituent_in.BBool? else (IsAbsentBool(is_current_constituent_in) || is_current_constituent_in.BBool?)) &&
    (if IsAbsentNum(total_assets_minor_in) then !reqAssets else IsPosAmount(total_assets_minor_in)) &&
    IsAmount(total_debt_minor_in) &&
    (if IsAbsentNum(shariah_compliant_debt_minor_in) then !carveout else IsAmount(shariah_compliant_debt_minor_in)) &&
    IsAmount(cash_and_interest_bearing_securities_minor_in) &&
    (if IsAbsentNum(receivables_minor_in) then !reqReceivables else IsAmount(receivables_minor_in)) &&
    (if IsAbsentNum(total_revenue_minor_in) then !reqRev else IsAmount(total_revenue_minor_in)) &&
    (if IsAbsentNum(non_permissible_revenue_minor_in) then !reqNonPermRev else IsAmount(non_permissible_revenue_minor_in)) &&
    (if IsAbsentNum(interest_income_minor_in) then !reqIntInc else IsAmount(interest_income_minor_in)) &&
    (if IsAbsentNum(interest_based_investments_minor_in) then !reqIntInv else IsAmount(interest_based_investments_minor_in)) &&
    (if IsAbsentNum(total_income_minor_in) then !reqTotInc else IsPosAmount(total_income_minor_in)) &&
    (if IsAbsentNum(dividend_minor_in) then true else IsAmount(dividend_minor_in)) &&
    ((IsAmount(total_debt_minor_in) && IsAmount(shariah_compliant_debt_minor_in)) ==> NumVal(shariah_compliant_debt_minor_in) <= NumVal(total_debt_minor_in)) &&
    ((needsSeries || seriesOrPeriodPresent) ==> (
      market_cap_series_minor_in.NAArr? &&
      1 <= |market_cap_series_minor_in.elems| <= MAX_SERIES_LEN &&
      AllSeriesValid(market_cap_series_minor_in.elems) &&
      market_cap_series_period_in.SStr? &&
      (market_cap_series_period_in.s == PERIOD_MONTH_END || market_cap_series_period_in.s == PERIOD_DAY)
    )) &&
    ((AUTH_MSCI_M in sel) ==> (market_cap_series_period_in.SStr? && market_cap_series_period_in.s == PERIOD_MONTH_END));

  if !valid {
    var rw := if pp_is_plain_obj && HasUnpinnedAuthority(methodologies_in)
              then [W_UNPINNED, W_OUT_OF_DOMAIN]
              else [W_OUT_OF_DOMAIN];
    var errs: seq<seq<char>>;
    if !pp_is_plain_obj {
      errs := ["REFUSED_INPUT_WRONG_TYPE: policy_parameters must be a plain object, got " + pp_type_tag];
    } else {
      errs := CollectDomainErrors(methodologies_in, is_current_constituent_in, country_code_in, total_assets_minor_in, total_debt_minor_in, shariah_compliant_debt_minor_in, cash_and_interest_bearing_securities_minor_in, receivables_minor_in, total_revenue_minor_in, non_permissible_revenue_minor_in, interest_income_minor_in, interest_based_investments_minor_in, total_income_minor_in, dividend_minor_in, market_cap_series_minor_in, market_cap_series_period_in);
    }
    o := Out(false, true, [], errs, NoVerdict, NoVerdict, NoVerdict, NoVerdict, rw);
  } else {
    assert {:split_here} true;
    var isConst := BoolVal(is_current_constituent_in);
    var assets := NumVal(total_assets_minor_in);
    var debt := NumVal(total_debt_minor_in);
    var cash := NumVal(cash_and_interest_bearing_securities_minor_in);
    var recv := NumVal(receivables_minor_in);
    var totRev := NumVal(total_revenue_minor_in);
    var nonPermRev := NumVal(non_permissible_revenue_minor_in);
    var intInc := NumVal(interest_income_minor_in);
    var intInv := NumVal(interest_based_investments_minor_in);
    var totInc := NumVal(total_income_minor_in);
    var div := NumVal(dividend_minor_in);
    var series := SeriesInts(market_cap_series_minor_in);

    var vMsci := ComputeMsciVerdict(AUTH_MSCI in sel, isConst, country_code_in.SStr? && IsCarveoutCountry(country_code_in.s), shariah_compliant_debt_minor_in, debt, assets, cash, recv, divPresent, nonPermRev, intInc, totInc, div);
    var vMsciM := ComputeMsciMVerdict(AUTH_MSCI_M in sel, isConst, country_code_in.SStr? && IsCarveoutCountry(country_code_in.s), shariah_compliant_debt_minor_in, debt, series, cash, recv, divPresent, nonPermRev, intInc, totInc, div);
    var vFtse := ComputeFtseVerdict(AUTH_FTSE in sel, series, assets, nonPermRev, totRev, debt, cash, intInc, totInc);
    var vNifty := ComputeNiftyVerdict(AUTH_NIFTY in sel, assets, debt, cash, recv, intInc, intInv, totInc, divPresent, div);

    var w1 := if carveout && IsAmount(shariah_compliant_debt_minor_in) && NumVal(shariah_compliant_debt_minor_in) > 0
              then [W_MSCI_CARVEOUT] else [];
    var w2 := if (AUTH_FTSE in sel) && market_cap_series_period_in.SStr? && market_cap_series_period_in.s == PERIOD_MONTH_END
              then PushUnique(w1, W_FTSE_MONTHLY) else w1;
    var w3 := if (AUTH_FTSE in sel) && SumInts(series) < assets * |series|
              then w2 + [W_FTSE_SWITCH] else w2;
    var warnings := CollectLoopWarnings(sel, isConst, divPresent, nonPermRev + intInc > totInc, intInc > totInc, w3);

    o := Out(true, true, sel, [], vMsci, vMsciM, vFtse, vNifty, warnings);
  }
}

method TwinComputeFull(
  pp_is_plain_obj: bool,
  pp_type_tag: seq<char>,
  methodologies_in: StrArrayInput,
  is_current_constituent_in: BoolInput,
  country_code_in: StrInput,
  total_assets_minor_in: NumInput,
  total_debt_minor_in: NumInput,
  shariah_compliant_debt_minor_in: NumInput,
  cash_and_interest_bearing_securities_minor_in: NumInput,
  receivables_minor_in: NumInput,
  total_revenue_minor_in: NumInput,
  non_permissible_revenue_minor_in: NumInput,
  interest_income_minor_in: NumInput,
  interest_based_investments_minor_in: NumInput,
  total_income_minor_in: NumInput,
  dividend_minor_in: NumInput,
  market_cap_series_minor_in: NumArrayInput,
  market_cap_series_period_in: StrInput
) returns (o: Out)
{
  o := TwinCompute(
    pp_is_plain_obj,
    pp_type_tag,
    methodologies_in,
    is_current_constituent_in,
    country_code_in,
    total_assets_minor_in,
    total_debt_minor_in,
    shariah_compliant_debt_minor_in,
    cash_and_interest_bearing_securities_minor_in,
    receivables_minor_in,
    total_revenue_minor_in,
    non_permissible_revenue_minor_in,
    interest_income_minor_in,
    interest_based_investments_minor_in,
    total_income_minor_in,
    dividend_minor_in,
    market_cap_series_minor_in,
    market_cap_series_period_in
  );
}

method AssertSpec(
  pp_is_plain_obj: bool,
  pp_type_tag: seq<char>,
  methodologies_in: StrArrayInput,
  is_current_constituent_in: BoolInput,
  country_code_in: StrInput,
  total_assets_minor_in: NumInput,
  total_debt_minor_in: NumInput,
  shariah_compliant_debt_minor_in: NumInput,
  cash_and_interest_bearing_securities_minor_in: NumInput,
  receivables_minor_in: NumInput,
  total_revenue_minor_in: NumInput,
  non_permissible_revenue_minor_in: NumInput,
  interest_income_minor_in: NumInput,
  interest_based_investments_minor_in: NumInput,
  total_income_minor_in: NumInput,
  dividend_minor_in: NumInput,
  market_cap_series_minor_in: NumArrayInput,
  market_cap_series_period_in: StrInput
)
{
  var o := TwinCompute(
    pp_is_plain_obj,
    pp_type_tag,
    methodologies_in,
    is_current_constituent_in,
    country_code_in,
    total_assets_minor_in,
    total_debt_minor_in,
    shariah_compliant_debt_minor_in,
    cash_and_interest_bearing_securities_minor_in,
    receivables_minor_in,
    total_revenue_minor_in,
    non_permissible_revenue_minor_in,
    interest_income_minor_in,
    interest_based_investments_minor_in,
    total_income_minor_in,
    dividend_minor_in,
    market_cap_series_minor_in,
    market_cap_series_period_in
  );
  assert o.not_a_shariah_ruling == true;
  assert o.valid_input == (pp_is_plain_obj && ValidMethodologies(methodologies_in) && (var sel := ExtractMethodologies(methodologies_in.elems); var wantsMsci := (AUTH_MSCI in sel) || (AUTH_MSCI_M in sel); var countryOk := IsAbsentStr(country_code_in) || (country_code_in.SStr? && ValidCountryCodeStr(country_code_in.s)); var carveout := wantsMsci && country_code_in.SStr? && IsCarveoutCountry(country_code_in.s); var divPresent := !IsAbsentNum(dividend_minor_in); var reqAssets := (AUTH_MSCI in sel) || (AUTH_FTSE in sel) || (AUTH_NIFTY in sel); var reqReceivables := (AUTH_MSCI in sel) || (AUTH_MSCI_M in sel) || (AUTH_NIFTY in sel); var reqRev := AUTH_FTSE in sel; var reqNonPermRev := (AUTH_FTSE in sel) || (divPresent && wantsMsci); var reqIntInc := (AUTH_FTSE in sel) || (AUTH_NIFTY in sel) || (divPresent && wantsMsci); var reqIntInv := AUTH_NIFTY in sel; var reqTotInc := (AUTH_FTSE in sel) || (AUTH_NIFTY in sel) || (divPresent && wantsMsci); var needsSeries := (AUTH_MSCI_M in sel) || (AUTH_FTSE in sel); var seriesOrPeriodPresent := !IsAbsentNumArr(market_cap_series_minor_in) || !IsAbsentStr(market_cap_series_period_in); countryOk && (if wantsMsci then is_current_constituent_in.BBool? else (IsAbsentBool(is_current_constituent_in) || is_current_constituent_in.BBool?)) && (if IsAbsentNum(total_assets_minor_in) then !reqAssets else IsPosAmount(total_assets_minor_in)) && IsAmount(total_debt_minor_in) && (if IsAbsentNum(shariah_compliant_debt_minor_in) then !carveout else IsAmount(shariah_compliant_debt_minor_in)) && IsAmount(cash_and_interest_bearing_securities_minor_in) && (if IsAbsentNum(receivables_minor_in) then !reqReceivables else IsAmount(receivables_minor_in)) && (if IsAbsentNum(total_revenue_minor_in) then !reqRev else IsAmount(total_revenue_minor_in)) && (if IsAbsentNum(non_permissible_revenue_minor_in) then !reqNonPermRev else IsAmount(non_permissible_revenue_minor_in)) && (if IsAbsentNum(interest_income_minor_in) then !reqIntInc else IsAmount(interest_income_minor_in)) && (if IsAbsentNum(interest_based_investments_minor_in) then !reqIntInv else IsAmount(interest_based_investments_minor_in)) && (if IsAbsentNum(total_income_minor_in) then !reqTotInc else IsPosAmount(total_income_minor_in)) && (if IsAbsentNum(dividend_minor_in) then true else IsAmount(dividend_minor_in)) && ((IsAmount(total_debt_minor_in) && IsAmount(shariah_compliant_debt_minor_in)) ==> NumVal(shariah_compliant_debt_minor_in) <= NumVal(total_debt_minor_in)) && ((needsSeries || seriesOrPeriodPresent) ==> (market_cap_series_minor_in.NAArr? && 1 <= |market_cap_series_minor_in.elems| <= MAX_SERIES_LEN && AllSeriesValid(market_cap_series_minor_in.elems) && market_cap_series_period_in.SStr? && (market_cap_series_period_in.s == PERIOD_MONTH_END || market_cap_series_period_in.s == PERIOD_DAY))) && ((AUTH_MSCI_M in sel) ==> (market_cap_series_period_in.SStr? && market_cap_series_period_in.s == PERIOD_MONTH_END))));
  assert o.methodologies == (if o.valid_input then ExtractMethodologies(methodologies_in.elems) else []);
  assert o.domain_errors == (if o.valid_input then [] else if !pp_is_plain_obj then ["REFUSED_INPUT_WRONG_TYPE: policy_parameters must be a plain object, got " + pp_type_tag] else ExpectedDomainErrors(methodologies_in, is_current_constituent_in, country_code_in, total_assets_minor_in, total_debt_minor_in, shariah_compliant_debt_minor_in, cash_and_interest_bearing_securities_minor_in, receivables_minor_in, total_revenue_minor_in, non_permissible_revenue_minor_in, interest_income_minor_in, interest_based_investments_minor_in, total_income_minor_in, dividend_minor_in, market_cap_series_minor_in, market_cap_series_period_in));
  assert o.verdict_msci_islamic == (if o.valid_input && (AUTH_MSCI in o.methodologies) then var isConst := BoolVal(is_current_constituent_in); var bp := if isConst then 3333 else 3000; var carveout := country_code_in.SStr? && IsCarveoutCountry(country_code_in.s); var debtNum := if carveout && IsAmount(shariah_compliant_debt_minor_in) && NumVal(shariah_compliant_debt_minor_in) > 0 then NumVal(total_debt_minor_in) - NumVal(shariah_compliant_debt_minor_in) else NumVal(total_debt_minor_in); var assets := NumVal(total_assets_minor_in); var cash := NumVal(cash_and_interest_bearing_securities_minor_in); var recvCash := NumVal(receivables_minor_in) + cash; var ok0 := debtNum * 10000 <= bp * assets; var ok1 := cash * 10000 <= bp * assets; var ok2 := recvCash * 10000 <= bp * assets; var baseRatios := [RatioRow(RATIO_TOTAL_DEBT, SomeInt(debtNum), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(bp), SomeStr(CMP_LTE), SomeBool(ok0), NoStr, NoStr), RatioRow(RATIO_CASH_IB, SomeInt(cash), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(bp), SomeStr(CMP_LTE), SomeBool(ok1), NoStr, NoStr), RatioRow(RATIO_RECV_CASH, SomeInt(recvCash), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(bp), SomeStr(CMP_LTE), SomeBool(ok2), NoStr, NoStr)]; var divPresent := !IsAbsentNum(dividend_minor_in); var nonPerm := NumVal(non_permissible_revenue_minor_in) + NumVal(interest_income_minor_in); var totInc := NumVal(total_income_minor_in); var div := NumVal(dividend_minor_in); var purifInconsistent := divPresent && nonPerm > totInc; var ratios := if purifInconsistent then baseRatios + [RatioRow(RULE_DIV_ADJ, NoInt, NoInt, NoStr, NoInt, NoStr, NoBool, NoStr, NoStr)] else baseRatios; var purif := if !divPresent || purifInconsistent then NoPurif else var purified := FloorDiv(div * nonPerm, totInc); SomePurif(Purification(RULE_DIV_ADJ, div, totInc - nonPerm, totInc, purified, div * nonPerm - purified * totInc, ROUND_FLOOR)); SomeVerdict(Verdict(AS_OF_MSCI, if isConst then PROF_RETENTION else PROF_ENTRY, SomeBool(isConst), ratios, ok0 && ok1 && ok2, purif)) else NoVerdict);
  assert o.verdict_msci_islamic_m == (if o.valid_input && (AUTH_MSCI_M in o.methodologies) then var isConst := BoolVal(is_current_constituent_in); var bpDebtCash := if isConst then 3333 else 3000; var bpRecv := if isConst then 4900 else 4600; var carveout := country_code_in.SStr? && IsCarveoutCountry(country_code_in.s); var debtNum := if carveout && IsAmount(shariah_compliant_debt_minor_in) && NumVal(shariah_compliant_debt_minor_in) > 0 then NumVal(total_debt_minor_in) - NumVal(shariah_compliant_debt_minor_in) else NumVal(total_debt_minor_in); var series := SeriesInts(market_cap_series_minor_in); var wLen := MinInt(MAX_MSCI_WINDOW_MONTHS, |series|); var wSum := SumInts(series[|series| - wLen..]); var denom := FloorDiv(wSum, wLen); var cash := NumVal(cash_and_interest_bearing_securities_minor_in); var recvCash := NumVal(receivables_minor_in) + cash; var ok0 := debtNum * 10000 * wLen <= bpDebtCash * wSum; var ok1 := cash * 10000 * wLen <= bpDebtCash * wSum; var ok2 := recvCash * 10000 * wLen <= bpRecv * wSum; var baseRatios := [RatioRow(RATIO_TOTAL_DEBT, SomeInt(debtNum), SomeInt(denom), SomeStr(DENOM_MSCI_36M), SomeInt(bpDebtCash), SomeStr(CMP_LTE), SomeBool(ok0), NoStr, SomeStr(ROUND_FLOOR)), RatioRow(RATIO_CASH_IB, SomeInt(cash), SomeInt(denom), SomeStr(DENOM_MSCI_36M), SomeInt(bpDebtCash), SomeStr(CMP_LTE), SomeBool(ok1), NoStr, SomeStr(ROUND_FLOOR)), RatioRow(RATIO_RECV_CASH, SomeInt(recvCash), SomeInt(denom), SomeStr(DENOM_MSCI_36M), SomeInt(bpRecv), SomeStr(CMP_LTE), SomeBool(ok2), NoStr, SomeStr(ROUND_FLOOR))]; var divPresent := !IsAbsentNum(dividend_minor_in); var nonPerm := NumVal(non_permissible_revenue_minor_in) + NumVal(interest_income_minor_in); var totInc := NumVal(total_income_minor_in); var div := NumVal(dividend_minor_in); var purifInconsistent := divPresent && nonPerm > totInc; var ratios := if purifInconsistent then baseRatios + [RatioRow(RULE_DIV_ADJ, NoInt, NoInt, NoStr, NoInt, NoStr, NoBool, NoStr, NoStr)] else baseRatios; var purif := if !divPresent || purifInconsistent then NoPurif else var purified := FloorDiv(div * nonPerm, totInc); SomePurif(Purification(RULE_DIV_ADJ, div, totInc - nonPerm, totInc, purified, div * nonPerm - purified * totInc, ROUND_FLOOR)); SomeVerdict(Verdict(AS_OF_MSCI, if isConst then PROF_RETENTION else PROF_ENTRY, SomeBool(isConst), ratios, ok0 && ok1 && ok2, purif)) else NoVerdict);
  assert o.verdict_ftse_idealratings == (if o.valid_input && (AUTH_FTSE in o.methodologies) then var series := SeriesInts(market_cap_series_minor_in); var sLen := |series|; var sSum := SumInts(series); var assets := NumVal(total_assets_minor_in); var switched := sSum < assets * sLen; var denom := if switched then assets else FloorDiv(sSum, sLen); var denomUsed := if switched then DENOM_ASSETS else DENOM_ADMC_24M; var denomRound := if switched then NoStr else SomeStr(ROUND_FLOOR); var nonPermRev := NumVal(non_permissible_revenue_minor_in); var totRev := NumVal(total_revenue_minor_in); var debt := NumVal(total_debt_minor_in); var cash := NumVal(cash_and_interest_bearing_securities_minor_in); var nonPermInc := NumVal(interest_income_minor_in) + nonPermRev; var totInc := NumVal(total_income_minor_in); var ok0 := nonPermRev * 10000 <= 500 * totRev; var ok1 := if switched then debt * 10000 <= 3300 * assets else debt * 10000 * sLen <= 3300 * sSum; var ok2 := if switched then cash * 10000 <= 3300 * assets else cash * 10000 * sLen <= 3300 * sSum; var ok3 := nonPermInc * 10000 <= 500 * totInc; var ratios := [RatioRow(RATIO_BUS_ACT, SomeInt(nonPermRev), SomeInt(totRev), SomeStr(DENOM_REVENUE), SomeInt(500), SomeStr(CMP_LTE), SomeBool(ok0), NoStr, NoStr), RatioRow(RATIO_TOTAL_DEBT, SomeInt(debt), SomeInt(denom), SomeStr(denomUsed), SomeInt(3300), SomeStr(CMP_LTE), SomeBool(ok1), NoStr, denomRound), RatioRow(RATIO_CASH_IB, SomeInt(cash), SomeInt(denom), SomeStr(denomUsed), SomeInt(3300), SomeStr(CMP_LTE), SomeBool(ok2), NoStr, denomRound), RatioRow(RATIO_NON_PERM_INC, SomeInt(nonPermInc), SomeInt(totInc), SomeStr(DENOM_INCOME), SomeInt(500), SomeStr(CMP_LTE), SomeBool(ok3), NoStr, NoStr)]; SomeVerdict(Verdict(AS_OF_FTSE, PROF_STANDARD, NoBool, ratios, ok0 && ok1 && ok2 && ok3, NoPurif)) else NoVerdict);
  assert o.verdict_nifty_tasis == (if o.valid_input && (AUTH_NIFTY in o.methodologies) then var assets := NumVal(total_assets_minor_in); var debt := NumVal(total_debt_minor_in); var cash := NumVal(cash_and_interest_bearing_securities_minor_in); var recvCash := NumVal(receivables_minor_in) + cash; var intInc := NumVal(interest_income_minor_in); var intInv := NumVal(interest_based_investments_minor_in); var totInc := NumVal(total_income_minor_in); var exactLhs := intInc * 10000 + NIFTY_IMPUTED_RETURN_BP * intInv; var ok0 := debt * 10000 <= 2500 * assets; var ok1 := exactLhs <= 300 * totInc; var ok2 := recvCash * 10000 <= 9000 * assets; var baseRatios := [RatioRow(RATIO_INT_DEBT, SomeInt(debt), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(2500), SomeStr(CMP_LTE), SomeBool(ok0), NoStr, NoStr), RatioRow(RATIO_INT_IMPUTED, SomeInt(FloorDiv(exactLhs, 10000)), SomeInt(totInc), SomeStr(DENOM_INCOME), SomeInt(300), SomeStr(CMP_LTE), SomeBool(ok1), SomeStr(ROUND_FLOOR), NoStr), RatioRow(RATIO_RECV_CASH_BANK, SomeInt(recvCash), SomeInt(assets), SomeStr(DENOM_ASSETS), SomeInt(9000), SomeStr(CMP_LTE), SomeBool(ok2), NoStr, NoStr)]; var divPresent := !IsAbsentNum(dividend_minor_in); var div := NumVal(dividend_minor_in); var purifInconsistent := divPresent && intInc > totInc; var ratios := if purifInconsistent then baseRatios + [RatioRow(RULE_INC_PURIF, NoInt, NoInt, NoStr, NoInt, NoStr, NoBool, NoStr, NoStr)] else baseRatios; var purif := if !divPresent || purifInconsistent then NoPurif else var purified := FloorDiv(div * intInc, totInc); SomePurif(Purification(RULE_INC_PURIF, div, intInc, totInc, purified, div * intInc - purified * totInc, ROUND_FLOOR)); SomeVerdict(Verdict(AS_OF_NIFTY, PROF_STANDARD, NoBool, ratios, ok0 && ok1 && ok2, purif)) else NoVerdict);
  assert o.warnings == (if !o.valid_input then (if pp_is_plain_obj && HasUnpinnedAuthority(methodologies_in) then [W_UNPINNED, W_OUT_OF_DOMAIN] else [W_OUT_OF_DOMAIN]) else var sel := o.methodologies; var wantsMsci := (AUTH_MSCI in sel) || (AUTH_MSCI_M in sel); var carveout := wantsMsci && country_code_in.SStr? && IsCarveoutCountry(country_code_in.s); var w1 := if carveout && IsAmount(shariah_compliant_debt_minor_in) && NumVal(shariah_compliant_debt_minor_in) > 0 then [W_MSCI_CARVEOUT] else []; var w2 := if (AUTH_FTSE in sel) && market_cap_series_period_in.SStr? && market_cap_series_period_in.s == PERIOD_MONTH_END then PushUnique(w1, W_FTSE_MONTHLY) else w1; var series := SeriesInts(market_cap_series_minor_in); var w3 := if (AUTH_FTSE in sel) && SumInts(series) < NumVal(total_assets_minor_in) * |series| then w2 + [W_FTSE_SWITCH] else w2; var divPresent := !IsAbsentNum(dividend_minor_in); var msciPurifInconsistent := NumVal(non_permissible_revenue_minor_in) + NumVal(interest_income_minor_in) > NumVal(total_income_minor_in); var niftyPurifInconsistent := NumVal(interest_income_minor_in) > NumVal(total_income_minor_in); LoopWarnings(sel, BoolVal(is_current_constituent_in), divPresent, msciPurifInconsistent, niftyPurifInconsistent, w3));
}

lemma WitnessMsciRetentionAndNiftyFail()
  ensures ValidMethodologies(SAArr([SEStr(AUTH_MSCI, "\"msci_islamic\""), SEStr(AUTH_NIFTY, "\"nifty_tasis\"")]))
  ensures 28000000 * 10000 <= 3333 * 100000000
  ensures !(28000000 * 10000 <= 2500 * 100000000)
  ensures FloorDiv(10000000 * 3000000, 100000000) == 300000
  ensures FloorDiv(10000000 * 2000000, 100000000) == 200000
  ensures LoopWarnings([AUTH_MSCI, AUTH_NIFTY], true, true, false, false, []) == []
{
  reveal ValidMethodologies, IsAuthority, PushUnique, FloorDiv;
  assert AUTH_MSCI[0] == 'm' && AUTH_MSCI_M[0] == 'm' && AUTH_FTSE[0] == 'f' && AUTH_NIFTY[0] == 'n';
  assert LoopWarnings([], true, true, false, false, []) == [];
  assert LoopWarnings([AUTH_NIFTY], true, true, false, false, []) == [];
  assert [AUTH_MSCI, AUTH_NIFTY][1..] == [AUTH_NIFTY];
}

lemma WitnessFtseDenominatorSwitch()
  ensures ValidMethodologies(SAArr([SEStr(AUTH_FTSE, "\"ftse_idealratings\"")]))
  ensures SumInts([50000000, 50000000]) == 100000000
  ensures SumInts([50000000, 50000000]) < 200000000 * 2
  ensures 20000000 * 10000 <= 3300 * 200000000
  ensures !(9000000 * 10000 <= 500 * 100000000)
  ensures LoopWarnings([AUTH_FTSE], false, true, false, false, [W_FTSE_SWITCH]) == [W_FTSE_SWITCH, W_FTSE_NO_PURIF]
{
  reveal ValidMethodologies, IsAuthority, SumInts, PushUnique;
  assert SumInts([]) == 0;
  assert SumInts([50000000]) == 50000000;
  assert [50000000, 50000000][1..] == [50000000];
  assert AUTH_FTSE[0] == 'f' && AUTH_MSCI[0] == 'm' && AUTH_MSCI_M[0] == 'm';
  assert W_FTSE_SWITCH[0] == 'F' && W_FTSE_NO_PURIF[0] == 'P';
  assert LoopWarnings([], false, true, false, false, [W_FTSE_SWITCH, W_FTSE_NO_PURIF]) == [W_FTSE_SWITCH, W_FTSE_NO_PURIF];
}

lemma WitnessPurificationRemainder()
  ensures FloorDiv(9999999 * 3000000, 100000000) == 299999
  ensures 9999999 * 3000000 - 299999 * 100000000 == 97000000
  ensures IsCarveoutCountry("MY")
  ensures !IsCarveoutCountry("US")
{
  reveal FloorDiv, IsCarveoutCountry;
}
