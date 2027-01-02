// Dafny formal model of art-605-merkle-airdrop-proof-verifier (compute).
// Commit: 2148e81ac52eb0642362492cc8ee140a9c1f5367
// Hash abstraction: keccak-256 is passed as a function parameter `keccak256Hex: string -> string`
// (mapping lowercase hex bytes to lowercase 64-char hex digest) to TwinCompute rather than modeled internally.

datatype Val =
  | Missing
  | Null
  | Bool(b: bool)
  | Num(s: string)
  | Str(s: string)
  | Arr
  | Obj
  | Other

datatype ProofStepIn =
  | StepStr(s: string)
  | StepObj(sibling: Val, position: Val)
  | StepBad

datatype PpIn = PpIn(
  address: Val,
  amount: Val,
  encoding_variant: Val,
  pair_sort: Val,
  claimed_root: Val,
  proofIsArr: bool,
  proof: seq<ProofStepIn>,
  claimedPathIsArr: bool,
  claimed_path: seq<Val>
)

datatype OptStr = OSNull | OSStr(s: string)
datatype OptBool = OBNull | OBBool(b: bool)
datatype OptInt = OINull | OIInt(z: int)

datatype PathStepOut = PathStepOut(
  step: int,
  sibling: string,
  position_used: OptStr,
  running_hash: string
)

datatype Out = Out(
  leaf: OptStr,
  computed_root: OptStr,
  path: seq<PathStepOut>,
  encoding_variant_used: OptStr,
  pair_sort_used: bool,
  root_matches_claimed: OptBool,
  path_intact: OptBool,
  first_divergent_step: OptInt,
  note: string,
  reasons: seq<string>,
  compliance_flags: seq<string>
)

const MAX_UINT256: int := 0xffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff

const SCOPE_NOTE: string :=
  "Pure hash recomputation over caller-declared leaf fields and sibling path -- OpenZeppelin MerkleProof.verify shape (leaf, then _hashPair per proof step, compared to claimed_root). This kernel does NOT know whether claimed_root is the root actually recorded on any chain, whether this leaf's airdrop allocation has already been claimed/redeemed, whether the underlying Merkle tree was constructed correctly from the full allocation list, or who controls the address. It only reports whether the supplied leaf + proof recompute to claimed_root, and (when a claimed_path is supplied for re-verification) the earliest step at which the recompute diverges from that claim."

// ── String / whitespace / hex / number helpers ──────────────────────────

predicate IsWs(c: char)
{
  var n := c as int;
  n == 0x20 || n == 0x09 || n == 0x0a || n == 0x0b || n == 0x0c || n == 0x0d ||
  n == 0xa0 || n == 0xfeff || (0x2000 <= n <= 0x200a) ||
  n == 0x2028 || n == 0x2029 || n == 0x202f || n == 0x205f || n == 0x3000
}

function TrimLeft(s: string): string
  decreases |s|
{
  if |s| == 0 then ""
  else if IsWs(s[0]) then TrimLeft(s[1..])
  else s
}

function TrimRight(s: string): string
  decreases |s|
{
  if |s| == 0 then ""
  else if IsWs(s[|s|-1]) then TrimRight(s[..|s|-1])
  else s
}

function Trim(s: string): string
{
  TrimRight(TrimLeft(s))
}

function StrTrimOrNull(v: Val): OptStr
{
  match v
  case Str(s) =>
    var t := Trim(s);
    if |t| > 0 then OSStr(t) else OSNull
  case _ => OSNull
}

function ToLowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then (c as int - 'A' as int + 'a' as int) as char else c
}

function ToLower(s: string): string
  ensures |ToLower(s)| == |s|
{
  seq(|s|, i requires 0 <= i < |s| => ToLowerChar(s[i]))
}

predicate IsDigit(c: char)
{
  '0' <= c <= '9'
}

