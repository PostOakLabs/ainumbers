// Target: art-523-identity-proofing-assurance-level
// Dafny model. Bounded model of compute(pp)'s decision layer over exact
// ints. NO float types anywhere. Evidence strengths and min_strength values
// are caller-normalised integers on the 0-100 scale in the sample vectors.
// The driver resolves str/safeNum/arr, findLevelIndex and bestMatch display
// data, then passes structured levels, criteria and evidence. Dafny decides
// per-criterion classification, the four counts, target_met and the fallback
// achieved_level. Reason strings and compliance_flags are driver-built.

datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptInt = NoInt | SomeInt(v: int)

datatype Evidence = Evidence(
  typ: seq<char>,
  strength: int,
  has_method: bool,
  kind: seq<char>
)

datatype Criterion = Criterion(
  required_type: OptStr,
  min_strength: OptInt,
  has_method: bool,
  kind: seq<char>
)

datatype Level = Level(level_id: seq<char>, criteria: seq<Criterion>)

datatype Verdict = Undecidable | Met | Short

datatype LevResult = LevResult(evaluated: int, met: int, short: int, undec: int)

datatype Out = Out(
  framework_id: OptStr,
  framework_version: OptStr,
  declared_target_level: OptStr,
  as_of: OptStr,
  levels_defined: int,
  target_level_found: bool,
  evidence_item_count: int,
  criteria_evaluated: int,
  criteria_met: int,
  criteria_shortfall_count: int,
  criteria_undecidable_count: int,
  achieved_level: OptStr,
  target_met: bool,
  target_verdicts: seq<Verdict>
)

function shiftIndex(i: int): int
{
  if i < 0 then -1 else i + 1
}

function findLevel(levels: seq<Level>, id: seq<char>): int
  decreases |levels|
{
  if |levels| == 0 then -1
  else if levels[0].level_id == id then 0
  else shiftIndex(findLevel(levels[1..], id))
}

function targetIndex(levels: seq<Level>, target: seq<char>, present: bool): int
{
  if present then findLevel(levels, target) else -1
}

function criteriaAt(levels: seq<Level>, i: int): seq<Criterion>
{
  if i < 0 || i >= |levels| then [] else levels[i].criteria
}

function prefixTo(levels: seq<Level>, i: int): seq<Level>
{
  if i <= 0 then [] else if i >= |levels| then levels else levels[..i]
}

function stronger(cur: OptInt, cand: int): OptInt
{
  match cur {
    case NoInt => SomeInt(cand)
    case SomeInt(v) => if cand > v then SomeInt(cand) else cur
  }
}

function bestStrength(evs: seq<Evidence>, typ: seq<char>, hm: bool, m: seq<char>): OptInt
  decreases |evs|
{
  if |evs| == 0 then NoInt
  else if evs[0].typ == typ && (!hm || (evs[0].has_method && evs[0].kind == m)) && evs[0].strength >= 0
    then stronger(bestStrength(evs[1..], typ, hm, m), evs[0].strength)
    else bestStrength(evs[1..], typ, hm, m)
}

function meets(evs: seq<Evidence>, typ: seq<char>, ms: int, hm: bool, m: seq<char>): bool
{
  match bestStrength(evs, typ, hm, m) {
    case NoInt => false
    case SomeInt(bs) => bs >= ms
  }
}

function classify(c: Criterion, evs: seq<Evidence>): Verdict
{
  match c.required_type {
    case NoStr => Undecidable
    case Str(rt) => match c.min_strength {
      case NoInt => Undecidable
      case SomeInt(ms) => if meets(evs, rt, ms, c.has_method, c.kind) then Met else Short
    }
  }
}

function verdictsFor(cs: seq<Criterion>, evs: seq<Evidence>): seq<Verdict>
  decreases |cs|
{
  if |cs| == 0 then [] else [classify(cs[0], evs)] + verdictsFor(cs[1..], evs)
}

function addVerdict(v: Verdict, r: LevResult): LevResult
{
  match v {
    case Undecidable => LevResult(r.evaluated + 1, r.met, r.short, r.undec + 1)
    case Met => LevResult(r.evaluated + 1, r.met + 1, r.short, r.undec)
    case Short => LevResult(r.evaluated + 1, r.met, r.short + 1, r.undec)
  }
}

function countVerdicts(vs: seq<Verdict>): LevResult
  decreases |vs|
{
  if |vs| == 0 then LevResult(0, 0, 0, 0) else addVerdict(vs[0], countVerdicts(vs[1..]))
}

function levelPasses(r: LevResult): bool
{
  r.evaluated == 0 || (r.evaluated - r.undec > 0 && r.short == 0)
}

function levelResult(l: Level, evs: seq<Evidence>): LevResult
{
  countVerdicts(verdictsFor(l.criteria, evs))
}

function lastPassing(levels: seq<Level>, evs: seq<Evidence>): OptStr
  decreases |levels|
{
  if |levels| == 0 then NoStr
  else if levelPasses(levelResult(levels[|levels| - 1], evs)) then Str(levels[|levels| - 1].level_id)
  else lastPassing(levels[..|levels| - 1], evs)
}

lemma FindLevelFacts()
  ensures findLevel([], "x") == -1
  ensures findLevel([Level("a", [])], "a") == 0
  ensures findLevel([Level("a", [])], "b") == -1
  ensures findLevel([Level("a", []), Level("b", [])], "b") == 1
{
}

