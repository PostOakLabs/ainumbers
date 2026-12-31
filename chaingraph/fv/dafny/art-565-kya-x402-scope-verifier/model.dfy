// Model of the KYA scope versus x402 payment payload check: amount against the
// spend cap, network and asset against the allowed sets, payee against the
// allowlist, the validity window and the scope strings, with a three-way verdict.
//
// The raw parameter object is tagged by value kind. Outside the modelled domain:
// compared names containing characters beyond ASCII.

datatype J = JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<Entry>)
datatype Entry = Entry(key: seq<char>, val: J)

function Find(es: seq<Entry>, k: seq<char>): J
  decreases |es|
{
  if |es| == 0 then JNull else if es[0].key == k then es[0].val else Find(es[1..], k)
}

function Get(v: J, k: seq<char>): J
{
  if v.JObj? then Find(v.entries, k) else JNull
}

predicate Has(v: J, k: seq<char>)
{
  v.JObj? && exists i :: 0 <= i < |v.entries| && v.entries[i].key == k
}

predicate Truthy(v: J)
{
  match v
  case JNull => false
  case JBool(b) => b
  case JNum(t) => t != "0" && t != "NaN"
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

predicate Converts(v: J)
  decreases v
{
  match v
  case JArr(xs) => forall i :: 0 <= i < |xs| ==> Converts(xs[i])
  case JObj(_) => !Has(v, "toString") && !Has(v, "valueOf")
  case _ => true
}

function Elem(v: J): seq<char>
  decreases v
{
  match v
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => t
  case JStr(s) => s
  case JArr(xs) => Join(xs)
  case JObj(_) => "[object Object]"
}

function Join(xs: seq<J>): seq<char>
  decreases xs
{
  if |xs| == 0 then ""
  else if |xs| == 1 then Elem(xs[0])
  else Elem(xs[0]) + "," + Join(xs[1..])
}

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then (c as int + 32) as char else c
}

function Lower(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => LowerChar(s[i]))
}

datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptInt = NoInt | JustInt(n: int)
datatype OptSeq = NoSeq | JustSeq(xs: seq<seq<char>>)
datatype Finding = Finding(check: seq<char>, pass: bool)
datatype Rejected = Rejected(where: seq<char>, reason: seq<char>, supplied: J)

datatype Out = Out(
  verdict: seq<char>,
  findings: seq<Finding>,
  indet_count: int,
  cred_subject: OptStr,
  cred_audience: OptStr,
  cred_ssi: OptStr,
  pay_scheme: OptStr,
  pay_network: OptStr,
  rejected_count: int,
  basis: seq<char>,
  amount_ok: bool,
  network_ok: bool,
  asset_ok: bool,
  payee_ok: bool,
  window_ok: bool,
  scope_ok: bool,
  details: seq<seq<char>>,
  reasons: seq<seq<char>>,
  rejected: seq<Rejected>,
  rationale: seq<seq<char>>,
  note: seq<char>
)

function isDigit(c: char): bool
{
  c >= '0' && c <= '9'
}

function allDigits(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else isDigit(s[0]) && allDigits(s[1..])
}

function validUint(s: seq<char>): bool
{
  |s| > 0 && allDigits(s)
}

function digit(c: char): int
{
  c as int - 48
}

function uintVal(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0 else uintVal(s[..|s|-1]) * 10 + digit(s[|s|-1])
}

lemma uintValSnoc(s: seq<char>, c: char)
  ensures uintVal(s + [c]) == uintVal(s) * 10 + digit(c)
{
  assert (s + [c])[..|s|] == s;
  assert (s + [c])[|s|] == c;
}

function lowChar(c: char): char
{
  if c >= 'A' && c <= 'Z' then (c as int + 32) as char else c
}

function lowStr(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else [lowChar(s[0])] + lowStr(s[1..])
}

function contains(xs: seq<seq<char>>, v: seq<char>): bool
  decreases |xs|
{
  |xs| > 0 && (xs[0] == v || contains(xs[1..], v))
}

function ciContains(xs: seq<seq<char>>, v: seq<char>): bool
  decreases |xs|
{
  |xs| > 0 && (lowStr(xs[0]) == lowStr(v) || ciContains(xs[1..], v))
}

function scopeCovers(xs: seq<seq<char>>, scheme: seq<char>): bool
{
  contains(xs, "payments:x402:" + scheme) || contains(xs, "payments:x402:*") || contains(xs, "payments:*")
}

function hasStr(o: OptStr): bool
{
  match o
  case NoStr => false
  case Str(v) => true
}

function strOf(o: OptStr): seq<char>
{
  match o
  case NoStr => ""
  case Str(v) => v
}

function hasInt(o: OptInt): bool
{
  match o
  case NoInt => false
  case JustInt(n) => true
}

function valOf(o: OptInt): int
{
  match o
  case NoInt => 0
  case JustInt(n) => n
}

function hasSeq(o: OptSeq): bool
{
  match o
  case NoSeq => false
  case JustSeq(xs) => true
}

function seqOf(o: OptSeq): seq<seq<char>>
{
  match o
  case NoSeq => []
  case JustSeq(xs) => xs
}

function validAmountStr(o: OptStr): bool
{
  hasStr(o) && validUint(strOf(o))
}

function amountPass(cap: OptStr, val: OptStr): bool
{
  validAmountStr(cap) && validAmountStr(val) && uintVal(strOf(val)) <= uintVal(strOf(cap))
}

function setPass(allowed: OptSeq, candidate: OptStr): bool
{
  hasSeq(allowed) && hasStr(candidate) && ciContains(seqOf(allowed), strOf(candidate))
}

function windowPass(iat: OptInt, exp: OptInt, va: OptInt, vb: OptInt): bool
{
  hasInt(iat) && hasInt(exp) && hasInt(va) && hasInt(vb) &&
  valOf(iat) >= 0 && valOf(exp) >= 0 && valOf(va) >= 0 && valOf(vb) >= 0 &&
  valOf(va) >= valOf(iat) && valOf(vb) <= valOf(exp)
}

function scopePass(scopes: OptSeq, scheme: OptStr): bool
{
  hasSeq(scopes) && hasStr(scheme) && scopeCovers(seqOf(scopes), strOf(scheme))
}

function oneFinding(name: seq<char>, evaluable: bool, pass: bool): seq<Finding>
{
  if evaluable then [Finding(name, pass)] else []
}

