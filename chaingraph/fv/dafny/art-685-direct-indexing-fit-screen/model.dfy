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
datatype Payload = Accepted(fee:real, net:real, trace:string, overall:string, exhaustion:J, concentration:J, warnings:J)
datatype Result = Inside(p:Payload,flags:seq<string>) | Thrown(message:string) | Outside(reason:string)
function Dec(n:nat):string decreases n {(if n<10 then [] else Dec(n/10))+[((n%10)+48) as char]}
function Abs(x:real):real {if x>=0.0 then x else -x}
function Cent(q:real):int {var a:=(Abs(q)*100.0+0.5).Floor; if q<0.0 then -a else a}
function Round(q:real):real {Cent(q) as real/100.0}
function Dig(n:nat):string {if n%100==0 then Dec(n/100) else Dec(n/100)+"."+Dec((n/10)%10)+(if n%10==0 then "" else Dec(n%10))}
function Digits(q:real):string {var a:=Cent(q); if a<0 then "-"+Dig(-a) else Dig(a)}
function Both(p:J):bool {Get(p,"years_held").R? && Get(p,"alpha_exhaustion_years").R?}
function Alpha(p:J):real {Num(Get(p,"expected_tax_alpha_bps"))}
function Di(p:J):real {Num(Get(p,"di_fee_bps"))}
function Etf(p:J):real {Num(Get(p,"etf_expense_bps"))}
function Held(p:J):real {Num(Get(p,"years_held"))}
function Horizon(p:J):real {Num(Get(p,"alpha_exhaustion_years"))}
opaque function Error(p:J):string {
 var pv:=Get(p,"portfolio_value");var di:=Get(p,"di_fee_bps");var etf:=Get(p,"etf_expense_bps");var a:=Get(p,"expected_tax_alpha_bps");var c:=Get(p,"concentrated_stock_position");
 if !pv.R? || Num(pv)<=0.0 then "portfolio_value must be supplied as a finite positive number (synthetic value; never real portfolio data)."
 else if !di.R? || Num(di)<0.0 then "di_fee_bps must be supplied as a finite non-negative number."
 else if !etf.R? || Num(etf)<0.0 then "etf_expense_bps must be supplied as a finite non-negative number."
 else if !a.R? then "expected_tax_alpha_bps must be supplied as a finite number."
 else if Both(p) && (Held(p)<0.0 || Horizon(p)<=0.0) then "years_held must be >= 0 and alpha_exhaustion_years must be > 0 when declared."
 else if !c.Missing? && !c.B? then "concentrated_stock_position, when declared, must be a boolean."
 else ""
}
function RawNet(p:J):real {Alpha(p)-Round(Di(p)-Etf(p))}
opaque function Large(p:J):bool {Abs(Di(p)-Etf(p))>MaxWhole as real || Abs(RawNet(p))>MaxWhole as real || Abs(Round(RawNet(p)))>MaxWhole as real}
function Over(p:J):bool {Both(p) && Held(p)>=Horizon(p)}
opaque function Flags(p:J):seq<string> {
 (if Over(p) then ["DIF_ALPHA_EXHAUSTION_WARNING"] else [])+(if Get(p,"concentrated_stock_position")==B(true) then ["DIF_CONCENTRATED_STOCK_NOTE"] else [])
}
opaque function Trace(p:J):string {Digits(Alpha(p))+" - ("+Digits(Di(p))+" - "+Digits(Etf(p))+") = "+Digits(RawNet(p))+" bps net of the declared fee delta"}
opaque function Exhaustion(p:J):J {
 if !Both(p) then Missing else S("years_held "+Digits(Held(p))+(if Over(p) then " is at or past the declared alpha_exhaustion_years " else " is below the declared alpha_exhaustion_years ")+
   Digits(Horizon(p))+": the declared tax alpha is treated as "+(if Over(p) then "exhausted" else "unexhausted"))
}
opaque function Concentration(p:J):J {
 var a:=Get(p,"concentrated_stock_position");if !a.B? then Missing else S(if a.bit then "the caller declared a concentrated stock position: the declared fee-delta arithmetic above does not price the cost or the risk of unwinding it"
   else "the caller declared no concentrated stock position: no unwind consideration applies to the declared fee-delta arithmetic")
}
function TextList(s:seq<string>):J {A(seq(|s|,i requires 0<=i<|s| => S(s[i])))}
opaque function Warn(p:J):J {if |Flags(p)|==0 then Missing else TextList(Flags(p))}
function Verdict(p:J):string {var n:=Round(RawNet(p));if n>0.0 then "FIT_POSITIVE" else if n<0.0 then "FIT_NEGATIVE" else "FIT_NEUTRAL"}
function Serialize(p:Payload):J {
 O(map["fee_delta_bps":=R(p.fee),"net_benefit_bps":=R(p.net),"trace":=S(p.trace),"overall":=S(p.overall)] +
 (if p.exhaustion.Missing? then map[] else map["exhaustion_warning":=p.exhaustion])+
 (if p.concentration.Missing? then map[] else map["concentrated_stock_note":=p.concentration])+
 (if p.warnings.Missing? then map[] else map["warnings":=p.warnings]))
}
opaque function Build(p:J):Payload
 ensures Build(p).fee==Round(Di(p)-Etf(p))
 ensures Build(p).net==Round(RawNet(p))
 ensures Build(p).trace==Trace(p) && Build(p).overall==Verdict(p)
 ensures Build(p).exhaustion==Exhaustion(p) && Build(p).concentration==Concentration(p) && Build(p).warnings==Warn(p)
 {Accepted(Round(Di(p)-Etf(p)),Round(RawNet(p)),Trace(p),Verdict(p),Exhaustion(p),Concentration(p),Warn(p))}
