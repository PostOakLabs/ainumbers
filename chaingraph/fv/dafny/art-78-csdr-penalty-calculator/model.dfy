// Target: art-78-csdr-penalty-calculator
// Exact-rational twin. Asset class / penalty type are enum datatypes;
// the open_fails loop is a recursive function over seq<FailIn>.
// Remodelled to the post-PR kernel: cash rate (overnight rate + day-count
// basis with floor at 0), per-day reference price list, reference-price
// partial credit, batch_items, revised notes and new error codes.

datatype AssetClass = ACEquity | ACSsa | ACNonSsa | ACEtf | ACIlliquid | ACSMEGrowthEquity | ACSMEGrowthBond | ACOther | ACCash | ACUnknown(name: seq<char>)
datatype PenaltyType = PTSepf | PTLmfp | PTOther
datatype MaybeText = NoText | SomeText(s: seq<char>)
datatype MaybeReal = NoReal | SomeReal(x: real)
datatype MaybeDaily = NoDaily | SomeDaily(prices: seq<real>)
datatype FailIn = FailIn(ac: AssetClass, notional: real, price: real,
                         days: real, partial: real, pt: PenaltyType,
                         overnight: MaybeReal, basis: MaybeReal, daily: MaybeDaily,
                         priceSupplied: bool, daysOk: bool)
datatype Detail = Detail(ac: AssetClass, notional: real, price: real, days: real,
                         partial: real, pt: PenaltyType, penalty: real)
datatype OptDetails = NoDetails | SomeDetails(rows: seq<Detail>)
datatype Out = Out(
  penalty_amount: real, daily_rate_bps: real, asset_class: AssetClass,
  fail_days: real, partial_settled_pct: real, partial_credit: MaybeReal,
  notional: real, reference_price: real, penalty_type: PenaltyType,
  batch_total_exposure: real, batch_detail: OptDetails,
  rate_table_version: seq<char>, warnings: seq<seq<char>>,
  reference_regulation: seq<char>, reference_rts: seq<char>, reference_note: seq<char>,
  note: seq<char>, refused: bool, error_code: seq<char>)

function RateBps(ac: AssetClass): real
{
  match ac {
    case ACEquity => 1.0
    case ACSsa => 0.1
    case ACNonSsa => 0.2
    case ACEtf => 0.5
    case ACIlliquid => 0.5
    case ACSMEGrowthEquity => 0.25
    case ACSMEGrowthBond => 0.15
    case ACOther => 0.5
    case ACCash => 0.0
    case ACUnknown(_) => 0.0
  }
}

// Raw table lookup equality, WITHOUT the calculation's ?? fallback.
// Only the equity row carries the full 1.00 bp/day rate; illiquid is 0.50
// and every other known class is lower. An unknown class is refused, never
// defaulted to the equity rate.
function RawEquityRate(ac: AssetClass): bool
{
  match ac {
    case ACEquity => true
    case _ => false
  }
}

function IsKnownClass(ac: AssetClass): bool
{
  match ac {
    case ACEquity => true
    case ACSsa => true
    case ACNonSsa => true
    case ACEtf => true
    case ACIlliquid => true
    case ACSMEGrowthEquity => true
    case ACSMEGrowthBond => true
    case ACOther => true
    case ACCash => true
    case ACUnknown(_) => false
  }
}

function RefusedAc(ac: AssetClass): bool
{
  match ac {
    case ACUnknown(_) => true
    case _ => false
  }
}

function RefusedRows(fs: seq<FailIn>): bool
{
  exists i :: 0 <= i < |fs| && RefusedAc(fs[i].ac)
}

function IsRefused(ac: AssetClass, fs: seq<FailIn>): bool
{
  RefusedAc(ac) || RefusedRows(fs)
}

function ResolveType(pt: PenaltyType, defaultType: PenaltyType): PenaltyType
{
  if pt == PTSepf then PTSepf else if pt == PTLmfp then PTLmfp else defaultType
}

function Clamp01(p: real): real
{
  if p < 0.0 then 0.0 else if p > 1.0 then 1.0 else p
}

// Exact round-half-up to 2 decimals, matching JS toFixed(2) away from binary ties.
function Round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

// The kernel builds the rate as the binary double 0.15 / 10000, which is
// strictly below 3 / 200000. At an exact half-cent tie the JS product is
// therefore below the tie and toFixed(2) rounds DOWN. Every other rate in the
// table is a double at or above its decimal value and rounds half-up at a tie.
function Round2GrowthBond(v: real): real
{
  if v * 100.0 - ((v * 100.0).Floor as real) == 0.5 then ((v * 100.0).Floor as real) / 100.0
  else Round2(v)
}

function IsSomeReal(v: MaybeReal): bool
{
  match v {
    case SomeReal(_) => true
    case NoReal => false
  }
}

function IsNoReal(v: MaybeReal): bool
{
  match v {
    case NoReal => true
    case SomeReal(_) => false
  }
}

function CashPctValue(pct: MaybeReal): real
{
  match pct {
    case SomeReal(x) => x
    case NoReal => 0.0
  }
}

function CashBasisValue(basis: MaybeReal): real
{
  match basis {
    case SomeReal(b) => if b == 360.0 || b == 365.0 then b else 1.0
    case NoReal => 1.0
  }
}

// Row 8 (cash): max(0, overnight_rate_pct) * 100 / day_count_basis, in bp per day.
function CashBps(pct: MaybeReal, basis: MaybeReal): real
{
  var x := CashPctValue(pct);
  (if x < 0.0 then 0.0 else x) * 100.0 / CashBasisValue(basis)
}

function ResolvedBps(ac: AssetClass, pct: MaybeReal, basis: MaybeReal): real
{
  if ac == ACCash then CashBps(pct, basis) else RateBps(ac)
}

function CashFloored(ac: AssetClass, pct: MaybeReal): bool
{
  if ac == ACCash then IsSomeReal(pct) && CashPctValue(pct) < 0.0 else false
}

function CashError(ac: AssetClass, pct: MaybeReal, basis: MaybeReal): seq<char>
{
  if ac != ACCash then ""
  else if !IsSomeReal(pct) then "CSDR_CASH_RATE_REQUIRED"
  else if !(match basis case SomeReal(b) => b == 360.0 || b == 365.0 case NoReal => false) then "CSDR_CASH_DAY_COUNT_REQUIRED"
  else ""
}

function HasDaily(d: MaybeDaily): bool
{
  match d {
    case SomeDaily(_) => true
    case NoDaily => false
  }
}

function DailyList(d: MaybeDaily): seq<real>
{
  match d {
    case SomeDaily(ps) => ps
    case NoDaily => []
  }
}

function AllNonNeg(ps: seq<real>): bool
{
  forall i :: 0 <= i < |ps| ==> ps[i] >= 0.0
}

function {:fuel 10} DailySum(rate: real, ps: seq<real>, i: int): real
  decreases |ps| - i
{
  if i < 0 || i >= |ps| then 0.0 else rate * ps[i] + DailySum(rate, ps, i + 1)
}

function PenaltyOfRate(ac: AssetClass, rateBps: real, price: real, days: real, partial: real): real
{
  if ac == ACSMEGrowthBond then
    Round2GrowthBond((rateBps / 10000.0) * (price * (1.0 - Clamp01(partial))) * days)
  else
    Round2((rateBps / 10000.0) * (price * (1.0 - Clamp01(partial))) * days)
}

