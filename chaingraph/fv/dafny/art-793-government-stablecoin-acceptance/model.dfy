// Government stablecoin acceptance audit model.

datatype JChild = JChild(edge: string, child: JTree)
datatype JTree =
  | JLeaf(kind: nat)
  | JNode(children: seq<JChild>)

datatype OptStr =
  | NoStr
  | NullStr
  | BadStr
  | Str(s: string)

datatype OptInt =
  | NoInt
  | NullInt
  | BadInt
  | IntVal(v: int)

datatype OptDay = NoDay | SomeDay(d: string)

datatype EligibleTokenIn =
  | BadToken
  | TokenIn(token_code: OptStr, issuer_regime: OptStr, raw_json: string)

datatype PolicyIn =
  | NoPolicy
  | PolicyIn(
      has_eligible_arr: bool,
      eligible_tokens: seq<EligibleTokenIn>,
      conversion_window_hours: OptInt,
      max_unconverted_value: OptInt,
      refund_rule: OptStr,
      custody: OptStr,
      fiat_tolerance_value: OptInt
    )

datatype ReceiptIn =
  | BadReceipt
  | ReceiptIn(
      token_code: OptStr,
      day: OptStr,
      received_value: OptInt,
      converted_value: OptInt,
      fiat_credited_value: OptInt,
      refunds_value: OptInt,
      max_hours_to_conversion: OptInt,
      conversion_rate_variance_bp: OptInt
    )

datatype Input = Input(
  raw_tree: JTree,
  profile: OptStr,
  policy: PolicyIn,
  has_receipts_arr: bool,
  receipts: seq<ReceiptIn>
)

datatype PolicyEcho = PolicyEcho(
  eligible_tokens_json: seq<string>,
  conversion_window_hours: int,
  max_unconverted_value: int,
  refund_rule: string,
  custody: string,
  fiat_tolerance_value: int
)

datatype IneligibleTotal = IneligibleTotal(
  token_code: string,
  total_received_value: int
)

datatype OutsideWindowItem = OutsideWindowItem(
  token_code: string,
  day: OptDay,
  received_value: int,
  max_hours_to_conversion: int,
  conversion_window_hours: int
)

datatype CapBreachItem = CapBreachItem(
  token_code: string,
  day: OptDay,
  closing_unconverted_value: int,
  max_unconverted_value: int
)

datatype BreakItem = BreakItem(
  kind: string,
  token_code: string,
  day: OptDay,
  delta_value: int,
  detail: string
)

datatype Totals = Totals(
  received_value: int,
  converted_value: int,
  fiat_credited_value: int,
  refunds_value: int,
  closing_unconverted_value: int
)

datatype Output = Output(
  outcome: string,
  refusal_reason: string,
  refusal_text: string,
  profile: string,
  rounding_rule: string,
  policy_echo: PolicyEcho,
  ineligible_tokens_received: seq<IneligibleTotal>,
  conversions_outside_window: seq<OutsideWindowItem>,
  cap_breach_days: seq<CapBreachItem>,
  reconciliation_identity: string,
  reconciliation_fiat_tol: int,
  breaks: seq<BreakItem>,
  peak_unconverted_value: int,
  worst_conversion_variance_bp: int,
  worst_variance_token_code: OptDay,
  totals: Totals,
  verdict: string,
  warnings: seq<string>
)

const ROUNDING_RULE: string := "integer minor units; exact integer identity checks; no rounding applied"
const RECON_IDENTITY: string := "per line: received_value = converted_value + refunds_value + carry change; converted_value = fiat_credited_value within fiat_tolerance_value"
const UNSAFE_SUM_TEXT: string := "a running total or carry exceeds Number.MAX_SAFE_INTEGER (9007199254740991); the verdict would rest on a rounded sum"
const MAX_SAFE_INT: int := 9007199254740991
const PP_MAX_DEPTH: int := 504
const PP_MAX_ELEMENTS: int := 199000

const EMPTY_ECHO: PolicyEcho := PolicyEcho([], 0, 0, "", "", 0)

predicate IsDigit(c: char)
{
  '0' <= c <= '9'
}

predicate IsDayStr(d: string)
{
  |d| == 10 &&
  IsDigit(d[0]) && IsDigit(d[1]) && IsDigit(d[2]) && IsDigit(d[3]) &&
  d[4] == '-' &&
  IsDigit(d[5]) && IsDigit(d[6]) &&
  d[7] == '-' &&
  IsDigit(d[8]) && IsDigit(d[9])
}

predicate StrLt(a: string, b: string)
  decreases |a|
{
  if |a| == 0 then |b| > 0
  else if |b| == 0 then false
  else if a[0] < b[0] then true
  else if a[0] > b[0] then false
  else StrLt(a[1..], b[1..])
}

predicate IsNonNegOptInt(x: OptInt)
{
  x.IntVal? && x.v >= 0
}

predicate ValidEligibleToken(t: EligibleTokenIn)
{
  t.TokenIn? &&
  t.token_code.Str? && |t.token_code.s| > 0 &&
  t.issuer_regime.Str? && |t.issuer_regime.s| > 0
}

function EligibleCodes(ts: seq<EligibleTokenIn>): set<string>
{
  if |ts| == 0 then {}
  else
    var rest := EligibleCodes(ts[..|ts|-1]);
    var last := ts[|ts|-1];
    if last.TokenIn? && last.token_code.Str? then rest + {last.token_code.s} else rest
}

function EligibleJsonList(ts: seq<EligibleTokenIn>): seq<string>
{
  if |ts| == 0 then []
  else EligibleJsonList(ts[..|ts|-1]) + [if ts[|ts|-1].TokenIn? then ts[|ts|-1].raw_json else ""]
}

function HashWalk(t: JTree, path: string, depth: int, count: int): (string, string, int)
  decreases t, 0
{
  if depth > PP_MAX_DEPTH then ("REFUSED_INPUT_HASH_LIMIT", path + ": too_deep", count)
  else
    var n := count + 1;
    if n > PP_MAX_ELEMENTS then ("REFUSED_INPUT_HASH_LIMIT", path + ": too_many_values", n)
    else
      match t {
        case JLeaf(k) =>
          if k == 1 then ("REFUSED_INPUT_UNSAFE_NUMBER", path + ": non_finite", n)
          else if k == 2 then ("REFUSED_INPUT_UNSAFE_NUMBER", path + ": unsafe_integer", n)
          else ("", "", n)
        case JNode(cs) =>
          HashWalkSeq(cs, path, depth + 1, n)
      }
}

function HashWalkSeq(cs: seq<JChild>, path: string, depth: int, count: int): (string, string, int)
  decreases cs, 1
{
  if |cs| == 0 then ("", "", count)
  else
    var first := HashWalk(cs[0].child, path + cs[0].edge, depth, count);
    if first.0 != "" then first
    else HashWalkSeq(cs[1..], path, depth, first.2)
}

method CheckHashWalk(t: JTree, path: string, depth: int, count: int) returns (reason: string, detail: string, newCount: int)
  ensures (reason, detail, newCount) == HashWalk(t, path, depth, count)
  decreases t, 0
{
  if depth > PP_MAX_DEPTH {
    return "REFUSED_INPUT_HASH_LIMIT", path + ": too_deep", count;
  }
  var n := count + 1;
  if n > PP_MAX_ELEMENTS {
    return "REFUSED_INPUT_HASH_LIMIT", path + ": too_many_values", n;
  }
  match t {
    case JLeaf(k) =>
      if k == 1 {
        return "REFUSED_INPUT_UNSAFE_NUMBER", path + ": non_finite", n;
      } else if k == 2 {
        return "REFUSED_INPUT_UNSAFE_NUMBER", path + ": unsafe_integer", n;
      }
      return "", "", n;
    case JNode(cs) =>
      reason, detail, newCount := CheckHashWalkSeq(cs, path, depth + 1, n);
  }
}

method CheckHashWalkSeq(cs: seq<JChild>, path: string, depth: int, count: int) returns (reason: string, detail: string, newCount: int)
  ensures (reason, detail, newCount) == HashWalkSeq(cs, path, depth, count)
  decreases cs, 1
{
  if |cs| == 0 {
    return "", "", count;
  }
  var r0, d0, c0 := CheckHashWalk(cs[0].child, path + cs[0].edge, depth, count);
  if r0 != "" {
    return r0, d0, c0;
  }
  reason, detail, newCount := CheckHashWalkSeq(cs[1..], path, depth, c0);
}

