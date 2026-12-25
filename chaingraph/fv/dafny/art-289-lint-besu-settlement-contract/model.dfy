// Target: art-289-lint-besu-settlement-contract
// Model of compute(pp) over the tagged raw input. Severities are int codes
// (0=pass,1=warn,2=fail). The kernel's regexes are modelled here; the driver only tags.

// Known difference: R4 reads a header from "function" to the first "{" after its first ")", so a bodiless declaration runs on and can borrow a later function's gate.
// Known difference: the R5 text says "no adjacent MAX-bound require(...)", but a MAX-bound require anywhere in the source clears the finding.
// Known difference: the R6 texts speak of an "adjacent" "// UPGRADEABLE:" disclosure, but a disclosure anywhere in the source counts.
// VNum carries String(number). `parsed` (see TwinCompute) is JSON.parse of a string source, VUndef if it threw.
datatype JVal = VUndef | VNull | VBool(b: bool) | VNum(num: string) | VStr(str: string) | VArr(items: seq<JVal>) | VObj(fields: seq<Field>)
datatype Field = Field(key: string, val: JVal)
datatype Finding = Finding(id: string, severity: string, locus: string, rationale: string)
datatype Inv = Inv(key: string, pass: bool)
datatype Out = Out(
  s1: int, s2: int, s3: int, s4: int, s5: int, s6: int,
  overall: int,
  failCount: int,
  warnCount: int,
  artifactKind: string,
  profile: JVal,
  findings: seq<Finding>,
  inv: seq<Inv>,
  verdict: string
)

// ---- JavaScript values ----
function Lookup(fs: seq<Field>, k: string): JVal
{
  if |fs| == 0 then VUndef else if fs[0].key == k then fs[0].val else Lookup(fs[1..], k)
}
function Get(v: JVal, k: string): JVal { if v.VObj? then Lookup(v.fields, k) else VUndef }
predicate Truthy(v: JVal)
{
  match v
  case VUndef => false
  case VNull => false
  case VBool(b) => b
  case VNum(n) => n != "0" && n != "NaN"
  case VStr(s) => s != ""
  case _ => true
}
// String(v). An object with its own "toString" key makes the kernel throw, so it is not an accepted input.
function ToStr(v: JVal): string
  decreases v, 1
{
  match v
  case VUndef => "undefined"
  case VNull => "null"
  case VBool(b) => if b then "true" else "false"
  case VNum(n) => n
  case VStr(s) => s
  case VArr(a) => Join(a)
  case VObj(_) => "[object Object]"
}
function Join(a: seq<JVal>): string
  decreases a, 0
{
  if |a| == 0 then "" else (if a[0].VUndef? || a[0].VNull? then "" else ToStr(a[0])) + (if |a| == 1 then "" else "," + Join(a[1..]))
}
function NatStr(n: nat): string
{
  if n < 10 then [('0' as int + n) as char] else NatStr(n / 10) + [('0' as int + n % 10) as char]
}

// ---- regex building blocks ----
predicate Space(c: char)
{
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 0xa0 || n == 0x1680 || (0x2000 <= n <= 0x200a) || n == 0x2028 || n == 0x2029 || n == 0x202f || n == 0x205f || n == 0x3000 || n == 0xfeff
}
predicate Word(c: char) { ('a' <= c <= 'z') || ('A' <= c <= 'Z') || ('0' <= c <= '9') || c == '_' }
function Lower(c: char): char { if 'A' <= c <= 'Z' then (c as int + 32) as char else c }
predicate At(s: string, i: int, w: string) { 0 <= i && i + |w| <= |s| && s[i..i + |w|] == w }
// case-insensitive At; w is given in lower case
predicate AtCi(s: string, i: int, w: string) { 0 <= i && i + |w| <= |s| && forall k | 0 <= k < |w| :: Lower(s[i + k]) == w[k] }
function {:opaque} WsEnd(s: string, i: nat): (r: nat)
  requires i <= |s|
  ensures i <= r <= |s|
  decreases |s| - i
{
  if i < |s| && Space(s[i]) then WsEnd(s, i + 1) else i
}
function {:opaque} WordEnd(s: string, i: nat): (r: nat)
  requires i <= |s|
  ensures i <= r <= |s|
  decreases |s| - i
{
  if i < |s| && Word(s[i]) then WordEnd(s, i + 1) else i
}
function {:opaque} Find(s: string, i: nat, c: char): (r: nat)
  requires i <= |s|
  ensures i <= r <= |s|
  decreases |s| - i
{
  if i < |s| && s[i] != c then Find(s, i + 1, c) else i
}
predicate Contains(s: string, w: string) { exists i | 0 <= i < |s| :: At(s, i, w) }

