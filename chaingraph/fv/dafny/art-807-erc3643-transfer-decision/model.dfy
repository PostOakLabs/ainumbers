// Dafny model of compute() for art-807-erc3643-transfer-decision.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// JSON objects keep their key order (the driver passes each key once, as JavaScript holds it).
// Amounts are exact integers, as the kernel's BigInt values are.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype Opt = None | Some(v: J)

datatype MInt = NoInt | AnInt(n: int)

datatype MText = NoText | AText(t: seq<int>)

datatype Gate = Gate(name: seq<int>, passes: bool, detail: MText)

datatype TopicRow = TopicRow(topic: int, issuer_count: int, found: bool, valid: bool, satisfied: bool)

datatype Ident = Ident(present: bool, verified: bool, failing: seq<int>, topics: seq<TopicRow>)

datatype ModRep = ModRep(id: seq<int>, mtype: seq<int>, passes: bool, detail: seq<int>, after: int, limit: int, country: int)

datatype Out = Out(refused: bool, refusals: seq<seq<int>>, chain: MText, network: MText, unsupported: bool,
  allowed: bool, denied_by: MText, failing_module: MText, mint: bool, gates: seq<Gate>, identity: Ident, report: seq<ModRep>,
  cov_declared: bool, cov_allowed: bool, divergence: seq<int>, cov_failures: seq<seq<int>>, caveat: seq<int>, amount: int, unfrozen: int, frozen_from: bool, frozen_to: bool)

const CAVEAT: seq<int> := U("Recomputed from caller-declared state only. No chain was read; the node cannot confirm that the declared registry, claims, modules or token state match any deployed contract. Not legal advice and not a determination that a transfer is lawful.")

const SAFE: int := 9007199254740991

function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt
  decreases |ps|
{
  if |ps| == 0 then None
  else if ps[0].0 == key then Some(ps[0].1)
  else LookupPairs(ps[1..], key)
}

predicate IsObj(x: Opt) { x.Some? && x.v.JObj? }

// x[key] on an object; other values have none of the fields read here.
function Get(x: Opt, key: seq<int>): Opt { if IsObj(x) then LookupPairs(x.v.o, key) else None }

// dropTopNulls: a top-level field that is null counts as absent.
function Top(pp: Opt, key: seq<int>): Opt { var v := Get(pp, key); if v.Some? && v.v == JNull then None else v }

function Lower(c: int): int { if 'A' as int <= c <= 'Z' as int then c + 32 else c }

predicate IsLowHex(c: int) { ('0' as int <= c <= '9' as int) || ('a' as int <= c <= 'f' as int) }

// normAddr: lower-cased 0x and 40 hex digits. Only ASCII letters change case in a value that can pass.
function NormAddr(v: Opt): MText {
  if v.Some? && v.v.JStr? && |v.v.s| == 42 then
    var a := seq(42, i requires 0 <= i < 42 => Lower(v.v.s[i]));
    if a[0] == '0' as int && a[1] == 'x' as int && (forall i :: 2 <= i < 42 ==> IsLowHex(a[i])) then AText(a) else NoText
  else NoText
}

function AddrOfKey(k: seq<int>): MText { NormAddr(Some(JStr(k))) }

const ZERO: seq<int> := U("0x0000000000000000000000000000000000000000")

predicate IsDec(c: int) { '0' as int <= c <= '9' as int }

function Digits(s: seq<int>): int decreases |s| { if |s| == 0 then 0 else Digits(s[..|s| - 1]) * 10 + (s[|s| - 1] - '0' as int) }

predicate UintText(s: seq<int>) { s == U("0") || (1 <= |s| <= 78 && '1' as int <= s[0] <= '9' as int && forall i :: 0 <= i < |s| ==> IsDec(s[i])) }

predicate SafeInt(r: real) { r.Floor as real == r && -SAFE <= r.Floor <= SAFE }

function ToUint(v: Opt): MInt {
  if v.Some? && v.v.JNum? then (if SafeInt(v.v.r) && v.v.r >= 0.0 then AnInt(v.v.r.Floor) else NoInt)
  else if v.Some? && v.v.JStr? && UintText(v.v.s) then AnInt(Digits(v.v.s))
  else NoInt
}

function ToTopic(v: Opt): MInt { if v.Some? && v.v.JNum? && SafeInt(v.v.r) && v.v.r >= 0.0 then AnInt(v.v.r.Floor) else NoInt }

function ToCountry(v: Opt): MInt { if v.Some? && v.v.JNum? && v.v.r.Floor as real == v.v.r && 0.0 <= v.v.r <= 65535.0 then AnInt(v.v.r.Floor) else NoInt }

// refuse(r): each code once, in first-seen order
function Refuse(rs: seq<seq<int>>, r: seq<int>): seq<seq<int>> { if r in rs then rs else rs + [r] }

datatype MList = NoList | AList(l: seq<int>)

function CountriesOf(a: seq<J>, i: nat, acc: seq<int>): MList
  decreases |a| - i
{
  if i >= |a| then AList(acc)
  else var n := ToCountry(Some(a[i])); if n.NoInt? then NoList else CountriesOf(a, i + 1, acc + [n.n])
}

// countryList(v, refuse, lbl)
function CountryList(v: Opt): MList {
  if !(v.Some? && v.v.JArr?) || |v.v.a| > 300 then NoList else CountriesOf(v.v.a, 0, [])
}

datatype AMap = AMap(ok: bool, capped: bool, keys: seq<seq<int>>, bools: seq<bool>, nums: seq<int>)

// One addrMap pass; on failure the map is empty and the call refuses once.
function AddrEntries(ps: seq<(seq<int>, J)>, i: nat, isBool: bool, ks: seq<seq<int>>, bs: seq<bool>, ns: seq<int>): AMap
  decreases |ps| - i
{
  if i >= |ps| then AMap(true, false, ks, bs, ns)
  else
    var a := AddrOfKey(ps[i].0);
    if a.NoText? then AMap(false, false, [], [], [])
    else if isBool then (if ps[i].1.JBool? then AddrEntries(ps, i + 1, isBool, ks + [a.t], bs + [ps[i].1.b], ns + [0]) else AMap(false, false, [], [], []))
    else var n := ToUint(Some(ps[i].1)); if n.NoInt? then AMap(false, false, [], [], []) else AddrEntries(ps, i + 1, isBool, ks + [a.t], bs + [false], ns + [n.n])
}

function AddrMap(v: Opt, isBool: bool): AMap {
  if v.None? then AMap(true, false, [], [], [])
  else if !v.v.JObj? then AMap(false, false, [], [], [])
  else if |v.v.o| > 64 then AMap(false, true, [], [], [])
  else AddrEntries(v.v.o, 0, isBool, [], [], [])
}

// Last write wins, as on the kernel's plain object.
function MapNum(m: AMap, a: seq<int>): int decreases |m.keys| {
  if |m.keys| == 0 || |m.nums| != |m.keys| then 0
  else if m.keys[|m.keys| - 1] == a then m.nums[|m.keys| - 1]
  else MapNum(m.(keys := m.keys[..|m.keys| - 1], nums := m.nums[..|m.keys| - 1]), a)
}

function MapBool(m: AMap, a: seq<int>): bool decreases |m.keys| {
  if |m.keys| == 0 || |m.bools| != |m.keys| then false
  else if m.keys[|m.keys| - 1] == a then m.bools[|m.keys| - 1]
  else MapBool(m.(keys := m.keys[..|m.keys| - 1], bools := m.bools[..|m.keys| - 1]), a)
}

function MapFail(lbl: seq<int>, m: AMap): seq<seq<int>> { if m.ok then [] else if m.capped then [lbl + U("_CAP_EXCEEDED")] else [lbl + U("_MALFORMED")] }

datatype Claim = Claim(topic: int, issuer: seq<int>, valid: bool)

datatype Entry = Entry(addr: seq<int>, present: bool, country: int, claims: seq<Claim>)

datatype ClaimsP = ClaimsP(ok: bool, dup: bool, claims: seq<Claim>)

predicate HasClaim(cs: seq<Claim>, t: int, a: seq<int>) { exists k :: 0 <= k < |cs| && cs[k].topic == t && cs[k].issuer == a }

function ClaimsOf(a: seq<J>, i: nat, acc: seq<Claim>): ClaimsP
  decreases |a| - i
{
  if i >= |a| then ClaimsP(true, false, acc)
  else
    var c := Some(a[i]);
    var t := if IsObj(c) then ToTopic(Get(c, U("topic"))) else NoInt;
    var iss := if IsObj(c) then NormAddr(Get(c, U("issuer"))) else NoText;
    var cv := Get(c, U("claim_valid"));
    if t.NoInt? || iss.NoText? || !(cv.Some? && cv.v.JBool?) then ClaimsP(false, false, acc)
    else if HasClaim(acc, t.n, iss.t) then ClaimsP(false, true, acc)
    else ClaimsOf(a, i + 1, acc + [Claim(t.n, iss.t, cv.v.b)])
}

predicate HasEntry(es: seq<Entry>, a: seq<int>) { exists k :: 0 <= k < |es| && es[k].addr == a }

function EntryOf(es: seq<Entry>, a: seq<int>): Option<Entry> decreases |es| {
  if |es| == 0 then NoneE else if es[0].addr == a then SomeE(es[0]) else EntryOf(es[1..], a)
}

datatype Option<T> = NoneE | SomeE(x: T)

datatype RegP = RegP(rs: seq<seq<int>>, es: seq<Entry>)

function RegOf(a: seq<J>, i: nat, rs: seq<seq<int>>, es: seq<Entry>): RegP
  decreases |a| - i
{
  if i >= |a| then RegP(rs, es)
  else
    var e := Some(a[i]);
    var ad := if IsObj(e) then NormAddr(Get(e, U("address"))) else NoText;
    var ip := Get(e, U("identity_present"));
    if ad.NoText? || !(ip.Some? && ip.v.JBool?) then RegP(Refuse(rs, U("IDENTITY_REGISTRY_MALFORMED")), es)
    else if HasEntry(es, ad.t) then RegP(Refuse(rs, U("DUPLICATE_REGISTRY_ADDRESS")), es)
    else
      var co := Get(e, U("country"));
      var country := if co.None? then AnInt(0) else ToCountry(co);
      if country.NoInt? then RegP(Refuse(rs, U("IDENTITY_REGISTRY_MALFORMED")), es)
      else
        var rc := Get(e, U("claims"));
        var raw := if rc.None? then JArr([]) else rc.v;
        if !raw.JArr? || |raw.a| > 32 then RegP(Refuse(rs, U("IDENTITY_REGISTRY_MALFORMED")), es)
        else
          var cp := ClaimsOf(raw.a, 0, []);
          if !cp.ok then RegP(Refuse(if cp.dup then Refuse(rs, U("DUPLICATE_CLAIM")) else rs, U("IDENTITY_REGISTRY_MALFORMED")), es)
          else RegOf(a, i + 1, rs, es + [Entry(ad.t, ip.v.b, country.n, cp.claims)])
}

datatype TopicsP = TopicsP(rs: seq<seq<int>>, ts: seq<int>)

function TopicsOf(a: seq<J>, i: nat, rs: seq<seq<int>>, ts: seq<int>): TopicsP
  decreases |a| - i
{
  if i >= |a| then TopicsP(rs, ts)
  else
    var n := ToTopic(Some(a[i]));
    if n.NoInt? then TopicsP(Refuse(rs, U("REQUIRED_TOPICS_MALFORMED")), ts)
    else if n.n in ts then TopicsP(Refuse(rs, U("DUPLICATE_REQUIRED_TOPIC")), ts)
    else TopicsOf(a, i + 1, rs, ts + [n.n])
}

// The trusted-issuers object key, read as Number(k) when it matches /^(0|[1-9][0-9]{0,15})$/.
predicate TopicKey(k: seq<int>) { k == U("0") || (1 <= |k| <= 16 && '1' as int <= k[0] <= '9' as int && forall i :: 0 <= i < |k| ==> IsDec(k[i])) }

function AddrList(a: seq<J>, i: nat, acc: seq<seq<int>>): (bool, seq<seq<int>>)
  decreases |a| - i
{
  if i >= |a| then (true, acc)
  else var x := NormAddr(Some(a[i])); if x.NoText? then (false, acc) else AddrList(a, i + 1, if x.t in acc then acc else acc + [x.t])
}

datatype TrustP = TrustP(ok: bool, topics: seq<int>, lists: seq<seq<seq<int>>>, unsupported: bool)

function TrustOf(ps: seq<(seq<int>, J)>, i: nat, ts: seq<int>, ls: seq<seq<seq<int>>>, ok: bool, uns: bool): TrustP
  decreases |ps| - i
{
  if i >= |ps| then TrustP(ok, ts, ls, uns)
  else
    var k := ps[i].0;
    var list := ps[i].1;
    if !TopicKey(k) || !list.JArr? || |list.a| > 16 then TrustP(false, ts, ls, uns)
    else
      var al := AddrList(list.a, 0, []);
      var n := Digits(k);
      TrustOf(ps, i + 1, ts + [n], ls + [al.1], ok && al.0, uns || n > SAFE)
}

// trusted[topic] || [], last write wins
function Trusted(t: TrustP, topic: int): seq<seq<int>> decreases |t.topics| {
  if |t.topics| == 0 || |t.lists| != |t.topics| then []
  else if t.topics[|t.topics| - 1] == topic then t.lists[|t.topics| - 1]
  else Trusted(t.(topics := t.topics[..|t.topics| - 1], lists := t.lists[..|t.topics| - 1]), topic)
}

datatype Module = Module(id: seq<int>, kind: int, max_balance: int, identity_balance: MInt, supply_limit: int, countries: seq<int>, passes: bool, reason: MText)

function KindOf(t: Opt): int {
  if t == Some(JStr(U("max_balance"))) then 0 else if t == Some(JStr(U("supply_limit"))) then 1 else if t == Some(JStr(U("country_restriction"))) then 2
  else if t == Some(JStr(U("country_whitelist"))) then 3 else if t == Some(JStr(U("pass_through"))) then 4 else -1
}

function KindName(k: int): seq<int> {
  if k == 0 then U("max_balance") else if k == 1 then U("supply_limit") else if k == 2 then U("country_restriction") else if k == 3 then U("country_whitelist") else U("pass_through")
}

predicate HasId(ms: seq<Module>, id: seq<int>) { exists k :: 0 <= k < |ms| && ms[k].id == id }

datatype ModsP = ModsP(rs: seq<seq<int>>, ms: seq<Module>)

