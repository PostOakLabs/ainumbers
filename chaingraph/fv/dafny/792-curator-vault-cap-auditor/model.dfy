// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
// Property read on a plain object. Anything else has no such property.
function Get(v: J, k: string): Opt { if v.JObj? then Find(v.o, U(k)) else None }

// MODEL
function NatStr(n: int): str requires 0 <= n decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
// JSON.stringify of a parsed JSON value.
function HexDigit(d: int): int { if d < 10 then 48 + d else 87 + d }
function Escape(c: int): str {
  if c == 34 then [92, 34] else if c == 92 then [92, 92] else if c == 8 then [92, 98] else if c == 9 then [92, 116] else if c == 10 then [92, 110]
  else if c == 12 then [92, 102] else if c == 13 then [92, 114]
  else if c < 32 then [92, 117, 48, 48, HexDigit(c / 16), HexDigit(c % 16)]
  else [c]
}
function LoneEscape(c: int): str { [92, 117, HexDigit(c / 4096 % 16), HexDigit(c / 256 % 16), HexDigit(c / 16 % 16), HexDigit(c % 16)] }
function Body(s: str): str decreases |s| {
  if |s| == 0 then []
  else if 55296 <= s[0] <= 56319 && |s| > 1 && 56320 <= s[1] <= 57343 then [s[0], s[1]] + Body(s[2..])
  else if 55296 <= s[0] <= 57343 then LoneEscape(s[0]) + Body(s[1..])
  else Escape(s[0]) + Body(s[1..])
}
function Quote(s: str): str { [34] + Body(s) + [34] }
function Json(v: J): str decreases v {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => Quote(s)
  case JArr(a) => U("[") + Items(a) + U("]")
  case JObj(o) => U("{") + Members(o) + U("}")
}
function Items(a: seq<J>): str decreases a {
  if |a| == 0 then [] else if |a| == 1 then Json(a[0]) else Json(a[0]) + U(",") + Items(a[1..])
}
function Members(o: seq<(str, J)>): str decreases o {
  if |o| == 0 then []
  else
    var p := o[0];
    assert o[0] in o && p.1 < p;
    if |o| == 1 then Quote(p.0) + U(":") + Json(p.1) else Quote(p.0) + U(":") + Json(p.1) + U(",") + Members(o[1..])
}

const MaxSafe: int := 9007199254740991
const MaxDepth: int := 504
const MaxElements: int := 199000

// The hash-limit walk: object keys in code-unit order, first refusal wins.
predicate Before(a: str, b: str) decreases |a| {
  if |b| == 0 then false else if |a| == 0 then true else if a[0] != b[0] then a[0] < b[0] else Before(a[1..], b[1..])
}
function Insert(p: (str, J), s: seq<(str, J)>): seq<(str, J)> decreases |s| {
  if |s| == 0 then [p] else if Before(s[0].0, p.0) then [s[0]] + Insert(p, s[1..]) else [p] + s
}
function Sorted(o: seq<(str, J)>): seq<(str, J)> decreases |o| { if |o| == 0 then [] else Insert(o[0], Sorted(o[1..])) }
datatype W = Fine(n: int) | Stop(reason: str)
function Rank(depth: int): nat { if depth > MaxDepth then 0 else MaxDepth + 1 - depth }
function Walk(v: J, path: str, depth: int, n: int): W decreases Rank(depth), 1, 0 {
  if depth > MaxDepth then Stop(U("REFUSED_INPUT_HASH_LIMIT: ") + path + U(": too_deep"))
  else if n + 1 > MaxElements then Stop(U("REFUSED_INPUT_HASH_LIMIT: ") + path + U(": too_many_values"))
  else
    match v
    case JNum(r, _) =>
      if r == r.Floor as real && (r.Floor > MaxSafe || r.Floor < -MaxSafe) then Stop(U("REFUSED_INPUT_UNSAFE_NUMBER: ") + path + U(": unsafe_integer")) else Fine(n + 1)
    case JArr(a) => WalkItems(a, 0, |a|, path, depth, n + 1)
    case JObj(o) =>
      var m := Sorted(o);
      WalkMembers(m, 0, |m|, path, depth, n + 1)
    case _ => Fine(n + 1)
}
// Halving keeps the recursion shallow on long lists.
function WalkItems(a: seq<J>, lo: nat, hi: nat, path: str, depth: int, n: int): W requires lo <= hi <= |a| && depth <= MaxDepth decreases Rank(depth), 0, hi - lo {
  if lo == hi then Fine(n)
  else if hi - lo == 1 then Walk(a[lo], path + U("[") + NatStr(lo) + U("]"), depth + 1, n)
  else
    var mid := (lo + hi) / 2;
    var r := WalkItems(a, lo, mid, path, depth, n);
    if r.Stop? then r else WalkItems(a, mid, hi, path, depth, r.n)
}
function WalkMembers(o: seq<(str, J)>, lo: nat, hi: nat, path: str, depth: int, n: int): W requires lo <= hi <= |o| && depth <= MaxDepth decreases Rank(depth), 0, hi - lo {
  if lo == hi then Fine(n)
  else if hi - lo == 1 then Walk(o[lo].1, path + U(".") + o[lo].0, depth + 1, n)
  else
    var mid := (lo + hi) / 2;
    var r := WalkMembers(o, lo, mid, path, depth, n);
    if r.Stop? then r else WalkMembers(o, mid, hi, path, depth, r.n)
}

// Binary64 rounding of a whole number (ties to even), as Number(bigint), + and * do.
const P53: int := 9007199254740992
function Ulp(n: int, u: int): int requires u > 0 ensures Ulp(n, u) > 0 decreases n - u * P53 + 1 { if n < u * P53 then u else Ulp(n, 2 * u) }
function Near(n: int): int {
  if n <= P53 then n
  else
    var u := Ulp(n, 1);
    var q := n / u;
    var r := n % u;
    if 2 * r > u || (2 * r == u && q % 2 == 1) then (q + 1) * u else q * u
}
function Number(n: int): int { if n < 0 then -Near(-n) else Near(n) }

predicate IsInt(v: Opt) { v.Some? && v.v.JNum? && v.v.r == v.v.r.Floor as real && -MaxSafe <= v.v.r.Floor <= MaxSafe }
function IntOf(v: Opt): int { if v.Some? && v.v.JNum? then v.v.r.Floor else 0 }
predicate Count(v: Opt) { IsInt(v) && IntOf(v) >= 0 }
predicate Bp(v: Opt) { IsInt(v) && 0 <= IntOf(v) <= 1000000 }
predicate Declared(v: Opt) { v.Some? && !v.v.JNull? }
function Prop(v: Opt, k: string): Opt { if v.Some? then Get(v.v, k) else None }
predicate Truthy(v: Opt) {
  v.Some? && match v.v
  case JNull => false
  case JBool(b) => b
  case JNum(r, _) => r != 0.0
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}
function OrEmpty(v: Opt): Opt { if Truthy(v) then v else Some(JObj([])) }
function Need(missing: bool, msg: str): seq<str> { if missing then [msg] else [] }

const Profiles: seq<string> := ["morpho_vault_v2", "generic"]
const Classes: seq<string> := ["rwa_treasury", "rwa_credit", "defi_lending", "other"]
predicate IsText(v: Opt, t: string) { v.Some? && v.v.JStr? && v.v.s == U(t) }
predicate ClassName(v: Opt) { IsText(v, "rwa_treasury") || IsText(v, "rwa_credit") || IsText(v, "defi_lending") || IsText(v, "other") }

