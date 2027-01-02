// Target: art-32-a2a-agent-card-trust-chain-validator
//
// Model of compute(pp) over the raw input, tagged. The twin driver only tags and
// converts JavaScript values; every decision is made here. Numbers are exact
// rationals (or NaN / the infinities), string values are UTF-16 code units, and the
// trust determination is an int code (0=fail, 1=warn, 2=pass). NO float types.
//
// Driver-supplied conversions:
//   VStr.num    = Number(s)
//   VStr.parsed = [JSON.parse(s)] when it parses, [] when it throws
//   VArr/VObj   : id = reference identity, num = Number(v), str = String(v),
//                 conv = false when either conversion throws
//   VNum.str    = String(x)
//   VOther      = any non-JSON shape (function, symbol, bigint, class instance,
//                 sparse or decorated array, cycle)

datatype Num = NNaN | NPInf | NNInf | NFin(n: int, d: int)

datatype V =
  | VUndef
  | VNull
  | VBool(b: bool)
  | VNum(num: Num, str: seq<int>)
  | VStr(s: seq<int>, num: Num, parsed: seq<V>)
  | VArr(id: int, elems: seq<V>, num: Num, str: seq<int>, conv: bool)
  | VObj(id: int, fields: map<string, V>, num: Num, str: seq<int>, conv: bool)
  | VOther

datatype Tally = Tally(p: nat, f: nat, w: nat)

// one entry of output_payload.checks; note is [] where the kernel leaves it undefined
datatype Check = Check(code: seq<int>, status: seq<int>, note: seq<seq<int>>)

datatype Out = Out(
  in_domain: bool,
  trust_determination: int,
  pass_count: int,
  fail_count: int,
  warn_count: int,
  card_schema_ok: bool,
  signature_block_present: bool,
  no_scope_escalation: bool,
  no_expired_links: bool,
  checks: seq<Check>
)

// ---- JavaScript semantics ----

function Truthy(v: V): bool {
  match v
  case VUndef => false
  case VNull => false
  case VBool(b) => b
  case VNum(x, _) => !(x.NNaN? || (x.NFin? && x.n == 0))
  case VStr(s, _, _) => |s| > 0
  case VArr(_, _, _, _, _) => true
  case VObj(_, _, _, _, _) => true
  case VOther => true
}

function Get(v: V, k: string): V {
  if v.VObj? && k in v.fields then v.fields[k] else VUndef
}

predicate Nullish(v: V) { v.VUndef? || v.VNull? }

predicate Convertible(v: V) { (v.VArr? || v.VObj?) ==> v.conv }

function ToNum(v: V): Num {
  match v
  case VUndef => NNaN
  case VNull => NFin(0, 1)
  case VBool(b) => NFin(if b then 1 else 0, 1)
  case VNum(x, _) => x
  case VStr(_, x, _) => x
  case VArr(_, _, x, _, _) => x
  case VObj(_, _, x, _, _) => x
  case VOther => NNaN
}

function ToStr(v: V): seq<int> {
  match v
  case VNum(_, t) => t
  case VStr(s, _, _) => s
  case VArr(_, _, _, t, _) => t
  case VObj(_, _, _, t, _) => t
  case _ => []
}

// a <= b over JavaScript numbers (denominators are positive)
predicate NumLe(a: Num, b: Num) {
  if a.NNaN? || b.NNaN? then false
  else if a.NNInf? || b.NPInf? then true
  else if a.NPInf? || b.NNInf? then false
  else a.n * b.d <= b.n * a.d
}

predicate NumGt0(a: Num) { a.NPInf? || (a.NFin? && a.n > 0) }

predicate NumEq(a: Num, b: Num) { NumLe(a, b) && NumLe(b, a) }

predicate StrictEq(a: V, b: V) {
  match a
  case VUndef => b.VUndef?
  case VNull => b.VNull?
  case VBool(x) => b.VBool? && b.b == x
  case VNum(x, _) => b.VNum? && NumEq(x, b.num)
  case VStr(s, _, _) => b.VStr? && b.s == s
  case VArr(i, _, _, _, _) => b.VArr? && b.id == i
  case VObj(i, _, _, _, _) => b.VObj? && b.id == i
  case VOther => false
}

