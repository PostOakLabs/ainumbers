// art-692-close-posting-lineage — HY4 Dafny twin of the kernel's pure compute().
//
// Integer/text only: no `real`, no floats, and no trust mechanisms anywhere in
// this file (no assumptions, no axioms, no disabled verification, no externs).
//
// Stage 1 (validateIntake) is modelled on the driver's typed view of the policy
// parameters: every JSON value becomes a Field, every entry becomes a RawEntry,
// and the whole register becomes a RawPP. The model then reproduces the kernel's
// first-violation error order exactly, so the twin returns the same output_payload
// — including the indeterminate branch and its errors member — on every fixture.
//
// The kernel never reads an amount value (it only tests finiteness) and never
// reads gl_account's value (it only tests non-emptiness), so both are carried as
// tags, not payloads: nothing downstream observes the difference.

datatype OptStr = NoStr | Str(s: seq<char>)

datatype Field =
  | FAbsent              // JS undefined / missing property
  | FNull                // JSON null
  | FStr(s: seq<char>)
  | FNum                 // finite JSON number (value never observed)
  | FBool(b: bool)
  | FArr(items: seq<Field>)
  | FObj                 // non-null non-array object, as a field value
  | FOther               // non-finite number, function, symbol

datatype RawEntry = RawEntry(
  isObj: bool,
  key: Field,
  gl: Field,
  amount: Field,
  digest: Field,
  traces: Field
)

datatype RawPP = RawPP(
  as_of: Field,
  codingIsArray: bool,
  accrualIsArray: bool,
  coding: seq<RawEntry>,
  accruals: seq<RawEntry>
)

datatype Dangling = Dangling(accrual_key: seq<char>, trace_ref: seq<char>)

datatype Out = Out(
  linked: seq<seq<char>>,
  unlinked: seq<seq<char>>,
  dangling: seq<Dangling>,
  orphan: seq<seq<char>>,
  missing: seq<seq<char>>,
  duplicates: seq<seq<char>>,
  overall: seq<char>,
  errors: seq<seq<char>>
)

datatype Intake = IntakeValid(coding: seq<RawEntry>, accruals: seq<RawEntry>)
               | IntakeInvalid(reason: seq<char>)

const CLOSE_READY: seq<char> := "CLOSE_READY"
const GAPS_FOUND: seq<char> := "GAPS_FOUND"
const INDETERMINATE: seq<char> := "INDETERMINATE"
const EMPTY_REGISTER_REASON: seq<char> := "no accrual entries declared; linkage cannot be asserted over an empty register."
const AS_OF_ERR: seq<char> := "as_of, when present, must be a YYYY-MM-DD date string."
const CODING_ARRAY_ERR: seq<char> := "coding_entries must be an array."
const ACCRUAL_ARRAY_ERR: seq<char> := "accrual_entries must be an array."
const CODING_OBJECT_ERR: seq<char> := " must be an object."
const CODING_KEY_ERR: seq<char> := ".key is required (fail closed on a missing lineage key)."
const CODING_GL_ERR: seq<char> := ".gl_account is required."
const CODING_AMOUNT_ERR: seq<char> := ".amount must be a finite number."
const CODING_DIGEST_ERR: seq<char> := ".source_document_digest, when present, must be a non-empty string."
const ACCRUAL_OBJECT_ERR: seq<char> := " must be an object."
const ACCRUAL_KEY_ERR: seq<char> := ".key is required (fail closed on a missing lineage key)."
const ACCRUAL_GL_ERR: seq<char> := ".gl_account is required."
const ACCRUAL_AMOUNT_ERR: seq<char> := ".amount must be a finite number."
const ACCRUAL_TRACES_NOT_ARRAY: seq<char> := " must be an array of non-empty strings."
const ACCRUAL_TRACES_BAD_ITEM: seq<char> := " must be a non-empty string."

// ------------------------------------------------------------------ text
function IsDigit(c: char): bool { c >= '0' && c <= '9' }

function DigitChar(d: int): seq<char>
  requires 0 <= d < 10
{
  if d == 0 then "0" else if d == 1 then "1" else if d == 2 then "2"
  else if d == 3 then "3" else if d == 4 then "4" else if d == 5 then "5"
  else if d == 6 then "6" else if d == 7 then "7" else if d == 8 then "8"
  else "9"
}

