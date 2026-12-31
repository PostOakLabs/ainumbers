// Integer-only Dafny model of art-211-prediction-market-analyzer.
// Faithful port of compute(pp) in the current kernel (with venue fee regimes).
//
// Scaling convention (all inputs and outputs are exact integers):
//   *_6    = value * 1000000  (micro units, matches kernel round6)
//   *_Hp   = value * 1000000000000 (1e12, internal arithmetic)
//   *_Micro = value * 1000000 (published numeric outputs)
//
// The kernel uses JavaScript doubles; this model uses exact integer
// arithmetic with the same clamping and rounding rules:
//   Math.round(x) = floor(x + 1/2)
//   Math.ceil(x)  = -floor(-x)
//   round2/round4/round6 = Math.round(v * 100/10000/1000000) / scale
// and a fixed-point natural log for the binary log score.
// Exact integer arithmetic only; no floats, no real, no verification escapes.

const P: int := 1000000
const H: int := 1000000000000
const L: int := 1000000000000000
const HDiv100: int := 10000000000
const HDiv4: int := 100000000
const Ln2L: int := 693147180559945
const BinaryDisclaimer: string := "Not financial advice. For informational purposes only. Verify all fee schedules with the venue before trading."
const ScalarDisclaimer: string := "Not financial advice. For informational purposes only."

// ---- integer helpers ----

function AbsI(x: int): int {
  if x < 0 then -x else x
}

function MinI(a: int, b: int): int {
  if a < b then a else b
}

function MaxI(a: int, b: int): int {
  if a > b then a else b
}

function FloorDiv(a: int, b: int): int {
  if b <= 0 then 0
  else if a >= 0 then a / b
  else -((-a + b - 1) / b)
}

function CeilDiv(a: int, b: int): int {
  if b <= 0 then 0 else -FloorDiv(-a, b)
}

// JavaScript Math.round(n / d) for d > 0.
function RoundHalfUpDiv(n: int, d: int): int {
  if d <= 0 then 0 else FloorDiv(2 * n + d, 2 * d)
}

function ClampHp(lo: int, hi: int, x: int): int {
  if x < lo then lo else if x > hi then hi else x
}

// ---- output rounding ----

function Round6Micro(hp: int): int {
  RoundHalfUpDiv(hp, P)
}

function Round4Micro(hp: int): int {
  RoundHalfUpDiv(hp, HDiv4) * 100
}

// ---- integer formatting ----

function DigitChar(d: int): char {
  if d == 0 then '0'
  else if d == 1 then '1'
  else if d == 2 then '2'
  else if d == 3 then '3'
  else if d == 4 then '4'
  else if d == 5 then '5'
  else if d == 6 then '6'
  else if d == 7 then '7'
  else if d == 8 then '8'
  else '9'
}

function {:opaque} NatToString(n: int): string
  decreases if n > 0 then n else 0
{
  if n <= 0 then "0"
  else if n < 10 then [DigitChar(n)]
  else NatToString(n / 10) + [DigitChar(n % 10)]
}

// ---- fixed-point natural log (scale L = 1e15) ----

const LnTermsCount: int := 20

datatype LogReduce = LogReduce(x: int, k: int)

function {:opaque} ReduceLog(xL: int, k: int, steps: int): LogReduce
  decreases if steps > 0 then steps else 0
{
  if steps <= 0 then LogReduce(xL, k)
  else if xL >= 2 * L then ReduceLog(xL / 2, k + 1, steps - 1)
  else if xL < L then ReduceLog(xL * 2, k - 1, steps - 1)
  else LogReduce(xL, k)
}

function {:opaque} LnTerms(z2L: int, power: int, i: int, sumL: int): int
  decreases if i <= LnTermsCount + 1 then LnTermsCount + 1 - i else 0
{
  if i > LnTermsCount then sumL
  else
    var nextPower := RoundHalfUpDiv(power * z2L, L);
    var term := RoundHalfUpDiv(nextPower, 2 * i + 1);
    LnTerms(z2L, nextPower, i + 1, sumL + term)
}

// Natural log of pH / H (pH > 0), returned scaled by L.
function LogFixedL(pH: int): int {
  var x0 := pH * 1000;
  var r := ReduceLog(x0, 0, 64);
  var x := r.x;
  var zL := RoundHalfUpDiv((x - L) * L, x + L);
  var z2L := RoundHalfUpDiv(zL * zL, L);
  var sum := LnTerms(z2L, zL, 1, zL);
  2 * sum + r.k * Ln2L
}

// round6(ln(pH / H)) in micro units.
function LogScoreMicroOf(pH: int): int {
  RoundHalfUpDiv(LogFixedL(pH), 1000000000)
}

// ---- raw input bag ----

datatype TwinInput = TwinInput(
  isScalar: bool,
  venue: string,
  side: string,
  payoutPresent: bool,
  payout6: int,
  nPresent: bool,
  n6: int,
  bankrollPresent: bool,
  bankroll6: int,
  entryPresent: bool,
  entry6: int,
  noAskPresent: bool,
  noAsk6: int,
  won: bool,
  userProbPresent: bool,
  userProb6: int,
  forecastPresent: bool,
  forecast6: int,
  outcomePresent: bool,
  outcomeVal: int,
  strikePresent: bool,
  strike6: int,
  settlementPresent: bool,
  settlement6: int,
  unitValuePresent: bool,
  unitValue6: int,
  contractMinPresent: bool,
  contractMin6: int,
  contractMaxPresent: bool,
  contractMax6: int,
  feeUs: bool,
  marketCategory: string,
  asOf: string
)

function InputOf(
  isScalar: bool,
  venue: string,
  side: string,
  payoutPresent: bool, payout6: int,
  nPresent: bool, n6: int,
  bankrollPresent: bool, bankroll6: int,
  entryPresent: bool, entry6: int,
  noAskPresent: bool, noAsk6: int,
  won: bool,
  userProbPresent: bool, userProb6: int,
  forecastPresent: bool, forecast6: int,
  outcomePresent: bool, outcomeVal: int,
  strikePresent: bool, strike6: int,
  settlementPresent: bool, settlement6: int,
  unitValuePresent: bool, unitValue6: int,
  contractMinPresent: bool, contractMin6: int,
  contractMaxPresent: bool, contractMax6: int,
  feeUs: bool, marketCategory: string, asOf: string
): TwinInput {
  TwinInput(
    isScalar, venue, side,
    payoutPresent, payout6,
    nPresent, n6,
    bankrollPresent, bankroll6,
    entryPresent, entry6,
    noAskPresent, noAsk6,
    won,
    userProbPresent, userProb6,
    forecastPresent, forecast6,
    outcomePresent, outcomeVal,
    strikePresent, strike6,
    settlementPresent, settlement6,
    unitValuePresent, unitValue6,
    contractMinPresent, contractMin6,
    contractMaxPresent, contractMax6,
    feeUs, marketCategory, asOf
  )
}

// ---- shared effective inputs ----

function ModeOf(i: TwinInput): string {
  if i.isScalar then "scalar" else "binary"
}

function VenueOf(i: TwinInput): string {
  if i.venue == "" then "polymarket" else i.venue
}

function SideRawOf(i: TwinInput): string {
  if i.side == "" then "yes" else i.side
}

function SideOutOf(i: TwinInput): string {
  if i.isScalar then
    (if SideRawOf(i) == "long" then "long" else "short")
  else
    (if SideRawOf(i) == "no" then "no" else "yes")
}

function PayoutMicro(i: TwinInput): int {
  var raw := if i.payoutPresent then i.payout6 else P;
  if raw < 10000 then 10000 else raw
}

function NContracts(i: TwinInput): int {
  var r := if i.nPresent then RoundHalfUpDiv(i.n6, P) else 1;
  if r < 1 then 1 else r
}

function BankrollMicro(i: TwinInput): int {
  var raw := if i.bankrollPresent then i.bankroll6 else 1000 * P;
  if raw < P then P else raw
}

function DisclaimerOf(i: TwinInput): string {
  if i.isScalar then ScalarDisclaimer else BinaryDisclaimer
}

// ---- scalar mode ----

function StrikeHp(i: TwinInput): int {
  (if i.strikePresent then i.strike6 else 3500000) * P
}

function SettlementHp(i: TwinInput): int {
  (if i.settlementPresent then i.settlement6 else 4000000) * P
}

