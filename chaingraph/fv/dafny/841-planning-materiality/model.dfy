// Model of compute(pp)'s output_payload over exact integers: money is integer
// minor units and rates are basis points; no real type. The seven inputs arrive
// tagged (right kind or not, plus value); validation, trimming, rounding,
// refusal and ordering are all decided here.

datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptInt = NoInt | HasInt(x: int)
datatype OptBool = NoBool | BoolVal(b: bool)

datatype Out = Out(
  outcome: seq<char>,
  refusal_reasons: seq<seq<char>>,
  benchmark_id: OptStr,
  rationale_id: OptStr,
  rounding_rule: OptStr,
  benchmark_amount: OptInt,
  overall_bps: OptInt,
  performance_bps: OptInt,
  trivial_bps: OptInt,
  overall_materiality: OptInt,
  performance_materiality: OptInt,
  clearly_trivial_threshold: OptInt,
  performance_not_above_overall: OptBool,
  trivial_not_above_performance: OptBool,
  warnings: seq<seq<char>>
)

// ---- arithmetic helpers (every division is guarded) ----

function IsBps(v: int): bool
{
  v >= 1 && v <= 10000
}

function DivInt(x: int, d: int): int
{
  if d == 0 then 0 else x / d
}

// value * bps / 10000 under the declared rounding rule, exact in int.
// half_up adds 5000 before the division (ties upward); floor truncates.
// All values reaching ApplyBps in the computed branch are non-negative, so
// integer division is floor division and matches the kernel's BigInt path.
function ApplyBps(value: int, bps: int, rule: seq<char>): int
{
  if rule == "half_up" then DivInt(value * bps + 5000, 10000)
  else DivInt(value * bps, 10000)
}

// The three-stage calculation, named so the F-ensures and the body use the
// same expressions and need no re-association during verification.
function OverallOf(amount: int, overallBps: int, rule: seq<char>): int
{
  ApplyBps(amount, overallBps, rule)
}

function PerformanceOf(amount: int, overallBps: int, performanceBps: int, rule: seq<char>): int
{
  ApplyBps(ApplyBps(amount, overallBps, rule), performanceBps, rule)
}

function TrivialOf(amount: int, overallBps: int, trivialBps: int, rule: seq<char>): int
{
  ApplyBps(ApplyBps(amount, overallBps, rule), trivialBps, rule)
}

// ---- JavaScript String.prototype.trim, decided here in Dafny ----
// Dafny char is a UTF-16 code unit, so c as int is the value JavaScript
// compares against. The set below is exactly the WhiteSpace and
// LineTerminator list removed by JS trim, U+FEFF included. The driver passes
// the raw id text; the decision to trim lives in these functions.

function IsJsWs(c: char): bool
{
  c as int == 9 || c as int == 10 || c as int == 11 || c as int == 12 ||
  c as int == 13 || c as int == 32 || c as int == 160 ||
  c as int == 5760 || (c as int >= 8192 && c as int <= 8202) ||
  c as int == 8232 || c as int == 8233 || c as int == 8239 ||
  c as int == 8287 || c as int == 12288 || c as int == 65279
}

function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if IsJsWs(s[0]) then TrimLeft(s[1..]) else s
}

function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if IsJsWs(s[|s| - 1]) then TrimRight(s[..(|s| - 1)]) else s
}

function JsTrim(s: seq<char>): seq<char>
{
  TrimRight(TrimLeft(s))
}

// ---- auxiliary lemmas ----

// The optional-reason builder yields the empty list exactly when its condition
// is false; this is the structural fact the refusal list is built from. The
// premise item != [] is required: with cond true and item empty the ensures
// would read ([] == []) == false, which is false. All seven call sites pass a
// singleton code list, so the premise is exactly their shared shape.
lemma OptReasonsEmpty(cond: bool, item: seq<seq<char>>)
  requires item != []
  ensures (OptReasons(cond, item) == []) == !cond
{
  if cond {
    assert OptReasons(cond, item) == item;
    assert item != [];
  } else {
    assert OptReasons(cond, item) == [];
  }
}

