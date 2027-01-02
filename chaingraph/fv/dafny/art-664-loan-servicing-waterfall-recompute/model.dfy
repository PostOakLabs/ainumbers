// Input values arrive tagged by JavaScript type; strings are UTF-16 code units.
datatype J = JUndef | JNull | JBool(b: bool) | JNum(txt: seq<int>, h: int) | JStr(s: seq<int>) | JArr(h: int) | JObj(h: int)

function U(t: string): seq<int>
{
  seq(|t|, i requires 0 <= i < |t| => t[i] as int)
}

predicate Truthy(v: J)
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(t, _) => t != U("0") && t != U("NaN")
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

// The === operator: values by content, objects by reference, NaN never equal.
predicate StrictEq(a: J, b: J)
{
  match a
  case JNum(t, _) => b.JNum? && b.txt == t && t != U("NaN")
  case JArr(h) => b.JArr? && b.h == h
  case JObj(h) => b.JObj? && b.h == h
  case _ => a == b
}


// Loan payment waterfall recompute over integer minor units, compared with the applied breakdown.

datatype Bucket = Bucket(name: J, bal: J, core: J)
datatype Entry = Entry(key: seq<int>, val: J)
datatype Delta = Delta(bucket: seq<int>, declared: bool, computed: int, core: int, delta: int)

predicate AllDigits(t: seq<int>)
{
  |t| > 0 && forall i :: 0 <= i < |t| ==> 48 <= t[i] <= 57
}

function Num(t: seq<int>): int
  decreases |t|
{
  if |t| == 0 then 0 else 10 * Num(t[..|t| - 1]) + (t[|t| - 1] - 48)
}

// A non-negative safe integer.
predicate Amount(v: J)
{
  v.JNum? && AllDigits(v.txt) && Num(v.txt) <= 9007199254740991
}

function Val(v: J): int
{
  if Amount(v) then Num(v.txt) else 0
}

predicate NegZero(v: J) { v.JNum? && v.txt == U("-0") }

predicate OrderValid(order: J, bs: seq<Bucket>)
{
  order.JArr? && |bs| > 0
  && forall i :: 0 <= i < |bs| ==> bs[i].name.JStr? && |bs[i].name.s| > 0 && forall j :: 0 <= j < i ==> bs[j].name != bs[i].name
}

function Name(b: Bucket): seq<int>
{
  if b.name.JStr? then b.name.s else []
}

predicate BalancesOk(bs: seq<Bucket>)
{
  forall i :: 0 <= i < |bs| ==> Amount(bs[i].bal)
}

function Balances(bs: seq<Bucket>): seq<int>
  ensures |Balances(bs)| == |bs|
  decreases |bs|
{
  if |bs| == 0 then [] else [Val(bs[0].bal)] + Balances(bs[1..])
}

function MinI(a: int, b: int): int { if a <= b then a else b }

function Applied(bal: seq<int>, rem: int): seq<int>
  ensures |Applied(bal, rem)| == |bal|
  decreases |bal|
{
  if |bal| == 0 then []
  else [MinI(rem, bal[0])] + Applied(bal[1..], rem - MinI(rem, bal[0]))
}

function Remaining(bal: seq<int>, rem: int): int
  decreases |bal|
{
  if |bal| == 0 then rem else Remaining(bal[1..], rem - MinI(rem, bal[0]))
}

function SeqSum(s: seq<int>): int
  decreases |s|
{
  if |s| == 0 then 0 else s[0] + SeqSum(s[1..])
}

lemma Conservation(bal: seq<int>, pay: int)
  ensures SeqSum(Applied(bal, pay)) + Remaining(bal, pay) == pay
  decreases |bal|
{
  if |bal| != 0 {
    Conservation(bal[1..], pay - MinI(pay, bal[0]));
    assert Applied(bal, pay)[1..] == Applied(bal[1..], pay - MinI(pay, bal[0]));
  }
}

