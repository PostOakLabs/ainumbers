// Target: art-100-mica-casp-authorization-readiness
// Exact-rational twin of compute(); see SPEC.md for the string-to-Level driver map.

datatype Level = LInPlace | LDora | LDefined | LFull | LPartial | LNone | LOther
datatype Area = AGov | AFit | AControls | ACustody | AComplaints | AConflicts | AIct
datatype Gap = Gap(area: Area, article: seq<char>, remediation: seq<char>)
datatype Grade = GA | GB | GC | GD | GF
datatype Scores = Scores(gov: int, fit: int, ctrl: int, custody: int, complaints: int, conflicts: int, ict: int)

function LScore(l: Level): int
{
  if l == LInPlace || l == LDora || l == LDefined || l == LFull then 100
  else if l == LPartial then 50 else 0
}

function ScoresOf(g: Level, f: Level, ic: Level, cu: Level, ch: Level, cf: Level, ir: Level): Scores
{
  Scores(LScore(g), LScore(f), LScore(ic), LScore(cu), LScore(ch), LScore(cf), LScore(ir))
}

function ScoreSum(s: Scores): int
{
  s.gov + s.fit + s.ctrl + s.custody + s.complaints + s.conflicts + s.ict
}

// Math.round(sum/7) over exact reals.
function CompositePct(s: Scores): real
{
  ((ScoreSum(s) as real) / 7.0 + 0.5).Floor as real
}

function GradeOf(p: real): Grade
{
  if p >= 88.0 then GA else if p >= 72.0 then GB else if p >= 56.0 then GC else if p >= 40.0 then GD else GF
}

function GapArticle(a: Area): seq<char>
{
  if a == AGov then "Art 68 MiCA"
  else if a == AFit then "Art 62(2)(e) MiCA"
  else if a == AControls then "Art 62(2)(c) MiCA"
  else if a == ACustody then "Art 70 MiCA"
  else if a == AComplaints then "Art 71 MiCA"
  else if a == AConflicts then "Art 72 MiCA"
  else "Art 62(2)(l) MiCA + DORA"
}

function GapRemediation(a: Area): seq<char>
{
  if a == AGov then "Appoint qualified management body"
  else if a == AFit then "Document fitness and propriety of all relevant persons"
  else if a == AControls then "Implement internal controls framework"
  else if a == ACustody then "Implement full client-asset segregation"
  else if a == AComplaints then "Define complaints-handling procedure"
  else if a == AConflicts then "Define conflicts-of-interest policy"
  else "Align ICT risk framework with DORA"
}

function GapsOf(g: Level, f: Level, ic: Level, cu: Level, ch: Level, cf: Level, ir: Level): seq<Gap>
{
  (if LScore(g) < 75 then [Gap(AGov, GapArticle(AGov), GapRemediation(AGov))] else []) +
  (if LScore(f) < 75 then [Gap(AFit, GapArticle(AFit), GapRemediation(AFit))] else []) +
  (if LScore(ic) < 75 then [Gap(AControls, GapArticle(AControls), GapRemediation(AControls))] else []) +
  (if LScore(cu) < 75 then [Gap(ACustody, GapArticle(ACustody), GapRemediation(ACustody))] else []) +
  (if LScore(ch) < 75 then [Gap(AComplaints, GapArticle(AComplaints), GapRemediation(AComplaints))] else []) +
  (if LScore(cf) < 75 then [Gap(AConflicts, GapArticle(AConflicts), GapRemediation(AConflicts))] else []) +
  (if LScore(ir) < 75 then [Gap(AIct, GapArticle(AIct), GapRemediation(AIct))] else [])
}

function FlagsOf(g: Level, f: Level, cu: Level): seq<seq<char>>
{
  (if g != LInPlace || f != LInPlace then ["GOVERNANCE_GAP"] else []) +
  (if cu != LFull then ["CUSTODY_SEGREGATION_INCOMPLETE"] else [])
}

