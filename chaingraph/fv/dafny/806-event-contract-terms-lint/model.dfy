// Dafny model of compute() for 806-event-contract-terms-lint.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Numbers are exact reals: each input number is a double and the driver passes its exact value.
// The kernel only compares and tests numbers for being whole and non-negative, which is exact in doubles.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype Finding = Finding(k: nat, item: seq<int>, status: seq<int>, rule_key: seq<int>, basis: seq<int>)
datatype Out =
  | Refused(reason: seq<int>, field: seq<int>, rverdict: seq<int>, rissues: seq<seq<int>>)
  | Ok(profile_id: seq<int>, venue: seq<int>, as_of: seq<int>, lab: seq<int>, findings: seq<Finding>, evaluated: int, verdict: seq<int>, issues: seq<seq<int>>)

function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else LookupPairs(ps[1..], key)
}
// A member of a value that is read as an object; any other value has no members (pp || {} and pp.policy when not a plain object).
function Get(x: Opt, key: seq<int>): Opt { if x.Some? && x.v.JObj? then LookupPairs(x.v.o, key) else None }

const KALSHI: seq<int> := U("kalshi_rulebook_v1_29")
const GENERIC: seq<int> := U("generic")
const KALSHI_VENUE: seq<int> := U("Kalshi (KalshiEX LLC, DCM)")
const NEUTRAL_VENUE: seq<int> := U("venue-neutral")

predicate IsDigit(c: int) { 48 <= c <= 57 }
// /^\d{4}-\d{2}-\d{2}$/
predicate AsOf(s: seq<int>) {
  |s| == 10 && IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) && s[4] == 45 && IsDigit(s[5]) && IsDigit(s[6]) && s[7] == 45 && IsDigit(s[8]) && IsDigit(s[9])
}
predicate LabelChar(c: int) { (65 <= c <= 90) || (97 <= c <= 122) || IsDigit(c) || c == 32 || c == 95 || c == 46 || c == 45 }
// /^[A-Za-z0-9 _.-]{1,64}$/
predicate LabelOk(s: seq<int>) { 1 <= |s| <= 64 && forall i :: 0 <= i < |s| ==> LabelChar(s[i]) }
predicate HexCI(c: int) { IsDigit(c) || (97 <= c <= 102) || (65 <= c <= 70) }
predicate HasSchemeSep(s: seq<int>) decreases |s| { |s| >= 3 && (s[..3] == [58, 47, 47] || HasSchemeSep(s[1..])) }
predicate StartsWww(s: seq<int>) { |s| >= 4 && (s[0] == 119 || s[0] == 87) && (s[1] == 119 || s[1] == 87) && (s[2] == 119 || s[2] == 87) && s[3] == 46 }
predicate AllHex(s: seq<int>) { forall i :: 0 <= i < |s| ==> HexCI(s[i]) }
// looksIdentifierLike: not text, or holds "://" or "@", or starts with "www." in any case, or is 16 or more hex digits.
predicate IdentLike(x: Opt) { !(x.Some? && x.v.JStr?) || HasSchemeSep(x.v.s) || 64 in x.v.s || StartsWww(x.v.s) || (|x.v.s| >= 16 && AllHex(x.v.s)) }

datatype Dom = DBool | DEnum(vals: seq<seq<int>>) | DNat
const FALLBACKS: seq<seq<int>> := [U("none"), U("last_price"), U("void"), U("refund")]
const REVISIONS: seq<seq<int>> := [U("none"), U("allowed_within_window")]
const SOURCE_KINDS: seq<seq<int>> := [U("government_statistic"), U("official_body"), U("exchange_price"), U("media_consensus"), U("venue_determination"), U("other")]
const REVISION_RULES: seq<seq<int>> := [U("first_release"), U("final_release"), U("as_of_expiration")]
const EXPIRATION_VALUE_RULES: seq<seq<int>> := [U("point"), U("average"), U("max"), U("min"), U("threshold_cross")]
const EARLY_CLOSE_RULES: seq<seq<int>> := [U("none"), U("on_event"), U("venue_discretion")]

// The declared terms, in the kernel's order of checks, with their domains.
const TERM_NAMES: seq<seq<int>> := [U("carveout_clause"), U("unresolvable_fallback"), U("revision_after_settlement"), U("source_agency_kind"),
  U("fallback_sources_count"), U("revision_rule"), U("expiration_value_rule"), U("discretion_clause"), U("outcome_review_available"),
  U("dispute_window_hours"), U("settlement_delay_hours_max"), U("early_close_rule"), U("outcomes_exhaustive"), U("outcomes_exclusive")]
const TERM_DOMS: seq<Dom> := [DBool, DEnum(FALLBACKS), DEnum(REVISIONS), DEnum(SOURCE_KINDS), DNat, DEnum(REVISION_RULES), DEnum(EXPIRATION_VALUE_RULES),
  DBool, DBool, DNat, DNat, DEnum(EARLY_CLOSE_RULES), DBool, DBool]

predicate IsNat(x: Opt) { x.Some? && x.v.JNum? && x.v.r >= 0.0 && x.v.r == x.v.r.Floor as real }
predicate InDom(x: Opt, d: Dom) {
  match d
  case DBool => x.Some? && x.v.JBool?
  case DEnum(vals) => x.Some? && x.v.JStr? && x.v.s in vals
  case DNat => IsNat(x)
}
// Index of the first term outside its domain, from k on; 14 when all are in their domains.
function FirstBadTerm(t: Opt, k: nat): nat requires k <= 14 decreases 14 - k {
  if k == 14 then 14 else if !InDom(Get(t, TERM_NAMES[k]), TERM_DOMS[k]) then k else FirstBadTerm(t, k + 1)
}

// Policy items: the seven FAIL-class ones, then the three thresholds, then the intrinsic check.
const ITEMS: seq<seq<int>> := [U("forbid_carveout_clause"), U("require_unresolvable_fallback"), U("forbid_revision_after_settlement"),
  U("forbid_discretion_clause"), U("require_outcome_review"), U("require_exhaustive_exclusive"), U("allowed_source_kinds"),
  U("min_fallback_sources"), U("max_dispute_window_hours"), U("max_settlement_delay_hours"), U("release_visibility_after_discretionary_close")]
const FAIL_ITEMS: seq<seq<int>> := ITEMS[..7]
// The keys a policy may hold.
const POLICY_KEYS: seq<seq<int>> := ITEMS[..10]

function PolicyPairs(p: Opt): seq<(seq<int>, J)> { if p.Some? && p.v.JObj? then p.v.o else [] }
// Index of the first policy key that is not a policy item; |ps| when there is none.
function FirstUnknown(ps: seq<(seq<int>, J)>, i: nat): nat requires i <= |ps| decreases |ps| - i {
  if i == |ps| then i else if ps[i].0 !in POLICY_KEYS then i else FirstUnknown(ps, i + 1)
}
predicate KindList(x: J) { x.JArr? && forall e :: e in x.a ==> e.JStr? && e.s in SOURCE_KINDS }
// Policy check k: items 0 to 5 absent or true/false, item 6 absent or a list of source kinds, items 7 to 9 absent or whole numbers >= 0.
predicate PolOk(p: Opt, k: nat) requires k < 10 {
  var x := Get(p, POLICY_KEYS[k]);
  x.None? || (if k < 6 then x.v.JBool? else if k == 6 then KindList(x.v) else IsNat(x))
}
function FirstBadPol(p: Opt, k: nat): nat requires k <= 10 decreases 10 - k {
  if k == 10 then 10 else if !PolOk(p, k) then k else FirstBadPol(p, k + 1)
}

