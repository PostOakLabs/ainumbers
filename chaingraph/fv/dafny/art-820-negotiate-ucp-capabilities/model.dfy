// art-820-negotiate-ucp-capabilities -- Dafny model of compute() output_payload.
// UCP capability negotiation: intersect by name, pick highest mutual dated version,
// apply extension parents and requires bounds, prune to a fixpoint, report findings.

datatype JVal =
  JNum(r: real, txt: string) | JNaN | JPosInf | JNegInf |
  JMissing | JNull | JStr(s: string) | JBool(b: bool) |
  JArr(xs: seq<JVal>) | JObj(keys: seq<string>, vals: seq<JVal>)

datatype OptStr = OSNone | OSSome(s: string)
datatype Finding = Finding(code: string, severity: string, path: string, message: string)
datatype Issue = Issue(code: string, path: string, message: string)
datatype Dropped = Dropped(name: string, reason: string)
datatype Agreed = Agreed(name: string, version: string)
datatype Binding = BindOk(prefix: string) | BindBad(reason: string)
datatype ProfileCheck = ProfileCheck(ok: bool, ucp: JVal, findings: seq<Finding>, issues: seq<Issue>)
datatype CapEntry = CapEntry(version: string, entry: JVal)
datatype NameRes = NameRes(name: string, hasOk: bool, entries: seq<CapEntry>, failure: OptStr, findings: seq<Finding>)
datatype WalkRes = WalkRes(seen: seq<string>, entries: seq<CapEntry>, broken: bool, failure: OptStr, findings: seq<Finding>)
datatype EntryCheck = ECOk | ECFail(code: string, message: string, structural: bool)
datatype UsableRes = UsableRes(names: seq<NameRes>, findings: seq<Finding>)
datatype OptNameRes = ONRNone | ONRSome(nr: NameRes)
datatype ParentRes = ParentRes(parents: seq<string>, findings: seq<Finding>)
datatype Active = Active(name: string, version: string, bizEntry: JVal, platEntry: JVal, parents: seq<string>, hasParents: bool)
datatype InitRes = InitRes(active: seq<Active>, dropped: seq<Dropped>, findings: seq<Finding>)
datatype PassRes = PassRes(active: seq<Active>, added: seq<Dropped>, changed: bool)
datatype PruneRes = PruneRes(active: seq<Active>, dropped: seq<Dropped>)
datatype ProtoState =
  PSRefused | PSNoOverlap | PSUnknownOffered(versions: seq<string>) |
  PSUnknownSelected(version: string) | PSSelected(version: string)
datatype Result = Result(
  verdict: string, protocolVersion: OptStr, primaryReason: string,
  agreed: seq<Agreed>, dropped: seq<Dropped>, findings: seq<Finding>, issues: seq<Issue>
)

function StrOf(v: JVal): string {
  if v.JStr? then v.s else ""
}

function FindKey(keys: seq<string>, vals: seq<JVal>, key: string): JVal
  decreases |keys|
{
  if |keys| == 0 || |vals| == 0 then JMissing
  else if keys[0] == key then vals[0]
  else FindKey(keys[1..], vals[1..], key)
}

function JGet(v: JVal, key: string): JVal {
  if v.JObj? then FindKey(v.keys, v.vals, key) else JMissing
}

function InList(xs: seq<string>, s: string): bool
  decreases |xs|
{
  if |xs| == 0 then false
  else if xs[0] == s then true
  else InList(xs[1..], s)
}

function JoinComma(xs: seq<string>): string
  decreases |xs|
{
  if |xs| == 0 then ""
  else if |xs| == 1 then xs[0]
  else xs[0] + ", " + JoinComma(xs[1..])
}

function StrLess(a: string, b: string): bool
  decreases |a| + |b|
{
  if |a| == 0 then |b| > 0
  else if |b| == 0 then false
  else if (a[0] as int) != (b[0] as int) then (a[0] as int) < (b[0] as int)
  else StrLess(a[1..], b[1..])
}

function StrLE(a: string, b: string): bool {
  !StrLess(b, a)
}

function IsDigit(c: char): bool {
  var x := c as int;
  48 <= x && x <= 57
}

function IsAlphaNum(c: char): bool {
  var x := c as int;
  (48 <= x && x <= 57) || (97 <= x && x <= 122)
}

function IsAlphaNumOrHyphen(c: char): bool {
  IsAlphaNum(c) || c == '-'
}

function StartsWithStr(s: string, pre: string): bool {
  |s| >= |pre| && s[..|pre|] == pre
}

function IsWellFormedDate(s: string): bool {
  if |s| != 10 then false
  else if !(IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) &&
    s[4] == '-' && IsDigit(s[5]) && IsDigit(s[6]) && s[7] == '-' &&
    IsDigit(s[8]) && IsDigit(s[9])) then false
  else
    var m := (s[5] as int - 48) * 10 + (s[6] as int - 48);
    var d := (s[8] as int - 48) * 10 + (s[9] as int - 48);
    1 <= m && m <= 12 && 1 <= d && d <= 31
}

function LowerChar(c: char): char {
  var x := c as int;
  if 65 <= x && x <= 90 then (x + 32) as char else c
}

function LowerAscii(s: string): string
  decreases |s|
{
  if |s| == 0 then ""
  else
    var h := LowerChar(s[0]);
    [h] + LowerAscii(s[1..])
}

function StripTrailingDot(s: string): string {
  if |s| > 0 && s[|s| - 1] == '.' then s[..|s| - 1] else s
}

function IsHttpsPrefix(s: string): bool {
  |s| >= 8 &&
    LowerChar(s[0]) == 'h' && LowerChar(s[1]) == 't' && LowerChar(s[2]) == 't' &&
    LowerChar(s[3]) == 'p' && LowerChar(s[4]) == 's' && s[5] == ':' &&
    s[6] == '/' && s[7] == '/'
}

function FirstStop(s: string, i: int): int
  requires 0 <= i <= |s|
  ensures var r := FirstStop(s, i); r == -1 || 0 <= r < |s|
  decreases |s| - i
{
  if i == |s| then -1
  else if s[i] == '/' || s[i] == '?' || s[i] == '#' then i
  else FirstStop(s, i + 1)
}

