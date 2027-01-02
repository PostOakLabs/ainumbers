// CDD beneficial-ownership twin. Limit first: TwinCompute checks
// Covered(pp) itself and returns the separate Outside result exactly
// when Covered(pp) is false. Covered means ownership_tiers is missing
// or an array of at most 100 objects with string entity_id and
// parent_id and a finite ownership_pct number of absolute value at
// most 10000, natural_persons is missing or an array of at most 100
// strings, target_entity_id is missing, null or a string, and every
// identifier is plain ASCII, at most 64 characters, not an
// Object.prototype name such as "__proto__" or "constructor", and not
// a canonical array-index string such as "2" or "10". The kernel
// itself refuses none of that: entity_id "constructor" throws inside
// its plain-object ownership map, a natural person "__proto__" at 50%
// silently reports no owners, array-index identifiers reorder the
// result lists numerically, a missing ownership_pct silently reports
// no owners, the string "25" is coerced, and Infinity reports a
// beneficial owner at Infinity percent. Those inputs are outside the
// covered domain and return Outside rather than a proved kernel
// result. Within the covered domain every output field is in the
// proof, including each beneficial-owner and below-threshold entry.
//
// Rounding: exact arithmetic would differ from the tool, so the
// driver supplies the computer's rounding as a function fl, taken as
// given and not proved, and the model applies fl at every arithmetic
// step in the tool's order: to the parsed ownership_pct, to
// ownership_pct / 100, to each upstream product, to each running-sum
// addition, to frac * 10000 before the tool's rounding to two
// decimals, and to that rounded integer divided by 100. The
// two-decimal rounding itself is floor(x + 0.5) over the reals.
//
// Faults modelled as-is: the 25% test runs after rounding to two
// decimals, so 24.996% is reported as a beneficial owner at 25%; a
// positive stake rounding to 0.00 and any negative stake vanish from
// both lists; ownership above 100%, duplicate tiers summing, and
// undeclared parents silently dropping are not refused; a declared
// natural person who is also an entity is counted only directly, so
// their upstream owners are ignored on that branch; cycles are cut by
// returning an empty stake for the repeated entity and a memoised
// result computed under one path is reused under another, which can
// undercount; the direct flag is set by any direct tier naming the
// person, even at 0%, and below-threshold entries have no direct
// field; an unknown target evaluates one entity and reports no
// owners, an empty-string target evaluates every entity, and an
// empty graph reports a clean no-beneficial-owner result. A null or
// undefined top level throws, and that throw is modelled.

datatype Pair = Pair(k: string, v: Val)
datatype Val = Missing | Null | Bool(b: bool) | Num(t: string) | Str(s: string)
             | Big(t: string) | Sym(t: string) | Fn(t: string)
             | Arr(items: seq<Val>) | Obj(fs: seq<Pair>)
datatype PpIn = PpIn(top: Val, tiers: Val, persons: Val, target: Val)
datatype OptStr = NoStr | SomeStr(s: string)
datatype OptReal = NoReal | SomeReal(r: real)
datatype OptEntries = NoEntries | SomeEntries(e: seq<(string, real)>)
datatype Parsed = PBad | PVal(r: real)
datatype Scan = Scan(val: int, rest: string, count: nat)
datatype Tier = Tier(entity: string, parent: string, pct: real)
datatype Entry = Entry(entity_id: string, natural_person_id: string,
                       indirect_ownership_pct: real, direct: bool)
datatype BelowEntry = BelowEntry(entity_id: string,
                                 natural_person_id: string,
                                 indirect_ownership_pct: real)
datatype OwnRes = OwnRes(res: seq<(string, real)>,
                         memo: seq<(string, seq<(string, real)>)>)
datatype ClassRes = ClassRes(bo: seq<Entry>, below: seq<BelowEntry>)
datatype Texts = Texts(methodology: string, regime_note: string,
                       table_version: string, table_source: string,
                       regulatory_basis: string, pii_note: string,
                       not_legal_advice: string)
datatype Out = Out(outside: bool, error: OptStr,
                   is_beneficial_owner: bool, threshold_pct: real,
                   beneficial_owner_count: int,
                   beneficial_owners: seq<Entry>,
                   below_threshold_count: int,
                   below_threshold: seq<BelowEntry>,
                   entities_evaluated: int, methodology: string,
                   regime_note: string, table_version: string,
                   table_source: string, regulatory_basis: string,
                   pii_note: string, not_legal_advice: string)

// ---- Shared elementary helpers (pinned by concrete lemmas below) ----

function {:opaque} Lookup(pairs: seq<Pair>, key: string): Val
  decreases |pairs|
{ if |pairs| == 0 then Missing
  else if pairs[0].k == key then pairs[0].v
  else Lookup(pairs[1..], key) }
function {:opaque} FieldOf(v: Val, key: string): Val
{ if v.Obj? then Lookup(v.fs, key) else Missing }
function IsDigit(c: char): bool { '0' <= c && c <= '9' }
function DigitVal(c: char): int { (c as int) - ('0' as int) }
function Pow10Int(n: nat): int
  ensures Pow10Int(n) > 0
  decreases n
{ if n == 0 then 1 else 10 * Pow10Int(n - 1) }
function Pow10Real(n: nat): real
  ensures Pow10Real(n) > 0.0
  decreases n
{ if n == 0 then 1.0 else 10.0 * Pow10Real(n - 1) }
function ScanDigits(s: string): Scan
  decreases |s|
{ if s != "" && IsDigit(s[0]) then
    var rest := ScanDigits(s[1..]);
    Scan(rest.val + DigitVal(s[0]) * Pow10Int(rest.count), rest.rest,
         rest.count + 1)
  else Scan(0, s, 0) }
function FinishDecimal(neg: bool, mantissa: int, fracCount: nat,
                                 exp: int): Parsed
{ var scale := exp - (fracCount as int);
  var mag := if scale >= 0 then (mantissa as real) * Pow10Real(scale as nat)
             else (mantissa as real) / Pow10Real((-scale) as nat);
  PVal(if neg then -mag else mag) }
function ParseExp(neg: bool, mantissa: int, fracCount: nat,
                            rest: string): Parsed
{ if rest == "" then FinishDecimal(neg, mantissa, fracCount, 0)
  else if rest[0] == 'e' || rest[0] == 'E' then
    var body := rest[1..];
    var eneg := body != "" && body[0] == '-';
    var digits := if body != "" && (body[0] == '-' || body[0] == '+')
                  then body[1..] else body;
    var scan := ScanDigits(digits);
    if scan.count == 0 || scan.rest != "" || scan.val > 400 then PBad
    else FinishDecimal(neg, mantissa, fracCount,
                       if eneg then -scan.val else scan.val)
  else PBad }
function ParseFrac(neg: bool, intVal: int, rest: string): Parsed
{ if rest != "" && rest[0] == '.' then
    var scan := ScanDigits(rest[1..]);
    if scan.count == 0 then PBad
    else ParseExp(neg, intVal * Pow10Int(scan.count) + scan.val,
                  scan.count, scan.rest)
  else ParseExp(neg, intVal, 0, rest) }