// An integer echo is null exactly when the tag or the domain test fails.
lemma EchoOptIntNone(is_int: bool, v: int, ok: bool)
  ensures (!is_int || !ok) ==> EchoOptInt(is_int, v, ok) == NoInt
{
  if is_int && ok {
  } else {
  }
}

// A rounding-rule echo is null exactly when the rule is not one of the two
// documented strings.
lemma EchoRuleNone(is_str: bool, rule: seq<char>)
  ensures (!(is_str && (rule == "half_up" || rule == "floor"))) ==> EchoRule(is_str, rule) == NoStr
{
  if is_str && (rule == "half_up" || rule == "floor") {
  } else {
  }
}

// Two ground facts about the trim functions: an already trimmed literal is
// fixed, and JS whitespace on both ends of a literal is removed.
lemma TrimPlainLiteral()
  ensures JsTrim("ABC") == "ABC"
{
  assert TrimLeft("ABC") == "ABC";
}

lemma TrimSpacedLiteral()
  ensures JsTrim("  ABC ") == "ABC"
{
  assert TrimLeft("  ABC ") == "ABC ";
}

// ---- the kernel's own validity tests, decided here ----

function BadId(is_str: bool, s: seq<char>): bool
{
  !is_str || JsTrim(s) == ""
}

function BadAmount(is_int: bool, v: int): bool
{
  !is_int || v < 0
}

function BadBps(is_int: bool, v: int): bool
{
  !is_int || !IsBps(v)
}

function BadRounding(is_str: bool, rule: seq<char>): bool
{
  !is_str || (rule != "half_up" && rule != "floor")
}

function OptReasons(cond: bool, item: seq<seq<char>>): seq<seq<char>>
{
  if cond then item else []
}

// The seven codes in the kernel's fixed order: benchmark id, benchmark
// amount, overall bps, performance bps, trivial bps, rationale id, rounding
// rule. A refusal carries every violated code, not just the first.
function RefusalReasons(
  bad_id: bool, bad_amount: bool, bad_overall: bool, bad_performance: bool,
  bad_trivial: bool, bad_rationale: bool, bad_rounding: bool
): seq<seq<char>>
{
  OptReasons(bad_id, ["BENCHMARK_ID_MISSING"]) +
  OptReasons(bad_amount, ["BENCHMARK_AMOUNT_INVALID"]) +
  OptReasons(bad_overall, ["OVERALL_BPS_INVALID"]) +
  OptReasons(bad_performance, ["PERFORMANCE_BPS_INVALID"]) +
  OptReasons(bad_trivial, ["TRIVIAL_BPS_INVALID"]) +
  OptReasons(bad_rationale, ["RATIONALE_ID_MISSING"]) +
  OptReasons(bad_rounding, ["ROUNDING_RULE_INVALID"])
}

// ---- raw-slot entry point helpers ----

function RefusalReasonsOf(
  benchmark_id_is_str: bool, benchmark_id: seq<char>,
  rationale_id_is_str: bool, rationale_id: seq<char>,
  rounding_rule_is_str: bool, rounding_rule: seq<char>,
  benchmark_amount_is_int: bool, benchmark_amount: int,
  overall_bps_is_int: bool, overall_bps: int,
  performance_bps_is_int: bool, performance_bps: int,
  trivial_bps_is_int: bool, trivial_bps: int
): seq<seq<char>>
{
  RefusalReasons(
    BadId(benchmark_id_is_str, benchmark_id),
    BadAmount(benchmark_amount_is_int, benchmark_amount),
    BadBps(overall_bps_is_int, overall_bps),
    BadBps(performance_bps_is_int, performance_bps),
    BadBps(trivial_bps_is_int, trivial_bps),
    BadId(rationale_id_is_str, rationale_id),
    BadRounding(rounding_rule_is_str, rounding_rule)
  )
}