function MarketReasons(m: J, i: nat): seq<str> {
  var at := U("snapshot.markets[") + NatStr(i) + U("]");
  var lbl := Get(m, "market_label");
  var a := Get(m, "allocated_minor");
  var abs := Get(m, "abs_cap_minor");
  var rel := Get(m, "rel_cap_bp");
  var w := Get(m, "withdrawable_minor");
  Need(!Truthy(Some(m)) || !(lbl.Some? && lbl.v.JStr? && 1 <= |lbl.v.s| <= 120), at + U(".market_label must be a declared label string of 1-120 characters")) +
  Need(!ClassName(Get(m, "asset_class")), at + U(".asset_class must be one of rwa_treasury | rwa_credit | defi_lending | other")) +
  Need(!Count(a), at + U(".allocated_minor must be a non-negative safe integer")) +
  Need(Declared(abs) && !Count(abs), at + U(".abs_cap_minor must be a non-negative safe integer when declared")) +
  Need(Declared(rel) && !Bp(rel), at + U(".rel_cap_bp must be an integer in [0, 1000000] when declared")) +
  Need(Declared(w) && !Count(w), at + U(".withdrawable_minor must be a non-negative safe integer when declared"))
}
function AllMarketReasons(ms: seq<J>, i: nat): seq<str> requires i <= |ms| decreases |ms| - i {
  if i == |ms| then [] else MarketReasons(ms[i], i) + AllMarketReasons(ms, i + 1)
}
function CapKeyReasons(o: seq<(str, J)>): seq<str> decreases |o| {
  if |o| == 0 then []
  else
    var k := o[0].0;
    var known := k == U("rwa_treasury") || k == U("rwa_credit") || k == U("defi_lending") || k == U("other");
    (if !known then [U("mandate.max_per_asset_class_bp key \"") + k + U("\" is outside the declared asset_class enum")]
     else Need(!Bp(Some(o[0].1)), U("mandate.max_per_asset_class_bp.") + k + U(" must be an integer in [0, 1000000]"))) + CapKeyReasons(o[1..])
}

// The object the tool reads: empty when the input is not a plain object or fails the walk.
function HashReasons(raw: J): seq<str> {
  if !raw.JObj? then [U("REFUSED_INPUT_WRONG_TYPE: policy_parameters must be a plain object")]
  else
    var w := Walk(raw, U("pp"), 1, 0);
    if w.Stop? then [w.reason] else []
}
function Used(raw: J): J { if HashReasons(raw) == [] then raw else JObj([]) }
function Snap(pp: J): Opt { OrEmpty(Get(pp, "snapshot")) }
function Mandate(pp: J): Opt { OrEmpty(Get(pp, "mandate")) }
function MarketList(pp: J): seq<J> { var m := Prop(Snap(pp), "markets"); if m.Some? && m.v.JArr? then m.v.a else [] }
predicate NullMarket(pp: J) { exists i | 0 <= i < |MarketList(pp)| :: MarketList(pp)[i] == JNull }

function InputReasons(raw: J): seq<str> {
  var pp := Used(raw);
  var profile := Get(pp, "profile");
  var got := if profile.None? || profile.v.JNull? then U("undefined") else Json(profile.v);
  var total := Prop(Snap(pp), "total_assets_minor");
  var idle := Prop(Snap(pp), "idle_minor");
  var man := Mandate(pp);
  var caps := Prop(man, "max_per_asset_class_bp");
  var rwa := Prop(man, "min_rwa_bp");
  var defi := Prop(man, "max_defi_bp");
  var red := Get(pp, "redemptions");
  HashReasons(raw) +
  Need(!IsText(profile, "morpho_vault_v2") && !IsText(profile, "generic"), U("profile must be one of morpho_vault_v2 | generic (got ") + got + U("); generic carries caller-declared cap semantics")) +
  Need(!Count(total), U("snapshot.total_assets_minor must be a non-negative safe integer")) +
  Need(!Count(idle), U("snapshot.idle_minor must be a non-negative safe integer")) +
  (if |MarketList(pp)| == 0 then [U("snapshot.markets must be a non-empty array of declared market rows")] else AllMarketReasons(MarketList(pp), 0)) +
  Need(!Bp(Prop(man, "max_per_market_bp")), U("mandate.max_per_market_bp must be an integer in [0, 1000000]")) +
  (if caps.None? then []
   else if !caps.v.JObj? then [U("mandate.max_per_asset_class_bp must be an object of asset_class -> integer bp when declared (present null or wrong type refuses)")]
   else CapKeyReasons(caps.v.o)) +
  Need(!Bp(Prop(man, "min_idle_bp")), U("mandate.min_idle_bp must be an integer in [0, 1000000]")) +
  Need(Declared(rwa) && !Bp(rwa), U("mandate.min_rwa_bp must be an integer in [0, 1000000] when declared")) +
  Need(Declared(defi) && !Bp(defi), U("mandate.max_defi_bp must be an integer in [0, 1000000] when declared")) +
  (if !Declared(red) then []
   else Need(!Truthy(red) || !Count(Prop(red, "pending_minor")), U("redemptions.pending_minor must be a non-negative safe integer")) +
        Need(!Truthy(red) || !Count(Prop(red, "horizon_hours")), U("redemptions.horizon_hours must be a non-negative safe integer")))
}

datatype Market = Market(name: str, cls: string, alloc: int, abs: Cap, rel: Cap, wd: Cap)
datatype Cap = NoCap | Lim(v: int)
function CapOf(v: Opt): Cap { if Declared(v) then Lim(IntOf(v)) else NoCap }
function ClassOf(v: Opt): string {
  if IsText(v, "rwa_treasury") then "rwa_treasury" else if IsText(v, "rwa_credit") then "rwa_credit" else if IsText(v, "defi_lending") then "defi_lending" else "other"
}
function Row(m: J): Market {
  var l := Get(m, "market_label");
  Market(if l.Some? && l.v.JStr? then l.v.s else [], ClassOf(Get(m, "asset_class")), IntOf(Get(m, "allocated_minor")),
    CapOf(Get(m, "abs_cap_minor")), CapOf(Get(m, "rel_cap_bp")), CapOf(Get(m, "withdrawable_minor")))
}
function Rows(ms: seq<J>): seq<Market> { seq(|ms|, i requires 0 <= i < |ms| => Row(ms[i])) }