function ModsOf(a: seq<J>, i: nat, rs: seq<seq<int>>, ms: seq<Module>): ModsP
  decreases |a| - i
{
  if i >= |a| then ModsP(rs, ms)
  else
    var m := Some(a[i]);
    var id := Get(m, U("id"));
    if !IsObj(m) || !(id.Some? && id.v.JStr?) || |id.v.s| == 0 || |id.v.s| > 64 then ModsP(Refuse(rs, U("COMPLIANCE_MODULES_MALFORMED")), ms)
    else if HasId(ms, id.v.s) then ModsP(Refuse(rs, U("DUPLICATE_MODULE_ID")), ms)
    else
      var kind := KindOf(Get(m, U("type")));
      if kind < 0 then ModsP(Refuse(rs, U("UNKNOWN_MODULE_TYPE")), ms)
      else
        var pr := Get(m, U("params"));
        var p := if pr.None? then Some(JObj([])) else pr;
        if !IsObj(p) then ModsP(Refuse(rs, U("MODULE_PARAMS_MALFORMED")), ms)
        else if kind == 0 then
          var mb := ToUint(Get(p, U("max_balance")));
          var ibv := Get(p, U("identity_balance"));
          var ib := if ibv.None? then NoInt else ToUint(ibv);
          if mb.NoInt? || (ibv.Some? && ib.NoInt?) then ModsP(Refuse(rs, U("MODULE_PARAMS_MALFORMED")), ms)
          else ModsOf(a, i + 1, rs, ms + [Module(id.v.s, 0, mb.n, ib, 0, [], false, NoText)])
        else if kind == 1 then
          var sl := ToUint(Get(p, U("supply_limit")));
          if sl.NoInt? then ModsP(Refuse(rs, U("MODULE_PARAMS_MALFORMED")), ms)
          else ModsOf(a, i + 1, rs, ms + [Module(id.v.s, 1, 0, NoInt, sl.n, [], false, NoText)])
        else if kind == 2 || kind == 3 then
          var cl := CountryList(Get(p, if kind == 2 then U("blocked_countries") else U("allowed_countries")));
          ModsOf(a, i + 1, if cl.NoList? then Refuse(rs, U("MODULE_PARAMS_MALFORMED")) else rs, ms + [Module(id.v.s, kind, 0, NoInt, 0, if cl.NoList? then [] else cl.l, false, NoText)])
        else
          var ps := Get(p, U("passes"));
          if !(ps.Some? && ps.v.JBool?) then ModsP(Refuse(rs, U("MODULE_PARAMS_MALFORMED")), ms)
          else
            var r := Get(p, U("reason"));
            ModsOf(a, i + 1, rs, ms + [Module(id.v.s, 4, 0, NoInt, 0, [], ps.v.b, if r.Some? && r.v.JStr? then AText(if |r.v.s| > 200 then r.v.s[..200] else r.v.s) else NoText)])
}

predicate HasSupply(ms: seq<Module>) { exists k :: 0 <= k < |ms| && ms[k].kind == 1 }

datatype Cov = Cov(allow: MList, holders_given: bool, max_holders: int, holders: int, lock_given: bool, lockup_until: int, as_of: int)

datatype Parsed = Parsed(rs: seq<seq<int>>, from: MText, to: MText, amount: int, topics: seq<int>, reg: seq<Entry>, trust: TrustP,
  paused: bool, frozen: AMap, frozen_tokens: AMap, balances: AMap, total_supply: MInt, mods: seq<Module>, cov: Option<Cov>)

datatype SA = SA(missing: bool, from: MText, to: MText, amt: MInt, rs: seq<seq<int>>)

// The transfer itself.
function StageA(pp: Opt): SA {
  var t := Top(pp, U("transfer"));
  var tf := Get(t, U("from")); var tt := Get(t, U("to"));
  var missing := !IsObj(t) || tf.None? || tt.None?;
  var from := if missing then NoText else NormAddr(tf);
  var to := if missing then NoText else NormAddr(tt);
  var amt := if missing then NoInt else ToUint(Get(t, U("amount")));
  var r0: seq<seq<int>> := [];
  var r1 := if missing then Refuse(r0, U("TRANSFER_PARTIES_MISSING"))
            else (if from.NoText? || to.NoText? then Refuse(r0, U("ADDRESS_MALFORMED")) else if to.t == ZERO then Refuse(r0, U("RECEIVER_ZERO_ADDRESS")) else r0);
  var r2 := if missing then r1 else if amt.NoInt? then Refuse(r1, U("AMOUNT_MALFORMED")) else if amt.n == 0 then Refuse(r1, U("AMOUNT_ZERO")) else r1;
  SA(missing, from, to, amt, r2)
}

// The required claim topics.
function StageT(pp: Opt, r2: seq<seq<int>>): TopicsP {
  var rtv := Top(pp, U("required_claim_topics"));
  var r3 := if rtv.None? then Refuse(r2, U("REQUIRED_CLAIM_TOPICS_MISSING")) else r2;
  var rawTopics := if rtv.None? then JArr([]) else rtv.v;
  if !rawTopics.JArr? || |rawTopics.a| > 16 then TopicsP(Refuse(r3, U("REQUIRED_TOPICS_MALFORMED")), []) else TopicsOf(rawTopics.a, 0, r3, [])
}

// The identity registry.
function StageR(pp: Opt, tp: TopicsP): RegP {
  var irv := Top(pp, U("identity_registry"));
  if irv.None? then RegP(if |tp.ts| > 0 then Refuse(tp.rs, U("IDENTITY_REGISTRY_MISSING")) else tp.rs, [])
  else if !irv.v.JArr? || |irv.v.a| > 64 then RegP(Refuse(tp.rs, U("IDENTITY_REGISTRY_MALFORMED")), [])
  else RegOf(irv.v.a, 0, tp.rs, [])
}

// The trusted issuers.
function StageI(pp: Opt, rs: seq<seq<int>>): (TrustP, seq<seq<int>>) {
  var tiv := Top(pp, U("trusted_issuers"));
  var r4 := if tiv.None? then Refuse(rs, U("TRUSTED_ISSUERS_MISSING")) else rs;
  var tr := if tiv.None? then TrustP(true, [], [], false)
            else if !tiv.v.JObj? || |tiv.v.o| > 16 then TrustP(false, [], [], false)
            else TrustOf(tiv.v.o, 0, [], [], true, false);
  (tr, if tr.ok then r4 else Refuse(r4, U("TRUSTED_ISSUERS_MALFORMED")))
}

datatype SK = SK(ts: Opt, missing: bool, paused: bool, fz: AMap, ft: AMap, bl: AMap, supply: MInt, rs: seq<seq<int>>)

// The token state.
function StageK(pp: Opt, r5: seq<seq<int>>): SK {
  var tsv := Top(pp, U("token_state"));
  var ts := if tsv.None? then Some(JObj([])) else tsv;
  var tsMissing := !IsObj(tsv) || |tsv.v.o| == 0;
  var pv := Get(ts, U("paused"));
  var r6 := if IsObj(ts) && pv.Some? && !pv.v.JBool? then Refuse(r5, U("TOKEN_STATE_MALFORMED")) else r5;
  var paused := IsObj(ts) && pv == Some(JBool(true));
  var fz := if IsObj(ts) then AddrMap(Get(ts, U("frozen")), true) else AMap(true, false, [], [], []);
  var r7 := Refuse6(r6, MapFail(U("FROZEN"), fz));
  var ft := if IsObj(ts) then AddrMap(Get(ts, U("frozen_tokens")), false) else AMap(true, false, [], [], []);
  var r8 := Refuse6(r7, MapFail(U("FROZEN_TOKENS"), ft));
  var bl := if IsObj(ts) then AddrMap(Get(ts, U("balances")), false) else AMap(true, false, [], [], []);
  var r9 := Refuse6(r8, MapFail(U("BALANCES"), bl));
  var tsu := Get(ts, U("total_supply"));
  var supply := if IsObj(ts) && tsu.Some? then ToUint(tsu) else NoInt;
  var r10 := if IsObj(ts) && tsu.Some? && supply.NoInt? then Refuse(r9, U("TOTAL_SUPPLY_MALFORMED")) else r9;
  SK(ts, tsMissing, paused, fz, ft, bl, supply, r10)
}

// The compliance modules.
function StageM(pp: Opt, r10: seq<seq<int>>): ModsP {
  var cmv := Top(pp, U("compliance_modules"));
  var r11 := if cmv.None? then Refuse(r10, U("COMPLIANCE_MODULES_MISSING")) else r10;
  var rawMods := if cmv.None? then JArr([]) else cmv.v;
  if !rawMods.JArr? || |rawMods.a| > 16 then ModsP(Refuse(r11, U("COMPLIANCE_MODULES_MALFORMED")), []) else ModsOf(rawMods.a, 0, r11, [])
}

// The last checks, and the fund covenant.
function StageZ(pp: Opt, isZero: bool, k: SK, md: ModsP): (seq<seq<int>>, Option<Cov>) {
  var r12 := if isZero && !HasSupply(md.ms) then (if k.missing then Refuse(md.rs, U("TOKEN_STATE_MISSING")) else md.rs)
             else if !IsObj(k.ts) then Refuse(md.rs, U("TOKEN_STATE_MALFORMED")) else md.rs;
  var cv := ParseCov(Top(pp, U("fund_covenant")));
  var r13 := Refuse6(r12, cv.0);
  (if isZero && k.supply.NoInt? && HasSupply(md.ms) then Refuse(r13, U("TOTAL_SUPPLY_MISSING")) else r13, cv.1)
}

function ParseInputs(pp: Opt): Parsed {
  var a := StageA(pp);
  var tp := StageT(pp, a.rs);
  var rg := StageR(pp, tp);
  var ti := StageI(pp, rg.rs);
  var k := StageK(pp, ti.1);
  var md := StageM(pp, k.rs);
  var z := StageZ(pp, a.from == AText(ZERO), k, md);
  Parsed(z.0, a.from, a.to, if a.amt.AnInt? then a.amt.n else 0, tp.ts, rg.es, ti.0, k.paused, k.fz, k.ft, k.bl, k.supply, md.ms, z.1)
}

// Several refuse() calls in a row.
function Refuse6(rs: seq<seq<int>>, more: seq<seq<int>>): seq<seq<int>> decreases |more| {
  if |more| == 0 then rs else Refuse6(Refuse(rs, more[0]), more[1..])
}

function ParseCov(fcv: Opt): (seq<seq<int>>, Option<Cov>) {
  if fcv.None? then ([], NoneE)
  else if !fcv.v.JObj? then ([U("FUND_COVENANT_MALFORMED")], NoneE)
  else
    var c := fcv;
    var ja := Get(c, U("jurisdiction_allowlist"));
    var allow := if ja.None? then NoList else CountryList(ja);
    var e1 := if ja.Some? && allow.NoList? then [U("FUND_COVENANT_MALFORMED")] else [];
    var mh := Get(c, U("max_holder_count")); var hc := Get(c, U("holder_count"));
    var hg := mh.Some? || hc.Some?;
    var mhn := ToUint(mh); var hcn := ToUint(hc);
    var e2 := if hg && (mhn.NoInt? || hcn.NoInt?) then [U("FUND_COVENANT_MALFORMED")] else [];
    var lu := Get(c, U("lockup_until_unix")); var ao := Get(c, U("as_of_unix"));
    var lg := lu.Some? || ao.Some?;
    var lun := ToUint(lu); var aon := ToUint(ao);
    var e3 := if lg && (lun.NoInt? || aon.NoInt?) then [U("FUND_COVENANT_MALFORMED")] else [];
    (e1 + e2 + e3, SomeE(Cov(if ja.None? then NoList else allow, hg, if mhn.AnInt? then mhn.n else 0, if hcn.AnInt? then hcn.n else 0, lg, if lun.AnInt? then lun.n else 0, if aon.AnInt? then aon.n else 0)))
}

function T(m: MText): seq<int> { if m.AText? then m.t else [] }

function IntStr(n: nat): seq<int> decreases n { if n < 10 then ['0' as int + n] else IntStr(n / 10) + ['0' as int + n % 10] }

// Decimal text of an integer, as toString writes it.
function NumStr(n: int): seq<int> { if n >= 0 then IntStr(n) else U("-") + IntStr(-n) }

function BoolStr(b: bool): seq<int> { if b then U("true") else U("false") }

function Join(ns: seq<int>): seq<int> decreases |ns| { if |ns| == 0 then [] else if |ns| == 1 then NumStr(ns[0]) else Join(ns[..|ns| - 1]) + U(",") + NumStr(ns[|ns| - 1]) }

function ClaimsFor(cs: seq<Claim>, t: int, iss: seq<seq<int>>): seq<Claim> decreases |cs| {
  if |cs| == 0 then [] else (if cs[0].topic == t && cs[0].issuer in iss then [cs[0]] else []) + ClaimsFor(cs[1..], t, iss)
}

predicate AnyValid(cs: seq<Claim>) { exists k :: 0 <= k < |cs| && cs[k].valid }

function IdentRows(p: Parsed, present: bool, claims: seq<Claim>, i: nat, rows: seq<TopicRow>, failing: seq<int>): (seq<TopicRow>, seq<int>)
  decreases |p.topics| - i
{
  if i >= |p.topics| then (rows, failing)
  else
    var topic := p.topics[i];
    var issuers := Trusted(p.trust, topic);
    var cs := if present then ClaimsFor(claims, topic, issuers) else [];
    var found := |cs| > 0;
    var valid := AnyValid(cs);
    var ok := |issuers| > 0 && valid;
    IdentRows(p, present, claims, i + 1, rows + [TopicRow(topic, |issuers|, found, valid, present && ok)], if ok then failing else failing + [topic])
}

function IdentityCheck(p: Parsed): Ident {
  var entry := EntryOf(p.reg, T(p.to));
  var present := entry.SomeE? && entry.x.present;
  var r := IdentRows(p, present, if entry.SomeE? then entry.x.claims else [], 0, [], []);
  Ident(present, present && |r.1| == 0, if present then r.1 else p.topics, r.0)
}

function CountryOf(p: Parsed): int { var e := EntryOf(p.reg, T(p.to)); if e.SomeE? then e.x.country else 0 }

function ModuleCheck(m: Module, p: Parsed, isMint: bool): ModRep {
  var kn := KindName(m.kind);
  if m.kind == 0 then
    var held := if m.identity_balance.AnInt? then m.identity_balance.n else MapNum(p.balances, T(p.to));
    var after := held + p.amount;
    var passes := p.amount <= m.max_balance && after <= m.max_balance;
    ModRep(m.id, kn, passes, U("identity_balance_after ") + NumStr(after) + (if passes then U(" <= ") else U(" > ")) + U("max_balance ") + NumStr(m.max_balance), after, m.max_balance, 0)
  else if m.kind == 1 then
    if !isMint then ModRep(m.id, kn, true, U("not a mint; supply limit applies to mints only"), 0, m.supply_limit, 0)
    else
      var after := (if p.total_supply.AnInt? then p.total_supply.n else 0) + p.amount;
      var passes := after <= m.supply_limit;
      ModRep(m.id, kn, passes, U("supply_after_mint ") + NumStr(after) + (if passes then U(" <= ") else U(" > ")) + U("supply_limit ") + NumStr(m.supply_limit), after, m.supply_limit, 0)
  else if m.kind == 2 then
    var c := CountryOf(p);
    var passes := c !in m.countries;
    ModRep(m.id, kn, passes, U("receiver_country ") + NumStr(c) + (if passes then U(" not in") else U(" in")) + U(" blocked_countries"), 0, 0, c)
  else if m.kind == 3 then
    var c := CountryOf(p);
    var passes := c in m.countries;
    ModRep(m.id, kn, passes, U("receiver_country ") + NumStr(c) + (if passes then U(" in") else U(" not in")) + U(" allowed_countries"), 0, 0, c)
  else ModRep(m.id, kn, m.passes, if m.reason.NoText? then U("caller-declared outcome") else U("caller-declared outcome: ") + m.reason.t, 0, 0, 0)
}

function Reports(ms: seq<Module>, p: Parsed, isMint: bool): seq<ModRep> decreases |ms| {
  if |ms| == 0 then [] else [ModuleCheck(ms[0], p, isMint)] + Reports(ms[1..], p, isMint)
}