function ReceiptRefusalPair(r: ReceiptIn): (string, string)
{
  if r.BadReceipt? then ("REFUSED_RECEIPT_MALFORMED", "every receipt must be an object")
  else if !r.token_code.Str? || |r.token_code.s| == 0 then ("REFUSED_TOKEN_CODE_MISSING", "every receipt needs a token_code")
  else if !IsNonNegOptInt(r.received_value) then ("REFUSED_NON_INTEGER_MONEY", "receipt field received_value must be a non-negative integer (minor units / hours / bp)")
  else if !IsNonNegOptInt(r.converted_value) then ("REFUSED_NON_INTEGER_MONEY", "receipt field converted_value must be a non-negative integer (minor units / hours / bp)")
  else if !IsNonNegOptInt(r.fiat_credited_value) then ("REFUSED_NON_INTEGER_MONEY", "receipt field fiat_credited_value must be a non-negative integer (minor units / hours / bp)")
  else if !IsNonNegOptInt(r.refunds_value) then ("REFUSED_NON_INTEGER_MONEY", "receipt field refunds_value must be a non-negative integer (minor units / hours / bp)")
  else if !IsNonNegOptInt(r.max_hours_to_conversion) then ("REFUSED_NON_INTEGER_MONEY", "receipt field max_hours_to_conversion must be a non-negative integer (minor units / hours / bp)")
  else if !IsNonNegOptInt(r.conversion_rate_variance_bp) then ("REFUSED_NON_INTEGER_MONEY", "receipt field conversion_rate_variance_bp must be a non-negative integer (minor units / hours / bp)")
  else if !(r.day.NoStr? || r.day.NullStr?) && !(r.day.Str? && IsDayStr(r.day.s)) then ("REFUSED_DAY_MALFORMED", "receipt day, when present, must be a YYYY-MM-DD string")
  else ("", "")
}

function FirstReceiptRefusal(rs: seq<ReceiptIn>): (string, string)
{
  if |rs| == 0 then ("", "")
  else
    var prev := FirstReceiptRefusal(rs[..|rs|-1]);
    if prev.0 != "" then prev else ReceiptRefusalPair(rs[|rs|-1])
}

predicate ValidReceipts(rs: seq<ReceiptIn>)
{
  forall i {:trigger rs[i]} :: 0 <= i < |rs| ==> ReceiptRefusalPair(rs[i]).0 == ""
}

lemma FirstReceiptRefusalEmptyIffValid(rs: seq<ReceiptIn>)
  ensures FirstReceiptRefusal(rs).0 == "" <==> ValidReceipts(rs)
{
  if |rs| > 0 {
    FirstReceiptRefusalEmptyIffValid(rs[..|rs|-1]);
  }
}

function LastDayMap(rs: seq<ReceiptIn>): map<string, string>
  requires ValidReceipts(rs)
{
  if |rs| == 0 then map[]
  else
    var prev := LastDayMap(rs[..|rs|-1]);
    var r := rs[|rs|-1];
    if r.day.Str? then prev[r.token_code.s := r.day.s] else prev
}

predicate DayOrderBad(rs: seq<ReceiptIn>)
  requires ValidReceipts(rs)
{
  if |rs| == 0 then false
  else
    var prev := LastDayMap(rs[..|rs|-1]);
    var r := rs[|rs|-1];
    DayOrderBad(rs[..|rs|-1]) ||
    (r.day.Str? && r.token_code.s in prev && StrLt(r.day.s, prev[r.token_code.s]))
}

function DayOf(r: ReceiptIn): OptDay
  requires ReceiptRefusalPair(r).0 == ""
{
  if r.day.Str? then SomeDay(r.day.s) else NoDay
}

function SumRec(rs: seq<ReceiptIn>): int
  requires ValidReceipts(rs)
{
  if |rs| == 0 then 0 else SumRec(rs[..|rs|-1]) + rs[|rs|-1].received_value.v
}

function SumConv(rs: seq<ReceiptIn>): int
  requires ValidReceipts(rs)
{
  if |rs| == 0 then 0 else SumConv(rs[..|rs|-1]) + rs[|rs|-1].converted_value.v
}

function SumFiat(rs: seq<ReceiptIn>): int
  requires ValidReceipts(rs)
{
  if |rs| == 0 then 0 else SumFiat(rs[..|rs|-1]) + rs[|rs|-1].fiat_credited_value.v
}

function SumRef(rs: seq<ReceiptIn>): int
  requires ValidReceipts(rs)
{
  if |rs| == 0 then 0 else SumRef(rs[..|rs|-1]) + rs[|rs|-1].refunds_value.v
}

function WorstVarSpec(rs: seq<ReceiptIn>): (int, OptDay)
  requires ValidReceipts(rs)
{
  if |rs| == 0 then (-1, NoDay)
  else
    var prev := WorstVarSpec(rs[..|rs|-1]);
    var r := rs[|rs|-1];
    if r.conversion_rate_variance_bp.v > prev.0 then (r.conversion_rate_variance_bp.v, SomeDay(r.token_code.s))
    else prev
}

function OutsideWindowSpec(rs: seq<ReceiptIn>, win: int): seq<OutsideWindowItem>
  requires ValidReceipts(rs)
{
  if |rs| == 0 then []
  else
    var r := rs[|rs|-1];
    OutsideWindowSpec(rs[..|rs|-1], win) +
    (if r.max_hours_to_conversion.v > win then [OutsideWindowItem(r.token_code.s, DayOf(r), r.received_value.v, r.max_hours_to_conversion.v, win)] else [])
}

function IneligibleOrderSpec(rs: seq<ReceiptIn>, elig: set<string>): seq<string>
  requires ValidReceipts(rs)
{
  if |rs| == 0 then []
  else
    var prev := IneligibleOrderSpec(rs[..|rs|-1], elig);
    var tok := rs[|rs|-1].token_code.s;
    if !(tok in elig) && !(tok in prev) then prev + [tok] else prev
}

function IneligibleMapSpec(rs: seq<ReceiptIn>, elig: set<string>): map<string, int>
  requires ValidReceipts(rs)
{
  if |rs| == 0 then map[]
  else
    var prev := IneligibleMapSpec(rs[..|rs|-1], elig);
    var r := rs[|rs|-1];
    if !(r.token_code.s in elig) then
      var cur := if r.token_code.s in prev then prev[r.token_code.s] else 0;
      prev[r.token_code.s := cur + r.received_value.v]
    else prev
}

function BuildIneligibleSeq(order: seq<string>, m: map<string, int>): seq<IneligibleTotal>
{
  if |order| == 0 then []
  else BuildIneligibleSeq(order[..|order|-1], m) + [IneligibleTotal(order[|order|-1], if order[|order|-1] in m then m[order[|order|-1]] else 0)]
}

function CarryMap(rs: seq<ReceiptIn>): map<string, int>
  requires ValidReceipts(rs)
{
  if |rs| == 0 then map[]
  else
    var prev := CarryMap(rs[..|rs|-1]);
    var r := rs[|rs|-1];
    var opening := if r.token_code.s in prev then prev[r.token_code.s] else 0;
    var raw := opening + r.received_value.v - r.converted_value.v - r.refunds_value.v;
    var cl := if raw < 0 then 0 else raw;
    prev[r.token_code.s := cl]
}

function StepRawClosing(rs: seq<ReceiptIn>): int
  requires |rs| > 0 && ValidReceipts(rs)
{
  var prev := CarryMap(rs[..|rs|-1]);
  var r := rs[|rs|-1];
  var opening := if r.token_code.s in prev then prev[r.token_code.s] else 0;
  opening + r.received_value.v - r.converted_value.v - r.refunds_value.v
}

function StepClosing(rs: seq<ReceiptIn>): int
  requires |rs| > 0 && ValidReceipts(rs)
{
  var raw := StepRawClosing(rs);
  if raw < 0 then 0 else raw
}

function PeakUnconverted(rs: seq<ReceiptIn>): int
  requires ValidReceipts(rs)
{
  if |rs| == 0 then 0
  else
    var p := PeakUnconverted(rs[..|rs|-1]);
    var cl := StepClosing(rs);
    if cl > p then cl else p
}

