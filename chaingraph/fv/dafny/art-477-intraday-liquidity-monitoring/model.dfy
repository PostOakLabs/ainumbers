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
datatype SourceRow = SourceRow(self:J, fields:map<string,J>)
datatype SourceRows = SourceRows(kind:string, rows:seq<SourceRow>)
function Prop(x:SourceRow,k:string):J { if x.self.truth then Get(x.fields,k) else x.self }
datatype Opt<T> = None | Some(value:T)
datatype Tx = Tx(id:string,time:nat,idx:nat,amount:real,out:bool)
datatype Obl = Obl(id:string,due:nat,settled:Opt<nat>,amount:real)
datatype Src = Src(id:string,amount:real)
datatype Inp = Inp(opening:real,t:seq<Tx>,o:seq<Obl>,s:seq<Src>)
datatype TxRow = TxRow(tx:Tx,cents:int,running:int)
datatype OblRow = OblRow(ob:Obl,cents:int,settled:bool,met:bool)
datatype SrcRow = SrcRow(id:string,cents:int)
datatype Res = Outside | Result(opening:int,usage:int,path:seq<TxRow>,pay:int,recv:int,obligations:seq<OblRow>,met:int,missed:int,
  sources:seq<SrcRow>,sourceTotal:int,covered:bool,ratio:Opt<int>,basis:string,note:string,flags:seq<string>)
