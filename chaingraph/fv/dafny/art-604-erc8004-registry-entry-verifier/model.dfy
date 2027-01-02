// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
// Output values, converted to JavaScript by the driver.
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }
predicate Truthy(v: Opt) {
  v.Some? && match v.v {
    case JNull => false
    case JBool(b) => b
    case JNum(r, _) => r != 0.0
    case JStr(s) => |s| != 0
    case JArr(_) => true
    case JObj(_) => true
  }
}
// String(x) throws a TypeError for an object with its own "toString" member, also inside an array.
predicate Throws(v: J) {
  match v
  case JObj(o) => Find(o, U("toString")).Some?
  case JArr(a) => exists i | 0 <= i < |a| :: Throws(a[i])
  case _ => false
}
function Join(parts: seq<str>, sep: str): str {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + Join(parts[1..], sep)
}
function ToStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
// String.prototype.trim: white space and line terminators.
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: str): str { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimR(TrimL(s)) }
function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
function MapO<T>(f: T -> O, s: seq<T>): seq<O> { seq(|s|, i requires 0 <= i < |s| => f(s[i])) }

// ---- art-604 compute() ----
// lower is JavaScript's toLowerCase (only for echoing registry_type). H is the hex text of keccak-256 of ASCII text.

datatype Maybe<T> = Nothing | Just(value: T)

// Code-unit order, the order of Array.prototype.sort() on strings.
predicate Less(a: str, b: str) decreases |a| {
  if |b| == 0 then false else if |a| == 0 then true else a[0] < b[0] || (a[0] == b[0] && Less(a[1..], b[1..]))
}
predicate Sorted(s: seq<str>) { forall i, j | 0 <= i < j < |s| :: Less(s[i], s[j]) }
function Insert(x: str, s: seq<str>): seq<str> decreases |s| {
  if |s| == 0 then [x] else if x == s[0] then s else if Less(x, s[0]) then [x] + s else [s[0]] + Insert(x, s[1..])
}
function SortSet(s: seq<str>): seq<str> decreases |s| { if |s| == 0 then [] else Insert(s[0], SortSet(s[1..])) }

function Obj(v: Opt): seq<(str, J)> { if v.Some? && v.v.JObj? then v.v.o else [] }
function KeysOf(o: seq<(str, J)>): seq<str> { seq(|o|, i requires 0 <= i < |o| => o[i].0) }

predicate HexCh(c: int) { 48 <= c <= 57 || 97 <= c <= 102 || 65 <= c <= 70 }
predicate AllHex(s: str) { forall i | 0 <= i < |s| :: HexCh(s[i]) }
// /^(0x)?[0-9a-fA-F]{40}$/ on the trimmed text.
predicate Shaped(t: str) { (|t| == 40 && AllHex(t)) || (|t| == 42 && t[0] == 48 && t[1] == 120 && AllHex(t[2..])) }
predicate LooksAddress(v: J) { v.JStr? && Shaped(Trim(v.s)) }
predicate HexText(t: str) { |t| > 2 && t[0] == 48 && t[1] == 120 && AllHex(t[2..]) }
function LowerAscii(s: str): str { seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i] + 32 else s[i]) }
function UpperCh(c: int): int { if 97 <= c <= 122 then c - 32 else c }
function LowerCh(c: int): int { if 65 <= c <= 90 then c + 32 else c }
function Strip(s: str): str { if |s| >= 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88) then s[2..] else s }

function ValuesMatch(a: J, b: J): bool {
  if a.JNull? || b.JNull? then a.JNull? && b.JNull?
  else
    var sa := Trim(ToStr(a));
    var sb := Trim(ToStr(b));
    if Shaped(sa) && Shaped(sb) then LowerAscii(Strip(sa)) == LowerAscii(Strip(sb))
    else if HexText(sa) && HexText(sb) then LowerAscii(sa) == LowerAscii(sb)
    else sa == sb
}
predicate Contains(s: str, t: str) { exists i {:trigger s[i..i + |t|]} | 0 <= i <= |s| - |t| :: s[i..i + |t|] == t }
predicate AgentKey(k: str) { var l := LowerAscii(k); Contains(l, U("agentid")) || Contains(l, U("agent_id")) || Contains(l, U("agent-id")) }

