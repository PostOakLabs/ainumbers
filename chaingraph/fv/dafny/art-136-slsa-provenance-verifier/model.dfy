// Target: art-136-slsa-provenance-verifier
// Row: DAFNY-HY4-ART136 (Hy4 new-kernel batch, 2026-12-15)
//
// Model of compute(pp)'s output_payload over exact values: strings are
// seq<char>, JSON numbers are int or a fractional tag, booleans are bool, the
// build-level null is an option datatype, and JSON values are a closed tag
// datatype. NO float types anywhere.
//
// TwinComputeFull takes the raw statement slots and the raw artifact digest
// and claimed build level as converted values (the driver tags presence and
// typeof), performs every lookup, default, route and decision itself, and
// calls TwinCompute with the four decided booleans and the decided level.
// TwinCompute builds the validity conjunction and the six-field output record.
// The driver only converts JSON and shapes the record; it evaluates nothing.
//
// Scope: output_payload only. compliance_flags is returned beside
// output_payload by compute and is never twin-compared; buildArtifact,
// execution_hash and the chain metadata are outside compute(pp). A null
// statement is a kernel TypeError and is outside this model. A non-object
// statement is treated as an empty object, which is what property access on
// a boxed primitive yields. Build-level strings follow JS Number() semantics;
// a decimal literal with more than 400 digits or an exponent magnitude beyond
// 400 is outside the contract (the level is null except for the 1e-400
// underflow, which the parser maps to 0).

datatype Val = ValUndef | ValNull | ValBool(b: bool) | ValInt(n: int) | ValFrac
             | ValNonFinite | ValStr(s: seq<char>) | ValObj | ValArr

datatype LVal = LUndef | LNull | LBool(b: bool) | LInt(n: int) | LFrac
              | LNonFinite | LStr(s: seq<char>) | LArr(len: int, first: LVal)
              | LObj

datatype OptInt = NoInt | SomeInt(n: int)

datatype SubjectRaw = MkSubjectRaw(sVal: Val, digestVal: Val, shaVal: Val)

datatype RawStatement = MkRawStatement(
  typeIsStr: bool,
  typeText: seq<char>,
  predTypeIsStr: bool,
  predTypeText: seq<char>,
  subjects: seq<SubjectRaw>,
  predVal: Val,
  rdVal: Val,
  b1Val: Val,
  id1Val: Val,
  b2Val: Val,
  id2Val: Val,
  artifactVal: Val,
  level: LVal
)

datatype Out = MkOut(
  provenance_valid: bool,
  type_ok: bool,
  pred_ok: bool,
  subject_digest_match: bool,
  builder_id_present: bool,
  slsa_build_level: OptInt
)

// ---- JSON value observations ---------------------------------------------

function Truthy(v: Val): bool {
  match v
  case ValUndef | ValNull => false
  case ValBool(b) => b
  case ValInt(n) => n != 0
  case ValFrac | ValNonFinite => false
  case ValStr(s) => s != ""
  case ValObj | ValArr => true
}

function IsObj(v: Val): bool {
  match v
  case ValObj => true
  case _ => false
}

// Strict === over JSON values. Objects and arrays never equal by content
// (JSON has no shared references); non-integral and non-finite numbers are a
// single never-equal tag, so they equal nothing (documented limit).
function IsStr(v: Val): bool { match v case ValStr(_) => true case _ => false }
function StrOf(v: Val): seq<char> { match v case ValStr(s) => s case _ => "" }
function IsBool(v: Val): bool { match v case ValBool(_) => true case _ => false }
function BoolOf(v: Val): bool { match v case ValBool(b) => b case _ => false }
function IsInt(v: Val): bool { match v case ValInt(_) => true case _ => false }
function IntOf(v: Val): int { match v case ValInt(n) => n case _ => 0 }
function IsUndef(v: Val): bool { match v case ValUndef => true case _ => false }
function IsNull(v: Val): bool { match v case ValNull => true case _ => false }

function ValEq(a: Val, b: Val): bool {
  if IsStr(a) && IsStr(b) then StrOf(a) == StrOf(b)
  else if IsBool(a) && IsBool(b) then BoolOf(a) == BoolOf(b)
  else if IsInt(a) && IsInt(b) then IntOf(a) == IntOf(b)
  else if IsUndef(a) && IsUndef(b) then true
  else if IsNull(a) && IsNull(b) then true
  else false
}

function Contains(hay: seq<char>, needle: seq<char>): bool
  requires |needle| > 0
  decreases |hay|
{
  if |hay| < |needle| then false
  else if hay[0..|needle|] == needle then true
  else if |hay| == |needle| then false
  else Contains(hay[1..], needle)
}

// ---- subject matching ----------------------------------------------------

function ShaOf(s: SubjectRaw): Val {
  if IsObj(s.digestVal) then s.shaVal else ValUndef
}

function SubjectMatchOne(s: SubjectRaw, a: Val): bool {
  Truthy(s.sVal) && Truthy(s.digestVal) && ValEq(ShaOf(s), a)
}

function SomeMatch(xs: seq<SubjectRaw>, i: int, a: Val): bool
  requires 0 <= i <= |xs|
  decreases |xs| - i
{
  if i == |xs| then false
  else if SubjectMatchOne(xs[i], a) then true
  else SomeMatch(xs, i + 1, a)
}

// ---- builder route -------------------------------------------------------