function PenaltyOf(ac: AssetClass, price: real, days: real, partial: real): real
{
  PenaltyOfRate(ac, RateBps(ac), price, days, partial)
}

// Per-day reference price list: one rounded sum of rate * price over all business days.
function MainPenalty(ac: AssetClass, price: real, days: real, partial: real,
                     overnight: MaybeReal, basis: MaybeReal, daily: MaybeDaily): real
{
  var bps := ResolvedBps(ac, overnight, basis);
  match daily {
    case SomeDaily(ps) => Round2(DailySum(bps / 10000.0, ps, 0))
    case NoDaily => PenaltyOfRate(ac, bps, price, days, partial)
  }
}

function PartialCreditOf(price: real, partial: real, daily: MaybeDaily): MaybeReal
{
  match daily {
    case SomeDaily(_) => NoReal
    case NoDaily => SomeReal(Round2(price * Clamp01(partial)))
  }
}

function RowPenalty(f: FailIn, defaultType: PenaltyType): real
{
  var bps := ResolvedBps(f.ac, f.overnight, f.basis);
  match f.daily {
    case SomeDaily(ps) => Round2(DailySum(bps / 10000.0, ps, 0))
    case NoDaily => PenaltyOfRate(f.ac, bps, f.price, f.days, f.partial)
  }
}

function BatchSum(s: seq<FailIn>, defaultType: PenaltyType, i: int): real
  decreases |s| - i
{
  if i < 0 || i >= |s| then 0.0 else RowPenalty(s[i], defaultType) + BatchSum(s, defaultType, i + 1)
}

function BatchDetails(s: seq<FailIn>, defaultType: PenaltyType, i: int): seq<Detail>
  decreases |s| - i
{
  if i < 0 || i >= |s| then []
  else [Detail(s[i].ac, s[i].notional, s[i].price, s[i].days, s[i].partial,
               ResolveType(s[i].pt, defaultType), RowPenalty(s[i], defaultType))] +
       BatchDetails(s, defaultType, i + 1)
}

function IsWholeReal(v: real): bool
{
  v == (v.Floor as real)
}

function RecordError(ac: AssetClass, days: real, daysOk: bool, partial: real, price: real,
                     priceSupplied: bool, overnight: MaybeReal, basis: MaybeReal, daily: MaybeDaily): seq<char>
{
  var ce := CashError(ac, overnight, basis);
  if ce != "" then ce
  else if !daysOk || days < 1.0 || !IsWholeReal(days) then "CSDR_DAILY_PRICE_MISMATCH: Enter a positive whole number of chargeable business days."
  else if (!HasDaily(daily) || priceSupplied) && price < 0.0 then "CSDR_DAILY_PRICE_MISMATCH: Enter a finite, non-negative market value."
  else if HasDaily(daily) && ((|DailyList(daily)| as real) != days || !AllNonNeg(DailyList(daily))) then "CSDR_DAILY_PRICE_MISMATCH: daily_reference_prices must be an array of finite, non-negative numbers with exactly fail_days (an integer) entries, one per business day of the fail (Delegated Reg. 2017/389 Art 3(1))"
  else if HasDaily(daily) && partial != 0.0 && (partial < 0.0 || partial > 1.0) then "CSDR_DAILY_PRICE_MISMATCH: Enter 0 for the settled fraction when supplying daily values."
  else if HasDaily(daily) && partial != 0.0 then "CSDR_DAILY_PRICE_MISMATCH: Daily values already represent the unsettled amount. Clear the constant settled fraction when supplying daily values."
  else ""
}

function FailErrorOf(f: FailIn): seq<char>
{
  RecordError(f.ac, f.days, f.daysOk, f.partial, f.price, f.priceSupplied, f.overnight, f.basis, f.daily)
}

function FirstFailError(fs: seq<FailIn>, i: int): seq<char>
  decreases |fs| - i
{
  if i < 0 || i >= |fs| then ""
  else if FailErrorOf(fs[i]) != "" then FailErrorOf(fs[i])
  else FirstFailError(fs, i + 1)
}

function TotalError(ac: AssetClass, days: real, daysOk: bool, partial: real, price: real,
                    priceSupplied: bool, overnight: MaybeReal, basis: MaybeReal, daily: MaybeDaily,
                    openFails: seq<FailIn>): seq<char>
{
  var e := RecordError(ac, days, daysOk, partial, price, priceSupplied, overnight, basis, daily);
  if e != "" then e else FirstFailError(openFails, 0)
}

function WarningsOf(ac: AssetClass, pt: PenaltyType, days: real, versionMatches: bool, floored: bool): seq<seq<char>>
{
  (if !versionMatches then ["RATE_TABLE_VERSION_MISMATCH"] else []) +
  (if ac == ACIlliquid then ["ILLIQUID_INSTRUMENT_TIER"] else []) +
  (if floored then ["CASH_RATE_FLOORED_AT_ZERO"] else []) +
  (if days > 5.0 then ["LONG_DURATION_FAIL"] else []) +
  (if ResolveType(pt, PTSepf) == PTLmfp then ["LMFP_RECLAIM_REVIEW"] else [])
}

function RefRegulation(): seq<char>
{
  "CSDR Reg. (EU) 909/2014 Art 7; Commission Delegated Reg. (EU) 2017/389 Annex (penalty rates applicable to settlement fails)"
}

function RefRts(): seq<char>
{
  "Rates are the Annex of Delegated Reg. (EU) 2017/389, original text, https://eur-lex.europa.eu/legal-content/EN/TXT/HTML/?uri=CELEX:32017R0389"
}

function RefNote(): seq<char>
{
  "The 15 January 2020 corrigendum applies to Spanish recital 10 and Latvian Annex row 8. The Latvian correction aligns its wording with the existing zero floor; it does not change the English Annex rate table."
}

function NoteText(): seq<char>
{
  "Decision-support estimate, not a regulatory penalty notice. Applies the caller-selected Annex rate to the declared market-value basis and chargeable days. Check the CSD calendar, cut-off, unsettled amount and cash-rate convention."
}

lemma Clamp01Range(p: real)
  requires p >= 0.0
  ensures 0.0 <= Clamp01(p) <= 1.0
{
  if p > 1.0 {
    assert Clamp01(p) == 1.0;
  } else {
    assert Clamp01(p) == p;
  }
}

lemma RawEquityTierHasFullRate(ac: AssetClass)
  requires ac == ACEquity
  ensures RateBps(ac) == 1.0 && RawEquityRate(ac)
{
  if ac == ACEquity {
    assert RateBps(ac) == 1.0;
    assert RawEquityRate(ac);
  }
}

lemma ResolvedTypeIsValid(pt: PenaltyType, d: PenaltyType)
  requires d == PTSepf || d == PTLmfp
  ensures ResolveType(pt, d) == PTSepf || ResolveType(pt, d) == PTLmfp
{
  if pt == PTSepf {
    assert ResolveType(pt, d) == PTSepf;
  } else if pt == PTLmfp {
    assert ResolveType(pt, d) == PTLmfp;
  } else {
    assert ResolveType(pt, d) == d;
  }
}

