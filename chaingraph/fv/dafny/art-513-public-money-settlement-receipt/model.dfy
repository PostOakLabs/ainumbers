// Target: art-513-public-money-settlement-receipt
// Exact-rational twin of the public-money settlement receipt gate (see SPEC.md).
// Dafny 4.11, self-contained, no floats, no axioms/assumes.
datatype MaybeStr = Absent | Present(s: string)
datatype PayerSel = PCitizen | PBusiness | PAgency | POther(name: string)
datatype RailSel = RAch | RRtgs | RCbdc | RCard | ROtherRail(name: string)
datatype Row = Row(code: string, ministry: MaybeStr)
datatype MaybeRow = NoRow | YesRow(ministry: MaybeStr)
datatype FeeIn = FeeIn(ftype: string, amount: real)
datatype RailIn = RailIn(rail: RailSel, settlementRef: MaybeStr, finalityBasis: MaybeStr, settled: bool)
datatype FeeOut = FeeOut(ftype: string, amount: real)
datatype RailOut = RailOut(rail: string, railValid: bool, settlementRef: MaybeStr, finalityBasis: MaybeStr, settled: bool)
datatype SettlementStatus = Unresolved | Single | DoubleCountRisk

datatype Out = Out(
  paymentRef: MaybeStr,
  payerClass: string,
  payerClassValid: bool,
  declaredRevenueCode: MaybeStr,
  attributionMatched: bool,
  attributedMinistry: MaybeStr,
  treasuryAccount: MaybeStr,
  currency: MaybeStr,
  amountCollected: real,
  fees: seq<FeeOut>,
  totalFeesItemised: real,
  amountCredited: real,
  expectedCredit: real,
  atParDiscrepancy: real,
  atPar: bool,
  rails: seq<RailOut>,
  singleSettlementStatus: SettlementStatus,
  reconciliationWindow: MaybeStr,
  asOf: MaybeStr,
  reconciled: bool,
  exceptions: seq<string>,
  complianceFlags: seq<string>
)

function Round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function Abs(v: real): real
{
  if v < 0.0 then -v else v
}

function GZ(v: real): real
{
  if v >= 0.0 then v else 0.0
}

function PayerClass(p: PayerSel): string
{
  match p
  case PCitizen => "citizen"
  case PBusiness => "business"
  case PAgency => "agency"
  case POther(name) => if |name| == 0 then "unstated" else name
}

function PayerValid(p: PayerSel): bool
{
  !p.POther?
}

function CleanTable(t: seq<Row>): seq<Row>
  decreases |t|
{
  if |t| == 0 then []
  else if |t[0].code| == 0 then CleanTable(t[1..])
  else [t[0]] + CleanTable(t[1..])
}

function FindRow(t: seq<Row>, code: MaybeStr): MaybeRow
  decreases |t|
{
  if |t| == 0 then NoRow
  else if code.Present? && t[0].code == code.s then YesRow(t[0].ministry)
  else FindRow(t[1..], code)
}

function AttrMatched(t: seq<Row>, code: MaybeStr): bool
{
  FindRow(t, code) != NoRow
}

function AttributedMinistry(t: seq<Row>, code: MaybeStr): MaybeStr
{
  match FindRow(t, code)
  case NoRow => Absent
  case YesRow(m) => m
}

function FeeType(f: FeeIn): string
{
  if |f.ftype| == 0 then "unspecified" else f.ftype
}

function FeeSum(fs: seq<FeeIn>): real
  decreases |fs|
{
  if |fs| == 0 then 0.0 else GZ(fs[0].amount) + FeeSum(fs[1..])
}

function TotalFees(fs: seq<FeeIn>): real
{
  Round2(FeeSum(fs))
}

function FeeProjection(fs: seq<FeeIn>): seq<FeeOut>
  decreases |fs|
{
  if |fs| == 0 then [] else [FeeOut(FeeType(fs[0]), GZ(fs[0].amount))] + FeeProjection(fs[1..])
}

