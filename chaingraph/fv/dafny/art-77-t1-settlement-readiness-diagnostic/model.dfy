// Target: art-77-t1-settlement-readiness-diagnostic
// Dafny Dafny new-kernel batch, model-written, text-only (2026-12-11).
//
// Model of compute(pp)'s output_payload over exact values. Money and rates are
// real (here: every score is a percentage, so 0.0, 25.0, 50.0, 75.0 or 100.0,
// and overall is an exact tenth). Text is seq<char>. There are no float types.
// No assume, no axiom, no verify false, no extern.
//
// INPUT DOMAIN. Each of the seven dimension inputs arrives as RawVal: a JSON
// type tag plus the string text. A string is classified by exact token, any
// other value (including a non-string) takes the kernel table default 0. That
// is conversion of JSON into the input type, not a decision. The table lookup,
// the score, the letter grade, the weighted overall, both deadline statuses,
// the gap checklist, the primary route and the secondary list are all decided
// in the functions below and assembled by TwinComputeFull.

datatype RawVal = RawVal(tag: seq<char>, text: seq<char>)
datatype Token = TokTimingStrong | TokTimingWeak | TokTimingOther | TokSsiStrong | TokSsiWeak | TokSsiOther
               | TokMatchStrong | TokMatchWeak | TokMatchOther | TokFundStrong | TokFundWeak | TokFundOther
               | TokPenStrong | TokPenWeak | TokPenOther | TokPartialStrong | TokPartialWeak
               | TokSsiNone

// The four tokens the gap and route logic compares against, plus partial.
datatype Dim = DSameDay | DManual | DGolden | DAuto | DLive | DYes | DPartial | DOther

datatype Grade = GA | GB | GC | GD | GF

datatype Scores = Scores(timing: real, ssi: real, matching: real, funding: real,
                         corp_actions: real, penalty: real, partial: real)

datatype Grades = Grades(timing: Grade, ssi: Grade, matching: Grade, funding: Grade,
                         corp_actions: Grade, penalty: Grade, partial: Grade)

datatype GapFlag = GAlloc | GSsi | GMatch | GPenalty | GPartial

datatype Gap = Gap(flag: GapFlag, gap: seq<char>, priority: seq<char>, deadline: seq<char>, chain: seq<char>)

datatype Out = Out(
  raw_timing: int, raw_ssi: int, raw_matching: int, raw_funding: int,
  raw_corp: int, raw_penalty: int, raw_partial: int,
  scores: Scores,
  grades: Grades,
  overall: real,
  readiness_grade: Grade,
  alloc_status: seq<char>,
  t1_status: seq<char>,
  gaps: seq<Gap>,
  primary: seq<char>,
  secondary: seq<seq<char>>,
  firm_type: seq<char>,
  jurisdictions: seq<seq<char>>,
  dual_date_note: seq<char>,
  note: seq<char>
)

// Pinned constants, copied verbatim from the kernel.
const DUAL_DATE_NOTE: seq<char> := "Allocation/confirmation timing rules binding DEC 2026 · T+1 go-live 11 OCT 2027 — verify current (CSDR Refit/RTS still finalising)"
const NOTE: seq<char> := "DECISION-SUPPORT DRAFT — not a regulatory assessment. Verify all deadlines and requirements against ESMA CSDR SDR RTS (13 Oct 2025) and current CSDR Refit final text. UK-AST and Swiss SSPTC coordination to be confirmed. CSDR Refit mandatory buy-in reform: verify adoption ~Q1 2026."
const ALLOC_DATE: seq<char> := "Dec 2026"
const ALLOC_RULE: seq<char> := "23:00 CET trade-date allocation/confirmation + machine-readable formats"
const ALLOC_SOURCE: seq<char> := "ESMA CSDR SDR RTS (13 Oct 2025, ESMA74-2119945926-3430)"
const T1_DATE: seq<char> := "11 Oct 2027"
const T1_RULE: seq<char> := "Coordinated EU/UK/CH T+1 securities-settlement cycle"
const T1_SOURCE: seq<char> := "CSDR amending text OJ 14 Oct 2025; UK-AST; Swiss SSPTC"
const R_ALLOC: seq<char> := "sd-alloc-affirm"
const R_SSI: seq<char> := "sd-ssi-hygiene"
const R_FAILS: seq<char> := "sd-failpredict"
const R_PENALTY: seq<char> := "sd-penalty"
const R_AUDIT: seq<char> := "sd-audit-pack"

