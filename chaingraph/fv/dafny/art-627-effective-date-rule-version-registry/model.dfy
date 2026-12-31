// Dafny model of compute() for art-627-effective-date-rule-version-registry.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// SHA-256 is the parameter H (bytes in, bytes out): every property holds for any such function. What goes
// into H is modelled: the JSON text of the canonical value (keys sorted) as the kernel's UTF-8 bytes.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MS = NS | S(s: seq<int>)
datatype MB = NB | B(b: bool)
datatype Date = Date(y: int, m: int, d: int)
datatype MD = NoD | D(dt: Date)
datatype Err = NoErr | Err(code: seq<int>, msg: seq<int>)
// One resolved parameter: its name, the five reported members and the status.
datatype PR = PR(name: seq<int>, value: J, from: J, to: J, src: J, sd: J, status: seq<int>)
datatype MP = NP | P(ps: seq<PR>)
datatype Out =
  | Throws
  | Out(status: MS, code: MS, msg: MS, std: J, filer: J, fye: J, fyb: MS, basis: MS, annual: J, interim: J, early: J,
        bindA: MB, bindI: MB, first: MS, trans: J, params: MP, asOf: MS, entryDigest: MS, citation: J, recomputed: MS, path: seq<seq<int>>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is in the BMP).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const FILERS: seq<seq<int>> := [U("large_accelerated"), U("accelerated"), U("non_accelerated"), U("smaller_reporting"),
  U("emerging_growth"), U("private"), U("non_public_business_entity")]
const MAX_SLICE_ENTRIES: int := 32
const MAX_PARAMETERS_PER_ENTRY: int := 64
const FLOAT_SENSITIVE: bool := false
const SCOPE_NOTE: seq<int> := U("This kernel is a generic effective-date and rule-version resolver. It carries no effective date, threshold, or standard of its own -- every call must supply its own {query, registry_slice} in policy_parameters. Every date, parameter value, citation and digest reported below comes entirely from the caller-supplied slice, never from anything hardcoded in this kernel. A resolved parameter value is transported verbatim and is never rounded: a value a downstream consumer treats as a float is that consumer declaration, not this one.")

// ---- Query validation ----
function QCheck(q: Opt): Err
{
  if !IsObj(q) then Err(U("QUERY_MISSING"), U("policy_parameters.query is missing or not an object"))
  else
    var fye := MemO(q, U("fiscal_year_end"));
    var fs := MemO(q, U("filer_status"));
    var fyb := MemO(q, U("fiscal_year_begin"));
    if ParseD(fye).NoD? then Err(U("QUERY_INVALID_FISCAL_YEAR_END"), U("query.fiscal_year_end ") + Q(SafeStr(fye)) + U(" is not a valid ISO calendar date — it is a DATE, never a month/day pair, because 52/53-week filers' year-ends move"))
    else if !InEnum(fs) then Err(U("QUERY_INVALID_FILER_STATUS"), U("query.filer_status ") + Q(SafeStr(fs)) + U(" is not in the closed enum {") + JoinC(FILERS) + U("}"))
    else if !NEStr(MemO(q, U("standard_id"))) then Err(U("QUERY_MISSING_STANDARD_ID"), U("query.standard_id is missing or not a non-empty string"))
    else if fyb.Some? && fyb.v != JNull && ParseD(fyb).NoD? then Err(U("QUERY_INVALID_FISCAL_YEAR_BEGIN"), U("query.fiscal_year_begin ") + Q(SafeStr(fyb)) + U(" is neither absent nor a valid ISO calendar date"))
    else if ParseD(fyb).D? && Ge(Txt(fyb), Txt(fye)) then Err(U("QUERY_INVALID_FISCAL_YEAR_BEGIN"), U("query.fiscal_year_begin must be strictly before query.fiscal_year_end"))
    else NoErr
}

// ---- Slice validation, entry by entry, all before any resolution ----
predicate Cited(c: Opt) { IsObj(c) && NEStr(MemO(c, U("clause"))) && NEStr(MemO(c, U("source"))) && NEStr(MemO(c, U("source_digest"))) && NEStr(MemO(c, U("snapshot_location"))) }
function Ent(i: int): seq<int> { U("entries[") + IntText(i) + U("]") }
function EntS(i: int, std: seq<int>): seq<int> { Ent(i) + U(" (") + Q(std) + U(")") }
function FindKey(seen: seq<(seq<int>, int)>, key: seq<int>): int decreases |seen|
{
  if |seen| == 0 then -1 else if seen[0].0 == key then seen[0].1 else FindKey(seen[1..], key)
}
// The applies_to_filer_statuses loop: closed enum, then one entry per (standard_id, filer_status).
function Filers(fl: seq<J>, k: nat, i: int, std: seq<int>, seen: seq<(seq<int>, int)>): (Err, seq<(seq<int>, int)>) decreases |fl| - k
{
  if k >= |fl| then (NoErr, seen)
  else if !InEnum(Some(fl[k])) then (Err(U("SLICE_INVALID_FILER_STATUS"), EntS(i, std) + U(" declares filer_status ") + Q(SafeStr(Some(fl[k]))) + U(", which is not in the closed enum")), seen)
  else
    var key := std + U("|") + fl[k].s;
    var at := FindKey(seen, key);
    if at >= 0 then (Err(U("SLICE_DUPLICATE_ENTRY_KEY"), U("(standard_id=") + Q(std) + U(", filer_status=") + Q(fl[k].s) + U(") is covered by ") + Ent(at) + U(" and ") + Ent(i) + U(" — a triple must resolve to EXACTLY ONE entry (build spec Sec.2.4 total resolution)")), seen)
    else Filers(fl, k + 1, i, std, seen + [(key, i)])
}
// Why one parameter version is invalid, or NS.
function PVWhy(p: J): MS
{
  if !p.JObj? then S(U("not an object"))
  else if Mem(p, U("value")).None? then S(U("missing `value`"))
  else if ParseD(Mem(p, U("effective_from"))).NoD? then S(U("effective_from is not a valid ISO date"))
  else if Mem(p, U("effective_to")) != Some(JNull) && ParseD(Mem(p, U("effective_to"))).NoD? then S(U("effective_to is neither null nor a valid ISO date"))
  else if Mem(p, U("effective_to")) != Some(JNull) && Ge(Txt(Mem(p, U("effective_from"))), Txt(Mem(p, U("effective_to")))) then S(U("effective_from is not strictly before effective_to"))
  else if !NEStr(Mem(p, U("source"))) then S(U("missing non-empty `source`"))
  else if !NEStr(Mem(p, U("source_digest"))) then S(U("missing non-empty `source_digest`"))
  else NS
}
function FirstBadVersion(vs: seq<J>, k: nat): (int, seq<int>) decreases |vs| - k
{
  if k >= |vs| then (-1, []) else if PVWhy(vs[k]).S? then (k, PVWhy(vs[k]).s) else FirstBadVersion(vs, k + 1)
}
function EndOf(v: J): seq<int> { if Mem(v, U("effective_to")) == Some(JNull) then U("9999-12-31") else Txt(Mem(v, U("effective_to"))) }
predicate Overlaps(a: J, b: J) { LexLess(Txt(Mem(a, U("effective_from"))), EndOf(b)) && LexLess(Txt(Mem(b, U("effective_from"))), EndOf(a)) }
// The first overlapping pair (a, b), a < b, in the kernel's loop order, or (-1, -1).
function OvPair(vs: seq<J>, a: nat, b: nat): (int, int) decreases |vs| - a, |vs| - b
{
  if a >= |vs| then (-1, -1)
  else if b >= |vs| then OvPair(vs, a + 1, a + 2)
  else if Overlaps(vs[a], vs[b]) then (a, b) else OvPair(vs, a, b + 1)
}
function Win(v: J): seq<int> { U("[") + Txt(Mem(v, U("effective_from"))) + U(", ") + (if Mem(v, U("effective_to")) == Some(JNull) then U("open") else Txt(Mem(v, U("effective_to")))) + U(")") }
function Params(ps: seq<(seq<int>, J)>, k: nat, i: int, std: seq<int>): Err decreases |ps| - k
{
  if k >= |ps| then NoErr
  else
    var name := ps[k].0;
    var vs := ps[k].1;
    var pre := EntS(i, std) + U(" parameter ") + Q(name);
    if !(vs.JArr? && |vs.a| > 0) then Err(U("SLICE_INVALID_PARAMETER"), pre + U(" is not a non-empty array of versions — a parameter is ALWAYS (value, effective_from, effective_to, source, source_digest), never a bare number"))
    else
      var bad := FirstBadVersion(vs.a, 0);
      if bad.0 >= 0 then Err(U("SLICE_INVALID_PARAMETER"), pre + U(" version[") + IntText(bad.0) + U("]: ") + bad.1)
      else
        var ov := OvPair(vs.a, 0, 1);
        if 0 <= ov.0 < |vs.a| && 0 <= ov.1 < |vs.a| then Err(U("SLICE_PARAMETER_WINDOWS_OVERLAP"), pre + U(": versions[") + IntText(ov.0) + U("] ") + Win(vs.a[ov.0]) + U(" overlaps versions[") + IntText(ov.1) + U("] ") + Win(vs.a[ov.1]) + U(" — non-overlap is ASSERTED, never assumed (build spec Sec.2.4)"))
        else Params(ps, k + 1, i, std)
}
function Entry(e: J, i: int, seen: seq<(seq<int>, int)>): (Err, seq<(seq<int>, int)>)
{
  if !e.JObj? then (Err(U("SLICE_INVALID_ENTRY"), Ent(i) + U(" is not an object")), seen)
  else if !NEStr(Mem(e, U("standard_id"))) then (Err(U("SLICE_INVALID_ENTRY"), Ent(i) + U(" missing a non-empty string standard_id")), seen)
  else
    var std := Txt(Mem(e, U("standard_id")));
    var ap := Mem(e, U("applies_to_filer_statuses"));
    if !Cited(Mem(e, U("citation"))) then (Err(U("SLICE_UNCITED_ENTRY"), EntS(i, std) + U(" carries no valid citation {clause, source, source_digest, snapshot_location} — an entry with no digest is REJECTED, never warned about (build spec Sec.2.2)")), seen)
    else if !(ap.Some? && ap.v.JArr? && |ap.v.a| > 0) then (Err(U("SLICE_INVALID_ENTRY"), EntS(i, std) + U(" missing a non-empty applies_to_filer_statuses array")), seen)
    else
      var f := Filers(ap.v.a, 0, i, std, seen);
      var interim := Mem(e, U("effective_for_interim_periods_beginning"));
      var ps := Mem(e, U("parameter_set"));
      if f.0.Err? then f
      else if ParseD(Mem(e, U("effective_for_annual_periods_beginning"))).NoD? then (Err(U("SLICE_INVALID_ENTRY"), EntS(i, std) + U(" effective_for_annual_periods_beginning is not a valid ISO date")), f.1)
      else if interim != Some(JNull) && ParseD(interim).NoD? then (Err(U("SLICE_INVALID_ENTRY"), EntS(i, std) + U(" effective_for_interim_periods_beginning is neither null nor a valid ISO date")), f.1)
      else if !(Mem(e, U("early_adoption_permitted")).Some? && Mem(e, U("early_adoption_permitted")).v.JBool?) then (Err(U("SLICE_INVALID_ENTRY"), EntS(i, std) + U(" early_adoption_permitted must be a boolean")), f.1)
      else if !NEStr(Mem(e, U("transition_method"))) then (Err(U("SLICE_INVALID_ENTRY"), EntS(i, std) + U(" missing a non-empty transition_method")), f.1)
      else if !IsObj(ps) then (Err(U("SLICE_INVALID_ENTRY"), EntS(i, std) + U(" parameter_set must be an object mapping parameter name to a version array")), f.1)
      else if |ps.v.o| > MAX_PARAMETERS_PER_ENTRY then (Err(U("SLICE_MAX_PARAMETERS_EXCEEDED"), EntS(i, std) + U(" declares ") + IntText(|ps.v.o|) + U(" parameters, exceeds max_parameters_per_entry=") + IntText(MAX_PARAMETERS_PER_ENTRY)), f.1)
      else (Params(ps.v.o, 0, i, std), f.1)
}
function Entries(es: seq<J>, i: nat, seen: seq<(seq<int>, int)>): Err decreases |es| - i
{
  if i >= |es| then NoErr else var r := Entry(es[i], i, seen); if r.0.Err? then r.0 else Entries(es, i + 1, r.1)
}
function SCheck(sl: Opt): Err
{
  if !IsObj(sl) then Err(U("SLICE_MISSING"), U("policy_parameters.registry_slice is missing or not an object"))
  else
    var es := MemO(sl, U("entries"));
    if !(es.Some? && es.v.JArr?) then Err(U("SLICE_MISSING_ENTRIES"), U("registry_slice.entries is missing or not an array"))
    else if |es.v.a| == 0 then Err(U("SLICE_MISSING_ENTRIES"), U("registry_slice.entries is empty"))
    else if |es.v.a| > MAX_SLICE_ENTRIES then Err(U("SLICE_MAX_ENTRIES_EXCEEDED"), U("registry_slice carries ") + IntText(|es.v.a|) + U(" entries, exceeds max_slice_entries=") + IntText(MAX_SLICE_ENTRIES) + U(" (build spec Sec.2.3 bound, declared and enforced)"))
    else Entries(es.v.a, 0, [])
}

