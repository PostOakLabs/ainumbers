// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(num: int, den: int, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
// Output values, converted to JavaScript by the driver.
datatype O = ONull | OBool(b: bool) | OInt(i: int) | ORat(num: int, den: int) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function {:opaque} U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }
predicate Truthy(v: Opt) {
  v.Some? && match v.v {
    case JNull => false
    case JBool(b) => b
    case JNum(num, _, _) => num != 0
    case JStr(s) => |s| != 0
    case JArr(_) => true
    case JObj(_) => true
  }
}
// String(x) throws a TypeError for an object with its own "toString" member, also inside an array.
predicate Throws(v: J) {
  match v
  case JObj(o) => Find(o, U("toString")).Some?
  case JArr(a) => exists i | 0 <= i < |a| :: Throws(a[i])
  case _ => false
}
function Join(parts: seq<str>, sep: str): str {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + Join(parts[1..], sep)
}
function {:opaque} ToStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, _, t) => t
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
// String.prototype.trim: white space and line terminators.
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: str): str { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimR(TrimL(s)) }
function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function {:opaque} IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
function MapO<T>(f: T -> O, s: seq<T>): seq<O> { seq(|s|, i requires 0 <= i < |s| => f(s[i])) }

// ---- art-279 compute() ----

datatype Item = Bytes(b: seq<int>) | List(items: seq<Item>)
function Len(x: Item): int { if x.Bytes? then |x.b| else |x.items| }

// ---- hexToBytes: String(hex ?? ''), then parseInt on each pair ----

function HexVal(c: int): int { if 48 <= c <= 57 then c - 48 else if 97 <= c <= 102 then c - 87 else if 65 <= c <= 70 then c - 55 else -1 }
// parseInt(pair, 16) for a two-character string, then stored in a byte. -1 stands for NaN.
// parseInt is lenient: leading white space, a sign, and anything after the first non-digit are accepted.
function PairByte(a: int, b: int): int {
  if Space(a) then (if HexVal(b) >= 0 then HexVal(b) else -1)
  else if a == 43 || a == 45 then (if HexVal(b) < 0 then -1 else if a == 45 then (256 - HexVal(b)) % 256 else HexVal(b))
  else if a == 48 && (b == 120 || b == 88) then -1
  else if HexVal(a) < 0 then -1
  else if HexVal(b) < 0 then HexVal(a)
  else HexVal(a) * 16 + HexVal(b)
}
datatype Maybe = Null | Some_(b: seq<int>)
function Pairs(h: str): Maybe decreases |h| {
  if |h| < 2 then Some_([]) else
  var p := PairByte(h[0], h[1]);
  var rest := Pairs(h[2..]);
  if p < 0 || rest.Null? then Null else Some_([p] + rest.b)
}
function {:opaque} HexBytes(h: str): Maybe {
  var t := if |h| >= 2 && h[0] == 48 && (h[1] == 120 || h[1] == 88) then h[2..] else h;
  Pairs(if |t| % 2 == 1 then [48] + t else t)
}
// v ?? ''
function OrEmpty(v: Opt): J { if v.Some? && !v.v.JNull? then v.v else JStr([]) }
function {:opaque} HexOf(v: Opt): Maybe { HexBytes(ToStr(OrEmpty(v))) }
function HexDigit(n: int): int { if 0 <= n < 10 then 48 + n else 87 + n }
function HexText(b: seq<int>): str decreases |b| { if |b| == 0 then [] else [HexDigit(b[0] / 16), HexDigit(b[0] % 16)] + HexText(b[1..]) }
function {:opaque} Hex0x(b: seq<int>): str { U("0x") + HexText(b) }

// ---- RLP ----

// Bad is the tool's null. Wild is a four-byte length with the top bit set, which the tool reads as negative: not modelled.
datatype Dec = Bad | Wild | Dec(item: Item, next: int)
function BigEndian(b: seq<int>): int decreases |b| { if |b| == 0 then 0 else BigEndian(b[..|b| - 1]) * 256 + b[|b| - 1] }
function Decode(bytes: seq<int>, offset: nat, maxItems: nat, fuel: nat): Dec decreases fuel, 0 {
  if offset >= |bytes| || fuel == 0 then Bad else
  var b0 := bytes[offset];
  if b0 < 128 then Dec(Bytes(bytes[offset..offset + 1]), offset + 1)
  else if b0 <= 183 then
    var start := offset + 1; var end := start + (b0 - 128);
    if end > |bytes| then Bad else Dec(Bytes(bytes[start..end]), end)
  else if b0 <= 191 then
    var n := b0 - 183;
    if n > 4 || offset + 1 + n > |bytes| then Bad else
    var len := BigEndian(bytes[offset + 1..offset + 1 + n]);
    var start := offset + 1 + n;
    if len >= 2147483648 then Wild else if len < 0 || start + len > |bytes| then Bad else Dec(Bytes(bytes[start..start + len]), start + len)
  else if b0 <= 247 then
    var start := offset + 1; var end := start + (b0 - 192);
    if end > |bytes| then Bad else DecodeList(bytes, start, end, maxItems, [], fuel - 1)
  else
    var n := b0 - 247;
    if n > 4 || offset + 1 + n > |bytes| then Bad else
    var len := BigEndian(bytes[offset + 1..offset + 1 + n]);
    var start := offset + 1 + n;
    if len >= 2147483648 then Wild else if len < 0 || start + len > |bytes| then Bad else DecodeList(bytes, start, start + len, maxItems, [], fuel - 1)
}
function DecodeList(bytes: seq<int>, pos: nat, end: nat, maxItems: nat, acc: seq<Item>, fuel: nat): Dec
  decreases fuel, (if maxItems >= |acc| then maxItems - |acc| + 1 else 0)
{
  if pos >= end then (if pos == end then Dec(List(acc), end) else Bad)
  else if |acc| >= maxItems then Bad
  else
    var d := Decode(bytes, pos, maxItems, fuel);
    if !d.Dec? then d else if d.next < 0 then Bad else DecodeList(bytes, d.next, end, maxItems, acc + [d.item], fuel)
}
// Nesting depth is below the number of bytes, so the fuel never runs out.
function {:opaque} DecodeAll(bytes: seq<int>, maxItems: nat): Dec { Decode(bytes, 0, maxItems, |bytes| + 1) }

