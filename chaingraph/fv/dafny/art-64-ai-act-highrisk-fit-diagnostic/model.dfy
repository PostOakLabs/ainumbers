// Exact-rational twin of the EU AI Act Wave-15 fit diagnostic. All defaults,
// scoring, verdicts, routing and flags are decided here; the JS driver only
// converts JSON values into RawIn slots and shapes the Dafny output.
datatype PP = PPNone | PPBorderline | PPLikely | PPWrong
datatype Lit = LitInPlace | LitPartial | LitNone | LitWrong
datatype Gpai = GpaiNone | GpaiPlain | GpaiSystemic | GpaiWrong
datatype Match = ClearHigh | Borderline | OutOfScope | MatchWrong
datatype Role = RBoth | RProvider | RDeployer | RGpaiProvider | RWrong
datatype Readiness = RFull | RPartial | RNone | ReadinessWrong
datatype Fria = FriaComplete | FriaPartial | FriaNotStarted | FriaWrong
datatype Pm = PmDefined | PmPartial | PmNone
datatype Framework = Fw262 | Fw117 | FwPartial | FwNone
datatype UseCase = UcCredit | UcInsurance | UcFinancial | UcFraud | UcOther

datatype PPVerdict = PPPass | PPWarn | PPCritical
datatype GpaiApp = GpaiNA | GpaiApply | GpaiSystemicApply
datatype HRVerdict = HRHigh | HRBorder | HROut
datatype Basis = BasisCredit | BasisInsurance | BasisFinancial | BasisFraud | BasisOther
datatype Letter = GA | GB | GC | GD | GF
datatype Dim = Dim(score: real, grade: Letter)
datatype DoNow = DProhibited | DLiteracy | DGpai | DDora | DFairness
datatype Prep = PClass | PArticles | PFria | PMonitor
datatype Rec = RFit | RGpai | RResilience | RConformity | RFria | RFairness | RCredit | RAudit
datatype Flag = FProhibitedRisk | FProhibitedBorderline | FNoLiteracy | FGpaiSystemic | FHighRisk | FNoFria | FTechDoc

datatype RawStr = RawStr(present: bool, text: seq<char>, isStr: bool)
datatype RawIn = RawIn(ppRaw: RawStr, litRaw: RawStr, gpaiRaw: RawStr, ucRaw: RawStr,
                       matchRaw: RawStr, roleRaw: RawStr, rmRaw: RawStr, dgRaw: RawStr,
                       tdRaw: RawStr, loRaw: RawStr, frRaw: RawStr, pmRaw: RawStr,
                       mrfRaw: RawStr)

datatype Out = Out(ppVerdict: PPVerdict, literacyGrade: Letter, gpaiApp: GpaiApp,
                   hrVerdict: HRVerdict, basis: Basis, role: Role,
                   dimProhibited: Dim, dimLiteracy: Dim, dimGpai: Dim, dimClassification: Dim,
                   dimRole: Dim, dimArticles: Dim, dimDeployer: Dim, dimMaturity: Dim,
                   overall: real, overallGrade: Letter, doNow: seq<DoNow>, prepare: seq<Prep>,
                   primary: Rec, secondary: seq<Rec>, flags: seq<Flag>)

// ── Input folding: absent and unrecognised values map to the kernel fallback ──
// RawStr.present means the value is not null/undefined; isStr means typeof string;
// text is the value itself for a string or JS String(value) for another present value.
function {:opaque} ToPP(r: RawStr): PP
{
  if !r.present then PPNone
  else if r.isStr && r.text == "likely" then PPLikely
  else if r.isStr && r.text == "borderline" then PPBorderline
  else if r.isStr && r.text == "none" then PPNone
  else PPWrong
}

function {:opaque} ToLit(r: RawStr): Lit
{
  if !r.present then LitNone
  else if r.isStr && r.text == "in-place" then LitInPlace
  else if r.isStr && r.text == "partial" then LitPartial
  else if r.isStr && r.text == "none" then LitNone
  else LitWrong
}

function {:opaque} ToGpai(r: RawStr): Gpai
{
  if !r.present then GpaiNone
  else if r.isStr && r.text == "GPAI-systemic" then GpaiSystemic
  else if r.isStr && r.text == "GPAI" then GpaiPlain
  else if r.isStr && r.text == "none" then GpaiNone
  else GpaiWrong
}

function {:opaque} ToUseCase(r: RawStr): UseCase
{
  if !r.present then UcOther
  else if r.isStr && r.text == "credit-scoring" then UcCredit
  else if r.isStr && r.text == "insurance-pricing" then UcInsurance
  else if r.isStr && r.text == "financial-standing" then UcFinancial
  else if r.isStr && r.text == "fraud-AML" then UcFraud
  else UcOther
}

function {:opaque} ToMatch(r: RawStr): Match
{
  if !r.present then OutOfScope
  else if r.isStr && r.text == "clear-high-risk" then ClearHigh
  else if r.isStr && r.text == "borderline" then Borderline
  else if r.isStr && r.text == "out-of-scope" then OutOfScope
  else MatchWrong
}

