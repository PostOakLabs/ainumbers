// Target: art-193-metadata-sanitization-prover
// Mechanical proof model; no human wrote the spec.
// Mechanical proof model; no human wrote the spec.
//
// Exact model of compute(pp) over int/seq<char>. Findings are field names and
// categories only (never values). SHA-256 of the canonical record core is an
// external uninterpreted value and is deliberately outside TwinCompute's
// contract and outside the twin comparison.

datatype Finding = Finding(field: seq<char>, category: seq<char>, action: seq<char>)

datatype Out = Out(
  file_type: seq<char>,
  original_sha256: seq<char>,
  sanitized_sha256: seq<char>,
  findings: seq<Finding>,
  total: int,
  removed: int,
  redacted: int,
  retained: int,
  residual_count: int,
  bytes_before: int,
  bytes_after: int,
  has_bytes_before: bool,
  has_bytes_after: bool,
  verdict: seq<char>,
  record_version: seq<char>
)

function ValidCategory(c: seq<char>): bool
{
  c == "gps" || c == "author" || c == "device" || c == "timestamp" ||
  c == "software" || c == "comment" || c == "other"
}

function ValidAction(a: seq<char>): bool
{
  a == "removed" || a == "redacted" || a == "retained"
}

function ValidCategories(fs: seq<Finding>, i: int): bool
  decreases |fs| - i
{
  if i < 0 || i >= |fs| then true
  else ValidCategory(fs[i].category) && ValidCategories(fs, i + 1)
}

function ValidActions(fs: seq<Finding>, i: int): bool
  decreases |fs| - i
{
  if i < 0 || i >= |fs| then true
  else ValidAction(fs[i].action) && ValidActions(fs, i + 1)
}

function CountAction(fs: seq<Finding>, a: seq<char>, i: int): int
  decreases |fs| - i
{
  if i < 0 || i >= |fs| then 0
  else (if fs[i].action == a then 1 else 0) + CountAction(fs, a, i + 1)
}

function CountCategory(fs: seq<Finding>, c: seq<char>, i: int): int
  decreases |fs| - i
{
  if i < 0 || i >= |fs| then 0
  else (if fs[i].category == c then 1 else 0) + CountCategory(fs, c, i + 1)
}

lemma CountActionNonneg(fs: seq<Finding>, a: seq<char>, i: int)
  requires 0 <= i <= |fs|
  ensures CountAction(fs, a, i) >= 0
  decreases |fs| - i
{
  if i < |fs| {
    CountActionNonneg(fs, a, i + 1);
  }
}

lemma CountCategoryNonneg(fs: seq<Finding>, c: seq<char>, i: int)
  requires 0 <= i <= |fs|
  ensures CountCategory(fs, c, i) >= 0
  decreases |fs| - i
{
  if i < |fs| {
    CountCategoryNonneg(fs, c, i + 1);
  }
}

lemma CountActionSum(fs: seq<Finding>, i: int)
  requires 0 <= i <= |fs|
  requires ValidActions(fs, i)
  ensures CountAction(fs, "removed", i) + CountAction(fs, "redacted", i) + CountAction(fs, "retained", i) == |fs| - i
  decreases |fs| - i
{
  if i < |fs| {
    assert ValidAction(fs[i].action);
    assert ValidActions(fs, i + 1);
    CountActionSum(fs, i + 1);
  }
}

