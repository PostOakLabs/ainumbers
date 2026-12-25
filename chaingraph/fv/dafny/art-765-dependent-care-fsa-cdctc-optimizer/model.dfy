datatype J = Missing | Other | NonFinite | Nil | S(text:string) | B(bit:bool) | R(number:real) | A(items:seq<J>) | O(fields:map<string,J>)
datatype Result = Inside(payload:Payload, flags:seq<string>) | Outside(reason:string)
datatype Rejection = Valid | Refused(code:string, msg:string)
datatype Card = Card(f:real, income:real, fica:real, credit:real, savings:real, net:real, effective:real, base:real, cap:real)
datatype Ctx = Ctx(post:bool, joint:bool, mfs:bool, apex:bool, year:nat, agi:real, federal:real, state:real, kids:real, cost:real, enabled:bool)
const MaxWhole := 9007199254740991
function Get(j:J,k:string):J { if j.O? && k in j.fields then j.fields[k] else Missing }
function Num(j:J):real {if j.R? then j.number else 0.0}
function Txt(j:J):string {if j.S? then j.text else ""}
function IsNull(j:J):bool {j.Missing? || j.Nil?}
predicate Unsafe(j:J) decreases j {
  if j.R? then j.number == j.number.Floor as real && (j.number.Floor < -MaxWhole || j.number.Floor > MaxWhole)
  else if j.A? then exists i | 0<=i<|j.items| :: Unsafe(j.items[i])
  else if j.O? then exists k | k in j.fields :: Unsafe(j.fields[k])
  else false
}
function D(c:char):nat {if '0'<=c<='9' then (c as int)-48 else 0}
function Y(s:string):nat {if |s|>=4 then 1000*D(s[0])+100*D(s[1])+10*D(s[2])+D(s[3]) else 0}
function IsDate(s:string):bool {
  if |s|!=10 || s[4]!='-' || s[7]!='-' || !(forall i | 0<=i<10 && i!=4 && i!=7 :: '0'<=s[i]<='9') then false
  else var y:=Y(s); var m:=10*D(s[5])+D(s[6]); var d:=10*D(s[8])+D(s[9]);
  var dim:=[31, if y%400==0 || (y%4==0 && y%100!=0) then 29 else 28,31,30,31,30,31,31,30,31,30,31];
  1<=m<=12 && 1<=d<=dim[m-1]
}
function InRange(j:J, hi:real):bool {j.R? && 0.0<=j.number<=hi}
function Validate(p:J):Rejection {
  var f:=Get(p,"filing_status"); var n:=Get(p,"num_children"); var k:=Get(p,"fsa_contrib"); var r:=Get(p,"ruleset");
  if !IsDate(Txt(Get(p,"as_of"))) then Refused("REFUSED_BAD_AS_OF", "as_of must be a real calendar date as a YYYY-MM-DD string; the node never reads a clock")
  else if f !in {S("single"),S("mfj"),S("mfs")} then Refused("REFUSED_BAD_FILING_STATUS", "filing_status must be 'single', 'mfj' or 'mfs'")
  else if !InRange(Get(p,"agi"),1000000000.0) then Refused("REFUSED_BAD_AGI", "policy_parameters.agi must be a finite number of USD dollars from 0 to 1000000000")
  else if !InRange(Get(p,"marginal_rate_pct"),100.0) then Refused("REFUSED_BAD_MARGINAL_RATE", "marginal_rate_pct must be a finite number in [0, 100]")
  else if !InRange(Get(p,"state_rate_pct"),100.0) then Refused("REFUSED_BAD_STATE_RATE", "state_rate_pct must be a finite number in [0, 100]")
  else if !n.R? || n.number!=n.number.Floor as real || !(1.0<=n.number<=1000.0) then Refused("REFUSED_BAD_NUM_CHILDREN", "num_children must be an integer from 1 to 1000 (number of qualifying individuals)")
  else if !InRange(Get(p,"childcare_cost"),1000000000.0) then Refused("REFUSED_BAD_CHILDCARE_COST", "childcare_cost must be a finite number of USD dollars from 0 to 1000000000")
  else if !Get(p,"fsa_available").B? then Refused("REFUSED_BAD_FSA_AVAILABLE", "fsa_available must be a boolean (is a dependent care FSA available through the employer?)")
  else if !IsNull(k) && !InRange(k,1000000000.0) then Refused("REFUSED_BAD_FSA_CONTRIB", "fsa_contrib must be a finite number of USD dollars from 0 to 1000000000")
  else if !IsNull(r) && r !in {S("statutory"),S("apex_page")} then Refused("REFUSED_BAD_RULESET", "ruleset must be 'statutory' (default) or 'apex_page'")
  else Valid
}
function Context(p:J):Ctx {
  var y:=Y(Txt(Get(p,"as_of")));
  Ctx(y>=2026, Get(p,"filing_status")==S("mfj"),Get(p,"filing_status")==S("mfs"), Get(p,"ruleset")==S("apex_page"),y,
      Num(Get(p,"agi")),Num(Get(p,"marginal_rate_pct")),Num(Get(p,"state_rate_pct")),Num(Get(p,"num_children")),Num(Get(p,"childcare_cost")),Get(p,"fsa_available")==B(true))
}
function Min(x:real,y:real):real {if x<=y then x else y}
function Max(x:real,y:real):real {if x>=y then x else y}
function Ceil(x:real):real {-((-x).Floor as real)}
function Limit(c:Ctx):nat {if c.post then (if c.mfs then 3750 else 7500) else (if c.mfs then 2500 else 5000)}
function Cap(c:Ctx):real {if c.kids>=2.0 then 6000.0 else 3000.0}
function Base(c:Ctx):real {if c.post then 0.50 else 0.35}
function FloorA(c:Ctx):real {if c.post then 0.35 else 0.20}
function StartB(c:Ctx):real {if c.joint then 150000.0 else 75000.0}
function StepB(c:Ctx):real {if c.joint then 4000.0 else 2000.0}
function Rate(c:Ctx):real {
  if c.apex then (if c.agi<=15000.0 then 0.35 else if c.agi>=43000.0 then 0.20 else 0.35-((c.agi-15000.0)/1000.0).Floor as real*0.01)
  else var a:= if c.agi<=15000.0 then Base(c) else Max(FloorA(c),Base(c)-Ceil((c.agi-15000.0)/2000.0)*0.01);
       if c.post && c.agi>StartB(c) then Max(0.20,a-Ceil((c.agi-StartB(c))/StepB(c))*0.01) else a
}
function CreditBase(f:real,c:Ctx):real {
  if c.apex then Max(0.0,Min(Cap(c),c.cost)-f) else Min(c.cost,Max(0.0,Cap(c)-f))
}
function Effective(net:real,c:Ctx):real {if c.cost>0.0 then net/c.cost else 0.0}
function Strategy(c:Ctx,f:real):Card {
  var base:=CreditBase(f,c); var credit:=base*Rate(c); var income:=f*(c.federal/100.0+c.state/100.0); var fica:=f*0.0765;
  var total:=income+fica+credit; var net:=c.cost-total;
  Card(f,income,fica,credit,total,net,Effective(net,c),base,Cap(c))
}
function OnlyFsa(c:Ctx):Card {
  var q:=Strategy(c,if c.enabled then Min(Limit(c) as real,c.cost) else 0.0);
  Card(q.f,q.income,q.fica,0.0,q.income+q.fica,q.net,q.effective,q.base,q.cap)
}
function Sweep(c:Ctx,n:nat):Card decreases n {
  if n==0 then Strategy(c,0.0)
  else var b:=Sweep(c,n-1); var s:=Strategy(c,(250*n) as real); if s.savings>b.savings then s else b
}
function Combo(c:Ctx):Card {Sweep(c,if c.enabled then Limit(c)/250 else 0)}
function Win(c:Ctx):bool {Combo(c).savings>=OnlyFsa(c).savings && Combo(c).savings>=Strategy(c,0.0).savings}
function Choice(c:Ctx):string {
  if Win(c) then (if Combo(c).f>0.0 then "OPTIMAL_COMBO" else "CDCTC_ONLY")
  else if OnlyFsa(c).savings>=Strategy(c,0.0).savings then "FSA_ONLY" else "CDCTC_ONLY"
}
function Flags(c:Ctx):seq<string> {
  (if c.mfs then ["ART765_CDCTC_MFS_BARRED_BY_SECTION_21E2"] else []) +
  (if Combo(c).f>c.cost then ["ART765_FSA_RECOMMENDATION_EXCEEDS_EXPENSES"] else []) +
  (if Combo(c).f>0.0 && (var z:=Min(Cap(c),c.cost)/250.0; z!=z.Floor as real) then ["ART765_SWEEP_GRANULARITY_250"] else []) +
  (if c.apex then ["ART765_RATE_BASIS_SOURCE_PAGE"] else [])
}
function CardJSON(s:Card):J {
  O(map["fsa_contrib":=R(s.f),"fsa_tax_savings":=R(s.income),"fica_savings":=R(s.fica),"cdctc_credit":=R(s.credit),
    "total_savings":=R(s.savings),"net_cost":=R(s.net),"effective_rate":=R(s.effective),"credit_base":=R(s.base),"expense_cap":=R(s.cap)])
}
function Schedule(c:Ctx):J {
  if c.apex then O(map["source":=S("apex page lines 330-336"),"max":=R(0.35),"floor_at_or_above":=R(43000.0),"step":=R(1000.0),"from":=R(15000.0)])
  else O(map["source":=S(if c.post then "IRC 21(a)(2) as amended by Pub. L. 119-21 sec. 70405 (taxable years beginning after 12/31/2025)" else "IRC 21(a)(2) prior text (taxable years beginning before 1/1/2026)"),
    "base":=R(Base(c)),"tier_a":=O(map["from":=R(15000.0),"step":=R(2000.0),"floor":=R(FloorA(c))]),
    "tier_b":=O(map["from_nonjoint":=if c.post then R(75000.0) else Nil,"from_joint":=if c.post then R(150000.0) else Nil,
    "step_nonjoint":=R(2000.0),"step_joint":=R(if c.post then 4000.0 else 2000.0),"floor":=R(0.20)])])
}
function Subsidy(c:Ctx):real {(1.0-Combo(c).effective)*100.0}
// Before JS output conversion, use a named Outside reason for non-I-JSON-sized derived amount.
function TooLarge(c:Ctx):bool {
 var a:=OnlyFsa(c).effective; var b:=Strategy(c,0.0).effective; var d:=Combo(c).effective; var e:=Subsidy(c);
 a>MaxWhole as real || a< -(MaxWhole as real) || b>MaxWhole as real || b< -(MaxWhole as real) ||
 d>MaxWhole as real || d< -(MaxWhole as real) || e>MaxWhole as real || e< -(MaxWhole as real)
}

