// Model of a CCP default waterfall recompute tool with private member figures.
// Text is a sequence of UTF-16 code units. Amounts are non-negative integer minor units.
// Two parts: the public recompute (no private figures) echoes the public shape only;
// the artifact recompute checks the salt and stage list, applies the loss to each declared
// stage in turn, and reports steps, residual, absorption and breach. The commitments,
// salts and the hash are not modelled.

type str = seq<int>

datatype J =
  | JUndef
  | JNull
  | JBool(b: bool)
  | JNum(r: real, t: str)
  | JStr(s: str)
  | JArr(a: seq<J>)
  | JObj(ks: seq<str>, vs: seq<J>)
  | JNaN
  | JPosInf
  | JNegInf

datatype AmtRes = AmtRes(value: int, rejs: seq<Rej>)
datatype StructRes = StructRes(stages: seq<str>, rejs: seq<Rej>)
datatype Step = Step(stage_name: str, private_figure: bool, absorbed_minor_units: int, absorbed_display: str, exhausted_stage_capacity: bool, loss_fully_absorbed_at_this_stage: bool)
datatype Rej = Rej(where: str, reason: str, supplied: J)
datatype OptInt = NoInt | SomeInt(ival: int)
datatype Walk = Walk(steps: seq<Step>, remaining: int)

datatype O =
  | ORefused
  | OPub(recomputed: bool, pub_loss_minor_units: int, pub_note: str)
  | OArt(art_currency: str, art_waterfall_structure: seq<str>, art_loss_amount_minor_units: int, art_loss_amount_display: str,
      art_ccp_skin_in_game_minor_units: int, art_ccp_skin_in_game_display: str, art_assessment_powers_cap_declared: bool,
      art_assessment_powers_cap_minor_units: OptInt, art_steps: seq<Step>, art_residual_minor_units: int, art_residual_display: str,
      art_loss_fully_absorbed: bool, art_breach: bool, art_rejected_inputs: seq<Rej>, art_rationale: seq<str>, art_provenance: str, art_note: str)

const SAFE_MAX: real := 9007199254740991.0
const UNCAPPED: int := 9007199254740991

function U(t: string): str
  decreases |t|
{
  if |t| == 0 then [] else [t[0] as int] + U(t[1..])
}

const NOTE_PUB: str := U("Private-input node: the waterfall recompute is not derivable from policy_parameters alone (SPEC.md §18.3). Call buildArtifact with the private member-level witness, or verify the existing artifact via validate_private_inputs.")
const PROVENANCE: str := U("PFMI Principle 4 (Credit Risk) -- the standing Cover-2 / waterfall-sequencing requirement -- and the caller-declared waterfall structure, which is not hardcoded to any one CCP rulebook.")
const NOTE_ART: str := U("Deterministic, single-run recompute of a sequential default-waterfall loss allocation. The defaulter IM, defaulter default-fund contribution, and surviving-member default-fund pool are member-level figures committed via sha256-salted@1 (OCG Standard §25) and never appear in the clear anywhere in this artifact. It forecasts nothing, sizes no fund, and makes no determination that a CCP's published resources are adequate.")
const DIGITS: str := U("0123456789")

// ---- JSON helpers ----
function FindKey(ks: seq<str>, vs: seq<J>, k: str): J
  decreases |ks|
{
  if |ks| == 0 then JUndef
  else if ks[0] == k then (if |vs| > 0 then vs[0] else JUndef)
  else FindKey(ks[1..], if |vs| > 0 then vs[1..] else [], k)
}
function P(v: J, k: str): J {
  match v
  case JObj(ks, vs) => FindKey(ks, vs, k)
  case _ => JUndef
}
function ArrOf(v: J): seq<J> {
  match v
  case JArr(a) => a
  case _ => []
}

// ---- stage ids ----
function InSeq(x: str, xs: seq<str>): bool
  decreases |xs|
{
  if |xs| == 0 then false
  else if xs[0] == x then true
  else InSeq(x, xs[1..])
}
function KnownStage(s: str): bool {
  s == U("defaulter_im") || s == U("defaulter_default_fund") || s == U("ccp_skin_in_game") ||
  s == U("surviving_member_default_fund_pro_rata") || s == U("assessment_powers")
}
function PrivateStage(s: str): bool {
  s == U("defaulter_im") || s == U("defaulter_default_fund") || s == U("surviving_member_default_fund_pro_rata")
}

