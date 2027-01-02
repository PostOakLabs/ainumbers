// Target: art-378-quarterly-test-evidence-composer
// Exact-rational twin of the quarterly test-evidence checker / evidence-pack composer.
// Dafny 4.11, self-contained, exact real, no floats, no axioms/assumes.
datatype Cov = Missing | Has(v: int)
datatype MaybeReal = NoReal | YesReal(v: real)
datatype DetClass = BitExact | Replayable | SeededStochastic | Estimated | Deterministic | Forbidden
datatype Status = Pass | Fail
datatype PrngIn = PrngIn(alg: Cov, seed: Cov, draws: MaybeReal)
datatype CovPrng = NoPrng | YesPrng(p: PrngIn)
datatype Test = Test(tid: Cov, decl: DetClass, status: Status, receipt: Cov, prng: CovPrng)
datatype TestOut = TestOut(tid: Cov, dclass: DetClass, coerced: bool, status: Status,
                           receipt: Cov, prng: CovPrng)
datatype Suite = Suite(sid: Cov, sver: Cov, sdigest: Cov)
datatype Prior = Prior(quarter: Cov, packDigest: Cov, passRate: MaybeReal)
datatype MaybePrior = NoPrior | HasPrior(p: Prior)
datatype Verdict = ChainBroken | Insufficient | EvidenceBacked
datatype BundleOut = BundleOut(subject: Cov, inputHashes: seq<Cov>, kernelVersion: Cov,
                               policyVersion: Cov, verificationResult: Verdict)
datatype MaybeBundle = NoBundle | YesBundle(b: BundleOut)
datatype Flag = Assembled | Tamper | Regression | Coerced | BundleAssembled

datatype Out = Out(
  quarter: Cov,
  aiucVersion: Cov,
  suite: Suite,
  perTest: seq<TestOut>,
  total: int,
  passed: int,
  passRate: MaybeReal,
  priorQuarter: MaybePrior,
  declaredPriorPackDigest: Cov,
  chainIntact: bool,
  tamperDetected: bool,
  delta: MaybeReal,
  regressed: bool,
  packClaimStrength: Verdict,
  haEvidenceBundle: MaybeBundle,
  flags: seq<Flag>
)

function Round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function EffClass(d: DetClass): DetClass
{
  if d == Forbidden then Estimated else d
}

function IsCoerced(d: DetClass): bool
{
  d == Forbidden
}

function Eligible(eff: DetClass): bool
{
  eff == Estimated || eff == SeededStochastic
}

function ProjectTest(t: Test): TestOut
{
  var eff := EffClass(t.decl);
  TestOut(t.tid, eff, IsCoerced(t.decl), t.status, t.receipt,
          if Eligible(eff) then t.prng else NoPrng)
}

function TestsOut(ts: seq<Test>): seq<TestOut>
  decreases |ts|
{
  if |ts| == 0 then [] else [ProjectTest(ts[0])] + TestsOut(ts[1..])
}

function PassedCount(rows: seq<TestOut>): int
  decreases |rows|
{
  if |rows| == 0 then 0
  else (if rows[0].status == Pass then 1 else 0) + PassedCount(rows[1..])
}

function RateOf(total: int, passed: int): MaybeReal
{
  if total == 0 then NoReal else YesReal((passed as real) / (total as real))
}

function ChainIntact(prior: MaybePrior, declared: Cov): bool
{
  match prior
  case NoPrior => true
  case HasPrior(p) => declared == p.packDigest
}

function TamperOf(prior: MaybePrior, intact: bool): bool
{
  match prior
  case NoPrior => false
  case HasPrior(p) => !intact
}

function DeltaOf(pr: MaybeReal, prior: MaybePrior): MaybeReal
{
  match prior
  case NoPrior => NoReal
  case HasPrior(p) =>
    match p.passRate
    case NoReal => NoReal
    case YesReal(v) =>
      match pr
      case NoReal => NoReal
      case YesReal(w) => YesReal(w - v)
}

function RegressedOf(d: MaybeReal): bool
{
  match d
  case NoReal => false
  case YesReal(v) => v < 0.0
}

function VerdictOf(tamper: bool, total: int): Verdict
{
  if tamper then ChainBroken else if total == 0 then Insufficient else EvidenceBacked
}

