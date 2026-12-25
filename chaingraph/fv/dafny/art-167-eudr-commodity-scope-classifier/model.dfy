// Exact twin of the EUDR commodity scope classifier.
// Reads a trade heading (HS code), an entity description and establishment
// facts, and returns commodity scope, entity role, size class, obligations
// and the applicable application deadline. All numeric inputs are parsed as
// exact decimals; no floating point or real type is used.

datatype RawNum = RawNum(isNumber: bool, numFinite: bool, text: string)
datatype OptStr = Absent | Present(value: string)
datatype Dec = Dec(mant: int, exp: int)

datatype Out = Out(
  inScope: bool,
  commodity: OptStr,
  hs4Matched: OptStr,
  entityRole: string,
  isMicro: bool,
  isSme: bool,
  dueDiligenceRequired: bool,
  ddsFilingRequired: bool,
  geoExemptionEligible: bool,
  deadline: OptStr,
  obligations: seq<string>
)

// ---- heading text normalization ----

function isDigitCh(c: char): bool
{
  '0' <= c <= '9'
}

// JavaScript whitespace: space, tab, line feed, vertical tab, form feed,
// carriage return, no-break space, ogham space mark, en/em and other spaces,
// line/paragraph separators, narrow no-break space, math space, ideographic
// space and byte order mark.
function isJsWs(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == (11 as char) || c == (12 as char)
    || c == (160 as char) || c == (5760 as char) || ((8192 as char) <= c <= (8202 as char))
    || c == (8232 as char) || c == (8233 as char) || c == (8239 as char) || c == (8287 as char)
    || c == (12288 as char) || c == (65279 as char)
}

function {:opaque} trimLeft(s: string, i: int): int
  requires 0 <= i <= |s|
  decreases |s| - i
  ensures trimLeft(s, i) >= i && trimLeft(s, i) <= |s|
{
  if i < |s| && isJsWs(s[i]) then trimLeft(s, i + 1) else i
}

function {:opaque} trimRight(s: string, i: int): int
  requires 0 <= i <= |s|
  decreases i
  ensures trimRight(s, i) <= i && trimRight(s, i) >= 0
{
  if i > 0 && isJsWs(s[i - 1]) then trimRight(s, i - 1) else i
}

function trimJs(s: string): string
{
  var l := trimLeft(s, 0);
  var r := trimRight(s, |s|);
  if l <= r then s[l..r] else ""
}

function stripDotsRec(s: string, i: int): string
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i == |s| then []
  else if s[i] == '.' then stripDotsRec(s, i + 1)
  else [s[i]] + stripDotsRec(s, i + 1)
}

// Normalized heading: present string input is trimmed, dots are removed and
// the first four characters are kept.
function hs4Of(hsIsString: bool, raw: string): string
{
  var t := if hsIsString then trimJs(raw) else "";
  var n := stripDotsRec(t, 0);
  if |n| <= 4 then n else n[..4]
}

// ---- Annex I commodity headings ----
// Four-digit headings are compared as integers. A heading that is not exactly
// four decimal digits gets -1 and matches nothing.

function hs4Num(s: string): int
{
  if |s| != 4 then -1
  else if isDigitCh(s[0]) && isDigitCh(s[1]) && isDigitCh(s[2]) && isDigitCh(s[3]) then
    ((s[0] as int) - ('0' as int)) * 1000 + ((s[1] as int) - ('0' as int)) * 100
      + ((s[2] as int) - ('0' as int)) * 10 + ((s[3] as int) - ('0' as int))
  else -1
}

function IsCattle(s: string): bool
{
  var n := hs4Num(s);
  n == 102 || n == 201 || n == 202 || n == 206 || n == 210 || n == 1602
    || n == 4101 || n == 4104 || n == 4107 || n == 4114
}

function IsCocoa(s: string): bool
{
  var n := hs4Num(s);
  n == 1801 || n == 1802 || n == 1803 || n == 1804 || n == 1805 || n == 1806
}