function ContainsChar(s: string, c: char): bool
  decreases |s|
{
  if |s| == 0 then false
  else if s[0] == c then true
  else ContainsChar(s[1..], c)
}

function LastColon(s: string, i: int): int
  requires -1 <= i < |s|
  ensures var r := LastColon(s, i); r == -1 || 0 <= r < |s|
  decreases i + 1
{
  if i < 0 then -1
  else if s[i] == ':' then i
  else LastColon(s, i - 1)
}

function MatchIpv4Group(s: string, i: int): int
  requires 0 <= i <= |s|
{
  if i < |s| && IsDigit(s[i]) then
    if i + 1 < |s| && IsDigit(s[i + 1]) then
      if i + 2 < |s| && IsDigit(s[i + 2]) then i + 3
      else i + 2
    else i + 1
  else -1
}

function MatchIpv4Rest(s: string, i: int, groups: int): bool
  requires 0 <= i <= |s|
  requires groups >= 1
  decreases groups
{
  if groups == 1 then
    var e := MatchIpv4Group(s, i);
    e == |s|
  else
    var e := MatchIpv4Group(s, i);
    if e == -1 || e >= |s| || s[e] != '.' then false
    else MatchIpv4Rest(s, e + 1, groups - 1)
}

function IsIpv4Like(s: string): bool {
  MatchIpv4Rest(s, 0, 4)
}

function NextDot(s: string, i: int): int
  requires 0 <= i <= |s|
  ensures var r := NextDot(s, i); r == -1 || i <= r < |s|
  decreases |s| - i
{
  if i == |s| then -1
  else if s[i] == '.' then i
  else NextDot(s, i + 1)
}

function SplitDots(s: string, start: int): seq<string>
  requires 0 <= start <= |s|
  decreases |s| - start
{
  var d := NextDot(s, start);
  if d == -1 then [s[start..]]
  else [s[start..d]] + SplitDots(s, d + 1)
}

function ReverseStrings(xs: seq<string>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then []
  else ReverseStrings(xs[1..]) + [xs[0]]
}

function JoinDot(xs: seq<string>): string
  decreases |xs|
{
  if |xs| == 0 then ""
  else if |xs| == 1 then xs[0]
  else xs[0] + "." + JoinDot(xs[1..])
}

function AllLabelMid(s: string, i: int): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| - 1 then true
  else IsAlphaNumOrHyphen(s[i]) && AllLabelMid(s, i + 1)
}

function LabelOk(l: string): bool {
  if |l| == 1 then IsAlphaNum(l[0])
  else if |l| >= 2 && |l| <= 63 then
    IsAlphaNum(l[0]) && IsAlphaNum(l[|l| - 1]) && AllLabelMid(l, 1)
  else false
}

function AllLabelsOk(xs: seq<string>): bool
  decreases |xs|
{
  if |xs| == 0 then true
  else LabelOk(xs[0]) && AllLabelsOk(xs[1..])
}

function AuthorityPrefix(url: JVal): Binding {
  if !(url.JStr? && |url.s| > 0) then BindBad("schema_url_not_a_string")
  else
    var s := url.s;
    if !IsHttpsPrefix(s) then BindBad("schema_url_not_https")
    else
      var rest0 := s[8..];
      var stop := FirstStop(rest0, 0);
      var rest1 := if stop == -1 then rest0 else rest0[..stop];
      if ContainsChar(rest1, '@') then BindBad("schema_url_userinfo")
      else if |rest1| > 0 && rest1[0] == '[' then BindBad("schema_url_ip_literal")
      else
        var colon := LastColon(rest1, |rest1| - 1);
        var rest2 := if colon == -1 then rest1 else rest1[..colon];
        var host := StripTrailingDot(LowerAscii(rest2));
        if |host| == 0 then BindBad("schema_url_empty_host")
        else if IsIpv4Like(host) then BindBad("schema_url_ip_literal")
        else
          var labels := SplitDots(host, 0);
          if |labels| < 2 then BindBad("schema_url_single_label_host")
          else if !AllLabelsOk(labels) then BindBad("schema_url_invalid_host_label")
          else BindOk(JoinDot(ReverseStrings(labels)))
}

function NamespaceBindingOk(name: string, prefix: string): bool {
  name == prefix || StartsWithStr(name, prefix + ".")
}

function InsertString(s: string, xs: seq<string>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then [s]
  else if StrLE(s, xs[0]) then [s] + xs
  else [xs[0]] + InsertString(s, xs[1..])
}

function SortStrings(xs: seq<string>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then []
  else InsertString(xs[0], SortStrings(xs[1..]))
}

function DedupSorted(xs: seq<string>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then []
  else if |xs| == 1 then [xs[0]]
  else if xs[0] == xs[1] then DedupSorted(xs[1..])
  else [xs[0]] + DedupSorted(xs[1..])
}

function UniqueSorted(xs: seq<string>): seq<string> {
  DedupSorted(SortStrings(xs))
}

function EntryKey(e: JVal): string {
  if e.JObj? then
    var v := JGet(e, "version");
    if v.JStr? && |v.s| > 0 then v.s else ""
  else ""
}

function InsertEntry(e: JVal, xs: seq<JVal>): seq<JVal>
  decreases |xs|
{
  if |xs| == 0 then [e]
  else if StrLE(EntryKey(e), EntryKey(xs[0])) then [e] + xs
  else [xs[0]] + InsertEntry(e, xs[1..])
}

function SortEntries(xs: seq<JVal>): seq<JVal>
  decreases |xs|
{
  if |xs| == 0 then []
  else InsertEntry(xs[0], SortEntries(xs[1..]))
}

function FirstBadKey(xs: seq<string>): OptStr
  decreases |xs|
{
  if |xs| == 0 then OSNone
  else if !IsWellFormedDate(xs[0]) then OSSome(xs[0])
  else FirstBadKey(xs[1..])
}