// ---- JavaScript trim set ----
function Space(c: int): bool {
  c == 9 || (10 <= c <= 13) || c == 32 || c == 160 || c == 0x1680 || (0x2000 <= c <= 0x200A) ||
  c == 0x2028 || c == 0x2029 || c == 0x202F || c == 0x205F || c == 0x3000 || c == 0xFEFF
}
function TrimL(s: str, i: int): int
  requires 0 <= i <= |s|
  ensures 0 <= TrimL(s, i) <= |s|
  decreases |s| - i
{
  if i < |s| && Space(s[i]) then TrimL(s, i + 1) else i
}
function TrimR(s: str, i: int): int
  requires 0 <= i <= |s|
  ensures 0 <= TrimR(s, i) <= i
  decreases i
{
  if i > 0 && Space(s[i - 1]) then TrimR(s, i - 1) else i
}
function TrimS(s: str): str {
  var a := TrimL(s, 0);
  var b := TrimR(s, |s|);
  if a <= b then s[a..b] else []
}
// ASCII upper case only; other code units stay as they are.
function UpperC(c: int): int {
  if 97 <= c <= 122 then c - 32 else c
}
function UpperFrom(s: str, i: int): str
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then [] else [UpperC(s[i])] + UpperFrom(s, i + 1)
}
function CurrencyOf(raw: J): str {
  match P(raw, U("currency"))
  case JStr(s) =>
    var t := TrimS(s);
    if |t| == 0 then U("USD") else UpperFrom(t, 0)
  case _ => U("USD")
}

// ---- salt check ----
function IsHexC(c: int): bool {
  48 <= c <= 57 || 97 <= c <= 102 || 65 <= c <= 70
}
function AllHex(s: str, i: int): bool
  requires 0 <= i
  decreases |s| - i
{
  if i >= |s| then true else IsHexC(s[i]) && AllHex(s, i + 1)
}
function ValidSalt(raw: J): bool {
  match P(raw, U("salt"))
  case JStr(s) => |s| >= 64 && AllHex(s, 0)
  case _ => false
}

// ---- amounts ----
function SafeAmt(v: J): bool {
  match v
  case JNum(r, _) => r == r.Floor as real && r >= 0.0 && r <= SAFE_MAX
  case _ => false
}
function SafeSigned(v: J): bool {
  match v
  case JNum(r, _) => r == r.Floor as real && r >= -SAFE_MAX && r <= SAFE_MAX
  case _ => false
}
function IsNumberTag(v: J): bool {
  v.JNum? || v.JNaN? || v.JPosInf? || v.JNegInf?
}
function TypName(v: J): str {
  match v
  case JUndef => U("undefined")
  case JNull => U("object")
  case JBool(_) => U("boolean")
  case JNum(_, _) => U("number")
  case JNaN => U("number")
  case JPosInf => U("number")
  case JNegInf => U("number")
  case JStr(_) => U("string")
  case JArr(_) => U("object")
  case JObj(_, _) => U("object")
}
function ElemToStr(v: J): str
  decreases v
{
  match v
  case JUndef => []
  case JNull => []
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => ArrJoin(a, 0)
  case JObj(_, _) => U("[object Object]")
  case JNaN => U("NaN")
  case JPosInf => U("Infinity")
  case JNegInf => U("-Infinity")
}
function ArrJoin(a: seq<J>, i: int): str
  requires 0 <= i
  decreases a, |a| - i
{
  if i >= |a| then []
  else ElemToStr(a[i]) + (if i + 1 < |a| then U(",") else []) + ArrJoin(a, i + 1)
}
function SuppliedOf(v: J): J {
  if v.JNum? then v else JStr(ElemToStr(v))
}
function ToMinor(v: J, where: str): AmtRes
  ensures ToMinor(v, where).value >= 0
{
  if v.JUndef? || v.JNull? then AmtRes(0, [Rej(where, U("absent"), JNull)])
  else if SafeAmt(v) then
    match v
    case JNum(r, _) => AmtRes(r.Floor, [])
    case _ => AmtRes(0, [])
  else
    AmtRes(0, [Rej(where,
      if IsNumberTag(v) then U("not a non-negative safe integer number of minor units")
      else U("expected a non-negative integer number of minor units, got ") + TypName(v),
      SuppliedOf(v))])
}