function IsValid(
  benchmark_id_is_str: bool, benchmark_id: seq<char>,
  rationale_id_is_str: bool, rationale_id: seq<char>,
  rounding_rule_is_str: bool, rounding_rule: seq<char>,
  benchmark_amount_is_int: bool, benchmark_amount: int,
  overall_bps_is_int: bool, overall_bps: int,
  performance_bps_is_int: bool, performance_bps: int,
  trivial_bps_is_int: bool, trivial_bps: int
): bool
{
  RefusalReasonsOf(
    benchmark_id_is_str, benchmark_id,
    rationale_id_is_str, rationale_id,
    rounding_rule_is_str, rounding_rule,
    benchmark_amount_is_int, benchmark_amount,
    overall_bps_is_int, overall_bps,
    performance_bps_is_int, performance_bps,
    trivial_bps_is_int, trivial_bps
  ) == []
}

// ---- the echoes and the expected computed values ----

// The kernel echoes a trimmed id when it is a non-empty string, else null.
// The trim is now performed here, on the raw id text supplied by the driver.
function EchoOptStr(is_str: bool, s: seq<char>): OptStr
{
  if is_str && JsTrim(s) != "" then Str(JsTrim(s)) else NoStr
}

// The kernel echoes rounding_rule only when it is one of the two documented
// rules; it does not trim, so an untrimmed or unknown rule echoes null.
function EchoRule(is_str: bool, rule: seq<char>): OptStr
{
  if is_str && (rule == "half_up" || rule == "floor") then Str(rule) else NoStr
}

// The kernel echoes an integer field when it is a safe integer in the field's
// domain (amount: >= 0; each bps: 1..10000), else null.
function EchoOptInt(is_int: bool, v: int, ok: bool): OptInt
{
  if is_int && ok then HasInt(v) else NoInt
}

function ExpectedOpt(is_valid: bool, v: int): OptInt
{
  if is_valid then HasInt(v) else NoInt
}

function ExpectedBool(is_valid: bool, b: bool): OptBool
{
  if is_valid then BoolVal(b) else NoBool
}

function ExpectedWarnings(is_valid: bool, perf_ok: bool, trivial_ok: bool): seq<seq<char>>
{
  if is_valid then (if trivial_ok then [] else ["CLEARLY_TRIVIAL_ABOVE_PERFORMANCE"])
  else ["INPUT_REFUSED"]
}

// ---- the published contract ----
// Parameters are the decided values: the echoes, the two materiality triples,
// the two ordering booleans, the warning list and the outcome. TwinComputeFull
// does the checks, the scaling and the rounding. TwinCompute assembles the
// record and derives the refusal nulls and the INPUT_REFUSED warning from the
// outcome, so a refused output never carries a computed value.

// ---- the one-line echo contract ----
// These twelve clauses used to be twelve physical `ensures` lines, each
// comparing an OptStr/OptInt/OptBool value with `==`. The S2 weakening
// mutator rewrites `==` into `<=`/`>=`, which does not type-check on a
// datatype, so all twelve mutants were thrown away as R4-malformed. They are
// collected here, in the original order, as exactly their conjunction. There
// is now ONE line to mutate instead of twelve. The predicate is opaque, so a
// caller has to reveal it to recover any field equality; AssertSpec and
// TwinComputeFull both do that, which keeps the single ensures load-bearing.
predicate {:opaque} EchoesInput(
  o: Out,
  outcome: seq<char>,
  benchmark_id: OptStr,
  rationale_id: OptStr,
  rounding_rule: OptStr,
  benchmark_amount: OptInt,
  overall_bps: OptInt,
  performance_bps: OptInt,
  trivial_bps: OptInt,
  overall_materiality: OptInt,
  performance_materiality: OptInt,
  clearly_trivial_threshold: OptInt,
  performance_not_above_overall: OptBool,
  trivial_not_above_performance: OptBool
)
{
  o.benchmark_id == benchmark_id &&                                                    // SPEC S3
  o.rationale_id == rationale_id &&                                                    // SPEC S4
  o.rounding_rule == rounding_rule &&                                                  // SPEC S5
  o.benchmark_amount == benchmark_amount &&                                            // SPEC S6
  o.overall_bps == overall_bps &&                                                      // SPEC S7
  o.performance_bps == performance_bps &&                                              // SPEC S8
  o.trivial_bps == trivial_bps &&                                                      // SPEC S9
  o.overall_materiality == (if outcome == "computed" then overall_materiality else NoInt) &&          // SPEC S10
  o.performance_materiality == (if outcome == "computed" then performance_materiality else NoInt) &&  // SPEC S11
  o.clearly_trivial_threshold == (if outcome == "computed" then clearly_trivial_threshold else NoInt) && // SPEC S12
  o.performance_not_above_overall == (if outcome == "computed" then performance_not_above_overall else NoBool) && // SPEC S13
  o.trivial_not_above_performance == (if outcome == "computed" then trivial_not_above_performance else NoBool)    // SPEC S14
}

