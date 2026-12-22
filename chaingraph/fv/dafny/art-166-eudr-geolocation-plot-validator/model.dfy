// Target: art-166-eudr-geolocation-plot-validator
// Exact-rational twin of compute() on already-parsed values. See SPEC.md.

datatype Num = Num(ok: bool)
datatype Pt = Pt(lonOK: bool, latOK: bool)
datatype Maybe = None | Some(b: bool)
datatype Issue = BadType | LargePlot | BadLon | BadLat | PtMissing | FewPoints | RingCoord | NotClosed

function AnyInvalid(ring: seq<Pt>): bool
  decreases ring
{
  if |ring| == 0 then false else (!ring[0].lonOK || !ring[0].latOK) || AnyInvalid(ring[1..])
}

function GeoValid(t: seq<char>): bool
{
  t == "Point" || t == "Polygon" || t == "MultiPolygon"
}

function SizeMet(areaFinite: bool, area: real, t: seq<char>): bool
{
  !(areaFinite && area >= 4.0) || t == "Polygon" || t == "MultiPolygon"
}

function CoordOk(t: seq<char>, flat: seq<Num>, ring: seq<Pt>): bool
{
  if t == "Point" then (|flat| >= 2 && flat[0].ok && flat[1].ok)
  else if t == "Polygon" then (|ring| >= 4 && !AnyInvalid(ring))
  else true
}

function ClosedOut(t: seq<char>, ring: seq<Pt>, closed: bool): Maybe
{
  if t == "Polygon" && |ring| >= 2 then Some(closed) else None
}

function ValidOut(areaFinite: bool, area: real, t: seq<char>, flat: seq<Num>, ring: seq<Pt>, closed: bool): bool
{
  GeoValid(t) && SizeMet(areaFinite, area, t) && CoordOk(t, flat, ring) && ClosedOut(t, ring, closed) != Some(false)
}

function PointIssues(flat: seq<Num>): seq<Issue>
{
  if |flat| < 2 then [PtMissing]
  else (if !flat[0].ok then [BadLon] else []) + (if !flat[1].ok then [BadLat] else [])
}

function PolygonIssues(ring: seq<Pt>): seq<Issue>
{
  if |ring| < 4 then [FewPoints] else if AnyInvalid(ring) then [RingCoord] else []
}

function ClosedIssue(t: seq<char>, ring: seq<Pt>, closed: bool): seq<Issue>
{
  if t == "Polygon" && |ring| >= 2 && !closed then [NotClosed] else []
}

function IssuesOut(areaFinite: bool, area: real, t: seq<char>, flat: seq<Num>, ring: seq<Pt>, closed: bool): seq<Issue>
{
  (if !GeoValid(t) then [BadType] else []) +
  (if !SizeMet(areaFinite, area, t) then [LargePlot] else []) +
  (if t == "Point" then PointIssues(flat) else if t == "Polygon" then PolygonIssues(ring) else []) +
  ClosedIssue(t, ring, closed)
}

function OutValid(micro: bool, areaFinite: bool, area: real, t: seq<char>, flat: seq<Num>, ring: seq<Pt>, closed: bool): bool
{
  if micro then true else ValidOut(areaFinite, area, t, flat, ring, closed)
}

function OutGeoType(micro: bool, t: seq<char>): seq<char>
{
  if micro then "" else t
}

function OutSize(micro: bool, areaFinite: bool, area: real, t: seq<char>): bool
{
  if micro then true else SizeMet(areaFinite, area, t)
}

function OutCoord(micro: bool, t: seq<char>, flat: seq<Num>, ring: seq<Pt>): bool
{
  if micro then true else CoordOk(t, flat, ring)
}

function OutClosed(micro: bool, t: seq<char>, ring: seq<Pt>, closed: bool): Maybe
{
  if micro then None else ClosedOut(t, ring, closed)
}

function OutIssues(micro: bool, areaFinite: bool, area: real, t: seq<char>, flat: seq<Num>, ring: seq<Pt>, closed: bool): seq<Issue>
{
  if micro then [] else IssuesOut(areaFinite, area, t, flat, ring, closed)
}

