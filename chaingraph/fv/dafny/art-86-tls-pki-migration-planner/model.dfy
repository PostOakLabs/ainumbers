// Model of compute(pp) for the TLS / PKI post-quantum migration planner: payload
// impact, three migration phases, interop risks and the echoed inputs. Raw
// fields arrive tagged and the model applies the defaults, comparisons and
// number formatting. Flagged out of domain: a null "pki"; a root or
// intermediate count that is not absent, null, a boolean or a finite number; a
// leaf population that is not one of those with an integer in plain decimal
// form; a strategy that is an array or object; "interop_constraints" or
// "tls_versions" present but not an array; a non-string "tls_versions" member;
// and a truthy "inventory_ref" that is not a string.

datatype JV = JUndef | JNull | JBool(b: bool) | JNum(r: real, lit: seq<char>) | JStr(s: seq<char>) | JOther
datatype List = LUndef | LArr(items: seq<JV>) | LOther

function Dflt(v: JV, d: JV): JV { if v.JUndef? then d else v }

function Strategy(v: JV): seq<char>
{
  if v.JUndef? then "hybrid" else if v.JStr? then v.s else ""
}

// Value of a count in a relational comparison; absent takes the default.
function Num(v: JV, d: real): real
{
  match v
  case JUndef => d
  case JNum(r, _) => r
  case JBool(b) => if b then 1.0 else 0.0
  case _ => 0.0
}

// Template-literal text of a count.
function Text(v: JV, d: seq<char>): seq<char>
{
  match v
  case JUndef => d
  case JNull => "null"
  case JBool(b) => if b then "true" else "false"
  case JNum(_, lit) => lit
  case _ => ""
}

predicate Digits(s: seq<char>) { forall i | 0 <= i < |s| :: '0' <= s[i] <= '9' }

predicate IntegerText(s: seq<char>)
{
  |s| > 0 && (Digits(s) || (s[0] == '-' && Digits(s[1..])))
}

function Group(d: seq<char>): seq<char>
  decreases |d|
{
  if |d| <= 3 then d else Group(d[..|d| - 3]) + "," + d[|d| - 3..]
}

// en-US grouping of the leaf population.
function EnUS(v: JV): seq<char>
{
  match v
  case JUndef => "1,000"
  case JNull => "0"
  case JBool(b) => if b then "1" else "0"
  case JNum(_, lit) => if |lit| > 0 && lit[0] == '-' then "-" + Group(lit[1..]) else Group(lit)
  case _ => ""
}

predicate Has(l: List, x: seq<char>)
{
  l.LArr? && JStr(x) in l.items
}

predicate StringsOnly(l: List)
{
  l.LArr? ==> forall i | 0 <= i < |l.items| :: l.items[i].JStr?
}

predicate CountOk(v: JV) { !v.JStr? && !v.JOther? }

predicate OutsideModel(pkiIsNull: bool, strategyIn: JV, rootIn: JV, interIn: JV, leafIn: JV, tls: List, interop: List, refIn: JV)
{
  pkiIsNull || strategyIn.JOther? || !CountOk(rootIn) || !CountOk(interIn) || !CountOk(leafIn) ||
  (leafIn.JNum? && !IntegerText(leafIn.lit)) || tls.LOther? || interop.LOther? || !StringsOnly(tls) ||
  refIn.JOther? || (refIn.JNum? && refIn.r != 0.0) || (refIn.JBool? && refIn.b)
}

function Plan(rootText: seq<char>, interText: seq<char>, leafText: seq<char>): seq<seq<char>>
{
  [rootText + " root CA(s) — high effort; test in offline environment first",
   interText + " intermediate CA(s) — schedule CRL/OCSP updates",
   leafText + " leaf certs — automate via ACME or SCEP where possible"]
}

function Targets(): seq<seq<char>>
{
  ["Root CA migration", "Intermediate CA migration", "Leaf certificate / TLS endpoint rollout"]
}