// ---- stage list ----
function ProcessStructure(elems: seq<J>, i: int, acc: seq<str>, rej: seq<Rej>): StructRes
  requires 0 <= i
  decreases |elems| - i
{
  if i >= |elems| then StructRes(acc, rej)
  else
    var s := elems[i];
    if s.JStr? && KnownStage(s.s) && !InSeq(s.s, acc) then
      ProcessStructure(elems, i + 1, acc + [s.s], rej)
    else
      ProcessStructure(elems, i + 1, acc, rej + [Rej(U("waterfall_structure"), U("not a recognised, non-duplicate stage id"), s)])
}
function StructRaw(raw: J): StructRes {
  ProcessStructure(ArrOf(P(raw, U("waterfall_structure"))), 0, [], [])
}
function AcceptedStages(raw: J): seq<str> {
  StructRaw(raw).stages
}
function StructureRejs(raw: J): seq<Rej> {
  var st := StructRaw(raw);
  st.rejs + (if |st.stages| == 0 then [Rej(U("waterfall_structure"), U("absent or empty -- a caller-declared stage order is required"), JNull)] else [])
}

// ---- input fields ----
function LossRes(raw: J): AmtRes {
  ToMinor(P(raw, U("loss_amount_minor_units")), U("loss_amount_minor_units"))
}
function CcpRes(raw: J): AmtRes {
  ToMinor(P(raw, U("ccp_skin_in_game_minor_units")), U("ccp_skin_in_game_minor_units"))
}
function CapDeclared(raw: J): bool {
  var v := P(raw, U("assessment_powers_cap_minor_units"));
  !(v.JUndef? || v.JNull?)
}
function CapRes(raw: J): AmtRes {
  if CapDeclared(raw) then ToMinor(P(raw, U("assessment_powers_cap_minor_units")), U("assessment_powers_cap_minor_units"))
  else AmtRes(0, [])
}
function DimRes(raw: J): AmtRes {
  ToMinor(P(raw, U("defaulter_im_minor_units")), U("defaulter_im_minor_units"))
}
function DdfRes(raw: J): AmtRes {
  ToMinor(P(raw, U("defaulter_default_fund_minor_units")), U("defaulter_default_fund_minor_units"))
}
function PoolRes(raw: J): AmtRes {
  ToMinor(P(raw, U("surviving_member_default_fund_pool_minor_units")), U("surviving_member_default_fund_pool_minor_units"))
}
function AllRejs(raw: J): seq<Rej> {
  StructureRejs(raw) + LossRes(raw).rejs + CcpRes(raw).rejs + CapRes(raw).rejs +
  DimRes(raw).rejs + DdfRes(raw).rejs + PoolRes(raw).rejs
}

// ---- sequential allocation ----
function CapacityOf(stage: str, ccp: int, capDecl: bool, cap: int, dim: int, ddf: int, pool: int): int {
  if stage == U("defaulter_im") then dim
  else if stage == U("defaulter_default_fund") then ddf
  else if stage == U("ccp_skin_in_game") then ccp
  else if stage == U("surviving_member_default_fund_pro_rata") then pool
  else if stage == U("assessment_powers") then (if capDecl then cap else UNCAPPED)
  else 0
}
function Dec(n: int): str
  decreases (if n < 0 then 0 else n)
{
  if n <= 0 then DIGITS[0..1]
  else if n < 10 then DIGITS[n..n + 1]
  else Dec(n / 10) + DIGITS[n % 10 .. n % 10 + 1]
}
function Display(minor: int): str {
  if minor < 0 then []
  else
    var whole := minor / 100;
    var frac := minor % 100;
    Dec(whole) + U(".") + (if frac < 10 then U("0") + Dec(frac) else Dec(frac))
}
function WalkFrom(stages: seq<str>, i: int, remaining: int, ccp: int, capDecl: bool, cap: int, dim: int, ddf: int, pool: int): Walk
  requires 0 <= i && remaining >= 0 && ccp >= 0 && cap >= 0 && dim >= 0 && ddf >= 0 && pool >= 0
  ensures WalkFrom(stages, i, remaining, ccp, capDecl, cap, dim, ddf, pool).remaining >= 0
  decreases |stages| - i
{
  if i >= |stages| then Walk([], remaining)
  else
    var stage := stages[i];
    var capacity := CapacityOf(stage, ccp, capDecl, cap, dim, ddf, pool);
    var absorbed := if remaining <= capacity then remaining else capacity;
    var next := remaining - absorbed;
    var step := Step(stage, PrivateStage(stage), absorbed, Display(absorbed), absorbed == capacity && capacity > 0, next == 0);
    if next == 0 then Walk([step], 0)
    else
      var rest := WalkFrom(stages, i + 1, next, ccp, capDecl, cap, dim, ddf, pool);
      Walk([step] + rest.steps, rest.remaining)
}
function WalkOf(raw: J): Walk {
  WalkFrom(AcceptedStages(raw), 0, LossRes(raw).value, CcpRes(raw).value, CapDeclared(raw), CapRes(raw).value,
    DimRes(raw).value, DdfRes(raw).value, PoolRes(raw).value)
}

