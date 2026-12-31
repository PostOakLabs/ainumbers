// Tagged JSON model of the composition tool.
// The model accepts a tagged JSON value and returns the tool's output_payload
// as a tagged value: either a refusal (with the collected errors) or the full
// successful payload. Percentages are basis points computed by integer division
// and rendered with exactly two decimals; all arithmetic is exact integers.
//
// The input is a tagged value tree: JInt holds every safe integer, JFrac a
// finite non-integer, JBadNum a number the hash scan refuses, and JObj/JArr
// the containers. The hash scan walks sorted keys depth first and stops at the
// first refusal, tracking depth and the number of visited values.

datatype JVal =
    JNull
  | JBool(bool)
  | JInt(int)
  | JFrac(string)
  | JBadNum(reason: string)
  | JStr(string)
  | JArr(seq<JVal>)
  | JObj(seq<JField>)

datatype JField = JField(key: string, value: JVal)

datatype Opt<T> = Some(value: T) | None

datatype Frame = Frame(val: JVal, path: string, depth: int)

datatype Refusal = Refusal(code: string, detail: string)

datatype Period = Period(nonDebt: int, debt: int, cash: int, isIssuance: bool)

datatype Row = Row(
    period: int,
    isIssuance: bool,
    pct: string,
    bp: int,
    total: string,
    verdict: string,
    para: string,
    reason: string)

datatype AuthResult = AuthResult(
    authority: string,
    authorityLabel: string,
    rows: seq<Row>,
    firstFailing: Opt<int>,
    allTradable: bool)

// Refused carries the collected errors, the first error code and the warnings.
// Valid carries the full successful payload.
datatype Payload =
    Refused(domainErrors: seq<string>, code: string, warnings: seq<string>)
  | Valid(notA: bool, valid: bool, domainErrors: seq<string>,
          refusalCode: Opt<string>, sukukType: Opt<string>,
          commingled: Opt<bool>, authorities: seq<string>,
          results: seq<AuthResult>, allTradable: Opt<bool>,
          warnings: seq<string>)

// ---- pure helpers ----------------------------------------------------

function IsObj(v: JVal): bool
{
  match v {
    case JObj(_) => true
    case _ => false
  }
}

function Find(fields: seq<JField>, key: string): Opt<JVal>
  decreases |fields|
{
  if |fields| == 0 then None
  else if fields[0].key == key then Some(fields[0].value)
  else Find(fields[1..], key)
}

// lexicographic ordering on strings, written on characters so that the
// comparison never relies on the string relational operator
function CharLe(a: char, b: char): bool
{
  a <= b
}

function StrLe(a: string, b: string): bool
  decreases |a| + |b|
{
  if a == b then true
  else if |a| == 0 then true
  else if |b| == 0 then false
  else if a[0] < b[0] then true
  else if a[0] > b[0] then false
  else StrLe(a[1..], b[1..])
}

function {:opaque} InsertSorted(f: JField, rest: seq<JField>): seq<JField>
  ensures |InsertSorted(f, rest)| == |rest| + 1
  decreases |rest|
{
  if |rest| == 0 then [f]
  else if StrLe(f.key, rest[0].key) then [f] + rest
  else [rest[0]] + InsertSorted(f, rest[1..])
}

function {:opaque} SortKeys(fields: seq<JField>): seq<JField>
  ensures |SortKeys(fields)| == |fields|
  decreases |fields|
{
  if |fields| <= 1 then fields
  else InsertSorted(fields[0], SortKeys(fields[1..]))
}

function Chr(d: int): string
  requires 0 <= d < 10
{
  if d == 0 then "0" else if d == 1 then "1" else if d == 2 then "2"
  else if d == 3 then "3" else if d == 4 then "4" else if d == 5 then "5"
  else if d == 6 then "6" else if d == 7 then "7" else if d == 8 then "8"
  else "9"
}

function IntToStr(n: int): string
  requires n >= 0
{
  if n < 10 then Chr(n) else IntToStr(n / 10) + Chr(n % 10)
}

function Pad2(x: int): string
  requires 0 <= x < 100
{
  if x < 10 then "0" + Chr(x) else Chr(x / 10) + Chr(x % 10)
}

function NonNegStr(n: int): string
  requires n >= 0
{
  if n < 10 then Chr(n) else NonNegStr(n / 10) + Chr(n % 10)
}

function StrIndex(i: int): string
{
  if i < 0 then "-" + NonNegStr(-i) else NonNegStr(i)
}

function TotalStr(total: int): string
{
  if total >= 0 then IntToStr(total) else ""
}

function ShareBp(nonDebt: int, total: int): int
{
  if total > 0 then (nonDebt * 10000) / total else 0
}

function Pct(bp: int): string
{
  if 0 <= bp <= 10000 then IntToStr(bp / 100) + "." + Pad2(bp % 100) else ""
}

// ---- verdicts -------------------------------------------------------

function periodTotal(p: Period): int
{
  p.nonDebt + p.debt + p.cash
}

function ScVerdict(p: Period): (string, string, string)
{
  if p.isIssuance && p.nonDebt * 100 < 33 * periodTotal(p) then
    ("issuance_test_failed", "resolution (A)(i)", "non-debt share of proceeds is below the minimum at issuance")
  else if p.nonDebt == 0 then
    ("sale_of_debt_rules_apply", "resolutions (A)(ii) and (B)(ii)", "the non-debt component is absent, so the portfolio is treated as debt")
  else
    ("tradable_at_negotiated_price", "resolutions (B)(i) and (B)(ii)", "a non-debt component is present, so the portfolio is not categorised as debt")
}