function Num(x: Opt): real { if x.Some? && x.v.JNum? then x.v.r else 0.0 }
predicate IsTrue(x: Opt) { x == Some(JBool(true)) }
// Whether item k is evaluated.
opaque predicate Declared(k: nat, t: Opt, p: Opt) requires k < 11 {
  if k < 6 then IsTrue(Get(p, ITEMS[k]))
  else if k == 6 then Get(p, ITEMS[k]).Some? && Get(p, ITEMS[k]).v.JArr?
  else if k < 10 then Get(p, ITEMS[k]).Some?
  else Get(t, U("early_close_rule")) == Some(JStr(U("venue_discretion"))) && Get(t, U("revision_rule")) == Some(JStr(U("final_release")))
}
// Whether item k is a FINDING.
opaque predicate Hit(k: nat, t: Opt, p: Opt) requires k < 11 {
  if k == 0 then IsTrue(Get(t, U("carveout_clause")))
  else if k == 1 then Get(t, U("unresolvable_fallback")) == Some(JStr(U("none")))
  else if k == 2 then Get(t, U("revision_after_settlement")) == Some(JStr(U("allowed_within_window")))
  else if k == 3 then IsTrue(Get(t, U("discretion_clause")))
  else if k == 4 then Get(t, U("outcome_review_available")) == Some(JBool(false))
  else if k == 5 then Get(t, U("outcomes_exhaustive")) == Some(JBool(false)) || Get(t, U("outcomes_exclusive")) == Some(JBool(false))
  else if k == 6 then var a := Get(p, ITEMS[6]); var s := Get(t, U("source_agency_kind")); a.Some? && a.v.JArr? && !(s.Some? && s.v in a.v.a)
  else if k == 7 then Num(Get(t, U("fallback_sources_count"))) < Num(Get(p, ITEMS[7]))
  else if k == 8 then Num(Get(t, U("dispute_window_hours"))) > Num(Get(p, ITEMS[8]))
  else if k == 9 then Num(Get(t, U("settlement_delay_hours_max"))) > Num(Get(p, ITEMS[9]))
  else true
}
// The profile key the kernel looks up for item k, and the pinned rule_key under the Kalshi profile ([] when none is pinned).
function PinKey(k: nat): seq<int> requires k < 11 {
  [[], U("rb129_6_3_c"), U("rb129_7_2_a"), U("rb129_6_3_c"), U("rb129_7_1"), [], U("rb129_ch1_source_agency"), [], U("rb129_10_2_a"), U("rb129_7_1_b"), U("rb129_7_2_c")][k]
}
opaque function MkFinding(isK: bool, k: nat, t: Opt, p: Opt): Finding requires k < 11 {
  var key := if isK then PinKey(k) else [];
  Finding(k, ITEMS[k], if Hit(k, t, p) then U("FINDING") else U("PASS"), if key != [] then key else U("caller_policy"), if key != [] then U("profile_pinned") else U("caller_policy"))
}
// The items evaluated, from k on, in order.
function DeclKs(k: nat, t: Opt, p: Opt): seq<nat> requires k <= 11 ensures forall i :: 0 <= i < |DeclKs(k, t, p)| ==> k <= DeclKs(k, t, p)[i] < 11 decreases 11 - k {
  if k == 11 then [] else (if Declared(k, t, p) then [k] else []) + DeclKs(k + 1, t, p)
}
function Findings(isK: bool, t: Opt, p: Opt): seq<Finding> {
  var ks := DeclKs(0, t, p);
  seq(|ks|, i requires 0 <= i < |ks| => MkFinding(isK, ks[i], t, p))
}
predicate AnyFail(fs: seq<Finding>) decreases |fs| { |fs| > 0 && ((fs[0].status == U("FINDING") && fs[0].k < 7) || AnyFail(fs[1..])) }
function IssuesOf(fs: seq<Finding>): seq<seq<int>> decreases |fs| { if |fs| == 0 then [] else (if fs[0].status == U("FINDING") then [fs[0].item] else []) + IssuesOf(fs[1..]) }

function Ref(reason: seq<int>, field: seq<int>): Out { Refused(reason, field, U("REFUSED"), [reason]) }

function OkOut(prof: seq<int>, asof: seq<int>, lbl: seq<int>, t: Opt, p: Opt): Out {
  var fs := Findings(prof == KALSHI, t, p);
  var issues := IssuesOf(fs);
  Ok(prof, if prof == KALSHI then KALSHI_VENUE else NEUTRAL_VENUE, asof, lbl, fs, |fs|,
     if AnyFail(fs) then U("FAIL") else if issues != [] then U("PASS_WITH_FINDINGS") else U("PASS"), issues)
}

opaque function Compute(pp: Opt): Out {
  var prof := Get(pp, U("profile"));
  var asof := Get(pp, U("as_of"));
  var t := Get(pp, U("terms"));
  var lbl := Get(t, U("contract_label"));
  var p := Get(pp, U("policy"));
  if prof != Some(JStr(KALSHI)) && prof != Some(JStr(GENERIC)) then Ref(U("unknown_profile"), U("profile"))
  else if !(asof.Some? && asof.v.JStr? && AsOf(asof.v.s)) then Ref(U("invalid_as_of"), U("as_of"))
  else if !(t.Some? && t.v.JObj?) then Ref(U("missing_terms"), U("terms"))
  else if IdentLike(lbl) then Ref(U("identifier_like_label"), U("terms.contract_label"))
  else if !LabelOk(lbl.v.s) then Ref(U("bad_label"), U("terms.contract_label"))
  else if FirstBadTerm(t, 0) < 14 then Ref(U("invalid_field"), U("terms.") + TERM_NAMES[FirstBadTerm(t, 0)])
  else if FirstUnknown(PolicyPairs(p), 0) < |PolicyPairs(p)| then Ref(U("unknown_policy_item"), U("policy.") + PolicyPairs(p)[FirstUnknown(PolicyPairs(p), 0)].0)
  else if FirstBadPol(p, 0) < 10 then Ref(U("invalid_policy_item"), U("policy.") + POLICY_KEYS[FirstBadPol(p, 0)])
  else OkOut(prof.v.s, asof.v.s, lbl.v.s, t, p)
}

