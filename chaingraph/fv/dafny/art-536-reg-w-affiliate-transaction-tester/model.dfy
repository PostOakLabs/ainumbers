datatype NumValue = NonFinite | Finite(value:real)
datatype J = J(kind:string, n:NumValue, s:string, truth:bool)
const MissingJ := J("missing",NonFinite,"undefined",false)
function Get(pp:map<string,J>, key:string):J { if key in pp then pp[key] else MissingJ }
function DefaultNum(v:J, d:real):real { if v.n.Finite? then v.n.value else d }
predicate White(c:char) { c as int in {9,10,11,12,13,32,160,5760,8232,8233,8239,8287,12288,65279} || 8192 <= c as int <= 8202 }
function LTrim(s:string):string { if |s|>0 && White(s[0]) then LTrim(s[1..]) else s }
function RTrim(s:string):string { if |s|>0 && White(s[|s|-1]) then RTrim(s[..|s|-1]) else s }
function Trim(s:string):string { RTrim(LTrim(s)) }
function TruthText(j:J):string { if j.truth then Trim(j.s) else "" }
datatype Opt<T> = Null | Val(value:T)
datatype T = T(id:string,affiliate:string,kind:string,amt:real,coll:Opt<real>,market:bool,overridePct:Opt<real>)
datatype X = X(vintage:string,base:Opt<real>,singlePct:Opt<real>,aggPct:Opt<real>,collPct:Opt<real>,rows:seq<T>)
datatype Test = Test(exposure:int,limit:int,breach:bool)
datatype Coll = Coll(id:string,affiliate:string,amount:int,requiredPct:real,required:int,value:Opt<real>,shortfall:bool)
datatype Result = Outside | Refused(reason:string,vintage:string,flags:seq<string>) |
  Ran(vintage:string,decision:string,groups:seq<(string,Test)>,agg:Test,coll:seq<Coll>,market:seq<(string,string,bool)>,flags:seq<string>)
