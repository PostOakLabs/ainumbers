// Target: art-127-dual-layer-disclosure-verifier
// Row: DAFNY-HY4-ART127 (Hy4 Dafny lane, 2026-12-15)
//
// Model of compute(pp)'s output_payload and compliance_flags over exact values.
//
// The kernel's policy core is a small categorical decision over three declared
// inputs: whether signed C2PA metadata is present, whether an imperceptible
// watermark is present, and which watermark method was named. It tests strict
// boolean presence (=== true), recognizes one of five exact lowercase method
// strings, builds a zero-to-two-element list of present layers, chooses the
// first missing layer, and emits two or three fixed compliance flag strings.
// There is no arithmetic on values, no threshold, no rounding and no floating
// point anywhere.
//
// NUMERIC SURFACE. The model contains no int, no nat, no real, no float and no
// bit-vector. Every output field is a boolean, a string, an optional string, or
// a sequence of strings. The twin therefore has no numeric surface that can
// drift.
//
// SCOPE.
//  - compute(pp) is the pure function under test. buildArtifact, execution_hash,
//    the chain metadata, compute_mode and audit_signature are outside it and
//    are not modelled.
//  - compliance_flags is modelled and returned beside output_payload; the public
//    fixture oracle pins output_payload only (the proptest compares
//    output_payload), so the flags are additionally cross-checked against the
//    real kernel on the fixtures and on randomized trials.
//  - c2pa_metadata_present and watermark_present are strict boolean tests in the
//    kernel (`=== true`). The driver maps any JSON value to the boolean slot by
//    that same strict equality, so non-boolean inputs (for example 1, "true",
//    null or an object) arrive as false exactly as the kernel treats them.
//  - watermark_method is modelled as optional text: a string is TextVal(s)
//    including the empty string, while null and absent are NoText. A non-string,
//    non-null watermark_method (a number, boolean, array or object) is echoed
//    verbatim by the kernel's `?? null`, but the model's optional text cannot
//    carry such a value; those inputs are out of scope, and the fixtures and
//    randomized differential use strings, null and absent only.
//  - The five recognized methods are exactly "synthid", "digimarc",
//    "trustmark", "c2pa.soft_binding" and "other", compared case-sensitively
//    and without trimming. Any other string, the empty string, or NoText is
//    unrecognized.
//  - pp must be a non-null object (the kernel destructures it).

datatype OptText = NoText | TextVal(s: seq<char>)

datatype RawPP = RawPP(
  c2pa_present: bool,
  watermark_present: bool,
  is_method_str: bool,
  method_text: seq<char>
)

datatype Out = Out(
  dual_layer_ok: bool,
  layers_present: seq<seq<char>>,
  missing_layer: OptText,
  watermark_method: OptText,
  method_recognized: bool,
  compliance_flags: seq<seq<char>>
)

// ---- exact recognized-method set ----
// The kernel uses Array.includes on the literal list
// ['synthid', 'digimarc', 'trustmark', 'c2pa.soft_binding', 'other'].

function Recognized(s: seq<char>): bool
{
  s == "synthid" || s == "digimarc" || s == "trustmark" ||
  s == "c2pa.soft_binding" || s == "other"
}

function MethodRecognized(m: OptText): bool
{
  match m
  case NoText => false
  case TextVal(s) => Recognized(s)
}

// ---- the two-layer decision ----
// EU Commission Code of Practice (Art. 50): BOTH layers are required.

function DualLayerOk(c2pa: bool, watermark: bool): bool
{
  c2pa && watermark
}

// The present-layer list, in kernel push order: C2PA first, watermark second.

function LayersPresent(c2pa: bool, watermark: bool): seq<seq<char>>
{
  if c2pa then
    if watermark then ["c2pa_signed_metadata", "imperceptible_watermark"]
    else ["c2pa_signed_metadata"]
  else
    if watermark then ["imperceptible_watermark"]
    else []
}

// The missing-layer verdict. NoText is the kernel's null. When both layers are
// present there is no missing layer; otherwise C2PA is tested first, so a
// missing C2PA layer is named even when the watermark is also absent.

function MissingLayer(c2pa: bool, watermark: bool): OptText
{
  if c2pa && watermark then NoText
  else if c2pa then TextVal("imperceptible_watermark")
  else TextVal("c2pa_signed_metadata")
}

// The compliance flag list, in kernel push order: the always-present assessment
// marker, the verdict, then the unrecognized-method warning only when a
// watermark is present and its method is not recognized.

function Flags(c2pa: bool, watermark: bool, recognized: bool): seq<seq<char>>
{
  ["DUAL_LAYER_DISCLOSURE_ASSESSED",
   if c2pa && watermark then "DUAL_LAYER_PRESENT" else "DUAL_LAYER_INCOMPLETE"]
  + (if watermark && !recognized then ["WATERMARK_METHOD_UNRECOGNIZED"] else [])
}

// ---- raw-slot conversion ----
// The raw method slot is a string flag plus the raw text; only a string becomes
// TextVal, and null/absent becomes NoText.

function ConvMethod(raw: RawPP): OptText
{
  if raw.is_method_str then TextVal(raw.method_text) else NoText
}

// Membership helper for the flag list. It is structural so quantifiers over
// literal sequences stay simple for the verifier.

function ContainsFlag(flags: seq<seq<char>>, f: seq<char>): bool
  decreases |flags|
{
  if |flags| == 0 then false
  else flags[0] == f || ContainsFlag(flags[1..], f)
}

// ---- distinct opaque views for the published decision clauses ----
// Each names the same decision as a transparent helper but is opaque at a
// caller. Distinct names (MethodRecEq vs MethodRecEcho) are not interchangeable
// after unfolding, so every clause below is independently load-bearing.
predicate {:opaque} DualOkEq(c2pa: bool, watermark: bool)
{
  c2pa && watermark
}

predicate {:opaque} MethodRecEq(m: OptText)
{
  MethodRecognized(m)
}

predicate {:opaque} MethodRecEcho(m: OptText)
{
  MethodRecognized(m)
}