function CfOut(micro: bool, valid: bool): seq<seq<char>>
{
  if micro then ["EUDR_GEO_ASSESSED", "EUDR_GEO_MICRO_EXEMPTION"]
  else if valid then ["EUDR_GEO_ASSESSED", "EUDR_GEO_VALID"]
  else ["EUDR_GEO_ASSESSED", "EUDR_GEO_INVALID"]
}

datatype Out = Out(
  valid: bool,
  geo_type: seq<char>,
  area_ha: real,
  size_rule_met: bool,
  coordinates_valid: bool,
  polygon_closed: Maybe,
  micro_operator_exemption: bool,
  issues: seq<Issue>,
  compliance_flags: seq<seq<char>>
)

lemma ValidImpliesSizeMet(areaFinite: bool, area: real, t: seq<char>, flat: seq<Num>, ring: seq<Pt>, closed: bool)
  requires ValidOut(areaFinite, area, t, flat, ring, closed)
  ensures SizeMet(areaFinite, area, t)
{ }

lemma PointCoordOkNeedsTwoValidAxes(flat: seq<Num>)
  requires 2 <= |flat|
  ensures CoordOk("Point", flat, []) == (flat[0].ok && flat[1].ok)
{ }

lemma LargePlotSizeRule(t: seq<char>, areaFinite: bool, area: real)
  requires areaFinite && area >= 4.0
  ensures SizeMet(areaFinite, area, t) == (t == "Polygon" || t == "MultiPolygon")
{
  if t == "Polygon" || t == "MultiPolygon" {
  } else {
  }
}

lemma ClosedOutIsSomeExactlyForPolygon(t: seq<char>, ring: seq<Pt>, closed: bool)
  requires 2 <= |ring|
  ensures (ClosedOut(t, ring, closed) == Some(closed)) == (t == "Polygon")
{
  if t == "Polygon" {
  } else {
  }
}

method TwinCompute(micro: bool, area: real, areaFinite: bool, geoType: seq<char>, flat: seq<Num>, ring: seq<Pt>, closed: bool) returns (o: Out)
  // R1/R9
  ensures o.valid == OutValid(micro, areaFinite, area, geoType, flat, ring, closed)
  // R2/R9
  ensures o.geo_type == OutGeoType(micro, geoType)
  // R9
  ensures o.area_ha == area
  // R3/R9
  ensures o.size_rule_met == OutSize(micro, areaFinite, area, geoType)
  // R4/R9
  ensures o.coordinates_valid == OutCoord(micro, geoType, flat, ring)
  // R5/R9
  ensures o.polygon_closed == OutClosed(micro, geoType, ring, closed)
  // R1
  ensures o.micro_operator_exemption == micro
  // R6/R1
  ensures o.issues == OutIssues(micro, areaFinite, area, geoType, flat, ring, closed)
  // R8
  ensures o.compliance_flags == CfOut(micro, o.valid)
{
  var tv := GeoValid(geoType);
  var size := SizeMet(areaFinite, area, geoType);
  var cv := CoordOk(geoType, flat, ring);
  var pc := ClosedOut(geoType, ring, closed);
  var valid := tv && size && cv && pc != Some(false);
  if micro {
    o := Out(true, "", area, true, true, None, true, [], CfOut(true, true));
  } else {
    o := Out(valid, geoType, area, size, cv, pc, false, IssuesOut(areaFinite, area, geoType, flat, ring, closed), CfOut(false, valid));
  }
}

method TwinPostconditionConsumer(micro: bool, area: real, areaFinite: bool, geoType: seq<char>, flat: seq<Num>, ring: seq<Pt>, closed: bool)
{
  var o := TwinCompute(micro, area, areaFinite, geoType, flat, ring, closed);
  assert o.valid == OutValid(micro, areaFinite, area, geoType, flat, ring, closed);
  assert o.geo_type == OutGeoType(micro, geoType);
  assert o.area_ha == area;
  assert o.size_rule_met == OutSize(micro, areaFinite, area, geoType);
  assert o.coordinates_valid == OutCoord(micro, geoType, flat, ring);
  assert o.polygon_closed == OutClosed(micro, geoType, ring, closed);
  assert o.micro_operator_exemption == micro;
  assert o.issues == OutIssues(micro, areaFinite, area, geoType, flat, ring, closed);
  assert o.compliance_flags == CfOut(micro, o.valid);
}

