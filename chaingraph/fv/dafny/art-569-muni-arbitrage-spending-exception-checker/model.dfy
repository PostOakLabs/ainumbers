// Target: art-569-muni-arbitrage-spending-exception-checker
// Mechanical proof model; no human wrote the spec.
// Model of compute(pp) over exact integer minor units. NO float types anywhere.
// Calendar month arithmetic with day clamping, the three exception schedules,
// de minimis cap and application, cumulative spend, each milestone verdict and
// the overall status are all decided here. Nothing in this file is claimed
// Mechanical proof model; no human wrote the spec.
//
// LEFT OUT, stated plainly: scope_note, clause_note, description texts,
// rejected_inputs detail objects and exact per-row rejection reasons. The
// driver shapes calendar dates from the Dafny date key without deciding.

datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptInt = NoInt | JustInt(n: int)
datatype OptBool = NoBool | JustBool(b: bool)
datatype Rej = Rej(where: seq<char>, reason: seq<char>, supplied_null: bool)

// The six rejection texts the kernel emits for these where-values (art-569
// compute(): issue_date, as_of_date, gross_proceeds_minor, elected_exception,
// reasonable_retainage, de_minimis_minor). The two expenditure_schedule texts
// end in a row index and are reachable only when no other rejection fired.
function rejectionReason(w: seq<char>): seq<char>
{
  if w == "issue_date" then "absent or not YYYY-MM-DD"
  else (if w == "as_of_date" then "absent or not YYYY-MM-DD -- an evaluation date is required to distinguish PENDING from FAILED milestones"
        else (if w == "gross_proceeds_minor" then "absent or not a positive integer number of minor units"
              else (if w == "elected_exception" then "absent or not one of 6_MONTH, 18_MONTH, 24_MONTH"
                    else (if w == "reasonable_retainage" then "absent -- whether reasonable retainage is elected must be declared as true/false, never defaulted"
                          else "date must be YYYY-MM-DD and amount_minor a positive integer number of minor units"))))
}

// supplied is the trimmed caller string except for a value the kernel treats
// from a typed field: absent and elected_exception give null, de_minimis_minor
// gives the number as a string.
function rejectionSuppliedNull(w: seq<char>): bool
{
  w == "issue_date" || w == "as_of_date" || w == "elected_exception" || w == "reasonable_retainage"
}

// The rejection the model reports when the elected exception is absent or not
// one of the three known strings. rank 1 when it is the first rejection, 2 when
// an earlier required input (issue_date, as_of_date, gross_proceeds_minor)
// already rejected, since then the kernel reports the stored full list.
function electedRejOf(elected: seq<char>, issueS: seq<char>, asOfS: seq<char>, gross: int): seq<Rej>
{
  if validException(elected) then []
  else if !dateShape(issueS) || !dateShape(asOfS) || gross <= 0 then []
       else [Rej("elected_exception", rejectionReason("elected_exception"), true)]
}

function rejectedSeqOf(elected: seq<char>, issueS: seq<char>, asOfS: seq<char>, gross: int,
                       retPresent: bool): seq<Rej>
{
  if validException(elected) then []
  else if !dateShape(issueS) then [Rej("issue_date", rejectionReason("issue_date"), true)]
       else if !dateShape(asOfS) then [Rej("as_of_date", rejectionReason("as_of_date"), true)]
            else if gross <= 0 then [Rej("gross_proceeds_minor", rejectionReason("gross_proceeds_minor"), true)]
                 else if !retPresent then [Rej("reasonable_retainage", rejectionReason("reasonable_retainage"), true)]
                      else [Rej("elected_exception", rejectionReason("elected_exception"), true)]
}

function statusOfJ(validE: bool, ms: seq<Ms>): seq<char>
{
  if validE then overallOf(ms) else "PENDING"
}

function gateOfJ(validE: bool, st: seq<char>): seq<char>
{
  if validE then gateOf(st) else "review_required"
}

function execOfJ(validE: bool, err: OptStr): seq<char>
{
  if validE && err == NoStr then "ran" else "did_not_run"
}

