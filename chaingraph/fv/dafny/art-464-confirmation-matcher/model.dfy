datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
predicate IsWs(c: char) {
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 160 || n == 5760 || (8192 <= n <= 8202) || n == 8232 || n == 8233 || n == 8239 || n == 8287 || n == 12288 || n == 65279
}
function TrimL(s: string): string { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: string): string { if |s| > 0 && IsWs(s[|s|-1]) then TrimR(s[..|s|-1]) else s }
function Trim(s: string): string { TrimR(TrimL(s)) }
function Abs(x: real): real { if x < 0.0 then -x else x }

datatype Rec = Rec(confirmation_id: Opt<string>, counterparty_id: string, type_: string, confirmed_balance: Opt<real>, ledger_balance: Opt<real>, variance: Opt<real>, match_type: J, reason: J)
datatype Tol = Tol(abs: real, pct: real, declared_by_caller: bool)
datatype Out = Out(tolerance_used: Tol, total_confirmations: int, total_ledger_balances: int, matched_count: int, exact_count: int, tolerance_count: int, unmatched_count: int,
  duplicate_confirmation_keys: seq<string>, duplicate_ledger_keys: seq<string>, matched: seq<Rec>, unmatched: seq<Rec>)
datatype Result = Outside | Ok(d: Out)

// The tool's `x && x.k`: a falsy element is passed through itself.
function Field(x: J, k: string): J { if x == JB(false) || x == JNum(0.0) || x == JS("") || x.JN? || x.JU? then x else Get(x, k) }
// String(v == null ? '' : v).trim(); `str` is JavaScript String() for non-strings.
function S(v: J, str: J -> string): string { if v.JU? || v.JN? then "" else if v.JS? then Trim(v.s) else Trim(str(v)) }
// Number(v) if finite, else the default 0. `num` is JavaScript Number(), Nil when not finite.
function Num(v: J, num: J -> Opt<real>): real { if num(v).Some? then num(v).x else 0.0 }
function TypeOf(x: J, str: J -> string): string { var t := S(Field(x, "type"), str); if t != "" then t else "bank" }

datatype Item = Item(id: string, cp: string, kind: string, bal: real)
function Key(a: Item): string { a.cp + "::" + a.kind }
function ConfItem(x: J, str: J -> string, num: J -> Opt<real>): Item { Item(S(Field(x, "confirmation_id"), str), S(Field(x, "counterparty_id"), str), TypeOf(x, str), Num(Field(x, "confirmed_balance"), num)) }
function LedItem(x: J, str: J -> string, num: J -> Opt<real>): Item { Item("", S(Field(x, "counterparty_id"), str), TypeOf(x, str), Num(Field(x, "ledger_balance"), num)) }
function Arr(v: J): seq<J> { if v.JA? then v.a else [] }
function Confs(a: seq<J>, str: J -> string, num: J -> Opt<real>): seq<Item> {
  if |a| == 0 then [] else
    var it := ConfItem(a[|a|-1], str, num);
    Confs(a[..|a|-1], str, num) + (if it.id != "" && it.cp != "" then [it] else [])
}
function Leds(a: seq<J>, str: J -> string, num: J -> Opt<real>): seq<Item> {
  if |a| == 0 then [] else
    var it := LedItem(a[|a|-1], str, num);
    Leds(a[..|a|-1], str, num) + (if it.cp != "" then [it] else [])
}
predicate Seen(xs: seq<Item>, k: string) { exists x :: x in xs && Key(x) == k }
function FirstWith(xs: seq<Item>, k: string): Opt<Item> {
  if |xs| == 0 then Nil else if Key(xs[0]) == k then Some(xs[0]) else FirstWith(xs[1..], k)
}
function Dups(xs: seq<Item>): seq<string> {
  if |xs| == 0 then [] else Dups(xs[..|xs|-1]) + (if Seen(xs[..|xs|-1], Key(xs[|xs|-1])) then [Key(xs[|xs|-1])] else [])
}

