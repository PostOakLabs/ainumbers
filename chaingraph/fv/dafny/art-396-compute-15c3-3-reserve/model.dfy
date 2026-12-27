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
datatype Opt<T> = Missing | Has(value:T)
datatype Raw = Raw(category:string, labelJson:Opt<string>, amount:real, age:Opt<real>)
datatype Input = Input(credits:seq<Raw>, debits:seq<Raw>, balance:real, pab:bool)
datatype Label = LiteralLabel(s:string) | JsonLabel(json:string)
datatype Row = Row(category:string, display:Label, amount:int, aging:Opt<int>, included:int, excluded:bool, exclusion:Opt<string>)
datatype Result = Outside | Value(credits:seq<Row>, debits:seq<Row>, creditsTotal:int, debitsTotal:int,
  required:int, balance:int, surplus:int, sufficient:bool, pab:bool, version:string, basis:string, note:string, flags:seq<string>)
const Limit := 9007199254740991.0
const CF := "other_credit_balance"
const DF := "other_allowable_debit"
const Aged := "securities_failed_to_deliver"
const Margin := "margin_account_debit"
const Version := "15c3-3-exhibit-a-2026.1"
const Basis := "SEC Rule 15c3-3 Exhibit A customer reserve formula (17 CFR 240.15c3-3)."
const Note := "Simplified computation over a representative subset of Exhibit A credit/debit line items with their prescribed aging and haircut treatments, from caller-supplied line items for one computation date (weekly computation framing). Does not audit the source of the supplied figures and is not a determination of regulatory compliance."
function Cents(x:real):int { (100.0*x+0.5).Floor }
function Pos(x:real):real { if x<0.0 then 0.0 else x }
predicate Big(x:real) { x < -Limit || x > Limit }
function EffectiveFrom(s:seq<Raw>,i:nat):real requires i<=|s| decreases |s|-i { if i==|s| then 0.0 else Pos(s[i].amount)+EffectiveFrom(s,i+1) }
function Effective(s:seq<Raw>):real { EffectiveFrom(s,0) }
predicate Large(s:seq<Raw>, includeAge:bool) {
  Effective(s)>Limit || exists i | 0<=i<|s| :: Big(s[i].amount) || (includeAge && s[i].age.Has? && Big(s[i].age.value))
}
function Cat(c:string,credit:bool):string {
  if credit then (if c in {"free_credit_balances","margin_credit_balances","customer_free_credit_balances_commodities",
    "payable_from_securities_loaned_using_customer_securities","failed_to_receive_over_30_days",CF} then c else CF)
  else (if c in {Margin,Aged,"margin_required_registered_options",DF} then c else DF)
}
function Entry(r:Raw, credit:bool):Row ensures RowRule(r,credit,Entry(r,credit)) {
  var c:=Cat(r.category,credit);
  var a:=if credit || r.age.Missing? then Missing else Has((r.age.value+0.5).Floor);
  var e:=!credit && c==Aged && a.Has? && a.value>30;
  Row(c,(if r.labelJson.Has? then JsonLabel(r.labelJson.value) else LiteralLabel(c)),Cents(Pos(r.amount)),a,Cents(if e then 0.0 else if c==Margin then Pos(r.amount)*0.99 else Pos(r.amount)),e, if e then Has("AGED_FTD_EXCLUDED_OVER_30_DAYS") else Missing)
}
predicate RowRule(r:Raw,credit:bool,o:Row) {
  && o.display==(if r.labelJson.Has? then JsonLabel(r.labelJson.value) else LiteralLabel(o.category))
    && o.exclusion==(if o.excluded then Has("AGED_FTD_EXCLUDED_OVER_30_DAYS") else Missing)
  && o.category==(if credit then (if r.category in {"free_credit_balances","margin_credit_balances","customer_free_credit_balances_commodities",
    "payable_from_securities_loaned_using_customer_securities","failed_to_receive_over_30_days","other_credit_balance"} then r.category else "other_credit_balance")
    else (if r.category in {"margin_account_debit","securities_failed_to_deliver","margin_required_registered_options","other_allowable_debit"} then r.category else "other_allowable_debit"))
  && o.aging==(if credit || r.age.Missing? then Missing else Has((r.age.value+0.5).Floor))
  && (o.excluded <==> !credit && o.category=="securities_failed_to_deliver" && o.aging.Has? && o.aging.value>30)
  && o.amount==(100.0*(if r.amount<0.0 then 0.0 else r.amount)+0.5).Floor
  && o.included==(if o.excluded || r.amount<0.0 then 0 else if o.category=="margin_account_debit" then (99.0*r.amount+0.5).Floor else (100.0*r.amount+0.5).Floor)
}
function Lines(s:seq<Raw>,credit:bool):seq<Row>
{
  forall i | 0<=i<|s| ensures RowRule(s[i],credit,Entry(s[i],credit)) {}
  seq(|s|, i requires 0<=i<|s| => Entry(s[i],credit))
}
function TotalFrom(s:seq<Row>,i:nat):int requires i<=|s| decreases |s|-i { if i==|s| then 0 else s[i].included+TotalFrom(s,i+1) }
function Total(s:seq<Row>):int { TotalFrom(s,0) }
predicate HasExclusion(s:seq<Row>) { exists i | 0<=i<|s| :: s[i].excluded }
function Compute(x:Input):(o:Result)
{
  if Big(x.balance) || Large(x.credits,false) || Large(x.debits,true) then Outside else
  var cr:=Lines(x.credits,true); var db:=Lines(x.debits,false);
  assert forall i | 0<=i<|x.credits| :: RowRule(x.credits[i],true,cr[i]);
  assert forall i | 0<=i<|x.debits| :: RowRule(x.debits[i],false,db[i]);
  var ct:=Total(cr); var dt:=Total(db);
  var rc:=if ct>dt then ct-dt else 0;
  var b:=Pos(x.balance); var enough:=b>=(rc as real)/100.0;
  Value(cr,db,ct,dt,rc,Cents(b),Cents(b-(rc as real)/100.0),enough,x.pab,Version,Basis,Note,
    (if rc==0 then ["NO_DEPOSIT_REQUIRED_DEBITS_EXCEED_CREDITS"] else []) +
    (if enough then ["RESERVE_DEPOSIT_SUFFICIENT"] else ["RESERVE_DEPOSIT_DEFICIENT"]) +
    (if x.pab then ["PAB_PROPRIETARY_ACCOUNT_OF_BD_VARIANT"] else []) +
    (if HasExclusion(db) then ["AGED_FTD_DEBITS_EXCLUDED"] else []))
}
lemma CreditTie() ensures var o:=Compute(Input([Raw("",Missing,1.005,Missing),Raw("",Missing,1.005,Missing)],[],2.0,false));
  o.Value? && o.required==202 && !o.sufficient
{}
lemma LateDebit() ensures var o:=Compute(Input([], [Raw("securities_failed_to_deliver",Missing,2.0,Has(30.5))],0.0,true));
  o.Value? && o.debits[0].aging==Has(31) && o.debits[0].excluded && o.required==0 && o.sufficient
{}
datatype V = V(atom:J, json:string)
datatype Item = Item(self:V, fields:map<string,V>)
datatype Items = Items(kind:string, rows:seq<Item>)
const MissingV := V(MissingJ, "null")
function Prop(x:Item,k:string):V { if !x.self.atom.truth then x.self else if k in x.fields then x.fields[k] else MissingV }
function DecodeRow(x:Item):Raw {
  var c:=Prop(x,"category").atom;
  var l:=Prop(x,"label");
  var a:=Prop(x,"aging_days").atom.n;
  Raw(if c.kind=="string" then c.s else "",if l.atom.truth then Has(l.json) else Missing,
    DefaultNum(Prop(x,"amount_musd").atom,0.0), if a.Finite? then Has(a.value) else Missing)
}
function DecodeRows(a:Items):seq<Raw> {
  if a.kind!="array" then [] else seq(|a.rows|, i requires 0<=i<|a.rows| => DecodeRow(a.rows[i]))
}
function Decode(cr:Items,db:Items,bb:J,pp:J):Input {
  Input(DecodeRows(cr),DecodeRows(db),DefaultNum(bb,0.0),pp.truth)
}
method TwinCompute(cr:Items,db:Items,bb:J,pp:J) returns (o:Result)
  ensures (var x := Decode(cr,db,bb,pp); (o.Outside? <==> Big(x.balance) || Effective(x.credits)>Limit || Effective(x.debits)>Limit || (exists i | 0<=i<|x.credits| :: Big(x.credits[i].amount)) || (exists i | 0<=i<|x.debits| :: Big(x.debits[i].amount) || (x.debits[i].age.Has? && Big(x.debits[i].age.value)))))
  ensures (var x := Decode(cr,db,bb,pp); (o.Value? ==> |o.credits|==|x.credits| && |o.debits|==|x.debits| && (forall i | 0<=i<|x.credits| :: RowRule(x.credits[i],true,o.credits[i])) && (forall i | 0<=i<|x.debits| :: RowRule(x.debits[i],false,o.debits[i]))))
  ensures (var x := Decode(cr,db,bb,pp); (o.Value? ==> o.creditsTotal==Total(o.credits) && o.debitsTotal==Total(o.debits) && o.required==(if o.creditsTotal>o.debitsTotal then o.creditsTotal-o.debitsTotal else 0)))
  ensures (var x := Decode(cr,db,bb,pp); (o.Value? ==> o.balance==(100.0*(if x.balance<0.0 then 0.0 else x.balance)+0.5).Floor && o.surplus==(100.0*(if x.balance<0.0 then 0.0 else x.balance)-(o.required as real)+0.5).Floor && (o.sufficient <==> o.required as real <= 100.0*(if x.balance<0.0 then 0.0 else x.balance))))
  ensures (var x := Decode(cr,db,bb,pp); (o.Value? ==> o.pab==x.pab && o.version==Version && o.basis==Basis && o.note==Note && o.flags==((if o.required==0 then ["NO_DEPOSIT_REQUIRED_DEBITS_EXCEED_CREDITS"] else []) + (if o.sufficient then ["RESERVE_DEPOSIT_SUFFICIENT"] else ["RESERVE_DEPOSIT_DEFICIENT"]) + (if x.pab then ["PAB_PROPRIETARY_ACCOUNT_OF_BD_VARIANT"] else []) + (if (exists i | 0<=i<|o.debits| :: o.debits[i].excluded) then ["AGED_FTD_DEBITS_EXCLUDED"] else []))))
  ensures o.Value? && !bb.n.Finite? ==> o.balance==0
  ensures o.Value? && cr.kind!="array" ==> o.credits==[]
  ensures o.Value? && db.kind!="array" ==> o.debits==[]
  ensures o.Value? ==> (forall i | 0<=i<|o.credits| && i<|cr.rows| :: (var r := o.credits[i]; var t := cr.rows[i]; !Prop(t,"amount_musd").atom.n.Finite? ==> r.amount==0))
  ensures o.Value? ==> (forall i | 0<=i<|o.credits| && i<|cr.rows| :: (var r := o.credits[i]; var t := cr.rows[i]; !Prop(t,"label").atom.truth ==> r.display==LiteralLabel(r.category)))
  ensures o.Value? ==> (forall i | 0<=i<|o.credits| && i<|cr.rows| :: (var r := o.credits[i]; var t := cr.rows[i]; r.exclusion==(if r.excluded then Has("AGED_FTD_EXCLUDED_OVER_30_DAYS") else Missing)))
  ensures o.Value? ==> (forall i | 0<=i<|o.debits| && i<|db.rows| :: (var r := o.debits[i]; var t := db.rows[i]; !Prop(t,"amount_musd").atom.n.Finite? ==> r.amount==0))
  ensures o.Value? ==> (forall i | 0<=i<|o.debits| && i<|db.rows| :: (var r := o.debits[i]; var t := db.rows[i]; !Prop(t,"label").atom.truth ==> r.display==LiteralLabel(r.category)))
  ensures o.Value? ==> (forall i | 0<=i<|o.debits| && i<|db.rows| :: (var r := o.debits[i]; var t := db.rows[i]; r.exclusion==(if r.excluded then Has("AGED_FTD_EXCLUDED_OVER_30_DAYS") else Missing)))
{ o := Compute(Decode(cr,db,bb,pp)); }
method TwinComputeFull(cr:Items,db:Items,bb:J,pp:J) returns (o:Result)
  ensures (var x := Decode(cr,db,bb,pp); (o.Outside? <==> Big(x.balance) || Effective(x.credits)>Limit || Effective(x.debits)>Limit || (exists i | 0<=i<|x.credits| :: Big(x.credits[i].amount)) || (exists i | 0<=i<|x.debits| :: Big(x.debits[i].amount) || (x.debits[i].age.Has? && Big(x.debits[i].age.value)))))
  ensures (var x := Decode(cr,db,bb,pp); (o.Value? ==> |o.credits|==|x.credits| && |o.debits|==|x.debits| && (forall i | 0<=i<|x.credits| :: RowRule(x.credits[i],true,o.credits[i])) && (forall i | 0<=i<|x.debits| :: RowRule(x.debits[i],false,o.debits[i]))))
  ensures (var x := Decode(cr,db,bb,pp); (o.Value? ==> o.creditsTotal==Total(o.credits) && o.debitsTotal==Total(o.debits) && o.required==(if o.creditsTotal>o.debitsTotal then o.creditsTotal-o.debitsTotal else 0)))
  ensures (var x := Decode(cr,db,bb,pp); (o.Value? ==> o.balance==(100.0*(if x.balance<0.0 then 0.0 else x.balance)+0.5).Floor && o.surplus==(100.0*(if x.balance<0.0 then 0.0 else x.balance)-(o.required as real)+0.5).Floor && (o.sufficient <==> o.required as real <= 100.0*(if x.balance<0.0 then 0.0 else x.balance))))
  ensures (var x := Decode(cr,db,bb,pp); (o.Value? ==> o.pab==x.pab && o.version==Version && o.basis==Basis && o.note==Note && o.flags==((if o.required==0 then ["NO_DEPOSIT_REQUIRED_DEBITS_EXCEED_CREDITS"] else []) + (if o.sufficient then ["RESERVE_DEPOSIT_SUFFICIENT"] else ["RESERVE_DEPOSIT_DEFICIENT"]) + (if x.pab then ["PAB_PROPRIETARY_ACCOUNT_OF_BD_VARIANT"] else []) + (if (exists i | 0<=i<|o.debits| :: o.debits[i].excluded) then ["AGED_FTD_DEBITS_EXCLUDED"] else []))))
  ensures o.Value? && !bb.n.Finite? ==> o.balance==0
  ensures o.Value? && cr.kind!="array" ==> o.credits==[]
  ensures o.Value? && db.kind!="array" ==> o.debits==[]
  ensures o.Value? ==> (forall i | 0<=i<|o.credits| && i<|cr.rows| :: (var r := o.credits[i]; var t := cr.rows[i]; !Prop(t,"amount_musd").atom.n.Finite? ==> r.amount==0))
  ensures o.Value? ==> (forall i | 0<=i<|o.credits| && i<|cr.rows| :: (var r := o.credits[i]; var t := cr.rows[i]; !Prop(t,"label").atom.truth ==> r.display==LiteralLabel(r.category)))
  ensures o.Value? ==> (forall i | 0<=i<|o.credits| && i<|cr.rows| :: (var r := o.credits[i]; var t := cr.rows[i]; r.exclusion==(if r.excluded then Has("AGED_FTD_EXCLUDED_OVER_30_DAYS") else Missing)))
  ensures o.Value? ==> (forall i | 0<=i<|o.debits| && i<|db.rows| :: (var r := o.debits[i]; var t := db.rows[i]; !Prop(t,"amount_musd").atom.n.Finite? ==> r.amount==0))
  ensures o.Value? ==> (forall i | 0<=i<|o.debits| && i<|db.rows| :: (var r := o.debits[i]; var t := db.rows[i]; !Prop(t,"label").atom.truth ==> r.display==LiteralLabel(r.category)))
  ensures o.Value? ==> (forall i | 0<=i<|o.debits| && i<|db.rows| :: (var r := o.debits[i]; var t := db.rows[i]; r.exclusion==(if r.excluded then Has("AGED_FTD_EXCLUDED_OVER_30_DAYS") else Missing)))
{
  o := TwinCompute(cr,db,bb,pp);
}
method AssertSpec(cr:Items,db:Items,bb:J,pp:J)
{
  hide *;
  var o := TwinCompute(cr, db, bb, pp);
  assert (var x := Decode(cr,db,bb,pp); (o.Outside? <==> Big(x.balance) || Effective(x.credits)>Limit || Effective(x.debits)>Limit || (exists i | 0<=i<|x.credits| :: Big(x.credits[i].amount)) || (exists i | 0<=i<|x.debits| :: Big(x.debits[i].amount) || (x.debits[i].age.Has? && Big(x.debits[i].age.value)))));
  assert (var x := Decode(cr,db,bb,pp); (o.Value? ==> |o.credits|==|x.credits| && |o.debits|==|x.debits| && (forall i | 0<=i<|x.credits| :: RowRule(x.credits[i],true,o.credits[i])) && (forall i | 0<=i<|x.debits| :: RowRule(x.debits[i],false,o.debits[i]))));
  assert (var x := Decode(cr,db,bb,pp); (o.Value? ==> o.creditsTotal==Total(o.credits) && o.debitsTotal==Total(o.debits) && o.required==(if o.creditsTotal>o.debitsTotal then o.creditsTotal-o.debitsTotal else 0)));
  assert (var x := Decode(cr,db,bb,pp); (o.Value? ==> o.balance==(100.0*(if x.balance<0.0 then 0.0 else x.balance)+0.5).Floor && o.surplus==(100.0*(if x.balance<0.0 then 0.0 else x.balance)-(o.required as real)+0.5).Floor && (o.sufficient <==> o.required as real <= 100.0*(if x.balance<0.0 then 0.0 else x.balance))));
  assert (var x := Decode(cr,db,bb,pp); (o.Value? ==> o.pab==x.pab && o.version==Version && o.basis==Basis && o.note==Note && o.flags==((if o.required==0 then ["NO_DEPOSIT_REQUIRED_DEBITS_EXCEED_CREDITS"] else []) + (if o.sufficient then ["RESERVE_DEPOSIT_SUFFICIENT"] else ["RESERVE_DEPOSIT_DEFICIENT"]) + (if x.pab then ["PAB_PROPRIETARY_ACCOUNT_OF_BD_VARIANT"] else []) + (if (exists i | 0<=i<|o.debits| :: o.debits[i].excluded) then ["AGED_FTD_DEBITS_EXCLUDED"] else []))));
  assert o.Value? && !bb.n.Finite? ==> o.balance==0;
  assert o.Value? && cr.kind!="array" ==> o.credits==[];
  assert o.Value? && db.kind!="array" ==> o.debits==[];
  assert o.Value? ==> (forall i | 0<=i<|o.credits| && i<|cr.rows| :: (var r := o.credits[i]; var t := cr.rows[i]; !Prop(t,"amount_musd").atom.n.Finite? ==> r.amount==0));
  assert o.Value? ==> (forall i | 0<=i<|o.credits| && i<|cr.rows| :: (var r := o.credits[i]; var t := cr.rows[i]; !Prop(t,"label").atom.truth ==> r.display==LiteralLabel(r.category)));
  assert o.Value? ==> (forall i | 0<=i<|o.credits| && i<|cr.rows| :: (var r := o.credits[i]; var t := cr.rows[i]; r.exclusion==(if r.excluded then Has("AGED_FTD_EXCLUDED_OVER_30_DAYS") else Missing)));
  assert o.Value? ==> (forall i | 0<=i<|o.debits| && i<|db.rows| :: (var r := o.debits[i]; var t := db.rows[i]; !Prop(t,"amount_musd").atom.n.Finite? ==> r.amount==0));
  assert o.Value? ==> (forall i | 0<=i<|o.debits| && i<|db.rows| :: (var r := o.debits[i]; var t := db.rows[i]; !Prop(t,"label").atom.truth ==> r.display==LiteralLabel(r.category)));
  assert o.Value? ==> (forall i | 0<=i<|o.debits| && i<|db.rows| :: (var r := o.debits[i]; var t := db.rows[i]; r.exclusion==(if r.excluded then Has("AGED_FTD_EXCLUDED_OVER_30_DAYS") else Missing)));
}
