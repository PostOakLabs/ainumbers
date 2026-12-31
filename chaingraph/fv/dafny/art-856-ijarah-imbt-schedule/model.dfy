datatype J = Absent | Undef | Nil | B(value:bool) | R(number:real) | F | Unsafe(reason:string)
           | S(text:string) | A(items:seq<J>) | O(keys:seq<string>,values:seq<J>)
datatype N = NoneN | SomeN(n:nat)
datatype T = NoneT | SomeT(t:string)
datatype V = V(err:seq<string>,asset:nat,tenor:nat,basis:string,mode:string,margin:nat,
  floor:nat,cap:nat,path:seq<nat>,component:nat,maintenance:nat,protection:nat,
  exception:T,loss:N,fault:bool,recovery:nat,price:N,trigger:T,mutual:bool,revisions:map<nat,nat>)
datatype Row = Row(month:nat,bp:N,floor:bool,cap:bool,maintenance:nat,protection:nat,rental:nat,due:nat)
datatype Totals = Totals(rental:nat,due:nat,maintenance:nat,protection:nat)
datatype Loss = NoLoss | Loss(month:nat,fault:bool,stops:bool,bearer:string,recovery:nat)
datatype Transfer = Transfer(mode:string,price:N,trigger:T,timing:string,execution:string)
datatype Output = Reject(mark:bool,err:seq<string>,refusal:T,authority:T,asset:N,tenor:N,basis:T,rounding:T,rows:seq<Row>,warnings:seq<string>)
  | Accept(mark:bool,err:seq<string>,refusal:T,authority:T,asset:N,tenor:N,basis:T,rounding:T,rows:seq<Row>,warnings:seq<string>,
           totals:Totals,loss:Loss,transfer:Transfer,exception:T,mutual:bool)
