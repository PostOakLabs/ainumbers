// AI displacement risk screener twin. The kernel scores an occupation by
// 0.40 * automation probability + 0.40 * routine-task fraction
// + 0.20 * sector exposure, clamped to [0, 1] and rounded to a 0..100
// score with a Low/Medium/High/Critical tier, an education-adjusted score,
// and up to three adjacent lower-score occupations from a 62-row SOC table
// whose unrounded similarity is at least 60, sorted by rounded similarity
// descending with table order breaking ties. All arithmetic here is exact:
// probabilities are integer ten-thousandths, sector_exp is parsed exactly
// from its decimal text into a rational, similarity is kept in five-
// hundredths (sim500 = 500 * sim), and Math.round(x) is floor(x + 1/2).
// Faults are modelled as the kernel does them: sector_exp is unbounded,
// the routine sliders may sum past 100, an unknown ed_level or soc_code is
// silently accepted, a soc_code or ed_level naming an inherited
// Object.prototype property (constructor, __proto__, toString, ...) reads
// that inherited value and produces undefined/NaN fields, nri, nrm and
// years_role are validated but unused, and adjacent-occupation scores are
// not clamped. Scalar inputs are tagged values: a missing field is distinct
// from null, and numbers carry their decimal text (so -0 is visible).

datatype Val = Missing | Null | Bool(b: bool) | Num(t: string) | Str(s: string)
             | Arr | Obj | Other(t: string)
datatype PpIn = PpIn(isObj: bool, soc_code: Val, rc: Val, rm: Val, nra: Val,
                     nri: Val, nrm: Val, sector_exp: Val, ed_level: Val,
                     years_role: Val)
datatype OptStr = OSUndef | OSNull | OSStr(s: string)
datatype OptInt = OIUndef | OINull | OIInt(z: int)
datatype NumOut = NUndef | NNaN | NNegZero | NInt(z: int) | NRat(num: int, den: int)
datatype Row = Row(soc: string, title: string, prob10000: int, rc: int,
                   rm: int, nra: int, nri: int, nrm: int, salary: int)
datatype Sel = SelRow(row: Row) | SelCustom | SelInherited
datatype AltRec = AltRec(soc: string, title: string, score: NumOut, sim: int,
                         salary_delta_vs_selected_usd: OptInt)
datatype AltCtx = AltCtx(probKnown: bool, prob10000: int, scoreKnown: bool,
                         scoreVal: int, rc: int, nra: int, sectorNum: int,
                         sectorDen: int, selSoc: OptStr, medSal: OptInt)
datatype Out = Out(error: OptStr, score: NumOut, adj_score: NumOut,
                   tier: string, prob: NumOut, routine_frac: NumOut,
                   sector_exp: string, automation_pct: NumOut,
                   routine_pct: NumOut, sector_pct: NumOut, title: OptStr,
                   soc: OptStr, median_salary_usd: OptInt,
                   alts: seq<AltRec>, compliance_flags: seq<string>)
datatype Parsed = PBad | PVal(mantissa: int, scale: int)
datatype Scan = Scan(val: int, rest: string, count: nat)
datatype RowOpt = NoRow | SomeRow(row: Row)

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
// Number.isInteger(v) with lo <= v <= hi, exactly on the decimal text.
function {:opaque} IsIntInRange(v: Val, lo: int, hi: int): bool
{
  var p := ParsedOf(v);
  if !p.PVal? then false
  else if p.mantissa == 0 then lo <= 0 && 0 <= hi
  else if p.scale >= 0 then
    p.scale <= 18 && lo <= p.mantissa * Pow10Int(p.scale as nat) &&
    p.mantissa * Pow10Int(p.scale as nat) <= hi
  else p.mantissa % Pow10Int((-p.scale) as nat) == 0 &&
       lo <= p.mantissa / Pow10Int((-p.scale) as nat) &&
       p.mantissa / Pow10Int((-p.scale) as nat) <= hi
}
// Number.isInteger(v) with v >= 0 (years_role; -0 passes, as in the kernel).
function {:opaque} IsNonNegInt(v: Val): bool
{
  var p := ParsedOf(v);
  p.PVal? && p.mantissa >= 0 &&
  (p.scale >= 0 || p.mantissa % Pow10Int((-p.scale) as nat) == 0)
}
function {:opaque} IntVal(v: Val): int
{
  var p := ParsedOf(v);
  if !p.PVal? then 0
  else if p.scale >= 0 then (if p.scale <= 18 then p.mantissa * Pow10Int(p.scale as nat) else 0)
  else p.mantissa / Pow10Int((-p.scale) as nat)
}
// typeof v == "number" && Number.isFinite(v): the driver tags a finite
// number by its decimal text and NaN/Infinity by those spellings.
function {:opaque} IsFiniteNum(v: Val): bool
{ v.Num? && ParseNum(v.t).PVal? }
// sector_exp as an exact rational (numerator, positive denominator).
function {:opaque} SectorRat(v: Val): (int, int)
{
  var p := ParsedOf(v);
  if !p.PVal? then (0, 1)
  else if p.scale >= 0 then (p.mantissa * Pow10Int(p.scale as nat), 1)
  else (p.mantissa, Pow10Int((-p.scale) as nat))
}
// Math.round(num / den) for den > 0: floor(x + 1/2), halves toward +infinity.
function {:opaque} RoundRat(num: int, den: int): int
{ if den <= 0 then 0 else (2 * num + den) / (2 * den) }
function {:opaque} AbsInt(z: int): int { if z < 0 then -z else z }
function {:opaque} MinInt(a: int, b: int): int { if a < b then a else b }
function {:opaque} MaxInt(a: int, b: int): int { if a < b then b else a }
function {:opaque} IsNegZeroVal(v: Val): bool { v == Num("-0") }
// Own properties of Object.prototype: the keys a plain-object lookup
// (SOC_BY_CODE[soc_code], ED_BONUS[ed_level]) resolves to an inherited
// truthy value instead of undefined.
function {:opaque} InheritedKey(s: string): bool
{
  s == "constructor" || s == "__defineGetter__" || s == "__defineSetter__" ||
  s == "hasOwnProperty" || s == "__lookupGetter__" || s == "__lookupSetter__" ||
  s == "isPrototypeOf" || s == "propertyIsEnumerable" || s == "toString" ||
  s == "valueOf" || s == "__proto__" || s == "toLocaleString"
}
function {:opaque} MakeCtx(probKnown: bool, prob10000: int, score: NumOut,
                           rc: int, nra: int, sectorNum: int,
                           sectorDen: int, selSoc: OptStr,
                           medSal: OptInt): AltCtx
{
  AltCtx(probKnown, prob10000, score.NInt?,
         if score.NInt? then score.z else 0, rc, nra, sectorNum, sectorDen,
         selSoc, medSal)
}

// ---- Body ----

