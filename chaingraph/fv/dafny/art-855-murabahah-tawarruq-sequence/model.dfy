// Order-of-steps and rule checklist for murabahah and tawarruq structures.

const HASH_MAX_DEPTH: int := 512
const HASH_MAX_ELEMENTS: int := 1000000
const PP_MAX_DEPTH: int := 504
const PP_MAX_ELEMENTS: int := 199000
const MAX_STEPS: int := 64
const NUM_CHECKS: int := 11

const AUTHORITY_BNM: string := "BNM"
const AUTHORITY_NOTE: string := "BNM profile; other authorities may differ, not assessed"

const BNM_MURABAHAH_DOC: string := "BNM-MURABAHAH-PD-2013"
const BNM_MURABAHAH_AS_OF: string := "2013-12-23"
const BNM_MURABAHAH_PIN: string := "e9665bdc5644b1ef23b40d0d11aa06eca3366eb1a8eb49ed38d1fa7473dfb935"

const BNM_TAWARRUQ_DOC: string := "BNM-TAWARRUQ-PD028-8-2018"
const BNM_TAWARRUQ_AS_OF: string := "2018-12-28"
const BNM_TAWARRUQ_PIN: string := "5a239d878960ddf6d216f843b7a9def9dcfea38f81f09b2a511f3cf6014d8a34"

datatype JTree =
  | JLeaf(tag: int)
  | JArray(elems: seq<JTree>)
  | JObject(keys: seq<string>, vals: seq<JTree>)

datatype OptStr =
  | NoStr
  | Str(v: string)
  | BadStr

datatype OptInt =
  | NoInt
  | IntVal(v: int)
  | BadInt

datatype OptBool =
  | NoBool
  | BoolVal(v: bool)
  | BadBool

datatype OptStrVal =
  | NoneStr
  | SomeStr(v: string)

datatype StepRecIn =
  | BadStepObj
  | StepRecIn(
      keys: seq<string>,
      step: OptStr,
      t: OptInt,
      evidence_present: OptBool,
      agent_role: OptBool,
      delivery_restricted: OptBool,
      onsale_obligation: OptBool,
      promise_to_sell_third_party: OptBool,
      promise_to_sell_original_seller: OptBool,
      payment_before_contract: OptBool,
      embedded_in_sale_contract: OptBool
    )

datatype Input = Input(
  is_plain_object: bool,
  tree: JTree,
  pp_keys: seq<string>,
  authority_profile: OptStr,
  structure: OptStr,
  has_steps: bool,
  steps: seq<StepRecIn>
)

datatype StepRec = StepRec(
  step: string,
  t: int,
  evidence_present: bool,
  agent_role: bool,
  delivery_restricted: bool,
  onsale_obligation: bool,
  promise_to_sell_third_party: bool,
  promise_to_sell_original_seller: bool,
  payment_before_contract: bool,
  embedded_in_sale_contract: bool
)

datatype OptStep =
  | NoStep
  | SomeStep(rec: StepRec)

datatype HashRes =
  | HashOk
  | HashRefusal(reason: string, detail: string)

datatype ValRes =
  | ValRefusal(code: string, detail: string)
  | ValOk(structure: string, steps: seq<StepRec>)

datatype RunRes = RunRes(
  verdict: string,
  step: OptStrVal,
  reason: string
)

datatype CheckResult = CheckResult(
  check_id: string,
  kind: string,
  verdict: string,
  reason: string,
  implicated_step: OptStrVal,
  authority: string,
  doc: string,
  para: string,
  pin_sha256: string,
  as_of: string
)

datatype FirstFail = FirstFail(
  check_id: string,
  kind: string,
  step: OptStrVal,
  authority: string,
  doc: string,
  para: string
)

datatype OptFirstFail =
  | NoFail
  | SomeFail(fail: FirstFail)

datatype Output =
  | RefusedOutput(
      refusal_code: string,
      refusal_detail: string,
      supported_authorities: seq<string>,
      authority_note: string,
      not_a_shariah_ruling: bool,
      warnings: seq<string>
    )
  | AssessedOutput(
      structure: string,
      authority_profile: string,
      authority_note: string,
      not_a_shariah_ruling: bool,
      step_count: int,
      checks: seq<CheckResult>,
      order_ok: bool,
      rules_ok: bool,
      first_failing_step: OptFirstFail,
      warnings: seq<string>
    )

// ── integer formatting ──────────────────────────────────────────────────────────

function DigitChar(d: int): char
  requires 0 <= d < 10
{
  match d
  case 0 => '0' case 1 => '1' case 2 => '2' case 3 => '3' case 4 => '4'
  case 5 => '5' case 6 => '6' case 7 => '7' case 8 => '8' case _ => '9'
}

function NatToStr(n: nat): string
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else NatToStr(n / 10) + [DigitChar(n % 10)]
}

function IntToStr(n: int): string
{
  if n < 0 then "-" + NatToStr(-n) else NatToStr(n)
}

// ── hashability walk ────────────────────────────────────────────────────────────

