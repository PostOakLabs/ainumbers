// Exchange fee tier invoice recomputation and Rule 610(c) access-fee-cap model.
// Models compute(pp) output_payload over exact integers and rationals, including
// JavaScript whitespace trimming, safe-integer validation, tier deduplication
// rejected-input reporting, and fixed scope/clause notes.

datatype NumTag =
  | NFinite(v: real)
  | NPosInf
  | NNegInf
  | NNaN

datatype RawVal =
  | VMissing
  | VNull
  | VNum(n: NumTag)
  | VStr(s: seq<char>, parsed: NumTag)
  | VOther(strForm: seq<char>)

datatype StrVal =
  | SMissing
  | SNull
  | SStr(s: seq<char>)
  | SOther(strForm: seq<char>)

datatype BoolVal =
  | BMissing
  | BNull
  | BBool(b: bool)
  | BWrongType

datatype TierIn = TierIn(
  tier_id: StrVal,
  min_adv_shares: RawVal,
  maker_rate_micros_per_share: RawVal,
  taker_rate_micros_per_share: RawVal
)

datatype LineIn = LineIn(
  side: StrVal,
  shares: RawVal
)

datatype OptInt = NoInt | SomeInt(v: int)
datatype OptBool = NoBool | SomeBool(b: bool)
datatype OptStr = NoStr | SomeStr(s: seq<char>)

datatype Period = Period(start_date: seq<char>, end_date: seq<char>)
datatype OptPeriod = NoPeriod | SomePeriod(p: Period)

datatype Tier = Tier(
  tier_id: seq<char>,
  min_adv_shares: int,
  maker_rate_micros_per_share: int,
  taker_rate_micros_per_share: int
)
datatype OptTier = NoTier | SomeTier(t: Tier)

datatype FeeSummary = FeeSummary(
  schedule_id: seq<char>,
  effective_date: seq<char>,
  tier_count: int,
  quotes_priced_ge_1usd: OptBool
)
datatype OptFeeSummary = NoFeeSummary | SomeFeeSummary(f: FeeSummary)

datatype VolumeSummary = VolumeSummary(
  line_count: int,
  maker_shares_total: int,
  taker_shares_total: int
)
datatype OptVolumeSummary = NoVolumeSummary | SomeVolumeSummary(v: VolumeSummary)

datatype CapFinding = CapFinding(
  tier_id: seq<char>,
  taker_rate_micros_per_share: int,
  exceeds_cap: bool
)

datatype CapCheck = CapCheck(
  cap_micros_per_share: int,
  quotes_priced_ge_1usd: OptBool,
  tier_findings: seq<CapFinding>
)
datatype OptCapCheck = NoCapCheck | SomeCapCheck(c: CapCheck)

datatype Finding = Finding(code: seq<char>, severity: seq<char>, message: seq<char>)

datatype Supplied = SupNull | SupStr(s: seq<char>) | SupNum(n: NumTag)

datatype Rejected = Rejected(where: seq<char>, reason: seq<char>, supplied: Supplied)

datatype Decision = Decision(
  gate_policy: seq<char>,
  execution_state: seq<char>,
  reason: OptStr
)

datatype TierCleanResult = TierCleanResult(tiers: seq<Tier>, rejected: seq<Rejected>)

datatype LineCleanResult = LineCleanResult(
  line_count: int,
  maker_shares_total: int,
  taker_shares_total: int,
  rejected: seq<Rejected>
)

datatype Out = Out(
  decision: Decision,
  invoice_verdict: seq<char>,
  cap_verdict: seq<char>,
  invoice_period: OptPeriod,
  recompute_tolerance_micros: OptInt,
  prior_period_adv_shares: OptInt,
  fee_schedule_summary: OptFeeSummary,
  tiers: seq<Tier>,
  active_tier: OptTier,
  volume_summary: OptVolumeSummary,
  recomputed_invoice_micros: OptInt,
  claimed_invoice_micros: OptInt,
  diff_micros: OptInt,
  cap_check: OptCapCheck,
  findings: seq<Finding>,
  rejected_inputs: seq<Rejected>,
  scope_note: seq<char>,
  clause_note: seq<char>
)

const MAX_TIERS: nat := 20
const MAX_LINES: nat := 2000
const CAP_MICROS_PER_SHARE: int := 1000
const MAX_SAFE_INT: int := 9007199254740991

const SCOPE_NOTE: seq<char> := "Fee schedules, ADV, and monthly volume are caller-declared inputs. Does not source, fetch, or maintain any exchange fee schedule; performs arithmetic only over what the caller pastes."
const CLAUSE_NOTE: seq<char> := "Regulation NMS Rule 610(c), as amended by the SEC access-fee-cap rule (adopted 2024-09-18), caps the access fee for a protected quotation priced at $1.00/share or more at $0.001/share; the SEC granted temporary exemptive relief from Rule 610(c) and related provisions until the first business day of November 2027 (Release No. 34-105656, 11 June 2026), superseding Release No. 34-104172 (31 October 2025), which had run to the first business day of November 2026. Sub-dollar securities are governed by a different formula (0.1% of quotation price) that this kernel does not evaluate."

const TOL_ABSENT: seq<char> := "absent -- a tolerance must be declared, never defaulted"
const TOL_INVALID: seq<char> := "not a non-negative safe integer number of micro-dollars"