// ---- trie walk ----

function Nibbles(b: seq<int>): seq<int> decreases |b| { if |b| == 0 then [] else [b[0] / 16, b[0] % 16] + Nibbles(b[1..]) }
datatype Path = Path(nib: seq<int>, leaf: bool)
function HexPrefix(p: seq<int>): Path {
  if |p| == 0 then Path([], false) else
  var first := p[0];
  Path((if (first / 16) % 2 == 1 then [first % 16] else []) + Nibbles(p[1..]), (first / 32) % 2 == 1)
}
datatype Walk = Found(value: seq<int>) | Miss(reason: str) | Beyond
function Drop(s: seq<int>, n: nat): seq<int> { if n <= |s| then s[n..] else [] }
// H is keccak-256, a parameter.
function {:opaque} Step(H: seq<int> -> seq<int>, expected: seq<int>, path: seq<int>, proof: seq<seq<int>>, i: nat, idx: nat): Walk
  decreases |proof| - i
{
  if i >= |proof| then Miss(U("proof consumed without reaching a terminal node")) else
  var raw := proof[i];
  if H(raw) != expected then Miss(U("node ") + IntStr(i) + U(" hash mismatch (broken proof chain)")) else
  var d := DecodeAll(raw, 17);
  if d.Wild? then Beyond
  else if !d.Dec? || d.next != |raw| || !d.item.List? then Miss(U("node ") + IntStr(i) + U(" is not a valid RLP node"))
  else
    var node := d.item.items;
    var remaining := Drop(path, idx);
    if |node| == 17 then
      if |remaining| == 0 then
        (if node[16].Bytes? && |node[16].b| > 0 then Found(node[16].b) else if node[16].List? && |node[16].items| > 0 then Beyond else Miss(U("no value at branch terminator")))
      else
        var nib := remaining[0];
        if !(0 <= nib < 17) || Len(node[nib]) == 0 then Miss(U("branch child empty (non-inclusion)"))
        else if i == |proof| - 1 then Miss(U("proof truncated after branch (missing child node)"))
        else if Len(node[nib]) != 32 || !node[nib].Bytes? then Miss(U("branch child not hash-referenced (unsupported embedded node)"))
        else Step(H, node[nib].b, path, proof, i + 1, idx + 1)
    else if |node| == 2 then
      if !node[0].Bytes? then Beyond else
      var hp := HexPrefix(node[0].b);
      if !(hp.nib <= remaining) then Miss(U("leaf/extension path diverges (non-inclusion)"))
      else
        var next := idx + |hp.nib|;
        if hp.leaf then
          (if next != |path| then Miss(U("leaf reached before full key consumed")) else if node[1].Bytes? then Found(node[1].b) else Beyond)
        else if i == |proof| - 1 then Miss(U("proof truncated after extension (missing child node)"))
        else if !node[1].Bytes? || |node[1].b| != 32 then Miss(U("extension child not hash-referenced"))
        else Step(H, node[1].b, path, proof, i + 1, next)
    else Miss(U("node ") + IntStr(i) + U(" has invalid arity (") + IntStr(|node|) + U(")"))
}
function {:opaque} WalkTrie(H: seq<int> -> seq<int>, root: seq<int>, path: seq<int>, proof: seq<seq<int>>, maxNodes: nat): Walk {
  if |proof| == 0 then Miss(U("empty proof"))
  else if |proof| > maxNodes then Miss(U("proof exceeds bounded node limit"))
  else Step(H, root, path, proof, 0, 0)
}

// ---- account and storage ----

