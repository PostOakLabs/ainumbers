datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
// ---------- text helpers ----------
predicate IsWs(c: char) {
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 160 || n == 5760 || (8192 <= n <= 8202) || n == 8232 || n == 8233 || n == 8239 || n == 8287 || n == 12288 || n == 65279
}
function TrimL(s: string): string { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: string): string { if |s| > 0 && IsWs(s[|s|-1]) then TrimR(s[..|s|-1]) else s }
function Trim(s: string): string { TrimR(TrimL(s)) }
function Digit(d: nat): string requires d < 10 { "0123456789"[d..d+1] }
function IntStr(n: nat): string decreases n { if n < 10 then Digit(n) else IntStr(n / 10) + Digit(n % 10) }
predicate IsDigit(c: char) { '0' <= c <= '9' }
predicate AllDigits(s: string) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function DigitValue(c: char): nat { if IsDigit(c) then c as int - '0' as int else 0 }
function DigitsVal(s: string): nat
{ if |s| == 0 then 0 else DigitsVal(s[..|s|-1]) * 10 + DigitValue(s[|s|-1]) }
function Pow10(n: nat): (p: nat) ensures p > 0 { if n == 0 then 1 else 10 * Pow10(n - 1) }
function Zeros(n: nat): (z: string) ensures |z| == n && AllDigits(z) { if n == 0 then "" else Zeros(n - 1) + "0" }
function FindDot(s: string): (k: nat) ensures k <= |s| && (k < |s| ==> s[k] == '.') && forall i :: 0 <= i < k ==> s[i] != '.'
{ if |s| == 0 || s[0] == '.' then 0 else 1 + FindDot(s[1..]) }
predicate Less(a: string, b: string) decreases |a| {
  if |b| == 0 then false else if |a| == 0 then true else if a[0] != b[0] then a[0] < b[0] else Less(a[1..], b[1..])
}

// ---------- fixed-point money, 8 places, as integers ----------
const SCALE: int := 100000000
// BigInt division truncates toward zero.
function TDiv(a: int, b: int): int
  requires b != 0
{
  var q := (if a < 0 then -a else a) / (if b < 0 then -b else b);
  if (a < 0) == (b < 0) then q else -q
}
// Unsigned part after the sign is removed: the regex, then truncation to 8 decimals.
function Magnitude(s: string): nat {
  var k := FindDot(s);
  var ip := s[..k];
  var fp := if k < |s| then s[k+1..] else "";
  if !(AllDigits(ip) && AllDigits(fp)) || s == "" || s == "." then 0
  else
    var f8 := if |fp| > 8 then fp[..8] else fp + Zeros(8 - |fp|);
    DigitsVal(ip) * SCALE + DigitsVal(f8)
}
function ParseFixed(text: string): int {
  var s := Trim(text);
  if |s| > 0 && s[0] == '-' then -(Magnitude(s[1..]) as int)
  else if |s| > 0 && s[0] == '+' then Magnitude(s[1..])
  else Magnitude(s)
}
// String(value ?? 0): `str` is JavaScript String(), taken as given for non-strings.
function Fix(v: J, str: J -> string): int { if v.JU? || v.JN? then ParseFixed("0") else if v.JS? then ParseFixed(v.s) else ParseFixed(str(v)) }
function Text(v: J, str: J -> string): string { if v.JS? then v.s else str(v) }
function TextOr(v: J, str: J -> string): string { if v.JU? || v.JN? then "" else Text(v, str) }
function MulFixed(a: int, b: int): int { TDiv(a * b, SCALE) }
function DivFixed(a: int, b: int): int { if b == 0 then 0 else TDiv(a * SCALE, b) }

// qs.slice(0, -places) + "." + qs.slice(-places), after padStart(places + 1, '0')
function PlaceDot(digits: string, places: int): string
  requires places != 0
{
  var qs := if |digits| >= places + 1 then digits else Zeros(places + 1 - |digits|) + digits;
  if places > 0 then qs[..|qs|-places] + "." + qs[|qs|-places..]
  else
    var k := if -places < |qs| then -places else |qs|;
    qs[..k] + "." + qs[k..]
}
function RoundedQuotient(abs: nat, divisor: nat, mode: string): nat
  requires divisor > 0
{
  var q := abs / divisor; var r := abs % divisor; var twice := r * 2;
  if mode == "truncate" then q
  else if mode == "half_even" then (if twice > divisor || (twice == divisor && q % 2 == 1) then q + 1 else q)
  else (if twice >= divisor then q + 1 else q)
}
function RoundStr(value: int, places: int, mode: string): string
  requires places <= 8
{
  var neg := value < 0;
  var abs: nat := if neg then -value else value;
  var q := RoundedQuotient(abs, Pow10(8 - places), mode);
  var result := if places == 0 then IntStr(q) else PlaceDot(IntStr(q), places);
  if neg && q != 0 then "-" + result else result
}
function Plain(value: int, places: int): string requires places <= 8 { RoundStr(value, places, "truncate") }

// ---------- strict dates, integer arithmetic ----------
function DaysFromCivil(y: int, m: int, d: int): int {
  var yy := y - (if m <= 2 then 1 else 0);
  var era := yy / 400;
  var yoe := yy - era * 400;
  var doy := (153 * (m + (if m > 2 then -3 else 9)) + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}
datatype Civil = Civil(y: int, m: int, d: int)
function CivilFromDays(z: int): Civil {
  var zz := z + 719468;
  var era := zz / 146097;
  var doe := zz - era * 146097;
  var yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
  var y := yoe + era * 400;
  var doy := doe - (365 * yoe + yoe / 4 - yoe / 100);
  var mp := (5 * doy + 2) / 153;
  var d := doy - (153 * mp + 2) / 5 + 1;
  var m := mp + (if mp < 10 then 3 else -9);
  Civil(y + (if m <= 2 then 1 else 0), m, d)
}
predicate IsoShape(s: string) {
  |s| == 10 && IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) && s[4] == '-' && IsDigit(s[5]) && IsDigit(s[6]) && s[7] == '-' && IsDigit(s[8]) && IsDigit(s[9])
}
function ParseIsoDay(v: J, str: J -> string): Opt<int> {
  var s := Trim(TextOr(v, str));
  if !IsoShape(s) then Nil else
    var y := DigitsVal(s[0..4]); var mo := DigitsVal(s[5..7]); var d := DigitsVal(s[8..10]);
    if mo < 1 || mo > 12 || d < 1 || d > 31 then Nil else
      var day := DaysFromCivil(y, mo, d);
      var back := CivilFromDays(day);
      if back.y != y || back.m != mo || back.d != d then Nil else Some(day)
}
function Pad(n: int, width: nat): string {
  var s := if n < 0 then "-" + IntStr(-n) else IntStr(n);
  if |s| >= width then s else Zeros(width - |s|) + s
}
function DayToIso(day: int): string { var c := CivilFromDays(day); Pad(c.y, 4) + "-" + Pad(c.m, 2) + "-" + Pad(c.d, 2) }

// ---------- output shapes ----------
datatype Rounding = Rounding(decimal_places: int, mode: string)
datatype Judgment = Judgment(field: string, reason: string, supplied: J)
datatype Judgments = Judgments(fields: seq<Judgment>, reason: string)
datatype Coverage = Coverage(tokens_in_circulation: string, reserve_total: string, eligible_reserve_total: string, coverage_ratio: Opt<string>,
  eligible_coverage_ratio: Opt<string>, surplus_or_shortfall: string, covered: Opt<bool>, circulation_positive: bool, reserve_empty: bool)
datatype ClassTotal = ClassTotal(asset_class: string, amount: string, pct_of_reserve: string, limit_pct: Opt<string>)
datatype Ineligible = Ineligible(index: int, component_id: J, asset_class: string, amount: string, reason: string)
datatype Breach = Breach(asset_class: string, amount: string, pct_of_reserve: string, limit_pct: string, excess_pct: string)
datatype Composition = Composition(eligible_asset_classes_declared: seq<string>, class_totals: seq<ClassTotal>, ineligible_components: seq<Ineligible>, ineligible_total: string, concentration_breaches: seq<Breach>)
datatype Custody = Custody(index: int, component_id: J, asset_class: string, custodian_type: Opt<string>, amount: string, reason: string)
datatype Segregation = Segregation(segregated_amount: string, segregation_pct: string, min_segregated_pct_applied: Opt<string>, min_segregated_pct_source: string,
  meets_declared_minimum: Opt<bool>, undeclared_custodian_components: seq<Custody>, acceptable_custodian_types_declared: seq<string>)
