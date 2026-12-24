// Model of the sample planner: input refusals, the policy-table row for the
// stated frequency, the hash-derived start offset and the selected item indices.


datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptInt = NoInt | HasInt(x: int)
datatype OptBool = NoBool | BoolVal(b: bool)

datatype FrequencyRow = FrequencyRow(
  frequency: seq<char>,
  min_population: int,
  max_population: int,
  sample_size: int
)

datatype OptRow = NoRow | RowVal(r: FrequencyRow)

datatype RowRaw = RowRaw(
  freq_is_str: bool,
  freq: seq<char>,
  min_is_int: bool,
  min_population: int,
  max_is_int: bool,
  max_population: int,
  ss_is_int: bool,
  sample_size: int
)

datatype Out = Out(
  outcome: seq<char>,
  refusal_reasons: seq<seq<char>>,
  control_frequency: OptStr,
  population_size: OptInt,
  period_days: OptInt,
  frequency_row: OptRow,
  sample_size: OptInt,
  within_expected_range: OptBool,
  start_offset: OptInt,
  selected_indices: seq<int>,
  warnings: seq<seq<char>>
)

datatype ScanAcc = ScanAcc(invalid: bool, count: int, first: RowRaw)

const MAX_SAMPLE_SIZE: int := 100000
const C_POP_EXCEEDS: seq<seq<char>> := ["SAMPLE_SIZE_EXCEEDS_POPULATION"]
const C_LIMIT_EXCEEDS: seq<seq<char>> := ["SAMPLE_SIZE_EXCEEDS_LIMIT"]
const C_BOTH_EXCEEDS: seq<seq<char>> := ["SAMPLE_SIZE_EXCEEDS_POPULATION", "SAMPLE_SIZE_EXCEEDS_LIMIT"]


function DivI(a: int, b: int): int
{
  if b == 0 then 0 else a / b
}

function FoldAcc(s: seq<char>, i: int, acc: int): int
  requires i >= 0
  decreases |s| - i
{
  if i >= |s| then acc
  else FoldAcc(s, i+1, (acc * 31 + (s[i] as int)) % 4294967296)
}

function FoldUnits(u: seq<int>, i: int, acc: int): int
  requires i >= 0
  decreases |u| - i
{
  if i >= |u| then acc
  else FoldUnits(u, i + 1, (acc * 31 + u[i]) % 4294967296)
}

// The tool hashes UTF-16 code units.
function Surrogates(s: seq<char>): seq<int>
  decreases |s|
{
  if |s| == 0 then []
  else if s[0] as int < 65536 then [s[0] as int] + Surrogates(s[1..])
  else [55296 + (s[0] as int - 65536) / 1024, 56320 + (s[0] as int - 65536) % 1024] + Surrogates(s[1..])
}

function FoldHash(s: seq<char>): int
{
  FoldAcc(s, 0, 0)
}

method BuildSelected(start_offset: int, population_size: int, sample_size: int) returns (res: seq<int>)
  ensures |res| == (if sample_size > 0 && population_size > 0 then sample_size else 0)
  ensures forall i :: 0 <= i < |res| ==> res[i] == DivI(start_offset + i * population_size, sample_size)
{
  if sample_size > 0 && population_size > 0 {
    var a := new int[sample_size];
    var i := 0;
    while i < sample_size
      invariant 0 <= i <= sample_size
      invariant a.Length == sample_size
      invariant forall j :: 0 <= j < i ==> a[j] == DivI(start_offset + j * population_size, sample_size)
      decreases sample_size - i
    {
      a[i] := DivI(start_offset + i * population_size, sample_size);
      i := i + 1;
    }
    res := a[..];
  } else {
    res := [];
  }
}


function codeOf(c: char): int
{
  c as int
}

function isWsCode(x: int): bool
{
  x == 9 || x == 10 || x == 11 || x == 12 || x == 13 || x == 32 || x == 160 ||
  x == 5760 || (x >= 8192 && x <= 8202) || x == 8232 || x == 8233 || x == 8239 ||
  x == 8287 || x == 12288 || x == 65279
}

function isWs(c: char): bool
{
  isWsCode(codeOf(c))
}

function trimWs(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if isWs(s[0]) then trimWs(s[1..])
  else if isWs(s[|s| - 1]) then trimWs(s[..|s| - 1])
  else s
}


