// Model of the tool's output_payload for the EUDR due diligence statement
// field validator. Raw inputs arrive as a tagged JSON tree; every default,
// type test, trim, pattern check, Number() coercion, missing-field list and
// echoed value is decided here. Only output_payload is modelled; the
// compliance flag list is outside it.

datatype JVal =
  JUndef
  | JNull
  | JBool(b: bool)
  | JNum(text: seq<char>)
  | JStr(s: seq<char>)
  | JArr(items: seq<JVal>)
  | JObj(fields: seq<JField>)
  | JExotic

datatype JField = JField(key: seq<char>, value: JVal)

datatype Num = NumNo | NumGood(v: real)
datatype OptStr = NoStr | SomeStr(text: seq<char>)

datatype Out = Out(
  conformant: bool,
  fields_checked: int,
  fields_passed: int,
  missing_fields: seq<seq<char>>,
  quantity: real,
  country_of_production: OptStr,
  micro_operator_exemption: bool,
  outOfDomain: bool
)

function FieldIn(fields: seq<JField>, key: seq<char>): JVal
  decreases |fields|
{
  if |fields| == 0 then JUndef
  else if fields[0].key == key then fields[0].value
  else FieldIn(fields[1..], key)
}

function {:opaque} Field(j: JVal, key: seq<char>): JVal
{
  match j
  case JObj(fields) => FieldIn(fields, key)
  case _ => JUndef
}

function {:opaque} DdsRaw(pp: JVal): JVal
{
  Field(pp, "dds")
}

function {:opaque} Dds(pp: JVal): JVal
{
  var r := DdsRaw(pp);
  if r == JUndef then JObj([]) else r
}

function HasExotic(j: JVal): bool
  decreases j
{
  match j
  case JExotic => true
  case JArr(items) => exists i :: 0 <= i < |items| && HasExotic(items[i])
  case JObj(fields) => exists i :: 0 <= i < |fields| && HasExotic(fields[i].value)
  case _ => false
}

// ---- JavaScript string primitives ---------------------------------------

function IsDigit(c: char): bool
{
  '0' <= c && c <= '9'
}

function IsUpper(c: char): bool
{
  'A' <= c && c <= 'Z'
}

function IsUpperAlnum(c: char): bool
{
  IsUpper(c) || IsDigit(c)
}

function IsJsSpace(c: char): bool
{
  var u := c as int;
  (9 <= u && u <= 13) || u == 32 || u == 160 || u == 5760 ||
  (8192 <= u && u <= 8202) || u == 8232 || u == 8233 || u == 8239 ||
  u == 8287 || u == 12288 || u == 65279
}

function SkipStart(s: seq<char>, i: nat): nat
  requires i <= |s|
  ensures i <= SkipStart(s, i) <= |s|
  decreases |s| - i
{
  if i < |s| && IsJsSpace(s[i]) then SkipStart(s, i + 1) else i
}

function SkipEnd(s: seq<char>, lo: nat, j: nat): nat
  requires lo <= j <= |s|
  ensures lo <= SkipEnd(s, lo, j) <= j
  decreases j - lo
{
  if j > lo && IsJsSpace(s[j - 1]) then SkipEnd(s, lo, j - 1) else j
}

function {:opaque} Trim(s: seq<char>): seq<char>
{
  var lo := SkipStart(s, 0);
  s[lo..SkipEnd(s, lo, |s|)]
}

function AllDigits(s: seq<char>, i: nat): bool
  requires i <= |s|
  decreases |s| - i
{
  if i >= |s| then true else IsDigit(s[i]) && AllDigits(s, i + 1)
}

function AllUpperAlnum(s: seq<char>, i: nat): bool
  requires i <= |s|
  decreases |s| - i
{
  if i >= |s| then true else IsUpperAlnum(s[i]) && AllUpperAlnum(s, i + 1)
}

// ---- JavaScript Number() over the tagged values --------------------------

function Pow2(n: nat): int
  decreases n
  ensures Pow2(n) > 0
{
  if n == 0 then 1 else 2 * Pow2(n - 1)
}

function Pow10Real(n: nat): real
  decreases n
  ensures Pow10Real(n) > 0.0
{
  if n == 0 then 1.0 else 10.0 * Pow10Real(n - 1)
}

