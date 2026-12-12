// Target: art-549-g20-corridor-cost-gap
// Dafny model. Model of compute(pp)'s target-arithmetic layer over
// exact ints. The driver resolves regex validation and fixed-point display
// strings; Dafny decides the hardcoded G20/FSB targets, the gap, the
// meets-target flag and null propagation. NO float types anywhere.

datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptInt = NoInt | Int(i: int)
datatype OptBool = NoBool | Bool(b: bool)

const RPW_NAME: seq<char> := "World Bank Remittance Prices Worldwide (RPW)"
const RPW_VERSION: seq<char> := "Q325"
const RPW_URL: seq<char> := "https://remittanceprices.worldbank.org/methodology"
const NOTE: seq<char> := "Deterministic recompute of a caller-declared corridor's cost gap against the hardcoded G20/FSB roadmap target for the declared year. Zero live FX/rate calls; the caller supplies the observed cost, sourced from World Bank RPW or elsewhere, and this kernel never embeds or vendors RPW's own corridor cost table. Targets are transparency/benchmarking figures, not an enforceable deadline against any single firm."

function yearValid(y: int): bool
{
  y == 2027 || y == 2030
}

function yearFrom(y: int): OptInt
{
  if yearValid(y) then Int(y) else NoInt
}

function anyVal(y: int): int
{
  if y == 2027 then 300 else if y == 2030 then 500 else 0
}

function globalVal(y: int): int
{
  if y == 2027 then 100 else if y == 2030 then 300 else 0
}

function targetAny(y: int): OptInt
{
  if yearValid(y) then Int(anyVal(y)) else NoInt
}

function targetGlobal(y: int): OptInt
{
  if yearValid(y) then Int(globalVal(y)) else NoInt
}

function targetScope(y: int): OptStr
{
  if y == 2027 then Str("retail cross-border payments")
  else if y == 2030 then Str("remittances")
  else NoStr
}

function targetBasis(y: int): OptStr
{
  if y == 2027 then Str("G20/FSB 2027 retail target: ≤1% global avg / ≤3% any corridor")
  else if y == 2030 then Str("G20/FSB 2030 remittance target: ≤3% global avg / ≤5% any corridor")
  else NoStr
}

function gapOf(observed: int, y: int): OptInt
{
  if yearValid(y) then Int(observed - anyVal(y)) else NoInt
}

function meetsOf(g: OptInt): OptBool
{
  if g.NoInt? then NoBool else Bool(g.i <= 0)
}

function optFrom(present: bool, s: seq<char>): OptStr
{
  if present then Str(s) else NoStr
}

function inputsOk(sp: bool, rp: bool, bp: bool, y: int): bool
{
  sp && rp && bp && yearValid(y)
}

datatype Out = Out(
  as_of: OptStr,
  send: OptStr,
  recv: OptStr,
  observed: int,
  observed_display: seq<char>,
  basis: OptStr,
  year: OptInt,
  target_scope: OptStr,
  target_any: OptInt,
  any_display: OptStr,
  target_global: OptInt,
  global_display: OptStr,
  target_basis: OptStr,
  gap: OptInt,
  gap_display: OptStr,
  meets: OptBool,
  insufficient: bool,
  rejected: seq<seq<char>>,
  rationale: seq<seq<char>>,
  note: seq<char>
)

lemma TargetExamples()
  ensures yearValid(2027) && yearValid(2030) && !yearValid(2026)
  ensures anyVal(2027) == 300 && anyVal(2030) == 500
  ensures globalVal(2027) == 100 && globalVal(2030) == 300
  ensures gapOf(250, 2027) == Int(-50)
  ensures gapOf(675, 2030) == Int(175)
  ensures meetsOf(gapOf(250, 2027)) == Bool(true)
  ensures meetsOf(gapOf(675, 2030)) == Bool(false)
  ensures !inputsOk(true, true, true, 0)
{
}