function CapBreachSpec(rs: seq<ReceiptIn>, cap: int): seq<CapBreachItem>
  requires ValidReceipts(rs)
{
  if |rs| == 0 then []
  else
    var r := rs[|rs|-1];
    var cl := StepClosing(rs);
    CapBreachSpec(rs[..|rs|-1], cap) + (if cl > cap then [CapBreachItem(r.token_code.s, DayOf(r), cl, cap)] else [])
}

function BreaksSpec(rs: seq<ReceiptIn>, tol: int): seq<BreakItem>
  requires ValidReceipts(rs)
{
  if |rs| == 0 then []
  else
    var r := rs[|rs|-1];
    var raw := StepRawClosing(rs);
    var b1 := if raw < 0 then [BreakItem("RECEIPT_IDENTITY_BREAK", r.token_code.s, DayOf(r), raw, "converted plus refunds exceed tokens received plus carry for this line")] else [];
    var fd := r.converted_value.v - r.fiat_credited_value.v;
    var b2 := if fd > tol then [BreakItem("FIAT_CREDIT_SHORT", r.token_code.s, DayOf(r), fd, "fiat credited is short of converted value beyond tolerance")]
              else if -fd > tol then [BreakItem("FIAT_CREDIT_OVER", r.token_code.s, DayOf(r), -fd, "fiat credited exceeds converted value beyond tolerance")]
              else [];
    BreaksSpec(rs[..|rs|-1], tol) + b1 + b2
}

function DistinctTokens(rs: seq<ReceiptIn>): seq<string>
  requires ValidReceipts(rs)
{
  if |rs| == 0 then []
  else
    var prev := DistinctTokens(rs[..|rs|-1]);
    var tok := rs[|rs|-1].token_code.s;
    if tok in prev then prev else prev + [tok]
}

function SumCarry(m: map<string, int>, toks: seq<string>): int
{
  if |toks| == 0 then 0
  else SumCarry(m, toks[..|toks|-1]) + (if toks[|toks|-1] in m then m[toks[|toks|-1]] else 0)
}

predicate AnySumUnsafe(rs: seq<ReceiptIn>, elig: set<string>)
  requires ValidReceipts(rs)
{
  if |rs| == 0 then false
  else
    var prev := CarryMap(rs[..|rs|-1]);
    var prevInel := IneligibleMapSpec(rs[..|rs|-1], elig);
    var r := rs[|rs|-1];
    var opening := if r.token_code.s in prev then prev[r.token_code.s] else 0;
    var inelCur := if r.token_code.s in prevInel then prevInel[r.token_code.s] else 0;
    AnySumUnsafe(rs[..|rs|-1], elig) ||
    SumRec(rs) > MAX_SAFE_INT ||
    SumConv(rs) > MAX_SAFE_INT ||
    SumFiat(rs) > MAX_SAFE_INT ||
    SumRef(rs) > MAX_SAFE_INT ||
    (!(r.token_code.s in elig) && inelCur + r.received_value.v > MAX_SAFE_INT) ||
    opening + r.received_value.v > MAX_SAFE_INT
}

function EffectiveFiatTol(p: PolicyIn): int
  requires p.PolicyIn?
{
  if p.fiat_tolerance_value.IntVal? then p.fiat_tolerance_value.v else 0
}

function MakeRefused(reason: string, text: string): Output
{
  Output("refused", reason, text, "", ROUNDING_RULE, EMPTY_ECHO, [], [], [], "", 0, [], 0, 0, NoDay, Totals(0, 0, 0, 0, 0), "REFUSED", [reason])
}