method TwinCompute(p:J) returns (o:Result)
  ensures o.Outside? == (Unsafe(p) || (!Unsafe(p) && Error(p)=="" && Large(p)))
  ensures o.Outside? && Unsafe(p) ==> o.reason=="input_whole"
  ensures o.Outside? && (!Unsafe(p) && Error(p)=="" && Large(p)) ==> o.reason=="derived_amount"
  ensures o.Thrown? == (!Unsafe(p) && Error(p)!="")
  ensures o.Thrown? ==> o.message==Error(p)
  ensures o.Inside? ==> o.p.fee==Round(Di(p)-Etf(p))
  ensures o.Inside? ==> o.p.net==Round(Alpha(p)-Round(Di(p)-Etf(p)))
  ensures o.Inside? ==> o.p.trace==Trace(p)
  ensures o.Inside? ==> o.p.overall==(if o.p.net>0.0 then "FIT_POSITIVE" else if o.p.net<0.0 then "FIT_NEGATIVE" else "FIT_NEUTRAL")
  ensures o.Inside? ==> o.p.exhaustion==Exhaustion(p)
  ensures o.Inside? ==> o.p.concentration==Concentration(p)
  ensures o.Inside? ==> o.p.warnings==Warn(p)
  ensures o.Inside? ==> o.flags==Flags(p)
{
 if Unsafe(p) { o:=Outside("input_whole"); }
 else { var e:=Error(p);
  if e!="" { o:=Thrown(e); }
  else if Large(p) { o:=Outside("derived_amount"); }
  else { o:=Inside(Build(p),Flags(p)); }
 }
}
method TwinComputeFull(p:J) returns (o:Result)
{
  o:=TwinCompute(p);
}

method AssertSpec(p:J)
{
 var o:=TwinCompute(p);
 assert o.Outside? == (Unsafe(p) || (!Unsafe(p) && Error(p)=="" && Large(p)));
 assert o.Outside? && Unsafe(p) ==> o.reason=="input_whole";
 assert o.Outside? && (!Unsafe(p) && Error(p)=="" && Large(p)) ==> o.reason=="derived_amount";
 assert o.Thrown? == (!Unsafe(p) && Error(p)!="");
 assert o.Thrown? ==> o.message==Error(p);
 assert o.Inside? ==> o.p.fee==Round(Di(p)-Etf(p));
 assert o.Inside? ==> o.p.net==Round(Alpha(p)-Round(Di(p)-Etf(p)));
 assert o.Inside? ==> o.p.trace==Trace(p);
 assert o.Inside? ==> o.p.overall==(if o.p.net>0.0 then "FIT_POSITIVE" else if o.p.net<0.0 then "FIT_NEGATIVE" else "FIT_NEUTRAL");
 assert o.Inside? ==> o.p.exhaustion==Exhaustion(p);
 assert o.Inside? ==> o.p.concentration==Concentration(p);
 assert o.Inside? ==> o.p.warnings==Warn(p);
 assert o.Inside? ==> o.flags==Flags(p);
}

// Published fixture: spec-canonical-fit-positive.
lemma ExamplePositiveFit()
{
  var p := O(map["portfolio_value" := R(250000.000000), "di_fee_bps" := R(9.000000), "etf_expense_bps" := R(3.000000), "expected_tax_alpha_bps" := R(45.000000)]);
  reveal Error();
  assert Error(p) == "";
  assert Round(Di(p)-Etf(p)) == 6.0;
  assert Round(RawNet(p)) == 39.0;
  assert Verdict(p) == "FIT_POSITIVE";
}

// Published fixture: fit-negative-fee-delta-dominates.
lemma ExampleNegativeFit()
{
  var p := O(map["portfolio_value" := R(100000.000000), "di_fee_bps" := R(25.000000), "etf_expense_bps" := R(3.000000), "expected_tax_alpha_bps" := R(10.000000)]);
  reveal Error();
  assert Error(p) == "";
  assert Round(Di(p)-Etf(p)) == 22.0;
  assert Round(RawNet(p)) == -12.0;
  assert Verdict(p) == "FIT_NEGATIVE";
}

// Published fixture: exhaustion-warning-and-concentrated-note.
lemma ExampleExhaustionAndConcentration()
{
  var p := O(map["portfolio_value" := R(1000000.000000), "di_fee_bps" := R(9.000000), "etf_expense_bps" := R(3.000000), "expected_tax_alpha_bps" := R(45.000000), "years_held" := R(6.000000), "alpha_exhaustion_years" := R(5.000000), "concentrated_stock_position" := B(true)]);
  reveal Flags();
  assert Over(p);
  assert Flags(p) == ["DIF_ALPHA_EXHAUSTION_WARNING", "DIF_CONCENTRATED_STOCK_NOTE"];
}
