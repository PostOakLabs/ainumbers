// Target: art-400-check-official-statement-completeness
//
// Model of compute(pp) over exact integers and strings. Counters are int,
// statuses / element names / grade are seq<char>, booleans are bool. NO float
// types and no verification escape hatches.
// The driver only tags the raw JavaScript value pp as a J; the model does the
// defaulting, the last-wins element map and the covered-category set.
// Clause ids match spec-reconciled.md.
// Known difference: SEC Rule 15c2-12(b)(5)(i)(C) lists 16 events; the kernel's
// list has 15 and omits (16), default / acceleration / termination /
// modification under a financial obligation reflecting financial difficulties.

const REQUIRED_ELEMENTS: seq<seq<char>> := [
  "cover-page",
  "summary-statement",
  "description-of-securities",
  "use-of-proceeds",
  "sources-and-uses-of-funds",
  "description-of-issuer",
  "financial-statements",
  "tax-matters-legal-opinion",
  "risk-factors",
  "litigation-disclosure",
  "underwriting",
  "continuing-disclosure-undertaking"
]

const MATERIAL_CATEGORIES: seq<seq<char>> := [
  "principal-and-interest-payment-delinquencies",
  "non-payment-related-defaults",
  "unscheduled-draws-on-debt-service-reserves",
  "unscheduled-draws-on-credit-enhancements",
  "substitution-of-credit-or-liquidity-providers",
  "adverse-tax-opinions-or-irs-events",
  "modifications-to-rights-of-security-holders",
  "bond-calls",
  "defeasances",
  "release-substitution-or-sale-of-property-securing-repayment",
  "rating-changes",
  "bankruptcy-insolvency-receivership",
  "merger-consolidation-or-sale-of-substantially-all-assets",
  "appointment-of-successor-trustee",
  "incurrence-of-financial-obligation-or-agreement-to-covenants"
]

// A JavaScript value. h is the driver's handle to the original (echoed as is);
// h == -1 marks a value the model made itself.
datatype J =
  | Undef
  | Null
  | Bool(b: bool, h: int)
  | Num(n: seq<char>, h: int)
  | Str(s: seq<char>, h: int)
  | Arr(items: seq<J>, h: int)
  | Obj(fields: seq<Field>, h: int)
  | Other(h: int)

datatype Field = Field(k: seq<char>, v: J)

// Other = function, Map, Set, class instance, symbol, bigint: not modelled.
function InDomain(x: J): bool
{
  match x
  case Other(_) => false
  case Arr(items, _) => forall i | 0 <= i < |items| :: InDomain(items[i])
  case Obj(fields, _) => forall i | 0 <= i < |fields| :: InDomain(fields[i].v)
  case _ => true
}

function HasKey(fs: seq<Field>, k: seq<char>): bool
{
  exists i | 0 <= i < |fs| :: fs[i].k == k
}

function Get(fs: seq<Field>, k: seq<char>): J
{
  if |fs| == 0 then Undef else if fs[0].k == k then fs[0].v else Get(fs[1..], k)
}

// Property read; only plain objects carry the names the kernel reads.
function Prop(x: J, k: seq<char>): J
{
  if x.Obj? then Get(x.fields, k) else Undef
}

function Truthy(x: J): bool
{
  match x
  case Undef => false
  case Null => false
  case Bool(b, _) => b
  case Num(n, _) => n != "0" && n != "NaN"
  case Str(s, _) => s != ""
  case _ => true
}

// String(x) as a property key, exact for every key that can hit a required
// element or "__proto__"; all other keys collapse to "", which hits neither.
function Key(x: J): seq<char>
{
  match x
  case Str(s, _) => s
  case Arr(items, _) => if |items| == 1 then Key(items[0]) else ""
  case _ => ""
}

// own = own properties of elementMap; proto = Undef while it is Object.prototype.
datatype EMap = EMap(own: map<seq<char>, J>, proto: J)

// elementMap[k] = s, including the inherited __proto__ accessor.
function Put(m: EMap, k: seq<char>, s: J): EMap
{
  if k == "__proto__" && !m.proto.Null? && !(m.proto.Obj? && HasKey(m.proto.fields, "__proto__"))
  then (if s.Null? || s.Arr? || s.Obj? then EMap(m.own, s) else m)
  else EMap(m.own[k := s], m.proto)
}

function Fill(entries: seq<J>): EMap
  decreases |entries|
{
  if |entries| == 0 then EMap(map[], Undef)
  else
    var m := Fill(entries[..|entries| - 1]);
    var e := entries[|entries| - 1];
    if Truthy(Prop(e, "element")) then Put(m, Key(Prop(e, "element")), Prop(e, "status")) else m
}

function StatusOf(m: EMap, el: seq<char>): J
{
  var x := if el in m.own then m.own[el] else Prop(m.proto, el);
  if Truthy(x) then x else Str("absent", -1)
}

// Missing lists default to empty; strings iterate characters, none of which
// can match; null / non-iterables make the kernel throw or give an empty set.
function Items(x: J): seq<J>
{
  if x.Arr? then x.items else []
}

