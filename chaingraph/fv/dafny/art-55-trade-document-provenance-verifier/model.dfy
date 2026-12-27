// Trade document provenance and consistency verifier model over exact rationals.
// Models compute(pp) output_payload fields including cross-document field consistency,
// quantity * unit_price amount checks, invoicing deviation, phantom shipment detection,
// JavaScript whitespace trimming, and fixed note text.

datatype ExtNum =
  | ENFinite(v: real)
  | ENPosInf
  | ENNegInf
  | ENNaN

datatype NumInput =
  | NFinite(v: real)
  | NPosInf
  | NNegInf
  | NNaN
  | NMissing
  | NNull

datatype StrInput =
  | SStr(s: seq<char>)
  | SMissing
  | SNull

datatype OptExtNum =
  | NoExt
  | SomeExt(e: ExtNum)

datatype OptStr =
  | NoStr
  | SomeStr(s: seq<char>)

datatype RawDoc = RawDoc(
  doc_type: StrInput,
  party_seller: StrInput,
  party_buyer: StrInput,
  goods_desc: StrInput,
  currency: StrInput,
  incoterm: StrInput,
  quantity: NumInput,
  unit_price: NumInput,
  total_amount: NumInput
)

datatype MismatchDetail =
  | DetailText(s: seq<char>)
  | DetailAmount(docTypeStr: seq<char>, qty: ExtNum, price: ExtNum, prod: ExtNum, total: ExtNum)

datatype Mismatch = Mismatch(
  field: seq<char>,
  docs: seq<StrInput>,
  detail: MismatchDetail
)

datatype Out = Out(
  consistency_verdict: seq<char>,
  mismatches: seq<Mismatch>,
  tbml_flags: seq<seq<char>>,
  invoicing_deviation_pct: OptExtNum,
  merkle_root: OptStr,
  doc_count: int,
  note: seq<char>
)

const NOTE_TEXT: seq<char> := "Cross-document consistency and TBML red-flag screen per FATF TBML typologies and ICC DSI KTDDE field model. Merkle root anchors the document set. Educational screen — not a SAR determination."

function AbsReal(x: real): real
{
  if x >= 0.0 then x else -x
}

function Round1(v: real): real
{
  ((v * 10.0 + 0.5).Floor as real) / 10.0
}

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

function SafeTrim(x: StrInput): seq<char>
{
  match x {
    case SStr(s) => JsTrim(s)
    case _ => ""
  }
}

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then ((c as int) + 32) as char else c
}

function {:opaque} ToLowerAscii(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else [LowerChar(s[0])] + ToLowerAscii(s[1..])
}

function DocTypeDisplay(x: StrInput): seq<char>
{
  match x {
    case SStr(s) => s
    case SMissing => "undefined"
    case SNull => "null"
  }
}

function NullishZeroNum(x: NumInput): ExtNum
{
  match x {
    case NFinite(v) => ENFinite(v)
    case NPosInf => ENPosInf
    case NNegInf => ENNegInf
    case NNaN => ENNaN
    case NMissing => ENFinite(0.0)
    case NNull => ENFinite(0.0)
  }
}

function ExtMul(a: ExtNum, b: ExtNum): ExtNum
{
  match a {
    case ENNaN => ENNaN
    case ENPosInf => (match b {
      case ENNaN => ENNaN
      case ENPosInf => ENPosInf
      case ENNegInf => ENNegInf
      case ENFinite(y) => if y > 0.0 then ENPosInf else if y < 0.0 then ENNegInf else ENNaN
    })
    case ENNegInf => (match b {
      case ENNaN => ENNaN
      case ENPosInf => ENNegInf
      case ENNegInf => ENPosInf
      case ENFinite(y) => if y > 0.0 then ENNegInf else if y < 0.0 then ENPosInf else ENNaN
    })
    case ENFinite(x) => (match b {
      case ENNaN => ENNaN
      case ENPosInf => if x > 0.0 then ENPosInf else if x < 0.0 then ENNegInf else ENNaN
      case ENNegInf => if x > 0.0 then ENNegInf else if x < 0.0 then ENPosInf else ENNaN
      case ENFinite(y) => ENFinite(x * y)
    })
  }
}

