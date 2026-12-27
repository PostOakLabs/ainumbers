// EIP-3009 agent spend gate twin (art-816). Limit first: there is no
// signature or hashing library in the tool to make a parameter: the
// kernel performs no digest recomputation, no signature recovery and
// no hashing inside compute, so nothing is taken as given and every
// check, refusal and the final verdict are in this model. The only
// limit is the covered domain: TwinCompute has no requires, checks
// Covered(pp) itself, and returns the separate result Outside exactly
// when Covered(pp) is false. Covered means plain tagged data (missing,
// null, boolean, number, string, bigint, symbol, function, array,
// object with unique keys), every string and key plain ASCII of at
// most 512 characters, nesting at most 32 deep, and every number
// carrying decimal text of the form a JavaScript number prints (at
// most 32 characters, exponent magnitude at most 400). Non-ASCII text,
// longer strings and deeper nesting return Outside rather than a
// proved kernel result and are not compared against the kernel.
// Within the covered domain every output field is in the proof,
// including the decision, every reason and not-evaluated entry in
// order, headroom, exposure, both echoes, the receipt, refusals,
// warn_count and the compliance flags. No field is left out.
//
// Faults modelled as-is: missing policy pieces can still give SPEND,
// the good result, because SPEND only needs the per-transaction cap,
// one window cap, an evaluated nonce-reuse rule and no failing rule;
// an absent agent address, allowed chain/token lists, payee allowlist
// and denylist, validity ceilings, velocity rules, duplicate window
// and receive list are merely not evaluated (deleting all of those
// from a spending input still spends, with ten not-evaluated entries).
// An explicit null object member is dropped before validation, so an
// unknown field holding null is not refused, while a null inside an
// array element object (a ledger intent_ref, a window cap) is not
// dropped and is refused. The window-cap, velocity and exposure sums
// count ledger entries from any sender, token and chain; the
// duplicate rule ignores the sender and both intent references, so
// duplicate_requires_distinct_intent_ref true still flags a duplicate
// with a distinct intent reference. A nonce-reuse hit is labelled
// identical when only to, value and validBefore match, whatever the
// variant, validAfter or intent reference. A zero value and a zero
// payee address spend (only a zero sender is refused by rule 1);
// numeric value, validAfter, chain_id and per-transaction cap are
// accepted although the wording says decimal strings; addresses and
// nonces need no 0x prefix and are trimmed. Unknown-key scans stop
// after 64 keys and list validation after the bound, so refusal lists
// are truncated there. Headroom remaining is cap minus ledger used,
// not minus used plus this value. Settled exposure is measured over
// the duplicate window and is null when that window is absent.
// Domain name and version are echoed, never checked.
//
// The decision logic is written twice: Body functions follow the
// kernel order, Spec functions state each rule separately and group
// the deny, over-limit and not-evaluated lists; equality lemmas tie
// them, and TwinCompute fixes each output field to the Spec value.
// Shared elementary helpers (decimal and hex shapes, trimming,
// lookup, sorting of ledger references, clause texts) are pinned by
// concrete lemmas. All arithmetic is exact integer arithmetic on the
// decimal-string amounts, including sums past the uint256 maximum.

datatype Pair = Pair(k: string, v: Val)
datatype Val = Missing | Null | Bool(b: bool) | Num(t: string) | Str(s: string)
             | Big(t: string) | Sym(t: string) | Fn(t: string)
             | Arr(items: seq<Val>) | Obj(pairs: seq<Pair>)
datatype OptStr = OSNull | OSStr(s: string)
datatype OptInt = OINull | OIVal(n: int)
datatype OptBool = OBNull | OBVal(b: bool)
datatype Reason = Reason(code: string, rule: int, sub: OptStr,
                         observed: string, policy: OptStr, clause: string)
datatype OptReason = ORNull | ORVal(r: Reason)
datatype NotEval = NotEval(rule: int, code: string, because: string)
datatype Refusal = Refusal(code: string, field: string, detail: string)
datatype PerTx = PerTx(evaluated: bool, cap: OptStr, value: OptStr,
                       remaining: OptStr)
datatype WCHead = WCHead(window: int, used: string, cap: string,
                         remaining: OptStr)
datatype VelHead = VelHead(window: int, count: int, maxCount: int)
datatype Headroom = Headroom(perTx: PerTx, windowCaps: seq<WCHead>,
                             velocity: seq<VelHead>)
datatype Exposure = Exposure(outstanding: OptStr, settled: OptStr)
datatype Echo = Echo(name: OptStr, version: OptStr, chainId: OptStr,
                     verifyingContract: OptStr, from: OptStr, to: OptStr,
                     value: OptStr, validAfter: OptStr,
                     validBefore: OptStr, nonce: OptStr)
datatype OptEcho = OENull | OEVal(e: Echo)
datatype Meta = Meta(variant: OptStr, intentRef: OptStr)
datatype OptMeta = OMNull | OMVal(m: Meta)
datatype Receipt = Receipt(gate: string, decision: string,
                           primary: OptStr, rulesEvaluated: int,
                           rulesNotEvaluated: int, now: OptStr,
                           scope: string)
datatype Out = Outside | Done(decision: string, primary: OptReason,
               reasons: seq<Reason>, notEvaluated: seq<NotEval>,
               headroom: Headroom, exposure: Exposure, echo: OptEcho,
               meta: OptMeta, receipt: Receipt,
               refusals: seq<Refusal>, warnCount: int,
               flags: seq<string>)
datatype Entry = Entry(from: string, to: string, token: string,
                       nonce: string, value: string,
                       validBefore: string, chain: string,
                       signedAt: int, intent: OptStr, status: string)
datatype Ref = Ref(nonce: string, to: string, value: string,
                   validBefore: string, status: string,
                   signedAt: int, intent: OptStr)
datatype WindowCap = WindowCap(window: int, cap: string)
datatype VelRule = VelRule(window: int, maxCount: int)
datatype Ctx = Ctx(variant: OptStr, aFrom: OptStr, aTo: OptStr,
  aValue: OptStr, aAfter: OptStr, aBefore: OptStr, aNonce: OptStr,
  dName: OptStr, dVersion: OptStr, dChain: OptStr, dToken: OptStr,
  agent: OptStr, chainsPresent: bool, chains: seq<string>,
  tokensPresent: bool, tokens: seq<string>,
  allowPresent: bool, allow: seq<string>,
  denyPresent: bool, denyList: seq<string>,
  recvPresent: bool, recv: seq<string>, perTxCap: OptStr,
  capsPresent: bool, caps: seq<WindowCap>,
  velPresent: bool, vel: seq<VelRule>, maxValidity: OptInt,
  maxFuture: OptInt, dupWindow: OptInt, dupFlag: OptBool,
  ledger: seq<Entry>, hasClock: bool, nowInt: int, nowStr: OptStr,
  intentRef: OptStr, nowText: string)
datatype RuleRes = RuleRes(deny: seq<Reason>, over: seq<Reason>,
                           ne: seq<NotEval>, flag: bool)
datatype RulesOut = RulesOut(deny: seq<Reason>, over: seq<Reason>,
                             ne: seq<NotEval>, rule5: bool)
datatype Scan = Scan(val: int, rest: string, count: nat)

// ---- shared elementary helpers ----

function {:opaque} ScopeNote(): string
{ "Decides SPEND, DENY, OVER_LIMIT or INDETERMINATE for one EIP-3009 authorization against a declared spend policy and a pasted authorization ledger, from declared inputs only. SPEND means within the declared policy, not an authorization to move funds and not proof funds moved; the nonce check runs against the pasted ledger only, and only the token contract enforces nonce uniqueness on chain. ERC-3009 is a Draft. No digest recomputation, no signature recovery, no chain reads, no network calls." }
function {:opaque} Clause(n: int): string
{
  if n == 1 then "zero address line 544 of the draft text; payload field shapes per the x402 exact scheme and v2 spec; field formats are policy-only"
  else if n == 2 then "policy-only; offline digest and signer proof stays with the sibling digest and signer nodes"
  else if n == 3 then "domain binding rationale lines 312-316 of the draft text; network error analogue in the v2 spec; membership policy-only"
  else if n == 4 then "nonce definition line 72 and bytes32 payload shape of the exact scheme"
  else if n == 5 then "nonce state model lines 412, 440, 458 and cancel interface lines 138-160 of the draft text; any-status ledger match ruled"
  else if n == 6 then "strict open interval lines 437-438 of the draft text; facilitator window error codes in the v2 spec"
  else if n == 7 then "window rationale lines 307-311 of the draft text; both ceilings are policy-only"
  else if n == 8 then "payee field identity in the exact scheme and v2 spec; membership policy-only; absent allowlist ruled NOT_EVALUATED"
  else if n == 9 then "receive variant caller-equals-payee requirement lines 110-122 and front-running note line 540 of the draft text"
  else if n == 10 then "policy-only; atomic-unit string amount shape per the exact scheme"
  else if n == 11 then "expiry boundary meaning of validBefore lines 437-438 of the draft text; counting semantics ruled"
  else if n == 12 then "policy-only; counting semantics ruled"
  else "random-nonce rationale lines 296-305 of the draft text; classification and window-absent outcome ruled"
}
function {:opaque} IsDigit(c: char): bool { '0' <= c && c <= '9' }
function {:opaque} DigitVal(c: char): int { (c as int) - ('0' as int) }
function {:opaque} Pow10(n: nat): int
  ensures Pow10(n) > 0
  decreases n
{ if n == 0 then 1 else 10 * Pow10(n - 1) }
function {:opaque} DecToInt(s: string): int
  decreases |s|
{
  if |s| == 0 then 0
  else DigitVal(s[0]) * Pow10(|s| - 1) + DecToInt(s[1..])
}
function {:opaque} IntToDec(n: nat): string
  decreases n
{
  if n < 10 then [((48 + n) as char)]
  else IntToDec(n / 10) + [((48 + (n % 10)) as char)]
}
function {:opaque} IntStr(n: int): string
{ if n >= 0 then IntToDec(n) else "-" + IntToDec(-n) }
function {:opaque} StripZeros(s: string): string
  decreases |s|
{
  if |s| > 1 && s[0] == '0' then StripZeros(s[1..]) else s
}
function {:opaque} IsDecStr(s: string): bool
  decreases |s|
{
  |s| > 0 && IsDigit(s[0]) && (|s| == 1 || IsDecStr(s[1..]))
}
function {:opaque} U256Max(): int
{ 115792089237316195423570985008687907853269984665640564039457584007913129639935 }
function {:opaque} ScanDigits(s: string): Scan
  decreases |s|
{
  if |s| > 0 && IsDigit(s[0]) then
    var r := ScanDigits(s[1..]);
    Scan(DigitVal(s[0]) * Pow10(r.count) + r.val, r.rest, r.count + 1)
  else Scan(0, s, 0)
}
// Exact safe-integer value of a number's decimal text, when it has one.
function {:opaque} SafeIntText(t: string): OptInt
{
  if t == "NaN" || t == "Infinity" || t == "-Infinity" then OINull
  else
    var neg := |t| > 0 && t[0] == '-';
    var s0 := if neg then t[1..] else t;
    var ip := ScanDigits(s0);
    var frac := if |ip.rest| > 0 && ip.rest[0] == '.'
                then ScanDigits(ip.rest[1..]) else Scan(0, ip.rest, 0);
    var hasExp := |frac.rest| > 0 && (frac.rest[0] == 'e' || frac.rest[0] == 'E');
    var expNeg := hasExp && |frac.rest| > 1 && frac.rest[1] == '-';
    var expText := if !hasExp then ""
                   else if |frac.rest| > 1 &&
                           (frac.rest[1] == '-' || frac.rest[1] == '+')
                        then frac.rest[2..] else frac.rest[1..];
    var ep := ScanDigits(expText);
    var mant := ip.val * Pow10(frac.count) + frac.val;
    var scale := (if expNeg then -ep.val else ep.val) - (frac.count as int);
    var grammarOk := ip.count > 0 &&
      (!(|ip.rest| > 0 && ip.rest[0] == '.') || frac.count > 0) &&
      (if hasExp then ep.count > 0 && ep.rest == "" else frac.rest == "");
    if !grammarOk then OINull
    else if scale >= 0 then
      var v := mant * Pow10(scale);
      if v <= 9007199254740991 then OIVal(if neg then -v else v) else OINull
    else
      var d := Pow10(-scale);
      if mant % d != 0 then OINull
      else
        var v := mant / d;
        if v <= 9007199254740991 then OIVal(if neg then -v else v)
        else OINull
}
function {:opaque} SafeIntOf(v: Val): OptInt
{ if v.Num? then SafeIntText(v.t) else OINull }
function {:opaque} IsSafeNonNeg(v: Val): bool
{
  var s := SafeIntOf(v);
  s.OIVal? && s.n >= 0
}
function {:opaque} ToUint256(v: Val): OptStr
{
  if v.Num? then
    var s := SafeIntOf(v);
    if s.OIVal? && s.n >= 0 then OSStr(IntStr(s.n)) else OSNull
  else if v.Str? && IsDecStr(v.s) then
    var c := StripZeros(v.s);
    if |c| > 78 then OSNull
    else if DecToInt(c) <= U256Max() then OSStr(c) else OSNull
  else OSNull
}
function {:opaque} IsJsWs(c: char): bool
{ c == ' ' || c == '\t' || c == '\n' || (c as int) == 11 ||
  (c as int) == 12 || c == '\r' }
