// Target: art-564-ucp-checkout-payload-lint
// Mechanical proof model; no human wrote the spec.
// exact values: strings are seq<char>, a nullable declared version is OptStr,
// and all counters are int. NO float types anywhere. The leaf checks now live
// in Dafny; the driver only supplies tagged JSON value kinds.
// Clause ids: SPEC S1-S21 kept; S22 and above added.

const PINNED_TAG: seq<char> := "v2026-04-08"
const PINNED_SOURCE: seq<char> := "https://github.com/Universal-Commerce-Protocol/ucp/tree/v2026-04-08/source/schemas/shopping/checkout.json"
const NOTE: seq<char> := "Deterministic, verify-only structural lint of a caller-supplied UCP checkout resource against the schema pinned at tag v2026-04-08 of github.com/Universal-Commerce-Protocol/ucp. Never fetches a live spec version and never contacts a UCP/ACP endpoint. UCP composes with AP2 (Google developer blog) and is not presented here as a competitor to ACP or AP2."
const MISSING_NOTE: seq<char> := "Verify-only UCP checkout-resource lint against the pinned v2026-04-08 schema. Never contacts a UCP/ACP endpoint."

datatype OptStr = NoStr | Str(s: seq<char>)

function errorsOf(
  topMissing: int, versionAbsent: bool, statusInvalid: bool,
  currencyInvalid: bool, linksNotArray: bool, idInvalid: bool,
  lineItemsNotArray: bool, lineItemErrors: int,
  totalsNotArray: bool, totalErrors: int
): int
{
  topMissing + (if versionAbsent then 1 else 0) +
  (if statusInvalid then 1 else 0) + (if currencyInvalid then 1 else 0) +
  (if linksNotArray then 1 else 0) + (if idInvalid then 1 else 0) +
  (if lineItemsNotArray then 1 else 0) + lineItemErrors +
  (if totalsNotArray then 1 else 0) + totalErrors
}

function warningsOf(
  versionUnknown: bool, lineItemsEmpty: bool,
  lineItemWarnings: int, totalWarnings: int
): int
{
  (if versionUnknown then 1 else 0) + (if lineItemsEmpty then 1 else 0) +
  lineItemWarnings + totalWarnings
}

function verdictOf(version: seq<char>, versionKnown: bool, errs: int): seq<char>
{
  if |version| == 0 || !versionKnown then "UNKNOWN_VERSION"
  else if errs > 0 then "NONCONFORMANT"
  else "CONFORMANT"
}

function versionUnknown(version: seq<char>): bool
{
  |version| > 0 && !(version == "2026-01-11" || version == "2026-01-23" || version == "2026-04-08")
}

datatype Out = Out(
  verdict: seq<char>,
  versionDeclared: OptStr,
  pinnedTag: seq<char>,
  pinnedSource: seq<char>,
  findingCount: int,
  errorCount: int,
  warningCount: int,
  note: seq<char>
)

lemma CountBounds(
  topMissing: int, versionAbsent: bool, statusInvalid: bool,
  currencyInvalid: bool, linksNotArray: bool, idInvalid: bool,
  lineItemsNotArray: bool, lineItemErrors: int,
  totalsNotArray: bool, totalErrors: int,
  versionUnknown: bool, lineItemsEmpty: bool,
  lineItemWarnings: int, totalWarnings: int
)
  requires topMissing >= 0 && lineItemErrors >= 0 && totalErrors >= 0
  requires lineItemWarnings >= 0 && totalWarnings >= 0
  ensures 0 <= errorsOf(topMissing, versionAbsent, statusInvalid, currencyInvalid, linksNotArray,
                       idInvalid, lineItemsNotArray, lineItemErrors, totalsNotArray, totalErrors)
  ensures 0 <= warningsOf(versionUnknown, lineItemsEmpty, lineItemWarnings, totalWarnings)
  ensures errorsOf(topMissing, versionAbsent, statusInvalid, currencyInvalid, linksNotArray,
                   idInvalid, lineItemsNotArray, lineItemErrors, totalsNotArray, totalErrors) +
          warningsOf(versionUnknown, lineItemsEmpty, lineItemWarnings, totalWarnings) >=
          errorsOf(topMissing, versionAbsent, statusInvalid, currencyInvalid, linksNotArray,
                   idInvalid, lineItemsNotArray, lineItemErrors, totalsNotArray, totalErrors)
{
}