// `fl` rounds a real to the nearest double (the computer's rounding).
function Round2(v: real, fl: real -> real): real { fl((fl(v * 100.0) + 0.5).Floor as real / 100.0) }
function Variance(confirmed: real, ledger: real, fl: real -> real): real { Round2(fl(confirmed - ledger), fl) }
// withinTolerance: both tolerances are always numbers, so both apply; the percentage is skipped only when the base is 0.
predicate Within(variance: real, base: real, abs: real, pct: real, fl: real -> real) {
  Abs(variance) <= abs && (base != 0.0 ==> Abs(fl(fl(variance / base) * 100.0)) <= pct)
}
function Paired(c: Item, l: Item, t: Tol, fl: real -> real, matchType: J, reason: J): Rec {
  Rec(Some(c.id), c.cp, c.kind, Some(Round2(c.bal, fl)), Some(Round2(l.bal, fl)), Some(Variance(c.bal, l.bal, fl)), matchType, reason)
}
function NoLedger(c: Item, fl: real -> real): Rec { Rec(Some(c.id), c.cp, c.kind, Some(Round2(c.bal, fl)), Nil, Nil, JU, JS("NO_LEDGER_BALANCE")) }
function NoConf(l: Item, fl: real -> real): Rec { Rec(Nil, l.cp, l.kind, Nil, Some(Round2(l.bal, fl)), Nil, JU, JS("NO_CONFIRMATION")) }
// What one confirmation adds: to `matched` (left) or to `unmatched` (right).
datatype Step = Skip | ToMatched(rec: Rec) | ToUnmatched(rec: Rec)
function StepOf(earlier: seq<Item>, c: Item, ls: seq<Item>, t: Tol, fl: real -> real): Step {
  if Seen(earlier, Key(c)) then Skip else
    var l := FirstWith(ls, Key(c));
    if l.Nil? then ToUnmatched(NoLedger(c, fl)) else
      var v := Variance(c.bal, l.x.bal, fl);
      if v == 0.0 then ToMatched(Paired(c, l.x, t, fl, JS("EXACT_MATCH"), JU))
      else if Within(v, l.x.bal, t.abs, t.pct, fl) then ToMatched(Paired(c, l.x, t, fl, JS("TOLERANCE_MATCH"), JU))
      else ToUnmatched(Paired(c, l.x, t, fl, JU, JS("MISMATCH")))
}
function Matched(cs: seq<Item>, ls: seq<Item>, t: Tol, fl: real -> real): seq<Rec> {
  if |cs| == 0 then [] else
    var st := StepOf(cs[..|cs|-1], cs[|cs|-1], ls, t, fl);
    Matched(cs[..|cs|-1], ls, t, fl) + (if st.ToMatched? then [st.rec] else [])
}
function Unmatched(cs: seq<Item>, ls: seq<Item>, t: Tol, fl: real -> real): seq<Rec> {
  if |cs| == 0 then [] else
    var st := StepOf(cs[..|cs|-1], cs[|cs|-1], ls, t, fl);
    Unmatched(cs[..|cs|-1], ls, t, fl) + (if st.ToUnmatched? then [st.rec] else [])
}
// Ledger keys never joined, in first-appearance order.
function LedgerOnly(ls: seq<Item>, cs: seq<Item>, fl: real -> real): seq<Rec> {
  if |ls| == 0 then [] else
    var l := ls[|ls|-1];
    LedgerOnly(ls[..|ls|-1], cs, fl) + (if !Seen(ls[..|ls|-1], Key(l)) && !Seen(cs, Key(l)) then [NoConf(l, fl)] else [])
}
function ExactCount(m: seq<Rec>): nat { if |m| == 0 then 0 else ExactCount(m[..|m|-1]) + (if m[|m|-1].match_type == JS("EXACT_MATCH") then 1 else 0) }
function ToleranceCount(m: seq<Rec>): nat { if |m| == 0 then 0 else ToleranceCount(m[..|m|-1]) + (if m[|m|-1].match_type == JS("TOLERANCE_MATCH") then 1 else 0) }

predicate Huge(x: real) { x != 0.0 && (Abs(x) > 10000000000000000000000000000000000000000.0 || Abs(x) < 0.0000000000000000000000000000000000000001) }
predicate OutOfRange(cs: seq<Item>, ls: seq<Item>) { (exists x :: x in cs && Huge(x.bal)) || (exists x :: x in ls && Huge(x.bal)) }
function ConfList(pp: J, str: J -> string, num: J -> Opt<real>): seq<Item> { Confs(Arr(Get(pp, "confirmations")), str, num) }
function LedList(pp: J, str: J -> string, num: J -> Opt<real>): seq<Item> { Leds(Arr(Get(pp, "ledger_balances")), str, num) }
function Tolerances(pp: J, num: J -> Opt<real>): Tol {
  Tol(Num(Get(pp, "tolerance_abs"), num), Num(Get(pp, "tolerance_pct"), num), !(Get(pp, "tolerance_abs").JU? || Get(pp, "tolerance_abs").JN?) || !(Get(pp, "tolerance_pct").JU? || Get(pp, "tolerance_pct").JN?))
}