function ChecklistTwin(): seq<seq<char>>
{
  ["Programme of operations (Art 62(2)(a))",
   "Governance arrangements (Art 62(2)(b))",
   "Internal controls description (Art 62(2)(c))",
   "Custody segregation evidence (Art 70)",
   "Complaints procedure (Art 71)",
   "Conflict of interest policy (Art 72)",
   "ICT risk framework (Art 62(2)(l))"]
}

datatype Out = Out(
  authorization_grade: Grade,
  composite_pct: real,
  dimension_scores: Scores,
  gaps: seq<Gap>,
  application_pack_checklist: seq<seq<char>>,
  notified_body: seq<char>,
  reference_version: seq<char>,
  note: seq<char>,
  compliance_flags: seq<seq<char>>
)

// Lemma layer. Read-only facts about the functions above. Nothing here changes the twin:
// no new ensures, no new datatype, and no call into a method (a lemma cannot do that).

// L1. With custody segregation full the flag list is empty or exactly the governance flag.
lemma FlagsWhenCustodyFull(g: Level, f: Level, cu: Level)
  requires cu == LFull
  ensures FlagsOf(g, f, cu) == (if g != LInPlace || f != LInPlace then ["GOVERNANCE_GAP"] else [])
{
  assert (if cu != LFull then ["CUSTODY_SEGREGATION_INCOMPLETE"] else []) == [];
}

// L2. With custody segregation incomplete one flag is certain, so the list holds one or two entries.
lemma FlagsLengthWhenCustodyIncomplete(g: Level, f: Level, cu: Level)
  requires cu != LFull
  ensures |FlagsOf(g, f, cu)| == (if g != LInPlace || f != LInPlace then 2 else 1)
{
  assert FlagsOf(g, f, cu) == (if g != LInPlace || f != LInPlace then ["GOVERNANCE_GAP"] else []) + ["CUSTODY_SEGREGATION_INCOMPLETE"];
}

// L3. A failing dimension guarantees a gap, and seven dimensions cannot yield more than seven gaps.
lemma GapsBoundedOnFailure(g: Level, f: Level, ic: Level, cu: Level, ch: Level, cf: Level, ir: Level)
  requires LScore(g) < 75
  ensures 1 <= |GapsOf(g, f, ic, cu, ch, cf, ir)| <= 7
{
  assert |GapsOf(g, f, ic, cu, ch, cf, ir)| ==
    1 + (if LScore(f) < 75 then 1 else 0) + (if LScore(ic) < 75 then 1 else 0) +
    (if LScore(cu) < 75 then 1 else 0) + (if LScore(ch) < 75 then 1 else 0) +
    (if LScore(cf) < 75 then 1 else 0) + (if LScore(ir) < 75 then 1 else 0);
}

// L4. The four tokens that score 100 are interchangeable: the composite depends on the score, not the token.
lemma TopTokensAgreeOnComposite(g: Level, f: Level, ic: Level, cu: Level, ch: Level, cf: Level, ir: Level)
  requires LScore(g) == 100
  ensures CompositePct(ScoresOf(g, f, ic, cu, ch, cf, ir)) == CompositePct(ScoresOf(LInPlace, f, ic, cu, ch, cf, ir))
{
  assert ScoresOf(g, f, ic, cu, ch, cf, ir) == Scores(100, LScore(f), LScore(ic), LScore(cu), LScore(ch), LScore(cf), LScore(ir));
}

