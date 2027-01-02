// Target: art-318-rhc-regime-mapper

datatype OptStr = None | Some(s: seq<char>)

datatype OptBool = NoneB | SomeB(b: bool)

// Raw JavaScript input, tagged. A string is its UTF-16 code units, so every JS string is representable.
// Other(h) is any value the kernel never looks inside (number, object, and an array outside target_jurisdictions).
datatype J = Undef | Null | Bool(b: bool) | Str(u: seq<int>) | Arr(items: seq<J>) | Other(h: int)

datatype RegimeEntry = RegimeEntry(framework: seq<char>, applicable: OptBool, basis: seq<char>, assumption: seq<char>)

datatype Out = Out(
  accepted: bool,
  regime_tree: seq<RegimeEntry>,
  mica_carveout_applies: bool,
  mifid2_transferable_security: bool,
  prospectus_exposure: bool,
  us_persons_gate_violated: bool,
  disclose_no_voting_rights: bool,
  issuer_entity: J,
  assumptions: seq<seq<char>>,
  note: seq<char>
)

function seqStrEq(a: seq<char>, b: seq<char>): bool
{
  a == b
}

lemma OptStrRefl(x: OptStr)
  ensures x == x
{
}

lemma BoolAndComm(a: bool, b: bool)
  ensures (a && b) == (b && a)
{
}

// JavaScript `v === lit` for an ASCII literal.
predicate IsLit(v: J, lit: string)
{
  v.Str? && |v.u| == |lit| && forall i | 0 <= i < |lit| :: v.u[i] == lit[i] as int
}

// JavaScript String.prototype.includes for a two-unit needle.
predicate HasPair(s: seq<int>, a: int, b: int)
{
  exists i | 0 <= i < |s| :: i + 1 < |s| && s[i] == a && s[i + 1] == b
}

// JavaScript target_jurisdictions.includes(c1 c2): substring on a string, exact element on an array.
predicate Targets(t: J, c1: char, c2: char)
{
  match t
  case Str(s) => HasPair(s, c1 as int, c2 as int)
  case Arr(items) => exists i | 0 <= i < |items| :: IsLit(items[i], [c1, c2])
  case _ => false
}

// The kernel throws for any other target_jurisdictions value: null, boolean, number, plain object.
predicate Accepted(t: J)
{
  t.Undef? || t.Str? || t.Arr?
}

lemma WitnessIsLit()
  ensures IsLit(Str([83, 80, 86]), "SPV")
  ensures !IsLit(Str([83, 80]), "SPV")
  ensures !IsLit(Str([83, 80, 86, 86]), "SPV")
  ensures !IsLit(Str([83, 80, 87]), "SPV")
  ensures !IsLit(Str([84, 80, 86]), "SPV")
  ensures !IsLit(Other(0), "SPV")
{
  var x := [83, 80, 87];
  assert x[2] != "SPV"[2] as int;
  var y := [84, 80, 86];
  assert y[0] != "SPV"[0] as int;
}

lemma WitnessSubstring()
  ensures Targets(Str([65, 85, 83]), 'U', 'S')
  ensures !Targets(Str([65, 85, 83]), 'E', 'U')
  ensures Targets(Str([69, 85]), 'E', 'U')
  ensures !Targets(Str([69]), 'E', 'U')
  ensures !Targets(Str([85, 69]), 'E', 'U')
  ensures !Targets(Str([69, 65, 85]), 'E', 'U')
{
  var a := [65, 85, 83];
  assert a[1] == 85 && a[2] == 83;
  var b := [69, 85];
  assert b[0] == 69 && b[1] == 85;
}

lemma WitnessArray()
  ensures Targets(Arr([Null, Str([85, 83])]), 'U', 'S')
  ensures !Targets(Arr([Str([65, 85, 83])]), 'U', 'S')
  ensures !Targets(Arr([Other(0)]), 'E', 'U')
  ensures !Targets(Undef, 'E', 'U')
  ensures !Targets(Other(0), 'E', 'U')
  ensures Accepted(Undef) && Accepted(Str([])) && Accepted(Arr([]))
  ensures !Accepted(Null) && !Accepted(Bool(true)) && !Accepted(Other(0))
{
  var a := [Null, Str([85, 83])];
  assert IsLit(a[1], ['U', 'S']);
}

