datatype J = Missing | Other | NonFinite | Nil | S(text:string) | B(bit:bool) | R(number:real) | A(items:seq<J>) | O(fields:map<string,J>)
const MaxWhole := 9007199254740991
function Get(j:J,k:string):J { if j.O? && k in j.fields then j.fields[k] else Missing }
function Num(j:J):real {if j.R? then j.number else 0.0}
function Txt(j:J):string {if j.S? then j.text else ""}
function IsNull(j:J):bool {j.Missing? || j.Nil?}
predicate Unsafe(j:J) decreases j {
  if j.R? then j.number == j.number.Floor as real && (j.number.Floor < -MaxWhole || j.number.Floor > MaxWhole)
  else if j.A? then exists i | 0<=i<|j.items| :: Unsafe(j.items[i])
  else if j.O? then exists k | k in j.fields :: Unsafe(j.fields[k])
  else false
}
datatype Payload = Accepted(ratio:real, rows:J, trace:string, status:string) | Rejected(failureTrace:string, errors:seq<string>)
datatype Result = Inside(p:Payload,flags:seq<string>) | Outside(reason:string)
function Dec(n:nat):string decreases n {(if n<10 then [] else Dec(n/10))+[((n%10)+48) as char]}
function Half(q:real):nat {if q<0.0 then 0 else (q+0.5).Floor}
function Bps(q:real):string {var r:=Half(10.0*q);Dec(r/10)+"."+Dec(r%10)}
function RatioText(r:nat):string {
  if r%100==0 then Dec(r/100) else Dec(r/100)+"."+Dec((r/10)%10)+(if r%10==0 then "" else Dec(r%10))
}
function UTF16(s:string):nat {if |s|==0 then 0 else (if (s[0] as int)>65535 then 2 else 1)+UTF16(s[1..])}
function Count(j:J,hi:nat):bool {j.R? && 1.0<=j.number<=hi as real && j.number==j.number.Floor as real}
function Spread(j:J):bool {j.R? && 0.0<j.number<=10000.0}
function Cat(s:J):bool {s.S? && 1<=UTF16(s.text)<=80}
function Cats(j:J):bool {j.A? && 1<=|j.items|<=50 && (forall i | 0<=i<|j.items| :: Cat(j.items[i]))}
function Errors(p:J):seq<string> {
 (if Count(Get(p,"orders_covered"),1000000) then [] else ["INVALID_ORDERS"]) +
 (if Count(Get(p,"shares_covered"),1000000000) then [] else ["INVALID_SHARES"]) +
 (if Spread(Get(p,"avg_effective_spread_bps")) then [] else ["INVALID_EFFECTIVE"]) +
 (if Spread(Get(p,"avg_quoted_spread_bps")) then [] else ["INVALID_QUOTED"]) +
 (if Get(p,"declared_categories").Missing? || Cats(Get(p,"declared_categories")) then [] else ["INVALID_CATEGORIES"])
}
function Phrase(c:string):string {
 if c=="INVALID_ORDERS" then "orders_covered must be an integer in [1, 1000000]"
 else if c=="INVALID_SHARES" then "shares_covered must be an integer in [1, 1000000000]"
 else if c=="INVALID_EFFECTIVE" then "avg_effective_spread_bps must be a finite number in (0, 10000]"
 else if c=="INVALID_QUOTED" then "avg_quoted_spread_bps must be a finite number in (0, 10000]"
 else "declared_categories must be an array of 1 to 50 non-empty strings of at most 80 characters"
}
function Reasons(s:seq<string>):string {
 if |s|==0 then "" else Phrase(s[0])+(if |s|==1 then "" else "; "+Reasons(s[1..]))
}
function RejectionTrace(err:seq<string>):string {
 "fail-closed: "+Reasons(err)+"; no publication rows composed -- correct the named inputs and resubmit. Arithmetic of caller-declared covered-order and spread declarations only: no market data, tape, venue, or order-management system is read, and covered orders/shares are your declarations, never observations this kernel makes."
}
function BadFlags(err:seq<string>):seq<string> {["DOMAIN_ERROR"]+seq(|err|,i requires 0<=i<|err| => "R605_"+err[i])}
function RawRatio(data:J):real {
 var q:=Num(Get(data,"avg_quoted_spread_bps")); if q<=0.0 then 0.0 else Num(Get(data,"avg_effective_spread_bps"))/q
}
function CentRatio(p:J):nat {Half(RawRatio(p)*100.0)}
function RateRatio(p:J):real {CentRatio(p) as real/100.0}
function Trace(p:J):string {
 Bps(Num(Get(p,"avg_effective_spread_bps")))+"/"+Bps(Num(Get(p,"avg_quoted_spread_bps")))+" = "+RatioText(CentRatio(p))+" effective-to-quoted"
}
function PubRows(p:J):J {
 var c:=Get(p,"declared_categories"); if !c.A? then Missing else
 var n:=c.items;var r:=R(RateRatio(p));
 A(seq(|n|,i requires 0<=i<|n| => O(map["category":=n[i],"eq_ratio":=r,"orders_covered":=Get(p,"orders_covered"),"shares_covered":=Get(p,"shares_covered")])))
}
function TextList(x:seq<string>):J {A(seq(|x|,i requires 0<=i<|x| => S(x[i])))}
function Serialize(p:Payload):J {
  if p.Rejected? then O(map["eq_ratio":=Nil,"publication_rows":=Nil,"trace":=S(p.failureTrace),"overall":=Nil,"domain_errors":=TextList(p.errors)])
  else O(map["eq_ratio":=R(p.ratio),"trace":=S(p.trace),"overall":=S(p.status)]+(if p.rows.Missing? then map[] else map["publication_rows":=p.rows]))
}
method TwinCompute(p:J) returns (o:Result)
  ensures o.Outside? == (Unsafe(p) || (!Unsafe(p) && Errors(p)==[] && RawRatio(p)>MaxWhole as real))
  ensures o.Outside? && Unsafe(p) ==> o.reason=="input_whole"
  ensures o.Outside? && (!Unsafe(p) && Errors(p)==[] && RawRatio(p)>MaxWhole as real) ==> o.reason=="derived_ratio"
  ensures o.Inside? ==> (o.p.Accepted? == (Errors(p)==[]))
  ensures o.Inside? && o.p.Accepted? ==> o.p.ratio==Half(RawRatio(p)*100.0) as real/100.0
  ensures o.Inside? && o.p.Accepted? ==> o.p.rows==PubRows(p)
  ensures o.Inside? && o.p.Accepted? ==> o.p.trace==Trace(p)
  ensures o.Inside? && o.p.Accepted? ==> o.p.status=="PUBLICATION_ROWS_BUILT"
  ensures o.Inside? && o.p.Accepted? ==> o.flags==[]
  ensures o.Inside? && o.p.Accepted? ==> o.p.rows.Missing? == Get(p,"declared_categories").Missing?
  ensures o.Inside? && o.p.Rejected? ==> o.p.failureTrace==RejectionTrace(Errors(p))
  ensures o.Inside? && o.p.Rejected? ==> o.p.errors==Errors(p)
  ensures o.Inside? && o.p.Rejected? ==> o.flags==BadFlags(Errors(p))
{
 if Unsafe(p) { o:=Outside("input_whole"); }
 else { var es:=Errors(p);
  if |es|>0 { o:=Inside(Rejected(RejectionTrace(es),es),BadFlags(es)); }
  else if RawRatio(p)>MaxWhole as real { o:=Outside("derived_ratio"); }
  else { o:=Inside(Accepted(RateRatio(p),PubRows(p),Trace(p),"PUBLICATION_ROWS_BUILT"),[]); }
 }
}
method TwinComputeFull(p:J) returns (o:Result)
{
  o:=TwinCompute(p);
}

