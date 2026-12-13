// Target: art-192-conversion-receipt-verifier
// Mechanical proof model; no human wrote the spec.
// Mechanical proof model; no human wrote the spec.
//
// Model of compute(pp) over exact values: Dafny `bool`, `int`, `seq<char>` only.
// The kernel has no money/rate fields and performs no rounding, so no real-valued
// fields and no round-to-cents helper are present. SHA-256 recomputation of the
// JCS-canonical receipt is uninterpreted: binding_ok is supplied as a boolean
// parameter (bindingOk) by the twin driver, and the decision logic is what is
// proved here. Clause ids match spec-reconciled.md.

datatype Out = Out(
  verdict: seq<char>,
  binding_ok: bool,
  digest_ok: bool,
  checks: seq<bool>
)

function verdictOf(structOk: bool, bindingOk: bool, digestOk: bool): seq<char>
{
  if !structOk then "malformed"
  else if !bindingOk then "binding_mismatch"
  else if !digestOk then "digest_mismatch"
  else "valid"
}

lemma DeMorgan(a: bool, b: bool)
  ensures !(a && b) == (!a || !b)
{
}

lemma DigestImplicationForm(recInPresent: bool, recInOk: bool, recOutPresent: bool, recOutOk: bool)
  ensures ((!recInPresent || recInOk) && (!recOutPresent || recOutOk)) ==
          ((recInPresent ==> recInOk) && (recOutPresent ==> recOutOk))
{
}

lemma CheckListBase(structOk: bool, recInPresent: bool, recOutPresent: bool)
  ensures structOk ==> 5 + (if recInPresent then 1 else 0) + (if recOutPresent then 1 else 0) >= 5
{
}

method TwinCompute(
  structOk: bool,
  inHexOk: bool,
  outHexOk: bool,
  identityOk: bool,
  bindingOk: bool,
  recInPresent: bool,
  recInOk: bool,
  recOutPresent: bool,
  recOutOk: bool
) returns (o: Out)
  // SPEC S1
  ensures !structOk ==> (o.verdict == "malformed" && o.binding_ok == false && |o.checks| == 1 && o.checks[0] == false)
  // SPEC S2
  ensures structOk ==> (o.binding_ok == bindingOk && |o.checks| >= 5 && o.checks[1] == inHexOk && o.checks[2] == outHexOk && o.checks[3] == identityOk && o.checks[4] == bindingOk)
  // SPEC S3
  ensures structOk ==> o.digest_ok == ((!recInPresent || recInOk) && (!recOutPresent || recOutOk))
  // SPEC S4
  ensures structOk && !bindingOk ==> o.verdict == "binding_mismatch"
  // SPEC S5
  ensures structOk && bindingOk && !o.digest_ok ==> o.verdict == "digest_mismatch"
  // SPEC S6
  ensures structOk && bindingOk && o.digest_ok ==> o.verdict == "valid"
  // SPEC S7
  ensures o.verdict == "valid" ==> (o.binding_ok && o.digest_ok)
  // SPEC S8
  ensures o.verdict == "binding_mismatch" ==> !o.binding_ok
  // SPEC S9
  ensures o.verdict == "digest_mismatch" ==> (o.binding_ok && !o.digest_ok)
  // SPEC S10
  ensures o.verdict == "malformed" || o.verdict == "valid" || o.verdict == "binding_mismatch" || o.verdict == "digest_mismatch"
  // SPEC S11
  ensures structOk ==> |o.checks| == 5 + (if recInPresent then 1 else 0) + (if recOutPresent then 1 else 0)
  // SPEC S12
  ensures structOk && recInPresent ==> o.checks[5] == recInOk
  // SPEC S13
  ensures structOk && recOutPresent ==> o.checks[|o.checks|-1] == recOutOk
  // CANDIDATE S14
  ensures structOk ==> o.checks[0] == true
{
  var dig: bool := (!recInPresent || recInOk) && (!recOutPresent || recOutOk);
  var c: seq<bool> := [structOk];
  if structOk {
    c := c + [inHexOk, outHexOk, identityOk, bindingOk];
    assert |c| == 5;
    assert c[0] == true;
    assert c[1] == inHexOk;
    assert c[2] == outHexOk;
    assert c[3] == identityOk;
    assert c[4] == bindingOk;
    if recInPresent {
      c := c + [recInOk];
      assert |c| == 6;
      assert c[5] == recInOk;
    }
    if recOutPresent {
      c := c + [recOutOk];
      if recInPresent {
        assert c[6] == recOutOk;
      } else {
        assert c[5] == recOutOk;
      }
      assert c[|c|-1] == recOutOk;
    }
    assert |c| == 5 + (if recInPresent then 1 else 0) + (if recOutPresent then 1 else 0);
    o := Out(verdictOf(structOk, bindingOk, dig), bindingOk, dig, c);
    if !bindingOk {
      assert o.verdict == "binding_mismatch";
      assert o.verdict != "valid";
      assert o.verdict != "digest_mismatch";
      assert o.verdict != "malformed";
    } else if !dig {
      assert o.verdict == "digest_mismatch";
      assert o.verdict != "valid";
      assert o.verdict != "binding_mismatch";
      assert o.verdict != "malformed";
    } else {
      assert o.verdict == "valid";
      assert o.verdict != "malformed";
      assert o.verdict != "binding_mismatch";
      assert o.verdict != "digest_mismatch";
    }
  } else {
    o := Out("malformed", false, false, c);
    assert |c| == 1;
    assert c[0] == false;
    assert o.verdict == "malformed";
    assert o.verdict != "valid";
    assert o.verdict != "binding_mismatch";
    assert o.verdict != "digest_mismatch";
  }
}

method AssertProperties(
  structOk: bool,
  inHexOk: bool,
  outHexOk: bool,
  identityOk: bool,
  bindingOk: bool,
  recInPresent: bool,
  recInOk: bool,
  recOutPresent: bool,
  recOutOk: bool
) {
  var o := TwinCompute(structOk, inHexOk, outHexOk, identityOk, bindingOk, recInPresent, recInOk, recOutPresent, recOutOk);
  assert !structOk ==> (o.verdict == "malformed" && o.binding_ok == false && |o.checks| == 1 && o.checks[0] == false);
  assert structOk ==> (o.binding_ok == bindingOk && |o.checks| >= 5 && o.checks[1] == inHexOk && o.checks[2] == outHexOk && o.checks[3] == identityOk && o.checks[4] == bindingOk);
  assert structOk ==> o.digest_ok == ((!recInPresent || recInOk) && (!recOutPresent || recOutOk));
  assert structOk && !bindingOk ==> o.verdict == "binding_mismatch";
  assert structOk && bindingOk && !o.digest_ok ==> o.verdict == "digest_mismatch";
  assert structOk && bindingOk && o.digest_ok ==> o.verdict == "valid";
  assert o.verdict == "valid" ==> (o.binding_ok && o.digest_ok);
  assert o.verdict == "binding_mismatch" ==> !o.binding_ok;
  assert o.verdict == "digest_mismatch" ==> (o.binding_ok && !o.digest_ok);
  assert o.verdict == "malformed" || o.verdict == "valid" || o.verdict == "binding_mismatch" || o.verdict == "digest_mismatch";
  assert structOk ==> |o.checks| == 5 + (if recInPresent then 1 else 0) + (if recOutPresent then 1 else 0);
  assert structOk && recInPresent ==> o.checks[5] == recInOk;
  assert structOk && recOutPresent ==> o.checks[|o.checks|-1] == recOutOk;
  assert structOk ==> o.checks[0] == true;
}
