// ISO 20022 PQC readiness checker model (exact rational arithmetic with 1-decimal rounding).

type PosInt = x: int | x > 0 witness 1
datatype Rat = Rat(num: int, den: PosInt)
datatype OptRat = NoRat | SomeRat(r: Rat)
datatype OptBool = NoBool | SomeBool(b: bool)

datatype JsVal =
  | JsUndef
  | JsNull
  | JsBool(b: bool)
  | JsNum(raw: string)
  | JsNaN
  | JsStr(s: string)
  | JsOther(json: string)

datatype RawNum =
  | RawUndef
  | RawNull
  | RawVal(r: OptRat)

datatype RawMsgTypes =
  | MsgTypesUndef
  | MsgTypesNull
  | MsgTypesArr(elems: seq<JsVal>)
  | MsgTypesStr(s: string)
  | MsgTypesOther

datatype Input = Input(
  messaging_is_null: bool,
  signature_scheme: JsVal,
  bah_present: OptBool,
  max_message_size_bytes: RawNum,
  message_types: RawMsgTypes,
  pqc_algorithm: JsVal,
  hndl_priority_ref: JsVal
)

datatype Output = Output(
  readiness_score: int,
  current_sig_bytes: PosInt,
  new_sig_bytes: int,
  new_message_size_bytes: OptRat,
  size_breach: bool,
  bloat_factor: Rat,
  affected_message_types: seq<JsVal>,
  bis_leap_ref: string,
  bis_leap_bloat_factor: Rat,
  pqc_algorithm_used: JsVal,
  bah_wrapper_bytes: int,
  ml_dsa_44: int,
  ml_dsa_65: int,
  ml_dsa_87: int,
  hndl_priority_ref_out: JsVal,
  reference_version: string,
  note: string
)

datatype Result = Outside | Computed(o: Output)

const DEFAULT_SCHEME: string := "RSA2048"
const DEFAULT_PQC_ALG: string := "ML-DSA-65"
const DEFAULT_MAX_MSG_BYTES: int := 32768
const RSA2048_SIG_BYTES: PosInt := 256
const ECDSA256_SIG_BYTES: PosInt := 72
const ML_DSA_44_BYTES: PosInt := 2420
const ML_DSA_65_BYTES: PosInt := 3309
const ML_DSA_87_BYTES: PosInt := 4627
const BAH_WRAPPER_BYTES: int := 512
const BIS_LEAP_BLOAT_FACTOR: Rat := Rat(129, 10)
const ROUND1_SCALE: PosInt := 10

const BIS_LEAP_REF: string := "BIS Project Leap Phase 2 (verify current)"
const REFERENCE_VERSION: string := "2026-06"
const NOTE_TEXT: string := "DECISION-SUPPORT DRAFT. BIS Project Leap Phase 2 bloat factor is indicative for BAH-level context — verify exact figures against the current BIS publication. ML-DSA sizes from NIST FIPS 204 (Aug 2024). BAH wrapper bytes are approximate; verify against current SWIFT messaging guidance."

const JS_PROTO_KEYS: set<string> := {
  "constructor",
  "__defineGetter__",
  "__defineSetter__",
  "hasOwnProperty",
  "__lookupGetter__",
  "__lookupSetter__",
  "isPrototypeOf",
  "propertyIsEnumerable",
  "toString",
  "valueOf",
  "__proto__",
  "toLocaleString"
}

predicate IsProtoKey(v: JsVal)
{
  v.JsStr? && v.s in JS_PROTO_KEYS
}

predicate JsTruthy(v: JsVal)
{
  match v
  case JsUndef => false
  case JsNull => false
  case JsBool(b) => b
  case JsNum(r) => r != "0" && r != "-0"
  case JsNaN => false
  case JsStr(s) => |s| > 0
  case JsOther(_) => true
}

function BoolOr(x: OptBool, def: bool): bool
{
  if x.NoBool? then def else x.b
}

predicate IsOutsideInput(inp: Input)
{
  inp.messaging_is_null ||
  inp.message_types.MsgTypesNull? ||
  (inp.message_types.MsgTypesStr? && |inp.message_types.s| > 0) ||
  IsProtoKey(inp.signature_scheme) ||
  IsProtoKey(inp.pqc_algorithm) ||
  (BoolOr(inp.bah_present, false) && !inp.signature_scheme.JsUndef? && !inp.signature_scheme.JsStr?) ||
  (!BoolOr(inp.bah_present, false) && !inp.pqc_algorithm.JsUndef? && !inp.pqc_algorithm.JsStr?)
}

