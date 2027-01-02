// Bulk disbursement integrity attestation model over exact integers.
// Reconciles per-payee disbursement records against an authorized control
// total in count and value, validates optional salted commitment schemes,
// groups duplicate-candidate clusters, checks sender-side and destination-tier
// limits plus split-payment candidates, and evaluates roster movement against
// an optional prior-run payee roster.

datatype StrInput =
  | SStr(s: seq<char>)
  | SMissing
  | SNull
  | SWrongType

datatype AnyVal =
  | AMissing
  | ANull
  | ANum(r: real)
  | ANaN
  | APosInf
  | ANegInf
  | AStr(s: seq<char>)
  | AOther(typeName: seq<char>, strRepr: seq<char>)

datatype OptInt =
  | NoInt
  | SomeInt(v: int)

datatype OptStr =
  | NoStr
  | SomeStr(s: seq<char>)

datatype Supplied =
  | SupNull
  | SupStr(s: seq<char>)
  | SupNum(r: real)
  | SupNaN
  | SupPosInf
  | SupNegInf

datatype AuthInput =
  | NoAuth
  | AuthObj(payee_count: AnyVal, total_minor_units: AnyVal)

datatype PayeeRecIn = PayeeRecIn(
  payee_ref: StrInput,
  amount_minor_units: AnyVal,
  duplicate_key: StrInput,
  destination_tier_limit_minor_units: AnyVal
)

datatype PayeeRecsInput =
  | RecsNotArr
  | RecsArr(items: seq<PayeeRecIn>)

datatype ExclusionIn = ExclusionIn(
  payee_ref: StrInput,
  reason_code: StrInput
)

datatype ExclusionsInput =
  | ExclNotArr
  | ExclArr(items: seq<ExclusionIn>)

datatype PriorInput =
  | PriorMissing
  | PriorNull
  | PriorArr(items: seq<StrInput>)
  | PriorNotArr(typeName: seq<char>)

datatype ExclusionOut = ExclusionOut(
  payee_ref: seq<char>,
  reason_code: seq<char>
)

datatype DupCluster = DupCluster(
  duplicate_key: seq<char>,
  payee_refs: seq<seq<char>>,
  member_count: int
)

datatype LimitBreach = LimitBreach(
  payee_ref: seq<char>,
  kind: seq<char>,
  amount_minor_units: int,
  amount_display: seq<char>,
  limit_minor_units: int
)

datatype RunBreach = RunBreach(
  kind: seq<char>,
  total_minor_units: int,
  total_display: seq<char>,
  limit_minor_units: int
)

datatype OptRunBreach =
  | NoRunBreach
  | SomeRunBreach(b: RunBreach)

datatype DestCapBreach = DestCapBreach(
  payee_ref: seq<char>,
  kind: seq<char>,
  amount_minor_units: int,
  amount_display: seq<char>,
  destination_tier_limit_minor_units: int
)

datatype SplitCandidate = SplitCandidate(
  payee_ref: seq<char>,
  payment_count: int,
  total_minor_units: int,
  total_display: seq<char>,
  limit_minor_units: int
)

datatype RejectedInput = RejectedInput(
  loc: seq<char>,
  reason: seq<char>,
  supplied: Supplied
)

datatype ParsedRec = ParsedRec(
  payee_ref: seq<char>,
  amount_minor_units: int,
  duplicate_key: OptStr,
  destination_tier_limit_minor_units: OptInt
)

datatype Out = Out(
  run_reference: OptStr,
  as_of: OptStr,
  currency: seq<char>,
  authorized_payee_count: int,
  authorized_total_minor_units: int,
  authorized_total_display: seq<char>,
  reconciled_record_count: int,
  reconciled_total_minor_units: int,
  reconciled_total_display: seq<char>,
  count_break: int,
  value_break_minor_units: int,
  value_break_display: seq<char>,
  control_total_reconciled: bool,
  declared_exclusions: seq<ExclusionOut>,
  duplicate_candidate_cluster_count: int,
  duplicate_candidate_clusters: seq<DupCluster>,
  per_payee_limit_minor_units: OptInt,
  per_run_limit_minor_units: OptInt,
  limit_breaches: seq<LimitBreach>,
  per_run_limit_breach: OptRunBreach,
  has_limit_breach: bool,
  destination_cap_breaches: seq<DestCapBreach>,
  has_destination_cap_breach: bool,
  split_payment_candidates: seq<SplitCandidate>,
  roster_movement_verifiable: bool,
  prior_run_payee_count: int,
  new_this_run: seq<seq<char>>,
  absent_this_run: seq<seq<char>>,
  has_roster_movement: bool,
  rejected_inputs: seq<RejectedInput>,
  rationale: seq<seq<char>>,
  note: seq<char>
)

const MAX_SAFE_INT: int := 9007199254740991
const MIN_SAFE_INT: int := -9007199254740991
const SHA256_SALTED_SCHEME: seq<char> := "sha256-salted@1"
const UNKNOWN_SCHEME_REASON: seq<char> := "unknown commitment scheme -- \"sha256-salted@1\" is the sole scheme accepted (SPEC.md " + [0x00A7 as char] + "25.1); every declared duplicate_key in this run is excluded rather than trusted as opaque"
const NOTE_TEXT: seq<char> := "Deterministic bulk disbursement integrity attestation over a caller-supplied authorization, per-payee record set, declared exclusions, and prior-run roster. Attests control-total reconciliation in count and value, surfaces duplicate-candidate clusters and split-payment candidates by the caller's own opaque keys, and reports roster movement -- all as candidates and observations for a human reviewer, never as findings of fraud, misconduct, or ineligible beneficiaries."

function IsJsSpace(c: char): bool
{
  var cp := c as int;
  (0x0009 <= cp <= 0x000D) ||
  cp == 0x0020 ||
  cp == 0x00A0 ||
  cp == 0x1680 ||
  (0x2000 <= cp <= 0x200A) ||
  cp == 0x2028 ||
  cp == 0x2029 ||
  cp == 0x202F ||
  cp == 0x205F ||
  cp == 0x3000 ||
  cp == 0xFEFF
}

function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else if IsJsSpace(s[0]) then TrimLeft(s[1..])
  else s
}

function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else if IsJsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1])
  else s
}

function {:opaque} JsTrim(s: seq<char>): seq<char>
{
  TrimRight(TrimLeft(s))
}

function TrimStr(x: StrInput): seq<char>
{
  match x {
    case SStr(s) => JsTrim(s)
    case _ => ""
  }
}

function NonEmpty(x: StrInput): bool
{
  match x {
    case SStr(s) => |JsTrim(s)| > 0
    case _ => false
  }
}

function UpperChar(c: char): char
{
  if 'a' <= c <= 'z' then ((c as int) - 32) as char else c
}

function {:opaque} ToUpperAscii(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else [UpperChar(s[0])] + ToUpperAscii(s[1..])
}

function IsDigit(c: char): bool
{
  '0' <= c <= '9'
}

function {:opaque} IsIsoDate(s: seq<char>): bool
{
  |s| == 10 &&
  IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) &&
  s[4] == '-' &&
  IsDigit(s[5]) && IsDigit(s[6]) &&
  s[7] == '-' &&
  IsDigit(s[8]) && IsDigit(s[9])
}

function IsLowerHex(c: char): bool
{
  ('0' <= c <= '9') || ('a' <= c <= 'f')
}

function IsSha256Commitment(s: seq<char>): bool
{
  |s| == 71 &&
  s[0..7] == "sha256:" &&
  forall i :: 7 <= i < 71 ==> IsLowerHex(s[i])
}

function {:opaque} NatToStr(n: nat): seq<char>
  decreases n
{
  if n < 10 then [((n + 48) as char)]
  else NatToStr(n / 10) + [((n % 10 + 48) as char)]
}

function {:opaque} IntToStr(n: int): seq<char>
{
  if n < 0 then "-" + NatToStr(-n) else NatToStr(n)
}

function {:opaque} DisplayMinor(minor: int): seq<char>
{
  var neg := minor < 0;
  var abs := if neg then -minor else minor;
  var whole := abs / 100;
  var frac := abs % 100;
  var fracStr := if frac < 10 then "0" + NatToStr(frac) else NatToStr(frac);
  (if neg then "-" else "") + NatToStr(whole) + "." + fracStr
}