function ExtSub(a: ExtNum, b: ExtNum): ExtNum
{
  match a {
    case ENNaN => ENNaN
    case ENPosInf => (match b {
      case ENNaN => ENNaN
      case ENPosInf => ENNaN
      case _ => ENPosInf
    })
    case ENNegInf => (match b {
      case ENNaN => ENNaN
      case ENNegInf => ENNaN
      case _ => ENNegInf
    })
    case ENFinite(x) => (match b {
      case ENNaN => ENNaN
      case ENPosInf => ENNegInf
      case ENNegInf => ENPosInf
      case ENFinite(y) => ENFinite(x - y)
    })
  }
}

function ExtAbsGtTol(a: ExtNum, tol: real): bool
{
  match a {
    case ENNaN => false
    case ENPosInf => true
    case ENNegInf => true
    case ENFinite(x) => AbsReal(x) > tol
  }
}

function ExtPos(a: ExtNum): bool
{
  match a {
    case ENFinite(x) => x > 0.0
    case ENPosInf => true
    case _ => false
  }
}

function UniqueNonEmpty(xs: seq<seq<char>>, seen: set<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then []
  else if xs[0] == "" || xs[0] in seen then UniqueNonEmpty(xs[1..], seen)
  else [xs[0]] + UniqueNonEmpty(xs[1..], seen + {xs[0]})
}

function JoinPipeSpaces(xs: seq<seq<char>>): seq<char>
  decreases |xs|
{
  if |xs| == 0 then ""
  else if |xs| == 1 then xs[0]
  else xs[0] + " | " + JoinPipeSpaces(xs[1..])
}

function FieldVal(d: RawDoc, field: seq<char>): seq<char>
{
  if field == "party_seller" then SafeTrim(d.party_seller)
  else if field == "party_buyer" then SafeTrim(d.party_buyer)
  else if field == "goods_desc" then SafeTrim(d.goods_desc)
  else if field == "currency" then SafeTrim(d.currency)
  else SafeTrim(d.incoterm)
}

function CollectField(docs: seq<RawDoc>, field: seq<char>): seq<seq<char>>
  decreases |docs|
{
  if |docs| == 0 then []
  else [FieldVal(docs[0], field)] + CollectField(docs[1..], field)
}

function AllDocTypes(docs: seq<RawDoc>): seq<StrInput>
  decreases |docs|
{
  if |docs| == 0 then []
  else [docs[0].doc_type] + AllDocTypes(docs[1..])
}

function FieldMismatchFor(docs: seq<RawDoc>, field: seq<char>): seq<Mismatch>
{
  var uniq := UniqueNonEmpty(CollectField(docs, field), {});
  if |uniq| > 1 then
    [Mismatch(field, AllDocTypes(docs), DetailText(field + " differs across documents: " + JoinPipeSpaces(uniq)))]
  else []
}

function AmountMismatches(docs: seq<RawDoc>): seq<Mismatch>
  decreases |docs|
{
  if |docs| == 0 then []
  else
    var d := docs[0];
    var q := NullishZeroNum(d.quantity);
    var p := NullishZeroNum(d.unit_price);
    var t := NullishZeroNum(d.total_amount);
    var prod := ExtMul(q, p);
    var cur := if ExtPos(q) && ExtPos(p) && ExtAbsGtTol(ExtSub(prod, t), 0.01) then
      [Mismatch("total_amount", [d.doc_type], DetailAmount(DocTypeDisplay(d.doc_type), q, p, prod, t))]
    else [];
    cur + AmountMismatches(docs[1..])
}

function {:opaque} ExpectedMismatches(docs: seq<RawDoc>): seq<Mismatch>
{
  FieldMismatchFor(docs, "party_seller")
  + FieldMismatchFor(docs, "party_buyer")
  + FieldMismatchFor(docs, "goods_desc")
  + FieldMismatchFor(docs, "currency")
  + FieldMismatchFor(docs, "incoterm")
  + AmountMismatches(docs)
}

function FirstPosUnitPrice(docs: seq<RawDoc>): OptExtNum
  decreases |docs|
{
  if |docs| == 0 then NoExt
  else
    var p := NullishZeroNum(docs[0].unit_price);
    if ExtPos(p) then SomeExt(p)
    else FirstPosUnitPrice(docs[1..])
}

function RefPricePos(x: NumInput): OptExtNum
{
  match x {
    case NFinite(v) => if v > 0.0 then SomeExt(ENFinite(v)) else NoExt
    case NPosInf => SomeExt(ENPosInf)
    case _ => NoExt
  }
}