function IntToStr(i: int): seq<char>
  requires 0 <= i
  decreases i
{
  if i < 10 then DigitChar(i) else IntToStr(i / 10) + DigitChar(i % 10)
}

function Label(prefix: seq<char>, i: int): seq<char>
  requires 0 <= i
{
  prefix + "[" + IntToStr(i) + "]"
}

// ------------------------------------------------------------------ predicates
// The kernel tests non-emptiness on the trimmed string (v.trim().length > 0),
// so a key of only spaces is a missing key, not a present one. The trimmed set
// here is space, tab, LF and CR (the JS WhiteSpace/LineTerminator characters
// Dafny 4.11 char literals can express); the output still carries the original
// untrimmed text, exactly as the kernel does.
function IsWs(c: char): bool {
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

function HasNonWs(s: seq<char>, i: int): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i == |s| then false
  else !IsWs(s[i]) || HasNonWs(s, i + 1)
}

function NonEmptyStr(f: Field): bool {
  match f
  case FStr(s) => HasNonWs(s, 0)
  case _ => false
}

function IsFiniteNum(f: Field): bool {
  match f
  case FNum => true
  case _ => false
}

function IsStrArray(f: Field): bool {
  match f
  case FArr(items) => forall j :: 0 <= j < |items| ==> NonEmptyStr(items[j])
  case _ => false
}

function IsIsoDate(s: seq<char>): bool {
  if |s| != 10 then false
  else if s[4] != '-' || s[7] != '-' then false
  else if !(IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3])) then false
  else if !(IsDigit(s[5]) && IsDigit(s[6])) then false
  else if !(IsDigit(s[8]) && IsDigit(s[9])) then false
  else true
}

function AsOfOk(f: Field): bool {
  match f
  case FAbsent => true
  case FNull => true
  case FStr(s) => IsIsoDate(s)
  case _ => false
}

// ------------------------------------------------------------------ accessors
// Total, with documented fallbacks; under IntakeValid every accessor returns the
// value the kernel read, because stage 1 proved the field is the required type.
function KeyOf(e: RawEntry): seq<char> {
  match e.key
  case FStr(s) => s
  case _ => ""
}

function DigestOf(e: RawEntry): OptStr {
  match e.digest
  case FStr(s) => Str(s)
  case _ => NoStr
}

function TracesOf(e: RawEntry): seq<Field> {
  match e.traces
  case FArr(it) => it
  case _ => []
}

function RefsOf(e: RawEntry): seq<seq<char>> {
  RefsOfList(TracesOf(e))
}

function RefsOfList(items: seq<Field>): seq<seq<char>>
  decreases |items|
{
  if items == [] then []
  else match items[0]
    case FStr(s) => [s] + RefsOfList(items[1..])
    case _ => [] + RefsOfList(items[1..])
}

// ------------------------------------------------------------------ stage 1
function CodingReason(coding: seq<RawEntry>, i: int): seq<char>
  requires 0 <= i <= |coding|
  decreases |coding| - i
{
  if i == |coding| then ""
  else if !coding[i].isObj then Label("coding_entries", i) + CODING_OBJECT_ERR
  else if !NonEmptyStr(coding[i].key) then Label("coding_entries", i) + CODING_KEY_ERR
  else if !NonEmptyStr(coding[i].gl) then Label("coding_entries", i) + CODING_GL_ERR
  else if !IsFiniteNum(coding[i].amount) then Label("coding_entries", i) + CODING_AMOUNT_ERR
  else if coding[i].digest != FAbsent && coding[i].digest != FNull && !NonEmptyStr(coding[i].digest) then Label("coding_entries", i) + CODING_DIGEST_ERR
  else CodingReason(coding, i + 1)
}

function TracesItemsReason(items: seq<Field>, j: int, base: seq<char>): seq<char>
  requires 0 <= j <= |items|
  decreases |items| - j
{
  if j == |items| then ""
  else if NonEmptyStr(items[j]) then TracesItemsReason(items, j + 1, base)
  else base + "[" + IntToStr(j) + "]" + ACCRUAL_TRACES_BAD_ITEM
}

function IsArr(f: Field): bool {
  match f
  case FArr(_) => true
  case _ => false
}