// The 62-row SOC table transcribed from the kernel: soc, title,
// automation probability in ten-thousandths, rc, rm, nra, nri, nrm
// (candidate nri/nrm are carried but never used), median salary USD.
function {:opaque} SocTableBody(): seq<Row>
{
  [Row("11-1021", "General & Operations Manager", 1600, 28, 5, 38, 26, 3, 105770),
    Row("11-2021", "Marketing Manager", 1400, 22, 3, 40, 30, 5, 166790),
    Row("11-3021", "Computer & IS Manager", 800, 18, 2, 48, 28, 4, 175140),
    Row("11-3031", "Financial Manager", 700, 26, 2, 45, 23, 4, 166570),
    Row("11-9111", "Medical & Health Services Manager", 1000, 22, 3, 38, 32, 5, 123860),
    Row("13-1071", "Human Resources Specialist", 5500, 40, 5, 22, 30, 3, 75940),
    Row("13-1111", "Management Analyst", 2400, 28, 3, 42, 22, 5, 101860),
    Row("13-1151", "Training Specialist", 2200, 30, 4, 28, 35, 3, 69280),
    Row("13-2011", "Accountant / Auditor", 9400, 55, 5, 25, 12, 3, 83680),
    Row("13-2041", "Credit Analyst", 9800, 70, 3, 14, 8, 5, 83510),
    Row("13-2051", "Financial Analyst", 2300, 35, 3, 42, 15, 5, 102740),
    Row("13-2099", "Financial Specialist (other)", 5800, 45, 4, 28, 18, 5, 81100),
    Row("15-1211", "Computer Systems Analyst", 2000, 30, 4, 46, 16, 4, 105850),
    Row("15-1252", "Software Developer", 400, 15, 4, 60, 16, 5, 135980),
    Row("15-1242", "Database Administrator", 1400, 30, 5, 48, 12, 5, 104620),
    Row("15-1221", "Computer/IS Research Scientist", 400, 12, 2, 68, 14, 4, 140300),
    Row("15-1241", "Computer Network Architect", 700, 20, 4, 55, 16, 5, 134050),
    Row("15-2051", "Data Scientist", 400, 15, 3, 65, 12, 5, 120230),
    Row("17-1011", "Architect", 200, 18, 5, 50, 20, 7, 99280),
    Row("17-2051", "Civil Engineer", 200, 22, 8, 48, 14, 8, 100840),
    Row("17-2112", "Industrial Engineer", 100, 20, 8, 52, 12, 8, 102440),
    Row("17-2141", "Mechanical Engineer", 100, 18, 8, 52, 12, 10, 104110),
    Row("19-1029", "Biological Scientist", 200, 15, 10, 55, 12, 8, 98920),
    Row("21-1011", "Substance Abuse Counselor", 30, 12, 3, 22, 58, 5, 59350),
    Row("21-1022", "Healthcare Social Worker", 100, 15, 2, 25, 55, 3, 67880),
    Row("23-1011", "Lawyer", 400, 30, 2, 45, 20, 3, 159670),
    Row("25-2021", "Elementary School Teacher", 100, 10, 4, 28, 55, 3, 63970),
    Row("25-2031", "Secondary School Teacher", 80, 10, 4, 30, 52, 4, 72040),
    Row("25-3099", "Tutors & Instructors (other)", 3700, 25, 5, 30, 35, 5, 66140),
    Row("25-9099", "Education Worker (other)", 5500, 42, 5, 20, 28, 5, 50890),
    Row("29-1141", "Registered Nurse", 90, 18, 12, 28, 35, 7, 97550),
    Row("29-1171", "Nurse Practitioner", 30, 14, 8, 35, 38, 5, 132300),
    Row("29-1229", "Hospitalist / Physician", 40, 10, 5, 42, 40, 3, 265930),
    Row("29-1022", "Oral & Maxillofacial Surgeon", 40, 8, 10, 38, 30, 14, 352220),
    Row("29-2055", "Surgical Technologist", 5300, 20, 30, 22, 18, 10, 64650),
    Row("29-2061", "Licensed Practical Nurse", 1200, 22, 18, 25, 28, 7, 64400),
    Row("29-2099", "Health Technologist (other)", 5000, 35, 20, 22, 18, 5, 50290),
    Row("31-1121", "Home Health Aide", 3900, 15, 30, 10, 32, 13, 35800),
    Row("33-3051", "Police Officer", 900, 15, 15, 25, 35, 10, 76210),
    Row("35-1011", "Chef / Head Cook", 1100, 10, 35, 20, 22, 13, 62470),
    Row("35-2014", "Cook, Restaurant", 9200, 12, 52, 5, 10, 21, 37390),
    Row("35-3031", "Waiter / Waitress", 9400, 10, 20, 5, 38, 27, 35230),
    Row("37-2011", "Janitor / Cleaner", 6600, 5, 55, 5, 10, 25, 36840),
    Row("41-2011", "Cashier", 9700, 30, 30, 5, 25, 10, 32880),
    Row("41-2031", "Retail Salesperson", 9200, 20, 20, 10, 38, 12, 35410),
    Row("41-4012", "Sales Rep, Non-Technical", 9200, 28, 10, 18, 38, 6, 72080),
    Row("43-3021", "Billing / Posting Clerk", 9700, 72, 5, 10, 8, 5, 48500),
    Row("43-4051", "Customer Service Rep", 5500, 48, 8, 12, 28, 4, 44770),
    Row("43-9021", "Data Entry Keyer", 9900, 75, 10, 8, 4, 3, 41340),
    Row("43-9061", "Office Clerk (General)", 9600, 68, 10, 8, 10, 4, 45010),
    Row("43-6011", "Executive Secretary", 4000, 50, 5, 20, 22, 3, 76590),
    Row("47-2031", "Carpenter", 5600, 8, 40, 20, 12, 20, 60580),
    Row("47-2111", "Electrician", 1500, 8, 30, 28, 18, 16, 63190),
    Row("47-2152", "Plumber", 3800, 8, 32, 22, 18, 20, 63800),
    Row("49-9021", "HVAC Mechanic", 3500, 8, 30, 28, 15, 19, 61010),
    Row("51-4121", "Welder", 7300, 5, 50, 15, 10, 20, 53750),
    Row("51-9111", "Packaging Machine Operator", 9800, 10, 65, 8, 5, 12, 43220),
    Row("53-3032", "Truck Driver (Heavy)", 7900, 5, 55, 8, 10, 22, 58640),
    Row("53-3031", "Driver / Sales Worker", 6900, 8, 45, 8, 22, 17, 38770),
    Row("13-1041", "Compliance Officer", 5200, 45, 4, 28, 18, 5, 80730),
    Row("15-2011", "Actuary", 400, 18, 2, 65, 10, 5, 130000),
    Row("25-4022", "Librarian", 6500, 42, 12, 25, 18, 3, 68270)]
}

function {:opaque} FindRowBody(rows: seq<Row>, s: string): RowOpt
  decreases |rows|
{
  if |rows| == 0 then NoRow
  else if rows[0].soc == s then SomeRow(rows[0])
  else FindRowBody(rows[1..], s)
}