function IsSafeIntReal(r: real): bool
{
  var n := r.Floor;
  (n as real) == r && MIN_SAFE_INT <= n <= MAX_SAFE_INT
}

function IsNonNegIntReal(r: real): bool
{
  var n := r.Floor;
  (n as real) == r && n >= 0
}

function MinorUnitsVal(v: AnyVal): int
{
  match v {
    case ANum(r) => if IsSafeIntReal(r) then r.Floor else 0
    case _ => 0
  }
}

function {:opaque} MinorUnitsRej(v: AnyVal, loc: seq<char>): seq<RejectedInput>
{
  match v {
    case AMissing => [RejectedInput(loc, "absent", SupNull)]
    case ANull => [RejectedInput(loc, "absent", SupNull)]
    case AStr(s) =>
      if s == "" then [RejectedInput(loc, "absent", SupNull)]
      else [RejectedInput(loc, "expected an integer number of minor units, got string", SupStr(s))]
    case ANum(r) =>
      if IsSafeIntReal(r) then []
      else [RejectedInput(loc, "not a safe integer number of minor units", SupNum(r))]
    case ANaN => [RejectedInput(loc, "not a safe integer number of minor units", SupStr("NaN"))]
    case APosInf => [RejectedInput(loc, "not a safe integer number of minor units", SupStr("Infinity"))]
    case ANegInf => [RejectedInput(loc, "not a safe integer number of minor units", SupStr("-Infinity"))]
    case AOther(typeName, strRepr) =>
      [RejectedInput(loc, "expected an integer number of minor units, got " + typeName, SupStr(strRepr))]
  }
}

function CountVal(v: AnyVal): int
{
  match v {
    case ANum(r) => if IsNonNegIntReal(r) then r.Floor else 0
    case _ => 0
  }
}

function {:opaque} CountRej(v: AnyVal, loc: seq<char>): seq<RejectedInput>
{
  match v {
    case AMissing => [RejectedInput(loc, "expected a non-negative integer count", SupStr("undefined"))]
    case ANull => [RejectedInput(loc, "expected a non-negative integer count", SupStr("null"))]
    case AStr(s) => [RejectedInput(loc, "expected a non-negative integer count", SupStr(s))]
    case ANum(r) =>
      if IsNonNegIntReal(r) then []
      else [RejectedInput(loc, "expected a non-negative integer count", SupNum(r))]
    case ANaN => [RejectedInput(loc, "expected a non-negative integer count", SupNaN)]
    case APosInf => [RejectedInput(loc, "expected a non-negative integer count", SupPosInf)]
    case ANegInf => [RejectedInput(loc, "expected a non-negative integer count", SupNegInf)]
    case AOther(_, strRepr) => [RejectedInput(loc, "expected a non-negative integer count", SupStr(strRepr))]
  }
}

function LimitVal(v: AnyVal): OptInt
{
  match v {
    case ANum(r) => if IsSafeIntReal(r) && r.Floor > 0 then SomeInt(r.Floor) else NoInt
    case _ => NoInt
  }
}

function {:opaque} LimitRej(v: AnyVal, loc: seq<char>): seq<RejectedInput>
{
  match v {
    case AMissing => []
    case ANull => []
    case AStr(s) => [RejectedInput(loc, "present but not a positive integer number of minor units", SupStr(s))]
    case ANum(r) =>
      if IsSafeIntReal(r) && r.Floor > 0 then []
      else [RejectedInput(loc, "present but not a positive integer number of minor units", SupNum(r))]
    case ANaN => [RejectedInput(loc, "present but not a positive integer number of minor units", SupNaN)]
    case APosInf => [RejectedInput(loc, "present but not a positive integer number of minor units", SupPosInf)]
    case ANegInf => [RejectedInput(loc, "present but not a positive integer number of minor units", SupNegInf)]
    case AOther(_, strRepr) =>
      [RejectedInput(loc, "present but not a positive integer number of minor units", SupStr(strRepr))]
  }
}

function DistinctStringsAcc(xs: seq<seq<char>>, seen: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then seen
  else if xs[0] in seen then DistinctStringsAcc(xs[1..], seen)
  else DistinctStringsAcc(xs[1..], seen + [xs[0]])
}

function {:opaque} DistinctStrings(xs: seq<seq<char>>): seq<seq<char>>
{
  DistinctStringsAcc(xs, [])
}

function {:opaque} FilterNotIn(xs: seq<seq<char>>, excl: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then []
  else if xs[0] in excl then FilterNotIn(xs[1..], excl)
  else [xs[0]] + FilterNotIn(xs[1..], excl)
}

function ExtractPriorItems(xs: seq<StrInput>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then []
  else if NonEmpty(xs[0]) then [TrimStr(xs[0])] + ExtractPriorItems(xs[1..])
  else ExtractPriorItems(xs[1..])
}

function {:opaque} ExtractPriorRoster(p: PriorInput): seq<seq<char>>
{
  match p {
    case PriorArr(xs) => ExtractPriorItems(xs)
    case _ => []
  }
}

function ParseRecord(r: PayeeRecIn, i: nat, declaredScheme: OptStr): ParsedRec
{
  var pref := if NonEmpty(r.payee_ref) then TrimStr(r.payee_ref) else "UNLABELLED-" + IntToStr(i + 1);
  var amt := MinorUnitsVal(r.amount_minor_units);
  var rawDk := if NonEmpty(r.duplicate_key) then SomeStr(TrimStr(r.duplicate_key)) else NoStr;
  var dk := if rawDk.SomeStr? && declaredScheme.SomeStr? then
    if declaredScheme.s != SHA256_SALTED_SCHEME then NoStr
    else if !IsSha256Commitment(rawDk.s) then NoStr
    else rawDk
  else rawDk;
  var cap := LimitVal(r.destination_tier_limit_minor_units);
  ParsedRec(pref, amt, dk, cap)
}

function ParseRecordRej(r: PayeeRecIn, i: nat, declaredScheme: OptStr): seq<RejectedInput>
{
  var prefix := "payee_records[" + IntToStr(i) + "]";
  var refRej := if !NonEmpty(r.payee_ref) then [RejectedInput(prefix + ".payee_ref", "absent", SupNull)] else [];
  var amtRej := MinorUnitsRej(r.amount_minor_units, prefix + ".amount_minor_units");
  var rawDk := if NonEmpty(r.duplicate_key) then SomeStr(TrimStr(r.duplicate_key)) else NoStr;
  var dkRej := if rawDk.SomeStr? && declaredScheme.SomeStr? then
    if declaredScheme.s != SHA256_SALTED_SCHEME then
      [RejectedInput(prefix + ".duplicate_key", "declared duplicate_key_commitment_scheme \"" + declaredScheme.s + "\" is not a known commitment scheme", SupStr(rawDk.s))]
    else if !IsSha256Commitment(rawDk.s) then
      [RejectedInput(prefix + ".duplicate_key", "declared commitment_scheme \"sha256-salted@1\" but the value is not a well-formed sha256: commitment (^sha256:[0-9a-f]{64}$)", SupStr(rawDk.s))]
    else []
  else [];
  var capRej := LimitRej(r.destination_tier_limit_minor_units, prefix + ".destination_tier_limit_minor_units");
  refRej + amtRej + dkRej + capRej
}

function {:opaque} ParseAllRecords(rs: seq<PayeeRecIn>, declaredScheme: OptStr, idx: nat): seq<ParsedRec>
  requires idx <= |rs|
  decreases |rs| - idx
{
  if idx == |rs| then []
  else [ParseRecord(rs[idx], idx, declaredScheme)] + ParseAllRecords(rs, declaredScheme, idx + 1)
}

function {:opaque} ParseAllRecordsRej(rs: seq<PayeeRecIn>, declaredScheme: OptStr, idx: nat): seq<RejectedInput>
  requires idx <= |rs|
  decreases |rs| - idx
{
  if idx == |rs| then []
  else ParseRecordRej(rs[idx], idx, declaredScheme) + ParseAllRecordsRej(rs, declaredScheme, idx + 1)
}

function ParsedRecordsInput(payee_records_in: PayeeRecsInput, scheme_in: StrInput): seq<ParsedRec>
{
  var declaredScheme := if NonEmpty(scheme_in) then SomeStr(TrimStr(scheme_in)) else NoStr;
  match payee_records_in {
    case RecsNotArr => []
    case RecsArr(rs) => ParseAllRecords(rs, declaredScheme, 0)
  }
}

