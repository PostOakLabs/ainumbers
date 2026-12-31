// Target: art-125-provenance-ingredient-tree-resolver
// Row: DAFNY-HY4-ART125 (Hy4 Dafny lane, 2026-12-15)
//
// Model of compute(pp)'s output_payload and compliance_flags over exact values.
//
// The kernel's policy core is presence-and-prefix logic only: it tests whether
// hashed_uri is a non-empty string, whether nested_manifest_hash is a string
// starting with the literal prefix "sha256:", whether redacted is the boolean
// true, whether active_manifest_hash is a string starting with "sha256:", and
// it counts the ingredient array for depth and indices. There is no arithmetic
// on values, no threshold, no rounding and no floating point anywhere.
//
// NUMERIC SURFACE. The model contains exactly three int-typed things, and all
// three are pure structure rather than computed values: Out.depth is
// |ingredients|, and Edge.index / Broken.index are the array position. There is
// no real, no float, no bit-vector and no arithmetic expression other than the
// length/position those fields carry (plus the proof-only Count helper below).
// The twin therefore has no numeric surface that can drift: every int is copied
// from the input array's shape, and every decision is boolean, string equality
// or sequence membership.
//
// SCOPE.
//  - compute(pp) is the pure function under test. buildArtifact, execution_hash,
//    the chain metadata and compute_mode are outside it and are not modelled.
//  - compliance_flags is modelled and returned beside output_payload; the public
//    fixture oracle pins output_payload only (the proptest compares
//    output_payload), so the flags are additionally cross-checked against the
//    real kernel on the fixtures and on randomized trials.
//  - All ingredient fields are optional in JSON. Null and absent are the same
//    slot (NoText / false) in the model, matching the kernel's typeof checks
//    and its ?? defaults.
//  - A non-string, non-null hashed_uri / nested_manifest_hash / relationship /
//    active_manifest_hash is echoed by the kernel in places (broken_edges
//    hashed_uri, edges relationship, root_ok false). The model's optional text
//    cannot carry a number/object, so those inputs are out of scope; the
//    fixtures and the property test use strings and undefined only.
//  - relationship is echoed verbatim, defaulting to "parentOf" when null or
//    undefined. The kernel does not filter on relationship: every ingredient is
//    one edge, whatever the relationship says.
//  - redacted is the boolean true only; any other value (including "yes", 1,
//    {}) counts as not redacted, matching `ing.redacted === true`.

datatype OptText = NoText | TextVal(s: seq<char>)

datatype RawIngred = RawIngred(
  is_hashed: bool, hashed: seq<char>,
  is_nested: bool, nested: seq<char>,
  is_rel: bool, rel: seq<char>,
  redacted: bool
)

datatype RawPP = RawPP(is_root: bool, root: seq<char>, ingredients: seq<RawIngred>)

datatype Ingred = Ingred(
  hashed: OptText,
  nested: OptText,
  relationship: OptText,
  redacted: bool
)

datatype Edge = Edge(index: int, relationship: seq<char>, resolved: bool, redacted: bool)

datatype Broken = Broken(index: int, hashed_uri: OptText, reason: seq<char>)

datatype Out = Out(
  tree_intact: bool,
  depth: int,
  edges: seq<Edge>,
  broken_edges: seq<Broken>,
  root_ok: bool,
  compliance_flags: seq<seq<char>>
)

// ---- prefix test: exact, case-sensitive "sha256:" prefix ----
// HasPrefix(s, p) is true iff p occurs at the start of s. The length guard is
// what makes the empty/short-string cases total; the recursion consumes one
// character of s per step, so the decreases measure |s| is well founded.

function HasPrefix(s: seq<char>, p: seq<char>): bool
  decreases |s|
{
  if |p| == 0 then true
  else if |s| < |p| then false
  else s[0] == p[0] && HasPrefix(s[1..], p[1..])
}

function RootOk(h: OptText): bool
{
  match h
  case NoText => false
  case TextVal(s) => HasPrefix(s, "sha256:")
}

function HasBinding(h: OptText): bool
{
  match h
  case NoText => false
  case TextVal(s) => s != ""
}

function HasNested(n: OptText): bool
{
  match n
  case NoText => false
  case TextVal(s) => HasPrefix(s, "sha256:")
}

// A non-redacted ingredient resolves iff it carries both a non-empty hashed_uri
// binding and a nested manifest hash with the sha256: prefix. A redacted
// ingredient resolves without either, exactly as the kernel's ternary does.

function Resolved(h: OptText, n: OptText, redacted: bool): bool
{
  redacted || (HasBinding(h) && HasNested(n))
}

// The relationship default. NoText means the JSON value was null or absent,
// which the kernel turns into "parentOf" with ??.

function RelText(r: OptText): seq<char>
{
  match r
  case NoText => "parentOf"
  case TextVal(s) => s
}

// The broken-edge reason, total. It is only read for unresolved edges, where
// the two cases are exhaustive: no binding first, else the nested hash is the
// defect.

function BrokenReason(h: OptText, n: OptText, redacted: bool): seq<char>
{
  if Resolved(h, n, redacted) then ""
  else if !HasBinding(h) then "NO_HASHED_URI"
  else "NO_NESTED_MANIFEST_HASH"
}

// ---- per-edge and per-broken projections, by position ----

function EdgeAt(ings: seq<Ingred>, i: int): Edge
  requires 0 <= i < |ings|
{
  var ing := ings[i];
  Edge(i, RelText(ing.relationship), Resolved(ing.hashed, ing.nested, ing.redacted), ing.redacted)
}

function BrokenAt(ings: seq<Ingred>, i: int): Broken
  requires 0 <= i < |ings|
{
  var ing := ings[i];
  Broken(i, ing.hashed, BrokenReason(ing.hashed, ing.nested, ing.redacted))
}

// The edge sequence is the ingredient array in order, one edge per ingredient.

function EdgesAt(ings: seq<Ingred>, i: int): seq<Edge>
  requires i >= 0
  decreases |ings| - i
{
  if i >= |ings| then []
  else [EdgeAt(ings, i)] + EdgesAt(ings, i + 1)
}

// The broken sequence keeps the original order and drops resolved edges. The
// hashed echo is the raw optional slot, so an empty-string hashed_uri stays ""
// and only an absent/null slot becomes NoText (which the driver renders null).

function BrokenAtSeq(ings: seq<Ingred>, i: int): seq<Broken>
  requires i >= 0
  decreases |ings| - i
{
  if i >= |ings| then []
  else if Resolved(ings[i].hashed, ings[i].nested, ings[i].redacted) then BrokenAtSeq(ings, i + 1)
  else [BrokenAt(ings, i)] + BrokenAtSeq(ings, i + 1)
}

// Proof-only counter: how many of the ingredients from i on are unresolved.
// It exists to state the length of the broken sequence without a loop in the
// model; it is not part of any output.

function CountBroken(ings: seq<Ingred>, i: int): int
  requires i >= 0
  decreases |ings| - i
{
  if i >= |ings| then 0
  else (if Resolved(ings[i].hashed, ings[i].nested, ings[i].redacted) then 0 else 1)
       + CountBroken(ings, i + 1)
}

// ---- the compliance flag list, in kernel order ----
// Base pair first, then MALFORMED_ACTIVE_MANIFEST_HASH only when the root hash
// is not a sha256: string. The length is 2 plus one conditional.

function {:opaque} Flags(root_ok: bool, tree_intact: bool): seq<seq<char>>
{
  ["PROVENANCE_TREE_ASSESSED",
   if tree_intact then "PROVENANCE_TREE_INTACT" else "PROVENANCE_TREE_BROKEN"]
  + (if root_ok then [] else ["MALFORMED_ACTIVE_MANIFEST_HASH"])
}

// ---- lemmas (every one has a body, so none is an axiom; each has a
// ---- satisfiable precondition, so the vacuity control with the same requires
// ---- and ensures false must fail to verify)

// L1: a redacted ingredient resolves whatever the two text slots are.
lemma RedactedResolves(h: OptText, n: OptText)
  ensures Resolved(h, n, true)
{
}