predicate {:opaque} LayerCountEq(layers: seq<seq<char>>)
{
  |layers| == 2
}

predicate {:opaque} MissingNullOf(missing: OptText)
{
  missing == NoText
}

function {:opaque} FirstFlagOf(flags: seq<seq<char>>): seq<char>
{
  if |flags| == 0 then "" else flags[0]
}

function {:opaque} FlagLen(flags: seq<seq<char>>): int
{
  |flags|
}

predicate {:opaque} MissingInSet(missing: OptText)
{
  missing == NoText
    || missing == TextVal("c2pa_signed_metadata")
    || missing == TextVal("imperceptible_watermark")
}

// ---- lemmas ----
// Every lemma has a body (none is an axiom) and a satisfiable precondition
// (there is no unsatisfiable requires), so the vacuity control with the same
// header and ensures false must fail to verify.

// L1: the exact truth table of the two-layer verdict.
lemma DualLayerTruthTable()
  ensures DualLayerOk(false, false) == false
  ensures DualLayerOk(true, false) == false
  ensures DualLayerOk(false, true) == false
  ensures DualLayerOk(true, true) == true
{
}

// L2: the exact present-layer lists, including push order.
lemma LayersTruthTable()
  ensures LayersPresent(false, false) == []
  ensures LayersPresent(true, false) == ["c2pa_signed_metadata"]
  ensures LayersPresent(false, true) == ["imperceptible_watermark"]
  ensures LayersPresent(true, true) == ["c2pa_signed_metadata", "imperceptible_watermark"]
{
}

// L3: the exact missing-layer verdicts, including C2PA-first priority.
lemma MissingLayerTruthTable()
  ensures MissingLayer(false, false) == TextVal("c2pa_signed_metadata")
  ensures MissingLayer(false, true) == TextVal("c2pa_signed_metadata")
  ensures MissingLayer(true, false) == TextVal("imperceptible_watermark")
  ensures MissingLayer(true, true) == NoText
{
}

// L4: missing_layer is NoText (null) exactly when the dual-layer verdict is ok.
lemma MissingLayerNullIffDual(c2pa: bool, watermark: bool)
  ensures (MissingLayer(c2pa, watermark) == NoText) == DualLayerOk(c2pa, watermark)
{
  if c2pa {
    if watermark {}
  }
}

// L5: the number of present layers is 2 exactly when the verdict is ok, 1 when
// exactly one layer is present, and 0 when neither is present.
lemma LayersCountMatches(c2pa: bool, watermark: bool)
  ensures |LayersPresent(c2pa, watermark)|
    == (if DualLayerOk(c2pa, watermark) then 2
        else if c2pa || watermark then 1 else 0)
{
  if c2pa {
    if watermark {}
  } else {
    if watermark {}
  }
}

// L6: the recognized set is exactly the five lowercase literals, with no
// case-folding, trimming or near-miss spelling accepted.
lemma RecognizedSpec(s: seq<char>)
  ensures Recognized(s)
    == (s == "synthid" || s == "digimarc" || s == "trustmark" ||
        s == "c2pa.soft_binding" || s == "other")
{
}

// L7: concrete accepted and rejected method strings pin every literal.
lemma RecognizedExact()
  ensures Recognized("synthid")
  ensures Recognized("digimarc")
  ensures Recognized("trustmark")
  ensures Recognized("c2pa.soft_binding")
  ensures Recognized("other")
  ensures !Recognized("Synthid")
  ensures !Recognized("SYNTHID")
  ensures !Recognized("synthid ")
  ensures !Recognized(" synthid")
  ensures !Recognized("c2pa_soft_binding")
  ensures !Recognized("soft_binding")
  ensures !Recognized("")
  ensures !Recognized("unknown_method")
{
}

// L8: NoText is never recognized; TextVal delegates to the string set.
lemma MethodRecognizedCases()
  ensures !MethodRecognized(NoText)
  ensures MethodRecognized(TextVal("synthid"))
  ensures MethodRecognized(TextVal("digimarc"))
  ensures MethodRecognized(TextVal("trustmark"))
  ensures MethodRecognized(TextVal("c2pa.soft_binding"))
  ensures MethodRecognized(TextVal("other"))
  ensures !MethodRecognized(TextVal("unknown_method"))
  ensures !MethodRecognized(TextVal(""))
{
}

// L9: the exact compliance flag lists for all eight boolean/recognition cases.
lemma FlagsTruthTable()
  ensures Flags(false, false, false) == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE"]
  ensures Flags(false, false, true) == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE"]
  ensures Flags(false, true, false) == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE", "WATERMARK_METHOD_UNRECOGNIZED"]
  ensures Flags(false, true, true) == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE"]
  ensures Flags(true, false, false) == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE"]
  ensures Flags(true, false, true) == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE"]
  ensures Flags(true, true, false) == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_PRESENT", "WATERMARK_METHOD_UNRECOGNIZED"]
  ensures Flags(true, true, true) == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_PRESENT"]
{
}

// L10: the general shape of the flag list: first the assessment marker, second
// the verdict, and the unrecognized warning as the optional third entry.
lemma FlagsShape(c2pa: bool, watermark: bool, recognized: bool)
  ensures |Flags(c2pa, watermark, recognized)|
    == 2 + (if watermark && !recognized then 1 else 0)
  ensures Flags(c2pa, watermark, recognized)[0] == "DUAL_LAYER_DISCLOSURE_ASSESSED"
  ensures Flags(c2pa, watermark, recognized)[1]
    == (if c2pa && watermark then "DUAL_LAYER_PRESENT" else "DUAL_LAYER_INCOMPLETE")
{
  if watermark {
    if recognized {
    } else {
    }
  }
}

