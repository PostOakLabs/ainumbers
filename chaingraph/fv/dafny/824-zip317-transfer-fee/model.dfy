// Dafny model of compute() for the declared-shape conventional transfer-fee recompute.
// policy_parameters is a JSON value carried by the driver with exact decimal numbers:
// finite decimals arrive as integer numerator/denominator pairs, non-finite numbers as tags.
// All fee arithmetic is on unbounded integers.

datatype NumIn = NNaN | NPosInf | NNegInf | NFin(n: int, d: int)
datatype J = JMiss | JNull | JBool(b: bool) | JNum(n: NumIn) | JStr(s: string)
           | JArr(a: seq<J>) | JObj(plain: bool, o: seq<(string, J)>) | JBig | JOther
datatype Opt = None | Some(v: J)
datatype OptI = NoI | SomeI(n: int)

function LookupPairs(ps: seq<(string, J)>, key: string): Opt
  decreases |ps|
{
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else LookupPairs(ps[1..], key)
}

// pp || {} followed by pp[f]: indexing yields a member only for objects.
function Field(pp: Opt, key: string): Opt
{
  if pp.Some? && pp.v.JObj? then LookupPairs(pp.v.o, key) else None
}

const MAXC: int := 9007199254740991
const SHAPE: seq<string> := ["tx_in_total_size", "tx_out_total_size", "n_joinsplit", "n_spends_sapling", "n_outputs_sapling", "n_actions_orchard"]
const IRON: string := "n_actions_ironwood"
const MEMO: string := "n_memo_chunks"
const REV: string := "revision"
const PASS1: seq<string> := SHAPE + [IRON, MEMO, REV]
const R_TEXT: string := "string_in_declared_numeric_field"
const R_DOMAIN: string := "count_or_size_out_of_declared_domain"
const R_REV: string := "revision_above_active_not_implemented"
const R_IRON: string := "draft_revision_action_pool_not_implemented"
const R_MEMO: string := "draft_revision_memo_bundles_not_implemented"

// The exact integer value of a finite decimal, when it is a whole number within the declared range.
function NumOf(nm: NumIn): OptI
{
  match nm
  case NFin(n, d) =>
    if d > 0 && n % d == 0 then
      var q := n / d;
      if 0 <= q <= MAXC then SomeI(q) else NoI
    else NoI
  case _ => NoI
}

// readField: absent (undefined or null), text, a whole number in range, or out of domain.
datatype RF = Absent | Txt | Bad | Ok(n: int)
function Read(a: Opt): RF
{
  if a.None? || a.v.JNull? || a.v.JMiss? then Absent
  else if a.v.JStr? then Txt
  else if a.v.JNum? then (match NumOf(a.v.n) case SomeI(q) => Ok(q) case NoI => Bad)
  else Bad
}
function Val(pp: Opt, f: string): int
{
  var r := Read(Field(pp, f)); if r.Ok? then r.n else 0
}

// Index of the first text field from i on, or -1.
function FirstText(pp: Opt, fs: seq<string>, i: nat): (t: int)
  ensures t == -1 || i <= t < |fs|
  decreases |fs| - i
{
  if i >= |fs| then -1 else if Read(Field(pp, fs[i])).Txt? then i else FirstText(pp, fs, i + 1)
}
// Index of the first out-of-domain field from i on, or -1.
function FirstBad(pp: Opt, fs: seq<string>, i: nat): (t: int)
  decreases |fs| - i
{
  if i >= |fs| then -1 else if Read(Field(pp, fs[i])).Bad? then i else FirstBad(pp, fs, i + 1)
}
function CeilDiv(a: int, b: int): int requires b > 0 { (a + b - 1) / b }
function Max(a: int, b: int): int { if a >= b then a else b }

function Evidence(refused: bool): J
{
  JObj(true, [("record_type", JStr("zip317_conventional_fee")), ("tool_id", JStr("824-zip317-transfer-fee")), ("tool_version", JStr("1.0.0"))]
    + (if refused then [] else [("method", JStr("declared_transaction_shape_recompute")), ("fee_source", JStr("published_conventional_formula")), ("acceptance_not_stated", JBool(true))])
    + [("pii_carried", JBool(false)), ("refused", JBool(refused))])
}

datatype Out =
  | Refused(verdict: string, because: string, field: string, evidence: J, review: bool)
  | Done(verdict: string, fee: int, la: int, transparent: int, sprout: int, sapling: int, orchard: int, marginal: int, grace: int, graceApplied: bool, revision: int, evidence: J, review: bool)

function Refuse(because: string, field: string): Out { Refused("refused", because, field, Evidence(true), true) }