lemma TrimWsLiteralUnchanged()
  ensures trimWs("annual") == "annual"
{
  assert trimWs("annual") == "annual";
}

lemma TrimWsLiteralSpaces()
  ensures trimWs("  a ") == "a"
{
  assert trimWs("  a ") == "a";
}

lemma TrimWsLength(s: seq<char>)
  ensures |trimWs(s)| <= |s|
  decreases |s|
{
  if |s| == 0 {
  } else if isWs(s[0]) {
    TrimWsLength(s[1..]);
  } else if isWs(s[|s| - 1]) {
    TrimWsLength(s[..|s| - 1]);
  } else {
  }
}

lemma TrimWsIdempotent(s: seq<char>)
  ensures trimWs(trimWs(s)) == trimWs(s) && |trimWs(s)| <= |s|
  decreases |s|
{
  if |s| == 0 {
  } else if isWs(s[0]) {
    TrimWsIdempotent(s[1..]);
  } else if isWs(s[|s| - 1]) {
    TrimWsIdempotent(s[..|s| - 1]);
  } else {
  }
}

function NormFreq(freq_is_str: bool, freq: seq<char>): seq<char>
{
  if freq_is_str then trimWs(freq) else ""
}

function NormHash(hash_is_str: bool, hash: seq<char>): seq<char>
{
  if hash_is_str then trimWs(hash) else ""
}

function PopValid(pop_is_int: bool, population_size: int): bool
{
  pop_is_int && population_size >= 1
}

function PeriodValid(period_is_int: bool, period_days: int): bool
{
  period_is_int && period_days >= 1
}

function RowValid(r: RowRaw): bool
{
  r.freq_is_str && trimWs(r.freq) != "" &&
  r.min_is_int && r.max_is_int && r.ss_is_int &&
  r.min_population >= 0 && r.max_population >= r.min_population &&
  r.sample_size >= 1
}

function RowFreq(r: RowRaw): seq<char>
{
  if r.freq_is_str then trimWs(r.freq) else ""
}

function RowMin(r: RowRaw): int
{
  r.min_population
}

function RowMax(r: RowRaw): int
{
  r.max_population
}

function RowSS(r: RowRaw): int
{
  r.sample_size
}

function RowToFreqRow(r: RowRaw): FrequencyRow
{
  FrequencyRow(RowFreq(r), r.min_population, r.max_population, r.sample_size)
}


function ScanFrom(
  rows: seq<RowRaw>,
  i: int,
  freq: seq<char>,
  acc: ScanAcc
): ScanAcc
  requires i >= 0
  decreases |rows| - i
{
  if i >= |rows| then acc
  else if !RowValid(rows[i]) then ScanAcc(true, acc.count, acc.first)
  else if RowFreq(rows[i]) == freq then
    if acc.count == 0 then ScanFrom(rows, i+1, freq, ScanAcc(false, 1, rows[i]))
    else ScanFrom(rows, i+1, freq, ScanAcc(false, acc.count+1, acc.first))
  else ScanFrom(rows, i+1, freq, acc)
}

function ScanOf(rows: seq<RowRaw>, freq: seq<char>): ScanAcc
{
  ScanFrom(rows, 0, freq, ScanAcc(false, 0, RowRaw(false, "", false, 0, false, 0, false, 0)))
}


function PlannedHas(rows: seq<RowRaw>, freq: seq<char>): bool
{
  !ScanOf(rows, freq).invalid && ScanOf(rows, freq).count == 1
}

function PlannedRow(rows: seq<RowRaw>, freq: seq<char>): RowRaw
{
  if PlannedHas(rows, freq) then ScanOf(rows, freq).first
  else RowRaw(false, "", false, 0, false, 0, false, 0)
}

function PlannedFreqRow(rows: seq<RowRaw>, freq: seq<char>): OptRow
{
  if PlannedHas(rows, freq) then RowVal(RowToFreqRow(PlannedRow(rows, freq))) else NoRow
}

function PlannedWithin(rows: seq<RowRaw>, freq: seq<char>, population_size: int): bool
{
  if PlannedHas(rows, freq) then
    population_size >= RowMin(PlannedRow(rows, freq)) &&
    population_size <= RowMax(PlannedRow(rows, freq))
  else false
}