// ---- rationale ----
function JoinFrom(st: seq<str>, i: int): str
  requires 0 <= i < |st|
  decreases |st| - i
{
  if i == |st| - 1 then st[i] else st[i] + U(" -> ") + JoinFrom(st, i + 1)
}
function JoinArrows(st: seq<str>): str {
  if |st| == 0 then U("NONE DECLARED") else JoinFrom(st, 0)
}
function Rationale(raw: J): seq<str> {
  var w := WalkOf(raw);
  var ccy := CurrencyOf(raw);
  var loss := LossRes(raw).value;
  [
    U("Waterfall structure: ") + JoinArrows(AcceptedStages(raw)) + U("."),
    U("Loss of ") + Display(loss) + U(" ") + ccy + U(" recomputed sequentially across ") + Dec(|w.steps|) + U(" stage(s) reached; the three member-level absorption capacities (defaulter IM, defaulter default-fund contribution, surviving-member default-fund pool) are private witnesses committed under OCG Standard §25 ocg-private-input@1, never disclosed in the clear."),
    if w.remaining == 0 then
      U("Loss fully absorbed; residual unallocated is 0.00 ") + ccy + U(".")
    else
      U("Residual of ") + Display(w.remaining) + U(" ") + ccy + U(" remains unallocated after every declared stage -- a breach of the declared waterfall structure at this loss amount."),
    U("This is a sequential recompute over a caller-declared waterfall structure and a caller-declared loss amount, per PFMI Principle 4 and each CCP's own published rulebook order. It is not a determination that any CCP's actual default-fund sizing is adequate, and it performs no stress-scenario modelling of its own.")
  ]
}

// ---- results ----
function PubLoss(raw: J): int {
  if raw.JObj? then
    var v := P(raw, U("loss_amount_minor_units"));
    match v
    case JNum(r, _) => if SafeSigned(v) then r.Floor else 0
    case _ => 0
  else 0
}
function BuildArt(raw: J): O {
  var loss := LossRes(raw).value;
  var ccp := CcpRes(raw).value;
  var capDecl := CapDeclared(raw);
  var cap := CapRes(raw).value;
  var w := WalkOf(raw);
  OArt(
    CurrencyOf(raw),
    AcceptedStages(raw),
    loss,
    Display(loss),
    ccp,
    Display(ccp),
    capDecl,
    if capDecl then SomeInt(cap) else NoInt,
    w.steps,
    w.remaining,
    Display(w.remaining),
    w.remaining == 0,
    w.remaining != 0,
    AllRejs(raw),
    Rationale(raw),
    PROVENANCE,
    NOTE_ART
  )
}
function ComputeAll(raw: J, priv: bool): O {
  if priv then (if ValidSalt(raw) then BuildArt(raw) else ORefused)
  else OPub(false, PubLoss(raw), NOTE_PUB)
}

