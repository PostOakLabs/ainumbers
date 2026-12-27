datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
predicate IsWs(c: char) {
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 160 || n == 5760 || (8192 <= n <= 8202) || n == 8232 || n == 8233 || n == 8239 || n == 8287 || n == 12288 || n == 65279
}
// `v.trim() === ''`
predicate Blank(s: string) { forall i :: 0 <= i < |s| ==> IsWs(s[i]) }
predicate Nullish(v: J) { v.JU? || v.JN? }
// `number` is JavaScript Number(), Nil when the result is not finite.
function Num(v: J, fallback: real, number: J -> Opt<real>): real {
  if Nullish(v) then fallback else if v.JS? && Blank(v.s) then fallback else if number(v).Some? then number(v).x else fallback
}
predicate Missing(v: J, number: J -> Opt<real>) { Nullish(v) || (v.JS? && Blank(v.s)) || number(v).Nil? }
function Round(x: real): int { (x + 0.5).Floor }
function Trunc(x: real): int { if x >= 0.0 then x.Floor else -((-x).Floor) }

datatype Source = Source(al_id: string, display_number: string, slug: string)
datatype V1 = V1(belowBreakEven: Opt<bool>, netPositive: bool)
datatype Tab1 = Tab1(totalChildcare: int, childcareBreakevenSalary: Opt<int>, netContribution: int, householdNetBothWorking: int, householdNetOneStops: int, netHouseholdGainFromBothWorking: int, verdicts: V1, flags: seq<string>)
datatype V2 = V2(substantialCost: bool)
datatype Tab2 = Tab2(directIncomeLost: int, matchLost: int, opportunityCost10yr: int, totalTrueCost: int, verdicts: V2, flags: seq<string>)
datatype V3 = V3(nominalGain: bool, colGain: Opt<bool>, colTrap: Opt<bool>, partnerBCut: bool, partnerBNoJob: bool)
datatype Tab3 = Tab3(currentHousehold: int, newHousehold: int, nominalChange: int, nominalPct: Opt<real>, colAdjustedChange: Opt<int>, colPct: Opt<real>, breakEvenMonths: Opt<int>, verdicts: V3, flags: seq<string>)
datatype Result = Outside
  | Refused(tool_id: string, verdict: string, refused_because: string, missing_fields: seq<string>, asOf: Opt<string>, warnings: seq<string>, manual_review_required: bool)
  | Done(tool_id: string, apex_source: Source, asOf: Opt<string>, tab1: Tab1, tab2: Tab2, tab3: Tab3, warnings: seq<string>)

function One(b: bool, name: string): seq<string> { if b then [name] else [] }
function MissingList(pp: J, number: J -> Opt<real>): seq<string> {
  One(Missing(Get(pp, "partnerASalary"), number), "partnerASalary") + One(Missing(Get(pp, "partnerBSalary"), number), "partnerBSalary")
  + One(Missing(Get(pp, "sabbaticalSalary"), number), "sabbaticalSalary") + One(Missing(Get(pp, "geoACurrentSalary"), number), "geoACurrentSalary")
  + One(Missing(Get(pp, "geoANewSalary"), number), "geoANewSalary")
}
// Every number the three tabs read, after defaults.
datatype In = In(salA: real, salB: real, tax: real, care: real, kids: real, sab: real, red: real, months: real, matchPct: real, growth: real, aCur: real, aNew: real, bCur: real, bNew: real, origin: real, dest: real)
function Read(pp: J, number: J -> Opt<real>): In {
  In(Num(Get(pp, "partnerASalary"), 0.0, number), Num(Get(pp, "partnerBSalary"), 0.0, number), Num(Get(pp, "combinedTaxRate"), 28.0, number),
    Num(Get(pp, "annualChildcareCost"), 0.0, number), Num(Get(pp, "numChildren"), 1.0, number), Num(Get(pp, "sabbaticalSalary"), 0.0, number),
    Num(Get(pp, "sabbaticalReduction"), 100.0, number), Num(Get(pp, "sabbaticalMonths"), 12.0, number), Num(Get(pp, "match401k"), 4.0, number),
    Num(Get(pp, "incomeGrowthRate"), 3.0, number), Num(Get(pp, "geoACurrentSalary"), 0.0, number), Num(Get(pp, "geoANewSalary"), 0.0, number),
    Num(Get(pp, "geoBCurrentSalary"), 0.0, number), Num(Get(pp, "geoBNewSalary"), 0.0, number), Num(Get(pp, "geoOriginCity"), 100.0, number), Num(Get(pp, "geoDestCity"), 100.0, number))
}
predicate Huge(x: real) { x > 1000000000000000.0 || x < -1000000000000000.0 || (x != 0.0 && -0.000000000000001 < x < 0.000000000000001) }
predicate OutOfRange(i: In) {
  Huge(i.salA) || Huge(i.salB) || Huge(i.tax) || Huge(i.care) || Huge(i.kids) || Huge(i.sab) || Huge(i.red) || Huge(i.months)
  || Huge(i.matchPct) || Huge(i.growth) || Huge(i.aCur) || Huge(i.aNew) || Huge(i.bCur) || Huge(i.bNew) || Huge(i.origin) || Huge(i.dest)
}