function PlannedStart(
  rows: seq<RowRaw>,
  freq: seq<char>,
  population_hash: seq<char>,
  population_size: int
): int
{
  if PlannedHas(rows, freq) && population_size > 0 then
    FoldUnits(Surrogates(population_hash), 0, 0) % population_size
  else 0
}



function OptReason(cond: bool, code: seq<seq<char>>): seq<seq<char>>
{
  if cond then code else []
}

function One(code: seq<char>): seq<seq<char>>
{
  [code]
}

function EmptyCodes(): seq<seq<char>>
{
  []
}

function SampleReasons(pop_is_int: bool, population_size: int, row_ss: int): seq<seq<char>>
{
  var over_pop: bool := pop_is_int && row_ss > population_size;
  var over_limit: bool := row_ss > MAX_SAMPLE_SIZE;
  if over_pop && over_limit then C_BOTH_EXCEEDS
  else if over_pop then C_POP_EXCEEDS
  else if over_limit then C_LIMIT_EXCEEDS
  else EmptyCodes()
}

function TableReasons(
  freq_is_str: bool,
  freq: seq<char>,
  pop_is_int: bool,
  population_size: int,
  table_is_array: bool,
  rows: seq<RowRaw>
): seq<seq<char>>
{
  if !table_is_array || |rows| == 0 then
    One("POLICY_TABLE_MISSING")
  else if ScanOf(rows, NormFreq(freq_is_str, freq)).invalid then
    One("POLICY_TABLE_ROW_INVALID")
  else if NormFreq(freq_is_str, freq) != "" && ScanOf(rows, NormFreq(freq_is_str, freq)).count == 0 then
    One("FREQUENCY_ROW_MISSING")
  else if ScanOf(rows, NormFreq(freq_is_str, freq)).count > 1 then
    One("FREQUENCY_ROW_DUPLICATED")
  else if ScanOf(rows, NormFreq(freq_is_str, freq)).count == 1 then
    SampleReasons(pop_is_int, population_size, RowSS(ScanOf(rows, NormFreq(freq_is_str, freq)).first))
  else
    EmptyCodes()
}

function ReasonsOf(
  freq_is_str: bool,
  freq: seq<char>,
  hash_is_str: bool,
  hash: seq<char>,
  pop_is_int: bool,
  population_size: int,
  period_is_int: bool,
  period_days: int,
  table_is_array: bool,
  rows: seq<RowRaw>
): seq<seq<char>>
{
  OptReason(NormFreq(freq_is_str, freq) == "", ["CONTROL_FREQUENCY_MISSING"]) +
  OptReason(!PopValid(pop_is_int, population_size), ["POPULATION_SIZE_INVALID"]) +
  OptReason(!PeriodValid(period_is_int, period_days), ["PERIOD_DAYS_INVALID"]) +
  OptReason(NormHash(hash_is_str, hash) == "", ["POPULATION_HASH_MISSING"]) +
  TableReasons(freq_is_str, freq, pop_is_int, population_size, table_is_array, rows)
}


