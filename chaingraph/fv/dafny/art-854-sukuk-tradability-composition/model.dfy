// Target: art-854-sukuk-tradability-composition. Model of compute(pp).output_payload.
// compliance_flags, buildArtifact and the hash are not modelled.
// JSON values as the driver tags them. Every test on a value is made in this model.
// A number is carried as its JavaScript String() form: exact, and only compared or echoed.
datatype KV = KV(k: string, v: J)
datatype J = JU | JN | JB(b: bool) | JNum(s: string) | JS(s: string) | JA(xs: seq<J>) | JO(kvs: seq<KV>)

function Lookup(kvs: seq<KV>, k: string): J
  decreases |kvs|
{
  if |kvs| == 0 then JU else if kvs[0].k == k then kvs[0].v else Lookup(kvs[1..], k)
}
function Get(v: J, k: string): J { if v.JO? then Lookup(v.kvs, k) else JU }
predicate Nullish(v: J) { v.JU? || v.JN? }
predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(s) => s != "0"
  case JS(s) => s != ""
  case JA(_) => true
  case JO(_) => true
}
// JavaScript ===: two objects or arrays parsed from JSON are never the same reference.
predicate SEq(a: J, b: J) { !a.JA? && !a.JO? && a == b }
// destructuring default: applies to undefined only
function Def(v: J, d: J): J { if v.JU? then d else v }
// the ?? null operator
function OrNull(v: J): J { if Nullish(v) then JN else v }

function Digit(d: int): char requires 0 <= d < 10 { "0123456789"[d] }
function NatStr(n: nat): string
  decreases n
{
  if n < 10 then [Digit(n)] else NatStr(n / 10) + [Digit(n % 10)]
}

function U16(s: string): seq<int>
  decreases |s|
{
  if |s| == 0 then [] else
  var c := s[0] as int;
  (if c < 65536 then [c] else [55296 + (c - 65536) / 1024, 56320 + (c - 65536) % 1024]) + U16(s[1..])
}
predicate LeqInts(a: seq<int>, b: seq<int>)
  decreases |a|
{
  |a| == 0 || (|b| > 0 && (a[0] < b[0] || (a[0] == b[0] && LeqInts(a[1..], b[1..]))))
}
predicate Leq(a: string, b: string) { LeqInts(U16(a), U16(b)) }
function Insert(x: string, s: seq<string>): seq<string>
  decreases |s|
{
  if |s| == 0 then [x] else if Leq(x, s[0]) then [x] + s else [s[0]] + Insert(x, s[1..])
}
function Sort(s: seq<string>): seq<string>
  decreases |s|
{
  if |s| == 0 then [] else Insert(s[0], Sort(s[1..]))
}
lemma InsertContents(x: string, s: seq<string>)
  ensures multiset(Insert(x, s)) == multiset(s) + multiset{x}
  decreases |s|
{
  if |s| > 0 {
    assert s == [s[0]] + s[1..];
    if !Leq(x, s[0]) { InsertContents(x, s[1..]); }
  }
}
lemma SortContents(s: seq<string>)
  ensures multiset(Sort(s)) == multiset(s)
  decreases |s|
{
  if |s| > 0 {
    assert s == [s[0]] + s[1..];
    SortContents(s[1..]);
    InsertContents(s[0], Sort(s[1..]));
  }
}

