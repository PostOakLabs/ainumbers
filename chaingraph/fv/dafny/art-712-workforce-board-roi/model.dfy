// Workforce program ROI report over declared program cost and outcome inputs.
// Numeric inputs carry an exact finite rational, absent (missing or null), or bad
// (NaN, infinity, wrong type). Validation returns a named refusal payload; valid
// inputs produce exact rational cost, wage, recapture, break-even and return
// figures, a five-indicator benchmark scorecard against default or caller targets,
// and an overall grade. Only explicit rounding of counts (rounded exits) is done.

const SCOPE_NOTE: seq<char> := "WIOA performance targets and BLS QCEW sector baselines are inputs to this tool; the sector baselines here are the official QCEW Q3 2023 private-sector weekly wage x52, and the WIOA targets are illustrative defaults carried from the Apex page; WIOA levels are negotiated per State (20 CFR 677.190) — supply your State’s negotiated levels via policy_parameters.wioa_targets. Tax recapture is a fixed 30% effective-rate assumption, not a statutory rate. No PII; a pure function of the declared program inputs."
const MSG_NO_INPUT: seq<char> := "pp must be an object of program inputs"
const MSG_BAD_PROGRAM_TYPE: seq<char> := "program_type must be one of adult, dislocated_worker, youth"
const MSG_BAD_SECTOR: seq<char> := "sector must be one of healthcare, manufacturing, construction, it_tech, retail, transportation, finance, education, hospitality, professional, public_admin, other"
const MSG_BAD_BUDGET: seq<char> := "total_budget must be a number greater than 0"
const MSG_BAD_ENROLLED: seq<char> := "participants_enrolled must be a number >= 1"
const MSG_BAD_EXITED: seq<char> := "participants_exited must be null or a number >= 0"
const MSG_BAD_EARNINGS: seq<char> := "median_earnings_q2 must be null or a number >= 0"
const MSG_BAD_TARGETS: seq<char> := "wioa_targets must be an object keyed by program type"
const MSG_BAD_TARGET_KEYS: seq<char> := "wioa_targets keys must be among adult, dislocated_worker, youth"

datatype Num = NFin(r: real) | NAbsent | NBad
datatype MaybeText = NoText | SomeText(t: seq<char>)
datatype TriNum = TAbsent | TFin(r: real) | TBad
datatype TargetVals = TVAbsent | TVBad | TVObj(a0: TriNum, a1: TriNum, a2: TriNum, a3: TriNum, a4: TriNum)
datatype TargetEntry = TargetEntry(key: seq<char>, vals: TargetVals)
datatype TargetsIn = TarAbsent | TarBad | TarObj(entries: seq<TargetEntry>)
datatype In = In(isObj: bool, ptype: MaybeText, sector: MaybeText, budget: Num, enrolled: Num, exited: Num, empQ2: Num, empQ4: Num, medEarn: Num, credRate: Num, skillGain: Num, targets: TargetsIn)
datatype MaybeReal = NoReal | SomeReal(r: real)
datatype MaybeInt = NoInt | SomeInt(i: int)
datatype BenchRow = BenchRow(key: seq<char>, lbl: seq<char>, userVal: MaybeReal, target: real, isEarnings: bool, status: seq<char>)
datatype DomainErr = DomainErr(code: seq<char>, text: seq<char>)
datatype Err = ErrOK | ErrBad(code: seq<char>, text: seq<char>)
datatype Out = Out(programType: MaybeText, sector: MaybeText, costPerParticipant: MaybeReal, employedQ2: MaybeInt, credentialed: MaybeInt, costPerEmployed: MaybeReal, costPerCredential: MaybeReal, benchmarks: seq<BenchRow>, indicatorsScored: int, indicatorsMet: int, indicatorsExceeded: int, annualizedEarnings: MaybeReal, sectorBaseline: MaybeReal, earningsGain: MaybeReal, annualTax: MaybeReal, breakeven: MaybeReal, threeYr: MaybeReal, return3: MaybeReal, grade: MaybeText, gradeSub: MaybeText, refusalReason: MaybeText, domainErrors: seq<DomainErr>, scopeNote: seq<char>, targetsSource: MaybeText)

function Nr(n: Num): real { match n case NFin(r) => r case _ => 0.0 }
function Tr(t: TriNum): real { match t case TFin(r) => r case _ => 0.0 }
function MR(m: MaybeReal): real { match m case SomeReal(r) => r case _ => 0.0 }
function MI(m: MaybeInt): int { match m case SomeInt(i) => i case _ => 0 }
function MT(m: MaybeText): seq<char> { match m case SomeText(t) => t case _ => "" }
function ECode(e: Err): seq<char> { match e case ErrBad(c,t) => c case _ => "" }
function EText(e: Err): seq<char> { match e case ErrBad(c,t) => t case _ => "" }
function TVA0(v: TargetVals): TriNum { match v case TVObj(a0,a1,a2,a3,a4) => a0 case _ => TAbsent }
function TVA1(v: TargetVals): TriNum { match v case TVObj(a0,a1,a2,a3,a4) => a1 case _ => TAbsent }
function TVA2(v: TargetVals): TriNum { match v case TVObj(a0,a1,a2,a3,a4) => a2 case _ => TAbsent }
function TVA3(v: TargetVals): TriNum { match v case TVObj(a0,a1,a2,a3,a4) => a3 case _ => TAbsent }
function TVA4(v: TargetVals): TriNum { match v case TVObj(a0,a1,a2,a3,a4) => a4 case _ => TAbsent }

function PT(p: In): seq<char>
{
  if p.ptype.SomeText? then MT(p.ptype) else ""
}

function Sec(p: In): seq<char>
{
  if p.sector.SomeText? then MT(p.sector) else ""
}

function IsPT(t: MaybeText): bool
{
  t.SomeText? && (MT(t) == "adult" || MT(t) == "dislocated_worker" || MT(t) == "youth")
}

function IsSector(s: MaybeText): bool
{
  s.SomeText? && (MT(s) == "healthcare" || MT(s) == "manufacturing" || MT(s) == "construction" || MT(s) == "it_tech" || MT(s) == "retail" || MT(s) == "transportation" || MT(s) == "finance" || MT(s) == "education" || MT(s) == "hospitality" || MT(s) == "professional" || MT(s) == "public_admin" || MT(s) == "other")
}

function PctTypeBad(n: Num): bool
{
  n.NBad?
}

function PctRangeBad(n: Num): bool
{
  n.NFin? && (Nr(n) < 0.0 || Nr(n) > 100.0)
}

function TriBad(t: TriNum): bool
{
  t.TBad?
}

function TargetEntryErr(e: TargetEntry): seq<char>
{
  if !(e.key == "adult" || e.key == "dislocated_worker" || e.key == "youth") then MSG_BAD_TARGET_KEYS
  else if !e.vals.TVObj? then "wioa_targets." + e.key + " must be an object of the five indicators"
  else if TriBad(TVA0(e.vals)) then "wioa_targets." + e.key + ".empRateQ2 must be a finite number"
  else if TriBad(TVA1(e.vals)) then "wioa_targets." + e.key + ".empRateQ4 must be a finite number"
  else if TriBad(TVA2(e.vals)) then "wioa_targets." + e.key + ".medianEarningsQ2 must be a finite number"
  else if TriBad(TVA3(e.vals)) then "wioa_targets." + e.key + ".credentialRate must be a finite number"
  else if TriBad(TVA4(e.vals)) then "wioa_targets." + e.key + ".skillGainsRate must be a finite number"
  else ""
}