function {:opaque} ToRole(r: RawStr): Role
{
  if !r.present then RDeployer
  else if r.isStr && r.text == "both" then RBoth
  else if r.isStr && r.text == "provider" then RProvider
  else if r.isStr && r.text == "GPAI-provider" then RGpaiProvider
  else if r.isStr && r.text == "deployer" then RDeployer
  else RWrong
}

function {:opaque} ToReadiness(r: RawStr): Readiness
{
  if !r.present then RNone
  else if r.isStr && r.text == "full" then RFull
  else if r.isStr && r.text == "partial" then RPartial
  else if r.isStr && r.text == "none" then RNone
  else ReadinessWrong
}

function {:opaque} ToFria(r: RawStr): Fria
{
  if !r.present then FriaNotStarted
  else if r.isStr && r.text == "complete" then FriaComplete
  else if r.isStr && r.text == "partial" then FriaPartial
  else if r.isStr && r.text == "not-started" then FriaNotStarted
  else FriaWrong
}

function {:opaque} ToPm(r: RawStr): Pm
{
  if !r.present then PmNone
  else if r.isStr && r.text == "defined" then PmDefined
  else if r.isStr && r.text == "partial" then PmPartial
  else PmNone
}

function {:opaque} ToFramework(r: RawStr): Framework
{
  if !r.present then FwNone
  else if r.isStr && r.text == "SR-26-2-aligned" then Fw262
  else if r.isStr && r.text == "SR-11-7-aligned" then Fw117
  else if r.isStr && r.text == "partial" then FwPartial
  else FwNone
}

// ── Exact scoring tables ──
function {:opaque} PPScore(x: PP): int
  ensures 0 <= PPScore(x) && PPScore(x) <= 4
{ match x case PPNone => 4 case PPBorderline => 2 case PPLikely => 0 case PPWrong => 0 }

function {:opaque} LitScore(x: Lit): int
  ensures 0 <= LitScore(x) && LitScore(x) <= 4
{ match x case LitInPlace => 4 case LitPartial => 2 case LitNone => 0 case LitWrong => 0 }

function {:opaque} GpaiScore(x: Gpai): int
  ensures 0 <= GpaiScore(x) && GpaiScore(x) <= 4
{ match x case GpaiNone => 4 case GpaiPlain => 2 case GpaiSystemic => 0 case GpaiWrong => 0 }

function {:opaque} MatchScore(x: Match): int
  ensures 0 <= MatchScore(x) && MatchScore(x) <= 4
{ match x case ClearHigh => 0 case Borderline => 2 case OutOfScope => 4 case MatchWrong => 0 }

function {:opaque} RoleScore(x: Role): int
  ensures 0 <= RoleScore(x) && RoleScore(x) <= 4
{ match x case RBoth => 2 case RProvider => 3 case RDeployer => 3 case RGpaiProvider => 1 case RWrong => 0 }

function {:opaque} ReadinessScore(x: Readiness): int
  ensures 0 <= ReadinessScore(x) && ReadinessScore(x) <= 4
{ match x case RFull => 4 case RPartial => 2 case RNone => 0 case ReadinessWrong => 0 }

function {:opaque} FriaScore(x: Fria): int
  ensures 0 <= FriaScore(x) && FriaScore(x) <= 4
{ match x case FriaComplete => 4 case FriaPartial => 2 case FriaNotStarted => 0 case FriaWrong => 0 }

function {:opaque} PmScore(x: Pm): int
  ensures 0 <= PmScore(x) && PmScore(x) <= 4
{ match x case PmDefined => 4 case PmPartial => 2 case PmNone => 0 }

function {:opaque} FrameworkScore(x: Framework): int
  ensures 0 <= FrameworkScore(x) && FrameworkScore(x) <= 4
{ match x case Fw262 => 4 case Fw117 => 4 case FwPartial => 2 case FwNone => 0 }

function {:opaque} DimScore(sum: int, count: int): real
  requires count > 0 && 0 <= sum && sum <= 4 * count
  ensures 0.0 <= DimScore(sum, count) && DimScore(sum, count) <= 100.0
{
  (sum as real / count as real) / 4.0 * 100.0
}

function {:opaque} GradeOf(s: real): Letter
{
  if s >= 85.0 then GA else if s >= 70.0 then GB else if s >= 55.0 then GC else if s >= 40.0 then GD else GF
}

function {:opaque} Overall(p: real, l: real, g: real, c: real, r: real, a: real, d: real, m: real): real
  requires 0.0 <= p && p <= 100.0 && 0.0 <= l && l <= 100.0 && 0.0 <= g && g <= 100.0
  requires 0.0 <= c && c <= 100.0 && 0.0 <= r && r <= 100.0 && 0.0 <= a && a <= 100.0
  requires 0.0 <= d && d <= 100.0 && 0.0 <= m && m <= 100.0
{
  p * 0.10 + l * 0.08 + g * 0.07 + c * 0.25 + r * 0.10 + a * 0.20 + d * 0.12 + m * 0.08
}

// ── Verdicts, basis, routing and flags ──
function {:opaque} PpVerdictOf(x: PP): PPVerdict
{ match x case PPNone => PPPass case PPBorderline => PPWarn case PPLikely => PPCritical case PPWrong => PPPass }

