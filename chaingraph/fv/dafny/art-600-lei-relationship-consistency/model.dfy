// art-600-lei-relationship-consistency: exact model of compute() for the four GLEIF Level-2 relationship checks.
// Trimming and upper-casing are modeled; non-ASCII letters in an upper-cased field are reported out of domain.

datatype MaybeBool = NoBool | JustBool(b: bool)
datatype MaybeStr = NoStr | JustStr(s: seq<char>)
datatype MaybeInt = NoInt | JustInt(n: int)

datatype InvPass = InvPass(code: int, pass: bool)

datatype Out = Out(
  subject_lei: MaybeStr,
  subject_lei_valid: MaybeBool,
  record_count: int,
  records_assessed: bool,
  consistent: MaybeBool,
  violation_count: int,
  invariant_results: seq<InvPass>,
  invalid_node_leis: seq<seq<char>>,
  cycle_path: seq<seq<char>>,
  unrecognized_exception_codes: seq<seq<char>>,
  deprecated_exception_codes: seq<seq<char>>,
  duplicate_active_triples: seq<seq<char>>
)

const NODE_CODE: int := 1
const CYCLE_CODE: int := 2
const EXCEPTION_CODE: int := 3
const DUPLICATE_CODE: int := 4

function invariantPasses(node_n: int, cycle_n: int, exception_n: int, duplicate_n: int): seq<InvPass>
{
  [InvPass(NODE_CODE, node_n == 0),
   InvPass(CYCLE_CODE, cycle_n == 0),
   InvPass(EXCEPTION_CODE, exception_n == 0),
   InvPass(DUPLICATE_CODE, duplicate_n == 0)]
}

lemma CountSumNonneg(a: int, b: int, c: int, d: int)
  requires 0 <= a && 0 <= b && 0 <= c && 0 <= d
  ensures 0 <= a + b + c + d
{
}

method Assemble(
  subject: seq<char>,
  rs: seq<Rel>
) returns (o: OutFull)
  // SPEC S1
  ensures o.subject_lei == subjectMaybe(subject)
  // SPEC S2
  ensures o.subject_lei_valid == subjectValidMaybe(subject)
  // SPEC S3
  ensures o.record_count == |rs|
  // SPEC S4
  ensures o.records_assessed == (|rs| > 0)
  // SPEC S5
  ensures o.violation_count == |allViolations(subject, leiValid(subject), rs)|
  // SPEC S6
  ensures o.consistent == (if |rs| > 0 then JustBool(o.violation_count == 0) else NoBool)
  // SPEC S7
  ensures o.invariant_results == invRows(|nodeViolations(subject, leiValid(subject), rs, 0)|, |cycleViolationOf(subject, rs)|, |exceptionViolations(rs, 0)|, |duplicateViolations(activeAt(rs, 0), 0, 1)|)
  // SPEC S8
  ensures o.invalid_node_leis == invalidLeisOf(subject, leiValid(subject), rs, 0)
  // SPEC S9
  ensures o.cycle_path == cyclePathOf(subject, rs)
  // SPEC S10
  ensures o.unrecognized_exception_codes == unrecognizedOf(rs, 0) && o.deprecated_exception_codes == deprecatedOf(rs, 0)
  // SPEC S11
  ensures o.duplicate_active_triples == duplicateTriplesOf(activeAt(rs, 0), 0, 1)
  // SPEC S12
  ensures o.consistent == JustBool(true) ==> o.violation_count == 0
  // SPEC S13
  ensures o.subject_lei == subjectMaybe(subject)
  // SPEC S14
  ensures o.subject_lei_valid == subjectValidMaybe(subject)
  // SPEC S15
  ensures o.record_count == |rs|
  // SPEC S16
  ensures o.records_assessed == (|rs| > 0)
  // SPEC S17
  ensures o.violation_count == |allViolations(subject, leiValid(subject), rs)|
  // SPEC S18
  ensures o.consistent == (if |rs| > 0 then JustBool(o.violation_count == 0) else NoBool)
  // SPEC S19
  ensures o.violations == allViolations(subject, leiValid(subject), rs)
  // SPEC S20
  ensures o.invariant_results == invRows(|nodeViolations(subject, leiValid(subject), rs, 0)|, |cycleViolationOf(subject, rs)|, |exceptionViolations(rs, 0)|, |duplicateViolations(activeAt(rs, 0), 0, 1)|)
  // SPEC S21
  ensures o.invalid_node_leis == invalidLeisOf(subject, leiValid(subject), rs, 0)
  // SPEC S22
  ensures o.cycle_path == cyclePathOf(subject, rs)
  // SPEC S23
  ensures o.unrecognized_exception_codes == unrecognizedOf(rs, 0)
  // SPEC S24
  ensures o.deprecated_exception_codes == deprecatedOf(rs, 0)
  // SPEC S25
  ensures o.duplicate_active_triples == duplicateTriplesOf(activeAt(rs, 0), 0, 1)
  // SPEC S26
  ensures o.exception_table_version == TABLE_VERSION && o.exception_table_source == TABLE_SOURCE
  // SPEC S27
  ensures o.recognized_exception_codes_current == CURRENT_CODES && o.recognized_exception_codes_deprecated == DEPRECATED_CODES
  // SPEC S28
  ensures o.scope_note == SCOPE_NOTE && o.pii_note == PII_NOTE
  // SPEC S29
  ensures o.consistent == JustBool(true) ==> |allViolations(subject, leiValid(subject), rs)| == 0
  // SPEC S30
  ensures |rs| == 0 ==> o.consistent == NoBool
{
  var valid := leiValid(subject);
  var nodeL := invalidLeisOf(subject, valid, rs, 0);
  var nodeN := |nodeViolations(subject, valid, rs, 0)|;
  var cyc := cycleOf(subject, rs);
  var cycleN := |cycleViolationOf(subject, rs)|;
  var excN := |exceptionViolations(rs, 0)|;
  var dupN := |duplicateViolations(activeAt(rs, 0), 0, 1)|;
  ViolationCounts(subject, valid, rs, nodeN, cycleN, excN, dupN);
  var allV := allViolations(subject, valid, rs);
  var total := nodeN + cycleN + excN + dupN;
  assert total == |allV|;
  var assessed := |rs| > 0;
  var verdict := if assessed then JustBool(total == 0) else NoBool;
  o := OutFull(subjectMaybe(subject), subjectValidMaybe(subject), |rs|, assessed, verdict,
               total, allV, invRows(nodeN, cycleN, excN, dupN),
               nodeL, cyclePathOf(subject, rs),
               unrecognizedOf(rs, 0), deprecatedOf(rs, 0),
               duplicateTriplesOf(activeAt(rs, 0), 0, 1),
               TABLE_VERSION, TABLE_SOURCE, CURRENT_CODES, DEPRECATED_CODES,
               SCOPE_NOTE, PII_NOTE);
}


