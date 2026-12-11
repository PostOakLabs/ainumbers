// Target: art-370-supervisory-scenario-replay
// Mechanical proof model; no human wrote the spec.
// The driver resolves the published scenario table and user coefficient
// functions into per-quarter loss and PPNR cents. Dafny decides tax, capital,
// trough position and four-decimal capital ratios.

const QUARTER_COUNT: int := 13

datatype Out = Out(
  scenario: seq<char>,
  starting_capital_cents: int,
  ending_capital_cents: int,
  trough_capital_cents: int,
  trough_index: int,
  capitals: seq<int>,
  nets: seq<int>,
  ratios_scaled: seq<int>,
  trough_ratio_scaled: int
)

function max0(x: int): int
{
  if x > 0 then x else 0
}

function taxOf(pretax_cents: int, tax_bp: int): int
{
  if pretax_cents > 0 then (pretax_cents * tax_bp + 5000) / 10000 else 0
}

function netOf(ppnr_cents: int, loss_cents: int, tax_bp: int): int
{
  var pretax := ppnr_cents - max0(loss_cents);
  pretax - taxOf(pretax, tax_bp)
}

function netsFrom(losses: seq<int>, ppnrs: seq<int>, tax_bp: int): seq<int>
  requires |losses| == |ppnrs|
  decreases |losses|
{
  if |losses| == 0 then []
  else [netOf(ppnrs[0], losses[0], tax_bp)] + netsFrom(losses[1..], ppnrs[1..], tax_bp)
}

function capitalsFrom(
  capital: int, losses: seq<int>, ppnrs: seq<int>, tax_bp: int, distribution: int
): seq<int>
  requires |losses| == |ppnrs|
  decreases |losses|
{
  if |losses| == 0 then []
  else
    var next := capital + netOf(ppnrs[0], losses[0], tax_bp) - distribution;
    [next] + capitalsFrom(next, losses[1..], ppnrs[1..], tax_bp, distribution)
}

function lastOr(s: seq<int>, fallback: int): int
  decreases |s|
{
  if |s| == 0 then fallback else lastOr(s[1..], s[0])
}

function minOr(s: seq<int>, fallback: int): int
  decreases |s|
{
  if |s| == 0 then fallback
  else
    var m := minOr(s[1..], fallback);
    if s[0] < m then s[0] else m
}

function troughIndex(s: seq<int>, current_min: int): int
  decreases |s|
{
  if |s| == 0 then -1
  else
    var next_min := if s[0] < current_min then s[0] else current_min;
    var rest := troughIndex(s[1..], next_min);
    if s[0] < current_min then 0 else if rest < 0 then -1 else rest + 1
}

function ratioScaled(capital_cents: int, rwa_mn: int): int
{
  if rwa_mn <= 0 then 0 else (2 * capital_cents * 10000 + rwa_mn) / (2 * rwa_mn)
}

function mapRatios(capitals: seq<int>, rwa_mn: int): seq<int>
  decreases |capitals|
{
  if |capitals| == 0 then [] else [ratioScaled(capitals[0], rwa_mn)] + mapRatios(capitals[1..], rwa_mn)
}

lemma BasisHelpers()
  ensures max0(-1) == 0
  ensures taxOf(28780, 2100) == 6044
  ensures netOf(28780, 0, 2100) == 22736
  ensures ratioScaled(522736, 40000) == 130684
  ensures lastOr([522736, 542786], 500000) == 542786
  ensures minOr([522736, 542786], 500000) == 500000
  ensures troughIndex([522736, 542786], 500000) == -1
{
}

method TwinCompute(
  scenario_name: seq<char>, starting_capital_cents: int, rwa_mn: int,
  tax_bp: int, distribution_cents: int, losses: seq<int>, ppnrs: seq<int>
) returns (o: Out)
  requires rwa_mn > 0
  requires tax_bp >= 0 && tax_bp <= 5000
  requires distribution_cents >= 0
  requires |losses| == QUARTER_COUNT && |ppnrs| == QUARTER_COUNT
  // SPEC S1
  ensures o.scenario == scenario_name
  // SPEC S2
  ensures o.capitals == capitalsFrom(starting_capital_cents, losses, ppnrs, tax_bp, distribution_cents)
  // SPEC S3
  ensures o.nets == netsFrom(losses, ppnrs, tax_bp)
  // SPEC S4
  ensures o.ending_capital_cents == lastOr(o.capitals, starting_capital_cents)
  // SPEC S5
  ensures o.trough_capital_cents == minOr(o.capitals, starting_capital_cents)
  // SPEC S6
  ensures o.trough_index == troughIndex(o.capitals, starting_capital_cents)
  // SPEC S7
  ensures o.ratios_scaled == mapRatios(o.capitals, rwa_mn) && o.trough_ratio_scaled == ratioScaled(o.trough_capital_cents, rwa_mn)
{
  var caps := capitalsFrom(starting_capital_cents, losses, ppnrs, tax_bp, distribution_cents);
  var ns := netsFrom(losses, ppnrs, tax_bp);
  var tr := minOr(caps, starting_capital_cents);
  o := Out(scenario_name, starting_capital_cents, lastOr(caps, starting_capital_cents),
    tr, troughIndex(caps, starting_capital_cents), caps, ns,
    mapRatios(caps, rwa_mn), ratioScaled(tr, rwa_mn));
}

method AssertSpec(
  scenario_name: seq<char>, starting_capital_cents: int, rwa_mn: int,
  tax_bp: int, distribution_cents: int, losses: seq<int>, ppnrs: seq<int>
)
  requires rwa_mn > 0
  requires tax_bp >= 0 && tax_bp <= 5000
  requires distribution_cents >= 0
  requires |losses| == QUARTER_COUNT && |ppnrs| == QUARTER_COUNT
{
  var o := TwinCompute(scenario_name, starting_capital_cents, rwa_mn, tax_bp,
    distribution_cents, losses, ppnrs);
  assert o.scenario == scenario_name;
  assert o.capitals == capitalsFrom(starting_capital_cents, losses, ppnrs, tax_bp, distribution_cents);
  assert o.nets == netsFrom(losses, ppnrs, tax_bp);
  assert o.ending_capital_cents == lastOr(o.capitals, starting_capital_cents);
  assert o.trough_capital_cents == minOr(o.capitals, starting_capital_cents);
  assert o.trough_index == troughIndex(o.capitals, starting_capital_cents);
  assert o.ratios_scaled == mapRatios(o.capitals, rwa_mn) && o.trough_ratio_scaled == ratioScaled(o.trough_capital_cents, rwa_mn);
  BasisHelpers();
}
