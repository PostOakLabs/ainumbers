// Target: art-96-no-russia-clause-pack-builder
//
// Exact reals/ints only; no float types, no assume/axiom/verify-false/extern.
// Raw input arrives tagged (datatype J); every test, default and string step is here.
// gradeCompleteness's Math.round((met/total)*100) is modeled as exact-real
// floor(v + 1/2) with a monotonicity chain (FloorMono -> RoundToIntMono).
// Clause ids: S1-S8 AGREED, S9 CANDIDATE; M1-M2 are monotonicity lemmas.

function roundToInt(v: real): int
{
  (v + 0.5).Floor
}

function min(a: real, b: real): real
{
  if a <= b then a else b
}

function gradeOf(met: int, total: int): seq<char>
{
  if total <= 0 then "A"
  else
    var pct := roundToInt((met as real) * 100.0 / (total as real));
    if pct >= 100 then "A"
    else if pct >= 80 then "B"
    else if pct >= 60 then "C"
    else if pct >= 40 then "D"
    else "F"
}

function gradeRank(g: seq<char>): int
{
  if g == "A" then 5
  else if g == "B" then 4
  else if g == "C" then 3
  else if g == "D" then 2
  else if g == "F" then 1
  else 0
}

function pctRank(p: int): int
{
  if p >= 100 then 5
  else if p >= 80 then 4
  else if p >= 60 then 3
  else if p >= 40 then 2
  else 1
}

function requiredIdx(enhanced: bool): seq<int>
{
  if enhanced then [0, 1, 2, 3, 4, 5, 8] else [0, 1, 2, 3, 4, 5]
}

function countHeld(flags: seq<char>, req: seq<int>, k: int): int
  requires 0 <= k <= |req|
  requires forall i :: 0 <= i < |req| ==> 0 <= req[i] < |flags|
  decreases |req| - k
{
  if k == |req| then 0
  else (if flags[req[k]] == '1' then 1 else 0) + countHeld(flags, req, k + 1)
}

datatype J = JUndef | JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(props: seq<Prop>) | JOther

datatype Prop = Prop(key: seq<char>, val: J)

datatype Item = Item(item: seq<char>, required: bool, source: seq<char>, status: seq<char>)

datatype Out = Out(
  clause_text: seq<char>,
  template_used: seq<char>,
  evidence_checklist: seq<Item>,
  completeness_grade: seq<char>,
  required_items_met: int,
  required_items_total: int,
  missing_required_items: seq<seq<char>>,
  missing_count: int,
  checklist_len: int,
  eu_20th_note: seq<char>,
  reference_version: seq<char>,
  note: seq<char>,
  in_domain: bool
)