function findingsOf(
  cap: OptStr, val: OptStr,
  nets: OptSeq, netw: OptStr,
  assets: OptSeq, asset: OptStr,
  payees: OptSeq, to: OptStr,
  iat: OptInt, exp: OptInt, va: OptInt, vb: OptInt,
  scopes: OptSeq, scheme: OptStr
): seq<Finding>
{
  oneFinding("amount_vs_spend_cap", validAmountStr(cap) && validAmountStr(val), amountPass(cap, val)) +
  oneFinding("network_vs_allowed_set", hasSeq(nets) && hasSeq(assets) && hasStr(netw) && hasStr(asset), setPass(nets, netw)) +
  oneFinding("asset_vs_allowed_set", hasSeq(nets) && hasSeq(assets) && hasStr(netw) && hasStr(asset), setPass(assets, asset)) +
  oneFinding("payee_vs_merchant_allowlist", hasSeq(payees) && hasStr(to), setPass(payees, to)) +
  oneFinding("validity_window_vs_payload_timestamp",
             hasInt(iat) && hasInt(exp) && hasInt(va) && hasInt(vb),
             windowPass(iat, exp, va, vb)) +
  oneFinding("scope_string_coverage", hasSeq(scopes) && hasStr(scheme), scopePass(scopes, scheme))
}

function reasonCount(
  cap: OptStr, val: OptStr,
  nets: OptSeq, assets: OptSeq, netw: OptStr, asset: OptStr,
  payees: OptSeq, to: OptStr,
  iat: OptInt, exp: OptInt, va: OptInt, vb: OptInt,
  scopes: OptSeq, scheme: OptStr
): int
{
  (if !validAmountStr(cap) then 1 else (if !validAmountStr(val) then 1 else 0)) +
  (if !hasSeq(nets) || !hasSeq(assets) then 1
   else (if !hasStr(netw) || !hasStr(asset) then 1 else 0)) +
  (if !hasSeq(payees) then 1 else (if !hasStr(to) then 1 else 0)) +
  (if !hasInt(iat) || !hasInt(exp) then 1
   else (if !hasInt(va) || !hasInt(vb) then 1 else 0)) +
  (if !hasSeq(scopes) then 1 else (if !hasStr(scheme) then 1 else 0))
}

function anyFail(fs: seq<Finding>): bool
  decreases |fs|
{
  |fs| > 0 && (!fs[0].pass || anyFail(fs[1..]))
}

function verdictOf(credOk: bool, payOk: bool, fs: seq<Finding>, indet: int): seq<char>
{
  if !credOk || !payOk then "INDETERMINATE"
  else (if anyFail(fs) then "OUT_OF_SCOPE"
        else (if indet > 0 then "INDETERMINATE" else "IN_SCOPE"))
}

lemma UintValLiteralFifty()
  ensures uintVal("50") == 50 && uintVal("100") == 100
{
  assert "" + ['5'] == "5";
  assert "" + ['1'] == "1";
  assert "1" + ['0'] == "10";
  assert "5" + ['0'] == "50";
  assert "10" + ['0'] == "100";
  uintValSnoc("", '5');
  uintValSnoc("", '1');
  uintValSnoc("1", '0');
  uintValSnoc("5", '0');
  uintValSnoc("10", '0');
}

lemma LowStrLiteralBase()
  ensures lowStr("BASE") == "base" && ciContains(["base"], "BASE")
{
}

lemma ScopeLiteralExact()
  ensures scopeCovers(["payments:x402:exact"], "exact")
{
}

function Cred(pp: J): J { Get(pp, "kya_credential") }

function Pay(pp: J): J { Get(pp, "x402_payload") }

predicate ObjectLike(v: J) { v.JObj? || v.JArr? }

predicate CredOk(pp: J) { ObjectLike(Cred(pp)) }

predicate PayOk(pp: J) { ObjectLike(Pay(pp)) }

predicate Sufficient(pp: J) { CredOk(pp) && PayOk(pp) }

function CredField(pp: J, k: seq<char>): J { if Sufficient(pp) then Get(Cred(pp), k) else JNull }

function PayField(pp: J, k: seq<char>): J { if Sufficient(pp) then Get(Pay(pp), k) else JNull }

function AuthField(pp: J, k: seq<char>): J { Get(Get(PayField(pp, "payload"), "authorization"), k) }

function NonEmpty(v: J): OptStr { if v.JStr? && |v.s| > 0 then Str(v.s) else NoStr }

function UintText(v: J): OptStr { if v.JStr? && validUint(v.s) then Str(v.s) else NoStr }

function Seconds(v: J): OptInt
{
  var s := if v.JNum? then v.text else if v.JStr? then v.s else "";
  if validUint(s) && uintVal(s) <= 9007199254740991 then JustInt(uintVal(s)) else NoInt
}

predicate AllText(vs: seq<J>) { forall i :: 0 <= i < |vs| ==> vs[i].JStr? }

function Texts(vs: seq<J>): seq<seq<char>>
  requires AllText(vs)
  decreases |vs|
{
  if |vs| == 0 then [] else [vs[0].s] + Texts(vs[1..])
}

function TextList(v: J): OptSeq { if v.JArr? && AllText(v.items) then JustSeq(Texts(v.items)) else NoSeq }

function Cap(pp: J): OptStr { UintText(CredField(pp, "spend_cap_amt")) }

function Nets(pp: J): OptSeq { TextList(CredField(pp, "allowed_networks")) }

function Assets(pp: J): OptSeq { TextList(CredField(pp, "allowed_assets")) }

function Payees(pp: J): OptSeq { TextList(CredField(pp, "payee_allowlist")) }

function Scopes(pp: J): OptSeq { TextList(CredField(pp, "scope")) }

function Iat(pp: J): OptInt { Seconds(CredField(pp, "iat")) }

function Exp(pp: J): OptInt { Seconds(CredField(pp, "exp")) }

function Scheme(pp: J): OptStr { NonEmpty(PayField(pp, "scheme")) }

function Network(pp: J): OptStr { NonEmpty(PayField(pp, "network")) }

function Asset(pp: J): OptStr { NonEmpty(PayField(pp, "asset")) }

function PayTo(pp: J): OptStr { NonEmpty(AuthField(pp, "to")) }

function Value(pp: J): OptStr { UintText(AuthField(pp, "value")) }

function After(pp: J): OptInt { Seconds(AuthField(pp, "validAfter")) }

function Before(pp: J): OptInt { Seconds(AuthField(pp, "validBefore")) }

predicate Ascii(s: seq<char>) { forall i :: 0 <= i < |s| ==> s[i] < 128 as char }

predicate AsciiSet(o: OptSeq) { forall i :: 0 <= i < |seqOf(o)| ==> Ascii(seqOf(o)[i]) }

predicate InDomain(pp: J)
{
  AsciiSet(Nets(pp)) && AsciiSet(Assets(pp)) && AsciiSet(Payees(pp)) &&
  Ascii(strOf(Network(pp))) && Ascii(strOf(Asset(pp))) && Ascii(strOf(PayTo(pp)))
}

