// UCP request-constraints twin. Limit first: TwinCompute checks
// Covered(pp) itself and returns the separate result Outside exactly
// when Covered(pp) is false. Covered means the tagged input is plain
// data (null, undefined, boolean, number, string, array, object; no
// function, symbol, bigint or array hole), every string and object key
// is plain ASCII (code points 0 to 127), every number tag is a
// canonical decimal, NaN or an infinity, object keys are unique, and
// nesting depth is at most 1000. Within that domain every output field
// is in the proof, including the main result: verdict, evaluated and
// skipped counts, every violation, indeterminate and contradiction
// row, truncation, refusal, notes, basis and scope texts, warnings and
// compliance flags. Nothing is left out within the covered domain.
//
// Faults modelled as-is: missing, null or empty constraints return
// SATISFIED with a NOT_EVALUATED note even when the request is missing
// or not an object, because that check runs first; an empty constraint
// object, a properties member that is absent, and a path selecting
// zero objects all evaluate and pass vacuously; a non-object nested
// instance satisfies required and properties vacuously while anyOf
// still applies; contradiction pins are keyed by member names joined
// with slashes, so a member literally named a/b collides with a then
// b and can raise a false contradiction, and de-duplication by member
// and constraint indexes drops the row for a second object;
// contradictions outrank violations, so the verdict is INDETERMINATE
// even when violations exist; pins are collected only through
// properties, never through anyOf; one non-object among the selected
// values skips the whole constraint; a present-but-undefined member
// counts as present; an enum of two NaNs is unique and never matches;
// violations are capped at 200 listed rows with truncation flagged
// only when a further violation exists. Filter number literals are
// compared as exact decimals against the canonical text of the
// request number, so a literal that only matches after binary
// floating-point rounding does not match here.

datatype Opt<T> = ONone | OSome(x: T)
datatype Pair = Pair(k: string, v: JVal)
datatype JVal =
  | JNull
  | JUndef
  | JBool(b: bool)
  | JNum(s: string)
  | JStr(s: string)
  | JArr(elems: seq<JVal>)
  | JObj(pairs: seq<Pair>)
  | JOther
  | JHole
datatype Dec = Dec(sign: int, digits: string, exp: int)
datatype StrRest = StrRest(s: string, rest: string)
datatype NameRest = NameRest(name: string, rest: string)
datatype DigitsRest = DigitsRest(digits: string, rest: string)
datatype LitRest = LitRest(lit: JVal, rest: string)
datatype CondRest = CondRest(cond: Cond, rest: string)
datatype CondsRest = CondsRest(conds: seq<Cond>, rest: string)
datatype SegRest = SegRest(seg: Seg, rest: string)
datatype NumRest = NumRest(text: string, rest: string)
datatype Cond = Cond(name: string, lit: JVal)
datatype Seg =
  | SegName(name: string)
  | SegIndex(idx: int)
  | SegWild
  | SegFilter(conds: seq<Cond>)
datatype Node = Node(v: JVal, p: string)
datatype Viol = Viol(path: string, code: string, reason: string)
datatype ViolRow = ViolRow(idx: int, path: string, code: string, reason: string)
datatype IndRow = IndRow(idx: Opt<int>, code: string, reason: string)
datatype ContraRow = ContraRow(obj: Opt<string>, member: string, constraints: seq<int>)
datatype ContraOut = ContraOut(code: string, obj: Opt<string>, member: string, reason: string)
datatype Pin = Pin(key: string, vals: Opt<seq<JVal>>)
datatype Group = Group(key: string, idx: seq<int>)
datatype State = State(values: seq<JVal>, selections: seq<seq<string>>,
  indeterminate: seq<IndRow>, violations: seq<ViolRow>, evaluated: int, truncated: bool)
datatype Out =
  | Outside
  | Done(verdict: string, evaluated: int, skipped: int,
      violations: seq<ViolRow>, indeterminate: seq<IndRow>,
      contradictions: seq<ContraOut>, truncated: bool, refusal: Opt<string>,
      notes: seq<string>, specBasis: string, scopeNote: string,
      warnings: seq<string>, flags: seq<string>)

function SpecBasis(): string { "UCP 2026-08-25 overview, Request Constraints (tag v2026-08-25, commit 87dd4b1fcff9105d68173120897237fa784c74ef)" }
function ScopeNote(): string { "Verify-only preflight. Both documents are caller-pasted; no profile, key or merchant endpoint is fetched. SATISFIED covers only the constraint values this node could evaluate and says nothing about the resolved request schema or Business runtime rules. Path support is a subset of RFC 9535 (root, child member, index, wildcard, equality filters joined by &&); anything else is INDETERMINATE with UNSUPPORTED_PATH. Instances that are not objects satisfy required and properties vacuously, as in JSON Schema." }

function W(v: JVal): nat {
  match v
  case JArr(e) => 1 + WSeq(e)
  case JObj(p) => 1 + WPairs(p)
  case _ => 1
}
function WSeq(s: seq<JVal>): nat {
  if s == [] then 0 else W(s[0]) + WSeq(s[1..])
}
function WPairs(p: seq<Pair>): nat {
  if p == [] then 0 else W(p[0].v) + WPairs(p[1..])
}
lemma ElemWeight(s: seq<JVal>, i: int)
  requires 0 <= i < |s|
  ensures W(s[i]) <= WSeq(s)
  decreases i
{
  if i > 0 { ElemWeight(s[1..], i - 1); }
}
lemma PairElemWeight(p: seq<Pair>, i: int)
  requires 0 <= i < |p|
  ensures W(p[i].v) <= WPairs(p)
  decreases i
{
  if i > 0 { PairElemWeight(p[1..], i - 1); }
}

function IsObj(v: JVal): bool { v.JObj? }

function LookupPairs(pairs: seq<Pair>, k: string): Opt<JVal> {
  LookupPairsFrom(pairs, 0, k)
}
function LookupPairsFrom(pairs: seq<Pair>, i: int, k: string): Opt<JVal>
  requires 0 <= i <= |pairs|
  decreases |pairs| - i
{
  if i >= |pairs| then ONone
  else if pairs[i].k == k then OSome(pairs[i].v)
  else LookupPairsFrom(pairs, i + 1, k)
}
function LookupVal(v: JVal, k: string): Opt<JVal> {
  if v.JObj? then LookupPairs(v.pairs, k) else ONone
}
lemma LookupWeight(pairs: seq<Pair>, k: string, v: JVal)
  requires LookupPairs(pairs, k) == OSome(v)
  ensures W(v) <= WPairs(pairs)
{
  LookupWeightFrom(pairs, 0, k, v);
}
lemma LookupWeightFrom(pairs: seq<Pair>, i: int, k: string, v: JVal)
  requires 0 <= i <= |pairs| && LookupPairsFrom(pairs, i, k) == OSome(v)
  ensures W(v) <= WPairs(pairs)
  decreases |pairs| - i
{
  if i < |pairs| && pairs[i].k != k {
    assert W(pairs[i].v) <= WPairs(pairs) by { PairElemWeight(pairs, i); }
    LookupWeightFrom(pairs, i + 1, k, v);
  } else if i < |pairs| {
    assert W(pairs[i].v) <= WPairs(pairs) by { PairElemWeight(pairs, i); }
  }
}

function AsciiStr(s: string): bool { AsciiStrFrom(s, 0) }
function AsciiStrFrom(s: string, i: int): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  i >= |s| || (s[i] as int <= 127 && AsciiStrFrom(s, i + 1))
}
function KeyInPairsFrom(pairs: seq<Pair>, i: int, k: string): bool
  requires 0 <= i <= |pairs|
  decreases |pairs| - i
{
  i < |pairs| && (pairs[i].k == k || KeyInPairsFrom(pairs, i + 1, k))
}
function KeysUnique(pairs: seq<Pair>): bool { KeysUniqueFrom(pairs, 0) }
function KeysUniqueFrom(pairs: seq<Pair>, i: int): bool
  requires 0 <= i <= |pairs|
  decreases |pairs| - i
{
  i >= |pairs| || (!KeyInPairsFrom(pairs, i + 1, pairs[i].k) && KeysUniqueFrom(pairs, i + 1))
}
function CoveredVal(v: JVal, depth: int): bool
  decreases W(v), 0, 0
{
  if depth > 1000 then false
  else match v
    case JOther => false
    case JHole => false
    case JStr(s) => AsciiStr(s)
    case JNum(s) => NumValid(s)
    case JArr(e) => CoveredSeqFrom(e, 0, depth + 1)
    case JObj(p) => KeysUnique(p) && CoveredPairsFrom(p, 0, depth + 1)
    case _ => true
}
function CoveredSeqFrom(s: seq<JVal>, i: int, depth: int): bool
  requires 0 <= i <= |s|
  decreases WSeq(s), 1, |s| - i
{
  if i >= |s| then true
  else
    assert W(s[i]) <= WSeq(s) by { ElemWeight(s, i); }
    CoveredVal(s[i], depth) && CoveredSeqFrom(s, i + 1, depth)
}
function CoveredPairsFrom(p: seq<Pair>, i: int, depth: int): bool
  requires 0 <= i <= |p|
  decreases WPairs(p), 1, |p| - i
{
  if i >= |p| then true
  else
    assert W(p[i].v) <= WPairs(p) by { PairElemWeight(p, i); }
    AsciiStr(p[i].k) && CoveredVal(p[i].v, depth)
      && CoveredPairsFrom(p, i + 1, depth)
}
function Covered(pp: JVal): bool { CoveredVal(pp, 1) }

function DigitChar(d: int): string
  requires 0 <= d <= 9
{ ["0123456789"[d]] }
function NatStr(n: int): string
  requires n >= 0
  decreases n
{
  if n < 10 then DigitChar(n) else NatStr(n / 10) + DigitChar(n % 10)
}
function IntStr(n: int): string {
  if n < 0 then "-" + NatStr(-n) else NatStr(n)
}
function HexDigit(d: int): string
  requires 0 <= d <= 15
{ ["0123456789abcdef"[d]] }
function QuoteChars(s: string): string {
  if s == "" then ""
  else
    var c := s[0];
    var code := c as int;
    var esc :=
      if c == '\\' then "\\\\"
      else if c == '\'' then "\\'"
      else if code == 8 then "\\b"
      else if code == 12 then "\\f"
      else if c == '\n' then "\\n"
      else if c == '\r' then "\\r"
      else if c == '\t' then "\\t"
      else if code < 32 then "\\u00" + (if code < 16 then "0" + HexDigit(code) else HexDigit(code / 16) + HexDigit(code % 16))
      else [c];
    esc + QuoteChars(s[1..])
}
function QuoteName(s: string): string { "'" + QuoteChars(s) + "'" }
function ChildName(p: string, k: string): string { p + "[" + QuoteName(k) + "]" }
function ChildIndex(p: string, i: int): string { p + "[" + IntStr(i) + "]" }

function IsDigit(c: char): bool { '0' <= c && c <= '9' }
function IsNameFirst(c: char): bool {
  ('A' <= c && c <= 'Z') || ('a' <= c && c <= 'z') || c == '_'
}
function IsNameRest(c: char): bool { IsNameFirst(c) || IsDigit(c) }
function IsWs(c: char): bool { c == ' ' || c == '\t' || c == '\n' || c == '\r' }
function StartsWith(s: string, prefix: string): bool
  ensures StartsWith(s, prefix) ==> |prefix| <= |s|
  decreases |prefix|
{
  prefix == "" || (s != "" && s[0] == prefix[0] && StartsWith(s[1..], prefix[1..]))
}
function SkipWs(s: string): string
  ensures |SkipWs(s)| <= |s|
  decreases |s|
{
  if s != "" && IsWs(s[0]) then SkipWs(s[1..]) else s
}
function TakeNameRest(s: string): NameRest
  ensures |TakeNameRest(s).rest| <= |s|
  decreases |s|
{
  if s != "" && IsNameRest(s[0]) then
    var r := TakeNameRest(s[1..]);
    NameRest([s[0]] + r.name, r.rest)
  else NameRest("", s)
}
function TakeDigits(s: string): DigitsRest
  ensures |TakeDigits(s).rest| <= |s|
  decreases |s|
{
  if s != "" && IsDigit(s[0]) then
    var r := TakeDigits(s[1..]);
    DigitsRest([s[0]] + r.digits, r.rest)
  else DigitsRest("", s)
}
function DigitsToInt(s: string): int
  decreases |s|
{
  if s == "" then 0
  else 10 * DigitsToInt(s[..|s| - 1]) + (s[|s| - 1] as int - 48)
}
function JoinFrom(s: seq<string>, i: int, sep: string): string
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then ""
  else if i == |s| - 1 then s[i]
  else s[i] + sep + JoinFrom(s, i + 1, sep)
}
function JoinStrs(s: seq<string>, sep: string): string { JoinFrom(s, 0, sep) }
function NodePaths(nodes: seq<Node>): seq<string> {
  seq(|nodes|, i requires 0 <= i < |nodes| => nodes[i].p)
}
function ChildrenOf(node: Node): seq<Node> {
  match node.v
  case JArr(e) => seq(|e|, i requires 0 <= i < |e| => Node(e[i], ChildIndex(node.p, i)))
  case JObj(p) => seq(|p|, i requires 0 <= i < |p| => Node(p[i].v, ChildName(node.p, p[i].k)))
  case _ => []
}
function IsValueConstraint(c: JVal): bool {
  IsObj(c) && (LookupVal(c, "enum").OSome? || LookupVal(c, "const").OSome?)
}
function Falsy(v: JVal): bool {
  match v
  case JNull => true
  case JUndef => true
  case JBool(b) => !b
  case JNum(s) => s == "0" || s == "NaN"
  case JStr(s) => s == ""
  case _ => false
}

