// Target: art-349-fedwire-structured-address-linter
// Mechanical proof model; no human wrote the spec.
// Mechanical proof model; no human wrote the spec.
//
// Model of compute(pp) over exact int, bool and seq<char>. NO float types.
// Inputs are POST-RESOLUTION by the driver: booleans and derived counts.
// Dafny decides the five-way structure branch, the ERROR count, the boolean
// compliance verdict and the readiness percentage. The driver assembles all
// violation objects and converts compliant to null when indeterminate.

function maxInt(a: int, b: int): int
{
  if a >= b then a else b
}

function structureType(has_adr: bool, structured_count: int, has_country: bool,
                       has_town: bool, adr_count: int): seq<char>
{
  if !has_adr && structured_count >= 1 && has_country then "FULLY_STRUCTURED"
  else if has_town && has_country && adr_count <= 2 then "HYBRID"
  else if has_adr && structured_count == 0 && !has_town then "UNSTRUCTURED"
  else if !has_adr && !has_country && structured_count == 0 && !has_town then "EMPTY"
  else "MIXED_INVALID"
}

function baseErrors(st: seq<char>, enforcement_in_force: bool): int
{
  if (st == "UNSTRUCTURED" && enforcement_in_force) || st == "MIXED_INVALID" || st == "EMPTY" then 1 else 0
}

function errorCount(st: seq<char>, adr_count: int, long_lines: int,
                    duplication_count: int, country_invalid: bool,
                    enforcement_in_force: bool): int
{
  baseErrors(st, enforcement_in_force)
  + (if st == "HYBRID" && adr_count > 2 then 1 else 0)
  + (if st == "HYBRID" then long_lines else 0)
  + duplication_count
  + (if country_invalid then 1 else 0)
}

function compliantOf(st: seq<char>, errors: int, enforcement_in_force: bool): bool
{
  errors == 0 && (st == "FULLY_STRUCTURED" || (st == "HYBRID" && enforcement_in_force))
}

function readinessOf(errors: int, compliant: bool): int
{
  if compliant then 100 else maxInt(0, 100 - errors * 20)
}

lemma ErrorCountNonneg(st: seq<char>, adr_count: int, long_lines: int,
                       duplication_count: int, country_invalid: bool,
                       enforcement_in_force: bool)
  requires 0 <= long_lines && 0 <= duplication_count
  ensures errorCount(st, adr_count, long_lines, duplication_count, country_invalid, enforcement_in_force) >= 0
{
}

lemma ReadinessRange(errors: int, compliant: bool)
  requires 0 <= errors
  ensures 0 <= readinessOf(errors, compliant) && readinessOf(errors, compliant) <= 100
{
}

lemma StructureBranchWitnesses()
  ensures structureType(false, 3, true, true, 0) == "FULLY_STRUCTURED"
  ensures structureType(true, 1, true, true, 2) == "HYBRID"
  ensures structureType(true, 0, false, false, 1) == "UNSTRUCTURED"
  ensures structureType(false, 0, false, false, 0) == "EMPTY"
  ensures structureType(true, 1, true, false, 2) == "MIXED_INVALID"
{
}

lemma ComplianceWitnesses()
  ensures compliantOf("FULLY_STRUCTURED", 0, false) == true
  ensures compliantOf("HYBRID", 0, false) == false
  ensures compliantOf("HYBRID", 0, true) == true
  ensures compliantOf("UNSTRUCTURED", 1, false) == false
  ensures readinessOf(0, true) == 100
  ensures readinessOf(2, false) == 60
  ensures readinessOf(10, false) == 0
{
}

datatype Out = Out(
  structure_type: seq<char>,
  error_count: int,
  compliant: bool,
  readiness_pct: int
)

