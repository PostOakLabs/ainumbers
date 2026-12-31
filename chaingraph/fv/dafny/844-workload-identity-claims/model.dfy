// Target: 844-workload-identity-claims
// Row: DAFNY-HY4-PASTE-641 (Hy4 Dafny repair pass, 2026-12-13)
//
// Model of compute(pp)'s output_payload over exact values: ints, bools and
// seq<char> only. There is no float arithmetic in the kernel, so no real and
// no tolerance is needed.
//
// The raw JSON inputs are modelled as JVal trees (JObj, JArr, JStr, JInt,
// JBool, JNull). TwinComputeFull takes the raw subject claims, the raw
// exchanged claims and the raw policy, performs every scan, comparison,
// lookup and decision itself, and calls TwinCompute with the decided values.
// TwinCompute returns the output record and derives the verdict and warnings
// from the three finding lists. The driver converts JSON only and evaluates
// nothing.
//
// Scope notes:
//  - compliance_flags lives outside output_payload and is not twin-compared.
//  - buildArtifact, execution_hash and chain metadata are outside compute(pp).
//  - The refused branch of the kernel omits exchange_checked; the model
//    represents that omission as NoBool and includes the flag otherwise.
//  - The kernel echoes no claim value, so there is no presentation text to
//    model beyond the verdict, codes and finding strings.
//  - A JSON null and a missing key are distinguishable in the raw tree, but
//    every null in a typed slot is refused by scanClaims, so the computed
//    path never observes one.

datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptInt = NoInt | HasInt(x: int)
datatype OptBool = NoBool | BoolVal(b: bool)
datatype OptActor = NoActor | ActorObj(sub: seq<char>, act: OptActor)
datatype OptSeq = NoSeq | SeqOf(xs: seq<seq<char>>)
datatype ScopeRes = NoScope | BadScope | GoodScope(xs: seq<seq<char>>)
datatype WalkRes = WalkRes(depth: int, bad: bool)
datatype Lint = Lint(outside: seq<seq<char>>, indet: seq<seq<char>>)

datatype Out = Out(
  verdict: seq<char>,
  refusal_codes: seq<seq<char>>,
  outside_findings: seq<seq<char>>,
  indeterminate_findings: seq<seq<char>>,
  exchange_checked: OptBool,
  signature_verified: bool,
  warnings: seq<seq<char>>
)

datatype JVal = JNull | JBool(bool) | JInt(int) | JDec(seq<char>) | JStr(seq<char>) | JArr(seq<JVal>) | JObj(seq<JPair>)
datatype JPair = JPair(k: seq<char>, v: JVal)

const MAX_STRING: int := 256
const MAX_ITEMS: int := 64
const MAX_ACT_WALK: int := 32

// ---- JVal accessors ----

function IsJNull(v: JVal): bool
{
  match v
  {
    case JNull => true
    case _ => false
  }
}

function IsJBool(v: JVal): bool
{
  match v
  {
    case JBool(_) => true
    case _ => false
  }
}

function IsJInt(v: JVal): bool
{
  match v
  {
    case JInt(_) => true
    case _ => false
  }
}

function IsJStr(v: JVal): bool
{
  match v
  {
    case JStr(_) => true
    case _ => false
  }
}

function IsJArr(v: JVal): bool
{
  match v
  {
    case JArr(_) => true
    case _ => false
  }
}

function IsJObj(v: JVal): bool
{
  match v
  {
    case JObj(_) => true
    case _ => false
  }
}

function BoolValOf(v: JVal): bool
{
  match v
  {
    case JBool(b) => b
    case _ => false
  }
}

function IntValOf(v: JVal): int
{
  match v
  {
    case JInt(n) => n
    case _ => 0
  }
}

function StrValOf(v: JVal): seq<char>
{
  match v
  {
    case JStr(s) => s
    case _ => ""
  }
}

function ArrValOf(v: JVal): seq<JVal>
{
  match v
  {
    case JArr(a) => a
    case _ => []
  }
}

function ObjPairsOf(v: JVal): seq<JPair>
{
  match v
  {
    case JObj(p) => p
    case _ => []
  }
}

function FieldL(ps: seq<JPair>, k: seq<char>): JVal
  decreases |ps|
{
  if |ps| == 0 then JNull
  else if ps[0].k == k then ps[0].v
  else FieldL(ps[1..], k)
}

function Field(p: JVal, k: seq<char>): JVal
{
  FieldL(ObjPairsOf(p), k)
}

function HasKeyL(ps: seq<JPair>, k: seq<char>): bool
  decreases |ps|
{
  if |ps| == 0 then false
  else if ps[0].k == k then true
  else HasKeyL(ps[1..], k)
}

function HasKey(p: JVal, k: seq<char>): bool
{
  HasKeyL(ObjPairsOf(p), k)
}

function ContainsChar(s: seq<char>, c: char): bool
  decreases |s|
{
  if |s| == 0 then false else s[0] == c || ContainsChar(s[1..], c)
}

function ContainsStr(xs: seq<seq<char>>, x: seq<char>): bool
  decreases |xs|
{
  if |xs| == 0 then false else xs[0] == x || ContainsStr(xs[1..], x)
}

function ExistsNotIn(xs: seq<seq<char>>, ys: seq<seq<char>>): bool
  decreases |xs|
{
  if |xs| == 0 then false
  else (!ContainsStr(ys, xs[0]) || ExistsNotIn(xs[1..], ys))
}

function StartsWith(a: seq<char>, b: seq<char>): bool
{
  if |b| == 0 then true
  else if |a| >= |b| && a[0..|b|] == b then true
  else false
}

function LowerChar(c: char): char
{
  if c >= 'A' && c <= 'Z' then ((c as int) + 32) as char else c
}

function CharCI(a: char, b: char): bool
{
  a == b || LowerChar(a) == LowerChar(b)
}

function ContainsCI(hay: seq<char>, needle: seq<char>): bool
  decreases |hay|
{
  if |needle| == 0 then true
  else if |hay| == 0 then false
  else if |hay| >= |needle| && MatchCI(hay[0..|needle|], needle) then true
  else ContainsCI(hay[1..], needle)
}

function MatchCI(a: seq<char>, b: seq<char>): bool
  decreases |b|
{
  if |b| == 0 then true
  else if |a| == 0 then false
  else CharCI(a[0], b[0]) && MatchCI(a[1..], b[1..])
}

function SigKey(k: seq<char>): bool
{
  ContainsCI(k, "sig") || ContainsCI(k, "header") || ContainsCI(k, "jws") ||
  ContainsCI(k, "jwt") || ContainsCI(k, "token") || ContainsCI(k, "proof") ||
  ContainsCI(k, "secret") || ContainsCI(k, "key")
}