function FirstFail(rs: seq<ModRep>): int
  ensures -1 <= FirstFail(rs) < |rs|
  decreases |rs|
{ if |rs| == 0 then -1 else if !rs[0].passes then 0 else (var k := FirstFail(rs[1..]); if k < 0 then -1 else k + 1) }

function FirstGate(gs: seq<Gate>): int
  ensures -1 <= FirstGate(gs) < |gs|
  decreases |gs|
{ if |gs| == 0 then -1 else if !gs[0].passes then 0 else (var k := FirstGate(gs[1..]); if k < 0 then -1 else k + 1) }

function CovFailures(p: Parsed, c: Cov, isMint: bool): seq<seq<int>> {
  var country := CountryOf(p);
  var f1 := if c.allow.AList? && country !in c.allow.l then [U("receiver_country ") + NumStr(country) + U(" not in jurisdiction_allowlist")] else [];
  var joins := if MapNum(p.balances, T(p.to)) == 0 then 1 else 0;
  var leaves := if !isMint && MapNum(p.balances, T(p.from)) == p.amount then 1 else 0;
  var after := c.holders + joins - leaves;
  var f2 := if c.holders_given && after > c.max_holders then [U("holder_count_after ") + NumStr(after) + U(" > max_holder_count ") + NumStr(c.max_holders)] else [];
  var f3 := if c.lock_given && !isMint && c.as_of < c.lockup_until then [U("as_of_unix ") + NumStr(c.as_of) + U(" < lockup_until_unix ") + NumStr(c.lockup_until)] else [];
  f1 + f2 + f3
}

// String(v).slice(0, n) for the values the model covers; anything else is outside the model.
function Context(v: Opt, n: nat): (MText, bool) {
  if v.None? then (NoText, false)
  else if v.v.JStr? then (AText(if |v.v.s| > n then v.v.s[..n] else v.v.s), false)
  else if v.v.JBool? then (AText(BoolStr(v.v.b)), false)
  else if v.v.JNum? && SafeInt(v.v.r) then (var s := NumStr(v.v.r.Floor); (AText(if |s| > n then s[..n] else s), false))
  else (NoText, true)
}

opaque function Compute(pp: Opt): Out {
  var cid := Context(Top(pp, U("chain_id")), 32);
  var nl := Context(Top(pp, U("network_label")), 64);
  var p := ParseInputs(pp);
  var uns := cid.1 || nl.1 || p.trust.unsupported;
  if |p.rs| > 0 then
    Out(true, p.rs, cid.0, nl.0, uns, false, NoText, NoText, false, [], Ident(false, false, [], []), [], false, false, [], [], CAVEAT, 0, 0, false, false)
  else
    var isMint := T(p.from) == ZERO;
    var unfrozen0 := (var balance := MapNum(p.balances, T(p.from)); var locked := MapNum(p.frozen_tokens, T(p.from)); if balance >= locked then balance - locked else 0);
    var frozenTo := MapBool(p.frozen, T(p.to));
    var frozenFrom := MapBool(p.frozen, T(p.from));
    var g0 := if isMint then [] else
      var unfrozen := unfrozen0;
      [Gate(U("TOKEN_PAUSED"), !p.paused, NoText),
       Gate(U("FROZEN"), !frozenTo && !frozenFrom, AText(U("sender_frozen ") + BoolStr(frozenFrom) + U(", receiver_frozen ") + BoolStr(frozenTo))),
       Gate(U("INSUFFICIENT_UNFROZEN_BALANCE"), p.amount <= unfrozen, AText(U("amount ") + NumStr(p.amount) + U(", unfrozen_balance ") + NumStr(unfrozen)))];
    var id := IdentityCheck(p);
    var g1 := Gate(U("IDENTITY_NOT_VERIFIED"), id.verified, AText(if id.present then U("failing_topics [") + Join(id.failing) + U("]") else U("no identity for receiver")));
    var rep := Reports(p.mods, p, isMint);
    var ff := FirstFail(rep);
    var g2 := Gate(U("COMPLIANCE_MODULE"), ff < 0, AText(if ff < 0 then U("all ") + NumStr(|rep|) + U(" modules pass") else U("first failing module ") + rep[ff].id));
    var gates := g0 + [g1, g2];
    var fg := FirstGate(gates);
    var allowed := fg < 0;
    var modId := if ff >= 0 then rep[ff].id else [];
    var denied := if allowed then NoText else if fg == |gates| - 1 then AText(U("COMPLIANCE_MODULE:") + modId) else AText(gates[fg].name);
    var fm := if !allowed && fg == |gates| - 1 then AText(modId) else NoText;
    var cf := if p.cov.SomeE? then CovFailures(p, p.cov.x, isMint) else [];
    var covAllowed := |cf| == 0;
    var div := if p.cov.NoneE? then U("NOT_DECLARED") else if allowed == covAllowed then U("NONE") else if allowed then U("token_allows_covenant_denies") else U("token_denies_covenant_allows");
    Out(false, [], cid.0, nl.0, uns, allowed, denied, fm, isMint, gates, id, rep, p.cov.SomeE?, covAllowed, div, cf, CAVEAT, p.amount, if isMint then 0 else unfrozen0, !isMint && frozenFrom, !isMint && frozenTo)
}