function EffectiveScheme(v: JsVal): JsVal
{
  if v.JsUndef? then JsStr(DEFAULT_SCHEME) else v
}

function EffectiveAlg(v: JsVal): JsVal
{
  if v.JsUndef? then JsStr(DEFAULT_PQC_ALG) else v
}

function EffectiveMsgTypes(mt: RawMsgTypes): seq<JsVal>
{
  match mt
  case MsgTypesArr(elems) => elems
  case _ => []
}

function MaxMsgBytes(x: RawNum): OptRat
{
  match x
  case RawUndef => SomeRat(Rat(DEFAULT_MAX_MSG_BYTES, 1))
  case RawNull => SomeRat(Rat(0, 1))
  case RawVal(r) => r
}

function CurrentSigBytes(scheme: JsVal): PosInt
{
  if scheme == JsStr("RSA2048") then RSA2048_SIG_BYTES
  else if scheme == JsStr("ECDSA256") then ECDSA256_SIG_BYTES
  else if scheme == JsStr("ML-DSA-44") then ML_DSA_44_BYTES
  else if scheme == JsStr("ML-DSA-65") then ML_DSA_65_BYTES
  else if scheme == JsStr("ML-DSA-87") then ML_DSA_87_BYTES
  else RSA2048_SIG_BYTES
}

function NewSigBytes(alg: JsVal): PosInt
{
  if alg == JsStr("ML-DSA-44") then ML_DSA_44_BYTES
  else if alg == JsStr("ML-DSA-65") then ML_DSA_65_BYTES
  else if alg == JsStr("ML-DSA-87") then ML_DSA_87_BYTES
  else ML_DSA_65_BYTES
}

function Has87(a: string): bool
  decreases |a|
{
  if |a| < 2 then false
  else (a[0] == '8' && a[1] == '7') || Has87(a[1..])
}

predicate AlgHas87(alg: JsVal)
{
  alg.JsStr? && Has87(alg.s)
}

function RatAddInt(r: Rat, k: int): Rat
{
  Rat(r.num + k * r.den, r.den)
}

function RatSubInt(r: Rat, k: int): Rat
{
  Rat(r.num - k * r.den, r.den)
}

predicate RatGt(a: Rat, b: Rat)
{
  a.num * b.den > b.num * a.den
}

function Round1(r: Rat): Rat
{
  Rat((2 * r.num * ROUND1_SCALE + r.den) / (2 * r.den), ROUND1_SCALE)
}

function ComputeNewMsgSize(mms: OptRat, csb: PosInt, nsb: PosInt, bah: bool): OptRat
{
  if mms.NoRat? then NoRat
  else
    var diff := RatSubInt(mms.r, csb);
    var baseline := if diff.num > 0 then diff else Rat(0, 1);
    SomeRat(RatAddInt(baseline, nsb + (if bah then BAH_WRAPPER_BYTES else 0)))
}

function ComputeReadiness(breach: bool, bah: bool, alg: JsVal, scheme: JsVal): int
{
  var raw := 100
    - (if breach then 30 else 0)
    - (if !bah && AlgHas87(alg) then 20 else 0)
    - (if scheme == JsStr("RSA2048") || scheme == JsStr("ECDSA256") then 10 else 0);
  if raw < 0 then 0 else raw
}

function HndlOut(x: JsVal): JsVal
{
  if JsTruthy(x) then x else JsNull
}

