// Allocation decision receipt re-derivation model over exact fixed-point integers.
// Models compute(pp) output_payload fields using scale 10^8 fixed-point arithmetic
// with truncating division, exact greedy re-derivation for known objectives,
// JavaScript whitespace trimming, and fixed metadata texts.

const SCALE_EXP: nat := 8
const SCALE: int := 100000000
const EM_DASH: seq<char> := [0x2014 as char]
const KNOWN_OBJ_LIST: seq<char> := "cheapest_to_deliver, preserve_hqla, minimise_movements"
const JUDGMENT_WRAPPER_REASON: seq<char> := "The declared objective was absent or not one this kernel has a fixed re-derivation rule for, so no reproducibility verdict could be computed."
const FENCE_TEXT: seq<char> := "Eligibility, inventory, haircuts and the declared objective are every one of them a caller input, transcribed from the snapshot in force when the allocation was made. This kernel ships no eligibility table, no inventory feed and no haircut table of its own, performs no lookups of any kind (zero-egress by contract), and re-derives against the SAME declared objective and inputs the caller supplied " + EM_DASH + " it is not a competing optimizer and does not claim to find a better allocation."

datatype ValInput =
  | VMissing
  | VNull
  | VStr(s: seq<char>)
  | VBool(b: bool)
  | VNum(raw: seq<char>)
  | VOther(raw: seq<char>)

datatype OptVal =
  | OVNull
  | OVStr(s: seq<char>)
  | OVBool(b: bool)
  | OVNum(raw: seq<char>)
  | OVOther(raw: seq<char>)

datatype StrInput =
  | SStr(s: seq<char>)
  | SMissing
  | SNull
  | SWrongType

datatype OptIntInput =
  | OIInt(v: int)
  | OIMissing
  | OINull
  | OIWrongType

datatype OptStr =
  | NoStr
  | SomeStr(s: seq<char>)

datatype OptBool =
  | NoBool
  | SomeBool(v: bool)

datatype EligEntry = EligEntry(
  present: bool,
  asset_id: seq<char>,
  eligible: bool
)

datatype InvEntry = InvEntry(
  asset_id: StrInput,
  available_amount: StrInput,
  cost_bps: StrInput,
  hqla: bool,
  haircut_pct: StrInput
)

datatype ChosenEntry = ChosenEntry(
  asset_id: StrInput,
  amount: StrInput
)

datatype InvItem = InvItem(
  asset_id: seq<char>,
  available_fixed: int,
  cost_bps_fixed: int,
  hqla: bool,
  haircut_fixed: int,
  adjusted_value_fixed: int
)

datatype InvState = InvState(
  items: seq<InvItem>,
  dup_ids: seq<seq<char>>
)

datatype ChosenAgg = ChosenAgg(
  asset_id: seq<char>,
  amount_fixed: int
)

datatype ChosenState = ChosenState(
  entries: seq<ChosenAgg>,
  unknown_ids: seq<seq<char>>
)

datatype AllocFixed = AllocFixed(
  asset_id: seq<char>,
  amount_fixed: int,
  adjusted_value_fixed: int
)

datatype GreedyState = GreedyState(
  alloc: seq<AllocFixed>,
  remaining: int
)

datatype RoundingOut = RoundingOut(
  decimal_places: int,
  mode: seq<char>
)

datatype JudgmentField = JudgmentField(
  field: seq<char>,
  reason: seq<char>,
  supplied: OptVal
)

datatype OptJudgment =
  | NoJudgment
  | SomeJudgment(fields: seq<JudgmentField>, reason: seq<char>)

datatype ObligationOut = ObligationOut(
  amount: seq<char>,
  positive: bool
)

datatype AllocOut = AllocOut(
  asset_id: seq<char>,
  amount: seq<char>
)

datatype ReproducibilityOut = ReproducibilityOut(
  verdict: OptStr,
  optimal_allocation: seq<AllocOut>,
  chosen_allocation: seq<AllocOut>,
  obligation_covered_by_chosen: bool,
  obligation_covered_by_optimal: OptBool
)

datatype DeltaEligibilityOut = DeltaEligibilityOut(
  ineligible_assets_in_chosen: seq<seq<char>>,
  ineligible_amount_total: seq<char>
)

datatype DeltaOut = DeltaOut(
  cost_chosen: seq<char>,
  cost_optimal: OptStr,
  cost_delta: OptStr,
  eligibility: DeltaEligibilityOut
)

datatype BindingConstraint = BindingConstraint(
  asset_id: seq<char>,
  optimal_amount: seq<char>,
  chosen_amount: seq<char>,
  reason: seq<char>
)

datatype ExceptionEntry = ExceptionEntry(
  field: seq<char>,
  reason: seq<char>
)

datatype NotProvenEntry = NotProvenEntry(
  item: seq<char>,
  detail: seq<char>
)

datatype Out = Out(
  obligation_ref: OptVal,
  as_of: OptVal,
  eligibility_schedule_ref: OptVal,
  inventory_ref: OptVal,
  haircut_table_version: OptVal,
  objective: OptStr,
  rounding: RoundingOut,
  judgment_required: OptJudgment,
  obligation: ObligationOut,
  reproducibility: ReproducibilityOut,
  delta: DeltaOut,
  binding_constraints: seq<BindingConstraint>,
  exceptions: seq<ExceptionEntry>,
  rationale: seq<seq<char>>,
  not_proven: seq<NotProvenEntry>,
  fence: seq<char>
)

const NOT_PROVEN: seq<NotProvenEntry> := [
  NotProvenEntry("Eligibility accuracy", "The eligibility schedule snapshot is a caller input, transcribed from whatever was in force when the allocation was made. This kernel does not verify it against a live eligibility feed and holds no eligibility table of its own."),
  NotProvenEntry("Inventory accuracy", "The inventory snapshot (available amounts, movement cost, HQLA flag, haircut) is asserted at the values supplied. No independent valuation or market data is read."),
  NotProvenEntry("Optimality of the caller's allocation", "This kernel re-derives ONE candidate allocation for the declared objective using a fixed, published greedy rule. A divergence from the caller's allocation is not proof the caller's allocation was wrong, and a match is not proof no better allocation exists " + EM_DASH + " only that this re-derivation agrees or disagrees with what was chosen."),
  NotProvenEntry("Intent", "ADR_DIVERGENT records that the chosen allocation is not explained by the declared objective and inputs. It never characterises why: a trader override, an undeclared constraint and a stale snapshot are all consistent with the same flag.")
]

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

function EchoOptVal(x: ValInput): OptVal
{
  match x {
    case VMissing => OVNull
    case VNull => OVNull
    case VStr(s) => OVStr(s)
    case VBool(b) => OVBool(b)
    case VNum(raw) => OVNum(raw)
    case VOther(raw) => OVOther(raw)
  }
}

function RawStrOrEmpty(x: StrInput): seq<char>
{
  match x {
    case SStr(s) => s
    case _ => ""
  }
}

function IsDigit(c: char): bool
{
  '0' <= c <= '9'
}

function {:opaque} AllDigits(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true
  else IsDigit(s[0]) && AllDigits(s[1..])
}

function {:opaque} FindDot(s: seq<char>, idx: nat): int
  requires idx <= |s|
  decreases |s| - idx
  ensures FindDot(s, idx) == -1 || (idx <= FindDot(s, idx) < |s| && s[FindDot(s, idx)] == '.')
{
  if idx == |s| then -1
  else if s[idx] == '.' then idx as int
  else FindDot(s, idx + 1)
}

function IsValidDecBody(s: seq<char>): bool
{
  var dot := FindDot(s, 0);
  if dot == -1 then |s| > 0 && AllDigits(s)
  else s != "." && AllDigits(s[..dot]) && AllDigits(s[dot + 1..])
}

function {:opaque} Zeros(n: nat): seq<char>
  decreases n
  ensures |Zeros(n)| == n
{
  if n == 0 then "" else "0" + Zeros(n - 1)
}

function PadRightZero(s: seq<char>, width: nat): seq<char>
  ensures |PadRightZero(s, width)| >= width
{
  if |s| >= width then s else s + Zeros(width - |s|)
}

function PadLeftZero(s: seq<char>, width: nat): seq<char>
  ensures |PadLeftZero(s, width)| >= width
{
  if |s| >= width then s else Zeros(width - |s|) + s
}

function {:opaque} ParseNatAcc(s: seq<char>, acc: int): int
  decreases |s|
{
  if |s| == 0 then acc
  else if IsDigit(s[0]) then ParseNatAcc(s[1..], acc * 10 + ((s[0] as int) - 48))
  else acc
}

function DigitChar(d: nat): char
  requires d < 10
{
  (d + 48) as char
}

function {:opaque} NatToStrPos(n: nat): seq<char>
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else NatToStrPos(n / 10) + [DigitChar(n % 10)]
}

function NatToStr(n: nat): seq<char>
{
  NatToStrPos(n)
}

function {:opaque} Pow10(n: nat): int
  decreases n
  ensures Pow10(n) >= 1
{
  if n == 0 then 1 else 10 * Pow10(n - 1)
}

function {:opaque} ToFixed(value: StrInput): int
{
  var raw := match value {
    case SStr(s) => s
    case _ => "0"
  };
  var trimmed := JsTrim(raw);
  var neg := |trimmed| > 0 && trimmed[0] == '-';
  var body := if |trimmed| > 0 && (trimmed[0] == '-' || trimmed[0] == '+') then trimmed[1..] else trimmed;
  if !IsValidDecBody(body) then 0
  else
    var dot := FindDot(body, 0);
    var intRaw := if dot == -1 then body else body[..dot];
    var fracRaw := if dot == -1 then "" else body[dot + 1..];
    var intPart := if intRaw == "" then "0" else intRaw;
    var fracTrunc := if |fracRaw| > SCALE_EXP then fracRaw[..SCALE_EXP] else fracRaw;
    var fracPart := PadRightZero(fracTrunc, SCALE_EXP);
    var mag := ParseNatAcc(intPart + fracPart, 0);
    if neg then -mag else mag
}

function TruncDiv(a: int, b: int): int
  requires b != 0
{
  var num := if a < 0 then -a else a;
  var den := if b < 0 then -b else b;
  var q := num / den;
  if (a < 0) != (b < 0) then -q else q
}

function {:opaque} MulFixed(a: int, b: int): int
{
  TruncDiv(a * b, SCALE)
}

function {:opaque} DivFixed(a: int, b: int): int
{
  if b == 0 then 0 else TruncDiv(a * SCALE, b)
}