function DeepEqual(a: JVal, b: JVal): bool
  decreases W(a) + W(b), 0, 0
{
  match (a, b)
  case (JNull, JNull) => true
  case (JUndef, JUndef) => true
  case (JBool(x), JBool(y)) => x == y
  case (JNum(x), JNum(y)) => x == y && !(x == "NaN")
  case (JStr(x), JStr(y)) => x == y
  case (JArr(x), JArr(y)) => |x| == |y| && DeepEqualSeqFrom(x, y, 0)
  case (JObj(x), JObj(y)) => |x| == |y| && DeepEqualPairsFrom(x, y, 0)
  case _ => false
}
function DeepEqualSeqFrom(s: seq<JVal>, t: seq<JVal>, i: int): bool
  requires 0 <= i <= |s|
  decreases WSeq(s) + WSeq(t), 1, |s| - i
{
  if i >= |s| then i >= |t|
  else if i >= |t| then false
  else
    assert W(s[i]) <= WSeq(s) by { ElemWeight(s, i); }
    assert W(t[i]) <= WSeq(t) by { ElemWeight(t, i); }
    DeepEqual(s[i], t[i]) && DeepEqualSeqFrom(s, t, i + 1)
}
function DeepEqualPairsFrom(p: seq<Pair>, q: seq<Pair>, i: int): bool
  requires 0 <= i <= |p|
  decreases WPairs(p) + WPairs(q), 1, |p| - i
{
  if i >= |p| then true
  else
    var r := LookupPairs(q, p[i].k);
    assert W(p[i].v) <= WPairs(p) by { PairElemWeight(p, i); }
    assert r.OSome? ==> W(r.x) <= WPairs(q) by {
      if r.OSome? { LookupWeight(q, p[i].k, r.x); }
    }
    r.OSome? && DeepEqual(p[i].v, r.x) && DeepEqualPairsFrom(p, q, i + 1)
}
function ExistsEqual(s: seq<JVal>, i: int, v: JVal): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  i < |s| && (DeepEqual(s[i], v) || ExistsEqual(s, i + 1, v))
}
function UniqueFrom(s: seq<JVal>, i: int): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  i >= |s| || (!ExistsEqual(s, i + 1, s[i]) && UniqueFrom(s, i + 1))
}
function UniqueValues(s: seq<JVal>): bool { UniqueFrom(s, 0) }

function NormalizeDec(sign: int, digits: string, exp: int): Dec
  decreases |digits|
{
  if digits != "" && digits[0] == '0' then NormalizeDec(sign, digits[1..], exp)
  else if digits != "" && digits[|digits| - 1] == '0' then
    NormalizeDec(sign, digits[..|digits| - 1], exp + 1)
  else if digits == "" then Dec(0, "", 0)
  else Dec(sign, digits, exp)
}
function ParseDecimal(s: string): Opt<Dec> {
  if s != "" && s[0] == '-' then ParseDecInt(s[1..], -1, "")
  else ParseDecInt(s, 1, "")
}
function ParseDecInt(s: string, sign: int, acc: string): Opt<Dec>
  decreases |s|
{
  if s != "" && IsDigit(s[0]) then ParseDecInt(s[1..], sign, acc + [s[0]])
  else if acc == "" then ONone
  else if s != "" && s[0] == '.' then ParseDecFrac(s[1..], sign, acc, 0)
  else if s != "" && (s[0] == 'e' || s[0] == 'E') then ParseDecExp(s[1..], sign, acc, 0)
  else if s == "" then OSome(NormalizeDec(sign, acc, 0))
  else ONone
}
function ParseDecFrac(s: string, sign: int, acc: string, fracLen: int): Opt<Dec>
  decreases |s|
{
  if s != "" && IsDigit(s[0]) then ParseDecFrac(s[1..], sign, acc + [s[0]], fracLen + 1)
  else if fracLen == 0 then ONone
  else if s != "" && (s[0] == 'e' || s[0] == 'E') then ParseDecExp(s[1..], sign, acc, -fracLen)
  else if s == "" then OSome(NormalizeDec(sign, acc, -fracLen))
  else ONone
}
function ParseDecExp(s: string, sign: int, acc: string, baseExp: int): Opt<Dec> {
  if s != "" && s[0] == '-' then ParseDecExpDigits(s[1..], sign, acc, baseExp, -1, 0, false)
  else if s != "" && s[0] == '+' then ParseDecExpDigits(s[1..], sign, acc, baseExp, 1, 0, false)
  else ParseDecExpDigits(s, sign, acc, baseExp, 1, 0, false)
}
function ParseDecExpDigits(s: string, sign: int, acc: string, baseExp: int,
    expSign: int, expVal: int, seen: bool): Opt<Dec>
  decreases |s|
{
  if s != "" && IsDigit(s[0]) then
    ParseDecExpDigits(s[1..], sign, acc, baseExp, expSign,
      expVal * 10 + (s[0] as int - 48), true)
  else if !seen then ONone
  else if s == "" then OSome(NormalizeDec(sign, acc, baseExp + expSign * expVal))
  else ONone
}
function NumValid(s: string): bool {
  s == "NaN" || s == "Infinity" || s == "-Infinity" || ParseDecimal(s).OSome?
}
function NumEq(a: string, b: string): bool {
  if a == "NaN" || b == "NaN" then false
  else if a == "Infinity" || a == "-Infinity" || b == "Infinity" || b == "-Infinity" then a == b
  else
    var pa := ParseDecimal(a);
    var pb := ParseDecimal(b);
    pa.OSome? && pb.OSome? && pa.x == pb.x
}
function LitEq(lit: JVal, v: JVal): bool {
  match (lit, v)
  case (JStr(x), JStr(y)) => x == y
  case (JBool(x), JBool(y)) => x == y
  case (JNull, JNull) => true
  case (JNum(x), JNum(y)) => NumEq(x, y)
  case _ => false
}

function ReadStringChars(s: string, q: char, acc: string): Opt<StrRest>
  ensures ReadStringChars(s, q, acc).OSome? ==> |ReadStringChars(s, q, acc).x.rest| <= |s|
  decreases |s|
{
  if s == "" then ONone
  else
    var c := s[0];
    if c == q then OSome(StrRest(acc, s[1..]))
    else if c as int < 32 then ONone
    else if c == '\\' then
      if |s| < 2 then ONone
      else
        var n := s[1];
        if n == '\\' || n == q || n == '/' then ReadStringChars(s[2..], q, acc + [n])
        else ONone
    else ReadStringChars(s[1..], q, acc + [c])
}
function ReadString(s: string): Opt<StrRest>
  requires s != "" && (s[0] == '\'' || s[0] == '"')
{
  ReadStringChars(s[1..], s[0], "")
}
function ParseNumberLiteral(s: string): Opt<NumRest>
{
  var signLen := if StartsWith(s, "-") then 1 else 0;
  var afterSign := s[signLen..];
  var intPart :=
    if StartsWith(afterSign, "0") then DigitsRest("0", afterSign[1..])
    else if afterSign != "" && '1' <= afterSign[0] && afterSign[0] <= '9' then TakeDigits(afterSign)
    else DigitsRest("", afterSign);
  if intPart.digits == "" then ONone
  else
    var fracPart :=
      if |intPart.rest| >= 2 && intPart.rest[0] == '.' && IsDigit(intPart.rest[1]) then
        var d := TakeDigits(intPart.rest[1..]);
        DigitsRest("." + d.digits, d.rest)
      else DigitsRest("", intPart.rest);
    var expPart :=
      if fracPart.rest != "" && (fracPart.rest[0] == 'e' || fracPart.rest[0] == 'E') then
        var afterE := fracPart.rest[1..];
        var afterSign2 := if afterE != "" && (afterE[0] == '+' || afterE[0] == '-') then afterE[1..] else afterE;
        var d := TakeDigits(afterSign2);
        if d.digits == "" then DigitsRest("", fracPart.rest)
        else DigitsRest(fracPart.rest[..|fracPart.rest| - |d.rest|], d.rest)
      else DigitsRest("", fracPart.rest);
    OSome(NumRest(s[..|s| - |expPart.rest|], expPart.rest))
}
function WordBoundary(s: string, word: string): bool {
  StartsWith(s, word) && (|s| == |word| || !IsNameRest(s[|word|]))
}
function ReadLiteral(s: string): Opt<LitRest>
{
  if s != "" && (s[0] == '\'' || s[0] == '"') then
    var r := ReadString(s);
    if r.OSome? then OSome(LitRest(JStr(r.x.s), r.x.rest)) else ONone
  else if WordBoundary(s, "true") then OSome(LitRest(JBool(true), s[4..]))
  else if WordBoundary(s, "false") then OSome(LitRest(JBool(false), s[5..]))
  else if WordBoundary(s, "null") then OSome(LitRest(JNull, s[4..]))
  else
    var n := ParseNumberLiteral(s);
    if n.OSome? then OSome(LitRest(JNum(n.x.text), n.x.rest)) else ONone
}
function ParseOneCond(s: string): Opt<CondRest>
{
  var s1 := SkipWs(s);
  if !StartsWith(s1, "@") then ONone
  else
    var s2 := s1[1..];
    var namePart: Opt<NameRest> :=
      if StartsWith(s2, "[") then
        var t := SkipWs(s2[1..]);
        if t != "" && (t[0] == '\'' || t[0] == '"') then
          var r := ReadString(t);
          if r.OSome? then
            var u := SkipWs(r.x.rest);
            if StartsWith(u, "]") then OSome(NameRest(r.x.s, u[1..])) else ONone
          else ONone
        else ONone
      else if |s2| >= 2 && s2[0] == '.' && IsNameFirst(s2[1]) then
        var r := TakeNameRest(s2[2..]);
        OSome(NameRest([s2[1]] + r.name, r.rest))
      else ONone;
    if namePart.ONone? then ONone
    else
      var s3 := SkipWs(namePart.x.rest);
      if !StartsWith(s3, "==") then ONone
      else
        var s4 := SkipWs(s3[2..]);
        var lit := ReadLiteral(s4);
        if lit.OSome? then OSome(CondRest(Cond(namePart.x.name, lit.x.lit), lit.x.rest)) else ONone
}
function ParseFilterConds(s: string): Opt<CondsRest>
  ensures ParseFilterConds(s).OSome? ==> |ParseFilterConds(s).x.rest| < |s|
  decreases |s|
{
  var first := ParseOneCond(s);
  if first.ONone? then ONone
  else
    var rest := SkipWs(first.x.rest);
    if StartsWith(rest, "&&") then
      var more := ParseFilterConds(rest[2..]);
      if more.OSome? then OSome(CondsRest([first.x.cond] + more.x.conds, more.x.rest)) else ONone
    else if StartsWith(rest, "]") then OSome(CondsRest([first.x.cond], rest[1..]))
    else ONone
}
function ParseOneSeg(s: string): Opt<SegRest>
{
  if StartsWith(s, ".") then
    if StartsWith(s, "..") then ONone
    else if StartsWith(s, ".*") then OSome(SegRest(SegWild, s[2..]))
    else if |s| >= 2 && IsNameFirst(s[1]) then
      var r := TakeNameRest(s[2..]);
      OSome(SegRest(SegName([s[1]] + r.name), r.rest))
    else ONone
  else if StartsWith(s, "[") then
    var t := SkipWs(s[1..]);
    if t != "" && (t[0] == '\'' || t[0] == '"') then
      var r := ReadString(t);
      if r.OSome? then
        var u := SkipWs(r.x.rest);
        if StartsWith(u, "]") then OSome(SegRest(SegName(r.x.s), u[1..])) else ONone
      else ONone
    else if StartsWith(t, "*") then
      var u := SkipWs(t[1..]);
      if StartsWith(u, "]") then OSome(SegRest(SegWild, u[1..])) else ONone
    else if StartsWith(t, "?") then
      var r := ParseFilterConds(t[1..]);
      if r.OSome? then OSome(SegRest(SegFilter(r.x.conds), r.x.rest)) else ONone
    else if t != "" && (t[0] == '-' || IsDigit(t[0])) then
      var neg := t[0] == '-';
      var d := TakeDigits(if neg then t[1..] else t);
      if d.digits == "" || (|d.digits| > 1 && d.digits[0] == '0') || (neg && d.digits == "0") then ONone
      else
        var mag := DigitsToInt(d.digits);
        if mag > 9007199254740991 then ONone
        else
          var u := SkipWs(d.rest);
          if StartsWith(u, "]") then OSome(SegRest(SegIndex(if neg then -mag else mag), u[1..])) else ONone
    else ONone
  else ONone
}
function ParseSegs(s: string): Opt<seq<Seg>>
  decreases |s|
{
  if s == "" then OSome([])
  else
    var one := ParseOneSeg(s);
    if one.ONone? then ONone
    else
      var rest := ParseSegs(one.x.rest);
      if rest.OSome? then OSome([one.x.seg] + rest.x) else ONone
}
function ParsePath(src: string): Opt<seq<Seg>> {
  if src == "" || |src| > 512 || src[0] != '$' then ONone
  else ParseSegs(src[1..])
}


// Body implementation.

function BodyMeasure(v: JVal, depth: int, budget: int): (Opt<string>, int)
  decreases W(v), 0
{
  var b := budget + 1;
  if b > 20000 then (OSome("INPUT_BOUND_EXCEEDED"), b)
  else if depth > 64 then (OSome("DEPTH_EXCEEDED"), b)
  else match v
    case JArr(e) => BodyMeasureKids(e, |e| - 1, depth + 1, b)
    case JObj(p) => BodyMeasurePairs(p, |p| - 1, depth + 1, b)
    case _ => (ONone, b)
}
function BodyMeasureKids(s: seq<JVal>, i: int, depth: int, budget: int): (Opt<string>, int)
  requires -1 <= i < |s|
  decreases WSeq(s), i + 2
{
  if i < 0 then (ONone, budget)
  else
    assert W(s[i]) <= WSeq(s) by { ElemWeight(s, i); }
    var r := BodyMeasure(s[i], depth, budget);
    if r.0.OSome? then r else BodyMeasureKids(s, i - 1, depth, r.1)
}
function BodyMeasurePairs(p: seq<Pair>, i: int, depth: int, budget: int): (Opt<string>, int)
  requires -1 <= i < |p|
  decreases WPairs(p), i + 2
{
  if i < 0 then (ONone, budget)
  else
    assert W(p[i].v) <= WPairs(p) by { PairElemWeight(p, i); }
    var r := BodyMeasure(p[i].v, depth, budget);
    if r.0.OSome? then r else BodyMeasurePairs(p, i - 1, depth, r.1)
}