function ImplListErr(es: seq<TargetEntry>): Err
{
  var e0 := if |es| > 0 then TargetEntryErr(es[0]) else "";
  var e1 := if |es| > 1 then TargetEntryErr(es[1]) else "";
  var e2 := if |es| > 2 then TargetEntryErr(es[2]) else "";
  var e3 := if |es| > 3 then TargetEntryErr(es[3]) else "";
  if e0 != "" then ErrBad("REFUSED_BAD_WIOA_TARGETS", e0)
  else if e1 != "" then ErrBad("REFUSED_BAD_WIOA_TARGETS", e1)
  else if e2 != "" then ErrBad("REFUSED_BAD_WIOA_TARGETS", e2)
  else if e3 != "" then ErrBad("REFUSED_BAD_WIOA_TARGETS", e3)
  else ErrOK
}

// Validation result used by the implementation.
function ImplErr(p: In): Err
{
  if !p.isObj then ErrBad("REFUSED_NO_INPUT", MSG_NO_INPUT)
  else if !IsPT(p.ptype) then ErrBad("REFUSED_BAD_PROGRAM_TYPE", MSG_BAD_PROGRAM_TYPE)
  else if !IsSector(p.sector) then ErrBad("REFUSED_BAD_SECTOR", MSG_BAD_SECTOR)
  else if !(p.budget.NFin? && Nr(p.budget) > 0.0) then ErrBad("REFUSED_BAD_BUDGET", MSG_BAD_BUDGET)
  else if !(p.enrolled.NFin? && Nr(p.enrolled) >= 1.0) then ErrBad("REFUSED_BAD_ENROLLED", MSG_BAD_ENROLLED)
  else if !(p.exited.NAbsent? || (p.exited.NFin? && Nr(p.exited) >= 0.0)) then ErrBad("REFUSED_BAD_EXITED", MSG_BAD_EXITED)
  else if PctTypeBad(p.empQ2) then ErrBad("REFUSED_BAD_PCT", "emp_rate_q2 must be null or a number")
  else if PctRangeBad(p.empQ2) then ErrBad("REFUSED_BAD_PCT", "emp_rate_q2 must be between 0 and 100")
  else if PctTypeBad(p.empQ4) then ErrBad("REFUSED_BAD_PCT", "emp_rate_q4 must be null or a number")
  else if PctRangeBad(p.empQ4) then ErrBad("REFUSED_BAD_PCT", "emp_rate_q4 must be between 0 and 100")
  else if PctTypeBad(p.credRate) then ErrBad("REFUSED_BAD_PCT", "credential_rate must be null or a number")
  else if PctRangeBad(p.credRate) then ErrBad("REFUSED_BAD_PCT", "credential_rate must be between 0 and 100")
  else if PctTypeBad(p.skillGain) then ErrBad("REFUSED_BAD_PCT", "skill_gains_rate must be null or a number")
  else if PctRangeBad(p.skillGain) then ErrBad("REFUSED_BAD_PCT", "skill_gains_rate must be between 0 and 100")
  else if p.medEarn.NBad? then ErrBad("REFUSED_BAD_EARNINGS", MSG_BAD_EARNINGS)
  else if p.medEarn.NFin? && Nr(p.medEarn) < 0.0 then ErrBad("REFUSED_BAD_EARNINGS", MSG_BAD_EARNINGS)
  else if p.targets == TarAbsent then ErrOK
  else if p.targets == TarBad then ErrBad("REFUSED_BAD_WIOA_TARGETS", MSG_BAD_TARGETS)
  else ImplListErr(p.targets.entries)
}

function SpecEntryErr(e: TargetEntry): seq<char>
{
  if !(e.key == "adult" || e.key == "dislocated_worker" || e.key == "youth") then MSG_BAD_TARGET_KEYS
  else if !e.vals.TVObj? then "wioa_targets." + e.key + " must be an object of the five indicators"
  else if TVA0(e.vals).TBad? then "wioa_targets." + e.key + ".empRateQ2 must be a finite number"
  else if TVA1(e.vals).TBad? then "wioa_targets." + e.key + ".empRateQ4 must be a finite number"
  else if TVA2(e.vals).TBad? then "wioa_targets." + e.key + ".medianEarningsQ2 must be a finite number"
  else if TVA3(e.vals).TBad? then "wioa_targets." + e.key + ".credentialRate must be a finite number"
  else if TVA4(e.vals).TBad? then "wioa_targets." + e.key + ".skillGainsRate must be a finite number"
  else ""
}

function SpecListErr(es: seq<TargetEntry>): Err
{
  var e0 := if |es| > 0 then SpecEntryErr(es[0]) else "";
  var e1 := if |es| > 1 then SpecEntryErr(es[1]) else "";
  var e2 := if |es| > 2 then SpecEntryErr(es[2]) else "";
  var e3 := if |es| > 3 then SpecEntryErr(es[3]) else "";
  if e0 != "" then ErrBad("REFUSED_BAD_WIOA_TARGETS", e0)
  else if e1 != "" then ErrBad("REFUSED_BAD_WIOA_TARGETS", e1)
  else if e2 != "" then ErrBad("REFUSED_BAD_WIOA_TARGETS", e2)
  else if e3 != "" then ErrBad("REFUSED_BAD_WIOA_TARGETS", e3)
  else ErrOK
}