method ConcreteConsumer()
{
  var a := TwinCompute(true, 100.0, true, "Bogus", [], [], false);
  assert a.valid && a.micro_operator_exemption && a.geo_type == "" && a.issues == [];
  assert a.size_rule_met && a.coordinates_valid && a.polygon_closed == None;
  assert a.compliance_flags == ["EUDR_GEO_ASSESSED", "EUDR_GEO_MICRO_EXEMPTION"];

  var b := TwinCompute(false, 1.0, true, "Point", [Num(true), Num(true)], [], false);
  assert b.valid && b.geo_type == "Point" && b.area_ha == 1.0 && b.size_rule_met;
  assert b.coordinates_valid && b.polygon_closed == None && b.issues == [];
  assert b.compliance_flags == ["EUDR_GEO_ASSESSED", "EUDR_GEO_VALID"];

  var c := TwinCompute(false, 4.0, true, "Point", [Num(true), Num(true)], [], false);
  assert !c.valid && !c.size_rule_met && c.issues == [LargePlot];
  assert c.compliance_flags == ["EUDR_GEO_ASSESSED", "EUDR_GEO_INVALID"];

  var rg: seq<Pt> := [Pt(true, true), Pt(true, true), Pt(true, true), Pt(true, true)];
  var d := TwinCompute(false, 5.0, true, "Polygon", [], rg, true);
  assert d.valid && d.coordinates_valid && d.polygon_closed == Some(true) && d.issues == [];

  var e := TwinCompute(false, 5.0, true, "Polygon", [], rg, false);
  assert !e.valid && e.polygon_closed == Some(false) && e.issues == [NotClosed];
}

// ===========================================================================
// RAW LAYER (repair 489). Everything below is additive. It exists because
// TwinCompute takes areaFinite, flat, ring and closed as inputs that compute()
// derives from raw JSON, so a driver could not supply them without deciding
// kernel logic itself. TwinComputeRaw takes the raw JSON shapes and performs
// every coercion, range test, array fallback and finite default inside Dafny.
// ===========================================================================

// A JSON value as it reaches the kernel. JMissing is an absent key, which is
// distinct from JNull because Number(undefined) is NaN while Number(null) is 0.
datatype JVal =
  | JMissing
  | JNull
  | JBool(b: bool)
  | JNum(n: real)
  | JStr(s: seq<char>)
  | JArr(items: seq<JVal>)

// A coerced number. RNaN is every value the kernel would turn into NaN, and it
// is not equal to itself, which is exactly what the closure test relies on.
datatype RNum = RFinite(v: real) | RNaN

function IsDigit(c: char): bool
{
  '0' <= c && c <= '9'
}

function DigitVal(c: char): real
{
  if c == '0' then 0.0 else if c == '1' then 1.0 else if c == '2' then 2.0
  else if c == '3' then 3.0 else if c == '4' then 4.0 else if c == '5' then 5.0
  else if c == '6' then 6.0 else if c == '7' then 7.0 else if c == '8' then 8.0
  else 9.0
}

function IsSpace(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

// Number() trims the ends of its text argument before parsing.
function {:fuel 4} TrimLeft(s: seq<char>): seq<char>
  decreases s
{
  if |s| == 0 then s
  else if IsSpace(s[0]) then TrimLeft(s[1..])
  else s
}

function {:fuel 4} TrimRight(s: seq<char>): seq<char>
  decreases s
{
  if |s| == 0 then s
  else if IsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1])
  else s
}

function Trim(s: seq<char>): seq<char>
{
  TrimRight(TrimLeft(s))
}