// `fl` rounds a real to the nearest double; every Number operation goes through it.
function TotalCare(i: In, fl: real -> real): real { fl(i.care * Trunc(i.kids) as real) }
function Keep(i: In, fl: real -> real): real { fl(1.0 - fl(i.tax / 100.0)) }
function Tab1Of(i: In, fl: real -> real): Tab1 {
  var total := TotalCare(i, fl);
  var keep := Keep(i, fl);
  var breakEven := if keep > 0.0 then Some(fl(total / keep)) else Nil;
  var net := fl(fl(i.salB * keep) - total);
  var both := fl(fl(fl(i.salA + i.salB) * keep) - total);
  var one := fl(i.salA * keep);
  Tab1(Round(total), if breakEven.Nil? then Nil else Some(Round(breakEven.x)), Round(net), Round(both), Round(one), Round(fl(both - one)),
    V1(if breakEven.Nil? then Nil else Some(i.salB < breakEven.x), net >= 0.0), if keep > 0.0 then [] else ["DIV_ZERO_GUARD"])
}
function Power(f: real, k: nat, fl: real -> real): real { if k == 0 then 1.0 else fl(Power(f, k - 1, fl) * f) }
// The loop: oppCost += annualGap * growth for years 1..n.
function Compound(gap: real, f: real, n: nat, fl: real -> real): real { if n == 0 then 0.0 else fl(Compound(gap, f, n - 1, fl) + fl(gap * Power(f, n, fl))) }
function AnnualCut(i: In, fl: real -> real): real { fl(i.sab * fl(i.red / 100.0)) }
function Direct(i: In, fl: real -> real): real { fl(fl(AnnualCut(i, fl) / 12.0) * i.months) }
function Match(i: In, fl: real -> real): real { fl(Direct(i, fl) * fl(i.matchPct / 100.0)) }
function Opportunity(i: In, fl: real -> real): real {
  fl(Compound(fl(fl(i.months / 12.0) * AnnualCut(i, fl)), fl(1.0 + fl(i.growth / 100.0)), 10, fl) - Direct(i, fl))
}
function TrueCost(i: In, fl: real -> real): real { fl(fl(Direct(i, fl) + Match(i, fl)) + Opportunity(i, fl)) }
function Tab2Of(i: In, fl: real -> real): Tab2 {
  Tab2(Round(Direct(i, fl)), Round(Match(i, fl)), Round(Opportunity(i, fl)), Round(TrueCost(i, fl)), V2(TrueCost(i, fl) > i.sab), [])
}
function Current(i: In, fl: real -> real): real { fl(i.aCur + i.bCur) }
function NewPay(i: In, fl: real -> real): real { fl(i.aNew + i.bNew) }
function Change(i: In, fl: real -> real): real { fl(NewPay(i, fl) - Current(i, fl)) }
function ColChange(i: In, fl: real -> real): Opt<real>
{
  if i.dest != 0.0 && Current(i, fl) != 0.0 then Some(fl(fl(NewPay(i, fl) * fl(i.origin / i.dest)) - Current(i, fl))) else Nil
}
function Months(i: In, fl: real -> real): Opt<int> {
  if i.bNew < i.bCur then Some(Round(fl(fl(fl(i.bCur - i.bNew) / 10000.0) * 3.0))) else Nil
}
function Tab3Of(i: In, fl: real -> real): Tab3 {
  var current := Current(i, fl); var change := Change(i, fl); var col := ColChange(i, fl);
  Tab3(Round(current), Round(NewPay(i, fl)), Round(change),
    if current != 0.0 then Some(fl(fl(change / current) * 100.0)) else Nil,
    if col.Nil? then Nil else Some(Round(col.x)),
    if col.Nil? then Nil else Some(fl(fl(col.x / current) * 100.0)),
    Months(i, fl),
    V3(change >= 0.0, if col.Nil? then Nil else Some(col.x >= 0.0), if col.Nil? then Nil else Some(change > 0.0 && col.x < 0.0), i.bNew < i.bCur, i.bNew == 0.0),
    (if current != 0.0 then [] else ["DIV_ZERO_GUARD"]) + (if col.Some? then [] else ["DIV_ZERO_GUARD"]))
}
function AsOf(pp: J): Opt<string> { if Get(pp, "asOf").JS? then Some(Get(pp, "asOf").s) else Nil }