// The refusal rule restated independently for the contract.
function SpecErr(p: In): Err
{
  if !p.isObj then ErrBad("REFUSED_NO_INPUT", MSG_NO_INPUT)
  else if !(p.ptype.SomeText? && (MT(p.ptype) == "adult" || MT(p.ptype) == "dislocated_worker" || MT(p.ptype) == "youth")) then ErrBad("REFUSED_BAD_PROGRAM_TYPE", MSG_BAD_PROGRAM_TYPE)
  else if !(p.sector.SomeText? && (MT(p.sector) == "healthcare" || MT(p.sector) == "manufacturing" || MT(p.sector) == "construction" || MT(p.sector) == "it_tech" || MT(p.sector) == "retail" || MT(p.sector) == "transportation" || MT(p.sector) == "finance" || MT(p.sector) == "education" || MT(p.sector) == "hospitality" || MT(p.sector) == "professional" || MT(p.sector) == "public_admin" || MT(p.sector) == "other")) then ErrBad("REFUSED_BAD_SECTOR", MSG_BAD_SECTOR)
  else if !(p.budget.NFin? && Nr(p.budget) > 0.0) then ErrBad("REFUSED_BAD_BUDGET", MSG_BAD_BUDGET)
  else if !(p.enrolled.NFin? && Nr(p.enrolled) >= 1.0) then ErrBad("REFUSED_BAD_ENROLLED", MSG_BAD_ENROLLED)
  else if !(p.exited.NAbsent? || (p.exited.NFin? && Nr(p.exited) >= 0.0)) then ErrBad("REFUSED_BAD_EXITED", MSG_BAD_EXITED)
  else if p.empQ2.NBad? then ErrBad("REFUSED_BAD_PCT", "emp_rate_q2 must be null or a number")
  else if p.empQ2.NFin? && (Nr(p.empQ2) < 0.0 || Nr(p.empQ2) > 100.0) then ErrBad("REFUSED_BAD_PCT", "emp_rate_q2 must be between 0 and 100")
  else if p.empQ4.NBad? then ErrBad("REFUSED_BAD_PCT", "emp_rate_q4 must be null or a number")
  else if p.empQ4.NFin? && (Nr(p.empQ4) < 0.0 || Nr(p.empQ4) > 100.0) then ErrBad("REFUSED_BAD_PCT", "emp_rate_q4 must be between 0 and 100")
  else if p.credRate.NBad? then ErrBad("REFUSED_BAD_PCT", "credential_rate must be null or a number")
  else if p.credRate.NFin? && (Nr(p.credRate) < 0.0 || Nr(p.credRate) > 100.0) then ErrBad("REFUSED_BAD_PCT", "credential_rate must be between 0 and 100")
  else if p.skillGain.NBad? then ErrBad("REFUSED_BAD_PCT", "skill_gains_rate must be null or a number")
  else if p.skillGain.NFin? && (Nr(p.skillGain) < 0.0 || Nr(p.skillGain) > 100.0) then ErrBad("REFUSED_BAD_PCT", "skill_gains_rate must be between 0 and 100")
  else if p.medEarn.NBad? then ErrBad("REFUSED_BAD_EARNINGS", MSG_BAD_EARNINGS)
  else if p.medEarn.NFin? && Nr(p.medEarn) < 0.0 then ErrBad("REFUSED_BAD_EARNINGS", MSG_BAD_EARNINGS)
  else if p.targets == TarAbsent then ErrOK
  else if p.targets == TarBad then ErrBad("REFUSED_BAD_WIOA_TARGETS", MSG_BAD_TARGETS)
  else SpecListErr(p.targets.entries)
}

lemma ErrSame(p: In)
  ensures ImplErr(p) == SpecErr(p)
{
}

// Default WIOA targets: index 0 empRateQ2, 1 empRateQ4, 2 medianEarningsQ2, 3 credentialRate, 4 skillGainsRate.
function DefImpl(pt: seq<char>, idx: int): real
{
  if idx == 0 then (if pt == "adult" || pt == "dislocated_worker" then 76.0 else 67.0)
  else if idx == 1 then (if pt == "adult" then 74.0 else if pt == "dislocated_worker" then 73.0 else 72.0)
  else if idx == 2 then (if pt == "adult" then 6200.0 else if pt == "dislocated_worker" then 8100.0 else 3400.0)
  else if idx == 3 then (if pt == "adult" then 53.0 else if pt == "dislocated_worker" then 60.0 else 68.0)
  else (if pt == "adult" then 56.0 else if pt == "dislocated_worker" then 53.0 else 58.0)
}
function DefSpec(pt: seq<char>, idx: int): real
{
  if idx == 0 then (if pt == "adult" || pt == "dislocated_worker" then 76.0 else 67.0)
  else if idx == 1 then (if pt == "adult" then 74.0 else if pt == "dislocated_worker" then 73.0 else 72.0)
  else if idx == 2 then (if pt == "adult" then 6200.0 else if pt == "dislocated_worker" then 8100.0 else 3400.0)
  else if idx == 3 then (if pt == "adult" then 53.0 else if pt == "dislocated_worker" then 60.0 else 68.0)
  else (if pt == "adult" then 56.0 else if pt == "dislocated_worker" then 53.0 else 58.0)
}

function SupAtImpl(es: seq<TargetEntry>, pt: seq<char>, idx: int): MaybeReal
{
  if |es| == 0 then NoReal
  else if es[0].key == pt then
    if es[0].vals.TVObj? then
      var t := if idx == 0 then TVA0(es[0].vals) else if idx == 1 then TVA1(es[0].vals) else if idx == 2 then TVA2(es[0].vals) else if idx == 3 then TVA3(es[0].vals) else TVA4(es[0].vals);
      if t.TFin? then SomeReal(Tr(t)) else NoReal
    else NoReal
  else if |es| > 1 && es[1].key == pt then
    if es[1].vals.TVObj? then
      var t := if idx == 0 then TVA0(es[1].vals) else if idx == 1 then TVA1(es[1].vals) else if idx == 2 then TVA2(es[1].vals) else if idx == 3 then TVA3(es[1].vals) else TVA4(es[1].vals);
      if t.TFin? then SomeReal(Tr(t)) else NoReal
    else NoReal
  else if |es| > 2 && es[2].key == pt then
    if es[2].vals.TVObj? then
      var t := if idx == 0 then TVA0(es[2].vals) else if idx == 1 then TVA1(es[2].vals) else if idx == 2 then TVA2(es[2].vals) else if idx == 3 then TVA3(es[2].vals) else TVA4(es[2].vals);
      if t.TFin? then SomeReal(Tr(t)) else NoReal
    else NoReal
  else NoReal
}
function SupAtSpec(es: seq<TargetEntry>, pt: seq<char>, idx: int): MaybeReal
{
  if |es| == 0 then NoReal
  else if es[0].key == pt then
    if es[0].vals.TVObj? then
      var t := if idx == 0 then TVA0(es[0].vals) else if idx == 1 then TVA1(es[0].vals) else if idx == 2 then TVA2(es[0].vals) else if idx == 3 then TVA3(es[0].vals) else TVA4(es[0].vals);
      if t.TFin? then SomeReal(Tr(t)) else NoReal
    else NoReal
  else if |es| > 1 && es[1].key == pt then
    if es[1].vals.TVObj? then
      var t := if idx == 0 then TVA0(es[1].vals) else if idx == 1 then TVA1(es[1].vals) else if idx == 2 then TVA2(es[1].vals) else if idx == 3 then TVA3(es[1].vals) else TVA4(es[1].vals);
      if t.TFin? then SomeReal(Tr(t)) else NoReal
    else NoReal
  else if |es| > 2 && es[2].key == pt then
    if es[2].vals.TVObj? then
      var t := if idx == 0 then TVA0(es[2].vals) else if idx == 1 then TVA1(es[2].vals) else if idx == 2 then TVA2(es[2].vals) else if idx == 3 then TVA3(es[2].vals) else TVA4(es[2].vals);
      if t.TFin? then SomeReal(Tr(t)) else NoReal
    else NoReal
  else NoReal
}

function SupAt(es: seq<TargetEntry>, pt: seq<char>, idx: int): MaybeReal
  ensures SupAt(es, pt, idx) == SupAtSpec(es, pt, idx)
{
  SupAtImpl(es, pt, idx)
}