lemma CashRateFromOvernight(p: real, b: real)
  requires p >= 0.0 && (b == 360.0 || b == 365.0)
  ensures ResolvedBps(ACCash, SomeReal(p), SomeReal(b)) == p * 100.0 / b
  ensures !CashFloored(ACCash, SomeReal(p))
{
  assert CashPctValue(SomeReal(p)) == p;
  assert CashBasisValue(SomeReal(b)) == b;
  assert CashBps(SomeReal(p), SomeReal(b)) == p * 100.0 / b;
}

lemma CashFloorAtZero(p: real, b: real)
  requires p < 0.0 && (b == 360.0 || b == 365.0)
  ensures ResolvedBps(ACCash, SomeReal(p), SomeReal(b)) == 0.0
  ensures CashFloored(ACCash, SomeReal(p))
{
  assert CashPctValue(SomeReal(p)) == p;
  assert CashBasisValue(SomeReal(b)) == b;
  assert CashBps(SomeReal(p), SomeReal(b)) == 0.0;
}

lemma DailySumTwoPrices(rate: real, a: real, b: real)
  ensures DailySum(rate, [a, b], 0) == rate * a + (rate * b + 0.0)
{
  assert [a, b][0] == a && [a, b][1] == b;
  assert DailySum(rate, [a, b], 0) == rate * a + DailySum(rate, [a, b], 1);
  assert DailySum(rate, [a, b], 1) == rate * b + DailySum(rate, [a, b], 2);
  assert DailySum(rate, [a, b], 2) == 0.0;
}

lemma DailyListClearsPartialCredit(price: real, partial: real, ps: seq<real>)
  ensures PartialCreditOf(price, partial, SomeDaily(ps)) == NoReal
{
}

lemma BatchDetailsLength(s: seq<FailIn>, d: PenaltyType, i: int)
  requires 0 <= i <= |s|
  ensures |BatchDetails(s, d, i)| == |s| - i
  decreases |s| - i
{
  if i < |s| {
    BatchDetailsLength(s, d, i + 1);
  }
}

lemma BatchDetailsRowFields(s: seq<FailIn>, d: PenaltyType, i: int, j: int)
  requires 0 <= i <= |s|
  requires 0 <= j < |s| - i
  requires j < |BatchDetails(s, d, i)|
  ensures BatchDetails(s, d, i)[j].penalty == RowPenalty(s[i + j], d)
  ensures BatchDetails(s, d, i)[j].days == s[i + j].days
  ensures BatchDetails(s, d, i)[j].price == s[i + j].price
  decreases |s| - i
{
  BatchDetailsLength(s, d, i);
  if j == 0 {
    assert BatchDetails(s, d, i)[0] == Detail(s[i].ac, s[i].notional, s[i].price, s[i].days, s[i].partial, ResolveType(s[i].pt, d), RowPenalty(s[i], d));
  } else {
    assert i < |s|;
    BatchDetailsLength(s, d, i + 1);
    BatchDetailsRowFields(s, d, i + 1, j - 1);
    assert BatchDetails(s, d, i)[j] == BatchDetails(s, d, i + 1)[j - 1];
    assert i + 1 + (j - 1) == i + j;
  }
}

lemma BatchDetailsAllFields(s: seq<FailIn>, d: PenaltyType)
  ensures |BatchDetails(s, d, 0)| == |s|
  ensures forall j :: 0 <= j < |s| ==> BatchDetails(s, d, 0)[j].penalty == RowPenalty(s[j], d)
  ensures forall j :: 0 <= j < |s| ==> BatchDetails(s, d, 0)[j].days == s[j].days
  ensures forall j :: 0 <= j < |s| ==> BatchDetails(s, d, 0)[j].price == s[j].price
{
  BatchDetailsLength(s, d, 0);
  forall j | 0 <= j < |s|
    ensures BatchDetails(s, d, 0)[j].penalty == RowPenalty(s[j], d)
    ensures BatchDetails(s, d, 0)[j].days == s[j].days
    ensures BatchDetails(s, d, 0)[j].price == s[j].price
  {
    BatchDetailsRowFields(s, d, 0, j);
    assert 0 + j == j;
  }
}

function RowsSum(rows: seq<Detail>): real
  decreases |rows|
{
  if |rows| == 0 then 0.0 else rows[0].penalty + RowsSum(rows[1..])
}

lemma RowsSumCons(h: Detail, tail: seq<Detail>)
  ensures RowsSum([h] + tail) == h.penalty + RowsSum(tail)
{
  assert ([h] + tail)[0] == h;
  assert ([h] + tail)[1..] == tail;
}

lemma BatchSumRowsSum(s: seq<FailIn>, d: PenaltyType, i: int)
  requires 0 <= i <= |s|
  ensures BatchSum(s, d, i) == RowsSum(BatchDetails(s, d, i))
  decreases |s| - i
{
  if i < |s| {
    BatchSumRowsSum(s, d, i + 1);
    RowsSumCons(Detail(s[i].ac, s[i].notional, s[i].price, s[i].days, s[i].partial, ResolveType(s[i].pt, d), RowPenalty(s[i], d)), BatchDetails(s, d, i + 1));
  }
}

lemma RateEquityIsOne()
  ensures RateBps(ACEquity) == 1.0
{
  assert RateBps(ACEquity) == 1.0;
}

lemma RateIlliquidIsHalf()
  ensures RateBps(ACIlliquid) == 0.5
{
  assert RateBps(ACIlliquid) == 0.5;
}

lemma RateSsaBondIsPoint1()
  ensures RateBps(ACSsa) == 0.1
{
  assert RateBps(ACSsa) == 0.1;
}

lemma RateNonSsaBondIsPoint2()
  ensures RateBps(ACNonSsa) == 0.2
{
  assert RateBps(ACNonSsa) == 0.2;
}

lemma RateEtfIsHalf()
  ensures RateBps(ACEtf) == 0.5
{
  assert RateBps(ACEtf) == 0.5;
}

lemma RateSmeGrowthEquityIsQuarter()
  ensures RateBps(ACSMEGrowthEquity) == 0.25
{
  assert RateBps(ACSMEGrowthEquity) == 0.25;
}

lemma RateSmeGrowthBondIsPoint15()
  ensures RateBps(ACSMEGrowthBond) == 0.15
{
  assert RateBps(ACSMEGrowthBond) == 0.15;
}

lemma RateOtherIsHalf()
  ensures RateBps(ACOther) == 0.5
{
  assert RateBps(ACOther) == 0.5;
}

lemma UnknownClassIsRefused(s: seq<char>)
  ensures RefusedAc(ACUnknown(s)) && RateBps(ACUnknown(s)) == 0.0
{
  assert RefusedAc(ACUnknown(s));
  assert RateBps(ACUnknown(s)) == 0.0;
}

lemma RefusedUnknownMakesIsRefused(ac: AssetClass, fs: seq<FailIn>)
  requires RefusedAc(ac)
  ensures IsRefused(ac, fs)
{
  assert IsRefused(ac, fs) == (RefusedAc(ac) || RefusedRows(fs));
}