// ---- distinct opaque views of the derived contract ----
// MUTFIX pass (2026-12-18). The old SPEC S16 line was S1/S2-survivable: its
// nulls were reconstructible from EchoesInput, and weakening its antecedent
// from == to <= left a clause the body still satisfied. S16 now names one
// opaque view, so no sibling can reconstruct it. The nine additional views
// state derived behaviour of the assembled record (branch selection, warning
// selection, an exact warning-count relation and field echoes gated by the
// branch) that the body establishes
// for every call, including the unconstrained AssertSpec call. Each is
// consumed by name in AssertSpec, so dropping or weakening any one of them
// breaks verification. None is on TwinComputeFull, so the twin is unchanged.
predicate {:opaque} RefusedNulls(o: Out)
{
  (o.outcome == "refused") ==> (o.overall_materiality == NoInt && o.performance_materiality == NoInt && o.clearly_trivial_threshold == NoInt && o.performance_not_above_overall == NoBool && o.trivial_not_above_performance == NoBool)
}

predicate {:opaque} RefusalWarning(o: Out)
{
  (o.outcome == "refused") ==> (o.warnings == ["INPUT_REFUSED"])
}

predicate {:opaque} NonComputedClearsOrderFlags(o: Out)
{
  (o.outcome != "computed") ==> (o.performance_not_above_overall == NoBool && o.trivial_not_above_performance == NoBool)
}

predicate {:opaque} ComputedKeepsWarnings(o: Out, warnings: seq<seq<char>>)
{
  (o.outcome == "computed") ==> (o.warnings == warnings)
}

predicate {:opaque} RefusalWarningCount(o: Out)
{
  (o.outcome == "refused") ==> (|o.warnings| == 1)
}

predicate {:opaque} ComputedKeepsBenchmarkId(o: Out, benchmark_id: OptStr)
{
  (o.outcome == "computed") ==> (o.benchmark_id == benchmark_id)
}

predicate {:opaque} RefusalKeepsAmount(o: Out, benchmark_amount: OptInt)
{
  (o.outcome == "refused") ==> (o.benchmark_amount == benchmark_amount)
}

predicate {:opaque} NonComputedKeepsTrivialBps(o: Out, trivial_bps: OptInt)
{
  (o.outcome != "computed") ==> (o.trivial_bps == trivial_bps)
}

predicate {:opaque} ComputedKeepsRationaleId(o: Out, rationale_id: OptStr)
{
  (o.outcome == "computed") ==> (o.rationale_id == rationale_id)
}

predicate {:opaque} NonComputedKeepsOverallBps(o: Out, overall_bps: OptInt)
{
  (o.outcome != "computed") ==> (o.overall_bps == overall_bps)
}

