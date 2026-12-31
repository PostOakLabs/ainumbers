// art-425-large-exposures-limit-check -- Dafny model of compute() output_payload.
// Large exposures limit check: per-item gross exposure net of eligible CRM,
// connected-group rollup, 25% general / 15% GSIB-to-GSIB limit against Tier 1 capital.

datatype Val = VNum(r: real) | VNaN | VInf | VNegInf | VMissing | VNull | VStr(s: string) | VOther

datatype ItemIn = ItemIn(
  gross: Val,
  crmEligible: bool,
  crmValue: Val
)

datatype ItemListIn = NoItems | SomeItems(items: seq<ItemIn>)

datatype CpIn = CpIn(
  cpId: Val,
  cpName: Val,
  groupId: Val,
  isGsib: bool,
  exposures: ItemListIn
)

datatype CpListIn = NoCps | SomeCps(cps: seq<CpIn>)

datatype Inputs = Inputs(
  tier1: Val,
  callerIsGsib: bool,
  counterparties: CpListIn
)

datatype OptStr = OSNone | OSSome(s: string)
datatype OptReal = ORNone | ORSome(r: real)

datatype CpOut = CpOut(
  counterparty_id: string,
  counterparty_name: string,
  connected_group_id: OptStr,
  is_gsib: bool,
  net_exposure_total_musd: real
)

datatype GroupOut = GroupOut(
  group_id: OptStr,
  is_connected_group: bool,
  member_counterparty_ids: seq<string>,
  gsib_to_gsib: bool,
  applicable_limit_pct: int,
  applicable_limit_musd: real,
  net_exposure_total_musd: real,
  exposure_pct_of_tier1: OptReal,
  breached: bool
)

datatype Result = Result(
  tier1_capital_musd: real,
  caller_is_gsib: bool,
  counterparties: seq<CpOut>,
  groups: seq<GroupOut>,
  breach_list: seq<GroupOut>,
  regulatory_basis: string,
  note: string
)

// ---- small conversion / rounding helpers ----

// Math.round(v * 100) / 100 on an exact value (Math.round(x) = floor(x + 0.5)).
function R2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }

// safeNum(v, 0): a tagged value is a finite number only when it is VNum.
function NumVal(v: Val): real { if v.VNum? then v.r else 0.0 }

// Math.max(0, safeNum(v, 0)).
function NonNeg(v: Val): real {
  var n := NumVal(v);
  if n > 0.0 then n else 0.0
}

// String-ish field normalized with `|| ''`.
function EmptyStr(v: Val): string { if v.VStr? then v.s else "" }

// Connected group id normalized with `|| null` (present only when a non-empty string).
function GroupIdOf(cp: CpIn): OptStr {
  if cp.groupId.VStr? && |cp.groupId.s| > 0 then OSSome(cp.groupId.s) else OSNone
}

// Group key: connected group id, else the single-counterparty key.
function KeyOf(cp: CpIn): string {
  match GroupIdOf(cp)
  case OSSome(s) => s
  case OSNone => "__single__:" + EmptyStr(cp.cpId)
}

// ---- item and counterparty net-exposure rules ----

// Eligible CRM value before the cap by gross: max(0, safeNum(crm_value_musd, 0)) when eligible.
function ItemCrmRaw(it: ItemIn): real {
  if it.crmEligible then NonNeg(it.crmValue) else 0.0
}

// CRM used for the item: min(crm raw, gross).
function ItemCrmUsed(it: ItemIn): real {
  var g := NonNeg(it.gross);
  var c := ItemCrmRaw(it);
  if c < g then c else g
}

// Net exposure of one item: gross - min(crm, gross).
function ItemNet(it: ItemIn): real {
  NonNeg(it.gross) - ItemCrmUsed(it)
}

// One item's net exposure rounded to 2 decimals (the sum uses the rounded items).
function ItemNetR(it: ItemIn): real { R2(ItemNet(it)) }