predicate IsHexChar(c: char)
{
  ('0' <= c <= '9') || ('a' <= c <= 'f') || ('A' <= c <= 'F')
}

predicate IsAllDigits(s: string)
{
  |s| > 0 && forall i :: 0 <= i < |s| ==> IsDigit(s[i])
}

predicate IsAllHex(s: string)
{
  |s| > 0 && forall i :: 0 <= i < |s| ==> IsHexChar(s[i])
}

predicate IsAddr(s: string)
{
  |s| == 42 && s[0] == '0' && s[1] == 'x' && IsAllHex(s[2..])
}

predicate IsHash32(s: string)
{
  |s| == 66 && s[0] == '0' && s[1] == 'x' && IsAllHex(s[2..])
}

function HexDigitVal(c: char): nat
  requires IsHexChar(c)
{
  if '0' <= c <= '9' then (c as int) - ('0' as int)
  else if 'a' <= c <= 'f' then (c as int) - ('a' as int) + 10
  else (c as int) - ('A' as int) + 10
}

function ParseDecNat(s: string): nat
  requires IsAllDigits(s)
  decreases |s|
{
  if |s| == 1 then (s[0] as int) - ('0' as int)
  else ParseDecNat(s[..|s|-1]) * 10 + ((s[|s|-1] as int) - ('0' as int))
}

function ParseHexNat(s: string): nat
  requires IsAllHex(s)
  decreases |s|
{
  if |s| == 1 then HexDigitVal(s[0])
  else ParseHexNat(s[..|s|-1]) * 16 + HexDigitVal(s[|s|-1])
}

function ParseAmount(v: Val): OptInt
{
  match v
  case Str(s) =>
    var t := Trim(s);
    if |t| >= 3 && t[0] == '0' && t[1] == 'x' && IsAllHex(t[2..]) then
      var n := ParseHexNat(t[2..]) as int;
      if 0 <= n <= MAX_UINT256 then OIInt(n) else OINull
    else if IsAllDigits(t) then
      var n := ParseDecNat(t) as int;
      if 0 <= n <= MAX_UINT256 then OIInt(n) else OINull
    else
      OINull
  case _ => OINull
}

function NatToStr(n: nat): string
  decreases n
{
  var d: char := (('0' as int) + (n % 10)) as char;
  if n < 10 then [d] else NatToStr(n / 10) + [d]
}

function HexCharOfNibble(n: nat): char
  requires n < 16
{
  if n < 10 then (('0' as int) + n) as char
  else (('a' as int) + (n - 10)) as char
}

function NatToHexFixed(n: nat, width: nat): string
  decreases width
{
  if width == 0 then ""
  else NatToHexFixed(n / 16, width - 1) + [HexCharOfNibble(n % 16)]
}

// Lexicographic comparison on lowercase hex strings (equivalent to unsigned byte compare for equal-length 64-char hex)
predicate HexLexGt(a: string, b: string)
  decreases |a|
{
  if |a| == 0 || |b| == 0 then |a| > |b|
  else if a[0] != b[0] then (a[0] as int) > (b[0] as int)
  else HexLexGt(a[1..], b[1..])
}

// ── Validation helpers ──────────────────────────────────────────────────

function StepSibling(st: ProofStepIn): Val
{
  match st
  case StepStr(s) => Str(s)
  case StepObj(sib, _) => sib
  case StepBad => Null
}

function StepPosition(st: ProofStepIn): Val
{
  match st
  case StepStr(_) => Null
  case StepObj(_, pos) => pos
  case StepBad => Null
}

predicate ProofStepValid(st: ProofStepIn, pairSort: bool)
{
  var sib := StepSibling(st);
  var pos := StepPosition(st);
  sib.Str? && IsHash32(sib.s) &&
  (pairSort || pos == Str("left") || pos == Str("right"))
}

