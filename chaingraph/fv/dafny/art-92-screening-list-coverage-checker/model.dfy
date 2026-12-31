// Target: art-92-screening-list-coverage-checker
// Exact-rational twin. String identifiers are mapped to enums by the driver;
// only membership of the five known list ids affects the decision. See SPEC.md.

datatype ListId = LOfac | LEu | LUn | LUK | LOFsi | LOther
datatype Refresh = RRealTime | RDaily | RWeekly | RMonthly | RAdHoc | RUnknown
datatype GapKind = GUsOfac | GEuEu | GEuUn | GUk | GOFsi
datatype Grade = GA | GB | GC | GD | GF

function Round0(v: real): real { (v + 0.5).Floor as real }
function MaxR(a: real, b: real): real { if a >= b then a else b }
function MinR(a: real, b: real): real { if a <= b then a else b }

function Required(us: bool, eu: bool, uk: bool): seq<ListId>
{
  if !us && !eu && !uk then [LOfac, LEu, LUn, LUK]
  else (if us then [LOfac] else []) + (if eu then [LEu, LUn] else []) + (if uk then [LUK] else [])
}

function ContainsAt(ss: seq<ListId>, x: ListId, i: int): bool
  requires 0 <= i <= |ss|
  decreases |ss| - i
{
  if i >= |ss| then false else ss[i] == x || ContainsAt(ss, x, i + 1)
}

function Contains(ss: seq<ListId>, x: ListId): bool { ContainsAt(ss, x, 0) }

function MissingAt(req: seq<ListId>, screened: seq<ListId>, i: int): seq<ListId>
  requires 0 <= i <= |req|
  decreases |req| - i
{
  if i >= |req| then []
  else (if Contains(screened, req[i]) then [] else [req[i]]) + MissingAt(req, screened, i + 1)
}

function Missing(req: seq<ListId>, screened: seq<ListId>): seq<ListId> { MissingAt(req, screened, 0) }

function CoveragePct(req: seq<ListId>, miss: seq<ListId>): real
{
  if |req| > 0 then Round0(((|req| - |miss|) as real) * 100.0 / (|req| as real)) else 100.0
}

function NexusGaps(us: bool, eu: bool, uk: bool, screened: seq<ListId>): seq<GapKind>
{
  (if us && !Contains(screened, LOfac) then [GUsOfac] else []) +
  (if eu && !Contains(screened, LEu) then [GEuEu] else []) +
  (if eu && !Contains(screened, LUn) then [GEuUn] else []) +
  (if uk && !Contains(screened, LUK) then [GUk] else []) +
  (if Contains(screened, LOFsi) then [GOFsi] else [])
}

function RefreshRank(r: Refresh): int
{
  if r == RRealTime then 4 else if r == RDaily then 3 else if r == RWeekly then 2 else if r == RMonthly then 1 else 0
}

function Adequate(r: Refresh): bool { RefreshRank(r) >= 3 }

function Effective(cov: real, gaps: seq<GapKind>, adequate: bool): real
{
  var a := MaxR(0.0, cov - (15 * |gaps|) as real);
  var b := if adequate then a else MaxR(0.0, a - 10.0);
  MinR(100.0, b)
}

function GradeFrom(p: real): Grade
{
  if p >= 95.0 then GA else if p >= 80.0 then GB else if p >= 65.0 then GC else if p >= 50.0 then GD else GF
}

function Flags(miss: seq<ListId>, gaps: seq<GapKind>, adequate: bool): seq<seq<char>>
{
  (if |miss| > 0 then ["LIST_COVERAGE_GAP"] else []) +
  (if |gaps| > 0 then ["NEXUS_GATING_INCORRECT"] else []) +
  (if !adequate then ["STALE_LIST_REFRESH"] else [])
}

// Lemmas over the pure layer. No lemma calls a method, so each one talks only
// about the functions and datatypes above. Every requires is satisfiable, so
// none of them is vacuous.

lemma AdequateIffRealTimeOrDaily(r: Refresh)
  requires r == RRealTime || r == RDaily || r == RWeekly || r == RMonthly || r == RAdHoc || r == RUnknown
  ensures Adequate(r) <==> (r == RRealTime || r == RDaily)
{
  if r == RRealTime {
  } else if r == RDaily {
  } else if r == RWeekly {
  } else if r == RMonthly {
  } else if r == RAdHoc {
  }
}