// ---- the Solidity regexes ----
predicate CallAt(s: string, i: int, w: string)
{
  At(s, i, w) && At(s, WsEnd(s, i + |w|), "(")
}
function CallCount(s: string, i: nat): nat
  requires i <= |s|
  decreases |s| - i
{
  if i == |s| then 0 else (if CallAt(s, i, "transferFrom") || CallAt(s, i, "safeTransfer") then 1 else 0) + CallCount(s, i + 1)
}
predicate {:opaque} Paired(s: string)
{
  CallCount(s, 0) >= 2 && exists i | 0 <= i < |s| :: CallAt(s, i, "require")
}
predicate PayableAt(s: string, i: int)
{
  At(s, i, "payable") && (i == 0 || !Word(s[i - 1])) && (i + 7 == |s| || !Word(s[i + 7]))
}
predicate {:opaque} UsesMsg(s: string)
{
  (exists i | 0 <= i < |s| :: PayableAt(s, i)) || Contains(s, "msg.value")
}
predicate FinalAt(s: string, i: int)
{
  AtCi(s, i, "event") &&
  var j := WsEnd(s, i + 5);
  var k := WordEnd(s, j);
  j > i + 5 && At(s, WsEnd(s, k), "(") &&
  exists q | j <= q < k :: AtCi(s, q, "settled") || AtCi(s, q, "finalized") || AtCi(s, q, "settlement")
}
predicate {:opaque} Finality(s: string) { exists i | 0 <= i < |s| :: FinalAt(s, i) }
// end index of a transfer-named function header starting at i, or 0 when none starts there
function BlockEnd(s: string, i: nat): (r: nat)
  requires i <= |s|
  ensures r == 0 || i < r <= |s|
{
  if !At(s, i, "function") then 0 else
  var j := WsEnd(s, i + 8);
  var k := WordEnd(s, j);
  var p := WsEnd(s, k);
  if !(j > i + 8 && At(s, p, "(") && exists q | j <= q < k :: (s[q] == 'T' || s[q] == 't') && At(s, q + 1, "ransfer")) then 0 else
  var c := Find(s, p + 1, ')');
  if c == |s| then 0 else
  var b := Find(s, c + 1, '{');
  if b == |s| then 0 else b + 1
}
predicate Gate(b: string)
{
  exists q | 0 <= q < |b| :: AtCi(b, q, "onlycompliant") || AtCi(b, q, "whennotpaused") || AtCi(b, q, "compliancegate")
}
datatype Tally = Tally(total: nat, gated: nat)
function Blocks(s: string, i: nat): Tally
  requires i <= |s|
  decreases |s| - i
{
  if i == |s| then Tally(0, 0) else
  var e := BlockEnd(s, i);
  if e == 0 then Blocks(s, i + 1) else
  var t := Blocks(s, e);
  Tally(t.total + 1, t.gated + (if Gate(s[i..e]) then 1 else 0))
}
predicate {:opaque} HasTransferFns(s: string) { Blocks(s, 0).total > 0 }
predicate {:opaque} AllGated(s: string) { var t := Blocks(s, 0); t.total > 0 && t.gated == t.total }
predicate LoopAt(s: string, i: int)
{
  At(s, i, "for") &&
  var p := WsEnd(s, i + 3);
  At(s, p, "(") &&
  var c := Find(s, p + 1, ')');
  c < |s| && exists q | p < q < c :: s[q] == '<' && var j := WsEnd(s, q + 1); var k := WordEnd(s, j); k > j && At(s, k, ".length")
}
predicate BoundAt(s: string, i: int)
{
  AtCi(s, i, "require") &&
  var p := WsEnd(s, i + 7);
  At(s, p, "(") &&
  var c := Find(s, p + 1, ')');
  exists q | p < q < c :: AtCi(s, q, "<=") && var j := WsEnd(s, q + 2); var k := WordEnd(s, j); exists m | j <= m < k :: AtCi(s, m, "max")
}
predicate {:opaque} Unbounded(s: string)
{
  (exists i | 0 <= i < |s| :: LoopAt(s, i)) && !(exists i | 0 <= i < |s| :: BoundAt(s, i))
}
predicate {:opaque} Upgradeable(s: string)
{
  Contains(s, "delegatecall") || Contains(s, "UUPSUpgradeable") || Contains(s, "TransparentUpgradeableProxy")
}
predicate {:opaque} Discloses(s: string)
{
  exists i | 0 <= i < |s| :: At(s, i, "//") && AtCi(s, WsEnd(s, i + 2), "upgradeable:")
}