method TwinCompute(inp: Input) returns (res: Result)
  ensures res.Outside? <==> IsOutsideInput(inp)
  ensures res.Computed? ==> res.o.current_sig_bytes == CurrentSigBytes(EffectiveScheme(inp.signature_scheme))
  ensures res.Computed? ==> res.o.new_sig_bytes == NewSigBytes(EffectiveAlg(inp.pqc_algorithm))
  ensures res.Computed? ==> res.o.new_message_size_bytes == ComputeNewMsgSize(MaxMsgBytes(inp.max_message_size_bytes), res.o.current_sig_bytes, res.o.new_sig_bytes, BoolOr(inp.bah_present, false))
  ensures res.Computed? ==> res.o.size_breach == (res.o.new_message_size_bytes.SomeRat? && MaxMsgBytes(inp.max_message_size_bytes).SomeRat? && RatGt(res.o.new_message_size_bytes.r, MaxMsgBytes(inp.max_message_size_bytes).r))
  ensures res.Computed? ==> res.o.bloat_factor == Round1(Rat(res.o.new_sig_bytes, res.o.current_sig_bytes))
  ensures res.Computed? ==> res.o.readiness_score == ComputeReadiness(res.o.size_breach, BoolOr(inp.bah_present, false), EffectiveAlg(inp.pqc_algorithm), EffectiveScheme(inp.signature_scheme))
  ensures res.Computed? ==> res.o.affected_message_types == EffectiveMsgTypes(inp.message_types)
  ensures res.Computed? ==> res.o.bis_leap_ref == BIS_LEAP_REF && res.o.bis_leap_bloat_factor == BIS_LEAP_BLOAT_FACTOR
  ensures res.Computed? ==> res.o.pqc_algorithm_used == EffectiveAlg(inp.pqc_algorithm) && res.o.bah_wrapper_bytes == BAH_WRAPPER_BYTES
  ensures res.Computed? ==> res.o.ml_dsa_44 == ML_DSA_44_BYTES && res.o.ml_dsa_65 == ML_DSA_65_BYTES && res.o.ml_dsa_87 == ML_DSA_87_BYTES
  ensures res.Computed? ==> res.o.hndl_priority_ref_out == HndlOut(inp.hndl_priority_ref)
  ensures res.Computed? ==> res.o.reference_version == REFERENCE_VERSION && res.o.note == NOTE_TEXT
{
  if IsOutsideInput(inp) {
    res := Outside;
    return;
  }

  var scheme := EffectiveScheme(inp.signature_scheme);
  var alg := EffectiveAlg(inp.pqc_algorithm);
  var bah := BoolOr(inp.bah_present, false);
  var mms := MaxMsgBytes(inp.max_message_size_bytes);

  var csb := CurrentSigBytes(scheme);
  var nsb := NewSigBytes(alg);
  var nmsb := ComputeNewMsgSize(mms, csb, nsb, bah);
  var breach := nmsb.SomeRat? && mms.SomeRat? && RatGt(nmsb.r, mms.r);
  var bf := Round1(Rat(nsb, csb));
  var score := ComputeReadiness(breach, bah, alg, scheme);
  var hndl := HndlOut(inp.hndl_priority_ref);

  res := Computed(Output(
    score, csb, nsb, nmsb, breach, bf, EffectiveMsgTypes(inp.message_types),
    BIS_LEAP_REF, BIS_LEAP_BLOAT_FACTOR, alg, BAH_WRAPPER_BYTES,
    ML_DSA_44_BYTES, ML_DSA_65_BYTES, ML_DSA_87_BYTES,
    hndl, REFERENCE_VERSION, NOTE_TEXT
  ));
}