// ---- The method the twin calls, with its contract ----

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Refused? ==> o.rverdict == U("REFUSED") && o.rissues == [o.reason]
  ensures !SProf(pp) ==> o.Refused? && o.reason == U("unknown_profile") && o.field == U("profile")
  ensures SProf(pp) && !SDate(SF(pp, U("as_of"))) ==> o.Refused? && o.reason == U("invalid_as_of") && o.field == U("as_of")
  ensures SS2(pp) && !(ST(pp).Some? && ST(pp).v.JObj?) ==> o.Refused? && o.reason == U("missing_terms") && o.field == U("terms")
  ensures SS3(pp) && SIdent(SL(pp)) ==> o.Refused? && o.reason == U("identifier_like_label") && o.field == U("terms.contract_label")
  ensures SS3(pp) && !SIdent(SL(pp)) && !SLab(SL(pp)) ==> o.Refused? && o.reason == U("bad_label") && o.field == U("terms.contract_label")
  ensures forall k :: 0 <= k < 14 && SS4(pp) && !STermOk(k, ST(pp)) && (forall j :: 0 <= j < k ==> STermOk(j, ST(pp))) ==> o.Refused? && o.reason == U("invalid_field") && o.field == U("terms.") + STN(k)
  ensures forall i :: 0 <= i < |SPK(pp)| && SS5(pp) && !SKnownKey(SPK(pp)[i].0) && (forall j :: 0 <= j < i ==> SKnownKey(SPK(pp)[j].0)) ==> o.Refused? && o.reason == U("unknown_policy_item") && o.field == U("policy.") + SPK(pp)[i].0
  ensures forall q :: 0 <= q < 10 && SS6(pp) && !SPolOk(q, pp) && (forall j :: 0 <= j < q ==> SPolOk(j, pp)) ==> o.Refused? && o.reason == U("invalid_policy_item") && o.field == U("policy.") + SPN(q)
  ensures o.Ok? <==> SS6(pp) && forall q :: 0 <= q < 10 ==> SPolOk(q, pp)
  ensures o.Ok? ==> SF(pp, U("profile")) == Some(JStr(o.profile_id)) && SF(pp, U("as_of")) == Some(JStr(o.as_of)) && SL(pp) == Some(JStr(o.lab)) && o.venue == (if o.profile_id == U("kalshi_rulebook_v1_29") then U("Kalshi (KalshiEX LLC, DCM)") else U("venue-neutral"))
  ensures o.Ok? ==> o.evaluated == |o.findings| && |o.issues| <= o.evaluated
  ensures o.Ok? ==> o.issues == SFound(o.findings)
  ensures o.Ok? ==> (forall i, j :: 0 <= i < j < |o.findings| ==> o.findings[i].k < o.findings[j].k) && (forall k :: 0 <= k < 11 ==> (SDecl(k, pp) <==> exists i :: 0 <= i < |o.findings| && o.findings[i].k == k))
  ensures o.Ok? ==> forall f :: f in o.findings ==> 0 <= f.k < 11 && f.item == SName(f.k) && (f.status == U("FINDING") <==> SHitK(f.k, pp)) && f.status in [U("FINDING"), U("PASS")]
  ensures o.Ok? ==> forall f :: f in o.findings ==> if o.profile_id == U("kalshi_rulebook_v1_29") && SPinK(f.k) != [] then f.rule_key == SPinK(f.k) && f.basis == U("profile_pinned") else f.rule_key == U("caller_policy") && f.basis == U("caller_policy")
  ensures o.Ok? ==> (o.verdict == U("FAIL") <==> exists f :: f in o.findings && f.status == U("FINDING") && f.k < 7) && (o.verdict == U("PASS") <==> o.issues == []) && o.verdict in [U("FAIL"), U("PASS_WITH_FINDINGS"), U("PASS")]
{
  HRefused(pp); HTerms(pp); HKeys(pp); HPolicy(pp); HOk(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.Refused? ==> o.rverdict == U("REFUSED") && o.rissues == [o.reason];
  assert !SProf(pp) ==> o.Refused? && o.reason == U("unknown_profile") && o.field == U("profile");
  assert SProf(pp) && !SDate(SF(pp, U("as_of"))) ==> o.Refused? && o.reason == U("invalid_as_of") && o.field == U("as_of");
  assert SS2(pp) && !(ST(pp).Some? && ST(pp).v.JObj?) ==> o.Refused? && o.reason == U("missing_terms") && o.field == U("terms");
  assert SS3(pp) && SIdent(SL(pp)) ==> o.Refused? && o.reason == U("identifier_like_label") && o.field == U("terms.contract_label");
  assert SS3(pp) && !SIdent(SL(pp)) && !SLab(SL(pp)) ==> o.Refused? && o.reason == U("bad_label") && o.field == U("terms.contract_label");
  assert forall k :: 0 <= k < 14 && SS4(pp) && !STermOk(k, ST(pp)) && (forall j :: 0 <= j < k ==> STermOk(j, ST(pp))) ==> o.Refused? && o.reason == U("invalid_field") && o.field == U("terms.") + STN(k);
  assert forall i :: 0 <= i < |SPK(pp)| && SS5(pp) && !SKnownKey(SPK(pp)[i].0) && (forall j :: 0 <= j < i ==> SKnownKey(SPK(pp)[j].0)) ==> o.Refused? && o.reason == U("unknown_policy_item") && o.field == U("policy.") + SPK(pp)[i].0;
  assert forall q :: 0 <= q < 10 && SS6(pp) && !SPolOk(q, pp) && (forall j :: 0 <= j < q ==> SPolOk(j, pp)) ==> o.Refused? && o.reason == U("invalid_policy_item") && o.field == U("policy.") + SPN(q);
  assert o.Ok? <==> SS6(pp) && forall q :: 0 <= q < 10 ==> SPolOk(q, pp);
  assert o.Ok? ==> SF(pp, U("profile")) == Some(JStr(o.profile_id)) && SF(pp, U("as_of")) == Some(JStr(o.as_of)) && SL(pp) == Some(JStr(o.lab)) && o.venue == (if o.profile_id == U("kalshi_rulebook_v1_29") then U("Kalshi (KalshiEX LLC, DCM)") else U("venue-neutral"));
  assert o.Ok? ==> o.evaluated == |o.findings| && |o.issues| <= o.evaluated;
  assert o.Ok? ==> o.issues == SFound(o.findings);
  assert o.Ok? ==> (forall i, j :: 0 <= i < j < |o.findings| ==> o.findings[i].k < o.findings[j].k) && (forall k :: 0 <= k < 11 ==> (SDecl(k, pp) <==> exists i :: 0 <= i < |o.findings| && o.findings[i].k == k));
  assert o.Ok? ==> forall f :: f in o.findings ==> 0 <= f.k < 11 && f.item == SName(f.k) && (f.status == U("FINDING") <==> SHitK(f.k, pp)) && f.status in [U("FINDING"), U("PASS")];
  assert o.Ok? ==> forall f :: f in o.findings ==> if o.profile_id == U("kalshi_rulebook_v1_29") && SPinK(f.k) != [] then f.rule_key == SPinK(f.k) && f.basis == U("profile_pinned") else f.rule_key == U("caller_policy") && f.basis == U("caller_policy");
  assert o.Ok? ==> (o.verdict == U("FAIL") <==> exists f :: f in o.findings && f.status == U("FINDING") && f.k < 7) && (o.verdict == U("PASS") <==> o.issues == []) && o.verdict in [U("FAIL"), U("PASS_WITH_FINDINGS"), U("PASS")];
}

// ---- Witness lemmas ----

// A date with a one-digit month is refused before the terms are read.
lemma WitnessBadDate()
  ensures Compute(Some(JObj([(U("profile"), JStr(U("generic"))), (U("as_of"), JStr(U("2026-1-02")))]))) == Refused(U("invalid_as_of"), U("as_of"), U("REFUSED"), [U("invalid_as_of")])
{ reveal Compute(); }

// A 25-hour dispute window over a 24-hour limit is a finding, pinned under the Kalshi profile and caller policy otherwise; 24 hours passes.
lemma WitnessDisputeWindow()
  ensures MkFinding(true, 8, Some(JObj([(U("dispute_window_hours"), JNum(25.0))])), Some(JObj([(U("max_dispute_window_hours"), JNum(24.0))]))) == Finding(8, U("max_dispute_window_hours"), U("FINDING"), U("rb129_10_2_a"), U("profile_pinned"))
  ensures MkFinding(false, 8, Some(JObj([(U("dispute_window_hours"), JNum(25.0))])), Some(JObj([(U("max_dispute_window_hours"), JNum(24.0))]))) == Finding(8, U("max_dispute_window_hours"), U("FINDING"), U("caller_policy"), U("caller_policy"))
  ensures MkFinding(true, 8, Some(JObj([(U("dispute_window_hours"), JNum(24.0))])), Some(JObj([(U("max_dispute_window_hours"), JNum(24.0))]))) == Finding(8, U("max_dispute_window_hours"), U("PASS"), U("rb129_10_2_a"), U("profile_pinned"))
{ reveal MkFinding(), Hit(); }

// ---- Specification helpers (separate from the model's functions) ----

opaque function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else SFind(ps[1..], key)
}
// A member of a value read as an object; any other value has none.
opaque function SF(x: Opt, key: seq<int>): Opt { if x.Some? && x.v.JObj? then SFind(x.v.o, key) else None }
function ST(pp: Opt): Opt { SF(pp, U("terms")) }
function SP(pp: Opt): Opt { SF(pp, U("policy")) }
function SL(pp: Opt): Opt { SF(ST(pp), U("contract_label")) }
// The policy's own keys, in order; none when the policy is not an object.
function SPK(pp: Opt): seq<(seq<int>, J)> { var p := SP(pp); if p.Some? && p.v.JObj? then p.v.o else [] }
opaque predicate SProf(pp: Opt) { SF(pp, U("profile")) in [Some(JStr(U("kalshi_rulebook_v1_29"))), Some(JStr(U("generic")))] }
opaque predicate SDate(x: Opt) { x.Some? && x.v.JStr? && |x.v.s| == 10 && forall i :: 0 <= i < 10 ==> (if i == 4 || i == 7 then x.v.s[i] == 45 else 48 <= x.v.s[i] <= 57) }
opaque predicate SHexAll(s: seq<int>) { forall i :: 0 <= i < |s| ==> (48 <= s[i] <= 57 || 65 <= s[i] <= 70 || 97 <= s[i] <= 102) }
// "://" starts at position i.
predicate SAt3(s: seq<int>, i: int) { 0 <= i && i + 3 <= |s| && s[i..i + 3] == U("://") }
opaque predicate SIdent(x: Opt) {
  !(x.Some? && x.v.JStr?) || (exists i :: 0 <= i < |x.v.s| && SAt3(x.v.s, i)) || (exists i :: 0 <= i < |x.v.s| && x.v.s[i] == 64)
  || (|x.v.s| >= 4 && x.v.s[3] == 46 && forall i :: 0 <= i < 3 ==> x.v.s[i] == 119 || x.v.s[i] == 87) || (|x.v.s| >= 16 && SHexAll(x.v.s))
}
opaque predicate SLab(x: Opt) { x.Some? && x.v.JStr? && 0 < |x.v.s| <= 64 && forall i :: 0 <= i < |x.v.s| ==> (48 <= x.v.s[i] <= 57 || 65 <= x.v.s[i] <= 90 || 97 <= x.v.s[i] <= 122 || x.v.s[i] in [32, 45, 46, 95]) }
opaque predicate SNat(x: Opt) { x.Some? && x.v.JNum? && 0.0 <= x.v.r && (x.v.r.Floor as real) == x.v.r }
opaque function SV(x: Opt): real { if x.Some? && x.v.JNum? then x.v.r else 0.0 }
opaque function STN(k: int): seq<int> {
  if k == 0 then U("carveout_clause") else if k == 1 then U("unresolvable_fallback") else if k == 2 then U("revision_after_settlement")
  else if k == 3 then U("source_agency_kind") else if k == 4 then U("fallback_sources_count") else if k == 5 then U("revision_rule")
  else if k == 6 then U("expiration_value_rule") else if k == 7 then U("discretion_clause") else if k == 8 then U("outcome_review_available")
  else if k == 9 then U("dispute_window_hours") else if k == 10 then U("settlement_delay_hours_max") else if k == 11 then U("early_close_rule")
  else if k == 12 then U("outcomes_exhaustive") else U("outcomes_exclusive")
}
opaque function SKinds(): seq<seq<int>> { [U("government_statistic"), U("official_body"), U("exchange_price"), U("media_consensus"), U("venue_determination"), U("other")] }
opaque function SEnum(k: int): seq<seq<int>> {
  if k == 1 then [U("none"), U("last_price"), U("void"), U("refund")] else if k == 2 then [U("none"), U("allowed_within_window")] else if k == 3 then SKinds()
  else if k == 5 then [U("first_release"), U("final_release"), U("as_of_expiration")] else if k == 6 then [U("point"), U("average"), U("max"), U("min"), U("threshold_cross")]
  else [U("none"), U("on_event"), U("venue_discretion")]
}
// Term k is within its declared domain: true/false, a whole number >= 0, or one of its listed texts.
opaque predicate STermOk(k: int, t: Opt) {
  var x := SF(t, STN(k));
  if k in {0, 7, 8, 12, 13} then x.Some? && x.v.JBool? else if k in {4, 9, 10} then SNat(x) else x.Some? && x.v.JStr? && x.v.s in SEnum(k)
}
opaque function SPN(q: int): seq<int> {
  if q == 0 then U("forbid_carveout_clause") else if q == 1 then U("require_unresolvable_fallback") else if q == 2 then U("forbid_revision_after_settlement")
  else if q == 3 then U("forbid_discretion_clause") else if q == 4 then U("require_outcome_review") else if q == 5 then U("require_exhaustive_exclusive")
  else if q == 6 then U("allowed_source_kinds") else if q == 7 then U("min_fallback_sources") else if q == 8 then U("max_dispute_window_hours") else U("max_settlement_delay_hours")
}
opaque predicate SKnownKey(k: seq<int>) { exists q :: 0 <= q < 10 && k == SPN(q) }
// Policy item q is absent or of its declared type.
opaque predicate SPolOk(q: int, pp: Opt) {
  var x := SF(SP(pp), SPN(q));
  x == None || (if q <= 5 then x.v.JBool? else if q == 6 then x.v.JArr? && forall i :: 0 <= i < |x.v.a| ==> x.v.a[i].JStr? && x.v.a[i].s in SKinds() else SNat(x))
}
// The checks before each refusal, in the kernel's order.
predicate SS2(pp: Opt) { SProf(pp) && SDate(SF(pp, U("as_of"))) }
predicate SS3(pp: Opt) { SS2(pp) && ST(pp).Some? && ST(pp).v.JObj? }
predicate SS4(pp: Opt) { SS3(pp) && !SIdent(SL(pp)) && SLab(SL(pp)) }
predicate SS5(pp: Opt) { SS4(pp) && forall k :: 0 <= k < 14 ==> STermOk(k, ST(pp)) }
predicate SS6(pp: Opt) { SS5(pp) && forall i :: 0 <= i < |SPK(pp)| ==> SKnownKey(SPK(pp)[i].0) }
// The name of item k: the ten policy items in the kernel's order, then the intrinsic check.
opaque function SName(k: int): seq<int> { if 0 <= k < 10 then SPN(k) else U("release_visibility_after_discretionary_close") }
// Item k is evaluated: items 0 to 5 set to true, item 6 a list, items 7 to 9 given, item 10 a venue-discretion early close with a final-release rule.
opaque predicate SDecl(k: int, pp: Opt) {
  var x := SF(SP(pp), SName(k)); var t := ST(pp);
  if k <= 5 then x == Some(JBool(true)) else if k == 6 then x.Some? && x.v.JArr? else if k <= 9 then x != None
  else SF(t, U("early_close_rule")) == Some(JStr(U("venue_discretion"))) && SF(t, U("revision_rule")) == Some(JStr(U("final_release")))
}
// The declared terms break item k.
opaque predicate SHitK(k: int, pp: Opt) {
  var p := SP(pp); var t := ST(pp);
  if k == 0 then SF(t, U("carveout_clause")) == Some(JBool(true))
  else if k == 1 then SF(t, U("unresolvable_fallback")) == Some(JStr(U("none")))
  else if k == 2 then SF(t, U("revision_after_settlement")) == Some(JStr(U("allowed_within_window")))
  else if k == 3 then SF(t, U("discretion_clause")) == Some(JBool(true))
  else if k == 4 then SF(t, U("outcome_review_available")) == Some(JBool(false))
  else if k == 5 then SF(t, U("outcomes_exhaustive")) == Some(JBool(false)) || SF(t, U("outcomes_exclusive")) == Some(JBool(false))
  else if k == 6 then SF(p, SName(6)).Some? && SF(p, SName(6)).v.JArr? && (forall e :: e in SF(p, SName(6)).v.a ==> Some(e) != SF(t, U("source_agency_kind")))
  else if k == 7 then SV(SF(t, U("fallback_sources_count"))) < SV(SF(p, SName(7)))
  else if k == 8 then SV(SF(p, SName(8))) < SV(SF(t, U("dispute_window_hours")))
  else if k == 9 then SV(SF(p, SName(9))) < SV(SF(t, U("settlement_delay_hours_max")))
  else true
}
// The rule_key pinned for item k under the Kalshi profile; [] when none is.
opaque function SPinK(k: int): seq<int> {
  if k == 1 || k == 3 then U("rb129_6_3_c") else if k == 2 then U("rb129_7_2_a") else if k == 4 then U("rb129_7_1")
  else if k == 6 then U("rb129_ch1_source_agency") else if k == 8 then U("rb129_10_2_a") else if k == 9 then U("rb129_7_1_b") else if k == 10 then U("rb129_7_2_c") else []
}
// The items of the findings whose status is FINDING, in order.
opaque function SFound(fs: seq<Finding>): seq<seq<int>> decreases |fs| { if fs == [] then [] else if fs[|fs| - 1].status == U("FINDING") then SFound(fs[..|fs| - 1]) + [fs[|fs| - 1].item] else SFound(fs[..|fs| - 1]) }