function {:opaque} FixedToPlainString(value: int, places: int): seq<char>
{
  var p := if places > SCALE_EXP then 2 else places;
  var neg := value < 0;
  var absVal := if neg then -value else value;
  var divisor := Pow10(SCALE_EXP - p);
  var q := absVal / divisor;
  var qs := NatToStr(q);
  var result := if p == 0 then qs
    else if p < 0 then
      var k := -p;
      var split := if k > |qs| then |qs| else k;
      qs[..split] + "." + qs[split..]
    else
      var padded := PadLeftZero(qs, p + 1);
      padded[..|padded| - p] + "." + padded[|padded| - p..];
  if neg && q != 0 then "-" + result else result
}

function IsKnownObjective(obj: seq<char>): bool
{
  obj == "cheapest_to_deliver" || obj == "preserve_hqla" || obj == "minimise_movements"
}

function ResolveObjective(x: ValInput): OptStr
{
  match x {
    case VStr(s) =>
      var t := JsTrim(s);
      if t == "" then NoStr else SomeStr(t)
    case _ => NoStr
  }
}

function ResolveDecimalPlaces(x: OptIntInput): int
{
  match x {
    case OIInt(v) => v
    case _ => 2
  }
}

function ResolveRoundingMode(x: StrInput): seq<char>
{
  match x {
    case SStr(s) =>
      if s == "half_up" || s == "half_even" || s == "truncate" then s else "half_up"
    case _ => "half_up"
  }
}

function HasStr(xs: seq<seq<char>>, target: seq<char>): bool
  decreases |xs|
{
  if |xs| == 0 then false
  else xs[0] == target || HasStr(xs[1..], target)
}

function StrLt(a: seq<char>, b: seq<char>): bool
  decreases |a|
{
  if |a| == 0 then |b| > 0
  else if |b| == 0 then false
  else if (a[0] as int) < (b[0] as int) then true
  else if (a[0] as int) > (b[0] as int) then false
  else StrLt(a[1..], b[1..])
}

function ItemLt(obj: seq<char>, a: InvItem, b: InvItem): bool
{
  if obj == "cheapest_to_deliver" then
    a.cost_bps_fixed < b.cost_bps_fixed || (a.cost_bps_fixed == b.cost_bps_fixed && StrLt(a.asset_id, b.asset_id))
  else if obj == "preserve_hqla" then
    (!a.hqla && b.hqla) ||
    (a.hqla == b.hqla && (a.cost_bps_fixed < b.cost_bps_fixed || (a.cost_bps_fixed == b.cost_bps_fixed && StrLt(a.asset_id, b.asset_id))))
  else if obj == "minimise_movements" then
    a.adjusted_value_fixed > b.adjusted_value_fixed || (a.adjusted_value_fixed == b.adjusted_value_fixed && StrLt(a.asset_id, b.asset_id))
  else
    false
}

function InsertItem(obj: seq<char>, x: InvItem, sorted: seq<InvItem>): seq<InvItem>
  decreases |sorted|
{
  if |sorted| == 0 then [x]
  else if ItemLt(obj, x, sorted[0]) then [x] + sorted
  else [sorted[0]] + InsertItem(obj, x, sorted[1..])
}

function {:opaque} SortItemsPrefix(obj: seq<char>, items: seq<InvItem>): seq<InvItem>
  decreases |items|
{
  if |items| == 0 then []
  else InsertItem(obj, items[|items| - 1], SortItemsPrefix(obj, items[..|items| - 1]))
}

function InsertStr(x: seq<char>, sorted: seq<seq<char>>): seq<seq<char>>
  decreases |sorted|
{
  if |sorted| == 0 then [x]
  else if StrLt(x, sorted[0]) then [x] + sorted
  else [sorted[0]] + InsertStr(x, sorted[1..])
}

function {:opaque} SortStringsPrefix(xs: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then []
  else InsertStr(xs[|xs| - 1], SortStringsPrefix(xs[..|xs| - 1]))
}

function {:opaque} UniqueStrs(xs: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then []
  else
    var prev := UniqueStrs(xs[..|xs| - 1]);
    if HasStr(prev, xs[|xs| - 1]) then prev else prev + [xs[|xs| - 1]]
}

function FindInvIdx(items: seq<InvItem>, id: seq<char>): int
  decreases |items|
  ensures FindInvIdx(items, id) == -1 || (0 <= FindInvIdx(items, id) < |items| && items[FindInvIdx(items, id)].asset_id == id)
{
  if |items| == 0 then -1
  else if items[0].asset_id == id then 0
  else
    var rest := FindInvIdx(items[1..], id);
    if rest == -1 then -1 else rest + 1
}

function FindChosenIdx(entries: seq<ChosenAgg>, id: seq<char>): int
  decreases |entries|
  ensures FindChosenIdx(entries, id) == -1 || (0 <= FindChosenIdx(entries, id) < |entries| && entries[FindChosenIdx(entries, id)].asset_id == id)
{
  if |entries| == 0 then -1
  else if entries[0].asset_id == id then 0
  else
    var rest := FindChosenIdx(entries[1..], id);
    if rest == -1 then -1 else rest + 1
}

function FindAllocIdx(entries: seq<AllocFixed>, id: seq<char>): int
  decreases |entries|
  ensures FindAllocIdx(entries, id) == -1 || (0 <= FindAllocIdx(entries, id) < |entries| && entries[FindAllocIdx(entries, id)].asset_id == id)
{
  if |entries| == 0 then -1
  else if entries[0].asset_id == id then 0
  else
    var rest := FindAllocIdx(entries[1..], id);
    if rest == -1 then -1 else rest + 1
}

function {:opaque} EligibleIdsPrefix(elig: seq<EligEntry>): seq<seq<char>>
  decreases |elig|
{
  if |elig| == 0 then []
  else
    var prev := EligibleIdsPrefix(elig[..|elig| - 1]);
    var e := elig[|elig| - 1];
    if e.present && e.eligible then prev + [e.asset_id] else prev
}

function {:opaque} BuildInvState(inv: seq<InvEntry>): InvState
  decreases |inv|
{
  if |inv| == 0 then InvState([], [])
  else
    var prev := BuildInvState(inv[..|inv| - 1]);
    var raw := inv[|inv| - 1];
    var id := RawStrOrEmpty(raw.asset_id);
    if id == "" then prev
    else if FindInvIdx(prev.items, id) != -1 then InvState(prev.items, prev.dup_ids + [id])
    else
      var hc := DivFixed(ToFixed(raw.haircut_pct), 100 * SCALE);
      var avail := ToFixed(raw.available_amount);
      var adj := MulFixed(avail, SCALE - hc);
      var adjClamped := if adj > 0 then adj else 0;
      InvState(prev.items + [InvItem(id, avail, ToFixed(raw.cost_bps), raw.hqla, hc, adjClamped)], prev.dup_ids)
}

function {:opaque} FilterEligibleItems(items: seq<InvItem>, eligibleIds: seq<seq<char>>): seq<InvItem>
  decreases |items|
{
  if |items| == 0 then []
  else
    var prev := FilterEligibleItems(items[..|items| - 1], eligibleIds);
    var item := items[|items| - 1];
    if HasStr(eligibleIds, item.asset_id) then prev + [item] else prev
}

function {:opaque} SumAdjusted(items: seq<InvItem>): int
  decreases |items|
{
  if |items| == 0 then 0
  else SumAdjusted(items[..|items| - 1]) + items[|items| - 1].adjusted_value_fixed
}

function UpdateChosenAgg(entries: seq<ChosenAgg>, id: seq<char>, delta: int): seq<ChosenAgg>
{
  var idx := FindChosenIdx(entries, id);
  if idx == -1 then entries + [ChosenAgg(id, delta)]
  else entries[idx := ChosenAgg(id, entries[idx].amount_fixed + delta)]
}

function {:opaque} BuildChosenState(chosen: seq<ChosenEntry>, invItems: seq<InvItem>): ChosenState
  decreases |chosen|
{
  if |chosen| == 0 then ChosenState([], [])
  else
    var prev := BuildChosenState(chosen[..|chosen| - 1], invItems);
    var raw := chosen[|chosen| - 1];
    var id := RawStrOrEmpty(raw.asset_id);
    if id == "" then prev
    else
      var amt := ToFixed(raw.amount);
      var nextEntries := UpdateChosenAgg(prev.entries, id, amt);
      var nextUnknown := if FindInvIdx(invItems, id) == -1 then prev.unknown_ids + [id] else prev.unknown_ids;
      ChosenState(nextEntries, nextUnknown)
}

function {:opaque} ChosenIneligibleIds(entries: seq<ChosenAgg>, eligibleIds: seq<seq<char>>): seq<seq<char>>
  decreases |entries|
{
  if |entries| == 0 then []
  else
    var prev := ChosenIneligibleIds(entries[..|entries| - 1], eligibleIds);
    var id := entries[|entries| - 1].asset_id;
    if !HasStr(eligibleIds, id) then prev + [id] else prev
}

function {:opaque} ChosenCost(entries: seq<ChosenAgg>, invItems: seq<InvItem>): int
  decreases |entries|
{
  if |entries| == 0 then 0
  else
    var prev := ChosenCost(entries[..|entries| - 1], invItems);
    var c := entries[|entries| - 1];
    var idx := FindInvIdx(invItems, c.asset_id);
    if idx == -1 then prev else prev + MulFixed(c.amount_fixed, invItems[idx].cost_bps_fixed)
}

function {:opaque} ChosenAdjustedTotal(entries: seq<ChosenAgg>, invItems: seq<InvItem>): int
  decreases |entries|
{
  if |entries| == 0 then 0
  else
    var prev := ChosenAdjustedTotal(entries[..|entries| - 1], invItems);
    var c := entries[|entries| - 1];
    var idx := FindInvIdx(invItems, c.asset_id);
    if idx == -1 then prev
    else
      var item := invItems[idx];
      var mult := if item.haircut_fixed >= SCALE then 0 else SCALE - item.haircut_fixed;
      prev + MulFixed(c.amount_fixed, mult)
}

function {:opaque} ChosenIneligibleAmount(entries: seq<ChosenAgg>, invItems: seq<InvItem>, eligibleIds: seq<seq<char>>): int
  decreases |entries|
{
  if |entries| == 0 then 0
  else
    var prev := ChosenIneligibleAmount(entries[..|entries| - 1], invItems, eligibleIds);
    var c := entries[|entries| - 1];
    var idx := FindInvIdx(invItems, c.asset_id);
    if idx == -1 || HasStr(eligibleIds, c.asset_id) then prev
    else prev + c.amount_fixed
}

