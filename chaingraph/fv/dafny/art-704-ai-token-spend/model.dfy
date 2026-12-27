// Monthly AI token spend estimator and cross-model comparator. A usage
// profile, a dated price table and a list of model names to compare are
// priced in integer USD micros: per-model monthly cost, cost per request, a
// four-component breakdown, and a cheapest-first ranking with ties broken by
// the model string. Prices are an input, never constants here. Scalar fields
// are tagged values: a missing field is distinct from null, and numbers
// carry their decimal text.

datatype Val = Missing | Null | Bool(b: bool) | Num(t: string) | Str(s: string)
             | Arr | Obj | Other(t: string)
datatype BlockKind = BlockMissing | BlockNull | BlockObj | BlockOther
datatype BlockIn = BlockIn(kind: BlockKind, input: Val, cached_input: Val,
                           cache_write_5m: Val, output: Val)
datatype BatchIn = BatchIn(kind: BlockKind, input: Val, output: Val,
                           long_context: BlockIn)
datatype EntryIn = EntryIn(isObj: bool, provider: Val, model: Val, tier: Val,
  effective_from: Val, effective_through: Val, input: Val, cached_input: Val,
  cache_write_5m: Val, cache_write_1h: Val, output: Val,
  long_context: BlockIn, batch: BatchIn, source_sha256: Val)
datatype UsageIn = UsageIn(isObj: bool, requests_per_month: Val,
  input_tokens_per_request: Val, cached_input_share_bp: Val,
  cache_write_tokens_per_request: Val, cache_write_ttl: Val,
  output_tokens_per_request: Val, batch_share_bp: Val,
  long_context_share_bp: Val)
datatype TableIn = TableIn(isObj: bool, snapshot_verified_on: Val,
  currency: Val, unit: Val, modelsIsArr: bool, models: seq<EntryIn>)
datatype PpIn = PpIn(as_of: Val, usage: UsageIn, price_table: TableIn,
                     compareIsArr: bool, compare: seq<Val>)
datatype OptStr = NoStr | SomeStr(s: string)
datatype OptInt = NoInt | SomeInt(z: int)
datatype ResultRec = ResultRec(provider: string, model: string, tier: string,
  monthly_micros: int, per_request_micros: int, comp_input: int,
  comp_cached_input: int, comp_cache_write: int, comp_output: int,
  price_entry_source_sha256: string)
datatype RefusalRec = RefusalRec(provider: OptStr, model: OptStr, code: string, text: string)
datatype DomainError = DomainError(code: string, text: string)
datatype Out = Out(as_of: OptStr, snapshot_verified_on: OptStr,
  snapshot_age_days: OptInt, results: seq<ResultRec>, ranking: seq<string>,
  cheapest: OptStr, refusals: seq<RefusalRec>, refusal_reason: OptStr,
  domain_errors: seq<DomainError>, scope_note: string,
  compliance_flags: seq<string>)
datatype ValErr = NoValErr | ValErr(code: string, text: string)
datatype SlicePrice = SliceOk(price: int) | SliceBad(code: string, text: string)
datatype CompCost = CompOk(monthly: int, per_request: int) | CompBad(code: string, text: string)
datatype Outcome = OkRes(result: ResultRec) | BadRef(refusal: RefusalRec)
datatype Parsed = PBad | PVal(mantissa: int, scale: int)
datatype Scan = Scan(val: int, rest: string, count: nat)

function {:opaque} StrOrEmpty(v: Val): string
{ if v.Str? then v.s else "" }
function {:opaque} IsNonEmptyStr(v: Val): bool
{ v.Str? && v.s != "" }

// Exact decimal parsing of number text. A parsed value is
// mantissa * 10^scale; non-finite spellings and malformed text are PBad.
function {:opaque} Pow10Int(n: nat): int
  ensures Pow10Int(n) > 0
  decreases n
{ if n == 0 then 1 else 10 * Pow10Int(n - 1) }
function {:opaque} IsDigit(c: char): bool { '0' <= c && c <= '9' }
function {:opaque} DigitVal(c: char): int { (c as int) - ('0' as int) }
function {:opaque} ScanDigits(s: string): Scan
  decreases |s|
{
  if |s| > 0 && IsDigit(s[0]) then
    var rest := ScanDigits(s[1..]);
    Scan(DigitVal(s[0]) * Pow10Int(rest.count) + rest.val, rest.rest, rest.count + 1)
  else Scan(0, s, 0)
}
function {:opaque} ParseUnsigned(s: string): Parsed
{
  var intPart := ScanDigits(s);
  var afterInt := intPart.rest;
  var fracPart := if |afterInt| > 0 && afterInt[0] == '.' then ScanDigits(afterInt[1..]) else Scan(0, afterInt, 0);
  var afterFrac := fracPart.rest;
  var hasExp := |afterFrac| > 0 && (afterFrac[0] == 'e' || afterFrac[0] == 'E');
  var expNeg := hasExp && |afterFrac| > 1 && afterFrac[1] == '-';
  var expText := if !hasExp then ""
                 else if |afterFrac| > 1 && (afterFrac[1] == '-' || afterFrac[1] == '+') then afterFrac[2..]
                 else afterFrac[1..];
  var expPart := ScanDigits(expText);
  var mantissa := intPart.val * Pow10Int(fracPart.count) + fracPart.val;
  var expVal := if expPart.val > 1000 then 1001 else expPart.val;
  var scale := (if expNeg then -expVal else expVal) - (fracPart.count as int);
  if intPart.count + fracPart.count == 0 then PBad
  else if !hasExp && afterFrac != "" then PBad
  else if hasExp && (expPart.count == 0 || expPart.rest != "") then PBad
  else PVal(mantissa, scale)
}
function {:opaque} ParseNum(t: string): Parsed
{
  if t == "NaN" || t == "Infinity" || t == "-Infinity" || t == "" then PBad
  else if t[0] == '-' then
    var p := ParseUnsigned(t[1..]);
    if p.PVal? then PVal(-p.mantissa, p.scale) else PBad
  else if t[0] == '+' then ParseUnsigned(t[1..])
  else ParseUnsigned(t)
}
function {:opaque} ParsedOf(v: Val): Parsed
{ if v.Num? then ParseNum(v.t) else PBad }
// A non-negative integer count within the given bound, exactly.
function {:opaque} IsCountVal(v: Val, max: int): bool
{
  var p := ParsedOf(v);
  if !p.PVal? || p.mantissa < 0 then false
  else if p.mantissa == 0 then true
  else if p.scale >= 0 then p.scale <= 18 && p.mantissa * Pow10Int(p.scale as nat) <= max
  else p.mantissa % Pow10Int((-p.scale) as nat) == 0 &&
       p.mantissa / Pow10Int((-p.scale) as nat) <= max
}
function {:opaque} IntVal(v: Val): int
{
  var p := ParsedOf(v);
  if !p.PVal? then 0
  else if p.scale >= 0 then (if p.scale <= 18 then p.mantissa * Pow10Int(p.scale as nat) else 0)
  else p.mantissa / Pow10Int((-p.scale) as nat)
}
function {:opaque} IsPriceField(v: Val): bool
{ v == Null || IsCountVal(v, 1000000000) }

