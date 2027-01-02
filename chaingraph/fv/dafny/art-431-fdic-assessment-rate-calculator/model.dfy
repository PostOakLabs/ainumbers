datatype Cast = F(v:real) | NonFinite | BadNumeric
datatype J = Missing | Null | B(b:bool) | N(n:real) | NF(tag:int) | S(s:string,c:Cast) | A(xs:seq<J>,ac:Cast) | O(fs:map<string,J>,oc:Cast)
function Txt(s:string):J { S(s,NonFinite) }
function Obj(m:map<string,J>):J { O(m,NonFinite) }
function Get(j:J,k:string):J { if j.O? && k in j.fs then j.fs[k] else Missing }
function Seq(j:J):seq<J> { if j.A? then j.xs else [] }
function Truth(j:J):bool { match j case Missing => false case Null => false case B(b) => b case N(n) => n!=0.0 case NF(t) => t!=0 case S(s,_) => |s|!=0 case _ => true }
function ReadNum(j:J):Cast { match j case Missing => NonFinite case Null => F(0.0) case B(b) => F(if b then 1.0 else 0.0) case N(n) => F(n) case NF(_) => NonFinite case S(_,c) => c case A(_,c) => c case O(_,c) => c }
function Num(j:J,d:real):real { var c := ReadNum(j); if c.F? then c.v else d }
function Max0(x:real):real { if x<0.0 then 0.0 else x }
function R2(x:real):real { ((100.0*x+0.5).Floor as real)/100.0 }
const MaxSafe := 9007199254740991.0
function Bounded(x:real):bool { -MaxSafe <= x <= MaxSafe }
datatype Result = Outside | Throw(message:string) | Inside(payload:J,flags:seq<string>)
const Banner := "A pending FDIC assessments rulemaking (NPR, June 2026) may revise this rate schedule -- verify the current published schedule at fdic.gov before relying on this output for any live filing decision."
const Note := "Base rate = lookup of the supplied composite CAMELS + financial-ratio score against a caller-supplied rate-bracket schedule (policy input, not hardcoded), then adjusted for unsecured debt and brokered deposits and floored/capped to the caller-supplied statutory range. Does NOT compute the composite score itself and is NOT a filing-ready assessment invoice."
const Err := "Cannot convert object to primitive value"
function Min(x:real,y:real):real { if x<y then x else y }
function Max(x:real,y:real):real { if x>y then x else y }
function NumOpt(j:J):J { var c:=ReadNum(j); if c.F? then N(c.v) else Null }
function Display(j:J):J { if j.N? then N(R2(j.n)) else Null }
function Operand(r:J,k:string):J { if Truth(r) then Get(r,k) else r }
function Cap(p:J):J { NumOpt(Get(p,"rate_cap_bp")) }
function Floor(p:J):real { Num(Get(p,"rate_floor_bp"),0.0) }
function Score(p:J):real { Min(100.0,Max0(Num(Get(p,"total_score"),0.0))) }
function Assess(p:J):real { Max0(Num(Get(p,"assessment_base_musd"),0.0)) }
function U(p:J):real { Num(Get(p,"unsecured_debt_adjustment_bp"),0.0) }
function Bkr(p:J):real { Num(Get(p,"brokered_deposit_adjustment_bp"),0.0) }
function Br(p:J):seq<J> { Seq(Get(p,"rate_brackets")) }
function Rate(r:J):J { NumOpt(Operand(r,"base_rate_bp")) }
function Key(r:J):J { if Truth(r) && Get(r,"max_score").Null? then Null else NumOpt(Operand(r,"max_score")) }
function Fits(k:J,x:real):bool { !k.N? || x<=k.n }
function LT(a:J,b:J):bool { a.N? && (!b.N? || a.n<b.n) }
function LE(a:J,b:J):bool { !b.N? || (a.N? && a.n<=b.n) }
datatype Candidate = Absent | Pick(key:J,rate:J)
function Advance(w:Candidate,r:J,x:real):Candidate {
  var v:=Rate(r); var k:=Key(r);
  if !v.N? then w else if w.Absent? then Pick(k,v) else
  if Fits(k,x) then (if !Fits(w.key,x) || LT(k,w.key) then Pick(k,v) else w)
  else (if !Fits(w.key,x) && LE(w.key,k) then Pick(k,v) else w)
}
opaque function Best(s:seq<J>,x:real):Candidate decreases |s| { if |s|==0 then Absent else Advance(Best(s[..|s|-1],x),s[|s|-1],x) }
method Select(s:seq<J>,x:real) returns (w:Candidate)
  ensures w==Best(s,x)
{
  reveal Best(); w:=Absent;
  for i:=0 to |s|
    invariant w==Best(s[..i],x)
  {
    assert s[..i+1][..i]==s[..i];
    var r:=s[i]; var v:=Rate(r); var k:=Key(r);
    if v.N? {
      if w.Absent? { w:=Pick(k,v); }
      else if Fits(w.key,x) {
        if Fits(k,x) && LT(k,w.key) { w:=Pick(k,v); }
      } else if Fits(k,x) || LE(w.key,k) { w:=Pick(k,v); }
    }
  }
  assert s[..|s|]==s;
}
function Base(c:Candidate):J { if c.Pick? then c.rate else Null }
function Pre(p:J,b:J):J { if b.N? then N(b.n+U(p)+Bkr(p)) else Null }
function Clamped(p:J,pre:J):J { var c:=Cap(p); if !pre.N? then Null else N(if c.N? then Min(c.n,Max(Floor(p),pre.n)) else Max(Floor(p),pre.n)) }
function Quarterly(p:J,rate:J):J { if rate.N? then N(R2(Assess(p)*rate.n/40000.0)) else Null }
function Version(p:J):J { var v:=Get(p,"rate_schedule_version"); if v.S? && |v.s|>0 then Txt(v.s) else Null }
opaque function Bad(p:J):bool { (exists k | k in {"total_score","assessment_base_musd","unsecured_debt_adjustment_bp","brokered_deposit_adjustment_bp","rate_floor_bp","rate_cap_bp"} :: ReadNum(Get(p,k)).BadNumeric?) || (exists i | 0<=i<|Br(p)| :: ReadNum(Operand(Br(p)[i],"base_rate_bp")).BadNumeric? || ReadNum(Operand(Br(p)[i],"max_score")).BadNumeric?) }
function Bnd(j:J):bool { !j.N? || Bounded(j.n) }
opaque function Over(p:J,b:J,r:J):bool { !Bounded(Assess(p)) || !Bounded(U(p)) || !Bounded(Bkr(p)) || !Bounded(Floor(p)) || !Bnd(Cap(p)) || !Bnd(b) || !Bnd(Pre(p,b)) || !Bnd(r) || !Bnd(Quarterly(p,r)) }
function XR(p:J):J { Base(Best(Br(p),Score(p))) }
function PR(p:J):J { Pre(p,XR(p)) }
function TR(p:J):J { Clamped(p,PR(p)) }
function Flags(b:J,c:bool):seq<string> { [if b.N? then "FDIC_ASSESSMENT_RATE_COMPUTED" else "FDIC_RATE_SCHEDULE_MISSING_OR_EMPTY"] + (if c then ["FDIC_ASSESSMENT_RATE_FLOOR_OR_CAP_APPLIED"] else []) }
method TwinCompute(p:J) returns (o:Result)
  ensures o.Throw? == Bad(p)
  ensures o.Throw? ==> o.message==Err
  ensures o.Outside? == (!Bad(p) && Over(p,XR(p),TR(p)))
  ensures o.Inside? ==> Get(o.payload,"rate_schedule_version")==Version(p)
  ensures o.Inside? ==> Get(o.payload,"total_score")==N(R2(Score(p)))
  ensures o.Inside? ==> Get(o.payload,"base_rate_bp")==Display(XR(p))
  ensures o.Inside? ==> Get(o.payload,"unsecured_debt_adjustment_bp")==N(R2(U(p)))
  ensures o.Inside? ==> Get(o.payload,"brokered_deposit_adjustment_bp")==N(R2(Bkr(p)))
  ensures o.Inside? ==> Get(o.payload,"total_rate_bp")==Display(TR(p))
  ensures o.Inside? ==> Get(o.payload,"rate_floor_bp")==N(R2(Floor(p)))
  ensures o.Inside? ==> Get(o.payload,"rate_cap_bp")==Display(Cap(p))
  ensures o.Inside? ==> Get(o.payload,"rate_floor_or_cap_applied")==B(TR(p)!=PR(p))
  ensures o.Inside? ==> Get(o.payload,"assessment_base_musd")==N(R2(Assess(p)))
  ensures o.Inside? ==> Get(o.payload,"estimated_quarterly_assessment_musd")==Quarterly(p,TR(p))
  ensures o.Inside? ==> Get(o.payload,"npr_banner")==Txt(Banner)
  ensures o.Inside? ==> Get(o.payload,"note")==Txt(Note)
  ensures o.Inside? ==> o.flags==Flags(XR(p),TR(p)!=PR(p))
{
  if Bad(p) { o:=Throw(Err); return; }
  var w:=Select(Br(p),Score(p));
  var base:=Base(w);
  var pre:=if base.N? then N(base.n+U(p)+Bkr(p)) else Null;
  var cap:=Cap(p);
  var total:=if pre.N? then N(if cap.N? then Min(cap.n,Max(Floor(p),pre.n)) else Max(Floor(p),pre.n)) else Null;
  if Over(p,base,total) { o:=Outside; return; }
  var changed:=total!=pre;
  var q:=Quarterly(p,total);
  assert total==TR(p);
  o:=Inside(Obj(map[
    "rate_schedule_version":=Version(p),"total_score":=N(R2(Score(p))),"base_rate_bp":=Display(base),
    "unsecured_debt_adjustment_bp":=N(R2(U(p))),"brokered_deposit_adjustment_bp":=N(R2(Bkr(p))),"total_rate_bp":=Display(total),
    "rate_floor_bp":=N(R2(Floor(p))),"rate_cap_bp":=Display(cap),"rate_floor_or_cap_applied":=B(changed),
    "assessment_base_musd":=N(R2(Assess(p))),"estimated_quarterly_assessment_musd":=q,"npr_banner":=Txt(Banner),"note":=Txt(Note)
  ]),Flags(base,changed));
}
lemma EqualKeysKeepFirstHit() {
  reveal Best();
  var a:=Obj(map["max_score":=N(20.0),"base_rate_bp":=N(1.0)]);
  var b:=Obj(map["max_score":=N(20.0),"base_rate_bp":=N(2.0)]);
  assert Advance(Pick(Key(a),Rate(a)),b,20.0)==Pick(N(20.0),N(1.0));
}
lemma EqualKeysFallbackUsesLast() {
  reveal Best();
  var a:=Obj(map["max_score":=N(20.0),"base_rate_bp":=N(1.0)]);
  var b:=Obj(map["max_score":=N(20.0),"base_rate_bp":=N(2.0)]);
  assert Advance(Pick(Key(a),Rate(a)),b,20.01)==Pick(N(20.0),N(2.0));
}
lemma CapBelowFloor() ensures Clamped(Obj(map["rate_floor_bp":=N(40.0),"rate_cap_bp":=N(20.0)]),N(30.0))==N(20.0) {}