const Limit:=9007199254740991.0
const Note:="Daily maximum intraday liquidity usage is the largest negative excursion of a cumulative net settlement position built from the caller-supplied time-stamped transaction list, starting at zero -- independent of the opening balance. Start-of-day available liquidity, time-specific-obligation timing, and available intraday sources are caller-supplied inputs, echoed and classified, not derived from external data. Evidence artifact only -- not a filing, not a regulatory submission, and not a claim of full BCBS 248 seven-tool coverage."
const Basis:="BCBS 248 \"Monitoring tools for intraday liquidity management\" (Basel Committee on Banking Supervision, April 2013)."
function Pos(x:real):real { if x<0.0 then 0.0 else x }
function Min(a:real,b:real):real { if a<b then a else b }
function C(x:real):int { (100.0*x+0.5).Floor }
predicate Big(r:real) { r < -Limit || r>Limit }
predicate Le(a:Tx,b:Tx) { a.time<b.time || (a.time==b.time && a.idx<=b.idx) }
predicate Ordered(t:seq<Tx>) { forall i,j | 0<=i<j<|t| :: Le(t[i],t[j]) }
function Insert(v:Tx,t:seq<Tx>):seq<Tx>
  requires Ordered(t)
  ensures Ordered(Insert(v,t)) && multiset(Insert(v,t))==multiset(t)+multiset{v}
  decreases |t|
{
  if |t|==0 then [v] else if Le(v,t[0]) then [v]+t else
  var rest:=Insert(v,t[1..]);
  forall j | 0<=j<|rest| ensures Le(t[0],rest[j]) {
    assert rest[j] in multiset(rest);
    if rest[j]!=v {
      assert rest[j] in multiset(t[1..]);
      var k :| 1<=k<|t| && t[k]==rest[j];
    }
  }
  assert t==[t[0]]+t[1..];
  assert multiset([t[0]]+rest)==multiset{t[0]}+multiset(rest);
  assert multiset(t)==multiset{t[0]}+multiset(t[1..]);
  [t[0]]+rest
}
function Sort(t:seq<Tx>):seq<Tx>
  ensures |Sort(t)|==|t|
  decreases |t|
{ if |t|==0 then [] else var tail:=Sort(t[1..]); var s:=Insert(t[0],tail); assert t==[t[0]]+t[1..]; assert multiset(t)==multiset{t[0]}+multiset(t[1..]); assert multiset(s)==multiset(tail)+multiset{t[0]}; assert |s|==|multiset(s)|; assert |multiset(t)|==|t|; s }
function Sum(t:seq<Tx>,n:nat,out:bool):real requires n<=|t| decreases n {
  if n==0 then 0.0 else Sum(t,n-1,out)+(if t[n-1].out==out then Pos(t[n-1].amount) else 0.0)
}
function Net(t:seq<Tx>,n:nat):real requires n<=|t| decreases n {
  if n==0 then 0.0 else Net(t,n-1)+(if t[n-1].out then -Pos(t[n-1].amount) else Pos(t[n-1].amount))
}
function Worst(t:seq<Tx>,n:nat):real requires n<=|t| decreases n {
  if n==0 then 0.0 else Min(Net(t,n),Worst(t,n-1))
}
function Scan(t:seq<Tx>,n:nat,start:real,low:real): (seq<TxRow>,real)
  requires n<=|t| && start==Net(t,n) && low==Worst(t,n)
  ensures |Scan(t,n,start,low).0|==|t|-n
  ensures forall i | 0<=i<|t|-n :: Scan(t,n,start,low).0[i]==TxRow(t[n+i],C(Pos(t[n+i].amount)),C(Net(t,n+i+1)))
  ensures Scan(t,n,start,low).1==Worst(t,|t|)
  decreases |t|-n
{
  if n==|t| then ([],low) else
  var v:=t[n]; var p:=start+(if v.out then -Pos(v.amount) else Pos(v.amount));
  var w:=Min(p,low); var tail:=Scan(t,n+1,p,w);
  ([TxRow(v,C(Pos(v.amount)),C(p))]+tail.0,tail.1)
}
function Rows(o:seq<Obl>):(r:seq<OblRow>)
{
  seq(|o|,i requires 0<=i<|o| => var q:=o[i]; OblRow(q,C(Pos(q.amount)),q.settled.Some?,q.settled.Some? && q.settled.value<=q.due))
}
function Met(o:seq<OblRow>,i:nat):nat requires i<=|o| decreases |o|-i {
  if i==|o| then 0 else (if o[i].met then 1 else 0)+Met(o,i+1)
}
function SourceRaw(s:seq<Src>,i:nat):real requires i<=|s| decreases |s|-i {
  if i==|s| then 0.0 else Pos(s[i].amount)+SourceRaw(s,i+1)
}
function SourceCents(s:seq<SrcRow>,i:nat):int requires i<=|s| decreases |s|-i {
  if i==|s| then 0 else s[i].cents+SourceCents(s,i+1)
}
predicate OutsideWhen(x:Inp,t:seq<Tx>,usage:int,source:int) {
  Big(x.opening) || Sum(t,|t|,false)>Limit || Sum(t,|t|,true)>Limit || SourceRaw(x.s,0)>Limit ||
  (exists i | 0<=i<|t| :: Big(t[i].amount)) || (exists i | 0<=i<|x.s| :: Big(x.s[i].amount)) ||
  (exists i | 0<=i<|x.o| :: Big(x.o[i].amount)) ||
  (usage>0 && 100.0*(source as real)/(usage as real)> 179769313486231570814527423731704356798070567525844996598917476803157260780028538760589558632766878171540458953514382464234321326889464182768467546703537516986049910576551282076245490090389328944075868508455133942304583236903222948165808559332123348274797826204144723168738177180919299881250404026184124858368.0)
}
function SourceRowsOf(xs:seq<Src>):seq<SrcRow> {
  seq(|xs|,i requires 0<=i<|xs| => SrcRow(xs[i].id,C(Pos(xs[i].amount))))
}
lemma RatioRounding(s:int,u:int)
  requires u>0
  ensures C((s as real)/(u as real))==(100.0*((s as real)/(u as real))+0.5).Floor
{}
lemma PathRows(t:seq<Tx>)
  ensures forall i | 0<=i<|t| :: Scan(t,0,0.0,0.0).0[i]==TxRow(t[i],C(Pos(t[i].amount)),C(Net(t,i+1)))
{}
lemma ObligationRows(o:seq<Obl>)
  ensures forall i | 0<=i<|o| :: Rows(o)[i]==OblRow(o[i],C(Pos(o[i].amount)),o[i].settled.Some?,o[i].settled.Some? && o[i].settled.value<=o[i].due)
{}
method {:isolate_assertions} Compute(x:Inp) returns (o:Res)
  ensures (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Outside? <==> OutsideWhen(x,t,w,SourceCents(ss,0))))
  ensures (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.opening==(100.0*(if x.opening<0.0 then 0.0 else x.opening)+0.5).Floor && o.usage==w && |o.path|==|x.t| && o.basis==Basis && o.note==Note))
  ensures (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.path==Scan(t,0,0.0,0.0).0))
  ensures (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.pay==(100.0*Sum(t,|t|,true)+0.5).Floor && o.recv==(100.0*Sum(t,|t|,false)+0.5).Floor))
  ensures (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.obligations==Rows(x.o) && o.met==Met(o.obligations,0) && o.missed==|x.o|-o.met))
  ensures (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.sources==ss && o.sourceTotal==SourceCents(o.sources,0) && (o.covered <==> o.sourceTotal>=o.usage) && o.ratio==(if o.usage<=0 then None else Some(C((o.sourceTotal as real)/(o.usage as real))))))
{
  var t:=Sort(x.t);
  var walk:=Scan(t,0,0.0,0.0);
  var usage:=C(-walk.1);
  var ss:=SourceRowsOf(x.s);
  var available:=SourceCents(ss,0);
  if OutsideWhen(x,t,usage,available) { o:=Outside; return; }
  var ob:=Rows(x.o); var met:=Met(ob,0); var missed:=|ob|-met;
  var covered:=available>=usage;
  o:=Result(C(Pos(x.opening)),usage,walk.0,C(Sum(t,|t|,true)),C(Sum(t,|t|,false)),ob,met,missed,ss,available,covered,
    if usage>0 then Some(C((available as real)/(usage as real))) else None,Basis,Note,
    [if covered then "INTRADAY_USAGE_WITHIN_AVAILABLE_SOURCES" else "INTRADAY_USAGE_EXCEEDS_AVAILABLE_SOURCES"]+
    (if |ob|==0 then [] else [if missed==0 then "ALL_TIME_SPECIFIC_OBLIGATIONS_MET" else "TIME_SPECIFIC_OBLIGATIONS_MISSED"]));
}
function Count(n:nat):string decreases n { (if n<10 then "" else Count(n/10))+[('0' as int+n%10) as char] }
function D(s:string,i:nat):nat requires i<|s| { if '0'<=s[i]<='9' then (s[i] as int)-48 else 0 }
function Tm(v:J):Opt<nat> {
  var s:=v.s;
  if v.kind=="string" && |s|==5 && s[2]==':' && (forall i | i in {0,1,3,4} :: '0'<=s[i]<='9')
  then Some(1000*D(s,0)+100*D(s,1)+10*D(s,3)+D(s,4)) else None
}
function TimeOrZero(v:J):nat { var t:=Tm(v); if t.Some? then t.value else 0 }
function Id(v:J,f:string,i:nat):string { if v.kind=="string" && v.s!="" then v.s else f+Count(i) }
function Amount(v:SourceRow):real { DefaultNum(Prop(v,"amount_musd"),0.0) }
function Transactions(x:SourceRows):seq<Tx> {
  if x.kind!="array" then [] else (seq(|x.rows|,i requires 0<=i<|x.rows| =>
    var r:=x.rows[i]; var f:=Prop(r,"flow_type"); Tx(Id(Prop(r,"tx_id"),"tx-",i),TimeOrZero(Prop(r,"time_hhmm")),i,Amount(r),f.kind=="string" && f.s=="outflow")))
}
function Obligations(x:SourceRows):seq<Obl> {
  if x.kind!="array" then [] else (seq(|x.rows|,i requires 0<=i<|x.rows| =>
    var r:=x.rows[i]; Obl(Id(Prop(r,"obligation_id"),"obl-",i),TimeOrZero(Prop(r,"due_time_hhmm")),Tm(Prop(r,"settled_time_hhmm")),Amount(r))))
}
function Sources(x:SourceRows):seq<Src> {
  if x.kind!="array" then [] else seq(|x.rows|,i requires 0<=i<|x.rows| => var r:=x.rows[i]; Src(Id(Prop(r,"source_id"),"src-",i),Amount(r)))
}
function Decode(opening:J,t:SourceRows,b:SourceRows,s:SourceRows):Inp {
  Inp(DefaultNum(opening,0.0),Transactions(t),Obligations(b),Sources(s))
}
lemma NoOpeningOffset()
  ensures C(Pos(500.0))==50000 && C(-Worst([Tx("A",900,0,7.0,true)],1))==700
{}
lemma OnTimeEquality()
  ensures Rows([Obl("O",930,Some(930),3.0)])[0].met && Rows([Obl("O",930,Some(930),3.0)])[0].settled
{}
method {:isolate_assertions} TwinCompute(opening:J,t:SourceRows,b:SourceRows,s:SourceRows) returns (o:Res)
  ensures (var x:=Decode(opening,t,b,s); (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Outside? <==> OutsideWhen(x,t,w,SourceCents(ss,0)))))
  ensures (var x:=Decode(opening,t,b,s); (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.opening==(100.0*(if x.opening<0.0 then 0.0 else x.opening)+0.5).Floor && o.usage==w && |o.path|==|x.t| && o.basis==Basis && o.note==Note)))
  ensures (var x:=Decode(opening,t,b,s); (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.path==Scan(t,0,0.0,0.0).0)))
  ensures (var x:=Decode(opening,t,b,s); (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.pay==(100.0*Sum(t,|t|,true)+0.5).Floor && o.recv==(100.0*Sum(t,|t|,false)+0.5).Floor)))
  ensures (var x:=Decode(opening,t,b,s); (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.obligations==Rows(x.o) && o.met==Met(o.obligations,0) && o.missed==|x.o|-o.met)))
  ensures (var x:=Decode(opening,t,b,s); (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.sources==ss && o.sourceTotal==SourceCents(o.sources,0) && (o.covered <==> o.sourceTotal>=o.usage) && o.ratio==(if o.usage<=0 then None else Some(C((o.sourceTotal as real)/(o.usage as real)))))))
  { o:=Compute(Decode(opening,t,b,s)); }