datatype Invalid = Invalid(index: int, supplied: Opt<string>)
datatype Missed = Missed(from_: string, to: string, gap_days: int, cadence_days: real, kind: string)
datatype Cadence = Cadence(cadence_days_declared: Opt<real>, window_start: Opt<string>, window_end: Opt<string>, disclosure_dates_ordered: seq<string>, invalid_disclosure_dates: seq<Invalid>, missed_periods: seq<Missed>)
// `raw` holds the integers behind the strings; it is not part of the comparison.
datatype Raw = Raw(circ: int, total: int, ineligible: int, segregated: int, segPct: int, minPct: Opt<int>, days: seq<int>)
datatype Done = Done(issuer_id: J, disclosure_ref: J, rules_version: J, as_of: J, token_type: Opt<string>, rounding: Rounding, judgment_required: Opt<Judgments>,
  coverage: Coverage, composition: Composition, segregation: Segregation, cadence: Cadence, rationale: seq<string>, raw: Raw)
datatype Result = TypeFault | RangeFault | Outside | Ok(d: Done)

// ---------- readings of the input ----------
function Rules(pp: J): J { Get(pp, "declared_rules") }
function Comps(pp: J): seq<J> { var c := Get(pp, "reserve_components"); if c.JA? then c.a else [] }
function ClassOf(c: J, str: J -> string): string { TextOr(Get(c, "asset_class"), str) }
function Amount(c: J, str: J -> string): int { Fix(Get(c, "amount"), str) }
function Strings(v: J, str: J -> string): seq<string> { if v.JA? then MapText(v.a, str) else [] }
function MapText(a: seq<J>, str: J -> string): (r: seq<string>)
  ensures |r| == |a| && forall i :: 0 <= i < |a| ==> r[i] == Text(a[i], str)
{ if |a| == 0 then [] else MapText(a[..|a|-1], str) + [Text(a[|a|-1], str)] }
function Places(pp: J): int {
  var v := Get(Get(pp, "rounding"), "decimal_places");
  if v.JNum? && v.r.Floor as real == v.r then v.r.Floor else 2
}
function Mode(pp: J): string {
  var v := Get(Get(pp, "rounding"), "mode");
  if v == JS("half_up") || v == JS("half_even") || v == JS("truncate") then v.s else "half_up"
}

// ---------- sums, in input order ----------
function Total(cs: seq<J>, str: J -> string): int { if |cs| == 0 then 0 else Total(cs[..|cs|-1], str) + Amount(cs[|cs|-1], str) }
function SegTotal(cs: seq<J>, str: J -> string): int {
  if |cs| == 0 then 0 else SegTotal(cs[..|cs|-1], str) + (if Get(cs[|cs|-1], "segregated") == JB(true) then Amount(cs[|cs|-1], str) else 0)
}
function ClassSum(cs: seq<J>, cls: string, str: J -> string): int {
  if |cs| == 0 then 0 else ClassSum(cs[..|cs|-1], cls, str) + (if ClassOf(cs[|cs|-1], str) == cls then Amount(cs[|cs|-1], str) else 0)
}
function ClassOrder(cs: seq<J>, str: J -> string): seq<string> {
  if |cs| == 0 then [] else
    var p := ClassOrder(cs[..|cs|-1], str); var c := ClassOf(cs[|cs|-1], str);
    if c in p then p else p + [c]
}
function Pct(part: int, total: int): int { if total > 0 then MulFixed(DivFixed(part, total), 100 * SCALE) else 0 }

function Outsiders(cs: seq<J>, eligible: seq<string>, places: int, str: J -> string): seq<Ineligible>
  requires places <= 8
{
  if |cs| == 0 then [] else
    var c := cs[|cs|-1];
    Outsiders(cs[..|cs|-1], eligible, places, str) +
    (if ClassOf(c, str) !in eligible then [Ineligible(|cs|-1, IdOf(c), ClassOf(c, str), Plain(Amount(c, str), places), "asset_class is not in the caller's declared eligible_asset_classes")] else [])
}
function IdOf(c: J): J { var v := Get(c, "component_id"); if v.JU? then JN else v }
// The tool re-reads the printed (already truncated) amounts to total the ineligible ones.
function PrintedSum(xs: seq<Ineligible>): int { if |xs| == 0 then 0 else PrintedSum(xs[..|xs|-1]) + ParseFixed(xs[|xs|-1].amount) }

function Insert(k: string, s: seq<string>): seq<string> { if |s| == 0 then [k] else if Less(k, s[0]) then [k] + s else [s[0]] + Insert(k, s[1..]) }
function SortKeys(s: seq<string>): seq<string> { if |s| == 0 then [] else Insert(s[|s|-1], SortKeys(s[..|s|-1])) }
function Limits(pp: J): J { var v := Get(Rules(pp), "concentration_limits"); if v.JO? then v else JO([], map[]) }
function ClassTotals(order: seq<string>, cs: seq<J>, limits: J, total: int, places: int, mode: string, str: J -> string): seq<ClassTotal>
  requires places <= 8
{
  if |order| == 0 then [] else
    var cls := order[|order|-1]; var t := ClassSum(cs, cls, str);
    ClassTotals(order[..|order|-1], cs, limits, total, places, mode, str) +
    [ClassTotal(cls, Plain(t, places), RoundStr(Pct(t, total), places, mode), if limits.JO? && cls in limits.keys then Some(Text(Get(limits, cls), str)) else Nil)]
}
function Breaches(keys: seq<string>, order: seq<string>, cs: seq<J>, limits: J, total: int, places: int, mode: string, str: J -> string): seq<Breach>
  requires places <= 8
{
  if |keys| == 0 then [] else
    var cls := keys[|keys|-1]; var t := ClassSum(cs, cls, str); var pct := Pct(t, total); var lim := Fix(Get(limits, cls), str);
    Breaches(keys[..|keys|-1], order, cs, limits, total, places, mode, str) +
    (if cls in order && pct > lim then [Breach(cls, Plain(t, places), RoundStr(pct, places, mode), RoundStr(lim, places, mode), RoundStr(pct - lim, places, mode))] else [])
}
function CustodianOf(c: J, str: J -> string): string { TextOr(Get(c, "custodian_type"), str) }
function Custodians(cs: seq<J>, ok: seq<string>, places: int, str: J -> string): seq<Custody>
  requires places <= 8
{
  if |cs| == 0 then [] else
    var c := cs[|cs|-1]; var ct := CustodianOf(c, str);
    Custodians(cs[..|cs|-1], ok, places, str) +
    (if ct !in ok then [Custody(|cs|-1, IdOf(c), ClassOf(c, str), if ct == "" then Nil else Some(ct), Plain(Amount(c, str), places),
      if ct == "" then "no custodian_type was supplied for this component" else "custodian_type is not one the caller declared acceptable")] else [])
}

function Dates(pp: J): seq<J> { var v := Get(pp, "disclosure_dates"); if v.JA? then v.a else [] }
function BadDates(ds: seq<J>, str: J -> string): seq<Invalid> {
  if |ds| == 0 then [] else
    var s := ds[|ds|-1];
    BadDates(ds[..|ds|-1], str) + (if ParseIsoDay(s, str).Nil? then [Invalid(|ds|-1, if s.JU? then Nil else Some(Text(s, str)))] else [])
}
function InsertDay(x: int, s: seq<int>): seq<int> { if |s| == 0 || x < s[0] then [x] + s else if x == s[0] then s else [s[0]] + InsertDay(x, s[1..]) }
function OrderedDays(ds: seq<J>, str: J -> string): seq<int> {
  if |ds| == 0 then [] else
    var p := OrderedDays(ds[..|ds|-1], str); var d := ParseIsoDay(ds[|ds|-1], str);
    if d.Some? then InsertDay(d.x, p) else p
}
function Gap(a: int, b: int, cadence: real, kind: string): seq<Missed> {
  if (b - a) as real > cadence then [Missed(DayToIso(a), DayToIso(b), b - a, cadence, kind)] else []
}
function Between(days: seq<int>, cadence: real): seq<Missed> {
  if |days| < 2 then [] else Between(days[..|days|-1], cadence) + Gap(days[|days|-2], days[|days|-1], cadence, "between_publications")
}
function MissedPeriods(days: seq<int>, ws: Opt<int>, we: Opt<int>, cadence: real): seq<Missed> {
  (if ws.Some? && |days| > 0 then Gap(ws.x, days[0], cadence, "window_open_to_first_publication") else [])
  + Between(days, cadence)
  + (if we.Some? && |days| > 0 then Gap(days[|days|-1], we.x, cadence, "last_publication_to_window_close") else [])
  + (if |days| == 0 && ws.Some? && we.Some? then Gap(ws.x, we.x, cadence, "no_publication_in_window") else [])
}

