// Behavioral twin of compute(pp).output_payload, not signature validation.
type str = seq<int>
datatype J = JMissing | JUndef | JNull | JBool(b: bool) | JNum(numerator:int, denominator:int, printed:str, negZero:bool) | JBig(n: int) | JNaN | JInf | JNegInf | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str,J)>)
datatype Opt = None | Some(v:J)
datatype MS = MSNo | MSYes(s:str)
datatype MI = MINo | MIYes(v:int)
datatype Status = Skip | Clear | Flag
datatype Row = Row(id:string, status:Status)
datatype Kind = Unknown | Raw | Tuple | Typed
datatype Cls = Cls(standard:string, primary:MS, encoding:MS, witType:MS, named:bool, lookalike:bool, entries:MI, payment:string)
datatype Core = Core(outside:bool, refused:bool, mode:Kind, classification:Cls, checks:seq<Row>, notEval:seq<string>, evalCount:int, flagCount:int, conformance:string)

const Half: int := 0x7FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF5D576E7357A4501DDFE92F46681B20A0
const Max64: int := 0xFFFFFFFFFFFFFFFF
const Max256: int := 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF
const Max160: int := 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF
const Max48: int := 0xFFFFFFFFFFFF
const MaskBit: int := 0x8000000000000000000000000000000000000000000000000000000000000000
const Blank: J := JObj([])

function U(t:string):str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Find(xs:seq<(str,J)>, k:str):Opt { if |xs| == 0 then None else if xs[0].0 == k then Some(xs[0].1) else Find(xs[1..], k) }
function At(j:J,k:str):J { var q := Find(Fields(j),k); if q.Some? then q.v else JMissing }
function P(j:J,k:string):J { At(j,U(k)) }
function Fields(j:J):seq<(str,J)> { if j.JObj? then j.o else [] }
function Arr(j:J):seq<J> { if j.JArr? then j.a else [] }
function S(j:J):str { if j.JStr? then j.s else [] }
function Txt(j:J):MS { if |S(j)| != 0 then MSYes(S(j)) else MSNo }
function IsSet(j:J):bool { !j.JNull? && !j.JMissing? && !j.JUndef? }
function N(q:MI):int { if q.MIYes? then q.v else 0 }
function Text(s:MS):str { if s.MSYes? then s.s else [] }
function StrKeys(j:J):seq<str> { var fs := Fields(j); seq(|fs|, i requires 0 <= i < |fs| => fs[i].0) }
function WS(c:int):bool { c in {9,10,11,12,13,32,160,5760,8232,8233,8239,8287,12288,65279} || 8192 <= c <= 8202 }
function Strip(s:str,left:bool):str decreases |s| {
  if |s| == 0 then s else if left && WS(s[0]) then Strip(s[1..],left) else if !left && WS(s[|s|-1]) then Strip(s[..|s|-1],left) else s
}
function Trim(s:str):str { Strip(Strip(s,true),false) }
function Lower(s:str):str { seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i]+32 else s[i]) }
function NatStr(n:nat):str decreases n { if n < 10 then [48+n] else NatStr(n/10)+[48+n%10] }
function HexDig(c:int):bool { 48 <= c <= 57 || 65 <= c <= 70 || 97 <= c <= 102 }
function AllDigits(s:str,hex:bool):bool { |s| == 0 || ((if hex then HexDig(s[0]) else 48 <= s[0] <= 57) && AllDigits(s[1..],hex)) }
function Dig(c:int):int { if 48 <= c <= 57 then c-48 else if 65 <= c <= 70 then c-55 else c-87 }
function ReadDigits(s:str,base:int,acc:int):int {
  if |s| == 0 then acc else ReadDigits(s[1..],base,acc*base+Dig(s[0]))
}
function Q(j:J):MI {
  if j.JNum? && j.denominator > 0 && j.numerator >= 0 && j.numerator % j.denominator == 0 then MIYes(j.numerator / j.denominator)
  else if j.JBig? && j.n >= 0 then MIYes(j.n)
  else var s := Trim(S(j));
    if |s| > 2 && [48,120] <= s && AllDigits(s[2..],true) then MIYes(ReadDigits(s[2..],16,0))
    else if |s| > 0 && AllDigits(s,false) then MIYes(ReadDigits(s,10,0)) else MINo
}
function Addr(j:J):MS {
  var s := Trim(S(j));
  if |s| == 42 && [48,120] <= s && AllDigits(s[2..],true) then MSYes(Lower(s)) else MSNo
}
function ContainsAddress(l:J,a:MS):bool { a.MSYes? && (exists v <- Arr(l) :: v.JStr? && Lower(v.s) == a.s) }
function Mode(pp:J):Kind {
  var s := Trim(S(P(pp,"mode")));
  if s == U("typed_data") then Typed else if s == U("raw_hash") then Raw else if s == U("eip7702_tuple") then Tuple else Unknown
}
function Cmp(a:str,b:str):bool decreases |a| {
  |b| > 0 && (|a| == 0 || a[0] < b[0] || (a[0] == b[0] && Cmp(a[1..],b[1..])))
}
function Insert(a:str, xs:seq<str>):seq<str> {
  if |xs| == 0 || Cmp(a,xs[0]) then [a]+xs else [xs[0]]+Insert(a,xs[1..])
}
function Sort(xs:seq<str>):seq<str> { if |xs| == 0 then [] else Insert(xs[0],Sort(xs[1..])) }
function Cut(s:str):str { if |s| == 0 || s[0] == 91 then [] else [s[0]]+Cut(s[1..]) }
function Includes(s:str,t:str):bool { t <= s || (|s| > 0 && Includes(s[1..],t)) }
function MemberType(f:J):str { S(P(f,"type")) }
function MemberName(f:J):str { S(P(f,"name")) }
function EncodeMembers(fs:seq<J>):MS {
  if |fs| == 0 then MSYes([]) else
  var t := MemberType(fs[0]); var n := MemberName(fs[0]);
  var tail := EncodeMembers(fs[1..]);
  if |t| == 0 || |n| == 0 || tail.MSNo? then MSNo else MSYes(t+U(" ")+n+(if |fs| > 1 then U(",")+Text(tail) else []))
}
function Struct(k:str, types:J):MS {
  var fs := At(types,k);
  var body := EncodeMembers(Arr(fs));
  if !fs.JArr? || body.MSNo? then MSNo else MSYes(k+U("(")+Text(body)+U(")"))
}
function ProtoKey(k:str):bool {
  k in {U("constructor"),U("__proto__"),U("__defineGetter__"),U("__defineSetter__"),U("hasOwnProperty"),U("__lookupGetter__"),U("__lookupSetter__"),U("isPrototypeOf"),U("propertyIsEnumerable"),U("toString"),U("valueOf"),U("toLocaleString")}
}
function Edges(fs:seq<J>, types:J, primary:str):seq<str> {
  if |fs| == 0 then [] else var k := Cut(MemberType(fs[0]));
  (if k != primary && !ProtoKey(k) && At(types,k).JArr? then [k] else []) + Edges(fs[1..],types,primary)
}
function Reach(types:J,primary:str,pending:seq<str>,visited:seq<str>, fuel:nat):seq<str> decreases fuel, |pending| {
  if |pending| == 0 || fuel == 0 then visited else
  var k := pending[0];
  if k in visited then Reach(types,primary,pending[1..],visited,fuel)
  else Reach(types,primary,pending[1..]+Edges(Arr(At(types,k)),types,primary),visited+[k],fuel-1)
}
function EncodeSuffix(keys:seq<str>, types:J):MS {
  if |keys| == 0 then MSYes([]) else
  var a := Struct(keys[0],types); var b := EncodeSuffix(keys[1..],types);
  if a.MSYes? && b.MSYes? then MSYes(a.s+b.s) else MSNo
}
opaque function Encoding(primary:MS,types:J):MS {
  var k := Text(primary); var a := Struct(k,types);
  if primary.MSNo? || a.MSNo? then MSNo else
  var dependencies := Reach(types,k,Edges(Arr(At(types,k)),types,k),[],|Fields(types)|+1);
  var b := EncodeSuffix(Sort(dependencies),types);
  if b.MSNo? then MSNo else MSYes(Text(a)+Text(b))
}

// Structure checks traverse original message objects, testing key presence,
// with the last declaration for duplicate members, and preserving array order.
function DeclKeys(fs:seq<J>):set<str> {
  if |fs| == 0 then {} else
  var k := MemberName(fs[0]); (if |k| == 0 || k == U("__proto__") then {} else {k}) + DeclKeys(fs[1..])
}
function LastField(fs:seq<J>,k:str):J {
  if |fs| == 0 then JMissing else
  var f := fs[|fs|-1]; if MemberName(f) == k then f else LastField(fs[..|fs|-1],k)
}
datatype Diff = Diff(extra:bool,missing:bool,bad:bool,throws:bool)
function Join(a:Diff,b:Diff):Diff { Diff(a.extra || b.extra,a.missing || b.missing,a.bad || b.bad,a.throws || b.throws) }
opaque function Walk(name:str,types:J,val:J,fuel:nat):Diff decreases fuel, 0 {
  if fuel == 0 || !val.JObj? || !At(types,name).JArr? then Diff(false,false,false,false) else
  var fs := Arr(At(types,name)); var ks := DeclKeys(fs); var vs := StrKeys(val);
  Join(Diff(exists k <- vs :: k !in ks, exists k <- ks :: k !in vs, exists k <- ks :: (46 in k || 91 in k || 93 in k || 64 in k),false), WalkFields(fs,types,Fields(val),fuel-1))
}
function WalkFields(fs:seq<J>,types:J, vals:seq<(str,J)>,fuel:nat):Diff decreases fuel, 2, |vals| {
  if |vals| == 0 then Diff(false,false,false,false) else
  var (k,j) := vals[0]; var f := LastField(fs,k); var t := MemberType(f); var b := Cut(t);
  var here := if |k| == 0 || !f.JObj? || k == U("__proto__") then Diff(false,false,false,false)
    else if P(f,"type").JArr? then Diff(false,false,true,false)
    else if !P(f,"type").JStr? then Diff(false,false,false,true)
    else if 91 in t then WalkList(b,types,Arr(j),fuel) else Walk(b,types,j,fuel);
  Join(here,WalkFields(fs,types,vals[1..],fuel))
}
function WalkList(name:str,types:J,vs:seq<J>,fuel:nat):Diff decreases fuel, 1, |vs| {
  if |vs| == 0 then Diff(false,false,false,false) else
  Join(Walk(name,types,vs[0],fuel),WalkList(name,types,vs[1..],fuel))
}