function UnitValueMicro(i: TwinInput): int {
  var raw := if i.unitValuePresent then i.unitValue6 else 200 * P;
  if raw < P then P else raw
}

function ContractMinHp(i: TwinInput): int {
  (if i.contractMinPresent then i.contractMin6 else 0) * P
}

function ContractMaxHp(i: TwinInput): int {
  (if i.contractMaxPresent then i.contractMax6 else 100 * P) * P
}

function ClampedSettlementHp(i: TwinInput): int {
  MaxI(ContractMinHp(i), MinI(ContractMaxHp(i), SettlementHp(i)))
}

function SettlementDeltaHp(i: TwinInput): int {
  ClampedSettlementHp(i) - StrikeHp(i)
}

function SettlementInRange(i: TwinInput): bool {
  SettlementHp(i) >= ContractMinHp(i) && SettlementHp(i) <= ContractMaxHp(i)
}

function ScalarSideSign(i: TwinInput): int {
  if SideRawOf(i) == "long" then 1 else -1
}

function ScalarPnlMicro(i: TwinInput): int {
  var num := ScalarSideSign(i) * SettlementDeltaHp(i) * (UnitValueMicro(i) * P) * NContracts(i);
  var cents := RoundHalfUpDiv(num * 100, H * H);
  cents * 10000
}

// ---- binary mode ----

function PayoutHp(i: TwinInput): int {
  PayoutMicro(i) * P
}

function EntryHp(i: TwinInput): int {
  var raw := (if i.entryPresent then i.entry6 else 500000) * P;
  var payout := PayoutHp(i);
  ClampHp(payout / 10000, (payout * 9999) / 10000, raw)
}

function EntryRatioHp(i: TwinInput): int {
  RoundHalfUpDiv(EntryHp(i) * H, PayoutHp(i))
}

// ---- fee regime helpers (current kernel: parabolic fees, category and date tables) ----

function LowerChar(c: char): char {
  var k := c as int;
  if 65 <= k && k <= 90 then ((k + 32) as char) else c
}

function LowerFrom(s: string, i: int, acc: string): string
  requires 0 <= i
  decreases |s| - i
{
  if i >= |s| then acc
  else LowerFrom(s, i + 1, acc + [LowerChar(s[i])])
}

function LowerAscii(s: string): string {
  LowerFrom(s, 0, "")
}

function IsKnownCategory(c: string): bool {
  c == "crypto" || c == "sports" || c == "finance" || c == "politics" || c == "economics" || c == "culture" || c == "weather" || c == "other" || c == "mentions" || c == "tech" || c == "geopolitics" || c == "combos"
}

function ResolvedCategory(i: TwinInput): string {
  if i.marketCategory == "" then "other"
  else if IsKnownCategory(i.marketCategory) then i.marketCategory
  else
    var low := LowerAscii(i.marketCategory);
    if IsKnownCategory(low) then low else "other"
}

function IsDigitChar(c: char): bool {
  '0' <= c && c <= '9'
}

function IsDateString(s: string): bool {
  if |s| != 10 then false
  else IsDigitChar(s[0]) && IsDigitChar(s[1]) && IsDigitChar(s[2]) && IsDigitChar(s[3]) && s[4] == '-' && IsDigitChar(s[5]) && IsDigitChar(s[6]) && s[7] == '-' && IsDigitChar(s[8]) && IsDigitChar(s[9])
}

function AsOfString(i: TwinInput): string {
  if IsDateString(i.asOf) then i.asOf else "2026-10-30"
}

function GeDateLoop(a: string, b: string, k: int): bool
  requires 0 <= k
  decreases if k < |a| then |a| - k else 0
{
  if k >= |a| then true
  else if k >= |b| then false
  else if a[k] > b[k] then true
  else if a[k] < b[k] then false
  else GeDateLoop(a, b, k + 1)
}

function DateAtLeast(a: string, b: string): bool {
  GeDateLoop(a, b, 0)
}

function UsThetaNum(i: TwinInput): int {
  var d := AsOfString(i);
  if DateAtLeast(d, "2026-09-17") then 695
  else if DateAtLeast(d, "2026-07-01") then 6
  else 5
}

function UsThetaDen(i: TwinInput): int {
  var d := AsOfString(i);
  if DateAtLeast(d, "2026-09-17") then 10000
  else if DateAtLeast(d, "2026-07-01") then 100
  else 100
}

function UsThetaLabel(i: TwinInput): string {
  var d := AsOfString(i);
  if DateAtLeast(d, "2026-09-17") then "0.0695"
  else if DateAtLeast(d, "2026-07-01") then "0.06"
  else "0.05"
}

function GlobalThetaNum(i: TwinInput): int {
  var c := ResolvedCategory(i);
  if c == "crypto" then 7
  else if c == "finance" || c == "politics" || c == "mentions" || c == "tech" then 4
  else if c == "geopolitics" then 0
  else 5
}

function GlobalThetaDen(i: TwinInput): int {
  if ResolvedCategory(i) == "geopolitics" then 1 else 100
}

function GlobalThetaLabel(i: TwinInput): string {
  var num := GlobalThetaNum(i);
  if num == 0 then "0" else if num == 7 then "0.07" else if num == 4 then "0.04" else "0.05"
}

function FeeRegimeOf(i: TwinInput): string {
  var v := VenueOf(i);
  if v == "kalshi" then "kalshi"
  else if v == "polymarket" then (if i.feeUs then "polymarket_us" else "polymarket_global")
  else if v == "cme_event" then "cme_event_flat"
  else if v == "robinhood" then "robinhood_flat"
  else "not_modelled"
}

function FeeRoundingOf(i: TwinInput): string {
  var v := VenueOf(i);
  if v == "kalshi" then "ceil_cent"
  else if v == "polymarket" then (if i.feeUs then "half_up_micro_usd_unstated_in_filing" else "truncate_5dp")
  else "none"
}

function FeeThetaPresent(i: TwinInput): bool {
  var v := VenueOf(i);
  v == "kalshi" || v == "polymarket"
}

function FeeThetaOf(i: TwinInput): string {
  var v := VenueOf(i);
  if v == "kalshi" then "0.07"
  else if v == "polymarket" then (if i.feeUs then UsThetaLabel(i) else GlobalThetaLabel(i))
  else ""
}

function FeeMarketCategoryPresent(i: TwinInput): bool {
  VenueOf(i) == "polymarket" && !i.feeUs
}

function FeeMarketCategoryOf(i: TwinInput): string {
  if FeeMarketCategoryPresent(i) then ResolvedCategory(i) else ""
}

function FeeAsOfPresent(i: TwinInput): bool {
  VenueOf(i) == "polymarket" && i.feeUs
}

function FeeAsOfOf(i: TwinInput): string {
  if FeeAsOfPresent(i) then AsOfString(i) else ""
}

function FeePriceMicro(i: TwinInput): int {
  ClampHp(1000, 999000, RoundHalfUpDiv(EntryHp(i) * P, PayoutHp(i)))
}

function VenueFeeMicro(i: TwinInput): int {
  var v := VenueOf(i);
  var n := NContracts(i);
  var pu := FeePriceMicro(i);
  if v == "kalshi" then
    CeilDiv(7 * n * pu * (P - pu), P * P) * 10000
  else if v == "polymarket" then
    if i.feeUs then
      RoundHalfUpDiv(UsThetaNum(i) * n * pu * (P - pu), UsThetaDen(i) * P)
    else
      FloorDiv(GlobalThetaNum(i) * n * pu * (P - pu), GlobalThetaDen(i) * 10000000) * 10
  else if v == "cme_event" then 500000 * n
  else if v == "robinhood" then 100000 * n
  else 0
}

function IsYesSide(i: TwinInput): bool {
  SideRawOf(i) != "no"
}

function HoldingWon(i: TwinInput): bool {
  if IsYesSide(i) then i.won else !i.won
}

function BinaryPnlMicro(i: TwinInput): int {
  var recv := if HoldingWon(i) then PayoutHp(i) else 0;
  var num := NContracts(i) * (recv - EntryHp(i)) - VenueFeeMicro(i) * P;
  var cents := RoundHalfUpDiv(num, HDiv100);
  cents * 10000
}

function PnlMicro(i: TwinInput): int {
  if i.isScalar then ScalarPnlMicro(i) else BinaryPnlMicro(i)
}