predicate SameValueZero(a: V, b: V) {
  StrictEq(a, b) || (a.VNum? && b.VNum? && a.num.NNaN? && b.num.NNaN?)
}

predicate Includes(xs: seq<V>, x: V) {
  |xs| > 0 && (SameValueZero(xs[0], x) || Includes(xs[1..], x))
}

predicate IsSpace(c: int) {
  (9 <= c <= 13) || c == 32 || c == 160 || c == 5760 || (8192 <= c <= 8202) ||
  c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}

predicate NoSpace(s: seq<int>) {
  |s| == 0 || (!IsSpace(s[0]) && NoSpace(s[1..]))
}

predicate StartsWith(s: seq<int>, p: seq<int>) { |p| <= |s| && s[..|p|] == p }

const Https: seq<int> := [104, 116, 116, 112, 115, 58, 47, 47]
const Http: seq<int> := [104, 116, 116, 112, 58, 47, 47]

// /^https?:\/\/[^\s]+$/
predicate UriShape(s: seq<int>) {
  (StartsWith(s, Https) && |s| > |Https| && NoSpace(s[|Https|..])) ||
  (StartsWith(s, Http) && |s| > |Http| && NoSpace(s[|Http|..]))
}

function SafeJson(v: V): V {
  if v.VStr? then (if |v.parsed| > 0 then v.parsed[0] else VNull)
  else if Truthy(v) then v else VNull
}

function CardOf(pp: V): V { SafeJson(Get(pp, "agent_card")) }

function Links(pp: V): seq<V> {
  var raw := Get(pp, "delegation_chain");
  var chain := if raw.VArr? then raw else if Truthy(raw) then SafeJson(raw) else VUndef;
  if chain.VArr? then chain.elems else []
}

function SpendOf(pp: V): V { Get(pp, "spend_policy") }

// ---- agent card ----

predicate NonEmptyStr(v: V) { v.VStr? && |v.s| > 0 }

predicate HttpsUrl(c: V) { Get(c, "url").VStr? && StartsWith(Get(c, "url").s, Https) }

predicate SkillsPresent(c: V) { Get(c, "skills").VArr? && |Get(c, "skills").elems| > 0 }

function Skills(c: V): seq<V> { if Get(c, "skills").VArr? then Get(c, "skills").elems else [] }

function Extensions(c: V): seq<V> {
  var e := Get(Get(c, "capabilities"), "extensions");
  if e.VArr? then e.elems else []
}

function Signatures(c: V): seq<V> {
  if Get(c, "signatures").VArr? then Get(c, "signatures").elems else []
}

predicate SigComplete(s: V) { Truthy(Get(s, "protected")) && Truthy(Get(s, "signature")) }

predicate AllSigsComplete(xs: seq<V>) {
  |xs| == 0 || (SigComplete(xs[0]) && AllSigsComplete(xs[1..]))
}

predicate AllUriStrings(xs: seq<V>) {
  |xs| == 0 || (Get(xs[0], "uri").VStr? && AllUriStrings(xs[1..]))
}

function UriText(e: V): seq<int> {
  var u := Get(e, "uri");
  if Truthy(u) then ToStr(u) else []
}

predicate AllUriShapes(xs: seq<V>) {
  |xs| == 0 || (UriShape(UriText(xs[0])) && AllUriShapes(xs[1..]))
}

function Add(a: Tally, b: Tally): Tally { Tally(a.p + b.p, a.f + b.f, a.w + b.w) }

function PassFail(ok: bool): Tally { if ok then Tally(1, 0, 0) else Tally(0, 1, 0) }

function PassWarn(ok: bool): Tally { if ok then Tally(1, 0, 0) else Tally(0, 0, 1) }

function SkillTally(xs: seq<V>): Tally {
  if |xs| == 0 then Tally(0, 0, 0)
  else Add(PassWarn(Truthy(xs[0]) && Truthy(Get(xs[0], "id")) && Truthy(Get(xs[0], "name"))), SkillTally(xs[1..]))
}

function ExtTally(xs: seq<V>): Tally {
  if |xs| == 0 then Tally(0, 0, 0)
  else Add(PassFail(AllUriStrings(xs)), PassWarn(AllUriShapes(xs)))
}