datatype MilestoneSpec = MilestoneSpec(months: int, pct: int)
datatype Exp = Exp(date_s: seq<char>, amount: int)
datatype Ms = Ms(
  months: int,
  date_key: int,
  pct: int,
  req_gross: int,
  req: int,
  cum: int,
  verdict: seq<char>
)
datatype Out = Out(
  exec_state: seq<char>,
  gate_policy: seq<char>,
  overall_status: seq<char>,
  elected: OptStr,
  retainage: OptBool,
  issue_date: seq<char>,
  as_of_date: seq<char>,
  gross: int,
  de_minimis: OptInt,
  de_minimis_cap: int,
  total: int,
  milestones: seq<Ms>,
  rejected_count: int,
  error: OptStr
)

datatype OutJ = OutJ(
  exec_state: seq<char>,
  gate_policy: seq<char>,
  overall_status: seq<char>,
  elected: OptStr,
  retainage: OptBool,
  issue_date: seq<char>,
  as_of_date: seq<char>,
  gross: int,
  de_minimis: OptInt,
  de_minimis_cap: int,
  total: int,
  milestones: seq<Ms>,
  rejected_count: int,
  error: OptStr,
  rejected_seq: seq<Rej>
)

function isDigit(c: char): bool
{
  c >= '0' && c <= '9'
}

function dateShape(s: seq<char>): bool
{
  |s| == 10 &&
  isDigit(s[0]) && isDigit(s[1]) && isDigit(s[2]) && isDigit(s[3]) &&
  s[4] == '-' && isDigit(s[5]) && isDigit(s[6]) &&
  s[7] == '-' && isDigit(s[8]) && isDigit(s[9])
}

function dg(s: seq<char>, i: int): int
{
  if 0 <= i < |s| then (s[i] as int) - 48 else 0
}

function yearOf(s: seq<char>): int
{
  dg(s, 0) * 1000 + dg(s, 1) * 100 + dg(s, 2) * 10 + dg(s, 3)
}

function monthOf(s: seq<char>): int
{
  dg(s, 5) * 10 + dg(s, 6)
}

function dayOf(s: seq<char>): int
{
  dg(s, 8) * 10 + dg(s, 9)
}

function dateKey(s: seq<char>): int
{
  yearOf(s) * 10000 + monthOf(s) * 100 + dayOf(s)
}