const WitnessHead: str := U("PermitWitnessTransferFrom(TokenPermissions permitted,address spender,uint256 nonce,uint256 deadline,")
const TokenPermissions: str := U("TokenPermissions(address token,uint256 amount)")
const NamedWitness: str := U("Witness(address to,uint256 validAfter)")
const Permit2Addr: str := U("0x000000000022d473030f116ddee9f6b43ac78ba3")
const ZeroAddr: str := U("0x0000000000000000000000000000000000000000")
const Wrapper: str := U("6492649264926492649264926492649264926492649264926492649264926492")

function KnownStruct(k:str):bool {
  k in {U("Permit"),U("PermitTransferFrom"),U("PermitBatchTransferFrom"),U("PermitWitnessTransferFrom"),U("PermitSingle"),U("PermitBatch"),U("TransferWithAuthorization"),U("ReceiveWithAuthorization"),U("CancelAuthorization"),U("PackedUserOperation"),U("ForwardRequest")}
}
function Standard(e:str):string {
  if e == U("Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)") then "ERC2612_PERMIT"
  else if e == U("Permit(address holder,address spender,uint256 nonce,uint256 expiry,bool allowed)") then "DAI_LEGACY_PERMIT"
  else if e == U("PermitTransferFrom(TokenPermissions permitted,address spender,uint256 nonce,uint256 deadline)TokenPermissions(address token,uint256 amount)") then "PERMIT2_PERMIT_TRANSFER_FROM"
  else if e == U("PermitBatchTransferFrom(TokenPermissions[] permitted,address spender,uint256 nonce,uint256 deadline)TokenPermissions(address token,uint256 amount)") then "PERMIT2_PERMIT_BATCH_TRANSFER_FROM"
  else if e == U("PermitSingle(PermitDetails details,address spender,uint256 sigDeadline)PermitDetails(address token,uint160 amount,uint48 expiration,uint48 nonce)") then "PERMIT2_PERMIT_SINGLE"
  else if e == U("PermitBatch(PermitDetails[] details,address spender,uint256 sigDeadline)PermitDetails(address token,uint160 amount,uint48 expiration,uint48 nonce)") then "PERMIT2_PERMIT_BATCH"
  else if e == U("TransferWithAuthorization(address from,address to,uint256 value,uint256 validAfter,uint256 validBefore,bytes32 nonce)") then "EIP3009_TRANSFER_WITH_AUTHORIZATION"
  else if e == U("ReceiveWithAuthorization(address from,address to,uint256 value,uint256 validAfter,uint256 validBefore,bytes32 nonce)") then "EIP3009_RECEIVE_WITH_AUTHORIZATION"
  else if e == U("CancelAuthorization(address authorizer,bytes32 nonce)") then "EIP3009_CANCEL_AUTHORIZATION"
  else if e == U("PackedUserOperation(address sender,uint256 nonce,bytes initCode,bytes callData,bytes32 accountGasLimits,uint256 preVerificationGas,bytes32 gasFees,bytes paymasterAndData)") then "ERC4337_PACKED_USER_OPERATION"
  else if e == U("ForwardRequest(address from,address to,uint256 value,uint256 gas,uint256 nonce,uint48 deadline,bytes data)") then "ERC2771_FORWARD_REQUEST"
  else "UNRECOGNIZED"
}
function WitnessCandidate(p:MS,e:MS):bool {
  p == MSYes(U("PermitWitnessTransferFrom")) && WitnessHead <= Text(e) && Includes(Text(e),TokenPermissions)
}
function WitnessType(p:MS,types:J):MS {
  var fs := Arr(At(types,Text(p)));
  var k := if |fs| == 0 then [] else Cut(MemberType(fs[|fs|-1]));
  if |k| == 0 then MSNo else Struct(k,types)
}
function IsSigRouter(s:string):bool { s in {"PERMIT2_PERMIT_TRANSFER_FROM","PERMIT2_PERMIT_BATCH_TRANSFER_FROM","PERMIT2_PERMIT_WITNESS_TRANSFER_FROM"} }
function IsAllowance(s:string):bool { s in {"PERMIT2_PERMIT_SINGLE","PERMIT2_PERMIT_BATCH"} }
function IsRouter(s:string):bool { IsSigRouter(s) || IsAllowance(s) }
function IsMove(s:string):bool { s in {"EIP3009_TRANSFER_WITH_AUTHORIZATION","EIP3009_RECEIVE_WITH_AUTHORIZATION"} }
function Legacy(s:string):bool { s == "DAI_LEGACY_PERMIT" }
function Forward(s:string):bool { s == "ERC2771_FORWARD_REQUEST" }
function Payment(s:string):string {
  if IsMove(s) || s == "EIP3009_CANCEL_AUTHORIZATION" then "eip3009" else if IsRouter(s) then "permit2" else "not_detected"
}
function Batch(j:J):seq<J> { if j.JArr? then j.a else if j.JObj? then [j] else [] }
function EntryCount(s:string,m:J):MI {
  if IsAllowance(s) then MIYes(|Batch(P(m,"details"))|)
  else if IsSigRouter(s) then
    var j := P(m,"permitted"); if j.JObj? || j.JArr? then MIYes(|Batch(j)|) else MINo
  else MINo
}
opaque function Classify(p:MS,types:J,m:J):Cls {
  var e := Encoding(p,types); var s := Standard(Text(e));
  var w := s == "UNRECOGNIZED" && WitnessCandidate(p,e);
  var name := if w then "PERMIT2_PERMIT_WITNESS_TRANSFER_FROM" else s;
  var wtype := if w then WitnessType(p,types) else MSNo;
  Cls(name,p,e,wtype,wtype == MSYes(NamedWitness),e.MSYes? && !w && s == "UNRECOGNIZED" && KnownStruct(Text(p)),EntryCount(name,m),Payment(name))
}

datatype Amount = Amount(value:int, token:MS, ceiling:int)
datatype Exp = Exp(value:int, ceiling:int)
datatype Extract = Extract(spender:MS, payee:MS, token:MS, amts:seq<Amount>, expiry:seq<Exp>, deadline:MI, deadlineCeiling:int, start:MI, daiAllowed:bool, daiZero:bool)
function AmountOf(v:MI,t:MS,cap:int):seq<Amount> { if v.MIYes? then [Amount(v.v,t,cap)] else [] }
function ExpOf(v:MI,cap:int):seq<Exp> { if v.MIYes? then [Exp(v.v,cap)] else [] }
function BatchAmounts(vs:seq<J>,cap:int):seq<Amount> {
  if |vs| == 0 then [] else AmountOf(Q(P(vs[0],"amount")),Addr(P(vs[0],"token")),cap)+BatchAmounts(vs[1..],cap)
}
function BatchExpiry(vs:seq<J>):seq<Exp> {
  if |vs| == 0 then [] else ExpOf(Q(P(vs[0],"expiration")),Max48)+BatchExpiry(vs[1..])
}
opaque function ExtractFields(s:string,m:J,d:J):Extract {
  var token := Addr(P(d,"verifyingContract"));
  var spend := Addr(P(m,"spender"));
  var body := P(m,"witness");
  var to := Addr(P(m,"to"));
  var d0 := Q(P(m,"deadline"));
  var legacyExp := Q(P(m,"expiry"));
  var b := if IsAllowance(s) then Batch(P(m,"details")) else Batch(P(m,"permitted"));
  var firstToken := if |b| == 0 then MSNo else Addr(P(b[0],"token"));
  if s == "ERC2612_PERMIT" then Extract(spend,MSNo,token,AmountOf(Q(P(m,"value")),token,Max256),[],d0,Max256,MINo,false,false)
  else if Legacy(s) then Extract(spend,MSNo,token,[],[],if legacyExp == MIYes(0) then MINo else legacyExp,Max256,MINo,P(m,"allowed") == JBool(true),legacyExp == MIYes(0))
  else if IsSigRouter(s) then Extract(spend,Addr(P(body,"to")),firstToken,BatchAmounts(b,Max256),[],d0,Max256,Q(P(body,"validAfter")),false,false)
  else if IsAllowance(s) then Extract(spend,MSNo,firstToken,BatchAmounts(b,Max160),BatchExpiry(b),Q(P(m,"sigDeadline")),Max256,MINo,false,false)
  else if IsMove(s) then Extract(MSNo,to,token,AmountOf(Q(P(m,"value")),token,Max256),[],Q(P(m,"validBefore")),Max256,Q(P(m,"validAfter")),false,false)
  else if Forward(s) then Extract(MSNo,to,MSNo,AmountOf(Q(P(m,"value")),MSNo,Max256),[],d0,Max48,MINo,false,false)
  else Extract(MSNo,MSNo,MSNo,[],[],MINo,Max256,MINo,false,false)
}

datatype Sig = SigAbsent | SigInvalid | SigOther | SigWrap | SigCompact(s:int) | Sig65(s:int,v:int)
opaque function SigForm(j:J):Sig {
  if Txt(j).MSNo? then SigAbsent else
  var t := Trim(S(j));
  var x := if U("0x") <= Lower(t) then t[2..] else t;
  if |x| == 0 || |x| % 2 != 0 || !AllDigits(x,true) then SigInvalid
  else if |x| >= |Wrapper| && Lower(x[|x|-|Wrapper|..]) == Wrapper then SigWrap
  else if |x| == 130 then Sig65(ReadDigits(x[64..128],16,0),ReadDigits(x[128..],16,0))
  else if |x| == 128 then SigCompact(ReadDigits(x[64..128],16,0) % MaskBit)
  else SigOther
}