// Calendar dates as YYYY-MM-DD strings, compared as text; the age is a
// pure-integer civil-days difference. No clock is read.
function {:opaque} Leap(y: int): bool { (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }
function {:opaque} DaysInMonth(y: int, m: int): int
{
  if m == 2 then (if Leap(y) then 29 else 28)
  else if m == 4 || m == 6 || m == 9 || m == 11 then 30
  else 31
}
function {:opaque} DateParts(s: string): (int, int, int)
{
  if |s| == 10 then
    (DigitVal(s[0]) * 1000 + DigitVal(s[1]) * 100 + DigitVal(s[2]) * 10 + DigitVal(s[3]),
     DigitVal(s[5]) * 10 + DigitVal(s[6]),
     DigitVal(s[8]) * 10 + DigitVal(s[9]))
  else (0, 0, 0)
}
function {:opaque} IsIsoDateStr(s: string): bool
{
  if |s| != 10 || s[4] != '-' || s[7] != '-' ||
     !IsDigit(s[0]) || !IsDigit(s[1]) || !IsDigit(s[2]) || !IsDigit(s[3]) ||
     !IsDigit(s[5]) || !IsDigit(s[6]) || !IsDigit(s[8]) || !IsDigit(s[9])
  then false
  else
    var p := DateParts(s);
    1 <= p.1 && p.1 <= 12 && 1 <= p.2 && p.2 <= DaysInMonth(p.0, p.1)
}
function {:opaque} IsIsoDateVal(v: Val): bool
{ v.Str? && IsIsoDateStr(v.s) }
function {:opaque} DaysFromIso(s: string): int
{
  var p := DateParts(s);
  var y := p.0 - (if p.1 <= 2 then 1 else 0);
  var era := y / 400;
  var yoe := y - era * 400;
  var doy := (153 * (p.1 + (if p.1 > 2 then -3 else 9)) + 2) / 5 + p.2 - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}

// Text order by UTF-16 code units, as in the tool's string comparison.
function {:opaque} Utf16Units(s: string): seq<int>
  decreases |s|
{
  if |s| == 0 then []
  else
    var c := s[0] as int;
    (if c > 65535 then [55296 + (c - 65536) / 1024, 56320 + (c - 65536) % 1024] else [c])
    + Utf16Units(s[1..])
}
function {:opaque} UnitsLe(a: seq<int>, b: seq<int>): bool
  decreases |a| + |b|
{
  if |a| == 0 then true
  else if |b| == 0 then false
  else if a[0] != b[0] then a[0] < b[0]
  else UnitsLe(a[1..], b[1..])
}
function {:opaque} StrLe(a: string, b: string): bool
{ UnitsLe(Utf16Units(a), Utf16Units(b)) }
function {:opaque} StrLt(a: string, b: string): bool
{ a != b && StrLe(a, b) }

function {:opaque} NatToStr(n: nat): string
  decreases n
{
  if n < 10 then [((n + 48) as char)]
  else NatToStr(n / 10) + [(((n % 10) + 48) as char)]
}
function {:opaque} IntToStr(n: int): string
{ if n < 0 then "-" + NatToStr((-n) as nat) else NatToStr(n as nat) }
function {:opaque} JoinComma(xs: seq<string>): string
  decreases |xs|
{
  if |xs| == 0 then ""
  else if |xs| == 1 then xs[0]
  else xs[0] + ", " + JoinComma(xs[1..])
}
function {:opaque} ScopeNote(): string
{ "No taxes or regional uplift; no image, audio or video tokens; no tool-use surcharges; no tiered volume discounts; and no subscription or committed-spend deals. Prices come from the dated price_table input — the default snapshot is a capture of the official provider price pages verified on its own snapshot_verified_on date, never a live quote." }

// Overflow-safe integer cost of a token count at a price in micros per
// million tokens.
function {:opaque} CostOf(tokens: int, price: int): int
{ (tokens / 1000000) * price + ((tokens % 1000000) * price) / 1000000 }

// One component's token split into plain, batch-only, long-only and both
// slices. The plain slice is the token count less the batch slice less the
// long-context slice; the both slice is the smaller of those two slices, so
// when both shares are positive the four slices together cover fewer tokens
// than the component has, exactly as the tool prices it.
function {:opaque} SliceTokens(tokens: int, batchBp: int, longBp: int, slice: string): int
{
  var batch := (tokens * batchBp) / 10000;
  var long := (tokens * longBp) / 10000;
  var both := if batch < long then batch else long;
  if slice == "plain" then tokens - batch - long
  else if slice == "batchOnly" then batch - both
  else if slice == "longOnly" then long - both
  else both
}

// A price entry, structurally: provider, model and tier are non-empty
// strings, effective bounds are null or dates, listed prices are null or
// integers within the bound, and a source hash string is present. The
// long-context block lists no one-hour cache-write price and the batch
// blocks list only input and output prices; those absences are not checked
// here and surface later as component refusals when a slice needs them.
function {:opaque} IsPriceEntry(e: EntryIn): bool
{
  if !e.isObj then false
  else if !IsNonEmptyStr(e.provider) then false
  else if !IsNonEmptyStr(e.model) then false
  else if !IsNonEmptyStr(e.tier) then false
  else if !(e.effective_from == Null || IsIsoDateVal(e.effective_from)) then false
  else if !(e.effective_through == Null || IsIsoDateVal(e.effective_through)) then false
  else if !IsPriceField(e.input) then false
  else if !IsPriceField(e.cached_input) then false
  else if !IsPriceField(e.cache_write_5m) then false
  else if !IsPriceField(e.cache_write_1h) then false
  else if !IsPriceField(e.output) then false
  else if !(e.long_context.kind == BlockNull || e.long_context.kind == BlockMissing ||
            (e.long_context.kind == BlockObj &&
             IsPriceField(e.long_context.input) &&
             IsPriceField(e.long_context.cached_input) &&
             IsPriceField(e.long_context.cache_write_5m) &&
             IsPriceField(e.long_context.output))) then false
  else if !(e.batch.kind == BlockNull || e.batch.kind == BlockMissing ||
            (e.batch.kind == BlockObj &&
             IsPriceField(e.batch.input) &&
             IsPriceField(e.batch.output) &&
             (e.batch.long_context.kind == BlockNull ||
              e.batch.long_context.kind == BlockMissing ||
              (e.batch.long_context.kind == BlockObj &&
               IsPriceField(e.batch.long_context.input) &&
               IsPriceField(e.batch.long_context.output))))) then false
  else e.source_sha256.Str?
}

// The price field a slice of a component resolves to, or Missing when the
// matching block does not list that component. A slice whose block is
// absent is reported by PriceForSlice before this is consulted for it.
function {:opaque} SlicePriceField(entry: EntryIn, slice: string,
                                   component: string, ttlKey: string): Val
{
  if slice == "plain" then
    if component == "input" then entry.input
    else if component == "cached_input" then entry.cached_input
    else if component == "cache_write" then
      (if ttlKey == "cache_write_1h" then entry.cache_write_1h else entry.cache_write_5m)
    else entry.output
  else if slice == "batchOnly" then
    if component == "input" then entry.batch.input
    else if component == "output" then entry.batch.output
    else Missing
  else if slice == "longOnly" then
    if component == "input" then entry.long_context.input
    else if component == "cached_input" then entry.long_context.cached_input
    else if component == "cache_write" then
      (if ttlKey == "cache_write_1h" then Missing else entry.long_context.cache_write_5m)
    else entry.long_context.output
  else
    if component == "input" then entry.batch.long_context.input
    else if component == "output" then entry.batch.long_context.output
    else Missing
}
function {:opaque} SliceBlockPresent(entry: EntryIn, slice: string): bool
{
  if slice == "plain" then true
  else if slice == "batchOnly" then entry.batch.kind == BlockObj
  else if slice == "longOnly" then entry.long_context.kind == BlockObj
  else entry.batch.kind == BlockObj && entry.batch.long_context.kind == BlockObj
}
// Resolve the price for one slice of one component from the matching block.
function {:opaque} PriceForSlice(entry: EntryIn, slice: string, component: string,
                                 ttlKey: string, model: string): SlicePrice
{
  if slice == "both" && !SliceBlockPresent(entry, slice) then
    SliceBad("NO_PRICE_FOR_COMBINATION",
      model + " lists no combined batch and long-context block to price a " +
      component + " slice that is both batch and long-context")
  else if !SliceBlockPresent(entry, slice) then
    SliceBad("NO_PRICE_FOR_COMPONENT",
      model + " lists no " + (if slice == "batchOnly" then "batch" else "long-context") +
      " price for the requested component " + component)
  else
    var price := SlicePriceField(entry, slice, component, ttlKey);
    if price == Null || price == Missing then
      SliceBad("NO_PRICE_FOR_COMPONENT",
        model + " lists no price for the requested component " + component +
        " (" + slice + " slice)")
    else SliceOk(IntVal(price))
}

// Body: the computation as the tool performs it.

function {:opaque} AllEntriesBody(models: seq<EntryIn>): bool
  decreases |models|
{ if |models| == 0 then true else IsPriceEntry(models[0]) && AllEntriesBody(models[1..]) }
function {:opaque} CompareOkBody(compare: seq<Val>): bool
  decreases |compare|
{
  if |compare| == 0 then true
  else (IsNonEmptyStr(compare[0]) || compare[0] == Other("hole")) && CompareOkBody(compare[1..])
}
function {:opaque} ValidateBody(pp: PpIn): ValErr
{
  var usage := pp.usage;
  var table := pp.price_table;
  if !IsIsoDateVal(pp.as_of) then
    ValErr("REFUSED_BAD_AS_OF", "as_of must be a real calendar date as a YYYY-MM-DD string; the node never reads a clock")
  else if !usage.isObj then
    ValErr("REFUSED_BAD_USAGE", "usage must be an object with the monthly usage profile fields")
  else if !IsCountVal(usage.requests_per_month, 1000000000000) then
    ValErr("REFUSED_BAD_USAGE", "usage.requests_per_month must be a non-negative integer")
  else if !IsCountVal(usage.input_tokens_per_request, 1000000000000) then
    ValErr("REFUSED_BAD_USAGE", "usage.input_tokens_per_request must be a non-negative integer token count")
  else if !IsCountVal(usage.cache_write_tokens_per_request, 1000000000000) then
    ValErr("REFUSED_BAD_USAGE", "usage.cache_write_tokens_per_request must be a non-negative integer token count")
  else if !IsCountVal(usage.output_tokens_per_request, 1000000000000) then
    ValErr("REFUSED_BAD_USAGE", "usage.output_tokens_per_request must be a non-negative integer token count")
  else if !IsCountVal(usage.cached_input_share_bp, 10000) then
    ValErr("REFUSED_BAD_SHARE", "usage.cached_input_share_bp must be an integer basis-point share between 0 and 10000")
  else if !IsCountVal(usage.batch_share_bp, 10000) then
    ValErr("REFUSED_BAD_SHARE", "usage.batch_share_bp must be an integer basis-point share between 0 and 10000")
  else if !IsCountVal(usage.long_context_share_bp, 10000) then
    ValErr("REFUSED_BAD_SHARE", "usage.long_context_share_bp must be an integer basis-point share between 0 and 10000")
  else if IntVal(usage.batch_share_bp) + IntVal(usage.long_context_share_bp) > 10000 then
    ValErr("REFUSED_SHARES_OVER_10000", "usage.batch_share_bp plus usage.long_context_share_bp must not exceed 10000")
  else if usage.cache_write_ttl != Str("5m") && usage.cache_write_ttl != Str("1h") then
    ValErr("REFUSED_BAD_TTL", "usage.cache_write_ttl must be '5m' or '1h'")
  else if IntVal(usage.input_tokens_per_request) * IntVal(usage.requests_per_month) > 1000000000000 ||
          IntVal(usage.cache_write_tokens_per_request) * IntVal(usage.requests_per_month) > 1000000000000 ||
          IntVal(usage.output_tokens_per_request) * IntVal(usage.requests_per_month) > 1000000000000 then
    ValErr("REFUSED_OVERFLOW_CAP", "monthly tokens for a component would exceed the 1e12 per-component cap")
  else if !table.isObj then
    ValErr("REFUSED_BAD_PRICE_TABLE", "price_table must be an object with snapshot_verified_on, currency, unit and models")
  else if !IsIsoDateVal(table.snapshot_verified_on) then
    ValErr("REFUSED_BAD_PRICE_TABLE", "price_table.snapshot_verified_on must be a real calendar date as a YYYY-MM-DD string")
  else if table.currency != Str("USD") || table.unit != Str("usd_micros_per_million_tokens") then
    ValErr("REFUSED_BAD_PRICE_TABLE", "price_table.currency must be 'USD' and price_table.unit must be 'usd_micros_per_million_tokens'")
  else if !table.modelsIsArr || |table.models| == 0 then
    ValErr("REFUSED_BAD_PRICE_TABLE", "price_table.models must be a non-empty array of price entries")
  else if !AllEntriesBody(table.models) then
    ValErr("REFUSED_BAD_PRICE_ENTRY", "every price_table.models entry must carry provider, model, tier, null-or-date effective bounds, null-or-integer prices within the 1e9 bound, and a source_sha256 string")
  else if !pp.compareIsArr || |pp.compare| == 0 || !CompareOkBody(pp.compare) then
    ValErr("REFUSED_BAD_COMPARE", "compare must be a non-empty array of model strings to price and rank")
  else NoValErr
}

function {:opaque} SliceLoopBody(entry: EntryIn, component: string,
    slices: seq<(string, int)>, requests: int, ttlKey: string, model: string,
    accMonthly: int, accPer: int): CompCost
  decreases |slices|
{
  if |slices| == 0 then CompOk(accMonthly, accPer)
  else if slices[0].1 == 0 then
    SliceLoopBody(entry, component, slices[1..], requests, ttlKey, model, accMonthly, accPer)
  else
    var resolved := PriceForSlice(entry, slices[0].0, component, ttlKey, model);
    if resolved.SliceBad? then CompBad(resolved.code, resolved.text)
    else SliceLoopBody(entry, component, slices[1..], requests, ttlKey, model,
           accMonthly + CostOf(slices[0].1 * requests, resolved.price),
           accPer + CostOf(slices[0].1, resolved.price))
}
function {:opaque} ComponentCostBody(entry: EntryIn, component: string, tokens: int,
    usage: UsageIn, ttlKey: string, model: string): CompCost
{
  if tokens == 0 then CompOk(0, 0)
  else
    var batchBp := IntVal(usage.batch_share_bp);
    var longBp := IntVal(usage.long_context_share_bp);
    SliceLoopBody(entry, component,
      [("plain", SliceTokens(tokens, batchBp, longBp, "plain")),
       ("batchOnly", SliceTokens(tokens, batchBp, longBp, "batchOnly")),
       ("longOnly", SliceTokens(tokens, batchBp, longBp, "longOnly")),
       ("both", SliceTokens(tokens, batchBp, longBp, "both"))],
      IntVal(usage.requests_per_month), ttlKey, model, 0, 0)
}
function {:opaque} PriceModelBody(entry: EntryIn, usage: UsageIn): Outcome
{
  var model := StrOrEmpty(entry.model);
  var provider := StrOrEmpty(entry.provider);
  var ttlKey := if usage.cache_write_ttl == Str("1h") then "cache_write_1h" else "cache_write_5m";
  var inputTotal := IntVal(usage.input_tokens_per_request);
  var uncached := (inputTotal * (10000 - IntVal(usage.cached_input_share_bp))) / 10000;
  var cInput := ComponentCostBody(entry, "input", uncached, usage, ttlKey, model);
  var cCached := ComponentCostBody(entry, "cached_input", inputTotal - uncached, usage, ttlKey, model);
  var cWrite := ComponentCostBody(entry, "cache_write",
                  IntVal(usage.cache_write_tokens_per_request), usage, ttlKey, model);
  var cOutput := ComponentCostBody(entry, "output",
                   IntVal(usage.output_tokens_per_request), usage, ttlKey, model);
  if cInput.CompBad? then BadRef(RefusalRec(SomeStr(provider), SomeStr(model), cInput.code, cInput.text))
  else if cCached.CompBad? then BadRef(RefusalRec(SomeStr(provider), SomeStr(model), cCached.code, cCached.text))
  else if cWrite.CompBad? then BadRef(RefusalRec(SomeStr(provider), SomeStr(model), cWrite.code, cWrite.text))
  else if cOutput.CompBad? then BadRef(RefusalRec(SomeStr(provider), SomeStr(model), cOutput.code, cOutput.text))
  else OkRes(ResultRec(provider, model, StrOrEmpty(entry.tier),
    cInput.monthly + cCached.monthly + cWrite.monthly + cOutput.monthly,
    cInput.per_request + cCached.per_request + cWrite.per_request + cOutput.per_request,
    cInput.monthly, cCached.monthly, cWrite.monthly, cOutput.monthly,
    StrOrEmpty(entry.source_sha256)))
}
function {:opaque} EntriesForBody(models: seq<EntryIn>, name: string): seq<EntryIn>
  decreases |models|
{
  if |models| == 0 then []
  else (if models[0].model == Str(name) then [models[0]] else []) +
       EntriesForBody(models[1..], name)
}
function {:opaque} ApplicableBody(entries: seq<EntryIn>, asOf: string): seq<EntryIn>
  decreases |entries|
{
  if |entries| == 0 then []
  else (if (entries[0].effective_from == Null ||
            StrLe(StrOrEmpty(entries[0].effective_from), asOf)) &&
           (entries[0].effective_through == Null ||
            StrLe(asOf, StrOrEmpty(entries[0].effective_through)))
        then [entries[0]] else []) + ApplicableBody(entries[1..], asOf)
}
function {:opaque} TiersBody(entries: seq<EntryIn>): seq<string>
  decreases |entries|
{
  if |entries| == 0 then []
  else [StrOrEmpty(entries[0].tier)] + TiersBody(entries[1..])
}
function {:opaque} OutcomeForNameBody(pp: PpIn, nameVal: Val): Outcome
{
  var asOf := StrOrEmpty(pp.as_of);
  var name := StrOrEmpty(nameVal);
  var nameText := if nameVal.Str? then nameVal.s else "undefined";
  var entries := EntriesForBody(pp.price_table.models, name);
  var applicable := ApplicableBody(entries, asOf);
  if |applicable| == 0 then
    BadRef(RefusalRec(
      if |entries| > 0 then SomeStr(StrOrEmpty(entries[0].provider)) else NoStr,
      if nameVal.Str? then SomeStr(name) else NoStr,
      if |entries| > 0 then "NO_PRICE_FOR_DATE" else "REFUSED_UNKNOWN_MODEL",
      if |entries| > 0 then nameText + " has no price entry applicable at as_of " + asOf
      else nameText + " is not in the price table"))
  else if |applicable| > 1 then
    BadRef(RefusalRec(SomeStr(StrOrEmpty(applicable[0].provider)),
      if nameVal.Str? then SomeStr(name) else NoStr, "AMBIGUOUS_PRICE",
      nameText + " has " + IntToStr(|applicable|) +
      " price entries applicable at as_of " + asOf + " (tiers " +
      JoinComma(TiersBody(applicable)) + "); refine the table, never a silent pick"))
  else PriceModelBody(applicable[0], pp.usage)
}
function {:opaque} CollectBody(pp: PpIn, compare: seq<Val>): (seq<ResultRec>, seq<RefusalRec>)
  decreases |compare|
{
  if |compare| == 0 then ([], [])
  else
    var rest := CollectBody(pp, compare[1..]);
    var outcome := OutcomeForNameBody(pp, compare[0]);
    if outcome.OkRes? then ([outcome.result] + rest.0, rest.1)
    else (rest.0, [outcome.refusal] + rest.1)
}
function {:opaque} LessResultBody(a: ResultRec, b: ResultRec): bool
{
  a.monthly_micros < b.monthly_micros ||
  (a.monthly_micros == b.monthly_micros && StrLt(a.model, b.model))
}
function {:opaque} InsertResultBody(r: ResultRec, xs: seq<ResultRec>): seq<ResultRec>
  decreases |xs|
{
  if |xs| == 0 then [r]
  else if LessResultBody(r, xs[0]) then [r] + xs
  else [xs[0]] + InsertResultBody(r, xs[1..])
}
function {:opaque} SortResultsBody(xs: seq<ResultRec>): seq<ResultRec>
  decreases |xs|
{
  if |xs| == 0 then []
  else InsertResultBody(xs[0], SortResultsBody(xs[1..]))
}
function {:opaque} MapModelBody(xs: seq<ResultRec>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then [] else [xs[0].model] + MapModelBody(xs[1..])
}
function {:opaque} OutBody(pp: PpIn): Out
{
  var bad := ValidateBody(pp);
  if bad.ValErr? then
    Out(NoStr, NoStr, NoInt, [], [], NoStr, [], SomeStr(bad.code),
        [DomainError(bad.code, bad.text)], ScopeNote(), ["ART704_INPUT_REFUSED"])
  else
    var asOf := StrOrEmpty(pp.as_of);
    var snapshot := StrOrEmpty(pp.price_table.snapshot_verified_on);
    var collected := CollectBody(pp, pp.compare);
    var ranking := MapModelBody(SortResultsBody(collected.0));
    var age := DaysFromIso(asOf) - DaysFromIso(snapshot);
    Out(SomeStr(asOf), SomeStr(snapshot), SomeInt(age), collected.0, ranking,
        if |ranking| > 0 then SomeStr(ranking[0]) else NoStr, collected.1,
        NoStr, [], ScopeNote(),
        (if age > 30 then ["ART704_STALE_SNAPSHOT"] else []) +
        (if |collected.1| > 0 then ["ART704_MODEL_REFUSED"] else []))
}

// Specification: the same result stated separately.

function {:opaque} AllEntriesSpec(models: seq<EntryIn>): bool
  decreases |models|
{ if |models| == 0 then true else IsPriceEntry(models[0]) && AllEntriesSpec(models[1..]) }
function {:opaque} CompareOkSpec(compare: seq<Val>): bool
  decreases |compare|
{
  if |compare| == 0 then true
  else (IsNonEmptyStr(compare[0]) || compare[0] == Other("hole")) && CompareOkSpec(compare[1..])
}
function {:opaque} ValidateSpec(pp: PpIn): ValErr
{
  var usage := pp.usage;
  var table := pp.price_table;
  if !IsIsoDateVal(pp.as_of) then
    ValErr("REFUSED_BAD_AS_OF", "as_of must be a real calendar date as a YYYY-MM-DD string; the node never reads a clock")
  else if !usage.isObj then
    ValErr("REFUSED_BAD_USAGE", "usage must be an object with the monthly usage profile fields")
  else if !IsCountVal(usage.requests_per_month, 1000000000000) then
    ValErr("REFUSED_BAD_USAGE", "usage.requests_per_month must be a non-negative integer")
  else if !IsCountVal(usage.input_tokens_per_request, 1000000000000) then
    ValErr("REFUSED_BAD_USAGE", "usage.input_tokens_per_request must be a non-negative integer token count")
  else if !IsCountVal(usage.cache_write_tokens_per_request, 1000000000000) then
    ValErr("REFUSED_BAD_USAGE", "usage.cache_write_tokens_per_request must be a non-negative integer token count")
  else if !IsCountVal(usage.output_tokens_per_request, 1000000000000) then
    ValErr("REFUSED_BAD_USAGE", "usage.output_tokens_per_request must be a non-negative integer token count")
  else if !IsCountVal(usage.cached_input_share_bp, 10000) then
    ValErr("REFUSED_BAD_SHARE", "usage.cached_input_share_bp must be an integer basis-point share between 0 and 10000")
  else if !IsCountVal(usage.batch_share_bp, 10000) then
    ValErr("REFUSED_BAD_SHARE", "usage.batch_share_bp must be an integer basis-point share between 0 and 10000")
  else if !IsCountVal(usage.long_context_share_bp, 10000) then
    ValErr("REFUSED_BAD_SHARE", "usage.long_context_share_bp must be an integer basis-point share between 0 and 10000")
  else if IntVal(usage.batch_share_bp) + IntVal(usage.long_context_share_bp) > 10000 then
    ValErr("REFUSED_SHARES_OVER_10000", "usage.batch_share_bp plus usage.long_context_share_bp must not exceed 10000")
  else if usage.cache_write_ttl != Str("5m") && usage.cache_write_ttl != Str("1h") then
    ValErr("REFUSED_BAD_TTL", "usage.cache_write_ttl must be '5m' or '1h'")
  else if IntVal(usage.input_tokens_per_request) * IntVal(usage.requests_per_month) > 1000000000000 ||
          IntVal(usage.cache_write_tokens_per_request) * IntVal(usage.requests_per_month) > 1000000000000 ||
          IntVal(usage.output_tokens_per_request) * IntVal(usage.requests_per_month) > 1000000000000 then
    ValErr("REFUSED_OVERFLOW_CAP", "monthly tokens for a component would exceed the 1e12 per-component cap")
  else if !table.isObj then
    ValErr("REFUSED_BAD_PRICE_TABLE", "price_table must be an object with snapshot_verified_on, currency, unit and models")
  else if !IsIsoDateVal(table.snapshot_verified_on) then
    ValErr("REFUSED_BAD_PRICE_TABLE", "price_table.snapshot_verified_on must be a real calendar date as a YYYY-MM-DD string")
  else if table.currency != Str("USD") || table.unit != Str("usd_micros_per_million_tokens") then
    ValErr("REFUSED_BAD_PRICE_TABLE", "price_table.currency must be 'USD' and price_table.unit must be 'usd_micros_per_million_tokens'")
  else if !table.modelsIsArr || |table.models| == 0 then
    ValErr("REFUSED_BAD_PRICE_TABLE", "price_table.models must be a non-empty array of price entries")
  else if !AllEntriesSpec(table.models) then
    ValErr("REFUSED_BAD_PRICE_ENTRY", "every price_table.models entry must carry provider, model, tier, null-or-date effective bounds, null-or-integer prices within the 1e9 bound, and a source_sha256 string")
  else if !pp.compareIsArr || |pp.compare| == 0 || !CompareOkSpec(pp.compare) then
    ValErr("REFUSED_BAD_COMPARE", "compare must be a non-empty array of model strings to price and rank")
  else NoValErr
}

function {:opaque} SliceLoopSpec(entry: EntryIn, component: string,
    slices: seq<(string, int)>, requests: int, ttlKey: string, model: string,
    accMonthly: int, accPer: int): CompCost
  decreases |slices|
{
  if |slices| == 0 then CompOk(accMonthly, accPer)
  else if slices[0].1 == 0 then
    SliceLoopSpec(entry, component, slices[1..], requests, ttlKey, model, accMonthly, accPer)
  else
    var resolved := PriceForSlice(entry, slices[0].0, component, ttlKey, model);
    if resolved.SliceBad? then CompBad(resolved.code, resolved.text)
    else SliceLoopSpec(entry, component, slices[1..], requests, ttlKey, model,
           accMonthly + CostOf(slices[0].1 * requests, resolved.price),
           accPer + CostOf(slices[0].1, resolved.price))
}
function {:opaque} ComponentCostSpec(entry: EntryIn, component: string, tokens: int,
    usage: UsageIn, ttlKey: string, model: string): CompCost
{
  if tokens == 0 then CompOk(0, 0)
  else
    var batchBp := IntVal(usage.batch_share_bp);
    var longBp := IntVal(usage.long_context_share_bp);
    SliceLoopSpec(entry, component,
      [("plain", SliceTokens(tokens, batchBp, longBp, "plain")),
       ("batchOnly", SliceTokens(tokens, batchBp, longBp, "batchOnly")),
       ("longOnly", SliceTokens(tokens, batchBp, longBp, "longOnly")),
       ("both", SliceTokens(tokens, batchBp, longBp, "both"))],
      IntVal(usage.requests_per_month), ttlKey, model, 0, 0)
}
function {:opaque} PriceModelSpec(entry: EntryIn, usage: UsageIn): Outcome
{
  var model := StrOrEmpty(entry.model);
  var provider := StrOrEmpty(entry.provider);
  var ttlKey := if usage.cache_write_ttl == Str("1h") then "cache_write_1h" else "cache_write_5m";
  var inputTotal := IntVal(usage.input_tokens_per_request);
  var uncached := (inputTotal * (10000 - IntVal(usage.cached_input_share_bp))) / 10000;
  var cInput := ComponentCostSpec(entry, "input", uncached, usage, ttlKey, model);
  var cCached := ComponentCostSpec(entry, "cached_input", inputTotal - uncached, usage, ttlKey, model);
  var cWrite := ComponentCostSpec(entry, "cache_write",
                  IntVal(usage.cache_write_tokens_per_request), usage, ttlKey, model);
  var cOutput := ComponentCostSpec(entry, "output",
                   IntVal(usage.output_tokens_per_request), usage, ttlKey, model);
  if cInput.CompBad? then BadRef(RefusalRec(SomeStr(provider), SomeStr(model), cInput.code, cInput.text))
  else if cCached.CompBad? then BadRef(RefusalRec(SomeStr(provider), SomeStr(model), cCached.code, cCached.text))
  else if cWrite.CompBad? then BadRef(RefusalRec(SomeStr(provider), SomeStr(model), cWrite.code, cWrite.text))
  else if cOutput.CompBad? then BadRef(RefusalRec(SomeStr(provider), SomeStr(model), cOutput.code, cOutput.text))
  else OkRes(ResultRec(provider, model, StrOrEmpty(entry.tier),
    cOutput.monthly + cWrite.monthly + cCached.monthly + cInput.monthly,
    cOutput.per_request + cWrite.per_request + cCached.per_request + cInput.per_request,
    cInput.monthly, cCached.monthly, cWrite.monthly, cOutput.monthly,
    StrOrEmpty(entry.source_sha256)))
}
function {:opaque} EntriesForSpec(models: seq<EntryIn>, name: string): seq<EntryIn>
  decreases |models|
{
  if |models| == 0 then []
  else (if models[0].model == Str(name) then [models[0]] else []) +
       EntriesForSpec(models[1..], name)
}
function {:opaque} ApplicableSpec(entries: seq<EntryIn>, asOf: string): seq<EntryIn>
  decreases |entries|
{
  if |entries| == 0 then []
  else (if (entries[0].effective_from == Null ||
            StrLe(StrOrEmpty(entries[0].effective_from), asOf)) &&
           (entries[0].effective_through == Null ||
            StrLe(asOf, StrOrEmpty(entries[0].effective_through)))
        then [entries[0]] else []) + ApplicableSpec(entries[1..], asOf)
}
function {:opaque} TiersSpec(entries: seq<EntryIn>): seq<string>
  decreases |entries|
{
  if |entries| == 0 then []
  else [StrOrEmpty(entries[0].tier)] + TiersSpec(entries[1..])
}
function {:opaque} OutcomeForNameSpec(pp: PpIn, nameVal: Val): Outcome
{
  var asOf := StrOrEmpty(pp.as_of);
  var name := StrOrEmpty(nameVal);
  var nameText := if nameVal.Str? then nameVal.s else "undefined";
  var entries := EntriesForSpec(pp.price_table.models, name);
  var applicable := ApplicableSpec(entries, asOf);
  if |applicable| == 0 then
    BadRef(RefusalRec(
      if |entries| > 0 then SomeStr(StrOrEmpty(entries[0].provider)) else NoStr,
      if nameVal.Str? then SomeStr(name) else NoStr,
      if |entries| > 0 then "NO_PRICE_FOR_DATE" else "REFUSED_UNKNOWN_MODEL",
      if |entries| > 0 then nameText + " has no price entry applicable at as_of " + asOf
      else nameText + " is not in the price table"))
  else if |applicable| > 1 then
    BadRef(RefusalRec(SomeStr(StrOrEmpty(applicable[0].provider)),
      if nameVal.Str? then SomeStr(name) else NoStr, "AMBIGUOUS_PRICE",
      nameText + " has " + IntToStr(|applicable|) +
      " price entries applicable at as_of " + asOf + " (tiers " +
      JoinComma(TiersSpec(applicable)) + "); refine the table, never a silent pick"))
  else PriceModelSpec(applicable[0], pp.usage)
}
function {:opaque} CollectSpec(pp: PpIn, compare: seq<Val>): (seq<ResultRec>, seq<RefusalRec>)
  decreases |compare|
{
  if |compare| == 0 then ([], [])
  else
    var rest := CollectSpec(pp, compare[1..]);
    var outcome := OutcomeForNameSpec(pp, compare[0]);
    if outcome.OkRes? then ([outcome.result] + rest.0, rest.1)
    else (rest.0, [outcome.refusal] + rest.1)
}
function {:opaque} LessResultSpec(a: ResultRec, b: ResultRec): bool
{
  a.monthly_micros < b.monthly_micros ||
  (a.monthly_micros == b.monthly_micros && StrLt(a.model, b.model))
}
function {:opaque} InsertResultSpec(r: ResultRec, xs: seq<ResultRec>): seq<ResultRec>
  decreases |xs|
{
  if |xs| == 0 then [r]
  else if LessResultSpec(r, xs[0]) then [r] + xs
  else [xs[0]] + InsertResultSpec(r, xs[1..])
}
function {:opaque} SortResultsSpec(xs: seq<ResultRec>): seq<ResultRec>
  decreases |xs|
{
  if |xs| == 0 then []
  else InsertResultSpec(xs[0], SortResultsSpec(xs[1..]))
}
function {:opaque} MapModelSpec(xs: seq<ResultRec>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then [] else [xs[0].model] + MapModelSpec(xs[1..])
}
function {:opaque} OutSpec(pp: PpIn): Out
{
  var bad := ValidateSpec(pp);
  if bad.ValErr? then
    Out(NoStr, NoStr, NoInt, [], [], NoStr, [], SomeStr(bad.code),
        [DomainError(bad.code, bad.text)], ScopeNote(), ["ART704_INPUT_REFUSED"])
  else
    var asOf := StrOrEmpty(pp.as_of);
    var snapshot := StrOrEmpty(pp.price_table.snapshot_verified_on);
    var collected := CollectSpec(pp, pp.compare);
    var ranking := MapModelSpec(SortResultsSpec(collected.0));
    var age := DaysFromIso(asOf) - DaysFromIso(snapshot);
    Out(SomeStr(asOf), SomeStr(snapshot), SomeInt(age), collected.0, ranking,
        if |ranking| > 0 then SomeStr(ranking[0]) else NoStr, collected.1,
        NoStr, [], ScopeNote(),
        (if age > 30 then ["ART704_STALE_SNAPSHOT"] else []) +
        (if |collected.1| > 0 then ["ART704_MODEL_REFUSED"] else []))
}

// The body and the separately stated specification agree, function by
// function. Each lemma reveals only the pair it is about.
lemma AllEntriesEq(models: seq<EntryIn>)
  ensures AllEntriesBody(models) == AllEntriesSpec(models)
  decreases |models|
{
  reveal AllEntriesBody, AllEntriesSpec;
  if |models| > 0 { AllEntriesEq(models[1..]); }
}
lemma CompareOkEq(compare: seq<Val>)
  ensures CompareOkBody(compare) == CompareOkSpec(compare)
  decreases |compare|
{
  reveal CompareOkBody, CompareOkSpec;
  if |compare| > 0 { CompareOkEq(compare[1..]); }
}
lemma ValidateEq(pp: PpIn)
  ensures ValidateBody(pp) == ValidateSpec(pp)
{
  reveal ValidateBody, ValidateSpec;
  AllEntriesEq(pp.price_table.models);
  CompareOkEq(pp.compare);
}
lemma SliceLoopEq(entry: EntryIn, component: string, slices: seq<(string, int)>,
                  requests: int, ttlKey: string, model: string,
                  accMonthly: int, accPer: int)
  ensures SliceLoopBody(entry, component, slices, requests, ttlKey, model, accMonthly, accPer) ==
          SliceLoopSpec(entry, component, slices, requests, ttlKey, model, accMonthly, accPer)
  decreases |slices|
{
  reveal SliceLoopBody, SliceLoopSpec;
  if |slices| > 0 && slices[0].1 != 0 &&
     PriceForSlice(entry, slices[0].0, component, ttlKey, model).SliceOk? {
    SliceLoopEq(entry, component, slices[1..], requests, ttlKey, model,
      accMonthly + CostOf(slices[0].1 * requests,
        PriceForSlice(entry, slices[0].0, component, ttlKey, model).price),
      accPer + CostOf(slices[0].1,
        PriceForSlice(entry, slices[0].0, component, ttlKey, model).price));
  } else if |slices| > 0 && slices[0].1 == 0 {
    SliceLoopEq(entry, component, slices[1..], requests, ttlKey, model, accMonthly, accPer);
  }
}
lemma ComponentCostEq(entry: EntryIn, component: string, tokens: int, usage: UsageIn,
                      ttlKey: string, model: string)
  ensures ComponentCostBody(entry, component, tokens, usage, ttlKey, model) ==
          ComponentCostSpec(entry, component, tokens, usage, ttlKey, model)
{
  reveal ComponentCostBody, ComponentCostSpec;
  if tokens != 0 {
    SliceLoopEq(entry, component,
      [("plain", SliceTokens(tokens, IntVal(usage.batch_share_bp),
                              IntVal(usage.long_context_share_bp), "plain")),
       ("batchOnly", SliceTokens(tokens, IntVal(usage.batch_share_bp),
                                  IntVal(usage.long_context_share_bp), "batchOnly")),
       ("longOnly", SliceTokens(tokens, IntVal(usage.batch_share_bp),
                                 IntVal(usage.long_context_share_bp), "longOnly")),
       ("both", SliceTokens(tokens, IntVal(usage.batch_share_bp),
                             IntVal(usage.long_context_share_bp), "both"))],
      IntVal(usage.requests_per_month), ttlKey, model, 0, 0);
  }
}
lemma PriceModelEq(entry: EntryIn, usage: UsageIn)
  ensures PriceModelBody(entry, usage) == PriceModelSpec(entry, usage)
{
  reveal PriceModelBody, PriceModelSpec;
  var ttlKey := if usage.cache_write_ttl == Str("1h") then "cache_write_1h" else "cache_write_5m";
  var model := StrOrEmpty(entry.model);
  var inputTotal := IntVal(usage.input_tokens_per_request);
  var uncached := (inputTotal * (10000 - IntVal(usage.cached_input_share_bp))) / 10000;
  ComponentCostEq(entry, "input", uncached, usage, ttlKey, model);
  ComponentCostEq(entry, "cached_input", inputTotal - uncached, usage, ttlKey, model);
  ComponentCostEq(entry, "cache_write", IntVal(usage.cache_write_tokens_per_request), usage, ttlKey, model);
  ComponentCostEq(entry, "output", IntVal(usage.output_tokens_per_request), usage, ttlKey, model);
}
lemma EntriesForEq(models: seq<EntryIn>, name: string)
  ensures EntriesForBody(models, name) == EntriesForSpec(models, name)
  decreases |models|
{
  reveal EntriesForBody, EntriesForSpec;
  if |models| > 0 { EntriesForEq(models[1..], name); }
}
lemma ApplicableEq(entries: seq<EntryIn>, asOf: string)
  ensures ApplicableBody(entries, asOf) == ApplicableSpec(entries, asOf)
  decreases |entries|
{
  reveal ApplicableBody, ApplicableSpec;
  if |entries| > 0 { ApplicableEq(entries[1..], asOf); }
}
lemma TiersEq(entries: seq<EntryIn>)
  ensures TiersBody(entries) == TiersSpec(entries)
  decreases |entries|
{
  reveal TiersBody, TiersSpec;
  if |entries| > 0 { TiersEq(entries[1..]); }
}
lemma OutcomeForNameEq(pp: PpIn, nameVal: Val)
  ensures OutcomeForNameBody(pp, nameVal) == OutcomeForNameSpec(pp, nameVal)
{
  reveal OutcomeForNameBody, OutcomeForNameSpec;
  EntriesForEq(pp.price_table.models, StrOrEmpty(nameVal));
  ApplicableEq(EntriesForBody(pp.price_table.models, StrOrEmpty(nameVal)),
               StrOrEmpty(pp.as_of));
  TiersEq(ApplicableBody(EntriesForBody(pp.price_table.models, StrOrEmpty(nameVal)),
                         StrOrEmpty(pp.as_of)));
  if |ApplicableBody(EntriesForBody(pp.price_table.models, StrOrEmpty(nameVal)),
                    StrOrEmpty(pp.as_of))| == 1 {
    PriceModelEq(ApplicableBody(EntriesForBody(pp.price_table.models, StrOrEmpty(nameVal)),
                                StrOrEmpty(pp.as_of))[0], pp.usage);
  }
}
lemma CollectEq(pp: PpIn, compare: seq<Val>)
  ensures CollectBody(pp, compare) == CollectSpec(pp, compare)
  decreases |compare|
{
  reveal CollectBody, CollectSpec;
  if |compare| > 0 {
    CollectEq(pp, compare[1..]);
    OutcomeForNameEq(pp, compare[0]);
  }
}
lemma InsertResultEq(r: ResultRec, xs: seq<ResultRec>)
  ensures InsertResultBody(r, xs) == InsertResultSpec(r, xs)
  decreases |xs|
{
  reveal InsertResultBody, InsertResultSpec, LessResultBody, LessResultSpec;
  if |xs| > 0 && !LessResultBody(r, xs[0]) { InsertResultEq(r, xs[1..]); }
}
lemma SortResultsEq(xs: seq<ResultRec>)
  ensures SortResultsBody(xs) == SortResultsSpec(xs)
  decreases |xs|
{
  reveal SortResultsBody, SortResultsSpec;
  if |xs| > 0 {
    SortResultsEq(xs[1..]);
    InsertResultEq(xs[0], SortResultsBody(xs[1..]));
  }
}
lemma MapModelEq(xs: seq<ResultRec>)
  ensures MapModelBody(xs) == MapModelSpec(xs)
  decreases |xs|
{
  reveal MapModelBody, MapModelSpec;
  if |xs| > 0 { MapModelEq(xs[1..]); }
}
lemma OutEq(pp: PpIn)
  ensures OutBody(pp) == OutSpec(pp)
{
  reveal OutBody, OutSpec;
  ValidateEq(pp);
  if ValidateBody(pp) == NoValErr {
    CollectEq(pp, pp.compare);
    SortResultsEq(CollectBody(pp, pp.compare).0);
    MapModelEq(SortResultsBody(CollectBody(pp, pp.compare).0));
  }
}

// One ensures per line, each fixing one output field to the separately
// stated specification value. Composite fields (results, ranking, refusals,
// domain_errors, compliance_flags) are fixed as whole sequences, entry by
// entry, by that equality.
method TwinCompute(pp: PpIn) returns (o: Out)
  ensures o.as_of == OutSpec(pp).as_of
  ensures o.snapshot_verified_on == OutSpec(pp).snapshot_verified_on
  ensures o.snapshot_age_days == OutSpec(pp).snapshot_age_days
  ensures o.results == OutSpec(pp).results
  ensures o.ranking == OutSpec(pp).ranking
  ensures o.cheapest == OutSpec(pp).cheapest
  ensures o.refusals == OutSpec(pp).refusals
  ensures o.refusal_reason == OutSpec(pp).refusal_reason
  ensures o.domain_errors == OutSpec(pp).domain_errors
  ensures o.scope_note == OutSpec(pp).scope_note
  ensures o.compliance_flags == OutSpec(pp).compliance_flags
{
  OutEq(pp);
  o := OutBody(pp);
}

method TwinComputeFull(pp: PpIn) returns (o: Out)
{
  o := TwinCompute(pp);
}

// Every property above, asserted again word for word.
method AssertSpec(pp: PpIn)
{
  var o := TwinCompute(pp);
  assert o.as_of == OutSpec(pp).as_of;
  assert o.snapshot_verified_on == OutSpec(pp).snapshot_verified_on;
  assert o.snapshot_age_days == OutSpec(pp).snapshot_age_days;
  assert o.results == OutSpec(pp).results;
  assert o.ranking == OutSpec(pp).ranking;
  assert o.cheapest == OutSpec(pp).cheapest;
  assert o.refusals == OutSpec(pp).refusals;
  assert o.refusal_reason == OutSpec(pp).refusal_reason;
  assert o.domain_errors == OutSpec(pp).domain_errors;
  assert o.scope_note == OutSpec(pp).scope_note;
  assert o.compliance_flags == OutSpec(pp).compliance_flags;
}

// Concrete pins for the elementary helpers shared by body and specification,
// so a change to one of them is caught by the verifier on its own.
lemma PinsParse()
{
  reveal StrOrEmpty, IsNonEmptyStr, Pow10Int, IsDigit, DigitVal,
    ScanDigits, ParseUnsigned, ParseNum, ParsedOf, IsCountVal, IntVal,
    IsPriceField;
  assert StrOrEmpty(Str("x")) == "x";
  assert StrOrEmpty(Num("1")) == "";
  assert IsNonEmptyStr(Str("x"));
  assert !IsNonEmptyStr(Str(""));
  assert !IsNonEmptyStr(Null);
  assert IsCountVal(Num("0"), 10000);
  assert IsCountVal(Num("-0"), 10000);
  assert IsCountVal(Num("10000"), 10000);
  assert !IsCountVal(Num("10001"), 10000);
  assert !IsCountVal(Num("-1"), 10000);
  assert !IsCountVal(Num("1.5"), 10000);
  assert IsCountVal(Num("1.0"), 10000);
  assert IsCountVal(Num("1e4"), 10000);
  assert !IsCountVal(Num("NaN"), 10000);
  assert !IsCountVal(Num("Infinity"), 10000);
  assert !IsCountVal(Str("5"), 10000);
  assert !IsCountVal(Missing, 10000);
  assert !IsCountVal(Bool(true), 10000);
  assert !IsCountVal(Null, 10000);
  assert !IsCountVal(Arr, 10000);
  assert !IsCountVal(Obj, 10000);
  assert IntVal(Num("12345")) == 12345;
  assert IntVal(Num("1e4")) == 10000;
  assert IntVal(Num("2.5e3")) == 2500;
  assert IntVal(Num("-0")) == 0;
  assert IsPriceField(Null);
  assert IsPriceField(Num("1000000000"));
  assert !IsPriceField(Num("1000000001"));
  assert !IsPriceField(Missing);
}
lemma PinsDate()
{
  reveal Leap, DaysInMonth, DateParts, DigitVal, IsIsoDateStr, IsIsoDateVal,
    IsDigit, DaysFromIso;
  assert Leap(2024);
  assert !Leap(2023);
  assert Leap(2000);
  assert !Leap(1900);
  assert DaysInMonth(2024, 2) == 29;
  assert DaysInMonth(2023, 2) == 28;
  assert DateParts("2024-02-29") == (2024, 2, 29);
  assert DateParts("2026-10-01") == (2026, 10, 1);
  assert IsIsoDateVal(Str("2024-02-29"));
  assert !IsIsoDateVal(Str("2023-02-29"));
  assert !IsIsoDateVal(Str("2026-13-01"));
  assert !IsIsoDateVal(Str("2026-00-10"));
  assert !IsIsoDateVal(Str("2026-1-01"));
  assert !IsIsoDateVal(Num("20260101"));
  assert IsIsoDateVal(Str("0000-02-29"));
  assert !IsIsoDateVal(Str("1900-02-29"));
  assert DaysFromIso("1970-01-01") == 0;
  assert DaysFromIso("1970-01-02") == 1;
  assert DaysFromIso("2027-01-01") - DaysFromIso("2026-10-01") == 92;
  assert DaysFromIso("2026-10-01") - DaysFromIso("2027-01-01") == -92;
}
lemma UnitsLeRefl(xs: seq<int>)
  ensures UnitsLe(xs, xs)
  decreases |xs|
{
  reveal UnitsLe;
  if |xs| > 0 { UnitsLeRefl(xs[1..]); }
}
lemma PinsText()
{
  reveal Utf16Units, UnitsLe, StrLe, StrLt, NatToStr, IntToStr, JoinComma;
  UnitsLeRefl(Utf16Units("2026-10-01"));
  assert StrLe("2026-10-01", "2026-10-01");
  assert Utf16Units("2026") == [50, 48, 50, 54];
  assert Utf16Units("2027") == [50, 48, 50, 55];
  assert UnitsLe([50, 48, 50, 54], [50, 48, 50, 55]);
  assert StrLe("2026", "2027");
  assert !UnitsLe([50, 48, 50, 55], [50, 48, 50, 54]);
  assert !StrLe("2027", "2026");
  assert StrLt("alpha", "beta");
  assert !StrLt("beta", "alpha");
  assert !StrLt("alpha", "alpha");
  assert IntToStr(0) == "0";
  assert IntToStr(2) == "2";
  assert IntToStr(123) == "123";
  assert JoinComma([]) == "";
  assert JoinComma(["a"]) == "a";
  assert JoinComma(["standard", "promo"]) == "standard, promo";
}
lemma PinsCost()
{
  reveal CostOf;
  assert CostOf(0, 1000000) == 0;
  assert CostOf(2, 500000) == 1;
  assert CostOf(1, 1) == 0;
  assert CostOf(3, 1000000) == 3;
}
lemma PinsCostLarge()
{
  reveal CostOf;
  assert CostOf(1500000, 2000000) == 3000000;
}
lemma PinsSplit()
{
  reveal SliceTokens;
  // The both-shares split, exactly as priced: at 5000 and 5000 basis points
  // the plain, batch-only and long-only slices are empty and the both slice
  // holds half the tokens, so half the tokens are in no slice at all.
  assert SliceTokens(10000, 5000, 5000, "plain") == 0;
  assert SliceTokens(10000, 5000, 5000, "batchOnly") == 0;
  assert SliceTokens(10000, 5000, 5000, "longOnly") == 0;
  assert SliceTokens(10000, 5000, 5000, "both") == 5000;
  assert SliceTokens(10000, 2500, 2500, "plain") == 5000;
  assert SliceTokens(10000, 2500, 2500, "both") == 2500;
  assert SliceTokens(10000, 5000, 0, "plain") == 5000;
  assert SliceTokens(10000, 5000, 0, "batchOnly") == 5000;
  assert SliceTokens(10000, 0, 5000, "longOnly") == 5000;
  assert SliceTokens(10000, 0, 0, "plain") == 10000;
}
lemma PinsEntry()
{
  reveal IsPriceEntry, SlicePriceField, SliceBlockPresent, PriceForSlice,
    IsNonEmptyStr, IsPriceField, IsCountVal, IntVal, ParsedOf, ParseNum,
    ParseUnsigned, ScanDigits, IsDigit, DigitVal, Pow10Int, IsIsoDateVal,
    IsIsoDateStr, DateParts, DaysInMonth, Leap;
  var entry := EntryIn(true, Str("p"), Str("m"), Str("t"), Null, Null,
    Num("1000000"), Null, Num("1250000"), Null, Num("5000000"),
    BlockIn(BlockNull, Missing, Missing, Missing, Missing),
    BatchIn(BlockObj, Num("500000"), Num("2500000"),
            BlockIn(BlockMissing, Missing, Missing, Missing, Missing)),
    Str("x"));
  assert IsPriceEntry(entry);
  assert PriceForSlice(entry, "plain", "input", "cache_write_5m", "m") == SliceOk(1000000);
  var r1 := PriceForSlice(entry, "plain", "cached_input", "cache_write_5m", "m");
  assert r1.SliceBad? && r1.code == "NO_PRICE_FOR_COMPONENT";
  assert r1.text == "m" + " lists no price for the requested component " + "cached_input" + " (" + "plain" + " slice)";
  assert PriceForSlice(entry, "batchOnly", "input", "cache_write_5m", "m") == SliceOk(500000);
  var r2 := PriceForSlice(entry, "batchOnly", "cached_input", "cache_write_5m", "m");
  assert r2.SliceBad? && r2.code == "NO_PRICE_FOR_COMPONENT";
  assert r2.text == "m" + " lists no price for the requested component " + "cached_input" + " (" + "batchOnly" + " slice)";
  var r3 := PriceForSlice(entry, "longOnly", "input", "cache_write_5m", "m");
  assert r3.SliceBad? && r3.code == "NO_PRICE_FOR_COMPONENT";
  assert r3.text == "m" + " lists no " + "long-context" + " price for the requested component " + "input";
  var r4 := PriceForSlice(entry, "both", "input", "cache_write_5m", "m");
  assert r4.SliceBad? && r4.code == "NO_PRICE_FOR_COMBINATION";
  assert r4.text == "m" + " lists no combined batch and long-context block to price a " + "input" + " slice that is both batch and long-context";
  var r5 := PriceForSlice(entry, "plain", "cache_write", "cache_write_1h", "m");
  assert r5.SliceBad? && r5.code == "NO_PRICE_FOR_COMPONENT";
  assert r5.text == "m" + " lists no price for the requested component " + "cache_write" + " (" + "plain" + " slice)";
}

// Example inputs, stated once for the example lemmas below.
function ExampleEntry(): EntryIn
{
  EntryIn(true, Str("p"), Str("m"), Str("t"), Null, Null,
    Num("1000000"), Num("100000"), Num("1250000"), Num("2000000"),
    Num("5000000"),
    BlockIn(BlockNull, Missing, Missing, Missing, Missing),
    BatchIn(BlockNull, Missing, Missing,
            BlockIn(BlockMissing, Missing, Missing, Missing, Missing)),
    Str("x"))
}
function ExampleUsage(): UsageIn
{
  UsageIn(true, Num("100000"), Num("3000"), Num("0"), Num("0"), Str("5m"),
          Num("600"), Num("0"), Num("0"))
}
function ExamplePp(): PpIn
{
  PpIn(Str("2026-10-01"), ExampleUsage(),
    TableIn(true, Str("2026-10-01"), Str("USD"),
            Str("usd_micros_per_million_tokens"), true, [ExampleEntry()]),
    true, [Str("m")])
}
function ExampleBothEntry(): EntryIn
{
  EntryIn(true, Str("p"), Str("m"), Str("t"), Null, Null,
    Num("1000000"), Num("1000000"), Num("1000000"), Num("1000000"),
    Num("1000000"),
    BlockIn(BlockObj, Num("1000000"), Num("1000000"), Num("1000000"),
            Num("1000000")),
    BatchIn(BlockObj, Num("1000000"), Num("1000000"),
            BlockIn(BlockObj, Num("1000000"), Missing, Missing,
                    Num("1000000"))),
    Str("x"))
}
function ExampleBothUsage(): UsageIn
{
  UsageIn(true, Num("1"), Num("10000"), Num("0"), Num("0"), Str("5m"),
          Num("0"), Num("5000"), Num("5000"))
}
function ExampleBothPp(): PpIn
{
  PpIn(Str("2026-10-01"), ExampleBothUsage(),
    TableIn(true, Str("2026-10-01"), Str("USD"),
            Str("usd_micros_per_million_tokens"), true, [ExampleBothEntry()]),
    true, [Str("m")])
}

lemma ExampleSingleValidate()
  ensures ValidateBody(ExamplePp()) == NoValErr
{
  reveal ValidateBody, AllEntriesBody, CompareOkBody, IsNonEmptyStr,
    IsCountVal, IntVal, ParsedOf, ParseNum, ParseUnsigned, ScanDigits,
    IsDigit, DigitVal, Pow10Int, IsPriceField, IsIsoDateVal, IsIsoDateStr,
    DateParts, DaysInMonth, Leap, IsPriceEntry;
  assert DateParts("2026-10-01") == (2026, 10, 1);
  assert IsIsoDateVal(Str("2026-10-01"));
  assert IsPriceEntry(ExampleEntry());
  assert AllEntriesBody([ExampleEntry()]);
  assert CompareOkBody([Str("m")]);
  assert ValidateBody(ExamplePp()) == NoValErr;
}
lemma ExampleSinglePrice()
  ensures PriceModelBody(ExampleEntry(), ExampleUsage()) ==
    OkRes(ResultRec("p", "m", "t", 600000000, 6000, 300000000, 0, 0, 300000000, "x"))
{
  reveal PriceModelBody, ComponentCostBody, SliceLoopBody, StrOrEmpty,
    IntVal, ParsedOf, ParseNum, ParseUnsigned, ScanDigits, IsDigit, DigitVal,
    Pow10Int, PriceForSlice, SlicePriceField, SliceBlockPresent, CostOf,
    SliceTokens;
  assert SliceTokens(3000, 0, 0, "plain") == 3000;
  assert PriceForSlice(ExampleEntry(), "plain", "input", "cache_write_5m", "m") == SliceOk(1000000);
  assert CostOf(300000000, 1000000) == 300000000;
  assert SliceLoopBody(ExampleEntry(), "input", [("plain", 3000)], 100000,
                       "cache_write_5m", "m", 0, 0) == CompOk(300000000, 3000);
  assert IntVal(ExampleUsage().batch_share_bp) == 0;
  assert IntVal(ExampleUsage().long_context_share_bp) == 0;
  assert IntVal(ExampleUsage().requests_per_month) == 100000;
  assert SliceLoopBody(ExampleEntry(), "input",
      [("plain", 3000), ("batchOnly", 0), ("longOnly", 0), ("both", 0)],
      100000, "cache_write_5m", "m", 0, 0) == CompOk(300000000, 3000);
  assert ComponentCostBody(ExampleEntry(), "input", 3000, ExampleUsage(),
                           "cache_write_5m", "m") == CompOk(300000000, 3000);
  assert SliceLoopBody(ExampleEntry(), "output",
      [("plain", 600), ("batchOnly", 0), ("longOnly", 0), ("both", 0)],
      100000, "cache_write_5m", "m", 0, 0) == CompOk(300000000, 3000);
  assert ComponentCostBody(ExampleEntry(), "output", 600, ExampleUsage(),
                           "cache_write_5m", "m") == CompOk(300000000, 3000);
  assert PriceModelBody(ExampleEntry(), ExampleUsage()) ==
    OkRes(ResultRec("p", "m", "t", 600000000, 6000, 300000000, 0, 0, 300000000, "x"));
}
// Example: one model, no caching, no batch or long-context share. Input and
// output each cost the same monthly amount and the model is cheapest.
lemma ExampleSingleModel()
{
  reveal OutBody, CollectBody, OutcomeForNameBody, EntriesForBody,
    ApplicableBody, SortResultsBody, InsertResultBody, LessResultBody,
    MapModelBody, StrOrEmpty, StrLe, StrLt, UnitsLe, Utf16Units,
    DaysFromIso, DateParts, DigitVal, ScopeNote;
  ExampleSingleValidate();
  ExampleSinglePrice();
  assert EntriesForBody([ExampleEntry()], "m") == [ExampleEntry()];
  assert ApplicableBody([ExampleEntry()], "2026-10-01") == [ExampleEntry()];
  assert OutcomeForNameBody(ExamplePp(), Str("m")) ==
    OkRes(ResultRec("p", "m", "t", 600000000, 6000, 300000000, 0, 0, 300000000, "x"));
  assert CollectBody(ExamplePp(), [Str("m")]).0 ==
    [ResultRec("p", "m", "t", 600000000, 6000, 300000000, 0, 0, 300000000, "x")];
  assert CollectBody(ExamplePp(), [Str("m")]).1 == [];
  assert SortResultsBody([ResultRec("p", "m", "t", 600000000, 6000, 300000000, 0, 0, 300000000, "x")]) ==
    [ResultRec("p", "m", "t", 600000000, 6000, 300000000, 0, 0, 300000000, "x")];
  assert MapModelBody([ResultRec("p", "m", "t", 600000000, 6000, 300000000, 0, 0, 300000000, "x")]) == ["m"];
  assert DateParts("2026-10-01") == (2026, 10, 1);
  var o := OutBody(ExamplePp());
  assert o.ranking == ["m"];
  assert o.cheapest == SomeStr("m");
  assert |o.results| == 1;
  assert o.results[0].monthly_micros == 600000000;
  assert o.results[0].per_request_micros == 6000;
  assert o.results[0].comp_input == 300000000;
  assert o.results[0].comp_output == 300000000;
  assert o.snapshot_age_days == SomeInt(0);
  assert o.refusals == [];
  assert o.refusal_reason == NoStr;
  assert o.compliance_flags == [];
}
lemma ExampleBothValidate()
  ensures ValidateBody(ExampleBothPp()) == NoValErr
{
  reveal ValidateBody, AllEntriesBody, CompareOkBody, IsNonEmptyStr,
    IsCountVal, IntVal, ParsedOf, ParseNum, ParseUnsigned, ScanDigits,
    IsDigit, DigitVal, Pow10Int, IsPriceField, IsIsoDateVal, IsIsoDateStr,
    DateParts, DaysInMonth, Leap, IsPriceEntry;
  assert DateParts("2026-10-01") == (2026, 10, 1);
  assert IsIsoDateVal(Str("2026-10-01"));
  assert IsPriceEntry(ExampleBothEntry());
  assert AllEntriesBody([ExampleBothEntry()]);
  assert CompareOkBody([Str("m")]);
  assert ValidateBody(ExampleBothPp()) == NoValErr;
}
lemma ExampleBothComponent()
  ensures ComponentCostBody(ExampleBothEntry(), "input", 10000,
                            ExampleBothUsage(), "cache_write_5m", "m") ==
    CompOk(5000, 5000)
{
  reveal PriceModelBody, ComponentCostBody, SliceLoopBody, StrOrEmpty,
    IntVal, ParsedOf, ParseNum, ParseUnsigned, ScanDigits, IsDigit, DigitVal,
    Pow10Int, PriceForSlice, SlicePriceField, SliceBlockPresent, CostOf,
    SliceTokens;
  assert SliceTokens(10000, 5000, 5000, "plain") == 0;
  assert SliceTokens(10000, 5000, 5000, "both") == 5000;
  assert PriceForSlice(ExampleBothEntry(), "both", "input", "cache_write_5m", "m") == SliceOk(1000000);
  assert SliceLoopBody(ExampleBothEntry(), "input", [("both", 5000)], 1,
                       "cache_write_5m", "m", 0, 0) == CompOk(5000, 5000);
  assert IntVal(ExampleBothUsage().batch_share_bp) == 5000;
  assert IntVal(ExampleBothUsage().long_context_share_bp) == 5000;
  assert IntVal(ExampleBothUsage().requests_per_month) == 1;
  assert SliceLoopBody(ExampleBothEntry(), "input",
      [("plain", 0), ("batchOnly", 0), ("longOnly", 0), ("both", 5000)],
      1, "cache_write_5m", "m", 0, 0) == CompOk(5000, 5000);
  assert ComponentCostBody(ExampleBothEntry(), "input", 10000,
                           ExampleBothUsage(), "cache_write_5m", "m") ==
    CompOk(5000, 5000);
}
lemma ExampleBothPrice()
  ensures PriceModelBody(ExampleBothEntry(), ExampleBothUsage()) ==
    OkRes(ResultRec("p", "m", "t", 5000, 5000, 5000, 0, 0, 0, "x"))
{
  reveal PriceModelBody, ComponentCostBody, StrOrEmpty, IntVal, ParsedOf,
    ParseNum, ParseUnsigned, ScanDigits, IsDigit, DigitVal, Pow10Int;
  ExampleBothComponent();
  assert PriceModelBody(ExampleBothEntry(), ExampleBothUsage()) ==
    OkRes(ResultRec("p", "m", "t", 5000, 5000, 5000, 0, 0, 0, "x"));
}
// Example: batch and long-context shares of 5000 basis points each, every
// price one micro per token, 10000 input tokens in one request. The priced
// slices cover only the both slice, so the monthly cost is 5000 micros for
// 10000 tokens, exactly as the tool prices it.
lemma ExampleBothShares()
{
  reveal OutBody, CollectBody, OutcomeForNameBody, EntriesForBody,
    ApplicableBody, SortResultsBody, InsertResultBody, LessResultBody,
    MapModelBody, StrOrEmpty, StrLe, StrLt, UnitsLe, Utf16Units,
    DaysFromIso, DateParts, DigitVal, ScopeNote;
  ExampleBothValidate();
  ExampleBothPrice();
  assert EntriesForBody([ExampleBothEntry()], "m") == [ExampleBothEntry()];
  assert ApplicableBody([ExampleBothEntry()], "2026-10-01") == [ExampleBothEntry()];
  assert OutcomeForNameBody(ExampleBothPp(), Str("m")) ==
    OkRes(ResultRec("p", "m", "t", 5000, 5000, 5000, 0, 0, 0, "x"));
  assert CollectBody(ExampleBothPp(), [Str("m")]).0 ==
    [ResultRec("p", "m", "t", 5000, 5000, 5000, 0, 0, 0, "x")];
  assert CollectBody(ExampleBothPp(), [Str("m")]).1 == [];
  assert MapModelBody([ResultRec("p", "m", "t", 5000, 5000, 5000, 0, 0, 0, "x")]) == ["m"];
  assert DateParts("2026-10-01") == (2026, 10, 1);
  var o := OutBody(ExampleBothPp());
  assert o.ranking == ["m"];
  assert o.cheapest == SomeStr("m");
  assert |o.results| == 1;
  assert o.results[0].monthly_micros == 5000;
  assert o.results[0].comp_input == 5000;
  assert o.refusals == [];
}
// Example: a missing as_of date is refused before anything is priced.
lemma ExampleBadAsOf()
{
  reveal OutBody, ValidateBody, IsIsoDateVal, ScopeNote;
  var pp := PpIn(Missing,
    UsageIn(false, Missing, Missing, Missing, Missing, Missing, Missing,
            Missing, Missing),
    TableIn(false, Missing, Missing, Missing, false, []), false, []);
  var o := OutBody(pp);
  assert o.refusal_reason == SomeStr("REFUSED_BAD_AS_OF");
  assert o.results == [];
  assert o.ranking == [];
  assert o.cheapest == NoStr;
  assert o.compliance_flags == ["ART704_INPUT_REFUSED"];
  assert |o.domain_errors| == 1;
  assert o.domain_errors[0].code == "REFUSED_BAD_AS_OF";
}

// Example: a sixty percent cached-input share splits the input component
// into uncached and cached parts that both contribute to the monthly sum.
function ExampleCachedUsage(): UsageIn
{
  UsageIn(true, Num("100000"), Num("3000"), Num("6000"), Num("0"),
          Str("5m"), Num("600"), Num("0"), Num("0"))
}
lemma ExampleCachedInput()
  ensures ComponentCostBody(ExampleEntry(), "input", 1200, ExampleCachedUsage(),
                            "cache_write_5m", "m") == CompOk(120000000, 1200)
{
  reveal ComponentCostBody, SliceLoopBody, IntVal, ParsedOf, ParseNum,
    ParseUnsigned, ScanDigits, IsDigit, DigitVal, Pow10Int, PriceForSlice,
    SlicePriceField, SliceBlockPresent, CostOf, SliceTokens;
  assert SliceLoopBody(ExampleEntry(), "input",
      [("plain", 1200), ("batchOnly", 0), ("longOnly", 0), ("both", 0)],
      100000, "cache_write_5m", "m", 0, 0) == CompOk(120000000, 1200);
  assert ComponentCostBody(ExampleEntry(), "input", 1200, ExampleCachedUsage(),
                           "cache_write_5m", "m") == CompOk(120000000, 1200);
}
lemma ExampleCachedPart()
  ensures ComponentCostBody(ExampleEntry(), "cached_input", 1800,
                            ExampleCachedUsage(), "cache_write_5m", "m") ==
    CompOk(18000000, 180)
{
  reveal ComponentCostBody, SliceLoopBody, IntVal, ParsedOf, ParseNum,
    ParseUnsigned, ScanDigits, IsDigit, DigitVal, Pow10Int, PriceForSlice,
    SlicePriceField, SliceBlockPresent, CostOf, SliceTokens;
  assert SliceLoopBody(ExampleEntry(), "cached_input",
      [("plain", 1800), ("batchOnly", 0), ("longOnly", 0), ("both", 0)],
      100000, "cache_write_5m", "m", 0, 0) == CompOk(18000000, 180);
  assert ComponentCostBody(ExampleEntry(), "cached_input", 1800,
                           ExampleCachedUsage(), "cache_write_5m", "m") ==
    CompOk(18000000, 180);
}
lemma ExampleCachedOutput()
  ensures ComponentCostBody(ExampleEntry(), "output", 600, ExampleCachedUsage(),
                            "cache_write_5m", "m") == CompOk(300000000, 3000)
{
  reveal ComponentCostBody, SliceLoopBody, IntVal, ParsedOf, ParseNum,
    ParseUnsigned, ScanDigits, IsDigit, DigitVal, Pow10Int, PriceForSlice,
    SlicePriceField, SliceBlockPresent, CostOf, SliceTokens;
  assert SliceLoopBody(ExampleEntry(), "output",
      [("plain", 600), ("batchOnly", 0), ("longOnly", 0), ("both", 0)],
      100000, "cache_write_5m", "m", 0, 0) == CompOk(300000000, 3000);
  assert ComponentCostBody(ExampleEntry(), "output", 600, ExampleCachedUsage(),
                           "cache_write_5m", "m") == CompOk(300000000, 3000);
}
lemma ExampleCachedPrice()
{
  reveal PriceModelBody, ComponentCostBody, StrOrEmpty, IntVal, ParsedOf,
    ParseNum, ParseUnsigned, ScanDigits, IsDigit, DigitVal, Pow10Int;
  ExampleCachedInput();
  ExampleCachedPart();
  ExampleCachedOutput();
  assert PriceModelBody(ExampleEntry(), ExampleCachedUsage()) ==
    OkRes(ResultRec("p", "m", "t", 438000000, 4380, 120000000, 18000000, 0,
                    300000000, "x"));
}

// Example: monthly input tokens exactly at the per-component cap validate.
lemma ExampleCapBoundary()
{
  reveal ValidateBody, AllEntriesBody, CompareOkBody, IsNonEmptyStr,
    IsCountVal, IntVal, ParsedOf, ParseNum, ParseUnsigned, ScanDigits,
    IsDigit, DigitVal, Pow10Int, IsPriceField, IsIsoDateVal, IsIsoDateStr,
    DateParts, DaysInMonth, Leap, IsPriceEntry;
  var usage := UsageIn(true, Num("1000000"), Num("1000000"), Num("0"),
                       Num("0"), Str("5m"), Num("0"), Num("0"), Num("0"));
  var pp := PpIn(Str("2026-10-01"), usage,
    TableIn(true, Str("2026-10-01"), Str("USD"),
            Str("usd_micros_per_million_tokens"), true, [ExampleEntry()]),
    true, [Str("m")]);
  assert DateParts("2026-10-01") == (2026, 10, 1);
  assert IsPriceEntry(ExampleEntry());
  assert ValidateBody(pp) == NoValErr;
}

// Example: two applicable entries for one model refuse as ambiguous.
lemma ExampleAmbiguous()
{
  reveal OutcomeForNameBody, EntriesForBody, ApplicableBody, TiersBody,
    StrOrEmpty, StrLe, UnitsLe, Utf16Units, IntToStr, NatToStr, JoinComma;
  var promo := EntryIn(true, Str("p"), Str("m"), Str("promo"), Null, Null,
    Num("1000000"), Num("100000"), Num("1250000"), Num("2000000"),
    Num("5000000"),
    BlockIn(BlockNull, Missing, Missing, Missing, Missing),
    BatchIn(BlockNull, Missing, Missing,
            BlockIn(BlockMissing, Missing, Missing, Missing, Missing)),
    Str("y"));
  var pp := PpIn(Str("2026-10-01"), ExampleUsage(),
    TableIn(true, Str("2026-10-01"), Str("USD"),
            Str("usd_micros_per_million_tokens"), true,
            [ExampleEntry(), promo]),
    true, [Str("m")]);
  assert EntriesForBody([promo], "m") == [promo];
  assert |EntriesForBody([ExampleEntry(), promo], "m")| == 2;
  assert EntriesForBody([ExampleEntry(), promo], "m")[0] == ExampleEntry();
  assert EntriesForBody([ExampleEntry(), promo], "m")[1] == promo;
  assert ApplicableBody([promo], "2026-10-01") == [promo];
  assert |ApplicableBody([ExampleEntry(), promo], "2026-10-01")| == 2;
  assert ApplicableBody([ExampleEntry(), promo], "2026-10-01")[1] == promo;
  var outcome := OutcomeForNameBody(pp, Str("m"));
  assert outcome.BadRef?;
  assert outcome.refusal.code == "AMBIGUOUS_PRICE";
  assert outcome.refusal.provider == SomeStr("p");
  assert outcome.refusal.model == SomeStr("m");
}

// Example: an entry effective only after as_of refuses for the date.
lemma ExampleNoPriceForDate()
{
  reveal OutcomeForNameBody, EntriesForBody, ApplicableBody, StrOrEmpty,
    StrLe, UnitsLe, Utf16Units;
  var future := EntryIn(true, Str("p"), Str("m"), Str("t"),
    Str("2027-01-01"), Null,
    Num("1000000"), Num("100000"), Num("1250000"), Num("2000000"),
    Num("5000000"),
    BlockIn(BlockNull, Missing, Missing, Missing, Missing),
    BatchIn(BlockNull, Missing, Missing,
            BlockIn(BlockMissing, Missing, Missing, Missing, Missing)),
    Str("x"));
  var pp := PpIn(Str("2026-10-01"), ExampleUsage(),
    TableIn(true, Str("2026-10-01"), Str("USD"),
            Str("usd_micros_per_million_tokens"), true, [future]),
    true, [Str("m")]);
  assert EntriesForBody([future], "m") == [future];
  assert Utf16Units("2027-01-01") == [50, 48, 50, 55, 45, 48, 49, 45, 48, 49];
  assert Utf16Units("2026-10-01") == [50, 48, 50, 54, 45, 49, 48, 45, 48, 49];
  assert !UnitsLe([50, 48, 50, 55, 45, 48, 49, 45, 48, 49],
                  [50, 48, 50, 54, 45, 49, 48, 45, 48, 49]);
  assert ApplicableBody([future], "2026-10-01") == [];
  var outcome := OutcomeForNameBody(pp, Str("m"));
  assert outcome.BadRef?;
  assert outcome.refusal.code == "NO_PRICE_FOR_DATE";
  assert outcome.refusal.provider == SomeStr("p");
  assert outcome.refusal.model == SomeStr("m");
}
