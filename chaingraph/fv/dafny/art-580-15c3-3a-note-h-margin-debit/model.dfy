// art-580-15c3-3a-note-h-margin-debit -- Dafny model of compute() output_payload.
// Rule 15c3-3a Note H margin-debit includability and amount.

datatype JVal =
  JNum(r: real, txt: string) | JNaN | JPosInf | JNegInf |
  JMissing | JNull | JStr(s: string) | JBool(b: bool) |
  JArr(xs: seq<JVal>) | JObj(keys: seq<string>, vals: seq<JVal>)

datatype Tri = TTrue | TFalse | TNull
datatype OptStr = OSNone | OSSome(s: string)
datatype OptInt = NoInt | SomeInt(v: int)
datatype Cond = Cond(key: string, lbl: string, citationKey: string, satisfied: Tri)
datatype Rej = Rej(whr: string, reason: string, supplied: JVal)
datatype Cite = Cite(key: string, source: string, detail: string)
datatype NP = NP(item: string, detail: string)
datatype AmtResult = AmtOk(v: int) | AmtBad(rej: Rej)
datatype Inputs = Inputs(
  bdRef: JVal, dateLabel: JVal, currencyVal: JVal, agencyName: JVal,
  cac: JVal, sourceVal: JVal, insuffVal: JVal, calledVal: JVal,
  reqAmt: JVal, depAmt: JVal
)
datatype Result = Result(
  bdRef: string, dateLabel: string, currency: string, minorExp: int, agencyName: string,
  noticeDated: OptStr, marginSource: OptStr,
  reqMinor: OptInt, reqDisp: OptStr, depMinor: OptInt, depDisp: OptStr,
  conditions: seq<Cond>, debitMinor: int, debitDisp: string, verdict: string,
  indetReason: OptStr, rejected: seq<Rej>, citations: seq<Cite>,
  rationale: seq<string>, notProven: seq<NP>, fence: string, note: string
)

function IsJsWs(c: char): bool {
  var x := c as int;
  x == 32 || x == 9 || x == 10 || x == 13 || x == 11 || x == 12 || x == 160 || x == 5760 ||
    (x >= 8192 && x <= 8202) || x == 8232 || x == 8233 || x == 8239 || x == 8287 ||
    x == 12288 || x == 65279
}

function TrimL(s: string): string {
  if |s| > 0 && IsJsWs(s[0]) then TrimL(s[1..]) else s
}

function TrimR(s: string): string {
  if |s| > 0 && IsJsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s
}

function TrimJ(s: string): string { TrimR(TrimL(s)) }

function StrOr(v: JVal, fallback: string): string {
  if v.JStr? then
    var t := TrimJ(v.s);
    if |t| > 0 then t else fallback
  else fallback
}

function FindKey(keys: seq<string>, vals: seq<JVal>, key: string): JVal
  decreases |keys|
{
  if |keys| == 0 || |vals| == 0 then JMissing
  else if keys[0] == key then vals[0]
  else FindKey(keys[1..], vals[1..], key)
}

function JGet(v: JVal, key: string): JVal {
  if v.JObj? then FindKey(v.keys, v.vals, key) else JMissing
}

function ArrStr(xs: seq<JVal>): string
  decreases xs
{
  if |xs| == 0 then ""
  else
    var h := xs[0];
    var hs := if h.JNull? || h.JMissing? then "" else JToStr(h);
    if |xs| == 1 then hs else hs + "," + ArrStr(xs[1..])
}

function JToStr(v: JVal): string
  decreases v
{
  if v.JStr? then v.s
  else if v.JNum? then v.txt
  else if v.JBool? then (if v.b then "true" else "false")
  else if v.JNull? then "null"
  else if v.JMissing? then "undefined"
  else if v.JNaN? then "NaN"
  else if v.JPosInf? then "Infinity"
  else if v.JNegInf? then "-Infinity"
  else if v.JArr? then ArrStr(v.xs)
  else "[object Object]"
}

function JsType(v: JVal): string {
  if v.JStr? then "string"
  else if v.JBool? then "boolean"
  else if v.JArr? || v.JObj? then "object"
  else if v.JMissing? then "undefined"
  else if v.JNull? then "object"
  else "number"
}