method ValidatePolicyAndReceipts(inp: Input) returns (reason: string, text: string, eligCodes: set<string>, eligJson: seq<string>, fiatTol: int)
  ensures HashWalk(inp.raw_tree, "pp", 1, 0).0 != "" ==> (reason == HashWalk(inp.raw_tree, "pp", 1, 0).0 && text == HashWalk(inp.raw_tree, "pp", 1, 0).1)
  ensures HashWalk(inp.raw_tree, "pp", 1, 0).0 == "" && inp.policy.NoPolicy? ==> (reason == "REFUSED_POLICY_MISSING" && text == "policy object is required")
  ensures HashWalk(inp.raw_tree, "pp", 1, 0).0 == "" && inp.policy.PolicyIn? && inp.profile.BadStr? ==> (reason == "REFUSED_PROFILE_INVALID" && text == "profile must be a string")
  ensures HashWalk(inp.raw_tree, "pp", 1, 0).0 == "" && inp.policy.PolicyIn? && !inp.profile.BadStr? && (!inp.policy.has_eligible_arr || |inp.policy.eligible_tokens| == 0) ==> (reason == "REFUSED_ELIGIBLE_TOKENS" && text == "policy.eligible_tokens must be a non-empty array")
  ensures HashWalk(inp.raw_tree, "pp", 1, 0).0 == "" && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (exists i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| && !ValidEligibleToken(inp.policy.eligible_tokens[i])) ==> (reason == "REFUSED_ELIGIBLE_TOKENS" && text == "every eligible token needs a token_code and issuer_regime string")
  ensures reason == "" ==> (HashWalk(inp.raw_tree, "pp", 1, 0).0 == "" && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && inp.policy.custody.Str? && (inp.policy.custody.s == "self" || inp.policy.custody.s == "custodian") && !(inp.policy.fiat_tolerance_value.BadInt? || (inp.policy.fiat_tolerance_value.IntVal? && inp.policy.fiat_tolerance_value.v < 0)) && inp.has_receipts_arr && ValidReceipts(inp.receipts) && !DayOrderBad(inp.receipts) && eligCodes == EligibleCodes(inp.policy.eligible_tokens) && eligJson == EligibleJsonList(inp.policy.eligible_tokens) && fiatTol == EffectiveFiatTol(inp.policy))
  ensures HashWalk(inp.raw_tree, "pp", 1, 0).0 == "" && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && !IsNonNegOptInt(inp.policy.conversion_window_hours) ==> (reason == "REFUSED_WINDOW_INVALID" && text == "policy.conversion_window_hours must be a non-negative integer")
  ensures HashWalk(inp.raw_tree, "pp", 1, 0).0 == "" && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && !IsNonNegOptInt(inp.policy.max_unconverted_value) ==> (reason == "REFUSED_CAP_INVALID" && text == "policy.max_unconverted_value must be a non-negative integer")
  ensures HashWalk(inp.raw_tree, "pp", 1, 0).0 == "" && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && (!inp.policy.refund_rule.Str? || (inp.policy.refund_rule.s != "in_kind" && inp.policy.refund_rule.s != "fiat")) ==> (reason == "REFUSED_REFUND_RULE" && text == "policy.refund_rule must be \"in_kind\" or \"fiat\"")
  ensures HashWalk(inp.raw_tree, "pp", 1, 0).0 == "" && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && (!inp.policy.custody.Str? || (inp.policy.custody.s != "self" && inp.policy.custody.s != "custodian")) ==> (reason == "REFUSED_CUSTODY" && text == "policy.custody must be \"self\" or \"custodian\"")
  ensures HashWalk(inp.raw_tree, "pp", 1, 0).0 == "" && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && inp.policy.custody.Str? && (inp.policy.custody.s == "self" || inp.policy.custody.s == "custodian") && (inp.policy.fiat_tolerance_value.BadInt? || (inp.policy.fiat_tolerance_value.IntVal? && inp.policy.fiat_tolerance_value.v < 0)) ==> (reason == "REFUSED_TOLERANCE_INVALID" && text == "policy.fiat_tolerance_value must be a non-negative integer")
  ensures HashWalk(inp.raw_tree, "pp", 1, 0).0 == "" && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && inp.policy.custody.Str? && (inp.policy.custody.s == "self" || inp.policy.custody.s == "custodian") && !(inp.policy.fiat_tolerance_value.BadInt? || (inp.policy.fiat_tolerance_value.IntVal? && inp.policy.fiat_tolerance_value.v < 0)) && !inp.has_receipts_arr ==> (reason == "REFUSED_RECEIPTS_MISSING" && text == "receipts array is required (possibly empty)")
  ensures HashWalk(inp.raw_tree, "pp", 1, 0).0 == "" && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && inp.policy.custody.Str? && (inp.policy.custody.s == "self" || inp.policy.custody.s == "custodian") && !(inp.policy.fiat_tolerance_value.BadInt? || (inp.policy.fiat_tolerance_value.IntVal? && inp.policy.fiat_tolerance_value.v < 0)) && inp.has_receipts_arr && FirstReceiptRefusal(inp.receipts).0 != "" ==> (reason == FirstReceiptRefusal(inp.receipts).0 && text == FirstReceiptRefusal(inp.receipts).1)
  ensures HashWalk(inp.raw_tree, "pp", 1, 0).0 == "" && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && inp.policy.custody.Str? && (inp.policy.custody.s == "self" || inp.policy.custody.s == "custodian") && !(inp.policy.fiat_tolerance_value.BadInt? || (inp.policy.fiat_tolerance_value.IntVal? && inp.policy.fiat_tolerance_value.v < 0)) && inp.has_receipts_arr && ValidReceipts(inp.receipts) && DayOrderBad(inp.receipts) ==> (reason == "REFUSED_DAY_ORDER" && text == "receipts must be in non-decreasing day order per token_code")
{
  eligCodes := {};
  eligJson := [];
  fiatTol := 0;

  var hashRef, hashDet, _ := CheckHashWalk(inp.raw_tree, "pp", 1, 0);
  if hashRef != "" {
    return hashRef, hashDet, {}, [], 0;
  }
  if inp.policy.NoPolicy? {
    return "REFUSED_POLICY_MISSING", "policy object is required", {}, [], 0;
  }
  if inp.profile.BadStr? {
    return "REFUSED_PROFILE_INVALID", "profile must be a string", {}, [], 0;
  }
  if !inp.policy.has_eligible_arr || |inp.policy.eligible_tokens| == 0 {
    return "REFUSED_ELIGIBLE_TOKENS", "policy.eligible_tokens must be a non-empty array", {}, [], 0;
  }

  var ti := 0;
  while ti < |inp.policy.eligible_tokens|
    invariant 0 <= ti <= |inp.policy.eligible_tokens|
    invariant forall j {:trigger inp.policy.eligible_tokens[j]} :: 0 <= j < ti ==> ValidEligibleToken(inp.policy.eligible_tokens[j])
    invariant eligCodes == EligibleCodes(inp.policy.eligible_tokens[..ti])
    invariant eligJson == EligibleJsonList(inp.policy.eligible_tokens[..ti])
  {
    assert inp.policy.eligible_tokens[..ti + 1][..ti] == inp.policy.eligible_tokens[..ti];
    var t := inp.policy.eligible_tokens[ti];
    if !ValidEligibleToken(t) {
      return "REFUSED_ELIGIBLE_TOKENS", "every eligible token needs a token_code and issuer_regime string", {}, [], 0;
    }
    eligCodes := eligCodes + {t.token_code.s};
    eligJson := eligJson + [t.raw_json];
    ti := ti + 1;
  }
  assert inp.policy.eligible_tokens[..|inp.policy.eligible_tokens|] == inp.policy.eligible_tokens;

  if !IsNonNegOptInt(inp.policy.conversion_window_hours) {
    return "REFUSED_WINDOW_INVALID", "policy.conversion_window_hours must be a non-negative integer", {}, [], 0;
  }
  if !IsNonNegOptInt(inp.policy.max_unconverted_value) {
    return "REFUSED_CAP_INVALID", "policy.max_unconverted_value must be a non-negative integer", {}, [], 0;
  }
  if !inp.policy.refund_rule.Str? || (inp.policy.refund_rule.s != "in_kind" && inp.policy.refund_rule.s != "fiat") {
    return "REFUSED_REFUND_RULE", "policy.refund_rule must be \"in_kind\" or \"fiat\"", {}, [], 0;
  }
  if !inp.policy.custody.Str? || (inp.policy.custody.s != "self" && inp.policy.custody.s != "custodian") {
    return "REFUSED_CUSTODY", "policy.custody must be \"self\" or \"custodian\"", {}, [], 0;
  }
  if inp.policy.fiat_tolerance_value.BadInt? || (inp.policy.fiat_tolerance_value.IntVal? && inp.policy.fiat_tolerance_value.v < 0) {
    return "REFUSED_TOLERANCE_INVALID", "policy.fiat_tolerance_value must be a non-negative integer", {}, [], 0;
  }
  fiatTol := EffectiveFiatTol(inp.policy);

  if !inp.has_receipts_arr {
    return "REFUSED_RECEIPTS_MISSING", "receipts array is required (possibly empty)", {}, [], 0;
  }

  var ri := 0;
  while ri < |inp.receipts|
    invariant 0 <= ri <= |inp.receipts|
    invariant FirstReceiptRefusal(inp.receipts[..ri]).0 == ""
    invariant ValidReceipts(inp.receipts[..ri])
  {
    assert inp.receipts[..ri + 1][..ri] == inp.receipts[..ri];
    var pair := ReceiptRefusalPair(inp.receipts[ri]);
    if pair.0 != "" {
      assert FirstReceiptRefusal(inp.receipts[..ri + 1]) == pair;
      var k := ri + 1;
      while k < |inp.receipts|
        invariant ri + 1 <= k <= |inp.receipts|
        invariant FirstReceiptRefusal(inp.receipts[..k]) == pair
      {
        assert inp.receipts[..k + 1][..k] == inp.receipts[..k];
        k := k + 1;
      }
      assert inp.receipts[..|inp.receipts|] == inp.receipts;
      return pair.0, pair.1, {}, [], 0;
    }
    ri := ri + 1;
  }
  assert inp.receipts[..|inp.receipts|] == inp.receipts;
  FirstReceiptRefusalEmptyIffValid(inp.receipts);

  var lastDay: map<string, string> := map[];
  var di := 0;
  while di < |inp.receipts|
    invariant 0 <= di <= |inp.receipts|
    invariant ValidReceipts(inp.receipts[..di])
    invariant lastDay == LastDayMap(inp.receipts[..di])
    invariant !DayOrderBad(inp.receipts[..di])
  {
    assert inp.receipts[..di + 1][..di] == inp.receipts[..di];
    var r := inp.receipts[di];
    if r.day.Str? {
      if r.token_code.s in lastDay && StrLt(r.day.s, lastDay[r.token_code.s]) {
        assert DayOrderBad(inp.receipts[..di + 1]);
        var k := di + 1;
        while k < |inp.receipts|
          invariant di + 1 <= k <= |inp.receipts|
          invariant ValidReceipts(inp.receipts[..k])
          invariant DayOrderBad(inp.receipts[..k])
        {
          assert inp.receipts[..k + 1][..k] == inp.receipts[..k];
          k := k + 1;
        }
        assert inp.receipts[..|inp.receipts|] == inp.receipts;
        return "REFUSED_DAY_ORDER", "receipts must be in non-decreasing day order per token_code", {}, [], 0;
      }
      lastDay := lastDay[r.token_code.s := r.day.s];
    }
    di := di + 1;
  }
  assert inp.receipts[..|inp.receipts|] == inp.receipts;
  return "", "", eligCodes, eligJson, fiatTol;
}

// Once a prefix has an unsafe sum, so does the whole list.
lemma UnsafeStays(rs: seq<ReceiptIn>, elig: set<string>, k: int)
  requires 0 <= k <= |rs| && ValidReceipts(rs)
  requires ValidReceipts(rs[..k]) && AnySumUnsafe(rs[..k], elig)
  ensures AnySumUnsafe(rs, elig)
  decreases |rs| - k
{
  if k == |rs| {
    assert rs[..k] == rs;
  } else {
    assert rs[..k + 1][..k] == rs[..k];
    UnsafeStays(rs, elig, k + 1);
  }
}

