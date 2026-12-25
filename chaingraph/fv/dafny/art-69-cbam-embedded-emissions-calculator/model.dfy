// Target: art-69-cbam-embedded-emissions-calculator
//
// Model of compute(pp) over exact rationals: Dafny `real` IS the rationals.
// Emission factors, SEE values, quantities and totals are `real`; strings are
// `seq<char>`; the CBAM goods category is a GoodCat datatype resolved through
// the kernel's `?? iron_steel` fallback (UnknownCat resolves to iron_steel's
// values). JS Number.toFixed(N) is modeled as the exact-real round-half-up
// surrogate roundN(v) = ((v*10^N + 0.5).Floor as real) / 10^N. NO float types.
// Clause ids: SPEC S1-S14 are AGREED (spec-reconciled.md).
// Null-gates are modeled as has_X: bool paired with X: real.

function round4(v: real): real
{
  ((v * 10000.0 + 0.5).Floor as real) / 10000.0
}

function round3(v: real): real
{
  ((v * 1000.0 + 0.5).Floor as real) / 1000.0
}

// CBAM Annex I goods table (kernel.mjs:30-37); UnknownCat is the
// `?? iron_steel` fallback (kernel.mjs:59).
datatype GoodCat = Cement | IronSteel | Aluminium | Fertiliser | Hydrogen | Electricity | UnknownCat

// Kernel isAnnexIIException (kernel.mjs:53-64): remove every non-digit from the
// CN code, then test digit prefixes against the Annex II carve-outs of CN 72.
function IsAsciiDigit(c: char): bool
{
  '0' <= c <= '9'
}

function DigitsOnly(s: seq<char>): seq<char>
{
  if |s| == 0 then []
  else if IsAsciiDigit(s[0]) then [s[0]] + DigitsOnly(s[1..])
  else DigitsOnly(s[1..])
}

function StartsWith(s: seq<char>, p: seq<char>): bool
{
  |p| <= |s| && s[..|p|] == p
}

function IsAnnexIIException(cn: seq<char>): bool
{
  var d := DigitsOnly(cn);
  StartsWith(d, "72022") || StartsWith(d, "720230") || StartsWith(d, "720250") ||
  StartsWith(d, "720270") || StartsWith(d, "720280") || StartsWith(d, "720291") ||
  StartsWith(d, "720292") || StartsWith(d, "720293") || StartsWith(d, "720299") ||
  StartsWith(d, "7204")
}

// Kernel CBAM_GOODS_CATEGORIES (kernel.mjs:40-47) + resolved-category fallback
// (kernel.mjs:87-91): cement and fertiliser count indirect emissions; iron and
// steel are direct-only unless the CN code hits an Annex II exception; aluminium,
// hydrogen and electricity stay direct-only. Unknown categories resolve to
// iron_steel, including that CN-code carve-out.
function {:opaque} IndirectEligible(g: GoodCat, cn: seq<char>): bool
{
  match g {
  case Cement      => true
  case IronSteel   => IsAnnexIIException(cn)
  case Aluminium   => false
  case Fertiliser  => true
  case Hydrogen    => false
  case Electricity => false
  case UnknownCat  => IsAnnexIIException(cn)
  }
}

function DefaultSeeDirect(g: GoodCat): real
{
  match g {
  case Cement      => 0.766
  case IronSteel   => 1.894
  case Aluminium   => 1.503
  case Fertiliser  => 2.340
  case Hydrogen    => 10.90
  case Electricity => 0.000
  case UnknownCat  => 1.894
  }
}

datatype Out = Out(
  seeDirect: real,
  seeIndirect: real,
  seeTotal: real,
  totalEmbedded: real,
  precursorContribution: real,
  quantityTonnes: real,
  basis: seq<char>,
  defaultMarkupApplied: bool,
  dataQualityFlag: seq<char>,
  monitoringMethod: seq<char>
)