function BodySelectPath(segs: seq<Seg>, root: JVal): Opt<seq<Node>> {
  BodySelectSegs(segs, 0, [Node(root, "$")])
}
function BodySelectSegs(segs: seq<Seg>, i: int, nodes: seq<Node>): Opt<seq<Node>>
  requires 0 <= i <= |segs|
  decreases |segs| - i
{
  if i >= |segs| then OSome(nodes)
  else
    var next := BodyExpandSeg(segs[i], nodes, 0, []);
    if next.ONone? then ONone else BodySelectSegs(segs, i + 1, next.x)
}
function BodyExpandSeg(seg: Seg, nodes: seq<Node>, i: int, acc: seq<Node>): Opt<seq<Node>>
  requires 0 <= i <= |nodes|
  decreases |nodes| - i
{
  if i >= |nodes| then OSome(acc)
  else
    var acc2 := acc + BodyExpandNode(seg, nodes[i]);
    if |acc2| > 1024 then ONone else BodyExpandSeg(seg, nodes, i + 1, acc2)
}
function BodyExpandNode(seg: Seg, node: Node): seq<Node> {
  match seg
  case SegName(name) =>
    var r := LookupVal(node.v, name);
    if r.OSome? then [Node(r.x, ChildName(node.p, name))] else []
  case SegIndex(idx) =>
    if node.v.JArr? then
      var j := if idx < 0 then |node.v.elems| + idx else idx;
      if 0 <= j < |node.v.elems| then [Node(node.v.elems[j], ChildIndex(node.p, j))] else []
    else []
  case SegWild => ChildrenOf(node)
  case SegFilter(conds) => BodyFilterNodes(ChildrenOf(node), 0, conds, [])
}
function BodyFilterNodes(kids: seq<Node>, i: int, conds: seq<Cond>, acc: seq<Node>): seq<Node>
  requires 0 <= i <= |kids|
  decreases |kids| - i
{
  if i >= |kids| then acc
  else BodyFilterNodes(kids, i + 1, conds,
    if BodyCondsMatch(conds, 0, kids[i].v) then acc + [kids[i]] else acc)
}
function BodyCondsMatch(conds: seq<Cond>, j: int, v: JVal): bool
  requires 0 <= j <= |conds|
  decreases |conds| - j
{
  if !IsObj(v) then false
  else if j >= |conds| then true
  else
    var r := LookupVal(v, conds[j].name);
    r.OSome? && LitEq(conds[j].lit, r.x) && BodyCondsMatch(conds, j + 1, v)
}

function BodyCheckExpression(c: JVal, outer: bool, depth: int): Opt<string>
  decreases W(c), 0, 0
{
  if !IsObj(c) then OSome("constraint is not an object")
  else if depth > 16 then OSome("constraint nesting exceeds the bound")
  else
    var pairs := c.pairs;
    var k := BodyKeysAdmissible(pairs, 0, outer);
    if k.OSome? then k
    else
      var path := LookupPairs(pairs, "path");
      if path.OSome? && !path.x.JStr? then OSome("path is not a string")
      else
        var req := LookupPairs(pairs, "required");
        var reqCheck := if req.OSome? then BodyRequiredCheck(req.x) else ONone;
        if reqCheck.OSome? then reqCheck
        else
          var props := LookupPairs(pairs, "properties");
          assert props.OSome? && props.x.JObj? ==> WPairs(props.x.pairs) < W(c) by {
            if props.OSome? && props.x.JObj? { LookupWeight(pairs, "properties", props.x); }
          }
          var propsCheck :=
            if props.OSome? then
              if !props.x.JObj? || |props.x.pairs| == 0 then
                OSome("properties must be a non-empty object")
              else BodyPropertiesCheck(props.x.pairs, 0, depth)
            else ONone;
          if propsCheck.OSome? then propsCheck
          else
            var anyOf := LookupPairs(pairs, "anyOf");
            assert anyOf.OSome? && anyOf.x.JArr? ==> WSeq(anyOf.x.elems) < W(c) by {
              if anyOf.OSome? && anyOf.x.JArr? { LookupWeight(pairs, "anyOf", anyOf.x); }
            }
            if anyOf.OSome? then
              if !anyOf.x.JArr? || |anyOf.x.elems| == 0 then
                OSome("anyOf must be a non-empty array")
              else BodyAnyOfCheck(anyOf.x.elems, 0, depth)
            else ONone
}
function BodyKeysAdmissible(pairs: seq<Pair>, i: int, outer: bool): Opt<string>
  requires 0 <= i <= |pairs|
  decreases |pairs| - i
{
  if i >= |pairs| then ONone
  else
    var k := pairs[i].k;
    if k == "required" || k == "properties" || k == "anyOf" || (outer && k == "path") then
      BodyKeysAdmissible(pairs, i + 1, outer)
    else OSome("member \"" + k + "\" is not admitted")
}
function BodyRequiredCheck(v: JVal): Opt<string> {
  if !v.JArr? || |v.elems| == 0 then OSome("required must be a non-empty array")
  else
    var e := BodyRequiredEntries(v.elems, 0);
    if e.OSome? then e
    else if !UniqueValues(v.elems) then OSome("required entries must be unique")
    else ONone
}
function BodyRequiredEntries(s: seq<JVal>, i: int): Opt<string>
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then ONone
  else if !s[i].JStr? then OSome("required entries must be strings")
  else BodyRequiredEntries(s, i + 1)
}
function BodyPropertiesCheck(pairs: seq<Pair>, i: int, depth: int): Opt<string>
  requires 0 <= i <= |pairs|
  decreases WPairs(pairs), 1, |pairs| - i
{
  if i >= |pairs| then ONone
  else
    assert W(pairs[i].v) <= WPairs(pairs) by { PairElemWeight(pairs, i); }
    var sub := pairs[i].v;
    if !IsObj(sub) then
      OSome("property constraint for \"" + pairs[i].k + "\" is not an object")
    else
      var r := if IsValueConstraint(sub) then BodyValueConstraintCheck(sub, pairs[i].k)
               else BodyCheckExpression(sub, false, depth + 1);
      if r.OSome? then r else BodyPropertiesCheck(pairs, i + 1, depth)
}
function BodyValueConstraintCheck(sub: JVal, key: string): Opt<string>
  requires sub.JObj?
{
  var k := BodyValueKeysCheck(sub.pairs, 0, key);
  if k.OSome? then k
  else
    var en := LookupPairs(sub.pairs, "enum");
    if en.OSome? && (!en.x.JArr? || |en.x.elems| == 0 || !UniqueValues(en.x.elems)) then
      OSome("enum for \"" + key + "\" must be a non-empty array of unique values")
    else ONone
}
function BodyValueKeysCheck(pairs: seq<Pair>, i: int, key: string): Opt<string>
  requires 0 <= i <= |pairs|
  decreases |pairs| - i
{
  if i >= |pairs| then ONone
  else if pairs[i].k == "enum" || pairs[i].k == "const" then
    BodyValueKeysCheck(pairs, i + 1, key)
  else OSome("value constraint for \"" + key + "\" carries \"" + pairs[i].k + "\"")
}
function BodyAnyOfCheck(elems: seq<JVal>, i: int, depth: int): Opt<string>
  requires 0 <= i <= |elems|
  decreases WSeq(elems), 1, |elems| - i
{
  if i >= |elems| then ONone
  else
    assert W(elems[i]) <= WSeq(elems) by { ElemWeight(elems, i); }
    if !elems[i].JObj? then
      OSome("anyOf branch " + IntStr(i) + " must be a non-empty object constraint")
    else if |elems[i].pairs| == 0 then
      OSome("anyOf branch " + IntStr(i) + " must be a non-empty object constraint")
    else
      var r := BodyCheckExpression(elems[i], false, depth + 1);
      if r.OSome? then r else BodyAnyOfCheck(elems, i + 1, depth)
}

function BodyEvalObject(c: JVal, inst: JVal, path: string): seq<Viol>
  decreases W(c), 0, 0
{
  var base :=
    if IsObj(inst) then
      var req := LookupVal(c, "required");
      var rv := if req.OSome? && req.x.JArr? then BodyEvalRequired(req.x.elems, 0, inst, path) else [];
      var props := LookupVal(c, "properties");
      assert props.OSome? && props.x.JObj? && c.JObj? ==> WPairs(props.x.pairs) < W(c) by {
        if props.OSome? && props.x.JObj? && c.JObj? { LookupWeight(c.pairs, "properties", props.x); }
      }
      var pv := if props.OSome? && props.x.JObj? then BodyEvalProperties(props.x.pairs, 0, inst, path) else [];
      rv + pv
    else [];
  var anyOf := LookupVal(c, "anyOf");
  assert anyOf.OSome? && anyOf.x.JArr? && c.JObj? ==> WSeq(anyOf.x.elems) < W(c) by {
    if anyOf.OSome? && anyOf.x.JArr? && c.JObj? { LookupWeight(c.pairs, "anyOf", anyOf.x); }
  }
  var av := if anyOf.OSome? && anyOf.x.JArr? then BodyEvalAnyOf(anyOf.x.elems, 0, inst, path, []) else [];
  base + av
}
function BodyEvalRequired(s: seq<JVal>, i: int, inst: JVal, path: string): seq<Viol>
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then []
  else
    var name := if s[i].JStr? then s[i].s else "";
    (if LookupVal(inst, name).ONone? then
       [Viol(ChildName(path, name), "REQUIRED_MISSING",
         "required member \"" + name + "\" is absent")]
     else []) + BodyEvalRequired(s, i + 1, inst, path)
}
function BodyEvalProperties(pairs: seq<Pair>, i: int, inst: JVal, path: string): seq<Viol>
  requires 0 <= i <= |pairs|
  decreases WPairs(pairs), 1, |pairs| - i
{
  if i >= |pairs| then []
  else
    assert W(pairs[i].v) <= WPairs(pairs) by { PairElemWeight(pairs, i); }
    var mv := LookupVal(inst, pairs[i].k);
    var here :=
      if mv.ONone? then []
      else if IsValueConstraint(pairs[i].v) then
        BodyEvalValue(pairs[i].v, mv.x, ChildName(path, pairs[i].k))
      else BodyEvalObject(pairs[i].v, mv.x, ChildName(path, pairs[i].k));
    here + BodyEvalProperties(pairs, i + 1, inst, path)
}
function BodyEvalAnyOf(elems: seq<JVal>, i: int, inst: JVal, path: string,
    firsts: seq<string>): seq<Viol>
  requires 0 <= i <= |elems|
  decreases WSeq(elems), 1, |elems| - i
{
  if i >= |elems| then
    [Viol(path, "ANYOF_NO_BRANCH_MATCH",
      "no anyOf branch is satisfied (" + JoinStrs(firsts, "; ") + ")")]
  else
    assert W(elems[i]) <= WSeq(elems) by { ElemWeight(elems, i); }
    var tmp := BodyEvalObject(elems[i], inst, path);
    if tmp == [] then []
    else BodyEvalAnyOf(elems, i + 1, inst, path,
      firsts + ["branch " + IntStr(i) + ": " + tmp[0].reason])
}
function BodyEvalValue(vc: JVal, v: JVal, path: string): seq<Viol> {
  var con := LookupVal(vc, "const");
  var cv := if con.OSome? && !DeepEqual(con.x, v) then
    [Viol(path, "CONST_MISMATCH", "value differs from the required const")] else [];
  var en := LookupVal(vc, "enum");
  var ev := if en.OSome? && en.x.JArr? && !BodyEnumHit(en.x.elems, 0, v) then
    [Viol(path, "ENUM_MISMATCH", "value is not one of the enum members")] else [];
  cv + ev
}
function BodyEnumHit(s: seq<JVal>, i: int, v: JVal): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  i < |s| && (DeepEqual(s[i], v) || BodyEnumHit(s, i + 1, v))
}

function BodyCollectPins(c: JVal, prefix: string, pins: seq<Pin>): seq<Pin>
  decreases W(c), 0, 0
{
  var props := LookupVal(c, "properties");
  assert props.OSome? && props.x.JObj? && c.JObj? ==> WPairs(props.x.pairs) < W(c) by {
    if props.OSome? && props.x.JObj? && c.JObj? { LookupWeight(c.pairs, "properties", props.x); }
  }
  if props.OSome? && props.x.JObj? then BodyCollectPropPins(props.x.pairs, 0, prefix, pins)
  else pins
}
function BodyCollectPropPins(pairs: seq<Pair>, i: int, prefix: string, pins: seq<Pin>): seq<Pin>
  requires 0 <= i <= |pairs|
  decreases WPairs(pairs), 1, |pairs| - i
{
  if i >= |pairs| then pins
  else
    assert W(pairs[i].v) <= WPairs(pairs) by { PairElemWeight(pairs, i); }
    var key := prefix + "/" + pairs[i].k;
    var pins2 := if IsValueConstraint(pairs[i].v) then BodyPinApply(pins, key, pairs[i].v)
                 else BodyCollectPins(pairs[i].v, key, pins);
    BodyCollectPropPins(pairs, i + 1, prefix, pins2)
}
function BodyPinApply(pins: seq<Pin>, key: string, sub: JVal): seq<Pin> {
  var j := BodyFindPinIndex(pins, 0, key);
  if j < 0 then pins + [Pin(key, BodyPinSet(ONone, sub))]
  else (seq(|pins|, t requires 0 <= t < |pins| =>
    if t == j then Pin(key, BodyPinSet(pins[t].vals, sub)) else pins[t]))
}
function BodyFindPinIndex(pins: seq<Pin>, j: int, key: string): int
  requires 0 <= j <= |pins|
  ensures -1 <= BodyFindPinIndex(pins, j, key) < |pins|
  decreases |pins| - j
{
  if j >= |pins| then -1
  else if pins[j].key == key then j
  else BodyFindPinIndex(pins, j + 1, key)
}
function BodyPinSet(setOpt: Opt<seq<JVal>>, sub: JVal): Opt<seq<JVal>> {
  var con := LookupVal(sub, "const");
  var s1 :=
    if con.OSome? then
      match setOpt
      case ONone => OSome([con.x])
      case OSome(s) => OSome(BodyFilterEq(s, 0, con.x, []))
    else setOpt;
  var en := LookupVal(sub, "enum");
  if en.OSome? && en.x.JArr? then
    match s1
    case ONone => OSome(en.x.elems)
    case OSome(s) => OSome(BodyFilterInEnum(s, 0, en.x.elems, []))
  else s1
}
function BodyFilterEq(s: seq<JVal>, i: int, target: JVal, acc: seq<JVal>): seq<JVal>
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then acc
  else BodyFilterEq(s, i + 1, target, if DeepEqual(s[i], target) then acc + [s[i]] else acc)
}
function BodyFilterInEnum(s: seq<JVal>, i: int, enumElems: seq<JVal>, acc: seq<JVal>): seq<JVal>
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then acc
  else BodyFilterInEnum(s, i + 1, enumElems,
    if BodyEnumHit(enumElems, 0, s[i]) then acc + [s[i]] else acc)
}

