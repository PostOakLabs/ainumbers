// Model of the evidence-bundle diff tool: it compares two parsed bundles by their
// hash, version, human-accountability and verdict content. The input arrives as
// tagged raw JSON and every classification, walk, sort, diff, status and
// override-freshness decision is made here.

datatype Val = VStr(s: seq<char>) | VNum(n: int) | VDec(t: seq<char>)
datatype Field = Field(path: seq<char>, val: Val)
datatype MV = MNull | MStr(s: seq<char>) | MNum(n: int) | MDec(t: seq<char>)
datatype MaybeInt = NoInt | YesInt(n: int)
datatype Row = Row(path: seq<char>, kind: seq<char>, fromV: MV, toV: MV)
datatype Section = Section(countA: int, countB: int, status: seq<char>, rows: seq<Row>)
datatype Counts = Counts(approvals: int, rejections: int, overrides: int)
datatype Canon = Canon(
  shape: seq<char>,
  subject: MV,
  approvals: seq<seq<char>>,
  rejections: seq<seq<char>>,
  overrides: seq<seq<char>>,
  overrideExpiries: seq<MaybeInt>,
  thresholds: seq<Field>
)
datatype Bundle = Bundle(
  cls: seq<char>,
  hashes: seq<Field>,
  versions: seq<Field>,
  canon: Canon,
  verdictVal: MV,
  verdictSrc: MV
)
datatype Account = Account(
  shapeA: seq<char>, shapeB: seq<char>,
  subjectA: MV, subjectB: MV,
  countsA: Counts, countsB: Counts,
  thrCountA: int, thrCountB: int,
  status: seq<char>, rows: seq<Row>
)
datatype Verdict = Verdict(
  valueA: MV, sourceA: MV, valueB: MV, sourceB: MV,
  status: seq<char>, regressed: bool
)
datatype Out = Out(
  classA: seq<char>, classB: seq<char>, differClass: bool,
  hashes: Section, versions: Section,
  account: Account, verdict: Verdict,
  changedCount: int, identical: bool,
  outOfDomain: bool
)

// --- type-preserving field values, path-keyed lookups and sorted key union ---

function toMV(v: Val): MV
{
  match v
  case VStr(s) => MStr(s)
  case VNum(n) => MNum(n)
  case VDec(t) => MDec(t)
}

function hasKey(fs: seq<Field>, k: seq<char>): bool
  decreases |fs|
{
  if |fs| == 0 then false
  else if fs[0].path == k then true else hasKey(fs[1..], k)
}

function getMV(fs: seq<Field>, k: seq<char>): MV
  decreases |fs|
{
  if |fs| == 0 then MNull
  else if fs[0].path == k then toMV(fs[0].val) else getMV(fs[1..], k)
}

function keysOf(fs: seq<Field>): seq<seq<char>>
  decreases |fs|
{
  if |fs| == 0 then [] else [fs[0].path] + keysOf(fs[1..])
}

function lexLe(a: seq<char>, b: seq<char>): bool
  decreases |a| + |b|
{
  if |a| == 0 then true
  else if |b| == 0 then false
  else if a[0] < b[0] then true
  else if b[0] < a[0] then false
  else lexLe(a[1..], b[1..])
}

function insertSorted(k: seq<char>, xs: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then [k]
  else if lexLe(k, xs[0]) then [k] + xs
  else [xs[0]] + insertSorted(k, xs[1..])
}

function sortKeys(xs: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then [] else insertSorted(xs[0], sortKeys(xs[1..]))
}

function dedup(xs: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| <= 1 then xs
  else if xs[0] == xs[1] then dedup(xs[1..])
  else [xs[0]] + dedup(xs[1..])
}

function buildRows(a: seq<Field>, b: seq<Field>, ks: seq<seq<char>>): seq<Row>
  decreases |ks|
{
  if |ks| == 0 then []
  else
    var k := ks[0];
    var tail := buildRows(a, b, ks[1..]);
    if hasKey(a, k) && hasKey(b, k) then
      if getMV(a, k) == getMV(b, k) then tail
      else [Row(k, "changed", getMV(a, k), getMV(b, k))] + tail
    else if hasKey(a, k) then [Row(k, "removed", getMV(a, k), MNull)] + tail
    else [Row(k, "added", MNull, getMV(b, k))] + tail
}

function diffRows(a: seq<Field>, b: seq<Field>): seq<Row>
{
  var ks := dedup(sortKeys(keysOf(a) + keysOf(b)));
  buildRows(a, b, ks)
}

function {:opaque} sectionOf(va: seq<Field>, vb: seq<Field>): Section
  ensures sectionOf(va, vb).countA == |va|
  ensures sectionOf(va, vb).countB == |vb|
  ensures sectionOf(va, vb).rows == diffRows(va, vb)
  ensures sectionOf(va, vb).status == (if |va| == 0 && |vb| == 0 then "absent" else if |diffRows(va, vb)| == 0 then "unchanged" else "changed")
{
  var rs := diffRows(va, vb);
  Section(|va|, |vb|, if |va| == 0 && |vb| == 0 then "absent" else if |rs| == 0 then "unchanged" else "changed", rs)
}

// --- normalized accountability sets: override freshness and set-membership diff ---

function lowerCode(c: char): int
{
  var n := c as int;
  if 65 <= n && n <= 90 then n + 32 else n
}

function eqCI(a: char, b: char): bool
{
  lowerCode(a) == lowerCode(b)
}

