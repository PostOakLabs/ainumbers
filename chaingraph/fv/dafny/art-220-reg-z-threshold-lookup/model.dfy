// Model of the Reg Z threshold lookup: the requested table and rounded year select
// one version-pinned row; an unknown table or year yields an error payload.
//
// The raw parameter object is tagged by value kind and the numeric conversion of
// the year is passed as an exact value. A table name with its own conversion
// members is outside the modelled domain.

datatype J = JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<Entry>)
datatype Entry = Entry(key: seq<char>, val: J)

function Find(es: seq<Entry>, k: seq<char>): J
  decreases |es|
{
  if |es| == 0 then JNull else if es[0].key == k then es[0].val else Find(es[1..], k)
}

function Get(v: J, k: seq<char>): J
{
  if v.JObj? then Find(v.entries, k) else JNull
}

predicate Has(v: J, k: seq<char>)
{
  v.JObj? && exists i :: 0 <= i < |v.entries| && v.entries[i].key == k
}

predicate Truthy(v: J)
{
  match v
  case JNull => false
  case JBool(b) => b
  case JNum(t) => t != "0" && t != "NaN"
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

predicate Converts(v: J)
  decreases v
{
  match v
  case JArr(xs) => forall i :: 0 <= i < |xs| ==> Converts(xs[i])
  case JObj(_) => !Has(v, "toString") && !Has(v, "valueOf")
  case _ => true
}

function Elem(v: J): seq<char>
  decreases v
{
  match v
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => t
  case JStr(s) => s
  case JArr(xs) => Join(xs)
  case JObj(_) => "[object Object]"
}

function Join(xs: seq<J>): seq<char>
  decreases xs
{
  if |xs| == 0 then ""
  else if |xs| == 1 then Elem(xs[0])
  else Elem(xs[0]) + "," + Join(xs[1..])
}

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then (c as int + 32) as char else c
}

function Lower(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => LowerChar(s[i]))
}

datatype Num = NotFinite | Finite(x: real)

const CARD_PENALTY_NOTE_PRE2024: seq<char> := "General penalty-fee safe harbor under 12 CFR 1026.52(b)(1)(ii)(A)/(B), covering late fees and other violations alike. As retrieved 2026-09-03 from the eCFR versioner API, the paragraph read $29 first / $40 subsequent for 2021 (last adjusted 84 FR 37567) and $30 / $41 from 2022-01-01 (86 FR 60360)."

const CARD_PENALTY_NOTE_2024ON: seq<char> := "General penalty-fee safe harbor under 12 CFR 1026.52(b)(1)(ii)(A)/(B): $32 for a first violation, $43 for each subsequent violation of the same type within the same or next six billing cycles. It covers late fees and other violations alike. The CFPB $8 late-fee cap (89 FR 19128) is VOID and never took operative effect: preliminarily enjoined 2024-05-10, four days before its 2024-05-14 effective date, and vacated 2025-04-15 under 5 U.S.C. 706(2) in Chamber of Commerce v. CFPB, No. 4:24-cv-00213-P (N.D. Tex.), docket https://www.courtlistener.com/docket/68319595/ . No agency removal document has been published, so the void $8 text is still printed in the eCFR (currency 2026-09-03); printed is not in force. FR 2025-22773, 90 FR 57890 did not readjust these amounts for the 2026 cycle."

function RoundYear(x: real): int
{
  (x + 0.5).Floor
}

predicate ValidTable(t: seq<char>)
{
  t == "qm_points_fees" || t == "hoepa" || t == "hpml" || t == "card_penalty"
}

predicate ValidYear(y: int)
{
  2021 <= y <= 2026
}

predicate IsQM(t: seq<char>) { t == "qm_points_fees" }
predicate IsHOEPA(t: seq<char>) { t == "hoepa" }
predicate IsHPML(t: seq<char>) { t == "hpml" }
predicate IsCard(t: seq<char>) { t == "card_penalty" }