function {:opaque} ImpliedProbabilityMicro(i: TwinInput): int {
  Round4Micro(EntryRatioHp(i))
}

function {:opaque} BreakEvenProbabilityMicro(i: TwinInput): int {
  var n := NContracts(i);
  var num := (EntryHp(i) * n + VenueFeeMicro(i) * P) * H;
  var den := n * PayoutHp(i);
  Round4Micro(RoundHalfUpDiv(num, den))
}

function {:opaque} NoVigFairValueMicro(i: TwinInput): int {
  if i.noAskPresent then
    var payout := PayoutHp(i);
    var noAsk := ClampHp(payout / 10000, (payout * 9999) / 10000, i.noAsk6 * P);
    var total := EntryHp(i) + noAsk;
    if total > 0 then Round4Micro(RoundHalfUpDiv(EntryHp(i) * H, total))
    else ImpliedProbabilityMicro(i)
  else
    ImpliedProbabilityMicro(i)
}

function {:opaque} OddsDecimalMicro(i: TwinInput): int {
  Round4Micro(RoundHalfUpDiv(PayoutHp(i) * H, EntryHp(i)))
}

function {:opaque} OddsAmerican(i: TwinInput): int {
  var od := OddsDecimalMicro(i);
  if od >= 2 * P then RoundHalfUpDiv(od - P, 10000)
  else if od > P then RoundHalfUpDiv(-100000000, od - P)
  else -9999
}

datatype FracSearch = FracSearch(bestNum: int, bestDen: int, errNum: int, errDen: int)

function {:opaque} FracLoop(fMicro: int, d: int, st: FracSearch): FracSearch
  decreases if d <= 100 then 100 - d else 0
{
  if d > 99 then st
  else
    var n2 := RoundHalfUpDiv(fMicro * d, P);
    if n2 > 0 then
      var eNum := AbsI(fMicro * d - n2 * P);
      var eDen := P * d;
      if eNum * st.errDen < st.errNum * eDen then
        FracLoop(fMicro, d + 1, FracSearch(n2, d, eNum, eDen))
      else FracLoop(fMicro, d + 1, st)
    else FracLoop(fMicro, d + 1, st)
}

function {:opaque} GcdSteps(a: int, b: int, fuel: int): int
  decreases if fuel > 0 then fuel else 0
{
  if a < 0 || b < 0 then 0
  else if b == 0 then a
  else if fuel <= 0 then 1
  else GcdSteps(b, a % b, fuel - 1)
}

function Gcd(a: int, b: int): int {
  GcdSteps(a, b, 128)
}

function {:opaque} OddsFractional(i: TwinInput): string {
  var fMicro := OddsDecimalMicro(i) - P;
  if fMicro <= 0 then "N/A"
  else
    var st := FracSearch(1, 1, AbsI(fMicro - P), P);
    var res := FracLoop(fMicro, 1, st);
    var g := Gcd(res.bestNum, res.bestDen);
    if g <= 0 then "N/A"
    else NatToString(res.bestNum / g) + "/" + NatToString(res.bestDen / g)
}

function UserProbHp(i: TwinInput): int {
  ClampHp(100000000, 999900000000, i.userProb6 * P)
}

function WinPnlHp(i: TwinInput): int {
  NContracts(i) * (PayoutHp(i) - EntryHp(i)) - VenueFeeMicro(i) * P
}

function LosePnlHp(i: TwinInput): int {
  -(NContracts(i) * EntryHp(i)) - VenueFeeMicro(i) * P
}

function {:opaque} ExpectedValueMicro(i: TwinInput): int {
  if !i.userProbPresent then 0
  else
    var uH := UserProbHp(i);
    var num := uH * WinPnlHp(i) + (H - uH) * LosePnlHp(i);
    RoundHalfUpDiv(num * 10000, H * H) * 100
}

function {:opaque} KellyFractionMicro(i: TwinInput): int {
  if !i.userProbPresent then 0
  else
    var uH := UserProbHp(i);
    var diff := PayoutHp(i) - EntryHp(i);
    if diff <= 0 then 0
    else
      var bH := RoundHalfUpDiv(diff * H, EntryHp(i));
      if bH <= 0 then 0
      else
        var kfH := RoundHalfUpDiv(uH * bH - (H - uH) * H, bH);
        if kfH <= 0 then 0 else Round4Micro(kfH)
}

function {:opaque} HalfKellyStakeMicro(i: TwinInput): int {
  if !i.userProbPresent then 0
  else
    var kMicro := KellyFractionMicro(i);
    var bank := BankrollMicro(i);
    var cents := RoundHalfUpDiv(kMicro * bank * 100, 2 * P * P);
    cents * 10000
}

function ScoresPresent(i: TwinInput): bool {
  i.forecastPresent && i.outcomePresent
}

function ForecastHp(i: TwinInput): int {
  ClampHp(100000000, 999900000000, i.forecast6 * P)
}

function OutcomeVal(i: TwinInput): int {
  if i.outcomeVal == 1 then 1 else 0
}

function {:opaque} BrierScoreMicro(i: TwinInput): int {
  if !ScoresPresent(i) then 0
  else
    var diff := ForecastHp(i) - OutcomeVal(i) * H;
    RoundHalfUpDiv(diff * diff * P, H * H)
}

function {:opaque} LogScoreMicro(i: TwinInput): int {
  if !ScoresPresent(i) then 0
  else
    var fH := ForecastHp(i);
    var pH := if OutcomeVal(i) == 1 then fH else H - fH;
    LogScoreMicroOf(pH)
}

// ---- compliance flags (modeled, not emitted by the twin driver) ----

function ComplianceFlags(i: TwinInput): seq<string> {
  if i.isScalar then
    var f1 := if !SettlementInRange(i) then ["OUT_OF_RANGE"] else [];
    var f2 := if ScalarPnlMicro(i) < 0 then ["NEGATIVE_PNL"] else [];
    f1 + f2
  else
    var implied := ImpliedProbabilityMicro(i);
    var f1 := if implied < 50000 || implied > 950000 then ["EXTREME_PROBABILITY"] else [];
    var f2 := if EntryHp(i) <= 0 || EntryHp(i) >= PayoutHp(i) then ["INVALID_PRICE"] else [];
    var f3 := if !i.won then ["POSITION_EXPIRED_LOSS"] else [];
    var f4 := if FeeRegimeOf(i) == "not_modelled" then ["FEE_NOT_MODELLED"] else [];
    var f5 := if i.userProbPresent && KellyFractionMicro(i) == 0 then ["NEGATIVE_EDGE"] else [];
    f1 + f2 + f3 + f4 + f5
}

// ---- payload datatypes ----

datatype TwinPayload = TwinPayload(
  mode: string,
  venue: string,
  side: string,
  nContracts: int,
  pnlMicro: int,
  disclaimer: string,
  entryPriceMicro: int,
  payoutMicro: int,
  won: int,
  feePaidMicro: int,
  impliedProbabilityMicro: int,
  breakEvenProbabilityMicro: int,
  noVigFairValueMicro: int,
  probMetricsPresent: bool,
  expectedValueMicro: int,
  kellyFractionMicro: int,
  halfKellyStakeMicro: int,
  oddsDecimalMicro: int,
  oddsAmerican: int,
  oddsFractional: string,
  forecastScoresPresent: bool,
  brierScoreMicro: int,
  logScoreMicro: int,
  strikeMicro: int,
  settlementValueMicro: int,
  settlementClampedMicro: int,
  settlementDeltaMicro: int,
  unitValueMicro: int,
  settlementInRange: bool,
  feeRegime: string,
  feeThetaPresent: bool,
  feeTheta: string,
  feeRounding: string,
  feeMarketCategoryPresent: bool,
  feeMarketCategory: string,
  feeAsOfPresent: bool,
  feeAsOf: string
)

datatype TwinFull = TwinFull(
  payload: TwinPayload,
  complianceFlags: seq<string>
)

// ---- TwinCompute: published contract, tight branch ensures ----