// long texts live in their own module so the solver sees only their names, never the characters
module Texts {
  export provides StdPre, StdPost, EnhText, EuNote, RefVersion, NoteText, CatName, CatSource, Key

function StdPre(): seq<char>
{
  "NO-RUSSIA CLAUSE (Standardised \U{2014} EU Art. 12g, verify current text)\n\nThe Buyer and each subsequent purchaser, reseller, re-exporter or transferee hereby contractually undertake not to re-sell, re-export, transfer or otherwise make available \U{2014} directly or indirectly \U{2014} to any natural or legal person, entity or body in Russia or for use in Russia any of the Goods supplied under this Agreement.\n\nThe Buyer undertakes to notify the Seller immediately upon becoming aware of any actual or intended violation of the above undertaking, and to include a substantially equivalent contractual obligation in any sub-contracts for the onward supply of the Goods.\n\nThe Seller's liability for onward diversion shall be limited to the extent the Seller has exercised the documented due diligence set out in the annexed Due Diligence Checklist and has notified the competent authority in accordance with applicable EU sanctions regulations.\n\n[GOVERNING LAW] This clause is governed by "
}

function StdPost(): seq<char>
{
  " law and shall be interpreted in accordance with EU Council Regulation (EU) No 833/2014 as amended."
}

function EnhText(): seq<char>
{
  "NO-RUSSIA CLAUSE \U{2014} ENHANCED DUE DILIGENCE (verify current text)\n\n[RECITALS] WHEREAS the Parties acknowledge that the Goods may be subject to EU export control and sanctions regulations, including EU Council Regulation (EU) No 833/2014 as amended by the 20th sanctions package (2026-04-23).\n\n[ART. 12G UNDERTAKING] The Buyer represents, warrants, and undertakes that:\n  (a) It shall not directly or indirectly sell, supply, transfer, or export the Goods to or for use in Russia;\n  (b) It shall insert an equivalent clause in all downstream contracts;\n  (c) It shall immediately notify the Seller and the competent national authority of any breach or suspected breach of this undertaking.\n\n[SAFE HARBOUR] Notwithstanding the above, the Seller shall not be liable for a breach by the Buyer of the undertaking in paragraph (a) if the Seller has conducted and documented the due diligence set out in Annex A (Due Diligence Checklist) and the breach was not reasonably foreseeable despite that due diligence.\n\n[REMEDIES] The Seller reserves the right to terminate this Agreement immediately upon any breach or suspected breach of this clause."
}

function EuNote(): seq<char>
{
  "EU 20th sanctions package (2026-04-23) Art. 12g mandates no-Russia clause for controlled goods. Documented due diligence enables seller liability-shift. Verify current text against EU Official Journal."
}

function RefVersion(): seq<char>
{
  "2026-06"
}

function NoteText(): seq<char>
{
  "DECISION-SUPPORT DRAFT. NOT LEGAL ADVICE. Clause text is a standardised template based on EU Art. 12g. Consult EU-qualified legal counsel before executing. Verify current official wording against EU Official Journal."
}

function CatName(i: int): seq<char>
{
  if i == 0 then "KYC / onboarding file for immediate buyer" else 
  if i == 1 then "Ultimate beneficial owner (UBO) verification" else 
  if i == 2 then "End-use certificate from buyer (signed)" else 
  if i == 3 then "Country-of-final-destination confirmation" else 
  if i == 4 then "Screening of buyer against OFAC/EU/UN/UK Sanctions Lists" else 
  if i == 5 then "No-Russia clause executed in sales contract" else 
  if i == 6 then "Evidence of buyer's downstream distribution controls" else 
  if i == 7 then "Site visit / enhanced due diligence report for high-risk counterparties" else 
  if i == 8 then "Diversion risk assessment (transit countries / intermediaries)" else 
  if i == 9 then "Notification to competent national authority (if required)" else 
  "Board / senior management sign-off for high-risk transactions"
}

function CatSource(i: int): seq<char>
{
  if i == 0 then "Internal compliance" else 
  if i == 1 then "UBO register / internal" else 
  if i == 2 then "Buyer declaration" else 
  if i == 3 then "Buyer declaration" else 
  if i == 4 then "Screening system" else 
  if i == 5 then "Contract file" else 
  if i == 6 then "Buyer compliance statement" else 
  if i == 7 then "EDD report" else 
  if i == 8 then "Compliance analysis" else 
  if i == 9 then "Authority acknowledgement" else 
  "Approval record"
}

function Key(i: int): seq<char>
{
  if i == 0 then "kyc / onboarding" else 
  if i == 1 then "ultimate beneficial owner" else 
  if i == 2 then "end-use certificate from" else 
  if i == 3 then "country-of-final-destination confirmation" else 
  if i == 4 then "screening of buyer" else 
  if i == 5 then "no-russia clause executed" else 
  if i == 6 then "evidence of buyer's" else 
  if i == 7 then "site visit /" else 
  if i == 8 then "diversion risk assessment" else 
  if i == 9 then "notification to competent" else 
  "board / senior"
}
}

import opened Texts

// ---- JavaScript value semantics ----