function SbpVerdict(p: Period, commingled: bool): (string, string, string)
{
  if p.nonDebt * 100 >= 33 * periodTotal(p) then
    ("tradable_at_negotiated_price", "item 24, clauses 8/2/2(i)-(ii)", "tangible and like assets meet the minimum share of asset value")
  else if commingled && p.nonDebt > 0 then
    ("tradable_at_negotiated_price", "item 22, clause 8/1", "the assets sit in a commingled entity that is not entirely composed of debt")
  else if commingled && p.nonDebt == 0 then
    ("sale_of_debt_rules_apply", "item 22, clause 8/1 proviso", "the entity is entirely composed of debt")
  else
    ("sale_of_debt_rules_apply", "item 25, clause 8/3", "debts and tangibles are combined without a commingled entity, so the sale-of-debt provisions apply")
}

function Label(a: string): string
{
  if a == "sc_malaysia" then "SC Malaysia Shariah Advisory Council, 266th meeting, 16 March 2023"
  else "State Bank of Pakistan, IFPD Circular 10 of 2024, Appendix A"
}

function Tag(a: string): string
{
  if a == "sc_malaysia" then "SC" else "SBP"
}

function UpperVerdict(v: string): string
{
  if v == "issuance_test_failed" then "ISSUANCE_TEST_FAILED"
  else if v == "sale_of_debt_rules_apply" then "SALE_OF_DEBT_RULES_APPLY"
  else if v == "tradable_at_negotiated_price" then "TRADABLE_AT_NEGOTIATED_PRICE"
  else v
}

function ColonIndex(s: string): int
  decreases |s|
{
  if s == "" then -1
  else if s[0] == ':' then 0
  else 1 + ColonIndex(s[1..])
}

function SplitColon(s: string): string
{
  if s == "" then ""
  else if s[0] == ':' then ""
  else s[0..1] + SplitColon(s[1..])
}

// ---- the hash scan --------------------------------------------------
// depth first over an explicit frame stack, bounded by a fuel counter

function FramesArr(items: seq<JVal>, path: string, depth: int, i: int): seq<Frame>
  requires 0 <= i <= |items|
  decreases |items| - i
{
  if i >= |items| then [] else [Frame(items[i], path + "[" + StrIndex(i) + "]", depth + 1)] + FramesArr(items, path, depth, i + 1)
}

function FramesObj(fields: seq<JField>, path: string, depth: int, i: int): seq<Frame>
  requires 0 <= i <= |fields|
  decreases |fields| - i
{
  if i >= |fields| then [] else [Frame(SortKeys(fields)[i].value, path + "." + SortKeys(fields)[i].key, depth + 1)] + FramesObj(fields, path, depth, i + 1)
}

function ScanFrames(frames: seq<Frame>, fuel: int): Opt<Refusal>
  requires fuel >= 0
  decreases fuel, |frames|
{
  if frames == [] then None
  else if fuel == 0 then Some(Refusal("REFUSED_INPUT_HASH_LIMIT", "too_many_values"))
  else match frames[0] {
    case Frame(v, path, depth) =>
      if depth > 504 then Some(Refusal("REFUSED_INPUT_HASH_LIMIT", path + ": too_deep"))
      else match v {
        case JBadNum(reason) => Some(Refusal("REFUSED_INPUT_UNSAFE_NUMBER", path + ": " + reason))
        case JArr(items) => ScanFrames(FramesArr(items, path, depth, 0) + frames[1..], fuel - 1)
        case JObj(fields) => ScanFrames(FramesObj(fields, path, depth, 0) + frames[1..], fuel - 1)
        case _ => ScanFrames(frames[1..], fuel - 1)
      }
  }
}

function Scan(root: JVal, path: string, depth: int): Opt<Refusal>
{
  ScanFrames([Frame(root, path, depth)], 199000)
}

// the refusal text the hash scan produces, as a one-element list
function ScanText(pp: JVal): seq<string>
{
  match Scan(pp, "pp", 1) {
    case Some(r) => [r.code + ": " + r.detail]
    case None => []
  }
}

// ---- input classification ----------------------------------------------

const SUKUK_TYPES_TEXT: string := "wakalah_bi_al_istithmar, mixed_portfolio"
const AUTHORITIES_TEXT: string := "sc_malaysia, sbp_pakistan"

function IsKnownSukukType(t: string): bool
{
  t == "wakalah_bi_al_istithmar" || t == "mixed_portfolio"
}

function IsKnownAuthority(a: string): bool
{
  a == "sc_malaysia" || a == "sbp_pakistan"
}

function IsKnownUnpinned(a: string): bool
{
  a == "aaoifi_ss_17" || a == "aaoifi_ss_59" || a == "aaoifi_ss_62"
  || a == "aaoifi_draft_ss_62" || a == "iifa" || a == "cbb" || a == "dfsa"
  || a == "dsn_mui" || a == "cma"
}

function UnpinnedText(a: string): string
{
  if a == "aaoifi_ss_17" then "AAOIFI Shariah Standard No. 17"
  else if a == "aaoifi_ss_59" then "AAOIFI Shariah Standard No. 59 as published"
  else if a == "aaoifi_ss_62" || a == "aaoifi_draft_ss_62"
    then "AAOIFI draft Shariah Standard No. 62 (draft, not final)"
  else if a == "iifa" then "IIFA"
  else if a == "cbb" then "CBB"
  else if a == "dfsa" then "DFSA"
  else if a == "dsn_mui" then "DSN-MUI"
  else "CMA"
}

function UnpinnedDetail(a: string): string
{
  if a == "aaoifi_ss_62" || a == "aaoifi_draft_ss_62" then
    UnpinnedText(a) + "; no verdict is given for it. Supported authorities: " + AUTHORITIES_TEXT
  else
    UnpinnedText(a) + " is not pinned by this node; supported authorities: " + AUTHORITIES_TEXT
}