method TwinCompute(i: TwinInput) returns (result: TwinPayload)
  ensures result.mode == ModeOf(i) && result.venue == VenueOf(i)
  ensures result.side == SideOutOf(i)
  ensures result.nContracts == NContracts(i) && result.nContracts >= 1
  ensures (if i.isScalar then result.pnlMicro == ScalarPnlMicro(i) else result.pnlMicro == BinaryPnlMicro(i))
  ensures result.disclaimer == DisclaimerOf(i)
  ensures (if i.isScalar then result.entryPriceMicro == 0 else result.entryPriceMicro == Round6Micro(EntryHp(i)))
  ensures (if i.isScalar then result.payoutMicro == 0 else result.payoutMicro == PayoutMicro(i) && result.payoutMicro >= 10000)
  ensures (if i.isScalar then result.won == 0 && result.feePaidMicro == 0 else result.won == (if i.won then 1 else 0) && result.feePaidMicro == VenueFeeMicro(i))
  ensures (if i.isScalar then result.feeRegime == "" && result.feeThetaPresent == false && result.feeTheta == "" && result.feeRounding == "" && result.feeMarketCategoryPresent == false && result.feeMarketCategory == "" && result.feeAsOfPresent == false && result.feeAsOf == "" else result.feeRegime == FeeRegimeOf(i) && result.feeThetaPresent == FeeThetaPresent(i) && result.feeTheta == FeeThetaOf(i) && result.feeRounding == FeeRoundingOf(i) && result.feeMarketCategoryPresent == FeeMarketCategoryPresent(i) && result.feeMarketCategory == FeeMarketCategoryOf(i) && result.feeAsOfPresent == FeeAsOfPresent(i) && result.feeAsOf == FeeAsOfOf(i))
  ensures (if i.isScalar then result.impliedProbabilityMicro == 0 && result.breakEvenProbabilityMicro == 0 && result.noVigFairValueMicro == 0 else result.impliedProbabilityMicro == ImpliedProbabilityMicro(i) && result.breakEvenProbabilityMicro == BreakEvenProbabilityMicro(i) && result.noVigFairValueMicro == NoVigFairValueMicro(i))
  ensures (if i.isScalar then result.expectedValueMicro == 0 && result.kellyFractionMicro == 0 && result.halfKellyStakeMicro == 0 && result.probMetricsPresent == false else result.expectedValueMicro == ExpectedValueMicro(i) && result.kellyFractionMicro == KellyFractionMicro(i) && result.halfKellyStakeMicro == HalfKellyStakeMicro(i) && result.probMetricsPresent == i.userProbPresent)
  ensures (if i.isScalar then result.oddsDecimalMicro == 0 && result.oddsAmerican == 0 && result.oddsFractional == "" else result.oddsDecimalMicro == OddsDecimalMicro(i) && result.oddsAmerican == OddsAmerican(i) && result.oddsFractional == OddsFractional(i))
  ensures (if i.isScalar then result.brierScoreMicro == 0 && result.logScoreMicro == 0 && result.forecastScoresPresent == false else result.brierScoreMicro == BrierScoreMicro(i) && result.logScoreMicro == LogScoreMicro(i) && result.forecastScoresPresent == ScoresPresent(i))
  ensures (if i.isScalar then result.strikeMicro == Round6Micro(StrikeHp(i)) && result.settlementValueMicro == Round6Micro(SettlementHp(i)) else result.strikeMicro == 0 && result.settlementValueMicro == 0)
  ensures (if i.isScalar then result.settlementClampedMicro == Round6Micro(ClampedSettlementHp(i)) && result.settlementDeltaMicro == Round6Micro(SettlementDeltaHp(i)) else result.settlementClampedMicro == 0 && result.settlementDeltaMicro == 0)
  ensures (if i.isScalar then result.unitValueMicro == UnitValueMicro(i) && result.unitValueMicro >= P && result.settlementInRange == SettlementInRange(i) else result.unitValueMicro == 0 && result.settlementInRange == false)
{
  if i.isScalar {
    result := TwinPayload(
      mode := ModeOf(i),
      venue := VenueOf(i),
      side := SideOutOf(i),
      nContracts := NContracts(i),
      pnlMicro := ScalarPnlMicro(i),
      disclaimer := ScalarDisclaimer,
      entryPriceMicro := 0,
      payoutMicro := 0,
      won := 0,
      feePaidMicro := 0,
      impliedProbabilityMicro := 0,
      breakEvenProbabilityMicro := 0,
      noVigFairValueMicro := 0,
      probMetricsPresent := false,
      expectedValueMicro := 0,
      kellyFractionMicro := 0,
      halfKellyStakeMicro := 0,
      oddsDecimalMicro := 0,
      oddsAmerican := 0,
      oddsFractional := "",
      forecastScoresPresent := false,
      brierScoreMicro := 0,
      logScoreMicro := 0,
      strikeMicro := Round6Micro(StrikeHp(i)),
      settlementValueMicro := Round6Micro(SettlementHp(i)),
      settlementClampedMicro := Round6Micro(ClampedSettlementHp(i)),
      settlementDeltaMicro := Round6Micro(SettlementDeltaHp(i)),
      unitValueMicro := UnitValueMicro(i),
      settlementInRange := SettlementInRange(i),
      feeRegime := "",
      feeThetaPresent := false,
      feeTheta := "",
      feeRounding := "",
      feeMarketCategoryPresent := false,
      feeMarketCategory := "",
      feeAsOfPresent := false,
      feeAsOf := ""
    );
  } else {
    result := TwinPayload(
      mode := ModeOf(i),
      venue := VenueOf(i),
      side := SideOutOf(i),
      nContracts := NContracts(i),
      pnlMicro := BinaryPnlMicro(i),
      disclaimer := BinaryDisclaimer,
      entryPriceMicro := Round6Micro(EntryHp(i)),
      payoutMicro := PayoutMicro(i),
      won := (if i.won then 1 else 0),
      feePaidMicro := VenueFeeMicro(i),
      impliedProbabilityMicro := ImpliedProbabilityMicro(i),
      breakEvenProbabilityMicro := BreakEvenProbabilityMicro(i),
      noVigFairValueMicro := NoVigFairValueMicro(i),
      probMetricsPresent := i.userProbPresent,
      expectedValueMicro := ExpectedValueMicro(i),
      kellyFractionMicro := KellyFractionMicro(i),
      halfKellyStakeMicro := HalfKellyStakeMicro(i),
      oddsDecimalMicro := OddsDecimalMicro(i),
      oddsAmerican := OddsAmerican(i),
      oddsFractional := OddsFractional(i),
      forecastScoresPresent := ScoresPresent(i),
      brierScoreMicro := BrierScoreMicro(i),
      logScoreMicro := LogScoreMicro(i),
      strikeMicro := 0,
      settlementValueMicro := 0,
      settlementClampedMicro := 0,
      settlementDeltaMicro := 0,
      unitValueMicro := 0,
      settlementInRange := false,
      feeRegime := FeeRegimeOf(i),
      feeThetaPresent := FeeThetaPresent(i),
      feeTheta := FeeThetaOf(i),
      feeRounding := FeeRoundingOf(i),
      feeMarketCategoryPresent := FeeMarketCategoryPresent(i),
      feeMarketCategory := FeeMarketCategoryOf(i),
      feeAsOfPresent := FeeAsOfPresent(i),
      feeAsOf := FeeAsOfOf(i)
    );
  }
}

// ---- TwinComputeFull: driver entry point, delegates payload to TwinCompute ----

method TwinComputeFull(
  isScalar: bool,
  venue: string,
  side: string,
  payoutPresent: bool, payout6: int,
  nPresent: bool, n6: int,
  bankrollPresent: bool, bankroll6: int,
  entryPresent: bool, entry6: int,
  noAskPresent: bool, noAsk6: int,
  won: bool,
  userProbPresent: bool, userProb6: int,
  forecastPresent: bool, forecast6: int,
  outcomePresent: bool, outcomeVal: int,
  strikePresent: bool, strike6: int,
  settlementPresent: bool, settlement6: int,
  unitValuePresent: bool, unitValue6: int,
  contractMinPresent: bool, contractMin6: int,
  contractMaxPresent: bool, contractMax6: int,
  feeUs: bool, marketCategory: string, asOf: string
) returns (result: TwinFull)
  ensures var i := InputOf(isScalar, venue, side, payoutPresent, payout6, nPresent, n6, bankrollPresent, bankroll6, entryPresent, entry6, noAskPresent, noAsk6, won, userProbPresent, userProb6, forecastPresent, forecast6, outcomePresent, outcomeVal, strikePresent, strike6, settlementPresent, settlement6, unitValuePresent, unitValue6, contractMinPresent, contractMin6, contractMaxPresent, contractMax6, feeUs, marketCategory, asOf); result.complianceFlags == ComplianceFlags(i)
{
  var i := InputOf(
    isScalar, venue, side,
    payoutPresent, payout6,
    nPresent, n6,
    bankrollPresent, bankroll6,
    entryPresent, entry6,
    noAskPresent, noAsk6,
    won,
    userProbPresent, userProb6,
    forecastPresent, forecast6,
    outcomePresent, outcomeVal,
    strikePresent, strike6,
    settlementPresent, settlement6,
    unitValuePresent, unitValue6,
    contractMinPresent, contractMin6,
    contractMaxPresent, contractMax6,
    feeUs, marketCategory, asOf
  );
  var payload := TwinCompute(i);
  result := TwinFull(payload, ComplianceFlags(i));
}