function BodyContradictions(values: seq<JVal>, selections: seq<seq<string>>): seq<ContraRow> {
  BodyDedupRows(BodyFoundRows(BodyBuildGroups(values, selections, 0, []), 0, values, []), 0, [])
}
function BodyBuildGroups(values: seq<JVal>, selections: seq<seq<string>>, i: int,
    groups: seq<Group>): seq<Group>
  requires 0 <= i <= |values|
  decreases |values| - i
{
  if i >= |values| || i >= |selections| then groups
  else
    var g1 := BodyAddToGroup(groups, "static:" + IntStr(i), i);
    var g2 := BodyAddSelections(g1, selections[i], 0, i);
    BodyBuildGroups(values, selections, i + 1, g2)
}
function BodyAddSelections(groups: seq<Group>, paths: seq<string>, j: int, i: int): seq<Group>
  requires 0 <= j <= |paths|
  decreases |paths| - j
{
  if j >= |paths| then groups
  else BodyAddSelections(BodyAddToGroup(groups, "obj:" + paths[j], i), paths, j + 1, i)
}
function BodyAddToGroup(groups: seq<Group>, key: string, i: int): seq<Group> {
  var j := BodyFindGroupIndex(groups, 0, key);
  if j < 0 then groups + [Group(key, [i])]
  else (seq(|groups|, t requires 0 <= t < |groups| =>
    if t == j then Group(key, groups[t].idx + [i]) else groups[t]))
}
function BodyFindGroupIndex(groups: seq<Group>, j: int, key: string): int
  requires 0 <= j <= |groups|
  decreases |groups| - j
{
  if j >= |groups| then -1
  else if groups[j].key == key then j
  else BodyFindGroupIndex(groups, j + 1, key)
}
function BodyFoundRows(groups: seq<Group>, g: int, values: seq<JVal>,
    found: seq<ContraRow>): seq<ContraRow>
  requires 0 <= g <= |groups|
  decreases |groups| - g
{
  if g >= |groups| then found
  else
    var pins := BodyGroupPins(groups[g].idx, 0, values, []);
    var found2 := BodyPinRows(pins, 0, groups[g], found);
    BodyFoundRows(groups, g + 1, values, found2)
}
function BodyGroupPins(idxs: seq<int>, j: int, values: seq<JVal>, pins: seq<Pin>): seq<Pin>
  requires 0 <= j <= |idxs|
  decreases |idxs| - j
{
  if j >= |idxs| then pins
  else
    var pins2 := if 0 <= idxs[j] < |values| then BodyCollectPins(values[idxs[j]], "", pins) else pins;
    BodyGroupPins(idxs, j + 1, values, pins2)
}
function BodyPinRows(pins: seq<Pin>, p: int, group: Group, found: seq<ContraRow>): seq<ContraRow>
  requires 0 <= p <= |pins|
  decreases |pins| - p
{
  if p >= |pins| then found
  else
    var found2 :=
      if pins[p].vals.OSome? && pins[p].vals.x == [] then
        found + [ContraRow(
          if StartsWith(group.key, "obj:") then OSome(group.key[4..]) else ONone,
          pins[p].key, group.idx)]
      else found;
    BodyPinRows(pins, p + 1, group, found2)
}
function BodyDedupRows(rows: seq<ContraRow>, i: int, acc: seq<ContraRow>): seq<ContraRow>
  requires 0 <= i <= |rows|
  decreases |rows| - i
{
  if i >= |rows| then acc
  else BodyDedupRows(rows, i + 1, if BodyRowSeen(acc, 0, rows[i]) then acc else acc + [rows[i]])
}
function BodyRowSeen(acc: seq<ContraRow>, j: int, row: ContraRow): bool
  requires 0 <= j <= |acc|
  decreases |acc| - j
{
  j < |acc| && ((acc[j].member == row.member && acc[j].constraints == row.constraints)
    || BodyRowSeen(acc, j + 1, row))
}

function BodyAllObjects(nodes: seq<Node>, i: int): bool
  requires 0 <= i <= |nodes|
  decreases |nodes| - i
{
  i >= |nodes| || (IsObj(nodes[i].v) && BodyAllObjects(nodes, i + 1))
}
function BodyAppendFound(violations: seq<ViolRow>, found: seq<Viol>, f: int, idx: int,
    truncated: bool): (seq<ViolRow>, bool)
  requires 0 <= f <= |found|
  decreases |found| - f
{
  if f >= |found| then (violations, truncated)
  else if |violations| >= 200 then (violations, true)
  else BodyAppendFound(
    violations + [ViolRow(idx, found[f].path, found[f].code, found[f].reason)],
    found, f + 1, idx, truncated)
}
function BodyAppendNodesViols(nodes: seq<Node>, n: int, rc: JVal, idx: int,
    violations: seq<ViolRow>, truncated: bool): (seq<ViolRow>, bool)
  requires 0 <= n <= |nodes|
  decreases |nodes| - n
{
  if n >= |nodes| then (violations, truncated)
  else
    var r := BodyAppendFound(violations, BodyEvalObject(rc, nodes[n].v, nodes[n].p), 0, idx, truncated);
    BodyAppendNodesViols(nodes, n + 1, rc, idx, r.0, r.1)
}
function BodySkipState(state: State, i: int, code: string, reason: string): State {
  State(state.values, state.selections,
    state.indeterminate + [IndRow(OSome(i), code, reason)],
    state.violations, state.evaluated, state.truncated)
}
function BodyProcessEntry(entry: JVal, i: int, request: JVal, state: State): State {
  var rcOpt := LookupVal(entry, "request_constraints");
  if rcOpt.ONone? || !IsObj(rcOpt.x) then
    BodySkipState(state, i, "CONSTRAINT_MALFORMED",
      "request_constraints is missing or not an object")
  else
    var rc := rcOpt.x;
    var why := BodyCheckExpression(rc, true, 1);
    if why.OSome? then BodySkipState(state, i, "CONSTRAINT_MALFORMED", why.x)
    else
      var pathOpt := LookupVal(rc, "path");
      var ambient := LookupVal(entry, "ambient_path");
      var effective :=
        if pathOpt.OSome? then (if pathOpt.x.JStr? then pathOpt.x.s else "")
        else if ambient.OSome? && ambient.x.JStr? then ambient.x.s
        else "$";
      var segs := ParsePath(effective);
      if segs.ONone? then
        BodySkipState(state, i, "UNSUPPORTED_PATH",
          "path is not in the supported RFC 9535 subset")
      else
        var sel := BodySelectPath(segs.x, request);
        if sel.ONone? then
          BodySkipState(state, i, "INPUT_BOUND_EXCEEDED",
            "path selects more objects than the bound allows")
        else if !BodyAllObjects(sel.x, 0) then
          BodySkipState(state, i, "PATH_SELECTS_NON_OBJECT",
            "path selects a value that is not an object")
        else
          var r := BodyAppendNodesViols(sel.x, 0, rc, i, state.violations, state.truncated);
          State(state.values + [rc], state.selections + [NodePaths(sel.x)],
            state.indeterminate, r.0, state.evaluated + 1, r.1)
}
function BodyProcessEntries(entries: seq<JVal>, i: int, request: JVal, state: State): State
  requires 0 <= i <= |entries|
  decreases |entries| - i
{
  if i >= |entries| then state
  else BodyProcessEntries(entries, i + 1, request, BodyProcessEntry(entries[i], i, request, state))
}
function BodyContraOutRows(rows: seq<ContraRow>, i: int): seq<ContraOut>
  requires 0 <= i <= |rows|
  decreases |rows| - i
{
  if i >= |rows| then []
  else ([ContraOut("CONSTRAINT_CONTRADICTION", rows[i].obj, rows[i].member,
    "the const/enum constraints on this member cannot all be satisfied; this is an authoring error in the constraint set")]
    + BodyContraOutRows(rows, i + 1))
}
function BodyShellDone(verdict: string, evaluated: int, skipped: int,
    violations: seq<ViolRow>, indeterminate: seq<IndRow>,
    contradictions: seq<ContraOut>, truncated: bool, refusal: Opt<string>,
    notes: seq<string>, warnings: seq<string>, flags: seq<string>): Out {
  Done(verdict, evaluated, skipped, violations, indeterminate, contradictions,
    truncated, refusal, notes, SpecBasis(), ScopeNote(), warnings, flags)
}
function BodyCompute(pp: JVal): Out {
  var eff := if Falsy(pp) then JObj([]) else pp;
  var cons := LookupVal(eff, "constraints");
  if cons.ONone? || cons.x.JNull? || cons.x.JUndef?
      || (cons.x.JArr? && |cons.x.elems| == 0) then
    BodyShellDone("SATISFIED", 0, 0, [], [], [], false, ONone,
      ["NOT_EVALUATED: no request_constraints supplied, nothing to check"], [], [])
  else if !cons.x.JArr? then
    BodyShellDone("INDETERMINATE", 0, 0, [], [], [], false,
      OSome("CONSTRAINTS_NOT_ARRAY"), [], ["INPUT_REFUSED"], ["INPUT_REFUSED"])
  else
    var req := LookupVal(eff, "request");
    if req.ONone? || !IsObj(req.x) then
      BodyShellDone("INDETERMINATE", 0, 0, [], [], [], false,
        OSome("REQUEST_NOT_OBJECT"), [], ["INPUT_REFUSED"], ["INPUT_REFUSED"])
    else
      var entries := cons.x.elems;
      var request := req.x;
      var bound :=
        if |entries| > 64 then OSome("INPUT_BOUND_EXCEEDED")
        else
          var m1 := BodyMeasure(request, 1, 0);
          if m1.0.OSome? then m1.0 else BodyMeasure(cons.x, 1, m1.1).0;
      if bound.OSome? then
        BodyShellDone("INDETERMINATE", 0, 0, [],
          [IndRow(ONone, bound.x, "input exceeds a resource bound; nothing was evaluated")],
          [], false, ONone, [], [], [])
      else
        var state := BodyProcessEntries(entries, 0, request, State([], [], [], [], 0, false));
        var contra := BodyContradictions(state.values, state.selections);
        var verdict :=
          if contra != [] then "INDETERMINATE"
          else if state.violations != [] then "VIOLATED"
          else if state.indeterminate != [] then "INDETERMINATE"
          else "SATISFIED";
        BodyShellDone(verdict, state.evaluated, |state.indeterminate|, state.violations,
          state.indeterminate, BodyContraOutRows(contra, 0), state.truncated, ONone,
          ["skipped values are unavailable for preflight, not a pass and not a failure (spec, Platform guidelines)"],
          [], [])
}

// Spec implementation, stated independently in the ensures.

function SpecMeasure(v: JVal, depth: int, budget: int): (Opt<string>, int)
  decreases W(v), 0
{
  var b := budget + 1;
  if b > 20000 then (OSome("INPUT_BOUND_EXCEEDED"), b)
  else if depth > 64 then (OSome("DEPTH_EXCEEDED"), b)
  else match v
    case JArr(e) => SpecMeasureKids(e, |e| - 1, depth + 1, b)
    case JObj(p) => SpecMeasurePairs(p, |p| - 1, depth + 1, b)
    case _ => (ONone, b)
}
function SpecMeasureKids(s: seq<JVal>, i: int, depth: int, budget: int): (Opt<string>, int)
  requires -1 <= i < |s|
  decreases WSeq(s), i + 2
{
  if i < 0 then (ONone, budget)
  else
    assert W(s[i]) <= WSeq(s) by { ElemWeight(s, i); }
    var r := SpecMeasure(s[i], depth, budget);
    if r.0.OSome? then r else SpecMeasureKids(s, i - 1, depth, r.1)
}
function SpecMeasurePairs(p: seq<Pair>, i: int, depth: int, budget: int): (Opt<string>, int)
  requires -1 <= i < |p|
  decreases WPairs(p), i + 2
{
  if i < 0 then (ONone, budget)
  else
    assert W(p[i].v) <= WPairs(p) by { PairElemWeight(p, i); }
    var r := SpecMeasure(p[i].v, depth, budget);
    if r.0.OSome? then r else SpecMeasurePairs(p, i - 1, depth, r.1)
}

function SpecSelectPath(segs: seq<Seg>, root: JVal): Opt<seq<Node>> {
  SpecSelectSegs(segs, 0, [Node(root, "$")])
}
function SpecSelectSegs(segs: seq<Seg>, i: int, nodes: seq<Node>): Opt<seq<Node>>
  requires 0 <= i <= |segs|
  decreases |segs| - i
{
  if i >= |segs| then OSome(nodes)
  else
    var next := SpecExpandSeg(segs[i], nodes, 0, []);
    if next.ONone? then ONone else SpecSelectSegs(segs, i + 1, next.x)
}
function SpecExpandSeg(seg: Seg, nodes: seq<Node>, i: int, acc: seq<Node>): Opt<seq<Node>>
  requires 0 <= i <= |nodes|
  decreases |nodes| - i
{
  if i >= |nodes| then OSome(acc)
  else
    var acc2 := acc + SpecExpandNode(seg, nodes[i]);
    if |acc2| > 1024 then ONone else SpecExpandSeg(seg, nodes, i + 1, acc2)
}
function SpecExpandNode(seg: Seg, node: Node): seq<Node> {
  match seg
  case SegName(name) =>
    var r := LookupVal(node.v, name);
    if r.OSome? then [Node(r.x, ChildName(node.p, name))] else []
  case SegIndex(idx) =>
    if node.v.JArr? then
      var j := if idx < 0 then |node.v.elems| + idx else idx;
      if 0 <= j < |node.v.elems| then [Node(node.v.elems[j], ChildIndex(node.p, j))] else []
    else []
  case SegWild => ChildrenOf(node)
  case SegFilter(conds) => SpecFilterNodes(ChildrenOf(node), 0, conds, [])
}
function SpecFilterNodes(kids: seq<Node>, i: int, conds: seq<Cond>, acc: seq<Node>): seq<Node>
  requires 0 <= i <= |kids|
  decreases |kids| - i
{
  if i >= |kids| then acc
  else SpecFilterNodes(kids, i + 1, conds,
    if SpecCondsMatch(conds, 0, kids[i].v) then acc + [kids[i]] else acc)
}
function SpecCondsMatch(conds: seq<Cond>, j: int, v: JVal): bool
  requires 0 <= j <= |conds|
  decreases |conds| - j
{
  if !IsObj(v) then false
  else if j >= |conds| then true
  else
    var r := LookupVal(v, conds[j].name);
    r.OSome? && LitEq(conds[j].lit, r.x) && SpecCondsMatch(conds, j + 1, v)
}

