datatype J = Missing | Other | NonFinite | Nil | S(text:string) | B(bit:bool) | R(number:real) | A(items:seq<J>) | O(fields:map<string,J>)
const MaxWhole := 9007199254740991
function Get(j:J,k:string):J { if j.O? && k in j.fields then j.fields[k] else Missing }
function Num(j:J):real {if j.R? then j.number else 0.0}
function Txt(j:J):string {if j.S? then j.text else ""}
function IsNull(j:J):bool {j.Missing? || j.Nil?}
predicate Unsafe(j:J) decreases j {
  if j.R? then j.number == j.number.Floor as real && (j.number.Floor < -MaxWhole || j.number.Floor > MaxWhole)
  else if j.A? then exists i | 0<=i<|j.items| :: Unsafe(j.items[i])
  else if j.O? then exists k | k in j.fields :: Unsafe(j.fields[k])
  else false
}
// Numbers are exact reals: each one is the decimal that the tool prints for it.
datatype Read = Q(x:real) | NotNum | PlusInf | MinusInf
datatype Input = Input(data:J, total:Read, thresholdText:string)
datatype Payload = Accepted(completion:real, exceptionRate:real, below:bool, trace:string, overall:string) | Rejected(failureTrace:string, errors:seq<string>)
datatype Result = Inside(p:Payload,flags:seq<string>) | Outside(reason:string)
function Dec(n:nat):string decreases n {(if n<10 then [] else Dec(n/10))+[((n%10)+48) as char]}
function Half(q:real):nat {if q<0.0 then 0 else (q+0.5).Floor}
function Digits(r:nat):string {if r%100==0 then Dec(r/100) else Dec(r/100)+"."+Dec((r/10)%10)+(if r%10==0 then "" else Dec(r%10))}
function Count(j:J):bool {j.R? && 0.0<=j.number && j.number==j.number.Floor as real}
function ValidCount(p:Input,k:string):bool {var j:=Get(p.data,k); Count(j) && !p.total.MinusInf? && (!p.total.Q? || Num(j)<=p.total.x)}
function ValidThreshold(j:J):bool {j.R? && 0.0<=j.number<=100.0}
function Errors(p:Input):seq<string> {
 var t:=Get(p.data,"controls_total");
 (if Count(t) && 1.0<=Num(t)<=100000.0 then [] else ["INVALID_TOTAL"]) +
 (if ValidCount(p,"attested") then [] else ["INVALID_ATTESTED"]) +
 (if ValidCount(p,"exceptions") then [] else ["INVALID_EXCEPTIONS"]) +
 (if ValidCount(p,"unresponded") then [] else ["INVALID_UNRESPONDED"]) +
 (if ValidThreshold(Get(p.data,"escalation_threshold_pct")) then [] else ["INVALID_THRESHOLD"])
}
function Phrase(c:string):string {
 if c=="INVALID_TOTAL" then "controls_total must be an integer in [1, 100000]"
 else if c=="INVALID_ATTESTED" then "attested must be an integer in [0, controls_total]"
 else if c=="INVALID_EXCEPTIONS" then "exceptions must be an integer in [0, controls_total]"
 else if c=="INVALID_UNRESPONDED" then "unresponded must be an integer in [0, controls_total]"
 else "escalation_threshold_pct must be a number in [0, 100]"
}
function Reasons(s:seq<string>):string {if |s|==0 then "" else Phrase(s[0])+(if |s|==1 then "" else "; "+Reasons(s[1..]))}
function RejectionTrace(err:seq<string>):string {
 "fail-closed: "+Reasons(err)+"; no campaign roll-up computed -- correct the named inputs and resubmit. Arithmetic of caller-declared campaign declarations only: no register, GRC system, or control repository is read, and attested/exception/unresponded counts are your declarations, never observations this kernel makes."
}
function BadFlags(err:seq<string>):seq<string> {["DOMAIN_ERROR"]+seq(|err|,i requires 0<=i<|err| => "CONATTR_"+err[i])}
function Cent(p:Input,k:string):nat { var t:=Num(Get(p.data,"controls_total"));if t<=0.0 then 0 else Half(10000.0*Num(Get(p.data,k))/t) }
function Percent(p:Input,k:string):real {Cent(p,k) as real/100.0}
function Below(p:Input):bool {Percent(p,"attested")<Num(Get(p.data,"escalation_threshold_pct"))}
function Status(p:Input):string {
 if Below(p) || Num(Get(p.data,"exceptions"))>0.0 || Num(Get(p.data,"unresponded"))>0.0 then "ESCALATION_FLAGGED" else "NO_ESCALATION"
}
function PrintCount(p:Input,k:string):string {var n:=Num(Get(p.data,k)).Floor;Dec(if n<0 then 0 else n)}
function Trace(p:Input):string {
 var t:=PrintCount(p,"controls_total");var a:=PrintCount(p,"attested");var e:=PrintCount(p,"exceptions");
 a+"/"+t+"="+Digits(Cent(p,"attested"))+"% "+(if Below(p) then "<" else ">=")+" declared "+p.thresholdText+"% threshold; exceptions "+e+"/"+t+"="+Digits(Cent(p,"exceptions"))+"%"
}
function TextList(s:seq<string>):J {A(seq(|s|,i requires 0<=i<|s| => S(s[i])))}
function Serialize(p:Payload):J {
 if p.Rejected? then O(map["completion_pct":=Nil,"exception_rate_pct":=Nil,"below_threshold":=Nil,"trace":=S(p.failureTrace),"overall":=Nil,"domain_errors":=TextList(p.errors)])
 else O(map["completion_pct":=R(p.completion),"exception_rate_pct":=R(p.exceptionRate),"below_threshold":=B(p.below),"trace":=S(p.trace),"overall":=S(p.overall)])
}
method TwinCompute(p:Input) returns (o:Result)
  ensures o.Outside? == Unsafe(p.data)
  ensures o.Outside? ==> o.reason=="input_whole"
  ensures o.Inside? ==> (o.p.Accepted? == (Errors(p)==[]))
  ensures o.Inside? && o.p.Accepted? ==> o.p.completion==Cent(p,"attested") as real/100.0
  ensures o.Inside? && o.p.Accepted? ==> o.p.exceptionRate==Cent(p,"exceptions") as real/100.0
  ensures o.Inside? && o.p.Accepted? ==> (o.p.below == (Percent(p,"attested")<Num(Get(p.data,"escalation_threshold_pct"))))
  ensures o.Inside? && o.p.Accepted? ==> o.p.trace==Trace(p)
  ensures o.Inside? && o.p.Accepted? ==> o.p.overall==(if Percent(p,"attested")<Num(Get(p.data,"escalation_threshold_pct")) || Num(Get(p.data,"exceptions"))>0.0 || Num(Get(p.data,"unresponded"))>0.0 then "ESCALATION_FLAGGED" else "NO_ESCALATION")
  ensures o.Inside? && o.p.Accepted? ==> o.flags==[]
  ensures o.Inside? && o.p.Rejected? ==> o.p.failureTrace==RejectionTrace(Errors(p))
  ensures o.Inside? && o.p.Rejected? ==> o.p.errors==Errors(p)
  ensures o.Inside? && o.p.Rejected? ==> o.flags==BadFlags(Errors(p))
{
 if Unsafe(p.data) { o:=Outside("input_whole"); }
 else { var es:=Errors(p);
  if |es|>0 { o:=Inside(Rejected(RejectionTrace(es),es),BadFlags(es)); }
  else { o:=Inside(Accepted(Percent(p,"attested"),Percent(p,"exceptions"),Below(p),Trace(p),Status(p)),[]); }
 }
}
method TwinComputeFull(p:Input) returns (o:Result)
{
  o:=TwinCompute(p);
}