method TwinCompute(
  freq_is_str: bool,
  freq: seq<char>,
  hash_is_str: bool,
  hash: seq<char>,
  pop_is_int: bool,
  population_size: int,
  period_is_int: bool,
  period_days: int,
  table_is_array: bool,
  rows: seq<RowRaw>
) returns (o: Out)
  ensures o.outcome == (if ReasonsOf(freq_is_str, freq, hash_is_str, hash, pop_is_int, population_size, period_is_int, period_days, table_is_array, rows) == [] then "planned" else "refused")
  ensures o.refusal_reasons == ReasonsOf(freq_is_str, freq, hash_is_str, hash, pop_is_int, population_size, period_is_int, period_days, table_is_array, rows)
  ensures o.control_frequency == (if NormFreq(freq_is_str, freq) == "" then NoStr else Str(NormFreq(freq_is_str, freq)))
  ensures o.population_size == (if pop_is_int then HasInt(population_size) else NoInt)
  ensures o.period_days == (if period_is_int then HasInt(period_days) else NoInt)
  ensures o.frequency_row == (if ReasonsOf(freq_is_str, freq, hash_is_str, hash, pop_is_int, population_size, period_is_int, period_days, table_is_array, rows) == [] then PlannedFreqRow(rows, NormFreq(freq_is_str, freq)) else NoRow)
  ensures o.sample_size == (if ReasonsOf(freq_is_str, freq, hash_is_str, hash, pop_is_int, population_size, period_is_int, period_days, table_is_array, rows) == [] then HasInt(RowSS(PlannedRow(rows, NormFreq(freq_is_str, freq)))) else NoInt)
  ensures o.within_expected_range == (if ReasonsOf(freq_is_str, freq, hash_is_str, hash, pop_is_int, population_size, period_is_int, period_days, table_is_array, rows) == [] then BoolVal(PlannedWithin(rows, NormFreq(freq_is_str, freq), population_size)) else NoBool)
  ensures o.start_offset == (if ReasonsOf(freq_is_str, freq, hash_is_str, hash, pop_is_int, population_size, period_is_int, period_days, table_is_array, rows) == [] then HasInt(PlannedStart(rows, NormFreq(freq_is_str, freq), NormHash(hash_is_str, hash), population_size)) else NoInt)
  ensures (o.outcome == "refused") ==> o.selected_indices == []
  ensures (o.outcome == "planned") ==> (|o.selected_indices| == (if RowSS(PlannedRow(rows, NormFreq(freq_is_str, freq))) > 0 && population_size > 0 then RowSS(PlannedRow(rows, NormFreq(freq_is_str, freq))) else 0) && forall i :: 0 <= i < |o.selected_indices| ==> o.selected_indices[i] == DivI(PlannedStart(rows, NormFreq(freq_is_str, freq), NormHash(hash_is_str, hash), population_size) + i * population_size, RowSS(PlannedRow(rows, NormFreq(freq_is_str, freq)))))
  ensures o.warnings == (if ReasonsOf(freq_is_str, freq, hash_is_str, hash, pop_is_int, population_size, period_is_int, period_days, table_is_array, rows) == [] then (if PlannedWithin(rows, NormFreq(freq_is_str, freq), population_size) then [] else ["POPULATION_OUTSIDE_EXPECTED_RANGE"]) else ["INPUT_REFUSED"])
  ensures (o.outcome == "refused") ==> (o.frequency_row == NoRow && o.sample_size == NoInt && o.within_expected_range == NoBool && o.start_offset == NoInt)

{
  var frequency := NormFreq(freq_is_str, freq);
  var population_hash := NormHash(hash_is_str, hash);
  var reasons := ReasonsOf(freq_is_str, freq, hash_is_str, hash, pop_is_int, population_size, period_is_int, period_days, table_is_array, rows);
  if reasons == [] {
    var fr := PlannedFreqRow(rows, frequency);
    var ss := RowSS(PlannedRow(rows, frequency));
    var within := PlannedWithin(rows, frequency, population_size);
    var start := PlannedStart(rows, frequency, population_hash, population_size);
    var selected := BuildSelected(start, population_size, ss);
    var warns := if within then [] else ["POPULATION_OUTSIDE_EXPECTED_RANGE"];
    o := Out(
      "planned", [],
      Str(frequency),
      HasInt(population_size),
      HasInt(period_days),
      fr,
      HasInt(ss),
      BoolVal(within),
      HasInt(start),
      selected,
      warns
    );
  } else {
    o := Out(
      "refused", reasons,
      if frequency == "" then NoStr else Str(frequency),
      if pop_is_int then HasInt(population_size) else NoInt,
      if period_is_int then HasInt(period_days) else NoInt,
      NoRow,
      NoInt,
      NoBool,
      NoInt,
      [],
      ["INPUT_REFUSED"]
    );
  }
}

method TwinComputeFull(
  freq_is_str: bool,
  freq: seq<char>,
  hash_is_str: bool,
  hash: seq<char>,
  pop_is_int: bool,
  population_size: int,
  period_is_int: bool,
  period_days: int,
  table_is_array: bool,
  rows: seq<RowRaw>
) returns (o: Out)
{
  o := TwinCompute(freq_is_str, freq, hash_is_str, hash, pop_is_int, population_size, period_is_int, period_days, table_is_array, rows);
}