opaque function Compute(pp: Opt): Out
{
  var t := FirstText(pp, PASS1, 0);
  if t >= 0 then Refuse(R_TEXT, PASS1[t])
  else
    var rev := Read(Field(pp, REV));
    var iron := Read(Field(pp, IRON));
    var memo := Read(Field(pp, MEMO));
    var b := FirstBad(pp, SHAPE, 0);
    if rev.Bad? then Refuse(R_DOMAIN, REV)
    else if rev.Ok? && rev.n > 0 then Refuse(R_REV, REV)
    else if iron.Bad? then Refuse(R_DOMAIN, IRON)
    else if iron.Ok? && iron.n > 0 then Refuse(R_IRON, IRON)
    else if memo.Bad? then Refuse(R_DOMAIN, MEMO)
    else if memo.Ok? && memo.n > 0 then Refuse(R_MEMO, MEMO)
    else if b >= 0 then Refuse(R_DOMAIN, SHAPE[b])
    else
      var transparent := Max(CeilDiv(Val(pp, SHAPE[0]), 150), CeilDiv(Val(pp, SHAPE[1]), 34));
      var sprout := 2 * Val(pp, SHAPE[2]);
      var sapling := Max(Val(pp, SHAPE[3]), Val(pp, SHAPE[4]));
      var orchard := Val(pp, SHAPE[5]);
      var la := transparent + sprout + sapling + orchard;
      Done("completed", 5000 * Max(2, la), la, transparent, sprout, sapling, orchard, 5000, 2, la < 2, if rev.Ok? then rev.n else 0, Evidence(false), false)
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Done? <==> forall i :: 0 <= i < 9 ==> (SNone(SF(pp, SA()[i])) || SCount(SF(pp, SA()[i]))) && (i >= 6 ==> SV(pp, SA()[i]) == 0)
  ensures o.Refused? && o.because == "string_in_declared_numeric_field" <==> exists i :: 0 <= i < 9 && SText(SF(pp, SA()[i]))
  ensures o.Refused? && o.because == "string_in_declared_numeric_field" ==> exists i :: 0 <= i < 9 && o.field == SA()[i] && SText(SF(pp, SA()[i])) && forall j :: 0 <= j < i ==> !SText(SF(pp, SA()[j]))
  ensures o.Refused? && o.because != "string_in_declared_numeric_field" ==> exists i :: 0 <= i < 9 && o.field == SB()[i] && SProblem(pp, i) && forall j :: 0 <= j < i ==> !SProblem(pp, j)
  ensures o.Refused? && o.because != "string_in_declared_numeric_field" ==> o.because == (if !SCount(SF(pp, o.field)) then "count_or_size_out_of_declared_domain" else if o.field == "revision" then "revision_above_active_not_implemented" else if o.field == "n_actions_ironwood" then "draft_revision_action_pool_not_implemented" else "draft_revision_memo_bundles_not_implemented")
  ensures o.verdict == (if o.Done? then "completed" else "refused") && o.review == o.Refused? && o.evidence == SEvidence(o.Refused?)
  ensures o.Done? ==> o.transparent == SMax(SCeil(SV(pp, "tx_in_total_size"), 150), SCeil(SV(pp, "tx_out_total_size"), 34))
  ensures o.Done? ==> o.sprout == 2 * SV(pp, "n_joinsplit") && o.orchard == SV(pp, "n_actions_orchard")
  ensures o.Done? ==> o.sapling == SMax(SV(pp, "n_spends_sapling"), SV(pp, "n_outputs_sapling"))
  ensures o.Done? ==> o.la == o.transparent + o.sprout + o.sapling + o.orchard
  ensures o.Done? ==> o.marginal == 5000 && o.grace == 2 && o.fee == o.marginal * SMax(o.grace, o.la)
  ensures o.Done? ==> (o.graceApplied <==> o.la < o.grace) && o.revision == 0
{
  o := Compute(pp);
  FactDone(pp); FactText(pp); FactProblem(pp); FactReason(pp); FactShape(pp);
  DoneFacts(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.Done? <==> forall i :: 0 <= i < 9 ==> (SNone(SF(pp, SA()[i])) || SCount(SF(pp, SA()[i]))) && (i >= 6 ==> SV(pp, SA()[i]) == 0);
  assert o.Refused? && o.because == "string_in_declared_numeric_field" <==> exists i :: 0 <= i < 9 && SText(SF(pp, SA()[i]));
  assert o.Refused? && o.because == "string_in_declared_numeric_field" ==> exists i :: 0 <= i < 9 && o.field == SA()[i] && SText(SF(pp, SA()[i])) && forall j :: 0 <= j < i ==> !SText(SF(pp, SA()[j]));
  assert o.Refused? && o.because != "string_in_declared_numeric_field" ==> exists i :: 0 <= i < 9 && o.field == SB()[i] && SProblem(pp, i) && forall j :: 0 <= j < i ==> !SProblem(pp, j);
  assert o.Refused? && o.because != "string_in_declared_numeric_field" ==> o.because == (if !SCount(SF(pp, o.field)) then "count_or_size_out_of_declared_domain" else if o.field == "revision" then "revision_above_active_not_implemented" else if o.field == "n_actions_ironwood" then "draft_revision_action_pool_not_implemented" else "draft_revision_memo_bundles_not_implemented");
  assert o.verdict == (if o.Done? then "completed" else "refused") && o.review == o.Refused? && o.evidence == SEvidence(o.Refused?);
  assert o.Done? ==> o.transparent == SMax(SCeil(SV(pp, "tx_in_total_size"), 150), SCeil(SV(pp, "tx_out_total_size"), 34));
  assert o.Done? ==> o.sprout == 2 * SV(pp, "n_joinsplit") && o.orchard == SV(pp, "n_actions_orchard");
  assert o.Done? ==> o.sapling == SMax(SV(pp, "n_spends_sapling"), SV(pp, "n_outputs_sapling"));
  assert o.Done? ==> o.la == o.transparent + o.sprout + o.sapling + o.orchard;
  assert o.Done? ==> o.marginal == 5000 && o.grace == 2 && o.fee == o.marginal * SMax(o.grace, o.la);
  assert o.Done? ==> (o.graceApplied <==> o.la < o.grace) && o.revision == 0;
}

// ---- Specification helpers (separate from the model's functions) ----

opaque function SFind(ps: seq<(string, J)>, key: string): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else SFind(ps[1..], key)
}
opaque function SF(pp: Opt, key: string): Opt { if pp.Some? && pp.v.JObj? then SFind(pp.v.o, key) else None }
opaque function SA(): (r: seq<string>) ensures |r| == 9 {
  ["tx_in_total_size", "tx_out_total_size", "n_joinsplit", "n_spends_sapling", "n_outputs_sapling", "n_actions_orchard", "n_actions_ironwood", "n_memo_chunks", "revision"]
}
opaque function SB(): (r: seq<string>) ensures |r| == 9 {
  ["revision", "n_actions_ironwood", "n_memo_chunks", "tx_in_total_size", "tx_out_total_size", "n_joinsplit", "n_spends_sapling", "n_outputs_sapling", "n_actions_orchard"]
}
opaque predicate SNone(a: Opt) { a == None || a == Some(JNull) || a == Some(JMiss) }
opaque predicate SText(a: Opt) { a.Some? && a.v.JStr? }
// A declared count: a whole number from 0 to 2^53 - 1, written out as literals.
opaque predicate SIsCount(nm: NumIn) {
  match nm
  case NFin(n, d) => d > 0 && n % d == 0 && 0 <= n / d <= 9007199254740991
  case _ => false
}
opaque function SCountVal(nm: NumIn): int { match nm case NFin(n, d) => if d > 0 then n / d else 0 case _ => 0 }
opaque predicate SCount(a: Opt) { a.Some? && a.v.JNum? && SIsCount(a.v.n) }
opaque function SV(pp: Opt, f: string): int { var a := SF(pp, f); if a.Some? && a.v.JNum? && SIsCount(a.v.n) then SCountVal(a.v.n) else 0 }
opaque predicate SProblem(pp: Opt, i: int) requires 0 <= i < 9 {
  var a := SF(pp, SB()[i]);
  (!SNone(a) && !SCount(a)) || (i < 3 && SV(pp, SB()[i]) > 0)
}
opaque function SCeil(a: int, b: int): int requires b > 0 { if a % b == 0 then a / b else a / b + 1 }
opaque function SMax(a: int, b: int): int { if a < b then b else a }
opaque function SEvidence(refused: bool): J {
  if refused then JObj(true, [("record_type", JStr("zip317_conventional_fee")), ("tool_id", JStr("824-zip317-transfer-fee")), ("tool_version", JStr("1.0.0")), ("pii_carried", JBool(false)), ("refused", JBool(true))])
  else JObj(true, [("record_type", JStr("zip317_conventional_fee")), ("tool_id", JStr("824-zip317-transfer-fee")), ("tool_version", JStr("1.0.0")), ("method", JStr("declared_transaction_shape_recompute")), ("fee_source", JStr("published_conventional_formula")), ("acceptance_not_stated", JBool(true)), ("pii_carried", JBool(false)), ("refused", JBool(false))])
}

// ---- Lemmas ----

lemma FindEq(ps: seq<(string, J)>, key: string) ensures SFind(ps, key) == LookupPairs(ps, key) decreases |ps| { reveal SFind(); if |ps| > 0 { FindEq(ps[1..], key); } }
lemma FieldEq(pp: Opt, key: string) ensures SF(pp, key) == Field(pp, key) { reveal SF(); if pp.Some? && pp.v.JObj? { FindEq(pp.v.o, key); } }

lemma ReadFacts(pp: Opt, f: string)
  ensures Read(Field(pp, f)).Absent? <==> SNone(SF(pp, f))
  ensures Read(Field(pp, f)).Txt? <==> SText(SF(pp, f))
  ensures Read(Field(pp, f)).Ok? <==> SCount(SF(pp, f))
  ensures Val(pp, f) == SV(pp, f)
  ensures Read(Field(pp, f)).Ok? ==> Read(Field(pp, f)).n == SV(pp, f) >= 0
  ensures !Read(Field(pp, f)).Ok? ==> SV(pp, f) == 0
{
  FieldEq(pp, f);
  reveal SNone(), SText(), SCount(), SV(), SIsCount(), SCountVal();
  assert MAXC == 9007199254740991;
  var a := Field(pp, f);
  if a.Some? && a.v.JNum? {
    match a.v.n {
      case NFin(n, d) =>
      case _ =>
    }
  }
}

lemma FirstTextFacts(pp: Opt, fs: seq<string>, i: nat)
  ensures var t := FirstText(pp, fs, i); (t == -1 && forall j :: i <= j < |fs| ==> !Read(Field(pp, fs[j])).Txt?) || (i <= t < |fs| && Read(Field(pp, fs[t])).Txt? && forall j :: i <= j < t ==> !Read(Field(pp, fs[j])).Txt?)
  decreases |fs| - i
{ if i < |fs| { FirstTextFacts(pp, fs, i + 1); } }

lemma FirstBadFacts(pp: Opt, fs: seq<string>, i: nat)
  ensures var t := FirstBad(pp, fs, i); (t == -1 && forall j :: i <= j < |fs| ==> !Read(Field(pp, fs[j])).Bad?) || (i <= t < |fs| && Read(Field(pp, fs[t])).Bad? && forall j :: i <= j < t ==> !Read(Field(pp, fs[j])).Bad?)
  decreases |fs| - i
{ if i < |fs| { FirstBadFacts(pp, fs, i + 1); } }

lemma Names()
  ensures PASS1 == SA() && SB() == [REV, IRON, MEMO] + SHAPE
  ensures REV != IRON && REV != MEMO && IRON != MEMO && R_TEXT != R_DOMAIN && R_TEXT != R_REV && R_TEXT != R_IRON && R_TEXT != R_MEMO
{
  reveal SA(), SB();
  assert |REV| == 8 && |IRON| == 18 && |MEMO| == 13;
  assert |R_TEXT| == 32 && |R_DOMAIN| == 36 && |R_REV| == 37 && |R_IRON| == 42 && |R_MEMO| == 43;
}

lemma Bridge(pp: Opt)
  ensures PASS1 == SA() && SB() == [REV, IRON, MEMO] + SHAPE
  ensures REV != IRON && REV != MEMO && IRON != MEMO && R_TEXT != R_DOMAIN && R_TEXT != R_REV && R_TEXT != R_IRON && R_TEXT != R_MEMO
  ensures forall i :: 0 <= i < 9 ==> (Read(Field(pp, SA()[i])).Txt? <==> SText(SF(pp, SA()[i]))) && (Read(Field(pp, SA()[i])).Absent? <==> SNone(SF(pp, SA()[i]))) && (Read(Field(pp, SA()[i])).Ok? <==> SCount(SF(pp, SA()[i]))) && Val(pp, SA()[i]) == SV(pp, SA()[i])
  ensures forall i :: 0 <= i < 9 ==> !Read(Field(pp, SB()[i])).Txt? ==> (SProblem(pp, i) <==> Read(Field(pp, SB()[i])).Bad? || (i < 3 && Read(Field(pp, SB()[i])).Ok? && Read(Field(pp, SB()[i])).n > 0))
  ensures (exists i :: 0 <= i < 9 && SText(SF(pp, SA()[i]))) <==> FirstText(pp, PASS1, 0) >= 0
{
  Names();
  var A := SA(); var B := SB();
  assert A == ["tx_in_total_size", "tx_out_total_size", "n_joinsplit", "n_spends_sapling", "n_outputs_sapling", "n_actions_orchard", "n_actions_ironwood", "n_memo_chunks", "revision"] by { reveal SA(); }
  assert B == ["revision", "n_actions_ironwood", "n_memo_chunks", "tx_in_total_size", "tx_out_total_size", "n_joinsplit", "n_spends_sapling", "n_outputs_sapling", "n_actions_orchard"] by { reveal SB(); }
  assert {:split_here} true;
  ReadFacts(pp, A[0]); ReadFacts(pp, A[1]); ReadFacts(pp, A[2]);
  assert {:split_here} true;
  ReadFacts(pp, A[3]); ReadFacts(pp, A[4]); ReadFacts(pp, A[5]);
  assert {:split_here} true;
  ReadFacts(pp, A[6]); ReadFacts(pp, A[7]); ReadFacts(pp, A[8]);
  assert {:split_here} true;
  ReadFacts(pp, B[0]); ReadFacts(pp, B[1]); ReadFacts(pp, B[2]);
  assert {:split_here} true;
  ReadFacts(pp, B[3]); ReadFacts(pp, B[4]); ReadFacts(pp, B[5]);
  assert {:split_here} true;
  ReadFacts(pp, B[6]); ReadFacts(pp, B[7]); ReadFacts(pp, B[8]);
  assert {:split_here} true;
  forall i | 0 <= i < 9 ensures (Read(Field(pp, A[i])).Txt? <==> SText(SF(pp, A[i]))) && (Read(Field(pp, A[i])).Absent? <==> SNone(SF(pp, A[i]))) && (Read(Field(pp, A[i])).Ok? <==> SCount(SF(pp, A[i]))) && Val(pp, A[i]) == SV(pp, A[i]) {
    if i == 0 { assert A[i] == A[0]; } else if i == 1 { assert A[i] == A[1]; } else if i == 2 { assert A[i] == A[2]; }
    else if i == 3 { assert A[i] == A[3]; } else if i == 4 { assert A[i] == A[4]; } else if i == 5 { assert A[i] == A[5]; }
    else if i == 6 { assert A[i] == A[6]; } else if i == 7 { assert A[i] == A[7]; } else { assert i == 8 && A[i] == A[8]; }
  }
  assert {:split_here} true;
  forall i | 0 <= i < 9 ensures !Read(Field(pp, SB()[i])).Txt? ==> (SProblem(pp, i) <==> Read(Field(pp, SB()[i])).Bad? || (i < 3 && Read(Field(pp, SB()[i])).Ok? && Read(Field(pp, SB()[i])).n > 0)) {
    reveal SProblem();
    if i == 0 { assert i < 3 && SB()[i] == B[0]; } else if i == 1 { assert i < 3 && SB()[i] == B[1]; } else if i == 2 { assert i < 3 && SB()[i] == B[2]; }
    else if i == 3 { assert i >= 3 && SB()[i] == B[3]; } else if i == 4 { assert i >= 3 && SB()[i] == B[4]; } else if i == 5 { assert i >= 3 && SB()[i] == B[5]; }
    else if i == 6 { assert i >= 3 && SB()[i] == B[6]; } else if i == 7 { assert i >= 3 && SB()[i] == B[7]; } else { assert i == 8 && i >= 3 && SB()[i] == B[8]; }
  }
  assert {:split_here} true;
  FirstTextFacts(pp, PASS1, 0);
}

lemma Branches(pp: Opt)
  ensures var t := FirstText(pp, PASS1, 0); t >= 0 ==> Compute(pp) == Refuse(R_TEXT, PASS1[t])
  ensures FirstText(pp, PASS1, 0) < 0 ==> forall i :: 0 <= i < 9 ==> !Read(Field(pp, SB()[i])).Txt?
  ensures FirstText(pp, PASS1, 0) < 0 && Compute(pp).Refused? ==> exists i :: 0 <= i < 9 && Compute(pp).field == SB()[i] && SProblem(pp, i) && forall j :: 0 <= j < i ==> !SProblem(pp, j)
  ensures FirstText(pp, PASS1, 0) < 0 ==> (Compute(pp).Done? <==> forall i :: 0 <= i < 9 ==> !SProblem(pp, i))
{
  reveal Compute();
  Bridge(pp);
  var A := SA(); var B := SB();
  FirstTextFacts(pp, PASS1, 0);
  FirstBadFacts(pp, SHAPE, 0);
  var o := Compute(pp);
  if FirstText(pp, PASS1, 0) < 0 {
    forall i | 0 <= i < 9 ensures !Read(Field(pp, B[i])).Txt? { assert B[i] in A; var k :| 0 <= k < 9 && A[k] == B[i]; }
    if Read(Field(pp, REV)).Bad? || (Read(Field(pp, REV)).Ok? && Read(Field(pp, REV)).n > 0) {
      assert o.field == B[0] && SProblem(pp, 0);
    } else if Read(Field(pp, IRON)).Bad? || (Read(Field(pp, IRON)).Ok? && Read(Field(pp, IRON)).n > 0) {
      assert o.field == B[1] && SProblem(pp, 1) && !SProblem(pp, 0);
    } else if Read(Field(pp, MEMO)).Bad? || (Read(Field(pp, MEMO)).Ok? && Read(Field(pp, MEMO)).n > 0) {
      assert o.field == B[2] && SProblem(pp, 2) && !SProblem(pp, 0) && !SProblem(pp, 1);
    } else if FirstBad(pp, SHAPE, 0) >= 0 {
      var b := FirstBad(pp, SHAPE, 0);
      assert o.field == B[b + 3] && SProblem(pp, b + 3);
      forall j | 0 <= j < b + 3 ensures !SProblem(pp, j) { if j >= 3 { assert B[j] == SHAPE[j - 3]; } }
    } else {
      assert o.Done?;
      forall i | 0 <= i < 9 ensures !SProblem(pp, i) { if i >= 3 { assert B[i] == SHAPE[i - 3]; } }
    }
  }
}

lemma FactDone(pp: Opt)
  ensures var o := Compute(pp); o.Done? <==> forall i :: 0 <= i < 9 ==> (SNone(SF(pp, SA()[i])) || SCount(SF(pp, SA()[i]))) && (i >= 6 ==> SV(pp, SA()[i]) == 0)
{
  Bridge(pp); Branches(pp);
  var A := SA(); var B := SB();
  if FirstText(pp, PASS1, 0) >= 0 {
    var t := FirstText(pp, PASS1, 0);
    FirstTextFacts(pp, PASS1, 0);
    assert !(SNone(SF(pp, A[t])) || SCount(SF(pp, A[t]))) by { reveal SNone(), SText(), SCount(); }
  } else {
    forall i | 0 <= i < 9 ensures (SNone(SF(pp, A[i])) || SCount(SF(pp, A[i]))) && (i >= 6 ==> SV(pp, A[i]) == 0) <==> !SProblem(pp, if i < 6 then i + 3 else if i == 6 then 1 else if i == 7 then 2 else 0) {
      var k := if i < 6 then i + 3 else if i == 6 then 1 else if i == 7 then 2 else 0;
      assert A[i] == B[k];
      reveal SProblem();
    }
    if Compute(pp).Done? {
    } else {
      var k :| 0 <= k < 9 && SProblem(pp, k);
      var i := if k >= 3 then k - 3 else if k == 1 then 6 else if k == 2 then 7 else 8;
      assert A[i] == B[k];
    }
  }
}

lemma FactText(pp: Opt)
  ensures var o := Compute(pp); o.Refused? && o.because == "string_in_declared_numeric_field" <==> exists i :: 0 <= i < 9 && SText(SF(pp, SA()[i]))
  ensures var o := Compute(pp); o.Refused? && o.because == "string_in_declared_numeric_field" ==> exists i :: 0 <= i < 9 && o.field == SA()[i] && SText(SF(pp, SA()[i])) && forall j :: 0 <= j < i ==> !SText(SF(pp, SA()[j]))
{
  Bridge(pp); Branches(pp);
  FirstTextFacts(pp, PASS1, 0);
  reveal Compute();
}

lemma FactProblem(pp: Opt)
  ensures var o := Compute(pp); o.Refused? && o.because != "string_in_declared_numeric_field" ==> exists i :: 0 <= i < 9 && o.field == SB()[i] && SProblem(pp, i) && forall j :: 0 <= j < i ==> !SProblem(pp, j)
{
  Bridge(pp); Branches(pp);
  reveal Compute();
}

lemma FactReason(pp: Opt)
  ensures var o := Compute(pp); o.Refused? && o.because != "string_in_declared_numeric_field" ==> o.because == (if !SCount(SF(pp, o.field)) then "count_or_size_out_of_declared_domain" else if o.field == "revision" then "revision_above_active_not_implemented" else if o.field == "n_actions_ironwood" then "draft_revision_action_pool_not_implemented" else "draft_revision_memo_bundles_not_implemented")
{
  Bridge(pp); Branches(pp);
  reveal Compute();
  var A := SA(); var B := SB();
  ReadFacts(pp, REV); ReadFacts(pp, IRON); ReadFacts(pp, MEMO);
  FirstBadFacts(pp, SHAPE, 0);
  var b := FirstBad(pp, SHAPE, 0);
  if b >= 0 { ReadFacts(pp, SHAPE[b]); }
}

lemma FactShape(pp: Opt)
  ensures var o := Compute(pp); o.verdict == (if o.Done? then "completed" else "refused") && o.review == o.Refused? && o.evidence == SEvidence(o.Refused?)
{
  reveal Compute(), SEvidence();
  assert Evidence(true) == SEvidence(true);
  assert Evidence(false) == SEvidence(false);
}

lemma DivUnique(x: int, b: int, q: int, r: int) requires b > 0 && x == q * b + r && 0 <= r < b ensures x / b == q {
  var d := q - x / b;
  assert d * b == x % b - r;
  if d > 0 { assert d * b == (d - 1) * b + b; assert (d - 1) * b >= 0; } else if d < 0 { assert d * b == (d + 1) * b - b; assert (d + 1) * b <= 0; }
}

lemma CeilEq(a: int, b: int) requires a >= 0 && b > 0 ensures CeilDiv(a, b) == SCeil(a, b) {
  reveal SCeil();
  var q, r := a / b, a % b;
  if r == 0 { DivUnique(a + b - 1, b, q, b - 1); } else { DivUnique(a + b - 1, b, q + 1, r - 1); }
}

lemma DoneFacts(pp: Opt)
  ensures var o := Compute(pp); o.Done? ==> o.transparent == SMax(SCeil(SV(pp, "tx_in_total_size"), 150), SCeil(SV(pp, "tx_out_total_size"), 34))
  ensures var o := Compute(pp); o.Done? ==> o.sprout == 2 * SV(pp, "n_joinsplit") && o.orchard == SV(pp, "n_actions_orchard")
  ensures var o := Compute(pp); o.Done? ==> o.sapling == SMax(SV(pp, "n_spends_sapling"), SV(pp, "n_outputs_sapling"))
  ensures var o := Compute(pp); o.Done? ==> o.la == o.transparent + o.sprout + o.sapling + o.orchard
  ensures var o := Compute(pp); o.Done? ==> o.marginal == 5000 && o.grace == 2 && o.fee == o.marginal * SMax(o.grace, o.la)
  ensures var o := Compute(pp); o.Done? ==> (o.graceApplied <==> o.la < o.grace) && o.revision == 0
{
  reveal Compute(), SMax();
  var o := Compute(pp);
  if o.Done? {
    forall i | 0 <= i < 6 ensures Val(pp, SHAPE[i]) == SV(pp, SHAPE[i]) && SV(pp, SHAPE[i]) >= 0 { ReadFacts(pp, SHAPE[i]); reveal SV(); }
    CeilEq(SV(pp, SHAPE[0]), 150);
    CeilEq(SV(pp, SHAPE[1]), 34);
  }
}

// ---- Witness lemmas ----

lemma NoTextFrom(pp: Opt, fs: seq<string>, i: nat) requires forall j :: i <= j < |fs| ==> !Read(Field(pp, fs[j])).Txt? ensures FirstText(pp, fs, i) == -1 decreases |fs| - i {
  if i < |fs| { NoTextFrom(pp, fs, i + 1); }
}
lemma NoBadFrom(pp: Opt, fs: seq<string>, i: nat) requires forall j :: i <= j < |fs| ==> !Read(Field(pp, fs[j])).Bad? ensures FirstBad(pp, fs, i) == -1 decreases |fs| - i {
  if i < |fs| { NoBadFrom(pp, fs, i + 1); }
}
lemma TextAt(pp: Opt, fs: seq<string>, i: nat, k: nat) requires i <= k < |fs| && Read(Field(pp, fs[k])).Txt? && forall j :: i <= j < k ==> !Read(Field(pp, fs[j])).Txt? ensures FirstText(pp, fs, i) == k decreases k - i {
  if i < k { TextAt(pp, fs, i + 1, k); }
}
lemma LookupAbsent(ps: seq<(string, J)>, k: string) requires forall a :: 0 <= a < |ps| ==> ps[a].0 != k ensures LookupPairs(ps, k) == None decreases |ps| {
  if |ps| > 0 { LookupAbsent(ps[1..], k); }
}

// The published shape: 300 input bytes, 34 output bytes, one JoinSplit, Sapling 1 / 2, one Orchard action:
// 2 + 2 + 2 + 1 = 7 logical actions and a fee of 35,000 zatoshi.
lemma WitnessMixed()
  ensures var o := Compute(Some(JObj(true, [(SHAPE[0], JNum(NFin(300, 1))), (SHAPE[1], JNum(NFin(34, 1))), (SHAPE[2], JNum(NFin(1, 1))), (SHAPE[3], JNum(NFin(1, 1))), (SHAPE[4], JNum(NFin(2, 1))), (SHAPE[5], JNum(NFin(1, 1)))])));
    o.Done? && o.fee == 35000 && o.la == 7 && o.transparent == 2 && !o.graceApplied
{
  var pp := Some(JObj(true, [(SHAPE[0], JNum(NFin(300, 1))), (SHAPE[1], JNum(NFin(34, 1))), (SHAPE[2], JNum(NFin(1, 1))), (SHAPE[3], JNum(NFin(1, 1))), (SHAPE[4], JNum(NFin(2, 1))), (SHAPE[5], JNum(NFin(1, 1)))]));
  reveal Compute();
  Distinct();
  var ps := pp.v.o;
  assert forall i :: 0 <= i < 6 ==> ps[i].0 == PASS1[i];
  forall i | 0 <= i < 6 ensures Field(pp, SHAPE[i]) == Some(ps[i].1) { LookupAt(ps, i); }
  forall k | 6 <= k < 9 ensures Field(pp, PASS1[k]) == None { LookupAbsent(ps, PASS1[k]); }
  assert PASS1[6] == IRON && PASS1[7] == MEMO && PASS1[8] == REV;
  NoTextFrom(pp, PASS1, 0);
  NoBadFrom(pp, SHAPE, 0);
}

// An empty shape has no actions; the grace window raises the fee to two actions, 10,000 zatoshi.
lemma WitnessEmpty()
  ensures var o := Compute(Some(JObj(true, []))); o.Done? && o.fee == 10000 && o.la == 0 && o.graceApplied
{
  reveal Compute();
  NoTextFrom(Some(JObj(true, [])), PASS1, 0);
  NoBadFrom(Some(JObj(true, [])), SHAPE, 0);
}

// Text in the revision and a fraction in n_joinsplit: the text check comes first and names revision.
lemma WitnessTextFirst()
  ensures Compute(Some(JObj(true, [(SHAPE[2], JNum(NFin(1, 2))), (REV, JStr("1"))]))) == Refuse(R_TEXT, REV)
{
  var pp := Some(JObj(true, [(SHAPE[2], JNum(NFin(1, 2))), (REV, JStr("1"))]));
  reveal Compute();
  Distinct();
  var ps := pp.v.o;
  assert ps[0].0 == PASS1[2] && ps[1].0 == PASS1[8];
  LookupAt(ps, 0); LookupAt(ps, 1);
  assert Field(pp, PASS1[2]) == Some(JNum(NFin(1, 2))) && Field(pp, PASS1[8]) == Some(JStr("1"));
  forall k | 0 <= k < 8 && k != 2 ensures Field(pp, PASS1[k]) == None { LookupAbsent(ps, PASS1[k]); }
  TextAt(pp, PASS1, 0, 8);
}

// A fractional or non-finite count is outside the declared domain, even when no text is present.
lemma WitnessNonIntegerAndInfinity()
  ensures Compute(Some(JObj(true, [(SHAPE[2], JNum(NFin(3, 2)))]))) == Refuse(R_DOMAIN, SHAPE[2])
  ensures Compute(Some(JObj(true, [(SHAPE[2], JNum(NPosInf))]))) == Refuse(R_DOMAIN, SHAPE[2])
{
  var frac := Some(JObj(true, [(SHAPE[2], JNum(NFin(3, 2)))]));
  var inf := Some(JObj(true, [(SHAPE[2], JNum(NPosInf))]));
  reveal NumOf(), Read();
  Distinct();
  var ps := frac.v.o;
  assert ps[0].0 == PASS1[2];
  LookupAt(ps, 0);
  assert PASS1[6] == IRON && PASS1[7] == MEMO && PASS1[8] == REV;
  assert Field(frac, PASS1[0]) == None by { LookupAbsent(ps, PASS1[0]); }
  assert Field(frac, PASS1[1]) == None by { LookupAbsent(ps, PASS1[1]); }
  assert Field(frac, PASS1[3]) == None by { LookupAbsent(ps, PASS1[3]); }
  assert Field(frac, PASS1[4]) == None by { LookupAbsent(ps, PASS1[4]); }
  assert Field(frac, PASS1[5]) == None by { LookupAbsent(ps, PASS1[5]); }
  assert Field(frac, PASS1[6]) == None by { LookupAbsent(ps, PASS1[6]); }
  assert Field(frac, PASS1[7]) == None by { LookupAbsent(ps, PASS1[7]); }
  assert Field(frac, PASS1[8]) == None by { LookupAbsent(ps, PASS1[8]); }
  NoTextFrom(frac, PASS1, 0);
  assert FirstBad(frac, SHAPE, 0) == 2 by {
    reveal FirstBad();
    assert Read(Field(frac, SHAPE[0])).Absent? && Read(Field(frac, SHAPE[1])).Absent? && Read(Field(frac, SHAPE[2])).Bad?;
  }
  var pi := inf.v.o;
  assert pi[0].0 == PASS1[2];
  LookupAt(pi, 0);
  assert Field(inf, PASS1[0]) == None by { LookupAbsent(pi, PASS1[0]); }
  assert Field(inf, PASS1[1]) == None by { LookupAbsent(pi, PASS1[1]); }
  assert Field(inf, PASS1[3]) == None by { LookupAbsent(pi, PASS1[3]); }
  assert Field(inf, PASS1[4]) == None by { LookupAbsent(pi, PASS1[4]); }
  assert Field(inf, PASS1[5]) == None by { LookupAbsent(pi, PASS1[5]); }
  assert Field(inf, PASS1[6]) == None by { LookupAbsent(pi, PASS1[6]); }
  assert Field(inf, PASS1[7]) == None by { LookupAbsent(pi, PASS1[7]); }
  assert Field(inf, PASS1[8]) == None by { LookupAbsent(pi, PASS1[8]); }
  NoTextFrom(inf, PASS1, 0);
  assert FirstBad(inf, SHAPE, 0) == 2 by {
    reveal FirstBad();
    assert Read(Field(inf, SHAPE[0])).Absent? && Read(Field(inf, SHAPE[1])).Absent? && Read(Field(inf, SHAPE[2])).Bad?;
  }
  reveal Compute();
}

lemma Distinct()
  ensures forall a, b :: 0 <= a < b < 9 ==> PASS1[a] != PASS1[b]
{
  forall a, b | 0 <= a < b < 9 ensures PASS1[a] != PASS1[b] { if |PASS1[a]| == |PASS1[b]| { assert PASS1[a][0] != PASS1[b][0] || PASS1[a][2] != PASS1[b][2]; } }
}
lemma LookupAt(ps: seq<(string, J)>, i: int) requires 0 <= i < |ps| && forall a, b :: 0 <= a < b < |ps| ==> ps[a].0 != ps[b].0 ensures LookupPairs(ps, ps[i].0) == Some(ps[i].1) decreases |ps| {
  if i > 0 { LookupAt(ps[1..], i - 1); }
}