method {:isolate_assertions} AssessReceipts(rs: seq<ReceiptIn>, eligCodes: set<string>, win: int, cap: int, fiatTol: int)
  returns (
    unsafeSum: bool,
    inelList: seq<IneligibleTotal>,
    outsideList: seq<OutsideWindowItem>,
    capList: seq<CapBreachItem>,
    breaksList: seq<BreakItem>,
    peak: int,
    worstBp: int,
    worstTok: OptDay,
    totals: Totals
  )
  requires ValidReceipts(rs)
  ensures unsafeSum == (AnySumUnsafe(rs, eligCodes) || SumCarry(CarryMap(rs), DistinctTokens(rs)) > MAX_SAFE_INT)
  ensures !unsafeSum ==> (
    inelList == BuildIneligibleSeq(IneligibleOrderSpec(rs, eligCodes), IneligibleMapSpec(rs, eligCodes)) &&
    outsideList == OutsideWindowSpec(rs, win) &&
    capList == CapBreachSpec(rs, cap) &&
    breaksList == BreaksSpec(rs, fiatTol) &&
    peak == PeakUnconverted(rs) &&
    worstBp == (if WorstVarSpec(rs).0 < 0 then 0 else WorstVarSpec(rs).0) &&
    worstTok == WorstVarSpec(rs).1 &&
    totals == Totals(SumRec(rs), SumConv(rs), SumFiat(rs), SumRef(rs), SumCarry(CarryMap(rs), DistinctTokens(rs)))
  )
{
  var carry: map<string, int> := map[];
  var distinctToks: seq<string> := [];
  var inelOrder: seq<string> := [];
  var inelMap: map<string, int> := map[];
  outsideList := [];
  capList := [];
  breaksList := [];
  var totRec: int := 0;
  var totConv: int := 0;
  var totFiat: int := 0;
  var totRef: int := 0;
  peak := 0;
  var wBp: int := -1;
  var wTok: OptDay := NoDay;

  var i := 0;
  while i < |rs|
    invariant 0 <= i <= |rs|
    invariant ValidReceipts(rs[..i])
    invariant totRec == SumRec(rs[..i])
    invariant totConv == SumConv(rs[..i])
    invariant totFiat == SumFiat(rs[..i])
    invariant totRef == SumRef(rs[..i])
    invariant (wBp, wTok) == WorstVarSpec(rs[..i])
    invariant outsideList == OutsideWindowSpec(rs[..i], win)
    invariant inelOrder == IneligibleOrderSpec(rs[..i], eligCodes)
    invariant inelMap == IneligibleMapSpec(rs[..i], eligCodes)
    invariant carry == CarryMap(rs[..i])
    invariant distinctToks == DistinctTokens(rs[..i])
    invariant peak == PeakUnconverted(rs[..i])
    invariant capList == CapBreachSpec(rs[..i], cap)
    invariant breaksList == BreaksSpec(rs[..i], fiatTol)
    invariant !AnySumUnsafe(rs[..i], eligCodes)
  {
    assert rs[..i + 1][..i] == rs[..i];
    var r := rs[i];
    totRec := totRec + r.received_value.v;
    totConv := totConv + r.converted_value.v;
    totFiat := totFiat + r.fiat_credited_value.v;
    totRef := totRef + r.refunds_value.v;
    var opening := if r.token_code.s in carry then carry[r.token_code.s] else 0;
    var gross := opening + r.received_value.v;
    var inelCur := if r.token_code.s in inelMap then inelMap[r.token_code.s] else 0;
    var inelNext := inelCur + r.received_value.v;
    if totRec > MAX_SAFE_INT || totConv > MAX_SAFE_INT || totFiat > MAX_SAFE_INT || totRef > MAX_SAFE_INT ||
       (!(r.token_code.s in eligCodes) && inelNext > MAX_SAFE_INT) || gross > MAX_SAFE_INT {
      assert AnySumUnsafe(rs[..i + 1], eligCodes);
      UnsafeStays(rs, eligCodes, i + 1);
      return true, [], [], [], [], 0, 0, NoDay, Totals(0, 0, 0, 0, 0);
    }

    if !(r.token_code.s in eligCodes) {
      if !(r.token_code.s in inelOrder) {
        inelOrder := inelOrder + [r.token_code.s];
      }
      inelMap := inelMap[r.token_code.s := inelNext];
    }
    if r.max_hours_to_conversion.v > win {
      outsideList := outsideList + [OutsideWindowItem(r.token_code.s, DayOf(r), r.received_value.v, r.max_hours_to_conversion.v, win)];
    }
    if r.conversion_rate_variance_bp.v > wBp {
      wBp := r.conversion_rate_variance_bp.v;
      wTok := SomeDay(r.token_code.s);
    }
    var closing := gross - r.converted_value.v - r.refunds_value.v;
    if closing < 0 {
      breaksList := breaksList + [BreakItem("RECEIPT_IDENTITY_BREAK", r.token_code.s, DayOf(r), closing, "converted plus refunds exceed tokens received plus carry for this line")];
      closing := 0;
    }
    carry := carry[r.token_code.s := closing];
    if !(r.token_code.s in distinctToks) {
      distinctToks := distinctToks + [r.token_code.s];
    }
    if closing > peak {
      peak := closing;
    }
    if closing > cap {
      capList := capList + [CapBreachItem(r.token_code.s, DayOf(r), closing, cap)];
    }
    var fiatDelta := r.converted_value.v - r.fiat_credited_value.v;
    if fiatDelta > fiatTol {
      breaksList := breaksList + [BreakItem("FIAT_CREDIT_SHORT", r.token_code.s, DayOf(r), fiatDelta, "fiat credited is short of converted value beyond tolerance")];
    } else if -fiatDelta > fiatTol {
      breaksList := breaksList + [BreakItem("FIAT_CREDIT_OVER", r.token_code.s, DayOf(r), -fiatDelta, "fiat credited exceeds converted value beyond tolerance")];
    }
    i := i + 1;
  }
  assert rs[..|rs|] == rs;

  var closingSum: int := 0;
  var si := 0;
  while si < |distinctToks|
    invariant 0 <= si <= |distinctToks|
    invariant closingSum == SumCarry(carry, distinctToks[..si])
  {
    assert distinctToks[..si + 1][..si] == distinctToks[..si];
    var tk := distinctToks[si];
    closingSum := closingSum + (if tk in carry then carry[tk] else 0);
    si := si + 1;
  }
  assert distinctToks[..|distinctToks|] == distinctToks;
  if closingSum > MAX_SAFE_INT {
    return true, [], [], [], [], 0, 0, NoDay, Totals(0, 0, 0, 0, 0);
  }

  inelList := [];
  var ii := 0;
  while ii < |inelOrder|
    invariant 0 <= ii <= |inelOrder|
    invariant inelList == BuildIneligibleSeq(inelOrder[..ii], inelMap)
  {
    assert inelOrder[..ii + 1][..ii] == inelOrder[..ii];
    var tk := inelOrder[ii];
    inelList := inelList + [IneligibleTotal(tk, if tk in inelMap then inelMap[tk] else 0)];
    ii := ii + 1;
  }
  assert inelOrder[..|inelOrder|] == inelOrder;

  unsafeSum := false;
  worstBp := if wBp < 0 then 0 else wBp;
  worstTok := wTok;
  totals := Totals(totRec, totConv, totFiat, totRef, closingSum);
}

predicate ReadsClean(inp: Input)
{
  HashWalk(inp.raw_tree, "pp", 1, 0).0 == ""
}
predicate IsRefused(o: Output)
{
  o.outcome == "refused"
}