// ---- AssertSpec consumer: strictly requires every TwinCompute clause and branch ----

// ---- AssertSpec consumer: strictly requires every TwinCompute clause and branch ----
// Each AssertSpec* method verifies one contract clause in its own small VC, so a
// dropped or weakened clause produces an assertion error instead of a timeout.

method AssertSpec(
  isScalar: bool,
  venue: string,
  side: string,
  payoutPresent: bool, payout6: int,
  nPresent: bool, n6: int,
  bankrollPresent: bool, bankroll6: int,
  entryPresent: bool, entry6: int,
  noAskPresent: bool, noAsk6: int,
  won: bool,
  userProbPresent: bool, userProb6: int,
  forecastPresent: bool, forecast6: int,
  outcomePresent: bool, outcomeVal: int,
  strikePresent: bool, strike6: int,
  settlementPresent: bool, settlement6: int,
  unitValuePresent: bool, unitValue6: int,
  contractMinPresent: bool, contractMin6: int,
  contractMaxPresent: bool, contractMax6: int,
  feeUs: bool, marketCategory: string, asOf: string
)
{
  var i := InputOf(
    isScalar, venue, side,
    payoutPresent, payout6,
    nPresent, n6,
    bankrollPresent, bankroll6,
    entryPresent, entry6,
    noAskPresent, noAsk6,
    won,
    userProbPresent, userProb6,
    forecastPresent, forecast6,
    outcomePresent, outcomeVal,
    strikePresent, strike6,
    settlementPresent, settlement6,
    unitValuePresent, unitValue6,
    contractMinPresent, contractMin6,
    contractMaxPresent, contractMax6,
    feeUs, marketCategory, asOf
  );
  var result := TwinCompute(i);
  assert result.mode == ModeOf(i) && result.venue == VenueOf(i);
  AssertSpecSide(i);
  AssertSpecNContracts(i);
  AssertSpecPnlMicro(i);
  AssertSpecDisclaimer(i);
  AssertSpecEntryPriceMicro(i);
  AssertSpecPayoutMicro(i);
  AssertSpecWonFee(i);
  AssertSpecFeeInfo(i);
  AssertSpecProbabilityMetrics(i);
  AssertSpecUserProbMetrics(i);
  AssertSpecOdds(i);
  AssertSpecScores(i);
  AssertSpecScalarLevels(i);
  AssertSpecScalarDeltas(i);
  AssertSpecUnitValueInRange(i);

  var full := TwinComputeFull(
    isScalar, venue, side,
    payoutPresent, payout6,
    nPresent, n6,
    bankrollPresent, bankroll6,
    entryPresent, entry6,
    noAskPresent, noAsk6,
    won,
    userProbPresent, userProb6,
    forecastPresent, forecast6,
    outcomePresent, outcomeVal,
    strikePresent, strike6,
    settlementPresent, settlement6,
    unitValuePresent, unitValue6,
    contractMinPresent, contractMin6,
    contractMaxPresent, contractMax6,
    feeUs, marketCategory, asOf
  );
  assert full.complianceFlags == ComplianceFlags(i);
  assert ComplianceFlags(i) == full.complianceFlags;
}

method AssertSpecSide(i: TwinInput) {
  var result := TwinCompute(i);
  assert result.side == SideOutOf(i);
}

method AssertSpecNContracts(i: TwinInput) {
  var result := TwinCompute(i);
  assert result.nContracts == NContracts(i) && result.nContracts >= 1;
}

method AssertSpecPnlMicro(i: TwinInput) {
  var result := TwinCompute(i);
  if i.isScalar {
    assert result.pnlMicro == ScalarPnlMicro(i);
  } else {
    assert result.pnlMicro == BinaryPnlMicro(i);
  }
}

method AssertSpecDisclaimer(i: TwinInput) {
  var result := TwinCompute(i);
  if i.isScalar {
    assert result.disclaimer == ScalarDisclaimer;
  } else {
    assert result.disclaimer == BinaryDisclaimer;
  }
}

method AssertSpecEntryPriceMicro(i: TwinInput) {
  var result := TwinCompute(i);
  if i.isScalar {
    assert result.entryPriceMicro == 0;
  } else {
    assert result.entryPriceMicro == Round6Micro(EntryHp(i));
  }
}

method AssertSpecPayoutMicro(i: TwinInput) {
  var result := TwinCompute(i);
  if i.isScalar {
    assert result.payoutMicro == 0;
  } else {
    assert result.payoutMicro == PayoutMicro(i) && result.payoutMicro >= 10000;
  }
}

method AssertSpecWonFee(i: TwinInput) {
  var result := TwinCompute(i);
  if i.isScalar {
    assert result.won == 0 && result.feePaidMicro == 0;
  } else {
    assert result.won == (if i.won then 1 else 0) && result.feePaidMicro == VenueFeeMicro(i);
  }
}

method AssertSpecFeeInfo(i: TwinInput) {
  var result := TwinCompute(i);
  if i.isScalar {
    assert result.feeRegime == "" && result.feeThetaPresent == false && result.feeTheta == "" && result.feeRounding == "" && result.feeMarketCategoryPresent == false && result.feeMarketCategory == "" && result.feeAsOfPresent == false && result.feeAsOf == "";
  } else {
    assert result.feeRegime == FeeRegimeOf(i) && result.feeThetaPresent == FeeThetaPresent(i) && result.feeTheta == FeeThetaOf(i) && result.feeRounding == FeeRoundingOf(i) && result.feeMarketCategoryPresent == FeeMarketCategoryPresent(i) && result.feeMarketCategory == FeeMarketCategoryOf(i) && result.feeAsOfPresent == FeeAsOfPresent(i) && result.feeAsOf == FeeAsOfOf(i);
  }
}

method AssertSpecProbabilityMetrics(i: TwinInput) {
  var result := TwinCompute(i);
  if i.isScalar {
    assert result.impliedProbabilityMicro == 0 && result.breakEvenProbabilityMicro == 0 && result.noVigFairValueMicro == 0;
  } else {
    assert result.impliedProbabilityMicro == ImpliedProbabilityMicro(i) && result.breakEvenProbabilityMicro == BreakEvenProbabilityMicro(i) && result.noVigFairValueMicro == NoVigFairValueMicro(i);
  }
}

method AssertSpecUserProbMetrics(i: TwinInput) {
  var result := TwinCompute(i);
  if i.isScalar {
    assert result.expectedValueMicro == 0 && result.kellyFractionMicro == 0 && result.halfKellyStakeMicro == 0 && result.probMetricsPresent == false;
  } else {
    assert result.expectedValueMicro == ExpectedValueMicro(i) && result.kellyFractionMicro == KellyFractionMicro(i) && result.halfKellyStakeMicro == HalfKellyStakeMicro(i) && result.probMetricsPresent == i.userProbPresent;
  }
}

method AssertSpecOdds(i: TwinInput) {
  var result := TwinCompute(i);
  if i.isScalar {
    assert result.oddsDecimalMicro == 0 && result.oddsAmerican == 0 && result.oddsFractional == "";
  } else {
    assert result.oddsDecimalMicro == OddsDecimalMicro(i) && result.oddsAmerican == OddsAmerican(i) && result.oddsFractional == OddsFractional(i);
  }
}

method AssertSpecScores(i: TwinInput) {
  var result := TwinCompute(i);
  if i.isScalar {
    assert result.brierScoreMicro == 0 && result.logScoreMicro == 0 && result.forecastScoresPresent == false;
  } else {
    assert result.brierScoreMicro == BrierScoreMicro(i) && result.logScoreMicro == LogScoreMicro(i) && result.forecastScoresPresent == ScoresPresent(i);
  }
}