function OverflowReal(): real
{
  (Pow2(1024) - Pow2(970)) as real
}

function UnderflowReal(): real
{
  1.0 / (Pow2(1075) as real)
}

function Pow10Signed(e: int): real
{
  if e >= 0 then Pow10Real(e as nat) else 1.0 / Pow10Real((0 - e) as nat)
}

function FindChar(s: seq<char>, c: char, i: nat): nat
  requires i <= |s|
  ensures i <= FindChar(s, c, i) <= |s|
  decreases |s| - i
{
  if i >= |s| then |s|
  else if s[i] == c then i
  else FindChar(s, c, i + 1)
}

function DropZeros(s: seq<char>, i: nat): nat
  requires i <= |s|
  ensures i <= DropZeros(s, i) <= |s|
  decreases |s| - i
{
  if i >= |s| || s[i] != '0' then i else DropZeros(s, i + 1)
}

function DigitVal(c: char): int
{
  (c as int) - ('0' as int)
}

function DigitsValue(s: seq<char>, i: nat, acc: int): int
  requires i <= |s|
  decreases |s| - i
{
  if i >= |s| then acc else DigitsValue(s, i + 1, acc * 10 + DigitVal(s[i]))
}

function ExpDigits(s: seq<char>, i: nat, acc: int): int
  requires i <= |s|
  decreases |s| - i
{
  if i >= |s| then acc
  else if acc > 100000 then 100000
  else ExpDigits(s, i + 1, acc * 10 + DigitVal(s[i]))
}

function ValidExp(s: seq<char>): bool
{
  if |s| == 0 then false
  else if s[0] == '+' || s[0] == '-' then |s| > 1 && AllDigits(s, 1)
  else AllDigits(s, 0)
}

function ExpValue(s: seq<char>): int
{
  if |s| == 0 then 0
  else
    var start: nat := if s[0] == '+' || s[0] == '-' then 1 else 0;
    var mag := ExpDigits(s, start, 0);
    if s[0] == '-' then -mag else mag
}

function RadixDigit(c: char, base: int): int
{
  if '0' <= c && c <= '9' then
    (if DigitVal(c) < base then DigitVal(c) else -1)
  else if 'a' <= c && c <= 'f' then
    (if 10 + (c as int) - ('a' as int) < base then 10 + (c as int) - ('a' as int) else -1)
  else if 'A' <= c && c <= 'F' then
    (if 10 + (c as int) - ('A' as int) < base then 10 + (c as int) - ('A' as int) else -1)
  else -1
}

function AllRadix(s: seq<char>, base: int, i: nat): bool
  requires i <= |s|
  decreases |s| - i
{
  if i >= |s| then true
  else RadixDigit(s[i], base) >= 0 && AllRadix(s, base, i + 1)
}

function RadixValue(s: seq<char>, base: int, i: nat, acc: int): int
  requires i <= |s|
  decreases |s| - i
{
  if i >= |s| then acc
  else RadixValue(s, base, i + 1, acc * base + RadixDigit(s[i], base))
}

function ParseRadix(s: seq<char>, base: int): Num
  ensures ParseRadix(s, base).NumGood? ==> ParseRadix(s, base).v > 0.0
{
  if |s| == 0 then NumNo
  else if !AllRadix(s, base, 0) then NumNo
  else
    var zi := DropZeros(s, 0);
    if zi >= |s| then NumNo
    else if |s| - zi > 1100 then NumNo
    else
      var v := RadixValue(s, base, zi, 0);
      if v <= 0 || v >= (Pow2(1024) - Pow2(970)) then NumNo
      else NumGood(v as real)
}