function UpperChar(c: char): char {
  var n := c as int;
  if 97 <= n && n <= 122 then (n - 32) as char else c
}

function UpperJ(s: string): string
  decreases |s|
{
  if |s| == 0 then ""
  else
    var h := UpperChar(s[0]);
    var rest := UpperJ(s[1..]);
    [h] + rest
}

function DigitChar(d: int): char
  requires 0 <= d < 10
{
  "0123456789"[d]
}

function NatStr(n: int): string
  requires n >= 0
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else
    var pre := NatStr(n / 10);
    pre + [DigitChar(n % 10)]
}

function IntStr(n: int): string {
  if n < 0 then "-" + NatStr(-n) else NatStr(n)
}

function Pad2(n: int): string
  requires 0 <= n < 100
{
  if n < 10 then "0" + IntStr(n) else IntStr(n)
}

function DisplayInt(m: int): string {
  var neg := m < 0;
  var a := if neg then -m else m;
  var whole := a / 100;
  var frac := a - whole * 100;
  (if neg then "-" else "") + IntStr(whole) + "." + Pad2(frac)
}

function TriOf(v: JVal): Tri {
  if v.JBool? then (if v.b then TTrue else TFalse) else TNull
}

function IsIntegerReal(r: real): bool {
  r == (r.Floor as real)
}

function SafeInt(v: JVal): bool {
  v.JNum? && IsIntegerReal(v.r) &&
    -9007199254740991.0 <= v.r && v.r <= 9007199254740991.0
}

function Absent(v: JVal): bool {
  v.JMissing? || v.JNull? || (if v.JStr? then |v.s| == 0 else false)
}

function AmountOf(v: JVal, where: string): AmtResult {
  if SafeInt(v) then AmtOk(v.r.Floor)
  else if Absent(v) then AmtBad(Rej(where, "absent", JNull))
  else if v.JNum? then
    AmtBad(Rej(where, "not a safe integer number of minor units", v))
  else if v.JNaN? || v.JPosInf? || v.JNegInf? then
    AmtBad(Rej(where, "not a safe integer number of minor units", JStr(JToStr(v))))
  else
    AmtBad(Rej(where, "expected an integer number of minor units, got " + JsType(v),
      JStr(JToStr(v))))
}

function AmtOpt(res: AmtResult): OptInt {
  if res.AmtOk? then SomeInt(res.v) else NoInt
}

function RejOf(res: AmtResult): seq<Rej> {
  if res.AmtBad? then [res.rej] else []
}

function OptIntVal(o: OptInt): int {
  if o.SomeInt? then o.v else 0
}

function OptStrVal(o: OptStr): string {
  if o.OSSome? then o.s else ""
}

function DispOpt(o: OptInt): OptStr {
  if o.SomeInt? then OSSome(DisplayInt(o.v)) else OSNone
}

function SourceSupplied(inp: Inputs): string {
  StrOr(inp.sourceVal, "")
}

function SourceRule(inp: Inputs): OptStr {
  var ms := SourceSupplied(inp);
  if ms == "customer_cash" || ms == "customer_securities_custody" ||
    ms == "bd_treasuries_narrow" then OSSome(ms) else OSNone
}

function IsNarrow(inp: Inputs): bool {
  match SourceRule(inp)
  case OSSome(s) => s == "bd_treasuries_narrow"
  case OSNone => false
}

function BdRefRule(inp: Inputs): string { StrOr(inp.bdRef, "UNSTATED") }
function DateRule(inp: Inputs): string { StrOr(inp.dateLabel, "UNSTATED") }
function AgencyRule(inp: Inputs): string { StrOr(inp.agencyName, "UNSTATED") }

function CurrencyRule(inp: Inputs): string {
  var c := StrOr(inp.currencyVal, "");
  if |c| == 0 then "USD" else UpperJ(c)
}

function NoticeDatedRule(inp: Inputs): OptStr {
  var s := StrOr(JGet(inp.cac, "commission_notice_dated"), "");
  if |s| == 0 then OSNone else OSSome(s)
}