const Limit:=9007199254740991.0
predicate Big(x:real) { x < -Limit || x>Limit }
predicate Huge(x:Opt<real>) { x.Val? && Big(x.value) }
function C(x:real):int { (100.0*x+0.5).Floor }
predicate Declared(x:X) { x.vintage!="" && x.base.Val? && x.base.value>0.0 && x.singlePct.Val? && x.aggPct.Val? && x.collPct.Val? }
function Select(t:seq<T>,credit:bool):seq<T> decreases |t| {
  if |t|==0 then [] else (if t[0].affiliate!="" && (!credit || t[0].kind=="credit") then [t[0]] else [])+Select(t[1..],credit)
}
function Ids(t:seq<T>,i:nat, seen:set<string>):seq<string> requires i<=|t| decreases |t|-i {
  if i==|t| then [] else if t[i].affiliate in seen then Ids(t,i+1,seen) else [t[i].affiliate]+Ids(t,i+1,seen+{t[i].affiliate})
}
function Sum(t:seq<T>,n:nat,k:Opt<string>):real requires n<=|t| decreases n {
  if n==0 then 0.0 else Sum(t,n-1,k)+(if k.Null? || t[n-1].affiliate==k.value then t[n-1].amt else 0.0)
}
predicate Bound(x:X,t:seq<T>) {
  Huge(x.base) || Huge(x.singlePct) || Huge(x.aggPct) || Huge(x.collPct) ||
  (exists i | 0<=i<|t| :: Big(t[i].amt) || Huge(t[i].coll) || Huge(t[i].overridePct)) ||
  (exists i | 1<=i<=|t| :: Big(Sum(t,i,Null))) ||
  (exists i,j | 0<=i<j<=|t| :: Big(Sum(t,j,Val(t[i].affiliate))))
}
function Li(exposure:real,b:real,p:real):Test {
  var lim:=C(b*(p/100.0)); Test(C(exposure),lim,exposure>(lim as real)/100.0)
}
function CollRow(t:T,p:real):Coll {
  var r:=if t.overridePct.Val? then t.overridePct.value else p;
  var req:=C(t.amt*(r/100.0));
  Coll(t.id,t.affiliate,C(t.amt),r,req,t.coll,t.coll.Null? || t.coll.value<(req as real)/100.0)
}
predicate TestRule(e:real,b:real,p:real,t:Test) {
  t.exposure==(100.0*e+0.5).Floor && t.limit==(b*p+0.5).Floor && (t.breach <==> 100.0*e>t.limit as real)
}
predicate CollRule(t:T,p:real,r:Coll) {
  r.id==t.id && r.affiliate==t.affiliate && r.amount==(100.0*t.amt+0.5).Floor && r.value==t.coll &&
  r.requiredPct==(if t.overridePct.Val? then t.overridePct.value else p) && r.required==(t.amt*r.requiredPct+0.5).Floor &&
  (r.shortfall <==> r.value.Null? || 100.0*r.value.value<r.required as real)
}
function Groups(t:seq<T>,ids:seq<string>,b:real,p:real):seq<(string,Test)>
{
  forall i | 0<=i<|ids| ensures TestRule(Sum(t,|t|,Val(ids[i])),b,p,Li(Sum(t,|t|,Val(ids[i])),b,p)) {}
  seq(|ids|,i requires 0<=i<|ids| => (ids[i],Li(Sum(t,|t|,Val(ids[i])),b,p)))
}
function ColRows(t:seq<T>,p:real):seq<Coll>
{
  forall i | 0<=i<|t| ensures CollRule(t[i],p,CollRow(t[i],p)) {}
  seq(|t|,i requires 0<=i<|t| => CollRow(t[i],p))
}
predicate Single(g:seq<(string,Test)>) { exists i | 0<=i<|g| :: g[i].1.breach }
predicate Short(c:seq<Coll>) { exists i | 0<=i<|c| :: c[i].shortfall }
predicate Roll(o:Result) {
  o.Ran? &&
  (if Single(o.groups)||o.agg.breach then o.decision=="escalate" && o.flags==((if Single(o.groups) then ["SINGLE_AFFILIATE_LIMIT_BREACHED"] else [])+(if o.agg.breach then ["AGGREGATE_AFFILIATE_LIMIT_BREACHED"] else []))
   else if Short(o.coll) then o.decision=="review_required" && o.flags==["COLLATERAL_COVERAGE_SHORTFALL_DETECTED"]
   else o.decision=="auto_pass" && o.flags==["REG_W_QUANTITATIVE_LIMITS_SATISFIED"])
}
predicate Cover(x:X,t:seq<T>,u:seq<T>,ids:seq<string>,o:Result) {
  && o.Ran? && Declared(x) && o.vintage==x.vintage
  && |o.groups|==|ids| && (forall i | 0<=i<|ids| :: o.groups[i].0==ids[i] && TestRule(Sum(t,|t|,Val(ids[i])),x.base.value,x.singlePct.value,o.groups[i].1))
  && TestRule(Sum(t,|t|,Null),x.base.value,x.aggPct.value,o.agg)
  && |o.coll|==|u| && (forall i | 0<=i<|u| :: CollRule(u[i],x.collPct.value,o.coll[i]))
  && |o.market|==|t| && (forall i | 0<=i<|t| :: o.market[i]==(t[i].id,t[i].affiliate,t[i].market))
  && Roll(o)
}
predicate Rule(x:X,o:Result) {
  var t:=Select(x.rows,false);
  if !Declared(x) || |x.rows|==0 then o==Refused(if !Declared(x) then "reg_w_policy_parameters_not_declared" else "no_covered_transactions_declared",x.vintage,["REG_W_KILL_CONDITION_INCOMPLETE_DECLARATION"])
  else if Bound(x,t) then o.Outside? else Cover(x,t,Select(x.rows,true),Ids(t,0,{}),o)
}
function Compute(x:X):(o:Result) ensures Rule(x,o) {
  if !Declared(x) || |x.rows|==0 then Refused(if !Declared(x) then "reg_w_policy_parameters_not_declared" else "no_covered_transactions_declared",x.vintage,["REG_W_KILL_CONDITION_INCOMPLETE_DECLARATION"]) else
  var t:=Select(x.rows,false);
  if Bound(x,t) then Outside else
  var g:=Groups(t,Ids(t,0,{}),x.base.value,x.singlePct.value);
  var a:=Li(Sum(t,|t|,Null),x.base.value,x.aggPct.value);
  var c:=ColRows(Select(x.rows,true),x.collPct.value);
  var m:=seq(|t|,i requires 0<=i<|t| => (t[i].id,t[i].affiliate,t[i].market));
  var d:=if Single(g)||a.breach then "escalate" else if Short(c) then "review_required" else "auto_pass";
  var f:=if Single(g)||a.breach then (if Single(g) then ["SINGLE_AFFILIATE_LIMIT_BREACHED"] else [])+(if a.breach then ["AGGREGATE_AFFILIATE_LIMIT_BREACHED"] else [])
         else if Short(c) then ["COLLATERAL_COVERAGE_SHORTFALL_DETECTED"] else ["REG_W_QUANTITATIVE_LIMITS_SATISFIED"];
  Ran(x.vintage,d,g,a,c,m,f)
}
lemma MissingVintage()
  ensures Compute(X("",Val(100.0),Val(10.0),Val(20.0),Val(100.0),[]))==Refused("reg_w_policy_parameters_not_declared","",["REG_W_KILL_CONDITION_INCOMPLETE_DECLARATION"])
{}
lemma CollateralEquality()
  ensures var t:=T("1","X","credit",100.0,Val(120.0),false,Val(120.0)); var r:=CollRow(t,100.0); r.required==12000 && !r.shortfall
{}
datatype SourceRow = SourceRow(self:J, fields:map<string,J>)
datatype SourceRows = SourceRows(kind:string, rows:seq<SourceRow>)
datatype Out = DomainOutside | Payload(state:string, verdict:Opt<string>, reason:Opt<string>, vintage:Opt<string>, groups:seq<(string,Test)>, aggregate:Opt<Test>, coll:seq<Coll>, declarations:seq<(string,string,bool)>)
function Prop(x:SourceRow,k:string):J { if x.self.truth then Get(x.fields,k) else x.self }
function Text(v:J):string { if v.kind in {"null","missing"} then "" else Trim(v.s) }
function Num(v:J):Opt<real> { if v.n.Finite? then Val(v.n.value) else Null }
function TxType(v:J):string { var t:=Text(v); if t=="" then "credit" else t }
function RowOf(v:SourceRow):(r:T)
{
  var m:=Prop(v,"market_terms_substantially_same");
  T(Text(Prop(v,"transaction_id")),Text(Prop(v,"affiliate_id")),TxType(Prop(v,"transaction_type")),DefaultNum(Prop(v,"amount"),0.0),Num(Prop(v,"collateral_value")),m.kind=="boolean" && m.truth,Num(Prop(v,"collateral_coverage_required_pct_override")))
}
function Decode(p:map<string,J>, l:SourceRows):X {
  X(Text(Get(p,"policy_vintage")),Num(Get(p,"capital_base")),Num(Get(p,"single_affiliate_limit_pct")),Num(Get(p,"aggregate_affiliate_limit_pct")),Num(Get(p,"collateral_coverage_required_pct")),
    if l.kind=="array" then seq(|l.rows|,i requires 0<=i<|l.rows| => RowOf(l.rows[i])) else [])
}
function Vint(s:string):Opt<string> { if s=="" then Null else Val(s) }
function Make(x:X):(y:Out) {
  match Compute(x)
  case Outside => DomainOutside
  case Refused(r,v,_) => Payload("did_not_run",Null,Val(r),Vint(v),[],Null,[],[])
  case Ran(v,d,g,a,c,m,_) => Payload("ran",Val(d),Null,Vint(v),g,Val(a),c,m)
}
method {:isolate_assertions} TwinCompute(p:map<string,J>,l:SourceRows) returns (o:Out)
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); (o.DomainOutside? <==> Declared(x) && |x.rows|>0 && Bound(x,t)))
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? ==> o.vintage==(if x.vintage=="" then Null else Val(x.vintage)))
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && (!Declared(x) || |x.rows|==0) ==> o.state=="did_not_run" && o.verdict==Null && o.groups==[] && o.aggregate==Null && o.coll==[] && o.declarations==[])
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && (!Declared(x) || |x.rows|==0) ==> o.reason==Val(if !Declared(x) then "reg_w_policy_parameters_not_declared" else "no_covered_transactions_declared"))
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && Declared(x) && |x.rows|>0 ==> o.state=="ran" && o.reason==Null && o.aggregate.Val?)
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && Declared(x) && |x.rows|>0 ==> |o.groups|==|ids| && (forall i | 0<=i<|ids| :: o.groups[i].0==ids[i] && TestRule(Sum(t,|t|,Val(ids[i])),x.base.value,x.singlePct.value,o.groups[i].1)))
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && Declared(x) && |x.rows|>0 ==> o.aggregate.Val? && TestRule(Sum(t,|t|,Null),x.base.value,x.aggPct.value,o.aggregate.value))
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && Declared(x) && |x.rows|>0 ==> |o.coll|==|u| && (forall i | 0<=i<|u| :: CollRule(u[i],x.collPct.value,o.coll[i])))
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && Declared(x) && |x.rows|>0 ==> |o.declarations|==|t| && (forall i | 0<=i<|t| :: o.declarations[i]==(t[i].id,t[i].affiliate,t[i].market)))
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && Declared(x) && |x.rows|>0 ==> o.aggregate.Val? && o.verdict==Val(if Single(o.groups)||o.aggregate.value.breach then "escalate" else if Short(o.coll) then "review_required" else "auto_pass"))
  { var x := Decode(p,l);
  var r := Compute(x);
  o := Make(x);
  assert Rule(x,r); }