datatype Period = Period(nonDebt: nat, debt: nat, cash: nat, total: nat, isIssuance: bool)
datatype Row = Row(period: int, is_issuance_date: bool, non_debt_share_pct: string, non_debt_share_bp: int, total_minor_units: string, verdict: string, para: string, reason: string)
datatype Res = Res(authority: string, authority_label: string, periods: seq<Row>, first_failing_period: J, all_tradable: bool)
datatype Out = Out(refused: bool, not_a_shariah_ruling: bool, valid_input: bool, domain_errors: seq<string>, refusal_code: J, sukuk_type: J, commingled_entity: J, authorities: seq<string>, results: seq<Res>, all_tradable: J, warnings: seq<string>)
// numbers arrive as their String() form
predicate D(c: char) { '0' <= c <= '9' }
predicate AllDigits(s: string) { |s| > 0 && forall i :: 0 <= i < |s| ==> D(s[i]) }
function Value(s: string): nat
  requires forall i :: 0 <= i < |s| ==> D(s[i])
  decreases |s|
{
  if |s| == 0 then 0 else
  assert D(s[|s| - 1]);
  Value(s[..|s| - 1]) * 10 + (s[|s| - 1] as int - '0' as int)
}
function Body(s: string): string { if |s| > 0 && s[0] == '-' then s[1..] else s }
predicate PlusExp(s: string) { exists i :: 0 <= i < |s| - 1 && s[i] == 'e' && s[i + 1] == '+' }
// an integer outside plus or minus 2^53 - 1 (a positive exponent means 1e21 or more)
predicate Unsafe(s: string) { PlusExp(s) || (AllDigits(Body(s)) && Value(Body(s)) > 9007199254740991) }
predicate Amount(v: J) { v.JNum? && AllDigits(v.s) && Value(v.s) <= 9007199254740991 }

// the input walk that refuses what cannot be hashed
datatype Hit = Hit(found: bool, reason: string, detail: string, n: nat)
function Keys(kvs: seq<KV>): seq<string>
  decreases |kvs|
{
  if |kvs| == 0 then [] else [kvs[0].k] + Keys(kvs[1..])
}
lemma LookupAt(kvs: seq<KV>, k: string) returns (i: int)
  ensures Lookup(kvs, k) != JU ==> 0 <= i < |kvs| && kvs[i].v == Lookup(kvs, k)
  decreases |kvs|
{
  i := 0;
  if |kvs| > 0 && kvs[0].k != k {
    var j := LookupAt(kvs[1..], k);
    i := j + 1;
  }
}
lemma LookupSmaller(kvs: seq<KV>, k: string)
  ensures Lookup(kvs, k) == JU || Lookup(kvs, k) < JO(kvs)
{
  var i := LookupAt(kvs, k);
  if Lookup(kvs, k) != JU {
    assert kvs[i] in kvs;
    assert kvs[i].v < kvs[i];
  }
}
function Walk(v: J, path: string, depth: nat, n: nat): Hit
  decreases v, 1, 0
{
  if depth > 504 then Hit(true, "REFUSED_INPUT_HASH_LIMIT", path + ": too_deep", n)
  else if n + 1 > 199000 then Hit(true, "REFUSED_INPUT_HASH_LIMIT", path + ": too_many_values", n + 1)
  else match v
    case JNum(s) => if Unsafe(s) then Hit(true, "REFUSED_INPUT_UNSAFE_NUMBER", path + ": unsafe_integer", n + 1) else Hit(false, "", "", n + 1)
    case JA(xs) => WalkArr(v, xs, 0, path, depth, n + 1)
    case JO(kvs) => WalkObj(v, kvs, Sort(Keys(kvs)), path, depth, n + 1)
    case _ => Hit(false, "", "", n + 1)
}
function WalkArr(v: J, xs: seq<J>, i: nat, path: string, depth: nat, n: nat): Hit
  requires v == JA(xs) && i <= |xs|
  decreases v, 0, |xs| - i
{
  if i == |xs| then Hit(false, "", "", n) else
  var r := Walk(xs[i], path + "[" + NatStr(i) + "]", depth + 1, n);
  if r.found then r else WalkArr(v, xs, i + 1, path, depth, r.n)
}
function WalkObj(v: J, kvs: seq<KV>, ks: seq<string>, path: string, depth: nat, n: nat): Hit
  requires v == JO(kvs)
  decreases v, 0, |ks|
{
  if |ks| == 0 then Hit(false, "", "", n) else
  LookupSmaller(kvs, ks[0]);
  var c := Lookup(kvs, ks[0]);
  var r := if c == JU then Hit(false, "", "", n + 1) else Walk(c, path + "." + ks[0], depth + 1, n);
  if r.found then r else WalkObj(v, kvs, ks[1..], path, depth, r.n)
}