datatype Row = Row(
  fr_citation: seq<char>,
  effective: seq<char>,
  tier_1_min: real,
  tier_1_pct: real,
  tier_2_fixed: real,
  tier_3_min: real,
  tier_3_pct: real,
  tier_4_fixed: real,
  tier_5_pct: real,
  rate_spread_first_lien_pp: real,
  rate_spread_sub_lien_pp: real,
  points_fees_pct: real,
  points_fees_floor: real,
  first_lien_pp: real,
  first_lien_jumbo_pp: real,
  sub_lien_pp: real,
  hpml_special_appraisal_exemption_threshold: real,
  late_fee_first: real,
  late_fee_subsequent: real,
  returned_payment: real,
  over_limit: real,
  card_note: seq<char>
)

function EmptyRow(): Row
{
  Row("", "", 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
      0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, "")
}

function QMRow(y: int): Row
{
  if y == 2021 then
    EmptyRow()
      .(fr_citation := "FR 2020-15900, 85 FR 50944")
      .(effective := "2021-01-01")
      .(tier_1_min := 110260.0).(tier_1_pct := 3.0)
      .(tier_2_fixed := 3308.0)
      .(tier_3_min := 22052.0).(tier_3_pct := 5.0)
      .(tier_4_fixed := 1103.0).(tier_5_pct := 8.0)
  else if y == 2022 then
    EmptyRow()
      .(fr_citation := "FR 2021-23478, 86 FR 60357")
      .(effective := "2022-01-01")
      .(tier_1_min := 114847.0).(tier_1_pct := 3.0)
      .(tier_2_fixed := 3445.0)
      .(tier_3_min := 22969.0).(tier_3_pct := 5.0)
      .(tier_4_fixed := 1148.0).(tier_5_pct := 8.0)
  else if y == 2023 then
    EmptyRow()
      .(fr_citation := "FR 2022-28023, 87 FR 78831")
      .(effective := "2023-01-01")
      .(tier_1_min := 124331.0).(tier_1_pct := 3.0)
      .(tier_2_fixed := 3730.0)
      .(tier_3_min := 24866.0).(tier_3_pct := 5.0)
      .(tier_4_fixed := 1243.0).(tier_5_pct := 8.0)
  else if y == 2024 then
    EmptyRow()
      .(fr_citation := "FR 2023-20476, 88 FR 65113")
      .(effective := "2024-01-01")
      .(tier_1_min := 130461.0).(tier_1_pct := 3.0)
      .(tier_2_fixed := 3914.0)
      .(tier_3_min := 26092.0).(tier_3_pct := 5.0)
      .(tier_4_fixed := 1305.0).(tier_5_pct := 8.0)
  else if y == 2025 then
    EmptyRow()
      .(fr_citation := "FR 2024-27553, 89 FR 95080")
      .(effective := "2025-01-01")
      .(tier_1_min := 134841.0).(tier_1_pct := 3.0)
      .(tier_2_fixed := 4045.0)
      .(tier_3_min := 26968.0).(tier_3_pct := 5.0)
      .(tier_4_fixed := 1348.0).(tier_5_pct := 8.0)
  else if y == 2026 then
    EmptyRow()
      .(fr_citation := "FR 2025-22773, 90 FR 57890")
      .(effective := "2026-01-01")
      .(tier_1_min := 137958.0).(tier_1_pct := 3.0)
      .(tier_2_fixed := 4139.0)
      .(tier_3_min := 27592.0).(tier_3_pct := 5.0)
      .(tier_4_fixed := 1380.0).(tier_5_pct := 8.0)
  else
    EmptyRow()
}