lemma GradeAIffScoreAtLeast95(p: real)
  requires 0.0 <= p <= 100.0
  ensures (GradeFrom(p) == GA) <==> (p >= 95.0)
{
  if p >= 95.0 {
    assert GradeFrom(p) == GA;
  } else {
    assert GradeFrom(p) != GA;
  }
}

lemma EffectiveBounded(cov: real, gaps: seq<GapKind>, adequate: bool)
  requires 0.0 <= cov
  ensures 0.0 <= Effective(cov, gaps, adequate) <= 100.0
{
}

lemma MissingAtBounded(req: seq<ListId>, screened: seq<ListId>, i: int)
  requires 0 <= i <= |req|
  ensures |MissingAt(req, screened, i)| <= |req| - i
  decreases |req| - i
{
  if i < |req| {
    MissingAtBounded(req, screened, i + 1);
  }
}

datatype Out = Out(
  coverage_grade: Grade,
  coverage_pct: real,
  required_lists: seq<ListId>,
  missing_lists: seq<ListId>,
  nexus_gaps: seq<GapKind>,
  refresh_adequate: bool,
  refresh_frequency_assessed: Refresh,
  sectoral_lists_screened: seq<seq<char>>,
  ofsi_migration_note: seq<char>,
  reference_version: seq<char>,
  note: seq<char>,
  compliance_flags: seq<seq<char>>
)

method TwinCompute(screened: seq<ListId>, us: bool, eu: bool, uk: bool, refresh: Refresh, sectoral: seq<seq<char>>) returns (o: Out)
  // R1
  ensures o.required_lists == Required(us, eu, uk)
  // R2
  ensures o.missing_lists == Missing(Required(us, eu, uk), screened)
  // R3
  ensures o.nexus_gaps == NexusGaps(us, eu, uk, screened)
  // R4
  ensures o.refresh_adequate == Adequate(refresh)
  // R5
  ensures o.refresh_frequency_assessed == refresh
  // R6
  ensures o.coverage_pct == Effective(CoveragePct(Required(us, eu, uk), Missing(Required(us, eu, uk), screened)), NexusGaps(us, eu, uk, screened), Adequate(refresh))
  // R7
  ensures o.coverage_grade == GradeFrom(o.coverage_pct)
  // R8
  ensures o.compliance_flags == Flags(o.missing_lists, o.nexus_gaps, o.refresh_adequate)
  // R9
  ensures o.sectoral_lists_screened == sectoral
  // R10
  ensures o.ofsi_migration_note == "UK Sanctions List is the sole UK authority since 2026-01-28. Remove OFSI Consolidated List from screening configs."
  // R11
  ensures o.reference_version == "2026-06"
  // R12
  ensures o.note == "DECISION-SUPPORT DRAFT. Verify OFAC/EU/UN/UK list identifiers and refresh requirements against current official guidance. OFSI Consolidated List closed 28 Jan 2026."
{
  var req := Required(us, eu, uk);
  var miss := Missing(req, screened);
  var gaps := NexusGaps(us, eu, uk, screened);
  var adequate := Adequate(refresh);
  var eff := Effective(CoveragePct(req, miss), gaps, adequate);
  o := Out(GradeFrom(eff), eff, req, miss, gaps, adequate, refresh, sectoral,
           "UK Sanctions List is the sole UK authority since 2026-01-28. Remove OFSI Consolidated List from screening configs.",
           "2026-06",
           "DECISION-SUPPORT DRAFT. Verify OFAC/EU/UN/UK list identifiers and refresh requirements against current official guidance. OFSI Consolidated List closed 28 Jan 2026.",
           Flags(miss, gaps, adequate));
}