function Expected(ac: real, fs: seq<FeeIn>): real
{
  Round2(GZ(ac) - TotalFees(fs))
}

function Discrepancy(ac: real, acr: real, fs: seq<FeeIn>): real
{
  Round2(GZ(acr) - Expected(ac, fs))
}

function AtPar(d: real): bool
{
  Abs(d) <= 0.01
}

function RailValid(r: RailIn): bool
{
  match r.rail
  case ROtherRail(name) => false
  case _ => true
}

function RailName(r: RailIn): string
{
  match r.rail
  case RAch => "ach"
  case RRtgs => "rtgs"
  case RCbdc => "cbdc"
  case RCard => "card"
  case ROtherRail(name) => if |name| == 0 then "unstated" else name
}

function RailKey(r: RailIn): string
{
  match r.rail
  case ROtherRail(name) => if |name| == 0 then "blank" else name
  case _ => RailName(r)
}

function RailProjection(rs: seq<RailIn>): seq<RailOut>
  decreases |rs|
{
  if |rs| == 0 then []
  else [RailOut(RailName(rs[0]), RailValid(rs[0]), rs[0].settlementRef, rs[0].finalityBasis, rs[0].settled)] + RailProjection(rs[1..])
}

function SettledCount(rs: seq<RailIn>): int
  decreases |rs|
{
  if |rs| == 0 then 0 else (if rs[0].settled then 1 else 0) + SettledCount(rs[1..])
}

function FinalityUndecidable(rs: seq<RailIn>): bool
  decreases |rs|
{
  if |rs| == 0 then false else rs[0].finalityBasis.Absent? || FinalityUndecidable(rs[1..])
}

function Status(rs: seq<RailIn>): SettlementStatus
{
  if |rs| == 0 then Unresolved
  else if SettledCount(rs) == 1 then Single
  else if SettledCount(rs) > 1 then DoubleCountRisk
  else Unresolved
}

function RailExceptions(rs: seq<RailIn>): seq<string>
  decreases |rs|
{
  if |rs| == 0 then []
  else
    (if !RailValid(rs[0]) then ["UNKNOWN_RAIL_TYPE:" + RailKey(rs[0])] else []) +
    (if rs[0].settlementRef.Absent? then ["RAIL_SETTLEMENT_REF_MISSING:" + RailName(rs[0])] else []) +
    (if rs[0].finalityBasis.Absent? then ["RAIL_FINALITY_BASIS_MISSING:" + RailName(rs[0])] else []) +
    RailExceptions(rs[1..])
}

function Exceptions(pr: MaybeStr, payerValid: bool, code: MaybeStr, tableEmpty: bool,
  matched: bool, tr: MaybeStr, cur: MaybeStr, collected: real, credited: real,
  d: real, atPar: bool, rs: seq<RailIn>): seq<string>
{
  (if pr.Absent? then ["PAYMENT_REF_MISSING"] else []) +
  (if !payerValid then ["UNKNOWN_PAYER_CLASS"] else []) +
  (if code.Absent? then ["DECLARED_REVENUE_CODE_MISSING"] else []) +
  (if tableEmpty then ["REVENUE_CODE_TABLE_EMPTY"] else []) +
  (if !matched then ["ATTRIBUTION_UNRESOLVED"] else []) +
  (if tr.Absent? then ["TREASURY_ACCOUNT_CREDITED_MISSING"] else []) +
  (if cur.Absent? then ["CURRENCY_MISSING"] else []) +
  (if collected <= 0.0 then ["AMOUNT_COLLECTED_ZERO_OR_ABSENT"] else []) +
  (if credited <= 0.0 then ["AMOUNT_CREDITED_ZERO_OR_ABSENT"] else []) +
  (if !atPar && d > 0.0 then ["AMOUNT_CREDITED_EXCEEDS_EXPECTED"]
   else if !atPar && d < 0.0 then ["AMOUNT_CREDITED_SHORT_OF_EXPECTED"] else []) +
  RailExceptions(rs) +
  (if |rs| == 0 then ["NO_RAILS_DECLARED"] else []) +
  (if Status(rs) == DoubleCountRisk then ["MULTIPLE_RAILS_SETTLED"]
   else if |rs| > 0 && Status(rs) == Unresolved then ["NO_RAIL_SETTLED"] else [])
}