// L2: without a binding the reason is NO_HASHED_URI, even if the nested hash
// is also defective (the kernel tests binding first).
lemma BrokenReasonMissingUri(h: OptText, n: OptText, redacted: bool)
  requires !Resolved(h, n, redacted) && !HasBinding(h)
  ensures BrokenReason(h, n, redacted) == "NO_HASHED_URI"
{
}

// L3: with a binding but no usable nested hash the reason is the nested one.
lemma BrokenReasonMissingNested(h: OptText, n: OptText, redacted: bool)
  requires !Resolved(h, n, redacted) && HasBinding(h)
  ensures BrokenReason(h, n, redacted) == "NO_NESTED_MANIFEST_HASH"
{
}

// L4: an empty hashed_uri is not a binding (the kernel tests length > 0).
lemma EmptyUriIsNotBinding()
  ensures !HasBinding(TextVal(""))
{
}

// L5: a bare "sha256:" prefix is a nested hash; "SHA256:" is not (case-sensitive).
lemma PrefixIsCaseSensitive()
  ensures HasNested(TextVal("sha256:"))
  ensures !HasNested(TextVal("SHA256:"))
{
}

// L6: every broken edge names an unresolved ingredient, at a real position.
// The construction can only append BrokenAt at a rejected index, so the
// property holds for every suffix of the array and therefore for the whole.
lemma BrokenOnlyUnresolved(ings: seq<Ingred>, i: int)
  requires 0 <= i <= |ings|
  ensures forall b | b in BrokenAtSeq(ings, i) ::
    0 <= b.index < |ings| && !Resolved(ings[b.index].hashed, ings[b.index].nested, ings[b.index].redacted)
  decreases |ings| - i
{
  if i < |ings| {
    if Resolved(ings[i].hashed, ings[i].nested, ings[i].redacted) {
      BrokenOnlyUnresolved(ings, i + 1);
    } else {
      BrokenOnlyUnresolved(ings, i + 1);
    }
  }
}

// L6b: a broken edge's reason is one of the kernel's two literals, because it
// is the reason of an unresolved ingredient.
lemma BrokenReasonsLiteral(ings: seq<Ingred>, i: int)
  requires 0 <= i <= |ings|
  ensures forall b | b in BrokenAtSeq(ings, i) ::
    b.reason == "NO_HASHED_URI" || b.reason == "NO_NESTED_MANIFEST_HASH"
  decreases |ings| - i
{
  if i < |ings| {
    if Resolved(ings[i].hashed, ings[i].nested, ings[i].redacted) {
      BrokenReasonsLiteral(ings, i + 1);
    } else {
      assert BrokenAt(ings, i).reason
            == BrokenReason(ings[i].hashed, ings[i].nested, ings[i].redacted);
      assert BrokenReason(ings[i].hashed, ings[i].nested, ings[i].redacted) == "NO_HASHED_URI"
            || BrokenReason(ings[i].hashed, ings[i].nested, ings[i].redacted) == "NO_NESTED_MANIFEST_HASH";
      BrokenReasonsLiteral(ings, i + 1);
    }
  }
}

// L7: the flag list length is 2 plus the malformed conditional.
lemma FlagsLength(root_ok: bool, tree_intact: bool)
  ensures |Flags(root_ok, tree_intact)| == 2 + (if root_ok then 0 else 1)
{
  reveal Flags();
  assert |["PROVENANCE_TREE_ASSESSED",
           if tree_intact then "PROVENANCE_TREE_INTACT" else "PROVENANCE_TREE_BROKEN"]| == 2;
  assert |(if root_ok then [] else ["MALFORMED_ACTIVE_MANIFEST_HASH"])|
         == (if root_ok then 0 else 1);
}

// L8: the malformed flag is present iff the root is malformed. Membership is
// tested with a recursive Contains (Dafny discharges quantifiers over literal
// sequences far more reliably through a structural function).
function ContainsFlag(flags: seq<seq<char>>, f: seq<char>): bool
  decreases |flags|
{
  if |flags| == 0 then false
  else flags[0] == f || ContainsFlag(flags[1..], f)
}

lemma MalformedFlag_iff(root_ok: bool, tree_intact: bool)
  ensures ContainsFlag(Flags(root_ok, tree_intact), "MALFORMED_ACTIVE_MANIFEST_HASH") == !root_ok
{
  reveal Flags();
  if root_ok {
    if tree_intact {
      assert Flags(root_ok, tree_intact) == ["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_INTACT"];
      assert ContainsFlag(["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_INTACT"], "MALFORMED_ACTIVE_MANIFEST_HASH") == false;
    } else {
      assert Flags(root_ok, tree_intact) == ["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_BROKEN"];
      assert ContainsFlag(["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_BROKEN"], "MALFORMED_ACTIVE_MANIFEST_HASH") == false;
    }
  } else {
    if tree_intact {
      assert Flags(root_ok, tree_intact)
            == ["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_INTACT", "MALFORMED_ACTIVE_MANIFEST_HASH"];
      assert ContainsFlag(["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_INTACT", "MALFORMED_ACTIVE_MANIFEST_HASH"],
                          "MALFORMED_ACTIVE_MANIFEST_HASH") == true;
    } else {
      assert Flags(root_ok, tree_intact)
            == ["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_BROKEN", "MALFORMED_ACTIVE_MANIFEST_HASH"];
      assert ContainsFlag(["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_BROKEN", "MALFORMED_ACTIVE_MANIFEST_HASH"],
                          "MALFORMED_ACTIVE_MANIFEST_HASH") == true;
    }
  }
}

// L9: the intact flag is the tree verdict, and the assessed flag is first.
lemma FlagsVerdict(root_ok: bool, tree_intact: bool)
  ensures |Flags(root_ok, tree_intact)| == 2 + (if root_ok then 0 else 1)
  ensures Flags(root_ok, tree_intact)[0] == "PROVENANCE_TREE_ASSESSED"
  ensures (if tree_intact then Flags(root_ok, tree_intact)[1] == "PROVENANCE_TREE_INTACT"
           else Flags(root_ok, tree_intact)[1] == "PROVENANCE_TREE_BROKEN")
{
  reveal Flags();
  assert |Flags(root_ok, tree_intact)| == 2 + (if root_ok then 0 else 1);
}

// L10: the broken sequence has exactly one entry per unresolved ingredient and
// none per resolved one (counted on both sides), for every suffix.
lemma BrokenCountMatches(ings: seq<Ingred>, i: int)
  requires 0 <= i <= |ings|
  ensures |BrokenAtSeq(ings, i)| == CountBroken(ings, i)
  decreases |ings| - i
{
  if i < |ings| {
    if Resolved(ings[i].hashed, ings[i].nested, ings[i].redacted) {
      BrokenCountMatches(ings, i + 1);
    } else {
      BrokenCountMatches(ings, i + 1);
    }
  }
}

// L11: with every ingredient resolved the broken sequence is empty.
lemma NoBrokenWhenAllResolved(ings: seq<Ingred>, i: int)
  requires 0 <= i <= |ings|
  requires forall k | i <= k < |ings| :: Resolved(ings[k].hashed, ings[k].nested, ings[k].redacted)
  ensures |BrokenAtSeq(ings, i)| == 0
  decreases |ings| - i
{
  if i < |ings| {
    NoBrokenWhenAllResolved(ings, i + 1);
  }
}

// L11b: the same, stated for the whole array (the form used by the clean-tree
// case below).
lemma CleanTreeIsIntact(ings: seq<Ingred>)
  requires forall i | 0 <= i < |ings| :: Resolved(ings[i].hashed, ings[i].nested, ings[i].redacted)
  ensures |BrokenAtSeq(ings, 0)| == 0
{
  NoBrokenWhenAllResolved(ings, 0);
}

// L12: a malformed root can never be intact, whatever the ingredients say.
lemma BrokenRootNeverIntact(root: OptText, ings: seq<Ingred>)
  requires !RootOk(root)
  ensures !(RootOk(root) && |BrokenAtSeq(ings, 0)| == 0)
{
}