// ---- Lemmas ----
lemma FindEq(ps: seq<(seq<int>, J)>, key: seq<int>) ensures SFind(ps, key) == LookupPairs(ps, key) decreases |ps| { reveal SFind(); if |ps| > 0 { FindEq(ps[1..], key); } }
lemma SFEq(x: Opt, key: seq<int>) ensures SF(x, key) == Get(x, key) { reveal SF(); if x.Some? && x.v.JObj? { FindEq(x.v.o, key); } }
lemma AllSF() ensures forall x: Opt, key: seq<int> :: SF(x, key) == Get(x, key) { forall x: Opt, key: seq<int> ensures SF(x, key) == Get(x, key) { SFEq(x, key); } }

lemma SchemeEq(s: seq<int>) ensures HasSchemeSep(s) <==> (exists i :: 0 <= i < |s| && SAt3(s, i)) decreases |s| {
  assert U("://") == [58, 47, 47];
  if |s| >= 3 {
    SchemeEq(s[1..]);
    if HasSchemeSep(s[1..]) { var i :| 0 <= i < |s[1..]| && SAt3(s[1..], i); assert s[i + 1..i + 4] == s[1..][i..i + 3]; assert SAt3(s, i + 1); }
    if s[..3] == [58, 47, 47] { assert SAt3(s, 0); }
    if exists i :: 0 <= i < |s| && SAt3(s, i) {
      var i :| 0 <= i < |s| && SAt3(s, i);
      if i > 0 { assert s[1..][i - 1..i + 2] == s[i..i + 3]; assert SAt3(s[1..], i - 1); } else { assert s[..3] == s[0..3]; }
    }
  } else {
    if exists i :: 0 <= i < |s| && SAt3(s, i) { var i :| SAt3(s, i); assert false; }
  }
}
lemma IdentEq(x: Opt) ensures SIdent(x) == IdentLike(x) {
  reveal SIdent(), SHexAll();
  if x.Some? && x.v.JStr? { SchemeEq(x.v.s); assert (64 in x.v.s) <==> exists i :: 0 <= i < |x.v.s| && x.v.s[i] == 64; }
}
lemma LabEq(x: Opt) requires x.Some? && x.v.JStr? ensures SLab(x) == LabelOk(x.v.s) { reveal SLab(); }
lemma DateEq(x: Opt) ensures SDate(x) == (x.Some? && x.v.JStr? && AsOf(x.v.s)) {
  reveal SDate();
  if x.Some? && x.v.JStr? && |x.v.s| == 10 && AsOf(x.v.s) { forall i | 0 <= i < 10 ensures (if i == 4 || i == 7 then x.v.s[i] == 45 else 48 <= x.v.s[i] <= 57) { } }
}
lemma TermEq(k: int, t: Opt) requires 0 <= k < 14 ensures STN(k) == TERM_NAMES[k] && (STermOk(k, t) <==> InDom(Get(t, TERM_NAMES[k]), TERM_DOMS[k])) {
  reveal STN(), STermOk(), SEnum(), SKinds(), SNat();
  SFEq(t, STN(k));
  if k == 0 {} else if k == 1 {} else if k == 2 {} else if k == 3 {} else if k == 4 {} else if k == 5 {} else if k == 6 {}
  else if k == 7 {} else if k == 8 {} else if k == 9 {} else if k == 10 {} else if k == 11 {} else if k == 12 {} else {}
}
lemma PolEq(q: int, pp: Opt) requires 0 <= q < 10 ensures SPN(q) == POLICY_KEYS[q] && (SPolOk(q, pp) <==> PolOk(SP(pp), q)) {
  reveal SPN(), SPolOk(), SKinds(), SNat();
  SFEq(SP(pp), SPN(q));
  if q == 0 {} else if q == 1 {} else if q == 2 {} else if q == 3 {} else if q == 4 {} else if q == 5 {}
  else if q == 6 { var x := Get(SP(pp), POLICY_KEYS[6]); if x.Some? && x.v.JArr? { assert (forall e :: e in x.v.a ==> e.JStr? && e.s in SOURCE_KINDS) <==> (forall i :: 0 <= i < |x.v.a| ==> x.v.a[i].JStr? && x.v.a[i].s in SKinds()); } }
  else if q == 7 {} else if q == 8 {} else {}
}
lemma KnownEq(k: seq<int>) ensures SKnownKey(k) <==> k in POLICY_KEYS {
  reveal SKnownKey();
  if k in POLICY_KEYS { var q :| 0 <= q < 10 && POLICY_KEYS[q] == k; PolEq(q, None); }
  if SKnownKey(k) { var q :| 0 <= q < 10 && k == SPN(q); PolEq(q, None); }
}
lemma FBT(t: Opt, k: nat) requires k <= 14
  ensures var r := FirstBadTerm(t, k); k <= r <= 14 && (forall j :: k <= j < r ==> InDom(Get(t, TERM_NAMES[j]), TERM_DOMS[j])) && (r < 14 ==> !InDom(Get(t, TERM_NAMES[r]), TERM_DOMS[r]))
  decreases 14 - k
{ if k < 14 && InDom(Get(t, TERM_NAMES[k]), TERM_DOMS[k]) { FBT(t, k + 1); } }
lemma FU(ps: seq<(seq<int>, J)>, i: nat) requires i <= |ps|
  ensures var r := FirstUnknown(ps, i); i <= r <= |ps| && (forall j :: i <= j < r ==> ps[j].0 in POLICY_KEYS) && (r < |ps| ==> ps[r].0 !in POLICY_KEYS)
  decreases |ps| - i
{ if i < |ps| && ps[i].0 in POLICY_KEYS { FU(ps, i + 1); } }
lemma FBP(p: Opt, k: nat) requires k <= 10
  ensures var r := FirstBadPol(p, k); k <= r <= 10 && (forall j :: k <= j < r ==> PolOk(p, j)) && (r < 10 ==> !PolOk(p, r))
  decreases 10 - k
{ if k < 10 && PolOk(p, k) { FBP(p, k + 1); } }

