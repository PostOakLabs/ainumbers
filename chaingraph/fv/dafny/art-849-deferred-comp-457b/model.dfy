datatype J = Missing | Nil | Other | Num(kind:nat, value:real) | Arr(items:seq<J>) | Obj(keys:seq<string>, fields:map<string,J>)
datatype Task = Task(node:J,path:string,depth:nat)
datatype Opt = No | Yes(value:real)
datatype A = A(saved:real,balance:real,annual:real,total:real,npv:real)
datatype B = B(investable:real,gross:real,liquidated:real,annual:real,total:real,npv:real)
datatype Advantage = Advantage(total:real,npv:real,even:real,verdict:string)
datatype Output = Rejected(errors:seq<string>,inputs:seq<Opt>,warnings:seq<string>, limits:seq<int>,note:string) | Accepted(errors:seq<string>,inputs:seq<Opt>,warnings:seq<string>,limits:seq<int>,note:string,tier:string,a:A,b:B,best:Advantage)
const Fields := ["annual_income_usd","deferral_usd","current_rate_pct","retirement_rate_pct","years_to_retirement","growth_rate_pct","withdrawal_years","taxable_return_pct","capital_gains_rate_pct"]
const Limits := [24500,8000,11250,2,49000]
const Note := "Scenario A defers the amount pre-tax and grows it at growth_rate_pct, taxed at retirement_rate_pct on withdrawal. Scenario B invests deferral x (1 - current rate) in a taxable account at taxable_return_pct, with capital_gains_rate_pct on the gain at liquidation. Withdrawals are level over withdrawal_years and discounted at growth_rate_pct for the NPV figures. break_even_retirement_rate_pct = 100 x (1 - taxable net / deferral balance), clamped to 0..100. Arithmetic over declared figures; not tax advice, and the plan document governs."
function At(j:J,k:string):J { if j.Obj? && k in j.fields then j.fields[k] else Missing }
function NatText(n:nat):string decreases n { if n<10 then [('0' as int+n) as char] else NatText(n/10)+[('0' as int+n%10) as char] }
function Units(s:string):seq<int> decreases |s| { if |s|==0 then [] else var c:=s[0] as int; (if c<65536 then [c] else [55296+(c-65536)/1024,56320+(c-65536)%1024])+Units(s[1..]) }
predicate Lex(a:seq<int>,b:seq<int>) decreases |a| { |b|>0 && (|a|==0 || a[0]<b[0] || (a[0]==b[0] && Lex(a[1..],b[1..]))) }
function Merge(a:seq<string>,b:seq<string>,out:seq<string>):seq<string> decreases |a|+|b| {
  if |a|==0 then out+b else if |b|==0 then out+a else if Lex(Units(b[0]),Units(a[0])) then Merge(a,b[1..],out+[b[0]]) else Merge(a[1..],b,out+[a[0]])
}
function Sort(a:seq<string>):seq<string> decreases |a| { if |a|<2 then a else Merge(Sort(a[..|a|/2]),Sort(a[|a|/2..]),[]) }
function Children(h:Task):seq<Task> {
  var j:=h.node;
  if j.Arr? then seq(|j.items|,i requires 0<=i<|j.items| => Task(j.items[i],h.path+"["+NatText(i)+"]",h.depth+1))
  else if j.Obj? then var ks:=Sort(j.keys); seq(|ks|,i requires 0<=i<|ks| => Task(At(j,ks[i]),h.path+"."+ks[i],h.depth+1)) else []
}
function Shape(q:seq<Task>,n:nat):seq<string> decreases n {
  if |q|==0 then [] else var h:=q[0]; var j:=h.node;
  if h.depth>504 then ["REFUSED_INPUT_HASH_LIMIT: "+h.path+": too_deep"]
  else if n==0 then ["REFUSED_INPUT_HASH_LIMIT: "+h.path+": too_many_values"]
  else if j.Num? && j.kind==1 then ["REFUSED_INPUT_UNSAFE_NUMBER: "+h.path+": non_finite"]
  else if j.Num? && j.kind==2 then ["REFUSED_INPUT_UNSAFE_NUMBER: "+h.path+": bigint"]
  else if j.Num? && j.value == (j.value.Floor as real) && (j.value > 9007199254740991.0 || j.value < -9007199254740991.0) then ["REFUSED_INPUT_UNSAFE_NUMBER: "+h.path+": unsafe_integer"]
  else Shape(Children(h)+q[1..],n-1)
}
function ShapeErrors(p:J):seq<string> { if !p.Obj? then ["REFUSED_INPUT_WRONG_TYPE: policy parameters must be a plain object"] else Shape([Task(p,"pp",1)],199000) }
function Check(j:J,k:string,lo:real,hi:real,whole:bool):seq<string> {
  if j.Missing? || j.Nil? then ["REFUSED_INPUT_MISSING: "+k]
  else if !j.Num? then ["REFUSED_INPUT_WRONG_TYPE: "+k]
  else if j.kind!=0 then ["REFUSED_INPUT_UNSAFE_NUMBER: "+k]
  else if whole && (j.value != (j.value.Floor as real) || j.value > 9007199254740991.0 || j.value < -9007199254740991.0) then ["REFUSED_INPUT_NOT_INTEGER: "+k]
  else if j.value<lo || j.value>hi then ["REFUSED_INPUT_OUT_OF_RANGE: "+k] else []
}
function Validate(p:J):seq<string> {
  Check(At(p,Fields[0]),Fields[0],0.0,1000000000.0,false)+
  Check(At(p,Fields[1]),Fields[1],0.0,49000.0,false)+
  Check(At(p,Fields[2]),Fields[2],0.0,60.0,false)+
  Check(At(p,Fields[3]),Fields[3],0.0,60.0,false)+
  Check(At(p,Fields[4]),Fields[4],1.0,50.0,true)+
  Check(At(p,Fields[5]),Fields[5],0.0,20.0,false)+
  Check(At(p,Fields[6]),Fields[6],5.0,40.0,true)+
  Check(At(p,Fields[7]),Fields[7],0.0,20.0,false)+
  Check(At(p,Fields[8]),Fields[8],0.0,40.0,false)
}
function Errors(p:J):seq<string> { var s:=ShapeErrors(p); if |s|>0 then s else Validate(p) }
function Echo(p:J):seq<Opt> { seq(|Fields|,i requires 0<=i<|Fields| => var j:=At(p,Fields[i]); if j.Num? && j.kind==0 then Yes(j.value) else No) }
function V(p:J,k:string):real { var j:=At(p,k); if j.Num? then j.value else 0.0 }
function Yr(p:J,k:string):nat { var y:=V(p,k).Floor; if y>0 then y else 1 }
function Base(p:J,k:string):real ensures Base(p,k)>0.0 { var v:=V(p,k); if v > -100.0 then 1.0+v/100.0 else 1.0 }
function {:opaque} Pow(base:real,n:nat):real requires base>0.0 ensures Pow(base,n)>0.0 decreases n {
  if n==0 then 1.0 else base*Pow(base,n-1)
}
function {:opaque} Pv(payment:real,base:real,y:nat,n:nat):real requires base>0.0 decreases n {
  if n==0 then 0.0 else Pv(payment,base,y,n-1)+payment/Pow(base,y+n)
}
function {:opaque} R(v:real,scale:real):real requires scale>0.0 { ((v*scale+0.5).Floor as real)/scale }
function {:opaque} T(d:real):string { if d<=24500.0 then "STANDARD" else if d<=32500.0 then "AGE_50_CATCH_UP" else if d<=35750.0 then "AGE_60_TO_63_CATCH_UP" else "SPECIAL_CATCH_UP_RANGE" }
function {:opaque} Clamp(be:real):real { if be<0.0 then 0.0 else if be>1.0 then 1.0 else be }
function {:opaque} Warnings(be:real,d:real):seq<string> {
  (if be<0.0 then ["BREAK_EVEN_CLAMPED_TO_ZERO"] else if be>1.0 then ["BREAK_EVEN_CLAMPED_TO_ONE"] else [])+
  (if d>24500.0 then ["DEFERRAL_ABOVE_STANDARD_LIMIT"] else [])
}
function D(p:J):real { V(p,"deferral_usd") }
function G(p:J):real ensures G(p)>0.0 { Base(p,"growth_rate_pct") }
function Y(p:J):nat { Yr(p,"years_to_retirement") }
function N(p:J):nat ensures N(p)>0 { Yr(p,"withdrawal_years") }
function {:opaque} Balance(p:J):real { D(p)*Pow(G(p),Y(p)) }
function {:opaque} ATotal(p:J):real { Balance(p)*(100.0-V(p,"retirement_rate_pct"))/100.0 }
function {:opaque} StartB(p:J):real { D(p)*(100.0-V(p,"current_rate_pct"))/100.0 }
function {:opaque} GrossB(p:J):real { StartB(p)*Pow(Base(p,"taxable_return_pct"),Y(p)) }
function {:opaque} NetB(p:J):real { GrossB(p)-(GrossB(p)-StartB(p))*V(p,"capital_gains_rate_pct")/100.0 }
function {:opaque} BE(p:J):real { if Balance(p)==0.0 then 0.0 else 1.0-NetB(p)/Balance(p) }