function CollectProofReasons(proof: seq<ProofStepIn>, pairSort: bool, i: nat): seq<string>
  requires i <= |proof|
  ensures |CollectProofReasons(proof, pairSort, i)| == 0 <==> (forall k :: i <= k < |proof| ==> ProofStepValid(proof[k], pairSort))
  decreases |proof| - i
{
  if i == |proof| then []
  else
    var st := proof[i];
    var sib := StepSibling(st);
    var pos := StepPosition(st);
    var rest := CollectProofReasons(proof, pairSort, i + 1);
    if !sib.Str? || !IsHash32(sib.s) then
      ["proof[" + NatToStr(i) + "].sibling must be a 0x-prefixed 32-byte (64 hex char) hash"] + rest
    else if !pairSort && pos != Str("left") && pos != Str("right") then
      ["proof[" + NatToStr(i) + "].position is required (\"left\" or \"right\") when pair_sort is false"] + rest
    else
      rest
}

function CollectClaimedPathReasons(cp: seq<Val>, i: nat): seq<string>
  requires i <= |cp|
  ensures |CollectClaimedPathReasons(cp, i)| == 0 <==> (forall k :: i <= k < |cp| ==> cp[k].Str? && IsHash32(cp[k].s))
  decreases |cp| - i
{
  if i == |cp| then []
  else
    var rest := CollectClaimedPathReasons(cp, i + 1);
    if !cp[i].Str? || !IsHash32(cp[i].s) then
      ["claimed_path[" + NatToStr(i) + "] must be a 0x-prefixed 32-byte (64 hex char) hash"] + rest
    else
      rest
}

// ── Implementation: leaf derivation, path walk, claimed_path compare ────

function DeriveLeafHex(addr: string, amount: nat, encVar: string, keccak256Hex: string -> string): string
  requires IsAddr(addr)
{
  var addrWord := "000000000000000000000000" + ToLower(addr[2..]);
  var amountWord := NatToHexFixed(amount, 64);
  var inner := keccak256Hex(addrWord + amountWord);
  if encVar == "double-hash" then keccak256Hex(inner) else inner
}

function HashPairStep(runningHex: string, sibHexLow: string, pairSort: bool, pos: string, keccak256Hex: string -> string): string
{
  if pairSort then
    if HexLexGt(runningHex, sibHexLow) then keccak256Hex(sibHexLow + runningHex)
    else keccak256Hex(runningHex + sibHexLow)
  else
    if pos == "left" then keccak256Hex(sibHexLow + runningHex)
    else keccak256Hex(runningHex + sibHexLow)
}

function WalkProof(
  proof: seq<ProofStepIn>,
  i: nat,
  runningHex: string,
  pairSort: bool,
  keccak256Hex: string -> string
): (string, seq<PathStepOut>)
  requires i <= |proof|
  requires forall k :: i <= k < |proof| ==> ProofStepValid(proof[k], pairSort)
  decreases |proof| - i
{
  if i == |proof| then
    (runningHex, [])
  else
    assert ProofStepValid(proof[i], pairSort);
    var sib := StepSibling(proof[i]).s;
    var posVal := StepPosition(proof[i]);
    var pos := if posVal == Str("left") then "left" else if posVal == Str("right") then "right" else "";
    var sibLow := ToLower(sib[2..]);
    var nextHex := HashPairStep(runningHex, sibLow, pairSort, pos, keccak256Hex);
    var stepOut := PathStepOut(i, sib, if pairSort then OSNull else OSStr(pos), "0x" + nextHex);
    var (finalHex, restPath) := WalkProof(proof, i + 1, nextHex, pairSort, keccak256Hex);
    (finalHex, [stepOut] + restPath)
}