// Number(text) for the decimal shapes the kernel can meet.
function {:fuel 8} ScanNum(s: seq<char>, acc: real, frac: bool, fd: real, seen: bool): RNum
  requires fd > 0.0
  decreases s
{
  if |s| == 0 then (if seen then RFinite(acc) else RNaN)
  else if IsDigit(s[0]) then
    (if frac then ScanNum(s[1..], acc + DigitVal(s[0]) / fd, true, fd * 10.0, true)
     else ScanNum(s[1..], acc * 10.0 + DigitVal(s[0]), false, 1.0, true))
  else if s[0] == '.' && !frac then ScanNum(s[1..], acc, true, 10.0, seen)
  else RNaN
}

function Negate(n: RNum): RNum
{
  match n
  case RFinite(x) => RFinite(-x)
  case RNaN => RNaN
}

function CoerceText(s: seq<char>): RNum
{
  var t := Trim(s);
  if |t| == 0 then RFinite(0.0)
  else if t[0] == '-' then Negate(ScanNum(t[1..], 0.0, false, 1.0, false))
  else if t[0] == '+' then ScanNum(t[1..], 0.0, false, 1.0, false)
  else ScanNum(t, 0.0, false, 1.0, false)
}

// An array reaches Number() as its comma joined text, so [] is 0, a single
// element is that element, and two or more elements never parse.
function ArrToNum(v: JVal): RNum
  decreases v
{
  match v
  case JNum(n) => RFinite(n)
  case JStr(s) => CoerceText(s)
  case JNull => RFinite(0.0)
  case JBool(b) => RNaN
  case JMissing => RNaN
  case JArr(items) =>
    (if |items| == 0 then RFinite(0.0)
     else if |items| == 1 then ArrToNum(items[0])
     else RNaN)
}

// Number(v): numbers, booleans and null coerce; absent keys do not; arrays follow
// the comma joined text rule above.
function CoerceNum(v: JVal): RNum
  decreases v
{
  match v
  case JNum(n) => RFinite(n)
  case JBool(b) => RFinite((if b then 1.0 else 0.0))
  case JNull => RFinite(0.0)
  case JStr(s) => CoerceText(s)
  case JMissing => RNaN
  case JArr(items) => ArrToNum(JArr(items))
}

function RFin(n: RNum): bool
{
  match n
  case RFinite(x) => true
  case RNaN => false
}

// The finite value, or the kernel's default of 0 when the value is not finite.
function RValOf(n: RNum): real
{
  match n
  case RFinite(x) => x
  case RNaN => 0.0
}

function FinNum(v: JVal): bool { RFin(CoerceNum(v)) }

function ValNum(v: JVal): real { RValOf(CoerceNum(v)) }

function LonOK(v: JVal): bool
{
  FinNum(v) && -180.0 <= ValNum(v) && ValNum(v) <= 180.0
}

function LatOK(v: JVal): bool
{
  FinNum(v) && -90.0 <= ValNum(v) && ValNum(v) <= 90.0
}

function IsArr(v: JVal): bool
{
  match v
  case JArr(items) => true
  case _ => false
}

// Array.isArray(v) ? v : []
function ArrOf(v: JVal): seq<JVal>
{
  match v
  case JArr(items) => items
  case _ => []
}

// items[i], or absent when the index is out of range.
function At(items: seq<JVal>, i: int): JVal
{
  if 0 <= i && i < |items| then items[i] else JMissing
}

// field === true
function JIsTrue(v: JVal): bool
{
  match v
  case JBool(b) => b
  case _ => false
}

// typeof field === 'string'
function JIsText(v: JVal): bool
{
  match v
  case JStr(s) => true
  case _ => false
}

function JTextOf(v: JVal): seq<char>
{
  match v
  case JStr(s) => s
  case _ => ""
}

// Number(a) === Number(b), with NaN never equal to itself.
function SameNum(a: RNum, b: RNum): bool
{
  if RFin(a) && RFin(b) then RValOf(a) == RValOf(b) else false
}

function SamePoint(a: JVal, b: JVal): bool
{
  if IsArr(a) && IsArr(b) then
    SameNum(CoerceNum(At(ArrOf(a), 0)), CoerceNum(At(ArrOf(b), 0))) &&
    SameNum(CoerceNum(At(ArrOf(a), 1)), CoerceNum(At(ArrOf(b), 1)))
  else false
}