// Sum of the rounded item nets of a list of exposures.
function SumItemNets(items: seq<ItemIn>): real {
  if |items| == 0 then 0.0
  else ItemNetR(items[0]) + SumItemNets(items[1..])
}

// arr() on the exposures field: a non-array arrives tagged NoItems.
function ItemsOf(cp: CpIn): seq<ItemIn> {
  if cp.exposures.SomeItems? then cp.exposures.items else []
}

// arr() on the counterparties field: a non-array arrives tagged NoCps.
function CpsOf(inp: Inputs): seq<CpIn> {
  if inp.counterparties.SomeCps? then inp.counterparties.cps else []
}

// Counterparty net exposure before the final rounding.
function CpNetRaw(cp: CpIn): real { SumItemNets(ItemsOf(cp)) }

// Sum of counterparty net totals over a list (each already rounded to 2 decimals).
function SumCpNets(cps: seq<CpIn>): real {
  if |cps| == 0 then 0.0
  else R2(CpNetRaw(cps[0])) + SumCpNets(cps[1..])
}

// ---- grouping rules ----

// Remove every counterparty with this group key, keeping order.
function DropKey(cps: seq<CpIn>, key: string): seq<CpIn>
  decreases |cps|
  ensures |DropKey(cps, key)| <= |cps|
{
  if |cps| == 0 then []
  else if KeyOf(cps[0]) == key then DropKey(cps[1..], key)
  else [cps[0]] + DropKey(cps[1..], key)
}

// Group keys in order of first appearance.
function GroupKeys(cps: seq<CpIn>): seq<string>
  decreases |cps|
{
  if |cps| == 0 then []
  else
    var k := KeyOf(cps[0]);
    [k] + GroupKeys(DropKey(cps[1..], k))
}

// All counterparties that belong to a key, in input order.
function ForKey(cps: seq<CpIn>, key: string): seq<CpIn> {
  if |cps| == 0 then []
  else if KeyOf(cps[0]) == key then [cps[0]] + ForKey(cps[1..], key)
  else ForKey(cps[1..], key)
}

// Member counterparty ids of a group, in input order.
function MemberIdsForKey(cps: seq<CpIn>, key: string): seq<string> {
  var f := ForKey(cps, key);
  seq(|f|, i requires 0 <= i < |f| => EmptyStr(f[i].cpId))
}

// True when any member of the group is a GSIB.
function GroupHasGsib(cps: seq<CpIn>, key: string): bool {
  exists i :: 0 <= i < |ForKey(cps, key)| && ForKey(cps, key)[i].isGsib
}

// Group net exposure before the final rounding: sum of member counterparty totals.
function GroupNet(cps: seq<CpIn>, key: string): real {
  SumCpNets(ForKey(cps, key))
}

// The group id stored on a group: the first member's connected group id (null for a standalone group).
function GroupIdAt(cps: seq<CpIn>, key: string): OptStr {
  if |ForKey(cps, key)| == 0 then OSNone
  else GroupIdOf(ForKey(cps, key)[0])
}

// Breach list: the breached group results, in group order.
function FilterBreached(gs: seq<GroupOut>): seq<GroupOut> {
  if |gs| == 0 then []
  else if gs[0].breached then [gs[0]] + FilterBreached(gs[1..])
  else FilterBreached(gs[1..])
}

function RegulatoryBasis(): string {
  "Basel III large exposures framework (BCBS 283); U.S. single-counterparty credit limits (Regulation YY, 12 CFR 252 Subpart H): 25% of Tier 1 capital general limit, 15% for GSIB-to-GSIB exposures."
}

function NoteText(): string {
  "Deterministic point calculation from caller-supplied gross exposure, eligible CRM, and connected-group rollup for a single reporting date."
}

