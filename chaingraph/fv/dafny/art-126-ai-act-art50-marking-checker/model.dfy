// art-126-ai-act-art50-marking-checker — strengthened Dafny model from kernels-origin.
// Checks c2pa.created digitalSourceType against the 6 recognized IPTC AI types,
// machine-readable marking flag, and Art. 50(4) deepfake disclosure rule.

datatype Rat = Rat(num: int, den: int)
predicate ValidRat(r: Rat) { r.den > 0 }

datatype JsVal =
  | JsUndef
  | JsNull
  | JsStr(s: string)
  | JsNum(r: Rat)
  | JsBool(b: bool)
  | JsOther

predicate ValidJsVal(v: JsVal)
{
  v.JsNum? ==> ValidRat(v.r)
}

datatype ActionItem = ActionItem(
  action: string,
  source_type: JsVal
)

datatype Input = Input(
  actions: seq<ActionItem>,
  machine_readable_marking_present: bool,
  is_deepfake: bool,
  deepfake_disclosure_present: bool
)

predicate ValidInput(inp: Input)
{
  forall i :: 0 <= i < |inp.actions| ==> ValidJsVal(inp.actions[i].source_type)
}

datatype Output = Output(
  art50_conformant: bool,
  ai_marking_present: bool,
  source_type_recognized: bool,
  deepfake_disclosure_ok: bool,
  source_type: JsVal,
  gaps: seq<string>
)

datatype Result = Ok(o: Output) | Outside

function {:opaque} IsAiSourceType(s: string): bool
  ensures IsAiSourceType(s) <==> s in {"trainedAlgorithmicMedia", "compositeWithTrainedAlgorithmicMedia", "algorithmicMedia", "http://cv.iptc.org/newscodes/digitalsourcetype/trainedAlgorithmicMedia", "http://cv.iptc.org/newscodes/digitalsourcetype/compositeWithTrainedAlgorithmicMedia", "http://cv.iptc.org/newscodes/digitalsourcetype/algorithmicMedia"}
{
  s in {
    "trainedAlgorithmicMedia",
    "compositeWithTrainedAlgorithmicMedia",
    "algorithmicMedia",
    "http://cv.iptc.org/newscodes/digitalsourcetype/trainedAlgorithmicMedia",
    "http://cv.iptc.org/newscodes/digitalsourcetype/compositeWithTrainedAlgorithmicMedia",
    "http://cv.iptc.org/newscodes/digitalsourcetype/algorithmicMedia"
  }
}

function FindCreatedIndex(actions: seq<ActionItem>): int
  ensures -1 <= FindCreatedIndex(actions) < |actions|
  ensures FindCreatedIndex(actions) >= 0 ==> actions[FindCreatedIndex(actions)].action == "c2pa.created"
{
  if |actions| == 0 then -1
  else if actions[0].action == "c2pa.created" then 0
  else
    var r := FindCreatedIndex(actions[1..]);
    if r == -1 then -1 else r + 1
}

predicate IsOutsideInput(inp: Input)
{
  var idx := FindCreatedIndex(inp.actions);
  idx >= 0 && inp.actions[idx].source_type.JsOther?
}

function ResolveSourceType(inp: Input): JsVal
{
  var idx := FindCreatedIndex(inp.actions);
  if idx < 0 then JsNull
  else
    var v := inp.actions[idx].source_type;
    if v.JsUndef? || v.JsNull? then JsNull else v
}