// The model's checks, read through the specification's helpers.
lemma StageFacts(pp: Opt)
  ensures SProf(pp) <==> Get(pp, U("profile")) in [Some(JStr(KALSHI)), Some(JStr(GENERIC))]
  ensures SS2(pp) <==> SProf(pp) && (var a := Get(pp, U("as_of")); a.Some? && a.v.JStr? && AsOf(a.v.s))
  ensures ST(pp) == Get(pp, U("terms")) && SP(pp) == Get(pp, U("policy")) && SL(pp) == Get(Get(pp, U("terms")), U("contract_label")) && SPK(pp) == PolicyPairs(Get(pp, U("policy")))
  ensures SIdent(SL(pp)) == IdentLike(SL(pp))
  ensures SS3(pp) && !SIdent(SL(pp)) ==> (SLab(SL(pp)) <==> LabelOk(SL(pp).v.s))
  ensures (forall k :: 0 <= k < 14 ==> STN(k) == TERM_NAMES[k] && (STermOk(k, ST(pp)) <==> InDom(Get(ST(pp), TERM_NAMES[k]), TERM_DOMS[k])))
  ensures (forall q :: 0 <= q < 10 ==> SPN(q) == POLICY_KEYS[q] && (SPolOk(q, pp) <==> PolOk(SP(pp), q)))
  ensures (forall k :: SKnownKey(k) <==> k in POLICY_KEYS)
{
  reveal SProf();
  AllSF();
  DateEq(SF(pp, U("as_of")));
  IdentEq(SL(pp));
  if SS3(pp) && !SIdent(SL(pp)) { LabEq(SL(pp)); }
  forall k | 0 <= k < 14 ensures STN(k) == TERM_NAMES[k] && (STermOk(k, ST(pp)) <==> InDom(Get(ST(pp), TERM_NAMES[k]), TERM_DOMS[k])) { TermEq(k, ST(pp)); }
  forall q | 0 <= q < 10 ensures SPN(q) == POLICY_KEYS[q] && (SPolOk(q, pp) <==> PolOk(SP(pp), q)) { PolEq(q, pp); }
  forall k ensures SKnownKey(k) <==> k in POLICY_KEYS { KnownEq(k); }
}

