// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
// Output values, converted to JavaScript by the driver.
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }
predicate Truthy(v: Opt) {
  v.Some? && match v.v {
    case JNull => false
    case JBool(b) => b
    case JNum(r, _) => r != 0.0
    case JStr(s) => |s| != 0
    case JArr(_) => true
    case JObj(_) => true
  }
}
// String(x) throws a TypeError for an object with its own "toString" member, also inside an array.
predicate Throws(v: J) {
  match v
  case JObj(o) => Find(o, U("toString")).Some?
  case JArr(a) => exists i | 0 <= i < |a| :: Throws(a[i])
  case _ => false
}
function Join(parts: seq<str>, sep: str): str {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + Join(parts[1..], sep)
}
function ToStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
// String.prototype.trim: white space and line terminators.
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: str): str { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimR(TrimL(s)) }
function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
function MapO<T>(f: T -> O, s: seq<T>): seq<O> { seq(|s|, i requires 0 <= i < |s| => f(s[i])) }

datatype Platform = Unknown | Ap | X | Ac
function Get(j:J,k:string):Opt { Prop(Some(j),U(k)) }
function Nz(v:Opt):J { if v.Some? then v.v else JNull }
function F(j:J,k:string):J { Nz(Get(j,k)) }
function Proto(v:Opt):Platform { if v==Some(JStr(U("ap2"))) then Ap else if v==Some(JStr(U("x402"))) then X else if v==Some(JStr(U("acp"))) then Ac else Unknown }
function Source(p:J):Platform { Proto(Get(p,"source_protocol")) }
function Target(p:J):Platform { Proto(Get(p,"target_protocol")) }
function Man(p:J):J { var j:=F(p,"source_mandate"); if j.JObj? || j.JArr? then j else JObj([]) }
function Pair(k:string,v:J):(str,J) { (U(k),v) }
function Version(p:Platform):str {
 if p.Ap? then U("AP2 v0.2 (per art-01/art-62 field usage, live 2026-07-18)")
 else if p.X? then U("x402 (Coinbase, scheme=exact; per art-26 field usage, live 2026-07-18)")
 else U("ACP DRAFT-GENERIC-2026-07-24 (unconfirmed public schema; re-verify before conformance claims)")
}
function Table():str { U("AI2-MAP-V1-2026-07-24") }
function Both(a:Opt,b:J):J { if a.Some? then a.v else b }
function Auth(j:J):J { F(F(j,"payload"),"authorization") }
function Merch(j:J):J { F(F(j,"scope"),"merchant_ids") }
function Human(j:J):J { var x:=F(j,"human_not_present"); if x.JBool? then x else JNull }
function Purpose(j:J):J { var x:=Merch(j); if x.JArr? then JStr(ToStr(x)) else JNull }
const Names:seq<string> := ["mandate_id","payer_ref","payee_ref","amount","currency","max_amount","issued_at","expires_at","human_not_present","purpose"]
function Values(a:Platform,j:J):seq<J> {
 if a.Ap? then [F(j,"mandate_id"),JNull,F(j,"merchant_id"),F(j,"amount"),F(j,"currency"),F(F(j,"scope"),"max_amount"),F(j,"issued_at"),F(j,"expires_at"),Human(j),Purpose(j)]
 else if a.X? then var x:=Auth(j); [F(x,"nonce"),F(x,"from"),Both(Get(x,"to"),F(j,"payTo")),Both(Get(x,"value"),F(j,"maxAmountRequired")),F(j,"asset"),F(j,"maxAmountRequired"),F(x,"validAfter"),F(x,"validBefore"),JNull,F(j,"resource")]
 else [F(j,"checkout_session_id"),F(j,"buyer_id"),F(j,"merchant_id"),F(j,"total_amount"),F(j,"currency"),JNull,F(j,"created_at"),F(j,"expires_at"),JNull,F(j,"line_item_summary")]
}
function Pivot(vs:seq<J>):J { JObj(seq(|Names|,i requires 0<=i<|Names| => Pair(Names[i],if i<|vs| then vs[i] else JNull))) }
function Translate(b:Platform,c:J):J {
 var id:=F(c,"mandate_id"); var payer:=F(c,"payer_ref"); var payee:=F(c,"payee_ref"); var amt:=F(c,"amount"); var cur:=F(c,"currency"); var max:=F(c,"max_amount"); var issue:=F(c,"issued_at"); var exp:=F(c,"expires_at");
 if b.Ap? then JObj([Pair("mandate_id",id),Pair("mandate_type",JStr(U("payment"))),Pair("merchant_id",payee),Pair("amount",amt),Pair("currency",cur),Pair("issued_at",issue),Pair("expires_at",exp),Pair("human_not_present",F(c,"human_not_present")),Pair("scope",JObj([Pair("max_amount",max)]))])
 else if b.X? then JObj([Pair("x402Version",JNum(1.0,U("1"))),Pair("scheme",JStr(U("exact"))),Pair("maxAmountRequired",if max.JNull? then amt else max),Pair("resource",F(c,"purpose")),Pair("payTo",payee),Pair("asset",cur),Pair("payload",JObj([Pair("authorization",JObj([Pair("from",payer),Pair("to",payee),Pair("value",amt),Pair("validAfter",issue),Pair("validBefore",exp),Pair("nonce",id)]))]))])
 else JObj([Pair("checkout_session_id",id),Pair("buyer_id",payer),Pair("merchant_id",payee),Pair("total_amount",amt),Pair("currency",cur),Pair("created_at",issue),Pair("expires_at",exp)])
}
function Req(p:Platform):seq<string> {
 if p.Ap? then ["mandate_id","amount","currency","issued_at","expires_at"] else if p.X? then ["payer_ref","payee_ref","amount","expires_at"] else ["mandate_id","amount","currency"]
}
function Unsupported(p:Platform):seq<string> { if p.Ap? then ["payer_ref","purpose"] else if p.X? then ["human_not_present"] else ["max_amount","human_not_present","purpose"] }
function Filter(c:J, ns:seq<string>,missing:bool):seq<str> {
 if |ns|==0 then [] else (if F(c,ns[0]).JNull? == missing then [U(ns[0])] else [])+Filter(c,ns[1..],missing)
}