function SigTally(c: V): Tally {
  if |Signatures(c)| > 0 then PassFail(AllSigsComplete(Signatures(c)))
  else if Truthy(Get(c, "verificationMethod")) || Truthy(Get(c, "securitySchemes")) then Tally(0, 0, 1)
  else Tally(0, 1, 0)
}

predicate CoreFail(c: V) {
  !NonEmptyStr(Get(c, "name")) || !NonEmptyStr(Get(c, "url")) || !NonEmptyStr(Get(c, "version")) ||
  !NonEmptyStr(Get(c, "protocolVersion")) || !Get(c, "capabilities").VObj? || !SkillsPresent(c)
}

opaque function CardTally(c: V): Tally {
  if !c.VObj? then Tally(0, 1, 0)
  else
    var strs := Add(Add(PassFail(NonEmptyStr(Get(c, "name"))), PassFail(NonEmptyStr(Get(c, "url")))),
                    Add(PassFail(NonEmptyStr(Get(c, "version"))), PassFail(NonEmptyStr(Get(c, "protocolVersion")))));
    var shape := Add(PassWarn(HttpsUrl(c)), Add(PassFail(Get(c, "capabilities").VObj?), PassFail(SkillsPresent(c))));
    Add(Add(strs, shape), Add(SkillTally(Skills(c)), Add(ExtTally(Extensions(c)), SigTally(c))))
}

// only CARD-NAM/URL/VER/PRO/CAP/SKL count: a non-object card leaves the schema line valid
opaque predicate CardBad(pp: V) { CardOf(pp).VObj? && CoreFail(CardOf(pp)) }

opaque predicate SigOk(pp: V) {
  var c := CardOf(pp);
  c.VObj? && |Signatures(c)| > 0 && AllSigsComplete(Signatures(c))
}

// ---- delegation chain ----

function ScopeList(link: V): seq<V> {
  var s := Get(link, "scope");
  if s.VArr? then s.elems else [s]
}

predicate AnyNotIn(cur: seq<V>, prev: seq<V>) {
  |cur| > 0 && (!Includes(prev, cur[0]) || AnyNotIn(cur[1..], prev))
}

predicate HasDays(link: V) { !Nullish(Get(link, "valid_days")) }

predicate Expired(link: V) { HasDays(link) && !NumGt0(ToNum(Get(link, "valid_days"))) }

function DaysTally(link: V): Tally {
  if HasDays(link) then
    Add(PassWarn(NumLe(ToNum(Get(link, "valid_days")), NFin(90, 1))), PassFail(NumGt0(ToNum(Get(link, "valid_days")))))
  else Tally(0, 0, 1)
}

function LinkTally(link: V): Tally {
  Add(PassFail(Truthy(Get(link, "issuer")) && Truthy(Get(link, "subject")) && Truthy(Get(link, "scope"))), DaysTally(link))
}

function PairTally(prev: V, link: V): Tally {
  Add(PassFail(StrictEq(Get(link, "issuer"), Get(prev, "subject"))), PassFail(!AnyNotIn(ScopeList(link), ScopeList(prev))))
}

function LinksFrom(xs: seq<V>, i: nat): Tally
  decreases |xs| - i
{
  if i >= |xs| then Tally(0, 0, 0)
  else
    var pair := if i > 0 then PairTally(xs[i - 1], xs[i]) else Tally(0, 0, 0);
    Add(Add(LinkTally(xs[i]), pair), LinksFrom(xs, i + 1))
}

opaque function ChainTally(xs: seq<V>): Tally {
  if |xs| == 0 then Tally(0, 0, 1)
  else Add(PassFail(|xs| <= 4), LinksFrom(xs, 0))
}

predicate EscalatedFrom(xs: seq<V>, i: nat)
  decreases |xs| - i
{
  0 < i < |xs| && (AnyNotIn(ScopeList(xs[i]), ScopeList(xs[i - 1])) || EscalatedFrom(xs, i + 1))
}

opaque predicate ChainEscalated(pp: V) { EscalatedFrom(Links(pp), 1) }

