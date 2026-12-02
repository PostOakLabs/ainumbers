// Target: art-413-screen-sanctions-private
// Dafny model. Model of compute(pp) over exact bool, int and seq<char>.
// NO float types anywhere.
// compute(pp) on committed policy_parameters returns a fixed echo shape. The
// real screening math (screenPartiesPrivate) runs inside buildArtifact on a
// PRIVATE witness and is not recomputable from policy_parameters (SPEC 18.3).
// list_version_in is POST-DEFAULT: the driver applies p.list_version ?? DEFAULT.
// No numeric computed field exists, so no real/rational helper applies.

const DEFAULT_LIST_VERSION: seq<char> := "OFAC-SDN-TEST-2026-07"

datatype OptBool = NoBool | YesBool(b: bool)

datatype Out = Out(
  screened: bool,
  hit_count: int,
  clean: OptBool,
  total_checked: int,
  list_version: seq<char>
)

lemma EchoShapeHasNoVerdict()
  ensures NoBool != YesBool(true)
  ensures NoBool != YesBool(false)
{
}

lemma DefaultVersionIsPinned()
  ensures DEFAULT_LIST_VERSION == "OFAC-SDN-TEST-2026-07"
{
}

method TwinCompute(list_version_in: seq<char>) returns (o: Out)
  // SPEC S1
  ensures o.screened == false
  // SPEC S2
  ensures o.hit_count == 0
  // SPEC S3
  ensures o.clean == NoBool
  // SPEC S4
  ensures o.total_checked == 0
  // SPEC S5
  ensures o.list_version == list_version_in
{
  var screen: bool := false;
  var hits: int := 0;
  var cl: OptBool := NoBool;
  var total: int := 0;
  o := Out(screen, hits, cl, total, list_version_in);
  EchoShapeHasNoVerdict();
  DefaultVersionIsPinned();
}

method AssertSpec(list_version_in: seq<char>)
{
  var o := TwinCompute(list_version_in);
  assert o.screened == false;
  assert o.hit_count == 0;
  assert o.clean == NoBool;
  assert o.total_checked == 0;
  assert o.list_version == list_version_in;
  EchoShapeHasNoVerdict();
  DefaultVersionIsPinned();
  assert NoBool != YesBool(true);
  assert NoBool != YesBool(false);
  assert DEFAULT_LIST_VERSION == "OFAC-SDN-TEST-2026-07";
}
