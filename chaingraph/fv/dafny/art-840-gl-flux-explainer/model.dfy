// Target: art-840-gl-flux-explainer
// Exact-integer twin of compute() over the pinned kernel copy in
// policy_parameters value as a RawJson tree (every JS number by its exact
// IEEE-754 binary64 bit pattern); Dafny makes every decision (truthiness,
// shape, id regex + digit-run screen, safe-integer gate, validation priority,
// threshold policy, overrides, reason codes, explanations, exact BigInt
// percentage floor and cross-multiplication, breach rule, zero-prior rule,
// ranking, orphans, gate and warnings) and returns Out. The driver shapes
// Out into output_payload only; compliance_flags is never returned.

datatype RawJson =
  JMissing | JNull | JBool(b: bool) | JStr(s: seq<char>) | JNum(bits: int)
  | JArr(items: seq<RawJson>)
  | JObj(fields: seq<(seq<char>, RawJson)>, own: seq<seq<char>>, odd: bool)
  | JFunction | JSymbol | JBigInt(v: int) | JCyclic

datatype OptStr = NoStr | HasStr(s: seq<char>)
datatype OptInt = NoInt | HasInt(v: int)
datatype OptBool = NoBool | HasBool(b: bool)
datatype OptSummary = NoSummary | HasSummary(s: Summary)

datatype Row = Row(
  account_id: seq<char>,
  prior_minor_units: int,
  current_minor_units: int,
  movement_minor_units: int,
  abs_movement_minor_units: int,
  movement_bps: seq<char>,
  threshold_abs_minor_units: OptInt,
  threshold_pct_bps: OptInt,
  abs_exceeded: OptBool,
  pct_exceeded: OptBool,
  breach: bool,
  not_evaluated: bool,
  explanation_ids: seq<seq<char>>,
  explained: bool)

datatype Breach = Breach(
  rank: int,
  account_id: seq<char>,
  abs_movement_minor_units: int,
  movement_minor_units: int,
  explained: bool)

datatype Orphan = Orphan(account_id: seq<char>, explanation_id: seq<char>, reason: seq<char>)

datatype Summary = Summary(
  account_count: int,
  breach_count: int,
  unexplained_count: int,
  not_evaluated_count: int,
  orphan_explanation_count: int)

datatype Out = Out(
  error: OptStr,
  detail: OptStr,
  domain_errors: seq<(seq<char>, seq<char>)>,
  policy_version: OptStr,
  threshold_rule: OptStr,
  zero_prior_rule: OptStr,
  gate_status: OptStr,
  gate_policy_equivalent: OptStr,
  accounts: seq<Row>,
  breaches: seq<Breach>,
  unexplained_breaches: seq<seq<char>>,
  orphan_explanations: seq<Orphan>,
  summary: OptSummary,
  warnings: seq<seq<char>>,
  note: seq<char>,
  outOfDomain: bool)

datatype Parsed = Parsed(
  bad: OptStr,
  detail: seq<char>,
  rawPp: RawJson,
  declared: seq<seq<char>>,
  prior: seq<(seq<char>, int)>,
  current: seq<(seq<char>, int)>,
  version: OptStr,
  abs: OptInt,
  bps: OptInt,
  rule: seq<char>,
  zero_prior_rule: seq<char>,
  overrides: seq<(seq<char>, OptInt, OptInt)>,
  reason_codes: seq<seq<char>>,
  explList: seq<(seq<char>, seq<char>)>,
  lim: OptInt,
  ood: bool)

const MAX_ABS: int := 1000000000000000
const MAX_BPS: int := 100000000
const MAX_ITEMS: int := 5000
const NOTE: seq<char> := "Flags movements over a declared threshold and requires a declared explanation id for each. It does not judge whether an explanation is adequate."
const PP_KEYS: seq<seq<char>> := ["accounts", "prior_balances", "current_balances", "threshold_policy", "reason_codes", "explanations"]
const POLICY_KEYS: seq<seq<char>> := ["version", "abs_minor_units", "pct_bps", "rule", "zero_prior_rule", "overrides"]
const OVERRIDE_KEYS: seq<seq<char>> := ["account_id", "abs_minor_units", "pct_bps"]
const P52: int := 4503599627370496
const P63: int := 9223372036854775808
const MAX_SAFE: int := 9007199254740991

// ---------------- RawJson primitives ----------------

function FieldsOf(j: RawJson): seq<(seq<char>, RawJson)> { if j.JObj? then j.fields else [] }
function OwnOf(j: RawJson): seq<seq<char>> { if j.JObj? then j.own else [] }
function ArrOf(j: RawJson): seq<RawJson> { if j.JArr? then j.items else [] }
function IsObj(j: RawJson): bool { j.JObj? }
function IsArr(j: RawJson): bool { j.JArr? }
function IsUndefOrNull(j: RawJson): bool { j.JMissing? || j.JNull? }
function IsOdd(j: RawJson): bool { if j.JObj? then j.odd else j.JCyclic? }

function GetField(fs: seq<(seq<char>, RawJson)>, k: seq<char>): RawJson
  decreases |fs|
{ if |fs| == 0 then JMissing else if fs[0].0 == k then fs[0].1 else GetField(fs[1..], k) }

function Get(j: RawJson, k: seq<char>): RawJson { GetField(FieldsOf(j), k) }

function HasUnknownList(ks: seq<seq<char>>, allowed: seq<seq<char>>): bool
  decreases |ks|
{ |ks| > 0 && (!(ks[0] in allowed) || HasUnknownList(ks[1..], allowed)) }

function HasUnknown(j: RawJson, allowed: seq<seq<char>>): bool { HasUnknownList(OwnOf(j), allowed) }

function ActiveKeysUtil(ks: seq<seq<char>>, j: RawJson): seq<seq<char>>
  decreases |ks|
{ if |ks| == 0 then [] else if IsUndefOrNull(Get(j, ks[0])) then ActiveKeysUtil(ks[1..], j) else [ks[0]] + ActiveKeysUtil(ks[1..], j) }

function ActiveKeys(j: RawJson): seq<seq<char>> { ActiveKeysUtil(OwnOf(j), j) }

function BadFreeTextKey(ks: seq<seq<char>>): bool
  decreases |ks|
{ |ks| > 0 && ((ks[0] != "account_id" && ks[0] != "minor_units") || BadFreeTextKey(ks[1..])) }

function ExplanationBadKey(ks: seq<seq<char>>, j: RawJson): bool
  decreases |ks|
{ |ks| > 0 && ((ks[0] != "account_id" && ks[0] != "explanation_id" && !IsUndefOrNull(Get(j, ks[0]))) || ExplanationBadKey(ks[1..], j)) }

// Binary search over a sorted string sequence (callers keep declared, reason
// codes and explanation-id lists sorted; output order does not depend on it).
function HasStrFrom(ss: seq<seq<char>>, k: seq<char>, lo: int, hi: int): bool
  requires 0 <= lo <= hi <= |ss|
  decreases hi - lo
{
  if lo == hi then false
  else
    var mid := lo + (hi - lo) / 2;
    var c := CmpStr(ss[mid], k);
    if c == 0 then true else if c < 0 then HasStrFrom(ss, k, mid + 1, hi) else HasStrFrom(ss, k, lo, mid)
}

function HasStrIn(ss: seq<seq<char>>, k: seq<char>): bool { HasStrFrom(ss, k, 0, |ss|) }

function LowerStr(x: seq<char>, xs: seq<seq<char>>, lo: int, hi: int): int
  requires 0 <= lo <= hi <= |xs|
  ensures lo <= LowerStr(x, xs, lo, hi) <= hi
  decreases hi - lo
{
  if lo == hi then lo
  else
    var mid := lo + (hi - lo) / 2;
    if CmpStr(xs[mid], x) < 0 then LowerStr(x, xs, mid + 1, hi) else LowerStr(x, xs, lo, mid)
}

function InsertStr(x: seq<char>, xs: seq<seq<char>>): seq<seq<char>>
{
  var i := LowerStr(x, xs, 0, |xs|);
  xs[..i] + [x] + xs[i..]
}