// The Point case: coords[0] is the longitude, coords[1] the latitude.
function {:fuel 6} FlatNumsFrom(coords: seq<JVal>, j: int): seq<Num>
  decreases coords
{
  if |coords| == 0 then []
  else [Num((if j == 0 then LonOK(coords[0]) else LatOK(coords[0])))] + FlatNumsFrom(coords[1..], j + 1)
}

function FlatNums(coords: seq<JVal>): seq<Num>
{
  FlatNumsFrom(coords, 0)
}

// One ring entry. A non-array entry is Number(NaN) for both axes.
function PtAt(v: JVal): Pt
{
  if IsArr(v) then Pt(LonOK(At(ArrOf(v), 0)), LatOK(At(ArrOf(v), 1)))
  else Pt(false, false)
}

function {:fuel 6} RingPtsFrom(ring: seq<JVal>): seq<Pt>
  decreases ring
{
  if |ring| == 0 then []
  else [PtAt(ring[0])] + RingPtsFrom(ring[1..])
}

// first[0] === last[0] && first[1] === last[1] over the ring.
function ClosedFlag(ring: seq<JVal>): bool
{
  if |ring| < 2 then false else SamePoint(ring[0], ring[|ring| - 1])
}

function RMicro(v: JVal): bool { JIsTrue(v) }

function RTypeAbsent(v: JVal): bool { !JIsText(v) }

function RType(v: JVal): seq<char> { JTextOf(v) }

function RAreaFinite(v: JVal): bool { FinNum(v) }

function RArea(v: JVal): real { ValNum(v) }

function RCoords(v: JVal): seq<JVal> { ArrOf(v) }

function RFlat(v: JVal): seq<Num> { FlatNums(RCoords(v)) }

function RRingArr(v: JVal): seq<JVal> { ArrOf(At(RCoords(v), 0)) }

function RRing(v: JVal): seq<Pt> { RingPtsFrom(RRingArr(v)) }

function RClosed(v: JVal): bool { ClosedFlag(RRingArr(v)) }

method TwinComputeRaw(microVal: JVal, areaVal: JVal, typeVal: JVal, coordsVal: JVal) returns (o: Out, geoTypeAbsent: bool)
  // SPEC R1
  ensures o.valid == OutValid(RMicro(microVal), RAreaFinite(areaVal), RArea(areaVal), RType(typeVal), RFlat(coordsVal), RRing(coordsVal), RClosed(coordsVal))
  // SPEC R2
  ensures o.geo_type == OutGeoType(RMicro(microVal), RType(typeVal))
  // SPEC R3
  ensures o.area_ha == RArea(areaVal)
  // SPEC R4
  ensures o.size_rule_met == OutSize(RMicro(microVal), RAreaFinite(areaVal), RArea(areaVal), RType(typeVal))
  // SPEC R5
  ensures o.coordinates_valid == OutCoord(RMicro(microVal), RType(typeVal), RFlat(coordsVal), RRing(coordsVal))
  // SPEC R6
  ensures o.polygon_closed == OutClosed(RMicro(microVal), RType(typeVal), RRing(coordsVal), RClosed(coordsVal))
  // SPEC R7
  ensures o.micro_operator_exemption == RMicro(microVal)
  // SPEC R8
  ensures o.issues == OutIssues(RMicro(microVal), RAreaFinite(areaVal), RArea(areaVal), RType(typeVal), RFlat(coordsVal), RRing(coordsVal), RClosed(coordsVal))
  // SPEC R9
  ensures o.compliance_flags == CfOut(RMicro(microVal), o.valid)
  // SPEC R10
  ensures geoTypeAbsent == (RMicro(microVal) || RTypeAbsent(typeVal))
{
  var r := TwinCompute(RMicro(microVal), RArea(areaVal), RAreaFinite(areaVal), RType(typeVal), RFlat(coordsVal), RRing(coordsVal), RClosed(coordsVal));
  o := r;
  geoTypeAbsent := RMicro(microVal) || RTypeAbsent(typeVal);
}