method TwinCompute(
  ac: AssetClass, notional: real, price: real, days: real, partial: real,
  pt: PenaltyType, versionMatches: bool, openFails: seq<FailIn>,
  overnight: MaybeReal, basis: MaybeReal, daily: MaybeDaily,
  priceSupplied: bool, daysOk: bool
) returns (o: Out)
  ensures o.penalty_amount == MainPenalty(ac, price, days, partial, overnight, basis, daily) // R1
  ensures o.daily_rate_bps == ResolvedBps(ac, overnight, basis) // R2
  ensures o.asset_class == ac && o.fail_days == days && o.partial_settled_pct == partial && o.notional == notional && o.reference_price == price // R3
  ensures o.penalty_type == ResolveType(pt, PTSepf) // R3
  ensures o.partial_credit == PartialCreditOf(price, partial, daily) // R4
  ensures o.batch_total_exposure == (if |openFails| == 0 then o.penalty_amount else (((BatchSum(openFails, ResolveType(pt, PTSepf), 0) * 100.0 + 0.5).Floor as real) / 100.0)) // R5
  ensures o.batch_detail == (if |openFails| == 0 then NoDetails else SomeDetails(BatchDetails(openFails, ResolveType(pt, PTSepf), 0))) // R6
  ensures o.rate_table_version == "CSDR-DR-2017-389-ANNEX" // R8
  ensures o.warnings == WarningsOf(ac, pt, days, versionMatches, CashFloored(ac, overnight)) // R7
  ensures o.refused == IsRefused(ac, openFails) // R9
  ensures o.reference_regulation == RefRegulation() && o.reference_rts == RefRts() && o.reference_note == RefNote() // R10
  ensures o.note == NoteText() // R11
  ensures |openFails| <= 0 || (match o.batch_detail case SomeDetails(rows) => |rows| == |openFails| case NoDetails => false) // R12
  ensures |openFails| <= 0 || (match o.batch_detail case SomeDetails(rows) => (forall j :: 0 <= j < |rows| ==> rows[j].penalty == RowPenalty(openFails[j], ResolveType(pt, PTSepf))) case NoDetails => false) // R13
  ensures |openFails| <= 0 || (match o.batch_detail case SomeDetails(rows) => (forall j :: 0 <= j < |rows| ==> rows[j].days == openFails[j].days) case NoDetails => false) // R14
  ensures |openFails| <= 0 || (match o.batch_detail case SomeDetails(rows) => o.batch_total_exposure == (((RowsSum(rows) * 100.0 + 0.5).Floor as real) / 100.0) case NoDetails => false) // R15
  ensures |openFails| <= 0 || (match o.batch_detail case SomeDetails(rows) => (forall j :: 0 <= j < |rows| ==> rows[j].price == openFails[j].price) case NoDetails => false) // R16
  ensures HasDaily(daily) <==> IsNoReal(o.partial_credit) // R17
  ensures o.error_code == TotalError(ac, days, daysOk, partial, price, priceSupplied, overnight, basis, daily, openFails) // R18
{
  var defaultType := ResolveType(pt, PTSepf);
  BatchDetailsAllFields(openFails, defaultType);
  BatchSumRowsSum(openFails, defaultType, 0);
  var penalty := MainPenalty(ac, price, days, partial, overnight, basis, daily);
  var credit := PartialCreditOf(price, partial, daily);
  var total := if |openFails| == 0 then penalty else (((BatchSum(openFails, defaultType, 0) * 100.0 + 0.5).Floor as real) / 100.0);
  var detail := if |openFails| == 0 then NoDetails else SomeDetails(BatchDetails(openFails, defaultType, 0));
  var warnings := WarningsOf(ac, pt, days, versionMatches, CashFloored(ac, overnight));
  var refused := IsRefused(ac, openFails);
  var err := TotalError(ac, days, daysOk, partial, price, priceSupplied, overnight, basis, daily, openFails);
  o := Out(penalty, ResolvedBps(ac, overnight, basis), ac, days, partial, credit, notional, price,
           defaultType, total, detail, "CSDR-DR-2017-389-ANNEX", warnings,
           RefRegulation(), RefRts(), RefNote(), NoteText(), refused, err);
}

// Consumer: verbatim mirrors of all TwinCompute postconditions.
method TwinPostconditionConsumer(
  ac: AssetClass, notional: real, price: real, days: real, partial: real,
  pt: PenaltyType, versionMatches: bool, openFails: seq<FailIn>,
  overnight: MaybeReal, basis: MaybeReal, daily: MaybeDaily,
  priceSupplied: bool, daysOk: bool
)
{
  var o := TwinCompute(ac, notional, price, days, partial, pt, versionMatches, openFails, overnight, basis, daily, priceSupplied, daysOk);
  assert o.penalty_amount == MainPenalty(ac, price, days, partial, overnight, basis, daily); // R1
  assert o.daily_rate_bps == ResolvedBps(ac, overnight, basis); // R2
  assert o.asset_class == ac && o.fail_days == days && o.partial_settled_pct == partial && o.notional == notional && o.reference_price == price; // R3
  assert o.penalty_type == ResolveType(pt, PTSepf); // R3
  assert o.partial_credit == PartialCreditOf(price, partial, daily); // R4
  assert o.batch_total_exposure == (if |openFails| == 0 then o.penalty_amount else (((BatchSum(openFails, ResolveType(pt, PTSepf), 0) * 100.0 + 0.5).Floor as real) / 100.0)); // R5
  assert o.batch_detail == (if |openFails| == 0 then NoDetails else SomeDetails(BatchDetails(openFails, ResolveType(pt, PTSepf), 0))); // R6
  assert o.rate_table_version == "CSDR-DR-2017-389-ANNEX"; // R8
  assert o.warnings == WarningsOf(ac, pt, days, versionMatches, CashFloored(ac, overnight)); // R7
  assert o.refused == IsRefused(ac, openFails); // R9
  assert o.reference_regulation == RefRegulation() && o.reference_rts == RefRts() && o.reference_note == RefNote(); // R10
  assert o.note == NoteText(); // R11
  assert HasDaily(daily) <==> IsNoReal(o.partial_credit); // R17
  assert o.error_code == TotalError(ac, days, daysOk, partial, price, priceSupplied, overnight, basis, daily, openFails); // R18
}

// Additive raw-input repair. The declarations above this comment are the
// original model, edited only where the new kernel forces it: the rate table,
// the AssetClass and Flag datatypes, the version literal and the refused field.
// The raw layer below this comment is extended for the new kernel inputs:
// cash overnight rate / day-count basis, per-day reference price list and
// raw-string fail_days parsing.

datatype RawFail = RawFail(ac: MaybeText, notional: MaybeReal, price: MaybeReal,
                          days: MaybeText, partial: MaybeReal, pt: MaybeText,
                          overnight: MaybeReal, basis: MaybeReal, daily: MaybeDaily)

function TextOr(t: MaybeText, d: seq<char>): seq<char>
{
  match t {
    case SomeText(s) => s
    case NoText => d
  }
}

function RealOr(v: MaybeReal, d: real): real
{
  match v {
    case SomeReal(x) => x
    case NoReal => d
  }
}

function AssetClassOfText(s: seq<char>): AssetClass
{
  if s == "equity" then ACEquity
  else if s == "ssa_bond" then ACSsa
  else if s == "non_ssa_bond" then ACNonSsa
  else if s == "etf" then ACEtf
  else if s == "illiquid" then ACIlliquid
  else if s == "sme_growth_equity" then ACSMEGrowthEquity
  else if s == "sme_growth_bond" then ACSMEGrowthBond
  else if s == "other" then ACOther
  else if s == "cash" then ACCash
  else ACUnknown(s)
}