// Validation in the kernel's order; "" means valid, anything else is the
// exact message of the Error the kernel throws.
function {:opaque} ValidateBody(pp: PpIn): string
{
  if !pp.isObj then "pp must be an object"
  else if !IsIntInRange(pp.rc, 0, 100) then "rc must be an integer 0..100"
  else if !IsIntInRange(pp.rm, 0, 100) then "rm must be an integer 0..100"
  else if !IsIntInRange(pp.nra, 0, 100) then "nra must be an integer 0..100"
  else if !IsIntInRange(pp.nri, 0, 100) then "nri must be an integer 0..100"
  else if !IsIntInRange(pp.nrm, 0, 100) then "nrm must be an integer 0..100"
  else if !IsFiniteNum(pp.sector_exp) then "sector_exp must be a finite number"
  else if !pp.ed_level.Str? then "ed_level must be a string"
  else if !IsNonNegInt(pp.years_role) then "years_role must be an integer >= 0"
  else ""
}

// A string soc_code found in the table selects that row; a string naming
// an inherited Object.prototype property selects the inherited value (whose
// indexed fields are all undefined); anything else is the custom estimate.
function {:opaque} SelBody(pp: PpIn): Sel
{
  // No table soc is an inherited key (checked by gen_model.py against the
  // kernel table), so testing the inherited keys first matches the
  // kernel's plain-object lookup, where an own table key would win.
  if pp.soc_code.Str? && InheritedKey(pp.soc_code.s) then SelInherited
  else if pp.soc_code.Str? then
    var r := FindRowBody(SocTableBody(), pp.soc_code.s);
    if r.SomeRow? then SelRow(r.row) else SelCustom
  else SelCustom
}

// Automation probability in ten-thousandths. Custom:
// min(0.99, ((rc + rm) / 100) * 0.85 + 0.05), with rc + rm up to 200.
function {:opaque} Prob10000Body(sel: Sel, routineSum: int): int
{
  if sel.SelRow? then sel.row.prob10000
  else if sel.SelInherited? then 0
  else MinInt(9900, 85 * routineSum + 500)
}

function {:opaque} TitleBody(sel: Sel): OptStr
{
  if sel.SelRow? then OSStr(sel.row.title)
  else if sel.SelInherited? then OSUndef
  else OSStr("Custom Occupation")
}

function {:opaque} SocBody(sel: Sel): OptStr
{
  if sel.SelRow? then OSStr(sel.row.soc)
  else if sel.SelInherited? then OSUndef
  else OSNull
}

function {:opaque} MedSalBody(sel: Sel): OptInt
{
  if sel.SelRow? then OIInt(sel.row.salary)
  else if sel.SelInherited? then OIUndef
  else OINull
}

// score = Math.round(100 * clamp(0.40*prob + 0.40*routineFrac
// + 0.20*sector, 0, 1)). With x = 100 * composite
// = prob10000/250 + 2*routineSum/5 + 20*sectorNum/sectorDen, the clamp
// bounds are the integers 0 and 100. An inherited selection has undefined
// prob, so the composite and the score are NaN.
function {:opaque} ScoreBody(sel: Sel, prob10000: int, routineSum: int,
                          sectorNum: int, sectorDen: int): NumOut
{
  if sel.SelInherited? then NNaN
  else
    var xnum := prob10000 * sectorDen + 100 * routineSum * sectorDen +
                5000 * sectorNum;
    var xden := 250 * sectorDen;
    if xnum <= 0 then NInt(0)
    else if xnum >= 100 * xden then NInt(100)
    else NInt(RoundRat(xnum, xden))
}

// adj_score = Math.max(0, score + (ED_BONUS[ed_level] || 0)). An unknown
// ed_level silently gets 0; an inherited-property ed_level keeps the
// inherited value, score + that is a string, and Math.max gives NaN.
function {:opaque} AdjBody(ed: Val, score: NumOut): NumOut
{
  if !score.NInt? then NNaN
  else if ed.Str? && InheritedKey(ed.s) then NNaN
  else
    var bonus := if ed == Str("associate") then -3
                 else if ed == Str("bachelor") then -7
                 else if ed == Str("master") then -12
                 else if ed == Str("doctorate") then -18
                 else 0;
    NInt(MaxInt(0, score.z + bonus))
}

// Tier cutoffs on the rounded score; NaN fails every <= test, so an
// inherited selection lands in Critical.
function {:opaque} TierBody(score: NumOut): string
{
  if !score.NInt? then "Critical"
  else if score.z <= 30 then "Low"
  else if score.z <= 55 then "Medium"
  else if score.z <= 75 then "High"
  else "Critical"
}

// One adjacent-pivot candidate, in the kernel's order: skip the selected
// soc; skip when the candidate score (same weights, candidate prob and
// routine, caller's sector, NOT clamped) is >= the selected score (never
// true when the score is NaN); keep when the unrounded similarity
// 100 - 60*|prob - candProb| - 20*|rc - candRc|/100 - 20*|nra - candNra|/100
// is >= 60 (never true when prob is undefined). sim500 = 500 * sim exactly;
// the displayed sim is Math.round(sim).
function {:opaque} AltForBody(cand: Row, ctx: AltCtx): seq<AltRec>
{
  if ctx.selSoc == OSStr(cand.soc) then []
  else
    var xnum := cand.prob10000 * ctx.sectorDen +
                100 * (cand.rc + cand.rm) * ctx.sectorDen +
                5000 * ctx.sectorNum;
    var d := RoundRat(xnum, 250 * ctx.sectorDen);
    if ctx.scoreKnown && d >= ctx.scoreVal then []
    else if !ctx.probKnown then []
    else
      var sim500 := 50000 - 3 * AbsInt(ctx.prob10000 - cand.prob10000) -
                    100 * AbsInt(ctx.rc - cand.rc) -
                    100 * AbsInt(ctx.nra - cand.nra);
      if sim500 < 30000 then []
      else [AltRec(cand.soc, cand.title,
                   if d == 0 && xnum < 0 then NNegZero else NInt(d),
                   RoundRat(sim500, 500),
                   if ctx.medSal.OIInt? && cand.salary != 0
                   then OIInt(cand.salary - ctx.medSal.z) else OINull)]
}

function {:opaque} FilterAltsBody(rows: seq<Row>, ctx: AltCtx): seq<AltRec>
  decreases |rows|
{
  if |rows| == 0 then []
  else AltForBody(rows[0], ctx) + FilterAltsBody(rows[1..], ctx)
}

// Stable descending sort by rounded sim: inserting the head before the
// first element with sim <= its own keeps table order among ties, as the
// kernel's stable Array.prototype.sort does.
function {:opaque} InsertAltBody(a: AltRec, xs: seq<AltRec>): seq<AltRec>
  decreases |xs|
{
  if |xs| == 0 then [a]
  else if a.sim >= xs[0].sim then [a] + xs
  else [xs[0]] + InsertAltBody(a, xs[1..])
}

function {:opaque} SortAltsBody(xs: seq<AltRec>): seq<AltRec>
  decreases |xs|
{
  if |xs| == 0 then [] else InsertAltBody(xs[0], SortAltsBody(xs[1..]))
}

function {:opaque} Take3Body(xs: seq<AltRec>): seq<AltRec>
{
  if |xs| <= 3 then xs else [xs[0], xs[1], xs[2]]
}

