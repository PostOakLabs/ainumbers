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
datatype SourceRow = SourceRow(self:J, fields:map<string,J>)
datatype SourceRows = SourceRows(kind:string, rows:seq<SourceRow>)
function Prop(x:SourceRow,k:string):J { if x.self.truth then Get(x.fields,k) else x.self }
datatype Rank = NonIndex | Index(value:nat)
datatype Raw = Raw(name:string,amount:real,rank:Rank)
datatype Key = Key(name:string,rank:Rank)
datatype Pair = Pair(y23:real,y26:real)
datatype Row = Row(name:string,amount:real,weight:Pair,rwa:Pair)
datatype O = Outside | Result(classes:seq<Row>,credit:Pair,bi:real,opCap:Pair,opRwa:Pair,totalRwa:Pair,capital:Pair,
   rwaDelta:real,capDelta:real,ratio:real,direction:string,unknown:bool,status:string,version:string,source:string,
   erba:string,opTool:string,disambiguation:string,flags:seq<string>)
const Version:="BASEL-2023-VS-2026-DELTA-2026-07-17-V1"
const Source:="Basel III Endgame 2023 NPR (88 Fed. Reg. 64028, 2023-09-18) vs 2026 reproposal (three NPRs, 2026-03-19, comments closed 2026-06-18) -- representative credit-risk RW buckets + simplified operational-risk SMA business-indicator coefficient (BI <=1bn bucket, ILM neutralized both years pending US-variant confirmation). rule_status: proposed."
const Disambiguation:="compare_basel_2023_vs_2026 is a representative-bucket credit + operational-risk capital-delta comparator, NOT an exhaustive regulatory RWA engine. rule_status:\"proposed\" -- final rule expected ~Q4 2026; this tool will be re-pinned at finalization. It does NOT replace compute_rwa_erba_2026 (art-355, exposure-level ERBA) or compute_oprisk_sma_2026 (art-356, full SMA) for production-grade single-rule-set computation."
const Inherited: set<string> := {"constructor","__defineGetter__","__defineSetter__","hasOwnProperty","__lookupGetter__","__lookupSetter__","isPrototypeOf","propertyIsEnumerable","toString","valueOf","__proto__","toLocaleString"}
const Weights: map<string,Pair> := map[
  "residential_mortgage_low_ltv":=Pair(0.4,0.2), "residential_mortgage_high_ltv":=Pair(0.75,0.5),
  "corporate_investment_grade":=Pair(0.65,0.5), "corporate_unrated":=Pair(1.0,0.85),
  "retail_revolving":=Pair(0.75,0.75), "retail_other":=Pair(1.0,0.85),"off_balance_sheet_commitment":=Pair(0.75,0.4)]