function FloorBp(num: int, den: int): int requires num >= 0 { if den <= 0 then 0 else Number((num * 10000) / den) }
datatype Breach = Absolute(name: str, alloc: int, cap: int, excess: int) | Relative(name: str, alloc: int, capBp: int, observed: int)
function CapBreaches(ms: seq<Market>, total: int): seq<Breach> requires forall m | m in ms :: m.alloc >= 0 decreases |ms| {
  if |ms| == 0 then []
  else
    var m := ms[0];
    assert m in ms;
    (if m.abs.Lim? && m.alloc > m.abs.v then [Absolute(m.name, m.alloc, m.abs.v, Number(m.alloc - m.abs.v))] else []) +
    (if m.rel.Lim? && m.alloc * 10000 > m.rel.v * total then [Relative(m.name, m.alloc, m.rel.v, FloorBp(m.alloc, total))] else []) +
    CapBreaches(ms[1..], total)
}
datatype Side = NoSide | BelowMin | AboveMax
datatype Mb = Mb(scope: string, name: str, limit: int, observed: int, side: Side)
function MarketBreaches(ms: seq<Market>, limit: int, total: int): seq<Mb> requires forall m | m in ms :: m.alloc >= 0 decreases |ms| {
  if |ms| == 0 then []
  else
    var m := ms[0];
    assert m in ms;
    (if m.alloc * 10000 > limit * total then [Mb("market", m.name, limit, FloorBp(m.alloc, total), NoSide)] else []) + MarketBreaches(ms[1..], limit, total)
}
function ClassSum(ms: seq<Market>, c: string): int decreases |ms| {
  if |ms| == 0 then 0 else (if ms[0].cls == c then ms[0].alloc else 0) + ClassSum(ms[1..], c)
}
function ClassBreach(ms: seq<Market>, caps: Opt, c: string, total: int): seq<Mb> requires forall m | m in ms :: m.alloc >= 0 {
  var cap := Prop(caps, c);
  var sum := ClassSum(ms, c);
  SumNonNeg(ms, c);
  if Declared(cap) && sum * 10000 > IntOf(cap) * total then [Mb("asset_class", U(c), IntOf(cap), FloorBp(sum, total), NoSide)] else []
}
lemma SumNonNeg(ms: seq<Market>, c: string)
  requires forall m | m in ms :: m.alloc >= 0
  ensures ClassSum(ms, c) >= 0
  decreases |ms|
{ if |ms| > 0 { assert ms[0] in ms; SumNonNeg(ms[1..], c); } }
function MandateBreaches(ms: seq<Market>, man: Opt, idle: int, total: int): seq<Mb> requires idle >= 0 && forall m | m in ms :: m.alloc >= 0 {
  var caps := Prop(man, "max_per_asset_class_bp");
  var minIdle := IntOf(Prop(man, "min_idle_bp"));
  var rwaMin := Prop(man, "min_rwa_bp");
  var defiMax := Prop(man, "max_defi_bp");
  var rwa := ClassSum(ms, "rwa_treasury") + ClassSum(ms, "rwa_credit");
  var defi := ClassSum(ms, "defi_lending");
  SumNonNeg(ms, "rwa_treasury");
  SumNonNeg(ms, "rwa_credit");
  SumNonNeg(ms, "defi_lending");
  MarketBreaches(ms, IntOf(Prop(man, "max_per_market_bp")), total) +
  ClassBreach(ms, caps, "rwa_treasury", total) + ClassBreach(ms, caps, "rwa_credit", total) +
  ClassBreach(ms, caps, "defi_lending", total) + ClassBreach(ms, caps, "other", total) +
  (if idle * 10000 < minIdle * total then [Mb("idle", U("idle_minor"), minIdle, FloorBp(idle, total), BelowMin)] else []) +
  (if Declared(rwaMin) && rwa * 10000 < IntOf(rwaMin) * total then [Mb("asset_class", U("rwa_treasury+rwa_credit"), IntOf(rwaMin), FloorBp(rwa, total), BelowMin)] else []) +
  (if Declared(defiMax) && defi * 10000 > IntOf(defiMax) * total then [Mb("asset_class", U("defi_lending"), IntOf(defiMax), FloorBp(defi, total), AboveMax)] else [])
}
function AllocSum(ms: seq<Market>): int decreases |ms| { if |ms| == 0 then 0 else ms[0].alloc + AllocSum(ms[1..]) }
function WdSum(ms: seq<Market>): int decreases |ms| { if |ms| == 0 then 0 else (if ms[0].wd.Lim? then ms[0].wd.v else 0) + WdSum(ms[1..]) }
predicate AnyNoWd(ms: seq<Market>) decreases |ms| { |ms| > 0 && (ms[0].wd.NoCap? || AnyNoWd(ms[1..])) }

datatype Top = NoTop | Largest(name: str, share: int)
datatype Conc = Conc(top: Top, hhi: int)
// Running state over the markets, first to last.
function Concentrate(ms: seq<Market>, total: int, top: Top, hhi: int): Conc requires forall m | m in ms :: m.alloc >= 0 decreases |ms| {
  if |ms| == 0 then Conc(top, hhi)
  else
    var m := ms[0];
    assert m in ms;
    var share := FloorBp(m.alloc, total);
    var next := Number(hhi + Number(share * share));
    Concentrate(ms[1..], total, if top.NoTop? || share > top.share then Largest(m.name, share) else top, next)
}

datatype Coverage = NoCov | Cov(horizon: int, pending: int, available: int, floor: bool, shortfall: int, covered: bool)
datatype Out = Threw
             | Refused(verdict: string, warnings: seq<string>, scope: string, reasons: seq<str>)
             | Done(profile: str, context: string, total: int, idlePlus: int, delta: int, conserved: bool, caps: seq<Breach>,
                    breaches: seq<Mb>, top: Top, hhi: int, coverage: Coverage, verdict: string, warnings: seq<string>, scope: string, primary: string)

const Scope: string := "Values-only audit of a declared curator allocation snapshot against per-market caps (absolute + relative) and a caller-declared mandate. No on-chain reads, no pricing: share pricing is the art-610 (ERC-4626 share math) domain and async redemption state is the art-611 (ERC-7540 request accounting) domain \U{2014} this node reads declaredminor-unit values only. Asset classes are a fixed declared enum. No curator or platform is named by this node."
const Context: string := "no division: relative comparisons are exact integer cross-multiplications (value * 10000 vs bp * total_assets_minor); reported shares are floored to integer basis points"
const Primary: string := "Morpho docs, Liquidity curation concepts page, https://docs.morpho.org/curate/concepts/liquidity/, pinned edition 2026-10-30, sha256 e7b67e7064ef64eb747e2a2eef6a4c48337ed2a0598d7561d32aa3e8c7decbc7"