function HasKeyBalFrom(m: seq<(seq<char>, int)>, k: seq<char>, lo: int, hi: int): bool
  requires 0 <= lo <= hi <= |m|
  decreases hi - lo
{
  if lo == hi then false
  else
    var mid := lo + (hi - lo) / 2;
    var c := CmpStr(m[mid].0, k);
    if c == 0 then true else if c < 0 then HasKeyBalFrom(m, k, mid + 1, hi) else HasKeyBalFrom(m, k, lo, mid)
}

function HasKeyBal(m: seq<(seq<char>, int)>, k: seq<char>): bool { HasKeyBalFrom(m, k, 0, |m|) }

function LookupBalFrom(m: seq<(seq<char>, int)>, k: seq<char>, lo: int, hi: int): OptInt
  requires 0 <= lo <= hi <= |m|
  decreases hi - lo
{
  if lo == hi then NoInt
  else
    var mid := lo + (hi - lo) / 2;
    var c := CmpStr(m[mid].0, k);
    if c == 0 then HasInt(m[mid].1) else if c < 0 then LookupBalFrom(m, k, mid + 1, hi) else LookupBalFrom(m, k, lo, mid)
}

function LookupBal(m: seq<(seq<char>, int)>, k: seq<char>): OptInt { LookupBalFrom(m, k, 0, |m|) }

function BalVal(m: seq<(seq<char>, int)>, k: seq<char>): int
{ match LookupBal(m, k) case NoInt => 0 case HasInt(v) => v }

function LowerBal(x: seq<char>, m: seq<(seq<char>, int)>, lo: int, hi: int): int
  requires 0 <= lo <= hi <= |m|
  ensures lo <= LowerBal(x, m, lo, hi) <= hi
  decreases hi - lo
{
  if lo == hi then lo
  else
    var mid := lo + (hi - lo) / 2;
    if CmpStr(m[mid].0, x) < 0 then LowerBal(x, m, mid + 1, hi) else LowerBal(x, m, lo, mid)
}

function InsertBal(x: (seq<char>, int), xs: seq<(seq<char>, int)>): seq<(seq<char>, int)>
{
  var i := LowerBal(x.0, xs, 0, |xs|);
  xs[..i] + [x] + xs[i..]
}

function HasKeyOvFrom(m: seq<(seq<char>, OptInt, OptInt)>, k: seq<char>, lo: int, hi: int): bool
  requires 0 <= lo <= hi <= |m|
  decreases hi - lo
{
  if lo == hi then false
  else
    var mid := lo + (hi - lo) / 2;
    var c := CmpStr(m[mid].0, k);
    if c == 0 then true else if c < 0 then HasKeyOvFrom(m, k, mid + 1, hi) else HasKeyOvFrom(m, k, lo, mid)
}

function HasKeyOv(m: seq<(seq<char>, OptInt, OptInt)>, k: seq<char>): bool { HasKeyOvFrom(m, k, 0, |m|) }

function LookupOvFrom(m: seq<(seq<char>, OptInt, OptInt)>, k: seq<char>, lo: int, hi: int): (OptInt, OptInt)
  requires 0 <= lo <= hi <= |m|
  decreases hi - lo
{
  if lo == hi then (NoInt, NoInt)
  else
    var mid := lo + (hi - lo) / 2;
    var c := CmpStr(m[mid].0, k);
    if c == 0 then (m[mid].1, m[mid].2) else if c < 0 then LookupOvFrom(m, k, mid + 1, hi) else LookupOvFrom(m, k, lo, mid)
}

function LookupOv(m: seq<(seq<char>, OptInt, OptInt)>, k: seq<char>): (OptInt, OptInt) { LookupOvFrom(m, k, 0, |m|) }

function LowerOv(x: seq<char>, m: seq<(seq<char>, OptInt, OptInt)>, lo: int, hi: int): int
  requires 0 <= lo <= hi <= |m|
  ensures lo <= LowerOv(x, m, lo, hi) <= hi
  decreases hi - lo
{
  if lo == hi then lo
  else
    var mid := lo + (hi - lo) / 2;
    if CmpStr(m[mid].0, x) < 0 then LowerOv(x, m, mid + 1, hi) else LowerOv(x, m, lo, mid)
}

function InsertOv(x: (seq<char>, OptInt, OptInt), xs: seq<(seq<char>, OptInt, OptInt)>): seq<(seq<char>, OptInt, OptInt)>
{
  var i := LowerOv(x.0, xs, 0, |xs|);
  xs[..i] + [x] + xs[i..]
}

function OptIntVal(o: OptInt): int { if o.HasInt? then o.v else 0 }
function Abs(x: int): int { if x < 0 then -x else x }

lemma AbsPos(x: int)
  requires x != 0
  ensures Abs(x) > 0
{
}

function BpsFloor(movement: int, pv: int): int
  requires pv != 0
{ (Abs(movement) * 10000) / Abs(pv) }

function Lower(s: seq<char>): seq<char> {
  seq(|s|, i requires 0 <= i < |s| => if 'A' <= s[i] <= 'Z' then (s[i] as int + 32) as char else s[i])
}

// ---------------- IEEE-754 binary64 exact integer gate ----------------

function ExpField(bits: int): int { (bits / P52) % 2048 }
function FracOf(bits: int): int { bits % P52 }
function IsFinite(bits: int): bool { ExpField(bits) != 2047 }

function Decode(bits: int): (int, int, int) {
  var neg := if bits >= P63 then -1 else 1;
  var ef := ExpField(bits);
  var frac := FracOf(bits);
  if ef == 0 then (neg, frac, -1074) else (neg, P52 + frac, ef - 1075)
}

function {:fuel 60} Pow2(k: int): int
  requires 0 <= k
  decreases k
{ if k == 0 then 1 else 2 * Pow2(k - 1) }

lemma Pow2Pos(k: int)
  requires 0 <= k
  ensures Pow2(k) >= 1
{
  if k > 0 { Pow2Pos(k - 1); }
}

function SafeInt(bits: int): OptInt
{
  if !IsFinite(bits) then NoInt
  else
    var d := Decode(bits);
    if d.1 == 0 then HasInt(0)
    else if d.2 >= 0 then
      if d.2 > 53 then NoInt
      else
        var m := d.1 * Pow2(d.2);
        if m <= MAX_SAFE then HasInt(d.0 * m) else NoInt
    else
      var p := -d.2;
      if p > 53 then NoInt
      else
        var pw := Pow2(p);
        assert pw >= 1 by { Pow2Pos(p); }
        if d.1 % pw != 0 then NoInt
        else
          var m := d.1 / pw;
          if m <= MAX_SAFE then HasInt(d.0 * m) else NoInt
}

function SafeIntOfJson(j: RawJson): OptInt { if j.JNum? then SafeInt(j.bits) else NoInt }

function NumTruthy(bits: int): bool {
  var ef := ExpField(bits);
  if ef == 2047 then FracOf(bits) == 0 else (bits % P63) != 0
}

function Truthy(j: RawJson): bool {
  match j
  case JMissing => false
  case JNull => false
  case JBool(b) => b
  case JStr(s) => |s| > 0
  case JNum(bits) => NumTruthy(bits)
  case JArr(_) => true
  case JObj(_, _, _) => true
  case JFunction => true
  case JSymbol => true
  case JBigInt(v) => v != 0
  case JCyclic => true
}

// ---------------- id regex and digit-run screen ----------------

function IsDigit(c: char): bool { var x := c as int; 48 <= x <= 57 }
function IsLetter(c: char): bool { var x := c as int; (65 <= x <= 90) || (97 <= x <= 122) }
function IsIdChar(c: char): bool { IsLetter(c) || IsDigit(c) || c == '_' || c == '.' || c == ':' || c == '-' }

function IdShapeOk(s: seq<char>): bool {
  |s| >= 1 && |s| <= 40 && IsLetter(s[0]) && (forall i :: 1 <= i < |s| ==> IsIdChar(s[i]))
}

function DigitRunAt(s: seq<char>, i: int): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i + 6 > |s| then false
  else if (forall k {:trigger IsDigit(s[i + k])} :: 0 <= k < 6 ==> IsDigit(s[i + k])) then true
  else DigitRunAt(s, i + 1)
}

function SixDigitRun(s: seq<char>): bool { DigitRunAt(s, 0) }

