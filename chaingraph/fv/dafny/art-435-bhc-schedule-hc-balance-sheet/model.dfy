datatype NumValue = NonFinite | Finite(value:real)
datatype J = J(kind:string, n:NumValue, s:string, truth:bool)
const MissingJ := J("missing",NonFinite,"undefined",false)
function Get(pp:map<string,J>, key:string):J { if key in pp then pp[key] else MissingJ }
function DefaultNum(v:J, d:real):real { if v.n.Finite? then v.n.value else d }
predicate White(c:char) { c as int in {9,10,11,12,13,32,160,5760,8232,8233,8239,8287,12288,65279} || 8192 <= c as int <= 8202 }
function LTrim(s:string):string { if |s|>0 && White(s[0]) then LTrim(s[1..]) else s }
function RTrim(s:string):string { if |s|>0 && White(s[|s|-1]) then RTrim(s[..|s|-1]) else s }
function Trim(s:string):string { RTrim(LTrim(s)) }
function TruthText(j:J):string { if j.truth then Trim(j.s) else "" }
datatype Row = Row(key:string, code:string, title:string, cents:int)
datatype Result = Outside | Payload(entity:string, period:string, form:string, schedule:string,
  a:seq<Row>, l:seq<Row>, e:seq<Row>, at:int, lt:int, et:int, ac:string, lc:string, ec:string,
  le:int, delta:int, balanced:bool, tolerance:real, boundary:string, taxonomy:string, flags:seq<string>)
