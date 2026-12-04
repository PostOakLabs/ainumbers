// Target: art-287-revocation-status-verifier
// Dafny model. Model of compute(pp) over exact bool, int and seq<char>.
// NO float types anywhere. Error kinds are int codes: 0 none, 1 bad type,
// 2 bad index, 3 no encodedList, 4 bad base64url, 5 over the byte bound,
// 6 index out of range. The driver formats the exact message text from the
// kind and echoes the URL; the kernel decisions are pinned here.

datatype OptBool = NoB | YesB(v: bool)

const NO_SIGNAL: seq<char> := "no-signal"
const ACTIVE: seq<char> := "active"
const REVOKED: seq<char> := "revoked"

function errorKind(
  no_cs: bool, type_ok: bool, index_ok: bool, list_present: bool,
  decode_ok: bool, len_ok: bool, range_ok: bool
): int
{
  if !no_cs then
    (if !type_ok then 1
     else if !index_ok then 2
     else if !list_present then 3
     else if !decode_ok then 4
     else if !len_ok then 5
     else if !range_ok then 6
     else 0)
  else 0
}

function statusFor(no_cs: bool, kind: int, bit: int): seq<char>
{
  if no_cs || kind != 0 then NO_SIGNAL
  else if bit == 1 then REVOKED
  else ACTIVE
}

function revokedFor(no_cs: bool, kind: int, bit: int): OptBool
{
  if no_cs || kind != 0 then NoB else YesB(bit == 1)
}

lemma ErrorKindNoSignal(no_cs: bool, type_ok: bool, index_ok: bool,
                        list_present: bool, decode_ok: bool, len_ok: bool, range_ok: bool)
  requires no_cs
  ensures errorKind(no_cs, type_ok, index_ok, list_present, decode_ok, len_ok, range_ok) == 0
{
}

lemma ErrorKindForcesNoSignal(no_cs: bool, kind: int, bit: int)
  requires kind != 0
  ensures statusFor(no_cs, kind, bit) == NO_SIGNAL
{
}

lemma BitDecidesStatus(no_cs: bool, kind: int, bit: int)
  requires !no_cs && kind == 0
  ensures statusFor(no_cs, kind, bit) == (if bit == 1 then REVOKED else ACTIVE)
  ensures revokedFor(no_cs, kind, bit) == YesB(bit == 1)
{
}

lemma AbsenceIsNoSignal(bit: int)
  ensures statusFor(true, 0, bit) == NO_SIGNAL
  ensures revokedFor(true, 0, bit) == NoB
{
}

datatype Out = Out(
  no_cs: bool,
  error_kind: int,
  status: seq<char>,
  revoked_for_purpose: OptBool,
  has_index: bool,
  index_out: int,
  url: seq<char>,
  escalation: bool
)

method TwinCompute(
  no_cs: bool, type_ok: bool, index_ok: bool, index_is_int: bool, index: int,
  list_present: bool, decode_ok: bool, len_ok: bool, range_ok: bool,
  bit: int, url: seq<char>
) returns (o: Out)
  // SPEC S1
  ensures o.no_cs == no_cs
  // SPEC S2
  ensures o.error_kind == errorKind(no_cs, type_ok, index_ok, list_present, decode_ok, len_ok, range_ok)
  // SPEC S3
  ensures o.status == statusFor(no_cs, o.error_kind, bit)
  // SPEC S4
  ensures o.revoked_for_purpose == revokedFor(no_cs, o.error_kind, bit)
  // SPEC S5
  ensures o.has_index == index_is_int
  // SPEC S6
  ensures o.index_out == index
  // SPEC S7
  ensures o.url == url
  // SPEC S8
  ensures o.escalation == (o.revoked_for_purpose == YesB(true))
  // SPEC S9
  ensures o.error_kind != 0 ==> o.status == NO_SIGNAL
  // SPEC S10
  ensures (o.revoked_for_purpose == YesB(true)) ==> o.status == REVOKED
  // SPEC S11
  ensures no_cs ==> o.error_kind == 0
{
  var k := errorKind(no_cs, type_ok, index_ok, list_present, decode_ok, len_ok, range_ok);
  var rv := revokedFor(no_cs, k, bit);
  if no_cs || k != 0 {
    if k != 0 {
      ErrorKindForcesNoSignal(no_cs, k, bit);
    }
    AbsenceIsNoSignal(bit);
    assert rv == NoB;
  } else {
    BitDecidesStatus(no_cs, k, bit);
    assert rv == YesB(bit == 1);
    assert statusFor(no_cs, k, bit) == (if bit == 1 then REVOKED else ACTIVE);
  }
  o := Out(no_cs, k, statusFor(no_cs, k, bit), rv, index_is_int, index, url, rv == YesB(true));
}

method AssertSpec(
  no_cs: bool, type_ok: bool, index_ok: bool, index_is_int: bool, index: int,
  list_present: bool, decode_ok: bool, len_ok: bool, range_ok: bool,
  bit: int, url: seq<char>
)
{
  var o := TwinCompute(no_cs, type_ok, index_ok, index_is_int, index,
                       list_present, decode_ok, len_ok, range_ok, bit, url);
  assert o.no_cs == no_cs;
  assert o.error_kind == errorKind(no_cs, type_ok, index_ok, list_present, decode_ok, len_ok, range_ok);
  assert o.status == statusFor(no_cs, o.error_kind, bit);
  assert o.has_index == index_is_int;
  assert o.index_out == index;
  assert o.url == url;
  assert o.escalation == (o.revoked_for_purpose == YesB(true));
  assert o.error_kind != 0 ==> o.status == NO_SIGNAL;
  assert no_cs ==> o.error_kind == 0;
  var clean := TwinCompute(false, true, true, true, 0, true, true, true, true, 1, "https://example.org/status/1#0");
  assert clean.error_kind == 0;
  assert clean.status == REVOKED;
  assert clean.revoked_for_purpose == YesB(true);
  assert clean.escalation == true;
  var missing := TwinCompute(true, false, false, false, 0, false, true, true, true, 0, "");
  assert missing.error_kind == 0;
  assert missing.status == NO_SIGNAL;
  assert missing.revoked_for_purpose == NoB;
  assert missing.has_index == false;
}