method RawPostconditionConsumer(microVal: JVal, areaVal: JVal, typeVal: JVal, coordsVal: JVal)
{
  var o, abs := TwinComputeRaw(microVal, areaVal, typeVal, coordsVal);
  assert o.valid == OutValid(RMicro(microVal), RAreaFinite(areaVal), RArea(areaVal), RType(typeVal), RFlat(coordsVal), RRing(coordsVal), RClosed(coordsVal));
  assert o.geo_type == OutGeoType(RMicro(microVal), RType(typeVal));
  assert o.area_ha == RArea(areaVal);
  assert o.size_rule_met == OutSize(RMicro(microVal), RAreaFinite(areaVal), RArea(areaVal), RType(typeVal));
  assert o.coordinates_valid == OutCoord(RMicro(microVal), RType(typeVal), RFlat(coordsVal), RRing(coordsVal));
  assert o.polygon_closed == OutClosed(RMicro(microVal), RType(typeVal), RRing(coordsVal), RClosed(coordsVal));
  assert o.micro_operator_exemption == RMicro(microVal);
  assert o.issues == OutIssues(RMicro(microVal), RAreaFinite(areaVal), RArea(areaVal), RType(typeVal), RFlat(coordsVal), RRing(coordsVal), RClosed(coordsVal));
  assert o.compliance_flags == CfOut(RMicro(microVal), o.valid);
  assert abs == (RMicro(microVal) || RTypeAbsent(typeVal));
}

// The raw derivations, pinned as values. Each block states what the kernel would
// have had to compute in the driver before this repair.
method RawDerivationConsumer()
{
  // Point coordinates become the longitude and latitude flags
  var pt := JArr([JNum(10.0), JNum(20.0)]);
  assert RFlat(pt) == [Num(true), Num(true)];
  assert RFlat(JArr([JNum(181.0), JNum(20.0)])) == [Num(false), Num(true)];
  assert RFlat(JArr([JNum(10.0), JNum(95.0)])) == [Num(true), Num(false)];
  assert RFlat(JArr([JNum(10.0)])) == [Num(true)];
  assert RFlat(JArr([JMissing, JNum(20.0)])) == [Num(false), Num(true)];
  // 150 is a legal longitude but not a legal latitude, so the two axes differ
  assert RFlat(JArr([JNum(150.0), JNum(20.0)])) == [Num(true), Num(true)];
  assert RFlat(JArr([JNum(-175.0), JNum(20.0)])) == [Num(true), Num(true)];
  assert RFlat(JArr([JNum(-185.0), JNum(20.0)])) == [Num(false), Num(true)];
  assert RFlat(JMissing) == [];

  // a ring of four valid pairs
  var pz := JArr([JNum(0.0), JNum(0.0)]);
  var pa := JArr([JNum(1.0), JNum(0.0)]);
  var pb := JArr([JNum(1.0), JNum(1.0)]);
  var ring1 := JArr([pz, pa, pb, pz]);
  assert RRingArr(JArr([ring1])) == [pz, pa, pb, pz];
  assert RRing(JArr([ring1])) == [Pt(true, true), Pt(true, true), Pt(true, true), Pt(true, true)];
  assert RClosed(JArr([ring1]));

  // a two point ring is closed when its endpoints agree
  var pairRing := JArr([pz, pz]);
  assert RClosed(JArr([pairRing]));

  // the same ring with its last point moved is not closed
  var pc2 := JArr([JNum(2.0), JNum(2.0)]);
  assert !RClosed(JArr([JArr([pz, pa, pb, pc2])]));
  assert !RClosed(JArr([JArr([pz, pa, pb])]));

  // agreement on one axis only is not closure
  var lonMoved := JArr([JNum(5.0), JNum(0.0)]);
  var latMoved := JArr([JNum(0.0), JNum(5.0)]);
  assert !RClosed(JArr([JArr([pz, pa, pb, lonMoved])]));
  assert !RClosed(JArr([JArr([pz, pa, pb, latMoved])]));

  // a ring entry that is not a pair fails both axes
  var notPairs := JArr([JNum(5.0), JNum(6.0), JNum(7.0), JNum(8.0)]);
  assert RRing(JArr([notPairs])) == [Pt(false, false), Pt(false, false), Pt(false, false), Pt(false, false)];

  // a ring entry that is a pair still fails the axis that is out of range
  var farRing := JArr([JArr([JNum(200.0), JNum(20.0)]), JArr([JNum(10.0), JNum(95.0)]), pz, pz]);
  assert RRing(JArr([farRing])) == [Pt(false, true), Pt(true, false), Pt(true, true), Pt(true, true)];

  // the exterior ring is coords[0] only when coords is an array of arrays
  assert RRingArr(JMissing) == [];
  assert RRingArr(JArr([])) == [];
  assert RRingArr(JArr([JNum(5.0)])) == [];

  // the finite default and the text coercion
  assert RArea(JMissing) == 0.0;
  assert RArea(JNull) == 0.0;
  assert RArea(JBool(true)) == 1.0;
  assert RArea(JNum(4.0)) == 4.0;
  assert RArea(JStr("4")) == 4.0;
  assert RArea(JStr("1.25")) == 1.25;
  assert RArea(JStr("")) == 0.0;
  assert RArea(JStr(" 4 ")) == 4.0;
  assert RArea(JStr("\t7\n")) == 7.0;
  assert RArea(JArr([])) == 0.0;
  assert RArea(JArr([JNum(4.0)])) == 4.0;
  assert RArea(JArr([JArr([])])) == 0.0;
  assert RArea(JArr([JNum(1.0), JNum(2.0)])) == 0.0;
  assert RAreaFinite(JArr([]));
  assert RAreaFinite(JArr([JArr([])]));
  assert !RAreaFinite(JArr([JNum(1.0), JNum(2.0)]));
  assert !RAreaFinite(JArr([JBool(true)]));
  assert RArea(JStr("-2.5")) == -2.5;
  assert !RAreaFinite(JMissing);
  assert !RAreaFinite(JStr("north"));
  assert RAreaFinite(JNum(0.0));
  assert RAreaFinite(JStr(""));

  // typeof type and the strict micro read
  assert RType(JStr("Polygon")) == "Polygon";
  assert RType(JMissing) == "";
  assert RTypeAbsent(JMissing) && !RTypeAbsent(JStr(""));
  assert RMicro(JBool(true)) && !RMicro(JBool(false)) && !RMicro(JStr("true")) && !RMicro(JMissing);
}

