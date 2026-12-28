// Behavioral twin of compute(pp).output_payload, not an authentication check.
datatype J = Missing | Undef | Null | Bool(b: bool) | Num(n: real, printed: string) | NegZero | Inf(pos: bool) | NaN | Text(s: string) | Arr(xs: seq<J>) | Obj(kv: map<string,J>)
datatype Status = Pass | Fail | Warn
datatype Check = C(code: string, status: Status)
datatype Kind = Req | Res | Other
datatype Opt<T> = No | Yes(value: T)
datatype Coerce = NUnsupported | NThrow | NNaN | NInf(positive: bool) | NReal(value: real)
datatype Result = Refused | Outside | Done(verdict: Status, passCount: nat, failCount: nat, warnCount: nat, typeCheck: seq<Check>, requestFields: seq<Check>, responseFields: seq<Check>, itemCheck: seq<Check>, precision: seq<Check>, idem: seq<Check>, sig: seq<Check>, ttl: seq<Check>, scope: seq<Check>, pan: seq<Check>, required: seq<Check>, merchant: J, currency: J, ordered: seq<Check>)

function P(v: J, k: string): J { if v.Obj? && k in v.kv then v.kv[k] else Missing }
function Nullish(v: J): bool { v.Missing? || v.Undef? || v.Null? }
function Truth(v: J): bool {
  !Nullish(v) && !v.NaN? && !v.NegZero? && (!v.Bool? || v.b) && (!v.Num? || v.n != 0.0) && (!v.Text? || |v.s| != 0)
}
function IsNum(v: J): bool { v.Num? || v.NegZero? || v.Inf? || v.NaN? }
function Above(v: J, limit: real): bool { (v.Num? && v.n > limit) || (v.Inf? && v.pos) }
function Below(v: J, limit: real): bool { (v.Num? && v.n < limit) || (v.NegZero? && 0.0 < limit) || (v.Inf? && !v.pos) }
function S(v:J): string { if v.Text? then v.s else "" }
function L(v:J): seq<J> { if v.Arr? then v.xs else [] }
function Mode(p:J, override:J): Kind {
  var v := if Nullish(override) || override == Text("auto") then P(p,"message_type") else override;
  if v == Text("CheckoutRequest") then Req else if v == Text("CheckoutResponse") then Res else Other
}
function Amount(p:J,m:Kind): J { P(p, if m.Req? then "amount" else "amount_charged") }
function Signature(p:J,m:Kind): J { P(p, if m.Req? then "signature" else "response_signature") }
function WS(c: char): bool {
  c as int in {9,10,11,12,13,32,160,5760,8232,8233,8239,8287,12288,65279} || 8192 <= c as int <= 8202
}
function HasText(v:J): bool { v.Text? && AnyNonSpace(v.s) }
function AnyNonSpace(s:string): bool { |s| > 0 && (!WS(s[0]) || AnyNonSpace(s[1..])) }
function C0(c:char): bool { c as int <= 32 }
function Strip(s:string, ascii:bool, leading:bool): string {
  if |s| == 0 then s else
  var c := if leading then s[0] else s[|s|-1];
  if (if ascii then C0(c) else WS(c)) then Strip(if leading then s[1..] else s[..|s|-1],ascii,leading) else s
}
function Trim(s:string, ascii:bool): string { Strip(Strip(s,ascii,true),ascii,false) }
function Lower(c:char): char { if 'A' <= c <= 'Z' then (c as int + 32) as char else c }
function Upper(c:char): char {
  if 'a' <= c <= 'z' then (c as int - 32) as char else if c as int == 383 then 'S' else if c as int == 305 then 'I' else c
}
function LC(s:string): string { seq(|s|, i requires 0 <= i < |s| => Lower(s[i])) }
function UC(s:string): string { seq(|s|, i requires 0 <= i < |s| => Upper(s[i])) }
function Prefix(s:string,p:string): bool { |s| >= |p| && s[..|p|] == p }
function Authority(s:string): string {
  if |s| == 0 || s[0] in {'/','\\','?','#'} then "" else [s[0]] + Authority(s[1..])
}
function CleanAuthority(s:string): bool {
  |s| == 0 || ((s[0] as int > 32 && s[0] as int != 127 && s[0] !in {'<','>','^','|'}) && CleanAuthority(s[1..]))
}
function HTTPS(s:string): bool {
  var t := Trim(s,true);
  if |t| < 8 || LC(t[..8]) != "https://" then false
  else var a := Authority(t[8..]); |a| > 0 && CleanAuthority(a)
}
function Show(v:J): Opt<string>
  decreases v
{
  match v
  case Missing => Yes("undefined")
  case Undef => Yes("undefined")
  case Null => Yes("null")
  case Bool(b) => Yes(if b then "true" else "false")
  case Num(_,p) => Yes(p)
  case NegZero => Yes("0")
  case Inf(p) => Yes(if p then "Infinity" else "-Infinity")
  case NaN => Yes("NaN")
  case Text(s) => Yes(s)
  case Obj(kv) => if "toString" in kv then No else Yes("[object Object]")
  case Arr(xs) => Join(xs)
}
function Join(xs:seq<J>): Opt<string>
  decreases xs
{
  if |xs| == 0 then Yes("") else
  var h := if Nullish(xs[0]) then Yes("") else Show(xs[0]);
  var t := Join(xs[1..]);
  if h.No? || t.No? then No else Yes(h.value + (if |xs| > 1 then "," else "") + t.value)
}
function Digit(c:char):bool { '0' <= c <= '9' }
function AllDigits(s:string):bool { |s| == 0 || (Digit(s[0]) && AllDigits(s[1..])) }
function Decimal(s:string,a:int):int { if |s|==0 then a else Decimal(s[1..], a*10 + s[0] as int - 48) }
function ObviousNaN(s:string):bool {
  |s| > 0 && ((!(s[0] in "+-.eExXoObBnNfFiItTyYaAcCdD0123456789") && !WS(s[0])) || ObviousNaN(s[1..]))
}
function MisplacedSign(s:string, afterE:bool):bool {
  |s| > 0 && ((s[0] in {'+','-'} && !afterE) || MisplacedSign(s[1..], s[0] in {'e','E'}))
}
function TextNumber(s:string):Coerce {
  var t := Trim(s,false);
  if t == "" then NReal(0.0)
  else if t in {"Infinity","+Infinity","-Infinity"} then NInf(t != "-Infinity")
  else if t in {"NaN", "undefined", "true", "false", "null"} || ObviousNaN(t) || !(Digit(t[0]) || t[0] in {'+','-','.'}) || MisplacedSign(t[1..],false) then NNaN
  else
    var digits := if t[0] in {'+','-'} then t[1..] else t;
    if |digits| == 0 then NNaN
    else if AllDigits(digits) && |digits| <= 15 then NReal((if t[0]=='-' then -Decimal(digits,0) else Decimal(digits,0)) as real)
    else NUnsupported
}
function ToNum(v:J):Coerce {
  match v
  case Num(n,_) => NReal(n)
  case NegZero => NReal(0.0)
  case Inf(p) => NInf(p)
  case Bool(b) => NReal(if b then 1.0 else 0.0)
  case Null => NReal(0.0)
  case Missing => NNaN
  case Undef => NNaN
  case NaN => NNaN
  case Text(s) => TextNumber(s)
  case Arr(_) => var s := Show(v); if s.Yes? then TextNumber(s.value) else NThrow
  case Obj(_) => if Show(v).No? then NThrow else NNaN
}
function Ttl(a:Coerce,b:Coerce):Status {
  // Exact binary64 operands are encoded as rational numbers. A positive value
  // half an ulp above 3600 rounds to 3600 (the even endpoint).
  if a.NNaN? || b.NNaN? || (a.NInf? && b.NInf? && a.positive == b.positive) then Pass
  else if (a.NInf? && !a.positive) || (b.NInf? && b.positive) then Fail
  else if a.NInf? || b.NInf? then Warn
  else if a.NReal? && b.NReal? then
    if a.value - b.value < 0.0 then Fail
    else if a.value - b.value > 3600.0 + 1.0/4398046511104.0 then Warn else Pass
  else Pass
}
function AfterDot(s:string):nat { if |s| == 0 then 0 else if s[0] == '.' then |s|-1 else AfterDot(s[1..]) }
function Decimals(v:J):nat { if v.Num? then AfterDot(v.printed) else 0 }
function ItemOK(j:J): bool {
  var p := P(j,"unit_price"); var q := P(j,"quantity");
  (Truth(P(j,"sku")) || Truth(P(j,"product_id"))) && IsNum(p) && !Below(p,0.0) && IsNum(q) && !Below(q,1.0)
}
function AllItems(xs:seq<J>):bool { |xs| == 0 || (ItemOK(xs[0]) && AllItems(xs[1..])) }
function NullItem(xs:seq<J>):bool { |xs| > 0 && (Nullish(xs[0]) || NullItem(xs[1..])) }
function PF(ok:bool): Status { if ok then Pass else Fail }
function PW(ok:bool): Status { if ok then Pass else Warn }
function Count(cs:seq<Check>,st:Status):nat {
  if |cs| == 0 then 0 else (if cs[0].status == st then 1 else 0) + Count(cs[1..],st)
}