function prefixCI(h: seq<char>, n: seq<char>): bool
  decreases |n|
{
  if |n| == 0 then true
  else if |h| == 0 then false
  else eqCI(h[0], n[0]) && prefixCI(h[1..], n[1..])
}

function containsCI(h: seq<char>, n: seq<char>): bool
  decreases |h|
{
  if |n| == 0 then true
  else if |h| < |n| then false
  else if prefixCI(h, n) then true
  else containsCI(h[1..], n)
}

function failLikeStr(s: seq<char>): bool
{
  containsCI(s, "fail") || containsCI(s, "reject") || containsCI(s, "hold")
}

function failLike(m: MV): bool
{
  match m
  case MNull => false
  case MStr(s) => failLikeStr(s)
  case MNum(_) => false
  case MDec(_) => false
}

function overrideStateActive(exp: MaybeInt, t: int): seq<char>
{
  match exp
  case NoInt => "(expired)"
  case YesInt(e) => if t < e then "(active)" else "(expired)"
}

function overrideState(exp: MaybeInt, asOf: MaybeInt): seq<char>
{
  match asOf
  case NoInt => "(freshness unknown)"
  case YesInt(t) => overrideStateActive(exp, t)
}

function tagOverrides(base: seq<seq<char>>, exps: seq<MaybeInt>, asOf: MaybeInt): seq<seq<char>>
  decreases |base|
{
  if |base| == 0 then []
  else
    var e := if 0 < |exps| then exps[0] else NoInt;
    var rest := if 0 < |exps| then exps[1..] else [];
    [base[0] + overrideState(e, asOf)] + tagOverrides(base[1..], rest, asOf)
}

function removedRows(prefix: seq<char>, a: seq<seq<char>>, other: seq<seq<char>>): seq<Row>
  decreases |a|
{
  if |a| == 0 then []
  else (if a[0] in other then [] else [Row(prefix + a[0], "removed", MStr("present"), MNull)]) + removedRows(prefix, a[1..], other)
}

function addedRows(prefix: seq<char>, b: seq<seq<char>>, other: seq<seq<char>>): seq<Row>
  decreases |b|
{
  if |b| == 0 then []
  else (if b[0] in other then [] else [Row(prefix + b[0], "added", MNull, MStr("present"))]) + addedRows(prefix, b[1..], other)
}

function setRows(prefix: seq<char>, a: seq<seq<char>>, b: seq<seq<char>>): seq<Row>
{
  removedRows(prefix, a, b) + addedRows(prefix, b, a)
}

function prefixRows(prefix: seq<char>, rs: seq<Row>): seq<Row>
  decreases |rs|
{
  if |rs| == 0 then [] else [Row(prefix + rs[0].path, rs[0].kind, rs[0].fromV, rs[0].toV)] + prefixRows(prefix, rs[1..])
}

function accRows(a: Canon, b: Canon, asOf: MaybeInt): seq<Row>
{
  setRows("approval: ", a.approvals, b.approvals) +
  setRows("rejection: ", a.rejections, b.rejections) +
  setRows("override: ", a.overrides, b.overrides) +
  prefixRows("threshold field: ", diffRows(a.thresholds, b.thresholds))
}

function {:opaque} accountOf(a: Canon, b: Canon, asOf: MaybeInt): Account
  ensures accountOf(a, b, asOf).shapeA == a.shape
  ensures accountOf(a, b, asOf).shapeB == b.shape
  ensures accountOf(a, b, asOf).subjectA == a.subject
  ensures accountOf(a, b, asOf).subjectB == b.subject
  ensures accountOf(a, b, asOf).rows == accRows(a, b, asOf)
  ensures accountOf(a, b, asOf).status == (if |accRows(a, b, asOf)| > 0 then "changed" else if a.shape == "none" && b.shape == "none" then "absent" else "unchanged")
  ensures accountOf(a, b, asOf).countsA.approvals == |a.approvals|
  ensures accountOf(a, b, asOf).countsB.approvals == |b.approvals|
  ensures accountOf(a, b, asOf).thrCountA == |keysOf(a.thresholds)|
  ensures accountOf(a, b, asOf).thrCountB == |keysOf(b.thresholds)|
{
  var rs := accRows(a, b, asOf);
  Account(a.shape, b.shape, a.subject, b.subject,
          Counts(|a.approvals|, |a.rejections|, |a.overrides|),
          Counts(|b.approvals|, |b.rejections|, |b.overrides|),
          |keysOf(a.thresholds)|, |keysOf(b.thresholds)|,
          if |rs| > 0 then "changed" else if a.shape == "none" && b.shape == "none" then "absent" else "unchanged", rs)
}

// --- verdict extraction comparison ---

function isRegressed(va: MV, vb: MV): bool
{
  va != vb && failLike(vb) && !failLike(va)
}

function verdictStatus(va: MV, vb: MV, reg: bool): seq<char>
{
  if va == MNull && vb == MNull then "absent"
  else if va == vb then "unchanged"
  else if reg then "regressed"
  else "changed"
}

function {:opaque} isChangedStatus(s: seq<char>): bool
  ensures isChangedStatus(s) <==> (s == "changed" || s == "regressed")
{
  s == "changed" || s == "regressed"
}


