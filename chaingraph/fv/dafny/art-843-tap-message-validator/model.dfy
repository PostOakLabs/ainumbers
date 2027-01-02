// The JS bridge supplies primitive format matching, decimal index text,
// and JS string order. Schema decisions and result construction are here.
datatype J = JU | JN | JB(b: bool) | JInf(neg: bool) | JNaN | JNum(r: real)
  | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: seq<J>)
datatype Opt<T> = Nil | Some(x: T)
datatype Finding = Finding(path: string, code: string)
datatype Rejection = Rejection(reason: string, detail: string)
datatype Record = Record(index: int, message_type: Opt<string>, type_uri_form: Opt<string>,
  coverage: string, schema: Opt<string>, taip: Opt<string>, findings: seq<Finding>, signature_material: string, status: string)
datatype Thread = Thread(checked: bool, dangling_reply_indexes: seq<int>, missing_thid_indexes: seq<int>, duplicate_id_indexes: seq<int>)
datatype Output = Outside | Refused(status: string, reason: string, detail: string)
  | Report(status: string, taips_commit: string, message_count: int, messages: seq<Record>, thread: Thread,
      covered_types: seq<string>, signatures_verified: bool, identifiers_resolved: bool,
      counterparty_contacted: bool, compliance_determination: bool)
datatype Primitives = P(fmt: (string,string) -> bool, digits: int -> string, less: (string,string) -> bool)
function FindKey(ks: seq<string>,vs: seq<J>,k: string,i: nat): J
  decreases |ks|-i
{
  if i>=|ks| || i>=|vs| then JU else if ks[i]==k then vs[i] else FindKey(ks,vs,k,i+1)
}
function Get(j: J, k: string): J { if j.JO? then FindKey(j.keys,j.v,k,0) else JU }
function Keys(j: J): seq<string> { if j.JO? then j.keys else [] }
predicate Missing(j: J) { j.JU? || j.JN? }
function Msgs(pp: J): seq<J> { var v := Get(pp,"messages"); if v.JA? then v.a else [] }
function At(p: string, i: int, js: Primitives): string { p + "[" + js.digits(i) + "]" }
function Seg(k: string, js: Primitives): string { if js.fmt("safeKey",k) then k else "(key)" }
function Child(p: string, k: string, js: Primitives): string { (if p != "" then p+"." else "")+Seg(k,js) }
function Header(): seq<string> { ["@context","id","type","thid","from","to","created_time","expires_time","please_ack","ack","body","attachments"] }
function Signatures(): seq<string> { ["signature","signatures","protected","jws"] }
function Names(): seq<string> { ["Transfer","Payment","Authorize","Reject","Settle","Cancel","Revert"] }
function Hdr(): string { "https://tap.rsvp/schema/1.0#" }
function Ctx(): string { "https://tap.rsvp/schema/1.0" }
function Legacy(): string { "https://taprsvp.com/034.56.789/protocols/transaction-authorization-protocol/1.0/" }
function TypeName(v: J): Opt<string> {
  if !v.JS? then Nil
  else if v.s == Hdr()+"Transfer" || v.s == Legacy()+"transfer" then Some("Transfer")
  else if v.s == Hdr()+"Payment" then Some("Payment")
  else if v.s == Hdr()+"Authorize" then Some("Authorize")
  else if v.s == Hdr()+"Reject" then Some("Reject")
  else if v.s == Hdr()+"Settle" then Some("Settle")
  else if v.s == Hdr()+"Cancel" || v.s == Legacy()+"cancel" then Some("Cancel")
  else if v.s == Hdr()+"Revert" then Some("Revert") else Nil
}
function LowerName(t: string): string {
  if t=="Transfer" then "transfer" else if t=="Payment" then "payment"
  else if t=="Authorize" then "authorize" else if t=="Reject" then "reject"
  else if t=="Settle" then "settle" else if t=="Cancel" then "cancel" else "revert"
}
function Code(p: string, c: string): seq<Finding> { [Finding(p,c)] }
function Ref(r: string, p: string): Opt<Rejection> { Some(Rejection(r,p)) }
function First(a: Opt<Rejection>, b: Opt<Rejection>): Opt<Rejection> { if a.Some? then a else b }
function MissingAt(v: J,p: string): seq<Finding> { if Missing(v) then Code(p,"MISSING_REQUIRED") else [] }
predicate Match(f: string,v: J,js: Primitives) { v.JS? && js.fmt(f,v.s) }
function Fmt(f: string,v: J,p: string,js: Primitives): seq<Finding> {
  if !v.JS? then Code(p,"WRONG_TYPE") else if !js.fmt(f,v.s) then Code(p,"BAD_FORMAT") else []
}
function OptionalFmt(f: string,v: J,p: string,js: Primitives): seq<Finding> {
  if v.JU? then [] else Fmt(f,v,p,js)
}
function ListFmt(a: seq<J>, i: nat, f: string, p: string, js: Primitives): seq<Finding>
  decreases |a|-i
{
  if i>=|a| then [] else Fmt(f,a[i],At(p,i,js),js)+ListFmt(a,i+1,f,p,js)
}
function List(v: J,f: string,p: string,requiredItem: bool,js: Primitives): seq<Finding> {
  if !v.JA? then Code(p,"WRONG_TYPE") else if requiredItem && |v.a|==0 then Code(p,"MIN_ITEMS") else ListFmt(v.a,0,f,p,js)
}
predicate Marker(v: J,js: Primitives) { v.JS? && (v.s == "SYNTHETIC" || js.fmt("syntheticMarker",v.s)) }
function FreeFind(v: J,p: string): seq<Finding> { if !v.JS? then Code(p,"WRONG_TYPE") else [] }
function FreeRef(v: J,p: string,js: Primitives): Opt<Rejection> {
  if v.JS? && !Marker(v,js) then Ref("free_text_leaf_refused",p) else Nil
}
predicate Leaf(v: J,k: string,js: Primitives) { Marker(v,js) || (v.JS? && js.fmt("ivms:"+k,v.s)) }
predicate Skeleton(v: J,k: string,fuel: nat,js: Primitives)
  decreases fuel, 1
{
  if fuel==0 then false
  else if v.JA? then SkeletonItems(v.a,0,k,fuel-1,js)
  else if v.JO? then SkeletonFields(v,v.keys,0,fuel-1,js)
  else Leaf(v,k,js)
}
predicate SkeletonItems(a: seq<J>,i: nat,k: string,fuel: nat,js: Primitives)
  decreases fuel, 2, |a|-i
{
  i>=|a| || (Skeleton(a[i],k,fuel,js) && SkeletonItems(a,i+1,k,fuel,js))
}
predicate SkeletonFields(v: J,ks: seq<string>,i: nat,fuel: nat,js: Primitives)
  decreases fuel, 2, |ks|-i
{
  i>=|ks| || (Skeleton(Get(v,ks[i]),ks[i],fuel,js) && SkeletonFields(v,ks,i+1,fuel,js))
}
function SkeletonRef(v: J,k: string,p: string,r: string,js: Primitives): Opt<Rejection> {
  if Skeleton(v,k,9,js) then Nil else Ref(r,p)
}
function ExtrasRef(v: J,ks: seq<string>,known: seq<string>,p: string,js: Primitives): Opt<Rejection>
  decreases |ks|
{
  if |ks|==0 then Nil else
    var k := ks[0];
    var a := if k in known then Nil else SkeletonRef(Get(v,k),k,Child(p,k,js),"free_text_leaf_refused",js);
    if a.Some? then a else ExtrasRef(v,ks[1..],known,p,js)
}