function ParseDecBody(body: seq<char>): Num
  ensures ParseDecBody(body).NumGood? ==> ParseDecBody(body).v > 0.0
{
  var e1 := FindChar(body, 'e', 0);
  var e2 := FindChar(body, 'E', 0);
  var epos := if e1 < e2 then e1 else e2;
  var hasExp := epos < |body|;
  var mant := body[..epos];
  var expPart := if hasExp then body[(epos + 1)..] else "";
  var expOK := if hasExp then ValidExp(expPart) else true;
  var expV := if hasExp then ExpValue(expPart) else 0;
  var dot := FindChar(mant, '.', 0);
  var hasDot := dot < |mant|;
  var intPart := mant[..dot];
  var fracPart := if hasDot then mant[(dot + 1)..] else "";
  var dot2 := if hasDot then FindChar(mant, '.', dot + 1) else |mant|;
  var mantOK := dot2 == |mant| && AllDigits(intPart, 0) && AllDigits(fracPart, 0) &&
    |intPart| + |fracPart| > 0;
  if !expOK || !mantOK then NumNo
  else
    var digits := intPart + fracPart;
    var zi := DropZeros(digits, 0);
    if zi >= |digits| then NumNo
    else
      var sig := digits[zi..];
      var exp10 := expV - (|fracPart| as int);
      var order := (|sig| - 1) + exp10;
      if order > 308 || order < -324 then NumNo
      else
        var val := (DigitsValue(sig, 0, 0) as real) * Pow10Signed(exp10);
        if order == 308 && !(val < OverflowReal()) then NumNo
        else if order == -324 && !(val > UnderflowReal()) then NumNo
        else if !(val > 0.0) then NumNo
        else NumGood(val)
}

function NumOfText(s: seq<char>): Num
  ensures NumOfText(s).NumGood? ==> NumOfText(s).v > 0.0
{
  var t := Trim(s);
  if |t| == 0 then NumNo
  else if t == "Infinity" then NumNo
  else if |t| >= 2 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X') then ParseRadix(t[2..], 16)
  else if |t| >= 2 && t[0] == '0' && (t[1] == 'b' || t[1] == 'B') then ParseRadix(t[2..], 2)
  else if |t| >= 2 && t[0] == '0' && (t[1] == 'o' || t[1] == 'O') then ParseRadix(t[2..], 8)
  else if t[0] == '-' then NumNo
  else
    var body := if t[0] == '+' then t[1..] else t;
    if |body| == 0 then NumNo else ParseDecBody(body)
}

function NumOfArr(items: seq<JVal>, fuel: nat): Num
  decreases fuel
  ensures NumOfArr(items, fuel).NumGood? ==> NumOfArr(items, fuel).v > 0.0
{
  if fuel == 0 then NumNo
  else if |items| != 1 then NumNo
  else
    match items[0]
    case JBool(_) => NumNo
    case JNum(t) => NumOfText(t)
    case JStr(s) => NumOfText(s)
    case JArr(sub) => NumOfArr(sub, fuel - 1)
    case _ => NumNo
}

function {:opaque} NumberOf(j: JVal): Num
  ensures NumberOf(j).NumGood? ==> NumberOf(j).v > 0.0
{
  match j
  case JBool(b) => if b then NumGood(1.0) else NumNo
  case JNum(t) => NumOfText(t)
  case JStr(s) => NumOfText(s)
  case JArr(items) => NumOfArr(items, 1000)
  case _ => NumNo
}

// ---- output computation --------------------------------------------------

method BuildMissing(okName: bool, okAddr: bool, okEori: bool, okHs: bool, okTrade: bool, okQty: bool, okCountry: bool, okGeo: bool) returns (m: seq<seq<char>>)
  ensures |m| <= 8
  ensures |m| == (if okName then 0 else 1) + (if okAddr then 0 else 1) + (if okEori then 0 else 1) + (if okHs then 0 else 1) + (if okTrade then 0 else 1) + (if okQty then 0 else 1) + (if okCountry then 0 else 1) + (if okGeo then 0 else 1)
  ensures ("operator_name" in m) <==> !okName
  ensures ("operator_address" in m) <==> !okAddr
  ensures ("eori" in m) <==> !okEori
  ensures ("hs_code" in m) <==> !okHs
  ensures ("trade_name" in m) <==> !okTrade
  ensures ("quantity" in m) <==> !okQty
  ensures ("country_of_production" in m) <==> !okCountry
  ensures ("geolocation_present" in m) <==> !okGeo
{
  m := (if !okName then ["operator_name"] else []) +
    (if !okAddr then ["operator_address"] else []) +
    (if !okEori then ["eori"] else []) +
    (if !okHs then ["hs_code"] else []) +
    (if !okTrade then ["trade_name"] else []) +
    (if !okQty then ["quantity"] else []) +
    (if !okCountry then ["country_of_production"] else []) +
    (if !okGeo then ["geolocation_present"] else []);
}

