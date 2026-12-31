// art-285-acdc-delegation-chain-verifier -- Dafny model of compute() output_payload.
// SAID (SHA-256) hash check is taken as given: each credential carries the
// computed SAID string produced by the driver's pasted kernel SHA-256 code.

datatype JVal =
  JNum(r: real, txt: string) |
  JNaN |
  JPosInf |
  JNegInf |
  JMissing |
  JNull |
  JStr(s: string) |
  JBool(b: bool) |
  JArr(xs: seq<JVal>) |
  JObj(keys: seq<string>, vals: seq<JVal>)

datatype Cred = Cred(
  dVal: JVal, sVal: JVal, sseVal: JVal, revVal: JVal,
  eVal: JVal, iVal: JVal, aVal: JVal, computedVal: JVal
)

datatype OptCreds = NoCreds | SomeCreds(xs: seq<Cred>)
datatype Inputs = Inputs(creds: OptCreds, expectedRoot: JVal, maxDepthVal: JVal)
datatype Depth = DFin(r: real) | DNegInf
datatype OutIdx = OIdxFin(r: real) | OIdxNegInf
datatype OptStr = OSNone | OSSome(s: string)
datatype SaidFail = SaidFail(idx: OutIdx, code: string, detail: OptStr)
datatype EdgeFail = EdgeFail(idx: OutIdx, code: string, detail: OptStr)
datatype RevRec = RevRec(idx: int, status: JVal)
datatype OptEdge = NoEdge | SomeEdge(e: JVal)
datatype Result = Result(
  isMissing: bool,
  valid: bool,
  chainDepth: int,
  rootAidMatched: bool,
  saidFailures: seq<SaidFail>,
  edgeFailures: seq<EdgeFail>,
  revocations: seq<RevRec>
)

function EmptyCred(): Cred {
  Cred(JMissing, JMissing, JMissing, JMissing, JMissing, JMissing, JMissing, JMissing)
}

function CredsList(inp: Inputs): seq<Cred> {
  match inp.creds
  case NoCreds => []
  case SomeCreds(xs) => xs
}

function CredsMissing(inp: Inputs): bool {
  |CredsList(inp)| == 0
}

function JTruthy(v: JVal): bool {
  if v.JStr? then |v.s| > 0
  else if v.JNum? then v.r != 0.0
  else if v.JBool? then v.b
  else if v.JPosInf? || v.JNegInf? then true
  else if v.JArr? || v.JObj? then true
  else false
}

function ArrStr(xs: seq<JVal>): string
  decreases xs
{
  if |xs| == 0 then ""
  else
    var h := xs[0];
    var hs := if h.JNull? || h.JMissing? then "" else JToStr(h);
    if |xs| == 1 then hs else hs + "," + ArrStr(xs[1..])
}

function JToStr(v: JVal): string
  decreases v
{
  if v.JStr? then v.s
  else if v.JNum? then v.txt
  else if v.JBool? then (if v.b then "true" else "false")
  else if v.JNull? then "null"
  else if v.JMissing? then "undefined"
  else if v.JNaN? then "NaN"
  else if v.JPosInf? then "Infinity"
  else if v.JNegInf? then "-Infinity"
  else if v.JArr? then ArrStr(v.xs)
  else "[object Object]"
}

function JEq(a: JVal, b: JVal): bool {
  if a.JNum? && b.JNum? then a.r == b.r
  else if a.JStr? && b.JStr? then a.s == b.s
  else if a.JBool? && b.JBool? then a.b == b.b
  else if a.JMissing? && b.JMissing? then true
  else if a.JNull? && b.JNull? then true
  else if a.JPosInf? && b.JPosInf? then true
  else if a.JNegInf? && b.JNegInf? then true
  else false
}

function FindKey(keys: seq<string>, vals: seq<JVal>, key: string): JVal
  decreases |keys|
{
  if |keys| == 0 || |vals| == 0 then JMissing
  else if keys[0] == key then vals[0]
  else FindKey(keys[1..], vals[1..], key)
}