lemma RemainingNonneg(bal: seq<int>, pay: int)
  requires 0 <= pay && forall i :: 0 <= i < |bal| ==> 0 <= bal[i]
  ensures 0 <= Remaining(bal, pay)
  decreases |bal|
{
  if |bal| != 0 {
    RemainingNonneg(bal[1..], pay - MinI(pay, bal[0]));
    assert 0 <= pay - MinI(pay, bal[0]);
  }
}

// Core keys that are not in the declared order.
function Extras(bs: seq<Bucket>, core: seq<Entry>): seq<Entry>
  decreases |core|
{
  if |core| == 0 then []
  else if exists i :: 0 <= i < |bs| && Name(bs[i]) == core[0].key then Extras(bs, core[1..])
  else [core[0]] + Extras(bs, core[1..])
}

// One row for each bucket of the union, in declared order and then the others.
datatype Row = Row(bucket: seq<int>, declared: bool, computed: int, val: J)

function Declared(bs: seq<Bucket>, applied: seq<int>): seq<Row>
  requires |applied| == |bs|
  decreases |bs|
{
  if |bs| == 0 then [] else [Row(Name(bs[0]), true, applied[0], bs[0].core)] + Declared(bs[1..], applied[1..])
}

function Others(es: seq<Entry>): seq<Row>
  decreases |es|
{
  if |es| == 0 then [] else [Row(es[0].key, false, 0, es[0].val)] + Others(es[1..])
}

function Deltas(rows: seq<Row>): seq<Delta>
  decreases |rows|
{
  if |rows| == 0 then []
  else
    var r := rows[0];
    (if Amount(r.val) then [Delta(r.bucket, r.declared, r.computed, Val(r.val), Val(r.val) - r.computed)] else []) + Deltas(rows[1..])
}

function BadRows(rows: seq<Row>): seq<seq<int>>
  decreases |rows|
{
  if |rows| == 0 then []
  else (if Amount(rows[0].val) then [] else [U("core_applied.") + rows[0].bucket]) + BadRows(rows[1..])
}

function BadBalances(bs: seq<Bucket>): seq<seq<int>>
  decreases |bs|
{
  if |bs| == 0 then []
  else (if Amount(bs[0].bal) then [] else [U("bucket_balances.") + Name(bs[0])]) + BadBalances(bs[1..])
}

predicate Outside(bs: seq<Bucket>, payment: J, core: seq<Entry>)
{
  NegZero(payment)
  || (exists i :: 0 <= i < |bs| && (Name(bs[i]) == U("__proto__") || NegZero(bs[i].bal) || NegZero(bs[i].core)))
  || (exists i :: 0 <= i < |core| && (core[i].key == U("__proto__") || NegZero(core[i].val)))
}

predicate Ready(order: J, bs: seq<Bucket>, payment: J, balances: J)
{
  OrderValid(order, bs) && Amount(payment) && balances.JObj? && BalancesOk(bs)
}

function Rows(bs: seq<Bucket>, pay: int, core: seq<Entry>): seq<Row>
{
  Declared(bs, Applied(Balances(bs), pay)) + Others(Extras(bs, core))
}

function MissingInputs(order: J, bs: seq<Bucket>, payment: J, balances: J, coreRaw: J, core: seq<Entry>): seq<seq<int>>
{
  (if OrderValid(order, bs) then [] else [U("application_order")])
  + (if Amount(payment) then [] else [U("payment_amount")])
  + (if balances.JObj? then [] else [U("bucket_balances")])
  + (if OrderValid(order, bs) && balances.JObj? then BadBalances(bs) else [])
  + (if !Ready(order, bs, payment, balances) then [] else if !coreRaw.JObj? then [U("core_applied")] else BadRows(Rows(bs, Val(payment), core)))
}

predicate AllZero(ds: seq<Delta>)
{
  forall i :: 0 <= i < |ds| ==> ds[i].delta == 0
}