function IdProblem(j: RawJson): OptStr {
  if !j.JStr? || !IdShapeOk(j.s) then HasStr("ID_SHAPE")
  else if SixDigitRun(j.s) then HasStr("ID_ACCOUNT_NUMBER_LIKE")
  else NoStr
}

// ---------------- validation pipeline ----------------

function Good(): Parsed {
  Parsed(NoStr, "", JMissing, [], [], [], NoStr, NoInt, NoInt, "", "", [], [], [], NoInt, false)
}

function BadParsed(code: seq<char>, detail: seq<char>, p: Parsed): Parsed {
  p.(bad := HasStr(code), detail := detail)
}

function AccountsLoop(items: seq<RawJson>, i: int, seen: seq<seq<char>>, p: Parsed): Parsed
  requires 0 <= i <= |items|
  requires p.bad.NoStr?
  decreases |items| - i
{
  if i == |items| then p.(declared := seen)
  else
    var id := items[i];
    var ip := IdProblem(id);
    if ip.HasStr? then BadParsed(ip.s, "an entry in accounts is not an acceptable account id", p)
    else if HasStrIn(seen, id.s) then BadParsed("DUPLICATE_ACCOUNT", "accounts repeats an id", p)
    else AccountsLoop(items, i + 1, InsertStr(id.s, seen), p)
}

function BalRowCheck(row: RawJson, lbl: seq<char>, declared: seq<seq<char>>, seen: seq<(seq<char>, int)>, isPrior: bool, p: Parsed): Parsed
  requires p.bad.NoStr?
{
  if !IsObj(row) then BadParsed("BALANCES_SHAPE", lbl + " entry is not an object", p)
  else if BadFreeTextKey(ActiveKeys(row)) then BadParsed("FREE_TEXT_REFUSED", lbl + " entry carries a field other than account_id and minor_units", p)
  else
    var ip := IdProblem(Get(row, "account_id"));
    if ip.HasStr? then BadParsed(ip.s, lbl + " account_id is not an acceptable account id", p)
    else
      var aid := Get(row, "account_id").s;
      if !HasStrIn(declared, aid) then BadParsed("ACCOUNT_NOT_DECLARED", lbl + " names an account that is not in the declared list", p)
      else if HasKeyBal(seen, aid) then BadParsed("DUPLICATE_BALANCE", lbl + " repeats an account id", p)
      else
        var mu := SafeIntOfJson(Get(row, "minor_units"));
        if mu.NoInt? || Abs(mu.v) > MAX_ABS then BadParsed("BALANCE_NOT_INTEGER", lbl + " minor_units must be a safe integer within 1e15", p)
        else if isPrior then p.(prior := InsertBal((aid, mu.v), seen))
        else p.(current := InsertBal((aid, mu.v), seen))
}

function BalancesLoop(items: seq<RawJson>, i: int, lbl: seq<char>, declared: seq<seq<char>>, seen: seq<(seq<char>, int)>, isPrior: bool, p: Parsed): Parsed
  requires 0 <= i <= |items|
  requires p.bad.NoStr?
  decreases |items| - i
{
  if i == |items| then p
  else
    var p2 := BalRowCheck(items[i], lbl, declared, seen, isPrior, p);
    if p2.bad.HasStr? then p2
    else BalancesLoop(items, i + 1, lbl, declared, if isPrior then p2.prior else p2.current, isPrior, p2)
}

function MissingBalanceFrom(ids: seq<seq<char>>, m: seq<(seq<char>, int)>, lbl: seq<char>, p: Parsed, i: int): Parsed
  requires 0 <= i <= |ids|
  requires p.bad.NoStr?
  decreases |ids| - i
{
  if i == |ids| then p
  else if !HasKeyBal(m, ids[i]) then BadParsed("BALANCE_MISSING", lbl + " has no balance for a declared account", p)
  else MissingBalanceFrom(ids, m, lbl, p, i + 1)
}

function MissingBalanceCheck(ids: seq<seq<char>>, m: seq<(seq<char>, int)>, lbl: seq<char>, p: Parsed): Parsed
  requires p.bad.NoStr?
{ MissingBalanceFrom(ids, m, lbl, p, 0) }

function ReadBalances(list: RawJson, lbl: seq<char>, declared: seq<seq<char>>, isPrior: bool, p: Parsed): Parsed
  requires p.bad.NoStr?
{
  if !IsArr(list) || |ArrOf(list)| > MAX_ITEMS then BadParsed("BALANCES_SHAPE", lbl + " must be an array of {account_id, minor_units}", p)
  else
    var p1 := BalancesLoop(ArrOf(list), 0, lbl, declared, if isPrior then p.prior else p.current, isPrior, p);
    if p1.bad.HasStr? then p1
    else MissingBalanceCheck(declared, if isPrior then p1.prior else p1.current, lbl, p1)
}

function ReadLimit(v: RawJson, name: seq<char>, max: int, p: Parsed): Parsed
  requires p.bad.NoStr?
{
  if v.JMissing? || v.JNull? then p.(lim := NoInt)
  else
    var iv := SafeIntOfJson(v);
    if iv.NoInt? then BadParsed("THRESHOLD_INVALID", name + " must be a positive integer", p)
    else if iv.v <= 0 then BadParsed("THRESHOLD_NOT_POSITIVE", name + " must be greater than zero; omit it to leave that test unconfigured", p)
    else if iv.v > max then BadParsed("THRESHOLD_INVALID", name + " exceeds the cap", p)
    else p.(lim := HasInt(iv.v))
}

function RuleCode(rule: seq<char>, abs: OptInt, bps: OptInt): OptStr {
  if rule == "both" && (abs.NoInt? || bps.NoInt?) then HasStr("THRESHOLD_FIELD_MISSING")
  else if abs.NoInt? && bps.NoInt? then HasStr("THRESHOLD_FIELD_MISSING")
  else NoStr
}

function RuleDetail(rule: seq<char>, who: seq<char>): seq<char> {
  if rule == "both" then who + ": rule both needs abs_minor_units and pct_bps"
  else who + ": at least one of abs_minor_units and pct_bps is required"
}

function OverridesLoop(items: seq<RawJson>, i: int, rule: seq<char>, baseAbs: OptInt, baseBps: OptInt, seen: seq<(seq<char>, OptInt, OptInt)>, p: Parsed): Parsed
  requires 0 <= i <= |items|
  requires p.bad.NoStr?
  decreases |items| - i
{
  if i == |items| then p.(overrides := seen)
  else
    var o := items[i];
    if !IsObj(o) then BadParsed("THRESHOLD_INVALID", "override entry is not an object", p)
    else if HasUnknown(o, OVERRIDE_KEYS) then BadParsed("UNKNOWN_KEY_REFUSED", "an override carries a key outside the declared set", p)
    else
      var ip := IdProblem(Get(o, "account_id"));
      if ip.HasStr? then BadParsed(ip.s, "override account_id is not an acceptable account id", p)
      else
        var oid := Get(o, "account_id").s;
        if HasKeyOv(seen, oid) then BadParsed("THRESHOLD_INVALID", "override repeats an account id", p)
        else
          var p1 := ReadLimit(Get(o, "abs_minor_units"), "override abs_minor_units", MAX_ABS, p);
          if p1.bad.HasStr? then p1
          else
            var oa := p1.lim;
            var p2 := ReadLimit(Get(o, "pct_bps"), "override pct_bps", MAX_BPS, p1);
            if p2.bad.HasStr? then p2
            else
              var ob := p2.lim;
              var ea := if oa.NoInt? then baseAbs else oa;
              var eb := if ob.NoInt? then baseBps else ob;
              var rc := RuleCode(rule, ea, eb);
              if rc.HasStr? then BadParsed(rc.s, RuleDetail(rule, "override"), p2)
              else OverridesLoop(items, i + 1, rule, baseAbs, baseBps, InsertOv((oid, ea, eb), seen), p2)
}