function HOEPARow(y: int): Row
{
  if y == 2021 then
    EmptyRow()
      .(fr_citation := "FR 2020-15900, 85 FR 50944")
      .(effective := "2021-01-01")
      .(rate_spread_first_lien_pp := 6.5)
      .(rate_spread_sub_lien_pp := 8.5)
      .(points_fees_pct := 5.0).(points_fees_floor := 1103.0)
  else if y == 2022 then
    EmptyRow()
      .(fr_citation := "FR 2021-23478, 86 FR 60357")
      .(effective := "2022-01-01")
      .(rate_spread_first_lien_pp := 6.5)
      .(rate_spread_sub_lien_pp := 8.5)
      .(points_fees_pct := 5.0).(points_fees_floor := 1148.0)
  else if y == 2023 then
    EmptyRow()
      .(fr_citation := "FR 2022-28023, 87 FR 78831")
      .(effective := "2023-01-01")
      .(rate_spread_first_lien_pp := 6.5)
      .(rate_spread_sub_lien_pp := 8.5)
      .(points_fees_pct := 5.0).(points_fees_floor := 1243.0)
  else if y == 2024 then
    EmptyRow()
      .(fr_citation := "FR 2023-20476, 88 FR 65113")
      .(effective := "2024-01-01")
      .(rate_spread_first_lien_pp := 6.5)
      .(rate_spread_sub_lien_pp := 8.5)
      .(points_fees_pct := 5.0).(points_fees_floor := 1305.0)
  else if y == 2025 then
    EmptyRow()
      .(fr_citation := "FR 2024-27553, 89 FR 95080")
      .(effective := "2025-01-01")
      .(rate_spread_first_lien_pp := 6.5)
      .(rate_spread_sub_lien_pp := 8.5)
      .(points_fees_pct := 5.0).(points_fees_floor := 1348.0)
  else if y == 2026 then
    EmptyRow()
      .(fr_citation := "FR 2025-22773, 90 FR 57890")
      .(effective := "2026-01-01")
      .(rate_spread_first_lien_pp := 6.5)
      .(rate_spread_sub_lien_pp := 8.5)
      .(points_fees_pct := 5.0).(points_fees_floor := 1380.0)
  else
    EmptyRow()
}

function HPMLRow(y: int): Row
{
  if y == 2021 then
    EmptyRow()
      .(fr_citation := "Reg Z §1026.35(a)(1) rate triggers unchanged since 2014; §1026.35(c)(2)(ii) special-appraisal exemption FR 2020-25872, 85 FR 79385 (eff. 2021-01-01)")
      .(effective := "2014-01-10")
      .(first_lien_pp := 1.5).(first_lien_jumbo_pp := 2.5)
      .(sub_lien_pp := 3.5)
      .(hpml_special_appraisal_exemption_threshold := 27200.0)
  else if y == 2022 then
    EmptyRow()
      .(fr_citation := "Reg Z §1026.35(a)(1) rate triggers unchanged since 2014; §1026.35(c)(2)(ii) special-appraisal exemption FR 2021-25908, 86 FR 67843 (eff. 2022-01-01)")
      .(effective := "2014-01-10")
      .(first_lien_pp := 1.5).(first_lien_jumbo_pp := 2.5)
      .(sub_lien_pp := 3.5)
      .(hpml_special_appraisal_exemption_threshold := 28500.0)
  else if y == 2023 then
    EmptyRow()
      .(fr_citation := "Reg Z §1026.35(a)(1) rate triggers unchanged since 2014; §1026.35(c)(2)(ii) special-appraisal exemption FR 2022-22820, 87 FR 63663 (eff. 2023-01-01)")
      .(effective := "2014-01-10")
      .(first_lien_pp := 1.5).(first_lien_jumbo_pp := 2.5)
      .(sub_lien_pp := 3.5)
      .(hpml_special_appraisal_exemption_threshold := 31000.0)
  else if y == 2024 then
    EmptyRow()
      .(fr_citation := "Reg Z §1026.35(a)(1) rate triggers unchanged since 2014; §1026.35(c)(2)(ii) special-appraisal exemption FR 2023-25047, 88 FR 83311 (eff. 2024-01-01)")
      .(effective := "2014-01-10")
      .(first_lien_pp := 1.5).(first_lien_jumbo_pp := 2.5)
      .(sub_lien_pp := 3.5)
      .(hpml_special_appraisal_exemption_threshold := 32400.0)
  else if y == 2025 then
    EmptyRow()
      .(fr_citation := "Reg Z §1026.35(a)(1) rate triggers unchanged since 2014; §1026.35(c)(2)(ii) special-appraisal exemption FR 2024-23277, 89 FR 82931 (eff. 2025-01-01)")
      .(effective := "2014-01-10")
      .(first_lien_pp := 1.5).(first_lien_jumbo_pp := 2.5)
      .(sub_lien_pp := 3.5)
      .(hpml_special_appraisal_exemption_threshold := 33500.0)
  else if y == 2026 then
    EmptyRow()
      .(fr_citation := "Reg Z §1026.35(a)(1) rate triggers unchanged since 2014; §1026.35(c)(2)(ii) special-appraisal exemption FR 2025-22875, 90 FR 58141 (eff. 2026-01-01)")
      .(effective := "2014-01-10")
      .(first_lien_pp := 1.5).(first_lien_jumbo_pp := 2.5)
      .(sub_lien_pp := 3.5)
      .(hpml_special_appraisal_exemption_threshold := 34200.0)
  else
    EmptyRow()
}

