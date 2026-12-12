// Target: art-352-etr-control-evidence-checker
// Dafny model. Model of compute(pp)'s decision layer over exact ints.
// NO float types anywhere. Strings are seq<char>, nullable ints are OptInt,
// counters and epochs are ints. The driver resolves safeStr, the sha256 regex,
// event partitioning and the epoch/event_id sort, then passes sorted valid
// events and counts. Dafny decides the chain walk and all four element results.

datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptInt = NoInt | SomeInt(v: int)

datatype Event = Event(
  event_id: seq<char>,
  from_holder: seq<char>,
  to_holder: seq<char>,
  epoch: int
)

datatype Overlap = Overlap(
  event_id: seq<char>,
  from_holder: seq<char>,
  to_holder: seq<char>,
  epoch: int,
  code: seq<char>
)

datatype Interval = Interval(
  holder: seq<char>,
  start_epoch: OptInt,
  end_epoch: OptInt
)

datatype ChainState = ChainState(
  current: seq<char>,
  active_start: OptInt,
  held: seq<seq<char>>,
  links: int,
  overlaps: seq<Overlap>,
  intervals: seq<Interval>
)

datatype Out = Out(
  document_digest: OptStr,
  platform_identity: OptStr,
  overall: seq<char>,
  integrity_result: seq<char>,
  singularity_result: seq<char>,
  chain_result: seq<char>,
  exclusive_result: seq<char>,
  overlaps: seq<Overlap>,
  total_events: int,
  malformed_count: int,
  valid_chain_events: int,
  overlap_count: int,
  final_holder: seq<char>,
  final_interval_open: bool,
  intervals: seq<Interval>
)

function member(xs: seq<seq<char>>, x: seq<char>): bool
  decreases |xs|
{
  if |xs| == 0 then false else xs[0] == x || member(xs[1..], x)
}

function addHeld(xs: seq<seq<char>>, x: seq<char>): seq<seq<char>>
{
  if member(xs, x) then xs else [x] + xs
}

function initChain(orig_holder: seq<char>): ChainState
{
  ChainState(orig_holder, NoInt, if orig_holder == "" then [] else [orig_holder], 0, [], [])
}

function walk(evs: seq<Event>, st: ChainState): ChainState
  decreases |evs|
{
  if |evs| == 0 then st
  else if evs[0].from_holder == st.current && st.current != "" then
    walk(evs[1..], ChainState(
      evs[0].to_holder,
      SomeInt(evs[0].epoch),
      addHeld(st.held, evs[0].to_holder),
      st.links + 1,
      st.overlaps,
      st.intervals + [Interval(st.current, st.active_start, SomeInt(evs[0].epoch))]
    ))
  else if member(st.held, evs[0].from_holder) then
    walk(evs[1..], ChainState(st.current, st.active_start, st.held, st.links,
      st.overlaps + [Overlap(evs[0].event_id, evs[0].from_holder, evs[0].to_holder,
                             evs[0].epoch, "OVERLAPPING_CONTROL_CLAIM")],
      st.intervals))
  else
    walk(evs[1..], ChainState(st.current, st.active_start, st.held, st.links,
      st.overlaps + [Overlap(evs[0].event_id, evs[0].from_holder, evs[0].to_holder,
                             evs[0].epoch, "UNKNOWN_PARTY_TRANSFER")],
      st.intervals))
}

function walked(evs: seq<Event>, orig_holder: seq<char>): ChainState
{
  walk(evs, initChain(orig_holder))
}

function finalIntervals(st: ChainState): seq<Interval>
{
  st.intervals + [Interval(st.current, st.active_start, NoInt)]
}

function singularityResult(has_platform: bool, assertion: bool): seq<char>
{
  if has_platform && assertion then "pass"
  else if has_platform || assertion then "partial"
  else "fail"
}

function chainResult(has_orig: bool, malformed_count: int, overlap_count: int): seq<char>
{
  if has_orig && malformed_count == 0 && overlap_count == 0 then "pass" else "fail"
}

function exclusiveResult(malformed_count: int, overlap_count: int): seq<char>
{
  if malformed_count == 0 && overlap_count == 0 then "pass" else "fail"
}

function overallVerdict(digest_ok: bool, singularity_ok: bool, chain_cont: bool, no_overlap: bool): seq<char>
{
  if digest_ok && singularity_ok && chain_cont && no_overlap then "reliable_evidence"
  else "insufficient_evidence"
}

lemma ChainFacts()
  ensures walked([], "A").current == "A"
  ensures walked([], "A").links == 0
  ensures |walked([], "A").overlaps| == 0
  ensures walked([Event("e1", "A", "B", 1000)], "A").links == 1
  ensures walked([Event("e1", "A", "B", 1000)], "A").current == "B"
  ensures |walked([Event("e1", "X", "B", 1000)], "A").overlaps| == 1
  ensures walked([Event("e1", "X", "B", 1000)], "A").overlaps[0].code == "UNKNOWN_PARTY_TRANSFER"
  ensures walked([Event("e1", "A", "B", 1000), Event("e2", "A", "C", 2000)], "A").overlaps[0].code == "OVERLAPPING_CONTROL_CLAIM"
  ensures overallVerdict(true, true, true, true) == "reliable_evidence"
  ensures overallVerdict(true, true, false, false) == "insufficient_evidence"
  ensures singularityResult(true, true) == "pass"
  ensures singularityResult(true, false) == "partial"
  ensures singularityResult(false, false) == "fail"
{
}