function CondVal(inp: Inputs, key: string): Tri {
  TriOf(JGet(inp.cac, key))
}

function ConditionsRule(inp: Inputs): seq<Cond> {
  var base: seq<Cond> := [
    Cond("commission_notice_published",
      "Commission has approved the clearing agency's Note H rules and published notice that Note H is satisfied for it",
      "note_h_b3", CondVal(inp, "commission_notice_published")),
    Cond("per_customer_gross_margin_calc",
      "Clearing agency calculates a separate, gross, per-customer margin requirement",
      "note_h_b2i", CondVal(inp, "per_customer_gross_margin_calc")),
    Cond("cash_investment_short_term_treasuries_only",
      "Cash margin is invested only in short-term U.S. Treasury securities",
      "note_h_b2ii", CondVal(inp, "cash_investment_short_term_treasuries_only")),
    Cond("special_clearing_account_designated",
      "Margin held in a segregated Special Clearing Account at a Federal Reserve Bank or FDIC-insured bank",
      "note_h_b2iii_iv", CondVal(inp, "special_clearing_account_designated")),
    Cond("excess_margin_return_system",
      "Clearing agency has a system for returning excess margin no longer required",
      "note_h_b2v", CondVal(inp, "excess_margin_return_system"))
  ];
  if IsNarrow(inp) then
    base + [
      Cond("customer_insufficient_assets_declared",
        "Customer did not have sufficient margin of its own (narrow bd_treasuries_narrow path)",
        "note_h_b1", TriOf(inp.insuffVal)),
      Cond("margin_called_and_received_next_business_day",
        "Broker-dealer recouped the advanced margin from the customer by the next business day (narrow bd_treasuries_narrow path)",
        "note_h_b1", TriOf(inp.calledVal))
    ]
  else base
}

function AnyNull(xs: seq<Cond>): bool
  decreases |xs|
{
  if |xs| == 0 then false
  else if xs[0].satisfied == TNull then true
  else AnyNull(xs[1..])
}

function AnyFalse(xs: seq<Cond>): bool
  decreases |xs|
{
  if |xs| == 0 then false
  else if xs[0].satisfied == TFalse then true
  else AnyFalse(xs[1..])
}

function KeysWith(xs: seq<Cond>, want: Tri): seq<string>
  decreases |xs|
{
  if |xs| == 0 then []
  else if xs[0].satisfied == want then [xs[0].key] + KeysWith(xs[1..], want)
  else KeysWith(xs[1..], want)
}

function UnstatedKeys(inp: Inputs): seq<string> {
  var ks := KeysWith(ConditionsRule(inp), TNull);
  if SourceRule(inp).OSNone? then ks + ["margin_source"] else ks
}

function ReqOpt(inp: Inputs): OptInt {
  AmtOpt(AmountOf(inp.reqAmt, "margin_required_minor_units"))
}

function DepOpt(inp: Inputs): OptInt {
  AmtOpt(AmountOf(inp.depAmt, "margin_on_deposit_minor_units"))
}

function AmountsMissing(inp: Inputs): bool {
  ReqOpt(inp).NoInt? || DepOpt(inp).NoInt?
}

function UnstatedPresent(inp: Inputs): bool {
  AnyNull(ConditionsRule(inp)) || SourceRule(inp).OSNone?
}

function VerdictRule(inp: Inputs): string {
  if AmountsMissing(inp) then "INDETERMINATE"
  else if UnstatedPresent(inp) then "INDETERMINATE"
  else if AnyFalse(ConditionsRule(inp)) then "NOT_INCLUDABLE"
  else "INCLUDABLE"
}

function IndetRule(inp: Inputs): OptStr {
  if AmountsMissing(inp) then
    OSSome("margin_required_minor_units and/or margin_on_deposit_minor_units were not supplied, so no debit could be computed.")
  else if UnstatedPresent(inp) then
    OSSome("At least one Note H condition (or the margin_source itself) was not declared true or false, so includability cannot be decided.")
  else OSNone
}

function MinInt(a: int, b: int): int {
  if a <= b then a else b
}

function DebitRule(inp: Inputs): int {
  if VerdictRule(inp) != "INCLUDABLE" then 0
  else MinInt(OptIntVal(ReqOpt(inp)), OptIntVal(DepOpt(inp)))
}