// ---- inputs ----
predicate IsAbi(pp: JVal) { Get(pp, "artifact_kind") == VStr("abi") }
function Src(pp: JVal): string
{
  var v := Get(pp, "source");
  if v.VUndef? || v.VNull? then "" else ToStr(v)
}
// Array.isArray(parsed) ? parsed : []
function Items(pp: JVal, parsed: JVal): seq<JVal>
{
  var v := Get(pp, "source");
  var p := if v.VStr? then parsed else v;
  if p.VArr? then p.items else []
}
predicate TransferName(f: JVal)
{
  var n := Get(f, "name");
  Truthy(n) && var t := ToStr(n); exists i | 0 <= i < |t| :: AtCi(t, i, "transfer")
}
predicate FinalName(e: JVal)
{
  var n := Get(e, "name");
  Truthy(n) && var t := ToStr(n); exists i | 0 <= i < |t| :: AtCi(t, i, "settled") || AtCi(t, i, "finalized") || AtCi(t, i, "settlement")
}
predicate IsFunction(f: JVal) { Get(f, "type") == VStr("function") }
function {:opaque} TransferCount(a: seq<JVal>): nat
{
  if |a| == 0 then 0 else (if IsFunction(a[0]) && TransferName(a[0]) then 1 else 0) + TransferCount(a[1..])
}
function {:opaque} PayableCount(a: seq<JVal>): nat
{
  if |a| == 0 then 0 else (if IsFunction(a[0]) && Get(a[0], "stateMutability") == VStr("payable") then 1 else 0) + PayableCount(a[1..])
}
predicate {:opaque} AbiFinality(a: seq<JVal>)
{
  exists i | 0 <= i < |a| :: Get(a[i], "type") == VStr("event") && FinalName(a[i])
}

// ---- output text ----
function Ids(f: seq<Finding>): seq<string> { seq(|f|, i requires 0 <= i < |f| => f[i].id) }
function Severities(f: seq<Finding>): seq<string> { seq(|f|, i requires 0 <= i < |f| => f[i].severity) }
function Loci(f: seq<Finding>): seq<string> { seq(|f|, i requires 0 <= i < |f| => f[i].locus) }
function Texts(f: seq<Finding>): seq<string> { seq(|f|, i requires 0 <= i < |f| => f[i].rationale) }
function SevName(c: int): string { if c == 1 then "warn" else if c == 2 then "fail" else "pass" }
function {:opaque} LociFor(abi: bool): (r: seq<string>)
  ensures |r| == 6
{
  if abi then ["abi.functions", "abi.functions[].stateMutability", "abi.events", "abi.functions", "abi.functions", "abi"]
  else ["contract body", "function modifiers/body", "event declarations", "transfer function signatures", "loop bounds", "upgradeability pattern"]
}
function {:opaque} SolTexts(s1: int, s2: int, s3: int, s4: int, s5: int, s6: int, upgradeable: bool): (r: seq<string>)
  ensures |r| == 6
{
  [
    if s1 == 0 then "Two or more paired transfer calls guarded by require(...) found (atomic PvP/DvP heuristic)." else "Could not find two paired transfer calls guarded by a require(...) revert; atomic paired-or-revert settlement not evidenced.",
    if s2 == 2 then "Contract declares payable functions or reads msg.value; native-token settlement dependence found." else "No payable functions or msg.value reads; settlement does not depend on the native token.",
    if s3 == 0 then "A Settled/Finalized/Settlement-named event declaration is present." else "No event whose name matches Settled/Finalized/Settlement was found.",
    if s4 == 1 then "No transfer-named function found to check for a compliance-gate modifier." else if s4 == 0 then "Every transfer-named function carries a compliance-gate modifier (onlyCompliant/whenNotPaused/complianceGate)." else "At least one transfer-named function is missing a compliance-gate modifier.",
    if s5 == 1 then "A loop iterates to a dynamic array length with no adjacent MAX-bound require(...); potential unbounded participant-set loop." else "No unbounded participant-set loop pattern detected.",
    if !upgradeable then "No upgradeable-proxy pattern (delegatecall/UUPS/TransparentUpgradeableProxy) detected." else if s6 == 0 then "Upgradeable-proxy pattern detected and explicitly disclosed via a \"// UPGRADEABLE:\" comment." else "Upgradeable-proxy pattern detected with no adjacent \"// UPGRADEABLE:\" disclosure comment."
  ]
}
function {:opaque} AbiTexts(s1: int, s2: int, s3: int, payable: nat): (r: seq<string>)
  ensures |r| == 6
{
  [
    if s1 == 1 then "ABI declares transfer-named function(s); paired-or-revert atomicity cannot be confirmed from ABI shape alone." else "ABI declares no transfer-named function.",
    if s2 == 2 then NatStr(payable) + " function(s) are payable; native-token settlement dependence found." else "No payable functions in the ABI.",
    if s3 == 0 then "A Settled/Finalized/Settlement-named event is declared in the ABI." else "No Settled/Finalized/Settlement-named event declared in the ABI.",
    "Compliance-gate modifiers are Solidity-source-level constructs and cannot be checked from an ABI fragment alone.",
    "Loop-bound heuristics require source; not checkable from an ABI fragment alone.",
    "Upgradeability disclosure requires source; not checkable from an ABI fragment alone."
  ]
}