datatype Out = Out(
  outOfDomain: bool,
  orderValid: bool,
  payment: J,
  ready: bool,
  applied: seq<int>,
  remainder: int,
  core: J,
  deltas: seq<Delta>,
  verdict: seq<int>,
  missing: seq<seq<int>>
)

method TwinCompute(order: J, bs: seq<Bucket>, payment: J, balances: J, coreRaw: J, core: seq<Entry>) returns (o: Out)
  ensures o.outOfDomain == Outside(bs, payment, core)
  ensures o.orderValid == OrderValid(order, bs)
  ensures o.payment == (if Amount(payment) then payment else JNull)
  ensures o.ready == Ready(order, bs, payment, balances)
  ensures o.applied == (if o.ready then Applied(Balances(bs), Val(payment)) else [])
  ensures o.remainder == (if o.ready then Remaining(Balances(bs), Val(payment)) else 0)
  ensures o.core == (if coreRaw.JObj? then coreRaw else JNull)
  ensures o.deltas == (if o.ready && coreRaw.JObj? then Deltas(Rows(bs, Val(payment), core)) else [])
  ensures o.verdict == (if !o.ready || !coreRaw.JObj? || |BadRows(Rows(bs, Val(payment), core))| > 0 then U("INDETERMINATE") else if AllZero(o.deltas) then U("MATCHES") else U("DIVERGES"))
  ensures o.missing == MissingInputs(order, bs, payment, balances, coreRaw, core)
  ensures o.ready ==> SeqSum(o.applied) + o.remainder == Val(payment)
{
  var ov := OrderValid(order, bs);
  var ready := Ready(order, bs, payment, balances);
  var applied: seq<int> := [];
  var remainder := 0;
  var deltas: seq<Delta> := [];
  var verdict := U("INDETERMINATE");
  if ready {
    applied := Applied(Balances(bs), Val(payment));
    remainder := Remaining(Balances(bs), Val(payment));
    Conservation(Balances(bs), Val(payment));
    if coreRaw.JObj? {
      var rows := Rows(bs, Val(payment), core);
      deltas := Deltas(rows);
      if |BadRows(rows)| == 0 {
        verdict := if AllZero(deltas) then U("MATCHES") else U("DIVERGES");
      }
    }
  }
  o := Out(Outside(bs, payment, core), ov, if Amount(payment) then payment else JNull, ready, applied, remainder,
    if coreRaw.JObj? then coreRaw else JNull, deltas, verdict, MissingInputs(order, bs, payment, balances, coreRaw, core));
}

method TwinComputeFull(order: J, bs: seq<Bucket>, payment: J, balances: J, coreRaw: J, core: seq<Entry>) returns (o: Out)
{
  o := TwinCompute(order, bs, payment, balances, coreRaw, core);
}

method AssertSpec(order: J, bs: seq<Bucket>, payment: J, balances: J, coreRaw: J, core: seq<Entry>)
{
  var o := TwinCompute(order, bs, payment, balances, coreRaw, core);
  assert o.outOfDomain == Outside(bs, payment, core);
  assert o.orderValid == OrderValid(order, bs);
  assert o.payment == (if Amount(payment) then payment else JNull);
  assert o.ready == Ready(order, bs, payment, balances);
  assert o.applied == (if o.ready then Applied(Balances(bs), Val(payment)) else []);
  assert o.remainder == (if o.ready then Remaining(Balances(bs), Val(payment)) else 0);
  assert o.core == (if coreRaw.JObj? then coreRaw else JNull);
  assert o.deltas == (if o.ready && coreRaw.JObj? then Deltas(Rows(bs, Val(payment), core)) else []);
  assert o.verdict == (if !o.ready || !coreRaw.JObj? || |BadRows(Rows(bs, Val(payment), core))| > 0 then U("INDETERMINATE") else if AllZero(o.deltas) then U("MATCHES") else U("DIVERGES"));
  assert o.missing == MissingInputs(order, bs, payment, balances, coreRaw, core);
  assert o.ready ==> SeqSum(o.applied) + o.remainder == Val(payment);
}