opaque function Lookup(props: seq<Prop>, k: seq<char>): J
  decreases |props|
{
  if |props| == 0 then JUndef else if props[0].key == k then props[0].val else Lookup(props[1..], k)
}

opaque function HasKey(props: seq<Prop>, k: seq<char>): bool
  decreases |props|
{
  if |props| == 0 then false else props[0].key == k || HasKey(props[1..], k)
}

// property read; strings, numbers, booleans and arrays have none of the names read here
function Field(v: J, k: seq<char>): J
{
  if v.JObj? then Lookup(v.props, k) else JUndef
}

// number text is String(n): 0 and -0 give "0", NaN gives "NaN"
function Truthy(v: J): bool
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(t) => t != "0" && t != "NaN"
  case JStr(s) => s != ""
  case JArr(_) => true
  case JObj(_) => true
  case JOther => true
}

// String(v); objects with an own toString key make compute() throw (see Convertible)
opaque function ToStr(v: J): seq<char>
  decreases v, 1, 0
{
  match v
  case JUndef => "undefined"
  case JNull => "null"
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => t
  case JStr(s) => s
  case JArr(items) => Join(v, 0)
  case JObj(_) => "[object Object]"
  case JOther => ""
}

// Array.prototype.join(",") from index i
opaque function Join(a: J, i: nat): seq<char>
  requires a.JArr?
  requires i <= |a.items|
  decreases a, 0, |a.items| - i
{
  if i == |a.items| then ""
  else
    var x := a.items[i];
    (if i == 0 then "" else ",") + (if x.JUndef? || x.JNull? then "" else ToStr(x)) + Join(a, i + 1)
}

opaque predicate Convertible(v: J)
  decreases v
{
  match v
  case JOther => false
  case JObj(props) => !HasKey(props, "toString")
  case JArr(items) => forall i :: 0 <= i < |items| ==> Convertible(items[i])
  case _ => true
}

// lower-casing as far as an ASCII substring test can see it: U+212A and U+0130 are the only non-ASCII characters whose lower case holds ASCII
function LowerChar(c: char): seq<char>
{
  if 'A' <= c <= 'Z' then [(c as int + 32) as char]
  else if c == '\U{212A}' then "k"
  else if c == '\U{0130}' then "i\U{0307}"
  else [c]
}

opaque function Lower(s: seq<char>, i: nat): seq<char>
  requires i <= |s|
  decreases |s| - i
{
  if i == |s| then "" else LowerChar(s[i]) + Lower(s, i + 1)
}

opaque predicate ContainsFrom(h: seq<char>, n: seq<char>, i: nat)
  decreases |h| - i
{
  if i + |n| > |h| then false else h[i..i + |n|] == n || ContainsFrom(h, n, i + 1)
}

opaque predicate AnyContains(ev: seq<seq<char>>, n: seq<char>)
  decreases |ev|
{
  if |ev| == 0 then false else ContainsFrom(ev[0], n, 0) || AnyContains(ev[1..], n)
}

// GetSubstitution for a regex with no capture groups
opaque function Expand(rep: seq<char>, matched: seq<char>, before: seq<char>, after: seq<char>): seq<char>
  decreases |rep|
{
  if |rep| == 0 then ""
  else if rep[0] == '$' && |rep| >= 2 && rep[1] == '$' then "$" + Expand(rep[2..], matched, before, after)
  else if rep[0] == '$' && |rep| >= 2 && rep[1] == '&' then matched + Expand(rep[2..], matched, before, after)
  else if rep[0] == '$' && |rep| >= 2 && rep[1] == '`' then before + Expand(rep[2..], matched, before, after)
  else if rep[0] == '$' && |rep| >= 2 && rep[1] == '\'' then after + Expand(rep[2..], matched, before, after)
  else [rep[0]] + Expand(rep[1..], matched, before, after)
}

