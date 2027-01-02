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
datatype Input = Input(data:J, jsonText:map<string,string>, coercion:map<string,string>)
datatype Result = Inside(payload:Payload, flags:seq<string>) | Outside(reason:string)
datatype Issue = Pass | BadYear | BadStatus | BadNumber(key:string)
datatype Ctx = Ctx(n:real, strike:real, fmv:real, income:real, adjustments:real, year:real, joint:bool)
datatype T = T(tmt:real, exclusion:real, base:real)
datatype Found = Found(best:int, large:bool)
datatype Row = Row(n:int, spread:real, amti:real, exclusion:real, owed:real, net:real, entered:bool)
const Fields := ["shares","strike_price","fmv","ordinary_income","other_amt_adjustments"]
function JSONText(p:Input,k:string):string { if k in p.jsonText then p.jsonText[k] else "undefined" }
function StringText(p:Input,k:string):string { if k in p.coercion then p.coercion[k] else "undefined" }
function Valid(p:Input):Issue {
  var year:=Get(p.data,"tax_year");
  if !IsNull(year) && year !in {R(2026.0),R(2027.0)} then BadYear
  else if Get(p.data,"filing_status") !in {S("single"),S("mfj")} then BadStatus
  else if !Get(p.data,"shares").R? then BadNumber("shares")
  else if !Get(p.data,"strike_price").R? then BadNumber("strike_price")
  else if !Get(p.data,"fmv").R? then BadNumber("fmv")
  else if !Get(p.data,"ordinary_income").R? then BadNumber("ordinary_income")
  else if !Get(p.data,"other_amt_adjustments").R? then BadNumber("other_amt_adjustments")
  else Pass
}
function Context(p:Input):Ctx {
  Ctx(Num(Get(p.data,"shares")),Num(Get(p.data,"strike_price")),Num(Get(p.data,"fmv")),Num(Get(p.data,"ordinary_income")),
      Num(Get(p.data,"other_amt_adjustments")),if Get(p.data,"tax_year")==R(2027.0) then 2027.0 else 2026.0,Get(p.data,"filing_status")==S("mfj"))
}
function Min(a:real,b:real):real {if a<=b then a else b}
function Max(a:real,b:real):real {if a>=b then a else b}
function Exemption(c:Ctx):real {if c.year==2027.0 then (if c.joint then 144700.0 else 93000.0) else (if c.joint then 140200.0 else 90100.0)}
function Phase(c:Ctx):real {if c.year==2027.0 then (if c.joint then 1031900.0 else 515950.0) else (if c.joint then 1000000.0 else 500000.0)}
function Threshold(c:Ctx):real {if c.year==2027.0 then 252500.0 else 244500.0}
function Deduction(c:Ctx):real {if c.year==2027.0 then (if c.joint then 33200.0 else 16600.0) else (if c.joint then 32200.0 else 16100.0)}
function Edges(c:Ctx):seq<real> {
  if c.year==2027.0 then (if c.joint then [25600.0,104050.0,218250.0,416650.0,529100.0,793650.0] else [12800.0,52025.0,109125.0,208325.0,264550.0,661375.0])
  else if c.joint then [24800.0,100800.0,211400.0,403550.0,512450.0,768700.0] else [12400.0,50400.0,105700.0,201775.0,256225.0,640600.0]
}
function Tentative(c:Ctx,amti:real):T {
  var e:=Max(0.0,Exemption(c)-Max(0.0,amti-Phase(c))*0.5);
  var b:=Max(0.0,amti-e);var h:=Threshold(c);
  T(if b<=h then b*0.26 else h*0.26+(b-h)*0.28,e,b)
}
function Tax(t:real,prev:real,ends:seq<real>,rates:seq<real>):real requires |rates|==|ends|+1 decreases |ends| {
  if t<=prev then 0.0 else if |ends|==0 then (t-prev)*rates[0]
  else (Min(t,ends[0])-prev)*rates[0]+Tax(t,ends[0],ends[1..],rates[1..])
}
function Taxable(c:Ctx):real {Max(0.0,c.income-Deduction(c))}
function Regular(c:Ctx):real {Tax(Taxable(c),0.0,Edges(c),[0.10,0.12,0.22,0.24,0.32,0.35,0.37])}
function Spread(c:Ctx,n:real):real {n*(c.fmv-c.strike)}
function AMTI(c:Ctx,n:real):real {c.income+Spread(c,n)+c.adjustments}
function Owed(c:Ctx,n:real):real {Max(0.0,Tentative(c,AMTI(c,n)).tmt-Regular(c))}
function Search(c:Ctx,tax:real,lo:real,hi:real,best:int,fuel:nat):Found decreases fuel {
  if fuel==0 then Found(best,false) else
    var mid:=((lo+hi)/2.0).Floor;
    var amti:=AMTI(c,mid as real);var t:=Tentative(c,amti);
    var large:=Huge(mid as real) || Huge(Spread(c,mid as real)) || Huge(amti) || Huge(t.base) || Huge(t.tmt);
    if large then Found(best,true)
    else if t.tmt<=tax then (if lo==mid as real+1.0 && best==mid then Found(best,false) else Search(c,tax,mid as real+1.0,hi,mid,fuel-1))
    else (if hi==mid as real-1.0 then Found(best,false) else Search(c,tax,lo,mid as real-1.0,best,fuel-1))
}
function Scenario(c:Ctx,f:real):Row {
  var n:=(c.n*f+0.5).Floor;var t:=Tentative(c,AMTI(c,n as real));var owed:=Max(0.0,t.tmt-Regular(c));
  Row(n,Spread(c,n as real),AMTI(c,n as real),t.exclusion,owed,Spread(c,n as real)-owed,n as real==c.n)
}
function Scenarios(c:Ctx):seq<Row> ensures |Scenarios(c)|==5 {[Scenario(c,0.0),Scenario(c,0.25),Scenario(c,0.50),Scenario(c,0.75),Scenario(c,1.0)]}
function Huge(v:real):bool {v>MaxWhole as real || v< -(MaxWhole as real)}
function LargeAt(c:Ctx,n:real):bool {
  var s:=Spread(c,n);var a:=AMTI(c,n);var t:=Tentative(c,a);var owed:=Owed(c,n);
  Huge(s) || Huge(a) || Huge(t.base) || Huge(t.tmt) || Huge(owed) || Huge(s-owed)
}
function Large(c:Ctx):bool {
  Huge(Taxable(c)) || Huge(Regular(c)) || Huge(c.n*10.0) || LargeAt(c,c.n) || Search(c,Regular(c),0.0,c.n*10.0,0,60).large ||
  (exists i | 0<=i<5 :: var r:=Scenarios(c)[i]; Huge(r.n as real) || Huge(r.spread) || Huge(r.amti) || Huge(r.owed) || Huge(r.net))
}
function Code(b:Issue):string { if b.BadYear? then "year_not_in_table" else if b.BadStatus? then "REFUSED_UNKNOWN_FILING_STATUS" else "REFUSED_NON_FINITE_INPUT" }
function Refuse(p:Input,b:Issue):J requires !b.Pass? {
  var c:=Code(b); var y:=Get(p.data,"tax_year");
  var d:=if b.BadYear? then "tax_year must be one of 2026, 2027 (version-pinned table); received "+JSONText(p,"tax_year")+". No other year is answered from these constants."
    else if b.BadStatus? then "filing_status must be 'single' or 'mfj'; received "+JSONText(p,"filing_status")
    else b.key+" must be a finite number; received "+JSONText(p,b.key);
  O(map["refused":=S(c),"detail":=S(d),"domain_errors":=A([S(c)])] +
     (if b.BadYear? then map["error":=S(c),"tax_year":=if y.R? then y else S(StringText(p,"tax_year")),"available_years":=A([R(2026.0),R(2027.0)])] else map[]))
}
function RowJSON(r:Row):J {
  O(map["shares_exercised":=R(r.n as real),"iso_spread":=R(r.spread),"amti":=R(r.amti),"effective_exemption":=R(r.exclusion),"amt_owed":=R(r.owed),"net_value_after_amt":=R(r.net),"is_entered":=B(r.entered)])
}
datatype Payload = Accept(v_tax_year:J, v_shares_exercised:J, v_strike_price:J, v_fmv_at_exercise:J, v_ordinary_income:J, v_other_amt_adjustments:J, v_filing_status:J, v_iso_spread:J, v_amti:J, v_effective_exemption:J, v_amt_base:J, v_tentative_minimum_tax:J, v_standard_deduction:J, v_taxable_income:J, v_regular_tax:J, v_amt_owed:J, v_amt_credit_generated:J, v_max_shares_no_amt:J, v_amt_triggered:J, v_scenarios:seq<Row>) | Reject(refusal:J)
function Build(p:Input,c:Ctx):Payload ensures Build(p,c).Accept? {
  Accept(if IsNull(Get(p.data,"tax_year")) then Missing else R(c.year),
    R(c.n),
    R(c.strike),
    R(c.fmv),
    R(c.income),
    R(c.adjustments),
    Get(p.data,"filing_status"),
    R(Spread(c,c.n)),
    R(AMTI(c,c.n)),
    R(Tentative(c,AMTI(c,c.n)).exclusion),
    R(Tentative(c,AMTI(c,c.n)).base),
    R(Tentative(c,AMTI(c,c.n)).tmt),
    R(Deduction(c)),
    R(Taxable(c)),
    R(Regular(c)),
    R(Owed(c,c.n)),
    R(Owed(c,c.n)),
    R(Search(c,Regular(c),0.0,c.n*10.0,0,60).best as real),
    B(Owed(c,c.n)>0.0),
    Scenarios(c))
}
function Serialize(p:Payload):J {
 if p.Reject? then p.refusal else O(map["shares_exercised":=p.v_shares_exercised,
   "strike_price":=p.v_strike_price,
   "fmv_at_exercise":=p.v_fmv_at_exercise,
   "ordinary_income":=p.v_ordinary_income,
   "other_amt_adjustments":=p.v_other_amt_adjustments,
   "filing_status":=p.v_filing_status,
   "iso_spread":=p.v_iso_spread,
   "amti":=p.v_amti,
   "effective_exemption":=p.v_effective_exemption,
   "amt_base":=p.v_amt_base,
   "tentative_minimum_tax":=p.v_tentative_minimum_tax,
   "standard_deduction":=p.v_standard_deduction,
   "taxable_income":=p.v_taxable_income,
   "regular_tax":=p.v_regular_tax,
   "amt_owed":=p.v_amt_owed,
   "amt_credit_generated":=p.v_amt_credit_generated,
   "max_shares_no_amt":=p.v_max_shares_no_amt,
   "amt_triggered":=p.v_amt_triggered,
   "scenarios":=A(seq(|p.v_scenarios|,i requires 0<=i<|p.v_scenarios| => RowJSON(p.v_scenarios[i])))]+(if p.v_tax_year.Missing? then map[] else map["tax_year":=p.v_tax_year]))
}
method TwinCompute(p:Input) returns (o:Result)
  ensures o.Outside? == (Unsafe(p.data) || (!Unsafe(p.data) && Valid(p).Pass? && Large(Context(p))))
  ensures o.Outside? && Unsafe(p.data) ==> o.reason=="input_whole"
  ensures o.Outside? && (!Unsafe(p.data) && Valid(p).Pass? && Large(Context(p))) ==> o.reason=="derived_amount"
  ensures o.Inside? ==> (o.payload.Accept? == Valid(p).Pass?)
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_tax_year==(if IsNull(Get(p.data,"tax_year")) then Missing else R(c.year)))
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_shares_exercised==(R(c.n)))
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_strike_price==(R(c.strike)))
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_fmv_at_exercise==(R(c.fmv)))
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_ordinary_income==(R(c.income)))
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_other_amt_adjustments==(R(c.adjustments)))
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_filing_status==(Get(p.data,"filing_status")))
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_iso_spread==(R(Spread(c,c.n))))
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_amti==(R(AMTI(c,c.n))))
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_effective_exemption==(R(Tentative(c,AMTI(c,c.n)).exclusion)))
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_amt_base==(R(Tentative(c,AMTI(c,c.n)).base)))
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_tentative_minimum_tax==(R(Tentative(c,AMTI(c,c.n)).tmt)))
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_standard_deduction==(R(Deduction(c))))
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_taxable_income==(R(Taxable(c))))
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_regular_tax==(R(Regular(c))))
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_amt_owed==(R(Owed(c,c.n))))
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_amt_credit_generated==(R(Owed(c,c.n))))
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_max_shares_no_amt==(R(Search(c,Regular(c),0.0,c.n*10.0,0,60).best as real)))
  ensures o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_amt_triggered==(B(Owed(c,c.n)>0.0)))
  ensures o.Inside? && o.payload.Accept? ==> |o.payload.v_scenarios|==5
  ensures o.Inside? && o.payload.Accept? ==> (forall i | 0<=i<5 && i<|o.payload.v_scenarios| :: o.payload.v_scenarios[i].n==Scenarios(Context(p))[i].n)
  ensures o.Inside? && o.payload.Accept? ==> (forall i | 0<=i<5 && i<|o.payload.v_scenarios| :: o.payload.v_scenarios[i].spread==Scenarios(Context(p))[i].spread)
  ensures o.Inside? && o.payload.Accept? ==> (forall i | 0<=i<5 && i<|o.payload.v_scenarios| :: o.payload.v_scenarios[i].amti==Scenarios(Context(p))[i].amti)
  ensures o.Inside? && o.payload.Accept? ==> (forall i | 0<=i<5 && i<|o.payload.v_scenarios| :: o.payload.v_scenarios[i].exclusion==Scenarios(Context(p))[i].exclusion)
  ensures o.Inside? && o.payload.Accept? ==> (forall i | 0<=i<5 && i<|o.payload.v_scenarios| :: o.payload.v_scenarios[i].owed==Scenarios(Context(p))[i].owed)
  ensures o.Inside? && o.payload.Accept? ==> (forall i | 0<=i<5 && i<|o.payload.v_scenarios| :: o.payload.v_scenarios[i].net==Scenarios(Context(p))[i].net)
  ensures o.Inside? && o.payload.Accept? ==> (forall i | 0<=i<5 && i<|o.payload.v_scenarios| :: o.payload.v_scenarios[i].entered==Scenarios(Context(p))[i].entered)
  ensures o.Inside? && o.payload.Accept? ==> o.flags==[]
  ensures o.Inside? && o.payload.Reject? ==> var r:=Valid(p); !r.Pass? && o.payload.refusal==Refuse(p,r)
  ensures o.Inside? && o.payload.Reject? ==> o.flags==[if Valid(p).BadYear? then "LOOKUP_YEAR_UNAVAILABLE" else Code(Valid(p))]
{
  if Unsafe(p.data) { o := Outside("input_whole"); }
  else {
    var e:=Valid(p);
    if !e.Pass? { o := Inside(Reject(Refuse(p,e)),[if e.BadYear? then "LOOKUP_YEAR_UNAVAILABLE" else Code(e)]); }
    else {
      var c:=Context(p);
      if Large(c) { o:=Outside("derived_amount"); }
      else { o:=Inside(Build(p,c),[]); }
    }
  }
}
method TwinComputeFull(p:Input) returns (o:Result)
{
  o := TwinCompute(p);
}