datatype Account = Account(nonce: seq<int>, balance: seq<int>, storageRoot: seq<int>, codeHash: seq<int>)
datatype Acc = NotAccount | OddAccount | Acct(a: Account)
function {:opaque} DecodeAccount(v: seq<int>): Acc {
  var d := DecodeAll(v, 4);
  if d.Wild? then OddAccount
  else if !d.Dec? || d.next != |v| || !d.item.List? || |d.item.items| != 4 then NotAccount
  else
    var f := d.item.items;
    if !(f[2].Bytes? && |f[2].b| == 32 && f[3].Bytes? && |f[3].b| == 32) then NotAccount
    else if !(f[0].Bytes? && f[1].Bytes?) then OddAccount
    else Acct(Account(f[0].b, f[1].b, f[2].b, f[3].b))
}
datatype Slot = Slot(slot: J, exists_: bool, value: Maybe, matches: int, reason: Maybe)
function Get(v: Opt, k: str): Opt { Prop(v, k) }
function ProofOf(s: Opt): seq<J> { var v := Get(s, U("proof")); if v.Some? && v.v.JArr? then (if |v.v.a| > 16 then v.v.a[..16] else v.v.a) else [] }
function AllHex(a: seq<J>): seq<Maybe> { seq(|a|, i requires 0 <= i < |a| => HexOf(Some(a[i]))) }
function Values(m: seq<Maybe>): seq<seq<int>> { seq(|m|, i requires 0 <= i < |m| => if m[i].Some_? then m[i].b else []) }
predicate AnyNull(m: seq<Maybe>) { exists i | 0 <= i < |m| :: m[i].Null? }
// matches_expected: -1 null, 0 false, 1 true.
datatype SlotR = SlotR(s: Slot, wild: bool)
function Malformed(slot: J, why: string): SlotR { SlotR(Slot(slot, false, Null, -1, Some_(U(why))), false) }
function {:opaque} CheckSlot(H: seq<int> -> seq<int>, storageRoot: seq<int>, x: J): SlotR {
  var s := Some(x);
  var slotHex := OrEmpty(Get(s, U("slot")));
  var proofHex := ProofOf(s);
  var slotBytes := HexBytes(ToStr(slotHex));
  if slotBytes.Null? || |slotBytes.b| != 32 || |proofHex| == 0 then Malformed(slotHex, "malformed storage slot input")
  else
    var proof := AllHex(proofHex);
    if AnyNull(proof) then Malformed(slotHex, "non-hex storage proof node")
    else
      var w := WalkTrie(H, storageRoot, Nibbles(H(slotBytes.b)), Values(proof), 16);
      var e := Get(s, U("expected_value"));
      var given := e.Some? && !e.v.JNull?;
      if w.Beyond? then SlotR(Slot(slotHex, false, Null, -1, Null), true)
      else if w.Miss? then SlotR(Slot(slotHex, false, Null, if given then 0 else -1, Some_(w.reason)), false)
      else
        var d := DecodeAll(w.value, 1);
        if d.Wild? then SlotR(Slot(slotHex, false, Null, -1, Null), true)
        else if !d.Dec? || d.next != |w.value| || d.item.List? then Malformed(slotHex, "malformed storage value RLP")
        else
          var expected := if given then HexBytes(ToStr(e.v)) else Null;
          SlotR(Slot(slotHex, true, Some_(d.item.b), if !given then -1 else if expected == Some_(d.item.b) then 1 else 0, Null), false)
}

// ---- compute ----

datatype Verdict = Verified | NotFound | InvalidProof
datatype Flag = FlagInvalidInput | FlagNotFound | FlagInvalid | FlagVerified | FlagStorageMismatch
datatype Core = Core(verdict: Verdict, address: J, root: J, exists_: bool, account: Acc, storage: seq<Slot>, consumed: int, diagnostic: Maybe, errors: seq<str>, receipt: Maybe, note: bool, flags: seq<Flag>)
datatype Out = Threw | Outside | Result(c: Core)

