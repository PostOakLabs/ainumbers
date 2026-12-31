// Exact-integer specification of the stablecoin refund-dispute check.
//
// Strings are seq<char>; amounts, timestamps, counters and fees are exact int.
// The raw policy_parameters cross as a JVal tree, so every shape check,
// hashability walk, allowlist check, decision scan, fee floor, break list,
// conservation total and verdict is decided here.
//
// Scope notes:
//  - Only the output payload is produced; side-channel flag lists are outside it.
//  - refund_requests entries are never read and are not represented.
//  - Amounts are integers; the early-withdrawal fee is the integer floor of
//    amount_minor * early_withdrawal_fee_bp / 10000.

const MAX_SAFE: int := 9007199254740991
const PP_MAX_DEPTH: int := 504
const PP_MAX_ELEMENTS: int := 199000
const WALK_FUEL: int := 200100

const RULE_LOCKED: string := "payment_still_locked"
const RULE_ALO: string := "refund_is_all_or_nothing"
const RULE_STATE: string := "terminal_state_mismatch"
const RULE_AMOUNT: string := "reported_amount_mismatch"

const FEE_ROUNDING: string := "floor(amount_minor * early_withdrawal_fee_bp / 10000)"
const EXPECTED_PROFILE: string := "refund_protocol_a7ae494 | generic"

// ---- data types ----

datatype JVal =
  JNull |
  JBool(b: bool) |
  JInt(n: int) |
  JFloat(tag: string) |
  JStr(s: string) |
  JArr(a: seq<JVal>) |
  JObj(ps: seq<JPair>)

datatype JPair = JPair(k: string, v: JVal)

datatype MaybeJ = NoField | Field(v: JVal)

datatype OptStr = NoStr | HasStr(s: string)
datatype OptInt = NoInt | HasInt(x: int)

datatype Params = Params(
  lock: int,
  fee_bp: int,
  partial: bool,
  as_of: OptInt,
  role: OptStr
)

datatype Pay = Pay(
  ref: string,
  amount: int,
  paid_at: int,
  early: OptInt,
  rep_state: OptStr,
  rep_ref: OptInt,
  rep_rel: OptInt,
  decisions: seq<int>
)

datatype BVal = BStr(s: string) | BInt(n: int)
datatype Break = Break(payment_ref: string, rule: string, fld: string, reported: BVal, expected: BVal)

datatype Expected = Expected(
  payment_ref: string,
  terminal_state: string,
  refunded_minor: int,
  released_minor: int,
  fee_minor: int,
  held_minor: int
)

datatype PerPay = PerPay(
  payment_ref: string,
  paid_minor: int,
  refunded_minor: int,
  released_minor: int,
  fee_minor: int,
  held_minor: int,
  balanced: bool
)

datatype Total = Total(
  paid_minor: int,
  refunded_minor: int,
  released_minor: int,
  fee_minor: int,
  held_minor: int,
  balanced: bool
)

datatype Conservation = Conservation(
  per_payment: seq<PerPay>,
  total: Total,
  balanced: bool
)

datatype Out = Out(
  refused: bool,
  reason: string,
  detail: string,
  expected_profile: string,
  refused_count: int,
  issues: seq<string>,
  profile: string,
  rules_basis: string,
  fee_rounding: string,
  arbiter_role: OptStr,
  expected: seq<Expected>,
  breaks: seq<Break>,
  conservation: Conservation,
  verdict: string
)

datatype HashRef = HashRef(reason: string, detail: string)
datatype OptRef = NoRef | SomeRef(r: HashRef)
datatype WalkRes = WalkRes(n: int, r: OptRef)

datatype DRes = DBad(detail: string) | DSumBad | DGood(xs: seq<int>)
datatype OneRes = OneBad(detail: string) | OneGood(p: Pay)
datatype PayScan = PayBad(detail: string) | PaySumBad | PayOk(pays: seq<Pay>)

datatype Core = Core(terminal: string, refunded: int, released: int, fee: int, held: int)
datatype PayRes = PayRes(
  terminal: string,
  refunded: int,
  released: int,
  fee: int,
  held: int,
  breaks: seq<Break>,
  balanced: bool,
  conservative: bool
)

// ---- JVal accessors ----

function ObjPairs(v: JVal): seq<JPair>
{
  match v
  {
    case JObj(ps) => ps
    case _ => []
  }
}

function ArrItems(v: JVal): seq<JVal>
{
  match v
  {
    case JArr(a) => a
    case _ => []
  }
}

function StrVal(v: JVal): string
{
  match v
  {
    case JStr(s) => s
    case _ => ""
  }
}

function IntVal(v: JVal): int
{
  match v
  {
    case JInt(n) => n
    case _ => 0
  }
}

function BoolVal(v: JVal): bool
{
  match v
  {
    case JBool(b) => b
    case _ => false
  }
}

function IsObj(v: JVal): bool
{
  match v
  {
    case JObj(_) => true
    case _ => false
  }
}

function IsJNull(v: JVal): bool
{
  match v
  {
    case JNull => true
    case _ => false
  }
}

function IsJStr(v: JVal): bool
{
  match v
  {
    case JStr(_) => true
    case _ => false
  }
}

function IsJArr(v: JVal): bool
{
  match v
  {
    case JArr(_) => true
    case _ => false
  }
}

function IsJBool(v: JVal): bool
{
  match v
  {
    case JBool(_) => true
    case _ => false
  }
}

function IsCount(v: JVal): bool
{
  match v
  {
    case JInt(n) => 0 <= n && n <= MAX_SAFE
    case _ => false
  }
}

// ---- exact integer text ----

function DigitChar(d: int): char
{
  if d <= 0 then '0'
  else if d == 1 then '1'
  else if d == 2 then '2'
  else if d == 3 then '3'
  else if d == 4 then '4'
  else if d == 5 then '5'
  else if d == 6 then '6'
  else if d == 7 then '7'
  else if d == 8 then '8'
  else '9'
}

function NatText(n: nat): string
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else NatText(n / 10) + [DigitChar(n % 10)]
}

function IntText(n: int): string
{
  if n < 0 then "-" + NatText((-n) as nat) else NatText(n as nat)
}

