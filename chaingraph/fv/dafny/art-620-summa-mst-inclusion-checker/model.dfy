// Dafny formal model of art-620-summa-mst-inclusion-checker (compute).
// Commit: 2148e81ac52eb0642362492cc8ee140a9c1f5367
// Hash abstraction: SHA-256 is passed as a function parameter `sha256: string -> string`
// to TwinCompute rather than modeled internally.

datatype Val =
  | Missing
  | Null
  | Bool(b: bool)
  | Num(s: string)
  | Str(s: string)
  | Arr(s: string)
  | Obj(s: string)
  | Other(s: string)

datatype StepIn = StepIn(
  isNullOrUndef: bool,
  side: Val,
  sibling_hash: Val,
  sibling_sum: Val
)

datatype PpIn = PpIn(
  rootVal: Val,
  rootHash: Val,
  rootSum: Val,
  proofVal: Val,
  leafId: Val,
  leafBalance: Val,
  pathIsArr: bool,
  path: seq<StepIn>,
  maxBalance: Val
)

datatype OptStr = OSNull | OSStr(s: string)
datatype OptInt = OINone | OISome(z: int)
datatype RootOut = RootOut(hash: string, sum: OptStr)
datatype OptRoot = ORNone | ORSome(r: RootOut)
datatype LeafOut = LeafOut(id: OptStr, balance: OptStr)

datatype Out = Out(
  verdict: string,
  reason: OptStr,
  computed_root: OptRoot,
  declared_root: RootOut,
  leaf: LeafOut,
  path_length: int,
  max_balance_used: string,
  missing_required_fields: seq<string>,
  residual_limitation_note: string,
  verify_only_note: string,
  compliance_flags: seq<string>
)

// Constants matching the kernel
const MAX_PATH_DEPTH: int := 64
const MAX_LEAF_ID_LEN: int := 128
const DEFAULT_MAX_BALANCE: string := "1000000000000000000"

const RESIDUAL_LIMITATION_NOTE: string :=
  "This checks inclusion and local range-consistency of the ONE leaf and its proof path only. It does not and cannot prove every other leaf in the tree obeyed the same range check — only the tree operator's own construction process (or a full ZK proof over the whole tree, which this tool does not implement) can guarantee that globally. This is never a statement that the reserve is solvent."

const VERIFY_ONLY_NOTE: string :=
  "Verify-only: this tool reports \"this leaf's inclusion in the published tree is verified\" or \"verification failed: <reason>\" — never \"reserves are sufficient\", \"solvent\", or an audit opinion."

// ── String & hex helpers ────────────────────────────────────────────────

predicate IsWhitespaceChar(c: char)
{
  var n := c as int;
  n == 0x20 || n == 0x09 || n == 0x0a || n == 0x0b || n == 0x0c || n == 0x0d || n == 0xa0 || n == 0xfeff || (0x2000 <= n <= 0x200a) || n == 0x2028 || n == 0x2029 || n == 0x202f || n == 0x205f || n == 0x3000
}

predicate HasNonWhitespace(s: string)
{
  exists i :: 0 <= i < |s| && !IsWhitespaceChar(s[i])
}

predicate IsRequiredPresent(v: Val)
{
  match v
  case Missing => false
  case Null => false
  case Str(s) => HasNonWhitespace(s)
  case _ => true
}

function ValToStringOrEmpty(v: Val): string
{
  match v
  case Missing => ""
  case Null => ""
  case Bool(b) => if b then "true" else "false"
  case Num(s) => s
  case Str(s) => s
  case Arr(s) => s
  case Obj(s) => s
  case Other(s) => s
}

