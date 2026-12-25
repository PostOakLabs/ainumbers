datatype J = Missing | Null | Bool(b:bool) | Num(n:real) | Str(s:string) | Arr(xs:seq<J>) | Obj(fs:map<string,J>)
function SafeNum(x:real):bool { x != x.Floor as real || -9007199254740991.0 <= x <= 9007199254740991.0 }
opaque function Safe(j:J):bool {
  match j
  case Num(n) => SafeNum(n)
  case Arr(xs) => forall i | 0 <= i < |xs| :: Safe(xs[i])
  case Obj(fs) => forall k | k in fs :: Safe(fs[k])
  case _ => true
}
datatype V = V(x0:J,x1:J,x2:J,x3:J,x4:J,x5:J,x6:J,x7:J)
function Get(j:J,k:string):J { if j.Obj? && k in j.fs then j.fs[k] else Missing }
function Fin(j:J):J { if j.Num? then j else Null }
function Pos(j:J):J { if j.Num? && j.n>=0.0 then j else Null }
function Obs(j:J):V { V(Pos(Get(j,"nhce_eligible_count")),Pos(Get(j,"nhce_total_count")),Pos(Get(j,"hce_eligible_count")),Pos(Get(j,"hce_total_count")),Fin(Get(j,"nhce_avg_benefit_pct")),Fin(Get(j,"hce_avg_benefit_pct")),Pos(Get(j,"key_employee_elected_total")),Pos(Get(j,"total_elected_all_participants"))) }
function Absent(v:V):bool { !v.x0.Num? || !v.x1.Num? || !v.x2.Num? || !v.x3.Num? || !v.x4.Num? || !v.x5.Num? || !v.x6.Num? || !v.x7.Num? || v.x1.n==0.0 || v.x3.n==0.0 || v.x7.n==0.0 }
function Div(x:J,y:J):J { if x.Num? && y.Num? && y.n!=0.0 then Num(x.n/y.n) else Null }
function Quot(x:J,y:J):J { if y.Num? && y.n>0.0 then Div(x,y) else Null }
function Test(x:J,t:real,le:bool):J { if x.Num? then Bool(if le then x.n<=t else x.n>=t) else Null }
function Big(x:J):bool { x.Num? && (x.n< -9007199254740991.0 || x.n>9007199254740991.0) }
function Text(x:J,a:string,b:string):string { if x==Bool(true) then a else b }
datatype Output = Outside | Throw(message:string) | Ok(nhce_eligibility_rate:J, hce_eligibility_rate:J, eligibility_ratio:J, eligibility_threshold:real, eligibility_pass:J, nhce_avg_benefit_pct:J, hce_avg_benefit_pct:J, benefits_ratio:J, benefits_threshold:real, benefits_pass:J, concentration_ratio:J, concentration_limit:real, concentration_pass:J, all_tests_pass:J, error:J, compliance_flags:seq<string>)
method TwinCompute(p:J) returns (o: Output)
  ensures o.Outside? == (!Safe(p) || (!(p.Missing? || p.Null?) && (var v:=Obs(p); !Absent(v) && (Big(Div(v.x0,v.x1)) || Big(Div(v.x2,v.x3)) || Big(Quot(Div(v.x0,v.x1),Div(v.x2,v.x3))) || Big(Quot(v.x4,v.x5)) || Big(Div(v.x6,v.x7))))))
  ensures o.Throw? == (Safe(p) && (p.Missing? || p.Null?))
  ensures o.Throw? ==> o.message==(if p.Null? then "Cannot read properties of null (reading 'nhce_eligible_count')" else "Cannot read properties of undefined (reading 'nhce_eligible_count')")
  ensures o.Ok? ==> o.nhce_eligibility_rate==(var v:=Obs(p); if Absent(v) then Null else Div(v.x0,v.x1))
  ensures o.Ok? ==> o.hce_eligibility_rate==(var v:=Obs(p); if Absent(v) then Null else Div(v.x2,v.x3))
  ensures o.Ok? ==> o.eligibility_ratio==(var v:=Obs(p); if Absent(v) then Null else Quot(Div(v.x0,v.x1),Div(v.x2,v.x3)))
  ensures o.Ok? ==> o.eligibility_threshold==0.7
  ensures o.Ok? ==> o.eligibility_pass==(var v:=Obs(p); if Absent(v) then Null else Test(o.eligibility_ratio,0.7,false))
  ensures o.Ok? ==> o.nhce_avg_benefit_pct==(var v:=Obs(p); if Absent(v) then Null else v.x4)
  ensures o.Ok? ==> o.hce_avg_benefit_pct==(var v:=Obs(p); if Absent(v) then Null else v.x5)
  ensures o.Ok? ==> o.benefits_ratio==(var v:=Obs(p); if Absent(v) then Null else Quot(v.x4,v.x5))
  ensures o.Ok? ==> o.benefits_threshold==1.0
  ensures o.Ok? ==> o.benefits_pass==(var v:=Obs(p); if Absent(v) then Null else Test(o.benefits_ratio,1.0,false))
  ensures o.Ok? ==> o.concentration_ratio==(var v:=Obs(p); if Absent(v) then Null else Div(v.x6,v.x7))
  ensures o.Ok? ==> o.concentration_limit==0.25
  ensures o.Ok? ==> o.concentration_pass==(var v:=Obs(p); if Absent(v) then Null else Test(o.concentration_ratio,0.25,true))
  ensures o.Ok? ==> o.all_tests_pass==(var v:=Obs(p); if Absent(v) then Null else Bool(o.eligibility_pass==Bool(true) && o.benefits_pass==Bool(true) && o.concentration_pass==Bool(true)))
  ensures o.Ok? ==> o.error==(var v:=Obs(p); if Absent(v) then Str("missing_required_count_parameter") else Null)
  ensures o.Ok? ==> o.compliance_flags==(var v:=Obs(p); if Absent(v) then ["ACA_S125_NDT_PARAMETER_NOT_SUPPLIED"] else ["ACA_S125_NDT_ASSESSED", Text(o.eligibility_pass,"ACA_S125_ELIGIBILITY_PASS","ACA_S125_ELIGIBILITY_FAIL"),Text(o.benefits_pass,"ACA_S125_BENEFITS_PASS","ACA_S125_BENEFITS_FAIL"),Text(o.concentration_pass,"ACA_S125_CONCENTRATION_PASS","ACA_S125_CONCENTRATION_FAIL")])
{
  o := (
  if !Safe(p) then Outside
  else if (p.Missing? || p.Null?) then Throw(if p.Null? then "Cannot read properties of null (reading 'nhce_eligible_count')" else "Cannot read properties of undefined (reading 'nhce_eligible_count')")
  else
    var v:=Obs(p);
    if Absent(v) then Ok(Null,Null,Null,0.7,Null,Null,Null,Null,1.0,Null,Null,0.25,Null,Null,Str("missing_required_count_parameter"),["ACA_S125_NDT_PARAMETER_NOT_SUPPLIED"])
    else
      var n:=Div(v.x0,v.x1); var h:=Div(v.x2,v.x3); var e:=Quot(n,h); var b:=Quot(v.x4,v.x5); var c:=Div(v.x6,v.x7);
      var ep:=Test(e,0.7,false); var bp:=Test(b,1.0,false); var cp:=Test(c,0.25,true);
      if Big(n) || Big(h) || Big(e) || Big(b) || Big(c) then Outside
      else Ok(n,h,e,0.7,ep,v.x4,v.x5,b,1.0,bp,c,0.25,cp,Bool(ep==Bool(true) && bp==Bool(true) && cp==Bool(true)),Null,["ACA_S125_NDT_ASSESSED", Text(ep,"ACA_S125_ELIGIBILITY_PASS","ACA_S125_ELIGIBILITY_FAIL"),Text(bp,"ACA_S125_BENEFITS_PASS","ACA_S125_BENEFITS_FAIL"),Text(cp,"ACA_S125_CONCENTRATION_PASS","ACA_S125_CONCENTRATION_FAIL")])
  );
}
method TwinComputeFull(p:J) returns (o: Output)
{
  o := TwinCompute(p);
}
method AssertSpec(p:J) {
  var o:=TwinCompute(p);
  assert o.Outside? == (!Safe(p) || (!(p.Missing? || p.Null?) && (var v:=Obs(p); !Absent(v) && (Big(Div(v.x0,v.x1)) || Big(Div(v.x2,v.x3)) || Big(Quot(Div(v.x0,v.x1),Div(v.x2,v.x3))) || Big(Quot(v.x4,v.x5)) || Big(Div(v.x6,v.x7))))));
  assert o.Throw? == (Safe(p) && (p.Missing? || p.Null?));
  assert o.Throw? ==> o.message==(if p.Null? then "Cannot read properties of null (reading 'nhce_eligible_count')" else "Cannot read properties of undefined (reading 'nhce_eligible_count')");
  assert o.Ok? ==> o.nhce_eligibility_rate==(var v:=Obs(p); if Absent(v) then Null else Div(v.x0,v.x1));
  assert o.Ok? ==> o.hce_eligibility_rate==(var v:=Obs(p); if Absent(v) then Null else Div(v.x2,v.x3));
  assert o.Ok? ==> o.eligibility_ratio==(var v:=Obs(p); if Absent(v) then Null else Quot(Div(v.x0,v.x1),Div(v.x2,v.x3)));
  assert o.Ok? ==> o.eligibility_threshold==0.7;
  assert o.Ok? ==> o.eligibility_pass==(var v:=Obs(p); if Absent(v) then Null else Test(o.eligibility_ratio,0.7,false));
  assert o.Ok? ==> o.nhce_avg_benefit_pct==(var v:=Obs(p); if Absent(v) then Null else v.x4);
  assert o.Ok? ==> o.hce_avg_benefit_pct==(var v:=Obs(p); if Absent(v) then Null else v.x5);
  assert o.Ok? ==> o.benefits_ratio==(var v:=Obs(p); if Absent(v) then Null else Quot(v.x4,v.x5));
  assert o.Ok? ==> o.benefits_threshold==1.0;
  assert o.Ok? ==> o.benefits_pass==(var v:=Obs(p); if Absent(v) then Null else Test(o.benefits_ratio,1.0,false));
  assert o.Ok? ==> o.concentration_ratio==(var v:=Obs(p); if Absent(v) then Null else Div(v.x6,v.x7));
  assert o.Ok? ==> o.concentration_limit==0.25;
  assert o.Ok? ==> o.concentration_pass==(var v:=Obs(p); if Absent(v) then Null else Test(o.concentration_ratio,0.25,true));
  assert o.Ok? ==> o.all_tests_pass==(var v:=Obs(p); if Absent(v) then Null else Bool(o.eligibility_pass==Bool(true) && o.benefits_pass==Bool(true) && o.concentration_pass==Bool(true)));
  assert o.Ok? ==> o.error==(var v:=Obs(p); if Absent(v) then Str("missing_required_count_parameter") else Null);
  assert o.Ok? ==> o.compliance_flags==(var v:=Obs(p); if Absent(v) then ["ACA_S125_NDT_PARAMETER_NOT_SUPPLIED"] else ["ACA_S125_NDT_ASSESSED", Text(o.eligibility_pass,"ACA_S125_ELIGIBILITY_PASS","ACA_S125_ELIGIBILITY_FAIL"),Text(o.benefits_pass,"ACA_S125_BENEFITS_PASS","ACA_S125_BENEFITS_FAIL"),Text(o.concentration_pass,"ACA_S125_CONCENTRATION_PASS","ACA_S125_CONCENTRATION_FAIL")]);
}

