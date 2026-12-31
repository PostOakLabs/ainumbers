datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
datatype Check = Check(id: string, status: string, score_added: real)
datatype Slots = Slots(c01: Opt<Check>, c02: Opt<Check>, c03: Opt<Check>, c04: Opt<Check>, c05: Opt<Check>, c06: Opt<Check>, c07: Opt<Check>, c08: Opt<Check>, c09: Opt<Check>, c10: Opt<Check>)
datatype Out = Out(acceptance_ready: bool, readiness_score: int, verdict: string, gaps: seq<string>, fail_count: int, credential_type: J, format: J, issuer_country: string, check_results: seq<Check>)
datatype Result = TypeFault | Ok(d: Out, slots: Slots, score: real)

// JavaScript truthiness, for `pp.x || default`.
predicate Truthy(v: J) { !(v.JU? || v.JN? || v == JB(false) || v == JS("") || v == JNum(0.0)) }
function Or(v: J, d: string): J { if Truthy(v) then v else JS(d) }
function Cred(pp: J): J { Or(Get(pp, "credential_type"), "eaa") }
function Format(pp: J): J { Or(Get(pp, "format"), "sd_jwt_vc") }
function Claims(pp: J): J { var v := Get(pp, "claims"); if Truthy(v) then v else JO([], map[]) }
// `!== false && !== 'false'`
predicate On(v: J) { v != JB(false) && v != JS("false") }
predicate KnownFormat(f: J) { f == JS("sd_jwt_vc") || f == JS("mdoc_cbor") }
const EU27: seq<string> := ["AT","BE","BG","CY","CZ","DE","DK","EE","ES","FI","FR","GR","HR","HU","IE","IT","LT","LU","LV","MT","NL","PL","PT","RO","SE","SI","SK"]
const PidClaims: seq<string> := ["family_name","given_name","birth_date","age_over_18","nationality","issuing_country","issuing_authority","document_number"]
const EaaClaims: seq<string> := ["issuer","subject","issuanceDate","expirationDate","credentialType","attestation_type"]
// `k in claims`: an array has none of these names; a non-object makes `in` throw.
predicate Has(claims: J, k: string) { claims.JO? && k in claims.v }
function Missing(claims: J, names: seq<string>): nat {
  if |names| == 0 then 0 else Missing(claims, names[..|names|-1]) + (if Has(claims, names[|names|-1]) then 0 else 1)
}
function PassFail(id: string, pass: bool, other: string): Check { Check(id, if pass then "pass" else other, if pass then 1.0 else 0.0) }
function Banded(id: string, missing: nat, warnUpTo: nat): Check {
  if missing == 0 then Check(id, "pass", 1.0) else if missing <= warnUpTo then Check(id, "warn", 0.5) else Check(id, "fail", 0.0)
}
function MaxScore(cred: J): real { if cred == JS("qeaa") then 10.0 else if cred == JS("pid") then 9.0 else 8.0 }
function Val(c: Opt<Check>): real { if c.Some? then c.x.score_added else 0.0 }
function Score(s: Slots): real { Val(s.c01) + Val(s.c02) + Val(s.c03) + Val(s.c04) + Val(s.c05) + Val(s.c06) + Val(s.c07) + Val(s.c08) + Val(s.c09) + Val(s.c10) }
function One(c: Opt<Check>): seq<Check> { if c.Some? then [c.x] else [] }
function Present(s: Slots): seq<Check> { One(s.c01) + One(s.c02) + One(s.c03) + One(s.c04) + One(s.c05) + One(s.c06) + One(s.c07) + One(s.c08) + One(s.c09) + One(s.c10) }
function Gap(c: Opt<Check>): seq<string> { if c.Some? && c.x.status == "fail" then [c.x.id] else [] }
function Gaps(s: Slots): seq<string> { Gap(s.c01) + Gap(s.c02) + Gap(s.c03) + Gap(s.c04) + Gap(s.c05) + Gap(s.c06) + Gap(s.c07) + Gap(s.c08) + Gap(s.c09) + Gap(s.c10) }
// Math.round(Math.min(score / maxScore, 1) * 100), as exact arithmetic.
function Readiness(score: real, max: real): int
  requires max > 0.0
{
  var ratio := if score / max < 1.0 then score / max else 1.0;
  (ratio * 100.0 + 0.5).Floor
}
function Ready(score: int, fails: int): bool { score >= 80 && fails == 0 }
function Verdict(ready: bool, score: int): string {
  if ready then "ACCEPTANCE READY" else if score >= 60 then "PARTIAL READINESS — GAPS IDENTIFIED" else "NOT READY — CRITICAL GAPS"
}