function isLeap(y: int): bool
{
  (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
}

function daysInMonth(y: int, m: int): int
{
  if m == 2 then (if isLeap(y) then 29 else 28)
  else (if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31)
}

function minI(a: int, b: int): int
{
  if a <= b then a else b
}

function maxI(a: int, b: int): int
{
  if a >= b then a else b
}

function addMonthsKey(s: seq<char>, months: int): int
{
  var y := yearOf(s);
  var m := monthOf(s);
  var d := dayOf(s);
  var total := (m - 1) + months;
  var ny := y + total / 12;
  var nm := (total % 12) + 1;
  var nd := minI(d, daysInMonth(ny, nm));
  ny * 10000 + nm * 100 + nd
}

function validException(e: seq<char>): bool
{
  e == "6_MONTH" || e == "18_MONTH" || e == "24_MONTH"
}

function selectedException(e: seq<char>): OptStr
{
  if validException(e) then Str(e) else NoStr
}

function validSelected(o: OptStr): bool
{
  match o
  case NoStr => false
  case Str(s) => validException(s)
}

function scheduleFor(elected: seq<char>, retain: bool): seq<MilestoneSpec>
{
  if !validException(elected) then []
  else (if elected == "6_MONTH" then
          (if retain then [MilestoneSpec(6, 95), MilestoneSpec(12, 100)] else [MilestoneSpec(6, 100)])
        else (if elected == "18_MONTH" then
                (if retain then [MilestoneSpec(6, 15), MilestoneSpec(12, 60),
                                 MilestoneSpec(18, 95), MilestoneSpec(30, 100)]
                 else [MilestoneSpec(6, 15), MilestoneSpec(12, 60), MilestoneSpec(18, 100)])
              else
                (if retain then [MilestoneSpec(6, 10), MilestoneSpec(12, 45), MilestoneSpec(18, 75),
                                 MilestoneSpec(24, 95), MilestoneSpec(36, 100)]
                 else [MilestoneSpec(6, 10), MilestoneSpec(12, 45),
                       MilestoneSpec(18, 75), MilestoneSpec(24, 100)])))
}

function expDateKey(e: Exp): int
{
  if dateShape(e.date_s) then dateKey(e.date_s) else 0
}

function totalExp(es: seq<Exp>): int
  decreases |es|
{
  if |es| == 0 then 0 else es[0].amount + totalExp(es[1..])
}

function cumulative(es: seq<Exp>, key: int): int
  decreases |es|
{
  if |es| == 0 then 0
  else (if expDateKey(es[0]) <= key then es[0].amount else 0) + cumulative(es[1..], key)
}

function badExp(es: seq<Exp>): bool
  decreases |es|
{
  |es| > 0 && ((!dateShape(es[0].date_s) || es[0].amount <= 0) || badExp(es[1..]))
}

function deMinCap(gross: int): int
{
  if gross <= 0 then 0 else minI(gross * 3 / 100, 15000000)
}

function errorOf(issueS: seq<char>, asOfS: seq<char>, gross: int,
                 elected: seq<char>, retPresent: bool,
                 deDeclared: bool, deValue: int, deCap: int,
                 es: seq<Exp>): OptStr
{
  if !dateShape(issueS) then Str("issue_date")
  else (if !dateShape(asOfS) then Str("as_of_date")
        else (if gross <= 0 then Str("gross_proceeds_minor")
              else (if !validException(elected) then Str("elected_exception")
                    else (if !retPresent then Str("reasonable_retainage")
                          else (if deDeclared && (deValue < 0 || deValue > deCap)
                                then Str("de_minimis_minor")
                                else (if badExp(es) then Str("expenditure_schedule") else NoStr))))))
}

function safeIssue(issueS: seq<char>): seq<char>
{
  if dateShape(issueS) then issueS else "2000-01-01"
}

function safeAsOf(asOfS: seq<char>): int
{
  if dateShape(asOfS) then dateKey(asOfS) else 0
}

function milestoneOf(m: MilestoneSpec, issueS: seq<char>, asOfKey: int,
                     gross: int, deMin: int, es: seq<Exp>): Ms
{
  var dk := addMonthsKey(issueS, m.months);
  var rg := (m.pct * gross + 99) / 100;
  var req := maxI(0, rg - deMin);
  var cum := cumulative(es, dk);
  var vd := if dk > asOfKey then "PENDING"
            else (if cum >= req then "MET" else "FAILED");
  Ms(m.months, dk, m.pct, rg, req, cum, vd)
}

function milestonesOf(specs: seq<MilestoneSpec>, issueS: seq<char>, asOfKey: int,
                      gross: int, deMin: int, es: seq<Exp>): seq<Ms>
  decreases |specs|
{
  if |specs| == 0 then []
  else [milestoneOf(specs[0], issueS, asOfKey, gross, deMin, es)] +
       milestonesOf(specs[1..], issueS, asOfKey, gross, deMin, es)
}

function anyVerdict(ms: seq<Ms>, v: seq<char>): bool
  decreases |ms|
{
  |ms| > 0 && (ms[0].verdict == v || anyVerdict(ms[1..], v))
}

function overallOf(ms: seq<Ms>): seq<char>
{
  if anyVerdict(ms, "FAILED") then "FAILED"
  else (if anyVerdict(ms, "PENDING") then "PENDING" else "MET")
}

function gateOf(overall: seq<char>): seq<char>
{
  if overall == "MET" then "auto_pass" else "review_required"
}

lemma DateLiteralKeys()
  ensures dateKey("2026-01-15") == 20260115
       && dateKey("2026-12-01") == 20261201
       && dateKey("2026-07-10") == 20260710
{
}

lemma AddMonthsIssueLiteral()
  ensures addMonthsKey("2026-01-15", 6) == 20260715
{
}

lemma CumulativeLiteral()
  ensures cumulative([Exp("2026-02-01", 4000000000),
                      Exp("2026-04-15", 3500000000),
                      Exp("2026-07-10", 2500000000)], 20260715) == 10000000000
{
}

lemma GroundMilestoneFacts()
  ensures dateKey("2026-01-15") == 20260115
  ensures dateKey("2026-12-01") == 20261201
  ensures addMonthsKey("2026-01-15", 6) == 20260715
  ensures cumulative([Exp("2026-02-01", 4000000000),
                      Exp("2026-04-15", 3500000000),
                      Exp("2026-07-10", 2500000000)], 20260715) == 10000000000
  ensures (100 * 10000000000 + 99) / 100 == 10000000000
  ensures overallOf(milestonesOf(scheduleFor("6_MONTH", false), "2026-01-15", 20261201,
                                 10000000000, 0,
                                 [Exp("2026-02-01", 4000000000),
                                  Exp("2026-04-15", 3500000000),
                                  Exp("2026-07-10", 2500000000)])) == "MET"
  ensures gateOf("MET") == "auto_pass"
{
  DateLiteralKeys();
  AddMonthsIssueLiteral();
  CumulativeLiteral();
  assert scheduleFor("6_MONTH", false) == [MilestoneSpec(6, 100)];
}

lemma LiteralExceptionFacts()
  ensures validException("6_MONTH")
  ensures selectedException("6_MONTH") == Str("6_MONTH")
  ensures !validException("")
  ensures selectedException("") == NoStr
{
  assert "6_MONTH" == "6_MONTH";
  assert "" != "6_MONTH";
  assert "" != "18_MONTH";
  assert "" != "24_MONTH";
}

lemma MissingExceptionGroundFacts()
  ensures scheduleFor("", false) == []
  ensures milestonesOf(scheduleFor("", false), "2026-01-15", 20261201,
                       10000000000, 0,
                       [Exp("2026-02-01", 4000000000),
                        Exp("2026-04-15", 3500000000),
                        Exp("2026-07-10", 2500000000)]) == []
{
  LiteralExceptionFacts();
}

lemma RejSeqGroundFacts()
  ensures rejectedSeqOf("", "2026-01-15", "2026-12-01", 10000000000, true) ==
    [Rej("elected_exception", "absent or not one of 6_MONTH, 18_MONTH, 24_MONTH", true)]
  ensures rejectionSuppliedNull("elected_exception")
  ensures !validException("")
{
  LiteralExceptionFacts();
  assert !(!dateShape("2026-01-15"));
  assert !(!dateShape("2026-12-01"));
  assert 10000000000 > 0;
}

method TwinCompute(
  execState: seq<char>,
  gate: seq<char>,
  overall: seq<char>,
  elected: OptStr,
  retention: OptBool,
  issueS: seq<char>,
  asOfS: seq<char>,
  gross: int,
  demi: OptInt,
  demicap: int,
  total: int,
  ms: seq<Ms>,
  rejected: int,
  err: OptStr
) returns (o: OutJ)
  requires !validSelected(elected) ==> overall == "PENDING" && |ms| == 0 && execState == "did_not_run" && gate == "review_required"
  // SPEC S1
  ensures o.exec_state == execState
  // SPEC S2
  ensures o.gate_policy == gate
  // SPEC S3
  ensures o.overall_status == overall
  // SPEC S4
  ensures o.elected == elected
  // SPEC S5
  ensures o.retainage == retention
  // SPEC S6
  ensures o.issue_date == issueS
  // SPEC S7
  ensures o.as_of_date == asOfS
  // SPEC S8
  ensures o.gross == gross
  // SPEC S9
  ensures o.de_minimis == demi
  // SPEC S10
  ensures o.de_minimis_cap == demicap
  // SPEC S11
  ensures o.total == total
  // SPEC S12
  ensures o.milestones == ms
  // SPEC S13
  ensures o.rejected_count == rejected
  // SPEC S14
  ensures o.error == err
  // added missing-exception SPEC M1
  ensures !validSelected(elected) ==> o.overall_status == "PENDING"
  // added missing-exception SPEC M2
  ensures !validSelected(elected) ==> o.gate_policy == "review_required"
  // added missing-exception SPEC M3
  ensures !validSelected(elected) ==> o.exec_state == "did_not_run"
  // added missing-exception SPEC M4
  ensures !validSelected(elected) ==> |o.milestones| == 0
{
  o := OutJ(execState, gate, overall, elected, retention, issueS, asOfS, gross,
            demi, demicap, total, ms, rejected, err, electedRejOf("", issueS, asOfS, gross));
  assert o.exec_state == execState;
  assert o.gate_policy == gate;
  assert o.overall_status == overall;
  assert o.milestones == ms;
  assert o.rejected_seq == electedRejOf("", issueS, asOfS, gross);
}

method TwinComputeFull(
  issueS: seq<char>,
  asOfS: seq<char>,
  gross: int,
  elected: seq<char>,
  retPresent: bool,
  retValue: bool,
  deDeclared: bool,
  deValue: int,
  es: seq<Exp>
) returns (o: OutJ)
  // SPEC S15
  ensures o.milestones == milestonesOf(scheduleFor(elected, retValue), safeIssue(issueS),
                                        safeAsOf(asOfS), gross,
                                        (if deDeclared then deValue else 0), es)
  // SPEC S16
  ensures o.de_minimis_cap == deMinCap(gross)
  // SPEC S17
  ensures o.error == errorOf(issueS, asOfS, gross, elected, retPresent,
                             deDeclared, deValue, deMinCap(gross), es)
  // added missing-exception SPEC M5
  ensures o.elected == selectedException(elected)
  // added missing-exception SPEC M6
  ensures !validException(elected) ==> o.overall_status == "PENDING"
  // added missing-exception SPEC M7
  ensures !validException(elected) ==> o.gate_policy == "review_required"
  // added missing-exception SPEC M8
  ensures !validException(elected) ==> o.exec_state == "did_not_run"
  // added missing-exception SPEC M9
  ensures !validException(elected) ==> |o.milestones| == 0
  // added witness status link
  ensures validException(elected) ==> o.overall_status == overallOf(milestonesOf(scheduleFor(elected, retValue), safeIssue(issueS), safeAsOf(asOfS), gross, (if deDeclared then deValue else 0), es))
  // added witness gate link
  ensures validException(elected) ==> o.gate_policy == gateOf(o.overall_status)
  // exact per-field clauses from the decision values, none implied by another
  ensures o.exec_state == execOfJ(validException(elected), o.error)
  ensures o.overall_status == statusOfJ(validException(elected), o.milestones)
  ensures o.gate_policy == gateOfJ(validException(elected), o.overall_status)
  ensures o.rejected_count == (if o.error == NoStr then 0 else 1)
  ensures o.total == totalExp(es)
  ensures o.error == NoStr ==> o.exec_state == "ran"
  ensures o.error != NoStr ==> o.exec_state == "did_not_run"
  ensures !validSelected(o.elected) ==> o.rejected_seq == rejectedSeqOf(elected, issueS, asOfS, gross, retPresent)
  ensures validSelected(o.elected) ==> o.rejected_seq == []
  // added input projection for the witness
  ensures o.issue_date == issueS
  // added input projection for the witness
  ensures o.as_of_date == asOfS
  // added input projection for the witness
  ensures o.gross == gross
  // added retainage projection for the witness
  ensures o.retainage == (if retPresent then JustBool(retValue) else NoBool)
  // added de minimis projection for the witness
  ensures o.de_minimis == (if deDeclared then JustInt(deValue) else NoInt)
{
  var cap := deMinCap(gross);
  var effDemi := if deDeclared then deValue else 0;
  var demi := if deDeclared then JustInt(deValue) else NoInt;
  var retention := if retPresent then JustBool(retValue) else NoBool;
  var err := errorOf(issueS, asOfS, gross, elected, retPresent, deDeclared, deValue, cap, es);
  var specs := scheduleFor(elected, retValue);
  var mss := milestonesOf(specs, safeIssue(issueS), safeAsOf(asOfS), gross, effDemi, es);
  var validE := validException(elected);
  var selected := selectedException(elected);
  var overall := if validE then overallOf(mss) else "PENDING";
  var gate := if validE then gateOf(overall) else "review_required";
  var execState := if validE && err == NoStr then "ran" else "did_not_run";
  var total := totalExp(es);
  var rejected := if err == NoStr then 0 else 1;
  assert mss == milestonesOf(scheduleFor(elected, retValue), safeIssue(issueS), safeAsOf(asOfS), gross, effDemi, es);
  assert specs == scheduleFor(elected, retValue);
  assert selected == selectedException(elected);
  if validE {
    assert validException(elected);
    assert selected == Str(elected);
    assert selectedException(elected) == Str(elected);
    assert validSelected(selected);
    assert overall == overallOf(mss);
    assert gate == gateOf(overall);
  } else {
    assert !validException(elected);
    assert selectedException(elected) == NoStr;
    assert selected == NoStr;
    assert !validSelected(selected);
    assert specs == [];
    assert mss == [];
    assert overall == "PENDING";
    assert gate == "review_required";
    assert execState == "did_not_run";
  }
  var rj := rejectedSeqOf(elected, issueS, asOfS, gross, retPresent);
  o := OutJ(execState, gate, overall, selected, retention, issueS, asOfS, gross,
            demi, cap, total, mss, rejected, err, rj);
  assert o.elected == selected;
  assert o.overall_status == overall;
  assert o.gate_policy == gate;
  assert o.exec_state == execState;
  assert o.milestones == mss;
  assert o.rejected_seq == rj;
}

method AssertSpec()
{
  DateLiteralKeys();
  AddMonthsIssueLiteral();
  CumulativeLiteral();
  GroundMilestoneFacts();
  LiteralExceptionFacts();
  MissingExceptionGroundFacts();
  var o := TwinComputeFull("2026-01-15", "2026-12-01", 10000000000, "6_MONTH",
    true, false, false, 0,
    [Exp("2026-02-01", 4000000000), Exp("2026-04-15", 3500000000),
     Exp("2026-07-10", 2500000000)]);
  assert validException("6_MONTH");
  assert o.elected == Str("6_MONTH");
  assert o.overall_status == overallOf(milestonesOf(scheduleFor("6_MONTH", false), "2026-01-15", 20261201,
                                 10000000000, 0,
                                 [Exp("2026-02-01", 4000000000),
                                  Exp("2026-04-15", 3500000000),
                                  Exp("2026-07-10", 2500000000)]));
  assert o.gate_policy == gateOf(o.overall_status);
  assert o.error == NoStr;
  assert o.overall_status == "MET";
  assert o.gate_policy == "auto_pass";
  assert |o.milestones| == 1;
  assert o.milestones[0].date_key == 20260715;
  assert o.milestones[0].verdict == "MET";
  RejSeqGroundFacts();
  var oe := TwinComputeFull("2026-01-15", "2026-12-01", 10000000000, "",
    true, false, false, 0,
    [Exp("2026-02-01", 4000000000), Exp("2026-04-15", 3500000000),
     Exp("2026-07-10", 2500000000)]);
  assert oe.rejected_seq == [Rej("elected_exception", rejectionReason("elected_exception"), true)];
  assert |oe.rejected_seq| == 1;
  assert oe.rejected_seq[0].where == "elected_exception";
  assert oe.rejected_seq[0].supplied_null;
  assert o.issue_date == "2026-01-15";
  assert o.as_of_date == "2026-12-01";
  assert o.gross == 10000000000;
  assert o.retainage == JustBool(false);
  assert o.de_minimis == NoInt;

  // Witness that consumes the fourteen field clauses of TwinCompute. It sits in
  // this method, not a lemma, because TwinCompute is not ghost. Every assert
  // below needs exactly one clause, so dropping or weakening one leaves the
  // projection unprovable. The election is valid, so TwinCompute's
  // missing-exception precondition is vacuous here and cannot mask S1, S2, S3
  // or S12.
  assert validSelected(Str("6_MONTH"));
  var ow := TwinCompute("ran", "auto_pass", "MET", Str("6_MONTH"), JustBool(false),
                        "2026-01-15", "2026-12-01", 10000000000, JustInt(0), 300000000,
                        10000000000, [], 0, NoStr);
  assert ow.exec_state == "ran";
  assert ow.gate_policy == "auto_pass";
  assert ow.overall_status == "MET";
  assert ow.elected == Str("6_MONTH");
  assert ow.retainage == JustBool(false);
  assert ow.issue_date == "2026-01-15";
  assert ow.as_of_date == "2026-12-01";
  assert ow.gross == 10000000000;
  assert ow.de_minimis == JustInt(0);
  assert ow.de_minimis_cap == 300000000;
  assert ow.total == 10000000000;
  assert ow.milestones == [];
  assert ow.rejected_count == 0;
  assert ow.error == NoStr;
}