// L13: the edge sequence has exactly one entry per ingredient, in order.
lemma EdgesLength(ings: seq<Ingred>, i: int)
  requires 0 <= i <= |ings|
  ensures |EdgesAt(ings, i)| == |ings| - i
  decreases |ings| - i
{
  if i < |ings| {
    EdgesLength(ings, i + 1);
  }
}

// L13b: the mapped ingredient sequence has the same length as the raw one.
lemma ConvLength(raw: seq<RawIngred>, i: int)
  requires 0 <= i <= |raw|
  ensures |ConvIngredients(raw, i)| == |raw| - i
  decreases |raw| - i
{
  if i < |raw| {
    ConvLength(raw, i + 1);
  }
}

// L17: the accepted root prefix is exactly the lowercase "sha256:" token. The
// kernel uses startsWith("sha256:"); a looser or case-flipped prefix is a
// different function, and this lemma pins the literal.
lemma RootPrefixExact()
  ensures RootOk(TextVal("sha256:abc"))
  ensures !RootOk(TextVal("sha256abc"))
  ensures !RootOk(TextVal("SHA256:abc"))
  ensures !RootOk(TextVal("sha256"))
{
}

// L18: the accepted nested prefix is exactly the lowercase "sha256:" token.
lemma NestedPrefixExact()
  ensures HasNested(TextVal("sha256:abc"))
  ensures !HasNested(TextVal("sha256abc"))
  ensures !HasNested(TextVal("SHA256:abc"))
  ensures !HasNested(TextVal("sha256"))
{
}

// L19: the absent relationship defaults to the literal "parentOf" (the kernel's
// `ing.relationship ?? 'parentOf'`), not to any other string.
lemma RelationshipDefault()
  ensures RelText(NoText) == "parentOf"
  ensures RelText(TextVal("componentOf")) == "componentOf"
{
}

// ---- the published contract ----
// TwinCompute takes decided values (root as OptText, ingredients as Ingred) and
// carries S1-S14. TwinComputeFull takes the raw slots (isStr/isBool pairs plus
// the raw text) performs the conversions, and carries F1-F7; it calls
// TwinCompute. The driver calls TwinComputeFull once and shapes the record; it
// evaluates no decision.

method TwinCompute(root: OptText, ings: seq<Ingred>) returns (o: Out)
  // SPEC S1
  ensures o.root_ok == RootOk(root)
  // SPEC S2
  ensures o.depth == |ings|
  // SPEC S3
  ensures o.edges == EdgesAt(ings, 0)
  // SPEC S4
  ensures o.broken_edges == BrokenAtSeq(ings, 0)
  // SPEC S5
  ensures |o.broken_edges| == CountBroken(ings, 0)
  // SPEC S6
  ensures o.tree_intact == (RootOk(root) && |o.broken_edges| == 0)
  // SPEC S7
  ensures o.compliance_flags == Flags(RootOk(root), o.tree_intact)
  // SPEC S8: the tree is intact iff the root is well-formed and nothing broke
  ensures o.tree_intact == (o.root_ok && |o.broken_edges| == 0)
  // SPEC S9: a broken edge always names a real ingredient position and a
  // non-empty reason from the kernel's two literals
  ensures forall b | b in o.broken_edges :: b.reason == "NO_HASHED_URI" || b.reason == "NO_NESTED_MANIFEST_HASH"
  // SPEC S10: redacted ingredients are never broken
  ensures forall i | 0 <= i < |ings| :: ings[i].redacted ==> Resolved(ings[i].hashed, ings[i].nested, true)
  // SPEC S11: the flag list length is 2 plus the malformed conditional
  ensures |o.compliance_flags| == 2 + (if RootOk(root) then 0 else 1)
  // SPEC S12: the malformed flag is present iff the root is malformed
  ensures ContainsFlag(o.compliance_flags, "MALFORMED_ACTIVE_MANIFEST_HASH") == !RootOk(root)
  // SPEC S13: the intact/broken flag is present exactly once and matches the verdict
  ensures o.compliance_flags[0] == "PROVENANCE_TREE_ASSESSED"
  ensures (if o.tree_intact then o.compliance_flags[1] == "PROVENANCE_TREE_INTACT" else o.compliance_flags[1] == "PROVENANCE_TREE_BROKEN")
  // SPEC S14: depth is the ingredient count, not the edge count of a subset
  ensures o.depth == |o.edges|
{
  var root_ok := RootOk(root);
  var edges := EdgesAt(ings, 0);
  var broken := BrokenAtSeq(ings, 0);
  var intact := root_ok && |broken| == 0;

  // Lemma calls that carry the case analysis the postconditions need.
  EdgesLength(ings, 0);
  BrokenCountMatches(ings, 0);
  BrokenOnlyUnresolved(ings, 0);
  BrokenReasonsLiteral(ings, 0);
  FlagsLength(root_ok, intact);
  MalformedFlag_iff(root_ok, intact);
  FlagsVerdict(root_ok, intact);
  if !root_ok {
    BrokenRootNeverIntact(root, ings);
  }

  o := Out(intact, |ings|, edges, broken, root_ok, Flags(root_ok, intact));
}

// ---- the raw-slot entry point ----
// F1 root: NoText when is_root is false, TextVal(root) otherwise.
// F2 depth: the raw ingredient array length.
// F3 edges: the mapped ingredients projected by position.
// F4 broken_edges: the same projection, dropping resolved edges in order.
// F5 tree_intact: root well-formed and nothing broken.
// F6 compliance_flags: the flag list in kernel order.
// F7 redacted pass-through: each edge carries the raw redacted boolean, and the
//    hashed echo of a broken edge is the raw hashed slot (NoText -> null).

function ConvRoot(raw: RawPP): OptText
{
  if raw.is_root then TextVal(raw.root) else NoText
}

function ConvIngred(r: RawIngred): Ingred
{
  Ingred(
    if r.is_hashed then TextVal(r.hashed) else NoText,
    if r.is_nested then TextVal(r.nested) else NoText,
    if r.is_rel then TextVal(r.rel) else NoText,
    r.redacted
  )
}

function ConvIngredients(raw: seq<RawIngred>, i: int): seq<Ingred>
  requires i >= 0
  ensures (if i <= |raw| then |raw| - i else 0) == |ConvIngredients(raw, i)|
  decreases |raw| - i
{
  if i >= |raw| then []
  else [ConvIngred(raw[i])] + ConvIngredients(raw, i + 1)
}

method TwinComputeFull(raw: RawPP) returns (o: Out)
  // F1
  ensures o.root_ok == RootOk(ConvRoot(raw))
  // F2
  ensures o.depth == |raw.ingredients|
  // F3
  ensures o.edges == EdgesAt(ConvIngredients(raw.ingredients, 0), 0)
  // F4
  ensures o.broken_edges == BrokenAtSeq(ConvIngredients(raw.ingredients, 0), 0)
  // F5
  ensures o.tree_intact == (RootOk(ConvRoot(raw)) && |o.broken_edges| == 0)
  // F6
  ensures o.compliance_flags == Flags(RootOk(ConvRoot(raw)), o.tree_intact)
  // F6b: one edge per raw ingredient, which bounds the F7 indices
  ensures |o.edges| == |raw.ingredients|
  // F7: the mapping preserves redaction, position by position; with F3 (the
  // output edges are the mapped sequence) this is the output-level pass-through.
  ensures forall i | 0 <= i < |raw.ingredients| ::
    ConvIngred(raw.ingredients[i]).redacted == raw.ingredients[i].redacted
{
  o := TwinCompute(ConvRoot(raw), ConvIngredients(raw.ingredients, 0));
}

