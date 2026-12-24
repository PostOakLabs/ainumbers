// Model of compute(pp)'s output_payload over int, bool and text; no real type.
// Math.round of an integer ratio is exact integer arithmetic:
//   round(m/t*100) = (2*m*100 + t) / (2*t),  round(s/3) = (2*s + 3) / 6.
// Profile fields arrive tagged by JSON kind. List entries are lower-cased and
// '-' and ' ' become '_'; besides A-Z the only character whose lower case can
// spell part of a required token is the Kelvin sign. Out of domain: a list
// entry that is not text (the original code raises an error), or a currency or
// regime value that is neither text nor empty (it is copied through unchanged).

datatype OptStr = NoStr | Str(s: seq<char>) | NonText
datatype Elem = EStr(s: seq<char>) | EBad
datatype OptList = NoList | Items(xs: seq<Elem>)

datatype RawIn = RawIn(
  ccy: OptStr,
  reserve: OptList,
  cadence: OptStr,
  risk: OptList,
  tech: OptList,
  homeRegime: OptStr
)

datatype Sec = Sec(score: int, gaps: seq<seq<char>>)

datatype Out = Out(
  ccy: seq<char>,
  home_regime: seq<char>,
  tech_score: int,
  reserve_score: int,
  risk_score: int,
  composite_grade: int,
  grade: seq<char>,
  gaps: seq<seq<char>>,
  eligible: bool,
  verdict: seq<char>
)

const REQ_TECH: seq<seq<char>> :=
  ["evm_compatibility", "mint_burn_api", "on_chain_attestation", "iso20022_messaging"]
const REQ_RESERVE: seq<seq<char>> := ["liquid_sovereign", "cash_equivalent"]
const REQ_RISK: seq<seq<char>> :=
  ["aml_screening", "transaction_monitoring", "sanctions_screening"]

// ---- kernel defaults ----

function StrOr(o: OptStr, dflt: seq<char>): seq<char>
{
  match o
  case NoStr => dflt
  case Str(s) => s
  case NonText => dflt
}

function ListOr(o: OptList): seq<seq<char>>
{
  match o
  case NoList => []
  case Items(xs) => Texts(xs)
}

function Texts(xs: seq<Elem>): seq<seq<char>>
{
  if |xs| == 0 then [] else [if xs[0].EStr? then xs[0].s else ""] + Texts(xs[1..])
}

predicate BadList(o: OptList)
{
  o.Items? && EBad in o.xs
}

// ---- normalization: toLowerCase() then replace(/[- ]/g, '_'), ASCII ----

function NormChar(c: char): char
{
  if c == '-' || c == ' ' then '_'
  else if c == '\U{212A}' then 'k'
  else if 'A' <= c <= 'Z' then ((c as int) + 32) as char
  else c
}

function Norm(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else [NormChar(s[0])] + Norm(s[1..])
}

// The three required lists are already lower-case with underscores, so
// normalizing a required token is the identity; only provided tokens need
// Norm. This is what the kernel's two-sided normalization reduces to here.

function Has(provided: seq<seq<char>>, req: seq<char>): bool
  decreases |provided|
{
  if |provided| == 0 then false
  else Norm(provided[0]) == req || Has(provided[1..], req)
}

function CountMatched(provided: seq<seq<char>>, required: seq<seq<char>>): int
  decreases |required|
{
  if |required| == 0 then 0
  else (if Has(provided, required[0]) then 1 else 0) +
       CountMatched(provided, required[1..])
}

function MissingGaps(provided: seq<seq<char>>, required: seq<seq<char>>): seq<seq<char>>
  decreases |required|
{
  if |required| == 0 then []
  else (if Has(provided, required[0]) then [] else [required[0]]) +
       MissingGaps(provided, required[1..])
}

// ---- exact integer Math.round ----

function PctScore(matched: int, total: int): int
  requires total > 0
{
  (2 * matched * 100 + total) / (2 * total)
}

function ScoreOf(provided: seq<seq<char>>, required: seq<seq<char>>): int
  requires |required| > 0
{
  PctScore(CountMatched(provided, required), |required|)
}

function Section(provided: seq<seq<char>>, required: seq<seq<char>>): Sec
  requires |required| > 0
{
  Sec(ScoreOf(provided, required), MissingGaps(provided, required))
}

// ---- cadence bonus, 100 cap, composite, grade, verdict ----

function Bonus(cadence: seq<char>): int
{
  if cadence == "monthly" then 5
  else if cadence == "quarterly" then 2
  else 0
}

function Min100(x: int): int
{
  if x > 100 then 100 else x
}

function Composite(t: int, r: int, sk: int): int
{
  (2 * (t + r + sk) + 3) / 6
}