function Digits(n: nat): seq<char>
  decreases n
{
  if n < 10 then ["0123456789"[n]] else Digits(n / 10) + ["0123456789"[n % 10]]
}

function IntText(o: OptInt): seq<char> { if valOf(o) >= 0 then Digits(valOf(o)) else "" }

function Escape(c: char): seq<char>
{
  if c == '"' then "\\\""
  else if c == '\\' then "\\\\"
  else if c == 8 as char then "\\b"
  else if c == 9 as char then "\\t"
  else if c == 10 as char then "\\n"
  else if c == 12 as char then "\\f"
  else if c == 13 as char then "\\r"
  else if c < 32 as char then "\\u00" + ["0123456789abcdef"[(c as int) / 16], "0123456789abcdef"[(c as int) % 16]]
  else [c]
}

function EscapeAll(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then "" else Escape(s[0]) + EscapeAll(s[1..])
}

function Quoted(xs: seq<seq<char>>): seq<char>
  decreases |xs|
{
  if |xs| == 0 then "" else "\"" + EscapeAll(xs[0]) + "\"" + (if |xs| == 1 then "" else "," + Quoted(xs[1..]))
}

function Json(o: OptSeq): seq<char> { "[" + Quoted(seqOf(o)) + "]" }

function One(on: bool, d: seq<char>): seq<seq<char>> { if on then [d] else [] }

// finding details, in the order the checks run
function Details(pp: J): seq<seq<char>>
{
  One(validAmountStr(Cap(pp)) && validAmountStr(Value(pp)), "payload value " + strOf(Value(pp)) + " vs credential spend_cap_amt " + strOf(Cap(pp))) +
  One(hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp)), "payload network \"" + strOf(Network(pp)) + "\" vs credential allowed_networks " + Json(Nets(pp))) +
  One(hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp)), "payload asset \"" + strOf(Asset(pp)) + "\" vs credential allowed_assets " + Json(Assets(pp))) +
  One(hasSeq(Payees(pp)) && hasStr(PayTo(pp)), "payload payee \"" + strOf(PayTo(pp)) + "\" vs credential payee_allowlist " + Json(Payees(pp))) +
  One(hasInt(Iat(pp)) && hasInt(Exp(pp)) && hasInt(After(pp)) && hasInt(Before(pp)), "payload window [" + IntText(After(pp)) + ", " + IntText(Before(pp)) + "] vs credential window [" + IntText(Iat(pp)) + ", " + IntText(Exp(pp)) + "]") +
  One(hasSeq(Scopes(pp)) && hasStr(Scheme(pp)), "payload scheme \"" + strOf(Scheme(pp)) + "\" needs scope \"payments:x402:" + strOf(Scheme(pp)) + "\" (or a wildcard) in credential scope " + Json(Scopes(pp)))
}

function Reasons(pp: J): seq<seq<char>>
{
  if !Sufficient(pp) then []
  else
    (if !validAmountStr(Cap(pp)) then ["credential omits spend_cap_amt -- cannot check payload amount against a spend cap."]
     else One(!validAmountStr(Value(pp)), "payload omits payload.authorization.value -- cannot check it against the credential spend cap.")) +
    (if !hasSeq(Nets(pp)) || !hasSeq(Assets(pp)) then ["credential omits allowed_networks and/or allowed_assets -- cannot check payload network/asset against an allowed set."]
     else One(!hasStr(Network(pp)) || !hasStr(Asset(pp)), "payload omits network and/or asset -- cannot check against the credential allowed set.")) +
    (if !hasSeq(Payees(pp)) then ["credential omits payee_allowlist -- cannot check payload payee against a merchant allowlist."]
     else One(!hasStr(PayTo(pp)), "payload omits payload.authorization.to -- cannot check it against the credential payee allowlist.")) +
    (if !hasInt(Iat(pp)) || !hasInt(Exp(pp)) then ["credential omits iat and/or exp -- cannot check the payload timestamps against a validity window."]
     else One(!hasInt(After(pp)) || !hasInt(Before(pp)), "payload omits payload.authorization.validAfter and/or validBefore -- cannot check against the credential validity window.")) +
    (if !hasSeq(Scopes(pp)) then ["credential omits scope -- cannot check scope-string coverage for this payment scheme."]
     else One(!hasStr(Scheme(pp)), "payload omits scheme -- cannot check it against the credential scope strings."))
}

function Findings(pp: J): seq<Finding>
{
  findingsOf(Cap(pp), Value(pp), Nets(pp), Network(pp), Assets(pp), Asset(pp), Payees(pp), PayTo(pp),
             Iat(pp), Exp(pp), After(pp), Before(pp), Scopes(pp), Scheme(pp))
}

function RejectedList(pp: J): seq<Rejected>
{
  (if CredOk(pp) then [] else [Rejected("kya_credential", "absent or not an object", Cred(pp))]) +
  (if PayOk(pp) then [] else [Rejected("x402_payload", "absent or not an object", Pay(pp))])
}

const BASIS: seq<char> := "Skyfire kya-pay token claims (docs.skyfire.xyz/docs/common-token-claims.md, /docs/token-schemas.md, pinned 2026-08-06): documented sub/aud/ssi/sdm/iss/iat/exp/env/amt/cur/val. allowed_networks/allowed_assets/payee_allowlist/scope are this tool's own scope-representation extension, not documented Skyfire claims -- stated here so the distinction is never implied as pinned."

const NOTE: seq<char> := "Cross-checks a declared KYA-shaped credential's scope (spend cap, allowed networks/assets, payee allowlist, validity window, scope strings) against a declared x402 PaymentPayload. Never fetches either, never contacts Skyfire or a facilitator, never verifies a signature, never initiates or settles a payment."

const VERIFY_ONLY: seq<char> := "Verify-only: this kernel never initiates, signs, or settles an x402 payment (x402 EXECUTION is a KILLED ledger row). It performs no signature verification -- the pinned Skyfire docs (2026-08-06) do not specify a caller-reproducible KYA signing scheme in this context, so this is a scope cross-check only."

function FindingLines(fs: seq<Finding>, ds: seq<seq<char>>): seq<seq<char>>
  decreases |fs|
{
  if |fs| == 0 || |ds| == 0 then []
  else [fs[0].check + ": " + (if fs[0].pass then "PASS" else "FAIL") + " -- " + ds[0]] + FindingLines(fs[1..], ds[1..])
}

function ReasonLines(rs: seq<seq<char>>): seq<seq<char>>
  decreases |rs|
{
  if |rs| == 0 then [] else ["INDETERMINATE: " + rs[0]] + ReasonLines(rs[1..])
}

