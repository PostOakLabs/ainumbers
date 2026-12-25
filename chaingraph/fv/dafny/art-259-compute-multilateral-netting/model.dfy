datatype Entity = Entity(id: int, name: int, key: int)
datatype Entry = Entry(id: int, amount: real)
datatype Party = Party(id: int, owed: real)
datatype Leg = Leg(from_entity: int, to_entity: int, amount: real, currency: seq<char>)
datatype EntityNet = EntityNet(entity_id: int, entity_name: int, net_amount: real, currency: seq<char>, role: seq<char>)
datatype Out = Out(
  entity_count: int, gross_count: int, net_count: int, wire_count_savings: int,
  wire_count_savings_pct: real, gross_volume: real, net_volume: real, netting_efficiency_pct: real,
  entity_net_positions: seq<EntityNet>, settlement_legs: seq<Leg>, base_currency: seq<char>,
  table_version: seq<char>, table_source: seq<char>, regulatory_basis: seq<char>,
  pii_note: seq<char>, not_legal_advice: seq<char>, anchor_surface: seq<char>
)

function Round0I(v: real): int { (v + 0.5).Floor }
function Round4(v: real): real { (Round0I(v * 10000.0) as real) / 10000.0 }
function Round2(v: real): real { (Round0I(v * 100.0) as real) / 100.0 }
function MinReal(a: real, b: real): real { if a <= b then a else b }
function MaxInt(a: int, b: int): int { if a >= b then a else b }

function HasIdPrefix(es: seq<Entity>, id: int, i: int): bool
  requires 0 <= i <= |es|
  decreases i
{
  if i == 0 then false else es[i - 1].key == id || HasIdPrefix(es, id, i - 1)
}
function InitNetAt(es: seq<Entity>, i: int): seq<Entry>
  requires 0 <= i <= |es|
  decreases |es| - i
{
  if i >= |es| then []
  else (if HasIdPrefix(es, es[i].key, i) then [] else [Entry(es[i].key, 0.0)]) + InitNetAt(es, i + 1)
}
function InitNet(es: seq<Entity>): seq<Entry> { InitNetAt(es, 0) }

function HasNetAt(mp: seq<Entry>, id: int, i: int): bool
  requires 0 <= i <= |mp|
  decreases |mp| - i
{
  if i >= |mp| then false else mp[i].id == id || HasNetAt(mp, id, i + 1)
}
function HasNet(mp: seq<Entry>, id: int): bool { HasNetAt(mp, id, 0) }
function GetNetAt(mp: seq<Entry>, id: int, i: int): real
  requires 0 <= i <= |mp|
  decreases |mp| - i
{
  if i >= |mp| then 0.0 else if mp[i].id == id then mp[i].amount else GetNetAt(mp, id, i + 1)
}
function GetNet(mp: seq<Entry>, id: int): real { GetNetAt(mp, id, 0) }
function SetNetAt(mp: seq<Entry>, id: int, val: real, i: int): seq<Entry>
  requires 0 <= i <= |mp|
  decreases |mp| - i
{
  if i >= |mp| then [Entry(id, val)]
  else if mp[i].id == id then mp[i := Entry(id, val)]
  else [mp[i]] + SetNetAt(mp, id, val, i + 1)
}
function SetNet(mp: seq<Entry>, id: int, val: real): seq<Entry> { SetNetAt(mp, id, val, 0) }