method TwinCompute(pp: J, str: J -> string, num: J -> Opt<real>, fl: real -> real) returns (o: Result)
  ensures o.Outside? <==> OutOfRange(ConfList(pp, str, num), LedList(pp, str, num))
  ensures o.Ok? ==> o.d.tolerance_used.abs == (if num(Get(pp, "tolerance_abs")).Some? then num(Get(pp, "tolerance_abs")).x else 0.0) && o.d.tolerance_used.pct == (if num(Get(pp, "tolerance_pct")).Some? then num(Get(pp, "tolerance_pct")).x else 0.0)
  ensures o.Ok? ==> (o.d.tolerance_used.declared_by_caller <==> (!Get(pp, "tolerance_abs").JU? && !Get(pp, "tolerance_abs").JN?) || (!Get(pp, "tolerance_pct").JU? && !Get(pp, "tolerance_pct").JN?))
  ensures o.Ok? ==> o.d.total_confirmations == |ConfList(pp, str, num)| && o.d.total_ledger_balances == |LedList(pp, str, num)|
  ensures o.Ok? ==> o.d.matched_count == |o.d.matched| && o.d.unmatched_count == |o.d.unmatched|
  ensures o.Ok? ==> o.d.exact_count == ExactCount(o.d.matched) && o.d.tolerance_count == ToleranceCount(o.d.matched) && o.d.exact_count + o.d.tolerance_count == o.d.matched_count
  ensures o.Ok? ==> o.d.duplicate_confirmation_keys == Dups(ConfList(pp, str, num)) && o.d.duplicate_ledger_keys == Dups(LedList(pp, str, num))
  ensures o.Ok? ==> o.d.matched == Matched(ConfList(pp, str, num), LedList(pp, str, num), o.d.tolerance_used, fl)
  ensures o.Ok? ==> o.d.unmatched == Unmatched(ConfList(pp, str, num), LedList(pp, str, num), o.d.tolerance_used, fl) + LedgerOnly(LedList(pp, str, num), ConfList(pp, str, num), fl)
  ensures o.Ok? ==> forall m :: m in o.d.matched && m.match_type == JS("EXACT_MATCH") ==> m.variance == Some(0.0) && m.reason == JU
  ensures o.Ok? ==> forall m :: m in o.d.matched && m.match_type == JS("TOLERANCE_MATCH") ==> m.variance.Some? && m.variance.x != 0.0 && Abs(m.variance.x) <= o.d.tolerance_used.abs
  ensures o.Ok? ==> forall m :: m in o.d.matched ==> (m.match_type == JS("EXACT_MATCH") || m.match_type == JS("TOLERANCE_MATCH")) && m.reason == JU && m.confirmation_id.Some? && m.ledger_balance.Some?
  ensures o.Ok? ==> forall m :: m in o.d.unmatched ==> m.match_type == JU && (m.reason == JS("MISMATCH") || m.reason == JS("NO_LEDGER_BALANCE") || m.reason == JS("NO_CONFIRMATION"))
  ensures o.Ok? ==> forall m :: m in o.d.unmatched && m.reason == JS("MISMATCH") ==> m.variance.Some? && m.variance.x != 0.0
{
  var cs := ConfList(pp, str, num);
  var ls := LedList(pp, str, num);
  if OutOfRange(cs, ls) { return Outside; }
  var t := Tolerances(pp, num);
  var m := Matched(cs, ls, t, fl);
  var u := Unmatched(cs, ls, t, fl) + LedgerOnly(ls, cs, fl);
  MatchedFacts(cs, ls, t, fl);
  UnmatchedFacts(cs, ls, t, fl);
  LedgerFacts(ls, cs, fl);
  o := Ok(Out(t, |cs|, |ls|, |m|, ExactCount(m), ToleranceCount(m), |u|, Dups(cs), Dups(ls), m, u));
}