function URLText(p:J):string { var x := Show(P(p,"redirect_url")); if x.Yes? then x.value else "" }
function PanText(s:J):string { var x := Show(P(s,"masked_pan")); if x.Yes? then x.value else "" }
function SPTValid(s:J,k:string):bool { var x := P(s,k); !x.Missing? && !x.Null? && x != Text("") }
function SigPrefix(s:string):bool {
  var t := LC(s); Prefix(t,"sha256-hmac:") || Prefix(t,"rs256:") || Prefix(t,"es256:") || Prefix(t,"ed25519:")
}
function TS(t:J,dateOK:bool):bool { if t.Text? then dateOK else Above(t,1000000000.0) }
function ReqFields(p:J,dateOK:bool):seq<Check> {
  [C("ACP-R01",PF(P(p,"message_type") == Text("CheckoutRequest"))), C("ACP-R02",PF(HasText(P(p,"request_id")))), C("ACP-R03",PF(HasText(P(p,"merchant_id")))), C("ACP-R04",PF(HasText(P(p,"agent_id")))), C("ACP-R05",PF(Above(P(p,"amount"),0.0))), C("ACP-R06",PF(P(p,"currency").Text? && UC(S(P(p,"currency"))) in {"USD","EUR","GBP","JPY","CAD","AUD","CHF","CNY","SEK","NOK","DKK","NZD","SGD","HKD","MXN","BRL","INR","RUB","KRW","TRY","ZAR","SAR","AED","PLN","THB","IDR","CZK","ILS","CLP","PHP"})), C("ACP-R07",PF(P(p,"items").Arr? && |L(P(p,"items"))| > 0)), C("ACP-R08",PF(TS(P(p,"timestamp"),dateOK))), C("ACP-R09",PF(!P(p,"redirect_url").Missing? && HTTPS(URLText(p)))), C("ACP-R10",PF(HasText(P(p,"signature"))))]
}
function ResFields(p:J,dateOK:bool):seq<Check> {
  [C("ACP-S01",PF(P(p,"message_type") == Text("CheckoutResponse"))), C("ACP-S02",PF(HasText(P(p,"request_id")))), C("ACP-S03",PF(P(p,"status").Text? && S(P(p,"status")) in {"approved","declined","pending","error"})), C("ACP-S04",PF(P(p,"shared_payment_token").Obj?)), C("ACP-S05",PF(HasText(P(p,"merchant_id")))), C("ACP-S06",PF(Above(P(p,"amount_charged"),0.0))), C("ACP-S07",PF(P(p,"currency").Text? && UC(S(P(p,"currency"))) in {"USD","EUR","GBP","JPY","CAD","AUD","CHF","CNY","SEK","NOK","DKK","NZD","SGD","HKD","MXN","BRL","INR","RUB","KRW","TRY","ZAR","SAR","AED","PLN","THB","IDR","CZK","ILS","CLP","PHP"})), C("ACP-S08",PF(TS(P(p,"timestamp"),dateOK))), C("ACP-S09",PF(HasText(P(p,"response_signature")))), C("ACP-S10",PF(HasText(P(p,"transaction_id"))))]
}