function CalcDeviation(up: ExtNum, rp: ExtNum): ExtNum
{
  match up {
    case ENPosInf => (match rp {
      case ENFinite(_) => ENPosInf
      case _ => ENNaN
    })
    case ENFinite(u) => (match rp {
      case ENFinite(r) => if r > 0.0 then ENFinite(Round1((AbsReal(u - r) / r) * 100.0)) else ENNaN
      case _ => ENNaN
    })
    case _ => ENNaN
  }
}

function ExtGt20(e: ExtNum): bool
{
  match e {
    case ENFinite(v) => v > 20.0
    case ENPosInf => true
    case _ => false
  }
}

function ExtGtExt(a: ExtNum, b: ExtNum): bool
{
  match a {
    case ENPosInf => b.ENFinite?
    case ENFinite(x) => b.ENFinite? && x > b.v
    case _ => false
  }
}

function {:opaque} ExpectedDeviation(docs: seq<RawDoc>, refIn: NumInput): OptExtNum
{
  var rp := RefPricePos(refIn);
  var up := FirstPosUnitPrice(docs);
  if rp.SomeExt? && up.SomeExt? then SomeExt(CalcDeviation(up.e, rp.e))
  else NoExt
}

function GoodsKeys(docs: seq<RawDoc>, seen: set<seq<char>>): seq<seq<char>>
  decreases |docs|
{
  if |docs| == 0 then []
  else
    var gk := ToLowerAscii(SafeTrim(docs[0].goods_desc));
    if gk == "" || gk in seen then GoodsKeys(docs[1..], seen)
    else [gk] + GoodsKeys(docs[1..], seen + {gk})
}

function GroupPosPrices(docs: seq<RawDoc>, gk: seq<char>): seq<real>
  decreases |docs|
{
  if |docs| == 0 then []
  else
    var k := ToLowerAscii(SafeTrim(docs[0].goods_desc));
    var p := NullishZeroNum(docs[0].unit_price);
    if k == gk && p.ENFinite? && p.v > 0.0 then [p.v] + GroupPosPrices(docs[1..], gk)
    else GroupPosPrices(docs[1..], gk)
}

function SeqMin(xs: seq<real>): real
  requires |xs| > 0
  decreases |xs|
{
  if |xs| == 1 then xs[0]
  else
    var t := SeqMin(xs[1..]);
    if xs[0] < t then xs[0] else t
}

function SeqMax(xs: seq<real>): real
  requires |xs| > 0
  decreases |xs|
{
  if |xs| == 1 then xs[0]
  else
    var t := SeqMax(xs[1..]);
    if xs[0] > t then xs[0] else t
}

function HasFlag(flags: seq<seq<char>>, f: seq<char>): bool
  decreases |flags|
{
  if |flags| == 0 then false
  else if flags[0] == f then true
  else HasFlag(flags[1..], f)
}

function AppendPhantomFlags(docs: seq<RawDoc>, gks: seq<seq<char>>, acc: seq<seq<char>>): seq<seq<char>>
  decreases |gks|
{
  if |gks| == 0 then acc
  else
    var ps := GroupPosPrices(docs, gks[0]);
    if |ps| >= 2 then
      var mn := SeqMin(ps);
      var mx := SeqMax(ps);
      if mn > 0.0 && (mx - mn) / mn > 0.10 then
        var next1 := acc + ["PHANTOM_SHIPMENT_SUSPECTED"];
        var next2 := if HasFlag(next1, "TBML_RED_FLAG") then next1 else next1 + ["TBML_RED_FLAG"];
        AppendPhantomFlags(docs, gks[1..], next2)
      else
        AppendPhantomFlags(docs, gks[1..], acc)
    else
      AppendPhantomFlags(docs, gks[1..], acc)
}

function {:opaque} ExpectedTbmlFlags(docs: seq<RawDoc>, refIn: NumInput): seq<seq<char>>
{
  var rp := RefPricePos(refIn);
  var up := FirstPosUnitPrice(docs);
  var initFlags := if rp.SomeExt? && up.SomeExt? && ExtGt20(CalcDeviation(up.e, rp.e)) then
    [(if ExtGtExt(up.e, rp.e) then "OVER_INVOICING_SUSPECTED" else "UNDER_INVOICING_SUSPECTED"), "TBML_RED_FLAG"]
  else [];
  AppendPhantomFlags(docs, GoodsKeys(docs, {}), initFlags)
}

