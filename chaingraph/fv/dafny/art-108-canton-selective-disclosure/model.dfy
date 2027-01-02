// Model of the two-leg disclosure partition check: who sees each leg, fields
// shared across legs, the commitment, the attestation text and the verdict.

datatype KV = KV(k: string, v: J)
datatype J = JU | JN | JB(b: bool) | JNum(s: string) | JS(s: string) | JA(xs: seq<J>) | JO(kvs: seq<KV>)

function Lookup(kvs: seq<KV>, k: string): J
  decreases |kvs|
{
  if |kvs| == 0 then JU else if kvs[0].k == k then kvs[0].v else Lookup(kvs[1..], k)
}
function Get(v: J, k: string): J { if v.JO? then Lookup(v.kvs, k) else JU }
predicate Nullish(v: J) { v.JU? || v.JN? }
predicate BadString(v: J)
  decreases v
{
  match v
  case JO(kvs) => exists i :: 0 <= i < |kvs| && kvs[i].k == "toString"
  case JA(xs) => exists i :: 0 <= i < |xs| && BadString(xs[i])
  case _ => false
}
function Str(v: J): string
  decreases v, 0
{
  match v
  case JU => "undefined"
  case JN => "null"
  case JB(b) => if b then "true" else "false"
  case JNum(s) => s
  case JS(s) => s
  case JA(xs) => Join(xs)
  case JO(_) => "[object Object]"
}
function Join(xs: seq<J>): string
  decreases xs, 1
{
  if |xs| == 0 then "" else
  var head := if Nullish(xs[0]) then "" else Str(xs[0]);
  if |xs| == 1 then head else head + "," + Join(xs[1..])
}

const REGISTRAR: J := JS("registrar")
const BANK: J := JS("bank")
const SOUND: seq<char> := "PARTITION_SOUND"
const BREACH: seq<char> := "PARTITION_BREACH"

function Contains(xs: seq<J>, x: J): bool
{
  exists i :: 0 <= i < |xs| && xs[i] == x
}
// Set membership in the tool: arrays and objects parsed from JSON never match each other.
function SharedFields(af: seq<J>, cf: seq<J>): seq<J>
  decreases |af|
{
  if |af| == 0 then []
  else (if !af[0].JA? && !af[0].JO? && Contains(cf, af[0]) then [af[0]] else []) + SharedFields(af[1..], cf)
}
function JoinComma(xs: seq<J>): seq<char> { Join(xs) }
// Code units as the tool counts them.
function Units(s: string): int
  decreases |s|
{
  if |s| == 0 then 0 else (if s[0] as int >= 65536 then 2 else 1) + Units(s[1..])
}
// First n code units; a cut through a two-unit character is reported by SplitsPair.
function Take16(s: seq<char>): seq<char>
{
  TakeUnits(s, 16)
}
function TakeUnits(s: seq<char>, n: int): seq<char>
  decreases |s|
{
  if |s| == 0 || n <= 0 || (s[0] as int >= 65536 && n < 2) then []
  else [s[0]] + TakeUnits(s[1..], n - (if s[0] as int >= 65536 then 2 else 1))
}
predicate SplitsPair(s: seq<char>, n: int)
  decreases |s|
{
  if |s| == 0 || n <= 0 then false
  else if s[0] as int >= 65536 && n < 2 then true
  else SplitsPair(s[1..], n - (if s[0] as int >= 65536 then 2 else 1))
}

function Or(v: J, d: J): J { if Nullish(v) then d else v }
function ArrayOr(v: J, d: seq<J>): seq<J> { if v.JA? then v.xs else d }
function Dvp(pp: J): J { Or(Get(pp, "dvp_structure"), JO([])) }
function Leg(pp: J, name: string): J { Or(Get(Dvp(pp), name), JO([])) }
function Commitment(pp: J): J { Or(Get(Dvp(pp), "shared_commitment"), JS("")) }
function AV(pp: J): seq<J> { ArrayOr(Get(Leg(pp, "asset_leg"), "visible_to"), [REGISTRAR]) }
function CV(pp: J): seq<J> { ArrayOr(Get(Leg(pp, "cash_leg"), "visible_to"), [BANK]) }
function AF(pp: J): seq<J> { ArrayOr(Get(Leg(pp, "asset_leg"), "fields"), []) }
function CF(pp: J): seq<J> { ArrayOr(Get(Leg(pp, "cash_leg"), "fields"), []) }
function CommitmentText(c: J): string
{
  if c.JS? then Take16(c.s) else if c.JA? then JoinComma(if |c.xs| > 16 then c.xs[..16] else c.xs) else ""
}
predicate Unprintable(xs: seq<J>) { exists i :: 0 <= i < |xs| && BadString(xs[i]) }
predicate OutOfDomain(pp: J)
{
  var c := Commitment(pp);
  Nullish(pp) || !(c.JS? || c.JA?) || (c.JS? && SplitsPair(c.s, 16)) || Unprintable(AV(pp)) || Unprintable(CV(pp)) || (c.JA? && Unprintable(c.xs))
}
function Attestation(av: seq<J>, cv: seq<J>, sc: J): seq<char>
{
  "asset-visible:" + JoinComma(av) + ";cash-visible:" + JoinComma(cv) + ";commitment:" + CommitmentText(sc)
}