function TreeSize(t: JTree): nat
  decreases t
{
  match t
  case JLeaf(_) => 1
  case JArray(elems) => 1 + SeqTreeSize(elems)
  case JObject(_, vals) => 1 + SeqTreeSize(vals)
}

function SeqTreeSize(xs: seq<JTree>): nat
  decreases xs
{
  if |xs| == 0 then 0 else TreeSize(xs[0]) + SeqTreeSize(xs[1..])
}

function FindHashRefusal(t: JTree, path: string, depth: int, n: int): (HashRes, int)
  decreases TreeSize(t), 0
{
  if depth > PP_MAX_DEPTH then
    (HashRefusal("REFUSED_INPUT_HASH_LIMIT", path + ": too_deep"), n)
  else
    var n1 := n + 1;
    if n1 > PP_MAX_ELEMENTS then
      (HashRefusal("REFUSED_INPUT_HASH_LIMIT", path + ": too_many_values"), n1)
    else
      match t
      case JLeaf(tag) =>
        if tag == 1 then (HashRefusal("REFUSED_INPUT_UNSAFE_NUMBER", path + ": non_finite"), n1)
        else if tag == 2 then (HashRefusal("REFUSED_INPUT_UNSAFE_NUMBER", path + ": unsafe_integer"), n1)
        else if tag == 3 then (HashRefusal("REFUSED_INPUT_UNSAFE_NUMBER", path + ": bigint"), n1)
        else (HashOk, n1)
      case JArray(elems) =>
        FindHashRefusalArr(elems, 0, path, depth + 1, n1)
      case JObject(keys, vals) =>
        FindHashRefusalObj(keys, vals, 0, path, depth + 1, n1)
}

function FindHashRefusalArr(elems: seq<JTree>, idx: nat, path: string, depth: int, n: int): (HashRes, int)
  requires idx <= |elems|
  decreases SeqTreeSize(elems[idx..]), 1
{
  if idx == |elems| then (HashOk, n)
  else
    assert elems[idx..] == [elems[idx]] + elems[idx + 1..];
    var (r, n1) := FindHashRefusal(elems[idx], path + "[" + NatToStr(idx) + "]", depth, n);
    if r.HashRefusal? then (r, n1)
    else FindHashRefusalArr(elems, idx + 1, path, depth, n1)
}

function FindHashRefusalObj(keys: seq<string>, vals: seq<JTree>, idx: nat, path: string, depth: int, n: int): (HashRes, int)
  requires idx <= |vals|
  decreases SeqTreeSize(vals[idx..]), 1
{
  if idx == |vals| then (HashOk, n)
  else
    assert vals[idx..] == [vals[idx]] + vals[idx + 1..];
    var k := if idx < |keys| then keys[idx] else "";
    var (r, n1) := FindHashRefusal(vals[idx], path + "." + k, depth, n);
    if r.HashRefusal? then (r, n1)
    else FindHashRefusalObj(keys, vals, idx + 1, path, depth, n1)
}

// ── vocabulary predicates ───────────────────────────────────────────────────────

predicate IsPpKey(k: string)
{
  k == "structure" || k == "steps" || k == "authority_profile"
}

predicate IsSupportedAuthority(a: string)
{
  a == AUTHORITY_BNM
}

predicate IsStructure(s: string)
{
  s == "murabahah" || s == "tawarruq"
}

predicate IsStepName(s: string)
{
  s == "ifi_acquires_asset" ||
  s == "wad_executed" ||
  s == "agent_purchases_asset" ||
  s == "sale_contract" ||
  s == "possession_transfer" ||
  s == "wakalah_contract" ||
  s == "onsale_contract" ||
  s == "payment_to_seller"
}

predicate IsFlagKey(k: string)
{
  k == "agent_role" ||
  k == "delivery_restricted" ||
  k == "onsale_obligation" ||
  k == "promise_to_sell_third_party" ||
  k == "promise_to_sell_original_seller" ||
  k == "payment_before_contract" ||
  k == "embedded_in_sale_contract"
}

predicate IsRecordKey(k: string)
{
  k == "step" || k == "t" || k == "evidence_present" || IsFlagKey(k)
}

function FirstUnknownPpKey(ks: seq<string>, idx: nat): int
  requires idx <= |ks|
  decreases |ks| - idx
{
  if idx == |ks| then -1
  else if !IsPpKey(ks[idx]) then idx
  else FirstUnknownPpKey(ks, idx + 1)
}

function FirstUnknownRecKey(ks: seq<string>, idx: nat): int
  requires idx <= |ks|
  decreases |ks| - idx
{
  if idx == |ks| then -1
  else if !IsRecordKey(ks[idx]) then idx
  else FirstUnknownRecKey(ks, idx + 1)
}

predicate HasStepName(seen: seq<string>, name: string)
{
  exists i | 0 <= i < |seen| :: seen[i] == name
}

function ValidateStepFlag(v: OptBool, idx: nat, key: string): OptStrVal
{
  match v
  case NoBool => NoneStr
  case BoolVal(_) => NoneStr
  case BadBool => SomeStr("steps[" + NatToStr(idx) + "]." + key + " must be a boolean when given")
}

function UnwrapFlag(v: OptBool): bool
{
  match v
  case BoolVal(b) => b
  case _ => false
}

