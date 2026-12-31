// Model of the settlement orchestrator conformance lint: checks on the manifest,
// the decision policy reference, the kernel bindings and the transport, the four
// domain scores, the composite score and grade, the overall status and the
// attestation record that echoes the caller's values.
//
// The raw parameter object is tagged by value kind. Lower-case and upper-case
// ASCII letters decide the reference charset; the description length is counted in
// UTF-16 units, as the tool counts it. Values that are printed into a note and
// carry their own conversion members are outside the modelled domain.

datatype J = JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<Entry>)
datatype Entry = Entry(key: seq<char>, val: J)

function Find(es: seq<Entry>, k: seq<char>): J
  decreases |es|
{
  if |es| == 0 then JNull else if es[0].key == k then es[0].val else Find(es[1..], k)
}

function Get(v: J, k: seq<char>): J
{
  if v.JObj? then Find(v.entries, k) else JNull
}

predicate Has(v: J, k: seq<char>)
{
  v.JObj? && exists i :: 0 <= i < |v.entries| && v.entries[i].key == k
}

predicate Truthy(v: J)
{
  match v
  case JNull => false
  case JBool(b) => b
  case JNum(t) => t != "0" && t != "NaN"
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

predicate Converts(v: J)
  decreases v
{
  match v
  case JArr(xs) => forall i :: 0 <= i < |xs| ==> Converts(xs[i])
  case JObj(_) => !Has(v, "toString") && !Has(v, "valueOf")
  case _ => true
}

function Elem(v: J): seq<char>
  decreases v
{
  match v
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => t
  case JStr(s) => s
  case JArr(xs) => Join(xs)
  case JObj(_) => "[object Object]"
}

function Join(xs: seq<J>): seq<char>
  decreases xs
{
  if |xs| == 0 then ""
  else if |xs| == 1 then Elem(xs[0])
  else Elem(xs[0]) + "," + Join(xs[1..])
}

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then (c as int + 32) as char else c
}

function Lower(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => LowerChar(s[i]))
}

predicate IsSpace(c: char)
{
  c == '\t' || c == '\n' || c == '\U{B}' || c == '\U{C}' || c == '\r' || c == ' ' || c == '\U{A0}' || c == '\U{1680}' ||
  '\U{2000}' <= c <= '\U{200A}' || c == '\U{2028}' || c == '\U{2029}' || c == '\U{202F}' || c == '\U{205F}' || c == '\U{3000}' || c == '\U{FEFF}'
}

function TrimStart(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[0]) then TrimStart(s[1..]) else s
}

function TrimEnd(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
}

function Trim(s: seq<char>): seq<char>
{
  TrimEnd(TrimStart(s))
}

function {:opaque} roundScaled(v: real, s: real): real
  requires s != 0.0
{
  ((v * s + 0.5).Floor as real) / s
}

function {:opaque} rnd(x: real): int
{
  (x + 0.5).Floor
}

function pts(st: int): int
{
  if st == 2 then 2 else if st == 1 then 1 else 0
}

function isRefChar(c: char): bool
{
  ('a' <= c && c <= 'z') || ('A' <= c && c <= 'Z') || ('0' <= c && c <= '9') ||
  c == '.' || c == '_' || c == '-' || c == '/' || c == ':'
}

function refSafeAux(s: seq<char>, i: int): bool
  decreases |s| - i
{
  if i < 0 || i >= |s| then true else if isRefChar(s[i]) then refSafeAux(s, i + 1) else false
}

function refSafe(s: seq<char>): bool
{
  |s| > 0 && refSafeAux(s, 0)
}

function allowed(t: seq<char>): bool
{
  t == "https" || t == "mcp-stdio" || t == "mcp-http"
}

datatype Binding = Binding(toolId: seq<char>, mcpName: seq<char>, nonNull: bool, toolIdIsString: bool, mcpNameIsString: bool)

function wf(b: Binding): bool
{
  b.nonNull && b.toolIdIsString && b.mcpNameIsString
}

function wfCountAux(bs: seq<Binding>, i: int): int
  decreases |bs| - i
{
  if i < 0 || i >= |bs| then 0 else (if wf(bs[i]) then 1 else 0) + wfCountAux(bs, i + 1)
}

function wfCount(bs: seq<Binding>): int
{
  wfCountAux(bs, 0)
}