function Slots(pp: Opt): seq<J> { var v := Prop(pp, U("storage_slots")); if v.Some? && v.v.JArr? then v.v.a else [] }
function ProofIn(pp: Opt): seq<J> { var v := Prop(pp, U("account_proof")); if v.Some? && v.v.JArr? then v.v.a else [] }
// String() of an object with its own toString member throws. The tool converts storage values only once the account is verified.
predicate {:opaque} TopThrows(pp: Opt) {
  pp.None? || pp.v.JNull? || Throws(OrEmpty(Prop(pp, U("block_state_root")))) || Throws(OrEmpty(Prop(pp, U("address"))))
  || exists i | 0 <= i < |ProofIn(pp)| :: Throws(OrEmpty(Some(ProofIn(pp)[i])))
}
predicate {:opaque} SlotThrows(x: J) {
  var s := Some(x);
  var slotHex := OrEmpty(Get(s, U("slot")));
  Throws(slotHex) || (
    var b := HexBytes(ToStr(slotHex));
    b.Some_? && |b.b| == 32 && |ProofOf(s)| > 0 && exists i | 0 <= i < |ProofOf(s)| :: Throws(OrEmpty(Some(ProofOf(s)[i]))))
}
// The expected value is converted only when the slot's value was read.
predicate {:opaque} ExpectedThrows(H: seq<int> -> seq<int>, root: seq<int>, x: J) {
  var e := Get(Some(x), U("expected_value"));
  e.Some? && !e.v.JNull? && Throws(e.v) && CheckSlot(H, root, x).s.exists_
}
function {:opaque} Errors(pp: Opt): seq<str> {
  var root := HexOf(Prop(pp, U("block_state_root")));
  var address := HexOf(Prop(pp, U("address")));
  var proof := ProofIn(pp);
  (if root.Null? || |root.b| != 32 then [U("block_state_root must be 32 bytes hex")] else [])
  + (if address.Null? || |address.b| != 20 then [U("address must be 20 bytes hex")] else [])
  + (if |proof| == 0 then [U("account_proof must be non-empty")] else [])
  + (if |proof| > 32 then [U("account_proof exceeds bounded limit of 32 nodes")] else [])
  + TooLong(proof)
  + (if |Slots(pp)| > 8 then [U("storage_slots exceeds bounded limit of 8 slots")] else [])
}
function {:opaque} TooLong(p: seq<J>): seq<str> decreases |p| {
  if |p| == 0 then [] else (if |ToStr(OrEmpty(Some(p[0])))| > 1200 then [U("an account_proof node exceeds bounded byte-length limit")] else []) + TooLong(p[1..])
}
function Invalid(pp: Opt, errors: seq<str>): Core {
  Core(InvalidProof, OrEmpty(Prop(pp, U("address"))), OrEmpty(Prop(pp, U("block_state_root"))), false, NotAccount, [], 0, Null, errors, Null, false, [FlagInvalidInput])
}
predicate {:opaque} Mismatch(s: seq<Slot>) { exists i | 0 <= i < |s| :: s[i].matches == 0 }
function {:opaque} AccountWalk(pp: Opt, H: seq<int> -> seq<int>): Walk {
  var root := HexOf(Prop(pp, U("block_state_root")));
  var address := HexOf(Prop(pp, U("address")));
  if root.Some_? && address.Some_? then WalkTrie(H, root.b, Nibbles(H(address.b)), Values(AllHex(ProofIn(pp))), 32) else Beyond
}
function {:opaque} Checked(pp: Opt, H: seq<int> -> seq<int>, storageRoot: seq<int>): seq<SlotR>
  ensures |Checked(pp, H, storageRoot)| <= |Slots(pp)|
{
  var s := Slots(pp);
  var n := if |s| > 8 then 8 else |s|;
  seq(n, i requires 0 <= i < n => CheckSlot(H, storageRoot, s[i]))
}
function Compute(pp: Opt, H: seq<int> -> seq<int>): Out {
  if TopThrows(pp) then Threw else
  var errors := Errors(pp);
  if |errors| > 0 then Result(Invalid(pp, errors)) else
  if AnyNull(AllHex(ProofIn(pp))) then Result(Invalid(pp, [U("account_proof contains non-hex node")])) else
  var w := AccountWalk(pp, H);
  var addr := OrEmpty(Prop(pp, U("address")));
  var rootv := OrEmpty(Prop(pp, U("block_state_root")));
  var n := |ProofIn(pp)|;
  match w
  case Beyond => Outside
  case Miss(reason) =>
    var verdict := if Contains(reason, U("non-inclusion")) then NotFound else InvalidProof;
    Result(Core(verdict, addr, rootv, false, NotAccount, [], n, Some_(reason), [], Null, true, [if verdict.NotFound? then FlagNotFound else FlagInvalid]))
  case Found(value) =>
    match DecodeAccount(value)
    case OddAccount => Outside
    case NotAccount => Result(Core(InvalidProof, addr, rootv, false, NotAccount, [], n, Some_(U("account leaf value is not a valid RLP [nonce,balance,storageRoot,codeHash] list")), [], Null, true, [FlagInvalid]))
    case Acct(a) =>
      var r := Checked(pp, H, a.storageRoot);
      if exists i | 0 <= i < |r| :: SlotThrows(Slots(pp)[i]) || ExpectedThrows(H, a.storageRoot, Slots(pp)[i]) then Threw
      else if exists i | 0 <= i < |r| :: r[i].wild then Outside
      else
        var slots := seq(|r|, i requires 0 <= i < |r| => r[i].s);
        var receipt := U("Address ") + ToStr(addr) + U(" verified under state root ") + ToStr(rootv) + U(": balance ") + Hex0x(a.balance) + U(", nonce ") + Hex0x(a.nonce) + U(".");
        Result(Core(Verified, addr, rootv, true, Acct(a), slots, n, Null, [], Some_(receipt), true,
          [FlagVerified] + (if Mismatch(slots) then [FlagStorageMismatch] else [])))
}
predicate {:opaque} Contains(s: str, t: str) { exists i {:trigger s[i..i + |t|]} | 0 <= i <= |s| - |t| :: s[i..i + |t|] == t }

// ---- Specification ----