// ---- object key lookup and key sort ----

function {:fuel 8} Lookup(ps: seq<JPair>, k: string): MaybeJ
  decreases |ps|
{
  if |ps| == 0 then NoField
  else if ps[0].k == k then Field(ps[0].v)
  else Lookup(ps[1..], k)
}

function HasField(ps: seq<JPair>, k: string): bool
{
  match Lookup(ps, k)
  {
    case NoField => false
    case Field(_) => true
  }
}

function FV(ps: seq<JPair>, k: string): JVal
{
  match Lookup(ps, k)
  {
    case NoField => JNull
    case Field(v) => v
  }
}

function LexLess(a: string, b: string): bool
  decreases |a| + |b|
{
  if |a| == 0 then |b| > 0
  else if |b| == 0 then false
  else if (a[0] as int) != (b[0] as int) then (a[0] as int) < (b[0] as int)
  else LexLess(a[1..], b[1..])
}

function InsertPair(ps: seq<JPair>, p: JPair): seq<JPair>
  decreases |ps|
{
  if |ps| == 0 then [p]
  else if LexLess(p.k, ps[0].k) then [p] + ps
  else [ps[0]] + InsertPair(ps[1..], p)
}

function SortPairs(ps: seq<JPair>): seq<JPair>
  decreases |ps|
{
  if |ps| == 0 then []
  else InsertPair(SortPairs(ps[1..]), ps[0])
}

// ---- hashability walk ----

function Walk(v: JVal, path: string, depth: int, maxDepth: int, maxElem: int, n: int, fuel: nat): WalkRes
  decreases fuel
{
  if fuel == 0 then WalkRes(n, NoRef)
  else if depth > maxDepth then WalkRes(n, SomeRef(HashRef("REFUSED_INPUT_HASH_LIMIT", path + ": too_deep")))
  else if n + 1 > maxElem then WalkRes(n + 1, SomeRef(HashRef("REFUSED_INPUT_HASH_LIMIT", path + ": too_many_values")))
  else
    var n1 := n + 1;
    match v
    {
      case JFloat(tag) =>
        if tag == "fraction" then WalkRes(n1, NoRef)
        else WalkRes(n1, SomeRef(HashRef("REFUSED_INPUT_UNSAFE_NUMBER", path + ": " + tag)))
      case JArr(a) => WalkArr(a, path, 0, depth + 1, maxDepth, maxElem, n1, fuel - 1)
      case JObj(ps) => WalkObj(SortPairs(ps), path, 0, depth + 1, maxDepth, maxElem, n1, fuel - 1)
      case _ => WalkRes(n1, NoRef)
    }
}

function WalkArr(a: seq<JVal>, path: string, i: int, depth: int, maxDepth: int, maxElem: int, n: int, fuel: nat): WalkRes
  requires 0 <= i <= |a|
  decreases fuel
{
  if i >= |a| then WalkRes(n, NoRef)
  else if fuel == 0 then WalkRes(n, NoRef)
  else
    var w := Walk(a[i], path + "[" + IntText(i) + "]", depth, maxDepth, maxElem, n, fuel - 1);
    match w.r
    {
      case SomeRef(_) => w
      case NoRef => WalkArr(a, path, i + 1, depth, maxDepth, maxElem, w.n, fuel - 1)
    }
}

function WalkObj(ps: seq<JPair>, path: string, i: int, depth: int, maxDepth: int, maxElem: int, n: int, fuel: nat): WalkRes
  requires 0 <= i <= |ps|
  decreases fuel
{
  if i >= |ps| then WalkRes(n, NoRef)
  else if fuel == 0 then WalkRes(n, NoRef)
  else
    var w := Walk(ps[i].v, path + "." + ps[i].k, depth, maxDepth, maxElem, n, fuel - 1);
    match w.r
    {
      case SomeRef(_) => w
      case NoRef => WalkObj(ps, path, i + 1, depth, maxDepth, maxElem, w.n, fuel - 1)
    }
}

function WalkOf(pp: JVal): WalkRes
{
  Walk(pp, "pp", 1, PP_MAX_DEPTH, PP_MAX_ELEMENTS, 0, WALK_FUEL)
}

function WalkRefuses(pp: JVal): bool
{
  match WalkOf(pp)
  {
    case WalkRes(_, SomeRef(_)) => true
    case WalkRes(_, NoRef) => false
  }
}

// ---- pp field predicates ----

function ProfileV(pp: JVal): JVal
{
  FV(ObjPairs(pp), "profile")
}

function IsKnownProfileV(v: JVal): bool
{
  match v
  {
    case JStr(s) => s == "refund_protocol_a7ae494" || s == "generic"
    case _ => false
  }
}

function ProfileKnown(pp: JVal): bool
{
  IsKnownProfileV(ProfileV(pp))
}

function ParamsV(pp: JVal): MaybeJ
{
  Lookup(ObjPairs(pp), "params")
}

function ParamsIsObj(pp: JVal): bool
{
  match ParamsV(pp)
  {
    case NoField => false
    case Field(v) => IsObj(v)
  }
}

function ParamsPairs(pp: JVal): seq<JPair>
{
  ObjPairs(FV(ObjPairs(pp), "params"))
}

function LockOk(pp: JVal): bool
{
  IsCount(FV(ParamsPairs(pp), "lock_period_seconds"))
}

function FeeOk(pp: JVal): bool
{
  IsCount(FV(ParamsPairs(pp), "early_withdrawal_fee_bp")) && IntVal(FV(ParamsPairs(pp), "early_withdrawal_fee_bp")) <= 10000
}

function PartialOk(pp: JVal): bool
{
  IsJBool(FV(ParamsPairs(pp), "partial_refunds_allowed"))
}

function AsOfOk(pp: JVal): bool
{
  !HasField(ParamsPairs(pp), "as_of_seconds") || IsCount(FV(ParamsPairs(pp), "as_of_seconds"))
}

function RoleOk(pp: JVal): bool
{
  !HasField(ParamsPairs(pp), "arbiter_role") || IsJStr(FV(ParamsPairs(pp), "arbiter_role"))
}