// ---------- parts of the result ----------
function CoverageOf(circ: int, total: int, inel: int, n: nat, places: int, mode: string): Coverage
  requires places <= 8 && (circ > 0 ==> places <= 6)
{
  var pos := circ > 0;
  Coverage(Plain(circ, places), Plain(total, places), Plain(total - inel, places),
    if pos then Some(RoundStr(DivFixed(total, circ), places + 2, mode)) else Nil,
    if pos then Some(RoundStr(DivFixed(total - inel, circ), places + 2, mode)) else Nil,
    Plain(total - circ, places), if pos then Some(total >= circ) else Nil, pos, n == 0 || total <= 0)
}
function Declared(v: J, str: J -> string): bool { !v.JU? && !v.JN? && Trim(Text(v, str)) != "" }
function MinPct(pp: J, str: J -> string): Opt<string> {
  var v := Get(Rules(pp), "min_segregated_pct");
  if Declared(v, str) then Some(Text(v, str)) else if Get(pp, "token_type") == JS("EMT") then Some("30") else Nil
}
function Judge(pp: J, str: J -> string): seq<Judgment> {
  var tt := Get(pp, "token_type");
  var el := Get(Rules(pp), "eligible_asset_classes");
  var mn := Get(Rules(pp), "min_segregated_pct");
  var cd := Get(Rules(pp), "cadence_days");
  (if tt == JS("EMT") || tt == JS("ART") then [] else [Judgment("token_type", "token_type must be declared as \"ART\" (asset-referenced token) or \"EMT\" (e-money token). It carries no default: the EMT minimum segregated percentage is applied only to an e-money token, and guessing the token type would silently apply or withhold that minimum.", if tt.JU? then JN else tt)])
  + (if el.JA? && |el.a| > 0 then [] else [Judgment("declared_rules.eligible_asset_classes", "No eligible asset classes were declared, so no component can be judged eligible or ineligible. This kernel ships no eligible-asset table and will not supply one: the list is the reader's, transcribed from the terms the issuer is being held to.", if el.JU? then JN else el)])
  + (if !Declared(mn, str) && tt != JS("EMT") then [Judgment("declared_rules.min_segregated_pct", "No minimum segregated percentage was declared and the token is not an e-money token, so no default applies. The 30% figure is an e-money-token rule and applying it to an asset-referenced token would be an invented threshold, not a check.", if mn.JU? then JN else mn)] else [])
}
function CadenceJudgment(raw: J): Judgment {
  Judgment("declared_rules.cadence_days", "No publication cadence was declared, so no gap can be measured. The cadence is a caller input on purpose: it is the term the reader is holding the issuer to, and encoding one here would be a bundled rule that goes silently false when it changes.", if raw.JU? then JN else raw)
}
function Plural(n: nat, one: string, many: string): string { if n == 1 then one else many }
function Rationale(d: Raw, n: nat, classes: nat, eligibleDeclared: bool, inel: nat, breaches: nat, limitsDeclared: bool, minText: Opt<string>, declared: bool, custodians: bool, undeclared: nat, cadence: Opt<real>, missed: nat, places: int, mode: string, str: J -> string): seq<string>
  requires places <= 8
{
  [if d.circ > 0 then "Reserve total of " + Plain(d.total, places) + " checked against " + Plain(d.circ, places) + " of tokens in circulation."
   else "Tokens in circulation is zero or negative, so the coverage ratio is undefined and is reported as null by the finite gate, not as zero.",
   if n == 0 || d.total <= 0 then "The reserve is empty or totals zero at the values supplied, so the entire amount in circulation is a shortfall."
   else "The reserve carries " + IntStr(n) + " declared component" + Plural(n, "", "s") + " across " + IntStr(classes) + " asset class" + Plural(classes, "", "es") + ".",
   if !eligibleDeclared then "No eligible asset classes were declared, so composition was not judged."
   else if inel == 0 then "Every component sits inside the declared eligible asset classes."
   else if inel == 1 then "1 component falls outside the declared eligible classes and is listed on its own; its amount remains inside the reserve total, because excluding it would flatter the coverage figure."
   else IntStr(inel) + " components fall outside the declared eligible classes and are listed individually; their amounts remain inside the reserve total, because excluding them would flatter the coverage figure.",
   if breaches == 1 then "1 asset class exceeds the declared concentration limit, named with its excess."
   else if breaches > 0 then IntStr(breaches) + " asset classes exceed the declared concentration limit, each named with its excess."
   else if limitsDeclared then "No declared concentration limit is exceeded." else "No concentration limits were declared, so no limit was tested.",
   if minText.Nil? then "No minimum segregated percentage applies: none was declared and the token is not an e-money token, so no default was invented."
   else "Segregated proportion is " + RoundStr(d.segPct, places, mode) + "% against a minimum of " + minText.x + "% (" + (if declared then "declared by the caller" else "the e-money-token default, applied only because the caller declared nothing") + ").",
   if !custodians then "No acceptable custodian types were declared, so custodian type was not tested."
   else if undeclared == 0 then "Every component sits with a custodian type the caller declared acceptable."
   else if undeclared == 1 then "1 component sits with a custodian type the caller did not declare acceptable, and is named."
   else IntStr(undeclared) + " components sit with a custodian type the caller did not declare acceptable, each named.",
   if cadence.Nil? then "No cadence was declared, so publication gaps were not measured."
   else if missed == 0 then "Every interval between publications is within the declared " + str(JNum(cadence.x)) + "-day cadence."
   else if missed == 1 then "1 period ran longer than the declared " + str(JNum(cadence.x)) + "-day cadence with no publication, named with its dates."
   else IntStr(missed) + " periods ran longer than the declared " + str(JNum(cadence.x)) + "-day cadence with no publication, each named with its dates.",
   "Every verdict above is against the rules supplied with this run. It is not a determination that the issuer complies, not legal advice, and not a submission."]
}

predicate Nullish(v: J) { v.JU? || v.JN? }
function Circ(pp: J, str: J -> string): int { Fix(Get(pp, "tokens_in_circulation"), str) }
function Window(pp: J): J { if Nullish(Get(pp, "window_end")) then Get(pp, "as_of") else Get(pp, "window_end") }
function Cad(pp: J, num: J -> Opt<real>): Opt<real> {
  var v := Get(Rules(pp), "cadence_days");
  if Nullish(v) then Nil else if num(v).Some? && num(v).x > 0.0 then num(v) else Nil
}
function OrNull(v: J): J { if v.JU? then JN else v }