// Every node on the way to a value matches the hash its parent names: walking from node i ends at a last node j,
// and each node from i to j hashes to the value the previous one refers to.
ghost function Refs(H: seq<int> -> seq<int>, raw: seq<int>, child: seq<int>): bool {
  var d := DecodeAll(raw, 17);
  d.Dec? && d.item.List? && exists k | 0 <= k < |d.item.items| :: d.item.items[k] == Bytes(child)
}
lemma PathLinked(H: seq<int> -> seq<int>, expected: seq<int>, path: seq<int>, proof: seq<seq<int>>, i: nat, idx: nat) returns (last: nat)
  requires Step(H, expected, path, proof, i, idx).Found?
  ensures i <= last < |proof| && H(proof[i]) == expected
  ensures Refs(H, proof[last], Step(H, expected, path, proof, i, idx).value)
  ensures forall k | i <= k < last :: Refs(H, proof[k], H(proof[k + 1]))
  decreases |proof| - i
{
  reveal Step();
  var raw := proof[i];
  var node := DecodeAll(raw, 17).item.items;
  var remaining := Drop(path, idx);
  last := i;
  var value := Step(H, expected, path, proof, i, idx).value;
  if |node| == 17 && |remaining| == 0 { assert node[16] == Bytes(value); }
  if |node| == 2 && HexPrefix(node[0].b).leaf { assert node[1] == Bytes(value); }
  if |node| == 17 && |remaining| > 0 {
    var nib := remaining[0];
    var child := node[nib].b;
    last := PathLinked(H, child, path, proof, i + 1, idx + 1);
    assert H(proof[i + 1]) == child;
    assert Refs(H, raw, H(proof[i + 1]));
  } else if |node| == 2 {
    var hp := HexPrefix(node[0].b);
    if !hp.leaf {
      var child := node[1].b;
      last := PathLinked(H, child, path, proof, i + 1, idx + |hp.nib|);
      assert H(proof[i + 1]) == child;
      assert node[1] == Bytes(child);
      assert Refs(H, raw, H(proof[i + 1]));
    }
  }
}
ghost predicate ChainTo(H: seq<int> -> seq<int>, proof: seq<seq<int>>, last: nat) {
  last < |proof| && forall k {:trigger proof[k]} | 0 <= k < last :: Refs(H, proof[k], H(proof[k + 1]))
}
ghost predicate {:opaque} Authentic(pp: Opt, H: seq<int> -> seq<int>, c: Core) {
  var root := HexOf(Prop(pp, U("block_state_root")));
  var proof := Values(AllHex(ProofIn(pp)));
  root.Some_? && |root.b| == 32 && 0 < |proof| <= 32 && c.account.Acct?
  && AccountWalk(pp, H).Found? && DecodeAccount(AccountWalk(pp, H).value) == c.account
  && H(proof[0]) == root.b
  && exists last: nat :: ChainTo(H, proof, last) && Refs(H, proof[last], AccountWalk(pp, H).value)
}
lemma NoErrorsValid(pp: Opt)
  requires |Errors(pp)| == 0
  ensures var root := HexOf(Prop(pp, U("block_state_root")));
          var address := HexOf(Prop(pp, U("address")));
          var proof := ProofIn(pp);
          root.Some_? && |root.b| == 32 && address.Some_? && 0 < |proof| <= 32
{
  reveal Errors();
}
lemma AccountWalkStep(pp: Opt, H: seq<int> -> seq<int>)
  requires var root := HexOf(Prop(pp, U("block_state_root")));
           var address := HexOf(Prop(pp, U("address")));
           var proof := ProofIn(pp);
           root.Some_? && address.Some_? && 0 < |proof| <= 32
  ensures var root := HexOf(Prop(pp, U("block_state_root")));
          var address := HexOf(Prop(pp, U("address")));
          var proof := Values(AllHex(ProofIn(pp)));
          AccountWalk(pp, H) == Step(H, root.b, Nibbles(H(address.b)), proof, 0, 0)
{
  reveal AccountWalk();
  reveal WalkTrie();
}
lemma CheckedBound(pp: Opt, H: seq<int> -> seq<int>, storageRoot: seq<int>)
  ensures |Checked(pp, H, storageRoot)| <= 8
{
  reveal Checked();
}
lemma MismatchEmpty()
  ensures !Mismatch([])
{
  reveal Mismatch();
}

method TwinCompute(pp: Opt, H: seq<int> -> seq<int>) returns (o: Out)
  ensures o.Result? && o.c.verdict.Verified? ==> Authentic(pp, H, o.c)
  ensures o.Result? ==> (o.c.verdict.Verified? <==> o.c.exists_)
  ensures o.Result? && |Errors(pp)| > 0 ==> o.c.verdict.InvalidProof? && o.c.errors == Errors(pp) && o.c.consumed == 0
  ensures o.Result? && !o.c.verdict.Verified? ==> [] == o.c.storage && o.c.account.NotAccount? && o.c.receipt.Null?
  ensures o.Result? && o.c.verdict.NotFound? ==> AccountWalk(pp, H).Miss? && Contains(AccountWalk(pp, H).reason, U("non-inclusion"))
  ensures o.Result? && o.c.verdict.Verified? ==> o.c.account.Acct? && |o.c.storage| == |Checked(pp, H, o.c.account.a.storageRoot)| && |o.c.storage| <= 8 && forall i | 0 <= i < |o.c.storage| :: o.c.storage[i] == Checked(pp, H, o.c.account.a.storageRoot)[i].s
  ensures o.Result? ==> (FlagStorageMismatch in o.c.flags <==> Mismatch(o.c.storage))
{
  o := Compute(pp, H);
  MismatchEmpty();
  if o.Result? && o.c.verdict.Verified? {
    NoErrorsValid(pp);
    AccountWalkStep(pp, H);
    CheckedBound(pp, H, o.c.account.a.storageRoot);
    var root := HexOf(Prop(pp, U("block_state_root")));
    var address := HexOf(Prop(pp, U("address")));
    var proof := Values(AllHex(ProofIn(pp)));
    var path := Nibbles(H(address.b));
    var last := PathLinked(H, root.b, path, proof, 0, 0);
    assert ChainTo(H, proof, last);
    assert Refs(H, proof[last], Step(H, root.b, path, proof, 0, 0).value);
    assert AccountWalk(pp, H).Found?;
    assert DecodeAccount(AccountWalk(pp, H).value) == o.c.account;
    reveal Authentic();
    assert Authentic(pp, H, o.c);
  }
}