method TwinCompute(
  version: seq<char>,
  versionKnown: bool,
  topMissing: int,
  versionAbsent: bool,
  statusInvalid: bool,
  currencyInvalid: bool,
  linksNotArray: bool,
  idInvalid: bool,
  lineItemsNotArray: bool,
  lineItemsEmpty: bool,
  lineItemErrors: int,
  lineItemWarnings: int,
  totalsNotArray: bool,
  totalErrors: int,
  totalWarnings: int
) returns (o: Out)
  requires topMissing >= 0 && lineItemErrors >= 0 && totalErrors >= 0
  requires lineItemWarnings >= 0 && totalWarnings >= 0
  requires versionKnown ==> version == "2026-01-11" || version == "2026-01-23" || version == "2026-04-08"
  requires versionAbsent == (|version| == 0)
  requires versionKnown == (version == "2026-01-11" || version == "2026-01-23" || version == "2026-04-08")
  // SPEC S1
  ensures o.errorCount == errorsOf(topMissing, versionAbsent, statusInvalid, currencyInvalid,
            linksNotArray, idInvalid, lineItemsNotArray, lineItemErrors, totalsNotArray, totalErrors)
  // SPEC S2
  ensures o.warningCount == warningsOf(versionUnknown(version), lineItemsEmpty, lineItemWarnings, totalWarnings)
  // SPEC S3
  ensures o.findingCount == o.errorCount + o.warningCount
  // SPEC S4
  ensures o.verdict == verdictOf(version, versionKnown, o.errorCount)
  // SPEC S5
  ensures (o.verdict == "CONFORMANT") == (|version| > 0 && versionKnown && o.errorCount == 0)
  // SPEC S6
  ensures (o.verdict == "UNKNOWN_VERSION") == (|version| == 0 || !versionKnown)
  // SPEC S7
  ensures (o.verdict == "NONCONFORMANT") == (|version| > 0 && versionKnown && o.errorCount > 0)
  // SPEC S8
  ensures o.versionDeclared == (if |version| == 0 then NoStr else Str(version))
  // SPEC S9
  ensures o.pinnedTag == PINNED_TAG
  // SPEC S10
  ensures o.pinnedSource == PINNED_SOURCE
  // SPEC S11
  ensures o.note == NOTE
  // SPEC S12
  ensures o.findingCount >= o.errorCount && o.findingCount >= o.warningCount
  // SPEC S13
  ensures 0 <= o.errorCount && 0 <= o.warningCount
  // SPEC S14
  ensures (|version| == 0) ==> o.errorCount >= 1
  // SPEC S15
  ensures (|version| > 0 && !versionKnown) ==> o.warningCount >= 1
{
  var errs: int := errorsOf(topMissing, versionAbsent, statusInvalid, currencyInvalid,
                   linksNotArray, idInvalid, lineItemsNotArray, lineItemErrors,
                   totalsNotArray, totalErrors);
  var warns: int := warningsOf(versionUnknown(version), lineItemsEmpty, lineItemWarnings, totalWarnings);
  var vd: OptStr := if |version| == 0 then NoStr else Str(version);
  if |version| == 0 {
    assert versionAbsent;
    assert errorsOf(topMissing, versionAbsent, statusInvalid, currencyInvalid, linksNotArray,
                    idInvalid, lineItemsNotArray, lineItemErrors, totalsNotArray, totalErrors) >= 1;
  } else if !versionKnown {
    assert versionUnknown(version);
    assert warningsOf(versionUnknown(version), lineItemsEmpty, lineItemWarnings, totalWarnings) >= 1;
  }
  CountBounds(topMissing, versionAbsent, statusInvalid, currencyInvalid, linksNotArray, idInvalid,
              lineItemsNotArray, lineItemErrors, totalsNotArray, totalErrors,
              versionUnknown(version), lineItemsEmpty, lineItemWarnings, totalWarnings);
  o := Out(verdictOf(version, versionKnown, errs), vd, PINNED_TAG, PINNED_SOURCE,
           errs + warns, errs, warns, NOTE);
}