method TwinCompute(
  file_type: seq<char>,
  original_sha256: seq<char>,
  sanitized_sha256: seq<char>,
  findings: seq<Finding>,
  bytes_before: int,
  bytes_after: int,
  has_bytes_before: bool,
  has_bytes_after: bool,
  digests_valid: bool,
  digests_equal: bool
) returns (o: Out)
  requires file_type == "jpeg" || file_type == "png" || file_type == "pdf" || file_type == "docx" || file_type == "generic"
  requires ValidCategories(findings, 0)
  requires ValidActions(findings, 0)
  // SPEC S1
  ensures o.total == |findings|
  // CANDIDATE S13
  ensures o.removed == CountAction(findings, "removed", 0)
  // CANDIDATE S14
  ensures o.redacted == CountAction(findings, "redacted", 0)
  // CANDIDATE S15
  ensures o.retained == CountAction(findings, "retained", 0)
  // SPEC S2
  ensures o.removed + o.redacted + o.retained == o.total
  // SPEC S3
  ensures (file_type == "pdf" || file_type == "docx") ==> o.verdict == "not_verifiable"
  // SPEC S4
  ensures !(file_type == "pdf" || file_type == "docx") && o.retained == 0 ==> o.verdict == "sanitized"
  // SPEC S5
  ensures !(file_type == "pdf" || file_type == "docx") && o.retained > 0 ==> o.verdict == "partially_sanitized"
  // SPEC S6
  ensures o.residual_count >= o.retained
  // SPEC S7
  ensures file_type == "png" ==> o.residual_count >= o.retained + 1
  // SPEC S8
  ensures file_type == "jpeg" && CountCategory(findings, "comment", 0) == 0 ==> o.residual_count >= o.retained + 1
  // SPEC S9
  ensures has_bytes_before ==> o.bytes_before == bytes_before && has_bytes_after ==> o.bytes_after == bytes_after
  // SPEC S10
  ensures o.file_type == file_type
  // CANDIDATE S11
  ensures (file_type == "pdf" || file_type == "docx") ==> o.residual_count >= o.retained + 1
  // CANDIDATE S12
  ensures digests_valid && digests_equal && |findings| > 0 ==> o.residual_count >= o.retained + 1
{
  var rm := CountAction(findings, "removed", 0);
  var rr := CountAction(findings, "redacted", 0);
  var ret := CountAction(findings, "retained", 0);
  CountActionSum(findings, 0);
  var cc := CountCategory(findings, "comment", 0);

  var rc := ret;
  if file_type == "jpeg" && cc == 0 {
    rc := rc + 1;
  }
  if file_type == "png" {
    rc := rc + 1;
  }
  if file_type == "pdf" || file_type == "docx" {
    rc := rc + 1;
  }
  if digests_valid && digests_equal && |findings| > 0 {
    rc := rc + 1;
  }

  var vd: seq<char> := "sanitized";
  if file_type == "pdf" || file_type == "docx" {
    vd := "not_verifiable";
  } else if ret > 0 {
    vd := "partially_sanitized";
  }

  o := Out(file_type, original_sha256, sanitized_sha256, findings, |findings|, rm, rr, ret, rc,
           bytes_before, bytes_after, has_bytes_before, has_bytes_after, vd, "1.0");
}

// Assertion consumer: every published clause is re-asserted from the compiled
// contract alone. This is the mechanical dependency that makes S1/S2 mutants
// of TwinCompute's ensures fail to verify.
method VerifyContract(
  file_type: seq<char>,
  original_sha256: seq<char>,
  sanitized_sha256: seq<char>,
  findings: seq<Finding>,
  bytes_before: int,
  bytes_after: int,
  has_bytes_before: bool,
  has_bytes_after: bool,
  digests_valid: bool,
  digests_equal: bool
)
  requires file_type == "jpeg" || file_type == "png" || file_type == "pdf" || file_type == "docx" || file_type == "generic"
  requires ValidCategories(findings, 0)
  requires ValidActions(findings, 0)
{
  var o := TwinCompute(file_type, original_sha256, sanitized_sha256, findings, bytes_before,
                       bytes_after, has_bytes_before, has_bytes_after, digests_valid, digests_equal);
  assert o.total == |findings|;
  assert o.removed == CountAction(findings, "removed", 0);
  assert o.redacted == CountAction(findings, "redacted", 0);
  assert o.retained == CountAction(findings, "retained", 0);
  assert o.removed + o.redacted + o.retained == o.total;
  assert (file_type == "pdf" || file_type == "docx") ==> o.verdict == "not_verifiable";
  assert !(file_type == "pdf" || file_type == "docx") && o.retained == 0 ==> o.verdict == "sanitized";
  assert !(file_type == "pdf" || file_type == "docx") && o.retained > 0 ==> o.verdict == "partially_sanitized";
  assert o.residual_count >= o.retained;
  assert file_type == "png" ==> o.residual_count >= o.retained + 1;
  assert file_type == "jpeg" && CountCategory(findings, "comment", 0) == 0 ==> o.residual_count >= o.retained + 1;
  assert has_bytes_before ==> o.bytes_before == bytes_before && has_bytes_after ==> o.bytes_after == bytes_after;
  assert o.file_type == file_type;
  assert (file_type == "pdf" || file_type == "docx") ==> o.residual_count >= o.retained + 1;
  assert digests_valid && digests_equal && |findings| > 0 ==> o.residual_count >= o.retained + 1;
}