function PenaltyTypeOfText(s: seq<char>): PenaltyType
{
  if s == "sefp" then PTSepf else if s == "lmfp" then PTLmfp else PTOther
}

function VersionMatches(v: seq<char>): bool
{
  v == "CSDR-DR-2017-389-ANNEX"
}

function RawAc(acRaw: MaybeText): AssetClass
{
  AssetClassOfText(TextOr(acRaw, "equity"))
}

function RawNotional(n: MaybeReal): real
{
  RealOr(n, 0.0)
}

function RawPrice(p: MaybeReal, n: MaybeReal): real
{
  RealOr(p, RawNotional(n))
}

// Raw fail_days parsing (the kernel's parseDays): an exact positive safe
// integer, as a native number or as a decimal / scientific string.
datatype DaysParse = DaysOk(v: real) | DaysBad

function IsDigitChar(c: char): bool { '0' <= c && c <= '9' }

function DigitVal(c: char): int
{
  if c == '0' then 0
  else if c == '1' then 1
  else if c == '2' then 2
  else if c == '3' then 3
  else if c == '4' then 4
  else if c == '5' then 5
  else if c == '6' then 6
  else if c == '7' then 7
  else if c == '8' then 8
  else if c == '9' then 9
  else 0
}

function {:fuel 20} Pow10(n: int): int
  decreases n
{
  if n <= 0 then 1 else 10 * Pow10(n - 1)
}

function {:fuel 20} ValDigits(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0 else DigitVal(s[0]) * Pow10(|s| - 1) + ValDigits(s[1..])
}

function IsWsChar(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

function {:fuel 20} TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWsChar(s[0]) then TrimLeft(s[1..]) else s
}

function {:fuel 20} TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWsChar(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}

function {:fuel 20} ScanDigits(s: seq<char>, i: int, stop: int): int
  requires 0 <= i <= stop <= |s|
  ensures i <= ScanDigits(s, i, stop) <= stop
  decreases stop - i
{
  if i >= stop then i
  else if !IsDigitChar(s[i]) then i
  else ScanDigits(s, i + 1, stop)
}

function {:fuel 20} StripLeadingZeros(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && s[0] == '0' then StripLeadingZeros(s[1..]) else s
}

function {:fuel 20} AllZeros(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else s[0] == '0' && AllZeros(s[1..])
}

function {:fuel 20} RepeatZero(n: int): seq<char>
  decreases n
{
  if n <= 0 then [] else ['0'] + RepeatZero(n - 1)
}

function {:fuel 20} NumCheck(digits: seq<char>): DaysParse
{
  var v := ValDigits(digits);
  if v >= 1 && v <= 9007199254740991 then DaysOk(v as real) else DaysBad
}

function {:fuel 20} FinalizeDays(digitsAll: seq<char>, fracLen: int, expPart: int): DaysParse
{
  var exp := expPart - fracLen;
  var stripped := StripLeadingZeros(digitsAll);
  if exp > 400 || exp < -400 then DaysBad
  else if |stripped| == 0 then DaysBad
  else if exp < 0 then
    if |stripped| <= -exp then DaysBad
    else if !AllZeros(stripped[|stripped| + exp ..]) then DaysBad
    else NumCheck(stripped[0 .. |stripped| + exp])
  else if |stripped| + exp > 17 then DaysBad
  else NumCheck(stripped + RepeatZero(exp))
}

function {:fuel 20} ParseExpPart(s: seq<char>, d1: seq<char>, d2: seq<char>, j: int): DaysParse
  requires 0 <= j <= |s|
{
  if |d1| + |d2| == 0 then DaysBad
  else if j >= |s| then FinalizeDays(d1 + d2, |d2|, 0)
  else if s[j] == 'e' || s[j] == 'E' then
    var k := if j + 1 < |s| && (s[j + 1] == '+' || s[j + 1] == '-') then j + 2 else j + 1;
    var kk := ScanDigits(s, k, |s|);
    if kk == k || kk != |s| then DaysBad
    else
      var ev := ValDigits(s[k..kk]);
      var neg := j + 1 < |s| && s[j + 1] == '-';
      FinalizeDays(d1 + d2, |d2|, if neg then -ev else ev)
  else DaysBad
}

function {:fuel 20} ParseDaysFrom(s: seq<char>, i: int): DaysParse
  requires 0 <= i <= |s|
{
  var n := |s|;
  var k1 := ScanDigits(s, i, n);
  var d1 := s[i..k1];
  if k1 < n && s[k1] == '.' then
    var j := ScanDigits(s, k1 + 1, n);
    ParseExpPart(s, d1, s[k1 + 1..j], j)
  else
    ParseExpPart(s, d1, [], k1)
}

function {:fuel 20} ParseDaysText(raw: seq<char>): DaysParse
{
  var s := TrimRight(TrimLeft(raw));
  var n := |s|;
  if n > 0 && s[0] == '+' then
    ParseDaysFrom(s, 1)
  else
    ParseDaysFrom(s, 0)
}

function {:fuel 20} ParseDaysOf(t: MaybeText): DaysParse
{
  match t {
    case NoText => DaysOk(1.0)
    case SomeText(s) => ParseDaysText(s)
  }
}

function {:fuel 20} RawDays(t: MaybeText): real
{
  match ParseDaysOf(t) {
    case DaysOk(v) => v
    case DaysBad => 1.0
  }
}

function {:fuel 20} DaysOkOf(t: MaybeText): bool
{
  match ParseDaysOf(t) {
    case DaysOk(_) => true
    case DaysBad => false
  }
}

function RawPartial(p: MaybeReal): real
{
  RealOr(p, 0.0)
}

function RawPtCtor(p: MaybeText): PenaltyType
{
  PenaltyTypeOfText(TextOr(p, "sefp"))
}

function RawDefaultType(p: MaybeText): PenaltyType
{
  ResolveType(RawPtCtor(p), PTSepf)
}

function RawVersion(v: MaybeText): seq<char>
{
  TextOr(v, "CSDR-DR-2017-389-ANNEX")
}

function RawFailType(f: RawFail, defaultType: PenaltyType): PenaltyType
{
  match f.pt {
    case SomeText(s) => ResolveType(PenaltyTypeOfText(s), defaultType)
    case NoText => defaultType
  }
}

function RawFailToIn(f: RawFail, parentAc: seq<char>, defaultType: PenaltyType): FailIn
{
  FailIn(AssetClassOfText(TextOr(f.ac, parentAc)),
         RealOr(f.notional, 0.0),
         RealOr(f.price, RealOr(f.notional, 0.0)),
         RawDays(f.days),
         RealOr(f.partial, 0.0),
         RawFailType(f, defaultType),
         f.overnight,
         f.basis,
         f.daily,
         IsSomeReal(f.price),
         DaysOkOf(f.days))
}

function RawFailsToIns(s: seq<RawFail>, parentAc: seq<char>, defaultType: PenaltyType, i: int): seq<FailIn>
  decreases |s| - i
{
  if i < 0 || i >= |s| then []
  else [RawFailToIn(s[i], parentAc, defaultType)] + RawFailsToIns(s, parentAc, defaultType, i + 1)
}

