datatype J = Nil | B(bit:bool) | N(value:real) | S(text:string) | A(items:seq<J>) | O(fields:map<string,J>)
datatype NumInput = NoNumber | Finite(n:real)
datatype Arg = Missing | Item(text:string, bad:bool, obj:bool, arr:bool, children:seq<Arg>, props:map<string,Arg>, number:NumInput)
function G(a:Arg,k:string):Arg {if a.Item? && k in a.props then a.props[k] else Missing}
function Txt(a:Arg):string {if a.Missing? then "" else a.text}
function Rows(a:Arg):seq<Arg> {if a.Item? && a.arr then a.children else []}
function IsArray(a:Arg):bool {a.Item? && a.arr}
function IsObject(a:Arg):bool {a.Item? && a.obj}
function Bad(a:Arg):bool {a.Item? && a.bad}
function Unsafe(a:Arg):bool decreases a {
 a.Item? && ((a.number.Finite? && a.number.n==(a.number.n.Floor as real) && (a.number.n< -9007199254740991.0 || a.number.n>9007199254740991.0)) || (exists i | 0<=i<|a.children| :: Unsafe(a.children[i])) || (exists k | k in a.props :: Unsafe(a.props[k])))
}
function T(a:Arg,k:string):string {Txt(G(a,k))}
function CanRead(a:Arg,keys:seq<string>):bool decreases |keys| { |keys|==0 || (!Bad(G(a,keys[0])) && CanRead(a,keys[1..])) }
function Dec(n:nat):string decreases n {
 var c:=((n%10)+48) as char;
 if n<10 then [c] else Dec(n/10)+[c]
}
function Idx(s:string,i:nat):string {s+"["+Dec(i)+"]"}
function Digit(c:char):bool {'0'<=c<='9'}
function Num(c:char):int {c as int - 48}
function Date(s:string):bool {
 |s|==10 && s[4]=='-' && s[7]=='-' && (forall i | 0<=i<10 && i!=4 && i!=7 :: Digit(s[i])) &&
 (var y:=1000*Num(s[0])+100*Num(s[1])+10*Num(s[2])+Num(s[3]);
 var m:=10*Num(s[5])+Num(s[6]);var d:=10*Num(s[8])+Num(s[9]);
 var leap:=(y%4==0 && y%100!=0) || y%400==0;
 1<=m<=12 && 1<=d<=(if m==2 then (if leap then 29 else 28) else if m in [4,6,9,11] then 30 else 31))
}
function Before(a:string,b:string):bool decreases |a| {
 if |a|==0 then |b|>0 else if |b|==0 then false else if a[0]<b[0] then true else if a[0]>b[0] then false else Before(a[1..],b[1..])
}
const Modules:seq<string> := ["sec-2026","amla"]
const Statuses:seq<string> := ["delivered","open"]
const Checks:seq<string> := ["PASS","FAIL","NOT_ASSESSED"]
const AmlaDate:string := "2028-01-01"
const Commencement:string := "direct supervision of selected obliged entities commences six months after publication of the selection list"
function Known(m:string):seq<string> {if m=="amla" then ["six_member_state_eligibility","high_risk_selection_evidence","supervision_commencement_tracking"] else ["ai_supervision","records_channel_controls","controls_operate_evidence"]}
function KnownText(m:string):string {var ks:=Known(m);if |ks|==3 then ks[0]+", "+ks[1]+", "+ks[2] else ""}
function ScanReq(s:seq<Arg>,i:nat,seen:set<string>):seq<string> decreases |s| {
 if |s|==0 then [] else var a:=s[0];var w:=Idx("requests",i);var id:=T(a,"id");
 if !IsObject(a) then [w+" must be an object."]+ScanReq(s[1..],i+1,seen) else
 (if id=="" then [w+".id is required (synthetic identifier)."] else if id in seen then [w+".id \""+id+"\" duplicates an earlier request id."] else [])+
 (if T(a,"status") !in Statuses then [w+".status must be delivered or open."] else [])+
 (if !Date(T(a,"due_date")) then [w+".due_date must be a real calendar date formatted YYYY-MM-DD."] else [])+
 ScanReq(s[1..],i+1,if id=="" then seen else seen+{id})
}
function ScanCheck(s:seq<Arg>,i:nat,m:string,seen:set<string>):seq<string> decreases |s| {
 if |s|==0 then [] else var a:=s[0];var w:=Idx("module_checklist",i);var id:=T(a,"item");
 if !IsObject(a) then [w+" must be an object."]+ScanCheck(s[1..],i+1,m,seen) else
 (if id=="" then [w+".item is required."] else if id !in Known(m) then [w+".item \""+id+"\" is not a "+m+" checklist item ("+KnownText(m)+")."] else if id in seen then [w+".item \""+id+"\" is assessed more than once."] else [])+
 (if T(a,"status") !in Checks then [w+".status must be PASS, FAIL, or NOT_ASSESSED."] else [])+
 (if !G(a,"note").Missing? && T(a,"note")=="" then [w+".note, when supplied, must be non-empty text."] else [])+
 ScanCheck(s[1..],i+1,m,if id in Known(m) then seen+{id} else seen)
}
function IdSet(s:seq<Arg>):set<string> decreases |s| {
 if |s|==0 then {} else (if IsObject(s[0]) && T(s[0],"id")!="" then {T(s[0],"id")} else {})+IdSet(s[1..])
}
function ScanEv(s:seq<Arg>,i:nat,known:set<string>):seq<string> decreases |s| {
 if |s|==0 then [] else var id:=Txt(s[0]);
 (if id in known then [] else [Idx("evidence_request_ids",i)+" \""+(if id=="" then "(empty)" else id)+" does not match any request id."])+ScanEv(s[1..],i+1,known)
}
function AllRead(s:seq<Arg>,keys:seq<string>):bool decreases |s| { |s|==0 || ((!IsObject(s[0]) || CanRead(s[0],keys)) && AllRead(s[1..],keys)) }
function AllText(s:seq<Arg>):bool decreases |s| { |s|==0 || (!Bad(s[0]) && AllText(s[1..])) }
datatype Work = Boom | Refusal(errors:seq<string>) | Ready(asOf:string,mod:string,req:seq<Arg>,cl:Arg,ev:Arg)
opaque function Prepare(a:Arg):Work
 ensures Prepare(a).Ready? ==> |Prepare(a).req|>0
 ensures Prepare(a).Refusal? ==> |Prepare(a).errors|>0
{
 var dt:=T(a,"as_of");var m:=T(a,"module");var r:=G(a,"requests");var rr:=Rows(r);var c:=G(a,"module_checklist");var e:=G(a,"evidence_request_ids");
 if !CanRead(a,["as_of","module"]) || !AllRead(rr,["id","status","due_date"]) ||
   (m in Modules && !AllRead(Rows(c),["item","status","note"])) ||
   (IsArray(r) && !AllText(Rows(e))) then Boom else
 var errors:=
 (if dt=="" then ["as_of is required (declared assessment date, YYYY-MM-DD)."] else if !Date(dt) then ["as_of \""+dt+"\" must be a real calendar date formatted YYYY-MM-DD."] else [])+
 (if m=="" then ["module is required (sec-2026 or amla)."] else if m !in Modules then ["module \""+m+"\" is not one of the pack's regime modules (sec-2026, amla)."] else [])+
 (if |rr|==0 then ["requests must be a non-empty array of examination requests."] else ScanReq(rr,0,{}))+
 (if c.Missing? then [] else if !IsArray(c) then ["module_checklist, when supplied, must be an array of {item, status}."] else if m !in Modules then ["module_checklist requires a valid module."] else ScanCheck(Rows(c),0,m,{}))+
 (if e.Missing? then [] else if |Rows(e)|==0 then ["evidence_request_ids, when supplied, must be a non-empty array of request ids."] else if !IsArray(r) then ["evidence_request_ids requires a valid requests array."] else ScanEv(Rows(e),0,IdSet(rr)));
 if |errors|>0 then Refusal(errors) else Ready(dt,m,rr,c,e)
}
function CountStatus(s:seq<Arg>,k:string):nat decreases |s| {
 if |s|==0 then 0 else (if T(s[0],"status")==k then 1 else 0)+CountStatus(s[1..],k)
}
function Overdue(a:Arg,dt:string):bool {T(a,"status")=="open" && Before(T(a,"due_date"),dt)}
function OverdueIds(s:seq<Arg>,dt:string):seq<string> decreases |s| {
 if |s|==0 then [] else (if Overdue(s[0],dt) then [T(s[0],"id")] else [])+OverdueIds(s[1..],dt)
}
function Tenths(d:nat,n:nat):nat requires n>0 { (2000*d+n)/(2*n) }
function Findings(n:nat,o:nat):J { A([O(map["check":=S("overdue_requests"),"status":=S(if o>0 then "FAIL" else "PASS"),"detail":=S(Dec(o)+" of "+Dec(n)+" requests overdue")])]) }
function Overall(t:nat,o:nat):string {if t==1000 && o==0 then "READY" else if t==0 then "NOT_READY" else "AT_RISK"}
function Choose(s:seq<Arg>,k:string,id:string):Arg decreases |s| {if |s|==0 then Missing else if T(s[0],k)==id then s[0] else Choose(s[1..],k,id)}
datatype CheckRow = CheckRow(item:string,status:string,assessed:bool,note:Arg)
function Items(known:seq<string>,s:seq<Arg>):seq<CheckRow> decreases |known| {
 if |known|==0 then [] else var id:=known[0];var c:=Choose(s,"item",id);
 [CheckRow(id,if c.Missing? then "NOT_ASSESSED" else T(c,"status"),!c.Missing?,G(c,"note"))]+Items(known[1..],s)
}
function CheckCount(s:seq<CheckRow>,k:string):nat decreases |s| {if |s|==0 then 0 else (if s[0].status==k then 1 else 0)+CheckCount(s[1..],k)}
function MissingCount(s:seq<CheckRow>):nat decreases |s| {if |s|==0 then 0 else (if s[0].assessed then 0 else 1)+MissingCount(s[1..])}
function AnnexVerdict(f:nat,a:nat):string {if f>0 then "GAPS" else if a>0 then "INCOMPLETE" else "COMPLETE"}
datatype Annex = NoAnnex | AnnexBody(annexModule:string,edition:string,items:seq<CheckRow>,pass:nat,fail:nat,notAssessed:nat,missing:nat,annexVerdict:string,amla:bool,pre:bool)
opaque function MakeAnnex(w:Work):Annex requires w.Ready?
 ensures MakeAnnex(w).NoAnnex? == w.cl.Missing?
 ensures MakeAnnex(w).AnnexBody? ==> (var i:=Items(Known(w.mod),Rows(w.cl)); var f:=CheckCount(i,"FAIL"); var n:=CheckCount(i,"NOT_ASSESSED"); MakeAnnex(w)==AnnexBody(w.mod,if w.mod=="amla" then "selection-window-1" else "FY2026",i,CheckCount(i,"PASS"),f,n,MissingCount(i),AnnexVerdict(f,n),w.mod=="amla",w.mod=="amla" && Before(w.asOf,AmlaDate))) {
 if w.cl.Missing? then NoAnnex else var it:=Items(Known(w.mod),Rows(w.cl));var f:=CheckCount(it,"FAIL");var n:=CheckCount(it,"NOT_ASSESSED");
 AnnexBody(w.mod,if w.mod=="amla" then "selection-window-1" else "FY2026",it,CheckCount(it,"PASS"),f,n,MissingCount(it),AnnexVerdict(f,n),w.mod=="amla",w.mod=="amla" && Before(w.asOf,AmlaDate))
}
function CheckJSON(c:CheckRow):J {O(map["item":=S(c.item),"status":=S(c.status),"assessed":=B(c.assessed)]+(if c.note.Missing? then map[] else map["note":=S(Txt(c.note))]))}
function AnnexJSON(a:Annex):J requires a.AnnexBody? {
 O(map["module":=S(a.annexModule),"edition":=S(a.edition),"items":=A(seq(|a.items|,i requires 0<=i<|a.items| => CheckJSON(a.items[i]))),
 "summary":=O(map["pass":=N(a.pass as real),"fail":=N(a.fail as real),"not_assessed":=N(a.notAssessed as real),"missing":=N(a.missing as real)]),"annex_verdict":=S(a.annexVerdict)]+
 (if a.amla then map["first_selection_deadline":=S(AmlaDate),"pre_effective":=B(a.pre),"commencement_rule":=S(Commencement)] else map[]))
}
function Binder(id:string,p:string,r:string):J {O(map["tool_id":=S(id),"path":=S(p),"role":=S(r)])}
const Binders:seq<J> := [Binder("T574","tools/574-casefile-binder-composer.html","compose the casefile binder"),Binder("T575","tools/575-casefile-binder-verifier.html","verify binder completeness and integrity"),Binder("T576","tools/576-evidence-handover-bundle.html","build the evidence handover bundle")]
datatype Link = Link(id:string,handover:string)
datatype Handoff = NoHandoff | Links(per:seq<Link>,mode:string,tools:seq<J>)
function Handover(r:Arg,dt:string):string {if T(r,"status")=="delivered" then "ELIGIBLE" else if Overdue(r,dt) then "BLOCKED_OVERDUE" else "BLOCKED_NOT_DELIVERED"}
function LinksFor(es:seq<Arg>,rs:seq<Arg>,dt:string):seq<Link> decreases |es| {
 if |es|==0 then [] else var id:=Txt(es[0]);[Link(id,Handover(Choose(rs,"id",id),dt))]+LinksFor(es[1..],rs,dt)
}
function Blocked(s:seq<Link>):bool decreases |s| { |s|>0 && (s[0].handover!="ELIGIBLE" || Blocked(s[1..])) }
function LinkJSON(l:Link):J {O(map["request_id":=S(l.id),"handover":=S(l.handover)])}
function HandoffJSON(h:Handoff):J requires h.Links? {O(map["mode":=S(h.mode),"binder_tools":=A(h.tools),"per_request":=A(seq(|h.per|,i requires 0<=i<|h.per| => LinkJSON(h.per[i])))])}
datatype Payload = Declined(errors:seq<string>,valid:bool) | Pack(total:nat,delivered:nat,open:nat,overdueIds:seq<string>,overdueCount:nat,tenths:nat,findings:J,overall:string,annex:Annex,handoff:Handoff)
function Texts(s:seq<string>):J {A(seq(|s|,i requires 0<=i<|s| => S(s[i])))}
function Serialize(p:Payload):J {
 if p.Declined? then O(map["valid":=B(p.valid),"errors":=Texts(p.errors)]) else
 O(map["total":=N(p.total as real),"delivered":=N(p.delivered as real),"open":=N(p.open as real),"overdue_count":=N(p.overdueCount as real),"overdue_ids":=Texts(p.overdueIds),"readiness_pct":=N(p.tenths as real/10.0),"findings":=p.findings,"overall":=S(p.overall)]+
 (if p.annex.NoAnnex? then map[] else map["module_annex":=AnnexJSON(p.annex)])+
 (if p.handoff.NoHandoff? then map[] else map["evidence_handoff":=HandoffJSON(p.handoff)]))
}
function Flags(p:Payload,m:string):seq<string> {
 if p.Declined? then ["EXAMPACK_INTAKE_INVALID"] else
 ["EXAMPACK_INTAKE_OK",if m=="amla" then "EXAMPACK_MODULE_AMLA" else "EXAMPACK_MODULE_SEC2026","EXAMPACK_"+p.overall]+
 (if p.annex.NoAnnex? then [] else (if p.annex.pre then ["EXAMPACK_AMLA_PRE_EFFECTIVE"] else [])+["EXAMPACK_ANNEX_"+p.annex.annexVerdict])+
 (if p.handoff.Links? && Blocked(p.handoff.per) then ["EXAMPACK_EVIDENCE_HANDBLOCKED"] else [])
}
opaque function MakeHandoff(w:Work):Handoff requires w.Ready?
 ensures MakeHandoff(w).NoHandoff? == w.ev.Missing?
 ensures MakeHandoff(w).Links? ==> MakeHandoff(w)==Links(LinksFor(Rows(w.ev),w.req,w.asOf),"composition",Binders) {
 if w.ev.Missing? then NoHandoff else Links(LinksFor(Rows(w.ev),w.req,w.asOf),"composition",Binders)
}
opaque function Build(w:Work):Payload requires w.Ready? && |w.req|>0
 ensures Build(w).Pack?
 ensures Build(w).total==|w.req|
 ensures Build(w).delivered==CountStatus(w.req,"delivered")
 ensures Build(w).open==CountStatus(w.req,"open")
 ensures Build(w).overdueIds==OverdueIds(w.req,w.asOf)
 ensures Build(w).overdueCount==|OverdueIds(w.req,w.asOf)|
 ensures Build(w).tenths==Tenths(CountStatus(w.req,"delivered"),|w.req|)
 ensures Build(w).findings==Findings(|w.req|,|OverdueIds(w.req,w.asOf)|)
 ensures Build(w).overall==Overall(Tenths(CountStatus(w.req,"delivered"),|w.req|),|OverdueIds(w.req,w.asOf)|)
 ensures Build(w).annex==MakeAnnex(w)
 ensures Build(w).handoff==MakeHandoff(w) {
 var n:=|w.req|;var d:=CountStatus(w.req,"delivered");var ids:=OverdueIds(w.req,w.asOf);var t:=Tenths(d,n);
 Pack(n,d,CountStatus(w.req,"open"),ids,|ids|,t,Findings(n,|ids|),Overall(t,|ids|),MakeAnnex(w),MakeHandoff(w))
}
datatype Result = Outside(reason:string) | Thrown(kind:string,msg:string) | Inside(p:Payload,flags:seq<string>)
method TwinCompute(a:Arg) returns (o:Result)
  ensures o.Outside? == Unsafe(a)
  ensures o.Outside? ==> o.reason=="input_whole"
  ensures o.Thrown? == (!Unsafe(a) && Prepare(a).Boom?)
  ensures o.Thrown? ==> o.kind=="TypeError" && o.msg=="Cannot convert object to primitive value"
  ensures o.Inside? ==> (o.p.Pack? == Prepare(a).Ready?) && (o.p.Declined? == Prepare(a).Refusal?)
  ensures o.Inside? && o.p.Declined? && Prepare(a).Refusal? ==> !o.p.valid && o.p.errors==Prepare(a).errors && o.flags==["EXAMPACK_INTAKE_INVALID"]
  ensures o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (var w:=Prepare(a); o.p.total==|w.req|)
  ensures o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (var w:=Prepare(a); o.p.delivered==CountStatus(w.req,"delivered"))
  ensures o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (var w:=Prepare(a); o.p.open==CountStatus(w.req,"open"))
  ensures o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (var w:=Prepare(a); o.p.overdueIds==OverdueIds(w.req,w.asOf))
  ensures o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (var w:=Prepare(a); o.p.overdueCount==|OverdueIds(w.req,w.asOf)|)
  ensures o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (var w:=Prepare(a); o.p.tenths==Tenths(CountStatus(w.req,"delivered"),|w.req|))
  ensures o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (var w:=Prepare(a); o.p.findings==Findings(|w.req|,|OverdueIds(w.req,w.asOf)|))
  ensures o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (var w:=Prepare(a); o.p.overall==Overall(Tenths(CountStatus(w.req,"delivered"),|w.req|),|OverdueIds(w.req,w.asOf)|))
  ensures o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (o.p.annex.NoAnnex? == Prepare(a).cl.Missing?) && (o.p.handoff.NoHandoff? == Prepare(a).ev.Missing?)
  ensures o.Inside? && o.p.Pack? && Prepare(a).Ready? && o.p.annex.AnnexBody? ==> (var w:=Prepare(a); var i:=Items(Known(w.mod),Rows(w.cl)); var f:=CheckCount(i,"FAIL"); var n:=CheckCount(i,"NOT_ASSESSED"); o.p.annex==AnnexBody(w.mod,if w.mod=="amla" then "selection-window-1" else "FY2026",i,CheckCount(i,"PASS"),f,n,MissingCount(i),AnnexVerdict(f,n),w.mod=="amla",w.mod=="amla" && Before(w.asOf,AmlaDate)))
  ensures o.Inside? && o.p.Pack? && Prepare(a).Ready? && o.p.handoff.Links? ==> (var w:=Prepare(a); o.p.handoff==Links(LinksFor(Rows(w.ev),w.req,w.asOf),"composition",Binders))
  ensures o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (var w:=Prepare(a); o.flags==["EXAMPACK_INTAKE_OK",if w.mod=="amla" then "EXAMPACK_MODULE_AMLA" else "EXAMPACK_MODULE_SEC2026","EXAMPACK_"+o.p.overall]+(if o.p.annex.NoAnnex? then [] else (if o.p.annex.pre then ["EXAMPACK_AMLA_PRE_EFFECTIVE"] else [])+["EXAMPACK_ANNEX_"+o.p.annex.annexVerdict])+(if o.p.handoff.Links? && Blocked(o.p.handoff.per) then ["EXAMPACK_EVIDENCE_HANDBLOCKED"] else []))
{
 if Unsafe(a) { o:=Outside("input_whole"); }
 else { var w:=Prepare(a);
  if w.Boom? { o:=Thrown("TypeError","Cannot convert object to primitive value"); }
  else if w.Refusal? { o:=Inside(Declined(w.errors,false),["EXAMPACK_INTAKE_INVALID"]); }
  else { var p:=Build(w); o:=Inside(p,Flags(p,w.mod)); }
 }
}
method TwinComputeFull(a:Arg) returns (o:Result)
{
  o:=TwinCompute(a);
}