method AssertSpec(pp: Opt, H: seq<int> -> seq<int>) {
  var o := TwinCompute(pp, H);
  assert o.Result? && o.c.verdict.Verified? ==> Authentic(pp, H, o.c);
  assert o.Result? ==> (o.c.verdict.Verified? <==> o.c.exists_);
  assert o.Result? && |Errors(pp)| > 0 ==> o.c.verdict.InvalidProof? && o.c.errors == Errors(pp) && o.c.consumed == 0;
  assert o.Result? && !o.c.verdict.Verified? ==> [] == o.c.storage && o.c.account.NotAccount? && o.c.receipt.Null?;
  assert o.Result? && o.c.verdict.NotFound? ==> AccountWalk(pp, H).Miss? && Contains(AccountWalk(pp, H).reason, U("non-inclusion"));
  assert o.Result? && o.c.verdict.Verified? ==> o.c.account.Acct? && |o.c.storage| == |Checked(pp, H, o.c.account.a.storageRoot)| && |o.c.storage| <= 8 && forall i | 0 <= i < |o.c.storage| :: o.c.storage[i] == Checked(pp, H, o.c.account.a.storageRoot)[i].s;
  assert o.Result? ==> (FlagStorageMismatch in o.c.flags <==> Mismatch(o.c.storage));
}

// ---- Witnesses ----

lemma WitnessBytes()
  ensures PairByte(49, 122) == 1 && PairByte(122, 49) == -1 && PairByte(45, 49) == 255 && PairByte(102, 102) == 255 && PairByte(48, 120) == -1
  ensures HexPrefix([32]) == Path([], true) && HexPrefix([]) == Path([], false) && HexPrefix([0]) == Path([], false)
{ }

lemma WitnessEmptyInput()
  ensures var pp := Some(JObj([]));
          var o := Compute(pp, (b: seq<int>) => []);
          o.Result? && o.c.verdict.InvalidProof? && !o.c.exists_ && |o.c.errors| == 3 && o.c.consumed == 0
          && o.c.errors == [U("block_state_root must be 32 bytes hex"), U("address must be 20 bytes hex"), U("account_proof must be non-empty")]
{
  reveal TopThrows();
  reveal Errors();
  reveal HexOf();
  reveal ToStr();
  reveal HexBytes();
  reveal TooLong();
}

lemma WitnessSingleLeafVerified()
  ensures var pp := Some(JObj([
            (U("block_state_root"), JStr(U("0xc050a4c52553f7be1a89089544146ce6540bf373e6b9839dcfa8aa4da2373bde"))),
            (U("address"), JStr(U("0x1111111111111111111111111111111111111111"))),
            (U("account_proof"), JArr([JStr(U("0xf872a120e2c07404b8c1df4c46226425cac68c28d27a766bbddce62309f36724839b22c0b84ef84c03884563918244f40000a0db81b4d58595fbbbb592d3661a34cdca14d7ab379441400cbfa1b78bc447c365a0c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470"))]))
          ]));
          !TopThrows(pp) && |ProofIn(pp)| == 1 && |Slots(pp)| == 0
  ensures Hex0x([3]) == U("0x03") && VerdictStr(Verified) == U("VERIFIED")
{
  reveal U();
  reveal TopThrows();
  reveal Hex0x();
  assert |U("block_state_root")| == 16 && |U("address")| == 7 && |U("account_proof")| == 13 && |U("storage_slots")| == 13;
  assert U("account_proof")[0] != U("storage_slots")[0];
  var m := [
    (U("block_state_root"), JStr(U("0xc050a4c52553f7be1a89089544146ce6540bf373e6b9839dcfa8aa4da2373bde"))),
    (U("address"), JStr(U("0x1111111111111111111111111111111111111111"))),
    (U("account_proof"), JArr([JStr(U("0xf872a120e2c07404b8c1df4c46226425cac68c28d27a766bbddce62309f36724839b22c0b84ef84c03884563918244f40000a0db81b4d58595fbbbb592d3661a34cdca14d7ab379441400cbfa1b78bc447c365a0c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470"))]))
  ];
  assert m[1..][1..] == m[2..];
  assert Find(m, U("block_state_root")) == Some(m[0].1);
  assert Find(m, U("address")) == Some(m[1].1);
  assert Find(m[2..], U("account_proof")) == Some(m[2].1);
  assert Find(m[1..], U("account_proof")) == Some(m[2].1);
  assert Find(m, U("account_proof")) == Some(m[2].1);
  assert Find(m[2..], U("storage_slots")) == None;
  assert Find(m[1..], U("storage_slots")) == None;
  assert Find(m, U("storage_slots")) == None;
  var pp := Some(JObj(m));
  assert ProofIn(pp) == m[2].1.a && Slots(pp) == [];
  assert HexText([3]) == [48, 51];
}