function Rationale(sufficient: bool, fs: seq<Finding>, ds: seq<seq<char>>, rs: seq<seq<char>>): seq<seq<char>>
{
  (if !sufficient then ["One or both of kya_credential / x402_payload is absent or malformed; see rejected_inputs. No scope cross-check can run without both declared objects."]
   else ["Ran " + Digits(|fs|) + " evaluable check(s) (amount vs spend cap, network vs allowed set, asset vs allowed set, payee vs merchant allowlist, validity window vs payload timestamp, scope string coverage); " + Digits(|rs|) + " check(s) could not run because the credential omitted a claim the payload requires."]
        + FindingLines(fs, ds) + ReasonLines(rs))
  + [VERIFY_ONLY, BASIS]
}

method TwinCompute(pp: J) returns (o: Out)
  // verdict cases cover every input.
  ensures !(CredOk(pp) && PayOk(pp)) ==> o.verdict == "INDETERMINATE"
  ensures (CredOk(pp) && PayOk(pp)) && anyFail(Findings(pp)) ==> o.verdict == "OUT_OF_SCOPE"
  ensures (CredOk(pp) && PayOk(pp)) && !anyFail(Findings(pp)) && |Reasons(pp)| > 0 ==> o.verdict == "INDETERMINATE"
  ensures (CredOk(pp) && PayOk(pp)) && !anyFail(Findings(pp)) && |Reasons(pp)| == 0 ==> o.verdict == "IN_SCOPE"
  // findings: one entry per evaluable check, in this order, with its pass rule.
  ensures o.findings == (if (validAmountStr(Cap(pp)) && validAmountStr(Value(pp))) then [Finding("amount_vs_spend_cap", ((validAmountStr(Cap(pp)) && validAmountStr(Value(pp))) && uintVal(strOf(Value(pp))) <= uintVal(strOf(Cap(pp)))))] else []) + (if (hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp))) then [Finding("network_vs_allowed_set", ((hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp))) && ciContains(seqOf(Nets(pp)), strOf(Network(pp)))))] else []) + (if (hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp))) then [Finding("asset_vs_allowed_set", ((hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp))) && ciContains(seqOf(Assets(pp)), strOf(Asset(pp)))))] else []) + (if (hasSeq(Payees(pp)) && hasStr(PayTo(pp))) then [Finding("payee_vs_merchant_allowlist", ((hasSeq(Payees(pp)) && hasStr(PayTo(pp))) && ciContains(seqOf(Payees(pp)), strOf(PayTo(pp)))))] else []) + (if (hasInt(Iat(pp)) && hasInt(Exp(pp)) && hasInt(After(pp)) && hasInt(Before(pp))) then [Finding("validity_window_vs_payload_timestamp", ((hasInt(Iat(pp)) && hasInt(Exp(pp)) && hasInt(After(pp)) && hasInt(Before(pp))) && valOf(Iat(pp)) >= 0 && valOf(Exp(pp)) >= 0 && valOf(After(pp)) >= 0 && valOf(Before(pp)) >= 0 && valOf(After(pp)) >= valOf(Iat(pp)) && valOf(Before(pp)) <= valOf(Exp(pp))))] else []) + (if (hasSeq(Scopes(pp)) && hasStr(Scheme(pp))) then [Finding("scope_string_coverage", ((hasSeq(Scopes(pp)) && hasStr(Scheme(pp))) && scopeCovers(seqOf(Scopes(pp)), strOf(Scheme(pp)))))] else [])
  ensures o.cred_subject == NonEmpty(CredField(pp, "sub"))
  ensures o.cred_audience == NonEmpty(CredField(pp, "aud"))
  ensures o.cred_ssi == NonEmpty(CredField(pp, "ssi"))
  ensures o.pay_scheme == Scheme(pp)
  ensures o.pay_network == Network(pp)
  ensures o.basis == BASIS
  // details: one text per finding in the same order.
  ensures o.details == (if (validAmountStr(Cap(pp)) && validAmountStr(Value(pp))) then ["payload value " + strOf(Value(pp)) + " vs credential spend_cap_amt " + strOf(Cap(pp))] else []) + (if (hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp))) then ["payload network \"" + strOf(Network(pp)) + "\" vs credential allowed_networks " + Json(Nets(pp))] else []) + (if (hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp))) then ["payload asset \"" + strOf(Asset(pp)) + "\" vs credential allowed_assets " + Json(Assets(pp))] else []) + (if (hasSeq(Payees(pp)) && hasStr(PayTo(pp))) then ["payload payee \"" + strOf(PayTo(pp)) + "\" vs credential payee_allowlist " + Json(Payees(pp))] else []) + (if (hasInt(Iat(pp)) && hasInt(Exp(pp)) && hasInt(After(pp)) && hasInt(Before(pp))) then ["payload window [" + IntText(After(pp)) + ", " + IntText(Before(pp)) + "] vs credential window [" + IntText(Iat(pp)) + ", " + IntText(Exp(pp)) + "]"] else []) + (if (hasSeq(Scopes(pp)) && hasStr(Scheme(pp))) then ["payload scheme \"" + strOf(Scheme(pp)) + "\" needs scope \"payments:x402:" + strOf(Scheme(pp)) + "\" (or a wildcard) in credential scope " + Json(Scopes(pp))] else [])
  // reasons: [] when inputs are absent/malformed; otherwise one text per missing claim group.
  ensures o.reasons == (if !((Cred(pp).JObj? || Cred(pp).JArr?) && (Pay(pp).JObj? || Pay(pp).JArr?)) then [] else (if !validAmountStr(Cap(pp)) then ["credential omits spend_cap_amt -- cannot check payload amount against a spend cap."] else (if !validAmountStr(Value(pp)) then ["payload omits payload.authorization.value -- cannot check it against the credential spend cap."] else [])) + (if !hasSeq(Nets(pp)) || !hasSeq(Assets(pp)) then ["credential omits allowed_networks and/or allowed_assets -- cannot check payload network/asset against an allowed set."] else (if !hasStr(Network(pp)) || !hasStr(Asset(pp)) then ["payload omits network and/or asset -- cannot check against the credential allowed set."] else [])) + (if !hasSeq(Payees(pp)) then ["credential omits payee_allowlist -- cannot check payload payee against a merchant allowlist."] else (if !hasStr(PayTo(pp)) then ["payload omits payload.authorization.to -- cannot check it against the credential payee allowlist."] else [])) + (if !hasInt(Iat(pp)) || !hasInt(Exp(pp)) then ["credential omits iat and/or exp -- cannot check the payload timestamps against a validity window."] else (if !hasInt(After(pp)) || !hasInt(Before(pp)) then ["payload omits payload.authorization.validAfter and/or validBefore -- cannot check against the credential validity window."] else [])) + (if !hasSeq(Scopes(pp)) then ["credential omits scope -- cannot check scope-string coverage for this payment scheme."] else (if !hasStr(Scheme(pp)) then ["payload omits scheme -- cannot check it against the credential scope strings."] else [])))
  // rejected inputs list absent/non-object credential and payload, in that order.
  ensures o.rejected == (if (Cred(pp).JObj? || Cred(pp).JArr?) then [] else [Rejected("kya_credential", "absent or not an object", Cred(pp))]) + (if (Pay(pp).JObj? || Pay(pp).JArr?) then [] else [Rejected("x402_payload", "absent or not an object", Pay(pp))])
  // rationale: summary line, finding lines, reason lines, then the verify-only and basis lines.
  ensures o.rationale == ((if !Sufficient(pp) then ["One or both of kya_credential / x402_payload is absent or malformed; see rejected_inputs. No scope cross-check can run without both declared objects."] else ["Ran " + Digits(|Findings(pp)|) + " evaluable check(s) (amount vs spend cap, network vs allowed set, asset vs allowed set, payee vs merchant allowlist, validity window vs payload timestamp, scope string coverage); " + Digits(|Reasons(pp)|) + " check(s) could not run because the credential omitted a claim the payload requires."] + FindingLines(Findings(pp), Details(pp)) + ReasonLines(Reasons(pp))) + [VERIFY_ONLY, BASIS])
  ensures o.note == NOTE
{
  var fs := Findings(pp);
  var indet := if Sufficient(pp) then reasonCount(Cap(pp), Value(pp), Nets(pp), Assets(pp), Network(pp), Asset(pp), Payees(pp), PayTo(pp), Iat(pp), Exp(pp), After(pp), Before(pp), Scopes(pp), Scheme(pp)) else 0;
  var ds := Details(pp);
  var rs := Reasons(pp);
  var rej := RejectedList(pp);
  o := Out(verdictOf(CredOk(pp), PayOk(pp), fs, |rs|), fs, indet,
    NonEmpty(CredField(pp, "sub")), NonEmpty(CredField(pp, "aud")), NonEmpty(CredField(pp, "ssi")),
    Scheme(pp), Network(pp), |rej|, BASIS,
    amountPass(Cap(pp), Value(pp)), setPass(Nets(pp), Network(pp)), setPass(Assets(pp), Asset(pp)),
    setPass(Payees(pp), PayTo(pp)), windowPass(Iat(pp), Exp(pp), After(pp), Before(pp)), scopePass(Scopes(pp), Scheme(pp)),
    ds, rs, rej, Rationale(Sufficient(pp), fs, ds, rs), NOTE);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

lemma SampleGroundFacts()
  ensures findingsOf(Str("100"), Str("50"), JustSeq(["base"]), Str("base"),
      JustSeq(["usdc"]), Str("usdc"), JustSeq(["merch"]), Str("merch"),
      JustInt(1), JustInt(10), JustInt(2), JustInt(9),
      JustSeq(["payments:x402:exact"]), Str("exact")) ==
    [Finding("amount_vs_spend_cap", true),
     Finding("network_vs_allowed_set", true),
     Finding("asset_vs_allowed_set", true),
     Finding("payee_vs_merchant_allowlist", true),
     Finding("validity_window_vs_payload_timestamp", true),
     Finding("scope_string_coverage", true)]
  ensures reasonCount(Str("100"), Str("50"), JustSeq(["base"]), JustSeq(["usdc"]),
      Str("base"), Str("usdc"), JustSeq(["merch"]), Str("merch"),
      JustInt(1), JustInt(10), JustInt(2), JustInt(9),
      JustSeq(["payments:x402:exact"]), Str("exact")) == 0
{
  UintValLiteralFifty();
  LowStrLiteralBase();
  ScopeLiteralExact();
  assert isDigit('1');
  assert isDigit('0');
  assert isDigit('5');
  assert allDigits("100");
  assert allDigits("50");
  assert validUint("100");
  assert validUint("50");
  assert validAmountStr(Str("100"));
  assert validAmountStr(Str("50"));
  assert amountPass(Str("100"), Str("50"));
  assert ciContains(["base"], "base");
  assert ciContains(["usdc"], "usdc");
  assert ciContains(["merch"], "merch");
  assert setPass(JustSeq(["base"]), Str("base"));
  assert setPass(JustSeq(["usdc"]), Str("usdc"));
  assert setPass(JustSeq(["merch"]), Str("merch"));
  assert hasInt(JustInt(1));
  assert hasInt(JustInt(10));
  assert hasInt(JustInt(2));
  assert hasInt(JustInt(9));
  assert windowPass(JustInt(1), JustInt(10), JustInt(2), JustInt(9));
  assert hasSeq(JustSeq(["payments:x402:exact"]));
  assert hasStr(Str("exact"));
  assert scopePass(JustSeq(["payments:x402:exact"]), Str("exact"));
}

method AssertHelpers()
{
  assert lowStr("BASE") == "base";
  assert lowStr("") == "";
  assert ciContains(["Base"], "bASE");
  assert !ciContains([], "x");
  assert !ciContains(["base"], "base2");
  assert contains(["a", "b"], "b");
  assert !contains(["a"], "B");
  assert scopeCovers(["payments:x402:exact"], "exact");
  assert scopeCovers(["payments:x402:*"], "other");
  assert scopeCovers(["payments:*"], "zzz");
  assert validUint("0") && validUint("123") && !validUint("") && !validUint("-1") && !validUint("1a");
  UintValLiteralFifty();
  assert validUint("100") && validUint("50");
  assert amountPass(Str("100"), Str("50"));
  assert amountPass(Str("100"), Str("100"));
  assert !amountPass(Str("50"), Str("100"));
  assert !amountPass(NoStr, Str("5"));
  assert !amountPass(Str("100"), NoStr);
  assert setPass(JustSeq(["Base"]), Str("base"));
  assert !setPass(NoSeq, Str("base"));
  assert !setPass(JustSeq(["base"]), Str("x"));
  assert !setPass(JustSeq(["base"]), NoStr);
  assert windowPass(JustInt(1), JustInt(10), JustInt(2), JustInt(9));
  assert windowPass(JustInt(1), JustInt(10), JustInt(1), JustInt(10));
  assert !windowPass(JustInt(1), JustInt(10), JustInt(0), JustInt(9));
  assert !windowPass(JustInt(1), JustInt(10), JustInt(2), JustInt(11));
  assert !windowPass(NoInt, JustInt(10), JustInt(2), JustInt(9));
  assert NonEmpty(JStr("x")) == Str("x");
  assert NonEmpty(JStr("")) == NoStr;
  assert NonEmpty(JNum("1")) == NoStr;
  assert NonEmpty(JNull) == NoStr;
  assert NonEmpty(JArr([])) == NoStr;
  assert Seconds(JNum("10")) == JustInt(10);
  assert Seconds(JStr("10")) == JustInt(10);
  assert Seconds(JNum("1.5")) == NoInt;
  assert Seconds(JStr("-1")) == NoInt;
  assert Seconds(JStr("")) == NoInt;
  assert TextList(JArr([JStr("a"), JStr("b")])) == JustSeq(["a", "b"]);
  assert TextList(JArr([])) == JustSeq([]);
  assert TextList(JArr([JStr("a"), JNum("1")])) == NoSeq;
  assert TextList(JStr("a")) == NoSeq;
  assert TextList(JNull) == NoSeq;
  assert hasStr(Str("x")) && !hasStr(NoStr);
  assert strOf(Str("x")) == "x" && strOf(NoStr) == "";
  assert hasInt(JustInt(0)) && !hasInt(NoInt);
  assert valOf(JustInt(5)) == 5 && valOf(NoInt) == 0;
  assert hasSeq(JustSeq([])) && !hasSeq(NoSeq);
  assert seqOf(JustSeq(["x"])) == ["x"] && seqOf(NoSeq) == [];
  assert oneFinding("c", true, false) == [Finding("c", false)];
  assert oneFinding("c", false, true) == [];
  assert anyFail([Finding("c", false)]) && !anyFail([Finding("c", true)]) && !anyFail([]);
  assert verdictOf(true, true, [Finding("c", false)], 0) == "OUT_OF_SCOPE";
  assert verdictOf(true, true, [Finding("c", true)], 1) == "INDETERMINATE";
  assert verdictOf(true, true, [Finding("c", true)], 0) == "IN_SCOPE";
  assert verdictOf(false, true, [], 0) == "INDETERMINATE";
  assert verdictOf(true, false, [Finding("c", false)], 0) == "INDETERMINATE";
  assert Digits(0) == "0" && Digits(10) == "10" && Digits(123) == "123";
  assert IntText(JustInt(0)) == "0" && IntText(JustInt(123)) == "123";
  assert Escape('"') == "\\\"";
  assert Json(JustSeq(["a", "b"])) == "[\"a\",\"b\"]";
  assert Json(NoSeq) == "[]";
  assert Cred(JObj([])) == JNull && Pay(JObj([])) == JNull;
  assert !CredOk(JNull) && !PayOk(JNull) && !CredOk(JNum("1")) && !CredOk(JStr("x"));
  assert Sufficient(JObj([Entry("kya_credential", JArr([])), Entry("x402_payload", JArr([]))]));
  assert !Sufficient(JObj([Entry("kya_credential", JArr([]))]));
  assert Get(JNum("5"), "a") == JNull;
  assert Find([Entry("a", JNum("1")), Entry("b", JNull)], "b") == JNull;
  assert Find([Entry("a", JNum("1"))], "a") == JNum("1");
  assert InDomain(JObj([]));
  assert InDomain(JObj([Entry("x402_payload", JObj([Entry("network", JStr("base"))]))]));
  assert RejectedList(JObj([])) == [Rejected("kya_credential", "absent or not an object", JNull), Rejected("x402_payload", "absent or not an object", JNull)];
  assert |RejectedList(JObj([Entry("kya_credential", JObj([]))]))| == 1;
  assert RejectedList(JObj([Entry("kya_credential", JObj([])), Entry("x402_payload", JObj([]))])) == [];
  assert windowPass(JustInt(0), JustInt(0), JustInt(0), JustInt(0));
  assert UintText(JStr("12")) == Str("12");
  assert UintText(JStr("")) == NoStr;
  assert UintText(JStr("abc")) == NoStr;
  assert UintText(JNum("12")) == NoStr;
  assert Get(JObj([Entry("a", JNum("1"))]), "a") == JNum("1");
  assert Get(JObj([Entry("a", JNum("1"))]), "z") == JNull;
  assert CredField(JObj([Entry("kya_credential", JObj([Entry("sub", JStr("s"))]))]), "sub") == JNull;
  assert CredField(JObj([Entry("kya_credential", JObj([Entry("sub", JStr("s"))])), Entry("x402_payload", JObj([]))]), "sub") == JStr("s");
  assert PayField(JObj([Entry("x402_payload", JObj([Entry("scheme", JStr("exact"))]))]), "scheme") == JNull;
  assert PayField(JObj([Entry("kya_credential", JObj([])), Entry("x402_payload", JObj([Entry("scheme", JStr("exact"))]))]), "scheme") == JStr("exact");
  assert AuthField(JObj([Entry("kya_credential", JObj([])), Entry("x402_payload", JObj([Entry("payload", JObj([Entry("authorization", JObj([Entry("to", JStr("m"))]))]))]))]), "to") == JStr("m");
  assert Escape(' ') == " ";
  assert Escape(9 as char) == "\\" + "t";
  assert Escape(10 as char) == "\\" + "n";
  assert |Escape(1 as char)| == 6;
  assert Escape(17 as char) == "\\" + "u0011";
  assert VERIFY_ONLY == "Verify-only: this kernel never initiates, signs, or settles an x402 payment (x402 EXECUTION is a KILLED ledger row). It performs no signature verification -- the pinned Skyfire docs (2026-08-06) do not specify a caller-reproducible KYA signing scheme in this context, so this is a scope cross-check only.";
  assert BASIS == "Skyfire kya-pay token claims (docs.skyfire.xyz/docs/common-token-claims.md, /docs/token-schemas.md, pinned 2026-08-06): documented sub/aud/ssi/sdm/iss/iat/exp/env/amt/cur/val. allowed_networks/allowed_assets/payee_allowlist/scope are this tool's own scope-representation extension, not documented Skyfire claims -- stated here so the distinction is never implied as pinned.";
  assert NOTE == "Cross-checks a declared KYA-shaped credential's scope (spend cap, allowed networks/assets, payee allowlist, validity window, scope strings) against a declared x402 PaymentPayload. Never fetches either, never contacts Skyfire or a facilitator, never verifies a signature, never initiates or settles a payment.";
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert !(CredOk(pp) && PayOk(pp)) ==> o.verdict == "INDETERMINATE";
  assert (CredOk(pp) && PayOk(pp)) && anyFail(Findings(pp)) ==> o.verdict == "OUT_OF_SCOPE";
  assert (CredOk(pp) && PayOk(pp)) && !anyFail(Findings(pp)) && |Reasons(pp)| > 0 ==> o.verdict == "INDETERMINATE";
  assert (CredOk(pp) && PayOk(pp)) && !anyFail(Findings(pp)) && |Reasons(pp)| == 0 ==> o.verdict == "IN_SCOPE";
  assert o.findings == (if (validAmountStr(Cap(pp)) && validAmountStr(Value(pp))) then [Finding("amount_vs_spend_cap", ((validAmountStr(Cap(pp)) && validAmountStr(Value(pp))) && uintVal(strOf(Value(pp))) <= uintVal(strOf(Cap(pp)))))] else []) + (if (hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp))) then [Finding("network_vs_allowed_set", ((hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp))) && ciContains(seqOf(Nets(pp)), strOf(Network(pp)))))] else []) + (if (hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp))) then [Finding("asset_vs_allowed_set", ((hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp))) && ciContains(seqOf(Assets(pp)), strOf(Asset(pp)))))] else []) + (if (hasSeq(Payees(pp)) && hasStr(PayTo(pp))) then [Finding("payee_vs_merchant_allowlist", ((hasSeq(Payees(pp)) && hasStr(PayTo(pp))) && ciContains(seqOf(Payees(pp)), strOf(PayTo(pp)))))] else []) + (if (hasInt(Iat(pp)) && hasInt(Exp(pp)) && hasInt(After(pp)) && hasInt(Before(pp))) then [Finding("validity_window_vs_payload_timestamp", ((hasInt(Iat(pp)) && hasInt(Exp(pp)) && hasInt(After(pp)) && hasInt(Before(pp))) && valOf(Iat(pp)) >= 0 && valOf(Exp(pp)) >= 0 && valOf(After(pp)) >= 0 && valOf(Before(pp)) >= 0 && valOf(After(pp)) >= valOf(Iat(pp)) && valOf(Before(pp)) <= valOf(Exp(pp))))] else []) + (if (hasSeq(Scopes(pp)) && hasStr(Scheme(pp))) then [Finding("scope_string_coverage", ((hasSeq(Scopes(pp)) && hasStr(Scheme(pp))) && scopeCovers(seqOf(Scopes(pp)), strOf(Scheme(pp)))))] else []);
  assert o.details == (if (validAmountStr(Cap(pp)) && validAmountStr(Value(pp))) then ["payload value " + strOf(Value(pp)) + " vs credential spend_cap_amt " + strOf(Cap(pp))] else []) + (if (hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp))) then ["payload network \"" + strOf(Network(pp)) + "\" vs credential allowed_networks " + Json(Nets(pp))] else []) + (if (hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp))) then ["payload asset \"" + strOf(Asset(pp)) + "\" vs credential allowed_assets " + Json(Assets(pp))] else []) + (if (hasSeq(Payees(pp)) && hasStr(PayTo(pp))) then ["payload payee \"" + strOf(PayTo(pp)) + "\" vs credential payee_allowlist " + Json(Payees(pp))] else []) + (if (hasInt(Iat(pp)) && hasInt(Exp(pp)) && hasInt(After(pp)) && hasInt(Before(pp))) then ["payload window [" + IntText(After(pp)) + ", " + IntText(Before(pp)) + "] vs credential window [" + IntText(Iat(pp)) + ", " + IntText(Exp(pp)) + "]"] else []) + (if (hasSeq(Scopes(pp)) && hasStr(Scheme(pp))) then ["payload scheme \"" + strOf(Scheme(pp)) + "\" needs scope \"payments:x402:" + strOf(Scheme(pp)) + "\" (or a wildcard) in credential scope " + Json(Scopes(pp))] else []);
  assert o.reasons == (if !((Cred(pp).JObj? || Cred(pp).JArr?) && (Pay(pp).JObj? || Pay(pp).JArr?)) then [] else (if !validAmountStr(Cap(pp)) then ["credential omits spend_cap_amt -- cannot check payload amount against a spend cap."] else (if !validAmountStr(Value(pp)) then ["payload omits payload.authorization.value -- cannot check it against the credential spend cap."] else [])) + (if !hasSeq(Nets(pp)) || !hasSeq(Assets(pp)) then ["credential omits allowed_networks and/or allowed_assets -- cannot check payload network/asset against an allowed set."] else (if !hasStr(Network(pp)) || !hasStr(Asset(pp)) then ["payload omits network and/or asset -- cannot check against the credential allowed set."] else [])) + (if !hasSeq(Payees(pp)) then ["credential omits payee_allowlist -- cannot check payload payee against a merchant allowlist."] else (if !hasStr(PayTo(pp)) then ["payload omits payload.authorization.to -- cannot check it against the credential payee allowlist."] else [])) + (if !hasInt(Iat(pp)) || !hasInt(Exp(pp)) then ["credential omits iat and/or exp -- cannot check the payload timestamps against a validity window."] else (if !hasInt(After(pp)) || !hasInt(Before(pp)) then ["payload omits payload.authorization.validAfter and/or validBefore -- cannot check against the credential validity window."] else [])) + (if !hasSeq(Scopes(pp)) then ["credential omits scope -- cannot check scope-string coverage for this payment scheme."] else (if !hasStr(Scheme(pp)) then ["payload omits scheme -- cannot check it against the credential scope strings."] else [])));
  assert o.rejected == (if (Cred(pp).JObj? || Cred(pp).JArr?) then [] else [Rejected("kya_credential", "absent or not an object", Cred(pp))]) + (if (Pay(pp).JObj? || Pay(pp).JArr?) then [] else [Rejected("x402_payload", "absent or not an object", Pay(pp))]);
  assert o.rationale == ((if !Sufficient(pp) then ["One or both of kya_credential / x402_payload is absent or malformed; see rejected_inputs. No scope cross-check can run without both declared objects."] else ["Ran " + Digits(|Findings(pp)|) + " evaluable check(s) (amount vs spend cap, network vs allowed set, asset vs allowed set, payee vs merchant allowlist, validity window vs payload timestamp, scope string coverage); " + Digits(|Reasons(pp)|) + " check(s) could not run because the credential omitted a claim the payload requires."] + FindingLines(Findings(pp), Details(pp)) + ReasonLines(Reasons(pp))) + [VERIFY_ONLY, BASIS]);
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(pp: J)
{
  var o := TwinCompute(pp);
  assert !(CredOk(pp) && PayOk(pp)) ==> o.verdict == "INDETERMINATE";
  assert (CredOk(pp) && PayOk(pp)) && anyFail(Findings(pp)) ==> o.verdict == "OUT_OF_SCOPE";
  assert (CredOk(pp) && PayOk(pp)) && !anyFail(Findings(pp)) && |Reasons(pp)| > 0 ==> o.verdict == "INDETERMINATE";
  assert (CredOk(pp) && PayOk(pp)) && !anyFail(Findings(pp)) && |Reasons(pp)| == 0 ==> o.verdict == "IN_SCOPE";
  assert o.findings == (if (validAmountStr(Cap(pp)) && validAmountStr(Value(pp))) then [Finding("amount_vs_spend_cap", ((validAmountStr(Cap(pp)) && validAmountStr(Value(pp))) && uintVal(strOf(Value(pp))) <= uintVal(strOf(Cap(pp)))))] else []) + (if (hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp))) then [Finding("network_vs_allowed_set", ((hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp))) && ciContains(seqOf(Nets(pp)), strOf(Network(pp)))))] else []) + (if (hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp))) then [Finding("asset_vs_allowed_set", ((hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp))) && ciContains(seqOf(Assets(pp)), strOf(Asset(pp)))))] else []) + (if (hasSeq(Payees(pp)) && hasStr(PayTo(pp))) then [Finding("payee_vs_merchant_allowlist", ((hasSeq(Payees(pp)) && hasStr(PayTo(pp))) && ciContains(seqOf(Payees(pp)), strOf(PayTo(pp)))))] else []) + (if (hasInt(Iat(pp)) && hasInt(Exp(pp)) && hasInt(After(pp)) && hasInt(Before(pp))) then [Finding("validity_window_vs_payload_timestamp", ((hasInt(Iat(pp)) && hasInt(Exp(pp)) && hasInt(After(pp)) && hasInt(Before(pp))) && valOf(Iat(pp)) >= 0 && valOf(Exp(pp)) >= 0 && valOf(After(pp)) >= 0 && valOf(Before(pp)) >= 0 && valOf(After(pp)) >= valOf(Iat(pp)) && valOf(Before(pp)) <= valOf(Exp(pp))))] else []) + (if (hasSeq(Scopes(pp)) && hasStr(Scheme(pp))) then [Finding("scope_string_coverage", ((hasSeq(Scopes(pp)) && hasStr(Scheme(pp))) && scopeCovers(seqOf(Scopes(pp)), strOf(Scheme(pp)))))] else []);
  assert o.cred_subject == NonEmpty(CredField(pp, "sub"));
  assert o.cred_audience == NonEmpty(CredField(pp, "aud"));
  assert o.cred_ssi == NonEmpty(CredField(pp, "ssi"));
  assert o.pay_scheme == Scheme(pp);
  assert o.pay_network == Network(pp);
  assert o.basis == BASIS;
  assert o.details == (if (validAmountStr(Cap(pp)) && validAmountStr(Value(pp))) then ["payload value " + strOf(Value(pp)) + " vs credential spend_cap_amt " + strOf(Cap(pp))] else []) + (if (hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp))) then ["payload network \"" + strOf(Network(pp)) + "\" vs credential allowed_networks " + Json(Nets(pp))] else []) + (if (hasSeq(Nets(pp)) && hasSeq(Assets(pp)) && hasStr(Network(pp)) && hasStr(Asset(pp))) then ["payload asset \"" + strOf(Asset(pp)) + "\" vs credential allowed_assets " + Json(Assets(pp))] else []) + (if (hasSeq(Payees(pp)) && hasStr(PayTo(pp))) then ["payload payee \"" + strOf(PayTo(pp)) + "\" vs credential payee_allowlist " + Json(Payees(pp))] else []) + (if (hasInt(Iat(pp)) && hasInt(Exp(pp)) && hasInt(After(pp)) && hasInt(Before(pp))) then ["payload window [" + IntText(After(pp)) + ", " + IntText(Before(pp)) + "] vs credential window [" + IntText(Iat(pp)) + ", " + IntText(Exp(pp)) + "]"] else []) + (if (hasSeq(Scopes(pp)) && hasStr(Scheme(pp))) then ["payload scheme \"" + strOf(Scheme(pp)) + "\" needs scope \"payments:x402:" + strOf(Scheme(pp)) + "\" (or a wildcard) in credential scope " + Json(Scopes(pp))] else []);
  assert o.reasons == (if !((Cred(pp).JObj? || Cred(pp).JArr?) && (Pay(pp).JObj? || Pay(pp).JArr?)) then [] else (if !validAmountStr(Cap(pp)) then ["credential omits spend_cap_amt -- cannot check payload amount against a spend cap."] else (if !validAmountStr(Value(pp)) then ["payload omits payload.authorization.value -- cannot check it against the credential spend cap."] else [])) + (if !hasSeq(Nets(pp)) || !hasSeq(Assets(pp)) then ["credential omits allowed_networks and/or allowed_assets -- cannot check payload network/asset against an allowed set."] else (if !hasStr(Network(pp)) || !hasStr(Asset(pp)) then ["payload omits network and/or asset -- cannot check against the credential allowed set."] else [])) + (if !hasSeq(Payees(pp)) then ["credential omits payee_allowlist -- cannot check payload payee against a merchant allowlist."] else (if !hasStr(PayTo(pp)) then ["payload omits payload.authorization.to -- cannot check it against the credential payee allowlist."] else [])) + (if !hasInt(Iat(pp)) || !hasInt(Exp(pp)) then ["credential omits iat and/or exp -- cannot check the payload timestamps against a validity window."] else (if !hasInt(After(pp)) || !hasInt(Before(pp)) then ["payload omits payload.authorization.validAfter and/or validBefore -- cannot check against the credential validity window."] else [])) + (if !hasSeq(Scopes(pp)) then ["credential omits scope -- cannot check scope-string coverage for this payment scheme."] else (if !hasStr(Scheme(pp)) then ["payload omits scheme -- cannot check it against the credential scope strings."] else [])));
  assert o.rejected == (if (Cred(pp).JObj? || Cred(pp).JArr?) then [] else [Rejected("kya_credential", "absent or not an object", Cred(pp))]) + (if (Pay(pp).JObj? || Pay(pp).JArr?) then [] else [Rejected("x402_payload", "absent or not an object", Pay(pp))]);
  assert o.rationale == ((if !Sufficient(pp) then ["One or both of kya_credential / x402_payload is absent or malformed; see rejected_inputs. No scope cross-check can run without both declared objects."] else ["Ran " + Digits(|Findings(pp)|) + " evaluable check(s) (amount vs spend cap, network vs allowed set, asset vs allowed set, payee vs merchant allowlist, validity window vs payload timestamp, scope string coverage); " + Digits(|Reasons(pp)|) + " check(s) could not run because the credential omitted a claim the payload requires."] + FindingLines(Findings(pp), Details(pp)) + ReasonLines(Reasons(pp))) + [VERIFY_ONLY, BASIS]);
  assert o.note == NOTE;
}