method TwinCompute(pp: JVal, parsed: JVal) returns (o: Out)
  // SPEC S1
  ensures !IsAbi(pp) ==> o.s1 == (if Paired(Src(pp)) then 0 else 2)
  // SPEC S2
  ensures !IsAbi(pp) ==> o.s2 == (if UsesMsg(Src(pp)) then 2 else 0)
  // SPEC S3
  ensures !IsAbi(pp) ==> o.s3 == (if Finality(Src(pp)) then 0 else 2)
  // SPEC S4
  ensures !IsAbi(pp) ==> o.s4 == (if !HasTransferFns(Src(pp)) then 1 else (if AllGated(Src(pp)) then 0 else 2))
  // SPEC S5
  ensures !IsAbi(pp) ==> o.s5 == (if Unbounded(Src(pp)) then 1 else 0)
  // SPEC S6
  ensures !IsAbi(pp) ==> o.s6 == (if !Upgradeable(Src(pp)) then 0 else (if Discloses(Src(pp)) then 0 else 1))
  // SPEC S7
  ensures IsAbi(pp) ==> o.s1 == (if TransferCount(Items(pp, parsed)) >= 1 then 1 else 2)
  // SPEC S8
  ensures IsAbi(pp) ==> o.s2 == (if PayableCount(Items(pp, parsed)) > 0 then 2 else 0)
  // SPEC S9
  ensures IsAbi(pp) ==> o.s3 == (if AbiFinality(Items(pp, parsed)) then 0 else 2)
  // SPEC S10
  ensures IsAbi(pp) ==> o.s4 == 1
  // SPEC S11
  ensures IsAbi(pp) ==> o.s5 == 1
  // SPEC S12
  ensures IsAbi(pp) ==> o.s6 == 1
  // SPEC S13
  ensures o.failCount == (if o.s1 == 2 then 1 else 0) + (if o.s2 == 2 then 1 else 0) + (if o.s3 == 2 then 1 else 0) + (if o.s4 == 2 then 1 else 0) + (if o.s5 == 2 then 1 else 0) + (if o.s6 == 2 then 1 else 0)
  // SPEC S14
  ensures o.warnCount == (if o.s1 == 1 then 1 else 0) + (if o.s2 == 1 then 1 else 0) + (if o.s3 == 1 then 1 else 0) + (if o.s4 == 1 then 1 else 0) + (if o.s5 == 1 then 1 else 0) + (if o.s6 == 1 then 1 else 0)
  // SPEC S15
  ensures o.overall == (if o.failCount > 0 then 2 else (if o.warnCount > 0 then 1 else 0))
  ensures o.verdict == (if o.overall == 2 then "fail" else if o.overall == 1 then "warn" else "pass")
  ensures o.artifactKind == (if IsAbi(pp) then "abi" else "solidity")
  ensures o.profile == (if Truthy(Get(pp, "ruleset_profile")) then Get(pp, "ruleset_profile") else VStr("sli-besu-settlement-v1"))
  ensures Ids(o.findings) == ["R1", "R2", "R3", "R4", "R5", "R6"]
  ensures Severities(o.findings) == [SevName(o.s1), SevName(o.s2), SevName(o.s3), SevName(o.s4), SevName(o.s5), SevName(o.s6)]
  ensures Loci(o.findings) == LociFor(IsAbi(pp))
  ensures !IsAbi(pp) ==> Texts(o.findings) == SolTexts(o.s1, o.s2, o.s3, o.s4, o.s5, o.s6, Upgradeable(Src(pp)))
  ensures IsAbi(pp) ==> Texts(o.findings) == AbiTexts(o.s1, o.s2, o.s3, PayableCount(Items(pp, parsed)))
  ensures |o.inv| == |o.findings| && forall i | 0 <= i < |o.inv| :: o.inv[i].key == o.findings[i].id && (o.inv[i].pass <==> o.findings[i].severity == "pass")
{
  var abi := IsAbi(pp);
  var kind := if abi then "abi" else "solidity";
  var v1: int; var v2: int; var v3: int; var v4: int; var v5: int; var v6: int;
  var texts: seq<string>;
  if abi {
    var a := Items(pp, parsed);
    var payable := PayableCount(a);
    v1 := if TransferCount(a) >= 1 then 1 else 2;
    v2 := if payable > 0 then 2 else 0;
    v3 := if AbiFinality(a) then 0 else 2;
    v4 := 1;
    v5 := 1;
    v6 := 1;
    texts := AbiTexts(v1, v2, v3, payable);
  } else {
    var s := Src(pp);
    var up := Upgradeable(s);
    v1 := if Paired(s) then 0 else 2;
    v2 := if UsesMsg(s) then 2 else 0;
    v3 := if Finality(s) then 0 else 2;
    v4 := if !HasTransferFns(s) then 1 else (if AllGated(s) then 0 else 2);
    v5 := if Unbounded(s) then 1 else 0;
    v6 := if !up then 0 else (if Discloses(s) then 0 else 1);
    texts := SolTexts(v1, v2, v3, v4, v5, v6, up);
  }
  var fc: int := (if v1 == 2 then 1 else 0) + (if v2 == 2 then 1 else 0) + (if v3 == 2 then 1 else 0) + (if v4 == 2 then 1 else 0) + (if v5 == 2 then 1 else 0) + (if v6 == 2 then 1 else 0);
  var wc: int := (if v1 == 1 then 1 else 0) + (if v2 == 1 then 1 else 0) + (if v3 == 1 then 1 else 0) + (if v4 == 1 then 1 else 0) + (if v5 == 1 then 1 else 0) + (if v6 == 1 then 1 else 0);
  var ov: int := if fc > 0 then 2 else (if wc > 0 then 1 else 0);
  var loci := LociFor(abi);
  var f := [
    Finding("R1", SevName(v1), loci[0], texts[0]), Finding("R2", SevName(v2), loci[1], texts[1]), Finding("R3", SevName(v3), loci[2], texts[2]),
    Finding("R4", SevName(v4), loci[3], texts[3]), Finding("R5", SevName(v5), loci[4], texts[4]), Finding("R6", SevName(v6), loci[5], texts[5])];
  var inv := seq(|f|, i requires 0 <= i < |f| => Inv(f[i].id, f[i].severity == "pass"));
  var given := Get(pp, "ruleset_profile");
  var profile := if Truthy(given) then given else VStr("sli-besu-settlement-v1");
  o := Out(v1, v2, v3, v4, v5, v6, ov, fc, wc, kind, profile, f, inv, SevName(ov));
}