function {:opaque} GpaiAppOf(x: Gpai): GpaiApp
{ match x case GpaiNone => GpaiNA case GpaiPlain => GpaiApply case GpaiSystemic => GpaiSystemicApply case GpaiWrong => GpaiSystemicApply }

function {:opaque} HrVerdictOf(x: Match): HRVerdict
{ match x case ClearHigh => HRHigh case Borderline => HRBorder case OutOfScope => HROut case MatchWrong => HROut }

function {:opaque} BasisOf(x: UseCase): Basis
{ match x case UcCredit => BasisCredit case UcInsurance => BasisInsurance case UcFinancial => BasisFinancial case UcFraud => BasisFraud case UcOther => BasisOther }

function {:opaque} DoNowList(pp: PP, lit: Lit, gp: Gpai): seq<DoNow>
{
  (if pp != PPNone then [DProhibited] else []) +
  (if lit != LitInPlace then [DLiteracy] else []) +
  (if gp != GpaiNone then [DGpai] else []) +
  [DDora, DFairness]
}

function {:opaque} PrepareList(am: Match, role: Role): seq<Prep>
{
  if am == OutOfScope then []
  else if role == RDeployer || role == RBoth then [PClass, PArticles, PFria, PMonitor]
  else [PClass, PArticles]
}

function {:opaque} PrimaryOf(pp: PP, gp: Gpai, am: Match, role: Role): Rec
{
  if pp == PPLikely then RFit
  else if gp != GpaiNone then RGpai
  else if am != OutOfScope && (role == RProvider || role == RBoth) then RConformity
  else if am != OutOfScope && role == RDeployer then RFria
  else RAudit
}

function RemoveRec(x: Rec, xs: seq<Rec>): seq<Rec>
  decreases |xs|
{
  if |xs| == 0 then []
  else if xs[0] == x then RemoveRec(x, xs[1..])
  else [xs[0]] + RemoveRec(x, xs[1..])
}

function {:opaque} SecondaryOf(primary: Rec, uc: UseCase): seq<Rec>
  requires primary != RCredit
{
  var base := RemoveRec(primary, [RResilience, RFairness, RAudit]);
  if uc == UcCredit then [RCredit] + base else base
}

function {:opaque} FlagsOf(pp: PP, lit: Lit, gp: Gpai, am: Match, fr: Fria, td: Readiness): seq<Flag>
{
  (if pp == PPLikely then [FProhibitedRisk] else if pp == PPBorderline then [FProhibitedBorderline] else []) +
  (if lit == LitNone then [FNoLiteracy] else []) +
  (if gp == GpaiSystemic then [FGpaiSystemic] else []) +
  (if am == ClearHigh then [FHighRisk] else []) +
  (if fr == FriaNotStarted then [FNoFria] else []) +
  (if td == RNone then [FTechDoc] else [])
}

// ── Specification lemmas: exact dimension values, grades and overall weighting ──
lemma PpDimFact(pp: PP)
  ensures DimScore(PPScore(pp), 1) == (if pp == PPNone then 100.0 else if pp == PPBorderline then 50.0 else 0.0)
  ensures GradeOf(DimScore(PPScore(pp), 1)) == (if pp == PPNone then GA else if pp == PPBorderline then GD else GF)
{
  reveal PPScore(), DimScore(), GradeOf();
}

lemma LitDimFact(lit: Lit)
  ensures DimScore(LitScore(lit), 1) == (if lit == LitInPlace then 100.0 else if lit == LitPartial then 50.0 else 0.0)
  ensures GradeOf(DimScore(LitScore(lit), 1)) == (if lit == LitInPlace then GA else if lit == LitPartial then GD else GF)
{
  reveal LitScore(), DimScore(), GradeOf();
}

lemma GpaiDimFact(gp: Gpai)
  ensures DimScore(GpaiScore(gp), 1) == (if gp == GpaiNone then 100.0 else if gp == GpaiPlain then 50.0 else 0.0)
  ensures GradeOf(DimScore(GpaiScore(gp), 1)) == (if gp == GpaiNone then GA else if gp == GpaiPlain then GD else GF)
{
  reveal GpaiScore(), DimScore(), GradeOf();
}

lemma MatchDimFact(am: Match)
  ensures DimScore(MatchScore(am), 1) == (if am == OutOfScope then 100.0 else if am == Borderline then 50.0 else 0.0)
  ensures GradeOf(DimScore(MatchScore(am), 1)) == (if am == OutOfScope then GA else if am == Borderline then GD else GF)
{
  reveal MatchScore(), DimScore(), GradeOf();
}

lemma RoleDimFact(role: Role)
  ensures DimScore(RoleScore(role), 1) == (if role == RProvider || role == RDeployer then 75.0 else if role == RBoth then 50.0 else if role == RGpaiProvider then 25.0 else 0.0)
  ensures GradeOf(DimScore(RoleScore(role), 1)) == (if role == RProvider || role == RDeployer then GB else if role == RBoth then GD else GF)
{
  reveal RoleScore(), DimScore(), GradeOf();
}