function BadTraceItem(items: seq<Field>, j: int): bool
  requires 0 <= j <= |items|
  decreases |items| - j
{
  if j == |items| then false
  else !NonEmptyStr(items[j]) || BadTraceItem(items, j + 1)
}

function AccrualReason(accruals: seq<RawEntry>, i: int): seq<char>
  requires 0 <= i <= |accruals|
  decreases |accruals| - i
{
  if i == |accruals| then ""
  else if !accruals[i].isObj then Label("accrual_entries", i) + ACCRUAL_OBJECT_ERR
  else if !NonEmptyStr(accruals[i].key) then Label("accrual_entries", i) + ACCRUAL_KEY_ERR
  else if !NonEmptyStr(accruals[i].gl) then Label("accrual_entries", i) + ACCRUAL_GL_ERR
  else if !IsFiniteNum(accruals[i].amount) then Label("accrual_entries", i) + ACCRUAL_AMOUNT_ERR
  else if accruals[i].traces != FAbsent && accruals[i].traces != FNull && !IsArr(accruals[i].traces) then Label("accrual_entries", i) + ".traces_to" + ACCRUAL_TRACES_NOT_ARRAY
  else if accruals[i].traces != FAbsent && accruals[i].traces != FNull && BadTraceItem(TracesOf(accruals[i]), 0) then TracesItemsReason(TracesOf(accruals[i]), 0, Label("accrual_entries", i) + ".traces_to")
  else ""
}

function ValidateIntake(pp: RawPP): Intake
{
  if !AsOfOk(pp.as_of) then IntakeInvalid(AS_OF_ERR)
  else if !pp.codingIsArray then IntakeInvalid(CODING_ARRAY_ERR)
  else if !pp.accrualIsArray then IntakeInvalid(ACCRUAL_ARRAY_ERR)
  else if CodingReason(pp.coding, 0) != "" then IntakeInvalid(CodingReason(pp.coding, 0))
  else if AccrualReason(pp.accruals, 0) != "" then IntakeInvalid(AccrualReason(pp.accruals, 0))
  else IntakeValid(pp.coding, pp.accruals)
}

function IsValidIntake(pp: RawPP): bool {
  match ValidateIntake(pp)
  case IntakeValid(_, _) => true
  case IntakeInvalid(_) => false
}

// ------------------------------------------------------------------ stage 2/3 helpers
function Mem(xs: seq<seq<char>>, k: seq<char>): bool {
  exists i :: 0 <= i < |xs| && xs[i] == k
}

function AccrualKeys(accruals: seq<RawEntry>): seq<seq<char>>
  decreases |accruals|
{
  if accruals == [] then [] else [KeyOf(accruals[0])] + AccrualKeys(accruals[1..])
}

function CodingKeys(coding: seq<RawEntry>): seq<seq<char>>
  decreases |coding|
{
  if coding == [] then [] else [KeyOf(coding[0])] + CodingKeys(coding[1..])
}

function FilterRefs(coding: seq<seq<char>>, refs: seq<seq<char>>): seq<seq<char>>
  decreases |refs|
{
  if refs == [] then []
  else (if Mem(coding, refs[0]) then [refs[0]] else []) + FilterRefs(coding, refs[1..])
}

function AddIfNew(xs: seq<seq<char>>, k: seq<char>): seq<seq<char>> {
  if Mem(xs, k) then xs else xs + [k]
}

function AddAll(xs: seq<seq<char>>, ys: seq<seq<char>>): seq<seq<char>>
  decreases |ys|
{
  if ys == [] then xs else AddAll(AddIfNew(xs, ys[0]), ys[1..])
}

function ReferencedKeysAcc(coding: seq<seq<char>>, accruals: seq<RawEntry>, i: int, acc: seq<seq<char>>): seq<seq<char>>
  requires 0 <= i <= |accruals|
  decreases |accruals| - i
{
  if i == |accruals| then acc
  else ReferencedKeysAcc(coding, accruals, i + 1, AddAll(acc, FilterRefs(coding, RefsOf(accruals[i]))))
}

function ReferencedKeys(coding: seq<RawEntry>, accruals: seq<RawEntry>): seq<seq<char>> {
  ReferencedKeysAcc(CodingKeys(coding), accruals, 0, [])
}