function {:opaque} AltsBody(ctx: AltCtx): seq<AltRec>
{
  Take3Body(SortAltsBody(FilterAltsBody(SocTableBody(), ctx)))
}

function {:opaque} OutBody(pp: PpIn): Out
{
  var err := ValidateBody(pp);
  if err != "" then
    Out(OSStr(err), NUndef, NUndef, "", NUndef, NUndef, "", NUndef, NUndef,
        NUndef, OSUndef, OSUndef, OIUndef, [], [])
  else
    var rc := IntVal(pp.rc);
    var rm := IntVal(pp.rm);
    var routineSum := rc + rm;
    var sel := SelBody(pp);
    var prob10000 := Prob10000Body(sel, routineSum);
    var sec := SectorRat(pp.sector_exp);
    var score := ScoreBody(sel, prob10000, routineSum, sec.0, sec.1);
    var soc := SocBody(sel);
    var med := MedSalBody(sel);
    var ctx := MakeCtx(!sel.SelInherited?, prob10000, score, rc,
                       IntVal(pp.nra), sec.0, sec.1, soc, med);
    var sectorPct := RoundRat(100 * sec.0, sec.1);
    Out(OSNull, score, AdjBody(pp.ed_level, score), TierBody(score),
        if sel.SelInherited? then NUndef else NRat(prob10000, 10000),
        if IsNegZeroVal(pp.rc) && IsNegZeroVal(pp.rm) then NNegZero
        else NRat(routineSum, 100),
        if pp.sector_exp.Num? then pp.sector_exp.t else "",
        if sel.SelInherited? then NNaN else NInt(RoundRat(prob10000, 100)),
        if IsNegZeroVal(pp.rc) && IsNegZeroVal(pp.rm) then NNegZero
        else NInt(routineSum),
        if sectorPct == 0 && (sec.0 < 0 || IsNegZeroVal(pp.sector_exp))
        then NNegZero else NInt(sectorPct),
        TitleBody(sel), soc, med, AltsBody(ctx), [])
}

// ---- Spec ----

// The 62-row SOC table transcribed from the kernel: soc, title,
// automation probability in ten-thousandths, rc, rm, nra, nri, nrm
// (candidate nri/nrm are carried but never used), median salary USD.
function {:opaque} SocTableSpec(): seq<Row>
{
  [Row("11-1021", "General & Operations Manager", 1600, 28, 5, 38, 26, 3, 105770),
    Row("11-2021", "Marketing Manager", 1400, 22, 3, 40, 30, 5, 166790),
    Row("11-3021", "Computer & IS Manager", 800, 18, 2, 48, 28, 4, 175140),
    Row("11-3031", "Financial Manager", 700, 26, 2, 45, 23, 4, 166570),
    Row("11-9111", "Medical & Health Services Manager", 1000, 22, 3, 38, 32, 5, 123860),
    Row("13-1071", "Human Resources Specialist", 5500, 40, 5, 22, 30, 3, 75940),
    Row("13-1111", "Management Analyst", 2400, 28, 3, 42, 22, 5, 101860),
    Row("13-1151", "Training Specialist", 2200, 30, 4, 28, 35, 3, 69280),
    Row("13-2011", "Accountant / Auditor", 9400, 55, 5, 25, 12, 3, 83680),
    Row("13-2041", "Credit Analyst", 9800, 70, 3, 14, 8, 5, 83510),
    Row("13-2051", "Financial Analyst", 2300, 35, 3, 42, 15, 5, 102740),
    Row("13-2099", "Financial Specialist (other)", 5800, 45, 4, 28, 18, 5, 81100),
    Row("15-1211", "Computer Systems Analyst", 2000, 30, 4, 46, 16, 4, 105850),
    Row("15-1252", "Software Developer", 400, 15, 4, 60, 16, 5, 135980),
    Row("15-1242", "Database Administrator", 1400, 30, 5, 48, 12, 5, 104620),
    Row("15-1221", "Computer/IS Research Scientist", 400, 12, 2, 68, 14, 4, 140300),
    Row("15-1241", "Computer Network Architect", 700, 20, 4, 55, 16, 5, 134050),
    Row("15-2051", "Data Scientist", 400, 15, 3, 65, 12, 5, 120230),
    Row("17-1011", "Architect", 200, 18, 5, 50, 20, 7, 99280),
    Row("17-2051", "Civil Engineer", 200, 22, 8, 48, 14, 8, 100840),
    Row("17-2112", "Industrial Engineer", 100, 20, 8, 52, 12, 8, 102440),
    Row("17-2141", "Mechanical Engineer", 100, 18, 8, 52, 12, 10, 104110),
    Row("19-1029", "Biological Scientist", 200, 15, 10, 55, 12, 8, 98920),
    Row("21-1011", "Substance Abuse Counselor", 30, 12, 3, 22, 58, 5, 59350),
    Row("21-1022", "Healthcare Social Worker", 100, 15, 2, 25, 55, 3, 67880),
    Row("23-1011", "Lawyer", 400, 30, 2, 45, 20, 3, 159670),
    Row("25-2021", "Elementary School Teacher", 100, 10, 4, 28, 55, 3, 63970),
    Row("25-2031", "Secondary School Teacher", 80, 10, 4, 30, 52, 4, 72040),
    Row("25-3099", "Tutors & Instructors (other)", 3700, 25, 5, 30, 35, 5, 66140),
    Row("25-9099", "Education Worker (other)", 5500, 42, 5, 20, 28, 5, 50890),
    Row("29-1141", "Registered Nurse", 90, 18, 12, 28, 35, 7, 97550),
    Row("29-1171", "Nurse Practitioner", 30, 14, 8, 35, 38, 5, 132300),
    Row("29-1229", "Hospitalist / Physician", 40, 10, 5, 42, 40, 3, 265930),
    Row("29-1022", "Oral & Maxillofacial Surgeon", 40, 8, 10, 38, 30, 14, 352220),
    Row("29-2055", "Surgical Technologist", 5300, 20, 30, 22, 18, 10, 64650),
    Row("29-2061", "Licensed Practical Nurse", 1200, 22, 18, 25, 28, 7, 64400),
    Row("29-2099", "Health Technologist (other)", 5000, 35, 20, 22, 18, 5, 50290),
    Row("31-1121", "Home Health Aide", 3900, 15, 30, 10, 32, 13, 35800),
    Row("33-3051", "Police Officer", 900, 15, 15, 25, 35, 10, 76210),
    Row("35-1011", "Chef / Head Cook", 1100, 10, 35, 20, 22, 13, 62470),
    Row("35-2014", "Cook, Restaurant", 9200, 12, 52, 5, 10, 21, 37390),
    Row("35-3031", "Waiter / Waitress", 9400, 10, 20, 5, 38, 27, 35230),
    Row("37-2011", "Janitor / Cleaner", 6600, 5, 55, 5, 10, 25, 36840),
    Row("41-2011", "Cashier", 9700, 30, 30, 5, 25, 10, 32880),
    Row("41-2031", "Retail Salesperson", 9200, 20, 20, 10, 38, 12, 35410),
    Row("41-4012", "Sales Rep, Non-Technical", 9200, 28, 10, 18, 38, 6, 72080),
    Row("43-3021", "Billing / Posting Clerk", 9700, 72, 5, 10, 8, 5, 48500),
    Row("43-4051", "Customer Service Rep", 5500, 48, 8, 12, 28, 4, 44770),
    Row("43-9021", "Data Entry Keyer", 9900, 75, 10, 8, 4, 3, 41340),
    Row("43-9061", "Office Clerk (General)", 9600, 68, 10, 8, 10, 4, 45010),
    Row("43-6011", "Executive Secretary", 4000, 50, 5, 20, 22, 3, 76590),
    Row("47-2031", "Carpenter", 5600, 8, 40, 20, 12, 20, 60580),
    Row("47-2111", "Electrician", 1500, 8, 30, 28, 18, 16, 63190),
    Row("47-2152", "Plumber", 3800, 8, 32, 22, 18, 20, 63800),
    Row("49-9021", "HVAC Mechanic", 3500, 8, 30, 28, 15, 19, 61010),
    Row("51-4121", "Welder", 7300, 5, 50, 15, 10, 20, 53750),
    Row("51-9111", "Packaging Machine Operator", 9800, 10, 65, 8, 5, 12, 43220),
    Row("53-3032", "Truck Driver (Heavy)", 7900, 5, 55, 8, 10, 22, 58640),
    Row("53-3031", "Driver / Sales Worker", 6900, 8, 45, 8, 22, 17, 38770),
    Row("13-1041", "Compliance Officer", 5200, 45, 4, 28, 18, 5, 80730),
    Row("15-2011", "Actuary", 400, 18, 2, 65, 10, 5, 130000),
    Row("25-4022", "Librarian", 6500, 42, 12, 25, 18, 3, 68270)]
}