// Raw token classification. Exact string match, else the table default (0).
function tokenOf(r: RawVal): Token
{
  if r.tag != "string" then TokTimingWeak
  else if r.text == "same-day-automated" then TokTimingStrong
  else if r.text == "partial" then TokTimingOther
  else if r.text == "T+1-manual" then TokTimingWeak
  else TokTimingWeak
}

function ssiTokenOf(r: RawVal): Token
{
  // The kernel destructuring default for ssi_automation is "manual"; an
  // undefined input therefore means manual, while every other non-string is
  // an unknown value and is not manual.
  if r.tag == "undefined" then TokSsiWeak
  else if r.tag != "string" then TokSsiNone
  else if r.text == "golden-source" then TokSsiStrong
  else if r.text == "partial" then TokSsiOther
  else if r.text == "manual" then TokSsiWeak
  else TokSsiNone
}

function matchTokenOf(r: RawVal): Token
{
  if r.tag != "string" then TokMatchWeak
  else if r.text == "auto" then TokMatchStrong
  else if r.text == "partial" then TokMatchOther
  else TokMatchWeak
}

function fundTokenOf(r: RawVal): Token
{
  if r.tag != "string" then TokFundWeak
  else if r.text == "ready" then TokFundStrong
  else if r.text == "partial" then TokFundOther
  else TokFundWeak
}

function penaltyTokenOf(r: RawVal): Token
{
  if r.tag != "string" then TokPenWeak
  else if r.text == "live" then TokPenStrong
  else if r.text == "partial" then TokPenOther
  else TokPenWeak
}

function partialTokenOf(r: RawVal): Token
{
  if r.tag != "string" then TokPartialWeak
  else if r.text == "yes" then TokPartialStrong
  else TokPartialWeak
}

// Raw 0/2/4 points per dimension, the kernel pick(S, v).
function rawTiming(t: Token): int
{
  if t == TokTimingStrong then 4 else if t == TokTimingOther then 2 else 0
}
function rawSsi(t: Token): int
{
  if t == TokSsiStrong then 4 else if t == TokSsiOther then 2 else 0
}
function rawMatch(t: Token): int
{
  if t == TokMatchStrong then 4 else if t == TokMatchOther then 2 else 0
}
function rawFund(t: Token): int
{
  if t == TokFundStrong then 4 else if t == TokFundOther then 2 else 0
}
function rawPenalty(t: Token): int
{
  if t == TokPenStrong then 4 else if t == TokPenOther then 2 else 0
}
function rawPartial(t: Token): int
{
  if t == TokPartialStrong then 4 else 0
}

// Score = raw / 4 * 100 over exact reals. Every value is exact.
function scoreOf(n: int): real
{
  (n as real) * 25.0
}

// The kernel letter ladder applied to a percentage.
function letterFor(x: real): Grade
{
  if x >= 85.0 then GA else if x >= 70.0 then GB else if x >= 55.0 then GC else if x >= 40.0 then GD else GF
}

function gradeText(g: Grade): seq<char>
{
  if g == GA then "A" else if g == GB then "B" else if g == GC then "C" else if g == GD then "D" else "F"
}

function scoresOf(rt: int, rs: int, rm: int, rf: int, rc: int, rp: int, rq: int): Scores
{
  Scores(scoreOf(rt), scoreOf(rs), scoreOf(rm), scoreOf(rf), scoreOf(rc), scoreOf(rp), scoreOf(rq))
}