function {:opaque} GreedyAlloc(ordered: seq<InvItem>, obligationFixed: int): GreedyState
  decreases |ordered|
{
  if |ordered| == 0 then GreedyState([], obligationFixed)
  else
    var prev := GreedyAlloc(ordered[..|ordered| - 1], obligationFixed);
    var item := ordered[|ordered| - 1];
    if prev.remaining <= 0 || item.adjusted_value_fixed <= 0 then prev
    else
      var takeAdj := if item.adjusted_value_fixed < prev.remaining then item.adjusted_value_fixed else prev.remaining;
      var factor := SCALE - item.haircut_fixed;
      var rawAmt := if factor <= 0 then 0 else DivFixed(MulFixed(takeAdj, SCALE), factor);
      GreedyState(prev.alloc + [AllocFixed(item.asset_id, rawAmt, takeAdj)], prev.remaining - takeAdj)
}

function {:opaque} AllocCost(alloc: seq<AllocFixed>, invItems: seq<InvItem>): int
  decreases |alloc|
{
  if |alloc| == 0 then 0
  else
    var prev := AllocCost(alloc[..|alloc| - 1], invItems);
    var a := alloc[|alloc| - 1];
    var idx := FindInvIdx(invItems, a.asset_id);
    var itemCost := if idx == -1 then 0 else invItems[idx].cost_bps_fixed;
    prev + MulFixed(a.amount_fixed, itemCost)
}

function {:opaque} AllocAdjustedTotal(alloc: seq<AllocFixed>): int
  decreases |alloc|
{
  if |alloc| == 0 then 0
  else AllocAdjustedTotal(alloc[..|alloc| - 1]) + alloc[|alloc| - 1].adjusted_value_fixed
}

function {:opaque} AllocIds(alloc: seq<AllocFixed>): seq<seq<char>>
  decreases |alloc|
{
  if |alloc| == 0 then []
  else AllocIds(alloc[..|alloc| - 1]) + [alloc[|alloc| - 1].asset_id]
}

function {:opaque} ChosenIds(chosen: seq<ChosenAgg>): seq<seq<char>>
  decreases |chosen|
{
  if |chosen| == 0 then []
  else ChosenIds(chosen[..|chosen| - 1]) + [chosen[|chosen| - 1].asset_id]
}

function {:opaque} FormatAllocFixed(alloc: seq<AllocFixed>, dp: int): seq<AllocOut>
  decreases |alloc|
{
  if |alloc| == 0 then []
  else
    var a := alloc[|alloc| - 1];
    FormatAllocFixed(alloc[..|alloc| - 1], dp) + [AllocOut(a.asset_id, FixedToPlainString(a.amount_fixed, dp))]
}

function {:opaque} FormatChosenAgg(chosen: seq<ChosenAgg>, dp: int): seq<AllocOut>
  decreases |chosen|
{
  if |chosen| == 0 then []
  else
    var c := chosen[|chosen| - 1];
    FormatChosenAgg(chosen[..|chosen| - 1], dp) + [AllocOut(c.asset_id, FixedToPlainString(c.amount_fixed, dp))]
}

function {:opaque} BindingReason(invItems: seq<InvItem>, eligibleIds: seq<seq<char>>, id: seq<char>, optAmt: int, chAmt: int): seq<char>
{
  var idx := FindInvIdx(invItems, id);
  if idx == -1 then "asset absent from the declared inventory snapshot"
  else if !HasStr(eligibleIds, id) then "ineligible per the declared eligibility schedule snapshot"
  else if chAmt > invItems[idx].available_fixed then "chosen amount exceeds the available amount in the declared inventory snapshot"
  else if chAmt < optAmt then "objective prefers a larger allocation to this asset than was chosen " + EM_DASH + " a cheaper or more-preferred alternative may have been used instead, or the obligation was covered by other means"
  else "not explained by the declared objective and inputs " + EM_DASH + " consistent with an override, an undeclared constraint, or a stale snapshot"
}

function {:opaque} BuildBindingConstraints(
  sortedIds: seq<seq<char>>,
  optAlloc: seq<AllocFixed>,
  chosenEntries: seq<ChosenAgg>,
  invItems: seq<InvItem>,
  eligibleIds: seq<seq<char>>,
  dp: int
): seq<BindingConstraint>
  decreases |sortedIds|
{
  if |sortedIds| == 0 then []
  else
    var prev := BuildBindingConstraints(sortedIds[..|sortedIds| - 1], optAlloc, chosenEntries, invItems, eligibleIds, dp);
    var id := sortedIds[|sortedIds| - 1];
    var oIdx := FindAllocIdx(optAlloc, id);
    var cIdx := FindChosenIdx(chosenEntries, id);
    var optAmt := if oIdx == -1 then 0 else optAlloc[oIdx].amount_fixed;
    var chAmt := if cIdx == -1 then 0 else chosenEntries[cIdx].amount_fixed;
    if optAmt == chAmt then prev
    else prev + [BindingConstraint(
      id,
      FixedToPlainString(optAmt, dp),
      FixedToPlainString(chAmt, dp),
      BindingReason(invItems, eligibleIds, id, optAmt, chAmt)
    )]
}

function {:opaque} JoinComma(xs: seq<seq<char>>): seq<char>
  decreases |xs|
{
  if |xs| == 0 then ""
  else if |xs| == 1 then xs[0]
  else JoinComma(xs[..|xs| - 1]) + ", " + xs[|xs| - 1]
}

function {:opaque} ExpectedExceptions(
  obligationFixed: int,
  eligLen: int,
  invLen: int,
  dupInvIds: seq<seq<char>>,
  totalEligAdj: int,
  chosenUnknownIds: seq<seq<char>>,
  dp: int
): seq<ExceptionEntry>
{
  (if obligationFixed <= 0 then [ExceptionEntry("obligation_amount", "obligation_amount must be a positive value. A zero or negative obligation has no coverage target to re-derive against.")] else []) +
  (if eligLen == 0 then [ExceptionEntry("eligibility_schedule", "No eligibility schedule entries were supplied. Without a declared eligible set, no candidate can be included in a re-derived allocation.")] else []) +
  (if invLen == 0 then [ExceptionEntry("inventory_snapshot", "No inventory snapshot entries were supplied. Without declared inventory there is nothing to allocate.")] else []) +
  (if |dupInvIds| > 0 then [ExceptionEntry("inventory_snapshot", "duplicate asset_id entries were supplied and only the first was kept: " + JoinComma(dupInvIds))] else []) +
  (if obligationFixed > 0 && eligLen > 0 && invLen > 0 && totalEligAdj < obligationFixed then [ExceptionEntry("inventory_snapshot", "total eligible haircut-adjusted inventory (" + FixedToPlainString(totalEligAdj, dp) + ") is below the obligation amount (" + FixedToPlainString(obligationFixed, dp) + "). No allocation, chosen or re-derived, can fully cover this obligation from the declared eligible set.")] else []) +
  (if |chosenUnknownIds| > 0 then [ExceptionEntry("allocation_chosen", "the chosen allocation references asset_id values absent from the declared inventory snapshot: " + JoinComma(chosenUnknownIds))] else [])
}

function {:opaque} ExpectedJudgment(objIn: ValInput, obj: OptStr): OptJudgment
{
  match obj {
    case NoStr =>
      SomeJudgment(
        [JudgmentField("objective", "No objective was declared. Reproducibility cannot be tested against an objective that was never stated.", EchoOptVal(objIn))],
        JUDGMENT_WRAPPER_REASON
      )
    case SomeStr(s) =>
      if IsKnownObjective(s) then NoJudgment
      else
        SomeJudgment(
          [JudgmentField("objective", "\"" + s + "\" is a caller-named objective this kernel has no fixed re-derivation rule for. Only " + KNOWN_OBJ_LIST + " are re-derivable; a caller-named objective is recorded but not solved.", OVStr(s))],
          JUDGMENT_WRAPPER_REASON
        )
  }
}

function {:opaque} ExpectedRationale(obj: OptStr, eligCount: nat, inputsInsufficient: bool, verdict: OptStr, bcCount: nat): seq<seq<char>>
{
  [match obj {
    case NoStr => "No objective was declared, so no reproducibility verdict could be computed against one."
    case SomeStr(s) =>
      if IsKnownObjective(s) then "Objective \"" + s + "\" was re-derived against " + NatToStr(eligCount) + " eligible inventory item" + (if eligCount == 1 then "" else "s") + " using this kernel's fixed greedy rule for that objective."
      else "Objective \"" + s + "\" is caller-named and has no fixed re-derivation rule in this kernel, so no optimal allocation was computed."
  }] +
  [if inputsInsufficient then "One or more declared inputs were insufficient to decide reproducibility; see exceptions."
   else "The declared eligibility schedule, inventory snapshot and obligation amount were sufficient to attempt a re-derivation."] +
  (match verdict {
    case NoStr => []
    case SomeStr(v) =>
      if v == "ADR_REPRODUCED" then ["The chosen allocation exactly matches this kernel's re-derivation of the declared objective over the declared inputs."]
      else if bcCount == 1 then ["1 asset differs between the chosen allocation and the re-derived optimal allocation, named with its binding constraint. This is not a finding of error."]
      else [NatToStr(bcCount) + " assets differ between the chosen allocation and the re-derived optimal allocation, each named with its binding constraint. This is not a finding of error."]
  }) +
  ["This kernel re-derives one candidate allocation using a fixed, published rule. It is not a competing optimizer and does not claim the re-derived allocation is better than the one chosen."]
}

method ComputeEligibleIds(elig: seq<EligEntry>) returns (eligibleIds: seq<seq<char>>)
  ensures eligibleIds == EligibleIdsPrefix(elig)
{
  reveal EligibleIdsPrefix;
  eligibleIds := [];
  var ei := 0;
  while ei < |elig|
    invariant 0 <= ei <= |elig|
    invariant eligibleIds == EligibleIdsPrefix(elig[..ei])
  {
    var e := elig[ei];
    if e.present && e.eligible {
      eligibleIds := eligibleIds + [e.asset_id];
    }
    assert elig[..ei + 1][..ei] == elig[..ei];
    assert elig[..ei + 1][ei] == e;
    ei := ei + 1;
  }
  assert elig[..|elig|] == elig;
}

method ComputeInvState(inv: seq<InvEntry>) returns (items: seq<InvItem>, dupIds: seq<seq<char>>)
  ensures items == BuildInvState(inv).items
  ensures dupIds == BuildInvState(inv).dup_ids
{
  reveal BuildInvState;
  items := [];
  dupIds := [];
  var ii := 0;
  while ii < |inv|
    invariant 0 <= ii <= |inv|
    invariant items == BuildInvState(inv[..ii]).items
    invariant dupIds == BuildInvState(inv[..ii]).dup_ids
  {
    var raw := inv[ii];
    var id := RawStrOrEmpty(raw.asset_id);
    if id != "" {
      if FindInvIdx(items, id) != -1 {
        dupIds := dupIds + [id];
      } else {
        var hc := DivFixed(ToFixed(raw.haircut_pct), 100 * SCALE);
        var avail := ToFixed(raw.available_amount);
        var adj := MulFixed(avail, SCALE - hc);
        var adjClamped := if adj > 0 then adj else 0;
        items := items + [InvItem(id, avail, ToFixed(raw.cost_bps), raw.hqla, hc, adjClamped)];
      }
    }
    assert inv[..ii + 1][..ii] == inv[..ii];
    assert inv[..ii + 1][ii] == raw;
    ii := ii + 1;
  }
  assert inv[..|inv|] == inv;
}