predicate AnyExpired(xs: seq<V>) {
  |xs| > 0 && (Expired(xs[0]) || AnyExpired(xs[1..]))
}

opaque predicate ChainExpired(pp: V) { AnyExpired(Links(pp)) }

// ---- spend policy ----

predicate PositiveCap(v: V) { v.VNum? && NumGt0(v.num) }

opaque function SpendTally(s: V): Tally {
  if !Truthy(s) then Tally(0, 0, 0)
  else if !s.VObj? then Tally(0, 1, 0)
  else
    var tx := Get(s, "per_tx_cap");
    var day := Get(s, "daily_cap");
    Add(Add(PassFail(PositiveCap(tx)), PassFail(PositiveCap(day))),
        PassWarn(day.VNum? && tx.VNum? && NumLe(tx.num, day.num)))
}

// ---- domain: false where compute() throws, or where the shape is not modelled ----

predicate Plain(v: V) { !v.VOther? }

predicate AllPlain(xs: seq<V>) { |xs| == 0 || (Plain(xs[0]) && AllPlain(xs[1..])) }

predicate SkillsOk(xs: seq<V>) {
  |xs| == 0 || (Plain(xs[0]) && Plain(Get(xs[0], "id")) && Plain(Get(xs[0], "name")) && SkillsOk(xs[1..]))
}

predicate ExtsOk(xs: seq<V>) {
  |xs| == 0 ||
  (var u := Get(xs[0], "uri");
   !Nullish(xs[0]) && Plain(xs[0]) && Plain(u) && (Truthy(u) ==> Convertible(u)) && ExtsOk(xs[1..]))
}

// every() stops at the first incomplete signature
predicate SigsOk(xs: seq<V>) {
  |xs| == 0 ||
  (!Nullish(xs[0]) && Plain(xs[0]) && Plain(Get(xs[0], "protected")) &&
   (Truthy(Get(xs[0], "protected")) ==> Plain(Get(xs[0], "signature"))) &&
   (SigComplete(xs[0]) ==> SigsOk(xs[1..])))
}

predicate CardOk(c: V) {
  Plain(c) &&
  (c.VObj? ==>
     Plain(Get(c, "name")) && Plain(Get(c, "version")) && Plain(Get(c, "protocolVersion")) &&
     (Nullish(Get(c, "url")) || Get(c, "url").VStr?) &&
     Plain(Get(c, "capabilities")) && Plain(Get(c, "skills")) && SkillsOk(Skills(c)) &&
     Plain(Get(Get(c, "capabilities"), "extensions")) && ExtsOk(Extensions(c)) &&
     Plain(Get(c, "signatures")) && SigsOk(Signatures(c)) &&
     (|Signatures(c)| == 0 ==>
        Plain(Get(c, "verificationMethod")) && (!Truthy(Get(c, "verificationMethod")) ==> Plain(Get(c, "securitySchemes")))))
}

// join() converts each escalated element
predicate JoinOk(cur: seq<V>, prev: seq<V>) {
  |cur| == 0 || ((!Includes(prev, cur[0]) ==> Convertible(cur[0])) && JoinOk(cur[1..], prev))
}

predicate LinkOk(link: V) {
  !Nullish(link) && Plain(link) && Plain(Get(link, "issuer")) && Plain(Get(link, "subject")) &&
  Plain(Get(link, "scope")) && AllPlain(ScopeList(link)) && Plain(Get(link, "valid_days")) &&
  (HasDays(link) ==> Convertible(Get(link, "valid_days")))
}

predicate LinksOk(xs: seq<V>, i: nat)
  decreases |xs| - i
{
  i >= |xs| ||
  (LinkOk(xs[i]) && (i > 0 ==> JoinOk(ScopeList(xs[i]), ScopeList(xs[i - 1]))) && LinksOk(xs, i + 1))
}

predicate SpendOk(s: V) {
  Plain(s) &&
  (Truthy(s) && s.VObj? ==>
     Plain(Get(s, "per_tx_cap")) && Convertible(Get(s, "per_tx_cap")) &&
     Plain(Get(s, "daily_cap")) && Convertible(Get(s, "daily_cap")))
}