function ValidateProfile(side: string, profile: JVal): ProfileCheck {
  if !profile.JObj? then
    ProfileCheck(false, JMissing, [],
      [Issue("profile_not_an_object", side, side + " must be a JSON object")])
  else
    var ucp := JGet(profile, "ucp");
    if !ucp.JObj? then
      ProfileCheck(false, JMissing, [],
        [Issue("ucp_member_missing", side + ".ucp", "a UCP profile requires a ucp object member")])
    else if !JGet(ucp, "services").JObj? then
      ProfileCheck(false, JMissing, [],
        [Issue("ucp_member_not_an_object", side + ".ucp.services",
          "ucp.services must be present and an object (it may be empty)")])
    else if !JGet(ucp, "payment_handlers").JObj? then
      ProfileCheck(false, JMissing, [],
        [Issue("ucp_member_not_an_object", side + ".ucp.payment_handlers",
          "ucp.payment_handlers must be present and an object (it may be empty)")])
    else
      var ver := JGet(ucp, "version");
      if !(ver.JStr? && |ver.s| > 0) then
        ProfileCheck(false, JMissing, [],
          [Issue("ucp_version_missing", side + ".ucp.version",
            "ucp.version must be a non-empty string")])
      else if !IsWellFormedDate(ver.s) then
        ProfileCheck(false, JMissing, [],
          [Issue("version_not_well_formed", side + ".ucp.version",
            "ucp.version must be a dated release in YYYY-MM-DD format; non-date version strings must not be advertised")])
      else
        var sv := JGet(ucp, "supported_versions");
        if !sv.JMissing? && !sv.JObj? then
          ProfileCheck(false, JMissing, [],
            [Issue("supported_versions_not_an_object", side + ".ucp.supported_versions",
              "supported_versions must be an object mapping older protocol versions to leaf profile locations")])
        else
          var bad := if sv.JObj? then FirstBadKey(SortStrings(sv.keys)) else OSNone;
          if bad.OSSome? then
            ProfileCheck(false, JMissing, [],
              [Issue("version_not_well_formed", side + ".ucp.supported_versions." + bad.s,
                "supported_versions keys must be dated releases in YYYY-MM-DD format")])
          else
            var caps := JGet(ucp, "capabilities");
            if !caps.JMissing? && !caps.JObj? then
              ProfileCheck(false, JMissing, [],
                [Issue("capabilities_not_an_object", side + ".ucp.capabilities",
                  "ucp.capabilities must be an object mapping capability names to entry arrays")])
            else
              var pkeys := JGet(profile, "keys");
              var ukeys := JGet(ucp, "keys");
              var jwks := JGet(profile, "jwks");
              var f1 := if !pkeys.JMissing? && !pkeys.JArr? then
                [Finding("keys_not_canonical_jwk_set", "warning", side + ".keys",
                  "the canonical key field is a top-level keys array (JWK Set); this top-level keys member is not an array")]
                else [];
              var f2 := if !ukeys.JMissing? then
                [Finding("keys_outside_canonical_jwk_set", "warning", side + ".ucp.keys",
                  "keys carried inside ucp are not the canonical top-level keys JWK Set field")]
                else [];
              var f3 := if !jwks.JMissing? then
                [Finding("keys_outside_canonical_jwk_set", "warning", side + ".jwks",
                  "keys carried in a jwks member are not the canonical top-level keys JWK Set field")]
                else [];
              ProfileCheck(true, ucp, f1 + f2 + f3, [])
}

function SetFailure(cur: OptStr, code: string): OptStr {
  if cur.OSNone? then OSSome(code) else cur
}

function DupCheck(ev: string, seen: seq<string>): EntryCheck {
  if InList(seen, ev) then
    ECFail("duplicate_capability_version_conflict",
      "two entries declare version " + ev + "; the name is unusable in this profile", true)
  else ECOk
}

function CheckEntry(name: string, ucpVersion: string, e: JVal, seen: seq<string>): EntryCheck {
  if !e.JObj? then
    ECFail("capability_entry_malformed",
      "each capability entry must be an object carrying a version string", true)
  else
    var vv := JGet(e, "version");
    if !vv.JStr? || |vv.s| == 0 then
      ECFail("capability_entry_malformed",
        "each capability entry must be an object carrying a version string", true)
    else
      var ev := vv.s;
      if !IsWellFormedDate(ev) then
        ECFail("capability_version_not_well_formed",
          "capability entry versions must be dated releases in YYYY-MM-DD format", false)
      else if StartsWithStr(name, "dev.ucp.") && ev != ucpVersion then
        ECFail("dev_ucp_entry_version_mismatch",
          "a dev.ucp.* entry must declare the same version as the profile ucp.version; the entry is treated as not present", false)
      else
        var sch := JGet(e, "schema");
        if sch.JMissing? then DupCheck(ev, seen)
        else if !sch.JStr? || |sch.s| == 0 then
          ECFail("schema_url_not_a_string", "the schema member must be a URL string", false)
        else
          match AuthorityPrefix(sch)
          case BindBad(reason) =>
            ECFail("namespace_authority_binding_failed",
              "schema authority check failed (" + reason + "); the entity is treated as not present", false)
          case BindOk(prefix) =>
            if !NamespaceBindingOk(name, prefix) then
              ECFail("namespace_authority_binding_failed",
                "reversed schema host \"" + prefix + "\" is neither equal to nor a label-aligned prefix of the name \"" + name + "\"; the entity is treated as not present", false)
            else DupCheck(ev, seen)
}

function WalkEntriesRec(name: string, side: string, ucpVersion: string,
  ordered: seq<JVal>, seen: seq<string>, entries: seq<CapEntry>,
  broken: bool, failure: OptStr, fs: seq<Finding>): WalkRes
  decreases |ordered|
{
  if |ordered| == 0 then WalkRes(seen, entries, broken, failure, fs)
  else
    var e := ordered[0];
    var path := side + ".ucp.capabilities." + name;
    match CheckEntry(name, ucpVersion, e, seen)
    case ECOk =>
      var ev := StrOf(JGet(e, "version"));
      WalkEntriesRec(name, side, ucpVersion, ordered[1..], seen + [ev],
        entries + [CapEntry(ev, e)], broken, failure, fs)
    case ECFail(code, message, structural) =>
      var f := Finding(code, "error", path, message);
      WalkEntriesRec(name, side, ucpVersion, ordered[1..], seen, entries,
        if structural then true else broken, SetFailure(failure, code), fs + [f])
}