lemma ReadinessDimFact(rm: Readiness, dg: Readiness, td: Readiness, lo: Readiness)
  ensures DimScore(ReadinessScore(rm) + ReadinessScore(dg) + ReadinessScore(td) + ReadinessScore(lo), 4) == ((ReadinessScore(rm) + ReadinessScore(dg) + ReadinessScore(td) + ReadinessScore(lo)) as real) * 6.25
  ensures GradeOf(DimScore(ReadinessScore(rm) + ReadinessScore(dg) + ReadinessScore(td) + ReadinessScore(lo), 4)) == (if ReadinessScore(rm) + ReadinessScore(dg) + ReadinessScore(td) + ReadinessScore(lo) >= 14 then GA else if ReadinessScore(rm) + ReadinessScore(dg) + ReadinessScore(td) + ReadinessScore(lo) >= 12 then GB else if ReadinessScore(rm) + ReadinessScore(dg) + ReadinessScore(td) + ReadinessScore(lo) >= 10 then GC else if ReadinessScore(rm) + ReadinessScore(dg) + ReadinessScore(td) + ReadinessScore(lo) >= 8 then GD else GF)
{
  reveal ReadinessScore(), DimScore(), GradeOf();
  var a := ReadinessScore(rm);
  var b := ReadinessScore(dg);
  var c := ReadinessScore(td);
  var d := ReadinessScore(lo);
  assert 0 <= a <= 4 && 0 <= b <= 4 && 0 <= c <= 4 && 0 <= d <= 4;
  assert (a == 0 || a == 2 || a == 4) && (b == 0 || b == 2 || b == 4) && (c == 0 || c == 2 || c == 4) && (d == 0 || d == 2 || d == 4);
}

lemma DeployerDimFact(fr: Fria, pm: Pm)
  ensures DimScore(FriaScore(fr) + PmScore(pm), 2) == ((FriaScore(fr) + PmScore(pm)) as real) * 12.5
  ensures GradeOf(DimScore(FriaScore(fr) + PmScore(pm), 2)) == (if FriaScore(fr) + PmScore(pm) >= 8 then GA else if FriaScore(fr) + PmScore(pm) >= 6 then GB else if FriaScore(fr) + PmScore(pm) >= 4 then GD else GF)
{
  reveal FriaScore(), PmScore(), DimScore(), GradeOf();
  var a := FriaScore(fr);
  var b := PmScore(pm);
  assert (a == 0 || a == 2 || a == 4) && (b == 0 || b == 2 || b == 4);
}

lemma FrameworkDimFact(mrf: Framework)
  ensures DimScore(FrameworkScore(mrf), 1) == (if mrf == Fw262 || mrf == Fw117 then 100.0 else if mrf == FwPartial then 50.0 else 0.0)
  ensures GradeOf(DimScore(FrameworkScore(mrf), 1)) == (if mrf == Fw262 || mrf == Fw117 then GA else if mrf == FwPartial then GD else GF)
{
  reveal FrameworkScore(), DimScore(), GradeOf();
}

lemma OverallWeightFact(p: real, l: real, g: real, c: real, r: real, a: real, d: real, m: real)
  requires 0.0 <= p <= 100.0 && 0.0 <= l <= 100.0 && 0.0 <= g <= 100.0 && 0.0 <= c <= 100.0
  requires 0.0 <= r <= 100.0 && 0.0 <= a <= 100.0 && 0.0 <= d <= 100.0 && 0.0 <= m <= 100.0
  ensures Overall(p, l, g, c, r, a, d, m) == p * 0.10 + l * 0.08 + g * 0.07 + c * 0.25 + r * 0.10 + a * 0.20 + d * 0.12 + m * 0.08
  ensures GradeOf(Overall(p, l, g, c, r, a, d, m)) == (if Overall(p, l, g, c, r, a, d, m) >= 85.0 then GA else if Overall(p, l, g, c, r, a, d, m) >= 70.0 then GB else if Overall(p, l, g, c, r, a, d, m) >= 55.0 then GC else if Overall(p, l, g, c, r, a, d, m) >= 40.0 then GD else GF)
{
  reveal Overall(), GradeOf();
}

lemma PpVerdictFact(pp: PP)
  ensures PpVerdictOf(pp) == (if pp == PPLikely then PPCritical else if pp == PPBorderline then PPWarn else PPPass)
{
  reveal PpVerdictOf();
}

lemma GpaiAppFact(gp: Gpai)
  ensures GpaiAppOf(gp) == (if gp == GpaiNone then GpaiNA else if gp == GpaiPlain then GpaiApply else GpaiSystemicApply)
{
  reveal GpaiAppOf();
}

lemma HrVerdictFact(am: Match)
  ensures HrVerdictOf(am) == (if am == ClearHigh then HRHigh else if am == Borderline then HRBorder else HROut)
{
  reveal HrVerdictOf();
}

lemma BasisFact(uc: UseCase)
  ensures BasisOf(uc) == (if uc == UcCredit then BasisCredit else if uc == UcInsurance then BasisInsurance else if uc == UcFinancial then BasisFinancial else if uc == UcFraud then BasisFraud else BasisOther)
{
  reveal BasisOf();
}