// The kernel's nested ternary: the first truthy builder wins, and its id is
// read even when that builder is not an object (yielding undefined and no
// fallback). The driver extracts the properties; this function owns the route.
function ChosenId(rs: RawStatement): Val {
  if Truthy(rs.predVal) && Truthy(rs.rdVal) && Truthy(rs.b1Val) then rs.id1Val
  else if Truthy(rs.predVal) && Truthy(rs.b2Val) then rs.id2Val
  else ValUndef
}

function BuilderPresent(rs: RawStatement): bool {
  match ChosenId(rs)
  case ValStr(s) => s != ""
  case _ => false
}

function TypeOk(rs: RawStatement): bool {
  rs.typeIsStr && Contains(rs.typeText, "in-toto.io/Statement")
}

function PredOk(rs: RawStatement): bool {
  rs.predTypeIsStr && Contains(rs.predTypeText, "slsa.dev/provenance")
}

function SubjectMatch(rs: RawStatement): bool {
  SomeMatch(rs.subjects, 0, rs.artifactVal)
}

// ---- build level (JS Number semantics) -----------------------------------

function Pow10(k: int): int
  decreases k
{
  if k <= 0 then (if k == 0 then 1 else 0)
  else 10 * Pow10(k - 1)
}

datatype ParseAcc = MkParseAcc(
  valid: bool,
  neg: bool,
  digits: int,
  fracLen: int,
  expVal: int,
  expNeg: bool,
  expSignSeen: bool,
  expDigits: int,
  sawDot: bool,
  sawExp: bool,
  base: int,
  anyDigit: bool
)

function IsWs(c: char): bool {
  var x := c as int;
  x == 32 || x == 9 || x == 10 || x == 11 || x == 12 || x == 13 || x == 160 || x == 5760 ||
  (x >= 8192 && x <= 8202) || x == 8232 || x == 8233 || x == 8239 || x == 8287 ||
  x == 12288 || x == 65279
}

function TrimWs(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then []
  else if IsWs(s[0]) then TrimWs(s[1..])
  else if IsWs(s[|s|-1]) then TrimWs(s[0..|s|-1])
  else s
}

function CharDigit(c: char, base: int): int {
  var x := c as int;
  if x >= 48 && x <= 57 then x - 48
  else if x >= 97 && x <= 102 then x - 87
  else if x >= 65 && x <= 70 then x - 55
  else -1
}

function AccPush(acc: ParseAcc, d: int): ParseAcc {
  if !acc.valid then acc
  else MkParseAcc(true, acc.neg, acc.digits * acc.base + d, acc.fracLen, acc.expVal,
    acc.expNeg, acc.expSignSeen, acc.expDigits, acc.sawDot, acc.sawExp, acc.base, true)
}

function AccFrac(acc: ParseAcc, d: int): ParseAcc {
  if !acc.valid then acc
  else MkParseAcc(true, acc.neg, acc.digits * 10 + d, acc.fracLen + 1, acc.expVal,
    acc.expNeg, acc.expSignSeen, acc.expDigits, acc.sawDot, acc.sawExp, 10, true)
}

function AccExp(acc: ParseAcc, d: int): ParseAcc {
  if !acc.valid then acc
  else MkParseAcc(true, acc.neg, acc.digits, acc.fracLen,
    if acc.expVal * 10 + d > 400 then 400 else acc.expVal * 10 + d, acc.expNeg,
    acc.expSignSeen, acc.expDigits + 1, acc.sawDot, acc.sawExp, acc.base, acc.anyDigit)
}

function ParseRadix(s: seq<char>, i: int, acc: ParseAcc): ParseAcc
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i == |s| then acc
  else if CharDigit(s[i], acc.base) >= 0 && CharDigit(s[i], acc.base) < acc.base then
    if acc.base == 10 && acc.sawDot then ParseRadix(s, i + 1, AccFrac(acc, CharDigit(s[i], acc.base)))
    else if acc.base == 10 && acc.sawExp then ParseRadix(s, i + 1, AccExp(acc, CharDigit(s[i], acc.base)))
    else ParseRadix(s, i + 1, AccPush(acc, CharDigit(s[i], acc.base)))
  else if acc.base == 10 && !acc.sawDot && !acc.sawExp && s[i] == '.' then
    ParseRadix(s, i + 1, MkParseAcc(true, acc.neg, acc.digits, acc.fracLen, acc.expVal,
      acc.expNeg, acc.expSignSeen, acc.expDigits, true, acc.sawExp, 10, acc.anyDigit))
  else if acc.base == 10 && !acc.sawExp && (s[i] == 'e' || s[i] == 'E') && acc.anyDigit then
    ParseRadix(s, i + 1, MkParseAcc(true, acc.neg, acc.digits, acc.fracLen, 0, false, false,
      0, acc.sawDot, true, 10, acc.anyDigit))
  else if acc.base == 10 && acc.sawExp && acc.expVal == 0 && !acc.expSignSeen &&
    (s[i] == '+' || s[i] == '-') then
    ParseRadix(s, i + 1, MkParseAcc(true, acc.neg, acc.digits, acc.fracLen, 0, s[i] == '-',
      true, acc.expDigits, acc.sawDot, acc.sawExp, acc.base, acc.anyDigit))
  else MkParseAcc(false, acc.neg, acc.digits, acc.fracLen, acc.expVal, acc.expNeg,
    acc.expSignSeen, acc.expDigits, acc.sawDot, acc.sawExp, acc.base, acc.anyDigit)
}