function UsableEntriesRec(side: string, ucp: JVal, keys: seq<string>, caps: JVal,
  accNames: seq<NameRes>, accFindings: seq<Finding>): UsableRes
  decreases |keys|
{
  if |keys| == 0 then UsableRes(accNames, accFindings)
  else
    var name := keys[0];
    var path := side + ".ucp.capabilities." + name;
    var ev := JGet(caps, name);
    if !ev.JArr? then
      var f := Finding("capability_entries_not_an_array", "error", path,
        "capability entries must be an array of version entries");
      var nr := NameRes(name, false, [], OSSome("capability_entries_not_an_array"), [f]);
      UsableEntriesRec(side, ucp, keys[1..], caps, accNames + [nr], accFindings + [f])
    else
      var ucpVersion := StrOf(JGet(ucp, "version"));
      var w := WalkEntriesRec(name, side, ucpVersion, SortEntries(ev.xs), [], [], false, OSNone, []);
      var nr := NameRes(name, !w.broken && |w.seen| > 0, w.entries, w.failure, w.findings);
      UsableEntriesRec(side, ucp, keys[1..], caps, accNames + [nr], accFindings + w.findings)
}

function UsableEntries(side: string, ucp: JVal): UsableRes {
  var caps := JGet(ucp, "capabilities");
  if !caps.JObj? then UsableRes([], [])
  else UsableEntriesRec(side, ucp, SortStrings(caps.keys), caps, [], [])
}

function FindNameRes(xs: seq<NameRes>, name: string): OptNameRes
  decreases |xs|
{
  if |xs| == 0 then ONRNone
  else if xs[0].name == name then ONRSome(xs[0])
  else FindNameRes(xs[1..], name)
}

function HasOk(us: UsableRes, name: string): bool {
  match FindNameRes(us.names, name)
  case ONRNone => false
  case ONRSome(nr) => nr.hasOk
}

function FailureOf(us: UsableRes, name: string): OptStr {
  match FindNameRes(us.names, name)
  case ONRNone => OSNone
  case ONRSome(nr) => nr.failure
}

function OkEntries(us: UsableRes, name: string): seq<CapEntry> {
  match FindNameRes(us.names, name)
  case ONRNone => []
  case ONRSome(nr) => if nr.hasOk then nr.entries else []
}

function NamePresent(nr: NameRes): bool {
  nr.hasOk || nr.failure.OSSome?
}

function PresentNames(xs: seq<NameRes>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then []
  else if NamePresent(xs[0]) then [xs[0].name] + PresentNames(xs[1..])
  else PresentNames(xs[1..])
}

function AllNamesOf(bu: UsableRes, pu: UsableRes): seq<string> {
  UniqueSorted(PresentNames(bu.names) + PresentNames(pu.names))
}

function HasEntryVersion(es: seq<CapEntry>, v: string): bool
  decreases |es|
{
  if |es| == 0 then false
  else if es[0].version == v then true
  else HasEntryVersion(es[1..], v)
}

function LastMutual(esB: seq<CapEntry>, esP: seq<CapEntry>): OptStr
  decreases |esB|
{
  if |esB| == 0 then OSNone
  else
    var rest := LastMutual(esB[1..], esP);
    if rest.OSSome? then rest
    else if HasEntryVersion(esP, esB[0].version) then OSSome(esB[0].version)
    else OSNone
}

function GetEntry(es: seq<CapEntry>, v: string): JVal
  decreases |es|
{
  if |es| == 0 then JMissing
  else if es[0].version == v then es[0].entry
  else GetEntry(es[1..], v)
}

function ArrExtends(xs: seq<JVal>, path: string): ParentRes
  decreases |xs|
{
  if |xs| == 0 then ParentRes([], [])
  else
    var h := xs[0];
    var rest := ArrExtends(xs[1..], path);
    if h.JStr? && |h.s| > 0 then
      ParentRes([h.s] + rest.parents, rest.findings)
    else
      ParentRes(rest.parents,
        [Finding("extends_malformed", "warning", path,
          "an extends member must be a non-empty capability name or an array of them")] + rest.findings)
}

function ExtendsOne(entry: JVal, path: string): ParentRes {
  var ex := JGet(entry, "extends");
  if ex.JMissing? then ParentRes([], [])
  else if ex.JStr? then
    if |ex.s| > 0 then ParentRes([ex.s], [])
    else ParentRes([], [Finding("extends_malformed", "warning", path,
      "an extends member must be a non-empty capability name or an array of them")])
  else if ex.JArr? then ArrExtends(ex.xs, path)
  else ParentRes([], [Finding("extends_malformed", "warning", path,
    "an extends member must be a non-empty capability name or an array of them")])
}

function ParentNames(name: string, bizEntry: JVal, platEntry: JVal): ParentRes {
  var a := ExtendsOne(bizEntry, "business_profile.ucp.capabilities." + name);
  var b := ExtendsOne(platEntry, "platform_profile.ucp.capabilities." + name);
  ParentRes(a.parents + b.parents, a.findings + b.findings)
}

function MinFailure(fb: OptStr, fp: OptStr): string {
  if fb.OSSome? && fp.OSSome? then
    if StrLE(fb.s, fp.s) then fb.s else fp.s
  else if fb.OSSome? then fb.s
  else if fp.OSSome? then fp.s
  else ""
}

function BuildActiveRec(names: seq<string>, bu: UsableRes, pu: UsableRes,
  accActive: seq<Active>, accDropped: seq<Dropped>, accFindings: seq<Finding>): InitRes
  decreases |names|
{
  if |names| == 0 then InitRes(accActive, accDropped, accFindings)
  else
    var name := names[0];
    var bOk := HasOk(bu, name);
    var pOk := HasOk(pu, name);
    if bOk && pOk then
      var eb := OkEntries(bu, name);
      var ep := OkEntries(pu, name);
      match LastMutual(eb, ep)
      case OSNone =>
        BuildActiveRec(names[1..], bu, pu, accActive,
          accDropped + [Dropped(name, "no_common_version")], accFindings)
      case OSSome(v) =>
        var be := GetEntry(eb, v);
        var pe := GetEntry(ep, v);
        var pr := ParentNames(name, be, pe);
        var act := Active(name, v, be, pe, pr.parents, |pr.parents| > 0);
        BuildActiveRec(names[1..], bu, pu, accActive + [act],
          accDropped, accFindings + pr.findings)
    else if bOk || pOk then
      var fail := if bOk then FailureOf(pu, name) else FailureOf(bu, name);
      var reason := if fail.OSSome? then fail.s else "only_in_one_profile";
      BuildActiveRec(names[1..], bu, pu, accActive,
        accDropped + [Dropped(name, reason)], accFindings)
    else
      var reason := MinFailure(FailureOf(bu, name), FailureOf(pu, name));
      BuildActiveRec(names[1..], bu, pu, accActive,
        accDropped + [Dropped(name, reason)], accFindings)
}