method TwinCompute(
  as_of_present: bool, as_of_in: seq<char>,
  send_present: bool, send_in: seq<char>,
  recv_present: bool, recv_in: seq<char>,
  observed_bps: int, observed_display_in: seq<char>,
  basis_present: bool, basis_in: seq<char>,
  year_in: int,
  any_display_in: seq<char>, global_display_in: seq<char>, gap_display_in: seq<char>,
  rejected_in: seq<seq<char>>, rationale_in: seq<seq<char>>
) returns (o: Out)
  // SPEC S1
  ensures o.year == yearFrom(year_in)
  // SPEC S2
  ensures o.target_any == targetAny(year_in) && o.target_global == targetGlobal(year_in)
  // SPEC S3
  ensures o.target_scope == targetScope(year_in) && o.target_basis == targetBasis(year_in)
  // SPEC S4
  ensures o.gap == gapOf(observed_bps, year_in)
  // SPEC S5
  ensures o.meets == meetsOf(o.gap)
  // SPEC S6
  ensures o.any_display == optFrom(yearValid(year_in), any_display_in)
  ensures o.global_display == optFrom(yearValid(year_in), global_display_in)
  ensures o.gap_display == optFrom(yearValid(year_in), gap_display_in)
  // SPEC S7
  ensures o.insufficient == !inputsOk(send_present, recv_present, basis_present, year_in)
  // SPEC S8
  ensures o.as_of == optFrom(as_of_present, as_of_in) && o.send == optFrom(send_present, send_in)
  ensures o.recv == optFrom(recv_present, recv_in) && o.basis == optFrom(basis_present, basis_in)
  // SPEC S9
  ensures o.observed == observed_bps && o.observed_display == observed_display_in
  // CANDIDATE S10
  ensures yearValid(year_in) ==> o.target_any != NoInt
{
  var g := gapOf(observed_bps, year_in);
  o := Out(optFrom(as_of_present, as_of_in), optFrom(send_present, send_in),
           optFrom(recv_present, recv_in), observed_bps, observed_display_in,
           optFrom(basis_present, basis_in), yearFrom(year_in), targetScope(year_in),
           targetAny(year_in), optFrom(yearValid(year_in), any_display_in),
           targetGlobal(year_in), optFrom(yearValid(year_in), global_display_in),
           targetBasis(year_in), g, optFrom(yearValid(year_in), gap_display_in),
           meetsOf(g), !inputsOk(send_present, recv_present, basis_present, year_in), rejected_in, rationale_in, NOTE);
}

method AssertSpec()
{
  var rejected: seq<seq<char>> := [];
  var rationale: seq<seq<char>> := [];
  var o := TwinCompute(true, "2026-08-01", true, "US", true, "MX", 250, "2.50%",
                       true, "USD_200", 2027, "3.00%", "1.00%", "-0.50%",
                       rejected, rationale);
  assert o.observed == 250;
  assert o.year == Int(2027);
  assert o.gap == Int(-50);
  assert o.meets == Bool(true);
  assert o.target_any == Int(300);
  assert o.target_global == Int(100);
  assert o.as_of == Str("2026-08-01");
  TargetExamples();
}

// Contract consumer: each postcondition joins a target fact with a second
// callee fact, so dropping any of the six lines leaves the consumer unable
// to prove its own postcondition and the mutant is killed.
method TwinComputeContract549(
  as_of_present: bool, as_of_in: seq<char>,
  send_present: bool, send_in: seq<char>,
  recv_present: bool, recv_in: seq<char>,
  observed_bps: int, observed_display_in: seq<char>,
  basis_present: bool, basis_in: seq<char>,
  year_in: int,
  any_display_in: seq<char>, global_display_in: seq<char>, gap_display_in: seq<char>,
  rejected_in: seq<seq<char>>, rationale_in: seq<seq<char>>
) returns (o: Out)
  // SPEC S11
  ensures o.target_scope == targetScope(year_in) && o.target_basis == targetBasis(year_in) &&
          o.year == yearFrom(year_in)
  // SPEC S12
  ensures o.any_display == optFrom(yearValid(year_in), any_display_in) &&
          o.global_display == optFrom(yearValid(year_in), global_display_in) &&
          o.gap_display == optFrom(yearValid(year_in), gap_display_in)
  // SPEC S13
  ensures o.insufficient == !inputsOk(send_present, recv_present, basis_present, year_in) &&
          o.target_any == targetAny(year_in)
  // SPEC S14
  ensures o.recv == optFrom(recv_present, recv_in) && o.basis == optFrom(basis_present, basis_in) &&
          o.as_of == optFrom(as_of_present, as_of_in)
{
  o := TwinCompute(as_of_present, as_of_in, send_present, send_in,
                   recv_present, recv_in, observed_bps, observed_display_in,
                   basis_present, basis_in, year_in, any_display_in,
                   global_display_in, gap_display_in, rejected_in, rationale_in);
}