function PayersAt(es: seq<Entity>, mp: seq<Entry>, i: int): seq<Party>
  requires 0 <= i <= |es|
  decreases |es| - i
{
  if i >= |es| then []
  else var net := GetNet(mp, es[i].key);
       (if net < 0.0 then [Party(es[i].id, -net)] else []) + PayersAt(es, mp, i + 1)
}
function ReceiversAt(es: seq<Entity>, mp: seq<Entry>, i: int): seq<Party>
  requires 0 <= i <= |es|
  decreases |es| - i
{
  if i >= |es| then []
  else var net := GetNet(mp, es[i].key);
       (if net > 0.0 then [Party(es[i].id, net)] else []) + ReceiversAt(es, mp, i + 1)
}
function Payers(es: seq<Entity>, mp: seq<Entry>): seq<Party> { PayersAt(es, mp, 0) }
function Receivers(es: seq<Entity>, mp: seq<Entry>): seq<Party> { ReceiversAt(es, mp, 0) }
function OwedAt(ps: seq<Party>, i: int): seq<real>
  requires 0 <= i <= |ps|
  decreases |ps| - i
{
  if i >= |ps| then [] else [ps[i].owed] + OwedAt(ps, i + 1)
}
function OwedSeq(ps: seq<Party>): seq<real> { OwedAt(ps, 0) }

function SettleAt(ps: seq<Party>, rs: seq<Party>, pr: seq<real>, rr: seq<real>,
                  pi: int, ri: int, base: seq<char>, acc: seq<Leg>): seq<Leg>
  requires 0 <= pi <= |ps| && 0 <= ri <= |rs|
  decreases (|ps| - pi) + (|rs| - ri)
{
  if pi >= |ps| || ri >= |rs| || pi >= |pr| || ri >= |rr| then acc
  else
    var settle := MinReal(pr[pi], rr[ri]);
    var acc2 := if settle > 0.001 then acc + [Leg(ps[pi].id, rs[ri].id, Round4(settle), base)] else acc;
    if pr[pi] <= rr[ri] then
      var pr2 := pr[pi := Round4(pr[pi] - settle)];
      var rr2 := rr[ri := Round4(rr[ri] - settle)];
      var pi2 := if pr2[pi] < 0.001 then pi + 1 else pi;
      var ri2 := if rr2[ri] < 0.001 then ri + 1 else ri;
      SettleAt(ps, rs, pr2, rr2, pi2, ri2, base, acc2)
    else
      var pr2 := pr[pi := Round4(pr[pi] - settle)];
      var rr2 := rr[ri := Round4(rr[ri] - settle)];
      var pi2 := if pr2[pi] < 0.001 then pi + 1 else pi;
      var ri2 := if rr2[ri] < 0.001 then ri + 1 else ri;
      SettleAt(ps, rs, pr2, rr2, pi2, ri2, base, acc2)
}
function SettlementLegs(es: seq<Entity>, mp: seq<Entry>, base: seq<char>): seq<Leg>
{
  var ps := Payers(es, mp);
  var rs := Receivers(es, mp);
  SettleAt(ps, rs, OwedSeq(ps), OwedSeq(rs), 0, 0, base, [])
}

function GrossVolumeAt(gs: seq<real>, i: int, acc: real): real
  requires 0 <= i <= |gs|
  decreases |gs| - i
{
  if i >= |gs| then Round4(acc) else GrossVolumeAt(gs, i + 1, acc + gs[i])
}
function GrossVolume(gs: seq<real>): real { GrossVolumeAt(gs, 0, 0.0) }
function NetVolumeAt(ls: seq<Leg>, i: int, acc: real): real
  requires 0 <= i <= |ls|
  decreases |ls| - i
{
  if i >= |ls| then Round4(acc) else NetVolumeAt(ls, i + 1, acc + ls[i].amount)
}
function NetVolume(ls: seq<Leg>): real { NetVolumeAt(ls, 0, 0.0) }
function WirePct(grossCount: int, savings: int): real
{
  if grossCount > 0 then Round2((savings as real) / (grossCount as real) * 100.0) else 0.0
}
function Efficiency(grossVolume: real, netVolume: real): real
{
  if grossVolume > 0.0 then Round2((1.0 - netVolume / grossVolume) * 100.0) else 0.0
}
function RoleOf(net: real): seq<char>
{
  if net > 0.001 then "RECEIVER" else if net < -0.001 then "PAYER" else "FLAT"
}
function EntityRowsAt(es: seq<Entity>, mp: seq<Entry>, base: seq<char>, i: int): seq<EntityNet>
  requires 0 <= i <= |es|
  decreases |es| - i
{
  if i >= |es| then []
  else var net := GetNet(mp, es[i].key);
       [EntityNet(es[i].id, es[i].name, net, base, RoleOf(net))] + EntityRowsAt(es, mp, base, i + 1)
}
function EntityRows(es: seq<Entity>, mp: seq<Entry>, base: seq<char>): seq<EntityNet> { EntityRowsAt(es, mp, base, 0) }