predicate Faults(raw: J) { NullMarket(Used(raw)) }
function Model(raw: J): Out {
  var pp := Used(raw);
  if Faults(raw) then Threw
  else
    var reasons := InputReasons(raw);
    if |reasons| > 0 then Refused("INDETERMINATE", ["CURATOR_VAULT_CAPS_INDETERMINATE", "CURATOR_VAULT_CAPS_MALFORMED_INPUT"], Scope, reasons)
    else
      var ms := Rows(MarketList(pp));
      if !(forall m | m in ms :: m.alloc >= 0) || IntOf(Prop(Snap(pp), "idle_minor")) < 0 then Threw
      else
        var total := IntOf(Prop(Snap(pp), "total_assets_minor"));
        var idle := IntOf(Prop(Snap(pp), "idle_minor"));
        var idlePlus := idle + AllocSum(ms);
        var delta := total - idlePlus;
        var conserved := delta == 0;
        var caps := CapBreaches(ms, total);
        var breaches := MandateBreaches(ms, Mandate(pp), idle, total);
        var conc := Concentrate(ms, total, NoTop, 0);
        var red := Get(pp, "redemptions");
        var coverage :=
          if Truthy(red) then
            var available := idle + WdSum(ms);
            var pending := IntOf(Prop(red, "pending_minor"));
            Cov(IntOf(Prop(red, "horizon_hours")), pending, Number(available), AnyNoWd(ms), if available >= pending then 0 else Number(pending - available), available >= pending)
          else NoCov;
        var verdict :=
          if !conserved then "BREACH"
          else if |caps| > 0 || |breaches| > 0 then "BREACH"
          else if coverage.Cov? && !coverage.covered then "BREACH"
          else if coverage.Cov? && coverage.floor then "WITHIN_MANDATE_WITH_WARNINGS"
          else "WITHIN_MANDATE";
        var flags :=
          (if !conserved then ["CURATOR_VAULT_CAPS_NOT_CONSERVED"] else []) +
          (if |caps| > 0 then ["CURATOR_VAULT_CAPS_CAP_BREACH"] else []) +
          (if |breaches| > 0 then ["CURATOR_VAULT_CAPS_MANDATE_BREACH"] else []) +
          (if coverage.Cov? && !coverage.covered then ["CURATOR_VAULT_CAPS_REDEMPTION_COVERAGE_SHORT"] else []) +
          (if coverage.Cov? && coverage.floor then ["CURATOR_VAULT_CAPS_WITHDRAWABLE_INCOMPLETE"] else []);
        var warnings := if |flags| == 0 then ["CURATOR_VAULT_CAPS_WITHIN_MANDATE"] else flags;
        var profile := Get(pp, "profile");
        Done(if profile.Some? && profile.v.JStr? then profile.v.s else [], Context, total, Number(idlePlus), Number(delta), conserved, caps, breaches,
          conc.top, conc.hhi, coverage, verdict, warnings, Scope, Primary)
}
// SPEC
function Inp(raw: J): J { Used(raw) }
function Ms(raw: J): seq<J> { MarketList(Inp(raw)) }
function Total(raw: J): int { IntOf(Prop(Snap(Inp(raw)), "total_assets_minor")) }
function Idle(raw: J): int { IntOf(Prop(Snap(Inp(raw)), "idle_minor")) }
function Man(raw: J, k: string): Opt { Prop(Mandate(Inp(raw)), k) }
function Red(raw: J): Opt { Get(Inp(raw), "redemptions") }
function Alloc(m: J): int { IntOf(Get(m, "allocated_minor")) }
function Name(m: J): str { var l := Get(m, "market_label"); if l.Some? && l.v.JStr? then l.v.s else [] }
function Wd(m: J): int { if Declared(Get(m, "withdrawable_minor")) then IntOf(Get(m, "withdrawable_minor")) else 0 }
predicate MarketOk(m: J) {
  var l := Get(m, "market_label");
  m.JObj? && l.Some? && l.v.JStr? && 1 <= |l.v.s| <= 120 && ClassName(Get(m, "asset_class")) && Count(Get(m, "allocated_minor")) &&
  (Declared(Get(m, "abs_cap_minor")) ==> Count(Get(m, "abs_cap_minor"))) && (Declared(Get(m, "rel_cap_bp")) ==> 0 <= IntOf(Get(m, "rel_cap_bp")) <= 1000000 && IsInt(Get(m, "rel_cap_bp"))) &&
  (Declared(Get(m, "withdrawable_minor")) ==> Count(Get(m, "withdrawable_minor")))
}
predicate CapKeyOk(p: (str, J)) {
  (p.0 == U("rwa_treasury") || p.0 == U("rwa_credit") || p.0 == U("defi_lending") || p.0 == U("other")) && p.1.JNum? && p.1.r == p.1.r.Floor as real && 0 <= p.1.r.Floor <= 1000000
}
predicate LimitOk(v: Opt) { v.Some? && v.v.JNum? && v.v.r == v.v.r.Floor as real && 0 <= v.v.r.Floor <= 1000000 }
predicate Valid(raw: J) {
  var pp := Inp(raw);
  HashReasons(raw) == [] && (IsText(Get(pp, "profile"), "morpho_vault_v2") || IsText(Get(pp, "profile"), "generic")) &&
  Count(Prop(Snap(pp), "total_assets_minor")) && Count(Prop(Snap(pp), "idle_minor")) && |Ms(raw)| >= 1 && (forall i | 0 <= i < |Ms(raw)| :: MarketOk(Ms(raw)[i])) &&
  LimitOk(Man(raw, "max_per_market_bp")) && LimitOk(Man(raw, "min_idle_bp")) &&
  (Man(raw, "max_per_asset_class_bp").Some? ==> Man(raw, "max_per_asset_class_bp").v.JObj? && forall p | p in Man(raw, "max_per_asset_class_bp").v.o :: CapKeyOk(p)) &&
  (Declared(Man(raw, "min_rwa_bp")) ==> LimitOk(Man(raw, "min_rwa_bp"))) && (Declared(Man(raw, "max_defi_bp")) ==> LimitOk(Man(raw, "max_defi_bp"))) &&
  (Declared(Red(raw)) ==> Truthy(Red(raw)) && Count(Prop(Red(raw), "pending_minor")) && Count(Prop(Red(raw), "horizon_hours")))
}
// Sums over the first n declared markets.
function Allocated(ms: seq<J>, n: nat): int requires n <= |ms| { if n == 0 then 0 else Allocated(ms, n - 1) + Alloc(ms[n - 1]) }
function Withdrawable(ms: seq<J>, n: nat): int requires n <= |ms| { if n == 0 then 0 else Withdrawable(ms, n - 1) + Wd(ms[n - 1]) }
function InClass(ms: seq<J>, c: string, n: nat): int requires n <= |ms| { if n == 0 then 0 else InClass(ms, c, n - 1) + (if IsText(Get(ms[n - 1], "asset_class"), c) then Alloc(ms[n - 1]) else 0) }
// Share of total assets in whole basis points, rounded down, then as a double.
function Share(a: int, total: int): int { if total <= 0 || a < 0 then 0 else Number((a * 10000) / total) }
predicate AllOk(ms: seq<J>) { forall i | 0 <= i < |ms| :: MarketOk(ms[i]) }
function CapsOf(m: J, total: int): seq<Breach> {
  var a := Alloc(m);
  (if Declared(Get(m, "abs_cap_minor")) && a > IntOf(Get(m, "abs_cap_minor")) then [Absolute(Name(m), a, IntOf(Get(m, "abs_cap_minor")), Number(a - IntOf(Get(m, "abs_cap_minor"))))] else []) +
  (if Declared(Get(m, "rel_cap_bp")) && a * 10000 > IntOf(Get(m, "rel_cap_bp")) * total then [Relative(Name(m), a, IntOf(Get(m, "rel_cap_bp")), Share(a, total))] else [])
}
function AllCaps(ms: seq<J>, total: int, n: nat): seq<Breach> requires n <= |ms| { if n == 0 then [] else AllCaps(ms, total, n - 1) + CapsOf(ms[n - 1], total) }
function PerMarket(ms: seq<J>, limit: int, total: int, n: nat): seq<Mb> requires n <= |ms| {
  if n == 0 then []
  else PerMarket(ms, limit, total, n - 1) + (if Alloc(ms[n - 1]) * 10000 > limit * total then [Mb("market", Name(ms[n - 1]), limit, Share(Alloc(ms[n - 1]), total), NoSide)] else [])
}
lemma AllocNonNeg(ms: seq<J>, c: string, n: nat)
  requires n <= |ms| && AllOk(ms)
  ensures InClass(ms, c, n) >= 0 && Allocated(ms, n) >= 0
{ if n > 0 { AllocNonNeg(ms, c, n - 1); assert MarketOk(ms[n - 1]); } }
function OverClass(raw: J, c: string): seq<Mb> {
  var cap := Prop(Man(raw, "max_per_asset_class_bp"), c);
  var sum := InClass(Ms(raw), c, |Ms(raw)|);
  if Declared(cap) && sum * 10000 > IntOf(cap) * Total(raw) then [Mb("asset_class", U(c), IntOf(cap), Share(sum, Total(raw)), NoSide)] else []
}
function Rwa(raw: J): int { InClass(Ms(raw), "rwa_treasury", |Ms(raw)|) + InClass(Ms(raw), "rwa_credit", |Ms(raw)|) }
function Defi(raw: J): int { InClass(Ms(raw), "defi_lending", |Ms(raw)|) }
function IdleShort(raw: J): seq<Mb> {
  var min := IntOf(Man(raw, "min_idle_bp"));
  if Idle(raw) * 10000 < min * Total(raw) then [Mb("idle", U("idle_minor"), min, Share(Idle(raw), Total(raw)), BelowMin)] else []
}
function RwaShort(raw: J): seq<Mb> {
  var min := Man(raw, "min_rwa_bp");
  if Declared(min) && Rwa(raw) * 10000 < IntOf(min) * Total(raw) then [Mb("asset_class", U("rwa_treasury+rwa_credit"), IntOf(min), Share(Rwa(raw), Total(raw)), BelowMin)] else []
}
function DefiOver(raw: J): seq<Mb> {
  var max := Man(raw, "max_defi_bp");
  if Declared(max) && Defi(raw) * 10000 > IntOf(max) * Total(raw) then [Mb("asset_class", U("defi_lending"), IntOf(max), Share(Defi(raw), Total(raw)), AboveMax)] else []
}
function ShareAt(ms: seq<J>, total: int, i: nat): int requires i < |ms| { Share(Alloc(ms[i]), total) }
function Squares(ms: seq<J>, total: int, n: nat): int requires n <= |ms| {
  if n == 0 then 0 else Number(Squares(ms, total, n - 1) + Number(ShareAt(ms, total, n - 1) * ShareAt(ms, total, n - 1)))
}
// The largest share, taken by the first market that has it.
predicate IsLargest(ms: seq<J>, total: int, t: Top, n: nat) requires n <= |ms| {
  if n == 0 then t.NoTop?
  else
    (t.Largest? && (forall j | 0 <= j < n :: ShareAt(ms, total, j) <= t.share) &&
    (exists i | 0 <= i < n :: ShareAt(ms, total, i) == t.share && Name(ms[i]) == t.name && forall j | 0 <= j < i :: ShareAt(ms, total, j) < t.share))
}
predicate Conserved(raw: J) { Total(raw) == Idle(raw) + Allocated(Ms(raw), |Ms(raw)|) }
function Available(raw: J): int { Idle(raw) + Withdrawable(Ms(raw), |Ms(raw)|) }
function Pending(raw: J): int { IntOf(Prop(Red(raw), "pending_minor")) }
predicate Incomplete(raw: J) { exists i | 0 <= i < |Ms(raw)| :: !Declared(Get(Ms(raw)[i], "withdrawable_minor")) }
predicate Uncovered(raw: J) { Declared(Red(raw)) && Available(raw) < Pending(raw) }

