// Dafny model of compute(pp).output_payload for ETF create/redeem basket
// verification against a Portfolio Composition File. Raw parameter values are
// tagged by kind; finite numbers arrive as decimal text and are read with exact
// integer arithmetic. All list order, length, rejection, finding and cash rules
// are decided here. compliance_flags is outside output_payload and is omitted.

datatype J = JUndef | JNull | JBool(b: bool) | JNum(text: seq<char>) | JNotANum | JPosInf | JNegInf | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<(seq<char>, J)>) | JOther(kind: seq<char>, text: seq<char>)
datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptInt = NoInt | IntVal(v: int)
datatype OptBool = NoBool | BoolVal(b: bool)
datatype NumRes = NBad | NOk(num: int, scale: int)
datatype IRes = IBad | IOk(v: int)
datatype Rej = Rej(w: seq<char>, reason: seq<char>, supplied: J)
datatype Finding = Finding(code: seq<char>, severity: seq<char>, security_id: OptStr, message: seq<char>)
datatype PcfLine = PcfLine(security_id: seq<char>, name: seq<char>, quantity_per_unit: int)
datatype BLine = BLine(security_id: seq<char>, quantity: int)
datatype CilRow = CilRow(security_id: seq<char>, shortfall_quantity: int, substitution_price_minor: int, value_minor: int)
datatype LineOut = LineOut(security_id: seq<char>, name: seq<char>, expected_quantity: int, delivered_quantity: int, substituted_quantity: int, covered_quantity: int, matches: bool, cash_in_lieu_value_minor: int)
datatype PcfProc = PcfProc(lines: seq<PcfLine>, rejs: seq<Rej>, seen: seq<seq<char>>)
datatype BasketProc = BasketProc(rows: seq<BLine>, rejs: seq<Rej>)
datatype CilProc = CilProc(rows: seq<CilRow>, rejs: seq<Rej>)
datatype Decision = Decision(gate_policy: seq<char>, execution_state: seq<char>, reason: OptStr)
datatype Out = Out(decision: Decision, verdict: seq<char>, transaction_type: OptStr, units_requested: OptInt, creation_unit_size: OptInt, pcf_as_of: OptStr, cash_tolerance_minor: OptInt, line_count: int, line_results: seq<LineOut>, cash_in_lieu_total_minor: OptInt, expected_cash_minor: OptInt, cash_deposited_minor: OptInt, cash_delta_minor: OptInt, cash_matches: OptBool, findings: seq<Finding>, rejected_inputs: seq<Rej>, scope_note: seq<char>, clause_note: seq<char>)

const SCOPE_NOTE: seq<char> := "Performs arithmetic only over a caller-declared Portfolio Composition File and a caller-declared assembled basket. Does not source, derive, or independently verify the PCF, does not price securities, and does not determine which lines are cash-in-lieu-eligible."
const CLAUSE_NOTE: seq<char> := "DTCC's ETF Processing service (Fund/SERV, over NSCC) settles authorized-participant creation/redemption baskets against the fund's daily Portfolio Composition File. This kernel performs the per-line and balancing-amount reconciliation an AP or its custodian already runs against that PCF. No DTCC endorsement of this tool is implied or claimed."
const DIG: seq<char> := "0123456789"
const MAX_SAFE_INT: int := 9007199254740991

function AbsI(x: int): int
{
  if x < 0 then -x else x
}

function DigitsPos(n: int): seq<char>
  requires n >= 0
  decreases n
{
  if n < 10 then [DIG[n]] else DigitsPos(n / 10) + [DIG[n % 10]]
}

function IntStr(n: int): seq<char>
{
  if n < 0 then ['-'] + DigitsPos(-n) else DigitsPos(n)
}

// ---- raw tagged JSON conversion ----

function {:fuel 8} Look(o: seq<(seq<char>, J)>, k: seq<char>): J
  decreases |o|
{
  if |o| == 0 then JUndef
  else if o[0].0 == k then o[0].1
  else Look(o[1..], k)
}

function Get(v: J, k: seq<char>): J
{
  if v.JObj? then Look(v.entries, k) else JUndef
}

function IsWsC(c: char): bool
{
  var x := c as int;
  9 <= x <= 13 || x == 32 || x == 160 || x == 5760 || (8192 <= x <= 8202) || x == 8232 || x == 8233 || x == 8239 || x == 8287 || x == 12288 || x == 65279
}

function {:fuel 8} TrimL(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWsC(s[0]) then TrimL(s[1..]) else s
}