// --- raw tagged JSON input ---
// A number carries its integer value when it is an integer, its JavaScript text,
// and the result of reading it as a date. A string carries its date reading too.
datatype J = JUndef | JNull | JBool(b: bool) | JNum(n: int, isInt: bool, text: seq<char>, date: MaybeInt) | JStr(s: seq<char>, date: MaybeInt) | JArr(items: seq<J>) | JObj(members: seq<Member>) | JOdd
datatype Member = Mem(k: seq<char>, v: J)

function findMem(ms: seq<Member>, k: seq<char>): J
  decreases |ms|
{
  if |ms| == 0 then JUndef else if ms[0].k == k then ms[0].v else findMem(ms[1..], k)
}

function get(j: J, k: seq<char>): J
{
  if j.JObj? then findMem(j.members, k) else JUndef
}

predicate hasMem(j: J, k: seq<char>)
{
  j.JObj? && exists i :: 0 <= i < |j.members| && j.members[i].k == k
}

predicate truthy(j: J)
{
  match j
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(n, isInt, text, _) => text != "0" && text != "NaN"
  case JStr(s, _) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
  case JOdd => true
}

function natStr(n: nat): seq<char>
  decreases n
{
  var d := ["0123456789"[n % 10]];
  if n < 10 then d else natStr(n / 10) + d
}

// --- key matchers (ASCII case-insensitive) and the recursive field walk ---

predicate suffixCI(h: seq<char>, n: seq<char>)
{
  |h| >= |n| && prefixCI(h[|h| - |n|..], n)
}

predicate equalCI(h: seq<char>, n: seq<char>)
{
  |h| == |n| && prefixCI(h, n)
}

predicate keyMatches(kind: int, k: seq<char>)
{
  if kind == 0 then suffixCI(k, "_hash") || suffixCI(k, "_digest") || equalCI(k, "hash") || equalCI(k, "digest")
  else if kind == 1 then equalCI(k, "version") || suffixCI(k, "_version")
  else if kind == 2 then containsCI(k, "threshold") || containsCI(k, "gate_policy") || containsCI(k, "policy_applied")
  else k == "record_type"
}

function leafVal(v: J): seq<Val>
{
  if v.JStr? && |v.s| > 0 then [VStr(v.s)]
  else if v.JNum? then [if v.isInt then VNum(v.n) else VDec(v.text)]
  else []
}

function walk(j: J, kind: int, prefix: seq<char>): seq<Field>
  decreases j
{
  match j
  case JArr(items) => walkItems(items, kind, prefix, 0)
  case JObj(ms) => walkMembers(ms, kind, prefix)
  case _ => []
}

function walkItems(items: seq<J>, kind: int, prefix: seq<char>, i: nat): seq<Field>
  decreases items
{
  if |items| == 0 then []
  else walk(items[0], kind, prefix + "[" + natStr(i) + "]") + walkItems(items[1..], kind, prefix, i + 1)
}

function walkMembers(ms: seq<Member>, kind: int, prefix: seq<char>): seq<Field>
  decreases ms
{
  if |ms| == 0 then []
  else
    var path := if |prefix| > 0 then prefix + "." + ms[0].k else ms[0].k;
    var leaf := leafVal(ms[0].v);
    (if keyMatches(kind, ms[0].k) && |leaf| > 0 then [Field(path, leaf[0])] else []) + walk(ms[0].v, kind, path) + walkMembers(ms[1..], kind, prefix)
}

// A later field with the same path replaces an earlier one.
function lastWins(fs: seq<Field>): seq<Field>
  decreases |fs|
{
  if |fs| == 0 then [] else (if hasKey(fs[1..], fs[0].path) then [] else [fs[0]]) + lastWins(fs[1..])
}

function fieldsOf(j: J, kind: int): seq<Field>
{
  lastWins(walk(j, kind, ""))
}

predicate anyOverride(fs: seq<Field>)
{
  exists i :: 0 <= i < |fs| && fs[i].val == VStr("override")
}

// --- classification ---

function classify(p: J): seq<char>
{
  if p.JArr? && |p.items| > 0 then
    var h := p.items[0];
    if truthy(h) && truthy(get(h, "record_type")) then "records"
    else if truthy(h) && truthy(get(h, "tool_id")) && hasMem(h, "execution_hash") then "chain"
    else "unknown"
  else if p.JObj? then
    if truthy(get(p, "steps")) && get(p, "steps").JArr? then "chain"
    else if truthy(get(p, "subject_hash")) && !truthy(get(p, "execution_hash")) && (truthy(get(p, "reviewers")) || truthy(get(p, "approvers")) || truthy(get(p, "annotations")) || truthy(get(p, "timestamps"))) then "evidence_bundle"
    else if hasMem(p, "execution_hash") then "artifact"
    else "unknown"
  else "unknown"
}

// --- accountability canon ---

// JavaScript string coercion of a scalar; other shapes are flagged separately.
function coerce(j: J): seq<char>
{
  match j
  case JUndef => "undefined"
  case JNull => "null"
  case JBool(b) => if b then "true" else "false"
  case JNum(_, _, text, _) => text
  case JStr(s, _) => s
  case _ => ""
}

predicate scalar(j: J)
{
  !j.JArr? && !j.JObj? && !j.JOdd?
}

function bucket(role: J): seq<char>
{
  if role.JStr? && role.s == "reviewer" then "reviewer" else "approver"
}

function signer(r: J): J
{
  var ident := get(r, "identity");
  if truthy(ident) && truthy(get(ident, "id")) then get(ident, "id") else JStr("(unsigned)", NoInt)
}