function gradesOf(s: Scores): Grades
{
  Grades(letterFor(s.timing), letterFor(s.ssi), letterFor(s.matching), letterFor(s.funding),
         letterFor(s.corp_actions), letterFor(s.penalty), letterFor(s.partial))
}

// Weighted overall over exact reals, partial excluded. The weights sum to 1.
function overallOf(s: Scores): real
{
  0.25 * s.timing + 0.25 * s.ssi + 0.15 * s.matching + 0.15 * s.funding
  + 0.10 * s.corp_actions + 0.10 * s.penalty
}

function allocStatusOf(t: Dim): seq<char>
{
  if t == DSameDay then "READY" else "NOT_READY"
}

function t1StatusOf(overall: real): seq<char>
{
  if overall >= 70.0 then "ON_TRACK" else if overall >= 40.0 then "PARTIAL" else "AT_RISK"
}

// The fixed chain route for a gap flag.
function chainOf(f: GapFlag): seq<char>
{
  if f == GAlloc then R_ALLOC
  else if f == GSsi then R_SSI
  else if f == GMatch then R_FAILS
  else if f == GPenalty then R_PENALTY
  else R_AUDIT
}

function gapTextOf(f: GapFlag): seq<char>
{
  if f == GAlloc then "Same-day automated allocation/confirmation"
  else if f == GSsi then "SSI golden-source automation (~30% of fails)"
  else if f == GMatch then "Automated matching / STP"
  else if f == GPenalty then "Live CSDR penalty monitoring"
  else "Auto-partial settlement capability"
}

function priorityOf(f: GapFlag): seq<char>
{
  if f == GAlloc then "CRITICAL"
  else if f == GSsi || f == GMatch then "HIGH"
  else "MEDIUM"
}

function gapDeadlineOf(f: GapFlag): seq<char>
{
  if f == GAlloc then "Dec 2026"
  else if f == GPenalty then "NOW (penalties live since Feb 2022)"
  else if f == GPartial then "11 Oct 2027 (CSDR Refit)"
  else "11 Oct 2027"
}

function gapOf(f: GapFlag): Gap
{
  Gap(f, gapTextOf(f), priorityOf(f), gapDeadlineOf(f), chainOf(f))
}

// Gap membership, in kernel push order. Each dimension is absent only when it
// holds its strongest token.
function gapFlagsOf(t: Dim, s: Dim, m: Dim, p: Dim, q: Dim): seq<GapFlag>
{
  (if t != DSameDay then [GAlloc] else [])
  + (if s != DGolden then [GSsi] else [])
  + (if m != DAuto then [GMatch] else [])
  + (if p != DLive then [GPenalty] else [])
  + (if q != DYes then [GPartial] else [])
}

function gapsOf(flags: seq<GapFlag>): seq<Gap>
  decreases flags
{
  if flags == [] then []
  else [gapOf(flags[0])] + gapsOf(flags[1..])
}

function primaryOf(t: Dim, s: Dim, p: Dim): seq<char>
{
  if t != DSameDay then R_ALLOC
  else if s == DManual then R_SSI
  else if p != DLive then R_PENALTY
  else R_AUDIT
}

function dropOne(xs: seq<seq<char>>, v: seq<char>): seq<seq<char>>
  decreases xs
{
  if xs == [] then []
  else (if xs[0] == v then [] else [xs[0]]) + dropOne(xs[1..], v)
}

// The kernel's [ssi, fails, penalty, audit].filter(r => r !== primary).
function secondaryOf(primary: seq<char>): seq<seq<char>>
{
  dropOne([R_SSI, R_FAILS, R_PENALTY, R_AUDIT], primary)
}

// ---- lemmas ----

lemma AllocStatusTeeth(t: Dim)
  ensures t != DSameDay <==> allocStatusOf(t) == "NOT_READY"
  ensures t == DSameDay <==> allocStatusOf(t) == "READY"
{
}

