// Target: art-546-dtcc-ca-iso20022-validator
// Mechanical proof model; no human wrote the spec.
//
// Model of compute(pp)'s decision fields over exact values: strings are
// seq<char>, nullable strings are OptStr, counters are int, and the
// allocated quantity is an exact real with an explicit finite flag.
// NO float types anywhere.
// Inputs are POST-NORMALISATION: the twin driver applies safeStr and
// toUpperCase exactly as kernel.mjs:397-407. Regex tests are written as
// character predicates over those normalized strings. Violation detail
// text is presentation and is not modelled; the ERROR count, the
// structure verdict and the readiness percentage are pinned instead.
// Clause ids: SPEC S1-S14.

const TABLE_VERSION: seq<char> := "DTC-CA-ISO20022-FIELDSET-23890-26-V1"
const TABLE_SOURCE: seq<char> := "DTCC Important Notice 23890-26 (legacy corporate-actions message format decommission -- DTCC operator mandate); ISO 20022 seev.031/seev.033/seev.035 corporate-action message family field set"
const MANDATE_BASIS: seq<char> := "DTCC Important Notice 23890-26 -- legacy corporate-actions message format decommission (DTCC operator mandate: PSE testing 2026-01, Test Facility 2026-03, PROD testing 2026-07, legacy decommission Q3 2027). This is a market-infrastructure migration deadline set by DTCC as CSD operator, NOT a regulatory or statutory deadline."
const DISAMBIGUATION: seq<char> := "validate_dtcc_ca_iso20022_message checks structural message-shape validity (required fields, CAEV code, CUSIP/date formats) of a single DTC corporate-action event message (notification / election / allocation). It does NOT compute entitlement, dividend, rights, or split amounts -- for deterministic entitlement math per record date use corporate-action entitlement recompute (art-547), which chains from this node's output."
const PII_NOTE: seq<char> := "ZERO PII: CUSIP, DTC participant number, event codes, and dates only. No beneficial-owner name, account, or personal identifier enters this kernel -- use synthetic reference IDs."
const NOT_LEGAL_ADVICE: seq<char> := "Not legal, tax, or accounting advice. Message-shape validation output requires review by qualified operations staff before use in production DTC CA processing."

datatype OptStr = NoStr | Str(s: seq<char>)

predicate isDigit(c: char) { '0' <= c <= '9' }
predicate isUpper(c: char) { 'A' <= c <= 'Z' }
predicate isAlnum(c: char) { isUpper(c) || isDigit(c) }

function allDigits(s: seq<char>, i: int): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then true else isDigit(s[i]) && allDigits(s, i + 1)
}

function allAlnum(s: seq<char>, i: int): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then true else isAlnum(s[i]) && allAlnum(s, i + 1)
}

predicate validFunction(mf: seq<char>)
{
  mf == "NOTIFICATION" || mf == "ELECTION" || mf == "ALLOCATION"
}

predicate validCaev(et: seq<char>)
{
  et == "DVCA" || et == "DVSE" || et == "RHDI" || et == "SPLF" || et == "SPLR" ||
  et == "MRGR" || et == "EXOF" || et == "TEND" || et == "REDM" || et == "SHPR"
}

predicate validCusip(c: seq<char>)
{
  |c| == 9 && allAlnum(c, 0)
}

predicate validParticipant(p: seq<char>)
{
  4 <= |p| <= 8 && allDigits(p, 0)
}

predicate isIsoDate(d: seq<char>)
{
  |d| == 10 && isDigit(d[0]) && isDigit(d[1]) && isDigit(d[2]) && isDigit(d[3]) &&
  d[4] == '-' && isDigit(d[5]) && isDigit(d[6]) && d[7] == '-' &&
  isDigit(d[8]) && isDigit(d[9])
}

function eventTypeErr(et: seq<char>): int
{
  if |et| == 0 then 1 else (if !validCaev(et) then 1 else 0)
}

