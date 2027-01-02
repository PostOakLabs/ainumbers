datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
// Product and quotient are opaque so the solver treats them as terms; ExampleCommon checks them.
opaque function Mul(a: real, b: real): real { a * b }
opaque function Div(a: real, b: real): real
  requires b != 0.0
{ a / b }
function Abs(x: real): real { if x < 0.0 then -x else x }
lemma ExampleCommon()
  ensures Mul(6.0, 2.0) == 12.0 && Div(6.0, 2.0) == 3.0 && Abs(-2.0) == 2.0 && Abs(2.0) == 2.0
  ensures Get(JN, "a") == JU
{
  reveal Mul();
  reveal Div();
}

function In(v: J, fallback: real, num: J -> Opt<real>): real
{
  var n := num(v);
  if n.Some? then n.x else fallback
}
function Read(p: J, key: string, fallback: real, num: J -> Opt<real>): real { In(Get(p,key), fallback,num) }
function Cash(p: J): seq<J> { if Get(p,"cash_flows").JA? then Get(p,"cash_flows").a else [] }
function Cap(n: real): nat { var k := (n + 0.5).Floor; if k > 1 then k else 1 }
function R6(x: real, fl: real -> real): real { fl((fl(x * 1000000.0) + 0.5).Floor as real / 1000000.0) }

predicate Digit(c: char) { '0' <= c <= '9' }
function Dec(c: char): int { c as int - '0' as int }
predicate DateLike(s: string) {
  |s| == 10 && s[4] == '-' && s[7] == '-' &&
  (forall i :: 0 <= i < 10 && i != 4 && i != 7 ==> Digit(s[i])) &&
  1900 <= Year(s) <= 2100 && 1 <= Month(s) <= 12 && 1 <= Day(s) <= 31
}
function Year(s: string): int requires |s| >= 4 { 1000*Dec(s[0])+100*Dec(s[1])+10*Dec(s[2])+Dec(s[3]) }
function Month(s: string): int requires |s| >= 7 { 10*Dec(s[5])+Dec(s[6]) }
function Day(s: string): int requires |s| >= 10 { 10*Dec(s[8])+Dec(s[9]) }
function Jdn(y: int, m: int, d: int): int {
  var a := (14-m)/12;
  var yy := y+4800-a;
  var mm := m+12*a-3;
  d+(153*mm+2)/5+365*yy+yy/4-yy/100+yy/400-32045
}
function DateDay(s: string): int { if |s| == 10 then Jdn(Year(s),Month(s),Day(s)) else 0 }
predicate Kept(v: J) { Get(v,"date").JS? && |Get(v,"date").s| >= 8 }
function Keep(xs: seq<J>): seq<J>
  decreases |xs|
{
  if |xs| == 0 then [] else (Keep(xs[..|xs|-1]) + (if Kept(xs[|xs|-1]) then [xs[|xs|-1]] else []))
}
function Date(v: J): string { if Get(v,"date").JS? then Get(v,"date").s else "" }
function Exponent(xs: seq<J>, i: nat, fl: real -> real): real
  requires i < |xs|
{
  -fl((DateDay(Date(xs[i])) - DateDay(Date(xs[0]))) as real / 365.0)
}

function NpvWalk(xs: seq<J>, n: nat, r: real, num: J -> Opt<real>, pow: (real, real) -> Opt<real>, fl: real -> real): Opt<real>
  requires n <= |xs|
  decreases n
{
  if n == 0 then Some(0.0) else (
    var prev := NpvWalk(xs, n-1, r, num, pow, fl);
    var factor := pow(fl(1.0+r), Exponent(xs,n-1,fl));
    var amount := In(Get(xs[n-1], "amount"),0.0,num);
    if prev.Some? && factor.Some? then Some(fl(prev.x + fl(Mul(amount, factor.x)))) else Nil)
}
function Npv(xs: seq<J>, r: real, num: J -> Opt<real>, pow: (real, real) -> Opt<real>, fl: real -> real): Opt<real>
{ NpvWalk(xs, |xs|, r, num, pow, fl) }
function SameSign(a: real, b: real): bool { (a > 0.0 && b > 0.0) || (a < 0.0 && b < 0.0) }
function Mid(a: real, b: real, fl: real -> real): real { fl(fl(a+b)/2.0) }
function Narrow(a: real, b: real, fl: real -> real): real { fl(fl(b-a)/2.0) }
datatype S = S(rate: real, steps: nat, converged: bool)
function Work(a: real, b: real, fa: real, tol: real, n: nat, eval: real -> Opt<real>, fl: real -> real): S
  requires n > 0
  decreases n
{
  var mid := Mid(a,b,fl);
  var f := eval(mid);
  if f.Nil? then S(0.0,1,false)
  else if Abs(f.x) < tol || Narrow(a,b,fl) < tol then S(mid,1,true)
  else if n == 1 then S(mid,1,false)
  else (
    var rest := if SameSign(fa,f.x) then Work(mid,b,f.x,tol,n-1,eval,fl) else Work(a,mid,fa,tol,n-1,eval,fl);
    S(rest.rate, 1+rest.steps, rest.converged))
}
lemma StepCount(a: real, b: real, fa: real, tol: real, n: nat, eval: real -> Opt<real>, fl: real -> real)
  requires n > 0
  ensures 1 <= Work(a,b,fa,tol,n,eval,fl).steps <= n
  decreases n
{
  var m := Mid(a,b,fl);
  var f := eval(m);
  if f.Some? && !(Abs(f.x) < tol || Narrow(a,b,fl) < tol) && n > 1 {
    if SameSign(fa,f.x) { StepCount(m,b,f.x,tol,n-1,eval,fl); }
    else { StepCount(a,m,fa,tol,n-1,eval,fl); }
  }
}