lemma Fact0(pp: Opt)
  ensures var o := Compute(pp); o.refused <==> |o.refusals| > 0
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact1(pp: Opt)
  ensures var o := Compute(pp); forall i, j :: 0 <= i < j < |o.refusals| ==> o.refusals[i] != o.refusals[j]
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact2(pp: Opt)
  ensures var o := Compute(pp); o.refused ==> o.gates == [] && o.report == [] && !o.cov_declared && o.cov_failures == [] && o.identity == Ident(false, false, [], []) && o.denied_by == NoText && o.failing_module == NoText
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact3(pp: Opt)
  ensures var o := Compute(pp); !SParties(pp) ==> U("TRANSFER_PARTIES_MISSING") in o.refusals
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact4(pp: Opt)
  ensures var o := Compute(pp); SParties(pp) && (SFrom(pp) == [] || STo(pp) == []) ==> U("ADDRESS_MALFORMED") in o.refusals
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact5(pp: Opt)
  ensures var o := Compute(pp); SParties(pp) && SFrom(pp) != [] && STo(pp) == SZERO ==> U("RECEIVER_ZERO_ADDRESS") in o.refusals
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact6(pp: Opt)
  ensures var o := Compute(pp); SParties(pp) && SAmtV(pp) < 0 ==> U("AMOUNT_MALFORMED") in o.refusals
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact7(pp: Opt)
  ensures var o := Compute(pp); SParties(pp) && SAmtV(pp) == 0 ==> U("AMOUNT_ZERO") in o.refusals
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact8(pp: Opt)
  ensures var o := Compute(pp); STop(pp, U("required_claim_topics")).None? ==> U("REQUIRED_CLAIM_TOPICS_MISSING") in o.refusals
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact9(pp: Opt)
  ensures var o := Compute(pp); STop(pp, U("trusted_issuers")).None? ==> U("TRUSTED_ISSUERS_MISSING") in o.refusals
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact10(pp: Opt)
  ensures var o := Compute(pp); STop(pp, U("compliance_modules")).None? ==> U("COMPLIANCE_MODULES_MISSING") in o.refusals
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact11(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> o.amount == SAmtV(pp) && o.amount > 0 && o.mint == (SFrom(pp) == SZERO)
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact12(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> |o.gates| == (if o.mint then 2 else 5) && o.gates[|o.gates| - 2].name == U("IDENTITY_NOT_VERIFIED") && o.gates[|o.gates| - 1].name == U("COMPLIANCE_MODULE")
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact13(pp: Opt)
  ensures var o := Compute(pp); !o.refused && !o.mint ==> |o.gates| == 5 && o.gates[0].name == U("TOKEN_PAUSED") && o.gates[0].detail == NoText && o.gates[1].name == U("FROZEN") && o.gates[2].name == U("INSUFFICIENT_UNFROZEN_BALANCE")
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact14(pp: Opt)
  ensures var o := Compute(pp); !o.refused && !o.mint ==> |o.gates| == 5 && o.gates[1].passes == (!o.frozen_from && !o.frozen_to) && o.gates[1].detail == AText(U("sender_frozen ") + SBool(o.frozen_from) + U(", receiver_frozen ") + SBool(o.frozen_to))
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact15(pp: Opt)
  ensures var o := Compute(pp); !o.refused && !o.mint ==> |o.gates| == 5 && o.unfrozen >= 0 && o.gates[2].passes == (o.amount <= o.unfrozen) && o.gates[2].detail == AText(U("amount ") + SNumI(o.amount) + U(", unfrozen_balance ") + SNumI(o.unfrozen))
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact16(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> |o.gates| >= 2 && o.gates[|o.gates| - 2].passes == o.identity.verified && o.gates[|o.gates| - 2].detail == AText(if o.identity.present then U("failing_topics [") + SJoin(o.identity.failing) + U("]") else U("no identity for receiver"))
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact17(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> |o.gates| >= 2 && (o.gates[|o.gates| - 1].passes <==> SLead(o.report) == |o.report|)
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact18(pp: Opt)
  ensures var o := Compute(pp); !o.refused && SLead(o.report) < |o.report| ==> |o.gates| >= 2 && o.gates[|o.gates| - 1].detail == AText(U("first failing module ") + o.report[SLead(o.report)].id)
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact19(pp: Opt)
  ensures var o := Compute(pp); !o.refused && SLead(o.report) == |o.report| ==> |o.gates| >= 2 && o.gates[|o.gates| - 1].detail == AText(U("all ") + SNumI(|o.report|) + U(" modules pass"))
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact20(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> (o.allowed <==> SLeadG(o.gates) == |o.gates|)
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact21(pp: Opt)
  ensures var o := Compute(pp); !o.refused && SLeadG(o.gates) < |o.gates| ==> o.denied_by == AText(if SLeadG(o.gates) == |o.gates| - 1 then U("COMPLIANCE_MODULE:") + STx(o.failing_module) else o.gates[SLeadG(o.gates)].name)
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact22(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> (o.allowed <==> o.denied_by == NoText)
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact23(pp: Opt)
  ensures var o := Compute(pp); o.failing_module.AText? <==> (!o.refused && |o.gates| > 0 && SLeadG(o.gates) == |o.gates| - 1)
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact24(pp: Opt)
  ensures var o := Compute(pp); o.failing_module.AText? ==> SLead(o.report) < |o.report| && o.failing_module.t == o.report[SLead(o.report)].id
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact25(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> |o.report| == |SMods(pp)| && forall i :: 0 <= i < |o.report| ==> o.report[i].id == SStr(SIn(Some(SMods(pp)[i]), U("id"))) && o.report[i].mtype == SStr(SIn(Some(SMods(pp)[i]), U("type")))
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact26(pp: Opt)
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.report| ==> o.report[i].mtype == U("max_balance") ==> o.report[i].passes == (o.amount <= o.report[i].limit && o.report[i].after <= o.report[i].limit) && o.report[i].after >= o.amount && o.report[i].detail == U("identity_balance_after ") + SNumI(o.report[i].after) + (if o.report[i].passes then U(" <= ") else U(" > ")) + U("max_balance ") + SNumI(o.report[i].limit)
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact27(pp: Opt)
  ensures var o := Compute(pp); !o.refused && |o.report| == |SMods(pp)| ==> forall i :: 0 <= i < |o.report| ==> (o.report[i].mtype == U("max_balance") ==> o.report[i].limit == SUintV(SParam(SMods(pp)[i], U("max_balance")))) && (o.report[i].mtype == U("supply_limit") ==> o.report[i].limit == SUintV(SParam(SMods(pp)[i], U("supply_limit"))))
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact28(pp: Opt)
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.report| ==> o.report[i].mtype == U("supply_limit") ==> (!o.mint ==> o.report[i].passes && o.report[i].detail == U("not a mint; supply limit applies to mints only")) && (o.mint ==> o.report[i].passes == (o.report[i].after <= o.report[i].limit) && o.report[i].after >= o.amount && o.report[i].detail == U("supply_after_mint ") + SNumI(o.report[i].after) + (if o.report[i].passes then U(" <= ") else U(" > ")) + U("supply_limit ") + SNumI(o.report[i].limit))
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact29(pp: Opt)
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.report| ==> o.report[i].mtype == U("country_restriction") ==> o.report[i].detail == U("receiver_country ") + SNumI(o.report[i].country) + (if o.report[i].passes then U(" not in") else U(" in")) + U(" blocked_countries")
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact30(pp: Opt)
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.report| ==> o.report[i].mtype == U("country_whitelist") ==> o.report[i].detail == U("receiver_country ") + SNumI(o.report[i].country) + (if o.report[i].passes then U(" in") else U(" not in")) + U(" allowed_countries")
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact31(pp: Opt)
  ensures var o := Compute(pp); !o.refused && |o.report| == |SMods(pp)| ==> forall i :: 0 <= i < |o.report| ==> o.report[i].mtype == U("pass_through") ==> SParam(SMods(pp)[i], U("passes")) == Some(JBool(o.report[i].passes)) && o.report[i].detail == SReason(SMods(pp)[i])
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact32(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> |o.identity.topics| == |STopics(pp)| && forall i :: 0 <= i < |o.identity.topics| ==> o.identity.topics[i].topic == SNumV(STopics(pp)[i])
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact33(pp: Opt)
  ensures var o := Compute(pp); o.identity.verified <==> (o.identity.present && forall i :: 0 <= i < |o.identity.topics| ==> o.identity.topics[i].satisfied)
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact34(pp: Opt)
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.identity.topics| ==> (o.identity.topics[i].satisfied <==> (o.identity.present && o.identity.topics[i].issuer_count > 0 && o.identity.topics[i].valid)) && (o.identity.topics[i].valid ==> o.identity.topics[i].found) && o.identity.topics[i].issuer_count >= 0 && (!o.identity.present ==> !o.identity.topics[i].found)
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact35(pp: Opt)
  ensures var o := Compute(pp); o.identity.failing == (if o.identity.present then SFailing(o.identity.topics) else SRowTopics(o.identity.topics))
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact36(pp: Opt)
  ensures var o := Compute(pp); o.cov_declared <==> (!o.refused && STop(pp, U("fund_covenant")).Some?)
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact37(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> (o.cov_allowed <==> o.cov_failures == []) && |o.cov_failures| <= 3
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact38(pp: Opt)
  ensures var o := Compute(pp); !o.refused ==> o.divergence == (if !o.cov_declared then U("NOT_DECLARED") else if o.allowed == o.cov_allowed then U("NONE") else if o.allowed then U("token_allows_covenant_denies") else U("token_denies_covenant_allows"))
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact39(pp: Opt)
  ensures var o := Compute(pp); o.caveat == U("Recomputed from caller-declared state only. No chain was read; the node cannot confirm that the declared registry, claims, modules or token state match any deployed contract. Not legal advice and not a determination that a transfer is lawful.")
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

lemma Fact40(pp: Opt)
  ensures var o := Compute(pp); (STop(pp, U("chain_id")).Some? && STop(pp, U("chain_id")).v.JStr? ==> o.chain == AText(SCut(STop(pp, U("chain_id")).v.s, 32))) && (STop(pp, U("chain_id")).None? ==> o.chain == NoText)
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}
lemma Fact41(pp: Opt)
  ensures var o := Compute(pp); (STop(pp, U("network_label")).Some? && STop(pp, U("network_label")).v.JStr? ==> o.network == AText(SCut(STop(pp, U("network_label")).v.s, 64))) && (STop(pp, U("network_label")).None? ==> o.network == NoText)
{
  reveal Compute();
  reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();
  ParseFacts(pp);
  AllFacts();
  IdentFacts(ParseInputs(pp));
  MapNonneg(ParseInputs(pp).balances, T(ParseInputs(pp).to));
  Extra(pp);
  ReportsSpec(pp);
  RepProps(pp);
  CovFacts(pp);
  LeadFacts(pp);
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.refused <==> |o.refusals| > 0
  ensures forall i, j :: 0 <= i < j < |o.refusals| ==> o.refusals[i] != o.refusals[j]
  ensures o.refused ==> o.gates == [] && o.report == [] && !o.cov_declared && o.cov_failures == [] && o.identity == Ident(false, false, [], []) && o.denied_by == NoText && o.failing_module == NoText
  ensures !SParties(pp) ==> U("TRANSFER_PARTIES_MISSING") in o.refusals
  ensures SParties(pp) && (SFrom(pp) == [] || STo(pp) == []) ==> U("ADDRESS_MALFORMED") in o.refusals
  ensures SParties(pp) && SFrom(pp) != [] && STo(pp) == SZERO ==> U("RECEIVER_ZERO_ADDRESS") in o.refusals
  ensures SParties(pp) && SAmtV(pp) < 0 ==> U("AMOUNT_MALFORMED") in o.refusals
  ensures SParties(pp) && SAmtV(pp) == 0 ==> U("AMOUNT_ZERO") in o.refusals
  ensures STop(pp, U("required_claim_topics")).None? ==> U("REQUIRED_CLAIM_TOPICS_MISSING") in o.refusals
  ensures STop(pp, U("trusted_issuers")).None? ==> U("TRUSTED_ISSUERS_MISSING") in o.refusals
  ensures STop(pp, U("compliance_modules")).None? ==> U("COMPLIANCE_MODULES_MISSING") in o.refusals
  ensures !o.refused ==> o.amount == SAmtV(pp) && o.amount > 0 && o.mint == (SFrom(pp) == SZERO)
  ensures !o.refused ==> |o.gates| == (if o.mint then 2 else 5) && o.gates[|o.gates| - 2].name == U("IDENTITY_NOT_VERIFIED") && o.gates[|o.gates| - 1].name == U("COMPLIANCE_MODULE")
  ensures !o.refused && !o.mint ==> |o.gates| == 5 && o.gates[0].name == U("TOKEN_PAUSED") && o.gates[0].detail == NoText && o.gates[1].name == U("FROZEN") && o.gates[2].name == U("INSUFFICIENT_UNFROZEN_BALANCE")
  ensures !o.refused && !o.mint ==> |o.gates| == 5 && o.gates[1].passes == (!o.frozen_from && !o.frozen_to) && o.gates[1].detail == AText(U("sender_frozen ") + SBool(o.frozen_from) + U(", receiver_frozen ") + SBool(o.frozen_to))
  ensures !o.refused && !o.mint ==> |o.gates| == 5 && o.unfrozen >= 0 && o.gates[2].passes == (o.amount <= o.unfrozen) && o.gates[2].detail == AText(U("amount ") + SNumI(o.amount) + U(", unfrozen_balance ") + SNumI(o.unfrozen))
  ensures !o.refused ==> |o.gates| >= 2 && o.gates[|o.gates| - 2].passes == o.identity.verified && o.gates[|o.gates| - 2].detail == AText(if o.identity.present then U("failing_topics [") + SJoin(o.identity.failing) + U("]") else U("no identity for receiver"))
  ensures !o.refused ==> |o.gates| >= 2 && (o.gates[|o.gates| - 1].passes <==> SLead(o.report) == |o.report|)
  ensures !o.refused && SLead(o.report) < |o.report| ==> |o.gates| >= 2 && o.gates[|o.gates| - 1].detail == AText(U("first failing module ") + o.report[SLead(o.report)].id)
  ensures !o.refused && SLead(o.report) == |o.report| ==> |o.gates| >= 2 && o.gates[|o.gates| - 1].detail == AText(U("all ") + SNumI(|o.report|) + U(" modules pass"))
  ensures !o.refused ==> (o.allowed <==> SLeadG(o.gates) == |o.gates|)
  ensures !o.refused && SLeadG(o.gates) < |o.gates| ==> o.denied_by == AText(if SLeadG(o.gates) == |o.gates| - 1 then U("COMPLIANCE_MODULE:") + STx(o.failing_module) else o.gates[SLeadG(o.gates)].name)
  ensures !o.refused ==> (o.allowed <==> o.denied_by == NoText)
  ensures o.failing_module.AText? <==> (!o.refused && |o.gates| > 0 && SLeadG(o.gates) == |o.gates| - 1)
  ensures o.failing_module.AText? ==> SLead(o.report) < |o.report| && o.failing_module.t == o.report[SLead(o.report)].id
  ensures !o.refused ==> |o.report| == |SMods(pp)| && forall i :: 0 <= i < |o.report| ==> o.report[i].id == SStr(SIn(Some(SMods(pp)[i]), U("id"))) && o.report[i].mtype == SStr(SIn(Some(SMods(pp)[i]), U("type")))
  ensures forall i :: 0 <= i < |o.report| ==> o.report[i].mtype == U("max_balance") ==> o.report[i].passes == (o.amount <= o.report[i].limit && o.report[i].after <= o.report[i].limit) && o.report[i].after >= o.amount && o.report[i].detail == U("identity_balance_after ") + SNumI(o.report[i].after) + (if o.report[i].passes then U(" <= ") else U(" > ")) + U("max_balance ") + SNumI(o.report[i].limit)
  ensures !o.refused && |o.report| == |SMods(pp)| ==> forall i :: 0 <= i < |o.report| ==> (o.report[i].mtype == U("max_balance") ==> o.report[i].limit == SUintV(SParam(SMods(pp)[i], U("max_balance")))) && (o.report[i].mtype == U("supply_limit") ==> o.report[i].limit == SUintV(SParam(SMods(pp)[i], U("supply_limit"))))
  ensures forall i :: 0 <= i < |o.report| ==> o.report[i].mtype == U("supply_limit") ==> (!o.mint ==> o.report[i].passes && o.report[i].detail == U("not a mint; supply limit applies to mints only")) && (o.mint ==> o.report[i].passes == (o.report[i].after <= o.report[i].limit) && o.report[i].after >= o.amount && o.report[i].detail == U("supply_after_mint ") + SNumI(o.report[i].after) + (if o.report[i].passes then U(" <= ") else U(" > ")) + U("supply_limit ") + SNumI(o.report[i].limit))
  ensures forall i :: 0 <= i < |o.report| ==> o.report[i].mtype == U("country_restriction") ==> o.report[i].detail == U("receiver_country ") + SNumI(o.report[i].country) + (if o.report[i].passes then U(" not in") else U(" in")) + U(" blocked_countries")
  ensures forall i :: 0 <= i < |o.report| ==> o.report[i].mtype == U("country_whitelist") ==> o.report[i].detail == U("receiver_country ") + SNumI(o.report[i].country) + (if o.report[i].passes then U(" in") else U(" not in")) + U(" allowed_countries")
  ensures !o.refused && |o.report| == |SMods(pp)| ==> forall i :: 0 <= i < |o.report| ==> o.report[i].mtype == U("pass_through") ==> SParam(SMods(pp)[i], U("passes")) == Some(JBool(o.report[i].passes)) && o.report[i].detail == SReason(SMods(pp)[i])
  ensures !o.refused ==> |o.identity.topics| == |STopics(pp)| && forall i :: 0 <= i < |o.identity.topics| ==> o.identity.topics[i].topic == SNumV(STopics(pp)[i])
  ensures o.identity.verified <==> (o.identity.present && forall i :: 0 <= i < |o.identity.topics| ==> o.identity.topics[i].satisfied)
  ensures forall i :: 0 <= i < |o.identity.topics| ==> (o.identity.topics[i].satisfied <==> (o.identity.present && o.identity.topics[i].issuer_count > 0 && o.identity.topics[i].valid)) && (o.identity.topics[i].valid ==> o.identity.topics[i].found) && o.identity.topics[i].issuer_count >= 0 && (!o.identity.present ==> !o.identity.topics[i].found)
  ensures o.identity.failing == (if o.identity.present then SFailing(o.identity.topics) else SRowTopics(o.identity.topics))
  ensures o.cov_declared <==> (!o.refused && STop(pp, U("fund_covenant")).Some?)
  ensures !o.refused ==> (o.cov_allowed <==> o.cov_failures == []) && |o.cov_failures| <= 3
  ensures !o.refused ==> o.divergence == (if !o.cov_declared then U("NOT_DECLARED") else if o.allowed == o.cov_allowed then U("NONE") else if o.allowed then U("token_allows_covenant_denies") else U("token_denies_covenant_allows"))
  ensures o.caveat == U("Recomputed from caller-declared state only. No chain was read; the node cannot confirm that the declared registry, claims, modules or token state match any deployed contract. Not legal advice and not a determination that a transfer is lawful.")
  ensures (STop(pp, U("chain_id")).Some? && STop(pp, U("chain_id")).v.JStr? ==> o.chain == AText(SCut(STop(pp, U("chain_id")).v.s, 32))) && (STop(pp, U("chain_id")).None? ==> o.chain == NoText)
  ensures (STop(pp, U("network_label")).Some? && STop(pp, U("network_label")).v.JStr? ==> o.network == AText(SCut(STop(pp, U("network_label")).v.s, 64))) && (STop(pp, U("network_label")).None? ==> o.network == NoText)
{
  Fact0(pp);
  Fact1(pp);
  Fact2(pp);
  Fact3(pp);
  Fact4(pp);
  Fact5(pp);
  Fact6(pp);
  Fact7(pp);
  Fact8(pp);
  Fact9(pp);
  Fact10(pp);
  Fact11(pp);
  Fact12(pp);
  Fact13(pp);
  Fact14(pp);
  Fact15(pp);
  Fact16(pp);
  Fact17(pp);
  Fact18(pp);
  Fact19(pp);
  Fact20(pp);
  Fact21(pp);
  Fact22(pp);
  Fact23(pp);
  Fact24(pp);
  Fact25(pp);
  Fact26(pp);
  Fact27(pp);
  Fact28(pp);
  Fact29(pp);
  Fact30(pp);
  Fact31(pp);
  Fact32(pp);
  Fact33(pp);
  Fact34(pp);
  Fact35(pp);
  Fact36(pp);
  Fact37(pp);
  Fact38(pp);
  Fact39(pp);
  Fact40(pp);
  Fact41(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.refused <==> |o.refusals| > 0;
  assert forall i, j :: 0 <= i < j < |o.refusals| ==> o.refusals[i] != o.refusals[j];
  assert o.refused ==> o.gates == [] && o.report == [] && !o.cov_declared && o.cov_failures == [] && o.identity == Ident(false, false, [], []) && o.denied_by == NoText && o.failing_module == NoText;
  assert !SParties(pp) ==> U("TRANSFER_PARTIES_MISSING") in o.refusals;
  assert SParties(pp) && (SFrom(pp) == [] || STo(pp) == []) ==> U("ADDRESS_MALFORMED") in o.refusals;
  assert SParties(pp) && SFrom(pp) != [] && STo(pp) == SZERO ==> U("RECEIVER_ZERO_ADDRESS") in o.refusals;
  assert SParties(pp) && SAmtV(pp) < 0 ==> U("AMOUNT_MALFORMED") in o.refusals;
  assert SParties(pp) && SAmtV(pp) == 0 ==> U("AMOUNT_ZERO") in o.refusals;
  assert STop(pp, U("required_claim_topics")).None? ==> U("REQUIRED_CLAIM_TOPICS_MISSING") in o.refusals;
  assert STop(pp, U("trusted_issuers")).None? ==> U("TRUSTED_ISSUERS_MISSING") in o.refusals;
  assert STop(pp, U("compliance_modules")).None? ==> U("COMPLIANCE_MODULES_MISSING") in o.refusals;
  assert !o.refused ==> o.amount == SAmtV(pp) && o.amount > 0 && o.mint == (SFrom(pp) == SZERO);
  assert !o.refused ==> |o.gates| == (if o.mint then 2 else 5) && o.gates[|o.gates| - 2].name == U("IDENTITY_NOT_VERIFIED") && o.gates[|o.gates| - 1].name == U("COMPLIANCE_MODULE");
  assert !o.refused && !o.mint ==> |o.gates| == 5 && o.gates[0].name == U("TOKEN_PAUSED") && o.gates[0].detail == NoText && o.gates[1].name == U("FROZEN") && o.gates[2].name == U("INSUFFICIENT_UNFROZEN_BALANCE");
  assert !o.refused && !o.mint ==> |o.gates| == 5 && o.gates[1].passes == (!o.frozen_from && !o.frozen_to) && o.gates[1].detail == AText(U("sender_frozen ") + SBool(o.frozen_from) + U(", receiver_frozen ") + SBool(o.frozen_to));
  assert !o.refused && !o.mint ==> |o.gates| == 5 && o.unfrozen >= 0 && o.gates[2].passes == (o.amount <= o.unfrozen) && o.gates[2].detail == AText(U("amount ") + SNumI(o.amount) + U(", unfrozen_balance ") + SNumI(o.unfrozen));
  assert !o.refused ==> |o.gates| >= 2 && o.gates[|o.gates| - 2].passes == o.identity.verified && o.gates[|o.gates| - 2].detail == AText(if o.identity.present then U("failing_topics [") + SJoin(o.identity.failing) + U("]") else U("no identity for receiver"));
  assert !o.refused ==> |o.gates| >= 2 && (o.gates[|o.gates| - 1].passes <==> SLead(o.report) == |o.report|);
  assert !o.refused && SLead(o.report) < |o.report| ==> |o.gates| >= 2 && o.gates[|o.gates| - 1].detail == AText(U("first failing module ") + o.report[SLead(o.report)].id);
  assert !o.refused && SLead(o.report) == |o.report| ==> |o.gates| >= 2 && o.gates[|o.gates| - 1].detail == AText(U("all ") + SNumI(|o.report|) + U(" modules pass"));
  assert !o.refused ==> (o.allowed <==> SLeadG(o.gates) == |o.gates|);
  assert !o.refused && SLeadG(o.gates) < |o.gates| ==> o.denied_by == AText(if SLeadG(o.gates) == |o.gates| - 1 then U("COMPLIANCE_MODULE:") + STx(o.failing_module) else o.gates[SLeadG(o.gates)].name);
  assert !o.refused ==> (o.allowed <==> o.denied_by == NoText);
  assert o.failing_module.AText? <==> (!o.refused && |o.gates| > 0 && SLeadG(o.gates) == |o.gates| - 1);
  assert o.failing_module.AText? ==> SLead(o.report) < |o.report| && o.failing_module.t == o.report[SLead(o.report)].id;
  assert !o.refused ==> |o.report| == |SMods(pp)| && forall i :: 0 <= i < |o.report| ==> o.report[i].id == SStr(SIn(Some(SMods(pp)[i]), U("id"))) && o.report[i].mtype == SStr(SIn(Some(SMods(pp)[i]), U("type")));
  assert forall i :: 0 <= i < |o.report| ==> o.report[i].mtype == U("max_balance") ==> o.report[i].passes == (o.amount <= o.report[i].limit && o.report[i].after <= o.report[i].limit) && o.report[i].after >= o.amount && o.report[i].detail == U("identity_balance_after ") + SNumI(o.report[i].after) + (if o.report[i].passes then U(" <= ") else U(" > ")) + U("max_balance ") + SNumI(o.report[i].limit);
  assert !o.refused && |o.report| == |SMods(pp)| ==> forall i :: 0 <= i < |o.report| ==> (o.report[i].mtype == U("max_balance") ==> o.report[i].limit == SUintV(SParam(SMods(pp)[i], U("max_balance")))) && (o.report[i].mtype == U("supply_limit") ==> o.report[i].limit == SUintV(SParam(SMods(pp)[i], U("supply_limit"))));
  assert forall i :: 0 <= i < |o.report| ==> o.report[i].mtype == U("supply_limit") ==> (!o.mint ==> o.report[i].passes && o.report[i].detail == U("not a mint; supply limit applies to mints only")) && (o.mint ==> o.report[i].passes == (o.report[i].after <= o.report[i].limit) && o.report[i].after >= o.amount && o.report[i].detail == U("supply_after_mint ") + SNumI(o.report[i].after) + (if o.report[i].passes then U(" <= ") else U(" > ")) + U("supply_limit ") + SNumI(o.report[i].limit));
  assert forall i :: 0 <= i < |o.report| ==> o.report[i].mtype == U("country_restriction") ==> o.report[i].detail == U("receiver_country ") + SNumI(o.report[i].country) + (if o.report[i].passes then U(" not in") else U(" in")) + U(" blocked_countries");
  assert forall i :: 0 <= i < |o.report| ==> o.report[i].mtype == U("country_whitelist") ==> o.report[i].detail == U("receiver_country ") + SNumI(o.report[i].country) + (if o.report[i].passes then U(" in") else U(" not in")) + U(" allowed_countries");
  assert !o.refused && |o.report| == |SMods(pp)| ==> forall i :: 0 <= i < |o.report| ==> o.report[i].mtype == U("pass_through") ==> SParam(SMods(pp)[i], U("passes")) == Some(JBool(o.report[i].passes)) && o.report[i].detail == SReason(SMods(pp)[i]);
  assert !o.refused ==> |o.identity.topics| == |STopics(pp)| && forall i :: 0 <= i < |o.identity.topics| ==> o.identity.topics[i].topic == SNumV(STopics(pp)[i]);
  assert o.identity.verified <==> (o.identity.present && forall i :: 0 <= i < |o.identity.topics| ==> o.identity.topics[i].satisfied);
  assert forall i :: 0 <= i < |o.identity.topics| ==> (o.identity.topics[i].satisfied <==> (o.identity.present && o.identity.topics[i].issuer_count > 0 && o.identity.topics[i].valid)) && (o.identity.topics[i].valid ==> o.identity.topics[i].found) && o.identity.topics[i].issuer_count >= 0 && (!o.identity.present ==> !o.identity.topics[i].found);
  assert o.identity.failing == (if o.identity.present then SFailing(o.identity.topics) else SRowTopics(o.identity.topics));
  assert o.cov_declared <==> (!o.refused && STop(pp, U("fund_covenant")).Some?);
  assert !o.refused ==> (o.cov_allowed <==> o.cov_failures == []) && |o.cov_failures| <= 3;
  assert !o.refused ==> o.divergence == (if !o.cov_declared then U("NOT_DECLARED") else if o.allowed == o.cov_allowed then U("NONE") else if o.allowed then U("token_allows_covenant_denies") else U("token_denies_covenant_allows"));
  assert o.caveat == U("Recomputed from caller-declared state only. No chain was read; the node cannot confirm that the declared registry, claims, modules or token state match any deployed contract. Not legal advice and not a determination that a transfer is lawful.");
  assert (STop(pp, U("chain_id")).Some? && STop(pp, U("chain_id")).v.JStr? ==> o.chain == AText(SCut(STop(pp, U("chain_id")).v.s, 32))) && (STop(pp, U("chain_id")).None? ==> o.chain == NoText);
  assert (STop(pp, U("network_label")).Some? && STop(pp, U("network_label")).v.JStr? ==> o.network == AText(SCut(STop(pp, U("network_label")).v.s, 64))) && (STop(pp, U("network_label")).None? ==> o.network == NoText);
}

// ---- Specification helpers, written independently of the functions above ----

opaque function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt
  decreases |ps|
{
  if |ps| == 0 then None else if ps[0].0 != key then SFind(ps[1..], key) else Some(ps[0].1)
}

opaque function SIn(x: Opt, key: seq<int>): Opt {
  match x
  case Some(JObj(ps)) => SFind(ps, key)
  case _ => None
}

// A top-level field; null counts as absent.
opaque function STop(pp: Opt, key: seq<int>): Opt {
  match SIn(pp, key)
  case Some(JNull) => None
  case v => v
}

opaque function SArrOf(v: Opt): seq<J> { match v case Some(JArr(a)) => a case _ => [] }

opaque function SStr(v: Opt): seq<int> { match v case Some(JStr(s)) => s case _ => [] }

opaque function SLowC(c: int): int { if 65 <= c <= 90 then c + 32 else c }

// An address as the kernel accepts it, lower-cased; [] when it is refused.
opaque function SAddr(v: Opt): seq<int> {
  match v
  case Some(JStr(s)) =>
    if |s| != 42 then []
    else
      var a := seq(42, i requires 0 <= i < 42 => SLowC(s[i]));
      if a[..2] == [48, 120] && (forall c :: c in a[2..] ==> (48 <= c <= 57 || 97 <= c <= 102)) then a else []
  case _ => []
}

const SZERO: seq<int> := U("0x0000000000000000000000000000000000000000")

opaque function SVal(s: seq<int>): int decreases |s| { if s == [] then 0 else SVal(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) }

// A uint as the kernel reads it, or -1 when it is refused.
opaque function SUintV(v: Opt): int {
  match v
  case Some(JNum(r)) => if r >= 0.0 && r == r.Floor as real && r.Floor <= 9007199254740991 then r.Floor else -1
  case Some(JStr(s)) => if s == [48] || (1 <= |s| <= 78 && 49 <= s[0] <= 57 && (forall c :: c in s ==> 48 <= c <= 57)) then SVal(s) else -1
  case _ => -1
}

opaque function SNumV(j: J): int { match j case JNum(r) => r.Floor case _ => -1 }

opaque function SNum(n: nat): seq<int> decreases n { if n <= 9 then [48 + n] else SNum(n / 10) + [48 + n % 10] }

opaque function SNumI(n: int): seq<int> { if n < 0 then [45] + SNum(-n) else SNum(n) }

opaque function SJoin(ns: seq<int>): seq<int> decreases |ns| {
  if ns == [] then [] else if |ns| == 1 then SNumI(ns[0]) else SJoin(ns[..|ns| - 1]) + [44] + SNumI(ns[|ns| - 1])
}

opaque function SBool(b: bool): seq<int> { if b then [116, 114, 117, 101] else [102, 97, 108, 115, 101] }

opaque function SCut(s: seq<int>, n: nat): seq<int> { if |s| <= n then s else s[..n] }

opaque function SXfer(pp: Opt): Opt { STop(pp, [116, 114, 97, 110, 115, 102, 101, 114]) }

opaque predicate SParties(pp: Opt) { SIn(SXfer(pp), [102, 114, 111, 109]).Some? && SIn(SXfer(pp), [116, 111]).Some? }

opaque function SFrom(pp: Opt): seq<int> { SAddr(SIn(SXfer(pp), [102, 114, 111, 109])) }
opaque function STo(pp: Opt): seq<int> { SAddr(SIn(SXfer(pp), [116, 111])) }
opaque function SAmtV(pp: Opt): int { SUintV(SIn(SXfer(pp), [97, 109, 111, 117, 110, 116])) }

opaque function SMods(pp: Opt): seq<J> { SArrOf(STop(pp, U("compliance_modules"))) }
opaque function STopics(pp: Opt): seq<J> { SArrOf(STop(pp, U("required_claim_topics"))) }

opaque function SParam(m: J, key: seq<int>): Opt { SIn(SIn(Some(m), [112, 97, 114, 97, 109, 115]), key) }

opaque function SRowTopics(rs: seq<TopicRow>): seq<int> decreases |rs| { if rs == [] then [] else SRowTopics(rs[..|rs| - 1]) + [rs[|rs| - 1].topic] }

opaque function SFailing(rs: seq<TopicRow>): seq<int> decreases |rs| {
  if rs == [] then [] else SFailing(rs[..|rs| - 1]) + (if rs[|rs| - 1].issuer_count > 0 && rs[|rs| - 1].valid then [] else [rs[|rs| - 1].topic])
}

opaque function STx(m: MText): seq<int> { match m case AText(t) => t case NoText => [] }

opaque function SReason(m: J): seq<int> {
  match SParam(m, U("reason"))
  case Some(JStr(s)) => U("caller-declared outcome: ") + SCut(s, 200)
  case _ => U("caller-declared outcome")
}

// How many of the rows, from the first, pass.
opaque function SLead(rs: seq<ModRep>): int ensures 0 <= SLead(rs) <= |rs| decreases |rs| { if rs == [] || !rs[0].passes then 0 else 1 + SLead(rs[1..]) }

opaque function SLeadG(gs: seq<Gate>): int ensures 0 <= SLeadG(gs) <= |gs| decreases |gs| { if gs == [] || !gs[0].passes then 0 else 1 + SLeadG(gs[1..]) }


// ---- Lemmas tying the model's functions to the specification helpers ----

predicate Sub(a: seq<seq<int>>, b: seq<seq<int>>) { forall x :: x in a ==> x in b }
predicate Distinct(a: seq<seq<int>>) { forall i, j :: 0 <= i < j < |a| ==> a[i] != a[j] }

lemma FindSame(ps: seq<(seq<int>, J)>, key: seq<int>)
  ensures SFind(ps, key) == LookupPairs(ps, key)
  decreases |ps|
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if |ps| > 0 && ps[0].0 != key { FindSame(ps[1..], key); }
}

lemma InSame(x: Opt, key: seq<int>)
  ensures SIn(x, key) == Get(x, key)
  ensures STop(x, key) == Top(x, key)
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if x.Some? && x.v.JObj? { FindSame(x.v.o, key); }
}

lemma RefuseFacts(rs: seq<seq<int>>, r: seq<int>)
  ensures Sub(rs, Refuse(rs, r)) && r in Refuse(rs, r) && Refuse(rs, r) != []
  ensures Distinct(rs) ==> Distinct(Refuse(rs, r))
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
}

lemma Refuse6Facts(rs: seq<seq<int>>, more: seq<seq<int>>)
  ensures Sub(rs, Refuse6(rs, more))
  ensures Distinct(rs) ==> Distinct(Refuse6(rs, more))
  ensures |more| > 0 ==> Refuse6(rs, more) != []
  decreases |more|
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if |more| > 0 { RefuseFacts(rs, more[0]); Refuse6Facts(Refuse(rs, more[0]), more[1..]); }
}

lemma EmptySub(a: seq<seq<int>>, b: seq<seq<int>>)
  requires Sub(a, b) && b == []
  ensures a == []
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if a != [] { assert a[0] in a; }
}

lemma TopicsFacts(a: seq<J>, i: nat, rs: seq<seq<int>>, ts: seq<int>)
  requires i <= |a|
  ensures var r := TopicsOf(a, i, rs, ts); Sub(rs, r.rs) && (Distinct(rs) ==> Distinct(r.rs))
  ensures var r := TopicsOf(a, i, rs, ts); r.rs == [] ==> |r.ts| == |ts| + |a| - i && r.ts[..|ts|] == ts && forall k :: i <= k < |a| ==> r.ts[|ts| + k - i] == SNumV(a[k])
  decreases |a| - i
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if i < |a| {
    var n := ToTopic(Some(a[i]));
    RefuseFacts(rs, U("REQUIRED_TOPICS_MALFORMED")); RefuseFacts(rs, U("DUPLICATE_REQUIRED_TOPIC"));
    if n.AnInt? && n.n !in ts {
      TopicsFacts(a, i + 1, rs, ts + [n.n]);
      var r := TopicsOf(a, i, rs, ts);
      if r.rs == [] {
        assert r.ts[..|ts| + 1] == ts + [n.n];
        assert r.ts[..|ts|] == (ts + [n.n])[..|ts|];
        assert r.ts[|ts|] == n.n;
      }
    }
  }
}

lemma RegFacts(a: seq<J>, i: nat, rs: seq<seq<int>>, es: seq<Entry>)
  requires i <= |a|
  ensures var r := RegOf(a, i, rs, es); Sub(rs, r.rs) && (Distinct(rs) ==> Distinct(r.rs))
  decreases |a| - i
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if i < |a| {
    RefuseFacts(rs, U("IDENTITY_REGISTRY_MALFORMED")); RefuseFacts(rs, U("DUPLICATE_REGISTRY_ADDRESS")); RefuseFacts(rs, U("DUPLICATE_CLAIM"));
    RefuseFacts(Refuse(rs, U("DUPLICATE_CLAIM")), U("IDENTITY_REGISTRY_MALFORMED"));
    var e := Some(a[i]);
    var ad := if IsObj(e) then NormAddr(Get(e, U("address"))) else NoText;
    var ip := Get(e, U("identity_present"));
    if !(ad.NoText? || !(ip.Some? && ip.v.JBool?)) && !HasEntry(es, ad.t) {
      var co := Get(e, U("country"));
      var country := if co.None? then AnInt(0) else ToCountry(co);
      var rc := Get(e, U("claims"));
      var raw := if rc.None? then JArr([]) else rc.v;
      if country.AnInt? && raw.JArr? && |raw.a| <= 32 {
        var cp := ClaimsOf(raw.a, 0, []);
        if cp.ok { RegFacts(a, i + 1, rs, es + [Entry(ad.t, ip.v.b, country.n, cp.claims)]); }
      }
    }
  }
}

predicate ModOk(m: Module, j: J) {
  m.id == SStr(SIn(Some(j), U("id"))) && 0 <= m.kind <= 4 && KindName(m.kind) == SStr(SIn(Some(j), U("type")))
  && (m.kind == 0 ==> m.max_balance == SUintV(SParam(j, U("max_balance"))) && m.max_balance >= 0 && (m.identity_balance.AnInt? ==> m.identity_balance.n >= 0))
  && (m.kind == 1 ==> m.supply_limit == SUintV(SParam(j, U("supply_limit"))) && m.supply_limit >= 0)
  && (m.kind == 4 ==> SParam(j, U("passes")) == Some(JBool(m.passes)) && (if m.reason.NoText? then U("caller-declared outcome") else U("caller-declared outcome: ") + m.reason.t) == SReason(j))
}

lemma KindSame(t: Opt)
  ensures KindOf(t) >= 0 ==> KindOf(t) <= 4 && t == Some(JStr(KindName(KindOf(t))))
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
}

lemma ParamSame(m: J, key: seq<int>)
  ensures var pr := Get(Some(m), U("params")); var p := if pr.None? then Some(JObj([])) else pr; IsObj(p) ==> Get(p, key) == SParam(m, key)
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  assert U("params") == [112, 97, 114, 97, 109, 115];
  InSame(Some(m), U("params"));
  var pr := Get(Some(m), U("params"));
  if pr.Some? { InSame(pr, key); }
}

lemma ModsFacts(a: seq<J>, i: nat, rs: seq<seq<int>>, ms: seq<Module>)
  requires i <= |a|
  ensures var r := ModsOf(a, i, rs, ms); Sub(rs, r.rs) && (Distinct(rs) ==> Distinct(r.rs))
  ensures var r := ModsOf(a, i, rs, ms); r.rs == [] ==> |r.ms| == |ms| + |a| - i && r.ms[..|ms|] == ms && forall k :: i <= k < |a| ==> ModOk(r.ms[|ms| + k - i], a[k])
  decreases |a| - i
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if i < |a| {
    var m := Some(a[i]);
    RefuseFacts(rs, U("COMPLIANCE_MODULES_MALFORMED")); RefuseFacts(rs, U("DUPLICATE_MODULE_ID")); RefuseFacts(rs, U("UNKNOWN_MODULE_TYPE")); RefuseFacts(rs, U("MODULE_PARAMS_MALFORMED"));
    InSame(m, U("id")); InSame(m, U("type"));
    KindSame(Get(m, U("type")));
    ParamSame(a[i], U("max_balance")); ParamSame(a[i], U("identity_balance")); ParamSame(a[i], U("supply_limit")); ParamSame(a[i], U("passes")); ParamSame(a[i], U("reason"));
    ParamSame(a[i], U("blocked_countries")); ParamSame(a[i], U("allowed_countries"));
    var pr := Get(m, U("params"));
    var p := if pr.None? then Some(JObj([])) else pr;
    UintSame(Get(p, U("max_balance"))); UintSame(Get(p, U("identity_balance"))); UintSame(Get(p, U("supply_limit")));
    var id := Get(m, U("id"));
    var kind := KindOf(Get(m, U("type")));
    var nxt: Module;
    var rs2 := rs;
    var ok := IsObj(m) && id.Some? && id.v.JStr? && |id.v.s| != 0 && |id.v.s| <= 64 && !HasId(ms, id.v.s) && kind >= 0 && IsObj(p);
    if ok {
      if kind == 0 {
        var mb := ToUint(Get(p, U("max_balance")));
        var ibv := Get(p, U("identity_balance"));
        var ib := if ibv.None? then NoInt else ToUint(ibv);
        if !(mb.NoInt? || (ibv.Some? && ib.NoInt?)) { nxt := Module(id.v.s, 0, mb.n, ib, 0, [], false, NoText); assert ModOk(nxt, a[i]); ModsFacts(a, i + 1, rs, ms + [nxt]); Tail(a, i, rs, ms, nxt); }
      } else if kind == 1 {
        var sl := ToUint(Get(p, U("supply_limit")));
        if sl.AnInt? { nxt := Module(id.v.s, 1, 0, NoInt, sl.n, [], false, NoText); assert ModOk(nxt, a[i]); ModsFacts(a, i + 1, rs, ms + [nxt]); Tail(a, i, rs, ms, nxt); }
      } else if kind == 2 || kind == 3 {
        var cl := CountryList(Get(p, if kind == 2 then U("blocked_countries") else U("allowed_countries")));
        nxt := Module(id.v.s, kind, 0, NoInt, 0, if cl.NoList? then [] else cl.l, false, NoText);
        rs2 := if cl.NoList? then Refuse(rs, U("MODULE_PARAMS_MALFORMED")) else rs;
        assert ModOk(nxt, a[i]);
        ModsFacts(a, i + 1, rs2, ms + [nxt]);
        var r := ModsOf(a, i, rs, ms);
        assert r == ModsOf(a, i + 1, rs2, ms + [nxt]);
        if r.rs == [] { EmptySub(rs2, r.rs); Tail(a, i, rs, ms, nxt); }
      } else {
        var ps := Get(p, U("passes"));
        if ps.Some? && ps.v.JBool? {
          var rr := Get(p, U("reason"));
          nxt := Module(id.v.s, 4, 0, NoInt, 0, [], ps.v.b, if rr.Some? && rr.v.JStr? then AText(if |rr.v.s| > 200 then rr.v.s[..200] else rr.v.s) else NoText);
          assert ModOk(nxt, a[i]);
          ModsFacts(a, i + 1, rs, ms + [nxt]); Tail(a, i, rs, ms, nxt);
        }
      }
    }
  }
}