method TwinCompute(inp: Input) returns (o: Output)
  ensures (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && inp.policy.conversion_window_hours.IntVal? && inp.policy.max_unconverted_value.IntVal?)
  ensures o.outcome == "refused" || o.outcome == "assessed"
  ensures o.rounding_rule == ROUNDING_RULE
  ensures IsRefused(o) <==> (o.verdict == "REFUSED")
  ensures IsRefused(o) ==> (o.warnings == [o.refusal_reason] && o.totals == Totals(0, 0, 0, 0, 0) && o.profile == "" && o.policy_echo == EMPTY_ECHO && o.ineligible_tokens_received == [] && o.conversions_outside_window == [] && o.cap_breach_days == [] && o.breaks == [] && o.peak_unconverted_value == 0 && o.worst_conversion_variance_bp == 0 && o.worst_variance_token_code == NoDay)
  ensures HashWalk(inp.raw_tree, "pp", 1, 0).0 != "" ==> (o.outcome == "refused" && o.refusal_reason == HashWalk(inp.raw_tree, "pp", 1, 0).0 && o.refusal_text == HashWalk(inp.raw_tree, "pp", 1, 0).1)
  ensures ReadsClean(inp) && inp.policy.NoPolicy? ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_POLICY_MISSING" && o.refusal_text == "policy object is required")
  ensures ReadsClean(inp) && inp.policy.PolicyIn? && inp.profile.BadStr? ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_PROFILE_INVALID" && o.refusal_text == "profile must be a string")
  ensures ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && (!inp.policy.has_eligible_arr || |inp.policy.eligible_tokens| == 0) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_ELIGIBLE_TOKENS" && o.refusal_text == "policy.eligible_tokens must be a non-empty array")
  ensures ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (exists i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| && !ValidEligibleToken(inp.policy.eligible_tokens[i])) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_ELIGIBLE_TOKENS" && o.refusal_text == "every eligible token needs a token_code and issuer_regime string")
  ensures ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && !IsNonNegOptInt(inp.policy.conversion_window_hours) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_WINDOW_INVALID" && o.refusal_text == "policy.conversion_window_hours must be a non-negative integer")
  ensures ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && !IsNonNegOptInt(inp.policy.max_unconverted_value) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_CAP_INVALID" && o.refusal_text == "policy.max_unconverted_value must be a non-negative integer")
  ensures ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && (!inp.policy.refund_rule.Str? || (inp.policy.refund_rule.s != "in_kind" && inp.policy.refund_rule.s != "fiat")) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_REFUND_RULE" && o.refusal_text == "policy.refund_rule must be \"in_kind\" or \"fiat\"")
  ensures ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && (!inp.policy.custody.Str? || (inp.policy.custody.s != "self" && inp.policy.custody.s != "custodian")) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_CUSTODY" && o.refusal_text == "policy.custody must be \"self\" or \"custodian\"")
  ensures ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && inp.policy.custody.Str? && (inp.policy.custody.s == "self" || inp.policy.custody.s == "custodian") && (inp.policy.fiat_tolerance_value.BadInt? || (inp.policy.fiat_tolerance_value.IntVal? && inp.policy.fiat_tolerance_value.v < 0)) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_TOLERANCE_INVALID" && o.refusal_text == "policy.fiat_tolerance_value must be a non-negative integer")
  ensures ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && inp.policy.custody.Str? && (inp.policy.custody.s == "self" || inp.policy.custody.s == "custodian") && !(inp.policy.fiat_tolerance_value.BadInt? || (inp.policy.fiat_tolerance_value.IntVal? && inp.policy.fiat_tolerance_value.v < 0)) && !inp.has_receipts_arr ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_RECEIPTS_MISSING" && o.refusal_text == "receipts array is required (possibly empty)")
  ensures ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && inp.policy.custody.Str? && (inp.policy.custody.s == "self" || inp.policy.custody.s == "custodian") && !(inp.policy.fiat_tolerance_value.BadInt? || (inp.policy.fiat_tolerance_value.IntVal? && inp.policy.fiat_tolerance_value.v < 0)) && inp.has_receipts_arr && FirstReceiptRefusal(inp.receipts).0 != "" ==> (o.outcome == "refused" && o.refusal_reason == FirstReceiptRefusal(inp.receipts).0 && o.refusal_text == FirstReceiptRefusal(inp.receipts).1)
  ensures ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && inp.policy.custody.Str? && (inp.policy.custody.s == "self" || inp.policy.custody.s == "custodian") && !(inp.policy.fiat_tolerance_value.BadInt? || (inp.policy.fiat_tolerance_value.IntVal? && inp.policy.fiat_tolerance_value.v < 0)) && inp.has_receipts_arr && ValidReceipts(inp.receipts) && DayOrderBad(inp.receipts) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_DAY_ORDER" && o.refusal_text == "receipts must be in non-decreasing day order per token_code")
  ensures (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && ValidReceipts(inp.receipts) && o.refusal_reason == "" && o.refusal_text == "" && o.profile == (if inp.profile.Str? then inp.profile.s else "generic"))
  ensures (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && o.policy_echo == PolicyEcho(EligibleJsonList(inp.policy.eligible_tokens), inp.policy.conversion_window_hours.v, inp.policy.max_unconverted_value.v, inp.policy.refund_rule.s, inp.policy.custody.s, EffectiveFiatTol(inp.policy)))
  ensures (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && ValidReceipts(inp.receipts) && o.ineligible_tokens_received == BuildIneligibleSeq(IneligibleOrderSpec(inp.receipts, EligibleCodes(inp.policy.eligible_tokens)), IneligibleMapSpec(inp.receipts, EligibleCodes(inp.policy.eligible_tokens))) && o.conversions_outside_window == OutsideWindowSpec(inp.receipts, inp.policy.conversion_window_hours.v) && o.cap_breach_days == CapBreachSpec(inp.receipts, inp.policy.max_unconverted_value.v))
  ensures (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && ValidReceipts(inp.receipts) && o.reconciliation_identity == RECON_IDENTITY && o.reconciliation_fiat_tol == EffectiveFiatTol(inp.policy) && o.breaks == BreaksSpec(inp.receipts, EffectiveFiatTol(inp.policy)))
  ensures (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && ValidReceipts(inp.receipts) && o.peak_unconverted_value == PeakUnconverted(inp.receipts) && o.worst_conversion_variance_bp == (if WorstVarSpec(inp.receipts).0 < 0 then 0 else WorstVarSpec(inp.receipts).0) && o.worst_variance_token_code == WorstVarSpec(inp.receipts).1)
  ensures (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && ValidReceipts(inp.receipts) && o.totals == Totals(SumRec(inp.receipts), SumConv(inp.receipts), SumFiat(inp.receipts), SumRef(inp.receipts), SumCarry(CarryMap(inp.receipts), DistinctTokens(inp.receipts))))
  ensures (o.outcome == "assessed") ==> (o.verdict == (if |o.ineligible_tokens_received| > 0 || |o.conversions_outside_window| > 0 || |o.cap_breach_days| > 0 then "NONCONFORMING" else if |o.breaks| > 0 then "CONFORMS_WITH_BREAKS" else "CONFORMS"))
  ensures (o.outcome == "assessed") ==> (o.warnings == (if o.verdict == "CONFORMS" then [] else [o.verdict]))
{
  var reason, text, eligCodes, eligJson, fiatTol := ValidatePolicyAndReceipts(inp);
  if reason != "" {
    o := MakeRefused(reason, text);
    return;
  }

  var unsafeSum, inelList, outsideList, capList, breaksList, peak, worstBp, worstTok, totals :=
    AssessReceipts(inp.receipts, eligCodes, inp.policy.conversion_window_hours.v, inp.policy.max_unconverted_value.v, fiatTol);
  if unsafeSum {
    o := MakeRefused("REFUSED_SUM_UNSAFE", UNSAFE_SUM_TEXT);
    return;
  }

  var policyViol := |inelList| > 0 || |outsideList| > 0 || |capList| > 0;
  var verdict := if policyViol then "NONCONFORMING" else if |breaksList| > 0 then "CONFORMS_WITH_BREAKS" else "CONFORMS";
  var prof := if inp.profile.Str? then inp.profile.s else "generic";
  var warns := if verdict == "CONFORMS" then [] else [verdict];
  var echo := PolicyEcho(eligJson, inp.policy.conversion_window_hours.v, inp.policy.max_unconverted_value.v, inp.policy.refund_rule.s, inp.policy.custody.s, fiatTol);

  o := Output("assessed", "", "", prof, ROUNDING_RULE, echo, inelList, outsideList, capList, RECON_IDENTITY, fiatTol, breaksList, peak, worstBp, worstTok, totals, verdict, warns);
}