function TableVersion(): seq<char> { "MULTILATERAL-NETTING-MATH-V1.0-2025" }
function TableSource(): seq<char> { "CPSS-IOSCO Principles for Financial Market Infrastructures (April 2012), Annex D (deferred net settlement systems); SWIFT gpi cited only as cross-border payment-tracking context" }
function Basis(): seq<char> { "Multilateral netting (SWIFT gpi cited only as cross-border payment-tracking context, not as a netting standard); CPSS-IOSCO Principles for Financial Market Infrastructures (April 2012), Annex D (deferred net settlement systems). NOT estimate_ficc_margin_netting (FICC clearing margin netting). This node computes corporate CASH netting for TMS / in-house-bank settlement cycles. Netting statement suitable for anchor_batch Merkle-leaf receipts." }
function PiiNote(): seq<char> { "ZERO PII: entity IDs, currency codes, and amounts only. No account holder, beneficial owner, or personal data enters this kernel." }
function AdviceNote(): seq<char> { "Not legal or accounting advice. Netting arrangements must be validated under applicable netting law (e.g. ISDA master netting agreement, national netting legislation)." }
function AnchorSurface(): seq<char> { "anchor.ainumbers.co/mcp -- use anchor_batch to anchor the netting statement as a Merkle tree (one leaf per entity). Each entity receives an individual inclusion proof of the same net settlement cycle." }

datatype Num = BadNum | InfiniteNum | Finite(value: real)
datatype Raw = Raw(tag: string, text: string, upper: string, truth: bool, num: Num)
function OrText(r: Raw, d: string): string { if r.truth then r.text else d }
function Value(r: Raw): real { if r.num.Finite? then r.num.value else 0.0 }
datatype RawEntity = RawEntity(entityId: Raw, name: Raw)
datatype RawGross = RawGross(fromEntity: Raw, toEntity: Raw, amount: Raw, currency: Raw)
datatype RawFx = RawFx(code: Raw, rate: Raw)
datatype RawInput = RawInput(
  baseText: Raw,
  entities: seq<RawEntity>, entitiesTag: seq<char>,
  gross: seq<RawGross>, grossTag: seq<char>,
  fx: seq<RawFx>, fxTag: seq<char>
)

function FilteredEnts(xs: seq<RawEntity>, tag: seq<char>): seq<RawEntity>
{
  if tag == "array" then xs else []
}

function FilteredGross(xs: seq<RawGross>, tag: seq<char>): seq<RawGross>
{
  if tag == "array" then xs else []
}

function FilteredFx(xs: seq<RawFx>, tag: seq<char>): seq<RawFx>
{
  if tag == "object" || tag == "array" then xs else []
}

function FxRateAt(xs: seq<RawFx>, code: seq<char>, i: int): Raw
  requires 0 <= i <= |xs|
  decreases |xs| - i
{
  if i >= |xs| then Raw("undefined", "", "", false, BadNum)
  else if OrText(xs[i].code, "") == code then xs[i].rate
  else FxRateAt(xs, code, i + 1)
}

function FxRate(xs: seq<RawFx>, code: seq<char>): Raw { FxRateAt(xs, code, 0) }