function HasSupImpl(es: seq<TargetEntry>, pt: seq<char>): bool
{
  (|es| > 0 && es[0].key == pt && es[0].vals.TVObj?) || (|es| > 1 && es[1].key == pt && es[1].vals.TVObj?) || (|es| > 2 && es[2].key == pt && es[2].vals.TVObj?)
}
function HasSupSpec(es: seq<TargetEntry>, pt: seq<char>): bool
{
  (|es| > 0 && es[0].key == pt && es[0].vals.TVObj?) || (|es| > 1 && es[1].key == pt && es[1].vals.TVObj?) || (|es| > 2 && es[2].key == pt && es[2].vals.TVObj?)
}
function HasSup(es: seq<TargetEntry>, pt: seq<char>): bool
  ensures HasSup(es, pt) == HasSupSpec(es, pt)
{
  HasSupImpl(es, pt)
}

function SelTargetVal(es: seq<TargetEntry>, pt: seq<char>, idx: int): real
{
  var s := SupAt(es, pt, idx);
  if s.SomeReal? then MR(s) else DefImpl(pt, idx)
}

function ValSpec(p: In, idx: int): real
{
  if p.targets.TarObj? then
    var s := SupAtSpec(p.targets.entries, PT(p), idx);
    if s.SomeReal? then MR(s) else DefSpec(PT(p), idx)
  else DefSpec(PT(p), idx)
}

function LabelQ2Impl(pt: seq<char>): seq<char>
{
  if pt == "youth" then "Employment/Education/Training Rate – Q2 (%)" else "Employment Rate – Q2 After Exit (%)"
}
function LabelQ2Spec(pt: seq<char>): seq<char>
{
  if pt == "youth" then "Employment/Education/Training Rate – Q2 (%)" else "Employment Rate – Q2 After Exit (%)"
}
function LabelQ4Impl(pt: seq<char>): seq<char>
{
  if pt == "youth" then "Employment/Education/Training Rate – Q4 (%)" else "Employment Rate – Q4 After Exit (%)"
}
function LabelQ4Spec(pt: seq<char>): seq<char>
{
  if pt == "youth" then "Employment/Education/Training Rate – Q4 (%)" else "Employment Rate – Q4 After Exit (%)"
}
function ImplLabel(pt: seq<char>, idx: int): seq<char>
  ensures ImplLabel(pt, idx) == SpecLabel(pt, idx)
{
  if idx == 0 then LabelQ2Impl(pt) else if idx == 1 then LabelQ4Impl(pt) else if idx == 2 then "Median Earnings – Q2 ($)" else if idx == 3 then "Credential Attainment (%)" else "Measurable Skill Gains (%)"
}
function SpecLabel(pt: seq<char>, idx: int): seq<char>
{
  if idx == 0 then LabelQ2Spec(pt) else if idx == 1 then LabelQ4Spec(pt) else if idx == 2 then "Median Earnings – Q2 ($)" else if idx == 3 then "Credential Attainment (%)" else "Measurable Skill Gains (%)"
}

function BaselineImpl(s: seq<char>): real
{
  if s == "healthcare" then 62452.0 else if s == "manufacturing" then 77844.0 else if s == "construction" then 75036.0 else if s == "it_tech" then 153244.0 else if s == "retail" then 40716.0 else if s == "transportation" then 62972.0 else if s == "finance" then 112476.0 else if s == "education" then 64480.0 else if s == "hospitality" then 28600.0 else if s == "professional" then 114400.0 else if s == "public_admin" then 69940.0 else 69056.0
}
function BaselineSpec(s: seq<char>): real
{
  if s == "healthcare" then 62452.0 else if s == "manufacturing" then 77844.0 else if s == "construction" then 75036.0 else if s == "it_tech" then 153244.0 else if s == "retail" then 40716.0 else if s == "transportation" then 62972.0 else if s == "finance" then 112476.0 else if s == "education" then 64480.0 else if s == "hospitality" then 28600.0 else if s == "professional" then 114400.0 else if s == "public_admin" then 69940.0 else 69056.0
}
function BaselineOf(s: seq<char>): real
  ensures BaselineOf(s) == BaselineSpec(s)
{
  BaselineImpl(s)
}

function RoundCnt(x: real): int
{
  (x + 0.5).Floor
}

function ExitedImpl(p: In): real
{
  if p.exited.NAbsent? then Nr(p.enrolled) else Nr(p.exited)
}
function ExitedSpec(p: In): real
{
  if p.exited.NAbsent? then Nr(p.enrolled) else Nr(p.exited)
}
function EmpQ2Impl(p: In): MaybeInt
{
  if p.empQ2.NFin? then SomeInt(RoundCnt(ExitedImpl(p) * Nr(p.empQ2) / 100.0)) else NoInt
}
function EmpQ2Spec(p: In): MaybeInt
{
  if p.empQ2.NFin? then SomeInt((((ExitedSpec(p) * Nr(p.empQ2) / 100.0) + 0.5).Floor)) else NoInt
}
function CredImpl(p: In): MaybeInt
{
  if p.credRate.NFin? then SomeInt(RoundCnt(ExitedImpl(p) * Nr(p.credRate) / 100.0)) else NoInt
}
function CredSpec(p: In): MaybeInt
{
  if p.credRate.NFin? then SomeInt((((ExitedSpec(p) * Nr(p.credRate) / 100.0) + 0.5).Floor)) else NoInt
}
function CostEmpSpec(p: In): MaybeReal
{
  var e := EmpQ2Spec(p);
  if e.SomeInt? && MI(e) > 0 then SomeReal(Nr(p.budget) / (MI(e) as real)) else NoReal
}
function CostCredSpec(p: In): MaybeReal
{
  var e := CredSpec(p);
  if e.SomeInt? && MI(e) > 0 then SomeReal(Nr(p.budget) / (MI(e) as real)) else NoReal
}
function AnnualSpec(p: In): MaybeReal
{
  if p.medEarn.NFin? then SomeReal(Nr(p.medEarn) * 4.0) else NoReal
}
function GainSpec(p: In): MaybeReal
{
  if p.medEarn.NFin? then SomeReal(Nr(p.medEarn) * 4.0 - BaselineSpec(Sec(p))) else NoReal
}
function TaxSpec(p: In): MaybeReal
{
  var e := EmpQ2Spec(p);
  if e.SomeInt? then
    var per := if p.medEarn.NFin? && Nr(p.medEarn) * 4.0 - BaselineSpec(Sec(p)) > 0.0 then (Nr(p.medEarn) * 4.0 - BaselineSpec(Sec(p))) * 0.30 else 0.0;
    SomeReal((MI(e) as real) * per)
  else NoReal
}
function BreakevenSpec(p: In): MaybeReal
{
  var tr := TaxSpec(p);
  if tr.SomeReal? && MR(tr) > 0.0 then SomeReal(Nr(p.budget) / (MR(tr) / 12.0)) else NoReal
}
function ThreeYrSpec(p: In): MaybeReal
{
  var tr := TaxSpec(p);
  if tr.SomeReal? then SomeReal(MR(tr) * 3.0 - Nr(p.budget)) else NoReal
}
function ReturnSpec(p: In): MaybeReal
{
  var tr := TaxSpec(p);
  if tr.SomeReal? && Nr(p.budget) != 0.0 then SomeReal(MR(tr) * 3.0 / Nr(p.budget)) else NoReal
}