method AssertSpec(p:Input)
{
 var o:=TwinCompute(p);
 assert o.Outside? == Unsafe(p.data);
 assert o.Outside? ==> o.reason=="input_whole";
 assert o.Inside? ==> (o.p.Accepted? == (Errors(p)==[]));
 assert o.Inside? && o.p.Accepted? ==> o.p.completion==Cent(p,"attested") as real/100.0;
 assert o.Inside? && o.p.Accepted? ==> o.p.exceptionRate==Cent(p,"exceptions") as real/100.0;
 assert o.Inside? && o.p.Accepted? ==> (o.p.below == (Percent(p,"attested")<Num(Get(p.data,"escalation_threshold_pct"))));
 assert o.Inside? && o.p.Accepted? ==> o.p.trace==Trace(p);
 assert o.Inside? && o.p.Accepted? ==> o.p.overall==(if Percent(p,"attested")<Num(Get(p.data,"escalation_threshold_pct")) || Num(Get(p.data,"exceptions"))>0.0 || Num(Get(p.data,"unresponded"))>0.0 then "ESCALATION_FLAGGED" else "NO_ESCALATION");
 assert o.Inside? && o.p.Accepted? ==> o.flags==[];
 assert o.Inside? && o.p.Rejected? ==> o.p.failureTrace==RejectionTrace(Errors(p));
 assert o.Inside? && o.p.Rejected? ==> o.p.errors==Errors(p);
 assert o.Inside? && o.p.Rejected? ==> o.flags==BadFlags(Errors(p));
}

// Published fixture: spec-canonical-preimage.
lemma ExampleEscalation()
{
  var p := Input(O(map["controls_total" := R(20.000000), "attested" := R(17.000000), "exceptions" := R(2.000000), "unresponded" := R(1.000000), "escalation_threshold_pct" := R(90.000000)]), Q(20.0), "90");
  assert Errors(p) == [];
  assert Percent(p,"attested") == 85.0;
  assert Percent(p,"exceptions") == 10.0;
  assert Below(p);
  assert Status(p) == "ESCALATION_FLAGGED";
}

// Published fixture: opposite-verdict no escalation.
lemma ExampleNoEscalation()
{
  var p := Input(O(map["controls_total" := R(20.000000), "attested" := R(20.000000), "exceptions" := R(0.000000), "unresponded" := R(0.000000), "escalation_threshold_pct" := R(90.000000)]), Q(20.0), "90");
  assert Errors(p) == [];
  assert Percent(p,"attested") == 100.0;
  assert Percent(p,"exceptions") == 0.0;
  assert !Below(p);
  assert Status(p) == "NO_ESCALATION";
}

// Published fixture: fail-closed empty input.
lemma ExampleInvalidCampaign()
{
  var p := Input(O(map[]), NotNum, "");
  assert Errors(p) == ["INVALID_TOTAL", "INVALID_ATTESTED", "INVALID_EXCEPTIONS", "INVALID_UNRESPONDED", "INVALID_THRESHOLD"];
}