// ---- Digests: H over the UTF-8 bytes of the canonical JSON text, written as lower-case hex ----
function DropKey(ps: seq<(seq<int>, J)>, key: seq<int>): seq<(seq<int>, J)> decreases |ps|
{
  if |ps| == 0 then [] else (if ps[0].0 == key then [] else [ps[0]]) + DropKey(ps[1..], key)
}
function HexOf(bs: seq<int>): seq<int> decreases |bs| { if |bs| == 0 then [] else [HexDigit((bs[0] / 16) % 16), HexDigit(bs[0] % 16)] + HexOf(bs[1..]) }
function Digest(v: J, H: seq<int> -> seq<int>): seq<int> { HexOf(H(Utf8(Text(Canon(v))))) }
function SliceDigest(sl: J, H: seq<int> -> seq<int>): seq<int> { Digest(if sl.JObj? then JObj(DropKey(sl.o, U("registry_digest"))) else sl, H) }
// toLowerCase() on A to Z (no other character lower-cases to a hex digit).
function Lower(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i] + 32 else s[i]) }

// ---- Resolution ----
function FindEntry(es: seq<J>, std: J, fs: J, i: nat): int decreases |es| - i
{
  if i >= |es| then -1
  else if Mem(es[i], U("standard_id")) == Some(std) && Mem(es[i], U("applies_to_filer_statuses")).Some?
          && Mem(es[i], U("applies_to_filer_statuses")).v.JArr? && fs in Mem(es[i], U("applies_to_filer_statuses")).v.a then i
  else FindEntry(es, std, fs, i + 1)
}
function FirstB(endD: Date, beginD: Date, ann: seq<int>, k: int): MS decreases 201 - k
{
  if k > 200 then NS else if Ge(Fmt(AddYears(beginD, k)), ann) then S(Fmt(AddYears(endD, k))) else FirstB(endD, beginD, ann, k + 1)
}
predicate InWin(v: J, asOf: seq<int>) { Ge(asOf, Txt(Mem(v, U("effective_from")))) && (Mem(v, U("effective_to")) == Some(JNull) || LexLess(asOf, Txt(Mem(v, U("effective_to"))))) }
function Matching(vs: seq<J>, asOf: seq<int>): seq<J> decreases |vs| { if |vs| == 0 then [] else (if InWin(vs[0], asOf) then [vs[0]] else []) + Matching(vs[1..], asOf) }
function ResolveOne(name: seq<int>, vs: J, asOf: seq<int>): PR
{
  var m := Matching(if vs.JArr? then vs.a else [], asOf);
  if |m| == 1 then PR(name, OJ(Mem(m[0], U("value"))), OJ(Mem(m[0], U("effective_from"))), OJ(Mem(m[0], U("effective_to"))), OJ(Mem(m[0], U("source"))), OJ(Mem(m[0], U("source_digest"))), U("IN_FORCE"))
  else PR(name, JNull, JNull, JNull, JNull, JNull, if |m| == 0 then U("NO_VERSION_IN_FORCE") else U("AMBIGUOUS_MULTIPLE_VERSIONS_IN_FORCE"))
}
function ResolveAll(ps: seq<(seq<int>, J)>, asOf: seq<int>): seq<PR>
{
  var srt := SortKeys(ps);
  seq(|srt|, i requires 0 <= i < |srt| => ResolveOne(srt[i].0, srt[i].1, asOf))
}
function Cmp(b: bool): seq<int> { if b then U(">=") else U("<") }
function NullOut(code: seq<int>, msg: seq<int>, std: J, filer: J, fye: J, rec: MS, path: seq<seq<int>>): Out
{
  Out(NS, S(code), S(msg), std, filer, fye, NS, NS, JNull, JNull, JNull, NB, NB, NS, JNull, NP, NS, NS, JNull, rec, path)
}