function cusipErr(c: seq<char>): int
{
  if |c| == 0 then 1 else (if !validCusip(c) then 1 else 0)
}

function participantErr(p: seq<char>): int
{
  if |p| == 0 then 1 else (if !validParticipant(p) then 1 else 0)
}

function requiredMissing(mf: seq<char>, et: seq<char>, c: seq<char>, rd: seq<char>, pd: seq<char>, eo: bool, ed: seq<char>, qf: bool, ad: seq<char>): int
{
  if mf == "NOTIFICATION" then
    (if |et| == 0 then 1 else 0) + (if |c| == 0 then 1 else 0) +
    (if |rd| == 0 then 1 else 0) + (if |pd| == 0 then 1 else 0)
  else if mf == "ELECTION" then
    (if |et| == 0 then 1 else 0) + (if |c| == 0 then 1 else 0) +
    (if !eo then 1 else 0) + (if |ed| == 0 then 1 else 0)
  else if mf == "ALLOCATION" then
    (if |et| == 0 then 1 else 0) + (if |c| == 0 then 1 else 0) +
    (if !qf then 1 else 0) + (if |ad| == 0 then 1 else 0)
  else 0
}

function dateErr(d: seq<char>): int
{
  if |d| > 0 && !isIsoDate(d) then 1 else 0
}

function qtyErr(mf: seq<char>, provided: bool, finite: bool, q: real): int
{
  if mf == "ALLOCATION" && provided then
    (if !finite then 1 else (if q < 0.0 then 1 else 0))
  else 0
}

function errorCount(
  mf: seq<char>, et: seq<char>, c: seq<char>, p: seq<char>,
  rd: seq<char>, pd: seq<char>, eo: bool, ed: seq<char>, ad: seq<char>,
  qp: bool, qf: bool, q: real
): int
{
  (if !validFunction(mf) then 1 else 0) + eventTypeErr(et) + cusipErr(c) + participantErr(p) +
  requiredMissing(mf, et, c, rd, pd, eo, ed, qf, ad) +
  dateErr(rd) + dateErr(pd) + dateErr(ed) + dateErr(ad) + qtyErr(mf, qp, qf, q)
}

function readiness(errs: int): int
{
  if errs == 0 then 100 else (if 100 - 15 * errs > 0 then 100 - 15 * errs else 0)
}

datatype Out = Out(
  structure_valid: bool,
  message_function: seq<char>,
  event_type: OptStr,
  error_count: int,
  readiness_pct: int,
  reference_id: OptStr,
  table_version: seq<char>,
  table_source: seq<char>,
  dtcc_operator_mandate_basis: seq<char>,
  disambiguation: seq<char>,
  pii_note: seq<char>,
  not_legal_advice: seq<char>
)

lemma ErrorCountBounds(
  mf: seq<char>, et: seq<char>, c: seq<char>, p: seq<char>,
  rd: seq<char>, pd: seq<char>, eo: bool, ed: seq<char>, ad: seq<char>,
  qp: bool, qf: bool, q: real
)
  ensures 0 <= errorCount(mf, et, c, p, rd, pd, eo, ed, ad, qp, qf, q)
  ensures errorCount(mf, et, c, p, rd, pd, eo, ed, ad, qp, qf, q) <= 13
{
  assert 0 <= eventTypeErr(et) <= 1;
  assert 0 <= cusipErr(c) <= 1;
  assert 0 <= participantErr(p) <= 1;
  assert 0 <= requiredMissing(mf, et, c, rd, pd, eo, ed, qf, ad) <= 4;
  assert 0 <= dateErr(rd) <= 1;
  assert 0 <= dateErr(pd) <= 1;
  assert 0 <= dateErr(ed) <= 1;
  assert 0 <= dateErr(ad) <= 1;
  assert 0 <= qtyErr(mf, qp, qf, q) <= 1;
}

lemma ReadinessBounds(errs: int)
  requires 0 <= errs <= 13
  ensures 0 <= readiness(errs) <= 100
{
}