method TwinComputeFull(p:J) returns (o:Result) { o:=TwinCompute(p); }
method AssertSpec(p:J) {
  var o:=TwinCompute(p);
  assert o.Throw? == Bad(p);
  assert o.Throw? ==> o.message==Err;
  assert o.Outside? == (!Bad(p) && Over(p,XR(p),TR(p)));
  assert o.Inside? ==> Get(o.payload,"rate_schedule_version")==Version(p);
  assert o.Inside? ==> Get(o.payload,"total_score")==N(R2(Score(p)));
  assert o.Inside? ==> Get(o.payload,"base_rate_bp")==Display(XR(p));
  assert o.Inside? ==> Get(o.payload,"unsecured_debt_adjustment_bp")==N(R2(U(p)));
  assert o.Inside? ==> Get(o.payload,"brokered_deposit_adjustment_bp")==N(R2(Bkr(p)));
  assert o.Inside? ==> Get(o.payload,"total_rate_bp")==Display(TR(p));
  assert o.Inside? ==> Get(o.payload,"rate_floor_bp")==N(R2(Floor(p)));
  assert o.Inside? ==> Get(o.payload,"rate_cap_bp")==Display(Cap(p));
  assert o.Inside? ==> Get(o.payload,"rate_floor_or_cap_applied")==B(TR(p)!=PR(p));
  assert o.Inside? ==> Get(o.payload,"assessment_base_musd")==N(R2(Assess(p)));
  assert o.Inside? ==> Get(o.payload,"estimated_quarterly_assessment_musd")==Quarterly(p,TR(p));
  assert o.Inside? ==> Get(o.payload,"npr_banner")==Txt(Banner);
  assert o.Inside? ==> Get(o.payload,"note")==Txt(Note);
  assert o.Inside? ==> o.flags==Flags(XR(p),TR(p)!=PR(p));
}
