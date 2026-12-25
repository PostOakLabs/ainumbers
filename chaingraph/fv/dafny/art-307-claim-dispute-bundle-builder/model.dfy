datatype J = Missing | Null | Bool(b:bool) | Num(n:real) | Exotic(kind:int) | Str(s:string) | Arr(xs:seq<J>) | Obj(fs:map<string,J>)
function SafeNum(x:real):bool { x != x.Floor as real || -9007199254740991.0 <= x <= 9007199254740991.0 }
opaque function Safe(j:J):bool {
  match j
  case Num(n) => SafeNum(n)
  case Arr(xs) => forall i | 0 <= i < |xs| :: Safe(xs[i])
  case Obj(fs) => forall k | k in fs :: Safe(fs[k])
  case _ => true
}
datatype Input = Input(raw:J, tool:string,bad:bool)
datatype KPI = Off | On(kpi:string, threshold:J, measured:J, breached:bool)
function Field(x:J,k:string):J { if x.Obj? && k in x.fs then x.fs[k] else Missing }
function ArrOf(x:J):seq<J> { if x.Arr? then x.xs else [] }
function Plain(x:J):J { if x.Str? then x else Null }
function IsTrue(x:J):bool { match x case Missing => false case Null => false case Bool(b) => b case Num(n) => n!=0.0 case Exotic(k) => k!=0 case Str(s) => |s|>0 case _ => true }
function Filter(rs:seq<J>):seq<J> {
  if |rs|==0 then [] else var h:=Field(rs[0],"receipt_hash"); if h.Str? && |h.s|>0 then [rs[0]]+Filter(rs[1..]) else Filter(rs[1..])
}
function Measure(rs:seq<J>):seq<real> {
  if |rs|==0 then [] else var m:=if IsTrue(rs[0]) then Field(rs[0],"measured_metric") else rs[0]; if m.Num? then [m.n]+Measure(rs[1..]) else Measure(rs[1..])
}
function Sum(s:seq<real>):real { if |s|==0 then 0.0 else s[0]+Sum(s[1..]) }
function Mean(rs:seq<J>):J { var v:=Measure(rs); if |v|==0 then Null else Num(Sum(v)/(|v| as real)) }
function NumberStr(n:nat):string decreases n { var d:char:=(48+n%10) as char; if n<10 then [d] else NumberStr(n/10)+[d] }
function Strength(d:J, rs:seq<J>, all:seq<J>):string { if !d.Str? || |d.s|==0 then "missing" else if |rs|>0 && |rs|==|all| then "receipt-backed" else "attestation-only" }
function Breach(m:J,t:J,above:bool):bool { m.Num? && (if t.Num? then (if above then m.n>t.n else m.n<t.n) else t.Exotic? && (if above then t.kind<0 else t.kind>0)) }
function Kpi(w:J):KPI {
  var k:=Field(w,"kpi"); var t:=Field(w,"threshold");
  if k.Str? && (t.Num? || t.Exotic?) then var m:=Mean(ArrOf(Field(w,"receipts"))); On(k.s,t,m,Breach(m,t,Field(w,"direction")==Str("above"))) else Off
}
function Replay(d:J,id:string,rs:seq<J>):J { if d.Str? && |d.s|>0 then Str("Replay tool_id "+id+" with the recorded policy_parameters and confirm execution_hash reproduces "+d.s+"; cross-check "+NumberStr(|rs|)+" bound receipt(s).") else Null }
datatype Output = Outside | Throw(message:string) | Ok(claim_digest:J, challenge_digest:J, replay_instructions:J, receipts:seq<J>, kpi_breach:KPI, bundle_claim_strength:string, insufficient_evidence:bool, compliance_flags:seq<string>)
method TwinCompute(i: Input) returns (o: Output)
  ensures o.Outside? == (!Safe(i.raw) || (!(i.bad && IsTrue(Plain(Field(Field(i.raw,"execution_claim"),"execution_hash"))) && IsTrue(Field(Field(i.raw,"execution_claim"),"tool_id"))) && (|Filter(ArrOf(Field(Field(i.raw,"execution_claim"),"receipts")))|>9007199254740991 || (var k:=Kpi(Field(i.raw,"warranty_kpi_breach")); k.On? && k.measured.Num? && (k.measured.n < -9007199254740991.0 || k.measured.n > 9007199254740991.0)))))
  ensures o.Throw? == (Safe(i.raw) && (i.bad && IsTrue(Plain(Field(Field(i.raw,"execution_claim"),"execution_hash"))) && IsTrue(Field(Field(i.raw,"execution_claim"),"tool_id"))))
  ensures o.Throw? ==> o.message=="Cannot convert object to primitive value"
  ensures o.Ok? ==> o.claim_digest == (Plain(Field(Field(i.raw,"execution_claim"),"execution_hash")))
  ensures o.Ok? ==> o.challenge_digest == (Plain(Field(Field(i.raw,"challenge"),"digest")))
  ensures o.Ok? ==> o.replay_instructions == (Replay(o.claim_digest,if IsTrue(Field(Field(i.raw,"execution_claim"),"tool_id")) then i.tool else "unknown",o.receipts))
  ensures o.Ok? ==> o.receipts == (Filter(ArrOf(Field(Field(i.raw,"execution_claim"),"receipts"))))
  ensures o.Ok? ==> o.kpi_breach == (Kpi(Field(i.raw,"warranty_kpi_breach")))
  ensures o.Ok? ==> o.bundle_claim_strength == (Strength(o.claim_digest,o.receipts,ArrOf(Field(Field(i.raw,"execution_claim"),"receipts"))))
  ensures o.Ok? ==> o.insufficient_evidence == ((!o.claim_digest.Str? || |o.claim_digest.s|==0) && (!o.challenge_digest.Str? || |o.challenge_digest.s|==0))
  ensures o.Ok? ==> o.compliance_flags == (["CLAIM_DISPUTE_BUNDLE_BUILT",if o.kpi_breach.On? && o.kpi_breach.breached then "WARRANTY_KPI_BREACH_RECORDED" else "NO_KPI_BREACH_RECORDED"])
  ensures o.Ok? && o.kpi_breach.On? ==> o.kpi_breach.kpi == Field(Field(i.raw,"warranty_kpi_breach"),"kpi").s
  ensures o.Ok? && o.kpi_breach.On? ==> o.kpi_breach.threshold == Field(Field(i.raw,"warranty_kpi_breach"),"threshold")
  ensures o.Ok? && o.kpi_breach.On? ==> o.kpi_breach.measured == Mean(ArrOf(Field(Field(i.raw,"warranty_kpi_breach"),"receipts")))
  ensures o.Ok? && o.kpi_breach.On? ==> o.kpi_breach.breached == (var m:=o.kpi_breach.measured; var t:=o.kpi_breach.threshold; var a:=Field(Field(i.raw,"warranty_kpi_breach"),"direction")==Str("above"); m.Num? && (if t.Num? then (if a then m.n>t.n else m.n<t.n) else t.Exotic? && (if a then t.kind<0 else t.kind>0)))
{
  o := if !Safe(i.raw) then Outside
  else if i.bad && IsTrue(Plain(Field(Field(i.raw,"execution_claim"),"execution_hash"))) && IsTrue(Field(Field(i.raw,"execution_claim"),"tool_id")) then Throw("Cannot convert object to primitive value")
  else
    var d:=Plain(Field(Field(i.raw,"execution_claim"),"execution_hash"));
    var h:=Plain(Field(Field(i.raw,"challenge"),"digest"));
    var all:=ArrOf(Field(Field(i.raw,"execution_claim"),"receipts"));
    var rs:=Filter(all);
    var k:=Kpi(Field(i.raw,"warranty_kpi_breach"));
    var id:=if IsTrue(Field(Field(i.raw,"execution_claim"),"tool_id")) then i.tool else "unknown";
    if |rs|>9007199254740991 || (k.On? && k.measured.Num? && (k.measured.n < -9007199254740991.0 || k.measured.n > 9007199254740991.0)) then Outside
    else Ok(d,h,Replay(d,id,rs),rs,k,Strength(d,rs,all),!IsTrue(d) && !IsTrue(h),["CLAIM_DISPUTE_BUNDLE_BUILT", if k.On? && k.breached then "WARRANTY_KPI_BREACH_RECORDED" else "NO_KPI_BREACH_RECORDED"]);
}
method TwinComputeFull(i: Input) returns (o: Output)
{
  o := TwinCompute(i);
}
method AssertSpec(i:Input) {
  var o:=TwinCompute(i);
  assert o.Outside? == (!Safe(i.raw) || (!(i.bad && IsTrue(Plain(Field(Field(i.raw,"execution_claim"),"execution_hash"))) && IsTrue(Field(Field(i.raw,"execution_claim"),"tool_id"))) && (|Filter(ArrOf(Field(Field(i.raw,"execution_claim"),"receipts")))|>9007199254740991 || (var k:=Kpi(Field(i.raw,"warranty_kpi_breach")); k.On? && k.measured.Num? && (k.measured.n < -9007199254740991.0 || k.measured.n > 9007199254740991.0)))));
  assert o.Throw? == (Safe(i.raw) && (i.bad && IsTrue(Plain(Field(Field(i.raw,"execution_claim"),"execution_hash"))) && IsTrue(Field(Field(i.raw,"execution_claim"),"tool_id"))));
  assert o.Throw? ==> o.message=="Cannot convert object to primitive value";
  assert o.Ok? ==> o.claim_digest == (Plain(Field(Field(i.raw,"execution_claim"),"execution_hash")));
  assert o.Ok? ==> o.challenge_digest == (Plain(Field(Field(i.raw,"challenge"),"digest")));
  assert o.Ok? ==> o.replay_instructions == (Replay(o.claim_digest,if IsTrue(Field(Field(i.raw,"execution_claim"),"tool_id")) then i.tool else "unknown",o.receipts));
  assert o.Ok? ==> o.receipts == (Filter(ArrOf(Field(Field(i.raw,"execution_claim"),"receipts"))));
  assert o.Ok? ==> o.kpi_breach == (Kpi(Field(i.raw,"warranty_kpi_breach")));
  assert o.Ok? ==> o.bundle_claim_strength == (Strength(o.claim_digest,o.receipts,ArrOf(Field(Field(i.raw,"execution_claim"),"receipts"))));
  assert o.Ok? ==> o.insufficient_evidence == ((!o.claim_digest.Str? || |o.claim_digest.s|==0) && (!o.challenge_digest.Str? || |o.challenge_digest.s|==0));
  assert o.Ok? ==> o.compliance_flags == (["CLAIM_DISPUTE_BUNDLE_BUILT",if o.kpi_breach.On? && o.kpi_breach.breached then "WARRANTY_KPI_BREACH_RECORDED" else "NO_KPI_BREACH_RECORDED"]);
  assert o.Ok? && o.kpi_breach.On? ==> o.kpi_breach.kpi == Field(Field(i.raw,"warranty_kpi_breach"),"kpi").s;
  assert o.Ok? && o.kpi_breach.On? ==> o.kpi_breach.threshold == Field(Field(i.raw,"warranty_kpi_breach"),"threshold");
  assert o.Ok? && o.kpi_breach.On? ==> o.kpi_breach.measured == Mean(ArrOf(Field(Field(i.raw,"warranty_kpi_breach"),"receipts")));
  assert o.Ok? && o.kpi_breach.On? ==> o.kpi_breach.breached == (var m:=o.kpi_breach.measured; var t:=o.kpi_breach.threshold; var a:=Field(Field(i.raw,"warranty_kpi_breach"),"direction")==Str("above"); m.Num? && (if t.Num? then (if a then m.n>t.n else m.n<t.n) else t.Exotic? && (if a then t.kind<0 else t.kind>0)));
}