lemma DoNowFact(pp: PP, lit: Lit, gp: Gpai)
  ensures DoNowList(pp, lit, gp) == (if pp != PPNone then [DProhibited] else []) + (if lit != LitInPlace then [DLiteracy] else []) + (if gp != GpaiNone then [DGpai] else []) + [DDora, DFairness]
{
  reveal DoNowList();
}

lemma PrepareFact(am: Match, role: Role)
  ensures PrepareList(am, role) == (if am == OutOfScope then [] else if role == RDeployer || role == RBoth then [PClass, PArticles, PFria, PMonitor] else [PClass, PArticles])
{
  reveal PrepareList();
}

lemma PrimaryFact(pp: PP, gp: Gpai, am: Match, role: Role)
  ensures PrimaryOf(pp, gp, am, role) == (if pp == PPLikely then RFit else if gp != GpaiNone then RGpai else if am != OutOfScope && (role == RProvider || role == RBoth) then RConformity else if am != OutOfScope && role == RDeployer then RFria else RAudit)
{
  reveal PrimaryOf();
}

lemma SecondaryFact(prim: Rec, uc: UseCase)
  requires prim != RCredit
  ensures SecondaryOf(prim, uc) == (if uc == UcCredit then [RCredit] else []) + (if prim == RResilience then [] else [RResilience]) + (if prim == RFairness then [] else [RFairness]) + (if prim == RAudit then [] else [RAudit])
{
  reveal SecondaryOf();
}

lemma FlagsFact(pp: PP, lit: Lit, gp: Gpai, am: Match, fr: Fria, td: Readiness)
  ensures FlagsOf(pp, lit, gp, am, fr, td) == (if pp == PPLikely then [FProhibitedRisk] else if pp == PPBorderline then [FProhibitedBorderline] else []) + (if lit == LitNone then [FNoLiteracy] else []) + (if gp == GpaiSystemic then [FGpaiSystemic] else []) + (if am == ClearHigh then [FHighRisk] else []) + (if fr == FriaNotStarted then [FNoFria] else []) + (if td == RNone then [FTechDoc] else [])
{
  reveal FlagsOf();
}