opaque function Compute(pp: Opt, H: seq<int> -> seq<int>): Out
{
  var p := if pp.Some? && !Falsy(pp.v) then pp.v else JObj([]);
  var q := Mem(p, U("query"));
  var sl := Mem(p, U("registry_slice"));
  var qc := QCheck(q);
  if qc.Err? then NullOut(qc.code, qc.msg, JNull, JNull, JNull, NS, [])
  else
    var std := OJ(MemO(q, U("standard_id")));
    var fs := OJ(MemO(q, U("filer_status")));
    var fye := OJ(MemO(q, U("fiscal_year_end")));
    var sc := SCheck(sl);
    var p1 := [U("query_validated")];
    if sc.Err? then NullOut(sc.code, sc.msg, std, fs, fye, NS, p1)
    else
      var es := MemO(sl, U("entries")).v.a;
      var p2 := p1 + [U("slice_validated:") + IntText(|es|) + U("_entries")];
      var rec := SliceDigest(sl.v, H);
      var dd := MemO(sl, U("registry_digest"));
      if !(dd.Some? && dd.v.JStr? && Lower(dd.v.s) == rec) then
        NullOut(U("SLICE_DIGEST_MISMATCH"), U("declared registry_digest ") + Q(SafeStr(dd)) + U(" does not match the digest ") + Q(rec) + U(" recomputed over the slice's own bytes"), std, fs, fye, S(rec), p2)
      else
        var p3 := p2 + [U("slice_digest_verified")];
        var qb := MemO(q, U("fiscal_year_begin"));
        var fyb := if ParseD(qb).D? then Txt(qb) else Fmt(AddDay(AddYears(ParseD(MemO(q, U("fiscal_year_end"))).dt, -1)));
        var basis := if ParseD(qb).D? then U("declared") else U("inferred_prior_year_plus_one_day");
        var at := FindEntry(es, std, fs, 0);
        if !(0 <= at < |es|) then
          Out(S(U("NO_BINDING_ENTRY")), NS, S(U("no entry in this registry_slice covers (standard_id=") + Q(Txt(Some(std))) + U(", filer_status=") + Q(Txt(Some(fs))) + U(") — this is an explicit NO_BINDING_ENTRY, never a silent undefined")),
              std, fs, fye, S(fyb), S(basis), JNull, JNull, JNull, NB, NB, NS, JNull, NP, NS, NS, JNull, S(rec), p3 + [U("no_entry_for_triple")])
        else
          var e := es[at];
          var ann := Txt(Mem(e, U("effective_for_annual_periods_beginning")));
          var interim := OJ(Mem(e, U("effective_for_interim_periods_beginning")));
          var bA := Ge(fyb, ann);
          var bI := if interim == JNull then false else Ge(fyb, Txt(Some(interim)));
          var p4 := p3 + [U("entry_matched:") + Txt(Mem(e, U("standard_id"))) + U(":") + Txt(Some(fs)),
            U("annual_binding_compared:") + fyb + Cmp(bA) + ann,
            U("interim_binding_compared:") + (if interim == JNull then U("no_interim_effective_date") else fyb + Cmp(bI) + Txt(Some(interim)))];
          var bd := ParseD(Some(JStr(fyb)));
          if bd.NoD? then Throws
          else
            var first := FirstB(ParseD(MemO(q, U("fiscal_year_end"))).dt, bd.dt, ann, -200);
            var p5 := p4 + [U("first_binding_period_end:") + (if first.NS? then U("outside_search_span") else first.s), U("parameter_set_resolved_as_of:") + fyb];
            var psv := OJ(Mem(e, U("parameter_set")));
            Out(S(U("RESOLVED")), NS, NS, OJ(Mem(e, U("standard_id"))), fs, fye, S(fyb), S(basis), OJ(Mem(e, U("effective_for_annual_periods_beginning"))), interim,
                OJ(Mem(e, U("early_adoption_permitted"))), B(bA), B(bI), first, OJ(Mem(e, U("transition_method"))),
                P(ResolveAll(if psv.JObj? then psv.o else [], fyb)), S(fyb), S(Digest(e, H)), OJ(Mem(e, U("citation"))), S(rec), p5)
}

method TwinCompute(pp: Opt, H: seq<int> -> seq<int>) returns (o: Out)
  ensures o.Throws? <==> Resolved(pp, H) && ParseD(Some(JStr(SpBegin(pp)))) == NoD
  ensures o.Out? ==> o.code == (if QBad(pp) then S(SpQErr(SpQ(pp)).code) else if SBad(pp) then S(SpSErr(SpSl(pp)).code) else if DBad(pp, H) then S(U("SLICE_DIGEST_MISMATCH")) else NS)
  ensures o.Out? ==> o.msg == (if QBad(pp) then S(SpQErr(SpQ(pp)).msg) else if SBad(pp) then S(SpSErr(SpSl(pp)).msg) else if DBad(pp, H) then S(U("declared registry_digest ") + (U("\"") + SafeStr(MemO(SpSl(pp), U("registry_digest"))) + U("\"")) + U(" does not match the digest ") + (U("\"") + SpRec(pp, H) + U("\"")) + U(" recomputed over the slice's own bytes")) else if NoEntry(pp, H) then S(U("no entry in this registry_slice covers (standard_id=") + (U("\"") + Txt(QF(pp, "standard_id")) + U("\"")) + U(", filer_status=") + (U("\"") + Txt(QF(pp, "filer_status")) + U("\"")) + U(") — this is an explicit NO_BINDING_ENTRY, never a silent undefined")) else NS)
  ensures o.Out? ==> o.status == (if Resolved(pp, H) then S(U("RESOLVED")) else if NoEntry(pp, H) then S(U("NO_BINDING_ENTRY")) else NS)
  ensures o.Out? ==> o.std == (if QBad(pp) then JNull else OJ(QF(pp, "standard_id"))) && o.filer == (if QBad(pp) then JNull else OJ(QF(pp, "filer_status"))) && o.fye == (if QBad(pp) then JNull else OJ(QF(pp, "fiscal_year_end")))
  ensures o.Out? ==> o.recomputed == (if QBad(pp) || SBad(pp) then NS else S(SpRec(pp, H)))
  ensures o.Out? ==> o.fyb == (if Passed(pp, H) then S(SpBegin(pp)) else NS) && o.basis == (if !Passed(pp, H) then NS else if SpDate(QF(pp, "fiscal_year_begin")) then S(U("declared")) else S(U("inferred_prior_year_plus_one_day")))
  ensures o.Out? ==> o.annual == (if Resolved(pp, H) then HF(pp, "effective_for_annual_periods_beginning") else JNull) && o.interim == (if Resolved(pp, H) then HF(pp, "effective_for_interim_periods_beginning") else JNull)
  ensures o.Out? ==> o.early == (if Resolved(pp, H) then HF(pp, "early_adoption_permitted") else JNull) && o.trans == (if Resolved(pp, H) then HF(pp, "transition_method") else JNull) && o.citation == (if Resolved(pp, H) then HF(pp, "citation") else JNull)
  ensures o.Out? ==> o.bindA == (if Resolved(pp, H) then B(!LexLess(SpBegin(pp), Txt(Some(HF(pp, "effective_for_annual_periods_beginning"))))) else NB)
  ensures o.Out? ==> o.bindI == (if Resolved(pp, H) then B(HF(pp, "effective_for_interim_periods_beginning") != JNull && !LexLess(SpBegin(pp), Txt(Some(HF(pp, "effective_for_interim_periods_beginning"))))) else NB)
  ensures o.Out? ==> o.first == (if Resolved(pp, H) then SpFirst(pp, -200) else NS)
  ensures o.Out? ==> o.params == (if Resolved(pp, H) then P(seq(|PSet(pp)|, i requires 0 <= i < |PSet(pp)| => SpPR(PSet(pp)[i].0, PSet(pp)[i].1, SpBegin(pp)))) else NP)
  ensures o.Out? ==> o.asOf == (if Resolved(pp, H) then S(SpBegin(pp)) else NS) && o.entryDigest == (if Resolved(pp, H) then S(SpHex(H(Utf8(Text(Canon(Hit(pp))))))) else NS)
  ensures o.Out? ==> o.path == (if QBad(pp) then [] else [U("query_validated")] + (if SBad(pp) then [] else [U("slice_validated:") + IntText(|SpEs(SpSl(pp))|) + U("_entries")] + (if DBad(pp, H) then [] else [U("slice_digest_verified")] + (if NoEntry(pp, H) then [U("no_entry_for_triple")] else [U("entry_matched:") + Txt(QF(pp, "standard_id")) + U(":") + Txt(QF(pp, "filer_status")), U("annual_binding_compared:") + SpBegin(pp) + Ord(o.bindA == B(true)) + Txt(Some(HF(pp, "effective_for_annual_periods_beginning"))), U("interim_binding_compared:") + (if HF(pp, "effective_for_interim_periods_beginning") == JNull then U("no_interim_effective_date") else SpBegin(pp) + Ord(o.bindI == B(true)) + Txt(Some(HF(pp, "effective_for_interim_periods_beginning")))), U("first_binding_period_end:") + (if o.first.NS? then U("outside_search_span") else o.first.s), U("parameter_set_resolved_as_of:") + SpBegin(pp)]))))
{
  o := Compute(pp, H);
  reveal Compute();
  AllEq(pp, H);
}
method TwinComputeFull(pp: Opt, H: seq<int> -> seq<int>) returns (o: Out)
{
  o := TwinCompute(pp, H);
}