function ValidateSteps(raw: seq<StepRecIn>, idx: nat, seen: seq<string>, acc: seq<StepRec>): ValRes
  requires idx <= |raw|
  decreases |raw| - idx
{
  if idx == |raw| then ValOk("", acc)
  else
    var r := raw[idx];
    if r.BadStepObj? then
      ValRefusal("REFUSED_STEP_RECORD", "steps[" + NatToStr(idx) + "] must be an object")
    else if FirstUnknownRecKey(r.keys, 0) >= 0 then
      ValRefusal("REFUSED_UNKNOWN_FIELD", "steps[" + NatToStr(idx) + "] carries a field outside the values-only allowlist")
    else if !r.step.Str? || !IsStepName(r.step.v) then
      ValRefusal("REFUSED_STEP_RECORD", "steps[" + NatToStr(idx) + "].step must be exactly one of the declared step names")
    else if !r.t.IntVal? || r.t.v < 0 then
      ValRefusal("REFUSED_STEP_RECORD", "steps[" + NatToStr(idx) + "].t must be a non-negative integer ordinal")
    else if !r.evidence_present.BoolVal? then
      ValRefusal("REFUSED_STEP_RECORD", "steps[" + NatToStr(idx) + "].evidence_present must be a boolean")
    else
      var f1 := ValidateStepFlag(r.agent_role, idx, "agent_role");
      if f1.SomeStr? then ValRefusal("REFUSED_STEP_RECORD", f1.v)
      else
      var f2 := ValidateStepFlag(r.delivery_restricted, idx, "delivery_restricted");
      if f2.SomeStr? then ValRefusal("REFUSED_STEP_RECORD", f2.v)
      else
      var f3 := ValidateStepFlag(r.onsale_obligation, idx, "onsale_obligation");
      if f3.SomeStr? then ValRefusal("REFUSED_STEP_RECORD", f3.v)
      else
      var f4 := ValidateStepFlag(r.promise_to_sell_third_party, idx, "promise_to_sell_third_party");
      if f4.SomeStr? then ValRefusal("REFUSED_STEP_RECORD", f4.v)
      else
      var f5 := ValidateStepFlag(r.promise_to_sell_original_seller, idx, "promise_to_sell_original_seller");
      if f5.SomeStr? then ValRefusal("REFUSED_STEP_RECORD", f5.v)
      else
      var f6 := ValidateStepFlag(r.payment_before_contract, idx, "payment_before_contract");
      if f6.SomeStr? then ValRefusal("REFUSED_STEP_RECORD", f6.v)
      else
      var f7 := ValidateStepFlag(r.embedded_in_sale_contract, idx, "embedded_in_sale_contract");
      if f7.SomeStr? then ValRefusal("REFUSED_STEP_RECORD", f7.v)
      else if HasStepName(seen, r.step.v) then
        ValRefusal("REFUSED_STEP_RECORD", "steps[" + NatToStr(idx) + "] repeats a step already listed; each step appears once")
      else
        var rec := StepRec(
          r.step.v,
          r.t.v,
          r.evidence_present.v,
          UnwrapFlag(r.agent_role),
          UnwrapFlag(r.delivery_restricted),
          UnwrapFlag(r.onsale_obligation),
          UnwrapFlag(r.promise_to_sell_third_party),
          UnwrapFlag(r.promise_to_sell_original_seller),
          UnwrapFlag(r.payment_before_contract),
          UnwrapFlag(r.embedded_in_sale_contract)
        );
        ValidateSteps(raw, idx + 1, seen + [r.step.v], acc + [rec])
}

function Validate(inp: Input): ValRes
{
  if !inp.is_plain_object then
    ValRefusal("REFUSED_INPUT_NOT_OBJECT", "input must be a plain object")
  else
    var (hr, _) := FindHashRefusal(inp.tree, "pp", 1, 0);
    if hr.HashRefusal? then
      ValRefusal(hr.reason, hr.detail)
    else
      var unkPos := FirstUnknownPpKey(inp.pp_keys, 0);
      if unkPos >= 0 then
        ValRefusal("REFUSED_UNKNOWN_FIELD", "input field not in the values-only allowlist (position " + IntToStr(unkPos) + ")")
      else if !inp.authority_profile.NoStr? && (!inp.authority_profile.Str? || !IsSupportedAuthority(inp.authority_profile.v)) then
        ValRefusal("REFUSED_AUTHORITY_NOT_PINNED", "authority_profile is not pinned; supported: " + AUTHORITY_BNM)
      else if !inp.structure.Str? || !IsStructure(inp.structure.v) then
        ValRefusal("REFUSED_STRUCTURE", "structure must be exactly one of murabahah, tawarruq")
      else if !inp.has_steps || |inp.steps| < 1 || |inp.steps| > MAX_STEPS then
        ValRefusal("REFUSED_STEPS", "steps must be an array of 1 to " + IntToStr(MAX_STEPS) + " step records")
      else
        var sr := ValidateSteps(inp.steps, 0, [], []);
        match sr
        case ValRefusal(c, d) => ValRefusal(c, d)
        case ValOk(_, recs) => ValOk(inp.structure.v, recs)
}