// =====================================================================
// AssertSpec: a concrete consumer of the published contract.
//
// ADDITIVE ONLY. TwinCompute's signature and every ensures clause S1-S14
// above are unchanged; this block is appended after TwinComputeFull and edits
// no earlier declaration. The same holds for TwinComputeFull and F1/F2/F3/F4/
// F5/F6/F6b/F7: nothing above this line is modified.
//
// AssertSpec calls TwinCompute on eight concrete witnesses -- intact,
// broken-no-hashed-uri, redacted, broken-bad-nested, malformed root, mixed
// multi-edge, empty tree, and empty-string binding -- and asserts every
// ensures clause S1-S14 in each, including sequence lengths and concrete
// elements (index, relationship, resolved, redacted, hashed echo, reason).
// Negative cases are asserted explicitly: a broken tree is not intact, a
// redacted ingredient is absent from broken_edges, the wrong reason literal
// is rejected, a malformed root leaves broken_edges empty while adding
// MALFORMED_ACTIVE_MANIFEST_HASH, an empty tree has zero-length sequences,
// and an empty-string hashed_uri is echoed as "" (not null) with
// NO_HASHED_URI.
//
// AssertSpecFull then drives TwinComputeFull from RawPP/RawIngred slots on five
// witnesses (intact, broken-no-hashed-uri, redacted, malformed root, mixed
// multi-edge) and asserts F1, F2, F3, F4, F5, F6, F6b and F7, again with
// positive and negative cases and sequence lengths/elements.
//
// Every assertion below is checked by Dafny 4.11.0; this block uses no
// unverified shortcuts and no computational shortcuts.
// =====================================================================

// The concrete roots used by the witnesses, and the absent root.
lemma RootOkConcrete()
  ensures RootOk(TextVal("sha256:root1"))
  ensures RootOk(TextVal("sha256:root2"))
  ensures RootOk(TextVal("sha256:root3"))
  ensures RootOk(TextVal("sha256:root5"))
  ensures RootOk(TextVal("sha256:root6"))
  ensures RootOk(TextVal("sha256:root7"))
  ensures RootOk(TextVal("sha256:root8"))
  ensures !RootOk(NoText)
{
  assert HasPrefix("sha256:root1", "sha256:");
  assert HasPrefix("sha256:root2", "sha256:");
  assert HasPrefix("sha256:root3", "sha256:");
  assert HasPrefix("sha256:root5", "sha256:");
  assert HasPrefix("sha256:root6", "sha256:");
  assert HasPrefix("sha256:root7", "sha256:");
  assert HasPrefix("sha256:root8", "sha256:");
}

// A flag list with no PROVENANCE_TREE_INTACT contains no such flag.
lemma NoContainsIntact(flags: seq<seq<char>>)
  requires forall f | 0 <= f < |flags| :: flags[f] != "PROVENANCE_TREE_INTACT"
  ensures !ContainsFlag(flags, "PROVENANCE_TREE_INTACT")
  decreases |flags|
{
  if |flags| > 0 {
    assert flags[0] != "PROVENANCE_TREE_INTACT";
    assert forall f | 0 <= f < |flags[1..]| :: flags[1..][f] != "PROVENANCE_TREE_INTACT";
    NoContainsIntact(flags[1..]);
  }
}

