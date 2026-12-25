datatype J = Missing | Null | Bool(b:bool) | Num(n:real) | Str(s:string) | Arr(xs:seq<J>) | Obj(fs:map<string,J>)
function SafeNum(x:real):bool { x != x.Floor as real || -9007199254740991.0 <= x <= 9007199254740991.0 }
opaque function Safe(j:J):bool {
  match j
  case Num(n) => SafeNum(n)
  case Arr(xs) => forall i | 0 <= i < |xs| :: Safe(xs[i])
  case Obj(fs) => forall k | k in fs :: Safe(fs[k])
  case _ => true
}
datatype NumberArg = Finite(value:real) | NotFinite
function Zero(n:NumberArg):real { if n.Finite? then n.value else 0.0 }
function Space(c:char):bool {
  var x := c as int;
  9<=x<=13 || x in {32,160,5760,8232,8233,8239,8287,12288,65279} || 8192<=x<=8202
}
function Left(s:string):string decreases |s| { if |s|>0 && Space(s[0]) then Left(s[1..]) else s }
function Right(s:string):string decreases |s| { if |s|>0 && Space(s[|s|-1]) then Right(s[..|s|-1]) else s }
function Trim(s:string):string { Right(Left(s)) }
datatype TextArg = Absent | Text(raw:string)
function Clean(s:TextArg):string { if s.Absent? then "" else Trim(s.raw) }
datatype Input = Input(raw:J, bad:bool, sh:TextArg,rh:TextArg,sr:NumberArg,rr:NumberArg,st:NumberArg,rt:NumberArg,t:NumberArg)
function Trunc(x:real):int { if x>=0.0 then x.Floor else -(-x).Floor }
datatype Output = Outside | Throw(message:string) | Ok(source_extract_hash:J, report_hash:J, hash_match:bool, source_row_count:int, report_row_count:int, row_count_match:bool, source_control_total:real, report_control_total:real, control_total_delta:real, tolerance:real, total_within_tolerance:bool, discrepancies:seq<string>, integrity_status:string, compliance_flags:seq<string>)
method TwinCompute(p: Input) returns (o: Output)
  ensures o.Outside? == (!Safe(p.raw) || (!p.bad && (!SafeNum(Zero(p.sr)) || !SafeNum(Zero(p.rr)) || !SafeNum(Zero(p.st)) || !SafeNum(Zero(p.rt)) || !SafeNum(Zero(p.t)) || Zero(p.rt)-Zero(p.st) < -9007199254740991.0 || Zero(p.rt)-Zero(p.st) > 9007199254740991.0)))
  ensures o.Throw? == (Safe(p.raw) && p.bad)
  ensures o.Throw? ==> o.message=="Cannot convert object to primitive value"
  ensures o.Ok? ==> o.source_extract_hash == (if Clean(p.sh)=="" then Null else Str(Clean(p.sh)))
  ensures o.Ok? ==> o.report_hash == (if Clean(p.rh)=="" then Null else Str(Clean(p.rh)))
  ensures o.Ok? ==> o.hash_match == (Clean(p.sh)!="" && Clean(p.rh)!="" && Clean(p.sh)==Clean(p.rh))
  ensures o.Ok? ==> o.source_row_count == (Trunc(Zero(p.sr)))
  ensures o.Ok? ==> o.report_row_count == (Trunc(Zero(p.rr)))
  ensures o.Ok? ==> o.row_count_match == (Trunc(Zero(p.sr))==Trunc(Zero(p.rr)))
  ensures o.Ok? ==> o.source_control_total == (Zero(p.st))
  ensures o.Ok? ==> o.report_control_total == (Zero(p.rt))
  ensures o.Ok? ==> o.control_total_delta == (Zero(p.rt)-Zero(p.st))
  ensures o.Ok? ==> o.tolerance == (if Zero(p.t)<0.0 then 0.0 else Zero(p.t))
  ensures o.Ok? ==> o.total_within_tolerance == (-o.tolerance <= Zero(p.rt)-Zero(p.st) <= o.tolerance)
  ensures o.Ok? ==> o.discrepancies == ((if !o.hash_match then ["HASH_MISMATCH"] else [])+(if !o.row_count_match then ["ROW_COUNT_MISMATCH"] else [])+(if !o.total_within_tolerance then ["CONTROL_TOTAL_OUT_OF_TOLERANCE"] else []))
  ensures o.Ok? ==> o.integrity_status == (if |o.discrepancies|==0 then "confirmed" else "exception")
  ensures o.Ok? ==> o.compliance_flags == (["IPE_INTEGRITY_EVALUATED", if |o.discrepancies|==0 then "IPE_INTEGRITY_CONFIRMED" else "IPE_INTEGRITY_EXCEPTION"])
{
  o := if !Safe(p.raw) then Outside
  else if p.bad then Throw("Cannot convert object to primitive value")
  else
    var delta:=Zero(p.rt)-Zero(p.st);
    var tol:=if Zero(p.t)<0.0 then 0.0 else Zero(p.t);
    var hm:=Clean(p.sh)!="" && Clean(p.rh)!="" && Clean(p.sh)==Clean(p.rh);
    var sr:=Trunc(Zero(p.sr));
    var rr:=Trunc(Zero(p.rr));
    var rm:=sr==rr;
    var tm:=-tol<=delta<=tol;
    var ds:=(if !hm then ["HASH_MISMATCH"] else [])+(if !rm then ["ROW_COUNT_MISMATCH"] else [])+(if !tm then ["CONTROL_TOTAL_OUT_OF_TOLERANCE"] else []);
    var status:=if |ds|==0 then "confirmed" else "exception";
    var f:=["IPE_INTEGRITY_EVALUATED", if |ds|==0 then "IPE_INTEGRITY_CONFIRMED" else "IPE_INTEGRITY_EXCEPTION"];
    if !SafeNum(Zero(p.sr)) || !SafeNum(Zero(p.rr)) || !SafeNum(Zero(p.st)) || !SafeNum(Zero(p.rt)) || !SafeNum(Zero(p.t)) || delta < -9007199254740991.0 || delta > 9007199254740991.0 then Outside
    else Ok(if Clean(p.sh)=="" then Null else Str(Clean(p.sh)),if Clean(p.rh)=="" then Null else Str(Clean(p.rh)),hm,sr,rr,rm,Zero(p.st),Zero(p.rt),delta,tol,tm,ds,status,f);
}
method TwinComputeFull(p: Input) returns (o: Output)
{
  o := TwinCompute(p);
}
method AssertSpec(p:Input) {
  var o:=TwinCompute(p);
  assert o.Outside? == (!Safe(p.raw) || (!p.bad && (!SafeNum(Zero(p.sr)) || !SafeNum(Zero(p.rr)) || !SafeNum(Zero(p.st)) || !SafeNum(Zero(p.rt)) || !SafeNum(Zero(p.t)) || Zero(p.rt)-Zero(p.st) < -9007199254740991.0 || Zero(p.rt)-Zero(p.st) > 9007199254740991.0)));
  assert o.Throw? == (Safe(p.raw) && p.bad);
  assert o.Throw? ==> o.message=="Cannot convert object to primitive value";
  assert o.Ok? ==> o.source_extract_hash == (if Clean(p.sh)=="" then Null else Str(Clean(p.sh)));
  assert o.Ok? ==> o.report_hash == (if Clean(p.rh)=="" then Null else Str(Clean(p.rh)));
  assert o.Ok? ==> o.hash_match == (Clean(p.sh)!="" && Clean(p.rh)!="" && Clean(p.sh)==Clean(p.rh));
  assert o.Ok? ==> o.source_row_count == (Trunc(Zero(p.sr)));
  assert o.Ok? ==> o.report_row_count == (Trunc(Zero(p.rr)));
  assert o.Ok? ==> o.row_count_match == (Trunc(Zero(p.sr))==Trunc(Zero(p.rr)));
  assert o.Ok? ==> o.source_control_total == (Zero(p.st));
  assert o.Ok? ==> o.report_control_total == (Zero(p.rt));
  assert o.Ok? ==> o.control_total_delta == (Zero(p.rt)-Zero(p.st));
  assert o.Ok? ==> o.tolerance == (if Zero(p.t)<0.0 then 0.0 else Zero(p.t));
  assert o.Ok? ==> o.total_within_tolerance == (-o.tolerance <= Zero(p.rt)-Zero(p.st) <= o.tolerance);
  assert o.Ok? ==> o.discrepancies == ((if !o.hash_match then ["HASH_MISMATCH"] else [])+(if !o.row_count_match then ["ROW_COUNT_MISMATCH"] else [])+(if !o.total_within_tolerance then ["CONTROL_TOTAL_OUT_OF_TOLERANCE"] else []));
  assert o.Ok? ==> o.integrity_status == (if |o.discrepancies|==0 then "confirmed" else "exception");
  assert o.Ok? ==> o.compliance_flags == (["IPE_INTEGRITY_EVALUATED", if |o.discrepancies|==0 then "IPE_INTEGRITY_CONFIRMED" else "IPE_INTEGRITY_EXCEPTION"]);
}