// ── step lookup and ordering helpers ────────────────────────────────────────────

function FindStep(steps: seq<StepRec>, name: string): OptStep
  decreases |steps|
{
  if |steps| == 0 then NoStep
  else if steps[0].step == name then SomeStep(steps[0])
  else FindStep(steps[1..], name)
}

predicate Before(a: OptStep, b: OptStep)
{
  a.SomeStep? && b.SomeStep? && a.rec.t < b.rec.t
}

function FirstDeliveryRestricted(steps: seq<StepRec>): OptStrVal
  decreases |steps|
{
  if |steps| == 0 then NoneStr
  else if steps[0].delivery_restricted then SomeStr(steps[0].step)
  else FirstDeliveryRestricted(steps[1..])
}

function FirstOnsaleObligation(steps: seq<StepRec>): OptStrVal
  decreases |steps|
{
  if |steps| == 0 then NoneStr
  else if steps[0].onsale_obligation then SomeStr(steps[0].step)
  else FirstOnsaleObligation(steps[1..])
}

function FirstPaymentBeforeFlag(steps: seq<StepRec>): OptStrVal
  decreases |steps|
{
  if |steps| == 0 then NoneStr
  else if steps[0].payment_before_contract then SomeStr(steps[0].step)
  else FirstPaymentBeforeFlag(steps[1..])
}

function FirstThirdPartyPromise(steps: seq<StepRec>): RunRes
  decreases |steps|
{
  if |steps| == 0 then
    RunRes("pass", NoneStr, "no third-party or original-seller promise condition flagged")
  else if steps[0].promise_to_sell_third_party then
    RunRes("fail", SomeStr(steps[0].step), "condition requires a promise to sell to a third party")
  else if steps[0].promise_to_sell_original_seller then
    RunRes("fail", SomeStr(steps[0].step), "condition requires a promise to sell to its original seller")
  else
    FirstThirdPartyPromise(steps[1..])
}

// ── 11 check runners ────────────────────────────────────────────────────────────

function RunMOwnershipBeforeSale(s: seq<StepRec>): RunRes
{
  var own := FindStep(s, "ifi_acquires_asset");
  var sale := FindStep(s, "sale_contract");
  if own.NoStep? then RunRes("fail", SomeStr("ifi_acquires_asset"), "no asset acquisition step before the sale contract")
  else if sale.NoStep? then RunRes("fail", SomeStr("sale_contract"), "no sale contract step listed")
  else if !own.rec.evidence_present then RunRes("fail", SomeStr("ifi_acquires_asset"), "ownership not evidenced")
  else if !Before(own, sale) then RunRes("fail", SomeStr("sale_contract"), "sale contract is not after asset acquisition")
  else RunRes("pass", NoneStr, "ownership evidenced and secured before the sale contract")
}

function RunMOwnershipTransferEvidenced(s: seq<StepRec>): RunRes
{
  var tr := FindStep(s, "possession_transfer");
  var sale := FindStep(s, "sale_contract");
  if tr.NoStep? then RunRes("fail", SomeStr("possession_transfer"), "no takhliyah and tamkin step listed")
  else if !tr.rec.evidence_present then RunRes("fail", SomeStr("possession_transfer"), "transfer not evidenced")
  else if sale.SomeStep? && tr.rec.t < sale.rec.t then RunRes("fail", SomeStr("possession_transfer"), "transfer step precedes the sale contract it effects")
  else RunRes("pass", NoneStr, "ownership transfer step present, evidenced and not before the sale contract")
}

function RunMWadSeparateAndBefore(s: seq<StepRec>): RunRes
{
  var wad := FindStep(s, "wad_executed");
  var sale := FindStep(s, "sale_contract");
  if wad.NoStep? then RunRes("fail", SomeStr("wad_executed"), "no wa'd step listed")
  else if sale.NoStep? then RunRes("fail", SomeStr("sale_contract"), "no sale contract step listed")
  else if !wad.rec.evidence_present then RunRes("fail", SomeStr("wad_executed"), "wa'd not evidenced")
  else if !Before(wad, sale) then RunRes("fail", SomeStr("wad_executed"), "wa'd is not strictly before the sale contract")
  else RunRes("pass", NoneStr, "wa'd executed separately and before the sale contract")
}

function RunMAgentPurchaseBeforeSale(s: seq<StepRec>): RunRes
{
  var ag := FindStep(s, "agent_purchases_asset");
  var sale := FindStep(s, "sale_contract");
  if ag.NoStep? then RunRes("not_applicable", NoneStr, "no purchasing agent step listed")
  else if sale.NoStep? then RunRes("fail", SomeStr("sale_contract"), "no sale contract step listed")
  else if !Before(ag, sale) then RunRes("fail", SomeStr("sale_contract"), "sale contract is not after the agent purchase")
  else RunRes("pass", NoneStr, "sale contract follows the agent purchase")
}