function ReqDispRule(inp: Inputs): OptStr { DispOpt(ReqOpt(inp)) }
function DepDispRule(inp: Inputs): OptStr { DispOpt(DepOpt(inp)) }
function DebitDispRule(inp: Inputs): string { DisplayInt(DebitRule(inp)) }

function RejectedRule(inp: Inputs): seq<Rej> {
  var ms := SourceSupplied(inp);
  var src := if SourceRule(inp).OSNone? then
    [Rej("margin_source",
      if ms == "" then "absent"
      else "not one of customer_cash, customer_securities_custody, bd_treasuries_narrow",
      if ms == "" then JNull else JStr(ms))] else [];
  src + RejOf(AmountOf(inp.reqAmt, "margin_required_minor_units")) +
    RejOf(AmountOf(inp.depAmt, "margin_on_deposit_minor_units"))
}

function JoinComma(xs: seq<string>): string
  decreases |xs|
{
  if |xs| == 0 then ""
  else if |xs| == 1 then xs[0]
  else xs[0] + ", " + JoinComma(xs[1..])
}

function RationaleRule(inp: Inputs): seq<string> {
  var failed := KeysWith(ConditionsRule(inp), TFalse);
  var unstated := UnstatedKeys(inp);
  var am := AmountsMissing(inp);
  var r0 := "Note H margin-debit includability recomputed for broker-dealer reference " +
    BdRefRule(inp) + " as of " + DateRule(inp) + ", clearing agency " + AgencyRule(inp) + ".";
  var fLine := if |failed| > 0 then
    [IntStr(|failed|) + " Note H condition" + (if |failed| == 1 then " is" else "s are") +
      " declared FALSE: " + JoinComma(failed) + "."] else [];
  var uLine := if |unstated| > 0 then
    [IntStr(|unstated|) + " condition" + (if |unstated| == 1 then " was" else "s were") +
      " not declared true or false: " + JoinComma(unstated) + "."] else [];
  var okLine := if |failed| == 0 && |unstated| == 0 && !am then
    ["Every declared Note H condition resolved TRUE and a margin_source was declared."] else [];
  var v := VerdictRule(inp);
  var vLine := if v == "INDETERMINATE" then
      ["Verdict is INDETERMINATE: " + OptStrVal(IndetRule(inp))]
    else if v == "INCLUDABLE" then
      ["Verdict is INCLUDABLE. The debit is MIN(margin required, margin on deposit) = " +
        DebitDispRule(inp) + " " + CurrencyRule(inp) + "."]
    else ["Verdict is NOT_INCLUDABLE: at least one Note H condition failed, so no Note H debit may be included in the reserve formula for this margin."];
  var rej := RejectedRule(inp);
  var rLine := if |rej| > 0 then
    [IntStr(|rej|) + " supplied value" + (if |rej| == 1 then " was" else "s were") +
      " not usable and " + (if |rej| == 1 then "was" else "were") +
      " treated as absent. Each one is named in rejected_inputs rather than silently dropped."] else [];
  var endLine := ["This is not legal or regulatory advice, and this kernel recomputes only the Note H margin-debit sliver of the Rule 15c3-3a reserve formula, never the full formula (see the sibling art-396 15c3-3 reserve tool for that)."];
  [r0] + fLine + uLine + okLine + vLine + rLine + endLine
}