method AssertSpec(a:Arg)
{
 var o:=TwinCompute(a);
 assert o.Outside? == Unsafe(a);
 assert o.Outside? ==> o.reason=="input_whole";
 assert o.Thrown? == (!Unsafe(a) && Prepare(a).Boom?);
 assert o.Thrown? ==> o.kind=="TypeError" && o.msg=="Cannot convert object to primitive value";
 assert o.Inside? ==> (o.p.Pack? == Prepare(a).Ready?) && (o.p.Declined? == Prepare(a).Refusal?);
 assert o.Inside? && o.p.Declined? && Prepare(a).Refusal? ==> !o.p.valid && o.p.errors==Prepare(a).errors && o.flags==["EXAMPACK_INTAKE_INVALID"];
 assert o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (var w:=Prepare(a); o.p.total==|w.req|);
 assert o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (var w:=Prepare(a); o.p.delivered==CountStatus(w.req,"delivered"));
 assert o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (var w:=Prepare(a); o.p.open==CountStatus(w.req,"open"));
 assert o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (var w:=Prepare(a); o.p.overdueIds==OverdueIds(w.req,w.asOf));
 assert o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (var w:=Prepare(a); o.p.overdueCount==|OverdueIds(w.req,w.asOf)|);
 assert o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (var w:=Prepare(a); o.p.tenths==Tenths(CountStatus(w.req,"delivered"),|w.req|));
 assert o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (var w:=Prepare(a); o.p.findings==Findings(|w.req|,|OverdueIds(w.req,w.asOf)|));
 assert o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (var w:=Prepare(a); o.p.overall==Overall(Tenths(CountStatus(w.req,"delivered"),|w.req|),|OverdueIds(w.req,w.asOf)|));
 assert o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (o.p.annex.NoAnnex? == Prepare(a).cl.Missing?) && (o.p.handoff.NoHandoff? == Prepare(a).ev.Missing?);
 assert o.Inside? && o.p.Pack? && Prepare(a).Ready? && o.p.annex.AnnexBody? ==> (var w:=Prepare(a); var i:=Items(Known(w.mod),Rows(w.cl)); var f:=CheckCount(i,"FAIL"); var n:=CheckCount(i,"NOT_ASSESSED"); o.p.annex==AnnexBody(w.mod,if w.mod=="amla" then "selection-window-1" else "FY2026",i,CheckCount(i,"PASS"),f,n,MissingCount(i),AnnexVerdict(f,n),w.mod=="amla",w.mod=="amla" && Before(w.asOf,AmlaDate)));
 assert o.Inside? && o.p.Pack? && Prepare(a).Ready? && o.p.handoff.Links? ==> (var w:=Prepare(a); o.p.handoff==Links(LinksFor(Rows(w.ev),w.req,w.asOf),"composition",Binders));
 assert o.Inside? && o.p.Pack? && Prepare(a).Ready? ==> (var w:=Prepare(a); o.flags==["EXAMPACK_INTAKE_OK",if w.mod=="amla" then "EXAMPACK_MODULE_AMLA" else "EXAMPACK_MODULE_SEC2026","EXAMPACK_"+o.p.overall]+(if o.p.annex.NoAnnex? then [] else (if o.p.annex.pre then ["EXAMPACK_AMLA_PRE_EFFECTIVE"] else [])+["EXAMPACK_ANNEX_"+o.p.annex.annexVerdict])+(if o.p.handoff.Links? && Blocked(o.p.handoff.per) then ["EXAMPACK_EVIDENCE_HANDBLOCKED"] else []));
}

