import { executionHash } from './_hash.mjs';

// art-859-verify-document-span: re-extract one value from a supplied document and check it against a
// span record (profile ocg-document-span@1). The claim it supports is exactly "this value is bound to
// this document at this location": no origin, issuer or accuracy claim.
//
// DIGEST SPLIT (declared, measured-first rule): the zkVM guest has no sha256 primitive for document
// bytes. The caller (the page, via WebCrypto, or the worker) computes the document sha256 and supplies
// it as `document_sha256_computed`; step 1 compares that value with the record. The same split applies to
// the published kernel digest list: the caller supplies `published_kernel_digests`. The receipt states
// this split in `output_payload.digest_split`.

const TOOL_ID = 'art-859-verify-document-span';
const TOOL_VERSION = '1.0.0';

export const meta = {
  tool_id: TOOL_ID, tool_version: TOOL_VERSION,
  mcp_name: 'compute_verify_document_span',
  mandate_type: 'compliance_control', gpu: false,
};

/* ===== inlined _csv (RISC0 guest provides only _hash; bundle import is unavailable in-guest) ===== */
// _csv.bundle.mjs - RFC 4180 CSV parse + column summary bundle (SHARED-CSV-AND-PAGE-XML-1).
//
// PURPOSE: a reusable, zero-import, guest-safe pure-JS module implementing:
//   - an RFC 4180 parser: quoted fields, embedded commas, embedded CRLF inside
//     quotes, doubled quotes ("") decoding to one literal quote, records
//     separated by CRLF (a bare LF is accepted as a record terminator and
//     reported via the `bare_lf` flag; a CR NOT followed by LF is a structured
//     refusal, LONE_CR — RFC 4180 2.1/2.2 define the record break as CRLF and
//     a bare CR is never a field or record character).
//   - a header map: the first record becomes the column-name row; records are
//     addressable by name via recordsAsObjects().
//   - declared caps on input bytes (UTF-8, counted by a pure-JS byte-length
//     counter — the guest has no TextEncoder and GUEST-BUILTIN-GATE-1 forbids
//     it), record count and column count, each enforced BEFORE parsing with a
//     structured refusal (INPUT_TOO_LARGE / TOO_MANY_ROWS / TOO_MANY_COLUMNS),
//     never a silent truncation and never an unbounded loop.
//   - the estate's CSV-injection guard, inlined verbatim from
//     chaingraph/kernels/_csv_injection.mjs (its `sanitizeCsvField` /
//     `serializeCsvField` bodies are byte-identical to that file's), so any
//     value this module emits toward an export surface carries the OWASP
//     formula-prefix mitigation from the single existing SSOT rather than a
//     re-derived regex.
//
// VALUES ARE STRINGS. Every parsed field is returned exactly as the bytes
// decode — no numeric coercion of any kind (numeric parsing belongs to
// _money and the wave kernels; a parser that guesses types is a defect).
//
// NO ENGINE TRANSCENDENTALS, no Date, no regex with catastrophic backtracking
// (the parser is a single forward pass with one character of lookahead).
// Only string compare, charCodeAt and index arithmetic appear — all
// IEEE-754/V8/QuickJS/RV32IM-portable.
//
// COMPOSITION CONTRACT (ACCT-INFRA-KERNELS-BUILD-SPEC.md Sec 4): this bundle is
// inlined VERBATIM into consuming kernels between sentinel comments, never
// imported at runtime — the RISC0 guest provides only `_hash`. It carries no
// `meta`/`compute` export and is not itself an OCG node.
//
// GUEST-BUILTIN-GATE-1: no TextEncoder/atob/btoa/URL anywhere below.