// New method for the kernel's payload-absent early branch. The frozen
// clauses above stay in place; the new clauses cover this branch only.
method TwinComputeMissingPayload() returns (o: Out)
  // SPEC S16
  ensures o.verdict == "NONCONFORMANT"
  // SPEC S17
  ensures o.versionDeclared == NoStr
  // SPEC S18
  ensures o.pinnedTag == PINNED_TAG
  // SPEC S19
  ensures o.pinnedSource == PINNED_SOURCE
  // SPEC S20
  ensures o.findingCount == 1 && o.errorCount == 1 && o.warningCount == 0
  // SPEC S21
  ensures o.note == MISSING_NOTE
{
  o := Out("NONCONFORMANT", NoStr, PINNED_TAG, PINNED_SOURCE, 1, 1, 0, MISSING_NOTE);
}

method AssertSpec(
  version: seq<char>, versionKnown: bool, topMissing: int, versionAbsent: bool,
  statusInvalid: bool, currencyInvalid: bool, linksNotArray: bool, idInvalid: bool,
  lineItemsNotArray: bool, lineItemsEmpty: bool, lineItemErrors: int,
  lineItemWarnings: int, totalsNotArray: bool, totalErrors: int, totalWarnings: int
)
  requires topMissing >= 0 && lineItemErrors >= 0 && totalErrors >= 0
  requires lineItemWarnings >= 0 && totalWarnings >= 0
  requires versionKnown ==> version == "2026-01-11" || version == "2026-01-23" || version == "2026-04-08"
  requires versionAbsent == (|version| == 0)
  requires versionKnown == (version == "2026-01-11" || version == "2026-01-23" || version == "2026-04-08")
{
  var o := TwinCompute(version, versionKnown, topMissing, versionAbsent, statusInvalid,
             currencyInvalid, linksNotArray, idInvalid, lineItemsNotArray, lineItemsEmpty,
             lineItemErrors, lineItemWarnings, totalsNotArray, totalErrors, totalWarnings);
  assert o.errorCount == errorsOf(topMissing, versionAbsent, statusInvalid, currencyInvalid,
         linksNotArray, idInvalid, lineItemsNotArray, lineItemErrors, totalsNotArray, totalErrors);
  assert o.warningCount == warningsOf(versionUnknown(version), lineItemsEmpty, lineItemWarnings, totalWarnings);
  assert o.findingCount == o.errorCount + o.warningCount;
  assert o.verdict == verdictOf(version, versionKnown, o.errorCount);
  assert (o.verdict == "CONFORMANT") == (|version| > 0 && versionKnown && o.errorCount == 0);
  assert (o.verdict == "UNKNOWN_VERSION") == (|version| == 0 || !versionKnown);
  assert (o.verdict == "NONCONFORMANT") == (|version| > 0 && versionKnown && o.errorCount > 0);
  assert o.versionDeclared == (if |version| == 0 then NoStr else Str(version));
  assert o.pinnedTag == PINNED_TAG;
  assert o.pinnedSource == PINNED_SOURCE;
  assert o.note == NOTE;
  assert o.findingCount >= o.errorCount && o.findingCount >= o.warningCount;
  assert 0 <= o.errorCount && 0 <= o.warningCount;
  assert (|version| == 0) ==> o.errorCount >= 1;
  assert (|version| > 0 && !versionKnown) ==> o.warningCount >= 1;
  CountBounds(topMissing, versionAbsent, statusInvalid, currencyInvalid, linksNotArray, idInvalid,
              lineItemsNotArray, lineItemErrors, totalsNotArray, totalErrors,
              versionUnknown(version), lineItemsEmpty, lineItemWarnings, totalWarnings);
}

// Tagged JSON value kinds and the checkout record.

datatype FieldStr = FSAbsent | FSWrong | FSStr(s: seq<char>)
datatype FieldInt = FIAbsent | FIWrong | FIInt(n: int)
datatype FieldArr = FAAbsent | FAWrong | FAArr(n: int)
datatype FieldObj = FOAbsent | FOWrong | FOValid