function LimitKeys(pp: J): seq<string> { Limits(pp).keys }
method CustodyPart(pp: J, str: J -> string, places: int) returns (und: seq<Custody>)
  requires places <= 8
  ensures forall i :: 0 <= i < |Comps(pp)| && |Strings(Get(Rules(pp), "acceptable_custodian_types"), str)| > 0 && CustodianOf(Comps(pp)[i], str) !in Strings(Get(Rules(pp), "acceptable_custodian_types"), str) ==> exists x :: x in und && x.index == i
  ensures forall x :: x in und ==> 0 <= x.index < |Comps(pp)| && CustodianOf(Comps(pp)[x.index], str) !in Strings(Get(Rules(pp), "acceptable_custodian_types"), str) && |Strings(Get(Rules(pp), "acceptable_custodian_types"), str)| > 0
{
  var cs := Comps(pp);
  var ok := Strings(Get(Rules(pp), "acceptable_custodian_types"), str);
  und := if |ok| > 0 then Custodians(cs, ok, places, str) else [];
  if |ok| > 0 { CustodianFacts(cs, ok, places, str); }
}
method CompositionPart(pp: J, str: J -> string, places: int, mode: string, total: int) returns (c: Composition, inelTotal: int)
  requires places <= 8
  ensures forall i :: 0 <= i < |Comps(pp)| && |Strings(Get(Rules(pp), "eligible_asset_classes"), str)| > 0 && ClassOf(Comps(pp)[i], str) !in Strings(Get(Rules(pp), "eligible_asset_classes"), str) ==> exists x :: x in c.ineligible_components && x.index == i
  ensures forall x :: x in c.ineligible_components ==> 0 <= x.index < |Comps(pp)| && ClassOf(Comps(pp)[x.index], str) !in Strings(Get(Rules(pp), "eligible_asset_classes"), str) && |Strings(Get(Rules(pp), "eligible_asset_classes"), str)| > 0
  ensures inelTotal == PrintedSum(c.ineligible_components) && c.ineligible_total == Plain(inelTotal, places)
  ensures forall k :: k in LimitKeys(pp) && k in ClassOrder(Comps(pp), str) && Pct(ClassSum(Comps(pp), k, str), total) > Fix(Get(Limits(pp), k), str) ==> exists b :: b in c.concentration_breaches && b.asset_class == k
  ensures forall b :: b in c.concentration_breaches ==> b.asset_class in LimitKeys(pp) && b.asset_class in ClassOrder(Comps(pp), str) && Pct(ClassSum(Comps(pp), b.asset_class, str), total) > Fix(Get(Limits(pp), b.asset_class), str)
  ensures |c.class_totals| == |ClassOrder(Comps(pp), str)| && forall i :: 0 <= i < |c.class_totals| ==> c.class_totals[i].asset_class == ClassOrder(Comps(pp), str)[i] && c.class_totals[i].amount == Plain(ClassSum(Comps(pp), ClassOrder(Comps(pp), str)[i], str), places)
{
  var cs := Comps(pp);
  var eligible := Strings(Get(Rules(pp), "eligible_asset_classes"), str);
  var inel := if |eligible| > 0 then Outsiders(cs, eligible, places, str) else [];
  inelTotal := PrintedSum(inel);
  var order := ClassOrder(cs, str);
  var limits := Limits(pp);
  var keys := SortKeys(limits.keys);
  var classTotals := ClassTotals(order, cs, limits, total, places, mode, str);
  var breaches := Breaches(keys, order, cs, limits, total, places, mode, str);
  c := Composition(eligible, classTotals, inel, Plain(inelTotal, places), breaches);
  if |eligible| > 0 { OutsiderFacts(cs, eligible, places, str); }
  BreachFacts(keys, order, cs, limits, total, places, mode, str);
  SortFacts(limits.keys);
  ClassFacts(order, cs, limits, total, places, mode, str);
}
method TwinCompute(pp: J, str: J -> string, num: J -> Opt<real>) returns (o: Result)
  ensures o.TypeFault? <==> pp.JU? || pp.JN?
  ensures o.Outside? <==> !Nullish(pp) && Places(pp) < -1000
  ensures o.RangeFault? <==> !Nullish(pp) && Places(pp) >= -1000 && (Places(pp) > 8 || (Circ(pp, str) > 0 && Places(pp) > 6))
  ensures o.Ok? ==> o.d.raw.circ == Circ(pp, str) && o.d.raw.total == Total(Comps(pp), str) && o.d.raw.segregated == SegTotal(Comps(pp), str)
  ensures o.Ok? && |Comps(pp)| == 2 ==> o.d.raw.total == Amount(Comps(pp)[0], str) + Amount(Comps(pp)[1], str) && o.d.raw.segregated == (if Get(Comps(pp)[0], "segregated") == JB(true) then Amount(Comps(pp)[0], str) else 0) + (if Get(Comps(pp)[1], "segregated") == JB(true) then Amount(Comps(pp)[1], str) else 0)
  ensures o.Ok? ==> (o.d.coverage.circulation_positive <==> o.d.raw.circ > 0) && o.d.coverage.covered == (if o.d.raw.circ > 0 then Some(o.d.raw.total >= o.d.raw.circ) else Nil)
  ensures o.Ok? ==> (o.d.coverage.reserve_empty <==> |Comps(pp)| == 0 || o.d.raw.total <= 0)
  ensures o.Ok? && o.d.rounding.decimal_places <= 8 ==> o.d.coverage.reserve_total == Plain(o.d.raw.total, o.d.rounding.decimal_places) && o.d.coverage.tokens_in_circulation == Plain(o.d.raw.circ, o.d.rounding.decimal_places) && o.d.coverage.surplus_or_shortfall == Plain(o.d.raw.total - o.d.raw.circ, o.d.rounding.decimal_places) && o.d.coverage.eligible_reserve_total == Plain(o.d.raw.total - o.d.raw.ineligible, o.d.rounding.decimal_places)
  ensures o.Ok? && o.d.raw.circ > 0 && o.d.rounding.decimal_places <= 6 ==> o.d.coverage.coverage_ratio == Some(RoundStr(TDiv(o.d.raw.total * 100000000, o.d.raw.circ), o.d.rounding.decimal_places + 2, o.d.rounding.mode)) && o.d.coverage.eligible_coverage_ratio == Some(RoundStr(TDiv((o.d.raw.total - o.d.raw.ineligible) * 100000000, o.d.raw.circ), o.d.rounding.decimal_places + 2, o.d.rounding.mode))
  ensures o.Ok? && o.d.raw.circ <= 0 ==> o.d.coverage.coverage_ratio.Nil? && o.d.coverage.eligible_coverage_ratio.Nil?
  ensures o.Ok? ==> (o.d.token_type == Some("EMT") <==> Get(pp, "token_type") == JS("EMT")) && (o.d.token_type == Some("ART") <==> Get(pp, "token_type") == JS("ART")) && (o.d.token_type.Nil? <==> Get(pp, "token_type") != JS("EMT") && Get(pp, "token_type") != JS("ART"))
  ensures o.Ok? ==> o.d.rounding.decimal_places <= 8 && o.d.rounding.decimal_places == Places(pp) && o.d.rounding.mode in ["half_up", "half_even", "truncate"] && (Get(Get(pp, "rounding"), "mode") == JS("half_even") ==> o.d.rounding.mode == "half_even") && (Get(Get(pp, "rounding"), "mode") == JS("truncate") ==> o.d.rounding.mode == "truncate")
  ensures o.Ok? ==> o.d.raw.segPct == (if o.d.raw.total > 0 then TDiv(TDiv(o.d.raw.segregated * 100000000, o.d.raw.total) * (100 * 100000000), 100000000) else 0)
  ensures o.Ok? ==> (o.d.segregation.min_segregated_pct_source == "caller_declared" <==> Declared(Get(Rules(pp), "min_segregated_pct"), str)) && (o.d.segregation.min_segregated_pct_source == "default_emt_30" <==> !Declared(Get(Rules(pp), "min_segregated_pct"), str) && Get(pp, "token_type") == JS("EMT"))
  ensures o.Ok? && o.d.segregation.min_segregated_pct_source == "default_emt_30" ==> o.d.segregation.min_segregated_pct_applied == Some("30")
  ensures o.Ok? ==> o.d.segregation.min_segregated_pct_applied == MinPct(pp, str) && o.d.segregation.meets_declared_minimum == (if MinPct(pp, str).Nil? then Nil else Some(o.d.raw.segPct >= ParseFixed(MinPct(pp, str).x)))
  ensures o.Ok? ==> forall i :: 0 <= i < |Comps(pp)| && |Strings(Get(Rules(pp), "acceptable_custodian_types"), str)| > 0 && CustodianOf(Comps(pp)[i], str) !in Strings(Get(Rules(pp), "acceptable_custodian_types"), str) ==> exists x :: x in o.d.segregation.undeclared_custodian_components && x.index == i
  ensures o.Ok? ==> forall x :: x in o.d.segregation.undeclared_custodian_components ==> 0 <= x.index < |Comps(pp)| && CustodianOf(Comps(pp)[x.index], str) !in Strings(Get(Rules(pp), "acceptable_custodian_types"), str) && |Strings(Get(Rules(pp), "acceptable_custodian_types"), str)| > 0
  ensures o.Ok? ==> forall i :: 0 <= i < |Comps(pp)| && |Strings(Get(Rules(pp), "eligible_asset_classes"), str)| > 0 && ClassOf(Comps(pp)[i], str) !in Strings(Get(Rules(pp), "eligible_asset_classes"), str) ==> exists x :: x in o.d.composition.ineligible_components && x.index == i
  ensures o.Ok? ==> forall x :: x in o.d.composition.ineligible_components ==> 0 <= x.index < |Comps(pp)| && ClassOf(Comps(pp)[x.index], str) !in Strings(Get(Rules(pp), "eligible_asset_classes"), str) && |Strings(Get(Rules(pp), "eligible_asset_classes"), str)| > 0
  ensures o.Ok? ==> o.d.raw.ineligible == PrintedSum(o.d.composition.ineligible_components) && o.d.rounding.decimal_places <= 8 && o.d.composition.ineligible_total == Plain(o.d.raw.ineligible, o.d.rounding.decimal_places)
  ensures o.Ok? ==> forall k :: k in LimitKeys(pp) && k in ClassOrder(Comps(pp), str) && Pct(ClassSum(Comps(pp), k, str), o.d.raw.total) > Fix(Get(Limits(pp), k), str) ==> exists b :: b in o.d.composition.concentration_breaches && b.asset_class == k
  ensures o.Ok? ==> forall b :: b in o.d.composition.concentration_breaches ==> b.asset_class in LimitKeys(pp) && b.asset_class in ClassOrder(Comps(pp), str) && Pct(ClassSum(Comps(pp), b.asset_class, str), o.d.raw.total) > Fix(Get(Limits(pp), b.asset_class), str)
  ensures o.Ok? ==> |o.d.composition.class_totals| == |ClassOrder(Comps(pp), str)| && forall i :: 0 <= i < |o.d.composition.class_totals| ==> o.d.composition.class_totals[i].asset_class == ClassOrder(Comps(pp), str)[i] && o.d.rounding.decimal_places <= 8 && o.d.composition.class_totals[i].amount == Plain(ClassSum(Comps(pp), ClassOrder(Comps(pp), str)[i], str), o.d.rounding.decimal_places)
  ensures o.Ok? ==> o.d.cadence.cadence_days_declared == Cad(pp, num)
  ensures o.Ok? ==> forall i :: 0 <= i < |Dates(pp)| && ParseIsoDay(Dates(pp)[i], str).Nil? ==> exists x :: x in o.d.cadence.invalid_disclosure_dates && x.index == i
  ensures o.Ok? ==> forall x :: x in o.d.cadence.invalid_disclosure_dates ==> 0 <= x.index < |Dates(pp)| && ParseIsoDay(Dates(pp)[x.index], str).Nil?
  ensures o.Ok? ==> (forall i, j :: 0 <= i < j < |o.d.raw.days| ==> o.d.raw.days[i] < o.d.raw.days[j]) && forall x :: x in o.d.raw.days <==> ParsedDay(Dates(pp), str, x)
  ensures o.Ok? && Cad(pp, num).Nil? ==> |o.d.cadence.missed_periods| == 0
  ensures o.Ok? && Cad(pp, num).Some? ==> forall m :: m in o.d.cadence.missed_periods ==> m.gap_days as real > Cad(pp, num).x && m.cadence_days == Cad(pp, num).x
  ensures o.Ok? && Cad(pp, num).Some? ==> forall i :: LongGapAt(o.d.raw.days, i, Cad(pp, num).x) ==> Reported(o.d.cadence.missed_periods, GapAt(o.d.raw.days, i))
  ensures o.Ok? && Cad(pp, num).Some? ==> o.d.cadence.missed_periods == MissedPeriods(o.d.raw.days, ParseIsoDay(Get(pp, "window_start"), str), ParseIsoDay(Window(pp), str), Cad(pp, num).x)
  ensures o.Ok? ==> (o.d.judgment_required.Nil? <==> (Get(pp, "token_type") == JS("EMT") || Get(pp, "token_type") == JS("ART")) && |Strings(Get(Rules(pp), "eligible_asset_classes"), str)| > 0 && (Declared(Get(Rules(pp), "min_segregated_pct"), str) || Get(pp, "token_type") == JS("EMT")) && Cad(pp, num).Some?)
{
  hide Plain, RoundStr, ParseFixed, Fix, Rationale, Judge, Total, SegTotal, ClassOrder, ParseIsoDay, TDiv, Trim, Strings, Outsiders, ClassSum;
  if pp.JU? || pp.JN? { return TypeFault; }
  var places := Places(pp);
  if places < -1000 { return Outside; }
  var circ := Circ(pp, str);
  if places > 8 || (circ > 0 && places > 6) { return RangeFault; }
  var mode := Mode(pp);
  var cs := Comps(pp);
  var total := Total(cs, str);
  var rules := Rules(pp);
  var comp, inelTotal := CompositionPart(pp, str, places, mode, total);
  var eligible := comp.eligible_asset_classes_declared;
  var inel := comp.ineligible_components;
  var order := ClassOrder(cs, str);
  var limits := Limits(pp);
  var breaches := comp.concentration_breaches;
  var seg := SegTotal(cs, str);
  var segPct := Pct(seg, total);
  var minText := MinPct(pp, str);
  var minDeclared := Declared(Get(rules, "min_segregated_pct"), str);
  var source := if minDeclared then "caller_declared" else if Get(pp, "token_type") == JS("EMT") then "default_emt_30" else "not_declared";
  var minFixed := if minText.Some? then Some(ParseFixed(minText.x)) else Nil;
  var meets := if minFixed.Some? then Some(segPct >= minFixed.x) else Nil;
  var ok := Strings(Get(rules, "acceptable_custodian_types"), str);
  var und := CustodyPart(pp, str, places);
  var cadence, days := CadencePart(pp, str, num);
  var cad := cadence.cadence_days_declared;
  var missed := cadence.missed_periods;
  JudgeFacts(pp, str);
  var judged := Judge(pp, str) + (if cad.Some? then [] else [CadenceJudgment(Get(rules, "cadence_days"))]);
  var jr := if |judged| == 0 then Nil else Some(Judgments(judged, "One or more declared rules were absent, so the corresponding check was not performed. An absent rule is reported as unresolved, never defaulted into a pass."));
  var tt := if Get(pp, "token_type") == JS("EMT") then Some("EMT") else if Get(pp, "token_type") == JS("ART") then Some("ART") else Nil;
  var raw := Raw(circ, total, inelTotal, seg, segPct, minFixed, days);
  var rationale := Rationale(raw, |cs|, |order|, |eligible| > 0, |inel|, |breaches|, |limits.keys| > 0, minText, minDeclared, |ok| > 0, |und|, cad, |missed|, places, mode, str);
  o := Ok(Done(OrNull(Get(pp, "issuer_id")), OrNull(Get(pp, "disclosure_ref")), OrNull(Get(pp, "rules_version")), OrNull(Get(pp, "as_of")), tt, Rounding(places, mode), jr,
    CoverageOf(circ, total, inelTotal, |cs|, places, mode),
    comp,
    Segregation(Plain(seg, places), RoundStr(segPct, places, mode), minText, source, meets, und, ok),
    cadence,
    rationale, raw));
  if |cs| == 2 { TwoSums(cs, str); }
}
method CadencePart(pp: J, str: J -> string, num: J -> Opt<real>) returns (c: Cadence, days: seq<int>)
  ensures c.cadence_days_declared == Cad(pp, num)
  ensures forall i :: 0 <= i < |Dates(pp)| && ParseIsoDay(Dates(pp)[i], str).Nil? ==> exists x :: x in c.invalid_disclosure_dates && x.index == i
  ensures forall x :: x in c.invalid_disclosure_dates ==> 0 <= x.index < |Dates(pp)| && ParseIsoDay(Dates(pp)[x.index], str).Nil?
  ensures (forall i, j :: 0 <= i < j < |days| ==> days[i] < days[j]) && forall x :: x in days <==> ParsedDay(Dates(pp), str, x)
  ensures Cad(pp, num).Nil? ==> |c.missed_periods| == 0
  ensures Cad(pp, num).Some? ==> forall m :: m in c.missed_periods ==> m.gap_days as real > Cad(pp, num).x && m.cadence_days == Cad(pp, num).x
  ensures Cad(pp, num).Some? ==> forall i :: LongGapAt(days, i, Cad(pp, num).x) ==> Reported(c.missed_periods, GapAt(days, i))
  ensures Cad(pp, num).Some? ==> c.missed_periods == MissedPeriods(days, ParseIsoDay(Get(pp, "window_start"), str), ParseIsoDay(Window(pp), str), Cad(pp, num).x)
{
  var cad := Cad(pp, num);
  var ds := Dates(pp);
  var bad := BadDates(ds, str);
  days := OrderedDays(ds, str);
  var ws := ParseIsoDay(Get(pp, "window_start"), str);
  var we := ParseIsoDay(Window(pp), str);
  var missed := if cad.Some? then MissedPeriods(days, ws, we, cad.x) else [];
  c := Cadence(cad, if ws.Some? then Some(DayToIso(ws.x)) else Nil, if we.Some? then Some(DayToIso(we.x)) else Nil, DayList(days), bad, missed);
  BadFacts(ds, str);
  DayFacts(ds, str);
  if cad.Some? { MissedFacts(days, ws, we, cad.x); }
}
lemma JudgeFacts(pp: J, str: J -> string)
  ensures |Judge(pp, str)| == 0 <==> (Get(pp, "token_type") == JS("EMT") || Get(pp, "token_type") == JS("ART")) && |Strings(Get(Rules(pp), "eligible_asset_classes"), str)| > 0 && (Declared(Get(Rules(pp), "min_segregated_pct"), str) || Get(pp, "token_type") == JS("EMT"))
{
}
function GapAt(days: seq<int>, i: int): int { if 0 < i < |days| then days[i] - days[i-1] else 0 }
predicate LongGapAt(days: seq<int>, i: int, c: real) { 0 < i < |days| && GapAt(days, i) as real > c }
predicate Reported(ms: seq<Missed>, gap: int) { exists m :: m in ms && m.gap_days == gap && m.kind == "between_publications" }
function DayList(days: seq<int>): seq<string> { if |days| == 0 then [] else [DayToIso(days[0])] + DayList(days[1..]) }