function {:opaque} ParseAllExclusionsRej(es: seq<ExclusionIn>, idx: nat): seq<RejectedInput>
  requires idx <= |es|
  decreases |es| - idx
{
  if idx == |es| then []
  else
    (if !NonEmpty(es[idx].reason_code) then
      [RejectedInput("declared_exclusions[" + IntToStr(idx) + "].reason_code", "absent", SupNull)]
     else [])
    + ParseAllExclusionsRej(es, idx + 1)
}

function {:opaque} SumAmounts(rs: seq<ParsedRec>): int
  decreases |rs|
{
  if |rs| == 0 then 0 else rs[0].amount_minor_units + SumAmounts(rs[1..])
}

function {:opaque} AllRefs(rs: seq<ParsedRec>): seq<seq<char>>
  decreases |rs|
{
  if |rs| == 0 then [] else [rs[0].payee_ref] + AllRefs(rs[1..])
}

function {:opaque} NonNullDupKeys(rs: seq<ParsedRec>): seq<seq<char>>
  decreases |rs|
{
  if |rs| == 0 then []
  else match rs[0].duplicate_key {
    case SomeStr(k) => [k] + NonNullDupKeys(rs[1..])
    case NoStr => NonNullDupKeys(rs[1..])
  }
}

function RefsForDupKey(rs: seq<ParsedRec>, key: seq<char>): seq<seq<char>>
  decreases |rs|
{
  if |rs| == 0 then []
  else match rs[0].duplicate_key {
    case SomeStr(k) =>
      if k == key then [rs[0].payee_ref] + RefsForDupKey(rs[1..], key)
      else RefsForDupKey(rs[1..], key)
    case NoStr => RefsForDupKey(rs[1..], key)
  }
}

function {:opaque} BuildDupClustersFromKeys(rs: seq<ParsedRec>, keys: seq<seq<char>>): seq<DupCluster>
  decreases |keys|
{
  if |keys| == 0 then []
  else
    var refs := RefsForDupKey(rs, keys[0]);
    var rest := BuildDupClustersFromKeys(rs, keys[1..]);
    if |refs| > 1 then [DupCluster(keys[0], refs, |refs|)] + rest else rest
}

function RecsForPayee(rs: seq<ParsedRec>, ref: seq<char>): seq<ParsedRec>
  decreases |rs|
{
  if |rs| == 0 then []
  else if rs[0].payee_ref == ref then [rs[0]] + RecsForPayee(rs[1..], ref)
  else RecsForPayee(rs[1..], ref)
}

function AnySingleOverLimit(rs: seq<ParsedRec>, lim: int): bool
  decreases |rs|
{
  if |rs| == 0 then false
  else rs[0].amount_minor_units > lim || AnySingleOverLimit(rs[1..], lim)
}

function {:opaque} BuildLimitBreachesFromRefs(rs: seq<ParsedRec>, refs: seq<seq<char>>, lim: int): seq<LimitBreach>
  decreases |refs|
{
  if |refs| == 0 then []
  else
    var grp := RecsForPayee(rs, refs[0]);
    var tot := SumAmounts(grp);
    var rest := BuildLimitBreachesFromRefs(rs, refs[1..], lim);
    if AnySingleOverLimit(grp, lim) then
      [LimitBreach(refs[0], "single_payment_over_limit", tot, DisplayMinor(tot), lim)] + rest
    else rest
}

function {:opaque} BuildSplitCandidatesFromRefs(rs: seq<ParsedRec>, refs: seq<seq<char>>, lim: int): seq<SplitCandidate>
  decreases |refs|
{
  if |refs| == 0 then []
  else
    var grp := RecsForPayee(rs, refs[0]);
    var tot := SumAmounts(grp);
    var rest := BuildSplitCandidatesFromRefs(rs, refs[1..], lim);
    if !AnySingleOverLimit(grp, lim) && |grp| > 1 && tot > lim then
      [SplitCandidate(refs[0], |grp|, tot, DisplayMinor(tot), lim)] + rest
    else rest
}

function DeclaredCaps(rs: seq<ParsedRec>): seq<int>
  decreases |rs|
{
  if |rs| == 0 then []
  else match rs[0].destination_tier_limit_minor_units {
    case SomeInt(c) => [c] + DeclaredCaps(rs[1..])
    case NoInt => DeclaredCaps(rs[1..])
  }
}

function MinSeqInt(xs: seq<int>): int
  requires |xs| > 0
  decreases |xs|
{
  if |xs| == 1 then xs[0]
  else
    var m := MinSeqInt(xs[1..]);
    if xs[0] < m then xs[0] else m
}

function {:opaque} BuildDestCapBreachesFromRefs(rs: seq<ParsedRec>, refs: seq<seq<char>>): seq<DestCapBreach>
  decreases |refs|
{
  if |refs| == 0 then []
  else
    var grp := RecsForPayee(rs, refs[0]);
    var caps := DeclaredCaps(grp);
    var rest := BuildDestCapBreachesFromRefs(rs, refs[1..]);
    if |caps| > 0 then
      var minCap := MinSeqInt(caps);
      var tot := SumAmounts(grp);
      if tot > minCap then
        [DestCapBreach(refs[0], "destination_cap_breach", tot, DisplayMinor(tot), minCap)] + rest
      else rest
    else rest
}

method ParseRecordsLoop(rs: seq<PayeeRecIn>, declaredScheme: OptStr) returns (recs: seq<ParsedRec>, recsRej: seq<RejectedInput>)
  ensures |recs| == |rs|
  ensures recs == ParseAllRecords(rs, declaredScheme, 0)
  ensures recsRej == ParseAllRecordsRej(rs, declaredScheme, 0)
{
  reveal ParseAllRecords, ParseAllRecordsRej;
  recs := [];
  recsRej := [];
  var ri := |rs|;
  while ri > 0
    invariant 0 <= ri <= |rs|
    invariant |recs| == |rs| - ri
    invariant recs == ParseAllRecords(rs, declaredScheme, ri)
    invariant recsRej == ParseAllRecordsRej(rs, declaredScheme, ri)
    decreases ri
  {
    ri := ri - 1;
    recs := [ParseRecord(rs[ri], ri, declaredScheme)] + recs;
    recsRej := ParseRecordRej(rs[ri], ri, declaredScheme) + recsRej;
  }
}

method SumAmountsLoop(recs: seq<ParsedRec>) returns (total: int)
  ensures total == SumAmounts(recs)
{
  reveal SumAmounts;
  var si := |recs|;
  total := 0;
  while si > 0
    invariant 0 <= si <= |recs|
    invariant total == SumAmounts(recs[si..])
    decreases si
  {
    si := si - 1;
    assert recs[si..][0] == recs[si];
    assert recs[si..][1..] == recs[si + 1..];
    total := recs[si].amount_minor_units + total;
  }
  assert recs[0..] == recs;
}

method ParseExclusionsLoop(es: seq<ExclusionIn>) returns (exclOut: seq<ExclusionOut>, exclRej: seq<RejectedInput>)
  ensures exclOut == seq(|es|, i requires 0 <= i < |es| =>
    ExclusionOut(
      if NonEmpty(es[i].payee_ref) then TrimStr(es[i].payee_ref) else "UNLABELLED-EXCLUSION-" + IntToStr(i + 1),
      if NonEmpty(es[i].reason_code) then TrimStr(es[i].reason_code) else "unclassified"
    ))
  ensures exclRej == ParseAllExclusionsRej(es, 0)
{
  reveal ParseAllExclusionsRej;
  exclOut := [];
  exclRej := [];
  var ei := |es|;
  while ei > 0
    invariant 0 <= ei <= |es|
    invariant |exclOut| == |es| - ei
    invariant forall j :: 0 <= j < |exclOut| ==>
      exclOut[j] == ExclusionOut(
        if NonEmpty(es[ei + j].payee_ref) then TrimStr(es[ei + j].payee_ref) else "UNLABELLED-EXCLUSION-" + IntToStr(ei + j + 1),
        if NonEmpty(es[ei + j].reason_code) then TrimStr(es[ei + j].reason_code) else "unclassified"
      )
    invariant exclRej == ParseAllExclusionsRej(es, ei)
    decreases ei
  {
    ei := ei - 1;
    var e := es[ei];
    var epref := if NonEmpty(e.payee_ref) then TrimStr(e.payee_ref) else "UNLABELLED-EXCLUSION-" + IntToStr(ei + 1);
    var ereason := if NonEmpty(e.reason_code) then TrimStr(e.reason_code) else "unclassified";
    if !NonEmpty(e.reason_code) {
      exclRej := [RejectedInput("declared_exclusions[" + IntToStr(ei) + "].reason_code", "absent", SupNull)] + exclRej;
    }
    exclOut := [ExclusionOut(epref, ereason)] + exclOut;
  }
  assert exclOut == seq(|es|, i requires 0 <= i < |es| =>
    ExclusionOut(
      if NonEmpty(es[i].payee_ref) then TrimStr(es[i].payee_ref) else "UNLABELLED-EXCLUSION-" + IntToStr(i + 1),
      if NonEmpty(es[i].reason_code) then TrimStr(es[i].reason_code) else "unclassified"
    ));
}