function FindFirstDivergence(claimed: seq<Val>, path: seq<PathStepOut>, i: nat): OptInt
  requires forall k :: 0 <= k < |claimed| ==> claimed[k].Str?
  requires i <= (if |claimed| >= |path| then |claimed| else |path|)
  decreases (if |claimed| >= |path| then |claimed| else |path|) - i
{
  var n := if |claimed| >= |path| then |claimed| else |path|;
  if i == n then OINull
  else
    var cHash := if i < |claimed| then OSStr(ToLower(claimed[i].s)) else OSNull;
    var gHash := if i < |path| then OSStr(ToLower(path[i].running_hash)) else OSNull;
    if cHash != gHash then OIInt(i)
    else FindFirstDivergence(claimed, path, i + 1)
}


function SpecPairSort(pp: PpIn): bool
{
  !(pp.pair_sort == Bool(false))
}

function SpecEncVar(pp: PpIn): OptStr
{
  if pp.encoding_variant == Str("single-hash") then OSStr("single-hash")
  else if pp.encoding_variant == Str("double-hash") || pp.encoding_variant.Missing? then OSStr("double-hash")
  else OSNull
}

function SpecReasons(pp: PpIn): seq<string>
{
  var ps := SpecPairSort(pp);
  var addr := StrTrimOrNull(pp.address);
  var r1 := if addr.OSNull? || !IsAddr(addr.s) then ["address is required and must be a 0x-prefixed 20-byte (40 hex char) address"] else [];
  var r2 := if ParseAmount(pp.amount).OINull? then ["amount is required and must be a non-negative uint256, as a decimal or 0x-hex string"] else [];
  var r3 := if SpecEncVar(pp).OSNull? then ["encoding_variant, if supplied, must be \"double-hash\" or \"single-hash\""] else [];
  var cr := StrTrimOrNull(pp.claimed_root);
  var r4 := if cr.OSNull? || !IsHash32(cr.s) then ["claimed_root is required and must be a 0x-prefixed 32-byte (64 hex char) hash"] else [];
  var r5 := if !pp.proofIsArr then ["proof is required and must be an array (empty array means the leaf is the root)"] else CollectProofReasons(pp.proof, ps, 0);
  var r6 := if pp.claimedPathIsArr then CollectClaimedPathReasons(pp.claimed_path, 0) else [];
  r1 + r2 + r3 + r4 + r5 + r6
}

predicate SpecValid(pp: PpIn)
{
  |SpecReasons(pp)| == 0
}

function SpecLeafHex(pp: PpIn, keccak256Hex: string -> string): string
  requires SpecValid(pp)
{
  var addr := StrTrimOrNull(pp.address).s;
  var amt := ParseAmount(pp.amount).z;
  var enc := SpecEncVar(pp).s;
  var inner := keccak256Hex("000000000000000000000000" + ToLower(addr[2..]) + NatToHexFixed(amt, 64));
  if enc == "double-hash" then keccak256Hex(inner) else inner
}

function SpecRunningAt(pp: PpIn, k: nat, keccak256Hex: string -> string): string
  requires SpecValid(pp)
  requires k <= |pp.proof|
  decreases k
{
  if k == 0 then
    SpecLeafHex(pp, keccak256Hex)
  else
    var prev := SpecRunningAt(pp, k - 1, keccak256Hex);
    var ps := SpecPairSort(pp);
    assert ProofStepValid(pp.proof[k - 1], ps);
    var sib := StepSibling(pp.proof[k - 1]).s;
    var sibLow := ToLower(sib[2..]);
    var posVal := StepPosition(pp.proof[k - 1]);
    if ps then
      if HexLexGt(prev, sibLow) then keccak256Hex(sibLow + prev)
      else keccak256Hex(prev + sibLow)
    else
      if posVal == Str("left") then keccak256Hex(sibLow + prev)
      else keccak256Hex(prev + sibLow)
}