lemma T1StatusTeeth(o: real)
  ensures t1StatusOf(o) == "ON_TRACK" ==> o >= 70.0
  ensures o >= 70.0 ==> t1StatusOf(o) == "ON_TRACK"
  ensures t1StatusOf(o) == "PARTIAL" ==> 40.0 <= o < 70.0
  ensures t1StatusOf(o) == "AT_RISK" ==> o < 40.0
{
}

lemma GradeMonotone(x: real, y: real)
  requires x <= y
  ensures gradeText(letterFor(x)) == "A" ==> gradeText(letterFor(y)) == "A"
{
}

lemma GapsIff(t: Dim, s: Dim, m: Dim, p: Dim, q: Dim)
  ensures t != DSameDay ==> GAlloc in gapFlagsOf(t, s, m, p, q)
  ensures s != DGolden ==> GSsi in gapFlagsOf(t, s, m, p, q)
  ensures q == DYes ==> GPartial !in gapFlagsOf(t, s, m, p, q)
{
}

lemma AllStrongNoGaps()
  ensures gapFlagsOf(DSameDay, DGolden, DAuto, DLive, DYes) == []
  ensures gapsOf([]) == []
{
}

lemma PrimaryTeeth(t: Dim, s: Dim, p: Dim)
  ensures t != DSameDay ==> primaryOf(t, s, p) == R_ALLOC
  ensures t == DSameDay && s == DManual ==> primaryOf(t, s, p) == R_SSI
  ensures t == DSameDay && s != DManual && p != DLive ==> primaryOf(t, s, p) == R_PENALTY
  ensures t == DSameDay && s != DManual && p == DLive ==> primaryOf(t, s, p) == R_AUDIT
{
}

lemma DropOneHead(xs: seq<seq<char>>, v: seq<char>)
  requires xs != []
  ensures dropOne(xs, v) == (if xs[0] == v then [] else [xs[0]]) + dropOne(xs[1..], v)
{
}

lemma SecondaryTeeth(primary: seq<char>)
  requires primary == R_SSI || primary == R_FAILS || primary == R_PENALTY || primary == R_AUDIT
  ensures |secondaryOf(primary)| >= 3
{
  DropOneHead([R_SSI, R_FAILS, R_PENALTY, R_AUDIT], primary);
  DropOneHead([R_FAILS, R_PENALTY, R_AUDIT], primary);
  DropOneHead([R_PENALTY, R_AUDIT], primary);
  DropOneHead([R_AUDIT], primary);
}

lemma OverallBounds(s: Scores)
  requires 0.0 <= s.timing <= 100.0 && 0.0 <= s.ssi <= 100.0 && 0.0 <= s.matching <= 100.0
        && 0.0 <= s.funding <= 100.0 && 0.0 <= s.corp_actions <= 100.0 && 0.0 <= s.penalty <= 100.0
  ensures 0.0 <= overallOf(s) <= 100.0
{
}

lemma ScoresExact(rt: int, rs: int, rm: int, rf: int, rc: int, rp: int, rq: int)
  requires rt == 4 && rs == 4 && rm == 4 && rf == 4 && rc == 4 && rp == 4
  ensures overallOf(scoresOf(rt, rs, rm, rf, rc, rp, rq)) == 100.0
  ensures overallOf(scoresOf(0, 0, 0, 0, 0, 0, rq)) == 0.0
{
}

// ---- decision layer: TwinCompute takes decided values ----