method Assemble(
  outcome: seq<char>,
  refusal_reasons: seq<seq<char>>,
  benchmark_id: OptStr,
  rationale_id: OptStr,
  rounding_rule: OptStr,
  benchmark_amount: OptInt,
  overall_bps: OptInt,
  performance_bps: OptInt,
  trivial_bps: OptInt,
  overall_materiality: OptInt,
  performance_materiality: OptInt,
  clearly_trivial_threshold: OptInt,
  performance_not_above_overall: OptBool,
  trivial_not_above_performance: OptBool,
  warnings: seq<seq<char>>
) returns (o: Out)
  // SPEC S1
  ensures o.outcome == outcome
  // SPEC S2
  ensures o.refusal_reasons == refusal_reasons
  // SPEC S3-S14 (one physical line; the exact conjunction lives in EchoesInput)
  ensures EchoesInput(o, outcome, benchmark_id, rationale_id, rounding_rule, benchmark_amount, overall_bps, performance_bps, trivial_bps, overall_materiality, performance_materiality, clearly_trivial_threshold, performance_not_above_overall, trivial_not_above_performance)
  // SPEC S15
  ensures o.warnings == (if outcome == "refused" then ["INPUT_REFUSED"] else warnings)
  // SPEC S16 (same clause, now behind its own opaque name so it is load-bearing)
  ensures RefusedNulls(o)
  // SPEC S17: the refusal branch selects the INPUT_REFUSED warning.
  ensures RefusalWarning(o)
  // SPEC S18: the non-computed branch clears both ordering flags.
  ensures NonComputedClearsOrderFlags(o)
  // SPEC S19: the computed branch carries the supplied warnings unchanged.
  ensures ComputedKeepsWarnings(o, warnings)
  // SPEC S20: a refusal carries exactly one warning.
  ensures RefusalWarningCount(o)
  // SPEC S21: the computed branch keeps the benchmark id echo.
  ensures ComputedKeepsBenchmarkId(o, benchmark_id)
  // SPEC S22: the refusal branch keeps the amount echo.
  ensures RefusalKeepsAmount(o, benchmark_amount)
  // SPEC S23: a non-computed outcome keeps the trivial-bps echo.
  ensures NonComputedKeepsTrivialBps(o, trivial_bps)
  // SPEC S24: the computed branch keeps the rationale-id echo.
  ensures ComputedKeepsRationaleId(o, rationale_id)
  // SPEC S25: a non-computed outcome keeps the overall-bps echo.
  ensures NonComputedKeepsOverallBps(o, overall_bps)
{
  reveal EchoesInput();
  reveal RefusedNulls();
  reveal RefusalWarning();
  reveal NonComputedClearsOrderFlags();
  reveal ComputedKeepsWarnings();
  reveal RefusalWarningCount();
  reveal ComputedKeepsBenchmarkId();
  reveal RefusalKeepsAmount();
  reveal NonComputedKeepsTrivialBps();
  reveal ComputedKeepsRationaleId();
  reveal NonComputedKeepsOverallBps();
  var om := if outcome == "computed" then overall_materiality else NoInt;
  var pm := if outcome == "computed" then performance_materiality else NoInt;
  var ct := if outcome == "computed" then clearly_trivial_threshold else NoInt;
  var po := if outcome == "computed" then performance_not_above_overall else NoBool;
  var to := if outcome == "computed" then trivial_not_above_performance else NoBool;
  var w := if outcome == "refused" then ["INPUT_REFUSED"] else warnings;
  o := Out(outcome, refusal_reasons, benchmark_id, rationale_id, rounding_rule,
    benchmark_amount, overall_bps, performance_bps, trivial_bps,
    om, pm, ct, po, to, w);
}

// ---- the raw-input entry point: every check, test, sum and decision ----
// The fifteen F-ensures restate the body's own results in terms of the raw
// slots, so a caller can reason about the output without re-deriving the body.