method TwinPostconditionConsumer(screened: seq<ListId>, us: bool, eu: bool, uk: bool, refresh: Refresh, sectoral: seq<seq<char>>)
{
  var o := TwinCompute(screened, us, eu, uk, refresh, sectoral);
  assert o.required_lists == Required(us, eu, uk);
  assert o.missing_lists == Missing(Required(us, eu, uk), screened);
  assert o.nexus_gaps == NexusGaps(us, eu, uk, screened);
  assert o.refresh_adequate == Adequate(refresh);
  assert o.refresh_frequency_assessed == refresh;
  assert o.coverage_pct == Effective(CoveragePct(Required(us, eu, uk), Missing(Required(us, eu, uk), screened)), NexusGaps(us, eu, uk, screened), Adequate(refresh));
  assert o.coverage_grade == GradeFrom(o.coverage_pct);
  assert o.compliance_flags == Flags(o.missing_lists, o.nexus_gaps, o.refresh_adequate);
  assert o.sectoral_lists_screened == sectoral;
  assert o.ofsi_migration_note == "UK Sanctions List is the sole UK authority since 2026-01-28. Remove OFSI Consolidated List from screening configs.";
  assert o.reference_version == "2026-06";
  assert o.note == "DECISION-SUPPORT DRAFT. Verify OFAC/EU/UN/UK list identifiers and refresh requirements against current official guidance. OFSI Consolidated List closed 28 Jan 2026.";
}

method ConcreteConsumer()
{
  var a := TwinCompute([LOfac, LEu, LUn, LUK], false, false, false, RDaily, []);
  assert a.required_lists == [LOfac, LEu, LUn, LUK] && a.missing_lists == [] && a.nexus_gaps == [];
  assert a.refresh_adequate && a.coverage_pct == 100.0 && a.coverage_grade == GA;
  assert a.compliance_flags == [];

  var b := TwinCompute([LOFsi], false, false, true, RMonthly, ["s1"]);
  assert b.required_lists == [LUK] && b.refresh_frequency_assessed == RMonthly;
  assert b.sectoral_lists_screened == ["s1"];
}

// Raw-input layer. The driver passes only tags, text and booleans. Every
// decision about missing fields, token meaning and rank is made here.

datatype RawTexts = RawTexts(tag: seq<char>, items: seq<seq<char>>)
datatype RawRefresh = RawRefresh(tag: seq<char>, text: seq<char>)

function TextsOf(r: RawTexts): seq<seq<char>>
{
  if r.tag == "array" then r.items else []
}

function ListIdOf(tok: seq<char>): ListId
{
  if tok == "ofac_sdn" then LOfac
  else if tok == "eu_consolidated" then LEu
  else if tok == "un_consolidated" then LUn
  else if tok == "uk_sanctions_list" then LUK
  else if tok == "ofsi_consolidated" then LOFsi
  else LOther
}

function ScreenedAt(tokens: seq<seq<char>>, i: int): seq<ListId>
  requires 0 <= i <= |tokens|
  decreases |tokens| - i
{
  if i == |tokens| then [] else [ListIdOf(tokens[i])] + ScreenedAt(tokens, i + 1)
}

function ScreenedOf(r: RawTexts): seq<ListId>
{
  ScreenedAt(TextsOf(r), 0)
}

function RefreshOf(r: RawRefresh): Refresh
{
  if r.tag == "undefined" then RWeekly
  else if r.text == "real_time" then RRealTime
  else if r.text == "daily" then RDaily
  else if r.text == "weekly" then RWeekly
  else if r.text == "monthly" then RMonthly
  else if r.text == "ad_hoc" then RAdHoc
  else RUnknown
}

method TwinComputeRaw(rawScreened: RawTexts, rawUs: bool, rawEu: bool, rawUk: bool, rawRefresh: RawRefresh, rawSectoral: RawTexts) returns (o: Out)
  // SPEC R1
  ensures o.required_lists == Required(rawUs, rawEu, rawUk)
  // SPEC R2
  ensures o.missing_lists == Missing(Required(rawUs, rawEu, rawUk), ScreenedOf(rawScreened))
  // SPEC R3
  ensures o.nexus_gaps == NexusGaps(rawUs, rawEu, rawUk, ScreenedOf(rawScreened))
  // SPEC R4
  ensures o.refresh_adequate == Adequate(RefreshOf(rawRefresh))
  // SPEC R5
  ensures o.refresh_frequency_assessed == RefreshOf(rawRefresh)
  // SPEC R6
  ensures o.coverage_pct == Effective(CoveragePct(Required(rawUs, rawEu, rawUk), Missing(Required(rawUs, rawEu, rawUk), ScreenedOf(rawScreened))), NexusGaps(rawUs, rawEu, rawUk, ScreenedOf(rawScreened)), Adequate(RefreshOf(rawRefresh)))
  // SPEC R7
  ensures o.coverage_grade == GradeFrom(o.coverage_pct)
  // SPEC R8
  ensures o.compliance_flags == Flags(o.missing_lists, o.nexus_gaps, o.refresh_adequate)
  // SPEC R9
  ensures o.sectoral_lists_screened == TextsOf(rawSectoral)
  // SPEC R10
  ensures o.ofsi_migration_note == "UK Sanctions List is the sole UK authority since 2026-01-28. Remove OFSI Consolidated List from screening configs."
  // SPEC R11
  ensures o.reference_version == "2026-06"
  // SPEC R12
  ensures o.note == "DECISION-SUPPORT DRAFT. Verify OFAC/EU/UN/UK list identifiers and refresh requirements against current official guidance. OFSI Consolidated List closed 28 Jan 2026."
{
  o := TwinCompute(ScreenedOf(rawScreened), rawUs, rawEu, rawUk, RefreshOf(rawRefresh), TextsOf(rawSectoral));
}