method TwinCompute(
  rt: int, rs: int, rm: int, rf: int, rc: int, rp: int, rq: int,
  scores_in: Scores, grades_in: Grades, overall_in: real, readiness_in: Grade,
  alloc_in: seq<char>, t1_in: seq<char>, gaps_in: seq<Gap>,
  primary_in: seq<char>, secondary_in: seq<seq<char>>,
  tokT: Dim, tokS: Dim, tokM: Dim, tokP: Dim, tokQ: Dim,
  firm_type_in: seq<char>, jurisdictions_in: seq<seq<char>>
) returns (o: Out)
  requires scores_in == scoresOf(rt, rs, rm, rf, rc, rp, rq)
  requires grades_in == gradesOf(scores_in)
  requires overall_in == overallOf(scores_in)
  requires readiness_in == letterFor(overall_in)
  requires alloc_in == allocStatusOf(tokT)
  requires t1_in == t1StatusOf(overall_in)
  requires gaps_in == gapsOf(gapFlagsOf(tokT, tokS, tokM, tokP, tokQ))
  requires primary_in == primaryOf(tokT, tokS, tokP)
  requires secondary_in == secondaryOf(primary_in)
  // SPEC S1
  ensures o.raw_timing == rt && o.raw_ssi == rs && o.raw_matching == rm && o.raw_funding == rf
       && o.raw_corp == rc && o.raw_penalty == rp && o.raw_partial == rq
  // SPEC S2
  ensures o.scores == scores_in
  // SPEC S3
  ensures o.grades == grades_in
  // SPEC S4
  ensures o.overall == overall_in
  // SPEC S5
  ensures o.readiness_grade == readiness_in
  // SPEC S6
  ensures o.alloc_status == alloc_in
  // SPEC S7
  ensures o.t1_status == t1_in
  // SPEC S8
  ensures o.gaps == gaps_in
  // SPEC S9
  ensures o.primary == primary_in
  // SPEC S10
  ensures o.secondary == secondary_in
  // SPEC S11
  ensures (o.primary == R_ALLOC) == (tokT != DSameDay)
  // SPEC S12
  ensures o.grades.partial == letterFor(scores_in.partial)
  // SPEC S13
  ensures o.firm_type == firm_type_in && o.jurisdictions == jurisdictions_in
{
  o := Out(rt, rs, rm, rf, rc, rp, rq, scores_in, grades_in, overall_in, readiness_in,
           alloc_in, t1_in, gaps_in, primary_in, secondary_in,
           firm_type_in, jurisdictions_in, DUAL_DATE_NOTE, NOTE);
}

// ---- raw layer: TwinComputeFull takes the raw inputs and decides ----

function dimOfTiming(t: Token): Dim
{
  if t == TokTimingStrong then DSameDay else if t == TokTimingWeak then DManual else DOther
}
function dimOfSsi(t: Token): Dim
{
  if t == TokSsiStrong then DGolden else if t == TokSsiWeak then DManual else DOther
}
function dimOfMatch(t: Token): Dim
{
  if t == TokMatchStrong then DAuto else DOther
}
function dimOfPenalty(t: Token): Dim
{
  if t == TokPenStrong then DLive else DOther
}
function dimOfPartial(t: Token): Dim
{
  if t == TokPartialStrong then DYes else DOther
}

