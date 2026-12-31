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
datatype Sel = Old(printed:string) | New(printed:string,isString:bool) | Fallback | Inherited
datatype E = E(idJson:string,category:string,amount:real,ltv:real,ig:bool,listed:bool,commitType:string,commitDisplay:string)
datatype Slot = Row(idJson:string,category:string,amt:real,credit:real,weight:real,sme:real,effective:real,basis:string,rwa:real)
datatype O = Outside | DomainThrow | Done(setJson:string,labelText:string,ruleStatus:string,rows:seq<Slot>,total:real,rwa:real,avg:real,count:nat,version:string,source:string,note:string,flags:seq<string>)
const Ver:="BASEL-ART355-FR-TRANSCRIPTION-2026-12-07-V2"
const Source:="2023: 88 FR 64028 -- Table 2 (RRE not cash-flow dependent) p 64048; retail 55/85/110 p 64052; IG corporate 65 with publicly-traded gate pp 64053-64054; CCF 40 flat and UCC 10 p 64056; CCF list (note issuance 50, guarantees 100) p 64193. 2026: 91 FR 14952 -- Table 2 p 14971; retail 45/75/100 p 14974; IG corporate 65 on internal ratings pp 14974-14975; no external-ratings table, fn 119 p 14975; CCF 40 flat, UCC 10, note issuance 50 pp 14978. https://www.govinfo.gov/link/fr/88/64028 and https://www.govinfo.gov/link/fr/91/14952. Both texts are proposals: verify against the final rule."
const Note:="compute_rwa_erba_2026 computes per-exposure standardized/ERBA risk weights and aggregate RWA under a chosen Basel Endgame rule_set (2023 original NPR or 2026 reproposal). It does NOT run scenario replay (see sim-03-basel-rwa-scenario-modeler) and does NOT compare rule sets in one call (see compare_basel_2023_vs_2026, BT-3) -- run twice with different rule_set values for a delta."
const Label23:="Basel III Endgame -- original 2023 US NPR"
const Label26:="Basel III Endgame -- 2026 reproposal (BCBS/US NPR, comments closed 2026-06-18)"
function Pos(x:real):real { if x<0.0 then 0.0 else x }
function Rre(x:real,orig:bool):real {
  if x<=50.0 then (if orig then 40.0 else 20.0) else if x<=60.0 then (if orig then 45.0 else 25.0) else
  if x<=80.0 then (if orig then 50.0 else 30.0) else if x<=90.0 then (if orig then 60.0 else 40.0) else
  if x<=100.0 then (if orig then 70.0 else 50.0) else if orig then 90.0 else 70.0
}
function Ccf(x:string):real { if x=="under_1y" || x=="over_1y" then 0.4 else if x=="note_issuance_uw" then 0.5 else if x=="unconditionally_cancellable" then 0.1 else 1.0 }
predicate IsIg(x:E,orig:bool) { x.ig && (!orig || x.listed) }
function CorpBasis(x:E,orig:bool):string { if IsIg(x,orig) then "scra_investment_grade_unrated" else "scra_unrated" }
function Calc(x:E,orig:bool):Slot {
  var a:=Pos(x.amount); var w:=if IsIg(x,orig) then 65.0 else 100.0;
  var (rw,b,ea):=match x.category
  case "residential_re" => (Rre(Pos(x.ltv),orig),"residential_re_ltv_band",a)
  case "retail_qrre_transactor" => (if orig then 55.0 else 45.0,"qrre_transactor",a)
  case "retail_qrre_revolver" => (if orig then 85.0 else 75.0,"qrre_revolver",a)
  case "retail_other" => (if orig then 110.0 else 100.0,"other_retail",a)
  case "off_balance" => (w,"off_balance_ccf_"+x.commitDisplay+"_then_"+CorpBasis(x,orig),a*Ccf(x.commitType))
  case _ => (w,CorpBasis(x,orig),a);
  Row(x.idJson,x.category,a,ea,rw,1.0,rw,b,ea*rw/100.0)
}
predicate RR(x:E,k:bool,o:Slot) {
  && o.idJson==x.idJson && o.category==x.category && o.amt==(if x.amount<0.0 then 0.0 else x.amount) && o.sme==1.0
  && o.credit==(if x.category!="off_balance" then o.amt else if x.commitType=="under_1y" || x.commitType=="over_1y" then 0.4*o.amt else if x.commitType=="note_issuance_uw" then 0.5*o.amt else if x.commitType=="unconditionally_cancellable" then 0.1*o.amt else o.amt)
  && o.effective==o.weight && o.rwa==o.credit*o.effective/100.0
  && (x.category=="residential_re" ==> o.basis=="residential_re_ltv_band" && o.weight==(if x.ltv<=50.0 then (if k then 40.0 else 20.0) else if x.ltv<=60.0 then (if k then 45.0 else 25.0) else if x.ltv<=80.0 then (if k then 50.0 else 30.0) else if x.ltv<=90.0 then (if k then 60.0 else 40.0) else if x.ltv<=100.0 then (if k then 70.0 else 50.0) else if k then 90.0 else 70.0))
  && (x.category=="retail_qrre_transactor" ==> o.weight==(if k then 55.0 else 45.0) && o.basis=="qrre_transactor")
  && (x.category=="retail_qrre_revolver" ==> o.weight==(if k then 85.0 else 75.0) && o.basis=="qrre_revolver")
  && (x.category=="retail_other" ==> o.weight==(if k then 110.0 else 100.0) && o.basis=="other_retail")
  && (x.category !in {"residential_re","retail_qrre_transactor","retail_qrre_revolver","retail_other"} ==> o.weight==(if x.ig && (!k || x.listed) then 65.0 else 100.0) && o.basis==(if x.category=="off_balance" then "off_balance_ccf_"+x.commitDisplay+"_then_" else "")+(if x.ig&&(!k||x.listed) then "scra_investment_grade_unrated" else "scra_unrated"))
}
function Rows(xs:seq<E>,k:bool):seq<Slot>
  ensures |Rows(xs,k)|==|xs|
  ensures forall i|0<=i<|xs|::RR(xs[i],k,Rows(xs,k)[i])
{
  forall i|0<=i<|xs| ensures RR(xs[i],k,Calc(xs[i],k)) {}
  seq(|xs|,i requires 0<=i<|xs|=>Calc(xs[i],k))
}
function Total(xs:seq<Slot>,i:nat,r:bool):real requires i<=|xs| decreases |xs|-i {
  if i==|xs| then 0.0 else (if r then xs[i].rwa else xs[i].amt)+Total(xs,i+1,r)
}
predicate Rule(s:Sel,x:seq<E>,o:O) {
  && (o.Outside? <==> s.Inherited?)
  && (o.Done? ==> |o.rows|==|x| && o.count==|x| && (forall i | 0<=i<|x| :: RR(x[i],s.Old?,o.rows[i])))
  && (o.Done? ==> o.rwa==Total(o.rows,0,true) && o.total==Total(o.rows,0,false) && o.avg==(if o.total>0.0 then o.rwa/o.total*100.0 else 0.0))
  && (o.Done? ==> o.setJson==(if s.Old? || s.New? then s.printed else "\"2026\"") && o.labelText==(if s.Old? then Label23 else Label26) && o.ruleStatus=="proposed" && o.version==Ver && o.source==Source && o.note==Note)
  && (o.Done? ==> o.flags==["RULE_STATUS_PROPOSED_NOT_FINAL"]+(if s.Fallback? || (s.New? && s.isString) then ["BASEL_2026_REPROPOSAL_NOT_YET_FINAL"] else []))
}
const Proto: set<string> := {"constructor","__defineGetter__","__defineSetter__","hasOwnProperty","__lookupGetter__","__lookupSetter__","isPrototypeOf","propertyIsEnumerable","toString","valueOf","__proto__","toLocaleString"}
function Select(key:string,j:string,strict:bool):Sel {
  if key in Proto then Inherited else if key=="2023" then Old(j) else if key=="2026" then New(j,strict) else Fallback
}
function ComputeSelected(s:Sel,x:seq<E>):O ensures Rule(s,x,ComputeSelected(s,x)) {
  if s.Inherited? then Outside else
  var rows:=Rows(x,s.Old?); var total:=Total(rows,0,false); var rwa:=Total(rows,0,true);
  Done(if s.Old? || s.New? then s.printed else "\"2026\"",if s.Old? then Label23 else Label26,"proposed",rows,total,rwa,
    if total>0.0 then rwa/total*100.0 else 0.0,|rows|,Ver,Source,Note,
    ["RULE_STATUS_PROPOSED_NOT_FINAL"]+(if s.Fallback? || (s.New? && s.isString) then ["BASEL_2026_REPROPOSAL_NOT_YET_FINAL"] else []))
}
lemma ExactBandBoundary() ensures Rre(60.0,true)==45.0 && Rre(60.0,false)==25.0 {}
lemma UngatedIn2026() ensures CorpBasis(E("null","corporate",1.0,0.0,true,false,"",""),false)=="scra_investment_grade_unrated" {}
datatype V = V(atom:J, json:string)
datatype SourceRow = SourceRow(kind:string, fields:map<string,V>)
datatype SourceRows = SourceRows(kind:string, rows:seq<SourceRow>)
const MissingV := V(MissingJ,"null")
function Prop(x:SourceRow,k:string):V { if k in x.fields then x.fields[k] else MissingV }
function True(v:J):bool { v.kind=="boolean" && v.truth }
function DecodeRow(x:SourceRow):E {
  var c:=Prop(x,"category").atom;
  var k:=if c.kind=="string" then c.s else "corporate";
  var t:=Prop(x,"commitment_type").atom;
  E(Prop(x,"id").json,k,DefaultNum(Prop(x,"exposure_amount").atom,0.0),
    if k=="residential_re" then DefaultNum(Prop(x,"ltv").atom,100.0) else 100.0,
    True(Prop(x,"investment_grade_unrated").atom),True(Prop(x,"publicly_traded").atom),
    if t.kind=="string" then t.s else "",if t.truth then t.s else "direct_credit_substitute")
}
function Decode(xs:SourceRows):seq<E> {
  if xs.kind=="array" then seq(|xs.rows|,i requires 0<=i<|xs.rows| => DecodeRow(xs.rows[i])) else []
}
function SelOf(k:V):Sel { Select(k.atom.s,k.json,k.atom.kind=="string" && k.atom.s=="2026") }
function HasNull(s:seq<SourceRow>,i:nat):bool requires i<=|s| decreases |s|-i {
  if i==|s| then false else if s[i].kind=="null" then true else HasNull(s,i+1)
}
predicate NullRow(xs:SourceRows) { xs.kind=="array" && HasNull(xs.rows,0) }
method {:isolate_assertions} TwinCompute(k:V,xs:SourceRows) returns (o:O)
  ensures (o.Outside? <==> SelOf(k).Inherited?)
  ensures (o.DomainThrow? <==> !SelOf(k).Inherited? && NullRow(xs))
  ensures (var x:=Decode(xs); var s:=SelOf(k); (o.Done? ==> |o.rows|==|x| && o.count==|x| && (forall i | 0<=i<|x| :: RR(x[i],s.Old?,o.rows[i]))))
  ensures (var x:=Decode(xs); var s:=SelOf(k); (o.Done? ==> o.rwa==Total(o.rows,0,true) && o.total==Total(o.rows,0,false) && o.avg==(if o.total>0.0 then o.rwa/o.total*100.0 else 0.0)))
  ensures (var x:=Decode(xs); var s:=SelOf(k); (o.Done? ==> o.setJson==(if s.Old? || s.New? then s.printed else "\"2026\"") && o.labelText==(if s.Old? then Label23 else Label26) && o.ruleStatus=="proposed" && o.version==Ver && o.source==Source && o.note==Note))
  ensures xs.kind=="array" ==> (forall i | 0<=i<|xs.rows| :: (var c:=Prop(xs.rows[i],"category").atom; Decode(xs)[i].category==(if c.kind=="string" then c.s else "corporate")))
  ensures xs.kind=="array" ==> (forall i | 0<=i<|xs.rows| :: !Prop(xs.rows[i],"exposure_amount").atom.n.Finite? ==> Decode(xs)[i].amount==0.0)
  ensures xs.kind=="array" ==> (forall i | 0<=i<|xs.rows| :: !Prop(xs.rows[i],"ltv").atom.n.Finite? ==> Decode(xs)[i].ltv==100.0)
  ensures xs.kind=="array" ==> (forall i | 0<=i<|xs.rows| :: !Prop(xs.rows[i],"commitment_type").atom.truth ==> Decode(xs)[i].commitDisplay=="direct_credit_substitute")
{ var sel:=SelOf(k); if sel.Inherited? { o:=Outside; } else if NullRow(xs) { o:=DomainThrow; } else { o:=ComputeSelected(sel,Decode(xs)); } }
method TwinComputeFull(k:V,xs:SourceRows) returns (o:O)
  ensures (o.Outside? <==> SelOf(k).Inherited?)
  ensures (o.DomainThrow? <==> !SelOf(k).Inherited? && NullRow(xs))
  ensures (var x:=Decode(xs); var s:=SelOf(k); (o.Done? ==> |o.rows|==|x| && o.count==|x| && (forall i | 0<=i<|x| :: RR(x[i],s.Old?,o.rows[i]))))
  ensures (var x:=Decode(xs); var s:=SelOf(k); (o.Done? ==> o.rwa==Total(o.rows,0,true) && o.total==Total(o.rows,0,false) && o.avg==(if o.total>0.0 then o.rwa/o.total*100.0 else 0.0)))
  ensures (var x:=Decode(xs); var s:=SelOf(k); (o.Done? ==> o.setJson==(if s.Old? || s.New? then s.printed else "\"2026\"") && o.labelText==(if s.Old? then Label23 else Label26) && o.ruleStatus=="proposed" && o.version==Ver && o.source==Source && o.note==Note))
  ensures xs.kind=="array" ==> (forall i | 0<=i<|xs.rows| :: (var c:=Prop(xs.rows[i],"category").atom; Decode(xs)[i].category==(if c.kind=="string" then c.s else "corporate")))
  ensures xs.kind=="array" ==> (forall i | 0<=i<|xs.rows| :: !Prop(xs.rows[i],"exposure_amount").atom.n.Finite? ==> Decode(xs)[i].amount==0.0)
  ensures xs.kind=="array" ==> (forall i | 0<=i<|xs.rows| :: !Prop(xs.rows[i],"ltv").atom.n.Finite? ==> Decode(xs)[i].ltv==100.0)
  ensures xs.kind=="array" ==> (forall i | 0<=i<|xs.rows| :: !Prop(xs.rows[i],"commitment_type").atom.truth ==> Decode(xs)[i].commitDisplay=="direct_credit_substitute")
{
  o := TwinCompute(k,xs);
}
method AssertSpec(k:V,xs:SourceRows) returns (o:O)
{
  o := TwinCompute(k,xs);
  assert (o.Outside? <==> SelOf(k).Inherited?);
  assert (o.DomainThrow? <==> !SelOf(k).Inherited? && NullRow(xs));
  assert (var x:=Decode(xs); var s:=SelOf(k); (o.Done? ==> |o.rows|==|x| && o.count==|x| && (forall i | 0<=i<|x| :: RR(x[i],s.Old?,o.rows[i]))));
  assert (var x:=Decode(xs); var s:=SelOf(k); (o.Done? ==> o.rwa==Total(o.rows,0,true) && o.total==Total(o.rows,0,false) && o.avg==(if o.total>0.0 then o.rwa/o.total*100.0 else 0.0)));
  assert (var x:=Decode(xs); var s:=SelOf(k); (o.Done? ==> o.setJson==(if s.Old? || s.New? then s.printed else "\"2026\"") && o.labelText==(if s.Old? then Label23 else Label26) && o.ruleStatus=="proposed" && o.version==Ver && o.source==Source && o.note==Note));
  assert xs.kind=="array" ==> (forall i | 0<=i<|xs.rows| :: (var c:=Prop(xs.rows[i],"category").atom; Decode(xs)[i].category==(if c.kind=="string" then c.s else "corporate")));
  assert xs.kind=="array" ==> (forall i | 0<=i<|xs.rows| :: !Prop(xs.rows[i],"exposure_amount").atom.n.Finite? ==> Decode(xs)[i].amount==0.0);
  assert xs.kind=="array" ==> (forall i | 0<=i<|xs.rows| :: !Prop(xs.rows[i],"ltv").atom.n.Finite? ==> Decode(xs)[i].ltv==100.0);
  assert xs.kind=="array" ==> (forall i | 0<=i<|xs.rows| :: !Prop(xs.rows[i],"commitment_type").atom.truth ==> Decode(xs)[i].commitDisplay=="direct_credit_substitute");
}