method TwinCompute(g: Level, f: Level, ic: Level, cu: Level, ch: Level, cf: Level, ir: Level) returns (o: Out)
  // R1
  ensures o.authorization_grade == GradeOf(o.composite_pct)
  // R2
  ensures o.composite_pct == CompositePct(ScoresOf(g, f, ic, cu, ch, cf, ir))
  // R3
  ensures o.dimension_scores == ScoresOf(g, f, ic, cu, ch, cf, ir)
  // R4
  ensures o.gaps == GapsOf(g, f, ic, cu, ch, cf, ir)
  // R5
  ensures o.compliance_flags == FlagsOf(g, f, cu)
  // R6
  ensures o.application_pack_checklist == ChecklistTwin()
  // R7
  ensures o.notified_body == "Submit to home-member-state NCA per Art 59"
  // R8
  ensures o.reference_version == "2026-06"
  // R9
  ensures o.note == "DECISION-SUPPORT DRAFT. MiCA Arts 59-63 authorization. Verify current NCA requirements."
{
  var sc := ScoresOf(g, f, ic, cu, ch, cf, ir);
  var p := CompositePct(sc);
  o := Out(GradeOf(p), p, sc, GapsOf(g, f, ic, cu, ch, cf, ir), ChecklistTwin(),
           "Submit to home-member-state NCA per Art 59", "2026-06",
           "DECISION-SUPPORT DRAFT. MiCA Arts 59-63 authorization. Verify current NCA requirements.",
           FlagsOf(g, f, cu));
}

method TwinPostconditionConsumer(g: Level, f: Level, ic: Level, cu: Level, ch: Level, cf: Level, ir: Level)
{
  var o := TwinCompute(g, f, ic, cu, ch, cf, ir);
  assert o.authorization_grade == GradeOf(o.composite_pct);
  assert o.composite_pct == CompositePct(ScoresOf(g, f, ic, cu, ch, cf, ir));
  assert o.dimension_scores == ScoresOf(g, f, ic, cu, ch, cf, ir);
  assert o.gaps == GapsOf(g, f, ic, cu, ch, cf, ir);
  assert o.compliance_flags == FlagsOf(g, f, cu);
  assert o.application_pack_checklist == ChecklistTwin();
  assert o.notified_body == "Submit to home-member-state NCA per Art 59";
  assert o.reference_version == "2026-06";
  assert o.note == "DECISION-SUPPORT DRAFT. MiCA Arts 59-63 authorization. Verify current NCA requirements.";
}

method ConcreteConsumer()
{
  var a := TwinCompute(LInPlace, LInPlace, LInPlace, LInPlace, LInPlace, LInPlace, LInPlace);
  assert a.composite_pct == 100.0 && a.authorization_grade == GA;
  assert a.dimension_scores == Scores(100, 100, 100, 100, 100, 100, 100);
  assert a.compliance_flags == ["CUSTODY_SEGREGATION_INCOMPLETE"];

  var b := TwinCompute(LFull, LFull, LFull, LFull, LFull, LFull, LFull);
  assert b.composite_pct == 100.0 && b.authorization_grade == GA;
  assert b.compliance_flags == ["GOVERNANCE_GAP"];

  var c := TwinCompute(LPartial, LPartial, LPartial, LPartial, LPartial, LPartial, LPartial);
  assert c.composite_pct == 50.0 && c.authorization_grade == GD;
  assert c.dimension_scores == Scores(50, 50, 50, 50, 50, 50, 50);
  assert c.compliance_flags == ["GOVERNANCE_GAP", "CUSTODY_SEGREGATION_INCOMPLETE"];

  var d := TwinCompute(LDefined, LDefined, LDefined, LDefined, LDefined, LPartial, LNone);
  assert d.composite_pct == 79.0 && d.authorization_grade == GB;
}

// Additive raw-input layer. Everything above this line is unchanged.

datatype Raw = Raw(tag: seq<char>, text: seq<char>)

function RawUndef(): Raw
{
  Raw("undefined", "undefined")
}

function RawNull(): Raw
{
  Raw("null", "null")
}

function RawObj(): Raw
{
  Raw("object", "[object Object]")
}

function RawNum(): Raw
{
  Raw("number", "0")
}

function RawStr(s: seq<char>): Raw
{
  Raw("string", s)
}

// The kernel reads pp.inputs ?? pp, so only undefined and null select the top level.
function RawHasInputs(r: Raw): bool
{
  !(r.tag == "undefined" || r.tag == "null")
}