function RawFails(fs: seq<RawFail>, acRaw: MaybeText, ptRaw: MaybeText): seq<FailIn>
{
  RawFailsToIns(fs, TextOr(acRaw, "equity"), RawDefaultType(ptRaw), 0)
}

method TwinComputeRaw(
  acRaw: MaybeText, notionalRaw: MaybeReal, priceRaw: MaybeReal,
  daysRaw: MaybeText, partialRaw: MaybeReal, ptRaw: MaybeText,
  versionRaw: MaybeText, rawFails: seq<RawFail>,
  overnightRaw: MaybeReal, basisRaw: MaybeReal, dailyRaw: MaybeDaily
) returns (o: Out)
  // SPEC R1
  ensures o.penalty_amount == MainPenalty(RawAc(acRaw), RawPrice(priceRaw, notionalRaw), RawDays(daysRaw), RawPartial(partialRaw), overnightRaw, basisRaw, dailyRaw)
  // SPEC R2
  ensures o.daily_rate_bps == ResolvedBps(RawAc(acRaw), overnightRaw, basisRaw)
  // SPEC R3
  ensures o.asset_class == RawAc(acRaw) && o.fail_days == RawDays(daysRaw) && o.partial_settled_pct == RawPartial(partialRaw) && o.notional == RawNotional(notionalRaw) && o.reference_price == RawPrice(priceRaw, notionalRaw)
  // SPEC R3
  ensures o.penalty_type == RawDefaultType(ptRaw)
  // SPEC R4
  ensures o.partial_credit == PartialCreditOf(RawPrice(priceRaw, notionalRaw), RawPartial(partialRaw), dailyRaw)
  // SPEC R5
  ensures o.batch_total_exposure == (if |rawFails| == 0 then o.penalty_amount else (((BatchSum(RawFails(rawFails, acRaw, ptRaw), RawDefaultType(ptRaw), 0) * 100.0 + 0.5).Floor as real) / 100.0))
  // SPEC R6
  ensures o.batch_detail == (if |rawFails| == 0 then NoDetails else SomeDetails(BatchDetails(RawFails(rawFails, acRaw, ptRaw), RawDefaultType(ptRaw), 0)))
  // SPEC R8
  ensures o.rate_table_version == "CSDR-DR-2017-389-ANNEX"
  // SPEC R7
  ensures o.warnings == WarningsOf(RawAc(acRaw), RawPtCtor(ptRaw), RawDays(daysRaw), VersionMatches(RawVersion(versionRaw)), CashFloored(RawAc(acRaw), overnightRaw))
  // SPEC R9
  ensures o.refused == IsRefused(RawAc(acRaw), RawFails(rawFails, acRaw, ptRaw))
  // SPEC R10
  ensures o.reference_regulation == RefRegulation() && o.reference_rts == RefRts() && o.reference_note == RefNote()
  // SPEC R11
  ensures o.note == NoteText()
  // SPEC R17
  ensures HasDaily(dailyRaw) <==> IsNoReal(o.partial_credit)
  // SPEC R18
  ensures o.error_code == TotalError(RawAc(acRaw), RawDays(daysRaw), DaysOkOf(daysRaw), RawPartial(partialRaw), RawPrice(priceRaw, notionalRaw), IsSomeReal(priceRaw), overnightRaw, basisRaw, dailyRaw, RawFails(rawFails, acRaw, ptRaw))
{
  var ac := RawAc(acRaw);
  var n := RawNotional(notionalRaw);
  var price := RawPrice(priceRaw, notionalRaw);
  var days := RawDays(daysRaw);
  var partial := RawPartial(partialRaw);
  var ptCtor := RawPtCtor(ptRaw);
  var vmatch := VersionMatches(RawVersion(versionRaw));
  var fails := RawFails(rawFails, acRaw, ptRaw);
  o := TwinCompute(ac, n, price, days, partial, ptCtor, vmatch, fails, overnightRaw, basisRaw, dailyRaw, IsSomeReal(priceRaw), DaysOkOf(daysRaw));
}

// Consumer: every TwinComputeRaw postcondition is load bearing.
method RawPostconditionConsumer(
  acRaw: MaybeText, notionalRaw: MaybeReal, priceRaw: MaybeReal,
  daysRaw: MaybeText, partialRaw: MaybeReal, ptRaw: MaybeText,
  versionRaw: MaybeText, rawFails: seq<RawFail>,
  overnightRaw: MaybeReal, basisRaw: MaybeReal, dailyRaw: MaybeDaily
)
{
  var o := TwinComputeRaw(acRaw, notionalRaw, priceRaw, daysRaw, partialRaw, ptRaw, versionRaw, rawFails, overnightRaw, basisRaw, dailyRaw);
  assert o.penalty_amount == MainPenalty(RawAc(acRaw), RawPrice(priceRaw, notionalRaw), RawDays(daysRaw), RawPartial(partialRaw), overnightRaw, basisRaw, dailyRaw);
  assert o.daily_rate_bps == ResolvedBps(RawAc(acRaw), overnightRaw, basisRaw);
  assert o.asset_class == RawAc(acRaw) && o.fail_days == RawDays(daysRaw) && o.partial_settled_pct == RawPartial(partialRaw) && o.notional == RawNotional(notionalRaw) && o.reference_price == RawPrice(priceRaw, notionalRaw);
  assert o.penalty_type == RawDefaultType(ptRaw);
  assert o.partial_credit == PartialCreditOf(RawPrice(priceRaw, notionalRaw), RawPartial(partialRaw), dailyRaw);
  assert o.batch_total_exposure == (if |rawFails| == 0 then o.penalty_amount else (((BatchSum(RawFails(rawFails, acRaw, ptRaw), RawDefaultType(ptRaw), 0) * 100.0 + 0.5).Floor as real) / 100.0));
  assert o.batch_detail == (if |rawFails| == 0 then NoDetails else SomeDetails(BatchDetails(RawFails(rawFails, acRaw, ptRaw), RawDefaultType(ptRaw), 0)));
  assert o.rate_table_version == "CSDR-DR-2017-389-ANNEX";
  assert o.warnings == WarningsOf(RawAc(acRaw), RawPtCtor(ptRaw), RawDays(daysRaw), VersionMatches(RawVersion(versionRaw)), CashFloored(RawAc(acRaw), overnightRaw));
  assert o.refused == IsRefused(RawAc(acRaw), RawFails(rawFails, acRaw, ptRaw));
  assert o.reference_regulation == RefRegulation() && o.reference_rts == RefRts() && o.reference_note == RefNote();
  assert o.note == NoteText();
  assert HasDaily(dailyRaw) <==> IsNoReal(o.partial_credit);
  assert o.error_code == TotalError(RawAc(acRaw), RawDays(daysRaw), DaysOkOf(daysRaw), RawPartial(partialRaw), RawPrice(priceRaw, notionalRaw), IsSomeReal(priceRaw), overnightRaw, basisRaw, dailyRaw, RawFails(rawFails, acRaw, ptRaw));
}