method TwinComputeFull(opening:J,t:SourceRows,b:SourceRows,s:SourceRows) returns (o:Res)
  ensures (var x:=Decode(opening,t,b,s); (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Outside? <==> OutsideWhen(x,t,w,SourceCents(ss,0)))))
  ensures (var x:=Decode(opening,t,b,s); (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.opening==(100.0*(if x.opening<0.0 then 0.0 else x.opening)+0.5).Floor && o.usage==w && |o.path|==|x.t| && o.basis==Basis && o.note==Note)))
  ensures (var x:=Decode(opening,t,b,s); (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.path==Scan(t,0,0.0,0.0).0)))
  ensures (var x:=Decode(opening,t,b,s); (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.pay==(100.0*Sum(t,|t|,true)+0.5).Floor && o.recv==(100.0*Sum(t,|t|,false)+0.5).Floor)))
  ensures (var x:=Decode(opening,t,b,s); (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.obligations==Rows(x.o) && o.met==Met(o.obligations,0) && o.missed==|x.o|-o.met)))
  ensures (var x:=Decode(opening,t,b,s); (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.sources==ss && o.sourceTotal==SourceCents(o.sources,0) && (o.covered <==> o.sourceTotal>=o.usage) && o.ratio==(if o.usage<=0 then None else Some(C((o.sourceTotal as real)/(o.usage as real)))))))
  ensures o.Result? && !opening.n.Finite? ==> o.opening==0
  ensures t.kind=="array" ==> (forall i | 0<=i<|t.rows| :: Transactions(t)[i].idx==i && Transactions(t)[i].time==TimeOrZero(Prop(t.rows[i],"time_hhmm")))
{
  o := TwinCompute(opening,t,b,s);
}
method AssertSpec(opening:J,t:SourceRows,b:SourceRows,s:SourceRows)
{
  hide *;
  reveal Amount, Basis, Big, C, Count, Decode, DefaultNum, Get, Id, Insert, Le, Limit, Min, Net, Note, Obligations, Ordered, Pos, Prop, Scan, Sort, SourceRowsOf, Sources, Sum, TimeOrZero, Tm, Transactions, Worst;
  var o := TwinCompute(opening, t, b, s);
  assert (var x:=Decode(opening,t,b,s); (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Outside? <==> OutsideWhen(x,t,w,SourceCents(ss,0)))));
  assert (var x:=Decode(opening,t,b,s); (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.opening==(100.0*(if x.opening<0.0 then 0.0 else x.opening)+0.5).Floor && o.usage==w && |o.path|==|x.t| && o.basis==Basis && o.note==Note)));
  assert (var x:=Decode(opening,t,b,s); (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.path==Scan(t,0,0.0,0.0).0)));
  assert (var x:=Decode(opening,t,b,s); (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.pay==(100.0*Sum(t,|t|,true)+0.5).Floor && o.recv==(100.0*Sum(t,|t|,false)+0.5).Floor)));
  assert (var x:=Decode(opening,t,b,s); (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.obligations==Rows(x.o) && o.met==Met(o.obligations,0) && o.missed==|x.o|-o.met)));
  assert (var x:=Decode(opening,t,b,s); (var t:=Sort(x.t); var w:=C(-Worst(t,|t|)); var ss:=SourceRowsOf(x.s); (o.Result? ==> o.sources==ss && o.sourceTotal==SourceCents(o.sources,0) && (o.covered <==> o.sourceTotal>=o.usage) && o.ratio==(if o.usage<=0 then None else Some(C((o.sourceTotal as real)/(o.usage as real)))))));
}