// `upper` is JavaScript toUpperCase, taken as given.
method TwinCompute(pp: J, upper: string -> string) returns (o: Result)
  ensures o.TypeFault? <==> pp.JU? || pp.JN? || (Truthy(Get(pp, "issuer_country")) && !Get(pp, "issuer_country").JS?) || ((Cred(pp) == JS("pid") || Cred(pp) == JS("qeaa") || Cred(pp) == JS("eaa")) && !Claims(pp).JO? && !Claims(pp).JA?)
  ensures o.Ok? ==> o.d.credential_type == Cred(pp) && o.d.format == Format(pp)
  ensures o.Ok? && Get(pp, "issuer_country").JS? ==> o.d.issuer_country == upper(Get(pp, "issuer_country").s)
  ensures o.Ok? && !Get(pp, "issuer_country").JS? ==> o.d.issuer_country == upper("")
  ensures o.Ok? ==> o.slots.c01 == Some(if Format(pp) == JS("sd_jwt_vc") || Format(pp) == JS("mdoc_cbor") then Check("C01", "pass", 1.0) else Check("C01", "warn", 0.0))
  ensures o.Ok? ==> o.slots.c02 == (if Cred(pp) == JS("non_qualified_eaa") then Nil else Some(if Get(pp, "sd") != JB(false) && Get(pp, "sd") != JS("false") then Check("C02", "pass", 1.0) else Check("C02", "fail", 0.0)))
  ensures o.Ok? ==> o.slots.c03 == (if Format(pp) != JS("sd_jwt_vc") && Format(pp) != JS("mdoc_cbor") then Nil else Some(if Get(pp, "pop") != JB(false) && Get(pp, "pop") != JS("false") then Check("C03", "pass", 1.0) else Check("C03", "fail", 0.0)))
  ensures o.Ok? ==> o.slots.c04 == Some(if Get(pp, "rev") != JB(false) && Get(pp, "rev") != JS("false") then Check("C04", "pass", 1.0) else Check("C04", "warn", 0.0))
  ensures o.Ok? ==> o.slots.c05 == (if Cred(pp) != JS("qeaa") then Nil else Some(if Get(pp, "accred") == JB(true) || Get(pp, "accred") == JS("true") then Check("C05", "pass", 1.0) else Check("C05", "fail", 0.0)))
  ensures o.Ok? ==> (o.slots.c06.Some? <==> Cred(pp) == JS("pid"))
  ensures o.Ok? && Cred(pp) == JS("pid") ==> o.slots.c06 == Some(if Missing(Claims(pp), ["family_name","given_name","birth_date","age_over_18","nationality","issuing_country","issuing_authority","document_number"]) == 0 then Check("C06", "pass", 1.0) else if Missing(Claims(pp), ["family_name","given_name","birth_date","age_over_18","nationality","issuing_country","issuing_authority","document_number"]) <= 2 then Check("C06", "warn", 0.5) else Check("C06", "fail", 0.0))
  ensures o.Ok? ==> (o.slots.c07.Some? <==> Cred(pp) == JS("qeaa") || Cred(pp) == JS("eaa"))
  ensures o.Ok? && (Cred(pp) == JS("qeaa") || Cred(pp) == JS("eaa")) ==> o.slots.c07 == Some(if Missing(Claims(pp), ["issuer","subject","issuanceDate","expirationDate","credentialType","attestation_type"]) == 0 then Check("C07", "pass", 1.0) else if Missing(Claims(pp), ["issuer","subject","issuanceDate","expirationDate","credentialType","attestation_type"]) == 1 then Check("C07", "warn", 0.5) else Check("C07", "fail", 0.0))
  ensures o.Ok? ==> o.slots.c08 == Some(if o.d.issuer_country in ["AT","BE","BG","CY","CZ","DE","DK","EE","ES","FI","FR","GR","HR","HU","IE","IT","LT","LU","LV","MT","NL","PL","PT","RO","SE","SI","SK"] then Check("C08", "pass", 1.0) else Check("C08", "warn", 0.0))
  ensures o.Ok? ==> o.slots.c09 == Some(Check("C09", "warn", 0.5))
  ensures o.Ok? ==> o.slots.c10 == (if Cred(pp) == JS("non_qualified_eaa") then Some(Check("C10", "warn", 0.0)) else Nil)
  ensures o.Ok? ==> o.d.check_results == Present(o.slots)
  ensures o.Ok? ==> o.score == Val(o.slots.c01) + Val(o.slots.c02) + Val(o.slots.c03) + Val(o.slots.c04) + Val(o.slots.c05) + Val(o.slots.c06) + Val(o.slots.c07) + Val(o.slots.c08) + Val(o.slots.c09) + Val(o.slots.c10)
  ensures o.Ok? ==> o.d.readiness_score == Readiness(o.score, if Cred(pp) == JS("qeaa") then 10.0 else if Cred(pp) == JS("pid") then 9.0 else 8.0)
  ensures o.Ok? ==> o.d.gaps == Gap(o.slots.c02) + Gap(o.slots.c03) + Gap(o.slots.c05) + Gap(o.slots.c06) + Gap(o.slots.c07) && o.d.fail_count == |o.d.gaps|
  ensures o.Ok? ==> (o.d.acceptance_ready <==> o.d.readiness_score >= 80 && o.d.fail_count == 0)
  ensures o.Ok? && o.d.acceptance_ready ==> o.d.verdict == "ACCEPTANCE READY"
  ensures o.Ok? && !o.d.acceptance_ready && o.d.readiness_score >= 60 ==> o.d.verdict == "PARTIAL READINESS — GAPS IDENTIFIED"
  ensures o.Ok? && !o.d.acceptance_ready && o.d.readiness_score < 60 ==> o.d.verdict == "NOT READY — CRITICAL GAPS"
{
  if pp.JU? || pp.JN? { return TypeFault; }
  var cred := Cred(pp);
  var format := Format(pp);
  var ic := Get(pp, "issuer_country");
  if Truthy(ic) && !ic.JS? { return TypeFault; }
  var country := upper(if ic.JS? then ic.s else "");
  var claims := Claims(pp);
  if (cred == JS("pid") || cred == JS("qeaa") || cred == JS("eaa")) && !claims.JO? && !claims.JA? { return TypeFault; }
  var s := Slots(
    Some(PassFail("C01", KnownFormat(format), "warn")),
    if cred != JS("non_qualified_eaa") then Some(PassFail("C02", On(Get(pp, "sd")), "fail")) else Nil,
    if KnownFormat(format) then Some(PassFail("C03", On(Get(pp, "pop")), "fail")) else Nil,
    Some(PassFail("C04", On(Get(pp, "rev")), "warn")),
    if cred == JS("qeaa") then Some(PassFail("C05", Get(pp, "accred") == JB(true) || Get(pp, "accred") == JS("true"), "fail")) else Nil,
    if cred == JS("pid") then Some(Banded("C06", Missing(claims, PidClaims), 2)) else Nil,
    if cred == JS("qeaa") || cred == JS("eaa") then Some(Banded("C07", Missing(claims, EaaClaims), 1)) else Nil,
    Some(PassFail("C08", country in EU27, "warn")),
    Some(Check("C09", "warn", 0.5)),
    if cred == JS("non_qualified_eaa") then Some(Check("C10", "warn", 0.0)) else Nil);
  var score := Score(s);
  var readiness := Readiness(score, MaxScore(cred));
  var gaps := Gaps(s);
  var ready := Ready(readiness, |gaps|);
  o := Ok(Out(ready, readiness, Verdict(ready, readiness), gaps, |gaps|, cred, format, country, Present(s)), s, score);
}