function ParseDecimalText(t: string): Parsed
{ if t == "" then PBad
  else
    var neg := t[0] == '-';
    var body := if neg then t[1..] else t;
    var scan := ScanDigits(body);
    if scan.count == 0 then PBad
    else ParseFrac(neg, scan.val, scan.rest) }
function AsciiStr(s: string): bool
  decreases |s|
{ s == "" || ((s[0] as int) <= 127 && AsciiStr(s[1..])) }
function AllDigits(s: string): bool
  decreases |s|
{ s == "" || (IsDigit(s[0]) && AllDigits(s[1..])) }
function {:opaque} ReservedId(s: string): bool
{ s == "__proto__" || s == "constructor" || s == "toString" ||
  s == "valueOf" || s == "hasOwnProperty" || s == "isPrototypeOf" ||
  s == "propertyIsEnumerable" || s == "toLocaleString" ||
  s == "__defineGetter__" || s == "__defineSetter__" ||
  s == "__lookupGetter__" || s == "__lookupSetter__" }
function IsArrayIndexId(s: string): bool
{ s != "" && |s| <= 10 && AllDigits(s) &&
  (|s| == 1 || s[0] != '0') && ScanDigits(s).val <= 4294967294 }
function {:opaque} IdOk(s: string): bool
{ AsciiStr(s) && |s| <= 64 && !ReservedId(s) && !IsArrayIndexId(s) }
function ContainsStr(xs: seq<string>, s: string): bool
  decreases |xs|
{ |xs| > 0 && (xs[0] == s || ContainsStr(xs[1..], s)) }
function {:opaque} TierOk(v: Val): bool
{ v.Obj? &&
  (var e := FieldOf(v, "entity_id");
   var p := FieldOf(v, "parent_id");
   var n := FieldOf(v, "ownership_pct");
   e.Str? && IdOk(e.s) && p.Str? && IdOk(p.s) &&
   n.Num? && |n.t| <= 32 &&
   (var parsed := ParseDecimalText(n.t);
    parsed.PVal? && -10000.0 <= parsed.r && parsed.r <= 10000.0)) }
function {:opaque} TiersOk(items: seq<Val>): bool
  decreases |items|
{ |items| == 0 || (TierOk(items[0]) && TiersOk(items[1..])) }
function {:opaque} PersonsOk(items: seq<Val>): bool
  decreases |items|
{ |items| == 0 ||
  (items[0].Str? && IdOk(items[0].s) && PersonsOk(items[1..])) }
function {:opaque} Covered(pp: PpIn): bool
{ (pp.tiers.Missing? ||
   (pp.tiers.Arr? && |pp.tiers.items| <= 100 && TiersOk(pp.tiers.items))) &&
  (pp.persons.Missing? ||
   (pp.persons.Arr? && |pp.persons.items| <= 100 &&
    PersonsOk(pp.persons.items))) &&
  (pp.target.Missing? || pp.target.Null? ||
   (pp.target.Str? && IdOk(pp.target.s))) }
function ExtractTier(v: Val): Tier
{ var e := FieldOf(v, "entity_id");
  var p := FieldOf(v, "parent_id");
  var n := FieldOf(v, "ownership_pct");
  var parsed := if n.Num? then ParseDecimalText(n.t) else PBad;
  Tier(if e.Str? then e.s else "", if p.Str? then p.s else "",
       if parsed.PVal? then parsed.r else 0.0) }
function ExtractTiers(items: seq<Val>): seq<Tier>
  decreases |items|
{ if |items| == 0 then []
  else [ExtractTier(items[0])] + ExtractTiers(items[1..]) }
function TiersOf(pp: PpIn): seq<Tier>
{ if pp.tiers.Arr? then ExtractTiers(pp.tiers.items) else [] }
function ExtractPersons(items: seq<Val>): seq<string>
  decreases |items|
{ if |items| == 0 then []
  else [if items[0].Str? then items[0].s else ""] +
       ExtractPersons(items[1..]) }
function PersonsOf(pp: PpIn): seq<string>
{ if pp.persons.Arr? then ExtractPersons(pp.persons.items) else [] }
function TargetOf(pp: PpIn): OptStr
{ if pp.target.Str? then SomeStr(pp.target.s) else NoStr }
function ParentsOf(tiers: seq<Tier>, entity: string): seq<Tier>
  decreases |tiers|
{ if |tiers| == 0 then []
  else (if tiers[0].entity == entity then [tiers[0]] else []) +
       ParentsOf(tiers[1..], entity) }
function DistinctFrom(tiers: seq<Tier>, i: nat,
                                seen: seq<string>): seq<string>
  decreases |tiers| - i
{ if i >= |tiers| then []
  else if ContainsStr(seen, tiers[i].entity) then
    DistinctFrom(tiers, i + 1, seen)
  else [tiers[i].entity] +
       DistinctFrom(tiers, i + 1, seen + [tiers[i].entity]) }
function DistinctEntities(tiers: seq<Tier>): seq<string>
{ DistinctFrom(tiers, 0, []) }
function EntitiesToEval(pp: PpIn): seq<string>
{ var t := TargetOf(pp);
  if t.SomeStr? && t.s != "" then [t.s]
  else DistinctEntities(TiersOf(pp)) }
function {:opaque} LookupReal(pairs: seq<(string, real)>,
                              key: string): OptReal
  decreases |pairs|
{ if |pairs| == 0 then NoReal
  else if pairs[0].0 == key then SomeReal(pairs[0].1)
  else LookupReal(pairs[1..], key) }
function {:opaque} SetReal(pairs: seq<(string, real)>, key: string,
                           val: real): seq<(string, real)>
  decreases |pairs|
{ if |pairs| == 0 then [(key, val)]
  else if pairs[0].0 == key then [(key, val)] + pairs[1..]
  else [pairs[0]] + SetReal(pairs[1..], key, val) }
function {:opaque} BaseOf(pairs: seq<(string, real)>, key: string): real
{ var v := LookupReal(pairs, key);
  if v.SomeReal? && v.r != 0.0 then v.r else 0.0 }
function {:opaque} LookupMemo(memo: seq<(string, seq<(string, real)>)>,
                              key: string): OptEntries
  decreases |memo|
{ if |memo| == 0 then NoEntries
  else if memo[0].0 == key then SomeEntries(memo[0].1)
  else LookupMemo(memo[1..], key) }
function {:opaque} SetMemo(memo: seq<(string, seq<(string, real)>)>,
                           key: string,
                           val: seq<(string, real)>)
  : seq<(string, seq<(string, real)>)>
  decreases |memo|
{ if |memo| == 0 then [(key, val)]
  else if memo[0].0 == key then [(key, val)] + memo[1..]
  else [memo[0]] + SetMemo(memo[1..], key, val) }