function {:fuel 8} TrimR(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWsC(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s
}

function Trim(s: seq<char>): seq<char>
{
  TrimR(TrimL(s))
}

function ElemStr0(v: J): seq<char>
{
  match v
  case JUndef => ""
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => t
  case JNotANum => "NaN"
  case JPosInf => "Infinity"
  case JNegInf => "-Infinity"
  case JStr(s) => s
  case JArr(_) => ""
  case JObj(_) => "[object Object]"
  case JOther(_, text) => text
}

function {:fuel 8} JoinStr0(xs: seq<J>): seq<char>
  decreases |xs|
{
  if |xs| == 0 then []
  else if |xs| == 1 then (if xs[0].JUndef? || xs[0].JNull? then [] else ElemStr0(xs[0])) else (if xs[0].JUndef? || xs[0].JNull? then [] else ElemStr0(xs[0])) + [','] + JoinStr0(xs[1..])
}

function ElemStr1(v: J): seq<char>
{
  if v.JArr? then JoinStr0(v.items) else ElemStr0(v)
}

function {:fuel 8} JoinStr1(xs: seq<J>): seq<char>
  decreases |xs|
{
  if |xs| == 0 then []
  else if |xs| == 1 then (if xs[0].JUndef? || xs[0].JNull? then [] else ElemStr1(xs[0])) else (if xs[0].JUndef? || xs[0].JNull? then [] else ElemStr1(xs[0])) + [','] + JoinStr1(xs[1..])
}

function ElemStr2(v: J): seq<char>
{
  if v.JArr? then JoinStr1(v.items) else ElemStr0(v)
}

function {:fuel 8} JoinStr2(xs: seq<J>): seq<char>
  decreases |xs|
{
  if |xs| == 0 then []
  else if |xs| == 1 then (if xs[0].JUndef? || xs[0].JNull? then [] else ElemStr2(xs[0])) else (if xs[0].JUndef? || xs[0].JNull? then [] else ElemStr2(xs[0])) + [','] + JoinStr2(xs[1..])
}

function JSStr(v: J): seq<char>
{
  if v.JArr? then JoinStr2(v.items) else ElemStr0(v)
}

function SVal(v: J): seq<char>
{
  Trim(JSStr(v))
}

function SField(row: J, k: seq<char>): seq<char>
{
  SVal(Get(row, k))
}

// ---- exact decimal and JavaScript numeric text recognition ----

function IsDigC(c: char): bool { '0' <= c && c <= '9' }

function {:fuel 8} AllDig(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else IsDigC(s[0]) && AllDig(s[1..])
}

function {:fuel 8} DVal(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0
  else DVal(s[..|s| - 1]) * 10 + ((s[|s| - 1] as int) - 48)
}

function {:opaque} FindDot(s: seq<char>): int
  decreases |s|
  ensures -1 <= FindDot(s) < |s|
{
  if |s| == 0 then -1
  else if s[0] == '.' then 0
  else
    var r := FindDot(s[1..]);
    if r < 0 then -1 else r + 1
}

function {:opaque} FindE(s: seq<char>): int
  decreases |s|
  ensures -1 <= FindE(s) < |s|
{
  if |s| == 0 then -1
  else if s[0] == 'e' || s[0] == 'E' then 0
  else
    var r := FindE(s[1..]);
    if r < 0 then -1 else r + 1
}

function {:opaque} Pow10(n: nat): int
  decreases n
  ensures Pow10(n) >= 1
{
  if n == 0 then 1 else 10 * Pow10(n - 1)
}

function ParseExp(s: seq<char>): IRes
{
  if |s| == 0 then IBad
  else
    var sign := if s[0] == '-' then -1 else 1;
    var body := if s[0] == '+' || s[0] == '-' then s[1..] else s;
    if |body| == 0 || !AllDig(body) then IBad
    else IOk(sign * DVal(body))
}

function ParseMant(s: seq<char>): NumRes
{
  if |s| == 0 then NBad
  else
    var neg := s[0] == '-';
    var body := if s[0] == '+' || s[0] == '-' then s[1..] else s;
    var d := FindDot(body);
    var ip := if d < 0 then body else body[..d];
    var fp := if d < 0 then "" else body[d + 1..];
    if (|ip| == 0 && |fp| == 0) || !AllDig(ip) || !AllDig(fp) then NBad
    else
      var fracLen := |fp|;
      var digits := DVal(ip) * Pow10(fracLen as nat) + DVal(fp);
      NOk(if neg then -digits else digits, -fracLen)
}

function ParseDecNum(s: seq<char>): NumRes
{
  var e := FindE(s);
  if e < 0 then ParseMant(s)
  else
    (match ParseMant(s[..e])
     case NBad => NBad
     case NOk(num, scale) =>
       (match ParseExp(s[e + 1..])
        case IBad => NBad
        case IOk(ev) =>
          if num == 0 then NOk(0, 0)
          else if ev > 400 || ev < -400 then NBad
          else NOk(num, scale + ev)))
}

function SafeFromRes(r: NumRes): OptInt
{
  match r
  case NBad => NoInt
  case NOk(num, scale) =>
    if num == 0 then IntVal(0)
    else if scale >= 0 then
      if AbsI(num) > MAX_SAFE_INT || scale > 16 then NoInt
      else
        var x := num * Pow10(scale as nat);
        if AbsI(x) <= MAX_SAFE_INT then IntVal(x) else NoInt
    else
      var k := -scale;
      if k > 400 then NoInt
      else
        var p := Pow10(k as nat);
        if num % p == 0 then
          var x := num / p;
          if AbsI(x) <= MAX_SAFE_INT then IntVal(x) else NoInt
        else NoInt
}

function BaseDigit(c: char): int
{
  if '0' <= c && c <= '9' then (c as int) - 48
  else if 'a' <= c && c <= 'f' then (c as int) - 87
  else if 'A' <= c && c <= 'F' then (c as int) - 55
  else -1
}

function {:fuel 8} AllBase(s: seq<char>, base: int): bool
  decreases |s|
{
  if |s| == 0 then true
  else BaseDigit(s[0]) >= 0 && BaseDigit(s[0]) < base && AllBase(s[1..], base)
}

function {:fuel 8} BaseVal(s: seq<char>, base: int): int
  decreases |s|
{
  if |s| == 0 then 0
  else BaseVal(s[..|s| - 1], base) * base + BaseDigit(s[|s| - 1])
}

function Pref2(t: seq<char>): seq<char>
{
  if |t| < 2 then [] else t[..2]
}

function Tail2(t: seq<char>): seq<char>
{
  if |t| < 2 then [] else t[2..]
}

function SafePrefixed(t: seq<char>, base: int): OptInt
{
  var d := Tail2(t);
  if |d| == 0 || !AllBase(d, base) then NoInt
  else
    var x := BaseVal(d, base);
    if AbsI(x) <= MAX_SAFE_INT then IntVal(x) else NoInt
}

function SafeStringNum(t: seq<char>): OptInt
{
  if Pref2(t) == "0x" || Pref2(t) == "0X" then SafePrefixed(t, 16)
  else if Pref2(t) == "0b" || Pref2(t) == "0B" then SafePrefixed(t, 2)
  else if Pref2(t) == "0o" || Pref2(t) == "0O" then SafePrefixed(t, 8)
  else SafeFromRes(ParseDecNum(t))
}

function SafeInt(v: J): OptInt
{
  match v
  case JNum(t) => SafeFromRes(ParseDecNum(t))
  case JStr(s) =>
    var t := Trim(s);
    if |t| == 0 then NoInt else SafeStringNum(t)
  case _ => NoInt
}

function PosInt(v: J): OptInt
{
  match SafeInt(v)
  case IntVal(n) => if n > 0 then IntVal(n) else NoInt
  case NoInt => NoInt
}

function ValOr0(o: OptInt): int
{
  match o
  case IntVal(n) => n
  case NoInt => 0
}

function TolRaw(pp: J): J { Get(pp, "cash_tolerance_minor") }

function TolAbsent(pp: J): bool
{
  match TolRaw(pp)
  case JUndef => true
  case JNull => true
  case JStr(s) => |s| == 0
  case _ => false
}

function TolSafe(pp: J): OptInt
{
  if TolAbsent(pp) then NoInt else SafeInt(TolRaw(pp))
}

function TolGood(pp: J): bool
{
  match TolSafe(pp)
  case IntVal(n) => n >= 0
  case NoInt => false
}

function TolVal(pp: J): int { ValOr0(TolSafe(pp)) }

function IsNumberJ(v: J): bool
{
  match v
  case JNum(_) => true
  case JNotANum => true
  case JPosInf => true
  case JNegInf => true
  case _ => false
}

function TolSupplied(pp: J): J
{
  var raw := TolRaw(pp);
  if IsNumberJ(raw) then raw else JStr(SVal(raw))
}

function TxOpt(pp: J): OptStr
{
  match Get(pp, "transaction_type")
  case JStr(s) => if s == "create" || s == "redeem" then Str(s) else NoStr
  case _ => NoStr
}

function UnitsOpt(pp: J): OptInt { PosInt(Get(pp, "units_requested")) }
function CusOpt(pp: J): OptInt { PosInt(Get(pp, "creation_unit_size")) }

function IsIsoDate(s: seq<char>): bool
{
  |s| == 10 && IsDigC(s[0]) && IsDigC(s[1]) && IsDigC(s[2]) && IsDigC(s[3]) && s[4] == '-' && IsDigC(s[5]) && IsDigC(s[6]) && s[7] == '-' && IsDigC(s[8]) && IsDigC(s[9])
}

function PcfObj(pp: J): J
{
  var v := Get(pp, "pcf");
  if v.JObj? then v else JUndef
}

function BasketObj(pp: J): J
{
  var v := Get(pp, "basket");
  if v.JObj? then v else JUndef
}

function PcfAsOf(pp: J): OptStr
{
  match Get(PcfObj(pp), "as_of")
  case JStr(s) => if IsIsoDate(s) then Str(s) else NoStr
  case _ => NoStr
}

function BalOpt(pp: J): OptInt { SafeInt(Get(PcfObj(pp), "balancing_amount_per_unit_minor")) }
function DepOpt(pp: J): OptInt { SafeInt(Get(BasketObj(pp), "cash_deposited_minor")) }

function LinesOf(obj: J): seq<J>
{
  match Get(obj, "lines")
  case JArr(items) => items
  case _ => []
}

function TakeN(xs: seq<J>, n: int): seq<J>
{
  if |xs| <= n || n < 0 then xs else xs[..n]
}

function PcfRaw(pp: J): seq<J> { TakeN(LinesOf(PcfObj(pp)), 100) }
function BasketRaw(pp: J): seq<J> { TakeN(LinesOf(BasketObj(pp)), 100) }
function CilRaw(pp: J): seq<J> { TakeN(LinesOf(BasketObj(pp)), 100) }

function CilListRaw(obj: J): seq<J>
{
  match Get(obj, "cash_in_lieu")
  case JArr(items) => items
  case _ => []
}

function CilRaw2(pp: J): seq<J> { TakeN(CilListRaw(BasketObj(pp)), 50) }

function {:fuel 8} HasId(ids: seq<seq<char>>, id: seq<char>): bool
  decreases |ids|
{
  if |ids| == 0 then false else ids[0] == id || HasId(ids[1..], id)
}

// ---- PCF, basket and cash-in-lieu row scans ----

function {:fuel 8} PcfScan(rows: seq<J>, i: int, seen: seq<seq<char>>): PcfProc
  decreases |rows|
{
  if |rows| == 0 then PcfProc([], [], seen)
  else
    var row := rows[0];
    var id := SField(row, "security_id");
    var nm := SField(row, "name");
    var q := PosInt(Get(row, "quantity_per_unit"));
    if |id| == 0 then
      var r := Rej("pcf.lines[" + IntStr(i) + "].security_id", "absent", JNull);
      var rest := PcfScan(rows[1..], i + 1, seen);
      PcfProc(rest.lines, [r] + rest.rejs, rest.seen)
    else if HasId(seen, id) then
      var r := Rej("pcf.lines[" + IntStr(i) + "].security_id", "duplicate security_id", JStr(id));
      var rest := PcfScan(rows[1..], i + 1, seen);
      PcfProc(rest.lines, [r] + rest.rejs, rest.seen)
    else if !q.IntVal? then
      var r := Rej("pcf.lines[" + IntStr(i) + "].quantity_per_unit", "absent or not a positive safe integer", JStr(id));
      var rest := PcfScan(rows[1..], i + 1, seen);
      PcfProc(rest.lines, [r] + rest.rejs, rest.seen)
    else if q.v <= 0 then
      var r := Rej("pcf.lines[" + IntStr(i) + "].quantity_per_unit", "absent or not a positive safe integer", JStr(id));
      var rest := PcfScan(rows[1..], i + 1, seen);
      PcfProc(rest.lines, [r] + rest.rejs, rest.seen)
    else
      var rest := PcfScan(rows[1..], i + 1, seen + [id]);
      PcfProc([PcfLine(id, nm, q.v)] + rest.lines, rest.rejs, rest.seen)
}

function {:fuel 8} BasketScan(rows: seq<J>, i: int, seen: seq<seq<char>>): BasketProc
  decreases |rows|
{
  if |rows| == 0 then BasketProc([], [])
  else
    var row := rows[0];
    var id := SField(row, "security_id");
    var q := SafeInt(Get(row, "quantity"));
    if |id| == 0 then
      var r := Rej("basket.lines[" + IntStr(i) + "]", "security_id required, quantity a non-negative integer", JNull);
      var rest := BasketScan(rows[1..], i + 1, seen);
      BasketProc(rest.rows, [r] + rest.rejs)
    else if !q.IntVal? then
      var r := Rej("basket.lines[" + IntStr(i) + "]", "security_id required, quantity a non-negative integer", JStr(id));
      var rest := BasketScan(rows[1..], i + 1, seen);
      BasketProc(rest.rows, [r] + rest.rejs)
    else if q.v < 0 then
      var r := Rej("basket.lines[" + IntStr(i) + "]", "security_id required, quantity a non-negative integer", JStr(id));
      var rest := BasketScan(rows[1..], i + 1, seen);
      BasketProc(rest.rows, [r] + rest.rejs)
    else if HasId(seen, id) then
      var r := Rej("basket.lines[" + IntStr(i) + "].security_id", "duplicate security_id", JStr(id));
      var rest := BasketScan(rows[1..], i + 1, seen);
      BasketProc(rest.rows, [r] + rest.rejs)
    else
      var rest := BasketScan(rows[1..], i + 1, seen + [id]);
      BasketProc([BLine(id, q.v)] + rest.rows, rest.rejs)
}

function {:fuel 8} CilScan(rows: seq<J>, i: int, seen: seq<seq<char>>): CilProc
  decreases |rows|
{
  if |rows| == 0 then CilProc([], [])
  else
    var row := rows[0];
    var id := SField(row, "security_id");
    var sh := SafeInt(Get(row, "shortfall_quantity"));
    var pr := SafeInt(Get(row, "substitution_price_minor"));
    if |id| == 0 then
      var r := Rej("basket.cash_in_lieu[" + IntStr(i) + "]", "security_id required, shortfall_quantity a positive integer, substitution_price_minor a non-negative integer", JNull);
      var rest := CilScan(rows[1..], i + 1, seen);
      CilProc(rest.rows, [r] + rest.rejs)
    else if !sh.IntVal? then
      var r := Rej("basket.cash_in_lieu[" + IntStr(i) + "]", "security_id required, shortfall_quantity a positive integer, substitution_price_minor a non-negative integer", JStr(id));
      var rest := CilScan(rows[1..], i + 1, seen);
      CilProc(rest.rows, [r] + rest.rejs)
    else if sh.v <= 0 then
      var r := Rej("basket.cash_in_lieu[" + IntStr(i) + "]", "security_id required, shortfall_quantity a positive integer, substitution_price_minor a non-negative integer", JStr(id));
      var rest := CilScan(rows[1..], i + 1, seen);
      CilProc(rest.rows, [r] + rest.rejs)
    else if !pr.IntVal? then
      var r := Rej("basket.cash_in_lieu[" + IntStr(i) + "]", "security_id required, shortfall_quantity a positive integer, substitution_price_minor a non-negative integer", JStr(id));
      var rest := CilScan(rows[1..], i + 1, seen);
      CilProc(rest.rows, [r] + rest.rejs)
    else if pr.v < 0 then
      var r := Rej("basket.cash_in_lieu[" + IntStr(i) + "]", "security_id required, shortfall_quantity a positive integer, substitution_price_minor a non-negative integer", JStr(id));
      var rest := CilScan(rows[1..], i + 1, seen);
      CilProc(rest.rows, [r] + rest.rejs)
    else if HasId(seen, id) then
      var r := Rej("basket.cash_in_lieu[" + IntStr(i) + "].security_id", "duplicate security_id", JStr(id));
      var rest := CilScan(rows[1..], i + 1, seen);
      CilProc(rest.rows, [r] + rest.rejs)
    else
      var rest := CilScan(rows[1..], i + 1, seen + [id]);
      CilProc([CilRow(id, sh.v, pr.v, sh.v * pr.v)] + rest.rows, rest.rejs)
}

function PcfRes(pp: J): PcfProc { PcfScan(PcfRaw(pp), 0, []) }
function BasketRes(pp: J): BasketProc { BasketScan(BasketRaw(pp), 0, []) }
function CilRes(pp: J): CilProc { CilScan(CilRaw2(pp), 0, []) }

function PcfLinesOf(pp: J): seq<PcfLine> { PcfRes(pp).lines }
function PcfRejsOf(pp: J): seq<Rej> { PcfRes(pp).rejs }
function PcfSeenOf(pp: J): seq<seq<char>> { PcfRes(pp).seen }
function BasketRowsOf(pp: J): seq<BLine> { BasketRes(pp).rows }
function BasketRejsOf(pp: J): seq<Rej> { BasketRes(pp).rejs }
function CilRowsOf(pp: J): seq<CilRow> { CilRes(pp).rows }
function CilRejsOf(pp: J): seq<Rej> { CilRes(pp).rejs }

datatype OptCil = NoCil | JustCil(row: CilRow)

function {:fuel 8} FindCil(rows: seq<CilRow>, id: seq<char>): OptCil
  decreases |rows|
{
  if |rows| == 0 then NoCil
  else if rows[0].security_id == id then JustCil(rows[0])
  else FindCil(rows[1..], id)
}

function {:fuel 8} BLineQty(rows: seq<BLine>, id: seq<char>): int
  decreases |rows|
{
  if |rows| == 0 then 0
  else if rows[0].security_id == id then rows[0].quantity
  else BLineQty(rows[1..], id)
}

function UnitsVal(pp: J): int { ValOr0(UnitsOpt(pp)) }
function DepVal(pp: J): int { ValOr0(DepOpt(pp)) }

function CilValueOf(pp: J, id: seq<char>): int
{
  match FindCil(CilRowsOf(pp), id)
  case JustCil(r) => r.value_minor
  case NoCil => 0
}

function SubOf(pp: J, id: seq<char>): int
{
  match FindCil(CilRowsOf(pp), id)
  case JustCil(r) => r.shortfall_quantity
  case NoCil => 0
}

function {:fuel 8} CilTotalLines(lines: seq<PcfLine>, cils: seq<CilRow>): int
  decreases |lines|
{
  if |lines| == 0 then 0
  else
    (match FindCil(cils, lines[0].security_id)
     case JustCil(r) => r.value_minor
     case NoCil => 0) + CilTotalLines(lines[1..], cils)
}

function CilTotalOf(pp: J): int { CilTotalLines(PcfLinesOf(pp), CilRowsOf(pp)) }

function CashExpected(pp: J): int
{
  ValOr0(BalOpt(pp)) * UnitsVal(pp) + CilTotalOf(pp)
}

function LineResultOf(pp: J, line: PcfLine): LineOut
{
  var exp := line.quantity_per_unit * UnitsVal(pp);
  var del := BLineQty(BasketRowsOf(pp), line.security_id);
  var sub := SubOf(pp, line.security_id);
  var cov := del + sub;
  var cv := CilValueOf(pp, line.security_id);
  LineOut(line.security_id, line.name, exp, del, sub, cov, cov == exp, cv)
}

function LineResultsOf(pp: J): seq<LineOut>
{
  seq(|PcfLinesOf(pp)|, i requires 0 <= i < |PcfLinesOf(pp)| => LineResultOf(pp, PcfLinesOf(pp)[i]))
}

function {:fuel 8} LineFindingsList(pp: J, lines: seq<PcfLine>): seq<Finding>
  decreases |lines|
{
  if |lines| == 0 then []
  else
    var line := lines[0];
    var exp := line.quantity_per_unit * UnitsVal(pp);
    var del := BLineQty(BasketRowsOf(pp), line.security_id);
    var cil := FindCil(CilRowsOf(pp), line.security_id);
    var sub := if cil.JustCil? then cil.row.shortfall_quantity else 0;
    var cov := del + sub;
    var here :=
      if cov != exp then
        [Finding("LINE_QUANTITY_MISMATCH", "high", Str(line.security_id), "Security " + line.security_id + " expected " + IntStr(exp) + " (delivered " + IntStr(del) + " + cash-in-lieu " + IntStr(sub) + " = " + IntStr(cov) + ").")]
      else if cil.JustCil? && cov == exp && sub > 0 && del == exp then
        [Finding("CASH_IN_LIEU_UNNEEDED", "warning", Str(line.security_id), "Security " + line.security_id + " was fully delivered in kind; the declared cash-in-lieu substitution was not needed.")]
      else [];
    here + LineFindingsList(pp, lines[1..])
}

function LineFindingsOf(pp: J): seq<Finding>
{
  LineFindingsList(pp, PcfLinesOf(pp))
}

function {:fuel 8} ExtraFindingsList(rows: seq<BLine>, seen: seq<seq<char>>): seq<Finding>
  decreases |rows|
{
  if |rows| == 0 then []
  else
    var r := rows[0];
    var here := if HasId(seen, r.security_id) then [] else [Finding("LINE_EXTRA_IN_BASKET", "high", Str(r.security_id), "Security " + r.security_id + " was delivered in the basket but is not a PCF line.")];
    here + ExtraFindingsList(rows[1..], seen)
}

function ExtraFindingsOf(pp: J): seq<Finding>
{
  ExtraFindingsList(BasketRowsOf(pp), PcfSeenOf(pp))
}

function {:fuel 8} CilFindingsList(rows: seq<CilRow>, seen: seq<seq<char>>): seq<Finding>
  decreases |rows|
{
  if |rows| == 0 then []
  else
    var r := rows[0];
    var here := if HasId(seen, r.security_id) then [] else [Finding("CASH_IN_LIEU_NOT_A_PCF_LINE", "high", Str(r.security_id), "Cash-in-lieu declared for " + r.security_id + ", which is not a PCF line.")];
    here + CilFindingsList(rows[1..], seen)
}

function CilFindingsOf(pp: J): seq<Finding>
{
  CilFindingsList(CilRowsOf(pp), PcfSeenOf(pp))
}

function CashFindingsOf(pp: J): seq<Finding>
{
  if TolGood(pp) && !ReqMissing(pp) then
    var exp := CashExpected(pp);
    var delta := DepVal(pp) - exp;
    if AbsI(delta) <= TolVal(pp) then []
    else
      [Finding("BALANCING_CASH_MISMATCH", "high", NoStr, "Expected cash " + IntStr(exp) + " minor units (balancing " + IntStr(ValOr0(BalOpt(pp)) * UnitsVal(pp)) + " + cash-in-lieu " + IntStr(CilTotalOf(pp)) + "); deposited " + IntStr(DepVal(pp)) + "; delta " + IntStr(delta) + ".")]
  else []
}

function Ran(pp: J): bool { TolGood(pp) && !ReqMissing(pp) }

function FindingsOf(pp: J): seq<Finding>
{
  if Ran(pp) then LineFindingsOf(pp) + ExtraFindingsOf(pp) + CilFindingsOf(pp) + CashFindingsOf(pp) else []
}

function {:fuel 8} HasHigh(fs: seq<Finding>): bool
  decreases |fs|
{
  if |fs| == 0 then false else fs[0].severity == "high" || HasHigh(fs[1..])
}

function ReqMissing(pp: J): bool
{
  TxOpt(pp).NoStr? || !UnitsOpt(pp).IntVal? || !CusOpt(pp).IntVal? || PcfAsOf(pp).NoStr? || !BalOpt(pp).IntVal? || |PcfLinesOf(pp)| == 0 || !DepOpt(pp).IntVal?
}

function SuppliedString(v: J): J
{
  if v.JUndef? then JNull else JStr(SVal(v))
}

function BaseRejs(pp: J): seq<Rej>
{
  var pcf := PcfObj(pp);
  []
  + (if TxOpt(pp).NoStr? then [Rej("transaction_type", "must be 'create' or 'redeem'", SuppliedString(Get(pp, "transaction_type")))] else [])
  + (if !UnitsOpt(pp).IntVal? then [Rej("units_requested", "absent or not a positive safe integer", SuppliedString(Get(pp, "units_requested")))] else [])
  + (if !CusOpt(pp).IntVal? then [Rej("creation_unit_size", "absent or not a positive safe integer", SuppliedString(Get(pp, "creation_unit_size")))] else [])
  + (if PcfAsOf(pp).NoStr? then [Rej("pcf.as_of", "absent or not YYYY-MM-DD", SuppliedString(Get(pcf, "as_of")))] else [])
  + (if !BalOpt(pp).IntVal? then [Rej("pcf.balancing_amount_per_unit_minor", "absent or not an integer number of minor units", JNull)] else [])
}

function PcfEmptyRej(pp: J): seq<Rej>
{
  if |PcfLinesOf(pp)| == 0 then [Rej("pcf.lines", "absent or empty -- at least one PCF line is required", JNull)] else []
}

function DepRej(pp: J): seq<Rej>
{
  if !DepOpt(pp).IntVal? then [Rej("basket.cash_deposited_minor", "absent or not an integer number of minor units", JNull)] else []
}

function PreRejects(pp: J): seq<Rej>
{
  BaseRejs(pp) + PcfRejsOf(pp) + PcfEmptyRej(pp) + DepRej(pp) + BasketRejsOf(pp) + CilRejsOf(pp)
}

function RejectsOf(pp: J): seq<Rej>
{
  if TolAbsent(pp) then
    [Rej("cash_tolerance_minor", "absent -- a cash tolerance must be declared, never defaulted", JNull)]
  else if !TolGood(pp) then
    [Rej("cash_tolerance_minor", "not a non-negative safe integer number of minor units", TolSupplied(pp))]
  else PreRejects(pp)
}

function Compute(pp: J): Out
{
  var ok := TolGood(pp);
  var missing := ReqMissing(pp);
  var ran := ok && !missing;
  var high := HasHigh(FindingsOf(pp));
  var expected := CashExpected(pp);
  var delta := DepVal(pp) - expected;
  Out(
    Decision(
      if ran && !high then "auto_pass" else "review_required",
      if ran then "ran" else "did_not_run",
      if !ok then Str("cash_tolerance_not_declared") else if missing then Str("required_inputs_incomplete") else NoStr
    ),
    if ran && high then "DIVERGES" else if ran then "MATCHES" else "INDETERMINATE",
    if ok then TxOpt(pp) else NoStr,
    if ok then UnitsOpt(pp) else NoInt,
    if ok then CusOpt(pp) else NoInt,
    if ok then PcfAsOf(pp) else NoStr,
    if ok then IntVal(TolVal(pp)) else NoInt,
    if ok then |PcfLinesOf(pp)| else 0,
    if ran then LineResultsOf(pp) else [],
    if ran then IntVal(CilTotalOf(pp)) else NoInt,
    if ran then IntVal(expected) else NoInt,
    if ok then DepOpt(pp) else NoInt,
    if ran then IntVal(delta) else NoInt,
    if ran then BoolVal(AbsI(delta) <= TolVal(pp)) else NoBool,
    if ran then FindingsOf(pp) else [],
    RejectsOf(pp),
    SCOPE_NOTE,
    CLAUSE_NOTE
  )
}

method TwinCompute(pp: J) returns (o: Out)
  // decision.gate_policy is review_required when the run did not happen or a high finding is present, otherwise auto_pass.
  ensures o.decision.gate_policy == (if TolGood(pp) && !ReqMissing(pp) && !HasHigh(FindingsOf(pp)) then "auto_pass" else "review_required")
  // decision.execution_state is ran only when the tolerance is declared non-negative and every required input is present, otherwise did_not_run.
  ensures o.decision.execution_state == (if TolGood(pp) && !ReqMissing(pp) then "ran" else "did_not_run")
  // decision.reason names the tolerance refusal, then the incomplete-inputs refusal, else is null.
  ensures o.decision.reason == (if !TolGood(pp) then Str("cash_tolerance_not_declared") else if ReqMissing(pp) then Str("required_inputs_incomplete") else NoStr)
  // verdict is DIVERGES with a high finding on a run, MATCHES on a clean run, INDETERMINATE when not run.
  ensures o.verdict == (if TolGood(pp) && !ReqMissing(pp) && HasHigh(FindingsOf(pp)) then "DIVERGES" else if TolGood(pp) && !ReqMissing(pp) then "MATCHES" else "INDETERMINATE")
  // transaction_type is the exact create or redeem string when the tolerance gate passed, else null.
  ensures o.transaction_type == (if TolGood(pp) then TxOpt(pp) else NoStr)
  // units_requested is the positive safe integer requested when the tolerance gate passed, else null.
  ensures o.units_requested == (if TolGood(pp) then UnitsOpt(pp) else NoInt)
  // creation_unit_size is the positive safe integer creation unit size when the tolerance gate passed, else null.
  ensures o.creation_unit_size == (if TolGood(pp) then CusOpt(pp) else NoInt)
  // pcf_as_of is the exact YYYY-MM-DD PCF date when the tolerance gate passed, else null.
  ensures o.pcf_as_of == (if TolGood(pp) then PcfAsOf(pp) else NoStr)
  // cash_tolerance_minor is the non-negative safe integer tolerance when the tolerance gate passed, else null.
  ensures o.cash_tolerance_minor == (if TolGood(pp) then IntVal(TolVal(pp)) else NoInt)
  // line_count is the count of accepted PCF lines when the tolerance gate passed, else zero.
  ensures o.line_count == (if TolGood(pp) then |PcfLinesOf(pp)| else 0)
  // line_results holds one in-order result per accepted PCF line with delivered, substituted, covered, matches and cash-in-lieu value when the run happened, else is empty.
  ensures o.line_results == (if TolGood(pp) && !ReqMissing(pp) then seq(|PcfLinesOf(pp)|, i requires 0 <= i < |PcfLinesOf(pp)| => LineResultOf(pp, PcfLinesOf(pp)[i])) else [])
  // cash_in_lieu_total_minor sums accepted cash-in-lieu values for accepted PCF lines when the run happened, else is null.
  ensures o.cash_in_lieu_total_minor == (if TolGood(pp) && !ReqMissing(pp) then IntVal(CilTotalOf(pp)) else NoInt)
  // expected_cash_minor is balancing per unit times units plus the cash-in-lieu total when the run happened, else is null.
  ensures o.expected_cash_minor == (if TolGood(pp) && !ReqMissing(pp) then IntVal(CashExpected(pp)) else NoInt)
  // cash_deposited_minor is the safe integer cash deposited when the tolerance gate passed, else null.
  ensures o.cash_deposited_minor == (if TolGood(pp) then DepOpt(pp) else NoInt)
  // cash_delta_minor is cash deposited minus expected cash when the run happened, else is null.
  ensures o.cash_delta_minor == (if TolGood(pp) && !ReqMissing(pp) then IntVal(DepVal(pp) - CashExpected(pp)) else NoInt)
  // cash_matches is true exactly when absolute cash delta is at most the tolerance and the run happened, else is null.
  ensures o.cash_matches == (if TolGood(pp) && !ReqMissing(pp) then BoolVal(AbsI(DepVal(pp) - CashExpected(pp)) <= TolVal(pp)) else NoBool)
  // findings are the in-order line, extra basket, non-PCF cash-in-lieu, then balancing cash findings when the run happened, else empty.
  ensures o.findings == (if TolGood(pp) && !ReqMissing(pp) then LineFindingsOf(pp) + ExtraFindingsOf(pp) + CilFindingsOf(pp) + CashFindingsOf(pp) else [])
  // rejected_inputs is the single tolerance rejection for a bad tolerance, else all global, PCF, deposit, basket and cash-in-lieu rejections in order.
  ensures o.rejected_inputs == (if TolAbsent(pp) then [Rej("cash_tolerance_minor", "absent -- a cash tolerance must be declared, never defaulted", JNull)] else if !TolGood(pp) then [Rej("cash_tolerance_minor", "not a non-negative safe integer number of minor units", TolSupplied(pp))] else BaseRejs(pp) + PcfRejsOf(pp) + PcfEmptyRej(pp) + DepRej(pp) + BasketRejsOf(pp) + CilRejsOf(pp))
  // scope_note is the fixed scope text.
  ensures o.scope_note == SCOPE_NOTE
  // clause_note is the fixed clause text.
  ensures o.clause_note == CLAUSE_NOTE
{
  o := Compute(pp);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.decision.gate_policy == (if TolGood(pp) && !ReqMissing(pp) && !HasHigh(FindingsOf(pp)) then "auto_pass" else "review_required");
  assert o.decision.execution_state == (if TolGood(pp) && !ReqMissing(pp) then "ran" else "did_not_run");
  assert o.decision.reason == (if !TolGood(pp) then Str("cash_tolerance_not_declared") else if ReqMissing(pp) then Str("required_inputs_incomplete") else NoStr);
  assert o.verdict == (if TolGood(pp) && !ReqMissing(pp) && HasHigh(FindingsOf(pp)) then "DIVERGES" else if TolGood(pp) && !ReqMissing(pp) then "MATCHES" else "INDETERMINATE");
  assert o.transaction_type == (if TolGood(pp) then TxOpt(pp) else NoStr);
  assert o.units_requested == (if TolGood(pp) then UnitsOpt(pp) else NoInt);
  assert o.creation_unit_size == (if TolGood(pp) then CusOpt(pp) else NoInt);
  assert o.pcf_as_of == (if TolGood(pp) then PcfAsOf(pp) else NoStr);
  assert o.cash_tolerance_minor == (if TolGood(pp) then IntVal(TolVal(pp)) else NoInt);
  assert o.line_count == (if TolGood(pp) then |PcfLinesOf(pp)| else 0);
  assert o.line_results == (if TolGood(pp) && !ReqMissing(pp) then seq(|PcfLinesOf(pp)|, i requires 0 <= i < |PcfLinesOf(pp)| => LineResultOf(pp, PcfLinesOf(pp)[i])) else []);
  assert o.cash_in_lieu_total_minor == (if TolGood(pp) && !ReqMissing(pp) then IntVal(CilTotalOf(pp)) else NoInt);
  assert o.expected_cash_minor == (if TolGood(pp) && !ReqMissing(pp) then IntVal(CashExpected(pp)) else NoInt);
  assert o.cash_deposited_minor == (if TolGood(pp) then DepOpt(pp) else NoInt);
  assert o.cash_delta_minor == (if TolGood(pp) && !ReqMissing(pp) then IntVal(DepVal(pp) - CashExpected(pp)) else NoInt);
  assert o.cash_matches == (if TolGood(pp) && !ReqMissing(pp) then BoolVal(AbsI(DepVal(pp) - CashExpected(pp)) <= TolVal(pp)) else NoBool);
  assert o.findings == (if TolGood(pp) && !ReqMissing(pp) then LineFindingsOf(pp) + ExtraFindingsOf(pp) + CilFindingsOf(pp) + CashFindingsOf(pp) else []);
  assert o.rejected_inputs == (if TolAbsent(pp) then [Rej("cash_tolerance_minor", "absent -- a cash tolerance must be declared, never defaulted", JNull)] else if !TolGood(pp) then [Rej("cash_tolerance_minor", "not a non-negative safe integer number of minor units", TolSupplied(pp))] else BaseRejs(pp) + PcfRejsOf(pp) + PcfEmptyRej(pp) + DepRej(pp) + BasketRejsOf(pp) + CilRejsOf(pp));
  assert o.scope_note == SCOPE_NOTE;
  assert o.clause_note == CLAUSE_NOTE;
}

// ---- concrete example lemmas ----

lemma ExampleMissingTolerance()
  ensures TolAbsent(JObj([]))
  ensures !TolGood(JObj([]))
  ensures RejectsOf(JObj([])) == [Rej("cash_tolerance_minor", "absent -- a cash tolerance must be declared, never defaulted", JNull)]
  ensures Compute(JObj([])).decision.execution_state == "did_not_run"
{
}

lemma ExampleDeclaredButInvalidTolerance()
  ensures !TolAbsent(JObj([("cash_tolerance_minor", JBool(false))]))
  ensures !TolGood(JObj([("cash_tolerance_minor", JBool(false))]))
  ensures TolSupplied(JObj([("cash_tolerance_minor", JBool(false))])) == JStr("false")
  ensures RejectsOf(JObj([("cash_tolerance_minor", JBool(false))])) == [Rej("cash_tolerance_minor", "not a non-negative safe integer number of minor units", JStr("false"))]
{
}

lemma ExampleEmptyStringTolerance()
  ensures TolAbsent(JObj([("cash_tolerance_minor", JStr(""))]))
  ensures Compute(JObj([("cash_tolerance_minor", JStr(""))])).verdict == "INDETERMINATE"
{
}