datatype Scan = Scan(left: int, error: Opt<Rejection>)
opaque function InputScan(v: J,p: string,fuel: nat,left: int,js: Primitives): Scan
  decreases fuel, 1
{
  if fuel == 0 then Scan(left,Ref("input_hash_limit_refused",p+": too_deep"))
  else if left <= 0 then Scan(left,Ref("input_hash_limit_refused",p+": too_many_values"))
  else if v.JInf? || v.JNaN? then Scan(left-1,Ref("unsafe_number_refused",p+": non_finite"))
  else if v.JNum? && v.r == (v.r.Floor as real) && (v.r > 9007199254740991.0 || v.r < -9007199254740991.0) then
    Scan(left-1,Ref("unsafe_number_refused",p+": unsafe_integer"))
  else if v.JO? then ScanChildren(v,v.keys,0,|v.keys|,p,fuel-1,left-1,js)
  else if v.JA? then ScanChildren(v,[],0,|v.a|,p,fuel-1,left-1,js)
  else Scan(left-1,Nil)
}
function ScanChildren(v: J,ks: seq<string>,i: nat,n: nat,p: string,fuel: nat,left: int,js: Primitives): Scan
  decreases fuel, 2, n-i
{
  if i>=n then Scan(left,Nil)
  else if n-i==1 then
    var x := if v.JA? && i<|v.a| then v.a[i] else if v.JO? && i<|v.v| then v.v[i] else JU;
    var path := if v.JA? then At(p,i,js) else if i<|ks| then Child(p,ks[i],js) else p;
    InputScan(x,path,fuel,left,js)
  else
    var mid := i+(n-i)/2;
    var a := ScanChildren(v,ks,i,mid,p,fuel,left,js);
    if a.error.Some? then a else ScanChildren(v,ks,mid,n,p,fuel,a.left,js)
}
function PartyKeys(agent: bool): seq<string> {
  ["@id","@type","lei:leiCode","name","nameHash","ivms101","mcc","url","logo","description","email","telephone"]+
    (if agent then ["role","for","policies"] else [])
}
function PartyId(v: J,p: string,agent: bool,js: Primitives): seq<Finding> {
  if Missing(v) then Code(p,"MISSING_REQUIRED") else Fmt(if agent then "did" else "didOrIri",v,p,js)
}
function PartyType(v: J,p: string,agent: bool,js: Primitives): seq<Finding> {
  if v.JU? then [] else if !v.JS? then Code(p,"WRONG_TYPE")
  else if v.s != (if agent then "Agent" else "Party") && !js.fmt("uri",v.s) then Code(p,"BAD_FORMAT") else []
}
function FreeFields(v: J,ks: seq<string>,p: string): seq<Finding>
  decreases |ks|
{
  if |ks|==0 then [] else
    var x := Get(v,ks[0]); (if x.JU? then [] else FreeFind(x,p+"."+ks[0]))+FreeFields(v,ks[1..],p)
}
function FreeFieldsRef(v: J,ks: seq<string>,p: string,js: Primitives): Opt<Rejection>
  decreases |ks|
{
  if |ks|==0 then Nil else
    var a := FreeRef(Get(v,ks[0]),p+"."+ks[0],js);
    if a.Some? then a else FreeFieldsRef(v,ks[1..],p,js)
}
function FreePartyKeys(): seq<string> { ["name","description","email","telephone"] }
function ForFind(v: J,p: string,js: Primitives): seq<Finding> {
  if v.JA? then List(v,"did",p,true,js) else OptionalFmt("did",v,p,js)
}
opaque function PartyFind(v: J,p: string,agent: bool,js: Primitives): seq<Finding> {
  if !v.JO? then Code(p,"WRONG_TYPE") else
    PartyId(Get(v,"@id"),p+".@id",agent,js)+PartyType(Get(v,"@type"),p+".@type",agent,js)+
    OptionalFmt("lei",Get(v,"lei:leiCode"),p+".lei:leiCode",js)+OptionalFmt("base64",Get(v,"nameHash"),p+".nameHash",js)+
    OptionalFmt("mcc",Get(v,"mcc"),p+".mcc",js)+OptionalFmt("uri",Get(v,"url"),p+".url",js)+OptionalFmt("uri",Get(v,"logo"),p+".logo",js)+
    FreeFields(v,FreePartyKeys(),p)+(if !Get(v,"ivms101").JU? && !Get(v,"ivms101").JO? then Code(p+".ivms101","WRONG_TYPE") else [])+
    (if !agent then [] else OptionalFmt("role",Get(v,"role"),p+".role",js)+ForFind(Get(v,"for"),p+".for",js))
}
opaque function PartyRef(v: J,p: string,agent: bool,js: Primitives): Opt<Rejection> {
  if !v.JO? then Nil else
    var a := FreeFieldsRef(v,FreePartyKeys(),p,js);
    var iv := Get(v,"ivms101");
    if a.Some? then a
    else if iv.JO? && !Skeleton(iv,"ivms101",9,js) then Ref("ivms101_non_skeleton_leaf_refused",p+".ivms101")
    else if agent && !Get(v,"policies").JU? then Ref("uncovered_subtree_refused",p+".policies")
    else ExtrasRef(v,Keys(v),PartyKeys(agent),p,js)
}
function AgentsFind(a: seq<J>,i: nat,p: string,js: Primitives): seq<Finding>
  decreases |a|-i
{
  if i>=|a| then [] else PartyFind(a[i],At(p,i,js),true,js)+AgentsFind(a,i+1,p,js)
}
function AgentsRef(a: seq<J>,i: nat,p: string,js: Primitives): Opt<Rejection>
  decreases |a|-i
{
  if i>=|a| then Nil else
    var r := PartyRef(a[i],At(p,i,js),true,js); if r.Some? then r else AgentsRef(a,i+1,p,js)
}
function RequiredFmt(v: J,p: string,f: string,js: Primitives): seq<Finding> {
  if Missing(v) then Code(p,"MISSING_REQUIRED") else Fmt(f,v,p,js)
}
function ConstFind(v: J,c: string,p: string): seq<Finding> {
  if !v.JS? then Code(p,"WRONG_TYPE") else if v.s != c then Code(p,"BAD_CONST") else []
}
function RateFind(v: J,p: string): seq<Finding> {
  if v.JU? then [] else if !v.JNum? then Code(p,"WRONG_TYPE") else if v.r<=0.0 then Code(p,"BAD_FORMAT") else []
}
function Ld(): map<string,string> { map["@context":="const-context","@type":="const-type"] }
opaque function Props(t: string): map<string,string> {
  if t=="Transfer" then map["@context":="any","@type":="any","asset":="caip19","assetId":="caip220","amount":="amount",
    "settlementAddress":="settlementAddress","originator":="party","beneficiary":="party","agents":="agents","constraints":="uncovered",
    "purpose":="free","memo":="free","exchangeRate":="exchangeRate","transactionValue":="transactionValue"]
  else if t=="Cancel" then map["@context":="any","@type":="any","reason":="free","reasonCode":="free","by":="did","details":="freeobj","timestamp":="dateTime"]
  else Ld() + (if t=="Payment" then map["asset":="caip19","currency":="ccy","supportedAssets":="asset-list",
    "fallbackSettlementAddresses":="address-list","expiry":="dateTime","amount":="amount","invoice":="invoice","policies":="uncovered",
    "customer":="party","merchant":="party","agents":="agents"]
  else if t=="Authorize" then map["settlementAddress":="settlementAddress","settlementAsset":="caip19","amount":="amount","expiry":="dateTime"]
  else if t=="Reject" then map["reason":="free","code":="code4"]
  else if t=="Settle" then map["settlementAddress":="settlementAddress","settlementId":="settleId","amount":="amount"]
  else map["settlementAddress":="settlementAddress","reason":="free"])
}
function Required(t: string): seq<string> {
  if t=="Transfer" then ["asset","amount","settlementAddress","agents"]
  else if t=="Cancel" then ["reason","by"]
  else ["@context","@type"]+(if t=="Payment" then ["amount","merchant","agents"]
    else if t=="Settle" then ["settlementAddress"] else if t=="Revert" then ["settlementAddress","reason"] else [])
}
opaque function FieldFind(f: string,v: J,p: string,t: string,js: Primitives): seq<Finding> {
  if f=="any" || f=="uncovered" then []
  else if f=="free" then FreeFind(v,p)
  else if f=="const-context" then ConstFind(v,Ctx(),p)
  else if f=="const-type" then ConstFind(v,Hdr()+t,p)
  else if f=="party" then PartyFind(v,p,false,js)
  else if f=="agents" then
    if !v.JA? then Code(p,"WRONG_TYPE") else if |v.a|==0 then Code(p,"MIN_ITEMS") else AgentsFind(v.a,0,p,js)
  else if f=="asset-list" || f=="address-list" then List(v,if f=="asset-list" then "caip19" else "settlementAddress",p,false,js)
  else if f=="invoice" then (if v.JS? then Fmt("uri",v,p,js) else [])
  else if f=="freeobj" then (if !v.JO? then Code(p,"WRONG_TYPE") else [])
  else if f=="exchangeRate" then (if !v.JO? then Code(p,"WRONG_TYPE") else (RateFind(Get(v,"rate"),p+".rate")+
    OptionalFmt("ccy",Get(v,"from"),p+".from",js)+OptionalFmt("ccy",Get(v,"to"),p+".to",js)))
  else if f=="transactionValue" then (if !v.JO? then Code(p,"WRONG_TYPE") else
    RequiredFmt(Get(v,"amount"),p+".amount","amount",js)+RequiredFmt(Get(v,"currency"),p+".currency","ccy",js))
  else Fmt(f,v,p,js)
}
opaque function FieldRef(f: string,v: J,p: string,js: Primitives): Opt<Rejection> {
  if f=="any" && !Match("uri",v,js) then SkeletonRef(v,p,p,"free_text_leaf_refused",js)
  else if f=="free" then FreeRef(v,p,js)
  else if f=="party" then PartyRef(v,p,false,js)
  else if f=="agents" && v.JA? then AgentsRef(v.a,0,p,js)
  else if f=="uncovered" || (f=="invoice" && !v.JS?) then Ref("uncovered_subtree_refused",p)
  else if f=="freeobj" && v.JO? then SkeletonRef(v,"details",p,"free_text_leaf_refused",js)
  else if f=="exchangeRate" && v.JO? then ExtrasRef(v,Keys(v),["rate","from","to"],p,js)
  else if f=="transactionValue" && v.JO? then ExtrasRef(v,Keys(v),["amount","currency"],p,js)
  else Nil
}
function MissingFields(v: J,ks: seq<string>): seq<Finding>
  decreases |ks|
{
  if |ks|==0 then [] else MissingAt(Get(v,ks[0]),"body."+ks[0])+MissingFields(v,ks[1..])
}
predicate PaymentChoice(t: string,b: J) { t=="Payment" && Get(b,"asset").JU? == Get(b,"currency").JU? }
function BodyKeysFind(v: J,ks: seq<string>,props: map<string,string>,t: string,js: Primitives): seq<Finding>
  decreases |ks|
{
  if |ks|==0 then [] else
    var k := ks[0]; ((if k in props then FieldFind(props[k],Get(v,k),Child("body",k,js),t,js) else [])+
      BodyKeysFind(v,ks[1..],props,t,js))
}
function BodyKeysRef(v: J,ks: seq<string>,props: map<string,string>,js: Primitives): Opt<Rejection>
  decreases |ks|
{
  if |ks|==0 then Nil else
    var k := ks[0]; var r := if k in props then FieldRef(props[k],Get(v,k),Child("body",k,js),js) else Nil;
    if r.Some? then r else BodyKeysRef(v,ks[1..],props,js)
}
function BodyExtrasRef(v: J,ks: seq<string>,props: map<string,string>,js: Primitives): Opt<Rejection>
  decreases |ks|
{
  if |ks|==0 then Nil else
    var k := ks[0]; var r := if k in props then Nil else SkeletonRef(Get(v,k),k,Child("body",k,js),"free_text_leaf_refused",js);
    if r.Some? then r else BodyExtrasRef(v,ks[1..],props,js)
}
function KnownBodyFind(b: J,t: string,js: Primitives): seq<Finding> {
  if Missing(b) then Code("body","MISSING_REQUIRED") else if !b.JO? then Code("body","WRONG_TYPE") else
    MissingFields(b,Required(t))+(if PaymentChoice(t,b) then Code("body","ONE_OF_VIOLATION") else [])+
      BodyKeysFind(b,Keys(b),Props(t),t,js)
}
opaque function ContentRef(b: J,t: Opt<string>,js: Primitives): Opt<Rejection> {
  if t.Nil? then (if b.JU? then Nil else SkeletonRef(b,"body","body","uncovered_subtree_refused",js))
  else if !b.JO? then Nil else
    var props := Props(t.x); var r := BodyKeysRef(b,Keys(b),props,js);
    if r.Some? then r else BodyExtrasRef(b,Keys(b),props,js)
}
function Attach(v: J): seq<Finding> { if !v.JU? && !v.JA? then Code("attachments","WRONG_TYPE") else [] }
predicate NonemptyArray(v: J) { v.JA? && |v.a|>0 }
function TypeFind(v: J,t: Opt<string>,js: Primitives): seq<Finding> {
  if Missing(v) then Code("type","MISSING_REQUIRED") else if !v.JS? then Code("type","WRONG_TYPE")
  else if t.Nil? && !js.fmt("typeUri",v.s) then Code("type","BAD_FORMAT") else []
}
opaque function HeaderFind(m: J,t: Opt<string>,js: Primitives): seq<Finding> {
  var ack := Get(m,"ack"); var to := Get(m,"to"); var yes := Get(m,"please_ack");
  RequiredFmt(Get(m,"id"),"id","uuid",js)+TypeFind(Get(m,"type"),t,js)+OptionalFmt("uuid",Get(m,"thid"),"thid",js)+
  OptionalFmt("did",Get(m,"from"),"from",js)+(if to.JU? then [] else List(to,"did","to",true,js))+
  OptionalFmt("dateTime",Get(m,"created_time"),"created_time",js)+OptionalFmt("dateTime",Get(m,"expires_time"),"expires_time",js)+
  (if !yes.JU? && !yes.JB? then Code("please_ack","WRONG_TYPE") else [])+
  (if ack.JU? then [] else List(ack,"uuid","ack",false,js))+Attach(Get(m,"attachments"))
}
function MessageRef(m: J,js: Primitives): Opt<Rejection> {
  if NonemptyArray(Get(m,"attachments")) then Ref("uncovered_subtree_refused","attachments") else
    var a := ExtrasRef(m,Keys(m),Header()+Signatures(),"",js);
    if a.Some? then a else ContentRef(Get(m,"body"),TypeName(Get(m,"type")),js)
}
opaque function FirstMessageRef(a: seq<J>,i: nat,js: Primitives): Opt<Rejection>
  decreases |a|-i
{
  if i>=|a| then Nil else if !a[i].JO? then Ref("message_not_object","message "+js.digits(i)) else
    var r := MessageRef(a[i],js);
    if r.Some? then Ref(r.x.reason,"message "+js.digits(i)+" at "+r.x.detail) else FirstMessageRef(a,i+1,js)
}
predicate Less(a: Finding,b: Finding,js: Primitives) { js.less(a.path,b.path) || (a.path==b.path && js.less(a.code,b.code)) }
function Merge(a: seq<Finding>, b: seq<Finding>,js: Primitives): seq<Finding>
  decreases |a|+|b|
{
  if |a|==0 then b else if |b|==0 then a
  else if Less(b[0],a[0],js) then [b[0]]+Merge(a,b[1..],js) else [a[0]]+Merge(a[1..],b,js)
}
opaque function Ordered(a: seq<Finding>,js: Primitives): seq<Finding>
  decreases |a|
{
  if |a|<=1 then a else var mid:=|a|/2; Merge(Ordered(a[..mid],js),Ordered(a[mid..],js),js)
}
function UriForm(v: J,t: Opt<string>): Opt<string> {
  if t.Nil? then Nil else if v==JS(Hdr()+t.x) then Some("header_pattern") else Some("schema_const")
}
function Schema(t: Opt<string>): Opt<string> { if t.Nil? then Nil else Some("schemas/messages/"+LowerName(t.x)+".json") }
function Taip(t: Opt<string>): Opt<string> {
  if t.Nil? then Nil else Some(if t.x=="Transfer" then "TAIP-3" else if t.x=="Payment" then "TAIP-14" else "TAIP-4")
}
predicate MarkerPresent(m: J) { exists k <- Signatures() :: k in Keys(m) }
function ReportFind(m: J, t: Opt<string>,js: Primitives): seq<Finding> {
  Ordered(HeaderFind(m,t,js)+(if t.Nil? then [] else KnownBodyFind(Get(m,"body"),t.x,js)),js)
}
function Row(m: J,i: int,js: Primitives): Record {
  var v := Get(m,"type"); var t := TypeName(v); var f := ReportFind(m,t,js);
  Record(i,t,UriForm(v,t),if t.Nil? then "not_covered" else "covered",Schema(t),Taip(t),f,
    if MarkerPresent(m) then "present_not_verified" else "absent",
    if t.Nil? then "not_covered" else if |f|==0 then "no_findings" else "findings")
}
predicate Seen(a: seq<J>,i: int,v: J) { exists j | 0<=j<i && j<|a| :: Get(a[j],"id")==v }
predicate Dangling(a: seq<J>,i: int) requires 0<=i<|a| {
  var v := Get(a[i],"thid"); v.JS? && !Seen(a,i,v) && v!=Get(a[i],"id")
}
predicate WithoutThid(m: J) {
  var t := TypeName(Get(m,"type")); Missing(Get(m,"thid")) && t.Some? && t.x!="Transfer" && t.x!="Payment"
}
predicate Duplicate(a: seq<J>,i: int) requires 0<=i<|a| { var v:=Get(a[i],"id"); v.JS? && Seen(a,i,v) }
function Indexes(n: nat,i: nat,p: int -> bool): seq<int>
  decreases n-i
{
  if i>=n then [] else (if p(i) then [i] else [])+Indexes(n,i+1,p)
}
function Ds(a: seq<J>): seq<int> { Indexes(|a|,0,i => 0<=i<|a| && Dangling(a,i)) }
function Ms(a: seq<J>): seq<int> { Indexes(|a|,0,i => 0<=i<|a| && WithoutThid(a[i])) }
function Dups(a: seq<J>): seq<int> { Indexes(|a|,0,i => 0<=i<|a| && Duplicate(a,i)) }
function Commit(): string { "c160ae573a981828b5f8d589cda0493b04bdda95" }
predicate ShortList(pp: J) { |Msgs(pp)|==0 }
predicate LongList(pp: J) { |Msgs(pp)|>32 }
predicate Eligible(pp: J) { !ShortList(pp) && !LongList(pp) }
function ScanPp(pp: J,js: Primitives): Scan { InputScan(pp,"pp",504,199000,js) }
predicate TooLargeForProof(h: Scan) { h.left < 197976 }
function RefResult(r: Rejection): Output { Refused("refused",r.reason,r.detail) }
method TwinCompute(pp: J, js: Primitives) returns (o: Output)
  ensures o.Outside? <==> ScanPp(pp,js).error.Nil? && Eligible(pp) && TooLargeForProof(ScanPp(pp,js))
  ensures o.Refused? ==> o.status=="refused"
  ensures o.Report? ==> o.status=="report"
  ensures ScanPp(pp,js).error.Some? ==> o.Refused? && o.reason==ScanPp(pp,js).error.x.reason && o.detail==ScanPp(pp,js).error.x.detail
  ensures ScanPp(pp,js).error.Nil? && ShortList(pp) ==> o.Refused? && o.reason=="messages_missing" && o.detail=="messages must be a non-empty array"
  ensures ScanPp(pp,js).error.Nil? && LongList(pp) ==> o.Refused? && o.reason=="messages_too_many" && o.detail=="at most 32 messages"
  ensures ScanPp(pp,js).error.Nil? && Eligible(pp) && !TooLargeForProof(ScanPp(pp,js)) && FirstMessageRef(Msgs(pp),0,js).Some? ==> o.Refused? && o.reason==FirstMessageRef(Msgs(pp),0,js).x.reason && o.detail==FirstMessageRef(Msgs(pp),0,js).x.detail
  ensures ScanPp(pp,js).error.Nil? && Eligible(pp) && !TooLargeForProof(ScanPp(pp,js)) && FirstMessageRef(Msgs(pp),0,js).Nil? ==> o.Report?
  ensures o.Report? ==> o.taips_commit == "c160ae573a981828b5f8d589cda0493b04bdda95"
  ensures o.Report? ==> o.message_count==|Msgs(pp)|
  ensures o.Report? ==> |o.messages|==|Msgs(pp)|
  ensures o.Report? ==> forall i | 0<=i<|o.messages| && i<|Msgs(pp)| :: o.messages[i].index==i
  ensures o.Report? ==> forall i | 0<=i<|o.messages| && i<|Msgs(pp)| :: o.messages[i].message_type==TypeName(Get(Msgs(pp)[i],"type"))
  ensures o.Report? ==> forall i | 0<=i<|o.messages| && i<|Msgs(pp)| :: o.messages[i].type_uri_form==UriForm(Get(Msgs(pp)[i],"type"),o.messages[i].message_type)
  ensures o.Report? ==> forall i | 0<=i<|o.messages| :: o.messages[i].coverage==(if o.messages[i].message_type.Nil? then "not_covered" else "covered")
  ensures o.Report? ==> forall i | 0<=i<|o.messages| :: o.messages[i].schema==Schema(o.messages[i].message_type)
  ensures o.Report? ==> forall i | 0<=i<|o.messages| :: o.messages[i].taip==Taip(o.messages[i].message_type)
  ensures o.Report? ==> forall i | 0<=i<|o.messages| && i<|Msgs(pp)| :: o.messages[i].findings==Ordered(HeaderFind(Msgs(pp)[i],o.messages[i].message_type,js)+(if o.messages[i].message_type.Nil? then [] else KnownBodyFind(Get(Msgs(pp)[i],"body"),o.messages[i].message_type.x,js)),js)
  ensures o.Report? ==> forall i | 0<=i<|o.messages| && i<|Msgs(pp)| :: o.messages[i].signature_material==(if MarkerPresent(Msgs(pp)[i]) then "present_not_verified" else "absent")
  ensures o.Report? ==> forall i | 0<=i<|o.messages| :: o.messages[i].status==(if o.messages[i].message_type.Nil? then "not_covered" else if |o.messages[i].findings|==0 then "no_findings" else "findings")
  ensures o.Report? ==> o.thread.checked==(|Msgs(pp)|>1)
  ensures o.Report? ==> o.thread.dangling_reply_indexes==(if |Msgs(pp)|>1 then Ds(Msgs(pp)) else [])
  ensures o.Report? ==> o.thread.missing_thid_indexes==(if |Msgs(pp)|>1 then Ms(Msgs(pp)) else [])
  ensures o.Report? ==> o.thread.duplicate_id_indexes==Dups(Msgs(pp))
  ensures o.Report? ==> o.covered_types==["Transfer","Payment","Authorize","Reject","Settle","Cancel","Revert"]
  ensures o.Report? ==> !o.signatures_verified
  ensures o.Report? ==> !o.identifiers_resolved
  ensures o.Report? ==> !o.counterparty_contacted
  ensures o.Report? ==> !o.compliance_determination
{
  var h := ScanPp(pp,js);
  if h.error.Some? { return RefResult(h.error.x); }
  var a := Msgs(pp);
  if |a|==0 { return Refused("refused","messages_missing","messages must be a non-empty array"); }
  if |a|>32 { return Refused("refused","messages_too_many","at most 32 messages"); }
  if h.left<197976 { return Outside; }
  var r := FirstMessageRef(a,0,js);
  if r.Some? { return RefResult(r.x); }
  var rows := seq(|a|,i requires 0<=i<|a| => Row(a[i],i,js));
  var multi := |a|>1;
  var th := Thread(multi,if multi then Ds(a) else [],if multi then Ms(a) else [],Dups(a));
  return Report("report",Commit(),|a|,rows,th,Names(),false,false,false,false);
}