function SpecPathOut(pp: PpIn, keccak256Hex: string -> string): seq<PathStepOut>
  requires SpecValid(pp)
{
  var ps := SpecPairSort(pp);
  seq(|pp.proof|, i requires 0 <= i < |pp.proof| =>
    assert ProofStepValid(pp.proof[i], ps);
    var sib := StepSibling(pp.proof[i]).s;
    var posVal := StepPosition(pp.proof[i]);
    var pos := if posVal == Str("left") then "left" else "right";
    PathStepOut(i, sib, if ps then OSNull else OSStr(pos), "0x" + SpecRunningAt(pp, i + 1, keccak256Hex))
  )
}

predicate SpecStepMatchesClaimed(pp: PpIn, i: nat, keccak256Hex: string -> string)
  requires SpecValid(pp)
  requires pp.claimedPathIsArr
{
  var cHash := if i < |pp.claimed_path| then OSStr(ToLower(pp.claimed_path[i].s)) else OSNull;
  var gHash := if i < |pp.proof| then OSStr(ToLower("0x" + SpecRunningAt(pp, i + 1, keccak256Hex))) else OSNull;
  cHash == gHash
}

function SpecFirstDiv(pp: PpIn, k: nat, keccak256Hex: string -> string): OptInt
  requires SpecValid(pp)
  requires pp.claimedPathIsArr
  requires k <= (if |pp.claimed_path| >= |pp.proof| then |pp.claimed_path| else |pp.proof|)
  decreases (if |pp.claimed_path| >= |pp.proof| then |pp.claimed_path| else |pp.proof|) - k
{
  var n := if |pp.claimed_path| >= |pp.proof| then |pp.claimed_path| else |pp.proof|;
  if k == n then OINull
  else if !SpecStepMatchesClaimed(pp, k, keccak256Hex) then OIInt(k)
  else SpecFirstDiv(pp, k + 1, keccak256Hex)
}

lemma WalkProofMatchesSpec(pp: PpIn, i: nat, keccak256Hex: string -> string)
  requires SpecValid(pp)
  requires i <= |pp.proof|
  ensures WalkProof(pp.proof, i, SpecRunningAt(pp, i, keccak256Hex), SpecPairSort(pp), keccak256Hex)
      == (SpecRunningAt(pp, |pp.proof|, keccak256Hex), SpecPathOut(pp, keccak256Hex)[i..])
  decreases |pp.proof| - i
{
  if i < |pp.proof| {
    var ps := SpecPairSort(pp);
    assert ProofStepValid(pp.proof[i], ps);
    WalkProofMatchesSpec(pp, i + 1, keccak256Hex);
    var sp := SpecPathOut(pp, keccak256Hex);
    assert [sp[i]] + sp[i + 1..] == sp[i..];
  } else {
    assert SpecPathOut(pp, keccak256Hex)[i..] == [];
  }
}

lemma FindDivMatchesSpec(pp: PpIn, k: nat, keccak256Hex: string -> string)
  requires SpecValid(pp)
  requires pp.claimedPathIsArr
  requires k <= (if |pp.claimed_path| >= |pp.proof| then |pp.claimed_path| else |pp.proof|)
  ensures FindFirstDivergence(pp.claimed_path, SpecPathOut(pp, keccak256Hex), k) == SpecFirstDiv(pp, k, keccak256Hex)
  decreases (if |pp.claimed_path| >= |pp.proof| then |pp.claimed_path| else |pp.proof|) - k
{
  var n := if |pp.claimed_path| >= |pp.proof| then |pp.claimed_path| else |pp.proof|;
  if k < n {
    FindDivMatchesSpec(pp, k + 1, keccak256Hex);
  }
}

// ── Main TwinCompute entry point ────────────────────────────────────────