method AssertSpec(pp: Opt, H: seq<int> -> seq<int>)
{
  var o := TwinCompute(pp, H);
  assert o.Throws? <==> Resolved(pp, H) && ParseD(Some(JStr(SpBegin(pp)))) == NoD;
  assert o.Out? ==> o.code == (if QBad(pp) then S(SpQErr(SpQ(pp)).code) else if SBad(pp) then S(SpSErr(SpSl(pp)).code) else if DBad(pp, H) then S(U("SLICE_DIGEST_MISMATCH")) else NS);
  assert o.Out? ==> o.msg == (if QBad(pp) then S(SpQErr(SpQ(pp)).msg) else if SBad(pp) then S(SpSErr(SpSl(pp)).msg) else if DBad(pp, H) then S(U("declared registry_digest ") + (U("\"") + SafeStr(MemO(SpSl(pp), U("registry_digest"))) + U("\"")) + U(" does not match the digest ") + (U("\"") + SpRec(pp, H) + U("\"")) + U(" recomputed over the slice's own bytes")) else if NoEntry(pp, H) then S(U("no entry in this registry_slice covers (standard_id=") + (U("\"") + Txt(QF(pp, "standard_id")) + U("\"")) + U(", filer_status=") + (U("\"") + Txt(QF(pp, "filer_status")) + U("\"")) + U(") — this is an explicit NO_BINDING_ENTRY, never a silent undefined")) else NS);
  assert o.Out? ==> o.status == (if Resolved(pp, H) then S(U("RESOLVED")) else if NoEntry(pp, H) then S(U("NO_BINDING_ENTRY")) else NS);
  assert o.Out? ==> o.std == (if QBad(pp) then JNull else OJ(QF(pp, "standard_id"))) && o.filer == (if QBad(pp) then JNull else OJ(QF(pp, "filer_status"))) && o.fye == (if QBad(pp) then JNull else OJ(QF(pp, "fiscal_year_end")));
  assert o.Out? ==> o.recomputed == (if QBad(pp) || SBad(pp) then NS else S(SpRec(pp, H)));
  assert o.Out? ==> o.fyb == (if Passed(pp, H) then S(SpBegin(pp)) else NS) && o.basis == (if !Passed(pp, H) then NS else if SpDate(QF(pp, "fiscal_year_begin")) then S(U("declared")) else S(U("inferred_prior_year_plus_one_day")));
  assert o.Out? ==> o.annual == (if Resolved(pp, H) then HF(pp, "effective_for_annual_periods_beginning") else JNull) && o.interim == (if Resolved(pp, H) then HF(pp, "effective_for_interim_periods_beginning") else JNull);
  assert o.Out? ==> o.early == (if Resolved(pp, H) then HF(pp, "early_adoption_permitted") else JNull) && o.trans == (if Resolved(pp, H) then HF(pp, "transition_method") else JNull) && o.citation == (if Resolved(pp, H) then HF(pp, "citation") else JNull);
  assert o.Out? ==> o.bindA == (if Resolved(pp, H) then B(!LexLess(SpBegin(pp), Txt(Some(HF(pp, "effective_for_annual_periods_beginning"))))) else NB);
  assert o.Out? ==> o.bindI == (if Resolved(pp, H) then B(HF(pp, "effective_for_interim_periods_beginning") != JNull && !LexLess(SpBegin(pp), Txt(Some(HF(pp, "effective_for_interim_periods_beginning"))))) else NB);
  assert o.Out? ==> o.first == (if Resolved(pp, H) then SpFirst(pp, -200) else NS);
  assert o.Out? ==> o.params == (if Resolved(pp, H) then P(seq(|PSet(pp)|, i requires 0 <= i < |PSet(pp)| => SpPR(PSet(pp)[i].0, PSet(pp)[i].1, SpBegin(pp)))) else NP);
  assert o.Out? ==> o.asOf == (if Resolved(pp, H) then S(SpBegin(pp)) else NS) && o.entryDigest == (if Resolved(pp, H) then S(SpHex(H(Utf8(Text(Canon(Hit(pp))))))) else NS);
  assert o.Out? ==> o.path == (if QBad(pp) then [] else [U("query_validated")] + (if SBad(pp) then [] else [U("slice_validated:") + IntText(|SpEs(SpSl(pp))|) + U("_entries")] + (if DBad(pp, H) then [] else [U("slice_digest_verified")] + (if NoEntry(pp, H) then [U("no_entry_for_triple")] else [U("entry_matched:") + Txt(QF(pp, "standard_id")) + U(":") + Txt(QF(pp, "filer_status")), U("annual_binding_compared:") + SpBegin(pp) + Ord(o.bindA == B(true)) + Txt(Some(HF(pp, "effective_for_annual_periods_beginning"))), U("interim_binding_compared:") + (if HF(pp, "effective_for_interim_periods_beginning") == JNull then U("no_interim_effective_date") else SpBegin(pp) + Ord(o.bindI == B(true)) + Txt(Some(HF(pp, "effective_for_interim_periods_beginning")))), U("first_binding_period_end:") + (if o.first.NS? then U("outside_search_span") else o.first.s), U("parameter_set_resolved_as_of:") + SpBegin(pp)]))));
}

// ==== Witness lemmas ====
lemma WitnessDates()
  ensures ParseD(Some(JStr(U("2024-02-29")))) == D(Date(2024, 2, 29)) && ParseD(Some(JStr(U("2023-02-29")))) == NoD && ParseD(Some(JStr(U("2023-1-01")))) == NoD
  ensures Fmt(AddDay(AddYears(Date(2024, 2, 29), -1))) == U("2023-03-01") && Fmt(AddDay(AddYears(Date(0, 6, 15), -1))) == U("00-1-06-16") && Fmt(Date(12, 1, 1)) == U("0012-01-01")
{
  assert U("2024-02-29") == [50, 48, 50, 52, 45, 48, 50, 45, 50, 57];
  assert U("2023-02-29") == [50, 48, 50, 51, 45, 48, 50, 45, 50, 57];
  assert U("2023-03-01") == [50, 48, 50, 51, 45, 48, 51, 45, 48, 49];
  assert U("00-1-06-16") == [48, 48, 45, 49, 45, 48, 54, 45, 49, 54];
  assert U("0012-01-01") == [48, 48, 49, 50, 45, 48, 49, 45, 48, 49];
  assert DecStr(2023) == [50, 48, 50, 51];
  assert DecStr(12) == [49, 50];
}
lemma WitnessWindows()
  ensures SpOverlap(JObj([(U("effective_from"), JStr(U("2024-01-01"))), (U("effective_to"), JStr(U("2024-06-02")))]), JObj([(U("effective_from"), JStr(U("2024-06-01"))), (U("effective_to"), JNull)]))
  ensures !SpOverlap(JObj([(U("effective_from"), JStr(U("2024-01-01"))), (U("effective_to"), JStr(U("2024-06-01")))]), JObj([(U("effective_from"), JStr(U("2024-06-01"))), (U("effective_to"), JNull)]))
  ensures SpWhy(JObj([(U("effective_from"), JStr(U("2024-01-01")))])) == U("missing `value`")
{
  assert U("2024-01-01") == [50, 48, 50, 52, 45, 48, 49, 45, 48, 49];
  assert U("2024-06-01") == [50, 48, 50, 52, 45, 48, 54, 45, 48, 49];
  assert U("2024-06-02") == [50, 48, 50, 52, 45, 48, 54, 45, 48, 50];
  assert U("9999-12-31") == [57, 57, 57, 57, 45, 49, 50, 45, 51, 49];
  assert U("effective_to") != U("effective_from") && U("value") != U("effective_from");
}