function ItemScan(xs:seq<J>):bool {
  |xs| == 0 || ((var j := xs[0]; var pr := P(j,"unit_price"); var qt := P(j,"quantity");
    (Truth(P(j,"sku")) || Truth(P(j,"product_id"))) &&
    (pr.NaN? || pr.NegZero? || (pr.Num? && pr.n >= 0.0) || (pr.Inf? && pr.pos)) &&
    (qt.NaN? || (qt.Num? && qt.n >= 1.0) || (qt.Inf? && qt.pos))) && ItemScan(xs[1..]))
}
lemma ItemScanAgrees(xs:seq<J>)
  ensures AllItems(xs) == ItemScan(xs)
{
  if |xs| > 0 { ItemScanAgrees(xs[1..]); }
}
function One(on:bool,code:string,st:Status):seq<Check> { if on then [C(code,st)] else [] }
function Echo(p:J,k:string):J { var v := P(p,k); if (p.Obj? || p.Arr?) && Truth(v) then v else Null }
function Classification(f:nat,w:nat):Status { if f > 0 then Fail else if w > 0 then Warn else Pass }

function Checks(r:Result):seq<Check> { if r.Done? then r.ordered else [] }

opaque function Build(pp:J,dateOK:bool):Result {
  var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); 
  if Nullish(pp) || (m.Req? && (NullItem(L(P(p,"items"))) || (!P(p,"redirect_url").Missing? && Show(P(p,"redirect_url")).No?))) || (IsNum(Amount(p,m)) && Truth(P(p,"currency")) && !P(p,"currency").Text?) || ((m.Res? && (s.Obj? || s.Arr?)) && (((Truth(P(s,"issued_at")) && Truth(P(s,"expires_at"))) && (i.NThrow? || e.NThrow?)) || ((Truth(P(s,"masked_pan"))) && Show(P(s,"masked_pan")).No?))) then Refused else if (m.Res? && (s.Obj? || s.Arr?)) && (Truth(P(s,"issued_at")) && Truth(P(s,"expires_at"))) && (i.NUnsupported? || e.NUnsupported?) then Outside else
  var typeCheck := [C("ACP-T01",PF(m != Other))];
  var requestFields := if m.Req? then ReqFields(p,dateOK) else [];
  var responseFields := if m.Res? then ResFields(p,dateOK) else [];
  var itemCheck := One(m.Req? && |L(P(p,"items"))| > 0,"ACP-R07a",PW(AllItems(L(P(p,"items")))));
  var precision := One(IsNum(Amount(p,m)) && UC(S(P(p,"currency"))) !in {"JPY","KRW","CLP"},"ACP-P01",PW(Decimals(Amount(p,m)) <= 2));
  var idem := One(m.Req?,"ACP-R11",PW(P(p,"idempotency_key").Text? && Truth(P(p,"idempotency_key"))));
  var sig := One(Signature(p,m).Text? && |S(Signature(p,m))| > 0,"ACP-SIG1",PW(SigPrefix(S(Signature(p,m)))));
  var ttl := One((m.Res? && (s.Obj? || s.Arr?)) && (Truth(P(s,"issued_at")) && Truth(P(s,"expires_at"))),"ACP-SPT1",Ttl(e,i));
  var scope := One((m.Res? && (s.Obj? || s.Arr?)) && (Truth(P(s,"scope"))),"ACP-SPT2",PF(P(s,"scope") in {Text("single_use"),Text("multi_use")}));
  var pan := One((m.Res? && (s.Obj? || s.Arr?)) && (Truth(P(s,"masked_pan"))) && (|PanText(s)| != 4 || !AllDigits(PanText(s))),"ACP-SPT3",Warn);
  var required := One((m.Res? && (s.Obj? || s.Arr?)),"ACP-SPT0",PF(SPTValid(s,"token_id") && SPTValid(s,"token_type") && SPTValid(s,"issued_at") && SPTValid(s,"expires_at") && SPTValid(s,"scope") && SPTValid(s,"payment_rail")));
  var cs := typeCheck + requestFields + responseFields + itemCheck + precision + idem + sig + ttl + scope + pan + required;
  var f := Count(cs,Fail); var w := Count(cs,Warn);
  Done(Classification(f,w),Count(cs,Pass),f,w,typeCheck,requestFields,responseFields,itemCheck,precision,idem,sig,ttl,scope,pan,required,Echo(p,"merchant_id"),Echo(p,"currency"),cs)
}