lemma ExamplePaymentChoice()
  ensures PaymentChoice("Payment", JO(["asset","currency"],[JN,JS("USD")]))
  ensures !PaymentChoice("Payment", JO(["currency"],[JS("USD")]))
  ensures RateFind(JNum(0.0),"body.exchangeRate.rate")==[Finding("body.exchangeRate.rate","BAD_FORMAT")]
  ensures RateFind(JNum(1.0),"body.exchangeRate.rate")==[]
{
}
lemma ExampleRefusalBudgets(p: string, js: Primitives)
  ensures InputScan(JInf(false),p,0,0,js).error==Some(Rejection("input_hash_limit_refused",p+": too_deep"))
  ensures InputScan(JInf(true),p,1,0,js).error==Some(Rejection("input_hash_limit_refused",p+": too_many_values"))
  ensures InputScan(JInf(false),p,1,1,js).error==Some(Rejection("unsafe_number_refused",p+": non_finite"))
  ensures InputScan(JNum(9007199254740992.0),p,1,1,js).error==Some(Rejection("unsafe_number_refused",p+": unsafe_integer"))
  ensures InputScan(JNum(9007199254740991.0),p,1,1,js).error==Nil
{
  reveal InputScan();
}

lemma ExampleHeaders(js: Primitives)
  ensures HeaderFind(JO(["attachments","to"],[JB(false),JA([])]),Nil,js)==
    [Finding("id","MISSING_REQUIRED"),Finding("type","MISSING_REQUIRED"),Finding("to","MIN_ITEMS"),Finding("attachments","WRONG_TYPE")]
{
  reveal HeaderFind();
  assert Get(JO(["attachments","to"],[JB(false),JA([])]),"to")==JA([]) by { reveal FindKey(); }
}
lemma ExampleRefusalOrder(js: Primitives)
  ensures MessageRef(JO(["attachments","extra"],[JA([JN]),JN]),js)==Some(Rejection("uncovered_subtree_refused","attachments"))
  ensures FirstMessageRef([JN],0,js)==Some(Rejection("message_not_object","message "+js.digits(0)))
{
  reveal FirstMessageRef();
}
lemma ExampleBodyRules(js: Primitives)
  ensures KnownBodyFind(JN,"Transfer",js)==[Finding("body","MISSING_REQUIRED")]
  ensures FieldFind("agents",JA([]),"body.agents","Transfer",js)==[Finding("body.agents","MIN_ITEMS")]
  ensures FieldFind("const-context",JB(false),"body.@context","Payment",js)==[Finding("body.@context","WRONG_TYPE")]
  ensures FieldRef("uncovered",JN,"body.policies",js)==Some(Rejection("uncovered_subtree_refused","body.policies"))
{
  reveal FieldFind();
  reveal FieldRef();
}