function ParamsValid(pp: JVal): bool
{
  ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && PartialOk(pp) && AsOfOk(pp) && RoleOk(pp)
}

function ParamsReached(pp: JVal): bool
{
  IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp)
}

function LockOf(pp: JVal): int
{
  IntVal(FV(ParamsPairs(pp), "lock_period_seconds"))
}

function ParamsOf(pp: JVal): Params
{
  var ps := ParamsPairs(pp);
  var asOf := if HasField(ps, "as_of_seconds") then HasInt(IntVal(FV(ps, "as_of_seconds"))) else NoInt;
  var role := if HasField(ps, "arbiter_role") then HasStr(StrVal(FV(ps, "arbiter_role"))) else NoStr;
  Params(LockOf(pp), IntVal(FV(ps, "early_withdrawal_fee_bp")), BoolVal(FV(ps, "partial_refunds_allowed")), asOf, role)
}

function PaymentsV(pp: JVal): MaybeJ
{
  Lookup(ObjPairs(pp), "payments")
}

function NoPayments(pp: JVal): bool
{
  match PaymentsV(pp)
  {
    case NoField => true
    case Field(v) => IsJNull(v) || (IsJArr(v) && |ArrItems(v)| == 0)
  }
}

function PaymentsArr(pp: JVal): bool
{
  match PaymentsV(pp)
  {
    case Field(v) => IsJArr(v)
    case NoField => false
  }
}

function PaymentsItems(pp: JVal): seq<JVal>
{
  match PaymentsV(pp)
  {
    case Field(v) => ArrItems(v)
    case NoField => []
  }
}

// ---- payment validation ----

function IsReportedStateV(v: JVal): bool
{
  match v
  {
    case JStr(s) => s == "HELD" || s == "RELEASED" || s == "REFUNDED" || s == "PARTIALLY_REFUNDED" || s == "EARLY_WITHDRAWN"
    case _ => false
  }
}

function CheckDecList(xs: seq<JVal>, j: int, at: string, sum: int): DRes
  decreases |xs|
{
  if |xs| == 0 then DGood([])
  else if !IsObj(xs[0]) then DBad(at + ".arbiter_decisions[" + IntText(j) + "]: not_an_object")
  else
    var d := ObjPairs(xs[0]);
    var rv := FV(d, "refund_minor");
    if !IsCount(rv) then DBad(at + ".arbiter_decisions[" + IntText(j) + "].refund_minor: not_a_safe_integer")
    else if sum + IntVal(rv) > MAX_SAFE then DSumBad
    else
      match CheckDecList(xs[1..], j + 1, at, sum + IntVal(rv))
      {
        case DBad(det) => DBad(det)
        case DSumBad => DSumBad
        case DGood(rest) => DGood([IntVal(rv)] + rest)
      }
}

function CheckDecisions(m: MaybeJ, at: string): DRes
{
  match m
  {
    case NoField => DGood([])
    case Field(v) =>
      if !IsJArr(v) then DBad(at + ".arbiter_decisions: not_an_array")
      else CheckDecList(ArrItems(v), 0, at, 0)
  }
}

function CheckOne(v: JVal, i: int, lock: int): OneRes
{
  var at := "payments[" + IntText(i) + "]";
  if !IsObj(v) then OneBad(at + ": not_an_object")
  else
    var ps := ObjPairs(v);
    var refv := FV(ps, "payment_ref");
    if !IsJStr(refv) || |StrVal(refv)| == 0 then OneBad(at + ".payment_ref: not_a_nonempty_string")
    else
      var amv := FV(ps, "amount_minor");
      if !IsCount(amv) || IntVal(amv) <= 0 then OneBad(at + ".amount_minor: not_a_positive_safe_integer")
      else
        var paidv := FV(ps, "paid_at");
        if !IsCount(paidv) || IntVal(paidv) + lock > MAX_SAFE then OneBad(at + ".paid_at: not_a_safe_integer_timestamp")
        else if HasField(ps, "early_withdrawal_at") && !IsCount(FV(ps, "early_withdrawal_at")) then OneBad(at + ".early_withdrawal_at: not_a_safe_integer_timestamp")
        else if HasField(ps, "reported_state") && !IsReportedStateV(FV(ps, "reported_state")) then OneBad(at + ".reported_state: not_in_allowlist")
        else if HasField(ps, "reported_refunded_minor") && !IsCount(FV(ps, "reported_refunded_minor")) then OneBad(at + ".reported_refunded_minor: not_a_safe_integer")
        else if HasField(ps, "reported_released_minor") && !IsCount(FV(ps, "reported_released_minor")) then OneBad(at + ".reported_released_minor: not_a_safe_integer")
        else
          match CheckDecisions(Lookup(ps, "arbiter_decisions"), at)
          {
            case DBad(det) => OneBad(det)
            case DSumBad => OneBad(at + ".arbiter_decisions: refund_sum_unsafe")
            case DGood(xs) =>
              var early := if HasField(ps, "early_withdrawal_at") then HasInt(IntVal(FV(ps, "early_withdrawal_at"))) else NoInt;
              var rs := if HasField(ps, "reported_state") then HasStr(StrVal(FV(ps, "reported_state"))) else NoStr;
              var rr := if HasField(ps, "reported_refunded_minor") then HasInt(IntVal(FV(ps, "reported_refunded_minor"))) else NoInt;
              var rl := if HasField(ps, "reported_released_minor") then HasInt(IntVal(FV(ps, "reported_released_minor"))) else NoInt;
              OneGood(Pay(StrVal(refv), IntVal(amv), IntVal(paidv), early, rs, rr, rl, xs))
          }
}

function ScanPayments(arr: seq<JVal>, i: int, lock: int, paidSum: int): PayScan
  requires 0 <= i <= |arr|
  decreases |arr| - i
{
  if i >= |arr| then PayOk([])
  else
    match CheckOne(arr[i], i, lock)
    {
      case OneBad(det) => PayBad(det)
      case OneGood(p) =>
        if paidSum + p.amount > MAX_SAFE then PaySumBad
        else
          match ScanPayments(arr, i + 1, lock, paidSum + p.amount)
          {
            case PayBad(det) => PayBad(det)
            case PaySumBad => PaySumBad
            case PayOk(rest) => PayOk([p] + rest)
          }
    }
}