method TwinCompute(
  issuer_entity: J,
  instrument_type: J,
  wrapper: J,
  holder_of_record: J,
  voting_rights: J,
  target_jurisdictions: J
) returns (o: Out)
  ensures o.accepted == Accepted(target_jurisdictions)
  // SPEC S1
  ensures o.mica_carveout_applies == (IsLit(instrument_type, "tokenized_debt_security") && IsLit(wrapper, "SPV"))
  // SPEC S2
  ensures o.mifid2_transferable_security == IsLit(instrument_type, "tokenized_debt_security")
  // SPEC S3
  ensures o.prospectus_exposure == (o.mifid2_transferable_security && Targets(target_jurisdictions, 'E', 'U'))
  // SPEC S4
  ensures o.us_persons_gate_violated == Targets(target_jurisdictions, 'U', 'S')
  // SPEC S5
  ensures o.disclose_no_voting_rights == (IsLit(holder_of_record, "SPV") && voting_rights != Bool(true))
  // SPEC S6
  ensures o.issuer_entity == (if issuer_entity.Undef? then Null else issuer_entity)
  // SPEC S7
  ensures o.assumptions == (if o.mica_carveout_applies then ["MiCA_inapplicable_given_debt_security_characterization"] else []) + (if o.prospectus_exposure then ["prospectus_exposure_flagged_for_EU_public_offer"] else []) + (if o.us_persons_gate_violated then ["target_jurisdictions_include_US_violating_no_US_persons_facts"] else []) + (if o.disclose_no_voting_rights then ["SPV_is_holder_of_record_token_holders_have_no_voting_rights"] else [])
  // SPEC S8
  ensures o.note == "This node maps the regime implied by the pasted characterization; it does not render a legal conclusion."
  // SPEC S9
  ensures |o.regime_tree| == 2
  ensures o.regime_tree[0] == (if o.mica_carveout_applies then RegimeEntry("MiCA", SomeB(false), "Art. 2(4)(a) financial-instrument carve-out", "instrument characterized as a tokenized debt security wrapped via an SPV") else RegimeEntry("MiCA", NoneB, "characterization does not match the debt-security/SPV carve-out pattern this mapper checks for", "not evaluated — insufficient characterization match"))
  ensures o.regime_tree[1] == RegimeEntry("MiFID II", SomeB(o.mifid2_transferable_security), (if o.mifid2_transferable_security then "debt security issued by a regulated entity implies transferable-security classification" else "characterization does not imply a transferable security"), "characterization as given, not independently verified")
{
  var mica := IsLit(instrument_type, "tokenized_debt_security") && IsLit(wrapper, "SPV");
  var mifid := IsLit(instrument_type, "tokenized_debt_security");
  var prospectus := mifid && Targets(target_jurisdictions, 'E', 'U');
  var usv := Targets(target_jurisdictions, 'U', 'S');
  var disclose := IsLit(holder_of_record, "SPV") && voting_rights != Bool(true);
  var issuer := if issuer_entity.Undef? then Null else issuer_entity;

  var ass: seq<seq<char>> := [];
  if mica {
    ass := ass + ["MiCA_inapplicable_given_debt_security_characterization"];
  }
  if prospectus {
    ass := ass + ["prospectus_exposure_flagged_for_EU_public_offer"];
  }
  if usv {
    ass := ass + ["target_jurisdictions_include_US_violating_no_US_persons_facts"];
  }
  if disclose {
    ass := ass + ["SPV_is_holder_of_record_token_holders_have_no_voting_rights"];
  }

  var regime: seq<RegimeEntry> := [];
  if mica {
    regime := regime + [RegimeEntry("MiCA", SomeB(false), "Art. 2(4)(a) financial-instrument carve-out", "instrument characterized as a tokenized debt security wrapped via an SPV")];
  } else {
    regime := regime + [RegimeEntry("MiCA", NoneB, "characterization does not match the debt-security/SPV carve-out pattern this mapper checks for", "not evaluated — insufficient characterization match")];
  }
  regime := regime + [RegimeEntry("MiFID II", SomeB(mifid), (if mifid then "debt security issued by a regulated entity implies transferable-security classification" else "characterization does not imply a transferable security"), "characterization as given, not independently verified")];

  o := Out(Accepted(target_jurisdictions), regime, mica, mifid, prospectus, usv, disclose, issuer, ass, "This node maps the regime implied by the pasted characterization; it does not render a legal conclusion.");
}

method TwinComputeFull(
  issuer_entity: J,
  instrument_type: J,
  wrapper: J,
  holder_of_record: J,
  voting_rights: J,
  target_jurisdictions: J
) returns (o: Out)
{
  o := TwinCompute(issuer_entity, instrument_type, wrapper, holder_of_record, voting_rights, target_jurisdictions);
}

method AssertSpec(
  issuer_entity: J,
  instrument_type: J,
  wrapper: J,
  holder_of_record: J,
  voting_rights: J,
  target_jurisdictions: J
)
{
  var o := TwinCompute(issuer_entity, instrument_type, wrapper, holder_of_record, voting_rights, target_jurisdictions);
  assert o.accepted == Accepted(target_jurisdictions);
  assert o.mica_carveout_applies == (IsLit(instrument_type, "tokenized_debt_security") && IsLit(wrapper, "SPV"));
  assert o.mifid2_transferable_security == IsLit(instrument_type, "tokenized_debt_security");
  assert o.prospectus_exposure == (o.mifid2_transferable_security && Targets(target_jurisdictions, 'E', 'U'));
  assert o.us_persons_gate_violated == Targets(target_jurisdictions, 'U', 'S');
  assert o.disclose_no_voting_rights == (IsLit(holder_of_record, "SPV") && voting_rights != Bool(true));
  assert o.issuer_entity == (if issuer_entity.Undef? then Null else issuer_entity);
  assert o.assumptions == (if o.mica_carveout_applies then ["MiCA_inapplicable_given_debt_security_characterization"] else []) + (if o.prospectus_exposure then ["prospectus_exposure_flagged_for_EU_public_offer"] else []) + (if o.us_persons_gate_violated then ["target_jurisdictions_include_US_violating_no_US_persons_facts"] else []) + (if o.disclose_no_voting_rights then ["SPV_is_holder_of_record_token_holders_have_no_voting_rights"] else []);
  assert o.note == "This node maps the regime implied by the pasted characterization; it does not render a legal conclusion.";
  assert |o.regime_tree| == 2;
  assert o.regime_tree[0] == (if o.mica_carveout_applies then RegimeEntry("MiCA", SomeB(false), "Art. 2(4)(a) financial-instrument carve-out", "instrument characterized as a tokenized debt security wrapped via an SPV") else RegimeEntry("MiCA", NoneB, "characterization does not match the debt-security/SPV carve-out pattern this mapper checks for", "not evaluated — insufficient characterization match"));
  assert o.regime_tree[1] == RegimeEntry("MiFID II", SomeB(o.mifid2_transferable_security), (if o.mifid2_transferable_security then "debt security issued by a regulated entity implies transferable-security classification" else "characterization does not imply a transferable security"), "characterization as given, not independently verified");
}