function DirectFlag(tiers: seq<Tier>, entity: string,
                              person: string): bool
  decreases |tiers|
{ |tiers| > 0 &&
  ((tiers[0].entity == entity && tiers[0].parent == person) ||
   DirectFlag(tiers[1..], entity, person)) }
function {:opaque} FloorInt(x: real): int { x.Floor }
function {:opaque} NoteTexts(): Texts
{ Texts("FinCEN CDD Rule 31 CFR 1010.230: indirect ownership multiplication through tiers; sum of fractional stakes >= 25% = beneficial owner determination for legal-entity KYB customer due diligence", "FinCEN CDD Rule bank KYB (31 CFR 1010.230) -- NOT the CTA/BOI (31 USC 5336) domestic reporting rule. 25% threshold for legal-entity beneficial ownership certification. Domestic CTA beneficial-ownership reporting removed by FinCEN interim final rule effective 2025-03-21 (published 26 Mar 2025); CTA now applies to foreign reporting companies only. This kernel is the 25% bank KYB threshold for legal-entity customer CDD -- distinct from aggregate_ownership_50pct (OFAC/BIS Affiliates Rule 50% sanctions ownership aggregation, different threshold and regime); see ART-91.", "FINCEN-CDD-RULE-31CFR1010.230-2024", "FinCEN Customer Due Diligence (CDD) Rule, 31 CFR 1010.230 (final rule published 11 May 2016; applicability date 2018-05-11): 25% beneficial-ownership threshold for legal-entity customers. FinCEN FAQ on CDD Rule (2016). FinCEN Interim Final Rule effective 2025-03-21 (published 26 Mar 2025) narrowing CTA to foreign reporting companies. FFIEC BSA/AML Examination Procedures 2024. Recursive indirect multiplication per FinCEN guidance on ownership attribution through tiered structures. ZERO PII: synthetic entity graphs only.", "FinCEN CDD Rule 31 CFR 1010.230: covered financial institutions must identify beneficial owners of legal entity customers (25% threshold for equity owners). Ownership multiplication through tiers: indirect ownership stake = product of fractional ownership pcts along ownership chain. ZERO PII.", "ZERO PII: synthetic entity identifiers and ownership percentages only. No actual beneficial-owner name, SSN, EIN, address, or personal data enters this kernel. Use FINCEN system or your KYB provider for live beneficial-owner verification.", "Not legal or compliance advice. FinCEN CDD Rule determinations must be made by qualified BSA officers in conjunction with your institution's CDD program policies and procedures.") }
function {:opaque} EmptyOut(outside: bool, error: OptStr): Out
  ensures EmptyOut(outside, error).outside == outside
  ensures EmptyOut(outside, error).error == error
{ var t := NoteTexts();
  Out(outside, error, false, 25.0, 0, [], 0, [], 0, t.methodology,
      t.regime_note, t.table_version, t.table_source,
      t.regulatory_basis, t.pii_note, t.not_legal_advice) }

// ---- Body ----

function {:opaque} AddEntriesBody(entries: seq<(string, real)>,
    fraction: real, result: seq<(string, real)>, fl: real -> real)
  : seq<(string, real)>
  decreases |entries|
{ if |entries| == 0 then result
  else AddEntriesBody(entries[1..], fraction,
    SetReal(result, entries[0].0,
            fl(BaseOf(result, entries[0].0) +
               fl(entries[0].1 * fraction))), fl) }
function {:opaque} FoldParentsBody(parents: seq<Tier>, tiers: seq<Tier>,
    persons: seq<string>, memo: seq<(string, seq<(string, real)>)>,
    path: seq<string>, result: seq<(string, real)>, fuel: nat,
    fl: real -> real): OwnRes
  decreases fuel, 0, |parents|
{ if |parents| == 0 then OwnRes(result, memo)
  else
    var fraction := fl(fl(parents[0].pct) / 100.0);
    if ContainsStr(persons, parents[0].parent) then
      FoldParentsBody(parents[1..], tiers, persons, memo, path,
        SetReal(result, parents[0].parent,
                fl(BaseOf(result, parents[0].parent) + fraction)),
        fuel, fl)
    else
      var up := if fuel == 0 then OwnRes([], memo)
                else ComputeEntityBody(parents[0].parent, tiers, persons,
                                      memo, path, fuel - 1, fl);
      FoldParentsBody(parents[1..], tiers, persons, up.memo, path,
        AddEntriesBody(up.res, fraction, result, fl), fuel, fl) }
function {:opaque} ComputeEntityBody(entity: string, tiers: seq<Tier>,
    persons: seq<string>, memo: seq<(string, seq<(string, real)>)>,
    path: seq<string>, fuel: nat, fl: real -> real): OwnRes
  decreases fuel, 1, 0
{ var hit := LookupMemo(memo, entity);
  if hit.SomeEntries? then OwnRes(hit.e, memo)
  else if ContainsStr(path, entity) then OwnRes([], memo)
  else if fuel == 0 then OwnRes([], memo)
  else
    var folded := FoldParentsBody(ParentsOf(tiers, entity), tiers, persons,
                                 memo, path + [entity], [], fuel, fl);
    OwnRes(folded.res, SetMemo(folded.memo, entity, folded.res)) }
function {:opaque} ClassifyBody(entries: seq<(string, real)>,
    entity: string, tiers: seq<Tier>, fl: real -> real): ClassRes
  decreases |entries|
{ if |entries| == 0 then ClassRes([], [])
  else
    var pct := fl((FloorInt(fl(entries[0].1 * 10000.0) + 0.5) as real) /
                  100.0);
    var rest := ClassifyBody(entries[1..], entity, tiers, fl);
    if pct >= 25.0 then
      ClassRes([Entry(entity, entries[0].0, pct,
                      DirectFlag(tiers, entity, entries[0].0))] + rest.bo,
               rest.below)
    else if pct > 0.0 then
      ClassRes(rest.bo, [BelowEntry(entity, entries[0].0, pct)] + rest.below)
    else rest }
function {:opaque} EvalEntitiesBody(entities: seq<string>,
    tiers: seq<Tier>, persons: seq<string>, fl: real -> real): ClassRes
  decreases |entities|
{ if |entities| == 0 then ClassRes([], [])
  else
    var own := ComputeEntityBody(entities[0], tiers, persons, [], [],
                                2 * |tiers| + 5, fl);
    var here := ClassifyBody(own.res, entities[0], tiers, fl);
    var rest := EvalEntitiesBody(entities[1..], tiers, persons, fl);
    ClassRes(here.bo + rest.bo, here.below + rest.below) }
function {:opaque} OutNormalBody(pp: PpIn, fl: real -> real): Out
  ensures OutNormalBody(pp, fl).outside == false
{ var tiers := TiersOf(pp);
  var persons := PersonsOf(pp);
  var entities := EntitiesToEval(pp);
  var cls := EvalEntitiesBody(entities, tiers, persons, fl);
  var t := NoteTexts();
  Out(false, NoStr, |cls.bo| > 0, 25.0, |cls.bo|, cls.bo, |cls.below|,
      cls.below, |entities|, t.methodology, t.regime_note,
      t.table_version, t.table_source, t.regulatory_basis, t.pii_note,
      t.not_legal_advice) }