method ComputeEligibleItems(invItems: seq<InvItem>, eligibleIds: seq<seq<char>>) returns (eligibleItems: seq<InvItem>, totalAdj: int)
  ensures eligibleItems == FilterEligibleItems(invItems, eligibleIds)
  ensures totalAdj == SumAdjusted(eligibleItems)
{
  reveal FilterEligibleItems, SumAdjusted;
  eligibleItems := [];
  var fi := 0;
  while fi < |invItems|
    invariant 0 <= fi <= |invItems|
    invariant eligibleItems == FilterEligibleItems(invItems[..fi], eligibleIds)
  {
    var item := invItems[fi];
    if HasStr(eligibleIds, item.asset_id) {
      eligibleItems := eligibleItems + [item];
    }
    assert invItems[..fi + 1][..fi] == invItems[..fi];
    assert invItems[..fi + 1][fi] == item;
    fi := fi + 1;
  }
  assert invItems[..|invItems|] == invItems;

  totalAdj := 0;
  var ti := 0;
  while ti < |eligibleItems|
    invariant 0 <= ti <= |eligibleItems|
    invariant totalAdj == SumAdjusted(eligibleItems[..ti])
  {
    totalAdj := totalAdj + eligibleItems[ti].adjusted_value_fixed;
    assert eligibleItems[..ti + 1][..ti] == eligibleItems[..ti];
    assert eligibleItems[..ti + 1][ti] == eligibleItems[ti];
    ti := ti + 1;
  }
  assert eligibleItems[..|eligibleItems|] == eligibleItems;
}

method ComputeChosenState(chosen: seq<ChosenEntry>, invItems: seq<InvItem>) returns (entries: seq<ChosenAgg>, unknownIds: seq<seq<char>>)
  ensures entries == BuildChosenState(chosen, invItems).entries
  ensures unknownIds == BuildChosenState(chosen, invItems).unknown_ids
{
  reveal BuildChosenState;
  entries := [];
  unknownIds := [];
  var ci := 0;
  while ci < |chosen|
    invariant 0 <= ci <= |chosen|
    invariant entries == BuildChosenState(chosen[..ci], invItems).entries
    invariant unknownIds == BuildChosenState(chosen[..ci], invItems).unknown_ids
  {
    var raw := chosen[ci];
    var id := RawStrOrEmpty(raw.asset_id);
    if id != "" {
      var amt := ToFixed(raw.amount);
      entries := UpdateChosenAgg(entries, id, amt);
      if FindInvIdx(invItems, id) == -1 {
        unknownIds := unknownIds + [id];
      }
    }
    assert chosen[..ci + 1][..ci] == chosen[..ci];
    assert chosen[..ci + 1][ci] == raw;
    ci := ci + 1;
  }
  assert chosen[..|chosen|] == chosen;
}

method ComputeChosenSummary(entries: seq<ChosenAgg>, invItems: seq<InvItem>, eligibleIds: seq<seq<char>>, dp: int) returns (ineligible: seq<seq<char>>, cost: int, adjTotal: int, inelAmt: int, allocOut: seq<AllocOut>)
  ensures ineligible == ChosenIneligibleIds(entries, eligibleIds)
  ensures cost == ChosenCost(entries, invItems)
  ensures adjTotal == ChosenAdjustedTotal(entries, invItems)
  ensures inelAmt == ChosenIneligibleAmount(entries, invItems, eligibleIds)
  ensures allocOut == FormatChosenAgg(entries, dp)
{
  reveal ChosenIneligibleIds, ChosenCost, ChosenAdjustedTotal, ChosenIneligibleAmount, FormatChosenAgg;
  ineligible := [];
  cost := 0;
  adjTotal := 0;
  inelAmt := 0;
  allocOut := [];
  var li := 0;
  while li < |entries|
    invariant 0 <= li <= |entries|
    invariant ineligible == ChosenIneligibleIds(entries[..li], eligibleIds)
    invariant cost == ChosenCost(entries[..li], invItems)
    invariant adjTotal == ChosenAdjustedTotal(entries[..li], invItems)
    invariant inelAmt == ChosenIneligibleAmount(entries[..li], invItems, eligibleIds)
    invariant allocOut == FormatChosenAgg(entries[..li], dp)
  {
    var c := entries[li];
    allocOut := allocOut + [AllocOut(c.asset_id, FixedToPlainString(c.amount_fixed, dp))];
    if !HasStr(eligibleIds, c.asset_id) {
      ineligible := ineligible + [c.asset_id];
    }
    var idx := FindInvIdx(invItems, c.asset_id);
    if idx != -1 {
      var item := invItems[idx];
      cost := cost + MulFixed(c.amount_fixed, item.cost_bps_fixed);
      var mult := if item.haircut_fixed >= SCALE then 0 else SCALE - item.haircut_fixed;
      adjTotal := adjTotal + MulFixed(c.amount_fixed, mult);
      if !HasStr(eligibleIds, c.asset_id) {
        inelAmt := inelAmt + c.amount_fixed;
      }
    }
    assert entries[..li + 1][..li] == entries[..li];
    assert entries[..li + 1][li] == c;
    li := li + 1;
  }
  assert entries[..|entries|] == entries;
}

method ComputeSortItems(obj: seq<char>, eligibleItems: seq<InvItem>) returns (ordered: seq<InvItem>)
  ensures ordered == SortItemsPrefix(obj, eligibleItems)
{
  reveal SortItemsPrefix;
  ordered := [];
  var si := 0;
  while si < |eligibleItems|
    invariant 0 <= si <= |eligibleItems|
    invariant ordered == SortItemsPrefix(obj, eligibleItems[..si])
  {
    ordered := InsertItem(obj, eligibleItems[si], ordered);
    assert eligibleItems[..si + 1][..si] == eligibleItems[..si];
    assert eligibleItems[..si + 1][si] == eligibleItems[si];
    si := si + 1;
  }
  assert eligibleItems[..|eligibleItems|] == eligibleItems;
}

method ComputeGreedy(ordered: seq<InvItem>, obligationFixed: int) returns (optAlloc: seq<AllocFixed>, remaining: int)
  ensures optAlloc == GreedyAlloc(ordered, obligationFixed).alloc
  ensures remaining == GreedyAlloc(ordered, obligationFixed).remaining
{
  reveal GreedyAlloc;
  optAlloc := [];
  remaining := obligationFixed;
  var gi := 0;
  while gi < |ordered|
    invariant 0 <= gi <= |ordered|
    invariant optAlloc == GreedyAlloc(ordered[..gi], obligationFixed).alloc
    invariant remaining == GreedyAlloc(ordered[..gi], obligationFixed).remaining
  {
    var item := ordered[gi];
    if remaining > 0 && item.adjusted_value_fixed > 0 {
      var takeAdj := if item.adjusted_value_fixed < remaining then item.adjusted_value_fixed else remaining;
      var factor := SCALE - item.haircut_fixed;
      var rawAmt := if factor <= 0 then 0 else DivFixed(MulFixed(takeAdj, SCALE), factor);
      optAlloc := optAlloc + [AllocFixed(item.asset_id, rawAmt, takeAdj)];
      remaining := remaining - takeAdj;
    }
    assert ordered[..gi + 1][..gi] == ordered[..gi];
    assert ordered[..gi + 1][gi] == item;
    gi := gi + 1;
  }
  assert ordered[..|ordered|] == ordered;
}

method ComputeOptimalSummary(optAlloc: seq<AllocFixed>, invItems: seq<InvItem>, dp: int) returns (allocOut: seq<AllocOut>, cost: int, adjTotal: int, optIds: seq<seq<char>>)
  ensures allocOut == FormatAllocFixed(optAlloc, dp)
  ensures cost == AllocCost(optAlloc, invItems)
  ensures adjTotal == AllocAdjustedTotal(optAlloc)
  ensures optIds == AllocIds(optAlloc)
{
  reveal FormatAllocFixed, AllocCost, AllocAdjustedTotal, AllocIds;
  allocOut := [];
  cost := 0;
  adjTotal := 0;
  optIds := [];
  var oi := 0;
  while oi < |optAlloc|
    invariant 0 <= oi <= |optAlloc|
    invariant allocOut == FormatAllocFixed(optAlloc[..oi], dp)
    invariant cost == AllocCost(optAlloc[..oi], invItems)
    invariant adjTotal == AllocAdjustedTotal(optAlloc[..oi])
    invariant optIds == AllocIds(optAlloc[..oi])
  {
    var a := optAlloc[oi];
    allocOut := allocOut + [AllocOut(a.asset_id, FixedToPlainString(a.amount_fixed, dp))];
    var idx := FindInvIdx(invItems, a.asset_id);
    var itemCost := if idx == -1 then 0 else invItems[idx].cost_bps_fixed;
    cost := cost + MulFixed(a.amount_fixed, itemCost);
    adjTotal := adjTotal + a.adjusted_value_fixed;
    optIds := optIds + [a.asset_id];
    assert optAlloc[..oi + 1][..oi] == optAlloc[..oi];
    assert optAlloc[..oi + 1][oi] == a;
    oi := oi + 1;
  }
  assert optAlloc[..|optAlloc|] == optAlloc;
}

method ComputeChosenIdsList(chosenEntries: seq<ChosenAgg>) returns (chIds: seq<seq<char>>)
  ensures chIds == ChosenIds(chosenEntries)
{
  reveal ChosenIds;
  chIds := [];
  var ki := 0;
  while ki < |chosenEntries|
    invariant 0 <= ki <= |chosenEntries|
    invariant chIds == ChosenIds(chosenEntries[..ki])
  {
    chIds := chIds + [chosenEntries[ki].asset_id];
    assert chosenEntries[..ki + 1][..ki] == chosenEntries[..ki];
    assert chosenEntries[..ki + 1][ki] == chosenEntries[ki];
    ki := ki + 1;
  }
  assert chosenEntries[..|chosenEntries|] == chosenEntries;
}