function DomainNames(types:J,dom:J):seq<str> {
  var j := P(types,"EIP712Domain");
  if j.JArr? then seq(|j.a|, i requires 0 <= i < |j.a| => if |MemberName(j.a[i])| > 0 then MemberName(j.a[i]) else U("?")) else StrKeys(dom)
}
function ShortAmount(xs:seq<Amount>):int { if |xs| == 0 then 0 else xs[0].value }
function Conf(eval:int,flag:int):string { if eval == 0 then "INDETERMINATE" else if flag > 0 then "DEVIATES" else "CONFORMS" }
function StatusOf(g:bool, f:bool):Status { if !g then Skip else if f then Flag else Clear }
function CapLookup(caps:J,a:Amount):MI { if a.token.MSYes? then Q(At(caps,a.token.s)) else MINo }
function Count(xs:seq<Row>, st:Status):int {
  if |xs| == 0 then 0 else (if xs[0].status == st then 1 else 0)+Count(xs[1..],st)
}
function Skipped(xs:seq<Row>):seq<string> { if |xs| == 0 then [] else (if xs[0].status.Skip? then [xs[0].id] else [])+Skipped(xs[1..]) }
function Show(j:J,fuel:nat):MS decreases fuel, 0 {
  if j.JMissing? || j.JUndef? then MSYes(U("undefined")) else if j.JNull? then MSYes(U("null"))
  else if j.JStr? then MSYes(j.s)
  else if j.JBool? then MSYes(if j.b then U("true") else U("false"))
  else if j.JNum? then MSYes(j.printed)
  else if j.JBig? then MSYes(if j.n < 0 then U("-")+NatStr(-j.n) else NatStr(j.n))
  else if j.JNaN? then MSYes(U("NaN")) else if j.JInf? then MSYes(U("Infinity")) else if j.JNegInf? then MSYes(U("-Infinity"))
  else if j.JObj? then (if P(j,"toString").JMissing? then MSYes(U("[object Object]")) else MSNo)
  else if fuel > 0 then ShowArr(Arr(j),fuel-1) else MSNo
}
function ShowArr(xs:seq<J>,fuel:nat):MS decreases fuel, 1, |xs| {
  if |xs| == 0 then MSYes([]) else
  var a := if !IsSet(xs[0]) then MSYes([]) else Show(xs[0],fuel);
  var b := ShowArr(xs[1..],fuel);
  if a.MSNo? || b.MSNo? then MSNo else MSYes(Text(a)+(if |xs| > 1 then U(",")+Text(b) else []))
}
function DescValue(key:str,a:J,b:J):bool {
  if key == U("verifyingContract") then Addr(a).MSYes? && Addr(a) == Addr(b)
  else if key == U("chainId") then Q(a).MIYes? && Q(a) == Q(b)
  else Show(a,33).MSYes? && Show(a,33) == Show(b,33)
}
function AddrDiff(a:MS,b:MS):bool { a.MSYes? && b.MSYes? && a != b }
function NumDiff(a:MI,b:MI):bool { a.MIYes? && b.MIYes? && a != b }

// Shared parsed inputs; policy decisions and ordering are not done in the adapter.
datatype In = In(kind:Kind, cl:Cls, ex:Extract, p:J, d:J, ty:J, msg:J, shape:bool, diff:Diff, chain:MI, verifying:MS, dn:seq<str>, now:MI, active:J, ttl:J, caps:J, contracts:J, spAllow:J, payAllow:J, x:J, xAmt:MI, xScheme:MS, xNetwork:MS, xPay:MS, xAsset:MS, networks:J, intent:J, desc:J, bound:J, deployments:J, form:Sig, tupChain:MI, delegate:MS, nonce:MI, ts:MI, y:MI, delAccept:J)
function BasicCls(m:Kind):Cls {
  Cls(if m.Raw? then "BLIND_HASH" else if m.Tuple? then "EIP7702_AUTHORIZATION_TUPLE" else "NOT_CLASSIFIED",MSNo,MSNo,MSNo,false,false,MINo,"not_detected")
}
opaque function Input(pp:J):In {
  var m := Mode(pp);
  var td := P(pp,"typed_data"); var dk := P(td,"domain"); var d := if dk.JObj? then dk else Blank;
  var ty := P(td,"types"); var mk := P(td,"message"); var msg := if mk.JObj? then mk else Blank;
  var primary := Txt(P(td,"primaryType"));
  var cl := if m.Typed? then Classify(primary,ty,msg) else BasicCls(m);
  var shape := primary.MSYes? && At(ty,Text(primary)).JArr?;
  var ex := ExtractFields(cl.standard,msg,d);
  var p := P(pp,"policy"); var x := P(p,"expected_x402"); var desc := P(p,"erc7730_descriptor");
  var e := P(P(desc,"context"),"eip712"); var tup := P(pp,"tuple"); var sig := P(pp,"signature");
  In(m,cl,ex,p,d,ty,msg,shape,if m.Typed? && shape then Walk(Text(primary),ty,msg,33) else Diff(false,false,false,false),
    Q(P(d,"chainId")),Addr(P(d,"verifyingContract")),DomainNames(ty,d),Q(P(p,"now_unix")),P(p,"active_chain_id"),
    P(p,"max_validity_seconds"),P(p,"max_amount_by_token"),P(p,"contract_addresses"),P(p,"spender_allowlist"),P(p,"payee_allowlist"),x,
    Q(P(x,"amount")),Txt(P(x,"scheme")),Txt(P(x,"network")),Addr(P(x,"payTo")),Addr(P(x,"asset")),P(p,"network_chain_ids"),
    P(p,"intent"),desc,P(e,"domain"),P(e,"deployments"),if m.Typed? then SigForm(sig) else SigAbsent,
    Q(P(tup,"chain_id")),Addr(P(tup,"address")),Q(P(tup,"nonce")),Q(P(sig,"s")),Q(P(sig,"y_parity")),P(p,"delegate_allowlist"))
}
function IsOutside(i:In):bool {
  i.kind.Typed? && (i.diff.bad || (exists kv <- Fields(i.bound) :: ProtoKey(kv.0) && At(i.d,kv.0).JMissing?))
}
function IsRefused(i:In):bool {
  i.kind.Typed? && (i.diff.throws || (exists kv <- Fields(i.bound) :: (kv.0 !in {U("chainId"),U("verifyingContract")} && (Show(kv.1,33).MSNo? || Show(At(i.d,kv.0),33).MSNo?))))
}


opaque function Check_AMOUNT_ABOVE_POLICY(i:In):Row { Row("AMOUNT_ABOVE_POLICY", if i.kind.Typed? then StatusOf(i.caps.JObj? && |i.ex.amts| > 0, exists a <- i.ex.amts :: CapLookup(i.caps,a).MIYes? && a.value > N(CapLookup(i.caps,a))) else Skip) }

opaque function Check_BLIND_SIGNATURE(i:In):Row { Row("BLIND_SIGNATURE", if i.kind.Raw? then Flag else Clear) }

opaque function Check_CHAIN_MISMATCH_ACTIVE(i:In):Row { Row("CHAIN_MISMATCH_ACTIVE", if i.kind.Typed? then StatusOf(IsSet(i.active) && i.chain.MIYes?, Q(i.active) != i.chain) else Skip) }

opaque function Check_CHAIN_NOT_ALLOWED(i:In):Row { Row("CHAIN_NOT_ALLOWED", if i.kind.Typed? then StatusOf(P(i.p,"allowed_chain_ids").JArr? && i.chain.MIYes?, !(exists a <- Arr(P(i.p,"allowed_chain_ids")) :: Q(a) == i.chain)) else Skip) }

opaque function Check_CROSS_CHAIN_AUTHORIZATION(i:In):Row { Row("CROSS_CHAIN_AUTHORIZATION", if i.kind.Tuple? then StatusOf(i.tupChain.MIYes?, i.tupChain == MIYes(0)) else Skip) }

opaque function Check_DELEGATE_NOT_ALLOWLISTED(i:In):Row { Row("DELEGATE_NOT_ALLOWLISTED", if i.kind.Tuple? then StatusOf(i.delAccept.JArr? && i.delegate.MSYes? && i.delegate != MSYes(ZeroAddr), !ContainsAddress(i.delAccept,i.delegate)) else Skip) }

opaque function Check_DELEGATION_CLEAR(i:In):Row { Row("DELEGATION_CLEAR", if i.kind.Tuple? then StatusOf(i.delegate.MSYes?, i.delegate == MSYes(ZeroAddr)) else Skip) }

opaque function Check_EIP2_HIGH_S(i:In):Row { Row("EIP2_HIGH_S", if i.kind.Tuple? then StatusOf(i.ts.MIYes?, N(i.ts) > Half) else Skip) }

opaque function Check_EIP3009_TRANSFER_TO_CONTRACT(i:In):Row { Row("EIP3009_TRANSFER_TO_CONTRACT", if i.kind.Typed? then StatusOf(i.contracts.JArr? && i.cl.standard == "EIP3009_TRANSFER_WITH_AUTHORIZATION" && i.ex.payee.MSYes?, ContainsAddress(i.contracts,i.ex.payee)) else Skip) }

opaque function Check_ERC6492_WRAPPED(i:In):Row { Row("ERC6492_WRAPPED", if i.kind.Typed? then StatusOf(!i.form.SigAbsent?, i.form.SigWrap?) else Skip) }

opaque function Check_ERC7730_DESCRIPTOR_MISMATCH(i:In):Row { Row("ERC7730_DESCRIPTOR_MISMATCH", if i.kind.Typed? then StatusOf(i.desc.JObj?, (exists kv <- Fields(i.bound) :: !DescValue(kv.0,kv.1,At(i.d,kv.0))) || (i.deployments.JArr? && !(exists dep <- Arr(i.deployments) :: dep.JObj? && i.chain.MIYes? && i.verifying.MSYes? && Q(P(dep,"chainId")) == i.chain && Addr(P(dep,"address")) == i.verifying))) else Skip) }

opaque function Check_EXPIRED(i:In):Row { Row("EXPIRED", if i.kind.Typed? then StatusOf(i.now.MIYes? && i.ex.deadline.MIYes?, N(i.ex.deadline) < N(i.now)) else Skip) }

opaque function Check_HIGH_S(i:In):Row { Row("HIGH_S", if i.kind.Typed? then StatusOf(i.form.Sig65? || i.form.SigCompact?, (i.form.Sig65? || i.form.SigCompact?) && i.form.s > Half) else Skip) }

opaque function Check_LOOKALIKE_TYPE(i:In):Row { Row("LOOKALIKE_TYPE", if i.kind.Typed? then if (i.cl.lookalike) then Flag else Clear else Skip) }

opaque function Check_MESSAGE_FIELD_MISSING(i:In):Row { Row("MESSAGE_FIELD_MISSING", if i.kind.Typed? then StatusOf(i.shape, i.diff.missing) else Skip) }

opaque function Check_MESSAGE_FIELD_NOT_IN_TYPES(i:In):Row { Row("MESSAGE_FIELD_NOT_IN_TYPES", if i.kind.Typed? then StatusOf(i.shape, i.diff.extra) else Skip) }

opaque function Check_NONCE_OUT_OF_RANGE(i:In):Row { Row("NONCE_OUT_OF_RANGE", if i.kind.Tuple? then StatusOf(i.nonce.MIYes?, N(i.nonce) >= Max64) else Skip) }

opaque function Check_NON_ECDSA_LENGTH(i:In):Row { Row("NON_ECDSA_LENGTH", if i.kind.Typed? then StatusOf(!i.form.SigAbsent?, i.form.SigInvalid? || i.form.SigOther?) else Skip) }

opaque function Check_NOT_YET_VALID(i:In):Row { Row("NOT_YET_VALID", if i.kind.Typed? then StatusOf(i.now.MIYes? && i.ex.start.MIYes?, N(i.ex.start) > N(i.now)) else Skip) }