// The step after module i, once the rest is known to be complete.
lemma Tail(a: seq<J>, i: nat, rs: seq<seq<int>>, ms: seq<Module>, nxt: Module)
  requires i < |a|
  requires var r := ModsOf(a, i + 1, rs, ms + [nxt]); r.rs == [] ==> |r.ms| == |ms| + 1 + |a| - (i + 1) && r.ms[..|ms| + 1] == ms + [nxt] && forall k :: i + 1 <= k < |a| ==> ModOk(r.ms[|ms| + 1 + k - (i + 1)], a[k])
  requires ModOk(nxt, a[i])
  ensures var r := ModsOf(a, i + 1, rs, ms + [nxt]); r.rs == [] ==> |r.ms| == |ms| + |a| - i && r.ms[..|ms|] == ms && forall k :: i <= k < |a| ==> ModOk(r.ms[|ms| + k - i], a[k])
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  var r := ModsOf(a, i + 1, rs, ms + [nxt]);
  if r.rs == [] {
    assert r.ms[..|ms|] == (ms + [nxt])[..|ms|];
    assert r.ms[|ms|] == nxt;
    forall k | i <= k < |a| ensures ModOk(r.ms[|ms| + k - i], a[k]) { if k > i { assert |ms| + k - i == |ms| + 1 + k - (i + 1); } }
  }
}

