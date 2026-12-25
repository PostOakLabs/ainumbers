// Model of the parallel rate-shock ladder: the change in economic value and in twelve-month
// net interest income for eight parallel shocks, any caller-declared short and long presets,
// and the worst scenario. Numbers are exact rationals. Text, list or object values in numeric
// fields, and truthy preset names that are numbers, lists or objects, are outside the modelled domain.

datatype J = JU | JN | JB(b: bool) | JNum(x: real) | JNaN | JInf(neg: bool) | JS(s: seq<char>) | JA | JO

datatype Gaps = Gaps(g0: J, g1: J, g2: J, g3: J, g4: J, g5: J)
datatype Preset = Preset(name: J, shortBps: J, longBps: J)
datatype Step = Step(key: seq<char>, shock_bps: real, delta_eve: real, delta_nii: real)
datatype Shock = Shock(name: seq<char>, short_bps: real, long_bps: real, delta_eve: real)
datatype Scen = Scen(name: seq<char>, eve: real)
datatype Out = Out(ladder: seq<Step>, preset_shocks: seq<Shock>, worst_scenario: seq<char>, worst_delta_eve: real,
  total_net_gap: real, nii_12m_gap: real, buckets_used: seq<seq<char>>, magnitudes_bps: seq<int>, convention: seq<char>)

const LadderKeys: seq<seq<char>> := ["parallel_up_100bp", "parallel_down_100bp", "parallel_up_200bp", "parallel_down_200bp",
  "parallel_up_300bp", "parallel_down_300bp", "parallel_up_400bp", "parallel_down_400bp"]
const BucketKeys: seq<seq<char>> := ["on_1m", "m1_y1", "y1_y3", "y3_y5", "y5_y10", "y10_plus"]
const Magnitudes: seq<int> := [100, 200, 300, 400]
const Convention: seq<char> := "US OCC/FDIC parallel rate-shock ladder"

function Coerced(v: J): bool { v.JS? || v.JA? || v.JO? }

// Number(v), zero when the result is not finite.
function {:opaque} Num(v: J): real
{
  match v
  case JB(b) => if b then 1.0 else 0.0
  case JNum(x) => x
  case _ => 0.0
}

function Truthy(v: J): bool
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(x) => x != 0.0
  case JNaN => false
  case JInf(_) => true
  case JS(s) => s != []
  case JA => true
  case JO => true
}

function IsSpace(c: char): bool
{
  c == '\t' || c == '\n' || c as int == 11 || c as int == 12 || c == '\r' || c == ' ' || c as int == 0xA0 ||
  c as int == 0x1680 || 0x2000 <= c as int <= 0x200A || c as int == 0x2028 || c as int == 0x2029 ||
  c as int == 0x202F || c as int == 0x205F || c as int == 0x3000 || c as int == 0xFEFF
}

function TrimStart(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[0]) then TrimStart(s[1..]) else s
}

function TrimEnd(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
}

// String(preset && preset.name || '').trim()
function NameOf(v: J): seq<char>
{
  if !Truthy(v) then ""
  else match v
    case JS(s) => TrimEnd(TrimStart(s))
    case JB(_) => "true"
    case JInf(neg) => if neg then "-Infinity" else "Infinity"
    case _ => ""
}

predicate InDomain(g: Gaps, nii: J, ps: seq<Preset>)
{
  !Coerced(g.g0) && !Coerced(g.g1) && !Coerced(g.g2) && !Coerced(g.g3) && !Coerced(g.g4) && !Coerced(g.g5) && !Coerced(nii) &&
  forall i :: 0 <= i < |ps| ==> !(Truthy(ps[i].name) && (ps[i].name.JNum? || ps[i].name.JA? || ps[i].name.JO?)) && !Coerced(ps[i].shortBps) && !Coerced(ps[i].longBps)
}

function Listed(n: seq<char>): bool { n != "" && n != "__proto__" }

function {:opaque} Round2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }

// Duration-weighted change in economic value for a short shock and a long shock.
function Eve(g: Gaps, s: real, l: real): real
{
  0.0 - (Num(g.g0) * 0.04 * s / 10000.0 + Num(g.g1) * 0.5 * s / 10000.0 + Num(g.g2) * 2.0 * s / 10000.0 +
         Num(g.g3) * 4.0 * l / 10000.0 + Num(g.g4) * 7.5 * l / 10000.0 + Num(g.g5) * 15.0 * l / 10000.0)
}

function IsDigit(c: char): bool { '0' <= c <= '9' }

function {:fuel 12} NatValAux(acc: int, s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then acc else NatValAux(acc * 10 + (s[0] as int - '0' as int), s[1..])
}

function NatVal(s: seq<char>): int
{
  NatValAux(0, s)
}

// Keys that an object lists first, in numeric order.
function {:fuel 12} AllDigits(s: seq<char>): bool
  decreases |s|
{
  |s| == 0 || (IsDigit(s[0]) && AllDigits(s[1..]))
}

function IsIndex(s: seq<char>): bool
{
  |s| > 0 && AllDigits(s) && (|s| == 1 || s[0] != '0') && NatVal(s) < 4294967295
}

function {:fuel 12} Insert(x: Scen, xs: seq<Scen>): seq<Scen>
  decreases |xs|
{
  if |xs| == 0 || NatVal(x.name) < NatVal(xs[0].name) then [x] + xs else [xs[0]] + Insert(x, xs[1..])
}

function {:fuel 12} IndexPart(ps: seq<Shock>): seq<Scen>
  decreases |ps|
{
  if |ps| == 0 then [] else
    var rest := IndexPart(ps[1..]);
    var p := ps[0];
    if IsIndex(p.name) then Insert(Scen(p.name, p.delta_eve), rest) else rest
}

function {:fuel 12} EveFor(key: seq<char>, ps: seq<Shock>, d: real): real
  decreases |ps|
{
  if |ps| == 0 then d else if ps[0].name == key then ps[0].delta_eve else EveFor(key, ps[1..], d)
}

function {:fuel 12} LadderPart(ladder: seq<Step>, ps: seq<Shock>): seq<Scen>
  decreases |ladder|
{
  if |ladder| == 0 then [] else [Scen(ladder[0].key, EveFor(ladder[0].key, ps, ladder[0].delta_eve))] + LadderPart(ladder[1..], ps)
}

function {:fuel 12} NamedPart(ps: seq<Shock>): seq<Scen>
  decreases |ps|
{
  if |ps| == 0 then [] else
    var p := ps[0];
    (if !IsIndex(p.name) && !HasName(LadderKeys, p.name) then [Scen(p.name, p.delta_eve)] else []) + NamedPart(ps[1..])
}

// The scenarios in the order the tool walks them.
function Walk(ladder: seq<Step>, ps: seq<Shock>): seq<Scen>
{
  IndexPart(ps) + LadderPart(ladder, ps) + NamedPart(ps)
}

// Eight parallel ladder rows in the fixed shock order.
function {:opaque} LadderSteps(g: Gaps, nii: J): seq<Step>
{
  [ Step("parallel_up_100bp", 100.0, Round2(Eve(g, 100.0, 100.0)), Round2(Num(nii) * 100.0 / 10000.0)),
    Step("parallel_down_100bp", -100.0, Round2(Eve(g, -100.0, -100.0)), Round2(Num(nii) * -100.0 / 10000.0)),
    Step("parallel_up_200bp", 200.0, Round2(Eve(g, 200.0, 200.0)), Round2(Num(nii) * 200.0 / 10000.0)),
    Step("parallel_down_200bp", -200.0, Round2(Eve(g, -200.0, -200.0)), Round2(Num(nii) * -200.0 / 10000.0)),
    Step("parallel_up_300bp", 300.0, Round2(Eve(g, 300.0, 300.0)), Round2(Num(nii) * 300.0 / 10000.0)),
    Step("parallel_down_300bp", -300.0, Round2(Eve(g, -300.0, -300.0)), Round2(Num(nii) * -300.0 / 10000.0)),
    Step("parallel_up_400bp", 400.0, Round2(Eve(g, 400.0, 400.0)), Round2(Num(nii) * 400.0 / 10000.0)),
    Step("parallel_down_400bp", -400.0, Round2(Eve(g, -400.0, -400.0)), Round2(Num(nii) * -400.0 / 10000.0)) ]
}