lemma ExampleScores()
  ensures Readiness(8.0, 10.0) == 80 && Readiness(6.0, 10.0) == 60 && Readiness(1.0, 8.0) == 13 && Readiness(11.0, 10.0) == 100 && Readiness(5.5, 9.0) == 61
  ensures Ready(80, 0) && !Ready(79, 0) && !Ready(80, 1)
  ensures Verdict(false, 60) == "PARTIAL READINESS — GAPS IDENTIFIED" && Verdict(false, 59) == "NOT READY — CRITICAL GAPS"
{ }
lemma ExampleBands()
  ensures Banded("C06", 2, 2).status == "warn" && Banded("C06", 3, 2).status == "fail" && Banded("C07", 1, 1).status == "warn" && Banded("C07", 2, 1).status == "fail"
  ensures MaxScore(JS("qeaa")) == 10.0 && MaxScore(JS("pid")) == 9.0 && MaxScore(JS("eaa")) == 8.0
  ensures Missing(JO([], map[]), ["a", "b"]) == 2 && Missing(JO([], map["a" := JN]), ["a", "b"]) == 1
{
  assert ["a", "b"][..1] == ["a"]; assert ["a"][..0] == [];
  assert "b" != "a" by { assert "b"[0] != "a"[0]; }
}
lemma ExampleDefaults()
  ensures !Truthy(JS("")) && !Truthy(JNum(0.0)) && !Truthy(JB(false)) && !Truthy(JN) && !Truthy(JU) && Truthy(JS("a")) && Truthy(JNum(1.0))
  ensures Or(JS(""), "eaa") == JS("eaa") && Or(JNum(0.0), "eaa") == JS("eaa") && Or(JN, "eaa") == JS("eaa") && Or(JS("pid"), "eaa") == JS("pid")
  ensures On(JNum(0.0)) && On(JN) && !On(JS("false")) && !On(JB(false))
{ }