// ==== Specification helpers, written apart from the model's functions ====
function SpPP(pp: Opt): J { if pp.None? || pp.v == JNull || pp.v == JBool(false) || pp.v == JNum(0.0) || pp.v == JStr([]) then JObj([]) else pp.v }
function SpQ(pp: Opt): Opt { Mem(SpPP(pp), U("query")) }
function SpSl(pp: Opt): Opt { Mem(SpPP(pp), U("registry_slice")) }
function QF(pp: Opt, k: string): Opt { MemO(SpQ(pp), U(k)) }
predicate SpDate(x: Opt) { ParseD(x) != NoD }
// The query check, in the kernel's order.
function SpQErr(q: Opt): Err
{
  var fye := MemO(q, U("fiscal_year_end"));
  var fs := MemO(q, U("filer_status"));
  var fyb := MemO(q, U("fiscal_year_begin"));
  if !(q.Some? && q.v.JObj?) then Err(U("QUERY_MISSING"), U("policy_parameters.query is missing or not an object"))
  else if !SpDate(fye) then Err(U("QUERY_INVALID_FISCAL_YEAR_END"), U("query.fiscal_year_end ") + (U("\"") + SafeStr(fye) + U("\"")) + U(" is not a valid ISO calendar date — it is a DATE, never a month/day pair, because 52/53-week filers' year-ends move"))
  else if !(fs.Some? && fs.v.JStr? && fs.v.s in FILERS) then Err(U("QUERY_INVALID_FILER_STATUS"), U("query.filer_status ") + (U("\"") + SafeStr(fs) + U("\"")) + U(" is not in the closed enum {") + JoinC(FILERS) + U("}"))
  else if !(MemO(q, U("standard_id")).Some? && MemO(q, U("standard_id")).v.JStr? && MemO(q, U("standard_id")).v.s != []) then Err(U("QUERY_MISSING_STANDARD_ID"), U("query.standard_id is missing or not a non-empty string"))
  else if fyb != None && fyb != Some(JNull) && !SpDate(fyb) then Err(U("QUERY_INVALID_FISCAL_YEAR_BEGIN"), U("query.fiscal_year_begin ") + (U("\"") + SafeStr(fyb) + U("\"")) + U(" is neither absent nor a valid ISO calendar date"))
  else if SpDate(fyb) && !LexLess(fyb.v.s, fye.v.s) then Err(U("QUERY_INVALID_FISCAL_YEAR_BEGIN"), U("query.fiscal_year_begin must be strictly before query.fiscal_year_end"))
  else NoErr
}
function SpE(i: int): seq<int> { U("entries[") + IntText(i) + U("]") }
function SpES(i: int, e: J): seq<int> { SpE(i) + U(" (") + (U("\"") + Txt(Mem(e, U("standard_id"))) + U("\"")) + U(")") }
predicate SpCited(c: Opt) {
  c.Some? && c.v.JObj? && (forall k | k in [U("clause"), U("source"), U("source_digest"), U("snapshot_location")] :: Mem(c.v, k).Some? && Mem(c.v, k).v.JStr? && |Mem(c.v, k).v.s| > 0)
}
// The first index that a (standard_id|filer_status) key was given, or -1.
function SpSeen(seen: seq<(seq<int>, int)>, key: seq<int>): int decreases |seen| { if seen == [] then -1 else if seen[0].0 == key then seen[0].1 else SpSeen(seen[1..], key) }
function SpFilers(fl: seq<J>, i: int, e: J, seen: seq<(seq<int>, int)>): (Err, seq<(seq<int>, int)>) decreases |fl|
{
  if fl == [] then (NoErr, seen)
  else if !(fl[0].JStr? && fl[0].s in FILERS) then (Err(U("SLICE_INVALID_FILER_STATUS"), SpES(i, e) + U(" declares filer_status ") + (U("\"") + SafeStr(Some(fl[0])) + U("\"")) + U(", which is not in the closed enum")), seen)
  else if SpSeen(seen, Txt(Mem(e, U("standard_id"))) + U("|") + fl[0].s) >= 0 then
    (Err(U("SLICE_DUPLICATE_ENTRY_KEY"), U("(standard_id=") + (U("\"") + Txt(Mem(e, U("standard_id"))) + U("\"")) + U(", filer_status=") + (U("\"") + fl[0].s + U("\"")) + U(") is covered by ") + SpE(SpSeen(seen, Txt(Mem(e, U("standard_id"))) + U("|") + fl[0].s)) + U(" and ") + SpE(i) + U(" — a triple must resolve to EXACTLY ONE entry (build spec Sec.2.4 total resolution)")), seen)
  else SpFilers(fl[1..], i, e, seen + [(Txt(Mem(e, U("standard_id"))) + U("|") + fl[0].s, i)])
}
function SpWhy(p: J): seq<int>
{
  var to := Mem(p, U("effective_to"));
  if !p.JObj? then U("not an object")
  else if Mem(p, U("value")) == None then U("missing `value`")
  else if !SpDate(Mem(p, U("effective_from"))) then U("effective_from is not a valid ISO date")
  else if to != Some(JNull) && !SpDate(to) then U("effective_to is neither null nor a valid ISO date")
  else if to != Some(JNull) && !LexLess(Mem(p, U("effective_from")).v.s, to.v.s) then U("effective_from is not strictly before effective_to")
  else if !NEStr(Mem(p, U("source"))) then U("missing non-empty `source`")
  else if !NEStr(Mem(p, U("source_digest"))) then U("missing non-empty `source_digest`")
  else []
}
function SpBad(vs: seq<J>, k: nat): int decreases |vs| - k { if k >= |vs| then -1 else if SpWhy(vs[k]) != [] then k else SpBad(vs, k + 1) }
function SpEnd(v: J): seq<int> { if Mem(v, U("effective_to")) == Some(JNull) then U("9999-12-31") else Txt(Mem(v, U("effective_to"))) }
predicate SpOverlap(a: J, b: J) { LexLess(Txt(Mem(a, U("effective_from"))), SpEnd(b)) && LexLess(Txt(Mem(b, U("effective_from"))), SpEnd(a)) }
// The first pair (a, b) with a < b whose windows overlap, a first, then b.
function SpPair(vs: seq<J>, a: nat, b: nat): (int, int) decreases |vs| - a, |vs| - b
{
  if a >= |vs| then (-1, -1) else if b < |vs| && SpOverlap(vs[a], vs[b]) then (a, b) else if b < |vs| then SpPair(vs, a, b + 1) else SpPair(vs, a + 1, a + 2)
}
function SpWin(v: J): seq<int> { U("[") + Txt(Mem(v, U("effective_from"))) + U(", ") + (if Mem(v, U("effective_to")) == Some(JNull) then U("open") else Txt(Mem(v, U("effective_to")))) + U(")") }
function SpParams(ps: seq<(seq<int>, J)>, i: int, e: J): Err decreases |ps|
{
  if ps == [] then NoErr
  else
    var vs := ps[0].1;
    var pre := SpES(i, e) + U(" parameter ") + (U("\"") + ps[0].0 + U("\""));
    if !vs.JArr? || vs.a == [] then Err(U("SLICE_INVALID_PARAMETER"), pre + U(" is not a non-empty array of versions — a parameter is ALWAYS (value, effective_from, effective_to, source, source_digest), never a bare number"))
    else if 0 <= SpBad(vs.a, 0) < |vs.a| then Err(U("SLICE_INVALID_PARAMETER"), pre + U(" version[") + IntText(SpBad(vs.a, 0)) + U("]: ") + SpWhy(vs.a[SpBad(vs.a, 0)]))
    else if 0 <= SpPair(vs.a, 0, 1).0 < |vs.a| && 0 <= SpPair(vs.a, 0, 1).1 < |vs.a| then
      Err(U("SLICE_PARAMETER_WINDOWS_OVERLAP"), pre + U(": versions[") + IntText(SpPair(vs.a, 0, 1).0) + U("] ") + SpWin(vs.a[SpPair(vs.a, 0, 1).0]) + U(" overlaps versions[") + IntText(SpPair(vs.a, 0, 1).1) + U("] ") + SpWin(vs.a[SpPair(vs.a, 0, 1).1]) + U(" — non-overlap is ASSERTED, never assumed (build spec Sec.2.4)"))
    else SpParams(ps[1..], i, e)
}
function SpInvalid(i: int, e: J, t: string): Err { Err(U("SLICE_INVALID_ENTRY"), SpES(i, e) + U(t)) }
function SpEntry(e: J, i: int, seen: seq<(seq<int>, int)>): (Err, seq<(seq<int>, int)>)
{
  var ap := Mem(e, U("applies_to_filer_statuses"));
  var ps := Mem(e, U("parameter_set"));
  if !e.JObj? then (Err(U("SLICE_INVALID_ENTRY"), SpE(i) + U(" is not an object")), seen)
  else if !NEStr(Mem(e, U("standard_id"))) then (Err(U("SLICE_INVALID_ENTRY"), SpE(i) + U(" missing a non-empty string standard_id")), seen)
  else if !SpCited(Mem(e, U("citation"))) then (Err(U("SLICE_UNCITED_ENTRY"), SpES(i, e) + U(" carries no valid citation {clause, source, source_digest, snapshot_location} — an entry with no digest is REJECTED, never warned about (build spec Sec.2.2)")), seen)
  else if !(ap.Some? && ap.v.JArr? && ap.v.a != []) then (SpInvalid(i, e, " missing a non-empty applies_to_filer_statuses array"), seen)
  else if SpFilers(ap.v.a, i, e, seen).0 != NoErr then SpFilers(ap.v.a, i, e, seen)
  else (if !SpDate(Mem(e, U("effective_for_annual_periods_beginning"))) then SpInvalid(i, e, " effective_for_annual_periods_beginning is not a valid ISO date")
    else if Mem(e, U("effective_for_interim_periods_beginning")) != Some(JNull) && !SpDate(Mem(e, U("effective_for_interim_periods_beginning"))) then SpInvalid(i, e, " effective_for_interim_periods_beginning is neither null nor a valid ISO date")
    else if !(Mem(e, U("early_adoption_permitted")).Some? && Mem(e, U("early_adoption_permitted")).v.JBool?) then SpInvalid(i, e, " early_adoption_permitted must be a boolean")
    else if !NEStr(Mem(e, U("transition_method"))) then SpInvalid(i, e, " missing a non-empty transition_method")
    else if !(ps.Some? && ps.v.JObj?) then SpInvalid(i, e, " parameter_set must be an object mapping parameter name to a version array")
    else if |ps.v.o| > 64 then Err(U("SLICE_MAX_PARAMETERS_EXCEEDED"), SpES(i, e) + U(" declares ") + IntText(|ps.v.o|) + U(" parameters, exceeds max_parameters_per_entry=") + IntText(64))
    else SpParams(ps.v.o, i, e), SpFilers(ap.v.a, i, e, seen).1)
}
function SpEntries(es: seq<J>, i: nat, seen: seq<(seq<int>, int)>): Err decreases |es| - i
{
  if i >= |es| then NoErr else if SpEntry(es[i], i, seen).0 != NoErr then SpEntry(es[i], i, seen).0 else SpEntries(es, i + 1, SpEntry(es[i], i, seen).1)
}
function SpEs(sl: Opt): seq<J> { if sl.Some? && Mem(sl.v, U("entries")).Some? && Mem(sl.v, U("entries")).v.JArr? then Mem(sl.v, U("entries")).v.a else [] }
function SpSErr(sl: Opt): Err
{
  var es := MemO(sl, U("entries"));
  if !(sl.Some? && sl.v.JObj?) then Err(U("SLICE_MISSING"), U("policy_parameters.registry_slice is missing or not an object"))
  else if !(es.Some? && es.v.JArr?) then Err(U("SLICE_MISSING_ENTRIES"), U("registry_slice.entries is missing or not an array"))
  else if es.v.a == [] then Err(U("SLICE_MISSING_ENTRIES"), U("registry_slice.entries is empty"))
  else if |es.v.a| > 32 then Err(U("SLICE_MAX_ENTRIES_EXCEEDED"), U("registry_slice carries ") + IntText(|es.v.a|) + U(" entries, exceeds max_slice_entries=") + IntText(32) + U(" (build spec Sec.2.3 bound, declared and enforced)"))
  else SpEntries(es.v.a, 0, [])
}
// Two hex digits per byte, as toString(16).padStart(2, '0') writes a byte.
function SpHex(bs: seq<int>): seq<int> decreases |bs| { if bs == [] then [] else [HexDigit(bs[0] / 16 % 16), HexDigit(bs[0] % 16)] + SpHex(bs[1..]) }
function Without(o: seq<(seq<int>, J)>, key: seq<int>): seq<(seq<int>, J)> decreases |o| { if o == [] then [] else if o[0].0 == key then Without(o[1..], key) else [o[0]] + Without(o[1..], key) }
// The digest of the slice: H over the UTF-8 bytes of the JSON text of the canonical slice without registry_digest.
function SpRec(pp: Opt, H: seq<int> -> seq<int>): seq<int> { if !(SpSl(pp).Some? && SpSl(pp).v.JObj?) then [] else SpHex(H(Utf8(Text(Canon(JObj(Without(SpSl(pp).v.o, U("registry_digest")))))))) }
predicate QBad(pp: Opt) { SpQErr(SpQ(pp)).Err? }
predicate SBad(pp: Opt) { !QBad(pp) && SpSErr(SpSl(pp)).Err? }
predicate DBad(pp: Opt, H: seq<int> -> seq<int>) { !QBad(pp) && !SBad(pp) && !(MemO(SpSl(pp), U("registry_digest")).Some? && MemO(SpSl(pp), U("registry_digest")).v.JStr? && Lower(MemO(SpSl(pp), U("registry_digest")).v.s) == SpRec(pp, H)) }
predicate Passed(pp: Opt, H: seq<int> -> seq<int>) { !QBad(pp) && !SBad(pp) && !DBad(pp, H) }
// The first entry for the queried standard_id that lists the queried filer status, or -1.
function SpAt(es: seq<J>, std: Opt, fs: Opt, k: nat): int decreases |es| - k
{
  if k >= |es| then -1
  else if std.Some? && fs.Some? && Mem(es[k], U("standard_id")) == std && Mem(es[k], U("applies_to_filer_statuses")).Some? && Mem(es[k], U("applies_to_filer_statuses")).v.JArr? && fs.v in Mem(es[k], U("applies_to_filer_statuses")).v.a then k
  else SpAt(es, std, fs, k + 1)
}
function At(pp: Opt): int { SpAt(SpEs(SpSl(pp)), QF(pp, "standard_id"), QF(pp, "filer_status"), 0) }
predicate NoEntry(pp: Opt, H: seq<int> -> seq<int>) { Passed(pp, H) && !(0 <= At(pp) < |SpEs(SpSl(pp))|) }
predicate Resolved(pp: Opt, H: seq<int> -> seq<int>) { Passed(pp, H) && 0 <= At(pp) < |SpEs(SpSl(pp))| }
function Hit(pp: Opt): J { if 0 <= At(pp) < |SpEs(SpSl(pp))| then SpEs(SpSl(pp))[At(pp)] else JNull }
function HF(pp: Opt, k: string): J { OJ(Mem(Hit(pp), U(k))) }
// The year begin: the declared one, else the year end less a year (Feb 29 to Feb 28) plus a day.
function SpBegin(pp: Opt): seq<int>
{
  if SpDate(QF(pp, "fiscal_year_begin")) then QF(pp, "fiscal_year_begin").v.s
  else if ParseD(QF(pp, "fiscal_year_end")).NoD? then []
  else var e := ParseD(QF(pp, "fiscal_year_end")).dt; var y := e.y - 1; var d := if e.d <= Dim(y, e.m) then e.d else Dim(y, e.m);
    Fmt(if d < Dim(y, e.m) then Date(y, e.m, d + 1) else if e.m < 12 then Date(y, e.m + 1, 1) else Date(y + 1, 1, 1))
}
function Ord(b: bool): seq<int> { if b then U(">=") else U("<") }
// The year end of the first k in -200..200 whose shifted year begin is on or after the annual date.
function SpFirst(pp: Opt, k: int): MS decreases 201 - k
{
  if k > 200 || ParseD(Some(JStr(SpBegin(pp)))).NoD? || ParseD(QF(pp, "fiscal_year_end")).NoD? then NS
  else if !LexLess(Fmt(AddYears(ParseD(Some(JStr(SpBegin(pp)))).dt, k)), Txt(Some(HF(pp, "effective_for_annual_periods_beginning")))) then S(Fmt(AddYears(ParseD(QF(pp, "fiscal_year_end")).dt, k)))
  else SpFirst(pp, k + 1)
}
function SpVersions(vs: seq<J>, asOf: seq<int>): seq<J> decreases |vs|
{
  if vs == [] then [] else if !LexLess(asOf, Txt(Mem(vs[0], U("effective_from")))) && (Mem(vs[0], U("effective_to")) == Some(JNull) || LexLess(asOf, Txt(Mem(vs[0], U("effective_to"))))) then [vs[0]] + SpVersions(vs[1..], asOf) else SpVersions(vs[1..], asOf)
}
function SpPR(name: seq<int>, vs: J, asOf: seq<int>): PR
{
  var m := SpVersions(if vs.JArr? then vs.a else [], asOf);
  if |m| != 1 then PR(name, JNull, JNull, JNull, JNull, JNull, if m == [] then U("NO_VERSION_IN_FORCE") else U("AMBIGUOUS_MULTIPLE_VERSIONS_IN_FORCE"))
  else PR(name, OJ(Mem(m[0], U("value"))), OJ(Mem(m[0], U("effective_from"))), OJ(Mem(m[0], U("effective_to"))), OJ(Mem(m[0], U("source"))), OJ(Mem(m[0], U("source_digest"))), U("IN_FORCE"))
}
function PSet(pp: Opt): seq<(seq<int>, J)> { SortKeys(if HF(pp, "parameter_set").JObj? then HF(pp, "parameter_set").o else []) }