function CardRow(y: int): Row
{
  if y == 2021 then
    EmptyRow()
      .(card_note := CARD_PENALTY_NOTE_PRE2024)
      .(fr_citation := "Reg Z §1026.52(b)(1)(ii)(A)/(B); 84 FR 37567")
      .(effective := "2019-08-01")
      .(late_fee_first := 29.0).(late_fee_subsequent := 40.0)
      .(returned_payment := 29.0).(over_limit := 29.0)
  else if y == 2022 then
    EmptyRow()
      .(card_note := CARD_PENALTY_NOTE_PRE2024)
      .(fr_citation := "Reg Z §1026.52(b)(1)(ii)(A)/(B); 86 FR 60360")
      .(effective := "2022-01-01")
      .(late_fee_first := 30.0).(late_fee_subsequent := 41.0)
      .(returned_payment := 30.0).(over_limit := 30.0)
  else if y == 2023 then
    EmptyRow()
      .(card_note := CARD_PENALTY_NOTE_PRE2024)
      .(fr_citation := "Reg Z §1026.52(b)(1)(ii)(A)/(B); 86 FR 60360")
      .(effective := "2022-01-01")
      .(late_fee_first := 30.0).(late_fee_subsequent := 41.0)
      .(returned_payment := 30.0).(over_limit := 30.0)
  else if y == 2024 then
    EmptyRow()
      .(card_note := CARD_PENALTY_NOTE_2024ON)
      .(fr_citation := "Reg Z §1026.52(b)(1)(ii)(A)/(B) as printed at eCFR currency 2026-09-03; the $8 branch of 89 FR 19128 is void ab initio (N.D. Tex. 4:24-cv-00213-P, 2025-04-15)")
      .(effective := "2024-01-01")
      .(late_fee_first := 32.0).(late_fee_subsequent := 43.0)
      .(returned_payment := 32.0).(over_limit := 32.0)
  else if y == 2025 then
    EmptyRow()
      .(card_note := CARD_PENALTY_NOTE_2024ON)
      .(fr_citation := "Reg Z §1026.52(b)(1)(ii)(A)/(B) as printed at eCFR currency 2026-09-03; the $8 branch of 89 FR 19128 is void ab initio (N.D. Tex. 4:24-cv-00213-P, 2025-04-15)")
      .(effective := "2025-01-01")
      .(late_fee_first := 32.0).(late_fee_subsequent := 43.0)
      .(returned_payment := 32.0).(over_limit := 32.0)
  else if y == 2026 then
    EmptyRow()
      .(card_note := CARD_PENALTY_NOTE_2024ON)
      .(fr_citation := "Reg Z §1026.52(b)(1)(ii)(A)/(B) as printed at eCFR currency 2026-09-03, not readjusted by FR 2025-22773, 90 FR 57890; the $8 branch of 89 FR 19128 is void ab initio (N.D. Tex. 4:24-cv-00213-P, 2025-04-15)")
      .(effective := "2026-01-01")
      .(late_fee_first := 32.0).(late_fee_subsequent := 43.0)
      .(returned_payment := 32.0).(over_limit := 32.0)
  else
    EmptyRow()
}