method TwinCompute(pp: J, number: J -> Opt<real>, fl: real -> real) returns (o: Result)
  ensures o.Refused? <==> Missing(Get(pp, "partnerASalary"), number) || Missing(Get(pp, "partnerBSalary"), number) || Missing(Get(pp, "sabbaticalSalary"), number) || Missing(Get(pp, "geoACurrentSalary"), number) || Missing(Get(pp, "geoANewSalary"), number)
  ensures o.Outside? <==> MissingList(pp, number) == [] && OutOfRange(Read(pp, number))
  ensures !o.Outside? ==> o.tool_id == "art-757-dual-career-household-optimizer"
  ensures o.Done? ==> o.apex_source == Source("AL-99", "#92", "92-dual-career-household-optimizer")
  ensures o.Refused? ==> o.verdict == "refused" && o.refused_because == "required_input_missing" && o.manual_review_required && o.warnings == ["REQUIRED_INPUT_MISSING"]
  ensures o.Refused? ==> ("partnerASalary" in o.missing_fields <==> Missing(Get(pp, "partnerASalary"), number)) && ("partnerBSalary" in o.missing_fields <==> Missing(Get(pp, "partnerBSalary"), number)) && ("sabbaticalSalary" in o.missing_fields <==> Missing(Get(pp, "sabbaticalSalary"), number)) && ("geoACurrentSalary" in o.missing_fields <==> Missing(Get(pp, "geoACurrentSalary"), number)) && ("geoANewSalary" in o.missing_fields <==> Missing(Get(pp, "geoANewSalary"), number))
  ensures o.Done? ==> o.tab1.totalChildcare == (fl(Read(pp, number).care * Trunc(Read(pp, number).kids) as real) + 0.5).Floor
  ensures o.Done? ==> (o.tab1.childcareBreakevenSalary.Nil? <==> fl(1.0 - fl(Read(pp, number).tax / 100.0)) <= 0.0) && (o.tab1.verdicts.belowBreakEven.Nil? <==> o.tab1.childcareBreakevenSalary.Nil?)
  ensures o.Done? && Keep(Read(pp, number), fl) > 0.0 ==> o.tab1.childcareBreakevenSalary == Some((fl(TotalCare(Read(pp, number), fl) / Keep(Read(pp, number), fl)) + 0.5).Floor) && o.tab1.verdicts.belowBreakEven == Some(Read(pp, number).salB < fl(TotalCare(Read(pp, number), fl) / Keep(Read(pp, number), fl)))
  ensures o.Done? ==> o.tab1.netContribution == (fl(fl(Read(pp, number).salB * Keep(Read(pp, number), fl)) - TotalCare(Read(pp, number), fl)) + 0.5).Floor && (o.tab1.verdicts.netPositive <==> fl(fl(Read(pp, number).salB * Keep(Read(pp, number), fl)) - TotalCare(Read(pp, number), fl)) >= 0.0)
  ensures o.Done? ==> o.tab1.householdNetBothWorking == (fl(fl(fl(Read(pp, number).salA + Read(pp, number).salB) * Keep(Read(pp, number), fl)) - TotalCare(Read(pp, number), fl)) + 0.5).Floor && o.tab1.householdNetOneStops == (fl(Read(pp, number).salA * Keep(Read(pp, number), fl)) + 0.5).Floor
  ensures o.Done? ==> o.tab1.netHouseholdGainFromBothWorking == (fl(fl(fl(fl(Read(pp, number).salA + Read(pp, number).salB) * Keep(Read(pp, number), fl)) - TotalCare(Read(pp, number), fl)) - fl(Read(pp, number).salA * Keep(Read(pp, number), fl))) + 0.5).Floor
  ensures o.Done? ==> o.tab2.directIncomeLost == (fl(fl(fl(Read(pp, number).sab * fl(Read(pp, number).red / 100.0)) / 12.0) * Read(pp, number).months) + 0.5).Floor
  ensures o.Done? ==> o.tab2.matchLost == (fl(Direct(Read(pp, number), fl) * fl(Read(pp, number).matchPct / 100.0)) + 0.5).Floor
  ensures o.Done? ==> o.tab2.opportunityCost10yr == (fl(Compound(fl(fl(Read(pp, number).months / 12.0) * AnnualCut(Read(pp, number), fl)), fl(1.0 + fl(Read(pp, number).growth / 100.0)), 10, fl) - Direct(Read(pp, number), fl)) + 0.5).Floor
  ensures o.Done? ==> o.tab2.totalTrueCost == (fl(fl(Direct(Read(pp, number), fl) + Match(Read(pp, number), fl)) + Opportunity(Read(pp, number), fl)) + 0.5).Floor && (o.tab2.verdicts.substantialCost <==> TrueCost(Read(pp, number), fl) > Read(pp, number).sab)
  ensures o.Done? ==> o.tab3.currentHousehold == (fl(Read(pp, number).aCur + Read(pp, number).bCur) + 0.5).Floor && o.tab3.newHousehold == (fl(Read(pp, number).aNew + Read(pp, number).bNew) + 0.5).Floor && o.tab3.nominalChange == (fl(NewPay(Read(pp, number), fl) - Current(Read(pp, number), fl)) + 0.5).Floor
  ensures o.Done? ==> o.tab3.nominalPct == (if Current(Read(pp, number), fl) != 0.0 then Some(fl(fl(Change(Read(pp, number), fl) / Current(Read(pp, number), fl)) * 100.0)) else Nil) && (o.tab3.verdicts.nominalGain <==> Change(Read(pp, number), fl) >= 0.0)
  ensures o.Done? ==> (o.tab3.colAdjustedChange.Some? <==> Read(pp, number).dest != 0.0 && Current(Read(pp, number), fl) != 0.0) && (o.tab3.colPct.Some? <==> o.tab3.colAdjustedChange.Some?)
  ensures o.Done? && o.tab3.colAdjustedChange.Some? && ColChange(Read(pp, number), fl).Some? ==> o.tab3.colAdjustedChange.x == (fl(fl(NewPay(Read(pp, number), fl) * fl(Read(pp, number).origin / Read(pp, number).dest)) - Current(Read(pp, number), fl)) + 0.5).Floor && o.tab3.colPct == Some(fl(fl(ColChange(Read(pp, number), fl).x / Current(Read(pp, number), fl)) * 100.0))
  ensures o.Done? && o.tab3.colAdjustedChange.Some? && ColChange(Read(pp, number), fl).Some? ==> o.tab3.verdicts.colGain == Some(ColChange(Read(pp, number), fl).x >= 0.0) && o.tab3.verdicts.colTrap == Some(Change(Read(pp, number), fl) > 0.0 && ColChange(Read(pp, number), fl).x < 0.0)
  ensures o.Done? ==> (o.tab3.breakEvenMonths.Some? <==> Read(pp, number).bNew < Read(pp, number).bCur) && (o.tab3.verdicts.partnerBCut <==> Read(pp, number).bNew < Read(pp, number).bCur) && (o.tab3.verdicts.partnerBNoJob <==> Read(pp, number).bNew == 0.0)
  ensures o.Done? && o.tab3.breakEvenMonths.Some? ==> o.tab3.breakEvenMonths.x == (fl(fl(fl(Read(pp, number).bCur - Read(pp, number).bNew) / 10000.0) * 3.0) + 0.5).Floor
  ensures o.Done? ==> o.warnings == o.tab1.flags + o.tab3.flags && o.tab2.flags == [] && o.asOf == AsOf(pp)
  ensures o.Done? ==> o.tab1.flags == (if Keep(Read(pp, number), fl) > 0.0 then [] else ["DIV_ZERO_GUARD"]) && o.tab3.flags == (if Current(Read(pp, number), fl) != 0.0 then [] else ["DIV_ZERO_GUARD"]) + (if o.tab3.colAdjustedChange.Some? then [] else ["DIV_ZERO_GUARD"])
{
  hide Compound, Tab1Of;
  var missing := MissingList(pp, number);
  MissingFacts(pp, number);
  if |missing| > 0 {
    return Refused("art-757-dual-career-household-optimizer", "refused", "required_input_missing", missing, AsOf(pp), ["REQUIRED_INPUT_MISSING"], true);
  }
  var i := Read(pp, number);
  if OutOfRange(i) { return Outside; }
  var t1 := Tab1Of(i, fl);
  Tab1Facts(pp, number, fl);
  var t2 := Tab2Of(i, fl);
  var t3 := Tab3Of(i, fl);
  o := Done("art-757-dual-career-household-optimizer", Source("AL-99", "#92", "92-dual-career-household-optimizer"), AsOf(pp), t1, t2, t3, t1.flags + t2.flags + t3.flags);
}
lemma Tab1Facts(pp: J, number: J -> Opt<real>, fl: real -> real)
  ensures Tab1Of(Read(pp, number), fl).flags == (if Keep(Read(pp, number), fl) > 0.0 then [] else ["DIV_ZERO_GUARD"])
  ensures Tab1Of(Read(pp, number), fl).totalChildcare == (fl(Read(pp, number).care * Trunc(Read(pp, number).kids) as real) + 0.5).Floor
  ensures (Tab1Of(Read(pp, number), fl).childcareBreakevenSalary.Nil? <==> fl(1.0 - fl(Read(pp, number).tax / 100.0)) <= 0.0) && (Tab1Of(Read(pp, number), fl).verdicts.belowBreakEven.Nil? <==> Tab1Of(Read(pp, number), fl).childcareBreakevenSalary.Nil?)
  ensures Keep(Read(pp, number), fl) > 0.0 ==> Tab1Of(Read(pp, number), fl).childcareBreakevenSalary == Some((fl(TotalCare(Read(pp, number), fl) / Keep(Read(pp, number), fl)) + 0.5).Floor) && Tab1Of(Read(pp, number), fl).verdicts.belowBreakEven == Some(Read(pp, number).salB < fl(TotalCare(Read(pp, number), fl) / Keep(Read(pp, number), fl)))
  ensures Tab1Of(Read(pp, number), fl).netContribution == (fl(fl(Read(pp, number).salB * Keep(Read(pp, number), fl)) - TotalCare(Read(pp, number), fl)) + 0.5).Floor && (Tab1Of(Read(pp, number), fl).verdicts.netPositive <==> fl(fl(Read(pp, number).salB * Keep(Read(pp, number), fl)) - TotalCare(Read(pp, number), fl)) >= 0.0)
  ensures Tab1Of(Read(pp, number), fl).householdNetBothWorking == (fl(fl(fl(Read(pp, number).salA + Read(pp, number).salB) * Keep(Read(pp, number), fl)) - TotalCare(Read(pp, number), fl)) + 0.5).Floor && Tab1Of(Read(pp, number), fl).householdNetOneStops == (fl(Read(pp, number).salA * Keep(Read(pp, number), fl)) + 0.5).Floor
  ensures Tab1Of(Read(pp, number), fl).netHouseholdGainFromBothWorking == (fl(fl(fl(fl(Read(pp, number).salA + Read(pp, number).salB) * Keep(Read(pp, number), fl)) - TotalCare(Read(pp, number), fl)) - fl(Read(pp, number).salA * Keep(Read(pp, number), fl))) + 0.5).Floor
{ }
lemma MissingFacts(pp: J, number: J -> Opt<real>)
  ensures var m := MissingList(pp, number);
    ("partnerASalary" in m <==> Missing(Get(pp, "partnerASalary"), number)) && ("partnerBSalary" in m <==> Missing(Get(pp, "partnerBSalary"), number))
    && ("sabbaticalSalary" in m <==> Missing(Get(pp, "sabbaticalSalary"), number)) && ("geoACurrentSalary" in m <==> Missing(Get(pp, "geoACurrentSalary"), number))
    && ("geoANewSalary" in m <==> Missing(Get(pp, "geoANewSalary"), number))
  ensures MissingList(pp, number) == [] <==> !Missing(Get(pp, "partnerASalary"), number) && !Missing(Get(pp, "partnerBSalary"), number) && !Missing(Get(pp, "sabbaticalSalary"), number) && !Missing(Get(pp, "geoACurrentSalary"), number) && !Missing(Get(pp, "geoANewSalary"), number)
{
  assert "partnerASalary"[7] != "partnerBSalary"[7]; assert "partnerASalary"[0] != "sabbaticalSalary"[0]; assert "partnerBSalary"[0] != "sabbaticalSalary"[0];
  assert |"geoACurrentSalary"| != |"geoANewSalary"|; assert "partnerASalary"[0] != "geoANewSalary"[0]; assert "sabbaticalSalary"[0] != "geoANewSalary"[0];
}

