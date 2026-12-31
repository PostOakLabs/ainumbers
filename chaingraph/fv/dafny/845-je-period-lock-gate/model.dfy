datatype J = Missing | Nil | Txt(s:string) | Bool(b:bool) | Num(finite:bool, value:real) | Big | Other |
  Obj(fields:map<string,J>, keys:seq<string>) | Arr(items:seq<J>)
datatype Error = Good | Bad(code:string, message:string)
datatype Count = Count(allow:nat, allowExempt:nat, refuse:nat)
datatype Rec = Rec(id:string, decision:string, period:J, state:J, exempt:J,
  effective:J, refusal:J, selfApproval:J)
datatype Out = Out(version:J, digest:J, execution:string, reason:J, count:nat,
  entries:seq<Rec>, warnings:seq<string>, byDecision:Count, byPeriod:map<string,Count>)
datatype Day = NoDay | Date(n:int, iso:string)
datatype Civil = Civil(y:int,m:int,d:int)
datatype Period = Period(raw:J, id:string,start:Day,end:Day)
datatype EventList = Events(events:seq<J>,fault:Error)
datatype Search = NotFound | Found(p:Period)
datatype Task = Visit(j:J,path:string,depth:nat) | Cursor(j:J,path:string,depth:nat,index:nat,ordered:seq<string>)