function AmountError(path: string, key: string): string
{
  path + "." + key + " must be a non-negative safe integer of minor units"
}

// ---- extraction from the tagged input -----------------------------------

function FieldsOf(pp: JVal): seq<JField>
{
  match pp {
    case JObj(f) => f
    case _ => []
  }
}

function StrField(fields: seq<JField>, key: string): string
{
  match Find(fields, key) {
    case Some(JStr(s)) => s
    case _ => ""
  }
}

function BoolField(fields: seq<JField>, key: string): bool
{
  match Find(fields, key) {
    case Some(JBool(b)) => b
    case _ => false
  }
}

function IntField(fields: seq<JField>, key: string): int
{
  match Find(fields, key) {
    case Some(JInt(x)) => x
    case _ => 0
  }
}

function ArrField(fields: seq<JField>, key: string): seq<JVal>
{
  match Find(fields, key) {
    case Some(JArr(a)) => a
    case _ => []
  }
}

function PeriodFields(pp: JVal, j: int): seq<JField>
{
  match ArrField(FieldsOf(pp), "periods") {
    case arr =>
      if (j >= 0 && j < |arr|) then
        match arr[j] {
          case JObj(f) => f
          case _ => []
        }
      else []
  }
}

function ND(pp: JVal, j: int): int { IntField(PeriodFields(pp, j), "non_debt_minor_units") }
function Debt(pp: JVal, j: int): int { IntField(PeriodFields(pp, j), "debt_minor_units") }
function Cash(pp: JVal, j: int): int { IntField(PeriodFields(pp, j), "cash_minor_units") }
function Iss(pp: JVal, j: int): bool { BoolField(PeriodFields(pp, j), "is_issuance_date") }
function Tot(pp: JVal, j: int): int { ND(pp, j) + Debt(pp, j) + Cash(pp, j) }

function MapToStrings(a: seq<JVal>): seq<string>
  decreases |a|
{
  if a == [] then []
  else match a[0] {
    case JStr(s) => [s] + MapToStrings(a[1..])
    case _ => [""] + MapToStrings(a[1..])
  }
}

function AuthStrings(pp: JVal): seq<string>
{
  MapToStrings(ArrField(FieldsOf(pp), "authorities"))
}

function MapPeriods(a: seq<JVal>): seq<Period>
  decreases |a|
{
  if a == [] then []
  else match a[0] {
    case JObj(f) =>
      [Period(IntField(f, "non_debt_minor_units"), IntField(f, "debt_minor_units"),
              IntField(f, "cash_minor_units"), BoolField(f, "is_issuance_date"))]
        + MapPeriods(a[1..])
    case _ => MapPeriods(a[1..])
  }
}

function PeriodList(pp: JVal): seq<Period>
{
  MapPeriods(ArrField(FieldsOf(pp), "periods"))
}

function SukukBad(f: seq<JField>): bool
{
  match Find(f, "sukuk_type") {
    case Some(JStr(t)) => !IsKnownSukukType(t)
    case _ => true
  }
}

function HasSukuk(st: Opt<string>): bool
{
  match st {
    case Some(_) => true
    case None => false
  }
}

function SukukOpt(pp: JVal): Opt<string>
{
  match Find(FieldsOf(pp), "sukuk_type") {
    case Some(JStr(t)) => if IsKnownSukukType(t) then Some(t) else None
    case _ => None
  }
}

function ContainsStr(s: seq<string>, x: string): bool
  decreases |s|
{
  if s == [] then false
  else if s[0] == x then true
  else ContainsStr(s[1..], x)
}

function IntVal(f: seq<JField>, key: string): (bool, int)
{
  match Find(f, key) {
    case Some(JInt(x)) => if x >= 0 then (true, x) else (false, 0)
    case _ => (false, 0)
  }
}

function PeriodErrs(f: seq<JField>, i: int): seq<string>
{
  match IntVal(f, "non_debt_minor_units") {
    case (okN, nd) =>
      match IntVal(f, "debt_minor_units") {
        case (okD, db) =>
          match IntVal(f, "cash_minor_units") {
            case (okC, cs) =>
              match Find(f, "is_issuance_date") {
                case Some(JBool(_)) =>
                  (if okN then [] else ["REFUSED_AMOUNT: " + AmountError("periods[" + StrIndex(i) + "]", "non_debt_minor_units")])
                  + (if okD then [] else ["REFUSED_AMOUNT: " + AmountError("periods[" + StrIndex(i) + "]", "debt_minor_units")])
                  + (if okC then [] else ["REFUSED_AMOUNT: " + AmountError("periods[" + StrIndex(i) + "]", "cash_minor_units")])
                case _ =>
                  (if okN then [] else ["REFUSED_AMOUNT: " + AmountError("periods[" + StrIndex(i) + "]", "non_debt_minor_units")])
                  + (if okD then [] else ["REFUSED_AMOUNT: " + AmountError("periods[" + StrIndex(i) + "]", "debt_minor_units")])
                  + (if okC then [] else ["REFUSED_AMOUNT: " + AmountError("periods[" + StrIndex(i) + "]", "cash_minor_units")])
                  + ["REFUSED_ISSUANCE_FLAG: periods[" + StrIndex(i) + "].is_issuance_date must be a boolean"]
              }
          }
      }
  }
}

function PeriodInfo(f: seq<JField>, i: int): (bool, int, int, int, bool)
{
  match IntVal(f, "non_debt_minor_units") {
    case (okN, nd) =>
      match IntVal(f, "debt_minor_units") {
        case (okD, db) =>
          match IntVal(f, "cash_minor_units") {
            case (okC, cs) =>
              match Find(f, "is_issuance_date") {
                case Some(JBool(b)) => (okN && okD && okC, nd, db, cs, b)
                case _ => (false, nd, db, cs, false)
              }
          }
      }
  }
}