method DistinctStringsLoop(xs: seq<seq<char>>) returns (distinct: seq<seq<char>>)
  ensures distinct == DistinctStrings(xs)
{
  reveal DistinctStrings;
  distinct := [];
  var di := 0;
  while di < |xs|
    invariant 0 <= di <= |xs|
    invariant DistinctStringsAcc(xs[di..], distinct) == DistinctStrings(xs)
    decreases |xs| - di
  {
    assert xs[di..][0] == xs[di];
    assert xs[di..][1..] == xs[di + 1..];
    if !(xs[di] in distinct) {
      distinct := distinct + [xs[di]];
    }
    di := di + 1;
  }
  assert xs[|xs|..] == [];
}

method BuildDupClustersLoop(recs: seq<ParsedRec>, dupKeys: seq<seq<char>>) returns (dupClusters: seq<DupCluster>)
  ensures dupClusters == BuildDupClustersFromKeys(recs, dupKeys)
{
  reveal BuildDupClustersFromKeys;
  dupClusters := [];
  var ki := |dupKeys|;
  while ki > 0
    invariant 0 <= ki <= |dupKeys|
    invariant dupClusters == BuildDupClustersFromKeys(recs, dupKeys[ki..])
    decreases ki
  {
    ki := ki - 1;
    assert dupKeys[ki..][0] == dupKeys[ki];
    assert dupKeys[ki..][1..] == dupKeys[ki + 1..];
    var refs := RefsForDupKey(recs, dupKeys[ki]);
    if |refs| > 1 {
      dupClusters := [DupCluster(dupKeys[ki], refs, |refs|)] + dupClusters;
    }
  }
  assert dupKeys[0..] == dupKeys;
}

method BuildLimitAndSplitLoop(recs: seq<ParsedRec>, uniquePayees: seq<seq<char>>, lim: int) returns (limitBreaches: seq<LimitBreach>, splitCandidates: seq<SplitCandidate>)
  ensures limitBreaches == BuildLimitBreachesFromRefs(recs, uniquePayees, lim)
  ensures splitCandidates == BuildSplitCandidatesFromRefs(recs, uniquePayees, lim)
{
  reveal BuildLimitBreachesFromRefs, BuildSplitCandidatesFromRefs;
  limitBreaches := [];
  splitCandidates := [];
  var pi := |uniquePayees|;
  while pi > 0
    invariant 0 <= pi <= |uniquePayees|
    invariant limitBreaches == BuildLimitBreachesFromRefs(recs, uniquePayees[pi..], lim)
    invariant splitCandidates == BuildSplitCandidatesFromRefs(recs, uniquePayees[pi..], lim)
    decreases pi
  {
    pi := pi - 1;
    assert uniquePayees[pi..][0] == uniquePayees[pi];
    assert uniquePayees[pi..][1..] == uniquePayees[pi + 1..];
    var pref := uniquePayees[pi];
    var grp := RecsForPayee(recs, pref);
    var tot := SumAmounts(grp);
    if AnySingleOverLimit(grp, lim) {
      limitBreaches := [LimitBreach(pref, "single_payment_over_limit", tot, DisplayMinor(tot), lim)] + limitBreaches;
    } else if |grp| > 1 && tot > lim {
      splitCandidates := [SplitCandidate(pref, |grp|, tot, DisplayMinor(tot), lim)] + splitCandidates;
    }
  }
  assert uniquePayees[0..] == uniquePayees;
}

method BuildDestCapBreachesLoop(recs: seq<ParsedRec>, uniquePayees: seq<seq<char>>) returns (destCapBreaches: seq<DestCapBreach>)
  ensures destCapBreaches == BuildDestCapBreachesFromRefs(recs, uniquePayees)
{
  reveal BuildDestCapBreachesFromRefs;
  destCapBreaches := [];
  var ci := |uniquePayees|;
  while ci > 0
    invariant 0 <= ci <= |uniquePayees|
    invariant destCapBreaches == BuildDestCapBreachesFromRefs(recs, uniquePayees[ci..])
    decreases ci
  {
    ci := ci - 1;
    assert uniquePayees[ci..][0] == uniquePayees[ci];
    assert uniquePayees[ci..][1..] == uniquePayees[ci + 1..];
    var pref := uniquePayees[ci];
    var grp := RecsForPayee(recs, pref);
    var caps := DeclaredCaps(grp);
    if |caps| > 0 {
      var minCap := MinSeqInt(caps);
      var tot := SumAmounts(grp);
      if tot > minCap {
        destCapBreaches := [DestCapBreach(pref, "destination_cap_breach", tot, DisplayMinor(tot), minCap)] + destCapBreaches;
      }
    }
  }
  assert uniquePayees[0..] == uniquePayees;
}

method ParseRecordsInputLoop(payee_records_in: PayeeRecsInput, declaredScheme: OptStr) returns (recs: seq<ParsedRec>, recsRej: seq<RejectedInput>)
  ensures |recs| == (match payee_records_in { case RecsNotArr => 0 case RecsArr(rs) => |rs| })
  ensures recs == (match payee_records_in { case RecsNotArr => [] case RecsArr(rs) => ParseAllRecords(rs, declaredScheme, 0) })
  ensures recsRej == (match payee_records_in { case RecsNotArr => [] case RecsArr(rs) => ParseAllRecordsRej(rs, declaredScheme, 0) })
{
  match payee_records_in {
    case RecsNotArr =>
      recs := [];
      recsRej := [];
    case RecsArr(rs) =>
      recs, recsRej := ParseRecordsLoop(rs, declaredScheme);
  }
}

method ParseExclusionsInputLoop(exclusions_in: ExclusionsInput) returns (exclOut: seq<ExclusionOut>, exclRej: seq<RejectedInput>)
  ensures exclOut == (match exclusions_in {
    case ExclNotArr => []
    case ExclArr(es) => seq(|es|, i requires 0 <= i < |es| =>
      ExclusionOut(
        if NonEmpty(es[i].payee_ref) then TrimStr(es[i].payee_ref) else "UNLABELLED-EXCLUSION-" + IntToStr(i + 1),
        if NonEmpty(es[i].reason_code) then TrimStr(es[i].reason_code) else "unclassified"
      ))
  })
  ensures exclRej == (match exclusions_in {
    case ExclNotArr => []
    case ExclArr(es) => ParseAllExclusionsRej(es, 0)
  })
{
  match exclusions_in {
    case ExclNotArr =>
      exclOut := [];
      exclRej := [];
    case ExclArr(es) =>
      exclOut, exclRej := ParseExclusionsLoop(es);
  }
}

method BuildLimitAndSplitInputLoop(recs: seq<ParsedRec>, uniquePayees: seq<seq<char>>, perPayeeLimit: OptInt) returns (limitBreaches: seq<LimitBreach>, splitCandidates: seq<SplitCandidate>)
  ensures limitBreaches == (match perPayeeLimit {
    case NoInt => []
    case SomeInt(lim) => BuildLimitBreachesFromRefs(recs, uniquePayees, lim)
  })
  ensures splitCandidates == (match perPayeeLimit {
    case NoInt => []
    case SomeInt(lim) => BuildSplitCandidatesFromRefs(recs, uniquePayees, lim)
  })
{
  match perPayeeLimit {
    case NoInt =>
      limitBreaches := [];
      splitCandidates := [];
    case SomeInt(lim) =>
      limitBreaches, splitCandidates := BuildLimitAndSplitLoop(recs, uniquePayees, lim);
  }
}