function CostEmpImpl(p: In): MaybeReal
{
  var e := EmpQ2Impl(p);
  if e.SomeInt? && MI(e) > 0 then SomeReal(Nr(p.budget) / (MI(e) as real)) else NoReal
}
function CostCredImpl(p: In): MaybeReal
{
  var e := CredImpl(p);
  if e.SomeInt? && MI(e) > 0 then SomeReal(Nr(p.budget) / (MI(e) as real)) else NoReal
}
function AnnualImpl(p: In): MaybeReal
{
  if p.medEarn.NFin? then SomeReal(Nr(p.medEarn) * 4.0) else NoReal
}
function GainImpl(p: In): MaybeReal
{
  if p.medEarn.NFin? then SomeReal(Nr(p.medEarn) * 4.0 - BaselineImpl(Sec(p))) else NoReal
}
function TaxImpl(p: In): MaybeReal
{
  var e := EmpQ2Impl(p);
  if e.SomeInt? then
    var per := if p.medEarn.NFin? && Nr(p.medEarn) * 4.0 - BaselineImpl(Sec(p)) > 0.0 then (Nr(p.medEarn) * 4.0 - BaselineImpl(Sec(p))) * 0.30 else 0.0;
    SomeReal((MI(e) as real) * per)
  else NoReal
}
function BreakevenImpl(p: In): MaybeReal
{
  var tr := TaxImpl(p);
  if tr.SomeReal? && MR(tr) > 0.0 then SomeReal(Nr(p.budget) / (MR(tr) / 12.0)) else NoReal
}
function ThreeYrImpl(p: In): MaybeReal
{
  var tr := TaxImpl(p);
  if tr.SomeReal? then SomeReal(MR(tr) * 3.0 - Nr(p.budget)) else NoReal
}
function ReturnImpl(p: In): MaybeReal
{
  var tr := TaxImpl(p);
  if tr.SomeReal? && Nr(p.budget) != 0.0 then SomeReal(MR(tr) * 3.0 / Nr(p.budget)) else NoReal
}

function BenchStatusImpl(u: MaybeReal, target: real, isEarnings: bool): seq<char>
{
  if u.NoReal? then "na"
  else if isEarnings then (if MR(u) >= target * 1.05 then "exceeds" else if MR(u) >= target then "meets" else "below")
  else (if MR(u) >= target + 2.0 then "exceeds" else if MR(u) >= target - 1.0 then "meets" else "below")
}

function UserVal(n: Num): MaybeReal
{
  if n.NFin? then SomeReal(Nr(n)) else NoReal
}

function BenchRows(p: In): seq<BenchRow>
{
  var pt := PT(p);
  var es := if p.targets.TarObj? then p.targets.entries else [];
  var t0 := SelTargetVal(es, pt, 0);
  var t1 := SelTargetVal(es, pt, 1);
  var t2 := SelTargetVal(es, pt, 2);
  var t3 := SelTargetVal(es, pt, 3);
  var t4 := SelTargetVal(es, pt, 4);
  var u0 := UserVal(p.empQ2);
  var u1 := UserVal(p.empQ4);
  var u2 := UserVal(p.medEarn);
  var u3 := UserVal(p.credRate);
  var u4 := UserVal(p.skillGain);
  [
    BenchRow("emp_rate_q2", ImplLabel(pt, 0), u0, t0, false, BenchStatusImpl(u0, t0, false)),
    BenchRow("emp_rate_q4", ImplLabel(pt, 1), u1, t1, false, BenchStatusImpl(u1, t1, false)),
    BenchRow("median_earnings_q2", ImplLabel(pt, 2), u2, t2, true, BenchStatusImpl(u2, t2, true)),
    BenchRow("credential_rate", ImplLabel(pt, 3), u3, t3, false, BenchStatusImpl(u3, t3, false)),
    BenchRow("skill_gains_rate", ImplLabel(pt, 4), u4, t4, false, BenchStatusImpl(u4, t4, false))
  ]
}

function GradeFrom(r: MaybeReal, scored: int, met: int): MaybeText
{
  if r.SomeReal? && scored > 0 then
    if MR(r) >= 2.0 && met >= 4 then SomeText("Excellent")
    else if MR(r) >= 1.5 && met >= 3 then SomeText("Strong")
    else if MR(r) >= 1.0 && met >= 2 then SomeText("Moderate")
    else SomeText("Below Target")
  else if scored > 0 then SomeText("Scored")
  else SomeText("Pending Data")
}
function GradeSubFrom(r: MaybeReal, scored: int, met: int): MaybeText
{
  if r.SomeReal? && scored > 0 then
    if MR(r) >= 2.0 && met >= 4 then SomeText("Strong taxpayer return with benchmark-exceeding outcomes")
    else if MR(r) >= 1.5 && met >= 3 then SomeText("Above-average return with solid WIOA benchmark performance")
    else if MR(r) >= 1.0 && met >= 2 then SomeText("Positive return; selected benchmarks need improvement")
    else SomeText("Program may benefit from a strategic review")
  else if scored > 0 then SomeText("Enter median earnings to unlock full ROI grade")
  else SomeText("Enter outcome metrics to generate benchmark comparison")
}

function RefusedOut(code: seq<char>, text: seq<char>): Out
{
  Out(NoText, NoText, NoReal, NoInt, NoInt, NoReal, NoReal, [], 0, 0, 0, NoReal, NoReal, NoReal, NoReal, NoReal, NoReal, NoReal, NoText, NoText, SomeText(code), [DomainErr(code, text)], SCOPE_NOTE, NoText)
}

function BuildSuccess(p: In): Out
{
  var pt := PT(p);
  var sx := BaselineImpl(Sec(p));
  var e2 := EmpQ2Impl(p);
  var cr := CredImpl(p);
  var rows := BenchRows(p);
  var scored := (if rows[0].status != "na" then 1 else 0) + (if rows[1].status != "na" then 1 else 0) + (if rows[2].status != "na" then 1 else 0) + (if rows[3].status != "na" then 1 else 0) + (if rows[4].status != "na" then 1 else 0);
  var met := (if rows[0].status == "exceeds" || rows[0].status == "meets" then 1 else 0) + (if rows[1].status == "exceeds" || rows[1].status == "meets" then 1 else 0) + (if rows[2].status == "exceeds" || rows[2].status == "meets" then 1 else 0) + (if rows[3].status == "exceeds" || rows[3].status == "meets" then 1 else 0) + (if rows[4].status == "exceeds" || rows[4].status == "meets" then 1 else 0);
  var exc := (if rows[0].status == "exceeds" then 1 else 0) + (if rows[1].status == "exceeds" then 1 else 0) + (if rows[2].status == "exceeds" then 1 else 0) + (if rows[3].status == "exceeds" then 1 else 0) + (if rows[4].status == "exceeds" then 1 else 0);
  var tr := TaxImpl(p);
  var source := if p.targets.TarObj? && HasSup(p.targets.entries, pt) then SomeText("caller") else SomeText("apex_defaults");
  var cpp := if Nr(p.enrolled) != 0.0 then SomeReal(Nr(p.budget) / Nr(p.enrolled)) else NoReal;
  Out(SomeText(pt), SomeText(Sec(p)), cpp, e2, cr, CostEmpImpl(p), CostCredImpl(p), rows, scored, met, exc, AnnualImpl(p), SomeReal(sx), GainImpl(p), tr, BreakevenImpl(p), ThreeYrImpl(p), ReturnImpl(p), GradeFrom(ReturnImpl(p), scored, met), GradeSubFrom(ReturnImpl(p), scored, met), NoText, [], SCOPE_NOTE, source)
}

