// Model of the signature agent card validator: four required card fields, the key ids
// declared by the card, and whether each of them is listed in the directory.
//
// A token is a JavaScript value as far as the check can tell values apart: null or
// undefined, boolean, safe integer, any other number (by its text form), string, or
// object/array (truthy and never equal to a directory entry).
// A directory can be a list or another value. The model follows the code.

datatype JsonTok = JNull | JBool(b: bool) | JInt(n: int) | JNum(key: seq<char>) | JStr(s: seq<char>) | JOther

datatype MaybeDir = DirAbsent | DirArr(items: seq<JsonTok>) | DirStr(text: seq<char>) | DirOther

datatype MaybeField = Absent | JStr(s: seq<char>) | JOther

datatype MaybeKeys = Absent | JStr(s: seq<char>) | JArr(xs: seq<JsonTok>) | JOther

datatype Out = Out(
  card_valid: bool,
  missing_fields: seq<seq<char>>,
  keys_consistent: bool,
  card_key_count: int
)

function TokTruthy(t: JsonTok): bool
{
  match t
  case JNull => false
  case JBool(b) => b
  case JInt(n) => n != 0
  case JStr(s) => s != ""
  case JNum(_) => true
  case JOther => true
}

function TokEq(a: JsonTok, b: JsonTok): bool
{
  match a
  case JNull => b.JNull?
  case JBool(x) => b.JBool? && x == b.b
  case JInt(x) => b.JInt? && x == b.n
  case JStr(x) => b.JStr? && x == b.s
  case JNum(x) => b.JNum? && x == b.key
  case JOther => false
}

function ExistsTok(t: JsonTok, toks: seq<JsonTok>): bool
  decreases |toks|
{
  if |toks| == 0 then false
  else TokEq(t, toks[0]) || ExistsTok(t, toks[1..])
}

function AllInDir(kids: seq<JsonTok>, dir: seq<JsonTok>): bool
  decreases |kids|
{
  if |kids| == 0 then true
  else (ExistsTok(kids[0], dir) && AllInDir(kids[1..], dir))
}

function FieldMissing(m: MaybeField): bool
{
  match m
  case Absent => true
  case JStr(s) => s == ""
  case JOther => false
}

function KeysMissing(k: MaybeKeys): bool
{
  match k
  case Absent => true
  case JStr(s) => s == ""
  case _ => false
}

function KeyList(k: MaybeKeys): seq<JsonTok>
{
  match k
  case JArr(xs) => xs
  case _ => []
}

function FilterTruthy(toks: seq<JsonTok>): seq<JsonTok>
  decreases |toks|
{
  if |toks| == 0 then []
  else if TokTruthy(toks[0]) then [toks[0]] + FilterTruthy(toks[1..])
  else FilterTruthy(toks[1..])
}

function MissingCount(nm: bool, om: bool, rm: bool, km: bool): int
{
  (if nm then 1 else 0) + (if om then 1 else 0) +
  (if rm then 1 else 0) + (if km then 1 else 0)
}

function MissingFields(nm: bool, om: bool, rm: bool, km: bool): seq<seq<char>>
{
  if nm && om && rm && km then ["name","operator","expected_request_rate","keys"]
  else if nm && om && rm then ["name","operator","expected_request_rate"]
  else if nm && om && km then ["name","operator","keys"]
  else if nm && rm && km then ["name","expected_request_rate","keys"]
  else if om && rm && km then ["operator","expected_request_rate","keys"]
  else if nm && om then ["name","operator"]
  else if nm && rm then ["name","expected_request_rate"]
  else if nm && km then ["name","keys"]
  else if om && rm then ["operator","expected_request_rate"]
  else if om && km then ["operator","keys"]
  else if rm && km then ["expected_request_rate","keys"]
  else if nm then ["name"]
  else if om then ["operator"]
  else if rm then ["expected_request_rate"]
  else if km then ["keys"]
  else []
}

function Substrings(s: seq<char>): seq<JsonTok> {
  [JsonTok.JStr("")] + seq(|s| * (|s| + 1), k requires 0 <= k < |s| * (|s| + 1) => SliceAt(s, k / (|s| + 1), k % (|s| + 1)))
}

function SliceAt(s: seq<char>, i: int, j: int): JsonTok {
  if 0 <= i <= j <= |s| then JsonTok.JStr(s[i..j]) else JsonTok.JStr("")
}

function DirToks(d: MaybeDir): seq<JsonTok> {
  match d
  case DirArr(xs) => xs
  case DirStr(s) => Substrings(s)
  case _ => []
}

function InDomain(keysF: MaybeKeys, d: MaybeDir): bool {
  d.DirStr? ==> forall i :: 0 <= i < |FilterTruthy(KeyList(keysF))| ==> FilterTruthy(KeyList(keysF))[i].JStr?
}

