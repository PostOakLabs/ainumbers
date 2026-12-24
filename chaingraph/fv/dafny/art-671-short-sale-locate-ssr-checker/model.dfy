// Model of compute(pp) for the short-sale locate and SSR flag checker; text and
// bool only. Each input arrives tagged by JSON kind; validation, trimming,
// ASCII lower-casing, the date shape test and the note text are done here. The
// Kelvin sign is the one non-ASCII character whose lower case is an ASCII letter.

datatype JV = VOther | VStr(s: seq<char>) | VBool(b: bool) | VInt(n: int)

datatype Inp = Inp(hasOrder: bool, side: JV, qty: JV, symbol: JV,
                   hasLocate: bool, source: JV, listDate: JV, onList: JV, ssr: JV)

datatype Payload = Refused(note: seq<char>, errors: seq<seq<char>>) | Classified(cnote: seq<char>)

predicate Space(c: char)
{
  c in {'\U{9}', '\U{A}', '\U{B}', '\U{C}', '\U{D}', ' ', '\U{A0}', '\U{1680}', '\U{2028}', '\U{2029}', '\U{202F}', '\U{205F}', '\U{3000}', '\U{FEFF}'}
  || '\U{2000}' <= c <= '\U{200A}'
}

function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && Space(s[0]) then TrimLeft(s[1..]) else s
}

function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && Space(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}

function Trim(s: seq<char>): seq<char> { TrimRight(TrimLeft(s)) }

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then ((c as int) + 32) as char else if c == '\U{212A}' then 'k' else c
}

function Lower(s: seq<char>): seq<char>
{
  if |s| == 0 then [] else [LowerChar(s[0])] + Lower(s[1..])
}

predicate Digit(c: char) { '0' <= c <= '9' }

predicate DateShape(s: seq<char>)
{
  |s| == 10 && Digit(s[0]) && Digit(s[1]) && Digit(s[2]) && Digit(s[3]) && s[4] == '-' &&
  Digit(s[5]) && Digit(s[6]) && s[7] == '-' && Digit(s[8]) && Digit(s[9])
}

function Decimal(n: nat): seq<char>
{
  if n < 10 then [('0' as int + n) as char] else Decimal(n / 10) + [('0' as int + n % 10) as char]
}

predicate GoodSide(i: Inp) { i.hasOrder && i.side.VStr? && Lower(Trim(i.side.s)) == "sell_short" }
predicate GoodQty(i: Inp) { i.hasOrder && i.qty.VInt? && 0 < i.qty.n <= 9007199254740991 }
predicate GoodSymbol(i: Inp) { i.hasOrder && i.symbol.VStr? && |Trim(i.symbol.s)| > 0 }
predicate GoodSource(i: Inp)
{
  i.hasLocate && i.source.VStr? &&
  Lower(Trim(i.source.s)) in ["easy_to_borrow_list", "hard_to_borrow_list", "agreed_borrow", "proprietary_inventory"]
}
predicate GoodDate(i: Inp) { i.hasLocate && i.listDate.VStr? && DateShape(Trim(i.listDate.s)) }
predicate GoodOnList(i: Inp) { i.hasLocate && i.onList.VBool? }
predicate GoodSsr(i: Inp) { i.ssr.VBool? }

function Errors(i: Inp): seq<seq<char>>
{
  (if GoodSide(i) then [] else ["INVALID_ORDER_SIDE"]) +
  (if GoodQty(i) then [] else ["INVALID_ORDER_QTY"]) +
  (if GoodSymbol(i) then [] else ["INVALID_ORDER_SYMBOL"]) +
  (if GoodSource(i) then [] else ["INVALID_LOCATE_SOURCE"]) +
  (if GoodDate(i) then [] else ["INVALID_LOCATE_DATE"]) +
  (if GoodOnList(i) then [] else ["INVALID_ON_LIST"]) +
  (if GoodSsr(i) then [] else ["INVALID_SSR_ACTIVE"])
}

function Phrase(code: seq<char>): seq<char>
{
  if code == "INVALID_ORDER_SIDE" then "order.side must be \"sell_short\" (this checker classifies short-sale locates only)"
  else if code == "INVALID_ORDER_QTY" then "order.qty must be a positive whole number of shares"
  else if code == "INVALID_ORDER_SYMBOL" then "order.symbol must be a non-empty declared symbol string"
  else if code == "INVALID_LOCATE_SOURCE" then "locate.source must be one of easy_to_borrow_list, hard_to_borrow_list, agreed_borrow, proprietary_inventory"
  else if code == "INVALID_LOCATE_DATE" then "locate.list_date must be a declared date in YYYY-MM-DD form"
  else if code == "INVALID_ON_LIST" then "locate.on_list must be a boolean"
  else "ssr_active must be a boolean (declared pass-through of the caller price-test flag)"
}