function RunTContractsSeparateEvidenced(s: seq<StepRec>): RunRes
{
  var a := FindStep(s, "sale_contract");
  var b := FindStep(s, "onsale_contract");
  if a.NoStep? then RunRes("fail", SomeStr("sale_contract"), "no first sale contract step listed")
  else if b.NoStep? then RunRes("fail", SomeStr("onsale_contract"), "no onward sale contract step listed")
  else if !a.rec.evidence_present then RunRes("fail", SomeStr("sale_contract"), "first sale contract not evidenced")
  else if !b.rec.evidence_present then RunRes("fail", SomeStr("onsale_contract"), "onward sale contract not evidenced")
  else if a.rec.t == b.rec.t then RunRes("fail", SomeStr("onsale_contract"), "the two sale contracts share one ordinal, so they are not separate executions")
  else RunRes("pass", NoneStr, "two separate evidenced sale contracts")
}

function RunTPossessionBeforeOnsale(s: seq<StepRec>): RunRes
{
  var p := FindStep(s, "possession_transfer");
  var on := FindStep(s, "onsale_contract");
  if p.NoStep? then RunRes("fail", SomeStr("possession_transfer"), "no possession step listed")
  else if on.NoStep? then RunRes("fail", SomeStr("onsale_contract"), "no onward sale contract step listed")
  else if !p.rec.evidence_present then RunRes("fail", SomeStr("possession_transfer"), "possession not evidenced")
  else if !Before(p, on) then RunRes("fail", SomeStr("onsale_contract"), "onward sale is not after possession")
  else RunRes("pass", NoneStr, "possession taken before the onward sale")
}

function RunTDeliveryUnrestricted(s: seq<StepRec>): RunRes
{
  var hit := FirstDeliveryRestricted(s);
  if hit.SomeStr? then RunRes("fail", hit, "delivery right restricted")
  else RunRes("pass", NoneStr, "no delivery restriction flagged")
}

function RunTNoOnsaleObligation(s: seq<StepRec>): RunRes
{
  var hit := FirstOnsaleObligation(s);
  if hit.SomeStr? then RunRes("fail", hit, "obligation to sell the asset on")
  else RunRes("pass", NoneStr, "no on-sale obligation flagged")
}

function RunTNoPaymentBeforeContract(s: seq<StepRec>): RunRes
{
  var sale := FindStep(s, "sale_contract");
  var pay := FindStep(s, "payment_to_seller");
  var hit := FirstPaymentBeforeFlag(s);
  if hit.SomeStr? then RunRes("fail", hit, "payment flagged as made before the contract")
  else if pay.SomeStep? && sale.SomeStep? && !(sale.rec.t < pay.rec.t) then
    RunRes("fail", SomeStr("payment_to_seller"), "payment is not after the sale contract")
  else RunRes("pass", NoneStr, "no payment before the contract")
}

function RunTWakalahSeparateRoleSpecified(s: seq<StepRec>): RunRes
{
  var w := FindStep(s, "wakalah_contract");
  if w.NoStep? then RunRes("not_applicable", NoneStr, "no wakalah step listed")
  else if w.rec.embedded_in_sale_contract then RunRes("fail", SomeStr("wakalah_contract"), "wakalah sits inside the sale contract")
  else if !w.rec.evidence_present then RunRes("fail", SomeStr("wakalah_contract"), "wakalah not evidenced")
  else if !w.rec.agent_role then RunRes("fail", SomeStr("wakalah_contract"), "agent role and responsibilities not specified")
  else RunRes("pass", NoneStr, "wakalah is a separate contract with the agent role specified")
}

function RunTNoThirdPartyPromise(s: seq<StepRec>): RunRes
{
  FirstThirdPartyPromise(s)
}

function MakeCheck(id: string, kind: string, targetStructure: string, doc: string, para: string, pin: string, asOf: string, structure: string, r: RunRes): CheckResult
{
  if targetStructure != structure then
    CheckResult(id, kind, "not_applicable", "check belongs to the other structure", NoneStr, AUTHORITY_BNM, doc, para, pin, asOf)
  else
    CheckResult(id, kind, r.verdict, r.reason, r.step, AUTHORITY_BNM, doc, para, pin, asOf)
}