lemma DigitsSame(s: seq<int>)
  ensures SVal(s) == Digits(s)
  ensures (forall i :: 0 <= i < |s| ==> IsDec(s[i])) ==> Digits(s) >= 0
  decreases |s|
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if s != [] { assert forall i :: 0 <= i < |s| - 1 ==> s[..|s| - 1][i] == s[i]; DigitsSame(s[..|s| - 1]); }
}

lemma UintSame(v: Opt)
  ensures SUintV(v) == (if ToUint(v).AnInt? then ToUint(v).n else -1)
  ensures ToUint(v).AnInt? ==> ToUint(v).n >= 0
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if v.Some? && v.v.JStr? {
    var s := v.v.s;
    DigitsSame(s);
    assert U("0") == [48];
    if forall c :: c in s ==> 48 <= c <= 57 { forall i | 0 <= i < |s| ensures IsDec(s[i]) { assert s[i] in s; } }
    if forall i :: 0 <= i < |s| ==> IsDec(s[i]) { forall c | c in s ensures 48 <= c <= 57 { var i :| 0 <= i < |s| && s[i] == c; } }
  }
}

lemma AddrSame(v: Opt)
  ensures (NormAddr(v).AText? <==> SAddr(v) != []) && (NormAddr(v).AText? ==> NormAddr(v).t == SAddr(v))
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if v.Some? && v.v.JStr? && |v.v.s| == 42 {
    var s := v.v.s;
    var a := seq(42, i requires 0 <= i < 42 => Lower(s[i]));
    var b := seq(42, i requires 0 <= i < 42 => SLowC(s[i]));
    assert a == b;
    assert (a[0] == 48 && a[1] == 120) <==> a[..2] == [48, 120];
    if forall i :: 2 <= i < 42 ==> IsLowHex(a[i]) { forall c | c in a[2..] ensures 48 <= c <= 57 || 97 <= c <= 102 { var k :| 0 <= k < 40 && a[2..][k] == c; assert a[2..][k] == a[k + 2]; } }
    if forall c :: c in a[2..] ==> (48 <= c <= 57 || 97 <= c <= 102) { forall i | 2 <= i < 42 ensures IsLowHex(a[i]) { assert a[i] == a[2..][i - 2]; assert a[2..][i - 2] in a[2..]; } }
  }
}

lemma NumSame(n: int)
  ensures NumStr(n) == SNumI(n)
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if n >= 0 { IntSame(n); } else { IntSame(-n); }
}

lemma IntSame(n: nat) ensures IntStr(n) == SNum(n) decreases n { reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();  if n >= 10 { IntSame(n / 10); } }

lemma JoinSame(ns: seq<int>)
  ensures Join(ns) == SJoin(ns)
  decreases |ns|
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if |ns| == 1 { NumSame(ns[0]); }
  else if |ns| > 1 { JoinSame(ns[..|ns| - 1]); NumSame(ns[|ns| - 1]); assert U(",") == [44]; }
}

lemma AllFacts()
  ensures forall n: int {:trigger NumStr(n)} :: NumStr(n) == SNumI(n)
  ensures forall ns: seq<int> {:trigger Join(ns)} :: Join(ns) == SJoin(ns)
  ensures forall b: bool {:trigger BoolStr(b)} :: BoolStr(b) == SBool(b)
  ensures forall rs: seq<ModRep> {:trigger FirstFail(rs)} :: (FirstFail(rs) < 0 <==> forall i :: 0 <= i < |rs| ==> rs[i].passes) && (FirstFail(rs) >= 0 ==> !rs[FirstFail(rs)].passes && forall j :: 0 <= j < FirstFail(rs) ==> rs[j].passes)
  ensures forall gs: seq<Gate> {:trigger FirstGate(gs)} :: (FirstGate(gs) < 0 <==> forall i :: 0 <= i < |gs| ==> gs[i].passes) && (FirstGate(gs) >= 0 ==> !gs[FirstGate(gs)].passes && forall j :: 0 <= j < FirstGate(gs) ==> gs[j].passes)
  ensures forall ms: seq<Module>, p: Parsed, m: bool {:trigger Reports(ms, p, m)} :: |Reports(ms, p, m)| == |ms| && forall i :: 0 <= i < |ms| ==> Reports(ms, p, m)[i] == ModuleCheck(ms[i], p, m)
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  forall n: int ensures NumStr(n) == SNumI(n) { NumSame(n); }
  forall ns: seq<int> ensures Join(ns) == SJoin(ns) { JoinSame(ns); }
  assert U("true") == [116, 114, 117, 101] && U("false") == [102, 97, 108, 115, 101];
  forall rs: seq<ModRep> ensures (FirstFail(rs) < 0 <==> forall i :: 0 <= i < |rs| ==> rs[i].passes) && (FirstFail(rs) >= 0 ==> !rs[FirstFail(rs)].passes && forall j :: 0 <= j < FirstFail(rs) ==> rs[j].passes) { FFFacts(rs); }
  forall gs: seq<Gate> ensures (FirstGate(gs) < 0 <==> forall i :: 0 <= i < |gs| ==> gs[i].passes) && (FirstGate(gs) >= 0 ==> !gs[FirstGate(gs)].passes && forall j :: 0 <= j < FirstGate(gs) ==> gs[j].passes) { FGFacts(gs); }
  forall ms: seq<Module>, p: Parsed, m: bool ensures |Reports(ms, p, m)| == |ms| && forall i :: 0 <= i < |ms| ==> Reports(ms, p, m)[i] == ModuleCheck(ms[i], p, m) { RepFacts(ms, p, m); }
}

lemma FFFacts(rs: seq<ModRep>)
  ensures (FirstFail(rs) < 0 <==> forall i :: 0 <= i < |rs| ==> rs[i].passes) && (FirstFail(rs) >= 0 ==> !rs[FirstFail(rs)].passes && forall j :: 0 <= j < FirstFail(rs) ==> rs[j].passes)
  decreases |rs|
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if |rs| > 0 && rs[0].passes { FFFacts(rs[1..]); }
}

lemma FGFacts(gs: seq<Gate>)
  ensures (FirstGate(gs) < 0 <==> forall i :: 0 <= i < |gs| ==> gs[i].passes) && (FirstGate(gs) >= 0 ==> !gs[FirstGate(gs)].passes && forall j :: 0 <= j < FirstGate(gs) ==> gs[j].passes)
  decreases |gs|
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if |gs| > 0 && gs[0].passes { FGFacts(gs[1..]); }
}

lemma RepFacts(ms: seq<Module>, p: Parsed, m: bool)
  ensures |Reports(ms, p, m)| == |ms| && forall i :: 0 <= i < |ms| ==> Reports(ms, p, m)[i] == ModuleCheck(ms[i], p, m)
  decreases |ms|
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if |ms| > 0 { RepFacts(ms[1..], p, m); }
}

predicate RowOk(r: TopicRow, present: bool) {
  (r.satisfied <==> (present && r.issuer_count > 0 && r.valid)) && (r.valid ==> r.found) && r.issuer_count >= 0 && (!present ==> !r.found)
}

lemma ValidFound(cs: seq<Claim>) ensures AnyValid(cs) ==> |cs| > 0 { reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); }

lemma IdentRowsFacts(p: Parsed, present: bool, claims: seq<Claim>, i: nat, rows: seq<TopicRow>, failing: seq<int>)
  requires i <= |p.topics| && |rows| == i && failing == SFailing(rows)
  requires forall k :: 0 <= k < i ==> rows[k].topic == p.topics[k] && RowOk(rows[k], present)
  ensures var r := IdentRows(p, present, claims, i, rows, failing); |r.0| == |p.topics| && r.1 == SFailing(r.0) && forall k :: 0 <= k < |r.0| ==> r.0[k].topic == p.topics[k] && RowOk(r.0[k], present)
  decreases |p.topics| - i
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if i < |p.topics| {
    var topic := p.topics[i];
    var issuers := Trusted(p.trust, topic);
    var cs := if present then ClaimsFor(claims, topic, issuers) else [];
    ValidFound(cs);
    var ok := |issuers| > 0 && AnyValid(cs);
    var row := TopicRow(topic, |issuers|, |cs| > 0, AnyValid(cs), present && ok);
    var rows2 := rows + [row];
    assert rows2[..|rows|] == rows;
    assert SFailing(rows2) == (if ok then failing else failing + [topic]);
    IdentRowsFacts(p, present, claims, i + 1, rows2, if ok then failing else failing + [topic]);
  }
}

lemma RowTopics(rows: seq<TopicRow>, ts: seq<int>)
  requires |rows| == |ts| && forall k :: 0 <= k < |rows| ==> rows[k].topic == ts[k]
  ensures SRowTopics(rows) == ts
  decreases |rows|
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if rows != [] { RowTopics(rows[..|rows| - 1], ts[..|ts| - 1]); }
}

lemma IdentFacts(p: Parsed)
  ensures var id := IdentityCheck(p); |id.topics| == |p.topics| && (forall k :: 0 <= k < |id.topics| ==> id.topics[k].topic == p.topics[k] && RowOk(id.topics[k], id.present))
  ensures var id := IdentityCheck(p); id.verified <==> (id.present && forall k :: 0 <= k < |id.topics| ==> id.topics[k].satisfied)
  ensures var id := IdentityCheck(p); id.failing == (if id.present then SFailing(id.topics) else SRowTopics(id.topics))
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  var entry := EntryOf(p.reg, T(p.to));
  var present := entry.SomeE? && entry.x.present;
  var claims := if entry.SomeE? then entry.x.claims else [];
  IdentRowsFacts(p, present, claims, 0, [], []);
  var r := IdentRows(p, present, claims, 0, [], []);
  RowTopics(r.0, p.topics);
  if present {
    if |r.1| == 0 {
      forall k | 0 <= k < |r.0| ensures r.0[k].satisfied { FailingEmpty(r.0, k); }
    } else {
      var k := FailingNonEmpty(r.0);
      assert !r.0[k].satisfied;
    }
  }
}