function {:opaque} FindRowSpec(rows: seq<Row>, s: string): RowOpt
  decreases |rows|
{
  if |rows| == 0 then NoRow
  else if rows[0].soc == s then SomeRow(rows[0])
  else FindRowSpec(rows[1..], s)
}

// Validation in the kernel's order; "" means valid, anything else is the
// exact message of the Error the kernel throws.
function {:opaque} ValidateSpec(pp: PpIn): string
{
  if !pp.isObj then "pp must be an object"
  else if !IsIntInRange(pp.rc, 0, 100) then "rc must be an integer 0..100"
  else if !IsIntInRange(pp.rm, 0, 100) then "rm must be an integer 0..100"
  else if !IsIntInRange(pp.nra, 0, 100) then "nra must be an integer 0..100"
  else if !IsIntInRange(pp.nri, 0, 100) then "nri must be an integer 0..100"
  else if !IsIntInRange(pp.nrm, 0, 100) then "nrm must be an integer 0..100"
  else if !IsFiniteNum(pp.sector_exp) then "sector_exp must be a finite number"
  else if !pp.ed_level.Str? then "ed_level must be a string"
  else if !IsNonNegInt(pp.years_role) then "years_role must be an integer >= 0"
  else ""
}

// A string soc_code found in the table selects that row; a string naming
// an inherited Object.prototype property selects the inherited value (whose
// indexed fields are all undefined); anything else is the custom estimate.
function {:opaque} SelSpec(pp: PpIn): Sel
{
  // No table soc is an inherited key (checked by gen_model.py against the
  // kernel table), so testing the inherited keys first matches the
  // kernel's plain-object lookup, where an own table key would win.
  if pp.soc_code.Str? && InheritedKey(pp.soc_code.s) then SelInherited
  else if pp.soc_code.Str? then
    var r := FindRowSpec(SocTableSpec(), pp.soc_code.s);
    if r.SomeRow? then SelRow(r.row) else SelCustom
  else SelCustom
}

// Automation probability in ten-thousandths. Custom:
// min(0.99, ((rc + rm) / 100) * 0.85 + 0.05), with rc + rm up to 200.
function {:opaque} Prob10000Spec(sel: Sel, routineSum: int): int
{
  if sel.SelRow? then sel.row.prob10000
  else if sel.SelInherited? then 0
  else MinInt(9900, 85 * routineSum + 500)
}

function {:opaque} TitleSpec(sel: Sel): OptStr
{
  if sel.SelRow? then OSStr(sel.row.title)
  else if sel.SelInherited? then OSUndef
  else OSStr("Custom Occupation")
}

function {:opaque} SocSpec(sel: Sel): OptStr
{
  if sel.SelRow? then OSStr(sel.row.soc)
  else if sel.SelInherited? then OSUndef
  else OSNull
}

function {:opaque} MedSalSpec(sel: Sel): OptInt
{
  if sel.SelRow? then OIInt(sel.row.salary)
  else if sel.SelInherited? then OIUndef
  else OINull
}

// score = Math.round(100 * clamp(0.40*prob + 0.40*routineFrac
// + 0.20*sector, 0, 1)). With x = 100 * composite
// = prob10000/250 + 2*routineSum/5 + 20*sectorNum/sectorDen, the clamp
// bounds are the integers 0 and 100. An inherited selection has undefined
// prob, so the composite and the score are NaN.
function {:opaque} ScoreSpec(sel: Sel, prob10000: int, routineSum: int,
                          sectorNum: int, sectorDen: int): NumOut
{
  if sel.SelInherited? then NNaN
  else
    var xnum := prob10000 * sectorDen + 100 * routineSum * sectorDen +
                5000 * sectorNum;
    var xden := 250 * sectorDen;
    if xnum <= 0 then NInt(0)
    else if xnum >= 100 * xden then NInt(100)
    else NInt(RoundRat(xnum, xden))
}

// adj_score = Math.max(0, score + (ED_BONUS[ed_level] || 0)). An unknown
// ed_level silently gets 0; an inherited-property ed_level keeps the
// inherited value, score + that is a string, and Math.max gives NaN.
function {:opaque} AdjSpec(ed: Val, score: NumOut): NumOut
{
  if !score.NInt? then NNaN
  else if ed.Str? && InheritedKey(ed.s) then NNaN
  else
    var bonus := if ed == Str("associate") then -3
                 else if ed == Str("bachelor") then -7
                 else if ed == Str("master") then -12
                 else if ed == Str("doctorate") then -18
                 else 0;
    NInt(MaxInt(0, score.z + bonus))
}

// Tier cutoffs on the rounded score; NaN fails every <= test, so an
// inherited selection lands in Critical.
function {:opaque} TierSpec(score: NumOut): string
{
  if !score.NInt? then "Critical"
  else if score.z <= 30 then "Low"
  else if score.z <= 55 then "Medium"
  else if score.z <= 75 then "High"
  else "Critical"
}