function RowFor(t: seq<char>, y: int): Row
{
  if !ValidTable(t) || !ValidYear(y) then EmptyRow()
  else if t == "qm_points_fees" then QMRow(y)
  else if t == "hoepa" then HOEPARow(y)
  else if t == "hpml" then HPMLRow(y)
  else CardRow(y)
}

function ErrorFor(t: seq<char>, y: int): seq<char>
{
  if !ValidTable(t) then "unknown_table"
  else if !ValidYear(y) then "year_not_in_table"
  else ""
}

lemma RowForEmptyForUnknown(t: seq<char>, y: int)
  requires !ValidTable(t)
  ensures RowFor(t, y) == EmptyRow()
{
}

lemma ErrorForCases(t: seq<char>, y: int)
  ensures ErrorFor(t, y) == "unknown_table" || ErrorFor(t, y) == "year_not_in_table" || ErrorFor(t, y) == ""
{
}

function Year(n: Num): int { RoundYear(if n.Finite? then n.x else 2026.0) }

function Table(pp: J): seq<char>
{
  var v := Get(pp, "table");
  if Truthy(v) then Elem(v) else "qm_points_fees"
}

predicate InDomain(pp: J) { Converts(Get(pp, "table")) }

datatype Field = Field(key: seq<char>, value: real)

function DataFields(t: seq<char>, r: Row): seq<Field>
{
  if IsQM(t) then [Field("tier_1_min", r.tier_1_min), Field("tier_1_pct", r.tier_1_pct), Field("tier_2_fixed", r.tier_2_fixed), Field("tier_3_min", r.tier_3_min), Field("tier_3_pct", r.tier_3_pct), Field("tier_4_fixed", r.tier_4_fixed), Field("tier_5_pct", r.tier_5_pct)]
  else if IsHOEPA(t) then [Field("rate_spread_first_lien_pp", r.rate_spread_first_lien_pp), Field("rate_spread_sub_lien_pp", r.rate_spread_sub_lien_pp), Field("points_fees_pct", r.points_fees_pct), Field("points_fees_floor", r.points_fees_floor)]
  else if IsHPML(t) then [Field("first_lien_pp", r.first_lien_pp), Field("first_lien_jumbo_pp", r.first_lien_jumbo_pp), Field("sub_lien_pp", r.sub_lien_pp), Field("hpml_special_appraisal_exemption_threshold", r.hpml_special_appraisal_exemption_threshold)]
  else [Field("late_fee_first", r.late_fee_first), Field("late_fee_subsequent", r.late_fee_subsequent), Field("returned_payment", r.returned_payment), Field("over_limit", r.over_limit)]
}

const VALID_TABLES: seq<seq<char>> := ["qm_points_fees", "hoepa", "hpml", "card_penalty"]

const YEARS: seq<int> := [2021, 2022, 2023, 2024, 2025, 2026]

function NoteFor(t: seq<char>, y: int): seq<char>
{
  if !ValidTable(t) then "Supported tables: qm_points_fees, hoepa, hpml, card_penalty"
  else if !ValidYear(y) then "Only years 2021-2026 are in this version-pinned table."
  else "This node exists because agents hallucinate current-year dollar thresholds. Values are pinned at build time; refresh yearly. Always verify at consumerfinance.gov for the latest effective rule."
}

datatype Out = Out(
  error: seq<char>,
  table: seq<char>,
  year: int,
  avail_count: int,
  valid_count: int,
  row: Row,
  valid_tables: seq<seq<char>>,
  available_years: seq<int>,
  data: seq<Field>,
  note: seq<char>,
  regulatory_basis: seq<char>
)