lemma FailingEmpty(rows: seq<TopicRow>, k: int)
  requires 0 <= k < |rows| && SFailing(rows) == []
  ensures rows[k].issuer_count > 0 && rows[k].valid
  decreases |rows|
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  assert SFailing(rows) == SFailing(rows[..|rows| - 1]) + (if rows[|rows| - 1].issuer_count > 0 && rows[|rows| - 1].valid then [] else [rows[|rows| - 1].topic]);
  if k < |rows| - 1 { FailingEmpty(rows[..|rows| - 1], k); }
}

lemma FailingNonEmpty(rows: seq<TopicRow>) returns (k: int)
  requires SFailing(rows) != []
  ensures 0 <= k < |rows| && !(rows[k].issuer_count > 0 && rows[k].valid)
  decreases |rows|
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if rows[|rows| - 1].issuer_count > 0 && rows[|rows| - 1].valid { k := FailingNonEmpty(rows[..|rows| - 1]); } else { k := |rows| - 1; }
}

lemma AddrNonneg(ps: seq<(seq<int>, J)>, i: nat, isBool: bool, ks: seq<seq<int>>, bs: seq<bool>, ns: seq<int>)
  requires forall x :: x in ns ==> x >= 0
  ensures forall x :: x in AddrEntries(ps, i, isBool, ks, bs, ns).nums ==> x >= 0
  decreases |ps| - i
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if i < |ps| {
    UintSame(Some(ps[i].1));
    var a := AddrOfKey(ps[i].0);
    if a.AText? {
      if isBool { if ps[i].1.JBool? { AddrNonneg(ps, i + 1, isBool, ks + [a.t], bs + [ps[i].1.b], ns + [0]); } }
      else { var n := ToUint(Some(ps[i].1)); if n.AnInt? { AddrNonneg(ps, i + 1, isBool, ks + [a.t], bs + [false], ns + [n.n]); } }
    }
  }
}

lemma MapNonneg(m: AMap, a: seq<int>)
  requires forall x :: x in m.nums ==> x >= 0
  ensures MapNum(m, a) >= 0
  decreases |m.keys|
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if |m.keys| > 0 && |m.nums| == |m.keys| && m.keys[|m.keys| - 1] != a {
    var m2 := m.(keys := m.keys[..|m.keys| - 1], nums := m.nums[..|m.keys| - 1]);
    assert forall x :: x in m2.nums ==> x in m.nums;
    MapNonneg(m2, a);
  } else if |m.keys| > 0 && |m.nums| == |m.keys| { assert m.nums[|m.keys| - 1] in m.nums; }
}

lemma AMapNonneg(v: Opt, isBool: bool)
  ensures forall x :: x in AddrMap(v, isBool).nums ==> x >= 0
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  if v.Some? && v.v.JObj? && |v.v.o| <= 64 { AddrNonneg(v.v.o, 0, isBool, [], [], []); }
}

lemma StageAFacts(pp: Opt)
  ensures var a := StageA(pp); Distinct(a.rs)
  ensures var a := StageA(pp); !SParties(pp) ==> U("TRANSFER_PARTIES_MISSING") in a.rs
  ensures var a := StageA(pp); SParties(pp) && (SFrom(pp) == [] || STo(pp) == []) ==> U("ADDRESS_MALFORMED") in a.rs
  ensures var a := StageA(pp); SParties(pp) && SFrom(pp) != [] && STo(pp) == SZERO ==> U("RECEIVER_ZERO_ADDRESS") in a.rs
  ensures var a := StageA(pp); SParties(pp) && SAmtV(pp) < 0 ==> U("AMOUNT_MALFORMED") in a.rs
  ensures var a := StageA(pp); SParties(pp) && SAmtV(pp) == 0 ==> U("AMOUNT_ZERO") in a.rs
  ensures var a := StageA(pp); a.rs == [] ==> SParties(pp) && a.from == AText(SFrom(pp)) && a.to == AText(STo(pp)) && SFrom(pp) != [] && STo(pp) != [] && a.amt == AnInt(SAmtV(pp)) && SAmtV(pp) > 0
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  assert U("transfer") == [116, 114, 97, 110, 115, 102, 101, 114] && U("from") == [102, 114, 111, 109] && U("to") == [116, 111] && U("amount") == [97, 109, 111, 117, 110, 116];
  ZeroSame();
  var t := Top(pp, U("transfer"));
  InSame(pp, U("transfer")); InSame(t, U("from")); InSame(t, U("to")); InSame(t, U("amount"));
  AddrSame(Get(t, U("from"))); AddrSame(Get(t, U("to"))); UintSame(Get(t, U("amount")));
  var r0: seq<seq<int>> := [];
  RefuseFacts(r0, U("TRANSFER_PARTIES_MISSING")); RefuseFacts(r0, U("ADDRESS_MALFORMED")); RefuseFacts(r0, U("RECEIVER_ZERO_ADDRESS"));
  var a := StageA(pp);
  var tf := Get(t, U("from")); var tt := Get(t, U("to"));
  var missing := !IsObj(t) || tf.None? || tt.None?;
  var from := if missing then NoText else NormAddr(tf);
  var to := if missing then NoText else NormAddr(tt);
  var r1 := if missing then Refuse(r0, U("TRANSFER_PARTIES_MISSING"))
            else (if from.NoText? || to.NoText? then Refuse(r0, U("ADDRESS_MALFORMED")) else if to.t == ZERO then Refuse(r0, U("RECEIVER_ZERO_ADDRESS")) else r0);
  RefuseFacts(r1, U("AMOUNT_MALFORMED")); RefuseFacts(r1, U("AMOUNT_ZERO"));
  if a.rs == [] { EmptySub(r1, a.rs); }
}

lemma StageTFacts(pp: Opt, r2: seq<seq<int>>)
  ensures var tp := StageT(pp, r2); Sub(r2, tp.rs) && (Distinct(r2) ==> Distinct(tp.rs))
  ensures var tp := StageT(pp, r2); STop(pp, U("required_claim_topics")).None? ==> U("REQUIRED_CLAIM_TOPICS_MISSING") in tp.rs
  ensures var tp := StageT(pp, r2); tp.rs == [] ==> |tp.ts| == |STopics(pp)| && forall k :: 0 <= k < |tp.ts| ==> tp.ts[k] == SNumV(STopics(pp)[k])
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  InSame(pp, U("required_claim_topics"));
  var rtv := Top(pp, U("required_claim_topics"));
  RefuseFacts(r2, U("REQUIRED_CLAIM_TOPICS_MISSING"));
  var r3 := if rtv.None? then Refuse(r2, U("REQUIRED_CLAIM_TOPICS_MISSING")) else r2;
  RefuseFacts(r3, U("REQUIRED_TOPICS_MALFORMED"));
  var rawTopics := if rtv.None? then JArr([]) else rtv.v;
  if rawTopics.JArr? && |rawTopics.a| <= 16 { TopicsFacts(rawTopics.a, 0, r3, []); assert rawTopics.a[0..] == rawTopics.a; }
  var tp := StageT(pp, r2);
  if tp.rs == [] { EmptySub(r3, tp.rs); EmptySub(r2, r3); }
}

lemma StageRFacts(pp: Opt, tp: TopicsP)
  ensures var rg := StageR(pp, tp); Sub(tp.rs, rg.rs) && (Distinct(tp.rs) ==> Distinct(rg.rs))
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  RefuseFacts(tp.rs, U("IDENTITY_REGISTRY_MISSING")); RefuseFacts(tp.rs, U("IDENTITY_REGISTRY_MALFORMED"));
  var irv := Top(pp, U("identity_registry"));
  if irv.Some? && irv.v.JArr? && |irv.v.a| <= 64 { RegFacts(irv.v.a, 0, tp.rs, []); }
}

lemma StageIFacts(pp: Opt, rs: seq<seq<int>>)
  ensures var ti := StageI(pp, rs); Sub(rs, ti.1) && (Distinct(rs) ==> Distinct(ti.1))
  ensures var ti := StageI(pp, rs); STop(pp, U("trusted_issuers")).None? ==> U("TRUSTED_ISSUERS_MISSING") in ti.1
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  InSame(pp, U("trusted_issuers"));
  RefuseFacts(rs, U("TRUSTED_ISSUERS_MISSING"));
  var tiv := Top(pp, U("trusted_issuers"));
  var r4 := if tiv.None? then Refuse(rs, U("TRUSTED_ISSUERS_MISSING")) else rs;
  RefuseFacts(r4, U("TRUSTED_ISSUERS_MALFORMED"));
}

lemma StageKFacts(pp: Opt, r5: seq<seq<int>>)
  ensures var k := StageK(pp, r5); Sub(r5, k.rs) && (Distinct(r5) ==> Distinct(k.rs))
  ensures var k := StageK(pp, r5); (forall x :: x in k.bl.nums ==> x >= 0) && (forall x :: x in k.ft.nums ==> x >= 0) && (k.supply.AnInt? ==> k.supply.n >= 0)
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  var tsv := Top(pp, U("token_state"));
  var ts := if tsv.None? then Some(JObj([])) else tsv;
  var pv := Get(ts, U("paused"));
  RefuseFacts(r5, U("TOKEN_STATE_MALFORMED"));
  var r6 := if IsObj(ts) && pv.Some? && !pv.v.JBool? then Refuse(r5, U("TOKEN_STATE_MALFORMED")) else r5;
  var fz := if IsObj(ts) then AddrMap(Get(ts, U("frozen")), true) else AMap(true, false, [], [], []);
  var r7 := Refuse6(r6, MapFail(U("FROZEN"), fz));
  var ft := if IsObj(ts) then AddrMap(Get(ts, U("frozen_tokens")), false) else AMap(true, false, [], [], []);
  var r8 := Refuse6(r7, MapFail(U("FROZEN_TOKENS"), ft));
  var bl := if IsObj(ts) then AddrMap(Get(ts, U("balances")), false) else AMap(true, false, [], [], []);
  var r9 := Refuse6(r8, MapFail(U("BALANCES"), bl));
  Refuse6Facts(r6, MapFail(U("FROZEN"), fz)); Refuse6Facts(r7, MapFail(U("FROZEN_TOKENS"), ft)); Refuse6Facts(r8, MapFail(U("BALANCES"), bl));
  RefuseFacts(r9, U("TOTAL_SUPPLY_MALFORMED"));
  if IsObj(ts) { AMapNonneg(Get(ts, U("balances")), false); AMapNonneg(Get(ts, U("frozen_tokens")), false); }
  UintSame(Get(ts, U("total_supply")));
}

lemma StageMFacts(pp: Opt, r10: seq<seq<int>>)
  ensures var md := StageM(pp, r10); Sub(r10, md.rs) && (Distinct(r10) ==> Distinct(md.rs))
  ensures var md := StageM(pp, r10); STop(pp, U("compliance_modules")).None? ==> U("COMPLIANCE_MODULES_MISSING") in md.rs
  ensures var md := StageM(pp, r10); md.rs == [] ==> |md.ms| == |SMods(pp)| && forall k :: 0 <= k < |md.ms| ==> ModOk(md.ms[k], SMods(pp)[k])
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  InSame(pp, U("compliance_modules"));
  var cmv := Top(pp, U("compliance_modules"));
  RefuseFacts(r10, U("COMPLIANCE_MODULES_MISSING"));
  var r11 := if cmv.None? then Refuse(r10, U("COMPLIANCE_MODULES_MISSING")) else r10;
  RefuseFacts(r11, U("COMPLIANCE_MODULES_MALFORMED"));
  var rawMods := if cmv.None? then JArr([]) else cmv.v;
  if rawMods.JArr? && |rawMods.a| <= 16 { ModsFacts(rawMods.a, 0, r11, []); assert rawMods.a[0..] == rawMods.a; }
  var md := StageM(pp, r10);
  if md.rs == [] { EmptySub(r11, md.rs); EmptySub(r10, r11); }
}

lemma StageZFacts(pp: Opt, isZero: bool, k: SK, md: ModsP)
  ensures var z := StageZ(pp, isZero, k, md); Sub(md.rs, z.0) && (Distinct(md.rs) ==> Distinct(z.0))
  ensures var z := StageZ(pp, isZero, k, md); z.0 == [] ==> (z.1.SomeE? <==> STop(pp, U("fund_covenant")).Some?)
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  InSame(pp, U("fund_covenant"));
  RefuseFacts(md.rs, U("TOKEN_STATE_MISSING")); RefuseFacts(md.rs, U("TOKEN_STATE_MALFORMED"));
  var r12 := if isZero && !HasSupply(md.ms) then (if k.missing then Refuse(md.rs, U("TOKEN_STATE_MISSING")) else md.rs)
             else if !IsObj(k.ts) then Refuse(md.rs, U("TOKEN_STATE_MALFORMED")) else md.rs;
  var cv := ParseCov(Top(pp, U("fund_covenant")));
  Refuse6Facts(r12, cv.0);
  var r13 := Refuse6(r12, cv.0);
  RefuseFacts(r13, U("TOTAL_SUPPLY_MISSING"));
  var fcv := Top(pp, U("fund_covenant"));
  if fcv.Some? && !fcv.v.JObj? { assert |cv.0| > 0; }
}

lemma SubTrans(a: seq<seq<int>>, b: seq<seq<int>>, c: seq<seq<int>>) requires Sub(a, b) && Sub(b, c) ensures Sub(a, c) { reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); }