// One adjacent-pivot candidate, in the kernel's order: skip the selected
// soc; skip when the candidate score (same weights, candidate prob and
// routine, caller's sector, NOT clamped) is >= the selected score (never
// true when the score is NaN); keep when the unrounded similarity
// 100 - 60*|prob - candProb| - 20*|rc - candRc|/100 - 20*|nra - candNra|/100
// is >= 60 (never true when prob is undefined). sim500 = 500 * sim exactly;
// the displayed sim is Math.round(sim).
function {:opaque} AltForSpec(cand: Row, ctx: AltCtx): seq<AltRec>
{
  if ctx.selSoc == OSStr(cand.soc) then []
  else
    var xnum := cand.prob10000 * ctx.sectorDen +
                100 * (cand.rc + cand.rm) * ctx.sectorDen +
                5000 * ctx.sectorNum;
    var d := RoundRat(xnum, 250 * ctx.sectorDen);
    if ctx.scoreKnown && d >= ctx.scoreVal then []
    else if !ctx.probKnown then []
    else
      var sim500 := 50000 - 3 * AbsInt(ctx.prob10000 - cand.prob10000) -
                    100 * AbsInt(ctx.rc - cand.rc) -
                    100 * AbsInt(ctx.nra - cand.nra);
      if sim500 < 30000 then []
      else [AltRec(cand.soc, cand.title,
                   if d == 0 && xnum < 0 then NNegZero else NInt(d),
                   RoundRat(sim500, 500),
                   if ctx.medSal.OIInt? && cand.salary != 0
                   then OIInt(cand.salary - ctx.medSal.z) else OINull)]
}

function {:opaque} FilterAltsSpec(rows: seq<Row>, ctx: AltCtx): seq<AltRec>
  decreases |rows|
{
  if |rows| == 0 then []
  else AltForSpec(rows[0], ctx) + FilterAltsSpec(rows[1..], ctx)
}

// Stable descending sort by rounded sim: inserting the head before the
// first element with sim <= its own keeps table order among ties, as the
// kernel's stable Array.prototype.sort does.
function {:opaque} InsertAltSpec(a: AltRec, xs: seq<AltRec>): seq<AltRec>
  decreases |xs|
{
  if |xs| == 0 then [a]
  else if a.sim >= xs[0].sim then [a] + xs
  else [xs[0]] + InsertAltSpec(a, xs[1..])
}

function {:opaque} SortAltsSpec(xs: seq<AltRec>): seq<AltRec>
  decreases |xs|
{
  if |xs| == 0 then [] else InsertAltSpec(xs[0], SortAltsSpec(xs[1..]))
}

function {:opaque} Take3Spec(xs: seq<AltRec>): seq<AltRec>
{
  if |xs| <= 3 then xs else [xs[0], xs[1], xs[2]]
}

function {:opaque} AltsSpec(ctx: AltCtx): seq<AltRec>
{
  Take3Spec(SortAltsSpec(FilterAltsSpec(SocTableSpec(), ctx)))
}

function {:opaque} OutSpec(pp: PpIn): Out
{
  var err := ValidateSpec(pp);
  if err != "" then
    Out(OSStr(err), NUndef, NUndef, "", NUndef, NUndef, "", NUndef, NUndef,
        NUndef, OSUndef, OSUndef, OIUndef, [], [])
  else
    var rc := IntVal(pp.rc);
    var rm := IntVal(pp.rm);
    var routineSum := rc + rm;
    var sel := SelSpec(pp);
    var prob10000 := Prob10000Spec(sel, routineSum);
    var sec := SectorRat(pp.sector_exp);
    var score := ScoreSpec(sel, prob10000, routineSum, sec.0, sec.1);
    var soc := SocSpec(sel);
    var med := MedSalSpec(sel);
    var ctx := MakeCtx(!sel.SelInherited?, prob10000, score, rc,
                       IntVal(pp.nra), sec.0, sec.1, soc, med);
    var sectorPct := RoundRat(100 * sec.0, sec.1);
    Out(OSNull, score, AdjSpec(pp.ed_level, score), TierSpec(score),
        if sel.SelInherited? then NUndef else NRat(prob10000, 10000),
        if IsNegZeroVal(pp.rc) && IsNegZeroVal(pp.rm) then NNegZero
        else NRat(routineSum, 100),
        if pp.sector_exp.Num? then pp.sector_exp.t else "",
        if sel.SelInherited? then NNaN else NInt(RoundRat(prob10000, 100)),
        if IsNegZeroVal(pp.rc) && IsNegZeroVal(pp.rm) then NNegZero
        else NInt(routineSum),
        if sectorPct == 0 && (sec.0 < 0 || IsNegZeroVal(pp.sector_exp))
        then NNegZero else NInt(sectorPct),
        TitleSpec(sel), soc, med, AltsSpec(ctx), [])
}