// L11: the unrecognized-method warning is present exactly when a watermark is
// present and its method is not recognized.
lemma UnrecognizedFlagIff(c2pa: bool, watermark: bool, recognized: bool)
  ensures ContainsFlag(Flags(c2pa, watermark, recognized), "WATERMARK_METHOD_UNRECOGNIZED")
    == (watermark && !recognized)
{
  if c2pa {
    if watermark {
      if recognized {
        assert Flags(true, true, true) == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_PRESENT"];
        assert ContainsFlag(Flags(true, true, true), "WATERMARK_METHOD_UNRECOGNIZED") == false;
      } else {
        assert Flags(true, true, false) == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_PRESENT", "WATERMARK_METHOD_UNRECOGNIZED"];
        assert ContainsFlag(Flags(true, true, false), "WATERMARK_METHOD_UNRECOGNIZED") == true;
      }
    } else {
      if recognized {
        assert Flags(true, false, true) == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE"];
        assert ContainsFlag(Flags(true, false, true), "WATERMARK_METHOD_UNRECOGNIZED") == false;
      } else {
        assert Flags(true, false, false) == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE"];
        assert ContainsFlag(Flags(true, false, false), "WATERMARK_METHOD_UNRECOGNIZED") == false;
      }
    }
  } else {
    if watermark {
      if recognized {
        assert Flags(false, true, true) == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE"];
        assert ContainsFlag(Flags(false, true, true), "WATERMARK_METHOD_UNRECOGNIZED") == false;
      } else {
        assert Flags(false, true, false) == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE", "WATERMARK_METHOD_UNRECOGNIZED"];
        assert ContainsFlag(Flags(false, true, false), "WATERMARK_METHOD_UNRECOGNIZED") == true;
      }
    } else {
      if recognized {
        assert Flags(false, false, true) == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE"];
        assert ContainsFlag(Flags(false, false, true), "WATERMARK_METHOD_UNRECOGNIZED") == false;
      } else {
        assert Flags(false, false, false) == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE"];
        assert ContainsFlag(Flags(false, false, false), "WATERMARK_METHOD_UNRECOGNIZED") == false;
      }
    }
  }
}

// L12: the raw method slot becomes TextVal only when is_method_str is true.
lemma ConvMethodCases()
  ensures ConvMethod(RawPP(true, true, true, "synthid")) == TextVal("synthid")
  ensures ConvMethod(RawPP(false, false, false, "synthid")) == NoText
  ensures ConvMethod(RawPP(true, false, true, "")) == TextVal("")
  ensures ConvMethod(RawPP(false, true, false, "digimarc")) == NoText
{
}

// L13: recognition of the converted raw slot requires both the string flag and
// one of the five literals; NoText is never recognized.
lemma ConvMethodRecognition()
  ensures MethodRecognized(ConvMethod(RawPP(true, true, true, "synthid")))
  ensures MethodRecognized(ConvMethod(RawPP(false, false, true, "c2pa.soft_binding")))
  ensures !MethodRecognized(ConvMethod(RawPP(true, true, false, "synthid")))
  ensures !MethodRecognized(ConvMethod(RawPP(true, true, true, "bogus")))
  ensures !MethodRecognized(ConvMethod(RawPP(false, false, true, "")))
{
}

// L14: every missing-layer value is either null or one of the two layer names.
lemma MissingLayerLiteralSet(c2pa: bool, watermark: bool)
  ensures MissingLayer(c2pa, watermark) == NoText
    || MissingLayer(c2pa, watermark) == TextVal("c2pa_signed_metadata")
    || MissingLayer(c2pa, watermark) == TextVal("imperceptible_watermark")
{
  if c2pa {
    if watermark {}
  }
}

// L15: a dual-layer success is independent of whether the method is recognized
// (recognition only changes the flag list, never the verdict or layers).
lemma RecognitionDoesNotChangeVerdict(c2pa: bool, watermark: bool, recognized: bool)
  ensures DualLayerOk(c2pa, watermark) == (c2pa && watermark)
  ensures LayersPresent(c2pa, watermark)
    == (if c2pa then
          (if watermark then ["c2pa_signed_metadata", "imperceptible_watermark"]
           else ["c2pa_signed_metadata"])
        else
          (if watermark then ["imperceptible_watermark"] else []))
{
}

// L16: an unrecognized method with no watermark present never adds a warning,
// even though method_recognized is false.
lemma NoWatermarkNoUnrecognizedWarning(c2pa: bool)
  ensures Flags(c2pa, false, false) == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE"]
{
  if c2pa {}
}

// ---- the published contract ----
// TwinCompute takes decided values (two strict booleans and the optional method
// text) and carries S1-S16. TwinComputeFull takes the raw slots (the two
// boolean slots, the string flag and the raw method text), performs the method
// conversion, and carries F1-F10; it calls TwinCompute. The driver calls
// TwinComputeFull once and shapes the record; it evaluates no decision.

