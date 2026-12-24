// Model of compute(pp) for the CBAM default embedded-emission value resolver,
// over exact reals. Raw fields arrive tagged; the model applies the defaults,
// the table lookups, the markup and the provenance text. round4(v) =
// floor(v*10^4 + 1/2)/10^4 stands for the kernel's +(x).toFixed(4); every
// table-reachable product has at most 4 decimal digits, where the two coincide.
// Flagged out of domain: a category or country that is not a string, null or
// absent, or names an Object.prototype member; a reporting year that is not
// absent, null, a boolean or a number with an integer in plain decimal form; an
// array or object "cn_code"; and non-finite numbers.

datatype JV = JUndef | JNull | JBool(b: bool) | JNum(i: int, lit: seq<char>, integral: bool) | JStr(s: seq<char>) | JOther

function Dflt(v: JV, d: JV): JV { if v.JUndef? then d else v }
function Key(v: JV): seq<char> { if v.JStr? then v.s else "" }
function Cat(v: JV): seq<char> { Key(Dflt(v, JStr("iron_steel"))) }
function Ctry(v: JV): seq<char> { Key(Dflt(v, JStr("CN"))) }

// Unary plus on the reporting year.
function Year(v: JV): int
{
  match v
  case JUndef => 2026
  case JNum(i, _, _) => i
  case JBool(b) => if b then 1 else 0
  case _ => 0
}

predicate Flag(v: JV) { v == JBool(true) || v == JStr("true") }

// Template-literal text of a value.
function Text(v: JV): seq<char>
{
  match v
  case JUndef => ""
  case JNull => "null"
  case JBool(b) => if b then "true" else "false"
  case JNum(_, lit, _) => lit
  case JStr(s) => s
  case JOther => ""
}

predicate ProtoName(s: seq<char>)
{
  s == "constructor" || s == "toString" || s == "toLocaleString" || s == "valueOf" ||
  s == "hasOwnProperty" || s == "isPrototypeOf" || s == "propertyIsEnumerable" ||
  s == "__proto__" || s == "__defineGetter__" || s == "__defineSetter__" ||
  s == "__lookupGetter__" || s == "__lookupSetter__"
}

predicate KeyOk(v: JV) { (v.JStr? || v.JNull? || v.JUndef?) && !ProtoName(Key(v)) }

predicate OutsideModel(catv: JV, ctryv: JV, yrv: JV, cnv: JV)
{
  !KeyOk(catv) || !KeyOk(ctryv) || yrv.JStr? || yrv.JOther? || (yrv.JNum? && !yrv.integral) || cnv.JOther?
}

function Version(): seq<char> { "CIR-EU-2026-1740-ANNEX-I" }

function Note(): seq<char>
{
  "DECISION-SUPPORT DRAFT — values are approximate. Verify against the current Commission CBAM Implementing Regulation edition (https://taxation-customs.ec.europa.eu/) before use in any official declaration. Default markup rates: +10% 2026, +20% 2027, +30% 2028+ for cement, iron and steel, aluminium and hydrogen; fertilisers carry a flat +1% in every year."
}

function PctText(rate: real): seq<char>
{
  if rate == 0.01 then "1" else if rate == 0.30 then "30" else if rate == 0.20 then "20" else "10"
}

function Provenance(catv: JV, ctryv: JV, yrv: JV, rate: real): seq<char>
{
  var cat := Dflt(catv, JStr("iron_steel"));
  var ctry := Dflt(ctryv, JStr("CN"));
  "Default embedded-emission value for " + Text(cat) + " (" +
  (if ctry.JStr? && ctry.s != "" then ctry.s else "world-average") +
  "). Reference instrument: Annex I to Commission Implementing Regulation (EU) 2025/2621 (country-specific default values for non-electricity CBAM goods), replaced by Annex I to Commission Implementing Regulation (EU) 2026/1740 from 1 January 2026, reference_version " +
  Version() + ". The values shipped in this node are illustrative placeholders, not the Annex I figures. Markup +" +
  PctText(rate) + "% applied for " + Text(Dflt(yrv, JNum(2026, "2026", true))) + " reporting year."
}

datatype Output = Output(
  default_value_tco2e_per_t: real,
  markup_pct: real,
  effective_default: real,
  actual_path_recommended: bool,
  good_category: JV,
  cn_code: JV,
  country_of_origin: JV,
  reporting_year: int,
  provenance: seq<char>,
  reference_version: seq<char>,
  note: seq<char>,
  outOfDomain: bool
)

// Exact-real round to 4 decimals (kernel: +(x).toFixed(4)).
function round4(v: real): real
{
  ((v * 10000.0 + 0.5).Floor as real) / 10000.0
}

// Kernel getMarkup: fertiliser flat +1% in every year; else +30% from 2028 on,
// +20% for 2027, +10% for every other sub-2028 year (MARKUP_BY_YEAR key-miss fallback).
// Opaque: branch constants in the TwinCompute postcondition must not be usable by a
// caller to reconstruct 100.0 * markup_rate(yr, cat); only the S2 clause carries
// that relation. The body and the leap-of-faith lemmas reveal it locally.
function {:opaque} markup_rate(yr: int, cat: seq<char>): real
{
  if cat == "fertiliser" then 0.01
  else if yr >= 2028 then 0.30
  else if yr == 2027 then 0.20
  else 0.10
}