datatype Out = Out(
  registrar_view_ok: bool,
  bank_view_ok: bool,
  no_cross_leg_leak: bool,
  cross_leak_fields: seq<J>,
  reconciles_to_commitment: bool,
  partition_attestation: seq<char>,
  verdict: seq<char>,
  out_of_domain: bool
)

lemma SharedFieldsLenLe(af: seq<J>, cf: seq<J>)
  ensures |SharedFields(af, cf)| <= |af|
  decreases |af|
{
  if |af| > 0 {
    SharedFieldsLenLe(af[1..], cf);
  }
}

lemma Take16Len(s: seq<char>)
  ensures |Take16(s)| <= 16
{
  TakeLen(s, 16);
}
lemma TakeLen(s: seq<char>, n: int)
  requires 0 <= n
  ensures |TakeUnits(s, n)| <= n
  decreases |s|
{
  if |s| > 0 && n > 0 && !(s[0] as int >= 65536 && n < 2) {
    TakeLen(s[1..], n - (if s[0] as int >= 65536 then 2 else 1));
  }
}

method TwinCompute(pp: J) returns (o: Out)
  ensures o.registrar_view_ok == (Contains(AV(pp), REGISTRAR) && !Contains(CV(pp), REGISTRAR))
  ensures o.bank_view_ok == (Contains(CV(pp), BANK) && !Contains(AV(pp), BANK))
  ensures o.cross_leak_fields == SharedFields(AF(pp), CF(pp))
  ensures o.no_cross_leg_leak == (|o.cross_leak_fields| == 0)
  ensures o.reconciles_to_commitment == (Commitment(pp).JS? && |Commitment(pp).s| > 0)
  ensures o.partition_attestation == Attestation(AV(pp), CV(pp), Commitment(pp))
  ensures o.verdict == (if o.registrar_view_ok && o.bank_view_ok && o.no_cross_leg_leak && o.reconciles_to_commitment then SOUND else BREACH)
  ensures o.out_of_domain == OutOfDomain(pp)
{
  var av := AV(pp);
  var cv := CV(pp);
  var sc := Commitment(pp);
  var rv := Contains(av, REGISTRAR) && !Contains(cv, REGISTRAR);
  var bv := Contains(cv, BANK) && !Contains(av, BANK);
  var leaks := SharedFields(AF(pp), CF(pp));
  var ncl := |leaks| == 0;
  var rtc := sc.JS? && |sc.s| > 0;
  var att := Attestation(av, cv, sc);
  var vd := if rv && bv && ncl && rtc then SOUND else BREACH;
  o := Out(rv, bv, ncl, leaks, rtc, att, vd, OutOfDomain(pp));
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.registrar_view_ok == (Contains(AV(pp), REGISTRAR) && !Contains(CV(pp), REGISTRAR));
  assert o.bank_view_ok == (Contains(CV(pp), BANK) && !Contains(AV(pp), BANK));
  assert o.cross_leak_fields == SharedFields(AF(pp), CF(pp));
  assert o.no_cross_leg_leak == (|o.cross_leak_fields| == 0);
  assert o.reconciles_to_commitment == (Commitment(pp).JS? && |Commitment(pp).s| > 0);
  assert o.partition_attestation == Attestation(AV(pp), CV(pp), Commitment(pp));
  assert o.verdict == (if o.registrar_view_ok && o.bank_view_ok && o.no_cross_leg_leak && o.reconciles_to_commitment then SOUND else BREACH);
  assert o.out_of_domain == OutOfDomain(pp);
}