method TwinCompute(inp: Inputs) returns (o: Result)
  ensures o.tier1_capital_musd == R2(NonNeg(inp.tier1))
  ensures o.caller_is_gsib == inp.callerIsGsib
  ensures var cps := CpsOf(inp); |o.counterparties| == |cps|
  ensures var cps := CpsOf(inp); forall i :: 0 <= i < |cps| ==>
    o.counterparties[i].counterparty_id == EmptyStr(cps[i].cpId)
  ensures var cps := CpsOf(inp); forall i :: 0 <= i < |cps| ==>
    o.counterparties[i].counterparty_name == EmptyStr(cps[i].cpName)
  ensures var cps := CpsOf(inp); forall i :: 0 <= i < |cps| ==>
    o.counterparties[i].connected_group_id == GroupIdOf(cps[i])
  ensures var cps := CpsOf(inp); forall i :: 0 <= i < |cps| ==>
    o.counterparties[i].is_gsib == cps[i].isGsib
  ensures var cps := CpsOf(inp); forall i :: 0 <= i < |cps| ==>
    o.counterparties[i].net_exposure_total_musd == R2(CpNetRaw(cps[i]))
  ensures var cps := CpsOf(inp); var ks := GroupKeys(cps); |o.groups| == |ks|
  ensures var cps := CpsOf(inp); var ks := GroupKeys(cps); forall k :: 0 <= k < |ks| ==>
    o.groups[k].group_id == GroupIdAt(cps, ks[k])
  ensures var cps := CpsOf(inp); var ks := GroupKeys(cps); forall k :: 0 <= k < |ks| ==>
    o.groups[k].is_connected_group == (GroupIdAt(cps, ks[k]).OSSome?)
  ensures var cps := CpsOf(inp); var ks := GroupKeys(cps); forall k :: 0 <= k < |ks| ==>
    o.groups[k].member_counterparty_ids == MemberIdsForKey(cps, ks[k])
  ensures var cps := CpsOf(inp); var ks := GroupKeys(cps); forall k :: 0 <= k < |ks| ==>
    o.groups[k].gsib_to_gsib == (inp.callerIsGsib && GroupHasGsib(cps, ks[k]))
  ensures var cps := CpsOf(inp); var ks := GroupKeys(cps); forall k :: 0 <= k < |ks| ==>
    o.groups[k].applicable_limit_pct == (if o.groups[k].gsib_to_gsib then 15 else 25)
  ensures var cps := CpsOf(inp); var ks := GroupKeys(cps); forall k :: 0 <= k < |ks| ==>
    o.groups[k].applicable_limit_musd == R2(NonNeg(inp.tier1) * (if o.groups[k].gsib_to_gsib then 15.0 else 25.0) / 100.0)
  ensures var cps := CpsOf(inp); var ks := GroupKeys(cps); forall k :: 0 <= k < |ks| ==>
    o.groups[k].net_exposure_total_musd == R2(GroupNet(cps, ks[k]))
  ensures var cps := CpsOf(inp); var ks := GroupKeys(cps); forall k :: 0 <= k < |ks| ==>
    o.groups[k].exposure_pct_of_tier1 == (if NonNeg(inp.tier1) > 0.0 then ORSome(R2(GroupNet(cps, ks[k]) / NonNeg(inp.tier1) * 100.0)) else ORNone)
  ensures var cps := CpsOf(inp); var ks := GroupKeys(cps); forall k :: 0 <= k < |ks| ==>
    o.groups[k].breached == (NonNeg(inp.tier1) > 0.0 && R2(GroupNet(cps, ks[k]) / NonNeg(inp.tier1) * 100.0) > (if o.groups[k].gsib_to_gsib then 15.0 else 25.0))
  ensures o.breach_list == FilterBreached(o.groups)
  ensures o.regulatory_basis == RegulatoryBasis()
  ensures o.note == NoteText()
{
  var cps := CpsOf(inp);
  var t1 := NonNeg(inp.tier1);
  var cpOut := seq(|cps|, i requires 0 <= i < |cps| => CpOut(
    EmptyStr(cps[i].cpId),
    EmptyStr(cps[i].cpName),
    GroupIdOf(cps[i]),
    cps[i].isGsib,
    R2(CpNetRaw(cps[i]))));
  var ks := GroupKeys(cps);
  var grps := seq(|ks|, k requires 0 <= k < |ks| =>
    (var key := ks[k];
     var gid := GroupIdAt(cps, key);
     var gs := inp.callerIsGsib && GroupHasGsib(cps, key);
     var raw := GroupNet(cps, key);
     GroupOut(
       gid,
       gid.OSSome?,
       MemberIdsForKey(cps, key),
       gs,
       if gs then 15 else 25,
       R2(t1 * (if gs then 15.0 else 25.0) / 100.0),
       R2(raw),
       if t1 > 0.0 then ORSome(R2(raw / t1 * 100.0)) else ORNone,
       t1 > 0.0 && R2(raw / t1 * 100.0) > (if gs then 15.0 else 25.0))));
  o := Result(R2(t1), inp.callerIsGsib, cpOut, grps, FilterBreached(grps), RegulatoryBasis(), NoteText());
}