opaque predicate InDomain(pp: V) {
  !Nullish(pp) && Plain(pp) &&
  Plain(Get(pp, "agent_card")) && Plain(Get(pp, "delegation_chain")) && Plain(SpendOf(pp)) &&
  CardOk(CardOf(pp)) && LinksOk(Links(pp), 0) && SpendOk(SpendOf(pp))
}

// ---- checks list ----

function L(s: string): seq<int> { seq(|s|, i requires 0 <= i < |s| => s[i] as int) }

function NatText(n: nat): seq<int>
  decreases n
{
  if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10]
}

// `${v}`
function TemplateText(v: V): seq<int> {
  match v
  case VUndef => L("undefined")
  case VNull => L("null")
  case VBool(b) => if b then L("true") else L("false")
  case _ => ToStr(v)
}

// join(sep): null and undefined elements print as nothing
function Join(xs: seq<V>, sep: seq<int>): seq<int> {
  if |xs| == 0 then []
  else (if Nullish(xs[0]) then [] else TemplateText(xs[0])) + (if |xs| == 1 then [] else sep + Join(xs[1..], sep))
}

function Mk(code: seq<int>, status: string, note: seq<int>): Check {
  Check(code, L(status), if |note| == 0 then [] else [note])
}

function PF(code: seq<int>, ok: bool, note: seq<int>): Check { Mk(code, if ok then "pass" else "fail", note) }

function PW(code: seq<int>, ok: bool, note: seq<int>): Check { Mk(code, if ok then "pass" else "warn", note) }

function SkillEntries(xs: seq<V>, i: nat): seq<Check>
  decreases |xs| - i
{
  if i >= |xs| then []
  else [PW(L("CARD-SK2-") + NatText(i), Truthy(xs[i]) && Truthy(Get(xs[i], "id")) && Truthy(Get(xs[i], "name")),
           L("skill[") + NatText(i) + L("] has id+name"))] + SkillEntries(xs, i + 1)
}

function Lower(c: int): int { if 65 <= c <= 90 then c + 32 else c }

// /ap2|x402|chaingraph/i
predicate KnownAt(s: seq<int>, p: seq<int>) {
  |p| <= |s| && forall k :: 0 <= k < |p| ==> Lower(s[k]) == p[k]
}

predicate KnownUri(s: seq<int>)
  decreases |s|
{
  |s| > 0 && (KnownAt(s, L("ap2")) || KnownAt(s, L("x402")) || KnownAt(s, L("chaingraph")) || KnownUri(s[1..]))
}

function Detected(xs: seq<V>): seq<V> {
  if |xs| == 0 then []
  else (if KnownUri(UriText(xs[0])) then [Get(xs[0], "uri")] else []) + Detected(xs[1..])
}

function ExtEntries(c: V): seq<Check> {
  var e := Get(Get(c, "capabilities"), "extensions");
  if !Truthy(e) || (e.VArr? && |e.elems| == 0) then [Mk(L("CARD-X00"), "info", L("no extensions declared"))]
  else if e.VArr? then
    var joined := Join(Detected(e.elems), L(", "));
    [PF(L("CARD-X01"), AllUriStrings(e.elems), L("all extensions have uri string")),
     PW(L("CARD-X02"), AllUriShapes(e.elems), L("all extension URIs match https?://...")),
     Mk(L("CARD-X03"), "info", L("known extension URIs: [") + (if |joined| == 0 then L("none") else joined) + L("]"))]
  else []
}

function SigEntry(c: V): Check {
  if |Signatures(c)| > 0 then PF(L("CARD-S01"), AllSigsComplete(Signatures(c)), L("all signatures have protected+signature"))
  else if Truthy(Get(c, "verificationMethod")) || Truthy(Get(c, "securitySchemes")) then
    Mk(L("CARD-S01"), "warn", L("verificationMethod/securitySchemes present but no signatures array"))
  else Mk(L("CARD-S01"), "fail", L("no signatures block found"))
}