lemma WalkLinkBound(evs: seq<Event>, st: ChainState)
  ensures walk(evs, st).links <= st.links + |evs|
  decreases |evs|
{
  if |evs| > 0 {
    if evs[0].from_holder == st.current && st.current != "" {
      var st2 := ChainState(evs[0].to_holder, SomeInt(evs[0].epoch),
        addHeld(st.held, evs[0].to_holder), st.links + 1, st.overlaps, st.intervals);
      WalkLinkBound(evs[1..], st2);
    } else {
      WalkLinkBound(evs[1..], st);
    }
  }
}

method TwinCompute(
  digest_ok: bool,
  has_platform: bool,
  assertion: bool,
  orig_holder: seq<char>,
  evs: seq<Event>,
  malformed_count: int,
  total_events: int,
  digest_echo: OptStr,
  platform_echo: OptStr
) returns (o: Out)
  requires malformed_count >= 0 && total_events >= 0
  // SPEC S1
  ensures o.integrity_result == (if digest_ok then "pass" else "fail")
  // SPEC S2
  ensures o.singularity_result == (if has_platform && assertion then "pass" else if has_platform || assertion then "partial" else "fail")
  // SPEC S3
  ensures o.chain_result == (if |orig_holder| > 0 && malformed_count == 0 && |o.overlaps| == 0 then "pass" else "fail")
  // SPEC S4
  ensures o.exclusive_result == (if malformed_count == 0 && |o.overlaps| == 0 then "pass" else "fail")
  // SPEC S5
  ensures o.overall == overallVerdict(digest_ok, has_platform && assertion,
    |orig_holder| > 0 && malformed_count == 0 && |o.overlaps| == 0,
    malformed_count == 0 && |o.overlaps| == 0)
  // SPEC S6
  ensures o.overlaps == walked(evs, orig_holder).overlaps
  // SPEC S7
  ensures o.valid_chain_events == walked(evs, orig_holder).links
  // SPEC S8
  ensures o.final_holder == walked(evs, orig_holder).current
  // SPEC S9
  ensures o.intervals == finalIntervals(walked(evs, orig_holder))
  // SPEC S10
  ensures o.total_events == total_events
  // SPEC S11
  ensures o.malformed_count == malformed_count
  // SPEC S12
  ensures o.overlap_count == |o.overlaps|
  // SPEC S13
  ensures o.final_interval_open == true
  // SPEC S14
  ensures o.document_digest == digest_echo
  // SPEC S15
  ensures o.platform_identity == platform_echo
  // CANDIDATE S16
  ensures o.valid_chain_events <= |evs|
{
  var st := walked(evs, orig_holder);
  var chainOk: bool := |orig_holder| > 0 && malformed_count == 0 && |st.overlaps| == 0;
  var exclusiveOk: bool := malformed_count == 0 && |st.overlaps| == 0;
  WalkLinkBound(evs, initChain(orig_holder));
  o := Out(digest_echo, platform_echo,
           overallVerdict(digest_ok, has_platform && assertion, chainOk, exclusiveOk),
           if digest_ok then "pass" else "fail",
           singularityResult(has_platform, assertion),
           if chainOk then "pass" else "fail",
           if exclusiveOk then "pass" else "fail",
           st.overlaps, total_events, malformed_count, st.links, |st.overlaps|,
           st.current, true, finalIntervals(st));
}

method AssertSpec(
  digest_ok: bool,
  has_platform: bool,
  assertion: bool,
  orig_holder: seq<char>,
  evs: seq<Event>,
  malformed_count: int,
  total_events: int,
  digest_echo: OptStr,
  platform_echo: OptStr
)
  requires malformed_count >= 0 && total_events >= 0
{
  var o := TwinCompute(digest_ok, has_platform, assertion, orig_holder, evs,
                       malformed_count, total_events, digest_echo, platform_echo);
  assert o.integrity_result == (if digest_ok then "pass" else "fail");
  assert o.singularity_result == (if has_platform && assertion then "pass" else if has_platform || assertion then "partial" else "fail");
  assert o.chain_result == (if |orig_holder| > 0 && malformed_count == 0 && |o.overlaps| == 0 then "pass" else "fail");
  assert o.exclusive_result == (if malformed_count == 0 && |o.overlaps| == 0 then "pass" else "fail");
  assert o.overall == overallVerdict(digest_ok, has_platform && assertion,
    |orig_holder| > 0 && malformed_count == 0 && |o.overlaps| == 0,
    malformed_count == 0 && |o.overlaps| == 0);
  assert o.overlaps == walked(evs, orig_holder).overlaps;
  assert o.valid_chain_events == walked(evs, orig_holder).links;
  assert o.final_holder == walked(evs, orig_holder).current;
  assert o.intervals == finalIntervals(walked(evs, orig_holder));
  assert o.total_events == total_events;
  assert o.malformed_count == malformed_count;
  assert o.overlap_count == |o.overlaps|;
  assert o.final_interval_open == true;
  assert o.document_digest == digest_echo;
  assert o.platform_identity == platform_echo;
  assert o.valid_chain_events <= |evs|;
  ChainFacts();
}