function ScanOf(pp: JVal): PayScan
{
  ScanPayments(PaymentsItems(pp), 0, LockOf(pp), 0)
}

function ScanOk(pp: JVal): bool
{
  match ScanOf(pp)
  {
    case PayOk(_) => true
    case _ => false
  }
}

function ScanOkPays(pp: JVal): seq<Pay>
{
  match ScanOf(pp)
  {
    case PayOk(ps) => ps
    case _ => []
  }
}

function ScanBadDetail(pp: JVal): string
{
  match ScanOf(pp)
  {
    case PayBad(det) => det
    case _ => ""
  }
}

// ---- identifier-like payment_ref detection ----

function IsIdentChar(c: char): bool
{
  ('a' <= c <= 'z') || ('A' <= c <= 'Z') || ('0' <= c <= '9') || c == '_' || c == '-'
}

function {:fuel 128} AllIdentChars(s: string, i: int): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then true else IsIdentChar(s[i]) && AllIdentChars(s, i + 1)
}

function IsIdentLike(s: string): bool
{
  |s| >= 40 && AllIdentChars(s, 0)
}

function {:fuel 8} CountIdentRec(pays: seq<Pay>, i: int): int
  requires 0 <= i <= |pays|
  decreases |pays| - i
{
  if i >= |pays| then 0
  else (if IsIdentLike(pays[i].ref) then 1 else 0) + CountIdentRec(pays, i + 1)
}

function CountIdent(pays: seq<Pay>): int
{
  CountIdentRec(pays, 0)
}

// ---- per-payment computation ----

function AsOfVisible(t: int, par: Params): bool
{
  match par.as_of
  {
    case NoInt => true
    case HasInt(a) => t <= a
  }
}

function EarlyVisible(p: Pay, par: Params): bool
{
  match p.early
  {
    case NoInt => false
    case HasInt(t) => AsOfVisible(t, par)
  }
}

function LockedAtReport(p: Pay, par: Params): bool
{
  match par.as_of
  {
    case NoInt => false
    case HasInt(a) => a < p.paid_at + par.lock
  }
}

function {:fuel 8} PosSum(ds: seq<int>): int
  decreases |ds|
{
  if |ds| == 0 then 0
  else if ds[0] > 0 then ds[0] + PosSum(ds[1..])
  else PosSum(ds[1..])
}

function RefundedOf(p: Pay, partial: bool): int
{
  var raw := if |p.decisions| > 0 && !partial then p.amount else PosSum(p.decisions);
  if raw > p.amount then p.amount else raw
}

function {:fuel 3} CoreOf(p: Pay, par: Params, refunded: int): Core
{
  if refunded >= p.amount && refunded > 0 then Core("REFUNDED", refunded, 0, 0, 0)
  else if EarlyVisible(p, par) then
    var f := (p.amount * par.fee_bp) / 10000;
    Core("EARLY_WITHDRAWN", refunded, p.amount - refunded - f, f, 0)
  else if refunded > 0 then
    if LockedAtReport(p, par) then Core("PARTIALLY_REFUNDED", refunded, 0, 0, p.amount - refunded)
    else Core("PARTIALLY_REFUNDED", refunded, p.amount - refunded, 0, 0)
  else if LockedAtReport(p, par) then Core("HELD", 0, 0, 0, p.amount)
  else Core("RELEASED", 0, p.amount, 0, 0)
}

function StateRule(terminal: string, reported: string): string
{
  if terminal == "HELD" && reported == "RELEASED" then RULE_LOCKED else RULE_STATE
}

function ReleasedRule(terminal: string, rep: int): string
{
  if terminal == "HELD" && rep > 0 then RULE_LOCKED else RULE_AMOUNT
}

function {:fuel 8} AloBreaks(p: Pay, ds: seq<int>): seq<Break>
  decreases |ds|
{
  if |ds| == 0 then []
  else if ds[0] != p.amount then [Break(p.ref, RULE_ALO, "arbiter_decisions.refund_minor", BInt(ds[0]), BInt(p.amount))] + AloBreaks(p, ds[1..])
  else AloBreaks(p, ds[1..])
}

function StateBreak(p: Pay, terminal: string): seq<Break>
{
  match p.rep_state
  {
    case NoStr => []
    case HasStr(rs) => if rs != terminal then [Break(p.ref, StateRule(terminal, rs), "reported_state", BStr(rs), BStr(terminal))] else []
  }
}

function RefundBreak(p: Pay, refunded: int): seq<Break>
{
  match p.rep_ref
  {
    case NoInt => []
    case HasInt(x) => if x != refunded then [Break(p.ref, RULE_AMOUNT, "reported_refunded_minor", BInt(x), BInt(refunded))] else []
  }
}

function ReleasedBreak(p: Pay, released: int, terminal: string): seq<Break>
{
  match p.rep_rel
  {
    case NoInt => []
    case HasInt(y) => if y != released then [Break(p.ref, ReleasedRule(terminal, y), "reported_released_minor", BInt(y), BInt(released))] else []
  }
}

function RepRefOf(p: Pay, refunded: int): int
{
  match p.rep_ref
  {
    case NoInt => refunded
    case HasInt(x) => x
  }
}

function RepRelOf(p: Pay, released: int): int
{
  match p.rep_rel
  {
    case NoInt => released
    case HasInt(y) => y
  }
}

// ---- per-payment derived values ----

function CoreP(p: Pay, par: Params): Core
{
  CoreOf(p, par, RefundedOf(p, par.partial))
}

function AloOf(p: Pay, par: Params): seq<Break>
{
  if |p.decisions| > 0 && !par.partial then AloBreaks(p, p.decisions) else []
}

function BreaksOf(p: Pay, par: Params): seq<Break>
{
  var c := CoreP(p, par);
  AloOf(p, par) + StateBreak(p, c.terminal) + RefundBreak(p, c.refunded) + ReleasedBreak(p, c.released, c.terminal)
}

function RowOf(p: Pay, par: Params): Expected
{
  var c := CoreP(p, par);
  Expected(p.ref, c.terminal, c.refunded, c.released, c.fee, c.held)
}