function Receipts(rows: seq<TestOut>): seq<Cov>
  decreases |rows|
{
  if |rows| == 0 then []
  else (if rows[0].receipt.Missing? then [] else [rows[0].receipt]) + Receipts(rows[1..])
}

function BundleOf(subject: Cov, rows: seq<TestOut>, sver: Cov, aiuc: Cov, verdict: Verdict): MaybeBundle
{
  if subject.Missing? then NoBundle
  else YesBundle(BundleOut(subject, Receipts(rows), sver, aiuc, verdict))
}

function AnyCoerced(ts: seq<Test>): bool
  decreases |ts|
{
  if |ts| == 0 then false else IsCoerced(ts[0].decl) || AnyCoerced(ts[1..])
}

function FlagsOf(tamper: bool, regressed: bool, coerced: bool, bundled: bool): seq<Flag>
{
  [Assembled]
  + (if tamper then [Tamper] else [])
  + (if regressed then [Regression] else [])
  + (if coerced then [Coerced] else [])
  + (if bundled then [BundleAssembled] else [])
}

predicate {:opaque} EchoesInput(o: Out, quarter: Cov, aiuc: Cov, suite: Suite, prior: MaybePrior, declaredDigest: Cov) {
  o.quarter == quarter &&
  o.aiucVersion == aiuc &&
  o.suite == suite &&
  o.priorQuarter == prior &&
  o.declaredPriorPackDigest == declaredDigest
}

lemma TestsOutTwo(t1: Test, t2: Test)
  ensures TestsOut([t1, t2]) == [ProjectTest(t1), ProjectTest(t2)]
{
  assert TestsOut([t2]) == [ProjectTest(t2)];
  assert TestsOut([t1, t2]) == [ProjectTest(t1)] + TestsOut([t2]);
}

lemma PassedCountTwo(a: TestOut, b: TestOut)
  ensures PassedCount([a, b]) == (if a.status == Pass then 1 else 0) + (if b.status == Pass then 1 else 0)
{
  assert PassedCount([b]) == (if b.status == Pass then 1 else 0);
  assert PassedCount([a, b]) == (if a.status == Pass then 1 else 0) + PassedCount([b]);
}

lemma ReceiptsTwo(a: TestOut, b: TestOut)
  ensures Receipts([a, b]) == (if a.receipt.Missing? then [] else [a.receipt]) +
                              (if b.receipt.Missing? then [] else [b.receipt])
{
  assert Receipts([b]) == (if b.receipt.Missing? then [] else [b.receipt]);
  assert Receipts([a, b]) == (if a.receipt.Missing? then [] else [a.receipt]) + Receipts([b]);
}

method TwinCompute(quarter: Cov, aiuc: Cov, suite: Suite, tests: seq<Test>,
                   prior: MaybePrior, declaredDigest: Cov, subject: Cov) returns (o: Out)
  // R1 (pass-through fields grouped in EchoesInput)
  ensures EchoesInput(o, quarter, aiuc, suite, prior, declaredDigest)
  // R2
  ensures o.perTest == TestsOut(tests)
  // R3
  ensures o.total == |tests|
  // R4
  ensures o.passed == PassedCount(TestsOut(tests))
  // R5
  ensures o.passRate == RateOf(|tests|, PassedCount(TestsOut(tests)))
  // R6
  ensures o.chainIntact == ChainIntact(prior, declaredDigest)
  // R7
  ensures o.tamperDetected == TamperOf(prior, ChainIntact(prior, declaredDigest))
  // R8
  ensures o.delta == DeltaOf(RateOf(|tests|, PassedCount(TestsOut(tests))), prior)
  // R9
  ensures o.regressed == RegressedOf(DeltaOf(RateOf(|tests|, PassedCount(TestsOut(tests))), prior))
  // R10
  ensures o.packClaimStrength == VerdictOf(TamperOf(prior, ChainIntact(prior, declaredDigest)), |tests|)
  // R11
  ensures o.haEvidenceBundle == BundleOf(subject, TestsOut(tests), suite.sver, aiuc, VerdictOf(TamperOf(prior, ChainIntact(prior, declaredDigest)), |tests|))
  // R12
  ensures o.flags == FlagsOf(TamperOf(prior, ChainIntact(prior, declaredDigest)), RegressedOf(DeltaOf(RateOf(|tests|, PassedCount(TestsOut(tests))), prior)), AnyCoerced(tests), BundleOf(subject, TestsOut(tests), suite.sver, aiuc, VerdictOf(TamperOf(prior, ChainIntact(prior, declaredDigest)), |tests|)).YesBundle?)
{
  reveal EchoesInput();
  o := Out(quarter, aiuc, suite, TestsOut(tests), |tests|, PassedCount(TestsOut(tests)),
           RateOf(|tests|, PassedCount(TestsOut(tests))), prior, declaredDigest,
           ChainIntact(prior, declaredDigest), TamperOf(prior, ChainIntact(prior, declaredDigest)),
           DeltaOf(RateOf(|tests|, PassedCount(TestsOut(tests))), prior),
           RegressedOf(DeltaOf(RateOf(|tests|, PassedCount(TestsOut(tests))), prior)),
           VerdictOf(TamperOf(prior, ChainIntact(prior, declaredDigest)), |tests|),
           BundleOf(subject, TestsOut(tests), suite.sver, aiuc,
                    VerdictOf(TamperOf(prior, ChainIntact(prior, declaredDigest)), |tests|)),
           FlagsOf(TamperOf(prior, ChainIntact(prior, declaredDigest)),
                   RegressedOf(DeltaOf(RateOf(|tests|, PassedCount(TestsOut(tests))), prior)),
                   AnyCoerced(tests),
                   BundleOf(subject, TestsOut(tests), suite.sver, aiuc,
                            VerdictOf(TamperOf(prior, ChainIntact(prior, declaredDigest)), |tests|)).YesBundle?));
}