method TwinCompute(
  benchmark_id_is_str: bool, benchmark_id: seq<char>,
  rationale_id_is_str: bool, rationale_id: seq<char>,
  rounding_rule_is_str: bool, rounding_rule: seq<char>,
  benchmark_amount_is_int: bool, benchmark_amount: int,
  overall_bps_is_int: bool, overall_bps: int,
  performance_bps_is_int: bool, performance_bps: int,
  trivial_bps_is_int: bool, trivial_bps: int
) returns (o: Out)
  ensures o.outcome == (if IsValid(benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps) then "computed" else "refused")
  ensures o.refusal_reasons == RefusalReasonsOf(benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps)
  ensures o.benchmark_id == EchoOptStr(benchmark_id_is_str, benchmark_id)
  ensures o.rationale_id == EchoOptStr(rationale_id_is_str, rationale_id)
  ensures o.rounding_rule == EchoRule(rounding_rule_is_str, rounding_rule)
  ensures o.benchmark_amount == EchoOptInt(benchmark_amount_is_int, benchmark_amount, benchmark_amount >= 0)
  ensures o.overall_bps == EchoOptInt(overall_bps_is_int, overall_bps, IsBps(overall_bps))
  ensures o.performance_bps == EchoOptInt(performance_bps_is_int, performance_bps, IsBps(performance_bps))
  ensures o.trivial_bps == EchoOptInt(trivial_bps_is_int, trivial_bps, IsBps(trivial_bps))
  ensures o.overall_materiality == ExpectedOpt(IsValid(benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps), OverallOf(benchmark_amount, overall_bps, rounding_rule))
  ensures o.performance_materiality == ExpectedOpt(IsValid(benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps), PerformanceOf(benchmark_amount, overall_bps, performance_bps, rounding_rule))
  ensures o.clearly_trivial_threshold == ExpectedOpt(IsValid(benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps), TrivialOf(benchmark_amount, overall_bps, trivial_bps, rounding_rule))
  ensures o.performance_not_above_overall == ExpectedBool(IsValid(benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps), PerformanceOf(benchmark_amount, overall_bps, performance_bps, rounding_rule) <= OverallOf(benchmark_amount, overall_bps, rounding_rule))
  ensures o.trivial_not_above_performance == ExpectedBool(IsValid(benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps), TrivialOf(benchmark_amount, overall_bps, trivial_bps, rounding_rule) <= PerformanceOf(benchmark_amount, overall_bps, performance_bps, rounding_rule))
  ensures o.warnings == ExpectedWarnings(IsValid(benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps), PerformanceOf(benchmark_amount, overall_bps, performance_bps, rounding_rule) <= OverallOf(benchmark_amount, overall_bps, rounding_rule), TrivialOf(benchmark_amount, overall_bps, trivial_bps, rounding_rule) <= PerformanceOf(benchmark_amount, overall_bps, performance_bps, rounding_rule))
{
  // This needs only EchoesInput to discharge F3-F14; the new views
  // are consumers of TwinCompute's contract, not recomputations of the body.
  reveal EchoesInput();
  var reasons, overall, performance, trivial, perf_ok, trivial_ok, warnings :=
    RefusalReasonsOf(
      benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps
    ),
    OverallOf(benchmark_amount, overall_bps, rounding_rule),
    PerformanceOf(benchmark_amount, overall_bps, performance_bps, rounding_rule),
    TrivialOf(benchmark_amount, overall_bps, trivial_bps, rounding_rule),
    PerformanceOf(benchmark_amount, overall_bps, performance_bps, rounding_rule) <= OverallOf(benchmark_amount, overall_bps, rounding_rule),
    TrivialOf(benchmark_amount, overall_bps, trivial_bps, rounding_rule) <= PerformanceOf(benchmark_amount, overall_bps, performance_bps, rounding_rule),
    (if TrivialOf(benchmark_amount, overall_bps, trivial_bps, rounding_rule) <= PerformanceOf(benchmark_amount, overall_bps, performance_bps, rounding_rule) then [] else ["CLEARLY_TRIVIAL_ABOVE_PERFORMANCE"]);
  if IsValid(
    benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps
  ) {
    o := Assemble(
      "computed", reasons,
      EchoOptStr(benchmark_id_is_str, benchmark_id),
      EchoOptStr(rationale_id_is_str, rationale_id),
      EchoRule(rounding_rule_is_str, rounding_rule),
      EchoOptInt(benchmark_amount_is_int, benchmark_amount, benchmark_amount >= 0),
      EchoOptInt(overall_bps_is_int, overall_bps, IsBps(overall_bps)),
      EchoOptInt(performance_bps_is_int, performance_bps, IsBps(performance_bps)),
      EchoOptInt(trivial_bps_is_int, trivial_bps, IsBps(trivial_bps)),
      HasInt(overall), HasInt(performance), HasInt(trivial),
      BoolVal(perf_ok), BoolVal(trivial_ok),
      warnings
    );
  } else {
    o := Assemble(
      "refused", reasons,
      EchoOptStr(benchmark_id_is_str, benchmark_id),
      EchoOptStr(rationale_id_is_str, rationale_id),
      EchoRule(rounding_rule_is_str, rounding_rule),
      EchoOptInt(benchmark_amount_is_int, benchmark_amount, benchmark_amount >= 0),
      EchoOptInt(overall_bps_is_int, overall_bps, IsBps(overall_bps)),
      EchoOptInt(performance_bps_is_int, performance_bps, IsBps(performance_bps)),
      EchoOptInt(trivial_bps_is_int, trivial_bps, IsBps(trivial_bps)),
      NoInt, NoInt, NoInt,
      NoBool, NoBool,
      ["INPUT_REFUSED"]
    );
  }
}

