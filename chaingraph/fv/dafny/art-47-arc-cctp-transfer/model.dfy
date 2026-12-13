// Target: art-47-arc-cctp-transfer
// Dafny model. Model of compute(pp) over exact reals, ints and bools.
// NO float types anywhere. The two membership tables (13 CCTP v2 domains and
// 10 Fast Transfer pairs) are predicates over seq<char>. src and dst are
// POST-NORMALISATION inputs supplied by the twin driver.

predicate isDomain(s: seq<char>)
{
  s == "ethereum" || s == "base" || s == "arbitrum" || s == "optimism" ||
  s == "polygon" || s == "avalanche" || s == "solana" || s == "noble" ||
  s == "sui" || s == "linea" || s == "arc" || s == "unichain" || s == "worldchain"
}

predicate isFastPair(a: seq<char>, b: seq<char>)
{
  (a == "ethereum" && (b == "base" || b == "arbitrum" || b == "optimism" || b == "arc")) ||
  (a == "base" && (b == "ethereum" || b == "arc")) ||
  (a == "arbitrum" && b == "ethereum") ||
  (a == "optimism" && b == "ethereum") ||
  (a == "arc" && (b == "ethereum" || b == "base"))
}

function b2i(b: bool): int
{
  if b then 1 else 0
}

function verdictOf(fail: int, warn: int): seq<char>
{
  if fail == 0 then (if warn == 0 then "PASS" else "WARN") else "FAIL"
}

function gradeOf(fail: int, warn: int): seq<char>
{
  if fail == 0 && warn == 0 then "A"
  else if fail == 0 && warn == 1 then "B"
  else if fail == 0 && warn <= 3 then "C"
  else if fail == 1 then "D"
  else if fail == 2 then "E"
  else "F"
}

lemma B2INonneg(b: bool)
  ensures b2i(b) >= 0
{
}

lemma WarnNonneg(a: bool, b: bool, c: bool, d: bool, e: bool)
  ensures b2i(a) + b2i(b) + b2i(c) + b2i(d) + b2i(e) >= 0
{
  B2INonneg(a);
  B2INonneg(b);
  B2INonneg(c);
  B2INonneg(d);
  B2INonneg(e);
}

lemma FailBound(dp: bool)
  ensures (if dp then 0 else 1) >= 0 && (if dp then 0 else 1) <= 1
{
}

lemma GradeVerdict(fail: int, warn: int)
  requires fail >= 0 && warn >= 0
  ensures verdictOf(fail, warn) == "PASS" ==> gradeOf(fail, warn) == "A"
  ensures verdictOf(fail, warn) == "FAIL" ==> fail >= 1
{
  if fail == 0 {
  }
}

lemma KnownDomains()
  ensures isDomain("arc") && isDomain("ethereum") && !isDomain("pacs.008")
{
}

lemma KnownFastPairs()
  ensures isFastPair("arc", "ethereum") && isFastPair("ethereum", "arc")
  ensures !isFastPair("base", "solana")
{
}

datatype Out = Out(
  domain_pass: bool,
  fast_warn: bool,
  hook_warn: bool,
  v1_warn: bool,
  lp_warn: bool,
  travel_warn: bool,
  fail_count: int,
  warn_count: int,
  verdict: seq<char>,
  grade: seq<char>,
  notional: real,
  source_domain: seq<char>,
  dest_domain: seq<char>,
  transfer_mode: seq<char>
)