function JGet(v: JVal, key: string): JVal {
  if v.JObj? then FindKey(v.keys, v.vals, key) else JMissing
}

function Nullish(v: JVal): JVal {
  if v.JMissing? || v.JNull? then JNull else v
}

function LowerChar(c: char): char {
  var n := c as int;
  if 65 <= n && n <= 90 then (n + 32) as char else c
}

function LowerAscii(s: string): string
  decreases |s|
{
  if |s| == 0 then ""
  else
    var h := LowerChar(s[0]);
    var rest := LowerAscii(s[1..]);
    [h] + rest
}

function NormalizeD(s: string): string {
  if |s| >= 2 && s[0] == '0' && s[1] == 'x' then LowerAscii(s[2..]) else LowerAscii(s)
}

function DStr(c: Cred): string {
  if c.dVal.JStr? then c.dVal.s else ""
}

function DValid(c: Cred): bool {
  c.dVal.JStr? && |DStr(c)| > 0
}

function ComputedStr(c: Cred): string {
  if c.computedVal.JStr? then c.computedVal.s else JToStr(c.computedVal)
}

function DigitChar(d: int): char
  requires 0 <= d < 10
{
  "0123456789"[d]
}

function NatStr(n: int): string
  requires n >= 0
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else
    var pre := NatStr(n / 10);
    pre + [DigitChar(n % 10)]
}

function IntStr(n: int): string {
  if n < 0 then "-" + NatStr(-n) else NatStr(n)
}

function DepthOf(inp: Inputs): Depth {
  var v := inp.maxDepthVal;
  if v.JMissing? || v.JNaN? then DFin(10.0)
  else if v.JNegInf? then DNegInf
  else if v.JPosInf? then DFin(50.0)
  else if v.JNum? then
    if v.r == 0.0 then DFin(10.0)
    else if v.r < 50.0 then DFin(v.r)
    else DFin(50.0)
  else DFin(10.0)
}

function DepthIsNegInf(inp: Inputs): bool {
  DepthOf(inp).DNegInf?
}

function DepthReal(inp: Inputs): real {
  match DepthOf(inp)
  case DFin(r) => r
  case DNegInf => 0.0
}

function DepthText(inp: Inputs): string {
  var v := inp.maxDepthVal;
  if v.JMissing? || v.JNaN? then "10"
  else if v.JNegInf? then "-Infinity"
  else if v.JPosInf? then "50"
  else if v.JNum? then
    if v.r == 0.0 then "10"
    else if v.r < 50.0 then v.txt
    else "50"
  else "10"
}

function DepthIdx(inp: Inputs): OutIdx {
  if DepthIsNegInf(inp) then OIdxNegInf else OIdxFin(DepthReal(inp))
}

function FloorBelow(r: real, hi: int): int
  requires hi >= 0
  decreases hi
{
  if hi == 0 then 0
  else if (hi as real) > r then FloorBelow(r, hi - 1)
  else hi
}

function SliceLen(len: int, inp: Inputs): int
  requires len >= 0
{
  if DepthIsNegInf(inp) then 0
  else
    var r := DepthReal(inp);
    if !((len as real) > r) then len
    else if r >= 0.0 then FloorBelow(r, len)
    else
      var s := FloorBelow(-r, len);
      if s == 0 then 0
      else if len - s > 0 then len - s else 0
}

function BoundedLen(inp: Inputs): int {
  if CredsMissing(inp) then 0 else SliceLen(|CredsList(inp)|, inp)
}

function DepthExceeded(inp: Inputs): bool {
  if CredsMissing(inp) then false
  else if DepthIsNegInf(inp) then true
  else (|CredsList(inp)| as real) > DepthReal(inp)
}