method TwinComputeFull(
  rTiming: RawVal, rSsi: RawVal, rMatch: RawVal, rFund: RawVal,
  rCorp: RawVal, rPenalty: RawVal, rPartial: RawVal,
  firm_type_in: seq<char>, jurisdictions_in: seq<seq<char>>
) returns (o: Out)
  // SPEC S1
  ensures o.raw_timing == rawTiming(tokenOf(rTiming))
  ensures o.raw_ssi == rawSsi(ssiTokenOf(rSsi))
  ensures o.raw_matching == rawMatch(matchTokenOf(rMatch))
  ensures o.raw_funding == rawFund(fundTokenOf(rFund))
  ensures o.raw_corp == rawFund(fundTokenOf(rCorp))
  ensures o.raw_penalty == rawPenalty(penaltyTokenOf(rPenalty))
  ensures o.raw_partial == rawPartial(partialTokenOf(rPartial))
  // SPEC S2
  ensures o.scores == scoresOf(o.raw_timing, o.raw_ssi, o.raw_matching, o.raw_funding, o.raw_corp, o.raw_penalty, o.raw_partial)
  // SPEC S3
  ensures o.grades == gradesOf(o.scores)
  // SPEC S4
  ensures o.overall == overallOf(o.scores)
  // SPEC S5
  ensures o.readiness_grade == letterFor(o.overall)
  // SPEC S6
  ensures o.alloc_status == allocStatusOf(dimOfTiming(tokenOf(rTiming)))
  // SPEC S7
  ensures o.t1_status == t1StatusOf(o.overall)
  // SPEC S8
  ensures o.gaps == gapsOf(gapFlagsOf(dimOfTiming(tokenOf(rTiming)), dimOfSsi(ssiTokenOf(rSsi)),
                                      dimOfMatch(matchTokenOf(rMatch)), dimOfPenalty(penaltyTokenOf(rPenalty)),
                                      dimOfPartial(partialTokenOf(rPartial))))
  // SPEC S9
  ensures o.primary == primaryOf(dimOfTiming(tokenOf(rTiming)), dimOfSsi(ssiTokenOf(rSsi)), dimOfPenalty(penaltyTokenOf(rPenalty)))
  // SPEC S10
  ensures o.secondary == secondaryOf(o.primary)
  // SPEC S11
  ensures (o.primary == R_ALLOC) == (dimOfTiming(tokenOf(rTiming)) != DSameDay)
  // SPEC S12
  ensures o.grades.partial == letterFor(o.scores.partial)
  // SPEC S13
  ensures o.firm_type == firm_type_in && o.jurisdictions == jurisdictions_in
{
  var tT := tokenOf(rTiming);
  var tS := ssiTokenOf(rSsi);
  var tM := matchTokenOf(rMatch);
  var tF := fundTokenOf(rFund);
  var tC := fundTokenOf(rCorp);
  var tP := penaltyTokenOf(rPenalty);
  var tQ := partialTokenOf(rPartial);

  var rt := rawTiming(tT);
  var rs := rawSsi(tS);
  var rm := rawMatch(tM);
  var rf := rawFund(tF);
  var rc := rawFund(tC);
  var rp := rawPenalty(tP);
  var rq := rawPartial(tQ);

  var sc := scoresOf(rt, rs, rm, rf, rc, rp, rq);
  var gr := gradesOf(sc);
  var ov := overallOf(sc);
  var rd := letterFor(ov);

  var dT := dimOfTiming(tT);
  var dS := dimOfSsi(tS);
  var dM := dimOfMatch(tM);
  var dP := dimOfPenalty(tP);
  var dQ := dimOfPartial(tQ);

  var al := allocStatusOf(dT);
  var t1 := t1StatusOf(ov);
  var gl := gapsOf(gapFlagsOf(dT, dS, dM, dP, dQ));
  var pr := primaryOf(dT, dS, dP);
  var se := secondaryOf(pr);

  o := TwinCompute(rt, rs, rm, rf, rc, rp, rq, sc, gr, ov, rd, al, t1, gl, pr, se,
                   dT, dS, dM, dP, dQ, firm_type_in, jurisdictions_in);
}

// ---- witness: at most six assertions, all on short literals ----

method TwinWitness()
{
  var e := RawVal("undefined", "undefined");
  var a := TwinComputeFull(e, e, e, e, e, e, e, "buy-side", ["EU"]);
  assert a.readiness_grade == GF;
  assert a.primary == R_ALLOC;

  var g := RawVal("string", "golden-source");
  var y := RawVal("string", "yes");
  var ready := RawVal("string", "ready");
  var auto := RawVal("string", "auto");
  var live := RawVal("string", "live");
  var sd := RawVal("string", "same-day-automated");
  var b := TwinComputeFull(sd, g, auto, ready, ready, live, y, "buy-side", ["EU"]);
  assert b.primary == R_AUDIT;
  assert b.readiness_grade == GA;
  assert b.overall == overallOf(scoresOf(4, 4, 4, 4, 4, 4, 4));
}