datatype TotalEntry = TotalEntry(
  isObj: bool,
  typ: FieldStr,
  amount: FieldInt,
  displayTextPresent: bool
)

datatype LineItem = LineItem(
  isObj: bool,
  id: FieldStr,
  item: FieldObj,
  quantity: FieldInt,
  totals: FieldArr,
  totalEntries: seq<TotalEntry>
)

datatype Checkout = Checkout(
  ucp: FieldStr,
  id: FieldStr,
  lineItems: FieldArr,
  status: FieldStr,
  currency: FieldStr,
  totals: FieldArr,
  links: FieldArr,
  items: seq<LineItem>,
  totalEntries: seq<TotalEntry>
)

function countIf(b: bool): int { if b then 1 else 0 }

function memberStr(s: seq<char>, xs: seq<seq<char>>): bool
  decreases |xs|
{
  if |xs| == 0 then false else s == xs[0] || memberStr(s, xs[1..])
}

const KNOWN_VERSIONS: seq<seq<char>> := ["2026-01-11", "2026-01-23", "2026-04-08"]
const STATUS_ENUM: seq<seq<char>> := ["incomplete", "requires_escalation", "ready_for_complete",
                                      "complete_in_progress", "completed", "canceled"]
const TOTAL_TYPES: seq<seq<char>> := ["subtotal", "items_discount", "discount", "fulfillment",
                                      "tax", "fee", "total"]
const CHECKOUT_REQUIRED: seq<seq<char>> := ["ucp", "id", "line_items", "status",
                                            "currency", "totals", "links"]
const LINE_REQUIRED: seq<seq<char>> := ["id", "item", "quantity", "totals"]
const TOTAL_REQUIRED: seq<seq<char>> := ["type", "amount"]

function upperLetter(c: char): bool { 'A' <= c <= 'Z' }

function currencyValid(s: seq<char>): bool
{
  |s| == 3 && upperLetter(s[0]) && upperLetter(s[1]) && upperLetter(s[2])
}

function versionOf(co: Checkout): seq<char>
{
  match co.ucp
  case FSStr(s) => s
  case _ => ""
}

function versionKnownOf(co: Checkout): bool
{
  memberStr(versionOf(co), KNOWN_VERSIONS)
}

function versionAbsentOf(co: Checkout): bool
{
  match co.ucp
  case FSStr(s) => |s| == 0
  case _ => true
}

function topMissingOf(co: Checkout): int
{
  (if co.ucp == FSAbsent then 1 else 0) +
  (if co.id == FSAbsent then 1 else 0) +
  (if co.lineItems == FAAbsent then 1 else 0) +
  (if co.status == FSAbsent then 1 else 0) +
  (if co.currency == FSAbsent then 1 else 0) +
  (if co.totals == FAAbsent then 1 else 0) +
  (if co.links == FAAbsent then 1 else 0)
}

function statusInvalidOf(co: Checkout): bool
{
  match co.status
  case FSAbsent => false
  case FSWrong => true
  case FSStr(s) => !memberStr(s, STATUS_ENUM)
}

function currencyInvalidOf(co: Checkout): bool
{
  match co.currency
  case FSAbsent => false
  case FSWrong => true
  case FSStr(s) => !currencyValid(s)
}

function linksNotArrayOf(co: Checkout): bool
{
  match co.links
  case FAWrong => true
  case _ => false
}

function idInvalidOf(co: Checkout): bool
{
  match co.id
  case FSAbsent => false
  case FSWrong => true
  case FSStr(s) => |s| == 0
}

function lineItemsNotArrayOf(co: Checkout): bool
{
  match co.lineItems
  case FAWrong => true
  case _ => false
}

function lineItemsEmptyOf(co: Checkout): bool
{
  match co.lineItems
  case FAArr(n) => n == 0
  case _ => false
}

function totalsNotArrayOf(co: Checkout): bool
{
  match co.totals
  case FAWrong => true
  case _ => false
}

function quantityBad(q: FieldInt): bool
{
  match q
  case FIInt(n) => n < 1
  case _ => true
}

function totalTypeOf(e: TotalEntry): seq<char>
{
  match e.typ
  case FSStr(s) => s
  case _ => ""
}