function IsCoffee(s: string): bool
{
  var n := hs4Num(s);
  n == 901 || n == 2101
}

function IsOilPalm(s: string): bool
{
  var n := hs4Num(s);
  n == 1511 || n == 1513 || n == 2104 || n == 2306 || n == 3823
}

function IsRubber(s: string): bool
{
  var n := hs4Num(s);
  n >= 4001 && n <= 4017
}

function IsSoya(s: string): bool
{
  var n := hs4Num(s);
  n == 1201 || n == 1208 || n == 2304 || n == 2301
}

function IsWood(s: string): bool
{
  var n := hs4Num(s);
  (n >= 4401 && n <= 4421) || (n >= 4701 && n <= 4707) || (n >= 4801 && n <= 4823)
    || n == 9401 || n == 9402 || n == 9403
}

function CommodityOf(s: string): OptStr
{
  if IsCattle(s) then Present("cattle")
  else if IsCocoa(s) then Present("cocoa")
  else if IsCoffee(s) then Present("coffee")
  else if IsOilPalm(s) then Present("oil_palm")
  else if IsRubber(s) then Present("rubber")
  else if IsSoya(s) then Present("soya")
  else if IsWood(s) then Present("wood")
  else Absent
}

// ---- exact decimal parsing and comparison ----

function digitsToInt(s: string, i: int, end: int, acc: int): int
  requires 0 <= i <= end <= |s|
  decreases end - i
{
  if i == end then acc
  else digitsToInt(s, i + 1, end, acc * 10 + ((s[i] as int) - ('0' as int)))
}

function {:opaque} findChar(s: string, c: char, i: int): int
  requires 0 <= i <= |s|
  decreases |s| - i
  ensures findChar(s, c, i) >= -1 && findChar(s, c, i) < |s|
{
  if i == |s| then -1 else if s[i] == c then i else findChar(s, c, i + 1)
}

function pow10(n: nat): int
  decreases n
{
  if n == 0 then 1 else 10 * pow10(n - 1)
}

function expOf(e: string): int
{
  if |e| == 0 then 0
  else if e[0] == '+' then digitsToInt(e, 1, |e|, 0)
  else if e[0] == '-' then -digitsToInt(e, 1, |e|, 0)
  else digitsToInt(e, 0, |e|, 0)
}

// Value = mant * 10^exp. Accepts the plain and exponent forms that String(n)
// produces for a finite number: optional sign, digits, optional fraction,
// optional e/E exponent.
function parseDec(s: string): Dec
{
  var neg := |s| > 0 && s[0] == '-';
  var body := if neg then s[1..] else s;
  var ePos := findChar(body, 'e', 0);
  var eUp := findChar(body, 'E', 0);
  var mk := if ePos < 0 then eUp else if eUp < 0 then ePos else if ePos < eUp then ePos else eUp;
  var mpart := if mk < 0 then body else body[..mk];
  var epart := if mk < 0 then "" else body[mk + 1..];
  var dot := findChar(mpart, '.', 0);
  var ip := if dot < 0 then mpart else mpart[..dot];
  var fp := if dot < 0 then "" else mpart[dot + 1..];
  var all := ip + fp;
  var mag := digitsToInt(all, 0, |all|, 0);
  var mant := if neg then -mag else mag;
  Dec(mant, expOf(epart) - |fp|)
}

// Numeric value the kernel uses for the size tests: the coerced finite number,
// or zero when the coercion is not finite.
function RawVal(r: RawNum): Dec
{
  if r.numFinite then parseDec(r.text) else Dec(0, 0)
}

function DecNonneg(d: Dec): bool
{
  d.mant >= 0
}

// A typed, finite, non-negative number.
function KnownNonneg(r: RawNum): bool
{
  r.isNumber && r.numFinite && DecNonneg(RawVal(r))
}

function LeInt(d: Dec, limit: int): bool
{
  if d.exp >= 0 then d.mant * pow10(d.exp as nat) <= limit
  else d.mant <= limit * pow10((-d.exp) as nat)
}