function Statuses(pp: J): seq<J>
{
  var m := Fill(Items(Prop(Prop(pp, "inputs"), "os_elements")));
  seq(12, i requires 0 <= i < 12 => StatusOf(m, REQUIRED_ELEMENTS[i]))
}

// Only an actual string can equal "complete".
function Texts(xs: seq<J>): seq<seq<char>>
{
  seq(|xs|, i requires 0 <= i < |xs| => if xs[i].Str? then xs[i].s else "")
}

function Cats(pp: J): seq<seq<char>>
{
  Texts(Items(Prop(Prop(pp, "inputs"), "material_event_categories_covered")))
}

function CduDeclared(pp: J): bool
{
  Truthy(Prop(Prop(pp, "inputs"), "continuing_disclosure_undertaking_present"))
}

function {:opaque} Disambiguation(): seq<char> { "check_official_statement_completeness checks that MSRB G-32 / SEC 15c2-12 disclosure ELEMENTS are declared present and well-formed -- it does not verify the truth of any disclosed fact (see the asserted-labelling note)." }
function {:opaque} AssertedNote(): seq<char> { "\"asserted\" labelling applies throughout: this checks that declared OS elements and material-event categories are PRESENT and well-formed, not that the underlying disclosures are true or complete in substance." }
function {:opaque} TableVersion(): seq<char> { "MSRB-G32-15C2-12-OS-CHECKLIST-V1" }
function {:opaque} TableSource(): seq<char> { "MSRB Rule G-32 (Disclosures in Connection with Primary Offerings, EMMA submission); SEC Rule 15c2-12 (17 CFR 240.15c2-12), including the (b)(5)(i)(C) material-event list." }
function {:opaque} RegulatoryBasis(): seq<char> { "MSRB Rule G-32; SEC Rule 15c2-12 (17 CFR 240.15c2-12), including the (b)(5)(i)(C) material-event list." }

datatype Out = Out(
  compliant: bool,
  completeness_grade: seq<char>,
  elements_checked: int,
  gap_count: int,
  gaps: seq<seq<char>>,
  element_status: seq<J>,
  continuing_disclosure_undertaking_present: bool,
  material_event_categories_checked: int,
  material_event_gaps: seq<seq<char>>,
  element_names: seq<seq<char>>,
  disambiguation: seq<char>,
  asserted_note: seq<char>,
  table_version: seq<char>,
  table_source: seq<char>,
  regulatory_basis: seq<char>,
  in_domain: bool
)

function GapsFrom(i: int, names: seq<seq<char>>, st: seq<seq<char>>): seq<seq<char>>
  requires 0 <= i <= |st|
  requires |st| == |names|
  decreases |st| - i
{
  if i == |st| then []
  else if st[i] == "complete" then GapsFrom(i + 1, names, st)
  else [names[i]] + GapsFrom(i + 1, names, st)
}

function GapsOf(st: seq<seq<char>>): seq<seq<char>>
  requires |st| == 12
{
  GapsFrom(0, REQUIRED_ELEMENTS, st)
}

function Covered(cats: seq<seq<char>>, c: seq<char>): bool
{
  exists i | 0 <= i < |cats| :: cats[i] == c
}

function MatGapsFrom(i: int, cats: seq<seq<char>>): seq<seq<char>>
  requires 0 <= i <= |MATERIAL_CATEGORIES|
  decreases |MATERIAL_CATEGORIES| - i
{
  if i == |MATERIAL_CATEGORIES| then []
  else if Covered(cats, MATERIAL_CATEGORIES[i]) then MatGapsFrom(i + 1, cats)
  else [MATERIAL_CATEGORIES[i]] + MatGapsFrom(i + 1, cats)
}

function MatGapsOf(cats: seq<seq<char>>): seq<seq<char>>
{
  MatGapsFrom(0, cats)
}

function Grade(gc: int, mg: int): seq<char>
{
  if gc == 0 && mg == 0 then "A"
  else if gc == 0 && mg <= 3 then "B"
  else if gc >= 1 && gc <= 2 then "C"
  else if gc >= 3 && gc <= 5 then "D"
  else "F"
}

function NonCompleteCount(names: seq<seq<char>>, st: seq<seq<char>>, i: int): int
  requires 0 <= i <= |st|
  requires |st| == |names|
  decreases |st| - i
{
  if i == |st| then 0
  else (if st[i] == "complete" then 0 else 1) + NonCompleteCount(names, st, i + 1)
}

lemma ReqLen()
  ensures |REQUIRED_ELEMENTS| == 12
{
}

lemma GapsLenEq(names: seq<seq<char>>, st: seq<seq<char>>, i: int)
  requires 0 <= i <= |st|
  requires |st| == |names|
  ensures |GapsFrom(i, names, st)| == NonCompleteCount(names, st, i)
  decreases |st| - i
{
  if i < |st| {
    GapsLenEq(names, st, i + 1);
    assert GapsFrom(i, names, st) == (if st[i] == "complete" then GapsFrom(i + 1, names, st) else [names[i]] + GapsFrom(i + 1, names, st));
    assert NonCompleteCount(names, st, i) == (if st[i] == "complete" then 0 else 1) + NonCompleteCount(names, st, i + 1);
  }
}