function Risks(strategy: seq<char>, payload: int, tls: List, interop: List): seq<seq<char>>
{
  (if Has(interop, "legacy_tls12") || Has(tls, "tls12") then ["TLS 1.2 endpoints may not support PQC cipher suites — plan downgrade guards"] else []) +
  (if Has(interop, "no_dual_stack") then ["no_dual_stack constraint limits hybrid strategy fallback path"] else []) +
  (if Has(interop, "size_limited") && payload > 4096 then ["LARGE_LEAF_POPULATION: payload exceeds 4096 bytes — MTU/handshake fragmentation risk"] else []) +
  (if strategy == "hybrid" then ["Hybrid mode doubles certificate chain size (~2.1× overhead) — verify path length constraints"] else [])
}

function Rollbacks(): seq<seq<char>> { ["After root CA switch", "After intermediate rollout"] }

datatype Refs = Refs(kemKeyBytes: int, dsaSigBytes: int, rsaSigBytes: int, hybridMult: real)

function AlgorithmRefs(): Refs { Refs(1184, 3309, 256, 2.1) }

function Version(): seq<char> { "2026-06" }

function Note(): seq<char>
{
  "DECISION-SUPPORT DRAFT. Algorithm sizes from NIST FIPS 203/204 (Aug 2024). Hybrid overhead multiplier is approximate — verify against current PQC overhead benchmarks. Effort estimates are indicative; adjust for organisational capacity and toolchain maturity."
}

function RefOut(v: JV): JV { if v.JStr? && |v.s| > 0 then v else JNull }

// Round an integer number of whole units to whole units: the identity,
// because the caller has already performed the half-up scaling in integers.
function RoundInt(v: int): int
{
  v
}

// Round an integer number of whole units to whole units at cents precision:
// the identity, for the same reason.
function {:opaque} Round2(v: int): int
{
  v
}

lemma FloorMono(a: int, b: int)
  requires a <= b
  ensures a <= b
{
}

lemma RoundIntIdem(v: int)
  ensures RoundInt(RoundInt(v)) == RoundInt(v)
{
  reveal RoundInt();
  assert RoundInt(v) == v;
  assert RoundInt(RoundInt(v)) == RoundInt(v);
}

lemma RoundIntMono(a: int, b: int)
  requires a <= b
  ensures RoundInt(a) <= RoundInt(b)
{
  reveal RoundInt();
  assert a <= b;
}

lemma Round2Idem(v: int)
  ensures Round2(Round2(v)) == Round2(v)
{
  reveal Round2();
  assert Round2(v) == v;
  assert Round2(Round2(v)) == Round2(v);
}

datatype Out = Out(
  strategy: JV,
  payloadImpactBytes: int,
  phase1Weeks: int,
  phase2Weeks: int,
  phase3Weeks: int,
  estimatedTotalWeeks: int,
  targets: seq<seq<char>>,
  notes: seq<seq<char>>,
  interopRisks: seq<seq<char>>,
  rollbackPoints: seq<seq<char>>,
  rootCas: JV,
  intermediateCount: JV,
  leafPopulation: JV,
  tlsVersions: seq<JV>,
  refs: Refs,
  inventoryRef: JV,
  referenceVersion: seq<char>,
  note: seq<char>,
  outOfDomain: bool
)