function subtotalCount(es: seq<TotalEntry>, i: nat): int
  decreases |es| - i
{
  if i >= |es| then 0
  else (if totalTypeOf(es[i]) == "subtotal" then 1 else 0) + subtotalCount(es, i + 1)
}

function totalCount(es: seq<TotalEntry>, i: nat): int
  decreases |es| - i
{
  if i >= |es| then 0
  else (if totalTypeOf(es[i]) == "total" then 1 else 0) + totalCount(es, i + 1)
}

function entryErrors(es: seq<TotalEntry>, card: bool): int
{
  (if card && subtotalCount(es, 0) != 1 then 1 else 0) +
  (if card && totalCount(es, 0) != 1 then 1 else 0)
}

function totalEntryErrors(es: seq<TotalEntry>, i: nat): int
  decreases |es| - i
{
  if i >= |es| then 0
  else
    var e := es[i];
    var raw := countIf(e.typ == FSAbsent) + countIf(e.amount == FIAbsent) +
      (if e.typ == FSWrong then 1 else 0) +
      (match e.typ case FSStr(s) => countIf(|s| == 0) case _ => 0) +
      (if e.amount == FIWrong then 1 else 0);
    var structErrs := if !e.isObj then 1 else (if raw > 0 then 1 else 0);
    structErrs + totalEntryErrors(es, i + 1)
}

function totalEntryWarnings(es: seq<TotalEntry>, i: nat): int
  decreases |es| - i
{
  if i >= |es| then 0
  else
    var e := es[i];
    var t := totalTypeOf(e);
    var w := if e.isObj && |t| > 0 && !memberStr(t, TOTAL_TYPES) && !e.displayTextPresent then 1 else 0;
    w + totalEntryWarnings(es, i + 1)
}

function totalErrorsOf(es: seq<TotalEntry>, card: bool): int
{
  totalEntryErrors(es, 0) + (if card then entryErrors(es, true) else 0)
}

function totalWarningsOf(es: seq<TotalEntry>): int
{
  totalEntryWarnings(es, 0)
}

function lineItemErrors(lis: seq<LineItem>, i: nat): int
  decreases |lis| - i
{
  if i >= |lis| then 0
  else
    var li := lis[i];
    var e := if !li.isObj then 1 else
      countIf(li.id == FSAbsent) +
      countIf(li.item == FOAbsent || li.item == FOWrong) +
      countIf(li.quantity == FIAbsent || quantityBad(li.quantity)) +
      (match li.totals
        case FAWrong => 1
        case FAArr(n) => totalErrorsOf(li.totalEntries, false)
        case FAAbsent => 1);
    e + lineItemErrors(lis, i + 1)
}

function lineItemWarnings(lis: seq<LineItem>, i: nat): int
  decreases |lis| - i
{
  if i >= |lis| then 0
  else
    var li := lis[i];
    var w := match li.totals
      case FAArr(n) => totalWarningsOf(li.totalEntries)
      case _ => 0;
    w + lineItemWarnings(lis, i + 1)
}

function totalsErrorsOf(co: Checkout): int
{
  match co.totals
  case FAArr(n) => totalErrorsOf(co.totalEntries, true)
  case _ => 0
}

function errorsOfFull(co: Checkout): int
{
  errorsOf(topMissingOf(co), versionAbsentOf(co), statusInvalidOf(co),
           currencyInvalidOf(co), linksNotArrayOf(co), idInvalidOf(co),
           lineItemsNotArrayOf(co), lineItemErrors(co.items, 0),
           totalsNotArrayOf(co), totalsErrorsOf(co))
}

function warningsOfFull(co: Checkout): int
{
  warningsOf(versionUnknown(versionOf(co)), lineItemsEmptyOf(co),
             lineItemWarnings(co.items, 0), totalWarningsOf(co.totalEntries))
}

lemma TotalCountNonneg(es: seq<TotalEntry>, i: nat)
  requires i <= |es|
  ensures 0 <= totalEntryErrors(es, i) <= |es| - i
  ensures 0 <= totalEntryWarnings(es, i) <= |es| - i
  ensures 0 <= subtotalCount(es, i) <= |es| - i
  ensures 0 <= totalCount(es, i) <= |es| - i
  decreases |es| - i
{
  if i < |es| {
    TotalCountNonneg(es, i + 1);
    assert i + 1 <= |es|;
    assert |es| - (i + 1) == |es| - i - 1;
  }
}