method TwinCompute(inp: Input) returns (res: Result)
  requires ValidInput(inp)
  ensures res.Outside? <==> IsOutsideInput(inp)
  ensures res.Ok? ==> res.o.source_type == ResolveSourceType(inp)
  ensures res.Ok? ==> res.o.source_type_recognized == (res.o.source_type.JsStr? && IsAiSourceType(res.o.source_type.s))
  ensures res.Ok? ==> res.o.ai_marking_present == (res.o.source_type_recognized && inp.machine_readable_marking_present)
  ensures res.Ok? ==> res.o.deepfake_disclosure_ok == (!inp.is_deepfake || inp.deepfake_disclosure_present)
  ensures res.Ok? ==> res.o.art50_conformant == (res.o.ai_marking_present && res.o.deepfake_disclosure_ok)
  ensures res.Ok? ==> res.o.gaps == (if !res.o.source_type_recognized then ["NO_RECOGNIZED_AI_SOURCE_TYPE"] else []) + (if !inp.machine_readable_marking_present then ["MARKING_NOT_MACHINE_READABLE"] else []) + (if inp.is_deepfake && !inp.deepfake_disclosure_present then ["DEEPFAKE_DISCLOSURE_MISSING"] else [])
{
  var idx := FindCreatedIndex(inp.actions);
  if idx >= 0 && inp.actions[idx].source_type.JsOther? {
    return Outside;
  }

  var srcVal := if idx < 0 then JsNull else (var v := inp.actions[idx].source_type; if v.JsUndef? || v.JsNull? then JsNull else v);
  var recognized := srcVal.JsStr? && IsAiSourceType(srcVal.s);
  var aiMarking := recognized && inp.machine_readable_marking_present;
  var deepfakeOk := if inp.is_deepfake then inp.deepfake_disclosure_present else true;

  var gaps: seq<string> := [];
  if !recognized { gaps := gaps + ["NO_RECOGNIZED_AI_SOURCE_TYPE"]; }
  var g1 := if !recognized then ["NO_RECOGNIZED_AI_SOURCE_TYPE"] else [];
  assert gaps == g1;
  if !inp.machine_readable_marking_present { gaps := gaps + ["MARKING_NOT_MACHINE_READABLE"]; }
  var g2 := g1 + (if !inp.machine_readable_marking_present then ["MARKING_NOT_MACHINE_READABLE"] else []);
  assert gaps == g2;
  if inp.is_deepfake && !inp.deepfake_disclosure_present { gaps := gaps + ["DEEPFAKE_DISCLOSURE_MISSING"]; }
  var g3 := g2 + (if inp.is_deepfake && !inp.deepfake_disclosure_present then ["DEEPFAKE_DISCLOSURE_MISSING"] else []);
  assert gaps == g3;

  var conformant := aiMarking && deepfakeOk;
  res := Ok(Output(conformant, aiMarking, recognized, deepfakeOk, srcVal, gaps));
}

method TwinComputeFull(inp: Input) returns (res: Result)
  requires ValidInput(inp)
{
  res := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (res: Result)
  requires ValidInput(inp)
{
  res := TwinCompute(inp);
  assert res.Outside? <==> IsOutsideInput(inp);
  if res.Ok? {
    assert res.o.art50_conformant == (res.o.ai_marking_present && res.o.deepfake_disclosure_ok);
    assert res.o.deepfake_disclosure_ok == (!inp.is_deepfake || inp.deepfake_disclosure_present);
    assert res.o.source_type == ResolveSourceType(inp);
  }
}

lemma WitnessAiSourceTypes()
  ensures IsAiSourceType("trainedAlgorithmicMedia")
  ensures IsAiSourceType("compositeWithTrainedAlgorithmicMedia")
  ensures IsAiSourceType("http://cv.iptc.org/newscodes/digitalsourcetype/algorithmicMedia")
  ensures !IsAiSourceType("captured")
{}

lemma WitnessFindCreatedIndex()
  ensures FindCreatedIndex([ActionItem("c2pa.edited", JsNull), ActionItem("c2pa.created", JsStr("algorithmicMedia"))]) == 1
  ensures FindCreatedIndex([ActionItem("c2pa.edited", JsNull)]) == -1
{}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(inp: Input)
  requires ValidInput(inp)
{
  var res := TwinCompute(inp);
  assert res.Outside? <==> IsOutsideInput(inp);
  assert res.Ok? ==> res.o.source_type == ResolveSourceType(inp);
  assert res.Ok? ==> res.o.source_type_recognized == (res.o.source_type.JsStr? && IsAiSourceType(res.o.source_type.s));
  assert res.Ok? ==> res.o.ai_marking_present == (res.o.source_type_recognized && inp.machine_readable_marking_present);
  assert res.Ok? ==> res.o.deepfake_disclosure_ok == (!inp.is_deepfake || inp.deepfake_disclosure_present);
  assert res.Ok? ==> res.o.art50_conformant == (res.o.ai_marking_present && res.o.deepfake_disclosure_ok);
  assert res.Ok? ==> res.o.gaps == (if !res.o.source_type_recognized then ["NO_RECOGNIZED_AI_SOURCE_TYPE"] else []) + (if !inp.machine_readable_marking_present then ["MARKING_NOT_MACHINE_READABLE"] else []) + (if inp.is_deepfake && !inp.deepfake_disclosure_present then ["DEEPFAKE_DISCLOSURE_MISSING"] else []);
}