function {:fuel 12} AllListedNames(ps: seq<Preset>): seq<seq<char>>
  decreases |ps|
{
  if |ps| == 0 then [] else (if Listed(NameOf(ps[0].name)) then [NameOf(ps[0].name)] else []) + AllListedNames(ps[1..])
}

function {:fuel 12} HasName(names: seq<seq<char>>, n: seq<char>): bool
  decreases |names|
{
  if |names| == 0 then false else names[0] == n || HasName(names[1..], n)
}

function {:fuel 12} FirstSeenAux(acc: seq<seq<char>>, rest: seq<seq<char>>): seq<seq<char>>
  decreases |rest|
{
  if |rest| == 0 then acc else if HasName(acc, rest[0]) then FirstSeenAux(acc, rest[1..]) else FirstSeenAux(acc + [rest[0]], rest[1..])
}

// Distinct names in the order they first appear.
function FirstSeen(names: seq<seq<char>>): seq<seq<char>>
{
  FirstSeenAux([], names)
}

function PresetNames(ps: seq<Preset>): seq<seq<char>>
{
  FirstSeen(AllListedNames(ps))
}

function {:fuel 12} LastPresetOr(ps: seq<Preset>, n: seq<char>, dflt: Preset): Preset
  decreases |ps|
{
  if |ps| == 0 then dflt else LastPresetOr(ps[1..], n, if NameOf(ps[0].name) == n then ps[0] else dflt)
}

// Last declared preset entry carrying a given name.
function LastPreset(ps: seq<Preset>, n: seq<char>): Preset
{
  LastPresetOr(ps, n, Preset(JU, JN, JN))
}

function {:fuel 12} ShockRows(names: seq<seq<char>>, ps: seq<Preset>, g: Gaps): seq<Shock>
  decreases |names|
{
  if |names| == 0 then []
  else
    var p := LastPreset(ps, names[0]);
    [Shock(names[0], Num(p.shortBps), Num(p.longBps), Round2(Eve(g, Num(p.shortBps), Num(p.longBps))))] + ShockRows(names[1..], ps, g)
}

function {:opaque} PresetRows(g: Gaps, ps: seq<Preset>): seq<Shock>
{
  ShockRows(PresetNames(ps), ps, g)
}

// First scenario attaining the smallest delta_eve.
function {:fuel 12} WorstTail(w: seq<Scen>, best: Scen): Scen
  decreases |w|
{
  if |w| == 0 then best else WorstTail(w[1..], if w[0].eve < best.eve then Scen(w[0].name, w[0].eve) else best)
}

function WorstOf(w: seq<Scen>): Scen
{
  if |w| == 0 then Scen("", 0.0) else WorstTail(w[1..], Scen(w[0].name, w[0].eve))
}

function {:opaque} WorstScenarioOf(g: Gaps, nii: J, ps: seq<Preset>): Scen
{
  WorstOf(Walk(LadderSteps(g, nii), PresetRows(g, ps)))
}

function Model(gaps: Gaps, nii: J, presets: seq<Preset>): Out
{
  Out(LadderSteps(gaps, nii), PresetRows(gaps, presets), WorstScenarioOf(gaps, nii, presets).name,
    WorstScenarioOf(gaps, nii, presets).eve,
    Num(gaps.g0) + Num(gaps.g1) + Num(gaps.g2) + Num(gaps.g3) + Num(gaps.g4) + Num(gaps.g5),
    Round2(Num(nii)), BucketKeys, Magnitudes, Convention)
}