function LtInt(d: Dec, limit: int): bool
{
  if d.exp >= 0 then d.mant * pow10(d.exp as nat) < limit
  else d.mant < limit * pow10((-d.exp) as nat)
}

function Within(r: RawNum, limit: int): bool
{
  KnownNonneg(r) && LeInt(RawVal(r), limit)
}

function EffRaw(entIsObj: bool, r: RawNum): RawNum
{
  if entIsObj then r else RawNum(false, false, "")
}

function WithinCount(entIsObj: bool, rEmp: RawNum, rTurn: RawNum, rBal: RawNum): int
{
  var e := EffRaw(entIsObj, rEmp);
  var t := EffRaw(entIsObj, rTurn);
  var b := EffRaw(entIsObj, rBal);
  (if Within(e, 50) then 1 else 0)
    + (if Within(t, 10000000) then 1 else 0)
    + (if Within(b, 5000000) then 1 else 0)
}

// Later-deadline qualification for an in-scope product: explicit operator
// role, natural person or at least two size metrics within limits, established
// by the cut-off, a product outside the former timber-regulation annex, and a
// heading other than 4407.
function DeferralEligible(
  entIsObj: bool, etIsString: bool, etRaw: string,
  rEmp: RawNum, rTurn: RawNum, rBal: RawNum,
  established: bool, naturalPerson: bool, eutrFalse: bool, hs4: string
): bool
{
  entIsObj && etIsString && etRaw == "operator"
    && (naturalPerson || WithinCount(entIsObj, rEmp, rTurn, rBal) >= 2)
    && established && eutrFalse && hs4 != "4407"
}

// ---- contract ----

method TwinCompute(
  hsIsString: bool, hsRaw: string,
  entIsObj: bool, etIsString: bool, etRaw: string,
  rEmp: RawNum, rTurn: RawNum, rBal: RawNum,
  established: bool, naturalPerson: bool, eutrFalse: bool
) returns (o: Out)
  ensures o.inScope == (o.commodity != Absent)
  ensures o.commodity == (if IsCattle(hs4Of(hsIsString, hsRaw)) then Present("cattle") else if IsCocoa(hs4Of(hsIsString, hsRaw)) then Present("cocoa") else if IsCoffee(hs4Of(hsIsString, hsRaw)) then Present("coffee") else if IsOilPalm(hs4Of(hsIsString, hsRaw)) then Present("oil_palm") else if IsRubber(hs4Of(hsIsString, hsRaw)) then Present("rubber") else if IsSoya(hs4Of(hsIsString, hsRaw)) then Present("soya") else if IsWood(hs4Of(hsIsString, hsRaw)) then Present("wood") else Absent)
  ensures o.hs4Matched == (if hs4Of(hsIsString, hsRaw) == "" then Absent else Present(hs4Of(hsIsString, hsRaw)))
  ensures o.entityRole == (if !o.inScope then "out_of_scope" else if (entIsObj && etIsString && (etRaw == "operator" || etRaw == "trader")) then etRaw else "operator")
  ensures o.isMicro == (LtInt(RawVal(EffRaw(entIsObj, rEmp)), 10) && LtInt(RawVal(EffRaw(entIsObj, rTurn)), 2000000))
  ensures o.isSme == (LtInt(RawVal(EffRaw(entIsObj, rEmp)), 250) && LtInt(RawVal(EffRaw(entIsObj, rTurn)), 50000000))
  ensures o.dueDiligenceRequired == o.inScope
  ensures o.ddsFilingRequired == (o.dueDiligenceRequired && o.entityRole == "operator")
  ensures o.geoExemptionEligible == (o.isMicro && o.entityRole == "operator")
  ensures o.deadline == (if !o.inScope then Absent else Present((if DeferralEligible(entIsObj, etIsString, etRaw, rEmp, rTurn, rBal, established, naturalPerson, eutrFalse, hs4Of(hsIsString, hsRaw)) then "2027-06-30" else "2026-12-30")))
  ensures o.obligations == (if !o.inScope then ["Commodity not in EUDR Annex I scope — no EUDR obligations"] else ((if o.dueDiligenceRequired then ["Collect geolocation data for all production plots"] else []) + ["This screen does not determine DDS or simplified-declaration obligations, recordkeeping, or postal-address eligibility. Check Articles 4, 4a and 5 for the transaction."]))
{
  var hs4 := hs4Of(hsIsString, hsRaw);
  var commodity := CommodityOf(hs4);
  var inScope := commodity != Absent;
  var etIsOp := entIsObj && etIsString && etRaw == "operator";
  var etIsTr := entIsObj && etIsString && etRaw == "trader";
  var role := if !inScope then "out_of_scope" else if etIsOp || etIsTr then etRaw else "operator";
  var emp := EffRaw(entIsObj, rEmp);
  var turn := EffRaw(entIsObj, rTurn);
  var isMicro := LtInt(RawVal(emp), 10) && LtInt(RawVal(turn), 2000000);
  var isSme := LtInt(RawVal(emp), 250) && LtInt(RawVal(turn), 50000000);
  var deferral := inScope && DeferralEligible(entIsObj, etIsString, etRaw, rEmp, rTurn, rBal, established, naturalPerson, eutrFalse, hs4);
  var dl := if deferral then "2027-06-30" else "2026-12-30";
  var deadlineOut := if inScope then Present(dl) else Absent;
  var due := inScope && role != "out_of_scope";
  var dds := due && role == "operator";
  var geo := isMicro && role == "operator";
  var hs4Out := if hs4 == "" then Absent else Present(hs4);
  var obs: seq<string> :=
    if !inScope then ["Commodity not in EUDR Annex I scope — no EUDR obligations"]
    else ((if due then ["Collect geolocation data for all production plots"] else [])
      + ["This screen does not determine DDS or simplified-declaration obligations, recordkeeping, or postal-address eligibility. Check Articles 4, 4a and 5 for the transaction."]);
  o := Out(inScope, commodity, hs4Out, role, isMicro, isSme, due, dds, geo, deadlineOut, obs);
}

