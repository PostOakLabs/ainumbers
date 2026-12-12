// Target: art-599-gleif-snapshot-digest
// Dafny model. Model of compute(pp)'s decision layer over exact ints
// and exact strings. The driver resolves SHA-256, UTF-8 byte counting, the
// CDF XML LastUpdateDate regex and the invalid-LEI note text in plain JS.
// Dafny decides LEI syntax and mod-97, the date choice and provenance.
// NO float types anywhere.

datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptBool = NoBool | Bool(b: bool)

const SOURCE_URL: seq<char> := "https://www.gleif.org/en/lei-data/gleif-golden-copy/download-the-golden-copy"
const LICENCE: seq<char> := "CC0 1.0 Universal -- GLEIF Open Data (confirmed: gleif.org/en/meta/lei-data-terms-of-use)"
const VERIFICATION_PATH: seq<char> := "Compare source_sha256 against a fresh GLEIF Golden Copy download for the same as-of date. GLEIF publishes three golden-copy sets plus four delta files daily, so re-derive the digest from the file itself rather than trusting this record."
const SCOPE_NOTE: seq<char> := "This records that these exact bytes were pinned at the stated capture time. It is not a statement that the record is still current, not a validation of the entity data, and carries no ongoing monitoring duty."
const PII_NOTE: seq<char> := "LEI reference data is PUBLIC registry data (GLEIF, gleif.org). This tool hashes the pasted bytes and reads no field other than LastUpdateDate. No PII processed -- use synthetic or public registry data only."

function optFrom(present: bool, s: seq<char>): OptStr
{
  if present then Str(s) else NoStr
}

function charDigit(c: char): int
{
  if '0' <= c && c <= '9' then c as int - '0' as int
  else if 'A' <= c && c <= 'Z' then c as int - 'A' as int + 10
  else -1
}

function allDigits(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else charDigit(s[0]) >= 0 && allDigits(s[1..])
}

function digitsFrom(d: int): seq<int>
{
  if d < 10 then [d] else [d / 10, d % 10]
}

function digitsOf(c: char): seq<int>
{
  if charDigit(c) < 0 then [] else digitsFrom(charDigit(c))
}

function mod97Digits(ds: seq<int>, r: int): int
  decreases |ds|
{
  if |ds| == 0 then r else mod97Digits(ds[1..], (r * 10 + ds[0]) % 97)
}

function mod97From(s: seq<char>, r: int): int
  decreases |s|
{
  if |s| == 0 then r else mod97From(s[1..], mod97Digits(digitsOf(s[0]), r))
}

function leiValid(s: seq<char>): bool
{
  |s| == 20 && allDigits(s) && mod97From(s, 0) == 1
}

function checkValid(present: bool, s: seq<char>): OptBool
{
  if !present then NoBool else Bool(leiValid(s))
}

function noteOut(present: bool, s: seq<char>, v: OptBool, note: seq<char>): OptStr
{
  if v == Bool(true) then NoStr
  else if !present || |s| != 20 || !allDigits(s) || mod97From(s, 0) != 1 then Str(note)
  else NoStr
}

function dateChoice(xp: bool, x: seq<char>, cp: bool, c: seq<char>): OptStr
{
  if xp then Str(x) else (if cp then Str(c) else NoStr)
}

function sourceChoice(xp: bool, cp: bool): OptStr
{
  if xp then Str("record_xml") else (if cp then Str("caller_supplied") else NoStr)
}

datatype Out = Out(
  lei: OptStr,
  lei_checksum_valid: OptBool,
  lei_checksum_note: OptStr,
  last_update_date: OptStr,
  last_update_date_source: OptStr,
  last_update_date_found: bool,
  source_sha256: OptStr,
  source_bytes: int,
  source_format: seq<char>,
  golden_copy_as_of: OptStr,
  captured_at: OptStr,
  snapshot_captured: bool,
  source_url: seq<char>,
  licence: seq<char>,
  verification_path: seq<char>,
  scope_note: seq<char>,
  pii_note: seq<char>
)

lemma LeiExamples()
  ensures charDigit('A') == 10
  ensures charDigit('9') == 9
  ensures !leiValid("")
  ensures !leiValid("SHORT")
  ensures noteOut(false, "", NoBool, "Not provided") == Str("Not provided")
{
}