method TwinCompute(gaps: Gaps, nii: J, presets: seq<Preset>) returns (o: Out)
  ensures o.ladder == LadderSteps(gaps, nii)
  ensures o.preset_shocks == PresetRows(gaps, presets)
  ensures o.worst_scenario == WorstScenarioOf(gaps, nii, presets).name
  ensures o.worst_delta_eve == WorstScenarioOf(gaps, nii, presets).eve
  ensures o.total_net_gap == Num(gaps.g0) + Num(gaps.g1) + Num(gaps.g2) + Num(gaps.g3) + Num(gaps.g4) + Num(gaps.g5)
  ensures o.nii_12m_gap == Round2(Num(nii))
  ensures o.buckets_used == ["on_1m", "m1_y1", "y1_y3", "y3_y5", "y5_y10", "y10_plus"]
  ensures o.magnitudes_bps == [100, 200, 300, 400]
  ensures o.convention == "US OCC/FDIC parallel rate-shock ladder"
{
  o := Model(gaps, nii, presets);
}

method TwinComputeFull(gaps: Gaps, nii: J, presets: seq<Preset>) returns (o: Out)
{
  o := TwinCompute(gaps, nii, presets);
}

method AssertSpec(gaps: Gaps, nii: J, presets: seq<Preset>)
{
  var o := TwinCompute(gaps, nii, presets);
  assert o.ladder == LadderSteps(gaps, nii);
  assert o.preset_shocks == PresetRows(gaps, presets);
  assert o.worst_scenario == WorstScenarioOf(gaps, nii, presets).name;
  assert o.worst_delta_eve == WorstScenarioOf(gaps, nii, presets).eve;
  assert o.total_net_gap == Num(gaps.g0) + Num(gaps.g1) + Num(gaps.g2) + Num(gaps.g3) + Num(gaps.g4) + Num(gaps.g5);
  assert o.nii_12m_gap == Round2(Num(nii));
  assert o.buckets_used == ["on_1m", "m1_y1", "y1_y3", "y3_y5", "y5_y10", "y10_plus"];
  assert o.magnitudes_bps == [100, 200, 300, 400];
  assert o.convention == "US OCC/FDIC parallel rate-shock ladder";
}

// Concrete example inputs of the tool proved against exact expected outputs.
function G1(): Gaps { Gaps(JNum(1000.0), JNum(-2000.0), JNum(500.0), JNum(-400.0), JNum(800.0), JNum(-300.0)) }
function LS1(): seq<Step> {
  [ Step("parallel_up_100bp", 100.0, 0.6, 1200.0), Step("parallel_down_100bp", -100.0, -0.6, -1200.0),
    Step("parallel_up_200bp", 200.0, 1.2, 2400.0), Step("parallel_down_200bp", -200.0, -1.2, -2400.0),
    Step("parallel_up_300bp", 300.0, 1.8, 3600.0), Step("parallel_down_300bp", -300.0, -1.8, -3600.0),
    Step("parallel_up_400bp", 400.0, 2.4, 4800.0), Step("parallel_down_400bp", -400.0, -2.4, -4800.0) ]
}
function W1L(): seq<Scen> {
  [ Scen("parallel_up_100bp", 0.6), Scen("parallel_down_100bp", -0.6), Scen("parallel_up_200bp", 1.2), Scen("parallel_down_200bp", -1.2),
    Scen("parallel_up_300bp", 1.8), Scen("parallel_down_300bp", -1.8), Scen("parallel_up_400bp", 2.4), Scen("parallel_down_400bp", -2.4) ]
}
lemma L1Steps() ensures LadderSteps(G1(), JNum(120000.0)) == LS1() { reveal LadderSteps(); reveal Num(); reveal Round2(); }
lemma L1Pr() ensures PresetRows(G1(), []) == [] { reveal PresetRows(); }
lemma L1Walk() ensures Walk(LS1(), []) == W1L() {}
lemma L1Worst() ensures WorstOf(W1L()) == Scen("parallel_down_400bp", -2.4) {}
lemma L1Best() ensures WorstScenarioOf(G1(), JNum(120000.0), []) == Scen("parallel_down_400bp", -2.4)
{
  reveal WorstScenarioOf();
  L1Steps(); L1Pr(); L1Walk(); L1Worst();
  assert Walk(LadderSteps(G1(), JNum(120000.0)), PresetRows(G1(), [])) == W1L();
}
lemma L1Model() ensures Model(G1(), JNum(120000.0), []) == Out(LS1(), [], "parallel_down_400bp", -2.4, -400.0, 120000.0, BucketKeys, Magnitudes, Convention)
{
  reveal Model(); reveal Num(); reveal Round2();
  L1Steps(); L1Pr(); L1Best();
}
lemma WitnessParallelLadder() returns (o: Out)
  ensures o.total_net_gap == -400.0 && o.nii_12m_gap == 120000.0
  ensures |o.ladder| == 8 && o.ladder[0] == Step("parallel_up_100bp", 100.0, 0.6, 1200.0) && o.ladder[7] == Step("parallel_down_400bp", -400.0, -2.4, -4800.0)
  ensures o.preset_shocks == [] && o.worst_scenario == "parallel_down_400bp" && o.worst_delta_eve == -2.4
{
  L1Model();
  o := Model(G1(), JNum(120000.0), []);
}

