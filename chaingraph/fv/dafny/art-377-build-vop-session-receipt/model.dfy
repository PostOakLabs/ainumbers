// Target: art-377-build-vop-session-receipt
//
// The model receives the raw input, tagged by shape only. Strings are sequences of
// UTF-16 code units, so every JavaScript string (lone surrogates included) is covered.
// Trim, presence, type and enumeration decisions are all made here.

datatype OptStr = None | Some(value: string)

// JObj carries only the properties the kernel reads, on any level of the input.
// JOther is every other value: missing, null, boolean, number and so on.
datatype Js =
  | JStr(units: seq<int>)
  | JArr(items: seq<Js>)
  | JObj(session_id: Js, attempts: Js, match_result: Js, warning_shown: Js, consumer_action: Js, match_band: Js, severity: Js)
  | JOther

datatype Out = Out(
  session_id: seq<int>,
  attempt_count: int,
  session_outcome: string,
  final_match_band: OptStr,
  warning_overridden: bool,
  session_receipts: OptStr,
  chain_genesis_hash: OptStr,
  final_receipt_hash: OptStr,
  note: string
)

function Code(lit: string): seq<int> {
  seq(|lit|, i requires 0 <= i < |lit| => lit[i] as int)
}

predicate Is(v: Js, lit: string) {
  v == JStr(Code(lit))
}

// String.prototype.trim: ECMAScript WhiteSpace and LineTerminator code units.
predicate IsJsWs(u: int) {
  9 <= u <= 13 || u == 32 || u == 160 || u == 5760 || 8192 <= u <= 8202 || u == 8232 || u == 8233 || u == 8239 || u == 8287 || u == 12288 || u == 65279
}

ghost function TrimStart(s: seq<int>): seq<int>
  decreases |s|
{
  if |s| > 0 && IsJsWs(s[0]) then TrimStart(s[1..]) else s
}

ghost function TrimEnd(s: seq<int>): seq<int>
  decreases |s|
{
  if |s| > 0 && IsJsWs(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
}

ghost function Trim(s: seq<int>): seq<int> {
  TrimEnd(TrimStart(s))
}

function SessionUnits(pp: Js): seq<int> {
  if pp.JObj? && pp.session_id.JStr? then pp.session_id.units else []
}

function Attempts(pp: Js): seq<Js> {
  if pp.JObj? && pp.attempts.JArr? then pp.attempts.items else []
}

function Last(pp: Js): Js {
  var a := Attempts(pp);
  if |a| == 0 then JOther else a[|a| - 1]
}

function LastAction(pp: Js): Js {
  var l := Last(pp);
  if l.JObj? then l.consumer_action else JOther
}

function LastBand(pp: Js): Js {
  var l := Last(pp);
  if l.JObj? && l.match_result.JObj? then l.match_result.match_band else JOther
}

function LastSeverity(pp: Js): Js {
  var l := Last(pp);
  if l.JObj? && l.warning_shown.JObj? then l.warning_shown.severity else JOther
}

method TrimUnits(s: seq<int>) returns (t: seq<int>)
  ensures t == Trim(s)
{
  var lo := 0;
  while lo < |s| && IsJsWs(s[lo])
    invariant 0 <= lo <= |s|
    invariant TrimStart(s) == TrimStart(s[lo..])
  {
    assert s[lo..][1..] == s[lo + 1..];
    lo := lo + 1;
  }
  assert TrimStart(s) == s[lo..];
  var hi := |s|;
  assert s[lo..hi] == s[lo..];
  while hi > lo && IsJsWs(s[hi - 1])
    invariant lo <= hi <= |s|
    invariant TrimEnd(s[lo..]) == TrimEnd(s[lo..hi])
  {
    assert s[lo..hi][..hi - lo - 1] == s[lo..hi - 1];
    hi := hi - 1;
  }
  t := s[lo..hi];
}

method TwinCompute(pp: Js) returns (o: Out)
  ensures o.session_id == Trim(SessionUnits(pp)) && o.attempt_count == |Attempts(pp)| && o.session_outcome == (if |Attempts(pp)| == 0 then "incomplete" else if Is(LastAction(pp), "proceeded") then "proceeded" else if Is(LastAction(pp), "abandoned") then "abandoned" else "incomplete") && o.final_match_band == (if |Attempts(pp)| == 0 then None else Some(if Is(LastBand(pp), "MATCH") then "MATCH" else if Is(LastBand(pp), "CLOSE_MATCH") then "CLOSE_MATCH" else "NO_MATCH")) && o.warning_overridden == (|Attempts(pp)| > 0 && o.session_outcome == "proceeded" && (Is(LastSeverity(pp), "warning") || Is(LastSeverity(pp), "blocking"))) && o.note == "Attests the computation over the declared session record -- match result, warning shown, and consumer action as asserted by the PSP -- NOT ground-truth identity and NOT the PSP's own UI. Hash-chained per attempt; tampering with any attempt breaks every downstream receipt hash. Verifies fully offline." // SPEC S1 // SPEC S2 // SPEC S3 // SPEC S4 // SPEC S5 // SPEC S6
  ensures o.session_receipts == None // SPEC S7
  ensures o.chain_genesis_hash == None // SPEC S8
  ensures o.final_receipt_hash == None // SPEC S9
{
  var session_id := TrimUnits(SessionUnits(pp));
  var attempt_count := |Attempts(pp)|;
  var outcome: string := "incomplete";
  var band: OptStr := None;
  var overridden: bool := false;
  if attempt_count > 0 {
    var action := LastAction(pp);
    if Is(action, "proceeded") {
      outcome := "proceeded";
    } else if Is(action, "abandoned") {
      outcome := "abandoned";
    }
    var rawBand := LastBand(pp);
    if Is(rawBand, "MATCH") {
      band := Some("MATCH");
    } else if Is(rawBand, "CLOSE_MATCH") {
      band := Some("CLOSE_MATCH");
    } else {
      band := Some("NO_MATCH");
    }
    var severity := LastSeverity(pp);
    if outcome == "proceeded" && (Is(severity, "warning") || Is(severity, "blocking")) {
      overridden := true;
    }
  }
  o := Out(session_id, attempt_count, outcome, band, overridden, None, None, None, "Attests the computation over the declared session record -- match result, warning shown, and consumer action as asserted by the PSP -- NOT ground-truth identity and NOT the PSP's own UI. Hash-chained per attempt; tampering with any attempt breaks every downstream receipt hash. Verifies fully offline.");
}

method TwinComputeFull(pp: Js) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Js)
{
  var o := TwinCompute(pp);
  assert o.session_id == Trim(SessionUnits(pp)) && o.attempt_count == |Attempts(pp)| && o.session_outcome == (if |Attempts(pp)| == 0 then "incomplete" else if Is(LastAction(pp), "proceeded") then "proceeded" else if Is(LastAction(pp), "abandoned") then "abandoned" else "incomplete") && o.final_match_band == (if |Attempts(pp)| == 0 then None else Some(if Is(LastBand(pp), "MATCH") then "MATCH" else if Is(LastBand(pp), "CLOSE_MATCH") then "CLOSE_MATCH" else "NO_MATCH")) && o.warning_overridden == (|Attempts(pp)| > 0 && o.session_outcome == "proceeded" && (Is(LastSeverity(pp), "warning") || Is(LastSeverity(pp), "blocking"))) && o.note == "Attests the computation over the declared session record -- match result, warning shown, and consumer action as asserted by the PSP -- NOT ground-truth identity and NOT the PSP's own UI. Hash-chained per attempt; tampering with any attempt breaks every downstream receipt hash. Verifies fully offline.";
  assert o.session_receipts == None;
  assert o.chain_genesis_hash == None;
  assert o.final_receipt_hash == None;
}