lemma TwoSums(cs: seq<J>, str: J -> string)
  requires |cs| == 2
  ensures Total(cs, str) == Amount(cs[0], str) + Amount(cs[1], str)
  ensures SegTotal(cs, str) == (if Get(cs[0], "segregated") == JB(true) then Amount(cs[0], str) else 0) + (if Get(cs[1], "segregated") == JB(true) then Amount(cs[1], str) else 0)
{
  assert cs[..1][..0] == [];
  assert Total(cs[..1], str) == Amount(cs[0], str);
}
lemma OutsiderFacts(cs: seq<J>, el: seq<string>, places: int, str: J -> string)
  requires places <= 8
  ensures forall i :: 0 <= i < |cs| && ClassOf(cs[i], str) !in el ==> exists x :: x in Outsiders(cs, el, places, str) && x.index == i
  ensures forall x :: x in Outsiders(cs, el, places, str) ==> 0 <= x.index < |cs| && ClassOf(cs[x.index], str) !in el
{
  if |cs| > 0 {
    var p := cs[..|cs|-1];
    OutsiderFacts(p, el, places, str);
    var all := Outsiders(cs, el, places, str);
    forall i | 0 <= i < |cs| && ClassOf(cs[i], str) !in el ensures exists x :: x in all && x.index == i {
      if i < |p| { assert p[i] == cs[i]; var x :| x in Outsiders(p, el, places, str) && x.index == i; assert x in all; }
      else { assert all[|all|-1].index == i; }
    }
  }
}
lemma CustodianFacts(cs: seq<J>, ok: seq<string>, places: int, str: J -> string)
  requires places <= 8
  ensures forall i :: 0 <= i < |cs| && CustodianOf(cs[i], str) !in ok ==> exists x :: x in Custodians(cs, ok, places, str) && x.index == i
  ensures forall x :: x in Custodians(cs, ok, places, str) ==> 0 <= x.index < |cs| && CustodianOf(cs[x.index], str) !in ok
{
  if |cs| > 0 {
    var p := cs[..|cs|-1];
    CustodianFacts(p, ok, places, str);
    var all := Custodians(cs, ok, places, str);
    forall i | 0 <= i < |cs| && CustodianOf(cs[i], str) !in ok ensures exists x :: x in all && x.index == i {
      if i < |p| { assert p[i] == cs[i]; var x :| x in Custodians(p, ok, places, str) && x.index == i; assert x in all; }
      else { assert all[|all|-1].index == i; }
    }
  }
}
lemma BreachFacts(keys: seq<string>, order: seq<string>, cs: seq<J>, limits: J, total: int, places: int, mode: string, str: J -> string)
  requires places <= 8
  ensures forall k :: k in keys && k in order && Pct(ClassSum(cs, k, str), total) > Fix(Get(limits, k), str) ==> exists b :: b in Breaches(keys, order, cs, limits, total, places, mode, str) && b.asset_class == k
  ensures forall b :: b in Breaches(keys, order, cs, limits, total, places, mode, str) ==> b.asset_class in keys && b.asset_class in order && Pct(ClassSum(cs, b.asset_class, str), total) > Fix(Get(limits, b.asset_class), str)
{
  if |keys| > 0 {
    var p := keys[..|keys|-1];
    assert keys == p + [keys[|keys|-1]];
    BreachFacts(p, order, cs, limits, total, places, mode, str);
    var all := Breaches(keys, order, cs, limits, total, places, mode, str);
    forall k | k in keys && k in order && Pct(ClassSum(cs, k, str), total) > Fix(Get(limits, k), str) ensures exists b :: b in all && b.asset_class == k {
      if k in p { var b :| b in Breaches(p, order, cs, limits, total, places, mode, str) && b.asset_class == k; assert b in all; }
      else { assert all[|all|-1].asset_class == k; }
    }
  }
}
lemma InsertMembers(k: string, s: seq<string>)
  ensures forall x :: x in Insert(k, s) <==> x == k || x in s
{
  if |s| > 0 { InsertMembers(k, s[1..]); assert s == [s[0]] + s[1..]; }
}
lemma SortFacts(s: seq<string>)
  ensures forall x :: x in SortKeys(s) <==> x in s
{
  if |s| > 0 { SortFacts(s[..|s|-1]); InsertMembers(s[|s|-1], SortKeys(s[..|s|-1])); assert s == s[..|s|-1] + [s[|s|-1]]; }
}
lemma ClassFacts(order: seq<string>, cs: seq<J>, limits: J, total: int, places: int, mode: string, str: J -> string)
  requires places <= 8
  ensures |ClassTotals(order, cs, limits, total, places, mode, str)| == |order|
  ensures forall i :: 0 <= i < |order| ==> ClassTotals(order, cs, limits, total, places, mode, str)[i].asset_class == order[i] && ClassTotals(order, cs, limits, total, places, mode, str)[i].amount == Plain(ClassSum(cs, order[i], str), places)
{
  if |order| > 0 { ClassFacts(order[..|order|-1], cs, limits, total, places, mode, str); }
}
lemma BadFacts(ds: seq<J>, str: J -> string)
  ensures forall i :: 0 <= i < |ds| && ParseIsoDay(ds[i], str).Nil? ==> exists x :: x in BadDates(ds, str) && x.index == i
  ensures forall x :: x in BadDates(ds, str) ==> 0 <= x.index < |ds| && ParseIsoDay(ds[x.index], str).Nil?
{
  if |ds| > 0 {
    var p := ds[..|ds|-1];
    BadFacts(p, str);
    var all := BadDates(ds, str);
    forall i | 0 <= i < |ds| && ParseIsoDay(ds[i], str).Nil? ensures exists x :: x in all && x.index == i {
      if i < |p| { assert p[i] == ds[i]; var x :| x in BadDates(p, str) && x.index == i; assert x in all; }
      else { assert all[|all|-1].index == i; }
    }
  }
}
predicate Increasing(s: seq<int>) { forall i, j :: 0 <= i < j < |s| ==> s[i] < s[j] }
lemma InsertDayFacts(x: int, s: seq<int>)
  requires Increasing(s)
  ensures Increasing(InsertDay(x, s))
  ensures forall y :: y in InsertDay(x, s) <==> y == x || y in s
{
  if |s| > 0 && x > s[0] {
    InsertDayFacts(x, s[1..]);
    assert s == [s[0]] + s[1..];
    var r := InsertDay(x, s[1..]);
    forall j | 0 <= j < |r| ensures s[0] < r[j] { assert r[j] in r; }
  }
}
predicate ParsedDay(ds: seq<J>, str: J -> string, x: int) { exists i :: 0 <= i < |ds| && ParseIsoDay(ds[i], str) == Some(x) }
lemma ParsedDaySnoc(ds: seq<J>, str: J -> string, x: int)
  requires |ds| > 0
  ensures ParsedDay(ds, str, x) <==> ParsedDay(ds[..|ds|-1], str, x) || ParseIsoDay(ds[|ds|-1], str) == Some(x)
{
  hide ParseIsoDay;
  var p := ds[..|ds|-1];
  if ParsedDay(ds, str, x) {
    var i :| 0 <= i < |ds| && ParseIsoDay(ds[i], str) == Some(x);
    if i < |p| { assert p[i] == ds[i]; }
  }
  if ParsedDay(p, str, x) {
    var i :| 0 <= i < |p| && ParseIsoDay(p[i], str) == Some(x);
    assert ds[i] == p[i];
  }
}
lemma DayFacts(ds: seq<J>, str: J -> string)
  ensures Increasing(OrderedDays(ds, str))
  ensures forall x :: x in OrderedDays(ds, str) <==> ParsedDay(ds, str, x)
{
  hide ParseIsoDay;
  if |ds| > 0 {
    var p := ds[..|ds|-1];
    DayFacts(p, str);
    var d := ParseIsoDay(ds[|ds|-1], str);
    if d.Some? { InsertDayFacts(d.x, OrderedDays(p, str)); }
    forall x ensures x in OrderedDays(ds, str) <==> ParsedDay(ds, str, x) { ParsedDaySnoc(ds, str, x); }
  }
}
lemma BetweenFacts(days: seq<int>, c: real)
  ensures forall m :: m in Between(days, c) ==> m.gap_days as real > c && m.cadence_days == c
  ensures forall i :: LongGapAt(days, i, c) ==> Reported(Between(days, c), GapAt(days, i))
{
  if |days| >= 2 {
    var p := days[..|days|-1];
    BetweenFacts(p, c);
    var all := Between(days, c);
    forall i | LongGapAt(days, i, c) ensures Reported(all, GapAt(days, i)) {
      if i < |p| {
        assert GapAt(p, i) == GapAt(days, i);
        assert LongGapAt(p, i, c);
        assert Reported(Between(p, c), GapAt(p, i));
      } else { assert all[|all|-1].gap_days == GapAt(days, i); assert all[|all|-1] in all; }
    }
  }
}
lemma MissedFacts(days: seq<int>, ws: Opt<int>, we: Opt<int>, c: real)
  ensures forall m :: m in MissedPeriods(days, ws, we, c) ==> m.gap_days as real > c && m.cadence_days == c
  ensures forall i :: LongGapAt(days, i, c) ==> Reported(MissedPeriods(days, ws, we, c), GapAt(days, i))
{
  BetweenFacts(days, c);
  assert forall m :: m in Between(days, c) ==> m in MissedPeriods(days, ws, we, c);
}
// ---------- examples ----------
lemma ExampleDigits()
  ensures DigitsVal("50000000") == 50000000 && DigitsVal("00000001") == 1 && DigitsVal("00000000") == 0
  ensures DigitsVal("1") == 1 && DigitsVal("2") == 2 && DigitsVal("3") == 3
{
  assert DigitsVal("") == 0;
  assert "5"[..0] == ""; assert DigitsVal("5") == 5; assert "50"[..1] == "5"; assert DigitsVal("50") == 50; assert "500"[..2] == "50"; assert DigitsVal("500") == 500; assert "5000"[..3] == "500"; assert DigitsVal("5000") == 5000; assert "50000"[..4] == "5000"; assert DigitsVal("50000") == 50000; assert "500000"[..5] == "50000"; assert DigitsVal("500000") == 500000; assert "5000000"[..6] == "500000"; assert DigitsVal("5000000") == 5000000; assert "50000000"[..7] == "5000000"; assert DigitsVal("50000000") == 50000000;
  assert "0"[..0] == ""; assert DigitsVal("0") == 0; assert "00"[..1] == "0"; assert DigitsVal("00") == 0; assert "000"[..2] == "00"; assert DigitsVal("000") == 0; assert "0000"[..3] == "000"; assert DigitsVal("0000") == 0; assert "00000"[..4] == "0000"; assert DigitsVal("00000") == 0; assert "000000"[..5] == "00000"; assert DigitsVal("000000") == 0; assert "0000000"[..6] == "000000"; assert DigitsVal("0000000") == 0; assert "00000001"[..7] == "0000000"; assert DigitsVal("00000001") == 1;
  assert "0"[..0] == ""; assert DigitsVal("0") == 0; assert "00"[..1] == "0"; assert DigitsVal("00") == 0; assert "000"[..2] == "00"; assert DigitsVal("000") == 0; assert "0000"[..3] == "000"; assert DigitsVal("0000") == 0; assert "00000"[..4] == "0000"; assert DigitsVal("00000") == 0; assert "000000"[..5] == "00000"; assert DigitsVal("000000") == 0; assert "0000000"[..6] == "000000"; assert DigitsVal("0000000") == 0; assert "00000000"[..7] == "0000000"; assert DigitsVal("00000000") == 0;
  assert "1"[..0] == ""; assert "2"[..0] == ""; assert "3"[..0] == "";
}
lemma ExampleParse()
  ensures ParseFixed("1.5") == 150000000
  ensures ParseFixed("-2") == -200000000
  ensures ParseFixed("+3.") == 300000000
  ensures ParseFixed(".000000019") == 1
  ensures ParseFixed("1e3") == 0 && ParseFixed(".") == 0
{
  ExampleDigits();
  assert Trim("1.5") == "1.5" && Trim("-2") == "-2" && Trim("+3.") == "+3." && Trim(".000000019") == ".000000019";
  assert FindDot("1.5") == 1; assert "1.5"[..1] == "1"; assert "1.5"[2..] == "5"; assert "5" + Zeros(7) == "50000000";
  assert "-2"[1..] == "2"; assert FindDot("2") == 1; assert "2"[..1] == "2"; assert Zeros(8) == "00000000"; assert "" + Zeros(8) == "00000000";
  assert AllDigits("2") && AllDigits(""); assert "2" != "" && "2"[0] != '.'; assert Magnitude("2") == 200000000; assert "-2"[0] == '-';
  assert "+3."[1..] == "3."; assert FindDot("3.") == 1; assert "3."[..1] == "3"; assert "3."[2..] == "";
  assert FindDot(".000000019") == 0; assert ".000000019"[1..] == "000000019"; assert "000000019"[..8] == "00000001"; assert ".000000019"[..0] == "";
  assert "1e3"[1] == 'e'; assert FindDot("1e3") == 3; assert "1e3"[..3] == "1e3"; assert Trim("1e3") == "1e3"; assert Trim(".") == "."; assert FindDot(".") == 0;
}
lemma ExampleRounding()
  ensures RoundedQuotient(25, 10, "half_up") == 3
  ensures RoundedQuotient(25, 10, "half_even") == 2
  ensures RoundedQuotient(35, 10, "half_even") == 4
  ensures RoundedQuotient(26, 10, "half_even") == 3
  ensures RoundedQuotient(29, 10, "truncate") == 2
  ensures RoundedQuotient(24, 10, "half_up") == 2
  ensures TDiv(-7, 2) == -3 && TDiv(7, 2) == 3
{
}
lemma ExampleDot()
  ensures PlaceDot("5", 2) == "0.05"
  ensures PlaceDot("12345", -2) == "12.345"
  ensures IntStr(907) == "907"
{
  assert Zeros(2) == "00"; assert "005"[..1] == "0"; assert "005"[1..] == "05"; assert "12345"[..2] == "12"; assert "12345"[2..] == "345";
}
lemma ExampleDates()
  ensures DaysFromCivil(1970, 1, 1) == 0
  ensures DaysFromCivil(2000, 3, 1) == 11017
  ensures DaysFromCivil(2024, 2, 29) == 19782
  ensures CivilFromDays(0) == Civil(1970, 1, 1)
  ensures CivilFromDays(19782) == Civil(2024, 2, 29)
  ensures CivilFromDays(20453) == Civil(2025, 12, 31)
{
}
lemma ExampleEdges()
  ensures Gap(0, 30, 30.0, "k") == []
  ensures |Gap(0, 31, 30.0, "k")| == 1
  ensures Less("a", "b") && !Less("b", "a") && Less("a", "ab") && !Less("a", "a")
  ensures InsertDay(3, [1, 3]) == [1, 3]
{
}