datatype Row = Row(field: str, claimed: J, onchain: J, inClaimed: bool, inOnchain: bool, hit: Maybe<bool>, opaque_: bool)
function MakeRow(k: str, c: seq<(str, J)>, o: seq<(str, J)>): Row {
  var a := Find(c, k);
  var b := Find(o, k);
  Row(k, if a.Some? then a.v else JNull, if b.Some? then b.v else JNull, a.Some?, b.Some?,
    if a.Some? && b.Some? then Just(ValuesMatch(a.v, b.v)) else Nothing, AgentKey(k))
}

datatype Verdict = CONSISTENT | INCONSISTENT | INDETERMINATE
function VName(v: Verdict): str { match v case CONSISTENT => U("CONSISTENT") case INCONSISTENT => U("INCONSISTENT") case INDETERMINATE => U("INDETERMINATE") }

function Comparable(r: seq<Row>): seq<Row> decreases |r| { if |r| == 0 then [] else (if r[0].hit.Just? then [r[0]] else []) + Comparable(r[1..]) }
function Mismatches(r: seq<Row>): seq<Row> decreases |r| { if |r| == 0 then [] else (if r[0].hit == Just(false) then [r[0]] else []) + Mismatches(r[1..]) }

datatype Sum = NA | Valid | Invalid
datatype Check = Check(field: str, value: str, expected: str, sum: Sum)
function Nibble8(d: str, i: nat): bool { i < |d| && (d[i] == 56 || d[i] == 57 || 97 <= d[i] <= 102) }
function Checksum(a: str, H: str -> str): str {
  var d := H(a);
  [48, 120] + seq(|a|, i requires 0 <= i < |a| => if 48 <= a[i] <= 57 then a[i] else if Nibble8(d, i) then UpperCh(a[i]) else LowerCh(a[i]))
}
predicate Mixed(h: str) { (exists i | 0 <= i < |h| :: 65 <= h[i] <= 70) && (exists i | 0 <= i < |h| :: 97 <= h[i] <= 102) }
function CheckOf(k: str, v: str, H: str -> str): Check {
  var raw := Trim(v);
  var h := Strip(raw);
  if !Mixed(h) then Check(k, raw, [], NA)
  else
    var e := Checksum(LowerAscii(h), H);
    Check(k, raw, e, if [48, 120] + h == e || raw == e then Valid else Invalid)
}
function Checks(o: seq<(str, J)>, H: str -> str): seq<Check> decreases |o| {
  if |o| == 0 then [] else (if LooksAddress(o[0].1) then [CheckOf(o[0].0, o[0].1.s, H)] else []) + Checks(o[1..], H)
}

function RegType(pp: Opt, lower: str -> str): Maybe<str> {
  var v := Prop(pp, U("registry_type"));
  if v.Some? && v.v.JStr? then Just(lower(Trim(v.v.s))) else Nothing
}
predicate KnownType(t: Maybe<str>) { t.Just? && (t.value == U("identity") || t.value == U("reputation") || t.value == U("validation")) }
predicate Filled(v: Opt) { v.Some? && !v.v.JNull? && !(v.v.JStr? && |Trim(v.v.s)| == 0) }
function Claimed(pp: Opt): seq<(str, J)> { Obj(Prop(pp, U("claimed_entry"))) }
function Onchain(pp: Opt): seq<(str, J)> { Obj(Prop(pp, U("onchain_record"))) }

