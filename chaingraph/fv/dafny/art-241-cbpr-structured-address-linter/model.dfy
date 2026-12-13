// Target: art-241-cbpr-structured-address-linter
// Dafny model. Model of compute(pp) over exact int, bool and seq<char>.
// NO float types anywhere. Inputs are POST-RESOLUTION by the driver: booleans,
// counts and the normalized strings. Dafny decides the structure branch, the
// aggregated error count, compliance and readiness. Violation objects are
// assembled by the driver from the same counts.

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

function baseErrors(st: seq<char>): int
{
  if st == "UNSTRUCTURED" || st == "MIXED_INVALID" || st == "EMPTY" then 1 else 0
}

function errorCount(st: seq<char>, adr_count: int, long_lines: int,
                    duplication_count: int, country_invalid: bool): int
{
  baseErrors(st)
  + (if st == "HYBRID" && adr_count > 2 then 1 else 0)
  + (if st == "HYBRID" then long_lines else 0)
  + duplication_count
  + (if country_invalid then 1 else 0)
}

function compliantOf(st: seq<char>, errors: int): bool
{
  errors == 0 && (st == "FULLY_STRUCTURED" || st == "HYBRID")
}

function readinessOf(errors: int, compliant: bool): int
{
  if compliant then 100 else maxInt(0, 100 - errors * 20)
}

lemma FullyStructuredIsCompliant()
  ensures compliantOf("FULLY_STRUCTURED", 0) == true
  ensures readinessOf(0, true) == 100
  ensures compliantOf("UNSTRUCTURED", 1) == false
{
}

lemma ReadinessFloor()
  ensures readinessOf(10, false) == 0
  ensures readinessOf(2, false) == 60
  ensures readinessOf(5, false) == 0
{
}

lemma StructureBranchWitnesses()
  ensures structureType(false, 3, true, true, 0) == "FULLY_STRUCTURED"
  ensures structureType(true, 1, true, true, 2) == "HYBRID"
  ensures structureType(true, 0, false, false, 1) == "UNSTRUCTURED"
  ensures structureType(false, 0, false, false, 0) == "EMPTY"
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
  adr_count: int, long_lines: int, duplication_count: int, country_invalid: bool
) returns (o: Out)
  requires 0 <= structured_count && 0 <= adr_count && 0 <= long_lines
  requires 0 <= duplication_count && long_lines <= adr_count
  // SPEC S1
  ensures o.structure_type == structureType(has_adr, structured_count, has_country, has_town, adr_count)
  // SPEC S2
  ensures o.error_count == errorCount(o.structure_type, adr_count, long_lines, duplication_count, country_invalid)
  // SPEC S3
  ensures o.compliant == (o.error_count == 0 && (o.structure_type == "FULLY_STRUCTURED" || o.structure_type == "HYBRID"))
  // SPEC S4
  ensures o.readiness_pct == (if o.compliant then 100 else maxInt(0, 100 - o.error_count * 20))
  // SPEC S5
  ensures o.compliant ==> o.error_count == 0
{
  var st := structureType(has_adr, structured_count, has_country, has_town, adr_count);
  var errs := errorCount(st, adr_count, long_lines, duplication_count, country_invalid);
  var ok := compliantOf(st, errs);
  o := Out(st, errs, ok, readinessOf(errs, ok));
}

method AssertSpec(
  has_adr: bool, structured_count: int, has_country: bool, has_town: bool,
  adr_count: int, long_lines: int, duplication_count: int, country_invalid: bool
)
  requires 0 <= structured_count && 0 <= adr_count && 0 <= long_lines
  requires 0 <= duplication_count && long_lines <= adr_count
{
  var o := TwinCompute(has_adr, structured_count, has_country, has_town,
                       adr_count, long_lines, duplication_count, country_invalid);
  assert o.structure_type == structureType(has_adr, structured_count, has_country, has_town, adr_count);
  assert o.error_count == errorCount(o.structure_type, adr_count, long_lines, duplication_count, country_invalid);
  assert o.compliant == (o.error_count == 0 && (o.structure_type == "FULLY_STRUCTURED" || o.structure_type == "HYBRID"));
  assert o.readiness_pct == (if o.compliant then 100 else maxInt(0, 100 - o.error_count * 20));
  assert o.compliant ==> o.error_count == 0;
  StructureBranchWitnesses();
  assert structureType(false, 3, true, true, 0) == "FULLY_STRUCTURED";
  assert structureType(true, 1, true, true, 2) == "HYBRID";
  assert structureType(true, 0, false, false, 1) == "UNSTRUCTURED";
  assert structureType(false, 0, false, false, 0) == "EMPTY";
  FullyStructuredIsCompliant();
  assert compliantOf("FULLY_STRUCTURED", 0) == true;
  assert readinessOf(0, true) == 100;
  assert compliantOf("UNSTRUCTURED", 1) == false;
  ReadinessFloor();
  assert readinessOf(10, false) == 0;
  assert readinessOf(2, false) == 60;
  assert readinessOf(5, false) == 0;
  var d := TwinCompute(true, 1, true, true, 2, 0, 2, false);
  assert d.structure_type == "HYBRID";
  assert d.error_count == 2;
  assert d.compliant == false;
  assert d.readiness_pct == 60;
}
