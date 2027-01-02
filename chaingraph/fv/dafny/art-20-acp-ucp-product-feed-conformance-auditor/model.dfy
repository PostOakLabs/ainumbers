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


// Field-by-field conformance audit of a product, checkout or mandate payload against the ACP and UCP field lists.

datatype Spec = F(name: seq<int>, required: bool, kind: int)
datatype Prop = Prop(key: seq<int>, val: J, empty: bool)
datatype Status = Pass | Warn | Fail | Info
datatype Field = Field(name: seq<int>, required: bool, status: Status)
datatype MaybeScore = NoScore | HasScore(v: int)

function AcpProduct(): seq<Spec>
{
  [F(U("product_id"), true, 0), F(U("name"), true, 0), F(U("price"), true, 1), F(U("currency"), true, 0), F(U("description"), false, 0), F(U("image_url"), false, 0), F(U("quantity"), false, 1), F(U("merchant_id"), true, 0), F(U("category"), false, 0), F(U("ap2_version"), false, 0)]
}

function AcpCheckout(): seq<Spec>
{
  [F(U("cart_id"), true, 0), F(U("merchant_id"), true, 0), F(U("total"), true, 1), F(U("currency"), true, 0), F(U("items"), true, 2), F(U("agent_id"), false, 0), F(U("mandate_type"), false, 0), F(U("return_url"), false, 0), F(U("signature"), false, 0), F(U("expiry"), false, 0)]
}

function AcpMandate(): seq<Spec>
{
  [F(U("mandate_id"), true, 0), F(U("mandate_type"), true, 0), F(U("agent_id"), true, 0), F(U("merchant_id"), true, 0), F(U("issued_at"), true, 0), F(U("expiry"), true, 0), F(U("payload"), true, 3), F(U("signature"), false, 0), F(U("vdc"), false, 3)]
}

function UcpProduct(): seq<Spec>
{
  [F(U("id"), true, 0), F(U("title"), true, 0), F(U("price_amount"), true, 1), F(U("price_currency"), true, 0), F(U("availability"), true, 0), F(U("brand"), false, 0), F(U("description"), false, 0), F(U("images"), false, 2), F(U("categories"), false, 2), F(U("gtin"), false, 0), F(U("ucp_version"), false, 0)]
}

function UcpCheckout(): seq<Spec>
{
  [F(U("checkout_id"), true, 0), F(U("merchant"), true, 3), F(U("line_items"), true, 2), F(U("total_price"), true, 3), F(U("buyer"), false, 3), F(U("protocol_version"), false, 0), F(U("payment_methods"), false, 2), F(U("expires_at"), false, 0)]
}


predicate Has(props: seq<Prop>, name: seq<int>)
{
  exists i :: 0 <= i < |props| && props[i].key == name
}

function Get(props: seq<Prop>, name: seq<int>): Prop
  decreases |props|
{
  if |props| == 0 then Prop(name, JUndef, true)
  else if props[0].key == name then props[0] else Get(props[1..], name)
}

// Non-empty text, a number that is not NaN, a non-empty list, or a plain object.
predicate TypeOk(p: Prop, kind: int)
{
  if kind == 0 then p.val.JStr? && |p.val.s| > 0
  else if kind == 1 then p.val.JNum? && p.val.txt != U("NaN")
  else if kind == 2 then p.val.JArr? && !p.empty
  else p.val.JObj?
}

function StatusOf(props: seq<Prop>, f: Spec, strict: bool): Status
{
  var present := Has(props, f.name);
  var mismatch := present && !TypeOk(Get(props, f.name), f.kind);
  if f.required then (if !present then Fail else if mismatch then Warn else Pass)
  else (if !present then (if strict then Warn else Info) else if mismatch then Warn else Pass)
}

function Audit(props: seq<Prop>, specs: seq<Spec>, strict: bool): seq<Field>
  decreases |specs|
{
  if |specs| == 0 then []
  else [Field(specs[0].name, specs[0].required, StatusOf(props, specs[0], strict))] + Audit(props, specs[1..], strict)
}

function RoundHalf(x: real): int
{
  (x + 0.5).Floor
}

function Pct(p: int, t: int): int
{
  if t == 0 then 100 else RoundHalf(100.0 * (p as real) / (t as real))
}

function Overall(r: int, c: int): int
{
  RoundHalf(((3 * r + c) as real) / 4.0)
}

function CountReq(s: seq<Field>, required: bool): int
  decreases |s|
{
  if |s| == 0 then 0 else (if s[0].required == required then 1 else 0) + CountReq(s[1..], required)
}

function CountReqPass(s: seq<Field>, required: bool): int
  decreases |s|
{
  if |s| == 0 then 0 else (if s[0].required == required && s[0].status == Pass then 1 else 0) + CountReqPass(s[1..], required)
}

function Score(s: seq<Field>): int
{
  Overall(Pct(CountReqPass(s, true), CountReq(s, true)), Pct(CountReqPass(s, false), CountReq(s, false)))
}