function {:opaque} OutBody(pp: PpIn, fl: real -> real): Out
  ensures OutBody(pp, fl).outside == false
{ if pp.top.Missing? then
    EmptyOut(false, SomeStr(
      "Cannot read properties of undefined (reading 'ownership_tiers')"))
  else if pp.top.Null? then
    EmptyOut(false, SomeStr(
      "Cannot read properties of null (reading 'ownership_tiers')"))
  else if !pp.top.Obj? then EmptyOut(false, NoStr)
  else OutNormalBody(pp, fl) }

// ---- Spec ----

function {:opaque} AddEntriesSpec(entries: seq<(string, real)>,
    fraction: real, result: seq<(string, real)>, fl: real -> real)
  : seq<(string, real)>
  decreases |entries|
{ if |entries| == 0 then result
  else AddEntriesSpec(entries[1..], fraction,
    SetReal(result, entries[0].0,
            fl(BaseOf(result, entries[0].0) +
               fl(entries[0].1 * fraction))), fl) }
function {:opaque} FoldParentsSpec(parents: seq<Tier>, tiers: seq<Tier>,
    persons: seq<string>, memo: seq<(string, seq<(string, real)>)>,
    path: seq<string>, result: seq<(string, real)>, fuel: nat,
    fl: real -> real): OwnRes
  decreases fuel, 0, |parents|
{ if |parents| == 0 then OwnRes(result, memo)
  else
    var fraction := fl(fl(parents[0].pct) / 100.0);
    if ContainsStr(persons, parents[0].parent) then
      FoldParentsSpec(parents[1..], tiers, persons, memo, path,
        SetReal(result, parents[0].parent,
                fl(BaseOf(result, parents[0].parent) + fraction)),
        fuel, fl)
    else
      var up := if fuel == 0 then OwnRes([], memo)
                else ComputeEntitySpec(parents[0].parent, tiers, persons,
                                      memo, path, fuel - 1, fl);
      FoldParentsSpec(parents[1..], tiers, persons, up.memo, path,
        AddEntriesSpec(up.res, fraction, result, fl), fuel, fl) }
function {:opaque} ComputeEntitySpec(entity: string, tiers: seq<Tier>,
    persons: seq<string>, memo: seq<(string, seq<(string, real)>)>,
    path: seq<string>, fuel: nat, fl: real -> real): OwnRes
  decreases fuel, 1, 0
{ var hit := LookupMemo(memo, entity);
  if hit.SomeEntries? then OwnRes(hit.e, memo)
  else if ContainsStr(path, entity) then OwnRes([], memo)
  else if fuel == 0 then OwnRes([], memo)
  else
    var folded := FoldParentsSpec(ParentsOf(tiers, entity), tiers, persons,
                                 memo, path + [entity], [], fuel, fl);
    OwnRes(folded.res, SetMemo(folded.memo, entity, folded.res)) }
function {:opaque} ClassifySpec(entries: seq<(string, real)>,
    entity: string, tiers: seq<Tier>, fl: real -> real): ClassRes
  decreases |entries|
{ if |entries| == 0 then ClassRes([], [])
  else
    var pct := fl((FloorInt(fl(entries[0].1 * 10000.0) + 0.5) as real) /
                  100.0);
    var rest := ClassifySpec(entries[1..], entity, tiers, fl);
    if pct >= 25.0 then
      ClassRes([Entry(entity, entries[0].0, pct,
                      DirectFlag(tiers, entity, entries[0].0))] + rest.bo,
               rest.below)
    else if pct > 0.0 then
      ClassRes(rest.bo, [BelowEntry(entity, entries[0].0, pct)] + rest.below)
    else rest }
function {:opaque} EvalEntitiesSpec(entities: seq<string>,
    tiers: seq<Tier>, persons: seq<string>, fl: real -> real): ClassRes
  decreases |entities|
{ if |entities| == 0 then ClassRes([], [])
  else
    var own := ComputeEntitySpec(entities[0], tiers, persons, [], [],
                                2 * |tiers| + 5, fl);
    var here := ClassifySpec(own.res, entities[0], tiers, fl);
    var rest := EvalEntitiesSpec(entities[1..], tiers, persons, fl);
    ClassRes(here.bo + rest.bo, here.below + rest.below) }
function {:opaque} OutNormalSpec(pp: PpIn, fl: real -> real): Out
  ensures OutNormalSpec(pp, fl).outside == false
{ var tiers := TiersOf(pp);
  var persons := PersonsOf(pp);
  var entities := EntitiesToEval(pp);
  var cls := EvalEntitiesSpec(entities, tiers, persons, fl);
  var t := NoteTexts();
  Out(false, NoStr, |cls.bo| > 0, 25.0, |cls.bo|, cls.bo, |cls.below|,
      cls.below, |entities|, t.methodology, t.regime_note,
      t.table_version, t.table_source, t.regulatory_basis, t.pii_note,
      t.not_legal_advice) }
function {:opaque} OutSpec(pp: PpIn, fl: real -> real): Out
  ensures OutSpec(pp, fl).outside == false
{ if pp.top.Missing? then
    EmptyOut(false, SomeStr(
      "Cannot read properties of undefined (reading 'ownership_tiers')"))
  else if pp.top.Null? then
    EmptyOut(false, SomeStr(
      "Cannot read properties of null (reading 'ownership_tiers')"))
  else if !pp.top.Obj? then EmptyOut(false, NoStr)
  else OutNormalSpec(pp, fl) }

// ---- Body equals Spec ----