method TwinCompute(pp: JVal) returns (o: Out)
  ensures o.outOfDomain == ((DdsRaw(pp) == JNull) || HasExotic(pp))
  ensures o.fields_checked == 8
  ensures 0 <= o.fields_passed && o.fields_passed <= 8
  ensures o.fields_passed + |o.missing_fields| == 8
  ensures o.conformant <==> |o.missing_fields| == 0
  ensures ("operator_name" in o.missing_fields) <==> !(match Field(Dds(pp), "operator_name") case JStr(s) => |Trim(s)| > 0 case _ => false)
  ensures ("operator_address" in o.missing_fields) <==> !(match Field(Dds(pp), "operator_address") case JStr(s) => |Trim(s)| > 0 case _ => false)
  ensures ("eori" in o.missing_fields) <==> !(match Field(Dds(pp), "eori") case JStr(s) => 3 <= |Trim(s)| && |Trim(s)| <= 17 && IsUpper(Trim(s)[0]) && IsUpper(Trim(s)[1]) && AllUpperAlnum(Trim(s), 2) case _ => false)
  ensures ("hs_code" in o.missing_fields) <==> !(match Field(Dds(pp), "hs_code") case JStr(s) => 4 <= |Trim(s)| && |Trim(s)| <= 10 && AllDigits(Trim(s), 0) case _ => false)
  ensures ("trade_name" in o.missing_fields) <==> !(match Field(Dds(pp), "trade_name") case JStr(s) => |Trim(s)| > 0 case _ => false)
  ensures ("quantity" in o.missing_fields) <==> !(match NumberOf(Field(Dds(pp), "quantity")) case NumGood(_) => true case NumNo => false)
  ensures ("country_of_production" in o.missing_fields) <==> !(match Field(Dds(pp), "country_of_production") case JStr(s) => |Trim(s)| == 2 && IsUpper(Trim(s)[0]) && IsUpper(Trim(s)[1]) case _ => false)
  ensures ("geolocation_present" in o.missing_fields) <==> !(Field(Dds(pp), "geolocation_present") == JBool(true) || Field(Dds(pp), "micro_operator_exemption") == JBool(true))
  ensures |o.missing_fields| == (if (match Field(Dds(pp), "operator_name") case JStr(s) => |Trim(s)| > 0 case _ => false) then 0 else 1) + (if (match Field(Dds(pp), "operator_address") case JStr(s) => |Trim(s)| > 0 case _ => false) then 0 else 1) + (if (match Field(Dds(pp), "eori") case JStr(s) => 3 <= |Trim(s)| && |Trim(s)| <= 17 && IsUpper(Trim(s)[0]) && IsUpper(Trim(s)[1]) && AllUpperAlnum(Trim(s), 2) case _ => false) then 0 else 1) + (if (match Field(Dds(pp), "hs_code") case JStr(s) => 4 <= |Trim(s)| && |Trim(s)| <= 10 && AllDigits(Trim(s), 0) case _ => false) then 0 else 1) + (if (match Field(Dds(pp), "trade_name") case JStr(s) => |Trim(s)| > 0 case _ => false) then 0 else 1) + (if (match NumberOf(Field(Dds(pp), "quantity")) case NumGood(_) => true case NumNo => false) then 0 else 1) + (if (match Field(Dds(pp), "country_of_production") case JStr(s) => |Trim(s)| == 2 && IsUpper(Trim(s)[0]) && IsUpper(Trim(s)[1]) case _ => false) then 0 else 1) + (if (Field(Dds(pp), "geolocation_present") == JBool(true) || Field(Dds(pp), "micro_operator_exemption") == JBool(true)) then 0 else 1)
  ensures o.quantity >= 0.0
  ensures (o.quantity > 0.0) <==> !("quantity" in o.missing_fields)
  ensures (match NumberOf(Field(Dds(pp), "quantity")) case NumGood(v) => o.quantity == v case NumNo => o.quantity == 0.0)
  ensures o.country_of_production.SomeStr? <==> (match Field(Dds(pp), "country_of_production") case JStr(s) => |Trim(s)| > 0 case _ => false)
  ensures o.country_of_production.SomeStr? ==> (Field(Dds(pp), "country_of_production").JStr? && o.country_of_production.text == Trim(Field(Dds(pp), "country_of_production").s))
  ensures o.micro_operator_exemption == (Field(Dds(pp), "micro_operator_exemption") == JBool(true))
{
  var dds := Dds(pp);
  var okName := (match Field(dds, "operator_name") case JStr(s) => |Trim(s)| > 0 case _ => false);
  var okAddr := (match Field(dds, "operator_address") case JStr(s) => |Trim(s)| > 0 case _ => false);
  var okEori := (match Field(dds, "eori") case JStr(s) => 3 <= |Trim(s)| && |Trim(s)| <= 17 && IsUpper(Trim(s)[0]) && IsUpper(Trim(s)[1]) && AllUpperAlnum(Trim(s), 2) case _ => false);
  var okHs := (match Field(dds, "hs_code") case JStr(s) => 4 <= |Trim(s)| && |Trim(s)| <= 10 && AllDigits(Trim(s), 0) case _ => false);
  var okTrade := (match Field(dds, "trade_name") case JStr(s) => |Trim(s)| > 0 case _ => false);
  var qn := NumberOf(Field(dds, "quantity"));
  var okQty := qn.NumGood?;
  var okCountry := (match Field(dds, "country_of_production") case JStr(s) => |Trim(s)| == 2 && IsUpper(Trim(s)[0]) && IsUpper(Trim(s)[1]) case _ => false);
  var okGeo := Field(dds, "geolocation_present") == JBool(true) || Field(dds, "micro_operator_exemption") == JBool(true);
  var missing := BuildMissing(okName, okAddr, okEori, okHs, okTrade, okQty, okCountry, okGeo);
  var passed := 8 - |missing|;
  var country := (match Field(dds, "country_of_production") case JStr(s) => (var t := Trim(s); if |t| > 0 then SomeStr(t) else NoStr) case _ => NoStr);
  var micro := Field(dds, "micro_operator_exemption") == JBool(true);
  var odd := DdsRaw(pp) == JNull || HasExotic(pp);
  o := Out(|missing| == 0, 8, passed, missing, (if okQty then qn.v else 0.0), country, micro, odd);
}