method TwinComputeFull(p:map<string,J>,l:SourceRows) returns (o:Out)
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); (o.DomainOutside? <==> Declared(x) && |x.rows|>0 && Bound(x,t)))
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? ==> o.vintage==(if x.vintage=="" then Null else Val(x.vintage)))
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && (!Declared(x) || |x.rows|==0) ==> o.state=="did_not_run" && o.verdict==Null && o.groups==[] && o.aggregate==Null && o.coll==[] && o.declarations==[])
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && (!Declared(x) || |x.rows|==0) ==> o.reason==Val(if !Declared(x) then "reg_w_policy_parameters_not_declared" else "no_covered_transactions_declared"))
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && Declared(x) && |x.rows|>0 ==> o.state=="ran" && o.reason==Null && o.aggregate.Val?)
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && Declared(x) && |x.rows|>0 ==> |o.groups|==|ids| && (forall i | 0<=i<|ids| :: o.groups[i].0==ids[i] && TestRule(Sum(t,|t|,Val(ids[i])),x.base.value,x.singlePct.value,o.groups[i].1)))
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && Declared(x) && |x.rows|>0 ==> o.aggregate.Val? && TestRule(Sum(t,|t|,Null),x.base.value,x.aggPct.value,o.aggregate.value))
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && Declared(x) && |x.rows|>0 ==> |o.coll|==|u| && (forall i | 0<=i<|u| :: CollRule(u[i],x.collPct.value,o.coll[i])))
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && Declared(x) && |x.rows|>0 ==> |o.declarations|==|t| && (forall i | 0<=i<|t| :: o.declarations[i]==(t[i].id,t[i].affiliate,t[i].market)))
  ensures (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && Declared(x) && |x.rows|>0 ==> o.aggregate.Val? && o.verdict==Val(if Single(o.groups)||o.aggregate.value.breach then "escalate" else if Short(o.coll) then "review_required" else "auto_pass"))
  ensures l.kind=="array" ==> (forall i | 0<=i<|l.rows| :: (var t:=Prop(l.rows[i],"transaction_type"); Text(t)=="" ==> Decode(p,l).rows[i].kind=="credit"))
  ensures l.kind=="array" ==> (forall i | 0<=i<|l.rows| :: !Prop(l.rows[i],"amount").n.Finite? ==> Decode(p,l).rows[i].amt==0.0)
{
  o := TwinCompute(p,l);
}
method AssertSpec(p:map<string,J>,l:SourceRows)
{
  hide *;
  reveal Declared, Decode, Ids, Prop, Select, Sum, TestRule, Text;
  var o := TwinCompute(p, l);
  assert (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); (o.DomainOutside? <==> Declared(x) && |x.rows|>0 && Bound(x,t)));
  assert (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? ==> o.vintage==(if x.vintage=="" then Null else Val(x.vintage)));
  assert (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && (!Declared(x) || |x.rows|==0) ==> o.state=="did_not_run" && o.verdict==Null && o.groups==[] && o.aggregate==Null && o.coll==[] && o.declarations==[]);
  assert (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && (!Declared(x) || |x.rows|==0) ==> o.reason==Val(if !Declared(x) then "reg_w_policy_parameters_not_declared" else "no_covered_transactions_declared"));
  assert (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && Declared(x) && |x.rows|>0 ==> o.state=="ran" && o.reason==Null && o.aggregate.Val?);
  assert (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && Declared(x) && |x.rows|>0 ==> |o.groups|==|ids| && (forall i | 0<=i<|ids| :: o.groups[i].0==ids[i] && TestRule(Sum(t,|t|,Val(ids[i])),x.base.value,x.singlePct.value,o.groups[i].1)));
  assert (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && Declared(x) && |x.rows|>0 ==> o.aggregate.Val? && TestRule(Sum(t,|t|,Null),x.base.value,x.aggPct.value,o.aggregate.value));
  assert (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && Declared(x) && |x.rows|>0 ==> |o.coll|==|u| && (forall i | 0<=i<|u| :: CollRule(u[i],x.collPct.value,o.coll[i])));
  assert (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && Declared(x) && |x.rows|>0 ==> |o.declarations|==|t| && (forall i | 0<=i<|t| :: o.declarations[i]==(t[i].id,t[i].affiliate,t[i].market)));
  assert (var x:=Decode(p,l); var t:=Select(x.rows,false); var u:=Select(x.rows,true); var ids:=Ids(t,0,{}); o.Payload? && Declared(x) && |x.rows|>0 ==> o.aggregate.Val? && o.verdict==Val(if Single(o.groups)||o.aggregate.value.breach then "escalate" else if Short(o.coll) then "review_required" else "auto_pass"));
}