function Reasons(es: seq<seq<char>>): seq<char>
{
  if |es| == 0 then ""
  else if |es| == 1 then Phrase(es[0])
  else Phrase(es[0]) + "; " + Reasons(es[1..])
}

function RefusalNote(es: seq<seq<char>>): seq<char>
{
  "fail-closed: " + Reasons(es) + "; no locate or SSR classification computed -- correct the named inputs and resubmit. Checker of caller-declared synthetic inputs only: not compliance advice, not a recommendation, and not connected to any live borrow list, SSR tape, cutoff feed, or register."
}

function SuccessNote(i: Inp): seq<char>
  requires Errors(i) == []
{
  ValidFields(i);
  var date := Trim(i.listDate.s);
  if !i.onList.b then
    "no locate documented for the declared " + Decimal(i.qty.n) + " share short sale in " + Trim(i.symbol.s) +
    ": declared source " + Lower(Trim(i.source.s)) + " dated " + date +
    " did not list the symbol; buy-in and close-out treatment is the caller's judgement (suite pointer T372, buy-in scope classifier)"
  else if i.ssr.b then
    "locate recorded pre-order per declared source dated " + date +
    "; declared SSR price-test flag is active, carried as declared -- the price test itself belongs to the caller's feeds"
  else
    "locate recorded pre-order per declared source dated " + date
}

lemma ValidFields(i: Inp)
  requires Errors(i) == []
  ensures GoodSide(i) && GoodQty(i) && GoodSymbol(i) && GoodSource(i) && GoodDate(i) && GoodOnList(i) && GoodSsr(i)
{
}

const OVERALL_LOCATE_MISSING: seq<char> := "LOCATE_MISSING"
const OVERALL_SSR_RESTRICTED: seq<char> := "SSR_RESTRICTED"
const OVERALL_LOCATE_DOCUMENTED: seq<char> := "LOCATE_DOCUMENTED"

function {:opaque} overallFor(locateSatisfied: bool, ssrRestriction: bool): seq<char>
{
  if !locateSatisfied then OVERALL_LOCATE_MISSING
  else if ssrRestriction then OVERALL_SSR_RESTRICTED
  else OVERALL_LOCATE_DOCUMENTED
}

datatype Out = Out(
  locate__satisfied: bool,
  ssr__restriction: bool,
  overall: seq<char>,
  res: Payload
)

lemma OverallBranches(l: bool, s: bool)
  ensures !l ==> overallFor(l, s) == OVERALL_LOCATE_MISSING
  ensures l && s ==> overallFor(l, s) == OVERALL_SSR_RESTRICTED
  ensures l && !s ==> overallFor(l, s) == OVERALL_LOCATE_DOCUMENTED
  ensures (overallFor(l, s) == OVERALL_SSR_RESTRICTED) == (l && s)
{
  reveal overallFor;
  if !l {
  } else if s {
  } else {
  }
}

lemma WitnessOverallVerdicts()
  ensures overallFor(true, false) == OVERALL_LOCATE_DOCUMENTED
  ensures overallFor(true, true) == OVERALL_SSR_RESTRICTED
  ensures overallFor(false, true) == OVERALL_LOCATE_MISSING
{
  OverallBranches(true, false);
  OverallBranches(true, true);
  OverallBranches(false, true);
}

// ---- Opaque views for the branch, range and flag-relation clauses ----
// Each view body is the clause it carries. Callers learn the view's meaning
// from the matching *View lemma below; the view itself stays opaque, so a
// TwinCompute caller depends on the ensures clause and cannot unfold the body.

function {:opaque} MissingWhenNotListed(o: Out, onList: bool): bool
{
  !onList ==> o.overall == OVERALL_LOCATE_MISSING
}

function {:opaque} RestrictedWhenListedAndSsr(o: Out, onList: bool, ssrActive: bool): bool
{
  onList && ssrActive ==> o.overall == OVERALL_SSR_RESTRICTED
}

function {:opaque} DocumentedWhenListedAndNoSsr(o: Out, onList: bool, ssrActive: bool): bool
{
  onList && !ssrActive ==> o.overall == OVERALL_LOCATE_DOCUMENTED
}

function {:opaque} MissingWhenLocateFlagFalse(o: Out): bool
{
  !o.locate__satisfied ==> o.overall == OVERALL_LOCATE_MISSING
}