method TwinComputeFull(pp: JVal) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: JVal)
{
  var o := TwinCompute(pp);
  assert o.outOfDomain == ((DdsRaw(pp) == JNull) || HasExotic(pp));
  assert o.fields_checked == 8;
  assert 0 <= o.fields_passed && o.fields_passed <= 8;
  assert o.fields_passed + |o.missing_fields| == 8;
  assert o.conformant <==> |o.missing_fields| == 0;
  assert ("operator_name" in o.missing_fields) <==> !(match Field(Dds(pp), "operator_name") case JStr(s) => |Trim(s)| > 0 case _ => false);
  assert ("operator_address" in o.missing_fields) <==> !(match Field(Dds(pp), "operator_address") case JStr(s) => |Trim(s)| > 0 case _ => false);
  assert ("eori" in o.missing_fields) <==> !(match Field(Dds(pp), "eori") case JStr(s) => 3 <= |Trim(s)| && |Trim(s)| <= 17 && IsUpper(Trim(s)[0]) && IsUpper(Trim(s)[1]) && AllUpperAlnum(Trim(s), 2) case _ => false);
  assert ("hs_code" in o.missing_fields) <==> !(match Field(Dds(pp), "hs_code") case JStr(s) => 4 <= |Trim(s)| && |Trim(s)| <= 10 && AllDigits(Trim(s), 0) case _ => false);
  assert ("trade_name" in o.missing_fields) <==> !(match Field(Dds(pp), "trade_name") case JStr(s) => |Trim(s)| > 0 case _ => false);
  assert ("quantity" in o.missing_fields) <==> !(match NumberOf(Field(Dds(pp), "quantity")) case NumGood(_) => true case NumNo => false);
  assert ("country_of_production" in o.missing_fields) <==> !(match Field(Dds(pp), "country_of_production") case JStr(s) => |Trim(s)| == 2 && IsUpper(Trim(s)[0]) && IsUpper(Trim(s)[1]) case _ => false);
  assert ("geolocation_present" in o.missing_fields) <==> !(Field(Dds(pp), "geolocation_present") == JBool(true) || Field(Dds(pp), "micro_operator_exemption") == JBool(true));
  assert |o.missing_fields| == (if (match Field(Dds(pp), "operator_name") case JStr(s) => |Trim(s)| > 0 case _ => false) then 0 else 1) + (if (match Field(Dds(pp), "operator_address") case JStr(s) => |Trim(s)| > 0 case _ => false) then 0 else 1) + (if (match Field(Dds(pp), "eori") case JStr(s) => 3 <= |Trim(s)| && |Trim(s)| <= 17 && IsUpper(Trim(s)[0]) && IsUpper(Trim(s)[1]) && AllUpperAlnum(Trim(s), 2) case _ => false) then 0 else 1) + (if (match Field(Dds(pp), "hs_code") case JStr(s) => 4 <= |Trim(s)| && |Trim(s)| <= 10 && AllDigits(Trim(s), 0) case _ => false) then 0 else 1) + (if (match Field(Dds(pp), "trade_name") case JStr(s) => |Trim(s)| > 0 case _ => false) then 0 else 1) + (if (match NumberOf(Field(Dds(pp), "quantity")) case NumGood(_) => true case NumNo => false) then 0 else 1) + (if (match Field(Dds(pp), "country_of_production") case JStr(s) => |Trim(s)| == 2 && IsUpper(Trim(s)[0]) && IsUpper(Trim(s)[1]) case _ => false) then 0 else 1) + (if (Field(Dds(pp), "geolocation_present") == JBool(true) || Field(Dds(pp), "micro_operator_exemption") == JBool(true)) then 0 else 1);
  assert o.quantity >= 0.0;
  assert (o.quantity > 0.0) <==> !("quantity" in o.missing_fields);
  assert (match NumberOf(Field(Dds(pp), "quantity")) case NumGood(v) => o.quantity == v case NumNo => o.quantity == 0.0);
  assert o.country_of_production.SomeStr? <==> (match Field(Dds(pp), "country_of_production") case JStr(s) => |Trim(s)| > 0 case _ => false);
  assert o.country_of_production.SomeStr? ==> (Field(Dds(pp), "country_of_production").JStr? && o.country_of_production.text == Trim(Field(Dds(pp), "country_of_production").s));
  assert o.micro_operator_exemption == (Field(Dds(pp), "micro_operator_exemption") == JBool(true));
}