function CitesRule(): seq<Cite> {
  [
    Cite("note_h_b1", "Exchange Act Rule 15c3-3a, Note H(b)(1)",
      "Permitted sources of the margin on deposit are: cash the customer delivered for that customer's own U.S. Treasury securities positions; that customer's own securities held in custody that qualify as \"qualified customer securities\" under the clearing agency's Note H rules; or, narrowly, the broker-dealer's own qualifying Treasury securities where the customer lacked sufficient margin, the clearing agency called for and received the margin, and the broker-dealer recouped the advance from the customer by the next business day. Re-verify against primary text before relying on it (research finding, not a fact)."),
    Cite("note_h_b2i", "Exchange Act Rule 15c3-3a, Note H(b)(2)(i)",
      "The clearing agency's rules must require a SEPARATE margin requirement calculated for each customer of the broker-dealer, with the broker-dealer delivering that customer's margin to the clearing agency on a gross basis."),
    Cite("note_h_b2ii", "Exchange Act Rule 15c3-3a, Note H(b)(2)(ii)",
      "Cash on deposit as margin may be invested by the clearing agency only in short-term U.S. Treasury securities."),
    Cite("note_h_b2iii_iv", "Exchange Act Rule 15c3-3a, Note H(b)(2)(iii)-(iv)",
      "Margin must be held in a segregated Special Clearing Account for the exclusive benefit of customers, maintained at a Federal Reserve Bank or an FDIC-insured bank."),
    Cite("note_h_b2v", "Exchange Act Rule 15c3-3a, Note H(b)(2)(v)",
      "The clearing agency's rules must provide a system for promptly returning excess margin that is no longer required."),
    Cite("note_h_b3", "Exchange Act Rule 15c3-3a, Note H(b)(3)",
      "The clearing agency's Note H rules must have Commission approval, and the Commission must have published notice that the conditions of Note H are satisfied with respect to that clearing agency, before a broker-dealer may include the Note H debit for that clearing agency."),
    Cite("treasury_clearing_compliance_dates",
      "SEC Treasury-clearing adopting release and compliance-date extension (Federal Register, 2025 final rule and 2025-03-04 extension notice)",
      "Central clearing of eligible U.S. Treasury cash trades is required by 2026-12-31 and of eligible repo transactions by 2027-06-30. Stated here as a dated fact, not a live countdown.")
  ]
}

function NotProvenRule(): seq<NP> {
  [
    NP("Not legal or regulatory advice",
      "This kernel recomputes the Note H margin-debit condition checks and debit arithmetic from caller-declared facts. It is not a substitute for counsel, FINRA/SEC guidance, or the broker-dealer's own compliance and financial-operations review."),
    NP("Commission notice currency",
      "Whether the Commission has in fact published (and not since withdrawn) a Note H(b)(3) notice for the named clearing agency is a caller-declared fact, not independently verified against the Federal Register at run time -- this is an offline, zero-network tool."),
    NP("Full reserve formula not recomputed",
      "This kernel computes only the Note H margin-debit sliver. It does not recompute Items 1-14 of the Rule 15c3-3a customer/PAB reserve formula -- see the sibling art-396 15c3-3 reserve tool for that, a separate and independent tool."),
    NP("Clearing agency rulebook not verified",
      "The per-customer gross calculation, cash-investment restriction, Special Clearing Account designation, and excess-margin-return-system conditions are caller-declared facts about the named clearing agency's rules, not independently checked against that clearing agency's actual rulebook filings."),
    NP("Input accuracy",
      "Margin-required and margin-on-deposit figures are caller-supplied and asserted, not independently verified against the clearing agency's own margin call or the broker-dealer's books and records.")
  ]
}

function FenceText(): string {
  "This is not legal or regulatory advice. This kernel recomputes only whether a margin debit qualifies for inclusion under Note H to Exchange Act Rule 15c3-3a and, if so, its amount -- it does not recompute Items 1-14 of the Rule 15c3-3a reserve formula (see the sibling art-396 15c3-3 reserve tool for that, an independent tool never edited by this one). Whether a clearing agency's rules and Commission notice actually satisfy Note H, and whether the declared facts are accurate, are for the broker-dealer's own compliance and financial-operations review."
}

function NoteText(): string {
  "Deterministic Note H margin-debit includability and amount recomputation for one stated computation date. Single-run and stateless: it holds no records, runs on no schedule, and retains nothing."
}

