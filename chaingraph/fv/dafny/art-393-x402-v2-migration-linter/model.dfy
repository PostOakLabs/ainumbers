// Target: art-393-x402-v2-migration-linter
// Dafny model. Model of compute(pp) over exact int, bool and seq<char>.
// NO float types anywhere. The driver resolves headers (uppercased keys), the
// body shape, the declared protocol_version parse result and the network id
// into the flags/codes passed here. The kernel's wire-evidence decision
// (inferred version), the score and the flags that gate the score are modelled.
// Finding messages are presentation strings assembled by the driver.

datatype Decl = NoDecl | Decl(v: int)

// v1 request/response header presence and v2 header presence
// v1h0 = X-PAYMENT present, v1h1 = X-PAYMENT-RESPONSE present
// v2h0 = PAYMENT-REQUIRED, v2h1 = PAYMENT-SIGNATURE, v2h2 = PAYMENT-RESPONSE
function inferredVersion(v1c: int, v2c: int): int
{
  if v2c > 0 && v1c == 0 then 2 else 1
}

function declaredMatches(decl: Decl, inferred: int): bool
{
  match decl
  case NoDecl => true
  case Decl(v) => v == inferred
}

function bodyDeliveryIssue(bodyHasAccepts: bool, bodySingle: bool, prHeader: bool): bool
{
  !prHeader && (bodyHasAccepts || bodySingle)
}

// score = 100 - errors*15 - warnings*4, clamped to [0,100]
function rawScore(errors: int, warnings: int): int
{
  100 - errors * 15 - warnings * 4
}

function scoreOf(errors: int, warnings: int): int
{
  var s := rawScore(errors, warnings);
  if s < 0 then 0 else (if s > 100 then 100 else s)
}

lemma InferredV2Only()
  ensures inferredVersion(0, 1) == 2
{
}

lemma InferredV1WhenMixed()
  ensures inferredVersion(1, 1) == 1
{
}

lemma InferredV1WhenNone()
  ensures inferredVersion(0, 0) == 1
{
}

lemma ScoreClampLow(e: int, w: int)
  requires rawScore(e, w) < 0
  ensures scoreOf(e, w) == 0
{
}

lemma ScoreExact(e: int, w: int)
  requires rawScore(e, w) >= 0 && rawScore(e, w) <= 100
  ensures scoreOf(e, w) == rawScore(e, w)
{
}

datatype Out = Out(
  inferred: int,
  declared: Decl,
  versionUnparseable: bool,
  v1c: int,
  v2c: int,
  bodyIssue: bool,
  bodySingle: bool,
  bodyAccepts: bool,
  networkPresent: bool,
  networkCaip2: bool,
  mixed: bool,
  declaredMismatch: bool,
  nothing: bool,
  errors: int,
  warnings: int,
  passes: int,
  score: int
)