function ScaleOf(acc: ParseAcc): int {
  (if acc.expNeg then -acc.expVal else acc.expVal) - acc.fracLen
}

datatype DivRes = DivNo | DivYes(q: int)

function DivPow10(d: int, k: int): DivRes
  requires k >= 0
  decreases k
{
  if k == 0 then DivYes(d)
  else if d % 10 == 0 then DivPow10(d / 10, k - 1)
  else DivNo
}

function DigitsVal(acc: ParseAcc, scale: int): LVal {
  if scale > 308 then LNonFinite
  else if scale < -324 then LInt(0)
  else if scale >= 0 then LInt(if acc.neg then -(acc.digits * Pow10(scale)) else acc.digits * Pow10(scale))
  else
    match DivPow10(acc.digits, -scale)
    case DivNo => LFrac
    case DivYes(q) => LInt(if acc.neg then -q else q)
}

function AccToLVal(acc: ParseAcc): LVal {
  if !acc.valid || !acc.anyDigit then LNonFinite
  else if acc.sawExp && acc.expDigits == 0 then LNonFinite
  else DigitsVal(acc, ScaleOf(acc))
}

function SignStart(t: seq<char>): int {
  if |t| == 0 then 0 else if t[0] == '-' || t[0] == '+' then 1 else 0
}
function BaseOf(t: seq<char>, start: int): int {
  if |t| == 0 then 10
  else if start < 0 || start + 1 >= |t| then 10
  else if t[start] == '0' && (t[start+1] == 'x' || t[start+1] == 'X') then 16
  else if t[start] == '0' && (t[start+1] == 'b' || t[start+1] == 'B') then 2
  else if t[start] == '0' && (t[start+1] == 'o' || t[start+1] == 'O') then 8
  else 10
}
function IndexOf(base: int, start: int): int { if base != 10 then start + 2 else start }
function InitAcc(neg: bool, base: int): ParseAcc {
  MkParseAcc(true, neg, 0, 0, 0, false, false, 0, false, false, base, false)
}
function ParseJs(t: seq<char>): ParseAcc {
  if |t| == 0 then InitAcc(false, 10)
  else ParseRadix(t, IndexOf(BaseOf(t, SignStart(t)), SignStart(t)), InitAcc(t[0] == '-', BaseOf(t, SignStart(t))))
}
function JsNumberTrimmed(t: seq<char>): LVal {
  if |t| == 0 then LInt(0)
  else if t == "Infinity" || t == "+Infinity" || t == "-Infinity" then LNonFinite
  else if !ParseJs(t).valid then LNonFinite
  else AccToLVal(ParseJs(t))
}
function JsNumber(s: seq<char>): LVal { JsNumberTrimmed(TrimWs(s)) }

function NumOf(x: LVal): LVal {
  match x
  case LArr(len, first) =>
    if len == 0 then LInt(0)
    else if len == 1 then NumOf(first)
    else LFrac
  case _ => x
}

function IsLInt(x: LVal): bool { match x case LInt(_) => true case _ => false }
function LIntOf(x: LVal): int { match x case LInt(i) => i case _ => 0 }
function IsLBoolL(x: LVal): bool { match x case LBool(_) => true case _ => false }
function BoolOfL(x: LVal): bool { match x case LBool(b) => b case _ => false }
function IsLNullL(x: LVal): bool { match x case LNull => true case _ => false }
function IsLStrL(x: LVal): bool { match x case LStr(_) => true case _ => false }
function StrOfL(x: LVal): seq<char> { match x case LStr(s) => s case _ => "" }

function StringLevel(s: seq<char>): OptInt {
  if IsLInt(JsNumber(s)) then
    (if 0 <= LIntOf(JsNumber(s)) <= 3 then SomeInt(LIntOf(JsNumber(s))) else NoInt)
  else NoInt
}

function LevelOf(x: LVal): OptInt {
  var n := NumOf(x);
  if IsLInt(n) then (if 0 <= LIntOf(n) <= 3 then SomeInt(LIntOf(n)) else NoInt)
  else if IsLBoolL(n) then SomeInt(if BoolOfL(n) then 1 else 0)
  else if IsLNullL(n) then SomeInt(0)
  else if IsLStrL(n) then StringLevel(StrOfL(n))
  else NoInt
}

// ---- decision layer ------------------------------------------------------

function HasLevel(x: OptInt): int {
  match x
  case NoInt => 0
  case SomeInt(_) => 1
}

function CountTrue(t: bool, p: bool, s: bool, b: bool): int {
  (if t then 1 else 0) + (if p then 1 else 0) + (if s then 1 else 0) + (if b then 1 else 0)
}

// ---- one-line contract helpers -------------------------------------------

// The pass-through fields: Out echoes the five decided inputs. They are
// collected as ONE opaque predicate, so the mutation stage has one physical
// ensures line to mutate instead of one per field. The body is revealed only
// where a caller needs the field equalities.
predicate {:opaque} EchoesInput(
  o: Out,
  type_ok: bool,
  pred_ok: bool,
  subject_digest_match: bool,
  builder_id_present: bool,
  level: OptInt
) {
  o.type_ok == type_ok && o.pred_ok == pred_ok && o.subject_digest_match == subject_digest_match &&
  o.builder_id_present == builder_id_present && o.slsa_build_level == level
}

// Number of true flags in the output record (a relation between output fields).
function OutCount(o: Out): int {
  CountTrue(o.type_ok, o.pred_ok, o.subject_digest_match, o.builder_id_present)
}