function Num(x:N):nat { if x.SomeN? then x.n else 0 }
function Txt(x:T):string { if x.SomeT? then x.t else "" }
function Str(j:J):string { if j.S? then j.text else "" }
function BTrue(j:J):bool { j==B(true) }
function Missing(j:J):bool { j.Absent? || j.Nil? }
function Keys(j:J):seq<string> { if j.O? then j.keys else [] }
function Arr(j:J):seq<J> { if j.A? then j.items else [] }
function Idx(keys:seq<string>,k:string):nat {
  if |keys|==0 || keys[0]==k then 0 else 1+Idx(keys[1..],k)
}
function Get(j:J,k:string):J {
  if !j.O? || k !in j.keys then Absent else
  var i := Idx(j.keys,k); if i<|j.values| then j.values[i] else Absent
}
function NatText(n:nat):string {
  if n<10 then [((48+n) as char)] else NatText(n/10)+[((48+n%10) as char)]
}
function TextN(x:N):string { if x.NoneN? then "null" else NatText(x.n) }
function Join(s:seq<string>):string {
  if |s|==0 then "" else if |s|==1 then s[0] else s[0]+", "+Join(s[1..])
}
function Error(code:string,msg:string):seq<string> { [code+": "+msg] }
const SafeInteger:=9007199254740991
function Whole(x:real):bool
  ensures Whole(x) <==> x==x.Floor as real
{ x==x.Floor as real }
function BigWhole(x:real):bool
  ensures BigWhole(x) <==> x==x.Floor as real && (x< -9007199254740991.0 || x>9007199254740991.0)
{ Whole(x) && (x< -(SafeInteger as real) || x>SafeInteger as real) }
function LargeInput(j:J):bool decreases j
  ensures j.R? ==> (LargeInput(j) <==> j.number == j.number.Floor as real && (j.number < -9007199254740991.0 || j.number > 9007199254740991.0))
  ensures j.A? ==> (LargeInput(j) <==> (exists i | 0<=i<|j.items| :: LargeInput(j.items[i])))
  ensures j.O? ==> (LargeInput(j) <==> (exists i | 0<=i<|j.values| :: LargeInput(j.values[i])))
  ensures !j.R? && !j.A? && !j.O? ==> !LargeInput(j)
{
  if j.R? then BigWhole(j.number)
  else if j.A? then exists i | 0<=i<|j.items| :: LargeInput(j.items[i])
  else if j.O? then exists i | 0<=i<|j.values| :: LargeInput(j.values[i])
  else false
}
function Number(x:J,lo:nat,hi:nat):N
  ensures Number(x,lo,hi).SomeN? <==> x.R? && x.number==x.number.Floor as real && lo<=x.number.Floor<=hi
  ensures Number(x,lo,hi).SomeN? ==> Number(x,lo,hi).n==x.number.Floor
{
  if x.R? && Whole(x.number) && lo<=x.number.Floor<=hi then SomeN(x.number.Floor) else NoneN
}
function ReadN(p:J,k:string,where:string,code:string,must:bool,lo:nat,hi:nat,showHi:bool):(N,seq<string>) {
  var x:=Get(p,k); var name:=where+"."+k;
  if Missing(x) then (NoneN,if must then Error(code,name+" is required") else [])
  else var n:=Number(x,lo,hi);
    (n,if n.SomeN? then [] else Error(code,name+" must be an integer"+(if showHi then " up to "+NatText(hi) else "")
      +" of at least "+NatText(lo)+" when present"))
}
function ReadT(p:J,k:string,code:string,must:bool,allowed:seq<string>):(T,seq<string>) {
  var x:=Get(p,k); var allowedText:=Join(allowed);
  if Missing(x) then (NoneT,if must then Error(code,"pp."+k+" is required and must be exactly one of "+allowedText) else [])
  else if x.S? && x.text in allowed then (SomeT(x.text),[])
  else (NoneT,Error(code,"pp."+k+" must be exactly one of "+allowedText))
}
function ReadB(p:J,k:string):seq<string> {
  if Missing(Get(p,k)) || Get(p,k).B? then [] else Error("REFUSED_INPUT_TYPE","pp."+k+" must be a boolean when present")
}
function Units(s:string):seq<int> {
  if |s|==0 then [] else
  var u:=s[0] as int;
  (if u<65536 then [u] else [55296+(u-65536)/1024,56320+(u-65536)%1024])+Units(s[1..])
}
function LexUnits(a:seq<int>,b:seq<int>):bool {
  if |a|==0 then |b|>0 else if |b|==0 then false else a[0]<b[0] || (a[0]==b[0] && LexUnits(a[1..],b[1..]))
}
function Lex(a:string,b:string):bool { LexUnits(Units(a),Units(b)) }
function Insert(x:string,s:seq<string>):seq<string> {
  if |s|==0 || Lex(x,s[0]) then [x]+s else [s[0]]+Insert(x,s[1..])
}
function Sort(s:seq<string>):seq<string> { if |s|==0 then [] else Insert(s[0],Sort(s[1..])) }
datatype Node = Node(val:J,path:string,depth:nat)
function Children(n:Node):seq<Node> {
  if n.val.A? then var a := n.val.items;
    seq(|a|,i requires 0<=i<|a| => Node(a[i],n.path+"["+NatText(i)+"]",n.depth+1))
  else if n.val.O? then var ks:=Sort(n.val.keys);
    seq(|ks|,i requires 0<=i<|ks| => Node(Get(n.val,ks[i]),n.path+"."+ks[i],n.depth+1))
  else []
}
function Profile(todo:seq<Node>,fuel:nat):seq<string> decreases fuel {
  if |todo|==0 then [] else
  var n:=todo[0];
  if n.depth>504 then Error("REFUSED_INPUT_HASH_LIMIT",n.path+": too_deep")
  else if fuel==0 then Error("REFUSED_INPUT_HASH_LIMIT",n.path+": too_many_values")
  else if n.val.Unsafe? then Error("REFUSED_INPUT_UNSAFE_NUMBER",n.path+": "+n.val.reason)
  else Profile(Children(n)+todo[1..],fuel-1)
}
function Bench(xs:seq<J>,i:nat):(seq<nat>,seq<string>) {
  if |xs|==0 then ([],[]) else
  var n:=Number(xs[0],0,100000);
  if n.NoneN? then ([],Error("REFUSED_INPUT_BENCHMARK_PATH","benchmark_path_bp["+NatText(i)+"] must be an integer from 0 to 100000"))
  else var next:=Bench(xs[1..],i+1); ([n.n]+next.0,next.1)
}
function Revs(xs:seq<J>,ten:N,i:nat,seen:map<nat,nat>):(map<nat,nat>,seq<string>) {
  if |xs|==0 then (seen,[]) else
  var name:="rental_revisions["+NatText(i)+"]";
  var r:=xs[0]; var code:="REFUSED_INPUT_REVISIONS";
  if !r.O? then (map[],Error(code,name+" must be an object")) else
  var m:=ReadN(r,"month",name,code,false,1,360,true);
  var a:=ReadN(r,"rental_minor_units",name,code,false,0,1000000000000,false);
  var err:=m.1+a.1+(if m.0.SomeN? && ten.SomeN? && m.0.n>ten.n then Error(code,name+".month must fall within the tenor") else []);
  if m.0.SomeN? && m.0.n in seen then (map[],err+Error(code,"two rental_revisions records target month "+NatText(m.0.n)))
  else if m.0.NoneN? || a.0.NoneN? then (map[],err)
  else var next:=Revs(xs[1..],ten,i+1,seen[m.0.n:=a.0.n]); (next.0,err+next.1)
}
const MaxMonthly:=1000000000000
const MaxAsset:=1000000000000000
const MaxBp:=100000
const Auth:="bnm_malaysia"
function AuthorityError(p:J):seq<string> {
  var a:=Get(p,"authority"); if Missing(a) then []
  else if !a.S? then Error("REFUSED_INPUT_TYPE","authority must be a string")
  else if a.text!=Auth then Error("AUTHORITY_NOT_PINNED","authority "+a.text+" is not pinned; supported: "+Auth) else []
}
function Margin(p:J,b:T):(N,seq<string>) {
  if Txt(b) in {"fixed","benchmark"} then ReadN(p,"margin_bp","pp","REFUSED_INPUT_MARGIN",true,0,MaxBp,true)
  else if Missing(Get(p,"margin_bp")) then (NoneN,[])
  else var x:=Number(Get(p,"margin_bp"),0,MaxBp);
    (x,if x.NoneN? then Error("REFUSED_INPUT_MARGIN","pp.margin_bp must be an integer from 0 to 100000 when present") else [])
}
function Bounds(p:J,benchmark:bool):(N,N,seq<string>) {
  var both:=!Missing(Get(p,"floor_rental_minor_units")) && !Missing(Get(p,"cap_rental_minor_units"));
  if benchmark then
    if !both then (NoneN,NoneN,Error("REFUSED_BENCHMARK_BOUNDS_MISSING","a benchmark-determined rental requires both floor_rental_minor_units and cap_rental_minor_units"))
    else var l:=ReadN(p,"floor_rental_minor_units","pp","REFUSED_INPUT_FLOOR",false,0,MaxMonthly,true);
      var h:=ReadN(p,"cap_rental_minor_units","pp","REFUSED_INPUT_CAP",false,0,MaxMonthly,true);
      (l.0,h.0,l.1+h.1+(if l.0.SomeN? && h.0.SomeN? && l.0.n>h.0.n then
        Error("REFUSED_FLOOR_EXCEEDS_CAP","floor_rental_minor_units must not exceed cap_rental_minor_units") else []))
  else (NoneN,NoneN,if !Missing(Get(p,"floor_rental_minor_units")) || !Missing(Get(p,"cap_rental_minor_units")) then
    Error("REFUSED_INPUT_INCONSISTENT","floor_rental_minor_units and cap_rental_minor_units apply only to a benchmark or hybrid rental basis") else [])
}
function Path(p:J,ten:N,benchmark:bool):(seq<nat>,seq<string>) {
  var a:=Get(p,"benchmark_path_bp");
  if benchmark then
    if !a.A? || ten.NoneN? || |a.items|!=ten.n then
      ([],Error("REFUSED_INPUT_BENCHMARK_PATH","benchmark_path_bp must be an array with exactly tenor_months = "+TextN(ten)+" monthly values"))
    else Bench(a.items,0)
  else ([],if Missing(a) then [] else Error("REFUSED_INPUT_INCONSISTENT","benchmark_path_bp applies only to a benchmark or hybrid rental basis"))
}
function Component(p:J,hybrid:bool):(N,seq<string>) {
  if hybrid then
    if Missing(Get(p,"fixed_component_minor_units")) then
      (NoneN,Error("REFUSED_INPUT_FIXED_COMPONENT","pp.fixed_component_minor_units is required for a hybrid rental basis"))
    else ReadN(p,"fixed_component_minor_units","pp","REFUSED_INPUT_FIXED_COMPONENT",false,0,MaxMonthly,true)
  else (NoneN,if Missing(Get(p,"fixed_component_minor_units")) then [] else
    Error("REFUSED_INPUT_INCONSISTENT","fixed_component_minor_units applies only to a hybrid rental basis"))
}
function ProtectionErrors(takaful:N,insurance:N,exception:T):seq<string> {
  (if takaful.SomeN? && exception.SomeT? then
    Error("REFUSED_TAKAFUL_CONFLICT","conventional_insurance_exception applies only when no takaful line is declared") else []) +
  (if exception.SomeT? && insurance.NoneN? then
    Error("REFUSED_INPUT_INSURANCE","insurance_minor_units_per_month is required when conventional_insurance_exception is set") else []) +
  (if takaful.NoneN? && exception.NoneT? then
    Error("REFUSED_TAKAFUL_MISSING","a schedule requires a takaful line (takaful_minor_units_per_month) or a declared conventional_insurance_exception with its insurance line") else [])
}
function LossErrors(p:J,los:N,ten:N,rec:N):seq<string> {
  (if los.SomeN? && ten.SomeN? && los.n>ten.n then Error("REFUSED_INPUT_LOSS_MONTH","total_loss_month must fall within the tenor") else [])
  +(if Get(p,"lessee_fault").B? && los.NoneN? then
    Error("REFUSED_INPUT_FAULT_FLAG","lessee_fault applies only together with total_loss_month") else [])
  +(if rec.SomeN? && los.NoneN? then
    Error("REFUSED_INPUT_RECOVERY","takaful_recovery_minor_units applies only together with total_loss_month") else [])
}
function Price(p:J,mode:T):(N,seq<string>) {
  if Txt(mode)=="sale" then ReadN(p,"transfer_price_minor_units","pp","REFUSED_INPUT_TRANSFER_PRICE",true,0,MaxAsset,true)
  else (NoneN,if Missing(Get(p,"transfer_price_minor_units")) then [] else
    Error("REFUSED_INPUT_INCONSISTENT","transfer_price_minor_units applies only to the sale transfer mode"))
}
function TriggerError(t:T):seq<string> {
  if t.SomeT? && t.t !in {"default","breach"} then
    Error("REFUSED_WAD_TRIGGER","wad_purchase_trigger "+t.t+" cannot trigger a wa'd to purchase; only default or breach of terms may") else []
}
function Revisions(p:J,ten:N):(map<nat,nat>,seq<string>) {
  var rev:=Get(p,"rental_revisions");
  if Missing(rev) then (map[],[])
  else if !rev.A? || |rev.items|<1 || |rev.items|>12 then
    (map[],Error("REFUSED_INPUT_REVISIONS","rental_revisions must be an array of 1 to 12 records when present"))
  else if !BTrue(Get(p,"mutual_revision_agreed")) then
    (map[],Error("REFUSED_UNILATERAL_RENTAL_INCREASE","a rental revision requires mutual_revision_agreed: true; the lessor must not raise the rental unilaterally"))
  else Revs(rev.items,ten,0,map[])
}
opaque function Parse(p:J):V
  ensures Parse(p).mutual==(Get(p,"mutual_revision_agreed")==B(true))
{
  var asset:=ReadN(p,"asset_cost_minor_units","pp","REFUSED_INPUT_ASSET_COST",true,1,MaxAsset,true);
  var tenor:=ReadN(p,"tenor_months","pp","REFUSED_INPUT_TENOR",true,1,360,true);
  var basis:=ReadT(p,"rental_basis","REFUSED_INPUT_BASIS",true,["fixed","benchmark","hybrid"]);
  var mode:=ReadT(p,"transfer_mode","REFUSED_INPUT_TRANSFER_MODE",true,["sale","conditional_hibah","wad_to_hibah"]);
  var benchmark:=Txt(basis.0) in {"benchmark","hybrid"};
  var margin:=Margin(p,basis.0); var bounds:=Bounds(p,benchmark); var path:=Path(p,tenor.0,benchmark);
  var component:=Component(p,Txt(basis.0)=="hybrid");
  var maintenance:=ReadN(p,"maintenance_minor_units_per_month","pp","REFUSED_INPUT_MAINTENANCE",false,0,MaxMonthly,false);
  var takaful:=ReadN(p,"takaful_minor_units_per_month","pp","REFUSED_INPUT_TAKAFUL",false,0,MaxMonthly,false);
  var insurance:=ReadN(p,"insurance_minor_units_per_month","pp","REFUSED_INPUT_INSURANCE",false,0,MaxMonthly,false);
  var exception:=ReadT(p,"conventional_insurance_exception","REFUSED_INPUT_EXCEPTION",false,["not_offered","rejected_by_all_operators","more_competitive_cost"]);
  var loss:=ReadN(p,"total_loss_month","pp","REFUSED_INPUT_LOSS_MONTH",false,1,MaxMonthly,false);
  var rec:=ReadN(p,"takaful_recovery_minor_units","pp","REFUSED_INPUT_RECOVERY",false,0,MaxMonthly,false);
  var price:=Price(p,mode.0);
  var trigger:=ReadT(p,"wad_purchase_trigger","REFUSED_INPUT_TRIGGER",false,["default","breach","mutual_agreement","voluntary_early_purchase"]);
  var rev:=Revisions(p,tenor.0);
  V(AuthorityError(p)+asset.1+tenor.1+basis.1+mode.1+margin.1+bounds.2+path.1+component.1
     +maintenance.1+takaful.1+insurance.1+exception.1+ProtectionErrors(takaful.0,insurance.0,exception.0)
     +loss.1+ReadB(p,"lessee_fault")+rec.1+LossErrors(p,loss.0,tenor.0,rec.0)
     +price.1+trigger.1+TriggerError(trigger.0)+ReadB(p,"mutual_revision_agreed")+rev.1,
     Num(asset.0),Num(tenor.0),Txt(basis.0),Txt(mode.0),Num(margin.0),Num(bounds.0),Num(bounds.1),path.0,Num(component.0),
     Num(maintenance.0),if takaful.0.SomeN? then takaful.0.n else Num(insurance.0),
     exception.0,loss.0,BTrue(Get(p,"lessee_fault")),Num(rec.0),price.0,trigger.0,BTrue(Get(p,"mutual_revision_agreed")),rev.0)
}
opaque function InputErrors(p:J):seq<string> {
  if !p.O? then Error("REFUSED_INPUT_WRONG_TYPE","policy_parameters must be an object")
  else var e:=Profile([Node(p,"pp",1)],199000); if |e|>0 then e else Parse(p).err
}
function Prefix(s:string):string { if |s|==0 || s[0]==':' then "" else [s[0]]+Prefix(s[1..]) }
function HalfEven(x:nat):nat {
  var q:=x/120000; var r:=x%120000;
  if r>60000 || (r==60000 && q%2==1) then q+1 else q
}
function PerBp(v:V,i:nat):N { if v.basis=="fixed" || i>=|v.path| then NoneN else SomeN(v.path[i]) }
function Unclamped(v:V,i:nat):nat { HalfEven(v.asset*(v.margin+Num(PerBp(v,i)))) }
function FloorHit(v:V,i:nat):bool { v.basis!="fixed" && Unclamped(v,i)<v.floor }
function CapHit(v:V,i:nat):bool { v.basis!="fixed" && Unclamped(v,i)>=v.floor && Unclamped(v,i)>v.cap }
function Rental(v:V,i:nat):nat {
  if i+1 in v.revisions then v.revisions[i+1] else
  var raw:=Unclamped(v,i);
  (if FloorHit(v,i) then v.floor else if CapHit(v,i) then v.cap else raw)+(if v.basis=="hybrid" then v.component else 0)
}
function Due(v:V,i:nat):nat { if v.loss.SomeN? && !v.fault && i+1>=v.loss.n then 0 else Rental(v,i) }
function Schedule(v:V):seq<Row> {
  seq(v.tenor,i requires 0<=i<v.tenor => Row(i+1,PerBp(v,i),FloorHit(v,i),CapHit(v,i),v.maintenance,v.protection,Rental(v,i),Due(v,i)))
}
function ListTotal(v:V,n:nat,pay:bool):nat {
  if n==0 then 0 else ListTotal(v,n-1,pay)+(if pay then Due(v,n-1) else Rental(v,n-1))
}
function Clamped(v:V,n:nat,isFloor:bool):bool {
  n>0 && ((if isFloor then FloorHit(v,n-1) else CapHit(v,n-1)) || Clamped(v,n-1,isFloor))
}
function LossOut(v:V):Loss {
  if v.loss.NoneN? then NoLoss else
    Loss(v.loss.n,v.fault,!v.fault,if v.fault then "lessee" else "lessor",v.recovery)
}
function TransferOut(v:V):Transfer {
  Transfer(v.mode,v.price,v.trigger,if v.mode=="conditional_hibah" then "when_condition_fulfilled" else "after_lease_expiry",
    if v.mode=="sale" then "separate_sale_contract_after_expiry" else if v.mode=="conditional_hibah" then "conditional_hibah" else "separate_hibah_contract")
}
function Warnings(v:V):seq<string> {
   (if |v.revisions|>0 then ["RENTAL_REVISION_APPLIED"] else [])
  +(if Clamped(v,v.tenor,true) then ["RENTAL_CLAMPED_FLOOR"] else [])
  +(if Clamped(v,v.tenor,false) then ["RENTAL_CLAMPED_CAP"] else [])
  +(if v.loss.NoneN? then [] else if v.fault then ["TOTAL_LOSS_WITH_FAULT"] else ["TOTAL_LOSS_NO_FAULT_RENT_STOPPED"])
  +(if v.exception.SomeT? then ["INSURANCE_EXCEPTION_APPLIED"] else [])
}
datatype Why = InputWhole | DerivedAmount
datatype Result = Inside(payload:Output) | Outside(why:Why)
predicate LargeTotals(t:Totals) {
  t.rental>SafeInteger || t.due>SafeInteger || t.maintenance>SafeInteger || t.protection>SafeInteger
}
method TwinCompute(p:J) returns(r:Result)
  ensures r==Outside(InputWhole) <==> LargeInput(p)
  ensures (r==Outside(DerivedAmount)) <==> (!LargeInput(p) && |InputErrors(p)|==0 && (var v:=Parse(p); ListTotal(v,v.tenor,false)>9007199254740991 || ListTotal(v,v.tenor,true)>9007199254740991 || v.maintenance*v.tenor>9007199254740991 || v.protection*v.tenor>9007199254740991))
  ensures r.Inside? ==> (r.payload.mark)
  ensures r.Inside? ==> (r.payload.err==InputErrors(p))
  ensures r.Inside? ==> (r.payload.Accept? <==> |InputErrors(p)|==0)
  ensures r.Inside? ==> (r.payload.refusal==(if |InputErrors(p)|==0 then NoneT else SomeT(Prefix(InputErrors(p)[0]))))
  ensures r.Inside? ==> (r.payload.authority==(if |InputErrors(p)|==0 then SomeT("bnm_malaysia") else NoneT))
  ensures r.Inside? ==> (r.payload.asset==(if |InputErrors(p)|==0 then SomeN(Parse(p).asset) else NoneN))
  ensures r.Inside? ==> (r.payload.tenor==(if |InputErrors(p)|==0 then SomeN(Parse(p).tenor) else NoneN))
  ensures r.Inside? ==> (r.payload.basis==(if |InputErrors(p)|==0 then SomeT(Parse(p).basis) else NoneT))
  ensures r.Inside? ==> (r.payload.rounding==(if |InputErrors(p)|==0 then SomeT("half_even_to_minor_unit_per_month") else NoneT))
  ensures r.Inside? ==> (|r.payload.rows|==(if |InputErrors(p)|==0 then Parse(p).tenor else 0))
  ensures r.Inside? ==> (r.payload.Reject? && |InputErrors(p)|>0 ==> r.payload.warnings==["INPUT_REFUSED",Prefix(InputErrors(p)[0])])
  ensures r.Inside? ==> (r.payload.Accept? ==> r.payload.warnings==(var v:=Parse(p); (if |v.revisions|>0 then ["RENTAL_REVISION_APPLIED"] else []) +(if Clamped(v,v.tenor,true) then ["RENTAL_CLAMPED_FLOOR"] else []) +(if Clamped(v,v.tenor,false) then ["RENTAL_CLAMPED_CAP"] else []) +(if v.loss.NoneN? then [] else if v.fault then ["TOTAL_LOSS_WITH_FAULT"] else ["TOTAL_LOSS_NO_FAULT_RENT_STOPPED"]) +(if v.exception.SomeT? then ["INSURANCE_EXCEPTION_APPLIED"] else [])))
  ensures r.Inside? ==> (r.payload.Accept? ==> (forall i | 0<=i<|r.payload.rows| :: r.payload.rows[i].month==(var v:=Parse(p); i+1)))
  ensures r.Inside? ==> (r.payload.Accept? ==> (forall i | 0<=i<|r.payload.rows| :: r.payload.rows[i].bp==(var v:=Parse(p); if v.basis=="fixed" || i>=|v.path| then NoneN else SomeN(v.path[i]))))
  ensures r.Inside? ==> (r.payload.Accept? ==> (forall i | 0<=i<|r.payload.rows| :: r.payload.rows[i].floor==(var v:=Parse(p); v.basis!="fixed" && HalfEven(v.asset*(v.margin+Num(PerBp(v,i))))<v.floor)))
  ensures r.Inside? ==> (r.payload.Accept? ==> (forall i | 0<=i<|r.payload.rows| :: r.payload.rows[i].cap==(var v:=Parse(p); v.basis!="fixed" && v.floor<=HalfEven(v.asset*(v.margin+Num(PerBp(v,i)))) && v.cap<HalfEven(v.asset*(v.margin+Num(PerBp(v,i)))))))
  ensures r.Inside? ==> (r.payload.Accept? ==> (forall i | 0<=i<|r.payload.rows| :: r.payload.rows[i].maintenance==(var v:=Parse(p); v.maintenance)))
  ensures r.Inside? ==> (r.payload.Accept? ==> (forall i | 0<=i<|r.payload.rows| :: r.payload.rows[i].protection==(var v:=Parse(p); v.protection)))
  ensures r.Inside? ==> (r.payload.Accept? ==> (forall i | 0<=i<|r.payload.rows| :: r.payload.rows[i].rental==(var v:=Parse(p); if i+1 in v.revisions then v.revisions[i+1] else (if FloorHit(v,i) then v.floor else if CapHit(v,i) then v.cap else HalfEven(v.asset*(v.margin+Num(PerBp(v,i))))) +(if v.basis=="hybrid" then v.component else 0))))
  ensures r.Inside? ==> (r.payload.Accept? ==> (forall i | 0<=i<|r.payload.rows| :: r.payload.rows[i].due==(var v:=Parse(p); if v.loss.SomeN? && !v.fault && i+1>=v.loss.n then 0 else Rental(v,i))))
  ensures r.Inside? ==> (r.payload.Accept? ==> r.payload.totals.rental==(var v:=Parse(p); ListTotal(v,v.tenor,false)))
  ensures r.Inside? ==> (r.payload.Accept? ==> r.payload.totals.due==(var v:=Parse(p); ListTotal(v,v.tenor,true)))
  ensures r.Inside? ==> (r.payload.Accept? ==> r.payload.totals.maintenance==(var v:=Parse(p); v.maintenance*v.tenor))
  ensures r.Inside? ==> (r.payload.Accept? ==> r.payload.totals.protection==(var v:=Parse(p); v.protection*v.tenor))
  ensures r.Inside? ==> (r.payload.Accept? ==> (r.payload.loss.NoLoss? <==> Parse(p).loss.NoneN?))
  ensures r.Inside? ==> (r.payload.Accept? && r.payload.loss.Loss? && Parse(p).loss.SomeN? ==> r.payload.loss.month==Parse(p).loss.n)
  ensures r.Inside? ==> (r.payload.Accept? && r.payload.loss.Loss? && Parse(p).loss.SomeN? ==> r.payload.loss.fault==Parse(p).fault)
  ensures r.Inside? ==> (r.payload.Accept? && r.payload.loss.Loss? && Parse(p).loss.SomeN? ==> r.payload.loss.stops==!Parse(p).fault)
  ensures r.Inside? ==> (r.payload.Accept? && r.payload.loss.Loss? && Parse(p).loss.SomeN? ==> r.payload.loss.bearer==(if Parse(p).fault then "lessee" else "lessor"))
  ensures r.Inside? ==> (r.payload.Accept? && r.payload.loss.Loss? && Parse(p).loss.SomeN? ==> r.payload.loss.recovery==Parse(p).recovery)
  ensures r.Inside? ==> (r.payload.Accept? ==> r.payload.transfer.mode==Parse(p).mode)
  ensures r.Inside? ==> (r.payload.Accept? ==> r.payload.transfer.price==Parse(p).price)
  ensures r.Inside? ==> (r.payload.Accept? ==> r.payload.transfer.trigger==Parse(p).trigger)
  ensures r.Inside? ==> (r.payload.Accept? ==> r.payload.transfer.timing==(if Parse(p).mode=="conditional_hibah" then "when_condition_fulfilled" else "after_lease_expiry"))
  ensures r.Inside? ==> (r.payload.Accept? ==> r.payload.transfer.execution==(if Parse(p).mode=="sale" then "separate_sale_contract_after_expiry" else if Parse(p).mode=="conditional_hibah" then "conditional_hibah" else "separate_hibah_contract"))
  ensures r.Inside? ==> (r.payload.Accept? ==> r.payload.exception==Parse(p).exception)
  ensures r.Inside? ==> (r.payload.Accept? ==> r.payload.mutual==(Get(p,"mutual_revision_agreed")==B(true)))
{
  if LargeInput(p) { return Outside(InputWhole); }
  var e:=InputErrors(p);
  if |e|>0 {
    var code:=Prefix(e[0]);
    return Inside(Reject(true,e,SomeT(code),NoneT,NoneN,NoneN,NoneT,NoneT,[],["INPUT_REFUSED",code]));
  }
  var v:=Parse(p);
  var ts:=Totals(ListTotal(v,v.tenor,false),ListTotal(v,v.tenor,true),v.maintenance*v.tenor,v.protection*v.tenor);
  var payload:=Accept(true,[],NoneT,SomeT(Auth),SomeN(v.asset),SomeN(v.tenor),SomeT(v.basis),SomeT("half_even_to_minor_unit_per_month"),
    Schedule(v),Warnings(v),ts,LossOut(v),TransferOut(v),v.exception,v.mutual);
  if LargeTotals(payload.totals) { return Outside(DerivedAmount); }
  return Inside(payload);
}
method TwinComputeFull(p:J) returns(o:Result)
{
  o := TwinCompute(p);
}
method AssertSpec(p:J) {
  hide *;
  var r := TwinCompute(p);
  assert r==Outside(InputWhole) <==> LargeInput(p);
  assert (r==Outside(DerivedAmount)) <==> (!LargeInput(p) && |InputErrors(p)|==0 && (var v:=Parse(p); ListTotal(v,v.tenor,false)>9007199254740991 || ListTotal(v,v.tenor,true)>9007199254740991 || v.maintenance*v.tenor>9007199254740991 || v.protection*v.tenor>9007199254740991));
  assert r.Inside? ==> (r.payload.mark);
  assert r.Inside? ==> (r.payload.err==InputErrors(p));
  assert r.Inside? ==> (r.payload.Accept? <==> |InputErrors(p)|==0);
  assert r.Inside? ==> (r.payload.refusal==(if |InputErrors(p)|==0 then NoneT else SomeT(Prefix(InputErrors(p)[0]))));
  assert r.Inside? ==> (r.payload.authority==(if |InputErrors(p)|==0 then SomeT("bnm_malaysia") else NoneT));
  assert r.Inside? ==> (r.payload.asset==(if |InputErrors(p)|==0 then SomeN(Parse(p).asset) else NoneN));
  assert r.Inside? ==> (r.payload.tenor==(if |InputErrors(p)|==0 then SomeN(Parse(p).tenor) else NoneN));
  assert r.Inside? ==> (r.payload.basis==(if |InputErrors(p)|==0 then SomeT(Parse(p).basis) else NoneT));
  assert r.Inside? ==> (r.payload.rounding==(if |InputErrors(p)|==0 then SomeT("half_even_to_minor_unit_per_month") else NoneT));
  assert r.Inside? ==> (|r.payload.rows|==(if |InputErrors(p)|==0 then Parse(p).tenor else 0));
  assert r.Inside? ==> (r.payload.Reject? && |InputErrors(p)|>0 ==> r.payload.warnings==["INPUT_REFUSED",Prefix(InputErrors(p)[0])]);
  assert r.Inside? ==> (r.payload.Accept? ==> r.payload.warnings==(var v:=Parse(p); (if |v.revisions|>0 then ["RENTAL_REVISION_APPLIED"] else []) +(if Clamped(v,v.tenor,true) then ["RENTAL_CLAMPED_FLOOR"] else []) +(if Clamped(v,v.tenor,false) then ["RENTAL_CLAMPED_CAP"] else []) +(if v.loss.NoneN? then [] else if v.fault then ["TOTAL_LOSS_WITH_FAULT"] else ["TOTAL_LOSS_NO_FAULT_RENT_STOPPED"]) +(if v.exception.SomeT? then ["INSURANCE_EXCEPTION_APPLIED"] else [])));
  assert r.Inside? ==> (r.payload.Accept? ==> (forall i | 0<=i<|r.payload.rows| :: r.payload.rows[i].month==(var v:=Parse(p); i+1)));
  assert r.Inside? ==> (r.payload.Accept? ==> (forall i | 0<=i<|r.payload.rows| :: r.payload.rows[i].bp==(var v:=Parse(p); if v.basis=="fixed" || i>=|v.path| then NoneN else SomeN(v.path[i]))));
  assert r.Inside? ==> (r.payload.Accept? ==> (forall i | 0<=i<|r.payload.rows| :: r.payload.rows[i].floor==(var v:=Parse(p); v.basis!="fixed" && HalfEven(v.asset*(v.margin+Num(PerBp(v,i))))<v.floor)));
  assert r.Inside? ==> (r.payload.Accept? ==> (forall i | 0<=i<|r.payload.rows| :: r.payload.rows[i].cap==(var v:=Parse(p); v.basis!="fixed" && v.floor<=HalfEven(v.asset*(v.margin+Num(PerBp(v,i)))) && v.cap<HalfEven(v.asset*(v.margin+Num(PerBp(v,i)))))));
  assert r.Inside? ==> (r.payload.Accept? ==> (forall i | 0<=i<|r.payload.rows| :: r.payload.rows[i].maintenance==(var v:=Parse(p); v.maintenance)));
  assert r.Inside? ==> (r.payload.Accept? ==> (forall i | 0<=i<|r.payload.rows| :: r.payload.rows[i].protection==(var v:=Parse(p); v.protection)));
  assert r.Inside? ==> (r.payload.Accept? ==> (forall i | 0<=i<|r.payload.rows| :: r.payload.rows[i].rental==(var v:=Parse(p); if i+1 in v.revisions then v.revisions[i+1] else (if FloorHit(v,i) then v.floor else if CapHit(v,i) then v.cap else HalfEven(v.asset*(v.margin+Num(PerBp(v,i))))) +(if v.basis=="hybrid" then v.component else 0))));
  assert r.Inside? ==> (r.payload.Accept? ==> (forall i | 0<=i<|r.payload.rows| :: r.payload.rows[i].due==(var v:=Parse(p); if v.loss.SomeN? && !v.fault && i+1>=v.loss.n then 0 else Rental(v,i))));
  assert r.Inside? ==> (r.payload.Accept? ==> r.payload.totals.rental==(var v:=Parse(p); ListTotal(v,v.tenor,false)));
  assert r.Inside? ==> (r.payload.Accept? ==> r.payload.totals.due==(var v:=Parse(p); ListTotal(v,v.tenor,true)));
  assert r.Inside? ==> (r.payload.Accept? ==> r.payload.totals.maintenance==(var v:=Parse(p); v.maintenance*v.tenor));
  assert r.Inside? ==> (r.payload.Accept? ==> r.payload.totals.protection==(var v:=Parse(p); v.protection*v.tenor));
  assert r.Inside? ==> (r.payload.Accept? ==> (r.payload.loss.NoLoss? <==> Parse(p).loss.NoneN?));
  assert r.Inside? ==> (r.payload.Accept? && r.payload.loss.Loss? && Parse(p).loss.SomeN? ==> r.payload.loss.month==Parse(p).loss.n);
  assert r.Inside? ==> (r.payload.Accept? && r.payload.loss.Loss? && Parse(p).loss.SomeN? ==> r.payload.loss.fault==Parse(p).fault);
  assert r.Inside? ==> (r.payload.Accept? && r.payload.loss.Loss? && Parse(p).loss.SomeN? ==> r.payload.loss.stops==!Parse(p).fault);
  assert r.Inside? ==> (r.payload.Accept? && r.payload.loss.Loss? && Parse(p).loss.SomeN? ==> r.payload.loss.bearer==(if Parse(p).fault then "lessee" else "lessor"));
  assert r.Inside? ==> (r.payload.Accept? && r.payload.loss.Loss? && Parse(p).loss.SomeN? ==> r.payload.loss.recovery==Parse(p).recovery);
  assert r.Inside? ==> (r.payload.Accept? ==> r.payload.transfer.mode==Parse(p).mode);
  assert r.Inside? ==> (r.payload.Accept? ==> r.payload.transfer.price==Parse(p).price);
  assert r.Inside? ==> (r.payload.Accept? ==> r.payload.transfer.trigger==Parse(p).trigger);
  assert r.Inside? ==> (r.payload.Accept? ==> r.payload.transfer.timing==(if Parse(p).mode=="conditional_hibah" then "when_condition_fulfilled" else "after_lease_expiry"));
  assert r.Inside? ==> (r.payload.Accept? ==> r.payload.transfer.execution==(if Parse(p).mode=="sale" then "separate_sale_contract_after_expiry" else if Parse(p).mode=="conditional_hibah" then "conditional_hibah" else "separate_hibah_contract"));
  assert r.Inside? ==> (r.payload.Accept? ==> r.payload.exception==Parse(p).exception);
  assert r.Inside? ==> (r.payload.Accept? ==> r.payload.mutual==(Get(p,"mutual_revision_agreed")==B(true)));
}
lemma RoundWitness()
  ensures HalfEven(59999)==0 && HalfEven(60000)==0 && HalfEven(60001)==1
  ensures HalfEven(179999)==1 && HalfEven(180000)==2 && HalfEven(180001)==2
{
}
lemma LossWitness()
  ensures var v:=V([],120000,2,"fixed","sale",50,0,0,[],0,1,2,NoneT,SomeN(2),false,0,SomeN(1),NoneT,false,map[]);
    Rental(v,1)==50 && Due(v,0)==50 && Due(v,1)==0 && ListTotal(v,2,false)==100 && ListTotal(v,2,true)==50
{
}
lemma RevisionWitness()
  ensures var v:=V([],120000,2,"hybrid","sale",5,10,20,[0,30],2,0,1,NoneT,NoneN,false,0,SomeN(1),NoneT,true,map[2:=1]);
    Rental(v,0)==12 && FloorHit(v,0) && CapHit(v,1) && Rental(v,1)==1
{
}