lemma VerdictFacts()
  ensures classify(Criterion(Str("government_id"), SomeInt(60), false, ""), [Evidence("government_id", 70, false, "")]) == Met
  ensures classify(Criterion(Str("government_id"), SomeInt(60), false, ""), [Evidence("government_id", 50, false, "")]) == Short
  ensures classify(Criterion(NoStr, SomeInt(60), false, ""), []) == Undecidable
  ensures classify(Criterion(Str("government_id"), NoInt, false, ""), []) == Undecidable
  ensures levelPasses(LevResult(0, 0, 0, 0))
  ensures !levelPasses(LevResult(2, 0, 1, 1))
{
}

lemma CountBasics(vs: seq<Verdict>)
  ensures countVerdicts(vs).evaluated == countVerdicts(vs).met + countVerdicts(vs).short + countVerdicts(vs).undec
  decreases |vs|
{
  if |vs| > 0 {
    CountBasics(vs[1..]);
  }
}

method TwinCompute(
  levels: seq<Level>, evs: seq<Evidence>,
  target: seq<char>, target_present: bool,
  framework_id: OptStr, framework_version: OptStr,
  declared_target_level: OptStr, as_of: OptStr
) returns (o: Out)
  // SPEC S1
  ensures o.criteria_evaluated == countVerdicts(o.target_verdicts).evaluated
  // SPEC S2
  ensures o.criteria_met == countVerdicts(o.target_verdicts).met
  // SPEC S3
  ensures o.criteria_shortfall_count == countVerdicts(o.target_verdicts).short
  // SPEC S4
  ensures o.criteria_undecidable_count == countVerdicts(o.target_verdicts).undec
  // SPEC S5
  ensures o.target_met == (o.target_level_found && o.levels_defined > 0 && levelPasses(countVerdicts(o.target_verdicts)))
  // SPEC S6
  ensures o.achieved_level == (if o.target_met then Str(target) else if o.target_level_found then lastPassing(prefixTo(levels, targetIndex(levels, target, target_present)), evs) else NoStr)
  // SPEC S7
  ensures o.target_verdicts == (if o.target_level_found then verdictsFor(criteriaAt(levels, targetIndex(levels, target, target_present)), evs) else [])
  // SPEC S8
  ensures o.target_level_found == (targetIndex(levels, target, target_present) >= 0)
  // SPEC S9
  ensures o.levels_defined == |levels|
  // SPEC S10
  ensures o.evidence_item_count == |evs|
  // SPEC S11
  ensures o.framework_id == framework_id
  // SPEC S12
  ensures o.framework_version == framework_version
  // SPEC S13
  ensures o.declared_target_level == declared_target_level
  // SPEC S14
  ensures o.as_of == as_of
  // CANDIDATE S15
  ensures o.criteria_evaluated == o.criteria_met + o.criteria_shortfall_count + o.criteria_undecidable_count
{
  var ti: int := targetIndex(levels, target, target_present);
  var usable: bool := |levels| > 0 && ti >= 0;
  var tvs: seq<Verdict> := if usable then verdictsFor(criteriaAt(levels, ti), evs) else [];
  var r: LevResult := countVerdicts(tvs);
  var tmet: bool := usable && levelPasses(r);
  var ach: OptStr := if !usable then NoStr
    else if tmet then Str(target)
    else lastPassing(prefixTo(levels, ti), evs);
  CountBasics(tvs);
  o := Out(framework_id, framework_version, declared_target_level, as_of,
           |levels|, ti >= 0, |evs|, r.evaluated, r.met, r.short, r.undec,
           ach, tmet, tvs);
}

method AssertSpec(
  levels: seq<Level>, evs: seq<Evidence>,
  target: seq<char>, target_present: bool,
  framework_id: OptStr, framework_version: OptStr,
  declared_target_level: OptStr, as_of: OptStr
)
{
  var o := TwinCompute(levels, evs, target, target_present,
                       framework_id, framework_version, declared_target_level, as_of);
  assert o.criteria_evaluated == countVerdicts(o.target_verdicts).evaluated;
  assert o.criteria_met == countVerdicts(o.target_verdicts).met;
  assert o.criteria_shortfall_count == countVerdicts(o.target_verdicts).short;
  assert o.criteria_undecidable_count == countVerdicts(o.target_verdicts).undec;
  assert o.target_met == (o.target_level_found && o.levels_defined > 0 && levelPasses(countVerdicts(o.target_verdicts)));
  assert o.achieved_level == (if o.target_met then Str(target) else if o.target_level_found then lastPassing(prefixTo(levels, targetIndex(levels, target, target_present)), evs) else NoStr);
  assert o.target_verdicts == (if o.target_level_found then verdictsFor(criteriaAt(levels, targetIndex(levels, target, target_present)), evs) else []);
  assert o.target_level_found == (targetIndex(levels, target, target_present) >= 0);
  assert o.levels_defined == |levels|;
  assert o.evidence_item_count == |evs|;
  assert o.framework_id == framework_id;
  assert o.framework_version == framework_version;
  assert o.declared_target_level == declared_target_level;
  assert o.as_of == as_of;
  assert o.criteria_evaluated == o.criteria_met + o.criteria_shortfall_count + o.criteria_undecidable_count;
  FindLevelFacts();
  VerdictFacts();
}