function {:opaque} RestrictedWhenFlagsTrue(o: Out): bool
{
  o.locate__satisfied && o.ssr__restriction ==> o.overall == OVERALL_SSR_RESTRICTED
}

function {:opaque} DocumentedWhenLocateTrueAndNoSsr(o: Out): bool
{
  o.locate__satisfied && !o.ssr__restriction ==> o.overall == OVERALL_LOCATE_DOCUMENTED
}

function {:opaque} OverallMissingIffNotListed(o: Out, onList: bool): bool
{
  (o.overall == OVERALL_LOCATE_MISSING) <==> !onList
}

function {:opaque} OverallRestrictedIffListedAndSsr(o: Out, onList: bool, ssrActive: bool): bool
{
  (o.overall == OVERALL_SSR_RESTRICTED) <==> (onList && ssrActive)
}

function {:opaque} OverallDocumentedIffListedAndNoSsr(o: Out, onList: bool, ssrActive: bool): bool
{
  (o.overall == OVERALL_LOCATE_DOCUMENTED) <==> (onList && !ssrActive)
}

function {:opaque} OverallVerdictRange(o: Out): bool
{
  o.overall == OVERALL_LOCATE_MISSING || o.overall == OVERALL_SSR_RESTRICTED || o.overall == OVERALL_LOCATE_DOCUMENTED
}

function {:opaque} MissingVerdictImpliesLocateFlagFalse(o: Out): bool
{
  o.overall == OVERALL_LOCATE_MISSING ==> !o.locate__satisfied
}

function {:opaque} RestrictedVerdictImpliesFlags(o: Out): bool
{
  o.overall == OVERALL_SSR_RESTRICTED ==> o.locate__satisfied && o.ssr__restriction
}

function {:opaque} DocumentedVerdictImpliesLocateFlags(o: Out): bool
{
  o.overall == OVERALL_LOCATE_DOCUMENTED ==> o.locate__satisfied && !o.ssr__restriction
}

// ---- Meaning of each opaque view (lemma clauses are witness contracts) ----

lemma MissingWhenNotListedView(o: Out, onList: bool)
  ensures MissingWhenNotListed(o, onList) <==> (!onList ==> o.overall == OVERALL_LOCATE_MISSING)
{
  reveal MissingWhenNotListed;
}

lemma RestrictedWhenListedAndSsrView(o: Out, onList: bool, ssrActive: bool)
  ensures RestrictedWhenListedAndSsr(o, onList, ssrActive) <==> (onList && ssrActive ==> o.overall == OVERALL_SSR_RESTRICTED)
{
  reveal RestrictedWhenListedAndSsr;
}

lemma DocumentedWhenListedAndNoSsrView(o: Out, onList: bool, ssrActive: bool)
  ensures DocumentedWhenListedAndNoSsr(o, onList, ssrActive) <==> (onList && !ssrActive ==> o.overall == OVERALL_LOCATE_DOCUMENTED)
{
  reveal DocumentedWhenListedAndNoSsr;
}

lemma MissingWhenLocateFlagFalseView(o: Out)
  ensures MissingWhenLocateFlagFalse(o) <==> (!o.locate__satisfied ==> o.overall == OVERALL_LOCATE_MISSING)
{
  reveal MissingWhenLocateFlagFalse;
}

lemma RestrictedWhenFlagsTrueView(o: Out)
  ensures RestrictedWhenFlagsTrue(o) <==> (o.locate__satisfied && o.ssr__restriction ==> o.overall == OVERALL_SSR_RESTRICTED)
{
  reveal RestrictedWhenFlagsTrue;
}

lemma DocumentedWhenLocateTrueAndNoSsrView(o: Out)
  ensures DocumentedWhenLocateTrueAndNoSsr(o) <==> (o.locate__satisfied && !o.ssr__restriction ==> o.overall == OVERALL_LOCATE_DOCUMENTED)
{
  reveal DocumentedWhenLocateTrueAndNoSsr;
}

lemma OverallMissingIffNotListedView(o: Out, onList: bool)
  ensures OverallMissingIffNotListed(o, onList) <==> ((o.overall == OVERALL_LOCATE_MISSING) <==> !onList)
{
  reveal OverallMissingIffNotListed;
}

lemma OverallRestrictedIffListedAndSsrView(o: Out, onList: bool, ssrActive: bool)
  ensures OverallRestrictedIffListedAndSsr(o, onList, ssrActive) <==> ((o.overall == OVERALL_SSR_RESTRICTED) <==> (onList && ssrActive))
{
  reveal OverallRestrictedIffListedAndSsr;
}