method TwinComputeFull(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (o: Output)
{
  hide *;
  reveal ReadsClean, IsRefused;
  o := TwinCompute(inp);
  assert (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && inp.policy.conversion_window_hours.IntVal? && inp.policy.max_unconverted_value.IntVal?);
  assert o.outcome == "refused" || o.outcome == "assessed";
  assert o.rounding_rule == ROUNDING_RULE;
  assert IsRefused(o) <==> (o.verdict == "REFUSED");
  assert IsRefused(o) ==> (o.warnings == [o.refusal_reason] && o.totals == Totals(0, 0, 0, 0, 0) && o.profile == "" && o.policy_echo == EMPTY_ECHO && o.ineligible_tokens_received == [] && o.conversions_outside_window == [] && o.cap_breach_days == [] && o.breaks == [] && o.peak_unconverted_value == 0 && o.worst_conversion_variance_bp == 0 && o.worst_variance_token_code == NoDay);
  assert HashWalk(inp.raw_tree, "pp", 1, 0).0 != "" ==> (o.outcome == "refused" && o.refusal_reason == HashWalk(inp.raw_tree, "pp", 1, 0).0 && o.refusal_text == HashWalk(inp.raw_tree, "pp", 1, 0).1);
  assert ReadsClean(inp) && inp.policy.NoPolicy? ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_POLICY_MISSING" && o.refusal_text == "policy object is required");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && inp.profile.BadStr? ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_PROFILE_INVALID" && o.refusal_text == "profile must be a string");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && (!inp.policy.has_eligible_arr || |inp.policy.eligible_tokens| == 0) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_ELIGIBLE_TOKENS" && o.refusal_text == "policy.eligible_tokens must be a non-empty array");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (exists i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| && !ValidEligibleToken(inp.policy.eligible_tokens[i])) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_ELIGIBLE_TOKENS" && o.refusal_text == "every eligible token needs a token_code and issuer_regime string");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && !IsNonNegOptInt(inp.policy.conversion_window_hours) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_WINDOW_INVALID" && o.refusal_text == "policy.conversion_window_hours must be a non-negative integer");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && !IsNonNegOptInt(inp.policy.max_unconverted_value) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_CAP_INVALID" && o.refusal_text == "policy.max_unconverted_value must be a non-negative integer");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && (!inp.policy.refund_rule.Str? || (inp.policy.refund_rule.s != "in_kind" && inp.policy.refund_rule.s != "fiat")) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_REFUND_RULE" && o.refusal_text == "policy.refund_rule must be \"in_kind\" or \"fiat\"");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && (!inp.policy.custody.Str? || (inp.policy.custody.s != "self" && inp.policy.custody.s != "custodian")) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_CUSTODY" && o.refusal_text == "policy.custody must be \"self\" or \"custodian\"");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && inp.policy.custody.Str? && (inp.policy.custody.s == "self" || inp.policy.custody.s == "custodian") && (inp.policy.fiat_tolerance_value.BadInt? || (inp.policy.fiat_tolerance_value.IntVal? && inp.policy.fiat_tolerance_value.v < 0)) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_TOLERANCE_INVALID" && o.refusal_text == "policy.fiat_tolerance_value must be a non-negative integer");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && inp.policy.custody.Str? && (inp.policy.custody.s == "self" || inp.policy.custody.s == "custodian") && !(inp.policy.fiat_tolerance_value.BadInt? || (inp.policy.fiat_tolerance_value.IntVal? && inp.policy.fiat_tolerance_value.v < 0)) && !inp.has_receipts_arr ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_RECEIPTS_MISSING" && o.refusal_text == "receipts array is required (possibly empty)");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && inp.policy.custody.Str? && (inp.policy.custody.s == "self" || inp.policy.custody.s == "custodian") && !(inp.policy.fiat_tolerance_value.BadInt? || (inp.policy.fiat_tolerance_value.IntVal? && inp.policy.fiat_tolerance_value.v < 0)) && inp.has_receipts_arr && FirstReceiptRefusal(inp.receipts).0 != "" ==> (o.outcome == "refused" && o.refusal_reason == FirstReceiptRefusal(inp.receipts).0 && o.refusal_text == FirstReceiptRefusal(inp.receipts).1);
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && inp.policy.custody.Str? && (inp.policy.custody.s == "self" || inp.policy.custody.s == "custodian") && !(inp.policy.fiat_tolerance_value.BadInt? || (inp.policy.fiat_tolerance_value.IntVal? && inp.policy.fiat_tolerance_value.v < 0)) && inp.has_receipts_arr && ValidReceipts(inp.receipts) && DayOrderBad(inp.receipts) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_DAY_ORDER" && o.refusal_text == "receipts must be in non-decreasing day order per token_code");
  assert (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && ValidReceipts(inp.receipts) && o.refusal_reason == "" && o.refusal_text == "" && o.profile == (if inp.profile.Str? then inp.profile.s else "generic"));
  assert (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && o.policy_echo == PolicyEcho(EligibleJsonList(inp.policy.eligible_tokens), inp.policy.conversion_window_hours.v, inp.policy.max_unconverted_value.v, inp.policy.refund_rule.s, inp.policy.custody.s, EffectiveFiatTol(inp.policy)));
  assert (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && ValidReceipts(inp.receipts) && o.ineligible_tokens_received == BuildIneligibleSeq(IneligibleOrderSpec(inp.receipts, EligibleCodes(inp.policy.eligible_tokens)), IneligibleMapSpec(inp.receipts, EligibleCodes(inp.policy.eligible_tokens))) && o.conversions_outside_window == OutsideWindowSpec(inp.receipts, inp.policy.conversion_window_hours.v) && o.cap_breach_days == CapBreachSpec(inp.receipts, inp.policy.max_unconverted_value.v));
  assert (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && ValidReceipts(inp.receipts) && o.reconciliation_identity == RECON_IDENTITY && o.reconciliation_fiat_tol == EffectiveFiatTol(inp.policy) && o.breaks == BreaksSpec(inp.receipts, EffectiveFiatTol(inp.policy)));
  assert (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && ValidReceipts(inp.receipts) && o.peak_unconverted_value == PeakUnconverted(inp.receipts) && o.worst_conversion_variance_bp == (if WorstVarSpec(inp.receipts).0 < 0 then 0 else WorstVarSpec(inp.receipts).0) && o.worst_variance_token_code == WorstVarSpec(inp.receipts).1);
  assert (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && ValidReceipts(inp.receipts) && o.totals == Totals(SumRec(inp.receipts), SumConv(inp.receipts), SumFiat(inp.receipts), SumRef(inp.receipts), SumCarry(CarryMap(inp.receipts), DistinctTokens(inp.receipts))));
  assert (o.outcome == "assessed") ==> (o.verdict == (if |o.ineligible_tokens_received| > 0 || |o.conversions_outside_window| > 0 || |o.cap_breach_days| > 0 then "NONCONFORMING" else if |o.breaks| > 0 then "CONFORMS_WITH_BREAKS" else "CONFORMS"));
  assert (o.outcome == "assessed") ==> (o.warnings == (if o.verdict == "CONFORMS" then [] else [o.verdict]));
}

lemma WitnessConstants()
  ensures ROUNDING_RULE == "integer minor units; exact integer identity checks; no rounding applied"
  ensures RECON_IDENTITY == "per line: received_value = converted_value + refunds_value + carry change; converted_value = fiat_credited_value within fiat_tolerance_value"
  ensures UNSAFE_SUM_TEXT == "a running total or carry exceeds Number.MAX_SAFE_INTEGER (9007199254740991); the verdict would rest on a rounded sum"
  ensures MAX_SAFE_INT == 9007199254740991
  ensures PP_MAX_DEPTH == 504
  ensures PP_MAX_ELEMENTS == 199000
{}