predicate GoodMatched(r: Rec, t: Tol) {
  (r.match_type == JS("EXACT_MATCH") || r.match_type == JS("TOLERANCE_MATCH")) && r.reason == JU && r.confirmation_id.Some? && r.ledger_balance.Some? && r.variance.Some?
  && (r.match_type == JS("EXACT_MATCH") ==> r.variance.x == 0.0)
  && (r.match_type == JS("TOLERANCE_MATCH") ==> r.variance.x != 0.0 && Abs(r.variance.x) <= t.abs)
}
lemma Names()
  ensures JS("EXACT_MATCH") != JS("TOLERANCE_MATCH")
  ensures JS("MISMATCH") != JS("NO_LEDGER_BALANCE") && JS("MISMATCH") != JS("NO_CONFIRMATION")
{
  assert "EXACT_MATCH"[0] != "TOLERANCE_MATCH"[0]; assert "MISMATCH"[0] != "NO_LEDGER_BALANCE"[0]; assert "MISMATCH"[0] != "NO_CONFIRMATION"[0];
}
lemma MatchedFacts(cs: seq<Item>, ls: seq<Item>, t: Tol, fl: real -> real)
  ensures forall r :: r in Matched(cs, ls, t, fl) ==> GoodMatched(r, t)
  ensures ExactCount(Matched(cs, ls, t, fl)) + ToleranceCount(Matched(cs, ls, t, fl)) == |Matched(cs, ls, t, fl)|
{
  if |cs| > 0 {
    Names();
    var p := Matched(cs[..|cs|-1], ls, t, fl);
    MatchedFacts(cs[..|cs|-1], ls, t, fl);
    var st := StepOf(cs[..|cs|-1], cs[|cs|-1], ls, t, fl);
    if st.ToMatched? {
      assert GoodMatched(st.rec, t);
      var all := p + [st.rec];
      assert all[..|all|-1] == p;
      assert Matched(cs, ls, t, fl) == all;
      assert st.rec.match_type == JS("EXACT_MATCH") || st.rec.match_type == JS("TOLERANCE_MATCH");
    } else {
      assert Matched(cs, ls, t, fl) == p;
    }
  }
}
lemma UnmatchedFacts(cs: seq<Item>, ls: seq<Item>, t: Tol, fl: real -> real)
  ensures forall r :: r in Unmatched(cs, ls, t, fl) ==> r.match_type == JU && (r.reason == JS("MISMATCH") || r.reason == JS("NO_LEDGER_BALANCE")) && (r.reason == JS("MISMATCH") ==> r.variance.Some? && r.variance.x != 0.0)
{
  if |cs| > 0 { Names(); UnmatchedFacts(cs[..|cs|-1], ls, t, fl); }
}
lemma LedgerFacts(ls: seq<Item>, cs: seq<Item>, fl: real -> real)
  ensures forall r :: r in LedgerOnly(ls, cs, fl) ==> r.match_type == JU && r.reason == JS("NO_CONFIRMATION")
{ if |ls| > 0 { LedgerFacts(ls[..|ls|-1], cs, fl); } }

// ---------- examples, with a rounding that changes nothing ----------
function Same(x: real): real { x }
lemma ExampleRounding()
  ensures Round2(1.005, Same) == 1.01 && Round2(1.004, Same) == 1.0 && Round2(-1.005, Same) == -1.0
  ensures Variance(5.0, 3.0, Same) == 2.0
{
  assert (Same(1.005 * 100.0) + 0.5).Floor == 101;
  assert (Same(1.004 * 100.0) + 0.5).Floor == 100;
  assert (Same(-1.005 * 100.0) + 0.5).Floor == -100;
  assert (Same(2.0 * 100.0) + 0.5).Floor == 200;
}
lemma ExampleWithin()
  ensures Within(7.0, 100.0, 7.0, 7.0, Same) && !Within(8.0, 100.0, 7.0, 9.0, Same) && !Within(8.0, 100.0, 9.0, 7.0, Same)
  ensures Within(-7.0, 100.0, 7.0, 7.0, Same) && Within(5.0, 0.0, 5.0, 0.0, Same) && !Within(5.0, 100.0, 5.0, 0.0, Same)
  ensures !Huge(0.0) && !Huge(1.0) && Huge(100000000000000000000000000000000000000000.0)
{ }
lemma ExampleSteps()
  ensures StepOf([], Item("1", "a", "bank", 5.0), [], Tol(0.0, 0.0, false), Same).ToUnmatched?
  ensures StepOf([Item("0", "a", "bank", 1.0)], Item("1", "a", "bank", 5.0), [], Tol(0.0, 0.0, false), Same) == Skip
  ensures FirstWith([Item("", "a", "bank", 1.0), Item("", "a", "bank", 2.0)], "a::bank") == Some(Item("", "a", "bank", 1.0))
  ensures |Dups([Item("", "a", "b", 1.0), Item("", "a", "b", 2.0)])| == 1 && |Dups([Item("", "a", "b", 1.0)])| == 0
  ensures Key(Item("", "a", "bank", 0.0)) == "a::bank"
  ensures S(JS(" a "), (v: J) => "") == "a" && Field(JB(false), "x") == JB(false)
{
  assert Key(Item("0", "a", "bank", 1.0)) == "a::bank" == Key(Item("1", "a", "bank", 5.0));
  assert Item("0", "a", "bank", 1.0) in [Item("0", "a", "bank", 1.0)];
  var two := [Item("", "a", "b", 1.0), Item("", "a", "b", 2.0)];
  assert two[..1] == [two[0]]; assert two[0] in two[..1]; assert [two[0]][..0] == [];
}
lemma ExampleFiltering()
  ensures TypeOf(JO([], map[]), (v: J) => "") == "bank"
  ensures |Confs([JO([], map["counterparty_id" := JS("A")])], (v: J) => "", (v: J) => Nil)| == 0
  ensures |Leds([JO([], map[])], (v: J) => "", (v: J) => Nil)| == 0
{
  var str := (v: J) => ""; var num: J -> Opt<real> := (v: J) => Nil;
  var x := JO([], map["counterparty_id" := JS("A")]);
  assert "confirmation_id" != "counterparty_id" by { assert "confirmation_id"[2] != "counterparty_id"[2]; }
  assert S(Field(x, "confirmation_id"), str) == "";
  assert [x][..0] == []; assert [JO([], map[])][..0] == [];
  assert Field(JO([], map[]), "type") == JU; assert Field(JO([], map[]), "counterparty_id") == JU;
}