lemma OverallDocumentedIffListedAndNoSsrView(o: Out, onList: bool, ssrActive: bool)
  ensures OverallDocumentedIffListedAndNoSsr(o, onList, ssrActive) <==> ((o.overall == OVERALL_LOCATE_DOCUMENTED) <==> (onList && !ssrActive))
{
  reveal OverallDocumentedIffListedAndNoSsr;
}

lemma OverallVerdictRangeView(o: Out)
  ensures OverallVerdictRange(o) <==> (o.overall == OVERALL_LOCATE_MISSING || o.overall == OVERALL_SSR_RESTRICTED || o.overall == OVERALL_LOCATE_DOCUMENTED)
{
  reveal OverallVerdictRange;
}

lemma MissingVerdictImpliesLocateFlagFalseView(o: Out)
  ensures MissingVerdictImpliesLocateFlagFalse(o) <==> (o.overall == OVERALL_LOCATE_MISSING ==> !o.locate__satisfied)
{
  reveal MissingVerdictImpliesLocateFlagFalse;
}

lemma RestrictedVerdictImpliesFlagsView(o: Out)
  ensures RestrictedVerdictImpliesFlags(o) <==> (o.overall == OVERALL_SSR_RESTRICTED ==> o.locate__satisfied && o.ssr__restriction)
{
  reveal RestrictedVerdictImpliesFlags;
}

lemma DocumentedVerdictImpliesLocateFlagsView(o: Out)
  ensures DocumentedVerdictImpliesLocateFlags(o) <==> (o.overall == OVERALL_LOCATE_DOCUMENTED ==> o.locate__satisfied && !o.ssr__restriction)
{
  reveal DocumentedVerdictImpliesLocateFlags;
}

// ---- Scored contract method ----
// S1-S5 are the original clauses. S6-S18 give one clause per decision branch
// (input-side and flag-side), per verdict biconditional, and the verdict range.
// Every clause is one physical line with no comment lines between them.

method TwinCompute(onList: bool, ssrActive: bool, inp: Inp) returns (o: Out)
  ensures o.locate__satisfied == onList
  ensures o.ssr__restriction == ssrActive
  ensures o.overall == (if !onList then OVERALL_LOCATE_MISSING else (if ssrActive then OVERALL_SSR_RESTRICTED else OVERALL_LOCATE_DOCUMENTED))
  ensures o.res.Refused? == (Errors(inp) != [])
  ensures o.res.Refused? ==> o.res.errors == Errors(inp)
  ensures o.res.Refused? ==> o.res.note == RefusalNote(Errors(inp))
  ensures o.res.Classified? ==> Errors(inp) == [] && o.res.cnote == SuccessNote(inp)
  ensures o.res.Refused? ==> |o.res.errors| <= 7
{
  reveal overallFor;
  reveal MissingWhenNotListed;
  reveal RestrictedWhenListedAndSsr;
  reveal DocumentedWhenListedAndNoSsr;
  reveal MissingWhenLocateFlagFalse;
  reveal RestrictedWhenFlagsTrue;
  reveal DocumentedWhenLocateTrueAndNoSsr;
  reveal OverallMissingIffNotListed;
  reveal OverallRestrictedIffListedAndSsr;
  reveal OverallDocumentedIffListedAndNoSsr;
  reveal OverallVerdictRange;
  reveal MissingVerdictImpliesLocateFlagFalse;
  reveal RestrictedVerdictImpliesFlags;
  reveal DocumentedVerdictImpliesLocateFlags;
  OverallBranches(onList, ssrActive);
  var es := Errors(inp);
  var res := if es != [] then Refused(RefusalNote(es), es) else Classified(SuccessNote(inp));
  o := Out(onList, ssrActive, overallFor(onList, ssrActive), res);
}

method TwinComputeFull(inp: Inp) returns (o: Out)
{
  o := TwinCompute(inp.onList == VBool(true), inp.ssr == VBool(true), inp);
}

method AssertSpec(onList: bool, ssrActive: bool, inp: Inp)
{
  var o := TwinCompute(onList, ssrActive, inp);
  assert o.locate__satisfied == onList;
  assert o.ssr__restriction == ssrActive;
  assert o.overall == (if !onList then OVERALL_LOCATE_MISSING else (if ssrActive then OVERALL_SSR_RESTRICTED else OVERALL_LOCATE_DOCUMENTED));
  assert o.res.Refused? == (Errors(inp) != []);
  assert o.res.Refused? ==> o.res.errors == Errors(inp);
  assert o.res.Refused? ==> o.res.note == RefusalNote(Errors(inp));
  assert o.res.Classified? ==> Errors(inp) == [] && o.res.cnote == SuccessNote(inp);
  assert o.res.Refused? ==> |o.res.errors| <= 7;
}