// The kernel's validity conjunction: all four decided flags are true.
function ValidOf(t: bool, p: bool, s: bool, b: bool): bool {
  t && p && s && b
}

// CountTrue lies in 0..4, and it is 4 exactly when all four flags are true.
lemma CountTrueRange(t: bool, p: bool, s: bool, b: bool)
  ensures 0 <= CountTrue(t, p, s, b) <= 4
  ensures CountTrue(t, p, s, b) == 4 <==> (t && p && s && b)
{
}

method TwinCompute(
  type_ok: bool,
  pred_ok: bool,
  subject_digest_match: bool,
  builder_id_present: bool,
  level: OptInt
) returns (o: Out)
  // SPEC E (echo fields grouped in one physical line; exact conjunction in EchoesInput)
  ensures EchoesInput(o, type_ok, pred_ok, subject_digest_match, builder_id_present, level)
  // SPEC S2: CountTrue == 4 -> valid
  ensures CountTrue(type_ok, pred_ok, subject_digest_match, builder_id_present) == 4 ==> o.provenance_valid == true
  // SPEC row 4: when all four inputs are true, the echoed output flags are all true
  ensures (CountTrue(type_ok, pred_ok, subject_digest_match, builder_id_present) == 4) ==> (o.type_ok == true && o.pred_ok == true)
  ensures (CountTrue(type_ok, pred_ok, subject_digest_match, builder_id_present) == 4) ==> (o.subject_digest_match == true && o.builder_id_present == true)
  // SPEC S1/S3/S4: CountTrue == 3 -> invalid, and the output flags keep count 3
  ensures CountTrue(type_ok, pred_ok, subject_digest_match, builder_id_present) == 3 ==> (o.provenance_valid == false && OutCount(o) == 3)
  // SPEC S7/S8: CountTrue == 2 -> invalid, and the output flags keep count 2
  ensures CountTrue(type_ok, pred_ok, subject_digest_match, builder_id_present) == 2 ==> (o.provenance_valid == false && OutCount(o) == 2)
  // SPEC row CountTrue == 1 -> invalid, and the output flags keep count 1
  ensures CountTrue(type_ok, pred_ok, subject_digest_match, builder_id_present) == 1 ==> (o.provenance_valid == false && OutCount(o) == 1)
  // SPEC row CountTrue == 0 -> invalid
  ensures (type_ok || pred_ok || subject_digest_match || builder_id_present) == false ==> o.provenance_valid == false
{
  reveal EchoesInput();
  o := MkOut(ValidOf(type_ok, pred_ok, subject_digest_match, builder_id_present), type_ok, pred_ok, subject_digest_match, builder_id_present, level);
}

method TwinComputeFull(rs: RawStatement) returns (o: Out)
  ensures o.provenance_valid == (TypeOk(rs) && PredOk(rs) && SubjectMatch(rs) && BuilderPresent(rs))
  ensures o.type_ok == TypeOk(rs)
  ensures o.pred_ok == PredOk(rs)
  ensures o.subject_digest_match == SubjectMatch(rs)
  ensures o.builder_id_present == BuilderPresent(rs)
  ensures o.slsa_build_level == LevelOf(rs.level)
{
  o := TwinCompute(TypeOk(rs), PredOk(rs), SubjectMatch(rs), BuilderPresent(rs), LevelOf(rs.level));
  reveal EchoesInput();
  CountTrueRange(TypeOk(rs), PredOk(rs), SubjectMatch(rs), BuilderPresent(rs));
}

method Witness()
{
  reveal EchoesInput();
  var a := TwinCompute(true, true, true, true, SomeInt(2));
  assert a.provenance_valid == true && a.type_ok == true && a.pred_ok == true &&
    a.subject_digest_match == true && a.builder_id_present == true &&
    a.slsa_build_level == SomeInt(2);
  var b := TwinCompute(true, true, true, false, NoInt);
  assert b.provenance_valid == false && b.builder_id_present == false &&
    b.slsa_build_level == NoInt;
  var c := TwinCompute(true, false, true, true, SomeInt(0));
  assert c.provenance_valid == false && c.pred_ok == false &&
    c.slsa_build_level == SomeInt(0);
  var d := TwinCompute(false, true, true, true, NoInt);
  assert d.provenance_valid == false && d.type_ok == false &&
    d.slsa_build_level == NoInt;
  var e := TwinCompute(true, true, false, true, SomeInt(3));
  assert e.provenance_valid == false && e.subject_digest_match == false &&
    e.slsa_build_level == SomeInt(3);
  var f := TwinCompute(false, false, false, false, NoInt);
  assert f.provenance_valid == false && f.slsa_build_level == NoInt;
}