lemma NonCompleteCountNonneg(names: seq<seq<char>>, st: seq<seq<char>>, i: int)
  requires 0 <= i <= |st|
  requires |st| == |names|
  ensures NonCompleteCount(names, st, i) >= 0
  decreases |st| - i
{
  if i < |st| {
    NonCompleteCountNonneg(names, st, i + 1);
  }
}

lemma NonCompleteCountZero(names: seq<seq<char>>, st: seq<seq<char>>, i: int)
  requires 0 <= i <= |st|
  requires |st| == |names|
  requires NonCompleteCount(names, st, i) == 0
  ensures forall k | i <= k < |st| :: st[k] == "complete"
  decreases |st| - i
{
  if i < |st| {
    NonCompleteCountNonneg(names, st, i + 1);
    NonCompleteCountZero(names, st, i + 1);
    assert (if st[i] == "complete" then 0 else 1) == 0;
  }
}

lemma ZeroGapsAllComplete(st: seq<seq<char>>)
  requires |st| == 12
  requires |GapsOf(st)| == 0
  ensures st[11] == "complete"
{
  ReqLen();
  GapsLenEq(REQUIRED_ELEMENTS, st, 0);
  NonCompleteCountZero(REQUIRED_ELEMENTS, st, 0);
}

method TwinCompute(pp: J) returns (o: Out)
  // SPEC S1
  ensures o.element_status == Statuses(pp)
  // SPEC S2
  ensures o.gaps == GapsOf(Texts(Statuses(pp)))
  // SPEC S3
  ensures o.elements_checked == 12
  // SPEC S4
  ensures o.gap_count == |o.gaps|
  // SPEC S5
  ensures o.material_event_gaps == MatGapsOf(Cats(pp))
  // SPEC S6
  ensures o.material_event_categories_checked == 15
  // SPEC S7
  ensures o.continuing_disclosure_undertaking_present == (CduDeclared(pp) && Texts(Statuses(pp))[11] == "complete")
  // SPEC S8
  ensures o.gap_count == 0 && |o.material_event_gaps| == 0 ==> o.completeness_grade == "A"
  // SPEC S9
  ensures o.gap_count == 0 && 1 <= |o.material_event_gaps| <= 3 ==> o.completeness_grade == "B"
  // SPEC S10
  ensures 1 <= o.gap_count <= 2 ==> o.completeness_grade == "C"
  // SPEC S11
  ensures 3 <= o.gap_count <= 5 ==> o.completeness_grade == "D"
  // SPEC S12
  ensures o.gap_count >= 6 ==> o.completeness_grade == "F"
  // SPEC S13
  ensures o.compliant == (o.gap_count == 0 && o.continuing_disclosure_undertaking_present)
  // SPEC S14
  ensures o.gap_count == 0 && |o.material_event_gaps| >= 4 ==> o.completeness_grade == "F"
  // CANDIDATE S15
  ensures 0 <= o.gap_count
{
  var statuses := Statuses(pp);
  var texts := Texts(statuses);
  var gs := GapsOf(texts);
  var mgs := MatGapsOf(Cats(pp));
  var gc := |gs|;
  var cduOut := CduDeclared(pp) && texts[11] == "complete";
  var compliantOut := gc == 0 && cduOut;
  o := Out(compliantOut, Grade(gc, |mgs|), 12, gc, gs, statuses, cduOut, 15, mgs, REQUIRED_ELEMENTS, Disambiguation(), AssertedNote(), TableVersion(), TableSource(), RegulatoryBasis(), InDomain(pp));

  if gc == 0 {
    ZeroGapsAllComplete(texts);
  }
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.element_status == Statuses(pp);
  assert o.gaps == GapsOf(Texts(Statuses(pp)));
  assert o.elements_checked == 12;
  assert o.gap_count == |o.gaps|;
  assert o.material_event_gaps == MatGapsOf(Cats(pp));
  assert o.material_event_categories_checked == 15;
  assert o.continuing_disclosure_undertaking_present == (CduDeclared(pp) && Texts(Statuses(pp))[11] == "complete");
  assert o.gap_count == 0 && |o.material_event_gaps| == 0 ==> o.completeness_grade == "A";
  assert o.gap_count == 0 && 1 <= |o.material_event_gaps| <= 3 ==> o.completeness_grade == "B";
  assert 1 <= o.gap_count <= 2 ==> o.completeness_grade == "C";
  assert 3 <= o.gap_count <= 5 ==> o.completeness_grade == "D";
  assert o.gap_count >= 6 ==> o.completeness_grade == "F";
  assert o.compliant == (o.gap_count == 0 && o.continuing_disclosure_undertaking_present);
  assert o.gap_count == 0 && |o.material_event_gaps| >= 4 ==> o.completeness_grade == "F";
  assert 0 <= o.gap_count;
}