function Reasons(pp: Opt, lower: str -> str): seq<str> {
  (if !KnownType(RegType(pp, lower)) then [U("registry_type is required and must be one of: identity, reputation, validation")] else [])
  + (if |Claimed(pp)| == 0 then [U("claimed_entry is required and must be a non-empty object")] else [])
  + (if |Onchain(pp)| == 0 then [U("onchain_record is required and must be a non-empty object (independently read by the caller from the registry contract -- this tool never fetches it)")] else [])
  + (if !Filled(Prop(pp, U("chain_id"))) then [U("chain_id is required (missing, null, blank or whitespace-only)")] else [])
  + (if !Filled(Prop(pp, U("registry_address"))) then [U("registry_address is required (missing, null, blank or whitespace-only)")] else [])
}
predicate Acceptable(pp: Opt, lower: str -> str) {
  KnownType(RegType(pp, lower)) && |Claimed(pp)| > 0 && |Onchain(pp)| > 0 && Filled(Prop(pp, U("chain_id"))) && Filled(Prop(pp, U("registry_address")))
}
// String() of a value with its own "toString" member throws.
predicate ThrowsAt(pp: Opt, lower: str -> str) {
  (Filled(Prop(pp, U("chain_id"))) && Throws(Prop(pp, U("chain_id")).v))
  || (Acceptable(pp, lower) && exists k | k in KeysOf(Claimed(pp)) ::
        var a := Find(Claimed(pp), k); var b := Find(Onchain(pp), k);
        a.Some? && b.Some? && !a.v.JNull? && !b.v.JNull? && (Throws(a.v) || Throws(b.v)))
}
function ChainEcho(pp: Opt): Maybe<str> { var v := Prop(pp, U("chain_id")); if Filled(v) then Just(ToStr(v.v)) else Nothing }
function AddressEcho(pp: Opt): Maybe<str> { var v := Prop(pp, U("registry_address")); if v.Some? && v.v.JStr? && |Trim(v.v.s)| > 0 then Just(Trim(v.v.s)) else Nothing }

datatype Out =
  | Threw
  | Refusal(reasons: seq<str>)
  | Report(keys: seq<str>, rows: seq<Row>, entry: Verdict, checks: seq<Check>, sum: Verdict, overall: Verdict, flags: seq<str>)

function EntryVerdict(r: seq<Row>): Verdict { if |Comparable(r)| == 0 then INDETERMINATE else if |Mismatches(Comparable(r))| == 0 then CONSISTENT else INCONSISTENT }
predicate AnyInvalid(c: seq<Check>) { exists i | 0 <= i < |c| :: c[i].sum == Invalid }
predicate AllNA(c: seq<Check>) { forall i | 0 <= i < |c| :: c[i].sum == NA }
function SumVerdict(c: seq<Check>): Verdict { if |c| == 0 then INDETERMINATE else if AnyInvalid(c) then INCONSISTENT else if AllNA(c) then INDETERMINATE else CONSISTENT }
function Overall(a: Verdict, b: Verdict): Verdict {
  if a == INCONSISTENT || b == INCONSISTENT then INCONSISTENT else if a == INDETERMINATE || b == INDETERMINATE then INDETERMINATE else CONSISTENT
}
function Flags(e: Verdict, s: Verdict): seq<str> {
  [match e case CONSISTENT => U("ERC8004_ENTRY_CONSISTENT") case INCONSISTENT => U("ERC8004_ENTRY_INCONSISTENT") case INDETERMINATE => U("ERC8004_ENTRY_INDETERMINATE"),
   match s case CONSISTENT => U("ERC8004_CHECKSUM_VALID") case INCONSISTENT => U("ERC8004_CHECKSUM_INVALID") case INDETERMINATE => U("ERC8004_CHECKSUM_NOT_APPLICABLE")]
}
function Keys(pp: Opt): seq<str> { SortSet(KeysOf(Claimed(pp)) + KeysOf(Onchain(pp))) }
function Rows(keys: seq<str>, c: seq<(str, J)>, o: seq<(str, J)>): seq<Row> { seq(|keys|, i requires 0 <= i < |keys| => MakeRow(keys[i], c, o)) }

function Compute(pp: Opt, lower: str -> str, H: str -> str): Out {
  if ThrowsAt(pp, lower) then Threw
  else if !Acceptable(pp, lower) then Refusal(Reasons(pp, lower))
  else
    var keys := Keys(pp);
    var rows := Rows(keys, Claimed(pp), Onchain(pp));
    var e := EntryVerdict(rows);
    var c := Checks(Onchain(pp), H);
    var s := SumVerdict(c);
    Report(keys, rows, e, c, s, Overall(e, s), Flags(e, s))
}