method TwinComputeFull(inp: Inputs) returns (o: Result) {
  o := TwinCompute(inp);
}

method AssertSpec(inp: Inputs)
{
  hide *;
  var o := TwinCompute(inp);
  assert o.tier1_capital_musd == R2(NonNeg(inp.tier1));
  assert o.caller_is_gsib == inp.callerIsGsib;
  assert var cps := CpsOf(inp); |o.counterparties| == |cps|;
  assert var cps := CpsOf(inp); forall i :: 0 <= i < |cps| ==>
    o.counterparties[i].counterparty_id == EmptyStr(cps[i].cpId);
  assert var cps := CpsOf(inp); forall i :: 0 <= i < |cps| ==>
    o.counterparties[i].counterparty_name == EmptyStr(cps[i].cpName);
  assert var cps := CpsOf(inp); forall i :: 0 <= i < |cps| ==>
    o.counterparties[i].connected_group_id == GroupIdOf(cps[i]);
  assert var cps := CpsOf(inp); forall i :: 0 <= i < |cps| ==>
    o.counterparties[i].is_gsib == cps[i].isGsib;
  assert var cps := CpsOf(inp); forall i :: 0 <= i < |cps| ==>
    o.counterparties[i].net_exposure_total_musd == R2(CpNetRaw(cps[i]));
  assert var cps := CpsOf(inp); var ks := GroupKeys(cps); |o.groups| == |ks|;
  assert var cps := CpsOf(inp); var ks := GroupKeys(cps); forall k :: 0 <= k < |ks| ==>
    o.groups[k].group_id == GroupIdAt(cps, ks[k]);
  assert var cps := CpsOf(inp); var ks := GroupKeys(cps); forall k :: 0 <= k < |ks| ==>
    o.groups[k].is_connected_group == (GroupIdAt(cps, ks[k]).OSSome?);
  assert var cps := CpsOf(inp); var ks := GroupKeys(cps); forall k :: 0 <= k < |ks| ==>
    o.groups[k].member_counterparty_ids == MemberIdsForKey(cps, ks[k]);
  assert var cps := CpsOf(inp); var ks := GroupKeys(cps); forall k :: 0 <= k < |ks| ==>
    o.groups[k].gsib_to_gsib == (inp.callerIsGsib && GroupHasGsib(cps, ks[k]));
  assert var cps := CpsOf(inp); var ks := GroupKeys(cps); forall k :: 0 <= k < |ks| ==>
    o.groups[k].applicable_limit_pct == (if o.groups[k].gsib_to_gsib then 15 else 25);
  assert var cps := CpsOf(inp); var ks := GroupKeys(cps); forall k :: 0 <= k < |ks| ==>
    o.groups[k].applicable_limit_musd == R2(NonNeg(inp.tier1) * (if o.groups[k].gsib_to_gsib then 15.0 else 25.0) / 100.0);
  assert var cps := CpsOf(inp); var ks := GroupKeys(cps); forall k :: 0 <= k < |ks| ==>
    o.groups[k].net_exposure_total_musd == R2(GroupNet(cps, ks[k]));
  assert var cps := CpsOf(inp); var ks := GroupKeys(cps); forall k :: 0 <= k < |ks| ==>
    o.groups[k].exposure_pct_of_tier1 == (if NonNeg(inp.tier1) > 0.0 then ORSome(R2(GroupNet(cps, ks[k]) / NonNeg(inp.tier1) * 100.0)) else ORNone);
  assert var cps := CpsOf(inp); var ks := GroupKeys(cps); forall k :: 0 <= k < |ks| ==>
    o.groups[k].breached == (NonNeg(inp.tier1) > 0.0 && R2(GroupNet(cps, ks[k]) / NonNeg(inp.tier1) * 100.0) > (if o.groups[k].gsib_to_gsib then 15.0 else 25.0));
  assert o.breach_list == FilterBreached(o.groups);
  assert o.regulatory_basis == RegulatoryBasis();
  assert o.note == NoteText();
}