method TwinPostconditionConsumer(quarter: Cov, aiuc: Cov, suite: Suite, tests: seq<Test>,
                                 prior: MaybePrior, declaredDigest: Cov, subject: Cov)
{
  var o := TwinCompute(quarter, aiuc, suite, tests, prior, declaredDigest, subject);
  reveal EchoesInput();
  assert o.quarter == quarter;
  assert o.aiucVersion == aiuc;
  assert o.suite == suite;
  assert o.priorQuarter == prior;
  assert o.declaredPriorPackDigest == declaredDigest;
  assert o.perTest == TestsOut(tests);
  assert o.total == |tests|;
  assert o.passed == PassedCount(TestsOut(tests));
  assert o.passRate == RateOf(|tests|, PassedCount(TestsOut(tests)));
  assert o.chainIntact == ChainIntact(prior, declaredDigest);
  assert o.tamperDetected == TamperOf(prior, ChainIntact(prior, declaredDigest));
  assert o.delta == DeltaOf(RateOf(|tests|, PassedCount(TestsOut(tests))), prior);
  assert o.regressed == RegressedOf(DeltaOf(RateOf(|tests|, PassedCount(TestsOut(tests))), prior));
  assert o.packClaimStrength == VerdictOf(TamperOf(prior, ChainIntact(prior, declaredDigest)), |tests|);
  assert o.haEvidenceBundle == BundleOf(subject, TestsOut(tests), suite.sver, aiuc,
                                        VerdictOf(TamperOf(prior, ChainIntact(prior, declaredDigest)), |tests|));
  assert o.flags == FlagsOf(TamperOf(prior, ChainIntact(prior, declaredDigest)),
                            RegressedOf(DeltaOf(RateOf(|tests|, PassedCount(TestsOut(tests))), prior)),
                            AnyCoerced(tests),
                            BundleOf(subject, TestsOut(tests), suite.sver, aiuc,
                                     VerdictOf(TamperOf(prior, ChainIntact(prior, declaredDigest)), |tests|)).YesBundle?);
}