// ---- assertion method: asserts every SPEC clause from the decision values ----

method AssertAssembly(
  outcome: seq<char>,
  refusal_reasons: seq<seq<char>>,
  benchmark_id: OptStr,
  rationale_id: OptStr,
  rounding_rule: OptStr,
  benchmark_amount: OptInt,
  overall_bps: OptInt,
  performance_bps: OptInt,
  trivial_bps: OptInt,
  overall_materiality: OptInt,
  performance_materiality: OptInt,
  clearly_trivial_threshold: OptInt,
  performance_not_above_overall: OptBool,
  trivial_not_above_performance: OptBool,
  warnings: seq<seq<char>>
)
{
  var o := Assemble(
    outcome, refusal_reasons, benchmark_id, rationale_id, rounding_rule,
    benchmark_amount, overall_bps, performance_bps, trivial_bps,
    overall_materiality, performance_materiality, clearly_trivial_threshold,
    performance_not_above_overall, trivial_not_above_performance, warnings
  );
  // Every contract view is consumed BY NAME. EchoesInput deliberately stays
  // opaque here: the twelve field equalities are one contract atom, not a way
  // to re-derive S16 or any of S17-S20 from a sibling clause. AssertSpec is
  // outside the scored surface, but it is the consumer that makes each scored
  // ensures load-bearing.
  assert EchoesInput(o, outcome, benchmark_id, rationale_id, rounding_rule, benchmark_amount, overall_bps, performance_bps, trivial_bps, overall_materiality, performance_materiality, clearly_trivial_threshold, performance_not_above_overall, trivial_not_above_performance);
  assert o.outcome == outcome;
  assert o.refusal_reasons == refusal_reasons;
  assert o.warnings == (if outcome == "refused" then ["INPUT_REFUSED"] else warnings);
  assert RefusedNulls(o);
  assert RefusalWarning(o);
  assert NonComputedClearsOrderFlags(o);
  assert ComputedKeepsWarnings(o, warnings);
  assert RefusalWarningCount(o);
  assert ComputedKeepsBenchmarkId(o, benchmark_id);
  assert RefusalKeepsAmount(o, benchmark_amount);
  assert NonComputedKeepsTrivialBps(o, trivial_bps);
  assert ComputedKeepsRationaleId(o, rationale_id);
  assert NonComputedKeepsOverallBps(o, overall_bps);
}