lemma LineItemCountNonneg(lis: seq<LineItem>, i: nat)
  requires i <= |lis|
  ensures 0 <= lineItemErrors(lis, i)
  ensures 0 <= lineItemWarnings(lis, i)
  decreases |lis| - i
{
  if i < |lis| {
    TotalCountNonneg(lis[i].totalEntries, 0);
    LineItemCountNonneg(lis, i + 1);
  }
}

lemma FullCountNonneg(co: Checkout)
  ensures 0 <= topMissingOf(co)
  ensures 0 <= lineItemErrors(co.items, 0)
  ensures 0 <= lineItemWarnings(co.items, 0)
  ensures 0 <= totalErrorsOf(co.totalEntries, true)
  ensures 0 <= totalWarningsOf(co.totalEntries)
  ensures versionAbsentOf(co) == (|versionOf(co)| == 0)
  ensures versionKnownOf(co) == (versionOf(co) == "2026-01-11" ||
           versionOf(co) == "2026-01-23" || versionOf(co) == "2026-04-08")
{
  TotalCountNonneg(co.totalEntries, 0);
  LineItemCountNonneg(co.items, 0);
  assert versionAbsentOf(co) == (|versionOf(co)| == 0);
}

// Added: totalsErrorsOf is the cardinality-aware count used by errorsOfFull.
lemma TotalsErrorsNonneg(co: Checkout)
  ensures 0 <= totalsErrorsOf(co)
{
  match co.totals {
    case FAArr(n) => { TotalCountNonneg(co.totalEntries, 0); }
    case FAAbsent => {}
    case FAWrong => {}
  }
}

method TwinComputeFull(payloadPresent: bool, co: Checkout) returns (o: Out)
  // SPEC S22
  ensures !payloadPresent ==> o.verdict == "NONCONFORMANT"
  // SPEC S23
  ensures !payloadPresent ==> o.versionDeclared == NoStr
  // SPEC S24
  ensures !payloadPresent ==> o.findingCount == 1 && o.errorCount == 1 && o.warningCount == 0
  // SPEC S25
  ensures payloadPresent ==> o.versionDeclared ==
                             (if |versionOf(co)| == 0 then NoStr else Str(versionOf(co)))
  // SPEC S26
  ensures payloadPresent ==> o.errorCount == errorsOfFull(co)
  // SPEC S27
  ensures payloadPresent ==> o.warningCount == warningsOfFull(co)
  // SPEC S28
  ensures payloadPresent ==> o.findingCount == o.errorCount + o.warningCount
  // SPEC S29
  ensures payloadPresent ==> o.verdict == verdictOf(versionOf(co), versionKnownOf(co), o.errorCount)
  // SPEC S30
  ensures payloadPresent ==> (o.verdict == "CONFORMANT") ==
                             (|versionOf(co)| > 0 && versionKnownOf(co) && o.errorCount == 0)
  // SPEC S31
  ensures payloadPresent ==> (o.verdict == "UNKNOWN_VERSION") ==
                             (|versionOf(co)| == 0 || !versionKnownOf(co))
  // SPEC S32
  ensures payloadPresent ==> o.pinnedTag == PINNED_TAG && o.pinnedSource == PINNED_SOURCE &&
                             o.note == NOTE
  // SPEC S33
  ensures payloadPresent ==> (|versionOf(co)| == 0) ==> o.errorCount >= 1
  // SPEC S34
  ensures payloadPresent ==> (|versionOf(co)| > 0 && !versionKnownOf(co)) ==> o.warningCount >= 1
{
  if !payloadPresent {
    o := TwinComputeMissingPayload();
  } else {
    FullCountNonneg(co);
    TotalsErrorsNonneg(co);
    assert totalsErrorsOf(co) >= 0;
    o := TwinCompute(versionOf(co), versionKnownOf(co), topMissingOf(co),
                     versionAbsentOf(co), statusInvalidOf(co), currencyInvalidOf(co),
                     linksNotArrayOf(co), idInvalidOf(co), lineItemsNotArrayOf(co),
                     lineItemsEmptyOf(co), lineItemErrors(co.items, 0),
                     lineItemWarnings(co.items, 0), totalsNotArrayOf(co),
                     totalsErrorsOf(co),
                     totalWarningsOf(co.totalEntries));
    assert errorsOfFull(co) == errorsOf(topMissingOf(co), versionAbsentOf(co), statusInvalidOf(co),
             currencyInvalidOf(co), linksNotArrayOf(co), idInvalidOf(co),
             lineItemsNotArrayOf(co), lineItemErrors(co.items, 0), totalsNotArrayOf(co),
             totalsErrorsOf(co));
  }
}