function CredAt(inp: Inputs, i: int): Cred {
  var xs := CredsList(inp);
  if 0 <= i && i < |xs| then xs[i] else EmptyCred()
}

function SaidLoop(inp: Inputs, i: int, n: int): seq<SaidFail>
  decreases n - i
{
  if i >= n then []
  else
    var c := CredAt(inp, i);
    if !DValid(c) then
      [SaidFail(OIdxFin(i as real), "SAID_MISSING", OSSome("credential has no d (SAID) field"))] +
        SaidLoop(inp, i + 1, n)
    else
      var f1 := if !JEq(c.computedVal, JStr(NormalizeD(DStr(c)))) then
        [SaidFail(OIdxFin(i as real), "SAID_MISMATCH", OSSome("computed " + ComputedStr(c)))] else [];
      var f2 := if JTruthy(c.sseVal) && !JEq(c.sVal, c.sseVal) then
        [SaidFail(OIdxFin(i as real), "SCHEMA_SAID_SELF_MISMATCH",
          OSSome("credential declares a schema SAID inconsistent with schema_said_expected"))] else [];
      f1 + f2 + SaidLoop(inp, i + 1, n)
}

function SaidRule(inp: Inputs): seq<SaidFail> {
  if CredsMissing(inp) then
    [SaidFail(OIdxFin(-1.0), "CREDENTIALS_MISSING", OSNone)]
  else
    var base := if DepthExceeded(inp) then
      [SaidFail(DepthIdx(inp), "CHAIN_DEPTH_EXCEEDED",
        OSSome("chain has " + IntStr(|CredsList(inp)|) + " credentials, bound is " + DepthText(inp)))] else [];
    base + SaidLoop(inp, 0, BoundedLen(inp))
}

function IsObjLike(v: JVal): bool {
  v.JObj? || v.JArr?
}

function PropN(e: JVal): JVal {
  if e.JObj? then JGet(e, "n") else JMissing
}

function PropS(e: JVal): JVal {
  if e.JObj? then JGet(e, "s") else JMissing
}

function FindEdgeArr(xs: seq<JVal>, target: JVal): OptEdge
  decreases |xs|
{
  if |xs| == 0 then NoEdge
  else if IsObjLike(xs[0]) && JEq(PropN(xs[0]), target) then SomeEdge(xs[0])
  else FindEdgeArr(xs[1..], target)
}

function FindEdgeObj(keys: seq<string>, vals: seq<JVal>, target: JVal): OptEdge
  decreases |keys|
{
  if |keys| == 0 || |vals| == 0 then NoEdge
  else if keys[0] == "d" then FindEdgeObj(keys[1..], vals[1..], target)
  else if IsObjLike(vals[0]) && JEq(PropN(vals[0]), target) then SomeEdge(vals[0])
  else FindEdgeObj(keys[1..], vals[1..], target)
}

function FindEdgeTo(edges: JVal, target: JVal): OptEdge {
  if edges.JObj? then FindEdgeObj(edges.keys, edges.vals, target)
  else if edges.JArr? then FindEdgeArr(edges.xs, target)
  else NoEdge
}

function EdgeVal(edge: OptEdge): JVal {
  if edge.NoEdge? then JMissing else edge.e
}

function ParentIssuee(aVal: JVal): JVal {
  Nullish(JGet(aVal, "i"))
}