// Exact DIM_SCORE token classification, with the unknown token as zero.
function TokenLevel(s: seq<char>): Level
{
  if s == "in-place" then LInPlace
  else if s == "dora-aligned" then LDora
  else if s == "defined" then LDefined
  else if s == "full" then LFull
  else if s == "partial" then LPartial
  else if s == "none" then LNone
  else LOther
}

// Destructuring default none for undefined, six exact tokens, and non text values.
function RawLevel(r: Raw): Level
{
  if r.tag == "undefined" then LNone
  else if r.tag == "string" then TokenLevel(r.text)
  else LOther
}

function RawG(rawInputs: Raw, gIn: Raw, gTop: Raw): Level
{
  if RawHasInputs(rawInputs) then RawLevel(gIn) else RawLevel(gTop)
}

function RawF(rawInputs: Raw, fIn: Raw, fTop: Raw): Level
{
  if RawHasInputs(rawInputs) then RawLevel(fIn) else RawLevel(fTop)
}

function RawIC(rawInputs: Raw, icIn: Raw, icTop: Raw): Level
{
  if RawHasInputs(rawInputs) then RawLevel(icIn) else RawLevel(icTop)
}

function RawCU(rawInputs: Raw, cuIn: Raw, cuTop: Raw): Level
{
  if RawHasInputs(rawInputs) then RawLevel(cuIn) else RawLevel(cuTop)
}

function RawCH(rawInputs: Raw, chIn: Raw, chTop: Raw): Level
{
  if RawHasInputs(rawInputs) then RawLevel(chIn) else RawLevel(chTop)
}

function RawCF(rawInputs: Raw, cfIn: Raw, cfTop: Raw): Level
{
  if RawHasInputs(rawInputs) then RawLevel(cfIn) else RawLevel(cfTop)
}

function RawIR(rawInputs: Raw, irIn: Raw, irTop: Raw): Level
{
  if RawHasInputs(rawInputs) then RawLevel(irIn) else RawLevel(irTop)
}

method TwinComputeRaw(
  rawInputs: Raw,
  rawServices: Raw,
  gIn: Raw,
  fIn: Raw,
  icIn: Raw,
  cuIn: Raw,
  chIn: Raw,
  cfIn: Raw,
  irIn: Raw,
  gTop: Raw,
  fTop: Raw,
  icTop: Raw,
  cuTop: Raw,
  chTop: Raw,
  cfTop: Raw,
  irTop: Raw
) returns (o: Out)
  // SPEC R1
  ensures o.authorization_grade == GradeOf(o.composite_pct)
  // SPEC R2
  ensures o.composite_pct == CompositePct(ScoresOf(RawG(rawInputs, gIn, gTop), RawF(rawInputs, fIn, fTop), RawIC(rawInputs, icIn, icTop), RawCU(rawInputs, cuIn, cuTop), RawCH(rawInputs, chIn, chTop), RawCF(rawInputs, cfIn, cfTop), RawIR(rawInputs, irIn, irTop)))
  // SPEC R3
  ensures o.dimension_scores == ScoresOf(RawG(rawInputs, gIn, gTop), RawF(rawInputs, fIn, fTop), RawIC(rawInputs, icIn, icTop), RawCU(rawInputs, cuIn, cuTop), RawCH(rawInputs, chIn, chTop), RawCF(rawInputs, cfIn, cfTop), RawIR(rawInputs, irIn, irTop))
  // SPEC R4
  ensures o.gaps == GapsOf(RawG(rawInputs, gIn, gTop), RawF(rawInputs, fIn, fTop), RawIC(rawInputs, icIn, icTop), RawCU(rawInputs, cuIn, cuTop), RawCH(rawInputs, chIn, chTop), RawCF(rawInputs, cfIn, cfTop), RawIR(rawInputs, irIn, irTop))
  // SPEC R5
  ensures o.compliance_flags == FlagsOf(RawG(rawInputs, gIn, gTop), RawF(rawInputs, fIn, fTop), RawCU(rawInputs, cuIn, cuTop))
  // SPEC R6
  ensures o.application_pack_checklist == ChecklistTwin()
  // SPEC R7
  ensures o.notified_body == "Submit to home-member-state NCA per Art 59"
  // SPEC R8
  ensures o.reference_version == "2026-06"
  // SPEC R9
  ensures o.note == "DECISION-SUPPORT DRAFT. MiCA Arts 59-63 authorization. Verify current NCA requirements."
  // SPEC R10
  ensures o.compliance_flags == (if RawG(rawInputs, gIn, gTop) != LInPlace || RawF(rawInputs, fIn, fTop) != LInPlace then ["GOVERNANCE_GAP"] else []) + (if RawCU(rawInputs, cuIn, cuTop) != LFull then ["CUSTODY_SEGREGATION_INCOMPLETE"] else [])
{
  o := TwinCompute(
    RawG(rawInputs, gIn, gTop),
    RawF(rawInputs, fIn, fTop),
    RawIC(rawInputs, icIn, icTop),
    RawCU(rawInputs, cuIn, cuTop),
    RawCH(rawInputs, chIn, chTop),
    RawCF(rawInputs, cfIn, cfTop),
    RawIR(rawInputs, irIn, irTop)
  );
}