method TwinCompute(pkiIsNull: bool, strategyIn: JV, rootIn: JV, interIn: JV, leafIn: JV, tls: List, interop: List, refIn: JV) returns (o: Out)
  ensures Strategy(strategyIn) == "hybrid" ==> o.payloadImpactBytes == 3565
  ensures Strategy(strategyIn) == "replace" ==> o.payloadImpactBytes == 3309
  ensures (Strategy(strategyIn) != "hybrid" && Strategy(strategyIn) != "replace") ==> o.payloadImpactBytes == RoundInt((3309 * 115 + 50) / 100)
  ensures o.phase1Weeks == (if Num(rootIn, 1.0) <= 2.0 then 6 else 12)
  ensures o.phase2Weeks == (if Num(interIn, 2.0) <= 5.0 then 8 else 16)
  ensures o.phase3Weeks == (if Num(leafIn, 1000.0) > 100000.0 then 26 else if Num(leafIn, 1000.0) > 10000.0 then 16 else if Num(leafIn, 1000.0) > 1000.0 then 10 else 6)
  ensures o.estimatedTotalWeeks == o.phase1Weeks + o.phase2Weeks + o.phase3Weeks
  ensures 20 <= o.estimatedTotalWeeks
  ensures o.phase1Weeks >= 6
  ensures o.phase2Weeks >= 8
  ensures o.phase3Weeks >= 6
  ensures o.payloadImpactBytes >= 3309
  ensures o.estimatedTotalWeeks >= o.phase1Weeks + o.phase2Weeks + 6
  ensures o.estimatedTotalWeeks >= o.phase1Weeks + o.phase3Weeks + 8
  ensures o.estimatedTotalWeeks >= o.phase2Weeks + o.phase3Weeks + 6
{
  var strategy := Strategy(strategyIn);
  var root_cas := Num(rootIn, 1.0);
  var intermediate_count := Num(interIn, 2.0);
  var leaf_population := Num(leafIn, 1000.0);
  var pb: int := 0;
  if strategy == "hybrid" {
    pb := 3565;
  } else {
    if strategy == "replace" {
      pb := 3309;
    } else {
      pb := (3309 * 115 + 50) / 100;
    }
  }
  var p1: int := 0;
  var p2: int := 0;
  var p3: int := 0;
  if root_cas <= 2.0 {
    p1 := 6;
  } else {
    p1 := 12;
  }
  if intermediate_count <= 5.0 {
    p2 := 8;
  } else {
    p2 := 16;
  }
  if leaf_population > 100000.0 {
    p3 := 26;
  } else {
    if leaf_population > 10000.0 {
      p3 := 16;
    } else {
      if leaf_population > 1000.0 {
        p3 := 10;
      } else {
        p3 := 6;
      }
    }
  }
  var est: int := p1 + p2 + p3;
  o := Out(Dflt(strategyIn, JStr("hybrid")), pb, p1, p2, p3, est,
    Targets(), Plan(Text(rootIn, "1"), Text(interIn, "2"), EnUS(leafIn)), Risks(strategy, pb, tls, interop), Rollbacks(),
    Dflt(rootIn, JNum(1.0, "1")), Dflt(interIn, JNum(2.0, "2")), Dflt(leafIn, JNum(1000.0, "1000")),
    if tls.LArr? then tls.items else [], AlgorithmRefs(), RefOut(refIn), Version(), Note(),
    OutsideModel(pkiIsNull, strategyIn, rootIn, interIn, leafIn, tls, interop, refIn));
}

method TwinComputeFull(pkiIsNull: bool, strategyIn: JV, rootIn: JV, interIn: JV, leafIn: JV, tls: List, interop: List, refIn: JV) returns (o: Out)
{
  o := TwinCompute(pkiIsNull, strategyIn, rootIn, interIn, leafIn, tls, interop, refIn);
}

method AssertSpec(pkiIsNull: bool, strategyIn: JV, rootIn: JV, interIn: JV, leafIn: JV, tls: List, interop: List, refIn: JV)
{
  var o := TwinCompute(pkiIsNull, strategyIn, rootIn, interIn, leafIn, tls, interop, refIn);
  assert Strategy(strategyIn) == "hybrid" ==> o.payloadImpactBytes == 3565;
  assert Strategy(strategyIn) == "replace" ==> o.payloadImpactBytes == 3309;
  assert (Strategy(strategyIn) != "hybrid" && Strategy(strategyIn) != "replace") ==> o.payloadImpactBytes == RoundInt((3309 * 115 + 50) / 100);
  assert o.phase1Weeks == (if Num(rootIn, 1.0) <= 2.0 then 6 else 12);
  assert o.phase2Weeks == (if Num(interIn, 2.0) <= 5.0 then 8 else 16);
  assert o.phase3Weeks == (if Num(leafIn, 1000.0) > 100000.0 then 26 else if Num(leafIn, 1000.0) > 10000.0 then 16 else if Num(leafIn, 1000.0) > 1000.0 then 10 else 6);
  assert o.estimatedTotalWeeks == o.phase1Weeks + o.phase2Weeks + o.phase3Weeks;
  assert 20 <= o.estimatedTotalWeeks;
  assert o.phase1Weeks >= 6;
  assert o.phase2Weeks >= 8;
  assert o.phase3Weeks >= 6;
  assert o.payloadImpactBytes >= 3309;
  assert o.estimatedTotalWeeks >= o.phase1Weeks + o.phase2Weeks + 6;
  assert o.estimatedTotalWeeks >= o.phase1Weeks + o.phase3Weeks + 8;
  assert o.estimatedTotalWeeks >= o.phase2Weeks + o.phase3Weeks + 6;
}