// ---------- examples, with a rounding that changes nothing ----------
function Same(x: real): real { x }
lemma ExampleRounding()
  ensures Round(2.5) == 3 && Round(-2.5) == -2 && Trunc(2.9) == 2 && Trunc(-2.9) == -2
  ensures Power(2.0, 3, Same) == 8.0 && Compound(1.0, 2.0, 3, Same) == 14.0
  ensures Huge(2000000000000000.0) && !Huge(1000000000000000.0) && !Huge(0.0) && Huge(0.0000000000000001)
{
  assert Power(2.0, 0, Same) == 1.0; assert Power(2.0, 1, Same) == 2.0; assert Power(2.0, 2, Same) == 4.0;
  assert Compound(1.0, 2.0, 1, Same) == 2.0; assert Compound(1.0, 2.0, 2, Same) == 6.0;
}
lemma ExampleDefaults()
  ensures Read(JO([], map[]), (v: J) => Nil) == In(0.0, 0.0, 28.0, 0.0, 1.0, 0.0, 100.0, 12.0, 4.0, 3.0, 0.0, 0.0, 0.0, 0.0, 100.0, 100.0)
  ensures Num(JS(" "), 7.0, (v: J) => Some(0.0)) == 7.0 && Num(JN, 7.0, (v: J) => Some(0.0)) == 7.0 && Missing(JS(" "), (v: J) => Some(0.0))
{ assert " "[0] == ' '; }