function ComputeImpl(p: In): Out
{
  var e := ImplErr(p);
  if e.ErrBad? then RefusedOut(ECode(e), EText(e)) else BuildSuccess(p)
}

function SpecScored(p: In): int
{
  (if p.empQ2.NFin? then 1 else 0) + (if p.empQ4.NFin? then 1 else 0) + (if p.medEarn.NFin? then 1 else 0) + (if p.credRate.NFin? then 1 else 0) + (if p.skillGain.NFin? then 1 else 0)
}
function SpecMet(p: In): int
{
  (if p.empQ2.NFin? && Nr(p.empQ2) >= ValSpec(p, 0) - 1.0 then 1 else 0) + (if p.empQ4.NFin? && Nr(p.empQ4) >= ValSpec(p, 1) - 1.0 then 1 else 0) + (if p.medEarn.NFin? && Nr(p.medEarn) >= ValSpec(p, 2) then 1 else 0) + (if p.credRate.NFin? && Nr(p.credRate) >= ValSpec(p, 3) - 1.0 then 1 else 0) + (if p.skillGain.NFin? && Nr(p.skillGain) >= ValSpec(p, 4) - 1.0 then 1 else 0)
}
function SpecExceeds(p: In): int
{
  (if p.empQ2.NFin? && Nr(p.empQ2) >= ValSpec(p, 0) + 2.0 then 1 else 0) + (if p.empQ4.NFin? && Nr(p.empQ4) >= ValSpec(p, 1) + 2.0 then 1 else 0) + (if p.medEarn.NFin? && Nr(p.medEarn) >= ValSpec(p, 2) * 1.05 then 1 else 0) + (if p.credRate.NFin? && Nr(p.credRate) >= ValSpec(p, 3) + 2.0 then 1 else 0) + (if p.skillGain.NFin? && Nr(p.skillGain) >= ValSpec(p, 4) + 2.0 then 1 else 0)
}

lemma CalcSame(p: In)
  ensures EmpQ2Impl(p) == EmpQ2Spec(p)
  ensures CredImpl(p) == CredSpec(p)
  ensures CostEmpImpl(p) == CostEmpSpec(p)
  ensures CostCredImpl(p) == CostCredSpec(p)
  ensures AnnualImpl(p) == AnnualSpec(p)
  ensures GainImpl(p) == GainSpec(p)
  ensures TaxImpl(p) == TaxSpec(p)
  ensures BreakevenImpl(p) == BreakevenSpec(p)
  ensures ThreeYrImpl(p) == ThreeYrSpec(p)
  ensures ReturnImpl(p) == ReturnSpec(p)
{
}

method TwinCompute(p: In) returns (o: Out)
  ensures o.programType == (if ImplErr(p) == ErrOK then SomeText(PT(p)) else NoText)
  ensures o.sector == (if ImplErr(p) == ErrOK then SomeText(Sec(p)) else NoText)
  ensures o.costPerParticipant == (if ImplErr(p) == ErrOK then SomeReal(Nr(p.budget) / Nr(p.enrolled)) else NoReal)
  ensures o.employedQ2 == (if ImplErr(p) == ErrOK then (if p.empQ2.NFin? then SomeInt((((ExitedSpec(p) * Nr(p.empQ2) / 100.0) + 0.5).Floor)) else NoInt) else NoInt)
  ensures o.credentialed == (if ImplErr(p) == ErrOK then (if p.credRate.NFin? then SomeInt((((ExitedSpec(p) * Nr(p.credRate) / 100.0) + 0.5).Floor)) else NoInt) else NoInt)
  ensures o.costPerEmployed == (if ImplErr(p) == ErrOK then (if p.empQ2.NFin? && ((((ExitedSpec(p) * Nr(p.empQ2) / 100.0) + 0.5).Floor)) > 0 then SomeReal(Nr(p.budget) / (((((ExitedSpec(p) * Nr(p.empQ2) / 100.0) + 0.5).Floor)) as real)) else NoReal) else NoReal)
  ensures o.costPerCredential == (if ImplErr(p) == ErrOK then (if p.credRate.NFin? && ((((ExitedSpec(p) * Nr(p.credRate) / 100.0) + 0.5).Floor)) > 0 then SomeReal(Nr(p.budget) / (((((ExitedSpec(p) * Nr(p.credRate) / 100.0) + 0.5).Floor)) as real)) else NoReal) else NoReal)
  ensures o.benchmarks == (if ImplErr(p) == ErrOK then [BenchRow("emp_rate_q2", SpecLabel(PT(p), 0), (if p.empQ2.NFin? then SomeReal(Nr(p.empQ2)) else NoReal), ValSpec(p, 0), false, (if !p.empQ2.NFin? then "na" else if Nr(p.empQ2) >= ValSpec(p, 0) + 2.0 then "exceeds" else if Nr(p.empQ2) >= ValSpec(p, 0) - 1.0 then "meets" else "below")), BenchRow("emp_rate_q4", SpecLabel(PT(p), 1), (if p.empQ4.NFin? then SomeReal(Nr(p.empQ4)) else NoReal), ValSpec(p, 1), false, (if !p.empQ4.NFin? then "na" else if Nr(p.empQ4) >= ValSpec(p, 1) + 2.0 then "exceeds" else if Nr(p.empQ4) >= ValSpec(p, 1) - 1.0 then "meets" else "below")), BenchRow("median_earnings_q2", SpecLabel(PT(p), 2), (if p.medEarn.NFin? then SomeReal(Nr(p.medEarn)) else NoReal), ValSpec(p, 2), true, (if !p.medEarn.NFin? then "na" else if Nr(p.medEarn) >= ValSpec(p, 2) * 1.05 then "exceeds" else if Nr(p.medEarn) >= ValSpec(p, 2) then "meets" else "below")), BenchRow("credential_rate", SpecLabel(PT(p), 3), (if p.credRate.NFin? then SomeReal(Nr(p.credRate)) else NoReal), ValSpec(p, 3), false, (if !p.credRate.NFin? then "na" else if Nr(p.credRate) >= ValSpec(p, 3) + 2.0 then "exceeds" else if Nr(p.credRate) >= ValSpec(p, 3) - 1.0 then "meets" else "below")), BenchRow("skill_gains_rate", SpecLabel(PT(p), 4), (if p.skillGain.NFin? then SomeReal(Nr(p.skillGain)) else NoReal), ValSpec(p, 4), false, (if !p.skillGain.NFin? then "na" else if Nr(p.skillGain) >= ValSpec(p, 4) + 2.0 then "exceeds" else if Nr(p.skillGain) >= ValSpec(p, 4) - 1.0 then "meets" else "below"))] else [])
  ensures o.indicatorsScored == (if ImplErr(p) == ErrOK then SpecScored(p) else 0)
  ensures o.indicatorsMet == (if ImplErr(p) == ErrOK then SpecMet(p) else 0)
  ensures o.indicatorsExceeded == (if ImplErr(p) == ErrOK then SpecExceeds(p) else 0)
  ensures o.annualizedEarnings == (if ImplErr(p) == ErrOK then (if p.medEarn.NFin? then SomeReal(Nr(p.medEarn) * 4.0) else NoReal) else NoReal)
  ensures o.sectorBaseline == (if ImplErr(p) == ErrOK then SomeReal(BaselineOf(Sec(p))) else NoReal)
  ensures o.earningsGain == (if ImplErr(p) == ErrOK then (if p.medEarn.NFin? then SomeReal(Nr(p.medEarn) * 4.0 - BaselineOf(Sec(p))) else NoReal) else NoReal)
  ensures o.annualTax == (if ImplErr(p) == ErrOK then TaxSpec(p) else NoReal)
  ensures o.breakeven == (if ImplErr(p) == ErrOK then BreakevenSpec(p) else NoReal)
  ensures o.threeYr == (if ImplErr(p) == ErrOK then ThreeYrSpec(p) else NoReal)
  ensures o.return3 == (if ImplErr(p) == ErrOK then ReturnSpec(p) else NoReal)
  ensures o.grade == (if ImplErr(p) == ErrOK then (if ReturnSpec(p).SomeReal? && SpecScored(p) > 0 then (if MR(ReturnSpec(p)) >= 2.0 && SpecMet(p) >= 4 then SomeText("Excellent") else if MR(ReturnSpec(p)) >= 1.5 && SpecMet(p) >= 3 then SomeText("Strong") else if MR(ReturnSpec(p)) >= 1.0 && SpecMet(p) >= 2 then SomeText("Moderate") else SomeText("Below Target")) else if SpecScored(p) > 0 then SomeText("Scored") else SomeText("Pending Data")) else NoText)
  ensures o.gradeSub == (if ImplErr(p) == ErrOK then (if ReturnSpec(p).SomeReal? && SpecScored(p) > 0 then (if MR(ReturnSpec(p)) >= 2.0 && SpecMet(p) >= 4 then SomeText("Strong taxpayer return with benchmark-exceeding outcomes") else if MR(ReturnSpec(p)) >= 1.5 && SpecMet(p) >= 3 then SomeText("Above-average return with solid WIOA benchmark performance") else if MR(ReturnSpec(p)) >= 1.0 && SpecMet(p) >= 2 then SomeText("Positive return; selected benchmarks need improvement") else SomeText("Program may benefit from a strategic review")) else if SpecScored(p) > 0 then SomeText("Enter median earnings to unlock full ROI grade") else SomeText("Enter outcome metrics to generate benchmark comparison")) else NoText)
  ensures o.refusalReason == (if ImplErr(p) == ErrOK then NoText else if SpecErr(p).ErrBad? then SomeText(ECode(SpecErr(p))) else NoText)
  ensures o.domainErrors == (if ImplErr(p) == ErrOK then [] else if SpecErr(p).ErrBad? then [DomainErr(ECode(SpecErr(p)), EText(SpecErr(p)))] else [])
  ensures o.scopeNote == SCOPE_NOTE
  ensures o.targetsSource == (if ImplErr(p) == ErrOK then (if p.targets.TarObj? && HasSupSpec(p.targets.entries, PT(p)) then SomeText("caller") else SomeText("apex_defaults")) else NoText)
{
  ErrSame(p);
  CalcSame(p);
  o := ComputeImpl(p);
}