function Compute(pp: PpIn, keccak256Hex: string -> string): Out
{
  var addrOpt := StrTrimOrNull(pp.address);
  var r1 := if addrOpt.OSNull? || !IsAddr(addrOpt.s) then
    ["address is required and must be a 0x-prefixed 20-byte (40 hex char) address"]
  else [];

  var amtOpt := ParseAmount(pp.amount);
  var r2 := if amtOpt.OINull? then
    ["amount is required and must be a non-negative uint256, as a decimal or 0x-hex string"]
  else [];

  var encOpt :=
    if pp.encoding_variant == Str("single-hash") then OSStr("single-hash")
    else if pp.encoding_variant == Str("double-hash") || pp.encoding_variant.Missing? then OSStr("double-hash")
    else OSNull;
  var r3 := if encOpt.OSNull? then
    ["encoding_variant, if supplied, must be \"double-hash\" or \"single-hash\""]
  else [];

  var pairSort := if pp.pair_sort == Bool(false) then false else true;

  var crOpt := StrTrimOrNull(pp.claimed_root);
  var r4 := if crOpt.OSNull? || !IsHash32(crOpt.s) then
    ["claimed_root is required and must be a 0x-prefixed 32-byte (64 hex char) hash"]
  else [];

  var r5 := if !pp.proofIsArr then
    ["proof is required and must be an array (empty array means the leaf is the root)"]
  else
    CollectProofReasons(pp.proof, pairSort, 0);

  var r6 := if pp.claimedPathIsArr then
    CollectClaimedPathReasons(pp.claimed_path, 0)
  else [];

  var reasons := r1 + r2 + r3 + r4 + r5 + r6;

  if |reasons| > 0 then
    Out(
      OSNull, OSNull, [], OSNull, pairSort, OBNull, OBNull, OINull,
      SCOPE_NOTE, reasons,
      ["MERKLE_INDETERMINATE", "MERKLE_MALFORMED_INPUT"]
    )
  else
    var leafHex := DeriveLeafHex(addrOpt.s, amtOpt.z, encOpt.s, keccak256Hex);
    assert leafHex == SpecRunningAt(pp, 0, keccak256Hex);
    var (finalHex, pathOut) := WalkProof(pp.proof, 0, leafHex, pairSort, keccak256Hex);
    assert (finalHex, pathOut) == (SpecRunningAt(pp, |pp.proof|, keccak256Hex), SpecPathOut(pp, keccak256Hex)) by {
      WalkProofMatchesSpec(pp, 0, keccak256Hex);
      assert SpecPathOut(pp, keccak256Hex)[0..] == SpecPathOut(pp, keccak256Hex);
    }
    var computedRoot := "0x" + finalHex;
    var rootMatches := ToLower(computedRoot) == ToLower(crOpt.s);

    var firstDiv :=
      if pp.claimedPathIsArr then
        FindFirstDivergence(pp.claimed_path, pathOut, 0)
      else OINull;
    assert pp.claimedPathIsArr ==> firstDiv == SpecFirstDiv(pp, 0, keccak256Hex) by {
      if pp.claimedPathIsArr {
        FindDivMatchesSpec(pp, 0, keccak256Hex);
      }
    }
    var pathIntact :=
      if pp.claimedPathIsArr then OBBool(firstDiv.OINull?)
      else OBNull;

    var baseFlags := [
      if rootMatches then "MERKLE_ROOT_MATCH" else "MERKLE_ROOT_MISMATCH",
      if encOpt.s == "double-hash" then "MERKLE_LEAF_DOUBLE_HASH" else "MERKLE_LEAF_SINGLE_HASH",
      if pairSort then "MERKLE_PAIR_SORTED" else "MERKLE_PAIR_ORDERED"
    ];
    var flags := if pathIntact.OBNull? then baseFlags
      else baseFlags + [if pathIntact.b then "MERKLE_PATH_INTACT" else "MERKLE_PATH_BROKEN"];

    Out(
      OSStr("0x" + leafHex),
      OSStr(computedRoot),
      pathOut,
      encOpt,
      pairSort,
      OBBool(rootMatches),
      pathIntact,
      firstDiv,
      SCOPE_NOTE,
      [],
      flags
    )
}