// Warranty KPI input from the published Breach case.
lemma ExampleBreach()
{
  var w := Obj(map["kpi" := Str("uptime_pct"), "threshold" := Num(99.5), "direction" := Str("below"), "receipts" := Arr([Obj(map["receipt_hash" := Str("sha256:dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd"), "measured_metric" := Num(97.2)])])]);
  assert Mean(ArrOf(Field(w,"receipts"))) == Num(97.2);
  assert Kpi(w) == On("uptime_pct",Num(99.5),Num(97.2),true);
}

// Warranty KPI input from the published NoBreach case.
lemma ExampleNoBreach()
{
  var w := Obj(map["kpi" := Str("uptime_pct"), "threshold" := Num(99.5), "direction" := Str("below"), "receipts" := Arr([Obj(map["receipt_hash" := Str("sha256:dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd"), "measured_metric" := Num(99.9)])])]);
  assert Mean(ArrOf(Field(w,"receipts"))) == Num(99.9);
  assert Kpi(w) == On("uptime_pct",Num(99.5),Num(99.9),false);
}

// Numeric zero is a measured zero; null and false remain unmeasured.
lemma {:fuel Measure, 5, 6} ExampleZeroReceipt()
{
  var w := Obj(map["kpi" := Str("uptime"), "threshold" := Num(1.0), "direction" := Str("below"), "receipts" := Arr([Num(0.0),Null,Bool(false)])]);
  assert Measure(ArrOf(Field(w,"receipts"))) == [0.0];
  assert Mean(ArrOf(Field(w,"receipts"))) == Num(0.0);
  assert Kpi(w) == On("uptime",Num(1.0),Num(0.0),true);
}
