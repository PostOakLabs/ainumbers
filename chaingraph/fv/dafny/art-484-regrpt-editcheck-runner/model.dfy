// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
// Output values, converted to JavaScript by the driver.
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }
predicate Truthy(v: Opt) {
  v.Some? && match v.v {
    case JNull => false
    case JBool(b) => b
    case JNum(r, _) => r != 0.0
    case JStr(s) => |s| != 0
    case JArr(_) => true
    case JObj(_) => true
  }
}
// String(x) throws a TypeError for an object with its own "toString" member, also inside an array.
predicate Throws(v: J) {
  match v
  case JObj(o) => Find(o, U("toString")).Some?
  case JArr(a) => exists i | 0 <= i < |a| :: Throws(a[i])
  case _ => false
}
function Join(parts: seq<str>, sep: str): str {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + Join(parts[1..], sep)
}
function ToStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
// String.prototype.trim: white space and line terminators.
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: str): str { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimR(TrimL(s)) }
function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
function MapO<T>(f: T -> O, s: seq<T>): seq<O> { seq(|s|, i requires 0 <= i < |s| => f(s[i])) }

datatype Ops = Ops(fl:real->real, numberText:real->str, fixed6:real->str, json:J->str)
datatype Cond = Cond(ok:bool,holds:bool,desc:str)
datatype Eval = Eval(status:str,computed:Opt,reported:Opt,msg:str,cav:str)
datatype Finding = Finding(id:str,ty:str,schedule:str,severity:str,desc:str,v:Eval)
datatype Output = Outside | Done(version:str,source:str,sup:seq<(str,str)>,stale:seq<str>,findings:seq<Finding>,total:nat,applied:nat,suppressed:nat,pass:nat,fail:nat,staleCount:nat,overall:bool)
function Get(p:J,k:string):Opt { Prop(Some(p),U(k)) }
function GetO(j:Opt,k:string):Opt { Prop(j,U(k)) }
function Str(j:Opt):str { if j.Some? && j.v.JStr? then Trim(j.v.s) else [] }
function S(p:J,k:string):str { Str(Get(p,k)) }
function Arr(j:Opt):seq<J> { if j.Some? && j.v.JArr? then j.v.a else [] }
function Default(s:str,d:string):str { if |s|==0 then U(d) else s }
function Abs(r:real):real { if r<0.0 then -r else r }
function Cell(a:seq<J>,ref:str):Opt {
 if |a|==0 || |ref|==0 then None else if S(a[|a|-1],"cell_ref")==ref then Some(a[|a|-1]) else Cell(a[..|a|-1],ref)
}
function Val(a:seq<J>,ref:str):Opt { GetO(Cell(a,ref),"value") }
predicate Empty(v:Opt) { v.None? || v.v.JNull? || (v.v.JStr? && |Trim(v.v.s)|==0) }
predicate Numeric(v:Opt) { v.Some? && v.v.JNum? }
function N(v:Opt):real { if Numeric(v) then v.v.r else 0.0 }
function NumberOut(x:real,m:Ops):Opt { Some(JNum(x,m.numberText(x))) }
function Fmt(x:Opt,m:Ops):str {
 if x.None? then U("absent") else if x.v.JStr? then [34]+x.v.s+[34] else if x.v.JArr? || x.v.JObj? then m.json(x.v) else ToStr(x.v)
}
function ListFmt(a:seq<J>,m:Ops):str { Join(seq(|a|,i requires 0<=i<|a| => Fmt(Some(a[i]),m)),U(", ")) }
predicate Same(a:Opt,b:J) {
 a.Some? && match b
 case JNum(r,_) => a.v.JNum? && a.v.r==r
 case JStr(s) => a.v.JStr? && Trim(a.v.s)==Trim(s)
 case JBool(x) => a.v.JBool? && a.v.b==x
 case JNull => a.v.JNull?
 case _ => false
}
predicate Has(a:seq<J>,v:Opt) { exists i | 0<=i<|a| :: Same(v,a[i]) }
function Bad(desc:str):Cond { Cond(false,false,desc) }
function Good(holds:bool,desc:str):Cond { Cond(true,holds,desc) }
function Leaf(p:J,c:seq<J>,m:Ops):Cond {
 var ref:=S(p,"ref"); var op:=S(p,"op"); var v:=Val(c,ref); var pr:=Cell(c,ref).Some?; var rhs:=Get(p,"value");
 if |ref|==0 then Bad(U("predicate is missing \"ref\""))
 else if op==U("present") then Good(pr,ref+U(" is present"))
 else if op==U("absent") then Good(!pr,ref+U(" is absent"))
 else if op==U("non_empty") then Good(pr && !Empty(v),ref+U(" is present and non-empty"))
 else if op==U("empty") then Good(!pr || Empty(v),ref+U(" is absent or empty"))
 else
 var prefix:=U("predicate on ")+ref+U(" with op \"")+op+[34];
 if op==U("equals") || op==U("not_equals") then
  if rhs.None? then Bad(prefix+U(" is missing \"value\"")) else
  var hit:=pr && Same(v,rhs.v); var eq:=op==U("equals"); Good(hit==eq,ref+(if eq then U(" == ") else U(" != "))+Fmt(rhs,m))
 else if op==U("in") || op==U("not_in") then
  var vs:=Arr(Get(p,"values")); var inc:=op==U("in");
  if |vs|==0 then Bad(prefix+U(" has no \"values\"")) else Good((pr && Has(vs,v))==inc,ref+(if inc then U(" in [") else U(" not in ["))+ListFmt(vs,m)+[93])
 else if op==U("gt") || op==U("gte") || op==U("lt") || op==U("lte") then
  if !Numeric(rhs) then Bad(prefix+U(" has a non-finite \"value\"")) else
  var a:=N(v); var b:=N(rhs);
  var h:=if op==U("gt") then a>b else if op==U("gte") then a>=b else if op==U("lt") then a<b else a<=b;
  var sym:=if op==U("gt") then U(" > ") else if op==U("gte") then U(" >= ") else if op==U("lt") then U(" < ") else U(" <= ");
  Good(Numeric(v) && h,ref+sym+Fmt(rhs,m))
 else Bad(U("unknown predicate op \"")+op+[34])
}
function Group(a:seq<J>,c:seq<J>,d:nat,m:Ops,all:bool,acc:bool,parts:seq<str>):Cond decreases d,1,|a| {
 if |a|==0 then Good(acc,(if all then U("all of (") else U("any of ("))+Join(parts,U("; "))+[41]) else
 var sub:=When(Some(a[0]),c,d,m);
 if !sub.ok then sub else Group(a[1..],c,d,m,all,if all then acc && sub.holds else acc || sub.holds,parts+[sub.desc])
}
function When(j:Opt,c:seq<J>,d:nat,m:Ops):Cond decreases d,0,0 {
 if d==0 then Bad(U("predicate nests deeper than 8")) else if j.None? || !j.v.JObj? then Bad(U("predicate is not an object")) else
 var p:=j.v; var a:=Get(p,"all_of"); var b:=Get(p,"any_of"); var n:=Get(p,"not");
 if a.Some? && a.v.JArr? then if |a.v.a|==0 then Bad(U("all_of is empty")) else Group(a.v.a,c,d-1,m,true,true,[])
 else if b.Some? && b.v.JArr? then if |b.v.a|==0 then Bad(U("any_of is empty")) else Group(b.v.a,c,d-1,m,false,false,[])
 else if n.Some? then var sub:=When(n,c,d-1,m); if !sub.ok then sub else Good(!sub.holds,U("not (")+sub.desc+[41])
 else Leaf(p,c,m)
}
function Result(pass:bool,x:Opt,y:Opt,msg:str,cav:str):Eval { Eval(if pass then U("pass") else U("fail"),x,y,msg,cav) }
function Plain(pass:bool,msg:str):Eval { Result(pass,None,None,msg,[]) }
function Missing(ref:str):str { U("Missing cell reference in report instance: ")+ref+[46] }
function Mal(cav:str,msg:str):Eval { Result(false,None,None,U("Rule cannot be evaluated: ")+msg+[46],cav) }
function CondEval(r:J,c:seq<J>,m:Ops,kind:nat):Eval {
 var ref:=S(r,"ref"); var cav:=if kind==1 then U("completeness") else U("validity"); var v:=Val(c,ref);
 var key:=if kind==0 then "allowed_values" else "forbidden_values";
 var xs:=Arr(Get(r,key)); var w:=Get(r,"when");
 if |ref|==0 then Mal(cav,U("rule is missing \"ref\""))
 else if kind!=1 && |xs|==0 then Mal(cav,U("rule on ")+ref+U(" declares no \"")+U(key)+[34]) else
 var t:=if w.None? || w.v.JNull? then (if kind==0 then Good(true,U("unconditional")) else Bad(U("rule declares no \"when\" predicate"))) else When(w,c,9,m);
 if !t.ok then Mal(cav,t.desc)
 else if !t.holds then Result(true,None,v,U("Not applicable: condition (")+t.desc+U(") does not hold for this row."),cav)
 else if kind==0 then
  if !Cell(c,ref).Some? then Result(false,None,None,Missing(ref),cav) else
  var hit:=Has(xs,v); Result(hit,None,v,ref+U(" (")+Fmt(v,m)+(if hit then U(") is a member of the permitted values [") else U(") is not a member of the permitted values ["))+ListFmt(xs,m)+U("]."),cav)
 else if kind==1 then
  var prefix:=ref+U(" is required when ")+t.desc;
  if !Cell(c,ref).Some? then Result(false,None,None,prefix+U(", and is not present in the report instance."),cav)
  else Result(!Empty(v),None,v,prefix+(if Empty(v) then U(", and is present but empty/null.") else U(", and is present and non-empty.")),cav)
 else
  if !Cell(c,ref).Some? || Empty(v) then Result(true,None,v,ref+U(" reports no value when ")+t.desc+U(", so no prohibited value is present."),cav)
  else var hit:=Has(xs,v); Result(!hit,None,v,ref+U(" (")+Fmt(v,m)+(if hit then U(") is prohibited when ")+t.desc+U("; prohibited values are [") else U(") is not among the values prohibited when ")+t.desc+U(" ["))+ListFmt(xs,m)+U("]."),cav)
}
function NumFmt(x:real,m:Ops):str { m.numberText(x) }
function KeepRefs(a:seq<J>):seq<str> {
 if |a|==0 then [] else var s:=Str(Some(a[0])); (if |s|>0 then [s] else [])+KeepRefs(a[1..])
}
function MissingRefs(a:seq<str>,c:seq<J>):seq<str> {
 if |a|==0 then [] else (if Cell(c,a[0]).None? then [a[0]] else [])+MissingRefs(a[1..],c)
}
function Sum(a:seq<str>,c:seq<J>,x:real,m:Ops):(real,seq<str>) {
 if |a|==0 then (x,[]) else var v:=Val(c,a[0]);
 if !Numeric(v) then (0.0,[a[0]]) else Sum(a[1..],c,m.fl(x+N(v)),m)
}
function Arithmetic(r:J,c:seq<J>,m:Ops,tie:bool):Eval {
 var ar:=S(r,"ref_a"); var br:=S(r,"ref_b"); var dest:=S(r,"target_ref"); var refs:=KeepRefs(Arr(Get(r,"component_refs")));
 var tol:=Abs(N(Get(r,"tolerance"))); var t:=NumFmt(tol,m);
 var miss:=MissingRefs(if tie then [ar,br] else refs+[dest],c);
 if |miss|>0 then Plain(false,U("Missing cell reference(s) in report instance: ")+Join(miss,U(", "))+[46])
 else if tie then
   var a:=Val(c,ar); var b:=Val(c,br);
   if !Numeric(a) || !Numeric(b) then Plain(false,ar+U(" and/or ")+br+U(" is not a finite numeric value.")) else
   var diff:=Abs(m.fl(N(a)-N(b))); var h:=diff<=tol;
   var pre:=ar+U(" (")+Fmt(a,m)+[41]; var suf:=br+U(" (")+Fmt(b,m)+[41];
   Result(h,a,b,pre+(if h then U(" ties out to ") else U(" disagrees with "))+suf+(if h then U(" within tolerance ")+t+[46] else U("; difference ")+m.fixed6(diff)+U(" exceeds tolerance ")+t+[46]),[])
 else
   var (sum,bad):=Sum(refs,c,0.0,m); var rep:=Val(c,dest); var x:=NumberOut(sum,m);
   if |bad|>0 then Plain(false,U("Component ")+bad[0]+U(" is not a finite numeric value."))
   else if !Numeric(rep) then Result(false,x,None,U("Target ")+dest+U(" is not a finite numeric value."),[]) else
   var diff:=Abs(m.fl(sum-N(rep))); var h:=diff<=tol; var pre:=U("Sum of ")+Join(refs,U(" + "));
   Result(h,x,rep,pre+(if h then U(" agrees with ")+dest+U(" within tolerance ")+t+[46] else U(" = ")+NumFmt(sum,m)+U(" disagrees with reported ")+dest+U(" = ")+Fmt(rep,m)+U(" (difference ")+m.fixed6(diff)+U(" exceeds tolerance ")+t+U(").")),[])
}
function RangeText(v:Opt,d:string):str { if v.None? || v.v.JNull? then U(d) else ToStr(v.v) }
function Sign(r:J,c:seq<J>,m:Ops):Eval {
 var ref:=S(r,"ref"); var v:=Val(c,ref); var d:=S(r,"domain"); var x:=N(v);
 if Cell(c,ref).None? then Plain(false,Missing(ref))
 else if !Numeric(v) then Result(false,None,v,ref+U(" is not a finite numeric value."),[]) else
 var lo:=Get(r,"min"); var hi:=Get(r,"max");
 var (h,e):= if d==U("non_negative") then (x>=0.0,U(">= 0")) else if d==U("non_positive") then (x<=0.0,U("<= 0")) else if d==U("positive") then (x>0.0,U("> 0")) else if d==U("range") then ((!Numeric(lo) || x>=N(lo)) && (!Numeric(hi) || x<=N(hi)),U("in [")+RangeText(lo,"-inf")+U(", ")+RangeText(hi,"+inf")+[93]) else (false,[]);
 Result(h,v,v,if |e|==0 then U("Unknown domain \"")+d+U("\" for rule.") else ref+U(" (")+Fmt(v,m)+(if h then U(") satisfies domain ") else U(") violates domain "))+e+[46],[])
}
function Evaluate(r:J,c:seq<J>,m:Ops,ty:str):Eval {
 if ty==U("arithmetic_identity") then Arithmetic(r,c,m,false) else if ty==U("cross_schedule_tie_out") then Arithmetic(r,c,m,true)
 else if ty==U("sign_domain") then Sign(r,c,m)
 else if ty==U("mandatory_field") then
   var ref:=S(r,"ref"); var v:=Val(c,ref);
   if Cell(c,ref).None? then Plain(false,ref+U(" is not present in the report instance.")) else Result(!Empty(v),None,v,ref+(if Empty(v) then U(" is present but empty/null.") else U(" is present and non-empty.")),[])
 else if ty==U("enum_membership") then CondEval(r,c,m,0)
 else if ty==U("conditional_required") then CondEval(r,c,m,1)
 else if ty==U("conditional_prohibited") then CondEval(r,c,m,2)
 else Plain(false,U("Unknown rule type \"")+ty+U("\" \U{2014} cannot evaluate."))
}
function Put(a:seq<(str,str)>,id:str,reason:str):seq<(str,str)> {
 if |a|==0 then [(id,reason)] else if a[0].0==id then [(id,reason)]+a[1..] else [a[0]]+Put(a[1..],id,reason)
}
function Supp(a:seq<J>,out:seq<(str,str)>):seq<(str,str)> {
 if |a|==0 then out else var id:=S(a[0],"edit_id"); Supp(a[1..],if |id|>0 then Put(out,id,Default(S(a[0],"reason"),"No reason given.")) else out)
}
function SuppReason(a:seq<(str,str)>,id:str):str { if |a|==0 then [] else if a[0].0==id then a[0].1 else SuppReason(a[1..],id) }
function One(r:J,c:seq<J>,sp:seq<(str,str)>,m:Ops):Finding {
 var id:=S(r,"edit_id"); var ty:=S(r,"type"); var why:=SuppReason(sp,id);
 var v:=if |why|>0 then Eval(U("suppressed"),None,None,U("Suppressed: ")+why,[]) else Evaluate(r,c,m,ty);
 Finding(id,ty,S(r,"schedule"),Default(S(r,"severity"),"error"),S(r,"description"),v)
}
function Findings(rs:seq<J>,c:seq<J>,sp:seq<(str,str)>,m:Ops):seq<Finding> {
 if |rs|==0 then [] else (if |S(rs[0],"edit_id")|>0 then [One(rs[0],c,sp,m)] else [])+Findings(rs[1..],c,sp,m)
}
function Cnt(a:seq<Finding>,s:string):nat { if |a|==0 then 0 else (if a[0].v.status==U(s) then 1 else 0)+Cnt(a[1..],s) }
function Stale(a:seq<(str,str)>,f:seq<Finding>):seq<str> {
 if |a|==0 then [] else (if exists i | 0<=i<|f| :: f[i].id==a[0].0 then [] else [a[0].0])+Stale(a[1..],f)
}
function Rules(p:J):seq<J> { Arr(GetO(Get(p,"rule_set"),"rules")) }
function Sup(p:J):seq<(str,str)> { Supp(Arr(Get(p,"suppressions")),[]) }
const Inherited:seq<string> := ["constructor","__proto__","toString","toLocaleString","valueOf","hasOwnProperty","isPrototypeOf","propertyIsEnumerable","__defineGetter__","__defineSetter__","__lookupGetter__","__lookupSetter__"]
predicate Unhandled(p:J) {
 exists i | 0<=i<|Rules(p)| :: var r:=Rules(p)[i]; var id:=S(r,"edit_id");
 |id|>0 && |SuppReason(Sup(p),id)|==0 && (exists k | 0<=k<|Inherited| :: S(r,"type")==U(Inherited[k]))
}
method TwinCompute(p:J,m:Ops) returns (o:Output)
  ensures o.Outside? <==> Unhandled(p)
  ensures o.Done? ==> o.version==Str(GetO(Get(p,"rule_set"),"version"))
  ensures o.Done? ==> o.source==Str(GetO(Get(p,"rule_set"),"source"))
  ensures o.Done? ==> o.sup==Sup(p)
  ensures o.Done? ==> o.stale==Stale(o.sup,o.findings)
  ensures o.Done? ==> o.total==|Rules(p)|
  ensures o.Done? ==> o.applied==o.pass+o.fail
  ensures o.Done? ==> o.suppressed==Cnt(o.findings,"suppressed")
  ensures o.Done? ==> o.pass==Cnt(o.findings,"pass")
  ensures o.Done? ==> o.fail==Cnt(o.findings,"fail")
  ensures o.Done? ==> o.staleCount==|o.stale|
  ensures o.Done? ==> (o.overall <==> o.fail==0)
{
 hide Findings,Rules,Sup,Stale,Cnt,Unhandled;
 if Unhandled(p) { return Outside; }
 var sp:=Sup(p); var rs:=Rules(p); var cells:=Arr(GetO(Get(p,"report_instance"),"cells"));
 var f:=Findings(rs,cells,sp,m); var s:=Stale(sp,f); var y:=Cnt(f,"pass"); var n:=Cnt(f,"fail");
 return Done(Str(GetO(Get(p,"rule_set"),"version")),Str(GetO(Get(p,"rule_set"),"source")),sp,s,f,|rs|,y+n,Cnt(f,"suppressed"),y,n,|s|,n==0);
}
method AssertSpec(p:J,m:Ops) {
 hide *;
 var o := TwinCompute(p,m);
  assert o.Outside? <==> Unhandled(p);
  assert o.Done? ==> o.version==Str(GetO(Get(p,"rule_set"),"version"));
  assert o.Done? ==> o.source==Str(GetO(Get(p,"rule_set"),"source"));
  assert o.Done? ==> o.sup==Sup(p);
  assert o.Done? ==> o.stale==Stale(o.sup,o.findings);
  assert o.Done? ==> o.total==|Rules(p)|;
  assert o.Done? ==> o.applied==o.pass+o.fail;
  assert o.Done? ==> o.suppressed==Cnt(o.findings,"suppressed");
  assert o.Done? ==> o.pass==Cnt(o.findings,"pass");
  assert o.Done? ==> o.fail==Cnt(o.findings,"fail");
  assert o.Done? ==> o.staleCount==|o.stale|;
  assert o.Done? ==> (o.overall <==> o.fail==0);
}
lemma NullAndMissingAreEmpty() ensures Empty(None) && Empty(Some(JNull)) {}
lemma NumberAndTextAreDistinct() ensures !Same(Some(JNum(3.0,[51])),JStr([51])) {}
function Note():str { U("Evaluates a caller-supplied published edit-check rule set (FFIEC validity/quality edits or EBA ITS validation rules) against a caller-supplied report instance. The kernel is the evaluator; it carries no rule content of its own. Findings are keyed by the published edit id for round-trip into the issuer's own vocabulary.") }