method TwinCompute(pp: PpIn, keccak256Hex: string -> string) returns (o: Out)
  ensures o.reasons == SpecReasons(pp)
  ensures o.pair_sort_used == SpecPairSort(pp)
  ensures o.encoding_variant_used == (if SpecValid(pp) then SpecEncVar(pp) else OSNull)
  ensures o.leaf == (if SpecValid(pp) then OSStr("0x" + SpecLeafHex(pp, keccak256Hex)) else OSNull)
  ensures o.computed_root == (if SpecValid(pp) then OSStr("0x" + SpecRunningAt(pp, |pp.proof|, keccak256Hex)) else OSNull)
  ensures o.path == (if SpecValid(pp) then SpecPathOut(pp, keccak256Hex) else [])
  ensures o.root_matches_claimed == (if SpecValid(pp) then OBBool(ToLower("0x" + SpecRunningAt(pp, |pp.proof|, keccak256Hex)) == ToLower(StrTrimOrNull(pp.claimed_root).s)) else OBNull)
  ensures o.first_divergent_step == (if SpecValid(pp) && pp.claimedPathIsArr then SpecFirstDiv(pp, 0, keccak256Hex) else OINull)
  ensures o.path_intact == (if SpecValid(pp) && pp.claimedPathIsArr then OBBool(SpecFirstDiv(pp, 0, keccak256Hex).OINull?) else OBNull)
  ensures o.note == SCOPE_NOTE
  ensures o.compliance_flags == (if !SpecValid(pp) then ["MERKLE_INDETERMINATE", "MERKLE_MALFORMED_INPUT"] else [if ToLower("0x" + SpecRunningAt(pp, |pp.proof|, keccak256Hex)) == ToLower(StrTrimOrNull(pp.claimed_root).s) then "MERKLE_ROOT_MATCH" else "MERKLE_ROOT_MISMATCH", if SpecEncVar(pp) == OSStr("double-hash") then "MERKLE_LEAF_DOUBLE_HASH" else "MERKLE_LEAF_SINGLE_HASH", if SpecPairSort(pp) then "MERKLE_PAIR_SORTED" else "MERKLE_PAIR_ORDERED"] + (if pp.claimedPathIsArr then [if SpecFirstDiv(pp, 0, keccak256Hex).OINull? then "MERKLE_PATH_INTACT" else "MERKLE_PATH_BROKEN"] else []))
{
  o := Compute(pp, keccak256Hex);
  if SpecValid(pp) {
    WalkProofMatchesSpec(pp, 0, keccak256Hex);
    assert SpecPathOut(pp, keccak256Hex)[0..] == SpecPathOut(pp, keccak256Hex);
    if pp.claimedPathIsArr {
      FindDivMatchesSpec(pp, 0, keccak256Hex);
    }
  }
}

method TwinComputeFull(pp: PpIn, keccak256Hex: string -> string) returns (o: Out)
{
  o := TwinCompute(pp, keccak256Hex);
}