// ---- witnesses -----------------------------------------------------------

lemma WitnessPatterns()
  ensures IsUpper('A')
  ensures IsUpper('Z')
  ensures !IsUpper('[')
  ensures IsDigit('0')
  ensures IsDigit('9')
  ensures !IsDigit(':')
  ensures IsUpperAlnum('A')
  ensures IsUpperAlnum('7')
  ensures !IsUpperAlnum('-')
  ensures IsJsSpace(' ')
  ensures IsJsSpace('\t')
  ensures IsJsSpace((160 as char))
  ensures !IsJsSpace('x')
  ensures AllDigits("4407", 0)
  ensures !AllDigits("44a7", 0)
  ensures AllUpperAlnum("AB12", 0)
  ensures !AllUpperAlnum("AB-2", 0)
{
}

lemma WitnessTrim()
  ensures Trim("x") == "x"
  ensures Trim(" x") == "x"
  ensures Trim(" ") == ""
  ensures Trim("") == ""
{
  reveal Trim();
}

lemma WitnessNumberBasics()
  ensures NumberOf(JBool(true)) == NumGood(1.0)
  ensures NumberOf(JBool(false)) == NumNo
  ensures NumberOf(JNull) == NumNo
  ensures NumberOf(JUndef) == NumNo
  ensures NumberOf(JObj([])) == NumNo
  ensures NumberOf(JExotic) == NumNo
  ensures NumberOf(JStr("")) == NumNo
  ensures NumberOf(JStr("abc")) == NumNo
  ensures NumberOf(JStr("Infinity")) == NumNo
  ensures NumberOf(JArr([])) == NumNo
  ensures NumberOf(JArr([JBool(true)])) == NumNo
  ensures NumberOf(JArr([JNull])) == NumNo
{
  reveal NumberOf();
  reveal Trim();
}