// Raw records and full output.

datatype Rel = Rel(
  index: int,
  start: seq<char>,
  end: seq<char>,
  typ: seq<char>,
  status: seq<char>,
  startDate: seq<char>,
  endDate: seq<char>,
  exception: seq<char>
)

datatype Violation = Violation(code: seq<char>, detail: seq<char>, record_index: MaybeInt)
datatype InvRow = InvRow(invName: seq<char>, code: seq<char>, pass: bool, detail: seq<char>)

datatype OutFull = OutFull(
  subject_lei: MaybeStr,
  subject_lei_valid: MaybeBool,
  record_count: int,
  records_assessed: bool,
  consistent: MaybeBool,
  violation_count: int,
  violations: seq<Violation>,
  invariant_results: seq<InvRow>,
  invalid_node_leis: seq<seq<char>>,
  cycle_path: seq<seq<char>>,
  unrecognized_exception_codes: seq<seq<char>>,
  deprecated_exception_codes: seq<seq<char>>,
  duplicate_active_triples: seq<seq<char>>,
  exception_table_version: seq<char>,
  exception_table_source: seq<char>,
  recognized_exception_codes_current: seq<seq<char>>,
  recognized_exception_codes_deprecated: seq<seq<char>>,
  scope_note: seq<char>,
  pii_note: seq<char>
)

const TABLE_VERSION: seq<char> := "GLEIF-REPORTING-EXCEPTIONS-CDF-2.1"
const TABLE_SOURCE: seq<char> := "GLEIF Level 2 Data: Reporting Exceptions CDF format 2.1 (gleif.org/en/lei-data/access-and-use-lei-data/level-2-data-reporting-exceptions-2-1-format)"
const DIRECT_PARENT: seq<char> := "IS_DIRECTLY_CONSOLIDATED_BY"
const SCOPE_NOTE: seq<char> := "This flags a possible inconsistency in GLEIF's published Level-2 relationship data for this LEI. It is not an assertion about the entity's actual corporate structure, and not a finding about the entity itself. GLEIF golden-copy data is periodically corrected; recheck against a fresh golden-copy pull before treating this as durable."
const PII_NOTE: seq<char> := "LEI reference data is PUBLIC registry data (GLEIF, gleif.org). Relationship records are processed structurally only. No PII processed -- use synthetic or public registry data only."
const CURRENT_CODES: seq<seq<char>> := ["NO_LEI", "NATURAL_PERSONS", "NON_CONSOLIDATING", "NO_KNOWN_PERSON", "NON_PUBLIC"]
const DEPRECATED_CODES: seq<seq<char>> := ["BINDING_LEGAL_COMMITMENTS", "LEGAL_OBSTACLES", "DISCLOSURE_DETRIMENTAL", "DETRIMENT_NOT_EXCLUDED", "CONSENT_NOT_OBTAINED"]
const NODE_DETAIL: seq<char> := "Every startNode/endNode LEI passes the ISO 17442 mod-97 check."
const CYCLE_DETAIL: seq<char> := "Walking IS_DIRECTLY_CONSOLIDATED_BY edges never revisits a node on the current path."
const EXCEPTION_DETAIL_PREFIX: seq<char> := "Every exception code is a published GLEIF category in "
const DUPLICATE_DETAIL: seq<char> := "No (startNode, endNode, relationshipType) triple has two ACTIVE records with overlapping validity periods."
const FUEL: nat := 100000

function digitChar(n: nat): char
{
  if n < 10 then (48 + n) as char else '?'
}

function natChars(n: nat): seq<char>
  decreases n
{
  if n < 10 then [digitChar(n)] else natChars(n / 10) + [digitChar(n % 10)]
}

function intChars(n: int): seq<char>
{
  if n < 0 then "-" + natChars((-n) as nat) else natChars(n as nat)
}