// Full-pipeline entry point: one call to the contract method.
method TwinComputeFull(
  hsIsString: bool, hsRaw: string,
  entIsObj: bool, etIsString: bool, etRaw: string,
  rEmp: RawNum, rTurn: RawNum, rBal: RawNum,
  established: bool, naturalPerson: bool, eutrFalse: bool
) returns (o: Out)
{
  o := TwinCompute(hsIsString, hsRaw, entIsObj, etIsString, etRaw, rEmp, rTurn, rBal, established, naturalPerson, eutrFalse);
}

// Specification consumer: asserts every postcondition of TwinCompute.
method AssertSpec(
  hsIsString: bool, hsRaw: string,
  entIsObj: bool, etIsString: bool, etRaw: string,
  rEmp: RawNum, rTurn: RawNum, rBal: RawNum,
  established: bool, naturalPerson: bool, eutrFalse: bool
)
{
  var o := TwinCompute(hsIsString, hsRaw, entIsObj, etIsString, etRaw, rEmp, rTurn, rBal, established, naturalPerson, eutrFalse);
  assert o.inScope == (o.commodity != Absent);
  assert o.commodity == (if IsCattle(hs4Of(hsIsString, hsRaw)) then Present("cattle") else if IsCocoa(hs4Of(hsIsString, hsRaw)) then Present("cocoa") else if IsCoffee(hs4Of(hsIsString, hsRaw)) then Present("coffee") else if IsOilPalm(hs4Of(hsIsString, hsRaw)) then Present("oil_palm") else if IsRubber(hs4Of(hsIsString, hsRaw)) then Present("rubber") else if IsSoya(hs4Of(hsIsString, hsRaw)) then Present("soya") else if IsWood(hs4Of(hsIsString, hsRaw)) then Present("wood") else Absent);
  assert o.hs4Matched == (if hs4Of(hsIsString, hsRaw) == "" then Absent else Present(hs4Of(hsIsString, hsRaw)));
  assert o.entityRole == (if !o.inScope then "out_of_scope" else if (entIsObj && etIsString && (etRaw == "operator" || etRaw == "trader")) then etRaw else "operator");
  assert o.isMicro == (LtInt(RawVal(EffRaw(entIsObj, rEmp)), 10) && LtInt(RawVal(EffRaw(entIsObj, rTurn)), 2000000));
  assert o.isSme == (LtInt(RawVal(EffRaw(entIsObj, rEmp)), 250) && LtInt(RawVal(EffRaw(entIsObj, rTurn)), 50000000));
  assert o.dueDiligenceRequired == o.inScope;
  assert o.ddsFilingRequired == (o.dueDiligenceRequired && o.entityRole == "operator");
  assert o.geoExemptionEligible == (o.isMicro && o.entityRole == "operator");
  assert o.deadline == (if !o.inScope then Absent else Present((if DeferralEligible(entIsObj, etIsString, etRaw, rEmp, rTurn, rBal, established, naturalPerson, eutrFalse, hs4Of(hsIsString, hsRaw)) then "2027-06-30" else "2026-12-30")));
  assert o.obligations == (if !o.inScope then ["Commodity not in EUDR Annex I scope — no EUDR obligations"] else ((if o.dueDiligenceRequired then ["Collect geolocation data for all production plots"] else []) + ["This screen does not determine DDS or simplified-declaration obligations, recordkeeping, or postal-address eligibility. Check Articles 4, 4a and 5 for the transaction."]));
}

