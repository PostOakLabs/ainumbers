// _yearparams.mjs - shared year-parameter lookup (YEARPARAM-REGISTRY-WU1).
//
// Pure functions, no imports, no I/O, so the text can be pasted into a kernel file
// (the guest strips every import line; only inlined text is carried, as with
// _daycount.bundle.mjs). The generator scripts/gen-yearparams.mjs emits this text plus
// the registry rows into _yearparams.bundle.mjs.
//
// A registry "family" is { family_id, rows: [ { key, valid_from, valid_through,
// source_citation, capture: { path, sha256 }, value } ] }.
//
// Fail closed (same shape as art-218): a key with no row is refused with
// error 'year_not_in_table', the available years and flag LOOKUP_YEAR_UNAVAILABLE.
// There is never a fallback to a neighbouring year.

export function yearparamsAvailableKeys(family) {
  const keys = [];
  for (const r of family.rows) keys.push(r.key);
  const numeric = keys.every((k) => /^-?[0-9]+$/.test(String(k)));
  return numeric ? keys.map(Number).sort((a, b) => a - b) : keys.slice().sort();
}

function refusal(family, key, reason) {
  return {
    ok: false,
    error: reason === 'date_outside_validity' ? 'date_outside_validity' : 'year_not_in_table',
    family_id: family.family_id,
    year: key === undefined ? null : key,
    available_years: yearparamsAvailableKeys(family),
    compliance_flags: ['LOOKUP_YEAR_UNAVAILABLE'],
  };
}

// lookupYear(family, key, opts?) -> { ok: true, row, value } | refusal
// opts.date (YYYY-MM-DD, optional): when given the row must also cover that date.
export function lookupYear(family, key, opts) {
  if (key === null || key === undefined || key === '') return refusal(family, null, 'year_not_in_table');
  const k = String(key);
  let row = null;
  for (const r of family.rows) { if (String(r.key) === k) { row = r; break; } }
  if (!row) return refusal(family, key, 'year_not_in_table');
  const date = opts && opts.date;
  if (date !== undefined && date !== null) {
    if (!(row.valid_from <= date && date <= row.valid_through)) return refusal(family, key, 'date_outside_validity');
  }
  return { ok: true, row, value: row.value };
}