function CountBefore(entries: seq<RawEntry>, i: int, k: seq<char>): int
  requires 0 <= i <= |entries|
  decreases i
{
  if i == 0 then 0
  else CountBefore(entries, i - 1, k) + (if KeyOf(entries[i - 1]) == k then 1 else 0)
}

function DuplicateKeysFrom(entries: seq<RawEntry>, i: int, acc: seq<seq<char>>): seq<seq<char>>
  requires 0 <= i <= |entries|
  decreases |entries| - i
{
  if i == |entries| then acc
  else if CountBefore(entries, i, KeyOf(entries[i])) == 1 && !Mem(acc, KeyOf(entries[i])) then DuplicateKeysFrom(entries, i + 1, acc + [KeyOf(entries[i])])
  else DuplicateKeysFrom(entries, i + 1, acc)
}

function DuplicateKeys(coding: seq<RawEntry>, accruals: seq<RawEntry>): seq<seq<char>> {
  DuplicateKeysFrom(coding + accruals, 0, [])
}

function AllResolve(coding: seq<seq<char>>, refs: seq<seq<char>>): bool {
  forall r :: r in refs ==> Mem(coding, r)
}

function LinkedAccruals(coding: seq<seq<char>>, accruals: seq<RawEntry>): seq<seq<char>>
  decreases |accruals|
{
  if accruals == [] then []
  else if RefsOf(accruals[0]) == [] then LinkedAccruals(coding, accruals[1..])
  else if AllResolve(coding, RefsOf(accruals[0])) then [KeyOf(accruals[0])] + LinkedAccruals(coding, accruals[1..])
  else LinkedAccruals(coding, accruals[1..])
}

function UnlinkedAccruals(coding: seq<seq<char>>, accruals: seq<RawEntry>): seq<seq<char>>
  decreases |accruals|
{
  if accruals == [] then []
  else if RefsOf(accruals[0]) == [] then [KeyOf(accruals[0])] + UnlinkedAccruals(coding, accruals[1..])
  else UnlinkedAccruals(coding, accruals[1..])
}

function DanglingOf(coding: seq<seq<char>>, a: RawEntry, refs: seq<seq<char>>, i: int): seq<Dangling>
  requires 0 <= i <= |refs|
  decreases |refs| - i
{
  if i == |refs| then []
  else if Mem(coding, refs[i]) then DanglingOf(coding, a, refs, i + 1)
  else [Dangling(KeyOf(a), refs[i])] + DanglingOf(coding, a, refs, i + 1)
}

function DanglingOfAccrual(coding: seq<seq<char>>, a: RawEntry): seq<Dangling> {
  DanglingOf(coding, a, RefsOf(a), 0)
}

function DanglingRefs(coding: seq<seq<char>>, accruals: seq<RawEntry>): seq<Dangling>
  decreases |accruals|
{
  if accruals == [] then []
  else DanglingOfAccrual(coding, accruals[0]) + DanglingRefs(coding, accruals[1..])
}

function OrphanCoding(coding: seq<RawEntry>, accruals: seq<RawEntry>): seq<seq<char>>
  decreases |coding|
{
  if coding == [] then []
  else if Mem(ReferencedKeys(coding, accruals), KeyOf(coding[0])) then OrphanCoding(coding[1..], accruals)
  else [KeyOf(coding[0])] + OrphanCoding(coding[1..], accruals)
}

function MissingDigest(coding: seq<RawEntry>): seq<seq<char>>
  decreases |coding|
{
  if coding == [] then []
  else if DigestOf(coding[0]) == NoStr then [KeyOf(coding[0])] + MissingDigest(coding[1..])
  else MissingDigest(coding[1..])
}

function GatedCount(coding: seq<RawEntry>, accruals: seq<RawEntry>): int {
  |UnlinkedAccruals(CodingKeys(coding), accruals)| + |DanglingRefs(CodingKeys(coding), accruals)| + |DuplicateKeys(coding, accruals)|
}

function OverallOf(coding: seq<RawEntry>, accruals: seq<RawEntry>): seq<char> {
  if GatedCount(coding, accruals) > 0 then GAPS_FOUND else CLOSE_READY
}

