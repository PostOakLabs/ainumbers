// Target: art-462-je-ruleset-screen
// Dafny model. Model of compute(pp)'s decisions over exact ints, bools
// and seq<char>. NO float types anywhere.
// The driver resolves calendar arithmetic, rule predicates and severity text,
// then passes one five-boolean trip row per screened entry.
// Dafny decides the flagged subset, the per-rule counters, the per-entry
// highest severity rank and the verbatim policy echoes.

datatype OptStr = NoStr | Str(s: seq<char>)

function max2(a: int, b: int): int
{
  if a > b then a else b
}

function anyTrip(t: seq<bool>): bool
  requires |t| == 5
{
  t[0] || t[1] || t[2] || t[3] || t[4]
}

function maxRank(t: seq<bool>, ranks: seq<int>): int
  requires |t| == 5 && |ranks| == 5
{
  max2(max2(max2(max2(if t[0] then ranks[0] else 0, if t[1] then ranks[1] else 0),
                   if t[2] then ranks[2] else 0),
               if t[3] then ranks[3] else 0),
       if t[4] then ranks[4] else 0)
}

function tripCount(trips: seq<seq<bool>>, rule: int): int
  requires 0 <= rule < 5
  requires forall i :: 0 <= i < |trips| ==> |trips[i]| == 5
  decreases |trips|
{
  if |trips| == 0 then 0 else (if trips[0][rule] then 1 else 0) + tripCount(trips[1..], rule)
}

function flaggedIds(ids: seq<seq<char>>, trips: seq<seq<bool>>): seq<seq<char>>
  requires |ids| == |trips|
  requires forall i :: 0 <= i < |trips| ==> |trips[i]| == 5
  decreases |ids|
{
  if |ids| == 0 then [] else (if anyTrip(trips[0]) then [ids[0]] else []) + flaggedIds(ids[1..], trips[1..])
}

function ranksFor(trips: seq<seq<bool>>, ranks: seq<int>): seq<int>
  requires |ranks| == 5
  requires forall i :: 0 <= i < |trips| ==> |trips[i]| == 5
  decreases |trips|
{
  if |trips| == 0 then [] else (if anyTrip(trips[0]) then [maxRank(trips[0], ranks)] else []) + ranksFor(trips[1..], ranks)
}

datatype Out = Out(
  total_entries: int,
  flagged_count: int,
  trip_counts: seq<int>,
  flagged_ids: seq<seq<char>>,
  sev_ranks: seq<int>,
  version: seq<char>,
  hash: OptStr,
  active_rules: seq<seq<char>>,
  missing_inputs: seq<seq<char>>,
  weekend_days: seq<int>,
  holiday_dates: seq<seq<char>>,
  round_increment: int,
  suspense_accounts: seq<seq<char>>,
  post_close: OptStr,
  pairs_count: int
)

lemma ScreenHelpers()
  ensures max2(0, 3) == 3
  ensures max2(2, 1) == 2
  ensures anyTrip([false, false, false, false, false]) == false
  ensures anyTrip([false, false, false, true, false]) == true
  ensures maxRank([false, true, false, false, false], [0, 1, 2, 2, 1]) == 1
  ensures tripCount([], 0) == 0
{
}

lemma AnyTripCount(t: seq<bool>)
  requires |t| == 5
  ensures anyTrip(t) ==> ((if t[0] then 1 else 0) + (if t[1] then 1 else 0) +
                          (if t[2] then 1 else 0) + (if t[3] then 1 else 0) +
                          (if t[4] then 1 else 0)) >= 1
{
  if t[0] {
  } else if t[1] {
  } else if t[2] {
  } else if t[3] {
  } else if t[4] {
  }
}

lemma FlaggedIdsLen(ids: seq<seq<char>>, trips: seq<seq<bool>>)
  requires |ids| == |trips|
  requires forall i :: 0 <= i < |trips| ==> |trips[i]| == 5
  ensures |flaggedIds(ids, trips)| <= |ids|
  decreases |ids|
{
  if |ids| > 0 {
    FlaggedIdsLen(ids[1..], trips[1..]);
  }
}

lemma TripSumGeFlagged(trips: seq<seq<bool>>, ids: seq<seq<char>>)
  requires |ids| == |trips|
  requires forall i :: 0 <= i < |trips| ==> |trips[i]| == 5
  ensures tripCount(trips, 0) + tripCount(trips, 1) + tripCount(trips, 2) + tripCount(trips, 3) + tripCount(trips, 4) >= |flaggedIds(ids, trips)|
  decreases |trips|
{
  if |trips| > 0 {
    AnyTripCount(trips[0]);
    TripSumGeFlagged(trips[1..], ids[1..]);
  }
}