// .replace(/\[goods\]/g, goods) over pre + e + post; neither pre nor post can hold or straddle a match
opaque function GoodsFrom(e: seq<char>, i: nat, goods: seq<char>, pre: seq<char>, post: seq<char>): seq<char>
  requires i <= |e|
  decreases |e| - i
{
  if i == |e| then ""
  else if i + 7 <= |e| && e[i..i + 7] == "[goods]" then Expand(goods, "[goods]", pre + e[..i], e[i + 7..] + post) + GoodsFrom(e, i + 7, goods, pre, post)
  else [e[i]] + GoodsFrom(e, i + 1, goods, pre, post)
}

// ---- the kernel's reading of the input ----

// destructuring default applies to undefined only
function Contract(pp: J): J
{
  var c := Field(pp, "contract");
  if c.JUndef? then JObj([]) else c
}

predicate Enhanced(pp: J)
{
  Field(Contract(pp), "clause_template") == JStr("enhanced")
}

opaque function GoodsValue(pp: J): J
{
  var g := Field(Contract(pp), "goods");
  if g.JUndef? then JStr("controlled goods") else g
}

opaque function JurisValue(pp: J): J
{
  var j := Field(Contract(pp), "counterparty_jurisdiction");
  if Truthy(j) then j else JStr("England & Wales")
}

function EvidenceValue(pp: J): J
{
  Field(Contract(pp), "evidence_required")
}

// (e || '').toLowerCase(): a truthy non-string throws
predicate EntryOk(e: J)
{
  e.JStr? || !Truthy(e)
}

function Entry(e: J): seq<char>
{
  if e.JStr? then Lower(e.s, 0) else ""
}

opaque function Entries(items: seq<J>): seq<seq<char>>
  decreases |items|
{
  if |items| == 0 then [] else [Entry(items[0])] + Entries(items[1..])
}

opaque function Evidence(pp: J): seq<seq<char>>
{
  var v := EvidenceValue(pp);
  if v.JArr? then Entries(v.items) else []
}

predicate EvidenceOk(v: J)
{
  if v.JArr? then forall i :: 0 <= i < |v.items| ==> EntryOk(v.items[i]) else !Truthy(v)
}

// compute() accepts the input and its shape is modelled
opaque predicate InDomain(pp: J)
{
  !pp.JUndef? && !pp.JNull? && !pp.JOther? && !Contract(pp).JNull? && !Contract(pp).JOther? && Convertible(GoodsValue(pp)) && Convertible(JurisValue(pp)) && EvidenceOk(EvidenceValue(pp))
}

opaque function JurisMark(): seq<char>
{
  "[jurisdiction]"
}

opaque function GoodsMark(): seq<char>
{
  "[goods]"
}

opaque function ClauseBody(pp: J): seq<char>
{
  GoodsFrom(Expand(ToStr(JurisValue(pp)), JurisMark(), StdPre(), StdPost()), 0, ToStr(GoodsValue(pp)), StdPre(), StdPost())
}

// ---- checklist ----

function CatRequired(i: int): bool
{
  i <= 5 || i == 8
}

function Status(ev: seq<seq<char>>, i: int): seq<char>
{
  if AnyContains(ev, Key(i)) then "held" else "missing"
}

function Mk(ev: seq<seq<char>>, i: int): Item
{
  Item(CatName(i), CatRequired(i), CatSource(i), Status(ev, i))
}

function Flag(ev: seq<seq<char>>, i: int): char
{
  if AnyContains(ev, Key(i)) then '1' else '0'
}

// names of the required indices whose entry is not held, in order
opaque function MissingNames(cl: seq<Item>, req: seq<int>, k: nat): seq<seq<char>>
  requires k <= |req|
  decreases |req| - k
{
  if k == |req| then []
  else (if 0 <= req[k] < |cl| && cl[req[k]].status != "held" then [cl[req[k]].item] else []) + MissingNames(cl, req, k + 1)
}