function member(x: seq<char>, xs: seq<seq<char>>): bool
  decreases |xs|
{
  if |xs| == 0 then false else x == xs[0] || member(x, xs[1..])
}

function isDigit(c: char): bool
{
  '0' <= c <= '9'
}

function isUpper(c: char): bool
{
  'A' <= c <= 'Z'
}

function charVal(c: char): int
{
  if isDigit(c) then (c as int) - 48
  else if isUpper(c) then (c as int) - 55
  else -1
}

function leiShape(s: seq<char>): bool
{
  |s| == 20 && forall i | 0 <= i < |s| :: isDigit(s[i]) || isUpper(s[i])
}

function mod97Step(c: char, rem: int): int
{
  var v := charVal(c);
  if v < 10 then (rem * 10 + v) % 97
  else (((rem * 10 + v / 10) % 97) * 10 + v % 10) % 97
}

function {:opaque} mod97Run(s: seq<char>, i: nat, rem: int): int
  decreases |s| - i
{
  if i >= |s| then rem else mod97Run(s, i + 1, mod97Step(s[i], rem))
}

function {:opaque} leiValid(s: seq<char>): bool
{
  leiShape(s) && mod97Run(s, 0, 0) == 1
}

lemma Mod97RunStep(s: seq<char>, i: nat, rem: int, next: int)
  requires i < |s|
  requires next == mod97Step(s[i], rem)
  ensures mod97Run(s, i, rem) == mod97Run(s, i + 1, next)
{
  reveal mod97Run();
}

lemma Mod97RunFinish(s: seq<char>, i: nat, rem: int)
  requires i >= |s|
  ensures mod97Run(s, i, rem) == rem
{
  reveal mod97Run();
}

lemma ConcreteLeiValidA()
  ensures leiValid("529900T8BM49AURSDO55")
{
  reveal leiValid();
  var s := "529900T8BM49AURSDO55";
  Mod97RunStep(s, 0, 0, 5);
  Mod97RunStep(s, 1, 5, 52);
  Mod97RunStep(s, 2, 52, 44);
  Mod97RunStep(s, 3, 44, 61);
  Mod97RunStep(s, 4, 61, 28);
  Mod97RunStep(s, 5, 28, 86);
  Mod97RunStep(s, 6, 86, 93);
  Mod97RunStep(s, 7, 93, 65);
  Mod97RunStep(s, 8, 65, 12);
  Mod97RunStep(s, 9, 12, 58);
  Mod97RunStep(s, 10, 58, 2);
  Mod97RunStep(s, 11, 2, 29);
  Mod97RunStep(s, 12, 29, 0);
  Mod97RunStep(s, 13, 0, 30);
  Mod97RunStep(s, 14, 30, 20);
  Mod97RunStep(s, 15, 20, 88);
  Mod97RunStep(s, 16, 88, 83);
  Mod97RunStep(s, 17, 83, 79);
  Mod97RunStep(s, 18, 79, 19);
  Mod97RunStep(s, 19, 19, 1);
  Mod97RunFinish(s, 20, 1);
  assert mod97Run(s, 0, 0) == 1;
  assert leiShape(s);
}

lemma ConcreteLeiValidB()
  ensures leiValid("7LTWFZYICNSX8D621K86")
{
  reveal leiValid();
  var s := "7LTWFZYICNSX8D621K86";
  Mod97RunStep(s, 0, 0, 7);
  Mod97RunStep(s, 1, 7, 42);
  Mod97RunStep(s, 2, 42, 58);
  Mod97RunStep(s, 3, 58, 12);
  Mod97RunStep(s, 4, 12, 51);
  Mod97RunStep(s, 5, 51, 91);
  Mod97RunStep(s, 6, 91, 16);
  Mod97RunStep(s, 7, 16, 66);
  Mod97RunStep(s, 8, 66, 16);
  Mod97RunStep(s, 9, 16, 71);
  Mod97RunStep(s, 10, 71, 47);
  Mod97RunStep(s, 11, 47, 77);
  Mod97RunStep(s, 12, 77, 2);
  Mod97RunStep(s, 13, 2, 19);
  Mod97RunStep(s, 14, 19, 2);
  Mod97RunStep(s, 15, 2, 22);
  Mod97RunStep(s, 16, 22, 27);
  Mod97RunStep(s, 17, 27, 4);
  Mod97RunStep(s, 18, 4, 48);
  Mod97RunStep(s, 19, 48, 1);
  Mod97RunFinish(s, 20, 1);
  assert mod97Run(s, 0, 0) == 1;
  assert leiShape(s);
}

function dayKey(s: seq<char>): MaybeStr
{
  if |s| >= 10 && isDigit(s[0]) && isDigit(s[1]) && isDigit(s[2]) && isDigit(s[3]) &&
     s[4] == '-' && isDigit(s[5]) && isDigit(s[6]) && s[7] == '-' &&
     isDigit(s[8]) && isDigit(s[9])
  then JustStr(s[0..10]) else NoStr
}

function maybeStrOr(v: MaybeStr, d: seq<char>): seq<char>
{
  match v
  case NoStr => d
  case JustStr(s) => s
}