// ===========================================================================
// PART 581: RAW STRING AND ARRAY LAYER. Everything below this banner is
// additive. Nothing above it changed, not one byte and not one line order.
//
// The old entry point TwinComputeFull receives firm_type and jurisdictions as
// already defaulted values, so the driver had to make three kernel decisions
// before the model could run. The kernel destructures pp with defaults that
// fire on undefined and on nothing else. The driver replaced a non-string
// firm_type with "buy-side", a non-array jurisdictions with ["EU"], and a
// non-string jurisdiction entry with the empty string. Those are decisions and
// not conversions, so they move here. The driver now reports only the raw
// observations, and this layer applies the kernel rules.
// ===========================================================================

// firm_type crosses as (isUndefined, isString, text). The default fires only
// on undefined. A string carries its text. Every other value, including null,
// carries no string text and is reported as the empty string, never as the
// default.
function firmTypeOf(isUndefined: bool, isString: bool, text: seq<char>): seq<char>
{
  if isUndefined then "buy-side" else if isString then text else ""
}

// One jurisdiction entry crosses as (isString, text). A non-string entry is
// reported as the empty string by this function, not by the driver.
function jurElemOf(isString: bool, text: seq<char>): seq<char>
{
  if isString then text else ""
}

// Apply the per-entry rule to a whole array, preserving order.
function jurElemsOf(isStrs: seq<bool>, texts: seq<seq<char>>): seq<seq<char>>
  requires |isStrs| == |texts|
  decreases |isStrs|
{
  if |isStrs| == 0 then []
  else [jurElemOf(isStrs[0], texts[0])] + jurElemsOf(isStrs[1..], texts[1..])
}

// jurisdictions crosses as (isUndefined, isArray, per-entry flags and texts).
// ["EU"] is produced only when the key is undefined. A defined non-array has
// no entries and is reported as the empty list, not as ["EU"].
function jurisdictionsOf(
  isUndefined: bool,
  isArray: bool,
  isStrs: seq<bool>,
  texts: seq<seq<char>>
): seq<seq<char>>
  requires |isStrs| == |texts|
{
  if isUndefined then ["EU"] else if isArray then jurElemsOf(isStrs, texts) else []
}

method TwinComputeRaw(
  rTiming: RawVal, rSsi: RawVal, rMatch: RawVal, rFund: RawVal,
  rCorp: RawVal, rPenalty: RawVal, rPartial: RawVal,
  firmTypeIsUndefined: bool, firmTypeIsString: bool, firmTypeText: seq<char>,
  jurisIsUndefined: bool, jurisIsArray: bool,
  jurisElemIsStr: seq<bool>, jurisElemText: seq<seq<char>>
) returns (o: Out)
  requires |jurisElemIsStr| == |jurisElemText|
  // SPEC R1
  ensures o.firm_type == firmTypeOf(firmTypeIsUndefined, firmTypeIsString, firmTypeText)
  // SPEC R2
  ensures o.jurisdictions == jurisdictionsOf(jurisIsUndefined, jurisIsArray, jurisElemIsStr, jurisElemText)
  // SPEC R3
  ensures firmTypeIsUndefined ==> o.firm_type == "buy-side"
  // SPEC R4
  ensures !firmTypeIsUndefined && !firmTypeIsString ==> o.firm_type == ""
  // SPEC R5
  ensures jurisIsUndefined ==> o.jurisdictions == ["EU"]
  // SPEC R6
  ensures !jurisIsUndefined && !jurisIsArray ==> o.jurisdictions == []
  // SPEC R7
  ensures o.scores == scoresOf(o.raw_timing, o.raw_ssi, o.raw_matching, o.raw_funding, o.raw_corp, o.raw_penalty, o.raw_partial)
  // SPEC R8
  ensures o.overall == overallOf(o.scores)
{
  var ft := firmTypeOf(firmTypeIsUndefined, firmTypeIsString, firmTypeText);
  var js := jurisdictionsOf(jurisIsUndefined, jurisIsArray, jurisElemIsStr, jurisElemText);
  o := TwinComputeFull(rTiming, rSsi, rMatch, rFund, rCorp, rPenalty, rPartial, ft, js);
}