lemma WitnessExtensionLeafWithStorage()
  ensures var pp := Some(JObj([
            (U("block_state_root"), JStr(U("0xe1097addc4d1fbf08d8e105b94318042f5c01654c58418c548c2d70c975781ed"))),
            (U("address"), JStr(U("0x2222222222222222222222222222222222222222"))),
            (U("account_proof"), JArr([
              JStr(U("0xe785002ab0a444a0aca244f989e43f31cf751b68fa1a6bb7525643a5dca66372182fa17e63e0fc27")),
              JStr(U("0xf86e9d203bbea3fbe4d0e1503d11ff1367842fb0c8b28a5c8550f27599a40751b84ef84c80880de0b6b3a7640000a0a72affd9ae0d6be6fe964dea4b9162de0b2216a45e005c99dade94632f714a57a0c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470"))
            ])),
            (U("storage_slots"), JArr([JObj([
              (U("slot"), JStr(U("0x22ae6da6b482f9b1b19b0b897c3fd43884180a1c5ee361e1107a1bc635649dda"))),
              (U("expected_value"), JStr(U("0x067932"))),
              (U("proof"), JArr([JStr(U("0xe7a120443ed13a79fee12095646ee4eb6b41ddadb4ce668caa55e5218bf9d49006afc18483067932"))]))
            ])]))
          ]));
          !TopThrows(pp) && |ProofIn(pp)| == 2 && |Slots(pp)| == 1
  ensures HexBytes(U("0x067932")) == Some_([6, 121, 50]) && Hex0x([6, 121, 50]) == U("0x067932") && Hex0x([]) == U("0x")
{
  reveal U();
  reveal TopThrows();
  reveal HexBytes();
  reveal Hex0x();
  assert |U("block_state_root")| == 16 && |U("address")| == 7 && |U("account_proof")| == 13 && |U("storage_slots")| == 13;
  assert U("account_proof")[0] != U("storage_slots")[0];
  var m := [
    (U("block_state_root"), JStr(U("0xe1097addc4d1fbf08d8e105b94318042f5c01654c58418c548c2d70c975781ed"))),
    (U("address"), JStr(U("0x2222222222222222222222222222222222222222"))),
    (U("account_proof"), JArr([
      JStr(U("0xe785002ab0a444a0aca244f989e43f31cf751b68fa1a6bb7525643a5dca66372182fa17e63e0fc27")),
      JStr(U("0xf86e9d203bbea3fbe4d0e1503d11ff1367842fb0c8b28a5c8550f27599a40751b84ef84c80880de0b6b3a7640000a0a72affd9ae0d6be6fe964dea4b9162de0b2216a45e005c99dade94632f714a57a0c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470"))
    ])),
    (U("storage_slots"), JArr([JObj([
      (U("slot"), JStr(U("0x22ae6da6b482f9b1b19b0b897c3fd43884180a1c5ee361e1107a1bc635649dda"))),
      (U("expected_value"), JStr(U("0x067932"))),
      (U("proof"), JArr([JStr(U("0xe7a120443ed13a79fee12095646ee4eb6b41ddadb4ce668caa55e5218bf9d49006afc18483067932"))]))
    ])]))
  ];
  assert m[1..][1..] == m[2..];
  assert m[2..][1..] == m[3..];
  assert Find(m, U("block_state_root")) == Some(m[0].1);
  assert Find(m, U("address")) == Some(m[1].1);
  assert Find(m[2..], U("account_proof")) == Some(m[2].1);
  assert Find(m[1..], U("account_proof")) == Some(m[2].1);
  assert Find(m, U("account_proof")) == Some(m[2].1);
  assert Find(m[3..], U("storage_slots")) == Some(m[3].1);
  assert Find(m[2..], U("storage_slots")) == Some(m[3].1);
  assert Find(m[1..], U("storage_slots")) == Some(m[3].1);
  assert Find(m, U("storage_slots")) == Some(m[3].1);
  var pp := Some(JObj(m));
  assert ProofIn(pp) == m[2].1.a && Slots(pp) == m[3].1.a;
  var h := U("0x067932");
  assert h == [48, 120, 48, 54, 55, 57, 51, 50];
  assert Pairs([51, 50]) == Some_([50]);
  assert Pairs([55, 57, 51, 50]) == Some_([121, 50]);
  assert Pairs([48, 54, 55, 57, 51, 50]) == Some_([6, 121, 50]);
  assert HexText([50]) == [51, 50];
  assert HexText([121, 50]) == [55, 57, 51, 50];
  assert HexText([6, 121, 50]) == [48, 54, 55, 57, 51, 50];
}

lemma WitnessTamperedRootInvalid()
  ensures var pp := Some(JObj([
            (U("block_state_root"), JStr(U("0x897be06efbc95259a64d8c3a7a121feef34d087430baa458f7c9fbdf75e0e3da"))),
            (U("address"), JStr(U("0x1111111111111111111111111111111111111111"))),
            (U("account_proof"), JArr([JStr(U("0xf872a120e2c07404b8c1df4c46226425cac68c28d27a766bbddce62309f36724839b22c0b84ef84c03884563918244f40000a0db81b4d58595fbbbb592d3661a34cdca14d7ab379441400cbfa1b78bc447c365a0c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470"))]))
          ]));
          !TopThrows(pp) && |ProofIn(pp)| == 1 && |Slots(pp)| == 0
  ensures WalkTrie((b: seq<int>) => [0], [1], [], [[2]], 32) == Miss(U("node 0 hash mismatch (broken proof chain)"))
{
  reveal U();
  reveal TopThrows();
  reveal WalkTrie();
  reveal Step();
  reveal IntStr();
  assert |U("block_state_root")| == 16 && |U("address")| == 7 && |U("account_proof")| == 13 && |U("storage_slots")| == 13;
  assert U("account_proof")[0] != U("storage_slots")[0];
  var m := [
    (U("block_state_root"), JStr(U("0x897be06efbc95259a64d8c3a7a121feef34d087430baa458f7c9fbdf75e0e3da"))),
    (U("address"), JStr(U("0x1111111111111111111111111111111111111111"))),
    (U("account_proof"), JArr([JStr(U("0xf872a120e2c07404b8c1df4c46226425cac68c28d27a766bbddce62309f36724839b22c0b84ef84c03884563918244f40000a0db81b4d58595fbbbb592d3661a34cdca14d7ab379441400cbfa1b78bc447c365a0c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470"))]))
  ];
  assert m[1..][1..] == m[2..];
  assert Find(m, U("block_state_root")) == Some(m[0].1);
  assert Find(m, U("address")) == Some(m[1].1);
  assert Find(m[2..], U("account_proof")) == Some(m[2].1);
  assert Find(m[1..], U("account_proof")) == Some(m[2].1);
  assert Find(m, U("account_proof")) == Some(m[2].1);
  assert Find(m[2..], U("storage_slots")) == None;
  assert Find(m[1..], U("storage_slots")) == None;
  assert Find(m, U("storage_slots")) == None;
  var pp := Some(JObj(m));
  assert ProofIn(pp) == m[2].1.a && Slots(pp) == [];
  assert IntStr(0) == [48];
  assert U("node ") + [48] + U(" hash mismatch (broken proof chain)") == U("node 0 hash mismatch (broken proof chain)");
}