function ActiveNames(xs: seq<Active>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then []
  else [xs[0].name] + ActiveNames(xs[1..])
}

function ActiveHas(xs: seq<Active>, name: string): bool
  decreases |xs|
{
  if |xs| == 0 then false
  else if xs[0].name == name then true
  else ActiveHas(xs[1..], name)
}

function ActiveVersion(xs: seq<Active>, name: string): string
  decreases |xs|
{
  if |xs| == 0 then ""
  else if xs[0].name == name then xs[0].version
  else ActiveVersion(xs[1..], name)
}

function RemoveActive(xs: seq<Active>, name: string): seq<Active>
  decreases |xs|
{
  if |xs| == 0 then []
  else if xs[0].name == name then xs[1..]
  else [xs[0]] + RemoveActive(xs[1..], name)
}

function BoundViolates(v: JVal, s: string, isMin: bool): bool {
  if v.JMissing? then false
  else if !v.JStr? then true
  else if !IsWellFormedDate(v.s) then true
  else if isMin then StrLess(s, v.s) else StrLess(v.s, s)
}

function RequiresCapsLoop(rc: JVal, keys: seq<string>, active: seq<Active>): bool
  decreases |keys|
{
  if |keys| == 0 then false
  else
    var target := keys[0];
    var bound := JGet(rc, target);
    if !bound.JObj? then true
    else if !ActiveHas(active, target) then true
    else
      var tv := ActiveVersion(active, target);
      if BoundViolates(JGet(bound, "min"), tv, true) ||
        BoundViolates(JGet(bound, "max"), tv, false) then true
      else RequiresCapsLoop(rc, keys[1..], active)
}

function CheckReqCaps(req: JVal, active: seq<Active>): OptStr {
  var rc := JGet(req, "capabilities");
  if rc.JMissing? then OSNone
  else if !rc.JObj? then OSSome("requires_capability_violation")
  else if RequiresCapsLoop(rc, SortStrings(rc.keys), active) then
    OSSome("requires_capability_violation")
  else OSNone
}

function RequiresOne(req: JVal, protocolVersion: string, active: seq<Active>): OptStr {
  if !req.JObj? then OSSome("requires_malformed")
  else
    var rp := JGet(req, "protocol");
    if !rp.JMissing? then
      if !rp.JObj? then OSSome("requires_protocol_violation")
      else if BoundViolates(JGet(rp, "min"), protocolVersion, true) ||
        BoundViolates(JGet(rp, "max"), protocolVersion, false) then
        OSSome("requires_protocol_violation")
      else CheckReqCaps(req, active)
    else CheckReqCaps(req, active)
}

function RequiresPair(act: Active, protocolVersion: string, active: seq<Active>): OptStr {
  var r1 := JGet(act.bizEntry, "requires");
  var v1 := if r1.JMissing? then OSNone else RequiresOne(r1, protocolVersion, active);
  if v1.OSSome? then v1
  else
    var r2 := JGet(act.platEntry, "requires");
    if r2.JMissing? then OSNone else RequiresOne(r2, protocolVersion, active)
}

function AnyParentIn(ps: seq<string>, names: seq<string>): bool
  decreases |ps|
{
  if |ps| == 0 then false
  else InList(names, ps[0]) || AnyParentIn(ps[1..], names)
}

function ParentPassRec(xs: seq<Active>, startNames: seq<string>,
  kept: seq<Active>, added: seq<Dropped>): PassRes
  decreases |xs|
{
  if |xs| == 0 then PassRes(kept, added, |added| > 0)
  else
    var a := xs[0];
    if a.hasParents && !AnyParentIn(a.parents, startNames) then
      ParentPassRec(xs[1..], startNames, kept,
        added + [Dropped(a.name, "orphaned_extension")])
    else
      ParentPassRec(xs[1..], startNames, kept + [a], added)
}

function RequiresPassRec(snapshot: seq<Active>, current: seq<Active>,
  protocolVersion: string, added: seq<Dropped>): PassRes
  decreases |snapshot|
{
  if |snapshot| == 0 then PassRes(current, added, |added| > 0)
  else
    var a := snapshot[0];
    var violation := RequiresPair(a, protocolVersion, current);
    if violation.OSSome? then
      RequiresPassRec(snapshot[1..], RemoveActive(current, a.name), protocolVersion,
        added + [Dropped(a.name, violation.s)])
    else
      RequiresPassRec(snapshot[1..], current, protocolVersion, added)
}

function PruneLoop(active: seq<Active>, protocolVersion: string, fuel: nat): PruneRes
  decreases fuel
{
  if fuel == 0 then PruneRes(active, [])
  else
    var startNames := ActiveNames(active);
    var pp := ParentPassRec(active, startNames, [], []);
    if pp.changed then
      var rest := PruneLoop(pp.active, protocolVersion, fuel - 1);
      PruneRes(rest.active, pp.added + rest.dropped)
    else
      var rp := RequiresPassRec(pp.active, pp.active, protocolVersion, []);
      if rp.changed then
        var rest := PruneLoop(rp.active, protocolVersion, fuel - 1);
        PruneRes(rest.active, rp.added + rest.dropped)
      else PruneRes(pp.active, [])
}

function ActiveAgreed(xs: seq<Active>): seq<Agreed>
  decreases |xs|
{
  if |xs| == 0 then []
  else [Agreed(xs[0].name, xs[0].version)] + ActiveAgreed(xs[1..])
}