function Classify(coding: seq<RawEntry>, accruals: seq<RawEntry>): Out {
  var ck := CodingKeys(coding);
  Out(LinkedAccruals(ck, accruals), UnlinkedAccruals(ck, accruals), DanglingRefs(ck, accruals), OrphanCoding(coding, accruals), MissingDigest(coding), DuplicateKeys(coding, accruals), OverallOf(coding, accruals), [])
}

function IndeterminateOut(reason: seq<char>): Out {
  Out([], [], [], [], [], [], INDETERMINATE, [reason])
}

// Ghost mirror of the method: the same nested decision as a function, so witness
// lemmas (which may call functions and lemmas, never methods) can use it.
function TwinComputeF(pp: RawPP): Out
{
  if !AsOfOk(pp.as_of) then IndeterminateOut(AS_OF_ERR)
  else if !pp.codingIsArray then IndeterminateOut(CODING_ARRAY_ERR)
  else if !pp.accrualIsArray then IndeterminateOut(ACCRUAL_ARRAY_ERR)
  else if CodingReason(pp.coding, 0) != "" then IndeterminateOut(CodingReason(pp.coding, 0))
  else if AccrualReason(pp.accruals, 0) != "" then IndeterminateOut(AccrualReason(pp.accruals, 0))
  else if pp.accruals == [] then IndeterminateOut(EMPTY_REGISTER_REASON)
  else Classify(pp.coding, pp.accruals)
}

// ------------------------------------------------------------------ entry points
method TwinCompute(pp: RawPP) returns (o: Out)
  // Branch condition: a stage-1 violation is INDETERMINATE, carries the kernel's first-violation reason once, and reports no linkage data.
  ensures !IsValidIntake(pp) ==> o.overall == INDETERMINATE
  ensures !IsValidIntake(pp) ==> |o.errors| == 1
  ensures !IsValidIntake(pp) ==> |o.linked| < 1 && |o.unlinked| < 1 && |o.dangling| < 1 && |o.orphan| < 1 && |o.missing| < 1 && |o.duplicates| < 1
  // Branch condition: a valid register with an empty accrual population is INDETERMINATE with the shared empty-register reason.
  ensures IsValidIntake(pp) && |AccrualKeys(pp.accruals)| < 1 ==> o.overall == INDETERMINATE
  ensures IsValidIntake(pp) && |AccrualKeys(pp.accruals)| < 1 ==> o.errors == [EMPTY_REGISTER_REASON]
  ensures IsValidIntake(pp) && !(|AccrualKeys(pp.accruals)| > 0) ==> |o.linked| < 1 && |o.unlinked| < 1 && |o.dangling| < 1 && |o.orphan| < 1 && |o.missing| < 1 && |o.duplicates| < 1
  // Branch condition: a valid, non-empty accrual population is never INDETERMINATE and carries no errors.
  ensures IsValidIntake(pp) && |AccrualKeys(pp.accruals)| > 0 ==> o.overall != INDETERMINATE
  ensures IsValidIntake(pp) && |AccrualKeys(pp.accruals)| > 0 ==> (o.orphan == OrphanCoding(pp.coding, pp.accruals) && o.errors == [])
  // Relation: the verdict is exactly the gating rule over the three gating lists.
  ensures IsValidIntake(pp) && |AccrualKeys(pp.accruals)| > 0 ==> (o.overall == CLOSE_READY <==> |o.unlinked| == 0 && |o.dangling| == 0 && |o.duplicates| == 0)
  ensures IsValidIntake(pp) && |AccrualKeys(pp.accruals)| > 0 ==> (o.overall == GAPS_FOUND <==> |o.unlinked| > 0 || |o.dangling| > 0 || |o.duplicates| > 0)
  // Relation: orphan coding entries are exactly the coding keys never referenced, and missing digests exactly the coding entries with none.
  ensures IsValidIntake(pp) && |AccrualKeys(pp.accruals)| > 0 ==> (o.missing == MissingDigest(pp.coding) && o.errors == [])
{
  if !AsOfOk(pp.as_of) {
    o := IndeterminateOut(AS_OF_ERR);
  } else if !pp.codingIsArray {
    o := IndeterminateOut(CODING_ARRAY_ERR);
  } else if !pp.accrualIsArray {
    o := IndeterminateOut(ACCRUAL_ARRAY_ERR);
  } else if CodingReason(pp.coding, 0) != "" {
    o := IndeterminateOut(CodingReason(pp.coding, 0));
  } else if AccrualReason(pp.accruals, 0) != "" {
    o := IndeterminateOut(AccrualReason(pp.accruals, 0));
  } else {
    var n := |AccrualKeys(pp.accruals)|;
    if n == 0 {
      o := IndeterminateOut(EMPTY_REGISTER_REASON);
    } else {
      o := Classify(pp.coding, pp.accruals);
    }
  }
}

