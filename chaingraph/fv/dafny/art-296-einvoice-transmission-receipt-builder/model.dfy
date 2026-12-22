// Target: art-296-einvoice-transmission-receipt-builder
// Dafny Dafny full run, WorkBuddy paste 564 (2026-12-10).
//
// Exact-value model of compute(pp)'s output_payload. Strings are seq<char>,
// flags are bool. NO float types anywhere.
// TwinCompute pins the decision values; its SPEC S1-S23 ensures are the lines
// the mutation gate weakens. TwinComputeFull takes the raw inputs as type tags
// plus values, performs every check and decision itself, then calls TwinCompute.
// No assume, no axioms, no verify false, no quantifiers in method bodies.

datatype OptStr = NoStr | Str(s: seq<char>)
datatype StrSlot = StrSlot(is_str: bool, val: seq<char>)
datatype BoolSlot = BoolSlot(is_bool: bool, val: bool)
datatype GateInput = GateInput(is_obj: bool, flag: BoolSlot)
datatype MandateInput = MandateInput(
  is_obj: bool,
  rc: StrSlot, af: StrSlot, mf: StrSlot,
  ps: StrSlot, tc: StrSlot, tv: StrSlot
)

const CLAIM_VERIFIED: seq<char> := "format_and_arithmetic_verified"
const CLAIM_UNVERIFIED: seq<char> := "unverified"
const RELEASE_POLICY: seq<char> := "review_required"
const RELEASE_ROLE: seq<char> := "reviewer"
const OVERRIDE_POLICY: seq<char> := "emergency_override"
const ENFORCEMENT: seq<char> := "schema_only_pending_HA-RETRO-1"
const NOT_LEGAL_ADVICE: seq<char> := "Proves the transmitted document was format-validated and VAT-arithmetic-checked. Does not certify tax compliance, legal validity, or clearance-platform acceptance."

function optOf(x: StrSlot): OptStr
{
  if x.is_str then Str(x.val) else NoStr
}

function nonempty(x: StrSlot): bool
{
  x.is_str && |x.val| > 0
}

function parsedOf(d: StrSlot, f: StrSlot): bool
{
  nonempty(d) && nonempty(f)
}

function gatePassed(g: GateInput): bool
{
  g.is_obj && g.flag.is_bool && g.flag.val
}

function emptySlot(): StrSlot
{
  StrSlot(false, "")
}

function emptyMandate(): MandateInput
{
  MandateInput(false, emptySlot(), emptySlot(), emptySlot(), emptySlot(), emptySlot(), emptySlot())
}

datatype Out = Out(
  document_sha256: OptStr,
  embedded_xml_sha256: OptStr,
  format: OptStr,
  parsed_ok: bool,
  validated: bool,
  claim_strength: seq<char>,
  format_gate_passed: bool,
  vat_gate_passed: bool,
  routed_mandate: MandateInput,
  step0_passed: bool,
  step1_passed: bool,
  step2_passed: bool,
  ha_release_policy: seq<char>,
  ha_release_role: seq<char>,
  ha_override_policy: seq<char>,
  ha_enforcement: seq<char>,
  not_legal_advice: seq<char>
)

lemma OptOfKeepsString(s: seq<char>)
  ensures optOf(StrSlot(true, s)) == Str(s)
{
}

lemma ParsedOk()
  ensures parsedOf(StrSlot(true, "aaaa"), StrSlot(true, "xrechnung"))
{
}

lemma GateTrue()
  ensures gatePassed(GateInput(true, BoolSlot(true, true)))
{
}

lemma GateFalse()
  ensures !gatePassed(GateInput(true, BoolSlot(true, false)))
{
}

method TwinCompute(
  docOut: OptStr, xmlOut: OptStr, fmtOut: OptStr,
  parsed: bool, fmtGate: bool, vatGate: bool,
  mandate: MandateInput
) returns (o: Out)
  // SPEC S1
  ensures o.document_sha256 == docOut
  // SPEC S2
  ensures o.embedded_xml_sha256 == xmlOut
  // SPEC S3
  ensures o.format == fmtOut
  // SPEC S4
  ensures o.parsed_ok == parsed
  // SPEC S5
  ensures o.format_gate_passed == fmtGate
  // SPEC S6
  ensures o.vat_gate_passed == vatGate
  // SPEC S7
  ensures o.validated == (parsed && fmtGate && vatGate)
  // SPEC S8
  ensures o.claim_strength == (if o.validated then CLAIM_VERIFIED else CLAIM_UNVERIFIED)
  // SPEC S9
  ensures o.step0_passed == fmtGate
  // SPEC S10
  ensures o.step1_passed == vatGate
  // SPEC S11
  ensures o.step2_passed == true
  // SPEC S12
  ensures o.routed_mandate == mandate
  // SPEC S13
  ensures o.validated ==> o.claim_strength == CLAIM_VERIFIED
  // SPEC S14
  ensures !o.validated ==> o.claim_strength == CLAIM_UNVERIFIED
  // SPEC S15
  ensures o.validated ==> (o.format_gate_passed && o.vat_gate_passed && o.parsed_ok)
  // SPEC S16
  ensures !o.format_gate_passed ==> !o.validated
  // SPEC S17
  ensures !o.vat_gate_passed ==> !o.validated
  // SPEC S18
  ensures !o.parsed_ok ==> !o.validated
  // SPEC S19
  ensures o.ha_release_policy == RELEASE_POLICY
  // SPEC S20
  ensures o.ha_release_role == RELEASE_ROLE
  // SPEC S21
  ensures o.ha_override_policy == OVERRIDE_POLICY
  // SPEC S22
  ensures o.ha_enforcement == ENFORCEMENT
  // SPEC S23
  ensures o.not_legal_advice == NOT_LEGAL_ADVICE
{
  var v: bool := parsed && fmtGate && vatGate;
  var c: seq<char> := if v then CLAIM_VERIFIED else CLAIM_UNVERIFIED;
  o := Out(docOut, xmlOut, fmtOut, parsed, v, c, fmtGate, vatGate, mandate,
    fmtGate, vatGate, true, RELEASE_POLICY, RELEASE_ROLE,
    OVERRIDE_POLICY, ENFORCEMENT, NOT_LEGAL_ADVICE);
}