method AssertSpec(pp: J, str: J -> string, num: J -> Opt<real>)
{
  hide *;
  var o := TwinCompute(pp, str, num);
  assert o.TypeFault? <==> pp.JU? || pp.JN?;
  assert o.Outside? <==> !Nullish(pp) && Places(pp) < -1000;
  assert o.RangeFault? <==> !Nullish(pp) && Places(pp) >= -1000 && (Places(pp) > 8 || (Circ(pp, str) > 0 && Places(pp) > 6));
  assert o.Ok? ==> o.d.raw.circ == Circ(pp, str) && o.d.raw.total == Total(Comps(pp), str) && o.d.raw.segregated == SegTotal(Comps(pp), str);
  assert o.Ok? && |Comps(pp)| == 2 ==> o.d.raw.total == Amount(Comps(pp)[0], str) + Amount(Comps(pp)[1], str) && o.d.raw.segregated == (if Get(Comps(pp)[0], "segregated") == JB(true) then Amount(Comps(pp)[0], str) else 0) + (if Get(Comps(pp)[1], "segregated") == JB(true) then Amount(Comps(pp)[1], str) else 0);
  assert o.Ok? ==> (o.d.coverage.circulation_positive <==> o.d.raw.circ > 0) && o.d.coverage.covered == (if o.d.raw.circ > 0 then Some(o.d.raw.total >= o.d.raw.circ) else Nil);
  assert o.Ok? ==> (o.d.coverage.reserve_empty <==> |Comps(pp)| == 0 || o.d.raw.total <= 0);
  assert o.Ok? && o.d.rounding.decimal_places <= 8 ==> o.d.coverage.reserve_total == Plain(o.d.raw.total, o.d.rounding.decimal_places) && o.d.coverage.tokens_in_circulation == Plain(o.d.raw.circ, o.d.rounding.decimal_places) && o.d.coverage.surplus_or_shortfall == Plain(o.d.raw.total - o.d.raw.circ, o.d.rounding.decimal_places) && o.d.coverage.eligible_reserve_total == Plain(o.d.raw.total - o.d.raw.ineligible, o.d.rounding.decimal_places);
  assert o.Ok? && o.d.raw.circ > 0 && o.d.rounding.decimal_places <= 6 ==> o.d.coverage.coverage_ratio == Some(RoundStr(TDiv(o.d.raw.total * 100000000, o.d.raw.circ), o.d.rounding.decimal_places + 2, o.d.rounding.mode)) && o.d.coverage.eligible_coverage_ratio == Some(RoundStr(TDiv((o.d.raw.total - o.d.raw.ineligible) * 100000000, o.d.raw.circ), o.d.rounding.decimal_places + 2, o.d.rounding.mode));
  assert o.Ok? && o.d.raw.circ <= 0 ==> o.d.coverage.coverage_ratio.Nil? && o.d.coverage.eligible_coverage_ratio.Nil?;
  assert o.Ok? ==> (o.d.token_type == Some("EMT") <==> Get(pp, "token_type") == JS("EMT")) && (o.d.token_type == Some("ART") <==> Get(pp, "token_type") == JS("ART")) && (o.d.token_type.Nil? <==> Get(pp, "token_type") != JS("EMT") && Get(pp, "token_type") != JS("ART"));
  assert o.Ok? ==> o.d.rounding.decimal_places <= 8 && o.d.rounding.decimal_places == Places(pp) && o.d.rounding.mode in ["half_up", "half_even", "truncate"] && (Get(Get(pp, "rounding"), "mode") == JS("half_even") ==> o.d.rounding.mode == "half_even") && (Get(Get(pp, "rounding"), "mode") == JS("truncate") ==> o.d.rounding.mode == "truncate");
  assert o.Ok? ==> o.d.raw.segPct == (if o.d.raw.total > 0 then TDiv(TDiv(o.d.raw.segregated * 100000000, o.d.raw.total) * (100 * 100000000), 100000000) else 0);
  assert o.Ok? ==> (o.d.segregation.min_segregated_pct_source == "caller_declared" <==> Declared(Get(Rules(pp), "min_segregated_pct"), str)) && (o.d.segregation.min_segregated_pct_source == "default_emt_30" <==> !Declared(Get(Rules(pp), "min_segregated_pct"), str) && Get(pp, "token_type") == JS("EMT"));
  assert o.Ok? && o.d.segregation.min_segregated_pct_source == "default_emt_30" ==> o.d.segregation.min_segregated_pct_applied == Some("30");
  assert o.Ok? ==> o.d.segregation.min_segregated_pct_applied == MinPct(pp, str) && o.d.segregation.meets_declared_minimum == (if MinPct(pp, str).Nil? then Nil else Some(o.d.raw.segPct >= ParseFixed(MinPct(pp, str).x)));
  assert o.Ok? ==> forall i :: 0 <= i < |Comps(pp)| && |Strings(Get(Rules(pp), "acceptable_custodian_types"), str)| > 0 && CustodianOf(Comps(pp)[i], str) !in Strings(Get(Rules(pp), "acceptable_custodian_types"), str) ==> exists x :: x in o.d.segregation.undeclared_custodian_components && x.index == i;
  assert o.Ok? ==> forall x :: x in o.d.segregation.undeclared_custodian_components ==> 0 <= x.index < |Comps(pp)| && CustodianOf(Comps(pp)[x.index], str) !in Strings(Get(Rules(pp), "acceptable_custodian_types"), str) && |Strings(Get(Rules(pp), "acceptable_custodian_types"), str)| > 0;
  assert o.Ok? ==> forall i :: 0 <= i < |Comps(pp)| && |Strings(Get(Rules(pp), "eligible_asset_classes"), str)| > 0 && ClassOf(Comps(pp)[i], str) !in Strings(Get(Rules(pp), "eligible_asset_classes"), str) ==> exists x :: x in o.d.composition.ineligible_components && x.index == i;
  assert o.Ok? ==> forall x :: x in o.d.composition.ineligible_components ==> 0 <= x.index < |Comps(pp)| && ClassOf(Comps(pp)[x.index], str) !in Strings(Get(Rules(pp), "eligible_asset_classes"), str) && |Strings(Get(Rules(pp), "eligible_asset_classes"), str)| > 0;
  assert o.Ok? ==> o.d.raw.ineligible == PrintedSum(o.d.composition.ineligible_components) && o.d.rounding.decimal_places <= 8 && o.d.composition.ineligible_total == Plain(o.d.raw.ineligible, o.d.rounding.decimal_places);
  assert o.Ok? ==> forall k :: k in LimitKeys(pp) && k in ClassOrder(Comps(pp), str) && Pct(ClassSum(Comps(pp), k, str), o.d.raw.total) > Fix(Get(Limits(pp), k), str) ==> exists b :: b in o.d.composition.concentration_breaches && b.asset_class == k;
  assert o.Ok? ==> forall b :: b in o.d.composition.concentration_breaches ==> b.asset_class in LimitKeys(pp) && b.asset_class in ClassOrder(Comps(pp), str) && Pct(ClassSum(Comps(pp), b.asset_class, str), o.d.raw.total) > Fix(Get(Limits(pp), b.asset_class), str);
  assert o.Ok? ==> |o.d.composition.class_totals| == |ClassOrder(Comps(pp), str)| && forall i :: 0 <= i < |o.d.composition.class_totals| ==> o.d.composition.class_totals[i].asset_class == ClassOrder(Comps(pp), str)[i] && o.d.rounding.decimal_places <= 8 && o.d.composition.class_totals[i].amount == Plain(ClassSum(Comps(pp), ClassOrder(Comps(pp), str)[i], str), o.d.rounding.decimal_places);
  assert o.Ok? ==> o.d.cadence.cadence_days_declared == Cad(pp, num);
  assert o.Ok? ==> forall i :: 0 <= i < |Dates(pp)| && ParseIsoDay(Dates(pp)[i], str).Nil? ==> exists x :: x in o.d.cadence.invalid_disclosure_dates && x.index == i;
  assert o.Ok? ==> forall x :: x in o.d.cadence.invalid_disclosure_dates ==> 0 <= x.index < |Dates(pp)| && ParseIsoDay(Dates(pp)[x.index], str).Nil?;
  assert o.Ok? ==> (forall i, j :: 0 <= i < j < |o.d.raw.days| ==> o.d.raw.days[i] < o.d.raw.days[j]) && forall x :: x in o.d.raw.days <==> ParsedDay(Dates(pp), str, x);
  assert o.Ok? && Cad(pp, num).Nil? ==> |o.d.cadence.missed_periods| == 0;
  assert o.Ok? && Cad(pp, num).Some? ==> forall m :: m in o.d.cadence.missed_periods ==> m.gap_days as real > Cad(pp, num).x && m.cadence_days == Cad(pp, num).x;
  assert o.Ok? && Cad(pp, num).Some? ==> forall i :: LongGapAt(o.d.raw.days, i, Cad(pp, num).x) ==> Reported(o.d.cadence.missed_periods, GapAt(o.d.raw.days, i));
  assert o.Ok? && Cad(pp, num).Some? ==> o.d.cadence.missed_periods == MissedPeriods(o.d.raw.days, ParseIsoDay(Get(pp, "window_start"), str), ParseIsoDay(Window(pp), str), Cad(pp, num).x);
  assert o.Ok? ==> (o.d.judgment_required.Nil? <==> (Get(pp, "token_type") == JS("EMT") || Get(pp, "token_type") == JS("ART")) && |Strings(Get(Rules(pp), "eligible_asset_classes"), str)| > 0 && (Declared(Get(Rules(pp), "min_segregated_pct"), str) || Get(pp, "token_type") == JS("EMT")) && Cad(pp, num).Some?);
}