// ---- Output layout ----
function JO(v: J): O decreases v {
  match v
  case JNull => ONull
  case JBool(b) => OBool(b)
  case JNum(r, _) => OReal(r)
  case JStr(s) => OStr(s)
  case JArr(a) => OArr(seq(|a|, i requires 0 <= i < |a| => JO(a[i])))
  case JObj(o) => OObj(seq(|o|, i requires 0 <= i < |o| => (o[i].0, JO(o[i].1))))
}
function OS(m: Maybe<str>): O { if m.Just? then OStr(m.value) else ONull }
function Finding(check: string, v: Verdict, d: str): O { OObj([(U("check"), OStr(U(check))), (U("verdict"), OStr(VName(v))), (U("detail"), OStr(d))]) }
function EntryDetail(r: seq<Row>): str {
  var c := Comparable(r);
  var m := Mismatches(c);
  if |c| == 0 then U("No field is present in both claimed_entry and onchain_record -- nothing was comparable.")
  else if |m| == 0 then NatStr(|c|) + U(" field(s) compared, all match between claimed_entry and onchain_record.")
  else NatStr(|m|) + U(" of ") + NatStr(|c|) + U(" compared field(s) do NOT match: ") + Join(seq(|m|, i requires 0 <= i < |m| => m[i].field), U(", ")) + U(".")
}
function SumName(s: Sum): str { match s case NA => U("NOT_APPLICABLE") case Valid => U("VALID") case Invalid => U("INVALID") }
function SumDetail(c: seq<Check>): str {
  if |c| == 0 then U("No address-shaped field found in onchain_record to check.")
  else Join(seq(|c|, i requires 0 <= i < |c| => c[i].field + [58] + SumName(c[i].sum)), U(", "))
}
function CheckO(c: Check): O {
  var head := [(U("field"), OStr(c.field)), (U("value"), OStr(c.value))];
  if c.sum == NA then OObj(head + [(U("checksum_verdict"), OStr(SumName(c.sum))),
    (U("detail"), OStr(U("Value is all-lowercase or all-uppercase hex -- EIP-55 checksum cannot be judged (mixed-case is required to carry checksum information).")))])
  else OObj(head + [(U("expected_checksum"), OStr(c.expected)), (U("checksum_verdict"), OStr(SumName(c.sum))),
    (U("detail"), OStr(if c.sum == Valid then U("Mixed-case address matches its EIP-55 checksum encoding.") else U("Mixed-case address does NOT match its EIP-55 checksum encoding -- possible transcription error.")))])
}
function RowO(r: Row): O {
  OObj([(U("field"), OStr(r.field)), (U("claimed"), JO(r.claimed)), (U("onchain"), JO(r.onchain)), (U("present_in_claimed"), OBool(r.inClaimed)),
    (U("present_in_onchain"), OBool(r.inOnchain)), (U("match"), if r.hit.Just? then OBool(r.hit.value) else ONull), (U("opaque_identifier"), OBool(r.opaque_))])
}
function Strs(s: seq<str>): O { OArr(MapO((x: str) => OStr(x), s)) }
function Layout(overall: Verdict, findings: seq<O>, pp: Opt, lower: str -> str, rows: seq<O>, checks: seq<O>, flags: seq<str>): O {
  OObj([(U("overall_determination"), OStr(VName(overall))), (U("findings"), OArr(findings)), (U("registry_type"), OS(RegType(pp, lower))),
    (U("chain_id"), OS(ChainEcho(pp))), (U("registry_address"), OS(AddressEcho(pp))), (U("field_comparison"), OArr(rows)),
    (U("address_checksum_findings"), OArr(checks)), (U("compliance_flags"), Strs(flags))])
}
function Render(pp: Opt, lower: str -> str, H: str -> str): O {
  match Compute(pp, lower, H)
  case Threw => OStr(U("THREW"))
  case Refusal(r) => Layout(INDETERMINATE, [Finding("input_validation", INDETERMINATE, Join(r, U("; ")))], pp, lower, [], [], [U("ERC8004_INDETERMINATE"), U("ERC8004_MALFORMED_INPUT")])
  case Report(keys, rows, e, c, s, overall, flags) =>
    Layout(overall, [Finding("entry_field_consistency", e, EntryDetail(rows)), Finding("address_checksum_validity", s, SumDetail(c))], pp, lower,
      MapO(RowO, rows), MapO(CheckO, c), flags)
}

