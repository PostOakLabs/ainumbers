// Target: art-132-agent-key-rotation-auditor
// Exact model of kernel.mjs compute(). Timestamps and the maximum age are
// `real` throughout (the task permits real or int; real is used consistently).
// The driver's presence booleans model the JS `typeof === 'number'` test on
// finite inputs. All required properties are plain arithmetic / propositional
// formulas in TwinCompute's ensures; no opaque helper appears there.

datatype Posture = HEALTHY | ROTATION_STAGED | ACTION_REQUIRED

datatype Out = Out(key_age_known: bool, key_age_s: real, rotation_due: bool,
                   alg_ok: bool, next_key_present: bool, posture: Posture)

method TwinCompute(has_created: bool, created: real, has_now: bool, now: real,
                   max_age: real, next_present: bool, alg_ok: bool)
  returns (o: Out)
  // R1a
  ensures o.key_age_known == (has_created && has_now)
  // R1b
  ensures o.key_age_known ==> o.key_age_s == now - created
  // R2
  ensures o.rotation_due == (has_created && has_now && now - created >= max_age)
  // R3
  ensures (o.posture == HEALTHY) == (!o.rotation_due && alg_ok)
  // R4
  ensures (o.posture == ROTATION_STAGED) == (o.rotation_due && next_present)
  // R5
  ensures (o.posture == ACTION_REQUIRED) ==
    ((!o.rotation_due && !alg_ok) || (o.rotation_due && !next_present))
  // R6a
  ensures o.alg_ok == alg_ok
  // R6b
  ensures o.next_key_present == next_present
  // R7a
  ensures !o.key_age_known ==> !o.rotation_due
  // R7b
  ensures !o.key_age_known ==> (o.posture == HEALTHY) == alg_ok
  // R7c
  ensures !o.key_age_known ==> (o.posture == ACTION_REQUIRED) == (!alg_ok)
  // R8
  ensures o.rotation_due && alg_ok && next_present ==> o.posture == ROTATION_STAGED
  // R9
  ensures has_created && has_now && max_age <= 0.0 && now >= created ==> o.rotation_due
{
  var known: bool := has_created && has_now;
  var age: real := if known then now - created else 0.0;
  var due: bool := known && now - created >= max_age;
  var pos: Posture := if !due && alg_ok then HEALTHY
                      else if due && next_present then ROTATION_STAGED
                      else ACTION_REQUIRED;

  assert age == (if known then now - created else 0.0);
  assert due == (has_created && has_now && now - created >= max_age);
  assert pos == HEALTHY || pos == ROTATION_STAGED || pos == ACTION_REQUIRED;

  if pos == HEALTHY {
    assert !due && alg_ok;
    assert pos != ROTATION_STAGED;
    assert pos != ACTION_REQUIRED;
  } else if pos == ROTATION_STAGED {
    assert due && next_present;
    assert pos != HEALTHY;
    assert pos != ACTION_REQUIRED;
  } else {
    assert pos == ACTION_REQUIRED;
    assert (!due && !alg_ok) || (due && !next_present);
    assert pos != HEALTHY;
    assert pos != ROTATION_STAGED;
  }

  if !known {
    assert !due;
    if alg_ok {
      assert pos == HEALTHY;
    } else {
      assert pos == ACTION_REQUIRED;
    }
  }

  if has_created && has_now && max_age <= 0.0 && now >= created {
    assert now - created >= 0.0;
    assert now - created >= max_age;
    assert due;
  }

  o := Out(known, age, due, alg_ok, next_present, pos);
}

// ---- Spec consumer: one assertion per property ---------------------------