const SUPPORTED: string := "sc_malaysia, sbp_pakistan"
function E(code: string, detail: string): string { code + ": " + detail }
function SukukErr(pp: J): seq<string>
{
  var t := Get(pp, "sukuk_type");
  if t == JS("wakalah_bi_al_istithmar") || t == JS("mixed_portfolio") then [] else [E("REFUSED_SUKUK_TYPE", "sukuk_type must be exactly one of wakalah_bi_al_istithmar, mixed_portfolio")]
}
predicate Pinned(a: J) { a == JS("sc_malaysia") || a == JS("sbp_pakistan") }
function Unpinned(a: string): string
{
  if a == "aaoifi_ss_17" then "AAOIFI Shariah Standard No. 17"
  else if a == "aaoifi_ss_59" then "AAOIFI Shariah Standard No. 59 as published"
  else if a == "aaoifi_ss_62" || a == "aaoifi_draft_ss_62" then "AAOIFI draft Shariah Standard No. 62 (draft, not final)"
  else if a == "iifa" then "IIFA" else if a == "cbb" then "CBB" else if a == "dfsa" then "DFSA" else if a == "dsn_mui" then "DSN-MUI" else if a == "cma" then "CMA" else ""
}
function NotPinned(a: string): string
{
  var u := Unpinned(a);
  if |u| == 0 then "authority " + a + " is not pinned; supported authorities: " + SUPPORTED
  else if a == "aaoifi_ss_62" || a == "aaoifi_draft_ss_62" then u + "; no verdict is given for it. Supported authorities: " + SUPPORTED
  else u + " is not pinned by this node; supported authorities: " + SUPPORTED
}
function AuthErr(xs: seq<J>, i: nat): seq<string>
  requires i < |xs|
{
  var a := xs[i];
  var path := "authorities[" + NatStr(i) + "]";
  if !a.JS? then [E("REFUSED_AUTHORITIES", path + " must be a string")]
  else if Pinned(a) then (if a in xs[..i] then [E("REFUSED_AUTHORITIES", path + " repeats authority " + a.s)] else [])
  else [E("AUTHORITY_NOT_PINNED", NotPinned(a.s))]
}
function AuthErrs(xs: seq<J>, n: nat): seq<string>
  requires n <= |xs|
  decreases n
{
  if n == 0 then [] else AuthErrs(xs, n - 1) + AuthErr(xs, n - 1)
}
function AuthorityErrors(pp: J): seq<string>
{
  var a := Get(pp, "authorities");
  if !(a.JA? && 1 <= |a.xs| <= 4) then [E("REFUSED_AUTHORITIES", "authorities must be an array of 1 to 4 authority names")] else AuthErrs(a.xs, |a.xs|)
}
function CommErr(pp: J): seq<string>
{
  if Get(pp, "commingled_entity").JB? then [] else [E("REFUSED_COMMINGLED_ENTITY", "commingled_entity must be a boolean (whether the assets sit in an entity where the pinned commingling principle is materialised)")]
}
function AmtErr(p: J, path: string, key: string): seq<string>
{
  if Amount(Get(p, key)) then [] else [E("REFUSED_AMOUNT", path + "." + key + " must be a non-negative safe integer of minor units")]
}
function FieldErrs(p: J, path: string): seq<string>
{
  AmtErr(p, path, "non_debt_minor_units") + AmtErr(p, path, "debt_minor_units") + AmtErr(p, path, "cash_minor_units")
  + (if Get(p, "is_issuance_date").JB? then [] else [E("REFUSED_ISSUANCE_FLAG", path + ".is_issuance_date must be a boolean")])
}
function Amt(p: J, key: string): nat { var v := Get(p, key); if Amount(v) then Value(v.s) else 0 }
function ToPeriod(p: J): Period
{
  var a := Amt(p, "non_debt_minor_units");
  var b := Amt(p, "debt_minor_units");
  var c := Amt(p, "cash_minor_units");
  Period(a, b, c, a + b + c, Get(p, "is_issuance_date") == JB(true))
}
function PeriodErr(p: J, i: nat): seq<string>
{
  var path := "periods[" + NatStr(i) + "]";
  if !p.JO? then [E("REFUSED_INPUT_TYPE", path + " must be an object")]
  else if |FieldErrs(p, path)| > 0 then FieldErrs(p, path)
  else if ToPeriod(p).total == 0 then [E("REFUSED_EMPTY_PERIOD", path + " composition sums to zero; supply the portfolio composition for every period")]
  else []
}
function PeriodErrs(ps: seq<J>, n: nat): seq<string>
  requires n <= |ps|
  decreases n
{
  if n == 0 then [] else PeriodErrs(ps, n - 1) + PeriodErr(ps[n - 1], n - 1)
}
function PeriodErrors(pp: J): seq<string>
{
  var a := Get(pp, "periods");
  if !(a.JA? && 1 <= |a.xs| <= 120) then [E("REFUSED_PERIODS", "periods must be an array of 1 to 120 composition records")] else PeriodErrs(a.xs, |a.xs|)
}
function ValidationErrors(pp: J): seq<string> { SukukErr(pp) + AuthorityErrors(pp) + CommErr(pp) + PeriodErrors(pp) }
function Periods(ps: seq<J>): seq<Period>
  decreases |ps|
{
  if |ps| == 0 then [] else Periods(ps[..|ps| - 1]) + [ToPeriod(ps[|ps| - 1])]
}
function Auths(xs: seq<J>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then [] else Auths(xs[..|xs| - 1]) + (if xs[|xs| - 1].JS? then [xs[|xs| - 1].s] else [])
}
function InPeriods(pp: J): seq<Period> { var a := Get(pp, "periods"); if a.JA? then Periods(a.xs) else [] }
function InAuths(pp: J): seq<string> { var a := Get(pp, "authorities"); if a.JA? then Auths(a.xs) else [] }
predicate NoIssuance(pp: J) { forall i :: 0 <= i < |InPeriods(pp)| ==> !InPeriods(pp)[i].isIssuance }
function Errors(pp: J): seq<string>
{
  if !pp.JO? then ["REFUSED_INPUT_WRONG_TYPE: policy_parameters must be an object"] else
  var h := Walk(pp, "pp", 1, 0);
  if h.found then [h.reason + ": " + h.detail] else
  var v := ValidationErrors(pp);
  if |v| > 0 then v else
  if "sc_malaysia" in InAuths(pp) && NoIssuance(pp)
  then ["REFUSED_NO_ISSUANCE_PERIOD: the SC Malaysia profile tests the composition at each issuance, so at least one period must carry is_issuance_date true"] else []
}
function Code(s: string): string
  decreases |s|
{
  if |s| == 0 || s[0] == ':' then "" else [s[0]] + Code(s[1..])
}
// verdicts, in exact integer arithmetic
datatype Judged = Judged(verdict: string, para: string, reason: string)
const OK: string := "tradable_at_negotiated_price"
function Sc(p: Period): Judged
{
  if p.isIssuance && p.nonDebt * 100 < 33 * p.total then Judged("issuance_test_failed", "resolution (A)(i)", "non-debt share of proceeds is below the minimum at issuance")
  else if p.nonDebt == 0 then Judged("sale_of_debt_rules_apply", "resolutions (A)(ii) and (B)(ii)", "the non-debt component is absent, so the portfolio is treated as debt")
  else Judged(OK, "resolutions (B)(i) and (B)(ii)", "a non-debt component is present, so the portfolio is not categorised as debt")
}
function Sbp(p: Period, commingled: bool): Judged
{
  if p.nonDebt * 100 >= 33 * p.total then Judged(OK, "item 24, clauses 8/2/2(i)-(ii)", "tangible and like assets meet the minimum share of asset value")
  else if commingled && p.nonDebt > 0 then Judged(OK, "item 22, clause 8/1", "the assets sit in a commingled entity that is not entirely composed of debt")
  else if commingled && p.nonDebt == 0 then Judged("sale_of_debt_rules_apply", "item 22, clause 8/1 proviso", "the entity is entirely composed of debt")
  else Judged("sale_of_debt_rules_apply", "item 25, clause 8/3", "debts and tangibles are combined without a commingled entity, so the sale-of-debt provisions apply")
}
function Judge(authority: string, p: Period, commingled: bool): Judged { if authority == "sc_malaysia" then Sc(p) else Sbp(p, commingled) }
function Bp(p: Period): nat { if p.total == 0 then 0 else (p.nonDebt * 10000) / p.total }
function Pct(bp: nat): string { var f := NatStr(bp % 100); NatStr(bp / 100) + "." + (if |f| < 2 then "0" + f else f) }
function RowAt(authority: string, ps: seq<Period>, commingled: bool, i: nat): Row
  requires i < |ps|
{
  var j := Judge(authority, ps[i], commingled);
  Row(i, ps[i].isIssuance, Pct(Bp(ps[i])), Bp(ps[i]), NatStr(ps[i].total), j.verdict, j.para, j.reason)
}
function Rows(authority: string, ps: seq<Period>, commingled: bool, n: nat): seq<Row>
  requires n <= |ps|
  decreases n
{
  if n == 0 then [] else Rows(authority, ps, commingled, n - 1) + [RowAt(authority, ps, commingled, n - 1)]
}
function FirstFail(rows: seq<Row>, i: nat): J
  requires i <= |rows|
  decreases |rows| - i
{
  if i == |rows| then JN else if rows[i].verdict != OK then JNum(NatStr(i)) else FirstFail(rows, i + 1)
}
predicate AllOk(rows: seq<Row>) { forall i :: 0 <= i < |rows| ==> rows[i].verdict == OK }
function Label(a: string): string
{
  if a == "sc_malaysia" then "SC Malaysia Shariah Advisory Council, 266th meeting, 16 March 2023" else "State Bank of Pakistan, IFPD Circular 10 of 2024, Appendix A"
}
function ResultFor(a: string, ps: seq<Period>, commingled: bool): Res
{
  var rows := Rows(a, ps, commingled, |ps|);
  Res(a, Label(a), rows, FirstFail(rows, 0), AllOk(rows))
}
function Results(auths: seq<string>, ps: seq<Period>, commingled: bool): seq<Res>
  decreases |auths|
{
  if |auths| == 0 then [] else Results(auths[..|auths| - 1], ps, commingled) + [ResultFor(auths[|auths| - 1], ps, commingled)]
}
function UpperV(v: string): string { if v == "issuance_test_failed" then "ISSUANCE_TEST_FAILED" else "SALE_OF_DEBT_RULES_APPLY" }
function Codes(rows: seq<Row>, n: nat): seq<string>
  requires n <= |rows|
  decreases n
{
  if n == 0 then [] else
  var c := Codes(rows, n - 1);
  var v := rows[n - 1].verdict;
  if v != OK && v !in c then c + [v] else c
}
function Tagged(tag: string, vs: seq<string>): seq<string>
  decreases |vs|
{
  if |vs| == 0 then [] else [tag + "_" + UpperV(vs[0])] + Tagged(tag, vs[1..])
}
function Warn(rs: seq<Res>): seq<string>
  decreases |rs|
{
  if |rs| == 0 then [] else Warn(rs[..|rs| - 1]) + Tagged(if rs[|rs| - 1].authority == "sc_malaysia" then "SC" else "SBP", Codes(rs[|rs| - 1].periods, |rs[|rs| - 1].periods|))
}
predicate Commingled(pp: J) { Get(pp, "commingled_entity") == JB(true) }
predicate Valid(pp: J) { |Errors(pp)| == 0 }
function ResultSpec(pp: J): seq<Res> { if Valid(pp) then Results(InAuths(pp), InPeriods(pp), Commingled(pp)) else [] }
predicate AllRes(rs: seq<Res>) { forall i :: 0 <= i < |rs| ==> rs[i].all_tradable }
function WarnSpec(pp: J): seq<string> { if Valid(pp) then Warn(ResultSpec(pp)) else ["INPUT_REFUSED", Code(Errors(pp)[0])] }
predicate NeverThrows(o: Out) { !o.refused }
predicate NotARuling(o: Out) { o.not_a_shariah_ruling }
predicate ValidRule(pp: J, o: Out) { o.valid_input <==> Valid(pp) }
predicate CodeRule(pp: J, o: Out) { o.refusal_code == (if Valid(pp) then JN else JS(Code(Errors(pp)[0]))) }
predicate TypeRule(pp: J, o: Out) { o.sukuk_type == (if Valid(pp) then Get(pp, "sukuk_type") else JN) }
predicate CommingledRule(pp: J, o: Out) { o.commingled_entity == (if Valid(pp) then Get(pp, "commingled_entity") else JN) }
predicate AllRule(pp: J, o: Out) { o.all_tradable == (if Valid(pp) then JB(AllRes(ResultSpec(pp))) else JN) }
predicate NoContradiction(o: Out) { o.all_tradable == JB(true) ==> |o.domain_errors| == 0 }