function PeriodElems(arr: seq<JVal>, i: int, errs: seq<string>, per: seq<Period>): (seq<string>, seq<Period>)
  requires 0 <= i <= |arr|
  decreases |arr| - i
{
  if i >= |arr| then (errs, per)
  else match arr[i] {
    case JObj(f) =>
      match PeriodInfo(f, i) {
        case (ok, nd, db, cs, iss) =>
          if ok && nd + db + cs != 0 then
            match PeriodElems(arr, i + 1, errs, per + [Period(nd, db, cs, iss)]) {
              case (e2, p2) => (e2, p2)
            }
          else
            match PeriodElems(arr, i + 1,
              errs + PeriodErrs(f, i)
                + (if ok && nd + db + cs == 0 then ["REFUSED_EMPTY_PERIOD: periods[" + StrIndex(i) + "] composition sums to zero; supply the portfolio composition for every period"] else []),
              per) {
              case (e2, p2) => (e2, p2)
            }
      }
    case _ =>
      match PeriodElems(arr, i + 1, errs + ["REFUSED_INPUT_TYPE: periods[" + StrIndex(i) + "] must be an object"], per) {
        case (e2, p2) => (e2, p2)
      }
  }
}

function PeriodCheck(f: seq<JField>): (seq<string>, seq<Period>)
{
  match Find(f, "periods") {
    case Some(JArr(arr)) =>
      if |arr| >= 1 && |arr| <= 120 then PeriodElems(arr, 0, [], [])
      else (["REFUSED_PERIODS: periods must be an array of 1 to 120 composition records"], [])
    case _ => (["REFUSED_PERIODS: periods must be an array of 1 to 120 composition records"], [])
  }
}

function CommingledBad(f: seq<JField>): bool
{
  match Find(f, "commingled_entity") {
    case Some(JBool(_)) => false
    case _ => true
  }
}

function ErrList(pp: JVal): seq<string>
{
  if !IsObj(pp) then ["REFUSED_INPUT_WRONG_TYPE: policy_parameters must be an object"]
  else match FieldsOf(pp) {
    case f =>
      match AuthCheck(f) {
        case (e2, _) =>
          match PeriodCheck(f) {
            case (e4, _) =>
              (if SukukBad(f) then ["REFUSED_SUKUK_TYPE: sukuk_type must be exactly one of " + SUKUK_TYPES_TEXT] else [])
              + e2
              + (if CommingledBad(f) then ["REFUSED_COMMINGLED_ENTITY: commingled_entity must be a boolean (whether the assets sit in an entity where the pinned commingling principle is materialised)"] else [])
              + e4
          }
      }
  }
}

function AuthElems(arr: seq<JVal>, i: int, seen: seq<string>, acc: seq<string>): (seq<string>, seq<string>)
  requires 0 <= i <= |arr|
  decreases |arr| - i
{
  if i >= |arr| then ([], acc)
  else match arr[i] {
    case JStr(a) =>
      if IsKnownAuthority(a) then
        if ContainsStr(seen, a) then
          match AuthElems(arr, i + 1, seen, acc) {
            case (es, acc2) => (["REFUSED_AUTHORITIES: authorities[" + StrIndex(i) + "] repeats authority " + a] + es, acc2)
          }
        else AuthElems(arr, i + 1, seen + [a], acc + [a])
      else if IsKnownUnpinned(a) then
        match AuthElems(arr, i + 1, seen, acc) {
          case (es, acc2) => (["AUTHORITY_NOT_PINNED: " + UnpinnedDetail(a)] + es, acc2)
        }
      else
        match AuthElems(arr, i + 1, seen, acc) {
          case (es, acc2) => (["AUTHORITY_NOT_PINNED: authority " + a + " is not pinned; supported authorities: " + AUTHORITIES_TEXT] + es, acc2)
        }
    case _ =>
      match AuthElems(arr, i + 1, seen, acc) {
        case (es, acc2) => (["REFUSED_AUTHORITIES: authorities[" + StrIndex(i) + "] must be a string"] + es, acc2)
      }
  }
}

function AuthCheck(f: seq<JField>): (seq<string>, seq<string>)
{
  match Find(f, "authorities") {
    case Some(JArr(arr)) =>
      if |arr| >= 1 && |arr| <= 4 then AuthElems(arr, 0, [], [])
      else (["REFUSED_AUTHORITIES: authorities must be an array of 1 to 4 authority names"], [])
    case _ => (["REFUSED_AUTHORITIES: authorities must be an array of 1 to 4 authority names"], [])
  }
}

function CommingledOpt(pp: JVal): Opt<bool>
{
  match Find(FieldsOf(pp), "commingled_entity") {
    case Some(JBool(b)) => Some(b)
    case _ => None
  }
}

// ---- row construction ------------------------------------------------

function RowOf(auth: string, cm: bool, p: Period, j: int): Row
{
  Row(j, p.isIssuance,
      Pct(ShareBp(p.nonDebt, periodTotal(p))),
      ShareBp(p.nonDebt, periodTotal(p)),
      TotalStr(periodTotal(p)),
      P1(SelVerdict(auth, cm, p)),
      P2(SelVerdict(auth, cm, p)),
      P3(SelVerdict(auth, cm, p)))
}

function RowsOf(auth: string, cm: bool, per: seq<Period>): seq<Row>
{
  seq(|per|, j requires 0 <= j < |per| => RowOf(auth, cm, per[j], j))
}

function P1(t: (string, string, string)): string
{
  match t { case (a, b, c) => a }
}

function P2(t: (string, string, string)): string
{
  match t { case (a, b, c) => b }
}

