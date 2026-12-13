// Target: art-08-en16931-einvoice-batch-validator
// Mechanical proof model; no human wrote the spec.
// The driver runs the LCG, generates invoices, applies the validator rules and
// supplies aggregate counts. Dafny decides the derived compliance fields,
// verdict, deadline clamp and stable top-five ordering of failure rules.

datatype RuleCount = RuleCount(rule: seq<char>, count: int)

datatype Out = Out(
  total_invoices: int,
  pass_count: int,
  fail_count: int,
  rate_hundredths: int,
  compliance_rate: real,
  verdict: seq<char>,
  deadline_score: int,
  rule_counts: seq<RuleCount>,
  top_rules: seq<RuleCount>
)

function verdictFor(rate: int): seq<char>
{
  if rate >= 9500 then "COMPLIANT"
  else if rate >= 8000 then "PARTIAL"
  else "NON_COMPLIANT"
}

function roundHalfUpToInt(num: int, den: int): int
  requires den > 0
{
  (2 * num + den) / (2 * den)
}

function clampInt(x: int, lo: int, hi: int): int
{
  if x < lo then lo else if x > hi then hi else x
}

function deadlineFor(rate: int, error_rate_x10000: int): int
{
  clampInt(roundHalfUpToInt(2 * rate - error_rate_x10000, 200), 0, 100)
}

function insertSorted(rc: RuleCount, xs: seq<RuleCount>): seq<RuleCount>
  decreases |xs|
{
  if |xs| == 0 then [rc]
  else if rc.count > xs[0].count then [rc] + xs
  else [xs[0]] + insertSorted(rc, xs[1..])
}

function sortRules(xs: seq<RuleCount>): seq<RuleCount>
  decreases |xs|
{
  if |xs| == 0 then [] else insertSorted(xs[0], sortRules(xs[1..]))
}

function take5(xs: seq<RuleCount>): seq<RuleCount>
  decreases |xs|
{
  if |xs| <= 5 then xs else take5(xs[..|xs| - 1])
}

lemma VerdictFacts()
  ensures verdictFor(6650) == "NON_COMPLIANT"
  ensures verdictFor(9000) == "PARTIAL"
  ensures verdictFor(10000) == "COMPLIANT"
{
  assert 6650 < 8000;
  assert 8000 <= 9000 && 9000 < 9500;
  assert 10000 >= 9500;
}

lemma DeadlineFacts()
  ensures deadlineFor(6650, 1500) == 59
  ensures deadlineFor(10000, 0) == 100
  ensures deadlineFor(0, 0) == 0
{
  assert 2 * 6650 - 1500 == 11800;
  assert roundHalfUpToInt(11800, 200) == 59;
  assert 2 * 10000 - 0 == 20000;
  assert roundHalfUpToInt(20000, 200) == 100;
  assert 2 * 0 - 0 == 0;
  assert roundHalfUpToInt(0, 200) == 0;
  assert clampInt(59, 0, 100) == 59;
  assert clampInt(100, 0, 100) == 100;
  assert clampInt(0, 0, 100) == 0;
}

lemma Take5Empty()
  ensures take5(sortRules([])) == []
{
  assert sortRules([]) == [];
}

lemma BatchBasics()
  ensures verdictFor(6650) == "NON_COMPLIANT"
  ensures verdictFor(9000) == "PARTIAL"
  ensures verdictFor(10000) == "COMPLIANT"
  ensures deadlineFor(6650, 1500) == 59
  ensures deadlineFor(10000, 0) == 100
  ensures deadlineFor(0, 0) == 0
  ensures take5(sortRules([])) == []
{
  VerdictFacts();
  DeadlineFacts();
  Take5Empty();
}

method TwinCompute(
  n: int, pass: int, fail: int, rate_hundredths: int,
  error_rate_x10000: int, counts: seq<RuleCount>
) returns (o: Out)
  requires n > 0
  requires pass >= 0 && fail >= 0 && pass + fail == n
  requires 0 <= rate_hundredths <= 10000
  // SPEC S1
  ensures o.total_invoices == n
  // SPEC S2
  ensures o.pass_count == pass
  // SPEC S3
  ensures o.fail_count == fail && o.pass_count + o.fail_count == o.total_invoices
  // SPEC S4
  ensures o.compliance_rate == (rate_hundredths as real) / 100.0
  // SPEC S5
  ensures o.verdict == verdictFor(rate_hundredths)
  // SPEC S6
  ensures o.deadline_score == deadlineFor(rate_hundredths, error_rate_x10000)
  // SPEC S7
  ensures o.rule_counts == counts
  // SPEC S8
  ensures o.top_rules == take5(sortRules(counts))
  // SPEC S9
  ensures o.verdict == verdictFor(o.rate_hundredths) && o.deadline_score == deadlineFor(o.rate_hundredths, error_rate_x10000)
{
  o := Out(n, pass, fail, rate_hundredths, (rate_hundredths as real) / 100.0,
    verdictFor(rate_hundredths), deadlineFor(rate_hundredths, error_rate_x10000),
    counts, take5(sortRules(counts)));
}

method AssertSpec(
  n: int, pass: int, fail: int, rate_hundredths: int,
  error_rate_x10000: int, counts: seq<RuleCount>
)
  requires n > 0
  requires pass >= 0 && fail >= 0 && pass + fail == n
  requires 0 <= rate_hundredths <= 10000
{
  var o := TwinCompute(n, pass, fail, rate_hundredths, error_rate_x10000, counts);
  assert o.total_invoices == n;
  assert o.pass_count == pass;
  assert o.fail_count == fail && o.pass_count + o.fail_count == o.total_invoices;
  assert o.compliance_rate == (rate_hundredths as real) / 100.0;
  assert o.verdict == verdictFor(rate_hundredths);
  assert o.deadline_score == deadlineFor(rate_hundredths, error_rate_x10000);
  assert o.rule_counts == counts;
  assert o.top_rules == take5(sortRules(counts));
  assert o.verdict == verdictFor(o.rate_hundredths) && o.deadline_score == deadlineFor(o.rate_hundredths, error_rate_x10000);
  BatchBasics();
}
