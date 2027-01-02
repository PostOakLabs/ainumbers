// Emir UTI completeness checker twin.
//
// Input: a policy-parameter object with uti, generating_party, trade_unix and
// uti_shared_unix. A non-string uti or generating_party reads as the empty
// text; a timestamp that is not a finite number reads as absent. The kernel
// applies /^[A-Z0-9]{1,52}$/i to uti (so either letter case is allowed) and
// requires a non-empty generating_party string.
//
// Output: the output_payload -- the completeness verdict, the two input
// checks, the lag in hours rounded to cents, and the on-time verdict.
//
// The lag is Math.round(((s - t) / 3600) * 100) / 100, i.e. the exact hour
// difference rounded to two decimals. The model computes that value exactly
// over the reals as floor((s - t) / 36 + 0.5) / 100; no float is used.

datatype OptReal = NoReal | YesReal(r: real)
datatype OptBool = NoBool | YesBool(b: bool)

function isAlnum(c: char): bool
{
  ('A' <= c && c <= 'Z') || ('a' <= c && c <= 'z') || ('0' <= c && c <= '9')
}

function allAlnum(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else isAlnum(s[0]) && allAlnum(s[1..])
}

function formatOkRaw(s: seq<char>): bool
{
  1 <= |s| && |s| <= 52 && allAlnum(s)
}

function generatorKnown(isStr: bool, s: seq<char>): bool
{
  isStr && |s| > 0
}

// Math.round(x) is floor(x + 0.5); the lag in cents is the integer
// (s - t) divided by 36 and rounded half up, then scaled by 0.01.
function roundHundredths(k: int): real
{
  (((k as real) / 36.0 + 0.5).Floor as real) / 100.0
}

function lagHours(ft: bool, t: int, fs: bool, sv: int): OptReal
{
  if ft && fs then YesReal(roundHundredths(sv - t)) else NoReal
}

function onTime(lag: OptReal): OptBool
{
  match lag
  case NoReal => NoBool
  case YesReal(r) => YesBool(r >= 0.0 && r <= 34.0)
}

datatype Out = Out(
  uti_complete: bool,
  format_ok: bool,
  generator_known: bool,
  lag_h: OptReal,
  shared_on_time: OptBool
)

// TwinCompute is the scored contract: one exact clause per output field, with
// the condition and the formula written out, plus the derived verdict.
method TwinCompute(
  uti_is_str: bool, uti_val: seq<char>,
  gp_is_str: bool, gp_val: seq<char>,
  trade_finite: bool, trade_val: int,
  shared_finite: bool, shared_val: int
) returns (o: Out)
  // SPEC S1
  ensures o.format_ok == (uti_is_str && 1 <= |uti_val| && |uti_val| <= 52 && allAlnum(uti_val))
  // SPEC S2
  ensures o.generator_known == (gp_is_str && |gp_val| > 0)
  // SPEC S3
  ensures o.lag_h == (if trade_finite && shared_finite then YesReal(((((shared_val - trade_val) as real) / 36.0 + 0.5).Floor as real) / 100.0) else NoReal)
  // SPEC S4
  ensures o.shared_on_time == (if o.lag_h == NoReal then NoBool else (match o.lag_h case YesReal(r) => YesBool(r >= 0.0 && r <= 34.0)))
  // SPEC S5
  ensures o.uti_complete == (o.format_ok && o.generator_known && o.shared_on_time != YesBool(false))
{
  var fmt := formatOkRaw(uti_val) && uti_is_str;
  var gen := generatorKnown(gp_is_str, gp_val);
  var lag := lagHours(trade_finite, trade_val, shared_finite, shared_val);
  var sot := onTime(lag);
  o := Out(fmt && gen && sot != YesBool(false), fmt, gen, lag, sot);
}

// All raw work in one call: the driver only converts JSON types.
method TwinComputeFull(
  uti_is_str: bool, uti_val: seq<char>,
  gp_is_str: bool, gp_val: seq<char>,
  trade_finite: bool, trade_val: int,
  shared_finite: bool, shared_val: int
) returns (o: Out)
{
  o := TwinCompute(uti_is_str, uti_val, gp_is_str, gp_val, trade_finite, trade_val, shared_finite, shared_val);
}

// Symbolic contract consumer: every clause is restated here, so dropping any
// one of them from TwinCompute leaves this method unable to prove it.
method AssertSpec(
  uti_is_str: bool, uti_val: seq<char>,
  gp_is_str: bool, gp_val: seq<char>,
  trade_finite: bool, trade_val: int,
  shared_finite: bool, shared_val: int
)
{
  var o := TwinCompute(uti_is_str, uti_val, gp_is_str, gp_val, trade_finite, trade_val, shared_finite, shared_val);
  assert o.format_ok == (uti_is_str && 1 <= |uti_val| && |uti_val| <= 52 && allAlnum(uti_val));
  assert o.generator_known == (gp_is_str && |gp_val| > 0);
  assert o.lag_h == (if trade_finite && shared_finite then YesReal(((((shared_val - trade_val) as real) / 36.0 + 0.5).Floor as real) / 100.0) else NoReal);
  assert o.shared_on_time == (if o.lag_h == NoReal then NoBool else (match o.lag_h case YesReal(r) => YesBool(r >= 0.0 && r <= 34.0)));
  assert o.uti_complete == (o.format_ok && o.generator_known && o.shared_on_time != YesBool(false));
}

// Concrete witnesses from the published examples and their boundaries.
lemma LemmaValidOnTime()
  ensures lagHours(true, 0, true, 16 * 3600) == YesReal(16.0)
  ensures onTime(lagHours(true, 0, true, 16 * 3600)) == YesBool(true)
{
}

lemma LemmaLateIsBlocked()
  ensures lagHours(true, 0, true, 48 * 3600) == YesReal(48.0)
  ensures onTime(lagHours(true, 0, true, 48 * 3600)) == YesBool(false)
{
}

lemma LemmaIsAlnum()
  ensures isAlnum('A') && isAlnum('Z') && isAlnum('a') && isAlnum('z') && isAlnum('0') && isAlnum('9')
  ensures !isAlnum('-') && !isAlnum(' ') && !isAlnum('_') && !isAlnum('?')
  ensures !isAlnum('@') && !isAlnum('[') && !isAlnum('{') && !isAlnum('`') && !isAlnum('~')
  ensures !isAlnum('Ü') && !isAlnum('🦀')
{
}

lemma LemmaAllAlnum()
  ensures allAlnum("ABC123") && allAlnum("")
  ensures !allAlnum("AB-C") && !allAlnum("A B") && !allAlnum("Ü")
{
}

lemma LemmaRoundHalfUp()
  ensures roundHundredths(57600) == 16.0
  ensures roundHundredths(57617) == 16.0
  ensures roundHundredths(57618) == 16.01
  ensures roundHundredths(57654) == 16.02
{
}