lemma AddEntriesEq(entries: seq<(string, real)>, fraction: real,
                   result: seq<(string, real)>, fl: real -> real)
  ensures AddEntriesBody(entries, fraction, result, fl) ==
          AddEntriesSpec(entries, fraction, result, fl)
  decreases |entries|
{
  reveal AddEntriesBody, AddEntriesSpec;
  if |entries| > 0 {
    AddEntriesEq(entries[1..], fraction,
      SetReal(result, entries[0].0,
              fl(BaseOf(result, entries[0].0) +
                 fl(entries[0].1 * fraction))), fl);
  }
}
lemma FoldParentsEq(parents: seq<Tier>, tiers: seq<Tier>,
                    persons: seq<string>,
                    memo: seq<(string, seq<(string, real)>)>,
                    path: seq<string>, result: seq<(string, real)>,
                    fuel: nat, fl: real -> real)
  ensures FoldParentsBody(parents, tiers, persons, memo, path, result,
                          fuel, fl) ==
          FoldParentsSpec(parents, tiers, persons, memo, path, result,
                          fuel, fl)
  decreases fuel, 0, |parents|
{
  reveal FoldParentsBody, FoldParentsSpec;
  if |parents| > 0 {
    var fraction := fl(fl(parents[0].pct) / 100.0);
    if ContainsStr(persons, parents[0].parent) {
      FoldParentsEq(parents[1..], tiers, persons, memo, path,
        SetReal(result, parents[0].parent,
                fl(BaseOf(result, parents[0].parent) + fraction)),
        fuel, fl);
    } else {
      var upBody := if fuel == 0 then OwnRes([], memo)
                    else ComputeEntityBody(parents[0].parent, tiers,
                                           persons, memo, path,
                                           fuel - 1, fl);
      var upSpec := if fuel == 0 then OwnRes([], memo)
                    else ComputeEntitySpec(parents[0].parent, tiers,
                                           persons, memo, path,
                                           fuel - 1, fl);
      if fuel > 0 {
        ComputeEntityEq(parents[0].parent, tiers, persons, memo, path,
                        fuel - 1, fl);
      }
      assert upBody == upSpec;
      AddEntriesEq(upBody.res, fraction, result, fl);
      FoldParentsEq(parents[1..], tiers, persons, upBody.memo, path,
        AddEntriesBody(upBody.res, fraction, result, fl), fuel, fl);
    }
  }
}
lemma ComputeEntityEq(entity: string, tiers: seq<Tier>,
                      persons: seq<string>,
                      memo: seq<(string, seq<(string, real)>)>,
                      path: seq<string>, fuel: nat, fl: real -> real)
  ensures ComputeEntityBody(entity, tiers, persons, memo, path, fuel, fl) ==
          ComputeEntitySpec(entity, tiers, persons, memo, path, fuel, fl)
  decreases fuel, 1, 0
{
  reveal ComputeEntityBody, ComputeEntitySpec;
  var hit := LookupMemo(memo, entity);
  if !hit.SomeEntries? && !ContainsStr(path, entity) && fuel > 0 {
    FoldParentsEq(ParentsOf(tiers, entity), tiers, persons, memo,
                  path + [entity], [], fuel, fl);
  }
}
lemma ClassifyEq(entries: seq<(string, real)>, entity: string,
                 tiers: seq<Tier>, fl: real -> real)
  ensures ClassifyBody(entries, entity, tiers, fl) ==
          ClassifySpec(entries, entity, tiers, fl)
  decreases |entries|
{
  reveal ClassifyBody, ClassifySpec;
  if |entries| > 0 {
    ClassifyEq(entries[1..], entity, tiers, fl);
  }
}
lemma EvalEntitiesEq(entities: seq<string>, tiers: seq<Tier>,
                     persons: seq<string>, fl: real -> real)
  ensures EvalEntitiesBody(entities, tiers, persons, fl) ==
          EvalEntitiesSpec(entities, tiers, persons, fl)
  decreases |entities|
{
  reveal EvalEntitiesBody, EvalEntitiesSpec;
  if |entities| > 0 {
    ComputeEntityEq(entities[0], tiers, persons, [], [],
                    2 * |tiers| + 5, fl);
    var ownBody := ComputeEntityBody(entities[0], tiers, persons, [], [],
                                     2 * |tiers| + 5, fl);
    var ownSpec := ComputeEntitySpec(entities[0], tiers, persons, [], [],
                                     2 * |tiers| + 5, fl);
    assert ownBody == ownSpec;
    ClassifyEq(ownBody.res, entities[0], tiers, fl);
    EvalEntitiesEq(entities[1..], tiers, persons, fl);
  }
}
lemma OutNormalEq(pp: PpIn, fl: real -> real)
  ensures OutNormalBody(pp, fl) == OutNormalSpec(pp, fl)
{
  reveal OutNormalBody, OutNormalSpec;
  EvalEntitiesEq(EntitiesToEval(pp), TiersOf(pp), PersonsOf(pp), fl);
}
lemma OutEq(pp: PpIn, fl: real -> real)
  ensures OutBody(pp, fl) == OutSpec(pp, fl)
{
  reveal OutBody, OutSpec;
  if !pp.top.Missing? && !pp.top.Null? && pp.top.Obj? {
    OutNormalEq(pp, fl);
  }
}

// TwinCompute has no requires: the model checks Covered(pp) itself.
// fl is the driver-supplied computer rounding, taken as given.
method TwinCompute(pp: PpIn, fl: real -> real) returns (o: Out)
  ensures o.outside == !Covered(pp)
  ensures Covered(pp) ==> o.error == OutSpec(pp, fl).error
  ensures Covered(pp) ==> o.is_beneficial_owner == OutSpec(pp, fl).is_beneficial_owner
  ensures Covered(pp) ==> o.threshold_pct == OutSpec(pp, fl).threshold_pct
  ensures Covered(pp) ==> o.beneficial_owner_count == OutSpec(pp, fl).beneficial_owner_count
  ensures Covered(pp) ==> o.beneficial_owners == OutSpec(pp, fl).beneficial_owners
  ensures Covered(pp) ==> o.below_threshold_count == OutSpec(pp, fl).below_threshold_count
  ensures Covered(pp) ==> o.below_threshold == OutSpec(pp, fl).below_threshold
  ensures Covered(pp) ==> o.entities_evaluated == OutSpec(pp, fl).entities_evaluated
  ensures Covered(pp) ==> o.methodology == OutSpec(pp, fl).methodology
  ensures Covered(pp) ==> o.regime_note == OutSpec(pp, fl).regime_note
  ensures Covered(pp) ==> o.table_version == OutSpec(pp, fl).table_version
  ensures Covered(pp) ==> o.table_source == OutSpec(pp, fl).table_source
  ensures Covered(pp) ==> o.regulatory_basis == OutSpec(pp, fl).regulatory_basis
  ensures Covered(pp) ==> o.pii_note == OutSpec(pp, fl).pii_note
  ensures Covered(pp) ==> o.not_legal_advice == OutSpec(pp, fl).not_legal_advice
{
  if Covered(pp) {
    OutEq(pp, fl);
    o := OutBody(pp, fl);
  } else {
    o := EmptyOut(true, NoStr);
  }
}

method TwinComputeFull(pp: PpIn, fl: real -> real) returns (o: Out)
{
  o := TwinCompute(pp, fl);
}

// Every property above, asserted again word for word.
method AssertSpec(pp: PpIn, fl: real -> real)
{
  hide *;
  var o := TwinCompute(pp, fl);
  assert o.outside == !Covered(pp);
  assert Covered(pp) ==> o.error == OutSpec(pp, fl).error;
  assert Covered(pp) ==> o.is_beneficial_owner == OutSpec(pp, fl).is_beneficial_owner;
  assert Covered(pp) ==> o.threshold_pct == OutSpec(pp, fl).threshold_pct;
  assert Covered(pp) ==> o.beneficial_owner_count == OutSpec(pp, fl).beneficial_owner_count;
  assert Covered(pp) ==> o.beneficial_owners == OutSpec(pp, fl).beneficial_owners;
  assert Covered(pp) ==> o.below_threshold_count == OutSpec(pp, fl).below_threshold_count;
  assert Covered(pp) ==> o.below_threshold == OutSpec(pp, fl).below_threshold;
  assert Covered(pp) ==> o.entities_evaluated == OutSpec(pp, fl).entities_evaluated;
  assert Covered(pp) ==> o.methodology == OutSpec(pp, fl).methodology;
  assert Covered(pp) ==> o.regime_note == OutSpec(pp, fl).regime_note;
  assert Covered(pp) ==> o.table_version == OutSpec(pp, fl).table_version;
  assert Covered(pp) ==> o.table_source == OutSpec(pp, fl).table_source;
  assert Covered(pp) ==> o.regulatory_basis == OutSpec(pp, fl).regulatory_basis;
  assert Covered(pp) ==> o.pii_note == OutSpec(pp, fl).pii_note;
  assert Covered(pp) ==> o.not_legal_advice == OutSpec(pp, fl).not_legal_advice;
}