method AssertSpecScalarLevels(i: TwinInput) {
  var result := TwinCompute(i);
  if i.isScalar {
    assert result.strikeMicro == Round6Micro(StrikeHp(i)) && result.settlementValueMicro == Round6Micro(SettlementHp(i));
  } else {
    assert result.strikeMicro == 0 && result.settlementValueMicro == 0;
  }
}

method AssertSpecScalarDeltas(i: TwinInput) {
  var result := TwinCompute(i);
  if i.isScalar {
    assert result.settlementClampedMicro == Round6Micro(ClampedSettlementHp(i)) && result.settlementDeltaMicro == Round6Micro(SettlementDeltaHp(i));
  } else {
    assert result.settlementClampedMicro == 0 && result.settlementDeltaMicro == 0;
  }
}

method AssertSpecUnitValueInRange(i: TwinInput) {
  var result := TwinCompute(i);
  if i.isScalar {
    assert result.unitValueMicro == UnitValueMicro(i) && result.unitValueMicro >= P && result.settlementInRange == SettlementInRange(i);
  } else {
    assert result.unitValueMicro == 0 && result.settlementInRange == false;
  }
}

// ---- concrete fixture helpers ----

function Fixture1(): TwinInput {
  InputOf(
    false, "polymarket", "yes",
    true, 1000000,
    true, 100000000,
    false, 0,
    true, 600000,
    false, 0,
    true,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, "", ""
  )
}

function Fixture2(): TwinInput {
  InputOf(
    false, "kalshi", "yes",
    true, 1000000,
    true, 50000000,
    true, 5000000000,
    true, 550000,
    false, 0,
    false,
    true, 650000,
    true, 650000,
    true, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, "", ""
  )
}

function Fixture3(): TwinInput {
  InputOf(
    true, "cme_event", "long",
    false, 0,
    true, 3000000,
    false, 0,
    false, 0,
    false, 0,
    false,
    false, 0,
    false, 0,
    false, 0,
    true, 4500000,
    true, 5200000,
    true, 200000000,
    true, 0,
    true, 10000000,
    false, "", ""
  )
}

function Fixture4(): TwinInput {
  InputOf(
    false, "", "",
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, "", ""
  )
}

function UsBinaryFixture(asOfStr: string): TwinInput {
  InputOf(
    false, "polymarket", "yes",
    true, 1000000,
    true, 100000000,
    false, 0,
    true, 500000,
    false, 0,
    true,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    true, "", asOfStr
  )
}

function BinaryCase(venue: string, cat: string, n6: int, entry6: int, won: bool): TwinInput {
  InputOf(
    false, venue, "yes",
    true, 1000000,
    true, n6,
    false, 0,
    true, entry6,
    false, 0,
    won,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, 0,
    false, cat, ""
  )
}

// ---- non-vacuous witness lemmas ----

lemma WitnessPolymarketBinaryWon()
  ensures Fixture1().isScalar == false
  ensures PayoutMicro(Fixture1()) == 1000000
  ensures NContracts(Fixture1()) == 100
  ensures EntryHp(Fixture1()) == 600000000000
  ensures VenueFeeMicro(Fixture1()) == 1200000
  ensures PnlMicro(Fixture1()) == 38800000
  ensures ImpliedProbabilityMicro(Fixture1()) == 600000
  ensures BreakEvenProbabilityMicro(Fixture1()) == 612000
  ensures NoVigFairValueMicro(Fixture1()) == 600000
  ensures Fixture1().userProbPresent == false
  ensures OddsDecimalMicro(Fixture1()) == 1666700
  ensures OddsAmerican(Fixture1()) == -150
  ensures ScoresPresent(Fixture1()) == false
  ensures FeeRegimeOf(Fixture1()) == "polymarket_global"
  ensures FeeThetaOf(Fixture1()) == "0.05"
  ensures FeeRoundingOf(Fixture1()) == "truncate_5dp"
  ensures FeeMarketCategoryOf(Fixture1()) == "other"
  ensures FeeThetaPresent(Fixture1()) == true
  ensures FeeMarketCategoryPresent(Fixture1()) == true
  ensures FeeAsOfPresent(Fixture1()) == false
  ensures ComplianceFlags(Fixture1()) == []
{
  reveal ImpliedProbabilityMicro(), BreakEvenProbabilityMicro(), NoVigFairValueMicro(), OddsDecimalMicro(), OddsAmerican();
  var i := Fixture1();
  assert i.isScalar == false;
  assert PayoutMicro(i) == 1000000;
  assert EntryHp(i) == 600000000000;
  assert VenueFeeMicro(i) == 1200000;
  assert PnlMicro(i) == 38800000;
  assert BreakEvenProbabilityMicro(i) == 612000;
  assert OddsDecimalMicro(i) == 1666700;
  assert OddsAmerican(i) == -150;
  assert FeeRegimeOf(i) == "polymarket_global";
  assert FeeThetaOf(i) == "0.05";
  assert FeeRoundingOf(i) == "truncate_5dp";
  assert FeeMarketCategoryOf(i) == "other";
  assert ComplianceFlags(i) == [];
}

lemma WitnessKalshiOddsAndPresence()
  ensures ImpliedProbabilityMicro(Fixture2()) == 550000
  ensures NoVigFairValueMicro(Fixture2()) == 550000
  ensures Fixture2().userProbPresent == true
  ensures ScoresPresent(Fixture2()) == true
  ensures VenueFeeMicro(Fixture2()) == 870000
  ensures PnlMicro(Fixture2()) == -28370000
  ensures BreakEvenProbabilityMicro(Fixture2()) == 567400
  ensures FeeRegimeOf(Fixture2()) == "kalshi"
  ensures FeeThetaOf(Fixture2()) == "0.07"
  ensures FeeRoundingOf(Fixture2()) == "ceil_cent"
  ensures FeeThetaPresent(Fixture2()) == true
  ensures FeeMarketCategoryPresent(Fixture2()) == false
  ensures FeeAsOfPresent(Fixture2()) == false
  ensures OddsDecimalMicro(Fixture2()) == 1818200
  ensures OddsAmerican(Fixture2()) == -122
{
  reveal ImpliedProbabilityMicro(), BreakEvenProbabilityMicro(), NoVigFairValueMicro(), OddsDecimalMicro(), OddsAmerican();
  var i := Fixture2();
  assert EntryHp(i) == 550000000000;
  assert PayoutHp(i) == 1000000000000;
  assert VenueFeeMicro(i) == 870000;
  assert PnlMicro(i) == -28370000;
  assert BreakEvenProbabilityMicro(i) == 567400;
  assert ImpliedProbabilityMicro(i) == 550000;
  assert NoVigFairValueMicro(i) == 550000;
  assert i.userProbPresent == true;
  assert ScoresPresent(i) == true;
  assert FeeRegimeOf(i) == "kalshi";
  assert FeeThetaOf(i) == "0.07";
  assert FeeRoundingOf(i) == "ceil_cent";
  assert OddsDecimalMicro(i) == 1818200;
  assert OddsAmerican(i) == -122;
}

lemma WitnessCmeScalarLong()
  ensures Fixture3().isScalar == true
  ensures NContracts(Fixture3()) == 3
  ensures StrikeHp(Fixture3()) == 4500000000000
  ensures SettlementHp(Fixture3()) == 5200000000000
  ensures ClampedSettlementHp(Fixture3()) == 5200000000000
  ensures SettlementDeltaHp(Fixture3()) == 700000000000
  ensures UnitValueMicro(Fixture3()) == 200000000
  ensures PnlMicro(Fixture3()) == 420000000
  ensures SettlementInRange(Fixture3())
  ensures Round6Micro(StrikeHp(Fixture3())) == 4500000
  ensures Round6Micro(SettlementHp(Fixture3())) == 5200000
  ensures Round6Micro(ClampedSettlementHp(Fixture3())) == 5200000
  ensures Round6Micro(SettlementDeltaHp(Fixture3())) == 700000
  ensures SideOutOf(Fixture3()) == "long"
  ensures ComplianceFlags(Fixture3()) == []
{
  var i := Fixture3();
  assert i.isScalar == true;
  assert NContracts(i) == 3;
  assert SettlementDeltaHp(i) == 700000000000;
  assert Round6Micro(StrikeHp(i)) == 4500000;
  assert Round6Micro(SettlementHp(i)) == 5200000;
  assert Round6Micro(ClampedSettlementHp(i)) == 5200000;
  assert Round6Micro(SettlementDeltaHp(i)) == 700000;
  assert PnlMicro(i) == 420000000;
  assert SettlementInRange(i);
  assert SideOutOf(i) == "long";
  assert ComplianceFlags(i) == [];
}