// Lexicographic order on strings by character code, like the kernel's JS string compare.
// Dafny's < and <= on seq<char> are the prefix order, not lexicographic order.
function lexLess(a: seq<char>, b: seq<char>): bool
  decreases |a| + |b|
{
  if |a| == 0 then |b| > 0
  else if |b| == 0 then false
  else if a[0] != b[0] then (a[0] as int) < (b[0] as int)
  else lexLess(a[1..], b[1..])
}

function lexLeq(a: seq<char>, b: seq<char>): bool
{
  !lexLess(b, a)
}

function overlap(aS: MaybeStr, aE: MaybeStr, bS: MaybeStr, bE: MaybeStr): bool
{
  var aStart := maybeStrOr(aS, "0000-00-00");
  var aEnd := maybeStrOr(aE, "9999-99-99");
  var bs := maybeStrOr(bS, "0000-00-00");
  var be := maybeStrOr(bE, "9999-99-99");
  lexLess(aStart, be) && lexLess(bs, aEnd)
}

datatype Edge = Edge(to: seq<char>, index: int)

function edgesFor(rs: seq<Rel>, node: seq<char>, i: nat): seq<Edge>
  decreases |rs| - i
{
  if i >= |rs| then []
  else
    var r := rs[i];
    if r.typ == DIRECT_PARENT && r.status != "INACTIVE" && r.start == node
      then [Edge(r.end, r.index)] + edgesFor(rs, node, i + 1)
      else edgesFor(rs, node, i + 1)
}

function allEdges(rs: seq<Rel>, node: seq<char>): seq<Edge>
{
  edgesFor(rs, node, 0)
}

function distinctStarts(rs: seq<Rel>, i: nat): seq<seq<char>>
  decreases |rs| - i
{
  if i >= |rs| then []
  else
    var r := rs[i];
    var rest := distinctStarts(rs, i + 1);
    if r.typ == DIRECT_PARENT && r.status != "INACTIVE" && !member(r.start, rest)
      then [r.start] + rest
      else rest
}

function insertSorted(x: seq<char>, xs: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then [x]
  else if lexLeq(x, xs[0]) then [x] + xs
  else [xs[0]] + insertSorted(x, xs[1..])
}

function sortOrigins(xs: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then [] else insertSorted(xs[0], sortOrigins(xs[1..]))
}

function originsOf(rs: seq<Rel>): seq<seq<char>>
{
  sortOrigins(distinctStarts(rs, 0))
}

datatype Frame = Frame(node: seq<char>, path: seq<seq<char>>)
datatype WalkRes = WalkRes(path: seq<seq<char>>, found: bool, index: int)

function inPath(node: seq<char>, path: seq<seq<char>>): bool
  decreases |path|
{
  if |path| == 0 then false else node == path[0] || inPath(node, path[1..])
}

function joinPath(path: seq<seq<char>>): seq<char>
  decreases |path|
{
  if |path| == 0 then ""
  else if |path| == 1 then path[0]
  else path[0] + " -> " + joinPath(path[1..])
}

function pushEdges(rs: seq<Rel>, es: seq<Edge>, path: seq<seq<char>>,
                   stack: seq<Frame>, fuel: nat): WalkRes
  decreases fuel
{
  if fuel == 0 then WalkRes([], false, 0)
  else if |es| == 0 then walkStack(rs, stack, fuel - 1)
  else
    var e := es[0];
    if inPath(e.to, path) then WalkRes(path + [e.to], true, e.index)
    else pushEdges(rs, es[1..], path, stack + [Frame(e.to, path + [e.to])], fuel - 1)
}

function processFrame(rs: seq<Rel>, f: Frame, rest: seq<Frame>, fuel: nat): WalkRes
  decreases fuel
{
  if fuel == 0 then WalkRes([], false, 0)
  else pushEdges(rs, allEdges(rs, f.node), f.path, rest, fuel - 1)
}

function walkStack(rs: seq<Rel>, stack: seq<Frame>, fuel: nat): WalkRes
  decreases fuel
{
  if |stack| == 0 || fuel == 0 then WalkRes([], false, 0)
  else
    var f := stack[|stack| - 1];
    processFrame(rs, f, stack[..|stack| - 1], fuel - 1)
}

function walkOrigins(rs: seq<Rel>, origins: seq<seq<char>>, i: nat, fuel: nat): WalkRes
  decreases |origins| - i
{
  if i >= |origins| then WalkRes([], false, 0)
  else
    var r := walkStack(rs, [Frame(origins[i], [origins[i]])], fuel);
    if r.found then r else walkOrigins(rs, origins, i + 1, fuel)
}

function cycleOf(subject: seq<char>, rs: seq<Rel>): WalkRes
{
  if |subject| > 0 then
    var r0 := walkStack(rs, [Frame(subject, [subject])], FUEL);
    if r0.found then r0 else walkOrigins(rs, originsOf(rs), 0, FUEL)
  else
    walkOrigins(rs, originsOf(rs), 0, FUEL)
}

function cyclePathOf(subject: seq<char>, rs: seq<Rel>): seq<seq<char>>
{
  var c := cycleOf(subject, rs);
  if c.found then c.path else []
}