function ValToOptStr(v: Val): OptStr
{
  match v
  case Missing => OSNull
  case Null => OSNull
  case Bool(b) => OSStr(if b then "true" else "false")
  case Num(s) => OSStr(s)
  case Str(s) => OSStr(s)
  case Arr(s) => OSStr(s)
  case Obj(s) => OSStr(s)
  case Other(s) => OSStr(s)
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

function StripHexPrefixStr(raw: string): string
{
  var low := ToLower(raw);
  if |low| >= 7 && low[..7] == "sha256:" then low[7..]
  else if |low| >= 2 && low[..2] == "0x" then low[2..]
  else low
}

function StripHexPrefix(v: Val): string
{
  StripHexPrefixStr(ValToStringOrEmpty(v))
}

predicate IsHexChar(c: char)
{
  ('0' <= c <= '9') || ('a' <= c <= 'f') || ('A' <= c <= 'F')
}

predicate IsHexStr(s: string)
{
  |s| > 0 && forall i :: 0 <= i < |s| ==> IsHexChar(s[i])
}

predicate IsHexVal(v: Val)
{
  v.Str? && IsHexStr(v.s)
}

predicate IsDigit(c: char)
{
  '0' <= c <= '9'
}

predicate IsAllDigits(s: string)
{
  |s| > 0 && forall i :: 0 <= i < |s| ==> IsDigit(s[i])
}

function ParseNatDigits(s: string): nat
  requires IsAllDigits(s)
  decreases |s|
{
  if |s| == 1 then (s[0] as int) - ('0' as int)
  else ParseNatDigits(s[..|s|-1]) * 10 + ((s[|s|-1] as int) - ('0' as int))
}

function ParseDecimalStr(s: string): OptInt
{
  if |s| >= 2 && s[0] == '-' && IsAllDigits(s[1..]) then
    OISome(-(ParseNatDigits(s[1..]) as int))
  else if IsAllDigits(s) then
    OISome(ParseNatDigits(s))
  else
    OINone
}

function ParseDecimalVal(v: Val): OptInt
{
  match v
  case Str(s) => ParseDecimalStr(s)
  case Num(s) => ParseDecimalStr(s)
  case _ => OINone
}

function NatToStr(n: nat): string
  decreases n
{
  var d: char := (('0' as int) + (n % 10)) as char;
  if n < 10 then [d]
  else NatToStr(n / 10) + [d]
}

function IntToStr(z: int): string
{
  if z < 0 then "-" + NatToStr(-z)
  else NatToStr(z)
}


datatype PathCheck =
  | PCOk
  | PCErr(msg: string)

function CheckPathSteps(path: seq<StepIn>, i: nat): PathCheck
  requires i <= |path|
  ensures CheckPathSteps(path, i).PCOk? <==> (forall k :: i <= k < |path| ==> StepWellFormed(path[k]))
  decreases |path| - i
{
  if i == |path| then PCOk
  else
    var st := path[i];
    if st.isNullOrUndef || (st.side != Str("left") && st.side != Str("right")) then
      PCErr("malformed_proof: path step missing a valid side (left|right)")
    else if !IsHexVal(st.sibling_hash) then
      PCErr("malformed_proof: path step sibling_hash missing or malformed")
    else if ParseDecimalVal(st.sibling_sum).OINone? then
      PCErr("malformed_proof: path step sibling_sum must be a decimal-string BigInt")
    else
      CheckPathSteps(path, i + 1)
}

predicate StepWellFormed(st: StepIn)
{
  !st.isNullOrUndef &&
  (st.side == Str("left") || st.side == Str("right")) &&
  IsHexVal(st.sibling_hash) &&
  ParseDecimalVal(st.sibling_sum).OISome?
}

predicate AllStepsWellFormed(path: seq<StepIn>)
{
  forall i :: 0 <= i < |path| ==> StepWellFormed(path[i])
}

lemma CheckPathStepsOkIffWellFormed(path: seq<StepIn>, i: nat)
  requires i <= |path|
  ensures CheckPathSteps(path, i).PCOk? <==> (forall k :: i <= k < |path| ==> StepWellFormed(path[k]))
  decreases |path| - i
{
  if i < |path| {
    if StepWellFormed(path[i]) {
      CheckPathStepsOkIffWellFormed(path, i + 1);
    }
  }
}

// ── MST hashing & forward walk (implementation) ─────────────────────────

function LeafHash(id: string, balStr: string, sha256: string -> string): string
{
  sha256(id + "|" + balStr)
}

function MiddleHash(sumStr: string, hLeft: string, hRight: string, sha256: string -> string): string
{
  sha256(sumStr + "|" + hLeft + "|" + hRight)
}

datatype WalkRes =
  | WalkErr(reason: string)
  | WalkOk(hash: string, sum: int)

function WalkPath(
  path: seq<StepIn>,
  i: nat,
  curHash: string,
  curSum: int,
  maxBal: int,
  sha256: string -> string
): WalkRes
  requires i <= |path|
  requires forall k :: i <= k < |path| ==> StepWellFormed(path[k])
  decreases |path| - i
{
  if i == |path| then
    WalkOk(curHash, curSum)
  else
    var idx := i + 1;
    var st := path[i];
    assert StepWellFormed(st);
    var sibHash := StripHexPrefix(st.sibling_hash);
    var sibSum := ParseDecimalVal(st.sibling_sum).z;
    if sibSum < 0 then
      WalkErr("negative_balance_at_path_index_" + NatToStr(idx))
    else if sibSum > maxBal then
      WalkErr("balance_exceeds_max_balance_at_path_index_" + NatToStr(idx))
    else
      var combinedSum := curSum + sibSum;
      var combinedHash :=
        if st.side == Str("left") then
          MiddleHash(IntToStr(combinedSum), sibHash, curHash, sha256)
        else
          MiddleHash(IntToStr(combinedSum), curHash, sibHash, sha256);
      if combinedSum > maxBal then
        WalkErr("balance_exceeds_max_balance_at_path_index_" + NatToStr(idx))
      else
        WalkPath(path, i + 1, combinedHash, combinedSum, maxBal, sha256)
}


function SpecSibSum(st: StepIn): int
  requires StepWellFormed(st)
{
  ParseDecimalVal(st.sibling_sum).z
}

function SpecPrefixSum(leafBal: int, path: seq<StepIn>, k: nat): int
  requires k <= |path|
  requires AllStepsWellFormed(path)
  decreases k
{
  if k == 0 then leafBal
  else SpecPrefixSum(leafBal, path, k - 1) + SpecSibSum(path[k - 1])
}

function SpecHashAt(leafId: string, leafBalStr: string, leafBal: int, path: seq<StepIn>, k: nat, sha256: string -> string): string
  requires k <= |path|
  requires AllStepsWellFormed(path)
  decreases k
{
  if k == 0 then
    sha256(leafId + "|" + leafBalStr)
  else
    var prevHash := SpecHashAt(leafId, leafBalStr, leafBal, path, k - 1, sha256);
    var st := path[k - 1];
    var sibHash := StripHexPrefix(st.sibling_hash);
    var newSum := SpecPrefixSum(leafBal, path, k);
    if st.side == Str("left") then
      sha256(IntToStr(newSum) + "|" + sibHash + "|" + prevHash)
    else
      sha256(IntToStr(newSum) + "|" + prevHash + "|" + sibHash)
}

predicate SpecStepRangeOk(leafBal: int, path: seq<StepIn>, maxBal: int, k: nat)
  requires k < |path|
  requires AllStepsWellFormed(path)
{
  0 <= SpecSibSum(path[k]) <= maxBal &&
  SpecPrefixSum(leafBal, path, k + 1) <= maxBal
}

predicate SpecAllStepsRangeOk(leafBal: int, path: seq<StepIn>, maxBal: int)
  requires AllStepsWellFormed(path)
{
  forall k :: 0 <= k < |path| ==> SpecStepRangeOk(leafBal, path, maxBal, k)
}

function SpecFirstBadStep(leafBal: int, path: seq<StepIn>, maxBal: int, k: nat): int
  requires k <= |path|
  requires AllStepsWellFormed(path)
  ensures SpecFirstBadStep(leafBal, path, maxBal, k) == -1 || (k <= SpecFirstBadStep(leafBal, path, maxBal, k) < |path|)
  ensures (SpecFirstBadStep(leafBal, path, maxBal, k) == -1) <==> (forall j :: k <= j < |path| ==> SpecStepRangeOk(leafBal, path, maxBal, j))
  decreases |path| - k
{
  if k == |path| then -1
  else if !SpecStepRangeOk(leafBal, path, maxBal, k) then k
  else SpecFirstBadStep(leafBal, path, maxBal, k + 1)
}

lemma WalkPathMatchesSpec(
  leafId: string,
  leafBalStr: string,
  leafBal: int,
  path: seq<StepIn>,
  i: nat,
  maxBal: int,
  sha256: string -> string
)
  requires i <= |path|
  requires AllStepsWellFormed(path)
  ensures WalkPath(path, i, SpecHashAt(leafId, leafBalStr, leafBal, path, i, sha256), SpecPrefixSum(leafBal, path, i), maxBal, sha256).WalkOk?
      <==> (forall k :: i <= k < |path| ==> SpecStepRangeOk(leafBal, path, maxBal, k))
  ensures WalkPath(path, i, SpecHashAt(leafId, leafBalStr, leafBal, path, i, sha256), SpecPrefixSum(leafBal, path, i), maxBal, sha256).WalkOk? ==>
      WalkPath(path, i, SpecHashAt(leafId, leafBalStr, leafBal, path, i, sha256), SpecPrefixSum(leafBal, path, i), maxBal, sha256)
        == WalkOk(SpecHashAt(leafId, leafBalStr, leafBal, path, |path|, sha256), SpecPrefixSum(leafBal, path, |path|))
  ensures WalkPath(path, i, SpecHashAt(leafId, leafBalStr, leafBal, path, i, sha256), SpecPrefixSum(leafBal, path, i), maxBal, sha256).WalkErr? ==>
      var b := SpecFirstBadStep(leafBal, path, maxBal, i);
      i <= b < |path| &&
      WalkPath(path, i, SpecHashAt(leafId, leafBalStr, leafBal, path, i, sha256), SpecPrefixSum(leafBal, path, i), maxBal, sha256).reason ==
        (if SpecSibSum(path[b]) < 0 then "negative_balance_at_path_index_" + NatToStr(b + 1)
         else "balance_exceeds_max_balance_at_path_index_" + NatToStr(b + 1))
  decreases |path| - i
{
  if i < |path| {
    var st := path[i];
    var sibSum := SpecSibSum(st);
    var curSum := SpecPrefixSum(leafBal, path, i);
    var nextSum := curSum + sibSum;
    assert nextSum == SpecPrefixSum(leafBal, path, i + 1);
    if sibSum >= 0 && sibSum <= maxBal && nextSum <= maxBal {
      assert SpecStepRangeOk(leafBal, path, maxBal, i);
      WalkPathMatchesSpec(leafId, leafBalStr, leafBal, path, i + 1, maxBal, sha256);
    } else {
      assert !SpecStepRangeOk(leafBal, path, maxBal, i);
      assert SpecFirstBadStep(leafBal, path, maxBal, i) == i;
    }
  }
}


function SpecMissingRequired(pp: PpIn): seq<string>
{
  (if !IsRequiredPresent(pp.rootVal) then ["root"] else []) +
  (if !IsRequiredPresent(pp.proofVal) then ["proof"] else [])
}

function SpecMaxBalStr(pp: PpIn): string
{
  if pp.maxBalance.Str? then pp.maxBalance.s else DEFAULT_MAX_BALANCE
}

function SpecEffectivePath(pp: PpIn): seq<StepIn>
{
  if pp.pathIsArr then pp.path else []
}

predicate SpecInputsValid(pp: PpIn)
{
  |SpecMissingRequired(pp)| == 0 &&
  ParseDecimalStr(SpecMaxBalStr(pp)).OISome? &&
  ParseDecimalStr(SpecMaxBalStr(pp)).z >= 0 &&
  |SpecEffectivePath(pp)| <= 64 &&
  IsHexVal(pp.leafId) &&
  |pp.leafId.s| <= 128 &&
  ParseDecimalVal(pp.leafBalance).OISome? &&
  IsHexStr(StripHexPrefix(pp.rootHash)) &&
  ParseDecimalVal(pp.rootSum).OISome? &&
  AllStepsWellFormed(SpecEffectivePath(pp))
}

predicate SpecRangeValid(pp: PpIn)
  requires SpecInputsValid(pp)
{
  var maxBal := ParseDecimalStr(SpecMaxBalStr(pp)).z;
  var leafBal := ParseDecimalVal(pp.leafBalance).z;
  0 <= leafBal <= maxBal &&
  SpecAllStepsRangeOk(leafBal, SpecEffectivePath(pp), maxBal)
}

predicate SpecAllValidAndMatching(pp: PpIn, sha256: string -> string)
{
  SpecInputsValid(pp) &&
  SpecRangeValid(pp) &&
  SpecHashAt(
    pp.leafId.s,
    ValToStringOrEmpty(pp.leafBalance),
    ParseDecimalVal(pp.leafBalance).z,
    SpecEffectivePath(pp),
    |SpecEffectivePath(pp)|,
    sha256
  ) == StripHexPrefix(pp.rootHash) &&
  SpecPrefixSum(
    ParseDecimalVal(pp.leafBalance).z,
    SpecEffectivePath(pp),
    |SpecEffectivePath(pp)|
  ) == ParseDecimalVal(pp.rootSum).z
}

function SpecExpectedReason(pp: PpIn, sha256: string -> string): OptStr
{
  var miss := SpecMissingRequired(pp);
  var effPath := SpecEffectivePath(pp);
  var mb := ParseDecimalStr(SpecMaxBalStr(pp));
  if |miss| == 2 then OSStr("required_input_missing: root, proof")
  else if |miss| == 1 then OSStr("required_input_missing: " + miss[0])
  else if mb.OINone? || mb.z < 0 then OSStr("malformed_proof: max_balance must be a non-negative decimal string")
  else if |effPath| > 64 then OSStr("malformed_proof: path depth " + NatToStr(|effPath|) + " exceeds the 64-level bound")
  else if !IsHexVal(pp.leafId) || |pp.leafId.s| > 128 then OSStr("malformed_proof: leaf.id must be an opaque hex identifier")
  else if ParseDecimalVal(pp.leafBalance).OINone? then OSStr("malformed_proof: leaf.balance must be a decimal-string BigInt")
  else if !IsHexStr(StripHexPrefix(pp.rootHash)) || ParseDecimalVal(pp.rootSum).OINone? then OSStr("malformed_proof: root.hash/root.sum missing or malformed")
  else if CheckPathSteps(effPath, 0).PCErr? then OSStr(CheckPathSteps(effPath, 0).msg)
  else
    assert AllStepsWellFormed(effPath);
    var leafBal := ParseDecimalVal(pp.leafBalance).z;
    if leafBal < 0 then OSStr("negative_balance_at_path_index_0")
    else if leafBal > mb.z then OSStr("balance_exceeds_max_balance_at_path_index_0")
    else
      var bad := SpecFirstBadStep(leafBal, effPath, mb.z, 0);
      if bad >= 0 then
        if SpecSibSum(effPath[bad]) < 0 then OSStr("negative_balance_at_path_index_" + NatToStr(bad + 1))
        else OSStr("balance_exceeds_max_balance_at_path_index_" + NatToStr(bad + 1))
      else
        var finalHash := SpecHashAt(pp.leafId.s, ValToStringOrEmpty(pp.leafBalance), leafBal, effPath, |effPath|, sha256);
        var finalSum := SpecPrefixSum(leafBal, effPath, |effPath|);
        if finalHash != StripHexPrefix(pp.rootHash) then OSStr("hash_mismatch")
        else if finalSum != ParseDecimalVal(pp.rootSum).z then OSStr("sum_mismatch")
        else OSNull
}

function JoinComma(xs: seq<string>): string
{
  if |xs| == 0 then ""
  else if |xs| == 1 then xs[0]
  else xs[0] + ", " + JoinComma(xs[1..])
}

// ── Main TwinCompute entry point ────────────────────────────────────────

function Compute(pp: PpIn, sha256: string -> string): Out
{
  var pathIn := if pp.pathIsArr then pp.path else [];
  var maxBalanceStrIn := if pp.maxBalance.Str? then pp.maxBalance.s else DEFAULT_MAX_BALANCE;
  var maxBalance := ParseDecimalStr(maxBalanceStrIn);

  var declRootRaw := RootOut(StripHexPrefix(pp.rootHash), ValToOptStr(pp.rootSum));
  var leafOut := LeafOut(if pp.leafId.Str? then OSStr(pp.leafId.s) else OSNull, ValToOptStr(pp.leafBalance));

  var rootPresent := IsRequiredPresent(pp.rootVal);
  var proofPresent := IsRequiredPresent(pp.proofVal);
  var missing := (if !rootPresent then ["root"] else []) + (if !proofPresent then ["proof"] else []);

  if |missing| > 0 then
    assert missing == SpecMissingRequired(pp);
    assert (|missing| == 1 && JoinComma(missing) == missing[0]) || (|missing| == 2 && "required_input_missing: " + JoinComma(missing) == "required_input_missing: root, proof");
    Out(
      "NOT_VERIFIED",
      OSStr("required_input_missing: " + JoinComma(missing)),
      ORNone, declRootRaw, leafOut, |pathIn|, maxBalanceStrIn, missing,
      RESIDUAL_LIMITATION_NOTE, VERIFY_ONLY_NOTE,
      ["SUMMA_MST_VERIFY_ONLY", "SUMMA_MST_INCLUSION_NOT_VERIFIED"]
    )
  else if maxBalance.OINone? || maxBalance.z < 0 then
    Out(
      "NOT_VERIFIED",
      OSStr("malformed_proof: max_balance must be a non-negative decimal string"),
      ORNone, declRootRaw, leafOut, |pathIn|, maxBalanceStrIn, [],
      RESIDUAL_LIMITATION_NOTE, VERIFY_ONLY_NOTE,
      ["SUMMA_MST_VERIFY_ONLY", "SUMMA_MST_INCLUSION_NOT_VERIFIED"]
    )
  else if |pathIn| > MAX_PATH_DEPTH then
    assert NatToStr(6) == "6" && NatToStr(64) == "64";
    assert "malformed_proof: path depth " + NatToStr(|pathIn|) + " exceeds the " + NatToStr(MAX_PATH_DEPTH) + "-level bound" == "malformed_proof: path depth " + NatToStr(|pathIn|) + " exceeds the 64-level bound";
    Out(
      "NOT_VERIFIED",
      OSStr("malformed_proof: path depth " + NatToStr(|pathIn|) + " exceeds the " + NatToStr(MAX_PATH_DEPTH) + "-level bound"),
      ORNone, declRootRaw, leafOut, |pathIn|, maxBalanceStrIn, [],
      RESIDUAL_LIMITATION_NOTE, VERIFY_ONLY_NOTE,
      ["SUMMA_MST_VERIFY_ONLY", "SUMMA_MST_INCLUSION_NOT_VERIFIED"]
    )
  else if !IsHexVal(pp.leafId) || |pp.leafId.s| > MAX_LEAF_ID_LEN then
    Out(
      "NOT_VERIFIED",
      OSStr("malformed_proof: leaf.id must be an opaque hex identifier"),
      ORNone, declRootRaw, leafOut, |pathIn|, maxBalanceStrIn, [],
      RESIDUAL_LIMITATION_NOTE, VERIFY_ONLY_NOTE,
      ["SUMMA_MST_VERIFY_ONLY", "SUMMA_MST_INCLUSION_NOT_VERIFIED"]
    )
  else
    var leafBalanceOpt := ParseDecimalVal(pp.leafBalance);
    if leafBalanceOpt.OINone? then
      Out(
        "NOT_VERIFIED",
        OSStr("malformed_proof: leaf.balance must be a decimal-string BigInt"),
        ORNone, declRootRaw, leafOut, |pathIn|, maxBalanceStrIn, [],
        RESIDUAL_LIMITATION_NOTE, VERIFY_ONLY_NOTE,
        ["SUMMA_MST_VERIFY_ONLY", "SUMMA_MST_INCLUSION_NOT_VERIFIED"]
      )
    else
      var rootHashDeclared := StripHexPrefix(pp.rootHash);
      var rootSumOpt := ParseDecimalVal(pp.rootSum);
      if !IsHexStr(rootHashDeclared) || rootSumOpt.OINone? then
        Out(
          "NOT_VERIFIED",
          OSStr("malformed_proof: root.hash/root.sum missing or malformed"),
          ORNone, declRootRaw, leafOut, |pathIn|, maxBalanceStrIn, [],
          RESIDUAL_LIMITATION_NOTE, VERIFY_ONLY_NOTE,
          ["SUMMA_MST_VERIFY_ONLY", "SUMMA_MST_INCLUSION_NOT_VERIFIED"]
        )
      else
        var pc := CheckPathSteps(pathIn, 0);
        assert pc.PCOk? <==> AllStepsWellFormed(pathIn) by {
          CheckPathStepsOkIffWellFormed(pathIn, 0);
        }
        if pc.PCErr? then
          Out(
            "NOT_VERIFIED",
            OSStr(pc.msg),
            ORNone, declRootRaw, leafOut, |pathIn|, maxBalanceStrIn, [],
            RESIDUAL_LIMITATION_NOTE, VERIFY_ONLY_NOTE,
            ["SUMMA_MST_VERIFY_ONLY", "SUMMA_MST_INCLUSION_NOT_VERIFIED"]
          )
        else
          var leafBalance := leafBalanceOpt.z;
          var balanceStr := ValToStringOrEmpty(pp.leafBalance);
          if leafBalance < 0 then
            Out(
              "NOT_VERIFIED",
              OSStr("negative_balance_at_path_index_0"),
              ORNone, declRootRaw, leafOut, |pathIn|, maxBalanceStrIn, [],
              RESIDUAL_LIMITATION_NOTE, VERIFY_ONLY_NOTE,
              ["SUMMA_MST_VERIFY_ONLY", "SUMMA_MST_INCLUSION_NOT_VERIFIED"]
            )
          else if leafBalance > maxBalance.z then
            Out(
              "NOT_VERIFIED",
              OSStr("balance_exceeds_max_balance_at_path_index_0"),
              ORNone, declRootRaw, leafOut, |pathIn|, maxBalanceStrIn, [],
              RESIDUAL_LIMITATION_NOTE, VERIFY_ONLY_NOTE,
              ["SUMMA_MST_VERIFY_ONLY", "SUMMA_MST_INCLUSION_NOT_VERIFIED"]
            )
          else
            var startHash := LeafHash(pp.leafId.s, balanceStr, sha256);
            var walk := WalkPath(pathIn, 0, startHash, leafBalance, maxBalance.z, sha256);
            assert walk == WalkPath(pathIn, 0, SpecHashAt(pp.leafId.s, balanceStr, leafBalance, pathIn, 0, sha256), SpecPrefixSum(leafBalance, pathIn, 0), maxBalance.z, sha256);
            assert walk.WalkOk? <==> SpecAllStepsRangeOk(leafBalance, pathIn, maxBalance.z) by {
              WalkPathMatchesSpec(pp.leafId.s, balanceStr, leafBalance, pathIn, 0, maxBalance.z, sha256);
            }
            assert walk.WalkOk? ==> walk == WalkOk(SpecHashAt(pp.leafId.s, balanceStr, leafBalance, pathIn, |pathIn|, sha256), SpecPrefixSum(leafBalance, pathIn, |pathIn|)) by {
              WalkPathMatchesSpec(pp.leafId.s, balanceStr, leafBalance, pathIn, 0, maxBalance.z, sha256);
            }
            assert walk.WalkErr? ==> (
              var b := SpecFirstBadStep(leafBalance, pathIn, maxBalance.z, 0);
              0 <= b < |pathIn| &&
              walk.reason == (if SpecSibSum(pathIn[b]) < 0 then "negative_balance_at_path_index_" + NatToStr(b + 1) else "balance_exceeds_max_balance_at_path_index_" + NatToStr(b + 1))
            ) by {
              WalkPathMatchesSpec(pp.leafId.s, balanceStr, leafBalance, pathIn, 0, maxBalance.z, sha256);
            }
            match walk
            case WalkErr(r) =>
              Out(
                "NOT_VERIFIED",
                OSStr(r),
                ORNone, declRootRaw, leafOut, |pathIn|, maxBalanceStrIn, [],
                RESIDUAL_LIMITATION_NOTE, VERIFY_ONLY_NOTE,
                ["SUMMA_MST_VERIFY_ONLY", "SUMMA_MST_INCLUSION_NOT_VERIFIED"]
              )
            case WalkOk(finalHash, finalSum) =>
              var computedRoot := RootOut(finalHash, OSStr(IntToStr(finalSum)));
              var declaredRoot := RootOut(rootHashDeclared, OSStr(IntToStr(rootSumOpt.z)));
              if finalHash != rootHashDeclared then
                Out(
                  "NOT_VERIFIED",
                  OSStr("hash_mismatch"),
                  ORSome(computedRoot), declaredRoot, leafOut, |pathIn|, maxBalanceStrIn, [],
                  RESIDUAL_LIMITATION_NOTE, VERIFY_ONLY_NOTE,
                  ["SUMMA_MST_VERIFY_ONLY", "SUMMA_MST_INCLUSION_NOT_VERIFIED"]
                )
              else if finalSum != rootSumOpt.z then
                Out(
                  "NOT_VERIFIED",
                  OSStr("sum_mismatch"),
                  ORSome(computedRoot), declaredRoot, leafOut, |pathIn|, maxBalanceStrIn, [],
                  RESIDUAL_LIMITATION_NOTE, VERIFY_ONLY_NOTE,
                  ["SUMMA_MST_VERIFY_ONLY", "SUMMA_MST_INCLUSION_NOT_VERIFIED"]
                )
              else
                Out(
                  "VERIFIED",
                  OSNull,
                  ORSome(computedRoot), declaredRoot, leafOut, |pathIn|, maxBalanceStrIn, [],
                  RESIDUAL_LIMITATION_NOTE, VERIFY_ONLY_NOTE,
                  ["SUMMA_MST_VERIFY_ONLY", "SUMMA_MST_INCLUSION_VERIFIED"]
                )
}

method TwinCompute(pp: PpIn, sha256: string -> string) returns (o: Out)
  ensures o.verdict == (if SpecAllValidAndMatching(pp, sha256) then "VERIFIED" else "NOT_VERIFIED")
  ensures o.reason == SpecExpectedReason(pp, sha256)
  ensures o.computed_root == (if SpecInputsValid(pp) && SpecRangeValid(pp) then ORSome(RootOut(SpecHashAt(pp.leafId.s, ValToStringOrEmpty(pp.leafBalance), ParseDecimalVal(pp.leafBalance).z, SpecEffectivePath(pp), |SpecEffectivePath(pp)|, sha256), OSStr(IntToStr(SpecPrefixSum(ParseDecimalVal(pp.leafBalance).z, SpecEffectivePath(pp), |SpecEffectivePath(pp)|))))) else ORNone)
  ensures o.declared_root == RootOut(StripHexPrefix(pp.rootHash), if SpecInputsValid(pp) && SpecRangeValid(pp) then OSStr(IntToStr(ParseDecimalVal(pp.rootSum).z)) else ValToOptStr(pp.rootSum))
  ensures o.leaf == LeafOut(if pp.leafId.Str? then OSStr(pp.leafId.s) else OSNull, ValToOptStr(pp.leafBalance))
  ensures o.path_length == |SpecEffectivePath(pp)|
  ensures o.max_balance_used == SpecMaxBalStr(pp)
  ensures o.missing_required_fields == SpecMissingRequired(pp)
  ensures o.residual_limitation_note == RESIDUAL_LIMITATION_NOTE
  ensures o.verify_only_note == VERIFY_ONLY_NOTE
  ensures o.compliance_flags == ["SUMMA_MST_VERIFY_ONLY", if SpecAllValidAndMatching(pp, sha256) then "SUMMA_MST_INCLUSION_VERIFIED" else "SUMMA_MST_INCLUSION_NOT_VERIFIED"]
{
  o := Compute(pp, sha256);
  var pathIn := SpecEffectivePath(pp);
  CheckPathStepsOkIffWellFormed(pathIn, 0);
  assert NatToStr(6) == "6" && NatToStr(64) == "64";
  assert JoinComma(["root"]) == "root" && JoinComma(["proof"]) == "proof";
  assert "required_input_missing: " + JoinComma(["root", "proof"]) == "required_input_missing: root, proof";
  assert "malformed_proof: path depth " + NatToStr(|pathIn|) + " exceeds the " + NatToStr(MAX_PATH_DEPTH) + "-level bound" == "malformed_proof: path depth " + NatToStr(|pathIn|) + " exceeds the 64-level bound";
  if SpecInputsValid(pp) && AllStepsWellFormed(pathIn) {
    WalkPathMatchesSpec(pp.leafId.s, ValToStringOrEmpty(pp.leafBalance), ParseDecimalVal(pp.leafBalance).z, pathIn, 0, ParseDecimalStr(SpecMaxBalStr(pp)).z, sha256);
  }
}

method TwinComputeFull(pp: PpIn, sha256: string -> string) returns (o: Out)
{
  o := TwinCompute(pp, sha256);
}

method AssertSpec(pp: PpIn, sha256: string -> string)
{
  hide *;
  reveal SpecInputsValid, SpecRangeValid, IsHexVal;
  var o := TwinCompute(pp, sha256);
  assert o.verdict == (if SpecAllValidAndMatching(pp, sha256) then "VERIFIED" else "NOT_VERIFIED");
  assert o.reason == SpecExpectedReason(pp, sha256);
  assert o.computed_root == (if SpecInputsValid(pp) && SpecRangeValid(pp) then ORSome(RootOut(SpecHashAt(pp.leafId.s, ValToStringOrEmpty(pp.leafBalance), ParseDecimalVal(pp.leafBalance).z, SpecEffectivePath(pp), |SpecEffectivePath(pp)|, sha256), OSStr(IntToStr(SpecPrefixSum(ParseDecimalVal(pp.leafBalance).z, SpecEffectivePath(pp), |SpecEffectivePath(pp)|))))) else ORNone);
  assert o.declared_root == RootOut(StripHexPrefix(pp.rootHash), if SpecInputsValid(pp) && SpecRangeValid(pp) then OSStr(IntToStr(ParseDecimalVal(pp.rootSum).z)) else ValToOptStr(pp.rootSum));
  assert o.leaf == LeafOut(if pp.leafId.Str? then OSStr(pp.leafId.s) else OSNull, ValToOptStr(pp.leafBalance));
  assert o.path_length == |SpecEffectivePath(pp)|;
  assert o.max_balance_used == SpecMaxBalStr(pp);
  assert o.missing_required_fields == SpecMissingRequired(pp);
  assert o.residual_limitation_note == RESIDUAL_LIMITATION_NOTE;
  assert o.verify_only_note == VERIFY_ONLY_NOTE;
  assert o.compliance_flags == ["SUMMA_MST_VERIFY_ONLY", if SpecAllValidAndMatching(pp, sha256) then "SUMMA_MST_INCLUSION_VERIFIED" else "SUMMA_MST_INCLUSION_NOT_VERIFIED"];
}

// ── Example lemmas ──────────────────────────────────────────────────────

lemma ExampleVerifiedTwoLeaf(sha256: string -> string)
  requires sha256("aa|1") == "11"
  requires sha256("3|11|22") == "ab"
{
  var pp := PpIn(
    Obj("[object Object]"),
    Str("0xAB"),
    Str("3"),
    Obj("[object Object]"),
    Str("aa"),
    Str("1"),
    true,
    [StepIn(false, Str("right"), Str("22"), Str("2"))],
    Str("9")
  );
  assert ToLower("0xAB") == "0xab";
  assert ToLower("22") == "22";
  assert StripHexPrefixStr("0xAB") == "ab";
  assert "22"[..2] == "22";
  assert StripHexPrefixStr("22") == "22";
  assert IsHexStr("aa") && IsHexStr("22") && IsHexStr("ab");
  assert ParseDecimalStr("9") == OISome(9) && ParseDecimalStr("3") == OISome(3) && ParseDecimalStr("2") == OISome(2) && ParseDecimalStr("1") == OISome(1);
  assert IntToStr(3) == "3";
  assert SpecPrefixSum(1, pp.path, 1) == 3;
  assert "aa" + "|" + "1" == "aa|1";
  assert "3" + "|" + "11" + "|" + "22" == "3|11|22";
  assert SpecHashAt("aa", "1", 1, pp.path, 0, sha256) == "11";
  assert SpecHashAt("aa", "1", 1, pp.path, 1, sha256) == "ab";
  var out := Compute(pp, sha256);
  assert out.verdict == "VERIFIED";
  assert out.reason == OSNull;
  assert out.computed_root == ORSome(RootOut("ab", OSStr("3")));
  assert out.declared_root == RootOut("ab", OSStr("3"));
  assert out.path_length == 1;
}

lemma ExampleNegativeSiblingRejected(sha256: string -> string)
{
  var pp := PpIn(
    Obj("[object Object]"),
    Str("ab"),
    Str("1"),
    Obj("[object Object]"),
    Str("aa"),
    Str("2"),
    true,
    [StepIn(false, Str("right"), Str("22"), Str("-1"))],
    Str("9")
  );
  assert ToLower("ab") == "ab" && "ab"[..2] == "ab";
  assert StripHexPrefixStr("ab") == "ab";
  assert IsHexStr("aa") && IsHexStr("22") && IsHexStr("ab");
  assert ParseDecimalStr("9") == OISome(9) && ParseDecimalStr("1") == OISome(1) && ParseDecimalStr("2") == OISome(2) && ParseDecimalStr("-1") == OISome(-1);
  var out := Compute(pp, sha256);
  assert out.verdict == "NOT_VERIFIED";
  assert out.reason == OSStr("negative_balance_at_path_index_1");
  assert out.computed_root == ORNone;
}

lemma ExampleMissingRequiredRejected(sha256: string -> string)
{
  var pp := PpIn(
    Missing,
    Missing,
    Missing,
    Str("   "),
    Missing,
    Missing,
    false,
    [],
    Missing
  );
  var out := Compute(pp, sha256);
  assert out.verdict == "NOT_VERIFIED";
  assert JoinComma(["root", "proof"]) == "root, proof";
  assert "required_input_missing: " + "root, proof" == "required_input_missing: root, proof";
  assert out.reason == OSStr("required_input_missing: root, proof");
  assert out.missing_required_fields == ["root", "proof"];
}