// ── Scored contract ──
method TwinCompute(pp: PP, lit: Lit, gp: Gpai, uc: UseCase, am: Match, role: Role,
                   rm: Readiness, dg: Readiness, td: Readiness, lo: Readiness,
                   fr: Fria, pm: Pm, mrf: Framework) returns (o: Out)
  ensures o.ppVerdict == (if pp == PPLikely then PPCritical else if pp == PPBorderline then PPWarn else PPPass)
  ensures o.literacyGrade == o.dimLiteracy.grade
  ensures o.gpaiApp == (if gp == GpaiNone then GpaiNA else if gp == GpaiPlain then GpaiApply else GpaiSystemicApply)
  ensures o.hrVerdict == (if am == ClearHigh then HRHigh else if am == Borderline then HRBorder else HROut)
  ensures o.basis == (if uc == UcCredit then BasisCredit else if uc == UcInsurance then BasisInsurance else if uc == UcFinancial then BasisFinancial else if uc == UcFraud then BasisFraud else BasisOther)
  ensures o.role == role
  ensures o.dimProhibited.score == (if pp == PPNone then 100.0 else if pp == PPBorderline then 50.0 else 0.0)
  ensures o.dimProhibited.grade == (if pp == PPNone then GA else if pp == PPBorderline then GD else GF)
  ensures o.dimLiteracy.score == (if lit == LitInPlace then 100.0 else if lit == LitPartial then 50.0 else 0.0)
  ensures o.dimLiteracy.grade == (if lit == LitInPlace then GA else if lit == LitPartial then GD else GF)
  ensures o.dimGpai.score == (if gp == GpaiNone then 100.0 else if gp == GpaiPlain then 50.0 else 0.0)
  ensures o.dimGpai.grade == (if gp == GpaiNone then GA else if gp == GpaiPlain then GD else GF)
  ensures o.dimClassification.score == (if am == OutOfScope then 100.0 else if am == Borderline then 50.0 else 0.0)
  ensures o.dimClassification.grade == (if am == OutOfScope then GA else if am == Borderline then GD else GF)
  ensures o.dimRole.score == (if role == RProvider || role == RDeployer then 75.0 else if role == RBoth then 50.0 else if role == RGpaiProvider then 25.0 else 0.0)
  ensures o.dimRole.grade == (if role == RProvider || role == RDeployer then GB else if role == RBoth then GD else GF)
  ensures o.dimArticles.score == ((ReadinessScore(rm) + ReadinessScore(dg) + ReadinessScore(td) + ReadinessScore(lo)) as real) * 6.25
  ensures o.dimArticles.grade == (if ReadinessScore(rm) + ReadinessScore(dg) + ReadinessScore(td) + ReadinessScore(lo) >= 14 then GA else if ReadinessScore(rm) + ReadinessScore(dg) + ReadinessScore(td) + ReadinessScore(lo) >= 12 then GB else if ReadinessScore(rm) + ReadinessScore(dg) + ReadinessScore(td) + ReadinessScore(lo) >= 10 then GC else if ReadinessScore(rm) + ReadinessScore(dg) + ReadinessScore(td) + ReadinessScore(lo) >= 8 then GD else GF)
  ensures o.dimDeployer.score == ((FriaScore(fr) + PmScore(pm)) as real) * 12.5
  ensures o.dimDeployer.grade == (if FriaScore(fr) + PmScore(pm) >= 8 then GA else if FriaScore(fr) + PmScore(pm) >= 6 then GB else if FriaScore(fr) + PmScore(pm) >= 4 then GD else GF)
  ensures o.dimMaturity.score == (if mrf == Fw262 || mrf == Fw117 then 100.0 else if mrf == FwPartial then 50.0 else 0.0)
  ensures o.dimMaturity.grade == (if mrf == Fw262 || mrf == Fw117 then GA else if mrf == FwPartial then GD else GF)
  ensures o.overall == o.dimProhibited.score * 0.10 + o.dimLiteracy.score * 0.08 + o.dimGpai.score * 0.07 + o.dimClassification.score * 0.25 + o.dimRole.score * 0.10 + o.dimArticles.score * 0.20 + o.dimDeployer.score * 0.12 + o.dimMaturity.score * 0.08
  ensures o.overallGrade == (if o.overall >= 85.0 then GA else if o.overall >= 70.0 then GB else if o.overall >= 55.0 then GC else if o.overall >= 40.0 then GD else GF)
  ensures o.doNow == (if pp != PPNone then [DProhibited] else []) + (if lit != LitInPlace then [DLiteracy] else []) + (if gp != GpaiNone then [DGpai] else []) + [DDora, DFairness]
  ensures o.prepare == (if am == OutOfScope then [] else if role == RDeployer || role == RBoth then [PClass, PArticles, PFria, PMonitor] else [PClass, PArticles])
  ensures o.primary == (if pp == PPLikely then RFit else if gp != GpaiNone then RGpai else if am != OutOfScope && (role == RProvider || role == RBoth) then RConformity else if am != OutOfScope && role == RDeployer then RFria else RAudit)
  ensures o.secondary == (if uc == UcCredit then [RCredit] else []) + (if o.primary == RResilience then [] else [RResilience]) + (if o.primary == RFairness then [] else [RFairness]) + (if o.primary == RAudit then [] else [RAudit])
  ensures o.flags == (if pp == PPLikely then [FProhibitedRisk] else if pp == PPBorderline then [FProhibitedBorderline] else []) + (if lit == LitNone then [FNoLiteracy] else []) + (if gp == GpaiSystemic then [FGpaiSystemic] else []) + (if am == ClearHigh then [FHighRisk] else []) + (if fr == FriaNotStarted then [FNoFria] else []) + (if td == RNone then [FTechDoc] else [])
{
  var sp := PPScore(pp);
  var sl := LitScore(lit);
  var sg := GpaiScore(gp);
  var sc := MatchScore(am);
  var sr := RoleScore(role);
  var sa := ReadinessScore(rm) + ReadinessScore(dg) + ReadinessScore(td) + ReadinessScore(lo);
  var sd := FriaScore(fr) + PmScore(pm);
  var sm := FrameworkScore(mrf);
  var dP := Dim(DimScore(sp, 1), GradeOf(DimScore(sp, 1)));
  var dL := Dim(DimScore(sl, 1), GradeOf(DimScore(sl, 1)));
  var dG := Dim(DimScore(sg, 1), GradeOf(DimScore(sg, 1)));
  var dC := Dim(DimScore(sc, 1), GradeOf(DimScore(sc, 1)));
  var dR := Dim(DimScore(sr, 1), GradeOf(DimScore(sr, 1)));
  var dA := Dim(DimScore(sa, 4), GradeOf(DimScore(sa, 4)));
  var dD := Dim(DimScore(sd, 2), GradeOf(DimScore(sd, 2)));
  var dM := Dim(DimScore(sm, 1), GradeOf(DimScore(sm, 1)));
  var ov := Overall(dP.score, dL.score, dG.score, dC.score, dR.score, dA.score, dD.score, dM.score);
  var prim := PrimaryOf(pp, gp, am, role);
  PrimaryFact(pp, gp, am, role);
  assert prim != RCredit;
  PpDimFact(pp);
  LitDimFact(lit);
  GpaiDimFact(gp);
  MatchDimFact(am);
  RoleDimFact(role);
  ReadinessDimFact(rm, dg, td, lo);
  DeployerDimFact(fr, pm);
  FrameworkDimFact(mrf);
  assert 0.0 <= dP.score <= 100.0 && 0.0 <= dL.score <= 100.0 && 0.0 <= dG.score <= 100.0 && 0.0 <= dC.score <= 100.0 && 0.0 <= dR.score <= 100.0 && 0.0 <= dA.score <= 100.0 && 0.0 <= dD.score <= 100.0 && 0.0 <= dM.score <= 100.0;
  OverallWeightFact(dP.score, dL.score, dG.score, dC.score, dR.score, dA.score, dD.score, dM.score);
  PpVerdictFact(pp);
  GpaiAppFact(gp);
  HrVerdictFact(am);
  BasisFact(uc);
  DoNowFact(pp, lit, gp);
  PrepareFact(am, role);
  SecondaryFact(prim, uc);
  FlagsFact(pp, lit, gp, am, fr, td);
  o := Out(PpVerdictOf(pp), dL.grade, GpaiAppOf(gp), HrVerdictOf(am), BasisOf(uc), role,
           dP, dL, dG, dC, dR, dA, dD, dM, ov, GradeOf(ov),
           DoNowList(pp, lit, gp), PrepareList(am, role), prim, SecondaryOf(prim, uc),
           FlagsOf(pp, lit, gp, am, fr, td));
}