method TwinComputeFull(inp: Input) returns (res: Result)
{
  res := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (res: Result)
{
  res := TwinCompute(inp);
  assert res.Outside? <==> IsOutsideInput(inp);
  if res.Computed? {
    var o := res.o;
    var scheme := EffectiveScheme(inp.signature_scheme);
    var alg := EffectiveAlg(inp.pqc_algorithm);
    var bah := BoolOr(inp.bah_present, false);
    var mms := MaxMsgBytes(inp.max_message_size_bytes);
    assert o.current_sig_bytes == CurrentSigBytes(scheme);
    assert o.new_sig_bytes == NewSigBytes(alg);
    assert o.new_message_size_bytes == ComputeNewMsgSize(mms, o.current_sig_bytes, o.new_sig_bytes, bah);
    assert o.size_breach == (o.new_message_size_bytes.SomeRat? && mms.SomeRat? && RatGt(o.new_message_size_bytes.r, mms.r));
    assert o.bloat_factor == Round1(Rat(o.new_sig_bytes, o.current_sig_bytes));
    assert o.readiness_score == ComputeReadiness(o.size_breach, bah, alg, scheme);
    assert o.affected_message_types == EffectiveMsgTypes(inp.message_types);
    assert o.bis_leap_ref == BIS_LEAP_REF && o.bis_leap_bloat_factor == BIS_LEAP_BLOAT_FACTOR;
    assert o.pqc_algorithm_used == alg && o.bah_wrapper_bytes == BAH_WRAPPER_BYTES;
    assert o.ml_dsa_44 == ML_DSA_44_BYTES && o.ml_dsa_65 == ML_DSA_65_BYTES && o.ml_dsa_87 == ML_DSA_87_BYTES;
    assert o.hndl_priority_ref_out == HndlOut(inp.hndl_priority_ref);
    assert o.reference_version == REFERENCE_VERSION && o.note == NOTE_TEXT;
  }
}

lemma WitnessTablesAndConstants()
  ensures DEFAULT_SCHEME == "RSA2048" && DEFAULT_PQC_ALG == "ML-DSA-65" && DEFAULT_MAX_MSG_BYTES == 32768
  ensures RSA2048_SIG_BYTES == 256 && ECDSA256_SIG_BYTES == 72 && BAH_WRAPPER_BYTES == 512
  ensures ML_DSA_44_BYTES == 2420 && ML_DSA_65_BYTES == 3309 && ML_DSA_87_BYTES == 4627
  ensures BIS_LEAP_BLOAT_FACTOR == Rat(129, 10) && ROUND1_SCALE == 10
  ensures BIS_LEAP_REF == "BIS Project Leap Phase 2 (verify current)" && REFERENCE_VERSION == "2026-06"
  ensures CurrentSigBytes(JsStr("RSA2048")) == 256 && CurrentSigBytes(JsStr("ECDSA256")) == 72
  ensures CurrentSigBytes(JsStr("ML-DSA-44")) == 2420 && CurrentSigBytes(JsStr("ML-DSA-65")) == 3309 && CurrentSigBytes(JsStr("ML-DSA-87")) == 4627
  ensures CurrentSigBytes(JsStr("OTHER")) == 256 && CurrentSigBytes(JsNull) == 256
  ensures NewSigBytes(JsStr("ML-DSA-44")) == 2420 && NewSigBytes(JsStr("ML-DSA-65")) == 3309 && NewSigBytes(JsStr("ML-DSA-87")) == 4627
  ensures NewSigBytes(JsStr("OTHER")) == 3309 && NewSigBytes(JsNull) == 3309
{}

lemma WitnessHelpersAndRounding()
  ensures Has87("ML-DSA-87") && !Has87("ML-DSA-65") && !Has87("8")
  ensures Round1(Rat(3309, 256)) == Rat(129, 10)
  ensures Round1(Rat(4627, 256)) == Rat(181, 10)
  ensures ComputeReadiness(true, false, JsStr("ML-DSA-87"), JsStr("RSA2048")) == 40
  ensures ComputeReadiness(false, true, JsStr("ML-DSA-65"), JsStr("ML-DSA-65")) == 100
  ensures ComputeNewMsgSize(SomeRat(Rat(32768, 1)), 256, 3309, false) == SomeRat(Rat(35821, 1))
  ensures ComputeNewMsgSize(SomeRat(Rat(100, 1)), 256, 3309, true) == SomeRat(Rat(3821, 1))
  ensures ComputeNewMsgSize(NoRat, 256, 3309, false) == NoRat
  ensures HndlOut(JsUndef) == JsNull && HndlOut(JsStr("")) == JsNull && HndlOut(JsBool(false)) == JsNull && HndlOut(JsNum("0")) == JsNull
  ensures HndlOut(JsStr("H1")) == JsStr("H1") && HndlOut(JsOther("{}")) == JsOther("{}") && HndlOut(JsBool(true)) == JsBool(true)
  ensures EffectiveMsgTypes(MsgTypesArr([JsBool(true), JsNum("42"), JsStr("pacs.008")])) == [JsBool(true), JsNum("42"), JsStr("pacs.008")]
  ensures MaxMsgBytes(RawUndef) == SomeRat(Rat(32768, 1)) && MaxMsgBytes(RawNull) == SomeRat(Rat(0, 1))
  ensures IsOutsideInput(Input(true, JsUndef, NoBool, RawUndef, MsgTypesUndef, JsUndef, JsUndef))
  ensures IsOutsideInput(Input(false, JsStr("toString"), NoBool, RawUndef, MsgTypesUndef, JsUndef, JsUndef))
  ensures IsOutsideInput(Input(false, JsUndef, SomeBool(false), RawUndef, MsgTypesUndef, JsNum("1"), JsUndef))
  ensures !IsOutsideInput(Input(false, JsUndef, SomeBool(true), RawUndef, MsgTypesUndef, JsNum("1"), JsOther("{}")))
{
  assert "ML-DSA-87"[7..] == "87";
  assert "ML-DSA-87"[6..] == "-87";
  assert "ML-DSA-87"[5..] == "A-87";
  assert "ML-DSA-87"[4..] == "SA-87";
  assert "ML-DSA-87"[3..] == "DSA-87";
  assert "ML-DSA-87"[2..] == "-DSA-87";
  assert "ML-DSA-87"[1..] == "L-DSA-87";
}