function tagOf(r: J): seq<char>
{
  bucket(get(r, "role")) + "::" + coerce(signer(r))
}

predicate typeIs(r: J, t: seq<char>)
{
  get(r, "record_type").JStr? && get(r, "record_type").s == t
}

function expiryDate(r: J): MaybeInt
{
  var e := get(get(r, "override"), "expiry");
  if truthy(get(r, "override")) && truthy(e) && (e.JStr? || e.JNum?) then e.date else NoInt
}

function idTags(xs: seq<J>, who: seq<char>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then [] else [who + coerce(xs[0])] + idTags(xs[1..], who)
}

function typeTags(rs: seq<J>, t: seq<char>): seq<seq<char>>
  decreases |rs|
{
  if |rs| == 0 then [] else (if typeIs(rs[0], t) then [tagOf(rs[0])] else []) + typeTags(rs[1..], t)
}

function overrideTags(rs: seq<J>, asOf: MaybeInt): seq<seq<char>>
  decreases |rs|
{
  if |rs| == 0 then [] else (if typeIs(rs[0], "override") then [tagOf(rs[0]) + overrideState(expiryDate(rs[0]), asOf)] else []) + overrideTags(rs[1..], asOf)
}

function firstSubject(rs: seq<J>): J
  decreases |rs|
{
  if |rs| == 0 then JNull else if truthy(get(rs[0], "subject_hash")) then get(rs[0], "subject_hash") else firstSubject(rs[1..])
}

function subjectMV(j: J): MV
{
  if !truthy(j) then MNull
  else if j.JStr? then MStr(j.s)
  else if j.JNum? then (if j.isInt then MNum(j.n) else MDec(j.text))
  else MNull
}

function recordsOf(p: J): J
{
  if classify(p) == "records" then p
  else if truthy(get(p, "human_accountability_records")) then get(p, "human_accountability_records")
  else get(p, "records")
}

predicate useRecords(p: J)
{
  recordsOf(p).JArr? && |recordsOf(p).items| > 0
}

predicate legacy(p: J)
{
  truthy(get(p, "output_payload")) && truthy(get(get(p, "output_payload"), "sign_off")) && truthy(get(get(get(p, "output_payload"), "sign_off"), "reviewer_statement"))
}

predicate haRec(p: J)
{
  truthy(get(p, "output_payload")) && truthy(get(get(p, "output_payload"), "ha_record"))
}

function listOf(j: J): seq<J>
{
  if j.JArr? then j.items else []
}

function thresholdsOf(p: J): seq<Field>
{
  if truthy(get(p, "policy_parameters")) then fieldsOf(get(p, "policy_parameters"), 2) else []
}

function canonOf(p: J, asOf: MaybeInt): Canon
{
  if classify(p) == "evidence_bundle" then
    var appr := idTags(listOf(get(p, "approvers")), "approver::") + idTags(listOf(get(p, "reviewers")), "reviewer::");
    var ex := get(p, "exception_rationale");
    Canon("evidence-bundle", subjectMV(get(p, "subject_hash")), sortKeys(appr), [], if truthy(ex) then ["exception::" + coerce(ex)] else [], [], thresholdsOf(p))
  else if useRecords(p) then
    var rs := recordsOf(p).items;
    Canon("records-array", subjectMV(firstSubject(rs)), sortKeys(typeTags(rs, "approval")), sortKeys(typeTags(rs, "rejection")), sortKeys(overrideTags(rs, asOf)), [], thresholdsOf(p))
  else
    var op := get(p, "output_payload");
    var so := get(op, "sign_off");
    var hr := get(op, "ha_record");
    var a1 := if legacy(p) then [bucket(get(so, "reviewer_role")) + "::(legacy sign_off, no signer identity)"] else [];
    var a2 := if haRec(p) then [tagOf(hr)] else [];
    Canon(if haRec(p) then "ha_record" else if legacy(p) then "legacy-sign_off" else "none", MNull, sortKeys(a1 + a2), [], [], [], thresholdsOf(p))
}

// --- JSON text of a verification result ---

function hexDigit(n: int): char
  requires 0 <= n < 16
{
  "0123456789abcdef"[n]
}

function escChar(c: char): seq<char>
{
  if c == '"' then "\\\""
  else if c == '\\' then "\\\\"
  else if c as int == 8 then "\\b"
  else if c == '\t' then "\\t"
  else if c == '\n' then "\\n"
  else if c as int == 12 then "\\f"
  else if c == '\r' then "\\r"
  else if (c as int) < 32 then "\\u00" + [hexDigit((c as int) / 16)] + [hexDigit((c as int) % 16)]
  else [c]
}

function escStr(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then "" else escChar(s[0]) + escStr(s[1..])
}

function quote(s: seq<char>): seq<char>
{
  "\"" + escStr(s) + "\""
}

function jsonText(j: J): seq<char>
  decreases j
{
  match j
  case JBool(b) => if b then "true" else "false"
  case JNum(_, _, text, _) => text
  case JStr(s, _) => quote(s)
  case JArr(items) => "[" + jsonItems(items) + "]"
  case JObj(ms) => "{" + jsonMembers(ms) + "}"
  case _ => "null"
}

function jsonItems(items: seq<J>): seq<char>
  decreases items
{
  if |items| == 0 then ""
  else if |items| == 1 then jsonText(items[0])
  else jsonText(items[0]) + "," + jsonItems(items[1..])
}