method TwinCompute(
  mf: seq<char>, et: seq<char>, c: seq<char>, p: seq<char>,
  rd: seq<char>, pd: seq<char>, eo: bool, ed: seq<char>, ad: seq<char>,
  qp: bool, qf: bool, q: real, rid: seq<char>
) returns (o: Out)
  // SPEC S1
  ensures o.structure_valid == (o.error_count == 0)
  // SPEC S2
  ensures o.error_count == errorCount(mf, et, c, p, rd, pd, eo, ed, ad, qp, qf, q)
  // SPEC S3
  ensures o.readiness_pct == readiness(o.error_count)
  // SPEC S4
  ensures o.message_function == (if validFunction(mf) then mf else "UNKNOWN")
  // SPEC S5
  ensures o.event_type == (if |et| == 0 then NoStr else Str(et))
  // SPEC S6
  ensures o.reference_id == (if |rid| == 0 then NoStr else Str(rid))
  // SPEC S7
  ensures o.table_version == TABLE_VERSION
  // SPEC S8
  ensures o.table_source == TABLE_SOURCE
  // SPEC S9
  ensures o.dtcc_operator_mandate_basis == MANDATE_BASIS
  // SPEC S10
  ensures o.disambiguation == DISAMBIGUATION
  // SPEC S11
  ensures o.pii_note == PII_NOTE
  // SPEC S12
  ensures o.not_legal_advice == NOT_LEGAL_ADVICE
  // SPEC S13
  ensures 0 <= o.error_count <= 13
  // SPEC S14
  ensures (o.message_function == "UNKNOWN") == !validFunction(mf)
{
  var errs: int := errorCount(mf, et, c, p, rd, pd, eo, ed, ad, qp, qf, q);
  var mfo: seq<char> := if validFunction(mf) then mf else "UNKNOWN";
  var eto: OptStr := if |et| == 0 then NoStr else Str(et);
  var rido: OptStr := if |rid| == 0 then NoStr else Str(rid);
  ErrorCountBounds(mf, et, c, p, rd, pd, eo, ed, ad, qp, qf, q);
  ReadinessBounds(errs);
  o := Out(errs == 0, mfo, eto, errs, readiness(errs), rido, TABLE_VERSION, TABLE_SOURCE,
           MANDATE_BASIS, DISAMBIGUATION, PII_NOTE, NOT_LEGAL_ADVICE);
}

method AssertSpec(
  mf: seq<char>, et: seq<char>, c: seq<char>, p: seq<char>,
  rd: seq<char>, pd: seq<char>, eo: bool, ed: seq<char>, ad: seq<char>,
  qp: bool, qf: bool, q: real, rid: seq<char>
)
{
  var o := TwinCompute(mf, et, c, p, rd, pd, eo, ed, ad, qp, qf, q, rid);
  assert o.structure_valid == (o.error_count == 0);
  assert o.error_count == errorCount(mf, et, c, p, rd, pd, eo, ed, ad, qp, qf, q);
  assert o.readiness_pct == readiness(o.error_count);
  assert o.message_function == (if validFunction(mf) then mf else "UNKNOWN");
  assert o.event_type == (if |et| == 0 then NoStr else Str(et));
  assert o.reference_id == (if |rid| == 0 then NoStr else Str(rid));
  assert o.table_version == TABLE_VERSION;
  assert o.table_source == TABLE_SOURCE;
  assert o.dtcc_operator_mandate_basis == MANDATE_BASIS;
  assert o.disambiguation == DISAMBIGUATION;
  assert o.pii_note == PII_NOTE;
  assert o.not_legal_advice == NOT_LEGAL_ADVICE;
  assert 0 <= o.error_count <= 13;
  assert (o.message_function == "UNKNOWN") == !validFunction(mf);
  ErrorCountBounds(mf, et, c, p, rd, pd, eo, ed, ad, qp, qf, q);
  ReadinessBounds(o.error_count);
}