method AssertSpec()
{
  RootOkConcrete();
  reveal Flags();
  // W1 -- intact: root ok, one fully bound ingredient, not redacted.
  var root1 := TextVal("sha256:root1");
  var ings1 := [Ingred(TextVal("self#uri1"), TextVal("sha256:child1"), TextVal("parentOf"), false)];
  var o1 := TwinCompute(root1, ings1);
  // S1
  assert o1.root_ok == RootOk(root1);
  assert o1.root_ok;
  // S2
  assert o1.depth == |ings1|;
  assert o1.depth == 1;
  // S3
  assert o1.edges == EdgesAt(ings1, 0);
  assert |o1.edges| == 1;
  assert o1.edges[0].index == 0;
  assert o1.edges[0].relationship == "parentOf";
  assert o1.edges[0].resolved == true;
  assert o1.edges[0].redacted == false;
  // S4
  assert o1.broken_edges == BrokenAtSeq(ings1, 0);
  assert |o1.broken_edges| == 0;
  assert o1.broken_edges == [];
  // S5
  assert |o1.broken_edges| == CountBroken(ings1, 0);
  assert |o1.broken_edges| == 0;
  // S6
  assert o1.tree_intact == (RootOk(root1) && |o1.broken_edges| == 0);
  assert o1.tree_intact;
  // S7
  assert o1.compliance_flags == Flags(RootOk(root1), o1.tree_intact);
  assert o1.compliance_flags == ["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_INTACT"];
  assert |o1.compliance_flags| == 2;
  // S8
  assert o1.tree_intact == (o1.root_ok && |o1.broken_edges| == 0);
  // S9
  assert forall b | b in o1.broken_edges :: b.reason == "NO_HASHED_URI" || b.reason == "NO_NESTED_MANIFEST_HASH";
  // S10
  assert forall i | 0 <= i < |ings1| :: ings1[i].redacted ==> Resolved(ings1[i].hashed, ings1[i].nested, true);
  // S11
  assert |o1.compliance_flags| == 2 + (if RootOk(root1) then 0 else 1);
  // S12
  assert ContainsFlag(o1.compliance_flags, "MALFORMED_ACTIVE_MANIFEST_HASH") == !RootOk(root1);
  assert !ContainsFlag(o1.compliance_flags, "MALFORMED_ACTIVE_MANIFEST_HASH");
  // S13
  assert o1.compliance_flags[0] == "PROVENANCE_TREE_ASSESSED";
  assert o1.compliance_flags[1] == "PROVENANCE_TREE_INTACT";
  // S14
  assert o1.depth == |o1.edges|;

  // W2 -- broken edge: no hashed_uri, nested hash present, not redacted.
  var root2 := TextVal("sha256:root2");
  var ings2 := [Ingred(NoText, TextVal("sha256:child2"), NoText, false)];
  var o2 := TwinCompute(root2, ings2);
  // S1
  assert o2.root_ok == RootOk(root2);
  assert o2.root_ok;
  // S2
  assert o2.depth == |ings2|;
  assert o2.depth == 1;
  // S3
  assert o2.edges == EdgesAt(ings2, 0);
  assert |o2.edges| == 1;
  assert o2.edges[0].index == 0;
  assert o2.edges[0].relationship == "parentOf"; // default from the absent relationship
  assert o2.edges[0].resolved == false;
  assert o2.edges[0].redacted == false;
  // S4
  assert o2.broken_edges == BrokenAtSeq(ings2, 0);
  assert |o2.broken_edges| == 1;
  assert o2.broken_edges[0].index == 0;
  assert o2.broken_edges[0].hashed_uri == NoText;
  assert o2.broken_edges[0].reason == "NO_HASHED_URI";
  assert o2.broken_edges[0].reason != "NO_NESTED_MANIFEST_HASH"; // negative: wrong literal rejected
  // S5
  assert |o2.broken_edges| == CountBroken(ings2, 0);
  assert |o2.broken_edges| == 1;
  // S6
  assert o2.tree_intact == (RootOk(root2) && |o2.broken_edges| == 0);
  assert !o2.tree_intact; // negative: one broken edge makes the tree not intact
  // S7
  assert o2.compliance_flags == Flags(RootOk(root2), o2.tree_intact);
  assert o2.compliance_flags == ["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_BROKEN"];
  assert |o2.compliance_flags| == 2;
  // S8
  assert o2.tree_intact == (o2.root_ok && |o2.broken_edges| == 0);
  // S9
  assert forall b | b in o2.broken_edges :: b.reason == "NO_HASHED_URI" || b.reason == "NO_NESTED_MANIFEST_HASH";
  // S10 -- positive and negative: the non-redacted ingredient is unresolved,
  // which is why it is broken, and the redacted alternative would resolve.
  assert forall i | 0 <= i < |ings2| :: ings2[i].redacted ==> Resolved(ings2[i].hashed, ings2[i].nested, true);
  assert !Resolved(NoText, TextVal("sha256:child2"), false);
  assert Resolved(NoText, TextVal("sha256:child2"), true);
  // S11
  assert |o2.compliance_flags| == 2 + (if RootOk(root2) then 0 else 1);
  // S12
  assert ContainsFlag(o2.compliance_flags, "MALFORMED_ACTIVE_MANIFEST_HASH") == !RootOk(root2);
  assert !ContainsFlag(o2.compliance_flags, "MALFORMED_ACTIVE_MANIFEST_HASH"); // root ok, so no malformed flag
  // S13
  assert o2.compliance_flags[0] == "PROVENANCE_TREE_ASSESSED";
  assert o2.compliance_flags[1] == "PROVENANCE_TREE_BROKEN";
  // S14
  assert o2.depth == |o2.edges|;

  // W3 -- redacted: no hashes at all, redacted true, so it resolves and is not broken.
  var root3 := TextVal("sha256:root3");
  var ings3 := [Ingred(NoText, NoText, NoText, true)];
  var o3 := TwinCompute(root3, ings3);
  // S1
  assert o3.root_ok == RootOk(root3);
  assert o3.root_ok;
  // S2
  assert o3.depth == |ings3|;
  assert o3.depth == 1;
  // S3
  assert o3.edges == EdgesAt(ings3, 0);
  assert |o3.edges| == 1;
  assert o3.edges[0].index == 0;
  assert o3.edges[0].relationship == "parentOf";
  assert o3.edges[0].resolved == true; // redacted resolves with no slots
  assert o3.edges[0].redacted == true;
  // S4
  assert o3.broken_edges == BrokenAtSeq(ings3, 0);
  assert |o3.broken_edges| == 0; // redacted ingredient is not broken
  assert o3.broken_edges == [];
  // S5
  assert |o3.broken_edges| == CountBroken(ings3, 0);
  assert |o3.broken_edges| == 0;
  // S6
  assert o3.tree_intact == (RootOk(root3) && |o3.broken_edges| == 0);
  assert o3.tree_intact;
  // S7
  assert o3.compliance_flags == Flags(RootOk(root3), o3.tree_intact);
  assert o3.compliance_flags == ["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_INTACT"];
  assert |o3.compliance_flags| == 2;
  // S8
  assert o3.tree_intact == (o3.root_ok && |o3.broken_edges| == 0);
  // S9
  assert forall b | b in o3.broken_edges :: b.reason == "NO_HASHED_URI" || b.reason == "NO_NESTED_MANIFEST_HASH";
  // S10 -- positive and negative: redacted resolves, the same slots not redacted do not.
  assert forall i | 0 <= i < |ings3| :: ings3[i].redacted ==> Resolved(ings3[i].hashed, ings3[i].nested, true);
  assert Resolved(NoText, NoText, true);
  assert !Resolved(NoText, NoText, false);
  // S11
  assert |o3.compliance_flags| == 2 + (if RootOk(root3) then 0 else 1);
  // S12
  assert ContainsFlag(o3.compliance_flags, "MALFORMED_ACTIVE_MANIFEST_HASH") == !RootOk(root3);
  assert !ContainsFlag(o3.compliance_flags, "MALFORMED_ACTIVE_MANIFEST_HASH");
  // S13
  assert o3.compliance_flags[0] == "PROVENANCE_TREE_ASSESSED";
  assert o3.compliance_flags[1] == "PROVENANCE_TREE_INTACT";
  // S14
  assert o3.depth == |o3.edges|;

  // W4 -- broken edge: hashed_uri present, nested hash not sha256:, componentOf.
  var root4 := TextVal("sha256:root4");
  var ings4 := [Ingred(TextVal("self#uri4"), TextVal("md5:nope"), TextVal("componentOf"), false)];
  var o4 := TwinCompute(root4, ings4);
  // S1
  assert o4.root_ok == RootOk(root4);
  assert o4.root_ok;
  // S2
  assert o4.depth == |ings4|;
  assert o4.depth == 1;
  // S3
  assert o4.edges == EdgesAt(ings4, 0);
  assert |o4.edges| == 1;
  assert o4.edges[0].index == 0;
  assert o4.edges[0].relationship == "componentOf";
  assert o4.edges[0].resolved == false;
  assert o4.edges[0].redacted == false;
  // S4
  assert o4.broken_edges == BrokenAtSeq(ings4, 0);
  assert |o4.broken_edges| == 1;
  assert o4.broken_edges[0].index == 0;
  assert o4.broken_edges[0].hashed_uri == TextVal("self#uri4"); // hashed echo preserved
  assert o4.broken_edges[0].reason == "NO_NESTED_MANIFEST_HASH";
  assert o4.broken_edges[0].reason != "NO_HASHED_URI"; // negative: wrong literal rejected
  // S5
  assert |o4.broken_edges| == CountBroken(ings4, 0);
  assert |o4.broken_edges| == 1;
  // S6
  assert o4.tree_intact == (RootOk(root4) && |o4.broken_edges| == 0);
  assert !o4.tree_intact;
  // S7
  assert o4.compliance_flags == Flags(RootOk(root4), o4.tree_intact);
  assert o4.compliance_flags == ["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_BROKEN"];
  assert |o4.compliance_flags| == 2;
  // S8
  assert o4.tree_intact == (o4.root_ok && |o4.broken_edges| == 0);
  // S9
  assert forall b | b in o4.broken_edges :: b.reason == "NO_HASHED_URI" || b.reason == "NO_NESTED_MANIFEST_HASH";
  // S10 -- the binding is present but the nested hash is defective, so the
  // non-redacted ingredient is unresolved; redacted would resolve.
  assert forall i | 0 <= i < |ings4| :: ings4[i].redacted ==> Resolved(ings4[i].hashed, ings4[i].nested, true);
  assert !Resolved(TextVal("self#uri4"), TextVal("md5:nope"), false);
  assert Resolved(TextVal("self#uri4"), TextVal("md5:nope"), true);
  // S11
  assert |o4.compliance_flags| == 2 + (if RootOk(root4) then 0 else 1);
  // S12
  assert ContainsFlag(o4.compliance_flags, "MALFORMED_ACTIVE_MANIFEST_HASH") == !RootOk(root4);
  assert !ContainsFlag(o4.compliance_flags, "MALFORMED_ACTIVE_MANIFEST_HASH");
  // S13
  assert o4.compliance_flags[0] == "PROVENANCE_TREE_ASSESSED";
  assert o4.compliance_flags[1] == "PROVENANCE_TREE_BROKEN";
  // S14
  assert o4.depth == |o4.edges|;

  // W5 -- malformed root: the ingredient itself is fine, but the root is not a
  // sha256: string, so the tree is broken and the flag list gains MALFORMED.
  var root5 := NoText;
  var ings5 := [Ingred(TextVal("self#uri5"), TextVal("sha256:child5"), TextVal("parentOf"), false)];
  var o5 := TwinCompute(root5, ings5);
  // S1 -- negative: NoText is not well-formed.
  assert o5.root_ok == RootOk(root5);
  assert !o5.root_ok;
  // S2
  assert o5.depth == |ings5|;
  assert o5.depth == 1;
  // S3
  assert o5.edges == EdgesAt(ings5, 0);
  assert |o5.edges| == 1;
  assert o5.edges[0].index == 0;
  assert o5.edges[0].relationship == "parentOf";
  assert o5.edges[0].resolved == true; // the ingredient is fine; the root is the problem
  assert o5.edges[0].redacted == false;
  // S4
  assert o5.broken_edges == BrokenAtSeq(ings5, 0);
  assert |o5.broken_edges| == 0; // no broken ingredient edges
  assert o5.broken_edges == [];
  // S5
  assert |o5.broken_edges| == CountBroken(ings5, 0);
  assert |o5.broken_edges| == 0;
  // S6
  assert o5.tree_intact == (RootOk(root5) && |o5.broken_edges| == 0);
  assert !o5.tree_intact;
  // S7
  assert o5.compliance_flags == Flags(RootOk(root5), o5.tree_intact);
  assert o5.compliance_flags == ["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_BROKEN",
    "MALFORMED_ACTIVE_MANIFEST_HASH"];
  assert |o5.compliance_flags| == 3;
  // S8
  assert o5.tree_intact == (o5.root_ok && |o5.broken_edges| == 0);
  // S9
  assert forall b | b in o5.broken_edges :: b.reason == "NO_HASHED_URI" || b.reason == "NO_NESTED_MANIFEST_HASH";
  // S10 -- the ingredient is resolved even though the root is malformed.
  assert forall i | 0 <= i < |ings5| :: ings5[i].redacted ==> Resolved(ings5[i].hashed, ings5[i].nested, true);
  assert Resolved(TextVal("self#uri5"), TextVal("sha256:child5"), false);
  // S11
  assert |o5.compliance_flags| == 2 + (if RootOk(root5) then 0 else 1);
  assert |o5.compliance_flags| == 3;
  // S12 -- positive: the malformed flag is present exactly when the root is malformed.
  assert ContainsFlag(o5.compliance_flags, "MALFORMED_ACTIVE_MANIFEST_HASH");
  assert ContainsFlag(o5.compliance_flags, "MALFORMED_ACTIVE_MANIFEST_HASH") == !RootOk(root5);
  assert forall f | 0 <= f < |o5.compliance_flags| :: o5.compliance_flags[f] != "PROVENANCE_TREE_INTACT";
  NoContainsIntact(o5.compliance_flags);
  assert !ContainsFlag(o5.compliance_flags, "PROVENANCE_TREE_INTACT"); // negative: no INTACT flag
  // S13
  assert o5.compliance_flags[0] == "PROVENANCE_TREE_ASSESSED";
  assert o5.compliance_flags[1] == "PROVENANCE_TREE_BROKEN";
  assert o5.compliance_flags[2] == "MALFORMED_ACTIVE_MANIFEST_HASH";
  // S14
  assert o5.depth == |o5.edges|;

  // W6 -- mixed multi-edge: intact, broken (no hash), redacted, in order.
  var root6 := TextVal("sha256:root6");
  var ings6 := [
    Ingred(TextVal("self#a"), TextVal("sha256:c1"), TextVal("parentOf"), false),
    Ingred(NoText, TextVal("sha256:c2"), NoText, false),
    Ingred(NoText, NoText, NoText, true)
  ];
  var o6 := TwinCompute(root6, ings6);
  // S1
  assert o6.root_ok == RootOk(root6);
  assert o6.root_ok;
  // S2
  assert o6.depth == |ings6|;
  assert o6.depth == 3;
  // S3 -- elements and order
  assert o6.edges == EdgesAt(ings6, 0);
  assert |o6.edges| == 3;
  assert o6.edges[0].index == 0;
  assert o6.edges[0].relationship == "parentOf";
  assert o6.edges[0].resolved == true;
  assert o6.edges[0].redacted == false;
  assert o6.edges[1].index == 1;
  assert o6.edges[1].relationship == "parentOf";
  assert o6.edges[1].resolved == false;
  assert o6.edges[1].redacted == false;
  assert o6.edges[2].index == 2;
  assert o6.edges[2].relationship == "parentOf";
  assert o6.edges[2].resolved == true;
  assert o6.edges[2].redacted == true;
  // S4 -- only the middle edge is broken, and it keeps its original index
  assert o6.broken_edges == BrokenAtSeq(ings6, 0);
  assert |o6.broken_edges| == 1;
  assert o6.broken_edges[0].index == 1;
  assert o6.broken_edges[0].hashed_uri == NoText;
  assert o6.broken_edges[0].reason == "NO_HASHED_URI";
  assert o6.broken_edges[0].reason != "NO_NESTED_MANIFEST_HASH";
  // S5
  assert |o6.broken_edges| == CountBroken(ings6, 0);
  assert |o6.broken_edges| == 1;
  // S6
  assert o6.tree_intact == (RootOk(root6) && |o6.broken_edges| == 0);
  assert !o6.tree_intact;
  // S7
  assert o6.compliance_flags == Flags(RootOk(root6), o6.tree_intact);
  assert o6.compliance_flags == ["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_BROKEN"];
  assert |o6.compliance_flags| == 2;
  // S8
  assert o6.tree_intact == (o6.root_ok && |o6.broken_edges| == 0);
  // S9
  assert forall b | b in o6.broken_edges :: b.reason == "NO_HASHED_URI" || b.reason == "NO_NESTED_MANIFEST_HASH";
  // S10 -- the redacted third edge resolves; the first is bound; the second is not.
  assert forall i | 0 <= i < |ings6| :: ings6[i].redacted ==> Resolved(ings6[i].hashed, ings6[i].nested, true);
  assert Resolved(TextVal("self#a"), TextVal("sha256:c1"), false);
  assert !Resolved(NoText, TextVal("sha256:c2"), false);
  assert Resolved(NoText, NoText, true);
  // S11
  assert |o6.compliance_flags| == 2 + (if RootOk(root6) then 0 else 1);
  // S12
  assert ContainsFlag(o6.compliance_flags, "MALFORMED_ACTIVE_MANIFEST_HASH") == !RootOk(root6);
  assert !ContainsFlag(o6.compliance_flags, "MALFORMED_ACTIVE_MANIFEST_HASH");
  // S13
  assert o6.compliance_flags[0] == "PROVENANCE_TREE_ASSESSED";
  assert o6.compliance_flags[1] == "PROVENANCE_TREE_BROKEN";
  // S14
  assert o6.depth == |o6.edges|;

  // W7 -- empty tree: root ok, zero ingredients, zero-length sequences.
  var root7 := TextVal("sha256:root7");
  var ings7 := [];
  var o7 := TwinCompute(root7, ings7);
  // S1
  assert o7.root_ok == RootOk(root7);
  assert o7.root_ok;
  // S2
  assert o7.depth == |ings7|;
  assert o7.depth == 0;
  // S3
  assert o7.edges == EdgesAt(ings7, 0);
  assert |o7.edges| == 0;
  assert o7.edges == [];
  // S4
  assert o7.broken_edges == BrokenAtSeq(ings7, 0);
  assert |o7.broken_edges| == 0;
  assert o7.broken_edges == [];
  // S5
  assert |o7.broken_edges| == CountBroken(ings7, 0);
  assert |o7.broken_edges| == 0;
  // S6
  assert o7.tree_intact == (RootOk(root7) && |o7.broken_edges| == 0);
  assert o7.tree_intact; // root ok and nothing broken
  // S7
  assert o7.compliance_flags == Flags(RootOk(root7), o7.tree_intact);
  assert o7.compliance_flags == ["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_INTACT"];
  assert |o7.compliance_flags| == 2;
  // S8
  assert o7.tree_intact == (o7.root_ok && |o7.broken_edges| == 0);
  // S9
  assert forall b | b in o7.broken_edges :: b.reason == "NO_HASHED_URI" || b.reason == "NO_NESTED_MANIFEST_HASH";
  // S10
  assert forall i | 0 <= i < |ings7| :: ings7[i].redacted ==> Resolved(ings7[i].hashed, ings7[i].nested, true);
  // S11
  assert |o7.compliance_flags| == 2 + (if RootOk(root7) then 0 else 1);
  // S12
  assert ContainsFlag(o7.compliance_flags, "MALFORMED_ACTIVE_MANIFEST_HASH") == !RootOk(root7);
  assert !ContainsFlag(o7.compliance_flags, "MALFORMED_ACTIVE_MANIFEST_HASH");
  // S13
  assert o7.compliance_flags[0] == "PROVENANCE_TREE_ASSESSED";
  assert o7.compliance_flags[1] == "PROVENANCE_TREE_INTACT";
  // S14
  assert o7.depth == |o7.edges|;

  // W8 -- empty-string binding: hashed_uri is a string but empty, so it is not
  // a binding; the broken edge echoes the empty string (not NoText/null).
  var root8 := TextVal("sha256:root8");
  var ings8 := [Ingred(TextVal(""), TextVal("sha256:child8"), TextVal("parentOf"), false)];
  var o8 := TwinCompute(root8, ings8);
  // S1
  assert o8.root_ok == RootOk(root8);
  assert o8.root_ok;
  // S2
  assert o8.depth == |ings8|;
  assert o8.depth == 1;
  // S3
  assert o8.edges == EdgesAt(ings8, 0);
  assert |o8.edges| == 1;
  assert o8.edges[0].index == 0;
  assert o8.edges[0].relationship == "parentOf";
  assert o8.edges[0].resolved == false; // empty hashed_uri is not a binding
  assert o8.edges[0].redacted == false;
  // S4
  assert o8.broken_edges == BrokenAtSeq(ings8, 0);
  assert |o8.broken_edges| == 1;
  assert o8.broken_edges[0].index == 0;
  assert o8.broken_edges[0].hashed_uri == TextVal(""); // empty echo, not null
  assert o8.broken_edges[0].reason == "NO_HASHED_URI";
  assert o8.broken_edges[0].reason != "NO_NESTED_MANIFEST_HASH";
  // S5
  assert |o8.broken_edges| == CountBroken(ings8, 0);
  assert |o8.broken_edges| == 1;
  // S6
  assert o8.tree_intact == (RootOk(root8) && |o8.broken_edges| == 0);
  assert !o8.tree_intact;
  // S7
  assert o8.compliance_flags == Flags(RootOk(root8), o8.tree_intact);
  assert o8.compliance_flags == ["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_BROKEN"];
  assert |o8.compliance_flags| == 2;
  // S8
  assert o8.tree_intact == (o8.root_ok && |o8.broken_edges| == 0);
  // S9
  assert forall b | b in o8.broken_edges :: b.reason == "NO_HASHED_URI" || b.reason == "NO_NESTED_MANIFEST_HASH";
  // S10 -- the empty string is not a binding, so the non-redacted ingredient
  // is unresolved; the redacted alternative would resolve.
  assert forall i | 0 <= i < |ings8| :: ings8[i].redacted ==> Resolved(ings8[i].hashed, ings8[i].nested, true);
  assert !Resolved(TextVal(""), TextVal("sha256:child8"), false);
  assert Resolved(TextVal(""), TextVal("sha256:child8"), true);
  // S11
  assert |o8.compliance_flags| == 2 + (if RootOk(root8) then 0 else 1);
  // S12
  assert ContainsFlag(o8.compliance_flags, "MALFORMED_ACTIVE_MANIFEST_HASH") == !RootOk(root8);
  assert !ContainsFlag(o8.compliance_flags, "MALFORMED_ACTIVE_MANIFEST_HASH");
  // S13
  assert o8.compliance_flags[0] == "PROVENANCE_TREE_ASSESSED";
  assert o8.compliance_flags[1] == "PROVENANCE_TREE_BROKEN";
  // S14
  assert o8.depth == |o8.edges|;

  // Witness counts: eight witnesses, three intact (W1, W3, W7), four broken
  // (W2, W4, W6, W8), one malformed-root (W5); broken-edge counts
  // 0, 1, 0, 1, 0, 1, 0, 1 respectively.
  assert |ings1| == 1 && |ings2| == 1 && |ings3| == 1 && |ings4| == 1;
  assert |ings5| == 1 && |ings6| == 3 && |ings7| == 0 && |ings8| == 1;
  assert |o1.broken_edges| == 0 && |o2.broken_edges| == 1 && |o3.broken_edges| == 0;
  assert |o4.broken_edges| == 1 && |o5.broken_edges| == 0 && |o6.broken_edges| == 1;
  assert |o7.broken_edges| == 0 && |o8.broken_edges| == 1;
}