function P3(t: (string, string, string)): string
{
  match t { case (a, b, c) => c }
}

function SelVerdict(auth: string, cm: bool, p: Period): (string, string, string)
{
  if auth == "sbp_pakistan" then SbpVerdict(p, cm) else ScVerdict(p)
}

function FirstFail(rows: seq<Row>, i: int): Opt<int>
  requires 0 <= i <= |rows|
  decreases |rows| - i
{
  if i >= |rows| then None
  else if rows[i].verdict != "tradable_at_negotiated_price" then Some(i)
  else FirstFail(rows, i + 1)
}

function AllTradableFrom(rows: seq<Row>, i: int): bool
  requires 0 <= i <= |rows|
  decreases |rows| - i
{
  if i >= |rows| then true
  else if rows[i].verdict != "tradable_at_negotiated_price" then false
  else AllTradableFrom(rows, i + 1)
}

function AllTradable(rows: seq<Row>): bool
{
  AllTradableFrom(rows, 0)
}

function AuthOfRows(auth: string, rows: seq<Row>): AuthResult
{
  AuthResult(auth, Label(auth), rows, FirstFail(rows, 0), AllTradable(rows))
}

function AuthOf(auth: string, cm: bool, per: seq<Period>): AuthResult
{
  AuthOfRows(auth, RowsOf(auth, cm, per))
}

// every authority gets its rows; the list has one entry per input authority, in order
function ResultsOf(auths: seq<string>, cm: bool, per: seq<Period>): seq<AuthResult>
{
  seq(|auths|, i requires 0 <= i < |auths| => AuthOf(auths[i], cm, per))
}

function AllResultsFrom(results: seq<AuthResult>, i: int): bool
  requires 0 <= i <= |results|
  decreases |results| - i
{
  if i >= |results| then true
  else if results[i].allTradable then AllResultsFrom(results, i + 1)
  else false
}

function AllResultsTradable(results: seq<AuthResult>): bool
{
  AllResultsFrom(results, 0)
}

// every authority contributes its failing verdicts, in authority order and
// row order inside each authority, each verdict text once per authority
function FlagsRows(r: AuthResult, j: int, acc: seq<string>): seq<string>
  requires 0 <= j <= |r.rows|
  decreases |r.rows| - j
{
  if j >= |r.rows| then acc
  else if r.rows[j].verdict != "tradable_at_negotiated_price"
        && !ContainsStr(acc, (Tag(r.authority) + "_" + UpperVerdict(r.rows[j].verdict)))
    then FlagsRows(r, j + 1, acc + [Tag(r.authority) + "_" + UpperVerdict(r.rows[j].verdict)])
  else FlagsRows(r, j + 1, acc)
}

function FlagsOf2(results: seq<AuthResult>, i: int, acc: seq<string>): seq<string>
  requires 0 <= i <= |results|
  decreases |results| - i
{
  if i >= |results| then acc
  else FlagsOf2(results, i + 1, FlagsRows(results[i], 0, acc))
}

function CmValue(cm: Opt<bool>): bool
{
  match cm {
    case Some(b) => b
    case None => false
  }
}

function ValidPayloadF(st: Opt<string>, auths: seq<string>, cm: Opt<bool>, per: seq<Period>): Payload
{
  match ResultsOf(auths, CmValue(cm), per) {
    case results =>
      Valid(true, true, [], None, st, cm, auths, results,
            Some(AllResultsTradable(results)), FlagsOf2(results, 0, []))
  }
}

function RefusedOf(errors: seq<string>): Payload
{
  if errors == [] then Refused([], "", [])
  else Refused(errors, SplitColon(errors[0]), ["INPUT_REFUSED", SplitColon(errors[0])])
}

function NoIssuance(per: seq<Period>, i: int): bool
  requires 0 <= i <= |per|
  decreases |per| - i
{
  if i >= |per| then true
  else if per[i].isIssuance then false
  else NoIssuance(per, i + 1)
}

function IsValid(o: Payload): bool
{
  match o {
    case Valid(_, _, _, _, _, _, _, _, _, _) => true
    case Refused(_, _, _) => false
  }
}

function IsRefused(o: Payload): bool
{
  match o {
    case Refused(_, _, _) => true
    case Valid(_, _, _, _, _, _, _, _, _, _) => false
  }
}

function RefusedErrors(o: Payload): seq<string>
{
  match o {
    case Refused(e, _, _) => e
    case Valid(_, _, _, _, _, _, _, _, _, _) => []
  }
}

function RefusedCode(o: Payload): string
{
  match o {
    case Refused(_, c, _) => c
    case Valid(_, _, _, _, _, _, _, _, _, _) => ""
  }
}

function RefusedWarnings(o: Payload): seq<string>
{
  match o {
    case Refused(_, _, w) => w
    case Valid(_, _, _, _, _, _, _, _, _, _) => []
  }
}

function ValidDomainErrors(o: Payload): seq<string>
{
  match o {
    case Valid(_, _, e, _, _, _, _, _, _, _) => e
    case Refused(_, _, _) => []
  }
}

function ValidWarnings(o: Payload): seq<string>
{
  match o {
    case Valid(_, _, _, _, _, _, _, _, _, w) => w
    case Refused(_, _, _) => []
  }
}

function ValidSukukType(o: Payload): Opt<string>
{
  match o {
    case Valid(_, _, _, _, st, _, _, _, _, _) => st
    case Refused(_, _, _) => None
  }
}

function ValidCommingled(o: Payload): Opt<bool>
{
  match o {
    case Valid(_, _, _, _, _, cm, _, _, _, _) => cm
    case Refused(_, _, _) => None
  }
}

function ValidAuthorities(o: Payload): seq<string>
{
  match o {
    case Valid(_, _, _, _, _, _, auths, _, _, _) => auths
    case Refused(_, _, _) => []
  }
}