method ConcreteConsumer()
{
  var q := Has(1);
  var ai := Has(2);
  var su := Suite(Has(3), Has(4), Has(5));
  var t1 := Test(Has(11), BitExact, Pass, Has(21), NoPrng);
  var t2 := Test(Has(12), Forbidden, Fail, Has(22), YesPrng(PrngIn(Has(31), Has(41), YesReal(10.0))));
  var ts := [t1, t2];
  TestsOutTwo(t1, t2);
  PassedCountTwo(ProjectTest(t1), ProjectTest(t2));
  ReceiptsTwo(ProjectTest(t1), ProjectTest(t2));
  var pr := HasPrior(Prior(Has(9), Has(8), YesReal(0.75)));
  var o := TwinCompute(q, ai, su, ts, pr, Has(8), Has(7));

  assert o.perTest == [TestOut(Has(11), BitExact, false, Pass, Has(21), NoPrng),
                       TestOut(Has(12), Estimated, true, Fail, Has(22),
                               YesPrng(PrngIn(Has(31), Has(41), YesReal(10.0))))];
  assert o.total == 2;
  assert o.passed == 1;
  assert o.passRate == YesReal(0.5);
  assert o.chainIntact;
  assert !o.tamperDetected;
  assert o.delta == YesReal(-0.25);
  assert o.regressed;
  assert o.packClaimStrength == EvidenceBacked;
  assert o.haEvidenceBundle == YesBundle(BundleOut(Has(7), [Has(21), Has(22)], Has(4), Has(2), EvidenceBacked));
  assert o.flags == [Assembled, Regression, Coerced, BundleAssembled];

  var empty := TwinCompute(Missing, Missing, Suite(Missing, Missing, Missing), [], NoPrior, Missing, Missing);
  assert empty.total == 0;
  assert empty.passed == 0;
  assert empty.passRate == NoReal;
  assert empty.chainIntact;
  assert !empty.tamperDetected;
  assert empty.delta == NoReal;
  assert !empty.regressed;
  assert empty.packClaimStrength == Insufficient;
  assert empty.haEvidenceBundle == NoBundle;
  assert empty.flags == [Assembled];

  var broken := TwinCompute(Has(1), Has(1), Suite(Has(1), Has(1), Has(1)),
                            [Test(Has(1), SeededStochastic, Pass, Has(2),
                                  YesPrng(PrngIn(Has(1), Has(1), YesReal(1.0))))],
                            HasPrior(Prior(Has(1), Has(9), YesReal(0.5))), Has(8), Missing);
  assert !broken.chainIntact;
  assert broken.tamperDetected;
  assert broken.packClaimStrength == ChainBroken;
  assert broken.flags == [Assembled, Tamper];
}

// ---------------------------------------------------------------------------
// TwinComputeFull: driver entry point.  The whole body is the single call below;
// no ensures are declared here (all of them live on TwinCompute).
// ---------------------------------------------------------------------------
method TwinComputeFull(quarter: Cov, aiuc: Cov, suite: Suite, tests: seq<Test>,
                       prior: MaybePrior, declaredDigest: Cov, subject: Cov) returns (o: Out)
{
  o := TwinCompute(quarter, aiuc, suite, tests, prior, declaredDigest, subject);
}

// ---------------------------------------------------------------------------
// AssertSpec: consumer that calls TwinCompute and asserts every pinned clause.
// ---------------------------------------------------------------------------
method AssertSpec(quarter: Cov, aiuc: Cov, suite: Suite, tests: seq<Test>,
                  prior: MaybePrior, declaredDigest: Cov, subject: Cov)
{
  var o := TwinCompute(quarter, aiuc, suite, tests, prior, declaredDigest, subject);
  reveal EchoesInput();
  assert o.quarter == quarter;
  assert o.aiucVersion == aiuc;
  assert o.suite == suite;
  assert o.priorQuarter == prior;
  assert o.declaredPriorPackDigest == declaredDigest;
  assert o.perTest == TestsOut(tests);
  assert o.total == |tests|;
  assert o.passed == PassedCount(TestsOut(tests));
  assert o.passRate == RateOf(|tests|, PassedCount(TestsOut(tests)));
  assert o.chainIntact == ChainIntact(prior, declaredDigest);
  assert o.tamperDetected == TamperOf(prior, ChainIntact(prior, declaredDigest));
  assert o.delta == DeltaOf(RateOf(|tests|, PassedCount(TestsOut(tests))), prior);
  assert o.regressed == RegressedOf(DeltaOf(RateOf(|tests|, PassedCount(TestsOut(tests))), prior));
  assert o.packClaimStrength == VerdictOf(TamperOf(prior, ChainIntact(prior, declaredDigest)), |tests|);
  assert o.haEvidenceBundle == BundleOf(subject, TestsOut(tests), suite.sver, aiuc,
                                        VerdictOf(TamperOf(prior, ChainIntact(prior, declaredDigest)), |tests|));
  assert o.flags == FlagsOf(TamperOf(prior, ChainIntact(prior, declaredDigest)),
                            RegressedOf(DeltaOf(RateOf(|tests|, PassedCount(TestsOut(tests))), prior)),
                            AnyCoerced(tests),
                            BundleOf(subject, TestsOut(tests), suite.sver, aiuc,
                                     VerdictOf(TamperOf(prior, ChainIntact(prior, declaredDigest)), |tests|)).YesBundle?);
}