function W(name:string):Pair { if name in Weights then Weights[name] else Pair(1.0,1.0) }
function Label(name:string):string { if name=="" then "unclassified" else name }
function Add(x:Pair,y:Pair):Pair { Pair(x.y23+y.y23,x.y26+y.y26) }
function Scale(x:Pair,t:real):Pair { Pair(x.y23*t,x.y26*t) }
function Put(k:Key,ks:seq<Key>):seq<Key> decreases |ks| {
  if k.rank.NonIndex? || |ks|==0 then ks+[k] else if ks[0].rank.NonIndex? || k.rank.value<ks[0].rank.value then [k]+ks else [ks[0]]+Put(k,ks[1..])
}
opaque function Credit(s:seq<Raw>,i:nat):Pair requires i<=|s| decreases |s|-i {
  if i==|s| then Pair(0.0,0.0) else
  var w:=W(s[i].name); var next:=Credit(s,i+1); Pair(s[i].amount*w.y23+next.y23,s[i].amount*w.y26+next.y26)
}
opaque predicate AnyUnknown(s:seq<Raw>,i:nat) requires i<=|s| decreases |s|-i {
  i<|s| && (s[i].name !in Weights || AnyUnknown(s,i+1))
}
opaque function {:isolate_assertions} Merge(s:seq<Raw>,i:nat,m:map<string,Row>,ks:seq<Key>,total:Pair,bad:bool):(map<string,Row>,seq<Key>,Pair,bool)
  requires i<=|s| && (forall j | 0<=j<|ks| :: ks[j].name in m)
  ensures forall j | 0<=j<|Merge(s,i,m,ks,total,bad).1| :: Merge(s,i,m,ks,total,bad).1[j].name in Merge(s,i,m,ks,total,bad).0
  ensures Merge(s,i,m,ks,total,bad).2==Add(total,Credit(s,i))
  ensures Merge(s,i,m,ks,total,bad).3==(bad || AnyUnknown(s,i))
  decreases |s|-i
{
  reveal Credit();
  reveal AnyUnknown();
  if i==|s| then (m,ks,total,bad) else
  var r:=s[i]; var k:=Label(r.name); var w:=W(r.name); var n:=Scale(w,r.amount);
  var prev:=if k in m then m[k] else Row(k,0.0,w,Pair(0.0,0.0));
  var m2:=m[k:=Row(k,prev.amount+r.amount,prev.weight,Add(prev.rwa,n))];
  var k2:=if k in m then ks else Put(Key(k,r.rank),ks);
  assert forall j | 0<=j<|k2| :: k2[j].name in m2 by {
    if k !in m { KeysAdded(Key(k,r.rank),ks); }
  }
  var tail:=Merge(s,i+1,m2,k2,Add(total,n),bad||r.name !in Weights);
  assert Credit(s,i)==Add(n,Credit(s,i+1));
  assert Add(Add(total,n),Credit(s,i+1))==Add(total,Add(n,Credit(s,i+1)));
  assert AnyUnknown(s,i)==(r.name !in Weights || AnyUnknown(s,i+1));
  tail
}
lemma KeysAdded(k:Key,ks:seq<Key>)
  ensures forall j | 0<=j<|Put(k,ks)| :: Put(k,ks)[j] in ks || Put(k,ks)[j]==k
  decreases |ks|
{
  if |ks|>0 && k.rank.Index? && ks[0].rank.Index? && k.rank.value>=ks[0].rank.value {
    KeysAdded(k,ks[1..]);
    forall j | 0<=j<|Put(k,ks)| ensures Put(k,ks)[j] in ks || Put(k,ks)[j]==k {
      if j>0 { assert Put(k,ks)[j]==Put(k,ks[1..])[j-1]; }
    }
  }
}
predicate OutsideWhen(x:seq<Raw>) { exists i | 0<=i<|x| :: x[i].name in Inherited }
predicate Numeric(b:real,credit:Pair,o:O) {
  && o.Result? && o.bi==b && o.credit==credit
  && o.opCap==Pair(b*0.12,b*0.09) && o.opRwa==Pair(o.opCap.y23*12.5,o.opCap.y26*12.5)
  && o.totalRwa==Pair(credit.y23+o.opRwa.y23,credit.y26+o.opRwa.y26)
  && o.capital==Pair(o.totalRwa.y23*0.08,o.totalRwa.y26*0.08)
  && o.rwaDelta==o.totalRwa.y26-o.totalRwa.y23 && o.capDelta==o.capital.y26-o.capital.y23
  && o.ratio==(if o.capital.y23>0.0 then o.capDelta/o.capital.y23 else 0.0)
  && o.direction==(if o.capDelta<0.0 then "NET_RELIEF_2026_VS_2023" else if o.capDelta>0.0 then "NET_INCREASE_2026_VS_2023" else "NO_CHANGE")
}
predicate Rule(x:seq<Raw>,b:real,o:O) {
  && (o.Outside? <==> (exists i | 0<=i<|x| :: x[i].name in Inherited))
  && (o.Result? ==> (var m:=Merge(x,0,map[],[],Pair(0.0,0.0),false); Numeric(b,Credit(x,0),o) && o.unknown==AnyUnknown(x,0) && |o.classes|==|m.1| && (forall i | 0<=i<|m.1| :: o.classes[i]==m.0[m.1[i].name])))
  && (o.Result? ==> o.status=="proposed" && o.version==Version && o.source==Source && o.erba=="compute_rwa_erba_2026" && o.opTool=="compute_oprisk_sma_2026" && o.disambiguation==Disambiguation)
  && (o.Result? ==> o.flags==["BASEL_2023_VS_2026_DELTA_COMPUTED",o.direction,"BASEL_2026_REPROPOSAL_RULE_STATUS_PROPOSED"]+(if o.unknown then ["BASEL_DELTA_UNRECOGNIZED_ASSET_CLASS_DEFAULTED"] else []))
}
lemma FlatRevolver() ensures Scale(W("retail_revolving"),100.0)==Pair(75.0,75.0) && "retail_revolving" in Weights {}
lemma InheritedOutside() ensures OutsideWhen([Raw("constructor",1.0,NonIndex)]) { assert [Raw("constructor",1.0,NonIndex)][0].name in Inherited; }
lemma NumericKeysFirst() ensures Put(Key("3",Index(3)),[Key("other",NonIndex)])==[Key("3",Index(3)),Key("other",NonIndex)] {}
function Digits(s:string,v:nat):Rank decreases |s| {
  if |s|==0 then (if v<4294967295 then Index(v) else NonIndex)
  else if '0'<=s[0]<='9' then Digits(s[1..],v*10+(s[0] as int)-48) else NonIndex
}
function ClassRank(s:string):Rank {
  if |s|==0 || |s|>10 || (|s|>1 && s[0]=='0') then NonIndex else Digits(s,0)
}
function One(x:SourceRow):Raw {
  var c:=Prop(x,"asset_class"); var name:=if c.kind=="string" then Trim(c.s) else "";
  Raw(name,DefaultNum(Prop(x,"amount"),0.0),ClassRank(name))
}
function Decode(x:SourceRows):seq<Raw> {
  if x.kind=="array" then seq(|x.rows|,i requires 0<=i<|x.rows|=>One(x.rows[i])) else []
}
method {:isolate_assertions} TwinCompute(rows:SourceRows,bi:J) returns (o:O)
  ensures (var x:=Decode(rows); var b:=DefaultNum(bi,0.0); (o.Outside? <==> (exists i | 0<=i<|x| :: x[i].name in Inherited)))
  ensures (var x:=Decode(rows); var b:=DefaultNum(bi,0.0); (o.Result? ==> (var m:=Merge(x,0,map[],[],Pair(0.0,0.0),false); Numeric(b,Credit(x,0),o) && o.unknown==AnyUnknown(x,0) && |o.classes|==|m.1| && (forall i | 0<=i<|m.1| :: o.classes[i]==m.0[m.1[i].name]))))
  ensures (var x:=Decode(rows); var b:=DefaultNum(bi,0.0); (o.Result? ==> o.status=="proposed" && o.version==Version && o.source==Source && o.erba=="compute_rwa_erba_2026" && o.opTool=="compute_oprisk_sma_2026" && o.disambiguation==Disambiguation))
  ensures o.Result? && !bi.n.Finite? ==> o.bi==0.0
  ensures rows.kind=="array" ==> (forall i | 0<=i<|rows.rows| :: !Prop(rows.rows[i],"amount").n.Finite? ==> Decode(rows)[i].amount==0.0)
  ensures rows.kind=="array" ==> (forall i | 0<=i<|rows.rows| :: (var v:=Prop(rows.rows[i],"asset_class"); Decode(rows)[i].name==(if v.kind=="string" then Trim(v.s) else "")))
  ensures rows.kind=="array" ==> (forall i | 0<=i<|rows.rows| :: Decode(rows)[i].rank==ClassRank(Decode(rows)[i].name))
{ var x:=Decode(rows); var b:=DefaultNum(bi,0.0);
  if OutsideWhen(x) { o := Outside; return; }
  var (m,k,c,u):=Merge(x,0,map[],[],Pair(0.0,0.0),false);
  var op:=Pair(b*0.12,b*0.09);
  var r:=Pair(op.y23*12.5,op.y26*12.5);
  var t:=Pair(c.y23+r.y23,c.y26+r.y26);
  var cap:=Pair(t.y23*0.08,t.y26*0.08);
  var d:=cap.y26-cap.y23;
  var dir:=if d<0.0 then "NET_RELIEF_2026_VS_2023" else if d>0.0 then "NET_INCREASE_2026_VS_2023" else "NO_CHANGE";
  var classes:=seq(|k|,i requires 0<=i<|k| => m[k[i].name]);
  o := Result(classes,c,b,op,r,t,cap,t.y26-t.y23,d,if cap.y23>0.0 then d/cap.y23 else 0.0,dir,u,"proposed",Version,Source,"compute_rwa_erba_2026","compute_oprisk_sma_2026",Disambiguation,
    ["BASEL_2023_VS_2026_DELTA_COMPUTED",dir,"BASEL_2026_REPROPOSAL_RULE_STATUS_PROPOSED"]+(if u then ["BASEL_DELTA_UNRECOGNIZED_ASSET_CLASS_DEFAULTED"] else [])); }