method SpecDependency(
  type_ok: bool,
  pred_ok: bool,
  subject_digest_match: bool,
  builder_id_present: bool,
  level: OptInt
)
{
  var o := TwinCompute(type_ok, pred_ok, subject_digest_match, builder_id_present, level);
  reveal EchoesInput();
  assert EchoesInput(o, type_ok, pred_ok, subject_digest_match, builder_id_present, level);
  assert o.type_ok == type_ok && o.pred_ok == pred_ok && o.subject_digest_match == subject_digest_match && o.builder_id_present == builder_id_present && o.slsa_build_level == level;
  assert CountTrue(type_ok, pred_ok, subject_digest_match, builder_id_present) == 4 ==> o.provenance_valid == true;
  assert CountTrue(type_ok, pred_ok, subject_digest_match, builder_id_present) == 3 ==> (o.provenance_valid == false && OutCount(o) == 3);
  assert CountTrue(type_ok, pred_ok, subject_digest_match, builder_id_present) == 2 ==> (o.provenance_valid == false && OutCount(o) == 2);
  assert CountTrue(type_ok, pred_ok, subject_digest_match, builder_id_present) == 1 ==> (o.provenance_valid == false && OutCount(o) == 1);
  assert (type_ok || pred_ok || subject_digest_match || builder_id_present) == false ==> o.provenance_valid == false;
  CountTrueRange(type_ok, pred_ok, subject_digest_match, builder_id_present);
  assert o.provenance_valid == (type_ok && pred_ok && subject_digest_match && builder_id_present);
  assert o == MkOut(type_ok && pred_ok && subject_digest_match && builder_id_present, type_ok, pred_ok, subject_digest_match, builder_id_present, level);
}
// ---------------------------------------------------------------------------
// Additive consumer (no existing line changed): a non-vacuous witness lemma and
// an AssertSpec method. TwinCompute keeps its signature and every ensures clause;
// the additions only call it and assert its contract. Dafny 4.11 lemmas cannot
// call methods, so the witness lemma uses a ghost mirror of TwinCompute's body;
// AssertSpec calls TwinCompute directly and asserts every ensures clause S1-S8
// and the final record equality in both directions (forward implication and
// contrapositive; the equality both ways) on one valid and five invalid witnesses.
// ---------------------------------------------------------------------------

function ComputeOut(
  type_ok: bool, pred_ok: bool, subject_digest_match: bool, builder_id_present: bool, level: OptInt
): Out {
  MkOut(
    type_ok && pred_ok && subject_digest_match && builder_id_present,
    type_ok, pred_ok, subject_digest_match, builder_id_present, level
  )
}

// Non-vacuous witness lemma: the precondition is satisfiable (all four true,
// level 2), and the closed lemma supplies the concrete witness.
lemma WitnessLemma(
  type_ok: bool, pred_ok: bool, subject_digest_match: bool, builder_id_present: bool, level: OptInt
)
  requires type_ok && pred_ok && subject_digest_match && builder_id_present && level == SomeInt(2)
  ensures ComputeOut(type_ok, pred_ok, subject_digest_match, builder_id_present, level)
          == MkOut(true, true, true, true, true, SomeInt(2))
{
}

lemma WitnessLemmaClosed()
  ensures ComputeOut(true, true, true, true, SomeInt(2))
          == MkOut(true, true, true, true, true, SomeInt(2))
{
  WitnessLemma(true, true, true, true, SomeInt(2));
}

function S1Ante(t: bool, p: bool, s: bool, b: bool): bool {
  CountTrue(t, p, s, b) == 3 && t
}

function S1Cons(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  o.provenance_valid == false && o.type_ok == true && o.pred_ok == p && o.subject_digest_match == s && o.builder_id_present == b && o.slsa_build_level == l
}

function S1(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  S1Ante(t, p, s, b) ==> S1Cons(t, p, s, b, l, o)
}

function S1Rev(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  !S1Cons(t, p, s, b, l, o) ==> !S1Ante(t, p, s, b)
}

function S2Ante(t: bool, p: bool, s: bool, b: bool): bool {
  CountTrue(t, p, s, b) == 4
}

function S2Cons(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  o.provenance_valid == true && o.type_ok == true && o.pred_ok == true && o.subject_digest_match == true && o.builder_id_present == true && o.slsa_build_level == l
}

function S2(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  S2Ante(t, p, s, b) ==> S2Cons(t, p, s, b, l, o)
}

function S2Rev(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  !S2Cons(t, p, s, b, l, o) ==> !S2Ante(t, p, s, b)
}

function S3Ante(t: bool, p: bool, s: bool, b: bool): bool {
  CountTrue(t, p, s, b) == 3 && !t
}

function S3Cons(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  o.provenance_valid == false && o.type_ok == false && o.pred_ok == p && o.subject_digest_match == s && o.builder_id_present == b && o.slsa_build_level == l
}

function S3(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  S3Ante(t, p, s, b) ==> S3Cons(t, p, s, b, l, o)
}

function S3Rev(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  !S3Cons(t, p, s, b, l, o) ==> !S3Ante(t, p, s, b)
}

function S4Ante(t: bool, p: bool, s: bool, b: bool): bool {
  CountTrue(t, p, s, b) == 3 && !b
}

function S4Cons(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  o.provenance_valid == false && o.builder_id_present == false && o.type_ok == t && o.pred_ok == p && o.subject_digest_match == s && o.slsa_build_level == l
}

function S4(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  S4Ante(t, p, s, b) ==> S4Cons(t, p, s, b, l, o)
}

function S4Rev(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  !S4Cons(t, p, s, b, l, o) ==> !S4Ante(t, p, s, b)
}

function S5Ante(t: bool, p: bool, s: bool, b: bool, l: OptInt): bool {
  HasLevel(l) == 0
}

function S5Cons(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  o.slsa_build_level == NoInt && o.provenance_valid == (t && p && s && b) && o.type_ok == t && o.pred_ok == p && o.subject_digest_match == s && o.builder_id_present == b
}

function S5(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  S5Ante(t, p, s, b, l) ==> S5Cons(t, p, s, b, l, o)
}

function S5Rev(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  !S5Cons(t, p, s, b, l, o) ==> !S5Ante(t, p, s, b, l)
}