method RawPostconditionConsumer(
  rawInputs: Raw,
  rawServices: Raw,
  gIn: Raw,
  fIn: Raw,
  icIn: Raw,
  cuIn: Raw,
  chIn: Raw,
  cfIn: Raw,
  irIn: Raw,
  gTop: Raw,
  fTop: Raw,
  icTop: Raw,
  cuTop: Raw,
  chTop: Raw,
  cfTop: Raw,
  irTop: Raw
)
{
  var o := TwinComputeRaw(rawInputs, rawServices, gIn, fIn, icIn, cuIn, chIn, cfIn, irIn, gTop, fTop, icTop, cuTop, chTop, cfTop, irTop);
  assert o.authorization_grade == GradeOf(o.composite_pct);
  assert o.composite_pct == CompositePct(ScoresOf(RawG(rawInputs, gIn, gTop), RawF(rawInputs, fIn, fTop), RawIC(rawInputs, icIn, icTop), RawCU(rawInputs, cuIn, cuTop), RawCH(rawInputs, chIn, chTop), RawCF(rawInputs, cfIn, cfTop), RawIR(rawInputs, irIn, irTop)));
  assert o.dimension_scores == ScoresOf(RawG(rawInputs, gIn, gTop), RawF(rawInputs, fIn, fTop), RawIC(rawInputs, icIn, icTop), RawCU(rawInputs, cuIn, cuTop), RawCH(rawInputs, chIn, chTop), RawCF(rawInputs, cfIn, cfTop), RawIR(rawInputs, irIn, irTop));
  assert o.gaps == GapsOf(RawG(rawInputs, gIn, gTop), RawF(rawInputs, fIn, fTop), RawIC(rawInputs, icIn, icTop), RawCU(rawInputs, cuIn, cuTop), RawCH(rawInputs, chIn, chTop), RawCF(rawInputs, cfIn, cfTop), RawIR(rawInputs, irIn, irTop));
  assert o.compliance_flags == FlagsOf(RawG(rawInputs, gIn, gTop), RawF(rawInputs, fIn, fTop), RawCU(rawInputs, cuIn, cuTop));
  assert o.application_pack_checklist == ChecklistTwin();
  assert o.notified_body == "Submit to home-member-state NCA per Art 59";
  assert o.reference_version == "2026-06";
  assert o.note == "DECISION-SUPPORT DRAFT. MiCA Arts 59-63 authorization. Verify current NCA requirements.";
  assert o.compliance_flags == (if RawG(rawInputs, gIn, gTop) != LInPlace || RawF(rawInputs, fIn, fTop) != LInPlace then ["GOVERNANCE_GAP"] else []) + (if RawCU(rawInputs, cuIn, cuTop) != LFull then ["CUSTODY_SEGREGATION_INCOMPLETE"] else []);
}