const MSG_NO_TIER: seq<char> := "Declared prior_period_adv_shares does not meet the lowest tier threshold in the schedule."
const MSG_CAP_UNCONFIRMED: seq<char> := "quotes_priced_ge_1usd is not declared true -- Rule 610(c)'s $0.001/share cap applies only to quotations priced at $1.00/share or more; sub-dollar pricing uses a different formula this kernel does not evaluate."
const MSG_DIVERGES_HEAD: seq<char> := "Recomputed invoice ("
const MSG_DIVERGES_MID: seq<char> := " micros) differs from the claimed invoice ("
const MSG_DIVERGES_TAIL: seq<char> := " micros) by more than the declared tolerance."
const MSG_CAP_HEAD: seq<char> := "Tier(s) "
const MSG_CAP_TAIL: seq<char> := " declare a taker rate above the $0.001/share Rule 610(c) cap."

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

function JsStr(v: StrVal): seq<char>
{
  match v {
    case SMissing => ""
    case SNull => ""
    case SStr(s) => JsTrim(s)
    case SOther(f) => JsTrim(f)
  }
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

function {:opaque} LeSeq(a: seq<char>, b: seq<char>): bool
  decreases |a| + |b|
{
  if |a| == 0 then true
  else if |b| == 0 then false
  else if a[0] < b[0] then true
  else if a[0] > b[0] then false
  else LeSeq(a[1..], b[1..])
}

function AbsInt(x: int): int
{
  if x < 0 then -x else x
}

function IsSafeIntReal(r: real): bool
{
  (r.Floor as real) == r && -MAX_SAFE_INT <= r.Floor <= MAX_SAFE_INT
}

function SafeIntFromTag(tag: NumTag): OptInt
{
  match tag {
    case NFinite(v) => if IsSafeIntReal(v) then SomeInt(v.Floor) else NoInt
    case _ => NoInt
  }
}

function {:opaque} SafeInt(v: RawVal): OptInt
{
  match v {
    case VNum(n) => SafeIntFromTag(n)
    case VStr(s, parsed) => if JsTrim(s) == "" then NoInt else SafeIntFromTag(parsed)
    case _ => NoInt
  }
}

function TolDeclared(v: RawVal): bool
{
  match v {
    case VMissing => false
    case VNull => false
    case VStr(s, _) => s != ""
    case _ => true
  }
}

function TolOpt(v: RawVal): OptInt
{
  if !TolDeclared(v) then NoInt
  else
    match SafeInt(v) {
      case NoInt => NoInt
      case SomeInt(x) => if x >= 0 then SomeInt(x) else NoInt
    }
}

function {:opaque} TolSupplied(v: RawVal): Supplied
{
  match v {
    case VNum(n) => SupNum(n)
    case VStr(s, _) => SupStr(JsTrim(s))
    case VOther(f) => SupStr(JsTrim(f))
    case _ => SupNull
  }
}

function DateOpt(v: StrVal): OptStr
{
  match v {
    case SStr(s) => if IsIsoDate(s) then SomeStr(s) else NoStr
    case _ => NoStr
  }
}

function PeriodValid(startIn: StrVal, endIn: StrVal): bool
{
  DateOpt(startIn).SomeStr? &&
  DateOpt(endIn).SomeStr? &&
  LeSeq(DateOpt(startIn).s, DateOpt(endIn).s)
}

function AdvValid(advIn: RawVal): bool
{
  SafeInt(advIn).SomeInt? && SafeInt(advIn).v >= 0
}

function QuotesOpt(qIn: BoolVal): OptBool
{
  match qIn {
    case BBool(b) => SomeBool(b)
    case _ => NoBool
  }
}

function DigitChar(d: int): char
{
  if d == 0 then '0' else if d == 1 then '1' else if d == 2 then '2'
  else if d == 3 then '3' else if d == 4 then '4' else if d == 5 then '5'
  else if d == 6 then '6' else if d == 7 then '7' else if d == 8 then '8'
  else '9'
}

function NatStr(n: int): seq<char>
  decreases n
{
  if n < 0 then "0"
  else if n < 10 then [DigitChar(n)]
  else NatStr(n / 10) + [DigitChar(n % 10)]
}

function {:opaque} IntStr(n: int): seq<char>
{
  if n < 0 then ['-'] + NatStr(-n) else NatStr(n)
}

function TakeMax<T>(xs: seq<T>, n: nat): seq<T>
{
  if |xs| <= n then xs else xs[..n]
}

function HasTierId(tiers: seq<Tier>, id: seq<char>): bool
  decreases |tiers|
{
  if |tiers| == 0 then false
  else tiers[0].tier_id == id || HasTierId(tiers[1..], id)
}

function HasThreshold(tiers: seq<Tier>, x: int): bool
  decreases |tiers|
{
  if |tiers| == 0 then false
  else tiers[0].min_adv_shares == x || HasThreshold(tiers[1..], x)
}

function InsertSorted(t: Tier, s: seq<Tier>): seq<Tier>
  decreases |s|
{
  if |s| == 0 then [t]
  else if t.min_adv_shares <= s[0].min_adv_shares then [t] + s
  else [s[0]] + InsertSorted(t, s[1..])
}

function SortTiers(ts: seq<Tier>): seq<Tier>
  decreases |ts|
{
  if |ts| == 0 then []
  else InsertSorted(ts[0], SortTiers(ts[1..]))
}

function CleanTiersFrom(tiersIn: seq<TierIn>, idx: int, acc: seq<Tier>, rej: seq<Rejected>): TierCleanResult
  decreases |tiersIn|
{
  if |tiersIn| == 0 then
    var finalRej := if |acc| == 0 then
      rej + [Rejected("fee_schedule.tiers", "absent or empty -- at least one tier is required", SupNull)]
    else rej;
    TierCleanResult(SortTiers(acc), finalRej)
  else
    var row := tiersIn[0];
    var tid := JsStr(row.tier_id);
    var minOpt := SafeInt(row.min_adv_shares);
    var makerOpt := SafeInt(row.maker_rate_micros_per_share);
    var takerOpt := SafeInt(row.taker_rate_micros_per_share);
    var prefix := "fee_schedule.tiers[" + IntStr(idx) + "].";
    if tid == "" then
      CleanTiersFrom(tiersIn[1..], idx + 1, acc, rej + [Rejected(prefix + "tier_id", "absent", SupNull)])
    else if HasTierId(acc, tid) then
      CleanTiersFrom(tiersIn[1..], idx + 1, acc, rej + [Rejected(prefix + "tier_id", "duplicate tier_id", SupStr(tid))])
    else if !minOpt.SomeInt? || minOpt.v < 0 then
      CleanTiersFrom(tiersIn[1..], idx + 1, acc, rej + [Rejected(prefix + "min_adv_shares", "absent or not a non-negative safe integer", SupStr(tid))])
    else if HasThreshold(acc, minOpt.v) then
      CleanTiersFrom(tiersIn[1..], idx + 1, acc, rej + [Rejected(prefix + "min_adv_shares", "duplicate min_adv_shares threshold", SupStr(tid))])
    else if !makerOpt.SomeInt? then
      CleanTiersFrom(tiersIn[1..], idx + 1, acc, rej + [Rejected(prefix + "maker_rate_micros_per_share", "absent or not an integer number of micro-dollars", SupStr(tid))])
    else if !takerOpt.SomeInt? then
      CleanTiersFrom(tiersIn[1..], idx + 1, acc, rej + [Rejected(prefix + "taker_rate_micros_per_share", "absent or not an integer number of micro-dollars", SupStr(tid))])
    else
      CleanTiersFrom(tiersIn[1..], idx + 1, acc + [Tier(tid, minOpt.v, makerOpt.v, takerOpt.v)], rej)
}

function {:opaque} CleanTiersRes(tiersIn: seq<TierIn>): TierCleanResult
{
  CleanTiersFrom(TakeMax(tiersIn, MAX_TIERS), 0, [], [])
}

function CleanLinesFrom(linesIn: seq<LineIn>, idx: int, cnt: int, maker: int, taker: int, rej: seq<Rejected>): LineCleanResult
  decreases |linesIn|
{
  if |linesIn| == 0 then
    var finalRej := if cnt == 0 then
      rej + [Rejected("volume_lines", "absent or empty -- at least one volume line is required for the invoice recompute", SupNull)]
    else rej;
    LineCleanResult(cnt, maker, taker, finalRej)
  else
    var row := linesIn[0];
    var isMaker := row.side == SStr("maker");
    var isTaker := row.side == SStr("taker");
    var shOpt := SafeInt(row.shares);
    if (!isMaker && !isTaker) || !shOpt.SomeInt? || shOpt.v <= 0 then
      var sup := if row.side.SMissing? then SupNull else SupStr(JsStr(row.side));
      CleanLinesFrom(linesIn[1..], idx + 1, cnt, maker, taker,
        rej + [Rejected("volume_lines[" + IntStr(idx) + "]", "side must be maker/taker and shares a positive integer", sup)])
    else if isMaker then
      CleanLinesFrom(linesIn[1..], idx + 1, cnt + 1, maker + shOpt.v, taker, rej)
    else
      CleanLinesFrom(linesIn[1..], idx + 1, cnt + 1, maker, taker + shOpt.v, rej)
}

function {:opaque} CleanLinesRes(linesIn: seq<LineIn>): LineCleanResult
{
  CleanLinesFrom(TakeMax(linesIn, MAX_LINES), 0, 0, 0, 0, [])
}

function {:opaque} ActiveTierOf(tiers: seq<Tier>, adv: int): OptTier
  decreases |tiers|
{
  if |tiers| == 0 then NoTier
  else
    var prev := ActiveTierOf(tiers[..|tiers| - 1], adv);
    if tiers[|tiers| - 1].min_adv_shares <= adv then SomeTier(tiers[|tiers| - 1])
    else prev
}

function {:opaque} CapTierFindings(tiers: seq<Tier>): seq<CapFinding>
  decreases |tiers|
{
  if |tiers| == 0 then []
  else (
    [CapFinding(tiers[0].tier_id, tiers[0].taker_rate_micros_per_share, tiers[0].taker_rate_micros_per_share > CAP_MICROS_PER_SHARE)]
    + CapTierFindings(tiers[1..])
  )
}

function {:opaque} AnyCapExceeds(fs: seq<CapFinding>): bool
  decreases |fs|
{
  if |fs| == 0 then false
  else fs[0].exceeds_cap || AnyCapExceeds(fs[1..])
}

function {:opaque} BadTierIds(fs: seq<CapFinding>): seq<seq<char>>
  decreases |fs|
{
  if |fs| == 0 then []
  else if fs[0].exceeds_cap then [fs[0].tier_id] + BadTierIds(fs[1..])
  else BadTierIds(fs[1..])
}

function {:opaque} JoinComma(ids: seq<seq<char>>): seq<char>
  decreases |ids|
{
  if |ids| == 0 then ""
  else if |ids| == 1 then ids[0]
  else ids[0] + ", " + JoinComma(ids[1..])
}

function RequiredOk(
  startIn: StrVal,
  endIn: StrVal,
  advIn: RawVal,
  scheduleIdIn: StrVal,
  effectiveDateIn: StrVal,
  quotesGe1In: BoolVal,
  tiersIn: seq<TierIn>,
  linesIn: seq<LineIn>,
  claimedIn: RawVal
): bool
{
  PeriodValid(startIn, endIn) &&
  AdvValid(advIn) &&
  JsStr(scheduleIdIn) != "" &&
  DateOpt(effectiveDateIn).SomeStr? &&
  QuotesOpt(quotesGe1In).SomeBool? &&
  |CleanTiersRes(tiersIn).tiers| > 0 &&
  CleanLinesRes(linesIn).line_count > 0 &&
  SafeInt(claimedIn).SomeInt?
}

function {:opaque} ExpectedRejectedAfterTol(
  startIn: StrVal,
  endIn: StrVal,
  advIn: RawVal,
  scheduleIdIn: StrVal,
  effectiveDateIn: StrVal,
  quotesGe1In: BoolVal,
  tiersIn: seq<TierIn>,
  linesIn: seq<LineIn>,
  claimedIn: RawVal
): seq<Rejected>
{
  (if !DateOpt(startIn).SomeStr? then
    [Rejected("invoice_period.start_date", "absent or not YYYY-MM-DD", if startIn.SMissing? then SupNull else SupStr(JsStr(startIn)))]
   else [])
  + (if !DateOpt(endIn).SomeStr? then
      [Rejected("invoice_period.end_date", "absent or not YYYY-MM-DD", if endIn.SMissing? then SupNull else SupStr(JsStr(endIn)))]
     else [])
  + (if DateOpt(startIn).SomeStr? && DateOpt(endIn).SomeStr? && !LeSeq(DateOpt(startIn).s, DateOpt(endIn).s) then
      [Rejected("invoice_period", "start_date is after end_date", SupStr(DateOpt(startIn).s + ".." + DateOpt(endIn).s))]
     else [])
  + (if !AdvValid(advIn) then
      [Rejected("prior_period_adv_shares", "absent or not a non-negative safe integer", SupNull)]
     else [])
  + (if JsStr(scheduleIdIn) == "" then
      [Rejected("fee_schedule.schedule_id", "absent", SupNull)]
     else [])
  + (if !DateOpt(effectiveDateIn).SomeStr? then
      [Rejected("fee_schedule.effective_date", "absent or not YYYY-MM-DD", if effectiveDateIn.SMissing? then SupNull else SupStr(JsStr(effectiveDateIn)))]
     else [])
  + (if !QuotesOpt(quotesGe1In).SomeBool? then
      [Rejected("fee_schedule.quotes_priced_ge_1usd", "absent -- must be declared true/false, never defaulted", SupNull)]
     else [])
  + CleanTiersRes(tiersIn).rejected
  + CleanLinesRes(linesIn).rejected
  + (if !SafeInt(claimedIn).SomeInt? then
      [Rejected("claimed_invoice_micros", "absent or not an integer number of micro-dollars", SupNull)]
     else [])
}

method TwinCompute(
  tolIn: RawVal,
  startIn: StrVal,
  endIn: StrVal,
  advIn: RawVal,
  scheduleIdIn: StrVal,
  effectiveDateIn: StrVal,
  quotesGe1In: BoolVal,
  tiersIn: seq<TierIn>,
  linesIn: seq<LineIn>,
  claimedIn: RawVal
) returns (o: Out)
  ensures o.decision == (
    if !TolOpt(tolIn).SomeInt? then
      Decision("review_required", "did_not_run", SomeStr("recompute_tolerance_not_declared"))
    else if !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) then
      Decision("review_required", "did_not_run", SomeStr("required_inputs_incomplete"))
    else
      Decision(if o.invoice_verdict == "DIVERGES" || o.cap_verdict == "CAP_EXCEEDS" then "review_required" else "auto_pass", "ran", NoStr)
  )
  ensures o.invoice_verdict == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) then
      "INDETERMINATE"
    else if o.active_tier.NoTier? then
      "INDETERMINATE"
    else if o.diff_micros.SomeInt? && AbsInt(o.diff_micros.v) <= TolOpt(tolIn).v then
      "MATCHES"
    else
      "DIVERGES"
  )
  ensures o.cap_verdict == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) then
      "INDETERMINATE"
    else if QuotesOpt(quotesGe1In) != SomeBool(true) then
      "INDETERMINATE"
    else if AnyCapExceeds(CapTierFindings(CleanTiersRes(tiersIn).tiers)) then
      "CAP_EXCEEDS"
    else
      "CAP_CONFORMANT"
  )
  ensures o.invoice_period == (
    if !TolOpt(tolIn).SomeInt? then NoPeriod
    else if PeriodValid(startIn, endIn) then SomePeriod(Period(DateOpt(startIn).s, DateOpt(endIn).s))
    else NoPeriod
  )
  ensures o.recompute_tolerance_micros == TolOpt(tolIn)
  ensures o.prior_period_adv_shares == (if !TolOpt(tolIn).SomeInt? then NoInt else SafeInt(advIn))
  ensures o.fee_schedule_summary == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) then
      NoFeeSummary
    else
      SomeFeeSummary(FeeSummary(JsStr(scheduleIdIn), DateOpt(effectiveDateIn).s, |CleanTiersRes(tiersIn).tiers|, QuotesOpt(quotesGe1In)))
  )
  ensures o.tiers == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) then
      []
    else
      CleanTiersRes(tiersIn).tiers
  )
  ensures o.active_tier == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) then
      NoTier
    else
      ActiveTierOf(CleanTiersRes(tiersIn).tiers, SafeInt(advIn).v)
  )
  ensures o.volume_summary == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) then
      NoVolumeSummary
    else
      SomeVolumeSummary(VolumeSummary(CleanLinesRes(linesIn).line_count, CleanLinesRes(linesIn).maker_shares_total, CleanLinesRes(linesIn).taker_shares_total))
  )
  ensures o.recomputed_invoice_micros == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) || o.active_tier.NoTier? then
      NoInt
    else
      SomeInt(CleanLinesRes(linesIn).maker_shares_total * o.active_tier.t.maker_rate_micros_per_share + CleanLinesRes(linesIn).taker_shares_total * o.active_tier.t.taker_rate_micros_per_share)
  )
  ensures o.claimed_invoice_micros == (if !TolOpt(tolIn).SomeInt? then NoInt else SafeInt(claimedIn))
  ensures o.diff_micros == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) || o.active_tier.NoTier? || !o.recomputed_invoice_micros.SomeInt? then
      NoInt
    else
      SomeInt(o.recomputed_invoice_micros.v - SafeInt(claimedIn).v)
  )
  ensures o.cap_check == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) then
      NoCapCheck
    else if QuotesOpt(quotesGe1In) != SomeBool(true) then
      SomeCapCheck(CapCheck(CAP_MICROS_PER_SHARE, QuotesOpt(quotesGe1In), []))
    else
      SomeCapCheck(CapCheck(CAP_MICROS_PER_SHARE, QuotesOpt(quotesGe1In), CapTierFindings(CleanTiersRes(tiersIn).tiers)))
  )
  ensures o.findings == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) then
      []
    else
      (if o.active_tier.NoTier? then
        [Finding("NO_TIER_QUALIFIES_FOR_DECLARED_ADV", "warning", MSG_NO_TIER)]
       else if o.recomputed_invoice_micros.SomeInt? && o.diff_micros.SomeInt? && AbsInt(o.diff_micros.v) > TolOpt(tolIn).v then
        [Finding("INVOICE_RECOMPUTE_DIVERGES", "high", MSG_DIVERGES_HEAD + IntStr(o.recomputed_invoice_micros.v) + MSG_DIVERGES_MID + IntStr(SafeInt(claimedIn).v) + MSG_DIVERGES_TAIL)]
       else [])
      +
      (if QuotesOpt(quotesGe1In) != SomeBool(true) then
        [Finding("CAP_APPLICABILITY_NOT_CONFIRMED", "warning", MSG_CAP_UNCONFIRMED)]
       else if AnyCapExceeds(CapTierFindings(CleanTiersRes(tiersIn).tiers)) then
        [Finding("ACCESS_FEE_CAP_EXCEEDED", "high", MSG_CAP_HEAD + JoinComma(BadTierIds(CapTierFindings(CleanTiersRes(tiersIn).tiers))) + MSG_CAP_TAIL)]
       else [])
  )
  ensures o.rejected_inputs == (
    if !TolDeclared(tolIn) then
      [Rejected("recompute_tolerance_micros", TOL_ABSENT, SupNull)]
    else if !TolOpt(tolIn).SomeInt? then
      [Rejected("recompute_tolerance_micros", TOL_INVALID, TolSupplied(tolIn))]
    else
      ExpectedRejectedAfterTol(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn)
  )
  ensures o.scope_note == SCOPE_NOTE
  ensures o.clause_note == CLAUSE_NOTE
{
  reveal ExpectedRejectedAfterTol;

  if !TolDeclared(tolIn) {
    o := Out(
      Decision("review_required", "did_not_run", SomeStr("recompute_tolerance_not_declared")),
      "INDETERMINATE",
      "INDETERMINATE",
      NoPeriod,
      NoInt,
      NoInt,
      NoFeeSummary,
      [],
      NoTier,
      NoVolumeSummary,
      NoInt,
      NoInt,
      NoInt,
      NoCapCheck,
      [],
      [Rejected("recompute_tolerance_micros", TOL_ABSENT, SupNull)],
      SCOPE_NOTE,
      CLAUSE_NOTE
    );
    return;
  }

  var tolOpt := TolOpt(tolIn);
  if !tolOpt.SomeInt? {
    o := Out(
      Decision("review_required", "did_not_run", SomeStr("recompute_tolerance_not_declared")),
      "INDETERMINATE",
      "INDETERMINATE",
      NoPeriod,
      NoInt,
      NoInt,
      NoFeeSummary,
      [],
      NoTier,
      NoVolumeSummary,
      NoInt,
      NoInt,
      NoInt,
      NoCapCheck,
      [],
      [Rejected("recompute_tolerance_micros", TOL_INVALID, TolSupplied(tolIn))],
      SCOPE_NOTE,
      CLAUSE_NOTE
    );
    return;
  }

  var startOpt := DateOpt(startIn);
  var endOpt := DateOpt(endIn);
  var r1 := if !startOpt.SomeStr? then [Rejected("invoice_period.start_date", "absent or not YYYY-MM-DD", if startIn.SMissing? then SupNull else SupStr(JsStr(startIn)))] else [];
  var r2 := if !endOpt.SomeStr? then [Rejected("invoice_period.end_date", "absent or not YYYY-MM-DD", if endIn.SMissing? then SupNull else SupStr(JsStr(endIn)))] else [];
  var r3 := if startOpt.SomeStr? && endOpt.SomeStr? && !LeSeq(startOpt.s, endOpt.s) then [Rejected("invoice_period", "start_date is after end_date", SupStr(startOpt.s + ".." + endOpt.s))] else [];
  var periodValid := PeriodValid(startIn, endIn);
  var invoicePeriod := if periodValid then SomePeriod(Period(startOpt.s, endOpt.s)) else NoPeriod;

  var advOpt := SafeInt(advIn);
  var r4 := if !AdvValid(advIn) then [Rejected("prior_period_adv_shares", "absent or not a non-negative safe integer", SupNull)] else [];

  var schedId := JsStr(scheduleIdIn);
  var effOpt := DateOpt(effectiveDateIn);
  var quotesOpt := QuotesOpt(quotesGe1In);
  var r5 := if schedId == "" then [Rejected("fee_schedule.schedule_id", "absent", SupNull)] else [];
  var r6 := if !effOpt.SomeStr? then [Rejected("fee_schedule.effective_date", "absent or not YYYY-MM-DD", if effectiveDateIn.SMissing? then SupNull else SupStr(JsStr(effectiveDateIn)))] else [];
  var r7 := if !quotesOpt.SomeBool? then [Rejected("fee_schedule.quotes_priced_ge_1usd", "absent -- must be declared true/false, never defaulted", SupNull)] else [];

  var cleanT := CleanTiersRes(tiersIn);
  var cleanL := CleanLinesRes(linesIn);

  var claimedOpt := SafeInt(claimedIn);
  var r10 := if !claimedOpt.SomeInt? then [Rejected("claimed_invoice_micros", "absent or not an integer number of micro-dollars", SupNull)] else [];

  var rejected := r1 + r2 + r3 + r4 + r5 + r6 + r7 + cleanT.rejected + cleanL.rejected + r10;

  if !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) {
    o := Out(
      Decision("review_required", "did_not_run", SomeStr("required_inputs_incomplete")),
      "INDETERMINATE",
      "INDETERMINATE",
      invoicePeriod,
      tolOpt,
      advOpt,
      NoFeeSummary,
      [],
      NoTier,
      NoVolumeSummary,
      NoInt,
      claimedOpt,
      NoInt,
      NoCapCheck,
      [],
      rejected,
      SCOPE_NOTE,
      CLAUSE_NOTE
    );
    return;
  }

  var active := ActiveTierOf(cleanT.tiers, advOpt.v);
  var volSummary := SomeVolumeSummary(VolumeSummary(cleanL.line_count, cleanL.maker_shares_total, cleanL.taker_shares_total));
  var feeSummary := SomeFeeSummary(FeeSummary(schedId, effOpt.s, |cleanT.tiers|, quotesOpt));

  var fInv: seq<Finding>;
  var invVerdict: seq<char>;
  var recOpt: OptInt;
  var diffOpt: OptInt;

  if active.NoTier? {
    invVerdict := "INDETERMINATE";
    recOpt := NoInt;
    diffOpt := NoInt;
    fInv := [Finding("NO_TIER_QUALIFIES_FOR_DECLARED_ADV", "warning", MSG_NO_TIER)];
  } else {
    var rec := cleanL.maker_shares_total * active.t.maker_rate_micros_per_share + cleanL.taker_shares_total * active.t.taker_rate_micros_per_share;
    var diff := rec - claimedOpt.v;
    recOpt := SomeInt(rec);
    diffOpt := SomeInt(diff);
    if AbsInt(diff) <= tolOpt.v {
      invVerdict := "MATCHES";
      fInv := [];
    } else {
      invVerdict := "DIVERGES";
      fInv := [Finding("INVOICE_RECOMPUTE_DIVERGES", "high", MSG_DIVERGES_HEAD + IntStr(rec) + MSG_DIVERGES_MID + IntStr(claimedOpt.v) + MSG_DIVERGES_TAIL)];
    }
  }

  var fCap: seq<Finding>;
  var capVerdict: seq<char>;
  var capCheck: OptCapCheck;
  if quotesOpt != SomeBool(true) {
    capVerdict := "INDETERMINATE";
    capCheck := SomeCapCheck(CapCheck(CAP_MICROS_PER_SHARE, quotesOpt, []));
    fCap := [Finding("CAP_APPLICABILITY_NOT_CONFIRMED", "warning", MSG_CAP_UNCONFIRMED)];
  } else {
    var tierFindings := CapTierFindings(cleanT.tiers);
    var anyExceeds := AnyCapExceeds(tierFindings);
    capVerdict := if anyExceeds then "CAP_EXCEEDS" else "CAP_CONFORMANT";
    capCheck := SomeCapCheck(CapCheck(CAP_MICROS_PER_SHARE, quotesOpt, tierFindings));
    fCap := if anyExceeds then [Finding("ACCESS_FEE_CAP_EXCEEDED", "high", MSG_CAP_HEAD + JoinComma(BadTierIds(tierFindings)) + MSG_CAP_TAIL)] else [];
  }

  var findings := fInv + fCap;

  var gatePolicy := if invVerdict == "DIVERGES" || capVerdict == "CAP_EXCEEDS" then "review_required" else "auto_pass";

  o := Out(
    Decision(gatePolicy, "ran", NoStr),
    invVerdict,
    capVerdict,
    invoicePeriod,
    tolOpt,
    advOpt,
    feeSummary,
    cleanT.tiers,
    active,
    volSummary,
    recOpt,
    claimedOpt,
    diffOpt,
    capCheck,
    findings,
    rejected,
    SCOPE_NOTE,
    CLAUSE_NOTE
  );
}