method ConcreteRawMicroAndPoint()
{
  // micro exemption short-circuits every geometry test
  var oa, aa := TwinComputeRaw(JBool(true), JNum(100.0), JNum(7.0), JArr([]));
  assert oa.valid && oa.micro_operator_exemption && oa.geo_type == "" && aa;
  assert oa.area_ha == 100.0 && oa.size_rule_met && oa.issues == [];
  assert oa.compliance_flags == ["EUDR_GEO_ASSESSED", "EUDR_GEO_MICRO_EXEMPTION"];

  // in range Point, area 1
  var ob, ab := TwinComputeRaw(JMissing, JNum(1.0), JStr("Point"), JArr([JNum(10.0), JNum(20.0)]));
  assert ob.valid && ob.geo_type == "Point" && ob.area_ha == 1.0 && !ab;
  assert ob.coordinates_valid && ob.polygon_closed == None && ob.issues == [];

  // 150 is a legal longitude, so this Point passes both axes
  var ob2, ab2 := TwinComputeRaw(JMissing, JNum(1.0), JStr("Point"), JArr([JNum(150.0), JNum(20.0)]));
  assert ob2.valid && ob2.coordinates_valid && ob2.issues == [];

  // area exactly 4 with a Point trips the size rule
  var oc, ac := TwinComputeRaw(JMissing, JNum(4.0), JStr("Point"), JArr([JNum(10.0), JNum(20.0)]));
  assert !oc.valid && !oc.size_rule_met && oc.issues == [LargePlot];

  // longitude 181 and latitude 95 are outside their thresholds
  var od, ad := TwinComputeRaw(JMissing, JNum(1.0), JStr("Point"), JArr([JNum(181.0), JNum(20.0)]));
  assert !od.valid && od.issues == [BadLon] && !od.coordinates_valid;
  var oe, ae := TwinComputeRaw(JMissing, JNum(1.0), JStr("Point"), JArr([JNum(10.0), JNum(95.0)]));
  assert !oe.valid && oe.issues == [BadLat];

  // a Point with one coordinate is missing coordinates
  var of_, af := TwinComputeRaw(JMissing, JNum(1.0), JStr("Point"), JArr([JNum(10.0)]));
  assert !of_.valid && of_.issues == [PtMissing] && of_.polygon_closed == None;

  // absent area takes the finite default of 0, so the size rule cannot trip
  var og, ag := TwinComputeRaw(JMissing, JMissing, JStr("Point"), JArr([JNum(10.0), JNum(20.0)]));
  assert og.area_ha == 0.0 && og.size_rule_met && og.valid;

  // numeric text is coerced, so "4" is a large plot
  var oh, ah := TwinComputeRaw(JMissing, JStr("4"), JStr("Point"), JArr([JNum(10.0), JNum(20.0)]));
  assert oh.area_ha == 4.0 && !oh.size_rule_met && oh.issues == [LargePlot];
}