method ComputeUniqueSortedIds(combinedIds: seq<seq<char>>) returns (sortedIds: seq<seq<char>>)
  ensures sortedIds == SortStringsPrefix(UniqueStrs(combinedIds))
{
  reveal UniqueStrs, SortStringsPrefix;
  var uniqIds: seq<seq<char>> := [];
  var ui := 0;
  while ui < |combinedIds|
    invariant 0 <= ui <= |combinedIds|
    invariant uniqIds == UniqueStrs(combinedIds[..ui])
  {
    if !HasStr(uniqIds, combinedIds[ui]) {
      uniqIds := uniqIds + [combinedIds[ui]];
    }
    assert combinedIds[..ui + 1][..ui] == combinedIds[..ui];
    assert combinedIds[..ui + 1][ui] == combinedIds[ui];
    ui := ui + 1;
  }
  assert combinedIds[..|combinedIds|] == combinedIds;

  sortedIds := [];
  var wi := 0;
  while wi < |uniqIds|
    invariant 0 <= wi <= |uniqIds|
    invariant sortedIds == SortStringsPrefix(uniqIds[..wi])
  {
    sortedIds := InsertStr(uniqIds[wi], sortedIds);
    assert uniqIds[..wi + 1][..wi] == uniqIds[..wi];
    assert uniqIds[..wi + 1][wi] == uniqIds[wi];
    wi := wi + 1;
  }
  assert uniqIds[..|uniqIds|] == uniqIds;
}

method ComputeBindingConstraintsList(sortedIds: seq<seq<char>>, optAlloc: seq<AllocFixed>, chosenEntries: seq<ChosenAgg>, invItems: seq<InvItem>, eligibleIds: seq<seq<char>>, dp: int) returns (bcs: seq<BindingConstraint>)
  ensures bcs == BuildBindingConstraints(sortedIds, optAlloc, chosenEntries, invItems, eligibleIds, dp)
{
  reveal BuildBindingConstraints;
  bcs := [];
  var bi := 0;
  while bi < |sortedIds|
    invariant 0 <= bi <= |sortedIds|
    invariant bcs == BuildBindingConstraints(sortedIds[..bi], optAlloc, chosenEntries, invItems, eligibleIds, dp)
  {
    var id := sortedIds[bi];
    var oIdx := FindAllocIdx(optAlloc, id);
    var cIdx := FindChosenIdx(chosenEntries, id);
    var optAmt := if oIdx == -1 then 0 else optAlloc[oIdx].amount_fixed;
    var chAmt := if cIdx == -1 then 0 else chosenEntries[cIdx].amount_fixed;
    if optAmt != chAmt {
      bcs := bcs + [BindingConstraint(
        id,
        FixedToPlainString(optAmt, dp),
        FixedToPlainString(chAmt, dp),
        BindingReason(invItems, eligibleIds, id, optAmt, chAmt)
      )];
    }
    assert sortedIds[..bi + 1][..bi] == sortedIds[..bi];
    assert sortedIds[..bi + 1][bi] == id;
    bi := bi + 1;
  }
  assert sortedIds[..|sortedIds|] == sortedIds;
}

method ComputeJudgment(objective_in: ValInput, obj: OptStr) returns (judgment: OptJudgment)
  ensures judgment == ExpectedJudgment(objective_in, obj)
{
  reveal ExpectedJudgment;
  match obj {
    case NoStr =>
      judgment := SomeJudgment(
        [JudgmentField("objective", "No objective was declared. Reproducibility cannot be tested against an objective that was never stated.", EchoOptVal(objective_in))],
        JUDGMENT_WRAPPER_REASON
      );
    case SomeStr(s) =>
      if IsKnownObjective(s) {
        judgment := NoJudgment;
      } else {
        judgment := SomeJudgment(
          [JudgmentField("objective", "\"" + s + "\" is a caller-named objective this kernel has no fixed re-derivation rule for. Only " + KNOWN_OBJ_LIST + " are re-derivable; a caller-named objective is recorded but not solved.", OVStr(s))],
          JUDGMENT_WRAPPER_REASON
        );
      }
  }
}

method ComputeExceptions(
  obligationFixed: int,
  eligLen: int,
  invLen: int,
  dupInvIds: seq<seq<char>>,
  totalEligAdj: int,
  chosenUnknownIds: seq<seq<char>>,
  dp: int
) returns (exceptions: seq<ExceptionEntry>)
  ensures exceptions == ExpectedExceptions(obligationFixed, eligLen, invLen, dupInvIds, totalEligAdj, chosenUnknownIds, dp)
{
  reveal ExpectedExceptions;
  exceptions := [];
  if obligationFixed <= 0 {
    exceptions := exceptions + [ExceptionEntry("obligation_amount", "obligation_amount must be a positive value. A zero or negative obligation has no coverage target to re-derive against.")];
  }
  if eligLen == 0 {
    exceptions := exceptions + [ExceptionEntry("eligibility_schedule", "No eligibility schedule entries were supplied. Without a declared eligible set, no candidate can be included in a re-derived allocation.")];
  }
  if invLen == 0 {
    exceptions := exceptions + [ExceptionEntry("inventory_snapshot", "No inventory snapshot entries were supplied. Without declared inventory there is nothing to allocate.")];
  }
  if |dupInvIds| > 0 {
    exceptions := exceptions + [ExceptionEntry("inventory_snapshot", "duplicate asset_id entries were supplied and only the first was kept: " + JoinComma(dupInvIds))];
  }
  if obligationFixed > 0 && eligLen > 0 && invLen > 0 && totalEligAdj < obligationFixed {
    exceptions := exceptions + [ExceptionEntry("inventory_snapshot", "total eligible haircut-adjusted inventory (" + FixedToPlainString(totalEligAdj, dp) + ") is below the obligation amount (" + FixedToPlainString(obligationFixed, dp) + "). No allocation, chosen or re-derived, can fully cover this obligation from the declared eligible set.")];
  }
  if |chosenUnknownIds| > 0 {
    exceptions := exceptions + [ExceptionEntry("allocation_chosen", "the chosen allocation references asset_id values absent from the declared inventory snapshot: " + JoinComma(chosenUnknownIds))];
  }
}

method ComputeRationale(
  obj: OptStr,
  eligCount: nat,
  inputsInsufficient: bool,
  verdict: OptStr,
  bcCount: nat
) returns (rationale: seq<seq<char>>)
  ensures rationale == ExpectedRationale(obj, eligCount, inputsInsufficient, verdict, bcCount)
{
  reveal ExpectedRationale;
  rationale := [];
  match obj {
    case NoStr =>
      rationale := rationale + ["No objective was declared, so no reproducibility verdict could be computed against one."];
    case SomeStr(s) =>
      if IsKnownObjective(s) {
        rationale := rationale + ["Objective \"" + s + "\" was re-derived against " + NatToStr(eligCount) + " eligible inventory item" + (if eligCount == 1 then "" else "s") + " using this kernel's fixed greedy rule for that objective."];
      } else {
        rationale := rationale + ["Objective \"" + s + "\" is caller-named and has no fixed re-derivation rule in this kernel, so no optimal allocation was computed."];
      }
  }
  rationale := rationale + [
    if inputsInsufficient then "One or more declared inputs were insufficient to decide reproducibility; see exceptions."
    else "The declared eligibility schedule, inventory snapshot and obligation amount were sufficient to attempt a re-derivation."
  ];
  if verdict.SomeStr? {
    var v := verdict.s;
    if v == "ADR_REPRODUCED" {
      rationale := rationale + ["The chosen allocation exactly matches this kernel's re-derivation of the declared objective over the declared inputs."];
    } else if bcCount == 1 {
      rationale := rationale + ["1 asset differs between the chosen allocation and the re-derived optimal allocation, named with its binding constraint. This is not a finding of error."];
    } else {
      rationale := rationale + [NatToStr(bcCount) + " assets differ between the chosen allocation and the re-derived optimal allocation, each named with its binding constraint. This is not a finding of error."];
    }
  }
  rationale := rationale + ["This kernel re-derives one candidate allocation using a fixed, published rule. It is not a competing optimizer and does not claim the re-derived allocation is better than the one chosen."];
}

