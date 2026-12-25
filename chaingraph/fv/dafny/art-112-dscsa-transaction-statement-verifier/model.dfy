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

// DSCSA T3 transaction data verification: required elements, SGTIN form and
// EPCIS event type.
predicate Digit(c: int) { 48 <= c <= 57 }

// Exactly one dot, fourteen digits before it and a non-empty serial after it.
predicate SgtinValid(s: seq<int>)
{
  |s| >= 16 && s[14] == 46 && (forall i | 0 <= i < 14 :: Digit(s[i])) && (forall i | 15 <= i < |s| :: s[i] != 46)
}

predicate IdentifierValid(v: J) { v.JStr? && SgtinValid(v.s) }

predicate EpcisKnown(t: seq<int>)
{
  t == U("commissioning") || t == U("shipping") || t == U("receiving") || t == U("aggregation") || t == U("disaggregation")
}

function EpcisMap(v: J): seq<int>
{
  if v.JStr? && EpcisKnown(v.s) then v.s else U("UNKNOWN")
}

function MissingList(ti: bool, th: bool, ts: bool, lot: bool, expiry: bool, seller: bool, buyer: bool, idValid: bool): seq<seq<char>>
{
  (if ti then ["TRANSACTION_INFORMATION"] else []) + (if th then ["TRANSACTION_HISTORY"] else []) +
  (if ts then ["TRANSACTION_STATEMENT"] else []) + (if lot then ["LOT"] else []) +
  (if expiry then ["EXPIRY"] else []) + (if seller then ["GLN_SELLER"] else []) +
  (if buyer then ["GLN_BUYER"] else []) + (if !idValid then ["VALID_SGTIN"] else [])
}

datatype RawIn = RawIn(id: J, lot: J, expiry: J, ti: J, th: J, ts: J, seller: J, buyer: J, event: J, date: J)

datatype Out = Out(
  t3_complete: bool,
  identifier_valid: bool,
  epcis_event: seq<int>,
  missing_elements: seq<seq<char>>,
  transaction_date: J
)

predicate StrictT3(r: RawIn) { r.ti == JBool(true) && r.th == JBool(true) && r.ts == JBool(true) }

function Echo(v: J): J { if v.JUndef? then JNull else v }

function MissingOf(r: RawIn): seq<seq<char>>
{
  MissingList(!Truthy(r.ti), !Truthy(r.th), !Truthy(r.ts), !Truthy(r.lot), !Truthy(r.expiry), !Truthy(r.seller), !Truthy(r.buyer), IdentifierValid(r.id))
}

lemma EpcisLiterals()
  ensures EpcisKnown(U("commissioning")) && EpcisKnown(U("shipping")) && EpcisKnown(U("receiving"))
  ensures EpcisKnown(U("aggregation")) && EpcisKnown(U("disaggregation"))
  ensures !EpcisKnown(U("SHIPPING")) && !EpcisKnown([]) && !EpcisKnown(U("unknown_event"))
{
  assert U("SHIPPING")[0] == 83;
  assert U("unknown_event")[1] == 110;
  assert U("commissioning")[0] == 99 && U("shipping")[0] == 115 && U("receiving")[0] == 114 && U("aggregation")[0] == 97 && U("disaggregation")[0] == 100;
  assert U("unknown_event")[0] == 117;
}

lemma EpcisMapKnown(v: J)
  requires v.JStr?
  ensures EpcisMap(v) == v.s || EpcisMap(v) == U("UNKNOWN")
  ensures EpcisKnown(EpcisMap(v)) || EpcisMap(v) == U("UNKNOWN")
{
}

lemma EpcisMapIsKnownOrUnknown(v: J)
  ensures EpcisKnown(EpcisMap(v)) || EpcisMap(v) == U("UNKNOWN")
{
}

lemma MissingListLength(ti: bool, th: bool, ts: bool, lot: bool, expiry: bool, seller: bool, buyer: bool, idValid: bool)
  ensures |MissingList(ti, th, ts, lot, expiry, seller, buyer, idValid)| <= 8
{
}

lemma MissingListEmptyImpliesAll(ti: bool, th: bool, ts: bool, lot: bool, expiry: bool, seller: bool, buyer: bool, idValid: bool)
  requires MissingList(ti, th, ts, lot, expiry, seller, buyer, idValid) == []
  ensures !ti && !th && !ts && !lot && !expiry && !seller && !buyer && idValid
{
}

lemma SgtinValidImpliesLen(s: seq<int>)
  ensures SgtinValid(s) ==> |s| >= 16
{
}

method TwinCompute(r: RawIn) returns (o: Out)
  ensures o.t3_complete == StrictT3(r)
  ensures o.identifier_valid == IdentifierValid(r.id)
  ensures o.epcis_event == EpcisMap(r.event)
  ensures o.missing_elements == MissingOf(r)
  ensures o.transaction_date == Echo(r.date)
  ensures o.t3_complete ==> |o.missing_elements| <= 5
{
  var t3 := StrictT3(r);
  var missing := MissingOf(r);
  o := Out(t3, IdentifierValid(r.id), EpcisMap(r.event), missing, Echo(r.date));
}

method TwinComputeFull(r: RawIn) returns (o: Out)
{
  o := TwinCompute(r);
}

method AssertSpec(r: RawIn)
{
  var o := TwinCompute(r);
  assert o.t3_complete == StrictT3(r);
  assert o.identifier_valid == IdentifierValid(r.id);
  assert o.epcis_event == EpcisMap(r.event);
  assert o.missing_elements == MissingOf(r);
  assert o.transaction_date == Echo(r.date);
  assert o.t3_complete ==> |o.missing_elements| <= 5;
}