function EdgeLoop(inp: Inputs, i: int, n: int): seq<EdgeFail>
  decreases n - i
{
  if i + 1 >= n then []
  else
    var child := CredAt(inp, i);
    var parent := CredAt(inp, i + 1);
    var edge := FindEdgeTo(child.eVal, parent.dVal);
    if edge.NoEdge? then
      [EdgeFail(OIdxFin(i as real), "EDGE_BROKEN",
        OSSome("no edge in credential[" + IntStr(i) + "] references credential[" + IntStr(i + 1) + "].d"))] +
        EdgeLoop(inp, i + 1, n)
    else
      var e := EdgeVal(edge);
      var pi := ParentIssuee(parent.aVal);
      var f1 := if !JEq(child.iVal, pi) then
        [EdgeFail(OIdxFin(i as real), "ISSUER_ISSUEE_MISMATCH",
          OSSome("credential[" + IntStr(i) + "].i (" + JToStr(child.iVal) + ") != credential[" +
            IntStr(i + 1) + "].a.i (" + JToStr(pi) + ")"))] else [];
      var edgeS := PropS(e);
      var f2 := if JTruthy(edgeS) && JTruthy(parent.sVal) && !JEq(edgeS, parent.sVal) then
        [EdgeFail(OIdxFin(i as real), "SCHEMA_SAID_MISMATCH",
          OSSome("edge declares schema " + JToStr(edgeS) + ", credential[" + IntStr(i + 1) +
            "].s is " + JToStr(parent.sVal)))] else [];
      f1 + f2 + EdgeLoop(inp, i + 1, n)
}

function RootCred(inp: Inputs): Cred {
  var bl := BoundedLen(inp);
  if bl > 0 then CredAt(inp, bl - 1) else EmptyCred()
}

function ExpectedRoot(inp: Inputs): JVal {
  Nullish(inp.expectedRoot)
}

function RootMatchedRule(inp: Inputs): bool {
  if CredsMissing(inp) then false
  else
    var er := ExpectedRoot(inp);
    if er.JNull? then false else JEq(RootCred(inp).iVal, er)
}

function EdgeRule(inp: Inputs): seq<EdgeFail> {
  if CredsMissing(inp) then []
  else
    var bl := BoundedLen(inp);
    var loop := EdgeLoop(inp, 0, bl);
    var er := ExpectedRoot(inp);
    var rootFail := if er.JNull? then []
      else if RootMatchedRule(inp) then []
      else [EdgeFail(OIdxFin((bl - 1) as real), "ROOT_AID_MISMATCH",
        OSSome("root credential issuer " + JToStr(RootCred(inp).iVal) +
          " != expected_root_aid " + JToStr(er)))];
    loop + rootFail
}

function RevLoop(inp: Inputs, i: int, n: int): seq<RevRec>
  decreases n - i
{
  if i >= n then []
  else
    var c := CredAt(inp, i);
    var here := if DValid(c) && !c.revVal.JMissing? then [RevRec(i, c.revVal)] else [];
    here + RevLoop(inp, i + 1, n)
}

function RevRule(inp: Inputs): seq<RevRec> {
  if CredsMissing(inp) then [] else RevLoop(inp, 0, BoundedLen(inp))
}

function ValidRule(inp: Inputs): bool {
  if CredsMissing(inp) then false
  else
    |SaidRule(inp)| == 0 && |EdgeRule(inp)| == 0 &&
      (ExpectedRoot(inp).JNull? || RootMatchedRule(inp))
}