lemma WitnessThreshold()
  ensures Sbp(Period(33, 67, 0, 100, true), false).verdict == OK
  ensures Sc(Period(32, 68, 0, 100, true)).verdict == "issuance_test_failed"
{ }
lemma WitnessZeroDebt()
  ensures Sc(Period(0, 1, 0, 1, false)).verdict == "sale_of_debt_rules_apply"
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures !o.refused
  ensures o.not_a_shariah_ruling
  ensures o.valid_input <==> Valid(pp)
  ensures o.domain_errors == Errors(pp)
  ensures o.refusal_code == (if Valid(pp) then JN else JS(Code(Errors(pp)[0])))
  ensures o.sukuk_type == (if Valid(pp) then Get(pp, "sukuk_type") else JN)
  ensures o.commingled_entity == (if Valid(pp) then Get(pp, "commingled_entity") else JN)
  ensures o.authorities == (if Valid(pp) then InAuths(pp) else [])
  ensures o.results == ResultSpec(pp)
  ensures o.all_tradable == (if Valid(pp) then JB(AllRes(ResultSpec(pp))) else JN)
  ensures o.warnings == WarnSpec(pp)
  ensures o.all_tradable == JB(true) ==> |o.domain_errors| == 0
{
  var errs := Errors(pp);
  var valid := |errs| == 0;
  var code := JN;
  var typ := JN;
  var comm := JN;
  var auths := [];
  var results := [];
  var all := JN;
  var warnings := [];
  if valid {
    typ := Get(pp, "sukuk_type");
    comm := Get(pp, "commingled_entity");
    auths := InAuths(pp);
    results := ResultSpec(pp);
    all := JB(AllRes(results));
    warnings := Warn(results);
  } else {
    code := JS(Code(errs[0]));
    warnings := ["INPUT_REFUSED", Code(errs[0])];
  }
  o := Out(false, true, valid, errs, code, typ, comm, auths, results, all, warnings);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert NeverThrows(o);
  assert NotARuling(o);
  assert ValidRule(pp, o);
  assert o.domain_errors == Errors(pp);
  assert CodeRule(pp, o);
  assert TypeRule(pp, o);
  assert CommingledRule(pp, o);
  assert o.authorities == (if Valid(pp) then InAuths(pp) else []);
  assert o.results == ResultSpec(pp);
  assert AllRule(pp, o);
  assert o.warnings == WarnSpec(pp);
  assert NoContradiction(o);
}