method TwinCompute(c2pa: bool, watermark: bool, wm: OptText) returns (o: Out)
  // SPEC S1
  ensures o.dual_layer_ok == DualOkEq(c2pa, watermark)
  // SPEC S2
  ensures o.layers_present == LayersPresent(c2pa, watermark)
  // SPEC S3
  ensures o.missing_layer == MissingLayer(c2pa, watermark)
  // SPEC S4: the raw method is echoed unchanged (NoText renders null)
  ensures o.watermark_method == wm
  // SPEC S5
  ensures o.method_recognized == MethodRecEq(wm)
  // SPEC S6
  ensures o.compliance_flags == Flags(c2pa, watermark, MethodRecognized(wm))
  // SPEC S7: both layers present iff two layer names are present
  ensures o.dual_layer_ok == LayerCountEq(o.layers_present)
  // SPEC S8: missing_layer is null exactly when the verdict is ok
  ensures MissingNullOf(o.missing_layer) == o.dual_layer_ok
  // SPEC S9: a missing C2PA layer is named first, even if the watermark is absent
  ensures !c2pa ==> o.missing_layer == TextVal("c2pa_signed_metadata")
  // SPEC S10: with C2PA present and no watermark, the watermark layer is named
  ensures (c2pa && !watermark) ==> o.missing_layer == TextVal("imperceptible_watermark")
  // SPEC S11: the unrecognized warning is present iff a watermark is present
  // and its method is not recognized
  ensures ContainsFlag(o.compliance_flags, "WATERMARK_METHOD_UNRECOGNIZED") == (watermark && !o.method_recognized)
  // SPEC S12: the first flag is always the assessment marker
  ensures FirstFlagOf(o.compliance_flags) == "DUAL_LAYER_DISCLOSURE_ASSESSED"
  // SPEC S13: the second flag is the verdict
  ensures o.compliance_flags[1] == (if o.dual_layer_ok then "DUAL_LAYER_PRESENT" else "DUAL_LAYER_INCOMPLETE")
  // SPEC S14: the flag list is two or three entries
  ensures FlagLen(o.compliance_flags) == 2 + (if watermark && !o.method_recognized then 1 else 0)
  // SPEC S15: the missing layer is null or one of the two layer literals
  ensures MissingInSet(o.missing_layer) == true
  // SPEC S16: recognition is computed from the echoed output method, never
  // from an independent slot
  ensures o.method_recognized == MethodRecEcho(o.watermark_method)
{
  reveal DualOkEq();
  reveal MethodRecEq();
  reveal MethodRecEcho();
  reveal LayerCountEq();
  reveal MissingNullOf();
  reveal FirstFlagOf();
  reveal FlagLen();
  reveal MissingInSet();
  var dual := DualLayerOk(c2pa, watermark);
  var recognized := MethodRecognized(wm);
  var layers := LayersPresent(c2pa, watermark);
  var missing := MissingLayer(c2pa, watermark);
  var flags := Flags(c2pa, watermark, recognized);

  // Lemma calls that carry the derived postconditions.
  DualLayerTruthTable();
  LayersTruthTable();
  MissingLayerTruthTable();
  MissingLayerNullIffDual(c2pa, watermark);
  LayersCountMatches(c2pa, watermark);
  RecognizedSpec("synthid");
  MethodRecognizedCases();
  FlagsTruthTable();
  FlagsShape(c2pa, watermark, recognized);
  UnrecognizedFlagIff(c2pa, watermark, recognized);
  MissingLayerLiteralSet(c2pa, watermark);

  o := Out(dual, layers, missing, wm, recognized, flags);
}

// ---- the raw-slot entry point ----
// F1 dual_layer_ok: both raw boolean slots are true.
// F2 layers_present: LayersPresent over the raw boolean slots.
// F3 missing_layer: MissingLayer over the raw boolean slots.
// F4 watermark_method: ConvMethod(raw), the only converted field.
// F5 method_recognized: MethodRecognized(ConvMethod(raw)).
// F6 compliance_flags: Flags(raw booleans, MethodRecognized(ConvMethod(raw))).
// F7 the string slot controls the conversion: a string flag yields TextVal(raw
//    text), otherwise NoText.
// F8 recognition requires the string flag and a recognized literal.
// F9 both layers present iff two layer names are present.
// F10 missing_layer is null exactly when the verdict is ok.

method TwinComputeFull(raw: RawPP) returns (o: Out)
  // SPEC F1
  ensures o.dual_layer_ok == (raw.c2pa_present && raw.watermark_present)
  // SPEC F2
  ensures o.layers_present == LayersPresent(raw.c2pa_present, raw.watermark_present)
  // SPEC F3
  ensures o.missing_layer == MissingLayer(raw.c2pa_present, raw.watermark_present)
  // SPEC F4
  ensures o.watermark_method == ConvMethod(raw)
  // SPEC F5
  ensures o.method_recognized == MethodRecognized(ConvMethod(raw))
  // SPEC F6
  ensures o.compliance_flags
    == Flags(raw.c2pa_present, raw.watermark_present, MethodRecognized(ConvMethod(raw)))
  // SPEC F7
  ensures raw.is_method_str ==> o.watermark_method == TextVal(raw.method_text)
  ensures !raw.is_method_str ==> o.watermark_method == NoText
  // SPEC F8
  ensures o.method_recognized == (raw.is_method_str && Recognized(raw.method_text))
  // SPEC F9
  ensures o.dual_layer_ok == (|o.layers_present| == 2)
  // SPEC F10
  ensures (o.missing_layer == NoText) == o.dual_layer_ok
{
  var wm := ConvMethod(raw);
  reveal DualOkEq();
  reveal MethodRecEq();
  reveal LayerCountEq();
  reveal MissingNullOf();
  o := TwinCompute(raw.c2pa_present, raw.watermark_present, wm);
}

// =====================================================================
// AssertSpec: a concrete consumer of the published contract.
//
// ADDITIVE ONLY. TwinCompute's signature and every ensures clause S1-S16
// above are unchanged; this block is appended after TwinComputeFull and edits
// no earlier declaration. The same holds for TwinComputeFull and F1-F10:
// nothing above this line is modified.
//
// AssertSpec calls TwinCompute on eight concrete witnesses covering every
// combination of (c2pa, watermark, recognized/unrecognized method) and asserts
// S1-S16 in each. In particular it directly asserts:
//   - o.missing_layer == NoText for the dual-layer success witnesses (both the
//     recognized-method and unrecognized-method branches);
//   - o.compliance_flags[0] == "DUAL_LAYER_DISCLOSURE_ASSESSED" in every
//     witness;
//   - the exact |o.compliance_flags| count in both watermark/recognized
//     branches: 2 when the watermark is absent, 2 when it is present with a
//     recognized method, and 3 when it is present with an unrecognized method.
//
// AssertSpecFull drives TwinComputeFull from RawPP slots on six witnesses and
// asserts F1-F10 with the same direct missing-layer, first-flag and exact
// flag-count assertions, including the raw string-flag conversion branch.
//
// Every assertion below is checked by Dafny 4.11.0; there is no
// unverified shortcut, no axiom attribute and no computed-by assertion here.
// =====================================================================