method TwinCompute(
  entry_ids: seq<seq<char>>, trips: seq<seq<bool>>, ranks: seq<int>,
  ruleset_version: seq<char>, hash_present: bool, hash_in: seq<char>,
  active_rules: seq<seq<char>>, missing_inputs: seq<seq<char>>,
  weekend_days: seq<int>, holiday_dates: seq<seq<char>>,
  round_increment: int, suspense_accounts: seq<seq<char>>,
  close_present: bool, close_in: seq<char>, pairs_count: int
) returns (o: Out)
  requires |entry_ids| == |trips|
  requires forall i :: 0 <= i < |trips| ==> |trips[i]| == 5
  requires |ranks| == 5
  requires round_increment >= 0 && pairs_count >= 0
  // SPEC S1
  ensures o.total_entries == |entry_ids|
  // SPEC S2
  ensures o.flagged_count == |o.flagged_ids|
  // SPEC S3
  ensures o.trip_counts == [tripCount(trips, 0), tripCount(trips, 1), tripCount(trips, 2), tripCount(trips, 3), tripCount(trips, 4)]
  // SPEC S4
  ensures o.flagged_ids == flaggedIds(entry_ids, trips)
  // SPEC S5
  ensures o.sev_ranks == ranksFor(trips, ranks)
  // SPEC S6
  ensures o.version == ruleset_version
  // SPEC S7
  ensures o.hash == (if hash_present then Str(hash_in) else NoStr)
  // SPEC S8
  ensures o.active_rules == active_rules
  // SPEC S9
  ensures o.missing_inputs == missing_inputs
  // SPEC S10
  ensures o.weekend_days == weekend_days
  // SPEC S11
  ensures o.holiday_dates == holiday_dates
  // SPEC S12
  ensures o.round_increment == round_increment
  // SPEC S13
  ensures o.suspense_accounts == suspense_accounts
  // SPEC S14
  ensures o.post_close == (if close_present then Str(close_in) else NoStr)
  // SPEC S15
  ensures o.pairs_count == pairs_count
  // CANDIDATE S16
  ensures o.flagged_count <= o.total_entries
  // CANDIDATE S17
  ensures o.trip_counts[0] + o.trip_counts[1] + o.trip_counts[2] + o.trip_counts[3] + o.trip_counts[4] >= o.flagged_count
{
  var ids := flaggedIds(entry_ids, trips);
  var rks := ranksFor(trips, ranks);
  var cnts := [tripCount(trips, 0), tripCount(trips, 1), tripCount(trips, 2), tripCount(trips, 3), tripCount(trips, 4)];
  ScreenHelpers();
  FlaggedIdsLen(entry_ids, trips);
  TripSumGeFlagged(trips, entry_ids);
  o := Out(|entry_ids|, |ids|, cnts, ids, rks, ruleset_version,
           if hash_present then Str(hash_in) else NoStr,
           active_rules, missing_inputs, weekend_days, holiday_dates,
           round_increment, suspense_accounts,
           if close_present then Str(close_in) else NoStr, pairs_count);
}

method AssertSpec(
  entry_ids: seq<seq<char>>, trips: seq<seq<bool>>, ranks: seq<int>,
  ruleset_version: seq<char>, hash_present: bool, hash_in: seq<char>,
  active_rules: seq<seq<char>>, missing_inputs: seq<seq<char>>,
  weekend_days: seq<int>, holiday_dates: seq<seq<char>>,
  round_increment: int, suspense_accounts: seq<seq<char>>,
  close_present: bool, close_in: seq<char>, pairs_count: int
)
  requires |entry_ids| == |trips|
  requires forall i :: 0 <= i < |trips| ==> |trips[i]| == 5
  requires |ranks| == 5
  requires round_increment >= 0 && pairs_count >= 0
{
  var o := TwinCompute(entry_ids, trips, ranks, ruleset_version, hash_present, hash_in,
                       active_rules, missing_inputs, weekend_days, holiday_dates,
                       round_increment, suspense_accounts, close_present, close_in, pairs_count);
  assert o.total_entries == |entry_ids|;
  assert o.flagged_count == |o.flagged_ids|;
  assert o.trip_counts == [tripCount(trips, 0), tripCount(trips, 1), tripCount(trips, 2), tripCount(trips, 3), tripCount(trips, 4)];
  assert o.flagged_ids == flaggedIds(entry_ids, trips);
  assert o.sev_ranks == ranksFor(trips, ranks);
  assert o.version == ruleset_version;
  assert o.hash == (if hash_present then Str(hash_in) else NoStr);
  assert o.active_rules == active_rules;
  assert o.missing_inputs == missing_inputs;
  assert o.weekend_days == weekend_days;
  assert o.holiday_dates == holiday_dates;
  assert o.round_increment == round_increment;
  assert o.suspense_accounts == suspense_accounts;
  assert o.post_close == (if close_present then Str(close_in) else NoStr);
  assert o.pairs_count == pairs_count;
  assert o.flagged_count <= o.total_entries;
  assert o.trip_counts[0] + o.trip_counts[1] + o.trip_counts[2] + o.trip_counts[3] + o.trip_counts[4] >= o.flagged_count;
}