function ValidResults(o: Payload): seq<AuthResult>
{
  match o {
    case Valid(_, _, _, _, _, _, _, results, _, _) => results
    case Refused(_, _, _) => []
  }
}

function ValidAllTradable(o: Payload): Opt<bool>
{
  match o {
    case Valid(_, _, _, _, _, _, _, _, at, _) => at
    case Refused(_, _, _) => None
  }
}

function CommingledValue(pp: JVal): bool
{
  match CommingledOpt(pp) {
    case Some(b) => b
    case None => false
  }
}

// ---- the twin -----------------------------------------------------------

method TwinCompute(pp: JVal) returns (out: Payload)
  ensures IsRefused(out) ==> (!IsObj(pp) ==> RefusedErrors(out) == ["REFUSED_INPUT_WRONG_TYPE: policy_parameters must be an object"])
  ensures IsRefused(out) && IsObj(pp) && Scan(pp, "pp", 1) != None ==> RefusedErrors(out) == ScanText(pp)
  ensures IsRefused(out) && IsObj(pp) && Scan(pp, "pp", 1) == None && ErrList(pp) != [] ==> RefusedErrors(out) == ErrList(pp)
  ensures IsRefused(out) && IsObj(pp) && Scan(pp, "pp", 1) == None && ErrList(pp) == [] && HasSukuk(SukukOpt(pp)) && ContainsStr(AuthStrings(pp), "sc_malaysia") && NoIssuance(PeriodList(pp), 0) ==> RefusedErrors(out) == ["REFUSED_NO_ISSUANCE_PERIOD: the SC Malaysia profile tests the composition at each issuance, so at least one period must carry is_issuance_date true"]
  ensures IsRefused(out) ==> (|RefusedErrors(out)| > 0 && RefusedCode(out) == SplitColon(RefusedErrors(out)[0]) && RefusedWarnings(out) == ["INPUT_REFUSED", SplitColon(RefusedErrors(out)[0])])
  ensures (IsRefused(out) <==> !IsObj(pp) || Scan(pp, "pp", 1) != None || ErrList(pp) != [] || (HasSukuk(SukukOpt(pp)) && ContainsStr(AuthStrings(pp), "sc_malaysia") && NoIssuance(PeriodList(pp), 0)))
  ensures IsValid(out) ==> (|ValidDomainErrors(out)| == 0 && ValidAllTradable(out) != None && ValidSukukType(out) == SukukOpt(pp) && ValidCommingled(out) == CommingledOpt(pp) && ValidAuthorities(out) == AuthStrings(pp))
  ensures IsValid(out) ==> (|ValidResults(out)| == |AuthStrings(pp)|)
  ensures IsValid(out) ==> forall i :: 0 <= i < |ValidResults(out)| ==> ValidResults(out)[i].authority == AuthStrings(pp)[i] && ValidResults(out)[i].authorityLabel == Label(AuthStrings(pp)[i])
  ensures IsValid(out) ==> forall i :: 0 <= i < |ValidResults(out)| ==> |ValidResults(out)[i].rows| == |PeriodList(pp)|
  ensures IsValid(out) ==> forall i :: 0 <= i < |ValidResults(out)| ==> ValidResults(out)[i].firstFailing == FirstFail(ValidResults(out)[i].rows, 0) && ValidResults(out)[i].allTradable == AllTradable(ValidResults(out)[i].rows)
  ensures IsValid(out) ==> forall i, j :: 0 <= i < |ValidResults(out)| && 0 <= j < |ValidResults(out)[i].rows| ==> ValidResults(out)[i].rows[j].period == j && ValidResults(out)[i].rows[j].isIssuance == PeriodList(pp)[j].isIssuance && ValidResults(out)[i].rows[j].bp == ShareBp(PeriodList(pp)[j].nonDebt, periodTotal(PeriodList(pp)[j])) && ValidResults(out)[i].rows[j].pct == Pct(ShareBp(PeriodList(pp)[j].nonDebt, periodTotal(PeriodList(pp)[j]))) && ValidResults(out)[i].rows[j].total == TotalStr(periodTotal(PeriodList(pp)[j]))
  ensures IsValid(out) ==> forall i, j :: 0 <= i < |ValidResults(out)| && 0 <= j < |ValidResults(out)[i].rows| ==> ValidResults(out)[i].rows[j].verdict == (if ValidResults(out)[i].authority == "sbp_pakistan" then (if PeriodList(pp)[j].nonDebt * 100 >= 33 * periodTotal(PeriodList(pp)[j]) then "tradable_at_negotiated_price" else if CmValue(CommingledOpt(pp)) && PeriodList(pp)[j].nonDebt > 0 then "tradable_at_negotiated_price" else if CmValue(CommingledOpt(pp)) && PeriodList(pp)[j].nonDebt == 0 then "sale_of_debt_rules_apply" else "sale_of_debt_rules_apply") else (if PeriodList(pp)[j].isIssuance && PeriodList(pp)[j].nonDebt * 100 < 33 * periodTotal(PeriodList(pp)[j]) then "issuance_test_failed" else if PeriodList(pp)[j].nonDebt == 0 then "sale_of_debt_rules_apply" else "tradable_at_negotiated_price"))
  ensures IsValid(out) ==> forall i, j :: 0 <= i < |ValidResults(out)| && 0 <= j < |ValidResults(out)[i].rows| ==> ValidResults(out)[i].rows[j].para == (if ValidResults(out)[i].authority == "sbp_pakistan" then (if PeriodList(pp)[j].nonDebt * 100 >= 33 * periodTotal(PeriodList(pp)[j]) then "item 24, clauses 8/2/2(i)-(ii)" else if CmValue(CommingledOpt(pp)) && PeriodList(pp)[j].nonDebt > 0 then "item 22, clause 8/1" else if CmValue(CommingledOpt(pp)) && PeriodList(pp)[j].nonDebt == 0 then "item 22, clause 8/1 proviso" else "item 25, clause 8/3") else (if PeriodList(pp)[j].isIssuance && PeriodList(pp)[j].nonDebt * 100 < 33 * periodTotal(PeriodList(pp)[j]) then "resolution (A)(i)" else if PeriodList(pp)[j].nonDebt == 0 then "resolutions (A)(ii) and (B)(ii)" else "resolutions (B)(i) and (B)(ii)"))
  ensures IsValid(out) ==> forall i, j :: 0 <= i < |ValidResults(out)| && 0 <= j < |ValidResults(out)[i].rows| ==> ValidResults(out)[i].rows[j].reason == (if ValidResults(out)[i].authority == "sbp_pakistan" then (if PeriodList(pp)[j].nonDebt * 100 >= 33 * periodTotal(PeriodList(pp)[j]) then "tangible and like assets meet the minimum share of asset value" else if CmValue(CommingledOpt(pp)) && PeriodList(pp)[j].nonDebt > 0 then "the assets sit in a commingled entity that is not entirely composed of debt" else if CmValue(CommingledOpt(pp)) && PeriodList(pp)[j].nonDebt == 0 then "the entity is entirely composed of debt" else "debts and tangibles are combined without a commingled entity, so the sale-of-debt provisions apply") else (if PeriodList(pp)[j].isIssuance && PeriodList(pp)[j].nonDebt * 100 < 33 * periodTotal(PeriodList(pp)[j]) then "non-debt share of proceeds is below the minimum at issuance" else if PeriodList(pp)[j].nonDebt == 0 then "the non-debt component is absent, so the portfolio is treated as debt" else "a non-debt component is present, so the portfolio is not categorised as debt"))
  ensures IsValid(out) ==> (ValidAllTradable(out) == Some(AllResultsTradable(ValidResults(out))) && ValidWarnings(out) == FlagsOf2(ValidResults(out), 0, []))
{
  if !IsObj(pp) {
    out := RefusedOf(["REFUSED_INPUT_WRONG_TYPE: policy_parameters must be an object"]);
  } else {
    match Scan(pp, "pp", 1) {
      case Some(rs) => out := RefusedOf([rs.code + ": " + rs.detail]);
      case None =>
        if ErrList(pp) != [] {
          out := RefusedOf(ErrList(pp));
        } else if HasSukuk(SukukOpt(pp)) && ContainsStr(AuthStrings(pp), "sc_malaysia") && NoIssuance(PeriodList(pp), 0) {
          out := RefusedOf(["REFUSED_NO_ISSUANCE_PERIOD: the SC Malaysia profile tests the composition at each issuance, so at least one period must carry is_issuance_date true"]);
        } else {
          var per := PeriodList(pp);
          var auths := AuthStrings(pp);
          var cm := CmValue(CommingledOpt(pp));
          var st := SukukOpt(pp);
          var results := ResultsOf(auths, cm, per);
          out := Valid(true, true, [], None, st, CommingledOpt(pp), auths, results, Some(AllResultsTradable(results)), FlagsOf2(results, 0, []));
        }
    }
  }
}