function EvalAllChecks(structure: string, s: seq<StepRec>): seq<CheckResult>
{
  [
    MakeCheck("M_OWNERSHIP_BEFORE_SALE", "order", "murabahah", BNM_MURABAHAH_DOC, "23.17", BNM_MURABAHAH_PIN, BNM_MURABAHAH_AS_OF, structure, RunMOwnershipBeforeSale(s)),
    MakeCheck("M_OWNERSHIP_TRANSFER_EVIDENCED", "rule", "murabahah", BNM_MURABAHAH_DOC, "13.5-13.7", BNM_MURABAHAH_PIN, BNM_MURABAHAH_AS_OF, structure, RunMOwnershipTransferEvidenced(s)),
    MakeCheck("M_WAD_SEPARATE_AND_BEFORE", "order", "murabahah", BNM_MURABAHAH_DOC, "15.2-15.3", BNM_MURABAHAH_PIN, BNM_MURABAHAH_AS_OF, structure, RunMWadSeparateAndBefore(s)),
    MakeCheck("M_AGENT_PURCHASE_BEFORE_SALE", "order", "murabahah", BNM_MURABAHAH_DOC, "16.9", BNM_MURABAHAH_PIN, BNM_MURABAHAH_AS_OF, structure, RunMAgentPurchaseBeforeSale(s)),
    MakeCheck("T_CONTRACTS_SEPARATE_EVIDENCED", "rule", "tawarruq", BNM_TAWARRUQ_DOC, "15.2-15.3", BNM_TAWARRUQ_PIN, BNM_TAWARRUQ_AS_OF, structure, RunTContractsSeparateEvidenced(s)),
    MakeCheck("T_POSSESSION_BEFORE_ONSALE", "order", "tawarruq", BNM_TAWARRUQ_DOC, "13.8", BNM_TAWARRUQ_PIN, BNM_TAWARRUQ_AS_OF, structure, RunTPossessionBeforeOnsale(s)),
    MakeCheck("T_DELIVERY_UNRESTRICTED", "rule", "tawarruq", BNM_TAWARRUQ_DOC, "15.4-15.5", BNM_TAWARRUQ_PIN, BNM_TAWARRUQ_AS_OF, structure, RunTDeliveryUnrestricted(s)),
    MakeCheck("T_NO_ONSALE_OBLIGATION", "rule", "tawarruq", BNM_TAWARRUQ_DOC, "15.5", BNM_TAWARRUQ_PIN, BNM_TAWARRUQ_AS_OF, structure, RunTNoOnsaleObligation(s)),
    MakeCheck("T_NO_PAYMENT_BEFORE_CONTRACT", "order", "tawarruq", BNM_TAWARRUQ_DOC, "15.6", BNM_TAWARRUQ_PIN, BNM_TAWARRUQ_AS_OF, structure, RunTNoPaymentBeforeContract(s)),
    MakeCheck("T_WAKALAH_SEPARATE_ROLE_SPECIFIED", "rule", "tawarruq", BNM_TAWARRUQ_DOC, "16.3, 16.7", BNM_TAWARRUQ_PIN, BNM_TAWARRUQ_AS_OF, structure, RunTWakalahSeparateRoleSpecified(s)),
    MakeCheck("T_NO_THIRD_PARTY_PROMISE", "rule", "tawarruq", BNM_TAWARRUQ_DOC, "18.2-18.3", BNM_TAWARRUQ_PIN, BNM_TAWARRUQ_AS_OF, structure, RunTNoThirdPartyPromise(s))
  ]
}

predicate ComputeOrderOk(checks: seq<CheckResult>)
{
  forall i | 0 <= i < |checks| :: !(checks[i].kind == "order" && checks[i].verdict == "fail")
}

predicate ComputeRulesOk(checks: seq<CheckResult>)
{
  forall i | 0 <= i < |checks| :: !(checks[i].kind == "rule" && checks[i].verdict == "fail")
}

function ComputeFirstFailing(checks: seq<CheckResult>): OptFirstFail
  decreases |checks|
{
  if |checks| == 0 then NoFail
  else if checks[0].verdict == "fail" then
    SomeFail(FirstFail(checks[0].check_id, checks[0].kind, checks[0].implicated_step, checks[0].authority, checks[0].doc, checks[0].para))
  else
    ComputeFirstFailing(checks[1..])
}

function ComputeWarnings(orderOk: bool, rulesOk: bool): seq<string>
{
  if !orderOk && !rulesOk then ["ORDER_NOT_OK", "RULES_NOT_OK"]
  else if !orderOk then ["ORDER_NOT_OK"]
  else if !rulesOk then ["RULES_NOT_OK"]
  else []
}

function ComputeOutput(inp: Input): Output
{
  var v := Validate(inp);
  match v
  case ValRefusal(code, detail) =>
    RefusedOutput(code, detail, [AUTHORITY_BNM], AUTHORITY_NOTE, true, [code])
  case ValOk(structure, steps) =>
    var checks := EvalAllChecks(structure, steps);
    var orderOk := ComputeOrderOk(checks);
    var rulesOk := ComputeRulesOk(checks);
    var first := ComputeFirstFailing(checks);
    var warnings := ComputeWarnings(orderOk, rulesOk);
    AssessedOutput(structure, AUTHORITY_BNM, AUTHORITY_NOTE, true, |steps|, checks, orderOk, rulesOk, first, warnings)
}

// ── top-level verified entry point ──────────────────────────────────────────────

method TwinCompute(inp: Input) returns (out: Output)
  ensures Validate(inp).ValRefusal? <==> out.RefusedOutput?
  ensures out.RefusedOutput? ==> out.refusal_code == Validate(inp).code && out.refusal_detail == Validate(inp).detail
  ensures out.RefusedOutput? ==> out.supported_authorities == [AUTHORITY_BNM] && out.warnings == [out.refusal_code]
  ensures out.RefusedOutput? ==> out.authority_note == AUTHORITY_NOTE && out.not_a_shariah_ruling
  ensures out.AssessedOutput? ==> out.structure == Validate(inp).structure && out.step_count == |Validate(inp).steps|
  ensures out.AssessedOutput? ==> out.authority_profile == AUTHORITY_BNM && out.authority_note == AUTHORITY_NOTE && out.not_a_shariah_ruling
  ensures out.AssessedOutput? ==> |out.checks| == NUM_CHECKS && out.checks == EvalAllChecks(out.structure, Validate(inp).steps)
  ensures out.AssessedOutput? ==> out.order_ok == ComputeOrderOk(out.checks) && out.rules_ok == ComputeRulesOk(out.checks)
  ensures out.AssessedOutput? ==> out.first_failing_step == ComputeFirstFailing(out.checks)
  ensures out.AssessedOutput? ==> out.warnings == ComputeWarnings(out.order_ok, out.rules_ok)
{
  out := ComputeOutput(inp);
}