opaque function CardEntries(c: V): seq<Check> {
  if !c.VObj? then [Mk(L("CARD-00"), "fail", L("agent_card is not an object"))]
  else
    [PF(L("CARD-NAM"), NonEmptyStr(Get(c, "name")), L("name present and non-empty")),
     PF(L("CARD-URL"), NonEmptyStr(Get(c, "url")), L("url present and non-empty")),
     PF(L("CARD-VER"), NonEmptyStr(Get(c, "version")), L("version present and non-empty")),
     PF(L("CARD-PRO"), NonEmptyStr(Get(c, "protocolVersion")), L("protocolVersion present and non-empty")),
     PW(L("CARD-URL2"), HttpsUrl(c), L("url uses https")),
     PF(L("CARD-CAP"), Get(c, "capabilities").VObj?, L("capabilities is non-array object")),
     PF(L("CARD-SKL"), SkillsPresent(c), L("skills non-empty array"))]
    + SkillEntries(Skills(c), 0) + ExtEntries(c) + [SigEntry(c)]
}

function PairEntries(prev: V, link: V, i: nat): seq<Check>
  requires i > 0
{
  var n := NatText(i + 1);
  var esc := Escalated(ScopeList(link), ScopeList(prev));
  [PF(L("DLG-C0") + n, StrictEq(Get(link, "issuer"), Get(prev, "subject")),
      L("link[") + NatText(i) + L("].issuer === chain[") + NatText(i - 1) + L("].subject")),
   PF(L("DLG-E0") + n, |esc| == 0, if |esc| > 0 then L("scope escalation: ") + Join(esc, L(",")) else L("no scope escalation"))]
}

function Escalated(cur: seq<V>, prev: seq<V>): seq<V> {
  if |cur| == 0 then []
  else (if Includes(prev, cur[0]) then [] else [cur[0]]) + Escalated(cur[1..], prev)
}

function DaysEntries(link: V, i: nat): seq<Check> {
  var n := NatText(i + 1);
  var d := Get(link, "valid_days");
  if HasDays(link) then
    [PW(L("DLG-V0") + n, NumLe(ToNum(d), NFin(90, 1)), L("valid_days=") + TemplateText(d) + L(" max=90")),
     PF(L("DLG-X0") + n, NumGt0(ToNum(d)), L("valid_days=") + TemplateText(d) + L(" (<=0 = expired)"))]
  else [Mk(L("DLG-V0") + n, "warn", L("valid_days missing"))]
}

function LinkEntries(xs: seq<V>, i: nat): seq<Check>
  decreases |xs| - i
{
  if i >= |xs| then []
  else
    [PF(L("DLG-L0") + NatText(i + 1), Truthy(Get(xs[i], "issuer")) && Truthy(Get(xs[i], "subject")) && Truthy(Get(xs[i], "scope")),
        L("link[") + NatText(i) + L("]: issuer+subject+scope"))]
    + (if i > 0 then PairEntries(xs[i - 1], xs[i], i) else [])
    + DaysEntries(xs[i], i)
    + LinkEntries(xs, i + 1)
}

opaque function ChainEntries(xs: seq<V>): seq<Check> {
  if |xs| == 0 then [Mk(L("DLG-D00"), "warn", L("delegation_chain is empty or not provided"))]
  else [PF(L("DLG-D01"), |xs| <= 4, L("chain.length=") + NatText(|xs|) + L(" max=4"))] + LinkEntries(xs, 0)
}

opaque function SpendEntries(s: V): seq<Check> {
  if !Truthy(s) then []
  else if !s.VObj? then [Mk(L("SPD-00"), "fail", L("spend_policy is not an object"))]
  else
    var tx := Get(s, "per_tx_cap");
    var day := Get(s, "daily_cap");
    [PF(L("SPD-01"), PositiveCap(tx), L("per_tx_cap=") + TemplateText(tx)),
     PF(L("SPD-02"), PositiveCap(day), L("daily_cap=") + TemplateText(day)),
     PW(L("SPD-03"), day.VNum? && tx.VNum? && NumLe(tx.num, day.num), L("daily_cap >= per_tx_cap"))]
}

opaque function AllChecks(pp: V): seq<Check> {
  CardEntries(CardOf(pp)) + ChainEntries(Links(pp)) + SpendEntries(SpendOf(pp))
}

// ---- totals ----