method AssertSpec(p:Input)
{
  hide *;
  var o := TwinCompute(p);
  assert o.Outside? == (Unsafe(p.data) || (!Unsafe(p.data) && Valid(p).Pass? && Large(Context(p))));
  assert o.Outside? && Unsafe(p.data) ==> o.reason=="input_whole";
  assert o.Outside? && (!Unsafe(p.data) && Valid(p).Pass? && Large(Context(p))) ==> o.reason=="derived_amount";
  assert o.Inside? ==> (o.payload.Accept? == Valid(p).Pass?);
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_tax_year==(if IsNull(Get(p.data,"tax_year")) then Missing else R(c.year)));
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_shares_exercised==(R(c.n)));
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_strike_price==(R(c.strike)));
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_fmv_at_exercise==(R(c.fmv)));
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_ordinary_income==(R(c.income)));
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_other_amt_adjustments==(R(c.adjustments)));
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_filing_status==(Get(p.data,"filing_status")));
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_iso_spread==(R(Spread(c,c.n))));
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_amti==(R(AMTI(c,c.n))));
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_effective_exemption==(R(Tentative(c,AMTI(c,c.n)).exclusion)));
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_amt_base==(R(Tentative(c,AMTI(c,c.n)).base)));
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_tentative_minimum_tax==(R(Tentative(c,AMTI(c,c.n)).tmt)));
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_standard_deduction==(R(Deduction(c))));
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_taxable_income==(R(Taxable(c))));
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_regular_tax==(R(Regular(c))));
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_amt_owed==(R(Owed(c,c.n))));
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_amt_credit_generated==(R(Owed(c,c.n))));
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_max_shares_no_amt==(R(Search(c,Regular(c),0.0,c.n*10.0,0,60).best as real)));
  assert o.Inside? && o.payload.Accept? ==> (var c:=Context(p); o.payload.v_amt_triggered==(B(Owed(c,c.n)>0.0)));
  assert o.Inside? && o.payload.Accept? ==> |o.payload.v_scenarios|==5;
  assert o.Inside? && o.payload.Accept? ==> (forall i | 0<=i<5 && i<|o.payload.v_scenarios| :: o.payload.v_scenarios[i].n==Scenarios(Context(p))[i].n);
  assert o.Inside? && o.payload.Accept? ==> (forall i | 0<=i<5 && i<|o.payload.v_scenarios| :: o.payload.v_scenarios[i].spread==Scenarios(Context(p))[i].spread);
  assert o.Inside? && o.payload.Accept? ==> (forall i | 0<=i<5 && i<|o.payload.v_scenarios| :: o.payload.v_scenarios[i].amti==Scenarios(Context(p))[i].amti);
  assert o.Inside? && o.payload.Accept? ==> (forall i | 0<=i<5 && i<|o.payload.v_scenarios| :: o.payload.v_scenarios[i].exclusion==Scenarios(Context(p))[i].exclusion);
  assert o.Inside? && o.payload.Accept? ==> (forall i | 0<=i<5 && i<|o.payload.v_scenarios| :: o.payload.v_scenarios[i].owed==Scenarios(Context(p))[i].owed);
  assert o.Inside? && o.payload.Accept? ==> (forall i | 0<=i<5 && i<|o.payload.v_scenarios| :: o.payload.v_scenarios[i].net==Scenarios(Context(p))[i].net);
  assert o.Inside? && o.payload.Accept? ==> (forall i | 0<=i<5 && i<|o.payload.v_scenarios| :: o.payload.v_scenarios[i].entered==Scenarios(Context(p))[i].entered);
  assert o.Inside? && o.payload.Accept? ==> o.flags==[];
  assert o.Inside? && o.payload.Reject? ==> var r:=Valid(p); !r.Pass? && o.payload.refusal==Refuse(p,r);
  assert o.Inside? && o.payload.Reject? ==> o.flags==[if Valid(p).BadYear? then "LOOKUP_YEAR_UNAVAILABLE" else Code(Valid(p))];
}