method TwinCompute(
  obligation_ref_in: ValInput,
  as_of_in: ValInput,
  eligibility_schedule_ref_in: ValInput,
  inventory_ref_in: ValInput,
  haircut_table_version_in: ValInput,
  obligation_amount_in: StrInput,
  eligibility_schedule_in: seq<EligEntry>,
  inventory_snapshot_in: seq<InvEntry>,
  objective_in: ValInput,
  allocation_chosen_in: seq<ChosenEntry>,
  rounding_decimal_places_in: OptIntInput,
  rounding_mode_in: StrInput
) returns (o: Out)
  ensures o.obligation_ref == EchoOptVal(obligation_ref_in)
  ensures o.as_of == EchoOptVal(as_of_in)
  ensures o.eligibility_schedule_ref == EchoOptVal(eligibility_schedule_ref_in)
  ensures o.inventory_ref == EchoOptVal(inventory_ref_in)
  ensures o.haircut_table_version == EchoOptVal(haircut_table_version_in)
  ensures o.objective == ResolveObjective(objective_in)
  ensures o.rounding.decimal_places == ResolveDecimalPlaces(rounding_decimal_places_in)
  ensures o.rounding.mode == ResolveRoundingMode(rounding_mode_in)
  ensures o.judgment_required == ExpectedJudgment(objective_in, o.objective)
  ensures o.obligation.amount == FixedToPlainString(ToFixed(obligation_amount_in), o.rounding.decimal_places)
  ensures o.obligation.positive == (ToFixed(obligation_amount_in) > 0)
  ensures o.reproducibility.optimal_allocation == (if o.objective.SomeStr? && IsKnownObjective(o.objective.s) && o.obligation.positive && |eligibility_schedule_in| > 0 && |inventory_snapshot_in| > 0 && SumAdjusted(FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))) >= ToFixed(obligation_amount_in) then FormatAllocFixed(GreedyAlloc(SortItemsPrefix(o.objective.s, FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))), ToFixed(obligation_amount_in)).alloc, o.rounding.decimal_places) else [])
  ensures o.reproducibility.chosen_allocation == FormatChosenAgg(BuildChosenState(allocation_chosen_in, BuildInvState(inventory_snapshot_in).items).entries, o.rounding.decimal_places)
  ensures o.reproducibility.obligation_covered_by_chosen == (ChosenAdjustedTotal(BuildChosenState(allocation_chosen_in, BuildInvState(inventory_snapshot_in).items).entries, BuildInvState(inventory_snapshot_in).items) >= ToFixed(obligation_amount_in))
  ensures o.reproducibility.obligation_covered_by_optimal == (if o.objective.SomeStr? && IsKnownObjective(o.objective.s) && o.obligation.positive && |eligibility_schedule_in| > 0 && |inventory_snapshot_in| > 0 && SumAdjusted(FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))) >= ToFixed(obligation_amount_in) then SomeBool(AllocAdjustedTotal(GreedyAlloc(SortItemsPrefix(o.objective.s, FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))), ToFixed(obligation_amount_in)).alloc) >= ToFixed(obligation_amount_in)) else NoBool)
  ensures o.delta.cost_chosen == FixedToPlainString(ChosenCost(BuildChosenState(allocation_chosen_in, BuildInvState(inventory_snapshot_in).items).entries, BuildInvState(inventory_snapshot_in).items), o.rounding.decimal_places)
  ensures o.delta.cost_optimal == (if o.objective.SomeStr? && IsKnownObjective(o.objective.s) && o.obligation.positive && |eligibility_schedule_in| > 0 && |inventory_snapshot_in| > 0 && SumAdjusted(FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))) >= ToFixed(obligation_amount_in) then SomeStr(FixedToPlainString(AllocCost(GreedyAlloc(SortItemsPrefix(o.objective.s, FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))), ToFixed(obligation_amount_in)).alloc, BuildInvState(inventory_snapshot_in).items), o.rounding.decimal_places)) else NoStr)
  ensures o.delta.cost_delta == (if o.objective.SomeStr? && IsKnownObjective(o.objective.s) && o.obligation.positive && |eligibility_schedule_in| > 0 && |inventory_snapshot_in| > 0 && SumAdjusted(FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))) >= ToFixed(obligation_amount_in) then SomeStr(FixedToPlainString(ChosenCost(BuildChosenState(allocation_chosen_in, BuildInvState(inventory_snapshot_in).items).entries, BuildInvState(inventory_snapshot_in).items) - AllocCost(GreedyAlloc(SortItemsPrefix(o.objective.s, FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))), ToFixed(obligation_amount_in)).alloc, BuildInvState(inventory_snapshot_in).items), o.rounding.decimal_places)) else NoStr)
  ensures o.delta.eligibility.ineligible_assets_in_chosen == ChosenIneligibleIds(BuildChosenState(allocation_chosen_in, BuildInvState(inventory_snapshot_in).items).entries, EligibleIdsPrefix(eligibility_schedule_in))
  ensures o.delta.eligibility.ineligible_amount_total == FixedToPlainString(ChosenIneligibleAmount(BuildChosenState(allocation_chosen_in, BuildInvState(inventory_snapshot_in).items).entries, BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in)), o.rounding.decimal_places)
  ensures o.binding_constraints == (if o.objective.SomeStr? && IsKnownObjective(o.objective.s) && o.obligation.positive && |eligibility_schedule_in| > 0 && |inventory_snapshot_in| > 0 && SumAdjusted(FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))) >= ToFixed(obligation_amount_in) then BuildBindingConstraints(SortStringsPrefix(UniqueStrs(AllocIds(GreedyAlloc(SortItemsPrefix(o.objective.s, FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))), ToFixed(obligation_amount_in)).alloc) + ChosenIds(BuildChosenState(allocation_chosen_in, BuildInvState(inventory_snapshot_in).items).entries))), GreedyAlloc(SortItemsPrefix(o.objective.s, FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))), ToFixed(obligation_amount_in)).alloc, BuildChosenState(allocation_chosen_in, BuildInvState(inventory_snapshot_in).items).entries, BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in), o.rounding.decimal_places) else [])
  ensures o.reproducibility.verdict == (if o.objective.SomeStr? && IsKnownObjective(o.objective.s) && o.obligation.positive && |eligibility_schedule_in| > 0 && |inventory_snapshot_in| > 0 && SumAdjusted(FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))) >= ToFixed(obligation_amount_in) then (if |o.binding_constraints| > 0 then SomeStr("ADR_DIVERGENT") else SomeStr("ADR_REPRODUCED")) else NoStr)
  ensures o.exceptions == ExpectedExceptions(ToFixed(obligation_amount_in), |eligibility_schedule_in|, |inventory_snapshot_in|, BuildInvState(inventory_snapshot_in).dup_ids, SumAdjusted(FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))), BuildChosenState(allocation_chosen_in, BuildInvState(inventory_snapshot_in).items).unknown_ids, o.rounding.decimal_places)
  ensures o.rationale == ExpectedRationale(o.objective, |FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))|, !o.obligation.positive || |eligibility_schedule_in| == 0 || |inventory_snapshot_in| == 0 || (o.obligation.positive && SumAdjusted(FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))) < ToFixed(obligation_amount_in)), o.reproducibility.verdict, |o.binding_constraints|)
  ensures o.not_proven == NOT_PROVEN
  ensures o.fence == FENCE_TEXT
{
  var dp := match rounding_decimal_places_in {
    case OIInt(v) => v
    case _ => 2
  };
  var rMode := match rounding_mode_in {
    case SStr(s) => if s == "half_up" || s == "half_even" || s == "truncate" then s else "half_up"
    case _ => "half_up"
  };
  var obj: OptStr := match objective_in {
    case VStr(s) =>
      var t := JsTrim(s);
      if t == "" then NoStr else SomeStr(t)
    case _ => NoStr
  };

  var judgment := ComputeJudgment(objective_in, obj);

  var obligationFixed := ToFixed(obligation_amount_in);
  var obligationPositive := obligationFixed > 0;

  var eligibleIds := ComputeEligibleIds(eligibility_schedule_in);
  var invItems, dupInvIds := ComputeInvState(inventory_snapshot_in);
  var eligibleItems, totalEligibleAdjusted := ComputeEligibleItems(invItems, eligibleIds);

  var inputsInsufficient := !obligationPositive || |eligibility_schedule_in| == 0 || |inventory_snapshot_in| == 0 || (obligationPositive && totalEligibleAdjusted < obligationFixed);

  var chosenEntries, chosenUnknownIds := ComputeChosenState(allocation_chosen_in, invItems);
  var exceptions := ComputeExceptions(obligationFixed, |eligibility_schedule_in|, |inventory_snapshot_in|, dupInvIds, totalEligibleAdjusted, chosenUnknownIds, dp);
  var chosenIneligible, chosenCost, chosenAdjusted, chosenIneligibleAmt, chosenAllocOut := ComputeChosenSummary(chosenEntries, invItems, eligibleIds, dp);

  var verdict: OptStr := NoStr;
  var optimalAllocOut: seq<AllocOut> := [];
  var optimalCostOpt: OptStr := NoStr;
  var optimalDeltaOpt: OptStr := NoStr;
  var optimalCoveredOpt: OptBool := NoBool;
  var bindingConstraints: seq<BindingConstraint> := [];

  var canSolve := obj.SomeStr? && IsKnownObjective(obj.s) && !inputsInsufficient;
  if canSolve {
    var ordered := ComputeSortItems(obj.s, eligibleItems);
    var optAllocFixed, _ := ComputeGreedy(ordered, obligationFixed);
    var optOut, optimalCost, optimalAdjusted, optIds := ComputeOptimalSummary(optAllocFixed, invItems, dp);
    optimalAllocOut := optOut;
    var chIds := ComputeChosenIdsList(chosenEntries);
    var sortedIds := ComputeUniqueSortedIds(optIds + chIds);
    bindingConstraints := ComputeBindingConstraintsList(sortedIds, optAllocFixed, chosenEntries, invItems, eligibleIds, dp);

    optimalCostOpt := SomeStr(FixedToPlainString(optimalCost, dp));
    optimalDeltaOpt := SomeStr(FixedToPlainString(chosenCost - optimalCost, dp));
    optimalCoveredOpt := SomeBool(optimalAdjusted >= obligationFixed);
    verdict := if |bindingConstraints| > 0 then SomeStr("ADR_DIVERGENT") else SomeStr("ADR_REPRODUCED");
  }

  var rationale := ComputeRationale(obj, |eligibleItems|, inputsInsufficient, verdict, |bindingConstraints|);

  o := Out(
    EchoOptVal(obligation_ref_in),
    EchoOptVal(as_of_in),
    EchoOptVal(eligibility_schedule_ref_in),
    EchoOptVal(inventory_ref_in),
    EchoOptVal(haircut_table_version_in),
    obj,
    RoundingOut(dp, rMode),
    judgment,
    ObligationOut(FixedToPlainString(obligationFixed, dp), obligationPositive),
    ReproducibilityOut(verdict, optimalAllocOut, chosenAllocOut, chosenAdjusted >= obligationFixed, optimalCoveredOpt),
    DeltaOut(
      FixedToPlainString(chosenCost, dp),
      optimalCostOpt,
      optimalDeltaOpt,
      DeltaEligibilityOut(chosenIneligible, FixedToPlainString(chosenIneligibleAmt, dp))
    ),
    bindingConstraints,
    exceptions,
    rationale,
    NOT_PROVEN,
    FENCE_TEXT
  );
}

method TwinComputeFull(
  obligation_ref_in: ValInput,
  as_of_in: ValInput,
  eligibility_schedule_ref_in: ValInput,
  inventory_ref_in: ValInput,
  haircut_table_version_in: ValInput,
  obligation_amount_in: StrInput,
  eligibility_schedule_in: seq<EligEntry>,
  inventory_snapshot_in: seq<InvEntry>,
  objective_in: ValInput,
  allocation_chosen_in: seq<ChosenEntry>,
  rounding_decimal_places_in: OptIntInput,
  rounding_mode_in: StrInput
) returns (o: Out)
{
  o := TwinCompute(
    obligation_ref_in,
    as_of_in,
    eligibility_schedule_ref_in,
    inventory_ref_in,
    haircut_table_version_in,
    obligation_amount_in,
    eligibility_schedule_in,
    inventory_snapshot_in,
    objective_in,
    allocation_chosen_in,
    rounding_decimal_places_in,
    rounding_mode_in
  );
}