function nodeViolations(subject: seq<char>, subjectValid: bool, rs: seq<Rel>, i: nat): seq<Violation>
  decreases |rs| - i
{
  var head := if i == 0 && |subject| > 0 && !subjectValid then
    [Violation("INVALID_NODE_LEI", "Subject LEI " + subject + " fails the ISO 17442 mod-97 check.", NoInt)]
    else [];
  if i >= |rs| then head
  else
    var r := rs[i];
    var s1 := if |r.start| == 0 then
      [Violation("INVALID_NODE_LEI", "Record " + intChars(r.index) + " startNode.nodeId is empty.", JustInt(r.index))]
      else if !leiValid(r.start) then
      [Violation("INVALID_NODE_LEI", "Record " + intChars(r.index) + " startNode.nodeId " + r.start + " fails the ISO 17442 mod-97 check.", JustInt(r.index))]
      else [];
    var s2 := if |r.end| == 0 then
      [Violation("INVALID_NODE_LEI", "Record " + intChars(r.index) + " endNode.nodeId is empty.", JustInt(r.index))]
      else if !leiValid(r.end) then
      [Violation("INVALID_NODE_LEI", "Record " + intChars(r.index) + " endNode.nodeId " + r.end + " fails the ISO 17442 mod-97 check.", JustInt(r.index))]
      else [];
    head + s1 + s2 + nodeViolations(subject, subjectValid, rs, i + 1)
}

function invalidLeisOf(subject: seq<char>, subjectValid: bool, rs: seq<Rel>, i: nat): seq<seq<char>>
  decreases |rs| - i
{
  var head := if i == 0 && |subject| > 0 && !subjectValid then [subject] else [];
  if i >= |rs| then head
  else
    var r := rs[i];
    var s1 := if |r.start| == 0 then ["(empty)"] else if !leiValid(r.start) then [r.start] else [];
    var s2 := if |r.end| == 0 then ["(empty)"] else if !leiValid(r.end) then [r.end] else [];
    head + s1 + s2 + invalidLeisOf(subject, subjectValid, rs, i + 1)
}

function cycleViolationOf(subject: seq<char>, rs: seq<Rel>): seq<Violation>
{
  var c := cycleOf(subject, rs);
  if !c.found || |c.path| == 0 then []
  else
    var last := c.path[|c.path| - 1];
    [Violation("PARENT_CYCLE_DETECTED",
      "Walking " + DIRECT_PARENT + " edges revisits " + last + ": " + joinPath(c.path),
      JustInt(c.index))]
}

function exceptionViolations(rs: seq<Rel>, i: nat): seq<Violation>
  decreases |rs| - i
{
  if i >= |rs| then []
  else
    var r := rs[i];
    var tail := exceptionViolations(rs, i + 1);
    if |r.exception| == 0 || member(r.exception, CURRENT_CODES) then tail
    else if member(r.exception, DEPRECATED_CODES) then tail
    else
      [Violation("UNRECOGNIZED_EXCEPTION_CODE",
        "Record " + intChars(r.index) + " carries exception code \"" + r.exception +
        "\", which is not a published GLEIF category in " + TABLE_VERSION + ".",
        JustInt(r.index))] + tail
}

function unrecognizedOf(rs: seq<Rel>, i: nat): seq<seq<char>>
  decreases |rs| - i
{
  if i >= |rs| then []
  else
    var r := rs[i];
    var tail := unrecognizedOf(rs, i + 1);
    if |r.exception| == 0 || member(r.exception, CURRENT_CODES) || member(r.exception, DEPRECATED_CODES)
      then tail else [r.exception] + tail
}

function deprecatedOf(rs: seq<Rel>, i: nat): seq<seq<char>>
  decreases |rs| - i
{
  if i >= |rs| then []
  else
    var r := rs[i];
    var tail := deprecatedOf(rs, i + 1);
    if |r.exception| > 0 && member(r.exception, DEPRECATED_CODES) then [r.exception] + tail else tail
}

function tripleOf(r: Rel): seq<char>
{
  r.start + " -> " + r.end + " (" + r.typ + ")"
}

function activeAt(rs: seq<Rel>, i: nat): seq<Rel>
  decreases |rs| - i
{
  if i >= |rs| then []
  else
    var r := rs[i];
    if r.status == "ACTIVE" then [r] + activeAt(rs, i + 1) else activeAt(rs, i + 1)
}

function duplicateViolations(active: seq<Rel>, i: nat, j: nat): seq<Violation>
  decreases |active| - i, |active| - j
{
  if i >= |active| then []
  else if j >= |active| then duplicateViolations(active, i + 1, i + 2)
  else
    var a := active[i];
    var b := active[j];
    var same := a.start == b.start && a.end == b.end && a.typ == b.typ &&
      overlap(dayKey(a.startDate), dayKey(a.endDate), dayKey(b.startDate), dayKey(b.endDate));
    var here := if same then
      [Violation("DUPLICATE_ACTIVE_RELATIONSHIP",
        "Records " + intChars(a.index) + " and " + intChars(b.index) +
        " are both ACTIVE for " + tripleOf(a) + " with overlapping validity periods.",
        JustInt(b.index))]
      else [];
    here + duplicateViolations(active, i, j + 1)
}

function duplicateTriplesOf(active: seq<Rel>, i: nat, j: nat): seq<seq<char>>
  decreases |active| - i, |active| - j
{
  if i >= |active| then []
  else if j >= |active| then duplicateTriplesOf(active, i + 1, i + 2)
  else
    var a := active[i];
    var b := active[j];
    var same := a.start == b.start && a.end == b.end && a.typ == b.typ &&
      overlap(dayKey(a.startDate), dayKey(a.endDate), dayKey(b.startDate), dayKey(b.endDate));
    var here := if same then [tripleOf(a)] else [];
    here + duplicateTriplesOf(active, i, j + 1)
}