lemma WitnessHelpers()
  ensures IsDayStr("2026-03-02")
  ensures !IsDayStr("2026-3-02")
  ensures !IsDayStr("2026/03/02")
  ensures !IsDayStr("202a-03-02")
  ensures StrLt("2026-03-02", "2026-03-05")
  ensures !StrLt("2026-03-05", "2026-03-02")
  ensures !StrLt("2026-03-02", "2026-03-02")
  ensures HashWalk(JLeaf(0), "pp", 1, 0) == ("", "", 1)
  ensures HashWalk(JLeaf(1), "pp", 1, 0) == ("REFUSED_INPUT_UNSAFE_NUMBER", "pp: non_finite", 1)
  ensures HashWalk(JLeaf(2), "pp", 1, 0) == ("REFUSED_INPUT_UNSAFE_NUMBER", "pp: unsafe_integer", 1)
  ensures HashWalk(JLeaf(0), "pp", 505, 0) == ("REFUSED_INPUT_HASH_LIMIT", "pp: too_deep", 0)
  ensures HashWalk(JLeaf(0), "pp", 1, 199000) == ("REFUSED_INPUT_HASH_LIMIT", "pp: too_many_values", 199001)
{
  assert "pp" + ": non_finite" == "pp: non_finite";
  assert "pp" + ": unsafe_integer" == "pp: unsafe_integer";
  assert "pp" + ": too_deep" == "pp: too_deep";
  assert "pp" + ": too_many_values" == "pp: too_many_values";
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(inp: Input)
{
  var o := TwinCompute(inp);
  assert o.outcome == "refused" || o.outcome == "assessed";
  assert o.rounding_rule == ROUNDING_RULE;
  assert IsRefused(o) <==> (o.verdict == "REFUSED");
  assert IsRefused(o) ==> (o.warnings == [o.refusal_reason] && o.totals == Totals(0, 0, 0, 0, 0) && o.profile == "" && o.policy_echo == EMPTY_ECHO && o.ineligible_tokens_received == [] && o.conversions_outside_window == [] && o.cap_breach_days == [] && o.breaks == [] && o.peak_unconverted_value == 0 && o.worst_conversion_variance_bp == 0 && o.worst_variance_token_code == NoDay);
  assert HashWalk(inp.raw_tree, "pp", 1, 0).0 != "" ==> (o.outcome == "refused" && o.refusal_reason == HashWalk(inp.raw_tree, "pp", 1, 0).0 && o.refusal_text == HashWalk(inp.raw_tree, "pp", 1, 0).1);
  assert ReadsClean(inp) && inp.policy.NoPolicy? ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_POLICY_MISSING" && o.refusal_text == "policy object is required");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && inp.profile.BadStr? ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_PROFILE_INVALID" && o.refusal_text == "profile must be a string");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && (!inp.policy.has_eligible_arr || |inp.policy.eligible_tokens| == 0) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_ELIGIBLE_TOKENS" && o.refusal_text == "policy.eligible_tokens must be a non-empty array");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (exists i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| && !ValidEligibleToken(inp.policy.eligible_tokens[i])) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_ELIGIBLE_TOKENS" && o.refusal_text == "every eligible token needs a token_code and issuer_regime string");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && !IsNonNegOptInt(inp.policy.conversion_window_hours) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_WINDOW_INVALID" && o.refusal_text == "policy.conversion_window_hours must be a non-negative integer");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && !IsNonNegOptInt(inp.policy.max_unconverted_value) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_CAP_INVALID" && o.refusal_text == "policy.max_unconverted_value must be a non-negative integer");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && (!inp.policy.refund_rule.Str? || (inp.policy.refund_rule.s != "in_kind" && inp.policy.refund_rule.s != "fiat")) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_REFUND_RULE" && o.refusal_text == "policy.refund_rule must be \"in_kind\" or \"fiat\"");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && (!inp.policy.custody.Str? || (inp.policy.custody.s != "self" && inp.policy.custody.s != "custodian")) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_CUSTODY" && o.refusal_text == "policy.custody must be \"self\" or \"custodian\"");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && inp.policy.custody.Str? && (inp.policy.custody.s == "self" || inp.policy.custody.s == "custodian") && (inp.policy.fiat_tolerance_value.BadInt? || (inp.policy.fiat_tolerance_value.IntVal? && inp.policy.fiat_tolerance_value.v < 0)) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_TOLERANCE_INVALID" && o.refusal_text == "policy.fiat_tolerance_value must be a non-negative integer");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && inp.policy.custody.Str? && (inp.policy.custody.s == "self" || inp.policy.custody.s == "custodian") && !(inp.policy.fiat_tolerance_value.BadInt? || (inp.policy.fiat_tolerance_value.IntVal? && inp.policy.fiat_tolerance_value.v < 0)) && !inp.has_receipts_arr ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_RECEIPTS_MISSING" && o.refusal_text == "receipts array is required (possibly empty)");
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && inp.policy.custody.Str? && (inp.policy.custody.s == "self" || inp.policy.custody.s == "custodian") && !(inp.policy.fiat_tolerance_value.BadInt? || (inp.policy.fiat_tolerance_value.IntVal? && inp.policy.fiat_tolerance_value.v < 0)) && inp.has_receipts_arr && FirstReceiptRefusal(inp.receipts).0 != "" ==> (o.outcome == "refused" && o.refusal_reason == FirstReceiptRefusal(inp.receipts).0 && o.refusal_text == FirstReceiptRefusal(inp.receipts).1);
  assert ReadsClean(inp) && inp.policy.PolicyIn? && !inp.profile.BadStr? && inp.policy.has_eligible_arr && |inp.policy.eligible_tokens| > 0 && (forall i {:trigger inp.policy.eligible_tokens[i]} :: 0 <= i < |inp.policy.eligible_tokens| ==> ValidEligibleToken(inp.policy.eligible_tokens[i])) && IsNonNegOptInt(inp.policy.conversion_window_hours) && IsNonNegOptInt(inp.policy.max_unconverted_value) && inp.policy.refund_rule.Str? && (inp.policy.refund_rule.s == "in_kind" || inp.policy.refund_rule.s == "fiat") && inp.policy.custody.Str? && (inp.policy.custody.s == "self" || inp.policy.custody.s == "custodian") && !(inp.policy.fiat_tolerance_value.BadInt? || (inp.policy.fiat_tolerance_value.IntVal? && inp.policy.fiat_tolerance_value.v < 0)) && inp.has_receipts_arr && ValidReceipts(inp.receipts) && DayOrderBad(inp.receipts) ==> (o.outcome == "refused" && o.refusal_reason == "REFUSED_DAY_ORDER" && o.refusal_text == "receipts must be in non-decreasing day order per token_code");
  assert (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && ValidReceipts(inp.receipts) && o.refusal_reason == "" && o.refusal_text == "" && o.profile == (if inp.profile.Str? then inp.profile.s else "generic"));
  assert (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && o.policy_echo == PolicyEcho(EligibleJsonList(inp.policy.eligible_tokens), inp.policy.conversion_window_hours.v, inp.policy.max_unconverted_value.v, inp.policy.refund_rule.s, inp.policy.custody.s, EffectiveFiatTol(inp.policy)));
  assert (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && ValidReceipts(inp.receipts) && o.ineligible_tokens_received == BuildIneligibleSeq(IneligibleOrderSpec(inp.receipts, EligibleCodes(inp.policy.eligible_tokens)), IneligibleMapSpec(inp.receipts, EligibleCodes(inp.policy.eligible_tokens))) && o.conversions_outside_window == OutsideWindowSpec(inp.receipts, inp.policy.conversion_window_hours.v) && o.cap_breach_days == CapBreachSpec(inp.receipts, inp.policy.max_unconverted_value.v));
  assert (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && ValidReceipts(inp.receipts) && o.reconciliation_identity == RECON_IDENTITY && o.reconciliation_fiat_tol == EffectiveFiatTol(inp.policy) && o.breaks == BreaksSpec(inp.receipts, EffectiveFiatTol(inp.policy)));
  assert (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && ValidReceipts(inp.receipts) && o.peak_unconverted_value == PeakUnconverted(inp.receipts) && o.worst_conversion_variance_bp == (if WorstVarSpec(inp.receipts).0 < 0 then 0 else WorstVarSpec(inp.receipts).0) && o.worst_variance_token_code == WorstVarSpec(inp.receipts).1);
  assert (o.outcome == "assessed") ==> (inp.policy.PolicyIn? && ValidReceipts(inp.receipts) && o.totals == Totals(SumRec(inp.receipts), SumConv(inp.receipts), SumFiat(inp.receipts), SumRef(inp.receipts), SumCarry(CarryMap(inp.receipts), DistinctTokens(inp.receipts))));
  assert (o.outcome == "assessed") ==> (o.verdict == (if |o.ineligible_tokens_received| > 0 || |o.conversions_outside_window| > 0 || |o.cap_breach_days| > 0 then "NONCONFORMING" else if |o.breaks| > 0 then "CONFORMS_WITH_BREAKS" else "CONFORMS"));
  assert (o.outcome == "assessed") ==> (o.warnings == (if o.verdict == "CONFORMS" then [] else [o.verdict]));
}