method AssertSpec(pp: J, upper: string -> string)
{
  hide *;
  var o := TwinCompute(pp, upper);
  assert o.TypeFault? <==> pp.JU? || pp.JN? || (Truthy(Get(pp, "issuer_country")) && !Get(pp, "issuer_country").JS?) || ((Cred(pp) == JS("pid") || Cred(pp) == JS("qeaa") || Cred(pp) == JS("eaa")) && !Claims(pp).JO? && !Claims(pp).JA?);
  assert o.Ok? ==> o.d.credential_type == Cred(pp) && o.d.format == Format(pp);
  assert o.Ok? && Get(pp, "issuer_country").JS? ==> o.d.issuer_country == upper(Get(pp, "issuer_country").s);
  assert o.Ok? && !Get(pp, "issuer_country").JS? ==> o.d.issuer_country == upper("");
  assert o.Ok? ==> o.slots.c01 == Some(if Format(pp) == JS("sd_jwt_vc") || Format(pp) == JS("mdoc_cbor") then Check("C01", "pass", 1.0) else Check("C01", "warn", 0.0));
  assert o.Ok? ==> o.slots.c02 == (if Cred(pp) == JS("non_qualified_eaa") then Nil else Some(if Get(pp, "sd") != JB(false) && Get(pp, "sd") != JS("false") then Check("C02", "pass", 1.0) else Check("C02", "fail", 0.0)));
  assert o.Ok? ==> o.slots.c03 == (if Format(pp) != JS("sd_jwt_vc") && Format(pp) != JS("mdoc_cbor") then Nil else Some(if Get(pp, "pop") != JB(false) && Get(pp, "pop") != JS("false") then Check("C03", "pass", 1.0) else Check("C03", "fail", 0.0)));
  assert o.Ok? ==> o.slots.c04 == Some(if Get(pp, "rev") != JB(false) && Get(pp, "rev") != JS("false") then Check("C04", "pass", 1.0) else Check("C04", "warn", 0.0));
  assert o.Ok? ==> o.slots.c05 == (if Cred(pp) != JS("qeaa") then Nil else Some(if Get(pp, "accred") == JB(true) || Get(pp, "accred") == JS("true") then Check("C05", "pass", 1.0) else Check("C05", "fail", 0.0)));
  assert o.Ok? ==> (o.slots.c06.Some? <==> Cred(pp) == JS("pid"));
  assert o.Ok? && Cred(pp) == JS("pid") ==> o.slots.c06 == Some(if Missing(Claims(pp), ["family_name","given_name","birth_date","age_over_18","nationality","issuing_country","issuing_authority","document_number"]) == 0 then Check("C06", "pass", 1.0) else if Missing(Claims(pp), ["family_name","given_name","birth_date","age_over_18","nationality","issuing_country","issuing_authority","document_number"]) <= 2 then Check("C06", "warn", 0.5) else Check("C06", "fail", 0.0));
  assert o.Ok? ==> (o.slots.c07.Some? <==> Cred(pp) == JS("qeaa") || Cred(pp) == JS("eaa"));
  assert o.Ok? && (Cred(pp) == JS("qeaa") || Cred(pp) == JS("eaa")) ==> o.slots.c07 == Some(if Missing(Claims(pp), ["issuer","subject","issuanceDate","expirationDate","credentialType","attestation_type"]) == 0 then Check("C07", "pass", 1.0) else if Missing(Claims(pp), ["issuer","subject","issuanceDate","expirationDate","credentialType","attestation_type"]) == 1 then Check("C07", "warn", 0.5) else Check("C07", "fail", 0.0));
  assert o.Ok? ==> o.slots.c08 == Some(if o.d.issuer_country in ["AT","BE","BG","CY","CZ","DE","DK","EE","ES","FI","FR","GR","HR","HU","IE","IT","LT","LU","LV","MT","NL","PL","PT","RO","SE","SI","SK"] then Check("C08", "pass", 1.0) else Check("C08", "warn", 0.0));
  assert o.Ok? ==> o.slots.c09 == Some(Check("C09", "warn", 0.5));
  assert o.Ok? ==> o.slots.c10 == (if Cred(pp) == JS("non_qualified_eaa") then Some(Check("C10", "warn", 0.0)) else Nil);
  assert o.Ok? ==> o.d.check_results == Present(o.slots);
  assert o.Ok? ==> o.score == Val(o.slots.c01) + Val(o.slots.c02) + Val(o.slots.c03) + Val(o.slots.c04) + Val(o.slots.c05) + Val(o.slots.c06) + Val(o.slots.c07) + Val(o.slots.c08) + Val(o.slots.c09) + Val(o.slots.c10);
  assert o.Ok? ==> o.d.readiness_score == Readiness(o.score, if Cred(pp) == JS("qeaa") then 10.0 else if Cred(pp) == JS("pid") then 9.0 else 8.0);
  assert o.Ok? ==> o.d.gaps == Gap(o.slots.c02) + Gap(o.slots.c03) + Gap(o.slots.c05) + Gap(o.slots.c06) + Gap(o.slots.c07) && o.d.fail_count == |o.d.gaps|;
  assert o.Ok? ==> (o.d.acceptance_ready <==> o.d.readiness_score >= 80 && o.d.fail_count == 0);
  assert o.Ok? && o.d.acceptance_ready ==> o.d.verdict == "ACCEPTANCE READY";
  assert o.Ok? && !o.d.acceptance_ready && o.d.readiness_score >= 60 ==> o.d.verdict == "PARTIAL READINESS — GAPS IDENTIFIED";
  assert o.Ok? && !o.d.acceptance_ready && o.d.readiness_score < 60 ==> o.d.verdict == "NOT READY — CRITICAL GAPS";
}