function PerOf(p: Pay, par: Params): PerPay
{
  var c := CoreP(p, par);
  PerPay(p.ref, p.amount, c.refunded, c.released, c.fee, c.held, c.refunded + c.released + c.fee + c.held == p.amount)
}

function ComputeOne(p: Pay, par: Params): PayRes
{
  var c := CoreP(p, par);
  PayRes(c.terminal, c.refunded, c.released, c.fee, c.held, BreaksOf(p, par),
    c.refunded + c.released + c.fee + c.held == p.amount,
    RepRefOf(p, c.refunded) + RepRelOf(p, c.released) <= p.amount)
}

// ---- aggregation over payments ----

function FlatBreaks(xs: seq<seq<Break>>): seq<Break>
  decreases |xs|
{
  if |xs| == 0 then [] else xs[0] + FlatBreaks(xs[1..])
}

function SumInts(xs: seq<int>): int
  decreases |xs|
{
  if |xs| == 0 then 0 else xs[0] + SumInts(xs[1..])
}

function ExpRows(pays: seq<Pay>, par: Params): seq<Expected>
{
  seq(|pays|, k requires 0 <= k < |pays| => RowOf(pays[k], par))
}

function PerRows(pays: seq<Pay>, par: Params): seq<PerPay>
{
  seq(|pays|, k requires 0 <= k < |pays| => PerOf(pays[k], par))
}

function BreaksAll(pays: seq<Pay>, par: Params): seq<Break>
{
  FlatBreaks(seq(|pays|, k requires 0 <= k < |pays| => BreaksOf(pays[k], par)))
}

function PaidSum(pays: seq<Pay>): int
{
  SumInts(seq(|pays|, k requires 0 <= k < |pays| => pays[k].amount))
}

function RefSum(pays: seq<Pay>, par: Params): int
{
  SumInts(seq(|pays|, k requires 0 <= k < |pays| => RefundedOf(pays[k], par.partial)))
}

function RelSum(pays: seq<Pay>, par: Params): int
{
  SumInts(seq(|pays|, k requires 0 <= k < |pays| => CoreP(pays[k], par).released))
}

function FeeSum(pays: seq<Pay>, par: Params): int
{
  SumInts(seq(|pays|, k requires 0 <= k < |pays| => CoreP(pays[k], par).fee))
}

function HeldSum(pays: seq<Pay>, par: Params): int
{
  SumInts(seq(|pays|, k requires 0 <= k < |pays| => CoreP(pays[k], par).held))
}

function ConsOf(pays: seq<Pay>, par: Params): Conservation
{
  var bal := RefSum(pays, par) + RelSum(pays, par) + FeeSum(pays, par) + HeldSum(pays, par) == PaidSum(pays);
  Conservation(PerRows(pays, par), Total(PaidSum(pays), RefSum(pays, par), RelSum(pays, par), FeeSum(pays, par), HeldSum(pays, par), bal), bal)
}

function ConservativeOf(pays: seq<Pay>, par: Params): bool
{
  forall k :: 0 <= k < |pays| ==> RepRefOf(pays[k], RefundedOf(pays[k], par.partial)) + RepRelOf(pays[k], CoreP(pays[k], par).released) <= pays[k].amount
}

function RulesOf(bs: seq<Break>): seq<string>
  decreases |bs|
{
  if |bs| == 0 then [] else [bs[0].rule] + RulesOf(bs[1..])
}

function VerdictOf(bs: seq<Break>, conservative: bool): string
{
  if |bs| == 0 then "CONSISTENT"
  else if conservative then "CONSISTENT_WITH_BREAKS"
  else "INCONSISTENT"
}

// ---- output constructors ----

function EmptyCons(): Conservation
{
  Conservation([], Total(0, 0, 0, 0, 0, true), true)
}

function RefOut(reason: string, detail: string): Out
{
  Out(true, reason, detail, "", 0, [reason], "", "", "", NoStr, [], [], EmptyCons(), "")
}

function UnknownOut(): Out
{
  Out(true, "unknown_profile", "", EXPECTED_PROFILE, 0, ["unknown_profile"], "", "", "", NoStr, [], [], EmptyCons(), "")
}

function NoPaymentsOut(): Out
{
  Out(true, "no_payments", "", "", 0, ["no_payments"], "", "", "", NoStr, [], [], EmptyCons(), "")
}

function IdentOut(c: int): Out
{
  Out(true, "identifier_like_payment_ref", "", "", c, ["identifier_like_payment_ref"], "", "", "", NoStr, [], [], EmptyCons(), "")
}

function SuccessOut(prof: string, par: Params, pays: seq<Pay>): Out
{
  var bs := BreaksAll(pays, par);
  var cons := ConsOf(pays, par);
  var basis := if prof == "generic" then "caller_declared" else "refund_protocol_pinned_a7ae494";
  Out(false, "", "", "", 0, RulesOf(bs), prof, basis, FEE_ROUNDING, par.role, ExpRows(pays, par), bs, cons, VerdictOf(bs, ConservativeOf(pays, par)))
}

function ScanSumBad(pp: JVal): bool
{
  match ScanOf(pp)
  {
    case PaySumBad => true
    case _ => false
  }
}

// ---- worked examples ----

function ParFor(partial: bool, asOf: OptInt): Params
{
  Params(86400, 100, partial, asOf, HasStr("arbiter"))
}

lemma WitnessEarlyWithdrawalFee()
{
  var p := Pay("syn-pay-004", 1000000, 0, HasInt(3600), HasStr("EARLY_WITHDRAWN"), HasInt(0), HasInt(990000), []);
  var r := ComputeOne(p, ParFor(true, NoInt));
  assert r.terminal == "EARLY_WITHDRAWN";
  assert r.refunded == 0;
  assert r.fee == 10000;
  assert r.released == 990000;
  assert r.held == 0;
  assert r.breaks == [];
}

lemma WitnessFullArbiterRefund()
{
  var p := Pay("syn-pay-002", 250000, 0, NoInt, HasStr("REFUNDED"), HasInt(250000), HasInt(0), [250000]);
  var r := ComputeOne(p, ParFor(true, NoInt));
  assert r.terminal == "REFUNDED";
  assert r.refunded == 250000;
  assert r.released == 0;
  assert r.fee == 0;
  assert r.breaks == [];
}