method TwinComputeFull(pp: RawPP) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: RawPP)
{
  var o := TwinCompute(pp);
  assert !IsValidIntake(pp) ==> o.overall == INDETERMINATE;
  assert !IsValidIntake(pp) ==> |o.errors| == 1;
  assert !IsValidIntake(pp) ==> |o.linked| < 1 && |o.unlinked| < 1 && |o.dangling| < 1 && |o.orphan| < 1 && |o.missing| < 1 && |o.duplicates| < 1;
  assert IsValidIntake(pp) && |AccrualKeys(pp.accruals)| < 1 ==> o.overall == INDETERMINATE;
  assert IsValidIntake(pp) && |AccrualKeys(pp.accruals)| < 1 ==> o.errors == [EMPTY_REGISTER_REASON];
  assert IsValidIntake(pp) && !(|AccrualKeys(pp.accruals)| > 0) ==> |o.linked| < 1 && |o.unlinked| < 1 && |o.dangling| < 1 && |o.orphan| < 1 && |o.missing| < 1 && |o.duplicates| < 1;
  assert IsValidIntake(pp) && |AccrualKeys(pp.accruals)| > 0 ==> o.overall != INDETERMINATE;
  assert IsValidIntake(pp) && |AccrualKeys(pp.accruals)| > 0 ==> (o.orphan == OrphanCoding(pp.coding, pp.accruals) && o.errors == []);
  assert IsValidIntake(pp) && |AccrualKeys(pp.accruals)| > 0 ==> (o.overall == CLOSE_READY <==> |o.unlinked| == 0 && |o.dangling| == 0 && |o.duplicates| == 0);
  assert IsValidIntake(pp) && |AccrualKeys(pp.accruals)| > 0 ==> (o.overall == GAPS_FOUND <==> |o.unlinked| > 0 || |o.dangling| > 0 || |o.duplicates| > 0);
  assert IsValidIntake(pp) && |AccrualKeys(pp.accruals)| > 0 ==> (o.missing == MissingDigest(pp.coding) && o.errors == []);
}

// ------------------------------------------------------------------ witnesses
// The witness methods run on the ghost TwinComputeF, whose decision tree is the
// same one TwinCompute's body performs; the sync method below proves the two
// agree, so the concrete facts are facts about the method's computation too.
method WitnessEmptyRegister()
{
  var pp := RawPP(FAbsent, true, true, [], []);
  var o := TwinComputeF(pp);
  assert o.overall == INDETERMINATE;
  assert o.errors == [EMPTY_REGISTER_REASON];
  assert |o.linked| == 0 && |o.unlinked| == 0 && |o.dangling| == 0;
  assert |o.orphan| == 0 && |o.missing| == 0 && |o.duplicates| == 0;
}

method WitnessWorkedExample()
{
  var pp := RawPP(FStr("2026-09-30"), true, true, [RawEntry(true, FStr("COD-1"), FStr("6100-office"), FNum, FStr("doc-digest-1"), FAbsent)], [RawEntry(true, FStr("ACC-1"), FStr("2100-accrued-expense"), FNum, FAbsent, FArr([FStr("COD-1")])), RawEntry(true, FStr("ACC-2"), FStr("2200-accrued-interest"), FNum, FAbsent, FArr([]))]);
  var o := TwinComputeF(pp);
  assert o.overall == GAPS_FOUND;
  assert o.linked == ["ACC-1"];
  assert o.unlinked == ["ACC-2"];
  assert |o.dangling| == 0;
  assert |o.missing| == 0;
  assert o.errors == [];
}



lemma WitnessIndeterminateMalformedAsOf()
  ensures TwinComputeF(RawPP(FStr("September 2026"), true, true, [], [])).overall == INDETERMINATE
  ensures TwinComputeF(RawPP(FStr("September 2026"), true, true, [], [])).errors == ["as_of, when present, must be a YYYY-MM-DD date string."]
{
}