method TwinCompute(inp: Inputs) returns (o: Result)
  ensures o.isMissing == CredsMissing(inp)
  ensures o.valid == ValidRule(inp)
  ensures o.chainDepth == BoundedLen(inp)
  ensures o.rootAidMatched == RootMatchedRule(inp)
  ensures |o.saidFailures| == |SaidRule(inp)|
  ensures forall k :: 0 <= k < |o.saidFailures| && k < |SaidRule(inp)| ==> o.saidFailures[k].idx == SaidRule(inp)[k].idx
  ensures forall k :: 0 <= k < |o.saidFailures| && k < |SaidRule(inp)| ==> o.saidFailures[k].code == SaidRule(inp)[k].code
  ensures forall k :: 0 <= k < |o.saidFailures| && k < |SaidRule(inp)| ==> o.saidFailures[k].detail == SaidRule(inp)[k].detail
  ensures |o.edgeFailures| == |EdgeRule(inp)|
  ensures forall k :: 0 <= k < |o.edgeFailures| && k < |EdgeRule(inp)| ==> o.edgeFailures[k].idx == EdgeRule(inp)[k].idx
  ensures forall k :: 0 <= k < |o.edgeFailures| && k < |EdgeRule(inp)| ==> o.edgeFailures[k].code == EdgeRule(inp)[k].code
  ensures forall k :: 0 <= k < |o.edgeFailures| && k < |EdgeRule(inp)| ==> o.edgeFailures[k].detail == EdgeRule(inp)[k].detail
  ensures |o.revocations| == |RevRule(inp)|
  ensures forall k :: 0 <= k < |o.revocations| && k < |RevRule(inp)| ==> o.revocations[k].idx == RevRule(inp)[k].idx
  ensures forall k :: 0 <= k < |o.revocations| && k < |RevRule(inp)| ==> o.revocations[k].status == RevRule(inp)[k].status
{
  o := Result(
    CredsMissing(inp),
    ValidRule(inp),
    BoundedLen(inp),
    RootMatchedRule(inp),
    SaidRule(inp),
    EdgeRule(inp),
    RevRule(inp)
  );
}

method TwinComputeFull(inp: Inputs) returns (o: Result) {
  o := TwinCompute(inp);
}

method AssertSpec(inp: Inputs) {
  hide *;
  var o := TwinCompute(inp);
  assert o.isMissing == CredsMissing(inp);
  assert o.valid == ValidRule(inp);
  assert o.chainDepth == BoundedLen(inp);
  assert o.rootAidMatched == RootMatchedRule(inp);
  assert |o.saidFailures| == |SaidRule(inp)|;
  assert forall k :: 0 <= k < |o.saidFailures| && k < |SaidRule(inp)| ==> o.saidFailures[k].idx == SaidRule(inp)[k].idx;
  assert forall k :: 0 <= k < |o.saidFailures| && k < |SaidRule(inp)| ==> o.saidFailures[k].code == SaidRule(inp)[k].code;
  assert forall k :: 0 <= k < |o.saidFailures| && k < |SaidRule(inp)| ==> o.saidFailures[k].detail == SaidRule(inp)[k].detail;
  assert |o.edgeFailures| == |EdgeRule(inp)|;
  assert forall k :: 0 <= k < |o.edgeFailures| && k < |EdgeRule(inp)| ==> o.edgeFailures[k].idx == EdgeRule(inp)[k].idx;
  assert forall k :: 0 <= k < |o.edgeFailures| && k < |EdgeRule(inp)| ==> o.edgeFailures[k].code == EdgeRule(inp)[k].code;
  assert forall k :: 0 <= k < |o.edgeFailures| && k < |EdgeRule(inp)| ==> o.edgeFailures[k].detail == EdgeRule(inp)[k].detail;
  assert |o.revocations| == |RevRule(inp)|;
  assert forall k :: 0 <= k < |o.revocations| && k < |RevRule(inp)| ==> o.revocations[k].idx == RevRule(inp)[k].idx;
  assert forall k :: 0 <= k < |o.revocations| && k < |RevRule(inp)| ==> o.revocations[k].status == RevRule(inp)[k].status;
}

function GoodCred(d: string, s: string, i: string, e: JVal, a: JVal): Cred {
  Cred(JStr(d), JStr(s), JMissing, JMissing, e, JStr(i), a, JStr(d))
}

function ExDepthBoundHit(): Inputs {
  var c2 := GoodCred("aaaa", "sc", "Eextra", JMissing, JMissing);
  var c1 := GoodCred("bbbb", "sc", "Eroot", JMissing,
    JObj(["i"], [JStr("Echild0")]));
  var c0 := GoodCred("cccc", "sc", "Echild0",
    JObj(["edge1"], [JObj(["n", "s"], [JStr("bbbb"), JStr("sc")])]), JMissing);
  Inputs(SomeCreds([c0, c1, c2]), JStr("EAroot"), JNum(2.0, "2"))
}