function F(j:J,k:string):J { if j.Obj? && k in j.fields then j.fields[k] else Missing }
function S(j:J):string { if j.Txt? then j.s else "" }
function A(j:J):seq<J> { if j.Arr? then j.items else [] }
function B(j:J):bool { j.Bool? && j.b }
function NatText(n:nat):string decreases n {
  (if n<10 then "" else NatText(n/10)) + [('0' as int+n%10) as char]
}
function Label(path:string,i:nat):string { path+"["+NatText(i)+"]" }
function Wrong(m:string):Error { Bad("REFUSED_INPUT_WRONG_TYPE",m) }
function Require(v:J,key:string,path:string,kind:string,req:bool):Error {
  var full:=path+"."+key;
  if v.Missing? || (req && v.Nil?) then
    if req then Bad("REFUSED_INPUT_MISSING_FIELD",full+" is required and must not be absent or null") else Good
  else if (kind=="string" && v.Txt?) || (kind=="boolean" && v.Bool?) ||
    (kind=="array" && v.Arr?) || (kind=="object" && v.Obj?) then Good
  else Wrong(full+" must be "+(if kind=="array" then "an array" else
    if kind=="object" then "a plain object" else "a "+kind)+", never coerced")
}
function Pick(es:seq<Error>):Error decreases |es| {
  if |es|==0 then Good else if es[0].Bad? then es[0] else Pick(es[1..])
}
function NeedStrings(j:J,ks:seq<string>,p:string,req:bool):Error decreases |ks| {
  if |ks|==0 then Good else
  var f:=Require(F(j,ks[0]),ks[0],p,"string",req);
  if f.Bad? then f else NeedStrings(j,ks[1..],p,req)
}
function ShapeArray(xs:seq<J>,base:string,i:nat,kind:string):Error
  requires i<=|xs| decreases (if kind=="period" || kind=="entry" then 1 else 0), |xs|-i
{
  if i==|xs| then Good else
  var x:=xs[i]; var p:=Label(base,i);
  var f:=if kind=="string" then (if x.Txt? then Good else Wrong(p+" must be a string"))
    else if !x.Obj? then Wrong(p+" must be a plain object")
    else if kind=="event" then NeedStrings(x,["from_date","state"],p,true)
    else if kind=="period" then
      Pick([NeedStrings(x,["period_id","start_date","end_date"],p,true), Require(F(x,"lock_events"),"lock_events",p,"array",true),
        ShapeArray(A(F(x,"lock_events")),p+".lock_events",0,"event")])
    else if kind=="entry" then Pick([Require(F(x,"entry_id"),"entry_id",p,"string",true),
      NeedStrings(x,["entered_on","effective_date","original_effective_date","prepared_by","approved_by"],p,false),
      Require(F(x,"is_reversal"),"is_reversal",p,"boolean",false), Require(F(x,"roles"),"roles",p,"array",false),
      ShapeArray(A(F(x,"roles")),p+".roles",0,"string")]) else Good;
  if f.Bad? then f else ShapeArray(xs,base,i+1,kind)
}
function Shape(p:J):Error {
  var pv:=F(p,"policy_version"); var ps:=F(p,"periods"); var rp:=F(p,"reversal_policy");
  var roles:=F(p,"soft_lock_exempt_roles"); var es:=F(p,"entries");
  Pick([Require(pv,"policy_version","pp","string",true),
    if pv==Txt("") then Wrong("pp.policy_version must be a non-empty string; no default version exists") else Good,
    Require(ps,"periods","pp","array",true),ShapeArray(A(ps),"pp.periods",0,"period"),
    if rp.Nil? then Good else Require(rp,"reversal_policy","pp","string",false),
    NeedStrings(p,["explicit_reversal_date","as_of_date"],"pp",false),
    Require(roles,"soft_lock_exempt_roles","pp","array",false),ShapeArray(A(roles),"pp.soft_lock_exempt_roles",0,"string"),
    Require(es,"entries","pp","array",false),
    if |A(es)|>500 then Good else ShapeArray(A(es),"pp.entries",0,"entry")])
}
function ChildCount(p:J):nat { if p.Arr? then |p.items| else if p.Obj? then |p.keys| else 0 }
function HashLoop(todo:seq<Task>,count:nat,fuel:nat):Error decreases fuel {
  if |todo|==0 then Good else
  if fuel==0 then Bad("REFUSED_INPUT_HASH_LIMIT",todo[0].path+": too_many_values") else
  var t:=todo[0]; var p:=t.j; var path:=t.path; var depth:=t.depth;
  if t.Visit? then
    if depth>504 then Bad("REFUSED_INPUT_HASH_LIMIT",path+": too_deep")
    else if count>=199000 then Bad("REFUSED_INPUT_HASH_LIMIT",path+": too_many_values")
    else if p.Big? then Bad("REFUSED_INPUT_UNSAFE_NUMBER",path+": bigint")
    else if p.Num? && !p.finite then Bad("REFUSED_INPUT_UNSAFE_NUMBER",path+": non_finite")
    else if p.Num? && p.value==(p.value.Floor as real) && (p.value < -9007199254740991.0 || p.value > 9007199254740991.0)
      then Bad("REFUSED_INPUT_UNSAFE_NUMBER",path+": unsafe_integer")
    else HashLoop((if ChildCount(p)>0 then [Cursor(p,path,depth,0,if p.Obj? then KeySort(p.keys) else [])] else [])+todo[1..],count+1,fuel-1)
  else if t.index>=ChildCount(p) || (p.Obj? && t.index>=|t.ordered|) then HashLoop(todo[1..],count,fuel-1) else
    var i:=t.index;
    var child:=if p.Arr? then Visit(p.items[i],Label(path,i),depth+1)
      else Visit(F(p,t.ordered[i]),path+"."+t.ordered[i],depth+1);
    HashLoop([child]+(if i+1<ChildCount(p) then [Cursor(p,path,depth,i+1,t.ordered)] else [])+todo[1..],count,fuel-1)
}
function Hex(n:nat):char requires n<16 { if n<10 then ('0' as int+n) as char else ('a' as int+n-10) as char }
function Esc(c:char):string {
  var n:=c as int;
  if c=='"' then "\\\"" else if c=='\\' then "\\\\" else
  if n==8 then "\\b" else if n==9 then "\\t" else if n==10 then "\\n" else
  if n==12 then "\\f" else if n==13 then "\\r" else if n<32 || 55296<=n<57344 then
    "\\u"+[Hex(n/4096),Hex(n/256%16),Hex(n/16%16),Hex(n%16)] else [c]
}
function Quotes(t:string,i:nat,acc:string):string
  requires i<=|t| decreases |t|-i
{ if i==|t| then acc else Quotes(t,i+1,acc+Esc(t[i])) }
function Q(t:string):string { "\""+Quotes(t,0,"")+"\"" }
function EJson(e:J):string { "{\"from_date\":"+Q(S(F(e,"from_date")))+",\"state\":"+Q(S(F(e,"state")))+"}" }
function Join(xs:seq<string>):string decreases |xs| {
  if |xs|==0 then "" else xs[0]+(if |xs|==1 then "" else ","+Join(xs[1..]))
}
function PJson(p:J):string {
  var es:=A(F(p,"lock_events"));
  "{\"end_date\":"+Q(S(F(p,"end_date")))+",\"lock_events\":["+Join(seq(|es|,i requires 0<=i<|es| => EJson(es[i])))+
    "],\"period_id\":"+Q(S(F(p,"period_id")))+",\"start_date\":"+Q(S(F(p,"start_date")))+"}"
}
function {:opaque} Digest(ps:seq<J>):string { "["+Join(seq(|ps|,i requires 0<=i<|ps| => PJson(ps[i])))+"]" }
function Units(t:string):seq<int> decreases |t| {
  if |t|==0 then [] else var n:=t[0] as int;
  (if n<=65535 then [n] else [55296+(n-65536)/1024,56320+(n-65536)%1024])+Units(t[1..])
}
predicate Lex(a:seq<int>,b:seq<int>) decreases |a| {
  if |a|==0 then |b|>0 else if |b|==0 then false else a[0]<b[0] || (a[0]==b[0] && Lex(a[1..],b[1..]))
}
function KeyMerge(l:seq<string>,r:seq<string>,done:seq<string>):seq<string> decreases |l|+|r| {
  if |l|==0 then done+r else if |r|==0 then done+l else
  if Lex(Units(r[0]),Units(l[0])) then KeyMerge(l,r[1..],done+[r[0]])
  else KeyMerge(l[1..],r,done+[l[0]])
}
function KeySort(ks:seq<string>):seq<string> decreases |ks| {
  if |ks|<=1 then ks else KeyMerge(KeySort(ks[..|ks|/2]),KeySort(ks[|ks|/2..]),[])
}
function Digits(t:string):bool { forall i | 0<=i<|t| :: '0'<=t[i]<='9' }
function Val(t:string):int decreases |t| {
  if |t|==0 then 0 else 10*Val(t[..|t|-1])+(t[|t|-1] as int)-('0' as int)
}
function {:opaque} DayNum(year:int,m:int,d:int):int {
  var y:=if m<=2 then year-1 else year;
  var era:=(if y>=0 then y else y-399)/400;
  var yoe:=y-era*400;
  var doy:=(153*(m+(if m>2 then -3 else 9))+2)/5+d-1;
  era*146097 + yoe*365+yoe/4-yoe/100+doy-719468
}
function {:opaque} Back(n:int):Civil {
  var z:=n+719468;
  var era:=(if z>=0 then z else z-146096)/146097;
  var doe:=z-era*146097;
  var yoe:=(doe-doe/1460+doe/36524-doe/146096)/365;
  var y:=yoe+era*400;
  var doy:=doe-(365*yoe+yoe/4-yoe/100);
  var mp:=(5*doy+2)/153;
  var d:=doy-(153*mp+2)/5+1;
  var m:=mp+(if mp<10 then 3 else -9);
  Civil(y+(if m<=2 then 1 else 0),m,d)
}
function {:opaque} Parse(j:J):Day {
  var t:=S(j);
  if |t|!=10 || t[4]!='-' || t[7]!='-' || !Digits(t[..4]) || !Digits(t[5..7]) || !Digits(t[8..]) then NoDay else
  var y:=Val(t[..4]); var m:=Val(t[5..7]); var d:=Val(t[8..]);
  var n:=DayNum(y,m,d);
  if 1<=m<=12 && 1<=d<=31 && Back(n)==Civil(y,m,d) then Date(n,t) else NoDay
}
function DayKey(d:Day):int { if d.Date? then d.n else 0 }
function Making(p:J):Period { Period(p,S(F(p,"period_id")),Parse(F(p,"start_date")),Parse(F(p,"end_date"))) }
predicate Earlier(p:Period,q:Period) {
  DayKey(p.start)<DayKey(q.start) || (DayKey(p.start)==DayKey(q.start) &&
    (DayKey(p.end)<DayKey(q.end) || (DayKey(p.end)==DayKey(q.end) && Lex(Units(p.id),Units(q.id)))))
}
function Merge(left:seq<Period>,right:seq<Period>,done:seq<Period>):seq<Period>
  decreases |left|+|right|
{
  if |left|==0 then done+right else if |right|==0 then done+left else
  if Earlier(right[0],left[0]) then Merge(left,right[1..],done+[right[0]])
  else Merge(left[1..],right,done+[left[0]])
}
function Sort(ps:seq<J>):seq<Period> decreases |ps| {
  if |ps|<=1 then (if |ps|==0 then [] else [Making(ps[0])]) else
    Merge(Sort(ps[..|ps|/2]),Sort(ps[|ps|/2..]),[])
}
function DateFault(ps:seq<Period>):Error decreases |ps| {
  if |ps|==0 then Good else var p:=ps[0];
  if p.start.NoDay? || p.end.NoDay? then Bad("POLICY_PERIOD_START_AFTER_END","period "+
    (if p.id=="" then "(unlabeled)" else p.id)+" has a missing or non-calendar start_date/end_date")
  else if p.start.n>p.end.n then Bad("POLICY_PERIOD_START_AFTER_END","period "+p.id+" starts after it ends")
  else DateFault(ps[1..])
}
function DupFault(ps:seq<J>,seen:set<string>):Error decreases |ps| {
  if |ps|==0 then Good else var id:=S(F(ps[0],"period_id"));
  if id in seen then Bad("DUPLICATE_PERIOD_ID","period_id "+Q(id)+" is declared more than once")
  else DupFault(ps[1..],seen+{id})
}
function OverlapFault(ps:seq<Period>):Error decreases |ps| {
  if |ps|<2 then Good else if DayKey(ps[0].end)>=DayKey(ps[1].start) then
    Bad("POLICY_PERIOD_OVERLAP","period "+ps[0].id+" overlaps period "+ps[1].id) else OverlapFault(ps[1..])
}
function OneEventList(es:seq<J>,id:string,prev:Day,last:Error):Error decreases |es| {
  if |es|==0 then last else var state:=S(F(es[0],"state")); var day:=Parse(F(es[0],"from_date"));
  if state !in {"open","soft_locked","hard_closed"} then
    OneEventList(es[1..],id,prev,Bad("POLICY_UNKNOWN_LOCK_STATE","period "+id+" declares unknown lock state "+
      (if state=="" then "null" else Q(state))))
  else if day.NoDay? || (prev.Date? && day.n<=prev.n) then
    OneEventList(es[1..],id,prev,Bad("POLICY_LOCK_EVENTS_UNORDERED","period "+id+" has missing, non-calendar or non-ascending lock event dates"))
  else OneEventList(es[1..],id,day,last)
}
function EventFault(ps:seq<J>,last:Error):Error decreases |ps| {
  if |ps|==0 then last else
  EventFault(ps[1..],OneEventList(A(F(ps[0],"lock_events")),S(F(ps[0],"period_id")),NoDay,last))
}
function PolicyFault(p:J,ps:seq<J>,sorted:seq<Period>):Error {
  var rp:=S(F(p,"reversal_policy"));
  Pick([DateFault(sorted),DupFault(ps,{}),OverlapFault(sorted),EventFault(ps,Good),
    if rp !in {"original_date","first_open_period","explicit_date"} then
      Bad("POLICY_REVERSAL_POLICY_MISSING","reversal_policy must be one of original_date | first_open_period | explicit_date") else Good,
    if rp=="explicit_date" && Parse(F(p,"explicit_reversal_date")).NoDay? then
      Bad("POLICY_EXPLICIT_DATE_MISSING","reversal_policy explicit_date requires a calendar-valid explicit_reversal_date") else Good,
    if !F(p,"as_of_date").Missing? && Parse(F(p,"as_of_date")).NoDay? then
      Bad("POLICY_AS_OF_DATE_INVALID","as_of_date must be a calendar-valid YYYY-MM-DD date when given") else Good,
    if |A(F(p,"entries"))|>500 then Bad("ENTRY_CAP_EXCEEDED",NatText(|A(F(p,"entries"))|)+" entries declared; the cap is 500") else Good])
}
function Lock(es:seq<J>,day:int,cur:string):string decreases |es| {
  if |es|==0 then cur else var t:=Parse(F(es[0],"from_date"));
  if t.Date? && t.n<=day then Lock(es[1..],day,S(F(es[0],"state"))) else cur
}
function At(p:Period,day:int):string { Lock(A(F(p.raw,"lock_events")),day,"open") }
function Find(ps:seq<Period>,day:int,entered:int,open:bool):Search decreases |ps| {
  if |ps|==0 then NotFound else var p:=ps[0];
  if p.start.Date? && p.end.Date? &&
    (if open then p.start.n>=day && At(p,entered)=="open" else p.start.n<=day<=p.end.n)
  then Found(p) else Find(ps[1..],day,entered,open)
}
function Exempt(roles:seq<J>,policy:seq<J>):J decreases |roles| {
  if |roles|==0 then Nil else if S(roles[0])!="" && roles[0] in policy then roles[0] else Exempt(roles[1..],policy)
}
function Failed(id:string,self:J,code:string,period:J,state:J,effective:J):Rec {
  Rec(id,"refuse",period,state,Nil,effective,Txt(code),self)
}
function {:opaque} One(e:J,ps:seq<Period>,p:J):Rec {
  var id:=S(F(e,"entry_id")); var pb:=S(F(e,"prepared_by")); var ab:=S(F(e,"approved_by"));
  var self:=if pb!="" && ab!="" then Bool(pb==ab) else Nil;
  var rawIn:=S(F(e,"entered_on"));
  var entered:=if rawIn=="" then Parse(F(p,"as_of_date")) else Parse(F(e,"entered_on"));
  if entered.NoDay? then Failed(id,self,if rawIn=="" then "MISSING_ENTERED_ON_AND_AS_OF" else "BAD_DATE",Nil,Nil,Nil) else
  var rev:=B(F(e,"is_reversal")); var rp:=S(F(p,"reversal_policy")); var orig:=Parse(F(e,"original_effective_date"));
  var resolved:=if rev && rp=="first_open_period" && orig.Date? then Find(ps,orig.n,entered.n,true) else NotFound;
  var eff:=if !rev then Parse(F(e,"effective_date")) else
    if rp=="explicit_date" then Parse(F(p,"explicit_reversal_date")) else
    if rp=="original_date" then orig else if resolved.Found? then resolved.p.start else NoDay;
  if eff.NoDay? then Failed(id,self,if rev && rp=="first_open_period" && orig.Date? then "NO_OPEN_PERIOD_FOR_REVERSAL" else "BAD_DATE",Nil,Nil,Nil) else
  var effective:=if rev then Txt(eff.iso) else Nil;
  var place:=Find(ps,eff.n,entered.n,false);
  if place.NotFound? then Failed(id,self,"NO_PERIOD_FOR_DATE",Nil,Nil,effective) else
  var period:=Txt(place.p.id); var state:=At(place.p,entered.n);
  var used:=Exempt(A(F(e,"roles")),A(F(p,"soft_lock_exempt_roles")));
  if state=="hard_closed" then Failed(id,self,"HARD_CLOSED",period,Txt(state),effective) else
  if state=="soft_locked" then
    if used.Nil? then Failed(id,self,"SOFT_LOCKED",period,Txt(state),effective)
    else Rec(id,"allow_exempt",period,Txt(state),used,effective,Nil,self)
  else Rec(id,"allow",period,Txt(state),Nil,effective,Nil,self)
}
function {:opaque} PVersion(p:J):J {
  if p.Obj? && F(p,"policy_version").Txt? && F(p,"policy_version")!=Txt("") then F(p,"policy_version") else Nil
}
function PSeq(p:J):seq<J> { A(F(p,"periods")) }
function PSort(p:J):seq<Period> { Sort(PSeq(p)) }
function ESeq(p:J):seq<J> { A(F(p,"entries")) }
function {:opaque} Input(p:J):Error {
  if !p.Obj? then Wrong("policy parameters must be a plain object") else
  var h:=HashLoop([Visit(p,"pp",1)],0,398004); if h.Bad? then h else Shape(p)
}
function {:opaque} Policy(p:J):Error { PolicyFault(p,PSeq(p),PSort(p)) }
function Reason(e:Error):J { if e.Bad? then Txt(e.code+": "+e.message) else Nil }
function {:opaque} RecordList(p:J):seq<Rec>
  ensures |RecordList(p)| == |ESeq(p)|
  ensures forall i | 0<=i<|ESeq(p)| :: RecordList(p)[i] == One(ESeq(p)[i],PSort(p),p)
{
  var es:=ESeq(p); var ps:=PSort(p);
  seq(|es|,i requires 0<=i<|es| => One(es[i],ps,p))
}
function Inc(c:Count,r:Rec):Count {
  Count(c.allow+(if r.decision=="allow" then 1 else 0),
    c.allowExempt+(if r.decision=="allow_exempt" then 1 else 0),c.refuse+(if r.decision=="refuse" then 1 else 0))
}
function {:opaque} Total(rs:seq<Rec>,x:J,acc:Count):Count decreases |rs| {
  if |rs|==0 then acc else Total(rs[1..],x,if x.Nil? || rs[0].period==x then Inc(acc,rs[0]) else acc)
}
function {:opaque} ByPeriod(ps:seq<J>,rs:seq<Rec>,acc:map<string,Count>):map<string,Count> decreases |ps| {
  if |ps|==0 then acc else var id:=S(F(ps[0],"period_id"));
  ByPeriod(ps[1..],rs,acc[id:=Total(rs,Txt(id),Count(0,0,0))])
}
function {:opaque} Warn(c:Count):seq<string>
  ensures Warn(c) == (if c.refuse>0 then ["PERIOD_LOCK_ENTRIES_REFUSED"] else []) +
    (if c.allowExempt>0 then ["PERIOD_LOCK_EXEMPT_USED"] else [])
{
  (if c.refuse>0 then ["PERIOD_LOCK_ENTRIES_REFUSED"] else []) +
  (if c.allowExempt>0 then ["PERIOD_LOCK_EXEMPT_USED"] else [])
}