// Concrete pins for the elementary helpers shared by body and
// specification, so a change to one of them is caught by the verifier
// on its own.
lemma PinsParse()
{
  reveal ParseDecimalText, ParseFrac, ParseExp, FinishDecimal,
    ScanDigits, IsDigit, DigitVal, Pow10Int, Pow10Real;
  assert ParseDecimalText("25") == PVal(25.0);
  assert ScanDigits("24.996") == Scan(24, ".996", 2);
  assert Pow10Real(3) == 1000.0;
  assert FinishDecimal(false, 24996, 3, 0) == PVal(24996.0 / 1000.0);
  assert ParseFrac(false, 24, ".996") == PVal(24996.0 / 1000.0);
  assert ParseDecimalText("24.996") == PVal(24996.0 / 1000.0);
  assert FinishDecimal(true, 0, 0, 0) == PVal(0.0);
  assert ParseFrac(true, 0, "") == PVal(0.0);
  assert ScanDigits("0") == Scan(0, "", 1);
  assert "-0"[0] == '-';
  assert "-0"[1..] == "0";
  assert ParseDecimalText("-0") == PVal(0.0);
}
lemma PinsParseExp()
{
  reveal ParseDecimalText, ParseFrac, ParseExp, FinishDecimal,
    ScanDigits, IsDigit, DigitVal, Pow10Int, Pow10Real;
  assert FinishDecimal(false, 1, 0, -7) == PVal(1.0 / 10000000.0);
  assert "e-7"[0] == 'e';
  assert "e-7"[1..] == "-7";
  assert ScanDigits("7") == Scan(7, "", 1);
  assert ParseExp(false, 1, 0, "e-7") == PVal(1.0 / 10000000.0);
  assert ParseDecimalText("1e-7") == PVal(1.0 / 10000000.0);
  assert FinishDecimal(false, 15, 1, 21) == PVal(15.0 * Pow10Real(20));
  assert "e+21"[1..] == "+21";
  assert ScanDigits("21") == Scan(21, "", 2);
  assert ParseExp(false, 15, 1, "e+21") == PVal(15.0 * Pow10Real(20));
  assert ParseDecimalText("1.5e+21") ==
    PVal(15.0 * Pow10Real(20));
}
lemma PinsParseBad()
{
  reveal ParseDecimalText, ParseFrac, ParseExp, FinishDecimal,
    ScanDigits, IsDigit, DigitVal, Pow10Int, Pow10Real;
  assert ParseDecimalText("NaN") == PBad;
  assert ParseDecimalText("Infinity") == PBad;
  assert ParseDecimalText("") == PBad;
  assert ParseDecimalText("25.") == PBad;
  assert ParseDecimalText(".5") == PBad;
  assert ParseDecimalText("1e401") == PBad;
  assert Pow10Int(3) == 1000;
  assert Pow10Real(2) == 100.0;
}
lemma PinsIds()
{
  reveal IdOk, ReservedId, IsArrayIndexId, AllDigits, AsciiStr,
    ScanDigits, IsDigit, DigitVal, Pow10Int, ContainsStr;
  assert ReservedId("__proto__");
  assert ReservedId("constructor");
  assert ReservedId("toString");
  assert !ReservedId("prototype");
  assert !ReservedId("EntityABC");
  assert IsArrayIndexId("0");
  assert IsArrayIndexId("2");
  assert IsArrayIndexId("10");
  assert IsArrayIndexId("4294967294");
  assert !IsArrayIndexId("4294967295");
  assert !IsArrayIndexId("01");
  assert !IsArrayIndexId("-1");
  assert !IsArrayIndexId("");
  assert !IsArrayIndexId("E1");
  assert IdOk("NP_ALPHA");
  assert IdOk("");
  assert !IdOk("__proto__");
  assert !IdOk("10");
  assert AsciiStr("EntityABC");
  assert !AsciiStr([(233 as char)]);
  assert ContainsStr(["A", "B"], "B");
  assert !ContainsStr(["A", "B"], "C");
  assert !ContainsStr([], "A");
}
lemma PinsAssoc()
{
  reveal Lookup, FieldOf, LookupReal, SetReal, BaseOf, LookupMemo,
    SetMemo, FloorInt;
  var obj := Obj([Pair("a", Num("1")), Pair("b", Str("x"))]);
  assert FieldOf(obj, "b") == Str("x");
  assert FieldOf(obj, "zz") == Missing;
  assert FieldOf(Arr([]), "a") == Missing;
  assert LookupReal([("P", 0.5), ("Q", 0.25)], "Q") == SomeReal(0.25);
  assert LookupReal([("P", 0.5)], "Q") == NoReal;
  assert SetReal([("P", 0.5), ("Q", 0.25)], "P", 0.75) ==
    [("P", 0.75), ("Q", 0.25)];
  assert SetReal([("P", 0.5)], "Q", 0.25) == [("P", 0.5), ("Q", 0.25)];
  assert BaseOf([("P", 0.0)], "P") == 0.0;
  assert BaseOf([("P", 0.5)], "P") == 0.5;
  assert BaseOf([], "P") == 0.0;
  assert LookupMemo([("E", [("P", 0.5)])], "E") ==
    SomeEntries([("P", 0.5)]);
  assert LookupMemo([("E", [])], "E") == SomeEntries([]);
  assert LookupMemo([], "E") == NoEntries;
  assert SetMemo([("E", []), ("F", [])], "F", [("P", 1.0)]) ==
    [("E", []), ("F", [("P", 1.0)])];
  assert FloorInt(2.5) == 2;
  assert FloorInt(-1.5) == -2;
  assert FloorInt(2499.6 + 0.5) == 2500;
}
lemma PinsTiers()
{
  reveal ParentsOf, DistinctFrom, DistinctEntities, DirectFlag,
    ExtractTier, ExtractTiers, TiersOf, ExtractPersons, PersonsOf,
    TargetOf, EntitiesToEval, ContainsStr, FieldOf, Lookup,
    ParseDecimalText, ParseFrac, ParseExp, FinishDecimal, ScanDigits,
    IsDigit, DigitVal, Pow10Int, Pow10Real;
  var tiers := [Tier("E", "M", 50.0), Tier("M", "P", 50.0),
                Tier("E", "P", 10.0)];
  assert ParentsOf(tiers, "E") == [Tier("E", "M", 50.0),
                                   Tier("E", "P", 10.0)];
  assert ParentsOf(tiers, "ZZ") == [];
  assert DirectFlag(tiers, "E", "P");
  assert !DirectFlag(tiers, "M", "Q");
  var pp := PpIn(Obj([]),
    Arr([Obj([Pair("entity_id", Str("E")), Pair("parent_id", Str("P")),
              Pair("ownership_pct", Num("25"))])]),
    Arr([Str("P")]), Str(""));
  assert TiersOf(pp) == [Tier("E", "P", 25.0)];
  assert PersonsOf(pp) == ["P"];
  assert TargetOf(pp) == SomeStr("");
  assert DistinctFrom([Tier("E", "P", 25.0)], 0, []) == ["E"];
  assert DistinctEntities(TiersOf(pp)) == ["E"];
  assert EntitiesToEval(pp) == ["E"];
  var pp2 := PpIn(Obj([]), Missing, Missing, Missing);
  assert TiersOf(pp2) == [];
  assert PersonsOf(pp2) == [];
  assert TargetOf(pp2) == NoStr;
  assert EntitiesToEval(pp2) == [];
}
lemma PinsDistinct()
{
  reveal DistinctFrom, DistinctEntities, ContainsStr;
  assert DistinctFrom([], 0, ["E", "M"]) == [];
  assert DistinctFrom([Tier("E", "P", 10.0)], 0, ["E", "M"]) == [];
  assert DistinctFrom([Tier("M", "P", 50.0), Tier("E", "P", 10.0)],
                      0, ["E"]) == ["M"];
  assert ContainsStr([], "E") == false;
  assert ContainsStr(["E"], "M") == false;
  assert ContainsStr(["E", "M"], "E") == true;
  var dt := [Tier("E", "M", 50.0), Tier("M", "P", 50.0),
             Tier("E", "P", 10.0)];
  assert DistinctFrom(dt, 2, ["E", "M"]) == [];
  assert DistinctFrom(dt, 1, ["E"]) == ["M"];
  assert dt[0].entity == "E";
  assert [] + ["E"] == ["E"];
  assert ["E"] + ["M"] == ["E", "M"];
  assert DistinctFrom(dt, 0, []) == ["E", "M"];
  assert DistinctEntities([Tier("E", "M", 50.0), Tier("M", "P", 50.0),
                           Tier("E", "P", 10.0)]) == ["E", "M"];
}
lemma PinsCovered()
{
  reveal Covered, TiersOk, TierOk, PersonsOk, IdOk, ReservedId,
    IsArrayIndexId, AllDigits, AsciiStr, ScanDigits, IsDigit,
    DigitVal, Pow10Int, FieldOf, Lookup, ParseDecimalText, ParseFrac,
    ParseExp, FinishDecimal, Pow10Real;
  var good := PpIn(Obj([]),
    Arr([Obj([Pair("entity_id", Str("E")), Pair("parent_id", Str("P")),
              Pair("ownership_pct", Num("25"))])]),
    Arr([Str("P")]), Str("E"));
  assert Covered(good);
  var badId := PpIn(Obj([]),
    Arr([Obj([Pair("entity_id", Str("constructor")),
              Pair("parent_id", Str("P")),
              Pair("ownership_pct", Num("25"))])]),
    Arr([Str("P")]), Missing);
  assert !Covered(badId);
  var badPct := PpIn(Obj([]),
    Arr([Obj([Pair("entity_id", Str("E")), Pair("parent_id", Str("P")),
              Pair("ownership_pct", Str("25"))])]),
    Arr([Str("P")]), Missing);
  assert !Covered(badPct);
  var badTarget := PpIn(Obj([]), Missing, Missing, Num("5"));
  assert !Covered(badTarget);
  assert Covered(PpIn(Null, Missing, Missing, Missing));
  assert Covered(PpIn(Num("5"), Missing, Missing, Missing));
}
lemma PinsNotes()
{
  reveal NoteTexts, EmptyOut;
  assert NoteTexts().methodology == "FinCEN CDD Rule 31 CFR 1010.230: indirect ownership multiplication through tiers; sum of fractional stakes >= 25% = beneficial owner determination for legal-entity KYB customer due diligence";
  assert NoteTexts().regime_note == "FinCEN CDD Rule bank KYB (31 CFR 1010.230) -- NOT the CTA/BOI (31 USC 5336) domestic reporting rule. 25% threshold for legal-entity beneficial ownership certification. Domestic CTA beneficial-ownership reporting removed by FinCEN interim final rule effective 2025-03-21 (published 26 Mar 2025); CTA now applies to foreign reporting companies only. This kernel is the 25% bank KYB threshold for legal-entity customer CDD -- distinct from aggregate_ownership_50pct (OFAC/BIS Affiliates Rule 50% sanctions ownership aggregation, different threshold and regime); see ART-91.";
  assert NoteTexts().table_version == "FINCEN-CDD-RULE-31CFR1010.230-2024";
  assert NoteTexts().table_source == "FinCEN Customer Due Diligence (CDD) Rule, 31 CFR 1010.230 (final rule published 11 May 2016; applicability date 2018-05-11): 25% beneficial-ownership threshold for legal-entity customers. FinCEN FAQ on CDD Rule (2016). FinCEN Interim Final Rule effective 2025-03-21 (published 26 Mar 2025) narrowing CTA to foreign reporting companies. FFIEC BSA/AML Examination Procedures 2024. Recursive indirect multiplication per FinCEN guidance on ownership attribution through tiered structures. ZERO PII: synthetic entity graphs only.";
  assert NoteTexts().regulatory_basis == "FinCEN CDD Rule 31 CFR 1010.230: covered financial institutions must identify beneficial owners of legal entity customers (25% threshold for equity owners). Ownership multiplication through tiers: indirect ownership stake = product of fractional ownership pcts along ownership chain. ZERO PII.";
  assert NoteTexts().pii_note == "ZERO PII: synthetic entity identifiers and ownership percentages only. No actual beneficial-owner name, SSN, EIN, address, or personal data enters this kernel. Use FINCEN system or your KYB provider for live beneficial-owner verification.";
  assert NoteTexts().not_legal_advice == "Not legal or compliance advice. FinCEN CDD Rule determinations must be made by qualified BSA officers in conjunction with your institution's CDD program policies and procedures.";
  var e := EmptyOut(false, NoStr);
  assert !e.outside;
  assert e.error == NoStr;
  assert !e.is_beneficial_owner;
  assert e.threshold_pct == 25.0;
  assert e.beneficial_owner_count == 0;
  assert e.beneficial_owners == [];
  assert e.below_threshold_count == 0;
  assert e.below_threshold == [];
  assert e.entities_evaluated == 0;
}