method AssertSpec(pp: J, number: J -> Opt<real>, fl: real -> real)
{
  hide *;
  var o := TwinCompute(pp, number, fl);
  assert o.Refused? <==> Missing(Get(pp, "partnerASalary"), number) || Missing(Get(pp, "partnerBSalary"), number) || Missing(Get(pp, "sabbaticalSalary"), number) || Missing(Get(pp, "geoACurrentSalary"), number) || Missing(Get(pp, "geoANewSalary"), number);
  assert o.Outside? <==> MissingList(pp, number) == [] && OutOfRange(Read(pp, number));
  assert !o.Outside? ==> o.tool_id == "art-757-dual-career-household-optimizer";
  assert o.Done? ==> o.apex_source == Source("AL-99", "#92", "92-dual-career-household-optimizer");
  assert o.Refused? ==> o.verdict == "refused" && o.refused_because == "required_input_missing" && o.manual_review_required && o.warnings == ["REQUIRED_INPUT_MISSING"];
  assert o.Refused? ==> ("partnerASalary" in o.missing_fields <==> Missing(Get(pp, "partnerASalary"), number)) && ("partnerBSalary" in o.missing_fields <==> Missing(Get(pp, "partnerBSalary"), number)) && ("sabbaticalSalary" in o.missing_fields <==> Missing(Get(pp, "sabbaticalSalary"), number)) && ("geoACurrentSalary" in o.missing_fields <==> Missing(Get(pp, "geoACurrentSalary"), number)) && ("geoANewSalary" in o.missing_fields <==> Missing(Get(pp, "geoANewSalary"), number));
  assert o.Done? ==> o.tab1.totalChildcare == (fl(Read(pp, number).care * Trunc(Read(pp, number).kids) as real) + 0.5).Floor;
  assert o.Done? ==> (o.tab1.childcareBreakevenSalary.Nil? <==> fl(1.0 - fl(Read(pp, number).tax / 100.0)) <= 0.0) && (o.tab1.verdicts.belowBreakEven.Nil? <==> o.tab1.childcareBreakevenSalary.Nil?);
  assert o.Done? && Keep(Read(pp, number), fl) > 0.0 ==> o.tab1.childcareBreakevenSalary == Some((fl(TotalCare(Read(pp, number), fl) / Keep(Read(pp, number), fl)) + 0.5).Floor) && o.tab1.verdicts.belowBreakEven == Some(Read(pp, number).salB < fl(TotalCare(Read(pp, number), fl) / Keep(Read(pp, number), fl)));
  assert o.Done? ==> o.tab1.netContribution == (fl(fl(Read(pp, number).salB * Keep(Read(pp, number), fl)) - TotalCare(Read(pp, number), fl)) + 0.5).Floor && (o.tab1.verdicts.netPositive <==> fl(fl(Read(pp, number).salB * Keep(Read(pp, number), fl)) - TotalCare(Read(pp, number), fl)) >= 0.0);
  assert o.Done? ==> o.tab1.householdNetBothWorking == (fl(fl(fl(Read(pp, number).salA + Read(pp, number).salB) * Keep(Read(pp, number), fl)) - TotalCare(Read(pp, number), fl)) + 0.5).Floor && o.tab1.householdNetOneStops == (fl(Read(pp, number).salA * Keep(Read(pp, number), fl)) + 0.5).Floor;
  assert o.Done? ==> o.tab1.netHouseholdGainFromBothWorking == (fl(fl(fl(fl(Read(pp, number).salA + Read(pp, number).salB) * Keep(Read(pp, number), fl)) - TotalCare(Read(pp, number), fl)) - fl(Read(pp, number).salA * Keep(Read(pp, number), fl))) + 0.5).Floor;
  assert o.Done? ==> o.tab2.directIncomeLost == (fl(fl(fl(Read(pp, number).sab * fl(Read(pp, number).red / 100.0)) / 12.0) * Read(pp, number).months) + 0.5).Floor;
  assert o.Done? ==> o.tab2.matchLost == (fl(Direct(Read(pp, number), fl) * fl(Read(pp, number).matchPct / 100.0)) + 0.5).Floor;
  assert o.Done? ==> o.tab2.opportunityCost10yr == (fl(Compound(fl(fl(Read(pp, number).months / 12.0) * AnnualCut(Read(pp, number), fl)), fl(1.0 + fl(Read(pp, number).growth / 100.0)), 10, fl) - Direct(Read(pp, number), fl)) + 0.5).Floor;
  assert o.Done? ==> o.tab2.totalTrueCost == (fl(fl(Direct(Read(pp, number), fl) + Match(Read(pp, number), fl)) + Opportunity(Read(pp, number), fl)) + 0.5).Floor && (o.tab2.verdicts.substantialCost <==> TrueCost(Read(pp, number), fl) > Read(pp, number).sab);
  assert o.Done? ==> o.tab3.currentHousehold == (fl(Read(pp, number).aCur + Read(pp, number).bCur) + 0.5).Floor && o.tab3.newHousehold == (fl(Read(pp, number).aNew + Read(pp, number).bNew) + 0.5).Floor && o.tab3.nominalChange == (fl(NewPay(Read(pp, number), fl) - Current(Read(pp, number), fl)) + 0.5).Floor;
  assert o.Done? ==> o.tab3.nominalPct == (if Current(Read(pp, number), fl) != 0.0 then Some(fl(fl(Change(Read(pp, number), fl) / Current(Read(pp, number), fl)) * 100.0)) else Nil) && (o.tab3.verdicts.nominalGain <==> Change(Read(pp, number), fl) >= 0.0);
  assert o.Done? ==> (o.tab3.colAdjustedChange.Some? <==> Read(pp, number).dest != 0.0 && Current(Read(pp, number), fl) != 0.0) && (o.tab3.colPct.Some? <==> o.tab3.colAdjustedChange.Some?);
  assert o.Done? && o.tab3.colAdjustedChange.Some? && ColChange(Read(pp, number), fl).Some? ==> o.tab3.colAdjustedChange.x == (fl(fl(NewPay(Read(pp, number), fl) * fl(Read(pp, number).origin / Read(pp, number).dest)) - Current(Read(pp, number), fl)) + 0.5).Floor && o.tab3.colPct == Some(fl(fl(ColChange(Read(pp, number), fl).x / Current(Read(pp, number), fl)) * 100.0));
  assert o.Done? && o.tab3.colAdjustedChange.Some? && ColChange(Read(pp, number), fl).Some? ==> o.tab3.verdicts.colGain == Some(ColChange(Read(pp, number), fl).x >= 0.0) && o.tab3.verdicts.colTrap == Some(Change(Read(pp, number), fl) > 0.0 && ColChange(Read(pp, number), fl).x < 0.0);
  assert o.Done? ==> (o.tab3.breakEvenMonths.Some? <==> Read(pp, number).bNew < Read(pp, number).bCur) && (o.tab3.verdicts.partnerBCut <==> Read(pp, number).bNew < Read(pp, number).bCur) && (o.tab3.verdicts.partnerBNoJob <==> Read(pp, number).bNew == 0.0);
  assert o.Done? && o.tab3.breakEvenMonths.Some? ==> o.tab3.breakEvenMonths.x == (fl(fl(fl(Read(pp, number).bCur - Read(pp, number).bNew) / 10000.0) * 3.0) + 0.5).Floor;
  assert o.Done? ==> o.warnings == o.tab1.flags + o.tab3.flags && o.tab2.flags == [] && o.asOf == AsOf(pp);
  assert o.Done? ==> o.tab1.flags == (if Keep(Read(pp, number), fl) > 0.0 then [] else ["DIV_ZERO_GUARD"]) && o.tab3.flags == (if Current(Read(pp, number), fl) != 0.0 then [] else ["DIV_ZERO_GUARD"]) + (if o.tab3.colAdjustedChange.Some? then [] else ["DIV_ZERO_GUARD"]);
}