lemma WitnessAllOrNothingBreak()
{
  var p := Pay("syn-pay-007", 800000, 0, NoInt, HasStr("PARTIALLY_REFUNDED"), HasInt(300000), HasInt(500000), [300000]);
  var r := ComputeOne(p, ParFor(false, NoInt));
  assert r.terminal == "REFUNDED";
  assert r.refunded == 800000;
  assert |r.breaks| == 4;
  assert r.breaks[0].rule == RULE_ALO;
  assert r.breaks[1].rule == RULE_STATE;
  assert r.breaks[2].rule == RULE_AMOUNT;
  assert r.breaks[3].rule == RULE_AMOUNT;
  assert VerdictOf(r.breaks, r.conservative) == "CONSISTENT_WITH_BREAKS";
}

lemma WitnessLockedHeld()
{
  var p := Pay("syn-pay-005", 750000, 0, NoInt, HasStr("RELEASED"), HasInt(0), HasInt(750000), []);
  var r := ComputeOne(p, ParFor(true, HasInt(43200)));
  assert r.terminal == "HELD";
  assert r.held == 750000;
  assert r.released == 0;
  assert |r.breaks| == 2;
  assert r.breaks[0].rule == RULE_LOCKED;
  assert r.breaks[1].rule == RULE_LOCKED;
  assert r.conservative;
  assert VerdictOf(r.breaks, r.conservative) == "CONSISTENT_WITH_BREAKS";
}

lemma WitnessOverReleaseInconsistent()
{
  var p := Pay("syn-pay-008", 500000, 0, NoInt, HasStr("RELEASED"), HasInt(0), HasInt(900000), []);
  var r := ComputeOne(p, ParFor(true, NoInt));
  assert r.terminal == "RELEASED";
  assert r.released == 500000;
  assert |r.breaks| == 1;
  assert r.breaks[0].rule == RULE_AMOUNT;
  assert !r.conservative;
  assert VerdictOf(r.breaks, r.conservative) == "INCONSISTENT";
}


// ---- output contract ----