method TwinCompute(
  documents: seq<RawDoc>,
  reference_market_price_in: NumInput
) returns (o: Out)
  ensures o.doc_count == |documents|
  ensures o.mismatches == ExpectedMismatches(documents)
  ensures o.consistency_verdict == (if |o.mismatches| == 0 then "consistent" else "inconsistent")
  ensures o.invoicing_deviation_pct == ExpectedDeviation(documents, reference_market_price_in)
  ensures o.tbml_flags == ExpectedTbmlFlags(documents, reference_market_price_in)
  ensures o.merkle_root == NoStr
  ensures o.note == NOTE_TEXT
{
  var m0 := FieldMismatchFor(documents, "party_seller");
  var m1 := FieldMismatchFor(documents, "party_buyer");
  var m2 := FieldMismatchFor(documents, "goods_desc");
  var m3 := FieldMismatchFor(documents, "currency");
  var m4 := FieldMismatchFor(documents, "incoterm");
  var m5 := AmountMismatches(documents);
  var mismatches := m0 + m1 + m2 + m3 + m4 + m5;
  assert mismatches == ExpectedMismatches(documents) by { reveal ExpectedMismatches; }

  var rp := RefPricePos(reference_market_price_in);
  var up := FirstPosUnitPrice(documents);
  var dev := NoExt;
  var flags: seq<seq<char>> := [];
  if rp.SomeExt? && up.SomeExt? {
    var d := CalcDeviation(up.e, rp.e);
    dev := SomeExt(d);
    if ExtGt20(d) {
      var dir := if ExtGtExt(up.e, rp.e) then "OVER_INVOICING_SUSPECTED" else "UNDER_INVOICING_SUSPECTED";
      flags := [dir, "TBML_RED_FLAG"];
    }
  }
  assert dev == ExpectedDeviation(documents, reference_market_price_in) by { reveal ExpectedDeviation; }

  flags := AppendPhantomFlags(documents, GoodsKeys(documents, {}), flags);
  assert flags == ExpectedTbmlFlags(documents, reference_market_price_in) by { reveal ExpectedTbmlFlags; }

  var verdict := if |mismatches| == 0 then "consistent" else "inconsistent";
  o := Out(verdict, mismatches, flags, dev, NoStr, |documents|, NOTE_TEXT);
}

method TwinComputeFull(
  documents: seq<RawDoc>,
  reference_market_price_in: NumInput
) returns (o: Out)
{
  o := TwinCompute(documents, reference_market_price_in);
}

method AssertSpec(
  documents: seq<RawDoc>,
  reference_market_price_in: NumInput
)
{
  var o := TwinCompute(documents, reference_market_price_in);
  assert o.doc_count == |documents|;
  assert o.mismatches == ExpectedMismatches(documents);
  assert o.consistency_verdict == (if |o.mismatches| == 0 then "consistent" else "inconsistent");
  assert o.invoicing_deviation_pct == ExpectedDeviation(documents, reference_market_price_in);
  assert o.tbml_flags == ExpectedTbmlFlags(documents, reference_market_price_in);
  assert o.merkle_root == NoStr;
  assert o.note == NOTE_TEXT;
}

lemma WitnessDefaultEmpty()
  ensures ExpectedMismatches([]) == []
  ensures ExpectedDeviation([], NNull) == NoExt
  ensures ExpectedTbmlFlags([], NNull) == []
{
  reveal ExpectedMismatches, ExpectedDeviation, ExpectedTbmlFlags;
}

lemma WitnessOverInvoicing()
  ensures var d := RawDoc(SStr("invoice"), SStr("S1"), SStr("B1"), SStr("Steel"), SStr("USD"), SStr("FOB"), NFinite(10.0), NFinite(150.0), NFinite(1500.0));
          ExpectedDeviation([d], NFinite(100.0)) == SomeExt(ENFinite(50.0)) &&
          ExpectedTbmlFlags([d], NFinite(100.0)) == ["OVER_INVOICING_SUSPECTED", "TBML_RED_FLAG"]
{
  reveal ExpectedDeviation, ExpectedTbmlFlags, JsTrim, ToLowerAscii;
  assert (50.0 * 10.0 + 0.5).Floor == 500;
}