opaque function Checklist(ev: seq<seq<char>>, n: nat): seq<Item>
{
  seq(n, i => Mk(ev, i))
}

opaque function Flags(ev: seq<seq<char>>): seq<char>
{
  seq(11, i => Flag(ev, i))
}

lemma ChecklistFacts(ev: seq<seq<char>>, enhanced: bool, cl: seq<Item>, flags: seq<char>)
  requires cl == Checklist(ev, if enhanced then 11 else 7)
  requires flags == Flags(ev)
  ensures |cl| == (if enhanced then 11 else 7)
  ensures |flags| == 11
  ensures forall i :: 0 <= i < |cl| ==> cl[i].status == Status(ev, i)
  ensures forall i :: 0 <= i < |cl| ==> cl[i].item == CatName(i) && cl[i].source == CatSource(i)
  ensures forall i :: 0 <= i < |cl| ==> (cl[i].required <==> i in requiredIdx(enhanced))
  ensures forall i :: 0 <= i < |requiredIdx(enhanced)| ==> 0 <= requiredIdx(enhanced)[i] < |flags| && 0 <= requiredIdx(enhanced)[i] < |cl|
  ensures forall i :: 0 <= i < |requiredIdx(enhanced)| ==> (cl[requiredIdx(enhanced)[i]].status != "held" <==> flags[requiredIdx(enhanced)[i]] != '1')
{
  reveal Checklist();
  reveal Flags();
  var req := requiredIdx(enhanced);
  assert req == if enhanced then [0, 1, 2, 3, 4, 5, 8] else [0, 1, 2, 3, 4, 5];
  forall i | 0 <= i < |cl|
    ensures cl[i] == Mk(ev, i)
  {
  }
}