function FindId(xs: seq<RawEntity>, key: string, i: int, newest: bool): int
  requires 0 <= i <= |xs|
  decreases |xs| - i
{
  if i == |xs| then -1 else
    var hit := xs[i].entityId.truth && xs[i].entityId.text == key;
    if hit && !newest then i else
      var later := FindId(xs, key, i+1, newest);
      if later >= 0 then later else if hit then i else -1
}
function EntsAt(xs: seq<RawEntity>, i: int): seq<Entity>
  requires 0 <= i <= |xs|
  decreases |xs| - i
{
  if i == |xs| then [] else
    var x := xs[i];
    (if !x.entityId.truth then [] else
      [Entity(i, FindId(xs, x.entityId.text, 0, true), FindId(xs, x.entityId.text, 0, false))]) + EntsAt(xs,i+1)
}
function Entities(ri: RawInput): seq<RawEntity> { FilteredEnts(ri.entities,ri.entitiesTag) }
function GrossRows(ri: RawInput): seq<RawGross> { FilteredGross(ri.gross,ri.grossTag) }
function Ents(ri: RawInput): seq<Entity> { EntsAt(Entities(ri),0) }
function Base(ri: RawInput): string { if ri.baseText.truth then ri.baseText.upper else "USD" }
function Currency(r: Raw, base: string): string { if r.truth then r.upper else base }

// Overflow threshold for round-to-nearest binary64 (the midpoint beyond max finite).
function Limit(): real { 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0 }
function FiniteRound4(x: real): bool { -Limit() < x*10000.0 < Limit() }

datatype Reject = Fx(currency: string, cause: string) | Amount(what: string)
datatype Conversion = Invalid(r: Reject) | BaseOverflow(positive: bool) | Converted(amount: real)
function Convert(g: RawGross, base: string, fs: seq<RawFx>): Conversion {
  var c := Currency(g.currency, base);
  var amt := Value(g.amount);
  if c == base then
    if FiniteRound4(amt) then Converted(Round4(amt)) else BaseOverflow(amt > 0.0)
  else
    var rate := FxRate(fs,c);
    if rate.tag == "undefined" then Invalid(Fx(c,"missing"))
    else if rate.tag == "null" then Invalid(Fx(c,"null"))
    else if rate.num.BadNum? then Invalid(Fx(c,"non_numeric"))
    else if rate.num.InfiniteNum? then Invalid(Fx(c,"non_finite"))
    else if rate.num.value <= 0.0 then Invalid(Fx(c,"non_positive"))
    else if !FiniteRound4(amt/rate.num.value) then Invalid(Fx(c,"conversion_overflow"))
    else Converted(Round4(amt/rate.num.value))
}