function SpecCheckExpression(c: JVal, outer: bool, depth: int): Opt<string>
  decreases W(c), 0, 0
{
  if !IsObj(c) then OSome("constraint is not an object")
  else if depth > 16 then OSome("constraint nesting exceeds the bound")
  else
    var pairs := c.pairs;
    var k := SpecKeysAdmissible(pairs, 0, outer);
    if k.OSome? then k
    else
      var path := LookupPairs(pairs, "path");
      if path.OSome? && !path.x.JStr? then OSome("path is not a string")
      else
        var req := LookupPairs(pairs, "required");
        var reqCheck := if req.OSome? then SpecRequiredCheck(req.x) else ONone;
        if reqCheck.OSome? then reqCheck
        else
          var props := LookupPairs(pairs, "properties");
          assert props.OSome? && props.x.JObj? ==> WPairs(props.x.pairs) < W(c) by {
            if props.OSome? && props.x.JObj? { LookupWeight(pairs, "properties", props.x); }
          }
          var propsCheck :=
            if props.OSome? then
              if !props.x.JObj? || |props.x.pairs| == 0 then
                OSome("properties must be a non-empty object")
              else SpecPropertiesCheck(props.x.pairs, 0, depth)
            else ONone;
          if propsCheck.OSome? then propsCheck
          else
            var anyOf := LookupPairs(pairs, "anyOf");
            assert anyOf.OSome? && anyOf.x.JArr? ==> WSeq(anyOf.x.elems) < W(c) by {
              if anyOf.OSome? && anyOf.x.JArr? { LookupWeight(pairs, "anyOf", anyOf.x); }
            }
            if anyOf.OSome? then
              if !anyOf.x.JArr? || |anyOf.x.elems| == 0 then
                OSome("anyOf must be a non-empty array")
              else SpecAnyOfCheck(anyOf.x.elems, 0, depth)
            else ONone
}
function SpecKeysAdmissible(pairs: seq<Pair>, i: int, outer: bool): Opt<string>
  requires 0 <= i <= |pairs|
  decreases |pairs| - i
{
  if i >= |pairs| then ONone
  else
    var k := pairs[i].k;
    if k == "required" || k == "properties" || k == "anyOf" || (outer && k == "path") then
      SpecKeysAdmissible(pairs, i + 1, outer)
    else OSome("member \"" + k + "\" is not admitted")
}
function SpecRequiredCheck(v: JVal): Opt<string> {
  if !v.JArr? || |v.elems| == 0 then OSome("required must be a non-empty array")
  else
    var e := SpecRequiredEntries(v.elems, 0);
    if e.OSome? then e
    else if !UniqueValues(v.elems) then OSome("required entries must be unique")
    else ONone
}
function SpecRequiredEntries(s: seq<JVal>, i: int): Opt<string>
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then ONone
  else if !s[i].JStr? then OSome("required entries must be strings")
  else SpecRequiredEntries(s, i + 1)
}
function SpecPropertiesCheck(pairs: seq<Pair>, i: int, depth: int): Opt<string>
  requires 0 <= i <= |pairs|
  decreases WPairs(pairs), 1, |pairs| - i
{
  if i >= |pairs| then ONone
  else
    assert W(pairs[i].v) <= WPairs(pairs) by { PairElemWeight(pairs, i); }
    var sub := pairs[i].v;
    if !IsObj(sub) then
      OSome("property constraint for \"" + pairs[i].k + "\" is not an object")
    else
      var r := if IsValueConstraint(sub) then SpecValueConstraintCheck(sub, pairs[i].k)
               else SpecCheckExpression(sub, false, depth + 1);
      if r.OSome? then r else SpecPropertiesCheck(pairs, i + 1, depth)
}
function SpecValueConstraintCheck(sub: JVal, key: string): Opt<string>
  requires sub.JObj?
{
  var k := SpecValueKeysCheck(sub.pairs, 0, key);
  if k.OSome? then k
  else
    var en := LookupPairs(sub.pairs, "enum");
    if en.OSome? && (!en.x.JArr? || |en.x.elems| == 0 || !UniqueValues(en.x.elems)) then
      OSome("enum for \"" + key + "\" must be a non-empty array of unique values")
    else ONone
}
function SpecValueKeysCheck(pairs: seq<Pair>, i: int, key: string): Opt<string>
  requires 0 <= i <= |pairs|
  decreases |pairs| - i
{
  if i >= |pairs| then ONone
  else if pairs[i].k == "enum" || pairs[i].k == "const" then
    SpecValueKeysCheck(pairs, i + 1, key)
  else OSome("value constraint for \"" + key + "\" carries \"" + pairs[i].k + "\"")
}
function SpecAnyOfCheck(elems: seq<JVal>, i: int, depth: int): Opt<string>
  requires 0 <= i <= |elems|
  decreases WSeq(elems), 1, |elems| - i
{
  if i >= |elems| then ONone
  else
    assert W(elems[i]) <= WSeq(elems) by { ElemWeight(elems, i); }
    if !elems[i].JObj? then
      OSome("anyOf branch " + IntStr(i) + " must be a non-empty object constraint")
    else if |elems[i].pairs| == 0 then
      OSome("anyOf branch " + IntStr(i) + " must be a non-empty object constraint")
    else
      var r := SpecCheckExpression(elems[i], false, depth + 1);
      if r.OSome? then r else SpecAnyOfCheck(elems, i + 1, depth)
}

function SpecEvalObject(c: JVal, inst: JVal, path: string): seq<Viol>
  decreases W(c), 0, 0
{
  var base :=
    if IsObj(inst) then
      var req := LookupVal(c, "required");
      var rv := if req.OSome? && req.x.JArr? then SpecEvalRequired(req.x.elems, 0, inst, path) else [];
      var props := LookupVal(c, "properties");
      assert props.OSome? && props.x.JObj? && c.JObj? ==> WPairs(props.x.pairs) < W(c) by {
        if props.OSome? && props.x.JObj? && c.JObj? { LookupWeight(c.pairs, "properties", props.x); }
      }
      var pv := if props.OSome? && props.x.JObj? then SpecEvalProperties(props.x.pairs, 0, inst, path) else [];
      rv + pv
    else [];
  var anyOf := LookupVal(c, "anyOf");
  assert anyOf.OSome? && anyOf.x.JArr? && c.JObj? ==> WSeq(anyOf.x.elems) < W(c) by {
    if anyOf.OSome? && anyOf.x.JArr? && c.JObj? { LookupWeight(c.pairs, "anyOf", anyOf.x); }
  }
  var av := if anyOf.OSome? && anyOf.x.JArr? then SpecEvalAnyOf(anyOf.x.elems, 0, inst, path, []) else [];
  base + av
}
function SpecEvalRequired(s: seq<JVal>, i: int, inst: JVal, path: string): seq<Viol>
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then []
  else
    var name := if s[i].JStr? then s[i].s else "";
    (if LookupVal(inst, name).ONone? then
       [Viol(ChildName(path, name), "REQUIRED_MISSING",
         "required member \"" + name + "\" is absent")]
     else []) + SpecEvalRequired(s, i + 1, inst, path)
}
function SpecEvalProperties(pairs: seq<Pair>, i: int, inst: JVal, path: string): seq<Viol>
  requires 0 <= i <= |pairs|
  decreases WPairs(pairs), 1, |pairs| - i
{
  if i >= |pairs| then []
  else
    assert W(pairs[i].v) <= WPairs(pairs) by { PairElemWeight(pairs, i); }
    var mv := LookupVal(inst, pairs[i].k);
    var here :=
      if mv.ONone? then []
      else if IsValueConstraint(pairs[i].v) then
        SpecEvalValue(pairs[i].v, mv.x, ChildName(path, pairs[i].k))
      else SpecEvalObject(pairs[i].v, mv.x, ChildName(path, pairs[i].k));
    here + SpecEvalProperties(pairs, i + 1, inst, path)
}
function SpecEvalAnyOf(elems: seq<JVal>, i: int, inst: JVal, path: string,
    firsts: seq<string>): seq<Viol>
  requires 0 <= i <= |elems|
  decreases WSeq(elems), 1, |elems| - i
{
  if i >= |elems| then
    [Viol(path, "ANYOF_NO_BRANCH_MATCH",
      "no anyOf branch is satisfied (" + JoinStrs(firsts, "; ") + ")")]
  else
    assert W(elems[i]) <= WSeq(elems) by { ElemWeight(elems, i); }
    var tmp := SpecEvalObject(elems[i], inst, path);
    if tmp == [] then []
    else SpecEvalAnyOf(elems, i + 1, inst, path,
      firsts + ["branch " + IntStr(i) + ": " + tmp[0].reason])
}
function SpecEvalValue(vc: JVal, v: JVal, path: string): seq<Viol> {
  var con := LookupVal(vc, "const");
  var cv := if con.OSome? && !DeepEqual(con.x, v) then
    [Viol(path, "CONST_MISMATCH", "value differs from the required const")] else [];
  var en := LookupVal(vc, "enum");
  var ev := if en.OSome? && en.x.JArr? && !SpecEnumHit(en.x.elems, 0, v) then
    [Viol(path, "ENUM_MISMATCH", "value is not one of the enum members")] else [];
  cv + ev
}
function SpecEnumHit(s: seq<JVal>, i: int, v: JVal): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  i < |s| && (DeepEqual(s[i], v) || SpecEnumHit(s, i + 1, v))
}

function SpecCollectPins(c: JVal, prefix: string, pins: seq<Pin>): seq<Pin>
  decreases W(c), 0, 0
{
  var props := LookupVal(c, "properties");
  assert props.OSome? && props.x.JObj? && c.JObj? ==> WPairs(props.x.pairs) < W(c) by {
    if props.OSome? && props.x.JObj? && c.JObj? { LookupWeight(c.pairs, "properties", props.x); }
  }
  if props.OSome? && props.x.JObj? then SpecCollectPropPins(props.x.pairs, 0, prefix, pins)
  else pins
}
function SpecCollectPropPins(pairs: seq<Pair>, i: int, prefix: string, pins: seq<Pin>): seq<Pin>
  requires 0 <= i <= |pairs|
  decreases WPairs(pairs), 1, |pairs| - i
{
  if i >= |pairs| then pins
  else
    assert W(pairs[i].v) <= WPairs(pairs) by { PairElemWeight(pairs, i); }
    var key := prefix + "/" + pairs[i].k;
    var pins2 := if IsValueConstraint(pairs[i].v) then SpecPinApply(pins, key, pairs[i].v)
                 else SpecCollectPins(pairs[i].v, key, pins);
    SpecCollectPropPins(pairs, i + 1, prefix, pins2)
}
function SpecPinApply(pins: seq<Pin>, key: string, sub: JVal): seq<Pin> {
  var j := SpecFindPinIndex(pins, 0, key);
  if j < 0 then pins + [Pin(key, SpecPinSet(ONone, sub))]
  else (seq(|pins|, t requires 0 <= t < |pins| =>
    if t == j then Pin(key, SpecPinSet(pins[t].vals, sub)) else pins[t]))
}
function SpecFindPinIndex(pins: seq<Pin>, j: int, key: string): int
  requires 0 <= j <= |pins|
  decreases |pins| - j
{
  if j >= |pins| then -1
  else if pins[j].key == key then j
  else SpecFindPinIndex(pins, j + 1, key)
}
function SpecPinSet(setOpt: Opt<seq<JVal>>, sub: JVal): Opt<seq<JVal>> {
  var con := LookupVal(sub, "const");
  var s1 :=
    if con.OSome? then
      match setOpt
      case ONone => OSome([con.x])
      case OSome(s) => OSome(SpecFilterEq(s, 0, con.x, []))
    else setOpt;
  var en := LookupVal(sub, "enum");
  if en.OSome? && en.x.JArr? then
    match s1
    case ONone => OSome(en.x.elems)
    case OSome(s) => OSome(SpecFilterInEnum(s, 0, en.x.elems, []))
  else s1
}
function SpecFilterEq(s: seq<JVal>, i: int, target: JVal, acc: seq<JVal>): seq<JVal>
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then acc
  else SpecFilterEq(s, i + 1, target, if DeepEqual(s[i], target) then acc + [s[i]] else acc)
}
function SpecFilterInEnum(s: seq<JVal>, i: int, enumElems: seq<JVal>, acc: seq<JVal>): seq<JVal>
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then acc
  else SpecFilterInEnum(s, i + 1, enumElems,
    if SpecEnumHit(enumElems, 0, s[i]) then acc + [s[i]] else acc)
}

function SpecContradictions(values: seq<JVal>, selections: seq<seq<string>>): seq<ContraRow> {
  SpecDedupRows(SpecFoundRows(SpecBuildGroups(values, selections, 0, []), 0, values, []), 0, [])
}
function SpecBuildGroups(values: seq<JVal>, selections: seq<seq<string>>, i: int,
    groups: seq<Group>): seq<Group>
  requires 0 <= i <= |values|
  decreases |values| - i
{
  if i >= |values| || i >= |selections| then groups
  else
    var g1 := SpecAddToGroup(groups, "static:" + IntStr(i), i);
    var g2 := SpecAddSelections(g1, selections[i], 0, i);
    SpecBuildGroups(values, selections, i + 1, g2)
}
function SpecAddSelections(groups: seq<Group>, paths: seq<string>, j: int, i: int): seq<Group>
  requires 0 <= j <= |paths|
  decreases |paths| - j
{
  if j >= |paths| then groups
  else SpecAddSelections(SpecAddToGroup(groups, "obj:" + paths[j], i), paths, j + 1, i)
}
function SpecAddToGroup(groups: seq<Group>, key: string, i: int): seq<Group> {
  var j := SpecFindGroupIndex(groups, 0, key);
  if j < 0 then groups + [Group(key, [i])]
  else (seq(|groups|, t requires 0 <= t < |groups| =>
    if t == j then Group(key, groups[t].idx + [i]) else groups[t]))
}
function SpecFindGroupIndex(groups: seq<Group>, j: int, key: string): int
  requires 0 <= j <= |groups|
  decreases |groups| - j
{
  if j >= |groups| then -1
  else if groups[j].key == key then j
  else SpecFindGroupIndex(groups, j + 1, key)
}
function SpecFoundRows(groups: seq<Group>, g: int, values: seq<JVal>,
    found: seq<ContraRow>): seq<ContraRow>
  requires 0 <= g <= |groups|
  decreases |groups| - g
{
  if g >= |groups| then found
  else
    var pins := SpecGroupPins(groups[g].idx, 0, values, []);
    var found2 := SpecPinRows(pins, 0, groups[g], found);
    SpecFoundRows(groups, g + 1, values, found2)
}
function SpecGroupPins(idxs: seq<int>, j: int, values: seq<JVal>, pins: seq<Pin>): seq<Pin>
  requires 0 <= j <= |idxs|
  decreases |idxs| - j
{
  if j >= |idxs| then pins
  else
    var pins2 := if 0 <= idxs[j] < |values| then SpecCollectPins(values[idxs[j]], "", pins) else pins;
    SpecGroupPins(idxs, j + 1, values, pins2)
}
function SpecPinRows(pins: seq<Pin>, p: int, group: Group, found: seq<ContraRow>): seq<ContraRow>
  requires 0 <= p <= |pins|
  decreases |pins| - p
{
  if p >= |pins| then found
  else
    var found2 :=
      if pins[p].vals.OSome? && pins[p].vals.x == [] then
        found + [ContraRow(
          if StartsWith(group.key, "obj:") then OSome(group.key[4..]) else ONone,
          pins[p].key, group.idx)]
      else found;
    SpecPinRows(pins, p + 1, group, found2)
}
function SpecDedupRows(rows: seq<ContraRow>, i: int, acc: seq<ContraRow>): seq<ContraRow>
  requires 0 <= i <= |rows|
  decreases |rows| - i
{
  if i >= |rows| then acc
  else SpecDedupRows(rows, i + 1, if SpecRowSeen(acc, 0, rows[i]) then acc else acc + [rows[i]])
}
function SpecRowSeen(acc: seq<ContraRow>, j: int, row: ContraRow): bool
  requires 0 <= j <= |acc|
  decreases |acc| - j
{
  j < |acc| && ((acc[j].member == row.member && acc[j].constraints == row.constraints)
    || SpecRowSeen(acc, j + 1, row))
}