lemma HRefused(pp: Opt)
  ensures var o := Compute(pp); o.Refused? ==> o.rverdict == U("REFUSED") && o.rissues == [o.reason]
  ensures var o := Compute(pp); !SProf(pp) ==> o.Refused? && o.reason == U("unknown_profile") && o.field == U("profile")
  ensures var o := Compute(pp); SProf(pp) && !SDate(SF(pp, U("as_of"))) ==> o.Refused? && o.reason == U("invalid_as_of") && o.field == U("as_of")
  ensures var o := Compute(pp); SS2(pp) && !(ST(pp).Some? && ST(pp).v.JObj?) ==> o.Refused? && o.reason == U("missing_terms") && o.field == U("terms")
  ensures var o := Compute(pp); SS3(pp) && SIdent(SL(pp)) ==> o.Refused? && o.reason == U("identifier_like_label") && o.field == U("terms.contract_label")
  ensures var o := Compute(pp); SS3(pp) && !SIdent(SL(pp)) && !SLab(SL(pp)) ==> o.Refused? && o.reason == U("bad_label") && o.field == U("terms.contract_label")
{
  reveal Compute();
  StageFacts(pp);
}

lemma HTerms(pp: Opt)
  ensures var o := Compute(pp); forall k :: 0 <= k < 14 && SS4(pp) && !STermOk(k, ST(pp)) && (forall j :: 0 <= j < k ==> STermOk(j, ST(pp))) ==> o.Refused? && o.reason == U("invalid_field") && o.field == U("terms.") + STN(k)
{
  StageFacts(pp);
  var t := ST(pp);
  FBT(t, 0);
  forall k | 0 <= k < 14 && SS4(pp) && !STermOk(k, t) && (forall j :: 0 <= j < k ==> STermOk(j, t))
    ensures Compute(pp).Refused? && Compute(pp).reason == U("invalid_field") && Compute(pp).field == U("terms.") + STN(k)
  {
    var r := FirstBadTerm(t, 0);
    assert r == k;
    reveal Compute();
  }
}