// ==== Lemmas tying the model's functions to the specification helpers ====
lemma QEq(q: Opt) ensures QCheck(q) == SpQErr(q) { }
lemma FilersEq(fl: seq<J>, k: nat, i: int, e: J, seen: seq<(seq<int>, int)>)
  requires k <= |fl|
  ensures Filers(fl, k, i, Txt(Mem(e, U("standard_id"))), seen) == SpFilers(fl[k..], i, e, seen) decreases |fl| - k
{
  if k < |fl| {
    assert fl[k..][0] == fl[k] && fl[k..][1..] == fl[k + 1..];
    if InEnum(Some(fl[k])) {
      var key := Txt(Mem(e, U("standard_id"))) + U("|") + fl[k].s;
      FindKeyEq(seen, key);
      FilersEq(fl, k + 1, i, e, seen + [(key, i)]);
    }
  } else { assert fl[k..] == []; }
}
lemma FindKeyEq(seen: seq<(seq<int>, int)>, key: seq<int>) ensures FindKey(seen, key) == SpSeen(seen, key) decreases |seen| { if |seen| > 0 { FindKeyEq(seen[1..], key); } }
lemma WhyEq(p: J) ensures PVWhy(p) == (if SpWhy(p) == [] then NS else S(SpWhy(p))) { }
lemma BadEq(vs: seq<J>, k: nat) ensures FirstBadVersion(vs, k).0 == SpBad(vs, k) && (SpBad(vs, k) >= 0 ==> 0 <= SpBad(vs, k) < |vs| && FirstBadVersion(vs, k).1 == SpWhy(vs[SpBad(vs, k)])) decreases |vs| - k
{
  if k < |vs| { WhyEq(vs[k]); BadEq(vs, k + 1); }
}
lemma PairEq(vs: seq<J>, a: nat, b: nat) ensures OvPair(vs, a, b) == SpPair(vs, a, b) decreases |vs| - a, |vs| - b
{
  if a < |vs| { if b >= |vs| { PairEq(vs, a + 1, a + 2); } else if !Overlaps(vs[a], vs[b]) { PairEq(vs, a, b + 1); } }
}
lemma ParamsEq(ps: seq<(seq<int>, J)>, k: nat, i: int, e: J)
  requires k <= |ps|
  ensures Params(ps, k, i, Txt(Mem(e, U("standard_id")))) == SpParams(ps[k..], i, e) decreases |ps| - k
{
  if k < |ps| {
    assert ps[k..][0] == ps[k] && ps[k..][1..] == ps[k + 1..];
    if ps[k].1.JArr? { BadEq(ps[k].1.a, 0); PairEq(ps[k].1.a, 0, 1); }
    ParamsEq(ps, k + 1, i, e);
  } else { assert ps[k..] == []; }
}
lemma EntryEq(e: J, i: int, seen: seq<(seq<int>, int)>) ensures Entry(e, i, seen) == SpEntry(e, i, seen)
{
  var ap := Mem(e, U("applies_to_filer_statuses"));
  if e.JObj? && ap.Some? && ap.v.JArr? { FilersEq(ap.v.a, 0, i, e, seen); assert ap.v.a[0..] == ap.v.a; }
  var ps := Mem(e, U("parameter_set"));
  if ps.Some? && ps.v.JObj? { ParamsEq(ps.v.o, 0, i, e); assert ps.v.o[0..] == ps.v.o; }
  assert Cited(Mem(e, U("citation"))) == SpCited(Mem(e, U("citation")));
}
lemma EntriesEq(es: seq<J>, i: nat, seen: seq<(seq<int>, int)>) ensures Entries(es, i, seen) == SpEntries(es, i, seen) decreases |es| - i
{
  if i < |es| { EntryEq(es[i], i, seen); EntriesEq(es, i + 1, Entry(es[i], i, seen).1); }
}
lemma SEq(sl: Opt) ensures SCheck(sl) == SpSErr(sl) { var es := MemO(sl, U("entries")); if es.Some? && es.v.JArr? { EntriesEq(es.v.a, 0, []); } }
lemma HexEq(bs: seq<int>) ensures HexOf(bs) == SpHex(bs) decreases |bs| { if |bs| > 0 { HexEq(bs[1..]); } }
lemma DropEq(o: seq<(seq<int>, J)>, key: seq<int>) ensures DropKey(o, key) == Without(o, key) decreases |o| { if |o| > 0 { DropEq(o[1..], key); } }
lemma AtEq(es: seq<J>, std: J, fs: J, k: nat)
  ensures FindEntry(es, std, fs, k) == SpAt(es, Some(std), Some(fs), k)
  ensures 0 <= FindEntry(es, std, fs, k) < |es| ==> Mem(es[FindEntry(es, std, fs, k)], U("standard_id")) == Some(std)
  decreases |es| - k
{
  if k < |es| { AtEq(es, std, fs, k + 1); }
}
lemma FirstEq(pp: Opt, endD: Date, beginD: Date, k: int)
  requires ParseD(QF(pp, "fiscal_year_end")).D? && ParseD(Some(JStr(SpBegin(pp)))).D?
  requires endD == ParseD(QF(pp, "fiscal_year_end")).dt && beginD == ParseD(Some(JStr(SpBegin(pp)))).dt
  ensures FirstB(endD, beginD, Txt(Some(HF(pp, "effective_for_annual_periods_beginning"))), k) == SpFirst(pp, k) decreases 201 - k
{
  if k <= 200 { FirstEq(pp, endD, beginD, k + 1); }
}
lemma MatchEq(vs: seq<J>, asOf: seq<int>) ensures Matching(vs, asOf) == SpVersions(vs, asOf) decreases |vs| { if |vs| > 0 { MatchEq(vs[1..], asOf); } }
lemma ResolveEq(ps: seq<(seq<int>, J)>, asOf: seq<int>)
  ensures ResolveAll(ps, asOf) == seq(|SortKeys(ps)|, i requires 0 <= i < |SortKeys(ps)| => SpPR(SortKeys(ps)[i].0, SortKeys(ps)[i].1, asOf))
{
  var srt := SortKeys(ps);
  forall i | 0 <= i < |srt| ensures ResolveOne(srt[i].0, srt[i].1, asOf) == SpPR(srt[i].0, srt[i].1, asOf) {
    MatchEq(if srt[i].1.JArr? then srt[i].1.a else [], asOf);
  }
}
lemma AllEq(pp: Opt, H: seq<int> -> seq<int>)
  ensures QCheck(SpQ(pp)) == SpQErr(SpQ(pp)) && SCheck(SpSl(pp)) == SpSErr(SpSl(pp))
  ensures SpSl(pp).Some? && SpSl(pp).v.JObj? ==> SliceDigest(SpSl(pp).v, H) == SpRec(pp, H)
  ensures QF(pp, "standard_id").Some? && QF(pp, "filer_status").Some? ==> FindEntry(SpEs(SpSl(pp)), QF(pp, "standard_id").v, QF(pp, "filer_status").v, 0) == At(pp)
  ensures QF(pp, "standard_id").Some? && QF(pp, "filer_status").Some? && 0 <= At(pp) < |SpEs(SpSl(pp))| ==> Mem(Hit(pp), U("standard_id")) == QF(pp, "standard_id")
  ensures Digest(Hit(pp), H) == SpHex(H(Utf8(Text(Canon(Hit(pp))))))
  ensures ResolveAll(if HF(pp, "parameter_set").JObj? then HF(pp, "parameter_set").o else [], SpBegin(pp)) == seq(|PSet(pp)|, i requires 0 <= i < |PSet(pp)| => SpPR(PSet(pp)[i].0, PSet(pp)[i].1, SpBegin(pp)))
  ensures QBad(pp) || ParseD(QF(pp, "fiscal_year_end")).D?
  ensures ParseD(QF(pp, "fiscal_year_end")).D? && ParseD(Some(JStr(SpBegin(pp)))).D? ==> FirstB(ParseD(QF(pp, "fiscal_year_end")).dt, ParseD(Some(JStr(SpBegin(pp)))).dt, Txt(Some(HF(pp, "effective_for_annual_periods_beginning"))), -200) == SpFirst(pp, -200)
{
  QEq(SpQ(pp)); SEq(SpSl(pp));
  if SpSl(pp).Some? && SpSl(pp).v.JObj? { DropEq(SpSl(pp).v.o, U("registry_digest")); var bs := H(Utf8(Text(Canon(JObj(Without(SpSl(pp).v.o, U("registry_digest"))))))); HexEq(bs); }
  if QF(pp, "standard_id").Some? && QF(pp, "filer_status").Some? { AtEq(SpEs(SpSl(pp)), QF(pp, "standard_id").v, QF(pp, "filer_status").v, 0); }
  HexEq(H(Utf8(Text(Canon(Hit(pp))))));
  ResolveEq(if HF(pp, "parameter_set").JObj? then HF(pp, "parameter_set").o else [], SpBegin(pp));
  if ParseD(QF(pp, "fiscal_year_end")).D? && ParseD(Some(JStr(SpBegin(pp)))).D? { FirstEq(pp, ParseD(QF(pp, "fiscal_year_end")).dt, ParseD(Some(JStr(SpBegin(pp)))).dt, -200); }
}
// ---- Members ----
function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps|
{
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Lookup(ps[1..], key)
}
function Mem(v: J, key: seq<int>): Opt { if v.JObj? then Lookup(v.o, key) else None }
function MemO(x: Opt, key: seq<int>): Opt { if x.Some? then Mem(x.v, key) else None }
predicate IsObj(x: Opt) { x.Some? && x.v.JObj? }
predicate NEStr(x: Opt) { x.Some? && x.v.JStr? && |x.v.s| > 0 }
function Txt(x: Opt): seq<int> { if x.Some? && x.v.JStr? then x.v.s else [] }
function OJ(x: Opt): J { if x.Some? then x.v else JNull }
predicate Falsy(v: J) { v == JNull || v == JBool(false) || v == JNum(0.0) || v == JStr([]) }