// The body and the separately stated specification agree, function by
// function. Each lemma reveals only the pair it is about.
lemma SocTableEq()
  ensures SocTableBody() == SocTableSpec()
{
  reveal SocTableBody, SocTableSpec;
}
lemma FindRowEq(rows: seq<Row>, s: string)
  ensures FindRowBody(rows, s) == FindRowSpec(rows, s)
  decreases |rows|
{
  reveal FindRowBody, FindRowSpec;
  if |rows| > 0 && rows[0].soc != s { FindRowEq(rows[1..], s); }
}
lemma ValidateEq(pp: PpIn)
  ensures ValidateBody(pp) == ValidateSpec(pp)
{
  reveal ValidateBody, ValidateSpec;
}
lemma SelEq(pp: PpIn)
  ensures SelBody(pp) == SelSpec(pp)
{
  reveal SelBody, SelSpec;
  if pp.soc_code.Str? {
    FindRowEq(SocTableBody(), pp.soc_code.s);
    SocTableEq();
  }
}
lemma Prob10000Eq(sel: Sel, routineSum: int)
  ensures Prob10000Body(sel, routineSum) == Prob10000Spec(sel, routineSum)
{
  reveal Prob10000Body, Prob10000Spec;
}
lemma TitleEq(sel: Sel)
  ensures TitleBody(sel) == TitleSpec(sel)
{
  reveal TitleBody, TitleSpec;
}
lemma SocEq(sel: Sel)
  ensures SocBody(sel) == SocSpec(sel)
{
  reveal SocBody, SocSpec;
}
lemma MedSalEq(sel: Sel)
  ensures MedSalBody(sel) == MedSalSpec(sel)
{
  reveal MedSalBody, MedSalSpec;
}
lemma ScoreEq(sel: Sel, prob10000: int, routineSum: int, sectorNum: int,
              sectorDen: int)
  ensures ScoreBody(sel, prob10000, routineSum, sectorNum, sectorDen) ==
          ScoreSpec(sel, prob10000, routineSum, sectorNum, sectorDen)
{
  reveal ScoreBody, ScoreSpec;
}
lemma AdjEq(ed: Val, score: NumOut)
  ensures AdjBody(ed, score) == AdjSpec(ed, score)
{
  reveal AdjBody, AdjSpec;
}
lemma TierEq(score: NumOut)
  ensures TierBody(score) == TierSpec(score)
{
  reveal TierBody, TierSpec;
}
lemma AltForEq(cand: Row, ctx: AltCtx)
  ensures AltForBody(cand, ctx) == AltForSpec(cand, ctx)
{
  reveal AltForBody, AltForSpec;
}
lemma FilterAltsEq(rows: seq<Row>, ctx: AltCtx)
  ensures FilterAltsBody(rows, ctx) == FilterAltsSpec(rows, ctx)
  decreases |rows|
{
  reveal FilterAltsBody, FilterAltsSpec;
  if |rows| > 0 {
    AltForEq(rows[0], ctx);
    FilterAltsEq(rows[1..], ctx);
  }
}
lemma InsertAltEq(a: AltRec, xs: seq<AltRec>)
  ensures InsertAltBody(a, xs) == InsertAltSpec(a, xs)
  decreases |xs|
{
  reveal InsertAltBody, InsertAltSpec;
  if |xs| > 0 && a.sim < xs[0].sim { InsertAltEq(a, xs[1..]); }
}
lemma SortAltsEq(xs: seq<AltRec>)
  ensures SortAltsBody(xs) == SortAltsSpec(xs)
  decreases |xs|
{
  reveal SortAltsBody, SortAltsSpec;
  if |xs| > 0 {
    SortAltsEq(xs[1..]);
    InsertAltEq(xs[0], SortAltsBody(xs[1..]));
  }
}
lemma Take3Eq(xs: seq<AltRec>)
  ensures Take3Body(xs) == Take3Spec(xs)
{
  reveal Take3Body, Take3Spec;
}
lemma AltsEq(ctx: AltCtx)
  ensures AltsBody(ctx) == AltsSpec(ctx)
{
  reveal AltsBody, AltsSpec;
  SocTableEq();
  FilterAltsEq(SocTableBody(), ctx);
  SortAltsEq(FilterAltsBody(SocTableBody(), ctx));
  Take3Eq(SortAltsBody(FilterAltsBody(SocTableBody(), ctx)));
}
lemma OutEq(pp: PpIn)
  ensures OutBody(pp) == OutSpec(pp)
{
  reveal OutBody, OutSpec;
  ValidateEq(pp);
  if ValidateBody(pp) == "" {
    var routineSum := IntVal(pp.rc) + IntVal(pp.rm);
    var sel := SelBody(pp);
    var prob10000 := Prob10000Body(sel, routineSum);
    var sec := SectorRat(pp.sector_exp);
    var score := ScoreBody(sel, prob10000, routineSum, sec.0, sec.1);
    SelEq(pp);
    Prob10000Eq(sel, routineSum);
    ScoreEq(sel, prob10000, routineSum, sec.0, sec.1);
    AdjEq(pp.ed_level, score);
    TierEq(score);
    TitleEq(sel);
    SocEq(sel);
    MedSalEq(sel);
    AltsEq(MakeCtx(!sel.SelInherited?, prob10000, score, IntVal(pp.rc),
                   IntVal(pp.nra), sec.0, sec.1, SocBody(sel), MedSalBody(sel)));
  }
}

// One ensures per line, each fixing one output field to the separately
// stated specification value. The alts and compliance_flags sequences are
// fixed as whole sequences, entry by entry, by that equality.
method TwinCompute(pp: PpIn) returns (o: Out)
  ensures o.error == OutSpec(pp).error
  ensures o.score == OutSpec(pp).score
  ensures o.adj_score == OutSpec(pp).adj_score
  ensures o.tier == OutSpec(pp).tier
  ensures o.prob == OutSpec(pp).prob
  ensures o.routine_frac == OutSpec(pp).routine_frac
  ensures o.sector_exp == OutSpec(pp).sector_exp
  ensures o.automation_pct == OutSpec(pp).automation_pct
  ensures o.routine_pct == OutSpec(pp).routine_pct
  ensures o.sector_pct == OutSpec(pp).sector_pct
  ensures o.title == OutSpec(pp).title
  ensures o.soc == OutSpec(pp).soc
  ensures o.median_salary_usd == OutSpec(pp).median_salary_usd
  ensures o.alts == OutSpec(pp).alts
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
  assert o.error == OutSpec(pp).error;
  assert o.score == OutSpec(pp).score;
  assert o.adj_score == OutSpec(pp).adj_score;
  assert o.tier == OutSpec(pp).tier;
  assert o.prob == OutSpec(pp).prob;
  assert o.routine_frac == OutSpec(pp).routine_frac;
  assert o.sector_exp == OutSpec(pp).sector_exp;
  assert o.automation_pct == OutSpec(pp).automation_pct;
  assert o.routine_pct == OutSpec(pp).routine_pct;
  assert o.sector_pct == OutSpec(pp).sector_pct;
  assert o.title == OutSpec(pp).title;
  assert o.soc == OutSpec(pp).soc;
  assert o.median_salary_usd == OutSpec(pp).median_salary_usd;
  assert o.alts == OutSpec(pp).alts;
  assert o.compliance_flags == OutSpec(pp).compliance_flags;
}

// Concrete pins for the elementary helpers shared by body and specification,
// so a change to one of them is caught by the verifier on its own.
lemma PinsParse()
{
  reveal Pow10Int, IsDigit, DigitVal, ScanDigits, ParseUnsigned, ParseNum,
    ParsedOf, IsIntInRange, IsNonNegInt, IntVal, IsFiniteNum, SectorRat;
  assert IsIntInRange(Num("0"), 0, 100);
  assert IsIntInRange(Num("-0"), 0, 100);
  assert IsIntInRange(Num("100"), 0, 100);
  assert !IsIntInRange(Num("101"), 0, 100);
  assert !IsIntInRange(Num("-1"), 0, 100);
  assert !IsIntInRange(Num("1.5"), 0, 100);
  assert ParsedOf(Num("1e2")) == PVal(1, 2);
  assert IsIntInRange(Num("1e2"), 0, 100);
  assert !IsIntInRange(Num("NaN"), 0, 100);
  assert !IsIntInRange(Str("5"), 0, 100);
  assert !IsIntInRange(Missing, 0, 100);
  assert !IsIntInRange(Bool(true), 0, 100);
  assert !IsIntInRange(Null, 0, 100);
  assert IsNonNegInt(Num("0"));
  assert IsNonNegInt(Num("-0"));
  assert IsNonNegInt(Num("1e21"));
  assert !IsNonNegInt(Num("-1"));
  assert !IsNonNegInt(Num("1.5"));
  assert !IsNonNegInt(Str("5"));
  assert IntVal(Num("42")) == 42;
  assert IntVal(Num("-0")) == 0;
  assert IsFiniteNum(Num("0.45"));
  assert IsFiniteNum(Num("-5"));
  assert !IsFiniteNum(Num("NaN"));
  assert !IsFiniteNum(Num("Infinity"));
  assert !IsFiniteNum(Num("-Infinity"));
  assert !IsFiniteNum(Str("0.45"));
  assert SectorRat(Num("0.45")) == (45, 100);
  assert SectorRat(Num("-5")) == (-5, 1);
  assert SectorRat(Num("1e2")) == (100, 1);
  assert SectorRat(Num("-0")) == (0, 1);
}
lemma PinsRound()
{
  reveal RoundRat, AbsInt, MinInt, MaxInt, IsNegZeroVal;
  assert RoundRat(1, 2) == 1;
  assert RoundRat(-1, 2) == 0;
  assert RoundRat(3, 2) == 2;
  assert RoundRat(-3, 2) == -1;
  assert RoundRat(5, 2) == 3;
  assert RoundRat(-5, 2) == -2;
  assert RoundRat(45, 1) == 45;
  assert RoundRat(0, 7) == 0;
  assert AbsInt(-3) == 3;
  assert AbsInt(3) == 3;
  assert MinInt(9900, 9950) == 9900;
  assert MaxInt(0, -7) == 0;
  assert IsNegZeroVal(Num("-0"));
  assert !IsNegZeroVal(Num("0"));
  assert !IsNegZeroVal(Null);
}
lemma PinsInherited()
{
  reveal InheritedKey;
  assert InheritedKey("constructor");
  assert InheritedKey("__proto__");
  assert InheritedKey("toString");
  assert InheritedKey("hasOwnProperty");
  assert InheritedKey("valueOf");
  assert InheritedKey("__defineGetter__");
  assert InheritedKey("__defineSetter__");
  assert InheritedKey("__lookupGetter__");
  assert InheritedKey("__lookupSetter__");
  assert InheritedKey("isPrototypeOf");
  assert InheritedKey("propertyIsEnumerable");
  assert InheritedKey("toLocaleString");
  assert !InheritedKey("prototype");
  assert !InheritedKey("length");
  assert !InheritedKey("bachelor");
  assert !InheritedKey("15-1252");
  assert !InheritedKey("");
}
lemma PinsCtx()
{
  reveal MakeCtx;
  var ctx := MakeCtx(true, 400, NInt(18), 15, 60, 45, 100,
                     OSStr("15-1252"), OIInt(135980));
  assert ctx.probKnown && ctx.prob10000 == 400 && ctx.scoreKnown &&
         ctx.scoreVal == 18 && ctx.rc == 15 && ctx.nra == 60 &&
         ctx.sectorNum == 45 && ctx.sectorDen == 100;
  var nanCtx := MakeCtx(false, 0, NNaN, 20, 30, 45, 100, OSUndef, OIUndef);
  assert !nanCtx.probKnown && !nanCtx.scoreKnown && nanCtx.scoreVal == 0;
}