method ConcreteRawType()
{
  // unknown geometry type
  var oi, ai := TwinComputeRaw(JMissing, JNum(1.0), JStr("LineString"), JArr([]));
  assert !oi.valid && oi.issues == [BadType] && !ai && oi.geo_type == "LineString";

  // a non-string type is absent, an empty string type is present and empty
  var oj, aj := TwinComputeRaw(JMissing, JNum(1.0), JNum(3.0), JArr([]));
  assert !oj.valid && aj && oj.geo_type == "" && oj.issues == [BadType];
  var ok, ak := TwinComputeRaw(JMissing, JNum(1.0), JStr(""), JArr([]));
  assert !ak && ok.geo_type == "" && ok.issues == [BadType];

  // MultiPolygon over 4 ha passes the size rule
  var ol, al := TwinComputeRaw(JMissing, JNum(9.0), JStr("MultiPolygon"), JArr([]));
  assert ol.valid && ol.size_rule_met && ol.polygon_closed == None && ol.issues == [];
}

method ConcreteRawPolygon()
{
  var pz := JArr([JNum(0.0), JNum(0.0)]);
  var pa := JArr([JNum(1.0), JNum(0.0)]);
  var pb := JArr([JNum(1.0), JNum(1.0)]);
  var pc2 := JArr([JNum(2.0), JNum(2.0)]);

  // a closed ring of four points at area 5
  var ring1 := JArr([pz, pa, pb, pz]);
  var c1 := JArr([ring1]);
  assert RRing(c1) == [Pt(true, true), Pt(true, true), Pt(true, true), Pt(true, true)];
  assert RClosed(c1);
  var om, am := TwinComputeRaw(JMissing, JNum(5.0), JStr("Polygon"), c1);
  assert om.polygon_closed == Some(true) && !om.micro_operator_exemption;

  // the same ring with its last point moved reports an open polygon
  var ring2 := JArr([pz, pa, pb, pc2]);
  var c2 := JArr([ring2]);
  assert RRing(c2) == [Pt(true, true), Pt(true, true), Pt(true, true), Pt(true, true)];
  assert !RClosed(c2);
  var on, an := TwinComputeRaw(JMissing, JNum(5.0), JStr("Polygon"), c2);
  assert !on.valid && on.polygon_closed == Some(false);

  // three points: too few, and still closed, so closure is not the complaint
  var ring3 := JArr([pz, pa, pz]);
  var c3 := JArr([ring3]);
  assert RRing(c3) == [Pt(true, true), Pt(true, true), Pt(true, true)];
  assert RClosed(c3);
  var oq, aq := TwinComputeRaw(JMissing, JNum(5.0), JStr("Polygon"), c3);
  assert !oq.valid && oq.polygon_closed == Some(true) && oq.issues == [FewPoints];
}