method TwinCompute(
  nm: bool,
  om: bool,
  rm: bool,
  km: bool,
  kids: seq<JsonTok>,
  dir: seq<JsonTok>
) returns (o: Out)
  ensures (|o.missing_fields| == 4) ==> (o.missing_fields == ["name","operator","expected_request_rate","keys"])
  ensures |o.missing_fields| == MissingCount(nm, om, rm, km)
  ensures "name" in o.missing_fields <==> nm
  ensures "operator" in o.missing_fields <==> om
  ensures "expected_request_rate" in o.missing_fields <==> rm
  ensures "keys" in o.missing_fields <==> km
  ensures o.card_valid <==> |o.missing_fields| < 1 && o.keys_consistent
  ensures o.keys_consistent <==> |kids| >= 1 && forall i :: 0 <= i < |kids| ==> ExistsTok(kids[i], dir)
  ensures o.card_key_count == |kids|
{
  var missing: seq<seq<char>> :=
    (if nm then ["name"] else []) +
    (if om then ["operator"] else []) +
    (if rm then ["expected_request_rate"] else []) +
    (if km then ["keys"] else []);
  var consistent: bool := (|kids| > 0) && AllInDir(kids, dir);
  AllInDirForall(kids, dir);
  o := Out((missing == [] && consistent), missing, consistent, |kids|);
}

lemma AllInDirForall(kids: seq<JsonTok>, dir: seq<JsonTok>)
  ensures AllInDir(kids, dir) <==> forall i :: 0 <= i < |kids| ==> ExistsTok(kids[i], dir)
  decreases |kids|
{
  if |kids| > 0 {
    AllInDirForall(kids[1..], dir);
    assert forall i :: 0 <= i < |kids[1..]| ==> kids[1..][i] == kids[i + 1];
    assert forall i :: 1 <= i < |kids| ==> kids[i] == kids[1..][i - 1];
  }
}

method TwinComputeFull(
  nameF: MaybeField,
  operatorF: MaybeField,
  rateF: MaybeField,
  keysF: MaybeKeys,
  directory: MaybeDir
) returns (o: Out)
{
  o := TwinCompute(FieldMissing(nameF), FieldMissing(operatorF), FieldMissing(rateF), KeysMissing(keysF), FilterTruthy(KeyList(keysF)), DirToks(directory));
}

method Witness()
{
  var o4 := TwinCompute(true, true, true, true, [], []);
  assert o4.missing_fields == ["name","operator","expected_request_rate","keys"];
  assert |o4.missing_fields| == 4;

  var o1 := TwinCompute(true, false, false, false, [], []);
  assert !o1.card_valid;

  var ok := TwinCompute(false, false, false, false, [JsonTok.JStr("a")], [JsonTok.JStr("a")]);
  assert ok.card_key_count == 1;
}

method AssertSpec(nm: bool, om: bool, rm: bool, km: bool, kids: seq<JsonTok>, dir: seq<JsonTok>)
{
  var o := TwinCompute(nm, om, rm, km, kids, dir);
  assert (|o.missing_fields| == 4) ==> (o.missing_fields == ["name","operator","expected_request_rate","keys"]);
  assert |o.missing_fields| == MissingCount(nm, om, rm, km);
  assert "name" in o.missing_fields <==> nm;
  assert "operator" in o.missing_fields <==> om;
  assert "expected_request_rate" in o.missing_fields <==> rm;
  assert "keys" in o.missing_fields <==> km;
  assert o.card_valid <==> |o.missing_fields| < 1 && o.keys_consistent;
  assert o.keys_consistent <==> |kids| >= 1 && forall i :: 0 <= i < |kids| ==> ExistsTok(kids[i], dir);
  assert o.card_key_count == |kids|;
}

lemma WitnessDecisionFunctions()
  ensures MissingCount(true, true, true, true) == 4
  ensures MissingFields(true, true, true, true) == ["name","operator","expected_request_rate","keys"]
  ensures MissingCount(true, false, false, false) == 1
  ensures MissingFields(true, false, false, false) == ["name"]
  ensures MissingCount(false, false, false, false) == 0
  ensures MissingFields(false, false, false, false) == []
  ensures AllInDir([JsonTok.JStr("a"), JsonTok.JStr("b")], [JsonTok.JStr("a"), JsonTok.JStr("b")])
  ensures !AllInDir([JsonTok.JStr("a"), JsonTok.JStr("b")], [JsonTok.JStr("a")])
  ensures FilterTruthy([JsonTok.JStr("a"), JsonTok.JNull, JsonTok.JInt(0), JsonTok.JStr(""), JsonTok.JBool(true)]) == [JsonTok.JStr("a"), JsonTok.JBool(true)]
  ensures TokTruthy(JsonTok.JInt(0)) == false
  ensures TokTruthy(JsonTok.JBool(true)) == true
  ensures TokEq(JsonTok.JInt(5), JsonTok.JInt(5))
  ensures !TokEq(JsonTok.JInt(5), JsonTok.JInt(6))
{}