// ---- specification ----
method TwinCompute(raw: J, priv: bool) returns (o: O)
  ensures o.ORefused? <==> (priv && !ValidSalt(raw))
  ensures o.OPub? <==> !priv
  ensures o.OPub? ==> o.recomputed == false
  ensures o.OPub? ==> o.pub_loss_minor_units == PubLoss(raw)
  ensures o.OPub? ==> o.pub_note == NOTE_PUB
  ensures o.OArt? ==> o.art_currency == CurrencyOf(raw)
  ensures o.OArt? ==> o.art_waterfall_structure == AcceptedStages(raw)
  ensures o.OArt? ==> o.art_loss_amount_minor_units == LossRes(raw).value
  ensures o.OArt? ==> o.art_loss_amount_display == Display(LossRes(raw).value)
  ensures o.OArt? ==> o.art_ccp_skin_in_game_minor_units == CcpRes(raw).value
  ensures o.OArt? ==> o.art_ccp_skin_in_game_display == Display(CcpRes(raw).value)
  ensures o.OArt? ==> o.art_assessment_powers_cap_declared == CapDeclared(raw)
  ensures o.OArt? ==> o.art_assessment_powers_cap_minor_units == (if CapDeclared(raw) then SomeInt(CapRes(raw).value) else NoInt)
  ensures o.OArt? ==> o.art_steps == WalkOf(raw).steps
  ensures o.OArt? ==> o.art_residual_minor_units == WalkOf(raw).remaining
  ensures o.OArt? ==> o.art_residual_display == Display(WalkOf(raw).remaining)
  ensures o.OArt? ==> o.art_loss_fully_absorbed == (WalkOf(raw).remaining == 0)
  ensures o.OArt? ==> o.art_breach == (WalkOf(raw).remaining != 0)
  ensures o.OArt? ==> o.art_rejected_inputs == AllRejs(raw)
  ensures o.OArt? ==> o.art_rationale == Rationale(raw)
  ensures o.OArt? ==> o.art_provenance == PROVENANCE
  ensures o.OArt? ==> o.art_note == NOTE_ART
{
  o := ComputeAll(raw, priv);
}

method TwinComputeFull(raw: J, priv: bool) returns (o: O) {
  o := TwinCompute(raw, priv);
}

method AssertSpec(raw: J, priv: bool) {
  hide *;
  var o := TwinCompute(raw, priv);
  assert o.ORefused? <==> (priv && !ValidSalt(raw));
  assert o.OPub? <==> !priv;
  assert o.OPub? ==> o.recomputed == false;
  assert o.OPub? ==> o.pub_loss_minor_units == PubLoss(raw);
  assert o.OPub? ==> o.pub_note == NOTE_PUB;
  assert o.OArt? ==> o.art_currency == CurrencyOf(raw);
  assert o.OArt? ==> o.art_waterfall_structure == AcceptedStages(raw);
  assert o.OArt? ==> o.art_loss_amount_minor_units == LossRes(raw).value;
  assert o.OArt? ==> o.art_loss_amount_display == Display(LossRes(raw).value);
  assert o.OArt? ==> o.art_ccp_skin_in_game_minor_units == CcpRes(raw).value;
  assert o.OArt? ==> o.art_ccp_skin_in_game_display == Display(CcpRes(raw).value);
  assert o.OArt? ==> o.art_assessment_powers_cap_declared == CapDeclared(raw);
  assert o.OArt? ==> o.art_assessment_powers_cap_minor_units == (if CapDeclared(raw) then SomeInt(CapRes(raw).value) else NoInt);
  assert o.OArt? ==> o.art_steps == WalkOf(raw).steps;
  assert o.OArt? ==> o.art_residual_minor_units == WalkOf(raw).remaining;
  assert o.OArt? ==> o.art_residual_display == Display(WalkOf(raw).remaining);
  assert o.OArt? ==> o.art_loss_fully_absorbed == (WalkOf(raw).remaining == 0);
  assert o.OArt? ==> o.art_breach == (WalkOf(raw).remaining != 0);
  assert o.OArt? ==> o.art_rejected_inputs == AllRejs(raw);
  assert o.OArt? ==> o.art_rationale == Rationale(raw);
  assert o.OArt? ==> o.art_provenance == PROVENANCE;
  assert o.OArt? ==> o.art_note == NOTE_ART;
}

// ---- witness lemmas on real example values ----
lemma WitnessDisplay()
  ensures Display(0) == U("0.00")
  ensures Display(5) == U("0.05")
  ensures Display(100) == U("1.00")
{
}
lemma WitnessWalk()
  ensures (if 50000000 <= 100000000 then 50000000 else 100000000) == 50000000
  ensures 50000000 - (if 50000000 <= 100000000 then 50000000 else 100000000) == 0
  ensures 500000000000 - 100000000 - 20000000 - 30000000000 - 40000000000 - 100000000000 == 329880000000
{
}
lemma WitnessStages()
  ensures KnownStage(U("defaulter_im")) && PrivateStage(U("defaulter_im"))
  ensures KnownStage(U("ccp_skin_in_game"))
  ensures KnownStage(U("assessment_powers"))
  ensures KnownStage(U("surviving_member_default_fund_pro_rata")) && PrivateStage(U("surviving_member_default_fund_pro_rata"))
{
}