function allViolations(subject: seq<char>, subjectValid: bool, rs: seq<Rel>): seq<Violation>
{
  nodeViolations(subject, subjectValid, rs, 0) +
  cycleViolationOf(subject, rs) +
  exceptionViolations(rs, 0) +
  duplicateViolations(activeAt(rs, 0), 0, 1)
}

lemma ViolationCounts(
  subject: seq<char>, subjectValid: bool, rs: seq<Rel>,
  nodeN: int, cycleN: int, exceptionN: int, duplicateN: int
)
  requires nodeN == |nodeViolations(subject, subjectValid, rs, 0)|
  requires cycleN == |cycleViolationOf(subject, rs)|
  requires exceptionN == |exceptionViolations(rs, 0)|
  requires duplicateN == |duplicateViolations(activeAt(rs, 0), 0, 1)|
  ensures nodeN + cycleN + exceptionN + duplicateN == |allViolations(subject, subjectValid, rs)|
{
}

function invRows(nodeN: int, cycleN: int, exceptionN: int, duplicateN: int): seq<InvRow>
{
  [InvRow("node_lei_validity", "INVALID_NODE_LEI", nodeN == 0, NODE_DETAIL),
   InvRow("no_direct_parent_cycle", "PARENT_CYCLE_DETECTED", cycleN == 0, CYCLE_DETAIL),
   InvRow("exception_code_well_formed", "UNRECOGNIZED_EXCEPTION_CODE", exceptionN == 0,
          EXCEPTION_DETAIL_PREFIX + TABLE_VERSION + "."),
   InvRow("no_overlapping_active_duplicates", "DUPLICATE_ACTIVE_RELATIONSHIP",
          duplicateN == 0, DUPLICATE_DETAIL)]
}

function subjectMaybe(subject: seq<char>): MaybeStr
{
  if |subject| == 0 then NoStr else JustStr(subject)
}

function subjectValidMaybe(subject: seq<char>): MaybeBool
{
  if |subject| == 0 then NoBool else JustBool(leiValid(subject))
}

function isTrimChar(c: char): bool
{
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 160 || n == 5760 || (8192 <= n <= 8202) || n == 8232 || n == 8233 || n == 8239 || n == 8287 || n == 12288 || n == 65279
}

function trimStr(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if isTrimChar(s[0]) then trimStr(s[1..])
  else if isTrimChar(s[|s| - 1]) then trimStr(s[..|s| - 1])
  else s
}

function upperChar(c: char): char
{
  if 'a' <= c <= 'z' then ((c as int) - 32) as char else c
}

function upperAscii(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s else [upperChar(s[0])] + upperAscii(s[1..])
}

function normRel(r: Rel): Rel
{
  Rel(r.index,
      upperAscii(trimStr(r.start)),
      upperAscii(trimStr(r.end)),
      upperAscii(trimStr(r.typ)),
      upperAscii(trimStr(r.status)),
      trimStr(r.startDate),
      trimStr(r.endDate),
      upperAscii(trimStr(r.exception)))
}

datatype RawRel = RawRel(start: MaybeStr, end: MaybeStr, typ: MaybeStr, status: MaybeStr, startDate: MaybeStr, endDate: MaybeStr, exception: MaybeStr)

function Text(v: MaybeStr): seq<char>
{
  maybeStrOr(v, "")
}

function normRels(rs: seq<RawRel>): seq<Rel>
  ensures |normRels(rs)| == |rs|
  decreases |rs|
{
  if |rs| == 0 then []
  else
    var r := rs[|rs| - 1];
    normRels(rs[..|rs| - 1]) + [normRel(Rel(|rs|, Text(r.start), Text(r.end), Text(r.typ), Text(r.status), Text(r.startDate), Text(r.endDate), Text(r.exception)))]
}

function NormSubject(s: MaybeStr): seq<char>
{
  upperAscii(trimStr(Text(s)))
}

predicate Plain(v: MaybeStr)
{
  var s := trimStr(Text(v));
  forall i | 0 <= i < |s| :: (s[i] as int) < 128
}

// the tool walks every parent path; the model bounds the record count
predicate InDomain(subject: MaybeStr, rs: seq<RawRel>)
{
  |rs| <= 24 && Plain(subject) &&
  forall i | 0 <= i < |rs| :: Plain(rs[i].start) && Plain(rs[i].end) && Plain(rs[i].typ) && Plain(rs[i].status) && Plain(rs[i].exception)
}