method TwinCompute(inp: Inputs) returns (o: Result)
  ensures o.bdRef == BdRefRule(inp)
  ensures o.dateLabel == DateRule(inp)
  ensures o.currency == CurrencyRule(inp)
  ensures o.minorExp == 2
  ensures o.agencyName == AgencyRule(inp)
  ensures o.noticeDated == NoticeDatedRule(inp)
  ensures o.marginSource == SourceRule(inp)
  ensures o.reqMinor == ReqOpt(inp)
  ensures o.reqDisp == ReqDispRule(inp)
  ensures o.depMinor == DepOpt(inp)
  ensures o.depDisp == DepDispRule(inp)
  ensures o.conditions == ConditionsRule(inp)
  ensures o.debitMinor == DebitRule(inp)
  ensures o.debitDisp == DebitDispRule(inp)
  ensures o.verdict == VerdictRule(inp)
  ensures o.indetReason == IndetRule(inp)
  ensures o.rejected == RejectedRule(inp)
  ensures o.citations == CitesRule()
  ensures o.rationale == RationaleRule(inp)
  ensures o.notProven == NotProvenRule()
  ensures o.fence == FenceText()
  ensures o.note == NoteText()
{
  o := Result(
    BdRefRule(inp), DateRule(inp), CurrencyRule(inp), 2, AgencyRule(inp),
    NoticeDatedRule(inp), SourceRule(inp),
    ReqOpt(inp), ReqDispRule(inp), DepOpt(inp), DepDispRule(inp),
    ConditionsRule(inp), DebitRule(inp), DebitDispRule(inp), VerdictRule(inp),
    IndetRule(inp), RejectedRule(inp), CitesRule(), RationaleRule(inp),
    NotProvenRule(), FenceText(), NoteText()
  );
}

method TwinComputeFull(inp: Inputs) returns (o: Result) {
  o := TwinCompute(inp);
}

method AssertSpec(inp: Inputs) {
  hide *;
  var o := TwinCompute(inp);
  assert o.bdRef == BdRefRule(inp);
  assert o.dateLabel == DateRule(inp);
  assert o.currency == CurrencyRule(inp);
  assert o.minorExp == 2;
  assert o.agencyName == AgencyRule(inp);
  assert o.noticeDated == NoticeDatedRule(inp);
  assert o.marginSource == SourceRule(inp);
  assert o.reqMinor == ReqOpt(inp);
  assert o.reqDisp == ReqDispRule(inp);
  assert o.depMinor == DepOpt(inp);
  assert o.depDisp == DepDispRule(inp);
  assert o.conditions == ConditionsRule(inp);
  assert o.debitMinor == DebitRule(inp);
  assert o.debitDisp == DebitDispRule(inp);
  assert o.verdict == VerdictRule(inp);
  assert o.indetReason == IndetRule(inp);
  assert o.rejected == RejectedRule(inp);
  assert o.citations == CitesRule();
  assert o.rationale == RationaleRule(inp);
  assert o.notProven == NotProvenRule();
  assert o.fence == FenceText();
  assert o.note == NoteText();
}

function AllTrueCond(dated: bool): JVal {
  var ks := ["commission_notice_published", "per_customer_gross_margin_calc",
    "cash_investment_short_term_treasuries_only", "special_clearing_account_designated",
    "excess_margin_return_system"];
  var vs := [JBool(true), JBool(true), JBool(true), JBool(true), JBool(true)];
  if dated then
    JObj(ks + ["commission_notice_dated"], vs + [JStr("2024-11-25")])
  else
    JObj(ks, vs)
}

function ExIncludable(): Inputs {
  Inputs(JStr("SYNTH-BD-001"), JStr("2026-08-07 weekly reserve computation"),
    JStr("USD"), JStr("SYNTH-FICC-LIKE-CCA"), AllTrueCond(true),
    JStr("customer_cash"), JMissing, JMissing,
    JNum(500000000.0, "500000000"), JNum(650000000.0, "650000000"))
}

function ExNotIncludable(): Inputs {
  var ks := ["commission_notice_published", "per_customer_gross_margin_calc",
    "cash_investment_short_term_treasuries_only", "special_clearing_account_designated",
    "excess_margin_return_system", "commission_notice_dated"];
  var vs := [JBool(true), JBool(false), JBool(true), JBool(true), JBool(true),
    JStr("2024-11-25")];
  Inputs(JStr("SYNTH-BD-002"), JStr("2026-08-14 weekly reserve computation"),
    JStr("USD"), JStr("SYNTH-NETTING-CCA"), JObj(ks, vs),
    JStr("customer_securities_custody"), JMissing, JMissing,
    JNum(300000000.0, "300000000"), JNum(300000000.0, "300000000"))
}