// ---- Specification ----
lemma LessTotal(a: str, b: str)
  requires a != b && !Less(a, b)
  ensures Less(b, a)
  decreases |a|
{
  if |a| > 0 && |b| > 0 && a[0] == b[0] {
    assert a == [a[0]] + a[1..] && b == [b[0]] + b[1..];
    LessTotal(a[1..], b[1..]);
  }
}
lemma LessTrans(a: str, b: str, c: str)
  requires Less(a, b) && Less(b, c)
  ensures Less(a, c)
  decreases |a|
{
  if |a| > 0 && a[0] == b[0] && b[0] == c[0] { LessTrans(a[1..], b[1..], c[1..]); }
}
lemma InsertOK(x: str, s: seq<str>)
  requires Sorted(s)
  ensures Sorted(Insert(x, s))
  ensures forall y :: y in Insert(x, s) <==> y == x || y in s
  decreases |s|
{
  if |s| > 0 && x != s[0] {
    assert s == [s[0]] + s[1..];
    if Less(x, s[0]) {
      forall j | 1 <= j < |s| ensures Less(x, s[j]) { LessTrans(x, s[0], s[j]); }
    } else {
      LessTotal(x, s[0]);
      assert Sorted(s[1..]);
      InsertOK(x, s[1..]);
      var t := Insert(x, s[1..]);
      forall j | 0 <= j < |t| ensures Less(s[0], t[j]) {
        assert t[j] in t;
        if t[j] != x { var i :| 0 <= i < |s[1..]| && s[1..][i] == t[j]; assert s[i + 1] == t[j]; }
      }
    }
  }
}
lemma SortOK(s: seq<str>)
  ensures Sorted(SortSet(s))
  ensures forall y :: y in SortSet(s) <==> y in s
  decreases |s|
{
  if |s| > 0 { SortOK(s[1..]); InsertOK(s[0], SortSet(s[1..])); assert s == [s[0]] + s[1..]; }
}
lemma ComparableOK(r: seq<Row>)
  ensures |Comparable(r)| == 0 <==> forall i | 0 <= i < |r| :: r[i].hit.Nothing?
  ensures |Mismatches(Comparable(r))| == 0 <==> forall i | 0 <= i < |r| :: r[i].hit != Just(false)
  ensures forall x :: x in Mismatches(Comparable(r)) <==> x in r && x.hit == Just(false)
  decreases |r|
{
  if |r| > 0 {
    ComparableOK(r[1..]);
    assert r == [r[0]] + r[1..];
    assert forall i | 1 <= i < |r| :: r[i] == r[1..][i - 1];
    var h := if r[0].hit.Just? then [r[0]] else [];
    assert Comparable(r) == h + Comparable(r[1..]);
    MismatchesAppend(h, Comparable(r[1..]));
  }
}
lemma MismatchesAppend(h: seq<Row>, t: seq<Row>)
  requires |h| <= 1
  ensures Mismatches(h + t) == (if |h| == 1 && h[0].hit == Just(false) then h else []) + Mismatches(t)
{
  if |h| == 1 { assert (h + t)[1..] == t; assert h == [h[0]]; } else { assert h + t == t; }
}
ghost predicate ChecksOK(o: seq<(str, J)>, c: seq<Check>, H: str -> str) {
  (forall x :: x in c ==> exists i | 0 <= i < |o| :: LooksAddress(o[i].1) && x == CheckOf(o[i].0, o[i].1.s, H))
  && (forall i | 0 <= i < |o| :: LooksAddress(o[i].1) ==> CheckOf(o[i].0, o[i].1.s, H) in c)
}
lemma ChecksLemma(o: seq<(str, J)>, H: str -> str)
  ensures ChecksOK(o, Checks(o, H), H)
  decreases |o|
{
  if |o| > 0 {
    ChecksLemma(o[1..], H);
    assert forall i | 1 <= i < |o| :: o[i] == o[1..][i - 1];
    forall x | x in Checks(o, H) ensures exists i | 0 <= i < |o| :: LooksAddress(o[i].1) && x == CheckOf(o[i].0, o[i].1.s, H) {
      if x in Checks(o[1..], H) {
        var i :| 0 <= i < |o[1..]| && LooksAddress(o[1..][i].1) && x == CheckOf(o[1..][i].0, o[1..][i].1.s, H);
        assert o[i + 1] == o[1..][i];
      }
    }
  }
}
// What one row and one checksum finding say.
ghost predicate RowOK(r: Row, k: str, c: seq<(str, J)>, o: seq<(str, J)>) {
  r.field == k && (r.inClaimed <==> Find(c, k).Some?) && (r.inOnchain <==> Find(o, k).Some?)
  && (r.inClaimed ==> r.claimed == Find(c, k).v) && (r.inOnchain ==> r.onchain == Find(o, k).v)
  && (r.hit.Just? <==> r.inClaimed && r.inOnchain) && r.opaque_ == AgentKey(k)
}
ghost predicate MatchRules(r: Row) {
  r.hit.Just? ==>
    ((r.claimed.JNull? || r.onchain.JNull?) ==> (r.hit.value <==> r.claimed.JNull? && r.onchain.JNull?))
    && (r.claimed == r.onchain ==> r.hit.value)
}
ghost predicate CheckOK(x: Check, H: str -> str) {
  (x.sum == NA <==> !Mixed(Strip(x.value))) && (x.sum == Valid ==> x.expected == Checksum(LowerAscii(Strip(x.value)), H) && ([48, 120] + Strip(x.value) == x.expected || x.value == x.expected))
  && (x.sum == Invalid ==> [48, 120] + Strip(x.value) != Checksum(LowerAscii(Strip(x.value)), H))
}