method TwinCompute(
  source_domain_in: seq<char>, dest_domain_in: seq<char>,
  src: seq<char>, dst: seq<char>, notional: real,
  transfer_mode_in: seq<char>, hasHook: bool, usingV1: bool
) returns (o: Out)
  // SPEC S1
  ensures o.domain_pass == (isDomain(src) && isDomain(dst))
  // SPEC S2
  ensures o.fast_warn == (transfer_mode_in == "fast" && !isFastPair(src, dst))
  // SPEC S3
  ensures o.hook_warn == hasHook
  // SPEC S4
  ensures o.v1_warn == usingV1
  // SPEC S5
  ensures o.lp_warn == (transfer_mode_in == "fast" && notional > 1000000.0)
  // SPEC S6
  ensures o.travel_warn == (notional >= 3000.0)
  // SPEC S7
  ensures o.fail_count == (if o.domain_pass then 0 else 1)
  // SPEC S8
  ensures o.warn_count == b2i(o.fast_warn) + b2i(o.hook_warn) + b2i(o.v1_warn) + b2i(o.lp_warn) + b2i(o.travel_warn)
  // SPEC S9
  ensures o.verdict == verdictOf(o.fail_count, o.warn_count)
  // SPEC S10
  ensures o.grade == gradeOf(o.fail_count, o.warn_count)
  // SPEC S11
  ensures o.notional == notional
  // SPEC S12
  ensures o.source_domain == (if |src| > 0 then src else source_domain_in)
  // SPEC S13
  ensures o.dest_domain == (if |dst| > 0 then dst else dest_domain_in)
  // SPEC S14
  ensures o.transfer_mode == transfer_mode_in
  // CANDIDATE S15
  ensures o.fail_count <= 1
  // CANDIDATE S16
  ensures o.verdict == "PASS" ==> o.grade == "A"
{
  var dp := isDomain(src) && isDomain(dst);
  var fw := transfer_mode_in == "fast" && !isFastPair(src, dst);
  var hw := hasHook;
  var vw := usingV1;
  var lw := transfer_mode_in == "fast" && notional > 1000000.0;
  var tw := notional >= 3000.0;
  var fc := if dp then 0 else 1;
  var wc := b2i(fw) + b2i(hw) + b2i(vw) + b2i(lw) + b2i(tw);
  WarnNonneg(fw, hw, vw, lw, tw);
  FailBound(dp);
  GradeVerdict(fc, wc);
  o := Out(dp, fw, hw, vw, lw, tw, fc, wc, verdictOf(fc, wc), gradeOf(fc, wc),
           notional, (if |src| > 0 then src else source_domain_in),
           (if |dst| > 0 then dst else dest_domain_in), transfer_mode_in);
}

method AssertSpec(
  source_domain_in: seq<char>, dest_domain_in: seq<char>,
  src: seq<char>, dst: seq<char>, notional: real,
  transfer_mode_in: seq<char>, hasHook: bool, usingV1: bool
)
{
  var o := TwinCompute(source_domain_in, dest_domain_in, src, dst, notional, transfer_mode_in, hasHook, usingV1);
  assert o.domain_pass == (isDomain(src) && isDomain(dst));
  assert o.fast_warn == (transfer_mode_in == "fast" && !isFastPair(src, dst));
  assert o.hook_warn == hasHook;
  assert o.v1_warn == usingV1;
  assert o.lp_warn == (transfer_mode_in == "fast" && notional > 1000000.0);
  assert o.travel_warn == (notional >= 3000.0);
  assert o.fail_count == (if o.domain_pass then 0 else 1);
  assert o.warn_count == b2i(o.fast_warn) + b2i(o.hook_warn) + b2i(o.v1_warn) + b2i(o.lp_warn) + b2i(o.travel_warn);
  assert o.verdict == verdictOf(o.fail_count, o.warn_count);
  assert o.grade == gradeOf(o.fail_count, o.warn_count);
  assert o.notional == notional;
  assert o.source_domain == (if |src| > 0 then src else source_domain_in);
  assert o.dest_domain == (if |dst| > 0 then dst else dest_domain_in);
  assert o.transfer_mode == transfer_mode_in;
  assert o.fail_count <= 1;
  assert o.verdict == "PASS" ==> o.grade == "A";
  KnownDomains();
  KnownFastPairs();
  var fixture := TwinCompute("arc", "ethereum", "arc", "ethereum", 50000.0, "fast", false, false);
  assert fixture.domain_pass == true;
  assert fixture.fast_warn == false;
  assert fixture.travel_warn == true;
  assert fixture.fail_count == 0;
  assert fixture.warn_count == 1;
  assert fixture.verdict == "WARN";
  assert fixture.grade == "B";
}