function LO(p: J, num: J -> Opt<real>, fl: real -> real): real { Read(p,"bracket_lo",fl(-0.9999),num) }
function HI(p: J, num: J -> Opt<real>): real { Read(p,"bracket_hi",10.0,num) }
function TOL(p: J, num: J -> Opt<real>, fl: real -> real): real { Read(p,"tolerance",fl(0.000000001),num) }
function LIMIT(p: J, num: J -> Opt<real>): nat { Cap(Read(p,"max_iterations",200.0,num)) }
predicate OffDomain(p: J, num: J -> Opt<real>, fl: real -> real) {
  LO(p,num,fl) < -1.0 || LO(p,num,fl) > 20.0 || HI(p,num) < -1.0 || HI(p,num) > 20.0 || LIMIT(p,num) > 512 || |Cash(p)| > 16 ||
  (exists i :: 0 <= i < |Cash(p)| && (Abs(In(Get(Cash(p)[i],"amount"),0.0,num)) > 1000000000000.0  || (Kept(Cash(p)[i]) && (!DateLike(Date(Cash(p)[i])) || (|Keep(Cash(p))| > 0 && (DateDay(Date(Cash(p)[i])) - DateDay(Date(Keep(Cash(p))[0])) > 5475 || DateDay(Date(Keep(Cash(p))[0])) - DateDay(Date(Cash(p)[i])) > 5475))))))
}
function NP(p: J, r: real, num: J -> Opt<real>, pow: (real, real) -> Opt<real>, fl: real -> real): Opt<real>
{ Npv(Keep(Cash(p)),r,num,pow,fl) }
predicate Reject(p: J, num: J -> Opt<real>, pow: (real, real) -> Opt<real>, fl: real -> real) {
  var a := NP(p,LO(p,num,fl),num,pow,fl);
  var b := NP(p,HI(p,num),num,pow,fl);
  a.Nil? || b.Nil? || (a.Some? && b.Some? && ((a.x < 0.0 && b.x < 0.0) || (a.x > 0.0 && b.x > 0.0)))
}
function Search(p: J, num: J -> Opt<real>, pow: (real, real) -> Opt<real>, fl: real -> real): S
  requires !Reject(p,num,pow,fl)
{
  Work(LO(p,num,fl),HI(p,num),NP(p,LO(p,num,fl),num,pow,fl).x,TOL(p,num,fl),LIMIT(p,num),r => NP(p,r,num,pow,fl),fl)
}

datatype Out = Out(xirr_pct: real, num_cash_flows: nat, anchor_date: Opt<string>, iterations: nat, converged: bool, bracket_lo_pct: real, bracket_hi_pct: real, tolerance: real, method_: string, day_count_convention: string)
datatype Result = Outside | Done(d: Out)