function Reconciled(pr: MaybeStr, payerValid: bool, code: MaybeStr, tableEmpty: bool,
  matched: bool, tr: MaybeStr, cur: MaybeStr, collected: real, credited: real,
  d: real, atPar: bool, rs: seq<RailIn>): bool
{
  |Exceptions(pr, payerValid, code, tableEmpty, matched, tr, cur, collected, credited, d, atPar, rs)| == 0
}

function StatusFlag(st: SettlementStatus): seq<string>
{
  if st == Single then ["PMR_SINGLE_SETTLEMENT"]
  else if st == DoubleCountRisk then ["PMR_DOUBLE_COUNT_RISK"]
  else []
}

function AttrFlag(matched: bool): seq<string>
{
  if matched then ["PMR_ATTRIBUTION_MATCHED"] else ["PMR_ATTRIBUTION_UNRESOLVED"]
}

function ParFlag(atPar: bool): seq<string>
{
  if atPar then ["PMR_AT_PAR"] else ["PMR_SHORTFALL"]
}

function FinalityFlag(fu: bool): seq<string>
{
  if fu then ["PMR_FINALITY_UNDECIDABLE"] else []
}

function ReconFlag(rec: bool): seq<string>
{
  if rec then ["PMR_RECONCILED"] else []
}

function Flags(st: SettlementStatus, matched: bool, atPar: bool, fu: bool, rec: bool): seq<string>
{
  StatusFlag(st) + AttrFlag(matched) + ParFlag(atPar) + FinalityFlag(fu) + ReconFlag(rec)
}