opaque function PassCount(pp: V): int {
  CardTally(CardOf(pp)).p + ChainTally(Links(pp)).p + SpendTally(SpendOf(pp)).p
}

opaque function FailCount(pp: V): int {
  CardTally(CardOf(pp)).f + ChainTally(Links(pp)).f + SpendTally(SpendOf(pp)).f
}

opaque function WarnCount(pp: V): int {
  CardTally(CardOf(pp)).w + ChainTally(Links(pp)).w + SpendTally(SpendOf(pp)).w
}

method TwinCompute(pp: V) returns (o: Out)
  // SPEC S0
  ensures o.in_domain == InDomain(pp)
  // SPEC S1
  ensures o.trust_determination == (if FailCount(pp) > 0 then 0 else if WarnCount(pp) > 0 then 1 else 2)
  // SPEC S2
  ensures o.card_schema_ok == (CardBad(pp) == false)
  // SPEC S3
  ensures o.signature_block_present == SigOk(pp)
  // SPEC S4
  ensures o.no_scope_escalation == (ChainEscalated(pp) == false)
  // SPEC S5
  ensures o.no_expired_links == (ChainExpired(pp) == false)
  // SPEC S6
  ensures o.fail_count >= 0 && o.pass_count >= 0 && o.warn_count >= 0
  // SPEC S7
  ensures o.pass_count == PassCount(pp)
  // SPEC S8
  ensures o.fail_count == FailCount(pp)
  // SPEC S9
  ensures o.warn_count == WarnCount(pp)
  // SPEC S10
  ensures o.checks == AllChecks(pp)
{
  var card := CardTally(CardOf(pp));
  var deleg := ChainTally(Links(pp));
  var spend := SpendTally(SpendOf(pp));
  var passes := card.p + deleg.p + spend.p;
  var fails := card.f + deleg.f + spend.f;
  var warns := card.w + deleg.w + spend.w;
  var tcode: int;
  if fails > 0 { tcode := 0; } else { if warns > 0 { tcode := 1; } else { tcode := 2; } }
  var entries := CardEntries(CardOf(pp)) + ChainEntries(Links(pp)) + SpendEntries(SpendOf(pp));
  o := Out(InDomain(pp), tcode, passes, fails, warns, CardBad(pp) == false, SigOk(pp), ChainEscalated(pp) == false, ChainExpired(pp) == false, entries);
  reveal AllChecks();
  reveal PassCount();
  reveal FailCount();
  reveal WarnCount();
}

method TwinComputeFull(pp: V) returns (o: Out)
{
  o := TwinCompute(pp);
}

lemma TrustCodeValid(c: int)
  requires c == 0 || c == 1 || c == 2
  ensures c >= 0
{
}

// an empty input fails (no card object) while the card schema line stays valid
lemma EmptyInputSchemaLineStaysValid(pp: V)
  requires pp == VObj(0, map[], NNaN, [], true)
  ensures InDomain(pp) && !CardBad(pp) && FailCount(pp) == 1 && WarnCount(pp) == 1
{
  reveal FailCount();
  reveal WarnCount();
  reveal InDomain();
  reveal CardBad();
  reveal CardTally();
  reveal ChainTally();
  reveal SpendTally();
}

method AssertSpec(pp: V)
{
  var o := TwinCompute(pp);
  assert o.in_domain == InDomain(pp);   // SPEC S0
  assert o.trust_determination == (if FailCount(pp) > 0 then 0 else if WarnCount(pp) > 0 then 1 else 2);   // SPEC S1
  assert o.card_schema_ok == (CardBad(pp) == false);   // SPEC S2
  assert o.signature_block_present == SigOk(pp);   // SPEC S3
  assert o.no_scope_escalation == (ChainEscalated(pp) == false);   // SPEC S4
  assert o.no_expired_links == (ChainExpired(pp) == false);   // SPEC S5
  assert o.fail_count >= 0 && o.pass_count >= 0 && o.warn_count >= 0;   // SPEC S6
  assert o.pass_count == PassCount(pp);   // SPEC S7
  assert o.fail_count == FailCount(pp);   // SPEC S8
  assert o.warn_count == WarnCount(pp);   // SPEC S9
  assert o.checks == AllChecks(pp);   // SPEC S10
}