// ---- concrete example inputs (published fixtures) ----

function ExampleCps1(): seq<CpIn> {
  [CpIn(VStr("cp-A"), VStr("Standalone Corp A"), VNull, false, SomeItems([ItemIn(VNum(2000.0), true, VNum(400.0))])),
   CpIn(VStr("cp-B"), VStr("Group B Sub 1"), VStr("grp1"), false, SomeItems([ItemIn(VNum(1000.0), false, VNum(0.0))])),
   CpIn(VStr("cp-C"), VStr("Group B Sub 2"), VStr("grp1"), false, SomeItems([ItemIn(VNum(800.0), true, VNum(300.0))]))]
}

function ExampleCps2(): seq<CpIn> {
  [CpIn(VStr("cp-D"), VStr("Standalone Corp D"), VNull, false, SomeItems([ItemIn(VNum(1600.0), false, VNum(0.0))]))]
}

function ExampleCps3(): seq<CpIn> {
  [CpIn(VStr("cp-G1"), VStr("GSIB Group Member 1"), VStr("grp-gsib"), true, SomeItems([ItemIn(VNum(700.0), false, VNum(0.0))])),
   CpIn(VStr("cp-G2"), VStr("GSIB Group Member 2"), VStr("grp-gsib"), true, SomeItems([ItemIn(VNum(600.0), false, VNum(0.0))]))]
}

// Vector 1: standalone + connected group, both under the 25% limit.
lemma ExampleVector1()
  ensures var cps := ExampleCps1();
    GroupKeys(cps) == ["__single__:cp-A", "grp1"]
  ensures var cps := ExampleCps1();
    R2(CpNetRaw(cps[0])) == 1600.0 && R2(CpNetRaw(cps[1])) == 1000.0 && R2(CpNetRaw(cps[2])) == 500.0
  ensures var cps := ExampleCps1();
    MemberIdsForKey(cps, "grp1") == ["cp-B", "cp-C"] && GroupHasGsib(cps, "grp1") == false
  ensures var cps := ExampleCps1();
    R2(GroupNet(cps, "grp1")) == 1500.0 && R2(GroupNet(cps, "__single__:cp-A")) == 1600.0
  ensures var cps := ExampleCps1();
    GroupIdAt(cps, "grp1") == OSSome("grp1") && GroupIdAt(cps, "__single__:cp-A") == OSNone
{
  var cps := ExampleCps1();
  assert KeyOf(cps[0]) == "__single__:cp-A";
  assert KeyOf(cps[1]) == "grp1" && KeyOf(cps[2]) == "grp1";
  assert DropKey(cps[1..], "__single__:cp-A") == cps[1..];
  assert GroupKeys(cps[1..]) == ["grp1"];
  calc {
    GroupKeys(cps);
    [KeyOf(cps[0])] + GroupKeys(DropKey(cps[1..], KeyOf(cps[0])));
    ["__single__:cp-A"] + GroupKeys(cps[1..]);
    ["__single__:cp-A"] + ["grp1"];
    ["__single__:cp-A", "grp1"];
  }
  assert MemberIdsForKey(cps, "grp1") == ["cp-B", "cp-C"];
  assert R2(GroupNet(cps, "grp1")) == 1500.0;
  assert R2(GroupNet(cps, "__single__:cp-A")) == 1600.0;
}