function boundIdsAux(bs: seq<Binding>, i: int): seq<seq<char>>
  decreases |bs| - i
{
  if i < 0 || i >= |bs| then []
  else if bs[i].nonNull && bs[i].toolIdIsString && |bs[i].toolId| > 0
       then [bs[i].toolId] + boundIdsAux(bs, i + 1)
       else boundIdsAux(bs, i + 1)
}

function boundIds(bs: seq<Binding>): seq<seq<char>>
{
  boundIdsAux(bs, 0)
}

function dupInTail(bs: seq<Binding>, i: int, j: int): bool
  decreases |bs| - j
{
  if i < 0 || i >= |bs| || j < 0 || j >= |bs| then false
  else if wf(bs[j]) && bs[i].toolId == bs[j].toolId then true
  else dupInTail(bs, i, j + 1)
}

function dupFreeAux(bs: seq<Binding>, i: int): bool
  decreases |bs| - i
{
  if i < 0 || i >= |bs| then true
  else if !wf(bs[i]) then dupFreeAux(bs, i + 1)
  else if dupInTail(bs, i, i + 1) then false
  else dupFreeAux(bs, i + 1)
}

function dupFree(bs: seq<Binding>): bool
{
  dupFreeAux(bs, 0)
}

function a01(mP: bool, ns: bool, name: seq<char>): int
{
  if !mP then 0 else if ns && |name| > 0 then 2 else 0
}

function a02(mP: bool, vs: bool, ver: seq<char>): int
{
  if !mP then 3 else if vs && |ver| > 0 then 2 else 0
}

function a03(mP: bool, ds: bool, dl: int): int
{
  if !mP then 3 else if ds && dl >= 10 then 2 else 1
}

function b01(ps: bool, pt: seq<char>): int
{
  if ps && |pt| > 0 then 2 else 0
}

function b02(ps: bool, pt: seq<char>): int
{
  if !ps || |pt| == 0 then 0 else if refSafe(pt) then 2 else 1
}

function c01(bs: seq<Binding>): int
{
  if |bs| > 0 then 2 else 0
}

function c02(bs: seq<Binding>): int
{
  if |bs| == 0 then 0 else if wfCount(bs) == |bs| then 2 else 1
}

function c03(bs: seq<Binding>): int
{
  if dupFree(bs) then 2 else 0
}

function d01(ts: bool, t: seq<char>): int
{
  if ts && allowed(t) then 2 else 0
}

function d02(ts: bool, t: seq<char>): int
{
  if ts && t == "mcp-stdio" then 1 else 2
}

function aPts(mP: bool, ns: bool, name: seq<char>, vs: bool, ver: seq<char>, ds: bool, dl: int): int
{
  pts(a01(mP, ns, name)) + pts(a02(mP, vs, ver)) + pts(a03(mP, ds, dl))
}

function bPts(ps: bool, pt: seq<char>): int
{
  pts(b01(ps, pt)) + pts(b02(ps, pt))
}

function cPts(bs: seq<Binding>): int
{
  pts(c01(bs)) + pts(c02(bs)) + pts(c03(bs))
}

function dPts(ts: bool, t: seq<char>): int
{
  pts(d01(ts, t)) + pts(d02(ts, t))
}

function gradeCode(s: int): int
{
  if s >= 90 then 0 else if s >= 78 then 1 else if s >= 62 then 2 else if s >= 45 then 3 else 4
}

function checkVector(mP: bool, ns: bool, name: seq<char>, vs: bool, ver: seq<char>, ds: bool, dl: int, ps: bool, pt: seq<char>, bs: seq<Binding>, ts: bool, t: seq<char>): seq<int>
{
  [a01(mP, ns, name), a02(mP, vs, ver), a03(mP, ds, dl), b01(ps, pt), b02(ps, pt), c01(bs), c02(bs), c03(bs), d01(ts, t), d02(ts, t)]
}

function hasStatusAux(cs: seq<int>, target: int, i: int): bool
  decreases |cs| - i
{
  if i < 0 || i >= |cs| then false else if cs[i] == target then true else hasStatusAux(cs, target, i + 1)
}

function overallCode(cs: seq<int>): int
{
  if hasStatusAux(cs, 0, 0) then 2 else if hasStatusAux(cs, 1, 0) then 1 else 0
}

function Manifest(pp: J): J { Get(pp, "orchestrator_manifest") }

predicate MPresent(pp: J) { Manifest(pp).JObj? || Manifest(pp).JArr? }

predicate NameIsStr(pp: J) { MPresent(pp) && Get(Manifest(pp), "name").JStr? }

function Name(pp: J): seq<char> { if NameIsStr(pp) then Get(Manifest(pp), "name").s else "" }