method TwinComputeFull(pp: JVal) returns (out: Payload)
{
  out := TwinCompute(pp);
}

method AssertSpec(pp: JVal)
{
  var o := TwinCompute(pp);
  assert IsRefused(o) ==> (!IsObj(pp) ==> RefusedErrors(o) == ["REFUSED_INPUT_WRONG_TYPE: policy_parameters must be an object"]);
  assert IsRefused(o) && IsObj(pp) && Scan(pp, "pp", 1) != None ==> RefusedErrors(o) == ScanText(pp);
  assert IsRefused(o) && IsObj(pp) && Scan(pp, "pp", 1) == None && ErrList(pp) != [] ==> RefusedErrors(o) == ErrList(pp);
  assert IsRefused(o) && IsObj(pp) && Scan(pp, "pp", 1) == None && ErrList(pp) == [] && HasSukuk(SukukOpt(pp)) && ContainsStr(AuthStrings(pp), "sc_malaysia") && NoIssuance(PeriodList(pp), 0) ==> RefusedErrors(o) == ["REFUSED_NO_ISSUANCE_PERIOD: the SC Malaysia profile tests the composition at each issuance, so at least one period must carry is_issuance_date true"];
  assert IsRefused(o) ==> (|RefusedErrors(o)| > 0 && RefusedCode(o) == SplitColon(RefusedErrors(o)[0]) && RefusedWarnings(o) == ["INPUT_REFUSED", SplitColon(RefusedErrors(o)[0])]);
  assert (IsRefused(o) <==> !IsObj(pp) || Scan(pp, "pp", 1) != None || ErrList(pp) != [] || (HasSukuk(SukukOpt(pp)) && ContainsStr(AuthStrings(pp), "sc_malaysia") && NoIssuance(PeriodList(pp), 0)));
  assert IsValid(o) ==> (|ValidDomainErrors(o)| == 0 && ValidAllTradable(o) != None && ValidSukukType(o) == SukukOpt(pp) && ValidCommingled(o) == CommingledOpt(pp) && ValidAuthorities(o) == AuthStrings(pp));
  assert IsValid(o) ==> (|ValidResults(o)| == |AuthStrings(pp)|);
  assert IsValid(o) ==> forall i :: 0 <= i < |ValidResults(o)| ==> ValidResults(o)[i].authority == AuthStrings(pp)[i] && ValidResults(o)[i].authorityLabel == Label(AuthStrings(pp)[i]);
  assert IsValid(o) ==> forall i :: 0 <= i < |ValidResults(o)| ==> |ValidResults(o)[i].rows| == |PeriodList(pp)|;
  assert forall i :: 0 <= i < |ValidResults(o)| ==> ValidResults(o)[i].rows == seq(|PeriodList(pp)|, j requires 0 <= j < |PeriodList(pp)| => RowOf(AuthStrings(pp)[i], CmValue(CommingledOpt(pp)), PeriodList(pp)[j], j));
  assert IsValid(o) ==> forall i :: 0 <= i < |ValidResults(o)| ==> ValidResults(o)[i].firstFailing == FirstFail(ValidResults(o)[i].rows, 0) && ValidResults(o)[i].allTradable == AllTradable(ValidResults(o)[i].rows);
  assert IsValid(o) ==> forall i, j :: 0 <= i < |ValidResults(o)| && 0 <= j < |ValidResults(o)[i].rows| ==> ValidResults(o)[i].rows[j].period == j && ValidResults(o)[i].rows[j].isIssuance == PeriodList(pp)[j].isIssuance && ValidResults(o)[i].rows[j].bp == ShareBp(PeriodList(pp)[j].nonDebt, periodTotal(PeriodList(pp)[j])) && ValidResults(o)[i].rows[j].pct == Pct(ShareBp(PeriodList(pp)[j].nonDebt, periodTotal(PeriodList(pp)[j]))) && ValidResults(o)[i].rows[j].total == TotalStr(periodTotal(PeriodList(pp)[j]));
  assert IsValid(o) ==> forall i, j :: 0 <= i < |ValidResults(o)| && 0 <= j < |ValidResults(o)[i].rows| ==> ValidResults(o)[i].rows[j].verdict == (if ValidResults(o)[i].authority == "sbp_pakistan" then (if PeriodList(pp)[j].nonDebt * 100 >= 33 * periodTotal(PeriodList(pp)[j]) then "tradable_at_negotiated_price" else if CmValue(CommingledOpt(pp)) && PeriodList(pp)[j].nonDebt > 0 then "tradable_at_negotiated_price" else if CmValue(CommingledOpt(pp)) && PeriodList(pp)[j].nonDebt == 0 then "sale_of_debt_rules_apply" else "sale_of_debt_rules_apply") else (if PeriodList(pp)[j].isIssuance && PeriodList(pp)[j].nonDebt * 100 < 33 * periodTotal(PeriodList(pp)[j]) then "issuance_test_failed" else if PeriodList(pp)[j].nonDebt == 0 then "sale_of_debt_rules_apply" else "tradable_at_negotiated_price"));
  assert IsValid(o) ==> forall i, j :: 0 <= i < |ValidResults(o)| && 0 <= j < |ValidResults(o)[i].rows| ==> ValidResults(o)[i].rows[j].para == (if ValidResults(o)[i].authority == "sbp_pakistan" then (if PeriodList(pp)[j].nonDebt * 100 >= 33 * periodTotal(PeriodList(pp)[j]) then "item 24, clauses 8/2/2(i)-(ii)" else if CmValue(CommingledOpt(pp)) && PeriodList(pp)[j].nonDebt > 0 then "item 22, clause 8/1" else if CmValue(CommingledOpt(pp)) && PeriodList(pp)[j].nonDebt == 0 then "item 22, clause 8/1 proviso" else "item 25, clause 8/3") else (if PeriodList(pp)[j].isIssuance && PeriodList(pp)[j].nonDebt * 100 < 33 * periodTotal(PeriodList(pp)[j]) then "resolution (A)(i)" else if PeriodList(pp)[j].nonDebt == 0 then "resolutions (A)(ii) and (B)(ii)" else "resolutions (B)(i) and (B)(ii)"));
  assert IsValid(o) ==> forall i, j :: 0 <= i < |ValidResults(o)| && 0 <= j < |ValidResults(o)[i].rows| ==> ValidResults(o)[i].rows[j].reason == (if ValidResults(o)[i].authority == "sbp_pakistan" then (if PeriodList(pp)[j].nonDebt * 100 >= 33 * periodTotal(PeriodList(pp)[j]) then "tangible and like assets meet the minimum share of asset value" else if CmValue(CommingledOpt(pp)) && PeriodList(pp)[j].nonDebt > 0 then "the assets sit in a commingled entity that is not entirely composed of debt" else if CmValue(CommingledOpt(pp)) && PeriodList(pp)[j].nonDebt == 0 then "the entity is entirely composed of debt" else "debts and tangibles are combined without a commingled entity, so the sale-of-debt provisions apply") else (if PeriodList(pp)[j].isIssuance && PeriodList(pp)[j].nonDebt * 100 < 33 * periodTotal(PeriodList(pp)[j]) then "non-debt share of proceeds is below the minimum at issuance" else if PeriodList(pp)[j].nonDebt == 0 then "the non-debt component is absent, so the portfolio is treated as debt" else "a non-debt component is present, so the portfolio is not categorised as debt"));
  assert IsValid(o) ==> (ValidAllTradable(o) == Some(AllResultsTradable(ValidResults(o))) && ValidWarnings(o) == FlagsOf2(ValidResults(o), 0, []));
}

lemma ShareBpZero(nd: int, total: int)
  requires total > 0 && nd == 0
  ensures ShareBp(nd, total) == 0
{
}

lemma PctSeparator(bp: int)
  requires 0 <= bp <= 10000
  ensures Pct(bp)[|IntToStr(bp / 100)|] == '.'
{
}

lemma WitnessBpZero() ensures ShareBp(0, 100000) == 0 { }
lemma WitnessScTradable()
  ensures P1(ScVerdict(Period(40000, 40000, 20000, true))) == "tradable_at_negotiated_price"
{ }