method TwinCompute(pp: J, yearNum: Num) returns (o: Out)
  ensures o.year == Year(yearNum)
  ensures o.table == Table(pp)
  ensures !ValidTable(Table(pp)) ==> o.error == "unknown_table"
  ensures ValidTable(Table(pp)) && !ValidYear(Year(yearNum)) ==> o.error == "year_not_in_table"
  ensures ValidTable(Table(pp)) && ValidYear(Year(yearNum)) ==> o.error == ""
  ensures ValidTable(Table(pp)) && ValidYear(Year(yearNum)) ==> o.row.fr_citation == RowFor(Table(pp), Year(yearNum)).fr_citation
  ensures ValidTable(Table(pp)) && ValidYear(Year(yearNum)) ==> o.row.effective == RowFor(Table(pp), Year(yearNum)).effective
  ensures o.valid_tables == (if ValidTable(Table(pp)) then [] else VALID_TABLES)
  ensures o.available_years == (if ValidTable(Table(pp)) then YEARS else [])
  ensures o.data == (if ValidTable(Table(pp)) && ValidYear(Year(yearNum)) then DataFields(Table(pp), RowFor(Table(pp), Year(yearNum))) else [])
  ensures o.note == NoteFor(Table(pp), Year(yearNum))
  ensures o.regulatory_basis == (if ValidTable(Table(pp)) && ValidYear(Year(yearNum)) then "Reg Z 12 CFR 1026 (version-pinned threshold table)" else "")
  ensures ValidTable(Table(pp)) && ValidYear(Year(yearNum)) ==> o.row.card_note == (if IsCard(Table(pp)) then RowFor(Table(pp), Year(yearNum)).card_note else "")
{
  var table := Table(pp);
  var y := Year(yearNum);
  var hi: int := 2026;
  var lo: int := 2021;
  var ac: int := if ValidTable(table) then hi - lo + 1 else 0;
  var vc: int := if ValidTable(table) then 0 else 4;
  var err: seq<char> := ErrorFor(table, y);
  var r: Row := RowFor(table, y);
  var found := ValidTable(table) && ValidYear(y);
  o := Out(err, table, y, ac, vc, r,
    if ValidTable(table) then [] else VALID_TABLES,
    if ValidTable(table) then YEARS else [],
    if found then DataFields(table, r) else [],
    NoteFor(table, y),
    if found then "Reg Z 12 CFR 1026 (version-pinned threshold table)" else "");
}

method TwinComputeFull(pp: J, yearNum: Num) returns (o: Out)
{
  o := TwinCompute(pp, yearNum);
}

method AssertSpec(pp: J, yearNum: Num)
{
  var o := TwinCompute(pp, yearNum);
  assert o.year == Year(yearNum);
  assert o.table == Table(pp);
  assert !ValidTable(Table(pp)) ==> o.error == "unknown_table";
  assert ValidTable(Table(pp)) && !ValidYear(Year(yearNum)) ==> o.error == "year_not_in_table";
  assert ValidTable(Table(pp)) && ValidYear(Year(yearNum)) ==> o.error == "";
  assert ValidTable(Table(pp)) && ValidYear(Year(yearNum)) ==> o.row.fr_citation == RowFor(Table(pp), Year(yearNum)).fr_citation;
  assert ValidTable(Table(pp)) && ValidYear(Year(yearNum)) ==> o.row.effective == RowFor(Table(pp), Year(yearNum)).effective;
  assert o.valid_tables == (if ValidTable(Table(pp)) then [] else VALID_TABLES);
  assert o.available_years == (if ValidTable(Table(pp)) then YEARS else []);
  assert o.data == (if ValidTable(Table(pp)) && ValidYear(Year(yearNum)) then DataFields(Table(pp), RowFor(Table(pp), Year(yearNum))) else []);
  assert o.note == NoteFor(Table(pp), Year(yearNum));
  assert o.regulatory_basis == (if ValidTable(Table(pp)) && ValidYear(Year(yearNum)) then "Reg Z 12 CFR 1026 (version-pinned threshold table)" else "");
  assert ValidTable(Table(pp)) && ValidYear(Year(yearNum)) ==> o.row.card_note == (if IsCard(Table(pp)) then RowFor(Table(pp), Year(yearNum)).card_note else "");
}