method TwinComputeFull(r: RawIn) returns (o: Out)
{
  o := TwinCompute(ToPP(r.ppRaw), ToLit(r.litRaw), ToGpai(r.gpaiRaw), ToUseCase(r.ucRaw), ToMatch(r.matchRaw), ToRole(r.roleRaw), ToReadiness(r.rmRaw), ToReadiness(r.dgRaw), ToReadiness(r.tdRaw), ToReadiness(r.loRaw), ToFria(r.frRaw), ToPm(r.pmRaw), ToFramework(r.mrfRaw));
}

method AssertSpec(pp: PP, lit: Lit, gp: Gpai, uc: UseCase, am: Match, role: Role,
                  rm: Readiness, dg: Readiness, td: Readiness, lo: Readiness,
                  fr: Fria, pm: Pm, mrf: Framework)
{
  hide *;
  var o := TwinCompute(pp, lit, gp, uc, am, role, rm, dg, td, lo, fr, pm, mrf);
  assert o.ppVerdict == (if pp == PPLikely then PPCritical else if pp == PPBorderline then PPWarn else PPPass);
  assert o.literacyGrade == o.dimLiteracy.grade;
  assert o.gpaiApp == (if gp == GpaiNone then GpaiNA else if gp == GpaiPlain then GpaiApply else GpaiSystemicApply);
  assert o.hrVerdict == (if am == ClearHigh then HRHigh else if am == Borderline then HRBorder else HROut);
  assert o.basis == (if uc == UcCredit then BasisCredit else if uc == UcInsurance then BasisInsurance else if uc == UcFinancial then BasisFinancial else if uc == UcFraud then BasisFraud else BasisOther);
  assert o.role == role;
  assert o.dimProhibited.score == (if pp == PPNone then 100.0 else if pp == PPBorderline then 50.0 else 0.0);
  assert o.dimProhibited.grade == (if pp == PPNone then GA else if pp == PPBorderline then GD else GF);
  assert o.dimLiteracy.score == (if lit == LitInPlace then 100.0 else if lit == LitPartial then 50.0 else 0.0);
  assert o.dimLiteracy.grade == (if lit == LitInPlace then GA else if lit == LitPartial then GD else GF);
  assert o.dimGpai.score == (if gp == GpaiNone then 100.0 else if gp == GpaiPlain then 50.0 else 0.0);
  assert o.dimGpai.grade == (if gp == GpaiNone then GA else if gp == GpaiPlain then GD else GF);
  assert o.dimClassification.score == (if am == OutOfScope then 100.0 else if am == Borderline then 50.0 else 0.0);
  assert o.dimClassification.grade == (if am == OutOfScope then GA else if am == Borderline then GD else GF);
  assert o.dimRole.score == (if role == RProvider || role == RDeployer then 75.0 else if role == RBoth then 50.0 else if role == RGpaiProvider then 25.0 else 0.0);
  assert o.dimRole.grade == (if role == RProvider || role == RDeployer then GB else if role == RBoth then GD else GF);
  assert o.dimArticles.score == ((ReadinessScore(rm) + ReadinessScore(dg) + ReadinessScore(td) + ReadinessScore(lo)) as real) * 6.25;
  assert o.dimArticles.grade == (if ReadinessScore(rm) + ReadinessScore(dg) + ReadinessScore(td) + ReadinessScore(lo) >= 14 then GA else if ReadinessScore(rm) + ReadinessScore(dg) + ReadinessScore(td) + ReadinessScore(lo) >= 12 then GB else if ReadinessScore(rm) + ReadinessScore(dg) + ReadinessScore(td) + ReadinessScore(lo) >= 10 then GC else if ReadinessScore(rm) + ReadinessScore(dg) + ReadinessScore(td) + ReadinessScore(lo) >= 8 then GD else GF);
  assert o.dimDeployer.score == ((FriaScore(fr) + PmScore(pm)) as real) * 12.5;
  assert o.dimDeployer.grade == (if FriaScore(fr) + PmScore(pm) >= 8 then GA else if FriaScore(fr) + PmScore(pm) >= 6 then GB else if FriaScore(fr) + PmScore(pm) >= 4 then GD else GF);
  assert o.dimMaturity.score == (if mrf == Fw262 || mrf == Fw117 then 100.0 else if mrf == FwPartial then 50.0 else 0.0);
  assert o.dimMaturity.grade == (if mrf == Fw262 || mrf == Fw117 then GA else if mrf == FwPartial then GD else GF);
  assert o.overall == o.dimProhibited.score * 0.10 + o.dimLiteracy.score * 0.08 + o.dimGpai.score * 0.07 + o.dimClassification.score * 0.25 + o.dimRole.score * 0.10 + o.dimArticles.score * 0.20 + o.dimDeployer.score * 0.12 + o.dimMaturity.score * 0.08;
  assert o.overallGrade == (if o.overall >= 85.0 then GA else if o.overall >= 70.0 then GB else if o.overall >= 55.0 then GC else if o.overall >= 40.0 then GD else GF);
  assert o.doNow == (if pp != PPNone then [DProhibited] else []) + (if lit != LitInPlace then [DLiteracy] else []) + (if gp != GpaiNone then [DGpai] else []) + [DDora, DFairness];
  assert o.prepare == (if am == OutOfScope then [] else if role == RDeployer || role == RBoth then [PClass, PArticles, PFria, PMonitor] else [PClass, PArticles]);
  assert o.primary == (if pp == PPLikely then RFit else if gp != GpaiNone then RGpai else if am != OutOfScope && (role == RProvider || role == RBoth) then RConformity else if am != OutOfScope && role == RDeployer then RFria else RAudit);
  assert o.secondary == (if uc == UcCredit then [RCredit] else []) + (if o.primary == RResilience then [] else [RResilience]) + (if o.primary == RFairness then [] else [RFairness]) + (if o.primary == RAudit then [] else [RAudit]);
  assert o.flags == (if pp == PPLikely then [FProhibitedRisk] else if pp == PPBorderline then [FProhibitedBorderline] else []) + (if lit == LitNone then [FNoLiteracy] else []) + (if gp == GpaiSystemic then [FGpaiSystemic] else []) + (if am == ClearHigh then [FHighRisk] else []) + (if fr == FriaNotStarted then [FNoFria] else []) + (if td == RNone then [FTechDoc] else []);
}