method {:vcs_split_on_every_assert} TwinCompute(
  run_reference_in: StrInput,
  as_of_in: StrInput,
  currency_in: StrInput,
  auth_in: AuthInput,
  per_payee_limit_in: AnyVal,
  per_run_limit_in: AnyVal,
  scheme_in: StrInput,
  payee_records_in: PayeeRecsInput,
  exclusions_in: ExclusionsInput,
  prior_in: PriorInput
) returns (o: Out)
  ensures o.run_reference == (if NonEmpty(run_reference_in) then SomeStr(TrimStr(run_reference_in)) else NoStr)
  ensures o.as_of == (match as_of_in { case SStr(s) => if IsIsoDate(s) then SomeStr(s) else NoStr case _ => NoStr })
  ensures o.currency == (if NonEmpty(currency_in) then ToUpperAscii(TrimStr(currency_in)) else "USD")
  ensures o.authorized_payee_count == (match auth_in { case NoAuth => 0 case AuthObj(pc, _) => match pc { case ANum(r) => if IsNonNegIntReal(r) then r.Floor else 0 case _ => 0 } })
  ensures o.authorized_total_minor_units == (match auth_in { case NoAuth => 0 case AuthObj(_, tm) => match tm { case ANum(r) => if IsSafeIntReal(r) then r.Floor else 0 case _ => 0 } })
  ensures o.authorized_total_display == DisplayMinor(o.authorized_total_minor_units)
  ensures o.reconciled_record_count == (match payee_records_in { case RecsNotArr => 0 case RecsArr(rs) => |rs| })
  ensures o.reconciled_total_minor_units == SumAmounts(ParsedRecordsInput(payee_records_in, scheme_in))
  ensures o.reconciled_total_display == DisplayMinor(o.reconciled_total_minor_units)
  ensures o.count_break == o.reconciled_record_count - o.authorized_payee_count
  ensures o.value_break_minor_units == o.reconciled_total_minor_units - o.authorized_total_minor_units
  ensures o.value_break_display == DisplayMinor(o.value_break_minor_units)
  ensures o.control_total_reconciled == (o.count_break == 0 && o.value_break_minor_units == 0)
  ensures o.declared_exclusions == (match exclusions_in { case ExclNotArr => [] case ExclArr(es) => seq(|es|, i requires 0 <= i < |es| => ExclusionOut( if NonEmpty(es[i].payee_ref) then TrimStr(es[i].payee_ref) else "UNLABELLED-EXCLUSION-" + IntToStr(i + 1), if NonEmpty(es[i].reason_code) then TrimStr(es[i].reason_code) else "unclassified" )) })
  ensures o.duplicate_candidate_cluster_count == |o.duplicate_candidate_clusters|
  ensures o.duplicate_candidate_clusters == BuildDupClustersFromKeys( ParsedRecordsInput(payee_records_in, scheme_in), DistinctStrings(NonNullDupKeys(ParsedRecordsInput(payee_records_in, scheme_in))) )
  ensures o.per_payee_limit_minor_units == (match per_payee_limit_in { case ANum(r) => if IsSafeIntReal(r) && r.Floor > 0 then SomeInt(r.Floor) else NoInt case _ => NoInt })
  ensures o.per_run_limit_minor_units == (match per_run_limit_in { case ANum(r) => if IsSafeIntReal(r) && r.Floor > 0 then SomeInt(r.Floor) else NoInt case _ => NoInt })
  ensures o.limit_breaches == (match o.per_payee_limit_minor_units { case NoInt => [] case SomeInt(lim) => BuildLimitBreachesFromRefs( ParsedRecordsInput(payee_records_in, scheme_in), DistinctStrings(AllRefs(ParsedRecordsInput(payee_records_in, scheme_in))), lim ) })
  ensures o.per_run_limit_breach == ( if o.per_run_limit_minor_units.SomeInt? && o.reconciled_total_minor_units > o.per_run_limit_minor_units.v then SomeRunBreach(RunBreach("run_total_over_limit", o.reconciled_total_minor_units, DisplayMinor(o.reconciled_total_minor_units), o.per_run_limit_minor_units.v)) else NoRunBreach )
  ensures o.has_limit_breach == (|o.limit_breaches| > 0 || o.per_run_limit_breach.SomeRunBreach?)
  ensures o.destination_cap_breaches == BuildDestCapBreachesFromRefs( ParsedRecordsInput(payee_records_in, scheme_in), DistinctStrings(AllRefs(ParsedRecordsInput(payee_records_in, scheme_in))) )
  ensures o.has_destination_cap_breach == (|o.destination_cap_breaches| > 0)
  ensures o.split_payment_candidates == (match o.per_payee_limit_minor_units { case NoInt => [] case SomeInt(lim) => BuildSplitCandidatesFromRefs( ParsedRecordsInput(payee_records_in, scheme_in), DistinctStrings(AllRefs(ParsedRecordsInput(payee_records_in, scheme_in))), lim ) })
  ensures o.roster_movement_verifiable == (!(prior_in.PriorMissing? || prior_in.PriorNull?))
  ensures o.prior_run_payee_count == |ExtractPriorRoster(prior_in)|
  ensures o.new_this_run == ( if o.roster_movement_verifiable then FilterNotIn( DistinctStrings(AllRefs(ParsedRecordsInput(payee_records_in, scheme_in))), ExtractPriorRoster(prior_in) ) else [] )
  ensures o.absent_this_run == ( if o.roster_movement_verifiable then FilterNotIn( DistinctStrings(ExtractPriorRoster(prior_in)), AllRefs(ParsedRecordsInput(payee_records_in, scheme_in)) ) else [] )
  ensures o.has_roster_movement == (o.roster_movement_verifiable && (|o.new_this_run| > 0 || |o.absent_this_run| > 0))
  ensures o.rejected_inputs == (if !NonEmpty(run_reference_in) then [RejectedInput("run_reference", "absent", SupNull)] else []) + (match auth_in { case NoAuth => CountRej(AMissing, "authorized_control_total.payee_count") + MinorUnitsRej(AMissing, "authorized_control_total.total_minor_units") case AuthObj(pc, tm) => CountRej(pc, "authorized_control_total.payee_count") + MinorUnitsRej(tm, "authorized_control_total.total_minor_units") }) + LimitRej(per_payee_limit_in, "per_payee_limit_minor_units") + LimitRej(per_run_limit_in, "per_run_limit_minor_units") + (if NonEmpty(scheme_in) && TrimStr(scheme_in) != SHA256_SALTED_SCHEME then [RejectedInput("duplicate_key_commitment_scheme", UNKNOWN_SCHEME_REASON, SupStr(TrimStr(scheme_in)))] else []) + (match payee_records_in { case RecsNotArr => [] case RecsArr(rs) => ParseAllRecordsRej(rs, if NonEmpty(scheme_in) then SomeStr(TrimStr(scheme_in)) else NoStr, 0) }) + (match exclusions_in { case ExclNotArr => [] case ExclArr(es) => ParseAllExclusionsRej(es, 0) }) + (match prior_in { case PriorNotArr(tn) => [RejectedInput("prior_run_payee_refs", "present but not an array", SupStr(tn))] case _ => [] })
  ensures o.rationale == [ "Authorized: " + IntToStr(o.authorized_payee_count) + " payees, " + DisplayMinor(o.authorized_total_minor_units) + " " + o.currency + ". Run records: " + IntToStr(o.reconciled_record_count) + " payees, " + DisplayMinor(o.reconciled_total_minor_units) + " " + o.currency + ".", if o.control_total_reconciled then "Run reconciles to the authorized control total in both count and value." else "Run does NOT reconcile: count break " + IntToStr(o.count_break) + ", value break " + DisplayMinor(o.value_break_minor_units) + " " + o.currency + ".", if |o.duplicate_candidate_clusters| > 0 then IntToStr(|o.duplicate_candidate_clusters|) + " duplicate-candidate cluster(s) share a caller-declared key. These are candidates for review, not findings of fraud or duplication -- shared keys can be legitimate." else "No payee records share a caller-declared duplicate-candidate key.", if |o.split_payment_candidates| > 0 then IntToStr(|o.split_payment_candidates|) + " payee(s) received multiple sub-limit payments summing past the declared per-payee limit. This is a candidate for review, not a finding -- a split can be a corrected underpayment." else "No payee received multiple sub-limit payments summing past the declared per-payee limit.", if o.has_destination_cap_breach then IntToStr(|o.destination_cap_breaches|) + " payee(s) exceed a declared destination-tier balance cap -- the payment is authorized and funded but cannot land at the receiving wallet's current tier." else "No payee exceeds a declared destination-tier balance cap.", if o.roster_movement_verifiable then "Roster compared against " + IntToStr(o.prior_run_payee_count) + " prior-run payee ref(s): " + IntToStr(|o.new_this_run|) + " new this run, " + IntToStr(|o.absent_this_run|) + " absent this run. This is movement to be explained, not an accusation." else "Prior-run payee roster was not supplied, so roster movement cannot be evaluated this cycle. This is reported as unverifiable, never as a clean result.", "This is an arithmetic attestation over the figures supplied for this run. It does not itself investigate any payee, and no flag here is a determination of fraud, misconduct, or an ineligible beneficiary." ]
  ensures o.note == NOTE_TEXT
{
  var runRef := if NonEmpty(run_reference_in) then SomeStr(TrimStr(run_reference_in)) else NoStr;
  var runRefRej := if !NonEmpty(run_reference_in) then [RejectedInput("run_reference", "absent", SupNull)] else [];

  var asOf := match as_of_in {
    case SStr(s) => if IsIsoDate(s) then SomeStr(s) else NoStr
    case _ => NoStr
  };

  var currency := if NonEmpty(currency_in) then ToUpperAscii(TrimStr(currency_in)) else "USD";

  var authCount := match auth_in {
    case NoAuth => 0
    case AuthObj(pc, _) => CountVal(pc)
  };
  var authTotal := match auth_in {
    case NoAuth => 0
    case AuthObj(_, tm) => MinorUnitsVal(tm)
  };
  var authRej := match auth_in {
    case NoAuth =>
      CountRej(AMissing, "authorized_control_total.payee_count")
      + MinorUnitsRej(AMissing, "authorized_control_total.total_minor_units")
    case AuthObj(pc, tm) =>
      CountRej(pc, "authorized_control_total.payee_count")
      + MinorUnitsRej(tm, "authorized_control_total.total_minor_units")
  };

  var perPayeeLimit := LimitVal(per_payee_limit_in);
  var perRunLimit := LimitVal(per_run_limit_in);
  var limRej := LimitRej(per_payee_limit_in, "per_payee_limit_minor_units")
                + LimitRej(per_run_limit_in, "per_run_limit_minor_units");

  var declaredScheme := if NonEmpty(scheme_in) then SomeStr(TrimStr(scheme_in)) else NoStr;
  var schemeKnown := !declaredScheme.SomeStr? || declaredScheme.s == SHA256_SALTED_SCHEME;
  var schemeRej := if declaredScheme.SomeStr? && !schemeKnown then
    [RejectedInput("duplicate_key_commitment_scheme", UNKNOWN_SCHEME_REASON, SupStr(declaredScheme.s))]
  else [];

  var recs, recsRej := ParseRecordsInputLoop(payee_records_in, declaredScheme);
  assert recs == ParsedRecordsInput(payee_records_in, scheme_in);

  var reconciledCount := |recs|;
  var reconciledTotal := SumAmountsLoop(recs);

  var countBreak := reconciledCount - authCount;
  var valueBreak := reconciledTotal - authTotal;
  var reconciled := countBreak == 0 && valueBreak == 0;

  var exclOut, exclRej := ParseExclusionsInputLoop(exclusions_in);

  var dupKeyList := NonNullDupKeys(recs);
  var dupKeys := DistinctStringsLoop(dupKeyList);
  var dupClusters := BuildDupClustersLoop(recs, dupKeys);

  var currentRefsList := AllRefs(recs);
  var uniquePayees := DistinctStringsLoop(currentRefsList);

  var limitBreaches, splitCandidates := BuildLimitAndSplitInputLoop(recs, uniquePayees, perPayeeLimit);

  var perRunBreach := if perRunLimit.SomeInt? && reconciledTotal > perRunLimit.v then
    SomeRunBreach(RunBreach("run_total_over_limit", reconciledTotal, DisplayMinor(reconciledTotal), perRunLimit.v))
  else NoRunBreach;
  var hasLimitBreach := |limitBreaches| > 0 || perRunBreach.SomeRunBreach?;

  var destCapBreaches := BuildDestCapBreachesLoop(recs, uniquePayees);
  var hasDestCapBreach := |destCapBreaches| > 0;

  var verifiable := !(prior_in.PriorMissing? || prior_in.PriorNull?);
  var priorRoster := ExtractPriorRoster(prior_in);
  var priorRej := match prior_in {
    case PriorNotArr(tn) => [RejectedInput("prior_run_payee_refs", "present but not an array", SupStr(tn))]
    case _ => []
  };

  var uniquePrior := DistinctStringsLoop(priorRoster);

  var newThisRun := if verifiable then FilterNotIn(uniquePayees, priorRoster) else [];
  var absentThisRun := if verifiable then FilterNotIn(uniquePrior, currentRefsList) else [];
  var hasRosterMovement := verifiable && (|newThisRun| > 0 || |absentThisRun| > 0);

  var rejectedInputs := runRefRej + authRej + limRej + schemeRej + recsRej + exclRej + priorRej;

  var rationale := [
    "Authorized: " + IntToStr(authCount) + " payees, " + DisplayMinor(authTotal) + " " + currency + ". Run records: " + IntToStr(reconciledCount) + " payees, " + DisplayMinor(reconciledTotal) + " " + currency + ".",
    if reconciled then
      "Run reconciles to the authorized control total in both count and value."
    else
      "Run does NOT reconcile: count break " + IntToStr(countBreak) + ", value break " + DisplayMinor(valueBreak) + " " + currency + ".",
    if |dupClusters| > 0 then
      IntToStr(|dupClusters|) + " duplicate-candidate cluster(s) share a caller-declared key. These are candidates for review, not findings of fraud or duplication -- shared keys can be legitimate."
    else
      "No payee records share a caller-declared duplicate-candidate key.",
    if |splitCandidates| > 0 then
      IntToStr(|splitCandidates|) + " payee(s) received multiple sub-limit payments summing past the declared per-payee limit. This is a candidate for review, not a finding -- a split can be a corrected underpayment."
    else
      "No payee received multiple sub-limit payments summing past the declared per-payee limit.",
    if hasDestCapBreach then
      IntToStr(|destCapBreaches|) + " payee(s) exceed a declared destination-tier balance cap -- the payment is authorized and funded but cannot land at the receiving wallet's current tier."
    else
      "No payee exceeds a declared destination-tier balance cap.",
    if verifiable then
      "Roster compared against " + IntToStr(|priorRoster|) + " prior-run payee ref(s): " + IntToStr(|newThisRun|) + " new this run, " + IntToStr(|absentThisRun|) + " absent this run. This is movement to be explained, not an accusation."
    else
      "Prior-run payee roster was not supplied, so roster movement cannot be evaluated this cycle. This is reported as unverifiable, never as a clean result.",
    "This is an arithmetic attestation over the figures supplied for this run. It does not itself investigate any payee, and no flag here is a determination of fraud, misconduct, or an ineligible beneficiary."
  ];

  o := Out(
    runRef,
    asOf,
    currency,
    authCount,
    authTotal,
    DisplayMinor(authTotal),
    reconciledCount,
    reconciledTotal,
    DisplayMinor(reconciledTotal),
    countBreak,
    valueBreak,
    DisplayMinor(valueBreak),
    reconciled,
    exclOut,
    |dupClusters|,
    dupClusters,
    perPayeeLimit,
    perRunLimit,
    limitBreaches,
    perRunBreach,
    hasLimitBreach,
    destCapBreaches,
    hasDestCapBreach,
    splitCandidates,
    verifiable,
    |priorRoster|,
    newThisRun,
    absentThisRun,
    hasRosterMovement,
    rejectedInputs,
    rationale,
    NOTE_TEXT
  );
}