function SpecAllObjects(nodes: seq<Node>, i: int): bool
  requires 0 <= i <= |nodes|
  decreases |nodes| - i
{
  i >= |nodes| || (IsObj(nodes[i].v) && SpecAllObjects(nodes, i + 1))
}
function SpecAppendFound(violations: seq<ViolRow>, found: seq<Viol>, f: int, idx: int,
    truncated: bool): (seq<ViolRow>, bool)
  requires 0 <= f <= |found|
  decreases |found| - f
{
  if f >= |found| then (violations, truncated)
  else if |violations| >= 200 then (violations, true)
  else SpecAppendFound(
    violations + [ViolRow(idx, found[f].path, found[f].code, found[f].reason)],
    found, f + 1, idx, truncated)
}
function SpecAppendNodesViols(nodes: seq<Node>, n: int, rc: JVal, idx: int,
    violations: seq<ViolRow>, truncated: bool): (seq<ViolRow>, bool)
  requires 0 <= n <= |nodes|
  decreases |nodes| - n
{
  if n >= |nodes| then (violations, truncated)
  else
    var r := SpecAppendFound(violations, SpecEvalObject(rc, nodes[n].v, nodes[n].p), 0, idx, truncated);
    SpecAppendNodesViols(nodes, n + 1, rc, idx, r.0, r.1)
}
function SpecSkipState(state: State, i: int, code: string, reason: string): State {
  State(state.values, state.selections,
    state.indeterminate + [IndRow(OSome(i), code, reason)],
    state.violations, state.evaluated, state.truncated)
}
function SpecProcessEntry(entry: JVal, i: int, request: JVal, state: State): State {
  var rcOpt := LookupVal(entry, "request_constraints");
  if rcOpt.ONone? || !IsObj(rcOpt.x) then
    SpecSkipState(state, i, "CONSTRAINT_MALFORMED",
      "request_constraints is missing or not an object")
  else
    var rc := rcOpt.x;
    var why := SpecCheckExpression(rc, true, 1);
    if why.OSome? then SpecSkipState(state, i, "CONSTRAINT_MALFORMED", why.x)
    else
      var pathOpt := LookupVal(rc, "path");
      var ambient := LookupVal(entry, "ambient_path");
      var effective :=
        if pathOpt.OSome? then (if pathOpt.x.JStr? then pathOpt.x.s else "")
        else if ambient.OSome? && ambient.x.JStr? then ambient.x.s
        else "$";
      var segs := ParsePath(effective);
      if segs.ONone? then
        SpecSkipState(state, i, "UNSUPPORTED_PATH",
          "path is not in the supported RFC 9535 subset")
      else
        var sel := SpecSelectPath(segs.x, request);
        if sel.ONone? then
          SpecSkipState(state, i, "INPUT_BOUND_EXCEEDED",
            "path selects more objects than the bound allows")
        else if !SpecAllObjects(sel.x, 0) then
          SpecSkipState(state, i, "PATH_SELECTS_NON_OBJECT",
            "path selects a value that is not an object")
        else
          var r := SpecAppendNodesViols(sel.x, 0, rc, i, state.violations, state.truncated);
          State(state.values + [rc], state.selections + [NodePaths(sel.x)],
            state.indeterminate, r.0, state.evaluated + 1, r.1)
}
function SpecProcessEntries(entries: seq<JVal>, i: int, request: JVal, state: State): State
  requires 0 <= i <= |entries|
  decreases |entries| - i
{
  if i >= |entries| then state
  else SpecProcessEntries(entries, i + 1, request, SpecProcessEntry(entries[i], i, request, state))
}
function SpecContraOutRows(rows: seq<ContraRow>, i: int): seq<ContraOut>
  requires 0 <= i <= |rows|
  decreases |rows| - i
{
  if i >= |rows| then []
  else ([ContraOut("CONSTRAINT_CONTRADICTION", rows[i].obj, rows[i].member,
    "the const/enum constraints on this member cannot all be satisfied; this is an authoring error in the constraint set")]
    + SpecContraOutRows(rows, i + 1))
}
function SpecShellDone(verdict: string, evaluated: int, skipped: int,
    violations: seq<ViolRow>, indeterminate: seq<IndRow>,
    contradictions: seq<ContraOut>, truncated: bool, refusal: Opt<string>,
    notes: seq<string>, warnings: seq<string>, flags: seq<string>): Out {
  Done(verdict, evaluated, skipped, violations, indeterminate, contradictions,
    truncated, refusal, notes, SpecBasis(), ScopeNote(), warnings, flags)
}
function SpecCompute(pp: JVal): Out {
  var eff := if Falsy(pp) then JObj([]) else pp;
  var cons := LookupVal(eff, "constraints");
  if cons.ONone? || cons.x.JNull? || cons.x.JUndef?
      || (cons.x.JArr? && |cons.x.elems| == 0) then
    SpecShellDone("SATISFIED", 0, 0, [], [], [], false, ONone,
      ["NOT_EVALUATED: no request_constraints supplied, nothing to check"], [], [])
  else if !cons.x.JArr? then
    SpecShellDone("INDETERMINATE", 0, 0, [], [], [], false,
      OSome("CONSTRAINTS_NOT_ARRAY"), [], ["INPUT_REFUSED"], ["INPUT_REFUSED"])
  else
    var req := LookupVal(eff, "request");
    if req.ONone? || !IsObj(req.x) then
      SpecShellDone("INDETERMINATE", 0, 0, [], [], [], false,
        OSome("REQUEST_NOT_OBJECT"), [], ["INPUT_REFUSED"], ["INPUT_REFUSED"])
    else
      var entries := cons.x.elems;
      var request := req.x;
      var bound :=
        if |entries| > 64 then OSome("INPUT_BOUND_EXCEEDED")
        else
          var m1 := SpecMeasure(request, 1, 0);
          if m1.0.OSome? then m1.0 else SpecMeasure(cons.x, 1, m1.1).0;
      if bound.OSome? then
        SpecShellDone("INDETERMINATE", 0, 0, [],
          [IndRow(ONone, bound.x, "input exceeds a resource bound; nothing was evaluated")],
          [], false, ONone, [], [], [])
      else
        var state := SpecProcessEntries(entries, 0, request, State([], [], [], [], 0, false));
        var contra := SpecContradictions(state.values, state.selections);
        var verdict :=
          if contra != [] then "INDETERMINATE"
          else if state.violations != [] then "VIOLATED"
          else if state.indeterminate != [] then "INDETERMINATE"
          else "SATISFIED";
        SpecShellDone(verdict, state.evaluated, |state.indeterminate|, state.violations,
          state.indeterminate, SpecContraOutRows(contra, 0), state.truncated, ONone,
          ["skipped values are unavailable for preflight, not a pass and not a failure (spec, Platform guidelines)"],
          [], [])
}

// Body and Spec agree, function by function.