function G2(): Gaps { Gaps(JNum(100.0), JNum(200.0), JNum(-50.0), JNum(300.0), JU, JU) }
function PS2(): seq<Preset> {
  [Preset(JS(" a "), JNum(10.0), JNum(20.0)), Preset(JS("  "), JNum(999.0), JNum(999.0)),
   Preset(JS("st"), JNum(50.0), JNum(-50.0)), Preset(JS("st"), JNum(75.0), JNum(25.0))]
}
function PR2(): seq<Shock> { [Shock("a", 10.0, 20.0, -2.4), Shock("st", 75.0, 25.0, -3.03)] }
lemma L2Names() ensures PresetNames(PS2()) == ["a", "st"]
{
  assert NameOf(PS2()[0].name) == "a";
  assert NameOf(PS2()[1].name) == "";
  assert NameOf(PS2()[2].name) == "st";
  assert NameOf(PS2()[3].name) == "st";
  assert AllListedNames(PS2()) == ["a", "st", "st"];
}
lemma L2Shocks() ensures PresetRows(G2(), PS2()) == PR2() { reveal PresetRows(); reveal Num(); reveal Round2(); L2Names(); }
lemma L2Sum() ensures Num(JNum(100.0)) + Num(JNum(200.0)) + Num(JNum(-50.0)) + Num(JNum(300.0)) + Num(JU) + Num(JU) == 550.0 && Round2(Num(JNum(-5000.0))) == -5000.0 { reveal Num(); reveal Round2(); }
lemma L2Model() ensures Model(G2(), JNum(-5000.0), PS2()) == Out(LadderSteps(G2(), JNum(-5000.0)), PR2(), WorstScenarioOf(G2(), JNum(-5000.0), PS2()).name, WorstScenarioOf(G2(), JNum(-5000.0), PS2()).eve, 550.0, -5000.0, BucketKeys, Magnitudes, Convention)
{
  reveal Model();
  L2Shocks(); L2Sum();
}
lemma WitnessPresetTrimSkipAndOverwrite() returns (o: Out)
  ensures o.preset_shocks == PR2()
  ensures o.total_net_gap == 550.0 && o.nii_12m_gap == -5000.0
{
  L2Model();
  o := Model(G2(), JNum(-5000.0), PS2());
}