method AssertSpec(pp: J, str: J -> string, num: J -> Opt<real>, fl: real -> real)
{
  hide *;
  var o := TwinCompute(pp, str, num, fl);
  assert o.Outside? <==> OutOfRange(ConfList(pp, str, num), LedList(pp, str, num));
  assert o.Ok? ==> o.d.tolerance_used.abs == (if num(Get(pp, "tolerance_abs")).Some? then num(Get(pp, "tolerance_abs")).x else 0.0) && o.d.tolerance_used.pct == (if num(Get(pp, "tolerance_pct")).Some? then num(Get(pp, "tolerance_pct")).x else 0.0);
  assert o.Ok? ==> (o.d.tolerance_used.declared_by_caller <==> (!Get(pp, "tolerance_abs").JU? && !Get(pp, "tolerance_abs").JN?) || (!Get(pp, "tolerance_pct").JU? && !Get(pp, "tolerance_pct").JN?));
  assert o.Ok? ==> o.d.total_confirmations == |ConfList(pp, str, num)| && o.d.total_ledger_balances == |LedList(pp, str, num)|;
  assert o.Ok? ==> o.d.matched_count == |o.d.matched| && o.d.unmatched_count == |o.d.unmatched|;
  assert o.Ok? ==> o.d.exact_count == ExactCount(o.d.matched) && o.d.tolerance_count == ToleranceCount(o.d.matched) && o.d.exact_count + o.d.tolerance_count == o.d.matched_count;
  assert o.Ok? ==> o.d.duplicate_confirmation_keys == Dups(ConfList(pp, str, num)) && o.d.duplicate_ledger_keys == Dups(LedList(pp, str, num));
  assert o.Ok? ==> o.d.matched == Matched(ConfList(pp, str, num), LedList(pp, str, num), o.d.tolerance_used, fl);
  assert o.Ok? ==> o.d.unmatched == Unmatched(ConfList(pp, str, num), LedList(pp, str, num), o.d.tolerance_used, fl) + LedgerOnly(LedList(pp, str, num), ConfList(pp, str, num), fl);
  assert o.Ok? ==> forall m :: m in o.d.matched && m.match_type == JS("EXACT_MATCH") ==> m.variance == Some(0.0) && m.reason == JU;
  assert o.Ok? ==> forall m :: m in o.d.matched && m.match_type == JS("TOLERANCE_MATCH") ==> m.variance.Some? && m.variance.x != 0.0 && Abs(m.variance.x) <= o.d.tolerance_used.abs;
  assert o.Ok? ==> forall m :: m in o.d.matched ==> (m.match_type == JS("EXACT_MATCH") || m.match_type == JS("TOLERANCE_MATCH")) && m.reason == JU && m.confirmation_id.Some? && m.ledger_balance.Some?;
  assert o.Ok? ==> forall m :: m in o.d.unmatched ==> m.match_type == JU && (m.reason == JS("MISMATCH") || m.reason == JS("NO_LEDGER_BALANCE") || m.reason == JS("NO_CONFIRMATION"));
  assert o.Ok? ==> forall m :: m in o.d.unmatched && m.reason == JS("MISMATCH") ==> m.variance.Some? && m.variance.x != 0.0;
}
