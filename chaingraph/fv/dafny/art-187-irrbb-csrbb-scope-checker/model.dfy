// Target: art-187-irrbb-csrbb-scope-checker
// Exact-rational twin of compute(). R1-R8 in SPEC.md. No rounding, no axioms.

datatype Gap = GAP_METHOD | GAP_ICAAP
datatype Flag = SCOPE_CHECKED | IN_SCOPE | CONFORMANT | GAP

datatype Out = Out(
  in_scope: bool,
  in_scope_amount: real,
  csrbb_methodology_defined: bool,
  csrbb_included_in_icaap: bool,
  csrbb_conformant: bool,
  gaps: seq<Gap>,
  compliance_flags: seq<Flag>
)

function ScopeAmount(a: real, b: real, c: real): real
{
  a + b + c
}

function IsInScope(amount: real): bool
{
  amount > 0.0
}

function GapList(scope: bool, method_defined: bool, icaap_included: bool): seq<Gap>
{
  (if scope && !method_defined then [GAP_METHOD] else []) + (if scope && !icaap_included then [GAP_ICAAP] else [])
}

function IsConformant(scope: bool, method_defined: bool, icaap_included: bool): bool
{
  if scope then method_defined && icaap_included else true
}

function FlagList(scope: bool, conformant: bool): seq<Flag>
{
  [SCOPE_CHECKED] + (if scope then [IN_SCOPE] else []) + (if conformant then [CONFORMANT] else [GAP])
}

lemma ScopeAmountMonotone(a1: real, a2: real, b1: real, b2: real, c1: real, c2: real)
  requires a1 <= a2 && b1 <= b2 && c1 <= c2
  ensures ScopeAmount(a1, b1, c1) <= ScopeAmount(a2, b2, c2)
{ }

lemma PositiveExposureImpliesScope(a: real, b: real, c: real)
  requires 0.0 <= a && 0.0 <= b && 0.0 <= c
  requires 0.0 < a || 0.0 < b || 0.0 < c
  ensures IsInScope(ScopeAmount(a, b, c))
{
  if a > 0.0 {
  } else if b > 0.0 {
  } else {
  }
}

lemma GapListEmptyIffConformant(scope: bool, method_defined: bool, icaap_included: bool)
  requires scope
  ensures (GapList(scope, method_defined, icaap_included) == []) == IsConformant(scope, method_defined, icaap_included)
{
  if method_defined {
    if icaap_included {
    } else {
    }
  } else {
    if icaap_included {
    } else {
    }
  }
}

lemma FlagListInScopeExact(scope: bool, conformant: bool)
  requires scope
  ensures FlagList(scope, conformant) == (if conformant then [SCOPE_CHECKED, IN_SCOPE, CONFORMANT] else [SCOPE_CHECKED, IN_SCOPE, GAP])
{
  if conformant {
  } else {
  }
}

method TwinCompute(
  fvoci_afs_bonds: real,
  fair_value_loans: real,
  liquidity_buffer_bonds: real,
  method_defined: bool,
  icaap_included: bool
) returns (o: Out)
  // R1
  ensures o.in_scope_amount == fvoci_afs_bonds + fair_value_loans + liquidity_buffer_bonds
  // R2
  ensures o.in_scope == (o.in_scope_amount > 0.0)
  // R3
  ensures o.csrbb_methodology_defined == method_defined
  // R4
  ensures o.csrbb_included_in_icaap == icaap_included
  // R5
  ensures o.gaps == (if o.in_scope && !method_defined then [GAP_METHOD] else []) + (if o.in_scope && !icaap_included then [GAP_ICAAP] else [])
  // R6
  ensures o.csrbb_conformant == (if o.in_scope then method_defined && icaap_included else true)
  // R7
  ensures o.compliance_flags == [SCOPE_CHECKED] + (if o.in_scope then [IN_SCOPE] else []) + (if o.csrbb_conformant then [CONFORMANT] else [GAP])
{
  var amount: real := fvoci_afs_bonds + fair_value_loans + liquidity_buffer_bonds;
  var scope: bool := amount > 0.0;
  var gaps: seq<Gap> := [];
  if scope && !method_defined { gaps := gaps + [GAP_METHOD]; }
  if scope && !icaap_included { gaps := gaps + [GAP_ICAAP]; }
  var conformant: bool := if scope then gaps == [] else true;
  var flags: seq<Flag> := [SCOPE_CHECKED];
  if scope { flags := flags + [IN_SCOPE]; }
  if conformant { flags := flags + [CONFORMANT]; } else { flags := flags + [GAP]; }
  o := Out(scope, amount, method_defined, icaap_included, conformant, gaps, flags);
}

// Consumer: every postcondition is load-bearing.
method TwinPostconditionConsumer(
  fvoci_afs_bonds: real, fair_value_loans: real, liquidity_buffer_bonds: real,
  method_defined: bool, icaap_included: bool
)
{
  var o := TwinCompute(fvoci_afs_bonds, fair_value_loans, liquidity_buffer_bonds, method_defined, icaap_included);
  assert o.in_scope_amount == fvoci_afs_bonds + fair_value_loans + liquidity_buffer_bonds;
  assert o.in_scope == (o.in_scope_amount > 0.0);
  assert o.csrbb_methodology_defined == method_defined;
  assert o.csrbb_included_in_icaap == icaap_included;
  assert o.gaps == (if o.in_scope && !method_defined then [GAP_METHOD] else []) + (if o.in_scope && !icaap_included then [GAP_ICAAP] else []);
  assert o.csrbb_conformant == (if o.in_scope then method_defined && icaap_included else true);
  assert o.compliance_flags == [SCOPE_CHECKED] + (if o.in_scope then [IN_SCOPE] else []) + (if o.csrbb_conformant then [CONFORMANT] else [GAP]);
}

method ConcretePins()
{
  var a := TwinCompute(100.0, 50.0, 25.0, true, true);
  assert a.in_scope && a.csrbb_conformant;
  assert a.gaps == [];
  assert a.compliance_flags == [SCOPE_CHECKED, IN_SCOPE, CONFORMANT];
  var b := TwinCompute(100.0, 50.0, 25.0, false, false);
  assert !b.csrbb_conformant;
  assert b.gaps == [GAP_METHOD, GAP_ICAAP];
  assert b.compliance_flags == [SCOPE_CHECKED, IN_SCOPE, GAP];
  var c := TwinCompute(0.0, 0.0, 0.0, false, false);
  assert !c.in_scope;
  assert c.csrbb_conformant;
  assert c.gaps == [];
  assert c.compliance_flags == [SCOPE_CHECKED, CONFORMANT];
  var d := TwinCompute(-100.0, 50.0, 25.0, false, false);
  assert d.in_scope_amount == -25.0;
  assert !d.in_scope;
}