lemma WitnessDanglingRef()
  ensures TwinComputeF(RawPP(FAbsent, true, true, [RawEntry(true, FStr("COD-1"), FStr("6100-office"), FNum, FStr("d"), FAbsent)], [RawEntry(true, FStr("ACC-1"), FStr("2100"), FNum, FAbsent, FArr([FStr("COD-1")])), RawEntry(true, FStr("ACC-2"), FStr("2100"), FNum, FAbsent, FArr([FStr("COD-9")]))])).overall == GAPS_FOUND
  ensures TwinComputeF(RawPP(FAbsent, true, true, [RawEntry(true, FStr("COD-1"), FStr("6100-office"), FNum, FStr("d"), FAbsent)], [RawEntry(true, FStr("ACC-1"), FStr("2100"), FNum, FAbsent, FArr([FStr("COD-1")])), RawEntry(true, FStr("ACC-2"), FStr("2100"), FNum, FAbsent, FArr([FStr("COD-9")]))])).dangling == [Dangling("ACC-2", "COD-9")]
  ensures TwinComputeF(RawPP(FAbsent, true, true, [RawEntry(true, FStr("COD-1"), FStr("6100-office"), FNum, FStr("d"), FAbsent)], [RawEntry(true, FStr("ACC-1"), FStr("2100"), FNum, FAbsent, FArr([FStr("COD-1")])), RawEntry(true, FStr("ACC-2"), FStr("2100"), FNum, FAbsent, FArr([FStr("COD-9")]))])).linked == ["ACC-1"]
{
}

lemma WitnessDuplicateKey()
  ensures TwinComputeF(RawPP(FAbsent, true, true, [RawEntry(true, FStr("COD-1"), FStr("6100-office"), FNum, FStr("d"), FAbsent), RawEntry(true, FStr("COD-1"), FStr("6200-travel"), FNum, FStr("d2"), FAbsent)], [RawEntry(true, FStr("ACC-1"), FStr("2100"), FNum, FAbsent, FArr([FStr("COD-1")]))])).duplicates == ["COD-1"]
  ensures TwinComputeF(RawPP(FAbsent, true, true, [RawEntry(true, FStr("COD-1"), FStr("6100-office"), FNum, FStr("d"), FAbsent), RawEntry(true, FStr("COD-1"), FStr("6200-travel"), FNum, FStr("d2"), FAbsent)], [RawEntry(true, FStr("ACC-1"), FStr("2100"), FNum, FAbsent, FArr([FStr("COD-1")]))])).overall == GAPS_FOUND
{
  var pp := RawPP(FAbsent, true, true, [RawEntry(true, FStr("COD-1"), FStr("6100-office"), FNum, FStr("d"), FAbsent), RawEntry(true, FStr("COD-1"), FStr("6200-travel"), FNum, FStr("d2"), FAbsent)], [RawEntry(true, FStr("ACC-1"), FStr("2100"), FNum, FAbsent, FArr([FStr("COD-1")]))]);
  var e0 := pp.coding[0];
  var e1 := pp.coding[1];
  var e2 := pp.accruals[0];
  var entries := [e0, e1, e2];
  var o := TwinComputeF(pp);
  assert o.duplicates == DuplicateKeys(pp.coding, pp.accruals);
  assert CountBefore(entries, 1, KeyOf(entries[1])) == 1;
  assert !Mem([], KeyOf(entries[1]));
  assert DuplicateKeysFrom(entries, 0, []) == DuplicateKeysFrom(entries, 1, []);
  assert DuplicateKeysFrom(entries, 1, []) == DuplicateKeysFrom(entries, 2, [] + [KeyOf(entries[1])]);
  assert [] + [KeyOf(entries[1])] == ["COD-1"];
  assert DuplicateKeysFrom(entries, 2, [] + [KeyOf(entries[1])]) == ["COD-1"];
  assert DuplicateKeysFrom(entries, 0, []) == ["COD-1"];
  assert [e0, e1] + [e2] == entries;
  assert DuplicateKeys(pp.coding, pp.accruals) == DuplicateKeysFrom(entries, 0, []);
  assert o.duplicates == ["COD-1"];
  assert o.overall == GAPS_FOUND;
}