// ConcreteRawConsumer is split into one helper method per concrete scenario
// (one proof concern each). Every assertion of the original method is kept
// verbatim; the main method just calls the helpers in the original order.
method ConcreteRawCaseA()
{
  var a := TwinComputeRaw(NoText, NoReal, NoReal, NoText, NoReal, NoText, NoText, [], NoReal, NoReal, NoDaily);
  assert a.asset_class == ACEquity;
  assert a.daily_rate_bps == 1.0;
  assert a.penalty_amount == 0.0;
  assert a.fail_days == 1.0;
  assert a.batch_detail == NoDetails;
  assert a.warnings == [];
  assert a.note == NoteText();
  assert a.refused == false;
}

method ConcreteRawCaseB()
{
  var b := TwinComputeRaw(SomeText("equity"), SomeReal(1000.0), NoReal, SomeText("2"), SomeReal(0.1), SomeText("lmfp"), SomeText("CSDR-DR-2017-389-ANNEX"), [], NoReal, NoReal, NoDaily);
  assert b.reference_price == 1000.0;
  assert b.penalty_amount == 0.18;
  assert b.partial_credit == SomeReal(100.0);
  assert b.penalty_type == PTLmfp;
  assert b.warnings == ["LMFP_RECLAIM_REVIEW"];
  assert b.refused == false;
}

method ConcreteRawCaseC()
{
  var c := TwinComputeRaw(NoText, NoReal, NoReal, NoText, NoReal, NoText, SomeText("OLD"), [], NoReal, NoReal, NoDaily);
  assert c.warnings == ["RATE_TABLE_VERSION_MISMATCH"];
  assert c.refused == false;
}

method ConcreteRawCaseG()
{
  var g := TwinComputeRaw(SomeText("equity"), SomeReal(10000.0), NoReal, SomeText("1"), NoReal, SomeText("sefp"), SomeText("CSDR-DR-2017-389-ANNEX"), [], NoReal, NoReal, NoDaily);
  assert g.daily_rate_bps == 1.0;
  assert g.penalty_amount == 1.00;
}

method ConcreteRawCaseD()
{
  var d := TwinComputeRaw(SomeText("sme_growth_bond"), SomeReal(10000.0), NoReal, SomeText("1"), NoReal, SomeText("sefp"), SomeText("CSDR-DR-2017-389-ANNEX"), [], NoReal, NoReal, NoDaily);
  assert d.daily_rate_bps == 0.15;
  assert d.penalty_amount == 0.15;
  assert d.warnings == [];
  assert d.refused == false;
}

method ConcreteRawCaseH()
{
  var h := TwinComputeRaw(SomeText("illiquid"), SomeReal(10000.0), NoReal, SomeText("1"), NoReal, SomeText("sefp"), SomeText("CSDR-DR-2017-389-ANNEX"), [], NoReal, NoReal, NoDaily);
  assert h.daily_rate_bps == 0.5;
  assert h.penalty_amount == 0.50;
  assert h.warnings == ["ILLIQUID_INSTRUMENT_TIER"];
  assert h.refused == false;
}

method ConcreteRawCaseI()
{
  var i := TwinComputeRaw(SomeText("equity"), SomeReal(10000.0), NoReal, SomeText("6"), NoReal, SomeText("lmfp"), SomeText("CSDR-DR-2017-389-ANNEX"), [], NoReal, NoReal, NoDaily);
  assert i.daily_rate_bps == 1.0;
  assert i.penalty_amount == 6.00;
  assert i.warnings == ["LONG_DURATION_FAIL", "LMFP_RECLAIM_REVIEW"];
  assert i.refused == false;
}

method ConcreteRawCaseE()
{
  var e := TwinComputeRaw(SomeText("mystery_class"), NoReal, NoReal, NoText, NoReal, NoText, SomeText("CSDR-DR-2017-389-ANNEX"), [], NoReal, NoReal, NoDaily);
  assert e.refused;
  assert e.penalty_amount == 0.0;
  assert e.daily_rate_bps == 0.0;
  assert e.asset_class == ACUnknown("mystery_class");
  assert e.fail_days == 1.0;
  assert e.warnings == [];
}

method ConcreteRawCaseF()
{
  var rawF := [RawFail(SomeText("mystery_class"), SomeReal(500.0), NoReal, SomeText("1"), NoReal, NoText, NoReal, NoReal, NoDaily)];
  var fsF := RawFails(rawF, SomeText("equity"), SomeText("sefp"));
  assert |fsF| == 1;
  assert fsF[0].ac == ACUnknown("mystery_class");
  assert fsF[0].notional == 500.0 && fsF[0].price == 500.0 && fsF[0].days == 1.0;
  assert fsF[0].partial == 0.0 && fsF[0].pt == PTSepf;
  assert fsF[0].overnight == NoReal && fsF[0].basis == NoReal && fsF[0].daily == NoDaily;
  assert fsF[0].priceSupplied == false && fsF[0].daysOk == true;
  assert RateBps(ACUnknown("mystery_class")) == 0.0;
  assert RowPenalty(fsF[0], PTSepf) == 0.0;
  assert BatchSum(fsF, PTSepf, 0) == 0.0;
  var f := TwinComputeRaw(SomeText("equity"), SomeReal(1000.0), NoReal, SomeText("1"), NoReal, SomeText("sefp"), SomeText("CSDR-DR-2017-389-ANNEX"),
    rawF, NoReal, NoReal, NoDaily);
  assert f.refused;
  assert f.batch_total_exposure == 0.0;
}

method ConcreteRawCaseJ()
{
  var j := TwinComputeRaw(SomeText("cash"), SomeReal(1000000.0), SomeReal(1000000.0), SomeText("3"), NoReal, SomeText("sefp"), NoText, [], SomeReal(3.6), SomeReal(360.0), NoDaily);
  assert j.daily_rate_bps == 1.0;
  assert j.penalty_amount == 300.0;
  assert j.partial_credit == SomeReal(0.0);
  assert j.warnings == [];
  assert j.refused == false;
}

method ConcreteRawCaseL()
{
  var l := TwinComputeRaw(SomeText("cash"), SomeReal(1000000.0), SomeReal(1000000.0), SomeText("3"), NoReal, SomeText("sefp"), NoText, [], SomeReal(-0.5), SomeReal(360.0), NoDaily);
  assert l.daily_rate_bps == 0.0;
  assert l.penalty_amount == 0.0;
  assert l.warnings == ["CASH_RATE_FLOORED_AT_ZERO"];
  assert l.refused == false;
}

method ConcreteRawCaseK()
{
  var k := TwinComputeRaw(SomeText("equity"), NoReal, NoReal, SomeText("2"), NoReal, NoText, NoText, [], NoReal, NoReal, SomeDaily([49.0, 49.0]));
  assert k.daily_rate_bps == 1.0;
  assert k.penalty_amount == 0.01;
  assert k.partial_credit == NoReal;
  assert k.refused == false;
}

method ConcreteRawCaseM()
{
  var m := TwinComputeRaw(SomeText("equity"), SomeReal(50000.0), SomeReal(70000.0), SomeText("1e2"), NoReal, SomeText("sefp"), NoText, [], NoReal, NoReal, NoDaily);
  assert m.fail_days == 100.0;
  assert m.penalty_amount == 700.0;
  assert m.warnings == ["LONG_DURATION_FAIL"];
}