// Published fixture: all-tests-pass.
lemma ExampleAllTestsPass()
{
  var p := Obj(map["nhce_eligible_count" := Num(180.000000), "nhce_total_count" := Num(200.000000), "hce_eligible_count" := Num(20.000000), "hce_total_count" := Num(20.000000), "nhce_avg_benefit_pct" := Num(0.06), "hce_avg_benefit_pct" := Num(0.055), "key_employee_elected_total" := Num(15000.000000), "total_elected_all_participants" := Num(100000.000000)]);
  var v := Obs(p);
  assert !Absent(v);
  var e := Quot(Div(v.x0,v.x1),Div(v.x2,v.x3));
  var b := Quot(v.x4,v.x5);
  var c := Div(v.x6,v.x7);
  assert e == Num(0.9);
  assert b == Num(12.0/11.0);
  assert c == Num(0.15);
  assert Test(e,0.7,false) == Bool(true);
  assert Test(b,1.0,false) == Bool(true);
  assert Test(c,0.25,true) == Bool(true);
}

// Published fixture: eligibility-ratio-fail.
lemma ExampleEligibilityFails()
{
  var p := Obj(map["nhce_eligible_count" := Num(100.000000), "nhce_total_count" := Num(200.000000), "hce_eligible_count" := Num(20.000000), "hce_total_count" := Num(20.000000), "nhce_avg_benefit_pct" := Num(0.06), "hce_avg_benefit_pct" := Num(0.055), "key_employee_elected_total" := Num(15000.000000), "total_elected_all_participants" := Num(100000.000000)]);
  var v := Obs(p);
  assert !Absent(v);
  var e := Quot(Div(v.x0,v.x1),Div(v.x2,v.x3));
  var b := Quot(v.x4,v.x5);
  var c := Div(v.x6,v.x7);
  assert e == Num(0.5);
  assert b == Num(12.0/11.0);
  assert c == Num(0.15);
  assert Test(e,0.7,false) == Bool(false);
  assert Test(b,1.0,false) == Bool(true);
  assert Test(c,0.25,true) == Bool(true);
}

// Published fixture: missing-parameter-not-supplied.
lemma ExampleMissingCounts()
{
  var p := Obj(map["nhce_eligible_count" := Num(180.000000), "nhce_total_count" := Num(200.000000)]);
  assert Absent(Obs(p));
}