opaque function Check_NO_EXPIRY(i:In):Row { Row("NO_EXPIRY", if i.kind.Typed? then StatusOf(i.ex.deadline.MIYes? || |i.ex.expiry| > 0 || Legacy(i.cl.standard), (i.ex.deadline.MIYes? && N(i.ex.deadline) == i.ex.deadlineCeiling) || (exists a <- i.ex.expiry :: a.value == a.ceiling) || i.ex.daiZero) else Skip) }

opaque function Check_PAYEE_NOT_ALLOWLISTED(i:In):Row { Row("PAYEE_NOT_ALLOWLISTED", if i.kind.Typed? then StatusOf(i.payAllow.JArr? && i.ex.payee.MSYes?, !ContainsAddress(i.payAllow,i.ex.payee)) else Skip) }

opaque function Check_PAYLOAD_DIVERGES_FROM_INTENT(i:In):Row { Row("PAYLOAD_DIVERGES_FROM_INTENT", if i.kind.Typed? then StatusOf(i.intent.JObj?, AddrDiff(Addr(P(i.intent,"payee")),i.ex.payee) || AddrDiff(Addr(P(i.intent,"asset")),i.ex.token) || (Q(P(i.intent,"max_amount")).MIYes? && (exists a <- i.ex.amts :: a.value > N(Q(P(i.intent,"max_amount"))))) || NumDiff(Q(P(i.intent,"chain_id")),i.chain)) else Skip) }

opaque function Check_PERMIT2_DOMAIN_SHAPE(i:In):Row { Row("PERMIT2_DOMAIN_SHAPE", if i.kind.Typed? then StatusOf(IsRouter(i.cl.standard), !(|i.dn| == 3 && U("name") in i.dn && U("chainId") in i.dn && U("verifyingContract") in i.dn && P(i.d,"name") == JStr(U("Permit2")) && i.verifying == MSYes(Permit2Addr))) else Skip) }

opaque function Check_SPENDER_NOT_ALLOWLISTED(i:In):Row { Row("SPENDER_NOT_ALLOWLISTED", if i.kind.Typed? then StatusOf(i.spAllow.JArr? && i.ex.spender.MSYes?, !ContainsAddress(i.spAllow,i.ex.spender)) else Skip) }

opaque function Check_SPENDER_NOT_DECLARED_CONTRACT(i:In):Row { Row("SPENDER_NOT_DECLARED_CONTRACT", if i.kind.Typed? then StatusOf(i.contracts.JArr? && i.ex.spender.MSYes?, !ContainsAddress(i.contracts,i.ex.spender)) else Skip) }

opaque function Check_UNLIMITED_AMOUNT(i:In):Row { Row("UNLIMITED_AMOUNT", if i.kind.Typed? then StatusOf(|i.ex.amts| > 0 || Legacy(i.cl.standard), i.ex.daiAllowed || (exists a <- i.ex.amts :: a.value == a.ceiling)) else Skip) }

opaque function Check_UNRECOGNIZED_TYPE(i:In):Row { Row("UNRECOGNIZED_TYPE", if i.kind.Typed? then if (i.cl.standard == "UNRECOGNIZED") then Flag else Clear else Skip) }

opaque function Check_VALIDITY_BEYOND_POLICY(i:In):Row { Row("VALIDITY_BEYOND_POLICY", if i.kind.Typed? then StatusOf(IsSet(i.ttl) && i.now.MIYes? && i.ex.deadline.MIYes?, Q(i.ttl).MIYes? && N(i.ex.deadline) - N(i.now) > N(Q(i.ttl))) else Skip) }

opaque function Check_VERIFYING_CONTRACT_NOT_ALLOWED(i:In):Row { Row("VERIFYING_CONTRACT_NOT_ALLOWED", if i.kind.Typed? then StatusOf(P(i.p,"allowed_verifying_contracts").JArr? && i.verifying.MSYes?, !ContainsAddress(P(i.p,"allowed_verifying_contracts"),i.verifying)) else Skip) }

opaque function Check_V_FORM_RAW_YPARITY(i:In):Row { Row("V_FORM_RAW_YPARITY", if i.kind.Typed? then StatusOf(i.form.Sig65?, i.form.Sig65? && i.form.v in {0,1}) else Skip) }

opaque function Check_X402_AMOUNT_MISMATCH(i:In):Row { Row("X402_AMOUNT_MISMATCH", if i.kind.Typed? then StatusOf(i.x.JObj? && i.xScheme.MSYes? && i.xAmt.MIYes? && |i.ex.amts| > 0, if i.xScheme == MSYes(U("exact")) then ShortAmount(i.ex.amts) != N(i.xAmt) else if i.xScheme == MSYes(U("upto")) then ShortAmount(i.ex.amts) < N(i.xAmt) else true) else Skip) }

opaque function Check_X402_ASSET_MISMATCH(i:In):Row { Row("X402_ASSET_MISMATCH", if i.kind.Typed? then StatusOf(i.x.JObj? && i.xAsset.MSYes? && i.ex.token.MSYes?, i.ex.token != i.xAsset) else Skip) }

opaque function Check_X402_METHOD_NOT_OFFLINE_CHECKABLE(i:In):Row { Row("X402_METHOD_NOT_OFFLINE_CHECKABLE", if i.kind.Typed? then StatusOf(i.x.JObj?, i.cl.payment == "not_detected") else Skip) }

opaque function Check_X402_NETWORK_MISMATCH(i:In):Row { Row("X402_NETWORK_MISMATCH", if i.kind.Typed? then StatusOf(i.x.JObj? && i.xNetwork.MSYes? && i.networks.JObj? && i.chain.MIYes?, Q(At(i.networks,Text(i.xNetwork))) != i.chain) else Skip) }

opaque function Check_X402_PAYTO_MISMATCH(i:In):Row { Row("X402_PAYTO_MISMATCH", if i.kind.Typed? then StatusOf(i.x.JObj? && i.xPay.MSYes? && i.ex.payee.MSYes?, i.ex.payee != i.xPay) else Skip) }

opaque function Check_Y_PARITY_OUT_OF_RANGE(i:In):Row { Row("Y_PARITY_OUT_OF_RANGE", if i.kind.Tuple? then StatusOf(i.y.MIYes?, N(i.y) !in {0,1}) else Skip) }

opaque function Rows0(i:In):seq<Row> { [Check_AMOUNT_ABOVE_POLICY(i), Check_BLIND_SIGNATURE(i), Check_CHAIN_MISMATCH_ACTIVE(i), Check_CHAIN_NOT_ALLOWED(i), Check_CROSS_CHAIN_AUTHORIZATION(i), Check_DELEGATE_NOT_ALLOWLISTED(i)] }

opaque function Rows1(i:In):seq<Row> { [Check_DELEGATION_CLEAR(i), Check_EIP2_HIGH_S(i), Check_EIP3009_TRANSFER_TO_CONTRACT(i), Check_ERC6492_WRAPPED(i), Check_ERC7730_DESCRIPTOR_MISMATCH(i), Check_EXPIRED(i)] }

opaque function Rows2(i:In):seq<Row> { [Check_HIGH_S(i), Check_LOOKALIKE_TYPE(i), Check_MESSAGE_FIELD_MISSING(i), Check_MESSAGE_FIELD_NOT_IN_TYPES(i), Check_NONCE_OUT_OF_RANGE(i), Check_NON_ECDSA_LENGTH(i)] }

opaque function Rows3(i:In):seq<Row> { [Check_NOT_YET_VALID(i), Check_NO_EXPIRY(i), Check_PAYEE_NOT_ALLOWLISTED(i), Check_PAYLOAD_DIVERGES_FROM_INTENT(i), Check_PERMIT2_DOMAIN_SHAPE(i), Check_SPENDER_NOT_ALLOWLISTED(i)] }

opaque function Rows4(i:In):seq<Row> { [Check_SPENDER_NOT_DECLARED_CONTRACT(i), Check_UNLIMITED_AMOUNT(i), Check_UNRECOGNIZED_TYPE(i), Check_VALIDITY_BEYOND_POLICY(i), Check_VERIFYING_CONTRACT_NOT_ALLOWED(i), Check_V_FORM_RAW_YPARITY(i)] }

opaque function Rows5(i:In):seq<Row> { [Check_X402_AMOUNT_MISMATCH(i), Check_X402_ASSET_MISMATCH(i), Check_X402_METHOD_NOT_OFFLINE_CHECKABLE(i), Check_X402_NETWORK_MISMATCH(i), Check_X402_PAYTO_MISMATCH(i), Check_Y_PARITY_OUT_OF_RANGE(i)] }

opaque function Rows(i:In):seq<Row> {
  if i.kind.Unknown? then [] else Rows0(i) + Rows1(i) + Rows2(i) + Rows3(i) + Rows4(i) + Rows5(i)
}

opaque function Finish(i:In,rows:seq<Row>):Core {
  var ne := Skipped(rows);
  var e := |rows| - |ne|; var f := Count(rows,Flag);
  Core(IsOutside(i),IsRefused(i),i.kind,i.cl,rows,ne,e,f,Conf(e,f))
}