predicate VerIsStr(pp: J) { MPresent(pp) && Get(Manifest(pp), "version").JStr? }

function Ver(pp: J): seq<char> { if VerIsStr(pp) then Get(Manifest(pp), "version").s else "" }

predicate DescIsStr(pp: J) { MPresent(pp) && Get(Manifest(pp), "description").JStr? }

function U16Len(s: seq<char>): nat
  decreases |s|
{
  if |s| == 0 then 0 else (if s[0] > '\U{FFFF}' then 2 else 1) + U16Len(s[1..])
}

function DescLen(pp: J): int { if DescIsStr(pp) then U16Len(Trim(Get(Manifest(pp), "description").s)) else 0 }

predicate RefIsStr(pp: J) { Get(pp, "decision_policy_ref").JStr? }

function Ref(pp: J): seq<char> { if RefIsStr(pp) then Trim(Get(pp, "decision_policy_ref").s) else "" }

function Raw(pp: J): seq<J> { if Get(pp, "kernel_bindings").JArr? then Get(pp, "kernel_bindings").items else [] }

function ToBinding(b: J): Binding
{
  Binding(if Get(b, "tool_id").JStr? then Get(b, "tool_id").s else "",
          if Get(b, "mcp_name").JStr? then Get(b, "mcp_name").s else "",
          b.JObj?, Get(b, "tool_id").JStr?, Get(b, "mcp_name").JStr?)
}

function Bindings(pp: J): seq<Binding>
{
  seq(|Raw(pp)|, i requires 0 <= i < |Raw(pp)| => ToBinding(Raw(pp)[i]))
}

predicate TransportIsStr(pp: J) { Get(pp, "transport").JStr? }

function Transport(pp: J): seq<char> { if TransportIsStr(pp) then Get(pp, "transport").s else "" }

function BoundOf(bs: seq<J>): seq<J>
  decreases |bs|
{
  if |bs| == 0 then []
  else (if Truthy(Get(bs[0], "tool_id")) then [Get(bs[0], "tool_id")] else []) + BoundOf(bs[1..])
}

function Echo(v: J): J { if Truthy(v) then v else JNull }

function Shown(obj: J, k: seq<char>): seq<char>
{
  if !Has(obj, k) then "undefined" else if Get(obj, k).JNull? then "null" else Elem(Get(obj, k))
}

function Digit(d: int): char
  requires 0 <= d < 10
{
  ('0' as int + d) as char
}

function NatStr(n: nat): seq<char>
  decreases n
{
  if n < 10 then [Digit(n)] else NatStr(n / 10) + [Digit(n % 10)]
}

function StatusName(st: int): seq<char>
{
  if st == 2 then "pass" else if st == 1 then "warn" else "fail"
}

datatype Check = Check(code: seq<char>, status: seq<char>, note: seq<char>)

function ManifestChecks(pp: J): seq<Check>
{
  if !MPresent(pp) then [Check("A01", "fail", "orchestrator_manifest missing or not an object")]
  else [Check("A01", StatusName(a01(MPresent(pp), NameIsStr(pp), Name(pp))), "name=" + Shown(Manifest(pp), "name")),
        Check("A02", StatusName(a02(MPresent(pp), VerIsStr(pp), Ver(pp))), "version=" + Shown(Manifest(pp), "version")),
        Check("A03", StatusName(a03(MPresent(pp), DescIsStr(pp), DescLen(pp))), "description present and non-trivial")]
}

function PolicyChecks(pp: J): seq<Check>
{
  [Check("B01", StatusName(b01(RefIsStr(pp), Ref(pp))), "decision_policy_ref=" + (if Ref(pp) == "" then "(empty)" else Ref(pp))),
   Check("B02", StatusName(b02(RefIsStr(pp), Ref(pp))), "decision_policy_ref uses a stable reference-safe charset")]
}

function BindingChecks(pp: J): seq<Check>
{
  var bs := Bindings(pp);
  var n: nat := |bs|;
  var w := wfCount(bs);
  [Check("C01", StatusName(c01(bs)), "kernel_bindings count=" + NatStr(n)),
   Check("C02", StatusName(c02(bs)), NatStr(if w >= 0 then w else 0) + "/" + NatStr(n) + " bindings carry {tool_id, mcp_name}"),
   Check("C03", StatusName(c03(bs)), "no duplicate tool_id in kernel_bindings")]
}