type Money = (real,real,real,real,real,real,real,real,real,real,real,real,real)
datatype Input = Input(entity:string,period:string,tolerance:real,m:Money)
function Abs(x:real):real { if x<0.0 then -x else x }
function Cents(x:real):int { (x*100.0+0.5).Floor }
function Tol(x:real):real { if x<0.0 then 0.0 else x }
predicate TooLarge(x:real) { Abs(x)>9007199254740991.0 }
// Faithful exact analogue of each rounded amount and cross-group subtotal.
function aRaw(x:Input):real { x.m.0 + x.m.1 + x.m.2 + x.m.3 + x.m.4 + x.m.5 }
function aTotal(x:Input):int { Cents(x.m.0) + Cents(x.m.1) + Cents(x.m.2) + Cents(x.m.3) + Cents(x.m.4) + Cents(x.m.5) }
function lRaw(x:Input):real { x.m.6 + x.m.7 + x.m.8 }
function lTotal(x:Input):int { Cents(x.m.6) + Cents(x.m.7) + Cents(x.m.8) }
function eRaw(x:Input):real { x.m.9 + x.m.10 + x.m.11 + x.m.12 }
function eTotal(x:Input):int { Cents(x.m.9) + Cents(x.m.10) + Cents(x.m.11) + Cents(x.m.12) }
predicate Beyond(x:Input) {
  Abs(x.tolerance)>9007199254740991.0 || Abs(x.m.0)>9007199254740991.0 || Abs(x.m.1)>9007199254740991.0 || Abs(x.m.2)>9007199254740991.0 || Abs(x.m.3)>9007199254740991.0 || Abs(x.m.4)>9007199254740991.0 || Abs(x.m.5)>9007199254740991.0 || Abs(x.m.6)>9007199254740991.0 || Abs(x.m.7)>9007199254740991.0 || Abs(x.m.8)>9007199254740991.0 || Abs(x.m.9)>9007199254740991.0 || Abs(x.m.10)>9007199254740991.0 || Abs(x.m.11)>9007199254740991.0 || Abs(x.m.12)>9007199254740991.0 || Abs(aRaw(x))>9007199254740991.0 || Abs(lRaw(x))>9007199254740991.0 || Abs(eRaw(x))>9007199254740991.0 || Abs(lRaw(x)+eRaw(x))>9007199254740991.0 || Abs(x.m.0+x.m.1)>9007199254740991.0 || Abs(x.m.0+x.m.1+x.m.2)>9007199254740991.0 || Abs(x.m.0+x.m.1+x.m.2+x.m.3)>9007199254740991.0 || Abs(x.m.0+x.m.1+x.m.2+x.m.3+x.m.4)>9007199254740991.0 || Abs(x.m.6+x.m.7)>9007199254740991.0 || Abs(x.m.9+x.m.10)>9007199254740991.0 || Abs(x.m.9+x.m.10+x.m.11)>9007199254740991.0
}
const Boundary := "Line-item values are caller-declared from the holding company's own consolidated books; this kernel performs only the arithmetic aggregation into Schedule HC totals and the Total assets == Total liabilities + Total equity capital identity check. It does not derive, estimate, or audit any individual line item."
const Taxonomy := "No public XBRL edit taxonomy exists for FR Y-9C (§0.2); this mapping is hand-encoded from FR Y-9C instruction text, not sourced from a machine-readable taxonomy. Panel: top-tier bank holding companies, total consolidated assets >= $3B."
function Decode(pp:map<string,J>):Input {
  Input(TruthText(Get(pp,"entity_id")),TruthText(Get(pp,"reporting_period")),DefaultNum(Get(pp,"rounding_tolerance_usd"),1.0),
    (DefaultNum(Get(pp,"cash_and_due_from_usd"),0.0), DefaultNum(Get(pp,"securities_htm_usd"),0.0), DefaultNum(Get(pp,"securities_afs_usd"),0.0), DefaultNum(Get(pp,"loans_and_leases_net_usd"),0.0), DefaultNum(Get(pp,"bank_premises_usd"),0.0), DefaultNum(Get(pp,"other_assets_usd"),0.0), DefaultNum(Get(pp,"total_deposits_usd"),0.0), DefaultNum(Get(pp,"borrowings_usd"),0.0), DefaultNum(Get(pp,"other_liabilities_usd"),0.0), DefaultNum(Get(pp,"common_stock_usd"),0.0), DefaultNum(Get(pp,"surplus_usd"),0.0), DefaultNum(Get(pp,"retained_earnings_usd"),0.0), DefaultNum(Get(pp,"aoci_usd"),0.0)))
}
function Compute(x:Input):(o:Result)
{
  if Beyond(x) then Outside else
  var at:=aTotal(x); var lt:=lTotal(x); var et:=eTotal(x);
  var le:=lt+et; var d:=at-le; var t:=Tol(x.tolerance);
  var ok:=Abs(d as real)<=100.0*t;
  Payload(x.entity,x.period,"FR Y-9C","HC",
    [Row("cash_and_due_from_usd", "BHCK0071", "Cash and balances due from depository institutions",Cents(x.m.0)), Row("securities_htm_usd", "BHCK1754", "Held-to-maturity securities",Cents(x.m.1)), Row("securities_afs_usd", "BHCK1773", "Available-for-sale securities",Cents(x.m.2)), Row("loans_and_leases_net_usd", "BHCK2122", "Total loans and leases, net of unearned income and allowance",Cents(x.m.3)), Row("bank_premises_usd", "BHCK2145", "Bank premises and fixed assets",Cents(x.m.4)), Row("other_assets_usd", "BHCK2160", "Other assets",Cents(x.m.5))],
    [Row("total_deposits_usd", "BHCK2200", "Total deposits",Cents(x.m.6)), Row("borrowings_usd", "BHCK2800", "Total borrowings",Cents(x.m.7)), Row("other_liabilities_usd", "BHCK2930", "Other liabilities",Cents(x.m.8))],
    [Row("common_stock_usd", "BHCK3230", "Common stock",Cents(x.m.9)), Row("surplus_usd", "BHCK3839", "Surplus",Cents(x.m.10)), Row("retained_earnings_usd", "BHCK3632", "Retained earnings",Cents(x.m.11)), Row("aoci_usd", "BHCK3216", "Accumulated other comprehensive income",Cents(x.m.12))],
    at,lt,et,"BHCK2170","BHCK2948","BHCK3210",le,d,ok,t,Boundary,Taxonomy,
    (if x.entity=="" then ["BHCHC_ENTITY_ID_MISSING"] else [])+
      (if x.period=="" then ["BHCHC_REPORTING_PERIOD_MISSING"] else [])+
    (if ok then [] else ["BHCHC_BALANCE_IDENTITY_FAILED"]))
}
method TwinCompute(pp:map<string,J>) returns (o:Result)
  ensures (var x := Decode(pp); (o.Outside? <==> (Abs(x.tolerance)>9007199254740991.0 || Abs(x.m.0)>9007199254740991.0 || Abs(x.m.1)>9007199254740991.0 || Abs(x.m.2)>9007199254740991.0 || Abs(x.m.3)>9007199254740991.0 || Abs(x.m.4)>9007199254740991.0 || Abs(x.m.5)>9007199254740991.0 || Abs(x.m.6)>9007199254740991.0 || Abs(x.m.7)>9007199254740991.0 || Abs(x.m.8)>9007199254740991.0 || Abs(x.m.9)>9007199254740991.0 || Abs(x.m.10)>9007199254740991.0 || Abs(x.m.11)>9007199254740991.0 || Abs(x.m.12)>9007199254740991.0 || Abs(aRaw(x))>9007199254740991.0 || Abs(lRaw(x))>9007199254740991.0 || Abs(eRaw(x))>9007199254740991.0 || Abs(lRaw(x)+eRaw(x))>9007199254740991.0 || Abs(x.m.0+x.m.1)>9007199254740991.0 || Abs(x.m.0+x.m.1+x.m.2)>9007199254740991.0 || Abs(x.m.0+x.m.1+x.m.2+x.m.3)>9007199254740991.0 || Abs(x.m.0+x.m.1+x.m.2+x.m.3+x.m.4)>9007199254740991.0 || Abs(x.m.6+x.m.7)>9007199254740991.0 || Abs(x.m.9+x.m.10)>9007199254740991.0 || Abs(x.m.9+x.m.10+x.m.11)>9007199254740991.0)))
  ensures (var x := Decode(pp); (o.Payload? ==> o.entity==x.entity && o.period==x.period && o.form=="FR Y-9C" && o.schedule=="HC"))
  ensures (var x := Decode(pp); (o.Payload? ==> o.tolerance==(if x.tolerance<0.0 then 0.0 else x.tolerance)))
  ensures (var x := Decode(pp); (o.Payload? ==> o.ac=="BHCK2170" && o.lc=="BHCK2948" && o.ec=="BHCK3210"))
  ensures (var x := Decode(pp); (o.Payload? ==> o.boundary==Boundary && o.taxonomy==Taxonomy))
  ensures (var x := Decode(pp); (o.Payload? ==> |o.a|==6 && o.a[0]==Row("cash_and_due_from_usd", "BHCK0071", "Cash and balances due from depository institutions",(x.m.0*100.0+0.5).Floor) && o.a[1]==Row("securities_htm_usd", "BHCK1754", "Held-to-maturity securities",(x.m.1*100.0+0.5).Floor) && o.a[2]==Row("securities_afs_usd", "BHCK1773", "Available-for-sale securities",(x.m.2*100.0+0.5).Floor) && o.a[3]==Row("loans_and_leases_net_usd", "BHCK2122", "Total loans and leases, net of unearned income and allowance",(x.m.3*100.0+0.5).Floor) && o.a[4]==Row("bank_premises_usd", "BHCK2145", "Bank premises and fixed assets",(x.m.4*100.0+0.5).Floor) && o.a[5]==Row("other_assets_usd", "BHCK2160", "Other assets",(x.m.5*100.0+0.5).Floor)))
  ensures (var x := Decode(pp); (o.Payload? ==> o.at==(x.m.0*100.0+0.5).Floor+(x.m.1*100.0+0.5).Floor+(x.m.2*100.0+0.5).Floor+(x.m.3*100.0+0.5).Floor+(x.m.4*100.0+0.5).Floor+(x.m.5*100.0+0.5).Floor))
  ensures (var x := Decode(pp); (o.Payload? ==> |o.l|==3 && o.l[0]==Row("total_deposits_usd", "BHCK2200", "Total deposits",(x.m.6*100.0+0.5).Floor) && o.l[1]==Row("borrowings_usd", "BHCK2800", "Total borrowings",(x.m.7*100.0+0.5).Floor) && o.l[2]==Row("other_liabilities_usd", "BHCK2930", "Other liabilities",(x.m.8*100.0+0.5).Floor)))
  ensures (var x := Decode(pp); (o.Payload? ==> o.lt==(x.m.6*100.0+0.5).Floor+(x.m.7*100.0+0.5).Floor+(x.m.8*100.0+0.5).Floor))
  ensures (var x := Decode(pp); (o.Payload? ==> |o.e|==4 && o.e[0]==Row("common_stock_usd", "BHCK3230", "Common stock",(x.m.9*100.0+0.5).Floor) && o.e[1]==Row("surplus_usd", "BHCK3839", "Surplus",(x.m.10*100.0+0.5).Floor) && o.e[2]==Row("retained_earnings_usd", "BHCK3632", "Retained earnings",(x.m.11*100.0+0.5).Floor) && o.e[3]==Row("aoci_usd", "BHCK3216", "Accumulated other comprehensive income",(x.m.12*100.0+0.5).Floor)))
  ensures (var x := Decode(pp); (o.Payload? ==> o.et==(x.m.9*100.0+0.5).Floor+(x.m.10*100.0+0.5).Floor+(x.m.11*100.0+0.5).Floor+(x.m.12*100.0+0.5).Floor))
  ensures (var x := Decode(pp); (o.Payload? ==> o.le==o.lt+o.et && o.delta==o.at-o.le))
  ensures (var x := Decode(pp); (o.Payload? ==> (o.balanced <==> -100.0*o.tolerance <= o.delta as real <= 100.0*o.tolerance)))
  ensures o.Payload? ==> o.entity == (if Get(pp,"entity_id").truth then Trim(Get(pp,"entity_id").s) else "")
  ensures o.Payload? ==> o.period == (if Get(pp,"reporting_period").truth then Trim(Get(pp,"reporting_period").s) else "")
  ensures o.Payload? ==> o.tolerance == (if !Get(pp,"rounding_tolerance_usd").n.Finite? then 1.0 else if Get(pp,"rounding_tolerance_usd").n.value < 0.0 then 0.0 else Get(pp,"rounding_tolerance_usd").n.value)
  ensures o.Payload? && !Get(pp,"cash_and_due_from_usd").n.Finite? ==> o.a[0].cents == 0
  ensures o.Payload? && !Get(pp,"securities_htm_usd").n.Finite? ==> o.a[1].cents == 0
  ensures o.Payload? && !Get(pp,"securities_afs_usd").n.Finite? ==> o.a[2].cents == 0
  ensures o.Payload? && !Get(pp,"loans_and_leases_net_usd").n.Finite? ==> o.a[3].cents == 0
  ensures o.Payload? && !Get(pp,"bank_premises_usd").n.Finite? ==> o.a[4].cents == 0
  ensures o.Payload? && !Get(pp,"other_assets_usd").n.Finite? ==> o.a[5].cents == 0
  ensures o.Payload? && !Get(pp,"total_deposits_usd").n.Finite? ==> o.l[0].cents == 0
  ensures o.Payload? && !Get(pp,"borrowings_usd").n.Finite? ==> o.l[1].cents == 0
  ensures o.Payload? && !Get(pp,"other_liabilities_usd").n.Finite? ==> o.l[2].cents == 0
  ensures o.Payload? && !Get(pp,"common_stock_usd").n.Finite? ==> o.e[0].cents == 0
  ensures o.Payload? && !Get(pp,"surplus_usd").n.Finite? ==> o.e[1].cents == 0
  ensures o.Payload? && !Get(pp,"retained_earnings_usd").n.Finite? ==> o.e[2].cents == 0
  ensures o.Payload? && !Get(pp,"aoci_usd").n.Finite? ==> o.e[3].cents == 0
{ o := Compute(Decode(pp)); }
method TwinComputeFull(pp:map<string,J>) returns (o:Result)
  ensures (var x := Decode(pp); (o.Outside? <==> (Abs(x.tolerance)>9007199254740991.0 || Abs(x.m.0)>9007199254740991.0 || Abs(x.m.1)>9007199254740991.0 || Abs(x.m.2)>9007199254740991.0 || Abs(x.m.3)>9007199254740991.0 || Abs(x.m.4)>9007199254740991.0 || Abs(x.m.5)>9007199254740991.0 || Abs(x.m.6)>9007199254740991.0 || Abs(x.m.7)>9007199254740991.0 || Abs(x.m.8)>9007199254740991.0 || Abs(x.m.9)>9007199254740991.0 || Abs(x.m.10)>9007199254740991.0 || Abs(x.m.11)>9007199254740991.0 || Abs(x.m.12)>9007199254740991.0 || Abs(aRaw(x))>9007199254740991.0 || Abs(lRaw(x))>9007199254740991.0 || Abs(eRaw(x))>9007199254740991.0 || Abs(lRaw(x)+eRaw(x))>9007199254740991.0 || Abs(x.m.0+x.m.1)>9007199254740991.0 || Abs(x.m.0+x.m.1+x.m.2)>9007199254740991.0 || Abs(x.m.0+x.m.1+x.m.2+x.m.3)>9007199254740991.0 || Abs(x.m.0+x.m.1+x.m.2+x.m.3+x.m.4)>9007199254740991.0 || Abs(x.m.6+x.m.7)>9007199254740991.0 || Abs(x.m.9+x.m.10)>9007199254740991.0 || Abs(x.m.9+x.m.10+x.m.11)>9007199254740991.0)))
  ensures (var x := Decode(pp); (o.Payload? ==> o.entity==x.entity && o.period==x.period && o.form=="FR Y-9C" && o.schedule=="HC"))
  ensures (var x := Decode(pp); (o.Payload? ==> o.tolerance==(if x.tolerance<0.0 then 0.0 else x.tolerance)))
  ensures (var x := Decode(pp); (o.Payload? ==> o.ac=="BHCK2170" && o.lc=="BHCK2948" && o.ec=="BHCK3210"))
  ensures (var x := Decode(pp); (o.Payload? ==> o.boundary==Boundary && o.taxonomy==Taxonomy))
  ensures (var x := Decode(pp); (o.Payload? ==> |o.a|==6 && o.a[0]==Row("cash_and_due_from_usd", "BHCK0071", "Cash and balances due from depository institutions",(x.m.0*100.0+0.5).Floor) && o.a[1]==Row("securities_htm_usd", "BHCK1754", "Held-to-maturity securities",(x.m.1*100.0+0.5).Floor) && o.a[2]==Row("securities_afs_usd", "BHCK1773", "Available-for-sale securities",(x.m.2*100.0+0.5).Floor) && o.a[3]==Row("loans_and_leases_net_usd", "BHCK2122", "Total loans and leases, net of unearned income and allowance",(x.m.3*100.0+0.5).Floor) && o.a[4]==Row("bank_premises_usd", "BHCK2145", "Bank premises and fixed assets",(x.m.4*100.0+0.5).Floor) && o.a[5]==Row("other_assets_usd", "BHCK2160", "Other assets",(x.m.5*100.0+0.5).Floor)))
  ensures (var x := Decode(pp); (o.Payload? ==> o.at==(x.m.0*100.0+0.5).Floor+(x.m.1*100.0+0.5).Floor+(x.m.2*100.0+0.5).Floor+(x.m.3*100.0+0.5).Floor+(x.m.4*100.0+0.5).Floor+(x.m.5*100.0+0.5).Floor))
  ensures (var x := Decode(pp); (o.Payload? ==> |o.l|==3 && o.l[0]==Row("total_deposits_usd", "BHCK2200", "Total deposits",(x.m.6*100.0+0.5).Floor) && o.l[1]==Row("borrowings_usd", "BHCK2800", "Total borrowings",(x.m.7*100.0+0.5).Floor) && o.l[2]==Row("other_liabilities_usd", "BHCK2930", "Other liabilities",(x.m.8*100.0+0.5).Floor)))
  ensures (var x := Decode(pp); (o.Payload? ==> o.lt==(x.m.6*100.0+0.5).Floor+(x.m.7*100.0+0.5).Floor+(x.m.8*100.0+0.5).Floor))
  ensures (var x := Decode(pp); (o.Payload? ==> |o.e|==4 && o.e[0]==Row("common_stock_usd", "BHCK3230", "Common stock",(x.m.9*100.0+0.5).Floor) && o.e[1]==Row("surplus_usd", "BHCK3839", "Surplus",(x.m.10*100.0+0.5).Floor) && o.e[2]==Row("retained_earnings_usd", "BHCK3632", "Retained earnings",(x.m.11*100.0+0.5).Floor) && o.e[3]==Row("aoci_usd", "BHCK3216", "Accumulated other comprehensive income",(x.m.12*100.0+0.5).Floor)))
  ensures (var x := Decode(pp); (o.Payload? ==> o.et==(x.m.9*100.0+0.5).Floor+(x.m.10*100.0+0.5).Floor+(x.m.11*100.0+0.5).Floor+(x.m.12*100.0+0.5).Floor))
  ensures (var x := Decode(pp); (o.Payload? ==> o.le==o.lt+o.et && o.delta==o.at-o.le))
  ensures (var x := Decode(pp); (o.Payload? ==> (o.balanced <==> -100.0*o.tolerance <= o.delta as real <= 100.0*o.tolerance)))
  ensures o.Payload? ==> o.entity == (if Get(pp,"entity_id").truth then Trim(Get(pp,"entity_id").s) else "")
  ensures o.Payload? ==> o.period == (if Get(pp,"reporting_period").truth then Trim(Get(pp,"reporting_period").s) else "")
  ensures o.Payload? ==> o.tolerance == (if !Get(pp,"rounding_tolerance_usd").n.Finite? then 1.0 else if Get(pp,"rounding_tolerance_usd").n.value < 0.0 then 0.0 else Get(pp,"rounding_tolerance_usd").n.value)
  ensures o.Payload? && !Get(pp,"cash_and_due_from_usd").n.Finite? ==> o.a[0].cents == 0
  ensures o.Payload? && !Get(pp,"securities_htm_usd").n.Finite? ==> o.a[1].cents == 0
  ensures o.Payload? && !Get(pp,"securities_afs_usd").n.Finite? ==> o.a[2].cents == 0
  ensures o.Payload? && !Get(pp,"loans_and_leases_net_usd").n.Finite? ==> o.a[3].cents == 0
  ensures o.Payload? && !Get(pp,"bank_premises_usd").n.Finite? ==> o.a[4].cents == 0
  ensures o.Payload? && !Get(pp,"other_assets_usd").n.Finite? ==> o.a[5].cents == 0
  ensures o.Payload? && !Get(pp,"total_deposits_usd").n.Finite? ==> o.l[0].cents == 0
  ensures o.Payload? && !Get(pp,"borrowings_usd").n.Finite? ==> o.l[1].cents == 0
  ensures o.Payload? && !Get(pp,"other_liabilities_usd").n.Finite? ==> o.l[2].cents == 0
  ensures o.Payload? && !Get(pp,"common_stock_usd").n.Finite? ==> o.e[0].cents == 0
  ensures o.Payload? && !Get(pp,"surplus_usd").n.Finite? ==> o.e[1].cents == 0
  ensures o.Payload? && !Get(pp,"retained_earnings_usd").n.Finite? ==> o.e[2].cents == 0
  ensures o.Payload? && !Get(pp,"aoci_usd").n.Finite? ==> o.e[3].cents == 0
{
  o := TwinCompute(pp);
}
method AssertSpec(pp:map<string,J>)
{
  hide *;
  var o := TwinCompute(pp);
  assert (var x := Decode(pp); (o.Outside? <==> (Abs(x.tolerance)>9007199254740991.0 || Abs(x.m.0)>9007199254740991.0 || Abs(x.m.1)>9007199254740991.0 || Abs(x.m.2)>9007199254740991.0 || Abs(x.m.3)>9007199254740991.0 || Abs(x.m.4)>9007199254740991.0 || Abs(x.m.5)>9007199254740991.0 || Abs(x.m.6)>9007199254740991.0 || Abs(x.m.7)>9007199254740991.0 || Abs(x.m.8)>9007199254740991.0 || Abs(x.m.9)>9007199254740991.0 || Abs(x.m.10)>9007199254740991.0 || Abs(x.m.11)>9007199254740991.0 || Abs(x.m.12)>9007199254740991.0 || Abs(aRaw(x))>9007199254740991.0 || Abs(lRaw(x))>9007199254740991.0 || Abs(eRaw(x))>9007199254740991.0 || Abs(lRaw(x)+eRaw(x))>9007199254740991.0 || Abs(x.m.0+x.m.1)>9007199254740991.0 || Abs(x.m.0+x.m.1+x.m.2)>9007199254740991.0 || Abs(x.m.0+x.m.1+x.m.2+x.m.3)>9007199254740991.0 || Abs(x.m.0+x.m.1+x.m.2+x.m.3+x.m.4)>9007199254740991.0 || Abs(x.m.6+x.m.7)>9007199254740991.0 || Abs(x.m.9+x.m.10)>9007199254740991.0 || Abs(x.m.9+x.m.10+x.m.11)>9007199254740991.0)));
  assert (var x := Decode(pp); (o.Payload? ==> o.entity==x.entity && o.period==x.period && o.form=="FR Y-9C" && o.schedule=="HC"));
  assert (var x := Decode(pp); (o.Payload? ==> o.tolerance==(if x.tolerance<0.0 then 0.0 else x.tolerance)));
  assert (var x := Decode(pp); (o.Payload? ==> o.ac=="BHCK2170" && o.lc=="BHCK2948" && o.ec=="BHCK3210"));
  assert (var x := Decode(pp); (o.Payload? ==> o.boundary==Boundary && o.taxonomy==Taxonomy));
  assert (var x := Decode(pp); (o.Payload? ==> |o.a|==6 && o.a[0]==Row("cash_and_due_from_usd", "BHCK0071", "Cash and balances due from depository institutions",(x.m.0*100.0+0.5).Floor) && o.a[1]==Row("securities_htm_usd", "BHCK1754", "Held-to-maturity securities",(x.m.1*100.0+0.5).Floor) && o.a[2]==Row("securities_afs_usd", "BHCK1773", "Available-for-sale securities",(x.m.2*100.0+0.5).Floor) && o.a[3]==Row("loans_and_leases_net_usd", "BHCK2122", "Total loans and leases, net of unearned income and allowance",(x.m.3*100.0+0.5).Floor) && o.a[4]==Row("bank_premises_usd", "BHCK2145", "Bank premises and fixed assets",(x.m.4*100.0+0.5).Floor) && o.a[5]==Row("other_assets_usd", "BHCK2160", "Other assets",(x.m.5*100.0+0.5).Floor)));
  assert (var x := Decode(pp); (o.Payload? ==> o.at==(x.m.0*100.0+0.5).Floor+(x.m.1*100.0+0.5).Floor+(x.m.2*100.0+0.5).Floor+(x.m.3*100.0+0.5).Floor+(x.m.4*100.0+0.5).Floor+(x.m.5*100.0+0.5).Floor));
  assert (var x := Decode(pp); (o.Payload? ==> |o.l|==3 && o.l[0]==Row("total_deposits_usd", "BHCK2200", "Total deposits",(x.m.6*100.0+0.5).Floor) && o.l[1]==Row("borrowings_usd", "BHCK2800", "Total borrowings",(x.m.7*100.0+0.5).Floor) && o.l[2]==Row("other_liabilities_usd", "BHCK2930", "Other liabilities",(x.m.8*100.0+0.5).Floor)));
  assert (var x := Decode(pp); (o.Payload? ==> o.lt==(x.m.6*100.0+0.5).Floor+(x.m.7*100.0+0.5).Floor+(x.m.8*100.0+0.5).Floor));
  assert (var x := Decode(pp); (o.Payload? ==> |o.e|==4 && o.e[0]==Row("common_stock_usd", "BHCK3230", "Common stock",(x.m.9*100.0+0.5).Floor) && o.e[1]==Row("surplus_usd", "BHCK3839", "Surplus",(x.m.10*100.0+0.5).Floor) && o.e[2]==Row("retained_earnings_usd", "BHCK3632", "Retained earnings",(x.m.11*100.0+0.5).Floor) && o.e[3]==Row("aoci_usd", "BHCK3216", "Accumulated other comprehensive income",(x.m.12*100.0+0.5).Floor)));
  assert (var x := Decode(pp); (o.Payload? ==> o.et==(x.m.9*100.0+0.5).Floor+(x.m.10*100.0+0.5).Floor+(x.m.11*100.0+0.5).Floor+(x.m.12*100.0+0.5).Floor));
  assert (var x := Decode(pp); (o.Payload? ==> o.le==o.lt+o.et && o.delta==o.at-o.le));
  assert (var x := Decode(pp); (o.Payload? ==> (o.balanced <==> -100.0*o.tolerance <= o.delta as real <= 100.0*o.tolerance)));
  assert o.Payload? ==> o.entity == (if Get(pp,"entity_id").truth then Trim(Get(pp,"entity_id").s) else "");
  assert o.Payload? ==> o.period == (if Get(pp,"reporting_period").truth then Trim(Get(pp,"reporting_period").s) else "");
  assert o.Payload? ==> o.tolerance == (if !Get(pp,"rounding_tolerance_usd").n.Finite? then 1.0 else if Get(pp,"rounding_tolerance_usd").n.value < 0.0 then 0.0 else Get(pp,"rounding_tolerance_usd").n.value);
  assert o.Payload? && !Get(pp,"cash_and_due_from_usd").n.Finite? ==> o.a[0].cents == 0;
  assert o.Payload? && !Get(pp,"securities_htm_usd").n.Finite? ==> o.a[1].cents == 0;
  assert o.Payload? && !Get(pp,"securities_afs_usd").n.Finite? ==> o.a[2].cents == 0;
  assert o.Payload? && !Get(pp,"loans_and_leases_net_usd").n.Finite? ==> o.a[3].cents == 0;
  assert o.Payload? && !Get(pp,"bank_premises_usd").n.Finite? ==> o.a[4].cents == 0;
  assert o.Payload? && !Get(pp,"other_assets_usd").n.Finite? ==> o.a[5].cents == 0;
  assert o.Payload? && !Get(pp,"total_deposits_usd").n.Finite? ==> o.l[0].cents == 0;
  assert o.Payload? && !Get(pp,"borrowings_usd").n.Finite? ==> o.l[1].cents == 0;
  assert o.Payload? && !Get(pp,"other_liabilities_usd").n.Finite? ==> o.l[2].cents == 0;
  assert o.Payload? && !Get(pp,"common_stock_usd").n.Finite? ==> o.e[0].cents == 0;
  assert o.Payload? && !Get(pp,"surplus_usd").n.Finite? ==> o.e[1].cents == 0;
  assert o.Payload? && !Get(pp,"retained_earnings_usd").n.Finite? ==> o.e[2].cents == 0;
  assert o.Payload? && !Get(pp,"aoci_usd").n.Finite? ==> o.e[3].cents == 0;
}
lemma TwoPositiveTies()
  ensures var o:=Compute(Input("E","P",2.0,(1.005,1.005,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0))); o.Payload? && o.at==202 && o.delta==202 && !o.balanced
{}
lemma NegativeHalfCent()
  ensures var o:=Compute(Input("E","P",1.0,(-1.005,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0))); o.Payload? && o.at== -100 && o.delta== -100 && o.balanced
{}