method TwinWitness()
{
  var es := [TotalEntry(true, FSStr("subtotal"), FIInt(1000), false),
             TotalEntry(true, FSStr("total"), FIInt(1000), false)];
  var lis := [LineItem(true, FSStr("li-1"), FOValid, FIInt(1), FAArr(2), es)];
  var co := Checkout(FSStr("2026-04-08"), FSStr("co-1"), FAArr(1),
                     FSStr("completed"), FSStr("USD"), FAArr(2), FAArr(1), lis, es);
  var o := TwinComputeFull(true, co);
  assert subtotalCount(es, 0) == 1;
  assert totalCount(es, 0) == 1;
  assert totalEntryErrors(es, 0) == 0;
  assert totalEntryWarnings(es, 0) == 0;
  assert totalErrorsOf(es, true) == 0;
  assert totalWarningsOf(es) == 0;
  assert versionKnownOf(co);
  assert !versionAbsentOf(co);
  assert o.versionDeclared == Str("2026-04-08");
  assert topMissingOf(co) == 0;
  assert currencyValid("USD");
  assert memberStr("completed", STATUS_ENUM);
  assert !statusInvalidOf(co);
  assert !currencyInvalidOf(co);
  assert !linksNotArrayOf(co);
  assert !idInvalidOf(co);
  assert !lineItemsNotArrayOf(co);
  assert !totalsNotArrayOf(co);
  assert lineItemErrors(lis, 0) == 0;
  assert !versionUnknown(versionOf(co));
  assert !lineItemsEmptyOf(co);
  assert lineItemWarnings(lis, 0) == 0;
  assert errorsOfFull(co) == 0;
  assert warningsOfFull(co) == 0;
  assert o.errorCount == 0;
  assert o.warningCount == 0;
  assert o.findingCount == 0;
  assert o.verdict == "CONFORMANT";
  assert o.pinnedTag == PINNED_TAG;
  assert currencyValid("USD");
  var m := TwinComputeMissingPayload();
  assert m.verdict == "NONCONFORMANT";
  assert m.versionDeclared == NoStr;
  assert m.pinnedTag == PINNED_TAG;
  assert m.pinnedSource == PINNED_SOURCE;
  assert m.findingCount == 1 && m.errorCount == 1 && m.warningCount == 0;
  assert m.note == MISSING_NOTE;
}

method TwinWitnessMissingTotals()
{
  var es: seq<TotalEntry> := [];
  var lis := [LineItem(true, FSStr("li-1"), FOValid, FIInt(1), FAAbsent, es)];
  var co := Checkout(FSStr("2026-04-08"), FSStr("co-1"), FAArr(1),
                     FSAbsent, FSStr("USD"), FAAbsent, FAAbsent, lis, es);
  assert topMissingOf(co) == 3;
  assert lineItemErrors(lis, 0) == 1;
  assert totalsErrorsOf(co) == 0;
  assert !totalsNotArrayOf(co);
  assert errorsOfFull(co) == 4;
  var o := TwinComputeFull(true, co);
  assert o.errorCount == 4;
  assert versionKnownOf(co);
  assert !versionUnknown(versionOf(co));
  assert !lineItemsEmptyOf(co);
  assert lineItemWarnings(lis, 0) == 0;
  assert totalWarningsOf(es) == 0;
  assert warningsOfFull(co) == 0;
  assert o.warningCount == 0;
  assert o.findingCount == 4;
  assert o.verdict == "NONCONFORMANT";
}