method TwinComputeFull(
  run_reference_in: StrInput,
  as_of_in: StrInput,
  currency_in: StrInput,
  auth_in: AuthInput,
  per_payee_limit_in: AnyVal,
  per_run_limit_in: AnyVal,
  scheme_in: StrInput,
  payee_records_in: PayeeRecsInput,
  exclusions_in: ExclusionsInput,
  prior_in: PriorInput
) returns (o: Out)
{
  o := TwinCompute(run_reference_in, as_of_in, currency_in, auth_in, per_payee_limit_in, per_run_limit_in, scheme_in, payee_records_in, exclusions_in, prior_in);
}

method AssertSpec(
  run_reference_in: StrInput,
  as_of_in: StrInput,
  currency_in: StrInput,
  auth_in: AuthInput,
  per_payee_limit_in: AnyVal,
  per_run_limit_in: AnyVal,
  scheme_in: StrInput,
  payee_records_in: PayeeRecsInput,
  exclusions_in: ExclusionsInput,
  prior_in: PriorInput
)
{
  var o := TwinCompute(run_reference_in, as_of_in, currency_in, auth_in, per_payee_limit_in, per_run_limit_in, scheme_in, payee_records_in, exclusions_in, prior_in);
  assert o.run_reference == (if NonEmpty(run_reference_in) then SomeStr(TrimStr(run_reference_in)) else NoStr);
  assert o.as_of == (match as_of_in { case SStr(s) => if IsIsoDate(s) then SomeStr(s) else NoStr case _ => NoStr });
  assert o.currency == (if NonEmpty(currency_in) then ToUpperAscii(TrimStr(currency_in)) else "USD");
  assert o.authorized_payee_count == (match auth_in { case NoAuth => 0 case AuthObj(pc, _) => match pc { case ANum(r) => if IsNonNegIntReal(r) then r.Floor else 0 case _ => 0 } });
  assert o.authorized_total_minor_units == (match auth_in { case NoAuth => 0 case AuthObj(_, tm) => match tm { case ANum(r) => if IsSafeIntReal(r) then r.Floor else 0 case _ => 0 } });
  assert o.authorized_total_display == DisplayMinor(o.authorized_total_minor_units);
  assert o.reconciled_record_count == (match payee_records_in { case RecsNotArr => 0 case RecsArr(rs) => |rs| });
  assert o.reconciled_total_minor_units == SumAmounts(ParsedRecordsInput(payee_records_in, scheme_in));
  assert o.reconciled_total_display == DisplayMinor(o.reconciled_total_minor_units);
  assert o.count_break == o.reconciled_record_count - o.authorized_payee_count;
  assert o.value_break_minor_units == o.reconciled_total_minor_units - o.authorized_total_minor_units;
  assert o.value_break_display == DisplayMinor(o.value_break_minor_units);
  assert o.control_total_reconciled == (o.count_break == 0 && o.value_break_minor_units == 0);
  assert o.declared_exclusions == (match exclusions_in {
    case ExclNotArr => []
    case ExclArr(es) => seq(|es|, i requires 0 <= i < |es| =>
      ExclusionOut(
        if NonEmpty(es[i].payee_ref) then TrimStr(es[i].payee_ref) else "UNLABELLED-EXCLUSION-" + IntToStr(i + 1),
        if NonEmpty(es[i].reason_code) then TrimStr(es[i].reason_code) else "unclassified"
      ))
  });
  assert o.duplicate_candidate_cluster_count == |o.duplicate_candidate_clusters|;
  assert o.duplicate_candidate_clusters == BuildDupClustersFromKeys(
    ParsedRecordsInput(payee_records_in, scheme_in),
    DistinctStrings(NonNullDupKeys(ParsedRecordsInput(payee_records_in, scheme_in)))
  );
  assert o.per_payee_limit_minor_units == (match per_payee_limit_in { case ANum(r) => if IsSafeIntReal(r) && r.Floor > 0 then SomeInt(r.Floor) else NoInt case _ => NoInt });
  assert o.per_run_limit_minor_units == (match per_run_limit_in { case ANum(r) => if IsSafeIntReal(r) && r.Floor > 0 then SomeInt(r.Floor) else NoInt case _ => NoInt });
  assert o.limit_breaches == (match o.per_payee_limit_minor_units {
    case NoInt => []
    case SomeInt(lim) => BuildLimitBreachesFromRefs(
      ParsedRecordsInput(payee_records_in, scheme_in),
      DistinctStrings(AllRefs(ParsedRecordsInput(payee_records_in, scheme_in))),
      lim
    )
  });
  assert o.per_run_limit_breach == (
    if o.per_run_limit_minor_units.SomeInt? && o.reconciled_total_minor_units > o.per_run_limit_minor_units.v then
      SomeRunBreach(RunBreach("run_total_over_limit", o.reconciled_total_minor_units, DisplayMinor(o.reconciled_total_minor_units), o.per_run_limit_minor_units.v))
    else NoRunBreach
  );
  assert o.has_limit_breach == (|o.limit_breaches| > 0 || o.per_run_limit_breach.SomeRunBreach?);
  assert o.destination_cap_breaches == BuildDestCapBreachesFromRefs(
    ParsedRecordsInput(payee_records_in, scheme_in),
    DistinctStrings(AllRefs(ParsedRecordsInput(payee_records_in, scheme_in)))
  );
  assert o.has_destination_cap_breach == (|o.destination_cap_breaches| > 0);
  assert o.split_payment_candidates == (match o.per_payee_limit_minor_units {
    case NoInt => []
    case SomeInt(lim) => BuildSplitCandidatesFromRefs(
      ParsedRecordsInput(payee_records_in, scheme_in),
      DistinctStrings(AllRefs(ParsedRecordsInput(payee_records_in, scheme_in))),
      lim
    )
  });
  assert o.roster_movement_verifiable == (!(prior_in.PriorMissing? || prior_in.PriorNull?));
  assert o.prior_run_payee_count == |ExtractPriorRoster(prior_in)|;
  assert o.new_this_run == (
    if o.roster_movement_verifiable then
      FilterNotIn(
        DistinctStrings(AllRefs(ParsedRecordsInput(payee_records_in, scheme_in))),
        ExtractPriorRoster(prior_in)
      )
    else []
  );
  assert o.absent_this_run == (
    if o.roster_movement_verifiable then
      FilterNotIn(
        DistinctStrings(ExtractPriorRoster(prior_in)),
        AllRefs(ParsedRecordsInput(payee_records_in, scheme_in))
      )
    else []
  );
  assert o.has_roster_movement == (o.roster_movement_verifiable && (|o.new_this_run| > 0 || |o.absent_this_run| > 0));
  assert o.rejected_inputs ==
    (if !NonEmpty(run_reference_in) then [RejectedInput("run_reference", "absent", SupNull)] else [])
    + (match auth_in {
        case NoAuth =>
          CountRej(AMissing, "authorized_control_total.payee_count")
          + MinorUnitsRej(AMissing, "authorized_control_total.total_minor_units")
        case AuthObj(pc, tm) =>
          CountRej(pc, "authorized_control_total.payee_count")
          + MinorUnitsRej(tm, "authorized_control_total.total_minor_units")
      })
    + LimitRej(per_payee_limit_in, "per_payee_limit_minor_units")
    + LimitRej(per_run_limit_in, "per_run_limit_minor_units")
    + (if NonEmpty(scheme_in) && TrimStr(scheme_in) != SHA256_SALTED_SCHEME then
        [RejectedInput("duplicate_key_commitment_scheme", UNKNOWN_SCHEME_REASON, SupStr(TrimStr(scheme_in)))]
      else [])
    + (match payee_records_in {
        case RecsNotArr => []
        case RecsArr(rs) => ParseAllRecordsRej(rs, if NonEmpty(scheme_in) then SomeStr(TrimStr(scheme_in)) else NoStr, 0)
      })
    + (match exclusions_in {
        case ExclNotArr => []
        case ExclArr(es) => ParseAllExclusionsRej(es, 0)
      })
    + (match prior_in {
        case PriorNotArr(tn) => [RejectedInput("prior_run_payee_refs", "present but not an array", SupStr(tn))]
        case _ => []
      });
  assert o.rationale == [
    "Authorized: " + IntToStr(o.authorized_payee_count) + " payees, " + DisplayMinor(o.authorized_total_minor_units) + " " + o.currency + ". Run records: " + IntToStr(o.reconciled_record_count) + " payees, " + DisplayMinor(o.reconciled_total_minor_units) + " " + o.currency + ".",
    if o.control_total_reconciled then
      "Run reconciles to the authorized control total in both count and value."
    else
      "Run does NOT reconcile: count break " + IntToStr(o.count_break) + ", value break " + DisplayMinor(o.value_break_minor_units) + " " + o.currency + ".",
    if |o.duplicate_candidate_clusters| > 0 then
      IntToStr(|o.duplicate_candidate_clusters|) + " duplicate-candidate cluster(s) share a caller-declared key. These are candidates for review, not findings of fraud or duplication -- shared keys can be legitimate."
    else
      "No payee records share a caller-declared duplicate-candidate key.",
    if |o.split_payment_candidates| > 0 then
      IntToStr(|o.split_payment_candidates|) + " payee(s) received multiple sub-limit payments summing past the declared per-payee limit. This is a candidate for review, not a finding -- a split can be a corrected underpayment."
    else
      "No payee received multiple sub-limit payments summing past the declared per-payee limit.",
    if o.has_destination_cap_breach then
      IntToStr(|o.destination_cap_breaches|) + " payee(s) exceed a declared destination-tier balance cap -- the payment is authorized and funded but cannot land at the receiving wallet's current tier."
    else
      "No payee exceeds a declared destination-tier balance cap.",
    if o.roster_movement_verifiable then
      "Roster compared against " + IntToStr(o.prior_run_payee_count) + " prior-run payee ref(s): " + IntToStr(|o.new_this_run|) + " new this run, " + IntToStr(|o.absent_this_run|) + " absent this run. This is movement to be explained, not an accusation."
    else
      "Prior-run payee roster was not supplied, so roster movement cannot be evaluated this cycle. This is reported as unverifiable, never as a clean result.",
    "This is an arithmetic attestation over the figures supplied for this run. It does not itself investigate any payee, and no flag here is a determination of fraud, misconduct, or an ineligible beneficiary."
  ];
  assert o.note == NOTE_TEXT;
}