// ---- Dates as the kernel handles them: integer parts, text written with padStart ----
predicate Leap(y: int) { (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }
function Dim(y: int, m: int): int { if m == 2 then (if Leap(y) then 29 else 28) else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31 }
predicate Dg(c: int) { 48 <= c <= 57 }
function D2(a: int, b: int): int { (a - 48) * 10 + (b - 48) }
function ParseD(x: Opt): MD
{
  if x.Some? && x.v.JStr? && |x.v.s| == 10 && Dg(x.v.s[0]) && Dg(x.v.s[1]) && Dg(x.v.s[2]) && Dg(x.v.s[3]) && x.v.s[4] == 45
     && Dg(x.v.s[5]) && Dg(x.v.s[6]) && x.v.s[7] == 45 && Dg(x.v.s[8]) && Dg(x.v.s[9]) then
    var s := x.v.s;
    var y := D2(s[0], s[1]) * 100 + D2(s[2], s[3]);
    var m := D2(s[5], s[6]);
    var d := D2(s[8], s[9]);
    if 1 <= m <= 12 && 1 <= d <= Dim(y, m) then D(Date(y, m, d)) else NoD
  else NoD
}
function IntText(n: int): seq<int> { if n >= 0 then DecStr(n) else [45] + DecStr(-n) }
function Pad4(t: seq<int>): seq<int> { Zeros(4 - |t|) + t }
function Two(n: int): seq<int> { if n < 10 then [48] + IntText(n) else IntText(n) }
function Fmt(dt: Date): seq<int> { Pad4(IntText(dt.y)) + [45] + Two(dt.m) + [45] + Two(dt.d) }
function AddYears(dt: Date, n: int): Date
{
  var y := dt.y + n;
  Date(y, dt.m, if dt.d < Dim(y, dt.m) then dt.d else Dim(y, dt.m))
}
function AddDay(dt: Date): Date
{
  if dt.d + 1 > Dim(dt.y, dt.m) then (if dt.m + 1 > 12 then Date(dt.y + 1, 1, 1) else Date(dt.y, dt.m + 1, 1)) else Date(dt.y, dt.m, dt.d + 1)
}
// a >= b on texts (JavaScript string comparison).
predicate Ge(a: seq<int>, b: seq<int>) { !LexLess(a, b) }

// ---- Diagnostic text of a value (the kernel's _safeStr) ----
function SafeStr(x: Opt): seq<int>
{
  if x.None? then U("undefined")
  else match x.v
    case JNull => U("null")
    case JBool(b) => if b then U("true") else U("false")
    case JNum(r) => NumText(r)
    case JStr(s) => s
    case _ => var t := Text(x.v); if |t| > 200 then t[..200] + U("...") else t
}
function JoinC(xs: seq<seq<int>>): seq<int> decreases |xs| { if |xs| == 0 then [] else if |xs| == 1 then xs[0] else xs[0] + U(", ") + JoinC(xs[1..]) }
predicate InEnum(x: Opt) { x.Some? && x.v.JStr? && x.v.s in FILERS }
function Q(s: seq<int>): seq<int> { U("\"") + s + U("\"") }


// ==== Shared library: number text, JSON text, canonical form, UTF-8 ====
// Number::toString for a finite double x given exactly: the shortest decimal that rounds back to x (closest, then even),
// written as JavaScript writes it (plain up to 21 digits, "0.000001" down to 1e-6, else exponent form).
function Pw(b: real, n: nat): real decreases n
{
  if n == 0 then 1.0 else if n % 2 == 0 then (var h := Pw(b, n / 2); h * h) else b * Pw(b, n - 1)
}
function Inv(x: real): real
{
  if x == 0.0 then 0.0 else 1.0 / x
}
function PB(b: real, e: int): real
{
  if e >= 0 then Pw(b, e) else Inv(Pw(b, -e))
}
function BS(x: real, b: real, lo: int, hi: int): int decreases hi - lo
{
  if hi - lo <= 1 then lo else (var m := (lo + hi) / 2; if PB(b, m) <= x then BS(x, b, m, hi) else BS(x, b, lo, m))
}
function DecStr(n: nat): seq<int> ensures |DecStr(n)| >= 1 decreases n
{
  if n < 10 then [48 + n] else DecStr(n / 10) + [48 + n % 10]
}
function Zeros(n: int): seq<int>
{
  seq(if n > 0 then n else 0, _ => 48)
}
predicate InI(v: real, lo: real, hi: real, even: bool)
{
  (lo < v && v < hi) || (even && (v == lo || v == hi))
}
function Shortest(x: real, lo: real, hi: real, even: bool, t: int, k: nat): (int, int) decreases 18 - k
{
  if k >= 18 then (0, 0)
  else
    var step := PB(10.0, t + 1 - k);
    var sl := (x * Inv(step)).Floor;
    var vlo := sl as real * step;
    var vhi := (sl + 1) as real * step;
    var inLo := InI(vlo, lo, hi, even);
    var inHi := InI(vhi, lo, hi, even);
    if !inLo && !inHi then Shortest(x, lo, hi, even, t, k + 1)
    else if inHi && (!inLo || vhi - x < x - vlo || (vhi - x == x - vlo && (sl + 1) % 2 == 0)) then
      (if (sl + 1) as real == Pw(10.0, k) then (1, t + 2) else (sl + 1, t + 1))
    else (sl, t + 1)
}
function Format(ds: seq<int>, n: int): seq<int> requires |ds| >= 1 ensures |Format(ds, n)| >= 1
{
  var k := |ds|;
  if k <= n <= 21 then ds + Zeros(n - k)
  else if 0 < n <= 21 then ds[..n] + [46] + ds[n..]
  else if -6 < n <= 0 then [48, 46] + Zeros(-n) + ds
  else
    var e := n - 1;
    var es := (if e >= 0 then [43] else [45]) + DecStr(if e >= 0 then e else -e);
    if k <= 1 then ds + [101] + es else ds[..1] + [46] + ds[1..] + [101] + es
}
function NumPos(x: real): seq<int> requires x > 0.0
{
  var e2 := BS(x, 2.0, -1100, 1100);
  var q := if e2 - 52 > -1074 then e2 - 52 else -1074;
  var ulp := PB(2.0, q);
  var lowgap := if x == PB(2.0, e2) && e2 > -1022 then ulp / 2.0 else ulp;
  var even := (x * Inv(ulp)).Floor % 2 == 0;
  var t := BS(x, 10.0, -400, 400);
  var sn := Shortest(x, x - lowgap / 2.0, x + ulp / 2.0, even, t, 1);
  Format(DecStr(if sn.0 >= 0 then sn.0 else 0), sn.1)
}
opaque function NumText(r: real): seq<int> ensures |NumText(r)| >= 1
{
  if r == 0.0 then [48] else if r < 0.0 then [45] + NumPos(-r) else NumPos(r)
}


// ---- Canonical form: keys sorted by UTF-16 code units, then placed in a new object, whose own keys
// list array-index keys ("0" to "4294967294") first in numeric order. "__proto__" sets the new object's
// prototype instead of a key, so it is dropped. Arrays keep their order. ----
predicate IsDigit(c: int) { 48 <= c <= 57 }
function DigitsVal(s: seq<int>): int decreases |s| { if |s| == 0 then 0 else DigitsVal(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) }
predicate IsIndex(s: seq<int>) {
  0 < |s| <= 10 && (forall i :: 0 <= i < |s| ==> IsDigit(s[i])) && (s[0] != 48 || |s| == 1) && DigitsVal(s) <= 4294967294
}
predicate LexLess(a: seq<int>, b: seq<int>) decreases |a| {
  if |a| == 0 then |b| > 0 else if |b| == 0 then false else if a[0] != b[0] then a[0] < b[0] else LexLess(a[1..], b[1..])
}
// Order of keys in the canonical object.
predicate KeyLess(a: seq<int>, b: seq<int>) {
  if IsIndex(a) && IsIndex(b) then |a| < |b| || (|a| == |b| && LexLess(a, b))
  else if IsIndex(a) then true else if IsIndex(b) then false else LexLess(a, b)
}
function Insert(p: (seq<int>, J), ps: seq<(seq<int>, J)>): seq<(seq<int>, J)> decreases |ps| {
  if |ps| == 0 then [p] else if KeyLess(p.0, ps[0].0) then [p] + ps else [ps[0]] + Insert(p, ps[1..])
}
function SortKeys(ps: seq<(seq<int>, J)>): seq<(seq<int>, J)> decreases |ps| {
  if |ps| == 0 then [] else Insert(ps[0], SortKeys(ps[1..]))
}
function Canon(v: J): J decreases v {
  match v
  case JArr(a) => JArr(seq(|a|, i requires 0 <= i < |a| => Canon(a[i])))
  case JObj(o) => JObj(SortKeys(DropProto(seq(|o|, i requires 0 <= i < |o| => (o[i].0, Canon(o[i].1))))))
  case _ => v
}
function HexDigit(d: int): int { if 0 <= d < 10 then 48 + d else 87 + d }
function Hex4(c: int): seq<int> requires 0 <= c < 65536 { [HexDigit(c / 4096), HexDigit((c / 256) % 16), HexDigit((c / 16) % 16), HexDigit(c % 16)] }
predicate IsHigh(c: int) { 0xD800 <= c <= 0xDBFF }
predicate IsLow(c: int) { 0xDC00 <= c <= 0xDFFF }
function EscUnit(s: seq<int>, i: int): seq<int> requires 0 <= i < |s| {
  var c := s[i];
  if c == 34 then U("\\\"") else if c == 92 then U("\\\\") else if c == 8 then U("\\b") else if c == 9 then U("\\t")
  else if c == 10 then U("\\n") else if c == 12 then U("\\f") else if c == 13 then U("\\r")
  else if 0 <= c < 32 then U("\\u") + Hex4(c)
  else if IsHigh(c) && !(i + 1 < |s| && IsLow(s[i + 1])) then U("\\u") + Hex4(c)
  else if IsLow(c) && !(i > 0 && IsHigh(s[i - 1])) then U("\\u") + Hex4(c)
  else [c]
}
// Units lo..hi escaped, split in halves (the same text as escaping them one after another).
function EscR(s: seq<int>, lo: int, hi: int): seq<int> requires 0 <= lo <= hi <= |s| decreases hi - lo
{
  if hi - lo == 0 then [] else if hi - lo == 1 then EscUnit(s, lo) else EscR(s, lo, (lo + hi) / 2) + EscR(s, (lo + hi) / 2, hi)
}
function Quote(s: seq<int>): seq<int> { U("\"") + EscR(s, 0, |s|) + U("\"") }
// Parts joined with commas.
function Commas(ps: seq<seq<int>>): seq<int> decreases |ps| { if |ps| == 0 then [] else ps[0] + (if |ps| > 1 then U(",") else []) + Commas(ps[1..]) }
function DropProto(ps: seq<(seq<int>, J)>): seq<(seq<int>, J)> decreases |ps| {
  if |ps| == 0 then [] else (if ps[0].0 == U("__proto__") then [] else [ps[0]]) + DropProto(ps[1..])
}
function Text(v: J): seq<int> decreases v {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(r) => NumText(r)
  case JStr(s) => Quote(s)
  case JArr(a) => U("[") + Commas(seq(|a|, i requires 0 <= i < |a| => Text(a[i]))) + U("]")
  case JObj(o) => U("{") + Commas(seq(|o|, i requires 0 <= i < |o| => Quote(o[i].0) + U(":") + Text(o[i].1))) + U("}")
}
// The kernel's _utf8Bytes, unit by unit, for text whose surrogates come in pairs (as every JSON text here does:
// JSON.stringify writes a lone surrogate as an escape): a pair gives four bytes, at its high unit.
function Utf8Unit(s: seq<int>, i: int): seq<int> requires 0 <= i < |s|
{
  var c := s[i];
  if c < 0x80 then [c]
  else if c < 0x800 then [0xC0 + c / 64, 0x80 + c % 64]
  else if IsHigh(c) && i + 1 < |s| && IsLow(s[i + 1]) then
    var cp := 0x10000 + (c - 0xD800) * 1024 + (s[i + 1] - 0xDC00);
    [0xF0 + cp / 262144, 0x80 + (cp / 4096) % 64, 0x80 + (cp / 64) % 64, 0x80 + cp % 64]
  else if IsLow(c) && i > 0 && IsHigh(s[i - 1]) then []
  else [0xE0 + c / 4096, 0x80 + (c / 64) % 64, 0x80 + c % 64]
}
function Utf8R(s: seq<int>, lo: int, hi: int): seq<int> requires 0 <= lo <= hi <= |s| decreases hi - lo
{
  if hi - lo == 0 then [] else if hi - lo == 1 then Utf8Unit(s, lo) else Utf8R(s, lo, (lo + hi) / 2) + Utf8R(s, (lo + hi) / 2, hi)
}
function Utf8(s: seq<int>): seq<int> { Utf8R(s, 0, |s|) }
