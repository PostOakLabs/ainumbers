datatype Node = Node(critical:bool,clients:real,txn:real,mttr:real,deps:seq<int>)
datatype State = State(seed:int,times:map<int,real>)
datatype Rnd = Rnd(seed:int,values:seq<real>)
datatype Path = Path(failed:map<int,real>,clients:real,txn:real,t:real,report:bool)
datatype Feed = Feed(seed:int,paths:seq<Path>)
datatype Out = Out(time:seq<real>,unrec:nat,report:real,clients:real,txn:real,prob:seq<real>,median:real,crit:int,verdict:int,critFlag:bool,rapid:bool)
function Max(a:real,b:real):real {if a>b then a else b}
function Min(a:real,b:real):real {if a<b then a else b}
function Div(a:real,b:real):real {if b==0.0 then 0.0 else a/b}
opaque function Q(x:real,k:real):real requires k>0.0 {((x*k+0.5).Floor as real)/k}
function Step(s:int):int {(1664525*s+1013904223)%4294967296}
function U(s:int):real {(s as real)/4294967296.0}
function Seed(s:int,n:nat,t:real,b:real->real):int {
 (((s%4294967296) as bv32) ^ ((((b(t*1000000.0)+0.5).Floor)%4294967296) as bv32) ^ (((n*997)%4294967296) as bv32)) as int
}
function Draws(n:nat,s:int,t:real,out:seq<real>):Rnd {
 if n==0 then Rnd(s,out) else var k:=Step(s);Draws(n-1,k,t,out+[Max(0.05,Min(0.95,t+(U(k)-0.5)*0.30))])
}
function Init(seed:seq<int>,t:map<int,real>):map<int,real> {if |seed|==0 then t else Init(seed[1..],t[seed[0]:=0.0])}
function Hits(ds:seq<int>,t:map<int,real>):nat {if |ds|==0 then 0 else (if ds[0] in t then 1 else 0)+Hits(ds[1..],t)}
function Base(ds:seq<int>,t:map<int,real>):real {
 if |ds|==0 then 0.0 else Max(if ds[0] in t then t[ds[0]] else 0.0,Base(ds[1..],t))
}
function Scan(nodes:seq<Node>,rs:seq<real>,i:int,x:State,scale:real,l:real->real):State {
 if |nodes|==0 || |rs|==0 then x else
 var n:=nodes[0]; var t:=x.times;
 if i !in t && |n.deps|>0 && Div(Hits(n.deps,t) as real,|n.deps| as real)>=rs[0] then
   var k:=Step(x.seed);var lag:=-n.mttr*scale*0.15*l(1.0-U(k)*0.9999);
   Scan(nodes[1..],rs[1..],i+1,State(k,t[i:=Base(n.deps,t)+lag]),scale,l)
 else Scan(nodes[1..],rs[1..],i+1,x,scale,l)
}
function Iterate(nodes:seq<Node>,rs:seq<real>,x:State,scale:real,f:nat,l:real->real):State decreases f {
 if f==0 then x else var z:=Scan(nodes,rs,0,x,scale,l);
 if |z.times|==|x.times| then z else Iterate(nodes,rs,z,scale,f-1,l)
}
function Failed(nodes:seq<Node>,i:int,t:map<int,real>):seq<Node> {
 if |nodes|==0 then [] else (if i in t then [nodes[0]] else [])+Failed(nodes[1..],i+1,t)
}
function Critical(nodes:seq<Node>):bool {if |nodes|==0 then false else nodes[0].critical || Critical(nodes[1..])}
function CritTimes(nodes:seq<Node>,i:int,t:map<int,real>,seeds:seq<int>):seq<real> {
 if |nodes|==0 then [] else (if nodes[0].critical && i in t && i !in seeds then [t[i]] else [])+CritTimes(nodes[1..],i+1,t,seeds)
}
function Product(n:seq<Node>,cl:bool):real {
 if |n|==0 then 1.0 else (1.0-(if cl then n[0].clients else n[0].txn))*Product(n[1..],cl)
}
function Union(n:seq<Node>,cl:bool):real {if |n|==1 then (if cl then n[0].clients else n[0].txn) else 1.0-Product(n,cl)}
function Earliest(x:seq<real>):real {if |x|==0 then 999.0 else if |x|==1 then x[0] else Min(x[0],Earliest(x[1..]))}
function Paths(nodes:seq<Node>,ss:seq<int>,n:nat,x:Feed,t:real,scale:real,l:real->real):seq<Path> {
 if n==0 then x.paths else
 var r:=Draws(|nodes|,x.seed,t,[]);var z:=Iterate(nodes,r.values,State(r.seed,Init(ss,map[])),scale,|nodes|,l);
 var f:=Failed(nodes,0,z.times);var ts:=CritTimes(nodes,0,z.times,ss);var crit:=Critical(f);
 var c:=Union(f,true);var k:=Union(f,false);
 var p:=Path(z.times,c,k,if |ts|>0 then Earliest(ts) else if crit then 0.0 else 999.0,c>=0.10||k>=0.10||crit);
 Paths(nodes,ss,n-1,Feed(z.seed,x.paths+[p]),t,scale,l)
}
function Merge(a:seq<real>,b:seq<real>):seq<real> decreases |a|+|b| {
 if |a|==0 then b else if |b|==0 then a else if a[0]<=b[0] then [a[0]]+Merge(a[1..],b) else [b[0]]+Merge(a,b[1..])
}
function Sort(a:seq<real>):seq<real> {if |a|<2 then a else var j:=|a|/2; Merge(Sort(a[..j]),Sort(a[j..]))}
function Pct(a:seq<real>,p:real):real {
 var k:=-(-(p*(|a| as real))).Floor-1;
 if |a|==0 then 0.0 else a[if k<0 then 0 else if k>=|a| then |a|-1 else k]
}
function Times(p:seq<Path>):seq<real> {if |p|==0 then [] else (if p[0].t!=999.0 then [p[0].t] else [])+Times(p[1..])}
function Hit(p:seq<Path>,i:int):nat {if |p|==0 then 0 else (if i in p[0].failed then 1 else 0)+Hit(p[1..],i)}
function Total(p:seq<Path>,which:int):real {
 if |p|==0 then 0.0 else (if which==0 then p[0].clients else if which==1 then p[0].txn else if p[0].report then 1.0 else 0.0)+Total(p[1..],which)
}
function TimePct(p:seq<Path>):seq<real> {
 var s:=Sort(Times(p));if |s|==0 then [] else [Q(Pct(s,0.05),100.0),Q(Pct(s,0.25),100.0),Q(Pct(s,0.50),100.0),Q(Pct(s,0.75),100.0),Q(Pct(s,0.95),100.0)]
}
function Prob(n:seq<Node>,p:seq<Path>):seq<real> {
 seq(|n|,i requires 0<=i<|n|=>Q(Div(Hit(p,i) as real,|p| as real),1000.0))
}
datatype Best = Best(id:int,p:real,critical:bool)
function Choose(n:seq<Node>,p:seq<real>,s:seq<int>,i:int,prior:Best):Best {
 if |n|==0 || |p|==0 then prior else
 var x:=n[0]; var win:=i !in s && p[0]>0.01 && (prior.id<0 || (x.critical && !prior.critical) || (x.critical==prior.critical && p[0]>prior.p));
 Choose(n[1..],p[1..],s,i+1,if win then Best(i,p[0],x.critical) else prior)
}
function Band(p:real):int {if p>=0.80 then 3 else if p>=0.50 then 2 else if p>=0.25 then 1 else 0}
function Median(p:seq<Path>):real {Pct(Sort(seq(|p|,i requires 0<=i<|p| => |p[i].failed| as real)),0.5)}
function Sel(n:seq<Node>,p:seq<real>,s:seq<int>):Best {Choose(n,p,s,0,Best(-1,0.0,false))}
function Rapid(t:seq<real>):bool {|t|>0 && t[0]<1.0}
function First(s:seq<int>):int {if |s|==0 then -1 else s[0]}
method TwinCompute(n:seq<Node>,p:seq<Path>,s:seq<int>) returns(o:Out)
 ensures o.time==TimePct(p)
 ensures (o.unrec as int)==|p|-|Times(p)|
 ensures o.report==Q(Div(Total(p,2),|p| as real),1000.0)
 ensures o.clients==Q(Div(Total(p,0),|p| as real),10000.0)
 ensures o.txn==Q(Div(Total(p,1),|p| as real),10000.0)
 ensures o.prob==Prob(n,p)
 ensures o.median==Median(p)
 ensures o.crit==(if Sel(n,o.prob,s).id<0 then First(s) else Sel(n,o.prob,s).id)
 ensures o.critFlag==Sel(n,o.prob,s).critical
 ensures o.rapid==Rapid(o.time)
 ensures o.verdict==Band(o.report)
{
 var q:=Prob(n,p);var t:=TimePct(p);var r:=Q(Div(Total(p,2),|p| as real),1000.0);var b:=Sel(n,q,s);
 TimesLen(p);
 o:=Out(t,|p|-|Times(p)|,r,Q(Div(Total(p,0),|p| as real),10000.0),Q(Div(Total(p,1),|p| as real),10000.0),q,Median(p),if b.id<0 then First(s) else b.id,Band(r),b.critical,Rapid(t));
}
lemma TimesLen(p:seq<Path>) ensures |Times(p)|<=|p| {if |p|>0 {TimesLen(p[1..]);}}
method AssertSpec(n:seq<Node>,p:seq<Path>,s:seq<int>)
{
 hide *;
 var o := TwinCompute(n,p,s);
  assert o.time==TimePct(p);
  assert (o.unrec as int)==|p|-|Times(p)|;
  assert o.report==Q(Div(Total(p,2),|p| as real),1000.0);
  assert o.clients==Q(Div(Total(p,0),|p| as real),10000.0);
  assert o.txn==Q(Div(Total(p,1),|p| as real),10000.0);
  assert o.prob==Prob(n,p);
  assert o.median==Median(p);
  assert o.crit==(if Sel(n,o.prob,s).id<0 then First(s) else Sel(n,o.prob,s).id);
  assert o.critFlag==Sel(n,o.prob,s).critical;
  assert o.rapid==Rapid(o.time);
  assert o.verdict==Band(o.report);
}
method Render(n:seq<Node>,s:seq<int>,paths:nat,seed:int,t:real,scale:real,l:real->real,b:real->real) returns(o:Out)
{
 o:=TwinCompute(n,Paths(n,s,paths,Feed(Seed(seed,paths,t,b),[]),t,scale,l),s);
}
lemma Witnesses()
 ensures Step(42)==1083814273 && Step(Step(42))==378494188
 ensures Band(0.80)==3 && Band(0.50)==2 && Band(0.25)==1
{}