lemma ExampleConfirmed()
{
  var p := Input(Obj(map["source_extract_hash" := Str("sha256:aaa111"), "report_hash" := Str("sha256:aaa111"), "source_row_count" := Num(1000.000000), "report_row_count" := Num(1000.000000), "source_control_total" := Num(500000.000000), "report_control_total" := Num(500000.000000), "tolerance" := Num(0.01)]),false,Text("sha256:aaa111"), Text("sha256:aaa111"),Finite(1000.000000), Finite(1000.000000), Finite(500000.000000), Finite(500000.000000), Finite(0.01));
  assert Clean(p.sh) == Clean(p.rh) && Clean(p.sh) != "";
  assert Trunc(Zero(p.sr)) == 1000 && Trunc(Zero(p.rr)) == 1000;
  assert Zero(p.rt)-Zero(p.st) == 0.0;
}

lemma ExampleOutsideTolerance()
{
  var p := Input(Obj(map["source_extract_hash" := Str("sha256:aaa111"), "report_hash" := Str("sha256:aaa111"), "source_row_count" := Num(1000.000000), "report_row_count" := Num(1000.000000), "source_control_total" := Num(500000.000000), "report_control_total" := Num(500250.000000), "tolerance" := Num(100.000000)]),false,Text("sha256:aaa111"), Text("sha256:aaa111"),Finite(1000.000000), Finite(1000.000000), Finite(500000.000000), Finite(500250.000000), Finite(100.000000));
  assert Clean(p.sh) == Clean(p.rh);
  assert Zero(p.rt)-Zero(p.st) == 250.0;
  assert Zero(p.rt)-Zero(p.st) > Zero(p.t);
}

lemma {:fuel Left, 5, 6} {:fuel Right, 5, 6} ExampleRawTransport()
{
  assert Clean(Text(" \t token \n")) == "token";
  assert Clean(Absent) == "";
  assert Zero(NotFinite) == 0.0;
}
