// art-628 declarative decision-tree evaluator: model of compute().output_payload.
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: seq<int>) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype Err = NoErr | Err(code: seq<int>, msg: seq<int>)
datatype Frame = Frame(id: J, depth: nat, path: seq<J>)
datatype Walk = WLeaf(path: seq<J>, id: J, node: J) | WErr(path: seq<J>, code: seq<int>, msg: seq<int>)
datatype ORes = OB(b: bool) | OE(code: seq<int>, msg: seq<int>)
datatype Res = Res(verdict: J, code: J, message: J, matched: J, citation: J, path: seq<J>, weight: J, treeId: Opt, treeVersion: Opt, digest: J, maxDepth: int, maxNodes: int, maxBytes: int, ops: seq<seq<int>>, scope: seq<int>)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// ---------- text helpers shared by model and clauses (pinned by the witness lemmas) ----------
function JText(v: J): seq<int> {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => JoinText(a)
  case JObj(_) => U("[object Object]")
}
function JoinText(a: seq<J>): seq<int> {
  if |a| == 0 then [] else (if a[0] == JNull then [] else JText(a[0])) + (if |a| == 1 then [] else [44] + JoinText(a[1..]))
}
function JStrOf(o: Opt): seq<int> { if o.None? then U("undefined") else JText(o.v) }
function HexD(d: int): int { if d < 10 then 48 + d else 87 + d }
function Hex4(c: int): seq<int> { [HexD((c / 4096) % 16), HexD((c / 256) % 16), HexD((c / 16) % 16), HexD(c % 16)] }
predicate IsHi(c: int) { 55296 <= c <= 56319 }
predicate IsLo(c: int) { 56320 <= c <= 57343 }
function EscAt(s: seq<int>, i: int): seq<int> requires 0 <= i < |s| {
  var c := s[i];
  if c == 34 then [92, 34] else if c == 92 then [92, 92] else if c == 8 then [92, 98] else if c == 12 then [92, 102]
  else if c == 10 then [92, 110] else if c == 13 then [92, 114] else if c == 9 then [92, 116]
  else if c < 32 then [92, 117] + Hex4(c)
  else if IsHi(c) && !(i + 1 < |s| && IsLo(s[i + 1])) then [92, 117] + Hex4(c)
  else if IsLo(c) && !(i > 0 && IsHi(s[i - 1])) then [92, 117] + Hex4(c)
  else [c]
}
function EscR(s: seq<int>, lo: nat, hi: nat): seq<int> requires lo <= hi <= |s| decreases hi - lo {
  if hi == lo then [] else if hi - lo == 1 then EscAt(s, lo) else EscR(s, lo, (lo + hi) / 2) + EscR(s, (lo + hi) / 2, hi)
}
function Quote(s: seq<int>): seq<int> { [34] + EscR(s, 0, |s|) + [34] }
function Str(v: J): seq<int> {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => Quote(s)
  case JArr(a) => [91] + StrList(a) + [93]
  case JObj(o) => [123] + StrMembers(o, v) + [125]
}
function StrList(a: seq<J>): seq<int> { if |a| == 0 then [] else Str(a[0]) + (if |a| == 1 then [] else [44] + StrList(a[1..])) }
function StrMembers(o: seq<(seq<int>, J)>, ghost up: J): seq<int> requires up.JObj? && forall i :: 0 <= i < |o| ==> o[i] in up.o decreases up, |o| {
  if |o| == 0 then [] else var p := o[0]; assert p.1 < p; Quote(p.0) + [58] + Str(p.1) + (if |o| == 1 then [] else [44] + StrMembers(o[1..], up))
}
// UTF-8 bytes of one code unit; a surrogate pair gives its four bytes at the high half.
function U8(s: seq<int>, i: nat): seq<int> requires i < |s| {
  var c := s[i];
  if c < 128 then [c]
  else if c < 2048 then [192 + c / 64, 128 + c % 64]
  else if IsHi(c) && i + 1 < |s| && IsLo(s[i + 1]) then
    var cp := 65536 + (c - 55296) * 1024 + (s[i + 1] - 56320);
    [240 + cp / 262144, 128 + (cp / 4096) % 64, 128 + (cp / 64) % 64, 128 + cp % 64]
  else if IsLo(c) && i > 0 && IsHi(s[i - 1]) then []
  else [224 + c / 4096, 128 + (c / 64) % 64, 128 + c % 64]
}
function Utf8R(s: seq<int>, lo: nat, hi: nat): seq<int> requires lo <= hi <= |s| decreases hi - lo {
  if hi == lo then [] else if hi - lo == 1 then U8(s, lo) else Utf8R(s, lo, (lo + hi) / 2) + Utf8R(s, (lo + hi) / 2, hi)
}
function Utf8(s: seq<int>): seq<int> { Utf8R(s, 0, |s|) }
function HexBytes(b: seq<int>): seq<int> { if |b| == 0 then [] else [HexD((b[0] % 256) / 16), HexD(b[0] % 16)] + HexBytes(b[1..]) }
function NatText(n: nat): seq<int> { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
predicate AllDig(k: seq<int>) { |k| == 0 || (48 <= k[0] <= 57 && AllDig(k[1..])) }
function DigAcc(k: seq<int>, acc: int): int { if |k| == 0 then acc else DigAcc(k[1..], acc * 10 + k[0] - 48) }
function DigVal(k: seq<int>): int { DigAcc(k, 0) }
predicate IsIdx(k: seq<int>) { |k| > 0 && AllDig(k) && (k[0] != 48 || |k| == 1) && DigVal(k) <= 4294967294 }
predicate Lex(a: seq<int>, b: seq<int>) { if |a| == 0 then |b| > 0 else if |b| == 0 then false else if a[0] != b[0] then a[0] < b[0] else Lex(a[1..], b[1..]) }
predicate KeyBefore(a: seq<int>, b: seq<int>) { if IsIdx(a) && IsIdx(b) then DigVal(a) < DigVal(b) else if IsIdx(a) || IsIdx(b) then IsIdx(a) else Lex(a, b) }
function InsE(x: (seq<int>, J), l: seq<(seq<int>, J)>): seq<(seq<int>, J)> { if |l| == 0 || KeyBefore(x.0, l[0].0) then [x] + l else [l[0]] + InsE(x, l[1..]) }
function Canon(v: J): J {
  match v
  case JArr(a) => JArr(CanonList(a))
  case JObj(o) => JObj(CanonMembers(o, v))
  case _ => v
}
function CanonList(a: seq<J>): seq<J> { if |a| == 0 then [] else [Canon(a[0])] + CanonList(a[1..]) }
function CanonMembers(o: seq<(seq<int>, J)>, ghost up: J): seq<(seq<int>, J)> requires up.JObj? && forall i :: 0 <= i < |o| ==> o[i] in up.o decreases up, |o| {
  if |o| == 0 then [] else var p := o[0]; assert p.1 < p; InsE((p.0, Canon(p.1)), CanonMembers(o[1..], up))
}
function InsS(x: seq<int>, l: seq<seq<int>>): seq<seq<int>> { if |l| == 0 || Lex(x, l[0]) then [x] + l else [l[0]] + InsS(x, l[1..]) }
function SortKeys(o: seq<(seq<int>, J)>): seq<seq<int>> { if |o| == 0 then [] else InsS(o[0].0, SortKeys(o[1..])) }
function JoinComma(l: seq<seq<int>>): seq<int> { if |l| == 0 then [] else l[0] + (if |l| == 1 then [] else [44] + JoinComma(l[1..])) }
predicate Prim(v: J) { !v.JArr? && !v.JObj? }
predicate SVZ(a: J, b: J) { Prim(a) && Prim(b) && (if a.JNum? && b.JNum? then a.r == b.r else a == b) }
predicate Has(l: seq<J>, x: J) { exists i :: 0 <= i < |l| && SVZ(l[i], x) }
const OPS: seq<seq<int>> := [U("eq"), U("in"), U("lt"), U("lte"), U("gt"), U("gte"), U("between"), U("all_of"), U("any_of"), U("none_of")]
const SCOPE: seq<int> := U("This kernel is a generic decision-tree interpreter. It carries no embedded classification rules of its own -- every call must supply its own {tree, facts} in policy_parameters. Any citation, verdict, or bound reported below comes entirely from the caller-supplied tree, never from anything hardcoded in this kernel.")
const UNCITED_TAIL: seq<int> := U("\" carries no valid citation {clause, source, source_digest, snapshot_location} ") + [8212] + U(" REJECTED BY THE LOADER (internal criteria are cited, not leaves only)")

// ---------- witness lemmas for the shared text helpers ----------
lemma WitnessText1() ensures JText(JArr([JNull, JNum(1.0, [49]), JArr([JStr([97]), JBool(true)]), JObj([])])) == [44, 49, 44, 97, 44, 116, 114, 117, 101, 44, 91, 111, 98, 106, 101, 99, 116, 32, 79, 98, 106, 101, 99, 116, 93] {}
lemma WitnessText2() ensures JStrOf(None) == [117, 110, 100, 101, 102, 105, 110, 101, 100] && JText(JBool(false)) == [102, 97, 108, 115, 101] && JText(JNull) == [110, 117, 108, 108] {}
lemma WitnessEsc1() ensures Quote([34, 92]) == [34, 92, 34, 92, 92, 34] {}
lemma WitnessEsc1b() ensures Quote([10, 1]) == [34, 92, 110, 92, 117, 48, 48, 48, 49, 34] {}
lemma WitnessEsc2() ensures Quote([8, 12]) == [34, 92, 98, 92, 102, 34] && Quote([13, 9]) == [34, 92, 114, 92, 116, 34] {}
lemma WitnessEsc2b() ensures Quote([31]) == [34, 92, 117, 48, 48, 49, 102, 34] && Quote([32]) == [34, 32, 34] {}
lemma WitnessEsc3() ensures Quote([55296, 56320]) == [34, 55296, 56320, 34] && Quote([56320]) == [34, 92, 117, 100, 99, 48, 48, 34] {}
lemma WitnessEsc3b() ensures Quote([56319, 57343]) == [34, 56319, 57343, 34] && Quote([57344]) == [34, 57344, 34] {}
lemma WitnessEsc4() ensures Quote([55296, 65]) == [34, 92, 117, 100, 56, 48, 48, 65, 34] && Quote([55296]) == [34, 92, 117, 100, 56, 48, 48, 34] {}
lemma WitnessJson1() ensures Str(JObj([([97], JArr([JNull, JBool(false), JNum(2.0, [50]), JStr([98])]))])) == [123, 34, 97, 34, 58, 91, 110, 117, 108, 108, 44, 102, 97, 108, 115, 101, 44, 50, 44, 34, 98, 34, 93, 125] {}
lemma WitnessJson2() ensures Str(JObj([])) == [123, 125] && Str(JArr([JBool(true), JObj([([98], JNull), ([99], JArr([]))])])) == [91, 116, 114, 117, 101, 44, 123, 34, 98, 34, 58, 110, 117, 108, 108, 44, 34, 99, 34, 58, 91, 93, 125, 93] {}
lemma WitnessUtf8a() ensures Utf8([65, 127]) == [65, 127] && Utf8([233]) == [195, 169] && Utf8([2047]) == [223, 191] && Utf8([128]) == [194, 128] {}
lemma WitnessUtf8b() ensures Utf8([2048]) == [224, 160, 128] && Utf8([8212]) == [226, 128, 148] && Utf8([55357, 56832]) == [240, 159, 152, 128] && Utf8([56320]) == [237, 176, 128] {}
lemma WitnessHex() ensures HexBytes([0, 255, 171, 16, 261]) == [48, 48, 102, 102, 97, 98, 49, 48, 48, 53] && NatText(65537) == [54, 53, 53, 51, 55] && NatText(0) == [48] {}
lemma WitnessIdx1() ensures IsIdx([52, 50, 57, 52, 57, 54, 55, 50, 57, 52]) { assert AllDig([52]); assert AllDig([57, 52]); assert AllDig([50, 57, 52]); assert AllDig([55, 50, 57, 52]); assert AllDig([54, 55, 50, 57, 52]); assert AllDig([57, 54, 55, 50, 57, 52]); assert AllDig([52, 57, 54, 55, 50, 57, 52]); assert AllDig([57, 52, 57, 54, 55, 50, 57, 52]); assert AllDig([50, 57, 52, 57, 54, 55, 50, 57, 52]); assert AllDig([52, 50, 57, 52, 57, 54, 55, 50, 57, 52]); assert DigAcc([52], 429496729) == 4294967294; assert DigAcc([57, 52], 42949672) == 4294967294; assert DigAcc([50, 57, 52], 4294967) == 4294967294; assert DigAcc([55, 50, 57, 52], 429496) == 4294967294; assert DigAcc([54, 55, 50, 57, 52], 42949) == 4294967294; assert DigAcc([57, 54, 55, 50, 57, 52], 4294) == 4294967294; assert DigAcc([52, 57, 54, 55, 50, 57, 52], 429) == 4294967294; assert DigAcc([57, 52, 57, 54, 55, 50, 57, 52], 42) == 4294967294; assert DigAcc([50, 57, 52, 57, 54, 55, 50, 57, 52], 4) == 4294967294; assert DigAcc([52, 50, 57, 52, 57, 54, 55, 50, 57, 52], 0) == 4294967294; }
lemma WitnessIdx2() ensures !IsIdx([52, 50, 57, 52, 57, 54, 55, 50, 57, 53]) { assert AllDig([53]); assert AllDig([57, 53]); assert AllDig([50, 57, 53]); assert AllDig([55, 50, 57, 53]); assert AllDig([54, 55, 50, 57, 53]); assert AllDig([57, 54, 55, 50, 57, 53]); assert AllDig([52, 57, 54, 55, 50, 57, 53]); assert AllDig([57, 52, 57, 54, 55, 50, 57, 53]); assert AllDig([50, 57, 52, 57, 54, 55, 50, 57, 53]); assert AllDig([52, 50, 57, 52, 57, 54, 55, 50, 57, 53]); assert DigAcc([53], 429496729) == 4294967295; assert DigAcc([57, 53], 42949672) == 4294967295; assert DigAcc([50, 57, 53], 4294967) == 4294967295; assert DigAcc([55, 50, 57, 53], 429496) == 4294967295; assert DigAcc([54, 55, 50, 57, 53], 42949) == 4294967295; assert DigAcc([57, 54, 55, 50, 57, 53], 4294) == 4294967295; assert DigAcc([52, 57, 54, 55, 50, 57, 53], 429) == 4294967295; assert DigAcc([57, 52, 57, 54, 55, 50, 57, 53], 42) == 4294967295; assert DigAcc([50, 57, 52, 57, 54, 55, 50, 57, 53], 4) == 4294967295; assert DigAcc([52, 50, 57, 52, 57, 54, 55, 50, 57, 53], 0) == 4294967295; }
lemma WitnessIdx3() ensures !IsIdx([48, 49]) && IsIdx([48]) && !IsIdx([49, 97]) && !IsIdx([]) && IsIdx([49, 48]) && !IsIdx([47]) && !IsIdx([58]) {}
lemma WitnessKey() ensures KeyBefore([57], [49, 48]) && KeyBefore([49, 48], [48, 49]) && !KeyBefore([97], [55]) && KeyBefore([48, 49], [97]) && !KeyBefore([98], [97]) {}
lemma WitnessLex() ensures Lex([102, 97, 108, 115], [102, 97, 108, 115, 101]) && !Lex([102, 97, 108, 115, 101], [102, 97, 108, 115]) && !Lex([97, 98], [97, 98]) && Lex([97, 98], [98]) {}
lemma WitnessCanon1() ensures Canon(JObj([([98], JNull), ([49, 48], JNull), ([97], JNull), ([57], JNull)])) == JObj([([57], JNull), ([49, 48], JNull), ([97], JNull), ([98], JNull)]) {}
lemma WitnessCanon2() ensures Canon(JArr([JObj([([121], JNull), ([120], JBool(true))])])) == JArr([JObj([([120], JBool(true)), ([121], JNull)])]) {
  assert Canon(JObj([([121], JNull), ([120], JBool(true))])) == JObj([([120], JBool(true)), ([121], JNull)]);
  assert CanonList([JObj([([121], JNull), ([120], JBool(true))])]) == [JObj([([120], JBool(true)), ([121], JNull)])];
}
lemma WitnessSort() ensures SortKeys([([116, 114, 117, 101], JNull), ([102, 97, 108, 115, 101], JNull), ([120], JNull)]) == [[102, 97, 108, 115, 101], [116, 114, 117, 101], [120]] && JoinComma([[97], [98, 99]]) == [97, 44, 98, 99] {}
lemma WitnessHas() ensures Has([JNum(0.0, [48]), JStr([97])], JNum(0.0, [48])) && !Has([JArr([])], JArr([])) && SVZ(JNull, JNull) && !SVZ(JNum(1.0, [49]), JStr([49])) && SVZ(JNum(1.0, [49]), JNum(1.0, [49, 46, 48])) { assert [JNum(0.0, [48]), JStr([97])][0] == JNum(0.0, [48]); }

// ---------- the model ----------
function MGet(v: J, k: seq<int>): Opt { if v.JObj? then MFind(v.o, k, 0) else None }
function MFind(o: seq<(seq<int>, J)>, k: seq<int>, i: nat): Opt decreases |o| - i { if i >= |o| then None else if o[i].0 == k then Some(o[i].1) else MFind(o, k, i + 1) }
function MP(o: Opt, k: seq<int>): Opt { if o.Some? then MGet(o.v, k) else None }
predicate MNonEmptyStr(o: Opt) { o.Some? && o.v.JStr? && |o.v.s| > 0 }
predicate MCited(c: Opt) { c.Some? && c.v.JObj? && MNonEmptyStr(MGet(c.v, U("clause"))) && MNonEmptyStr(MGet(c.v, U("source"))) && MNonEmptyStr(MGet(c.v, U("source_digest"))) && MNonEmptyStr(MGet(c.v, U("snapshot_location"))) }
predicate MHasKey(nodes: seq<(seq<int>, J)>, k: seq<int>) { MFind(nodes, k, 0).Some? }
function MNode(id: seq<int>, node: J, nodes: seq<(seq<int>, J)>): Err {
  var q := [34] + id;
  if !node.JObj? && !node.JArr? then Err(U("TREE_INVALID_NODE"), U("node ") + q + U("\" is not an object"))
  else if !MCited(MGet(node, U("citation"))) then Err(U("TREE_UNCITED_NODE"), U("node ") + q + UNCITED_TAIL)
  else if MGet(node, U("kind")) == Some(JStr(U("leaf"))) then
    (if MNonEmptyStr(MGet(node, U("verdict"))) then NoErr else Err(U("TREE_INVALID_LEAF"), U("leaf ") + q + U("\" missing a non-empty string verdict")))
  else if MGet(node, U("kind")) == Some(JStr(U("criterion"))) then
    var op := MGet(node, U("operator"));
    var br := MGet(node, U("branches"));
    if !(op.Some? && op.v.JStr? && op.v.s in OPS) then Err(U("TREE_INVALID_OPERATOR"), U("node ") + q + U("\" operator \"") + JStrOf(op) + U("\" is not in the closed operator set"))
    else if !MNonEmptyStr(MGet(node, U("field"))) then Err(U("TREE_INVALID_NODE"), U("node ") + q + U("\" missing a non-empty string field"))
    else if !(br.Some? && br.v.JObj?) then Err(U("TREE_INVALID_BRANCHES"), U("node ") + q + U("\" missing branches"))
    else if SortKeys(br.v.o) != [U("false"), U("true")] then Err(U("TREE_INVALID_BRANCHES"), U("node ") + q + U("\" branches must be exactly {true, false}, got {") + JoinComma(SortKeys(br.v.o)) + U("}"))
    else if !MHasKey(nodes, JStrOf(MGet(br.v, U("true")))) || !MHasKey(nodes, JStrOf(MGet(br.v, U("false")))) then Err(U("TREE_INVALID_BRANCHES"), U("node ") + q + U("\" branch target not found in tree.nodes"))
    else NoErr
  else Err(U("TREE_INVALID_NODE"), U("node ") + q + U("\" has unknown kind \"") + JStrOf(MGet(node, U("kind"))) + U("\" (must be \"criterion\" or \"leaf\")"))
}
function MNodesLoop(nodes: seq<(seq<int>, J)>, i: nat): Err decreases |nodes| - i {
  if i >= |nodes| then NoErr else var e := MNode(nodes[i].0, nodes[i].1, nodes); if e.Err? then e else MNodesLoop(nodes, i + 1)
}
function MTarget(nodes: seq<(seq<int>, J)>, id: J, key: seq<int>): J { Val(MP(MP(MFind(nodes, JText(id), 0), U("branches")), key)) }
predicate MIsCrit(nodes: seq<(seq<int>, J)>, id: J) { var n := MFind(nodes, JText(id), 0); n.Some? && MGet(n.v, U("kind")) == Some(JStr(U("criterion"))) }
function MCycleMsg(f: Frame, key: seq<int>, next: J): seq<int> { U("cycle detected: \"") + JText(f.id) + U("\" --") + key + U("--> \"") + JText(next) + U("\" revisits an ancestor on this path") }
function MDfs(nodes: seq<(seq<int>, J)>, stack: seq<Frame>, steps: nat): Err requires steps <= 1024 decreases 1024 - steps {
  if |stack| == 0 then NoErr
  else if steps + 1 > 1024 then Err(U("TREE_CYCLE_DETECTED"), U("traversal step cap exceeded during acyclicity check"))
  else
    var f := stack[|stack| - 1];
    var rest := stack[..|stack| - 1];
    if f.depth > 12 then Err(U("TREE_MAX_DEPTH_EXCEEDED"), U("depth ") + NatText(f.depth) + U(" at node \"") + JText(f.id) + U("\" exceeds max_depth=12"))
    else if !MIsCrit(nodes, f.id) then MDfs(nodes, rest, steps + 1)
    else
      var t := MTarget(nodes, f.id, U("true"));
      var e := MTarget(nodes, f.id, U("false"));
      if Has(f.path, t) then Err(U("TREE_CYCLE_DETECTED"), MCycleMsg(f, U("true"), t))
      else if Has(f.path, e) then Err(U("TREE_CYCLE_DETECTED"), MCycleMsg(f, U("false"), e))
      else MDfs(nodes, rest + [Frame(t, f.depth + 1, f.path + [t]), Frame(e, f.depth + 1, f.path + [e])], steps + 1)
}
function MValidate(tree: Opt): Err {
  if !(tree.Some? && (tree.v.JObj? || tree.v.JArr?)) then Err(U("TREE_MISSING"), U("policy_parameters.tree is missing or not an object"))
  else
    var nodes := MGet(tree.v, U("nodes"));
    var root := MGet(tree.v, U("root"));
    if !(nodes.Some? && nodes.v.JObj?) then Err(U("TREE_MISSING_NODES"), U("tree.nodes is missing or not an object"))
    else if |nodes.v.o| == 0 then Err(U("TREE_MISSING_NODES"), U("tree.nodes is empty"))
    else if |nodes.v.o| > 256 then Err(U("TREE_MAX_NODES_EXCEEDED"), U("tree has ") + NatText(|nodes.v.o|) + U(" nodes, exceeds max_nodes=256"))
    else var bl := |Utf8(Str(tree.v))|;
    if bl > 65536 then Err(U("TREE_MAX_BYTES_EXCEEDED"), U("tree is ") + NatText(bl) + U(" bytes, exceeds max_tree_bytes=65536"))
    else if !(root.Some? && root.v.JStr? && MHasKey(nodes.v.o, root.v.s)) then Err(U("TREE_ROOT_NOT_FOUND"), U("tree.root \"") + JStrOf(root) + U("\" is not a key of tree.nodes"))
    else
      var e := MNodesLoop(nodes.v.o, 0);
      if e.Err? then e else MDfs(nodes.v.o, [Frame(root.v, 1, [root.v])], 0)
}
function MTypeErr(op: seq<int>, what: seq<int>): ORes { OE(U("FACT_TYPE_MISMATCH"), U("operator \"") + op + U("\" requires ") + what) }
function MAny(fv: seq<J>, ops: seq<J>, i: nat): bool decreases |ops| - i { if i >= |ops| then false else Has(fv, ops[i]) || MAny(fv, ops, i + 1) }
function MAll(fv: seq<J>, ops: seq<J>, i: nat): bool decreases |ops| - i { if i >= |ops| then true else Has(fv, ops[i]) && MAll(fv, ops, i + 1) }
function MOp(op: seq<int>, fv: J, od: Opt): ORes {
  var numOk := fv.JNum? && od.Some? && od.v.JNum?;
  if op == U("eq") then OB(od.Some? && SVZ(fv, od.v))
  else if op == U("in") then (if od.Some? && od.v.JArr? then OB(Has(od.v.a, fv)) else MTypeErr(op, U("an array operand")))
  else if op == U("lt") || op == U("lte") || op == U("gt") || op == U("gte") then
    (if !numOk then MTypeErr(op, U("a numeric field value and numeric operand"))
     else OB(if op == U("lt") then fv.r < od.v.r else if op == U("lte") then fv.r <= od.v.r else if op == U("gt") then fv.r > od.v.r else fv.r >= od.v.r))
  else if op == U("between") then
    (if !(od.Some? && od.v.JArr? && |od.v.a| == 2 && od.v.a[0].JNum? && od.v.a[1].JNum?) then MTypeErr(op, U("operand [lo, hi] of two numbers"))
     else if !fv.JNum? then MTypeErr(op, U("a numeric field value"))
     else OB(od.v.a[0].r <= fv.r && fv.r <= od.v.a[1].r))
  else if op == U("all_of") || op == U("any_of") || op == U("none_of") then
    (if !(fv.JArr? && od.Some? && od.v.JArr?) then MTypeErr(op, U("an array field value and array operand"))
     else if op == U("all_of") then OB(MAll(fv.a, od.v.a, 0)) else if op == U("any_of") then OB(MAny(fv.a, od.v.a, 0)) else OB(!MAny(fv.a, od.v.a, 0)))
  else OE(U("TREE_INVALID_OPERATOR"), U("unknown operator \"") + op + U("\" (should have been rejected at load)"))
}
function MWalk(nodes: seq<(seq<int>, J)>, facts: J, cur: J, path: seq<J>, steps: nat): Walk requires steps <= 257 decreases 257 - steps {
  if steps + 1 > 257 then WErr(path, U("TREE_EVAL_STEP_LIMIT_EXCEEDED"), U("evaluation exceeded 257 steps"))
  else
    var n := MFind(nodes, JText(cur), 0);
    var node := Val(n);
    if MGet(node, U("kind")) == Some(JStr(U("leaf"))) then WLeaf(path, cur, node)
    else
      var field := JText(Val(MGet(node, U("field"))));
      var fv := MGet(facts, field);
      if fv.None? then WErr(path, U("FACT_FIELD_MISSING"), U("facts.") + field + U(" is required by node \"") + JText(cur) + U("\" and was not provided"))
      else
        var r := MOp(JStrOf(MGet(node, U("operator"))), fv.v, MGet(node, U("operand")));
        if r.OE? then WErr(path, r.code, U("at node \"") + JText(cur) + U("\": ") + r.msg)
        else var nx := MTarget(nodes, cur, if r.b then U("true") else U("false")); MWalk(nodes, facts, nx, path + [nx], steps + 1)
}
function MDigest(tree: J, H: seq<int> -> seq<int>): seq<int> { HexBytes(H(Utf8(Str(Canon(MDrop(tree)))))) }
function MDrop(v: J): J { if v.JObj? then JObj(MDropL(v.o)) else v }
function MDropL(o: seq<(seq<int>, J)>): seq<(seq<int>, J)> { if |o| == 0 then [] else (if o[0].0 == U("tree_digest") then [] else [o[0]]) + MDropL(o[1..]) }
function Val(o: Opt): J { if o.Some? then o.v else JNull }
function Members(o: Opt): seq<(seq<int>, J)> { if o.Some? && o.v.JObj? then o.v.o else [] }
function Lower(c: int): int { if 65 <= c <= 90 then c + 32 else c }
function MStrOrNull(t: Opt, k: seq<int>): J { var x := MP(t, k); if x.Some? && x.v.JStr? then x.v else JNull }
function Base(verdict: J, code: J, message: J, matched: J, citation: J, path: seq<J>, weight: J, treeId: Opt, treeVersion: Opt, digest: J): Res {
  Res(verdict, code, message, matched, citation, path, weight, treeId, treeVersion, digest, 12, 256, 65536, OPS, SCOPE)
}
opaque function Compute(pp: Opt, H: seq<int> -> seq<int>): Res {
  var tree := MP(pp, U("tree"));
  var f0 := MP(pp, U("facts"));
  var facts := if f0.Some? && f0.v.JObj? then f0.v else JObj([]);
  var v := MValidate(tree);
  if v.Err? then Base(JNull, JStr(v.code), JStr(v.msg), JNull, JNull, [], JNull, Some(MStrOrNull(tree, U("tree_id"))), Some(MStrOrNull(tree, U("tree_version"))), JNull)
  else
    var dg := MDigest(Val(tree), H);
    var decl := MGet(Val(tree), U("tree_digest"));
    var tid := MGet(Val(tree), U("tree_id"));
    var tver := MGet(Val(tree), U("tree_version"));
    if !(decl.Some? && decl.v.JStr? && seq(|decl.v.s|, i requires 0 <= i < |decl.v.s| => Lower(decl.v.s[i])) == dg) then
      Base(JNull, JStr(U("TREE_DIGEST_MISMATCH")), JStr(U("declared tree_digest \"") + JStrOf(decl) + U("\" does not match recomputed digest \"") + dg + U("\" over the tree's own bytes")), JNull, JNull, [], JNull, tid, tver, JStr(dg))
    else
      var root := Val(MGet(Val(tree), U("root")));
      var w := MWalk(Members(MGet(Val(tree), U("nodes"))), facts, root, [root], 0);
      if w.WErr? then Base(JNull, JStr(w.code), JStr(w.msg), JNull, JNull, w.path, JNull, tid, tver, JStr(dg))
      else
        var wt := MGet(w.node, U("weight"));
        Base(Val(MGet(w.node, U("verdict"))), JNull, JNull, w.id, Val(MGet(w.node, U("citation"))), w.path, Val(wt), tid, tver, JStr(dg))
}

// ---------- specification helpers (a separate copy; the clauses use only these) ----------
function SGet(v: J, k: seq<int>): Opt { if v.JObj? then SFind(v.o, k) else None }
function SFind(o: seq<(seq<int>, J)>, k: seq<int>): Opt { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else SFind(o[1..], k) }
function SP(o: Opt, k: seq<int>): Opt { if o.Some? then SGet(o.v, k) else None }
predicate SNonEmptyStr(o: Opt) { o.Some? && o.v.JStr? && |o.v.s| > 0 }
predicate SCited(c: Opt) { c.Some? && c.v.JObj? && SNonEmptyStr(SGet(c.v, U("clause"))) && SNonEmptyStr(SGet(c.v, U("source"))) && SNonEmptyStr(SGet(c.v, U("source_digest"))) && SNonEmptyStr(SGet(c.v, U("snapshot_location"))) }
predicate SHasKey(nodes: seq<(seq<int>, J)>, k: seq<int>) { SFind(nodes, k).Some? }
function SNode(id: seq<int>, node: J, nodes: seq<(seq<int>, J)>): Err {
  var q := [34] + id;
  if !node.JObj? && !node.JArr? then Err(U("TREE_INVALID_NODE"), U("node ") + q + U("\" is not an object"))
  else if !SCited(SGet(node, U("citation"))) then Err(U("TREE_UNCITED_NODE"), U("node ") + q + UNCITED_TAIL)
  else if SGet(node, U("kind")) == Some(JStr(U("leaf"))) then
    (if SNonEmptyStr(SGet(node, U("verdict"))) then NoErr else Err(U("TREE_INVALID_LEAF"), U("leaf ") + q + U("\" missing a non-empty string verdict")))
  else if SGet(node, U("kind")) == Some(JStr(U("criterion"))) then
    var op := SGet(node, U("operator"));
    var br := SGet(node, U("branches"));
    if !(op.Some? && op.v.JStr? && op.v.s in OPS) then Err(U("TREE_INVALID_OPERATOR"), U("node ") + q + U("\" operator \"") + JStrOf(op) + U("\" is not in the closed operator set"))
    else if !SNonEmptyStr(SGet(node, U("field"))) then Err(U("TREE_INVALID_NODE"), U("node ") + q + U("\" missing a non-empty string field"))
    else if !(br.Some? && br.v.JObj?) then Err(U("TREE_INVALID_BRANCHES"), U("node ") + q + U("\" missing branches"))
    else if SortKeys(br.v.o) != [U("false"), U("true")] then Err(U("TREE_INVALID_BRANCHES"), U("node ") + q + U("\" branches must be exactly {true, false}, got {") + JoinComma(SortKeys(br.v.o)) + U("}"))
    else if !SHasKey(nodes, JStrOf(SGet(br.v, U("true")))) || !SHasKey(nodes, JStrOf(SGet(br.v, U("false")))) then Err(U("TREE_INVALID_BRANCHES"), U("node ") + q + U("\" branch target not found in tree.nodes"))
    else NoErr
  else Err(U("TREE_INVALID_NODE"), U("node ") + q + U("\" has unknown kind \"") + JStrOf(SGet(node, U("kind"))) + U("\" (must be \"criterion\" or \"leaf\")"))
}
function SNodes(l: seq<(seq<int>, J)>, nodes: seq<(seq<int>, J)>): Err {
  if |l| == 0 then NoErr else if SNode(l[0].0, l[0].1, nodes).Err? then SNode(l[0].0, l[0].1, nodes) else SNodes(l[1..], nodes)
}
function STarget(nodes: seq<(seq<int>, J)>, id: J, key: seq<int>): J { Val(SP(SP(SFind(nodes, JText(id)), U("branches")), key)) }
predicate SIsCrit(nodes: seq<(seq<int>, J)>, id: J) { var n := SFind(nodes, JText(id)); n.Some? && SGet(n.v, U("kind")) == Some(JStr(U("criterion"))) }
function SCycleMsg(f: Frame, key: seq<int>, next: J): seq<int> { U("cycle detected: \"") + JText(f.id) + U("\" --") + key + U("--> \"") + JText(next) + U("\" revisits an ancestor on this path") }
function SDfs(nodes: seq<(seq<int>, J)>, stack: seq<Frame>, steps: nat): Err requires steps <= 1024 decreases 1024 - steps {
  if |stack| == 0 then NoErr
  else if steps + 1 > 1024 then Err(U("TREE_CYCLE_DETECTED"), U("traversal step cap exceeded during acyclicity check"))
  else
    var f := stack[|stack| - 1];
    var rest := stack[..|stack| - 1];
    if f.depth > 12 then Err(U("TREE_MAX_DEPTH_EXCEEDED"), U("depth ") + NatText(f.depth) + U(" at node \"") + JText(f.id) + U("\" exceeds max_depth=12"))
    else if !SIsCrit(nodes, f.id) then SDfs(nodes, rest, steps + 1)
    else
      var t := STarget(nodes, f.id, U("true"));
      var e := STarget(nodes, f.id, U("false"));
      if Has(f.path, t) then Err(U("TREE_CYCLE_DETECTED"), SCycleMsg(f, U("true"), t))
      else if Has(f.path, e) then Err(U("TREE_CYCLE_DETECTED"), SCycleMsg(f, U("false"), e))
      else SDfs(nodes, rest + [Frame(t, f.depth + 1, f.path + [t]), Frame(e, f.depth + 1, f.path + [e])], steps + 1)
}
function SValidate(tree: Opt): Err {
  if !(tree.Some? && (tree.v.JObj? || tree.v.JArr?)) then Err(U("TREE_MISSING"), U("policy_parameters.tree is missing or not an object"))
  else
    var nodes := SGet(tree.v, U("nodes"));
    var root := SGet(tree.v, U("root"));
    if !(nodes.Some? && nodes.v.JObj?) then Err(U("TREE_MISSING_NODES"), U("tree.nodes is missing or not an object"))
    else if |nodes.v.o| == 0 then Err(U("TREE_MISSING_NODES"), U("tree.nodes is empty"))
    else if |nodes.v.o| > 256 then Err(U("TREE_MAX_NODES_EXCEEDED"), U("tree has ") + NatText(|nodes.v.o|) + U(" nodes, exceeds max_nodes=256"))
    else var bl := |Utf8(Str(tree.v))|;
    if bl > 65536 then Err(U("TREE_MAX_BYTES_EXCEEDED"), U("tree is ") + NatText(bl) + U(" bytes, exceeds max_tree_bytes=65536"))
    else if !(root.Some? && root.v.JStr? && SHasKey(nodes.v.o, root.v.s)) then Err(U("TREE_ROOT_NOT_FOUND"), U("tree.root \"") + JStrOf(root) + U("\" is not a key of tree.nodes"))
    else
      var e := SNodes(nodes.v.o, nodes.v.o);
      if e.Err? then e else SDfs(nodes.v.o, [Frame(root.v, 1, [root.v])], 0)
}
function STypeErr(op: seq<int>, what: seq<int>): ORes { OE(U("FACT_TYPE_MISMATCH"), U("operator \"") + op + U("\" requires ") + what) }
predicate SAny(fv: seq<J>, ops: seq<J>) { exists i :: 0 <= i < |ops| && Has(fv, ops[i]) }
predicate SAll(fv: seq<J>, ops: seq<J>) { forall i :: 0 <= i < |ops| ==> Has(fv, ops[i]) }
function SOp(op: seq<int>, fv: J, od: Opt): ORes {
  var numOk := fv.JNum? && od.Some? && od.v.JNum?;
  if op == U("eq") then OB(od.Some? && SVZ(fv, od.v))
  else if op == U("in") then (if od.Some? && od.v.JArr? then OB(Has(od.v.a, fv)) else STypeErr(op, U("an array operand")))
  else if op == U("lt") || op == U("lte") || op == U("gt") || op == U("gte") then
    (if !numOk then STypeErr(op, U("a numeric field value and numeric operand"))
     else OB(if op == U("lt") then fv.r < od.v.r else if op == U("lte") then fv.r <= od.v.r else if op == U("gt") then fv.r > od.v.r else fv.r >= od.v.r))
  else if op == U("between") then
    (if !(od.Some? && od.v.JArr? && |od.v.a| == 2 && od.v.a[0].JNum? && od.v.a[1].JNum?) then STypeErr(op, U("operand [lo, hi] of two numbers"))
     else if !fv.JNum? then STypeErr(op, U("a numeric field value"))
     else OB(od.v.a[0].r <= fv.r && fv.r <= od.v.a[1].r))
  else if op == U("all_of") || op == U("any_of") || op == U("none_of") then
    (if !(fv.JArr? && od.Some? && od.v.JArr?) then STypeErr(op, U("an array field value and array operand"))
     else if op == U("all_of") then OB(SAll(fv.a, od.v.a)) else if op == U("any_of") then OB(SAny(fv.a, od.v.a)) else OB(!SAny(fv.a, od.v.a)))
  else OE(U("TREE_INVALID_OPERATOR"), U("unknown operator \"") + op + U("\" (should have been rejected at load)"))
}
function SWalk(nodes: seq<(seq<int>, J)>, facts: J, cur: J, path: seq<J>, steps: nat): Walk requires steps <= 257 decreases 257 - steps {
  if steps + 1 > 257 then WErr(path, U("TREE_EVAL_STEP_LIMIT_EXCEEDED"), U("evaluation exceeded 257 steps"))
  else
    var n := SFind(nodes, JText(cur));
    var node := Val(n);
    if SGet(node, U("kind")) == Some(JStr(U("leaf"))) then WLeaf(path, cur, node)
    else
      var field := JText(Val(SGet(node, U("field"))));
      var fv := SGet(facts, field);
      if fv.None? then WErr(path, U("FACT_FIELD_MISSING"), U("facts.") + field + U(" is required by node \"") + JText(cur) + U("\" and was not provided"))
      else
        var r := SOp(JStrOf(SGet(node, U("operator"))), fv.v, SGet(node, U("operand")));
        if r.OE? then WErr(path, r.code, U("at node \"") + JText(cur) + U("\": ") + r.msg)
        else var nx := STarget(nodes, cur, if r.b then U("true") else U("false")); SWalk(nodes, facts, nx, path + [nx], steps + 1)
}
function SDigest(tree: J, H: seq<int> -> seq<int>): seq<int> { HexBytes(H(Utf8(Str(Canon(SDrop(tree)))))) }
function SDrop(v: J): J { if v.JObj? then JObj(SDropL(v.o)) else v }
function SDropL(o: seq<(seq<int>, J)>): seq<(seq<int>, J)> { if |o| == 0 then [] else (if o[0].0 == U("tree_digest") then [] else [o[0]]) + SDropL(o[1..]) }
function SStrOrNull(t: Opt, k: seq<int>): J { var x := SP(t, k); if x.Some? && x.v.JStr? then x.v else JNull }
function STree(pp: Opt): Opt { SP(pp, U("tree")) }
function SFacts(pp: Opt): J { var f := SP(pp, U("facts")); if f.Some? && f.v.JObj? then f.v else JObj([]) }
function SVal(pp: Opt): Err { SValidate(STree(pp)) }
function SDg(pp: Opt, H: seq<int> -> seq<int>): seq<int> { SDigest(Val(STree(pp)), H) }
predicate SDeclOk(pp: Opt, H: seq<int> -> seq<int>) { var d := SP(STree(pp), U("tree_digest")); d.Some? && d.v.JStr? && |d.v.s| == |SDg(pp, H)| && forall i :: 0 <= i < |d.v.s| ==> SLower(d.v.s[i]) == SDg(pp, H)[i] }
function SLower(c: int): int { if c < 65 || c > 90 then c else c + 32 }
predicate SOk(pp: Opt, H: seq<int> -> seq<int>) { SVal(pp).NoErr? && SDeclOk(pp, H) }
function SW(pp: Opt, H: seq<int> -> seq<int>): Walk { var t := Val(STree(pp)); var root := Val(SGet(t, U("root"))); SWalk(Members(SGet(t, U("nodes"))), SFacts(pp), root, [root], 0) }
function SLeafNode(pp: Opt, H: seq<int> -> seq<int>): J { if SW(pp, H).WLeaf? then SW(pp, H).node else JNull }

// ---------- proofs ----------
lemma FindEq(o: seq<(seq<int>, J)>, k: seq<int>, i: nat) requires i <= |o| ensures MFind(o, k, i) == SFind(o[i..], k) decreases |o| - i {
  if i < |o| { FindEq(o, k, i + 1); assert o[i..][1..] == o[i + 1..]; }
}
lemma FindAll() ensures forall o: seq<(seq<int>, J)>, k: seq<int> {:trigger MFind(o, k, 0)} :: MFind(o, k, 0) == SFind(o, k) {
  forall o: seq<(seq<int>, J)>, k: seq<int> ensures MFind(o, k, 0) == SFind(o, k) { FindEq(o, k, 0); assert o[0..] == o; }
}
lemma AnyEq(fv: seq<J>, ops: seq<J>, i: nat) requires i <= |ops| ensures MAny(fv, ops, i) == SAny(fv, ops[i..]) ensures MAll(fv, ops, i) == SAll(fv, ops[i..]) decreases |ops| - i {
  if i < |ops| { AnyEq(fv, ops, i + 1); var t := ops[i..]; assert t[0] == ops[i] && t[1..] == ops[i + 1..];
    assert SAny(fv, t) == (Has(fv, t[0]) || SAny(fv, t[1..])) by { if SAny(fv, t) { var j :| 0 <= j < |t| && Has(fv, t[j]); if j > 0 { assert t[1..][j - 1] == t[j]; } } if SAny(fv, t[1..]) { var j :| 0 <= j < |t[1..]| && Has(fv, t[1..][j]); assert t[j + 1] == t[1..][j]; } }
    assert SAll(fv, t) == (Has(fv, t[0]) && SAll(fv, t[1..])) by { if SAll(fv, t) { forall j | 0 <= j < |t[1..]| ensures Has(fv, t[1..][j]) { assert t[1..][j] == t[j + 1]; } } if Has(fv, t[0]) && SAll(fv, t[1..]) { forall j | 0 <= j < |t| ensures Has(fv, t[j]) { if j > 0 { assert t[j] == t[1..][j - 1]; } } } }
  }
}
lemma OpEq(op: seq<int>, fv: J, od: Opt) ensures MOp(op, fv, od) == SOp(op, fv, od) {
  if fv.JArr? && od.Some? && od.v.JArr? { AnyEq(fv.a, od.v.a, 0); assert od.v.a[0..] == od.v.a; }
}
lemma NodeEq(id: seq<int>, node: J, nodes: seq<(seq<int>, J)>) ensures MNode(id, node, nodes) == SNode(id, node, nodes) { FindAll(); }
lemma NodesEq(nodes: seq<(seq<int>, J)>, i: nat) requires i <= |nodes| ensures MNodesLoop(nodes, i) == SNodes(nodes[i..], nodes) decreases |nodes| - i {
  if i < |nodes| { NodeEq(nodes[i].0, nodes[i].1, nodes); NodesEq(nodes, i + 1); assert nodes[i..][0] == nodes[i] && nodes[i..][1..] == nodes[i + 1..]; }
}
lemma DfsEq(nodes: seq<(seq<int>, J)>, stack: seq<Frame>, steps: nat) requires steps <= 1024 ensures MDfs(nodes, stack, steps) == SDfs(nodes, stack, steps) decreases 1024 - steps {
  FindAll();
  if |stack| > 0 && steps + 1 <= 1024 {
    var f := stack[|stack| - 1];
    var t := MTarget(nodes, f.id, U("true"));
    var e := MTarget(nodes, f.id, U("false"));
    DfsEq(nodes, stack[..|stack| - 1], steps + 1);
    DfsEq(nodes, stack[..|stack| - 1] + [Frame(t, f.depth + 1, f.path + [t]), Frame(e, f.depth + 1, f.path + [e])], steps + 1);
  }
}
lemma ValEq(tree: Opt) ensures MValidate(tree) == SValidate(tree) {
  FindAll();
  var nodes := MGet(Val(tree), U("nodes"));
  var root := MGet(Val(tree), U("root"));
  if nodes.Some? && nodes.v.JObj? {
    NodesEq(nodes.v.o, 0); assert nodes.v.o[0..] == nodes.v.o;
    if root.Some? { DfsEq(nodes.v.o, [Frame(root.v, 1, [root.v])], 0); }
  }
}
lemma WalkEq(nodes: seq<(seq<int>, J)>, facts: J, cur: J, path: seq<J>, steps: nat) requires steps <= 257 ensures MWalk(nodes, facts, cur, path, steps) == SWalk(nodes, facts, cur, path, steps) decreases 257 - steps {
  FindAll();
  if steps + 1 <= 257 {
    var node := Val(MFind(nodes, JText(cur), 0));
    var field := JText(Val(MGet(node, U("field"))));
    var fv := MGet(facts, field);
    if fv.Some? {
      OpEq(JStrOf(MGet(node, U("operator"))), fv.v, MGet(node, U("operand")));
      var r := MOp(JStrOf(MGet(node, U("operator"))), fv.v, MGet(node, U("operand")));
      if r.OB? { var nx := MTarget(nodes, cur, if r.b then U("true") else U("false")); WalkEq(nodes, facts, nx, path + [nx], steps + 1); }
    }
  }
}
lemma DeclEq(d: seq<int>, g: seq<int>) ensures (seq(|d|, i requires 0 <= i < |d| => Lower(d[i])) == g) == (|d| == |g| && forall i :: 0 <= i < |d| ==> SLower(d[i]) == g[i]) {
  if |d| == |g| && forall i :: 0 <= i < |d| ==> SLower(d[i]) == g[i] { assert seq(|d|, i requires 0 <= i < |d| => Lower(d[i])) == g; }
}
lemma DropEq(o: seq<(seq<int>, J)>) ensures MDropL(o) == SDropL(o) { if |o| > 0 { DropEq(o[1..]); } }
lemma AllClauses(pp: Opt, H: seq<int> -> seq<int>)
  ensures var r := Compute(pp, H); r.maxDepth == 12 && r.maxNodes == 256 && r.maxBytes == 65536 && r.ops == [U("eq"), U("in"), U("lt"), U("lte"), U("gt"), U("gte"), U("between"), U("all_of"), U("any_of"), U("none_of")] && r.scope == SCOPE
  ensures var r := Compute(pp, H); SVal(pp).Err? ==> r.code == JStr(SVal(pp).code) && r.message == JStr(SVal(pp).msg) && r.digest == JNull
  ensures var r := Compute(pp, H); SVal(pp).Err? ==> r.treeId == Some(SStrOrNull(STree(pp), U("tree_id"))) && r.treeVersion == Some(SStrOrNull(STree(pp), U("tree_version")))
  ensures var r := Compute(pp, H); SVal(pp).NoErr? ==> r.digest == JStr(SDg(pp, H)) && r.treeId == SP(STree(pp), U("tree_id")) && r.treeVersion == SP(STree(pp), U("tree_version"))
  ensures var r := Compute(pp, H); SVal(pp).NoErr? && !SDeclOk(pp, H) ==> r.code == JStr(U("TREE_DIGEST_MISMATCH")) && r.message == JStr(U("declared tree_digest \"") + JStrOf(SP(STree(pp), U("tree_digest"))) + U("\" does not match recomputed digest \"") + SDg(pp, H) + U("\" over the tree's own bytes"))
  ensures var r := Compute(pp, H); !SOk(pp, H) ==> r.verdict == JNull && r.matched == JNull && r.citation == JNull && r.path == [] && r.weight == JNull
  ensures var r := Compute(pp, H); SOk(pp, H) ==> r.path == SW(pp, H).path
  ensures var r := Compute(pp, H); SOk(pp, H) && SW(pp, H).WErr? ==> r.code == JStr(SW(pp, H).code) && r.message == JStr(SW(pp, H).msg) && r.verdict == JNull && r.matched == JNull && r.citation == JNull && r.weight == JNull
  ensures var r := Compute(pp, H); SOk(pp, H) && SW(pp, H).WLeaf? ==> r.code == JNull && r.message == JNull && r.verdict == Val(SGet(SLeafNode(pp, H), U("verdict"))) && r.matched == SW(pp, H).id && r.citation == Val(SGet(SLeafNode(pp, H), U("citation"))) && r.weight == Val(SGet(SLeafNode(pp, H), U("weight")))
{
  reveal Compute; FindAll(); ValEq(STree(pp));
  var t := Val(STree(pp));
  if t.JObj? { DropEq(t.o); }
  var d := SP(STree(pp), U("tree_digest"));
  if d.Some? && d.v.JStr? { DeclEq(d.v.s, SDg(pp, H)); }
  var root := Val(SGet(t, U("root")));
  WalkEq(Members(SGet(t, U("nodes"))), SFacts(pp), root, [root], 0);
}

method TwinCompute(pp: Opt, H: seq<int> -> seq<int>) returns (r: Res)
  ensures r.maxDepth == 12 && r.maxNodes == 256 && r.maxBytes == 65536 && r.ops == [U("eq"), U("in"), U("lt"), U("lte"), U("gt"), U("gte"), U("between"), U("all_of"), U("any_of"), U("none_of")] && r.scope == SCOPE
  ensures SVal(pp).Err? ==> r.code == JStr(SVal(pp).code) && r.message == JStr(SVal(pp).msg) && r.digest == JNull
  ensures SVal(pp).Err? ==> r.treeId == Some(SStrOrNull(STree(pp), U("tree_id"))) && r.treeVersion == Some(SStrOrNull(STree(pp), U("tree_version")))
  ensures SVal(pp).NoErr? ==> r.digest == JStr(SDg(pp, H)) && r.treeId == SP(STree(pp), U("tree_id")) && r.treeVersion == SP(STree(pp), U("tree_version"))
  ensures SVal(pp).NoErr? && !SDeclOk(pp, H) ==> r.code == JStr(U("TREE_DIGEST_MISMATCH")) && r.message == JStr(U("declared tree_digest \"") + JStrOf(SP(STree(pp), U("tree_digest"))) + U("\" does not match recomputed digest \"") + SDg(pp, H) + U("\" over the tree's own bytes"))
  ensures !SOk(pp, H) ==> r.verdict == JNull && r.matched == JNull && r.citation == JNull && r.path == [] && r.weight == JNull
  ensures SOk(pp, H) ==> r.path == SW(pp, H).path
  ensures SOk(pp, H) && SW(pp, H).WErr? ==> r.code == JStr(SW(pp, H).code) && r.message == JStr(SW(pp, H).msg) && r.verdict == JNull && r.matched == JNull && r.citation == JNull && r.weight == JNull
  ensures SOk(pp, H) && SW(pp, H).WLeaf? ==> r.code == JNull && r.message == JNull && r.verdict == Val(SGet(SLeafNode(pp, H), U("verdict"))) && r.matched == SW(pp, H).id && r.citation == Val(SGet(SLeafNode(pp, H), U("citation"))) && r.weight == Val(SGet(SLeafNode(pp, H), U("weight")))
{
  r := Compute(pp, H);
  AllClauses(pp, H);
}

// Every clause, asserted at a call site, so that weakening or dropping one is noticed.
method AssertSpec(pp: Opt, H: seq<int> -> seq<int>)
{
  var r := TwinCompute(pp, H);
  assert r.maxDepth == 12 && r.maxNodes == 256 && r.maxBytes == 65536 && r.ops == [U("eq"), U("in"), U("lt"), U("lte"), U("gt"), U("gte"), U("between"), U("all_of"), U("any_of"), U("none_of")] && r.scope == SCOPE;
  assert SVal(pp).Err? ==> r.code == JStr(SVal(pp).code) && r.message == JStr(SVal(pp).msg) && r.digest == JNull;
  assert SVal(pp).Err? ==> r.treeId == Some(SStrOrNull(STree(pp), U("tree_id"))) && r.treeVersion == Some(SStrOrNull(STree(pp), U("tree_version")));
  assert SVal(pp).NoErr? ==> r.digest == JStr(SDg(pp, H)) && r.treeId == SP(STree(pp), U("tree_id")) && r.treeVersion == SP(STree(pp), U("tree_version"));
  assert SVal(pp).NoErr? && !SDeclOk(pp, H) ==> r.code == JStr(U("TREE_DIGEST_MISMATCH")) && r.message == JStr(U("declared tree_digest \"") + JStrOf(SP(STree(pp), U("tree_digest"))) + U("\" does not match recomputed digest \"") + SDg(pp, H) + U("\" over the tree's own bytes"));
  assert !SOk(pp, H) ==> r.verdict == JNull && r.matched == JNull && r.citation == JNull && r.path == [] && r.weight == JNull;
  assert SOk(pp, H) ==> r.path == SW(pp, H).path;
  assert SOk(pp, H) && SW(pp, H).WErr? ==> r.code == JStr(SW(pp, H).code) && r.message == JStr(SW(pp, H).msg) && r.verdict == JNull && r.matched == JNull && r.citation == JNull && r.weight == JNull;
  assert SOk(pp, H) && SW(pp, H).WLeaf? ==> r.code == JNull && r.message == JNull && r.verdict == Val(SGet(SLeafNode(pp, H), U("verdict"))) && r.matched == SW(pp, H).id && r.citation == Val(SGet(SLeafNode(pp, H), U("citation"))) && r.weight == Val(SGet(SLeafNode(pp, H), U("weight")));
}
