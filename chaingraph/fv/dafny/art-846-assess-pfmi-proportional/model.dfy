datatype J = U | Z | B(b: bool) | N(token: string, display: string) | S(s: string, quoted: string)
              | A(a: seq<J>) | O(keys: seq<string>, quotes: seq<string>, values: seq<J>)
datatype Opt = None | Some(value: string)
datatype Why = OK | Role | Linked | Missing | Tier | System | Shape | Id | Rating | Date | Duplicate
datatype Issue = Issue(why: Why, at: nat)
datatype Gap = Gap(gid: string, rating: string, severity: string, reason: string)
datatype Plan = Plan(pid: string, severity: string, date: string, action: string)
datatype Diagnostic = Diagnostic(code: string, detail: string)
datatype Output = Refusal(error: string, diagnostics: seq<Diagnostic>, detail: string,
    scope: seq<string>, rated: nat, gaps: seq<Gap>, plans: seq<Plan>, summary: map<string,nat>, coverage: real, note: string)
  | Score(role: string, tier: Opt, system: Opt, linked: bool,
    scope: seq<string>, rated: nat, gaps: seq<Gap>, plans: seq<Plan>, summary: map<string,nat>, coverage: real, note: string, cite: string)

function Text(v:J):string { if v.S? then v.s else if v.U? then "undefined" else if v.Z? then "null" else "" }
function Is(v:J,s:string):bool { v.S? && v.s==s }
function Tag(v:J):string {
  if v.U? then "undefined" else if v.Z? then "null" else if v.B? then "boolean"
  else if v.N? then "number" else if v.S? then "string" else "object"
}
function Index(keys:seq<string>, k:string):nat {
  if |keys|==0 || keys[0]==k then 0 else 1+Index(keys[1..],k)
}
function At(j:J,k:string):J {
  if !j.O? || k !in j.keys then U else
  var i := Index(j.keys,k); if i<|j.values| then j.values[i] else U
}
function Rows(j:J):seq<J> { if j.A? then j.a else [] }
function Join(x:seq<string>):string {
  if |x|==0 then "" else if |x|==1 then x[0] else x[0]+","+Join(x[1..])
}
function Show(j:J):string decreases j {
  match j
  case U => "null"
  case Z => "null"
  case B(b) => if b then "true" else "false"
  case N(n,_) => n
  case S(_,q) => q
  case A(a) => "["+Join(seq(|a|, i requires 0<=i<|a| => Show(a[i])))+"]"
  case O(keys,quotes,values) => "{"+Join(Nonempty(seq(|values|, i requires 0<=i<|values| =>
    if values[i].U? || i>=|quotes| then "" else quotes[i]+":"+Show(values[i]))))+"}"
}
function Nonempty(x:seq<string>):seq<string> {
  if |x|==0 then [] else (if x[0]=="" then [] else [x[0]])+Nonempty(x[1..])
}
function Dec(i:nat):string {
  if i<10 then [(('0' as int)+i) as char] else Dec(i/10)+[(('0' as int)+i%10) as char]
}
function D(s:string,i:nat):nat requires i<|s| { if '0'<=s[i]<='9' then (s[i] as int)-('0' as int) else 0 }
function Year(s:string):nat requires |s|==10 { 1000*D(s,0)+100*D(s,1)+10*D(s,2)+D(s,3) }
function Month(s:string):nat requires |s|==10 { 10*D(s,5)+D(s,6) }
function Day(s:string):nat requires |s|==10 { 10*D(s,8)+D(s,9) }
function Days(y:nat,m:nat):nat {
  if m==2 then (if y%400==0 || (y%4==0 && y%100!=0) then 29 else 28)
  else if m in {4,6,9,11} then 30 else 31
}
function ShapeDate(s:string):bool {
  |s|==10 && s[4]=='-' && s[7]=='-' && '0'<=s[0]<='9' && '0'<=s[1]<='9'
  && '0'<=s[2]<='9' && '0'<=s[3]<='9' && '0'<=s[5]<='9' && '0'<=s[6]<='9'
  && '0'<=s[8]<='9' && '0'<=s[9]<='9'
}
function Calendar(v:J):bool {
  v.S? && ShapeDate(v.s) && Year(v.s)>0 && 1<=Month(v.s)<=12
    && 1<=Day(v.s)<=Days(Year(v.s),Month(v.s))
}
function Tiers():seq<string> { ["systemic","prominent","small"] }
function Systems():seq<string> { ["payment_system","fast_payment_system","rtgs"] }
function Ratings():seq<string> { ["observed","broadly_observed","partly_observed","not_observed","not_applicable"] }
function OperatorIds():seq<string> { ["p01","p02","p03","p04","p05","p07","p08","p09","p13","p15","p16","p17","p18","p19","p20","p21","p22","p23"] }
function Authorities():seq<string> { ["ra","rb","rc","rd","re"] }
function ModuleIds():seq<string> { ["fps_legal_setup","fps_ownership","fps_governance_bodies","fps_conduct_of_operations","fps_risk_management"] }
function Required(tier:string,id:string):bool {
  id in Authorities() || id in {"p01","p02","p08","p17","p23"}
    || (tier=="systemic" && id in {"p04","p07","p09","p15"})
    || (tier=="prominent" && id in {"p13","p18"})
}
function Scope(role:string,ln:bool):seq<string> {
  if role=="authority" then Authorities() else OperatorIds()+(if ln then ModuleIds() else [])
}
function RowIssue(x:J, ids:seq<string>, seen:set<string>):Why
  ensures RowIssue(x,ids,seen)==(if !x.O? then Shape
    else if !At(x,"id").S? || Text(At(x,"id")) !in ids then Id
    else if !At(x,"rating").S? || Text(At(x,"rating")) !in Ratings() then Rating
    else if !At(x,"target_date").U? && !Calendar(At(x,"target_date")) then Date
    else if Text(At(x,"id")) in seen then Duplicate else OK)
{
  if !x.O? then Shape
  else if !At(x,"id").S? || Text(At(x,"id")) !in ids then Id
  else if !At(x,"rating").S? || Text(At(x,"rating")) !in Ratings() then Rating
  else if !At(x,"target_date").U? && !Calendar(At(x,"target_date")) then Date
  else if Text(At(x,"id")) in seen then Duplicate else OK
}
function First(xs:seq<J>, ids:seq<string>, seen:set<string>, offset:nat):Issue {
  if |xs|==0 then Issue(OK,offset)
  else var w := RowIssue(xs[0],ids,seen);
    if w!=OK then Issue(w,offset)
    else First(xs[1..],ids,seen+{Text(At(xs[0],"id"))},offset+1)
}
function RoleOf(p:J):string { Text(At(p,"role")) }
function TierOf(p:J):string { Text(At(p,"tier")) }
function SystemOf(p:J):string { Text(At(p,"system_type")) }
function LinkedOf(p:J):bool { At(p,"linked_system")==B(true) }
function Preliminary(p:J):Why
  ensures Preliminary(p)==(if !Is(At(p,"role"),"operator") && !Is(At(p,"role"),"authority") then Role
    else if !At(p,"linked_system").U? && !At(p,"linked_system").B? then Linked
    else if |Rows(At(p,"ratings"))|==0 then Missing
    else if Is(At(p,"role"),"operator") && (!At(p,"tier").S? || Text(At(p,"tier")) !in Tiers()) then Tier
    else if Is(At(p,"role"),"operator") && (!At(p,"system_type").S? || Text(At(p,"system_type")) !in Systems()) then System else OK)
{
  if !At(p,"role").S? || RoleOf(p) !in ["operator","authority"] then Role
  else if !At(p,"linked_system").U? && !At(p,"linked_system").B? then Linked
  else if |Rows(At(p,"ratings"))|==0 then Missing
  else if RoleOf(p)=="operator" && (!At(p,"tier").S? || TierOf(p) !in Tiers()) then Tier
  else if RoleOf(p)=="operator" && (!At(p,"system_type").S? || SystemOf(p) !in Systems()) then System else OK
}
function Check(p:J):Issue {
  if Preliminary(p)!=OK then Issue(Preliminary(p),0)
  else First(Rows(At(p,"ratings")),Scope(RoleOf(p),LinkedOf(p)),{},0)
}
function ErrorCode(w:Why):string {
  match w
  case OK => ""
  case Role => "ROLE_INVALID"
  case Linked => "LINKED_SYSTEM_INVALID"
  case Missing => "RATINGS_MISSING"
  case Tier => "TIER_INVALID"
  case System => "SYSTEM_TYPE_INVALID"
  case Shape => "RATING_ENTRY_MALFORMED"
  case Id => "RATING_ID_UNKNOWN"
  case Rating => "RATING_INVALID"
  case Date => "TARGET_DATE_INVALID"
  case Duplicate => "RATING_DUPLICATE"
}
function Lower(s:string):string { seq(|s|, i requires 0<=i<|s| => if 'A'<=s[i]<='Z' then ((s[i] as int)+32) as char else s[i]) }
function Detail(p:J,w:Issue):string {
  var i := w.at;
  var xs := Rows(At(p,"ratings"));
  var e := if i<|xs| then xs[i] else U;
  var head := "ratings["+Dec(i)+"]";
  match w.why
  case OK => ""
  case Role => "role must be \"operator\" or \"authority\"; got "+Show(At(p,"role"))+"."
  case Linked => "linked_system must be a boolean when present (true or false), got "+Tag(At(p,"linked_system"))+"; never coerced."
  case Missing => "ratings must be a non-empty array of { id, rating } entries; got "+Show(At(p,"ratings"))+"."
  case Tier => "tier must be one of [\"systemic\",\"prominent\",\"small\"]; got "+Show(At(p,"tier"))+"."
  case System => "system_type must be one of [\"payment_system\",\"fast_payment_system\",\"rtgs\"]; got "+Show(At(p,"system_type"))+"."
  case Shape => head+" must be an object { id, rating }; got "+Show(e)+"."
  case Id => head+".id "+Show(At(e,"id"))+" is not an id in scope for role "+RoleOf(p)
    +(if RoleOf(p)=="operator" then " at tier "+TierOf(p)+" and system_type "+SystemOf(p) else "")
    +"; every rating id must name a principle, responsibility or module item in the declared scope."
  case Rating => head+".rating must be one of [\"observed\",\"broadly_observed\",\"partly_observed\",\"not_observed\",\"not_applicable\"] (assessment methodology s3.18/s3.21); got "+Show(At(e,"rating"))+"."
  case Date => head+".target_date must be a YYYY-MM-DD date string; got "+Show(At(e,"target_date"))+"."
  case Duplicate => head+" repeats id "+Text(At(e,"id"))+"; each id may be rated at most once."
}
function Titles():map<string,string> { map[
  "p01" := "Legal basis", "p02" := "Governance",
  "p03" := "Framework for the comprehensive management of risks", "p04" := "Credit risk",
  "p05" := "Collateral", "p06" := "Margin",
  "p07" := "Liquidity risk", "p08" := "Settlement finality",
  "p09" := "Money settlements", "p10" := "Physical deliveries",
  "p11" := "Central securities depositories", "p12" := "Exchange-of-value settlement systems",
  "p13" := "Participant-default rules and procedures", "p14" := "Segregation and portability",
  "p15" := "General business risk", "p16" := "Custody and investment risks",
  "p17" := "Operational risk", "p18" := "Access and participation requirements",
  "p19" := "Tiered participation arrangements", "p20" := "FMI links",
  "p21" := "Efficiency and effectiveness", "p22" := "Communication procedures and standards",
  "p23" := "Disclosure of rules, key procedures, and market data", "p24" := "Disclosure of market data by trade repositories",
  "ra" := "Regulation, supervision, and oversight of FMIs", "rb" := "Regulatory, supervisory, and oversight powers and resources",
  "rc" := "Disclosure of policies with respect to FMIs", "rd" := "Application of the principles for FMIs",
  "re" := "Cooperation with other authorities"
] }
function ModuleSections():map<string,string> { map["fps_legal_setup" := "s4.2.1", "fps_ownership" := "s4.2.2", "fps_governance_bodies" := "s4.3.1", "fps_conduct_of_operations" := "s4.3.2", "fps_risk_management" := "s4.3.3"] }
function CellCite(id:string):string {
  if id in ModuleSections() then "CPMI, Linking fast payment systems across borders: governance and oversight, final report (Oct 2024) "
    +ModuleSections()[id]+"; module inclusion is this tool’s illustrative design"
  else if id in Titles() && |id|==2 then "PFMI Responsibility "+[((id[1] as int)-32) as char]+" ("+Titles()[id]
    +", Apr 2012 overview, report p. 4); responsibilities are not tiered; rating per assessment methodology s4.0 Step 4"
  else if id in Titles() && |id|==3 then
    var n := 10*D(id,1)+D(id,2);
    "PFMI Principle "+Dec(n)+" ("+Titles()[id]+", Apr 2012 overview, report p. "+(if n<=4 then "1" else if n<=14 then "2" else if n<=22 then "3" else "4")
    +"); applicability scoping per assessment methodology s3.21; tier cell is this tool’s illustrative proportional design, not a CPMI-IOSCO classification (PFMI-PIN-2026-10-29)"
  else ""
}
function AsString(j:J):string decreases j {
  match j
  case O(_,_,_) => "[object Object]"
  case A(a) => Join(seq(|a|, i requires 0<=i<|a| => if a[i].Z? || a[i].U? then "" else AsString(a[i])))
  case S(s,_) => s
  case U => "undefined"
  case N(_,d) => d
  case Z => "null"
  case B(b) => if b then "true" else "false"
}
function ToRating(j:J):string { var r := At(j,"rating"); if r.S? then r.s else "unrated" }
function Find(xs:seq<J>,id:string):J {
  if |xs|==0 then U else if Is(At(xs[0],"id"),id) then xs[0] else Find(xs[1..],id)
}
function RatingAt(xs:seq<J>,id:string):string { ToRating(Find(xs,id)) }
function Severity(r:string,req:bool):nat {
  if r=="not_applicable" && req then 0 else if r=="not_observed" then 1
  else if r=="partly_observed" then 2 else if r=="broadly_observed" then 3 else 4
}
function SeverityName(s:nat):string {
  if s==0 then "violation" else if s==1 then "critical" else if s==2 then "high" else if s==3 then "moderate" else ""
}
function Reason(s:nat,p:J,id:string):string {
  (if s==0 then "Rated not_applicable but the tier map marks this "+(if |id|==3 && id[0]=='p' then "principle" else "module item")
      +" required at tier "+AsString(At(p,"tier"))+" for "+AsString(At(p,"system_type"))+"; source: "
   else if s==1 then "Not observed: one or more serious issues of concern warranting immediate action; highest priority (assessment methodology s3.18). Source: "
   else if s==2 then "Partly observed: one or more issues of concern that could become serious if not addressed promptly; high priority (assessment methodology s3.18). Source: "
   else "Broadly observed: one or more issues of concern that the entity should address and follow up on in a defined timeline (assessment methodology s3.18). Source: ") + CellCite(id)
}
const Action := "Remediate to at least broadly_observed per the action-plan duty of assessment methodology s3.23-s3.26."
const Note := "The proportional tiers (systemic, prominent, small) are this tool’s illustrative design for adapting the principles to system size and criticality; they are NOT a CPMI-IOSCO classification, and national authorities may adapt the principles per the assessment methodology."
const MapCite := "chaingraph/kernels/fixtures/art-846-assess-pfmi-proportional.tier-map.json (data beside the kernel; source cite per cell)"
function Lex(a:string,b:string):bool {
  if |a|==0 then |b|>0 else if |b|==0 then false else a[0]<b[0] || (a[0]==b[0] && Lex(a[1..],b[1..]))
}
function Before(a:(string,nat,string),b:(string,nat,string)):bool {
  Lex(a.0,b.0) || (a.0==b.0 && (a.1<b.1 || (a.1==b.1 && Lex(a.2,b.2))))
}
type Key = (string,nat,string)
// A nondecreasing sequence in date, severity, then ID order.
predicate RowsOrdered(xs:seq<Key>) {
  |xs|<2 || (!Before(xs[1],xs[0]) && RowsOrdered(xs[1..]))
}
lemma LexAsymmetric(a:string,b:string)
  requires Lex(a,b)
  ensures !Lex(b,a)
  decreases |a|
{
  if |a|>0 && |b|>0 && a[0]==b[0] { LexAsymmetric(a[1..],b[1..]); }
}
lemma BeforeAsymmetric(a:Key,b:Key)
  requires Before(a,b)
  ensures !Before(b,a)
{
  if Lex(a.0,b.0) { LexAsymmetric(a.0,b.0); }
  else if a.0==b.0 && a.1==b.1 { LexAsymmetric(a.2,b.2); }
}
function {:opaque} Insert(x:Key,ys:seq<Key>):seq<Key>
  requires RowsOrdered(ys)
  ensures RowsOrdered(Insert(x,ys))
  ensures multiset(Insert(x,ys))==multiset(ys)+multiset{x}
  ensures |Insert(x,ys)|>0 && Insert(x,ys)[0]==(if |ys|==0 || Before(x,ys[0]) then x else ys[0])
{
  if |ys|==0 then [x]
  else if Before(x,ys[0]) then
    BeforeAsymmetric(x,ys[0]);
    assert ([x]+ys)[1..]==ys;
    [x]+ys
  else
    assert ys==[ys[0]]+ys[1..];
    var tail := Insert(x,ys[1..]);
    assert !Before(tail[0],ys[0]);
    [ys[0]]+tail
}
function {:opaque} Sort(xs:seq<Key>):seq<Key>
  ensures RowsOrdered(Sort(xs))
  ensures multiset(Sort(xs))==multiset(xs)
{
  if |xs|==0 then [] else assert xs==[xs[0]]+xs[1..]; Insert(xs[0],Sort(xs[1..]))
}
predicate KeyShape(keys:seq<Key>, dated:bool) {
  forall k | k in keys :: k.1<4 && (dated || k.0=="")
}
function SelectKeys(ids:seq<string>,xs:seq<J>,tier:string, dated:bool):seq<Key>
  ensures KeyShape(SelectKeys(ids,xs,tier,dated),dated)
{
  if |ids|==0 then [] else
    var id := ids[0];
    var s := Severity(RatingAt(xs,id), Required(tier,id));
    var date := At(Find(xs,id),"target_date");
    (if s<4 && (!dated || date.S?) then [(if dated then Text(date) else "",s,id)] else [])
      + SelectKeys(ids[1..],xs,tier,dated)
}
function Count(ids:seq<string>,xs:seq<J>, wanted:set<string>):nat {
  if |ids|==0 then 0 else (if RatingAt(xs,ids[0]) in wanted then 1 else 0)+Count(ids[1..],xs,wanted)
}
const Rated := {"observed","broadly_observed","partly_observed","not_observed"}
const SummaryKeys := {"observed","broadly_observed","partly_observed","not_observed","not_applicable","unrated"}
function Percent(n:nat,m:nat):real { if m==0 then 0.0 else (((2000*n+m)/(2*m)) as real) / 10.0 }
function RatingSummary(ids:seq<string>,xs:seq<J>):map<string,nat> {
  map r | r in SummaryKeys :: Count(ids,xs,{r})
}
function {:opaque} Summary(ids:seq<string>,xs:seq<J>):map<string,nat>
  ensures Summary(ids,xs)==RatingSummary(ids,xs)
{
  RatingSummary(ids,xs)
}
function ToGaps(keys:seq<(string,nat,string)>,p:J,xs:seq<J>):seq<Gap> {
  seq(|keys|, i requires 0<=i<|keys| => var k := keys[i];
    Gap(k.2,RatingAt(xs,k.2),SeverityName(k.1),Reason(k.1,p,k.2)))
}
function ToPlans(keys:seq<(string,nat,string)>):seq<Plan> {
  seq(|keys|, i requires 0<=i<|keys| => var k := keys[i]; Plan(k.2,SeverityName(k.1),k.0,Action))
}
function RawRows(p:J):seq<J> { Rows(At(p,"ratings")) }
function InputScope(p:J):seq<string> { Scope(RoleOf(p),LinkedOf(p)) }
function GapKeys(p:J):seq<(string,nat,string)> {
  Sort(SelectKeys(InputScope(p),RawRows(p),TierOf(p),false))
}
function PlanKeys(p:J):seq<(string,nat,string)> {
  Sort(SelectKeys(InputScope(p),RawRows(p),TierOf(p),true))
}
function SeverityRank(name:string):nat {
  if name=="violation" then 0 else if name=="critical" then 1
  else if name=="high" then 2 else if name=="moderate" then 3 else 4
}
function GapOutputKeys(rows:seq<Gap>):seq<Key> {
  seq(|rows|, i requires 0<=i<|rows| => ("",SeverityRank(rows[i].severity),rows[i].gid))
}
function PlanOutputKeys(rows:seq<Plan>):seq<Key> {
  seq(|rows|, i requires 0<=i<|rows| => (rows[i].date,SeverityRank(rows[i].severity),rows[i].pid))
}
lemma GapProjection(keys:seq<Key>,p:J,xs:seq<J>)
  requires KeyShape(keys,false)
  ensures GapOutputKeys(ToGaps(keys,p,xs))==keys
{
  var rows:=ToGaps(keys,p,xs);
  var got:=GapOutputKeys(rows);
  assert |got|==|keys|;
  forall i | 0<=i<|keys|
    ensures got[i]==keys[i]
  {
    assert keys[i] in keys;
    assert SeverityRank(SeverityName(keys[i].1))==keys[i].1;
    assert got[i]==("",SeverityRank(rows[i].severity),rows[i].gid);
  }
}
lemma PlanProjection(keys:seq<Key>)
  requires KeyShape(keys,true)
  ensures PlanOutputKeys(ToPlans(keys))==keys
{
  var rows:=ToPlans(keys);
  var got:=PlanOutputKeys(rows);
  assert |got|==|keys|;
  forall i | 0<=i<|keys|
    ensures got[i]==keys[i]
  {
    assert keys[i] in keys;
    assert SeverityRank(SeverityName(keys[i].1))==keys[i].1;
    assert got[i]==(rows[i].date,SeverityRank(rows[i].severity),rows[i].pid);
  }
}
method TwinCompute(p:J) returns(o:Output)
  ensures o.Refusal? <==> Check(p).why!=OK
  ensures o.Refusal? ==> o.error==Lower(ErrorCode(Check(p).why))
  ensures o.Refusal? ==> o.diagnostics==[Diagnostic(ErrorCode(Check(p).why),Detail(p,Check(p)))]
  ensures o.Refusal? ==> o.detail==Detail(p,Check(p))
  ensures o.scope==(if Check(p).why!=OK then [] else Scope(RoleOf(p),LinkedOf(p)))
  ensures o.rated==(if Check(p).why!=OK then 0 else Count(InputScope(p),RawRows(p),Rated))
  ensures o.coverage==(if Check(p).why!=OK || |InputScope(p)|==0 then 0.0 else
    (((2000*Count(InputScope(p),RawRows(p),Rated)+|InputScope(p)|)/(2*|InputScope(p)|)) as real)/10.0)
  ensures o.note==Note
  ensures o.Refusal? ==> o.summary==map[]
  ensures o.Score? ==> o.summary==RatingSummary(InputScope(p),RawRows(p))
  ensures o.Score? ==> o.role==Text(At(p,"role"))
  ensures o.Score? ==> o.tier==(if RoleOf(p)=="operator" then Some(Text(At(p,"tier"))) else None)
  ensures o.Score? ==> o.system==(if RoleOf(p)=="operator" then Some(Text(At(p,"system_type"))) else None)
  ensures o.Score? ==> o.linked==(RoleOf(p)=="operator" && At(p,"linked_system")==B(true))
  ensures o.Score? ==> o.cite==MapCite
  ensures o.gaps==(if Check(p).why!=OK then [] else ToGaps(GapKeys(p),p,RawRows(p)))
  ensures o.plans==(if Check(p).why!=OK then [] else ToPlans(PlanKeys(p)))
  ensures RowsOrdered(GapOutputKeys(o.gaps))
  ensures RowsOrdered(PlanOutputKeys(o.plans))
  ensures o.Score? ==> multiset(GapOutputKeys(o.gaps))==multiset(SelectKeys(InputScope(p),RawRows(p),TierOf(p),false))
  ensures o.Score? ==> multiset(PlanOutputKeys(o.plans))==multiset(SelectKeys(InputScope(p),RawRows(p),TierOf(p),true))
{
  var w := Check(p);
  if w.why!=OK {
    var code := ErrorCode(w.why);
    var detail := Detail(p,w);
    return Refusal(Lower(code),[Diagnostic(code,detail)],detail,[],0,[],[],map[],0.0,Note);
  }
  var role := RoleOf(p);
  var operator := role=="operator";
  var linked := LinkedOf(p);
  var ids := Scope(role,linked);
  var xs := RawRows(p);
  var scored := Count(ids,xs,Rated);
  var gapIn := SelectKeys(ids,xs,TierOf(p),false);
  var planIn := SelectKeys(ids,xs,TierOf(p),true);
  var gaps := Sort(gapIn);
  var plan := Sort(planIn);
  forall k | k in gaps ensures k.1<4 && k.0=="" {
    assert k in multiset(gaps);
    assert k in gapIn;
  }
  forall k | k in plan ensures k.1<4 {
    assert k in multiset(plan);
    assert k in planIn;
  }
  GapProjection(gaps,p,xs);
  PlanProjection(plan);
  return Score(role, if operator then Some(TierOf(p)) else None,
    if operator then Some(SystemOf(p)) else None, operator && linked, ids, scored,
    ToGaps(gaps,p,xs),ToPlans(plan),Summary(ids,xs),Percent(scored,|ids|),Note,MapCite);
}
method TwinComputeFull(p:J) returns(o:Output) { o := TwinCompute(p); }
method AssertSpec(p:J) {
  var o := TwinCompute(p);
  assert o.Refusal? <==> Check(p).why!=OK;
  assert o.Refusal? ==> o.error==Lower(ErrorCode(Check(p).why));
  assert o.Refusal? ==> o.diagnostics==[Diagnostic(ErrorCode(Check(p).why),Detail(p,Check(p)))];
  assert o.Refusal? ==> o.detail==Detail(p,Check(p));
  assert o.scope==(if Check(p).why!=OK then [] else Scope(RoleOf(p),LinkedOf(p)));
  assert o.rated==(if Check(p).why!=OK then 0 else Count(InputScope(p),RawRows(p),Rated));
  assert o.coverage==(if Check(p).why!=OK || |InputScope(p)|==0 then 0.0 else
     (((2000*Count(InputScope(p),RawRows(p),Rated)+|InputScope(p)|)/(2*|InputScope(p)|)) as real)/10.0);
  assert o.note==Note;
  assert o.Refusal? ==> o.summary==map[];
  assert o.Score? ==> o.summary==RatingSummary(InputScope(p),RawRows(p));
  assert o.Score? ==> o.role==Text(At(p,"role"));
  assert o.Score? ==> o.tier==(if RoleOf(p)=="operator" then Some(Text(At(p,"tier"))) else None);
  assert o.Score? ==> o.system==(if RoleOf(p)=="operator" then Some(Text(At(p,"system_type"))) else None);
  assert o.Score? ==> o.linked==(RoleOf(p)=="operator" && At(p,"linked_system")==B(true));
  assert o.Score? ==> o.cite==MapCite;
  assert o.gaps==(if Check(p).why!=OK then [] else ToGaps(GapKeys(p),p,RawRows(p)));
  assert o.plans==(if Check(p).why!=OK then [] else ToPlans(PlanKeys(p)));
  assert RowsOrdered(GapOutputKeys(o.gaps));
  assert RowsOrdered(PlanOutputKeys(o.plans));
  assert o.Score? ==> multiset(GapOutputKeys(o.gaps))==multiset(SelectKeys(InputScope(p),RawRows(p),TierOf(p),false));
  assert o.Score? ==> multiset(PlanOutputKeys(o.plans))==multiset(SelectKeys(InputScope(p),RawRows(p),TierOf(p),true));
}
lemma CoverageWitnesses()
  ensures Percent(1,18)==5.6 && Percent(17,18)==94.4 && Percent(2,5)==40.0
{}
lemma CenturyWitnesses()
  ensures !Calendar(S("1900-02-29","")) && Calendar(S("2000-02-29","")) && !Calendar(S("0000-01-01",""))
  ensures Calendar(S("2024-04-30","")) && !Calendar(S("2024-04-31",""))
{}
lemma SortWitnesses()
  ensures Sort([("",3,"p08"),("",1,"p23"),("",1,"p01")])==[("",1,"p01"),("",1,"p23"),("",3,"p08")]
  ensures Sort([("2026-01-02",0,"ra"),("2026-01-01",3,"rb")])==[("2026-01-01",3,"rb"),("2026-01-02",0,"ra")]
{
  reveal Sort();
  reveal Insert();
}
lemma ScopeWitnesses()
  ensures |Scope("operator",false)|==18 && |Scope("operator",true)|==23 && |Scope("authority",true)|==5
  ensures !Required("small","p04") && Required("systemic","p04") && Required("small","p02")
{}