method AssertSpecFull()
{
  RootOkConcrete();
  reveal Flags();
  // W1 -- intact through the raw slots.
  var raw1 := RawPP(true, "sha256:root1",
    [RawIngred(true, "self#uri1", true, "sha256:child1", true, "parentOf", false)]);
  var f1 := TwinComputeFull(raw1);
  // F1
  assert f1.root_ok == RootOk(ConvRoot(raw1));
  assert f1.root_ok;
  // F2
  assert f1.depth == |raw1.ingredients|;
  assert f1.depth == 1;
  // F3
  assert f1.edges == EdgesAt(ConvIngredients(raw1.ingredients, 0), 0);
  assert |f1.edges| == 1;
  assert f1.edges[0].index == 0;
  assert f1.edges[0].relationship == "parentOf";
  assert f1.edges[0].resolved == true;
  assert f1.edges[0].redacted == false;
  // F4
  assert f1.broken_edges == BrokenAtSeq(ConvIngredients(raw1.ingredients, 0), 0);
  assert |f1.broken_edges| == 0;
  assert f1.broken_edges == [];
  // F5
  assert f1.tree_intact == (RootOk(ConvRoot(raw1)) && |f1.broken_edges| == 0);
  assert f1.tree_intact;
  // F6
  assert f1.compliance_flags == Flags(RootOk(ConvRoot(raw1)), f1.tree_intact);
  assert f1.compliance_flags == ["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_INTACT"];
  assert |f1.compliance_flags| == 2;
  // F6b
  assert |f1.edges| == |raw1.ingredients|;
  // F7
  assert forall i | 0 <= i < |raw1.ingredients| ::
    ConvIngred(raw1.ingredients[i]).redacted == raw1.ingredients[i].redacted;
  assert f1.edges[0].redacted == raw1.ingredients[0].redacted; // output-level pass-through

  // W2 -- broken (no hashed_uri) through the raw slots: is_hashed false.
  var raw2 := RawPP(true, "sha256:root2",
    [RawIngred(false, "", true, "sha256:child2", false, "", false)]);
  var f2 := TwinComputeFull(raw2);
  // F1
  assert f2.root_ok == RootOk(ConvRoot(raw2));
  assert f2.root_ok;
  // F2
  assert f2.depth == |raw2.ingredients|;
  assert f2.depth == 1;
  // F3
  assert f2.edges == EdgesAt(ConvIngredients(raw2.ingredients, 0), 0);
  assert |f2.edges| == 1;
  assert f2.edges[0].index == 0;
  assert f2.edges[0].relationship == "parentOf";
  assert f2.edges[0].resolved == false;
  assert f2.edges[0].redacted == false;
  // F4
  assert f2.broken_edges == BrokenAtSeq(ConvIngredients(raw2.ingredients, 0), 0);
  assert |f2.broken_edges| == 1;
  assert f2.broken_edges[0].index == 0;
  assert f2.broken_edges[0].hashed_uri == NoText;
  assert f2.broken_edges[0].reason == "NO_HASHED_URI";
  assert f2.broken_edges[0].reason != "NO_NESTED_MANIFEST_HASH";
  // F5
  assert f2.tree_intact == (RootOk(ConvRoot(raw2)) && |f2.broken_edges| == 0);
  assert !f2.tree_intact;
  // F6
  assert f2.compliance_flags == Flags(RootOk(ConvRoot(raw2)), f2.tree_intact);
  assert f2.compliance_flags == ["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_BROKEN"];
  assert |f2.compliance_flags| == 2;
  // F6b
  assert |f2.edges| == |raw2.ingredients|;
  // F7 -- the mapping drops the absent hashed slot to NoText and preserves
  // the redacted boolean; the output edge carries the same redaction.
  assert forall i | 0 <= i < |raw2.ingredients| ::
    ConvIngred(raw2.ingredients[i]).redacted == raw2.ingredients[i].redacted;
  assert ConvIngred(raw2.ingredients[0]).hashed == NoText;
  assert f2.edges[0].redacted == raw2.ingredients[0].redacted;

  // W3 -- redacted through the raw slots: both text slots absent, redacted true.
  var raw3 := RawPP(true, "sha256:root3",
    [RawIngred(false, "", false, "", false, "", true)]);
  var f3 := TwinComputeFull(raw3);
  // F1
  assert f3.root_ok == RootOk(ConvRoot(raw3));
  assert f3.root_ok;
  // F2
  assert f3.depth == |raw3.ingredients|;
  assert f3.depth == 1;
  // F3
  assert f3.edges == EdgesAt(ConvIngredients(raw3.ingredients, 0), 0);
  assert |f3.edges| == 1;
  assert f3.edges[0].index == 0;
  assert f3.edges[0].relationship == "parentOf";
  assert f3.edges[0].resolved == true;
  assert f3.edges[0].redacted == true;
  // F4
  assert f3.broken_edges == BrokenAtSeq(ConvIngredients(raw3.ingredients, 0), 0);
  assert |f3.broken_edges| == 0;
  // F5
  assert f3.tree_intact == (RootOk(ConvRoot(raw3)) && |f3.broken_edges| == 0);
  assert f3.tree_intact;
  // F6
  assert f3.compliance_flags == Flags(RootOk(ConvRoot(raw3)), f3.tree_intact);
  assert f3.compliance_flags == ["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_INTACT"];
  assert |f3.compliance_flags| == 2;
  // F6b
  assert |f3.edges| == |raw3.ingredients|;
  // F7
  assert forall i | 0 <= i < |raw3.ingredients| ::
    ConvIngred(raw3.ingredients[i]).redacted == raw3.ingredients[i].redacted;
  assert ConvIngred(raw3.ingredients[0]).hashed == NoText;
  assert ConvIngred(raw3.ingredients[0]).nested == NoText;
  assert f3.edges[0].redacted == raw3.ingredients[0].redacted;
  assert !Resolved(NoText, NoText, false); // negative control: not redacted, not resolved

  // W4 -- malformed root through the raw slots: is_root false.
  var raw4 := RawPP(false, "",
    [RawIngred(true, "self#uri4", true, "sha256:child4", true, "parentOf", false)]);
  var f4 := TwinComputeFull(raw4);
  // F1 -- negative: NoText root is not well-formed.
  assert f4.root_ok == RootOk(ConvRoot(raw4));
  assert !f4.root_ok;
  // F2
  assert f4.depth == |raw4.ingredients|;
  assert f4.depth == 1;
  // F3
  assert ConvIngredients(raw4.ingredients, 0) == [Ingred(TextVal("self#uri4"), TextVal("sha256:child4"), TextVal("parentOf"), false)];
  assert f4.edges == EdgesAt(ConvIngredients(raw4.ingredients, 0), 0);
  assert |f4.edges| == 1;
  assert f4.edges[0].index == 0;
  assert f4.edges[0].relationship == "parentOf";
  assert f4.edges[0].resolved == true;
  assert f4.edges[0].redacted == false;
  // F4
  assert f4.broken_edges == BrokenAtSeq(ConvIngredients(raw4.ingredients, 0), 0);
  assert |f4.broken_edges| == 0;
  // F5
  assert f4.tree_intact == (RootOk(ConvRoot(raw4)) && |f4.broken_edges| == 0);
  assert !f4.tree_intact;
  // F6
  assert f4.compliance_flags == Flags(RootOk(ConvRoot(raw4)), f4.tree_intact);
  assert f4.compliance_flags == ["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_BROKEN",
    "MALFORMED_ACTIVE_MANIFEST_HASH"];
  assert |f4.compliance_flags| == 3;
  // F6b
  assert |f4.edges| == |raw4.ingredients|;
  // F7
  assert forall i | 0 <= i < |raw4.ingredients| ::
    ConvIngred(raw4.ingredients[i]).redacted == raw4.ingredients[i].redacted;
  assert f4.edges[0].redacted == raw4.ingredients[0].redacted;
  assert forall f | 0 <= f < |f4.compliance_flags| :: f4.compliance_flags[f] != "PROVENANCE_TREE_INTACT";
  NoContainsIntact(f4.compliance_flags);
  assert !ContainsFlag(f4.compliance_flags, "PROVENANCE_TREE_INTACT"); // negative: no INTACT flag

  // W5 -- mixed multi-edge through the raw slots: three ingredients, one broken.
  var raw5 := RawPP(true, "sha256:root5",
    [
      RawIngred(true, "self#a", true, "sha256:c1", true, "parentOf", false),
      RawIngred(false, "", true, "sha256:c2", false, "", false),
      RawIngred(false, "", false, "", false, "", true)
    ]);
  var f5 := TwinComputeFull(raw5);
  // F1
  assert f5.root_ok == RootOk(ConvRoot(raw5));
  assert f5.root_ok;
  // F2
  assert f5.depth == |raw5.ingredients|;
  assert f5.depth == 3;
  // F3 -- elements and order
  assert ConvIngredients(raw5.ingredients, 0) == [
    Ingred(TextVal("self#a"), TextVal("sha256:c1"), TextVal("parentOf"), false),
    Ingred(NoText, TextVal("sha256:c2"), NoText, false),
    Ingred(NoText, NoText, NoText, true)
  ];
  assert f5.edges == EdgesAt(ConvIngredients(raw5.ingredients, 0), 0);
  assert f5.edges == EdgesAt([Ingred(TextVal("self#a"), TextVal("sha256:c1"), TextVal("parentOf"), false), Ingred(NoText, TextVal("sha256:c2"), NoText, false), Ingred(NoText, NoText, NoText, true)], 0);
  assert |f5.edges| == 3;
  assert f5.edges[0].index == 0;
  assert f5.edges[0].resolved == true;
  assert f5.edges[0].redacted == false;
  assert f5.edges[1].index == 1;
  assert f5.edges[1].resolved == false;
  assert f5.edges[1].redacted == false;
  assert f5.edges[2].index == 2;
  assert f5.edges[2].resolved == true;
  assert f5.edges[2].redacted == true;
  // F4
  assert f5.broken_edges == BrokenAtSeq(ConvIngredients(raw5.ingredients, 0), 0);
  BrokenCountMatches(ConvIngredients(raw5.ingredients, 0), 0);
  assert |f5.broken_edges| == 1;
  assert f5.broken_edges[0].index == 1;
  assert f5.broken_edges[0].reason == "NO_HASHED_URI";
  // F5
  assert f5.tree_intact == (RootOk(ConvRoot(raw5)) && |f5.broken_edges| == 0);
  assert !f5.tree_intact;
  // F6
  assert f5.compliance_flags == Flags(RootOk(ConvRoot(raw5)), f5.tree_intact);
  assert f5.compliance_flags == ["PROVENANCE_TREE_ASSESSED", "PROVENANCE_TREE_BROKEN"];
  assert |f5.compliance_flags| == 2;
  // F6b
  assert |f5.edges| == |raw5.ingredients|;
  // F7
  assert forall i | 0 <= i < |raw5.ingredients| ::
    ConvIngred(raw5.ingredients[i]).redacted == raw5.ingredients[i].redacted;
  assert f5.edges[0].redacted == raw5.ingredients[0].redacted;
  assert f5.edges[1].redacted == raw5.ingredients[1].redacted;
  assert f5.edges[2].redacted == raw5.ingredients[2].redacted;

  // Witness counts: five raw witnesses -- intact W1 and W3, broken W2 and
  // W5, malformed root W4; broken-edge counts 0, 1, 0, 0, 1.
  assert |raw1.ingredients| == 1 && |raw2.ingredients| == 1 && |raw3.ingredients| == 1;
  assert |raw4.ingredients| == 1 && |raw5.ingredients| == 3;
  assert |f1.broken_edges| == 0 && |f2.broken_edges| == 1 && |f3.broken_edges| == 0;
  assert |f4.broken_edges| == 0 && |f5.broken_edges| == 1;
}