lemma HKeys(pp: Opt)
  ensures var o := Compute(pp); forall i :: 0 <= i < |SPK(pp)| && SS5(pp) && !SKnownKey(SPK(pp)[i].0) && (forall j :: 0 <= j < i ==> SKnownKey(SPK(pp)[j].0)) ==> o.Refused? && o.reason == U("unknown_policy_item") && o.field == U("policy.") + SPK(pp)[i].0
{
  StageFacts(pp);
  var ps := SPK(pp);
  FU(ps, 0); FBT(ST(pp), 0);
  forall i | 0 <= i < |ps| && SS5(pp) && !SKnownKey(ps[i].0) && (forall j :: 0 <= j < i ==> SKnownKey(ps[j].0))
    ensures Compute(pp).Refused? && Compute(pp).reason == U("unknown_policy_item") && Compute(pp).field == U("policy.") + ps[i].0
  {
    assert FirstUnknown(ps, 0) == i;
    var r := FirstBadTerm(ST(pp), 0);
    if r < 14 { assert STermOk(r, ST(pp)); assert false; }
    reveal Compute();
  }
}

lemma HPolicy(pp: Opt)
  ensures var o := Compute(pp); forall q :: 0 <= q < 10 && SS6(pp) && !SPolOk(q, pp) && (forall j :: 0 <= j < q ==> SPolOk(j, pp)) ==> o.Refused? && o.reason == U("invalid_policy_item") && o.field == U("policy.") + SPN(q)
  ensures var o := Compute(pp); o.Ok? <==> SS6(pp) && forall q :: 0 <= q < 10 ==> SPolOk(q, pp)
{
  StageFacts(pp);
  var ps := SPK(pp);
  FU(ps, 0); FBT(ST(pp), 0); FBP(SP(pp), 0);
  if SS6(pp) {
    assert FirstUnknown(ps, 0) == |ps|;
    assert FirstBadTerm(ST(pp), 0) == 14;
  }
  forall q | 0 <= q < 10 && SS6(pp) && !SPolOk(q, pp) && (forall j :: 0 <= j < q ==> SPolOk(j, pp))
    ensures Compute(pp).Refused? && Compute(pp).reason == U("invalid_policy_item") && Compute(pp).field == U("policy.") + SPN(q)
  {
    assert FirstBadPol(SP(pp), 0) == q;
    reveal Compute();
  }
  reveal Compute();
  if Compute(pp).Ok? {
    assert SS6(pp);
    assert FirstBadPol(SP(pp), 0) == 10;
  }
}
lemma KsProps(k: nat, t: Opt, p: Opt) requires k <= 11
  ensures forall i, j :: 0 <= i < j < |DeclKs(k, t, p)| ==> DeclKs(k, t, p)[i] < DeclKs(k, t, p)[j]
  ensures forall j :: k <= j < 11 ==> (Declared(j, t, p) <==> j in DeclKs(k, t, p))
  decreases 11 - k
{
  if k < 11 {
    KsProps(k + 1, t, p);
    var r := DeclKs(k + 1, t, p);
    if Declared(k, t, p) { assert DeclKs(k, t, p) == [k] + r; } else { assert DeclKs(k, t, p) == r; }
  }
}
lemma KEq(j: nat, pp: Opt) requires j < 11
  ensures ITEMS[j] == SName(j) && (Declared(j, ST(pp), SP(pp)) <==> SDecl(j, pp)) && (Hit(j, ST(pp), SP(pp)) <==> SHitK(j, pp)) && PinKey(j) == SPinK(j)
{
  reveal SName(), SPN(), SDecl(), SHitK(), SPinK(), SV(), Declared(), Hit();
  AllSF();
  if j == 0 {} else if j == 1 {} else if j == 2 {} else if j == 3 {} else if j == 4 {} else if j == 5 {}
  else if j == 6 { var a := Get(SP(pp), ITEMS[6]); var s := Get(ST(pp), U("source_agency_kind")); if a.Some? && a.v.JArr? { assert (forall e :: e in a.v.a ==> Some(e) != s) <==> !(s.Some? && s.v in a.v.a); } }
  else if j == 7 {} else if j == 8 {} else if j == 9 {} else {}
}
lemma AnyFailEq(fs: seq<Finding>) ensures AnyFail(fs) <==> exists f :: f in fs && f.status == U("FINDING") && f.k < 7 decreases |fs| {
  if |fs| > 0 { AnyFailEq(fs[1..]); assert fs == [fs[0]] + fs[1..]; }
}
lemma MkFacts(isK: bool, k: nat, t: Opt, p: Opt) requires k < 11
  ensures var f := MkFinding(isK, k, t, p); f.k == k && f.item == ITEMS[k] && (f.status == U("FINDING") <==> Hit(k, t, p)) && f.status in [U("FINDING"), U("PASS")]
  ensures var f := MkFinding(isK, k, t, p); if isK && PinKey(k) != [] then f.rule_key == PinKey(k) && f.basis == U("profile_pinned") else f.rule_key == U("caller_policy") && f.basis == U("caller_policy")
{ reveal MkFinding(); }
lemma IssuesCat(a: seq<Finding>, b: seq<Finding>) ensures IssuesOf(a + b) == IssuesOf(a) + IssuesOf(b) decreases |a| {
  if |a| > 0 { assert (a + b)[1..] == a[1..] + b; assert (a + b)[0] == a[0]; IssuesCat(a[1..], b); } else { assert a + b == b; }
}
lemma IssuesEq(fs: seq<Finding>) ensures IssuesOf(fs) == SFound(fs) && (IssuesOf(fs) == [] <==> forall f :: f in fs ==> f.status != U("FINDING")) decreases |fs| {
  reveal SFound();
  if |fs| > 0 {
    var a := fs[..|fs| - 1]; var x := fs[|fs| - 1];
    assert fs == a + [x];
    IssuesEq(a); IssuesCat(a, [x]);
  }
}
lemma LenFound(fs: seq<Finding>) ensures |IssuesOf(fs)| <= |fs| decreases |fs| { if |fs| > 0 { LenFound(fs[1..]); } }
lemma OkForm(pp: Opt) ensures var o := Compute(pp); o.Ok? ==> o == OkOut(o.profile_id, o.as_of, o.lab, Get(pp, U("terms")), Get(pp, U("policy"))) { reveal Compute(); }
lemma STEq(pp: Opt) ensures ST(pp) == Get(pp, U("terms")) && SP(pp) == Get(pp, U("policy")) { SFEq(pp, U("terms")); SFEq(pp, U("policy")); }
lemma HOk0(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> SF(pp, U("profile")) == Some(JStr(o.profile_id)) && SF(pp, U("as_of")) == Some(JStr(o.as_of)) && SL(pp) == Some(JStr(o.lab)) && o.venue == (if o.profile_id == U("kalshi_rulebook_v1_29") then U("Kalshi (KalshiEX LLC, DCM)") else U("venue-neutral"))
{
  var o := Compute(pp);
  if o.Ok? {
    AllSF();
    reveal Compute();
    var t := ST(pp); var p := SP(pp);
    var prof := Get(pp, U("profile")); var asof := Get(pp, U("as_of"));
    var isK := prof.v.s == KALSHI;
    var fs := Findings(isK, t, p); var ks := DeclKs(0, t, p);
    assert o == OkOut(prof.v.s, asof.v.s, SL(pp).v.s, t, p);
    assert o.findings == fs;
    
  }
}
lemma HOk1(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> o.evaluated == |o.findings| && |o.issues| <= o.evaluated
{
  var o := Compute(pp);
  if o.Ok? {
    OkForm(pp); STEq(pp);
    var t := ST(pp); var p := SP(pp);
    var isK := o.profile_id == KALSHI;
    var fs := Findings(isK, t, p); var ks := DeclKs(0, t, p);
    assert o.findings == fs;
    LenFound(fs);
  }
}
lemma HOk2(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> o.issues == SFound(o.findings)
{
  var o := Compute(pp);
  if o.Ok? {
    OkForm(pp); STEq(pp);
    var t := ST(pp); var p := SP(pp);
    var isK := o.profile_id == KALSHI;
    var fs := Findings(isK, t, p); var ks := DeclKs(0, t, p);
    assert o.findings == fs;
    IssuesEq(fs);
  }
}
lemma HOk3(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> (forall i, j :: 0 <= i < j < |o.findings| ==> o.findings[i].k < o.findings[j].k) && (forall k :: 0 <= k < 11 ==> (SDecl(k, pp) <==> exists i :: 0 <= i < |o.findings| && o.findings[i].k == k))
{
  var o := Compute(pp);
  if o.Ok? {
    OkForm(pp); STEq(pp);
    var t := ST(pp); var p := SP(pp);
    var isK := o.profile_id == KALSHI;
    var fs := Findings(isK, t, p); var ks := DeclKs(0, t, p);
    assert o.findings == fs;
    KsProps(0, t, p);
    forall i | 0 <= i < |fs| ensures fs[i].k == ks[i] { MkFacts(isK, ks[i], t, p); }
    forall j | 0 <= j < 11 ensures (Declared(j, t, p) <==> SDecl(j, pp)) && (j in ks <==> exists i :: 0 <= i < |fs| && fs[i].k == j) { KEq(j, pp); }
  }
}
lemma HOk4(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> forall f :: f in o.findings ==> 0 <= f.k < 11 && f.item == SName(f.k) && (f.status == U("FINDING") <==> SHitK(f.k, pp)) && f.status in [U("FINDING"), U("PASS")]
{
  var o := Compute(pp);
  if o.Ok? {
    OkForm(pp); STEq(pp);
    var t := ST(pp); var p := SP(pp);
    var isK := o.profile_id == KALSHI;
    var fs := Findings(isK, t, p); var ks := DeclKs(0, t, p);
    assert o.findings == fs;
        forall j | 0 <= j < 11 ensures ITEMS[j] == SName(j) && (Hit(j, t, p) <==> SHitK(j, pp)) { KEq(j, pp); MkFacts(isK, j, t, p); }
    forall f | f in fs ensures 0 <= f.k < 11 && f.item == SName(f.k) && (f.status == U("FINDING") <==> SHitK(f.k, pp)) && f.status in [U("FINDING"), U("PASS")] { var i :| 0 <= i < |fs| && fs[i] == f; MkFacts(isK, ks[i], t, p); }
  }
}
lemma HOk5(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> forall f :: f in o.findings ==> if o.profile_id == U("kalshi_rulebook_v1_29") && SPinK(f.k) != [] then f.rule_key == SPinK(f.k) && f.basis == U("profile_pinned") else f.rule_key == U("caller_policy") && f.basis == U("caller_policy")
{
  var o := Compute(pp);
  if o.Ok? {
    OkForm(pp); STEq(pp);
    var t := ST(pp); var p := SP(pp);
    var isK := o.profile_id == KALSHI;
    var fs := Findings(isK, t, p); var ks := DeclKs(0, t, p);
    assert o.findings == fs;
        forall f | f in fs ensures if o.profile_id == U("kalshi_rulebook_v1_29") && SPinK(f.k) != [] then f.rule_key == SPinK(f.k) && f.basis == U("profile_pinned") else f.rule_key == U("caller_policy") && f.basis == U("caller_policy") { var i :| 0 <= i < |fs| && fs[i] == f; KEq(ks[i], pp); MkFacts(isK, ks[i], t, p); }
  }
}
lemma HOk6(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> (o.verdict == U("FAIL") <==> exists f :: f in o.findings && f.status == U("FINDING") && f.k < 7) && (o.verdict == U("PASS") <==> o.issues == []) && o.verdict in [U("FAIL"), U("PASS_WITH_FINDINGS"), U("PASS")]
{
  var o := Compute(pp);
  if o.Ok? {
    OkForm(pp); STEq(pp);
    var t := ST(pp); var p := SP(pp);
    var isK := o.profile_id == KALSHI;
    var fs := Findings(isK, t, p); var ks := DeclKs(0, t, p);
    assert o.findings == fs;
    IssuesEq(fs); AnyFailEq(fs);
    assert o.issues == IssuesOf(fs);
    assert U("FAIL")[0] == 70 && U("PASS")[0] == 80 && |U("PASS_WITH_FINDINGS")| == 18 && |U("FAIL")| == 4 && |U("PASS")| == 4;
  }
}
lemma HOk(pp: Opt)
  ensures var o := Compute(pp); o.Ok? ==> SF(pp, U("profile")) == Some(JStr(o.profile_id)) && SF(pp, U("as_of")) == Some(JStr(o.as_of)) && SL(pp) == Some(JStr(o.lab)) && o.venue == (if o.profile_id == U("kalshi_rulebook_v1_29") then U("Kalshi (KalshiEX LLC, DCM)") else U("venue-neutral"))
  ensures var o := Compute(pp); o.Ok? ==> o.evaluated == |o.findings| && |o.issues| <= o.evaluated
  ensures var o := Compute(pp); o.Ok? ==> o.issues == SFound(o.findings)
  ensures var o := Compute(pp); o.Ok? ==> (forall i, j :: 0 <= i < j < |o.findings| ==> o.findings[i].k < o.findings[j].k) && (forall k :: 0 <= k < 11 ==> (SDecl(k, pp) <==> exists i :: 0 <= i < |o.findings| && o.findings[i].k == k))
  ensures var o := Compute(pp); o.Ok? ==> forall f :: f in o.findings ==> 0 <= f.k < 11 && f.item == SName(f.k) && (f.status == U("FINDING") <==> SHitK(f.k, pp)) && f.status in [U("FINDING"), U("PASS")]
  ensures var o := Compute(pp); o.Ok? ==> forall f :: f in o.findings ==> if o.profile_id == U("kalshi_rulebook_v1_29") && SPinK(f.k) != [] then f.rule_key == SPinK(f.k) && f.basis == U("profile_pinned") else f.rule_key == U("caller_policy") && f.basis == U("caller_policy")
  ensures var o := Compute(pp); o.Ok? ==> (o.verdict == U("FAIL") <==> exists f :: f in o.findings && f.status == U("FINDING") && f.k < 7) && (o.verdict == U("PASS") <==> o.issues == []) && o.verdict in [U("FAIL"), U("PASS_WITH_FINDINGS"), U("PASS")]
{ HOk0(pp); HOk1(pp); HOk2(pp); HOk3(pp); HOk4(pp); HOk5(pp); HOk6(pp); }