method TwinComputeFull(
  tolIn: RawVal,
  startIn: StrVal,
  endIn: StrVal,
  advIn: RawVal,
  scheduleIdIn: StrVal,
  effectiveDateIn: StrVal,
  quotesGe1In: BoolVal,
  tiersIn: seq<TierIn>,
  linesIn: seq<LineIn>,
  claimedIn: RawVal
) returns (o: Out)
{
  o := TwinCompute(tolIn, startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn);
}

method AssertSpec(
  tolIn: RawVal,
  startIn: StrVal,
  endIn: StrVal,
  advIn: RawVal,
  scheduleIdIn: StrVal,
  effectiveDateIn: StrVal,
  quotesGe1In: BoolVal,
  tiersIn: seq<TierIn>,
  linesIn: seq<LineIn>,
  claimedIn: RawVal
)
{
  var o := TwinCompute(tolIn, startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn);
  assert o.decision == (
    if !TolOpt(tolIn).SomeInt? then
      Decision("review_required", "did_not_run", SomeStr("recompute_tolerance_not_declared"))
    else if !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) then
      Decision("review_required", "did_not_run", SomeStr("required_inputs_incomplete"))
    else
      Decision(if o.invoice_verdict == "DIVERGES" || o.cap_verdict == "CAP_EXCEEDS" then "review_required" else "auto_pass", "ran", NoStr)
  );
  assert o.invoice_verdict == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) then
      "INDETERMINATE"
    else if o.active_tier.NoTier? then
      "INDETERMINATE"
    else if o.diff_micros.SomeInt? && AbsInt(o.diff_micros.v) <= TolOpt(tolIn).v then
      "MATCHES"
    else
      "DIVERGES"
  );
  assert o.cap_verdict == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) then
      "INDETERMINATE"
    else if QuotesOpt(quotesGe1In) != SomeBool(true) then
      "INDETERMINATE"
    else if AnyCapExceeds(CapTierFindings(CleanTiersRes(tiersIn).tiers)) then
      "CAP_EXCEEDS"
    else
      "CAP_CONFORMANT"
  );
  assert o.invoice_period == (
    if !TolOpt(tolIn).SomeInt? then NoPeriod
    else if PeriodValid(startIn, endIn) then SomePeriod(Period(DateOpt(startIn).s, DateOpt(endIn).s))
    else NoPeriod
  );
  assert o.recompute_tolerance_micros == TolOpt(tolIn);
  assert o.prior_period_adv_shares == (if !TolOpt(tolIn).SomeInt? then NoInt else SafeInt(advIn));
  assert o.fee_schedule_summary == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) then
      NoFeeSummary
    else
      SomeFeeSummary(FeeSummary(JsStr(scheduleIdIn), DateOpt(effectiveDateIn).s, |CleanTiersRes(tiersIn).tiers|, QuotesOpt(quotesGe1In)))
  );
  assert o.tiers == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) then
      []
    else
      CleanTiersRes(tiersIn).tiers
  );
  assert o.active_tier == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) then
      NoTier
    else
      ActiveTierOf(CleanTiersRes(tiersIn).tiers, SafeInt(advIn).v)
  );
  assert o.volume_summary == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) then
      NoVolumeSummary
    else
      SomeVolumeSummary(VolumeSummary(CleanLinesRes(linesIn).line_count, CleanLinesRes(linesIn).maker_shares_total, CleanLinesRes(linesIn).taker_shares_total))
  );
  assert o.recomputed_invoice_micros == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) || o.active_tier.NoTier? then
      NoInt
    else
      SomeInt(CleanLinesRes(linesIn).maker_shares_total * o.active_tier.t.maker_rate_micros_per_share + CleanLinesRes(linesIn).taker_shares_total * o.active_tier.t.taker_rate_micros_per_share)
  );
  assert o.claimed_invoice_micros == (if !TolOpt(tolIn).SomeInt? then NoInt else SafeInt(claimedIn));
  assert o.diff_micros == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) || o.active_tier.NoTier? || !o.recomputed_invoice_micros.SomeInt? then
      NoInt
    else
      SomeInt(o.recomputed_invoice_micros.v - SafeInt(claimedIn).v)
  );
  assert o.cap_check == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) then
      NoCapCheck
    else if QuotesOpt(quotesGe1In) != SomeBool(true) then
      SomeCapCheck(CapCheck(CAP_MICROS_PER_SHARE, QuotesOpt(quotesGe1In), []))
    else
      SomeCapCheck(CapCheck(CAP_MICROS_PER_SHARE, QuotesOpt(quotesGe1In), CapTierFindings(CleanTiersRes(tiersIn).tiers)))
  );
  assert o.findings == (
    if !TolOpt(tolIn).SomeInt? || !RequiredOk(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn) then
      []
    else
      (if o.active_tier.NoTier? then
        [Finding("NO_TIER_QUALIFIES_FOR_DECLARED_ADV", "warning", MSG_NO_TIER)]
       else if o.recomputed_invoice_micros.SomeInt? && o.diff_micros.SomeInt? && AbsInt(o.diff_micros.v) > TolOpt(tolIn).v then
        [Finding("INVOICE_RECOMPUTE_DIVERGES", "high", MSG_DIVERGES_HEAD + IntStr(o.recomputed_invoice_micros.v) + MSG_DIVERGES_MID + IntStr(SafeInt(claimedIn).v) + MSG_DIVERGES_TAIL)]
       else [])
      +
      (if QuotesOpt(quotesGe1In) != SomeBool(true) then
        [Finding("CAP_APPLICABILITY_NOT_CONFIRMED", "warning", MSG_CAP_UNCONFIRMED)]
       else if AnyCapExceeds(CapTierFindings(CleanTiersRes(tiersIn).tiers)) then
        [Finding("ACCESS_FEE_CAP_EXCEEDED", "high", MSG_CAP_HEAD + JoinComma(BadTierIds(CapTierFindings(CleanTiersRes(tiersIn).tiers))) + MSG_CAP_TAIL)]
       else [])
  );
  assert o.rejected_inputs == (
    if !TolDeclared(tolIn) then
      [Rejected("recompute_tolerance_micros", TOL_ABSENT, SupNull)]
    else if !TolOpt(tolIn).SomeInt? then
      [Rejected("recompute_tolerance_micros", TOL_INVALID, TolSupplied(tolIn))]
    else
      ExpectedRejectedAfterTol(startIn, endIn, advIn, scheduleIdIn, effectiveDateIn, quotesGe1In, tiersIn, linesIn, claimedIn)
  );
  assert o.scope_note == SCOPE_NOTE;
  assert o.clause_note == CLAUSE_NOTE;
}