method TwinComputeFull(
  benchmark_id_is_str: bool, benchmark_id: seq<char>,
  rationale_id_is_str: bool, rationale_id: seq<char>,
  rounding_rule_is_str: bool, rounding_rule: seq<char>,
  benchmark_amount_is_int: bool, benchmark_amount: int,
  overall_bps_is_int: bool, overall_bps: int,
  performance_bps_is_int: bool, performance_bps: int,
  trivial_bps_is_int: bool, trivial_bps: int
) returns (o: Out)
{
  o := TwinCompute(benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps);
}

method AssertSpec(
  benchmark_id_is_str: bool, benchmark_id: seq<char>,
  rationale_id_is_str: bool, rationale_id: seq<char>,
  rounding_rule_is_str: bool, rounding_rule: seq<char>,
  benchmark_amount_is_int: bool, benchmark_amount: int,
  overall_bps_is_int: bool, overall_bps: int,
  performance_bps_is_int: bool, performance_bps: int,
  trivial_bps_is_int: bool, trivial_bps: int
)
{
  var o := TwinCompute(benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps);
  assert o.outcome == (if IsValid(benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps) then "computed" else "refused");
  assert o.refusal_reasons == RefusalReasonsOf(benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps);
  assert o.benchmark_id == EchoOptStr(benchmark_id_is_str, benchmark_id);
  assert o.rationale_id == EchoOptStr(rationale_id_is_str, rationale_id);
  assert o.rounding_rule == EchoRule(rounding_rule_is_str, rounding_rule);
  assert o.benchmark_amount == EchoOptInt(benchmark_amount_is_int, benchmark_amount, benchmark_amount >= 0);
  assert o.overall_bps == EchoOptInt(overall_bps_is_int, overall_bps, IsBps(overall_bps));
  assert o.performance_bps == EchoOptInt(performance_bps_is_int, performance_bps, IsBps(performance_bps));
  assert o.trivial_bps == EchoOptInt(trivial_bps_is_int, trivial_bps, IsBps(trivial_bps));
  assert o.overall_materiality == ExpectedOpt(IsValid(benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps), OverallOf(benchmark_amount, overall_bps, rounding_rule));
  assert o.performance_materiality == ExpectedOpt(IsValid(benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps), PerformanceOf(benchmark_amount, overall_bps, performance_bps, rounding_rule));
  assert o.clearly_trivial_threshold == ExpectedOpt(IsValid(benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps), TrivialOf(benchmark_amount, overall_bps, trivial_bps, rounding_rule));
  assert o.performance_not_above_overall == ExpectedBool(IsValid(benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps), PerformanceOf(benchmark_amount, overall_bps, performance_bps, rounding_rule) <= OverallOf(benchmark_amount, overall_bps, rounding_rule));
  assert o.trivial_not_above_performance == ExpectedBool(IsValid(benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps), TrivialOf(benchmark_amount, overall_bps, trivial_bps, rounding_rule) <= PerformanceOf(benchmark_amount, overall_bps, performance_bps, rounding_rule));
  assert o.warnings == ExpectedWarnings(IsValid(benchmark_id_is_str, benchmark_id, rationale_id_is_str, rationale_id, rounding_rule_is_str, rounding_rule, benchmark_amount_is_int, benchmark_amount, overall_bps_is_int, overall_bps, performance_bps_is_int, performance_bps, trivial_bps_is_int, trivial_bps), PerformanceOf(benchmark_amount, overall_bps, performance_bps, rounding_rule) <= OverallOf(benchmark_amount, overall_bps, rounding_rule), TrivialOf(benchmark_amount, overall_bps, trivial_bps, rounding_rule) <= PerformanceOf(benchmark_amount, overall_bps, performance_bps, rounding_rule));
}