method TwinComputeFull(inp: Input) returns (out: Output)
{
  out := TwinCompute(inp);
}

method AssertSpec(inp: Input)
{
  var out := TwinCompute(inp);
  assert Validate(inp).ValRefusal? <==> out.RefusedOutput?;
  if out.RefusedOutput? {
    assert out.refusal_code == Validate(inp).code && out.refusal_detail == Validate(inp).detail;
    assert out.supported_authorities == [AUTHORITY_BNM] && out.warnings == [out.refusal_code];
    assert out.authority_note == AUTHORITY_NOTE && out.not_a_shariah_ruling;
  } else {
    assert out.structure == Validate(inp).structure && out.step_count == |Validate(inp).steps|;
    assert out.authority_profile == AUTHORITY_BNM && out.authority_note == AUTHORITY_NOTE && out.not_a_shariah_ruling;
    assert |out.checks| == NUM_CHECKS && out.checks == EvalAllChecks(out.structure, Validate(inp).steps);
    assert out.order_ok == ComputeOrderOk(out.checks) && out.rules_ok == ComputeRulesOk(out.checks);
    assert out.first_failing_step == ComputeFirstFailing(out.checks);
    assert out.warnings == ComputeWarnings(out.order_ok, out.rules_ok);
  }
}

// ── witness lemmas ──────────────────────────────────────────────────────────────

lemma WitnessConstantsAndValidation()
{
  assert HASH_MAX_DEPTH == 512 && HASH_MAX_ELEMENTS == 1000000;
  assert PP_MAX_DEPTH == 504 && PP_MAX_ELEMENTS == 199000;
  assert MAX_STEPS == 64 && NUM_CHECKS == 11;
  assert AUTHORITY_BNM == "BNM";
  assert AUTHORITY_NOTE == "BNM profile; other authorities may differ, not assessed";
  assert BNM_MURABAHAH_DOC == "BNM-MURABAHAH-PD-2013" && BNM_MURABAHAH_AS_OF == "2013-12-23";
  assert BNM_MURABAHAH_PIN == "e9665bdc5644b1ef23b40d0d11aa06eca3366eb1a8eb49ed38d1fa7473dfb935";
  assert BNM_TAWARRUQ_DOC == "BNM-TAWARRUQ-PD028-8-2018" && BNM_TAWARRUQ_AS_OF == "2018-12-28";
  assert BNM_TAWARRUQ_PIN == "5a239d878960ddf6d216f843b7a9def9dcfea38f81f09b2a511f3cf6014d8a34";
  assert NatToStr(0) == "0" && NatToStr(12) == "12" && IntToStr(-3) == "-3";
  assert FindHashRefusal(JLeaf(0), "pp", 504, 0) == (HashOk, 1);
  assert FindHashRefusal(JLeaf(0), "pp", 505, 0).0 == HashRefusal("REFUSED_INPUT_HASH_LIMIT", "pp: too_deep");
  assert FindHashRefusal(JLeaf(0), "pp", 1, 198999) == (HashOk, 199000);
  assert FindHashRefusal(JLeaf(0), "pp", 1, 199000).0 == HashRefusal("REFUSED_INPUT_HASH_LIMIT", "pp: too_many_values");
  assert FindHashRefusal(JLeaf(1), "pp", 1, 0).0 == HashRefusal("REFUSED_INPUT_UNSAFE_NUMBER", "pp: non_finite");
  assert FindHashRefusal(JLeaf(2), "pp", 1, 0).0 == HashRefusal("REFUSED_INPUT_UNSAFE_NUMBER", "pp: unsafe_integer");
  assert FindHashRefusal(JLeaf(3), "pp", 1, 0).0 == HashRefusal("REFUSED_INPUT_UNSAFE_NUMBER", "pp: bigint");
  assert FindHashRefusal(JLeaf(0), "pp", 1, 0) == (HashOk, 1);
  assert IsPpKey("structure") && IsPpKey("steps") && IsPpKey("authority_profile") && !IsPpKey("extra");
  assert IsStructure("murabahah") && IsStructure("tawarruq") && !IsStructure("ijarah");
  assert IsStepName("ifi_acquires_asset") && IsStepName("payment_to_seller") && !IsStepName("other");
  assert ComputeWarnings(true, true) == [];
  assert ComputeWarnings(false, true) == ["ORDER_NOT_OK"];
  assert ComputeWarnings(true, false) == ["RULES_NOT_OK"];
  assert ComputeWarnings(false, false) == ["ORDER_NOT_OK", "RULES_NOT_OK"];
}