function Grade(c: int): seq<char>
{
  if c >= 90 then "A"
  else if c >= 75 then "B"
  else if c >= 60 then "C"
  else if c >= 45 then "D"
  else "F"
}

function Eligible(g: seq<char>): bool
{
  g == "A" || g == "B"
}

function Verdict(e: bool): seq<char>
{
  if e then "ELIGIBLE" else "NOT_ELIGIBLE"
}

// ---- gap list assembly, preserving the kernel's section + requirement order ----

function PrefixGaps(prefix: seq<char>, gaps: seq<seq<char>>): seq<seq<char>>
  decreases |gaps|
{
  if |gaps| == 0 then []
  else [prefix + gaps[0]] + PrefixGaps(prefix, gaps[1..])
}

function AllGaps(tg: seq<seq<char>>, rg: seq<seq<char>>, skg: seq<seq<char>>): seq<seq<char>>
{
  PrefixGaps("tech:", tg) + PrefixGaps("reserve:", rg) + PrefixGaps("risk:", skg)
}

// ---- entry point ----

method TwinCompute(raw: RawIn) returns (o: Out)
  ensures o.ccy == StrOr(raw.ccy, "UNKNOWN")
  ensures o.home_regime == StrOr(raw.homeRegime, "unknown")
  ensures o.tech_score == ScoreOf(ListOr(raw.tech), REQ_TECH)
  ensures o.reserve_score == ScoreOf(ListOr(raw.reserve), REQ_RESERVE)
  ensures o.risk_score == Min100(ScoreOf(ListOr(raw.risk), REQ_RISK) + Bonus(StrOr(raw.cadence, "none")))
  ensures o.composite_grade == Composite(o.tech_score, o.reserve_score, o.risk_score)
  ensures o.grade == Grade(o.composite_grade)
  ensures o.gaps == AllGaps(MissingGaps(ListOr(raw.tech), REQ_TECH), MissingGaps(ListOr(raw.reserve), REQ_RESERVE), MissingGaps(ListOr(raw.risk), REQ_RISK))
  ensures o.eligible == Eligible(o.grade)
  ensures o.verdict == Verdict(o.eligible)
  ensures o.eligible == (o.composite_grade >= 75)
  ensures |o.gaps| <= 9
  ensures 0 <= o.tech_score <= 100
  ensures 0 <= o.risk_score <= 100
{
  var t := Section(ListOr(raw.tech), REQ_TECH);
  var r := Section(ListOr(raw.reserve), REQ_RESERVE);
  var sk := Section(ListOr(raw.risk), REQ_RISK);
  var rs := Min100(sk.score + Bonus(StrOr(raw.cadence, "none")));
  var comp := Composite(t.score, r.score, rs);
  var gr := Grade(comp);
  var el := Eligible(gr);
  o := Out(StrOr(raw.ccy, "UNKNOWN"), StrOr(raw.homeRegime, "unknown"), t.score, r.score, rs, comp, gr,
           AllGaps(t.gaps, r.gaps, sk.gaps), el, Verdict(el));
  ScoreBounds(ListOr(raw.tech), REQ_TECH);
  ScoreBounds(ListOr(raw.risk), REQ_RISK);
  MissingGapsLen(ListOr(raw.tech), REQ_TECH);
  MissingGapsLen(ListOr(raw.reserve), REQ_RESERVE);
  MissingGapsLen(ListOr(raw.risk), REQ_RISK);
  AllGapsLen(t.gaps, r.gaps, sk.gaps);
}

method TwinComputeFull(raw: RawIn) returns (o: Out, out_of_domain: bool)
{
  out_of_domain := raw.ccy.NonText? || raw.homeRegime.NonText? || BadList(raw.tech) || BadList(raw.reserve) || BadList(raw.risk);
  o := TwinCompute(raw);
}

method AssertSpec(raw: RawIn)
{
  var o := TwinCompute(raw);
  assert o.ccy == StrOr(raw.ccy, "UNKNOWN");
  assert o.home_regime == StrOr(raw.homeRegime, "unknown");
  assert o.tech_score == ScoreOf(ListOr(raw.tech), REQ_TECH);
  assert o.reserve_score == ScoreOf(ListOr(raw.reserve), REQ_RESERVE);
  assert o.risk_score == Min100(ScoreOf(ListOr(raw.risk), REQ_RISK) + Bonus(StrOr(raw.cadence, "none")));
  assert o.composite_grade == Composite(o.tech_score, o.reserve_score, o.risk_score);
  assert o.grade == Grade(o.composite_grade);
  assert o.gaps == AllGaps(MissingGaps(ListOr(raw.tech), REQ_TECH), MissingGaps(ListOr(raw.reserve), REQ_RESERVE), MissingGaps(ListOr(raw.risk), REQ_RISK));
  assert o.eligible == Eligible(o.grade);
  assert o.verdict == Verdict(o.eligible);
  assert o.eligible == (o.composite_grade >= 75);
  assert |o.gaps| <= 9;
  assert 0 <= o.tech_score <= 100;
  assert 0 <= o.risk_score <= 100;
}