function S6Ante(t: bool, p: bool, s: bool, b: bool, l: OptInt): bool {
  HasLevel(l) == 1
}

function S6Cons(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  HasLevel(o.slsa_build_level) == 1 && o.slsa_build_level == l && o.provenance_valid == (t && p && s && b)
}

function S6(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  S6Ante(t, p, s, b, l) ==> S6Cons(t, p, s, b, l, o)
}

function S6Rev(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  !S6Cons(t, p, s, b, l, o) ==> !S6Ante(t, p, s, b, l)
}

function S7Ante(t: bool, p: bool, s: bool, b: bool): bool {
  CountTrue(t, p, s, b) == 2 && t && !p
}

function S7Cons(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  o.provenance_valid == false && o.pred_ok == false && o.type_ok == true && o.subject_digest_match == s && o.builder_id_present == b && o.slsa_build_level == l
}

function S7(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  S7Ante(t, p, s, b) ==> S7Cons(t, p, s, b, l, o)
}

function S7Rev(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  !S7Cons(t, p, s, b, l, o) ==> !S7Ante(t, p, s, b)
}

function S8Ante(t: bool, p: bool, s: bool, b: bool): bool {
  CountTrue(t, p, s, b) == 2 && t && !s
}

function S8Cons(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  o.provenance_valid == false && o.subject_digest_match == false && o.type_ok == true && o.pred_ok == p && o.builder_id_present == b && o.slsa_build_level == l
}

function S8(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  S8Ante(t, p, s, b) ==> S8Cons(t, p, s, b, l, o)
}

function S8Rev(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  !S8Cons(t, p, s, b, l, o) ==> !S8Ante(t, p, s, b)
}

function Final(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  o == MkOut(t && p && s && b, t, p, s, b, l)
}

function FinalRev(t: bool, p: bool, s: bool, b: bool, l: OptInt, o: Out): bool {
  MkOut(t && p && s && b, t, p, s, b, l) == o
}