lemma MissingCount(cl: seq<Item>, flags: seq<char>, req: seq<int>, k: nat)
  requires k <= |req|
  requires forall i :: 0 <= i < |req| ==> 0 <= req[i] < |flags| && 0 <= req[i] < |cl|
  requires forall i :: 0 <= i < |req| ==> (cl[req[i]].status != "held" <==> flags[req[i]] != '1')
  ensures |MissingNames(cl, req, k)| + countHeld(flags, req, k) == |req| - k
  decreases |req| - k
{
  reveal MissingNames();
  if k < |req| {
    MissingCount(cl, flags, req, k + 1);
  }
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma RoundToIntMono(a: real, b: real)
  requires a <= b
  ensures roundToInt(a) <= roundToInt(b)
{
  FloorMono(a + 0.5, b + 0.5);
}

lemma MulLeNonnegLeft(k: real, a: real, b: real)
  requires k >= 0.0
  requires a <= b
  ensures k * a <= k * b
{
  assert k * b - k * a == k * (b - a);
  assert k * (b - a) >= 0.0;
}

lemma DivMonoNum(a: real, b: real, c: real)
  requires a <= b
  requires c > 0.0
  ensures a / c <= b / c
{
  assert 1.0 / c > 0.0;
  assert a / c == a * (1.0 / c);
  assert b / c == b * (1.0 / c);
  MulLeNonnegLeft(1.0 / c, a, b);
}

lemma DivSelf(x: real)
  requires x != 0.0
  ensures x / x == 1.0
{
}

lemma CountHeldBoundsAux(flags: seq<char>, req: seq<int>, k: int)
  requires 0 <= k <= |req|
  requires forall i :: 0 <= i < |req| ==> 0 <= req[i] < |flags|
  ensures 0 <= countHeld(flags, req, k) <= |req| - k
  decreases |req| - k
{
  if k < |req| {
    var h := if flags[req[k]] == '1' then 1 else 0;
    assert 0 <= h <= 1;
    assert countHeld(flags, req, k) == h + countHeld(flags, req, k + 1);
    CountHeldBoundsAux(flags, req, k + 1);
  }
}

lemma GradeRange(met: int, total: int)
  ensures gradeOf(met, total) == "A" || gradeOf(met, total) == "B" || gradeOf(met, total) == "C" || gradeOf(met, total) == "D" || gradeOf(met, total) == "F"
{
}

lemma GradeFull(met: int, total: int)
  requires total > 0
  requires met == total
  ensures gradeOf(met, total) == "A"
{
  assert (met as real) == (total as real);
  DivSelf(total as real);
  assert (met as real) * 100.0 / (total as real) == 100.0;
  assert roundToInt(100.0) == 100;
}

lemma GradeZero(met: int, total: int)
  requires total > 0
  requires met == 0
  ensures gradeOf(met, total) == "F"
{
  assert (met as real) * 100.0 / (total as real) == 0.0;
  assert roundToInt(0.0) == 0;
}

lemma GradeRankOfPct(met: int, total: int)
  requires total > 0
  ensures gradeRank(gradeOf(met, total)) == pctRank(roundToInt((met as real) * 100.0 / (total as real)))
{
}

lemma PctRankMono(pA: int, pB: int)
  requires pA <= pB
  ensures pctRank(pA) <= pctRank(pB)
{
}

// SPEC M1
lemma GradeMono(metA: int, metB: int, total: int)
  requires total > 0
  requires 0 <= metA <= metB <= total
  ensures gradeRank(gradeOf(metA, total)) <= gradeRank(gradeOf(metB, total))
{
  var x := (metA as real) * 100.0 / (total as real);
  var y := (metB as real) * 100.0 / (total as real);
  assert (metA as real) * 100.0 <= (metB as real) * 100.0;
  DivMonoNum((metA as real) * 100.0, (metB as real) * 100.0, total as real);
  assert x <= y;
  RoundToIntMono(x, y);
  GradeRankOfPct(metA, total);
  GradeRankOfPct(metB, total);
  PctRankMono(roundToInt(x), roundToInt(y));
}

// SPEC M2
lemma RequiredIdxBounds(enhanced: bool)
  ensures |requiredIdx(enhanced)| == (if enhanced then 7 else 6)
{
}

method TwinCompute(pp: J) returns (o: Out)
  // SPEC S1
  ensures o.template_used == (if Enhanced(pp) then "enhanced" else "standard")
  // SPEC S2
  ensures o.checklist_len == (if o.template_used == "enhanced" then 11 else 7)
  // SPEC S3
  ensures o.required_items_total == (if o.template_used == "enhanced" then 7 else 6)
  // SPEC S4
  ensures 0 <= o.required_items_met && o.required_items_met <= o.required_items_total
  // SPEC S5
  ensures o.missing_count == o.required_items_total - o.required_items_met
  // SPEC S6
  ensures o.completeness_grade == gradeOf(o.required_items_met, o.required_items_total)
  // SPEC S7
  ensures o.completeness_grade == "A" || o.completeness_grade == "B" || o.completeness_grade == "C" || o.completeness_grade == "D" || o.completeness_grade == "F"
  // SPEC S8
  ensures o.required_items_met == o.required_items_total ==> o.completeness_grade == "A"
  // CANDIDATE S9
  ensures o.required_items_met == 0 ==> o.completeness_grade == "F"
  // SPEC S10
  ensures o.in_domain == InDomain(pp)
  // SPEC S11
  ensures |o.evidence_checklist| == o.checklist_len
  // SPEC S12
  ensures forall i :: 0 <= i < |o.evidence_checklist| ==> o.evidence_checklist[i].status == Status(Evidence(pp), i)
  // SPEC S13
  ensures forall i :: 0 <= i < |o.evidence_checklist| ==> o.evidence_checklist[i].item == CatName(i) && o.evidence_checklist[i].source == CatSource(i)
  // SPEC S14
  ensures forall i :: 0 <= i < |o.evidence_checklist| ==> (o.evidence_checklist[i].required <==> i in requiredIdx(Enhanced(pp)))
  // SPEC S15
  ensures o.missing_required_items == MissingNames(o.evidence_checklist, requiredIdx(Enhanced(pp)), 0)
  // SPEC S16
  ensures |o.missing_required_items| == o.missing_count
  // SPEC S17
  ensures Enhanced(pp) ==> o.clause_text == EnhText()
  // SPEC S18
  ensures !Enhanced(pp) ==> o.clause_text == StdPre() + ClauseBody(pp) + StdPost()
  // SPEC S19
  ensures o.eu_20th_note == EuNote()
  // SPEC S20
  ensures o.reference_version == RefVersion()
  // SPEC S21
  ensures o.note == NoteText()
{
  var enhanced := Enhanced(pp);
  var template := if enhanced then "enhanced" else "standard";
  var clause := if enhanced then EnhText() else StdPre() + ClauseBody(pp) + StdPost();
  var ev := Evidence(pp);
  var clen := if enhanced then 11 else 7;
  var checklist := Checklist(ev, clen);
  var heldFlags := Flags(ev);
  var req := requiredIdx(enhanced);
  var total := |req|;
  ChecklistFacts(ev, enhanced, checklist, heldFlags);
  CountHeldBoundsAux(heldFlags, req, 0);
  var met := countHeld(heldFlags, req, 0);
  var names := MissingNames(checklist, req, 0);
  MissingCount(checklist, heldFlags, req, 0);
  var missing := total - met;
  var grade := gradeOf(met, total);
  RequiredIdxBounds(enhanced);
  GradeRange(met, total);
  if met == total {
    GradeFull(met, total);
  }
  if met == 0 {
    GradeZero(met, total);
  }
  o := Out(clause, template, checklist, grade, met, total, names, missing, clen, EuNote(), RefVersion(), NoteText(), InDomain(pp));
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.template_used == (if Enhanced(pp) then "enhanced" else "standard");
  assert o.checklist_len == (if o.template_used == "enhanced" then 11 else 7);
  assert o.required_items_total == (if o.template_used == "enhanced" then 7 else 6);
  assert 0 <= o.required_items_met && o.required_items_met <= o.required_items_total;
  assert o.missing_count == o.required_items_total - o.required_items_met;
  assert o.completeness_grade == gradeOf(o.required_items_met, o.required_items_total);
  assert o.completeness_grade == "A" || o.completeness_grade == "B" || o.completeness_grade == "C" || o.completeness_grade == "D" || o.completeness_grade == "F";
  assert o.required_items_met == o.required_items_total ==> o.completeness_grade == "A";
  assert o.required_items_met == 0 ==> o.completeness_grade == "F";
  assert o.in_domain == InDomain(pp);
  assert |o.evidence_checklist| == o.checklist_len;
  assert forall i :: 0 <= i < |o.evidence_checklist| ==> o.evidence_checklist[i].status == Status(Evidence(pp), i);
  assert forall i :: 0 <= i < |o.evidence_checklist| ==> o.evidence_checklist[i].item == CatName(i) && o.evidence_checklist[i].source == CatSource(i);
  assert forall i :: 0 <= i < |o.evidence_checklist| ==> (o.evidence_checklist[i].required <==> i in requiredIdx(Enhanced(pp)));
  assert o.missing_required_items == MissingNames(o.evidence_checklist, requiredIdx(Enhanced(pp)), 0);
  assert |o.missing_required_items| == o.missing_count;
  assert Enhanced(pp) ==> o.clause_text == EnhText();
  assert !Enhanced(pp) ==> o.clause_text == StdPre() + ClauseBody(pp) + StdPost();
  assert o.eu_20th_note == EuNote();
  assert o.reference_version == RefVersion();
  assert o.note == NoteText();
}

method AssertM1(metA: int, metB: int, total: int)
  requires total > 0
  requires 0 <= metA <= metB <= total
{
  GradeMono(metA, metB, total);
}