method RawPostconditionConsumer(rawScreened: RawTexts, rawUs: bool, rawEu: bool, rawUk: bool, rawRefresh: RawRefresh, rawSectoral: RawTexts)
{
  var o := TwinComputeRaw(rawScreened, rawUs, rawEu, rawUk, rawRefresh, rawSectoral);
  assert o.required_lists == Required(rawUs, rawEu, rawUk); // SPEC R1
  assert o.missing_lists == Missing(Required(rawUs, rawEu, rawUk), ScreenedOf(rawScreened)); // SPEC R2
  assert o.nexus_gaps == NexusGaps(rawUs, rawEu, rawUk, ScreenedOf(rawScreened)); // SPEC R3
  assert o.refresh_adequate == Adequate(RefreshOf(rawRefresh)); // SPEC R4
  assert o.refresh_frequency_assessed == RefreshOf(rawRefresh); // SPEC R5
  assert o.coverage_pct == Effective(CoveragePct(Required(rawUs, rawEu, rawUk), Missing(Required(rawUs, rawEu, rawUk), ScreenedOf(rawScreened))), NexusGaps(rawUs, rawEu, rawUk, ScreenedOf(rawScreened)), Adequate(RefreshOf(rawRefresh))); // SPEC R6
  assert o.coverage_grade == GradeFrom(o.coverage_pct); // SPEC R7
  assert o.compliance_flags == Flags(o.missing_lists, o.nexus_gaps, o.refresh_adequate); // SPEC R8
  assert o.sectoral_lists_screened == TextsOf(rawSectoral); // SPEC R9
  assert o.ofsi_migration_note == "UK Sanctions List is the sole UK authority since 2026-01-28. Remove OFSI Consolidated List from screening configs."; // SPEC R10
  assert o.reference_version == "2026-06"; // SPEC R11
  assert o.note == "DECISION-SUPPORT DRAFT. Verify OFAC/EU/UN/UK list identifiers and refresh requirements against current official guidance. OFSI Consolidated List closed 28 Jan 2026."; // SPEC R12
}

method ConcreteRawConsumer()
{
  var good := RawTexts("array", ["ofac_sdn"]);
  assert ScreenedOf(good) == [LOfac];
  assert Missing([LOfac], ScreenedOf(good)) == [];
  var og := TwinComputeRaw(good, true, false, false, RawRefresh("undefined", ""), RawTexts("array", []));
  assert og.required_lists == [LOfac];
  assert og.missing_lists == [];
  assert og.nexus_gaps == [];
  assert og.coverage_pct == 90.0 && og.coverage_grade == GB;
  assert og.refresh_frequency_assessed == RWeekly && !og.refresh_adequate;
  assert og.compliance_flags == ["STALE_LIST_REFRESH"];

  var bad := RawTexts("array", ["ofsi_consolidated"]);
  assert ScreenedOf(bad) == [LOFsi];
  assert Missing([LUK], ScreenedOf(bad)) == [LUK];
  var ob := TwinComputeRaw(bad, false, false, true, RawRefresh("string", "monthly"), RawTexts("array", ["s1"]));
  assert ob.required_lists == [LUK];
  assert ob.missing_lists == [LUK];
  assert ob.nexus_gaps == [GUk, GOFsi];
  assert !ob.refresh_adequate && ob.coverage_pct == 0.0 && ob.coverage_grade == GF;
  assert ob.sectoral_lists_screened == ["s1"];
}