method TwinCompute(rawSubject: MaybeStr, rawRels: seq<RawRel>) returns (ood: bool, o: OutFull)
  ensures ood == !InDomain(rawSubject, rawRels)
  ensures o.subject_lei == subjectMaybe(NormSubject(rawSubject))
  ensures o.subject_lei_valid == subjectValidMaybe(NormSubject(rawSubject))
  ensures o.record_count == |rawRels|
  ensures o.records_assessed == (|rawRels| > 0)
  ensures o.violation_count == |allViolations(NormSubject(rawSubject), leiValid(NormSubject(rawSubject)), normRels(rawRels))|
  ensures o.consistent == (if |rawRels| > 0 then JustBool(o.violation_count == 0) else NoBool)
  ensures o.violations == allViolations(NormSubject(rawSubject), leiValid(NormSubject(rawSubject)), normRels(rawRels))
  ensures o.invariant_results == invRows(|nodeViolations(NormSubject(rawSubject), leiValid(NormSubject(rawSubject)), normRels(rawRels), 0)|, |cycleViolationOf(NormSubject(rawSubject), normRels(rawRels))|, |exceptionViolations(normRels(rawRels), 0)|, |duplicateViolations(activeAt(normRels(rawRels), 0), 0, 1)|)
  ensures o.invalid_node_leis == invalidLeisOf(NormSubject(rawSubject), leiValid(NormSubject(rawSubject)), normRels(rawRels), 0)
  ensures o.cycle_path == cyclePathOf(NormSubject(rawSubject), normRels(rawRels))
  ensures o.unrecognized_exception_codes == unrecognizedOf(normRels(rawRels), 0)
  ensures o.deprecated_exception_codes == deprecatedOf(normRels(rawRels), 0)
  ensures o.duplicate_active_triples == duplicateTriplesOf(activeAt(normRels(rawRels), 0), 0, 1)
  ensures o.exception_table_version == TABLE_VERSION && o.exception_table_source == TABLE_SOURCE
  ensures o.recognized_exception_codes_current == CURRENT_CODES && o.recognized_exception_codes_deprecated == DEPRECATED_CODES
  ensures o.scope_note == SCOPE_NOTE && o.pii_note == PII_NOTE
{
  ood := !InDomain(rawSubject, rawRels);
  o := Assemble(NormSubject(rawSubject), normRels(rawRels));
}

method TwinComputeFull(rawSubject: MaybeStr, rawRels: seq<RawRel>) returns (ood: bool, o: OutFull)
{
  ood, o := TwinCompute(rawSubject, rawRels);
}

method AssertSpec(rawSubject: MaybeStr, rawRels: seq<RawRel>)
{
  var ood, o := TwinCompute(rawSubject, rawRels);
  assert ood == !InDomain(rawSubject, rawRels);
  assert o.subject_lei == subjectMaybe(NormSubject(rawSubject));
  assert o.subject_lei_valid == subjectValidMaybe(NormSubject(rawSubject));
  assert o.record_count == |rawRels|;
  assert o.records_assessed == (|rawRels| > 0);
  assert o.violation_count == |allViolations(NormSubject(rawSubject), leiValid(NormSubject(rawSubject)), normRels(rawRels))|;
  assert o.consistent == (if |rawRels| > 0 then JustBool(o.violation_count == 0) else NoBool);
  assert o.violations == allViolations(NormSubject(rawSubject), leiValid(NormSubject(rawSubject)), normRels(rawRels));
  assert o.invariant_results == invRows(|nodeViolations(NormSubject(rawSubject), leiValid(NormSubject(rawSubject)), normRels(rawRels), 0)|, |cycleViolationOf(NormSubject(rawSubject), normRels(rawRels))|, |exceptionViolations(normRels(rawRels), 0)|, |duplicateViolations(activeAt(normRels(rawRels), 0), 0, 1)|);
  assert o.invalid_node_leis == invalidLeisOf(NormSubject(rawSubject), leiValid(NormSubject(rawSubject)), normRels(rawRels), 0);
  assert o.cycle_path == cyclePathOf(NormSubject(rawSubject), normRels(rawRels));
  assert o.unrecognized_exception_codes == unrecognizedOf(normRels(rawRels), 0);
  assert o.deprecated_exception_codes == deprecatedOf(normRels(rawRels), 0);
  assert o.duplicate_active_triples == duplicateTriplesOf(activeAt(normRels(rawRels), 0), 0, 1);
  assert o.exception_table_version == TABLE_VERSION && o.exception_table_source == TABLE_SOURCE;
  assert o.recognized_exception_codes_current == CURRENT_CODES && o.recognized_exception_codes_deprecated == DEPRECATED_CODES;
  assert o.scope_note == SCOPE_NOTE && o.pii_note == PII_NOTE;
}

lemma CleanNodeFacts(rs: seq<Rel>)
  requires rs == [Rel(1, "529900T8BM49AURSDO55", "7LTWFZYICNSX8D621K86",
                     "IS_DIRECTLY_CONSOLIDATED_BY", "ACTIVE", "2020-01-01", "",
                     "NON_PUBLIC")]
  ensures nodeViolations("529900T8BM49AURSDO55", leiValid("529900T8BM49AURSDO55"), rs, 0) == []
  ensures invalidLeisOf("529900T8BM49AURSDO55", leiValid("529900T8BM49AURSDO55"), rs, 0) == []
{
  ConcreteLeiValidA();
  ConcreteLeiValidB();
}