// ---- lemmas about the output-determining functions ----

lemma CountMatchedBounds(provided: seq<seq<char>>, required: seq<seq<char>>)
  ensures 0 <= CountMatched(provided, required) <= |required|
  decreases |required|
{
  if |required| > 0 {
    CountMatchedBounds(provided, required[1..]);
  }
}

lemma ScoreBounds(provided: seq<seq<char>>, required: seq<seq<char>>)
  requires |required| > 0
  ensures 0 <= ScoreOf(provided, required) <= 100
{
  CountMatchedBounds(provided, required);
  var m := CountMatched(provided, required);
  var t := |required|;
  assert 0 <= m <= t;
  assert t > 0;
  assert 0 <= 2 * m * 100 + t;
  assert 2 * t > 0;
  assert 2 * m * 100 + t < 202 * t;
}

lemma PrefixGapsLen(prefix: seq<char>, gaps: seq<seq<char>>)
  ensures |PrefixGaps(prefix, gaps)| == |gaps|
  decreases |gaps|
{
  if |gaps| > 0 {
    PrefixGapsLen(prefix, gaps[1..]);
  }
}

lemma PrefixGapsCons(prefix: seq<char>, g: seq<char>, gs: seq<seq<char>>)
  ensures PrefixGaps(prefix, [g] + gs) == [prefix + g] + PrefixGaps(prefix, gs)
{
}

lemma AllGapsLen(tg: seq<seq<char>>, rg: seq<seq<char>>, skg: seq<seq<char>>)
  ensures |AllGaps(tg, rg, skg)| == |tg| + |rg| + |skg|
{
  PrefixGapsLen("tech:", tg);
  PrefixGapsLen("reserve:", rg);
  PrefixGapsLen("risk:", skg);
}

// Every emitted gap consumes one required token, so the gap list is never
// longer than the required list. (Exact equality holds when no required
// token is provided; that is MissingGapsEmpty below.)
lemma MissingGapsLen(provided: seq<seq<char>>, required: seq<seq<char>>)
  ensures |MissingGaps(provided, required)| <= |required|
  decreases |required|
{
  if |required| > 0 {
    MissingGapsLen(provided, required[1..]);
  }
}

lemma MissingGapsEmpty(required: seq<seq<char>>)
  ensures MissingGaps([], required) == required
  decreases |required|
{
  if |required| > 0 {
    assert !Has([], required[0]);
    MissingGapsEmpty(required[1..]);
    assert MissingGaps([], required) == [required[0]] + MissingGaps([], required[1..]);
  }
}

lemma TechScores()
  ensures PctScore(0, 4) == 0
  ensures PctScore(1, 4) == 25
  ensures PctScore(2, 4) == 50
  ensures PctScore(3, 4) == 75
  ensures PctScore(4, 4) == 100
{
}

lemma ReserveScores()
  ensures PctScore(0, 2) == 0
  ensures PctScore(1, 2) == 50
  ensures PctScore(2, 2) == 100
{
}

lemma RiskScores()
  ensures PctScore(0, 3) == 0
  ensures PctScore(1, 3) == 33
  ensures PctScore(2, 3) == 67
  ensures PctScore(3, 3) == 100
{
}

lemma Composite100()
  ensures Composite(100, 100, 100) == 100
{
}

lemma Composite36()
  ensures Composite(25, 50, 33) == 36
{
}

lemma Composite0()
  ensures Composite(0, 0, 0) == 0
{
}

lemma Composite92()
  ensures Composite(75, 100, 100) == 92
{
}

lemma GradeThresholds()
  ensures Grade(0) == "F"
  ensures Grade(44) == "F"
  ensures Grade(45) == "D"
  ensures Grade(59) == "D"
  ensures Grade(60) == "C"
  ensures Grade(74) == "C"
  ensures Grade(75) == "B"
  ensures Grade(89) == "B"
  ensures Grade(90) == "A"
  ensures Grade(100) == "A"
{
}

lemma BonusCases()
  ensures Bonus("monthly") == 5
  ensures Bonus("quarterly") == 2
  ensures Bonus("none") == 0
  ensures Bonus("annual") == 0
{
}

lemma CapCases()
  ensures Min100(100) == 100
  ensures Min100(105) == 100
  ensures Min100(35) == 35
{
}

lemma NormCharCases()
  ensures NormChar('-') == '_'
  ensures NormChar(' ') == '_'
  ensures NormChar('A') == 'a'
  ensures NormChar('Z') == 'z'
  ensures NormChar('a') == 'a'
{
}