function {:opaque} TrimLeft(s: string): string
  decreases |s|
{ if |s| > 0 && IsJsWs(s[0]) then TrimLeft(s[1..]) else s }
function {:opaque} TrimRight(s: string): string
  decreases |s|
{
  if |s| > 0 && IsJsWs(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}
function {:opaque} TrimJs(s: string): string { TrimRight(TrimLeft(s)) }
function {:opaque} LowerChar(c: char): char
{ if 'A' <= c && c <= 'Z' then ((c as int) + 32) as char else c }
function {:opaque} LowerAscii(s: string): string
  decreases |s|
{ if |s| == 0 then "" else [LowerChar(s[0])] + LowerAscii(s[1..]) }
function {:opaque} IsHexChar(c: char): bool
{
  IsDigit(c) || ('a' <= c && c <= 'f') || ('A' <= c && c <= 'F')
}
function {:opaque} AllHex(s: string): bool
  decreases |s|
{ |s| == 0 || (IsHexChar(s[0]) && AllHex(s[1..])) }
function {:opaque} StripHex(s: string): string
{
  if |s| >= 2 && s[0] == '0' && (s[1] == 'x' || s[1] == 'X')
  then s[2..] else s
}
function {:opaque} NormalizeHex(v: Val, len: nat): OptStr
{
  if !v.Str? then OSNull
  else
    var s := StripHex(TrimJs(v.s));
    if |s| == len && AllHex(s) then OSStr("0x" + LowerAscii(s))
    else OSNull
}
function {:opaque} NormalizeAddress(v: Val): OptStr
{ NormalizeHex(v, 40) }
function {:opaque} NormalizeBytes32(v: Val): OptStr
{ NormalizeHex(v, 64) }
function {:opaque} IsTextChars(s: string): bool
  decreases |s|
{
  |s| == 0 || (((s[0] as int) >= 32 && (s[0] as int) != 127) &&
               IsTextChars(s[1..]))
}
function {:opaque} IsText(v: Val, max: nat): bool
{
  v.Str? && |v.s| >= 1 && |v.s| <= max && IsTextChars(v.s)
}
function {:opaque} IsObj(v: Val): bool { v.Obj? }
function {:opaque} PairsOf(v: Val): seq<Pair>
{ if v.Obj? then v.pairs else [] }
function {:opaque} ItemsOf(v: Val): seq<Val>
{ if v.Arr? then v.items else [] }
function {:opaque} Lookup(pairs: seq<Pair>, k: string): Val
  decreases |pairs|
{
  if |pairs| == 0 then Missing
  else if pairs[0].k == k then pairs[0].v
  else Lookup(pairs[1..], k)
}
function {:opaque} Field(v: Val, k: string): Val
{ Lookup(PairsOf(v), k) }
function {:opaque} ContainsStr(xs: seq<string>, x: string): bool
  decreases |xs|
{ |xs| > 0 && (xs[0] == x || ContainsStr(xs[1..], x)) }
function {:opaque} TakeFirst(xs: seq<Val>, n: nat): seq<Val>
  decreases n, |xs|
{
  if n == 0 || |xs| == 0 then [] else [xs[0]] + TakeFirst(xs[1..], n - 1)
}
function {:opaque} UnknownKeysScan(pairs: seq<Pair>,
                                   allowed: seq<string>,
                                   left: nat): seq<string>
  decreases left, |pairs|
{
  if left == 0 || |pairs| == 0 then []
  else (if ContainsStr(allowed, pairs[0].k) then []
        else [pairs[0].k]) +
       UnknownKeysScan(pairs[1..], allowed, left - 1)
}
function {:opaque} UnknownKeys(pairs: seq<Pair>,
                               allowed: seq<string>): seq<string>
{ UnknownKeysScan(pairs, allowed, 64) }
function {:opaque} UnknownRefusals(keys: seq<string>,
                                   prefix: string): seq<Refusal>
  decreases |keys|
{
  if |keys| == 0 then []
  else [Refusal("UNKNOWN_FIELD", prefix + keys[0],
                "field is not part of the input schema")] +
       UnknownRefusals(keys[1..], prefix)
}
function {:opaque} DropNullPairs(pairs: seq<Pair>, fuel: nat): seq<Pair>
  decreases fuel, |pairs| + 1
{
  if |pairs| == 0 then []
  else if pairs[0].v.Null? then DropNullPairs(pairs[1..], fuel)
  else [Pair(pairs[0].k, DropNull(pairs[0].v, fuel))] +
       DropNullPairs(pairs[1..], fuel)
}
function {:opaque} DropNull(v: Val, fuel: nat): Val
  decreases fuel, 0
{
  if fuel == 0 then v
  else if v.Obj? then Obj(DropNullPairs(v.pairs, fuel - 1))
  else v
}
function {:opaque} StrOrEmpty(o: OptStr): string
{ if o.OSStr? then o.s else "" }
function {:opaque} JoinStrs(xs: seq<string>, sep: string): string
  decreases |xs|
{
  if |xs| == 0 then ""
  else if |xs| == 1 then xs[0]
  else xs[0] + sep + JoinStrs(xs[1..], sep)
}
function {:opaque} StrLess(a: string, b: string): bool
  decreases |a|, |b|
{
  if |a| == 0 then |b| > 0
  else if |b| == 0 then false
  else if a[0] != b[0] then (a[0] as int) < (b[0] as int)
  else StrLess(a[1..], b[1..])
}
function {:opaque} RefLess(x: Ref, y: Ref): bool
{
  if x.nonce != y.nonce then StrLess(x.nonce, y.nonce)
  else if x.to != y.to then StrLess(x.to, y.to)
  else if DecToInt(x.value) != DecToInt(y.value)
  then DecToInt(x.value) < DecToInt(y.value)
  else if x.signedAt != y.signedAt then x.signedAt < y.signedAt
  else if x.status != y.status then StrLess(x.status, y.status)
  else StrLess(StrOrEmpty(x.intent), StrOrEmpty(y.intent))
}
function {:opaque} InsertRef(r: Ref, xs: seq<Ref>): seq<Ref>
  decreases |xs|
{
  if |xs| == 0 then [r]
  else if RefLess(r, xs[0]) then [r] + xs
  else [xs[0]] + InsertRef(r, xs[1..])
}
function {:opaque} SortRefs(xs: seq<Ref>): seq<Ref>
  decreases |xs|
{
  if |xs| == 0 then []
  else InsertRef(xs[0], SortRefs(xs[1..]))
}
function {:opaque} RefLabel(r: Ref): string
{
  "ledger nonce " + r.nonce + " status=" + r.status +
  " signed_at=" + IntStr(r.signedAt) + " to=" + r.to +
  " value=" + r.value +
  (if r.intent.OSStr? then " intent_ref=" + r.intent.s else "")
}
function {:opaque} RefLabels(xs: seq<Ref>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then [] else [RefLabel(xs[0])] + RefLabels(xs[1..])
}
function {:opaque} DistinctRules(xs: seq<NotEval>,
                                 seen: seq<int>): int
  decreases |xs|
{
  if |xs| == 0 then 0
  else if xs[0].rule in seen then DistinctRules(xs[1..], seen)
  else 1 + DistinctRules(xs[1..], seen + [xs[0].rule])
}
function {:opaque} MapCanon(xs: seq<Val>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then []
  else [StripZeros(if xs[0].Str? then xs[0].s else "")] +
       MapCanon(xs[1..])
}
function {:opaque} MapAddr(xs: seq<Val>): seq<string>
  decreases |xs|
{
  if |xs| == 0 then []
  else [StrOrEmpty(NormalizeAddress(xs[0]))] + MapAddr(xs[1..])
}
function {:opaque} SafeIntOr0(v: Val): int
{
  var s := SafeIntOf(v);
  if s.OIVal? then s.n else 0
}
function {:opaque} OptIntOr0(o: OptInt): int
{ if o.OIVal? then o.n else 0 }
function {:opaque} MapWindowCaps(xs: seq<Val>): seq<WindowCap>
  decreases |xs|
{
  if |xs| == 0 then []
  else [WindowCap(SafeIntOr0(Field(xs[0], "window_seconds")),
                  StripZeros(if Field(xs[0], "cap").Str?
                             then Field(xs[0], "cap").s else ""))] +
       MapWindowCaps(xs[1..])
}
function {:opaque} MapVel(xs: seq<Val>): seq<VelRule>
  decreases |xs|
{
  if |xs| == 0 then []
  else [VelRule(SafeIntOr0(Field(xs[0], "window_seconds")),
                SafeIntOr0(Field(xs[0], "max_count")))] +
       MapVel(xs[1..])
}
function {:opaque} EntryOf(e: Val): Entry
{
  Entry(StrOrEmpty(NormalizeAddress(Field(e, "from"))),
        StrOrEmpty(NormalizeAddress(Field(e, "to"))),
        StrOrEmpty(NormalizeAddress(Field(e, "token"))),
        StrOrEmpty(NormalizeBytes32(Field(e, "nonce"))),
        StrOrEmpty(ToUint256(Field(e, "value"))),
        StrOrEmpty(ToUint256(Field(e, "validBefore"))),
        StripZeros(StrOrEmpty(ToUint256(Field(e, "chain_id")))),
        SafeIntOr0(Field(e, "signed_at")),
        if Field(e, "intent_ref").Str?
        then OSStr(Field(e, "intent_ref").s) else OSNull,
        if Field(e, "status").Str? then Field(e, "status").s else "")
}
function {:opaque} MapEntries(xs: seq<Val>): seq<Entry>
  decreases |xs|
{
  if |xs| == 0 then [] else [EntryOf(xs[0])] + MapEntries(xs[1..])
}
function {:opaque} IsAsciiStr(s: string): bool
  decreases |s|
{
  |s| == 0 || ((s[0] as int) <= 127 && IsAsciiStr(s[1..]))
}
function {:opaque} NumTextOk(t: string): bool
{
  if t == "NaN" || t == "Infinity" || t == "-Infinity" then true
  else if |t| == 0 || |t| > 32 then false
  else
    var s0 := if t[0] == '-' then t[1..] else t;
    var ip := ScanDigits(s0);
    var frac := if |ip.rest| > 0 && ip.rest[0] == '.'
                then ScanDigits(ip.rest[1..]) else Scan(0, ip.rest, 0);
    var hasExp := |frac.rest| > 0 && (frac.rest[0] == 'e' || frac.rest[0] == 'E');
    var expText := if !hasExp then ""
                   else if |frac.rest| > 1 &&
                           (frac.rest[1] == '-' || frac.rest[1] == '+')
                        then frac.rest[2..] else frac.rest[1..];
    var ep := ScanDigits(expText);
    ip.count > 0 &&
    (!(|ip.rest| > 0 && ip.rest[0] == '.') || frac.count > 0) &&
    (if hasExp then ep.count > 0 && ep.rest == "" && ep.val <= 400
     else frac.rest == "")
}
function {:opaque} KeyInPairs(pairs: seq<Pair>, k: string): bool
  decreases |pairs|
{
  |pairs| > 0 && (pairs[0].k == k || KeyInPairs(pairs[1..], k))
}
function {:opaque} UniqueKeys(pairs: seq<Pair>): bool
  decreases |pairs|
{
  |pairs| == 0 ||
  (!KeyInPairs(pairs[1..], pairs[0].k) && UniqueKeys(pairs[1..]))
}
function {:opaque} PairsCovered(pairs: seq<Pair>, fuel: nat): bool
  decreases fuel, |pairs| + 1
{
  |pairs| == 0 ||
  (|pairs[0].k| <= 512 && IsAsciiStr(pairs[0].k) &&
   ValCovered(pairs[0].v, fuel) && PairsCovered(pairs[1..], fuel))
}
function {:opaque} ItemsCovered(xs: seq<Val>, fuel: nat): bool
  decreases fuel, |xs| + 1
{
  |xs| == 0 || (ValCovered(xs[0], fuel) && ItemsCovered(xs[1..], fuel))
}
function {:opaque} ValCovered(v: Val, fuel: nat): bool
  decreases fuel, 0
{
  if fuel == 0 then false
  else if v.Missing? || v.Null? || v.Bool? then true
  else if v.Num? then NumTextOk(v.t)
  else if v.Str? then |v.s| <= 512 && IsAsciiStr(v.s)
  else if v.Big? then |v.t| <= 512 && IsAsciiStr(v.t)
  else if v.Sym? then |v.t| <= 512 && IsAsciiStr(v.t)
  else if v.Fn? then |v.t| <= 512 && IsAsciiStr(v.t)
  else if v.Arr? then ItemsCovered(v.items, fuel - 1)
  else UniqueKeys(v.pairs) && PairsCovered(v.pairs, fuel - 1)
}
function {:opaque} Covered(pp: Val): bool { ValCovered(pp, 33) }


// ---- Body validation ----
function {:opaque} BodyVChainEntries(xs: seq<Val>, i: int): seq<Refusal>
  decreases |xs|
{
  if |xs| == 0 then []
  else (if xs[0].Str? && ToUint256(xs[0]).OSStr? then []
        else [Refusal("BAD_CHAIN_ID",
                      "policy.allowed_chain_ids[" + IntStr(i) + "]",
                      "each allowed chain id must be a uint256 decimal string")]) +
       BodyVChainEntries(xs[1..], i + 1)
}
function {:opaque} BodyVAddrEntries(xs: seq<Val>, i: int,
                                   prefix: string,
                                   detail: string): seq<Refusal>
  decreases |xs|
{
  if |xs| == 0 then []
  else (if NormalizeAddress(xs[0]).OSStr? then []
        else [Refusal("BAD_ADDRESS", prefix + IntStr(i) + "]", detail)]) +
       BodyVAddrEntries(xs[1..], i + 1, prefix, detail)
}
function {:opaque} BodyVWindowEntries(xs: seq<Val>, i: int): seq<Refusal>
  decreases |xs|
{
  if |xs| == 0 then []
  else
    var w := xs[0];
    var at := "policy.window_caps[" + IntStr(i) + "]";
    (if !IsObj(w) ||
        |UnknownKeys(PairsOf(w), ["window_seconds", "cap"])| > 0
     then [Refusal("BAD_ENTRY", at,
                   "each window cap must be an object with exactly window_seconds and cap")]
     else
       (if IsSafeNonNeg(Field(w, "window_seconds")) &&
           SafeIntOr0(Field(w, "window_seconds")) > 0 then []
        else [Refusal("BAD_WINDOW", at + ".window_seconds",
                      "window_seconds must be a positive integer second count")]) +
       (if Field(w, "cap").Str? && ToUint256(Field(w, "cap")).OSStr?
        then []
        else [Refusal("BAD_AMOUNT", at + ".cap",
                      "cap must be a uint256 decimal string")])) +
    BodyVWindowEntries(xs[1..], i + 1)
}
function {:opaque} BodyVVelEntries(xs: seq<Val>, i: int): seq<Refusal>
  decreases |xs|
{
  if |xs| == 0 then []
  else
    var w := xs[0];
    var at := "policy.velocity[" + IntStr(i) + "]";
    (if !IsObj(w) ||
        |UnknownKeys(PairsOf(w), ["window_seconds", "max_count"])| > 0
     then [Refusal("BAD_ENTRY", at,
                   "each velocity rule must be an object with exactly window_seconds and max_count")]
     else
       (if IsSafeNonNeg(Field(w, "window_seconds")) &&
           SafeIntOr0(Field(w, "window_seconds")) > 0 then []
        else [Refusal("BAD_WINDOW", at + ".window_seconds",
                      "window_seconds must be a positive integer second count")]) +
       (if IsSafeNonNeg(Field(w, "max_count")) &&
           SafeIntOr0(Field(w, "max_count")) > 0 then []
        else [Refusal("BAD_COUNT", at + ".max_count",
                      "max_count must be a positive integer")])) +
    BodyVVelEntries(xs[1..], i + 1)
}
function {:opaque} BodyVLedgerEntries(xs: seq<Val>, i: int): seq<Refusal>
  decreases |xs|
{
  if |xs| == 0 then []
  else
    var e := xs[0];
    var at := "ledger[" + IntStr(i) + "]";
    (if !IsObj(e)
     then [Refusal("NOT_AN_OBJECT", at,
                   "each ledger entry must be an object")]
     else
       UnknownRefusals(UnknownKeys(PairsOf(e),
         ["from", "token", "chain_id", "nonce", "to", "value",
          "validBefore", "signed_at", "intent_ref", "status"]),
         at + ".") +
       (if NormalizeAddress(Field(e, "from")).OSStr? then []
        else [Refusal("BAD_ADDRESS", at + ".from",
                      "entry from must be a 20-byte hex address")]) +
       (if NormalizeAddress(Field(e, "to")).OSStr? then []
        else [Refusal("BAD_ADDRESS", at + ".to",
                      "entry to must be a 20-byte hex address")]) +
       (if NormalizeAddress(Field(e, "token")).OSStr? then []
        else [Refusal("BAD_ADDRESS", at + ".token",
                      "entry token must be a 20-byte hex address")]) +
       (if NormalizeBytes32(Field(e, "nonce")).OSStr? then []
        else [Refusal("BAD_NONCE", at + ".nonce",
                      "entry nonce must be a 32-byte hex value")]) +
       (if ToUint256(Field(e, "value")).OSStr? then []
        else [Refusal("BAD_AMOUNT", at + ".value",
                      "entry value must be a uint256 decimal string")]) +
       (if ToUint256(Field(e, "validBefore")).OSStr? then []
        else [Refusal("BAD_AMOUNT", at + ".validBefore",
                      "entry validBefore must be a uint256 decimal string")]) +
       (if ToUint256(Field(e, "chain_id")).OSStr? then []
        else [Refusal("BAD_CHAIN_ID", at + ".chain_id",
                      "entry chain_id must be a uint256 decimal string")]) +
       (if IsSafeNonNeg(Field(e, "signed_at")) then []
        else [Refusal("BAD_CLOCK", at + ".signed_at",
                      "entry signed_at must be a non-negative integer epoch second")]) +
       (if Field(e, "status").Str? &&
           (Field(e, "status").s == "signed" ||
            Field(e, "status").s == "settled" ||
            Field(e, "status").s == "canceled") then []
        else [Refusal("BAD_STATUS", at + ".status",
                      "entry status must be signed, settled or canceled")]) +
       (if Field(e, "intent_ref").Missing? ||
           IsText(Field(e, "intent_ref"), 128) then []
        else [Refusal("BAD_TEXT", at + ".intent_ref",
                      "entry intent_ref must be a 1 to 128 character string without control characters when present")])) +
    BodyVLedgerEntries(xs[1..], i + 1)
}
function {:opaque} BodyVAuth(pp: Val): seq<Refusal>
{
  var a := Field(pp, "authorization");
  if a.Missing?
  then [Refusal("MISSING_OBJECT", "authorization",
                "the authorization under decision is required")]
  else if !IsObj(a)
  then [Refusal("NOT_AN_OBJECT", "authorization",
                "authorization must be an object")]
  else
    UnknownRefusals(UnknownKeys(PairsOf(a),
      ["variant", "from", "to", "value", "validAfter", "validBefore",
       "nonce", "authorization_intent_ref"]), "authorization.") +
    (if Field(a, "variant").Missing?
     then [Refusal("MISSING_FIELD", "authorization.variant",
                   "variant is required and must be transfer or receive")]
     else if Field(a, "variant").Str? &&
             (Field(a, "variant").s == "transfer" ||
              Field(a, "variant").s == "receive") then []
     else [Refusal("BAD_VARIANT", "authorization.variant",
                   "variant must be transfer or receive")]) +
    (if Field(a, "authorization_intent_ref").Missing? ||
        IsText(Field(a, "authorization_intent_ref"), 128) then []
     else [Refusal("BAD_TEXT", "authorization.authorization_intent_ref",
                   "authorization_intent_ref must be a 1 to 128 character string without control characters when present")])
}
function {:opaque} BodyVDomain(pp: Val): seq<Refusal>
{
  var d := Field(pp, "domain");
  if d.Missing? then []
  else if !IsObj(d)
  then [Refusal("NOT_AN_OBJECT", "domain",
                "domain must be an object when present")]
  else
    UnknownRefusals(UnknownKeys(PairsOf(d),
      ["name", "version", "chain_id", "verifying_contract"]), "domain.") +
    (if Field(d, "name").Missing? || IsText(Field(d, "name"), 128)
     then []
     else [Refusal("BAD_TEXT", "domain.name",
                   "domain.name must be a 1 to 128 character string without control characters when present")]) +
    (if Field(d, "version").Missing? || IsText(Field(d, "version"), 128)
     then []
     else [Refusal("BAD_TEXT", "domain.version",
                   "domain.version must be a 1 to 128 character string without control characters when present")]) +
    (if Field(d, "chain_id").Missing? ||
        ToUint256(Field(d, "chain_id")).OSStr? then []
     else [Refusal("BAD_CHAIN_ID", "domain.chain_id",
                   "domain.chain_id must be a uint256 decimal string when present")]) +
    (if Field(d, "verifying_contract").Missing? ||
        NormalizeAddress(Field(d, "verifying_contract")).OSStr? then []
     else [Refusal("BAD_ADDRESS", "domain.verifying_contract",
                   "domain.verifying_contract must be a 20-byte hex address when present")])
}
function {:opaque} BodyVPayeeList(p: Val, name: string): seq<Refusal>
{
  var v := Field(p, name);
  (if v.Missing? || (v.Arr? && |v.items| <= 64) then []
   else [Refusal("BOUND_EXCEEDED", "policy." + name,
                 name + " must be a list of at most 64 payee addresses")]) +
  (if v.Arr?
   then BodyVAddrEntries(TakeFirst(v.items, 64), 0,
                        "policy." + name + "[",
                        "each payee must be a 20-byte hex address")
   else [])
}
function {:opaque} BodyVThreshold(p: Val, name: string): seq<Refusal>
{
  var v := Field(p, name);
  if v.Missing? || (IsSafeNonNeg(v) && SafeIntOr0(v) > 0) then []
  else [Refusal("BAD_WINDOW", "policy." + name,
                name + " must be a positive integer second count when present")]
}
function {:opaque} BodyVPolicy(pp: Val): seq<Refusal>
{
  var p := Field(pp, "policy");
  if p.Missing? then []
  else if !IsObj(p)
  then [Refusal("NOT_AN_OBJECT", "policy",
                "policy must be an object when present")]
  else
    UnknownRefusals(UnknownKeys(PairsOf(p),
      ["agent_address", "allowed_chain_ids", "allowed_tokens",
       "payee_allowlist", "payee_denylist", "per_tx_cap",
       "window_caps", "velocity", "max_validity_seconds",
       "max_future_start_seconds", "duplicate_window_seconds",
       "duplicate_requires_distinct_intent_ref",
       "require_receive_for"]), "policy.") +
    (if Field(p, "agent_address").Missing? ||
        NormalizeAddress(Field(p, "agent_address")).OSStr? then []
     else [Refusal("BAD_ADDRESS", "policy.agent_address",
                   "policy.agent_address must be a 20-byte hex address when present")]) +
    (if Field(p, "allowed_chain_ids").Missing? ||
        (Field(p, "allowed_chain_ids").Arr? &&
         |Field(p, "allowed_chain_ids").items| <= 16) then []
     else [Refusal("BOUND_EXCEEDED", "policy.allowed_chain_ids",
                   "allowed_chain_ids must be a list of at most 16 uint256 decimal strings")]) +
    (if Field(p, "allowed_chain_ids").Arr?
     then BodyVChainEntries(TakeFirst(Field(p, "allowed_chain_ids").items, 16), 0)
     else []) +
    (if Field(p, "allowed_tokens").Missing? ||
        (Field(p, "allowed_tokens").Arr? &&
         |Field(p, "allowed_tokens").items| <= 16) then []
     else [Refusal("BOUND_EXCEEDED", "policy.allowed_tokens",
                   "allowed_tokens must be a list of at most 16 token contract addresses")]) +
    (if Field(p, "allowed_tokens").Arr?
     then BodyVAddrEntries(TakeFirst(Field(p, "allowed_tokens").items, 16), 0,
                          "policy.allowed_tokens[",
                          "each allowed token must be a 20-byte hex address")
     else []) +
    BodyVPayeeList(p, "payee_allowlist") +
    BodyVPayeeList(p, "payee_denylist") +
    BodyVPayeeList(p, "require_receive_for") +
    (if Field(p, "per_tx_cap").Missing? ||
        ToUint256(Field(p, "per_tx_cap")).OSStr? then []
     else [Refusal("BAD_AMOUNT", "policy.per_tx_cap",
                   "per_tx_cap must be a uint256 decimal string when present")]) +
    (if Field(p, "window_caps").Missing? ||
        (Field(p, "window_caps").Arr? &&
         |Field(p, "window_caps").items| <= 16) then []
     else [Refusal("BOUND_EXCEEDED", "policy.window_caps",
                   "window_caps must be a list of at most 16 window cap entries")]) +
    (if Field(p, "window_caps").Arr?
     then BodyVWindowEntries(TakeFirst(Field(p, "window_caps").items, 16), 0)
     else []) +
    (if Field(p, "velocity").Missing? ||
        (Field(p, "velocity").Arr? &&
         |Field(p, "velocity").items| <= 16) then []
     else [Refusal("BOUND_EXCEEDED", "policy.velocity",
                   "velocity must be a list of at most 16 velocity rules")]) +
    (if Field(p, "velocity").Arr?
     then BodyVVelEntries(TakeFirst(Field(p, "velocity").items, 16), 0)
     else []) +
    BodyVThreshold(p, "max_validity_seconds") +
    BodyVThreshold(p, "max_future_start_seconds") +
    BodyVThreshold(p, "duplicate_window_seconds") +
    (if Field(p, "duplicate_requires_distinct_intent_ref").Missing? ||
        Field(p, "duplicate_requires_distinct_intent_ref").Bool? then []
     else [Refusal("NOT_BOOLEAN",
                   "policy.duplicate_requires_distinct_intent_ref",
                   "must be true or false when present")])
}
function {:opaque} BodyVLedger(pp: Val): seq<Refusal>
{
  var l := Field(pp, "ledger");
  if l.Missing? then []
  else if !l.Arr?
  then [Refusal("NOT_AN_ARRAY", "ledger",
                "ledger must be an array when present")]
  else
    (if |l.items| > 256
     then [Refusal("BOUND_EXCEEDED", "ledger",
                   "the ledger carries at most 256 entries")]
     else []) +
    BodyVLedgerEntries(TakeFirst(l.items, 256), 0)
}
function {:opaque} BodyValidate(pp: Val): seq<Refusal>
{
  if !IsObj(pp)
  then [Refusal("NOT_AN_OBJECT", "policy_parameters",
                "policy_parameters must be an object")]
  else
    UnknownRefusals(UnknownKeys(PairsOf(pp),
      ["authorization", "domain", "policy", "ledger", "now_unix"]), "") +
    (if Field(pp, "now_unix").Missing? ||
        IsSafeNonNeg(Field(pp, "now_unix")) then []
     else [Refusal("BAD_CLOCK", "now_unix",
                   "now_unix must be a non-negative integer epoch second")]) +
    BodyVAuth(pp) + BodyVDomain(pp) + BodyVPolicy(pp) + BodyVLedger(pp)
}
function {:opaque} BodyCtxOf(pp: Val): Ctx
{
  var a := Field(pp, "authorization");
  var d := Field(pp, "domain");
  var p := Field(pp, "policy");
  var hasClock := IsSafeNonNeg(Field(pp, "now_unix"));
  var nowInt := SafeIntOr0(Field(pp, "now_unix"));
  Ctx(
    if Field(a, "variant").Str? &&
       (Field(a, "variant").s == "transfer" ||
        Field(a, "variant").s == "receive")
    then OSStr(Field(a, "variant").s) else OSNull,
    NormalizeAddress(Field(a, "from")),
    NormalizeAddress(Field(a, "to")),
    ToUint256(Field(a, "value")),
    ToUint256(Field(a, "validAfter")),
    ToUint256(Field(a, "validBefore")),
    NormalizeBytes32(Field(a, "nonce")),
    if Field(d, "name").Str? && IsText(Field(d, "name"), 128)
    then OSStr(Field(d, "name").s) else OSNull,
    if Field(d, "version").Str? && IsText(Field(d, "version"), 128)
    then OSStr(Field(d, "version").s) else OSNull,
    if Field(d, "chain_id").Missing? then OSNull
    else ToUint256(Field(d, "chain_id")),
    if Field(d, "verifying_contract").Missing? then OSNull
    else NormalizeAddress(Field(d, "verifying_contract")),
    if Field(p, "agent_address").Missing? then OSNull
    else NormalizeAddress(Field(p, "agent_address")),
    Field(p, "allowed_chain_ids").Arr?,
    MapCanon(ItemsOf(Field(p, "allowed_chain_ids"))),
    Field(p, "allowed_tokens").Arr?,
    MapAddr(ItemsOf(Field(p, "allowed_tokens"))),
    Field(p, "payee_allowlist").Arr?,
    MapAddr(ItemsOf(Field(p, "payee_allowlist"))),
    Field(p, "payee_denylist").Arr?,
    MapAddr(ItemsOf(Field(p, "payee_denylist"))),
    Field(p, "require_receive_for").Arr?,
    MapAddr(ItemsOf(Field(p, "require_receive_for"))),
    if Field(p, "per_tx_cap").Missing? then OSNull
    else ToUint256(Field(p, "per_tx_cap")),
    Field(p, "window_caps").Arr?,
    MapWindowCaps(ItemsOf(Field(p, "window_caps"))),
    Field(p, "velocity").Arr?,
    MapVel(ItemsOf(Field(p, "velocity"))),
    SafeIntOf(Field(p, "max_validity_seconds")),
    SafeIntOf(Field(p, "max_future_start_seconds")),
    SafeIntOf(Field(p, "duplicate_window_seconds")),
    if Field(p, "duplicate_requires_distinct_intent_ref").Bool?
    then OBVal(Field(p, "duplicate_requires_distinct_intent_ref").b)
    else OBNull,
    MapEntries(ItemsOf(Field(pp, "ledger"))),
    hasClock, nowInt,
    if hasClock then OSStr(IntStr(nowInt)) else OSNull,
    if Field(a, "authorization_intent_ref").Str?
    then OSStr(Field(a, "authorization_intent_ref").s) else OSNull,
    if hasClock && Field(pp, "now_unix").Num? &&
       Field(pp, "now_unix").t == "-0"
    then "-0" else IntStr(nowInt))
}

// ---- Spec validation ----
function {:opaque} SpecVChainEntries(xs: seq<Val>, i: int): seq<Refusal>
  decreases |xs|
{
  if |xs| == 0 then []
  else (if xs[0].Str? && ToUint256(xs[0]).OSStr? then []
        else [Refusal("BAD_CHAIN_ID",
                      "policy.allowed_chain_ids[" + IntStr(i) + "]",
                      "each allowed chain id must be a uint256 decimal string")]) +
       SpecVChainEntries(xs[1..], i + 1)
}
function {:opaque} SpecVAddrEntries(xs: seq<Val>, i: int,
                                   prefix: string,
                                   detail: string): seq<Refusal>
  decreases |xs|
{
  if |xs| == 0 then []
  else (if NormalizeAddress(xs[0]).OSStr? then []
        else [Refusal("BAD_ADDRESS", prefix + IntStr(i) + "]", detail)]) +
       SpecVAddrEntries(xs[1..], i + 1, prefix, detail)
}
function {:opaque} SpecVWindowEntries(xs: seq<Val>, i: int): seq<Refusal>
  decreases |xs|
{
  if |xs| == 0 then []
  else
    var w := xs[0];
    var at := "policy.window_caps[" + IntStr(i) + "]";
    (if !IsObj(w) ||
        |UnknownKeys(PairsOf(w), ["window_seconds", "cap"])| > 0
     then [Refusal("BAD_ENTRY", at,
                   "each window cap must be an object with exactly window_seconds and cap")]
     else
       (if IsSafeNonNeg(Field(w, "window_seconds")) &&
           SafeIntOr0(Field(w, "window_seconds")) > 0 then []
        else [Refusal("BAD_WINDOW", at + ".window_seconds",
                      "window_seconds must be a positive integer second count")]) +
       (if Field(w, "cap").Str? && ToUint256(Field(w, "cap")).OSStr?
        then []
        else [Refusal("BAD_AMOUNT", at + ".cap",
                      "cap must be a uint256 decimal string")])) +
    SpecVWindowEntries(xs[1..], i + 1)
}
function {:opaque} SpecVVelEntries(xs: seq<Val>, i: int): seq<Refusal>
  decreases |xs|
{
  if |xs| == 0 then []
  else
    var w := xs[0];
    var at := "policy.velocity[" + IntStr(i) + "]";
    (if !IsObj(w) ||
        |UnknownKeys(PairsOf(w), ["window_seconds", "max_count"])| > 0
     then [Refusal("BAD_ENTRY", at,
                   "each velocity rule must be an object with exactly window_seconds and max_count")]
     else
       (if IsSafeNonNeg(Field(w, "window_seconds")) &&
           SafeIntOr0(Field(w, "window_seconds")) > 0 then []
        else [Refusal("BAD_WINDOW", at + ".window_seconds",
                      "window_seconds must be a positive integer second count")]) +
       (if IsSafeNonNeg(Field(w, "max_count")) &&
           SafeIntOr0(Field(w, "max_count")) > 0 then []
        else [Refusal("BAD_COUNT", at + ".max_count",
                      "max_count must be a positive integer")])) +
    SpecVVelEntries(xs[1..], i + 1)
}
function {:opaque} SpecVLedgerEntries(xs: seq<Val>, i: int): seq<Refusal>
  decreases |xs|
{
  if |xs| == 0 then []
  else
    var e := xs[0];
    var at := "ledger[" + IntStr(i) + "]";
    (if !IsObj(e)
     then [Refusal("NOT_AN_OBJECT", at,
                   "each ledger entry must be an object")]
     else
       UnknownRefusals(UnknownKeys(PairsOf(e),
         ["from", "token", "chain_id", "nonce", "to", "value",
          "validBefore", "signed_at", "intent_ref", "status"]),
         at + ".") +
       (if NormalizeAddress(Field(e, "from")).OSStr? then []
        else [Refusal("BAD_ADDRESS", at + ".from",
                      "entry from must be a 20-byte hex address")]) +
       (if NormalizeAddress(Field(e, "to")).OSStr? then []
        else [Refusal("BAD_ADDRESS", at + ".to",
                      "entry to must be a 20-byte hex address")]) +
       (if NormalizeAddress(Field(e, "token")).OSStr? then []
        else [Refusal("BAD_ADDRESS", at + ".token",
                      "entry token must be a 20-byte hex address")]) +
       (if NormalizeBytes32(Field(e, "nonce")).OSStr? then []
        else [Refusal("BAD_NONCE", at + ".nonce",
                      "entry nonce must be a 32-byte hex value")]) +
       (if ToUint256(Field(e, "value")).OSStr? then []
        else [Refusal("BAD_AMOUNT", at + ".value",
                      "entry value must be a uint256 decimal string")]) +
       (if ToUint256(Field(e, "validBefore")).OSStr? then []
        else [Refusal("BAD_AMOUNT", at + ".validBefore",
                      "entry validBefore must be a uint256 decimal string")]) +
       (if ToUint256(Field(e, "chain_id")).OSStr? then []
        else [Refusal("BAD_CHAIN_ID", at + ".chain_id",
                      "entry chain_id must be a uint256 decimal string")]) +
       (if IsSafeNonNeg(Field(e, "signed_at")) then []
        else [Refusal("BAD_CLOCK", at + ".signed_at",
                      "entry signed_at must be a non-negative integer epoch second")]) +
       (if Field(e, "status").Str? &&
           (Field(e, "status").s == "signed" ||
            Field(e, "status").s == "settled" ||
            Field(e, "status").s == "canceled") then []
        else [Refusal("BAD_STATUS", at + ".status",
                      "entry status must be signed, settled or canceled")]) +
       (if Field(e, "intent_ref").Missing? ||
           IsText(Field(e, "intent_ref"), 128) then []
        else [Refusal("BAD_TEXT", at + ".intent_ref",
                      "entry intent_ref must be a 1 to 128 character string without control characters when present")])) +
    SpecVLedgerEntries(xs[1..], i + 1)
}
function {:opaque} SpecVAuth(pp: Val): seq<Refusal>
{
  var a := Field(pp, "authorization");
  if a.Missing?
  then [Refusal("MISSING_OBJECT", "authorization",
                "the authorization under decision is required")]
  else if !IsObj(a)
  then [Refusal("NOT_AN_OBJECT", "authorization",
                "authorization must be an object")]
  else
    UnknownRefusals(UnknownKeys(PairsOf(a),
      ["variant", "from", "to", "value", "validAfter", "validBefore",
       "nonce", "authorization_intent_ref"]), "authorization.") +
    (if Field(a, "variant").Missing?
     then [Refusal("MISSING_FIELD", "authorization.variant",
                   "variant is required and must be transfer or receive")]
     else if Field(a, "variant").Str? &&
             (Field(a, "variant").s == "transfer" ||
              Field(a, "variant").s == "receive") then []
     else [Refusal("BAD_VARIANT", "authorization.variant",
                   "variant must be transfer or receive")]) +
    (if Field(a, "authorization_intent_ref").Missing? ||
        IsText(Field(a, "authorization_intent_ref"), 128) then []
     else [Refusal("BAD_TEXT", "authorization.authorization_intent_ref",
                   "authorization_intent_ref must be a 1 to 128 character string without control characters when present")])
}
function {:opaque} SpecVDomain(pp: Val): seq<Refusal>
{
  var d := Field(pp, "domain");
  if d.Missing? then []
  else if !IsObj(d)
  then [Refusal("NOT_AN_OBJECT", "domain",
                "domain must be an object when present")]
  else
    UnknownRefusals(UnknownKeys(PairsOf(d),
      ["name", "version", "chain_id", "verifying_contract"]), "domain.") +
    (if Field(d, "name").Missing? || IsText(Field(d, "name"), 128)
     then []
     else [Refusal("BAD_TEXT", "domain.name",
                   "domain.name must be a 1 to 128 character string without control characters when present")]) +
    (if Field(d, "version").Missing? || IsText(Field(d, "version"), 128)
     then []
     else [Refusal("BAD_TEXT", "domain.version",
                   "domain.version must be a 1 to 128 character string without control characters when present")]) +
    (if Field(d, "chain_id").Missing? ||
        ToUint256(Field(d, "chain_id")).OSStr? then []
     else [Refusal("BAD_CHAIN_ID", "domain.chain_id",
                   "domain.chain_id must be a uint256 decimal string when present")]) +
    (if Field(d, "verifying_contract").Missing? ||
        NormalizeAddress(Field(d, "verifying_contract")).OSStr? then []
     else [Refusal("BAD_ADDRESS", "domain.verifying_contract",
                   "domain.verifying_contract must be a 20-byte hex address when present")])
}
function {:opaque} SpecVPayeeList(p: Val, name: string): seq<Refusal>
{
  var v := Field(p, name);
  (if v.Missing? || (v.Arr? && |v.items| <= 64) then []
   else [Refusal("BOUND_EXCEEDED", "policy." + name,
                 name + " must be a list of at most 64 payee addresses")]) +
  (if v.Arr?
   then SpecVAddrEntries(TakeFirst(v.items, 64), 0,
                        "policy." + name + "[",
                        "each payee must be a 20-byte hex address")
   else [])
}
function {:opaque} SpecVThreshold(p: Val, name: string): seq<Refusal>
{
  var v := Field(p, name);
  if v.Missing? || (IsSafeNonNeg(v) && SafeIntOr0(v) > 0) then []
  else [Refusal("BAD_WINDOW", "policy." + name,
                name + " must be a positive integer second count when present")]
}
function {:opaque} SpecVPolicy(pp: Val): seq<Refusal>
{
  var p := Field(pp, "policy");
  if p.Missing? then []
  else if !IsObj(p)
  then [Refusal("NOT_AN_OBJECT", "policy",
                "policy must be an object when present")]
  else
    UnknownRefusals(UnknownKeys(PairsOf(p),
      ["agent_address", "allowed_chain_ids", "allowed_tokens",
       "payee_allowlist", "payee_denylist", "per_tx_cap",
       "window_caps", "velocity", "max_validity_seconds",
       "max_future_start_seconds", "duplicate_window_seconds",
       "duplicate_requires_distinct_intent_ref",
       "require_receive_for"]), "policy.") +
    (if Field(p, "agent_address").Missing? ||
        NormalizeAddress(Field(p, "agent_address")).OSStr? then []
     else [Refusal("BAD_ADDRESS", "policy.agent_address",
                   "policy.agent_address must be a 20-byte hex address when present")]) +
    (if Field(p, "allowed_chain_ids").Missing? ||
        (Field(p, "allowed_chain_ids").Arr? &&
         |Field(p, "allowed_chain_ids").items| <= 16) then []
     else [Refusal("BOUND_EXCEEDED", "policy.allowed_chain_ids",
                   "allowed_chain_ids must be a list of at most 16 uint256 decimal strings")]) +
    (if Field(p, "allowed_chain_ids").Arr?
     then SpecVChainEntries(TakeFirst(Field(p, "allowed_chain_ids").items, 16), 0)
     else []) +
    (if Field(p, "allowed_tokens").Missing? ||
        (Field(p, "allowed_tokens").Arr? &&
         |Field(p, "allowed_tokens").items| <= 16) then []
     else [Refusal("BOUND_EXCEEDED", "policy.allowed_tokens",
                   "allowed_tokens must be a list of at most 16 token contract addresses")]) +
    (if Field(p, "allowed_tokens").Arr?
     then SpecVAddrEntries(TakeFirst(Field(p, "allowed_tokens").items, 16), 0,
                          "policy.allowed_tokens[",
                          "each allowed token must be a 20-byte hex address")
     else []) +
    SpecVPayeeList(p, "payee_allowlist") +
    SpecVPayeeList(p, "payee_denylist") +
    SpecVPayeeList(p, "require_receive_for") +
    (if Field(p, "per_tx_cap").Missing? ||
        ToUint256(Field(p, "per_tx_cap")).OSStr? then []
     else [Refusal("BAD_AMOUNT", "policy.per_tx_cap",
                   "per_tx_cap must be a uint256 decimal string when present")]) +
    (if Field(p, "window_caps").Missing? ||
        (Field(p, "window_caps").Arr? &&
         |Field(p, "window_caps").items| <= 16) then []
     else [Refusal("BOUND_EXCEEDED", "policy.window_caps",
                   "window_caps must be a list of at most 16 window cap entries")]) +
    (if Field(p, "window_caps").Arr?
     then SpecVWindowEntries(TakeFirst(Field(p, "window_caps").items, 16), 0)
     else []) +
    (if Field(p, "velocity").Missing? ||
        (Field(p, "velocity").Arr? &&
         |Field(p, "velocity").items| <= 16) then []
     else [Refusal("BOUND_EXCEEDED", "policy.velocity",
                   "velocity must be a list of at most 16 velocity rules")]) +
    (if Field(p, "velocity").Arr?
     then SpecVVelEntries(TakeFirst(Field(p, "velocity").items, 16), 0)
     else []) +
    SpecVThreshold(p, "max_validity_seconds") +
    SpecVThreshold(p, "max_future_start_seconds") +
    SpecVThreshold(p, "duplicate_window_seconds") +
    (if Field(p, "duplicate_requires_distinct_intent_ref").Missing? ||
        Field(p, "duplicate_requires_distinct_intent_ref").Bool? then []
     else [Refusal("NOT_BOOLEAN",
                   "policy.duplicate_requires_distinct_intent_ref",
                   "must be true or false when present")])
}
function {:opaque} SpecVLedger(pp: Val): seq<Refusal>
{
  var l := Field(pp, "ledger");
  if l.Missing? then []
  else if !l.Arr?
  then [Refusal("NOT_AN_ARRAY", "ledger",
                "ledger must be an array when present")]
  else
    (if |l.items| > 256
     then [Refusal("BOUND_EXCEEDED", "ledger",
                   "the ledger carries at most 256 entries")]
     else []) +
    SpecVLedgerEntries(TakeFirst(l.items, 256), 0)
}
function {:opaque} SpecValidate(pp: Val): seq<Refusal>
{
  if !IsObj(pp)
  then [Refusal("NOT_AN_OBJECT", "policy_parameters",
                "policy_parameters must be an object")]
  else
    UnknownRefusals(UnknownKeys(PairsOf(pp),
      ["authorization", "domain", "policy", "ledger", "now_unix"]), "") +
    (if Field(pp, "now_unix").Missing? ||
        IsSafeNonNeg(Field(pp, "now_unix")) then []
     else [Refusal("BAD_CLOCK", "now_unix",
                   "now_unix must be a non-negative integer epoch second")]) +
    SpecVAuth(pp) + SpecVDomain(pp) + SpecVPolicy(pp) + SpecVLedger(pp)
}
function {:opaque} SpecCtxOf(pp: Val): Ctx
{
  var a := Field(pp, "authorization");
  var d := Field(pp, "domain");
  var p := Field(pp, "policy");
  var hasClock := IsSafeNonNeg(Field(pp, "now_unix"));
  var nowInt := SafeIntOr0(Field(pp, "now_unix"));
  Ctx(
    if Field(a, "variant").Str? &&
       (Field(a, "variant").s == "transfer" ||
        Field(a, "variant").s == "receive")
    then OSStr(Field(a, "variant").s) else OSNull,
    NormalizeAddress(Field(a, "from")),
    NormalizeAddress(Field(a, "to")),
    ToUint256(Field(a, "value")),
    ToUint256(Field(a, "validAfter")),
    ToUint256(Field(a, "validBefore")),
    NormalizeBytes32(Field(a, "nonce")),
    if Field(d, "name").Str? && IsText(Field(d, "name"), 128)
    then OSStr(Field(d, "name").s) else OSNull,
    if Field(d, "version").Str? && IsText(Field(d, "version"), 128)
    then OSStr(Field(d, "version").s) else OSNull,
    if Field(d, "chain_id").Missing? then OSNull
    else ToUint256(Field(d, "chain_id")),
    if Field(d, "verifying_contract").Missing? then OSNull
    else NormalizeAddress(Field(d, "verifying_contract")),
    if Field(p, "agent_address").Missing? then OSNull
    else NormalizeAddress(Field(p, "agent_address")),
    Field(p, "allowed_chain_ids").Arr?,
    MapCanon(ItemsOf(Field(p, "allowed_chain_ids"))),
    Field(p, "allowed_tokens").Arr?,
    MapAddr(ItemsOf(Field(p, "allowed_tokens"))),
    Field(p, "payee_allowlist").Arr?,
    MapAddr(ItemsOf(Field(p, "payee_allowlist"))),
    Field(p, "payee_denylist").Arr?,
    MapAddr(ItemsOf(Field(p, "payee_denylist"))),
    Field(p, "require_receive_for").Arr?,
    MapAddr(ItemsOf(Field(p, "require_receive_for"))),
    if Field(p, "per_tx_cap").Missing? then OSNull
    else ToUint256(Field(p, "per_tx_cap")),
    Field(p, "window_caps").Arr?,
    MapWindowCaps(ItemsOf(Field(p, "window_caps"))),
    Field(p, "velocity").Arr?,
    MapVel(ItemsOf(Field(p, "velocity"))),
    SafeIntOf(Field(p, "max_validity_seconds")),
    SafeIntOf(Field(p, "max_future_start_seconds")),
    SafeIntOf(Field(p, "duplicate_window_seconds")),
    if Field(p, "duplicate_requires_distinct_intent_ref").Bool?
    then OBVal(Field(p, "duplicate_requires_distinct_intent_ref").b)
    else OBNull,
    MapEntries(ItemsOf(Field(pp, "ledger"))),
    hasClock, nowInt,
    if hasClock then OSStr(IntStr(nowInt)) else OSNull,
    if Field(a, "authorization_intent_ref").Str?
    then OSStr(Field(a, "authorization_intent_ref").s) else OSNull,
    if hasClock && Field(pp, "now_unix").Num? &&
       Field(pp, "now_unix").t == "-0"
    then "-0" else IntStr(nowInt))
}

// ---- Body rules ----
function {:opaque} BodyCountsIn(e: Entry, window: int, ctx: Ctx): bool
{
  if e.status == "settled"
  then e.signedAt > ctx.nowInt - window && e.signedAt <= ctx.nowInt
  else if e.status != "signed" || !ctx.nowStr.OSStr? then false
  else DecToInt(e.validBefore) > DecToInt(ctx.nowStr.s)
}
function {:opaque} BodyCountsDup(e: Entry, window: int, ctx: Ctx): bool
{
  if !(e.signedAt > ctx.nowInt - window && e.signedAt <= ctx.nowInt)
  then false
  else if e.status == "settled" then true
  else if e.status != "signed" || !ctx.nowStr.OSStr? then false
  else DecToInt(e.validBefore) > DecToInt(ctx.nowStr.s)
}
function {:opaque} BodySumCount(xs: seq<Entry>, window: int,
                               ctx: Ctx): int
  decreases |xs|
{
  if |xs| == 0 then 0
  else (if BodyCountsIn(xs[0], window, ctx)
        then DecToInt(xs[0].value) else 0) +
       BodySumCount(xs[1..], window, ctx)
}
function {:opaque} BodyCountCount(xs: seq<Entry>, window: int,
                                 ctx: Ctx): int
  decreases |xs|
{
  if |xs| == 0 then 0
  else (if BodyCountsIn(xs[0], window, ctx) then 1 else 0) +
       BodyCountCount(xs[1..], window, ctx)
}
function {:opaque} BodyRule1(ctx: Ctx): RuleRes
{
  var bad :=
    (if !ctx.aFrom.OSStr?
     then ["from is absent or not a 20-byte hex address"]
     else if ctx.aFrom.s ==
             "0x0000000000000000000000000000000000000000"
     then ["from is the zero address"] else []) +
    (if !ctx.aTo.OSStr?
     then ["to is absent or not a 20-byte hex address"] else []) +
    (if !ctx.aValue.OSStr?
     then ["value is absent or not a uint256 decimal string"] else []) +
    (if !ctx.aAfter.OSStr?
     then ["validAfter is absent or not a uint256 decimal string"]
     else []) +
    (if !ctx.aBefore.OSStr?
     then ["validBefore is absent or not a uint256 decimal string"]
     else []);
  RuleRes(if |bad| > 0
          then [Reason("AUTH_FORMAT", 1, OSNull, JoinStrs(bad, "; "),
                       OSNull, Clause(1))]
          else [], [], [], false)
}
function {:opaque} BodyRule2(ctx: Ctx): RuleRes
{
  if !ctx.agent.OSStr?
  then RuleRes([], [], [NotEval(2, "SIGNER_MISMATCH",
                   "policy.agent_address is absent")], false)
  else if ctx.aFrom.OSStr?
  then RuleRes(if ctx.aFrom.s != ctx.agent.s
               then [Reason("SIGNER_MISMATCH", 2, OSNull, "authorization.from=" + ctx.aFrom.s,
                            OSStr("policy.agent_address=" + ctx.agent.s),
                            Clause(2))]
               else [], [], [], false)
  else RuleRes([], [], [NotEval(2, "SIGNER_MISMATCH",
                   "authorization.from is malformed (rule 1 lists it)")],
               false)
}
function {:opaque} BodyRule3(ctx: Ctx): RuleRes
{
  var chainHit := ctx.chainsPresent && ctx.dChain.OSStr? &&
                  !ContainsStr(ctx.chains, ctx.dChain.s);
  var tokenHit := ctx.tokensPresent && ctx.dToken.OSStr? &&
                  !ContainsStr(ctx.tokens, ctx.dToken.s);
  var ne :=
    (if !ctx.chainsPresent
     then [NotEval(3, "DOMAIN_NOT_ALLOWED",
                   "policy.allowed_chain_ids is absent")]
     else if !ctx.dChain.OSStr?
     then [NotEval(3, "DOMAIN_NOT_ALLOWED",
                   "domain.chain_id is absent")] else []) +
    (if !ctx.tokensPresent
     then [NotEval(3, "DOMAIN_NOT_ALLOWED",
                   "policy.allowed_tokens is absent")]
     else if !ctx.dToken.OSStr?
     then [NotEval(3, "DOMAIN_NOT_ALLOWED",
                   "domain.verifying_contract is absent")] else []);
  var obs :=
    (if chainHit
     then ["chain_id=" + StrOrEmpty(ctx.dChain) +
           " is not in allowed_chain_ids"] else []) +
    (if tokenHit
     then ["verifying_contract=" + StrOrEmpty(ctx.dToken) +
           " is not in allowed_tokens"] else []);
  RuleRes(if chainHit || tokenHit
          then [Reason("DOMAIN_NOT_ALLOWED", 3, OSNull,
                       JoinStrs(obs, "; "), OSNull, Clause(3))]
          else [], [], ne, false)
}
function {:opaque} BodyRule4(ctx: Ctx): RuleRes
{
  if !ctx.aNonce.OSStr?
  then RuleRes([Reason("NONCE_ZERO", 4, OSNull, "nonce is absent or not a 32-byte hex value",
                OSNull, Clause(4))], [], [], false)
  else if ctx.aNonce.s ==
          "0x0000000000000000000000000000000000000000000000000000000000000000"
  then RuleRes([Reason("NONCE_ZERO", 4, OSNull, "nonce is zero",
                       OSNull, Clause(4))], [], [], false)
  else RuleRes([], [], [], false)
}
function {:opaque} BodyHits5(xs: seq<Entry>, ctx: Ctx): seq<Ref>
  decreases |xs|
{
  if |xs| == 0 then []
  else (if xs[0].from == StrOrEmpty(ctx.aFrom) &&
           xs[0].token == StrOrEmpty(ctx.dToken) &&
           xs[0].chain == StrOrEmpty(ctx.dChain) &&
           xs[0].nonce == StrOrEmpty(ctx.aNonce)
        then [Ref(xs[0].nonce, xs[0].to, xs[0].value,
                  xs[0].validBefore, xs[0].status, xs[0].signedAt,
                  xs[0].intent)]
        else []) + BodyHits5(xs[1..], ctx)
}
function {:opaque} BodyAllIdent(xs: seq<Ref>, ctx: Ctx): bool
  decreases |xs|
{
  |xs| == 0 ||
  (xs[0].to == StrOrEmpty(ctx.aTo) && ctx.aTo.OSStr? &&
   xs[0].value == StrOrEmpty(ctx.aValue) && ctx.aValue.OSStr? &&
   xs[0].validBefore == StrOrEmpty(ctx.aBefore) &&
   ctx.aBefore.OSStr? && BodyAllIdent(xs[1..], ctx))
}
function {:opaque} BodyRule5(ctx: Ctx): RuleRes
{
  if ctx.aFrom.OSStr? && ctx.aNonce.OSStr? &&
     (!ctx.dToken.OSStr? || !ctx.dChain.OSStr?)
  then RuleRes([], [], [NotEval(5, "NONCE_REUSED",
                   "domain.verifying_contract or domain.chain_id is absent")],
               false)
  else if ctx.aFrom.OSStr? && ctx.aNonce.OSStr?
  then
    var hits := SortRefs(BodyHits5(ctx.ledger, ctx));
    RuleRes(if |hits| > 0
            then [Reason("NONCE_REUSED", 5,
                         OSStr(if BodyAllIdent(hits, ctx)
                               then "NONCE_REUSED_IDENTICAL"
                               else "NONCE_REUSED_FIELDS_DIFFER"),
                         JoinStrs(RefLabels(hits), "; "),
                         OSNull, Clause(5))]
            else [], [], [], true)
  else RuleRes([], [], [NotEval(5, "NONCE_REUSED",
                   "authorization from or nonce is malformed (rule 1 lists it)")],
               false)
}
function {:opaque} BodyRule6(ctx: Ctx): RuleRes
{
  if ctx.aAfter.OSStr? && ctx.aBefore.OSStr?
  then
    var deny :=
      (if DecToInt(ctx.aAfter.s) >= DecToInt(ctx.aBefore.s)
       then [Reason("WINDOW_INVALID", 6, OSNull, "validAfter=" + ctx.aAfter.s +
                    " validBefore=" + ctx.aBefore.s,
                    OSNull, Clause(6))] else []) +
      (if ctx.nowStr.OSStr? &&
          DecToInt(ctx.nowStr.s) <= DecToInt(ctx.aAfter.s)
       then [Reason("NOT_YET_VALID", 6, OSNull, "now=" + ctx.nowStr.s +
                    " validAfter=" + ctx.aAfter.s,
                    OSNull, Clause(6))] else []) +
      (if ctx.nowStr.OSStr? &&
          DecToInt(ctx.nowStr.s) >= DecToInt(ctx.aBefore.s)
       then [Reason("EXPIRED", 6, OSNull, "now=" + ctx.nowStr.s +
                    " validBefore=" + ctx.aBefore.s,
                    OSNull, Clause(6))] else []);
    RuleRes(deny, [],
            if ctx.nowStr.OSStr? then []
            else [NotEval(6, "NOT_YET_VALID", "now_unix is absent"),
                  NotEval(6, "EXPIRED", "now_unix is absent")], false)
  else RuleRes([], [], [NotEval(6, "WINDOW_INVALID",
                   "validAfter or validBefore is malformed (rule 1 lists it)")],
               false)
}
function {:opaque} BodyRule7(ctx: Ctx): RuleRes
{
  var deny1 :=
    if ctx.aAfter.OSStr? && ctx.aBefore.OSStr? &&
       DecToInt(ctx.aAfter.s) < DecToInt(ctx.aBefore.s) &&
       ctx.maxValidity.OIVal? &&
       DecToInt(ctx.aBefore.s) - DecToInt(ctx.aAfter.s) >
         ctx.maxValidity.n
    then [Reason("WINDOW_TOO_LONG", 7, OSNull, "window_length=" +
                   IntStr(DecToInt(ctx.aBefore.s) -
                            DecToInt(ctx.aAfter.s)),
                 OSStr("max_validity_seconds=" +
                       IntStr(ctx.maxValidity.n)), Clause(7))]
    else [];
  var ne1 :=
    if ctx.aAfter.OSStr? && ctx.aBefore.OSStr? &&
       DecToInt(ctx.aAfter.s) < DecToInt(ctx.aBefore.s)
    then if ctx.maxValidity.OIVal? then []
         else [NotEval(7, "WINDOW_TOO_LONG",
                       "policy.max_validity_seconds is absent")]
    else [NotEval(7, "WINDOW_TOO_LONG",
                  "the window is malformed or inverted (rules 1 and 6 list it)")];
  var deny2 :=
    if ctx.aAfter.OSStr? && ctx.nowStr.OSStr? &&
       ctx.maxFuture.OIVal? &&
       DecToInt(ctx.aAfter.s) >
         DecToInt(ctx.nowStr.s) + ctx.maxFuture.n
    then [Reason("START_TOO_FAR", 7, OSNull, "validAfter=" + ctx.aAfter.s +
                 " now=" + ctx.nowStr.s,
                 OSStr("max_future_start_seconds=" +
                       IntStr(ctx.maxFuture.n)), Clause(7))]
    else [];
  var ne2 :=
    if ctx.aAfter.OSStr? && ctx.nowStr.OSStr?
    then if ctx.maxFuture.OIVal? then []
         else [NotEval(7, "START_TOO_FAR",
                       "policy.max_future_start_seconds is absent")]
    else [NotEval(7, "START_TOO_FAR",
                  "validAfter is malformed (rule 1 lists it) or now_unix is absent")];
  RuleRes(deny1 + deny2, [], ne1 + ne2, false)
}
function {:opaque} BodyRule8(ctx: Ctx): RuleRes
{
  if !ctx.aTo.OSStr?
  then RuleRes([], [],
               [NotEval(8, "PAYEE_DENIED",
                        "authorization.to is malformed (rule 1 lists it)"),
                NotEval(8, "PAYEE_NOT_ALLOWED",
                        "authorization.to is malformed (rule 1 lists it)")],
               false)
  else
    var deny :=
      (if ctx.denyPresent && ContainsStr(ctx.denyList, ctx.aTo.s)
       then [Reason("PAYEE_DENIED", 8, OSNull, "to=" + ctx.aTo.s + " is on payee_denylist",
                    OSNull, Clause(8))] else []) +
      (if ctx.allowPresent && !ContainsStr(ctx.allow, ctx.aTo.s)
       then [Reason("PAYEE_NOT_ALLOWED", 8, OSNull, "to=" + ctx.aTo.s + " is not on payee_allowlist",
                    OSNull, Clause(8))] else []);
    var ne :=
      (if ctx.denyPresent then []
       else [NotEval(8, "PAYEE_DENIED",
                     "policy.payee_denylist is absent")]) +
      (if ctx.allowPresent then []
       else [NotEval(8, "PAYEE_NOT_ALLOWED",
                     "policy.payee_allowlist is absent, so the allowlist rule is NOT_EVALUATED")]);
    RuleRes(deny, [], ne, false)
}
function {:opaque} BodyRule9(ctx: Ctx): RuleRes
{
  if !ctx.recvPresent
  then RuleRes([], [], [NotEval(9, "VARIANT_REQUIRED_RECEIVE",
                   "policy.require_receive_for is absent")], false)
  else if !ctx.aTo.OSStr? || !ctx.variant.OSStr?
  then RuleRes([], [], [NotEval(9, "VARIANT_REQUIRED_RECEIVE",
                   "authorization to or variant is malformed (rule 1 lists it)")],
               false)
  else RuleRes(if ContainsStr(ctx.recv, ctx.aTo.s) &&
                  ctx.variant.s == "transfer"
               then [Reason("VARIANT_REQUIRED_RECEIVE", 9, OSNull, "to=" + ctx.aTo.s +
                            " requires the receive variant; variant=" +
                            ctx.variant.s, OSNull, Clause(9))]
               else [], [], [], false)
}
function {:opaque} BodyRule10(ctx: Ctx): RuleRes
{
  if !ctx.perTxCap.OSStr?
  then RuleRes([], [], [NotEval(10, "OVER_PER_TX_CAP",
                   "policy.per_tx_cap is absent")], false)
  else if !ctx.aValue.OSStr?
  then RuleRes([], [], [NotEval(10, "OVER_PER_TX_CAP",
                   "value is malformed (rule 1 lists it)")], false)
  else RuleRes([], if DecToInt(ctx.aValue.s) >
                      DecToInt(ctx.perTxCap.s)
                   then [Reason("OVER_PER_TX_CAP", 10, OSNull, "value=" + ctx.aValue.s,
                                OSStr("per_tx_cap=" + ctx.perTxCap.s),
                                Clause(10))]
                   else [], [], false)
}
function {:opaque} BodyCapsReasons(caps: seq<WindowCap>,
                                  ctx: Ctx): seq<Reason>
  decreases |caps|
{
  if |caps| == 0 then []
  else
    var used := BodySumCount(ctx.ledger, caps[0].window, ctx);
    var total := used + DecToInt(StrOrEmpty(ctx.aValue));
    (if total > DecToInt(caps[0].cap)
     then [Reason("OVER_WINDOW_CAP", 11, OSNull, "window_seconds=" + IntStr(caps[0].window) +
                  " used=" + IntStr(used) +
                  " with this value=" + IntStr(total),
                  OSStr("cap=" + caps[0].cap), Clause(11))]
     else []) + BodyCapsReasons(caps[1..], ctx)
}
function {:opaque} BodyRule11(ctx: Ctx): RuleRes
{
  if !ctx.capsPresent || |ctx.caps| == 0
  then RuleRes([], [], [NotEval(11, "OVER_WINDOW_CAP",
                   "policy.window_caps is absent or empty")], false)
  else if !ctx.aValue.OSStr?
  then RuleRes([], [], [NotEval(11, "OVER_WINDOW_CAP",
                   "value is malformed (rule 1 lists it)")], false)
  else if !ctx.nowStr.OSStr?
  then RuleRes([], [], [NotEval(11, "OVER_WINDOW_CAP",
                   "now_unix is absent")], false)
  else RuleRes([], BodyCapsReasons(ctx.caps, ctx), [], false)
}
function {:opaque} BodyVelReasons(vel: seq<VelRule>,
                                 ctx: Ctx): seq<Reason>
  decreases |vel|
{
  if |vel| == 0 then []
  else
    var count := BodyCountCount(ctx.ledger, vel[0].window, ctx);
    (if count + 1 > vel[0].maxCount
     then [Reason("OVER_VELOCITY", 12, OSNull, "count=" + IntStr(count) +
                  " in window_seconds=" + IntStr(vel[0].window) +
                  " plus this authorization",
                  OSStr("max_count=" + IntStr(vel[0].maxCount)),
                  Clause(12))]
     else []) + BodyVelReasons(vel[1..], ctx)
}
function {:opaque} BodyRule12(ctx: Ctx): RuleRes
{
  if !ctx.velPresent || |ctx.vel| == 0
  then RuleRes([], [], [NotEval(12, "OVER_VELOCITY",
                   "policy.velocity is absent or empty")], false)
  else if !ctx.nowStr.OSStr?
  then RuleRes([], [], [NotEval(12, "OVER_VELOCITY",
                   "now_unix is absent")], false)
  else RuleRes([], BodyVelReasons(ctx.vel, ctx), [], false)
}
function {:opaque} BodyHits13(xs: seq<Entry>, ctx: Ctx): seq<Ref>
  decreases |xs|
{
  if |xs| == 0 then []
  else (if xs[0].nonce != StrOrEmpty(ctx.aNonce) &&
           BodyCountsDup(xs[0], OptIntOr0(ctx.dupWindow), ctx) &&
           xs[0].to == StrOrEmpty(ctx.aTo) &&
           xs[0].value == StrOrEmpty(ctx.aValue) &&
           xs[0].token == StrOrEmpty(ctx.dToken) &&
           xs[0].chain == StrOrEmpty(ctx.dChain)
        then [Ref(xs[0].nonce, xs[0].to, xs[0].value,
                  xs[0].validBefore, xs[0].status, xs[0].signedAt,
                  xs[0].intent)]
        else []) + BodyHits13(xs[1..], ctx)
}
function {:opaque} BodyRule13(ctx: Ctx): RuleRes
{
  if !ctx.dupWindow.OIVal?
  then RuleRes([], [], [NotEval(13, "DUPLICATE_INTENT",
                   "policy.duplicate_window_seconds is absent, which rules the duplicate check NOT_EVALUATED")],
               false)
  else if !ctx.aValue.OSStr? || !ctx.aTo.OSStr? || !ctx.aNonce.OSStr?
  then RuleRes([], [], [NotEval(13, "DUPLICATE_INTENT",
                   "authorization to, value or nonce is malformed (rule 1 or 4 lists it)")],
               false)
  else if !ctx.nowStr.OSStr?
  then RuleRes([], [], [NotEval(13, "DUPLICATE_INTENT",
                   "now_unix is absent")], false)
  else if !ctx.dToken.OSStr? || !ctx.dChain.OSStr?
  then RuleRes([], [], [NotEval(13, "DUPLICATE_INTENT",
                   "domain.verifying_contract or domain.chain_id is absent")],
               false)
  else
    var hits := SortRefs(BodyHits13(ctx.ledger, ctx));
    RuleRes([], if |hits| > 0
                then [Reason("DUPLICATE_INTENT", 13, OSNull,
                             JoinStrs(RefLabels(hits), "; "),
                             OSStr("duplicate_window_seconds=" +
                                   IntStr(ctx.dupWindow.n)),
                             Clause(13))]
                else [], [], false)
}
function {:opaque} BodyHeadCaps(caps: seq<WindowCap>,
                               ctx: Ctx): seq<WCHead>
  decreases |caps|
{
  if |caps| == 0 then []
  else
    var used := BodySumCount(ctx.ledger, caps[0].window, ctx);
    [WCHead(caps[0].window, IntStr(used), caps[0].cap,
            if DecToInt(caps[0].cap) >= used
            then OSStr(IntStr(DecToInt(caps[0].cap) - used))
            else OSNull)] + BodyHeadCaps(caps[1..], ctx)
}
function {:opaque} BodyHeadVel(vel: seq<VelRule>,
                              ctx: Ctx): seq<VelHead>
  decreases |vel|
{
  if |vel| == 0 then []
  else [VelHead(vel[0].window,
                BodyCountCount(ctx.ledger, vel[0].window, ctx),
                vel[0].maxCount)] + BodyHeadVel(vel[1..], ctx)
}
function {:opaque} BodyHeadroomOf(ctx: Ctx): Headroom
{
  Headroom(
    if ctx.perTxCap.OSStr?
    then PerTx(true, ctx.perTxCap, ctx.aValue,
               if ctx.aValue.OSStr? &&
                  DecToInt(ctx.perTxCap.s) >= DecToInt(ctx.aValue.s)
               then OSStr(IntStr(DecToInt(ctx.perTxCap.s) -
                                   DecToInt(ctx.aValue.s)))
               else OSNull)
    else PerTx(false, OSNull, OSNull, OSNull),
    if ctx.capsPresent && ctx.nowStr.OSStr?
    then BodyHeadCaps(ctx.caps, ctx) else [],
    if ctx.velPresent && ctx.nowStr.OSStr?
    then BodyHeadVel(ctx.vel, ctx) else [])
}
function {:opaque} BodyOutstanding(xs: seq<Entry>, ctx: Ctx): int
  decreases |xs|
{
  if |xs| == 0 then 0
  else (if xs[0].status == "signed" && ctx.nowStr.OSStr? &&
           DecToInt(xs[0].validBefore) > DecToInt(ctx.nowStr.s)
        then DecToInt(xs[0].value) else 0) +
       BodyOutstanding(xs[1..], ctx)
}
function {:opaque} BodySettledSum(xs: seq<Entry>, ctx: Ctx): int
  decreases |xs|
{
  if |xs| == 0 then 0
  else (if xs[0].status == "settled" && ctx.dupWindow.OIVal? &&
           xs[0].signedAt > ctx.nowInt - ctx.dupWindow.n &&
           xs[0].signedAt <= ctx.nowInt
        then DecToInt(xs[0].value) else 0) +
       BodySettledSum(xs[1..], ctx)
}
function {:opaque} BodyExposureOf(ctx: Ctx): Exposure
{
  Exposure(if ctx.nowStr.OSStr?
           then OSStr(IntStr(BodyOutstanding(ctx.ledger, ctx)))
           else OSNull,
           if ctx.dupWindow.OIVal? && ctx.nowStr.OSStr?
           then OSStr(IntStr(BodySettledSum(ctx.ledger, ctx)))
           else OSNull)
}
function {:opaque} BodyHasDup(xs: seq<Reason>): bool
  decreases |xs|
{
  |xs| > 0 && (xs[0].code == "DUPLICATE_INTENT" || BodyHasDup(xs[1..]))
}

// ---- Spec rules ----
function {:opaque} SpecCountsIn(e: Entry, window: int, ctx: Ctx): bool
{
  if e.status == "settled"
  then e.signedAt > ctx.nowInt - window && e.signedAt <= ctx.nowInt
  else if e.status != "signed" || !ctx.nowStr.OSStr? then false
  else DecToInt(e.validBefore) > DecToInt(ctx.nowStr.s)
}
function {:opaque} SpecCountsDup(e: Entry, window: int, ctx: Ctx): bool
{
  if !(e.signedAt > ctx.nowInt - window && e.signedAt <= ctx.nowInt)
  then false
  else if e.status == "settled" then true
  else if e.status != "signed" || !ctx.nowStr.OSStr? then false
  else DecToInt(e.validBefore) > DecToInt(ctx.nowStr.s)
}
function {:opaque} SpecSumCount(xs: seq<Entry>, window: int,
                               ctx: Ctx): int
  decreases |xs|
{
  if |xs| == 0 then 0
  else (if SpecCountsIn(xs[0], window, ctx)
        then DecToInt(xs[0].value) else 0) +
       SpecSumCount(xs[1..], window, ctx)
}
function {:opaque} SpecCountCount(xs: seq<Entry>, window: int,
                                 ctx: Ctx): int
  decreases |xs|
{
  if |xs| == 0 then 0
  else (if SpecCountsIn(xs[0], window, ctx) then 1 else 0) +
       SpecCountCount(xs[1..], window, ctx)
}
function {:opaque} SpecRule1(ctx: Ctx): RuleRes
{
  var bad :=
    (if !ctx.aFrom.OSStr?
     then ["from is absent or not a 20-byte hex address"]
     else if ctx.aFrom.s ==
             "0x0000000000000000000000000000000000000000"
     then ["from is the zero address"] else []) +
    (if !ctx.aTo.OSStr?
     then ["to is absent or not a 20-byte hex address"] else []) +
    (if !ctx.aValue.OSStr?
     then ["value is absent or not a uint256 decimal string"] else []) +
    (if !ctx.aAfter.OSStr?
     then ["validAfter is absent or not a uint256 decimal string"]
     else []) +
    (if !ctx.aBefore.OSStr?
     then ["validBefore is absent or not a uint256 decimal string"]
     else []);
  RuleRes(if |bad| > 0
          then [Reason("AUTH_FORMAT", 1, OSNull, JoinStrs(bad, "; "),
                       OSNull, Clause(1))]
          else [], [], [], false)
}
function {:opaque} SpecRule2(ctx: Ctx): RuleRes
{
  if !ctx.agent.OSStr?
  then RuleRes([], [], [NotEval(2, "SIGNER_MISMATCH",
                   "policy.agent_address is absent")], false)
  else if ctx.aFrom.OSStr?
  then RuleRes(if ctx.aFrom.s != ctx.agent.s
               then [Reason("SIGNER_MISMATCH", 2, OSNull, "authorization.from=" + ctx.aFrom.s,
                            OSStr("policy.agent_address=" + ctx.agent.s),
                            Clause(2))]
               else [], [], [], false)
  else RuleRes([], [], [NotEval(2, "SIGNER_MISMATCH",
                   "authorization.from is malformed (rule 1 lists it)")],
               false)
}
function {:opaque} SpecRule3(ctx: Ctx): RuleRes
{
  var chainHit := ctx.chainsPresent && ctx.dChain.OSStr? &&
                  !ContainsStr(ctx.chains, ctx.dChain.s);
  var tokenHit := ctx.tokensPresent && ctx.dToken.OSStr? &&
                  !ContainsStr(ctx.tokens, ctx.dToken.s);
  var ne :=
    (if !ctx.chainsPresent
     then [NotEval(3, "DOMAIN_NOT_ALLOWED",
                   "policy.allowed_chain_ids is absent")]
     else if !ctx.dChain.OSStr?
     then [NotEval(3, "DOMAIN_NOT_ALLOWED",
                   "domain.chain_id is absent")] else []) +
    (if !ctx.tokensPresent
     then [NotEval(3, "DOMAIN_NOT_ALLOWED",
                   "policy.allowed_tokens is absent")]
     else if !ctx.dToken.OSStr?
     then [NotEval(3, "DOMAIN_NOT_ALLOWED",
                   "domain.verifying_contract is absent")] else []);
  var obs :=
    (if chainHit
     then ["chain_id=" + StrOrEmpty(ctx.dChain) +
           " is not in allowed_chain_ids"] else []) +
    (if tokenHit
     then ["verifying_contract=" + StrOrEmpty(ctx.dToken) +
           " is not in allowed_tokens"] else []);
  RuleRes(if chainHit || tokenHit
          then [Reason("DOMAIN_NOT_ALLOWED", 3, OSNull,
                       JoinStrs(obs, "; "), OSNull, Clause(3))]
          else [], [], ne, false)
}
function {:opaque} SpecRule4(ctx: Ctx): RuleRes
{
  if !ctx.aNonce.OSStr?
  then RuleRes([Reason("NONCE_ZERO", 4, OSNull, "nonce is absent or not a 32-byte hex value",
                OSNull, Clause(4))], [], [], false)
  else if ctx.aNonce.s ==
          "0x0000000000000000000000000000000000000000000000000000000000000000"
  then RuleRes([Reason("NONCE_ZERO", 4, OSNull, "nonce is zero",
                       OSNull, Clause(4))], [], [], false)
  else RuleRes([], [], [], false)
}
function {:opaque} SpecHits5(xs: seq<Entry>, ctx: Ctx): seq<Ref>
  decreases |xs|
{
  if |xs| == 0 then []
  else (if xs[0].from == StrOrEmpty(ctx.aFrom) &&
           xs[0].token == StrOrEmpty(ctx.dToken) &&
           xs[0].chain == StrOrEmpty(ctx.dChain) &&
           xs[0].nonce == StrOrEmpty(ctx.aNonce)
        then [Ref(xs[0].nonce, xs[0].to, xs[0].value,
                  xs[0].validBefore, xs[0].status, xs[0].signedAt,
                  xs[0].intent)]
        else []) + SpecHits5(xs[1..], ctx)
}
function {:opaque} SpecAllIdent(xs: seq<Ref>, ctx: Ctx): bool
  decreases |xs|
{
  |xs| == 0 ||
  (xs[0].to == StrOrEmpty(ctx.aTo) && ctx.aTo.OSStr? &&
   xs[0].value == StrOrEmpty(ctx.aValue) && ctx.aValue.OSStr? &&
   xs[0].validBefore == StrOrEmpty(ctx.aBefore) &&
   ctx.aBefore.OSStr? && SpecAllIdent(xs[1..], ctx))
}
function {:opaque} SpecRule5(ctx: Ctx): RuleRes
{
  if ctx.aFrom.OSStr? && ctx.aNonce.OSStr? &&
     (!ctx.dToken.OSStr? || !ctx.dChain.OSStr?)
  then RuleRes([], [], [NotEval(5, "NONCE_REUSED",
                   "domain.verifying_contract or domain.chain_id is absent")],
               false)
  else if ctx.aFrom.OSStr? && ctx.aNonce.OSStr?
  then
    var hits := SortRefs(SpecHits5(ctx.ledger, ctx));
    RuleRes(if |hits| > 0
            then [Reason("NONCE_REUSED", 5,
                         OSStr(if SpecAllIdent(hits, ctx)
                               then "NONCE_REUSED_IDENTICAL"
                               else "NONCE_REUSED_FIELDS_DIFFER"),
                         JoinStrs(RefLabels(hits), "; "),
                         OSNull, Clause(5))]
            else [], [], [], true)
  else RuleRes([], [], [NotEval(5, "NONCE_REUSED",
                   "authorization from or nonce is malformed (rule 1 lists it)")],
               false)
}
function {:opaque} SpecRule6(ctx: Ctx): RuleRes
{
  if ctx.aAfter.OSStr? && ctx.aBefore.OSStr?
  then
    var deny :=
      (if DecToInt(ctx.aAfter.s) >= DecToInt(ctx.aBefore.s)
       then [Reason("WINDOW_INVALID", 6, OSNull, "validAfter=" + ctx.aAfter.s +
                    " validBefore=" + ctx.aBefore.s,
                    OSNull, Clause(6))] else []) +
      (if ctx.nowStr.OSStr? &&
          DecToInt(ctx.nowStr.s) <= DecToInt(ctx.aAfter.s)
       then [Reason("NOT_YET_VALID", 6, OSNull, "now=" + ctx.nowStr.s +
                    " validAfter=" + ctx.aAfter.s,
                    OSNull, Clause(6))] else []) +
      (if ctx.nowStr.OSStr? &&
          DecToInt(ctx.nowStr.s) >= DecToInt(ctx.aBefore.s)
       then [Reason("EXPIRED", 6, OSNull, "now=" + ctx.nowStr.s +
                    " validBefore=" + ctx.aBefore.s,
                    OSNull, Clause(6))] else []);
    RuleRes(deny, [],
            if ctx.nowStr.OSStr? then []
            else [NotEval(6, "NOT_YET_VALID", "now_unix is absent"),
                  NotEval(6, "EXPIRED", "now_unix is absent")], false)
  else RuleRes([], [], [NotEval(6, "WINDOW_INVALID",
                   "validAfter or validBefore is malformed (rule 1 lists it)")],
               false)
}
function {:opaque} SpecRule7(ctx: Ctx): RuleRes
{
  var deny1 :=
    if ctx.aAfter.OSStr? && ctx.aBefore.OSStr? &&
       DecToInt(ctx.aAfter.s) < DecToInt(ctx.aBefore.s) &&
       ctx.maxValidity.OIVal? &&
       DecToInt(ctx.aBefore.s) - DecToInt(ctx.aAfter.s) >
         ctx.maxValidity.n
    then [Reason("WINDOW_TOO_LONG", 7, OSNull, "window_length=" +
                   IntStr(DecToInt(ctx.aBefore.s) -
                            DecToInt(ctx.aAfter.s)),
                 OSStr("max_validity_seconds=" +
                       IntStr(ctx.maxValidity.n)), Clause(7))]
    else [];
  var ne1 :=
    if ctx.aAfter.OSStr? && ctx.aBefore.OSStr? &&
       DecToInt(ctx.aAfter.s) < DecToInt(ctx.aBefore.s)
    then if ctx.maxValidity.OIVal? then []
         else [NotEval(7, "WINDOW_TOO_LONG",
                       "policy.max_validity_seconds is absent")]
    else [NotEval(7, "WINDOW_TOO_LONG",
                  "the window is malformed or inverted (rules 1 and 6 list it)")];
  var deny2 :=
    if ctx.aAfter.OSStr? && ctx.nowStr.OSStr? &&
       ctx.maxFuture.OIVal? &&
       DecToInt(ctx.aAfter.s) >
         DecToInt(ctx.nowStr.s) + ctx.maxFuture.n
    then [Reason("START_TOO_FAR", 7, OSNull, "validAfter=" + ctx.aAfter.s +
                 " now=" + ctx.nowStr.s,
                 OSStr("max_future_start_seconds=" +
                       IntStr(ctx.maxFuture.n)), Clause(7))]
    else [];
  var ne2 :=
    if ctx.aAfter.OSStr? && ctx.nowStr.OSStr?
    then if ctx.maxFuture.OIVal? then []
         else [NotEval(7, "START_TOO_FAR",
                       "policy.max_future_start_seconds is absent")]
    else [NotEval(7, "START_TOO_FAR",
                  "validAfter is malformed (rule 1 lists it) or now_unix is absent")];
  RuleRes(deny1 + deny2, [], ne1 + ne2, false)
}
function {:opaque} SpecRule8(ctx: Ctx): RuleRes
{
  if !ctx.aTo.OSStr?
  then RuleRes([], [],
               [NotEval(8, "PAYEE_DENIED",
                        "authorization.to is malformed (rule 1 lists it)"),
                NotEval(8, "PAYEE_NOT_ALLOWED",
                        "authorization.to is malformed (rule 1 lists it)")],
               false)
  else
    var deny :=
      (if ctx.denyPresent && ContainsStr(ctx.denyList, ctx.aTo.s)
       then [Reason("PAYEE_DENIED", 8, OSNull, "to=" + ctx.aTo.s + " is on payee_denylist",
                    OSNull, Clause(8))] else []) +
      (if ctx.allowPresent && !ContainsStr(ctx.allow, ctx.aTo.s)
       then [Reason("PAYEE_NOT_ALLOWED", 8, OSNull, "to=" + ctx.aTo.s + " is not on payee_allowlist",
                    OSNull, Clause(8))] else []);
    var ne :=
      (if ctx.denyPresent then []
       else [NotEval(8, "PAYEE_DENIED",
                     "policy.payee_denylist is absent")]) +
      (if ctx.allowPresent then []
       else [NotEval(8, "PAYEE_NOT_ALLOWED",
                     "policy.payee_allowlist is absent, so the allowlist rule is NOT_EVALUATED")]);
    RuleRes(deny, [], ne, false)
}
function {:opaque} SpecRule9(ctx: Ctx): RuleRes
{
  if !ctx.recvPresent
  then RuleRes([], [], [NotEval(9, "VARIANT_REQUIRED_RECEIVE",
                   "policy.require_receive_for is absent")], false)
  else if !ctx.aTo.OSStr? || !ctx.variant.OSStr?
  then RuleRes([], [], [NotEval(9, "VARIANT_REQUIRED_RECEIVE",
                   "authorization to or variant is malformed (rule 1 lists it)")],
               false)
  else RuleRes(if ContainsStr(ctx.recv, ctx.aTo.s) &&
                  ctx.variant.s == "transfer"
               then [Reason("VARIANT_REQUIRED_RECEIVE", 9, OSNull, "to=" + ctx.aTo.s +
                            " requires the receive variant; variant=" +
                            ctx.variant.s, OSNull, Clause(9))]
               else [], [], [], false)
}
function {:opaque} SpecRule10(ctx: Ctx): RuleRes
{
  if !ctx.perTxCap.OSStr?
  then RuleRes([], [], [NotEval(10, "OVER_PER_TX_CAP",
                   "policy.per_tx_cap is absent")], false)
  else if !ctx.aValue.OSStr?
  then RuleRes([], [], [NotEval(10, "OVER_PER_TX_CAP",
                   "value is malformed (rule 1 lists it)")], false)
  else RuleRes([], if DecToInt(ctx.aValue.s) >
                      DecToInt(ctx.perTxCap.s)
                   then [Reason("OVER_PER_TX_CAP", 10, OSNull, "value=" + ctx.aValue.s,
                                OSStr("per_tx_cap=" + ctx.perTxCap.s),
                                Clause(10))]
                   else [], [], false)
}
function {:opaque} SpecCapsReasons(caps: seq<WindowCap>,
                                  ctx: Ctx): seq<Reason>
  decreases |caps|
{
  if |caps| == 0 then []
  else
    var used := SpecSumCount(ctx.ledger, caps[0].window, ctx);
    var total := used + DecToInt(StrOrEmpty(ctx.aValue));
    (if total > DecToInt(caps[0].cap)
     then [Reason("OVER_WINDOW_CAP", 11, OSNull, "window_seconds=" + IntStr(caps[0].window) +
                  " used=" + IntStr(used) +
                  " with this value=" + IntStr(total),
                  OSStr("cap=" + caps[0].cap), Clause(11))]
     else []) + SpecCapsReasons(caps[1..], ctx)
}
function {:opaque} SpecRule11(ctx: Ctx): RuleRes
{
  if !ctx.capsPresent || |ctx.caps| == 0
  then RuleRes([], [], [NotEval(11, "OVER_WINDOW_CAP",
                   "policy.window_caps is absent or empty")], false)
  else if !ctx.aValue.OSStr?
  then RuleRes([], [], [NotEval(11, "OVER_WINDOW_CAP",
                   "value is malformed (rule 1 lists it)")], false)
  else if !ctx.nowStr.OSStr?
  then RuleRes([], [], [NotEval(11, "OVER_WINDOW_CAP",
                   "now_unix is absent")], false)
  else RuleRes([], SpecCapsReasons(ctx.caps, ctx), [], false)
}
function {:opaque} SpecVelReasons(vel: seq<VelRule>,
                                 ctx: Ctx): seq<Reason>
  decreases |vel|
{
  if |vel| == 0 then []
  else
    var count := SpecCountCount(ctx.ledger, vel[0].window, ctx);
    (if count + 1 > vel[0].maxCount
     then [Reason("OVER_VELOCITY", 12, OSNull, "count=" + IntStr(count) +
                  " in window_seconds=" + IntStr(vel[0].window) +
                  " plus this authorization",
                  OSStr("max_count=" + IntStr(vel[0].maxCount)),
                  Clause(12))]
     else []) + SpecVelReasons(vel[1..], ctx)
}
function {:opaque} SpecRule12(ctx: Ctx): RuleRes
{
  if !ctx.velPresent || |ctx.vel| == 0
  then RuleRes([], [], [NotEval(12, "OVER_VELOCITY",
                   "policy.velocity is absent or empty")], false)
  else if !ctx.nowStr.OSStr?
  then RuleRes([], [], [NotEval(12, "OVER_VELOCITY",
                   "now_unix is absent")], false)
  else RuleRes([], SpecVelReasons(ctx.vel, ctx), [], false)
}
function {:opaque} SpecHits13(xs: seq<Entry>, ctx: Ctx): seq<Ref>
  decreases |xs|
{
  if |xs| == 0 then []
  else (if xs[0].nonce != StrOrEmpty(ctx.aNonce) &&
           SpecCountsDup(xs[0], OptIntOr0(ctx.dupWindow), ctx) &&
           xs[0].to == StrOrEmpty(ctx.aTo) &&
           xs[0].value == StrOrEmpty(ctx.aValue) &&
           xs[0].token == StrOrEmpty(ctx.dToken) &&
           xs[0].chain == StrOrEmpty(ctx.dChain)
        then [Ref(xs[0].nonce, xs[0].to, xs[0].value,
                  xs[0].validBefore, xs[0].status, xs[0].signedAt,
                  xs[0].intent)]
        else []) + SpecHits13(xs[1..], ctx)
}
function {:opaque} SpecRule13(ctx: Ctx): RuleRes
{
  if !ctx.dupWindow.OIVal?
  then RuleRes([], [], [NotEval(13, "DUPLICATE_INTENT",
                   "policy.duplicate_window_seconds is absent, which rules the duplicate check NOT_EVALUATED")],
               false)
  else if !ctx.aValue.OSStr? || !ctx.aTo.OSStr? || !ctx.aNonce.OSStr?
  then RuleRes([], [], [NotEval(13, "DUPLICATE_INTENT",
                   "authorization to, value or nonce is malformed (rule 1 or 4 lists it)")],
               false)
  else if !ctx.nowStr.OSStr?
  then RuleRes([], [], [NotEval(13, "DUPLICATE_INTENT",
                   "now_unix is absent")], false)
  else if !ctx.dToken.OSStr? || !ctx.dChain.OSStr?
  then RuleRes([], [], [NotEval(13, "DUPLICATE_INTENT",
                   "domain.verifying_contract or domain.chain_id is absent")],
               false)
  else
    var hits := SortRefs(SpecHits13(ctx.ledger, ctx));
    RuleRes([], if |hits| > 0
                then [Reason("DUPLICATE_INTENT", 13, OSNull,
                             JoinStrs(RefLabels(hits), "; "),
                             OSStr("duplicate_window_seconds=" +
                                   IntStr(ctx.dupWindow.n)),
                             Clause(13))]
                else [], [], false)
}
function {:opaque} SpecHeadCaps(caps: seq<WindowCap>,
                               ctx: Ctx): seq<WCHead>
  decreases |caps|
{
  if |caps| == 0 then []
  else
    var used := SpecSumCount(ctx.ledger, caps[0].window, ctx);
    [WCHead(caps[0].window, IntStr(used), caps[0].cap,
            if DecToInt(caps[0].cap) >= used
            then OSStr(IntStr(DecToInt(caps[0].cap) - used))
            else OSNull)] + SpecHeadCaps(caps[1..], ctx)
}
function {:opaque} SpecHeadVel(vel: seq<VelRule>,
                              ctx: Ctx): seq<VelHead>
  decreases |vel|
{
  if |vel| == 0 then []
  else [VelHead(vel[0].window,
                SpecCountCount(ctx.ledger, vel[0].window, ctx),
                vel[0].maxCount)] + SpecHeadVel(vel[1..], ctx)
}
function {:opaque} SpecHeadroomOf(ctx: Ctx): Headroom
{
  Headroom(
    if ctx.perTxCap.OSStr?
    then PerTx(true, ctx.perTxCap, ctx.aValue,
               if ctx.aValue.OSStr? &&
                  DecToInt(ctx.perTxCap.s) >= DecToInt(ctx.aValue.s)
               then OSStr(IntStr(DecToInt(ctx.perTxCap.s) -
                                   DecToInt(ctx.aValue.s)))
               else OSNull)
    else PerTx(false, OSNull, OSNull, OSNull),
    if ctx.capsPresent && ctx.nowStr.OSStr?
    then SpecHeadCaps(ctx.caps, ctx) else [],
    if ctx.velPresent && ctx.nowStr.OSStr?
    then SpecHeadVel(ctx.vel, ctx) else [])
}
function {:opaque} SpecOutstanding(xs: seq<Entry>, ctx: Ctx): int
  decreases |xs|
{
  if |xs| == 0 then 0
  else (if xs[0].status == "signed" && ctx.nowStr.OSStr? &&
           DecToInt(xs[0].validBefore) > DecToInt(ctx.nowStr.s)
        then DecToInt(xs[0].value) else 0) +
       SpecOutstanding(xs[1..], ctx)
}
function {:opaque} SpecSettledSum(xs: seq<Entry>, ctx: Ctx): int
  decreases |xs|
{
  if |xs| == 0 then 0
  else (if xs[0].status == "settled" && ctx.dupWindow.OIVal? &&
           xs[0].signedAt > ctx.nowInt - ctx.dupWindow.n &&
           xs[0].signedAt <= ctx.nowInt
        then DecToInt(xs[0].value) else 0) +
       SpecSettledSum(xs[1..], ctx)
}
function {:opaque} SpecExposureOf(ctx: Ctx): Exposure
{
  Exposure(if ctx.nowStr.OSStr?
           then OSStr(IntStr(SpecOutstanding(ctx.ledger, ctx)))
           else OSNull,
           if ctx.dupWindow.OIVal? && ctx.nowStr.OSStr?
           then OSStr(IntStr(SpecSettledSum(ctx.ledger, ctx)))
           else OSNull)
}
function {:opaque} SpecHasDup(xs: seq<Reason>): bool
  decreases |xs|
{
  |xs| > 0 && (xs[0].code == "DUPLICATE_INTENT" || SpecHasDup(xs[1..]))
}

function {:opaque} BodyRulesOf(ctx: Ctx): RulesOut
{
  var r1 := BodyRule1(ctx); var r2 := BodyRule2(ctx);
  var r3 := BodyRule3(ctx); var r4 := BodyRule4(ctx);
  var r5 := BodyRule5(ctx); var r6 := BodyRule6(ctx);
  var r7 := BodyRule7(ctx); var r8 := BodyRule8(ctx);
  var r9 := BodyRule9(ctx); var r10 := BodyRule10(ctx);
  var r11 := BodyRule11(ctx); var r12 := BodyRule12(ctx);
  var r13 := BodyRule13(ctx);
  RulesOut(r1.deny + r2.deny + r3.deny + r4.deny + r5.deny + r6.deny +
           r7.deny + r8.deny + r9.deny,
           r10.over + r11.over + r12.over + r13.over,
           r1.ne + r2.ne + r3.ne + r4.ne + r5.ne + r6.ne + r7.ne +
           r8.ne + r9.ne + r10.ne + r11.ne + r12.ne + r13.ne,
           r5.flag)
}
function {:opaque} SpecRulesOf(ctx: Ctx): RulesOut
{
  var rs := [SpecRule1(ctx), SpecRule2(ctx), SpecRule3(ctx),
             SpecRule4(ctx), SpecRule5(ctx), SpecRule6(ctx),
             SpecRule7(ctx), SpecRule8(ctx), SpecRule9(ctx),
             SpecRule10(ctx), SpecRule11(ctx), SpecRule12(ctx),
             SpecRule13(ctx)];
  RulesOut(rs[0].deny + rs[1].deny + rs[2].deny + rs[3].deny +
           rs[4].deny + rs[5].deny + rs[6].deny + rs[7].deny +
           rs[8].deny + rs[9].deny + rs[10].deny + rs[11].deny +
           rs[12].deny,
           rs[0].over + rs[1].over + rs[2].over + rs[3].over +
           rs[4].over + rs[5].over + rs[6].over + rs[7].over +
           rs[8].over + rs[9].over + rs[10].over + rs[11].over +
           rs[12].over,
           rs[0].ne + rs[1].ne + rs[2].ne + rs[3].ne + rs[4].ne +
           rs[5].ne + rs[6].ne + rs[7].ne + rs[8].ne + rs[9].ne +
           rs[10].ne + rs[11].ne + rs[12].ne,
           rs[4].flag)
}

function {:opaque} BodyOutOf(pp: Val): Out
  ensures BodyOutOf(pp).Done?
{
  var ppn := DropNull(pp, 64);
  var refs := BodyValidate(ppn);
  if |refs| > 0
  then Done("INDETERMINATE", ORNull, [], [],
            Headroom(PerTx(false, OSNull, OSNull, OSNull), [], []),
            Exposure(OSNull, OSNull), OENull, OMNull,
            Receipt("art-816-eip3009-agent-spend-gate",
                    "INDETERMINATE", OSNull, 0, 0, OSNull, ScopeNote()),
            refs, 1, ["INPUT_REFUSED"])
  else
    var ctx := BodyCtxOf(ppn);
    var rules := BodyRulesOf(ctx);
    var reasons := rules.deny + rules.over;
    var distinct := DistinctRules(rules.ne, []);
    var decision :=
      if |rules.deny| > 0 then "DENY"
      else if |rules.over| > 0 then "OVER_LIMIT"
      else if 13 - distinct > 0 && ctx.perTxCap.OSStr? &&
              ctx.capsPresent && |ctx.caps| > 0 &&
              ctx.nowStr.OSStr? && rules.rule5
      then "SPEND" else "INDETERMINATE";
    var flags :=
      [(if decision == "SPEND" then "WITHIN_DECLARED_POLICY"
        else if decision == "DENY" then "DENY_OUTSIDE_DECLARED_POLICY"
        else if decision == "OVER_LIMIT"
        then "OVER_LIMIT_OUTSIDE_DECLARED_POLICY"
        else "SPEND_GATE_INDETERMINATE")] +
      (if BodyHasDup(rules.over) then ["DUPLICATE_INTENT_SUSPECTED"]
       else []);
    Done(decision,
         if |reasons| > 0 then ORVal(reasons[0]) else ORNull,
         reasons, rules.ne, BodyHeadroomOf(ctx), BodyExposureOf(ctx),
         OEVal(Echo(ctx.dName, ctx.dVersion, ctx.dChain, ctx.dToken,
                    ctx.aFrom, ctx.aTo, ctx.aValue, ctx.aAfter,
                    ctx.aBefore, ctx.aNonce)),
         OMVal(Meta(ctx.variant, ctx.intentRef)),
         Receipt("art-816-eip3009-agent-spend-gate", decision,
                 if |reasons| > 0 then OSStr(reasons[0].code)
                 else OSNull,
                 13 - distinct, distinct,
                 if ctx.hasClock then OSStr(ctx.nowText) else OSNull,
                 ScopeNote()),
         [], |flags| - (if decision == "SPEND" then 1 else 0), flags)
}

function {:opaque} SpecOutOf(pp: Val): Out
  ensures SpecOutOf(pp).Done?
{
  var ppn := DropNull(pp, 64);
  var refs := SpecValidate(ppn);
  if |refs| > 0
  then Done("INDETERMINATE", ORNull, [], [],
            Headroom(PerTx(false, OSNull, OSNull, OSNull), [], []),
            Exposure(OSNull, OSNull), OENull, OMNull,
            Receipt("art-816-eip3009-agent-spend-gate",
                    "INDETERMINATE", OSNull, 0, 0, OSNull, ScopeNote()),
            refs, 1, ["INPUT_REFUSED"])
  else
    var ctx := SpecCtxOf(ppn);
    var rules := SpecRulesOf(ctx);
    var reasons := rules.deny + rules.over;
    var distinct := DistinctRules(rules.ne, []);
    var decision :=
      if |rules.deny| > 0 then "DENY"
      else if |rules.over| > 0 then "OVER_LIMIT"
      else if 13 - distinct > 0 && ctx.perTxCap.OSStr? &&
              ctx.capsPresent && |ctx.caps| > 0 &&
              ctx.nowStr.OSStr? && rules.rule5
      then "SPEND" else "INDETERMINATE";
    var flags :=
      [(if decision == "SPEND" then "WITHIN_DECLARED_POLICY"
        else if decision == "DENY" then "DENY_OUTSIDE_DECLARED_POLICY"
        else if decision == "OVER_LIMIT"
        then "OVER_LIMIT_OUTSIDE_DECLARED_POLICY"
        else "SPEND_GATE_INDETERMINATE")] +
      (if SpecHasDup(rules.over) then ["DUPLICATE_INTENT_SUSPECTED"]
       else []);
    Done(decision,
         if |reasons| > 0 then ORVal(reasons[0]) else ORNull,
         reasons, rules.ne, SpecHeadroomOf(ctx), SpecExposureOf(ctx),
         OEVal(Echo(ctx.dName, ctx.dVersion, ctx.dChain, ctx.dToken,
                    ctx.aFrom, ctx.aTo, ctx.aValue, ctx.aAfter,
                    ctx.aBefore, ctx.aNonce)),
         OMVal(Meta(ctx.variant, ctx.intentRef)),
         Receipt("art-816-eip3009-agent-spend-gate", decision,
                 if |reasons| > 0 then OSStr(reasons[0].code)
                 else OSNull,
                 13 - distinct, distinct,
                 if ctx.hasClock then OSStr(ctx.nowText) else OSNull,
                 ScopeNote()),
         [], |flags| - (if decision == "SPEND" then 1 else 0), flags)
}

// ---- equality lemmas: Body and Spec agree ----
lemma VChainEntriesEq(xs: seq<Val>, i: int)
  ensures BodyVChainEntries(xs, i) == SpecVChainEntries(xs, i)
  decreases |xs|
{
  reveal BodyVChainEntries, SpecVChainEntries;
  if |xs| > 0 { VChainEntriesEq(xs[1..], i + 1); }
}
lemma VAddrEntriesEq(xs: seq<Val>, i: int, prefix: string, detail: string)
  ensures BodyVAddrEntries(xs, i, prefix, detail) ==
          SpecVAddrEntries(xs, i, prefix, detail)
  decreases |xs|
{
  reveal BodyVAddrEntries, SpecVAddrEntries;
  if |xs| > 0 { VAddrEntriesEq(xs[1..], i + 1, prefix, detail); }
}
lemma VWindowEntriesEq(xs: seq<Val>, i: int)
  ensures BodyVWindowEntries(xs, i) == SpecVWindowEntries(xs, i)
  decreases |xs|
{
  reveal BodyVWindowEntries, SpecVWindowEntries;
  if |xs| > 0 { VWindowEntriesEq(xs[1..], i + 1); }
}
lemma VVelEntriesEq(xs: seq<Val>, i: int)
  ensures BodyVVelEntries(xs, i) == SpecVVelEntries(xs, i)
  decreases |xs|
{
  reveal BodyVVelEntries, SpecVVelEntries;
  if |xs| > 0 { VVelEntriesEq(xs[1..], i + 1); }
}
lemma VLedgerEntriesEq(xs: seq<Val>, i: int)
  ensures BodyVLedgerEntries(xs, i) == SpecVLedgerEntries(xs, i)
  decreases |xs|
{
  reveal BodyVLedgerEntries, SpecVLedgerEntries;
  if |xs| > 0 { VLedgerEntriesEq(xs[1..], i + 1); }
}
lemma VAuthEq(pp: Val)
  ensures BodyVAuth(pp) == SpecVAuth(pp)
{ reveal BodyVAuth, SpecVAuth; }
lemma VDomainEq(pp: Val)
  ensures BodyVDomain(pp) == SpecVDomain(pp)
{ reveal BodyVDomain, SpecVDomain; }
lemma VPayeeListEq(p: Val, name: string)
  ensures BodyVPayeeList(p, name) == SpecVPayeeList(p, name)
{
  reveal BodyVPayeeList, SpecVPayeeList;
  if Field(p, name).Arr? {
    VAddrEntriesEq(TakeFirst(Field(p, name).items, 64), 0,
                   "policy." + name + "[",
                   "each payee must be a 20-byte hex address");
  }
}
lemma VThresholdEq(p: Val, name: string)
  ensures BodyVThreshold(p, name) == SpecVThreshold(p, name)
{ reveal BodyVThreshold, SpecVThreshold; }
lemma VPolicyEq(pp: Val)
  ensures BodyVPolicy(pp) == SpecVPolicy(pp)
{
  reveal BodyVPolicy, SpecVPolicy;
  var p := Field(pp, "policy");
  if Field(p, "allowed_chain_ids").Arr? {
    VChainEntriesEq(TakeFirst(Field(p, "allowed_chain_ids").items, 16), 0);
  }
  if Field(p, "allowed_tokens").Arr? {
    VAddrEntriesEq(TakeFirst(Field(p, "allowed_tokens").items, 16), 0,
                   "policy.allowed_tokens[",
                   "each allowed token must be a 20-byte hex address");
  }
  VPayeeListEq(p, "payee_allowlist");
  VPayeeListEq(p, "payee_denylist");
  VPayeeListEq(p, "require_receive_for");
  if Field(p, "window_caps").Arr? {
    VWindowEntriesEq(TakeFirst(Field(p, "window_caps").items, 16), 0);
  }
  if Field(p, "velocity").Arr? {
    VVelEntriesEq(TakeFirst(Field(p, "velocity").items, 16), 0);
  }
  VThresholdEq(p, "max_validity_seconds");
  VThresholdEq(p, "max_future_start_seconds");
  VThresholdEq(p, "duplicate_window_seconds");
}
lemma VLedgerEq(pp: Val)
  ensures BodyVLedger(pp) == SpecVLedger(pp)
{
  reveal BodyVLedger, SpecVLedger;
  if Field(pp, "ledger").Arr? {
    VLedgerEntriesEq(TakeFirst(Field(pp, "ledger").items, 256), 0);
  }
}
lemma ValidateEq(pp: Val)
  ensures BodyValidate(pp) == SpecValidate(pp)
{
  reveal BodyValidate, SpecValidate;
  VAuthEq(pp); VDomainEq(pp); VPolicyEq(pp); VLedgerEq(pp);
}
lemma CtxEq(pp: Val)
  ensures BodyCtxOf(pp) == SpecCtxOf(pp)
{ reveal BodyCtxOf, SpecCtxOf; }
lemma SumCountEq(xs: seq<Entry>, window: int, ctx: Ctx)
  ensures BodySumCount(xs, window, ctx) == SpecSumCount(xs, window, ctx)
  decreases |xs|
{
  reveal BodySumCount, SpecSumCount, BodyCountsIn, SpecCountsIn;
  if |xs| > 0 { SumCountEq(xs[1..], window, ctx); }
}
lemma CountCountEq(xs: seq<Entry>, window: int, ctx: Ctx)
  ensures BodyCountCount(xs, window, ctx) ==
          SpecCountCount(xs, window, ctx)
  decreases |xs|
{
  reveal BodyCountCount, SpecCountCount, BodyCountsIn, SpecCountsIn;
  if |xs| > 0 { CountCountEq(xs[1..], window, ctx); }
}
lemma Hits5Eq(xs: seq<Entry>, ctx: Ctx)
  ensures BodyHits5(xs, ctx) == SpecHits5(xs, ctx)
  decreases |xs|
{
  reveal BodyHits5, SpecHits5;
  if |xs| > 0 { Hits5Eq(xs[1..], ctx); }
}
lemma AllIdentEq(xs: seq<Ref>, ctx: Ctx)
  ensures BodyAllIdent(xs, ctx) == SpecAllIdent(xs, ctx)
  decreases |xs|
{
  reveal BodyAllIdent, SpecAllIdent;
  if |xs| > 0 { AllIdentEq(xs[1..], ctx); }
}
lemma Hits13Eq(xs: seq<Entry>, ctx: Ctx)
  ensures BodyHits13(xs, ctx) == SpecHits13(xs, ctx)
  decreases |xs|
{
  reveal BodyHits13, SpecHits13, BodyCountsDup, SpecCountsDup;
  if |xs| > 0 { Hits13Eq(xs[1..], ctx); }
}
lemma CapsReasonsEq(caps: seq<WindowCap>, ctx: Ctx)
  ensures BodyCapsReasons(caps, ctx) == SpecCapsReasons(caps, ctx)
  decreases |caps|
{
  reveal BodyCapsReasons, SpecCapsReasons;
  if |caps| > 0 {
    SumCountEq(ctx.ledger, caps[0].window, ctx);
    CapsReasonsEq(caps[1..], ctx);
  }
}
lemma VelReasonsEq(vel: seq<VelRule>, ctx: Ctx)
  ensures BodyVelReasons(vel, ctx) == SpecVelReasons(vel, ctx)
  decreases |vel|
{
  reveal BodyVelReasons, SpecVelReasons;
  if |vel| > 0 {
    CountCountEq(ctx.ledger, vel[0].window, ctx);
    VelReasonsEq(vel[1..], ctx);
  }
}
lemma Rule1Eq(ctx: Ctx)
  ensures BodyRule1(ctx) == SpecRule1(ctx)
{ reveal BodyRule1, SpecRule1; }
lemma Rule2Eq(ctx: Ctx)
  ensures BodyRule2(ctx) == SpecRule2(ctx)
{ reveal BodyRule2, SpecRule2; }
lemma Rule3Eq(ctx: Ctx)
  ensures BodyRule3(ctx) == SpecRule3(ctx)
{ reveal BodyRule3, SpecRule3; }
lemma Rule4Eq(ctx: Ctx)
  ensures BodyRule4(ctx) == SpecRule4(ctx)
{ reveal BodyRule4, SpecRule4; }
lemma Rule5Eq(ctx: Ctx)
  ensures BodyRule5(ctx) == SpecRule5(ctx)
{
  reveal BodyRule5, SpecRule5;
  Hits5Eq(ctx.ledger, ctx);
  AllIdentEq(SortRefs(BodyHits5(ctx.ledger, ctx)), ctx);
}
lemma Rule6Eq(ctx: Ctx)
  ensures BodyRule6(ctx) == SpecRule6(ctx)
{ reveal BodyRule6, SpecRule6; }
lemma Rule7Eq(ctx: Ctx)
  ensures BodyRule7(ctx) == SpecRule7(ctx)
{ reveal BodyRule7, SpecRule7; }
lemma Rule8Eq(ctx: Ctx)
  ensures BodyRule8(ctx) == SpecRule8(ctx)
{ reveal BodyRule8, SpecRule8; }
lemma Rule9Eq(ctx: Ctx)
  ensures BodyRule9(ctx) == SpecRule9(ctx)
{ reveal BodyRule9, SpecRule9; }
lemma Rule10Eq(ctx: Ctx)
  ensures BodyRule10(ctx) == SpecRule10(ctx)
{ reveal BodyRule10, SpecRule10; }
lemma Rule11Eq(ctx: Ctx)
  ensures BodyRule11(ctx) == SpecRule11(ctx)
{
  reveal BodyRule11, SpecRule11;
  CapsReasonsEq(ctx.caps, ctx);
}
lemma Rule12Eq(ctx: Ctx)
  ensures BodyRule12(ctx) == SpecRule12(ctx)
{
  reveal BodyRule12, SpecRule12;
  VelReasonsEq(ctx.vel, ctx);
}
lemma Rule13Eq(ctx: Ctx)
  ensures BodyRule13(ctx) == SpecRule13(ctx)
{
  reveal BodyRule13, SpecRule13;
  Hits13Eq(ctx.ledger, ctx);
}
lemma RulesEq(ctx: Ctx)
  ensures BodyRulesOf(ctx) == SpecRulesOf(ctx)
{
  reveal BodyRulesOf, SpecRulesOf;
  Rule1Eq(ctx); Rule2Eq(ctx); Rule3Eq(ctx); Rule4Eq(ctx);
  Rule5Eq(ctx); Rule6Eq(ctx); Rule7Eq(ctx); Rule8Eq(ctx);
  Rule9Eq(ctx); Rule10Eq(ctx); Rule11Eq(ctx); Rule12Eq(ctx);
  Rule13Eq(ctx);
  assert BodyRule1(ctx).over == [] by { reveal BodyRule1; }
  assert BodyRule2(ctx).over == [] by { reveal BodyRule2; }
  assert BodyRule3(ctx).over == [] by { reveal BodyRule3; }
  assert BodyRule4(ctx).over == [] by { reveal BodyRule4; }
  assert BodyRule5(ctx).over == [] by { reveal BodyRule5; }
  assert BodyRule6(ctx).over == [] by { reveal BodyRule6; }
  assert BodyRule7(ctx).over == [] by { reveal BodyRule7; }
  assert BodyRule8(ctx).over == [] by { reveal BodyRule8; }
  assert BodyRule9(ctx).over == [] by { reveal BodyRule9; }
  assert BodyRule10(ctx).deny == [] by { reveal BodyRule10; }
  assert BodyRule11(ctx).deny == [] by { reveal BodyRule11; }
  assert BodyRule12(ctx).deny == [] by { reveal BodyRule12; }
  assert BodyRule13(ctx).deny == [] by { reveal BodyRule13; }
}
lemma HeadCapsEq(caps: seq<WindowCap>, ctx: Ctx)
  ensures BodyHeadCaps(caps, ctx) == SpecHeadCaps(caps, ctx)
  decreases |caps|
{
  reveal BodyHeadCaps, SpecHeadCaps;
  if |caps| > 0 {
    SumCountEq(ctx.ledger, caps[0].window, ctx);
    HeadCapsEq(caps[1..], ctx);
  }
}
lemma HeadVelEq(vel: seq<VelRule>, ctx: Ctx)
  ensures BodyHeadVel(vel, ctx) == SpecHeadVel(vel, ctx)
  decreases |vel|
{
  reveal BodyHeadVel, SpecHeadVel;
  if |vel| > 0 {
    CountCountEq(ctx.ledger, vel[0].window, ctx);
    HeadVelEq(vel[1..], ctx);
  }
}
lemma HeadroomEq(ctx: Ctx)
  ensures BodyHeadroomOf(ctx) == SpecHeadroomOf(ctx)
{
  reveal BodyHeadroomOf, SpecHeadroomOf;
  HeadCapsEq(ctx.caps, ctx);
  HeadVelEq(ctx.vel, ctx);
}
lemma OutstandingEq(xs: seq<Entry>, ctx: Ctx)
  ensures BodyOutstanding(xs, ctx) == SpecOutstanding(xs, ctx)
  decreases |xs|
{
  reveal BodyOutstanding, SpecOutstanding;
  if |xs| > 0 { OutstandingEq(xs[1..], ctx); }
}
lemma SettledSumEq(xs: seq<Entry>, ctx: Ctx)
  ensures BodySettledSum(xs, ctx) == SpecSettledSum(xs, ctx)
  decreases |xs|
{
  reveal BodySettledSum, SpecSettledSum;
  if |xs| > 0 { SettledSumEq(xs[1..], ctx); }
}
lemma ExposureEq(ctx: Ctx)
  ensures BodyExposureOf(ctx) == SpecExposureOf(ctx)
{
  reveal BodyExposureOf, SpecExposureOf;
  OutstandingEq(ctx.ledger, ctx);
  SettledSumEq(ctx.ledger, ctx);
}
lemma HasDupEq(xs: seq<Reason>)
  ensures BodyHasDup(xs) == SpecHasDup(xs)
  decreases |xs|
{
  reveal BodyHasDup, SpecHasDup;
  if |xs| > 0 { HasDupEq(xs[1..]); }
}
lemma OutEq(pp: Val)
  ensures BodyOutOf(pp) == SpecOutOf(pp)
{
  reveal BodyOutOf, SpecOutOf;
  ValidateEq(DropNull(pp, 64));
  CtxEq(DropNull(pp, 64));
  RulesEq(BodyCtxOf(DropNull(pp, 64)));
  HeadroomEq(BodyCtxOf(DropNull(pp, 64)));
  ExposureEq(BodyCtxOf(DropNull(pp, 64)));
  HasDupEq(BodyRulesOf(BodyCtxOf(DropNull(pp, 64))).over);
}

// One ensures per line, each fixing one output field to the separately
// stated specification value in the covered case, plus the one exact
// property saying when the separate Outside result happens. Composite
// fields are fixed as whole sequences or whole records. No requires:
// the model checks Covered(pp) itself.
method TwinCompute(pp: Val) returns (o: Out)
  ensures o.Outside? == !Covered(pp)
  ensures Covered(pp) ==> o.decision == SpecOutOf(pp).decision
  ensures Covered(pp) ==> o.primary == SpecOutOf(pp).primary
  ensures Covered(pp) ==> o.reasons == SpecOutOf(pp).reasons
  ensures Covered(pp) ==> o.notEvaluated == SpecOutOf(pp).notEvaluated
  ensures Covered(pp) ==> o.headroom == SpecOutOf(pp).headroom
  ensures Covered(pp) ==> o.exposure == SpecOutOf(pp).exposure
  ensures Covered(pp) ==> o.echo == SpecOutOf(pp).echo
  ensures Covered(pp) ==> o.meta == SpecOutOf(pp).meta
  ensures Covered(pp) ==> o.receipt == SpecOutOf(pp).receipt
  ensures Covered(pp) ==> o.refusals == SpecOutOf(pp).refusals
  ensures Covered(pp) ==> o.warnCount == SpecOutOf(pp).warnCount
  ensures Covered(pp) ==> o.flags == SpecOutOf(pp).flags
{
  if Covered(pp) {
    OutEq(pp);
    o := BodyOutOf(pp);
  } else {
    o := Outside;
  }
}
method TwinComputeFull(pp: Val) returns (o: Out)
{
  o := TwinCompute(pp);
}
// Every property above, asserted again word for word.
method AssertSpec(pp: Val)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.Outside? == !Covered(pp);
  assert Covered(pp) ==> o.decision == SpecOutOf(pp).decision;
  assert Covered(pp) ==> o.primary == SpecOutOf(pp).primary;
  assert Covered(pp) ==> o.reasons == SpecOutOf(pp).reasons;
  assert Covered(pp) ==> o.notEvaluated == SpecOutOf(pp).notEvaluated;
  assert Covered(pp) ==> o.headroom == SpecOutOf(pp).headroom;
  assert Covered(pp) ==> o.exposure == SpecOutOf(pp).exposure;
  assert Covered(pp) ==> o.echo == SpecOutOf(pp).echo;
  assert Covered(pp) ==> o.meta == SpecOutOf(pp).meta;
  assert Covered(pp) ==> o.receipt == SpecOutOf(pp).receipt;
  assert Covered(pp) ==> o.refusals == SpecOutOf(pp).refusals;
  assert Covered(pp) ==> o.warnCount == SpecOutOf(pp).warnCount;
  assert Covered(pp) ==> o.flags == SpecOutOf(pp).flags;
}