lemma WitnessCleanMatch()
  ensures IsIsoDate("2026-06-01") && IsIsoDate("2026-06-30") && LeSeq("2026-06-01", "2026-06-30")
  ensures ActiveTierOf(
    [Tier("tier-1-base", 0, -200, 300), Tier("tier-2-mid", 1000000, -250, 300), Tier("tier-3-top", 5000000, -300, 300)],
    6000000
  ) == SomeTier(Tier("tier-3-top", 5000000, -300, 300))
  ensures 4000000 * (-300) + 2500000 * 300 == -450000000
  ensures !AnyCapExceeds(CapTierFindings([Tier("tier-1-base", 0, -200, 300), Tier("tier-2-mid", 1000000, -250, 300), Tier("tier-3-top", 5000000, -300, 300)]))
{
  reveal IsIsoDate, LeSeq, ActiveTierOf, CapTierFindings, AnyCapExceeds;
  assert LeSeq("01", "30");
  assert LeSeq("-01", "-30");
  assert LeSeq("6-01", "6-30");
  assert LeSeq("06-01", "06-30");
  assert LeSeq("-06-01", "-06-30");
  assert LeSeq("6-06-01", "6-06-30");
  assert LeSeq("26-06-01", "26-06-30");
  assert LeSeq("026-06-01", "026-06-30");
  var t1 := Tier("tier-1-base", 0, -200, 300);
  var t2 := Tier("tier-2-mid", 1000000, -250, 300);
  var t3 := Tier("tier-3-top", 5000000, -300, 300);
  var f1 := CapFinding("tier-1-base", 300, false);
  var f2 := CapFinding("tier-2-mid", 300, false);
  var f3 := CapFinding("tier-3-top", 300, false);
  assert CapTierFindings([t3]) == [f3];
  assert CapTierFindings([t2, t3]) == [f2, f3];
  assert CapTierFindings([t1, t2, t3]) == [f1, f2, f3];
  assert !AnyCapExceeds([f3]);
  assert !AnyCapExceeds([f2, f3]);
  assert !AnyCapExceeds([f1, f2, f3]);
}