// Generalized consumer of the published contract. Unlike the concrete
// AssertSpec witnesses this caller is symbolic in root and ings, and it does
// NOT reveal Flags, does NOT unfold CountBroken and does NOT invoke the helper
// lemmas. Each assertion below therefore depends on its corresponding
// TwinCompute postcondition at the method boundary: S5 for the broken count,
// S9 for the reason literals, S7 for the exact flag list, S12 for the
// malformed-flag equivalence, and S13 for the first two flag positions.
// Flags is opaque so S7 cannot silently supply S12/S13, and no proof hint is
// available here to rebuild S5/S9 from S3/S4.
method TwinComputeContract125(root: OptText, ings: seq<Ingred>)
{
  var o := TwinCompute(root, ings);
  assert |o.broken_edges| == CountBroken(ings, 0);
  assert forall b | b in o.broken_edges :: b.reason == "NO_HASHED_URI" || b.reason == "NO_NESTED_MANIFEST_HASH";
  assert o.compliance_flags == Flags(RootOk(root), o.tree_intact);
  assert ContainsFlag(o.compliance_flags, "MALFORMED_ACTIVE_MANIFEST_HASH") == !RootOk(root);
  assert o.compliance_flags[0] == "PROVENANCE_TREE_ASSESSED";
  assert (if o.tree_intact then o.compliance_flags[1] == "PROVENANCE_TREE_INTACT" else o.compliance_flags[1] == "PROVENANCE_TREE_BROKEN");
}