method TwinCompute(pp: Opt, lower: str -> str, H: str -> str) returns (o: Out)
  ensures o.Threw? <==> ThrowsAt(pp, lower)
  ensures o.Refusal? <==> !ThrowsAt(pp, lower) && !Acceptable(pp, lower)
  ensures o.Refusal? ==> o.reasons == Reasons(pp, lower) && |o.reasons| > 0
  ensures o.Report? ==> Sorted(o.keys)
  ensures o.Report? ==> forall k :: k in o.keys <==> k in KeysOf(Claimed(pp)) || k in KeysOf(Onchain(pp))
  ensures o.Report? ==> |o.rows| == |o.keys| && forall i | 0 <= i < |o.rows| :: RowOK(o.rows[i], o.keys[i], Claimed(pp), Onchain(pp))
  ensures o.Report? ==> forall i | 0 <= i < |o.rows| :: MatchRules(o.rows[i])
  ensures o.Report? ==> (o.entry == INDETERMINATE <==> forall i | 0 <= i < |o.rows| :: o.rows[i].hit.Nothing?)
  ensures o.Report? ==> (o.entry == INCONSISTENT <==> exists i | 0 <= i < |o.rows| :: o.rows[i].hit == Just(false))
  ensures o.Report? ==> ChecksOK(Onchain(pp), o.checks, H)
  ensures o.Report? ==> forall x :: x in o.checks ==> CheckOK(x, H)
  ensures o.Report? ==> (o.sum == INCONSISTENT <==> exists x :: x in o.checks && x.sum == Invalid)
  ensures o.Report? ==> (o.sum == CONSISTENT <==> (exists x :: x in o.checks && x.sum == Valid) && !(exists x :: x in o.checks && x.sum == Invalid))
  ensures o.Report? ==> (o.overall == CONSISTENT <==> o.entry == CONSISTENT && o.sum == CONSISTENT)
  ensures o.Report? ==> (o.overall == INCONSISTENT <==> o.entry == INCONSISTENT || o.sum == INCONSISTENT)
  ensures o.Report? ==> o.flags == Flags(o.entry, o.sum)
{
  o := Compute(pp, lower, H);
  if o.Refusal? { ReasonsNonEmpty(pp, lower); }
  if o.Report? {
    SortOK(KeysOf(Claimed(pp)) + KeysOf(Onchain(pp)));
    ComparableOK(o.rows);
    assert |Mismatches(Comparable(o.rows))| > 0 ==> Mismatches(Comparable(o.rows))[0] in o.rows;
    forall i | 0 <= i < |o.rows| ensures MatchRules(o.rows[i]) { MatchLemma(o.keys[i], Claimed(pp), Onchain(pp)); }
    ChecksLemma(Onchain(pp), H);
    forall x | x in o.checks ensures CheckOK(x, H) {
      var i :| 0 <= i < |Onchain(pp)| && LooksAddress(Onchain(pp)[i].1) && x == CheckOf(Onchain(pp)[i].0, Onchain(pp)[i].1.s, H);
      CheckLemma(Onchain(pp)[i].0, Onchain(pp)[i].1.s, H);
    }
    SumLemma(o.checks);
  }
}
lemma ReasonsNonEmpty(pp: Opt, lower: str -> str)
  requires !Acceptable(pp, lower)
  ensures |Reasons(pp, lower)| > 0
{
}
lemma MatchLemma(k: str, c: seq<(str, J)>, o: seq<(str, J)>)
  ensures MatchRules(MakeRow(k, c, o))
{
}
lemma CheckLemma(k: str, v: str, H: str -> str)
  ensures CheckOK(CheckOf(k, v, H), H)
{
  TrimOnce(v);
}
lemma TrimOnce(v: str)
  ensures true
{
}
lemma SumLemma(c: seq<Check>)
  ensures SumVerdict(c) == INCONSISTENT <==> exists x :: x in c && x.sum == Invalid
  ensures SumVerdict(c) == CONSISTENT <==> (exists x :: x in c && x.sum == Valid) && !(exists x :: x in c && x.sum == Invalid)
{
  assert AnyInvalid(c) <==> exists x :: x in c && x.sum == Invalid by {
    if exists x :: x in c && x.sum == Invalid { var x :| x in c && x.sum == Invalid; var i :| 0 <= i < |c| && c[i] == x; }
  }
  if exists x :: x in c && x.sum == Valid { var x :| x in c && x.sum == Valid; var i :| 0 <= i < |c| && c[i] == x; }
  if !AllNA(c) && !AnyInvalid(c) { var i :| 0 <= i < |c| && c[i].sum != NA; assert c[i] in c && c[i].sum == Valid; }
}