method TwinCompute(p:J) returns(o:Out)
  ensures o.version==PVersion(p)
  ensures o.digest==(if Input(p).Bad? then Nil else Txt(Digest(PSeq(p))))
  ensures o.execution==(if Input(p).Bad? || Policy(p).Bad? then "did_not_run" else "ran")
  ensures o.reason==(if Input(p).Bad? then Reason(Input(p)) else Reason(Policy(p)))
  ensures |o.entries|==o.count
  ensures o.count==(if Input(p).Bad? || Policy(p).Bad? then 0 else |ESeq(p)|)
  ensures forall i | 0<=i<o.count :: o.entries[i] == One(ESeq(p)[i],PSort(p),p)
  ensures o.byDecision==Total(o.entries,Nil,Count(0,0,0))
  ensures o.byPeriod==(if Input(p).Bad? || Policy(p).Bad? then map[] else ByPeriod(PSeq(p),o.entries,map[]))
  ensures o.warnings==(if Input(p).Bad? || Policy(p).Bad? then ["PERIOD_LOCK_POLICY_FAULT"] else
    (if o.byDecision.refuse>0 then ["PERIOD_LOCK_ENTRIES_REFUSED"] else []) +
    (if o.byDecision.allowExempt>0 then ["PERIOD_LOCK_EXEMPT_USED"] else []))
{
  var pv:=PVersion(p);
  var shape:=Input(p);
  if shape.Bad? {
    assert Input(p).Bad?;
    CalcEmpty();
    o:=Out(pv,Nil,"did_not_run",Reason(shape),0,[],["PERIOD_LOCK_POLICY_FAULT"],Count(0,0,0),map[]); return;
  }
  assert Input(p).Good?;
  var d:=Txt(Digest(PSeq(p)));
  var fault:=Policy(p);
  if fault.Bad? {
    CalcEmpty();
    o:=Out(pv,d,"did_not_run",Reason(fault),0,[],["PERIOD_LOCK_POLICY_FAULT"],Count(0,0,0),map[]); return;
  }
  var rs:=RecordList(p);
  forall i | 0<=i<|rs|
    ensures rs[i]==One(ESeq(p)[i],PSort(p),p)
  {
    assert rs[i]==RecordList(p)[i];
  }
  var c:=Total(rs,Nil,Count(0,0,0));
  o:=Out(pv,d,"ran",Nil,|rs|,rs,Warn(c),c,ByPeriod(PSeq(p),rs,map[]));
}
method TwinComputeFull(p:J) returns(o:Out) {
  o := TwinCompute(p);
}
method AssertSpec(p:J) {
  var o:=TwinCompute(p);
  assert o.version==PVersion(p);
  assert o.digest==(if Input(p).Bad? then Nil else Txt(Digest(PSeq(p))));
  assert o.execution==(if Input(p).Bad? || Policy(p).Bad? then "did_not_run" else "ran");
  assert o.reason==(if Input(p).Bad? then Reason(Input(p)) else Reason(Policy(p)));
  assert |o.entries|==o.count;
  assert o.count==(if Input(p).Bad? || Policy(p).Bad? then 0 else |ESeq(p)|);
  assert forall i | 0<=i<o.count :: o.entries[i] == One(ESeq(p)[i],PSort(p),p);
  assert o.byDecision==Total(o.entries,Nil,Count(0,0,0));
  assert o.byPeriod==(if Input(p).Bad? || Policy(p).Bad? then map[] else ByPeriod(PSeq(p),o.entries,map[]));
  assert o.warnings==(if Input(p).Bad? || Policy(p).Bad? then ["PERIOD_LOCK_POLICY_FAULT"] else
    (if o.byDecision.refuse>0 then ["PERIOD_LOCK_ENTRIES_REFUSED"] else []) +
    (if o.byDecision.allowExempt>0 then ["PERIOD_LOCK_EXEMPT_USED"] else []));
}
lemma CalcEmpty()
  ensures Total([],Nil,Count(0,0,0))==Count(0,0,0)
{
  reveal Total();
}
lemma LeapDayNumberRoundTrip()
  ensures Back(DayNum(2028,2,29))==Civil(2028,2,29)
  ensures Back(DayNum(2026,2,29))==Civil(2026,3,1)
{
  reveal Back();
  reveal DayNum();
}
lemma RefusedAndExemptBothWarn()
  ensures Warn(Count(9,1,1))==["PERIOD_LOCK_ENTRIES_REFUSED","PERIOD_LOCK_EXEMPT_USED"]
  ensures Inc(Count(9,1,1),Failed("r",Nil,"BAD_DATE",Nil,Nil,Nil))==Count(9,1,2)
{
  reveal Warn();
}