method TwinCompute(
  has_adr: bool, structured_count: int, has_country: bool, has_town: bool,
  adr_count: int, long_lines: int, duplication_count: int, country_invalid: bool,
  enforcement_in_force: bool
) returns (o: Out)
  requires 0 <= structured_count && structured_count <= 4
  requires 0 <= adr_count && 0 <= long_lines && long_lines <= adr_count
  requires 0 <= duplication_count
  // SPEC S1
  ensures o.structure_type == structureType(has_adr, structured_count, has_country, has_town, adr_count)
  // SPEC S2
  ensures o.error_count == errorCount(o.structure_type, adr_count, long_lines, duplication_count, country_invalid, enforcement_in_force)
  // SPEC S3
  ensures o.compliant == compliantOf(o.structure_type, o.error_count, enforcement_in_force)
  // SPEC S4
  ensures o.readiness_pct == readinessOf(o.error_count, o.compliant)
  // SPEC S5
  ensures 0 <= o.error_count
  // SPEC S6
  ensures 0 <= o.readiness_pct && o.readiness_pct <= 100
  // CANDIDATE S7
  ensures o.compliant ==> o.error_count == 0
{
  var st := structureType(has_adr, structured_count, has_country, has_town, adr_count);
  var errs := errorCount(st, adr_count, long_lines, duplication_count, country_invalid, enforcement_in_force);
  var ok := compliantOf(st, errs, enforcement_in_force);
  var rdy := readinessOf(errs, ok);
  ErrorCountNonneg(st, adr_count, long_lines, duplication_count, country_invalid, enforcement_in_force);
  ReadinessRange(errs, ok);
  assert errs >= 0;
  assert 0 <= rdy <= 100;
  assert ok ==> errs == 0;
  o := Out(st, errs, ok, rdy);
}

method AssertSpec(
  has_adr: bool, structured_count: int, has_country: bool, has_town: bool,
  adr_count: int, long_lines: int, duplication_count: int, country_invalid: bool,
  enforcement_in_force: bool
)
  requires 0 <= structured_count && structured_count <= 4
  requires 0 <= adr_count && 0 <= long_lines && long_lines <= adr_count
  requires 0 <= duplication_count
{
  var o := TwinCompute(has_adr, structured_count, has_country, has_town,
                       adr_count, long_lines, duplication_count, country_invalid,
                       enforcement_in_force);
  assert o.structure_type == structureType(has_adr, structured_count, has_country, has_town, adr_count);
  assert o.error_count == errorCount(o.structure_type, adr_count, long_lines, duplication_count, country_invalid, enforcement_in_force);
  assert o.compliant == compliantOf(o.structure_type, o.error_count, enforcement_in_force);
  assert o.readiness_pct == readinessOf(o.error_count, o.compliant);
  assert 0 <= o.error_count;
  assert 0 <= o.readiness_pct && o.readiness_pct <= 100;
  assert o.compliant ==> o.error_count == 0;
  StructureBranchWitnesses();
  assert structureType(false, 3, true, true, 0) == "FULLY_STRUCTURED";
  assert structureType(true, 1, true, true, 2) == "HYBRID";
  assert structureType(true, 0, false, false, 1) == "UNSTRUCTURED";
  assert structureType(false, 0, false, false, 0) == "EMPTY";
  assert structureType(true, 1, true, false, 2) == "MIXED_INVALID";
  ComplianceWitnesses();
  assert compliantOf("FULLY_STRUCTURED", 0, false) == true;
  assert compliantOf("HYBRID", 0, false) == false;
  assert compliantOf("HYBRID", 0, true) == true;
  assert compliantOf("UNSTRUCTURED", 1, false) == false;
  assert readinessOf(0, true) == 100;
  assert readinessOf(2, false) == 60;
  assert readinessOf(10, false) == 0;
  var d := TwinCompute(false, 4, true, false, 0, 0, 0, false, false);
  assert d.structure_type == "FULLY_STRUCTURED";
  assert d.error_count == 0;
  assert d.compliant == true;
  assert d.readiness_pct == 100;
}
