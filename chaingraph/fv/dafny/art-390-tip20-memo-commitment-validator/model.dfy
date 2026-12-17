// Target: art-390-tip20-memo-commitment-validator
// Dafny model. Model of compute(pp)'s validation layer over exact
// strings and bools. The driver resolves SHA-256, UTF-8 encoding, memo
// normalisation and the invoice locator template in plain JS. Dafny decides
// hex form, commitment equality, source presence and overall validity.
// NO float types anywhere.

datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptBool = NoBool | Bool(b: bool)

const NOTE: seq<char> := "Integrity check only -- distinct from screen_tip20_transfer_batch (art-38 AML/Travel Rule screening). Memo is a fixed 32-byte hash-or-locator commitment per docs.tempo.xyz/guide/payments/transfer-memos."

function optFrom(present: bool, s: seq<char>): OptStr
{
  if present then Str(s) else NoStr
}

function isHexLower(c: char): bool
{
  ('0' <= c && c <= '9') || ('a' <= c && c <= 'f')
}

function allHex(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else isHexLower(s[0]) && allHex(s[1..])
}

function memoHexValid(s: seq<char>): bool
{
  |s| == 64 && allHex(s)
}

function matchOf(present: bool, memoValid: bool, commitment: seq<char>, memo: seq<char>): OptBool
{
  if !present then NoBool else Bool(memoValid && commitment == memo)
}

function isTrue(b: OptBool): bool
{
  b == Bool(true)
}

function overallOf(memoValid: bool, supplied: bool, pm: OptBool, im: OptBool): bool
{
  memoValid && (!supplied || isTrue(pm) || isTrue(im))
}

datatype Out = Out(
  memo_hex: OptStr,
  memo_length_valid: bool,
  memo_hex_valid: bool,
  payload_commitment: OptStr,
  payload_match: OptBool,
  invoice_locator: OptStr,
  invoice_commitment: OptStr,
  invoice_match: OptBool,
  source_supplied: bool,
  overall_valid: bool,
  note: seq<char>
)

lemma HexExamples()
  ensures isHexLower('0') && isHexLower('a') && isHexLower('f')
  ensures !isHexLower('A') && !isHexLower('g')
  ensures allHex("")
  ensures !memoHexValid("abc")
  ensures matchOf(false, true, "", "") == NoBool
  ensures !overallOf(false, false, NoBool, NoBool)
  ensures overallOf(true, false, NoBool, NoBool)
{
}

method TwinCompute(
  memo_in: seq<char>, memo_out_present: bool,
  payload_present: bool, payload_commitment_in: seq<char>,
  invoice_present: bool, invoice_locator_in: seq<char>, invoice_commitment_in: seq<char>
) returns (o: Out)
  // SPEC S1
  ensures o.memo_length_valid == (|memo_in| == 64)
  // SPEC S2
  ensures o.memo_hex_valid == memoHexValid(memo_in)
  // SPEC S3
  ensures o.memo_hex == optFrom(memo_out_present, memo_in)
  // SPEC S4
  ensures o.payload_match == matchOf(payload_present, o.memo_hex_valid, payload_commitment_in, memo_in)
  // SPEC S5
  ensures o.invoice_match == matchOf(invoice_present, o.memo_hex_valid, invoice_commitment_in, memo_in)
  // SPEC S6
  ensures o.source_supplied == (payload_present || invoice_present)
  // SPEC S7
  ensures o.overall_valid == overallOf(o.memo_hex_valid, o.source_supplied, o.payload_match, o.invoice_match)
  // SPEC S8
  ensures o.payload_commitment == optFrom(payload_present, payload_commitment_in)
  // SPEC S9
  ensures o.invoice_locator == optFrom(invoice_present, invoice_locator_in) && o.invoice_commitment == optFrom(invoice_present, invoice_commitment_in)
  // CANDIDATE S10
  ensures !o.memo_hex_valid ==> o.overall_valid == false
{
  var mv := memoHexValid(memo_in);
  var pm := matchOf(payload_present, mv, payload_commitment_in, memo_in);
  var im := matchOf(invoice_present, mv, invoice_commitment_in, memo_in);
  var supplied := payload_present || invoice_present;
  o := Out(optFrom(memo_out_present, memo_in), |memo_in| == 64, mv,
           optFrom(payload_present, payload_commitment_in), pm,
           optFrom(invoice_present, invoice_locator_in),
           optFrom(invoice_present, invoice_commitment_in), im,
           supplied, overallOf(mv, supplied, pm, im), NOTE);
}

method AssertSpec()
{
  var memo := "4c39ea457ea3882ae9b4482b045f554f3d032babaa7cc90cecf66d92408aeb8f";
  var o := TwinCompute(memo, true, true, memo, false, "", "");
  assert o.memo_length_valid;
  assert o.invoice_match == NoBool;
  assert o.source_supplied;
  var bad := TwinCompute("abc", true, false, "", false, "", "");
  assert !bad.memo_hex_valid;
  assert !bad.overall_valid;
  HexExamples();
}

// Contract consumer: each postcondition joins a target fact with a second
// callee fact. Deleting any of the five target lines breaks this method.
method TwinComputeContract390(
  memo_in: seq<char>, memo_out_present: bool,
  payload_present: bool, payload_commitment_in: seq<char>,
  invoice_present: bool, invoice_locator_in: seq<char>, invoice_commitment_in: seq<char>
) returns (o: Out)
  // SPEC S11
  ensures o.memo_hex == optFrom(memo_out_present, memo_in) && o.memo_hex_valid == memoHexValid(memo_in)
  // SPEC S12
  ensures o.payload_match == matchOf(payload_present, o.memo_hex_valid, payload_commitment_in, memo_in) &&
          o.invoice_match == matchOf(invoice_present, o.memo_hex_valid, invoice_commitment_in, memo_in)
  // SPEC S13
  ensures o.overall_valid == overallOf(o.memo_hex_valid, o.source_supplied, o.payload_match, o.invoice_match) &&
          o.source_supplied == (payload_present || invoice_present)
  // SPEC S14
  ensures o.payload_commitment == optFrom(payload_present, payload_commitment_in) &&
          o.payload_match == matchOf(payload_present, o.memo_hex_valid, payload_commitment_in, memo_in)
  // SPEC S15
  ensures o.invoice_locator == optFrom(invoice_present, invoice_locator_in) &&
          o.invoice_commitment == optFrom(invoice_present, invoice_commitment_in) &&
          o.invoice_match == matchOf(invoice_present, o.memo_hex_valid, invoice_commitment_in, memo_in)
{
  o := TwinCompute(memo_in, memo_out_present, payload_present, payload_commitment_in,
                   invoice_present, invoice_locator_in, invoice_commitment_in);
}