lemma WitnessEmptyDefaults()
  ensures ModeOf(Fixture4()) == "binary"
  ensures VenueOf(Fixture4()) == "polymarket"
  ensures SideOutOf(Fixture4()) == "yes"
  ensures PayoutMicro(Fixture4()) == 1000000
  ensures EntryHp(Fixture4()) == 500000000000
  ensures NContracts(Fixture4()) == 1
  ensures VenueFeeMicro(Fixture4()) == 12500
  ensures PnlMicro(Fixture4()) == -510000
  ensures ImpliedProbabilityMicro(Fixture4()) == 500000
  ensures BreakEvenProbabilityMicro(Fixture4()) == 512500
  ensures NoVigFairValueMicro(Fixture4()) == 500000
  ensures OddsDecimalMicro(Fixture4()) == 2000000
  ensures OddsAmerican(Fixture4()) == 100
  ensures FeeRegimeOf(Fixture4()) == "polymarket_global"
  ensures FeeThetaOf(Fixture4()) == "0.05"
  ensures FeeRoundingOf(Fixture4()) == "truncate_5dp"
  ensures FeeMarketCategoryOf(Fixture4()) == "other"
  ensures Fixture4().won == false
  ensures ComplianceFlags(Fixture4()) == ["POSITION_EXPIRED_LOSS"]
{
  reveal ImpliedProbabilityMicro(), BreakEvenProbabilityMicro(), NoVigFairValueMicro(), OddsDecimalMicro(), OddsAmerican();
  var i := Fixture4();
  assert ModeOf(i) == "binary";
  assert VenueOf(i) == "polymarket";
  assert SideOutOf(i) == "yes";
  assert PayoutMicro(i) == 1000000;
  assert EntryHp(i) == 500000000000;
  assert NContracts(i) == 1;
  assert i.won == false;
  assert VenueFeeMicro(i) == 12500;
  assert PnlMicro(i) == -510000;
  assert BreakEvenProbabilityMicro(i) == 512500;
  assert OddsDecimalMicro(i) == 2000000;
  assert OddsAmerican(i) == 100;
  assert FeeRegimeOf(i) == "polymarket_global";
  assert FeeThetaOf(i) == "0.05";
  assert ComplianceFlags(i) == ["POSITION_EXPIRED_LOSS"];
}

lemma WitnessScalarShortOutOfRange()
  ensures SettlementDeltaHp(InputOf(
    true, "cme_event", "short",
    false, 0, true, P, false, 0, false, 0, false, 0, false,
    false, 0, false, 0, false, 0,
    true, 4500000, true, 12000000, true, 200000000, true, 0, true, 10000000,
    false, "", ""
  )) == 5500000000000
  ensures ScalarSideSign(InputOf(
    true, "cme_event", "short",
    false, 0, true, P, false, 0, false, 0, false, 0, false,
    false, 0, false, 0, false, 0,
    true, 4500000, true, 12000000, true, 200000000, true, 0, true, 10000000,
    false, "", ""
  )) == -1
  ensures !SettlementInRange(InputOf(
    true, "cme_event", "short",
    false, 0, true, P, false, 0, false, 0, false, 0, false,
    false, 0, false, 0, false, 0,
    true, 4500000, true, 12000000, true, 200000000, true, 0, true, 10000000,
    false, "", ""
  ))
  ensures ComplianceFlags(InputOf(
    true, "cme_event", "short",
    false, 0, true, P, false, 0, false, 0, false, 0, false,
    false, 0, false, 0, false, 0,
    true, 4500000, true, 12000000, true, 200000000, true, 0, true, 10000000,
    false, "", ""
  )) == ["OUT_OF_RANGE", "NEGATIVE_PNL"]
{
  var i := InputOf(
    true, "cme_event", "short",
    false, 0, true, P, false, 0, false, 0, false, 0, false,
    false, 0, false, 0, false, 0,
    true, 4500000, true, 12000000, true, 200000000, true, 0, true, 10000000,
    false, "", ""
  );
  assert SettlementHp(i) == 12000000000000;
  assert ContractMinHp(i) == 0;
  assert ContractMaxHp(i) == 10000000000000;
  assert ClampedSettlementHp(i) == 10000000000000;
  assert StrikeHp(i) == 4500000000000;
  assert SettlementDeltaHp(i) == 5500000000000;
  assert ScalarSideSign(i) == -1;
  assert !SettlementInRange(i);
  assert ComplianceFlags(i) == ["OUT_OF_RANGE", "NEGATIVE_PNL"];
}

lemma WitnessPolymarketUsFeeTiers()
  ensures VenueFeeMicro(UsBinaryFixture("2026-09-16")) == 1500000
  ensures PnlMicro(UsBinaryFixture("2026-09-16")) == 48500000
  ensures BreakEvenProbabilityMicro(UsBinaryFixture("2026-09-16")) == 515000
  ensures FeeRegimeOf(UsBinaryFixture("2026-09-16")) == "polymarket_us"
  ensures FeeThetaOf(UsBinaryFixture("2026-09-16")) == "0.06"
  ensures FeeRoundingOf(UsBinaryFixture("2026-09-16")) == "half_up_micro_usd_unstated_in_filing"
  ensures FeeAsOfOf(UsBinaryFixture("2026-09-16")) == "2026-09-16"
  ensures FeeAsOfPresent(UsBinaryFixture("2026-09-16")) == true
  ensures FeeMarketCategoryPresent(UsBinaryFixture("2026-09-16")) == false
  ensures VenueFeeMicro(UsBinaryFixture("2026-09-17")) == 1737500
  ensures PnlMicro(UsBinaryFixture("2026-09-17")) == 48260000
  ensures BreakEvenProbabilityMicro(UsBinaryFixture("2026-09-17")) == 517400
  ensures FeeThetaOf(UsBinaryFixture("2026-09-17")) == "0.0695"
  ensures VenueFeeMicro(UsBinaryFixture("2026-06-01")) == 1250000
  ensures FeeThetaOf(UsBinaryFixture("2026-06-01")) == "0.05"
  ensures VenueFeeMicro(UsBinaryFixture("")) == 1737500
  ensures FeeAsOfOf(UsBinaryFixture("")) == "2026-10-30"
  ensures FeeThetaOf(UsBinaryFixture("not-a-date")) == "0.0695"
{
  reveal BreakEvenProbabilityMicro();
  var a := UsBinaryFixture("2026-09-16");
  assert VenueFeeMicro(a) == 1500000;
  assert PnlMicro(a) == 48500000;
  assert BreakEvenProbabilityMicro(a) == 515000;
  assert FeeRegimeOf(a) == "polymarket_us";
  assert FeeThetaOf(a) == "0.06";
  assert FeeRoundingOf(a) == "half_up_micro_usd_unstated_in_filing";
  assert FeeAsOfOf(a) == "2026-09-16";
  var b := UsBinaryFixture("2026-09-17");
  assert VenueFeeMicro(b) == 1737500;
  assert PnlMicro(b) == 48260000;
  assert BreakEvenProbabilityMicro(b) == 517400;
  assert FeeThetaOf(b) == "0.0695";
  var c := UsBinaryFixture("2026-06-01");
  assert VenueFeeMicro(c) == 1250000;
  assert FeeThetaOf(c) == "0.05";
  var d := UsBinaryFixture("");
  assert VenueFeeMicro(d) == 1737500;
  assert FeeAsOfOf(d) == "2026-10-30";
  assert FeeThetaOf(d) == "0.0695";
  var e := UsBinaryFixture("not-a-date");
  assert FeeAsOfOf(e) == "2026-10-30";
  assert FeeThetaOf(e) == "0.0695";
}