function ExRevoked(): Inputs {
  var c := Cred(JStr("dddd"), JStr("sc"), JMissing, JStr("revoked"),
    JMissing, JStr("Eroot"), JMissing, JStr("dddd"));
  Inputs(SomeCreds([c]), JMissing, JMissing)
}

function ExMissing(): Inputs {
  Inputs(SomeCreds([]), JStr("EAroot"), JNum(1.0, "1"))
}

lemma ExampleChainDepthBoundHit()
  ensures BoundedLen(ExDepthBoundHit()) == 2
  ensures |SaidRule(ExDepthBoundHit())| == 1
  ensures SaidRule(ExDepthBoundHit())[0].idx == OIdxFin(2.0)
  ensures SaidRule(ExDepthBoundHit())[0].code == "CHAIN_DEPTH_EXCEEDED"
  ensures SaidRule(ExDepthBoundHit())[0].detail ==
    OSSome("chain has 3 credentials, bound is 2")
  ensures |EdgeRule(ExDepthBoundHit())| == 1
  ensures EdgeRule(ExDepthBoundHit())[0].idx == OIdxFin(1.0)
  ensures EdgeRule(ExDepthBoundHit())[0].code == "ROOT_AID_MISMATCH"
  ensures EdgeRule(ExDepthBoundHit())[0].detail ==
    OSSome("root credential issuer Eroot != expected_root_aid EAroot")
  ensures !RootMatchedRule(ExDepthBoundHit())
  ensures !ValidRule(ExDepthBoundHit())
{
  var inp := ExDepthBoundHit();
  assert DepthOf(inp) == DFin(2.0);
  assert FloorBelow(2.0, 3) == 2;
  assert BoundedLen(inp) == 2;
  assert DepthExceeded(inp);
  assert NormalizeD("cccc") == "cccc";
  assert NormalizeD("bbbb") == "bbbb";
  assert CredAt(inp, 0).computedVal == JStr("cccc");
  assert CredAt(inp, 1).computedVal == JStr("bbbb");
  assert !DValid(EmptyCred());
  assert |SaidRule(inp)| == 1;
  assert RootCred(inp).iVal == JStr("Eroot");
  assert EdgeLoop(inp, 0, 2) == [];
  assert |EdgeRule(inp)| == 1;
}

lemma ExampleRevoked()
  ensures |RevRule(ExRevoked())| == 1
  ensures RevRule(ExRevoked())[0].idx == 0
  ensures RevRule(ExRevoked())[0].status == JStr("revoked")
  ensures ValidRule(ExRevoked())
  ensures !RootMatchedRule(ExRevoked())
  ensures BoundedLen(ExRevoked()) == 1
{
  var inp := ExRevoked();
  assert DepthOf(inp) == DFin(10.0);
  assert BoundedLen(inp) == 1;
  assert NormalizeD("dddd") == "dddd";
  assert DValid(CredAt(inp, 0));
  assert |SaidRule(inp)| == 0;
  assert |EdgeRule(inp)| == 0;
  assert |RevRule(inp)| == 1;
  assert ValidRule(inp);
}

lemma ExampleMissingCredentials()
  ensures CredsMissing(ExMissing())
  ensures BoundedLen(ExMissing()) == 0
  ensures !RootMatchedRule(ExMissing())
  ensures |SaidRule(ExMissing())| == 1
  ensures SaidRule(ExMissing())[0].idx == OIdxFin(-1.0)
  ensures SaidRule(ExMissing())[0].code == "CREDENTIALS_MISSING"
  ensures SaidRule(ExMissing())[0].detail == OSNone
  ensures |EdgeRule(ExMissing())| == 0
  ensures |RevRule(ExMissing())| == 0
  ensures !ValidRule(ExMissing())
{
  var inp := ExMissing();
  assert CredsMissing(inp);
  assert |RevRule(inp)| == 0;
}