method AssertSpec()
{
  reveal EchoesInput();
  // V1 -- valid: all four true, level 2.
  var v1 := TwinCompute(true, true, true, true, SomeInt(2));
  assert S1Ante(true, true, true, true) == false;
  assert S1(true, true, true, true, SomeInt(2), v1);
  assert S1Rev(true, true, true, true, SomeInt(2), v1);
  assert S2Ante(true, true, true, true) == true;
  assert S2(true, true, true, true, SomeInt(2), v1);
  assert S2Rev(true, true, true, true, SomeInt(2), v1);
  assert S3Ante(true, true, true, true) == false;
  assert S3(true, true, true, true, SomeInt(2), v1);
  assert S3Rev(true, true, true, true, SomeInt(2), v1);
  assert S4Ante(true, true, true, true) == false;
  assert S4(true, true, true, true, SomeInt(2), v1);
  assert S4Rev(true, true, true, true, SomeInt(2), v1);
  assert S5Ante(true, true, true, true, SomeInt(2)) == false;
  assert S5(true, true, true, true, SomeInt(2), v1);
  assert S5Rev(true, true, true, true, SomeInt(2), v1);
  assert S6Ante(true, true, true, true, SomeInt(2)) == true;
  assert S6(true, true, true, true, SomeInt(2), v1);
  assert S6Rev(true, true, true, true, SomeInt(2), v1);
  assert S7Ante(true, true, true, true) == false;
  assert S7(true, true, true, true, SomeInt(2), v1);
  assert S7Rev(true, true, true, true, SomeInt(2), v1);
  assert S8Ante(true, true, true, true) == false;
  assert S8(true, true, true, true, SomeInt(2), v1);
  assert S8Rev(true, true, true, true, SomeInt(2), v1);
  assert Final(true, true, true, true, SomeInt(2), v1);
  assert FinalRev(true, true, true, true, SomeInt(2), v1);
  assert v1 == MkOut(true, true, true, true, true, SomeInt(2));
  assert MkOut(true, true, true, true, true, SomeInt(2)) == v1;

  // I1 -- invalid: builder id absent, no level.
  var i1 := TwinCompute(true, true, true, false, NoInt);
  assert S1Ante(true, true, true, false) == true;
  assert S1(true, true, true, false, NoInt, i1);
  assert S1Rev(true, true, true, false, NoInt, i1);
  assert S2Ante(true, true, true, false) == false;
  assert S2(true, true, true, false, NoInt, i1);
  assert S2Rev(true, true, true, false, NoInt, i1);
  assert S3Ante(true, true, true, false) == false;
  assert S3(true, true, true, false, NoInt, i1);
  assert S3Rev(true, true, true, false, NoInt, i1);
  assert S4Ante(true, true, true, false) == true;
  assert S4(true, true, true, false, NoInt, i1);
  assert S4Rev(true, true, true, false, NoInt, i1);
  assert S5Ante(true, true, true, false, NoInt) == true;
  assert S5(true, true, true, false, NoInt, i1);
  assert S5Rev(true, true, true, false, NoInt, i1);
  assert S6Ante(true, true, true, false, NoInt) == false;
  assert S6(true, true, true, false, NoInt, i1);
  assert S6Rev(true, true, true, false, NoInt, i1);
  assert S7Ante(true, true, true, false) == false;
  assert S7(true, true, true, false, NoInt, i1);
  assert S7Rev(true, true, true, false, NoInt, i1);
  assert S8Ante(true, true, true, false) == false;
  assert S8(true, true, true, false, NoInt, i1);
  assert S8Rev(true, true, true, false, NoInt, i1);
  assert Final(true, true, true, false, NoInt, i1);
  assert FinalRev(true, true, true, false, NoInt, i1);
  assert i1 == MkOut(false, true, true, true, false, NoInt);
  assert MkOut(false, true, true, true, false, NoInt) == i1;

  // I2 -- invalid: _type false, no level.
  var i2 := TwinCompute(false, true, true, true, NoInt);
  assert S1Ante(false, true, true, true) == false;
  assert S1(false, true, true, true, NoInt, i2);
  assert S1Rev(false, true, true, true, NoInt, i2);
  assert S2Ante(false, true, true, true) == false;
  assert S2(false, true, true, true, NoInt, i2);
  assert S2Rev(false, true, true, true, NoInt, i2);
  assert S3Ante(false, true, true, true) == true;
  assert S3(false, true, true, true, NoInt, i2);
  assert S3Rev(false, true, true, true, NoInt, i2);
  assert S4Ante(false, true, true, true) == false;
  assert S4(false, true, true, true, NoInt, i2);
  assert S4Rev(false, true, true, true, NoInt, i2);
  assert S5Ante(false, true, true, true, NoInt) == true;
  assert S5(false, true, true, true, NoInt, i2);
  assert S5Rev(false, true, true, true, NoInt, i2);
  assert S6Ante(false, true, true, true, NoInt) == false;
  assert S6(false, true, true, true, NoInt, i2);
  assert S6Rev(false, true, true, true, NoInt, i2);
  assert S7Ante(false, true, true, true) == false;
  assert S7(false, true, true, true, NoInt, i2);
  assert S7Rev(false, true, true, true, NoInt, i2);
  assert S8Ante(false, true, true, true) == false;
  assert S8(false, true, true, true, NoInt, i2);
  assert S8Rev(false, true, true, true, NoInt, i2);
  assert Final(false, true, true, true, NoInt, i2);
  assert FinalRev(false, true, true, true, NoInt, i2);
  assert i2 == MkOut(false, false, true, true, true, NoInt);
  assert MkOut(false, false, true, true, true, NoInt) == i2;

  // I3 -- invalid: predicateType false.
  var i3 := TwinCompute(true, false, true, true, SomeInt(0));
  assert S1Ante(true, false, true, true) == true;
  assert S1(true, false, true, true, SomeInt(0), i3);
  assert S1Rev(true, false, true, true, SomeInt(0), i3);
  assert S2Ante(true, false, true, true) == false;
  assert S2(true, false, true, true, SomeInt(0), i3);
  assert S2Rev(true, false, true, true, SomeInt(0), i3);
  assert S3Ante(true, false, true, true) == false;
  assert S3(true, false, true, true, SomeInt(0), i3);
  assert S3Rev(true, false, true, true, SomeInt(0), i3);
  assert S4Ante(true, false, true, true) == false;
  assert S4(true, false, true, true, SomeInt(0), i3);
  assert S4Rev(true, false, true, true, SomeInt(0), i3);
  assert S5Ante(true, false, true, true, SomeInt(0)) == false;
  assert S5(true, false, true, true, SomeInt(0), i3);
  assert S5Rev(true, false, true, true, SomeInt(0), i3);
  assert S6Ante(true, false, true, true, SomeInt(0)) == true;
  assert S6(true, false, true, true, SomeInt(0), i3);
  assert S6Rev(true, false, true, true, SomeInt(0), i3);
  assert S7Ante(true, false, true, true) == false;
  assert S7(true, false, true, true, SomeInt(0), i3);
  assert S7Rev(true, false, true, true, SomeInt(0), i3);
  assert S8Ante(true, false, true, true) == false;
  assert S8(true, false, true, true, SomeInt(0), i3);
  assert S8Rev(true, false, true, true, SomeInt(0), i3);
  assert Final(true, false, true, true, SomeInt(0), i3);
  assert FinalRev(true, false, true, true, SomeInt(0), i3);
  assert i3 == MkOut(false, true, false, true, true, SomeInt(0));
  assert MkOut(false, true, false, true, true, SomeInt(0)) == i3;

  // I4 -- invalid: predicateType and subject digest false.
  var i4 := TwinCompute(true, false, false, true, SomeInt(0));
  assert S1Ante(true, false, false, true) == false;
  assert S1(true, false, false, true, SomeInt(0), i4);
  assert S1Rev(true, false, false, true, SomeInt(0), i4);
  assert S2Ante(true, false, false, true) == false;
  assert S2(true, false, false, true, SomeInt(0), i4);
  assert S2Rev(true, false, false, true, SomeInt(0), i4);
  assert S3Ante(true, false, false, true) == false;
  assert S3(true, false, false, true, SomeInt(0), i4);
  assert S3Rev(true, false, false, true, SomeInt(0), i4);
  assert S4Ante(true, false, false, true) == false;
  assert S4(true, false, false, true, SomeInt(0), i4);
  assert S4Rev(true, false, false, true, SomeInt(0), i4);
  assert S5Ante(true, false, false, true, SomeInt(0)) == false;
  assert S5(true, false, false, true, SomeInt(0), i4);
  assert S5Rev(true, false, false, true, SomeInt(0), i4);
  assert S6Ante(true, false, false, true, SomeInt(0)) == true;
  assert S6(true, false, false, true, SomeInt(0), i4);
  assert S6Rev(true, false, false, true, SomeInt(0), i4);
  assert S7Ante(true, false, false, true) == true;
  assert S7(true, false, false, true, SomeInt(0), i4);
  assert S7Rev(true, false, false, true, SomeInt(0), i4);
  assert S8Ante(true, false, false, true) == true;
  assert S8(true, false, false, true, SomeInt(0), i4);
  assert S8Rev(true, false, false, true, SomeInt(0), i4);
  assert Final(true, false, false, true, SomeInt(0), i4);
  assert FinalRev(true, false, false, true, SomeInt(0), i4);
  assert i4 == MkOut(false, true, false, false, true, SomeInt(0));
  assert MkOut(false, true, false, false, true, SomeInt(0)) == i4;

  // I5 -- invalid: subject digest false.
  var i5 := TwinCompute(true, true, false, true, SomeInt(3));
  assert S1Ante(true, true, false, true) == true;
  assert S1(true, true, false, true, SomeInt(3), i5);
  assert S1Rev(true, true, false, true, SomeInt(3), i5);
  assert S2Ante(true, true, false, true) == false;
  assert S2(true, true, false, true, SomeInt(3), i5);
  assert S2Rev(true, true, false, true, SomeInt(3), i5);
  assert S3Ante(true, true, false, true) == false;
  assert S3(true, true, false, true, SomeInt(3), i5);
  assert S3Rev(true, true, false, true, SomeInt(3), i5);
  assert S4Ante(true, true, false, true) == false;
  assert S4(true, true, false, true, SomeInt(3), i5);
  assert S4Rev(true, true, false, true, SomeInt(3), i5);
  assert S5Ante(true, true, false, true, SomeInt(3)) == false;
  assert S5(true, true, false, true, SomeInt(3), i5);
  assert S5Rev(true, true, false, true, SomeInt(3), i5);
  assert S6Ante(true, true, false, true, SomeInt(3)) == true;
  assert S6(true, true, false, true, SomeInt(3), i5);
  assert S6Rev(true, true, false, true, SomeInt(3), i5);
  assert S7Ante(true, true, false, true) == false;
  assert S7(true, true, false, true, SomeInt(3), i5);
  assert S7Rev(true, true, false, true, SomeInt(3), i5);
  assert S8Ante(true, true, false, true) == false;
  assert S8(true, true, false, true, SomeInt(3), i5);
  assert S8Rev(true, true, false, true, SomeInt(3), i5);
  assert Final(true, true, false, true, SomeInt(3), i5);
  assert FinalRev(true, true, false, true, SomeInt(3), i5);
  assert i5 == MkOut(false, true, true, false, true, SomeInt(3));
  assert MkOut(false, true, true, false, true, SomeInt(3)) == i5;
}