method AssertSpec(pp: Opt, lower: str -> str, H: str -> str)
{
  hide *;
  var o := TwinCompute(pp, lower, H);
  assert o.Threw? <==> ThrowsAt(pp, lower);
  assert o.Refusal? <==> !ThrowsAt(pp, lower) && !Acceptable(pp, lower);
  assert o.Refusal? ==> o.reasons == Reasons(pp, lower) && |o.reasons| > 0;
  assert o.Report? ==> Sorted(o.keys);
  assert o.Report? ==> forall k :: k in o.keys <==> k in KeysOf(Claimed(pp)) || k in KeysOf(Onchain(pp));
  assert o.Report? ==> |o.rows| == |o.keys| && forall i | 0 <= i < |o.rows| :: RowOK(o.rows[i], o.keys[i], Claimed(pp), Onchain(pp));
  assert o.Report? ==> forall i | 0 <= i < |o.rows| :: MatchRules(o.rows[i]);
  assert o.Report? ==> (o.entry == INDETERMINATE <==> forall i | 0 <= i < |o.rows| :: o.rows[i].hit.Nothing?);
  assert o.Report? ==> (o.entry == INCONSISTENT <==> exists i | 0 <= i < |o.rows| :: o.rows[i].hit == Just(false));
  assert o.Report? ==> ChecksOK(Onchain(pp), o.checks, H);
  assert o.Report? ==> forall x :: x in o.checks ==> CheckOK(x, H);
  assert o.Report? ==> (o.sum == INCONSISTENT <==> exists x :: x in o.checks && x.sum == Invalid);
  assert o.Report? ==> (o.sum == CONSISTENT <==> (exists x :: x in o.checks && x.sum == Valid) && !(exists x :: x in o.checks && x.sum == Invalid));
  assert o.Report? ==> (o.overall == CONSISTENT <==> o.entry == CONSISTENT && o.sum == CONSISTENT);
  assert o.Report? ==> (o.overall == INCONSISTENT <==> o.entry == INCONSISTENT || o.sum == INCONSISTENT);
  assert o.Report? ==> o.flags == Flags(o.entry, o.sum);
}