function ExMissingDeposit(): Inputs {
  Inputs(JStr("SYNTH-BD-005"), JStr("2026-09-04 weekly reserve computation"),
    JStr("USD"), JStr("SYNTH-FICC-LIKE-CCA"), AllTrueCond(true),
    JStr("customer_cash"), JMissing, JMissing,
    JNum(200000000.0, "200000000"), JMissing)
}

lemma ExampleIncludable()
  ensures |ConditionsRule(ExIncludable())| == 5
  ensures DebitRule(ExIncludable()) == 500000000
  ensures DebitDispRule(ExIncludable()) == "5000000.00"
  ensures VerdictRule(ExIncludable()) == "INCLUDABLE"
  ensures IndetRule(ExIncludable()) == OSNone
  ensures |RejectedRule(ExIncludable())| == 0
{
  assert JGet(AllTrueCond(true), "excess_margin_return_system") == JBool(true);
  assert CondVal(ExIncludable(), "excess_margin_return_system") == TTrue;
  assert ConditionsRule(ExIncludable())[0].satisfied == TTrue;
  assert ConditionsRule(ExIncludable())[1].satisfied == TTrue;
  assert ConditionsRule(ExIncludable())[2].satisfied == TTrue;
  assert ConditionsRule(ExIncludable())[3].satisfied == TTrue;
  assert ConditionsRule(ExIncludable())[4].satisfied == TTrue;
  assert AnyNull(ConditionsRule(ExIncludable())) == false;
  assert !AnyFalse(ConditionsRule(ExIncludable()));
  assert AmountsMissing(ExIncludable()) == false;
  assert VerdictRule(ExIncludable()) == "INCLUDABLE";
  assert DebitRule(ExIncludable()) == 500000000;
  assert 500000000 / 100 == 5000000;
  assert 500000000 - 5000000 * 100 == 0;
  assert NatStr(5000000) == "5000000";
  assert Pad2(0) == "00";
  assert DisplayInt(500000000) == "5000000.00";
}

lemma ExampleNotIncludable()
  ensures VerdictRule(ExNotIncludable()) == "NOT_INCLUDABLE"
  ensures DebitRule(ExNotIncludable()) == 0
  ensures DebitDispRule(ExNotIncludable()) == "0.00"
  ensures IndetRule(ExNotIncludable()) == OSNone
  ensures KeysWith(ConditionsRule(ExNotIncludable()), TFalse) == ["per_customer_gross_margin_calc"]
{
  assert ConditionsRule(ExNotIncludable())[1].satisfied == TFalse;
  assert AnyFalse(ConditionsRule(ExNotIncludable()));
  assert AnyNull(ConditionsRule(ExNotIncludable())) == false;
  assert AmountsMissing(ExNotIncludable()) == false;
  assert UnstatedPresent(ExNotIncludable()) == false;
  assert VerdictRule(ExNotIncludable()) == "NOT_INCLUDABLE";
}

lemma ExampleAmountsMissing()
  ensures VerdictRule(ExMissingDeposit()) == "INDETERMINATE"
  ensures DebitRule(ExMissingDeposit()) == 0
  ensures DebitDispRule(ExMissingDeposit()) == "0.00"
  ensures IndetRule(ExMissingDeposit()) ==
    OSSome("margin_required_minor_units and/or margin_on_deposit_minor_units were not supplied, so no debit could be computed.")
  ensures DepOpt(ExMissingDeposit()) == NoInt
  ensures |RejectedRule(ExMissingDeposit())| == 1
  ensures RejectedRule(ExMissingDeposit())[0].whr == "margin_on_deposit_minor_units"
  ensures RejectedRule(ExMissingDeposit())[0].reason == "absent"
{
  assert AmountsMissing(ExMissingDeposit());
  assert DepOpt(ExMissingDeposit()) == NoInt;
  assert VerdictRule(ExMissingDeposit()) == "INDETERMINATE";
  assert RejectedRule(ExMissingDeposit())[0] ==
    Rej("margin_on_deposit_minor_units", "absent", JNull);
}