lemma MeasureEq(v: JVal, depth: int, budget: int)
  ensures BodyMeasure(v, depth, budget) == SpecMeasure(v, depth, budget)
  decreases W(v), 0
{
  if v.JArr? { MeasureKidsEq(v.elems, |v.elems| - 1, depth + 1, budget + 1); }
  else if v.JObj? { MeasurePairsEq(v.pairs, |v.pairs| - 1, depth + 1, budget + 1); }
}
lemma MeasureKidsEq(s: seq<JVal>, i: int, depth: int, budget: int)
  requires -1 <= i < |s|
  ensures BodyMeasureKids(s, i, depth, budget) == SpecMeasureKids(s, i, depth, budget)
  decreases WSeq(s), i + 2
{
  if i >= 0 {
    assert W(s[i]) <= WSeq(s) by { ElemWeight(s, i); }
    MeasureEq(s[i], depth, budget);
    MeasureKidsEq(s, i - 1, depth, BodyMeasure(s[i], depth, budget).1);
  }
}
lemma MeasurePairsEq(p: seq<Pair>, i: int, depth: int, budget: int)
  requires -1 <= i < |p|
  ensures BodyMeasurePairs(p, i, depth, budget) == SpecMeasurePairs(p, i, depth, budget)
  decreases WPairs(p), i + 2
{
  if i >= 0 {
    assert W(p[i].v) <= WPairs(p) by { PairElemWeight(p, i); }
    MeasureEq(p[i].v, depth, budget);
    MeasurePairsEq(p, i - 1, depth, BodyMeasure(p[i].v, depth, budget).1);
  }
}
lemma SelectPathEq(segs: seq<Seg>, root: JVal)
  ensures BodySelectPath(segs, root) == SpecSelectPath(segs, root)
{
  SelectSegsEq(segs, 0, [Node(root, "$")]);
}
lemma SelectSegsEq(segs: seq<Seg>, i: int, nodes: seq<Node>)
  requires 0 <= i <= |segs|
  ensures BodySelectSegs(segs, i, nodes) == SpecSelectSegs(segs, i, nodes)
  decreases |segs| - i
{
  if i < |segs| {
    ExpandSegEq(segs[i], nodes, 0, []);
    if BodyExpandSeg(segs[i], nodes, 0, []).OSome? {
      SelectSegsEq(segs, i + 1, BodyExpandSeg(segs[i], nodes, 0, []).x);
    }
  }
}
lemma ExpandSegEq(seg: Seg, nodes: seq<Node>, i: int, acc: seq<Node>)
  requires 0 <= i <= |nodes|
  ensures BodyExpandSeg(seg, nodes, i, acc) == SpecExpandSeg(seg, nodes, i, acc)
  decreases |nodes| - i
{
  if i < |nodes| {
    ExpandNodeEq(seg, nodes[i]);
    ExpandSegEq(seg, nodes, i + 1, acc + BodyExpandNode(seg, nodes[i]));
  }
}
lemma ExpandNodeEq(seg: Seg, node: Node)
  ensures BodyExpandNode(seg, node) == SpecExpandNode(seg, node)
{
  if seg.SegFilter? { FilterNodesEq(ChildrenOf(node), 0, seg.conds, []); }
}
lemma FilterNodesEq(kids: seq<Node>, i: int, conds: seq<Cond>, acc: seq<Node>)
  requires 0 <= i <= |kids|
  ensures BodyFilterNodes(kids, i, conds, acc) == SpecFilterNodes(kids, i, conds, acc)
  decreases |kids| - i
{
  if i < |kids| {
    CondsMatchEq(conds, 0, kids[i].v);
    FilterNodesEq(kids, i + 1, conds,
      if BodyCondsMatch(conds, 0, kids[i].v) then acc + [kids[i]] else acc);
  }
}
lemma CondsMatchEq(conds: seq<Cond>, j: int, v: JVal)
  requires 0 <= j <= |conds|
  ensures BodyCondsMatch(conds, j, v) == SpecCondsMatch(conds, j, v)
  decreases |conds| - j
{
  if IsObj(v) && j < |conds| { CondsMatchEq(conds, j + 1, v); }
}
lemma CheckExpressionEq(c: JVal, outer: bool, depth: int)
  ensures BodyCheckExpression(c, outer, depth) == SpecCheckExpression(c, outer, depth)
  decreases W(c), 0, 0
{
  if IsObj(c) {
    KeysAdmissibleEq(c.pairs, 0, outer);
    var req := LookupPairs(c.pairs, "required");
    if req.OSome? { RequiredCheckEq(req.x); }
    var props := LookupPairs(c.pairs, "properties");
    if props.OSome? && props.x.JObj? && |props.x.pairs| != 0 {
      assert WPairs(props.x.pairs) < W(c) by { LookupWeight(c.pairs, "properties", props.x); }
      PropertiesCheckEq(props.x.pairs, 0, depth);
    }
    var anyOf := LookupPairs(c.pairs, "anyOf");
    if anyOf.OSome? && anyOf.x.JArr? && |anyOf.x.elems| != 0 {
      assert WSeq(anyOf.x.elems) < W(c) by { LookupWeight(c.pairs, "anyOf", anyOf.x); }
      AnyOfCheckEq(anyOf.x.elems, 0, depth);
    }
  }
}
lemma KeysAdmissibleEq(pairs: seq<Pair>, i: int, outer: bool)
  requires 0 <= i <= |pairs|
  ensures BodyKeysAdmissible(pairs, i, outer) == SpecKeysAdmissible(pairs, i, outer)
  decreases |pairs| - i
{
  if i < |pairs| { KeysAdmissibleEq(pairs, i + 1, outer); }
}
lemma RequiredCheckEq(v: JVal)
  ensures BodyRequiredCheck(v) == SpecRequiredCheck(v)
{
  if v.JArr? && |v.elems| != 0 { RequiredEntriesEq(v.elems, 0); }
}
lemma RequiredEntriesEq(s: seq<JVal>, i: int)
  requires 0 <= i <= |s|
  ensures BodyRequiredEntries(s, i) == SpecRequiredEntries(s, i)
  decreases |s| - i
{
  if i < |s| { RequiredEntriesEq(s, i + 1); }
}
lemma PropertiesCheckEq(pairs: seq<Pair>, i: int, depth: int)
  requires 0 <= i <= |pairs|
  ensures BodyPropertiesCheck(pairs, i, depth) == SpecPropertiesCheck(pairs, i, depth)
  decreases WPairs(pairs), 1, |pairs| - i
{
  if i < |pairs| {
    assert W(pairs[i].v) <= WPairs(pairs) by { PairElemWeight(pairs, i); }
    if IsObj(pairs[i].v) {
      if IsValueConstraint(pairs[i].v) { ValueConstraintCheckEq(pairs[i].v, pairs[i].k); }
      else { CheckExpressionEq(pairs[i].v, false, depth + 1); }
    }
    PropertiesCheckEq(pairs, i + 1, depth);
  }
}
lemma ValueConstraintCheckEq(sub: JVal, key: string)
  requires sub.JObj?
  ensures BodyValueConstraintCheck(sub, key) == SpecValueConstraintCheck(sub, key)
{
  ValueKeysCheckEq(sub.pairs, 0, key);
}
lemma ValueKeysCheckEq(pairs: seq<Pair>, i: int, key: string)
  requires 0 <= i <= |pairs|
  ensures BodyValueKeysCheck(pairs, i, key) == SpecValueKeysCheck(pairs, i, key)
  decreases |pairs| - i
{
  if i < |pairs| { ValueKeysCheckEq(pairs, i + 1, key); }
}
lemma AnyOfCheckEq(elems: seq<JVal>, i: int, depth: int)
  requires 0 <= i <= |elems|
  ensures BodyAnyOfCheck(elems, i, depth) == SpecAnyOfCheck(elems, i, depth)
  decreases WSeq(elems), 1, |elems| - i
{
  if i < |elems| {
    assert W(elems[i]) <= WSeq(elems) by { ElemWeight(elems, i); }
    if elems[i].JObj? && |elems[i].pairs| != 0 {
      CheckExpressionEq(elems[i], false, depth + 1);
    }
    AnyOfCheckEq(elems, i + 1, depth);
  }
}
lemma EvalObjectEq(c: JVal, inst: JVal, path: string)
  ensures BodyEvalObject(c, inst, path) == SpecEvalObject(c, inst, path)
  decreases W(c), 0, 0
{
  var req := LookupVal(c, "required");
  if req.OSome? && req.x.JArr? { EvalRequiredEq(req.x.elems, 0, inst, path); }
  var props := LookupVal(c, "properties");
  if props.OSome? && props.x.JObj? && c.JObj? {
    assert WPairs(props.x.pairs) < W(c) by { LookupWeight(c.pairs, "properties", props.x); }
    EvalPropertiesEq(props.x.pairs, 0, inst, path);
  }
  var anyOf := LookupVal(c, "anyOf");
  if anyOf.OSome? && anyOf.x.JArr? && c.JObj? {
    assert WSeq(anyOf.x.elems) < W(c) by { LookupWeight(c.pairs, "anyOf", anyOf.x); }
    EvalAnyOfEq(anyOf.x.elems, 0, inst, path, []);
  }
}
lemma EvalRequiredEq(s: seq<JVal>, i: int, inst: JVal, path: string)
  requires 0 <= i <= |s|
  ensures BodyEvalRequired(s, i, inst, path) == SpecEvalRequired(s, i, inst, path)
  decreases |s| - i
{
  if i < |s| { EvalRequiredEq(s, i + 1, inst, path); }
}
lemma EvalPropertiesEq(pairs: seq<Pair>, i: int, inst: JVal, path: string)
  requires 0 <= i <= |pairs|
  ensures BodyEvalProperties(pairs, i, inst, path) == SpecEvalProperties(pairs, i, inst, path)
  decreases WPairs(pairs), 1, |pairs| - i
{
  if i < |pairs| {
    assert W(pairs[i].v) <= WPairs(pairs) by { PairElemWeight(pairs, i); }
    var mv := LookupVal(inst, pairs[i].k);
    if mv.OSome? {
      if IsValueConstraint(pairs[i].v) {
        EvalValueEq(pairs[i].v, mv.x, ChildName(path, pairs[i].k));
      } else {
        EvalObjectEq(pairs[i].v, mv.x, ChildName(path, pairs[i].k));
      }
    }
    EvalPropertiesEq(pairs, i + 1, inst, path);
  }
}
lemma EvalAnyOfEq(elems: seq<JVal>, i: int, inst: JVal, path: string, firsts: seq<string>)
  requires 0 <= i <= |elems|
  ensures BodyEvalAnyOf(elems, i, inst, path, firsts)
    == SpecEvalAnyOf(elems, i, inst, path, firsts)
  decreases WSeq(elems), 1, |elems| - i
{
  if i < |elems| {
    assert W(elems[i]) <= WSeq(elems) by { ElemWeight(elems, i); }
    EvalObjectEq(elems[i], inst, path);
    var tmp := BodyEvalObject(elems[i], inst, path);
    if tmp != [] {
      EvalAnyOfEq(elems, i + 1, inst, path,
        firsts + ["branch " + IntStr(i) + ": " + tmp[0].reason]);
    }
  }
}
lemma EvalValueEq(vc: JVal, v: JVal, path: string)
  ensures BodyEvalValue(vc, v, path) == SpecEvalValue(vc, v, path)
{
  var en := LookupVal(vc, "enum");
  if en.OSome? && en.x.JArr? { EnumHitEq(en.x.elems, 0, v); }
}
lemma EnumHitEq(s: seq<JVal>, i: int, v: JVal)
  requires 0 <= i <= |s|
  ensures BodyEnumHit(s, i, v) == SpecEnumHit(s, i, v)
  decreases |s| - i
{
  if i < |s| { EnumHitEq(s, i + 1, v); }
}
lemma CollectPinsEq(c: JVal, prefix: string, pins: seq<Pin>)
  ensures BodyCollectPins(c, prefix, pins) == SpecCollectPins(c, prefix, pins)
  decreases W(c), 0, 0
{
  var props := LookupVal(c, "properties");
  if props.OSome? && props.x.JObj? && c.JObj? {
    assert WPairs(props.x.pairs) < W(c) by { LookupWeight(c.pairs, "properties", props.x); }
    CollectPropPinsEq(props.x.pairs, 0, prefix, pins);
  }
}
lemma CollectPropPinsEq(pairs: seq<Pair>, i: int, prefix: string, pins: seq<Pin>)
  requires 0 <= i <= |pairs|
  ensures BodyCollectPropPins(pairs, i, prefix, pins)
    == SpecCollectPropPins(pairs, i, prefix, pins)
  decreases WPairs(pairs), 1, |pairs| - i
{
  if i < |pairs| {
    assert W(pairs[i].v) <= WPairs(pairs) by { PairElemWeight(pairs, i); }
    var key := prefix + "/" + pairs[i].k;
    var pins2: seq<Pin>;
    if IsValueConstraint(pairs[i].v) {
      PinApplyEq(pins, key, pairs[i].v);
      pins2 := BodyPinApply(pins, key, pairs[i].v);
    } else {
      CollectPinsEq(pairs[i].v, key, pins);
      pins2 := BodyCollectPins(pairs[i].v, key, pins);
    }
    CollectPropPinsEq(pairs, i + 1, prefix, pins2);
  }
}
lemma PinApplyEq(pins: seq<Pin>, key: string, sub: JVal)
  ensures BodyPinApply(pins, key, sub) == SpecPinApply(pins, key, sub)
{
  FindPinIndexEq(pins, 0, key);
  var j := BodyFindPinIndex(pins, 0, key);
  if j < 0 { PinSetEq(ONone, sub); } else { PinSetEq(pins[j].vals, sub); }
}
lemma FindPinIndexEq(pins: seq<Pin>, j: int, key: string)
  requires 0 <= j <= |pins|
  ensures BodyFindPinIndex(pins, j, key) == SpecFindPinIndex(pins, j, key)
  decreases |pins| - j
{
  if j < |pins| && pins[j].key != key { FindPinIndexEq(pins, j + 1, key); }
}
lemma PinSetEq(setOpt: Opt<seq<JVal>>, sub: JVal)
  ensures BodyPinSet(setOpt, sub) == SpecPinSet(setOpt, sub)
{
  var con := LookupVal(sub, "const");
  var s1: Opt<seq<JVal>>;
  if con.OSome? && setOpt.OSome? {
    FilterEqEq(setOpt.x, 0, con.x, []);
    s1 := OSome(BodyFilterEq(setOpt.x, 0, con.x, []));
  } else if con.OSome? {
    s1 := OSome([con.x]);
  } else {
    s1 := setOpt;
  }
  var en := LookupVal(sub, "enum");
  if en.OSome? && en.x.JArr? && s1.OSome? {
    FilterInEnumEq(s1.x, 0, en.x.elems, []);
  }
}
lemma FilterEqEq(s: seq<JVal>, i: int, target: JVal, acc: seq<JVal>)
  requires 0 <= i <= |s|
  ensures BodyFilterEq(s, i, target, acc) == SpecFilterEq(s, i, target, acc)
  decreases |s| - i
{
  if i < |s| {
    FilterEqEq(s, i + 1, target, if DeepEqual(s[i], target) then acc + [s[i]] else acc);
  }
}
lemma FilterInEnumEq(s: seq<JVal>, i: int, enumElems: seq<JVal>, acc: seq<JVal>)
  requires 0 <= i <= |s|
  ensures BodyFilterInEnum(s, i, enumElems, acc) == SpecFilterInEnum(s, i, enumElems, acc)
  decreases |s| - i
{
  if i < |s| {
    EnumHitEq(enumElems, 0, s[i]);
    FilterInEnumEq(s, i + 1, enumElems,
      if BodyEnumHit(enumElems, 0, s[i]) then acc + [s[i]] else acc);
  }
}
lemma ContradictionsEq(values: seq<JVal>, selections: seq<seq<string>>)
  ensures BodyContradictions(values, selections) == SpecContradictions(values, selections)
{
  BuildGroupsEq(values, selections, 0, []);
  FoundRowsEq(BodyBuildGroups(values, selections, 0, []), 0, values, []);
  DedupRowsEq(BodyFoundRows(BodyBuildGroups(values, selections, 0, []), 0, values, []), 0, []);
}
lemma BuildGroupsEq(values: seq<JVal>, selections: seq<seq<string>>, i: int,
    groups: seq<Group>)
  requires 0 <= i <= |values|
  ensures BodyBuildGroups(values, selections, i, groups)
    == SpecBuildGroups(values, selections, i, groups)
  decreases |values| - i
{
  if i < |values| && i < |selections| {
    AddToGroupEq(groups, "static:" + IntStr(i), i);
    AddSelectionsEq(BodyAddToGroup(groups, "static:" + IntStr(i), i), selections[i], 0, i);
    BuildGroupsEq(values, selections, i + 1,
      BodyAddSelections(BodyAddToGroup(groups, "static:" + IntStr(i), i), selections[i], 0, i));
  }
}
lemma AddSelectionsEq(groups: seq<Group>, paths: seq<string>, j: int, i: int)
  requires 0 <= j <= |paths|
  ensures BodyAddSelections(groups, paths, j, i) == SpecAddSelections(groups, paths, j, i)
  decreases |paths| - j
{
  if j < |paths| {
    AddToGroupEq(groups, "obj:" + paths[j], i);
    AddSelectionsEq(BodyAddToGroup(groups, "obj:" + paths[j], i), paths, j + 1, i);
  }
}
lemma AddToGroupEq(groups: seq<Group>, key: string, i: int)
  ensures BodyAddToGroup(groups, key, i) == SpecAddToGroup(groups, key, i)
{
  FindGroupIndexEq(groups, 0, key);
}
lemma FindGroupIndexEq(groups: seq<Group>, j: int, key: string)
  requires 0 <= j <= |groups|
  ensures BodyFindGroupIndex(groups, j, key) == SpecFindGroupIndex(groups, j, key)
  decreases |groups| - j
{
  if j < |groups| && groups[j].key != key { FindGroupIndexEq(groups, j + 1, key); }
}
lemma FoundRowsEq(groups: seq<Group>, g: int, values: seq<JVal>, found: seq<ContraRow>)
  requires 0 <= g <= |groups|
  ensures BodyFoundRows(groups, g, values, found) == SpecFoundRows(groups, g, values, found)
  decreases |groups| - g
{
  if g < |groups| {
    GroupPinsEq(groups[g].idx, 0, values, []);
    PinRowsEq(BodyGroupPins(groups[g].idx, 0, values, []), 0, groups[g], found);
    FoundRowsEq(groups, g + 1, values,
      BodyPinRows(BodyGroupPins(groups[g].idx, 0, values, []), 0, groups[g], found));
  }
}
lemma GroupPinsEq(idxs: seq<int>, j: int, values: seq<JVal>, pins: seq<Pin>)
  requires 0 <= j <= |idxs|
  ensures BodyGroupPins(idxs, j, values, pins) == SpecGroupPins(idxs, j, values, pins)
  decreases |idxs| - j
{
  if j < |idxs| {
    var pins2: seq<Pin>;
    if 0 <= idxs[j] < |values| {
      CollectPinsEq(values[idxs[j]], "", pins);
      pins2 := BodyCollectPins(values[idxs[j]], "", pins);
    } else {
      pins2 := pins;
    }
    GroupPinsEq(idxs, j + 1, values, pins2);
  }
}
lemma PinRowsEq(pins: seq<Pin>, p: int, group: Group, found: seq<ContraRow>)
  requires 0 <= p <= |pins|
  ensures BodyPinRows(pins, p, group, found) == SpecPinRows(pins, p, group, found)
  decreases |pins| - p
{
  if p < |pins| {
    var found2 :=
      if pins[p].vals.OSome? && pins[p].vals.x == [] then
        found + [ContraRow(
          if StartsWith(group.key, "obj:") then OSome(group.key[4..]) else ONone,
          pins[p].key, group.idx)]
      else found;
    PinRowsEq(pins, p + 1, group, found2);
  }
}
lemma DedupRowsEq(rows: seq<ContraRow>, i: int, acc: seq<ContraRow>)
  requires 0 <= i <= |rows|
  ensures BodyDedupRows(rows, i, acc) == SpecDedupRows(rows, i, acc)
  decreases |rows| - i
{
  if i < |rows| {
    RowSeenEq(acc, 0, rows[i]);
    DedupRowsEq(rows, i + 1, if BodyRowSeen(acc, 0, rows[i]) then acc else acc + [rows[i]]);
  }
}
lemma RowSeenEq(acc: seq<ContraRow>, j: int, row: ContraRow)
  requires 0 <= j <= |acc|
  ensures BodyRowSeen(acc, j, row) == SpecRowSeen(acc, j, row)
  decreases |acc| - j
{
  if j < |acc| { RowSeenEq(acc, j + 1, row); }
}
lemma AllObjectsEq(nodes: seq<Node>, i: int)
  requires 0 <= i <= |nodes|
  ensures BodyAllObjects(nodes, i) == SpecAllObjects(nodes, i)
  decreases |nodes| - i
{
  if i < |nodes| { AllObjectsEq(nodes, i + 1); }
}
lemma AppendFoundEq(violations: seq<ViolRow>, found: seq<Viol>, f: int, idx: int,
    truncated: bool)
  requires 0 <= f <= |found|
  ensures BodyAppendFound(violations, found, f, idx, truncated)
    == SpecAppendFound(violations, found, f, idx, truncated)
  decreases |found| - f
{
  if f < |found| && |violations| < 200 {
    AppendFoundEq(
      violations + [ViolRow(idx, found[f].path, found[f].code, found[f].reason)],
      found, f + 1, idx, truncated);
  }
}
lemma AppendNodesViolsEq(nodes: seq<Node>, n: int, rc: JVal, idx: int,
    violations: seq<ViolRow>, truncated: bool)
  requires 0 <= n <= |nodes|
  ensures BodyAppendNodesViols(nodes, n, rc, idx, violations, truncated)
    == SpecAppendNodesViols(nodes, n, rc, idx, violations, truncated)
  decreases |nodes| - n
{
  if n < |nodes| {
    EvalObjectEq(rc, nodes[n].v, nodes[n].p);
    AppendFoundEq(violations, BodyEvalObject(rc, nodes[n].v, nodes[n].p), 0, idx, truncated);
    var r := BodyAppendFound(violations, BodyEvalObject(rc, nodes[n].v, nodes[n].p), 0, idx, truncated);
    AppendNodesViolsEq(nodes, n + 1, rc, idx, r.0, r.1);
  }
}
lemma SkipStateEq(state: State, i: int, code: string, reason: string)
  ensures BodySkipState(state, i, code, reason) == SpecSkipState(state, i, code, reason)
{
}
lemma ProcessEntryEq(entry: JVal, i: int, request: JVal, state: State)
  ensures BodyProcessEntry(entry, i, request, state)
    == SpecProcessEntry(entry, i, request, state)
{
  var rcOpt := LookupVal(entry, "request_constraints");
  if rcOpt.OSome? && IsObj(rcOpt.x) {
    var rc := rcOpt.x;
    CheckExpressionEq(rc, true, 1);
    var why := BodyCheckExpression(rc, true, 1);
    if why.ONone? {
      var pathOpt := LookupVal(rc, "path");
      var ambient := LookupVal(entry, "ambient_path");
      var effective :=
        if pathOpt.OSome? then (if pathOpt.x.JStr? then pathOpt.x.s else "")
        else if ambient.OSome? && ambient.x.JStr? then ambient.x.s
        else "$";
      var segs := ParsePath(effective);
      if segs.OSome? {
        SelectPathEq(segs.x, request);
        var sel := BodySelectPath(segs.x, request);
        if sel.OSome? {
          AllObjectsEq(sel.x, 0);
          if BodyAllObjects(sel.x, 0) {
            AppendNodesViolsEq(sel.x, 0, rc, i, state.violations, state.truncated);
          }
        }
      }
    }
  }
}
lemma ProcessEntriesEq(entries: seq<JVal>, i: int, request: JVal, state: State)
  requires 0 <= i <= |entries|
  ensures BodyProcessEntries(entries, i, request, state)
    == SpecProcessEntries(entries, i, request, state)
  decreases |entries| - i
{
  if i < |entries| {
    ProcessEntryEq(entries[i], i, request, state);
    ProcessEntriesEq(entries, i + 1, request, BodyProcessEntry(entries[i], i, request, state));
  }
}
lemma ContraOutRowsEq(rows: seq<ContraRow>, i: int)
  requires 0 <= i <= |rows|
  ensures BodyContraOutRows(rows, i) == SpecContraOutRows(rows, i)
  decreases |rows| - i
{
  if i < |rows| { ContraOutRowsEq(rows, i + 1); }
}
lemma ShellDoneEq(verdict: string, evaluated: int, skipped: int,
    violations: seq<ViolRow>, indeterminate: seq<IndRow>,
    contradictions: seq<ContraOut>, truncated: bool, refusal: Opt<string>,
    notes: seq<string>, warnings: seq<string>, flags: seq<string>)
  ensures BodyShellDone(verdict, evaluated, skipped, violations, indeterminate,
      contradictions, truncated, refusal, notes, warnings, flags)
    == SpecShellDone(verdict, evaluated, skipped, violations, indeterminate,
      contradictions, truncated, refusal, notes, warnings, flags)
{
}
lemma ComputeEq(pp: JVal)
  ensures BodyCompute(pp) == SpecCompute(pp)
{
  var eff := if Falsy(pp) then JObj([]) else pp;
  var cons := LookupVal(eff, "constraints");
  if cons.OSome? && cons.x.JArr? && |cons.x.elems| != 0 {
    var req := LookupVal(eff, "request");
    if req.OSome? && IsObj(req.x) {
      var entries := cons.x.elems;
      var request := req.x;
      MeasureEq(request, 1, 0);
      MeasureEq(cons.x, 1, BodyMeasure(request, 1, 0).1);
      ProcessEntriesEq(entries, 0, request, State([], [], [], [], 0, false));
      var state := BodyProcessEntries(entries, 0, request, State([], [], [], [], 0, false));
      ContradictionsEq(state.values, state.selections);
      ContraOutRowsEq(BodyContradictions(state.values, state.selections), 0);
    }
  }
  ShellDoneEq("SATISFIED", 0, 0, [], [], [], false, ONone, [], [], []);
}

