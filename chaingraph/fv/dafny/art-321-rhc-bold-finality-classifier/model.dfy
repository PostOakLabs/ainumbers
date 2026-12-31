datatype J = Missing | Null | B(b:bool) | N(n:real) | NF(tag:int) | S(s:string) | A(xs:seq<J>) | O(fs:map<string,J>)
const Max := 9007199254740991.0
function G(j:J,k:string):J { if j.O? && k in j.fs then j.fs[k] else Missing }
function Num(x:J):real { if x.N? then x.n else 0.0 }
function Str(x:J):string { if x.S? then x.s else "" }
function Arr(x:J):seq<J> { if x.A? then x.xs else [] }
function OrNull(x:J):J { if x.Missing? then Null else x }
function Abs(x:real):real { if x<0.0 then -x else x }
function BelowBound(x:real):bool { -Max<=x<=Max }
function IntegerSafe(x:real):bool { x!=x.Floor as real || BelowBound(x) }
opaque function Safe(j:J):bool {
  match j
    case N(n) => IntegerSafe(n)
    case A(xs) => forall i | 0<=i<|xs| :: Safe(xs[i])
    case O(fs) => forall k | k in fs :: Safe(fs[k])
    case _ => true
}
function Truth(j:J):bool {
  match j
    case Missing => false
    case Null => false
    case B(b) => b
    case N(n) => n!=0.0
    case NF(t) => t!=0
    case S(s) => |s|!=0
    case _ => true
}
function Round(x:real,k:real):real requires k>0.0 { ((x*k+0.5).Floor as real)/k }
datatype Input = Input(p:J,wNumber:J,wString:bool,wText:string,tsText:string,claimKey:string,wBad:bool,cBad:bool)
datatype Result = Outside | Throw(message:string) | Inside(payload:J,flags:seq<string>)
function Valid(a:Input):bool { G(a.p,"current_time").N? && (G(a.p,"l2_inclusion_timestamp").N? || G(a.p,"l2_inclusion_timestamp").NF?) }
function Posted(a:Input):bool { G(a.p,"batch_posted_to_l1")==B(true) }
function Asserted(a:Input):bool { G(a.p,"assertion_created")==B(true) }
function Ts(a:Input):J { G(a.p,"assertion_created_timestamp") }
function Timed(a:Input):bool { Posted(a) && Asserted(a) && (Ts(a).N? || Ts(a).NF?) }
function W(a:Input):J { var x:=G(a.p,"challenge_window_seconds"); if x.Missing? then N(604800.0) else x }
function WC(a:Input):J { if G(a.p,"challenge_window_seconds").Missing? then N(604800.0) else a.wNumber }
function Older(a:Input):bool {
  var t:=Ts(a); var w:=WC(a); var c:=Num(G(a.p,"current_time"));
  if t.N? then if w.N? then c-t.n>=w.n else w.NF? && w.tag<0
  else t.NF? && t.tag!=0 && (if t.tag<0 then w.N? || (w.NF? && w.tag!=0) else w.NF? && w.tag<0)
}
function Class(a:Input):string { if !Posted(a) then "soft" else if !Asserted(a) then "posted" else if Older(a) then "final" else "challengeable" }
function Earliest(a:Input):J {
  if !Timed(a) then Null else if a.wString then S(a.tsText+a.wText)
  else if Ts(a).N? && WC(a).N? then N(Num(Ts(a))+Num(WC(a))) else Null
}
function Rank(c:string):int { if c=="soft" then 0 else if c=="posted" then 1 else if c=="challengeable" then 2 else if c=="final" then 3 else -1 }
function Inherited(c:string):bool { c in {"constructor","__defineGetter__","__defineSetter__","hasOwnProperty","__lookupGetter__","__lookupSetter__","isPrototypeOf","propertyIsEnumerable","toLocaleString","toString","valueOf","__proto__"} }
function CV(a:Input,c:string):string {
  var q:=G(a.p,"finality_claim");
  if !Truth(q) || (Rank(a.claimKey)<0 && !Inherited(a.claimKey)) then "UNVERIFIABLE"
  else if q==S(c) then "SUPPORTED" else if Rank(a.claimKey)>Rank(c) then "OVERSTATED" else "UNDERSTATED"
}
function IsOutside(a:Input):bool {
  !Safe(a.p) || (Valid(a) && Timed(a) && !a.wBad && ((Earliest(a).N? && !BelowBound(Earliest(a).n)) || (Ts(a).N? && WC(a).N? && !BelowBound(Num(G(a.p,"current_time"))-Num(Ts(a))))))
}
const Bad:=O(map["verdict":=S("INVALID_INPUT"),"finality_class":=S("unknown"),"earliest_final_at":=Null,"claim_verdict":=S("UNVERIFIABLE")])
method TwinCompute(a: Input) returns (o: Result)
  ensures o.Outside? == (!Safe(a.p) || (Valid(a) && Timed(a) && !a.wBad && ((Earliest(a).N? && !BelowBound(Earliest(a).n)) || (Ts(a).N? && WC(a).N? && !BelowBound(Num(G(a.p,"current_time"))-Num(Ts(a)))))))
  ensures o.Throw? == (!IsOutside(a) && (a.p.Missing? || a.p.Null? || (Valid(a) && ((Timed(a) && a.wBad) || (Truth(G(a.p,"finality_claim")) && a.cBad)))))
  ensures o.Throw? ==> o.message == (if a.p.Missing? then "Cannot destructure property 'l2_inclusion_timestamp' of 'pp' as it is undefined." else if a.p.Null? then "Cannot destructure property 'l2_inclusion_timestamp' of 'pp' as it is null." else "Cannot convert object to primitive value")
  ensures o.Inside? && !Valid(a) ==> o.payload == Bad
  ensures o.Inside? && !Valid(a) ==> o.flags == ["RHC_FINALITY_INPUT_INVALID"]
  ensures o.Inside? && Valid(a) ==> o.payload == O(map["verdict":=S(if CV(a,Class(a))=="OVERSTATED" then "FALSE_FINALITY_CLAIM" else "CLASSIFIED"),"finality_class":=S(Class(a)),"earliest_final_at":=Earliest(a),"finality_claim":=OrNull(G(a.p,"finality_claim")),"claim_verdict":=S(CV(a,Class(a))),"challenge_window_seconds":=W(a)])
  ensures o.Inside? && Valid(a) ==> o.flags == [if CV(a,Class(a))=="OVERSTATED" then "RHC_FALSE_FINALITY_CLAIM" else "RHC_FINALITY_CLASSIFIED"]
{
  o := if IsOutside(a) then Outside
    else if a.p.Missing? then Throw("Cannot destructure property 'l2_inclusion_timestamp' of 'pp' as it is undefined.")
    else if a.p.Null? then Throw("Cannot destructure property 'l2_inclusion_timestamp' of 'pp' as it is null.")
    else if !Valid(a) then Inside(Bad,["RHC_FINALITY_INPUT_INVALID"])
    else if (Timed(a) && a.wBad) || (Truth(G(a.p,"finality_claim")) && a.cBad) then Throw("Cannot convert object to primitive value")
    else
      var c:=Class(a); var cv:=CV(a,c);
      var v:=if cv=="OVERSTATED" then "FALSE_FINALITY_CLAIM" else "CLASSIFIED";
      Inside(O(map["verdict":=S(v),"finality_class":=S(c),"earliest_final_at":=Earliest(a),"finality_claim":=OrNull(G(a.p,"finality_claim")),"claim_verdict":=S(cv),"challenge_window_seconds":=W(a)]),[if cv=="OVERSTATED" then "RHC_FALSE_FINALITY_CLAIM" else "RHC_FINALITY_CLASSIFIED"]);
}
method TwinComputeFull(a: Input) returns (o: Result)
{
  o := TwinCompute(a);
}
method AssertSpec(a: Input)
{
  hide *;
  var o := TwinCompute(a);
  assert o.Outside? == (!Safe(a.p) || (Valid(a) && Timed(a) && !a.wBad && ((Earliest(a).N? && !BelowBound(Earliest(a).n)) || (Ts(a).N? && WC(a).N? && !BelowBound(Num(G(a.p,"current_time"))-Num(Ts(a)))))));
  assert o.Throw? == (!IsOutside(a) && (a.p.Missing? || a.p.Null? || (Valid(a) && ((Timed(a) && a.wBad) || (Truth(G(a.p,"finality_claim")) && a.cBad)))));
  assert o.Throw? ==> o.message == (if a.p.Missing? then "Cannot destructure property 'l2_inclusion_timestamp' of 'pp' as it is undefined." else if a.p.Null? then "Cannot destructure property 'l2_inclusion_timestamp' of 'pp' as it is null." else "Cannot convert object to primitive value");
  assert o.Inside? && !Valid(a) ==> o.payload == Bad;
  assert o.Inside? && !Valid(a) ==> o.flags == ["RHC_FINALITY_INPUT_INVALID"];
  assert o.Inside? && Valid(a) ==> o.payload == O(map["verdict":=S(if CV(a,Class(a))=="OVERSTATED" then "FALSE_FINALITY_CLAIM" else "CLASSIFIED"),"finality_class":=S(Class(a)),"earliest_final_at":=Earliest(a),"finality_claim":=OrNull(G(a.p,"finality_claim")),"claim_verdict":=S(CV(a,Class(a))),"challenge_window_seconds":=W(a)]);
  assert o.Inside? && Valid(a) ==> o.flags == [if CV(a,Class(a))=="OVERSTATED" then "RHC_FALSE_FINALITY_CLAIM" else "RHC_FINALITY_CLASSIFIED"];
}
lemma ExampleFinalSupported()
{
  var a:=Input(O(map["l2_inclusion_timestamp":=N(100.0),"batch_posted_to_l1":=B(true),"assertion_created":=B(true),"assertion_created_timestamp":=N(1000.0),"current_time":=N(701000.0),"finality_claim":=S("final")]),Missing,false,"","1000","final",false,false);
  assert Valid(a) && Older(a) && Class(a)=="final";
  assert Earliest(a)==N(605800.0) && CV(a,Class(a))=="SUPPORTED";
}
lemma ExampleOverstatement()
{
  var a:=Input(O(map["l2_inclusion_timestamp":=N(100.0),"batch_posted_to_l1":=B(true),"assertion_created":=B(true),"assertion_created_timestamp":=N(1000.0),"current_time":=N(100000.0),"finality_claim":=S("final")]),Missing,false,"","1000","final",false,false);
  assert Valid(a) && !Older(a) && Class(a)=="challengeable";
  assert Earliest(a)==N(605800.0) && CV(a,Class(a))=="OVERSTATED";
}
lemma ExampleAtBoundary()
{
  var a:=Input(O(map["l2_inclusion_timestamp":=N(0.0),"batch_posted_to_l1":=B(true),"assertion_created":=B(true),"assertion_created_timestamp":=N(0.0),"current_time":=N(604800.0)]),Missing,false,"","0","",false,false);
  assert Class(a)=="final";
}