method AssertSpec(p:J)
{
 var o:=TwinCompute(p);
 assert o.Outside? == (Unsafe(p) || (!Unsafe(p) && Errors(p)==[] && RawRatio(p)>MaxWhole as real));
 assert o.Outside? && Unsafe(p) ==> o.reason=="input_whole";
 assert o.Outside? && (!Unsafe(p) && Errors(p)==[] && RawRatio(p)>MaxWhole as real) ==> o.reason=="derived_ratio";
 assert o.Inside? ==> (o.p.Accepted? == (Errors(p)==[]));
 assert o.Inside? && o.p.Accepted? ==> o.p.ratio==Half(RawRatio(p)*100.0) as real/100.0;
 assert o.Inside? && o.p.Accepted? ==> o.p.rows==PubRows(p);
 assert o.Inside? && o.p.Accepted? ==> o.p.trace==Trace(p);
 assert o.Inside? && o.p.Accepted? ==> o.p.status=="PUBLICATION_ROWS_BUILT";
 assert o.Inside? && o.p.Accepted? ==> o.flags==[];
 assert o.Inside? && o.p.Accepted? ==> o.p.rows.Missing? == Get(p,"declared_categories").Missing?;
 assert o.Inside? && o.p.Rejected? ==> o.p.failureTrace==RejectionTrace(Errors(p));
 assert o.Inside? && o.p.Rejected? ==> o.p.errors==Errors(p);
 assert o.Inside? && o.p.Rejected? ==> o.flags==BadFlags(Errors(p));
}

// Published fixture: spec-canonical-preimage.
lemma ExamplePublication()
{
  var p := O(map["orders_covered" := R(1200.000000), "shares_covered" := R(450000.000000), "avg_effective_spread_bps" := R(3.2), "avg_quoted_spread_bps" := R(4.000000)]);
  assert Errors(p) == [];
  assert RawRatio(p) == 0.8;
  assert RateRatio(p) == 0.8;
  assert PubRows(p) == Missing;
  assert Trace(p) == "3.2/4.0 = 0.8 effective-to-quoted";
}

// Published fixture: opposite-verdict fail-closed all-zero inputs.
lemma ExampleZeroInputRefused()
{
  var p := O(map["orders_covered" := R(0.000000), "shares_covered" := R(0.000000), "avg_effective_spread_bps" := R(0.000000), "avg_quoted_spread_bps" := R(0.000000)]);
  assert Errors(p) == ["INVALID_ORDERS", "INVALID_SHARES", "INVALID_EFFECTIVE", "INVALID_QUOTED"];
}

// Published fixture: declared-categories publication-row builder.
lemma ExamplePublicationRows()
{
  var p := O(map["orders_covered" := R(5000.000000), "shares_covered" := R(2100000.000000), "avg_effective_spread_bps" := R(2.1), "avg_quoted_spread_bps" := R(4.2), "declared_categories" := A([S("US_LARGE_CAP")])]);
  assert RateRatio(p) == 0.5;
  var rows := PubRows(p);
  assert rows.A? && |rows.items| == 1;
  var cs := Get(p,"declared_categories");
  assert cs.A? && cs.items[0] == S("US_LARGE_CAP");
  assert rows.items[0].O?;
  assert Get(rows.items[0],"category") == S("US_LARGE_CAP");
  assert Get(rows.items[0],"eq_ratio") == R(0.5);
}