function ReadThreshold(v: RawJson, p: Parsed): Parsed
  requires p.bad.NoStr?
{
  if !IsObj(v) then BadParsed("THRESHOLD_POLICY_MISSING", "threshold_policy is required", p)
  else if HasUnknown(v, POLICY_KEYS) then BadParsed("UNKNOWN_KEY_REFUSED", "threshold_policy carries a key outside the declared set", p)
  else
    var ruleJ := Get(v, "rule");
    if !ruleJ.JStr? || (ruleJ.s != "either" && ruleJ.s != "both") then BadParsed("THRESHOLD_RULE_UNDECLARED", "rule must be either or both", p)
    else
      var rule := ruleJ.s;
      var zprJ := Get(v, "zero_prior_rule");
      if !zprJ.JStr? || (zprJ.s != "abs_only" && zprJ.s != "any_movement") then BadParsed("ZERO_PRIOR_RULE_UNDECLARED", "zero_prior_rule must be abs_only or any_movement", p)
      else
        var verJ := Get(v, "version");
        if !(verJ.JMissing? || verJ.JNull?) && (!verJ.JStr? || !IdShapeOk(verJ.s)) then BadParsed("VERSION_SHAPE", "version must be an id (letters, digits, . _ : -), not free text", p)
        else
          var p1 := ReadLimit(Get(v, "abs_minor_units"), "abs_minor_units", MAX_ABS, p);
          if p1.bad.HasStr? then p1
          else
            var a := p1.lim;
            var p2 := ReadLimit(Get(v, "pct_bps"), "pct_bps", MAX_BPS, p1);
            if p2.bad.HasStr? then p2
            else
              var b := p2.lim;
              var rc := RuleCode(rule, a, b);
              if rc.HasStr? then BadParsed(rc.s, RuleDetail(rule, "threshold_policy"), p2)
              else
                var version := if verJ.JMissing? || verJ.JNull? then NoStr else HasStr(verJ.s);
                var p3 := p2.(version := version, abs := a, bps := b, rule := rule, zero_prior_rule := zprJ.s);
                var ovJ := Get(v, "overrides");
                var ov := if ovJ.JMissing? || ovJ.JNull? then JArr([]) else ovJ;
                if !IsArr(ov) || |ArrOf(ov)| > MAX_ITEMS then BadParsed("THRESHOLD_INVALID", "overrides must be an array", p3)
                else OverridesLoop(ArrOf(ov), 0, rule, a, b, [], p3)
}

function OverridesDeclaredCheck(ovs: seq<(seq<char>, OptInt, OptInt)>, declared: seq<seq<char>>, p: Parsed): Parsed
  requires p.bad.NoStr?
  decreases |ovs|
{
  if |ovs| == 0 then p
  else if !HasStrIn(declared, ovs[0].0) then BadParsed("ACCOUNT_NOT_DECLARED", "an override names an account that is not in the declared list", p)
  else OverridesDeclaredCheck(ovs[1..], declared, p)
}

function ReasonCodesLoop(items: seq<RawJson>, i: int, acc: seq<seq<char>>, p: Parsed): Parsed
  requires 0 <= i <= |items|
  requires p.bad.NoStr?
  decreases |items| - i
{
  if i == |items| then p.(reason_codes := acc)
  else
    var ip := IdProblem(items[i]);
    if ip.HasStr? then BadParsed((if ip.s == "ID_SHAPE" then "FREE_TEXT_REFUSED" else ip.s), "a reason code is not an acceptable id", p)
    else ReasonCodesLoop(items, i + 1, InsertStr(items[i].s, acc), p)
}

function ExplanationsLoop(items: seq<RawJson>, i: int, reasonCodes: seq<seq<char>>, acc: seq<(seq<char>, seq<char>)>, p: Parsed): Parsed
  requires 0 <= i <= |items|
  requires p.bad.NoStr?
  decreases |items| - i
{
  if i == |items| then p.(explList := acc)
  else
    var e := items[i];
    if !IsObj(e) then BadParsed("EXPLANATIONS_SHAPE", "an explanation entry is not an object", p)
    else if ExplanationBadKey(OwnOf(e), e) then BadParsed("FREE_TEXT_REFUSED", "an explanation carries a field other than account_id and explanation_id", p)
    else
      var pa := IdProblem(Get(e, "account_id"));
      if pa.HasStr? then BadParsed(pa.s, "an explanation account_id is not an acceptable account id", p)
      else
        var eid := Get(e, "explanation_id");
        if !eid.JStr? || IdProblem(eid).HasStr? then BadParsed("FREE_TEXT_REFUSED", "explanation_id must be a declared reason code id, not free text", p)
        else if !HasStrIn(reasonCodes, eid.s) then BadParsed("EXPLANATION_CODE_UNDECLARED", "explanation_id is not in the declared reason_codes list", p)
        else ExplanationsLoop(items, i + 1, reasonCodes, acc + [(Get(e, "account_id").s, eid.s)], p)
}

function AnyOddInList(xs: seq<RawJson>): bool
  decreases |xs|
{ |xs| > 0 && (IsOdd(xs[0]) || AnyOddInList(xs[1..])) }

function AnyOddRead(pp: RawJson): bool {
  IsOdd(pp) ||
  (IsObj(pp) && (AnyOddInList(ArrOf(Get(pp, "prior_balances")))
              || AnyOddInList(ArrOf(Get(pp, "current_balances")))
              || IsOdd(Get(pp, "threshold_policy"))
              || AnyOddInList(ArrOf(Get(Get(pp, "threshold_policy"), "overrides")))
              || AnyOddInList(ArrOf(Get(pp, "explanations")))))
}

function FullParse(inp: RawJson): Parsed {
  var pp := if Truthy(inp) then inp else JObj([], [], false);
  if !IsObj(pp) || HasUnknown(pp, PP_KEYS) then BadParsed("UNKNOWN_KEY_REFUSED", "policy_parameters carries a key outside the declared set", Good().(rawPp := pp, ood := AnyOddRead(pp)))
  else
    var p0 := Good().(rawPp := pp, ood := AnyOddRead(pp));
    var accIn := Get(pp, "accounts");
    var pa := if !IsArr(accIn) || |ArrOf(accIn)| == 0 || |ArrOf(accIn)| > MAX_ITEMS
              then BadParsed("ACCOUNTS_SHAPE", "accounts must be a non-empty array of account ids", p0)
              else AccountsLoop(ArrOf(accIn), 0, [], p0);
    if pa.bad.HasStr? then pa
    else
      var p1 := ReadBalances(Get(pp, "prior_balances"), "prior_balances", pa.declared, true, pa);
      if p1.bad.HasStr? then p1
      else
        var p2 := ReadBalances(Get(pp, "current_balances"), "current_balances", p1.declared, false, p1);
        if p2.bad.HasStr? then p2
        else
          var p3 := ReadThreshold(Get(pp, "threshold_policy"), p2);
          if p3.bad.HasStr? then p3
          else
            var p4 := OverridesDeclaredCheck(p3.overrides, p3.declared, p3);
            if p4.bad.HasStr? then p4
            else
              var rcIn := Get(pp, "reason_codes");
              var rcArr := if rcIn.JMissing? || rcIn.JNull? then JArr([]) else rcIn;
              var p5 := if !IsArr(rcArr) || |ArrOf(rcArr)| > MAX_ITEMS
                        then BadParsed("REASON_CODES_SHAPE", "reason_codes must be an array of ids", p4)
                        else ReasonCodesLoop(ArrOf(rcArr), 0, [], p4);
              if p5.bad.HasStr? then p5
              else
                var exIn := Get(pp, "explanations");
                var exArr := if exIn.JMissing? || exIn.JNull? then JArr([]) else exIn;
                if !IsArr(exArr) || |ArrOf(exArr)| > MAX_ITEMS then BadParsed("EXPLANATIONS_SHAPE", "explanations must be an array", p5)
                else ExplanationsLoop(ArrOf(exArr), 0, p5.reason_codes, [], p5)
}

// ---------------- exact integer movement, sorting, and out shaping ----------------

function AndAll(bs: seq<bool>): bool
  decreases |bs|
{ |bs| == 0 || (bs[0] && AndAll(bs[1..])) }

function OrAll(bs: seq<bool>): bool
  decreases |bs|
{ |bs| > 0 && (bs[0] || OrAll(bs[1..])) }

function CollectExplFrom(expl: seq<(seq<char>, seq<char>)>, aid: seq<char>, i: int, acc: seq<seq<char>>): seq<seq<char>>
  requires 0 <= i <= |expl|
  decreases |expl| - i
{ if i == |expl| then acc else if expl[i].0 == aid then CollectExplFrom(expl, aid, i + 1, acc + [expl[i].1]) else CollectExplFrom(expl, aid, i + 1, acc) }