// ---- Rendering to the tool's output shape ----

function S(s: str): O { OStr(s) }
function F(k: string, v: O): (str, O) { (U(k), v) }
function Strs(s: seq<str>): O { OArr(seq(|s|, i requires 0 <= i < |s| => OStr(s[i]))) }
function ToO(v: J): O
  decreases v
{
  match v
  case JNull => ONull
  case JBool(b) => OBool(b)
  case JNum(num, den, _) => ORat(num, den)
  case JStr(s) => OStr(s)
  case JArr(a) => OArr(seq(|a|, i requires 0 <= i < |a| => ToO(a[i])))
  case JObj(o) => OObj(seq(|o|, i requires 0 <= i < |o| => (o[i].0, ToO(o[i].1))))
}
function TextO(m: Maybe): O { if m.Some_? then S(m.b) else ONull }
function BytesO(m: Maybe): O { if m.Some_? then S(Hex0x(m.b)) else ONull }
function SlotO(s: Slot): O {
  OObj([F("slot", ToO(s.slot)), F("exists", OBool(s.exists_)), F("value_hex", BytesO(s.value)),
    F("matches_expected", if s.matches < 0 then ONull else OBool(s.matches == 1)), F("reason", TextO(s.reason))])
}
function AccountO(a: Acc): O {
  match a
  case Acct(x) => OObj([F("nonce_hex", S(Hex0x(x.nonce))), F("balance_hex", S(Hex0x(x.balance))), F("storage_root_hex", S(Hex0x(x.storageRoot))), F("code_hash_hex", S(Hex0x(x.codeHash)))])
  case _ => ONull
}
function VerdictStr(v: Verdict): str {
  match v
  case Verified => U("VERIFIED")
  case NotFound => U("NOT_FOUND")
  case InvalidProof => U("INVALID_PROOF")
}
function FlagStr(f: Flag): str {
  match f
  case FlagInvalidInput => U("STATE_PROOF_INVALID_INPUT")
  case FlagNotFound => U("STATE_PROOF_ACCOUNT_NOT_FOUND")
  case FlagInvalid => U("STATE_PROOF_INVALID")
  case FlagVerified => U("STATE_PROOF_VERIFIED")
  case FlagStorageMismatch => U("STATE_PROOF_STORAGE_MISMATCH")
}
function FlagsO(s: seq<Flag>): O { OArr(seq(|s|, i requires 0 <= i < |s| => OStr(FlagStr(s[i])))) }
function ShortNote(): str {
  U("Consensus-proof (light-client header) verification is out of scope for this tool ") + [8212] + U(" the state root is a caller-supplied trust anchor, not independently verified against a beacon-chain header.")
}
function LongNote(): str {
  ShortNote() + U(" Persona: fund administrator or auditor confirming tokenized-MMF/deposit-token holdings without trusting an RPC provider.")
}
function Render(c: Core): O {
  OObj([F("verdict", S(VerdictStr(c.verdict))), F("address", ToO(c.address)), F("block_state_root", ToO(c.root)), F("account_exists", OBool(c.exists_)),
    F("account", AccountO(c.account)), F("storage_results", OArr(MapO(SlotO, c.storage))), F("proof_nodes_consumed", OInt(c.consumed)),
    F("diagnostic", TextO(c.diagnostic)), F("errors", Strs(c.errors)),
    F("bounded_limits", OObj([F("max_account_proof_nodes", OInt(32)), F("max_node_hex_len", OInt(1200)), F("max_storage_slots", OInt(8)), F("max_storage_proof_nodes", OInt(16))])),
    F("receipt_statement", TextO(c.receipt)), F("regulatory_note", S(if c.note then LongNote() else ShortNote()))])
}
method TwinComputeFull(pp: Opt, H: seq<int> -> seq<int>) returns (threw: bool, outside: bool, o: O) {
  var r := TwinCompute(pp, H);
  threw, outside, o := r.Threw?, r.Outside?, ONull;
  if r.Result? { o := Render(r.c); }
}