lemma WitnessFailureBranches()
{
  var sEq := [
    StepRec("ifi_acquires_asset", 2, true, false, false, false, false, false, false, false),
    StepRec("sale_contract", 2, true, false, false, false, false, false, false, false),
    StepRec("possession_transfer", 1, true, false, true, true, true, false, true, false),
    StepRec("wad_executed", 2, true, false, false, false, false, false, false, false),
    StepRec("agent_purchases_asset", 2, true, false, false, false, false, false, false, false),
    StepRec("onsale_contract", 2, true, false, false, false, false, false, false, false),
    StepRec("payment_to_seller", 2, true, false, false, false, false, false, false, false),
    StepRec("wakalah_contract", 3, true, false, false, false, false, false, false, true)
  ];
  assert !Before(SomeStep(sEq[0]), SomeStep(sEq[1]));
  assert RunMOwnershipBeforeSale(sEq).verdict == "fail";
  assert RunMOwnershipTransferEvidenced(sEq).verdict == "fail";
  assert RunMWadSeparateAndBefore(sEq).verdict == "fail";
  assert RunMAgentPurchaseBeforeSale(sEq).verdict == "fail";
  assert RunTContractsSeparateEvidenced(sEq).verdict == "fail";
  assert RunTPossessionBeforeOnsale(sEq).verdict == "pass";
  assert RunTDeliveryUnrestricted(sEq).verdict == "fail";
  assert RunTNoOnsaleObligation(sEq).verdict == "fail";
  assert RunTNoPaymentBeforeContract(sEq).verdict == "fail";
  assert RunTWakalahSeparateRoleSpecified(sEq).verdict == "fail";
  assert RunTNoThirdPartyPromise(sEq).verdict == "fail";
  var badChecks := EvalAllChecks("murabahah", sEq);
  assert badChecks[0].kind == "order" && badChecks[0].verdict == "fail";
  assert badChecks[1].kind == "rule" && badChecks[1].verdict == "fail";
  assert !ComputeOrderOk(badChecks) && !ComputeRulesOk(badChecks);
  assert ComputeFirstFailing(badChecks).SomeFail?;
  assert ComputeFirstFailing(badChecks).fail.check_id == "M_OWNERSHIP_BEFORE_SALE";
}

lemma LemmaNoFailWhenNoneFail(checks: seq<CheckResult>)
  requires forall i | 0 <= i < |checks| :: checks[i].verdict != "fail"
  ensures ComputeFirstFailing(checks) == NoFail
  decreases |checks|
{
  if |checks| > 0 {
    LemmaNoFailWhenNoneFail(checks[1..]);
  }
}

lemma WitnessMurabahahAndTawarruq()
{
  var mSteps := [
    StepRec("ifi_acquires_asset", 1, true, false, false, false, false, false, false, false),
    StepRec("wad_executed", 2, true, false, false, false, false, false, false, false),
    StepRec("sale_contract", 3, true, false, false, false, false, false, false, false),
    StepRec("possession_transfer", 4, true, false, false, false, false, false, false, false)
  ];
  assert RunMOwnershipBeforeSale(mSteps).verdict == "pass";
  assert RunMOwnershipTransferEvidenced(mSteps).verdict == "pass";
  assert RunMWadSeparateAndBefore(mSteps).verdict == "pass";
  assert RunMAgentPurchaseBeforeSale(mSteps).verdict == "not_applicable";
  var mChecks := EvalAllChecks("murabahah", mSteps);
  assert |mChecks| == 11;
  assert ComputeOrderOk(mChecks) && ComputeRulesOk(mChecks);
  LemmaNoFailWhenNoneFail(mChecks);
  assert ComputeFirstFailing(mChecks) == NoFail;

  var tSteps := [
    StepRec("sale_contract", 1, true, false, false, false, false, false, false, false),
    StepRec("possession_transfer", 2, true, false, false, false, false, false, false, false),
    StepRec("onsale_contract", 3, true, false, false, false, false, false, false, false),
    StepRec("payment_to_seller", 4, true, false, false, false, false, false, false, false),
    StepRec("wakalah_contract", 5, true, true, false, false, false, false, false, false)
  ];
  assert RunTContractsSeparateEvidenced(tSteps).verdict == "pass";
  assert RunTPossessionBeforeOnsale(tSteps).verdict == "pass";
  assert RunTDeliveryUnrestricted(tSteps).verdict == "pass";
  assert RunTNoOnsaleObligation(tSteps).verdict == "pass";
  assert RunTNoPaymentBeforeContract(tSteps).verdict == "pass";
  assert RunTWakalahSeparateRoleSpecified(tSteps).verdict == "pass";
  assert RunTNoThirdPartyPromise(tSteps).verdict == "pass";
  var tChecks := EvalAllChecks("tawarruq", tSteps);
  assert |tChecks| == 11;
  assert ComputeOrderOk(tChecks) && ComputeRulesOk(tChecks);
  LemmaNoFailWhenNoneFail(tChecks);
  assert ComputeFirstFailing(tChecks) == NoFail;
}