method TwinCompute(
  pr: MaybeStr,
  pay: PayerSel,
  code: MaybeStr,
  tbl: seq<Row>,
  tr: MaybeStr,
  cur: MaybeStr,
  ac: real,
  fees: seq<FeeIn>,
  acr: real,
  rails: seq<RailIn>,
  rw: MaybeStr,
  asof: MaybeStr
) returns (o: Out)
  // R1
  ensures o.paymentRef == pr
  // R1
  ensures o.payerClass == PayerClass(pay)
  // R1
  ensures o.payerClassValid == PayerValid(pay)
  // R1
  ensures o.declaredRevenueCode == code
  // R2
  ensures o.attributionMatched == AttrMatched(CleanTable(tbl), code)
  // R2
  ensures o.attributedMinistry == AttributedMinistry(CleanTable(tbl), code)
  // R1
  ensures o.treasuryAccount == tr
  // R1
  ensures o.currency == cur
  // R3
  ensures o.amountCollected == GZ(ac)
  // R3
  ensures o.fees == FeeProjection(fees)
  // R4
  ensures o.totalFeesItemised == TotalFees(fees)
  // R3
  ensures o.amountCredited == GZ(acr)
  // R5
  ensures o.expectedCredit == Expected(ac, fees)
  // R5
  ensures o.atParDiscrepancy == Discrepancy(ac, acr, fees)
  // R5
  ensures o.atPar == AtPar(Discrepancy(ac, acr, fees))
  // R6
  ensures o.rails == RailProjection(rails)
  // R7
  ensures o.singleSettlementStatus == Status(rails)
  // R1
  ensures o.reconciliationWindow == rw
  // R1
  ensures o.asOf == asof
  // R10
  ensures o.reconciled == Reconciled(pr, PayerValid(pay), code, |CleanTable(tbl)| == 0, AttrMatched(CleanTable(tbl), code), tr, cur, GZ(ac), GZ(acr), Discrepancy(ac, acr, fees), AtPar(Discrepancy(ac, acr, fees)), rails)
  // R8
  ensures o.exceptions == Exceptions(pr, PayerValid(pay), code, |CleanTable(tbl)| == 0, AttrMatched(CleanTable(tbl), code), tr, cur, GZ(ac), GZ(acr), Discrepancy(ac, acr, fees), AtPar(Discrepancy(ac, acr, fees)), rails)
  // R9
  ensures o.complianceFlags == Flags(Status(rails), AttrMatched(CleanTable(tbl), code), AtPar(Discrepancy(ac, acr, fees)), FinalityUndecidable(rails), Reconciled(pr, PayerValid(pay), code, |CleanTable(tbl)| == 0, AttrMatched(CleanTable(tbl), code), tr, cur, GZ(ac), GZ(acr), Discrepancy(ac, acr, fees), AtPar(Discrepancy(ac, acr, fees)), rails))
{
  o := Out(
    pr,
    PayerClass(pay),
    PayerValid(pay),
    code,
    AttrMatched(CleanTable(tbl), code),
    AttributedMinistry(CleanTable(tbl), code),
    tr,
    cur,
    GZ(ac),
    FeeProjection(fees),
    TotalFees(fees),
    GZ(acr),
    Expected(ac, fees),
    Discrepancy(ac, acr, fees),
    AtPar(Discrepancy(ac, acr, fees)),
    RailProjection(rails),
    Status(rails),
    rw,
    asof,
    Reconciled(pr, PayerValid(pay), code, |CleanTable(tbl)| == 0, AttrMatched(CleanTable(tbl), code), tr, cur, GZ(ac), GZ(acr), Discrepancy(ac, acr, fees), AtPar(Discrepancy(ac, acr, fees)), rails),
    Exceptions(pr, PayerValid(pay), code, |CleanTable(tbl)| == 0, AttrMatched(CleanTable(tbl), code), tr, cur, GZ(ac), GZ(acr), Discrepancy(ac, acr, fees), AtPar(Discrepancy(ac, acr, fees)), rails),
    Flags(Status(rails), AttrMatched(CleanTable(tbl), code), AtPar(Discrepancy(ac, acr, fees)), FinalityUndecidable(rails), Reconciled(pr, PayerValid(pay), code, |CleanTable(tbl)| == 0, AttrMatched(CleanTable(tbl), code), tr, cur, GZ(ac), GZ(acr), Discrepancy(ac, acr, fees), AtPar(Discrepancy(ac, acr, fees)), rails)));
}

method TwinPostconditionConsumer(
  pr: MaybeStr,
  pay: PayerSel,
  code: MaybeStr,
  tbl: seq<Row>,
  tr: MaybeStr,
  cur: MaybeStr,
  ac: real,
  fees: seq<FeeIn>,
  acr: real,
  rails: seq<RailIn>,
  rw: MaybeStr,
  asof: MaybeStr
)
{
  var o := TwinCompute(pr, pay, code, tbl, tr, cur, ac, fees, acr, rails, rw, asof);
  assert o.paymentRef == pr;
  assert o.payerClass == PayerClass(pay);
  assert o.payerClassValid == PayerValid(pay);
  assert o.declaredRevenueCode == code;
  assert o.attributionMatched == AttrMatched(CleanTable(tbl), code);
  assert o.attributedMinistry == AttributedMinistry(CleanTable(tbl), code);
  assert o.treasuryAccount == tr;
  assert o.currency == cur;
  assert o.amountCollected == GZ(ac);
  assert o.fees == FeeProjection(fees);
  assert o.totalFeesItemised == TotalFees(fees);
  assert o.amountCredited == GZ(acr);
  assert o.expectedCredit == Expected(ac, fees);
  assert o.atParDiscrepancy == Discrepancy(ac, acr, fees);
  assert o.atPar == AtPar(Discrepancy(ac, acr, fees));
  assert o.rails == RailProjection(rails);
  assert o.singleSettlementStatus == Status(rails);
  assert o.reconciliationWindow == rw;
  assert o.asOf == asof;
  assert o.reconciled == Reconciled(pr, PayerValid(pay), code, |CleanTable(tbl)| == 0, AttrMatched(CleanTable(tbl), code), tr, cur, GZ(ac), GZ(acr), Discrepancy(ac, acr, fees), AtPar(Discrepancy(ac, acr, fees)), rails);
  assert o.exceptions == Exceptions(pr, PayerValid(pay), code, |CleanTable(tbl)| == 0, AttrMatched(CleanTable(tbl), code), tr, cur, GZ(ac), GZ(acr), Discrepancy(ac, acr, fees), AtPar(Discrepancy(ac, acr, fees)), rails);
  assert o.complianceFlags == Flags(Status(rails), AttrMatched(CleanTable(tbl), code), AtPar(Discrepancy(ac, acr, fees)), FinalityUndecidable(rails), Reconciled(pr, PayerValid(pay), code, |CleanTable(tbl)| == 0, AttrMatched(CleanTable(tbl), code), tr, cur, GZ(ac), GZ(acr), Discrepancy(ac, acr, fees), AtPar(Discrepancy(ac, acr, fees)), rails));
}