lemma WitnessDivergesAndCapExceeds()
  ensures ActiveTierOf(
    [Tier("tier-1-base", 0, -100, 1500), Tier("tier-2-mid", 1000000, -250, 300)],
    200000
  ) == SomeTier(Tier("tier-1-base", 0, -100, 1500))
  ensures 800000 * (-100) + 1200000 * 1500 == 1720000000
  ensures AbsInt(1720000000 - 1500000000) > 1000
  ensures AnyCapExceeds(CapTierFindings([Tier("tier-1-base", 0, -100, 1500), Tier("tier-2-mid", 1000000, -250, 300)]))
  ensures JoinComma(BadTierIds(CapTierFindings([Tier("tier-1-base", 0, -100, 1500), Tier("tier-2-mid", 1000000, -250, 300)]))) == "tier-1-base"
{
  reveal ActiveTierOf, CapTierFindings, AnyCapExceeds, BadTierIds, JoinComma;
  var t1 := Tier("tier-1-base", 0, -100, 1500);
  var t2 := Tier("tier-2-mid", 1000000, -250, 300);
  var f1 := CapFinding("tier-1-base", 1500, true);
  var f2 := CapFinding("tier-2-mid", 300, false);
  assert ActiveTierOf([t1], 200000) == SomeTier(t1);
  assert ActiveTierOf([t1, t2], 200000) == SomeTier(t1);
  assert CapTierFindings([t2]) == [f2];
  assert CapTierFindings([t1, t2]) == [f1, f2];
  assert BadTierIds([f2]) == [];
  assert BadTierIds([f1, f2]) == ["tier-1-base"];
}

lemma WitnessToleranceAbsentAndEdgeCases()
  ensures !TolDeclared(VMissing)
  ensures !TolOpt(VMissing).SomeInt?
  ensures JsTrim([0x00A0 as char]) == ""
  ensures !SafeInt(VStr([0x00A0 as char], NFinite(0.0))).SomeInt?
  ensures !SafeInt(VNum(NFinite(0.0000001))).SomeInt?
  ensures SafeInt(VStr("1e3", NFinite(1000.0))) == SomeInt(1000)
{
  reveal JsTrim, SafeInt;
  var sp := [0x00A0 as char];
  assert IsJsSpace(sp[0]);
  assert sp[1..] == "";
  assert TrimLeft(sp) == "";
  assert TrimRight("") == "";
  assert (0.0000001).Floor == 0;
  var s1 := "1e3";
  assert !IsJsSpace(s1[0]);
  assert TrimLeft(s1) == s1;
  assert !IsJsSpace(s1[2]);
  assert TrimRight(s1) == s1;
  assert JsTrim(s1) == "1e3";
  assert (1000.0).Floor == 1000;
}
