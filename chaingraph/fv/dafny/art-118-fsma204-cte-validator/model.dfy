// Input values arrive tagged by JavaScript type; strings are UTF-16 code units.
datatype J = JUndef | JNull | JBool(b: bool) | JNum(txt: seq<int>, h: int) | JStr(s: seq<int>) | JArr(h: int) | JObj(h: int)

function U(t: string): seq<int>
{
  seq(|t|, i requires 0 <= i < |t| => t[i] as int)
}

predicate Truthy(v: J)
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(t, _) => t != U("0") && t != U("NaN")
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

// The === operator: values by content, objects by reference, NaN never equal.
predicate StrictEq(a: J, b: J)
{
  match a
  case JNum(t, _) => b.JNum? && b.txt == t && t != U("NaN")
  case JArr(h) => b.JArr? && b.h == h
  case JObj(h) => b.JObj? && b.h == h
  case _ => a == b
}

// FSMA 204 critical tracking event validation: required key data elements per
// event type.

// Field order of the values read from kdes.
const Names: seq<seq<char>> := ["traceability_lot_code", "location_description", "harvest_date", "reference_document", "cooling_date", "quantity", "packing_date", "product_description", "ship_to_location", "ship_date", "receive_location", "receive_date", "new_traceability_lot_code", "input_traceability_lot_codes", "transformation_date"]

datatype Out = Out(
  outOfDomain: bool,
  cte_type: J,
  cte_valid: bool,
  missing_kdes: seq<seq<char>>,
  ftl_food: J
)

function RequiredFor(cte: J): seq<nat>
{
  if !cte.JStr? then []
  else if cte.s == U("harvesting") then [0, 1, 2, 3]
  else if cte.s == U("cooling") then [0, 1, 4, 5]
  else if cte.s == U("initial_packing") then [0, 1, 6, 5, 7]
  else if cte.s == U("shipping") then [0, 8, 9, 5, 3]
  else if cte.s == U("receiving") then [0, 10, 11, 5, 3]
  else if cte.s == U("transformation") then [12, 13, 1, 14, 5]
  else []
}

// Names every object inherits; the event table answers them with a non-list.
predicate InheritedName(s: seq<int>)
{
  s == U("constructor") || s == U("toString") || s == U("toLocaleString") || s == U("valueOf") ||
  s == U("hasOwnProperty") || s == U("isPrototypeOf") || s == U("propertyIsEnumerable") || s == U("__proto__") ||
  s == U("__defineGetter__") || s == U("__defineSetter__") || s == U("__lookupGetter__") || s == U("__lookupSetter__")
}

predicate Blank(v: J) { v.JUndef? || v.JNull? || v == JStr([]) }

predicate OutOfDomain(cte: J, kdes: J)
{
  cte.JArr? || cte.JObj? || (cte.JStr? && InheritedName(cte.s)) || (kdes.JNull? && |RequiredFor(cte)| > 0)
}

function MissingFrom(req: seq<nat>, vals: seq<J>): seq<seq<char>>
  requires forall i | 0 <= i < |req| :: req[i] < 15
  requires |vals| == 15
{
  if |req| == 0 then []
  else (if Blank(vals[req[0]]) then [Names[req[0]]] else []) + MissingFrom(req[1..], vals)
}

lemma MissingFromLen(req: seq<nat>, vals: seq<J>)
  requires forall i | 0 <= i < |req| :: req[i] < 15
  requires |vals| == 15
  ensures |MissingFrom(req, vals)| <= |req|
{
}

function Echo(v: J): J { if v.JUndef? then JNull else v }

method TwinCompute(cte: J, kdes: J, vals: seq<J>, ftl: J) returns (o: Out)
  requires |vals| == 15
  ensures o.outOfDomain == OutOfDomain(cte, kdes)
  ensures o.cte_type == cte
  ensures o.ftl_food == Echo(ftl)
  ensures o.missing_kdes == MissingFrom(RequiredFor(cte), vals)
  ensures o.cte_valid == (|RequiredFor(cte)| > 0 && o.missing_kdes == [])
  ensures |o.missing_kdes| <= |RequiredFor(cte)|
{
  var req := RequiredFor(cte);
  var missing := MissingFrom(req, vals);
  MissingFromLen(req, vals);
  o := Out(OutOfDomain(cte, kdes), cte, |req| > 0 && |missing| == 0, missing, Echo(ftl));
}

method TwinComputeFull(cte: J, kdes: J, vals: seq<J>, ftl: J) returns (o: Out)
  requires |vals| == 15
{
  o := TwinCompute(cte, kdes, vals, ftl);
}

method AssertSpec(cte: J, kdes: J, vals: seq<J>, ftl: J)
  requires |vals| == 15
{
  var o := TwinCompute(cte, kdes, vals, ftl);
  assert o.outOfDomain == OutOfDomain(cte, kdes);
  assert o.cte_type == cte;
  assert o.ftl_food == Echo(ftl);
  assert o.missing_kdes == MissingFrom(RequiredFor(cte), vals);
  assert o.cte_valid == (|RequiredFor(cte)| > 0 && o.missing_kdes == []);
  assert |o.missing_kdes| <= |RequiredFor(cte)|;
}

lemma MissingForLen(cte: J, vals: seq<J>)
  requires |vals| == 15
  ensures forall i | 0 <= i < |RequiredFor(cte)| :: RequiredFor(cte)[i] < 15
  ensures |MissingFrom(RequiredFor(cte), vals)| <= |RequiredFor(cte)|
{
  MissingFromLen(RequiredFor(cte), vals);
}