// Sector tables; unlisted country -> the sector _world average (kernel `?? table._world`).
function cement_v(ctry: seq<char>): real
{
  if ctry == "CN" then 0.856
  else if ctry == "IN" then 0.820
  else if ctry == "TR" then 0.799
  else if ctry == "UA" then 0.812
  else if ctry == "EG" then 0.789
  else if ctry == "MA" then 0.801
  else if ctry == "BY" then 0.834
  else if ctry == "RU" then 0.845
  else if ctry == "VN" then 0.778
  else if ctry == "TH" then 0.770
  else 0.766
}

function iron_steel_v(ctry: seq<char>): real
{
  if ctry == "CN" then 2.240
  else if ctry == "IN" then 2.106
  else if ctry == "UA" then 2.050
  else if ctry == "TR" then 1.980
  else if ctry == "RU" then 1.960
  else if ctry == "BY" then 2.010
  else if ctry == "EG" then 1.920
  else if ctry == "BR" then 1.870
  else if ctry == "KR" then 1.840
  else if ctry == "JP" then 1.820
  else 1.894
}

function aluminium_v(ctry: seq<char>): real
{
  if ctry == "CN" then 1.820
  else if ctry == "IN" then 1.640
  else if ctry == "NO" then 0.540
  else if ctry == "RU" then 1.620
  else if ctry == "CA" then 0.620
  else if ctry == "AU" then 1.680
  else if ctry == "GH" then 0.800
  else if ctry == "IS" then 0.420
  else if ctry == "GY" then 0.920
  else if ctry == "ME" then 1.580
  else 1.503
}

function fertiliser_v(ctry: seq<char>): real
{
  if ctry == "RU" then 2.120
  else if ctry == "UA" then 2.290
  else if ctry == "BY" then 2.310
  else if ctry == "EG" then 2.280
  else if ctry == "MA" then 2.350
  else if ctry == "CN" then 2.620
  else if ctry == "QA" then 1.980
  else if ctry == "TN" then 2.400
  else if ctry == "TR" then 2.260
  else if ctry == "SA" then 2.050
  else 2.340
}

function hydrogen_v(ctry: seq<char>): real
{
  if ctry == "CN" then 11.80
  else if ctry == "RU" then 11.20
  else if ctry == "UA" then 11.50
  else if ctry == "IN" then 11.60
  else if ctry == "TR" then 11.30
  else if ctry == "NO" then 4.20
  else 10.90
}

// Kernel `DEFAULT_VALUES[good_category] ?? DEFAULT_VALUES.iron_steel` then
// `table[country_of_origin] ?? table._world`. The electricity table ships only
// a world entry (0.000), so every country resolves to it. An unknown category
// resolves through the iron_steel table.
function base_value(cat: seq<char>, ctry: seq<char>): real
{
  if cat == "cement" then cement_v(ctry)
  else if cat == "iron_steel" then iron_steel_v(ctry)
  else if cat == "aluminium" then aluminium_v(ctry)
  else if cat == "fertiliser" then fertiliser_v(ctry)
  else if cat == "hydrogen" then hydrogen_v(ctry)
  else if cat == "electricity" then 0.0
  else iron_steel_v(ctry)
}

method TwinCompute(catv: JV, ctryv: JV, yrv: JV, adav: JV, cnv: JV) returns (o: Output)
  ensures o.default_value_tco2e_per_t == round4(base_value(Cat(catv), Ctry(ctryv)))
  ensures o.markup_pct == 100.0 * markup_rate(Year(yrv), Cat(catv))
  ensures o.effective_default == round4(base_value(Cat(catv), Ctry(ctryv)) * (1.0 + markup_rate(Year(yrv), Cat(catv))))
  ensures o.actual_path_recommended == Flag(adav)
  ensures o.good_category == Dflt(catv, JStr("iron_steel"))
  ensures o.cn_code == Dflt(cnv, JStr(""))
  ensures o.country_of_origin == Dflt(ctryv, JStr("CN"))
  ensures o.reporting_year == Year(yrv)
  ensures Cat(catv) == "fertiliser" <==> o.markup_pct == 1.0
  ensures Cat(catv) != "fertiliser" && Year(yrv) >= 2028 ==> o.markup_pct == 30.0
  ensures Cat(catv) != "fertiliser" && Year(yrv) == 2027 ==> o.markup_pct == 20.0
  ensures Cat(catv) != "fertiliser" && Year(yrv) < 2027 ==> o.markup_pct == 10.0
  ensures Cat(catv) == "electricity" ==> o.default_value_tco2e_per_t == 0.0 && o.effective_default == 0.0
  ensures o.default_value_tco2e_per_t == round4(o.default_value_tco2e_per_t)
{
  var cat := Cat(catv);
  var ctry := Ctry(ctryv);
  var yr := Year(yrv);
  var b := base_value(cat, ctry);
  var m := markup_rate(yr, cat);
  reveal markup_rate(); // local to this proof: callers still only see the S2/branch ensures
  o := Output(round4(b), 100.0 * m, round4(b * (1.0 + m)), Flag(adav), Dflt(catv, JStr("iron_steel")), Dflt(cnv, JStr("")), Dflt(ctryv, JStr("CN")), yr,
    Provenance(catv, ctryv, yrv, m), Version(), Note(), OutsideModel(catv, ctryv, yrv, cnv));
}