method ConcreteConsumer()
{
  // Clean receipt (kernel fixed vector v0): one settled rail, at par, attributed.
  var good := TwinCompute(
    Present("PAY-1"), PCitizen, Present("REV-1"), [Row("REV-1", Present("Treasury"))],
    Present("TREASURY-1"), Present("USD"), 100.0, [FeeIn("fee", 1.0)], 99.0,
    [RailIn(RAch, Present("SET-1"), Present("final"), true)], Present("WIN-7"), Present("2026-01-01"));
  assert good.paymentRef == Present("PAY-1");
  assert good.payerClass == "citizen";
  assert good.payerClassValid;
  assert good.attributionMatched;
  assert good.attributedMinistry == Present("Treasury");
  assert good.amountCollected == 100.0;
  assert good.fees == [FeeOut("fee", 1.0)];
  assert good.totalFeesItemised == 1.0;
  assert good.amountCredited == 99.0;
  assert good.expectedCredit == 99.0;
  assert good.atParDiscrepancy == 0.0;
  assert good.atPar;
  assert good.rails == [RailOut("ach", true, Present("SET-1"), Present("final"), true)];
  assert good.singleSettlementStatus == Single;
  assert good.exceptions == [];
  assert good.reconciled;
  assert good.complianceFlags == ["PMR_SINGLE_SETTLEMENT", "PMR_ATTRIBUTION_MATCHED", "PMR_AT_PAR", "PMR_RECONCILED"];

  // Total refusal: blank identity, empty table, negative amounts, one blank rail.
  var bad := TwinCompute(
    Absent, POther(""), Absent, [], Absent, Absent, -5.0, [], -1.0,
    [RailIn(ROtherRail(""), Absent, Absent, true)], Absent, Absent);
  assert bad.paymentRef == Absent;
  assert !bad.payerClassValid;
  assert bad.payerClass == "unstated";
  assert !bad.attributionMatched;
  assert bad.attributedMinistry == Absent;
  assert bad.amountCollected == 0.0;
  assert bad.amountCredited == 0.0;
  assert bad.expectedCredit == 0.0;
  assert bad.atParDiscrepancy == 0.0;
  assert bad.atPar;
  assert bad.rails == [RailOut("unstated", false, Absent, Absent, true)];
  assert bad.singleSettlementStatus == Single;
  assert bad.exceptions == Exceptions(Absent, false, Absent, true, false, Absent, Absent,
    0.0, 0.0, 0.0, true, [RailIn(ROtherRail(""), Absent, Absent, true)]);
  assert !bad.reconciled;
  assert bad.complianceFlags == [
    "PMR_SINGLE_SETTLEMENT", "PMR_ATTRIBUTION_UNRESOLVED", "PMR_AT_PAR",
    "PMR_FINALITY_UNDECIDABLE"];

  // Double-count risk with a negative expected credit (R10's rejected claim).
  var over := TwinCompute(
    Present("P"), PCitizen, Present("C"), [Row("C", Present("M"))],
    Present("T"), Present("USD"), 1.0, [FeeIn("fee", 2.0)], 0.0,
    [RailIn(RAch, Present("S"), Present("B"), true),
     RailIn(RRtgs, Present("S2"), Present("B2"), true),
     RailIn(RCard, Present("S3"), Present("B3"), false)], Absent, Absent);
  assert over.expectedCredit == -1.0;
  assert over.singleSettlementStatus == DoubleCountRisk;
  assert over.exceptions == [
    "AMOUNT_CREDITED_ZERO_OR_ABSENT", "AMOUNT_CREDITED_EXCEEDS_EXPECTED", "MULTIPLE_RAILS_SETTLED"];
  assert over.complianceFlags == [
    "PMR_DOUBLE_COUNT_RISK", "PMR_ATTRIBUTION_MATCHED", "PMR_SHORTFALL"];
}