function TransportChecks(pp: J): seq<Check>
{
  [Check("D01", StatusName(d01(TransportIsStr(pp), Transport(pp))), "transport=" + Shown(pp, "transport")),
   Check("D02", StatusName(d02(TransportIsStr(pp), Transport(pp))), if Get(pp, "transport") == JStr("mcp-stdio") then "stdio transport has no in-flight transport encryption; acceptable only for local/co-located orchestration" else "transport carries transit encryption")]
}

function Statuses(pp: J): seq<int>
{
  checkVector(MPresent(pp), NameIsStr(pp), Name(pp), VerIsStr(pp), Ver(pp), DescIsStr(pp), DescLen(pp), RefIsStr(pp), Ref(pp), Bindings(pp), TransportIsStr(pp), Transport(pp))
}

function APts(pp: J): int { aPts(MPresent(pp), NameIsStr(pp), Name(pp), VerIsStr(pp), Ver(pp), DescIsStr(pp), DescLen(pp)) }

function BPts(pp: J): int { bPts(RefIsStr(pp), Ref(pp)) }

function CPts(pp: J): int { cPts(Bindings(pp)) }

function DPts(pp: J): int { dPts(TransportIsStr(pp), Transport(pp)) }

function GradeName(g: int): seq<char>
{
  if g == 0 then "A" else if g == 1 then "B" else if g == 2 then "C" else if g == 3 then "D" else "F"
}

function OverallName(c: int): seq<char>
{
  if c == 2 then "fail" else if c == 1 then "warn" else "pass"
}

predicate InDomain(pp: J)
{
  !pp.JNull? &&
  Converts(Get(Manifest(pp), "name")) && Converts(Get(Manifest(pp), "version")) && Converts(Get(pp, "transport"))
}

datatype Domain = Domain(domain: seq<char>, name: seq<char>)

datatype Out = Out(
  orchName: J,
  policyRef: J,
  boundToolIds: seq<J>,
  transport: J,
  grade: seq<char>,
  compositeScore: int,
  domains: seq<Domain>,
  sA: int,
  sB: int,
  sC: int,
  sD: int,
  checks: seq<Check>,
  overall: seq<char>
)

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma DivMonoNonneg(a: real, b: real, c: real)
  requires a <= b
  requires c > 0.0
  ensures a / c <= b / c
{
  assert 1.0 / c > 0.0;
  assert a / c == a * (1.0 / c);
  assert b / c == b * (1.0 / c);
  assert (1.0 / c) * a <= (1.0 / c) * b;
}

lemma MulLeMonoLeft(c: real, a: real, b: real)
  requires c >= 0.0
  requires a <= b
  ensures c * a <= c * b
{
  assert c * b - c * a == c * (b - a);
}

lemma RndMono(a: real, b: real)
  requires a <= b
  ensures rnd(a) <= rnd(b)
{
  reveal rnd();
  FloorMono(a + 0.5, b + 0.5);
}

lemma RoundScaledMono(v1: real, v2: real, s: real)
  requires v1 <= v2
  requires s > 0.0
  ensures roundScaled(v1, s) <= roundScaled(v2, s)
{
  reveal roundScaled();
  MulLeMonoLeft(s, v1, v2);
  assert v1 * s + 0.5 <= v2 * s + 0.5;
  FloorMono(v1 * s + 0.5, v2 * s + 0.5);
  DivMonoNonneg((v1 * s + 0.5).Floor as real, (v2 * s + 0.5).Floor as real, s);
}

lemma ScoreMonoGot(gA: int, gB: int, n: int)
  requires gA <= gB
  requires n > 0
  ensures rnd(100.0 * (gA as real) / (n as real)) <= rnd(100.0 * (gB as real) / (n as real))
{
  assert (gA as real) <= (gB as real);
  MulLeMonoLeft(100.0, gA as real, gB as real);
  DivMonoNonneg(100.0 * (gA as real), 100.0 * (gB as real), n as real);
  RndMono(100.0 * (gA as real) / (n as real), 100.0 * (gB as real) / (n as real));
}

lemma RndNonneg(x: real)
  requires x >= 0.0
  ensures rnd(x) >= 0
{
  reveal rnd();
  assert (x + 0.5).Floor >= 0;
}

lemma RndLeHundred(x: real)
  requires x <= 100.0
  ensures rnd(x) <= 100
{
  reveal rnd();
  FloorMono(x + 0.5, 100.5);
  assert (100.5).Floor == 100;
}

lemma PtsRange(st: int)
  requires 0 <= st <= 3
  ensures 0 <= pts(st) <= 2
{
}