// Model lists run front to back, the statements above back to front.
function RowsTo(ms: seq<J>, n: nat): seq<Market> requires n <= |ms| { Rows(ms)[..n] }
lemma Positive(ms: seq<J>)
  requires AllOk(ms)
  ensures forall m | m in Rows(ms) :: m.alloc >= 0
{
  forall m | m in Rows(ms) ensures m.alloc >= 0 { var i :| 0 <= i < |Rows(ms)| && Rows(ms)[i] == m; assert MarketOk(ms[i]); }
}
lemma AppendCaps(a: seq<Market>, b: seq<Market>, total: int)
  requires (forall m | m in a :: m.alloc >= 0) && (forall m | m in b :: m.alloc >= 0)
  ensures CapBreaches(a + b, total) == CapBreaches(a, total) + CapBreaches(b, total)
  decreases |a|
{
  if |a| == 0 { assert a + b == b; }
  else { assert (a + b)[1..] == a[1..] + b; assert a[0] in a; AppendCaps(a[1..], b, total); }
}
lemma AppendPer(a: seq<Market>, b: seq<Market>, limit: int, total: int)
  requires (forall m | m in a :: m.alloc >= 0) && (forall m | m in b :: m.alloc >= 0)
  ensures MarketBreaches(a + b, limit, total) == MarketBreaches(a, limit, total) + MarketBreaches(b, limit, total)
  decreases |a|
{
  if |a| == 0 { assert a + b == b; }
  else { assert (a + b)[1..] == a[1..] + b; assert a[0] in a; AppendPer(a[1..], b, limit, total); }
}
lemma AppendSums(a: seq<Market>, b: seq<Market>, c: string)
  ensures AllocSum(a + b) == AllocSum(a) + AllocSum(b)
  ensures WdSum(a + b) == WdSum(a) + WdSum(b)
  ensures ClassSum(a + b, c) == ClassSum(a, c) + ClassSum(b, c)
  ensures AnyNoWd(a + b) == (AnyNoWd(a) || AnyNoWd(b))
  decreases |a|
{
  if |a| == 0 { assert a + b == b; }
  else { assert (a + b)[1..] == a[1..] + b; AppendSums(a[1..], b, c); }
}
lemma Snoc(ms: seq<J>, n: nat)
  requires 0 < n <= |ms|
  ensures RowsTo(ms, n) == RowsTo(ms, n - 1) + [Row(ms[n - 1])]
{
}
lemma SumsAre(ms: seq<J>, c: string, n: nat)
  requires n <= |ms| && AllOk(ms)
  requires c == "rwa_treasury" || c == "rwa_credit" || c == "defi_lending" || c == "other"
  ensures AllocSum(RowsTo(ms, n)) == Allocated(ms, n)
  ensures WdSum(RowsTo(ms, n)) == Withdrawable(ms, n)
  ensures ClassSum(RowsTo(ms, n), c) == InClass(ms, c, n)
  ensures AnyNoWd(RowsTo(ms, n)) <==> exists i | 0 <= i < n :: !Declared(Get(ms[i], "withdrawable_minor"))
{
  if n > 0 {
    SumsAre(ms, c, n - 1); Snoc(ms, n);
    var x := Row(ms[n - 1]);
    AppendSums(RowsTo(ms, n - 1), [x], c);
    assert MarketOk(ms[n - 1]);
    assert U("rwa_treasury")[0] != U("defi_lending")[0] && U("rwa_credit")[0] != U("other")[0] && U("rwa_treasury")[4] != U("rwa_credit")[4];
    assert x.cls == c <==> IsText(Get(ms[n - 1], "asset_class"), c);
    assert AllocSum([x]) == x.alloc && WdSum([x]) == Wd(ms[n - 1]) && ClassSum([x], c) == (if x.cls == c then x.alloc else 0);
    assert AnyNoWd([x]) <==> !Declared(Get(ms[n - 1], "withdrawable_minor"));
  }
}
lemma CapsAre(ms: seq<J>, total: int, limit: int, n: nat)
  requires n <= |ms| && AllOk(ms)
  ensures forall m | m in RowsTo(ms, n) :: m.alloc >= 0
  ensures CapBreaches(RowsTo(ms, n), total) == AllCaps(ms, total, n)
  ensures MarketBreaches(RowsTo(ms, n), limit, total) == PerMarket(ms, limit, total, n)
{
  Positive(ms);
  if n > 0 {
    CapsAre(ms, total, limit, n - 1); Snoc(ms, n);
    var x := Row(ms[n - 1]);
    assert MarketOk(ms[n - 1]);
    assert x in Rows(ms) by { assert Rows(ms)[n - 1] == x; }
    AppendCaps(RowsTo(ms, n - 1), [x], total);
    AppendPer(RowsTo(ms, n - 1), [x], limit, total);
    assert CapBreaches([x], total) == CapsOf(ms[n - 1], total);
    assert MarketBreaches([x], limit, total) == if x.alloc * 10000 > limit * total then [Mb("market", x.name, limit, FloorBp(x.alloc, total), NoSide)] else [];
  }
}
lemma ConcentrateIs(ms: seq<J>, total: int, n: nat, top: Top, hhi: int)
  requires n <= |ms| && AllOk(ms) && (forall m | m in Rows(ms) :: m.alloc >= 0)
  requires IsLargest(ms, total, top, n) && hhi == Squares(ms, total, n)
  ensures var c := Concentrate(Rows(ms)[n..], total, top, hhi); IsLargest(ms, total, c.top, |ms|) && c.hhi == Squares(ms, total, |ms|)
  decreases |ms| - n
{
  if n < |ms| {
    var rest := Rows(ms)[n..];
    var m := rest[0];
    assert m == Row(ms[n]) && rest[1..] == Rows(ms)[n + 1..];
    assert MarketOk(ms[n]);
    var share := FloorBp(m.alloc, total);
    assert share == ShareAt(ms, total, n);
    var t := if top.NoTop? || share > top.share then Largest(m.name, share) else top;
    assert IsLargest(ms, total, t, n + 1) by {
      if top.NoTop? || share > top.share {
        assert ShareAt(ms, total, n) == t.share && Name(ms[n]) == t.name;
      } else {
        var i :| 0 <= i < n && ShareAt(ms, total, i) == top.share && Name(ms[i]) == top.name && forall j | 0 <= j < i :: ShareAt(ms, total, j) < top.share;
        assert ShareAt(ms, total, i) == t.share;
      }
    }
    ConcentrateIs(ms, total, n + 1, t, Squares(ms, total, n + 1));
    assert Number(hhi + Number(share * share)) == Squares(ms, total, n + 1);
  }
}
lemma MarketsOk(ms: seq<J>, i: nat)
  requires i <= |ms|
  ensures AllMarketReasons(ms, i) == [] <==> forall j | i <= j < |ms| :: MarketReasons(ms[j], j) == []
  decreases |ms| - i
{ if i < |ms| { MarketsOk(ms, i + 1); } }
lemma OneMarket(m: J, i: nat)
  ensures MarketReasons(m, i) == [] <==> MarketOk(m)
{ hide U, NatStr, ClassName; }
lemma KeysOk(o: seq<(str, J)>)
  ensures CapKeyReasons(o) == [] <==> forall p | p in o :: CapKeyOk(p)
  decreases |o|
{
  if |o| > 0 {
    KeysOk(o[1..]);
    assert o == [o[0]] + o[1..];
    assert (CapKeyReasons(o) == []) <==> CapKeyOk(o[0]) && CapKeyReasons(o[1..]) == [] by { hide U; }
  }
}
lemma ValidIs(raw: J)
  ensures InputReasons(raw) == [] <==> Valid(raw)
{
  var ms := Ms(raw);
  MarketsOk(ms, 0);
  forall j: nat | j < |ms| ensures MarketReasons(ms[j], j) == [] <==> MarketOk(ms[j]) { OneMarket(ms[j], j); }
  var caps := Man(raw, "max_per_asset_class_bp");
  if caps.Some? && caps.v.JObj? { KeysOk(caps.v.o); }
  hide U, HashReasons, MarketReasons, AllMarketReasons, CapKeyReasons, Json, NatStr, ClassName, Used;
}
lemma NotFaulty(raw: J)
  requires Valid(raw)
  ensures !NullMarket(Used(raw))
{
  forall i | 0 <= i < |Ms(raw)| ensures Ms(raw)[i] != JNull { assert MarketOk(Ms(raw)[i]); }
  hide Used, HashReasons, U;
}
lemma Shape(raw: J)
  ensures Model(raw).Threw? <==> NullMarket(Used(raw))
  ensures Model(raw).Refused? <==> !NullMarket(Used(raw)) && !Valid(raw)
  ensures Model(raw).Refused? ==> Model(raw).verdict == "INDETERMINATE" && |Model(raw).reasons| > 0
{
  ValidIs(raw);
  if Valid(raw) {
    Positive(Ms(raw));
    assert Idle(raw) >= 0;
  }
  hide Used, InputReasons, Valid, NullMarket, Json, NatStr, U, CapBreaches, MandateBreaches, Concentrate, AllocSum, WdSum;
}
lemma Sums(raw: J)
  ensures Model(raw).Done? ==> (Valid(raw))
  ensures Model(raw).Done? ==> (var o := Model(raw); (o.conserved <==> Conserved(raw)) && o.total == Total(raw) && o.idlePlus == Number(Idle(raw) + Allocated(Ms(raw), |Ms(raw)|)) && o.delta == Number(Total(raw) - (Idle(raw) + Allocated(Ms(raw), |Ms(raw)|))))
{
  if !Model(raw).Done? { return; }
  Shape(raw); ValidIs(raw);
  var ms := Ms(raw);
  assert AllOk(ms);
  SumsAre(ms, "other", |ms|);
  assert RowsTo(ms, |ms|) == Rows(ms);
  hide Used, InputReasons, NullMarket, Json, NatStr, U, CapBreaches, MandateBreaches, Concentrate, AllocSum, WdSum, Number, Rows, Allocated;
}
lemma Caps(raw: J)
  ensures Model(raw).Done? ==> (Valid(raw) && Idle(raw) >= 0)
  ensures Model(raw).Done? ==> (Model(raw).caps == AllCaps(Ms(raw), Total(raw), |Ms(raw)|))
{
  if !Model(raw).Done? { return; }
  Shape(raw); ValidIs(raw);
  var ms := Ms(raw);
  assert AllOk(ms);
  CapsAre(ms, Total(raw), 0, |ms|);
  assert RowsTo(ms, |ms|) == Rows(ms);
  hide Used, InputReasons, NullMarket, Json, NatStr, U, CapBreaches, MandateBreaches, Concentrate, AllocSum, WdSum, Number, Rows, AllCaps;
}
lemma Mandates(raw: J)
  ensures Model(raw).Done? ==> (Valid(raw) && Idle(raw) >= 0)
  ensures Model(raw).Done? ==> (Model(raw).breaches == PerMarket(Ms(raw), IntOf(Man(raw, "max_per_market_bp")), Total(raw), |Ms(raw)|) + OverClass(raw, "rwa_treasury") + OverClass(raw, "rwa_credit") + OverClass(raw, "defi_lending") + OverClass(raw, "other") + IdleShort(raw) + RwaShort(raw) + DefiOver(raw))
{
  if !Model(raw).Done? { return; }
  Shape(raw); ValidIs(raw);
  var ms := Ms(raw);
  assert AllOk(ms);
  var total := Total(raw);
  CapsAre(ms, total, IntOf(Man(raw, "max_per_market_bp")), |ms|);
  assert RowsTo(ms, |ms|) == Rows(ms);
  SumsAre(ms, "rwa_treasury", |ms|); SumsAre(ms, "rwa_credit", |ms|); SumsAre(ms, "defi_lending", |ms|); SumsAre(ms, "other", |ms|);
  AllocNonNeg(ms, "rwa_treasury", |ms|); AllocNonNeg(ms, "rwa_credit", |ms|); AllocNonNeg(ms, "defi_lending", |ms|); AllocNonNeg(ms, "other", |ms|);
  var man := Mandate(Inp(raw));
  var caps := Prop(man, "max_per_asset_class_bp");
  assert ClassBreach(Rows(ms), caps, "rwa_treasury", total) == OverClass(raw, "rwa_treasury") by { hide U, Number, Rows; }
  assert ClassBreach(Rows(ms), caps, "rwa_credit", total) == OverClass(raw, "rwa_credit") by { hide U, Number, Rows; }
  assert ClassBreach(Rows(ms), caps, "defi_lending", total) == OverClass(raw, "defi_lending") by { hide U, Number, Rows; }
  assert ClassBreach(Rows(ms), caps, "other", total) == OverClass(raw, "other") by { hide U, Number, Rows; }
  assert Model(raw).breaches == MandateBreaches(Rows(ms), man, Idle(raw), total) by { hide Used, InputReasons, NullMarket, Json, NatStr, U, CapBreaches, MandateBreaches, Concentrate, AllocSum, WdSum, Number, Rows; }
  hide Used, InputReasons, NullMarket, Json, NatStr, U, CapBreaches, MarketBreaches, ClassBreach, ClassSum, Model, Number, Rows, PerMarket, InClass, OverClass, Valid;
}
lemma Spread(raw: J)
  ensures Model(raw).Done? ==> (Valid(raw))
  ensures Model(raw).Done? ==> (IsLargest(Ms(raw), Total(raw), Model(raw).top, |Ms(raw)|) && Model(raw).hhi == Squares(Ms(raw), Total(raw), |Ms(raw)|))
{
  if !Model(raw).Done? { return; }
  Shape(raw); ValidIs(raw);
  var ms := Ms(raw);
  assert AllOk(ms);
  Positive(ms);
  ConcentrateIs(ms, Total(raw), 0, NoTop, 0);
  assert Rows(ms)[0..] == Rows(ms);
  hide Used, InputReasons, NullMarket, Json, NatStr, U, CapBreaches, MandateBreaches, Concentrate, AllocSum, WdSum, Number, Rows, IsLargest, Squares;
}
lemma Cover(raw: J)
  ensures Model(raw).Done? ==> (var c := Model(raw).coverage; c.NoCov? <==> !Declared(Red(raw)))
  ensures Model(raw).Done? ==> (var c := Model(raw).coverage; c.Cov? ==> c.available == Number(Available(raw)) && (c.covered <==> Available(raw) >= Pending(raw)) && (c.floor <==> Incomplete(raw)))
  ensures Model(raw).Done? ==> (var c := Model(raw).coverage; c.Cov? ==> c.shortfall == (if Available(raw) >= Pending(raw) then 0 else Number(Pending(raw) - Available(raw))) && c.pending == Pending(raw) && c.horizon == IntOf(Prop(Red(raw), "horizon_hours")))
{
  if !Model(raw).Done? { return; }
  Shape(raw); ValidIs(raw);
  var ms := Ms(raw);
  assert AllOk(ms);
  SumsAre(ms, "other", |ms|);
  assert RowsTo(ms, |ms|) == Rows(ms);
  hide Used, InputReasons, NullMarket, Json, NatStr, U, CapBreaches, MandateBreaches, Concentrate, AllocSum, WdSum, Number, Rows, Withdrawable, AnyNoWd;
}
lemma Verdicts(raw: J)
  ensures Model(raw).Done? ==> (var o := Model(raw); var bad := !o.conserved || |o.caps| > 0 || |o.breaches| > 0 || (o.coverage.Cov? && !o.coverage.covered); (o.verdict == "BREACH" <==> bad) && (o.verdict == "WITHIN_MANDATE_WITH_WARNINGS" <==> !bad && o.coverage.Cov? && o.coverage.floor) && (o.verdict == "WITHIN_MANDATE" <==> !bad && !(o.coverage.Cov? && o.coverage.floor)))
  ensures Model(raw).Done? ==> (var o := Model(raw); ("CURATOR_VAULT_CAPS_NOT_CONSERVED" in o.warnings <==> !o.conserved) && ("CURATOR_VAULT_CAPS_CAP_BREACH" in o.warnings <==> |o.caps| > 0) && ("CURATOR_VAULT_CAPS_MANDATE_BREACH" in o.warnings <==> |o.breaches| > 0))
  ensures Model(raw).Done? ==> (var o := Model(raw); ("CURATOR_VAULT_CAPS_REDEMPTION_COVERAGE_SHORT" in o.warnings <==> o.coverage.Cov? && !o.coverage.covered) && ("CURATOR_VAULT_CAPS_WITHDRAWABLE_INCOMPLETE" in o.warnings <==> o.coverage.Cov? && o.coverage.floor))
  ensures Model(raw).Done? ==> (var o := Model(raw); ("CURATOR_VAULT_CAPS_WITHIN_MANDATE" in o.warnings <==> o.conserved && |o.caps| == 0 && |o.breaches| == 0 && (o.coverage.Cov? ==> o.coverage.covered && !o.coverage.floor)))
{
  if !Model(raw).Done? { return; }
  hide Used, InputReasons, NullMarket, Json, NatStr, U, CapBreaches, MandateBreaches, Concentrate, AllocSum, WdSum, Number, Rows, AnyNoWd;
}
method TwinCompute(raw: J) returns (o: Out)
  ensures o.Threw? <==> NullMarket(Used(raw))
  ensures o.Refused? <==> !NullMarket(Used(raw)) && !Valid(raw)
  ensures o.Refused? ==> o.verdict == "INDETERMINATE" && |o.reasons| > 0
  ensures o.Done? ==> Valid(raw) && Idle(raw) >= 0
  ensures o.Done? ==> (o.conserved <==> Total(raw) == Idle(raw) + Allocated(Ms(raw), |Ms(raw)|))
  ensures o.Done? ==> o.total == Total(raw) && o.idlePlus == Number(Idle(raw) + Allocated(Ms(raw), |Ms(raw)|))
  ensures o.Done? ==> o.delta == Number(Total(raw) - (Idle(raw) + Allocated(Ms(raw), |Ms(raw)|)))
  ensures o.Done? ==> o.caps == AllCaps(Ms(raw), Total(raw), |Ms(raw)|)
  ensures o.Done? ==> o.breaches == PerMarket(Ms(raw), IntOf(Man(raw, "max_per_market_bp")), Total(raw), |Ms(raw)|) + OverClass(raw, "rwa_treasury") + OverClass(raw, "rwa_credit") + OverClass(raw, "defi_lending") + OverClass(raw, "other") + IdleShort(raw) + RwaShort(raw) + DefiOver(raw)
  ensures o.Done? ==> IsLargest(Ms(raw), Total(raw), o.top, |Ms(raw)|)
  ensures o.Done? ==> o.hhi == Squares(Ms(raw), Total(raw), |Ms(raw)|)
  ensures o.Done? ==> (o.coverage.NoCov? <==> !Declared(Red(raw)))
  ensures o.Done? && o.coverage.Cov? ==> o.coverage.available == Number(Available(raw))
  ensures o.Done? && o.coverage.Cov? ==> (o.coverage.covered <==> Available(raw) >= Pending(raw))
  ensures o.Done? && o.coverage.Cov? ==> (o.coverage.floor <==> Incomplete(raw))
  ensures o.Done? && o.coverage.Cov? ==> o.coverage.shortfall == (if Available(raw) >= Pending(raw) then 0 else Number(Pending(raw) - Available(raw)))
  ensures o.Done? && o.coverage.Cov? ==> o.coverage.pending == Pending(raw) && o.coverage.horizon == IntOf(Prop(Red(raw), "horizon_hours"))
  ensures o.Done? ==> (o.verdict == "BREACH" <==> !o.conserved || |o.caps| > 0 || |o.breaches| > 0 || Uncovered(raw))
  ensures o.Done? ==> (o.verdict == "WITHIN_MANDATE_WITH_WARNINGS" <==> o.conserved && |o.caps| == 0 && |o.breaches| == 0 && !Uncovered(raw) && Declared(Red(raw)) && Incomplete(raw))
  ensures o.Done? ==> (o.verdict == "WITHIN_MANDATE" <==> o.conserved && |o.caps| == 0 && |o.breaches| == 0 && !Uncovered(raw) && !(Declared(Red(raw)) && Incomplete(raw)))
  ensures o.Done? ==> ("CURATOR_VAULT_CAPS_NOT_CONSERVED" in o.warnings <==> !o.conserved)
  ensures o.Done? ==> ("CURATOR_VAULT_CAPS_CAP_BREACH" in o.warnings <==> |o.caps| > 0)
  ensures o.Done? ==> ("CURATOR_VAULT_CAPS_MANDATE_BREACH" in o.warnings <==> |o.breaches| > 0)
  ensures o.Done? ==> ("CURATOR_VAULT_CAPS_REDEMPTION_COVERAGE_SHORT" in o.warnings <==> Uncovered(raw))
  ensures o.Done? ==> ("CURATOR_VAULT_CAPS_WITHDRAWABLE_INCOMPLETE" in o.warnings <==> Declared(Red(raw)) && Incomplete(raw))
  ensures o.Done? ==> ("CURATOR_VAULT_CAPS_WITHIN_MANDATE" in o.warnings <==> o.conserved && |o.caps| == 0 && |o.breaches| == 0 && (Declared(Red(raw)) ==> !Uncovered(raw) && !Incomplete(raw)))
{
  o := Model(raw);
  hide *;
  reveal Uncovered, Conserved;
  Shape(raw);
  if o.Done? { Sums(raw); Caps(raw); Mandates(raw); Spread(raw); Cover(raw); Verdicts(raw); }
}
method AssertSpec(raw: J) {
  hide *;
  var o := TwinCompute(raw);
  assert o.Threw? <==> NullMarket(Used(raw));
  assert o.Refused? <==> !NullMarket(Used(raw)) && !Valid(raw);
  assert o.Refused? ==> o.verdict == "INDETERMINATE" && |o.reasons| > 0;
  assert o.Done? ==> Valid(raw) && Idle(raw) >= 0;
  assert o.Done? ==> (o.conserved <==> Total(raw) == Idle(raw) + Allocated(Ms(raw), |Ms(raw)|));
  assert o.Done? ==> o.total == Total(raw) && o.idlePlus == Number(Idle(raw) + Allocated(Ms(raw), |Ms(raw)|));
  assert o.Done? ==> o.delta == Number(Total(raw) - (Idle(raw) + Allocated(Ms(raw), |Ms(raw)|)));
  assert o.Done? ==> o.caps == AllCaps(Ms(raw), Total(raw), |Ms(raw)|);
  assert o.Done? ==> o.breaches == PerMarket(Ms(raw), IntOf(Man(raw, "max_per_market_bp")), Total(raw), |Ms(raw)|) + OverClass(raw, "rwa_treasury") + OverClass(raw, "rwa_credit") + OverClass(raw, "defi_lending") + OverClass(raw, "other") + IdleShort(raw) + RwaShort(raw) + DefiOver(raw);
  assert o.Done? ==> IsLargest(Ms(raw), Total(raw), o.top, |Ms(raw)|);
  assert o.Done? ==> o.hhi == Squares(Ms(raw), Total(raw), |Ms(raw)|);
  assert o.Done? ==> (o.coverage.NoCov? <==> !Declared(Red(raw)));
  assert o.Done? && o.coverage.Cov? ==> o.coverage.available == Number(Available(raw));
  assert o.Done? && o.coverage.Cov? ==> (o.coverage.covered <==> Available(raw) >= Pending(raw));
  assert o.Done? && o.coverage.Cov? ==> (o.coverage.floor <==> Incomplete(raw));
  assert o.Done? && o.coverage.Cov? ==> o.coverage.shortfall == (if Available(raw) >= Pending(raw) then 0 else Number(Pending(raw) - Available(raw)));
  assert o.Done? && o.coverage.Cov? ==> o.coverage.pending == Pending(raw) && o.coverage.horizon == IntOf(Prop(Red(raw), "horizon_hours"));
  assert o.Done? ==> (o.verdict == "BREACH" <==> !o.conserved || |o.caps| > 0 || |o.breaches| > 0 || Uncovered(raw));
  assert o.Done? ==> (o.verdict == "WITHIN_MANDATE_WITH_WARNINGS" <==> o.conserved && |o.caps| == 0 && |o.breaches| == 0 && !Uncovered(raw) && Declared(Red(raw)) && Incomplete(raw));
  assert o.Done? ==> (o.verdict == "WITHIN_MANDATE" <==> o.conserved && |o.caps| == 0 && |o.breaches| == 0 && !Uncovered(raw) && !(Declared(Red(raw)) && Incomplete(raw)));
  assert o.Done? ==> ("CURATOR_VAULT_CAPS_NOT_CONSERVED" in o.warnings <==> !o.conserved);
  assert o.Done? ==> ("CURATOR_VAULT_CAPS_CAP_BREACH" in o.warnings <==> |o.caps| > 0);
  assert o.Done? ==> ("CURATOR_VAULT_CAPS_MANDATE_BREACH" in o.warnings <==> |o.breaches| > 0);
  assert o.Done? ==> ("CURATOR_VAULT_CAPS_REDEMPTION_COVERAGE_SHORT" in o.warnings <==> Uncovered(raw));
  assert o.Done? ==> ("CURATOR_VAULT_CAPS_WITHDRAWABLE_INCOMPLETE" in o.warnings <==> Declared(Red(raw)) && Incomplete(raw));
  assert o.Done? ==> ("CURATOR_VAULT_CAPS_WITHIN_MANDATE" in o.warnings <==> o.conserved && |o.caps| == 0 && |o.breaches| == 0 && (Declared(Red(raw)) ==> !Uncovered(raw) && !Incomplete(raw)));
}
lemma ExampleRounding()
{
  assert Ulp(9007199254740992, 1) == 2 && Ulp(9007199254740991, 1) == 1 && Ulp(18014398509481984, 1) == 4;
  assert Near(9007199254740992) == 9007199254740992 && Near(9007199254740993) == 9007199254740992;
  assert Near(9007199254740995) == 9007199254740996 && Near(9007199254740994) == 9007199254740994;
  assert Ulp(18014398509481985, 1) == 4 && Ulp(18014398509481987, 1) == 4;
  assert Near(18014398509481985) == 18014398509481984 && Near(18014398509481987) == 18014398509481988 && Near(18014398509481990) == 18014398509481992;
  assert Number(-9007199254740993) == -9007199254740992 && Number(5) == 5 && Number(-5) == -5;
}
lemma ExampleWords()
{
  assert HexDigit(0) == 48 && HexDigit(9) == 57 && HexDigit(10) == 97 && HexDigit(15) == 102;
  assert Escape(34) == [92, 34] && Escape(92) == [92, 92] && Escape(8) == [92, 98] && Escape(9) == [92, 116] && Escape(10) == [92, 110];
  assert Escape(12) == [92, 102] && Escape(13) == [92, 114] && Escape(31) == [92, 117, 48, 48, 49, 102] && Escape(32) == [32];
  assert NatStr(0) == [48] && NatStr(10) == [49, 48];
}