method TwinComputeFull(p: In) returns (o: Out)
{
  o := TwinCompute(p);
}

method AssertSpec(p: In) returns (o: Out)
{
  o := TwinCompute(p);
  assert o.programType == (if ImplErr(p) == ErrOK then SomeText(PT(p)) else NoText);
  assert o.sector == (if ImplErr(p) == ErrOK then SomeText(Sec(p)) else NoText);
  assert o.costPerParticipant == (if ImplErr(p) == ErrOK then SomeReal(Nr(p.budget) / Nr(p.enrolled)) else NoReal);
  assert o.employedQ2 == (if ImplErr(p) == ErrOK then (if p.empQ2.NFin? then SomeInt((((ExitedSpec(p) * Nr(p.empQ2) / 100.0) + 0.5).Floor)) else NoInt) else NoInt);
  assert o.credentialed == (if ImplErr(p) == ErrOK then (if p.credRate.NFin? then SomeInt((((ExitedSpec(p) * Nr(p.credRate) / 100.0) + 0.5).Floor)) else NoInt) else NoInt);
  assert o.costPerEmployed == (if ImplErr(p) == ErrOK then (if p.empQ2.NFin? && ((((ExitedSpec(p) * Nr(p.empQ2) / 100.0) + 0.5).Floor)) > 0 then SomeReal(Nr(p.budget) / (((((ExitedSpec(p) * Nr(p.empQ2) / 100.0) + 0.5).Floor)) as real)) else NoReal) else NoReal);
  assert o.costPerCredential == (if ImplErr(p) == ErrOK then (if p.credRate.NFin? && ((((ExitedSpec(p) * Nr(p.credRate) / 100.0) + 0.5).Floor)) > 0 then SomeReal(Nr(p.budget) / (((((ExitedSpec(p) * Nr(p.credRate) / 100.0) + 0.5).Floor)) as real)) else NoReal) else NoReal);
  assert o.benchmarks == (if ImplErr(p) == ErrOK then [BenchRow("emp_rate_q2", SpecLabel(PT(p), 0), (if p.empQ2.NFin? then SomeReal(Nr(p.empQ2)) else NoReal), ValSpec(p, 0), false, (if !p.empQ2.NFin? then "na" else if Nr(p.empQ2) >= ValSpec(p, 0) + 2.0 then "exceeds" else if Nr(p.empQ2) >= ValSpec(p, 0) - 1.0 then "meets" else "below")), BenchRow("emp_rate_q4", SpecLabel(PT(p), 1), (if p.empQ4.NFin? then SomeReal(Nr(p.empQ4)) else NoReal), ValSpec(p, 1), false, (if !p.empQ4.NFin? then "na" else if Nr(p.empQ4) >= ValSpec(p, 1) + 2.0 then "exceeds" else if Nr(p.empQ4) >= ValSpec(p, 1) - 1.0 then "meets" else "below")), BenchRow("median_earnings_q2", SpecLabel(PT(p), 2), (if p.medEarn.NFin? then SomeReal(Nr(p.medEarn)) else NoReal), ValSpec(p, 2), true, (if !p.medEarn.NFin? then "na" else if Nr(p.medEarn) >= ValSpec(p, 2) * 1.05 then "exceeds" else if Nr(p.medEarn) >= ValSpec(p, 2) then "meets" else "below")), BenchRow("credential_rate", SpecLabel(PT(p), 3), (if p.credRate.NFin? then SomeReal(Nr(p.credRate)) else NoReal), ValSpec(p, 3), false, (if !p.credRate.NFin? then "na" else if Nr(p.credRate) >= ValSpec(p, 3) + 2.0 then "exceeds" else if Nr(p.credRate) >= ValSpec(p, 3) - 1.0 then "meets" else "below")), BenchRow("skill_gains_rate", SpecLabel(PT(p), 4), (if p.skillGain.NFin? then SomeReal(Nr(p.skillGain)) else NoReal), ValSpec(p, 4), false, (if !p.skillGain.NFin? then "na" else if Nr(p.skillGain) >= ValSpec(p, 4) + 2.0 then "exceeds" else if Nr(p.skillGain) >= ValSpec(p, 4) - 1.0 then "meets" else "below"))] else []);
  assert o.indicatorsScored == (if ImplErr(p) == ErrOK then SpecScored(p) else 0);
  assert o.indicatorsMet == (if ImplErr(p) == ErrOK then SpecMet(p) else 0);
  assert o.indicatorsExceeded == (if ImplErr(p) == ErrOK then SpecExceeds(p) else 0);
  assert o.annualizedEarnings == (if ImplErr(p) == ErrOK then (if p.medEarn.NFin? then SomeReal(Nr(p.medEarn) * 4.0) else NoReal) else NoReal);
  assert o.sectorBaseline == (if ImplErr(p) == ErrOK then SomeReal(BaselineOf(Sec(p))) else NoReal);
  assert o.earningsGain == (if ImplErr(p) == ErrOK then (if p.medEarn.NFin? then SomeReal(Nr(p.medEarn) * 4.0 - BaselineOf(Sec(p))) else NoReal) else NoReal);
  assert o.annualTax == (if ImplErr(p) == ErrOK then TaxSpec(p) else NoReal);
  assert o.breakeven == (if ImplErr(p) == ErrOK then BreakevenSpec(p) else NoReal);
  assert o.threeYr == (if ImplErr(p) == ErrOK then ThreeYrSpec(p) else NoReal);
  assert o.return3 == (if ImplErr(p) == ErrOK then ReturnSpec(p) else NoReal);
  assert o.grade == (if ImplErr(p) == ErrOK then (if ReturnSpec(p).SomeReal? && SpecScored(p) > 0 then (if MR(ReturnSpec(p)) >= 2.0 && SpecMet(p) >= 4 then SomeText("Excellent") else if MR(ReturnSpec(p)) >= 1.5 && SpecMet(p) >= 3 then SomeText("Strong") else if MR(ReturnSpec(p)) >= 1.0 && SpecMet(p) >= 2 then SomeText("Moderate") else SomeText("Below Target")) else if SpecScored(p) > 0 then SomeText("Scored") else SomeText("Pending Data")) else NoText);
  assert o.gradeSub == (if ImplErr(p) == ErrOK then (if ReturnSpec(p).SomeReal? && SpecScored(p) > 0 then (if MR(ReturnSpec(p)) >= 2.0 && SpecMet(p) >= 4 then SomeText("Strong taxpayer return with benchmark-exceeding outcomes") else if MR(ReturnSpec(p)) >= 1.5 && SpecMet(p) >= 3 then SomeText("Above-average return with solid WIOA benchmark performance") else if MR(ReturnSpec(p)) >= 1.0 && SpecMet(p) >= 2 then SomeText("Positive return; selected benchmarks need improvement") else SomeText("Program may benefit from a strategic review")) else if SpecScored(p) > 0 then SomeText("Enter median earnings to unlock full ROI grade") else SomeText("Enter outcome metrics to generate benchmark comparison")) else NoText);
  assert o.refusalReason == (if ImplErr(p) == ErrOK then NoText else if SpecErr(p).ErrBad? then SomeText(ECode(SpecErr(p))) else NoText);
  assert o.domainErrors == (if ImplErr(p) == ErrOK then [] else if SpecErr(p).ErrBad? then [DomainErr(ECode(SpecErr(p)), EText(SpecErr(p)))] else []);
  assert o.scopeNote == SCOPE_NOTE;
  assert o.targetsSource == (if ImplErr(p) == ErrOK then (if p.targets.TarObj? && HasSupSpec(p.targets.entries, PT(p)) then SomeText("caller") else SomeText("apex_defaults")) else NoText);
}