method AssertSpec(
  freq_is_str: bool,
  freq: seq<char>,
  hash_is_str: bool,
  hash: seq<char>,
  pop_is_int: bool,
  population_size: int,
  period_is_int: bool,
  period_days: int,
  table_is_array: bool,
  rows: seq<RowRaw>
)
{
  var o := TwinCompute(freq_is_str, freq, hash_is_str, hash, pop_is_int, population_size, period_is_int, period_days, table_is_array, rows);
  assert o.outcome == (if ReasonsOf(freq_is_str, freq, hash_is_str, hash, pop_is_int, population_size, period_is_int, period_days, table_is_array, rows) == [] then "planned" else "refused");
  assert o.refusal_reasons == ReasonsOf(freq_is_str, freq, hash_is_str, hash, pop_is_int, population_size, period_is_int, period_days, table_is_array, rows);
  assert o.control_frequency == (if NormFreq(freq_is_str, freq) == "" then NoStr else Str(NormFreq(freq_is_str, freq)));
  assert o.population_size == (if pop_is_int then HasInt(population_size) else NoInt);
  assert o.period_days == (if period_is_int then HasInt(period_days) else NoInt);
  assert o.frequency_row == (if ReasonsOf(freq_is_str, freq, hash_is_str, hash, pop_is_int, population_size, period_is_int, period_days, table_is_array, rows) == [] then PlannedFreqRow(rows, NormFreq(freq_is_str, freq)) else NoRow);
  assert o.sample_size == (if ReasonsOf(freq_is_str, freq, hash_is_str, hash, pop_is_int, population_size, period_is_int, period_days, table_is_array, rows) == [] then HasInt(RowSS(PlannedRow(rows, NormFreq(freq_is_str, freq)))) else NoInt);
  assert o.within_expected_range == (if ReasonsOf(freq_is_str, freq, hash_is_str, hash, pop_is_int, population_size, period_is_int, period_days, table_is_array, rows) == [] then BoolVal(PlannedWithin(rows, NormFreq(freq_is_str, freq), population_size)) else NoBool);
  assert o.start_offset == (if ReasonsOf(freq_is_str, freq, hash_is_str, hash, pop_is_int, population_size, period_is_int, period_days, table_is_array, rows) == [] then HasInt(PlannedStart(rows, NormFreq(freq_is_str, freq), NormHash(hash_is_str, hash), population_size)) else NoInt);
  assert (o.outcome == "refused") ==> o.selected_indices == [];
  assert (o.outcome == "planned") ==> (|o.selected_indices| == (if RowSS(PlannedRow(rows, NormFreq(freq_is_str, freq))) > 0 && population_size > 0 then RowSS(PlannedRow(rows, NormFreq(freq_is_str, freq))) else 0) && forall i :: 0 <= i < |o.selected_indices| ==> o.selected_indices[i] == DivI(PlannedStart(rows, NormFreq(freq_is_str, freq), NormHash(hash_is_str, hash), population_size) + i * population_size, RowSS(PlannedRow(rows, NormFreq(freq_is_str, freq)))));
  assert o.warnings == (if ReasonsOf(freq_is_str, freq, hash_is_str, hash, pop_is_int, population_size, period_is_int, period_days, table_is_array, rows) == [] then (if PlannedWithin(rows, NormFreq(freq_is_str, freq), population_size) then [] else ["POPULATION_OUTSIDE_EXPECTED_RANGE"]) else ["INPUT_REFUSED"]);
  assert (o.outcome == "refused") ==> (o.frequency_row == NoRow && o.sample_size == NoInt && o.within_expected_range == NoBool && o.start_offset == NoInt);
}

method Witness()
{
  var table1: seq<RowRaw> := [
    RowRaw(true, "annual", true, 1, true, 1, true, 1)
  ];
  var table2: seq<RowRaw> := [
    RowRaw(true, "quarterly", true, 4, true, 4, true, 2)
  ];
  var v1 := TwinCompute(true, "annual", true, "abc", true, 1, true, 365, true, table1);
  var v2 := TwinCompute(true, "quarterly", true, "abc", true, 4, true, 365, true, table2);
  assert v1.outcome == "planned";
  assert v1.start_offset == HasInt(0);
  assert v1.selected_indices == [0];
  assert v2.outcome == "planned";
  assert v2.start_offset == HasInt(2);
  assert v2.selected_indices == [1, 3];
}