function jsonMembers(ms: seq<Member>): seq<char>
  decreases ms
{
  if |ms| == 0 then ""
  else
    var rest := jsonMembers(ms[1..]);
    if ms[0].v.JUndef? then rest
    else quote(ms[0].k) + ":" + jsonText(ms[0].v) + (if |rest| > 0 then "," + rest else "")
}

// --- verdict extraction ---

datatype Pick = Pick(v: MV, src: MV)

function verdictKeys(): seq<seq<char>>
{
  ["verdict", "decision", "status", "outcome", "result"]
}

function pickKey(p: J, op: J, ks: seq<seq<char>>): Pick
  decreases |ks|
{
  if |ks| == 0 then Pick(MNull, MNull)
  else if truthy(op) && get(op, ks[0]).JStr? then Pick(MStr(get(op, ks[0]).s), MStr("output_payload." + ks[0]))
  else if truthy(get(p, ks[0])) && get(p, ks[0]).JStr? then Pick(MStr(get(p, ks[0]).s), MStr(ks[0]))
  else pickKey(p, op, ks[1..])
}

predicate passes(c: J)
{
  truthy(c) && get(c, "pass").JBool? && get(c, "pass").b
}

function failedCount(cs: seq<J>): nat
  decreases |cs|
{
  if |cs| == 0 then 0 else (if truthy(cs[0]) && !passes(cs[0]) then 1 else 0) + failedCount(cs[1..])
}

predicate allPass(cs: seq<J>)
{
  forall i :: 0 <= i < |cs| ==> passes(cs[i])
}

function extractVerdict(p: J): Pick
{
  if !p.JObj? && !p.JArr? then Pick(MNull, MNull)
  else
    var vr := get(p, "verification_result");
    if !vr.JUndef? && !vr.JNull? then Pick(MStr(if vr.JStr? then vr.s else jsonText(vr)), MStr("verification_result"))
    else
      var op := if truthy(get(p, "output_payload")) then get(p, "output_payload") else p;
      var k := pickKey(p, op, verdictKeys());
      if k.v != MNull then k
      else if get(op, "checks").JArr? && |get(op, "checks").items| > 0 then
        var cs := get(op, "checks").items;
        Pick(MStr(if allPass(cs) then "PASS (all checks)" else "FAIL (" + natStr(failedCount(cs)) + " check(s) failed)"), MStr("derived from output_payload.checks[]"))
      else Pick(MNull, MNull)
}

function bundleOf(p: J, asOf: MaybeInt): Bundle
{
  var vd := extractVerdict(p);
  Bundle(classify(p), fieldsOf(p, 0), fieldsOf(p, 1), canonOf(p, asOf), vd.v, vd.src)
}

// --- shapes outside the model ---
// Inputs on which the tool throws, plus text whose sort order or coercion the
// model does not reproduce (code units from U+D800, objects coerced to text).

predicate plainText(s: seq<char>)
{
  forall i :: 0 <= i < |s| ==> (s[i] as int) < 55296
}

function badTree(j: J, depth: nat): bool
  decreases j
{
  depth > 200 ||
  match j
  case JStr(s, _) => !plainText(s)
  case JArr(items) => badItems(items, depth + 1)
  case JObj(ms) => badMembers(ms, depth + 1)
  case JOdd => true
  case _ => false
}

function badItems(items: seq<J>, depth: nat): bool
  decreases items
{
  |items| > 0 && (badTree(items[0], depth) || badItems(items[1..], depth))
}

function badMembers(ms: seq<Member>, depth: nat): bool
  decreases ms
{
  |ms| > 0 && (!plainText(ms[0].k) || ms[0].k == "__proto__" || badTree(ms[0].v, depth) || badMembers(ms[1..], depth))
}

predicate badIdList(j: J)
{
  truthy(j) && (!j.JArr? || exists i :: 0 <= i < |j.items| && !scalar(j.items[i]))
}

predicate badRecord(r: J)
{
  r.JNull? || r.JUndef? || !scalar(signer(r)) || (typeIs(r, "override") && get(get(r, "override"), "expiry").JArr?)
}

predicate badBundle(p: J)
{
  classify(p) == "unknown" ||
  (classify(p) == "evidence_bundle" && (badIdList(get(p, "approvers")) || badIdList(get(p, "reviewers")) || !scalar(get(p, "exception_rationale")) || (truthy(get(p, "subject_hash")) && !get(p, "subject_hash").JStr? && !get(p, "subject_hash").JNum?))) ||
  (classify(p) != "evidence_bundle" && (
    var r := recordsOf(p);
    (r.JStr? && |r.s| > 0) || (r.JObj? && truthy(get(r, "length"))) ||
    (useRecords(p) && ((exists i :: 0 <= i < |r.items| && badRecord(r.items[i])) || (truthy(firstSubject(r.items)) && !firstSubject(r.items).JStr? && !firstSubject(r.items).JNum?))) ||
    (!useRecords(p) && haRec(p) && !scalar(signer(get(get(p, "output_payload"), "ha_record"))))))
}

function asOfOf(pp: J): MaybeInt
{
  var a := get(pp, "as_of");
  if a.JStr? then a.date else NoInt
}

function sideA(pp: J): Bundle { bundleOf(get(pp, "bundle_a"), asOfOf(pp)) }

function sideB(pp: J): Bundle { bundleOf(get(pp, "bundle_b"), asOfOf(pp)) }