function KnownKey(k: seq<char>): bool
{
  k == "sub" || k == "aud" || k == "exp" || k == "iat" || k == "nbf" ||
  k == "scope" || k == "act" || k == "may_act" || k == "resource"
}

function IsNumDateKey(k: seq<char>): bool
{
  k == "exp" || k == "iat" || k == "nbf"
}

function IsStrListKey(k: seq<char>): bool
{
  k == "aud" || k == "scope" || k == "resource"
}

// ---- string splitting and token tests ----

function {:opaque} IndexOfCharFrom(s: seq<char>, c: char, start: int): int
  requires 0 <= start <= |s|
  ensures (IndexOfCharFrom(s, c, start) == -1) <==> (forall i :: start <= i < |s| ==> s[i] != c)
  ensures IndexOfCharFrom(s, c, start) != -1 ==> (start <= IndexOfCharFrom(s, c, start) < |s| && s[IndexOfCharFrom(s, c, start)] == c)
  decreases |s| - start
{
  if start == |s| then -1
  else if s[start] == c then start
  else IndexOfCharFrom(s, c, start + 1)
}

// Both ensures of IndexOfCharFrom are consumed here, one by each postcondition
// of this lemma, so neither can be dropped or weakened without a verification
// failure. The lemma states what a caller of the function actually needs: when
// the character occurs at or after start, the search does not return -1, and
// the index it returns is in range and holds the character.
lemma IndexOfCharFromFound(s: seq<char>, c: char, start: int)
  requires 0 <= start <= |s|
  requires (exists i :: start <= i < |s| && s[i] == c)
  ensures IndexOfCharFrom(s, c, start) != -1
  ensures IndexOfCharFrom(s, c, start) != -1 ==>
    (start <= IndexOfCharFrom(s, c, start) < |s| && s[IndexOfCharFrom(s, c, start)] == c)
{
  var w :| start <= w < |s| && s[w] == c;
  if IndexOfCharFrom(s, c, start) == -1 {
    assert (forall i :: start <= i < |s| ==> s[i] != c);
    assert s[w] != c;
    assert false;
  }
}

// The two directions of the first ensures of IndexOfCharFrom are consumed
// separately below. Each lemma calls the function and uses only its
// postcondition, never its recursive body.

lemma IndexOfCharFromAbsent(s: seq<char>, c: char, start: int)
  requires 0 <= start <= |s|
  requires forall i :: start <= i < |s| ==> s[i] != c
  ensures IndexOfCharFrom(s, c, start) == -1
{
  var r := IndexOfCharFrom(s, c, start);
  assert (forall i :: start <= i < |s| ==> s[i] != c) ==> (IndexOfCharFrom(s, c, start) == -1);
}

lemma IndexOfCharFromAllDiffer(s: seq<char>, c: char, start: int)
  requires 0 <= start <= |s|
  requires IndexOfCharFrom(s, c, start) == -1
  ensures forall i :: start <= i < |s| ==> s[i] != c
{
  var r := IndexOfCharFrom(s, c, start);
  assert (IndexOfCharFrom(s, c, start) == -1) ==> (forall i :: start <= i < |s| ==> s[i] != c);
}

function SplitAcc(s: seq<char>, c: char, start: int, cur: seq<char>,
  acc: seq<seq<char>>): seq<seq<char>>
  requires 0 <= start <= |s|
  decreases |s| - start
{
  if start == |s| then acc + [cur]
  else if s[start] == c then SplitAcc(s, c, start + 1, "", acc + [cur])
  else SplitAcc(s, c, start + 1, cur + [s[start]], acc)
}

function SplitOn(s: seq<char>, c: char): seq<seq<char>>
{
  SplitAcc(s, c, 0, "", [])
}