const Scope:="Strategy comparator for a Dependent Care FSA (IRC §129 exclusion) vs. the Child & Dependent Care Tax Credit (IRC §21), plus the optimal combination. FICA savings on the FSA contribution are the 7.65% employee share (IRC §3101(a) 6.2% + §3101(b)(1) 1.45%) with NO OASDI wage-base cap ($184,500 for 2026) and NO 0.9% Additional Medicare Tax. Marginal federal and state rates are caller inputs, not computed from tax tables. Not modelled: the §129(b) earned-income limit on the exclusion, the §129(a)(2)(B) excess inclusion, §129(c) related providers, §21(e) household and joint-return rules (MFS is flagged, not zeroed), plan discrimination tests (§129(d)), employer discounts, and state conformity. The optimum is searched on $250 grid steps and is never bounded by actual expenses, exactly as the source page does; both are flagged. Educational decision support, not tax advice. Money is float USD exactly as the source computes it; nothing rounds."
datatype Payload = Accept(v_as_of:J, v_filing_status:J, v_agi:J, v_marginal_rate_pct:J, v_state_rate_pct:J, v_num_children:J, v_childcare_cost:J, v_fsa_available:J, v_tax_year:J, v_ruleset:J, v_fsa_limit:J, v_cdctc_expense_cap:J, v_cdctc_rate:J, v_rate_schedule:J, v_credit_base_rule:J, v_optimal_fsa_contribution:J, v_fica_savings_on_fsa:J, v_effective_rate:J, v_effective_subsidy_pct:J, v_best_strategy:J, v_verdict:J, v_refusals:J, v_refusal_reason:J, v_domain_errors:J, v_scope_note:J, v_fsa_contrib_input:J, v_fsa_only:Card, v_cdctc_only:Card, v_optimal_combo:Card) | Reject(refusal:J)
function Build(p:J,c:Ctx):Payload {
  var combo:=Combo(c);var only:=OnlyFsa(c);var credit:=Strategy(c,0.0);var win:=combo.savings>=only.savings && combo.savings>=credit.savings;
  Accept(Get(p,"as_of"),
    Get(p,"filing_status"),
    Get(p,"agi"),
    Get(p,"marginal_rate_pct"),
    Get(p,"state_rate_pct"),
    Get(p,"num_children"),
    Get(p,"childcare_cost"),
    Get(p,"fsa_available"),
    R(c.year as real),
    S(if c.apex then "apex_page" else "statutory"),
    R(Limit(c) as real),
    R(Cap(c)),
    R(Rate(c)),
    Schedule(c),
    S(if c.apex then "apex_min_cap_cost_minus_exclusion" else "statutory_cap_minus_exclusion_then_expenses"),
    R(combo.f),
    R(combo.f*0.0765),
    R(combo.effective),
    R((1.0-combo.effective)*100.0),
    S(if win then (if combo.f>0.0 then "OPTIMAL_COMBO" else "CDCTC_ONLY") else (if only.savings>=credit.savings then "FSA_ONLY" else "CDCTC_ONLY")),
    S(if win then "OPTIMAL_COMBO" else "SINGLE_STRATEGY"),
    A([]),
    Nil,
    A([]),
    S(Scope),
    (if IsNull(Get(p,"fsa_contrib")) then Missing else Get(p,"fsa_contrib")),
    only,
    credit,
    combo)
}
function Refuse(e:Rejection):J requires e.Refused? {
 O(map[
    "as_of":=Nil,
    "tax_year":=Nil,
    "ruleset":=Nil,
    "filing_status":=Nil,
    "agi":=Nil,
    "marginal_rate_pct":=Nil,
    "state_rate_pct":=Nil,
    "num_children":=Nil,
    "childcare_cost":=Nil,
    "fsa_available":=Nil,
    "fsa_contrib":=Nil,
    "fsa_limit":=Nil,
    "cdctc_expense_cap":=Nil,
    "cdctc_rate":=Nil,
    "rate_schedule":=Nil,
    "optimal_fsa_contribution":=Nil,
    "fica_savings_on_fsa":=Nil,
    "effective_rate":=Nil,
    "effective_subsidy_pct":=Nil,
    "best_strategy":=Nil,
    "verdict":=Nil,
    "strategies":=O(map["fsa_only":=Nil,"cdctc_only":=Nil,"optimal_combo":=Nil]),
    "refusals":=A([]),
    "refusal_reason":=S(e.code),
    "domain_errors":=A([O(map["code":=S(e.code),"text":=S(e.msg)])]),
    "scope_note":=S(Scope)])
}
function Serialize(p:Payload):J {
 if p.Reject? then p.refusal else O(map[
    "as_of":=p.v_as_of,
    "filing_status":=p.v_filing_status,
    "agi":=p.v_agi,
    "marginal_rate_pct":=p.v_marginal_rate_pct,
    "state_rate_pct":=p.v_state_rate_pct,
    "num_children":=p.v_num_children,
    "childcare_cost":=p.v_childcare_cost,
    "fsa_available":=p.v_fsa_available,
    "tax_year":=p.v_tax_year,
    "ruleset":=p.v_ruleset,
    "fsa_limit":=p.v_fsa_limit,
    "cdctc_expense_cap":=p.v_cdctc_expense_cap,
    "cdctc_rate":=p.v_cdctc_rate,
    "rate_schedule":=p.v_rate_schedule,
    "credit_base_rule":=p.v_credit_base_rule,
    "optimal_fsa_contribution":=p.v_optimal_fsa_contribution,
    "fica_savings_on_fsa":=p.v_fica_savings_on_fsa,
    "effective_rate":=p.v_effective_rate,
    "effective_subsidy_pct":=p.v_effective_subsidy_pct,
    "best_strategy":=p.v_best_strategy,
    "verdict":=p.v_verdict,
    "refusals":=p.v_refusals,
    "refusal_reason":=p.v_refusal_reason,
    "domain_errors":=p.v_domain_errors,
    "scope_note":=p.v_scope_note,
    "strategies":=O(map["fsa_only":=CardJSON(p.v_fsa_only),"cdctc_only":=CardJSON(p.v_cdctc_only),"optimal_combo":=CardJSON(p.v_optimal_combo)])]+(if p.v_fsa_contrib_input.Missing? then map[] else map["fsa_contrib_input":=p.v_fsa_contrib_input]))
}
method TwinCompute(p:J) returns (o:Result)
  ensures o.Outside? == (Unsafe(p) || (!Unsafe(p) && Validate(p).Valid? && TooLarge(Context(p))))
  ensures o.Outside? && Unsafe(p) ==> o.reason=="input_whole"
  ensures o.Outside? && (!Unsafe(p) && Validate(p).Valid? && TooLarge(Context(p))) ==> o.reason=="derived_amount"
  ensures o.Inside? ==> (o.payload.Accept? == Validate(p).Valid?)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_as_of==Get(p,"as_of"))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_filing_status==Get(p,"filing_status"))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_agi==Get(p,"agi"))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_marginal_rate_pct==Get(p,"marginal_rate_pct"))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_state_rate_pct==Get(p,"state_rate_pct"))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_num_children==Get(p,"num_children"))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_childcare_cost==Get(p,"childcare_cost"))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_available==Get(p,"fsa_available"))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_tax_year==R(c.year as real))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_ruleset==S(if c.apex then "apex_page" else "statutory"))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_limit==R(Limit(c) as real))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_expense_cap==R(Cap(c)))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_rate==R(Rate(c)))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_rate_schedule==Schedule(c))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_credit_base_rule==S(if c.apex then "apex_min_cap_cost_minus_exclusion" else "statutory_cap_minus_exclusion_then_expenses"))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_fsa_contribution==R(Combo(c).f))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fica_savings_on_fsa==R(Combo(c).f*0.0765))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_effective_rate==R(Combo(c).effective))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_effective_subsidy_pct==R(Subsidy(c)))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_best_strategy==S(Choice(c)))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_verdict==S(if Win(c) then "OPTIMAL_COMBO" else "SINGLE_STRATEGY"))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_refusals==A([]))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_refusal_reason==Nil)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_domain_errors==A([]))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_scope_note==S(Scope))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_contrib_input==(if IsNull(Get(p,"fsa_contrib")) then Missing else Get(p,"fsa_contrib")))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only==OnlyFsa(c))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only==Strategy(c,0.0))
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo==Combo(c))
  ensures (o.Inside? && o.payload.Reject?) ==> (var e:=Validate(p); e.Refused? && o.payload.refusal==O(map["as_of":=Nil, "tax_year":=Nil, "ruleset":=Nil, "filing_status":=Nil, "agi":=Nil, "marginal_rate_pct":=Nil, "state_rate_pct":=Nil, "num_children":=Nil, "childcare_cost":=Nil, "fsa_available":=Nil, "fsa_contrib":=Nil, "fsa_limit":=Nil, "cdctc_expense_cap":=Nil, "cdctc_rate":=Nil, "rate_schedule":=Nil, "optimal_fsa_contribution":=Nil, "fica_savings_on_fsa":=Nil, "effective_rate":=Nil, "effective_subsidy_pct":=Nil, "best_strategy":=Nil, "verdict":=Nil, "strategies":=O(map["fsa_only":=Nil,"cdctc_only":=Nil,"optimal_combo":=Nil]), "refusals":=A([]), "refusal_reason":=S(e.code), "domain_errors":=A([O(map["code":=S(e.code),"text":=S(e.msg)])]), "scope_note":=S(Scope)]))
  ensures (o.Inside? && o.payload.Accept?) ==> o.flags==Flags(Context(p))
  ensures (o.Inside? && o.payload.Reject?) ==> o.flags==["ART765_INPUT_REFUSED"]
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only.f==OnlyFsa(c).f)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only.income==OnlyFsa(c).income)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only.fica==OnlyFsa(c).fica)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only.credit==OnlyFsa(c).credit)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only.savings==OnlyFsa(c).savings)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only.net==OnlyFsa(c).net)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only.effective==OnlyFsa(c).effective)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only.base==OnlyFsa(c).base)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only.cap==OnlyFsa(c).cap)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only.f==Strategy(c,0.0).f)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only.income==Strategy(c,0.0).income)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only.fica==Strategy(c,0.0).fica)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only.credit==Strategy(c,0.0).credit)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only.savings==Strategy(c,0.0).savings)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only.net==Strategy(c,0.0).net)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only.effective==Strategy(c,0.0).effective)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only.base==Strategy(c,0.0).base)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only.cap==Strategy(c,0.0).cap)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo.f==Combo(c).f)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo.income==Combo(c).income)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo.fica==Combo(c).fica)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo.credit==Combo(c).credit)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo.savings==Combo(c).savings)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo.net==Combo(c).net)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo.effective==Combo(c).effective)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo.base==Combo(c).base)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo.cap==Combo(c).cap)
  ensures (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); var f:=o.payload.v_fsa_only; f.credit==0.0 && f.savings==f.income+f.fica && f.net==Strategy(c,if c.enabled then Min(Limit(c) as real,c.cost) else 0.0).net && f.effective==Strategy(c,if c.enabled then Min(Limit(c) as real,c.cost) else 0.0).effective)
{
  if Unsafe(p) { o := Outside("input_whole"); }
  else {
    var e:=Validate(p);
    if e.Refused? { o := Inside(Reject(Refuse(e)),["ART765_INPUT_REFUSED"]); }
    else {
      var c:=Context(p);
      if TooLarge(c) { o:=Outside("derived_amount"); }
      else { o:=Inside(Build(p,c),Flags(c)); }
    }
  }
}
method TwinComputeFull(p:J) returns (o:Result)
{
  o := TwinCompute(p);
}