method TwinComputeFull(rows:SourceRows,bi:J) returns (o:O)
{
  o := TwinCompute(rows,bi);
}
method AssertSpec(rows:SourceRows,bi:J)
{
  hide *;
  reveal ClassRank, Decode, Prop, Trim;
  var o := TwinCompute(rows, bi);
  assert (var x:=Decode(rows); var b:=DefaultNum(bi,0.0); (o.Outside? <==> (exists i | 0<=i<|x| :: x[i].name in Inherited)));
  assert (var x:=Decode(rows); var b:=DefaultNum(bi,0.0); (o.Result? ==> (var m:=Merge(x,0,map[],[],Pair(0.0,0.0),false); Numeric(b,Credit(x,0),o) && o.unknown==AnyUnknown(x,0) && |o.classes|==|m.1| && (forall i | 0<=i<|m.1| :: o.classes[i]==m.0[m.1[i].name]))));
  assert (var x:=Decode(rows); var b:=DefaultNum(bi,0.0); (o.Result? ==> o.status=="proposed" && o.version==Version && o.source==Source && o.erba=="compute_rwa_erba_2026" && o.opTool=="compute_oprisk_sma_2026" && o.disambiguation==Disambiguation));
  assert o.Result? && !bi.n.Finite? ==> o.bi==0.0;
  assert rows.kind=="array" ==> (forall i | 0<=i<|rows.rows| :: !Prop(rows.rows[i],"amount").n.Finite? ==> Decode(rows)[i].amount==0.0);
  assert rows.kind=="array" ==> (forall i | 0<=i<|rows.rows| :: (var v:=Prop(rows.rows[i],"asset_class"); Decode(rows)[i].name==(if v.kind=="string" then Trim(v.s) else "")));
  assert rows.kind=="array" ==> (forall i | 0<=i<|rows.rows| :: Decode(rows)[i].rank==ClassRank(Decode(rows)[i].name));
}