method TwinCompute(p:J) returns (o:Output)
  ensures o.Accepted? == (|Errors(p)|==0)
  ensures o.errors == Errors(p)
  ensures o.inputs == (if |ShapeErrors(p)|>0 then Echo(Missing) else Echo(p))
  ensures o.limits == [24500,8000,11250,2,49000]
  ensures o.note == Note
  ensures o.warnings == (if |Errors(p)|>0 then ["INPUT_REFUSED"] else Warnings(BE(p),D(p)))
  ensures o.Accepted? ==> o.tier == T(D(p))
  ensures o.Accepted? ==> o.a.saved == R(D(p)*V(p,"current_rate_pct")/100.0,100.0)
  ensures o.Accepted? ==> o.a.balance == R(Balance(p),100.0)
  ensures o.Accepted? ==> o.a.annual == R(ATotal(p)/(N(p) as real),100.0)
  ensures o.Accepted? ==> o.a.total == R(ATotal(p),100.0)
  ensures o.Accepted? ==> o.a.npv == R(Pv(ATotal(p)/(N(p) as real),G(p),Y(p),N(p)),100.0)
  ensures o.Accepted? ==> o.b.investable == R(StartB(p),100.0)
  ensures o.Accepted? ==> o.b.gross == R(GrossB(p),100.0)
  ensures o.Accepted? ==> o.b.liquidated == R(NetB(p),100.0)
  ensures o.Accepted? ==> o.b.annual == R(NetB(p)/(N(p) as real),100.0)
  ensures o.Accepted? ==> o.b.total == R(NetB(p),100.0)
  ensures o.Accepted? ==> o.b.npv == R(Pv(NetB(p)/(N(p) as real),G(p),Y(p),N(p)),100.0)
  ensures o.Accepted? ==> o.best.total == R(ATotal(p)-NetB(p),100.0)
  ensures o.Accepted? ==> o.best.npv == R(Pv(ATotal(p)/(N(p) as real),G(p),Y(p),N(p))-Pv(NetB(p)/(N(p) as real),G(p),Y(p),N(p)),100.0)
  ensures o.Accepted? ==> o.best.even == R(100.0*Clamp(BE(p)),10000.0)
  ensures o.Accepted? ==> o.best.verdict == (if ATotal(p)>=NetB(p) then "FAVORS_457B" else "FAVORS_TAXABLE")
{
  if |ShapeErrors(p)|>0 { o:=Rejected(ShapeErrors(p),Echo(Missing),["INPUT_REFUSED"],Limits,Note); return; }
  var errors:=Validate(p);
  if |errors|>0 { o:=Rejected(errors,Echo(p),["INPUT_REFUSED"],Limits,Note); return; }
  var def:=D(p); var y:=Y(p); var w:=N(p);
  var g:=G(p); var tb:=Base(p,"taxable_return_pct");
  var ab:=def*Pow(g,y);
  var at:=ab*(100.0-V(p,"retirement_rate_pct"))/100.0;
  var aa:=at/(w as real);
  var bi:=def*(100.0-V(p,"current_rate_pct"))/100.0;
  var bg:=bi*Pow(tb,y);
  var bn:=bg-(bg-bi)*V(p,"capital_gains_rate_pct")/100.0;
  var ba:=bn/(w as real);
  var apv:=Pv(aa,g,y,w); var bpv:=Pv(ba,g,y,w);
  var be:=if ab==0.0 then 0.0 else 1.0-bn/ab;
  reveal Balance();
  assert ab==Balance(p);
  reveal ATotal();
  assert at==ATotal(p);
  reveal StartB();
  assert bi==StartB(p);
  reveal GrossB();
  assert bg==GrossB(p);
  reveal NetB();
  assert bn==NetB(p);
  reveal BE();
  assert be==BE(p);
  var delta:=at-bn;
  assert (delta>=0.0) == (at>=bn);
  var tier:=if def<=24500.0 then "STANDARD" else if def<=32500.0 then "AGE_50_CATCH_UP" else if def<=35750.0 then "AGE_60_TO_63_CATCH_UP" else "SPECIAL_CATCH_UP_RANGE";
  var flags:=(if be<0.0 then ["BREAK_EVEN_CLAMPED_TO_ZERO"] else if be>1.0 then ["BREAK_EVEN_CLAMPED_TO_ONE"] else [])+(if def>24500.0 then ["DEFERRAL_ABOVE_STANDARD_LIMIT"] else []);
  reveal Warnings();
  assert flags==Warnings(BE(p),D(p));
  reveal T();
  assert tier==T(D(p));
  reveal Clamp();
  o:=Accepted([],Echo(p),flags,Limits,Note,tier,
    A(R(def*V(p,"current_rate_pct")/100.0,100.0),R(ab,100.0),R(aa,100.0),R(at,100.0),R(apv,100.0)),
    B(R(bi,100.0),R(bg,100.0),R(bn,100.0),R(ba,100.0),R(bn,100.0),R(bpv,100.0)),
    Advantage(R(delta,100.0),R(apv-bpv,100.0),R(100.0*(if be<0.0 then 0.0 else if be>1.0 then 1.0 else be),10000.0),if delta>=0.0 then "FAVORS_457B" else "FAVORS_TAXABLE"));
}
method TwinComputeFull(p:J) returns(o:Output) {
  o := TwinCompute(p);
}
method AssertSpec(p:J) {
  var o:=TwinCompute(p);
  assert o.Accepted? == (|Errors(p)|==0);
  assert o.errors == Errors(p);
  assert o.inputs == (if |ShapeErrors(p)|>0 then Echo(Missing) else Echo(p));
  assert o.limits == [24500,8000,11250,2,49000];
  assert o.note == Note;
  assert o.warnings == (if |Errors(p)|>0 then ["INPUT_REFUSED"] else Warnings(BE(p),D(p)));
  assert o.Accepted? ==> o.tier == T(D(p));
  assert o.Accepted? ==> o.a.saved == R(D(p)*V(p,"current_rate_pct")/100.0,100.0);
  assert o.Accepted? ==> o.a.balance == R(Balance(p),100.0);
  assert o.Accepted? ==> o.a.annual == R(ATotal(p)/(N(p) as real),100.0);
  assert o.Accepted? ==> o.a.total == R(ATotal(p),100.0);
  assert o.Accepted? ==> o.a.npv == R(Pv(ATotal(p)/(N(p) as real),G(p),Y(p),N(p)),100.0);
  assert o.Accepted? ==> o.b.investable == R(StartB(p),100.0);
  assert o.Accepted? ==> o.b.gross == R(GrossB(p),100.0);
  assert o.Accepted? ==> o.b.liquidated == R(NetB(p),100.0);
  assert o.Accepted? ==> o.b.annual == R(NetB(p)/(N(p) as real),100.0);
  assert o.Accepted? ==> o.b.total == R(NetB(p),100.0);
  assert o.Accepted? ==> o.b.npv == R(Pv(NetB(p)/(N(p) as real),G(p),Y(p),N(p)),100.0);
  assert o.Accepted? ==> o.best.total == R(ATotal(p)-NetB(p),100.0);
  assert o.Accepted? ==> o.best.npv == R(Pv(ATotal(p)/(N(p) as real),G(p),Y(p),N(p))-Pv(NetB(p)/(N(p) as real),G(p),Y(p),N(p)),100.0);
  assert o.Accepted? ==> o.best.even == R(100.0*Clamp(BE(p)),10000.0);
  assert o.Accepted? ==> o.best.verdict == (if ATotal(p)>=NetB(p) then "FAVORS_457B" else "FAVORS_TAXABLE");
}
lemma PowerAndWithdrawalWitness()
  ensures Pow(1.2,3)==1.728
  ensures Pv(144.0,1.2,1,2)==550.0/3.0
{
  reveal Pow();
  reveal Pv();
}
lemma HalfUpAndTierWitness()
  ensures R(-1.125,100.0)==-1.12 && R(1.125,100.0)==1.13
  ensures T(24500.0)=="STANDARD" && T(24500.01)=="AGE_50_CATCH_UP"
{
  reveal R();
  reveal T();
}