datatype Check = Good | Failed(rejection: Reject)
datatype Plan = Plan(check: Check, balances: seq<Entry>, amounts: seq<real>, badKeys: set<int>, grossOverflow: bool)
function PlanAt(xs: seq<RawEntity>, gs: seq<RawGross>, fs: seq<RawFx>, base: string, i: nat,
                mp: seq<Entry>, amounts: seq<real>, bad: set<int>, overflow: bool): Plan
  requires i <= |gs|
  decreases |gs| - i
{
  if i == |gs| then Plan(Good, mp, amounts, bad, overflow)
  else
    var g := gs[i];
    var c := Convert(g,base,fs);
    if c.Invalid? then Plan(Failed(c.r),mp,amounts,bad,overflow) else
      var f := FindId(xs,g.fromEntity.text,0,false);
      var t := FindId(xs,g.toEntity.text,0,false);
      var applies := g.fromEntity.truth && g.toEntity.truth && (if c.BaseOverflow? then c.positive else c.amount > 0.0);
      if c.BaseOverflow? then
        PlanAt(xs,gs,fs,base,i+1,mp,amounts,
          bad + (if applies && f>=0 then {f} else {}) + (if applies && t>=0 then {t} else {}),true)
      else
        var uf := applies && f >= 0 && f !in bad;
        var ut := applies && t >= 0 && t !in bad;
        var debit := GetNet(mp,f)-c.amount;
        var bad1 := if uf && !FiniteRound4(debit) then bad+{f} else bad;
        var m1 := if uf && f !in bad1 then SetNet(mp,f,Round4(debit)) else mp;
        var credit := GetNet(m1,t)+c.amount;
        var bad2 := if ut && t !in bad1 && !FiniteRound4(credit) then bad1+{t} else bad1;
        var m2 := if ut && t !in bad2 then SetNet(m1,t,Round4(credit)) else m1;
        PlanAt(xs,gs,fs,base,i+1,m2,amounts+[c.amount],bad2,overflow)
}
function Prepare(ri: RawInput): Plan {
  PlanAt(Entities(ri),GrossRows(ri),FilteredFx(ri.fx,ri.fxTag),Base(ri),0,InitNet(Ents(ri)),[],{},false)
}
function FirstBad(es: seq<Entity>, bad: set<int>): int
  decreases |es|
{
  if |es| == 0 then -1 else if es[0].key in bad then es[0].id else FirstBad(es[1..],bad)
}
function FirstBadText(es: seq<Entity>, xs: seq<RawEntity>, bad: set<int>): string
  decreases |es|
{
  if |es| == 0 then "" else if es[0].key in bad then
    if 0 <= es[0].id < |xs| then xs[es[0].id].entityId.text else ""
  else FirstBadText(es[1..],xs,bad)
}
function SumAt(xs: seq<real>, i: nat, acc: real): real
  requires i <= |xs|
  decreases |xs|-i
{ if i == |xs| then acc else SumAt(xs,i+1,acc+xs[i]) }
function LegAmounts(ls: seq<Leg>): seq<real> {
  seq(|ls|, i requires 0 <= i < |ls| => ls[i].amount)
}
function Legs(ri: RawInput): seq<Leg> { SettlementLegs(Ents(ri),Prepare(ri).balances,Base(ri)) }
function Status(ri: RawInput): Check {
  var p := Prepare(ri);
  if p.check.Failed? then p.check
  else if FirstBad(Ents(ri),p.badKeys) >= 0 then Failed(Amount("net position of " + FirstBadText(Ents(ri),Entities(ri),p.badKeys)))
  else if p.grossOverflow || !FiniteRound4(SumAt(p.amounts,0,0.0)) then Failed(Amount("gross_volume"))
  else if !FiniteRound4(SumAt(LegAmounts(Legs(ri)),0,0.0)) then Failed(Amount("net_volume"))
  else Good
}

datatype Result = Accepted(out: Out) | Refused(reject: Reject, base: string)
lemma RoundTies()
  ensures Round4(0.00005) == 0.0001
  ensures Round4(-0.00005) == 0.0
{}
lemma SettlementRoleThresholds()
  ensures RoleOf(0.001) == "FLAT" && RoleOf(-0.001) == "FLAT"
  ensures RoleOf(0.0011) == "RECEIVER" && RoleOf(-0.0011) == "PAYER"
{}