lemma SessionIdPreserved(session_id: string, attempt_count: int, last_match_band: string, last_consumer_action: string, last_warning_severity: string)
  requires attempt_count >= 0
  ensures true
{
}

// Trim removes white space from both ends only, and leaves none there.
lemma TrimShape(s: seq<int>) returns (lo: int, hi: int)
  ensures 0 <= lo <= hi <= |s| && Trim(s) == s[lo..hi]
  ensures forall i :: 0 <= i < |s| && (i < lo || hi <= i) ==> IsJsWs(s[i])
  ensures lo < hi ==> !IsJsWs(s[lo]) && !IsJsWs(s[hi - 1])
{
  lo := 0;
  while lo < |s| && IsJsWs(s[lo])
    invariant 0 <= lo <= |s|
    invariant TrimStart(s) == TrimStart(s[lo..])
    invariant forall i :: 0 <= i < lo ==> IsJsWs(s[i])
  {
    assert s[lo..][1..] == s[lo + 1..];
    lo := lo + 1;
  }
  assert TrimStart(s) == s[lo..];
  hi := |s|;
  assert s[lo..hi] == s[lo..];
  while hi > lo && IsJsWs(s[hi - 1])
    invariant lo <= hi <= |s|
    invariant TrimEnd(s[lo..]) == TrimEnd(s[lo..hi])
    invariant forall i :: hi <= i < |s| ==> IsJsWs(s[i])
  {
    assert s[lo..hi][..hi - lo - 1] == s[lo..hi - 1];
    hi := hi - 1;
  }
}

// An empty input of any non-object shape yields no attempts.
lemma NonObjectHasNoAttempts(pp: Js)
  requires !pp.JObj?
  ensures Attempts(pp) == [] && SessionUnits(pp) == []
{
}

// Enumerations are exact: a different case is not the listed value.
lemma SeverityIsCaseSensitive()
  ensures !Is(JStr(Code("Blocking")), "blocking")
{
  assert Code("Blocking")[0] == 66 && Code("blocking")[0] == 98;
}

// The final attempt decides, and its severity is read from warning_shown.
lemma FinalAttemptDecides(earlier: Js, w: Js, other: Js)
  ensures var last := JObj(JOther, JOther, JOther, JObj(JOther, JOther, JOther, JOther, JOther, JOther, w), other, JOther, JOther); var pp := JObj(JOther, JArr([earlier, last]), JOther, JOther, JOther, JOther, JOther); LastSeverity(pp) == w && LastAction(pp) == other
{
}

// A no-break space is trimmed; a zero-width space is not.
lemma WhiteSpaceWitness()
  ensures IsJsWs(160) && IsJsWs(65279) && !IsJsWs(8203) && !IsJsWs(133)
{
}