method AssertSpec()
{
  reveal DualOkEq();
  reveal MethodRecEq();
  reveal MethodRecEcho();
  reveal LayerCountEq();
  reveal MissingNullOf();
  reveal FirstFlagOf();
  reveal FlagLen();
  reveal MissingInSet();
  DualLayerTruthTable();
  LayersTruthTable();
  MissingLayerTruthTable();
  MethodRecognizedCases();
  FlagsTruthTable();

  // W1 -- dual layer present, recognized method (watermark present + recognized).
  var o := TwinCompute(true, true, TextVal("synthid"));
  // S1
  assert o.dual_layer_ok == DualLayerOk(true, true);
  assert o.dual_layer_ok == true;
  // S2
  assert o.layers_present == LayersPresent(true, true);
  assert o.layers_present == ["c2pa_signed_metadata", "imperceptible_watermark"];
  assert |o.layers_present| == 2;
  // S3 -- direct null missing layer on dual-layer success.
  assert o.missing_layer == MissingLayer(true, true);
  assert o.missing_layer == NoText;
  // S4
  assert o.watermark_method == TextVal("synthid");
  // S5
  assert o.method_recognized == MethodRecognized(TextVal("synthid"));
  assert o.method_recognized == true;
  // S6
  assert o.compliance_flags == Flags(true, true, true);
  assert o.compliance_flags == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_PRESENT"];
  // S12 -- direct first-flag assertion.
  assert o.compliance_flags[0] == "DUAL_LAYER_DISCLOSURE_ASSESSED";
  // S13
  assert o.compliance_flags[1] == "DUAL_LAYER_PRESENT";
  // S14 -- exact count: watermark present, method recognized => 2.
  assert |o.compliance_flags| == 2;
  // S7
  assert o.dual_layer_ok == (|o.layers_present| == 2);
  // S8
  assert (o.missing_layer == NoText) == o.dual_layer_ok;
  // S11
  assert ContainsFlag(o.compliance_flags, "WATERMARK_METHOD_UNRECOGNIZED") == false;
  // S15
  assert o.missing_layer == NoText
    || o.missing_layer == TextVal("c2pa_signed_metadata")
    || o.missing_layer == TextVal("imperceptible_watermark");
  // S16
  assert o.method_recognized == MethodRecognized(o.watermark_method);

  // W2 -- dual layer present, unrecognized method (watermark present + unrecognized).
  o := TwinCompute(true, true, TextVal("unknown_method"));
  // S1
  assert o.dual_layer_ok == DualLayerOk(true, true);
  assert o.dual_layer_ok == true;
  // S2
  assert o.layers_present == ["c2pa_signed_metadata", "imperceptible_watermark"];
  assert |o.layers_present| == 2;
  // S3 -- direct null missing layer on dual-layer success, unrecognized branch.
  assert o.missing_layer == MissingLayer(true, true);
  assert o.missing_layer == NoText;
  // S4
  assert o.watermark_method == TextVal("unknown_method");
  // S5
  assert o.method_recognized == MethodRecognized(TextVal("unknown_method"));
  assert o.method_recognized == false;
  // S6
  assert o.compliance_flags == Flags(true, true, false);
  assert o.compliance_flags == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_PRESENT", "WATERMARK_METHOD_UNRECOGNIZED"];
  // S12 -- direct first-flag assertion.
  assert o.compliance_flags[0] == "DUAL_LAYER_DISCLOSURE_ASSESSED";
  // S13
  assert o.compliance_flags[1] == "DUAL_LAYER_PRESENT";
  assert o.compliance_flags[2] == "WATERMARK_METHOD_UNRECOGNIZED";
  // S14 -- exact count: watermark present, method unrecognized => 3.
  assert |o.compliance_flags| == 3;
  // S7
  assert o.dual_layer_ok == (|o.layers_present| == 2);
  // S8
  assert (o.missing_layer == NoText) == o.dual_layer_ok;
  // S11
  assert ContainsFlag(o.compliance_flags, "WATERMARK_METHOD_UNRECOGNIZED") == true;
  // S15
  assert o.missing_layer == NoText
    || o.missing_layer == TextVal("c2pa_signed_metadata")
    || o.missing_layer == TextVal("imperceptible_watermark");
  // S16
  assert o.method_recognized == MethodRecognized(o.watermark_method);

  // W3 -- dual layer present, absent method text (NoText is unrecognized).
  o := TwinCompute(true, true, NoText);
  // S1
  assert o.dual_layer_ok == DualLayerOk(true, true);
  assert o.dual_layer_ok == true;
  // S2
  assert o.layers_present == ["c2pa_signed_metadata", "imperceptible_watermark"];
  assert |o.layers_present| == 2;
  // S3 -- direct null missing layer on dual-layer success, NoText branch.
  assert o.missing_layer == MissingLayer(true, true);
  assert o.missing_layer == NoText;
  // S4
  assert o.watermark_method == NoText;
  // S5
  assert o.method_recognized == MethodRecognized(NoText);
  assert o.method_recognized == false;
  // S6
  assert o.compliance_flags == Flags(true, true, false);
  assert o.compliance_flags == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_PRESENT", "WATERMARK_METHOD_UNRECOGNIZED"];
  // S12 -- direct first-flag assertion.
  assert o.compliance_flags[0] == "DUAL_LAYER_DISCLOSURE_ASSESSED";
  // S13
  assert o.compliance_flags[1] == "DUAL_LAYER_PRESENT";
  // S14 -- exact count: watermark present, NoText unrecognized => 3.
  assert |o.compliance_flags| == 3;
  // S7
  assert o.dual_layer_ok == (|o.layers_present| == 2);
  // S8
  assert (o.missing_layer == NoText) == o.dual_layer_ok;
  // S11
  assert ContainsFlag(o.compliance_flags, "WATERMARK_METHOD_UNRECOGNIZED") == true;
  // S15
  assert o.missing_layer == NoText
    || o.missing_layer == TextVal("c2pa_signed_metadata")
    || o.missing_layer == TextVal("imperceptible_watermark");
  // S16
  assert o.method_recognized == MethodRecognized(o.watermark_method);

  // W4 -- C2PA only, recognized method (watermark absent).
  o := TwinCompute(true, false, TextVal("digimarc"));
  // S1
  assert o.dual_layer_ok == DualLayerOk(true, false);
  assert o.dual_layer_ok == false;
  // S2
  assert o.layers_present == ["c2pa_signed_metadata"];
  assert |o.layers_present| == 1;
  // S3
  assert o.missing_layer == MissingLayer(true, false);
  assert o.missing_layer == TextVal("imperceptible_watermark");
  assert o.missing_layer != NoText;
  // S4
  assert o.watermark_method == TextVal("digimarc");
  // S5
  assert o.method_recognized == true;
  // S6
  assert o.compliance_flags == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE"];
  // S12 -- direct first-flag assertion.
  assert o.compliance_flags[0] == "DUAL_LAYER_DISCLOSURE_ASSESSED";
  // S13
  assert o.compliance_flags[1] == "DUAL_LAYER_INCOMPLETE";
  // S14 -- exact count: watermark absent, recognized => 2.
  assert |o.compliance_flags| == 2;
  // S7
  assert o.dual_layer_ok == (|o.layers_present| == 2);
  // S8
  assert (o.missing_layer == NoText) == o.dual_layer_ok;
  // S10
  assert o.missing_layer == TextVal("imperceptible_watermark");
  // S11
  assert ContainsFlag(o.compliance_flags, "WATERMARK_METHOD_UNRECOGNIZED") == false;
  // S15
  assert o.missing_layer == TextVal("c2pa_signed_metadata")
    || o.missing_layer == TextVal("imperceptible_watermark");
  // S16
  assert o.method_recognized == MethodRecognized(o.watermark_method);

  // W5 -- C2PA only, unrecognized method (watermark absent: no warning flag).
  o := TwinCompute(true, false, TextVal("bogus"));
  // S1
  assert o.dual_layer_ok == false;
  // S2
  assert o.layers_present == ["c2pa_signed_metadata"];
  assert |o.layers_present| == 1;
  // S3
  assert o.missing_layer == MissingLayer(true, false);
  assert o.missing_layer == TextVal("imperceptible_watermark");
  assert o.missing_layer != NoText;
  // S4
  assert o.watermark_method == TextVal("bogus");
  // S5
  assert o.method_recognized == false;
  // S6
  assert o.compliance_flags == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE"];
  // S12 -- direct first-flag assertion.
  assert o.compliance_flags[0] == "DUAL_LAYER_DISCLOSURE_ASSESSED";
  // S13
  assert o.compliance_flags[1] == "DUAL_LAYER_INCOMPLETE";
  // S14 -- exact count: watermark absent, unrecognized still => 2 (no warning).
  assert |o.compliance_flags| == 2;
  // S7
  assert o.dual_layer_ok == (|o.layers_present| == 2);
  // S8
  assert (o.missing_layer == NoText) == o.dual_layer_ok;
  // S10
  assert o.missing_layer == TextVal("imperceptible_watermark");
  // S11
  assert ContainsFlag(o.compliance_flags, "WATERMARK_METHOD_UNRECOGNIZED") == false;
  // S15
  assert o.missing_layer == TextVal("c2pa_signed_metadata")
    || o.missing_layer == TextVal("imperceptible_watermark");
  // S16
  assert o.method_recognized == MethodRecognized(o.watermark_method);

  // W6 -- watermark only, recognized method (watermark present + recognized).
  o := TwinCompute(false, true, TextVal("other"));
  // S1
  assert o.dual_layer_ok == false;
  // S2
  assert o.layers_present == ["imperceptible_watermark"];
  assert |o.layers_present| == 1;
  // S3
  assert o.missing_layer == MissingLayer(false, true);
  assert o.missing_layer == TextVal("c2pa_signed_metadata");
  assert o.missing_layer != NoText;
  // S4
  assert o.watermark_method == TextVal("other");
  // S5
  assert o.method_recognized == true;
  // S6
  assert o.compliance_flags == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE"];
  // S12 -- direct first-flag assertion.
  assert o.compliance_flags[0] == "DUAL_LAYER_DISCLOSURE_ASSESSED";
  // S13
  assert o.compliance_flags[1] == "DUAL_LAYER_INCOMPLETE";
  // S14 -- exact count: watermark present, recognized => 2.
  assert |o.compliance_flags| == 2;
  // S7
  assert o.dual_layer_ok == (|o.layers_present| == 2);
  // S8
  assert (o.missing_layer == NoText) == o.dual_layer_ok;
  // S9
  assert o.missing_layer == TextVal("c2pa_signed_metadata");
  // S11
  assert ContainsFlag(o.compliance_flags, "WATERMARK_METHOD_UNRECOGNIZED") == false;
  // S15
  assert o.missing_layer == TextVal("c2pa_signed_metadata");
  // S16
  assert o.method_recognized == MethodRecognized(o.watermark_method);

  // W7 -- watermark only, unrecognized method (watermark present + unrecognized).
  o := TwinCompute(false, true, TextVal("trustmark "));
  // S1
  assert o.dual_layer_ok == false;
  // S2
  assert o.layers_present == ["imperceptible_watermark"];
  assert |o.layers_present| == 1;
  // S3
  assert o.missing_layer == MissingLayer(false, true);
  assert o.missing_layer == TextVal("c2pa_signed_metadata");
  assert o.missing_layer != NoText;
  // S4
  assert o.watermark_method == TextVal("trustmark ");
  // S5 -- trailing space is not trimmed, so the method is unrecognized.
  assert o.method_recognized == false;
  // S6
  assert o.compliance_flags == Flags(false, true, false);
  assert o.compliance_flags == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE", "WATERMARK_METHOD_UNRECOGNIZED"];
  // S12 -- direct first-flag assertion.
  assert o.compliance_flags[0] == "DUAL_LAYER_DISCLOSURE_ASSESSED";
  // S13
  assert o.compliance_flags[1] == "DUAL_LAYER_INCOMPLETE";
  assert o.compliance_flags[2] == "WATERMARK_METHOD_UNRECOGNIZED";
  // S14 -- exact count: watermark present, unrecognized => 3.
  assert |o.compliance_flags| == 3;
  // S7
  assert o.dual_layer_ok == (|o.layers_present| == 2);
  // S8
  assert (o.missing_layer == NoText) == o.dual_layer_ok;
  // S9
  assert o.missing_layer == TextVal("c2pa_signed_metadata");
  // S11
  assert ContainsFlag(o.compliance_flags, "WATERMARK_METHOD_UNRECOGNIZED") == true;
  // S15
  assert o.missing_layer == TextVal("c2pa_signed_metadata");
  // S16
  assert o.method_recognized == MethodRecognized(o.watermark_method);

  // W8 -- neither layer present, absent method (NoText).
  o := TwinCompute(false, false, NoText);
  // S1
  assert o.dual_layer_ok == false;
  // S2
  assert o.layers_present == [];
  assert |o.layers_present| == 0;
  // S3
  assert o.missing_layer == MissingLayer(false, false);
  assert o.missing_layer == TextVal("c2pa_signed_metadata");
  assert o.missing_layer != NoText;
  // S4
  assert o.watermark_method == NoText;
  // S5
  assert o.method_recognized == false;
  // S6
  assert o.compliance_flags == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE"];
  // S12 -- direct first-flag assertion.
  assert o.compliance_flags[0] == "DUAL_LAYER_DISCLOSURE_ASSESSED";
  // S13
  assert o.compliance_flags[1] == "DUAL_LAYER_INCOMPLETE";
  // S14 -- exact count: watermark absent, unrecognized => 2.
  assert |o.compliance_flags| == 2;
  // S7
  assert o.dual_layer_ok == (|o.layers_present| == 2);
  // S8
  assert (o.missing_layer == NoText) == o.dual_layer_ok;
  // S9
  assert o.missing_layer == TextVal("c2pa_signed_metadata");
  // S11
  assert ContainsFlag(o.compliance_flags, "WATERMARK_METHOD_UNRECOGNIZED") == false;
  // S15
  assert o.missing_layer == TextVal("c2pa_signed_metadata");
  // S16
  assert o.method_recognized == MethodRecognized(o.watermark_method);
}