method AssertSpec(
  obligation_ref_in: ValInput,
  as_of_in: ValInput,
  eligibility_schedule_ref_in: ValInput,
  inventory_ref_in: ValInput,
  haircut_table_version_in: ValInput,
  obligation_amount_in: StrInput,
  eligibility_schedule_in: seq<EligEntry>,
  inventory_snapshot_in: seq<InvEntry>,
  objective_in: ValInput,
  allocation_chosen_in: seq<ChosenEntry>,
  rounding_decimal_places_in: OptIntInput,
  rounding_mode_in: StrInput
)
{
  var o := TwinCompute(
    obligation_ref_in,
    as_of_in,
    eligibility_schedule_ref_in,
    inventory_ref_in,
    haircut_table_version_in,
    obligation_amount_in,
    eligibility_schedule_in,
    inventory_snapshot_in,
    objective_in,
    allocation_chosen_in,
    rounding_decimal_places_in,
    rounding_mode_in
  );
  assert o.obligation_ref == EchoOptVal(obligation_ref_in);
  assert o.as_of == EchoOptVal(as_of_in);
  assert o.eligibility_schedule_ref == EchoOptVal(eligibility_schedule_ref_in);
  assert o.inventory_ref == EchoOptVal(inventory_ref_in);
  assert o.haircut_table_version == EchoOptVal(haircut_table_version_in);
  assert o.objective == ResolveObjective(objective_in);
  assert o.rounding.decimal_places == ResolveDecimalPlaces(rounding_decimal_places_in);
  assert o.rounding.mode == ResolveRoundingMode(rounding_mode_in);
  assert o.judgment_required == ExpectedJudgment(objective_in, o.objective);
  assert o.obligation.amount == FixedToPlainString(ToFixed(obligation_amount_in), o.rounding.decimal_places);
  assert o.obligation.positive == (ToFixed(obligation_amount_in) > 0);
  assert o.reproducibility.optimal_allocation == (if o.objective.SomeStr? && IsKnownObjective(o.objective.s) && o.obligation.positive && |eligibility_schedule_in| > 0 && |inventory_snapshot_in| > 0 && SumAdjusted(FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))) >= ToFixed(obligation_amount_in) then FormatAllocFixed(GreedyAlloc(SortItemsPrefix(o.objective.s, FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))), ToFixed(obligation_amount_in)).alloc, o.rounding.decimal_places) else []);
  assert o.reproducibility.chosen_allocation == FormatChosenAgg(BuildChosenState(allocation_chosen_in, BuildInvState(inventory_snapshot_in).items).entries, o.rounding.decimal_places);
  assert o.reproducibility.obligation_covered_by_chosen == (ChosenAdjustedTotal(BuildChosenState(allocation_chosen_in, BuildInvState(inventory_snapshot_in).items).entries, BuildInvState(inventory_snapshot_in).items) >= ToFixed(obligation_amount_in));
  assert o.reproducibility.obligation_covered_by_optimal == (if o.objective.SomeStr? && IsKnownObjective(o.objective.s) && o.obligation.positive && |eligibility_schedule_in| > 0 && |inventory_snapshot_in| > 0 && SumAdjusted(FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))) >= ToFixed(obligation_amount_in) then SomeBool(AllocAdjustedTotal(GreedyAlloc(SortItemsPrefix(o.objective.s, FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))), ToFixed(obligation_amount_in)).alloc) >= ToFixed(obligation_amount_in)) else NoBool);
  assert o.delta.cost_chosen == FixedToPlainString(ChosenCost(BuildChosenState(allocation_chosen_in, BuildInvState(inventory_snapshot_in).items).entries, BuildInvState(inventory_snapshot_in).items), o.rounding.decimal_places);
  assert o.delta.cost_optimal == (if o.objective.SomeStr? && IsKnownObjective(o.objective.s) && o.obligation.positive && |eligibility_schedule_in| > 0 && |inventory_snapshot_in| > 0 && SumAdjusted(FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))) >= ToFixed(obligation_amount_in) then SomeStr(FixedToPlainString(AllocCost(GreedyAlloc(SortItemsPrefix(o.objective.s, FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))), ToFixed(obligation_amount_in)).alloc, BuildInvState(inventory_snapshot_in).items), o.rounding.decimal_places)) else NoStr);
  assert o.delta.cost_delta == (if o.objective.SomeStr? && IsKnownObjective(o.objective.s) && o.obligation.positive && |eligibility_schedule_in| > 0 && |inventory_snapshot_in| > 0 && SumAdjusted(FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))) >= ToFixed(obligation_amount_in) then SomeStr(FixedToPlainString(ChosenCost(BuildChosenState(allocation_chosen_in, BuildInvState(inventory_snapshot_in).items).entries, BuildInvState(inventory_snapshot_in).items) - AllocCost(GreedyAlloc(SortItemsPrefix(o.objective.s, FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))), ToFixed(obligation_amount_in)).alloc, BuildInvState(inventory_snapshot_in).items), o.rounding.decimal_places)) else NoStr);
  assert o.delta.eligibility.ineligible_assets_in_chosen == ChosenIneligibleIds(BuildChosenState(allocation_chosen_in, BuildInvState(inventory_snapshot_in).items).entries, EligibleIdsPrefix(eligibility_schedule_in));
  assert o.delta.eligibility.ineligible_amount_total == FixedToPlainString(ChosenIneligibleAmount(BuildChosenState(allocation_chosen_in, BuildInvState(inventory_snapshot_in).items).entries, BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in)), o.rounding.decimal_places);
  assert o.binding_constraints == (if o.objective.SomeStr? && IsKnownObjective(o.objective.s) && o.obligation.positive && |eligibility_schedule_in| > 0 && |inventory_snapshot_in| > 0 && SumAdjusted(FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))) >= ToFixed(obligation_amount_in) then BuildBindingConstraints(SortStringsPrefix(UniqueStrs(AllocIds(GreedyAlloc(SortItemsPrefix(o.objective.s, FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))), ToFixed(obligation_amount_in)).alloc) + ChosenIds(BuildChosenState(allocation_chosen_in, BuildInvState(inventory_snapshot_in).items).entries))), GreedyAlloc(SortItemsPrefix(o.objective.s, FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))), ToFixed(obligation_amount_in)).alloc, BuildChosenState(allocation_chosen_in, BuildInvState(inventory_snapshot_in).items).entries, BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in), o.rounding.decimal_places) else []);
  assert o.reproducibility.verdict == (if o.objective.SomeStr? && IsKnownObjective(o.objective.s) && o.obligation.positive && |eligibility_schedule_in| > 0 && |inventory_snapshot_in| > 0 && SumAdjusted(FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))) >= ToFixed(obligation_amount_in) then (if |o.binding_constraints| > 0 then SomeStr("ADR_DIVERGENT") else SomeStr("ADR_REPRODUCED")) else NoStr);
  assert o.exceptions == ExpectedExceptions(ToFixed(obligation_amount_in), |eligibility_schedule_in|, |inventory_snapshot_in|, BuildInvState(inventory_snapshot_in).dup_ids, SumAdjusted(FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))), BuildChosenState(allocation_chosen_in, BuildInvState(inventory_snapshot_in).items).unknown_ids, o.rounding.decimal_places);
  assert o.rationale == ExpectedRationale(o.objective, |FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))|, !o.obligation.positive || |eligibility_schedule_in| == 0 || |inventory_snapshot_in| == 0 || (o.obligation.positive && SumAdjusted(FilterEligibleItems(BuildInvState(inventory_snapshot_in).items, EligibleIdsPrefix(eligibility_schedule_in))) < ToFixed(obligation_amount_in)), o.reproducibility.verdict, |o.binding_constraints|);
  assert o.not_proven == NOT_PROVEN;
  assert o.fence == FENCE_TEXT;
}

lemma LemmaNotAllDigitsAt(s: seq<char>, i: nat)
  requires i < |s| && !IsDigit(s[i])
  ensures !AllDigits(s)
  decreases i
{
  reveal AllDigits;
  if i == 0 {
  } else {
    assert s[1..][i - 1] == s[i];
    LemmaNotAllDigitsAt(s[1..], i - 1);
  }
}

lemma LemmaHasBadChar(s: seq<char>, i: nat)
  requires i < |s| && !IsDigit(s[i]) && s[i] != '.'
  ensures !IsValidDecBody(s)
{
  reveal FindDot;
  var dot := FindDot(s, 0);
  if dot == -1 {
    LemmaNotAllDigitsAt(s, i);
  } else if i < dot {
    assert s[..dot][i] == s[i];
    LemmaNotAllDigitsAt(s[..dot], i);
  } else {
    assert i > dot;
    assert s[dot + 1..][i - dot - 1] == s[i];
    LemmaNotAllDigitsAt(s[dot + 1..], i - dot - 1);
  }
}

lemma LemmaParseZeros(n: nat, acc: int)
  ensures ParseNatAcc(Zeros(n), acc) == acc * Pow10(n)
  decreases n
{
  reveal Zeros, ParseNatAcc, Pow10;
  if n == 0 {
  } else {
    assert Zeros(n)[0] == '0';
    assert Zeros(n)[1..] == Zeros(n - 1);
    assert ParseNatAcc(Zeros(n), acc) == ParseNatAcc(Zeros(n - 1), acc * 10);
    LemmaParseZeros(n - 1, acc * 10);
    assert (acc * 10) * Pow10(n - 1) == acc * (10 * Pow10(n - 1));
  }
}

lemma LemmaDivExact(a: int, d: int, q: int)
  requires d > 0 && a == q * d
  ensures a / d == q
{
  var q0 := a / d;
  var r0 := a % d;
  assert a == d * q0 + r0;
  assert 0 <= r0 < d;
  assert d * q - d * q0 == d * (q - q0);
  assert d * (q - q0) == r0;
  if q > q0 {
    assert q - q0 >= 1;
    assert d * (q - q0) >= d;
  } else if q < q0 {
    assert q - q0 <= -1;
    assert d * (q - q0) <= -d;
  }
}

lemma LemmaTruncDivExact(q: int, b: int)
  requires b > 0 && q >= 0
  ensures TruncDiv(q * b, b) == q
{
  assert q * b >= 0;
  LemmaDivExact(q * b, b, q);
}

lemma LemmaMulFixedExact(a: int, b: int, q: int)
  requires q >= 0 && a * b == q * SCALE
  ensures MulFixed(a, b) == q
{
  reveal MulFixed;
  LemmaTruncDivExact(q, SCALE);
}

lemma LemmaDivFixedExact(a: int, b: int, q: int)
  requires b > 0 && q >= 0 && a * SCALE == q * b
  ensures DivFixed(a, b) == q
{
  reveal DivFixed;
  LemmaTruncDivExact(q, b);
}

lemma LemmaMulDivScale(a: int)
  ensures MulFixed(a, SCALE) == a
  ensures DivFixed(a, SCALE) == a
{
  reveal MulFixed, DivFixed;
  if a >= 0 {
    assert a * SCALE >= 0;
    LemmaDivExact(a * SCALE, SCALE, a);
  } else {
    assert a * SCALE < 0;
    assert -(a * SCALE) == (-a) * SCALE;
    LemmaDivExact((-a) * SCALE, SCALE, -a);
  }
}

lemma LemmaPow10Small()
  ensures Pow10(8) == SCALE
  ensures Pow10(9) == 1000000000
{
  reveal Pow10;
  assert Pow10(0) == 1;
  assert Pow10(1) == 10;
  assert Pow10(2) == 100;
  assert Pow10(3) == 1000;
  assert Pow10(4) == 10000;
  assert Pow10(5) == 100000;
  assert Pow10(6) == 1000000;
  assert Pow10(7) == 10000000;
  assert Pow10(8) == 100000000;
  assert Pow10(9) == 1000000000;
}

lemma LemmaToFixedInvalid(s: seq<char>, i: nat)
  requires |s| > 0 && !IsJsSpace(s[0]) && !IsJsSpace(s[|s| - 1])
  requires s[0] != '-' && s[0] != '+'
  requires i < |s| && !IsDigit(s[i]) && s[i] != '.'
  ensures ToFixed(SStr(s)) == 0
{
  reveal JsTrim, ToFixed;
  assert TrimLeft(s) == s;
  assert TrimRight(s) == s;
  assert JsTrim(s) == s;
  LemmaHasBadChar(s, i);
}