lemma Prove_Refusal(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.Refused? <==> (Nullish(pp) || (m.Req? && (NullItem(L(P(p,"items"))) || (!P(p,"redirect_url").Missing? && Show(P(p,"redirect_url")).No?))) || (IsNum(Amount(p,m)) && Truth(P(p,"currency")) && !P(p,"currency").Text?) || ((m.Res? && (s.Obj? || s.Arr?)) && (((Truth(P(s,"issued_at")) && Truth(P(s,"expires_at"))) && (i.NThrow? || e.NThrow?)) || ((Truth(P(s,"masked_pan"))) && Show(P(s,"masked_pan")).No?))))
{
  reveal Build();
}

lemma Prove_Domain(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.Outside? <==> (!r.Refused? && ((m.Res? && (s.Obj? || s.Arr?)) && (Truth(P(s,"issued_at")) && Truth(P(s,"expires_at"))) && (i.NUnsupported? || e.NUnsupported?)))
{
  reveal Build();
}

lemma Prove_typeCheck(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.typeCheck == ([C("ACP-T01",if m.Other? then Fail else Pass)]))
{
  reveal Build();
}

lemma Prove_requestFields(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.requestFields == (if m.Req? then [C("ACP-R01",PF(P(p,"message_type") == Text("CheckoutRequest"))), C("ACP-R02",PF(P(p,"request_id").Text? && AnyNonSpace(S(P(p,"request_id"))))), C("ACP-R03",PF(P(p,"merchant_id").Text? && AnyNonSpace(S(P(p,"merchant_id"))))), C("ACP-R04",PF(P(p,"agent_id").Text? && AnyNonSpace(S(P(p,"agent_id"))))), C("ACP-R05",PF(((P(p,"amount").Num? && P(p,"amount").n > 0.0) || (P(p,"amount").Inf? && P(p,"amount").pos)))), C("ACP-R06",PF(P(p,"currency").Text? && UC(S(P(p,"currency"))) in {"USD","EUR","GBP","JPY","CAD","AUD","CHF","CNY","SEK","NOK","DKK","NZD","SGD","HKD","MXN","BRL","INR","RUB","KRW","TRY","ZAR","SAR","AED","PLN","THB","IDR","CZK","ILS","CLP","PHP"})), C("ACP-R07",PF(P(p,"items").Arr? && |L(P(p,"items"))| > 0)), C("ACP-R08",PF(((P(p,"timestamp").Text? && dateOK) || (P(p,"timestamp").Num? && P(p,"timestamp").n > 1000000000.0) || (P(p,"timestamp").Inf? && P(p,"timestamp").pos)))), C("ACP-R09",PF(!P(p,"redirect_url").Missing? && (var z := Trim(URLText(p),true); if |z| < 8 then false else var h := Authority(z[8..]); LC(z[..8]) == "https://" && |h| != 0 && CleanAuthority(h)))), C("ACP-R10",PF(P(p,"signature").Text? && AnyNonSpace(S(P(p,"signature")))))] else []))
{
  reveal Build();
}

lemma Prove_responseFields(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.responseFields == (if m.Res? then [C("ACP-S01",PF(P(p,"message_type") == Text("CheckoutResponse"))), C("ACP-S02",PF(P(p,"request_id").Text? && AnyNonSpace(S(P(p,"request_id"))))), C("ACP-S03",PF(P(p,"status").Text? && S(P(p,"status")) in {"approved","declined","pending","error"})), C("ACP-S04",PF(P(p,"shared_payment_token").Obj?)), C("ACP-S05",PF(P(p,"merchant_id").Text? && AnyNonSpace(S(P(p,"merchant_id"))))), C("ACP-S06",PF(((P(p,"amount_charged").Num? && P(p,"amount_charged").n > 0.0) || (P(p,"amount_charged").Inf? && P(p,"amount_charged").pos)))), C("ACP-S07",PF(P(p,"currency").Text? && UC(S(P(p,"currency"))) in {"USD","EUR","GBP","JPY","CAD","AUD","CHF","CNY","SEK","NOK","DKK","NZD","SGD","HKD","MXN","BRL","INR","RUB","KRW","TRY","ZAR","SAR","AED","PLN","THB","IDR","CZK","ILS","CLP","PHP"})), C("ACP-S08",PF(((P(p,"timestamp").Text? && dateOK) || (P(p,"timestamp").Num? && P(p,"timestamp").n > 1000000000.0) || (P(p,"timestamp").Inf? && P(p,"timestamp").pos)))), C("ACP-S09",PF(P(p,"response_signature").Text? && AnyNonSpace(S(P(p,"response_signature"))))), C("ACP-S10",PF(P(p,"transaction_id").Text? && AnyNonSpace(S(P(p,"transaction_id")))))] else []))
{
  reveal Build();
}

lemma Prove_itemCheck(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.itemCheck == (if m.Req? && |L(P(p,"items"))| > 0 then [C("ACP-R07a",if ItemScan(L(P(p,"items"))) then Pass else Warn)] else []))
{
  reveal Build();
  ItemScanAgrees(L(P(P(pp,"payload"),"items")));
}

lemma Prove_precision(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.precision == (if IsNum(Amount(p,m)) && UC(S(P(p,"currency"))) !in {"JPY","KRW","CLP"} then [C("ACP-P01",if Amount(p,m).Num? && AfterDot(Amount(p,m).printed) > 2 then Warn else Pass)] else []))
{
  reveal Build();
}

lemma Prove_idem(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.idem == (if m.Req? then [C("ACP-R11",if |S(P(p,"idempotency_key"))| > 0 then Pass else Warn)] else []))
{
  reveal Build();
}

lemma Prove_sig(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.sig == (if Signature(p,m).Text? && |S(Signature(p,m))| > 0 then [C("ACP-SIG1",if (var a := LC(S(Signature(p,m))); Prefix(a,"sha256-hmac:") || Prefix(a,"rs256:") || Prefix(a,"es256:") || Prefix(a,"ed25519:")) then Pass else Warn)] else []))
{
  reveal Build();
}

lemma Prove_ttl(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.ttl == (if (m.Res? && (s.Obj? || s.Arr?)) && (Truth(P(s,"issued_at")) && Truth(P(s,"expires_at"))) then [C("ACP-SPT1",if e.NNaN? || i.NNaN? || (e.NInf? && i.NInf? && e.positive == i.positive) then Pass else if (e.NInf? && !e.positive) || (i.NInf? && i.positive) || (e.NReal? && i.NReal? && e.value < i.value) then Fail else if e.NInf? || i.NInf? || (e.NReal? && i.NReal? && e.value > i.value + 3600.0 + 1.0/4398046511104.0) then Warn else Pass)] else []))
{
  reveal Build();
}

lemma Prove_scope(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.scope == (if (m.Res? && (s.Obj? || s.Arr?)) && (Truth(P(s,"scope"))) then [C("ACP-SPT2",if S(P(s,"scope")) in {"single_use","multi_use"} then Pass else Fail)] else []))
{
  reveal Build();
}

lemma Prove_pan(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.pan == (if (m.Res? && (s.Obj? || s.Arr?)) && (Truth(P(s,"masked_pan"))) && !(|PanText(s)| == 4 && AllDigits(PanText(s))) then [C("ACP-SPT3",Warn)] else []))
{
  reveal Build();
}

lemma Prove_required(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.required == (if (m.Res? && (s.Obj? || s.Arr?)) then [C("ACP-SPT0",if (var x := P(s,"token_id"); !x.Missing? && x != Null && x != Text("")) && (var x := P(s,"token_type"); !x.Missing? && x != Null && x != Text("")) && (var x := P(s,"issued_at"); !x.Missing? && x != Null && x != Text("")) && (var x := P(s,"expires_at"); !x.Missing? && x != Null && x != Text("")) && (var x := P(s,"scope"); !x.Missing? && x != Null && x != Text("")) && (var x := P(s,"payment_rail"); !x.Missing? && x != Null && x != Text("")) then Pass else Fail)] else []))
{
  reveal Build();
}

lemma Prove_order(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures r.Done? ==> r.ordered == (r.typeCheck + r.requestFields + r.responseFields + r.itemCheck + r.precision + r.idem + r.sig + r.ttl + r.scope + r.pan + r.required)
{
  reveal Build();
}

lemma Prove_passCount(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures r.Done? ==> r.passCount == Count(Checks(r),Pass)
{
  reveal Build();
}

lemma Prove_failCount(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures r.Done? ==> r.failCount == Count(Checks(r),Fail)
{
  reveal Build();
}

lemma Prove_warnCount(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures r.Done? ==> r.warnCount == Count(Checks(r),Warn)
{
  reveal Build();
}

lemma Prove_verdict(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures r.Done? ==> r.verdict == (if r.failCount != 0 then Fail else if r.warnCount != 0 then Warn else Pass)
{
  reveal Build();
}

lemma Prove_merchant(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures r.Done? ==> (var p := P(pp,"payload"); var x := P(p,"merchant_id"); r.merchant == (if Truth(x) then x else Null))
{
  reveal Build();
}

lemma Prove_currency(pp:J,dateOK:bool,r:Result)
  requires r == Build(pp,dateOK)
  ensures r.Done? ==> (var p := P(pp,"payload"); var x := P(p,"currency"); r.currency == (if Truth(x) then x else Null))
{
  reveal Build();
}

method TwinCompute(pp:J,dateOK:bool) returns (r:Result)
  ensures var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.Refused? <==> (Nullish(pp) || (m.Req? && (NullItem(L(P(p,"items"))) || (!P(p,"redirect_url").Missing? && Show(P(p,"redirect_url")).No?))) || (IsNum(Amount(p,m)) && Truth(P(p,"currency")) && !P(p,"currency").Text?) || ((m.Res? && (s.Obj? || s.Arr?)) && (((Truth(P(s,"issued_at")) && Truth(P(s,"expires_at"))) && (i.NThrow? || e.NThrow?)) || ((Truth(P(s,"masked_pan"))) && Show(P(s,"masked_pan")).No?))))
  ensures var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.Outside? <==> (!r.Refused? && ((m.Res? && (s.Obj? || s.Arr?)) && (Truth(P(s,"issued_at")) && Truth(P(s,"expires_at"))) && (i.NUnsupported? || e.NUnsupported?)))
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.typeCheck == ([C("ACP-T01",if m.Other? then Fail else Pass)]))
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.requestFields == (if m.Req? then [C("ACP-R01",PF(P(p,"message_type") == Text("CheckoutRequest"))), C("ACP-R02",PF(P(p,"request_id").Text? && AnyNonSpace(S(P(p,"request_id"))))), C("ACP-R03",PF(P(p,"merchant_id").Text? && AnyNonSpace(S(P(p,"merchant_id"))))), C("ACP-R04",PF(P(p,"agent_id").Text? && AnyNonSpace(S(P(p,"agent_id"))))), C("ACP-R05",PF(((P(p,"amount").Num? && P(p,"amount").n > 0.0) || (P(p,"amount").Inf? && P(p,"amount").pos)))), C("ACP-R06",PF(P(p,"currency").Text? && UC(S(P(p,"currency"))) in {"USD","EUR","GBP","JPY","CAD","AUD","CHF","CNY","SEK","NOK","DKK","NZD","SGD","HKD","MXN","BRL","INR","RUB","KRW","TRY","ZAR","SAR","AED","PLN","THB","IDR","CZK","ILS","CLP","PHP"})), C("ACP-R07",PF(P(p,"items").Arr? && |L(P(p,"items"))| > 0)), C("ACP-R08",PF(((P(p,"timestamp").Text? && dateOK) || (P(p,"timestamp").Num? && P(p,"timestamp").n > 1000000000.0) || (P(p,"timestamp").Inf? && P(p,"timestamp").pos)))), C("ACP-R09",PF(!P(p,"redirect_url").Missing? && (var z := Trim(URLText(p),true); if |z| < 8 then false else var h := Authority(z[8..]); LC(z[..8]) == "https://" && |h| != 0 && CleanAuthority(h)))), C("ACP-R10",PF(P(p,"signature").Text? && AnyNonSpace(S(P(p,"signature")))))] else []))
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.responseFields == (if m.Res? then [C("ACP-S01",PF(P(p,"message_type") == Text("CheckoutResponse"))), C("ACP-S02",PF(P(p,"request_id").Text? && AnyNonSpace(S(P(p,"request_id"))))), C("ACP-S03",PF(P(p,"status").Text? && S(P(p,"status")) in {"approved","declined","pending","error"})), C("ACP-S04",PF(P(p,"shared_payment_token").Obj?)), C("ACP-S05",PF(P(p,"merchant_id").Text? && AnyNonSpace(S(P(p,"merchant_id"))))), C("ACP-S06",PF(((P(p,"amount_charged").Num? && P(p,"amount_charged").n > 0.0) || (P(p,"amount_charged").Inf? && P(p,"amount_charged").pos)))), C("ACP-S07",PF(P(p,"currency").Text? && UC(S(P(p,"currency"))) in {"USD","EUR","GBP","JPY","CAD","AUD","CHF","CNY","SEK","NOK","DKK","NZD","SGD","HKD","MXN","BRL","INR","RUB","KRW","TRY","ZAR","SAR","AED","PLN","THB","IDR","CZK","ILS","CLP","PHP"})), C("ACP-S08",PF(((P(p,"timestamp").Text? && dateOK) || (P(p,"timestamp").Num? && P(p,"timestamp").n > 1000000000.0) || (P(p,"timestamp").Inf? && P(p,"timestamp").pos)))), C("ACP-S09",PF(P(p,"response_signature").Text? && AnyNonSpace(S(P(p,"response_signature"))))), C("ACP-S10",PF(P(p,"transaction_id").Text? && AnyNonSpace(S(P(p,"transaction_id")))))] else []))
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.itemCheck == (if m.Req? && |L(P(p,"items"))| > 0 then [C("ACP-R07a",if ItemScan(L(P(p,"items"))) then Pass else Warn)] else []))
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.precision == (if IsNum(Amount(p,m)) && UC(S(P(p,"currency"))) !in {"JPY","KRW","CLP"} then [C("ACP-P01",if Amount(p,m).Num? && AfterDot(Amount(p,m).printed) > 2 then Warn else Pass)] else []))
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.idem == (if m.Req? then [C("ACP-R11",if |S(P(p,"idempotency_key"))| > 0 then Pass else Warn)] else []))
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.sig == (if Signature(p,m).Text? && |S(Signature(p,m))| > 0 then [C("ACP-SIG1",if (var a := LC(S(Signature(p,m))); Prefix(a,"sha256-hmac:") || Prefix(a,"rs256:") || Prefix(a,"es256:") || Prefix(a,"ed25519:")) then Pass else Warn)] else []))
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.ttl == (if (m.Res? && (s.Obj? || s.Arr?)) && (Truth(P(s,"issued_at")) && Truth(P(s,"expires_at"))) then [C("ACP-SPT1",if e.NNaN? || i.NNaN? || (e.NInf? && i.NInf? && e.positive == i.positive) then Pass else if (e.NInf? && !e.positive) || (i.NInf? && i.positive) || (e.NReal? && i.NReal? && e.value < i.value) then Fail else if e.NInf? || i.NInf? || (e.NReal? && i.NReal? && e.value > i.value + 3600.0 + 1.0/4398046511104.0) then Warn else Pass)] else []))
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.scope == (if (m.Res? && (s.Obj? || s.Arr?)) && (Truth(P(s,"scope"))) then [C("ACP-SPT2",if S(P(s,"scope")) in {"single_use","multi_use"} then Pass else Fail)] else []))
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.pan == (if (m.Res? && (s.Obj? || s.Arr?)) && (Truth(P(s,"masked_pan"))) && !(|PanText(s)| == 4 && AllDigits(PanText(s))) then [C("ACP-SPT3",Warn)] else []))
  ensures r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.required == (if (m.Res? && (s.Obj? || s.Arr?)) then [C("ACP-SPT0",if (var x := P(s,"token_id"); !x.Missing? && x != Null && x != Text("")) && (var x := P(s,"token_type"); !x.Missing? && x != Null && x != Text("")) && (var x := P(s,"issued_at"); !x.Missing? && x != Null && x != Text("")) && (var x := P(s,"expires_at"); !x.Missing? && x != Null && x != Text("")) && (var x := P(s,"scope"); !x.Missing? && x != Null && x != Text("")) && (var x := P(s,"payment_rail"); !x.Missing? && x != Null && x != Text("")) then Pass else Fail)] else []))
  ensures r.Done? ==> r.ordered == (r.typeCheck + r.requestFields + r.responseFields + r.itemCheck + r.precision + r.idem + r.sig + r.ttl + r.scope + r.pan + r.required)
  ensures r.Done? ==> r.passCount == Count(Checks(r),Pass)
  ensures r.Done? ==> r.failCount == Count(Checks(r),Fail)
  ensures r.Done? ==> r.warnCount == Count(Checks(r),Warn)
  ensures r.Done? ==> r.verdict == (if r.failCount != 0 then Fail else if r.warnCount != 0 then Warn else Pass)
  ensures r.Done? ==> (var p := P(pp,"payload"); var x := P(p,"merchant_id"); r.merchant == (if Truth(x) then x else Null))
  ensures r.Done? ==> (var p := P(pp,"payload"); var x := P(p,"currency"); r.currency == (if Truth(x) then x else Null))
{
  hide *;
  r := Build(pp,dateOK);
  Prove_Refusal(pp,dateOK,r);
  Prove_Domain(pp,dateOK,r);
  Prove_typeCheck(pp,dateOK,r);
  Prove_requestFields(pp,dateOK,r);
  Prove_responseFields(pp,dateOK,r);
  Prove_itemCheck(pp,dateOK,r);
  Prove_precision(pp,dateOK,r);
  Prove_idem(pp,dateOK,r);
  Prove_sig(pp,dateOK,r);
  Prove_ttl(pp,dateOK,r);
  Prove_scope(pp,dateOK,r);
  Prove_pan(pp,dateOK,r);
  Prove_required(pp,dateOK,r);
  Prove_order(pp,dateOK,r);
  Prove_passCount(pp,dateOK,r);
  Prove_failCount(pp,dateOK,r);
  Prove_warnCount(pp,dateOK,r);
  Prove_verdict(pp,dateOK,r);
  Prove_merchant(pp,dateOK,r);
  Prove_currency(pp,dateOK,r);
}