lemma ParseFacts(pp: Opt)
  ensures var P := ParseInputs(pp); Distinct(P.rs)
  ensures var P := ParseInputs(pp); !SParties(pp) ==> U("TRANSFER_PARTIES_MISSING") in P.rs
  ensures var P := ParseInputs(pp); SParties(pp) && (SFrom(pp) == [] || STo(pp) == []) ==> U("ADDRESS_MALFORMED") in P.rs
  ensures var P := ParseInputs(pp); SParties(pp) && SFrom(pp) != [] && STo(pp) == SZERO ==> U("RECEIVER_ZERO_ADDRESS") in P.rs
  ensures var P := ParseInputs(pp); SParties(pp) && SAmtV(pp) < 0 ==> U("AMOUNT_MALFORMED") in P.rs
  ensures var P := ParseInputs(pp); SParties(pp) && SAmtV(pp) == 0 ==> U("AMOUNT_ZERO") in P.rs
  ensures var P := ParseInputs(pp); STop(pp, U("required_claim_topics")).None? ==> U("REQUIRED_CLAIM_TOPICS_MISSING") in P.rs
  ensures var P := ParseInputs(pp); STop(pp, U("trusted_issuers")).None? ==> U("TRUSTED_ISSUERS_MISSING") in P.rs
  ensures var P := ParseInputs(pp); STop(pp, U("compliance_modules")).None? ==> U("COMPLIANCE_MODULES_MISSING") in P.rs
  ensures var P := ParseInputs(pp); P.rs == [] ==> SParties(pp) && P.from == AText(SFrom(pp)) && P.to == AText(STo(pp)) && SFrom(pp) != [] && STo(pp) != [] && P.amount == SAmtV(pp) && P.amount > 0
  ensures var P := ParseInputs(pp); P.rs == [] ==> |P.topics| == |STopics(pp)| && forall k :: 0 <= k < |P.topics| ==> P.topics[k] == SNumV(STopics(pp)[k])
  ensures var P := ParseInputs(pp); P.rs == [] ==> |P.mods| == |SMods(pp)| && forall k :: 0 <= k < |P.mods| ==> ModOk(P.mods[k], SMods(pp)[k])
  ensures var P := ParseInputs(pp); P.rs == [] ==> (P.cov.SomeE? <==> STop(pp, U("fund_covenant")).Some?)
  ensures var P := ParseInputs(pp); (forall x :: x in P.balances.nums ==> x >= 0) && (forall x :: x in P.frozen_tokens.nums ==> x >= 0) && (P.total_supply.AnInt? ==> P.total_supply.n >= 0)
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  var a := StageA(pp);
  var tp := StageT(pp, a.rs);
  var rg := StageR(pp, tp);
  var ti := StageI(pp, rg.rs);
  var k := StageK(pp, ti.1);
  var md := StageM(pp, k.rs);
  var z := StageZ(pp, a.from == AText(ZERO), k, md);
  StageAFacts(pp); StageTFacts(pp, a.rs); StageRFacts(pp, tp); StageIFacts(pp, rg.rs); StageKFacts(pp, ti.1); StageMFacts(pp, k.rs); StageZFacts(pp, a.from == AText(ZERO), k, md);
  SubTrans(a.rs, tp.rs, rg.rs); SubTrans(a.rs, rg.rs, ti.1); SubTrans(a.rs, ti.1, k.rs); SubTrans(a.rs, k.rs, md.rs); SubTrans(a.rs, md.rs, z.0);
  SubTrans(tp.rs, rg.rs, ti.1); SubTrans(tp.rs, ti.1, k.rs); SubTrans(tp.rs, k.rs, md.rs); SubTrans(tp.rs, md.rs, z.0);
  SubTrans(ti.1, k.rs, md.rs); SubTrans(ti.1, md.rs, z.0); SubTrans(k.rs, md.rs, z.0);
  if z.0 == [] { EmptySub(md.rs, z.0); EmptySub(k.rs, md.rs); EmptySub(ti.1, k.rs); EmptySub(rg.rs, ti.1); EmptySub(tp.rs, rg.rs); EmptySub(a.rs, tp.rs); }
}
lemma ZeroSame()
  ensures SZERO == ZERO
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
}

lemma Extra(pp: Opt)
  ensures SZERO == ZERO
  ensures STop(pp, U("chain_id")) == Top(pp, U("chain_id")) && STop(pp, U("network_label")) == Top(pp, U("network_label")) && STop(pp, U("fund_covenant")) == Top(pp, U("fund_covenant"))
  ensures var P := ParseInputs(pp); var isMint := T(P.from) == ZERO; P.rs == [] ==> |P.mods| == |SMods(pp)| && |Reports(P.mods, P, isMint)| == |P.mods| && forall i :: 0 <= i < |P.mods| ==> ModOk(P.mods[i], SMods(pp)[i]) && Reports(P.mods, P, isMint)[i] == ModuleCheck(P.mods[i], P, isMint)
  ensures var P := ParseInputs(pp); var isMint := T(P.from) == ZERO; |Reports(P.mods, P, isMint)| == |P.mods|
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  ZeroSame();
  InSame(pp, U("chain_id")); InSame(pp, U("network_label")); InSame(pp, U("fund_covenant"));
  ParseFacts(pp);
  var P := ParseInputs(pp);
  RepFacts(P.mods, P, T(P.from) == ZERO);
}

lemma ModRepFacts(m: Module, j: J, P: Parsed, isMint: bool)
  requires ModOk(m, j)
  ensures var r := ModuleCheck(m, P, isMint); r.id == SStr(SIn(Some(j), U("id"))) && r.mtype == SStr(SIn(Some(j), U("type")))
  ensures var r := ModuleCheck(m, P, isMint); r.mtype == U("max_balance") ==> r.limit == SUintV(SParam(j, U("max_balance")))
  ensures var r := ModuleCheck(m, P, isMint); r.mtype == U("supply_limit") ==> r.limit == SUintV(SParam(j, U("supply_limit")))
  ensures var r := ModuleCheck(m, P, isMint); r.mtype == U("pass_through") ==> SParam(j, U("passes")) == Some(JBool(r.passes)) && r.detail == SReason(j)
  ensures var r := ModuleCheck(m, P, isMint); P.amount >= 0 && (P.total_supply.AnInt? ==> P.total_supply.n >= 0) && (forall x :: x in P.balances.nums ==> x >= 0) ==>
    (r.mtype == U("max_balance") ==> r.passes == (P.amount <= r.limit && r.after <= r.limit) && r.after >= P.amount && r.detail == U("identity_balance_after ") + SNumI(r.after) + (if r.passes then U(" <= ") else U(" > ")) + U("max_balance ") + SNumI(r.limit))
    && (r.mtype == U("supply_limit") ==> (!isMint ==> r.passes && r.detail == U("not a mint; supply limit applies to mints only")) && (isMint ==> r.passes == (r.after <= r.limit) && r.after >= P.amount && r.detail == U("supply_after_mint ") + SNumI(r.after) + (if r.passes then U(" <= ") else U(" > ")) + U("supply_limit ") + SNumI(r.limit)))
    && (r.mtype == U("country_restriction") ==> r.detail == U("receiver_country ") + SNumI(r.country) + (if r.passes then U(" not in") else U(" in")) + U(" blocked_countries"))
    && (r.mtype == U("country_whitelist") ==> r.detail == U("receiver_country ") + SNumI(r.country) + (if r.passes then U(" in") else U(" not in")) + U(" allowed_countries"))
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  AllFacts();
  if forall x :: x in P.balances.nums ==> x >= 0 { MapNonneg(P.balances, T(P.to)); }
  assert U("max_balance") != U("supply_limit") by { assert U("max_balance")[0] != U("supply_limit")[0]; }
  assert U("max_balance") != U("pass_through") by { assert U("max_balance")[0] != U("pass_through")[0]; }
  assert U("supply_limit") != U("pass_through") by { assert U("supply_limit")[0] != U("pass_through")[0]; }
  assert U("max_balance") != U("country_restriction") && U("max_balance") != U("country_whitelist") by { assert U("max_balance")[0] != U("country_restriction")[0]; assert U("max_balance")[0] != U("country_whitelist")[0]; }
  assert U("supply_limit") != U("country_restriction") && U("supply_limit") != U("country_whitelist") by { assert U("supply_limit")[0] != U("country_restriction")[0]; assert U("supply_limit")[0] != U("country_whitelist")[0]; }
  assert U("pass_through") != U("country_restriction") && U("pass_through") != U("country_whitelist") by { assert U("pass_through")[0] != U("country_restriction")[0]; assert U("pass_through")[0] != U("country_whitelist")[0]; }
}

lemma ReportsSpec(pp: Opt)
  ensures var P := ParseInputs(pp); var isMint := T(P.from) == ZERO; var rep := Reports(P.mods, P, isMint); P.rs == [] ==> (|rep| == |SMods(pp)| && forall i :: 0 <= i < |rep| ==> (rep[i].id == SStr(SIn(Some(SMods(pp)[i]), U("id"))) && rep[i].mtype == SStr(SIn(Some(SMods(pp)[i]), U("type")))
    && (rep[i].mtype == U("max_balance") ==> rep[i].limit == SUintV(SParam(SMods(pp)[i], U("max_balance"))))
    && (rep[i].mtype == U("supply_limit") ==> rep[i].limit == SUintV(SParam(SMods(pp)[i], U("supply_limit"))))
    && (rep[i].mtype == U("pass_through") ==> SParam(SMods(pp)[i], U("passes")) == Some(JBool(rep[i].passes)) && rep[i].detail == SReason(SMods(pp)[i]))))
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  ParseFacts(pp); Extra(pp);
  var P := ParseInputs(pp); var isMint := T(P.from) == ZERO;
  if P.rs == [] {
    forall i | 0 <= i < |P.mods| ensures (var r := Reports(P.mods, P, isMint)[i]; r.id == SStr(SIn(Some(SMods(pp)[i]), U("id"))) && r.mtype == SStr(SIn(Some(SMods(pp)[i]), U("type"))) && (r.mtype == U("max_balance") ==> r.limit == SUintV(SParam(SMods(pp)[i], U("max_balance")))) && (r.mtype == U("supply_limit") ==> r.limit == SUintV(SParam(SMods(pp)[i], U("supply_limit")))) && (r.mtype == U("pass_through") ==> SParam(SMods(pp)[i], U("passes")) == Some(JBool(r.passes)) && r.detail == SReason(SMods(pp)[i]))) {
      ModRepFacts(P.mods[i], SMods(pp)[i], P, isMint);
    }
  }
}

lemma RepProps(pp: Opt)
  ensures var P := ParseInputs(pp); var isMint := T(P.from) == ZERO; var rep := Reports(P.mods, P, isMint); P.rs == [] ==> forall i :: 0 <= i < |rep| ==>
    (rep[i].mtype == U("max_balance") ==> rep[i].passes == (P.amount <= rep[i].limit && rep[i].after <= rep[i].limit) && rep[i].after >= P.amount && rep[i].detail == U("identity_balance_after ") + SNumI(rep[i].after) + (if rep[i].passes then U(" <= ") else U(" > ")) + U("max_balance ") + SNumI(rep[i].limit))
    && (rep[i].mtype == U("supply_limit") ==> (!isMint ==> rep[i].passes && rep[i].detail == U("not a mint; supply limit applies to mints only")) && (isMint ==> rep[i].passes == (rep[i].after <= rep[i].limit) && rep[i].after >= P.amount && rep[i].detail == U("supply_after_mint ") + SNumI(rep[i].after) + (if rep[i].passes then U(" <= ") else U(" > ")) + U("supply_limit ") + SNumI(rep[i].limit)))
    && (rep[i].mtype == U("country_restriction") ==> rep[i].detail == U("receiver_country ") + SNumI(rep[i].country) + (if rep[i].passes then U(" not in") else U(" in")) + U(" blocked_countries"))
    && (rep[i].mtype == U("country_whitelist") ==> rep[i].detail == U("receiver_country ") + SNumI(rep[i].country) + (if rep[i].passes then U(" in") else U(" not in")) + U(" allowed_countries"))
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  ParseFacts(pp); Extra(pp);
  var P := ParseInputs(pp); var isMint := T(P.from) == ZERO;
  if P.rs == [] {
    var rep := Reports(P.mods, P, isMint);
    forall i | 0 <= i < |rep| ensures
      (rep[i].mtype == U("max_balance") ==> rep[i].passes == (P.amount <= rep[i].limit && rep[i].after <= rep[i].limit) && rep[i].after >= P.amount && rep[i].detail == U("identity_balance_after ") + SNumI(rep[i].after) + (if rep[i].passes then U(" <= ") else U(" > ")) + U("max_balance ") + SNumI(rep[i].limit))
      && (rep[i].mtype == U("supply_limit") ==> (!isMint ==> rep[i].passes && rep[i].detail == U("not a mint; supply limit applies to mints only")) && (isMint ==> rep[i].passes == (rep[i].after <= rep[i].limit) && rep[i].after >= P.amount && rep[i].detail == U("supply_after_mint ") + SNumI(rep[i].after) + (if rep[i].passes then U(" <= ") else U(" > ")) + U("supply_limit ") + SNumI(rep[i].limit)))
      && (rep[i].mtype == U("country_restriction") ==> rep[i].detail == U("receiver_country ") + SNumI(rep[i].country) + (if rep[i].passes then U(" not in") else U(" in")) + U(" blocked_countries"))
      && (rep[i].mtype == U("country_whitelist") ==> rep[i].detail == U("receiver_country ") + SNumI(rep[i].country) + (if rep[i].passes then U(" in") else U(" not in")) + U(" allowed_countries")) {
      ModRepFacts(P.mods[i], SMods(pp)[i], P, isMint);
    }
  }
}

lemma CovFacts(pp: Opt)
  ensures var P := ParseInputs(pp); P.rs == [] ==> (P.cov.SomeE? <==> STop(pp, U("fund_covenant")).Some?)
  ensures Compute(pp).refused <==> |ParseInputs(pp).rs| > 0
  ensures Compute(pp).cov_declared <==> (!Compute(pp).refused && ParseInputs(pp).cov.SomeE?)
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  ParseFacts(pp);
  reveal Compute();
}

// Witness: an amount given as the text 100 reads as 100, and 01 is refused.
lemma WitnessUint()
  ensures ToUint(Some(JStr(U("100")))) == AnInt(100) && ToUint(Some(JStr(U("01")))) == NoInt
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  assert U("100") == [49, 48, 48];
  assert U("01")[0] == 48;
  assert Digits([49, 48, 48]) == 100 by { assert [49, 48, 48][..2] == [49, 48]; assert [49, 48][..1] == [49]; assert [49][..0] == []; }
  assert U("01") != U("0") by { assert |U("01")| == 2; }
}

// Witness: a balance of 150 in a max-balance module of 1000 with 900 incoming is denied.
lemma WitnessMaxBalance()
  ensures var p := Parsed([], AText(U("0x1111111111111111111111111111111111111111")), AText(U("0x2222222222222222222222222222222222222222")), 900, [], [], TrustP(true, [], [], false), false, AMap(true, false, [], [], []), AMap(true, false, [], [], []), AMap(true, false, [], [], []), NoInt, [], NoneE);
    var r := ModuleCheck(Module(U("m"), 0, 1000, AnInt(150), 0, [], false, NoText), p, false);
    !r.passes && r.after == 1050
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
}

// Witness: a mint of 10 against a supply of 995 and a limit of 1000 fails the supply limit.
lemma WitnessSupply()
  ensures var p := Parsed([], AText(ZERO), AText(U("0x2222222222222222222222222222222222222222")), 10, [], [], TrustP(true, [], [], false), false, AMap(true, false, [], [], []), AMap(true, false, [], [], []), AMap(true, false, [], [], []), AnInt(995), [], NoneE);
    var r := ModuleCheck(Module(U("s"), 1, 0, NoInt, 1000, [], false, NoText), p, true);
    !r.passes && r.after == 1005
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
}

lemma LeadR(rs: seq<ModRep>) ensures FirstFail(rs) == (if SLead(rs) < |rs| then SLead(rs) else -1) decreases |rs| { reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();  if rs != [] && rs[0].passes { LeadR(rs[1..]); } }
lemma LeadG(gs: seq<Gate>) ensures FirstGate(gs) == (if SLeadG(gs) < |gs| then SLeadG(gs) else -1) decreases |gs| { reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG();  if gs != [] && gs[0].passes { LeadG(gs[1..]); } }

lemma LeadFacts(pp: Opt)
  ensures var o := Compute(pp); var P := ParseInputs(pp); !o.refused ==> o.report == Reports(P.mods, P, T(P.from) == ZERO) && FirstFail(o.report) == (if SLead(o.report) < |o.report| then SLead(o.report) else -1) && FirstGate(o.gates) == (if SLeadG(o.gates) < |o.gates| then SLeadG(o.gates) else -1)
{ reveal SFind(), SIn(), STop(), SArrOf(), SStr(), SLowC(), SAddr(), SVal(), SUintV(), SNumV(), SNum(), SNumI(), SJoin(), SBool(), SCut(), SXfer(), SParties(), SFrom(), STo(), SAmtV(), SMods(), STopics(), SParam(), SRowTopics(), SFailing(), STx(), SReason(), SLead(), SLeadG(); 
  reveal Compute();
  var o := Compute(pp);
  LeadR(o.report); LeadG(o.gates);
}