// Example inputs, stated once for the example lemmas below.
function ExamplePp(soc: Val, rc: string, rm: string, sector: string,
                   ed: Val): PpIn
{
  PpIn(true, soc, Num(rc), Num(rm), Num("30"), Num("20"), Num("5"),
       Num(sector), ed, Num("5"))
}
lemma ExampleNotObject()
{
  var pp := PpIn(false, Missing, Missing, Missing, Missing, Missing,
                 Missing, Missing, Missing, Missing);
  var o := OutSpec(pp);
  reveal OutSpec, ValidateSpec;
  assert o.error == OSStr("pp must be an object");
}
lemma ExampleRcRange()
{
  var pp := ExamplePp(Null, "101", "10", "0.45", Str("bachelor"));
  var o := OutSpec(pp);
  reveal OutSpec, ValidateSpec, IsIntInRange, ParsedOf, ParseNum,
    ParseUnsigned, ScanDigits, IsDigit, DigitVal, Pow10Int;
  assert o.error == OSStr("rc must be an integer 0..100");
}
lemma ExampleSectorUnbounded()
{
  // sector_exp 100 is accepted: the score clamps to 100 while sector_pct
  // reports 10000.
  var pp := ExamplePp(Null, "20", "10", "100", Str("bachelor"));
  var o := OutSpec(pp);
  reveal OutSpec, ValidateSpec, SelSpec, Prob10000Spec, ScoreSpec, TierSpec,
    IsIntInRange, IsNonNegInt, IsFiniteNum, IntVal, ParsedOf, ParseNum,
    ParseUnsigned, ScanDigits, IsDigit, DigitVal, Pow10Int, SectorRat,
    RoundRat, MinInt, IsNegZeroVal;
  assert o.error == OSNull;
  assert o.score == NInt(100);
  assert o.tier == "Critical";
  assert o.sector_pct == NInt(10000);
  assert o.routine_pct == NInt(30);
}
lemma ExampleSlidersOver100()
{
  // rc = rm = 100 is accepted: routine_frac 2, routine_pct 200, and the
  // custom probability caps at 0.99.
  var pp := ExamplePp(Null, "100", "100", "0.45", Str("bachelor"));
  var o := OutSpec(pp);
  reveal OutSpec, ValidateSpec, SelSpec, Prob10000Spec, ScoreSpec,
    IsIntInRange, IsNonNegInt, IsFiniteNum, IntVal, ParsedOf, ParseNum,
    ParseUnsigned, ScanDigits, IsDigit, DigitVal, Pow10Int, SectorRat,
    RoundRat, MinInt, IsNegZeroVal;
  assert o.error == OSNull;
  assert o.prob == NRat(9900, 10000);
  assert o.routine_frac == NRat(200, 100);
  assert o.routine_pct == NInt(200);
  assert o.score == NInt(100);
}
lemma ExampleInheritedSoc()
{
  // soc_code "constructor" reads the inherited Object constructor: prob,
  // title, soc and median salary are undefined, score and adj_score are
  // NaN, and the tier falls through to Critical.
  var pp := ExamplePp(Str("constructor"), "20", "10", "0.45", Str("bachelor"));
  var o := OutSpec(pp);
  reveal OutSpec, ValidateSpec, SelSpec, FindRowSpec, SocTableSpec,
    Prob10000Spec, ScoreSpec, AdjSpec, TierSpec, TitleSpec, SocSpec,
    MedSalSpec, IsIntInRange, IsNonNegInt, IsFiniteNum, IntVal, ParsedOf,
    ParseNum, ParseUnsigned, ScanDigits, IsDigit, DigitVal, Pow10Int,
    SectorRat, RoundRat, MinInt, MaxInt, IsNegZeroVal, InheritedKey;
  assert o.error == OSNull;
  assert o.score == NNaN;
  assert o.adj_score == NNaN;
  assert o.tier == "Critical";
  assert o.prob == NUndef;
  assert o.title == OSUndef;
  assert o.soc == OSUndef;
  assert o.median_salary_usd == OIUndef;
  assert o.automation_pct == NNaN;
}
lemma ExampleInheritedEd()
{
  // ed_level "constructor" keeps the inherited value in the bonus lookup,
  // so adj_score is NaN while the score itself is unaffected.
  var pp := ExamplePp(Null, "20", "10", "0.45", Str("constructor"));
  var o := OutSpec(pp);
  reveal OutSpec, ValidateSpec, SelSpec, Prob10000Spec, ScoreSpec, AdjSpec,
    IsIntInRange, IsNonNegInt, IsFiniteNum, IntVal, ParsedOf, ParseNum,
    ParseUnsigned, ScanDigits, IsDigit, DigitVal, Pow10Int, SectorRat,
    RoundRat, MinInt, MaxInt, InheritedKey;
  assert o.error == OSNull;
  assert o.score == NInt(33);
  assert o.adj_score == NNaN;
}