lemma WitnessManifestExample()
{
  var p := In(true, SomeText("adult"), SomeText("manufacturing"), NFin(500000.0), NFin(150.0), NFin(120.0), NFin(76.0), NFin(74.0), NFin(6200.0), NFin(53.0), NFin(56.0), TarAbsent);
  var o := ComputeImpl(p);
  assert o.employedQ2 == SomeInt(91);
  assert o.credentialed == SomeInt(64);
  assert o.indicatorsScored == 5;
  assert o.indicatorsMet == 5;
  assert o.indicatorsExceeded == 0;
  assert o.grade == SomeText("Below Target");
  assert o.return3 == SomeReal(0.0);
  assert o.targetsSource == SomeText("apex_defaults");
}

lemma WitnessCallerTargets()
{
  var p := In(true, SomeText("adult"), SomeText("manufacturing"), NFin(500000.0), NFin(150.0), NFin(120.0), NFin(76.0), NFin(74.0), NFin(6200.0), NFin(53.0), NFin(56.0), TarObj([TargetEntry("adult", TVObj(TFin(50.0), TFin(50.0), TFin(2000.0), TFin(30.0), TFin(30.0)))]));
  var o := ComputeImpl(p);
  assert o.targetsSource == SomeText("caller");
  assert |o.benchmarks| == 5;
  assert o.benchmarks[0].target == 50.0;
  assert o.benchmarks[0].status == "exceeds";
  assert o.benchmarks[1].target == 50.0;
  assert o.benchmarks[2].target == 2000.0;
  assert o.indicatorsExceeded == 5;
}

lemma WitnessRefusalAndRounding()
{
  var bad := In(true, SomeText("adult"), SomeText("manufacturing"), NFin(0.0), NFin(150.0), NAbsent, NFin(76.0), NAbsent, NAbsent, NAbsent, NAbsent, TarAbsent);
  var o1 := ComputeImpl(bad);
  assert o1.refusalReason == SomeText("REFUSED_BAD_BUDGET");
  assert o1.domainErrors == [DomainErr("REFUSED_BAD_BUDGET", MSG_BAD_BUDGET)];
  assert |o1.benchmarks| == 0;
  var ok := In(true, SomeText("youth"), SomeText("retail"), NFin(1000.0), NFin(1.0), NFin(1.0), NAbsent, NFin(74.0), NAbsent, NAbsent, NAbsent, TarAbsent);
  var o2 := ComputeImpl(ok);
  assert o2.grade == SomeText("Scored");
  var ok2 := In(true, SomeText("youth"), SomeText("retail"), NFin(1000.0), NFin(1.0), NFin(1.0), NFin(50.0), NAbsent, NAbsent, NAbsent, NAbsent, TarAbsent);
  var o3 := ComputeImpl(ok2);
  assert o3.employedQ2 == SomeInt(1);
}