method TwinComputeFull(
  doc: StrSlot, xml: StrSlot, fmt: StrSlot,
  fv: GateInput, vv: GateInput, rm: MandateInput
) returns (o: Out)
  ensures o.document_sha256 == optOf(doc)
  ensures o.embedded_xml_sha256 == optOf(xml)
  ensures o.format == optOf(fmt)
  ensures o.parsed_ok == parsedOf(doc, fmt)
  ensures o.format_gate_passed == gatePassed(fv)
  ensures o.vat_gate_passed == gatePassed(vv)
  ensures o.validated == (parsedOf(doc, fmt) && gatePassed(fv) && gatePassed(vv))
  ensures o.claim_strength == (if o.validated then CLAIM_VERIFIED else CLAIM_UNVERIFIED)
  ensures o.routed_mandate == rm
{
  var d: OptStr := optOf(doc);
  var x: OptStr := optOf(xml);
  var f: OptStr := optOf(fmt);
  var p: bool := parsedOf(doc, fmt);
  var fg: bool := gatePassed(fv);
  var vg: bool := gatePassed(vv);
  o := TwinCompute(d, x, f, p, fg, vg, rm);
}

method AssertSpec(
  docOut: OptStr, xmlOut: OptStr, fmtOut: OptStr,
  parsed: bool, fmtGate: bool, vatGate: bool, mandate: MandateInput
)
{
  var o := TwinCompute(docOut, xmlOut, fmtOut, parsed, fmtGate, vatGate, mandate);
  assert o.document_sha256 == docOut;
  assert o.embedded_xml_sha256 == xmlOut;
  assert o.format == fmtOut;
  assert o.parsed_ok == parsed;
  assert o.format_gate_passed == fmtGate;
  assert o.vat_gate_passed == vatGate;
  assert o.validated == (parsed && fmtGate && vatGate);
  assert o.claim_strength == (if o.validated then CLAIM_VERIFIED else CLAIM_UNVERIFIED);
  assert o.step0_passed == fmtGate;
  assert o.step1_passed == vatGate;
  assert o.step2_passed == true;
  assert o.routed_mandate == mandate;
  assert o.validated ==> o.claim_strength == CLAIM_VERIFIED;
  assert !o.validated ==> o.claim_strength == CLAIM_UNVERIFIED;
  assert o.validated ==> (o.format_gate_passed && o.vat_gate_passed && o.parsed_ok);
  assert !o.format_gate_passed ==> !o.validated;
  assert !o.vat_gate_passed ==> !o.validated;
  assert !o.parsed_ok ==> !o.validated;
  assert o.ha_release_policy == RELEASE_POLICY;
  assert o.ha_release_role == RELEASE_ROLE;
  assert o.ha_override_policy == OVERRIDE_POLICY;
  assert o.ha_enforcement == ENFORCEMENT;
  assert o.not_legal_advice == NOT_LEGAL_ADVICE;
}

method Witness()
{
  OptOfKeepsString("aaaa");
  ParsedOk();
  GateTrue();
  var a := TwinComputeFull(
    StrSlot(true, "aaaa"), StrSlot(false, ""), StrSlot(true, "xrechnung"),
    GateInput(true, BoolSlot(true, true)), GateInput(true, BoolSlot(true, true)),
    emptyMandate());
  assert a.validated;
  assert a.claim_strength == CLAIM_VERIFIED;
  GateFalse();
  var b := TwinComputeFull(
    StrSlot(true, "aaaa"), StrSlot(false, ""), StrSlot(true, "xrechnung"),
    GateInput(true, BoolSlot(true, true)), GateInput(true, BoolSlot(true, false)),
    emptyMandate());
  assert !b.validated;
  assert !b.vat_gate_passed;
  assert b.format_gate_passed;
  assert b.claim_strength == CLAIM_UNVERIFIED;
}