method ConcreteRawConsumer()
{
  // Every dimension omitted, with pp.inputs itself omitted.
  var a := TwinComputeRaw(RawUndef(), RawUndef(),
    RawUndef(), RawUndef(), RawUndef(), RawUndef(), RawUndef(), RawUndef(), RawUndef(),
    RawUndef(), RawUndef(), RawUndef(), RawUndef(), RawUndef(), RawUndef(), RawUndef());
  assert a.composite_pct == 0.0 && a.authorization_grade == GF;
  assert a.dimension_scores == Scores(0, 0, 0, 0, 0, 0, 0);
  assert a.gaps == GapsOf(LNone, LNone, LNone, LNone, LNone, LNone, LNone);
  assert a.compliance_flags == ["GOVERNANCE_GAP", "CUSTODY_SEGREGATION_INCOMPLETE"];

  // All six exact tokens read from pp.inputs, top level ignored.
  var b := TwinComputeRaw(RawObj(), RawUndef(),
    RawStr("in-place"), RawStr("in-place"), RawStr("in-place"), RawStr("in-place"), RawStr("in-place"), RawStr("in-place"), RawStr("in-place"),
    RawUndef(), RawUndef(), RawUndef(), RawUndef(), RawUndef(), RawUndef(), RawUndef());
  assert b.composite_pct == 100.0 && b.authorization_grade == GA;
  assert b.dimension_scores == Scores(100, 100, 100, 100, 100, 100, 100);
  assert b.gaps == [];
  assert b.compliance_flags == ["CUSTODY_SEGREGATION_INCOMPLETE"];

  // pp.inputs is null, so the top level is used.
  var c := TwinComputeRaw(RawNull(), RawUndef(),
    RawUndef(), RawUndef(), RawUndef(), RawUndef(), RawUndef(), RawUndef(), RawUndef(),
    RawStr("full"), RawStr("full"), RawStr("full"), RawStr("full"), RawStr("full"), RawStr("full"), RawStr("full"));
  assert c.composite_pct == 100.0 && c.authorization_grade == GA;
  assert c.dimension_scores == Scores(100, 100, 100, 100, 100, 100, 100);
  assert c.gaps == [];
  assert c.compliance_flags == ["GOVERNANCE_GAP"];

  // Five defined, one partial, one none, from pp.inputs.
  var d := TwinComputeRaw(RawObj(), RawUndef(),
    RawStr("defined"), RawStr("defined"), RawStr("defined"), RawStr("defined"), RawStr("defined"), RawStr("partial"), RawStr("none"),
    RawUndef(), RawUndef(), RawUndef(), RawUndef(), RawUndef(), RawUndef(), RawUndef());
  assert d.composite_pct == 79.0 && d.authorization_grade == GB;
  assert d.dimension_scores == Scores(100, 100, 100, 100, 100, 50, 0);
  assert d.gaps == GapsOf(LDefined, LDefined, LDefined, LDefined, LDefined, LPartial, LNone);

  // Number, unknown token and null all score zero; dora-aligned and defined score one hundred.
  var e := TwinComputeRaw(RawObj(), RawUndef(),
    RawNum(), RawStr("unknown"), RawNull(), RawStr("in-place"), RawStr("dora-aligned"), RawStr("defined"), RawStr("partial"),
    RawStr("full"), RawStr("full"), RawStr("full"), RawStr("full"), RawStr("full"), RawStr("full"), RawStr("full"));
  assert e.composite_pct == 50.0 && e.authorization_grade == GD;
  assert e.dimension_scores == Scores(0, 0, 0, 100, 100, 100, 50);
  assert e.gaps == GapsOf(LOther, LOther, LOther, LInPlace, LDora, LDefined, LPartial);
  assert e.compliance_flags == ["GOVERNANCE_GAP", "CUSTODY_SEGREGATION_INCOMPLETE"];
}