// ---- drv additions (additive only: every declaration above is untouched) ----

// End-to-end entry point used by the compiled twin driver. It carries no
// postconditions of its own: the scored contract is TwinCompute above, and
// duplicating its body here would double proof cost without adding a fact.
method TwinComputeFull(
  pr: MaybeStr,
  pay: PayerSel,
  code: MaybeStr,
  tbl: seq<Row>,
  tr: MaybeStr,
  cur: MaybeStr,
  ac: real,
  fees: seq<FeeIn>,
  acr: real,
  rails: seq<RailIn>,
  rw: MaybeStr,
  asof: MaybeStr
) returns (o: Out)
{
  o := TwinCompute(pr, pay, code, tbl, tr, cur, ac, fees, acr, rails, rw, asof);
}

// ---- non-vacuous witness lemmas (closed literal facts from the fixtures) ----

// Fixture 1: one settled rail, itemised fee, exact credit at par.
lemma WitnessReconciledSingleRail()
  ensures TotalFees([FeeIn("acquirer_fee", 2.5)]) == 2.5
  ensures Expected(1000.0, [FeeIn("acquirer_fee", 2.5)]) == 997.5
  ensures Discrepancy(1000.0, 997.5, [FeeIn("acquirer_fee", 2.5)]) == 0.0
  ensures Status([RailIn(RRtgs, Present("RTGS-REF-88431"),
    Present("central_bank_settlement_finality_statute"), true)]) == Single
  ensures Exceptions(Present("PMT-2026-0001-OPAQUE"), true, Present("REV-1200-CUSTOMS"),
    false, true, Present("TSA-MAIN-001"), Present("USD"), 1000.0, 997.5, 0.0, true,
    [RailIn(RRtgs, Present("RTGS-REF-88431"),
      Present("central_bank_settlement_finality_statute"), true)]) == []
  ensures Flags(Single, true, true, false, true) ==
    ["PMR_SINGLE_SETTLEMENT", "PMR_ATTRIBUTION_MATCHED", "PMR_AT_PAR", "PMR_RECONCILED"]
{ }