// Published fixture: A1-default-single.
lemma {:fuel Tax, 8, 9} ExampleSingleAmtTriggered()
{
  var p := Input(O(map["shares" := R(10000.000000), "strike_price" := R(2.5), "fmv" := R(18.000000), "ordinary_income" := R(175000.000000), "other_amt_adjustments" := R(0.000000), "filing_status" := S("single")]), map[], map[]);
  assert Valid(p) == Pass;
  var c := Context(p);
  assert Spread(c,c.n) == 155000.0;
  assert AMTI(c,c.n) == 330000.0;
  assert Exemption(c) == 90100.0;
  assert Tentative(c,330000.0).tmt == 62374.0;
  assert Regular(c) == 30734.0;
  assert Owed(c,c.n) == 31640.0;
}

// Published fixture: A4-noamt-small.
lemma {:fuel Tax, 8, 9} ExampleSmallExerciseNoAmt()
{
  var p := Input(O(map["shares" := R(500.000000), "strike_price" := R(5.000000), "fmv" := R(10.000000), "ordinary_income" := R(90000.000000), "other_amt_adjustments" := R(0.000000), "filing_status" := S("single")]), map[], map[]);
  assert Valid(p) == Pass;
  var c := Context(p);
  assert Spread(c,c.n) == 2500.0;
  assert Tentative(c,92500.0).tmt == 624.0;
  assert Regular(c) == 10970.0;
  assert Owed(c,c.n) == 0.0;
}

// Published fixture: year_2028_refused.
lemma ExampleUnsupportedTaxYear()
{
  var p := Input(O(map["shares" := R(1.000000), "strike_price" := R(1.000000), "fmv" := R(2.000000), "ordinary_income" := R(175000.000000), "other_amt_adjustments" := R(0.000000), "filing_status" := S("single"), "tax_year" := R(2028.000000)]), map["tax_year" := "2028"], map[]);
  assert Valid(p) == BadYear;
  assert Code(Valid(p)) == "year_not_in_table";
}