// Vector 2: a single non-GSIB counterparty breaches the 25% general limit at $5000M Tier 1.
lemma ExampleVector2()
  ensures var cps := ExampleCps2();
    GroupKeys(cps) == ["__single__:cp-D"] && R2(GroupNet(cps, "__single__:cp-D")) == 1600.0
  ensures var cps := ExampleCps2();
    R2(1600.0 / 5000.0 * 100.0) == 32.0 && R2(1600.0 / 5000.0 * 100.0) > 25.0
  ensures R2(5000.0 * 25.0 / 100.0) == 1250.0
{
  var cps := ExampleCps2();
  assert KeyOf(cps[0]) == "__single__:cp-D";
  calc {
    GroupKeys(cps);
    [KeyOf(cps[0])] + GroupKeys(DropKey(cps[1..], KeyOf(cps[0])));
    ["__single__:cp-D"] + GroupKeys([]);
    ["__single__:cp-D"];
  }
  assert R2(GroupNet(cps, "__single__:cp-D")) == 1600.0;
}

// Vector 3: GSIB connected-group rollup crosses 15% only after the two members are combined.
lemma ExampleVector3()
  ensures var cps := ExampleCps3();
    GroupKeys(cps) == ["grp-gsib"] && MemberIdsForKey(cps, "grp-gsib") == ["cp-G1", "cp-G2"]
  ensures var cps := ExampleCps3();
    GroupHasGsib(cps, "grp-gsib") == true && R2(GroupNet(cps, "grp-gsib")) == 1300.0
  ensures var cps := ExampleCps3();
    R2(CpNetRaw(cps[0])) == 700.0 && R2(CpNetRaw(cps[1])) == 600.0
  ensures R2(1300.0 / 8000.0 * 100.0) == 16.25 && R2(1300.0 / 8000.0 * 100.0) > 15.0
  ensures R2(700.0 / 8000.0 * 100.0) == 8.75 && R2(600.0 / 8000.0 * 100.0) == 7.5
  ensures R2(8000.0 * 15.0 / 100.0) == 1200.0
{
  var cps := ExampleCps3();
  assert ForKey(cps, "grp-gsib") == cps;
  assert ForKey(cps, "grp-gsib")[0].isGsib;
  assert GroupHasGsib(cps, "grp-gsib");
  assert R2(GroupNet(cps, "grp-gsib")) == 1300.0;
  assert MemberIdsForKey(cps, "grp-gsib") == ["cp-G1", "cp-G2"];
  assert R2(CpNetRaw(cps[0])) == 700.0 && R2(CpNetRaw(cps[1])) == 600.0;
}

// Vector 3 through the full method: one breached rolled-up group at the 15% limit.
method ExampleBreachCheck() returns (o: Result)
  ensures |o.groups| == 1 && o.groups[0].gsib_to_gsib && o.groups[0].applicable_limit_pct == 15
    && o.groups[0].applicable_limit_musd == 1200.0 && o.groups[0].net_exposure_total_musd == 1300.0
    && o.groups[0].exposure_pct_of_tier1 == ORSome(16.25) && o.groups[0].breached
    && |o.breach_list| == 1 && o.breach_list[0].breached
    && |o.counterparties| == 2 && o.counterparties[0].net_exposure_total_musd == 700.0
    && o.counterparties[1].net_exposure_total_musd == 600.0
{
  o := TwinCompute(Inputs(VNum(8000.0), true, SomeCps(ExampleCps3())));
}