lemma WitnessGlobalCategoriesAndVenues()
  ensures VenueFeeMicro(BinaryCase("polymarket", "crypto", 3 * P, 370000, true)) == 48950
  ensures PnlMicro(BinaryCase("polymarket", "crypto", 3 * P, 370000, true)) == 1840000
  ensures FeeRegimeOf(BinaryCase("polymarket", "crypto", 3 * P, 370000, true)) == "polymarket_global"
  ensures FeeThetaOf(BinaryCase("polymarket", "crypto", 3 * P, 370000, true)) == "0.07"
  ensures FeeRoundingOf(BinaryCase("polymarket", "crypto", 3 * P, 370000, true)) == "truncate_5dp"
  ensures FeeMarketCategoryOf(BinaryCase("polymarket", "crypto", 3 * P, 370000, true)) == "crypto"
  ensures FeeMarketCategoryOf(BinaryCase("polymarket", "CRYPTO", 3 * P, 370000, true)) == "crypto"
  ensures FeeAsOfPresent(BinaryCase("polymarket", "crypto", 3 * P, 370000, true)) == false
  ensures VenueFeeMicro(BinaryCase("polymarket", "geopolitics", 100 * P, 500000, true)) == 0
  ensures FeeThetaOf(BinaryCase("polymarket", "geopolitics", 100 * P, 500000, true)) == "0"
  ensures FeeMarketCategoryOf(BinaryCase("polymarket", "space", 100 * P, 500000, true)) == "other"
  ensures FeeThetaOf(BinaryCase("polymarket", "space", 100 * P, 500000, true)) == "0.05"
  ensures VenueFeeMicro(BinaryCase("polymarket", "finance", P, 1000, true)) == 30
  ensures PnlMicro(BinaryCase("polymarket", "finance", P, 1000, true)) == 1000000
  ensures VenueFeeMicro(BinaryCase("cme_event", "", 2 * P, 500000, true)) == 1000000
  ensures FeeRegimeOf(BinaryCase("cme_event", "", 2 * P, 500000, true)) == "cme_event_flat"
  ensures FeeRoundingOf(BinaryCase("cme_event", "", 2 * P, 500000, true)) == "none"
  ensures FeeThetaPresent(BinaryCase("cme_event", "", 2 * P, 500000, true)) == false
  ensures VenueFeeMicro(BinaryCase("robinhood", "", 2 * P, 500000, true)) == 200000
  ensures FeeRegimeOf(BinaryCase("robinhood", "", 2 * P, 500000, true)) == "robinhood_flat"
  ensures VenueFeeMicro(BinaryCase("othervenue", "", 2 * P, 500000, true)) == 0
  ensures FeeRegimeOf(BinaryCase("othervenue", "", 2 * P, 500000, true)) == "not_modelled"
  ensures ComplianceFlags(BinaryCase("othervenue", "", 2 * P, 500000, true)) == ["FEE_NOT_MODELLED"]
{
  reveal ImpliedProbabilityMicro();
  var cr := BinaryCase("polymarket", "crypto", 3 * P, 370000, true);
  assert VenueFeeMicro(cr) == 48950;
  assert PnlMicro(cr) == 1840000;
  assert FeeThetaOf(cr) == "0.07";
  assert FeeMarketCategoryOf(cr) == "crypto";
  var up := BinaryCase("polymarket", "CRYPTO", 3 * P, 370000, true);
  assert FeeMarketCategoryOf(up) == "crypto";
  var geo := BinaryCase("polymarket", "geopolitics", 100 * P, 500000, true);
  assert VenueFeeMicro(geo) == 0;
  assert FeeThetaOf(geo) == "0";
  var unk := BinaryCase("polymarket", "space", 100 * P, 500000, true);
  assert FeeMarketCategoryOf(unk) == "other";
  assert FeeThetaOf(unk) == "0.05";
  var fin := BinaryCase("polymarket", "finance", P, 1000, true);
  assert VenueFeeMicro(fin) == 30;
  assert PnlMicro(fin) == 1000000;
  var cme := BinaryCase("cme_event", "", 2 * P, 500000, true);
  assert VenueFeeMicro(cme) == 1000000;
  assert FeeRegimeOf(cme) == "cme_event_flat";
  assert FeeRoundingOf(cme) == "none";
  assert FeeThetaPresent(cme) == false;
  var rh := BinaryCase("robinhood", "", 2 * P, 500000, true);
  assert VenueFeeMicro(rh) == 200000;
  assert FeeRegimeOf(rh) == "robinhood_flat";
  var other := BinaryCase("othervenue", "", 2 * P, 500000, true);
  assert VenueFeeMicro(other) == 0;
  assert FeeRegimeOf(other) == "not_modelled";
  assert ComplianceFlags(other) == ["FEE_NOT_MODELLED"];
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(i: TwinInput)
{
  var result := TwinCompute(i);
  assert result.mode == ModeOf(i) && result.venue == VenueOf(i);
  assert result.side == SideOutOf(i);
  assert result.nContracts == NContracts(i) && result.nContracts >= 1;
  assert (if i.isScalar then result.pnlMicro == ScalarPnlMicro(i) else result.pnlMicro == BinaryPnlMicro(i));
  assert result.disclaimer == DisclaimerOf(i);
  assert (if i.isScalar then result.entryPriceMicro == 0 else result.entryPriceMicro == Round6Micro(EntryHp(i)));
  assert (if i.isScalar then result.payoutMicro == 0 else result.payoutMicro == PayoutMicro(i) && result.payoutMicro >= 10000);
  assert (if i.isScalar then result.won == 0 && result.feePaidMicro == 0 else result.won == (if i.won then 1 else 0) && result.feePaidMicro == VenueFeeMicro(i));
  assert (if i.isScalar then result.feeRegime == "" && result.feeThetaPresent == false && result.feeTheta == "" && result.feeRounding == "" && result.feeMarketCategoryPresent == false && result.feeMarketCategory == "" && result.feeAsOfPresent == false && result.feeAsOf == "" else result.feeRegime == FeeRegimeOf(i) && result.feeThetaPresent == FeeThetaPresent(i) && result.feeTheta == FeeThetaOf(i) && result.feeRounding == FeeRoundingOf(i) && result.feeMarketCategoryPresent == FeeMarketCategoryPresent(i) && result.feeMarketCategory == FeeMarketCategoryOf(i) && result.feeAsOfPresent == FeeAsOfPresent(i) && result.feeAsOf == FeeAsOfOf(i));
  assert (if i.isScalar then result.impliedProbabilityMicro == 0 && result.breakEvenProbabilityMicro == 0 && result.noVigFairValueMicro == 0 else result.impliedProbabilityMicro == ImpliedProbabilityMicro(i) && result.breakEvenProbabilityMicro == BreakEvenProbabilityMicro(i) && result.noVigFairValueMicro == NoVigFairValueMicro(i));
  assert (if i.isScalar then result.expectedValueMicro == 0 && result.kellyFractionMicro == 0 && result.halfKellyStakeMicro == 0 && result.probMetricsPresent == false else result.expectedValueMicro == ExpectedValueMicro(i) && result.kellyFractionMicro == KellyFractionMicro(i) && result.halfKellyStakeMicro == HalfKellyStakeMicro(i) && result.probMetricsPresent == i.userProbPresent);
  assert (if i.isScalar then result.oddsDecimalMicro == 0 && result.oddsAmerican == 0 && result.oddsFractional == "" else result.oddsDecimalMicro == OddsDecimalMicro(i) && result.oddsAmerican == OddsAmerican(i) && result.oddsFractional == OddsFractional(i));
  assert (if i.isScalar then result.brierScoreMicro == 0 && result.logScoreMicro == 0 && result.forecastScoresPresent == false else result.brierScoreMicro == BrierScoreMicro(i) && result.logScoreMicro == LogScoreMicro(i) && result.forecastScoresPresent == ScoresPresent(i));
  assert (if i.isScalar then result.strikeMicro == Round6Micro(StrikeHp(i)) && result.settlementValueMicro == Round6Micro(SettlementHp(i)) else result.strikeMicro == 0 && result.settlementValueMicro == 0);
  assert (if i.isScalar then result.settlementClampedMicro == Round6Micro(ClampedSettlementHp(i)) && result.settlementDeltaMicro == Round6Micro(SettlementDeltaHp(i)) else result.settlementClampedMicro == 0 && result.settlementDeltaMicro == 0);
  assert (if i.isScalar then result.unitValueMicro == UnitValueMicro(i) && result.unitValueMicro >= P && result.settlementInRange == SettlementInRange(i) else result.unitValueMicro == 0 && result.settlementInRange == false);
}