method TwinComputeFull(pp: JVal, parsed: JVal) returns (o: Out)
{
  o := TwinCompute(pp, parsed);
}

lemma CountsNonneg(s1: int, s2: int, s3: int, s4: int, s5: int, s6: int, fc: int, wc: int)
  requires fc == (if s1 == 2 then 1 else 0) + (if s2 == 2 then 1 else 0) + (if s3 == 2 then 1 else 0) + (if s4 == 2 then 1 else 0) + (if s5 == 2 then 1 else 0) + (if s6 == 2 then 1 else 0)
  requires wc == (if s1 == 1 then 1 else 0) + (if s2 == 1 then 1 else 0) + (if s3 == 1 then 1 else 0) + (if s4 == 1 then 1 else 0) + (if s5 == 1 then 1 else 0) + (if s6 == 1 then 1 else 0)
  ensures fc >= 0 && wc >= 0
{
}

// a nullish array element joins as the empty string, as in String([..])
lemma ArrayNameWitness()
  ensures ToStr(VArr([VBool(true), VNull])) == "true,"
{
  var a := [VBool(true), VNull];
  assert a[1..] == [VNull];
  assert Join([VNull]) == "";
  assert Join(a) == "true,";
}

method AssertSpec(pp: JVal, parsed: JVal)
{
  var o := TwinCompute(pp, parsed);
  assert !IsAbi(pp) ==> o.s1 == (if Paired(Src(pp)) then 0 else 2);
  assert !IsAbi(pp) ==> o.s2 == (if UsesMsg(Src(pp)) then 2 else 0);
  assert !IsAbi(pp) ==> o.s3 == (if Finality(Src(pp)) then 0 else 2);
  assert !IsAbi(pp) ==> o.s4 == (if !HasTransferFns(Src(pp)) then 1 else (if AllGated(Src(pp)) then 0 else 2));
  assert !IsAbi(pp) ==> o.s5 == (if Unbounded(Src(pp)) then 1 else 0);
  assert !IsAbi(pp) ==> o.s6 == (if !Upgradeable(Src(pp)) then 0 else (if Discloses(Src(pp)) then 0 else 1));
  assert IsAbi(pp) ==> o.s1 == (if TransferCount(Items(pp, parsed)) >= 1 then 1 else 2);
  assert IsAbi(pp) ==> o.s2 == (if PayableCount(Items(pp, parsed)) > 0 then 2 else 0);
  assert IsAbi(pp) ==> o.s3 == (if AbiFinality(Items(pp, parsed)) then 0 else 2);
  assert IsAbi(pp) ==> o.s4 == 1;
  assert IsAbi(pp) ==> o.s5 == 1;
  assert IsAbi(pp) ==> o.s6 == 1;
  assert o.failCount == (if o.s1 == 2 then 1 else 0) + (if o.s2 == 2 then 1 else 0) + (if o.s3 == 2 then 1 else 0) + (if o.s4 == 2 then 1 else 0) + (if o.s5 == 2 then 1 else 0) + (if o.s6 == 2 then 1 else 0);
  assert o.warnCount == (if o.s1 == 1 then 1 else 0) + (if o.s2 == 1 then 1 else 0) + (if o.s3 == 1 then 1 else 0) + (if o.s4 == 1 then 1 else 0) + (if o.s5 == 1 then 1 else 0) + (if o.s6 == 1 then 1 else 0);
  assert o.overall == (if o.failCount > 0 then 2 else (if o.warnCount > 0 then 1 else 0));
  assert o.verdict == (if o.overall == 2 then "fail" else if o.overall == 1 then "warn" else "pass");
  assert o.artifactKind == (if IsAbi(pp) then "abi" else "solidity");
  assert o.profile == (if Truthy(Get(pp, "ruleset_profile")) then Get(pp, "ruleset_profile") else VStr("sli-besu-settlement-v1"));
  assert Ids(o.findings) == ["R1", "R2", "R3", "R4", "R5", "R6"];
  assert Severities(o.findings) == [SevName(o.s1), SevName(o.s2), SevName(o.s3), SevName(o.s4), SevName(o.s5), SevName(o.s6)];
  assert Loci(o.findings) == LociFor(IsAbi(pp));
  assert !IsAbi(pp) ==> Texts(o.findings) == SolTexts(o.s1, o.s2, o.s3, o.s4, o.s5, o.s6, Upgradeable(Src(pp)));
  assert IsAbi(pp) ==> Texts(o.findings) == AbiTexts(o.s1, o.s2, o.s3, PayableCount(Items(pp, parsed)));
  assert |o.inv| == |o.findings| && forall i | 0 <= i < |o.inv| :: o.inv[i].key == o.findings[i].id && (o.inv[i].pass <==> o.findings[i].severity == "pass");
}