method TwinCompute(ri: RawInput) returns (o: Result)
  ensures o.Refused? <==> Status(ri).Failed?
  ensures o.Refused? && Status(ri).Failed? ==> o.reject == Status(ri).rejection
  ensures (if o.Refused? then o.base else o.out.base_currency) == Base(ri)
  ensures o.Accepted? ==> o.out.entity_count == |Ents(ri)|
  ensures o.Accepted? ==> o.out.gross_count == |GrossRows(ri)|
  ensures o.Accepted? ==> o.out.net_count == |Legs(ri)|
  ensures o.Accepted? ==> o.out.wire_count_savings == MaxInt(0, |GrossRows(ri)|-|Legs(ri)|)
  ensures o.Accepted? ==> o.out.wire_count_savings_pct == WirePct(|GrossRows(ri)|, MaxInt(0, |GrossRows(ri)|-|Legs(ri)|))
  ensures o.Accepted? ==> o.out.gross_volume == GrossVolume(Prepare(ri).amounts)
  ensures o.Accepted? ==> o.out.net_volume == NetVolume(Legs(ri))
  ensures o.Accepted? ==> o.out.netting_efficiency_pct == Efficiency(GrossVolume(Prepare(ri).amounts), NetVolume(Legs(ri)))
  ensures o.Accepted? ==> o.out.entity_net_positions == EntityRows(Ents(ri), Prepare(ri).balances, Base(ri))
  ensures o.Accepted? ==> o.out.settlement_legs == Legs(ri)
  ensures o.Accepted? ==> o.out.table_version == TableVersion()
  ensures o.Accepted? ==> o.out.table_source == TableSource()
  ensures o.Accepted? ==> o.out.regulatory_basis == Basis()
  ensures o.Accepted? ==> o.out.pii_note == PiiNote()
  ensures o.Accepted? ==> o.out.not_legal_advice == AdviceNote()
  ensures o.Accepted? ==> o.out.anchor_surface == AnchorSurface()
{
  var b := Base(ri);
  var status := Status(ri);
  if status.Failed? {
    o := Refused(status.rejection,b);
  } else {
    var es := Ents(ri);
    var p := Prepare(ri);
    var legs := Legs(ri);
    var n := |GrossRows(ri)|;
    var save := MaxInt(0,n-|legs|);
    var gv := GrossVolume(p.amounts);
    var nv := NetVolume(legs);
    o := Accepted(Out(|es|, n, |legs|, save, WirePct(n,save), gv, nv, Efficiency(gv,nv),
        EntityRows(es,p.balances,b), legs,b,TableVersion(),TableSource(),Basis(),PiiNote(),AdviceNote(),AnchorSurface()));
  }
}

method AssertSpec(ri: RawInput)
{
  var o := TwinCompute(ri);
  assert o.Refused? <==> Status(ri).Failed?;
  assert o.Refused? && Status(ri).Failed? ==> o.reject == Status(ri).rejection;
  assert (if o.Refused? then o.base else o.out.base_currency) == Base(ri);
  assert o.Accepted? ==> o.out.entity_count == |Ents(ri)|;
  assert o.Accepted? ==> o.out.gross_count == |GrossRows(ri)|;
  assert o.Accepted? ==> o.out.net_count == |Legs(ri)|;
  assert o.Accepted? ==> o.out.wire_count_savings == MaxInt(0, |GrossRows(ri)|-|Legs(ri)|);
  assert o.Accepted? ==> o.out.wire_count_savings_pct == WirePct(|GrossRows(ri)|, MaxInt(0, |GrossRows(ri)|-|Legs(ri)|));
  assert o.Accepted? ==> o.out.gross_volume == GrossVolume(Prepare(ri).amounts);
  assert o.Accepted? ==> o.out.net_volume == NetVolume(Legs(ri));
  assert o.Accepted? ==> o.out.netting_efficiency_pct == Efficiency(GrossVolume(Prepare(ri).amounts), NetVolume(Legs(ri)));
  assert o.Accepted? ==> o.out.entity_net_positions == EntityRows(Ents(ri), Prepare(ri).balances, Base(ri));
  assert o.Accepted? ==> o.out.settlement_legs == Legs(ri);
  assert o.Accepted? ==> o.out.table_version == TableVersion();
  assert o.Accepted? ==> o.out.table_source == TableSource();
  assert o.Accepted? ==> o.out.regulatory_basis == Basis();
  assert o.Accepted? ==> o.out.pii_note == PiiNote();
  assert o.Accepted? ==> o.out.not_legal_advice == AdviceNote();
  assert o.Accepted? ==> o.out.anchor_surface == AnchorSurface();
}