lemma WitnessCleanPensionRun()
  ensures DisplayMinor(400000) == "4000.00"
  ensures DisplayMinor(0) == "0.00"
  ensures IsIsoDate("2026-07-31")
  ensures NonEmpty(SStr("RUN-2026-07-31-PENSION"))
  ensures ToUpperAscii(TrimStr(SStr("USD"))) == "USD"
  ensures SumAmounts([
    ParsedRec("PAYEE-A001", 100000, SomeStr("h_9f2c1a"), NoInt),
    ParsedRec("PAYEE-A002", 100000, SomeStr("h_3b7d90"), NoInt),
    ParsedRec("PAYEE-A003", 100000, SomeStr("h_51ae22"), NoInt),
    ParsedRec("PAYEE-A004", 100000, SomeStr("h_e40d18"), NoInt)
  ]) == 400000
  ensures IsSafeIntReal(400000.0)
  ensures IsNonNegIntReal(4.0)
{
  reveal JsTrim, ToUpperAscii, IsIsoDate, NatToStr, DisplayMinor, SumAmounts;
  assert NatToStr(0) == "0";
  assert NatToStr(4) == "4";
  assert NatToStr(40) == "40";
  assert NatToStr(400) == "400";
  assert NatToStr(4000) == "4000";
  assert ToUpperAscii("D") == "D";
  assert ToUpperAscii("SD") == "SD";
  var rs := [
    ParsedRec("PAYEE-A001", 100000, SomeStr("h_9f2c1a"), NoInt),
    ParsedRec("PAYEE-A002", 100000, SomeStr("h_3b7d90"), NoInt),
    ParsedRec("PAYEE-A003", 100000, SomeStr("h_51ae22"), NoInt),
    ParsedRec("PAYEE-A004", 100000, SomeStr("h_e40d18"), NoInt)
  ];
  assert SumAmounts(rs[3..]) == 100000;
  assert SumAmounts(rs[2..]) == 200000;
  assert SumAmounts(rs[1..]) == 300000;
  assert SumAmounts(rs) == 400000;
}