// ---- concrete witness lemmas ----

lemma WitnessCommodityMap()
  ensures CommodityOf("4407") == Present("wood")
  ensures CommodityOf("1806") == Present("cocoa")
  ensures CommodityOf("0102") == Present("cattle")
  ensures CommodityOf("0901") == Present("coffee")
  ensures CommodityOf("1511") == Present("oil_palm")
  ensures CommodityOf("4001") == Present("rubber")
  ensures CommodityOf("4017") == Present("rubber")
  ensures CommodityOf("1201") == Present("soya")
  ensures CommodityOf("4823") == Present("wood")
  ensures CommodityOf("8471") == Absent
  ensures CommodityOf("44") == Absent
{
}

lemma WitnessHeadingCleanup()
  ensures stripDotsRec("44.07", 0) == "4407"
  ensures stripDotsRec("18.06", 0) == "1806"
  ensures hs4Of(false, "4407") == ""
{
}

lemma WitnessSizeThresholds()
  ensures Within(RawNum(true, true, "50"), 50)
  ensures !Within(RawNum(false, true, "50"), 50)
  ensures Within(RawNum(true, true, "0"), 50)
  ensures LtInt(RawVal(RawNum(true, true, "10")), 10) == false
  ensures LtInt(RawVal(RawNum(true, true, "9.5")), 10)
{
  reveal findChar();
}

lemma WitnessDeferralBranches()
  ensures DeferralEligible(true, true, "operator", RawNum(false, false, ""), RawNum(false, false, ""), RawNum(false, false, ""), true, true, true, "1806")
  ensures !DeferralEligible(true, true, "operator", RawNum(false, false, ""), RawNum(false, false, ""), RawNum(false, false, ""), true, false, true, "1806")
  ensures !DeferralEligible(true, true, "trader", RawNum(false, false, ""), RawNum(false, false, ""), RawNum(false, false, ""), true, true, true, "1806")
  ensures !DeferralEligible(true, true, "operator", RawNum(false, false, ""), RawNum(false, false, ""), RawNum(false, false, ""), true, true, true, "4407")
  ensures !DeferralEligible(true, true, "operator", RawNum(false, false, ""), RawNum(false, false, ""), RawNum(false, false, ""), false, true, true, "1806")
  ensures !DeferralEligible(true, true, "operator", RawNum(false, false, ""), RawNum(false, false, ""), RawNum(false, false, ""), true, true, false, "1806")
{
}