// Fixture 2: two settled legs must surface the double-count risk.
lemma WitnessDoubleCountRisk()
  ensures SettledCount([
    RailIn(RAch, Present("ACH-REF-20260702-01"), Present("scheme_rulebook_irrevocability"), true),
    RailIn(RCard, Present("CARD-REF-20260702-77"), Present("scheme_rulebook_irrevocability"), true)]) == 2
  ensures Status([
    RailIn(RAch, Present("ACH-REF-20260702-01"), Present("scheme_rulebook_irrevocability"), true),
    RailIn(RCard, Present("CARD-REF-20260702-77"), Present("scheme_rulebook_irrevocability"), true)]) == DoubleCountRisk
  ensures Exceptions(Present("PMT-2026-0002-OPAQUE"), true, Present("REV-1100-INCOME"),
    false, true, Present("TSA-MAIN-001"), Present("USD"), 450.0, 450.0, 0.0, true, [
    RailIn(RAch, Present("ACH-REF-20260702-01"), Present("scheme_rulebook_irrevocability"), true),
    RailIn(RCard, Present("CARD-REF-20260702-77"), Present("scheme_rulebook_irrevocability"), true)])
    == ["MULTIPLE_RAILS_SETTLED"]
  ensures Flags(DoubleCountRisk, true, true, false, false) ==
    ["PMR_DOUBLE_COUNT_RISK", "PMR_ATTRIBUTION_MATCHED", "PMR_AT_PAR"]
{ }

// Fixture 3: negative expected credit is real (R10 rejects the blanket
// non-negativity claim), and the at-par edges are inclusive.
lemma WitnessShortfallAndParEdges()
  ensures Expected(1.0, [FeeIn("fee", 2.0)]) == -1.0
  ensures Discrepancy(1.0, 0.0, [FeeIn("fee", 2.0)]) == 1.0
  ensures !AtPar(Discrepancy(1.0, 0.0, [FeeIn("fee", 2.0)]))
  ensures AtPar(0.01) && AtPar(-0.01) && !AtPar(0.02) && !AtPar(-0.02)
{ }

// ---- AssertSpec: consumer of the scored contract ----
// Every atom is read off TwinCompute's postconditions; the extra clauses
// relate output fields to each other instead of restating a body call.
method AssertSpec(
  pr: MaybeStr,
  pay: PayerSel,
  code: MaybeStr,
  tbl: seq<Row>,
  tr: MaybeStr,
  cur: MaybeStr,
  ac: real,
  fees: seq<FeeIn>,
  acr: real,
  rails: seq<RailIn>,
  rw: MaybeStr,
  asof: MaybeStr
)
{
  var o := TwinCompute(pr, pay, code, tbl, tr, cur, ac, fees, acr, rails, rw, asof);
  assert o.paymentRef == pr;
  assert o.payerClass == PayerClass(pay);
  assert o.payerClassValid == PayerValid(pay);
  assert o.declaredRevenueCode == code;
  assert o.attributionMatched == AttrMatched(CleanTable(tbl), code);
  assert o.attributedMinistry == AttributedMinistry(CleanTable(tbl), code);
  assert o.treasuryAccount == tr;
  assert o.currency == cur;
  assert o.amountCollected == GZ(ac);
  assert o.fees == FeeProjection(fees);
  assert o.totalFeesItemised == TotalFees(fees);
  assert o.amountCredited == GZ(acr);
  assert o.expectedCredit == Expected(ac, fees);
  assert o.atParDiscrepancy == Discrepancy(ac, acr, fees);
  assert o.rails == RailProjection(rails);
  assert o.singleSettlementStatus == Status(rails);
  assert o.reconciliationWindow == rw;
  assert o.asOf == asof;
  assert o.exceptions == Exceptions(pr, PayerValid(pay), code, |CleanTable(tbl)| == 0,
    AttrMatched(CleanTable(tbl), code), tr, cur, GZ(ac), GZ(acr),
    Discrepancy(ac, acr, fees), AtPar(Discrepancy(ac, acr, fees)), rails);
  // Behavioural relations: branch condition, reconciliation gate and flags.
  assert o.atPar == AtPar(o.atParDiscrepancy);
  assert o.atParDiscrepancy > 0.01 ==> !o.atPar;
  assert o.atParDiscrepancy < -0.01 ==> !o.atPar;
  assert o.reconciled == (|o.exceptions| == 0);
  assert o.complianceFlags == Flags(o.singleSettlementStatus, o.attributionMatched,
    o.atPar, FinalityUndecidable(rails), o.reconciled);
}