function ValBiz(inp: JVal): ProfileCheck {
  ValidateProfile("business_profile", JGet(inp, "business_profile"))
}

function ValPlat(inp: JVal): ProfileCheck {
  ValidateProfile("platform_profile", JGet(inp, "platform_profile"))
}

function IssuesRule(inp: JVal): seq<Issue> {
  ValBiz(inp).issues + ValPlat(inp).issues
}

function Refused(inp: JVal): bool {
  |IssuesRule(inp)| > 0
}

function OfferedOf(ucp: JVal): seq<string> {
  var v := StrOf(JGet(ucp, "version"));
  var sv := JGet(ucp, "supported_versions");
  if sv.JObj? then [v] + sv.keys else [v]
}

function FilterMutual(cands: seq<string>, bo: seq<string>, po: seq<string>): seq<string>
  decreases |cands|
{
  if |cands| == 0 then []
  else if InList(bo, cands[0]) && InList(po, cands[0]) then
    [cands[0]] + FilterMutual(cands[1..], bo, po)
  else FilterMutual(cands[1..], bo, po)
}

function IsKnownVersion(s: string): bool {
  s == "2026-01-11" || s == "2026-01-23" || s == "2026-04-08" || s == "2026-08-25"
}

function FilterUnknown(xs: seq<string>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then []
  else if IsWellFormedDate(xs[0]) && !IsKnownVersion(xs[0]) then
    [xs[0]] + FilterUnknown(xs[1..])
  else FilterUnknown(xs[1..])
}

function ProtoStateOf(inp: JVal): ProtoState {
  if Refused(inp) then PSRefused
  else
    var bo := OfferedOf(ValBiz(inp).ucp);
    var po := OfferedOf(ValPlat(inp).ucp);
    var mutual := FilterMutual(UniqueSorted(bo + po), bo, po);
    if |mutual| == 0 then
      var unk := FilterUnknown(UniqueSorted(bo + po));
      if |unk| > 0 then PSUnknownOffered(unk) else PSNoOverlap
    else
      var sel := mutual[|mutual| - 1];
      if !IsKnownVersion(sel) then PSUnknownSelected(sel)
      else PSSelected(sel)
}

function InitFor(inp: JVal): InitRes {
  var bu := UsableEntries("business_profile", ValBiz(inp).ucp);
  var pu := UsableEntries("platform_profile", ValPlat(inp).ucp);
  BuildActiveRec(AllNamesOf(bu, pu), bu, pu, [], [], [])
}

function ProtocolRule(inp: JVal): OptStr {
  if Refused(inp) then OSNone
  else
    match ProtoStateOf(inp)
    case PSSelected(v) => OSSome(v)
    case _ => OSNone
}

function VerdictRule(inp: JVal): string {
  if Refused(inp) then "INDETERMINATE"
  else
    match ProtoStateOf(inp)
    case PSUnknownOffered(_) => "INDETERMINATE"
    case PSUnknownSelected(_) => "INDETERMINATE"
    case PSNoOverlap => "NO_COMMON_CAPABILITY"
    case PSSelected(v) =>
      var init := InitFor(inp);
      var pr := PruneLoop(init.active, v, |init.active| + 1);
      if |pr.active| == 0 then "NO_COMMON_CAPABILITY" else "AGREED"
    case PSRefused => "INDETERMINATE"
}

function ReasonRule(inp: JVal): string {
  if Refused(inp) then "input_refused"
  else
    match ProtoStateOf(inp)
    case PSUnknownOffered(_) => "unknown_protocol_version_offered"
    case PSUnknownSelected(_) => "unknown_protocol_version_selected"
    case PSNoOverlap => "protocol_version_no_overlap"
    case PSSelected(v) =>
      var init := InitFor(inp);
      var pr := PruneLoop(init.active, v, |init.active| + 1);
      if |pr.active| == 0 then
        if |init.dropped| + |pr.dropped| > 0 then "capability_intersection_empty"
        else "no_capabilities_advertised"
      else "capabilities_agreed"
    case PSRefused => "input_refused"
}

function DroppedRule(inp: JVal): seq<Dropped> {
  if Refused(inp) then []
  else
    match ProtoStateOf(inp)
    case PSSelected(v) =>
      var init := InitFor(inp);
      var pr := PruneLoop(init.active, v, |init.active| + 1);
      init.dropped + pr.dropped
    case _ => []
}

function AgreedRule(inp: JVal): seq<Agreed> {
  if Refused(inp) then []
  else
    match ProtoStateOf(inp)
    case PSSelected(v) =>
      var init := InitFor(inp);
      var pr := PruneLoop(init.active, v, |init.active| + 1);
      if |pr.active| == 0 then [] else ActiveAgreed(pr.active)
    case _ => []
}

function FindingsRule(inp: JVal): seq<Finding> {
  var base := ValBiz(inp).findings + ValPlat(inp).findings;
  if Refused(inp) then base
  else
    match ProtoStateOf(inp)
    case PSUnknownOffered(unk) =>
      base + [Finding("unknown_protocol_version", "warning", "policy_parameters",
        "offered protocol version(s) " + JoinComma(unk) + " are not releases this kernel has semantics for")]
    case PSUnknownSelected(sel) =>
      base + [Finding("unknown_protocol_version", "warning", "policy_parameters",
        "selected protocol version " + sel + " is not a release this kernel has semantics for")]
    case PSNoOverlap => base
    case PSSelected(_) =>
      var bu := UsableEntries("business_profile", ValBiz(inp).ucp);
      var pu := UsableEntries("platform_profile", ValPlat(inp).ucp);
      var init := BuildActiveRec(AllNamesOf(bu, pu), bu, pu, [], [], []);
      base + bu.findings + pu.findings + init.findings
    case PSRefused => base
}