method TwinCompute(pp: J) returns (o: Out)
  // SPEC S1
  ensures o.orchName == Echo(Get(Manifest(pp), "name"))
  // SPEC S2
  ensures o.policyRef == Echo(Get(pp, "decision_policy_ref"))
  // SPEC S3
  ensures o.boundToolIds == BoundOf(Raw(pp))
  // SPEC S4
  ensures o.transport == Echo(Get(pp, "transport"))
  // SPEC S5
  ensures o.sA == rnd(100.0 * (APts(pp) as real) / (if MPresent(pp) then 6.0 else 2.0))
  // SPEC S6
  ensures o.sB == rnd(100.0 * (BPts(pp) as real) / 4.0)
  // SPEC S7
  ensures o.sC == rnd(100.0 * (CPts(pp) as real) / 6.0)
  // SPEC S8
  ensures o.sD == rnd(100.0 * (DPts(pp) as real) / 4.0)
  // SPEC S9
  ensures o.compositeScore == rnd(100.0 * ((APts(pp) + BPts(pp) + CPts(pp) + DPts(pp)) as real) / (if MPresent(pp) then 20.0 else 16.0))
  // SPEC S10
  ensures o.grade == GradeName(gradeCode(o.compositeScore))
  // SPEC S11
  ensures o.checks == ManifestChecks(pp) + PolicyChecks(pp) + BindingChecks(pp) + TransportChecks(pp)
  // SPEC S12
  ensures o.overall == OverallName(overallCode(Statuses(pp)))
  ensures o.domains == [Domain("A", "Orchestrator Manifest Lint"), Domain("B", "Decision Policy Reference"), Domain("C", "Kernel Binding Audit"), Domain("D", "Transport Audit")]
{
  var mPresent := MPresent(pp);
  var aGot := APts(pp);
  var bGot := BPts(pp);
  var cGot := CPts(pp);
  var dGot := DPts(pp);
  var aMax := if mPresent then 6 else 2;
  var bMax := 4;
  var cMax := 6;
  var dMax := 4;
  var totalGot := aGot + bGot + cGot + dGot;
  var totalMax := aMax + bMax + cMax + dMax;
  var sA := rnd(100.0 * (aGot as real) / (aMax as real));
  var sB := rnd(100.0 * (bGot as real) / (bMax as real));
  var sC := rnd(100.0 * (cGot as real) / (cMax as real));
  var sD := rnd(100.0 * (dGot as real) / (dMax as real));
  var score := rnd(100.0 * (totalGot as real) / (totalMax as real));
  var checks := ManifestChecks(pp) + PolicyChecks(pp) + BindingChecks(pp) + TransportChecks(pp);
  var domains := [Domain("A", "Orchestrator Manifest Lint"), Domain("B", "Decision Policy Reference"), Domain("C", "Kernel Binding Audit"), Domain("D", "Transport Audit")];
  o := Out(Echo(Get(Manifest(pp), "name")), Echo(Get(pp, "decision_policy_ref")), BoundOf(Raw(pp)), Echo(Get(pp, "transport")),
           GradeName(gradeCode(score)), score, domains, sA, sB, sC, sD, checks, OverallName(overallCode(Statuses(pp))));
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.orchName == Echo(Get(Manifest(pp), "name"));
  assert o.policyRef == Echo(Get(pp, "decision_policy_ref"));
  assert o.boundToolIds == BoundOf(Raw(pp));
  assert o.transport == Echo(Get(pp, "transport"));
  assert o.sA == rnd(100.0 * (APts(pp) as real) / (if MPresent(pp) then 6.0 else 2.0));
  assert o.sB == rnd(100.0 * (BPts(pp) as real) / 4.0);
  assert o.sC == rnd(100.0 * (CPts(pp) as real) / 6.0);
  assert o.sD == rnd(100.0 * (DPts(pp) as real) / 4.0);
  assert o.compositeScore == rnd(100.0 * ((APts(pp) + BPts(pp) + CPts(pp) + DPts(pp)) as real) / (if MPresent(pp) then 20.0 else 16.0));
  assert o.grade == GradeName(gradeCode(o.compositeScore));
  assert o.checks == ManifestChecks(pp) + PolicyChecks(pp) + BindingChecks(pp) + TransportChecks(pp);
  assert o.overall == OverallName(overallCode(Statuses(pp)));
  assert o.domains == [Domain("A", "Orchestrator Manifest Lint"), Domain("B", "Decision Policy Reference"), Domain("C", "Kernel Binding Audit"), Domain("D", "Transport Audit")];
}