// Published fixture: worked-example-at-risk.
lemma {:fuel CountStatus, 5, 6} {:fuel OverdueIds, 5, 6} {:fuel Before, 13, 14} ExampleAtRiskPack()
{
  var p := Item("[object Object]", false,true,false,[],map["as_of" := Item("2026-09-03",false,false,false,[],map[],NoNumber), "module" := Item("sec-2026",false,false,false,[],map[],NoNumber), "requests" := Item("",false,true,true,[Item("[object Object]", false,true,false,[],map["id" := Item("R-01",false,false,false,[],map[],NoNumber), "status" := Item("delivered",false,false,false,[],map[],NoNumber), "due_date" := Item("2026-09-15",false,false,false,[],map[],NoNumber)],NoNumber), Item("[object Object]", false,true,false,[],map["id" := Item("R-02",false,false,false,[],map[],NoNumber), "status" := Item("open",false,false,false,[],map[],NoNumber), "due_date" := Item("2026-09-10",false,false,false,[],map[],NoNumber)],NoNumber), Item("[object Object]", false,true,false,[],map["id" := Item("R-03",false,false,false,[],map[],NoNumber), "status" := Item("open",false,false,false,[],map[],NoNumber), "due_date" := Item("2026-08-30",false,false,false,[],map[],NoNumber)],NoNumber)],map[],NoNumber)],NoNumber);
  var r := Rows(G(p,"requests"));
  var date := T(p,"as_of");
  assert Date(date);
  assert |r| == 3;
  assert CountStatus(r,"delivered") == 1;
  assert OverdueIds(r,date) == ["R-03"];
  assert Tenths(CountStatus(r,"delivered"),|r|) == 333;
  assert Overall(Tenths(CountStatus(r,"delivered"),|r|),|OverdueIds(r,date)|) == "AT_RISK";
}

