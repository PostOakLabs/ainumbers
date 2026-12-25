datatype TextCast = TV(vs:string) | BadText
datatype Cast = F(v:real) | NonFinite | BadNumeric
datatype J = Missing | Null | B(b:bool) | N(n:real) | RawNum(rn:real,rtext:string) | NF(tag:int) | S(s:string,c:Cast) | A(xs:seq<J>,ac:Cast,astr:TextCast) | O(fs:map<string,J>,oc:Cast,ostr:TextCast)
function Txt(s:string):J { S(s,NonFinite) }
function Obj(m:map<string,J>):J { O(m,NonFinite,TV("[object Object]")) }
function Get(j:J,k:string):J { if j.O? && k in j.fs then j.fs[k] else Missing }
function Seq(j:J):seq<J> { if j.A? then j.xs else [] }
function Truth(j:J):bool { match j case Missing => false case Null => false case B(b) => b case N(n) => n!=0.0 case RawNum(n,_) => n!=0.0 case NF(t) => t!=0 case S(s,_) => |s|!=0 case _ => true }
function ReadNum(j:J):Cast { match j case Missing => NonFinite case Null => F(0.0) case B(b) => F(if b then 1.0 else 0.0) case N(n) => F(n) case RawNum(n,_) => F(n) case NF(_) => NonFinite case S(_,c) => c case A(_,c,_) => c case O(_,c,_) => c }
function Num(j:J,d:real):real { var c := ReadNum(j); if c.F? then c.v else d }
function Max0(x:real):real { if x<0.0 then 0.0 else x }
function R2(x:real):real { ((100.0*x+0.5).Floor as real)/100.0 }
const MaxSafe := 9007199254740991.0
function Bounded(x:real):bool { -MaxSafe <= x <= MaxSafe }
datatype Result = Outside | Throw(message:string) | Inside(payload:J,flags:seq<string>)
const Basis := "Settlement cost estimate uses SWIFT-wire mid-range per-transaction cost; VaR uses a 95% one-tailed normal approximation (z=1.65) against caller-supplied 30-day volatility. Spot rates, forward points, and volatility inputs are caller-supplied reference data, never vendored."
const Err := "Cannot convert object to primitive value"
function Ws(c:char):bool { var i:=c as int; 9<=i<=13 || i in {32,160,5760,8232,8233,8239,8287,12288,65279} || 8192<=i<=8202 }
function LTrim(s:string):string decreases |s| { if |s|>0 && Ws(s[0]) then LTrim(s[1..]) else s }
function RTrim(s:string):string decreases |s| { if |s|>0 && Ws(s[|s|-1]) then RTrim(s[..|s|-1]) else s }
function UpperChar(c:char):string { if 'a'<=c<='z' then [((c as int)-32) as char] else if (c as int)<128 then [c] else UpperWide(c) }
function Upper(s:string):string decreases |s| { if |s|==0 then [] else UpperChar(s[0])+Upper(s[1..]) }
function Text(j:J):TextCast { if !Truth(j) then TV("") else if j.S? then TV(j.s) else if j.A? then j.astr else if j.O? then j.ostr else if j.RawNum? then TV(j.rtext) else if j.NF? then TV(if j.tag>0 then "Infinity" else "-Infinity") else if j.B? then TV("true") else TV("") }
function CC(r:J):string { var t:=Text(Get(r,"ccy")); if t.TV? then Upper(RTrim(LTrim(t.vs))) else "" }
function Abs(x:real):real { if x<0.0 then -x else x }
function Pay(r:J):real { Max0(Num(Get(r,"pay"),0.0)) }
function Receive(r:J):real { Max0(Num(Get(r,"rec"),0.0)) }
function Spot(r:J):real { Num(Get(r,"spot"),1.0) }
function Eff(r:J):real { Spot(r)*(1.0+Num(Get(r,"fwd_bps"),0.0)/10000.0) }
function Fcy(r:J):real { Receive(r)-Pay(r) }
function Usd(r:J):real { Fcy(r)*Eff(r) }
function Risk(r:J):real { Abs(Usd(r))*Num(Get(r,"vol_30d"),0.04)*1.65 }
opaque function Rows(p:J):seq<J> { Seq(Get(p,"positions")) }
function BadRow(r:J):bool { Text(Get(r,"ccy")).BadText? || (exists k | k in {"pay","rec","spot","fwd_bps","vol_30d"} :: ReadNum(Get(r,k)).BadNumeric?) }
opaque function Bad(p:J):bool { exists i | 0<=i<|Rows(p)| :: BadRow(Rows(p)[i]) }
function OverRow(r:J):bool { !Bounded(Fcy(r)) || !Bounded(Usd(r)) || !Bounded(Risk(r)) || !Bounded(Pay(r)*Eff(r)) || !Bounded(Receive(r)*Eff(r)) }
opaque function Gross(s:seq<J>):real decreases |s| { if |s|==0 then 0.0 else Gross(s[..|s|-1])+(Pay(s[|s|-1])+Receive(s[|s|-1]))*Eff(s[|s|-1]) }
opaque function Net(s:seq<J>):real decreases |s| { if |s|==0 then 0.0 else Net(s[..|s|-1])+Abs(Usd(s[|s|-1])) }
opaque function Saves(s:seq<J>):real decreases |s| { if |s|==0 then 0.0 else Saves(s[..|s|-1])+(if Abs(Usd(s[|s|-1]))>1000.0 then 30.0 else 60.0) }
function Pct(g:real,n:real):real { if g>0.0 then (1.0-n/g)*100.0 else 0.0 }
opaque function Over(s:seq<J>):bool { !Bounded(Gross(s)) || !Bounded(Net(s)) || !Bounded(Pct(Gross(s),Net(s))) || (exists i | 0<=i<|s| :: OverRow(s[i])) }
function Row(r:J):J { Obj(map["ccy":=Txt(CC(r)),"net_fcy":=N(R2(Fcy(r))),"net_usd":=N(R2(Usd(r))),"var_approx_usd":=N(R2(Risk(r)))]) }
function AllRows(s:seq<J>):seq<J> { seq(|s|,i requires 0<=i<|s| => Row(s[i])) }
function Flag(r:J):string { var c:=CC(r); "FXNET_NON_POSITIVE_SPOT:"+(if |c|==0 then "UNKNOWN" else c) }
opaque function Flags(s:seq<J>):seq<string> decreases |s| { if |s|==0 then [] else Flags(s[..|s|-1])+(if Spot(s[|s|-1])<=0.0 then [Flag(s[|s|-1])] else []) }
method BuildRow(r:J) returns (o:J)
  ensures o==Row(r)
{
  o:=Obj(map["ccy":=Txt(CC(r)),"net_fcy":=N(R2(Receive(r)-Pay(r))),"net_usd":=N(R2(Fcy(r)*Eff(r))),"var_approx_usd":=N(R2(Abs(Usd(r))*Num(Get(r,"vol_30d"),0.04)*1.65))]);
}
method OutRows(s:seq<J>) returns (rows:seq<J>)
  ensures rows==AllRows(s)
{
  rows:=[];
  for i:=0 to |s|
    invariant |rows|==i
    invariant forall j | 0<=j<i :: rows[j]==Row(s[j])
  {
    var e:=BuildRow(s[i]);
    rows:=rows+[e];
  }
  assert forall j | 0<=j<|s| :: rows[j]==AllRows(s)[j];
}
method OutFlags(s:seq<J>) returns (f:seq<string>)
  ensures f==Flags(s)
{
  reveal Flags();
  f:=[];
  for i:=0 to |s|
    invariant f==Flags(s[..i])
  {
    assert s[..i+1][..i]==s[..i];
    if Spot(s[i])<=0.0 { f:=f+[Flag(s[i])]; }
  }
  assert s[..|s|]==s;
}
method Fold(s:seq<J>) returns (g:real,n:real,q:real)
  ensures g==Gross(s) && n==Net(s) && q==Saves(s)
{
  reveal Gross(); reveal Net(); reveal Saves();
  g,n,q:=0.0,0.0,0.0;
  for i:=0 to |s|
    invariant g==Gross(s[..i]) && n==Net(s[..i]) && q==Saves(s[..i])
  {
    assert s[..i+1][..i]==s[..i];
    var r:=s[i]; var e:=Eff(r);
    g:=g+Pay(r)*e+Receive(r)*e; n:=n+Abs(Usd(r)); q:=q+(if Abs(Usd(r))<=1000.0 then 60.0 else 30.0);
  }
  assert s[..|s|]==s;
}
method TwinCompute(p:J) returns (o:Result)
  ensures o.Throw? == Bad(p)
  ensures o.Throw? ==> o.message==Err
  ensures o.Outside? == (!Bad(p) && Over(Rows(p)))
  ensures o.Inside? ==> Get(o.payload,"gross_volume_usd")==N(R2(Gross(Rows(p))))
  ensures o.Inside? ==> Get(o.payload,"net_volume_usd")==N(R2(Net(Rows(p))))
  ensures o.Inside? ==> Get(o.payload,"netting_efficiency_pct")==N(R2(Pct(Gross(Rows(p)),Net(Rows(p)))))
  ensures o.Inside? ==> Get(o.payload,"estimated_settlement_savings_usd")==N(R2(Saves(Rows(p))))
  ensures o.Inside? ==> Get(o.payload,"currency_count")==N(|Rows(p)| as real)
  ensures o.Inside? ==> Get(o.payload,"positions")==A(AllRows(Rows(p)),NonFinite,TV(""))
  ensures o.Inside? ==> Get(o.payload,"regulatory_basis")==Txt(Basis)
  ensures o.Inside? ==> o.flags == Flags(Rows(p))
{
  var s:=Rows(p);
  if Bad(p) { o:=Throw(Err); return; }
  if Over(s) { o:=Outside; return; }
  var g,n,q:=Fold(s);
  var payloadRows:=OutRows(s);
  var flags:=OutFlags(s);
  o:=Inside(Obj(map[
    "gross_volume_usd":=N(R2(g)), "net_volume_usd":=N(R2(n)),
    "netting_efficiency_pct":=N(R2(if g>0.0 then (1.0-n/g)*100.0 else 0.0)),
    "estimated_settlement_savings_usd":=N(R2(q)), "currency_count":=N(|s| as real),
    "positions":=A(payloadRows,NonFinite,TV("")), "regulatory_basis":=Txt(Basis)
  ]),flags);
}
lemma PaymentAtCutoff()
  ensures Saves([Obj(map["rec":=N(1000.0)])])==60.0 && Saves([Obj(map["rec":=N(1000.01)])])==30.0
{ reveal Saves(); }
lemma ZeroSpotProducesNoVolume()
  ensures var r:=Obj(map["spot":=N(0.0),"pay":=N(20.0)]); Gross([r])==0.0 && Net([r])==0.0
{ reveal Gross(); reveal Net(); }
lemma AppliedForwardAdjustment()
  ensures var r:=Obj(map["ccy":=S("eur",NonFinite),"rec":=N(120.0),"pay":=N(20.0),"spot":=N(2.0),"fwd_bps":=N(-1000.0)]); Usd(r)==180.0
{}
opaque function UpperWide(c:char):string {
  var k:=c as int;
  if k<7771 then
  (if k<912 then
  (if k<464 then
  (if k<345 then
  (if k<295 then
  (if k<271 then
  (if k<259 then
  (if k==181 then ['\U{39c}']
  else if k==223 then "\U{53}\U{53}"
  else if 224<=k<=246 then [(k-32) as char]
  else if 248<=k<=254 then [(k-32) as char]
  else if k==255 then ['\U{178}']
  else if k==257 then ['\U{100}']
  else [c])
  else (if k==259 then ['\U{102}']
  else if k==261 then ['\U{104}']
  else if k==263 then ['\U{106}']
  else if k==265 then ['\U{108}']
  else if k==267 then ['\U{10a}']
  else if k==269 then ['\U{10c}']
  else [c]))
  else (if k<283 then
  (if k==271 then ['\U{10e}']
  else if k==273 then ['\U{110}']
  else if k==275 then ['\U{112}']
  else if k==277 then ['\U{114}']
  else if k==279 then ['\U{116}']
  else if k==281 then ['\U{118}']
  else [c])
  else (if k==283 then ['\U{11a}']
  else if k==285 then ['\U{11c}']
  else if k==287 then ['\U{11e}']
  else if k==289 then ['\U{120}']
  else if k==291 then ['\U{122}']
  else if k==293 then ['\U{124}']
  else [c])))
  else (if k<320 then
  (if k<307 then
  (if k==295 then ['\U{126}']
  else if k==297 then ['\U{128}']
  else if k==299 then ['\U{12a}']
  else if k==301 then ['\U{12c}']
  else if k==303 then ['\U{12e}']
  else if k==305 then ['\U{49}']
  else [c])
  else (if k==307 then ['\U{132}']
  else if k==309 then ['\U{134}']
  else if k==311 then ['\U{136}']
  else if k==314 then ['\U{139}']
  else if k==316 then ['\U{13b}']
  else if k==318 then ['\U{13d}']
  else [c]))
  else (if k<331 then
  (if k==320 then ['\U{13f}']
  else if k==322 then ['\U{141}']
  else if k==324 then ['\U{143}']
  else if k==326 then ['\U{145}']
  else if k==328 then ['\U{147}']
  else if k==329 then "\U{2bc}\U{4e}"
  else [c])
  else (if k==331 then ['\U{14a}']
  else if k==333 then ['\U{14c}']
  else if k==335 then ['\U{14e}']
  else if k==337 then ['\U{150}']
  else if k==339 then ['\U{152}']
  else if k==341 then ['\U{154}']
  else if k==343 then ['\U{156}']
  else [c]))))
  else (if k<396 then
  (if k<369 then
  (if k<357 then
  (if k==345 then ['\U{158}']
  else if k==347 then ['\U{15a}']
  else if k==349 then ['\U{15c}']
  else if k==351 then ['\U{15e}']
  else if k==353 then ['\U{160}']
  else if k==355 then ['\U{162}']
  else [c])
  else (if k==357 then ['\U{164}']
  else if k==359 then ['\U{166}']
  else if k==361 then ['\U{168}']
  else if k==363 then ['\U{16a}']
  else if k==365 then ['\U{16c}']
  else if k==367 then ['\U{16e}']
  else [c]))
  else (if k<382 then
  (if k==369 then ['\U{170}']
  else if k==371 then ['\U{172}']
  else if k==373 then ['\U{174}']
  else if k==375 then ['\U{176}']
  else if k==378 then ['\U{179}']
  else if k==380 then ['\U{17b}']
  else [c])
  else (if k==382 then ['\U{17d}']
  else if k==383 then ['\U{53}']
  else if k==384 then ['\U{243}']
  else if k==387 then ['\U{182}']
  else if k==389 then ['\U{184}']
  else if k==392 then ['\U{187}']
  else [c])))
  else (if k<432 then
  (if k<414 then
  (if k==396 then ['\U{18b}']
  else if k==402 then ['\U{191}']
  else if k==405 then ['\U{1f6}']
  else if k==409 then ['\U{198}']
  else if k==410 then ['\U{23d}']
  else if k==411 then ['\U{a7dc}']
  else [c])
  else (if k==414 then ['\U{220}']
  else if k==417 then ['\U{1a0}']
  else if k==419 then ['\U{1a2}']
  else if k==421 then ['\U{1a4}']
  else if k==424 then ['\U{1a7}']
  else if k==429 then ['\U{1ac}']
  else [c]))
  else (if k<453 then
  (if k==432 then ['\U{1af}']
  else if k==436 then ['\U{1b3}']
  else if k==438 then ['\U{1b5}']
  else if k==441 then ['\U{1b8}']
  else if k==445 then ['\U{1bc}']
  else if k==447 then ['\U{1f7}']
  else [c])
  else (if k==453 then ['\U{1c4}']
  else if k==454 then ['\U{1c4}']
  else if k==456 then ['\U{1c7}']
  else if k==457 then ['\U{1c7}']
  else if k==459 then ['\U{1ca}']
  else if k==460 then ['\U{1ca}']
  else if k==462 then ['\U{1cd}']
  else [c])))))
  else (if k<563 then
  (if k<511 then
  (if k<487 then
  (if k<476 then
  (if k==464 then ['\U{1cf}']
  else if k==466 then ['\U{1d1}']
  else if k==468 then ['\U{1d3}']
  else if k==470 then ['\U{1d5}']
  else if k==472 then ['\U{1d7}']
  else if k==474 then ['\U{1d9}']
  else [c])
  else (if k==476 then ['\U{1db}']
  else if k==477 then ['\U{18e}']
  else if k==479 then ['\U{1de}']
  else if k==481 then ['\U{1e0}']
  else if k==483 then ['\U{1e2}']
  else if k==485 then ['\U{1e4}']
  else [c]))
  else (if k<498 then
  (if k==487 then ['\U{1e6}']
  else if k==489 then ['\U{1e8}']
  else if k==491 then ['\U{1ea}']
  else if k==493 then ['\U{1ec}']
  else if k==495 then ['\U{1ee}']
  else if k==496 then "\U{4a}\U{30c}"
  else [c])
  else (if k==498 then ['\U{1f1}']
  else if k==499 then ['\U{1f1}']
  else if k==501 then ['\U{1f4}']
  else if k==505 then ['\U{1f8}']
  else if k==507 then ['\U{1fa}']
  else if k==509 then ['\U{1fc}']
  else [c])))
  else (if k<535 then
  (if k<523 then
  (if k==511 then ['\U{1fe}']
  else if k==513 then ['\U{200}']
  else if k==515 then ['\U{202}']
  else if k==517 then ['\U{204}']
  else if k==519 then ['\U{206}']
  else if k==521 then ['\U{208}']
  else [c])
  else (if k==523 then ['\U{20a}']
  else if k==525 then ['\U{20c}']
  else if k==527 then ['\U{20e}']
  else if k==529 then ['\U{210}']
  else if k==531 then ['\U{212}']
  else if k==533 then ['\U{214}']
  else [c]))
  else (if k<549 then
  (if k==535 then ['\U{216}']
  else if k==537 then ['\U{218}']
  else if k==539 then ['\U{21a}']
  else if k==541 then ['\U{21c}']
  else if k==543 then ['\U{21e}']
  else if k==547 then ['\U{222}']
  else [c])
  else (if k==549 then ['\U{224}']
  else if k==551 then ['\U{226}']
  else if k==553 then ['\U{228}']
  else if k==555 then ['\U{22a}']
  else if k==557 then ['\U{22c}']
  else if k==559 then ['\U{22e}']
  else if k==561 then ['\U{230}']
  else [c]))))
  else (if k<617 then
  (if k<595 then
  (if k<587 then
  (if k==563 then ['\U{232}']
  else if k==572 then ['\U{23b}']
  else if 575<=k<=576 then [(k+10815) as char]
  else if k==578 then ['\U{241}']
  else if k==583 then ['\U{246}']
  else if k==585 then ['\U{248}']
  else [c])
  else (if k==587 then ['\U{24a}']
  else if k==589 then ['\U{24c}']
  else if k==591 then ['\U{24e}']
  else if k==592 then ['\U{2c6f}']
  else if k==593 then ['\U{2c6d}']
  else if k==594 then ['\U{2c70}']
  else [c]))
  else (if k<608 then
  (if k==595 then ['\U{181}']
  else if k==596 then ['\U{186}']
  else if 598<=k<=599 then [(k-205) as char]
  else if k==601 then ['\U{18f}']
  else if k==603 then ['\U{190}']
  else if k==604 then ['\U{a7ab}']
  else [c])
  else (if k==608 then ['\U{193}']
  else if k==609 then ['\U{a7ac}']
  else if k==611 then ['\U{194}']
  else if k==612 then ['\U{a7cb}']
  else if k==613 then ['\U{a78d}']
  else if k==614 then ['\U{a7aa}']
  else if k==616 then ['\U{197}']
  else [c])))
  else (if k<647 then
  (if k<626 then
  (if k==617 then ['\U{196}']
  else if k==618 then ['\U{a7ae}']
  else if k==619 then ['\U{2c62}']
  else if k==620 then ['\U{a7ad}']
  else if k==623 then ['\U{19c}']
  else if k==625 then ['\U{2c6e}']
  else [c])
  else (if k==626 then ['\U{19d}']
  else if k==629 then ['\U{19f}']
  else if k==637 then ['\U{2c64}']
  else if k==640 then ['\U{1a6}']
  else if k==642 then ['\U{a7c5}']
  else if k==643 then ['\U{1a9}']
  else [c]))
  else (if k<669 then
  (if k==647 then ['\U{a7b1}']
  else if k==648 then ['\U{1ae}']
  else if k==649 then ['\U{244}']
  else if 650<=k<=651 then [(k-217) as char]
  else if k==652 then ['\U{245}']
  else if k==658 then ['\U{1b7}']
  else [c])
  else (if k==669 then ['\U{a7b2}']
  else if k==670 then ['\U{a7b0}']
  else if k==837 then ['\U{399}']
  else if k==881 then ['\U{370}']
  else if k==883 then ['\U{372}']
  else if k==887 then ['\U{376}']
  else if 891<=k<=893 then [(k+130) as char]
  else [c]))))))
  else (if k<1255 then
  (if k<1149 then
  (if k<1005 then
  (if k<982 then
  (if k<963 then
  (if k==912 then "\U{399}\U{308}\U{301}"
  else if k==940 then ['\U{386}']
  else if 941<=k<=943 then [(k-37) as char]
  else if k==944 then "\U{3a5}\U{308}\U{301}"
  else if 945<=k<=961 then [(k-32) as char]
  else if k==962 then ['\U{3a3}']
  else [c])
  else (if 963<=k<=971 then [(k-32) as char]
  else if k==972 then ['\U{38c}']
  else if 973<=k<=974 then [(k-63) as char]
  else if k==976 then ['\U{392}']
  else if k==977 then ['\U{398}']
  else if k==981 then ['\U{3a6}']
  else [c]))
  else (if k<993 then
  (if k==982 then ['\U{3a0}']
  else if k==983 then ['\U{3cf}']
  else if k==985 then ['\U{3d8}']
  else if k==987 then ['\U{3da}']
  else if k==989 then ['\U{3dc}']
  else if k==991 then ['\U{3de}']
  else [c])
  else (if k==993 then ['\U{3e0}']
  else if k==995 then ['\U{3e2}']
  else if k==997 then ['\U{3e4}']
  else if k==999 then ['\U{3e6}']
  else if k==1001 then ['\U{3e8}']
  else if k==1003 then ['\U{3ea}']
  else [c])))
  else (if k<1123 then
  (if k<1013 then
  (if k==1005 then ['\U{3ec}']
  else if k==1007 then ['\U{3ee}']
  else if k==1008 then ['\U{39a}']
  else if k==1009 then ['\U{3a1}']
  else if k==1010 then ['\U{3f9}']
  else if k==1011 then ['\U{37f}']
  else [c])
  else (if k==1013 then ['\U{395}']
  else if k==1016 then ['\U{3f7}']
  else if k==1019 then ['\U{3fa}']
  else if 1072<=k<=1103 then [(k-32) as char]
  else if 1104<=k<=1119 then [(k-80) as char]
  else if k==1121 then ['\U{460}']
  else [c]))
  else (if k<1135 then
  (if k==1123 then ['\U{462}']
  else if k==1125 then ['\U{464}']
  else if k==1127 then ['\U{466}']
  else if k==1129 then ['\U{468}']
  else if k==1131 then ['\U{46a}']
  else if k==1133 then ['\U{46c}']
  else [c])
  else (if k==1135 then ['\U{46e}']
  else if k==1137 then ['\U{470}']
  else if k==1139 then ['\U{472}']
  else if k==1141 then ['\U{474}']
  else if k==1143 then ['\U{476}']
  else if k==1145 then ['\U{478}']
  else if k==1147 then ['\U{47a}']
  else [c]))))
  else (if k<1205 then
  (if k<1181 then
  (if k<1169 then
  (if k==1149 then ['\U{47c}']
  else if k==1151 then ['\U{47e}']
  else if k==1153 then ['\U{480}']
  else if k==1163 then ['\U{48a}']
  else if k==1165 then ['\U{48c}']
  else if k==1167 then ['\U{48e}']
  else [c])
  else (if k==1169 then ['\U{490}']
  else if k==1171 then ['\U{492}']
  else if k==1173 then ['\U{494}']
  else if k==1175 then ['\U{496}']
  else if k==1177 then ['\U{498}']
  else if k==1179 then ['\U{49a}']
  else [c]))
  else (if k<1193 then
  (if k==1181 then ['\U{49c}']
  else if k==1183 then ['\U{49e}']
  else if k==1185 then ['\U{4a0}']
  else if k==1187 then ['\U{4a2}']
  else if k==1189 then ['\U{4a4}']
  else if k==1191 then ['\U{4a6}']
  else [c])
  else (if k==1193 then ['\U{4a8}']
  else if k==1195 then ['\U{4aa}']
  else if k==1197 then ['\U{4ac}']
  else if k==1199 then ['\U{4ae}']
  else if k==1201 then ['\U{4b0}']
  else if k==1203 then ['\U{4b2}']
  else [c])))
  else (if k<1230 then
  (if k<1218 then
  (if k==1205 then ['\U{4b4}']
  else if k==1207 then ['\U{4b6}']
  else if k==1209 then ['\U{4b8}']
  else if k==1211 then ['\U{4ba}']
  else if k==1213 then ['\U{4bc}']
  else if k==1215 then ['\U{4be}']
  else [c])
  else (if k==1218 then ['\U{4c1}']
  else if k==1220 then ['\U{4c3}']
  else if k==1222 then ['\U{4c5}']
  else if k==1224 then ['\U{4c7}']
  else if k==1226 then ['\U{4c9}']
  else if k==1228 then ['\U{4cb}']
  else [c]))
  else (if k<1241 then
  (if k==1230 then ['\U{4cd}']
  else if k==1231 then ['\U{4c0}']
  else if k==1233 then ['\U{4d0}']
  else if k==1235 then ['\U{4d2}']
  else if k==1237 then ['\U{4d4}']
  else if k==1239 then ['\U{4d6}']
  else [c])
  else (if k==1241 then ['\U{4d8}']
  else if k==1243 then ['\U{4da}']
  else if k==1245 then ['\U{4dc}']
  else if k==1247 then ['\U{4de}']
  else if k==1249 then ['\U{4e0}']
  else if k==1251 then ['\U{4e2}']
  else if k==1253 then ['\U{4e4}']
  else [c])))))
  else (if k<7304 then
  (if k<1303 then
  (if k<1279 then
  (if k<1267 then
  (if k==1255 then ['\U{4e6}']
  else if k==1257 then ['\U{4e8}']
  else if k==1259 then ['\U{4ea}']
  else if k==1261 then ['\U{4ec}']
  else if k==1263 then ['\U{4ee}']
  else if k==1265 then ['\U{4f0}']
  else [c])
  else (if k==1267 then ['\U{4f2}']
  else if k==1269 then ['\U{4f4}']
  else if k==1271 then ['\U{4f6}']
  else if k==1273 then ['\U{4f8}']
  else if k==1275 then ['\U{4fa}']
  else if k==1277 then ['\U{4fc}']
  else [c]))
  else (if k<1291 then
  (if k==1279 then ['\U{4fe}']
  else if k==1281 then ['\U{500}']
  else if k==1283 then ['\U{502}']
  else if k==1285 then ['\U{504}']
  else if k==1287 then ['\U{506}']
  else if k==1289 then ['\U{508}']
  else [c])
  else (if k==1291 then ['\U{50a}']
  else if k==1293 then ['\U{50c}']
  else if k==1295 then ['\U{50e}']
  else if k==1297 then ['\U{510}']
  else if k==1299 then ['\U{512}']
  else if k==1301 then ['\U{514}']
  else [c])))
  else (if k<1327 then
  (if k<1315 then
  (if k==1303 then ['\U{516}']
  else if k==1305 then ['\U{518}']
  else if k==1307 then ['\U{51a}']
  else if k==1309 then ['\U{51c}']
  else if k==1311 then ['\U{51e}']
  else if k==1313 then ['\U{520}']
  else [c])
  else (if k==1315 then ['\U{522}']
  else if k==1317 then ['\U{524}']
  else if k==1319 then ['\U{526}']
  else if k==1321 then ['\U{528}']
  else if k==1323 then ['\U{52a}']
  else if k==1325 then ['\U{52c}']
  else [c]))
  else (if k<7296 then
  (if k==1327 then ['\U{52e}']
  else if 1377<=k<=1414 then [(k-48) as char]
  else if k==1415 then "\U{535}\U{552}"
  else if 4304<=k<=4346 then [(k+3008) as char]
  else if 4349<=k<=4351 then [(k+3008) as char]
  else if 5112<=k<=5117 then [(k-8) as char]
  else [c])
  else (if k==7296 then ['\U{412}']
  else if k==7297 then ['\U{414}']
  else if k==7298 then ['\U{41e}']
  else if 7299<=k<=7300 then [(k-6242) as char]
  else if k==7301 then ['\U{422}']
  else if k==7302 then ['\U{42a}']
  else if k==7303 then ['\U{462}']
  else [c]))))
  else (if k<7721 then
  (if k<7695 then
  (if k<7683 then
  (if k==7304 then ['\U{a64a}']
  else if k==7306 then ['\U{1c89}']
  else if k==7545 then ['\U{a77d}']
  else if k==7549 then ['\U{2c63}']
  else if k==7566 then ['\U{a7c6}']
  else if k==7681 then ['\U{1e00}']
  else [c])
  else (if k==7683 then ['\U{1e02}']
  else if k==7685 then ['\U{1e04}']
  else if k==7687 then ['\U{1e06}']
  else if k==7689 then ['\U{1e08}']
  else if k==7691 then ['\U{1e0a}']
  else if k==7693 then ['\U{1e0c}']
  else [c]))
  else (if k<7707 then
  (if k==7695 then ['\U{1e0e}']
  else if k==7697 then ['\U{1e10}']
  else if k==7699 then ['\U{1e12}']
  else if k==7701 then ['\U{1e14}']
  else if k==7703 then ['\U{1e16}']
  else if k==7705 then ['\U{1e18}']
  else [c])
  else (if k==7707 then ['\U{1e1a}']
  else if k==7709 then ['\U{1e1c}']
  else if k==7711 then ['\U{1e1e}']
  else if k==7713 then ['\U{1e20}']
  else if k==7715 then ['\U{1e22}']
  else if k==7717 then ['\U{1e24}']
  else if k==7719 then ['\U{1e26}']
  else [c])))
  else (if k<7745 then
  (if k<7733 then
  (if k==7721 then ['\U{1e28}']
  else if k==7723 then ['\U{1e2a}']
  else if k==7725 then ['\U{1e2c}']
  else if k==7727 then ['\U{1e2e}']
  else if k==7729 then ['\U{1e30}']
  else if k==7731 then ['\U{1e32}']
  else [c])
  else (if k==7733 then ['\U{1e34}']
  else if k==7735 then ['\U{1e36}']
  else if k==7737 then ['\U{1e38}']
  else if k==7739 then ['\U{1e3a}']
  else if k==7741 then ['\U{1e3c}']
  else if k==7743 then ['\U{1e3e}']
  else [c]))
  else (if k<7757 then
  (if k==7745 then ['\U{1e40}']
  else if k==7747 then ['\U{1e42}']
  else if k==7749 then ['\U{1e44}']
  else if k==7751 then ['\U{1e46}']
  else if k==7753 then ['\U{1e48}']
  else if k==7755 then ['\U{1e4a}']
  else [c])
  else (if k==7757 then ['\U{1e4c}']
  else if k==7759 then ['\U{1e4e}']
  else if k==7761 then ['\U{1e50}']
  else if k==7763 then ['\U{1e52}']
  else if k==7765 then ['\U{1e54}']
  else if k==7767 then ['\U{1e56}']
  else if k==7769 then ['\U{1e58}']
  else [c])))))))
  else (if k<11393 then
  (if k<8048 then
  (if k<7867 then
  (if k<7819 then
  (if k<7795 then
  (if k<7783 then
  (if k==7771 then ['\U{1e5a}']
  else if k==7773 then ['\U{1e5c}']
  else if k==7775 then ['\U{1e5e}']
  else if k==7777 then ['\U{1e60}']
  else if k==7779 then ['\U{1e62}']
  else if k==7781 then ['\U{1e64}']
  else [c])
  else (if k==7783 then ['\U{1e66}']
  else if k==7785 then ['\U{1e68}']
  else if k==7787 then ['\U{1e6a}']
  else if k==7789 then ['\U{1e6c}']
  else if k==7791 then ['\U{1e6e}']
  else if k==7793 then ['\U{1e70}']
  else [c]))
  else (if k<7807 then
  (if k==7795 then ['\U{1e72}']
  else if k==7797 then ['\U{1e74}']
  else if k==7799 then ['\U{1e76}']
  else if k==7801 then ['\U{1e78}']
  else if k==7803 then ['\U{1e7a}']
  else if k==7805 then ['\U{1e7c}']
  else [c])
  else (if k==7807 then ['\U{1e7e}']
  else if k==7809 then ['\U{1e80}']
  else if k==7811 then ['\U{1e82}']
  else if k==7813 then ['\U{1e84}']
  else if k==7815 then ['\U{1e86}']
  else if k==7817 then ['\U{1e88}']
  else [c])))
  else (if k<7841 then
  (if k<7830 then
  (if k==7819 then ['\U{1e8a}']
  else if k==7821 then ['\U{1e8c}']
  else if k==7823 then ['\U{1e8e}']
  else if k==7825 then ['\U{1e90}']
  else if k==7827 then ['\U{1e92}']
  else if k==7829 then ['\U{1e94}']
  else [c])
  else (if k==7830 then "\U{48}\U{331}"
  else if k==7831 then "\U{54}\U{308}"
  else if k==7832 then "\U{57}\U{30a}"
  else if k==7833 then "\U{59}\U{30a}"
  else if k==7834 then "\U{41}\U{2be}"
  else if k==7835 then ['\U{1e60}']
  else [c]))
  else (if k<7853 then
  (if k==7841 then ['\U{1ea0}']
  else if k==7843 then ['\U{1ea2}']
  else if k==7845 then ['\U{1ea4}']
  else if k==7847 then ['\U{1ea6}']
  else if k==7849 then ['\U{1ea8}']
  else if k==7851 then ['\U{1eaa}']
  else [c])
  else (if k==7853 then ['\U{1eac}']
  else if k==7855 then ['\U{1eae}']
  else if k==7857 then ['\U{1eb0}']
  else if k==7859 then ['\U{1eb2}']
  else if k==7861 then ['\U{1eb4}']
  else if k==7863 then ['\U{1eb6}']
  else if k==7865 then ['\U{1eb8}']
  else [c]))))
  else (if k<7915 then
  (if k<7891 then
  (if k<7879 then
  (if k==7867 then ['\U{1eba}']
  else if k==7869 then ['\U{1ebc}']
  else if k==7871 then ['\U{1ebe}']
  else if k==7873 then ['\U{1ec0}']
  else if k==7875 then ['\U{1ec2}']
  else if k==7877 then ['\U{1ec4}']
  else [c])
  else (if k==7879 then ['\U{1ec6}']
  else if k==7881 then ['\U{1ec8}']
  else if k==7883 then ['\U{1eca}']
  else if k==7885 then ['\U{1ecc}']
  else if k==7887 then ['\U{1ece}']
  else if k==7889 then ['\U{1ed0}']
  else [c]))
  else (if k<7903 then
  (if k==7891 then ['\U{1ed2}']
  else if k==7893 then ['\U{1ed4}']
  else if k==7895 then ['\U{1ed6}']
  else if k==7897 then ['\U{1ed8}']
  else if k==7899 then ['\U{1eda}']
  else if k==7901 then ['\U{1edc}']
  else [c])
  else (if k==7903 then ['\U{1ede}']
  else if k==7905 then ['\U{1ee0}']
  else if k==7907 then ['\U{1ee2}']
  else if k==7909 then ['\U{1ee4}']
  else if k==7911 then ['\U{1ee6}']
  else if k==7913 then ['\U{1ee8}']
  else [c])))
  else (if k<7952 then
  (if k<7927 then
  (if k==7915 then ['\U{1eea}']
  else if k==7917 then ['\U{1eec}']
  else if k==7919 then ['\U{1eee}']
  else if k==7921 then ['\U{1ef0}']
  else if k==7923 then ['\U{1ef2}']
  else if k==7925 then ['\U{1ef4}']
  else [c])
  else (if k==7927 then ['\U{1ef6}']
  else if k==7929 then ['\U{1ef8}']
  else if k==7931 then ['\U{1efa}']
  else if k==7933 then ['\U{1efc}']
  else if k==7935 then ['\U{1efe}']
  else if 7936<=k<=7943 then [(k+8) as char]
  else [c]))
  else (if k<8018 then
  (if 7952<=k<=7957 then [(k+8) as char]
  else if 7968<=k<=7975 then [(k+8) as char]
  else if 7984<=k<=7991 then [(k+8) as char]
  else if 8000<=k<=8005 then [(k+8) as char]
  else if k==8016 then "\U{3a5}\U{313}"
  else if k==8017 then ['\U{1f59}']
  else [c])
  else (if k==8018 then "\U{3a5}\U{313}\U{300}"
  else if k==8019 then ['\U{1f5b}']
  else if k==8020 then "\U{3a5}\U{313}\U{301}"
  else if k==8021 then ['\U{1f5d}']
  else if k==8022 then "\U{3a5}\U{313}\U{342}"
  else if k==8023 then ['\U{1f5f}']
  else if 8032<=k<=8039 then [(k+8) as char]
  else [c])))))
  else (if k<8107 then
  (if k<8082 then
  (if k<8070 then
  (if k<8064 then
  (if 8048<=k<=8049 then [(k+74) as char]
  else if 8050<=k<=8053 then [(k+86) as char]
  else if 8054<=k<=8055 then [(k+100) as char]
  else if 8056<=k<=8057 then [(k+128) as char]
  else if 8058<=k<=8059 then [(k+112) as char]
  else if 8060<=k<=8061 then [(k+126) as char]
  else [c])
  else (if k==8064 then "\U{1f08}\U{399}"
  else if k==8065 then "\U{1f09}\U{399}"
  else if k==8066 then "\U{1f0a}\U{399}"
  else if k==8067 then "\U{1f0b}\U{399}"
  else if k==8068 then "\U{1f0c}\U{399}"
  else if k==8069 then "\U{1f0d}\U{399}"
  else [c]))
  else (if k<8076 then
  (if k==8070 then "\U{1f0e}\U{399}"
  else if k==8071 then "\U{1f0f}\U{399}"
  else if k==8072 then "\U{1f08}\U{399}"
  else if k==8073 then "\U{1f09}\U{399}"
  else if k==8074 then "\U{1f0a}\U{399}"
  else if k==8075 then "\U{1f0b}\U{399}"
  else [c])
  else (if k==8076 then "\U{1f0c}\U{399}"
  else if k==8077 then "\U{1f0d}\U{399}"
  else if k==8078 then "\U{1f0e}\U{399}"
  else if k==8079 then "\U{1f0f}\U{399}"
  else if k==8080 then "\U{1f28}\U{399}"
  else if k==8081 then "\U{1f29}\U{399}"
  else [c])))
  else (if k<8094 then
  (if k<8088 then
  (if k==8082 then "\U{1f2a}\U{399}"
  else if k==8083 then "\U{1f2b}\U{399}"
  else if k==8084 then "\U{1f2c}\U{399}"
  else if k==8085 then "\U{1f2d}\U{399}"
  else if k==8086 then "\U{1f2e}\U{399}"
  else if k==8087 then "\U{1f2f}\U{399}"
  else [c])
  else (if k==8088 then "\U{1f28}\U{399}"
  else if k==8089 then "\U{1f29}\U{399}"
  else if k==8090 then "\U{1f2a}\U{399}"
  else if k==8091 then "\U{1f2b}\U{399}"
  else if k==8092 then "\U{1f2c}\U{399}"
  else if k==8093 then "\U{1f2d}\U{399}"
  else [c]))
  else (if k<8100 then
  (if k==8094 then "\U{1f2e}\U{399}"
  else if k==8095 then "\U{1f2f}\U{399}"
  else if k==8096 then "\U{1f68}\U{399}"
  else if k==8097 then "\U{1f69}\U{399}"
  else if k==8098 then "\U{1f6a}\U{399}"
  else if k==8099 then "\U{1f6b}\U{399}"
  else [c])
  else (if k==8100 then "\U{1f6c}\U{399}"
  else if k==8101 then "\U{1f6d}\U{399}"
  else if k==8102 then "\U{1f6e}\U{399}"
  else if k==8103 then "\U{1f6f}\U{399}"
  else if k==8104 then "\U{1f68}\U{399}"
  else if k==8105 then "\U{1f69}\U{399}"
  else if k==8106 then "\U{1f6a}\U{399}"
  else [c]))))
  else (if k<8162 then
  (if k<8126 then
  (if k<8114 then
  (if k==8107 then "\U{1f6b}\U{399}"
  else if k==8108 then "\U{1f6c}\U{399}"
  else if k==8109 then "\U{1f6d}\U{399}"
  else if k==8110 then "\U{1f6e}\U{399}"
  else if k==8111 then "\U{1f6f}\U{399}"
  else if 8112<=k<=8113 then [(k+8) as char]
  else [c])
  else (if k==8114 then "\U{1fba}\U{399}"
  else if k==8115 then "\U{391}\U{399}"
  else if k==8116 then "\U{386}\U{399}"
  else if k==8118 then "\U{391}\U{342}"
  else if k==8119 then "\U{391}\U{342}\U{399}"
  else if k==8124 then "\U{391}\U{399}"
  else [c]))
  else (if k<8140 then
  (if k==8126 then ['\U{399}']
  else if k==8130 then "\U{1fca}\U{399}"
  else if k==8131 then "\U{397}\U{399}"
  else if k==8132 then "\U{389}\U{399}"
  else if k==8134 then "\U{397}\U{342}"
  else if k==8135 then "\U{397}\U{342}\U{399}"
  else [c])
  else (if k==8140 then "\U{397}\U{399}"
  else if 8144<=k<=8145 then [(k+8) as char]
  else if k==8146 then "\U{399}\U{308}\U{300}"
  else if k==8147 then "\U{399}\U{308}\U{301}"
  else if k==8150 then "\U{399}\U{342}"
  else if k==8151 then "\U{399}\U{308}\U{342}"
  else if 8160<=k<=8161 then [(k+8) as char]
  else [c])))
  else (if k<8526 then
  (if k<8178 then
  (if k==8162 then "\U{3a5}\U{308}\U{300}"
  else if k==8163 then "\U{3a5}\U{308}\U{301}"
  else if k==8164 then "\U{3a1}\U{313}"
  else if k==8165 then ['\U{1fec}']
  else if k==8166 then "\U{3a5}\U{342}"
  else if k==8167 then "\U{3a5}\U{308}\U{342}"
  else [c])
  else (if k==8178 then "\U{1ffa}\U{399}"
  else if k==8179 then "\U{3a9}\U{399}"
  else if k==8180 then "\U{38f}\U{399}"
  else if k==8182 then "\U{3a9}\U{342}"
  else if k==8183 then "\U{3a9}\U{342}\U{399}"
  else if k==8188 then "\U{3a9}\U{399}"
  else [c]))
  else (if k<11365 then
  (if k==8526 then ['\U{2132}']
  else if 8560<=k<=8575 then [(k-16) as char]
  else if k==8580 then ['\U{2183}']
  else if 9424<=k<=9449 then [(k-26) as char]
  else if 11312<=k<=11359 then [(k-48) as char]
  else if k==11361 then ['\U{2c60}']
  else [c])
  else (if k==11365 then ['\U{23a}']
  else if k==11366 then ['\U{23e}']
  else if k==11368 then ['\U{2c67}']
  else if k==11370 then ['\U{2c69}']
  else if k==11372 then ['\U{2c6b}']
  else if k==11379 then ['\U{2c72}']
  else if k==11382 then ['\U{2c75}']
  else [c]))))))
  else (if k<42799 then
  (if k<11491 then
  (if k<11441 then
  (if k<11417 then
  (if k<11405 then
  (if k==11393 then ['\U{2c80}']
  else if k==11395 then ['\U{2c82}']
  else if k==11397 then ['\U{2c84}']
  else if k==11399 then ['\U{2c86}']
  else if k==11401 then ['\U{2c88}']
  else if k==11403 then ['\U{2c8a}']
  else [c])
  else (if k==11405 then ['\U{2c8c}']
  else if k==11407 then ['\U{2c8e}']
  else if k==11409 then ['\U{2c90}']
  else if k==11411 then ['\U{2c92}']
  else if k==11413 then ['\U{2c94}']
  else if k==11415 then ['\U{2c96}']
  else [c]))
  else (if k<11429 then
  (if k==11417 then ['\U{2c98}']
  else if k==11419 then ['\U{2c9a}']
  else if k==11421 then ['\U{2c9c}']
  else if k==11423 then ['\U{2c9e}']
  else if k==11425 then ['\U{2ca0}']
  else if k==11427 then ['\U{2ca2}']
  else [c])
  else (if k==11429 then ['\U{2ca4}']
  else if k==11431 then ['\U{2ca6}']
  else if k==11433 then ['\U{2ca8}']
  else if k==11435 then ['\U{2caa}']
  else if k==11437 then ['\U{2cac}']
  else if k==11439 then ['\U{2cae}']
  else [c])))
  else (if k<11465 then
  (if k<11453 then
  (if k==11441 then ['\U{2cb0}']
  else if k==11443 then ['\U{2cb2}']
  else if k==11445 then ['\U{2cb4}']
  else if k==11447 then ['\U{2cb6}']
  else if k==11449 then ['\U{2cb8}']
  else if k==11451 then ['\U{2cba}']
  else [c])
  else (if k==11453 then ['\U{2cbc}']
  else if k==11455 then ['\U{2cbe}']
  else if k==11457 then ['\U{2cc0}']
  else if k==11459 then ['\U{2cc2}']
  else if k==11461 then ['\U{2cc4}']
  else if k==11463 then ['\U{2cc6}']
  else [c]))
  else (if k<11477 then
  (if k==11465 then ['\U{2cc8}']
  else if k==11467 then ['\U{2cca}']
  else if k==11469 then ['\U{2ccc}']
  else if k==11471 then ['\U{2cce}']
  else if k==11473 then ['\U{2cd0}']
  else if k==11475 then ['\U{2cd2}']
  else [c])
  else (if k==11477 then ['\U{2cd4}']
  else if k==11479 then ['\U{2cd6}']
  else if k==11481 then ['\U{2cd8}']
  else if k==11483 then ['\U{2cda}']
  else if k==11485 then ['\U{2cdc}']
  else if k==11487 then ['\U{2cde}']
  else if k==11489 then ['\U{2ce0}']
  else [c]))))
  else (if k<42597 then
  (if k<42571 then
  (if k<11565 then
  (if k==11491 then ['\U{2ce2}']
  else if k==11500 then ['\U{2ceb}']
  else if k==11502 then ['\U{2ced}']
  else if k==11507 then ['\U{2cf2}']
  else if 11520<=k<=11557 then [(k-7264) as char]
  else if k==11559 then ['\U{10c7}']
  else [c])
  else (if k==11565 then ['\U{10cd}']
  else if k==42561 then ['\U{a640}']
  else if k==42563 then ['\U{a642}']
  else if k==42565 then ['\U{a644}']
  else if k==42567 then ['\U{a646}']
  else if k==42569 then ['\U{a648}']
  else [c]))
  else (if k<42583 then
  (if k==42571 then ['\U{a64a}']
  else if k==42573 then ['\U{a64c}']
  else if k==42575 then ['\U{a64e}']
  else if k==42577 then ['\U{a650}']
  else if k==42579 then ['\U{a652}']
  else if k==42581 then ['\U{a654}']
  else [c])
  else (if k==42583 then ['\U{a656}']
  else if k==42585 then ['\U{a658}']
  else if k==42587 then ['\U{a65a}']
  else if k==42589 then ['\U{a65c}']
  else if k==42591 then ['\U{a65e}']
  else if k==42593 then ['\U{a660}']
  else if k==42595 then ['\U{a662}']
  else [c])))
  else (if k<42639 then
  (if k<42627 then
  (if k==42597 then ['\U{a664}']
  else if k==42599 then ['\U{a666}']
  else if k==42601 then ['\U{a668}']
  else if k==42603 then ['\U{a66a}']
  else if k==42605 then ['\U{a66c}']
  else if k==42625 then ['\U{a680}']
  else [c])
  else (if k==42627 then ['\U{a682}']
  else if k==42629 then ['\U{a684}']
  else if k==42631 then ['\U{a686}']
  else if k==42633 then ['\U{a688}']
  else if k==42635 then ['\U{a68a}']
  else if k==42637 then ['\U{a68c}']
  else [c]))
  else (if k<42651 then
  (if k==42639 then ['\U{a68e}']
  else if k==42641 then ['\U{a690}']
  else if k==42643 then ['\U{a692}']
  else if k==42645 then ['\U{a694}']
  else if k==42647 then ['\U{a696}']
  else if k==42649 then ['\U{a698}']
  else [c])
  else (if k==42651 then ['\U{a69a}']
  else if k==42787 then ['\U{a722}']
  else if k==42789 then ['\U{a724}']
  else if k==42791 then ['\U{a726}']
  else if k==42793 then ['\U{a728}']
  else if k==42795 then ['\U{a72a}']
  else if k==42797 then ['\U{a72c}']
  else [c])))))
  else (if k<42915 then
  (if k<42849 then
  (if k<42825 then
  (if k<42813 then
  (if k==42799 then ['\U{a72e}']
  else if k==42803 then ['\U{a732}']
  else if k==42805 then ['\U{a734}']
  else if k==42807 then ['\U{a736}']
  else if k==42809 then ['\U{a738}']
  else if k==42811 then ['\U{a73a}']
  else [c])
  else (if k==42813 then ['\U{a73c}']
  else if k==42815 then ['\U{a73e}']
  else if k==42817 then ['\U{a740}']
  else if k==42819 then ['\U{a742}']
  else if k==42821 then ['\U{a744}']
  else if k==42823 then ['\U{a746}']
  else [c]))
  else (if k<42837 then
  (if k==42825 then ['\U{a748}']
  else if k==42827 then ['\U{a74a}']
  else if k==42829 then ['\U{a74c}']
  else if k==42831 then ['\U{a74e}']
  else if k==42833 then ['\U{a750}']
  else if k==42835 then ['\U{a752}']
  else [c])
  else (if k==42837 then ['\U{a754}']
  else if k==42839 then ['\U{a756}']
  else if k==42841 then ['\U{a758}']
  else if k==42843 then ['\U{a75a}']
  else if k==42845 then ['\U{a75c}']
  else if k==42847 then ['\U{a75e}']
  else [c])))
  else (if k<42883 then
  (if k<42861 then
  (if k==42849 then ['\U{a760}']
  else if k==42851 then ['\U{a762}']
  else if k==42853 then ['\U{a764}']
  else if k==42855 then ['\U{a766}']
  else if k==42857 then ['\U{a768}']
  else if k==42859 then ['\U{a76a}']
  else [c])
  else (if k==42861 then ['\U{a76c}']
  else if k==42863 then ['\U{a76e}']
  else if k==42874 then ['\U{a779}']
  else if k==42876 then ['\U{a77b}']
  else if k==42879 then ['\U{a77e}']
  else if k==42881 then ['\U{a780}']
  else [c]))
  else (if k<42900 then
  (if k==42883 then ['\U{a782}']
  else if k==42885 then ['\U{a784}']
  else if k==42887 then ['\U{a786}']
  else if k==42892 then ['\U{a78b}']
  else if k==42897 then ['\U{a790}']
  else if k==42899 then ['\U{a792}']
  else [c])
  else (if k==42900 then ['\U{a7c4}']
  else if k==42903 then ['\U{a796}']
  else if k==42905 then ['\U{a798}']
  else if k==42907 then ['\U{a79a}']
  else if k==42909 then ['\U{a79c}']
  else if k==42911 then ['\U{a79e}']
  else if k==42913 then ['\U{a7a0}']
  else [c]))))
  else (if k<64256 then
  (if k<42952 then
  (if k<42937 then
  (if k==42915 then ['\U{a7a2}']
  else if k==42917 then ['\U{a7a4}']
  else if k==42919 then ['\U{a7a6}']
  else if k==42921 then ['\U{a7a8}']
  else if k==42933 then ['\U{a7b4}']
  else if k==42935 then ['\U{a7b6}']
  else [c])
  else (if k==42937 then ['\U{a7b8}']
  else if k==42939 then ['\U{a7ba}']
  else if k==42941 then ['\U{a7bc}']
  else if k==42943 then ['\U{a7be}']
  else if k==42945 then ['\U{a7c0}']
  else if k==42947 then ['\U{a7c2}']
  else [c]))
  else (if k<42965 then
  (if k==42952 then ['\U{a7c7}']
  else if k==42954 then ['\U{a7c9}']
  else if k==42957 then ['\U{a7cc}']
  else if k==42959 then ['\U{a7ce}']
  else if k==42961 then ['\U{a7d0}']
  else if k==42963 then ['\U{a7d2}']
  else [c])
  else (if k==42965 then ['\U{a7d4}']
  else if k==42967 then ['\U{a7d6}']
  else if k==42969 then ['\U{a7d8}']
  else if k==42971 then ['\U{a7da}']
  else if k==42998 then ['\U{a7f5}']
  else if k==43859 then ['\U{a7b3}']
  else if 43888<=k<=43967 then [(k-38864) as char]
  else [c])))
  else (if k<65345 then
  (if k<64262 then
  (if k==64256 then "\U{46}\U{46}"
  else if k==64257 then "\U{46}\U{49}"
  else if k==64258 then "\U{46}\U{4c}"
  else if k==64259 then "\U{46}\U{46}\U{49}"
  else if k==64260 then "\U{46}\U{46}\U{4c}"
  else if k==64261 then "\U{53}\U{54}"
  else [c])
  else (if k==64262 then "\U{53}\U{54}"
  else if k==64275 then "\U{544}\U{546}"
  else if k==64276 then "\U{544}\U{535}"
  else if k==64277 then "\U{544}\U{53b}"
  else if k==64278 then "\U{54e}\U{546}"
  else if k==64279 then "\U{544}\U{53d}"
  else [c]))
  else (if k<67003 then
  (if 65345<=k<=65370 then [(k-32) as char]
  else if 66600<=k<=66639 then [(k-40) as char]
  else if 66776<=k<=66811 then [(k-40) as char]
  else if 66967<=k<=66977 then [(k-39) as char]
  else if 66979<=k<=66993 then [(k-39) as char]
  else if 66995<=k<=67001 then [(k-39) as char]
  else [c])
  else (if 67003<=k<=67004 then [(k-39) as char]
  else if 68800<=k<=68850 then [(k-64) as char]
  else if 68976<=k<=68997 then [(k-32) as char]
  else if 71872<=k<=71903 then [(k-32) as char]
  else if 93792<=k<=93823 then [(k-32) as char]
  else if 93883<=k<=93907 then [(k-27) as char]
  else if 125218<=k<=125251 then [(k-34) as char]
  else [c])))))))
}

method TwinComputeFull(p:J) returns (o:Result) { o:=TwinCompute(p); }
method AssertSpec(p:J) {
  var o:=TwinCompute(p);
  assert o.Throw? == Bad(p);
  assert o.Throw? ==> o.message==Err;
  assert o.Outside? == (!Bad(p) && Over(Rows(p)));
  assert o.Inside? ==> Get(o.payload,"gross_volume_usd")==N(R2(Gross(Rows(p))));
  assert o.Inside? ==> Get(o.payload,"net_volume_usd")==N(R2(Net(Rows(p))));
  assert o.Inside? ==> Get(o.payload,"netting_efficiency_pct")==N(R2(Pct(Gross(Rows(p)),Net(Rows(p)))));
  assert o.Inside? ==> Get(o.payload,"estimated_settlement_savings_usd")==N(R2(Saves(Rows(p))));
  assert o.Inside? ==> Get(o.payload,"currency_count")==N(|Rows(p)| as real);
  assert o.Inside? ==> Get(o.payload,"positions")==A(AllRows(Rows(p)),NonFinite,TV(""));
  assert o.Inside? ==> Get(o.payload,"regulatory_basis")==Txt(Basis);
  assert o.Inside? ==> o.flags == Flags(Rows(p));
}