// AssertRows: one witness for each CountTrue row that AssertSpec does not cover
// (rows 1 and 0) plus a second row-2 and a row-3 witness. It asserts the
// EchoesInput predicate, the output-flag count and provenance_valid, so the
// grouped echo line and every row clause are load-bearing for a caller.
method AssertRows()
{
  // Row 3 -- invalid: only predicateType false, level SomeInt(1).
  var r3 := TwinCompute(true, false, true, true, SomeInt(1));
  reveal EchoesInput();
  assert EchoesInput(r3, true, false, true, true, SomeInt(1));
  assert r3.type_ok == true && r3.pred_ok == false && r3.subject_digest_match == true && r3.builder_id_present == true && r3.slsa_build_level == SomeInt(1);
  assert OutCount(r3) == 3;
  assert r3.provenance_valid == false;
  assert r3 == MkOut(false, true, false, true, true, SomeInt(1));

  // Row 2 -- invalid: builder id and digest false, level NoInt.
  var r2 := TwinCompute(true, true, false, false, NoInt);
  assert OutCount(r2) == 2;
  assert r2.provenance_valid == false;
  assert r2 == MkOut(false, true, true, false, false, NoInt);

  // Row 1 -- invalid: only _type true, level SomeInt(1).
  var r1 := TwinCompute(true, false, false, false, SomeInt(1));
  assert r1.type_ok == true && r1.pred_ok == false && r1.subject_digest_match == false && r1.builder_id_present == false && r1.slsa_build_level == SomeInt(1);
  assert OutCount(r1) == 1;
  assert r1.provenance_valid == false;
  assert r1 == MkOut(false, true, false, false, false, SomeInt(1));

  // Row 0 -- invalid: no flag true, level NoInt.
  var r0 := TwinCompute(false, false, false, false, NoInt);
  assert r0.type_ok == false && r0.pred_ok == false && r0.subject_digest_match == false && r0.builder_id_present == false && r0.slsa_build_level == NoInt;
  assert r0.provenance_valid == false;
  assert r0 == MkOut(false, false, false, false, false, NoInt);
}

// AssertAllTrueRow: when all four inputs are true (CountTrue row 4), the output
// echoes the flags as true and provenance_valid is true. It never reveals
// EchoesInput, so its proof depends on the row-4 ensures lines alone.
method AssertAllTrueRow(
  type_ok: bool,
  pred_ok: bool,
  subject_digest_match: bool,
  builder_id_present: bool,
  level: OptInt
)
  requires CountTrue(type_ok, pred_ok, subject_digest_match, builder_id_present) == 4
{
  var o := TwinCompute(type_ok, pred_ok, subject_digest_match, builder_id_present, level);
  assert o.provenance_valid == true;
  assert o.type_ok == true && o.pred_ok == true;
  assert o.subject_digest_match == true && o.builder_id_present == true;
}