method AssertSpec(pp: J, js: Primitives)
{
  hide *;
  var o := TwinCompute(pp, js);
  assert o.Outside? <==> ScanPp(pp,js).error.Nil? && Eligible(pp) && TooLargeForProof(ScanPp(pp,js));
  assert o.Refused? ==> o.status=="refused";
  assert o.Report? ==> o.status=="report";
  assert ScanPp(pp,js).error.Some? ==> o.Refused? && o.reason==ScanPp(pp,js).error.x.reason && o.detail==ScanPp(pp,js).error.x.detail;
  assert ScanPp(pp,js).error.Nil? && ShortList(pp) ==> o.Refused? && o.reason=="messages_missing" && o.detail=="messages must be a non-empty array";
  assert ScanPp(pp,js).error.Nil? && LongList(pp) ==> o.Refused? && o.reason=="messages_too_many" && o.detail=="at most 32 messages";
  assert ScanPp(pp,js).error.Nil? && Eligible(pp) && !TooLargeForProof(ScanPp(pp,js)) && FirstMessageRef(Msgs(pp),0,js).Some? ==> o.Refused? && o.reason==FirstMessageRef(Msgs(pp),0,js).x.reason && o.detail==FirstMessageRef(Msgs(pp),0,js).x.detail;
  assert ScanPp(pp,js).error.Nil? && Eligible(pp) && !TooLargeForProof(ScanPp(pp,js)) && FirstMessageRef(Msgs(pp),0,js).Nil? ==> o.Report?;
  assert o.Report? ==> o.taips_commit == "c160ae573a981828b5f8d589cda0493b04bdda95";
  assert o.Report? ==> o.message_count==|Msgs(pp)|;
  assert o.Report? ==> |o.messages|==|Msgs(pp)|;
  assert o.Report? ==> forall i | 0<=i<|o.messages| && i<|Msgs(pp)| :: o.messages[i].index==i;
  assert o.Report? ==> forall i | 0<=i<|o.messages| && i<|Msgs(pp)| :: o.messages[i].message_type==TypeName(Get(Msgs(pp)[i],"type"));
  assert o.Report? ==> forall i | 0<=i<|o.messages| && i<|Msgs(pp)| :: o.messages[i].type_uri_form==UriForm(Get(Msgs(pp)[i],"type"),o.messages[i].message_type);
  assert o.Report? ==> forall i | 0<=i<|o.messages| :: o.messages[i].coverage==(if o.messages[i].message_type.Nil? then "not_covered" else "covered");
  assert o.Report? ==> forall i | 0<=i<|o.messages| :: o.messages[i].schema==Schema(o.messages[i].message_type);
  assert o.Report? ==> forall i | 0<=i<|o.messages| :: o.messages[i].taip==Taip(o.messages[i].message_type);
  assert o.Report? ==> forall i | 0<=i<|o.messages| && i<|Msgs(pp)| :: o.messages[i].findings==Ordered(HeaderFind(Msgs(pp)[i],o.messages[i].message_type,js)+(if o.messages[i].message_type.Nil? then [] else KnownBodyFind(Get(Msgs(pp)[i],"body"),o.messages[i].message_type.x,js)),js);
  assert o.Report? ==> forall i | 0<=i<|o.messages| && i<|Msgs(pp)| :: o.messages[i].signature_material==(if MarkerPresent(Msgs(pp)[i]) then "present_not_verified" else "absent");
  assert o.Report? ==> forall i | 0<=i<|o.messages| :: o.messages[i].status==(if o.messages[i].message_type.Nil? then "not_covered" else if |o.messages[i].findings|==0 then "no_findings" else "findings");
  assert o.Report? ==> o.thread.checked==(|Msgs(pp)|>1);
  assert o.Report? ==> o.thread.dangling_reply_indexes==(if |Msgs(pp)|>1 then Ds(Msgs(pp)) else []);
  assert o.Report? ==> o.thread.missing_thid_indexes==(if |Msgs(pp)|>1 then Ms(Msgs(pp)) else []);
  assert o.Report? ==> o.thread.duplicate_id_indexes==Dups(Msgs(pp));
  assert o.Report? ==> o.covered_types==["Transfer","Payment","Authorize","Reject","Settle","Cancel","Revert"];
  assert o.Report? ==> !o.signatures_verified;
  assert o.Report? ==> !o.identifiers_resolved;
  assert o.Report? ==> !o.counterparty_contacted;
  assert o.Report? ==> !o.compliance_determination;
}