method AssertSpec(pp: PpIn, keccak256Hex: string -> string)
{
  hide *;
  reveal SpecValid, SpecReasons, StrTrimOrNull;
  var o := TwinCompute(pp, keccak256Hex);
  assert o.reasons == SpecReasons(pp);
  assert o.pair_sort_used == SpecPairSort(pp);
  assert o.encoding_variant_used == (if SpecValid(pp) then SpecEncVar(pp) else OSNull);
  assert o.leaf == (if SpecValid(pp) then OSStr("0x" + SpecLeafHex(pp, keccak256Hex)) else OSNull);
  assert o.computed_root == (if SpecValid(pp) then OSStr("0x" + SpecRunningAt(pp, |pp.proof|, keccak256Hex)) else OSNull);
  assert o.path == (if SpecValid(pp) then SpecPathOut(pp, keccak256Hex) else []);
  assert o.root_matches_claimed == (if SpecValid(pp) then OBBool(ToLower("0x" + SpecRunningAt(pp, |pp.proof|, keccak256Hex)) == ToLower(StrTrimOrNull(pp.claimed_root).s)) else OBNull);
  assert o.first_divergent_step == (if SpecValid(pp) && pp.claimedPathIsArr then SpecFirstDiv(pp, 0, keccak256Hex) else OINull);
  assert o.path_intact == (if SpecValid(pp) && pp.claimedPathIsArr then OBBool(SpecFirstDiv(pp, 0, keccak256Hex).OINull?) else OBNull);
  assert o.note == SCOPE_NOTE;
  assert o.compliance_flags == (if !SpecValid(pp) then ["MERKLE_INDETERMINATE", "MERKLE_MALFORMED_INPUT"] else [if ToLower("0x" + SpecRunningAt(pp, |pp.proof|, keccak256Hex)) == ToLower(StrTrimOrNull(pp.claimed_root).s) then "MERKLE_ROOT_MATCH" else "MERKLE_ROOT_MISMATCH", if SpecEncVar(pp) == OSStr("double-hash") then "MERKLE_LEAF_DOUBLE_HASH" else "MERKLE_LEAF_SINGLE_HASH", if SpecPairSort(pp) then "MERKLE_PAIR_SORTED" else "MERKLE_PAIR_ORDERED"] + (if pp.claimedPathIsArr then [if SpecFirstDiv(pp, 0, keccak256Hex).OINull? then "MERKLE_PATH_INTACT" else "MERKLE_PATH_BROKEN"] else []));
}

// ── Example lemmas ──────────────────────────────────────────────────────

lemma ExampleMalformedEmptyInput(keccak256Hex: string -> string)
{
  var pp := PpIn(Missing, Missing, Missing, Missing, Missing, false, [], false, []);
  var out := Compute(pp, keccak256Hex);
  assert |out.reasons| == 4;
  assert out.leaf == OSNull;
  assert out.computed_root == OSNull;
  assert out.pair_sort_used == true;
  assert out.compliance_flags == ["MERKLE_INDETERMINATE", "MERKLE_MALFORMED_INPUT"];
}

lemma ExampleDepth0SingleLeafMatch(keccak256Hex: string -> string)
{
  var addr := "0x" + seq(40, _ => '1');
  var root := "0x" + seq(64, _ => 'b');
  var pp := PpIn(Str(addr), Str("0"), Missing, Missing, Str(root), true, [], false, []);
  assert Trim(addr) == addr && IsAddr(addr);
  assert Trim("0") == "0" && ParseAmount(Str("0")) == OIInt(0);
  assert Trim(root) == root && IsHash32(root);
  var out := Compute(pp, keccak256Hex);
  assert out.reasons == [];
  assert out.path == [];
  assert out.encoding_variant_used == OSStr("double-hash");
  assert out.pair_sort_used == true;
  assert out.leaf == out.computed_root;
  assert out.path_intact == OBNull;
  assert out.first_divergent_step == OINull;
}

lemma ExampleOrderedPairRequiresPosition(keccak256Hex: string -> string)
{
  var addr := "0x" + seq(40, _ => '1');
  var root := "0x" + seq(64, _ => 'b');
  var sib := "0x" + seq(64, _ => 'c');
  var pp := PpIn(Str(addr), Str("0"), Str("single-hash"), Bool(false), Str(root), true, [StepStr(sib)], false, []);
  assert Trim(addr) == addr && IsAddr(addr);
  assert Trim("0") == "0" && ParseAmount(Str("0")) == OIInt(0);
  assert Trim(root) == root && IsHash32(root);
  assert IsHash32(sib);
  var out := Compute(pp, keccak256Hex);
  assert |out.reasons| == 1;
  assert out.pair_sort_used == false;
  assert out.compliance_flags == ["MERKLE_INDETERMINATE", "MERKLE_MALFORMED_INPUT"];
}