lemma Prove_Mode(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures r.mode == i.kind
{
  hide *;
  reveal Finish();
}

lemma Prove_Outside(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures r.outside <==> (i.kind.Typed? && (i.diff.bad || (exists kv <- Fields(i.bound) :: ProtoKey(kv.0) && At(i.d,kv.0).JMissing?)))
{
  hide *;
  reveal Finish();
  reveal IsOutside();
}

lemma Prove_Refusal(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures r.refused <==> (i.kind.Typed? && (i.diff.throws || (exists kv <- Fields(i.bound) :: (kv.0 !in {U("chainId"),U("verifyingContract")} && (Show(kv.1,33).MSNo? || Show(At(i.d,kv.0),33).MSNo?)))))
{
  hide *;
  reveal Finish();
  reveal IsRefused();
}

lemma Prove_Class(pp:J,r:Core)
  requires r == Finish(Input(pp),Rows(Input(pp)))
  ensures var td := P(pp,"typed_data"); var ty := P(td,"types"); var mk := P(td,"message"); var msg := if mk.JObj? then mk else Blank; var m := Mode(pp); var p := Txt(P(td,"primaryType")); var e := Encoding(p,ty); var canonical := Standard(Text(e)); var w := canonical == "UNRECOGNIZED" && WitnessCandidate(p,e); var k := if w then "PERMIT2_PERMIT_WITNESS_TRANSFER_FROM" else canonical; var wit := if w then WitnessType(p,ty) else MSNo; r.classification == (if m.Typed? then Cls(k,p,e,wit,wit == MSYes(NamedWitness),e.MSYes? && !w && canonical == "UNRECOGNIZED" && KnownStruct(Text(p)),EntryCount(k,msg),Payment(k)) else Cls(if m.Raw? then "BLIND_HASH" else if m.Tuple? then "EIP7702_AUTHORIZATION_TUPLE" else "NOT_CLASSIFIED",MSNo,MSNo,MSNo,false,false,MINo,"not_detected"))
{
  hide *;
  reveal Finish();
  reveal Input();
  reveal Classify();
  reveal BasicCls();
}

lemma Prove_RowsLength(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures |r.checks| == (if i.kind.Unknown? then 0 else 36)
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
}

lemma Prove_AMOUNT_ABOVE_POLICY(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 0 < |r.checks| ==> r.checks[0] == (Row("AMOUNT_ABOVE_POLICY", if i.kind.Typed? then if !(i.caps.JObj? && |i.ex.amts| > 0) then Skip else if (exists a <- i.ex.amts :: CapLookup(i.caps,a).MIYes? && a.value > N(CapLookup(i.caps,a))) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_AMOUNT_ABOVE_POLICY();
}

lemma Prove_BLIND_SIGNATURE(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 1 < |r.checks| ==> r.checks[1] == (Row("BLIND_SIGNATURE", if i.kind.Raw? then Flag else Clear))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_BLIND_SIGNATURE();
}

lemma Prove_CHAIN_MISMATCH_ACTIVE(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 2 < |r.checks| ==> r.checks[2] == (Row("CHAIN_MISMATCH_ACTIVE", if i.kind.Typed? then if !(IsSet(i.active) && i.chain.MIYes?) then Skip else if (Q(i.active) != i.chain) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_CHAIN_MISMATCH_ACTIVE();
}

lemma Prove_CHAIN_NOT_ALLOWED(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 3 < |r.checks| ==> r.checks[3] == (Row("CHAIN_NOT_ALLOWED", if i.kind.Typed? then if !(P(i.p,"allowed_chain_ids").JArr? && i.chain.MIYes?) then Skip else if (!(exists a <- Arr(P(i.p,"allowed_chain_ids")) :: Q(a) == i.chain)) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_CHAIN_NOT_ALLOWED();
}

lemma Prove_CROSS_CHAIN_AUTHORIZATION(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 4 < |r.checks| ==> r.checks[4] == (Row("CROSS_CHAIN_AUTHORIZATION", if i.kind.Tuple? then if !(i.tupChain.MIYes?) then Skip else if (i.tupChain == MIYes(0)) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_CROSS_CHAIN_AUTHORIZATION();
}

lemma Prove_DELEGATE_NOT_ALLOWLISTED(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 5 < |r.checks| ==> r.checks[5] == (Row("DELEGATE_NOT_ALLOWLISTED", if i.kind.Tuple? then if !(i.delAccept.JArr? && i.delegate.MSYes? && i.delegate != MSYes(ZeroAddr)) then Skip else if (!ContainsAddress(i.delAccept,i.delegate)) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_DELEGATE_NOT_ALLOWLISTED();
}

lemma Prove_DELEGATION_CLEAR(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 6 < |r.checks| ==> r.checks[6] == (Row("DELEGATION_CLEAR", if i.kind.Tuple? then if !(i.delegate.MSYes?) then Skip else if (i.delegate == MSYes(ZeroAddr)) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_DELEGATION_CLEAR();
}

lemma Prove_EIP2_HIGH_S(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 7 < |r.checks| ==> r.checks[7] == (Row("EIP2_HIGH_S", if i.kind.Tuple? then if !(i.ts.MIYes?) then Skip else if (N(i.ts) > Half) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_EIP2_HIGH_S();
}

lemma Prove_EIP3009_TRANSFER_TO_CONTRACT(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 8 < |r.checks| ==> r.checks[8] == (Row("EIP3009_TRANSFER_TO_CONTRACT", if i.kind.Typed? then if !(i.contracts.JArr? && i.cl.standard == "EIP3009_TRANSFER_WITH_AUTHORIZATION" && i.ex.payee.MSYes?) then Skip else if (ContainsAddress(i.contracts,i.ex.payee)) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_EIP3009_TRANSFER_TO_CONTRACT();
}

lemma Prove_ERC6492_WRAPPED(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 9 < |r.checks| ==> r.checks[9] == (Row("ERC6492_WRAPPED", if i.kind.Typed? then if !(!i.form.SigAbsent?) then Skip else if (i.form.SigWrap?) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_ERC6492_WRAPPED();
}

lemma Prove_ERC7730_DESCRIPTOR_MISMATCH(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 10 < |r.checks| ==> r.checks[10] == (Row("ERC7730_DESCRIPTOR_MISMATCH", if i.kind.Typed? then if !(i.desc.JObj?) then Skip else if ((exists kv <- Fields(i.bound) :: !DescValue(kv.0,kv.1,At(i.d,kv.0))) || (i.deployments.JArr? && !(exists dep <- Arr(i.deployments) :: dep.JObj? && i.chain.MIYes? && i.verifying.MSYes? && Q(P(dep,"chainId")) == i.chain && Addr(P(dep,"address")) == i.verifying))) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_ERC7730_DESCRIPTOR_MISMATCH();
}

lemma Prove_EXPIRED(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 11 < |r.checks| ==> r.checks[11] == (Row("EXPIRED", if i.kind.Typed? then if !(i.now.MIYes? && i.ex.deadline.MIYes?) then Skip else if (N(i.ex.deadline) < N(i.now)) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_EXPIRED();
}

lemma Prove_HIGH_S(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 12 < |r.checks| ==> r.checks[12] == (Row("HIGH_S", if i.kind.Typed? then if !(i.form.Sig65? || i.form.SigCompact?) then Skip else if ((i.form.Sig65? || i.form.SigCompact?) && i.form.s > Half) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_HIGH_S();
}

lemma Prove_LOOKALIKE_TYPE(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 13 < |r.checks| ==> r.checks[13] == (Row("LOOKALIKE_TYPE", if i.kind.Typed? then if (i.cl.lookalike) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_LOOKALIKE_TYPE();
}

lemma Prove_MESSAGE_FIELD_MISSING(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 14 < |r.checks| ==> r.checks[14] == (Row("MESSAGE_FIELD_MISSING", if i.kind.Typed? then if !(i.shape) then Skip else if (i.diff.missing) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_MESSAGE_FIELD_MISSING();
}

lemma Prove_MESSAGE_FIELD_NOT_IN_TYPES(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 15 < |r.checks| ==> r.checks[15] == (Row("MESSAGE_FIELD_NOT_IN_TYPES", if i.kind.Typed? then if !(i.shape) then Skip else if (i.diff.extra) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_MESSAGE_FIELD_NOT_IN_TYPES();
}

lemma Prove_NONCE_OUT_OF_RANGE(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 16 < |r.checks| ==> r.checks[16] == (Row("NONCE_OUT_OF_RANGE", if i.kind.Tuple? then if !(i.nonce.MIYes?) then Skip else if (N(i.nonce) >= Max64) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_NONCE_OUT_OF_RANGE();
}

lemma Prove_NON_ECDSA_LENGTH(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 17 < |r.checks| ==> r.checks[17] == (Row("NON_ECDSA_LENGTH", if i.kind.Typed? then if !(!i.form.SigAbsent?) then Skip else if (i.form.SigInvalid? || i.form.SigOther?) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_NON_ECDSA_LENGTH();
}

lemma Prove_NOT_YET_VALID(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 18 < |r.checks| ==> r.checks[18] == (Row("NOT_YET_VALID", if i.kind.Typed? then if !(i.now.MIYes? && i.ex.start.MIYes?) then Skip else if (N(i.ex.start) > N(i.now)) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_NOT_YET_VALID();
}

lemma Prove_NO_EXPIRY(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 19 < |r.checks| ==> r.checks[19] == (Row("NO_EXPIRY", if i.kind.Typed? then if !(i.ex.deadline.MIYes? || |i.ex.expiry| > 0 || Legacy(i.cl.standard)) then Skip else if ((i.ex.deadline.MIYes? && N(i.ex.deadline) == i.ex.deadlineCeiling) || (exists a <- i.ex.expiry :: a.value == a.ceiling) || i.ex.daiZero) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_NO_EXPIRY();
}

lemma Prove_PAYEE_NOT_ALLOWLISTED(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 20 < |r.checks| ==> r.checks[20] == (Row("PAYEE_NOT_ALLOWLISTED", if i.kind.Typed? then if !(i.payAllow.JArr? && i.ex.payee.MSYes?) then Skip else if (!ContainsAddress(i.payAllow,i.ex.payee)) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_PAYEE_NOT_ALLOWLISTED();
}

lemma Prove_PAYLOAD_DIVERGES_FROM_INTENT(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 21 < |r.checks| ==> r.checks[21] == (Row("PAYLOAD_DIVERGES_FROM_INTENT", if i.kind.Typed? then if !(i.intent.JObj?) then Skip else if (AddrDiff(Addr(P(i.intent,"payee")),i.ex.payee) || AddrDiff(Addr(P(i.intent,"asset")),i.ex.token) || (Q(P(i.intent,"max_amount")).MIYes? && (exists a <- i.ex.amts :: a.value > N(Q(P(i.intent,"max_amount"))))) || NumDiff(Q(P(i.intent,"chain_id")),i.chain)) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_PAYLOAD_DIVERGES_FROM_INTENT();
}

lemma Prove_PERMIT2_DOMAIN_SHAPE(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 22 < |r.checks| ==> r.checks[22] == (Row("PERMIT2_DOMAIN_SHAPE", if i.kind.Typed? then if !(IsRouter(i.cl.standard)) then Skip else if (!(|i.dn| == 3 && U("name") in i.dn && U("chainId") in i.dn && U("verifyingContract") in i.dn && P(i.d,"name") == JStr(U("Permit2")) && i.verifying == MSYes(Permit2Addr))) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_PERMIT2_DOMAIN_SHAPE();
}

lemma Prove_SPENDER_NOT_ALLOWLISTED(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 23 < |r.checks| ==> r.checks[23] == (Row("SPENDER_NOT_ALLOWLISTED", if i.kind.Typed? then if !(i.spAllow.JArr? && i.ex.spender.MSYes?) then Skip else if (!ContainsAddress(i.spAllow,i.ex.spender)) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_SPENDER_NOT_ALLOWLISTED();
}

lemma Prove_SPENDER_NOT_DECLARED_CONTRACT(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 24 < |r.checks| ==> r.checks[24] == (Row("SPENDER_NOT_DECLARED_CONTRACT", if i.kind.Typed? then if !(i.contracts.JArr? && i.ex.spender.MSYes?) then Skip else if (!ContainsAddress(i.contracts,i.ex.spender)) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_SPENDER_NOT_DECLARED_CONTRACT();
}

lemma Prove_UNLIMITED_AMOUNT(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 25 < |r.checks| ==> r.checks[25] == (Row("UNLIMITED_AMOUNT", if i.kind.Typed? then if !(|i.ex.amts| > 0 || Legacy(i.cl.standard)) then Skip else if (i.ex.daiAllowed || (exists a <- i.ex.amts :: a.value == a.ceiling)) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_UNLIMITED_AMOUNT();
}

lemma Prove_UNRECOGNIZED_TYPE(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 26 < |r.checks| ==> r.checks[26] == (Row("UNRECOGNIZED_TYPE", if i.kind.Typed? then if (i.cl.standard == "UNRECOGNIZED") then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_UNRECOGNIZED_TYPE();
}

lemma Prove_VALIDITY_BEYOND_POLICY(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 27 < |r.checks| ==> r.checks[27] == (Row("VALIDITY_BEYOND_POLICY", if i.kind.Typed? then if !(IsSet(i.ttl) && i.now.MIYes? && i.ex.deadline.MIYes?) then Skip else if (Q(i.ttl).MIYes? && N(i.ex.deadline) - N(i.now) > N(Q(i.ttl))) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_VALIDITY_BEYOND_POLICY();
}

lemma Prove_VERIFYING_CONTRACT_NOT_ALLOWED(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 28 < |r.checks| ==> r.checks[28] == (Row("VERIFYING_CONTRACT_NOT_ALLOWED", if i.kind.Typed? then if !(P(i.p,"allowed_verifying_contracts").JArr? && i.verifying.MSYes?) then Skip else if (!ContainsAddress(P(i.p,"allowed_verifying_contracts"),i.verifying)) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_VERIFYING_CONTRACT_NOT_ALLOWED();
}

lemma Prove_V_FORM_RAW_YPARITY(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 29 < |r.checks| ==> r.checks[29] == (Row("V_FORM_RAW_YPARITY", if i.kind.Typed? then if !(i.form.Sig65?) then Skip else if (i.form.Sig65? && i.form.v in {0,1}) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_V_FORM_RAW_YPARITY();
}

lemma Prove_X402_AMOUNT_MISMATCH(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 30 < |r.checks| ==> r.checks[30] == (Row("X402_AMOUNT_MISMATCH", if i.kind.Typed? then if !(i.x.JObj? && i.xScheme.MSYes? && i.xAmt.MIYes? && |i.ex.amts| > 0) then Skip else if (if i.xScheme == MSYes(U("exact")) then ShortAmount(i.ex.amts) != N(i.xAmt) else if i.xScheme == MSYes(U("upto")) then ShortAmount(i.ex.amts) < N(i.xAmt) else true) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_X402_AMOUNT_MISMATCH();
}

lemma Prove_X402_ASSET_MISMATCH(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 31 < |r.checks| ==> r.checks[31] == (Row("X402_ASSET_MISMATCH", if i.kind.Typed? then if !(i.x.JObj? && i.xAsset.MSYes? && i.ex.token.MSYes?) then Skip else if (i.ex.token != i.xAsset) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_X402_ASSET_MISMATCH();
}

lemma Prove_X402_METHOD_NOT_OFFLINE_CHECKABLE(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 32 < |r.checks| ==> r.checks[32] == (Row("X402_METHOD_NOT_OFFLINE_CHECKABLE", if i.kind.Typed? then if !(i.x.JObj?) then Skip else if (i.cl.payment == "not_detected") then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_X402_METHOD_NOT_OFFLINE_CHECKABLE();
}

lemma Prove_X402_NETWORK_MISMATCH(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 33 < |r.checks| ==> r.checks[33] == (Row("X402_NETWORK_MISMATCH", if i.kind.Typed? then if !(i.x.JObj? && i.xNetwork.MSYes? && i.networks.JObj? && i.chain.MIYes?) then Skip else if (Q(At(i.networks,Text(i.xNetwork))) != i.chain) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_X402_NETWORK_MISMATCH();
}

lemma Prove_X402_PAYTO_MISMATCH(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 34 < |r.checks| ==> r.checks[34] == (Row("X402_PAYTO_MISMATCH", if i.kind.Typed? then if !(i.x.JObj? && i.xPay.MSYes? && i.ex.payee.MSYes?) then Skip else if (i.ex.payee != i.xPay) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_X402_PAYTO_MISMATCH();
}

lemma Prove_Y_PARITY_OUT_OF_RANGE(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures 35 < |r.checks| ==> r.checks[35] == (Row("Y_PARITY_OUT_OF_RANGE", if i.kind.Tuple? then if !(i.y.MIYes?) then Skip else if (N(i.y) !in {0,1}) then Flag else Clear else Skip))
{
  hide *;
  reveal Finish();
  reveal Rows();
  reveal StatusOf();
  reveal Rows0();
  reveal Rows1();
  reveal Rows2();
  reveal Rows3();
  reveal Rows4();
  reveal Rows5();
  reveal Check_Y_PARITY_OUT_OF_RANGE();
}

lemma Prove_Skipped(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures r.notEval == Skipped(r.checks)
{
  hide *;
  reveal Finish();
}

lemma Prove_Evaluated(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures r.evalCount == |r.checks| - |r.notEval|
{
  hide *;
  reveal Finish();
}

lemma Prove_Flagged(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures r.flagCount == Count(r.checks,Flag)
{
  hide *;
  reveal Finish();
}

lemma Prove_Conformance(i:In,r:Core)
  requires r == Finish(i,Rows(i))
  ensures r.conformance == (if r.evalCount == 0 then "INDETERMINATE" else if r.flagCount > 0 then "DEVIATES" else "CONFORMS")
{
  hide *;
  reveal Finish();
  reveal Conf();
}

method TwinCompute(pp:J) returns (r:Core)
  ensures var i := Input(pp); r.mode == i.kind
  ensures var i := Input(pp); r.outside <==> (i.kind.Typed? && (i.diff.bad || (exists kv <- Fields(i.bound) :: ProtoKey(kv.0) && At(i.d,kv.0).JMissing?)))
  ensures var i := Input(pp); r.refused <==> (i.kind.Typed? && (i.diff.throws || (exists kv <- Fields(i.bound) :: (kv.0 !in {U("chainId"),U("verifyingContract")} && (Show(kv.1,33).MSNo? || Show(At(i.d,kv.0),33).MSNo?)))))
  ensures var td := P(pp,"typed_data"); var ty := P(td,"types"); var mk := P(td,"message"); var msg := if mk.JObj? then mk else Blank; var m := Mode(pp); var p := Txt(P(td,"primaryType")); var e := Encoding(p,ty); var canonical := Standard(Text(e)); var w := canonical == "UNRECOGNIZED" && WitnessCandidate(p,e); var k := if w then "PERMIT2_PERMIT_WITNESS_TRANSFER_FROM" else canonical; var wit := if w then WitnessType(p,ty) else MSNo; r.classification == (if m.Typed? then Cls(k,p,e,wit,wit == MSYes(NamedWitness),e.MSYes? && !w && canonical == "UNRECOGNIZED" && KnownStruct(Text(p)),EntryCount(k,msg),Payment(k)) else Cls(if m.Raw? then "BLIND_HASH" else if m.Tuple? then "EIP7702_AUTHORIZATION_TUPLE" else "NOT_CLASSIFIED",MSNo,MSNo,MSNo,false,false,MINo,"not_detected"))
  ensures var i := Input(pp); |r.checks| == (if i.kind.Unknown? then 0 else 36)
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[0] == (Row("AMOUNT_ABOVE_POLICY", if i.kind.Typed? then if !(i.caps.JObj? && |i.ex.amts| > 0) then Skip else if (exists a <- i.ex.amts :: CapLookup(i.caps,a).MIYes? && a.value > N(CapLookup(i.caps,a))) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[1] == (Row("BLIND_SIGNATURE", if i.kind.Raw? then Flag else Clear))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[2] == (Row("CHAIN_MISMATCH_ACTIVE", if i.kind.Typed? then if !(IsSet(i.active) && i.chain.MIYes?) then Skip else if (Q(i.active) != i.chain) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[3] == (Row("CHAIN_NOT_ALLOWED", if i.kind.Typed? then if !(P(i.p,"allowed_chain_ids").JArr? && i.chain.MIYes?) then Skip else if (!(exists a <- Arr(P(i.p,"allowed_chain_ids")) :: Q(a) == i.chain)) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[4] == (Row("CROSS_CHAIN_AUTHORIZATION", if i.kind.Tuple? then if !(i.tupChain.MIYes?) then Skip else if (i.tupChain == MIYes(0)) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[5] == (Row("DELEGATE_NOT_ALLOWLISTED", if i.kind.Tuple? then if !(i.delAccept.JArr? && i.delegate.MSYes? && i.delegate != MSYes(ZeroAddr)) then Skip else if (!ContainsAddress(i.delAccept,i.delegate)) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[6] == (Row("DELEGATION_CLEAR", if i.kind.Tuple? then if !(i.delegate.MSYes?) then Skip else if (i.delegate == MSYes(ZeroAddr)) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[7] == (Row("EIP2_HIGH_S", if i.kind.Tuple? then if !(i.ts.MIYes?) then Skip else if (N(i.ts) > Half) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[8] == (Row("EIP3009_TRANSFER_TO_CONTRACT", if i.kind.Typed? then if !(i.contracts.JArr? && i.cl.standard == "EIP3009_TRANSFER_WITH_AUTHORIZATION" && i.ex.payee.MSYes?) then Skip else if (ContainsAddress(i.contracts,i.ex.payee)) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[9] == (Row("ERC6492_WRAPPED", if i.kind.Typed? then if !(!i.form.SigAbsent?) then Skip else if (i.form.SigWrap?) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[10] == (Row("ERC7730_DESCRIPTOR_MISMATCH", if i.kind.Typed? then if !(i.desc.JObj?) then Skip else if ((exists kv <- Fields(i.bound) :: !DescValue(kv.0,kv.1,At(i.d,kv.0))) || (i.deployments.JArr? && !(exists dep <- Arr(i.deployments) :: dep.JObj? && i.chain.MIYes? && i.verifying.MSYes? && Q(P(dep,"chainId")) == i.chain && Addr(P(dep,"address")) == i.verifying))) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[11] == (Row("EXPIRED", if i.kind.Typed? then if !(i.now.MIYes? && i.ex.deadline.MIYes?) then Skip else if (N(i.ex.deadline) < N(i.now)) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[12] == (Row("HIGH_S", if i.kind.Typed? then if !(i.form.Sig65? || i.form.SigCompact?) then Skip else if ((i.form.Sig65? || i.form.SigCompact?) && i.form.s > Half) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[13] == (Row("LOOKALIKE_TYPE", if i.kind.Typed? then if (i.cl.lookalike) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[14] == (Row("MESSAGE_FIELD_MISSING", if i.kind.Typed? then if !(i.shape) then Skip else if (i.diff.missing) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[15] == (Row("MESSAGE_FIELD_NOT_IN_TYPES", if i.kind.Typed? then if !(i.shape) then Skip else if (i.diff.extra) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[16] == (Row("NONCE_OUT_OF_RANGE", if i.kind.Tuple? then if !(i.nonce.MIYes?) then Skip else if (N(i.nonce) >= Max64) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[17] == (Row("NON_ECDSA_LENGTH", if i.kind.Typed? then if !(!i.form.SigAbsent?) then Skip else if (i.form.SigInvalid? || i.form.SigOther?) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[18] == (Row("NOT_YET_VALID", if i.kind.Typed? then if !(i.now.MIYes? && i.ex.start.MIYes?) then Skip else if (N(i.ex.start) > N(i.now)) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[19] == (Row("NO_EXPIRY", if i.kind.Typed? then if !(i.ex.deadline.MIYes? || |i.ex.expiry| > 0 || Legacy(i.cl.standard)) then Skip else if ((i.ex.deadline.MIYes? && N(i.ex.deadline) == i.ex.deadlineCeiling) || (exists a <- i.ex.expiry :: a.value == a.ceiling) || i.ex.daiZero) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[20] == (Row("PAYEE_NOT_ALLOWLISTED", if i.kind.Typed? then if !(i.payAllow.JArr? && i.ex.payee.MSYes?) then Skip else if (!ContainsAddress(i.payAllow,i.ex.payee)) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[21] == (Row("PAYLOAD_DIVERGES_FROM_INTENT", if i.kind.Typed? then if !(i.intent.JObj?) then Skip else if (AddrDiff(Addr(P(i.intent,"payee")),i.ex.payee) || AddrDiff(Addr(P(i.intent,"asset")),i.ex.token) || (Q(P(i.intent,"max_amount")).MIYes? && (exists a <- i.ex.amts :: a.value > N(Q(P(i.intent,"max_amount"))))) || NumDiff(Q(P(i.intent,"chain_id")),i.chain)) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[22] == (Row("PERMIT2_DOMAIN_SHAPE", if i.kind.Typed? then if !(IsRouter(i.cl.standard)) then Skip else if (!(|i.dn| == 3 && U("name") in i.dn && U("chainId") in i.dn && U("verifyingContract") in i.dn && P(i.d,"name") == JStr(U("Permit2")) && i.verifying == MSYes(Permit2Addr))) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[23] == (Row("SPENDER_NOT_ALLOWLISTED", if i.kind.Typed? then if !(i.spAllow.JArr? && i.ex.spender.MSYes?) then Skip else if (!ContainsAddress(i.spAllow,i.ex.spender)) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[24] == (Row("SPENDER_NOT_DECLARED_CONTRACT", if i.kind.Typed? then if !(i.contracts.JArr? && i.ex.spender.MSYes?) then Skip else if (!ContainsAddress(i.contracts,i.ex.spender)) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[25] == (Row("UNLIMITED_AMOUNT", if i.kind.Typed? then if !(|i.ex.amts| > 0 || Legacy(i.cl.standard)) then Skip else if (i.ex.daiAllowed || (exists a <- i.ex.amts :: a.value == a.ceiling)) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[26] == (Row("UNRECOGNIZED_TYPE", if i.kind.Typed? then if (i.cl.standard == "UNRECOGNIZED") then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[27] == (Row("VALIDITY_BEYOND_POLICY", if i.kind.Typed? then if !(IsSet(i.ttl) && i.now.MIYes? && i.ex.deadline.MIYes?) then Skip else if (Q(i.ttl).MIYes? && N(i.ex.deadline) - N(i.now) > N(Q(i.ttl))) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[28] == (Row("VERIFYING_CONTRACT_NOT_ALLOWED", if i.kind.Typed? then if !(P(i.p,"allowed_verifying_contracts").JArr? && i.verifying.MSYes?) then Skip else if (!ContainsAddress(P(i.p,"allowed_verifying_contracts"),i.verifying)) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[29] == (Row("V_FORM_RAW_YPARITY", if i.kind.Typed? then if !(i.form.Sig65?) then Skip else if (i.form.Sig65? && i.form.v in {0,1}) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[30] == (Row("X402_AMOUNT_MISMATCH", if i.kind.Typed? then if !(i.x.JObj? && i.xScheme.MSYes? && i.xAmt.MIYes? && |i.ex.amts| > 0) then Skip else if (if i.xScheme == MSYes(U("exact")) then ShortAmount(i.ex.amts) != N(i.xAmt) else if i.xScheme == MSYes(U("upto")) then ShortAmount(i.ex.amts) < N(i.xAmt) else true) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[31] == (Row("X402_ASSET_MISMATCH", if i.kind.Typed? then if !(i.x.JObj? && i.xAsset.MSYes? && i.ex.token.MSYes?) then Skip else if (i.ex.token != i.xAsset) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[32] == (Row("X402_METHOD_NOT_OFFLINE_CHECKABLE", if i.kind.Typed? then if !(i.x.JObj?) then Skip else if (i.cl.payment == "not_detected") then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[33] == (Row("X402_NETWORK_MISMATCH", if i.kind.Typed? then if !(i.x.JObj? && i.xNetwork.MSYes? && i.networks.JObj? && i.chain.MIYes?) then Skip else if (Q(At(i.networks,Text(i.xNetwork))) != i.chain) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[34] == (Row("X402_PAYTO_MISMATCH", if i.kind.Typed? then if !(i.x.JObj? && i.xPay.MSYes? && i.ex.payee.MSYes?) then Skip else if (i.ex.payee != i.xPay) then Flag else Clear else Skip))
  ensures var i := Input(pp); !i.kind.Unknown? ==> r.checks[35] == (Row("Y_PARITY_OUT_OF_RANGE", if i.kind.Tuple? then if !(i.y.MIYes?) then Skip else if (N(i.y) !in {0,1}) then Flag else Clear else Skip))
  ensures r.notEval == Skipped(r.checks)
  ensures r.evalCount == |r.checks| - |r.notEval|
  ensures r.flagCount == Count(r.checks,Flag)
  ensures r.conformance == (if r.evalCount == 0 then "INDETERMINATE" else if r.flagCount > 0 then "DEVIATES" else "CONFORMS")
{
  hide *;
  var i := Input(pp);
  r := Finish(i,Rows(i));
  Prove_Mode(i,r);
  Prove_Outside(i,r);
  Prove_Refusal(i,r);
  Prove_Class(pp,r);
  Prove_RowsLength(i,r);
  Prove_AMOUNT_ABOVE_POLICY(i,r);
  Prove_BLIND_SIGNATURE(i,r);
  Prove_CHAIN_MISMATCH_ACTIVE(i,r);
  Prove_CHAIN_NOT_ALLOWED(i,r);
  Prove_CROSS_CHAIN_AUTHORIZATION(i,r);
  Prove_DELEGATE_NOT_ALLOWLISTED(i,r);
  Prove_DELEGATION_CLEAR(i,r);
  Prove_EIP2_HIGH_S(i,r);
  Prove_EIP3009_TRANSFER_TO_CONTRACT(i,r);
  Prove_ERC6492_WRAPPED(i,r);
  Prove_ERC7730_DESCRIPTOR_MISMATCH(i,r);
  Prove_EXPIRED(i,r);
  Prove_HIGH_S(i,r);
  Prove_LOOKALIKE_TYPE(i,r);
  Prove_MESSAGE_FIELD_MISSING(i,r);
  Prove_MESSAGE_FIELD_NOT_IN_TYPES(i,r);
  Prove_NONCE_OUT_OF_RANGE(i,r);
  Prove_NON_ECDSA_LENGTH(i,r);
  Prove_NOT_YET_VALID(i,r);
  Prove_NO_EXPIRY(i,r);
  Prove_PAYEE_NOT_ALLOWLISTED(i,r);
  Prove_PAYLOAD_DIVERGES_FROM_INTENT(i,r);
  Prove_PERMIT2_DOMAIN_SHAPE(i,r);
  Prove_SPENDER_NOT_ALLOWLISTED(i,r);
  Prove_SPENDER_NOT_DECLARED_CONTRACT(i,r);
  Prove_UNLIMITED_AMOUNT(i,r);
  Prove_UNRECOGNIZED_TYPE(i,r);
  Prove_VALIDITY_BEYOND_POLICY(i,r);
  Prove_VERIFYING_CONTRACT_NOT_ALLOWED(i,r);
  Prove_V_FORM_RAW_YPARITY(i,r);
  Prove_X402_AMOUNT_MISMATCH(i,r);
  Prove_X402_ASSET_MISMATCH(i,r);
  Prove_X402_METHOD_NOT_OFFLINE_CHECKABLE(i,r);
  Prove_X402_NETWORK_MISMATCH(i,r);
  Prove_X402_PAYTO_MISMATCH(i,r);
  Prove_Y_PARITY_OUT_OF_RANGE(i,r);
  Prove_Skipped(i,r);
  Prove_Evaluated(i,r);
  Prove_Flagged(i,r);
  Prove_Conformance(i,r);
}

method TwinComputeFull(pp:J) returns (r:Core)
{
  r := TwinCompute(pp);
}

method AssertSpec(pp:J)
{
  hide *;
  var r := TwinCompute(pp);
  assert var i := Input(pp); r.mode == i.kind;
  assert var i := Input(pp); r.outside <==> (i.kind.Typed? && (i.diff.bad || (exists kv <- Fields(i.bound) :: ProtoKey(kv.0) && At(i.d,kv.0).JMissing?)));
  assert var i := Input(pp); r.refused <==> (i.kind.Typed? && (i.diff.throws || (exists kv <- Fields(i.bound) :: (kv.0 !in {U("chainId"),U("verifyingContract")} && (Show(kv.1,33).MSNo? || Show(At(i.d,kv.0),33).MSNo?)))));
  assert var td := P(pp,"typed_data"); var ty := P(td,"types"); var mk := P(td,"message"); var msg := if mk.JObj? then mk else Blank; var m := Mode(pp); var p := Txt(P(td,"primaryType")); var e := Encoding(p,ty); var canonical := Standard(Text(e)); var w := canonical == "UNRECOGNIZED" && WitnessCandidate(p,e); var k := if w then "PERMIT2_PERMIT_WITNESS_TRANSFER_FROM" else canonical; var wit := if w then WitnessType(p,ty) else MSNo; r.classification == (if m.Typed? then Cls(k,p,e,wit,wit == MSYes(NamedWitness),e.MSYes? && !w && canonical == "UNRECOGNIZED" && KnownStruct(Text(p)),EntryCount(k,msg),Payment(k)) else Cls(if m.Raw? then "BLIND_HASH" else if m.Tuple? then "EIP7702_AUTHORIZATION_TUPLE" else "NOT_CLASSIFIED",MSNo,MSNo,MSNo,false,false,MINo,"not_detected"));
  assert var i := Input(pp); |r.checks| == (if i.kind.Unknown? then 0 else 36);
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[0] == (Row("AMOUNT_ABOVE_POLICY", if i.kind.Typed? then if !(i.caps.JObj? && |i.ex.amts| > 0) then Skip else if (exists a <- i.ex.amts :: CapLookup(i.caps,a).MIYes? && a.value > N(CapLookup(i.caps,a))) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[1] == (Row("BLIND_SIGNATURE", if i.kind.Raw? then Flag else Clear));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[2] == (Row("CHAIN_MISMATCH_ACTIVE", if i.kind.Typed? then if !(IsSet(i.active) && i.chain.MIYes?) then Skip else if (Q(i.active) != i.chain) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[3] == (Row("CHAIN_NOT_ALLOWED", if i.kind.Typed? then if !(P(i.p,"allowed_chain_ids").JArr? && i.chain.MIYes?) then Skip else if (!(exists a <- Arr(P(i.p,"allowed_chain_ids")) :: Q(a) == i.chain)) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[4] == (Row("CROSS_CHAIN_AUTHORIZATION", if i.kind.Tuple? then if !(i.tupChain.MIYes?) then Skip else if (i.tupChain == MIYes(0)) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[5] == (Row("DELEGATE_NOT_ALLOWLISTED", if i.kind.Tuple? then if !(i.delAccept.JArr? && i.delegate.MSYes? && i.delegate != MSYes(ZeroAddr)) then Skip else if (!ContainsAddress(i.delAccept,i.delegate)) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[6] == (Row("DELEGATION_CLEAR", if i.kind.Tuple? then if !(i.delegate.MSYes?) then Skip else if (i.delegate == MSYes(ZeroAddr)) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[7] == (Row("EIP2_HIGH_S", if i.kind.Tuple? then if !(i.ts.MIYes?) then Skip else if (N(i.ts) > Half) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[8] == (Row("EIP3009_TRANSFER_TO_CONTRACT", if i.kind.Typed? then if !(i.contracts.JArr? && i.cl.standard == "EIP3009_TRANSFER_WITH_AUTHORIZATION" && i.ex.payee.MSYes?) then Skip else if (ContainsAddress(i.contracts,i.ex.payee)) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[9] == (Row("ERC6492_WRAPPED", if i.kind.Typed? then if !(!i.form.SigAbsent?) then Skip else if (i.form.SigWrap?) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[10] == (Row("ERC7730_DESCRIPTOR_MISMATCH", if i.kind.Typed? then if !(i.desc.JObj?) then Skip else if ((exists kv <- Fields(i.bound) :: !DescValue(kv.0,kv.1,At(i.d,kv.0))) || (i.deployments.JArr? && !(exists dep <- Arr(i.deployments) :: dep.JObj? && i.chain.MIYes? && i.verifying.MSYes? && Q(P(dep,"chainId")) == i.chain && Addr(P(dep,"address")) == i.verifying))) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[11] == (Row("EXPIRED", if i.kind.Typed? then if !(i.now.MIYes? && i.ex.deadline.MIYes?) then Skip else if (N(i.ex.deadline) < N(i.now)) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[12] == (Row("HIGH_S", if i.kind.Typed? then if !(i.form.Sig65? || i.form.SigCompact?) then Skip else if ((i.form.Sig65? || i.form.SigCompact?) && i.form.s > Half) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[13] == (Row("LOOKALIKE_TYPE", if i.kind.Typed? then if (i.cl.lookalike) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[14] == (Row("MESSAGE_FIELD_MISSING", if i.kind.Typed? then if !(i.shape) then Skip else if (i.diff.missing) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[15] == (Row("MESSAGE_FIELD_NOT_IN_TYPES", if i.kind.Typed? then if !(i.shape) then Skip else if (i.diff.extra) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[16] == (Row("NONCE_OUT_OF_RANGE", if i.kind.Tuple? then if !(i.nonce.MIYes?) then Skip else if (N(i.nonce) >= Max64) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[17] == (Row("NON_ECDSA_LENGTH", if i.kind.Typed? then if !(!i.form.SigAbsent?) then Skip else if (i.form.SigInvalid? || i.form.SigOther?) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[18] == (Row("NOT_YET_VALID", if i.kind.Typed? then if !(i.now.MIYes? && i.ex.start.MIYes?) then Skip else if (N(i.ex.start) > N(i.now)) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[19] == (Row("NO_EXPIRY", if i.kind.Typed? then if !(i.ex.deadline.MIYes? || |i.ex.expiry| > 0 || Legacy(i.cl.standard)) then Skip else if ((i.ex.deadline.MIYes? && N(i.ex.deadline) == i.ex.deadlineCeiling) || (exists a <- i.ex.expiry :: a.value == a.ceiling) || i.ex.daiZero) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[20] == (Row("PAYEE_NOT_ALLOWLISTED", if i.kind.Typed? then if !(i.payAllow.JArr? && i.ex.payee.MSYes?) then Skip else if (!ContainsAddress(i.payAllow,i.ex.payee)) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[21] == (Row("PAYLOAD_DIVERGES_FROM_INTENT", if i.kind.Typed? then if !(i.intent.JObj?) then Skip else if (AddrDiff(Addr(P(i.intent,"payee")),i.ex.payee) || AddrDiff(Addr(P(i.intent,"asset")),i.ex.token) || (Q(P(i.intent,"max_amount")).MIYes? && (exists a <- i.ex.amts :: a.value > N(Q(P(i.intent,"max_amount"))))) || NumDiff(Q(P(i.intent,"chain_id")),i.chain)) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[22] == (Row("PERMIT2_DOMAIN_SHAPE", if i.kind.Typed? then if !(IsRouter(i.cl.standard)) then Skip else if (!(|i.dn| == 3 && U("name") in i.dn && U("chainId") in i.dn && U("verifyingContract") in i.dn && P(i.d,"name") == JStr(U("Permit2")) && i.verifying == MSYes(Permit2Addr))) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[23] == (Row("SPENDER_NOT_ALLOWLISTED", if i.kind.Typed? then if !(i.spAllow.JArr? && i.ex.spender.MSYes?) then Skip else if (!ContainsAddress(i.spAllow,i.ex.spender)) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[24] == (Row("SPENDER_NOT_DECLARED_CONTRACT", if i.kind.Typed? then if !(i.contracts.JArr? && i.ex.spender.MSYes?) then Skip else if (!ContainsAddress(i.contracts,i.ex.spender)) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[25] == (Row("UNLIMITED_AMOUNT", if i.kind.Typed? then if !(|i.ex.amts| > 0 || Legacy(i.cl.standard)) then Skip else if (i.ex.daiAllowed || (exists a <- i.ex.amts :: a.value == a.ceiling)) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[26] == (Row("UNRECOGNIZED_TYPE", if i.kind.Typed? then if (i.cl.standard == "UNRECOGNIZED") then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[27] == (Row("VALIDITY_BEYOND_POLICY", if i.kind.Typed? then if !(IsSet(i.ttl) && i.now.MIYes? && i.ex.deadline.MIYes?) then Skip else if (Q(i.ttl).MIYes? && N(i.ex.deadline) - N(i.now) > N(Q(i.ttl))) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[28] == (Row("VERIFYING_CONTRACT_NOT_ALLOWED", if i.kind.Typed? then if !(P(i.p,"allowed_verifying_contracts").JArr? && i.verifying.MSYes?) then Skip else if (!ContainsAddress(P(i.p,"allowed_verifying_contracts"),i.verifying)) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[29] == (Row("V_FORM_RAW_YPARITY", if i.kind.Typed? then if !(i.form.Sig65?) then Skip else if (i.form.Sig65? && i.form.v in {0,1}) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[30] == (Row("X402_AMOUNT_MISMATCH", if i.kind.Typed? then if !(i.x.JObj? && i.xScheme.MSYes? && i.xAmt.MIYes? && |i.ex.amts| > 0) then Skip else if (if i.xScheme == MSYes(U("exact")) then ShortAmount(i.ex.amts) != N(i.xAmt) else if i.xScheme == MSYes(U("upto")) then ShortAmount(i.ex.amts) < N(i.xAmt) else true) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[31] == (Row("X402_ASSET_MISMATCH", if i.kind.Typed? then if !(i.x.JObj? && i.xAsset.MSYes? && i.ex.token.MSYes?) then Skip else if (i.ex.token != i.xAsset) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[32] == (Row("X402_METHOD_NOT_OFFLINE_CHECKABLE", if i.kind.Typed? then if !(i.x.JObj?) then Skip else if (i.cl.payment == "not_detected") then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[33] == (Row("X402_NETWORK_MISMATCH", if i.kind.Typed? then if !(i.x.JObj? && i.xNetwork.MSYes? && i.networks.JObj? && i.chain.MIYes?) then Skip else if (Q(At(i.networks,Text(i.xNetwork))) != i.chain) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[34] == (Row("X402_PAYTO_MISMATCH", if i.kind.Typed? then if !(i.x.JObj? && i.xPay.MSYes? && i.ex.payee.MSYes?) then Skip else if (i.ex.payee != i.xPay) then Flag else Clear else Skip));
  assert var i := Input(pp); !i.kind.Unknown? ==> r.checks[35] == (Row("Y_PARITY_OUT_OF_RANGE", if i.kind.Tuple? then if !(i.y.MIYes?) then Skip else if (N(i.y) !in {0,1}) then Flag else Clear else Skip));
  assert r.notEval == Skipped(r.checks);
  assert r.evalCount == |r.checks| - |r.notEval|;
  assert r.flagCount == Count(r.checks,Flag);
  assert r.conformance == (if r.evalCount == 0 then "INDETERMINATE" else if r.flagCount > 0 then "DEVIATES" else "CONFORMS");
}


lemma ExampleAbsentMode()
  ensures Mode(JObj([])) == Unknown && Rows(Input(JObj([]))) == []
{
  reveal Rows();
  reveal Input();
}

lemma ExampleRawFormat()
  ensures Mode(JObj([(U("mode"),JStr(U("raw_hash")))])) == Raw
{
  assert |U("raw_hash")| == 8;
}