function CollectExpl(expl: seq<(seq<char>, seq<char>)>, aid: seq<char>): seq<seq<char>> { CollectExplFrom(expl, aid, 0, []) }

function DedupAdj(xs: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{ if |xs| <= 1 then xs else if xs[0] == xs[1] then DedupAdj(xs[1..]) else [xs[0]] + DedupAdj(xs[1..]) }

function CmpStr(a: seq<char>, b: seq<char>): int
  decreases |a| + |b|
{
  if |a| == 0 then (if |b| == 0 then 0 else -1)
  else if |b| == 0 then 1
  else if a[0] < b[0] then -1
  else if a[0] > b[0] then 1
  else CmpStr(a[1..], b[1..])
}

function SplitStr(xs: seq<seq<char>>): (seq<seq<char>>, seq<seq<char>>)
  decreases |xs|
{ if |xs| <= 1 then (xs, []) else (xs[..|xs| / 2], xs[|xs| / 2..]) }

function MergeStr(a: seq<seq<char>>, b: seq<seq<char>>): seq<seq<char>>
  decreases |a| + |b|
{ if |a| == 0 then b else if |b| == 0 then a
  else if CmpStr(a[0], b[0]) <= 0 then [a[0]] + MergeStr(a[1..], b)
  else [b[0]] + MergeStr(a, b[1..]) }

function SortStr(xs: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{ if |xs| <= 1 then xs else var pr := SplitStr(xs); MergeStr(SortStr(pr.0), SortStr(pr.1)) }

function SortDedupStr(xs: seq<seq<char>>): seq<seq<char>> { DedupAdj(SortStr(xs)) }

function DigitChar(d: int): char requires 0 <= d <= 9 { (48 + d) as char }

function IntToStr(n: int): seq<char>
  requires 0 <= n
  decreases n
{ if n < 10 then [DigitChar(n)] else IntToStr(n / 10) + [DigitChar(n % 10)] }

lemma BpsFloorNonneg(movement: int, pv: int)
  requires pv != 0
  ensures 0 <= BpsFloor(movement, pv)
{
  AbsPos(pv);
}

lemma IntToStrDigit(n: int)
  requires 0 <= n
  ensures |IntToStr(n)| >= 1 && IsDigit(IntToStr(n)[0])
  decreases n
{
  if n >= 10 { IntToStrDigit(n / 10); }
}

lemma IntToStrNotNotEval(n: int)
  requires 0 <= n
  ensures IntToStr(n) != "NOT_EVALUATED"
{
  IntToStrDigit(n);
  assert !IsDigit('N');
}

function BuildRow(id: seq<char>, p: Parsed): Row
  requires p.bad.NoStr?
{
  var pvV := BalVal(p.prior, id);
  var cvV := BalVal(p.current, id);
  var movement := cvV - pvV;
  var absMovement := Abs(movement);
  var ov := LookupOv(p.overrides, id);
  var tAbs := if ov.0.HasInt? then ov.0 else p.abs;
  var tBps := if ov.1.HasInt? then ov.1 else p.bps;
  var zeroPrior := pvV == 0;
  var bpsNum := if zeroPrior then 0 else BpsFloor(movement, pvV);
  var absConfigured := tAbs.HasInt?;
  var pctConfigured := tBps.HasInt? && !zeroPrior;
  var absEx := if absConfigured then HasBool(absMovement >= OptIntVal(tAbs)) else NoBool;
  var pctEx := if pctConfigured then HasBool(absMovement * 10000 >= OptIntVal(tBps) * Abs(pvV)) else NoBool;
  var tests := (if absEx.HasBool? then [absEx.b] else []) + (if pctEx.HasBool? then [pctEx.b] else []);
  var breach := if zeroPrior && p.zero_prior_rule == "any_movement" then movement != 0
                else if |tests| == 0 then false
                else if p.rule == "both" then AndAll(tests) else OrAll(tests);
  var notEval := zeroPrior && movement != 0 && !breach && p.zero_prior_rule != "any_movement" && !absConfigured;
  var eIds := SortDedupStr(CollectExpl(p.explList, id));
  Row(id, pvV, cvV, movement, absMovement,
      if zeroPrior then "NOT_EVALUATED" else IntToStr(bpsNum),
      tAbs, tBps, absEx, pctEx, breach, notEval, eIds, breach && |eIds| > 0)
}

function BuildRows(ids: seq<seq<char>>, p: Parsed): seq<Row>
  requires p.bad.NoStr?
{ seq(|ids|, i requires 0 <= i < |ids| => BuildRow(ids[i], p)) }

function SplitRows(xs: seq<Row>): (seq<Row>, seq<Row>)
  decreases |xs|
{ if |xs| <= 1 then (xs, []) else (xs[..|xs| / 2], xs[|xs| / 2..]) }

function MergeRows(a: seq<Row>, b: seq<Row>): seq<Row>
  decreases |a| + |b|
{ if |a| == 0 then b else if |b| == 0 then a
  else if CmpStr(a[0].account_id, b[0].account_id) <= 0 then [a[0]] + MergeRows(a[1..], b)
  else [b[0]] + MergeRows(a, b[1..]) }

function SortRows(xs: seq<Row>): seq<Row>
  decreases |xs|
{ if |xs| <= 1 then xs else var pr := SplitRows(xs); MergeRows(SortRows(pr.0), SortRows(pr.1)) }

function ToBreach(r: Row): Breach { Breach(0, r.account_id, r.abs_movement_minor_units, r.movement_minor_units, r.explained) }

function MapToBreach(rows: seq<Row>): seq<Breach>
{ seq(|rows|, i requires 0 <= i < |rows| => ToBreach(rows[i])) }

function FilterBreachRows(rows: seq<Row>): seq<Row>
  decreases |rows|
{ if |rows| == 0 then [] else if rows[0].breach then [rows[0]] + FilterBreachRows(rows[1..]) else FilterBreachRows(rows[1..]) }

function BreachLess(a: Breach, b: Breach): bool {
  a.abs_movement_minor_units > b.abs_movement_minor_units ||
  (a.abs_movement_minor_units == b.abs_movement_minor_units && CmpStr(a.account_id, b.account_id) <= 0)
}

function SplitBreaches(xs: seq<Breach>): (seq<Breach>, seq<Breach>)
  decreases |xs|
{ if |xs| <= 1 then (xs, []) else (xs[..|xs| / 2], xs[|xs| / 2..]) }

function MergeBreaches(a: seq<Breach>, b: seq<Breach>): seq<Breach>
  decreases |a| + |b|
{ if |a| == 0 then b else if |b| == 0 then a
  else if BreachLess(a[0], b[0]) then [a[0]] + MergeBreaches(a[1..], b)
  else [b[0]] + MergeBreaches(a, b[1..]) }

function SortBreaches(xs: seq<Breach>): seq<Breach>
  decreases |xs|
{ if |xs| <= 1 then xs else var pr := SplitBreaches(xs); MergeBreaches(SortBreaches(pr.0), SortBreaches(pr.1)) }

function RankBreaches(xs: seq<Breach>, i: int): seq<Breach>
  requires 1 <= i
{ seq(|xs|, j requires 0 <= j < |xs| => xs[j].(rank := i + j)) }

function FilterUnexplained(bs: seq<Breach>): seq<seq<char>>
  decreases |bs|
{ if |bs| == 0 then [] else if !bs[0].explained then [bs[0].account_id] + FilterUnexplained(bs[1..]) else FilterUnexplained(bs[1..]) }

function CountNotEvalFrom(rows: seq<Row>, i: int): int
  requires 0 <= i <= |rows|
  decreases |rows| - i
{ if i == |rows| then 0 else (if rows[i].not_evaluated then 1 else 0) + CountNotEvalFrom(rows, i + 1) }

function CountNotEval(rows: seq<Row>): int { CountNotEvalFrom(rows, 0) }

function HasAccountIdFrom(bs: seq<Breach>, aid: seq<char>, i: int): bool
  requires 0 <= i <= |bs|
  decreases |bs| - i
{ if i == |bs| then false else if bs[i].account_id == aid then true else HasAccountIdFrom(bs, aid, i + 1) }

function HasAccountId(bs: seq<Breach>, aid: seq<char>): bool { HasAccountIdFrom(bs, aid, 0) }

function HasPairFrom(ps: seq<(seq<char>, seq<char>)>, aid: seq<char>, eid: seq<char>, i: int): bool
  requires 0 <= i <= |ps|
  decreases |ps| - i
{ if i == |ps| then false else if ps[i].0 == aid && ps[i].1 == eid then true else HasPairFrom(ps, aid, eid, i + 1) }

function HasPair(ps: seq<(seq<char>, seq<char>)>, aid: seq<char>, eid: seq<char>): bool { HasPairFrom(ps, aid, eid, 0) }

function FromPairs(pairs: seq<(seq<char>, seq<char>)>, declared: seq<seq<char>>): seq<Orphan>
  decreases |pairs|
{
  if |pairs| == 0 then []
  else [Orphan(pairs[0].0, pairs[0].1, if HasStrIn(declared, pairs[0].0) then "NO_BREACH" else "ACCOUNT_NOT_DECLARED")]
       + FromPairs(pairs[1..], declared)
}

function OrphanLess(a: Orphan, b: Orphan): bool {
  CmpStr(a.account_id, b.account_id) < 0 || (a.account_id == b.account_id && CmpStr(a.explanation_id, b.explanation_id) <= 0)
}

function SplitOrphans(xs: seq<Orphan>): (seq<Orphan>, seq<Orphan>)
  decreases |xs|
{ if |xs| <= 1 then (xs, []) else (xs[..|xs| / 2], xs[|xs| / 2..]) }

function MergeOrphans(a: seq<Orphan>, b: seq<Orphan>): seq<Orphan>
  decreases |a| + |b|
{ if |a| == 0 then b else if |b| == 0 then a
  else if OrphanLess(a[0], b[0]) then [a[0]] + MergeOrphans(a[1..], b)
  else [b[0]] + MergeOrphans(a, b[1..]) }

function SortOrphans(xs: seq<Orphan>): seq<Orphan>
  decreases |xs|
{ if |xs| <= 1 then xs else var pr := SplitOrphans(xs); MergeOrphans(SortOrphans(pr.0), SortOrphans(pr.1)) }

function OrphansLoop(expl: seq<(seq<char>, seq<char>)>, i: int, breachIds: seq<Breach>, declared: seq<seq<char>>, seen: seq<(seq<char>, seq<char>)>): seq<Orphan>
  requires 0 <= i <= |expl|
  decreases |expl| - i
{
  if i == |expl| then SortOrphans(FromPairs(seen, declared))
  else
    var aid := expl[i].0;
    var eid := expl[i].1;
    if HasAccountId(breachIds, aid) then OrphansLoop(expl, i + 1, breachIds, declared, seen)
    else if HasPair(seen, aid, eid) then OrphansLoop(expl, i + 1, breachIds, declared, seen)
    else OrphansLoop(expl, i + 1, breachIds, declared, seen + [(aid, eid)])
}

function OutOf(p: Parsed): Out {
  if p.bad.HasStr? then
    Out(HasStr(Lower(p.bad.s)), HasStr(p.detail), [(p.bad.s, p.detail)], NoStr, NoStr, NoStr, NoStr, NoStr,
        [], [], [], [], NoSummary, ["INPUT_REFUSED"], NOTE, p.ood)
  else
    var rs := SortRows(BuildRows(p.declared, p));
    var bs := RankBreaches(SortBreaches(MapToBreach(FilterBreachRows(rs))), 1);
    var unexp := FilterUnexplained(bs);
    var neCount := CountNotEval(rs);
    var orph := OrphansLoop(p.explList, 0, bs, p.declared, []);
    var gs := if |unexp| > 0 then "blocked" else if |bs| > 0 then "review_required" else if neCount > 0 then "review_required" else "clear";
    var gpe := if gs == "blocked" then "hold" else if gs == "clear" then "auto_pass" else "review_required";
    var warns := (if |unexp| > 0 then ["FLUX_BREACH_UNEXPLAINED"] else [])
               + (if neCount > 0 then ["ZERO_PRIOR_NOT_EVALUATED"] else [])
               + (if |orph| > 0 then ["EXPLANATION_ORPHANED"] else []);
    var summ := Summary(|rs|, |bs|, |unexp|, neCount, |orph|);
    Out(NoStr, NoStr, [], p.version, HasStr(p.rule), HasStr(p.zero_prior_rule), HasStr(gs), HasStr(gpe),
        rs, bs, unexp, orph, HasSummary(summ), warns, NOTE, p.ood)
}

function {:opaque} RawOut(inp: RawJson): Out { OutOf(FullParse(inp)) }

function RowBpsOk(r: Row): bool {
  r.movement_bps == (if r.prior_minor_units == 0 then "NOT_EVALUATED" else IntToStr((Abs(r.movement_minor_units) * 10000) / Abs(r.prior_minor_units)))
}

function RowAbsOk(r: Row): bool {
  (if r.threshold_abs_minor_units.HasInt? then r.abs_exceeded == HasBool(r.abs_movement_minor_units >= r.threshold_abs_minor_units.v) else r.abs_exceeded == NoBool)
}

function RowPctOk(r: Row): bool {
  (if r.threshold_pct_bps.HasInt? && r.prior_minor_units != 0 then r.pct_exceeded == HasBool(r.abs_movement_minor_units * 10000 >= r.threshold_pct_bps.v * Abs(r.prior_minor_units)) else r.pct_exceeded == NoBool)
}

function RowTests(r: Row): seq<bool> {
  (if r.abs_exceeded.HasBool? then [r.abs_exceeded.b] else []) + (if r.pct_exceeded.HasBool? then [r.pct_exceeded.b] else [])
}

function RowBreachOk(r: Row, rule: OptStr, zpr: OptStr): bool {
  r.breach == (if r.prior_minor_units == 0 && zpr == HasStr("any_movement") then r.movement_minor_units != 0
               else if |RowTests(r)| == 0 then false
               else if rule == HasStr("both") then AndAll(RowTests(r)) else OrAll(RowTests(r)))
}

function RowNotEvalOk(r: Row, zpr: OptStr): bool {
  r.not_evaluated == (r.prior_minor_units == 0 && r.movement_minor_units != 0 && !r.breach && zpr != HasStr("any_movement") && !r.threshold_abs_minor_units.HasInt?)
}

function RowOk(r: Row, rule: OptStr, zpr: OptStr): bool {
  r.explained == (r.breach && |r.explanation_ids| > 0) &&
  r.movement_minor_units == r.current_minor_units - r.prior_minor_units &&
  r.abs_movement_minor_units == Abs(r.movement_minor_units) &&
  RowBpsOk(r) && RowAbsOk(r) && RowPctOk(r) && RowBreachOk(r, rule, zpr) && RowNotEvalOk(r, zpr)
}

lemma BuildRowOk(id: seq<char>, p: Parsed)
  requires p.bad.NoStr?
  ensures RowOk(BuildRow(id, p), HasStr(p.rule), HasStr(p.zero_prior_rule))
{
  var pvV := BalVal(p.prior, id);
  var cvV := BalVal(p.current, id);
  var mv := cvV - pvV;
  var r := BuildRow(id, p);
  if pvV != 0 { BpsFloorNonneg(mv, pvV); IntToStrNotNotEval(BpsFloor(mv, pvV)); }
  assert RowBpsOk(r);
  assert RowAbsOk(r);
  assert RowPctOk(r);
  assert RowBreachOk(r, HasStr(p.rule), HasStr(p.zero_prior_rule));
  assert RowNotEvalOk(r, HasStr(p.zero_prior_rule));
}

lemma BuildRowsOk(ids: seq<seq<char>>, p: Parsed)
  requires p.bad.NoStr?
  ensures forall i :: 0 <= i < |BuildRows(ids, p)| ==> RowOk(BuildRows(ids, p)[i], HasStr(p.rule), HasStr(p.zero_prior_rule))
{
  forall i | 0 <= i < |ids| ensures RowOk(BuildRow(ids[i], p), HasStr(p.rule), HasStr(p.zero_prior_rule)) { BuildRowOk(ids[i], p); }
}

lemma MergeRowsOk(a: seq<Row>, b: seq<Row>, rule: OptStr, zpr: OptStr)
  requires (forall i :: 0 <= i < |a| ==> RowOk(a[i], rule, zpr)) && (forall i :: 0 <= i < |b| ==> RowOk(b[i], rule, zpr))
  ensures forall i :: 0 <= i < |MergeRows(a, b)| ==> RowOk(MergeRows(a, b)[i], rule, zpr)
  decreases |a| + |b|
{
  if |a| > 0 && |b| > 0 {
    if CmpStr(a[0].account_id, b[0].account_id) <= 0 { MergeRowsOk(a[1..], b, rule, zpr); }
    else { MergeRowsOk(a, b[1..], rule, zpr); }
  }
}

lemma SortRowsOk(rows: seq<Row>, rule: OptStr, zpr: OptStr)
  requires forall i :: 0 <= i < |rows| ==> RowOk(rows[i], rule, zpr)
  ensures forall i :: 0 <= i < |SortRows(rows)| ==> RowOk(SortRows(rows)[i], rule, zpr)
  decreases |rows|
{
  if |rows| > 1 {
    var pr := SplitRows(rows);
    assert forall i :: 0 <= i < |pr.0| ==> RowOk(pr.0[i], rule, zpr);
    assert forall i :: 0 <= i < |pr.1| ==> RowOk(pr.1[i], rule, zpr);
    SortRowsOk(pr.0, rule, zpr);
    SortRowsOk(pr.1, rule, zpr);
    MergeRowsOk(SortRows(pr.0), SortRows(pr.1), rule, zpr);
  }
}

lemma FilterUnexplainedLen(bs: seq<Breach>)
  ensures |FilterUnexplained(bs)| <= |bs|
  decreases |bs|
{
  if |bs| > 0 { FilterUnexplainedLen(bs[1..]); }
}

lemma CountNotEvalFromBound(rows: seq<Row>, i: int)
  requires 0 <= i <= |rows|
  ensures 0 <= CountNotEvalFrom(rows, i) <= |rows| - i
  decreases |rows| - i
{
  if i < |rows| { CountNotEvalFromBound(rows, i + 1); }
}

lemma CountNotEvalBound(rows: seq<Row>)
  ensures 0 <= CountNotEval(rows) <= |rows|
{
  CountNotEvalFromBound(rows, 0);
}

lemma RankBreachesOk(xs: seq<Breach>, i: int)
  requires 1 <= i
  ensures forall j :: 0 <= j < |RankBreaches(xs, i)| ==> RankBreaches(xs, i)[j].rank == i + j
{
}

lemma OutOfGood(p: Parsed)
  requires p.bad.NoStr?
  ensures OutOf(p).error == NoStr
  ensures OutOf(p).summary == HasSummary(Summary(|OutOf(p).accounts|, |OutOf(p).breaches|, |OutOf(p).unexplained_breaches|, CountNotEval(OutOf(p).accounts), |OutOf(p).orphan_explanations|))
  ensures 0 <= CountNotEval(OutOf(p).accounts) <= |OutOf(p).accounts|
  ensures (OutOf(p).gate_status == HasStr("blocked") <==> |OutOf(p).unexplained_breaches| > 0)
  ensures (OutOf(p).gate_status == HasStr("clear") <==> (|OutOf(p).breaches| == 0 && CountNotEval(OutOf(p).accounts) == 0))
  ensures (OutOf(p).gate_policy_equivalent == HasStr("hold") <==> OutOf(p).gate_status == HasStr("blocked"))
  ensures (OutOf(p).gate_policy_equivalent == HasStr("auto_pass") <==> OutOf(p).gate_status == HasStr("clear"))
  ensures (|OutOf(p).warnings| == 0 <==> (|OutOf(p).unexplained_breaches| == 0 && CountNotEval(OutOf(p).accounts) == 0 && |OutOf(p).orphan_explanations| == 0))
  ensures forall i :: 0 <= i < |OutOf(p).accounts| ==> RowOk(OutOf(p).accounts[i], OutOf(p).threshold_rule, OutOf(p).zero_prior_rule)
  ensures forall i :: 0 <= i < |OutOf(p).breaches| ==> (OutOf(p).breaches[i].rank == i + 1)
{
  var rs := BuildRows(p.declared, p);
  BuildRowsOk(p.declared, p);
  SortRowsOk(rs, HasStr(p.rule), HasStr(p.zero_prior_rule));
  var bs := MapToBreach(FilterBreachRows(SortRows(rs)));
  FilterUnexplainedLen(SortBreaches(bs));
  CountNotEvalBound(SortRows(rs));
  RankBreachesOk(SortBreaches(bs), 1);
}

lemma OutOfBad(p: Parsed)
  requires p.bad.HasStr?
  ensures OutOf(p).error.HasStr?
  ensures OutOf(p).summary == NoSummary
  ensures |OutOf(p).accounts| == 0 && |OutOf(p).breaches| == 0
  ensures |OutOf(p).warnings| == 1 && OutOf(p).warnings[0] == "INPUT_REFUSED"
  ensures OutOf(p).gate_status == NoStr
{
}

function {:opaque} ErrorOf(inp: RawJson): OptStr { RawOut(inp).error }
function {:opaque} DetailOf(inp: RawJson): OptStr { RawOut(inp).detail }
function {:opaque} DomainErrorsOf(inp: RawJson): seq<(seq<char>, seq<char>)> { RawOut(inp).domain_errors }
function {:opaque} PolicyVersionOf(inp: RawJson): OptStr { RawOut(inp).policy_version }
function {:opaque} ThresholdRuleOf(inp: RawJson): OptStr { RawOut(inp).threshold_rule }
function {:opaque} ZeroPriorRuleOf(inp: RawJson): OptStr { RawOut(inp).zero_prior_rule }
function {:opaque} GateStatusOf(inp: RawJson): OptStr { RawOut(inp).gate_status }
function {:opaque} GatePolicyEquivalentOf(inp: RawJson): OptStr { RawOut(inp).gate_policy_equivalent }
function {:opaque} AccountsOf(inp: RawJson): seq<Row> { RawOut(inp).accounts }
function {:opaque} BreachesOf(inp: RawJson): seq<Breach> { RawOut(inp).breaches }
function {:opaque} UnexplainedOf(inp: RawJson): seq<seq<char>> { RawOut(inp).unexplained_breaches }
function {:opaque} OrphansOf(inp: RawJson): seq<Orphan> { RawOut(inp).orphan_explanations }
function {:opaque} SummaryOfOut(inp: RawJson): OptSummary { RawOut(inp).summary }
function {:opaque} WarningsOf(inp: RawJson): seq<seq<char>> { RawOut(inp).warnings }
function {:opaque} OutOfDomainOf(inp: RawJson): bool { RawOut(inp).outOfDomain }

// ---------------- scored contract ----------------

method TwinCompute(inp: RawJson) returns (o: Out)
  ensures o.error == ErrorOf(inp)
  ensures o.detail == DetailOf(inp)
  ensures o.domain_errors == DomainErrorsOf(inp)
  ensures o.policy_version == PolicyVersionOf(inp)
  ensures o.threshold_rule == ThresholdRuleOf(inp)
  ensures o.zero_prior_rule == ZeroPriorRuleOf(inp)
  ensures o.gate_status == GateStatusOf(inp)
  ensures o.gate_policy_equivalent == GatePolicyEquivalentOf(inp)
  ensures o.accounts == AccountsOf(inp)
  ensures o.breaches == BreachesOf(inp)
  ensures o.unexplained_breaches == UnexplainedOf(inp)
  ensures o.orphan_explanations == OrphansOf(inp)
  ensures o.summary == SummaryOfOut(inp)
  ensures o.warnings == WarningsOf(inp)
  ensures o.note == NOTE
  ensures o.outOfDomain == OutOfDomainOf(inp)
  ensures o.error == NoStr ==> o.summary.HasSummary?
  ensures o.error == NoStr ==> o.summary.s.account_count == |o.accounts|
  ensures o.error == NoStr ==> o.summary.s.breach_count == |o.breaches|
  ensures o.error == NoStr ==> o.summary.s.unexplained_count == |o.unexplained_breaches|
  ensures o.error == NoStr ==> o.summary.s.orphan_explanation_count == |o.orphan_explanations|
  ensures o.error == NoStr ==> o.summary.s.not_evaluated_count == CountNotEval(o.accounts)
  ensures o.error == NoStr ==> (o.gate_status == HasStr("blocked") <==> |o.unexplained_breaches| > 0)
  ensures o.error == NoStr ==> (o.gate_status == HasStr("clear") <==> (|o.breaches| == 0 && o.summary.s.not_evaluated_count == 0))
  ensures o.error == NoStr ==> (o.gate_policy_equivalent == HasStr("hold") <==> o.gate_status == HasStr("blocked"))
  ensures o.error == NoStr ==> (o.gate_policy_equivalent == HasStr("auto_pass") <==> o.gate_status == HasStr("clear"))
  ensures o.error == NoStr ==> (|o.warnings| == 0 <==> (|o.unexplained_breaches| == 0 && o.summary.s.not_evaluated_count == 0 && |o.orphan_explanations| == 0))
  ensures o.error.HasStr? ==> o.summary == NoSummary
  ensures o.error.HasStr? ==> (|o.accounts| < 1 && |o.breaches| < 1 && |o.unexplained_breaches| < 1)
  ensures o.error.HasStr? ==> (|o.warnings| == 1 && o.warnings[0] == "INPUT_REFUSED")
  ensures o.error.HasStr? ==> (o.gate_status == NoStr && o.gate_policy_equivalent == NoStr)
  ensures o.error.HasStr? ==> |o.domain_errors| == 1
  ensures o.error == NoStr ==> (forall i :: 0 <= i < |o.accounts| ==> RowOk(o.accounts[i], o.threshold_rule, o.zero_prior_rule))
  ensures o.error == NoStr ==> (forall i :: 0 <= i < |o.breaches| ==> (o.breaches[i].rank == i + 1))
{
  var p := FullParse(inp);
  if p.bad.HasStr? {
    OutOfBad(p);
  } else {
    OutOfGood(p);
  }
  reveal RawOut();
  reveal ErrorOf();
  reveal DetailOf();
  reveal DomainErrorsOf();
  reveal PolicyVersionOf();
  reveal ThresholdRuleOf();
  reveal ZeroPriorRuleOf();
  reveal GateStatusOf();
  reveal GatePolicyEquivalentOf();
  reveal AccountsOf();
  reveal BreachesOf();
  reveal UnexplainedOf();
  reveal OrphansOf();
  reveal SummaryOfOut();
  reveal WarningsOf();
  reveal OutOfDomainOf();
  o := RawOut(inp);
  assert o == OutOf(p);
  assert o.error == NoStr ==> p.bad.NoStr?;
  assert o.error == NoStr ==> (forall i :: 0 <= i < |o.accounts| ==> RowOk(o.accounts[i], o.threshold_rule, o.zero_prior_rule));
}

method TwinComputeFull(inp: RawJson) returns (o: Out)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: RawJson)
{
  hide *;
  var o := TwinCompute(inp);
  assert o.error == ErrorOf(inp);
  assert o.detail == DetailOf(inp);
  assert o.domain_errors == DomainErrorsOf(inp);
  assert o.policy_version == PolicyVersionOf(inp);
  assert o.threshold_rule == ThresholdRuleOf(inp);
  assert o.zero_prior_rule == ZeroPriorRuleOf(inp);
  assert o.gate_status == GateStatusOf(inp);
  assert o.gate_policy_equivalent == GatePolicyEquivalentOf(inp);
  assert o.accounts == AccountsOf(inp);
  assert o.breaches == BreachesOf(inp);
  assert o.unexplained_breaches == UnexplainedOf(inp);
  assert o.orphan_explanations == OrphansOf(inp);
  assert o.summary == SummaryOfOut(inp);
  assert o.warnings == WarningsOf(inp);
  assert o.note == NOTE;
  assert o.outOfDomain == OutOfDomainOf(inp);
  assert o.error == NoStr ==> o.summary.HasSummary?;
  assert o.error == NoStr ==> o.summary.s.account_count == |o.accounts|;
  assert o.error == NoStr ==> o.summary.s.breach_count == |o.breaches|;
  assert o.error == NoStr ==> o.summary.s.unexplained_count == |o.unexplained_breaches|;
  assert o.error == NoStr ==> o.summary.s.orphan_explanation_count == |o.orphan_explanations|;
  assert o.error == NoStr ==> o.summary.s.not_evaluated_count == CountNotEval(o.accounts);
  assert o.error == NoStr ==> (o.gate_status == HasStr("blocked") <==> |o.unexplained_breaches| > 0);
  assert o.error == NoStr ==> (o.gate_status == HasStr("clear") <==> (|o.breaches| == 0 && o.summary.s.not_evaluated_count == 0));
  assert o.error == NoStr ==> (o.gate_policy_equivalent == HasStr("hold") <==> o.gate_status == HasStr("blocked"));
  assert o.error == NoStr ==> (o.gate_policy_equivalent == HasStr("auto_pass") <==> o.gate_status == HasStr("clear"));
  assert o.error == NoStr ==> (|o.warnings| == 0 <==> (|o.unexplained_breaches| == 0 && o.summary.s.not_evaluated_count == 0 && |o.orphan_explanations| == 0));
  assert o.error.HasStr? ==> o.summary == NoSummary;
  assert o.error.HasStr? ==> (|o.accounts| < 1 && |o.breaches| < 1 && |o.unexplained_breaches| < 1);
  assert o.error.HasStr? ==> (|o.warnings| == 1 && o.warnings[0] == "INPUT_REFUSED");
  assert o.error.HasStr? ==> (o.gate_status == NoStr && o.gate_policy_equivalent == NoStr);
  assert o.error.HasStr? ==> |o.domain_errors| == 1;
  assert o.error == NoStr ==> (forall i :: 0 <= i < |o.accounts| ==> RowOk(o.accounts[i], o.threshold_rule, o.zero_prior_rule));
  assert o.error == NoStr ==> (forall i :: 0 <= i < |o.breaches| ==> (o.breaches[i].rank == i + 1));
}

// ---------------- non-vacuous witness lemmas ----------------

lemma Pow2Unfold(k: int)
  requires k >= 1
  ensures Pow2(k) == 2 * Pow2(k - 1)
{
}

lemma WitnessIdShape()
  ensures IdShapeOk("FLUX-2026-Q4")
  ensures !IdShapeOk("1CASH")
  ensures !IdShapeOk("free text")
  ensures IdProblem(JStr("ACCT123456")) == HasStr("ID_ACCOUNT_NUMBER_LIKE")
  ensures IdProblem(JStr("VOLUME")) == NoStr
  ensures IdProblem(JNum(5)) == HasStr("ID_SHAPE")
{
  assert !IsIdChar(' ');
  assert !IsDigit('V');
  assert "free text"[4] == ' ';
}

lemma WitnessSafeInteger()
  ensures SafeIntOfJson(JNum(0)) == HasInt(0)
  ensures SafeIntOfJson(JNum(9223372036854775808)) == HasInt(0)
  ensures SafeIntOfJson(JNum(4681608360884174848)) == HasInt(100000)
  ensures SafeIntOfJson(JNum(9218868437227405312)) == NoInt
  ensures SafeIntOfJson(JNum(9221120237041090560)) == NoInt
  ensures SafeIntOfJson(JNum(4602678819172646912)) == NoInt
  ensures Truthy(JNum(0)) == false
  ensures Truthy(JStr("")) == false
  ensures Truthy(JNull) == false
{
  Pow2Pos(36);
  Pow2Pos(52);
  Pow2Pos(53);
  assert Decode(4681608360884174848) == (1, 6871947673600000, -36);
  assert 6871947673600000 % Pow2(36) == 0;
  assert 6871947673600000 / Pow2(36) == 100000;
  assert Decode(4602678819172646912) == (1, 4503599627370496, -53);
  assert 4503599627370496 % Pow2(53) != 0;
  assert ExpField(9218868437227405312) == 2047;
  assert ExpField(9221120237041090560) == 2047;
}

lemma WitnessRefusalPriority()
  ensures ErrorOf(JMissing) == HasStr("accounts_shape")
{
  reveal ErrorOf();
  reveal RawOut();
}