method TwinCompute(p: J, num: J -> Opt<real>, pow: (real, real) -> Opt<real>, fl: real -> real) returns (o: Result)
  ensures o.Outside? <==> OffDomain(p,num,fl)
  ensures o.Done? ==> o.d.num_cash_flows == |Keep(Cash(p))|
  ensures o.Done? ==> o.d.bracket_lo_pct == R6(fl(LO(p,num,fl) * 100.0),fl)
  ensures o.Done? ==> o.d.bracket_hi_pct == R6(fl(HI(p,num) * 100.0),fl)
  ensures o.Done? ==> o.d.tolerance == TOL(p,num,fl)
  ensures o.Done? ==> o.d.method_ == "bisection"
  ensures o.Done? ==> (|Keep(Cash(p))| < 2 || Reject(p,num,pow,fl)) ==> o.d.iterations == 0 && !o.d.converged && o.d.xirr_pct == R6(fl(0.0),fl)
  ensures o.Done? ==> (|Keep(Cash(p))| >= 2 && !Reject(p,num,pow,fl)) ==> o.d.iterations == Search(p,num,pow,fl).steps
  ensures o.Done? ==> (|Keep(Cash(p))| >= 2 && !Reject(p,num,pow,fl)) ==> o.d.converged == Search(p,num,pow,fl).converged
  ensures o.Done? ==> (|Keep(Cash(p))| >= 2 && !Reject(p,num,pow,fl)) ==> o.d.xirr_pct == R6(fl(Search(p,num,pow,fl).rate*100.0),fl)
  ensures o.Done? ==> o.d.day_count_convention == "ACT/365"
  ensures o.Done? ==> o.d.anchor_date == (if |Keep(Cash(p))| >= 2 then Some(Date(Keep(Cash(p))[0])) else Nil)
{
  if OffDomain(p,num,fl) { return Outside; }
  var xs := Keep(Cash(p));
  var low := LO(p,num,fl);
  var high := HI(p,num);
  var a := NP(p,low,num,pow,fl);
  var b := NP(p,high,num,pow,fl);
  var answer := if |xs| < 2 || a.Nil? || b.Nil? || SameSign(a.x,b.x) then S(0.0,0,false)
    else Work(low,high,a.x,TOL(p,num,fl),LIMIT(p,num),r => NP(p,r,num,pow,fl),fl);
  o := Done(Out(R6(fl(answer.rate*100.0),fl), |xs|, if |xs| >= 2 then Some(Date(xs[0])) else Nil, answer.steps, answer.converged,
    R6(fl(low * 100.0),fl), R6(fl(high * 100.0),fl), TOL(p,num,fl), "bisection", "ACT/365"));
}
lemma ExampleArith()
  ensures Mid(0.0,4.0,x=>x) == 2.0 && Narrow(1.0,3.0,x=>x) == 1.0
  ensures R6(0.1234568,x=>x) == 0.123457 && Cap(0.0) == 1 && Cap(4.6) == 5
  ensures SameSign(-2.0,-3.0) && SameSign(2.0,3.0) && !SameSign(-2.0,3.0) && !SameSign(0.0,1.0)
{
}
lemma ExampleSearch()
  ensures Work(0.0,4.0,-3.0,0.0,2,x=>Some(x-3.0),x=>x) == S(3.0,2,false)
  ensures Work(0.0,4.0,3.0,0.1,2,x=>Some(x),x=>x) == S(3.0,2,false)
  ensures Work(0.0,4.0,-1.0,0.1,2,x=>Some(x-1.0),x=>x) == S(1.0,2,true)
  ensures Work(0.0,4.0,-1.0,3.0,2,x=>Some(x+20.0),x=>x) == S(2.0,1,true)
  ensures Work(0.0,4.0,-1.0,0.0,2,x=>Nil,x=>x) == S(0.0,1,false)
  ensures Work(0.0,4.0,-1.0,2.0,1,x=>Some(2.0),x=>x) == S(2.0,1,false)
{
  assert Mid(0.0,4.0,x=>x) == 2.0;
  assert Mid(2.0,4.0,x=>x) == 3.0;
  assert Mid(0.0,2.0,x=>x) == 1.0;
}

lemma ExampleDates()
  ensures DateDay("2008-03-01") - DateDay("2008-01-01") == 60
  ensures DateDay("2009-03-01") - DateDay("2009-01-01") == 59
{
}
lemma ExampleJdn2000()
  ensures DateDay("2000-01-01") == 2451545
{
  assert Year("2000-01-01") == 2000 && Month("2000-01-01") == 1 && Day("2000-01-01") == 1;
}

method AssertSpec(p: J, num: J -> Opt<real>, pow: (real, real) -> Opt<real>, fl: real -> real)
{
  hide *;
  var o := TwinCompute(p, num, pow, fl);
  assert o.Outside? <==> OffDomain(p,num,fl);
  assert o.Done? ==> o.d.num_cash_flows == |Keep(Cash(p))|;
  assert o.Done? ==> o.d.bracket_lo_pct == R6(fl(LO(p,num,fl) * 100.0),fl);
  assert o.Done? ==> o.d.bracket_hi_pct == R6(fl(HI(p,num) * 100.0),fl);
  assert o.Done? ==> o.d.tolerance == TOL(p,num,fl);
  assert o.Done? ==> o.d.method_ == "bisection";
  assert o.Done? ==> (|Keep(Cash(p))| < 2 || Reject(p,num,pow,fl)) ==> o.d.iterations == 0 && !o.d.converged && o.d.xirr_pct == R6(fl(0.0),fl);
  assert o.Done? ==> (|Keep(Cash(p))| >= 2 && !Reject(p,num,pow,fl)) ==> o.d.iterations == Search(p,num,pow,fl).steps;
  assert o.Done? ==> (|Keep(Cash(p))| >= 2 && !Reject(p,num,pow,fl)) ==> o.d.converged == Search(p,num,pow,fl).converged;
  assert o.Done? ==> (|Keep(Cash(p))| >= 2 && !Reject(p,num,pow,fl)) ==> o.d.xirr_pct == R6(fl(Search(p,num,pow,fl).rate*100.0),fl);
  assert o.Done? ==> o.d.day_count_convention == "ACT/365";
  assert o.Done? ==> o.d.anchor_date == (if |Keep(Cash(p))| >= 2 then Some(Date(Keep(Cash(p))[0])) else Nil);
}