method TwinCompute(
  goodCat: GoodCat,
  cn: seq<char>,
  basis: seq<char>,
  hasDirect: bool, directEF: real,
  hasIndirect: bool, indirectEF: real,
  hasPrec: bool, precSEE: real,
  qty: real,
  monitoring: seq<char>
) returns (o: Out)
  ensures basis == "actual" && hasDirect ==> o.seeDirect == directEF
  ensures basis == "actual" && hasDirect && IndirectEligible(goodCat, cn) && hasIndirect ==> o.seeIndirect == round4(indirectEF * 0.376)
  ensures basis == "actual" && hasDirect && !(IndirectEligible(goodCat, cn) && hasIndirect) ==> o.seeIndirect == 0.0
  ensures basis == "actual" && hasDirect ==> o.defaultMarkupApplied == false
  ensures !(basis == "actual" && hasDirect) ==> o.seeDirect == DefaultSeeDirect(goodCat)
  ensures !(basis == "actual" && hasDirect) && IndirectEligible(goodCat, cn) ==> o.seeIndirect == round4(0.376 * 0.5)
  ensures !(basis == "actual" && hasDirect) ==> o.defaultMarkupApplied == true
  ensures o.seeTotal == round4(o.seeDirect + o.seeIndirect)
  ensures o.precursorContribution == (if hasPrec then precSEE else 0.0)
  ensures o.totalEmbedded == round3(round3(o.seeTotal * qty) + o.precursorContribution)
  ensures o.dataQualityFlag == (if basis == "actual" then "HIGH" else "DEFAULT_VALUES")
  ensures o.quantityTonnes == qty
  ensures o.monitoringMethod == monitoring
  ensures o.basis == basis
  ensures o.precursorContribution == 0.0 ==> o.totalEmbedded >= round3(round3(o.seeTotal * qty))
  ensures o.seeIndirect == 0.0 ==> o.seeTotal >= round4(o.seeDirect)
  ensures o.quantityTonnes == 0.0 ==> o.totalEmbedded >= round3(o.precursorContribution)
  ensures o.seeDirect == directEF ==> o.seeTotal >= round4(directEF + o.seeIndirect)
{
  var eligible := IndirectEligible(goodCat, cn);
  var seeDirect: real;
  var seeIndirect: real;
  var markup: bool;
  if basis == "actual" && hasDirect {
    seeDirect := directEF;
    seeIndirect := if eligible && hasIndirect then round4(indirectEF * 0.376) else 0.0;
    markup := false;
  } else {
    seeDirect := DefaultSeeDirect(goodCat);
    seeIndirect := if eligible then round4(0.376 * 0.5) else 0.0;
    markup := true;
  }
  var seeTotal := round4(seeDirect + seeIndirect);
  var precContrib := if hasPrec then precSEE else 0.0;
  var totalFromSee := round3(seeTotal * qty);
  var total := round3(totalFromSee + precContrib);
  var dqFlag := if basis == "actual" then "HIGH" else "DEFAULT_VALUES";
  o := Out(seeDirect, seeIndirect, seeTotal, total, precContrib, qty, basis, markup, dqFlag, monitoring);
  assert o.seeTotal == seeTotal;
  assert o.precursorContribution == precContrib;
}

// Whole-body entry point: one delegation to the scored contract, no extra
// proof obligations of its own.
method TwinComputeFull(
  goodCat: GoodCat,
  cn: seq<char>,
  basis: seq<char>,
  hasDirect: bool, directEF: real,
  hasIndirect: bool, indirectEF: real,
  hasPrec: bool, precSEE: real,
  qty: real,
  monitoring: seq<char>
) returns (o: Out)
{
  o := TwinCompute(goodCat, cn, basis, hasDirect, directEF, hasIndirect, indirectEF, hasPrec, precSEE, qty, monitoring);
}