method AssertSpec(p:J)
{
  var o:=TwinCompute(p);
  assert o.Outside? == (Unsafe(p) || (!Unsafe(p) && Validate(p).Valid? && TooLarge(Context(p))));
  assert o.Outside? && Unsafe(p) ==> o.reason=="input_whole";
  assert o.Outside? && (!Unsafe(p) && Validate(p).Valid? && TooLarge(Context(p))) ==> o.reason=="derived_amount";
  assert o.Inside? ==> (o.payload.Accept? == Validate(p).Valid?);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_as_of==Get(p,"as_of"));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_filing_status==Get(p,"filing_status"));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_agi==Get(p,"agi"));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_marginal_rate_pct==Get(p,"marginal_rate_pct"));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_state_rate_pct==Get(p,"state_rate_pct"));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_num_children==Get(p,"num_children"));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_childcare_cost==Get(p,"childcare_cost"));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_available==Get(p,"fsa_available"));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_tax_year==R(c.year as real));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_ruleset==S(if c.apex then "apex_page" else "statutory"));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_limit==R(Limit(c) as real));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_expense_cap==R(Cap(c)));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_rate==R(Rate(c)));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_rate_schedule==Schedule(c));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_credit_base_rule==S(if c.apex then "apex_min_cap_cost_minus_exclusion" else "statutory_cap_minus_exclusion_then_expenses"));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_fsa_contribution==R(Combo(c).f));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fica_savings_on_fsa==R(Combo(c).f*0.0765));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_effective_rate==R(Combo(c).effective));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_effective_subsidy_pct==R(Subsidy(c)));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_best_strategy==S(Choice(c)));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_verdict==S(if Win(c) then "OPTIMAL_COMBO" else "SINGLE_STRATEGY"));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_refusals==A([]));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_refusal_reason==Nil);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_domain_errors==A([]));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_scope_note==S(Scope));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_contrib_input==(if IsNull(Get(p,"fsa_contrib")) then Missing else Get(p,"fsa_contrib")));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only==OnlyFsa(c));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only==Strategy(c,0.0));
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo==Combo(c));
  assert (o.Inside? && o.payload.Reject?) ==> (var e:=Validate(p); e.Refused? && o.payload.refusal==O(map["as_of":=Nil, "tax_year":=Nil, "ruleset":=Nil, "filing_status":=Nil, "agi":=Nil, "marginal_rate_pct":=Nil, "state_rate_pct":=Nil, "num_children":=Nil, "childcare_cost":=Nil, "fsa_available":=Nil, "fsa_contrib":=Nil, "fsa_limit":=Nil, "cdctc_expense_cap":=Nil, "cdctc_rate":=Nil, "rate_schedule":=Nil, "optimal_fsa_contribution":=Nil, "fica_savings_on_fsa":=Nil, "effective_rate":=Nil, "effective_subsidy_pct":=Nil, "best_strategy":=Nil, "verdict":=Nil, "strategies":=O(map["fsa_only":=Nil,"cdctc_only":=Nil,"optimal_combo":=Nil]), "refusals":=A([]), "refusal_reason":=S(e.code), "domain_errors":=A([O(map["code":=S(e.code),"text":=S(e.msg)])]), "scope_note":=S(Scope)]));
  assert (o.Inside? && o.payload.Accept?) ==> o.flags==Flags(Context(p));
  assert (o.Inside? && o.payload.Reject?) ==> o.flags==["ART765_INPUT_REFUSED"];
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only.f==OnlyFsa(c).f);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only.income==OnlyFsa(c).income);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only.fica==OnlyFsa(c).fica);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only.credit==OnlyFsa(c).credit);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only.savings==OnlyFsa(c).savings);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only.net==OnlyFsa(c).net);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only.effective==OnlyFsa(c).effective);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only.base==OnlyFsa(c).base);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_fsa_only.cap==OnlyFsa(c).cap);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only.f==Strategy(c,0.0).f);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only.income==Strategy(c,0.0).income);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only.fica==Strategy(c,0.0).fica);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only.credit==Strategy(c,0.0).credit);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only.savings==Strategy(c,0.0).savings);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only.net==Strategy(c,0.0).net);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only.effective==Strategy(c,0.0).effective);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only.base==Strategy(c,0.0).base);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_cdctc_only.cap==Strategy(c,0.0).cap);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo.f==Combo(c).f);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo.income==Combo(c).income);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo.fica==Combo(c).fica);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo.credit==Combo(c).credit);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo.savings==Combo(c).savings);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo.net==Combo(c).net);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo.effective==Combo(c).effective);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo.base==Combo(c).base);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); o.payload.v_optimal_combo.cap==Combo(c).cap);
  assert (o.Inside? && o.payload.Accept?) ==> (var c:=Context(p); var f:=o.payload.v_fsa_only; f.credit==0.0 && f.savings==f.income+f.fica && f.net==Strategy(c,if c.enabled then Min(Limit(c) as real,c.cost) else 0.0).net && f.effective==Strategy(c,if c.enabled then Min(Limit(c) as real,c.cost) else 0.0).effective);
}