method TwinCompute(pp: JVal) returns (o: Out)
  ensures IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && PartialOk(pp) && AsOfOk(pp) && RoleOk(pp) && !NoPayments(pp) && PaymentsArr(pp) && ScanOk(pp) && CountIdent(ScanOkPays(pp)) < 1 ==> !o.refused
  ensures !pp.JObj? ==> (o.refused && o.reason == "invalid_input" && o.detail == "pp: not_a_plain_object")
  ensures IsObj(pp) && !ProfileKnown(pp) ==> (o.refused && o.reason == "unknown_profile" && o.expected_profile == "refund_protocol_a7ae494 | generic")
  ensures IsObj(pp) && ProfileKnown(pp) && WalkRefuses(pp) ==> (o.refused && o.reason == (match Walk(pp, "pp", 1, PP_MAX_DEPTH, PP_MAX_ELEMENTS, 0, WALK_FUEL) case WalkRes(_, SomeRef(hr)) => hr.reason case _ => "") && o.detail == (match Walk(pp, "pp", 1, PP_MAX_DEPTH, PP_MAX_ELEMENTS, 0, WALK_FUEL) case WalkRes(_, SomeRef(hr)) => hr.detail case _ => ""))
  ensures IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && !ParamsIsObj(pp) ==> (o.refused && o.reason == "invalid_params" && o.detail == "params: not_an_object")
  ensures IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && !LockOk(pp) ==> (o.refused && o.reason == "invalid_params" && o.detail == "params.lock_period_seconds: not_a_safe_integer")
  ensures IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && !FeeOk(pp) ==> (o.refused && o.reason == "invalid_params" && o.detail == "params.early_withdrawal_fee_bp: not_an_integer_0_to_10000")
  ensures IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && !PartialOk(pp) ==> (o.refused && o.reason == "invalid_params" && o.detail == "params.partial_refunds_allowed: not_a_boolean")
  ensures IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && PartialOk(pp) && !AsOfOk(pp) ==> (o.refused && o.reason == "invalid_params" && o.detail == "params.as_of_seconds: not_a_safe_integer")
  ensures IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && PartialOk(pp) && AsOfOk(pp) && !RoleOk(pp) ==> (o.refused && o.reason == "invalid_params" && o.detail == "params.arbiter_role: not_a_string")
  ensures IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && PartialOk(pp) && AsOfOk(pp) && RoleOk(pp) && NoPayments(pp) ==> (o.refused && o.reason == "no_payments")
  ensures IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && PartialOk(pp) && AsOfOk(pp) && RoleOk(pp) && !NoPayments(pp) && !PaymentsArr(pp) ==> (o.refused && o.reason == "invalid_input" && o.detail == "payments: not_an_array")
  ensures IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && PartialOk(pp) && AsOfOk(pp) && RoleOk(pp) && !NoPayments(pp) && PaymentsArr(pp) && ScanOk(pp) && CountIdent(ScanOkPays(pp)) > 0 ==> (o.refused && o.reason == "identifier_like_payment_ref" && o.refused_count == CountIdent(ScanOkPays(pp)))
  ensures IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && PartialOk(pp) && AsOfOk(pp) && RoleOk(pp) && !NoPayments(pp) && PaymentsArr(pp) && !ScanOk(pp) && ScanSumBad(pp) ==> (o.refused && o.reason == "invalid_payment_record" && o.detail == "payments: paid_total_unsafe")
  ensures IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && PartialOk(pp) && AsOfOk(pp) && RoleOk(pp) && !NoPayments(pp) && PaymentsArr(pp) && !ScanOk(pp) && !ScanSumBad(pp) ==> (o.refused && o.reason == "invalid_payment_record" && o.detail == ScanBadDetail(pp))
  ensures o.refused ==> o.issues == [o.reason]
  ensures o.refused ==> o.breaks == []
  ensures o.refused ==> o.expected == []
  ensures !o.refused ==> o.profile == (match FV(ObjPairs(pp), "profile") case JStr(s) => s case _ => "")
  ensures !o.refused ==> o.rules_basis == (if (match FV(ObjPairs(pp), "profile") case JStr(s) => s case _ => "") == "generic" then "caller_declared" else "refund_protocol_pinned_a7ae494")
  ensures !o.refused ==> o.fee_rounding == "floor(amount_minor * early_withdrawal_fee_bp / 10000)"
  ensures !o.refused ==> o.arbiter_role == (if HasField(ParamsPairs(pp), "arbiter_role") then HasStr(StrVal(FV(ParamsPairs(pp), "arbiter_role"))) else NoStr)
  ensures !o.refused ==> o.expected == ExpRows(ScanOkPays(pp), ParamsOf(pp))
  ensures !o.refused ==> o.breaks == BreaksAll(ScanOkPays(pp), ParamsOf(pp))
  ensures !o.refused ==> o.conservation.per_payment == PerRows(ScanOkPays(pp), ParamsOf(pp))
  ensures !o.refused ==> o.conservation.total.paid_minor == PaidSum(ScanOkPays(pp))
  ensures !o.refused ==> o.conservation.total.refunded_minor == RefSum(ScanOkPays(pp), ParamsOf(pp))
  ensures !o.refused ==> o.conservation.total.released_minor == RelSum(ScanOkPays(pp), ParamsOf(pp))
  ensures !o.refused ==> o.conservation.total.fee_minor == FeeSum(ScanOkPays(pp), ParamsOf(pp))
  ensures !o.refused ==> o.conservation.total.held_minor == HeldSum(ScanOkPays(pp), ParamsOf(pp))
  ensures !o.refused ==> o.conservation.total.balanced == (RefSum(ScanOkPays(pp), ParamsOf(pp)) + RelSum(ScanOkPays(pp), ParamsOf(pp)) + FeeSum(ScanOkPays(pp), ParamsOf(pp)) + HeldSum(ScanOkPays(pp), ParamsOf(pp)) == PaidSum(ScanOkPays(pp)))
  ensures !o.refused ==> o.conservation.balanced == (RefSum(ScanOkPays(pp), ParamsOf(pp)) + RelSum(ScanOkPays(pp), ParamsOf(pp)) + FeeSum(ScanOkPays(pp), ParamsOf(pp)) + HeldSum(ScanOkPays(pp), ParamsOf(pp)) == PaidSum(ScanOkPays(pp)))
  ensures !o.refused ==> o.verdict == (if |BreaksAll(ScanOkPays(pp), ParamsOf(pp))| == 0 then "CONSISTENT" else if (forall k :: 0 <= k < |ScanOkPays(pp)| ==> RepRefOf(ScanOkPays(pp)[k], RefundedOf(ScanOkPays(pp)[k], ParamsOf(pp).partial)) + RepRelOf(ScanOkPays(pp)[k], CoreP(ScanOkPays(pp)[k], ParamsOf(pp)).released) <= ScanOkPays(pp)[k].amount) then "CONSISTENT_WITH_BREAKS" else "INCONSISTENT")
  ensures !o.refused ==> o.issues == RulesOf(BreaksAll(ScanOkPays(pp), ParamsOf(pp)))
{
  if !IsObj(pp) {
    o := RefOut("invalid_input", "pp: not_a_plain_object");
  } else if !ProfileKnown(pp) {
    o := UnknownOut();
  } else {
    match WalkOf(pp) {
      case WalkRes(_, SomeRef(hr)) => o := RefOut(hr.reason, hr.detail);
      case WalkRes(_, NoRef) =>
        if !ParamsIsObj(pp) {
          o := RefOut("invalid_params", "params: not_an_object");
        } else if !LockOk(pp) {
          o := RefOut("invalid_params", "params.lock_period_seconds: not_a_safe_integer");
        } else if !FeeOk(pp) {
          o := RefOut("invalid_params", "params.early_withdrawal_fee_bp: not_an_integer_0_to_10000");
        } else if !PartialOk(pp) {
          o := RefOut("invalid_params", "params.partial_refunds_allowed: not_a_boolean");
        } else if !AsOfOk(pp) {
          o := RefOut("invalid_params", "params.as_of_seconds: not_a_safe_integer");
        } else if !RoleOk(pp) {
          o := RefOut("invalid_params", "params.arbiter_role: not_a_string");
        } else if NoPayments(pp) {
          o := NoPaymentsOut();
        } else if !PaymentsArr(pp) {
          o := RefOut("invalid_input", "payments: not_an_array");
        } else if ScanOk(pp) {
          var pays := ScanOkPays(pp);
          if CountIdent(pays) > 0 {
            o := IdentOut(CountIdent(pays));
          } else {
            o := SuccessOut(StrVal(ProfileV(pp)), ParamsOf(pp), pays);
          }
        } else if ScanSumBad(pp) {
          o := RefOut("invalid_payment_record", "payments: paid_total_unsafe");
        } else {
          o := RefOut("invalid_payment_record", ScanBadDetail(pp));
        }
    }
  }
}