// Example lemmas, with the identity rounding so the arithmetic is the
// exact decimal arithmetic of the declared percentages.
lemma ExampleExactly25()
{
  var pp := PpIn(Obj([]),
    Arr([Obj([Pair("entity_id", Str("E")), Pair("parent_id", Str("P")),
              Pair("ownership_pct", Num("25"))])]),
    Arr([Str("P")]), Str("E"));
  reveal OutSpec, OutNormalSpec, EvalEntitiesSpec, ComputeEntitySpec,
    FoldParentsSpec, ClassifySpec, AddEntriesSpec, TiersOf,
    ExtractTiers, ExtractTier, PersonsOf, ExtractPersons, TargetOf,
    EntitiesToEval, DistinctFrom, DistinctEntities, ParentsOf,
    ContainsStr, LookupMemo, SetMemo, SetReal, LookupReal, BaseOf,
    DirectFlag, FloorInt, FieldOf, Lookup, ParseDecimalText,
    ParseFrac, ParseExp, FinishDecimal, ScanDigits, IsDigit, DigitVal,
    Pow10Int, Pow10Real;
  assert TiersOf(pp) == [Tier("E", "P", 25.0)];
  assert PersonsOf(pp) == ["P"];
  assert EntitiesToEval(pp) == ["E"];
  assert ComputeEntitySpec("E", [Tier("E", "P", 25.0)], ["P"], [], [],
                           7, (x: real) => x) ==
    OwnRes([("P", 0.25)], [("E", [("P", 0.25)])]);
  assert ClassifySpec([("P", 0.25)], "E", [Tier("E", "P", 25.0)],
                      (x: real) => x) ==
    ClassRes([Entry("E", "P", 25.0, true)], []);
  assert EvalEntitiesSpec(["E"], [Tier("E", "P", 25.0)], ["P"],
                          (x: real) => x) ==
    ClassRes([Entry("E", "P", 25.0, true)], []);
  var o := OutSpec(pp, (x: real) => x);
  assert o.is_beneficial_owner;
  assert o.beneficial_owners == [Entry("E", "P", 25.0, true)];
  assert o.below_threshold == [];
  assert o.entities_evaluated == 1;
  assert o.threshold_pct == 25.0;
}
lemma ExampleRoundingUpAndTiny()
{
  reveal OutSpec, OutNormalSpec, EvalEntitiesSpec, ComputeEntitySpec,
    FoldParentsSpec, ClassifySpec, AddEntriesSpec, TiersOf,
    ExtractTiers, ExtractTier, PersonsOf, ExtractPersons, TargetOf,
    EntitiesToEval, DistinctFrom, DistinctEntities, ParentsOf,
    ContainsStr, LookupMemo, SetMemo, SetReal, LookupReal, BaseOf,
    DirectFlag, FloorInt, FieldOf, Lookup, ParseDecimalText,
    ParseFrac, ParseExp, FinishDecimal, ScanDigits, IsDigit, DigitVal,
    Pow10Int, Pow10Real;
  var up := PpIn(Obj([]),
    Arr([Obj([Pair("entity_id", Str("E")), Pair("parent_id", Str("P")),
              Pair("ownership_pct", Num("24.996"))])]),
    Arr([Str("P")]), Str("E"));
  assert TiersOf(up) == [Tier("E", "P", 24996.0 / 1000.0)];
  assert ComputeEntitySpec("E", [Tier("E", "P", 24996.0 / 1000.0)],
                           ["P"], [], [], 7, (x: real) => x) ==
    OwnRes([("P", 24996.0 / 100000.0)],
           [("E", [("P", 24996.0 / 100000.0)])]);
  assert ClassifySpec([("P", 24996.0 / 100000.0)], "E",
                      [Tier("E", "P", 24996.0 / 1000.0)],
                      (x: real) => x) ==
    ClassRes([Entry("E", "P", 25.0, true)], []);
  var o1 := OutSpec(up, (x: real) => x);
  assert o1.is_beneficial_owner;
  assert o1.beneficial_owners == [Entry("E", "P", 25.0, true)];
  var tiny := PpIn(Obj([]),
    Arr([Obj([Pair("entity_id", Str("E")), Pair("parent_id", Str("P")),
              Pair("ownership_pct", Num("0.004"))])]),
    Arr([Str("P")]), Str("E"));
  assert TiersOf(tiny) == [Tier("E", "P", 4.0 / 1000.0)];
  assert ClassifySpec([("P", 4.0 / 100000.0)], "E",
                      [Tier("E", "P", 4.0 / 1000.0)],
                      (x: real) => x) == ClassRes([], []);
  var o2 := OutSpec(tiny, (x: real) => x);
  assert !o2.is_beneficial_owner;
  assert o2.beneficial_owners == [];
  assert o2.below_threshold == [];
}
lemma ExampleBelowDirect()
{
  reveal OutSpec, OutNormalSpec, EvalEntitiesSpec, ComputeEntitySpec,
    FoldParentsSpec, ClassifySpec, AddEntriesSpec, TiersOf,
    ExtractTiers, ExtractTier, PersonsOf, ExtractPersons, TargetOf,
    EntitiesToEval, DistinctFrom, DistinctEntities, ParentsOf,
    ContainsStr, LookupMemo, SetMemo, SetReal, LookupReal, BaseOf,
    DirectFlag, FloorInt, FieldOf, Lookup, ParseDecimalText,
    ParseFrac, ParseExp, FinishDecimal, ScanDigits, IsDigit, DigitVal,
    Pow10Int, Pow10Real;
  var pp := PpIn(Obj([]),
    Arr([Obj([Pair("entity_id", Str("E")), Pair("parent_id", Str("P")),
              Pair("ownership_pct", Num("20"))])]),
    Arr([Str("P")]), Str("E"));
  assert TiersOf(pp) == [Tier("E", "P", 20.0)];
  assert ComputeEntitySpec("E", [Tier("E", "P", 20.0)], ["P"], [], [],
                           7, (x: real) => x) ==
    OwnRes([("P", 0.2)], [("E", [("P", 0.2)])]);
  assert ClassifySpec([("P", 0.2)], "E", [Tier("E", "P", 20.0)],
                      (x: real) => x) ==
    ClassRes([], [BelowEntry("E", "P", 20.0)]);
  var o := OutSpec(pp, (x: real) => x);
  assert !o.is_beneficial_owner;
  assert o.beneficial_owners == [];
  assert o.below_threshold == [BelowEntry("E", "P", 20.0)];
}
method ExampleOutside()
{
  var pp := PpIn(Obj([]),
    Arr([Obj([Pair("entity_id", Str("constructor")),
              Pair("parent_id", Str("P")),
              Pair("ownership_pct", Num("50"))])]),
    Arr([Str("P")]), Missing);
  reveal Covered, TiersOk, TierOk, PersonsOk, IdOk, ReservedId,
    IsArrayIndexId, AllDigits, AsciiStr, ScanDigits, IsDigit,
    DigitVal, Pow10Int, FieldOf, Lookup, ParseDecimalText, ParseFrac,
    ParseExp, FinishDecimal, Pow10Real;
  assert !Covered(pp);
  var o := TwinCompute(pp, (x: real) => x);
  assert o.outside;
}