// Published fixture: ready-path-zero-overdue.
lemma {:fuel CountStatus, 5, 6} {:fuel OverdueIds, 5, 6} {:fuel Before, 13, 14} ExampleReadyPack()
{
  var p := Item("[object Object]", false,true,false,[],map["as_of" := Item("2026-09-03",false,false,false,[],map[],NoNumber), "module" := Item("sec-2026",false,false,false,[],map[],NoNumber), "requests" := Item("",false,true,true,[Item("[object Object]", false,true,false,[],map["id" := Item("R-01",false,false,false,[],map[],NoNumber), "status" := Item("delivered",false,false,false,[],map[],NoNumber), "due_date" := Item("2026-09-01",false,false,false,[],map[],NoNumber)],NoNumber), Item("[object Object]", false,true,false,[],map["id" := Item("R-02",false,false,false,[],map[],NoNumber), "status" := Item("delivered",false,false,false,[],map[],NoNumber), "due_date" := Item("2026-08-15",false,false,false,[],map[],NoNumber)],NoNumber)],map[],NoNumber)],NoNumber);
  var r := Rows(G(p,"requests"));
  var date := T(p,"as_of");
  assert Date(date);
  assert |r| == 2;
  assert CountStatus(r,"delivered") == 2;
  assert OverdueIds(r,date) == [];
  assert Tenths(CountStatus(r,"delivered"),|r|) == 1000;
  assert Overall(Tenths(CountStatus(r,"delivered"),|r|),|OverdueIds(r,date)|) == "READY";
}

lemma CheckExampleAtRiskPack()
{
  ExampleAtRiskPack();
}
lemma CheckExampleReadyPack()
{
  ExampleReadyPack();
}