method TwinCompute(
  lei_present: bool, lei_in: seq<char>, lei_note: seq<char>,
  extracted_present: bool, extracted: seq<char>,
  caller_present: bool, caller: seq<char>,
  sha_present: bool, sha_hex: seq<char>, source_bytes_in: int,
  format_in: seq<char>,
  golden_present: bool, golden: seq<char>,
  captured_present: bool, captured: seq<char>
) returns (o: Out)
  // SPEC S1
  ensures o.lei == optFrom(lei_present, lei_in)
  // SPEC S2
  ensures o.lei_checksum_valid == checkValid(lei_present, lei_in)
  // SPEC S3
  ensures o.lei_checksum_note == noteOut(lei_present, lei_in, checkValid(lei_present, lei_in), lei_note)
  // SPEC S4
  ensures o.last_update_date == dateChoice(extracted_present, extracted, caller_present, caller)
  // SPEC S5
  ensures o.last_update_date_source == sourceChoice(extracted_present, caller_present)
  // SPEC S6
  ensures o.last_update_date_found == (extracted_present || caller_present)
  // SPEC S7
  ensures o.source_sha256 == optFrom(sha_present, sha_hex) && o.snapshot_captured == sha_present
  // SPEC S8
  ensures o.source_bytes == source_bytes_in
  // SPEC S9
  ensures o.source_format == format_in
  // SPEC S10
  ensures o.golden_copy_as_of == optFrom(golden_present, golden) && o.captured_at == optFrom(captured_present, captured)
  // CANDIDATE S11
  ensures extracted_present ==> o.last_update_date_source == Str("record_xml")
{
  var v := checkValid(lei_present, lei_in);
  o := Out(optFrom(lei_present, lei_in), v, noteOut(lei_present, lei_in, v, lei_note),
           dateChoice(extracted_present, extracted, caller_present, caller),
           sourceChoice(extracted_present, caller_present), extracted_present || caller_present,
           optFrom(sha_present, sha_hex), source_bytes_in, format_in,
           optFrom(golden_present, golden), optFrom(captured_present, captured), sha_present,
           SOURCE_URL, LICENCE, VERIFICATION_PATH, SCOPE_NOTE, PII_NOTE);
}

method AssertSpec()
{
  var o := TwinCompute(true, "5493001KJTIIGC8Y1R12", "",
                       true, "2026-06-30T12:00:00.000Z", false, "",
                       true, "b7bf7a7c", 242, "xml",
                       true, "2026-06-30", true, "2026-08-11T00:00:00Z");
  assert o.lei == Str("5493001KJTIIGC8Y1R12");
  assert o.last_update_date == Str("2026-06-30T12:00:00.000Z");
  assert o.last_update_date_source == Str("record_xml");
  assert o.last_update_date_found;
  assert o.snapshot_captured;
  assert o.source_bytes == 242;
  assert o.source_format == "xml";
  LeiExamples();
}

// Contract consumer: the postconditions below each need more than one of
// TwinCompute's contract lines. Dropping any of the four target lines removes
// a fact this method needs, so the mutant is killed.
method TwinComputeContract599(
  lei_present: bool, lei_in: seq<char>, lei_note: seq<char>,
  extracted_present: bool, extracted: seq<char>,
  caller_present: bool, caller: seq<char>,
  sha_present: bool, sha_hex: seq<char>, source_bytes_in: int,
  format_in: seq<char>,
  golden_present: bool, golden: seq<char>,
  captured_present: bool, captured: seq<char>
) returns (o: Out)
  // SPEC S12
  ensures o.lei_checksum_valid == checkValid(lei_present, lei_in) &&
          o.lei_checksum_note == noteOut(lei_present, lei_in, o.lei_checksum_valid, lei_note)
  // SPEC S13
  ensures o.last_update_date_source == sourceChoice(extracted_present, caller_present) &&
          o.last_update_date == dateChoice(extracted_present, extracted, caller_present, caller)
  // SPEC S14
  ensures o.golden_copy_as_of == optFrom(golden_present, golden) &&
          o.captured_at == optFrom(captured_present, captured)
{
  o := TwinCompute(lei_present, lei_in, lei_note, extracted_present, extracted,
                   caller_present, caller, sha_present, sha_hex, source_bytes_in,
                   format_in, golden_present, golden, captured_present, captured);
}