function G3(): Gaps { Gaps(JNum(10.0), JNum(10.0), JNum(10.0), JNum(10.0), JNum(10.0), JNum(10.0)) }
function P3(): seq<Preset> { [Preset(JS("10"), JNum(900.0), JNum(900.0)), Preset(JS("2"), JNum(5.0), JNum(5.0))] }
function LS3(): seq<Step> {
  [ Step("parallel_up_100bp", 100.0, -2.9, 0.0), Step("parallel_down_100bp", -100.0, 2.9, 0.0),
    Step("parallel_up_200bp", 200.0, -5.81, 0.0), Step("parallel_down_200bp", -200.0, 5.81, 0.0),
    Step("parallel_up_300bp", 300.0, -8.71, 0.0), Step("parallel_down_300bp", -300.0, 8.71, 0.0),
    Step("parallel_up_400bp", 400.0, -11.62, 0.0), Step("parallel_down_400bp", -400.0, 11.62, 0.0) ]
}
function PR3(): seq<Shock> { [Shock("10", 900.0, 900.0, -26.14), Shock("2", 5.0, 5.0, -0.15)] }
function W3L(): seq<Scen> {
  [ Scen("2", -0.15), Scen("10", -26.14), Scen("parallel_up_100bp", -2.9), Scen("parallel_down_100bp", 2.9),
    Scen("parallel_up_200bp", -5.81), Scen("parallel_down_200bp", 5.81), Scen("parallel_up_300bp", -8.71), Scen("parallel_down_300bp", 8.71),
    Scen("parallel_up_400bp", -11.62), Scen("parallel_down_400bp", 11.62) ]
}
lemma L3Pr() ensures PresetRows(G3(), P3()) == PR3() { reveal PresetRows(); reveal Num(); reveal Round2(); }
lemma L3Ls() ensures LadderSteps(G3(), JNum(0.0)) == LS3() { reveal LadderSteps(); reveal Num(); reveal Round2(); }
lemma L3Walk() ensures Walk(LS3(), PR3()) == W3L() {}
lemma L3Worst() ensures WorstOf(W3L()) == Scen("10", -26.14) {}
lemma L3Best() ensures WorstScenarioOf(G3(), JNum(0.0), P3()) == Scen("10", -26.14)
{
  reveal WorstScenarioOf();
  L3Ls(); L3Pr(); L3Walk(); L3Worst();
  assert Walk(LadderSteps(G3(), JNum(0.0)), PresetRows(G3(), P3())) == W3L();
}
lemma WitnessIntegerKeyPresetWins() returns (o: Out)
  ensures o.preset_shocks == PR3()
  ensures o.worst_scenario == "10" && o.worst_delta_eve == -26.14
{
  L3Pr(); L3Best();
  o := Model(G3(), JNum(0.0), P3());
  assert WorstScenarioOf(G3(), JNum(0.0), P3()) == Scen("10", -26.14);
  reveal WorstScenarioOf();
}

// Properties of numeric coercion, trimming, index keys and scenario ordering on stated cases.
lemma UnitNumericAndCoercion()
  ensures Num(JB(true)) == 1.0 && Num(JB(false)) == 0.0 && Num(JN) == 0.0 && Num(JU) == 0.0 && Num(JNaN) == 0.0
  ensures Coerced(JS("x")) && Coerced(JA) && Coerced(JO) && !Coerced(JNum(1.0)) && !Coerced(JB(true))
  ensures Round2(0.6) == 0.6 && Round2(-0.125) == -0.12
{
  reveal Num(); reveal Round2();
}

lemma UnitTruthyAndNames()
  ensures !Truthy(JU) && !Truthy(JN) && !Truthy(JB(false)) && Truthy(JB(true)) && Truthy(JNum(1.0)) && !Truthy(JNum(0.0)) && !Truthy(JNaN) && Truthy(JInf(false)) && Truthy(JS("x")) && !Truthy(JS(""))
  ensures NameOf(JS(" a ")) == "a" && NameOf(JS(" s ")) == "s"
  ensures NameOf(JB(true)) == "true" && NameOf(JB(false)) == "" && NameOf(JNum(5.0)) == "" && NameOf(JInf(false)) == "Infinity" && NameOf(JInf(true)) == "-Infinity"
{}

lemma UnitIndexAndNames()
  ensures IsIndex("0") && IsIndex("10") && !IsIndex("01") && !IsIndex("10a")
  ensures NatVal("10") == 10
  ensures Insert(Scen("2", -1.0), [Scen("2", -2.0)]) == [Scen("2", -2.0), Scen("2", -1.0)]
{}

lemma UnitListedAndHasName()
  ensures HasName(["x", "y"], "y") && !HasName(["x"], "z")
  ensures !Listed("__proto__") && Listed("constructor") && !Listed("")
{}

lemma UnitOrderingAndTrim()
  ensures WorstOf([]) == Scen("", 0.0)
  ensures WorstOf([Scen("first", 1.0), Scen("second", 1.0)]).name == "first"
  ensures WorstOf([Scen("a", 1.0), Scen("b", -1.0)]).name == "b"
  ensures TrimStart(" abc") == "abc" && TrimEnd("abc ") == "abc" && !IsSpace('0') && IsSpace('\t') && IsSpace(' ')
{}