function Digits(s:str):bool { |s|==0 || (48<=s[0]<=57 && Digits(s[1..])) }
function Dec(s:str,v:nat):nat { if |s|==0 then v else Dec(s[1..],v*10+(if 48<=s[0]<=57 then s[0]-48 else 0)) }
predicate Ix(s:str) { 0<|s|<=10 && (s[0]!=48 || |s|==1) && Digits(s) && Dec(s,0)<4294967295 }
function Lex(a:str,b:str):bool { if |a|==0 then |b|>0 else if |b|==0 then false else if a[0]==b[0] then Lex(a[1..],b[1..]) else a[0]<b[0] }
predicate KeyBefore(a:str,b:str) { if Ix(a) then !Ix(b) || Dec(a,0)<Dec(b,0) else !Ix(b) && Lex(a,b) }
function Put(q:seq<(str,J)>,p:(str,J)):seq<(str,J)> {
 if |q|==0 || KeyBefore(p.0,q[0].0) then [p]+q else [q[0]]+Put(q[1..],p)
}
function Keys(q:seq<(str,J)>):seq<(str,J)> {
 if |q|==0 then [] else if q[0].0==U("__proto__") then Keys(q[1..]) else Put(Keys(q[1..]),q[0])
}
function Hex(n:int):int { if n<10 then 48+n else 87+n }
function Esc(c:int):str { [92,117,Hex(c/4096%16),Hex(c/256%16),Hex(c/16%16),Hex(c%16)] }
predicate Hi(c:int) { 55296<=c<=56319 }
predicate Lo(c:int) { 56320<=c<=57343 }
function Quoted(s:str):str {
 if |s|==0 then [] else var c:=s[0];
 if Hi(c) && |s|>1 && Lo(s[1]) then s[..2]+Quoted(s[2..]) else
 (if c==34 || c==92 then [92,c] else if c==8 then [92,98] else if c==9 then [92,116] else if c==10 then [92,110] else if c==12 then [92,102] else if c==13 then [92,114] else if c<32 || Hi(c) || Lo(c) then Esc(c) else [c])+Quoted(s[1..])
}
function Quote(s:str):str { [34]+Quoted(s)+[34] }
// Fuel is computed from the original value, not a truncation of the accepted JSON nesting.
function Height(j:J):nat decreases j {
 match j
 case JArr(v) => 1+HArr(v,j)
 case JObj(v) => 1+HObj(v,j)
 case _ => 1
}
function HArr(v:seq<J>,root:J):nat requires root.JArr? && (forall i | 0<=i<|v| :: v[i] in root.a) decreases root, |v| {
 if |v|==0 then 0 else var a:=Height(v[0]); var b:=HArr(v[1..],root); if a>b then a else b
}
function HObj(v:seq<(str,J)>,root:J):nat requires root.JObj? && (forall i | 0<=i<|v| :: v[i] in root.o) decreases root, |v| {
 if |v|==0 then 0 else var a:=Height(v[0].1); var b:=HObj(v[1..],root); if a>b then a else b
}
function Encode(j:J,d:nat):str decreases d {
 if d==0 then [] else match j
 case JStr(s) => Quote(s)
 case JArr(a) => [91]+Join(seq(|a|,i requires 0<=i<|a| => Encode(a[i],d-1)),[44])+[93]
 case JObj(o) => var k:=Keys(o); [123]+Join(seq(|k|,i requires 0<=i<|k| => Quote(k[i].0)+[58]+Encode(k[i].1,d-1)),[44])+[125]
 case _ => ToStr(j)
}
function Bytes(s:str):seq<int> {
 if |s|==0 then [] else var c:=s[0];
 if Hi(c) && |s|>1 && Lo(s[1]) then
   var cp:=65536+(c-55296)*1024+s[1]-56320; [240+cp/262144,128+cp/4096%64,128+cp/64%64,128+cp%64]+Bytes(s[2..])
 else (if c<128 then [c] else if c<2048 then [192+c/64,128+c%64] else [224+c/4096,128+c/64%64,128+c%64])+Bytes(s[1..])
}
function HexBytes(b:seq<int>):str { if |b|==0 then [] else [Hex(b[0]/16%16),Hex(b[0]%16)]+HexBytes(b[1..]) }
function Digest(j:J,sha:seq<int>->seq<int>):str { HexBytes(sha(Bytes(Encode(j,Height(j))))) }
function BadNum(j:J,d:nat):bool decreases d {
 if d==0 then false else match j
 case JNum(x,_) => x==(x.Floor as real) && (x>9007199254740991.0 || x< -9007199254740991.0)
 case JArr(a) => exists i | 0<=i<|a| :: BadNum(a[i],d-1)
 case JObj(o) => exists i | 0<=i<|o| :: BadNum(o[i].1,d-1)
 case _ => false
}
predicate UnknownProto(p:J) { Source(p).Unknown? || Target(p).Unknown? }
predicate JoinError(p:J) { Source(p).Ap? && Merch(Man(p)).JArr? && Throws(Merch(Man(p))) }
predicate Unsafe(p:J) { var z:=Man(p); BadNum(z,Height(z)) }
datatype Out = Reject(error:str, detail:str, src:Opt, dst:Opt) | ThrowType | ThrowNumber | Mapped(src:Opt,dst:Opt,pivot:J,translation:J,miss:seq<str>,lost:seq<str>,ok:bool,sd:str,td:str)
method TwinCompute(p:J,sha:seq<int>->seq<int>) returns (o:Out)
  ensures o.Reject? <==> UnknownProto(p) || Source(p)==Target(p)
  ensures o.Reject? && UnknownProto(p) ==> o.error==U("unknown_protocol")
  ensures o.Reject? && !UnknownProto(p) ==> o.error==U("same_protocol_mapping")
  ensures o.ThrowType? || o.ThrowNumber? || (o.src == Get(p,"source_protocol") && o.dst == Get(p,"target_protocol"))
  ensures o.ThrowType? <==> !UnknownProto(p) && Source(p)!=Target(p) && JoinError(p)
  ensures o.ThrowNumber? <==> !UnknownProto(p) && Source(p)!=Target(p) && !JoinError(p) && Unsafe(p)
  ensures o.Mapped? ==> o.pivot==Pivot(Values(Source(p),Man(p)))
  ensures o.Mapped? ==> o.translation==Translate(Target(p),o.pivot)
  ensures o.Mapped? ==> o.miss==Filter(o.pivot,Req(Target(p)),true)
  ensures o.Mapped? ==> o.lost==Filter(o.pivot,Unsupported(Target(p)),false)
  ensures o.Mapped? ==> (o.ok <==> |o.miss|==0)
  ensures o.Mapped? ==> o.sd==Digest(Man(p),sha)
  ensures o.Mapped? ==> o.td==Digest(o.translation,sha)
{
 hide Get,Source,Target,Values,Pivot,Translate,Unsafe,JoinError,Filter,Digest;
 var a:=Source(p); var b:=Target(p); var g:=Get(p,"source_protocol"); var h:=Get(p,"target_protocol");
 if UnknownProto(p) { return Reject(U("unknown_protocol"),U("source_protocol and target_protocol must each be one of ap2, x402, acp."),g,h); }
 if a==b { return Reject(U("same_protocol_mapping"),U("source_protocol and target_protocol are the same protocol -- no translation to perform."),g,h); }
 if JoinError(p) { return ThrowType; }
 if Unsafe(p) { return ThrowNumber; }
 var j:=Man(p); var c:=Pivot(Values(a,j)); var result:=Translate(b,c);
 var missing:=Filter(c,Req(b),true);
 return Mapped(g,h,c,result,missing,Filter(c,Unsupported(b),false),|missing|==0,Digest(j,sha),Digest(result,sha));
}
method AssertSpec(p:J,sha:seq<int>->seq<int>) {
 hide *;
 var o := TwinCompute(p,sha);
  assert o.Reject? <==> UnknownProto(p) || Source(p)==Target(p);
  assert o.Reject? && UnknownProto(p) ==> o.error==U("unknown_protocol");
  assert o.Reject? && !UnknownProto(p) ==> o.error==U("same_protocol_mapping");
  assert o.ThrowType? || o.ThrowNumber? || (o.src == Get(p,"source_protocol") && o.dst == Get(p,"target_protocol"));
  assert o.ThrowType? <==> !UnknownProto(p) && Source(p)!=Target(p) && JoinError(p);
  assert o.ThrowNumber? <==> !UnknownProto(p) && Source(p)!=Target(p) && !JoinError(p) && Unsafe(p);
  assert o.Mapped? ==> o.pivot==Pivot(Values(Source(p),Man(p)));
  assert o.Mapped? ==> o.translation==Translate(Target(p),o.pivot);
  assert o.Mapped? ==> o.miss==Filter(o.pivot,Req(Target(p)),true);
  assert o.Mapped? ==> o.lost==Filter(o.pivot,Unsupported(Target(p)),false);
  assert o.Mapped? ==> (o.ok <==> |o.miss|==0);
  assert o.Mapped? ==> o.sd==Digest(Man(p),sha);
  assert o.Mapped? ==> o.td==Digest(o.translation,sha);
}
lemma TextEncodingExample() ensures Bytes([233])==[195,169] {}
lemma NumericKeysComeFirst() ensures KeyBefore([50],[97]) {}