method TwinCompute(inp: JVal) returns (o: Result)
  ensures o.verdict == VerdictRule(inp)
  ensures o.protocolVersion == ProtocolRule(inp)
  ensures o.primaryReason == ReasonRule(inp)
  ensures o.agreed == AgreedRule(inp)
  ensures |o.dropped| == |DroppedRule(inp)|
  ensures forall k :: 0 <= k < |o.dropped| && k < |DroppedRule(inp)| ==> o.dropped[k].name == DroppedRule(inp)[k].name
  ensures forall k :: 0 <= k < |o.dropped| && k < |DroppedRule(inp)| ==> o.dropped[k].reason == DroppedRule(inp)[k].reason
  ensures |o.findings| == |FindingsRule(inp)|
  ensures forall k :: 0 <= k < |o.findings| && k < |FindingsRule(inp)| ==> o.findings[k].code == FindingsRule(inp)[k].code
  ensures forall k :: 0 <= k < |o.findings| && k < |FindingsRule(inp)| ==> o.findings[k].severity == FindingsRule(inp)[k].severity
  ensures forall k :: 0 <= k < |o.findings| && k < |FindingsRule(inp)| ==> o.findings[k].path == FindingsRule(inp)[k].path
  ensures forall k :: 0 <= k < |o.findings| && k < |FindingsRule(inp)| ==> o.findings[k].message == FindingsRule(inp)[k].message
  ensures |o.issues| == |IssuesRule(inp)|
  ensures forall k :: 0 <= k < |o.issues| && k < |IssuesRule(inp)| ==> o.issues[k].code == IssuesRule(inp)[k].code
  ensures forall k :: 0 <= k < |o.issues| && k < |IssuesRule(inp)| ==> o.issues[k].path == IssuesRule(inp)[k].path
  ensures forall k :: 0 <= k < |o.issues| && k < |IssuesRule(inp)| ==> o.issues[k].message == IssuesRule(inp)[k].message
{
  o := Result(
    VerdictRule(inp),
    ProtocolRule(inp),
    ReasonRule(inp),
    AgreedRule(inp),
    DroppedRule(inp),
    FindingsRule(inp),
    IssuesRule(inp)
  );
}

method TwinComputeFull(inp: JVal) returns (o: Result) {
  o := TwinCompute(inp);
}

method AssertSpec(inp: JVal) {
  hide *;
  var o := TwinCompute(inp);
  assert o.verdict == VerdictRule(inp);
  assert o.protocolVersion == ProtocolRule(inp);
  assert o.primaryReason == ReasonRule(inp);
  assert o.agreed == AgreedRule(inp);
  assert |o.dropped| == |DroppedRule(inp)|;
  assert forall k :: 0 <= k < |o.dropped| && k < |DroppedRule(inp)| ==> o.dropped[k].name == DroppedRule(inp)[k].name;
  assert forall k :: 0 <= k < |o.dropped| && k < |DroppedRule(inp)| ==> o.dropped[k].reason == DroppedRule(inp)[k].reason;
  assert |o.findings| == |FindingsRule(inp)|;
  assert forall k :: 0 <= k < |o.findings| && k < |FindingsRule(inp)| ==> o.findings[k].code == FindingsRule(inp)[k].code;
  assert forall k :: 0 <= k < |o.findings| && k < |FindingsRule(inp)| ==> o.findings[k].severity == FindingsRule(inp)[k].severity;
  assert forall k :: 0 <= k < |o.findings| && k < |FindingsRule(inp)| ==> o.findings[k].path == FindingsRule(inp)[k].path;
  assert forall k :: 0 <= k < |o.findings| && k < |FindingsRule(inp)| ==> o.findings[k].message == FindingsRule(inp)[k].message;
  assert |o.issues| == |IssuesRule(inp)|;
  assert forall k :: 0 <= k < |o.issues| && k < |IssuesRule(inp)| ==> o.issues[k].code == IssuesRule(inp)[k].code;
  assert forall k :: 0 <= k < |o.issues| && k < |IssuesRule(inp)| ==> o.issues[k].path == IssuesRule(inp)[k].path;
  assert forall k :: 0 <= k < |o.issues| && k < |IssuesRule(inp)| ==> o.issues[k].message == IssuesRule(inp)[k].message;
}

function EmptyObj(): JVal {
  JObj([], [])
}

function UcpBase(version: string, caps: JVal): JVal {
  JObj(["version", "services", "payment_handlers", "capabilities"],
    [JStr(version), EmptyObj(), EmptyObj(), caps])
}

function ProfileOf(ucp: JVal): JVal {
  JObj(["ucp"], [ucp])
}

function BasicInput(): JVal {
  var caps := JObj(["dev.ucp.shopping.checkout"],
    [JArr([JObj(["version"], [JStr("2026-08-25")])])]);
  var ucp := UcpBase("2026-08-25", caps);
  JObj(["business_profile", "platform_profile"], [ProfileOf(ucp), ProfileOf(ucp)])
}

function UnknownInput(): JVal {
  var u1 := JObj(["version", "services", "payment_handlers"],
    [JStr("2026-08-25"), EmptyObj(), EmptyObj()]);
  var u2 := JObj(["version", "services", "payment_handlers"],
    [JStr("2027-03-01"), EmptyObj(), EmptyObj()]);
  JObj(["business_profile", "platform_profile"], [ProfileOf(u1), ProfileOf(u2)])
}