const _csv = (function () {
'use strict';

// ===================== declared caps (SHARED-CSV-AND-PAGE-XML-1) ============
//
// Enforced before any parsing work, in this order: bytes, then rows, then
// columns. Each overage is a named structured refusal naming the cap and the
// measured value — never a silent clamp, never a throw.

const MAX_BYTES = 1000000;   // 1 MB of UTF-8 input
const MAX_ROWS = 10000;      // data records, header excluded
const MAX_COLS = 512;        // fields per record

// ===================== UTF-8 byte length (pure JS, no TextEncoder) ==========
//
// Counts the UTF-8 byte length of a string with the same surrogate semantics
// as the ART595-ART590-UTF8-FIX-1 encoder: unpaired surrogates encode as
// U+FFFD (3 bytes). This is a LENGTH counter only — it produces no bytes, so
// it is not a second encoder.

function utf8ByteLength(str) {
  let bytes = 0;
  for (let i = 0; i < str.length; i++) {
    let code = str.charCodeAt(i);
    if (code >= 0xd800 && code <= 0xdbff) {
      const next = i + 1 < str.length ? str.charCodeAt(i + 1) : 0;
      if (next >= 0xdc00 && next <= 0xdfff) {
        i++;            // surrogate pair: 4 bytes
        bytes += 4;
        continue;
      }
      code = 0xfffd;    // unpaired high surrogate: 3 bytes as U+FFFD
    } else if (code >= 0xdc00 && code <= 0xdfff) {
      code = 0xfffd;    // lone low surrogate: 3 bytes as U+FFFD
    }
    if (code < 0x80) bytes += 1;
    else if (code < 0x800) bytes += 2;
    else if (code < 0x10000) bytes += 3;
    else bytes += 4;
  }
  return bytes;
}

// ===================== CSV-injection guard (inlined SSOT) ===================
//
// Byte-identical port of chaingraph/kernels/_csv_injection.mjs (WORKBOOK-1-
// BUILD-SPEC.md Sec WB-5, the estate's single CSV-injection SSOT, itself factored
// from chaingraph/workbook/workbook.mjs). OWASP CSV Injection cheat sheet: a
// field whose first character is one of = + - @ TAB CR is a formula trigger in
// Excel/Sheets/LibreOffice even when the field is quoted — quoting alone does
// NOT neutralize it. Mitigation is to prefix such a field with a literal
// single quote before quoting.

const CSV_INJECTION_RE = /^[=+\-@\t\r]/;

// True if `raw` (stringified) would be interpreted as a formula by a
// spreadsheet importer unless prefixed.
function isCsvInjectionRisk(raw) {
  const s = raw === null || raw === undefined ? '' : String(raw);
  return CSV_INJECTION_RE.test(s);
}

// Prefixes a dangerous leading character with `'` (OWASP mitigation). Safe
// fields pass through verbatim.
function sanitizeCsvField(raw) {
  let s = raw === null || raw === undefined ? '' : String(raw);
  if (CSV_INJECTION_RE.test(s)) s = `'${s}`;
  return s;
}

// Full RFC 4180 field serialization: sanitize, then quote if the field needs
// it (contains a quote/comma/CR/LF, or was sanitized).
function serializeCsvField(raw) {
  const wasRisk = isCsvInjectionRisk(raw);
  let s = sanitizeCsvField(raw);
  const mustQuote = wasRisk || /[",\r\n]/.test(s);
  if (mustQuote) s = `"${s.replace(/"/g, '""')}"`;
  return s;
}

function serializeCsvRow(row) {
  return row.map(serializeCsvField).join(',');
}

function serializeCsvRows(rows) {
  return rows.map(serializeCsvRow).join('\r\n') + '\r\n';
}

// ===================== RFC 4180 parse (single forward pass) =================
//
// Grammar implemented (RFC 4180 Section 2, with the two declared deviations
// stated in the header: bare LF accepted and flagged; bare CR refused):
//   file      = [header CRLF] record *(CRLF record) [CRLF]
//   record    = field *(COMMA field)
//   field     = escaped / non-escaped
//   escaped   = DQUOTE *(TEXTDATA / COMMA / CR / LF / 2DQUOTE) DQUOTE
//
// A quote inside a non-escaped field is a refusal (QUOTE_IN_UNQUOTED_FIELD):
// RFC 4180 2.5-2.6 allow double-quotes ONLY inside an escaped field, and the
// common spreadsheet reading of `a"b` as literal `a"b` is a guess this parser
// declines to make. Nothing after a record's closing DQUOTE but a comma or a
// record break is refused for the same reason (CHAR_AFTER_QUOTE).

function parseCsv(text, opts) {
  const options = opts || {};
  const header = options.header !== false; // default: first record is the header
  const maxBytes = options.max_bytes == null ? MAX_BYTES : options.max_bytes;
  const maxRows = options.max_rows == null ? MAX_ROWS : options.max_rows;
  const maxCols = options.max_cols == null ? MAX_COLS : options.max_cols;

  if (typeof text !== 'string') {
    return { ok: false, error: 'NOT_A_STRING', records: [], header: null, flags: {}, bounds: boundsOf(maxBytes, maxRows, maxCols, 0, 0, 0) };
  }

  // BOM: a leading U+FEFF is stripped and REPORTED (flag bom_stripped), not
  // silently kept as the first header cell's first character — a kept BOM
  // poisons the first column name for every downstream header map.
  const flags = {};
  let body = text;
  if (body.length > 0 && body.charCodeAt(0) === 0xfeff) {
    body = body.slice(1);
    flags.bom_stripped = true;
  }

  const byteCount = utf8ByteLength(body);
  if (byteCount > maxBytes) {
    return { ok: false, error: 'INPUT_TOO_LARGE', records: [], header: null, flags, bounds: boundsOf(maxBytes, maxRows, maxCols, byteCount, 0, 0) };
  }

  // Empty input: zero records, not an error (an empty upload is a decision a
  // caller may legitimately need to hash), with an explicit empty flag.
  if (body.length === 0) {
    flags.empty_input = true;
    return { ok: true, error: null, records: [], header: null, flags, bounds: boundsOf(maxBytes, maxRows, maxCols, 0, 0, 0) };
  }

  const records = [];
  const fields = [];
  let field = '';
  let inQuotes = false;
  let fieldWasQuoted = false;
  let justClosedQuote = false; // last significant char of this field was a closing DQUOTE
  let rowHasContent = false;
  let i = 0;
  const n = body.length;

  while (i < n) {
    const c = body.charCodeAt(i);

    if (inQuotes) {
      if (c === 0x22) { // DQUOTE
        if (i + 1 < n && body.charCodeAt(i + 1) === 0x22) {
          field += '"'; // doubled quote decodes to one literal quote
          i += 2;
        } else {
          inQuotes = false; // closing quote; next char must be , CR LF or EOF
          justClosedQuote = true;
          i++;
        }
      } else {
        field += body[i]; // any other character, including CR and LF, is literal
        i++;
      }
      continue;
    }

    if (c === 0x22) { // opening quote — legal only at a field start
      if (field.length !== 0) {
        return refuse('QUOTE_IN_UNQUOTED_FIELD', records, header, flags, fieldWasQuoted, maxBytes, maxRows, maxCols, byteCount);
      }
      inQuotes = true;
      fieldWasQuoted = true;
      rowHasContent = true;
      justClosedQuote = false;
      i++;
      continue;
    }

    if (c === 0x2c) { // comma: end of field
      fields.push(field);
      field = '';
      fieldWasQuoted = false;
      justClosedQuote = false;
      rowHasContent = true;
      i++;
      continue;
    }

    if (c === 0x0d) { // CR
      if (i + 1 < n && body.charCodeAt(i + 1) === 0x0a) { // CRLF: end of record
        i += 2;
        const done = endRecord(records, fields, field, header, maxRows, maxCols);
        if (done.error) return refuse(done.error, records, header, flags, fieldWasQuoted, maxBytes, maxRows, maxCols, byteCount, done.detail);
        field = '';
        fieldWasQuoted = false;
        justClosedQuote = false;
        rowHasContent = false;
        continue;
      }
      return refuse('LONE_CR', records, header, flags, fieldWasQuoted, maxBytes, maxRows, maxCols, byteCount);
    }

    if (c === 0x0a) { // bare LF: accepted record terminator, flagged
      flags.bare_lf = true;
      i++;
      const done = endRecord(records, fields, field, header, maxRows, maxCols);
      if (done.error) return refuse(done.error, records, header, flags, fieldWasQuoted, maxBytes, maxRows, maxCols, byteCount, done.detail);
      field = '';
      fieldWasQuoted = false;
      justClosedQuote = false;
      rowHasContent = false;
      continue;
    }

    // A double-quote is not legal mid-field in an unquoted field (RFC 4180
    // Section 2.5-2.6), and neither is any character between a field's
    // closing DQUOTE and its field terminator ("a","b"x — CHAR_AFTER_QUOTE);
    // every other character is literal TEXTDATA.
    if (justClosedQuote) {
      return refuse('CHAR_AFTER_QUOTE', records, header, flags, fieldWasQuoted, maxBytes, maxRows, maxCols, byteCount);
    }
    field += body[i];
    rowHasContent = true;
    i++;
  }

  // End of input: flush the final field/record (a trailing CRLF already
  // flushed it; `rowHasContent`/length checks keep an empty trailing record
  // from being invented).
  if (inQuotes) {
    return refuse('QUOTE_NOT_CLOSED', records, header, flags, fieldWasQuoted, maxBytes, maxRows, maxCols, byteCount);
  }
  if (field.length !== 0 || fields.length !== 0 || rowHasContent) {
    const done = endRecord(records, fields, field, header, maxRows, maxCols);
    if (done.error) return refuse(done.error, records, header, flags, fieldWasQuoted, maxBytes, maxRows, maxCols, byteCount, done.detail);
  }

  // header map: split the first record off when requested.
  let headerRow = null;
  let dataRows = records;
  if (header && records.length > 0) {
    headerRow = records[0];
    dataRows = records.slice(1);
  }

  return {
    ok: true, error: null,
    header: headerRow,
    records: header ? dataRows : records,
    raw_record_count: records.length,
    flags,
    bounds: boundsOf(maxBytes, maxRows, maxCols, byteCount, dataRows.length, headerRow ? headerRow.length : (records[0] ? records[0].length : 0)),
  };
}

// Flush one completed record. Refuses ragged rows against the FIRST record's
// width (RFC 4180 2.2: each record "SHOULD contain the same number of
// fields"; this parser declares SHOULD as MUST and refuses, naming both
// counts) and enforces the row/column caps as named refusals.
function endRecord(records, fields, lastField, headerMode, maxRows, maxCols) {
  const record = fields.concat([lastField]);
  fields.length = 0; // consume the shared field buffer on EVERY path — a stale buffer would append prior records' fields to the next one
  // A record composed solely of one empty unquoted field is the empty-line
  // case only when nothing preceded it; RFC 4180 has no empty records, so a
  // truly empty line is skipped (and would already have been flushed by the
  // preceding record break).
  if (record.length === 1 && record[0] === '' ) {
    return { error: null };
  }
  if (records.length > 0 && record.length !== records[0].length) {
    return { error: 'RAGGED_ROW', detail: { row_index: records.length, expected: records[0].length, got: record.length } };
  }
  if (record.length > maxCols) {
    return { error: 'TOO_MANY_COLUMNS', detail: { row_index: records.length, max_cols: maxCols, got: record.length } };
  }
  if (records.length >= maxRows) {
    return { error: 'TOO_MANY_ROWS', detail: { max_rows: maxRows } };
  }
  records.push(record);
  return { error: null };
}

function refuse(error, records, header, flags, fieldWasQuoted, maxBytes, maxRows, maxCols, byteCount, detail) {
  const width = records.length > 0 ? records[0].length : (detail && detail.expected) || 0;
  return {
    ok: false, error, detail: detail || null,
    header: header && records.length > 0 ? records[0] : null,
    records: header ? records.slice(1) : records,
    flags, bounds: boundsOf(maxBytes, maxRows, maxCols, byteCount, records.length, width),
  };
}

function boundsOf(maxBytes, maxRows, maxCols, bytesUsed, rowsUsed, colsUsed) {
  return { max_bytes: maxBytes, max_rows: maxRows, max_cols: maxCols, bytes_used: bytesUsed, rows_used: rowsUsed, cols_used: colsUsed };
}

// ===================== header map + column summary ==========================

// Address records by column name: the header row's names map to field indexes.
// Duplicate column names are a structured refusal (DUPLICATE_COLUMN) — an
// ambiguous map is worse than no map. Returns {ok, objects, columns} or
// {ok:false, error, detail}.
function recordsAsObjects(parsed) {
  if (!parsed || !parsed.ok) return { ok: false, error: parsed ? parsed.error : 'NO_PARSE', objects: [], columns: [] };
  if (!Array.isArray(parsed.header)) return { ok: false, error: 'NO_HEADER', objects: [], columns: [] };
  const seen = Object.create(null);
  for (let i = 0; i < parsed.header.length; i++) {
    const name = parsed.header[i];
    if (Object.prototype.hasOwnProperty.call(seen, name)) {
      return { ok: false, error: 'DUPLICATE_COLUMN', detail: { column: name, first_index: seen[name], duplicate_index: i }, objects: [], columns: parsed.header };
    }
    seen[name] = i;
  }
  const objects = [];
  for (let r = 0; r < parsed.records.length; r++) {
    const rec = parsed.records[r];
    const obj = Object.create(null);
    for (let c = 0; c < parsed.header.length; c++) {
      obj[parsed.header[c]] = rec[c];
    }
    objects.push(obj);
  }
  return { ok: true, error: null, objects, columns: parsed.header };
}

// Per-column summary over the parsed data records: name, non_empty_count,
// empty_count, min_length, max_length, all_quoted is NOT tracked (quoting is
// a serialization detail, not data) — length stats are over the decoded
// string values. Deterministic, capped inputs only.
function columnSummary(parsed) {
  if (!parsed || !parsed.ok) return { ok: false, error: parsed ? parsed.error : 'NO_PARSE', columns: [] };
  const width = parsed.header ? parsed.header.length : (parsed.records.length > 0 ? parsed.records[0].length : 0);
  const cols = [];
  for (let c = 0; c < width; c++) {
    cols.push({
      index: c,
      name: parsed.header ? parsed.header[c] : null,
      non_empty_count: 0,
      empty_count: 0,
      min_length: -1,
      max_length: 0,
    });
  }
  for (let r = 0; r < parsed.records.length; r++) {
    const rec = parsed.records[r];
    for (let c = 0; c < cols.length; c++) {
      const v = rec[c];
      if (v === '') {
        cols[c].empty_count++;
      } else {
        cols[c].non_empty_count++;
        const len = v.length;
        if (cols[c].min_length === -1 || len < cols[c].min_length) cols[c].min_length = len;
        if (len > cols[c].max_length) cols[c].max_length = len;
      }
    }
  }
  for (let c = 0; c < cols.length; c++) {
    if (cols[c].min_length === -1) cols[c].min_length = 0; // column entirely empty
  }
  return { ok: true, error: null, columns: cols };
}

return Object.freeze({
  MAX_BYTES, MAX_ROWS, MAX_COLS, CSV_INJECTION_RE,
  utf8ByteLength,
  isCsvInjectionRisk, sanitizeCsvField, serializeCsvField, serializeCsvRow, serializeCsvRows,
  parseCsv, recordsAsObjects, columnSummary,
});
})();

// Export retained ONLY for this bundle's own PBT floor to import and exercise
// internals directly (chaingraph/kernels/__proptests__/art-788-*.proptest.mjs).
// Consuming kernels NEVER import this — they inline the IIFE above verbatim
// between sentinel comments and destructure the local `_csv` const, per the
// composition contract (ACCT-INFRA-KERNELS-BUILD-SPEC.md Sec 4.1 rule 1). This
// export line sits OUTSIDE the inlined region by construction, so the
// inlined copy in art-788's kernel.mjs stays byte-identical to everything
// above it, sentinel to sentinel.
/* ===== END inlined _csv ===== */

const { parseCsv, utf8ByteLength } = _csv;

const PROFILE_ID = 'ocg-document-span@1';
const RECORD_TYPE = 'document-span';

// ---- own-key helpers ----
function ownGet(obj, key) {
  if (obj === null || typeof obj !== 'object') return undefined;
  return Object.hasOwn(obj, key) ? obj[key] : undefined;
}
function isObj(v) { return v !== null && typeof v === 'object' && !Array.isArray(v); }

// ---- RFC 6901 ----
function decodeToken(raw) {
  let out = '';
  for (let i = 0; i < raw.length; i++) {
    const c = raw[i];
    if (c === '~') {
      const next = raw[i + 1];
      if (next === '0') { out += '~'; i++; continue; }
      if (next === '1') { out += '/'; i++; continue; }
      return null;
    }
    out += c;
  }
  return out;
}

function resolveJsonPointer(pointer, doc) {
  if (typeof pointer !== 'string') return { ok: false, reason: 'POINTER_NOT_A_STRING' };
  if (pointer === '') return { ok: true, value: doc };
  if (!pointer.startsWith('/')) return { ok: false, reason: 'POINTER_ILL_FORMED' };
  let cur = doc;
  const raws = pointer.split('/').slice(1);
  for (const raw of raws) {
    const token = decodeToken(raw);
    if (token === null) return { ok: false, reason: 'POINTER_ILL_FORMED' };
    if (cur === null || typeof cur !== 'object') return { ok: false, reason: 'POINTER_MISS' };
    if (Array.isArray(cur)) {
      const idx = /^[0-9]+$/.test(token) ? Number(token) : -1;
      if (!Number.isInteger(idx) || idx < 0 || idx >= cur.length) return { ok: false, reason: 'POINTER_MISS' };
      cur = cur[idx];
      continue;
    }
    if (!Object.hasOwn(cur, token)) return { ok: false, reason: 'POINTER_MISS' };
    cur = ownGet(cur, token);
  }
  return { ok: true, value: cur };
}

// ---- normalization (refusal first; closed list of four) ----
const DECIMAL_RE = /^[+-]?[0-9]+(\.[0-9]+)?$/;
const INTEGER_RE = /^[+-]?[0-9]+$/;
const DATE_RE = /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/;
const COMMITMENT_RE = /^sha256:[0-9a-f]{64}$/;

function daysInMonth(year, month) {
  if (month === 1 || month === 3 || month === 5 || month === 7 || month === 8 || month === 10 || month === 12) return 31;
  if (month === 4 || month === 6 || month === 9 || month === 11) return 30;
  if (year % 4 !== 0) return 28;
  if (year % 100 !== 0) return 29;
  if (year % 400 !== 0) return 28;
  return 29;
}

function normalize(lexical, rule) {
  if (rule === 'string-exact') return { ok: true, value: lexical };
  if (rule === 'decimal-plain') {
    if (!DECIMAL_RE.test(lexical)) return { ok: false, code: 'REFUSED_DECIMAL_GRAMMAR' };
    const value = Number(lexical);
    if (!Number.isFinite(value)) return { ok: false, code: 'REFUSED_DECIMAL_NOT_FINITE' };
    return { ok: true, value };
  }
  if (rule === 'integer-plain') {
    if (!INTEGER_RE.test(lexical)) return { ok: false, code: 'REFUSED_INTEGER_GRAMMAR' };
    const value = Number(lexical);
    if (!Number.isSafeInteger(value)) return { ok: false, code: 'REFUSED_INTEGER_NOT_SAFE' };
    return { ok: true, value };
  }
  if (rule === 'date-iso') {
    if (!DATE_RE.test(lexical)) return { ok: false, code: 'REFUSED_DATE_FORMAT' };
    const year = Number(lexical.slice(0, 4));
    const month = Number(lexical.slice(5, 7));
    const day = Number(lexical.slice(8, 10));
    if (month < 1 || month > 12) return { ok: false, code: 'REFUSED_DATE_NOT_CALENDAR' };
    if (day < 1 || day > daysInMonth(year, month)) return { ok: false, code: 'REFUSED_DATE_NOT_CALENDAR' };
    return { ok: true, value: lexical };
  }
  return { ok: false, code: 'REFUSED_NORMALIZATION_OFF_LIST' };
}

// Step 4 compares the normalized value with the policy value. The normalized value is always a
// string or a finite number, and the canonical form of such a primitive is injective, so primitive
// equality of the same JSON type is the same test as equality of canonical digests (no in-guest hash).
function sameCanonicalValue(a, b) {
  if (typeof a === 'string') return typeof b === 'string' && a === b;
  if (typeof a === 'number') return typeof b === 'number' && a === b;
  return false;
}

// ---- record shape (mirrors chaingraph/standard/ocg-document-span-v1.schema.json) ----
const MEDIA_TYPES = ['text/csv', 'application/json'];
const NORMALIZATIONS = ['string-exact', 'decimal-plain', 'integer-plain', 'date-iso'];
const HEX64_RE = /^[0-9a-f]{64}$/;
const KERNEL_DIGEST_RE = /^sha256:[0-9a-f]{64}$/;
const TOOL_ID_RE = /^art-[0-9]+-[a-z0-9-]+$/;
const POINTER_RE = /^(\/([^/~]|~[01])*)*$/;
const SOURCE_REF_RE = /^[^/\\]+$/;

function isPlainInteger(v) {
  return typeof v === 'number' && Number.isInteger(v) && v >= 0;
}

function checkRecordShape(record) {
  if (!isObj(record)) return { ok: false, reason_code: 'RECORD_SHAPE_NOT_AN_OBJECT', detail: {} };
  if (ownGet(record, 'type') !== RECORD_TYPE) return { ok: false, reason_code: 'RECORD_SHAPE_TYPE', detail: { path: 'type' } };
  const pointer = ownGet(record, 'pointer');
  if (typeof pointer !== 'string' || !POINTER_RE.test(pointer)) return { ok: false, reason_code: 'RECORD_SHAPE_POINTER', detail: { path: 'pointer' } };
  const sourceRef = ownGet(record, 'source_ref');
  if (typeof sourceRef !== 'string' || !SOURCE_REF_RE.test(sourceRef)) return { ok: false, reason_code: 'RECORD_SHAPE_SOURCE_REF', detail: { path: 'source_ref' } };
  const proof = ownGet(record, 'proof');
  if (!isObj(proof)) return { ok: false, reason_code: 'RECORD_SHAPE_PROOF', detail: { path: 'proof' } };
  if (ownGet(proof, 'profile') !== PROFILE_ID) return { ok: false, reason_code: 'RECORD_SHAPE_PROFILE', detail: { path: 'proof.profile' } };
  const document = ownGet(proof, 'document');
  if (!isObj(document)) return { ok: false, reason_code: 'RECORD_SHAPE_DOCUMENT', detail: { path: 'proof.document' } };
  if (typeof ownGet(document, 'sha256') !== 'string' || !HEX64_RE.test(ownGet(document, 'sha256'))) {
    return { ok: false, reason_code: 'RECORD_SHAPE_DOCUMENT_DIGEST', detail: { path: 'proof.document.sha256' } };
  }
  if (!MEDIA_TYPES.includes(ownGet(document, 'media_type'))) {
    return { ok: false, reason_code: 'RECORD_SHAPE_MEDIA_TYPE', detail: { path: 'proof.document.media_type' } };
  }
  if (!isPlainInteger(ownGet(document, 'bytes')) || ownGet(document, 'bytes') < 1) {
    return { ok: false, reason_code: 'RECORD_SHAPE_DOCUMENT_BYTES', detail: { path: 'proof.document.bytes' } };
  }
  const locator = ownGet(proof, 'locator');
  if (!isObj(locator)) return { ok: false, reason_code: 'RECORD_SHAPE_LOCATOR', detail: { path: 'proof.locator' } };
  const scheme = ownGet(locator, 'scheme');
  if (scheme === 'csv-rfc4180-cell') {
    if (!isPlainInteger(ownGet(locator, 'record'))) return { ok: false, reason_code: 'RECORD_SHAPE_LOCATOR_RECORD', detail: { path: 'proof.locator.record' } };
    if (!isPlainInteger(ownGet(locator, 'column'))) return { ok: false, reason_code: 'RECORD_SHAPE_LOCATOR_COLUMN', detail: { path: 'proof.locator.column' } };
    const header = ownGet(locator, 'header');
    if (typeof header !== 'string' || header.length < 1) return { ok: false, reason_code: 'RECORD_SHAPE_LOCATOR_HEADER', detail: { path: 'proof.locator.header' } };
    const rowKey = ownGet(locator, 'row_key');
    if (rowKey !== undefined && rowKey !== null) {
      if (!isObj(rowKey)) return { ok: false, reason_code: 'RECORD_SHAPE_ROW_KEY', detail: { path: 'proof.locator.row_key' } };
      const rkColumn = ownGet(rowKey, 'column');
      if (typeof rkColumn !== 'string' || rkColumn.length < 1) return { ok: false, reason_code: 'RECORD_SHAPE_ROW_KEY_COLUMN', detail: { path: 'proof.locator.row_key.column' } };
      if (typeof ownGet(rowKey, 'value') !== 'string') return { ok: false, reason_code: 'RECORD_SHAPE_ROW_KEY_VALUE', detail: { path: 'proof.locator.row_key.value' } };
    }
  } else if (scheme === 'json-pointer') {
    const sub = ownGet(locator, 'pointer');
    if (typeof sub !== 'string' || !POINTER_RE.test(sub)) return { ok: false, reason_code: 'RECORD_SHAPE_LOCATOR_POINTER', detail: { path: 'proof.locator.pointer' } };
  } else {
    return { ok: false, reason_code: 'RECORD_SHAPE_LOCATOR_SCHEME', detail: { path: 'proof.locator.scheme' } };
  }
  const extractor = ownGet(proof, 'extractor');
  if (!isObj(extractor)) return { ok: false, reason_code: 'RECORD_SHAPE_EXTRACTOR', detail: { path: 'proof.extractor' } };
  const toolId = ownGet(extractor, 'tool_id');
  if (typeof toolId !== 'string' || !TOOL_ID_RE.test(toolId)) return { ok: false, reason_code: 'RECORD_SHAPE_EXTRACTOR_TOOL_ID', detail: { path: 'proof.extractor.tool_id' } };
  const kernelDigest = ownGet(extractor, 'kernel_digest');
  if (typeof kernelDigest !== 'string' || !KERNEL_DIGEST_RE.test(kernelDigest)) return { ok: false, reason_code: 'RECORD_SHAPE_EXTRACTOR_DIGEST', detail: { path: 'proof.extractor.kernel_digest' } };
  if (typeof ownGet(proof, 'lexical') !== 'string') return { ok: false, reason_code: 'RECORD_SHAPE_LEXICAL', detail: { path: 'proof.lexical' } };
  if (!NORMALIZATIONS.includes(ownGet(proof, 'normalization'))) return { ok: false, reason_code: 'RECORD_SHAPE_NORMALIZATION', detail: { path: 'proof.normalization' } };
  return { ok: true };
}

// ---- the report (SPEC section 23.2 shape plus reason_code/detail) ----
function report(record, structural, verifiable, reasonCode, detail) {
  const rec = isObj(record) ? record : null;
  const proof = rec === null ? undefined : ownGet(rec, 'proof');
  const pointer = rec === null ? undefined : ownGet(rec, 'pointer');
  const type = rec === null ? undefined : ownGet(rec, 'type');
  const profile = isObj(proof) ? ownGet(proof, 'profile') : undefined;
  return {
    pointer: pointer === undefined ? null : pointer,
    type: type === undefined ? null : type,
    profile: profile === undefined ? null : profile,
    structural,
    verifiable,
    reason_code: reasonCode,
    detail: detail || {},
  };
}

// o: { documentText (string|undefined), documentDigest (hex|undefined), policy (object|undefined),
//      digestHexes (array|undefined) }
function verifyDocumentSpan(record, o) {
  const shape = checkRecordShape(record);
  if (!shape.ok) return report(record, 'fail', 'failed', shape.reason_code, shape.detail);

  const proof = ownGet(record, 'proof');
  const document = ownGet(proof, 'document');
  const locator = ownGet(proof, 'locator');
  const extractor = ownGet(proof, 'extractor');
  const lexical = ownGet(proof, 'lexical');
  const normalization = ownGet(proof, 'normalization');

  let policyValue;
  let policyPresent = false;
  if (o.policy !== undefined) {
    const resolved = resolveJsonPointer(ownGet(record, 'pointer'), o.policy);
    if (!resolved.ok) return report(record, 'fail', 'failed', 'POINTER_NOT_IN_POLICY', { pointer_reason: resolved.reason });
    if (typeof resolved.value === 'string' && COMMITMENT_RE.test(resolved.value)) {
      return report(record, 'fail', 'failed', 'PRIVATE_INPUT_COMMITMENT_REFUSED', {});
    }
    policyValue = resolved.value;
    policyPresent = true;
  }

  if (o.documentText === undefined) {
    if (policyPresent) {
      const norm = normalize(lexical, normalization);
      if (!norm.ok) return report(record, 'fail', 'failed', norm.code, {});
      if (!sameCanonicalValue(norm.value, policyValue)) {
        return report(record, 'pass', 'failed', 'STEP4_DIGEST_MISMATCH', { from: 'lexical-only' });
      }
    }
    return report(record, 'pass', 'external', policyPresent ? 'SELF_CONSISTENT_WITH_POLICY' : 'SELF_CONSISTENT_NO_POLICY', {});
  }

  // Step 1: the caller-computed document digest binds; the declared byte count must agree.
  if (o.documentDigest !== ownGet(document, 'sha256')) {
    return report(record, 'fail', 'failed', 'DOCUMENT_DIGEST_MISMATCH', {});
  }
  const byteLength = utf8ByteLength(o.documentText);
  if (byteLength !== ownGet(document, 'bytes')) {
    return report(record, 'fail', 'failed', 'DOCUMENT_BYTES_MISMATCH', { declared: ownGet(document, 'bytes'), measured: byteLength });
  }

  // Step 2: extraction. One parser for CSV (the inlined shared bundle), an RFC 6901 walk for JSON.
  let extracted;
  if (ownGet(document, 'media_type') === 'text/csv') {
    const parsed = parseCsv(o.documentText);
    if (!parsed.ok) return report(record, 'fail', 'failed', 'CSV_PARSE_REFUSED', { error: parsed.error, detail: parsed.detail === undefined ? null : parsed.detail });
    const header = parsed.header;
    if (!Array.isArray(header) || header.length === 0) return report(record, 'fail', 'failed', 'CSV_NO_HEADER', {});
    const seen = new Map();
    for (let i = 0; i < header.length; i++) {
      const name = header[i];
      if (typeof name !== 'string') return report(record, 'fail', 'failed', 'CSV_HEADER_NOT_A_STRING', { index: i });
      if (seen.has(name)) return report(record, 'fail', 'failed', 'DUPLICATE_HEADER', { column: name, first_index: seen.get(name), duplicate_index: i });
      seen.set(name, i);
    }
    if (ownGet(locator, 'scheme') !== 'csv-rfc4180-cell') return report(record, 'fail', 'failed', 'LOCATOR_SCHEME_MEDIA_TYPE_MISMATCH', {});
    const recordIndex = ownGet(locator, 'record');
    const columnIndex = ownGet(locator, 'column');
    if (recordIndex >= parsed.records.length || columnIndex >= header.length) {
      return report(record, 'fail', 'failed', 'CELL_OUT_OF_RANGE', { record: recordIndex, column: columnIndex, records: parsed.records.length, columns: header.length });
    }
    if (header[columnIndex] !== ownGet(locator, 'header')) {
      return report(record, 'fail', 'failed', 'HEADER_NAME_MISMATCH', { declared: ownGet(locator, 'header'), actual: header[columnIndex] });
    }
    const rowKey = ownGet(locator, 'row_key');
    if (rowKey !== undefined && rowKey !== null) {
      const keyColumn = ownGet(rowKey, 'column');
      const keyValue = ownGet(rowKey, 'value');
      if (!seen.has(keyColumn)) return report(record, 'fail', 'failed', 'ROW_KEY_COLUMN_NOT_IN_HEADER', { column: keyColumn });
      const keyIndex = seen.get(keyColumn);
      let rowKeyOccurrences = 0;
      for (let r = 0; r < parsed.records.length; r++) {
        if (parsed.records[r][keyIndex] === keyValue) rowKeyOccurrences++;
      }
      if (rowKeyOccurrences > 1) return report(record, 'fail', 'failed', 'ROW_KEY_AMBIGUOUS', { column: keyColumn, value: keyValue, occurrences: rowKeyOccurrences });
      if (rowKeyOccurrences === 0) return report(record, 'fail', 'failed', 'ROW_KEY_NOT_FOUND', { column: keyColumn, value: keyValue });
      if (parsed.records[recordIndex][keyIndex] !== keyValue) return report(record, 'fail', 'failed', 'ROW_KEY_VALUE_MISMATCH', { record: recordIndex, column: keyColumn });
    }
    extracted = parsed.records[recordIndex][columnIndex];
  } else {
    let doc;
    try {
      doc = JSON.parse(o.documentText);
    } catch (e) {
      return report(record, 'fail', 'failed', 'JSON_PARSE_REFUSED', { error: String(e && e.message ? e.message : e) });
    }
    if (ownGet(locator, 'scheme') !== 'json-pointer') return report(record, 'fail', 'failed', 'LOCATOR_SCHEME_MEDIA_TYPE_MISMATCH', {});
    const resolved = resolveJsonPointer(ownGet(locator, 'pointer'), doc);
    if (!resolved.ok) return report(record, 'fail', 'failed', 'POINTER_MISS', { pointer_reason: resolved.reason });
    if (typeof resolved.value !== 'string') {
      return report(record, 'fail', 'failed', 'POINTER_TARGET_NOT_STRING', { js_type: resolved.value === null ? 'null' : typeof resolved.value });
    }
    extracted = resolved.value;
  }

  // The extractor digest must be on the supplied published list; an unknown digest is failed.
  if (o.digestHexes === undefined) return report(record, 'fail', 'failed', 'DIGEST_LIST_UNAVAILABLE', {});
  if (!o.digestHexes.includes(ownGet(extractor, 'kernel_digest').slice('sha256:'.length))) {
    return report(record, 'fail', 'failed', 'EXTRACTOR_DIGEST_UNKNOWN', { digest: ownGet(extractor, 'kernel_digest') });
  }

  // Step 3: byte-for-byte equality with the recorded lexical.
  if (extracted !== lexical) return report(record, 'pass', 'failed', 'LEXICAL_MISMATCH', { extracted, recorded: lexical });

  // Step 4: declared normalization, then the binding to the policy value.
  const norm = normalize(lexical, normalization);
  if (!norm.ok) return report(record, 'fail', 'failed', norm.code, {});
  if (!policyPresent) return report(record, 'pass', 'external', 'SELF_CONSISTENT_NO_POLICY', {});
  if (!sameCanonicalValue(norm.value, policyValue)) return report(record, 'pass', 'failed', 'STEP4_DIGEST_MISMATCH', { from: 'document' });
  return report(record, 'pass', 'verified', 'ALL_FOUR_STEPS_PASSED', {});
}

const DIGEST_SPLIT = 'document sha256 and the published kernel digest list are supplied by the caller (page WebCrypto or worker); the kernel compares them and does not hash the document in-guest';

function refusalPayload(code) {
  const flags = ['INPUT_REFUSED'];
  return {
    output_payload: {
      pointer: null, type: null, profile: null,
      structural: 'fail', verifiable: 'failed', reason_code: code, detail: {},
      digest_split: DIGEST_SPLIT, warnings: flags.slice(),
    },
    compliance_flags: flags,
  };
}

/**
 * compute(pp): pure verifier.
 * pp.record                       span record (any value; a malformed record is reported failed)
 * pp.document_text                optional string: the document as text
 * pp.document_sha256_computed     64 lower-case hex; required when document_text is supplied
 * pp.target_policy_parameters     optional object: the policy_parameters the record's pointer binds into
 * pp.published_kernel_digests     optional array of 64 lower-case hex digests (no sha256: prefix)
 * Wrong types are refused with a named code, never coerced.
 */
export function compute(pp) {
  if (!isObj(pp)) return refusalPayload('REFUSED_INPUT_NOT_AN_OBJECT');
  const record = ownGet(pp, 'record');
  if (record === undefined) return refusalPayload('REFUSED_INPUT_RECORD_ABSENT');
  const documentText = ownGet(pp, 'document_text');
  if (documentText !== undefined && typeof documentText !== 'string') return refusalPayload('REFUSED_INPUT_DOCUMENT_TEXT_TYPE');
  const documentDigest = ownGet(pp, 'document_sha256_computed');
  if (documentDigest !== undefined && (typeof documentDigest !== 'string' || !HEX64_RE.test(documentDigest))) {
    return refusalPayload('REFUSED_INPUT_DOCUMENT_DIGEST');
  }
  if (documentText !== undefined && documentDigest === undefined) return refusalPayload('REFUSED_INPUT_DOCUMENT_DIGEST');
  const policy = ownGet(pp, 'target_policy_parameters');
  if (policy !== undefined && !isObj(policy)) return refusalPayload('REFUSED_INPUT_POLICY_TYPE');
  const digestHexes = ownGet(pp, 'published_kernel_digests');
  if (digestHexes !== undefined) {
    if (!Array.isArray(digestHexes)) return refusalPayload('REFUSED_INPUT_DIGEST_LIST_TYPE');
    for (let i = 0; i < digestHexes.length; i++) {
      if (typeof digestHexes[i] !== 'string' || !HEX64_RE.test(digestHexes[i])) return refusalPayload('REFUSED_INPUT_DIGEST_LIST_TYPE');
    }
  }
  const rep = verifyDocumentSpan(record, { documentText, documentDigest, policy, digestHexes });
  const compliance_flags = [];
  if (rep.verifiable === 'failed') compliance_flags.push('SPAN_FAILED');
  if (rep.verifiable === 'external') compliance_flags.push('SPAN_EXTERNAL_NOT_CHECKED_AGAINST_DOCUMENT');
  const warnings = compliance_flags.slice();
  rep.digest_split = DIGEST_SPLIT;
  rep.warnings = warnings;
  return { output_payload: rep, compliance_flags };
}

// Never-throw hash guard: mirrors the _hash.mjs canonicalizer limits (depth 512, 1e6
// values, finite safe numbers, no BigInt) so an unhashable input is refused with a null
// execution_hash and a named hash_refusal, never thrown out of buildArtifact ('Do not
// know how to serialize a BigInt'). Keep the walk in the kernel file, wired through
// buildArtifact exactly as below.
const HASH_MAX_DEPTH = 512;        // _hash.mjs MAX_DEPTH
const HASH_MAX_ELEMENTS = 1000000; // _hash.mjs MAX_ELEMENTS

function findHashRefusal(v, path, depth, budget) {
  if (depth > budget.maxDepth) return { reason: 'REFUSED_INPUT_HASH_LIMIT', detail: path + ': too_deep' };
  if (++budget.n > budget.maxElements) return { reason: 'REFUSED_INPUT_HASH_LIMIT', detail: path + ': too_many_values' };
  if (typeof v === 'number') {
    if (!Number.isFinite(v)) return { reason: 'REFUSED_INPUT_UNSAFE_NUMBER', detail: path + ': non_finite' };
    if (Number.isInteger(v) && !Number.isSafeInteger(v)) return { reason: 'REFUSED_INPUT_UNSAFE_NUMBER', detail: path + ': unsafe_integer' };
    return null;
  }
  if (typeof v === 'bigint') return { reason: 'REFUSED_INPUT_UNSAFE_NUMBER', detail: path + ': bigint' };
  if (Array.isArray(v)) {
    for (let i = 0; i < v.length; i++) {
      const r = findHashRefusal(v[i], path + '[' + i + ']', depth + 1, budget);
      if (r !== null) return r;
    }
    return null;
  }
  if (v !== null && typeof v === 'object') {
    const ks = Object.keys(v).sort();
    for (let i = 0; i < ks.length; i++) {
      const r = findHashRefusal(v[ks[i]], path + '.' + ks[i], depth + 1, budget);
      if (r !== null) return r;
    }
    return null;
  }
  return null;
}

export async function buildArtifact(pp, { now = null, parent_hashes = [], parent_tool_ids = [], chain_depth = 0 } = {}) {
  // Walk the caller input first so compute() never sees an unhashable value, then walk
  // the {policy_parameters, output_payload} pair that executionHash() will canonicalize.
  let unhashable = findHashRefusal(pp, 'policy_parameters', 2, { maxDepth: HASH_MAX_DEPTH, maxElements: HASH_MAX_ELEMENTS, n: 0 });
  const result = unhashable === null ? compute(pp) : null;
  const output_payload = result === null ? null : result.output_payload;
  const compliance_flags = result === null ? ['INPUT_UNHASHABLE_REFUSED'] : result.compliance_flags;
  if (unhashable === null) {
    unhashable = findHashRefusal({ policy_parameters: pp, output_payload }, 'artifact', 1, { maxDepth: HASH_MAX_DEPTH, maxElements: HASH_MAX_ELEMENTS, n: 0 });
  }
  const hash = unhashable === null ? await executionHash(pp, output_payload) : null;
  const artifact = {
    '@context': 'https://ainumbers.co/chaingraph/context/v0.3/context.jsonld',
    chaingraph_version: '0.4.0',
    mandate_type: meta.mandate_type,
    tool_id: TOOL_ID,
    tool_version: TOOL_VERSION,
    generated_at: now ?? null,
    execution_hash: hash,
    chain: { parent_hashes, parent_tool_ids, chain_depth },
    policy_parameters: pp,
    output_payload,
    compliance_flags,
    compute_mode: 'server',
    compute_proof_ready: 'deferred',
    audit_signature: { payloadType: 'application/vnd.openchain.graph+json;version=0.4', payload: '', signatures: [] },
  };
  if (unhashable !== null) artifact.hash_refusal = { reason: unhashable.reason, detail: unhashable.detail };
  return artifact;
}