method TwinComputeFull(catv: JV, ctryv: JV, yrv: JV, adav: JV, cnv: JV) returns (o: Output)
{
  o := TwinCompute(catv, ctryv, yrv, adav, cnv);
}

// Monotonicity of the 4-decimal rounding.
lemma Round4NonDecreasing(x: real, y: real)
  requires x <= y
  ensures round4(x) <= round4(y)
{
  var xp := x * 10000.0 + 0.5;
  var yp := y * 10000.0 + 0.5;
  assert (xp).Floor as real <= xp;
  assert xp < (xp).Floor as real + 1.0;
  assert (yp).Floor as real <= yp;
  assert yp < (yp).Floor as real + 1.0;
  assert (xp).Floor as real < (yp).Floor as real + 1.0;
}

// The rounding never displaces a value by more than half a unit in the 4th
// decimal (floor bounds; pure algebraic identity).
lemma Round4HalfUpBand(v: real)
  ensures -0.00005 < round4(v) - v <= 0.00005
{
  var f := (v * 10000.0 + 0.5).Floor;
  assert (f as real) <= v * 10000.0 + 0.5;
  assert v * 10000.0 + 0.5 < (f as real) + 1.0;
}

// Rounding is idempotent: the 4-decimal image is a fixed point.
lemma Round4Idempotent(v: real)
  ensures round4(round4(v)) == round4(v)
{
  var f := (v * 10000.0 + 0.5).Floor;
  var w := ((f as real)) / 10000.0;
  assert w * 10000.0 == f as real;
  assert (w * 10000.0 + 0.5).Floor == f;
}

// The markup rate is always one of the four published rates.
lemma MarkupRateKnown(yr: int, cat: seq<char>)
  ensures markup_rate(yr, cat) == 0.01 || markup_rate(yr, cat) == 0.10 || markup_rate(yr, cat) == 0.20 || markup_rate(yr, cat) == 0.30
{
  reveal markup_rate();
}

// The default inputs resolve to iron_steel CN at year 2026
// with the +10% markup and effective 2.464 .
lemma DefaultInputsResolveIronSteelCN()
  ensures base_value("iron_steel", "CN") == 2.240
  ensures markup_rate(2026, "iron_steel") == 0.10
  ensures round4(2.240 * (1.0 + 0.10)) == 2.464
{
  reveal markup_rate();
}

// The electricity table ships only the world entry, 0.000.
lemma ElectricityDefaultsToZero(ctry: seq<char>)
  ensures base_value("electricity", ctry) == 0.0
{
}

// Markup branch witnesses: fertiliser stays at +1% in 2028, while non-fertiliser
// follows +10% (2026), +20% (2027) and +30% (2028 and later).
lemma WitnessMarkupBranches()
  ensures markup_rate(2026, "cement") == 0.10
  ensures markup_rate(2027, "cement") == 0.20
  ensures markup_rate(2028, "cement") == 0.30
  ensures markup_rate(2030, "hydrogen") == 0.30
  ensures markup_rate(2028, "fertiliser") == 0.01
  ensures markup_rate(2026, "fertiliser") == 0.01
{
  reveal markup_rate();
}

method AssertSpec(catv: JV, ctryv: JV, yrv: JV, adav: JV, cnv: JV)
{
  var o := TwinCompute(catv, ctryv, yrv, adav, cnv);
  assert o.default_value_tco2e_per_t == round4(base_value(Cat(catv), Ctry(ctryv)));
  assert o.markup_pct == 100.0 * markup_rate(Year(yrv), Cat(catv));
  assert o.effective_default == round4(base_value(Cat(catv), Ctry(ctryv)) * (1.0 + markup_rate(Year(yrv), Cat(catv))));
  assert o.actual_path_recommended == Flag(adav);
  assert o.good_category == Dflt(catv, JStr("iron_steel"));
  assert o.cn_code == Dflt(cnv, JStr(""));
  assert o.country_of_origin == Dflt(ctryv, JStr("CN"));
  assert o.reporting_year == Year(yrv);
  assert Cat(catv) == "fertiliser" <==> o.markup_pct == 1.0;
  assert Cat(catv) != "fertiliser" && Year(yrv) >= 2028 ==> o.markup_pct == 30.0;
  assert Cat(catv) != "fertiliser" && Year(yrv) == 2027 ==> o.markup_pct == 20.0;
  assert Cat(catv) != "fertiliser" && Year(yrv) < 2027 ==> o.markup_pct == 10.0;
  assert Cat(catv) == "electricity" ==> o.default_value_tco2e_per_t == 0.0 && o.effective_default == 0.0;
  assert o.default_value_tco2e_per_t == round4(o.default_value_tco2e_per_t);
}