method TwinComputeFull(pp:J,dateOK:bool) returns (r:Result, checks:seq<Check>)
{
  r := TwinCompute(pp,dateOK);
  checks := Checks(r);
}

method AssertSpec(pp:J,dateOK:bool)
{
  hide *;
  var r := TwinCompute(pp,dateOK);
  assert var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.Refused? <==> (Nullish(pp) || (m.Req? && (NullItem(L(P(p,"items"))) || (!P(p,"redirect_url").Missing? && Show(P(p,"redirect_url")).No?))) || (IsNum(Amount(p,m)) && Truth(P(p,"currency")) && !P(p,"currency").Text?) || ((m.Res? && (s.Obj? || s.Arr?)) && (((Truth(P(s,"issued_at")) && Truth(P(s,"expires_at"))) && (i.NThrow? || e.NThrow?)) || ((Truth(P(s,"masked_pan"))) && Show(P(s,"masked_pan")).No?))));
  assert var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.Outside? <==> (!r.Refused? && ((m.Res? && (s.Obj? || s.Arr?)) && (Truth(P(s,"issued_at")) && Truth(P(s,"expires_at"))) && (i.NUnsupported? || e.NUnsupported?)));
  assert r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.typeCheck == ([C("ACP-T01",if m.Other? then Fail else Pass)]));
  assert r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.requestFields == (if m.Req? then [C("ACP-R01",PF(P(p,"message_type") == Text("CheckoutRequest"))), C("ACP-R02",PF(P(p,"request_id").Text? && AnyNonSpace(S(P(p,"request_id"))))), C("ACP-R03",PF(P(p,"merchant_id").Text? && AnyNonSpace(S(P(p,"merchant_id"))))), C("ACP-R04",PF(P(p,"agent_id").Text? && AnyNonSpace(S(P(p,"agent_id"))))), C("ACP-R05",PF(((P(p,"amount").Num? && P(p,"amount").n > 0.0) || (P(p,"amount").Inf? && P(p,"amount").pos)))), C("ACP-R06",PF(P(p,"currency").Text? && UC(S(P(p,"currency"))) in {"USD","EUR","GBP","JPY","CAD","AUD","CHF","CNY","SEK","NOK","DKK","NZD","SGD","HKD","MXN","BRL","INR","RUB","KRW","TRY","ZAR","SAR","AED","PLN","THB","IDR","CZK","ILS","CLP","PHP"})), C("ACP-R07",PF(P(p,"items").Arr? && |L(P(p,"items"))| > 0)), C("ACP-R08",PF(((P(p,"timestamp").Text? && dateOK) || (P(p,"timestamp").Num? && P(p,"timestamp").n > 1000000000.0) || (P(p,"timestamp").Inf? && P(p,"timestamp").pos)))), C("ACP-R09",PF(!P(p,"redirect_url").Missing? && (var z := Trim(URLText(p),true); if |z| < 8 then false else var h := Authority(z[8..]); LC(z[..8]) == "https://" && |h| != 0 && CleanAuthority(h)))), C("ACP-R10",PF(P(p,"signature").Text? && AnyNonSpace(S(P(p,"signature")))))] else []));
  assert r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.responseFields == (if m.Res? then [C("ACP-S01",PF(P(p,"message_type") == Text("CheckoutResponse"))), C("ACP-S02",PF(P(p,"request_id").Text? && AnyNonSpace(S(P(p,"request_id"))))), C("ACP-S03",PF(P(p,"status").Text? && S(P(p,"status")) in {"approved","declined","pending","error"})), C("ACP-S04",PF(P(p,"shared_payment_token").Obj?)), C("ACP-S05",PF(P(p,"merchant_id").Text? && AnyNonSpace(S(P(p,"merchant_id"))))), C("ACP-S06",PF(((P(p,"amount_charged").Num? && P(p,"amount_charged").n > 0.0) || (P(p,"amount_charged").Inf? && P(p,"amount_charged").pos)))), C("ACP-S07",PF(P(p,"currency").Text? && UC(S(P(p,"currency"))) in {"USD","EUR","GBP","JPY","CAD","AUD","CHF","CNY","SEK","NOK","DKK","NZD","SGD","HKD","MXN","BRL","INR","RUB","KRW","TRY","ZAR","SAR","AED","PLN","THB","IDR","CZK","ILS","CLP","PHP"})), C("ACP-S08",PF(((P(p,"timestamp").Text? && dateOK) || (P(p,"timestamp").Num? && P(p,"timestamp").n > 1000000000.0) || (P(p,"timestamp").Inf? && P(p,"timestamp").pos)))), C("ACP-S09",PF(P(p,"response_signature").Text? && AnyNonSpace(S(P(p,"response_signature"))))), C("ACP-S10",PF(P(p,"transaction_id").Text? && AnyNonSpace(S(P(p,"transaction_id")))))] else []));
  assert r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.itemCheck == (if m.Req? && |L(P(p,"items"))| > 0 then [C("ACP-R07a",if ItemScan(L(P(p,"items"))) then Pass else Warn)] else []));
  assert r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.precision == (if IsNum(Amount(p,m)) && UC(S(P(p,"currency"))) !in {"JPY","KRW","CLP"} then [C("ACP-P01",if Amount(p,m).Num? && AfterDot(Amount(p,m).printed) > 2 then Warn else Pass)] else []));
  assert r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.idem == (if m.Req? then [C("ACP-R11",if |S(P(p,"idempotency_key"))| > 0 then Pass else Warn)] else []));
  assert r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.sig == (if Signature(p,m).Text? && |S(Signature(p,m))| > 0 then [C("ACP-SIG1",if (var a := LC(S(Signature(p,m))); Prefix(a,"sha256-hmac:") || Prefix(a,"rs256:") || Prefix(a,"es256:") || Prefix(a,"ed25519:")) then Pass else Warn)] else []));
  assert r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.ttl == (if (m.Res? && (s.Obj? || s.Arr?)) && (Truth(P(s,"issued_at")) && Truth(P(s,"expires_at"))) then [C("ACP-SPT1",if e.NNaN? || i.NNaN? || (e.NInf? && i.NInf? && e.positive == i.positive) then Pass else if (e.NInf? && !e.positive) || (i.NInf? && i.positive) || (e.NReal? && i.NReal? && e.value < i.value) then Fail else if e.NInf? || i.NInf? || (e.NReal? && i.NReal? && e.value > i.value + 3600.0 + 1.0/4398046511104.0) then Warn else Pass)] else []));
  assert r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.scope == (if (m.Res? && (s.Obj? || s.Arr?)) && (Truth(P(s,"scope"))) then [C("ACP-SPT2",if S(P(s,"scope")) in {"single_use","multi_use"} then Pass else Fail)] else []));
  assert r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.pan == (if (m.Res? && (s.Obj? || s.Arr?)) && (Truth(P(s,"masked_pan"))) && !(|PanText(s)| == 4 && AllDigits(PanText(s))) then [C("ACP-SPT3",Warn)] else []));
  assert r.Done? ==> (var p := P(pp,"payload"); var m := if p.Obj? || p.Arr? then Mode(p,P(pp,"message_type_override")) else Other; var s := P(p,"shared_payment_token"); var i := ToNum(P(s,"issued_at")); var e := ToNum(P(s,"expires_at")); r.required == (if (m.Res? && (s.Obj? || s.Arr?)) then [C("ACP-SPT0",if (var x := P(s,"token_id"); !x.Missing? && x != Null && x != Text("")) && (var x := P(s,"token_type"); !x.Missing? && x != Null && x != Text("")) && (var x := P(s,"issued_at"); !x.Missing? && x != Null && x != Text("")) && (var x := P(s,"expires_at"); !x.Missing? && x != Null && x != Text("")) && (var x := P(s,"scope"); !x.Missing? && x != Null && x != Text("")) && (var x := P(s,"payment_rail"); !x.Missing? && x != Null && x != Text("")) then Pass else Fail)] else []));
  assert r.Done? ==> r.ordered == (r.typeCheck + r.requestFields + r.responseFields + r.itemCheck + r.precision + r.idem + r.sig + r.ttl + r.scope + r.pan + r.required);
  assert r.Done? ==> r.passCount == Count(Checks(r),Pass);
  assert r.Done? ==> r.failCount == Count(Checks(r),Fail);
  assert r.Done? ==> r.warnCount == Count(Checks(r),Warn);
  assert r.Done? ==> r.verdict == (if r.failCount != 0 then Fail else if r.warnCount != 0 then Warn else Pass);
  assert r.Done? ==> (var p := P(pp,"payload"); var x := P(p,"merchant_id"); r.merchant == (if Truth(x) then x else Null));
  assert r.Done? ==> (var p := P(pp,"payload"); var x := P(p,"currency"); r.currency == (if Truth(x) then x else Null));
}

lemma ExampleExactTwoDecimalPlaces()
  ensures Decimals(Num(0.01,"0.01")) == 2 && Decimals(Num(0.0000001,"1e-7")) == 0
{
}
lemma ExampleTtlInclusive()
  ensures Ttl(NReal(3601.0),NReal(1.0)) == Pass && Ttl(NReal(3602.0),NReal(1.0)) == Warn && Ttl(NReal(1.0),NReal(2.0)) == Fail
{
}
lemma ExampleEmptyPayload()
  ensures Build(Obj(map[]),false).Done? && Build(Obj(map[]),false).typeCheck == [C("ACP-T01",Fail)]
{
  reveal Build();
}