method TwinComputeFull(pp: JVal) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: JVal)
{
  var o := TwinCompute(pp);
  assert IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && PartialOk(pp) && AsOfOk(pp) && RoleOk(pp) && !NoPayments(pp) && PaymentsArr(pp) && ScanOk(pp) && CountIdent(ScanOkPays(pp)) < 1 ==> !o.refused;
  assert !pp.JObj? ==> (o.refused && o.reason == "invalid_input" && o.detail == "pp: not_a_plain_object");
  assert IsObj(pp) && !ProfileKnown(pp) ==> (o.refused && o.reason == "unknown_profile" && o.expected_profile == "refund_protocol_a7ae494 | generic");
  assert IsObj(pp) && ProfileKnown(pp) && WalkRefuses(pp) ==> (o.refused && o.reason == (match Walk(pp, "pp", 1, PP_MAX_DEPTH, PP_MAX_ELEMENTS, 0, WALK_FUEL) case WalkRes(_, SomeRef(hr)) => hr.reason case _ => "") && o.detail == (match Walk(pp, "pp", 1, PP_MAX_DEPTH, PP_MAX_ELEMENTS, 0, WALK_FUEL) case WalkRes(_, SomeRef(hr)) => hr.detail case _ => ""));
  assert IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && !ParamsIsObj(pp) ==> (o.refused && o.reason == "invalid_params" && o.detail == "params: not_an_object");
  assert IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && !LockOk(pp) ==> (o.refused && o.reason == "invalid_params" && o.detail == "params.lock_period_seconds: not_a_safe_integer");
  assert IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && !FeeOk(pp) ==> (o.refused && o.reason == "invalid_params" && o.detail == "params.early_withdrawal_fee_bp: not_an_integer_0_to_10000");
  assert IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && !PartialOk(pp) ==> (o.refused && o.reason == "invalid_params" && o.detail == "params.partial_refunds_allowed: not_a_boolean");
  assert IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && PartialOk(pp) && !AsOfOk(pp) ==> (o.refused && o.reason == "invalid_params" && o.detail == "params.as_of_seconds: not_a_safe_integer");
  assert IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && PartialOk(pp) && AsOfOk(pp) && !RoleOk(pp) ==> (o.refused && o.reason == "invalid_params" && o.detail == "params.arbiter_role: not_a_string");
  assert IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && PartialOk(pp) && AsOfOk(pp) && RoleOk(pp) && NoPayments(pp) ==> (o.refused && o.reason == "no_payments");
  assert IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && PartialOk(pp) && AsOfOk(pp) && RoleOk(pp) && !NoPayments(pp) && !PaymentsArr(pp) ==> (o.refused && o.reason == "invalid_input" && o.detail == "payments: not_an_array");
  assert IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && PartialOk(pp) && AsOfOk(pp) && RoleOk(pp) && !NoPayments(pp) && PaymentsArr(pp) && ScanOk(pp) && CountIdent(ScanOkPays(pp)) > 0 ==> (o.refused && o.reason == "identifier_like_payment_ref" && o.refused_count == CountIdent(ScanOkPays(pp)));
  assert IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && PartialOk(pp) && AsOfOk(pp) && RoleOk(pp) && !NoPayments(pp) && PaymentsArr(pp) && !ScanOk(pp) && ScanSumBad(pp) ==> (o.refused && o.reason == "invalid_payment_record" && o.detail == "payments: paid_total_unsafe");
  assert IsObj(pp) && ProfileKnown(pp) && !WalkRefuses(pp) && ParamsIsObj(pp) && LockOk(pp) && FeeOk(pp) && PartialOk(pp) && AsOfOk(pp) && RoleOk(pp) && !NoPayments(pp) && PaymentsArr(pp) && !ScanOk(pp) && !ScanSumBad(pp) ==> (o.refused && o.reason == "invalid_payment_record" && o.detail == ScanBadDetail(pp));
  assert o.refused ==> o.issues == [o.reason];
  assert o.refused ==> o.breaks == [];
  assert o.refused ==> o.expected == [];
  assert !o.refused ==> o.profile == (match FV(ObjPairs(pp), "profile") case JStr(s) => s case _ => "");
  assert !o.refused ==> o.rules_basis == (if (match FV(ObjPairs(pp), "profile") case JStr(s) => s case _ => "") == "generic" then "caller_declared" else "refund_protocol_pinned_a7ae494");
  assert !o.refused ==> o.fee_rounding == "floor(amount_minor * early_withdrawal_fee_bp / 10000)";
  assert !o.refused ==> o.arbiter_role == (if HasField(ParamsPairs(pp), "arbiter_role") then HasStr(StrVal(FV(ParamsPairs(pp), "arbiter_role"))) else NoStr);
  assert !o.refused ==> o.expected == ExpRows(ScanOkPays(pp), ParamsOf(pp));
  assert !o.refused ==> o.breaks == BreaksAll(ScanOkPays(pp), ParamsOf(pp));
  assert !o.refused ==> o.conservation.per_payment == PerRows(ScanOkPays(pp), ParamsOf(pp));
  assert !o.refused ==> o.conservation.total.paid_minor == PaidSum(ScanOkPays(pp));
  assert !o.refused ==> o.conservation.total.refunded_minor == RefSum(ScanOkPays(pp), ParamsOf(pp));
  assert !o.refused ==> o.conservation.total.released_minor == RelSum(ScanOkPays(pp), ParamsOf(pp));
  assert !o.refused ==> o.conservation.total.fee_minor == FeeSum(ScanOkPays(pp), ParamsOf(pp));
  assert !o.refused ==> o.conservation.total.held_minor == HeldSum(ScanOkPays(pp), ParamsOf(pp));
  assert !o.refused ==> o.conservation.total.balanced == (RefSum(ScanOkPays(pp), ParamsOf(pp)) + RelSum(ScanOkPays(pp), ParamsOf(pp)) + FeeSum(ScanOkPays(pp), ParamsOf(pp)) + HeldSum(ScanOkPays(pp), ParamsOf(pp)) == PaidSum(ScanOkPays(pp)));
  assert !o.refused ==> o.conservation.balanced == (RefSum(ScanOkPays(pp), ParamsOf(pp)) + RelSum(ScanOkPays(pp), ParamsOf(pp)) + FeeSum(ScanOkPays(pp), ParamsOf(pp)) + HeldSum(ScanOkPays(pp), ParamsOf(pp)) == PaidSum(ScanOkPays(pp)));
  assert !o.refused ==> o.verdict == (if |BreaksAll(ScanOkPays(pp), ParamsOf(pp))| == 0 then "CONSISTENT" else if (forall k :: 0 <= k < |ScanOkPays(pp)| ==> RepRefOf(ScanOkPays(pp)[k], RefundedOf(ScanOkPays(pp)[k], ParamsOf(pp).partial)) + RepRelOf(ScanOkPays(pp)[k], CoreP(ScanOkPays(pp)[k], ParamsOf(pp)).released) <= ScanOkPays(pp)[k].amount) then "CONSISTENT_WITH_BREAKS" else "INCONSISTENT");
  assert !o.refused ==> o.issues == RulesOf(BreaksAll(ScanOkPays(pp), ParamsOf(pp)));
}