// Published fixture: v1-page-defaults.
lemma ExampleJointFsaAtLimit()
{
  var p := O(map["as_of" := S("2026-10-13"), "filing_status" := S("mfj"), "agi" := R(95000.000000), "marginal_rate_pct" := R(22.000000), "state_rate_pct" := R(5.000000), "num_children" := R(2.000000), "childcare_cost" := R(18000.000000), "fsa_available" := B(true), "fsa_contrib" := R(0.000000)]);
  assert Validate(p) == Valid;
  var c := Context(p);
  assert Limit(c) == 7500 && Cap(c) == 6000.0;
  assert Rate(c) == 0.35;
  assert Strategy(c,7500.0) == Card(7500.0,2025.0,573.75,0.0,2598.75,15401.25,0.855625,0.0,6000.0);
  assert Strategy(c,0.0).credit == 2100.0;
}

// Published fixture: v3-mfs-no-fsa-available.
lemma ExampleFsaUnavailable()
{
  var p := O(map["as_of" := S("2026-10-13"), "filing_status" := S("mfs"), "agi" := R(200000.000000), "marginal_rate_pct" := R(24.000000), "state_rate_pct" := R(7.000000), "num_children" := R(3.000000), "childcare_cost" := R(12000.000000), "fsa_available" := B(false), "fsa_contrib" := R(3000.000000)]);
  assert Validate(p) == Valid;
  var c := Context(p);
  assert Limit(c) == 3750 && Rate(c) == 0.20;
  assert Combo(c).f == 0.0;
  assert Choice(c) == "CDCTC_ONLY";
}

// Published fixture: cure-b2-agi-above-bound-refused.
lemma ExampleAboveAgiLimitRefused()
{
  var p := O(map["as_of" := S("2026-10-13"), "filing_status" := S("mfj"), "agi" := R(1000000001.000000), "marginal_rate_pct" := R(22.000000), "state_rate_pct" := R(5.000000), "num_children" := R(2.000000), "childcare_cost" := R(18000.000000), "fsa_available" := B(true), "fsa_contrib" := R(0.000000)]);
  assert Validate(p) == Refused("REFUSED_BAD_AGI", "policy_parameters.agi must be a finite number of USD dollars from 0 to 1000000000");
}