lemma ContainsSelf(t: str)
  ensures Contains(t, t)
{
  var i := 0;
  assert t[i..i + |t|] == t;
}

// Witnesses: concrete values, so the definitions cannot be emptied.
lemma Witnesses()
  ensures Less([97], [98]) && Less([], [97]) && !Less([97], [97]) && SortSet([[98], [97], [98]]) == [[97], [98]]
  ensures Shaped(seq(40, _ => 49)) && !Shaped(seq(39, _ => 49)) && HexText([48, 120, 97]) && !HexText([48, 120])
  ensures ValuesMatch(JNull, JNull) && !ValuesMatch(JNull, JStr([])) && ValuesMatch(JStr([48, 120, 65]), JStr([48, 120, 97])) && !ValuesMatch(JStr([65]), JStr([97]))
  ensures Checksum([97, 49], _ => [56, 48]) == [48, 120, 65, 49] && Checksum([97], _ => [55]) == [48, 120, 97]
  ensures Mixed([65, 97]) && !Mixed([65]) && !Mixed([97]) && AgentKey(U("Agent_ID")) && !AgentKey(U("agent"))
  ensures ValuesMatch(JStr(seq(40, _ => 97)), JStr(seq(40, _ => 65)))
  ensures Flags(CONSISTENT, INDETERMINATE)[1] == U("ERC8004_CHECKSUM_NOT_APPLICABLE")
  ensures !Filled(None) && !Filled(Some(JNull)) && !Filled(Some(JStr([32]))) && Filled(Some(JBool(false)))
{
  assert SortSet([[98]]) == [[98]];
  assert SortSet([[97], [98]]) == [[97], [98]] by { assert [[97], [98]][1..] == [[98]]; }
  assert [[98], [97], [98]][1..] == [[97], [98]];
  assert Trim([48, 120, 65]) == [48, 120, 65] && Trim([48, 120, 97]) == [48, 120, 97] && Trim([65]) == [65] && Trim([97]) == [97];
  assert Trim([32]) == [];
  assert LowerAscii([48, 120, 65]) == [48, 120, 97] == LowerAscii([48, 120, 97]);
  assert HexCh(65) && HexCh(97);
  assert [48, 120, 65][2..] == [65] && [48, 120, 97][2..] == [97];
  assert Checksum([97, 49], _ => [56, 48]) == [48, 120, 65, 49];
  assert [65, 97][0] == 65 && [65, 97][1] == 97;
  assert LowerAscii(U("Agent_ID")) == U("agent_id") by { assert U("Agent_ID") == [65, 103, 101, 110, 116, 95, 73, 68]; assert U("agent_id") == [97, 103, 101, 110, 116, 95, 105, 100]; }
  ContainsSelf(U("agent_id"));
  var la := seq(40, _ => 97);
  var ua := seq(40, _ => 65);
  assert la[0] == 97 && la[39] == 97 && ua[0] == 65 && ua[39] == 65;
  assert Trim(la) == la && Trim(ua) == ua;
  assert Shaped(la) && Shaped(ua);
  assert Strip(la) == la && Strip(ua) == ua;
  assert LowerAscii(la) == LowerAscii(ua);
  assert ToStr(JStr(la)) == la && ToStr(JStr(ua)) == ua;
  assert |U("agent")| == 5 && |LowerAscii(U("agent"))| == 5 && |U("agentid")| == 7 && |U("agent_id")| == 8 && |U("agent-id")| == 8;
}