function CountSt(s: seq<Field>, st: Status): int
  decreases |s|
{
  if |s| == 0 then 0 else (if s[0].status == st then 1 else 0) + CountSt(s[1..], st)
}

function Missing(s: seq<Field>): seq<seq<int>>
  decreases |s|
{
  if |s| == 0 then [] else (if s[0].status == Fail then [s[0].name] else []) + Missing(s[1..])
}

predicate Is(v: J, t: string)
{
  v.JStr? && v.s == U(t)
}

function AcpList(payloadType: J): seq<Spec>
{
  if Is(payloadType, "checkout") then AcpCheckout() else if Is(payloadType, "mandate") then AcpMandate() else AcpProduct()
}

function UcpList(payloadType: J): seq<Spec>
{
  if Is(payloadType, "checkout") || Is(payloadType, "mandate") then UcpCheckout() else UcpProduct()
}

predicate AuditAcp(t: J) { Is(t, "acp") || Is(t, "both") }

predicate AuditUcp(t: J) { Is(t, "ucp") || Is(t, "both") }

predicate Inherited(v: J)
{
  v.JStr? && (v.s == U("constructor") || v.s == U("__proto__") || v.s == U("toString") || v.s == U("valueOf") || v.s == U("hasOwnProperty") || v.s == U("isPrototypeOf") || v.s == U("propertyIsEnumerable") || v.s == U("toLocaleString") || v.s == U("__defineGetter__") || v.s == U("__defineSetter__") || v.s == U("__lookupGetter__") || v.s == U("__lookupSetter__"))
}

// Not covered: a payload given as JSON text, a payload that is not an object, or an odd payload type.
predicate Outside(payload: J, payloadType: J, auditTarget: J)
{
  payload.JStr? || payloadType.JArr? || payloadType.JObj? || Inherited(payloadType)
  || ((AuditAcp(auditTarget) || AuditUcp(auditTarget)) && !(payload.JObj? || payload.JArr?))
}

datatype Verdict = Conformant | ConformantWithWarnings | NonConformant

function VerdictOf(g: int, w: int): Verdict
{
  if g > 0 then NonConformant else if w > 0 then ConformantWithWarnings else Conformant
}

function VerdictText(v: Verdict): seq<int>
{
  match v
  case Conformant => U("conformant")
  case ConformantWithWarnings => U("conformant_with_warnings")
  case NonConformant => U("non_conformant")
}

function FlagsOf(v: Verdict, acpOn: bool, acpFail: int, ucpOn: bool, ucpFail: int): seq<seq<int>>
{
  [U("ACP_UCP_AUDIT_COMPLETE")]
  + (if v == Conformant then [U("PAYLOAD_CONFORMANT")] else if v == NonConformant then [U("PAYLOAD_NON_CONFORMANT")] else [])
  + (if acpOn && acpFail == 0 then [U("ACP_REQUIRED_SATISFIED")] else [])
  + (if ucpOn && ucpFail == 0 then [U("UCP_REQUIRED_SATISFIED")] else [])
}

datatype Out = Out(
  outOfDomain: bool,
  verdict: Verdict,
  payloadType: J,
  auditTarget: J,
  acpScore: MaybeScore,
  ucpScore: MaybeScore,
  criticalGaps: int,
  warnings: int,
  acpMissing: seq<seq<int>>,
  ucpMissing: seq<seq<int>>,
  flags: seq<seq<int>>
)

lemma CountStNonNeg(s: seq<Field>, st: Status)
  ensures CountSt(s, st) >= 0
  decreases |s|
{
  if |s| > 0 {
    CountStNonNeg(s[1..], st);
  }
}

lemma VerdictLadder(g: int, w: int)
  ensures VerdictOf(g, w) == NonConformant <==> g > 0
  ensures VerdictOf(g, w) == ConformantWithWarnings <==> (g <= 0 && w > 0)
  ensures VerdictOf(g, w) == Conformant <==> (g <= 0 && w <= 0)
{
}