// Concrete pins for the shared elementary helpers, so a change to any
// of them is caught by the verifier.
lemma HelperPins()
{
  reveal ScopeNote, Clause, IsDigit, DigitVal, Pow10, DecToInt,
    IntToDec, IntStr, StripZeros, IsDecStr, U256Max, ScanDigits,
    SafeIntText, SafeIntOf, IsSafeNonNeg, ToUint256, IsJsWs, TrimLeft,
    TrimRight, TrimJs, LowerChar, LowerAscii, IsHexChar, AllHex,
    StripHex, NormalizeHex, NormalizeAddress, NormalizeBytes32,
    IsTextChars, IsText, IsObj, PairsOf, ItemsOf, Lookup, Field,
    ContainsStr, TakeFirst, UnknownKeysScan, UnknownKeys,
    UnknownRefusals, DropNullPairs, DropNull, StrOrEmpty, JoinStrs,
    StrLess, RefLess, InsertRef, SortRefs, RefLabel, RefLabels,
    DistinctRules, MapCanon, MapAddr, SafeIntOr0, OptIntOr0, MapWindowCaps,
    MapVel, EntryOf, MapEntries, IsAsciiStr, NumTextOk, KeyInPairs,
    UniqueKeys, PairsCovered, ItemsCovered, ValCovered, Covered;
  assert ScopeNote() == "Decides SPEND, DENY, OVER_LIMIT or INDETERMINATE for one EIP-3009 authorization against a declared spend policy and a pasted authorization ledger, from declared inputs only. SPEND means within the declared policy, not an authorization to move funds and not proof funds moved; the nonce check runs against the pasted ledger only, and only the token contract enforces nonce uniqueness on chain. ERC-3009 is a Draft. No digest recomputation, no signature recovery, no chain reads, no network calls.";
  assert Clause(1) == "zero address line 544 of the draft text; payload field shapes per the x402 exact scheme and v2 spec; field formats are policy-only";
  assert Clause(2) == "policy-only; offline digest and signer proof stays with the sibling digest and signer nodes";
  assert Clause(3) == "domain binding rationale lines 312-316 of the draft text; network error analogue in the v2 spec; membership policy-only";
  assert Clause(4) == "nonce definition line 72 and bytes32 payload shape of the exact scheme";
  assert Clause(5) == "nonce state model lines 412, 440, 458 and cancel interface lines 138-160 of the draft text; any-status ledger match ruled";
  assert Clause(6) == "strict open interval lines 437-438 of the draft text; facilitator window error codes in the v2 spec";
  assert Clause(7) == "window rationale lines 307-311 of the draft text; both ceilings are policy-only";
  assert Clause(8) == "payee field identity in the exact scheme and v2 spec; membership policy-only; absent allowlist ruled NOT_EVALUATED";
  assert Clause(9) == "receive variant caller-equals-payee requirement lines 110-122 and front-running note line 540 of the draft text";
  assert Clause(10) == "policy-only; atomic-unit string amount shape per the exact scheme";
  assert Clause(11) == "expiry boundary meaning of validBefore lines 437-438 of the draft text; counting semantics ruled";
  assert Clause(12) == "policy-only; counting semantics ruled";
  assert Clause(13) == "random-nonce rationale lines 296-305 of the draft text; classification and window-absent outcome ruled";
}
lemma HelperPinsExponent()
{
  reveal IsDigit, DigitVal, Pow10, DecToInt, StripZeros, ScanDigits, SafeIntText;
  assert ScanDigits("1.5e3") == Scan(1, ".5e3", 1);
  assert ScanDigits("5e3") == Scan(5, "e3", 1);
  assert ScanDigits("3") == Scan(3, "", 1);
  assert Pow10(1) == 10 && Pow10(2) == 100 && Pow10(3) == 1000;
  assert SafeIntText("1.5e3") == OIVal(1500);
}
lemma HelperPinsNumbers()
{
  reveal IsDigit, DigitVal, Pow10, DecToInt, IntToDec, IntStr,
    StripZeros, IsDecStr, U256Max, ScanDigits, SafeIntText, SafeIntOf,
    IsSafeNonNeg, ToUint256, OptIntOr0;
  assert DecToInt("0") == 0;
  assert DecToInt("123") == 123;
  assert DecToInt("1000000") == 1000000;
  assert IntToDec(0) == "0";
  assert IntToDec(123) == "123";
  assert IntStr(-5) == "-5";
  assert IntStr(1700000100) == "1700000100";
  assert StripZeros("000") == "0";
  assert StripZeros("0100") == "100";
  assert StripZeros("0") == "0";
}
lemma HelperPinsNumbers2()
{
  reveal IsDigit, DigitVal, Pow10, DecToInt, IntToDec, IntStr,
    StripZeros, IsDecStr, U256Max, ScanDigits, SafeIntText, SafeIntOf,
    IsSafeNonNeg, ToUint256, OptIntOr0;
  assert IsDecStr("123");
  assert !IsDecStr("12a");
  assert !IsDecStr("");
  assert Pow10(1) == 10;
  assert Pow10(2) == 100;
  assert Pow10(3) == 1000;
  assert OptIntOr0(OIVal(7)) == 7;
  assert OptIntOr0(OINull) == 0;
  assert ScanDigits("5") == Scan(5, "", 1);
  assert ScanDigits("15") == Scan(15, "", 2);
  assert SafeIntText("5") == OIVal(5);
  assert SafeIntText("1700000100") == OIVal(1700000100);
  assert SafeIntText("-0") == OIVal(0);
  assert SafeIntText("0.5") == OINull;
  assert SafeIntText("-5") == OIVal(-5);
  assert SafeIntText("NaN") == OINull;
  assert SafeIntText("Infinity") == OINull;
  assert IsSafeNonNeg(Num("5"));
  assert !IsSafeNonNeg(Num("-5"));
  assert !IsSafeNonNeg(Str("5"));
  assert ToUint256(Str("000123")) == OSStr("123");
  assert ToUint256(Num("100")) == OSStr("100");
  assert ToUint256(Bool(true)) == OSNull;
  assert U256Max() == 115792089237316195423570985008687907853269984665640564039457584007913129639935;
  assert ToUint256(Str("12x4")) == OSNull;
}
lemma HelperPinsText()
{
  reveal IsJsWs, TrimLeft, TrimRight, TrimJs, LowerChar, LowerAscii,
    IsHexChar, AllHex, StripHex, NormalizeHex, NormalizeAddress,
    NormalizeBytes32, IsTextChars, IsText, IsObj, PairsOf, ItemsOf,
    Lookup, Field, ContainsStr, TakeFirst, UnknownKeysScan,
    UnknownKeys, UnknownRefusals, DropNullPairs, DropNull, StrOrEmpty,
    JoinStrs, StrLess, RefLess, InsertRef, SortRefs, RefLabel,
    RefLabels, DistinctRules, MapCanon, MapAddr, SafeIntOr0,
    OptIntOr0, MapWindowCaps, MapVel, EntryOf, MapEntries, IsDigit,
    DigitVal, Pow10, DecToInt, StripZeros, ToUint256, SafeIntText,
    ScanDigits, SafeIntOf;
  assert TrimJs("  abc\t") == "abc";
  assert LowerAscii("AbC") == "abc";
  assert TrimJs(" 0XAB ") == "0XAB";
  assert StripHex("0XAB") == "AB";
  assert StripHex("AB") == "AB";
  assert AllHex("1aF");
  assert !AllHex("1g");
  assert NormalizeHex(Str(" 0XAB "), 2) == OSStr("0xab");
  assert NormalizeHex(Str("ABC"), 2) == OSNull;
  assert NormalizeAddress(Str("0x1111")) == OSNull;
  assert NormalizeAddress(Num("5")) == OSNull;
  assert NormalizeBytes32(Str("0xabab")) == OSNull;
  assert IsText(Str("USD Coin"), 128);
  assert !IsText(Str(""), 128);
  assert !IsText(Num("2"), 128);
}
lemma HelperPinsLists()
{
  reveal Lookup, Field, PairsOf, ItemsOf, ContainsStr, TakeFirst,
    UnknownKeysScan, UnknownKeys, UnknownRefusals, DropNullPairs,
    DropNull, StrOrEmpty, JoinStrs, StrLess, RefLess, InsertRef,
    SortRefs, RefLabel, RefLabels, DistinctRules, DecToInt, IsDigit,
    DigitVal, Pow10, IntStr, IntToDec;
  assert Lookup([Pair("a", Num("1")), Pair("b", Num("2"))], "b") == Num("2");
  assert Lookup([Pair("a", Num("1"))], "z") == Missing;
  assert ContainsStr(["a", "b"], "b");
  assert !ContainsStr(["a", "b"], "c");
  assert TakeFirst([Num("1"), Num("2"), Num("3")], 2) == [Num("1"), Num("2")];
  assert UnknownKeys([Pair("a", Null), Pair("b", Null)], ["a"]) == ["b"];
  var unk := UnknownRefusals(["b"], "policy.");
  assert |unk| == 1;
  assert unk[0].code == "UNKNOWN_FIELD";
  assert unk[0].field == "policy.b";
  assert unk[0].detail == "field is not part of the input schema";
  assert DropNull(Obj([Pair("x", Null),
                       Pair("y", Obj([Pair("z", Null)]))]), 64) ==
         Obj([Pair("y", Obj([]))]);
  assert DropNull(Arr([Obj([Pair("x", Null)])]), 64) ==
         Arr([Obj([Pair("x", Null)])]);
  assert JoinStrs(["a", "b", "c"], "; ") == "a; b; c";
  assert JoinStrs([], "; ") == "";
  assert StrLess("abc", "abd");
  assert StrLess("ab", "abc");
  assert !StrLess("b", "a");
  assert !StrLess("a", "a");
}
lemma {:fuel SortRefs, 4} {:fuel InsertRef, 4} {:fuel RefLess, 2} {:fuel StrLess, 8} HelperPinsSort()
{
  reveal SortRefs, InsertRef, RefLess, StrLess, DecToInt, IsDigit,
    DigitVal, Pow10, RefLabel, RefLabels, StrOrEmpty, IntStr, IntToDec,
    DistinctRules;
  var r1 := Ref("0x02", "0xb", "5", "100", "settled", 10, OSNull);
  var r2 := Ref("0x01", "0xb", "9", "100", "signed", 10, OSStr("i1"));
  var r3 := Ref("0x01", "0xa", "9", "100", "signed", 10, OSNull);
  assert RefLess(r3, r2);
  assert RefLess(r2, r1);
  assert !RefLess(r1, r2);
  var sorted := SortRefs([r1, r2, r3]);
  assert |sorted| == 3;
  assert sorted[0] == r3;
  assert sorted[1] == r2;
  assert sorted[2] == r1;
  assert DistinctRules([NotEval(3, "X", "a"), NotEval(3, "X", "b"),
                        NotEval(5, "Y", "c")], []) == 2;
}
lemma HelperPinsMaps()
{
  reveal MapCanon, MapAddr, SafeIntOr0, OptIntOr0, MapWindowCaps,
    MapVel, EntryOf, MapEntries, StripZeros, NormalizeAddress,
    NormalizeHex, TrimJs, TrimLeft, TrimRight, IsJsWs, LowerAscii,
    LowerChar, AllHex, IsHexChar, IsDigit, StripHex, StrOrEmpty,
    ToUint256, SafeIntText, ScanDigits, SafeIntOf, DecToInt, Pow10,
    DigitVal, IsDecStr, U256Max, Field, Lookup, PairsOf,
    NormalizeBytes32, IntStr;
  assert MapCanon([Str("084532"), Str("0")]) == ["84532", "0"];
  assert MapAddr([Str("0x1111")]) == [""];
  assert MapAddr([]) == [];
  assert MapWindowCaps([Obj([Pair("window_seconds", Num("3600")),
                              Pair("cap", Str("02000"))])]) ==
         [WindowCap(3600, "2000")];
  assert MapVel([Obj([Pair("window_seconds", Num("600")),
                       Pair("max_count", Num("3"))])]) ==
         [VelRule(600, 3)];
}
lemma HelperPinsEntry()
{
  reveal EntryOf, Field, Lookup, PairsOf;
  var ent := EntryOf(Obj([Pair("from", Str("0x1111111111111111111111111111111111111111")),
                      Pair("to", Str("0x2222222222222222222222222222222222222222")),
                      Pair("token", Str("0x3333333333333333333333333333333333333333")),
                      Pair("nonce", Str("0xabababababababababababababababababababababababababababababababab")),
                      Pair("value", Str("0500")),
                      Pair("validBefore", Str("1700003600")),
                      Pair("chain_id", Str("084532")),
                      Pair("signed_at", Num("1700000000")),
                      Pair("status", Str("settled"))]));
  assert ent.status == "settled";
}
lemma HelperPinsCovered()
{
  reveal Covered, ValCovered, PairsCovered, ItemsCovered, IsAsciiStr,
    NumTextOk, ScanDigits, IsDigit, DigitVal, Pow10, KeyInPairs,
    UniqueKeys;
  assert Covered(Str("abc"));
  assert !Covered(Str([233 as char]));
  assert ScanDigits("21") == Scan(21, "", 2);
  assert ScanDigits("999") == Scan(999, "", 3);
  assert NumTextOk("1e+21");
  assert !NumTextOk("1e999");
  assert Covered(Num("1e+21"));
  assert !Covered(Num("1e999"));
  assert !Covered(Obj([Pair("a", Null), Pair("a", Null)]));
  assert Covered(Obj([Pair("a", Arr([Num("1"), Str("x")]))]));
}
lemma ExampleMissingAuthorization()
{
  reveal SpecOutOf, SpecValidate, SpecVAuth, SpecVDomain, SpecVPolicy,
    SpecVLedger, DropNull, DropNullPairs, Field, Lookup, PairsOf,
    UnknownKeys, UnknownKeysScan, ContainsStr, UnknownRefusals, IsObj,
    ScopeNote;
  var o := SpecOutOf(Obj([]));
  assert o.Done?;
  assert o.decision == "INDETERMINATE";
  assert |o.refusals| == 1;
  assert o.refusals[0].code == "MISSING_OBJECT";
  assert o.flags == ["INPUT_REFUSED"];
}
lemma ExampleOutside()
{
  reveal Covered, ValCovered, IsAsciiStr;
  assert !Covered(Str([233 as char]));
}