predicate outside(pp: J)
{
  var a := get(pp, "bundle_a");
  var b := get(pp, "bundle_b");
  var asOf := get(pp, "as_of");
  !pp.JObj? || badTree(pp, 0) || a.JUndef? || a.JNull? || b.JUndef? || b.JNull? ||
  (!asOf.JUndef? && !asOf.JNull? && (!asOf.JStr? || asOf.date == NoInt)) ||
  badBundle(a) || badBundle(b) ||
  ((anyOverride(fieldsOf(a, 3)) || anyOverride(fieldsOf(b, 3))) && (asOf.JUndef? || asOf.JNull?))
}

// --- scored entry point ---

method TwinCompute(pp: J) returns (o: Out)
  ensures 0 <= o.changedCount && o.changedCount <= 4
  ensures o.identical <==> o.changedCount == 0
  ensures o.differClass <==> o.classA != o.classB
  ensures o.classA == sideA(pp).cls && o.classB == sideB(pp).cls
  ensures o.hashes.countA == |sideA(pp).hashes| && o.hashes.countB == |sideB(pp).hashes|
  ensures o.hashes.status == "absent" <==> (o.hashes.countA == 0 && o.hashes.countB == 0)
  ensures o.hashes.status == "changed" <==> |o.hashes.rows| > 0
  ensures o.hashes.rows == diffRows(sideA(pp).hashes, sideB(pp).hashes)
  ensures o.versions.countA == |sideA(pp).versions| && o.versions.countB == |sideB(pp).versions|
  ensures o.versions.status == "absent" <==> (o.versions.countA == 0 && o.versions.countB == 0)
  ensures o.versions.status == "changed" <==> |o.versions.rows| > 0
  ensures o.account.shapeA == sideA(pp).canon.shape && o.account.shapeB == sideB(pp).canon.shape
  ensures o.account.subjectA == sideA(pp).canon.subject && o.account.subjectB == sideB(pp).canon.subject
  ensures o.account.countsA.approvals == |sideA(pp).canon.approvals| && o.account.countsB.approvals == |sideB(pp).canon.approvals|
  ensures o.account.thrCountA == |keysOf(sideA(pp).canon.thresholds)| && o.account.thrCountB == |keysOf(sideB(pp).canon.thresholds)|
  ensures o.account.status == "changed" <==> |o.account.rows| > 0
  ensures o.account.status == "absent" <==> (o.account.shapeA == "none" && o.account.shapeB == "none" && |o.account.rows| == 0)
  ensures o.verdict.valueA == sideA(pp).verdictVal && o.verdict.valueB == sideB(pp).verdictVal
  ensures o.verdict.status == "absent" <==> (o.verdict.valueA == MNull && o.verdict.valueB == MNull)
  ensures o.verdict.status == "unchanged" ==> o.verdict.valueA == o.verdict.valueB
  ensures o.verdict.regressed <==> o.verdict.status == "regressed"
  ensures o.verdict.regressed <==> (o.verdict.valueA != o.verdict.valueB && failLike(o.verdict.valueB) && !failLike(o.verdict.valueA))
  ensures isChangedStatus(o.hashes.status) ==> 1 <= o.changedCount
  ensures isChangedStatus(o.versions.status) ==> 1 <= o.changedCount
  ensures o.account.status == "changed" ==> 1 <= o.changedCount
  ensures o.verdict.status == "regressed" ==> 1 <= o.changedCount
  ensures o.changedCount == (if |o.hashes.rows| > 0 then 1 else 0) + (if |o.versions.rows| > 0 then 1 else 0) + (if |o.account.rows| > 0 then 1 else 0) + (if o.verdict.valueA != o.verdict.valueB then 1 else 0)
  ensures o.versions.rows == diffRows(sideA(pp).versions, sideB(pp).versions)
  ensures o.account.rows == accRows(sideA(pp).canon, sideB(pp).canon, asOfOf(pp))
{
  var asOf := asOfOf(pp);
  var a := sideA(pp);
  var b := sideB(pp);
  var h := sectionOf(a.hashes, b.hashes);
  var v := sectionOf(a.versions, b.versions);
  var ac := accountOf(a.canon, b.canon, asOf);
  var reg := isRegressed(a.verdictVal, b.verdictVal);
  var vd := Verdict(a.verdictVal, a.verdictSrc, b.verdictVal, b.verdictSrc, verdictStatus(a.verdictVal, b.verdictVal, reg), reg);
  var cc := (if isChangedStatus(h.status) then 1 else 0) +
            (if isChangedStatus(v.status) then 1 else 0) +
            (if isChangedStatus(ac.status) then 1 else 0) +
            (if isChangedStatus(vd.status) then 1 else 0);
  o := Out(a.cls, b.cls, a.cls != b.cls, h, v, ac, vd, cc, cc == 0, outside(pp));
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

// --- non-vacuous concrete witness lemmas ---

function v1Hashes(): seq<Field>
{
  [Field("execution_hash", VStr("sha256:1111111111111111111111111111111111111111111111111111111111111111"))]
}

function v2HashesA(): seq<Field>
{
  [Field("execution_hash", VStr("sha256:2222222222222222222222222222222222222222222222222222222222222222"))]
}

function v2HashesB(): seq<Field>
{
  [Field("execution_hash", VStr("sha256:3333333333333333333333333333333333333333333333333333333333333333"))]
}

lemma WitnessIdenticalArtifacts()
  ensures sectionOf(v1Hashes(), v1Hashes()).status == "unchanged"
  ensures sectionOf(v1Hashes(), v1Hashes()).rows == []
  ensures sectionOf(v1Hashes(), v1Hashes()).countA == 1
  ensures verdictStatus(MStr("PASS"), MStr("PASS"), false) == "unchanged"
  ensures isRegressed(MStr("PASS"), MStr("PASS")) == false
  ensures isChangedStatus("unchanged") == false
{
  reveal sectionOf();
  reveal diffRows();
  reveal buildRows();
  reveal keysOf();
  reveal sortKeys();
  reveal insertSorted();
  reveal dedup();
  reveal hasKey();
  reveal getMV();
  reveal lexLe();
  assert v1Hashes() == [Field("execution_hash", VStr("sha256:1111111111111111111111111111111111111111111111111111111111111111"))];
  assert |v1Hashes()| == 1;
  assert keysOf(v1Hashes()) + keysOf(v1Hashes()) == ["execution_hash", "execution_hash"];
  assert sortKeys(["execution_hash"]) == ["execution_hash"];
  assert sortKeys(["execution_hash", "execution_hash"]) == ["execution_hash", "execution_hash"];
  assert dedup(["execution_hash", "execution_hash"]) == ["execution_hash"];
  assert buildRows(v1Hashes(), v1Hashes(), ["execution_hash"]) == [];
  assert diffRows(v1Hashes(), v1Hashes()) == [];
}

lemma WitnessRegressedVerdict()
  ensures isRegressed(MStr("PASS"), MStr("FAIL")) == true
  ensures verdictStatus(MStr("PASS"), MStr("FAIL"), true) == "regressed"
  ensures failLikeStr("FAIL") == true
  ensures failLikeStr("PASS") == false
  ensures failLikeStr("HOLD pending") == true
  ensures failLikeStr("accept") == false
  ensures sectionOf(v2HashesA(), v2HashesB()).status == "changed"
  ensures sectionOf(v2HashesA(), v2HashesB()).rows == [Row("execution_hash", "changed", MStr("sha256:2222222222222222222222222222222222222222222222222222222222222222"), MStr("sha256:3333333333333333333333333333333333333333333333333333333333333333"))]
{
  reveal sectionOf();
  reveal diffRows();
  reveal buildRows();
  reveal keysOf();
  reveal sortKeys();
  reveal insertSorted();
  reveal dedup();
  reveal hasKey();
  reveal getMV();
  reveal lexLe();
  assert |v2HashesA()| == 1 && |v2HashesB()| == 1;
  assert keysOf(v2HashesA()) == ["execution_hash"];
  assert keysOf(v2HashesB()) == ["execution_hash"];
  assert keysOf(v2HashesA()) + keysOf(v2HashesB()) == ["execution_hash", "execution_hash"];
  assert sortKeys(["execution_hash"]) == ["execution_hash"];
  assert sortKeys(["execution_hash", "execution_hash"]) == ["execution_hash", "execution_hash"];
  assert dedup(["execution_hash", "execution_hash"]) == ["execution_hash"];
  assert buildRows(v2HashesA(), v2HashesB(), ["execution_hash"]) == [Row("execution_hash", "changed", MStr("sha256:2222222222222222222222222222222222222222222222222222222222222222"), MStr("sha256:3333333333333333333333333333333333333333333333333333333333333333"))];
  assert diffRows(v2HashesA(), v2HashesB()) == [Row("execution_hash", "changed", MStr("sha256:2222222222222222222222222222222222222222222222222222222222222222"), MStr("sha256:3333333333333333333333333333333333333333333333333333333333333333"))];
}

lemma WitnessOverrideExpiryBoundary()
  ensures overrideState(YesInt(2), YesInt(1)) == "(active)"
  ensures overrideState(YesInt(1), YesInt(1)) == "(expired)"
  ensures overrideState(YesInt(2), NoInt) == "(freshness unknown)"
  ensures tagOverrides(["approver::did:key:z6MkO"], [YesInt(2)], YesInt(1)) == ["approver::did:key:z6MkO(active)"]
  ensures tagOverrides(["approver::did:key:z6MkO"], [YesInt(1)], YesInt(1)) == ["approver::did:key:z6MkO(expired)"]
{
  assert [YesInt(2)][0] == YesInt(2) && [YesInt(2)][1..] == [] && 0 < |[YesInt(2)]|;
  assert [YesInt(1)][0] == YesInt(1) && [YesInt(1)][1..] == [] && 0 < |[YesInt(1)]|;
  reveal tagOverrides();
  assert "approver::did:key:z6MkO" + "(active)" == "approver::did:key:z6MkO(active)";
  assert "approver::did:key:z6MkO" + "(expired)" == "approver::did:key:z6MkO(expired)";
}

lemma WitnessOverrideSetRowsDiff()
  ensures setRows("override: ", ["a(active)"], ["a(expired)"]) ==
           [Row("override: a(active)", "removed", MStr("present"), MNull),
            Row("override: a(expired)", "added", MNull, MStr("present"))]
{
  assert !("a(active)" in ["a(expired)"]);
  assert !("a(expired)" in ["a(active)"]);
  reveal removedRows();
  reveal removedRows();
  reveal addedRows();
  reveal addedRows();
  assert removedRows("override: ", [], ["a(expired)"]) == [];
  assert addedRows("override: ", [], ["a(active)"]) == [];
  assert "override: " + "a(active)" == "override: a(active)";
  assert "override: " + "a(expired)" == "override: a(expired)";
  assert removedRows("override: ", ["a(active)"], ["a(expired)"]) == [Row("override: a(active)", "removed", MStr("present"), MNull)];
  assert addedRows("override: ", ["a(expired)"], ["a(active)"]) == [Row("override: a(expired)", "added", MNull, MStr("present"))];
}

lemma WitnessNumberVsStringIsADiff()
  ensures sectionOf([Field("execution_hash", VNum(111))], [Field("execution_hash", VStr("111"))]).rows ==
           [Row("execution_hash", "changed", MNum(111), MStr("111"))]
  ensures sectionOf([Field("execution_hash", VNum(111))], [Field("execution_hash", VStr("111"))]).status == "changed"
  ensures getMV([Field("execution_hash", VNum(111))], "execution_hash") == MNum(111)
  ensures getMV([Field("execution_hash", VStr("111"))], "execution_hash") == MStr("111")
{
  reveal sectionOf();
  reveal diffRows();
  reveal buildRows();
  reveal keysOf();
  reveal sortKeys();
  reveal insertSorted();
  reveal dedup();
  reveal hasKey();
  reveal getMV();
  reveal lexLe();
  assert [Field("execution_hash", VNum(111))][0] == Field("execution_hash", VNum(111));
  assert [Field("execution_hash", VStr("111"))][0] == Field("execution_hash", VStr("111"));
  assert MNum(111) != MStr("111");
  assert keysOf([Field("execution_hash", VNum(111))]) + keysOf([Field("execution_hash", VStr("111"))]) == ["execution_hash", "execution_hash"];
  assert sortKeys(["execution_hash"]) == ["execution_hash"];
  assert sortKeys(["execution_hash", "execution_hash"]) == ["execution_hash", "execution_hash"];
  assert dedup(["execution_hash", "execution_hash"]) == ["execution_hash"];
  assert buildRows([Field("execution_hash", VNum(111))], [Field("execution_hash", VStr("111"))], ["execution_hash"]) == [Row("execution_hash", "changed", MNum(111), MStr("111"))];
  assert diffRows([Field("execution_hash", VNum(111))], [Field("execution_hash", VStr("111"))]) ==
           [Row("execution_hash", "changed", MNum(111), MStr("111"))];
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert 0 <= o.changedCount && o.changedCount <= 4;
  assert o.identical <==> o.changedCount == 0;
  assert o.differClass <==> o.classA != o.classB;
  assert o.classA == sideA(pp).cls && o.classB == sideB(pp).cls;
  assert o.hashes.countA == |sideA(pp).hashes| && o.hashes.countB == |sideB(pp).hashes|;
  assert o.hashes.status == "absent" <==> (o.hashes.countA == 0 && o.hashes.countB == 0);
  assert o.hashes.status == "changed" <==> |o.hashes.rows| > 0;
  assert o.hashes.rows == diffRows(sideA(pp).hashes, sideB(pp).hashes);
  assert o.versions.countA == |sideA(pp).versions| && o.versions.countB == |sideB(pp).versions|;
  assert o.versions.status == "absent" <==> (o.versions.countA == 0 && o.versions.countB == 0);
  assert o.versions.status == "changed" <==> |o.versions.rows| > 0;
  assert o.account.shapeA == sideA(pp).canon.shape && o.account.shapeB == sideB(pp).canon.shape;
  assert o.account.subjectA == sideA(pp).canon.subject && o.account.subjectB == sideB(pp).canon.subject;
  assert o.account.countsA.approvals == |sideA(pp).canon.approvals| && o.account.countsB.approvals == |sideB(pp).canon.approvals|;
  assert o.account.thrCountA == |keysOf(sideA(pp).canon.thresholds)| && o.account.thrCountB == |keysOf(sideB(pp).canon.thresholds)|;
  assert o.account.status == "changed" <==> |o.account.rows| > 0;
  assert o.account.status == "absent" <==> (o.account.shapeA == "none" && o.account.shapeB == "none" && |o.account.rows| == 0);
  assert o.verdict.valueA == sideA(pp).verdictVal && o.verdict.valueB == sideB(pp).verdictVal;
  assert o.verdict.status == "absent" <==> (o.verdict.valueA == MNull && o.verdict.valueB == MNull);
  assert o.verdict.status == "unchanged" ==> o.verdict.valueA == o.verdict.valueB;
  assert o.verdict.regressed <==> o.verdict.status == "regressed";
  assert o.verdict.regressed <==> (o.verdict.valueA != o.verdict.valueB && failLike(o.verdict.valueB) && !failLike(o.verdict.valueA));
  assert isChangedStatus(o.hashes.status) ==> 1 <= o.changedCount;
  assert isChangedStatus(o.versions.status) ==> 1 <= o.changedCount;
  assert o.account.status == "changed" ==> 1 <= o.changedCount;
  assert o.verdict.status == "regressed" ==> 1 <= o.changedCount;
  assert o.changedCount == (if |o.hashes.rows| > 0 then 1 else 0) + (if |o.versions.rows| > 0 then 1 else 0) + (if |o.account.rows| > 0 then 1 else 0) + (if o.verdict.valueA != o.verdict.valueB then 1 else 0);
  assert o.versions.rows == diffRows(sideA(pp).versions, sideB(pp).versions);
  assert o.account.rows == accRows(sideA(pp).canon, sideB(pp).canon, asOfOf(pp));
}