lemma WitnessCheapestToDeliver()
  ensures
    var a1 := InvItem("A1", 600000 * SCALE, 5 * SCALE, true, 0, 600000 * SCALE);
    var a2 := InvItem("A2", 600000 * SCALE, 2 * SCALE, false, 0, 600000 * SCALE);
    var ordered := SortItemsPrefix("cheapest_to_deliver", [a1, a2]);
    var solved := GreedyAlloc(ordered, 1000000 * SCALE);
    ordered == [a2, a1] &&
    solved.alloc == [AllocFixed("A2", 600000 * SCALE, 600000 * SCALE), AllocFixed("A1", 400000 * SCALE, 400000 * SCALE)] &&
    solved.remaining == 0 &&
    AllocCost(solved.alloc, [a1, a2]) == 3200000 * SCALE
{
  reveal SortItemsPrefix, GreedyAlloc, AllocCost;
  var a1 := InvItem("A1", 600000 * SCALE, 5 * SCALE, true, 0, 600000 * SCALE);
  var a2 := InvItem("A2", 600000 * SCALE, 2 * SCALE, false, 0, 600000 * SCALE);
  var items := [a1, a2];
  assert items[..1] == [a1];
  assert items[..1][..0] == [];
  assert SortItemsPrefix("cheapest_to_deliver", []) == [];
  assert InsertItem("cheapest_to_deliver", a1, []) == [a1];
  assert SortItemsPrefix("cheapest_to_deliver", [a1]) == [a1];
  assert ItemLt("cheapest_to_deliver", a2, a1);
  assert InsertItem("cheapest_to_deliver", a2, [a1]) == [a2, a1];
  assert SortItemsPrefix("cheapest_to_deliver", items) == [a2, a1];
  var ordered := [a2, a1];
  assert ordered[..1] == [a2];
  assert ordered[..1][..0] == [];
  assert GreedyAlloc([], 1000000 * SCALE) == GreedyState([], 1000000 * SCALE);
  LemmaMulDivScale(600000 * SCALE);
  LemmaMulDivScale(400000 * SCALE);
  var r2 := AllocFixed("A2", 600000 * SCALE, 600000 * SCALE);
  var r1 := AllocFixed("A1", 400000 * SCALE, 400000 * SCALE);
  assert GreedyAlloc([a2], 1000000 * SCALE) == GreedyState([r2], 400000 * SCALE);
  assert GreedyAlloc(ordered, 1000000 * SCALE) == GreedyState([r2, r1], 0);
  var alloc := [r2, r1];
  assert alloc[..1] == [r2];
  assert [r2][..0] == [];
  assert AllocCost([], items) == 0;
  assert items[1..] == [a2];
  assert FindInvIdx([a2], "A2") == 0;
  assert FindInvIdx(items, "A2") == 1;
  assert FindInvIdx(items, "A1") == 0;
  assert (600000 * SCALE) * (2 * SCALE) == (1200000 * SCALE) * SCALE;
  LemmaMulFixedExact(600000 * SCALE, 2 * SCALE, 1200000 * SCALE);
  assert (400000 * SCALE) * (5 * SCALE) == (2000000 * SCALE) * SCALE;
  LemmaMulFixedExact(400000 * SCALE, 5 * SCALE, 2000000 * SCALE);
  assert AllocCost([r2], items) == 1200000 * SCALE;
  assert AllocCost(alloc, items) == 3200000 * SCALE;
}

lemma WitnessMinimiseMovementsHaircut()
  ensures
    var hc1 := DivFixed(10 * SCALE, 100 * SCALE);
    var adj1 := MulFixed(600000 * SCALE, SCALE - hc1);
    var a1 := InvItem("A1", 600000 * SCALE, 5 * SCALE, true, hc1, adj1);
    var a2 := InvItem("A2", 400000 * SCALE, 2 * SCALE, false, 0, 400000 * SCALE);
    var ordered := SortItemsPrefix("minimise_movements", [a1, a2]);
    var solved := GreedyAlloc(ordered, 450000 * SCALE);
    hc1 == 10000000 &&
    adj1 == 540000 * SCALE &&
    ordered == [a1, a2] &&
    solved.alloc == [AllocFixed("A1", 500000 * SCALE, 450000 * SCALE)] &&
    solved.remaining == 0 &&
    AllocCost(solved.alloc, [a1, a2]) == 2500000 * SCALE
{
  reveal SortItemsPrefix, GreedyAlloc, AllocCost;
  var hc1 := DivFixed(10 * SCALE, 100 * SCALE);
  assert (10 * SCALE) * SCALE == 10000000 * (100 * SCALE);
  LemmaDivFixedExact(10 * SCALE, 100 * SCALE, 10000000);
  assert hc1 == 10000000;
  var adj1 := MulFixed(600000 * SCALE, SCALE - hc1);
  assert (600000 * SCALE) * 90000000 == (540000 * SCALE) * SCALE;
  LemmaMulFixedExact(600000 * SCALE, 90000000, 540000 * SCALE);
  assert adj1 == 540000 * SCALE;
  var a1 := InvItem("A1", 600000 * SCALE, 5 * SCALE, true, hc1, adj1);
  var a2 := InvItem("A2", 400000 * SCALE, 2 * SCALE, false, 0, 400000 * SCALE);
  var items := [a1, a2];
  assert items[..1] == [a1];
  assert items[..1][..0] == [];
  assert SortItemsPrefix("minimise_movements", []) == [];
  assert InsertItem("minimise_movements", a1, []) == [a1];
  assert SortItemsPrefix("minimise_movements", [a1]) == [a1];
  assert !ItemLt("minimise_movements", a2, a1);
  assert [a1][1..] == [];
  assert InsertItem("minimise_movements", a2, []) == [a2];
  assert InsertItem("minimise_movements", a2, [a1]) == [a1, a2];
  assert SortItemsPrefix("minimise_movements", items) == [a1, a2];
  var ordered := [a1, a2];
  assert ordered[..1] == [a1];
  assert ordered[..1][..0] == [];
  assert GreedyAlloc([], 450000 * SCALE) == GreedyState([], 450000 * SCALE);
  LemmaMulDivScale(450000 * SCALE);
  assert (450000 * SCALE) * SCALE == (500000 * SCALE) * 90000000;
  LemmaDivFixedExact(450000 * SCALE, 90000000, 500000 * SCALE);
  assert DivFixed(450000 * SCALE, 90000000) == 500000 * SCALE;
  var r1 := AllocFixed("A1", 500000 * SCALE, 450000 * SCALE);
  assert GreedyAlloc([a1], 450000 * SCALE) == GreedyState([r1], 0);
  assert GreedyAlloc(ordered, 450000 * SCALE) == GreedyState([r1], 0);
  var alloc := [r1];
  assert alloc[..0] == [];
  assert AllocCost([], items) == 0;
  assert FindInvIdx(items, "A1") == 0;
  assert (500000 * SCALE) * (5 * SCALE) == (2500000 * SCALE) * SCALE;
  LemmaMulFixedExact(500000 * SCALE, 5 * SCALE, 2500000 * SCALE);
  assert AllocCost(alloc, items) == 2500000 * SCALE;
}

lemma WitnessTrimNbspAndFaults()
  ensures JsTrim([0x00A0 as char]) == ""
  ensures ResolveObjective(VStr([0x00A0 as char])) == NoStr
  ensures ToFixed(SStr([0x00A0 as char])) == 0
  ensures ToFixed(SStr("1e3")) == 0
  ensures ToFixed(SStr("0x10")) == 0
  ensures ToFixed(SStr("Infinity")) == 0
  ensures ToFixed(SStr("-Infinity")) == 0
  ensures ToFixed(SStr("1e400")) == 0
  ensures ToFixed(SStr("1e-7")) == 0
{
  reveal JsTrim, FindDot, ToFixed;
  var nbsp := [0x00A0 as char];
  assert IsJsSpace(nbsp[0]);
  assert nbsp[1..] == "";
  assert TrimLeft("") == "";
  assert TrimLeft(nbsp) == "";
  assert TrimRight("") == "";
  assert JsTrim(nbsp) == "";
  assert FindDot("", 0) == -1;
  assert !IsValidDecBody("");

  LemmaToFixedInvalid("1e3", 1);
  LemmaToFixedInvalid("0x10", 1);
  LemmaToFixedInvalid("Infinity", 0);
  LemmaToFixedInvalid("1e400", 1);
  LemmaToFixedInvalid("1e-7", 1);

  assert TrimLeft("-Infinity") == "-Infinity";
  assert TrimRight("-Infinity") == "-Infinity";
  assert JsTrim("-Infinity") == "-Infinity";
  assert "-Infinity"[0] == '-';
  assert "-Infinity"[1..] == "Infinity";
  assert "Infinity"[0] == 'I';
  LemmaHasBadChar("Infinity", 0);
}

lemma WitnessParseFive()
  ensures ToFixed(SStr("5")) == 5 * SCALE
{
  reveal JsTrim, AllDigits, FindDot, ParseNatAcc, ToFixed;
  assert TrimLeft("5") == "5";
  assert TrimRight("5") == "5";
  assert JsTrim("5") == "5";
  assert "5"[0] == '5';
  assert "5"[1..] == "";
  assert IsDigit('5');
  assert FindDot("5", 1) == -1;
  assert FindDot("5", 0) == -1;
  assert AllDigits("");
  assert AllDigits("5");
  assert IsValidDecBody("5");
  assert PadRightZero("", SCALE_EXP) == Zeros(SCALE_EXP);
  var fivePad := "5" + Zeros(SCALE_EXP);
  assert "5" + PadRightZero("", SCALE_EXP) == fivePad;
  assert fivePad[0] == '5';
  assert fivePad[1..] == Zeros(SCALE_EXP);
  assert ParseNatAcc(fivePad, 0) == ParseNatAcc(Zeros(SCALE_EXP), 5);
  LemmaParseZeros(SCALE_EXP, 5);
  LemmaPow10Small();
  assert ParseNatAcc(fivePad, 0) == 5 * SCALE;
}

lemma WitnessFormatNegPlacesAndZeroException()
  ensures FixedToPlainString(0, -1) == "0."
  ensures |ExpectedExceptions(0, 1, 1, [], 0, [], 2)| == 1
{
  reveal NatToStrPos, FixedToPlainString, ExpectedExceptions;
  LemmaPow10Small();
  assert NatToStrPos(0) == "0";
  assert "0"[..1] == "0";
  assert "0"[1..] == "";
  assert FixedToPlainString(0, -1) == "0.";
}