// ── Non-vacuous witness lemmas pinned to concrete helper facts ──
lemma DimScoreWitness()
  ensures DimScore(3, 1) == 75.0
  ensures DimScore(4, 1) == 100.0
  ensures DimScore(0, 1) == 0.0
{
  reveal DimScore();
}

lemma OverallWitness()
  ensures Overall(100.0, 0.0, 100.0, 100.0, 75.0, 0.0, 0.0, 0.0) == 49.5
  ensures Overall(100.0, 0.0, 100.0, 0.0, 75.0, 0.0, 0.0, 0.0) == 24.5
{
  reveal Overall();
}

lemma RoutingWitness()
  ensures PrimaryOf(PPNone, GpaiNone, OutOfScope, RDeployer) == RAudit
  ensures SecondaryOf(RAudit, UcOther) == [RResilience, RFairness]
  ensures DoNowList(PPNone, LitNone, GpaiNone) == [DLiteracy, DDora, DFairness]
  ensures PrepareList(ClearHigh, RProvider) == [PClass, PArticles]
{
  reveal PrimaryOf(), SecondaryOf(), DoNowList(), PrepareList();
}

// ── Witness methods pinned to the published fixtures ──
method DefaultWitness()
{
  var o := TwinCompute(PPNone, LitNone, GpaiNone, UcOther, OutOfScope, RDeployer,
                       RNone, RNone, RNone, RNone, FriaNotStarted, PmNone, FwNone);
  assert o.ppVerdict == PPPass;
  reveal GradeOf();
  assert o.overallGrade == GradeOf(o.overall);
  assert DLiteracy in o.doNow && DDora in o.doNow && DFairness in o.doNow;
  assert !(DProhibited in o.doNow) && !(DGpai in o.doNow);
  assert |o.prepare| == 0;
  assert o.primary == RAudit;
  assert !(o.primary in o.secondary);
  assert RResilience in o.secondary && RFairness in o.secondary;
  assert !(RCredit in o.secondary);
  assert FNoLiteracy in o.flags && FNoFria in o.flags && FTechDoc in o.flags;
}

method CreditProviderWitness()
{
  var o := TwinCompute(PPNone, LitNone, GpaiNone, UcCredit, ClearHigh, RProvider,
                       RNone, RNone, RNone, RNone, FriaNotStarted, PmNone, FwNone);
  assert o.hrVerdict == HRHigh;
  assert o.basis == BasisCredit;
  assert o.primary == RConformity;
  assert |o.prepare| == 2;
  assert PClass in o.prepare && PArticles in o.prepare;
  assert !(PFria in o.prepare) && !(PMonitor in o.prepare);
  assert RCredit in o.secondary;
  assert FHighRisk in o.flags && FNoLiteracy in o.flags;
}

method SystemicGpaiWitness()
{
  var o := TwinCompute(PPLikely, LitNone, GpaiSystemic, UcInsurance, Borderline, RBoth,
                       RNone, RNone, RNone, RNone, FriaNotStarted, PmNone, FwNone);
  assert o.ppVerdict == PPCritical;
  assert o.gpaiApp == GpaiSystemicApply;
  assert o.hrVerdict == HRBorder;
  assert o.basis == BasisInsurance;
  assert o.primary == RFit;
  assert DProhibited in o.doNow && DGpai in o.doNow;
  assert |o.prepare| == 4;
  assert PFria in o.prepare && PMonitor in o.prepare;
  assert FProhibitedRisk in o.flags && FGpaiSystemic in o.flags;
}
