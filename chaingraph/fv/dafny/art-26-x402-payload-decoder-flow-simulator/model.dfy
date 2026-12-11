// Target: art-26-x402-payload-decoder-flow-simulator
// Dafny model. Model of compute(pp)'s output_payload over exact values.
// Strings are seq<char>, nullable strings are OptStr, counters and score are int.
// The twin driver performs input normalisation, JSON/base64 decode and kind
// detection, then passes the resulting strings, flags and counts to TwinCompute.
// Finding levels and counts are decided here; message text is built in the
// driver from the finding code. NO float types anywhere.
// Only the decoded and linted output_payload fields are modelled; the scheme
// and network allowlists are supplied as booleans by the driver.

datatype OptStr = NoStr | Str(s: seq<char>)

datatype Finding = Finding(level: int, code: int)

datatype LintIn = LintIn(
  version_present: bool,
  version_is_number: bool,
  scheme_truthy: bool,
  scheme_known: bool,
  network_truthy: bool,
  network_known: bool,
  payload_present: bool,
  signature_present: bool,
  exact_scheme: bool,
  authorization_present: bool,
  auth_missing_count: int,
  times_invalid: bool,
  value_non_integer: bool
)

datatype Out = Out(
  decoded_type: seq<char>,
  mode: seq<char>,
  is_json: bool,
  score: int,
  errors: int,
  warnings: int,
  passes: int,
  scheme: OptStr,
  network: OptStr,
  has_accepts: bool,
  findings: seq<Finding>
)

const UNKNOWN: seq<char> := "unknown"
const PAYMENT_PAYLOAD: seq<char> := "PaymentPayload"
const MODE_LINT: seq<char> := "lint"
const MODE_DECODE: seq<char> := "decode"
const DECODE_ERROR_CODE: int := 20

function authMissingFindings(n: int): seq<Finding>
  requires 0 <= n
  decreases n
{
  if n == 0 then [] else [Finding(1, 14)] + authMissingFindings(n - 1)
}

function versionFindings(l: LintIn): seq<Finding>
{
  if !l.version_present then [Finding(1, 0)]
  else if !l.version_is_number then [Finding(1, 1)]
  else [Finding(2, 2)]
}

function schemeFindings(l: LintIn): seq<Finding>
{
  if !l.scheme_truthy then [Finding(0, 3)]
  else if !l.scheme_known then [Finding(1, 4)]
  else [Finding(2, 5)]
}

function networkFindings(l: LintIn): seq<Finding>
{
  if !l.network_truthy then [Finding(0, 6)]
  else if !l.network_known then [Finding(1, 7)]
  else [Finding(2, 8)]
}

function payloadFindings(l: LintIn): seq<Finding>
  requires 0 <= l.auth_missing_count
{
  if !l.payload_present then [Finding(0, 9)]
  else
    (if !l.signature_present then [Finding(1, 10)] else [Finding(2, 11)])
    + (if !l.exact_scheme then []
       else [Finding(3, 12)]
            + (if !l.authorization_present then [Finding(1, 13)]
               else authMissingFindings(l.auth_missing_count)
                    + (if l.times_invalid then [Finding(0, 15)] else [])
                    + (if l.value_non_integer then [Finding(1, 16)] else []))
      )
}

function lintFindings(l: LintIn): seq<Finding>
  requires 0 <= l.auth_missing_count
{
  versionFindings(l) + schemeFindings(l) + networkFindings(l) + payloadFindings(l)
}

function countLevel(fs: seq<Finding>, lev: int): int
  decreases |fs|
{
  if |fs| == 0 then 0
  else (if fs[0].level == lev then 1 else 0) + countLevel(fs[1..], lev)
}

function clampScore(s: int): int
{
  if s < 0 then 0 else if s > 100 then 100 else s
}

function scoreOf(e: int, w: int): int
{
  clampScore(100 - e * 15 - w * 4)
}

lemma ScoreBounds(e: int, w: int)
  ensures 0 <= scoreOf(e, w) <= 100
{
}

method TwinCompute(
  decoded_type_in: seq<char>,
  is_json_in: bool,
  obj_present: bool,
  scheme_in: OptStr,
  network_in: OptStr,
  has_accepts_in: bool,
  lint: LintIn
) returns (o: Out)
  requires 0 <= lint.auth_missing_count
  // SPEC S1
  ensures o.decoded_type == decoded_type_in
  // SPEC S2
  ensures o.mode == (if decoded_type_in == PAYMENT_PAYLOAD then MODE_LINT else MODE_DECODE)
  // SPEC S3
  ensures o.is_json == is_json_in
  // SPEC S4
  ensures o.findings == (if obj_present then (if decoded_type_in == PAYMENT_PAYLOAD then lintFindings(lint) else []) else [Finding(0, DECODE_ERROR_CODE)])
  // SPEC S5
  ensures o.errors == countLevel(o.findings, 0)
  // SPEC S6
  ensures o.warnings == countLevel(o.findings, 1)
  // SPEC S7
  ensures o.passes == countLevel(o.findings, 2)
  // SPEC S8
  ensures o.score == scoreOf(o.errors, o.warnings)
  // SPEC S9
  ensures o.scheme == scheme_in
  // SPEC S10
  ensures o.network == network_in
  // SPEC S11
  ensures o.has_accepts == has_accepts_in
{
  var fs: seq<Finding>;
  if !obj_present {
    fs := [Finding(0, DECODE_ERROR_CODE)];
  } else if decoded_type_in == PAYMENT_PAYLOAD {
    fs := lintFindings(lint);
  } else {
    fs := [];
  }
  var e: int := countLevel(fs, 0);
  var w: int := countLevel(fs, 1);
  var p: int := countLevel(fs, 2);
  o := Out(decoded_type_in,
           if decoded_type_in == PAYMENT_PAYLOAD then MODE_LINT else MODE_DECODE,
           is_json_in, scoreOf(e, w), e, w, p,
           scheme_in, network_in, has_accepts_in, fs);
}

method AssertSpec(
  decoded_type_in: seq<char>,
  is_json_in: bool,
  obj_present: bool,
  scheme_in: OptStr,
  network_in: OptStr,
  has_accepts_in: bool,
  lint: LintIn
)
  requires 0 <= lint.auth_missing_count
{
  var o := TwinCompute(decoded_type_in, is_json_in, obj_present,
                       scheme_in, network_in, has_accepts_in, lint);
  assert o.decoded_type == decoded_type_in;
  assert o.mode == (if decoded_type_in == PAYMENT_PAYLOAD then MODE_LINT else MODE_DECODE);
  assert o.is_json == is_json_in;
  assert o.findings == (if obj_present then (if decoded_type_in == PAYMENT_PAYLOAD then lintFindings(lint) else []) else [Finding(0, DECODE_ERROR_CODE)]);
  assert o.errors == countLevel(o.findings, 0);
  assert o.warnings == countLevel(o.findings, 1);
  assert o.passes == countLevel(o.findings, 2);
  assert o.score == scoreOf(o.errors, o.warnings);
  assert o.scheme == scheme_in;
  assert o.network == network_in;
  assert o.has_accepts == has_accepts_in;
  ScoreBounds(o.errors, o.warnings);
  assert 0 <= o.score <= 100;
}