method TwinCompute(
  decl: Decl, versionUnparseable: bool,
  v1h0: bool, v1h1: bool, v2h0: bool, v2h1: bool, v2h2: bool,
  bodyPresent: bool, bodyHasAccepts: bool, bodySingle: bool, prHeader: bool,
  networkPresent: bool, networkCaip2: bool
) returns (o: Out)
  // SPEC S1
  ensures o.v1c == (if v1h0 then 1 else 0) + (if v1h1 then 1 else 0)
  // SPEC S2
  ensures o.v2c == (if v2h0 then 1 else 0) + (if v2h1 then 1 else 0) + (if v2h2 then 1 else 0)
  // SPEC S3
  ensures o.inferred == inferredVersion(o.v1c, o.v2c)
  // SPEC S4
  ensures o.declared == decl
  // SPEC S5
  ensures o.versionUnparseable == versionUnparseable
  // SPEC S6
  ensures o.bodyIssue == bodyDeliveryIssue(bodyHasAccepts, bodySingle, prHeader)
  // SPEC S7
  ensures o.bodySingle == bodySingle
  // SPEC S8
  ensures o.bodyAccepts == bodyHasAccepts
  // SPEC S9
  ensures o.networkPresent == networkPresent
  // SPEC S10
  ensures o.networkCaip2 == networkCaip2
  // SPEC S11
  ensures o.mixed == (o.v1c > 0 && o.v2c > 0)
  // SPEC S12
  ensures o.declaredMismatch == (!declaredMatches(decl, o.inferred))
  // SPEC S13
  ensures o.nothing == (o.v1c == 0 && o.v2c == 0 && !bodyPresent)
  // SPEC S14
  ensures o.errors == (if versionUnparseable then 1 else 0) + o.v1c + (if o.bodyIssue then 1 else 0) + (if o.mixed then 1 else 0) + (if o.nothing then 1 else 0)
  // SPEC S15
  ensures o.warnings == (if bodySingle then 1 else 0) + (if networkPresent && !networkCaip2 then 1 else 0) + (if o.declaredMismatch then 1 else 0)
  // SPEC S16
  ensures o.passes == (if o.v2c > 0 then 1 else 0) + (if bodyHasAccepts then 1 else 0) + (if networkPresent && networkCaip2 then 1 else 0)
  // SPEC S17
  ensures o.score == scoreOf(o.errors, o.warnings)
{
  var v1c := (if v1h0 then 1 else 0) + (if v1h1 then 1 else 0);
  var v2c := (if v2h0 then 1 else 0) + (if v2h1 then 1 else 0) + (if v2h2 then 1 else 0);
  var inf := inferredVersion(v1c, v2c);
  var issue := bodyDeliveryIssue(bodyHasAccepts, bodySingle, prHeader);
  var mixed := v1c > 0 && v2c > 0;
  var dm := !declaredMatches(decl, inf);
  var nothing := v1c == 0 && v2c == 0 && !bodyPresent;
  var errs := (if versionUnparseable then 1 else 0) + v1c + (if issue then 1 else 0) + (if mixed then 1 else 0) + (if nothing then 1 else 0);
  var warns := (if bodySingle then 1 else 0) + (if networkPresent && !networkCaip2 then 1 else 0) + (if dm then 1 else 0);
  var pass := (if v2c > 0 then 1 else 0) + (if bodyHasAccepts then 1 else 0) + (if networkPresent && networkCaip2 then 1 else 0);
  o := Out(inf, decl, versionUnparseable, v1c, v2c, issue, bodySingle, bodyHasAccepts,
           networkPresent, networkCaip2, mixed, dm, nothing, errs, warns, pass,
           scoreOf(errs, warns));
}

method AssertSpec(
  decl: Decl, versionUnparseable: bool,
  v1h0: bool, v1h1: bool, v2h0: bool, v2h1: bool, v2h2: bool,
  bodyPresent: bool, bodyHasAccepts: bool, bodySingle: bool, prHeader: bool,
  networkPresent: bool, networkCaip2: bool
)
{
  var o := TwinCompute(decl, versionUnparseable, v1h0, v1h1, v2h0, v2h1, v2h2,
                       bodyPresent, bodyHasAccepts, bodySingle, prHeader, networkPresent, networkCaip2);
  assert o.v1c == (if v1h0 then 1 else 0) + (if v1h1 then 1 else 0);
  assert o.v2c == (if v2h0 then 1 else 0) + (if v2h1 then 1 else 0) + (if v2h2 then 1 else 0);
  assert o.inferred == inferredVersion(o.v1c, o.v2c);
  assert o.declared == decl;
  assert o.versionUnparseable == versionUnparseable;
  assert o.bodyIssue == bodyDeliveryIssue(bodyHasAccepts, bodySingle, prHeader);
  assert o.bodySingle == bodySingle;
  assert o.bodyAccepts == bodyHasAccepts;
  assert o.networkPresent == networkPresent;
  assert o.networkCaip2 == networkCaip2;
  assert o.mixed == (o.v1c > 0 && o.v2c > 0);
  assert o.declaredMismatch == (!declaredMatches(decl, o.inferred));
  assert o.nothing == (o.v1c == 0 && o.v2c == 0 && !bodyPresent);
  assert o.errors == (if versionUnparseable then 1 else 0) + o.v1c + (if o.bodyIssue then 1 else 0) + (if o.mixed then 1 else 0) + (if o.nothing then 1 else 0);
  assert o.warnings == (if bodySingle then 1 else 0) + (if networkPresent && !networkCaip2 then 1 else 0) + (if o.declaredMismatch then 1 else 0);
  assert o.passes == (if o.v2c > 0 then 1 else 0) + (if bodyHasAccepts then 1 else 0) + (if networkPresent && networkCaip2 then 1 else 0);
  assert o.score == scoreOf(o.errors, o.warnings);
  InferredV2Only();
  InferredV1WhenMixed();
  InferredV1WhenNone();
  var absent := TwinCompute(NoDecl, false, false, false, false, false, false, false, false, false, false, false, false);
  assert absent.inferred == 1;
  assert absent.errors == 1;
  assert absent.score == 85;
}