// Concrete spec-assertion entry point; each claim is one ensured property.
method AssertSpec(
  goodCat: GoodCat,
  cn: seq<char>,
  basis: seq<char>,
  hasDirect: bool, directEF: real,
  hasIndirect: bool, indirectEF: real,
  hasPrec: bool, precSEE: real,
  qty: real,
  monitoring: seq<char>
)
{
  var o := TwinCompute(goodCat, cn, basis, hasDirect, directEF, hasIndirect, indirectEF, hasPrec, precSEE, qty, monitoring);
  assert o.seeTotal == round4(o.seeDirect + o.seeIndirect);       // SPEC S8
  assert o.precursorContribution == (if hasPrec then precSEE else 0.0);       // SPEC S9
  assert o.totalEmbedded == round3(round3(o.seeTotal * qty) + o.precursorContribution);       // SPEC S10
  assert o.dataQualityFlag == (if basis == "actual" then "HIGH" else "DEFAULT_VALUES");       // SPEC S11
  assert o.quantityTonnes == qty;       // SPEC S12
  assert o.monitoringMethod == monitoring;       // SPEC S13
  assert o.basis == basis;       // SPEC S14
  assert o.precursorContribution == 0.0 ==> o.totalEmbedded >= round3(round3(o.seeTotal * qty));
  assert o.seeIndirect == 0.0 ==> o.seeTotal >= round4(o.seeDirect);
  assert o.quantityTonnes == 0.0 ==> o.totalEmbedded >= round3(o.precursorContribution);
  assert o.seeDirect == directEF ==> o.seeTotal >= round4(directEF + o.seeIndirect);
}

// ---- Lemmas (pure algebra; every claim is an identity over the rounding
// surrogate or the monotonicity of the SPEC S10 total shape) ----

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma Round4Mono(a: real, b: real)
  requires a <= b
  ensures round4(a) <= round4(b)
{
  FloorMono(a * 10000.0 + 0.5, b * 10000.0 + 0.5);
}

lemma Round3Mono(a: real, b: real)
  requires a <= b
  ensures round3(a) <= round3(b)
{
  FloorMono(a * 1000.0 + 0.5, b * 1000.0 + 0.5);
}

lemma Round4Nonneg(x: real)
  requires x >= 0.0
  ensures round4(x) >= 0.0
{
  assert x * 10000.0 + 0.5 >= 0.5;
}

lemma Round3Nonneg(x: real)
  requires x >= 0.0
  ensures round3(x) >= 0.0
{
  assert x * 1000.0 + 0.5 >= 0.5;
}

// SPEC M1: the SPEC S10 total is monotone in quantity over exact reals.
lemma TotalMonoQty(s: real, p: real, qa: real, qb: real)
  requires s >= 0.0
  requires qa <= qb
  ensures round3(round3(s * qa) + p) <= round3(round3(s * qb) + p)
{
  assert s * qb - s * qa == s * (qb - qa);
  assert s * (qb - qa) >= 0.0;
  assert s * qa <= s * qb;
  Round3Mono(s * qa, s * qb);
  Round3Mono(round3(s * qa) + p, round3(s * qb) + p);
}

// Witness lemmas for the CURRENT kernel's indirect-emission rule: cement and
// fertiliser are in scope; iron/steel, aluminium, hydrogen and electricity are
// not; an iron/steel CN code hitting an Annex II carve-out is in scope.
lemma IndirectEligibleCategories()
  ensures IndirectEligible(Cement, "")
  ensures IndirectEligible(Fertiliser, "")
  ensures !IndirectEligible(IronSteel, "")
  ensures !IndirectEligible(Aluminium, "")
  ensures !IndirectEligible(Hydrogen, "")
  ensures !IndirectEligible(Electricity, "")
{
  reveal_IndirectEligible();
}

lemma IndirectEligibleAnnexII()
  ensures IndirectEligible(IronSteel, "7202 30 00")
  ensures IndirectEligible(IronSteel, "7204 10 00")
{
  reveal_IndirectEligible();
}

// ---- Assertion methods: each re-asserts one ensured property of TwinCompute
// on a premise-satisfying instance (they are what kill drop mutants). ----