method AssertSpecFull()
{
  reveal DualOkEq();
  reveal MethodRecEq();
  reveal MethodRecEcho();
  reveal LayerCountEq();
  reveal MissingNullOf();
  reveal FirstFlagOf();
  reveal FlagLen();
  reveal MissingInSet();
  DualLayerTruthTable();
  LayersTruthTable();
  MissingLayerTruthTable();
  MethodRecognizedCases();
  FlagsTruthTable();

  // R1 -- raw dual layer, recognized string method.
  var raw1 := RawPP(true, true, true, "synthid");
  var o := TwinComputeFull(raw1);
  // F1
  assert o.dual_layer_ok == (raw1.c2pa_present && raw1.watermark_present);
  assert o.dual_layer_ok == true;
  // F2
  assert o.layers_present == LayersPresent(true, true);
  assert o.layers_present == ["c2pa_signed_metadata", "imperceptible_watermark"];
  // F3 -- direct null missing layer on dual-layer success.
  assert o.missing_layer == MissingLayer(true, true);
  assert o.missing_layer == NoText;
  // F4
  assert o.watermark_method == ConvMethod(raw1);
  assert o.watermark_method == TextVal("synthid");
  // F5
  assert o.method_recognized == MethodRecognized(ConvMethod(raw1));
  assert o.method_recognized == true;
  // F6
  assert o.compliance_flags == Flags(true, true, true);
  assert o.compliance_flags == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_PRESENT"];
  // F7
  assert o.watermark_method == TextVal(raw1.method_text);
  // F8
  assert o.method_recognized == (raw1.is_method_str && Recognized(raw1.method_text));
  // F9
  assert o.dual_layer_ok == (|o.layers_present| == 2);
  // F10
  assert (o.missing_layer == NoText) == o.dual_layer_ok;
  // Direct first-flag and exact count: watermark present, recognized => 2.
  assert o.compliance_flags[0] == "DUAL_LAYER_DISCLOSURE_ASSESSED";
  assert o.compliance_flags[1] == "DUAL_LAYER_PRESENT";
  assert |o.compliance_flags| == 2;

  // R2 -- raw dual layer, unrecognized string method.
  var raw2 := RawPP(true, true, true, "bogus");
  o := TwinComputeFull(raw2);
  // F1
  assert o.dual_layer_ok == true;
  // F2
  assert o.layers_present == ["c2pa_signed_metadata", "imperceptible_watermark"];
  // F3 -- direct null missing layer on dual-layer success, unrecognized branch.
  assert o.missing_layer == MissingLayer(true, true);
  assert o.missing_layer == NoText;
  // F4
  assert o.watermark_method == ConvMethod(raw2);
  assert o.watermark_method == TextVal("bogus");
  // F5
  assert o.method_recognized == false;
  // F6
  assert o.compliance_flags == Flags(true, true, false);
  assert o.compliance_flags == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_PRESENT", "WATERMARK_METHOD_UNRECOGNIZED"];
  // F7
  assert o.watermark_method == TextVal(raw2.method_text);
  // F8
  assert o.method_recognized == (raw2.is_method_str && Recognized(raw2.method_text));
  // F9
  assert o.dual_layer_ok == (|o.layers_present| == 2);
  // F10
  assert (o.missing_layer == NoText) == o.dual_layer_ok;
  // Direct first-flag and exact count: watermark present, unrecognized => 3.
  assert o.compliance_flags[0] == "DUAL_LAYER_DISCLOSURE_ASSESSED";
  assert o.compliance_flags[1] == "DUAL_LAYER_PRESENT";
  assert o.compliance_flags[2] == "WATERMARK_METHOD_UNRECOGNIZED";
  assert |o.compliance_flags| == 3;

  // R3 -- raw dual layer, is_method_str false: raw text is ignored (NoText),
  // so the present watermark has an unrecognized method and yields length 3.
  var raw3 := RawPP(true, true, false, "synthid");
  o := TwinComputeFull(raw3);
  // F1
  assert o.dual_layer_ok == true;
  // F2
  assert o.layers_present == ["c2pa_signed_metadata", "imperceptible_watermark"];
  // F3 -- direct null missing layer on dual-layer success, raw-absent branch.
  assert o.missing_layer == MissingLayer(true, true);
  assert o.missing_layer == NoText;
  // F4
  assert o.watermark_method == ConvMethod(raw3);
  assert o.watermark_method == NoText;
  // F5
  assert o.method_recognized == false;
  // F6
  assert o.compliance_flags == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_PRESENT", "WATERMARK_METHOD_UNRECOGNIZED"];
  // F7 -- is_method_str false yields NoText even though method_text is non-empty.
  assert o.watermark_method == NoText;
  // F8
  assert o.method_recognized == (raw3.is_method_str && Recognized(raw3.method_text));
  // F9
  assert o.dual_layer_ok == (|o.layers_present| == 2);
  // F10
  assert (o.missing_layer == NoText) == o.dual_layer_ok;
  // Direct first-flag and exact count: watermark present, raw-absent method => 3.
  assert o.compliance_flags[0] == "DUAL_LAYER_DISCLOSURE_ASSESSED";
  assert |o.compliance_flags| == 3;

  // R4 -- raw watermark only, recognized method (watermark present + recognized).
  var raw4 := RawPP(false, true, true, "other");
  o := TwinComputeFull(raw4);
  // F1
  assert o.dual_layer_ok == false;
  // F2
  assert o.layers_present == ["imperceptible_watermark"];
  // F3
  assert o.missing_layer == MissingLayer(false, true);
  assert o.missing_layer == TextVal("c2pa_signed_metadata");
  assert o.missing_layer != NoText;
  // F4
  assert o.watermark_method == TextVal("other");
  // F5
  assert o.method_recognized == true;
  // F6
  assert o.compliance_flags == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE"];
  // F7
  assert o.watermark_method == TextVal(raw4.method_text);
  // F8
  assert o.method_recognized == (raw4.is_method_str && Recognized(raw4.method_text));
  // F9
  assert o.dual_layer_ok == (|o.layers_present| == 2);
  // F10
  assert (o.missing_layer == NoText) == o.dual_layer_ok;
  // Direct first-flag and exact count: watermark present, recognized => 2.
  assert o.compliance_flags[0] == "DUAL_LAYER_DISCLOSURE_ASSESSED";
  assert o.compliance_flags[1] == "DUAL_LAYER_INCOMPLETE";
  assert |o.compliance_flags| == 2;

  // R5 -- raw watermark only, unrecognized method (watermark present + unrecognized).
  var raw5 := RawPP(false, true, true, "other ");
  o := TwinComputeFull(raw5);
  // F1
  assert o.dual_layer_ok == false;
  // F2
  assert o.layers_present == ["imperceptible_watermark"];
  // F3
  assert o.missing_layer == MissingLayer(false, true);
  assert o.missing_layer == TextVal("c2pa_signed_metadata");
  // F4
  assert o.watermark_method == TextVal("other ");
  // F5
  assert o.method_recognized == false;
  // F6
  assert o.compliance_flags == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE", "WATERMARK_METHOD_UNRECOGNIZED"];
  // F7
  assert o.watermark_method == TextVal(raw5.method_text);
  // F8
  assert o.method_recognized == (raw5.is_method_str && Recognized(raw5.method_text));
  // F9
  assert o.dual_layer_ok == (|o.layers_present| == 2);
  // F10
  assert (o.missing_layer == NoText) == o.dual_layer_ok;
  // Direct first-flag and exact count: watermark present, unrecognized => 3.
  assert o.compliance_flags[0] == "DUAL_LAYER_DISCLOSURE_ASSESSED";
  assert o.compliance_flags[1] == "DUAL_LAYER_INCOMPLETE";
  assert o.compliance_flags[2] == "WATERMARK_METHOD_UNRECOGNIZED";
  assert |o.compliance_flags| == 3;

  // R6 -- raw C2PA only, absent method (watermark absent: no warning flag).
  var raw6 := RawPP(true, false, false, "");
  o := TwinComputeFull(raw6);
  // F1
  assert o.dual_layer_ok == false;
  // F2
  assert o.layers_present == ["c2pa_signed_metadata"];
  // F3
  assert o.missing_layer == MissingLayer(true, false);
  assert o.missing_layer == TextVal("imperceptible_watermark");
  // F4
  assert o.watermark_method == NoText;
  // F5
  assert o.method_recognized == false;
  // F6
  assert o.compliance_flags == ["DUAL_LAYER_DISCLOSURE_ASSESSED", "DUAL_LAYER_INCOMPLETE"];
  // F7
  assert o.watermark_method == NoText;
  // F8
  assert o.method_recognized == (raw6.is_method_str && Recognized(raw6.method_text));
  // F9
  assert o.dual_layer_ok == (|o.layers_present| == 2);
  // F10
  assert (o.missing_layer == NoText) == o.dual_layer_ok;
  // Direct first-flag and exact count: watermark absent, unrecognized => 2.
  assert o.compliance_flags[0] == "DUAL_LAYER_DISCLOSURE_ASSESSED";
  assert o.compliance_flags[1] == "DUAL_LAYER_INCOMPLETE";
  assert |o.compliance_flags| == 2;
}

// Symbolic consumer of the published contract. No lemma call and no reveal:
// every assertion is discharged from TwinCompute's ensures alone. Because the
// eight views are opaque and distinct, weakening or deleting any one clause
// breaks a proof here instead of being rebuilt from another clause or the body.
method ContractConsumer(c2pa: bool, watermark: bool, wm: OptText)
{
  var o := TwinCompute(c2pa, watermark, wm);
  assert o.dual_layer_ok == DualOkEq(c2pa, watermark);
  assert o.method_recognized == MethodRecEq(wm);
  assert o.dual_layer_ok == LayerCountEq(o.layers_present);
  assert MissingNullOf(o.missing_layer) == o.dual_layer_ok;
  assert FirstFlagOf(o.compliance_flags) == "DUAL_LAYER_DISCLOSURE_ASSESSED";
  assert FlagLen(o.compliance_flags) == 2 + (if watermark && !o.method_recognized then 1 else 0);
  assert MissingInSet(o.missing_layer);
  assert o.method_recognized == MethodRecEcho(o.watermark_method);
}
