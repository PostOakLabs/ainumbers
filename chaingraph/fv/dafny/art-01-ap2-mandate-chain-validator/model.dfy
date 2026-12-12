// Target: art-01-ap2-mandate-chain-validator
// Mechanical proof model; no human wrote the spec.
//
// The driver resolves mandate strings, ISO timestamps, parent-hash formats,
// scope and amount comparisons, HNP policy and all detail text, then passes
// one boolean per check. Dafny decides the eight check statuses, the failing
// and warning id sets and the overall verdict. hnp_mode is 0 strict,
// 1 lenient, 2 off. NO float types anywhere.

function failingIds(
  struct_ok: bool, parent_ok: bool, hash_ok: bool, ttl_ok: bool,
  scope_ok: bool, spend_ok: bool, hnp_ok: bool, hnp_mode: int, issued_ok: bool
): seq<seq<char>>
{
  (if struct_ok then [] else ["struct"])
  + (if parent_ok then [] else ["parent_id"])
  + (if hash_ok then [] else ["parent_hash"])
  + (if ttl_ok then [] else ["ttl"])
  + (if scope_ok then [] else ["scope"])
  + (if spend_ok then [] else ["spend"])
  + (if hnp_mode == 2 || hnp_ok || hnp_mode == 1 then [] else ["hnp"])
  + (if issued_ok then [] else ["issued_at"])
}

function warningIds(hnp_ok: bool, hnp_mode: int): seq<seq<char>>
{
  if hnp_mode == 1 && !hnp_ok then ["hnp"] else []
}

function verdictOf(failing: seq<seq<char>>, warning: seq<seq<char>>): seq<char>
{
  if |failing| > 0 then "FAIL" else (if |warning| > 0 then "WARN" else "PASS")
}

lemma VerdictSamples()
  ensures verdictOf([], []) == "PASS"
  ensures verdictOf([], ["hnp"]) == "WARN"
  ensures verdictOf(["spend"], []) == "FAIL"
  ensures failingIds(true, true, true, true, true, true, true, 0, true) == []
  ensures failingIds(true, true, true, true, true, false, true, 0, true) == ["spend"]
  ensures warningIds(false, 1) == ["hnp"]
  ensures warningIds(false, 2) == []
{
}

datatype Out = Out(
  verdict: seq<char>,
  checks_run: int,
  failing_ids: seq<seq<char>>,
  warning_ids: seq<seq<char>>,
  has_cart: bool,
  human_not_present: bool
)

method TwinCompute(
  struct_ok: bool, parent_ok: bool, hash_ok: bool, ttl_ok: bool,
  scope_ok: bool, spend_ok: bool, hnp_ok: bool, hnp_mode: int, issued_ok: bool,
  has_cart: bool, intent_hnp: bool
) returns (o: Out)
  requires 0 <= hnp_mode <= 2
  // SPEC S1
  ensures o.checks_run == 8
  // SPEC S2
  ensures o.failing_ids == failingIds(struct_ok, parent_ok, hash_ok, ttl_ok, scope_ok, spend_ok, hnp_ok, hnp_mode, issued_ok)
  // SPEC S3
  ensures o.warning_ids == warningIds(hnp_ok, hnp_mode)
  // SPEC S4
  ensures o.verdict == verdictOf(o.failing_ids, o.warning_ids)
  // SPEC S5
  ensures (o.verdict == "FAIL") == (|o.failing_ids| > 0)
  // SPEC S6
  ensures hnp_mode == 2 ==> "hnp" !in o.failing_ids && "hnp" !in o.warning_ids
  // SPEC S7
  ensures o.has_cart == has_cart
  // SPEC S8
  ensures o.human_not_present == intent_hnp
{
  var fails := failingIds(struct_ok, parent_ok, hash_ok, ttl_ok, scope_ok, spend_ok, hnp_ok, hnp_mode, issued_ok);
  var warns := warningIds(hnp_ok, hnp_mode);
  var verdict := verdictOf(fails, warns);
  o := Out(verdict, 8, fails, warns, has_cart, intent_hnp);
}

method AssertSpec()
{
  var a := TwinCompute(true, true, true, true, true, true, true, 0, true, true, false);
  assert a.verdict == "PASS";
  assert a.failing_ids == [];
  assert a.warning_ids == [];
  assert a.checks_run == 8;
  assert a.has_cart;
  assert !a.human_not_present;

  var b := TwinCompute(true, true, true, true, true, false, true, 0, true, true, false);
  assert b.verdict == "FAIL";
  assert b.failing_ids == ["spend"];
  assert b.warning_ids == [];

  var c := TwinCompute(true, true, true, true, true, true, false, 1, true, true, true);
  assert c.verdict == "WARN";
  assert c.failing_ids == [];
  assert c.warning_ids == ["hnp"];
  assert c.human_not_present;

  var d := TwinCompute(true, true, true, true, true, true, false, 2, true, false, false);
  assert d.verdict == "PASS";
  assert "hnp" !in d.failing_ids;
  VerdictSamples();
}