// L1: the firm_type default fires on undefined only. A null or other wrong
// type reaches the model with isString false and is reported as the empty
// string, never as "buy-side".
lemma FirmTypeDefaultTeeth()
  ensures firmTypeOf(true, false, "ignored") == "buy-side"
  ensures firmTypeOf(false, true, "sell-side") == "sell-side"
  ensures firmTypeOf(false, false, "null") == ""
{
}

// L2: the jurisdictions default fires on undefined only, the array case keeps
// order and maps non-string entries to the empty string, and a defined
// non-array is the empty list.
lemma JurisdictionsDefaultTeeth()
  ensures jurisdictionsOf(true, false, [], []) == ["EU"]
  ensures jurisdictionsOf(false, false, [], []) == []
  ensures jurisdictionsOf(false, true, [true, false], ["EU", "UK"]) == ["EU", ""]
{
}

// Contract consumer: every R clause is asserted on arbitrary inputs, so a
// weakened postcondition is reported as a failed assertion rather than a pass.
method RawSpecConsumer(
  rTiming: RawVal, rSsi: RawVal, rMatch: RawVal, rFund: RawVal,
  rCorp: RawVal, rPenalty: RawVal, rPartial: RawVal,
  firmTypeIsUndefined: bool, firmTypeIsString: bool, firmTypeText: seq<char>,
  jurisIsUndefined: bool, jurisIsArray: bool,
  jurisElemIsStr: seq<bool>, jurisElemText: seq<seq<char>>
)
  requires |jurisElemIsStr| == |jurisElemText|
{
  var o := TwinComputeRaw(rTiming, rSsi, rMatch, rFund, rCorp, rPenalty, rPartial,
    firmTypeIsUndefined, firmTypeIsString, firmTypeText,
    jurisIsUndefined, jurisIsArray, jurisElemIsStr, jurisElemText);
  assert o.firm_type == firmTypeOf(firmTypeIsUndefined, firmTypeIsString, firmTypeText);
  assert o.jurisdictions == jurisdictionsOf(jurisIsUndefined, jurisIsArray, jurisElemIsStr, jurisElemText);
  assert firmTypeIsUndefined ==> o.firm_type == "buy-side";
  assert !firmTypeIsUndefined && !firmTypeIsString ==> o.firm_type == "";
  assert jurisIsUndefined ==> o.jurisdictions == ["EU"];
  assert !jurisIsUndefined && !jurisIsArray ==> o.jurisdictions == [];
  assert o.scores == scoresOf(o.raw_timing, o.raw_ssi, o.raw_matching, o.raw_funding, o.raw_corp, o.raw_penalty, o.raw_partial);
  assert o.overall == overallOf(o.scores);
}

// Concrete witness. The three cases are the undefined defaults, the defined
// wrong types that must not be defaulted, and the string and array pass through
// with a non-string entry. Every helper is load bearing.
method RawWitness()
{
  FirmTypeDefaultTeeth();
  JurisdictionsDefaultTeeth();

  var u := RawVal("undefined", "undefined");
  var a := TwinComputeRaw(u, u, u, u, u, u, u, true, false, "", true, false, [], []);
  assert a.firm_type == "buy-side";
  assert a.jurisdictions == ["EU"];

  var b := TwinComputeRaw(u, u, u, u, u, u, u, false, false, "null", false, false, [], []);
  assert b.firm_type == "";
  assert b.jurisdictions == [];

  var c := TwinComputeRaw(u, u, u, u, u, u, u, false, true, "sell-side", false, true, [true, false], ["EU", "UK"]);
  assert c.firm_type == "sell-side";
  assert c.jurisdictions == ["EU", ""];
}