method TwinCompute(payload: J, props: seq<Prop>, ptype: J, target: J, strict: J) returns (o: Out)
  ensures o.outOfDomain == Outside(payload, o.payloadType, o.auditTarget)
  ensures o.payloadType == (if ptype.JUndef? || ptype.JNull? then JStr(U("product")) else ptype)
  ensures o.auditTarget == (if target.JUndef? || target.JNull? then JStr(U("both")) else target)
  ensures o.acpScore == (if AuditAcp(o.auditTarget) then HasScore(Score(Audit(props, AcpList(o.payloadType), Truthy(strict)))) else NoScore)
  ensures o.ucpScore == (if AuditUcp(o.auditTarget) then HasScore(Score(Audit(props, UcpList(o.payloadType), Truthy(strict)))) else NoScore)
  ensures o.criticalGaps == CountSt((if AuditAcp(o.auditTarget) then Audit(props, AcpList(o.payloadType), Truthy(strict)) else []), Fail) + CountSt((if AuditUcp(o.auditTarget) then Audit(props, UcpList(o.payloadType), Truthy(strict)) else []), Fail)
  ensures o.warnings == CountSt((if AuditAcp(o.auditTarget) then Audit(props, AcpList(o.payloadType), Truthy(strict)) else []), Warn) + CountSt((if AuditUcp(o.auditTarget) then Audit(props, UcpList(o.payloadType), Truthy(strict)) else []), Warn)
  ensures o.acpMissing == Missing((if AuditAcp(o.auditTarget) then Audit(props, AcpList(o.payloadType), Truthy(strict)) else []))
  ensures o.ucpMissing == Missing((if AuditUcp(o.auditTarget) then Audit(props, UcpList(o.payloadType), Truthy(strict)) else []))
  ensures o.verdict == VerdictOf(o.criticalGaps, o.warnings)
  ensures o.flags == FlagsOf(o.verdict, AuditAcp(o.auditTarget), CountSt((if AuditAcp(o.auditTarget) then Audit(props, AcpList(o.payloadType), Truthy(strict)) else []), Fail), AuditUcp(o.auditTarget), CountSt((if AuditUcp(o.auditTarget) then Audit(props, UcpList(o.payloadType), Truthy(strict)) else []), Fail))
{
  var pt := if ptype.JUndef? || ptype.JNull? then JStr(U("product")) else ptype;
  var at := if target.JUndef? || target.JNull? then JStr(U("both")) else target;
  var acp := if AuditAcp(at) then Audit(props, AcpList(pt), Truthy(strict)) else [];
  var ucp := if AuditUcp(at) then Audit(props, UcpList(pt), Truthy(strict)) else [];
  var g := CountSt(acp, Fail) + CountSt(ucp, Fail);
  var w := CountSt(acp, Warn) + CountSt(ucp, Warn);
  var v := VerdictOf(g, w);
  o := Out(Outside(payload, pt, at), v, pt, at,
    if AuditAcp(at) then HasScore(Score(acp)) else NoScore,
    if AuditUcp(at) then HasScore(Score(ucp)) else NoScore,
    g, w, Missing(acp), Missing(ucp),
    FlagsOf(v, AuditAcp(at), CountSt(acp, Fail), AuditUcp(at), CountSt(ucp, Fail)));
}

method TwinComputeFull(payload: J, props: seq<Prop>, ptype: J, target: J, strict: J) returns (o: Out)
{
  o := TwinCompute(payload, props, ptype, target, strict);
}

method AssertSpec(payload: J, props: seq<Prop>, ptype: J, target: J, strict: J)
{
  var o := TwinCompute(payload, props, ptype, target, strict);
  assert o.outOfDomain == Outside(payload, o.payloadType, o.auditTarget);
  assert o.payloadType == (if ptype.JUndef? || ptype.JNull? then JStr(U("product")) else ptype);
  assert o.auditTarget == (if target.JUndef? || target.JNull? then JStr(U("both")) else target);
  assert o.acpScore == (if AuditAcp(o.auditTarget) then HasScore(Score(Audit(props, AcpList(o.payloadType), Truthy(strict)))) else NoScore);
  assert o.ucpScore == (if AuditUcp(o.auditTarget) then HasScore(Score(Audit(props, UcpList(o.payloadType), Truthy(strict)))) else NoScore);
  assert o.criticalGaps == CountSt((if AuditAcp(o.auditTarget) then Audit(props, AcpList(o.payloadType), Truthy(strict)) else []), Fail) + CountSt((if AuditUcp(o.auditTarget) then Audit(props, UcpList(o.payloadType), Truthy(strict)) else []), Fail);
  assert o.warnings == CountSt((if AuditAcp(o.auditTarget) then Audit(props, AcpList(o.payloadType), Truthy(strict)) else []), Warn) + CountSt((if AuditUcp(o.auditTarget) then Audit(props, UcpList(o.payloadType), Truthy(strict)) else []), Warn);
  assert o.acpMissing == Missing((if AuditAcp(o.auditTarget) then Audit(props, AcpList(o.payloadType), Truthy(strict)) else []));
  assert o.ucpMissing == Missing((if AuditUcp(o.auditTarget) then Audit(props, UcpList(o.payloadType), Truthy(strict)) else []));
  assert o.verdict == VerdictOf(o.criticalGaps, o.warnings);
  assert o.flags == FlagsOf(o.verdict, AuditAcp(o.auditTarget), CountSt((if AuditAcp(o.auditTarget) then Audit(props, AcpList(o.payloadType), Truthy(strict)) else []), Fail), AuditUcp(o.auditTarget), CountSt((if AuditUcp(o.auditTarget) then Audit(props, UcpList(o.payloadType), Truthy(strict)) else []), Fail));
}