lemma WitnessSplitAndRosterMovement()
  ensures DisplayMinor(120000) == "1200.00"
  ensures BuildSplitCandidatesFromRefs(
    [
      ParsedRec("PAYEE-C001", 90000, NoStr, NoInt),
      ParsedRec("PAYEE-C001", 30000, NoStr, NoInt),
      ParsedRec("PAYEE-C002", 60000, NoStr, NoInt)
    ],
    ["PAYEE-C001", "PAYEE-C002"],
    100000
  ) == [SplitCandidate("PAYEE-C001", 2, 120000, "1200.00", 100000)]
  ensures FilterNotIn(["PAYEE-C001", "PAYEE-C002"], ["PAYEE-C001", "PAYEE-C003"]) == ["PAYEE-C002"]
  ensures FilterNotIn(["PAYEE-C001", "PAYEE-C003"], ["PAYEE-C001", "PAYEE-C002"]) == ["PAYEE-C003"]
{
  reveal NatToStr, DisplayMinor, SumAmounts, BuildSplitCandidatesFromRefs, FilterNotIn;
  assert NatToStr(0) == "0";
  assert NatToStr(1) == "1";
  assert NatToStr(12) == "12";
  assert NatToStr(120) == "120";
  assert NatToStr(1200) == "1200";
  var rs := [
    ParsedRec("PAYEE-C001", 90000, NoStr, NoInt),
    ParsedRec("PAYEE-C001", 30000, NoStr, NoInt),
    ParsedRec("PAYEE-C002", 60000, NoStr, NoInt)
  ];
  var g1 := RecsForPayee(rs, "PAYEE-C001");
  assert RecsForPayee(rs[2..], "PAYEE-C001") == [];
  assert RecsForPayee(rs[1..], "PAYEE-C001") == [rs[1]];
  assert g1 == [rs[0], rs[1]];
  assert g1[1..] == [rs[1]];
  assert g1[1..][1..] == [];
  assert !AnySingleOverLimit(g1[1..], 100000);
  assert !AnySingleOverLimit(g1, 100000);
  assert SumAmounts(g1[1..]) == 30000;
  assert SumAmounts(g1) == 120000;
  var g2 := RecsForPayee(rs, "PAYEE-C002");
  assert g2 == [rs[2]];
  assert |g2| == 1;
  assert BuildSplitCandidatesFromRefs(rs, ["PAYEE-C002"], 100000) == [];
  assert "PAYEE-C001" in ["PAYEE-C001", "PAYEE-C003"];
  assert !("PAYEE-C002" in ["PAYEE-C001", "PAYEE-C003"]);
  assert "PAYEE-C001" in ["PAYEE-C001", "PAYEE-C002"];
  assert !("PAYEE-C003" in ["PAYEE-C001", "PAYEE-C002"]);
}

lemma WitnessDestinationCapAndFaults()
  ensures DisplayMinor(150000) == "1500.00"
  ensures BuildDestCapBreachesFromRefs(
    [ParsedRec("PAYEE-H001", 150000, NoStr, SomeInt(100000))],
    ["PAYEE-H001"]
  ) == [DestCapBreach("PAYEE-H001", "destination_cap_breach", 150000, "1500.00", 100000)]
  ensures IsSha256Commitment("sha256:" + seq(64, _ => 'a'))
  ensures !IsSha256Commitment("sha256:short")
  ensures TrimStr(SStr([0x00A0 as char])) == ""
  ensures !IsSafeIntReal(9007199254740992.0)
  ensures IsNonNegIntReal(9007199254740992.0)
  ensures DisplayMinor(-5) == "-0.05"
{
  reveal JsTrim, NatToStr, DisplayMinor, SumAmounts, BuildDestCapBreachesFromRefs;
  assert NatToStr(0) == "0";
  assert NatToStr(1) == "1";
  assert NatToStr(5) == "5";
  assert NatToStr(15) == "15";
  assert NatToStr(150) == "150";
  assert NatToStr(1500) == "1500";
  var rs := [ParsedRec("PAYEE-H001", 150000, NoStr, SomeInt(100000))];
  var grp := RecsForPayee(rs, "PAYEE-H001");
  assert grp == rs;
  var caps := DeclaredCaps(grp);
  assert caps == [100000];
  assert MinSeqInt(caps) == 100000;
  assert SumAmounts(grp) == 150000;
  var c := "sha256:" + seq(64, _ => 'a');
  assert |c| == 71;
  assert c[0..7] == "sha256:";
  assert forall i :: 7 <= i < 71 ==> c[i] == 'a' && IsLowerHex(c[i]);
  var sp := [0x00A0 as char];
  assert IsJsSpace(sp[0]);
  assert sp[1..] == "";
  assert TrimLeft(sp) == "";
  assert (9007199254740992.0).Floor == 9007199254740992;
  assert (9007199254740992 as real) == 9007199254740992.0;
}