function IsTokenChar(c: char): bool
{
  (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') ||
  c == '_' || c == '-'
}

function AllTokenChars(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else IsTokenChar(s[0]) && AllTokenChars(s[1..])
}

function TDCharOk(c: char): bool
{
  (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '.' || c == '_' || c == '-'
}

function AllTDChars(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else TDCharOk(s[0]) && AllTDChars(s[1..])
}

function PathCharOk(c: char): bool
{
  (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') ||
  c == '.' || c == '_' || c == '-'
}

function AllPathChars(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else PathCharOk(s[0]) && AllPathChars(s[1..])
}

function ScopeCharOk(c: char): bool
{
  (c >= '!' && c <= '[' && c != '"') || (c >= ']' && c <= '~')
}

function AllScopeChars(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else ScopeCharOk(s[0]) && AllScopeChars(s[1..])
}

function IsWs(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

function TokenEnd(s: seq<char>, start: int): int
  requires 0 <= start <= |s|
  ensures TokenEnd(s, start) <= |s|
  ensures start < |s| && !IsWs(s[start]) ==> start < TokenEnd(s, start)
  decreases |s| - start
{
  if start == |s| then |s|
  else if IsWs(s[start]) then start
  else TokenEnd(s, start + 1)
}

function HasJwsFrom(s: seq<char>, start: int): bool
  requires 0 <= start <= |s|
  decreases |s| - start
{
  if start == |s| then false
  else if IsWs(s[start]) then HasJwsFrom(s, start + 1)
  else IsJwsToken(s[start..TokenEnd(s, start)]) || HasJwsFrom(s, TokenEnd(s, start))
}

function HasJws(s: seq<char>): bool
{
  HasJwsFrom(s, 0)
}

function JwsAnyParts(p: seq<seq<char>>): bool
{
  if |p| == 3 then
    |p[0]| >= 20 && |p[1]| >= 20 && AllTokenChars(p[0]) && AllTokenChars(p[1]) && AllTokenChars(p[2])
  else false
}

function JwsHeadParts(p: seq<seq<char>>): bool
{
  if |p| == 3 && StartsWith(p[0], "eyJ") && AllTokenChars(p[0]) && |p[1]| >= 1 &&
    AllTokenChars(p[1]) && AllTokenChars(p[2])
  then true
  else false
}

function IsJwsAny(t: seq<char>): bool
{
  JwsAnyParts(SplitOn(t, '.'))
}

function IsJwsHead(t: seq<char>): bool
{
  JwsHeadParts(SplitOn(t, '.'))
}

function IsJwsToken(t: seq<char>): bool
{
  IsJwsAny(t) || IsJwsHead(t)
}

function RefuseString(s: seq<char>): seq<seq<char>>
{
  (if |s| > MAX_STRING then ["FREE_TEXT_REFUSED"] else []) +
  (if ContainsChar(s, '@') then ["IDENTITY_TEXT_REFUSED"] else []) +
  (if HasJws(s) then ["COMPACT_JWS_REFUSED"] else [])
}

// ---- refusal scan ----

function ScanStrItems(v: seq<JVal>, i: int, n: int): seq<seq<char>>
  requires 0 <= i <= n <= |v|
  decreases n - i
{
  if i >= n then []
  else if IsJStr(v[i]) then RefuseString(StrValOf(v[i])) + ScanStrItems(v, i + 1, n)
  else ["CLAIM_TYPE_REFUSED"] + ScanStrItems(v, i + 1, n)
}

function ScanStrList(v: JVal): seq<seq<char>>
{
  if IsJStr(v) then RefuseString(StrValOf(v))
  else if IsJArr(v) then
    if |ArrValOf(v)| > MAX_ITEMS then
      ["TOO_MANY_ITEMS_REFUSED"] + ScanStrItems(ArrValOf(v), 0, MAX_ITEMS)
    else ScanStrItems(ArrValOf(v), 0, |ArrValOf(v)|)
  else ["CLAIM_TYPE_REFUSED"]
}

function ScanSub(v: JVal): seq<seq<char>>
{
  if IsJStr(v) then RefuseString(StrValOf(v)) else ["CLAIM_TYPE_REFUSED"]
}

function ScanNumDate(v: JVal): seq<seq<char>>
{
  if IsJInt(v) && IntValOf(v) >= 0 then []
  else if IsJInt(v) && IntValOf(v) < 0 then ["NUMERIC_DATE_OUT_OF_RANGE"]
  else ["CLAIM_TYPE_REFUSED"]
}

function ActorKeyCodes(ps: seq<JPair>, isAct: bool): seq<seq<char>>
  decreases |ps|
{
  if |ps| == 0 then []
  else if SigKey(ps[0].k) then ["SIGNATURE_MATERIAL_REFUSED"] + ActorKeyCodes(ps[1..], isAct)
  else if ps[0].k != "sub" && !(isAct && ps[0].k == "act") then
    ["UNKNOWN_CLAIM_REFUSED"] + ActorKeyCodes(ps[1..], isAct)
  else ActorKeyCodes(ps[1..], isAct)
}

function ScanActor(v: JVal, remaining: int, isAct: bool): seq<seq<char>>
  requires remaining >= 0
  decreases remaining
{
  if remaining == 0 then ["ACT_NESTING_REFUSED"]
  else if !IsJObj(v) then ["CLAIM_TYPE_REFUSED"]
  else
    ActorKeyCodes(ObjPairsOf(v), isAct) +
    (if IsJStr(Field(v, "sub")) then RefuseString(StrValOf(Field(v, "sub"))) else ["CLAIM_TYPE_REFUSED"]) +
    (if isAct && HasKey(v, "act") then ScanActor(Field(v, "act"), remaining - 1, true) else [])
}

function ScanPair(p: JPair, depth: int): seq<seq<char>>
{
  if SigKey(p.k) then ["SIGNATURE_MATERIAL_REFUSED"]
  else if !KnownKey(p.k) then ["UNKNOWN_CLAIM_REFUSED"]
  else if p.k == "act" || p.k == "may_act" then ScanActor(p.v, MAX_ACT_WALK + 1, p.k == "act")
  else if IsNumDateKey(p.k) then ScanNumDate(p.v)
  else if IsStrListKey(p.k) then ScanStrList(p.v)
  else if p.k == "sub" then ScanSub(p.v)
  else []
}

function ScanPairs(ps: seq<JPair>, i: int, depth: int): seq<seq<char>>
  requires 0 <= i <= |ps|
  decreases |ps| - i
{
  if i == |ps| then []
  else ScanPair(ps[i], depth) + ScanPairs(ps, i + 1, depth)
}

function ScanClaimsVal(c: JVal, depth: int): seq<seq<char>>
{
  if !IsJObj(c) then ["CLAIMS_NOT_OBJECT"]
  else ScanPairs(ObjPairsOf(c), 0, depth)
}

// ---- SPIFFE parsing ----

function TrustDomainOk(s: seq<char>): bool
{
  |s| > 0 && AllTDChars(s)
}

function PathSegOk(s: seq<char>): bool
{
  |s| > 0 && AllPathChars(s) && s != "." && s != ".."
}

function PathSegmentsOk(segs: seq<seq<char>>): bool
  decreases |segs|
{
  if |segs| == 0 then true
  else if segs[0] == "" || segs[0] == "." || segs[0] == ".." || !PathSegOk(segs[0]) then false
  else PathSegmentsOk(segs[1..])
}

function ParsePath(path: seq<char>, td: seq<char>): OptStr
{
  if |path| == 0 then NoStr
  else if !PathSegmentsOk(SplitOn(path, '/')) then NoStr
  else Str(td)
}

function ParseTdRest(rest: seq<char>, slash: int): OptStr
  requires 0 <= slash < |rest|
{
  if !TrustDomainOk(rest[0..slash]) then NoStr
  else ParsePath(rest[slash + 1..], rest[0..slash])
}

function ParseSpiffeRest(rest: seq<char>): OptStr
{
  if IndexOfCharFrom(rest, '/', 0) <= 0 then NoStr
  else ParseTdRest(rest, IndexOfCharFrom(rest, '/', 0))
}

function ParseSpiffe(id: seq<char>): OptStr
{
  if |id| < 9 || id[0..9] != "spiffe://" then NoStr
  else ParseSpiffeRest(id[9..])
}

// ---- actor walking ----

function ActorOfFuel(v: JVal, fuel: int): OptActor
  requires fuel >= 0
  decreases fuel
{
  if fuel == 0 then NoActor
  else if !IsJObj(v) then NoActor
  else if !IsJStr(Field(v, "sub")) then NoActor
  else if HasKey(v, "act") then
    ActorObj(StrValOf(Field(v, "sub")), ActorOfFuel(Field(v, "act"), fuel - 1))
  else ActorObj(StrValOf(Field(v, "sub")), NoActor)
}

function ActorOf(v: JVal): OptActor
{
  ActorOfFuel(v, 40)
}

function ActorSub(a: OptActor): OptStr
{
  match a
  {
    case ActorObj(sub, _) => Str(sub)
    case NoActor => NoStr
  }
}

function WalkResCombine(r: WalkRes, bad: bool): WalkRes
{
  WalkRes(r.depth, r.bad || bad)
}

function WalkActor(a: OptActor, fuel: int, acc: seq<seq<char>>): WalkRes
  requires fuel >= 0
  decreases fuel
{
  if fuel == 0 then WalkRes(|acc|, false)
  else if a == NoActor then WalkRes(|acc|, false)
  else if ParseSpiffe(a.sub) == NoStr then
    WalkResCombine(WalkActor(a.act, fuel - 1, acc + [""]), true)
  else WalkActor(a.act, fuel - 1, acc + [a.sub])
}

function ActWalk(ps: seq<JPair>): WalkRes
{
  if HasKeyL(ps, "act") && IsJObj(FieldL(ps, "act")) then
    WalkActor(ActorOf(FieldL(ps, "act")), MAX_ACT_WALK + 1, [])
  else WalkRes(0, false)
}

// ---- policy ----

function AllStrLen256L(v: seq<JVal>): bool
  decreases |v|
{
  if |v| == 0 then true
  else if IsJStr(v[0]) && |StrValOf(v[0])| <= MAX_STRING then AllStrLen256L(v[1..])
  else false
}

function StrListOk(v: JVal): bool
{
  IsJArr(v) && 0 < |ArrValOf(v)| && |ArrValOf(v)| <= MAX_ITEMS && AllStrLen256L(ArrValOf(v))
}

function PolicyOk(p: JVal): bool
{
  if IsJObj(p) then
    IsJInt(Field(p, "max_lifetime_seconds")) && IntValOf(Field(p, "max_lifetime_seconds")) > 0 &&
    IsJInt(Field(p, "max_actor_depth")) && IntValOf(Field(p, "max_actor_depth")) >= 0 &&
    StrListOk(Field(p, "required_audiences")) &&
    StrListOk(Field(p, "allowed_trust_domains")) &&
    IsJBool(Field(p, "scope_must_narrow")) &&
    IsJInt(Field(p, "clock_now_epoch_seconds"))
  else false
}

function ArrStringsL(v: seq<JVal>): seq<seq<char>>
  decreases |v|
{
  if |v| == 0 then []
  else if IsJStr(v[0]) then [StrValOf(v[0])] + ArrStringsL(v[1..])
  else ArrStringsL(v[1..])
}

function PInt(p: JVal, k: seq<char>): int
{
  if IsJObj(p) && IsJInt(Field(p, k)) then IntValOf(Field(p, k)) else 0
}

function PRequired(p: JVal): seq<seq<char>>
{
  if IsJObj(p) && IsJArr(Field(p, "required_audiences")) then
    ArrStringsL(ArrValOf(Field(p, "required_audiences")))
  else []
}

function PAllowed(p: JVal): seq<seq<char>>
{
  if IsJObj(p) && IsJArr(Field(p, "allowed_trust_domains")) then
    ArrStringsL(ArrValOf(Field(p, "allowed_trust_domains")))
  else []
}

function PScopeMustNarrow(p: JVal): bool
{
  if IsJObj(p) && IsJBool(Field(p, "scope_must_narrow")) then BoolValOf(Field(p, "scope_must_narrow"))
  else false
}

// ---- claim slot helpers ----

function HasAud(ps: seq<JPair>): bool
{
  HasKeyL(ps, "aud") && !IsJNull(FieldL(ps, "aud"))
}

function AudList(ps: seq<JPair>): seq<seq<char>>
{
  if HasKeyL(ps, "aud") && IsJStr(FieldL(ps, "aud")) then [StrValOf(FieldL(ps, "aud"))]
  else if HasKeyL(ps, "aud") && IsJArr(FieldL(ps, "aud")) then ArrStringsL(ArrValOf(FieldL(ps, "aud")))
  else []
}

function HasResource(ps: seq<JPair>): bool
{
  HasKeyL(ps, "resource") && !IsJNull(FieldL(ps, "resource"))
}

function ResourceList(ps: seq<JPair>): seq<seq<char>>
{
  if HasKeyL(ps, "resource") && IsJStr(FieldL(ps, "resource")) then [StrValOf(FieldL(ps, "resource"))]
  else if HasKeyL(ps, "resource") && IsJArr(FieldL(ps, "resource")) then ArrStringsL(ArrValOf(FieldL(ps, "resource")))
  else []
}

function HasIntL(ps: seq<JPair>, k: seq<char>): bool
{
  HasKeyL(ps, k) && IsJInt(FieldL(ps, k))
}

function IntValL(ps: seq<JPair>, k: seq<char>): int
{
  if HasKeyL(ps, k) && IsJInt(FieldL(ps, k)) then IntValOf(FieldL(ps, k)) else 0
}

function HasScope(ps: seq<JPair>): bool
{
  HasKeyL(ps, "scope") && !IsJNull(FieldL(ps, "scope"))
}

function ScopeTokenOk(s: seq<char>): bool
{
  |s| > 0 && AllScopeChars(s)
}

function AllScopeTokens(parts: seq<seq<char>>): bool
  decreases |parts|
{
  if |parts| == 0 then true
  else ScopeTokenOk(parts[0]) && AllScopeTokens(parts[1..])
}

function AllScopeArr(v: seq<JVal>): bool
  decreases |v|
{
  if |v| == 0 then true
  else if IsJStr(v[0]) && AllScopeChars(StrValOf(v[0])) then AllScopeArr(v[1..])
  else false
}

function ScopeResOf(v: JVal): ScopeRes
{
  if IsJStr(v) then
    if AllScopeTokens(SplitOn(StrValOf(v), ' ')) then GoodScope(SplitOn(StrValOf(v), ' '))
    else BadScope
  else if IsJArr(v) then
    if AllScopeArr(ArrValOf(v)) then GoodScope(ArrStringsL(ArrValOf(v)))
    else BadScope
  else NoScope
}

function IsGoodScope(r: ScopeRes): bool
{
  match r
  {
    case GoodScope(_) => true
    case _ => false
  }
}

function IsBadScope(r: ScopeRes): bool
{
  match r
  {
    case BadScope => true
    case _ => false
  }
}

function IsNoScope(r: ScopeRes): bool
{
  match r
  {
    case NoScope => true
    case _ => false
  }
}

function ScopeTokens(v: JVal): seq<seq<char>>
{
  if IsJStr(v) then SplitOn(StrValOf(v), ' ')
  else if IsJArr(v) then ArrStringsL(ArrValOf(v))
  else []
}

function SubTd(ps: seq<JPair>): OptStr
{
  if HasKeyL(ps, "sub") && IsJStr(FieldL(ps, "sub")) then ParseSpiffe(StrValOf(FieldL(ps, "sub")))
  else NoStr
}

function MayActSub(ps: seq<JPair>): OptStr
{
  if HasKeyL(ps, "may_act") && IsJObj(FieldL(ps, "may_act")) then
    ActorSub(ActorOf(FieldL(ps, "may_act")))
  else NoStr
}

function ActSub(ps: seq<JPair>): OptStr
{
  if HasKeyL(ps, "act") && IsJObj(FieldL(ps, "act")) then
    ActorSub(ActorOf(FieldL(ps, "act")))
  else NoStr
}

// ---- linting one token ----

function IfCode(cond: bool, code: seq<seq<char>>): seq<seq<char>>
{
  if cond then code else []
}

function LintOutside(ps: seq<JPair>, p: JVal, tag: seq<char>): seq<seq<char>>
{
  IfCode(HasKeyL(ps, "sub") && SubTd(ps) == NoStr, [tag + ":SUB_NOT_SPIFFE_ID"]) +
  IfCode(SubTd(ps) != NoStr && !ContainsStr(PAllowed(p), SubTd(ps).s), [tag + ":TRUST_DOMAIN_NOT_ALLOWED"]) +
  IfCode(tag == "subject" && HasAud(ps) && |AudList(ps)| > 0 &&
    ExistsNotIn(PRequired(p), AudList(ps)), [tag + ":REQUIRED_AUDIENCE_MISSING"]) +
  IfCode(HasIntL(ps, "exp") && IntValL(ps, "exp") <= PInt(p, "clock_now_epoch_seconds"),
    [tag + ":EXPIRED_AT_CLOCK"]) +
  IfCode(HasIntL(ps, "exp") && HasIntL(ps, "iat") && IntValL(ps, "exp") - IntValL(ps, "iat") < 0,
    [tag + ":EXP_BEFORE_IAT"]) +
  IfCode(HasIntL(ps, "exp") && HasIntL(ps, "iat") &&
    IntValL(ps, "exp") - IntValL(ps, "iat") >= 0 &&
    IntValL(ps, "exp") - IntValL(ps, "iat") > PInt(p, "max_lifetime_seconds"),
    [tag + ":LIFETIME_EXCEEDS_POLICY"]) +
  IfCode(HasIntL(ps, "iat") && IntValL(ps, "iat") > PInt(p, "clock_now_epoch_seconds"),
    [tag + ":IAT_IN_FUTURE"]) +
  IfCode(HasIntL(ps, "nbf") && IntValL(ps, "nbf") > PInt(p, "clock_now_epoch_seconds"),
    [tag + ":NBF_IN_FUTURE"]) +
  IfCode(HasIntL(ps, "nbf") && HasIntL(ps, "exp") && IntValL(ps, "nbf") > IntValL(ps, "exp"),
    [tag + ":NBF_AFTER_EXP"]) +
  IfCode(PScopeMustNarrow(p) && HasScope(ps) && ScopeResOf(FieldL(ps, "scope")) == BadScope,
    [tag + ":SCOPE_MALFORMED"]) +
  IfCode(HasKeyL(ps, "act") && IsJObj(FieldL(ps, "act")) &&
    ActWalk(ps).depth > PInt(p, "max_actor_depth"),
    [tag + ":ACTOR_CHAIN_TOO_DEEP"]) +
  IfCode(HasKeyL(ps, "act") && IsJObj(FieldL(ps, "act")) && ActWalk(ps).bad,
    [tag + ":ACTOR_NOT_SPIFFE_ID"])
}

function LintIndet(ps: seq<JPair>, tag: seq<char>): seq<seq<char>>
{
  IfCode(!HasKeyL(ps, "sub"), [tag + ":SUB_ABSENT"]) +
  IfCode(!HasAud(ps) || |AudList(ps)| == 0, [tag + ":AUD_ABSENT"]) +
  IfCode(!HasIntL(ps, "exp"), [tag + ":EXP_ABSENT"]) +
  IfCode(!HasIntL(ps, "iat"), [tag + ":IAT_ABSENT"])
}

// ---- exchange checks ----

function ExchangeOutside(s: seq<JPair>, x: seq<JPair>, p: JVal): seq<seq<char>>
{
  IfCode(HasAud(x) && |AudList(x)| > 0 && ExistsNotIn(AudList(x), PRequired(p)),
    ["exchanged:AUDIENCE_OUTSIDE_POLICY"]) +
  IfCode(HasAud(x) && |AudList(x)| > 0 && HasAud(s) && |AudList(x)| > |AudList(s)|,
    ["exchanged:AUDIENCE_WIDER_THAN_SUBJECT"]) +
  IfCode(HasResource(x) && ExistsNotIn(ResourceList(x),
    if HasResource(s) then ResourceList(s) else []),
    ["exchanged:RESOURCE_WIDER_THAN_SUBJECT"]) +
  IfCode(PScopeMustNarrow(p) &&
    IsGoodScope(ScopeResOf(FieldL(s, "scope"))) && IsGoodScope(ScopeResOf(FieldL(x, "scope"))) &&
    ExistsNotIn(ScopeTokens(FieldL(x, "scope")), ScopeTokens(FieldL(s, "scope"))),
    ["exchanged:SCOPE_WIDENED"]) +
  IfCode(MayActSub(s) != NoStr && ActSub(x) != NoStr && MayActSub(s) != ActSub(x),
    ["exchanged:MAY_ACT_MISMATCH"])
}

function ExchangeIndet(s: seq<JPair>, x: seq<JPair>, p: JVal): seq<seq<char>>
{
  IfCode(PScopeMustNarrow(p) &&
    (ScopeResOf(FieldL(s, "scope")) == NoScope || ScopeResOf(FieldL(x, "scope")) == NoScope),
    ["exchanged:SCOPE_ABSENT"])
}

// ---- refusal collection ----

function RefusalCodesRaw(s: seq<JPair>, x: JVal, p: JVal): seq<seq<char>>
{
  (if PolicyOk(p) then [] else ["POLICY_INCOMPLETE"]) +
  ScanClaimsVal(JObj(s), 0) +
  (if IsJNull(x) then [] else ScanClaimsVal(x, 0))
}

function RefusalCodesOf(s: seq<JPair>, x: JVal, p: JVal): seq<seq<char>>
{
  SortUnique(RefusalCodesRaw(s, x, p))
}

// ---- lint collection ----

function ExchangePart(s: seq<JPair>, x: JVal, p: JVal): seq<seq<char>>
{
  if IsJNull(x) then []
  else (LintOutside(ObjPairsOf(x), p, "exchanged") + ExchangeOutside(s, ObjPairsOf(x), p))
}

function IndetPart(s: seq<JPair>, x: JVal, p: JVal): seq<seq<char>>
{
  if IsJNull(x) then []
  else (LintIndet(ObjPairsOf(x), "exchanged") + ExchangeIndet(s, ObjPairsOf(x), p))
}

function OutsideRaw(s: seq<JPair>, x: JVal, p: JVal): seq<seq<char>>
{
  if RefusalCodesRaw(s, x, p) != [] then [] else LintOutside(s, p, "subject") + ExchangePart(s, x, p)
}

function IndetRaw(s: seq<JPair>, x: JVal, p: JVal): seq<seq<char>>
{
  if RefusalCodesRaw(s, x, p) != [] then [] else LintIndet(s, "subject") + IndetPart(s, x, p)
}

function RefusalCodesRawJ(s: JVal, x: JVal, p: JVal): seq<seq<char>>
{
  (if PolicyOk(p) then [] else ["POLICY_INCOMPLETE"]) +
  ScanClaimsVal(s, 0) +
  (if IsJNull(x) then [] else ScanClaimsVal(x, 0))
}

function RefusalCodesOfJ(s: JVal, x: JVal, p: JVal): seq<seq<char>>
{
  SortUnique(RefusalCodesRawJ(s, x, p))
}

function ExchangePartJ(s: seq<JPair>, x: JVal, p: JVal): seq<seq<char>>
{
  if IsJNull(x) then []
  else (LintOutside(ObjPairsOf(x), p, "exchanged") + ExchangeOutside(s, ObjPairsOf(x), p))
}

function IndetPartJ(s: seq<JPair>, x: JVal, p: JVal): seq<seq<char>>
{
  if IsJNull(x) then []
  else (LintIndet(ObjPairsOf(x), "exchanged") + ExchangeIndet(s, ObjPairsOf(x), p))
}

function OutsideRawJ(s: JVal, x: JVal, p: JVal): seq<seq<char>>
{
  if RefusalCodesRawJ(s, x, p) != []
  then []
  else LintOutside(ObjPairsOf(s), p, "subject") + ExchangePartJ(ObjPairsOf(s), x, p)
}

function IndetRawJ(s: JVal, x: JVal, p: JVal): seq<seq<char>>
{
  if RefusalCodesRawJ(s, x, p) != []
  then []
  else LintIndet(ObjPairsOf(s), "subject") + IndetPartJ(ObjPairsOf(s), x, p)
}

function OutsideOfJ(s: JVal, x: JVal, p: JVal): seq<seq<char>>
{
  Sorted(OutsideRawJ(s, x, p))
}

function IndeterminateOfJ(s: JVal, x: JVal, p: JVal): seq<seq<char>>
{
  Sorted(IndetRawJ(s, x, p))
}

function OutsideOf(s: seq<JPair>, x: JVal, p: JVal): seq<seq<char>>
{
  Sorted(OutsideRaw(s, x, p))
}

function IndeterminateOf(s: seq<JPair>, x: JVal, p: JVal): seq<seq<char>>
{
  Sorted(IndetRaw(s, x, p))
}

// ---- verdict and warnings ----

function {:opaque} VerdictOf(rc: seq<seq<char>>, of: seq<seq<char>>, inf: seq<seq<char>>): seq<char>
{
  if rc != [] then "INPUT_REFUSED"
  else if of != [] then "OUTSIDE_POLICY"
  else if inf != [] then "INDETERMINATE"
  else "WITHIN_POLICY"
}

function {:opaque} WarningsOf(v: seq<char>): seq<seq<char>>
{
  if v == "OUTSIDE_POLICY" then ["OUTSIDE_POLICY"]
  else if v == "INDETERMINATE" then ["INDETERMINATE"]
  else if v == "INPUT_REFUSED" then ["INPUT_REFUSED"]
  else []
}

function ExchangeCheckedOf(v: seq<char>, x: JVal): OptBool
{
  if v == "INPUT_REFUSED" then NoBool else BoolVal(!IsJNull(x))
}

// ---- sorting ----

function CodeLt(a: seq<char>, b: seq<char>): bool
  decreases |a| + |b|
{
  if |a| == 0 then |b| > 0
  else if |b| == 0 then false
  else if a[0] < b[0] then true
  else if a[0] > b[0] then false
  else CodeLt(a[1..], b[1..])
}

function CodeEq(a: seq<char>, b: seq<char>): bool
  decreases |a| + |b|
{
  if |a| == 0 then |b| == 0
  else if |b| == 0 then false
  else if a[0] == b[0] then CodeEq(a[1..], b[1..])
  else false
}

function CodesLt(a: seq<seq<char>>, b: seq<seq<char>>): bool
  decreases |a| + |b|
{
  if |a| == 0 then |b| > 0
  else if |b| == 0 then false
  else if CodeLt(a[0], b[0]) then true
  else if CodeLt(b[0], a[0]) then false
  else CodesLt(a[1..], b[1..])
}

function InsertSorted(x: seq<char>, ps: seq<seq<char>>): seq<seq<char>>
  decreases |ps|
{
  if |ps| == 0 then [x]
  else if CodeLt(x, ps[0]) then [x] + ps
  else [ps[0]] + InsertSorted(x, ps[1..])
}

function Sorted(ps: seq<seq<char>>): seq<seq<char>>
  decreases |ps|
{
  if |ps| == 0 then [] else InsertSorted(ps[0], Sorted(ps[1..]))
}

function Dedup(ps: seq<seq<char>>): seq<seq<char>>
  decreases |ps|
{
  if |ps| <= 1 then ps
  else if CodeEq(ps[0], ps[1]) then Dedup(ps[1..])
  else [ps[0]] + Dedup(ps[1..])
}

function SortUnique(ps: seq<seq<char>>): seq<seq<char>>
{
  Dedup(Sorted(ps))
}

lemma OutsideVerdict(rc: seq<seq<char>>, of: seq<seq<char>>, inf: seq<seq<char>>)
  ensures VerdictOf(rc, of, inf) == "OUTSIDE_POLICY" ==>
    (rc == [] && of != [])
{
  reveal VerdictOf();
}

// ---- the decision method and the output record ----

method TwinCompute(
  refusal_codes: seq<seq<char>>,
  outside_findings: seq<seq<char>>,
  indeterminate_findings: seq<seq<char>>,
  exchange_checked: OptBool
) returns (o: Out)
  // SPEC S1
  ensures o.verdict == VerdictOf(refusal_codes, outside_findings, indeterminate_findings)
  // SPEC S2
  ensures o.refusal_codes == refusal_codes
  // SPEC S3
  ensures o.outside_findings == outside_findings
  // SPEC S4
  ensures o.indeterminate_findings == indeterminate_findings
  // SPEC S5
  ensures o.exchange_checked == exchange_checked
  // SPEC S6
  ensures o.signature_verified == false
  // SPEC S7
  ensures o.warnings == WarningsOf(o.verdict)
  // SPEC S8
  ensures (o.verdict == "INPUT_REFUSED") == (refusal_codes != [])
  // SPEC S9
  ensures (o.verdict == "WITHIN_POLICY") == (refusal_codes == [] && outside_findings == [] && indeterminate_findings == [])
  // SPEC S10
  ensures (o.verdict == "OUTSIDE_POLICY") == (refusal_codes == [] && outside_findings != [])
  // SPEC S11
  ensures (o.verdict == "INDETERMINATE") == (refusal_codes == [] && outside_findings == [] && indeterminate_findings != [])
  // SPEC S12
  ensures (o.warnings == []) == (o.verdict == "WITHIN_POLICY")
{
  reveal VerdictOf();
  reveal WarningsOf();
  var v := VerdictOf(refusal_codes, outside_findings, indeterminate_findings);
  o := Out(v, refusal_codes, outside_findings, indeterminate_findings,
    exchange_checked, false, WarningsOf(v));
  if o.verdict == "OUTSIDE_POLICY" {
    OutsideVerdict(refusal_codes, outside_findings, indeterminate_findings);
  }
}

lemma VerdictWithin(rc: seq<seq<char>>, of: seq<seq<char>>, inf: seq<seq<char>>)
  requires rc == [] && of == [] && inf == []
  ensures VerdictOf(rc, of, inf) == "WITHIN_POLICY"
{
  reveal VerdictOf();
}

lemma VerdictIndeterminate(rc: seq<seq<char>>, of: seq<seq<char>>, inf: seq<seq<char>>)
  requires rc == [] && of == [] && inf != []
  ensures VerdictOf(rc, of, inf) == "INDETERMINATE"
{
  reveal VerdictOf();
}
// ---- the raw-input entry point: every check and decision ----

method TwinComputeFull(
  subject: JVal,
  exchanged: JVal,
  policy: JVal
) returns (o: Out)
  // SPEC F1
  ensures o.refusal_codes == RefusalCodesOfJ(subject, exchanged, policy)
  // SPEC F2
  ensures o.outside_findings == OutsideOfJ(subject, exchanged, policy)
  // SPEC F3
  ensures o.indeterminate_findings == IndeterminateOfJ(subject, exchanged, policy)
  // SPEC F4
  ensures o.verdict == VerdictOf(RefusalCodesOfJ(subject, exchanged, policy),
    OutsideOfJ(subject, exchanged, policy),
    IndeterminateOfJ(subject, exchanged, policy))
  // SPEC F5
  ensures o.exchange_checked == ExchangeCheckedOf(o.verdict, exchanged)
  // SPEC F6
  ensures o.signature_verified == false
  // SPEC F7
  ensures o.warnings == WarningsOf(o.verdict)
  // SPEC F8
  ensures (o.verdict == "INPUT_REFUSED") ==
    (o.refusal_codes != [] && o.outside_findings == [] && o.indeterminate_findings == [] &&
     o.exchange_checked == NoBool)
  // SPEC F9
  ensures (o.verdict != "INPUT_REFUSED") ==
    (o.refusal_codes == [] && o.exchange_checked != NoBool)
{
  var rc := RefusalCodesOfJ(subject, exchanged, policy);
  var of := OutsideOfJ(subject, exchanged, policy);
  var inf := IndeterminateOfJ(subject, exchanged, policy);
  var v := VerdictOf(rc, of, inf);
  o := TwinCompute(rc, of, inf, ExchangeCheckedOf(v, exchanged));
}

lemma VerdictRefused(rc: seq<seq<char>>, of: seq<seq<char>>, inf: seq<seq<char>>)
  requires rc != []
  ensures VerdictOf(rc, of, inf) == "INPUT_REFUSED"
{
  reveal VerdictOf();
}

// ---- assertion method: calls TwinCompute and asserts every SPEC clause ----
// Every assert below is stated over the fields of the record that TwinCompute
// returned, so each one is discharged only from TwinCompute's ensures clauses
// and not from the literals it was called with. The empty sequences are bound
// to typed locals, because a comparison between two bare [] literals has no
// determined element type and cannot be resolved.

method AssertSpec(
  refusal_codes: seq<seq<char>>,
  outside_findings: seq<seq<char>>,
  indeterminate_findings: seq<seq<char>>,
  hasExchange: bool
)
{
  var noCodes: seq<seq<char>> := [];
  var noFindings: seq<seq<char>> := [];
  var exch := if refusal_codes != [] then NoBool else BoolVal(hasExchange);
  var o := TwinCompute(refusal_codes, outside_findings, indeterminate_findings, exch);
  assert o.verdict == VerdictOf(refusal_codes, outside_findings, indeterminate_findings);
  assert o.verdict == VerdictOf(o.refusal_codes, o.outside_findings, o.indeterminate_findings);
  assert o.refusal_codes == refusal_codes;
  assert o.outside_findings == outside_findings;
  assert o.indeterminate_findings == indeterminate_findings;
  assert o.exchange_checked == exch;
  assert o.signature_verified == false;
  assert o.warnings == WarningsOf(o.verdict);
  assert (o.verdict == "INPUT_REFUSED") == (o.refusal_codes != noCodes);
  assert (o.verdict == "WITHIN_POLICY") ==
    (o.refusal_codes == noCodes && o.outside_findings == noFindings && o.indeterminate_findings == noFindings);
  assert (o.verdict == "OUTSIDE_POLICY") ==
    (o.refusal_codes == noCodes && o.outside_findings != noFindings);
  assert (o.verdict == "INDETERMINATE") ==
    (o.refusal_codes == noCodes && o.outside_findings == noFindings && o.indeterminate_findings != noFindings);
  assert (o.warnings == noFindings) == (o.verdict == "WITHIN_POLICY");
  assert (o.exchange_checked == NoBool) == (o.verdict == "INPUT_REFUSED");
}

// Concrete clients make TwinCompute's contract observable to the verifier.
method TwinSpecChecks()
{
  reveal WarningsOf();
  var noCodes: seq<seq<char>> := [];
  var noFindings: seq<seq<char>> := [];
  var oneFinding: seq<seq<char>> := ["finding"];
  var oneCode: seq<seq<char>> := ["refusal"];

  var clean := TwinCompute(noCodes, noFindings, noFindings, BoolVal(false));
  assert clean.verdict == VerdictOf(noCodes, noFindings, noFindings);
  assert clean.refusal_codes == noCodes;
  assert clean.outside_findings == noFindings;
  assert clean.indeterminate_findings == noFindings;
  assert clean.exchange_checked == BoolVal(false);
  assert clean.signature_verified == false;
  assert clean.warnings == WarningsOf(clean.verdict);
  assert (clean.verdict == "INPUT_REFUSED") == (clean.refusal_codes != noCodes);
  assert (clean.verdict == "WITHIN_POLICY") ==
    (clean.refusal_codes == noCodes && clean.outside_findings == noFindings &&
     clean.indeterminate_findings == noFindings);
  assert (clean.verdict == "OUTSIDE_POLICY") ==
    (clean.refusal_codes == noCodes && clean.outside_findings != noFindings);
  assert (clean.verdict == "INDETERMINATE") ==
    (clean.refusal_codes == noCodes && clean.outside_findings == noFindings &&
     clean.indeterminate_findings != noFindings);
  assert (clean.warnings == noFindings) == (clean.verdict == "WITHIN_POLICY");
  assert clean.verdict == "WITHIN_POLICY";
  assert clean.verdict != "INPUT_REFUSED";
  assert clean.verdict != "OUTSIDE_POLICY";
  assert clean.verdict != "INDETERMINATE";
  assert clean.warnings == noFindings;
  assert clean.warnings != oneFinding;

  var narrow := TwinCompute(noCodes, noFindings, oneFinding, BoolVal(true));
  assert narrow.verdict == VerdictOf(noCodes, noFindings, oneFinding);
  assert narrow.refusal_codes == noCodes;
  assert narrow.outside_findings == noFindings;
  assert narrow.indeterminate_findings == oneFinding;
  assert narrow.exchange_checked == BoolVal(true);
  assert narrow.signature_verified == false;
  assert narrow.warnings == WarningsOf(narrow.verdict);
  assert (narrow.verdict == "INPUT_REFUSED") == (narrow.refusal_codes != noCodes);
  assert (narrow.verdict == "WITHIN_POLICY") ==
    (narrow.refusal_codes == noCodes && narrow.outside_findings == noFindings &&
     narrow.indeterminate_findings == noFindings);
  assert (narrow.verdict == "OUTSIDE_POLICY") ==
    (narrow.refusal_codes == noCodes && narrow.outside_findings != noFindings);
  assert (narrow.verdict == "INDETERMINATE") ==
    (narrow.refusal_codes == noCodes && narrow.outside_findings == noFindings &&
     narrow.indeterminate_findings != noFindings);
  assert (narrow.warnings == noFindings) == (narrow.verdict == "WITHIN_POLICY");
  assert narrow.verdict == "INDETERMINATE";
  assert narrow.verdict != "INPUT_REFUSED";
  assert narrow.verdict != "OUTSIDE_POLICY";
  assert narrow.verdict != "WITHIN_POLICY";
  assert narrow.warnings != noFindings;

  var refused := TwinCompute(oneCode, noFindings, noFindings, NoBool);
  assert refused.verdict == VerdictOf(oneCode, noFindings, noFindings);
  assert refused.refusal_codes == oneCode;
  assert refused.outside_findings == noFindings;
  assert refused.indeterminate_findings == noFindings;
  assert refused.exchange_checked == NoBool;
  assert refused.signature_verified == false;
  assert refused.warnings == WarningsOf(refused.verdict);
  assert (refused.verdict == "INPUT_REFUSED") == (refused.refusal_codes != noCodes);
  assert (refused.verdict == "WITHIN_POLICY") ==
    (refused.refusal_codes == noCodes && refused.outside_findings == noFindings &&
     refused.indeterminate_findings == noFindings);
  assert (refused.verdict == "OUTSIDE_POLICY") ==
    (refused.refusal_codes == noCodes && refused.outside_findings != noFindings);
  assert (refused.verdict == "INDETERMINATE") ==
    (refused.refusal_codes == noCodes && refused.outside_findings == noFindings &&
     refused.indeterminate_findings != noFindings);
  assert (refused.warnings == noFindings) == (refused.verdict == "WITHIN_POLICY");
  assert refused.verdict == "INPUT_REFUSED";
  assert refused.verdict != "WITHIN_POLICY";
  assert refused.verdict != "OUTSIDE_POLICY";
  assert refused.verdict != "INDETERMINATE";
  assert refused.warnings != noFindings;

  var outside := TwinCompute(noCodes, oneFinding, noFindings, BoolVal(false));
  assert outside.verdict == VerdictOf(noCodes, oneFinding, noFindings);
  assert outside.verdict == VerdictOf(outside.refusal_codes, outside.outside_findings,
    outside.indeterminate_findings);
  assert outside.refusal_codes == noCodes;
  assert outside.outside_findings == oneFinding;
  assert outside.indeterminate_findings == noFindings;
  assert outside.exchange_checked == BoolVal(false);
  assert outside.signature_verified == false;
  assert outside.warnings == WarningsOf(outside.verdict);
  assert (outside.verdict == "INPUT_REFUSED") == (outside.refusal_codes != noCodes);
  assert (outside.verdict == "WITHIN_POLICY") ==
    (outside.refusal_codes == noCodes && outside.outside_findings == noFindings &&
     outside.indeterminate_findings == noFindings);
  assert (outside.verdict == "OUTSIDE_POLICY") ==
    (outside.refusal_codes == noCodes && outside.outside_findings != noFindings);
  assert (outside.verdict == "INDETERMINATE") ==
    (outside.refusal_codes == noCodes && outside.outside_findings == noFindings &&
     outside.indeterminate_findings != noFindings);
  assert outside.warnings == (if outside.refusal_codes != noCodes then ["INPUT_REFUSED"]
    else if outside.outside_findings != noFindings then ["OUTSIDE_POLICY"]
    else if outside.indeterminate_findings != noFindings then ["INDETERMINATE"]
    else noFindings);
  assert (outside.warnings == noFindings) == (outside.verdict == "WITHIN_POLICY");
  assert (outside.exchange_checked == NoBool) == (outside.verdict == "INPUT_REFUSED");
  assert outside.verdict == "OUTSIDE_POLICY";
  assert outside.verdict != "INPUT_REFUSED";
  assert outside.verdict != "INDETERMINATE";
  assert outside.verdict != "WITHIN_POLICY";
  assert outside.warnings != noFindings;
}
// ---- witness: decision values for the three verdicts and the refusal shape ----

method Witness()
{
  reveal WarningsOf();
  var noCodes: seq<seq<char>> := [];
  var noFindings: seq<seq<char>> := [];
  var refusedFlag: seq<seq<char>> := ["INPUT_REFUSED"];
  var oneCode: seq<seq<char>> := ["CLAIMS_NOT_OBJECT"];
  var ok := TwinCompute(noCodes, noFindings, noFindings, BoolVal(false));
  assert ok.verdict == "WITHIN_POLICY";
  assert ok.warnings == noFindings;
  assert ok.exchange_checked == BoolVal(false);
  var bad := TwinCompute(oneCode, noFindings, noFindings, NoBool);
  assert bad.verdict == "INPUT_REFUSED";
  assert bad.exchange_checked == NoBool;
  assert bad.warnings == refusedFlag;
}