// ---------------------------------------------------------------------------
// Concrete fixtures for the witness lemmas (same abstract tokens as
// ConcreteConsumer above: Has(k) is a distinct non-empty string "Sk").
// ---------------------------------------------------------------------------
function WTestPass(): Test {
  Test(Has(11), Deterministic, Pass, Has(21), NoPrng)
}

function WTestForbiddenFail(): Test {
  Test(Has(12), Forbidden, Fail, Has(22),
       YesPrng(PrngIn(Has(31), Has(41), YesReal(10.0))))
}

// Witness 1: first-pack / clean-chain / coerced-row projection and bundle.
// No `requires`, so its false-ensures control is unsatisfiable (non-vacuous).
lemma WitnessFirstPackProjection()
  ensures TestsOut([WTestPass(), WTestForbiddenFail()]) ==
    [TestOut(Has(11), Deterministic, false, Pass, Has(21), NoPrng),
     TestOut(Has(12), Estimated, true, Fail, Has(22),
             YesPrng(PrngIn(Has(31), Has(41), YesReal(10.0))))]
  ensures PassedCount(TestsOut([WTestPass(), WTestForbiddenFail()])) == 1
  ensures RateOf(2, 1) == YesReal(0.5)
  ensures ChainIntact(NoPrior, Missing) == true
  ensures TamperOf(NoPrior, true) == false
  ensures VerdictOf(false, 2) == EvidenceBacked
  ensures BundleOf(Has(7), TestsOut([WTestPass(), WTestForbiddenFail()]), Has(4), Has(2), EvidenceBacked) ==
    YesBundle(BundleOut(Has(7), [Has(21), Has(22)], Has(4), Has(2), EvidenceBacked))
  ensures FlagsOf(false, false, true, true) == [Assembled, Coerced, BundleAssembled]
{
  TestsOutTwo(WTestPass(), WTestForbiddenFail());
  PassedCountTwo(TestOut(Has(11), Deterministic, false, Pass, Has(21), NoPrng),
                 TestOut(Has(12), Estimated, true, Fail, Has(22),
                         YesPrng(PrngIn(Has(31), Has(41), YesReal(10.0)))));
  ReceiptsTwo(TestOut(Has(11), Deterministic, false, Pass, Has(21), NoPrng),
              TestOut(Has(12), Estimated, true, Fail, Has(22),
                      YesPrng(PrngIn(Has(31), Has(41), YesReal(10.0)))));
}

// Witness 2: tampered chain, negative delta, exact edge delta == 0.
lemma WitnessTamperedChain()
  ensures DeltaOf(YesReal(0.5), HasPrior(Prior(Has(9), Has(8), YesReal(0.75)))) == YesReal(-0.25)
  ensures RegressedOf(YesReal(-0.25)) == true
  ensures RegressedOf(YesReal(0.0)) == false
  ensures ChainIntact(HasPrior(Prior(Has(9), Has(8), YesReal(0.75))), Has(7)) == false
  ensures TamperOf(HasPrior(Prior(Has(9), Has(8), YesReal(0.75))), false) == true
  ensures VerdictOf(true, 2) == ChainBroken
  ensures FlagsOf(true, true, false, false) == [Assembled, Tamper, Regression]
{
}

// Witness 3: empty pack / no prior defaults.
lemma WitnessEmptyPack()
  ensures TestsOut([]) == []
  ensures PassedCount([]) == 0
  ensures RateOf(0, 0) == NoReal
  ensures DeltaOf(NoReal, HasPrior(Prior(Missing, Missing, YesReal(0.5)))) == NoReal
  ensures RegressedOf(NoReal) == false
  ensures VerdictOf(false, 0) == Insufficient
  ensures BundleOf(Missing, [], Missing, Missing, Insufficient) == NoBundle
  ensures FlagsOf(false, false, false, false) == [Assembled]
{
}