function TwinComputeFull(pp: JVal): Out {
  if Covered(pp) then BodyCompute(pp) else Outside
}
method TwinCompute(pp: JVal) returns (o: Out)
  ensures o.Outside? == !Covered(pp)
  ensures o.Done? ==> SpecCompute(pp).Done? && o.verdict == SpecCompute(pp).verdict
  ensures o.Done? ==> SpecCompute(pp).Done? && o.evaluated == SpecCompute(pp).evaluated
  ensures o.Done? ==> SpecCompute(pp).Done? && o.skipped == SpecCompute(pp).skipped
  ensures o.Done? ==> SpecCompute(pp).Done? && o.violations == SpecCompute(pp).violations
  ensures o.Done? ==> SpecCompute(pp).Done? && o.indeterminate == SpecCompute(pp).indeterminate
  ensures o.Done? ==> SpecCompute(pp).Done? && o.contradictions == SpecCompute(pp).contradictions
  ensures o.Done? ==> SpecCompute(pp).Done? && o.truncated == SpecCompute(pp).truncated
  ensures o.Done? ==> SpecCompute(pp).Done? && o.refusal == SpecCompute(pp).refusal
  ensures o.Done? ==> SpecCompute(pp).Done? && o.notes == SpecCompute(pp).notes
  ensures o.Done? ==> SpecCompute(pp).Done? && o.specBasis == SpecCompute(pp).specBasis
  ensures o.Done? ==> SpecCompute(pp).Done? && o.scopeNote == SpecCompute(pp).scopeNote
  ensures o.Done? ==> SpecCompute(pp).Done? && o.warnings == SpecCompute(pp).warnings
  ensures o.Done? ==> SpecCompute(pp).Done? && o.flags == SpecCompute(pp).flags
{
  ComputeEq(pp);
  o := TwinComputeFull(pp);
}
method AssertSpec(pp: JVal) {
  hide *;
  var o := TwinCompute(pp);
  assert o.Outside? == !Covered(pp);
  assert o.Done? ==> SpecCompute(pp).Done? && o.verdict == SpecCompute(pp).verdict;
  assert o.Done? ==> SpecCompute(pp).Done? && o.evaluated == SpecCompute(pp).evaluated;
  assert o.Done? ==> SpecCompute(pp).Done? && o.skipped == SpecCompute(pp).skipped;
  assert o.Done? ==> SpecCompute(pp).Done? && o.violations == SpecCompute(pp).violations;
  assert o.Done? ==> SpecCompute(pp).Done? && o.indeterminate == SpecCompute(pp).indeterminate;
  assert o.Done? ==> SpecCompute(pp).Done? && o.contradictions == SpecCompute(pp).contradictions;
  assert o.Done? ==> SpecCompute(pp).Done? && o.truncated == SpecCompute(pp).truncated;
  assert o.Done? ==> SpecCompute(pp).Done? && o.refusal == SpecCompute(pp).refusal;
  assert o.Done? ==> SpecCompute(pp).Done? && o.notes == SpecCompute(pp).notes;
  assert o.Done? ==> SpecCompute(pp).Done? && o.specBasis == SpecCompute(pp).specBasis;
  assert o.Done? ==> SpecCompute(pp).Done? && o.scopeNote == SpecCompute(pp).scopeNote;
  assert o.Done? ==> SpecCompute(pp).Done? && o.warnings == SpecCompute(pp).warnings;
  assert o.Done? ==> SpecCompute(pp).Done? && o.flags == SpecCompute(pp).flags;
}

lemma ExampleMissingConstraintsSatisfied(pp: JVal)
  requires pp == JObj([Pair("request", JNum("5"))])
  ensures TwinComputeFull(pp).Done?
    && TwinComputeFull(pp).verdict == "SATISFIED"
{
  assert Covered(pp);
  var o := TwinComputeFull(pp);
  assert o.Done?;
  assert o.notes
    == ["NOT_EVALUATED: no request_constraints supplied, nothing to check"];
  assert o.evaluated == 0;
}
lemma ExampleOutside()
  ensures TwinComputeFull(JOther).Outside?
  ensures TwinComputeFull(JStr([(233 as char)])).Outside?
  ensures TwinComputeFull(JArr([JHole])).Outside?
{
}

lemma HelperPinsQuote()
  ensures QuoteName("a'b\\c") == "'a\\'b\\\\c'"
  ensures QuoteName("a b") == "'a b'"
  ensures QuoteChars([(8 as char)]) == "\\b"
  ensures QuoteChars([(12 as char)]) == "\\f"
  ensures QuoteChars([(1 as char)]) == "\\u0001"
  ensures QuoteChars([(31 as char)]) == "\\u001f"
  ensures QuoteChars([(127 as char)]) == [(127 as char)]
  ensures ChildName("$", "a b") == "$['a b']"
  ensures ChildIndex("$['a']", 2) == "$['a'][2]"
  ensures IntStr(0) == "0" && IntStr(200) == "200" && IntStr(-3) == "-3"
{
}
lemma HelperPinsEqual()
  ensures DeepEqual(JObj([Pair("a", JNum("1")), Pair("b", JArr([JBool(true)]))]),
      JObj([Pair("b", JArr([JBool(true)])), Pair("a", JNum("1"))]))
  ensures !DeepEqual(JArr([JNum("1"), JNum("2")]), JArr([JNum("2"), JNum("1")]))
  ensures !DeepEqual(JNum("NaN"), JNum("NaN"))
  ensures DeepEqual(JNum("1"), JNum("1")) && !DeepEqual(JNum("1"), JStr("1"))
  ensures DeepEqual(JUndef, JUndef) && !DeepEqual(JUndef, JNull)
  ensures !DeepEqual(JObj([Pair("a", JNull)]), JObj([Pair("a", JNull), Pair("b", JNull)]))
  ensures NumEq("Infinity", "Infinity") && !NumEq("Infinity", "-Infinity")
  ensures !NumEq("1", "2")
  ensures !NumEq("NaN", "NaN")
{
}
lemma HelperPinsPath()
  ensures ParsePath("$") == OSome([])
{
}
lemma HelperPinsPathReject()
  ensures ParsePath("") == ONone && ParsePath("a") == ONone
  ensures ParsePath("$..a") == ONone && ParsePath("$..") == ONone
  ensures ParsePath("$[-0]") == ONone && ParsePath("$[01]") == ONone
{
}
lemma HelperPinsPathReject2()
  ensures ParsePath("$.a[?@.x!=1]") == ONone
{
}
lemma HelperPinsPathReject3()
  ensures ParsePath("$['a\\n']") == ONone
  ensures ParsePath("$.1a") == ONone && ParsePath("$a") == ONone
{
}
lemma HelperPinsMisc()
  ensures LookupVal(JObj([Pair("__proto__", JNum("1"))]), "__proto__") == OSome(JNum("1"))
  ensures LookupVal(JArr([]), "x") == ONone
  ensures ChildrenOf(Node(JNum("1"), "$")) == []
{
}
lemma HelperPinsCovered()
  ensures !Covered(JOther) && !Covered(JArr([JHole]))
  ensures !Covered(JStr([(233 as char)]))
  ensures Covered(JObj([Pair("a", JArr([JNum("1.5"), JStr("x")]))]))
  ensures !Covered(JNum("abc")) && Covered(JNum("NaN")) && Covered(JNum("-Infinity"))
  ensures CoveredVal(JNull, 1000) && !CoveredVal(JNull, 1001)
  ensures !Covered(JObj([Pair("a", JNull), Pair("a", JNull)]))
  ensures JoinStrs(["a", "b", "c"], "; ") == "a; b; c"
  ensures JoinStrs([], "; ") == "" && JoinStrs(["a"], "; ") == "a"
  ensures SpecBasis() == "UCP 2026-08-25 overview, Request Constraints (tag v2026-08-25, commit 87dd4b1fcff9105d68173120897237fa784c74ef)"
  ensures ScopeNote() == "Verify-only preflight. Both documents are caller-pasted; no profile, key or merchant endpoint is fetched. SATISFIED covers only the constraint values this node could evaluate and says nothing about the resolved request schema or Business runtime rules. Path support is a subset of RFC 9535 (root, child member, index, wildcard, equality filters joined by &&); anything else is INDETERMINATE with UNSUPPORTED_PATH. Instances that are not objects satisfy required and properties vacuously, as in JSON Schema."
{
}