method ConcreteRawConsumer()
{
  ConcreteRawCaseA();
  ConcreteRawCaseB();
  ConcreteRawCaseC();
  ConcreteRawCaseG();
  ConcreteRawCaseD();
  ConcreteRawCaseH();
  ConcreteRawCaseI();
  ConcreteRawCaseE();
  ConcreteRawCaseF();
  ConcreteRawCaseJ();
  ConcreteRawCaseL();
  ConcreteRawCaseK();
  ConcreteRawCaseM();
}

// Full entry point: the whole body is the single call to TwinCompute.
method TwinComputeFull(
  ac: AssetClass, notional: real, price: real, days: real, partial: real,
  pt: PenaltyType, versionMatches: bool, openFails: seq<FailIn>,
  overnight: MaybeReal, basis: MaybeReal, daily: MaybeDaily,
  priceSupplied: bool, daysOk: bool
) returns (o: Out)
{
  o := TwinCompute(ac, notional, price, days, partial, pt, versionMatches, openFails, overnight, basis, daily, priceSupplied, daysOk);
}

// Consumer: every TwinCompute postcondition is asserted from the contract.
method AssertSpec()
{
  var ac := ACIlliquid;
  var notional := 1000000.0;
  var price := 1000000.0;
  var days := 6.0;
  var partial := 0.1;
  var pt := PTLmfp;
  var versionMatches := false;
  var openFails: seq<FailIn> := [FailIn(ACSsa, 0.0, 50000.0, 3.0, 0.0, PTSepf, NoReal, NoReal, NoDaily, true, true)];
  var overnight: MaybeReal := NoReal;
  var basis: MaybeReal := NoReal;
  var daily: MaybeDaily := NoDaily;
  var o := TwinCompute(ac, notional, price, days, partial, pt, versionMatches, openFails, overnight, basis, daily, true, true);
  assert o.penalty_amount == MainPenalty(ac, price, days, partial, overnight, basis, daily);
  assert o.daily_rate_bps == ResolvedBps(ac, overnight, basis);
  assert o.asset_class == ac && o.fail_days == days && o.partial_settled_pct == partial && o.notional == notional && o.reference_price == price;
  assert o.penalty_type == ResolveType(pt, PTSepf);
  assert o.partial_credit == PartialCreditOf(price, partial, daily);
  assert o.batch_total_exposure == (if |openFails| == 0 then o.penalty_amount else (((BatchSum(openFails, ResolveType(pt, PTSepf), 0) * 100.0 + 0.5).Floor as real) / 100.0));
  assert o.batch_detail == (if |openFails| == 0 then NoDetails else SomeDetails(BatchDetails(openFails, ResolveType(pt, PTSepf), 0)));
  assert o.rate_table_version == "CSDR-DR-2017-389-ANNEX";
  assert o.warnings == WarningsOf(ac, pt, days, versionMatches, CashFloored(ac, overnight));
  assert o.refused == IsRefused(ac, openFails);
  assert o.reference_regulation == RefRegulation() && o.reference_rts == RefRts() && o.reference_note == RefNote();
  assert o.note == NoteText();
  assert HasDaily(daily) <==> IsNoReal(o.partial_credit);
  assert o.error_code == TotalError(ac, days, true, partial, price, true, overnight, basis, daily, openFails);
  var d := TwinCompute(ACEquity, 0.0, 0.0, 1.0, 0.0, PTSepf, true, [], NoReal, NoReal, NoDaily, true, true);
  assert d.batch_detail == NoDetails;
  assert d.batch_total_exposure == d.penalty_amount;
  assert d.warnings == [];
  assert d.refused == false;
  assert d.partial_credit == SomeReal(0.0);
  assert PenaltyOf(ACSMEGrowthBond, 25000.0, 10.0, 0.5) == 1.87;
  assert PenaltyOf(ACSsa, 50000.0, 3.0, 0.0) == 1.50;
  assert |openFails| <= 0 || (match o.batch_detail case SomeDetails(rows) => |rows| == |openFails| case NoDetails => false);
  assert |openFails| <= 0 || (match o.batch_detail case SomeDetails(rows) => (forall j :: 0 <= j < |rows| ==> rows[j].penalty == RowPenalty(openFails[j], ResolveType(pt, PTSepf))) case NoDetails => false);
  assert |openFails| <= 0 || (match o.batch_detail case SomeDetails(rows) => (forall j :: 0 <= j < |rows| ==> rows[j].days == openFails[j].days) case NoDetails => false);
  assert |openFails| <= 0 || (match o.batch_detail case SomeDetails(rows) => o.batch_total_exposure == (((RowsSum(rows) * 100.0 + 0.5).Floor as real) / 100.0) case NoDetails => false);
  var c := TwinCompute(ACCash, 1000000.0, 1000000.0, 3.0, 0.0, PTSepf, true, [], SomeReal(3.6), SomeReal(360.0), NoDaily, true, true);
  assert c.daily_rate_bps == 1.0;
  assert c.penalty_amount == 300.0;
  assert c.warnings == [];
  var z := TwinCompute(ACEquity, 50000.0, 50000.0, 2.0, 0.0, PTSepf, true, [], NoReal, NoReal, SomeDaily([49.0, 49.0]), false, true);
  assert z.penalty_amount == 0.01;
  assert z.partial_credit == NoReal;
  assert z.fail_days == 2.0;
}

// Witness: every added TwinCompute postcondition is asserted for symbolic inputs.
method ContractWitness(
  ac: AssetClass, notional: real, price: real, days: real, partial: real,
  pt: PenaltyType, versionMatches: bool, openFails: seq<FailIn>,
  overnight: MaybeReal, basis: MaybeReal, daily: MaybeDaily,
  priceSupplied: bool, daysOk: bool
)
{
  var o := TwinCompute(ac, notional, price, days, partial, pt, versionMatches, openFails, overnight, basis, daily, priceSupplied, daysOk);
  assert o.penalty_amount == MainPenalty(ac, price, days, partial, overnight, basis, daily);
  assert o.daily_rate_bps == ResolvedBps(ac, overnight, basis);
  assert o.partial_credit == PartialCreditOf(price, partial, daily);
  assert o.warnings == WarningsOf(ac, pt, days, versionMatches, CashFloored(ac, overnight));
  assert HasDaily(daily) <==> IsNoReal(o.partial_credit);
  assert o.error_code == TotalError(ac, days, daysOk, partial, price, priceSupplied, overnight, basis, daily, openFails);
  assert |openFails| <= 0 || (match o.batch_detail case SomeDetails(rows) => |rows| == |openFails| case NoDetails => false);
  assert |openFails| <= 0 || (match o.batch_detail case SomeDetails(rows) => (forall j :: 0 <= j < |rows| ==> rows[j].penalty == RowPenalty(openFails[j], ResolveType(pt, PTSepf))) case NoDetails => false);
  assert |openFails| <= 0 || (match o.batch_detail case SomeDetails(rows) => (forall j :: 0 <= j < |rows| ==> rows[j].days == openFails[j].days) case NoDetails => false);
  assert |openFails| <= 0 || (match o.batch_detail case SomeDetails(rows) => o.batch_total_exposure == (((RowsSum(rows) * 100.0 + 0.5).Floor as real) / 100.0) case NoDetails => false);
  assert |openFails| <= 0 || (match o.batch_detail case SomeDetails(rows) => (forall j :: 0 <= j < |rows| ==> rows[j].price == openFails[j].price) case NoDetails => false);
}