lemma ExampleBasicAgreement()
  ensures VerdictRule(BasicInput()) == "AGREED"
  ensures ProtocolRule(BasicInput()) == OSSome("2026-08-25")
  ensures ReasonRule(BasicInput()) == "capabilities_agreed"
  ensures AgreedRule(BasicInput()) == [Agreed("dev.ucp.shopping.checkout", "2026-08-25")]
  ensures DroppedRule(BasicInput()) == []
  ensures FindingsRule(BasicInput()) == []
  ensures IssuesRule(BasicInput()) == []
{
  var b := BasicInput();
  var caps := JObj(["dev.ucp.shopping.checkout"],
    [JArr([JObj(["version"], [JStr("2026-08-25")])])]);
  var u := UcpBase("2026-08-25", caps);
  assert JGet(b, "business_profile") == ProfileOf(u);
  assert JGet(b, "platform_profile") == ProfileOf(u);
  assert JGet(ProfileOf(u), "ucp") == u;
  assert JGet(u, "services") == EmptyObj();
  assert JGet(u, "payment_handlers") == EmptyObj();
  assert JGet(u, "version") == JStr("2026-08-25");
  assert JGet(u, "supported_versions") == JMissing;
  assert ValBiz(b) == ProfileCheck(true, u, [], []);
  assert ValPlat(b) == ProfileCheck(true, u, [], []);
  assert IssuesRule(b) == [];
  assert !Refused(b);
  assert OfferedOf(u) == ["2026-08-25"];
  assert SortStrings(["2026-08-25", "2026-08-25"]) == ["2026-08-25", "2026-08-25"];
  assert DedupSorted(["2026-08-25", "2026-08-25"]) == ["2026-08-25"];
  assert UniqueSorted(["2026-08-25", "2026-08-25"]) == ["2026-08-25"];
  assert FilterMutual(["2026-08-25"], ["2026-08-25"], ["2026-08-25"]) == ["2026-08-25"];
  assert ProtoStateOf(b) == PSSelected("2026-08-25");
  assert SortEntries([JObj(["version"], [JStr("2026-08-25")])]) ==
    [JObj(["version"], [JStr("2026-08-25")])];
  assert CheckEntry("dev.ucp.shopping.checkout", "2026-08-25",
    JObj(["version"], [JStr("2026-08-25")]), []) == ECOk;
  assert WalkEntriesRec("dev.ucp.shopping.checkout", "business_profile", "2026-08-25",
    [JObj(["version"], [JStr("2026-08-25")])], [], [], false, OSNone, []) ==
    WalkRes(["2026-08-25"],
      [CapEntry("2026-08-25", JObj(["version"], [JStr("2026-08-25")]))], false, OSNone, []);
  var bu := UsableEntries("business_profile", u);
  var pu := UsableEntries("platform_profile", u);
  assert bu == UsableRes([NameRes("dev.ucp.shopping.checkout", true,
    [CapEntry("2026-08-25", JObj(["version"], [JStr("2026-08-25")]))], OSNone, [])], []);
  assert pu == bu;
  assert PresentNames(bu.names) == ["dev.ucp.shopping.checkout"];
  assert SortStrings(["dev.ucp.shopping.checkout", "dev.ucp.shopping.checkout"]) ==
    ["dev.ucp.shopping.checkout", "dev.ucp.shopping.checkout"];
  assert DedupSorted(["dev.ucp.shopping.checkout", "dev.ucp.shopping.checkout"]) ==
    ["dev.ucp.shopping.checkout"];
  assert AllNamesOf(bu, pu) == ["dev.ucp.shopping.checkout"];
  assert InitFor(b).active ==
    [Active("dev.ucp.shopping.checkout", "2026-08-25",
      JObj(["version"], [JStr("2026-08-25")]),
      JObj(["version"], [JStr("2026-08-25")]), [], false)];
  assert InitFor(b).dropped == [];
  assert ActiveNames(InitFor(b).active) == ["dev.ucp.shopping.checkout"];
  assert ParentPassRec(InitFor(b).active, ["dev.ucp.shopping.checkout"], [], []) ==
    PassRes(InitFor(b).active, [], false);
  assert RequiresPassRec(InitFor(b).active, InitFor(b).active, "2026-08-25", []) ==
    PassRes(InitFor(b).active, [], false);
  assert PruneLoop(InitFor(b).active, "2026-08-25", 2) ==
    PruneRes(InitFor(b).active, []);
  assert AgreedRule(b) == [Agreed("dev.ucp.shopping.checkout", "2026-08-25")];
}

lemma ExampleUnknownOffered()
  ensures VerdictRule(UnknownInput()) == "INDETERMINATE"
  ensures ProtocolRule(UnknownInput()) == OSNone
  ensures ReasonRule(UnknownInput()) == "unknown_protocol_version_offered"
  ensures AgreedRule(UnknownInput()) == []
  ensures DroppedRule(UnknownInput()) == []
  ensures |FindingsRule(UnknownInput())| == 1
  ensures FindingsRule(UnknownInput())[0].code == "unknown_protocol_version"
  ensures FindingsRule(UnknownInput())[0].message ==
    "offered protocol version(s) " + "2027-03-01" + " are not releases this kernel has semantics for"
  ensures IssuesRule(UnknownInput()) == []
{
  var b := UnknownInput();
  var u1 := JObj(["version", "services", "payment_handlers"],
    [JStr("2026-08-25"), EmptyObj(), EmptyObj()]);
  var u2 := JObj(["version", "services", "payment_handlers"],
    [JStr("2027-03-01"), EmptyObj(), EmptyObj()]);
  assert JGet(b, "business_profile") == ProfileOf(u1);
  assert JGet(b, "platform_profile") == ProfileOf(u2);
  assert JGet(u1, "supported_versions") == JMissing;
  assert JGet(u2, "supported_versions") == JMissing;
  assert JGet(u1, "capabilities") == JMissing;
  assert JGet(u2, "capabilities") == JMissing;
  assert ValBiz(b).ok;
  assert ValPlat(b).ok;
  assert ValBiz(b).findings == [];
  assert ValPlat(b).findings == [];
  assert IssuesRule(b) == [];
  assert !Refused(b);
  assert ValBiz(b).ucp == u1;
  assert ValPlat(b).ucp == u2;
  assert OfferedOf(u1) == ["2026-08-25"];
  assert OfferedOf(u2) == ["2027-03-01"];
  assert SortStrings(["2026-08-25", "2027-03-01"]) == ["2026-08-25", "2027-03-01"];
  assert UniqueSorted(["2026-08-25", "2027-03-01"]) == ["2026-08-25", "2027-03-01"];
  assert FilterMutual(["2026-08-25", "2027-03-01"], ["2026-08-25"], ["2027-03-01"]) == [];
  assert FilterUnknown(["2026-08-25", "2027-03-01"]) == ["2027-03-01"];
  assert ProtoStateOf(b) == PSUnknownOffered(["2027-03-01"]);
  assert JoinComma(["2027-03-01"]) == "2027-03-01";
  assert ValBiz(b).findings + ValPlat(b).findings == [];
  assert |FindingsRule(b)| == 1;
  assert FindingsRule(b)[0].code == "unknown_protocol_version";
  assert FindingsRule(b)[0].severity == "warning";
  assert FindingsRule(b)[0].path == "policy_parameters";
  assert FindingsRule(b)[0].message ==
    "offered protocol version(s) " + "2027-03-01" + " are not releases this kernel has semantics for";
}