method TwinPostconditionConsumer(has_created: bool, created: real, has_now: bool,
                                 now: real, max_age: real, next_present: bool,
                                 alg_ok: bool)
{
  var o := TwinCompute(has_created, created, has_now, now, max_age, next_present, alg_ok);
  // R1
  assert o.key_age_known == (has_created && has_now);
  assert o.key_age_known ==> o.key_age_s == now - created;
  // R2
  assert o.rotation_due == (has_created && has_now && now - created >= max_age);
  // R3
  assert (o.posture == HEALTHY) == (!o.rotation_due && alg_ok);
  // R4
  assert (o.posture == ROTATION_STAGED) == (o.rotation_due && next_present);
  // R5
  assert (o.posture == ACTION_REQUIRED) ==
    ((!o.rotation_due && !alg_ok) || (o.rotation_due && !next_present));
  // R6
  assert o.alg_ok == alg_ok;
  assert o.next_key_present == next_present;
  // R7
  assert !o.key_age_known ==> !o.rotation_due;
  assert !o.key_age_known ==> (o.posture == HEALTHY) == alg_ok;
  assert !o.key_age_known ==> (o.posture == ACTION_REQUIRED) == (!alg_ok);
  // R8
  assert o.rotation_due && alg_ok && next_present ==> o.posture == ROTATION_STAGED;
  // R9
  assert has_created && has_now && max_age <= 0.0 && now >= created ==> o.rotation_due;
}

// ---- Bonus B1 -------------------------------------------------------------

lemma SubtractMono(a: real, b: real, c: real)
  requires a <= b
  ensures a - c <= b - c
{
}

method BonusB1(has_created: bool, created: real, has_now: bool,
               max_age: real, next_present: bool, alg_ok: bool,
               now1: real, now2: real)
  returns (o1: Out, o2: Out)
  requires now1 <= now2
  // B1
  ensures o1.rotation_due ==> o2.rotation_due
{
  o1 := TwinCompute(has_created, created, has_now, now1, max_age, next_present, alg_ok);
  o2 := TwinCompute(has_created, created, has_now, now2, max_age, next_present, alg_ok);
  if o1.rotation_due {
    assert has_created && has_now && now1 - created >= max_age;
    SubtractMono(now1, now2, created);
    assert now2 - created >= max_age;
    assert o2.rotation_due;
  }
}

// ---- Golden-vector parity (ten vectors from fixtures.json) ----------------

method FixtureParity()
{
  var v1 := TwinCompute(true, 1000000.0, true, 1864000.0, 7776000.0, false, true);
  assert v1.key_age_s == 864000.0 && !v1.rotation_due && v1.posture == HEALTHY;
  assert v1.alg_ok && !v1.next_key_present;

  var v2 := TwinCompute(true, 1000000.0, true, 9640000.0, 7776000.0, true, true);
  assert v2.key_age_s == 8640000.0 && v2.rotation_due && v2.posture == ROTATION_STAGED;

  var v3 := TwinCompute(true, 1000000.0, true, 9640000.0, 7776000.0, false, true);
  assert v3.key_age_s == 8640000.0 && v3.rotation_due && v3.posture == ACTION_REQUIRED;

  var v4 := TwinCompute(true, 0.0, true, 7776000.0, 7776000.0, true, true);
  assert v4.key_age_s == 7776000.0 && v4.rotation_due && v4.posture == ROTATION_STAGED;

  var v5 := TwinCompute(true, 0.0, true, 7775999.0, 7776000.0, true, true);
  assert v5.key_age_s == 7775999.0 && !v5.rotation_due && v5.posture == HEALTHY;

  var v6 := TwinCompute(true, 1000000.0, true, 1086400.0, 7776000.0, true, false);
  assert v6.key_age_s == 86400.0 && !v6.rotation_due && !v6.alg_ok && v6.posture == ACTION_REQUIRED;

  var v7 := TwinCompute(false, 0.0, false, 0.0, 7776000.0, true, true);
  assert !v7.key_age_known && !v7.rotation_due && v7.posture == HEALTHY && v7.alg_ok;

  var v8 := TwinCompute(true, 0.0, true, 3456000.0, 2592000.0, true, true);
  assert v8.key_age_s == 3456000.0 && v8.rotation_due && v8.posture == ROTATION_STAGED;

  var v9 := TwinCompute(true, 5000.0, true, 1000.0, 7776000.0, false, true);
  assert v9.key_age_s == -4000.0 && !v9.rotation_due && v9.posture == HEALTHY;

  var v10 := TwinCompute(true, 0.0, true, 8640000.0, 7776000.0, true, false);
  assert v10.key_age_s == 8640000.0 && v10.rotation_due && !v10.alg_ok && v10.posture == ROTATION_STAGED;
}