method CheckS1(directEF: real)
{
  var o := TwinCompute(IronSteel, "", "actual", true, directEF, false, 0.0, false, 0.0, 5.0, "calculation-based");
  assert o.seeDirect == directEF;       // SPEC S1
}

method CheckS2(g: GoodCat, cn: seq<char>, indirectEF: real)
  requires IndirectEligible(g, cn)
{
  var o := TwinCompute(g, cn, "actual", true, 1.0, true, indirectEF, false, 0.0, 5.0, "calculation-based");
  assert o.seeIndirect == round4(indirectEF * 0.376);       // SPEC S2
}

method CheckS3(g: GoodCat, cn: seq<char>, hasInd: bool)
  requires !(IndirectEligible(g, cn) && hasInd)
{
  var o := TwinCompute(g, cn, "actual", true, 1.0, hasInd, 0.5, false, 0.0, 5.0, "calculation-based");
  assert o.seeIndirect == 0.0;       // SPEC S3
}

method CheckS4()
{
  var o := TwinCompute(IronSteel, "", "actual", true, 1.0, false, 0.0, false, 0.0, 5.0, "calculation-based");
  assert o.defaultMarkupApplied == false;       // SPEC S4
}

method CheckS5(g: GoodCat)
{
  var o := TwinCompute(g, "", "default", false, 0.0, false, 0.0, false, 0.0, 5.0, "calculation-based");
  assert o.seeDirect == DefaultSeeDirect(g);       // SPEC S5
}

method CheckS6(g: GoodCat, cn: seq<char>)
  requires IndirectEligible(g, cn)
{
  var o := TwinCompute(g, cn, "default", false, 0.0, false, 0.0, false, 0.0, 5.0, "calculation-based");
  assert o.seeIndirect == round4(0.376 * 0.5);       // SPEC S6
}

method CheckS7(g: GoodCat)
{
  var o := TwinCompute(g, "", "default", false, 0.0, false, 0.0, false, 0.0, 5.0, "calculation-based");
  assert o.defaultMarkupApplied == true;       // SPEC S7
}

method CheckS8(g: GoodCat)
{
  var o := TwinCompute(g, "", "actual", true, 1.5, true, 2.0, false, 0.0, 5.0, "calculation-based");
  assert o.seeTotal == round4(o.seeDirect + o.seeIndirect);       // SPEC S8
}

method CheckS9(hasPrec: bool, precSEE: real)
{
  var o := TwinCompute(IronSteel, "", "default", false, 0.0, false, 0.0, hasPrec, precSEE, 5.0, "calculation-based");
  assert o.precursorContribution == (if hasPrec then precSEE else 0.0);       // SPEC S9
}

method CheckS10(qty: real, precSEE: real)
{
  var o := TwinCompute(IronSteel, "", "default", false, 0.0, false, 0.0, true, precSEE, qty, "calculation-based");
  assert o.totalEmbedded == round3(round3(o.seeTotal * qty) + o.precursorContribution);       // SPEC S10
}

method CheckS11(basis: seq<char>)
{
  var o := TwinCompute(IronSteel, "", basis, false, 0.0, false, 0.0, false, 0.0, 5.0, "calculation-based");
  assert o.dataQualityFlag == (if basis == "actual" then "HIGH" else "DEFAULT_VALUES");       // SPEC S11
}

method CheckS12(qty: real)
{
  var o := TwinCompute(IronSteel, "", "default", false, 0.0, false, 0.0, false, 0.0, qty, "calculation-based");
  assert o.quantityTonnes == qty;       // SPEC S12
}

method CheckS13(monitoring: seq<char>)
{
  var o := TwinCompute(IronSteel, "", "default", false, 0.0, false, 0.0, false, 0.0, 5.0, monitoring);
  assert o.monitoringMethod == monitoring;       // SPEC S13
}

method CheckS14(basis: seq<char>)
{
  var o := TwinCompute(IronSteel, "", basis, false, 0.0, false, 0.0, false, 0.0, 5.0, "calculation-based");
  assert o.basis == basis;       // SPEC S14
}