lemma CleanCycleFacts(rs: seq<Rel>)
  requires rs == [Rel(1, "529900T8BM49AURSDO55", "7LTWFZYICNSX8D621K86",
                     "IS_DIRECTLY_CONSOLIDATED_BY", "ACTIVE", "2020-01-01", "",
                     "NON_PUBLIC")]
  ensures cycleViolationOf("529900T8BM49AURSDO55", rs) == []
  ensures cyclePathOf("529900T8BM49AURSDO55", rs) == []
{
  var cleanRs := [Rel(1, "529900T8BM49AURSDO55", "7LTWFZYICNSX8D621K86",
                      "IS_DIRECTLY_CONSOLIDATED_BY", "ACTIVE", "2020-01-01", "",
                      "NON_PUBLIC")];
  assert rs == cleanRs;
  assert cycleOf("529900T8BM49AURSDO55", cleanRs) == WalkRes([], false, 0);
  assert cycleViolationOf("529900T8BM49AURSDO55", cleanRs) == [];
  assert cyclePathOf("529900T8BM49AURSDO55", cleanRs) == [];
  assert cycleOf("529900T8BM49AURSDO55", rs) == WalkRes([], false, 0);
  assert cycleViolationOf("529900T8BM49AURSDO55", rs) == [];
  assert cyclePathOf("529900T8BM49AURSDO55", rs) == [];
}

lemma CleanExcFacts(rs: seq<Rel>)
  requires rs == [Rel(1, "529900T8BM49AURSDO55", "7LTWFZYICNSX8D621K86",
                     "IS_DIRECTLY_CONSOLIDATED_BY", "ACTIVE", "2020-01-01", "",
                     "NON_PUBLIC")]
  ensures exceptionViolations(rs, 0) == []
  ensures unrecognizedOf(rs, 0) == []
  ensures deprecatedOf(rs, 0) == []
{
}

lemma CleanDupFacts(rs: seq<Rel>)
  requires rs == [Rel(1, "529900T8BM49AURSDO55", "7LTWFZYICNSX8D621K86",
                     "IS_DIRECTLY_CONSOLIDATED_BY", "ACTIVE", "2020-01-01", "",
                     "NON_PUBLIC")]
  ensures duplicateViolations(activeAt(rs, 0), 0, 1) == []
  ensures duplicateTriplesOf(activeAt(rs, 0), 0, 1) == []
{
}

method WitnessRecord()
{
  var rs := [Rel(1, "529900T8BM49AURSDO55", "529900T8BM49AURSDO55",
                 "IS_DIRECTLY_CONSOLIDATED_BY", "ACTIVE", "2020-01-01", "",
                 "NON_PUBLIC")];
  var o := Assemble("529900T8BM49AURSDO55", rs);
  assert o.record_count == 1;
  assert o.records_assessed;
  assert o.violation_count == |o.violations|;
  assert |o.invariant_results| == 4;
  assert o.exception_table_version == TABLE_VERSION;
  assert o.scope_note == SCOPE_NOTE;
}

method WitnessCleanShape()
{
  var cleanRs := [Rel(1, "529900T8BM49AURSDO55", "7LTWFZYICNSX8D621K86",
                      "IS_DIRECTLY_CONSOLIDATED_BY", "ACTIVE", "2020-01-01", "",
                      "NON_PUBLIC")];
  var t := Assemble("529900T8BM49AURSDO55", cleanRs);
  assert t.subject_lei == subjectMaybe("529900T8BM49AURSDO55");
  assert t.subject_lei_valid == subjectValidMaybe("529900T8BM49AURSDO55");
  assert t.record_count == 1;
  assert t.records_assessed;
}

method WitnessCleanCount()
{
  var cleanRs := [Rel(1, "529900T8BM49AURSDO55", "7LTWFZYICNSX8D621K86",
                      "IS_DIRECTLY_CONSOLIDATED_BY", "ACTIVE", "2020-01-01", "",
                      "NON_PUBLIC")];
  var t := Assemble("529900T8BM49AURSDO55", cleanRs);
  CleanNodeFacts(cleanRs);
  CleanCycleFacts(cleanRs);
  CleanExcFacts(cleanRs);
  CleanDupFacts(cleanRs);
  assert t.violation_count == 0;
  assert t.consistent == JustBool(true);
}

method WitnessCleanInv()
{
  var cleanRs := [Rel(1, "529900T8BM49AURSDO55", "7LTWFZYICNSX8D621K86",
                      "IS_DIRECTLY_CONSOLIDATED_BY", "ACTIVE", "2020-01-01", "",
                      "NON_PUBLIC")];
  var t := Assemble("529900T8BM49AURSDO55", cleanRs);
  CleanNodeFacts(cleanRs);
  CleanCycleFacts(cleanRs);
  CleanExcFacts(cleanRs);
  CleanDupFacts(cleanRs);
  assert t.invariant_results == invRows(0, 0, 0, 0);
  assert |t.invariant_results| == 4;
}

method WitnessCleanLists()
{
  var cleanRs := [Rel(1, "529900T8BM49AURSDO55", "7LTWFZYICNSX8D621K86",
                      "IS_DIRECTLY_CONSOLIDATED_BY", "ACTIVE", "2020-01-01", "",
                      "NON_PUBLIC")];
  var t := Assemble("529900T8BM49AURSDO55", cleanRs);
  CleanNodeFacts(cleanRs);
  CleanCycleFacts(cleanRs);
  CleanExcFacts(cleanRs);
  CleanDupFacts(cleanRs);
  assert t.invalid_node_leis == [];
  assert t.cycle_path == [];
  assert t.unrecognized_exception_codes == [];
  assert t.deprecated_exception_codes == [];
  assert t.duplicate_active_triples == [];
}

method TwinWitness()
{
  WitnessRecord();
  WitnessCleanShape();
  WitnessCleanCount();
  WitnessCleanInv();
  WitnessCleanLists();
}
