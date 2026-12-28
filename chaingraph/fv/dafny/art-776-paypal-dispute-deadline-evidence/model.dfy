// art-776-paypal-dispute-deadline-evidence: compute(pp).output_payload, as one JSON value.
// Texts are UTF-16 code units. The SHA-256 of the delivery-proof digest is a parameter H.
datatype Opt<T> = None | Some(v: T)
datatype Due = DueN(src: seq<int>, basis: seq<int>) | DueA(ms: int, src: seq<int>, basis: seq<int>)
function MsOf(d: Due): Opt<int> {
  match d
  case DueN(_, _) => None
  case DueA(m, _, _) => Some(m)
}
function SrcOf(d: Due): seq<int> {
  match d
  case DueN(s, _) => s
  case DueA(_, s, _) => s
}
function BasisOf(d: Due): seq<int> {
  match d
  case DueN(_, b) => b
  case DueA(_, _, b) => b
}
function DaysOf(d: Due, asOf: int): Opt<int> { if MsOf(d).Some? then Some(FloorDays(MsOf(d).v - asOf)) else None }
function PastOf(d: Due, asOf: int): Opt<bool> { if MsOf(d).Some? then Some(DaysOf(d, asOf).v < 0) else None }
datatype Res = ThrownX | Refused(code: seq<int>, detail: seq<int>) | Ok(psp: Opt<seq<int>>, reason: J, stage: seq<int>, funding: Opt<seq<int>>, createMs: int, asOfMs: int, srDue: Opt<int>, srDays: Opt<int>, srPast: Opt<bool>, srSrc: seq<int>, srBasis: seq<int>, inqDue: Opt<int>, inqDays: Opt<int>, inqPast: Opt<bool>, inqSrc: Opt<seq<int>>, inqBasis: Opt<seq<int>>, reqType: Opt<seq<int>>, reqList: Opt<seq<seq<int>>>, reqWhy: seq<int>, evCarrier: Opt<seq<int>>, evTracking: Opt<seq<int>>, evRefund: Opt<seq<int>>, evNotes: Opt<seq<int>>, missing: Opt<seq<seq<int>>>, ce30: bool, kind: Opt<seq<int>>, why: seq<int>, ce30Label: seq<int>, ce30Net: Opt<seq<int>>, ce30Tx: Opt<seq<int>>, ce30Digest: Opt<seq<int>>, ce30Note: seq<int>, ppPresent: bool, ppTracking: bool, ppRefund: bool, ppSubmittable: bool, cited: seq<seq<int>>)
datatype R = Out(j: J) | Thrown
function Members(v: J): seq<(seq<int>, J)> { if v.JObj? then v.o else [] }
function Find(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> decreases |o| { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Find(o[1..], k) }
// pp || {} : a falsy pp reads as {}; a member is looked up on an object only.
function P(pp: Opt<J>, k: string): Opt<J> { if pp.Some? then Find(Members(pp.v), U(k)) else None }
predicate WS(c: int) { c == 9 || c == 10 || c == 11 || c == 12 || c == 13 || c == 32 || c == 0xA0 || c == 0x1680 || 0x2000 <= c <= 0x200A || c == 0x2028 || c == 0x2029 || c == 0x202F || c == 0x205F || c == 0x3000 || c == 0xFEFF }
predicate Blank(x: Opt<J>) { x.None? || x.v.JNull? || (x.v.JStr? && forall i :: 0 <= i < |x.v.s| ==> WS(x.v.s[i])) }
function Orn(x: Opt<J>): J { if x.Some? then x.v else JNull }
function SJ(x: Opt<J>): seq<int> { Stringify(Orn(x)) }
function NB(x: Opt<J>): J { if x.Some? && x.v.JStr? && !Blank(x) then x.v else JNull }
function IsoT(x: Opt<J>): Opt<int> { if x.Some? && x.v.JStr? then ParseIso(x.v.s) else None }
predicate InL(x: Opt<J>, l: seq<seq<int>>) { x.Some? && x.v.JStr? && x.v.s in l }
function S(t: seq<int>): J { JStr(t) }
function Obj(kv: seq<(string, J)>): J { JObj(seq(|kv|, i requires 0 <= i < |kv| => (U(kv[i].0), kv[i].1))) }
function ClauseJ(id: seq<int>, q: seq<int>, url: seq<int>): J { Obj([("id", S(id)), ("quote", S(q)), ("url", S(url))]) }
function RefusedJ(code: seq<int>, detail: seq<int>): J { Obj([("refused", S(code)), ("detail", S(detail)), ("domain_errors", JArr([Obj([("code", S(code))])])), ("refusal_reason", S(code))]) }
function DL(due: Opt<int>, asOf: int, src: seq<int>, basis: seq<int>): Due { if due.None? then DueN(src, basis) else DueA(due.v, src, basis) }
const INHERITED: seq<seq<int>> := [U("constructor"), U("__defineGetter__"), U("__defineSetter__"), U("hasOwnProperty"), U("__lookupGetter__"), U("__lookupSetter__"), U("isPrototypeOf"), U("propertyIsEnumerable"), U("toString"), U("valueOf"), U("__proto__"), U("toLocaleString")]
function NBstr(x: Opt<J>): Opt<seq<int>> { if x.Some? && x.v.JStr? && !Blank(x) then Some(x.v.s) else None }
function EvObj(pp: Opt<J>): Opt<J> { var e := P(pp, "evidence_on_hand"); if e.Some? && (e.v.JObj? || e.v.JArr?) then Some(e.v) else None }
function Pk(o: Opt<J>, k: seq<int>): Opt<J> { if o.Some? then Find(Members(o.v), k) else None }
function EvStr(pp: Opt<J>, k: seq<int>): Opt<seq<int>> { NBstr(Pk(EvObj(pp), k)) }
function Ev(pp: Opt<J>): (Opt<seq<int>>, Opt<seq<int>>, Opt<seq<int>>, Opt<seq<int>>) { (EvStr(pp, U("carrier_name")), EvStr(pp, U("tracking_number")), EvStr(pp, U("refund_id")), EvStr(pp, U("notes"))) }
function PspVal(pp: Opt<J>): seq<int> { var raw := P(pp, "psp"); if raw.Some? && raw.v.JStr? then raw.v.s else [] }
function StgVal(pp: Opt<J>): seq<int> { var x := P(pp, "lifecycle_stage"); if x.Some? && x.v.JStr? then x.v.s else [] }
function FundVal(pp: Opt<J>): seq<int> { var x := P(pp, "funding_source"); if x.Some? && x.v.JStr? then x.v.s else [] }
function CreateV(pp: Opt<J>): int { var x := IsoT(P(pp, "dispute_create_time")); if x.Some? then x.v else 0 }
function AsOfV(pp: Opt<J>): int { var x := IsoT(P(pp, "as_of")); if x.Some? then x.v else 0 }
function SchVal(pp: Opt<J>): Opt<seq<int>> { var n := NBstr(P(pp, "card_network")); if PspVal(pp) == U("adyen") && n.Some? then Some(Lower(n.v)) else None }
function NocVal(pp: Opt<J>): Opt<int> { var x := SchVal(pp); if x.Some? then NocDays(x.v) else None }
function RfiVal(pp: Opt<J>): Opt<int> { var x := SchVal(pp); if x.Some? then RfiDays(x.v) else None }
function IsCard(pp: Opt<J>): bool { var s := SchVal(pp); s.Some? && s.v in AD_CARD }
function AdyenCe30Stage(st: seq<int>): bool { st == U("NOTIFICATION_OF_CHARGEBACK") || st == U("CHARGEBACK") }
function Canon(c: seq<int>, t: seq<int>): seq<int> { U("{\"carrier_name\":") + Quote(c) + U(",\"evidence_type\":\"PROOF_OF_FULFILLMENT\",\"tracking_number\":") + Quote(t) + U("}") }
function ProofDig(c: Opt<seq<int>>, t: Opt<seq<int>>, H: seq<int> -> seq<int>): Opt<seq<int>> { if c.Some? && t.Some? then Some(H(Canon(c.v, t.v))) else None }
function Pass(pp: Opt<J>): Opt<int> { if Blank(P(pp, "seller_response_due_date")) then None else IsoT(P(pp, "seller_response_due_date")) }
function MissingOf(req: seq<seq<int>>, pp: Opt<J>): seq<seq<int>> decreases |req| { if |req| == 0 then [] else (if EvStr(pp, req[0]).None? then [req[0]] else []) + MissingOf(req[1..], pp) }
function Strs(xs: seq<seq<int>>): J { JArr(seq(|xs|, i requires 0 <= i < |xs| => S(xs[i]))) }
function ReqSpec(pp: Opt<J>): Spec { var q := ReasonSpec(ReasonKey(pp)); if q.Some? then q.v else Spec([], [], []) }
// ---- the PayPal path ----
function PPDeadline(stage: seq<int>, create: int, asOf: int, pass: Opt<int>): Due {
  if pass.Some? then DueA(pass.v, U("passthrough"), L1019_0)
  else if stage == U("INQUIRY") then DueA(create + 10 * DAY_MS, U("snapshot_rule_10_day"), L1024_0)
  else if stage == U("CHARGEBACK") then DueN(U("not_stated"), L1029_0)
  else DueN(U("not_stated"), L1034_0)
}
function PPCited(stage: seq<int>, pass: bool): seq<seq<int>> {
  if pass then [U("due_date_definition"), U("due_date_consequence")]
  else if stage == U("INQUIRY") then [U("seller_response_10_day_a"), U("seller_response_10_day_b"), U("miss_10_day_consequence"), U("inquiry_20_day"), U("inquiry_auto_close")]
  else if stage == U("CHARGEBACK") then [U("chargeback_is_claim"), U("chargeback_no_number")]
  else [U("appeal_no_number")]
}
opaque function PayPal(pp: Opt<J>, H: seq<int> -> seq<int>): Res {
  var reason := P(pp, "dispute_reason"); var key := if reason.Some? then StrOf(reason.v) else U("undefined");
  if ReasonSpec(key).None? && key !in INHERITED then Refused(L925_0, L926_0 + JoinW(REASONS, U(", ")) + L927_0 + SJ(reason) + L928_0)
  else if !InL(P(pp, "lifecycle_stage"), PP_STAGES) then Refused(L938_0, L939_0 + JoinW(PP_STAGES, U(", ")) + L940_0 + SJ(P(pp, "lifecycle_stage")))
  else if !InL(P(pp, "funding_source"), FUNDS) then Refused(L950_0, L951_0 + JoinW(FUNDS, U(", ")) + L952_0 + SJ(P(pp, "funding_source")))
  else if IsoT(P(pp, "dispute_create_time")).None? then Refused(L962_0, L963_0 + SJ(P(pp, "dispute_create_time")))
  else if IsoT(P(pp, "as_of")).None? then Refused(L974_0, L975_0 + SJ(P(pp, "as_of")))
  else if !Blank(P(pp, "seller_response_due_date")) && IsoT(P(pp, "seller_response_due_date")).None? then Refused(L988_0, L989_0 + SJ(P(pp, "seller_response_due_date")))
  else if key in INHERITED then ThrownX
  else
    var spec := ReqSpec(pp); var stage := StgVal(pp); var funding := FundVal(pp);
    var create := CreateV(pp); var asOf := AsOfV(pp); var pass := Pass(pp);
    var ev := Ev(pp); var tx := NBstr(P(pp, "transaction_ref")); var net := NBstr(P(pp, "card_network"));
    var missing := MissingOf(spec.required, pp);
    var seller := PPDeadline(stage, create, asOf, pass);
    var inq := if stage == U("INQUIRY") then DueA(create + 20 * DAY_MS, U("snapshot_rule_20_day"), L1041_0) else DueN([], []);
    var ce := stage == U("CHARGEBACK") && funding == U("card");
    var kind := if ce then Some(L1051_0) else if funding == U("unknown") then None else Some(L1057_0);
    var why := if ce then L1052_0 else if funding == U("unknown") then L1055_0 else if stage == U("CHARGEBACK") then L1059_0 else L1060_0;
    Ok(psp := None, reason := Orn(reason), stage := stage, funding := Some(funding), createMs := create, asOfMs := asOf,
      srDue := MsOf(seller), srDays := DaysOf(seller, asOf), srPast := PastOf(seller, asOf), srSrc := SrcOf(seller), srBasis := BasisOf(seller),
      inqDue := MsOf(inq), inqDays := DaysOf(inq, asOf), inqPast := PastOf(inq, asOf),
      inqSrc := (if inq.DueA? then Some(SrcOf(inq)) else None), inqBasis := (if inq.DueA? then Some(BasisOf(inq)) else None),
      reqType := Some(spec.etype), reqList := Some(spec.required), reqWhy := spec.why,
      evCarrier := ev.0, evTracking := ev.1, evRefund := ev.2, evNotes := ev.3, missing := Some(missing),
      ce30 := ce, kind := kind, why := why,
      ce30Label := (if ce then L1076_0 else []), ce30Net := (if ce then net else None), ce30Tx := (if ce then tx else None),
      ce30Digest := (if ce then ProofDig(ev.0, ev.1, H) else None), ce30Note := (if ce then L1094_0 else []),
      ppPresent := kind == Some(L1057_0), ppTracking := kind == Some(L1057_0) && ev.0.Some? && ev.1.Some?,
      ppRefund := kind == Some(L1057_0) && ev.2.Some?, ppSubmittable := kind == Some(L1057_0) && |missing| == 0,
      cited := PPCited(stage, pass.Some?))
}
// ---- the Stripe, Adyen and Square paths (computePspTable) ----
function Stages(psp: seq<int>): seq<seq<int>> { if psp == U("stripe") then ST_STAGES else if psp == U("adyen") then AD_STAGES else SQ_STAGES }
function NetStages(psp: seq<int>): seq<seq<int>> { if psp == U("stripe") then [U("needs_response")] else if psp == U("adyen") then [U("NOTIFICATION_OF_CHARGEBACK"), U("CHARGEBACK")] else [U("EVIDENCE_REQUIRED")] }
function Lower(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i] + 32 else s[i]) }
function Upper(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => if 97 <= s[i] <= 122 then s[i] - 32 else s[i]) }
predicate Pre(p: seq<int>, s: seq<int>) { |p| <= |s| && s[..|p|] == p }
function IntT(n: int): seq<int> { if n < 0 then [45] + NatText(-n) else NatText(n) }
opaque function StripeDL(st: seq<int>, create: int, asOf: int, pass: Opt<int>): (Due, seq<seq<int>>) {
  if pass.Some? then (DueA(pass.v, U("passthrough"), L551_0), [U("due_by_def"), U("due_by_zero"), U("miss_deadline")])
  else if st == U("needs_response") || st == U("warning_needs_response") then (DueN(U("not_stated"), L557_0), [U("response_window"), U("due_by_def")])
  else if st == U("under_review") || st == U("warning_under_review") then (DueN(U("not_stated"), L563_0), [if st == U("under_review") then U("status_under_review") else U("status_warning_under_review"), U("issuer_decision")])
  else if st == U("warning_closed") then (DueN(U("not_stated"), L569_0), [U("status_warning_closed")])
  else if st == U("prevented") then (DueN(U("not_stated"), L575_0), [U("status_prevented")])
  else (DueN(U("not_stated"), (if st == U("won") then L581_1 else L581_2) + L582_0), [if st == U("won") then U("status_won") else U("status_lost")])
}
opaque function AdyenDL(st: seq<int>, sch: Opt<seq<int>>, create: int, asOf: int, pass: Opt<int>): (Due, seq<seq<int>>) {
  if pass.Some? then (DueA(pass.v, U("passthrough"), L597_0), [U("noc_defense_start")])
  else if st == U("NOTIFICATION_OF_CHARGEBACK") then
    if sch.None? then (DueN(U("not_stated"), L604_0 + JoinW(AD_SCHEMES, U(", ")) + L604_2), [U("matrix_intro")])
    else if NocDays(sch.v).Some? then (DueA(create + NocDays(sch.v).v * DAY_MS, U("snapshot_rule_matrix_noc"), L617_0 + sch.v + L617_1 + IntT(NocDays(sch.v).v) + L617_2), [U("matrix_intro"), U("noc_defense_start"), U("noc_stage")])
    else if sch.v == U("visa") then (DueN(U("not_stated"), L610_0), [U("visa_9"), U("visa_18")])
    else (DueN(U("not_stated"), L623_0 + Quote(sch.v) + L623_1 + JoinW(AD_SCHEMES, U(", ")) + L623_3), [U("matrix_intro")])
  else if st == U("REQUEST_FOR_INFORMATION") then
    if sch.None? then (DueN(U("not_stated"), L631_0 + JoinW(AD_SCHEMES, U(", ")) + L631_2), [U("matrix_intro")])
    else if sch.v == U("klarna") then (DueN(U("not_stated"), L637_0), [U("klarna_14"), U("klarna_7"), U("klarna_96h")])
    else if RfiDays(sch.v).Some? then (DueA(create + RfiDays(sch.v).v * DAY_MS, U("snapshot_rule_matrix_rfi"), L644_0 + sch.v + L644_1 + IntT(RfiDays(sch.v).v) + L644_2), [U("matrix_intro"), U("rfi_stage")])
    else (DueN(U("not_stated"), L650_0 + Quote(sch.v) + L650_1 + JoinW(AD_SCHEMES, U(", ")) + L650_3), [U("matrix_intro")])
  else if st == U("CHARGEBACK") then (DueN(U("not_stated"), L657_0), [U("noc_defense_start"), U("chargeback_stage")])
  else if st == U("PREARBITRATION_OPEN") then (DueN(U("not_stated"), L663_0), [U("prearb_reason_code")])
  else if st == U("SCHEME_ARBITRATION") then (DueN(U("not_stated"), L669_0), [U("arb_months")])
  else if st == U("NOTIFICATION_OF_FRAUD") then (DueN(U("not_stated"), L675_0), [U("nof_stage")])
  else if st == U("INFORMATION_SUPPLIED") then (DueN(U("not_stated"), L681_0), [U("info_supplied")])
  else if st == U("CHARGEBACK_REVERSED") then (DueN(U("not_stated"), L687_0), [U("cb_reversed")])
  else (DueN(U("not_stated"), L693_0), [U("second_cb")])
}
opaque function SquareDL(st: seq<int>, create: int, asOf: int, pass: Opt<int>): (Due, seq<seq<int>>) {
  if pass.Some? then (DueA(pass.v, U("passthrough"), L702_0), [U("due_at"), U("due_at_def"), U("due_at_expiry")])
  else if st == U("EVIDENCE_REQUIRED") || st == U("INQUIRY_EVIDENCE_REQUIRED") then (DueN(U("not_stated"), L708_0), [U("typical"), U("due_at")])
  else if st == U("PROCESSING") || st == U("INQUIRY_PROCESSING") then (DueN(U("not_stated"), (if st == U("PROCESSING") then L714_1 else L714_2) + L715_0), [if st == U("PROCESSING") then U("state_processing") else U("state_inquiry_proc")])
  else if st == U("INQUIRY_CLOSED") then (DueN(U("not_stated"), L721_0), [U("state_inquiry_closed")])
  else if st == U("ACCEPTED") then (DueN(U("not_stated"), L727_0), [U("state_accepted")])
  else (DueN(U("not_stated"), (if st == U("WON") then L733_1 else L733_2) + L734_0), [if st == U("WON") then U("state_won") else U("state_lost")])
}
// (applicable, reason) of the bundle decision
opaque function Decide(psp: seq<int>, st: seq<int>, net: J, sch: Opt<seq<int>>): (bool, seq<int>) {
  if st !in NetStages(psp) then
    if psp == U("stripe") then
      (false, if Pre(U("warning_"), st) then L749_0 + (if st == U("warning_needs_response") then L749_2 else if st == U("warning_under_review") then L749_4 else L749_5) + L749_6 + (if st == U("warning_needs_response") then L749_8 else [])
        else L750_0 + (if st == U("prevented") then L750_2 else if st == U("under_review") then L750_4 else L750_5) + L750_6)
    else if psp == U("adyen") then (false, if st == U("NOTIFICATION_OF_FRAUD") then L753_0 else if st == U("REQUEST_FOR_INFORMATION") then L755_0 else L756_0 + st + L756_1)
    else (false, if Pre(U("INQUIRY_"), st) then L759_0 + st + L759_1 else L760_0 + st + L760_1)
  else if psp == U("stripe") then (if net.JNull? then (false, L765_0) else (true, L768_0 + Stringify(net) + L768_1))
  else if psp == U("adyen") then
    (if sch.Some? && sch.v in AD_CARD then (true, (if st == U("NOTIFICATION_OF_CHARGEBACK") then L774_0 else L775_0) + L776_0 + Quote(sch.v) + L776_1)
     else (false, L779_0 + (if sch.Some? then Quote(sch.v) else U("null")) + L779_1 + JoinW(AD_CARD, U(", ")) + L779_3))
  else (true, L783_0)
}
opaque function NullNote(psp: seq<int>): seq<int> {
  L813_0 + psp + L813_1 + (if psp == U("stripe") then L813_3 else if psp == U("adyen") then L813_5 else L813_6) + L813_7 + (if psp == U("stripe") then L813_9 else L813_10 + psp + L813_11) + L813_12 + psp + L813_13
}
function TableInqCited(pp: Opt<J>): seq<seq<int>> { if PspVal(pp) == U("stripe") && (StgVal(pp) == U("warning_needs_response") || StgVal(pp) == U("warning_under_review")) then [U("inquiry_close"), U("escalate")] else [] }
function TableBundleCited(psp: seq<int>, st: seq<int>, dec: bool): seq<seq<int>> {
  if !dec then []
  else if psp == U("stripe") then [U("status_needs_response"), U("ce30")]
  else if psp == U("adyen") then [if st == U("NOTIFICATION_OF_CHARGEBACK") then U("noc_stage") else U("chargeback_stage"), U("noc_defense_start")]
  else [U("bank_initiated"), U("state_ev_required")]
}
function StripeKeys(st: seq<int>, pass: Opt<int>): seq<seq<int>> { var d := StripeDL(st, 0, 0, pass); d.1 }
function AdyenKeys(st: seq<int>, sch: Opt<seq<int>>, pass: Opt<int>): seq<seq<int>> { var d := AdyenDL(st, sch, 0, 0, pass); d.1 }
function SquareKeys(st: seq<int>, pass: Opt<int>): seq<seq<int>> { var d := SquareDL(st, 0, 0, pass); d.1 }
opaque function Table(pp: Opt<J>, psp: seq<int>, H: seq<int> -> seq<int>): Res {
  var stg := P(pp, "lifecycle_stage");
  if !InL(stg, Stages(psp)) then Refused(L464_0, L465_0 + psp + L465_1 + JoinW(Stages(psp), U(", ")) + L466_0 + SJ(stg) + (if psp == U("adyen") then L467_1 else []))
  else if !Blank(P(pp, "funding_source")) then Refused(L480_0, L481_0 + psp + L482_0 + SJ(P(pp, "funding_source")) + L483_0)
  else if IsoT(P(pp, "dispute_create_time")).None? then Refused(L962_0, L963_0 + SJ(P(pp, "dispute_create_time")))
  else if IsoT(P(pp, "as_of")).None? then Refused(L974_0, L975_0 + SJ(P(pp, "as_of")))
  else if !Blank(P(pp, "seller_response_due_date")) && IsoT(P(pp, "seller_response_due_date")).None? then Refused(L988_0, L989_0 + SJ(P(pp, "seller_response_due_date")))
  else
    var st := StgVal(pp); var create := CreateV(pp); var asOf := AsOfV(pp); var pass := Pass(pp);
    var ev := Ev(pp); var tx := NBstr(P(pp, "transaction_ref")); var net := NB(P(pp, "card_network")); var netS := NBstr(P(pp, "card_network"));
    var sch := SchVal(pp);
    var d := if psp == U("stripe") then StripeDL(st, create, asOf, pass) else if psp == U("adyen") then AdyenDL(st, sch, create, asOf, pass) else SquareDL(st, create, asOf, pass);
    var inq := if psp == U("stripe") && (st == U("warning_needs_response") || st == U("warning_under_review")) then DueA(create + 120 * DAY_MS, L588_0, L589_0) else DueN([], []);
    var dec := Decide(psp, st, net, sch);
    var reqWhyV := if psp == U("square") then L828_0 else if psp == U("stripe") then L830_0 else L831_0;
    Ok(psp := Some(psp), reason := NB(P(pp, "dispute_reason")), stage := st, funding := None, createMs := create, asOfMs := asOf,
      srDue := MsOf(d.0), srDays := DaysOf(d.0, asOf), srPast := PastOf(d.0, asOf), srSrc := SrcOf(d.0), srBasis := BasisOf(d.0),
      inqDue := MsOf(inq), inqDays := DaysOf(inq, asOf), inqPast := PastOf(inq, asOf),
      inqSrc := (if inq.DueA? then Some(SrcOf(inq)) else None), inqBasis := (if inq.DueA? then Some(BasisOf(inq)) else None),
      reqType := None, reqList := None, reqWhy := reqWhyV,
      evCarrier := ev.0, evTracking := ev.1, evRefund := ev.2, evNotes := ev.3, missing := None,
      ce30 := dec.0, kind := (if dec.0 then Some(L785_0) else None), why := dec.1,
      ce30Label := (if dec.0 then L795_0 + psp + L795_1 else []), ce30Net := (if dec.0 then netS else None), ce30Tx := (if dec.0 then tx else None),
      ce30Digest := (if dec.0 then ProofDig(ev.0, ev.1, H) else None), ce30Note := (if dec.0 then NullNote(psp) else []),
      ppPresent := false, ppTracking := false, ppRefund := false, ppSubmittable := false,
      cited := d.1 + TableInqCited(pp) + TableBundleCited(psp, st, dec.0))
}
// ---- the plain result of compute(pp).output_payload ----
opaque function Compute(pp: Opt<J>, H: seq<int> -> seq<int>): Res {
  var raw := P(pp, "psp"); var psp := if Blank(raw) then Some(U("paypal")) else if raw.Some? && raw.v.JStr? && raw.v.s == U("paypal") then Some(U("paypal")) else if raw.Some? && raw.v.JStr? && raw.v.s == U("stripe") then Some(U("stripe")) else if raw.Some? && raw.v.JStr? && raw.v.s == U("adyen") then Some(U("adyen")) else if raw.Some? && raw.v.JStr? && raw.v.s == U("square") then Some(U("square")) else None;
  if psp.None? then Refused(L910_0, L911_0 + JoinW(PSPS, U(", ")) + L912_0 + SJ(raw))
  else if psp.v == U("paypal") then PayPal(pp, H) else Table(pp, psp.v, H)
}
function PspBad(pp: Opt<J>): bool { var raw := P(pp, "psp"); !(Blank(raw) || (raw.Some? && raw.v.JStr? && (raw.v.s == U("paypal") || raw.v.s == U("stripe") || raw.v.s == U("adyen") || raw.v.s == U("square")))) }

function PspIsPaypal(pp: Opt<J>): bool { var raw := P(pp, "psp"); Blank(raw) || (raw.Some? && raw.v.JStr? && raw.v.s == U("paypal")) }

function ReasonKey(pp: Opt<J>): seq<int>
{
  var reason := P(pp, "dispute_reason");
  if reason.Some? then StrOf(reason.v) else U("undefined")
}

function ReasonValid(key: seq<int>): bool
{
  key == U("MERCHANDISE_OR_SERVICE_NOT_RECEIVED") ||
  key == U("MERCHANDISE_OR_SERVICE_NOT_AS_DESCRIBED") ||
  key == U("UNAUTHORISED") ||
  key == U("CREDIT_NOT_PROCESSED")
}

// ---- the rules that relate the plain fields to the inputs ----
function AdyenDue(st: seq<int>, sch: Opt<seq<int>>, create: int): Opt<int> {
  if st == U("NOTIFICATION_OF_CHARGEBACK") then
    (if sch.Some? then (if NocDays(sch.v).Some? then Some(create + NocDays(sch.v).v * DAY_MS) else None) else None)
  else if st == U("REQUEST_FOR_INFORMATION") then
    (if sch.Some? then (if RfiDays(sch.v).Some? then Some(create + RfiDays(sch.v).v * DAY_MS) else None) else None)
  else None
}
function AdyenSrc(st: seq<int>, sch: Opt<seq<int>>): seq<int> {
  if st == U("NOTIFICATION_OF_CHARGEBACK") then (if sch.Some? then (if NocDays(sch.v).Some? then U("snapshot_rule_matrix_noc") else U("not_stated")) else U("not_stated"))
  else if st == U("REQUEST_FOR_INFORMATION") then (if sch.Some? then (if RfiDays(sch.v).Some? then U("snapshot_rule_matrix_rfi") else U("not_stated")) else U("not_stated"))
  else U("not_stated")
}
function AdyenBasis(st: seq<int>, sch: Opt<seq<int>>): seq<int> {
  if st == U("NOTIFICATION_OF_CHARGEBACK") then
    (if !sch.Some? then L604_0 + JoinW(AD_SCHEMES, U(", ")) + L604_2
     else if sch.v == U("visa") then L610_0
     else if NocDays(sch.v).Some? then L617_0 + sch.v + L617_1 + IntT(NocDays(sch.v).v) + L617_2
     else L623_0 + Quote(sch.v) + L623_1 + JoinW(AD_SCHEMES, U(", ")) + L623_3)
  else if st == U("REQUEST_FOR_INFORMATION") then
    (if !sch.Some? then L631_0 + JoinW(AD_SCHEMES, U(", ")) + L631_2
     else if sch.v == U("klarna") then L637_0
     else if RfiDays(sch.v).Some? then L644_0 + sch.v + L644_1 + IntT(RfiDays(sch.v).v) + L644_2
     else L650_0 + Quote(sch.v) + L650_1 + JoinW(AD_SCHEMES, U(", ")) + L650_3)
  else if st == U("CHARGEBACK") then L657_0
  else if st == U("PREARBITRATION_OPEN") then L663_0
  else if st == U("SCHEME_ARBITRATION") then L669_0
  else if st == U("NOTIFICATION_OF_FRAUD") then L675_0
  else if st == U("INFORMATION_SUPPLIED") then L681_0
  else if st == U("CHARGEBACK_REVERSED") then L687_0
  else L693_0
}
function StripeBasis(st: seq<int>): seq<int> {
  if st == U("needs_response") || st == U("warning_needs_response") then L557_0
  else if st == U("under_review") || st == U("warning_under_review") then L563_0
  else if st == U("warning_closed") then L569_0
  else if st == U("prevented") then L575_0
  else (if st == U("won") then L581_1 else L581_2) + L582_0
}
function SquareBasis(st: seq<int>): seq<int> {
  if st == U("EVIDENCE_REQUIRED") || st == U("INQUIRY_EVIDENCE_REQUIRED") then L708_0
  else if st == U("PROCESSING") || st == U("INQUIRY_PROCESSING") then (if st == U("PROCESSING") then L714_1 else L714_2) + L715_0
  else if st == U("INQUIRY_CLOSED") then L721_0
  else if st == U("ACCEPTED") then L727_0
  else (if st == U("WON") then L733_1 else L733_2) + L734_0
}
function PastBase(pp: Opt<J>): bool {
  if PspIsPaypal(pp) then
    (ReasonValid(ReasonKey(pp)) || ReasonKey(pp) in INHERITED) && InL(P(pp, "lifecycle_stage"), PP_STAGES) && InL(P(pp, "funding_source"), FUNDS)
  else !PspBad(pp) && InL(P(pp, "lifecycle_stage"), Stages(PspVal(pp))) && Blank(P(pp, "funding_source"))
}
function TimeOK(pp: Opt<J>): bool {
  IsoT(P(pp, "dispute_create_time")).Some? && IsoT(P(pp, "as_of")).Some? &&
    (Blank(P(pp, "seller_response_due_date")) || IsoT(P(pp, "seller_response_due_date")).Some?)
}

lemma Branch(pp: Opt<J>, H: seq<int> -> seq<int>)
  ensures PspBad(pp) ==> Compute(pp, H) == Refused(L910_0, L911_0 + JoinW(PSPS, U(", ")) + L912_0 + SJ(P(pp, "psp")))
  ensures PspIsPaypal(pp) ==> !PspBad(pp) && Compute(pp, H) == PayPal(pp, H)
  ensures !PspIsPaypal(pp) && !PspBad(pp) ==> Compute(pp, H) == Table(pp, PspVal(pp), H)
{
  hide *;
  reveal Compute();
  reveal PspBad();
  reveal PspIsPaypal();
  reveal PspVal();
  reveal U();
}
lemma Distinct()
  ensures U("stripe") != U("adyen") && U("stripe") != U("square") && U("adyen") != U("square")
  ensures L1051_0 != L1057_0
{
  hide *;
  reveal U();
  reveal L1051_0;
  reveal L1057_0;
  assert U("stripe")[0] != U("adyen")[0];
  assert U("stripe")[1] != U("square")[1];
  assert U("adyen")[0] != U("square")[0];
  assert |L1051_0| != |L1057_0|;
}
lemma Known(k: seq<int>)
  ensures ReasonSpec(k).Some? <==> ReasonValid(k)
{
  hide *;
  reveal ReasonSpec();
  reveal ReasonValid();
}
predicate QRefused(pp: Opt<J>, H: seq<int> -> seq<int>, o: Res)
{
  && (PspIsPaypal(pp) && !((ReasonValid(ReasonKey(pp)) || ReasonKey(pp) in INHERITED) && InL(P(pp, "lifecycle_stage"), PP_STAGES) && InL(P(pp, "funding_source"), FUNDS) && TimeOK(pp) && !(ReasonKey(pp) in INHERITED)) ==> o == (if !(ReasonValid(ReasonKey(pp)) || ReasonKey(pp) in INHERITED) then Refused(L925_0, L926_0 + JoinW(REASONS, U(", ")) + L927_0 + SJ(P(pp, "dispute_reason")) + L928_0) else if !InL(P(pp, "lifecycle_stage"), PP_STAGES) then Refused(L938_0, L939_0 + JoinW(PP_STAGES, U(", ")) + L940_0 + SJ(P(pp, "lifecycle_stage"))) else if !InL(P(pp, "funding_source"), FUNDS) then Refused(L950_0, L951_0 + JoinW(FUNDS, U(", ")) + L952_0 + SJ(P(pp, "funding_source"))) else if IsoT(P(pp, "dispute_create_time")).None? then Refused(L962_0, L963_0 + SJ(P(pp, "dispute_create_time"))) else if IsoT(P(pp, "as_of")).None? then Refused(L974_0, L975_0 + SJ(P(pp, "as_of"))) else if !Blank(P(pp, "seller_response_due_date")) && IsoT(P(pp, "seller_response_due_date")).None? then Refused(L988_0, L989_0 + SJ(P(pp, "seller_response_due_date"))) else ThrownX))
  && (!PspIsPaypal(pp) && !PspBad(pp) && !(InL(P(pp, "lifecycle_stage"), Stages(PspVal(pp))) && Blank(P(pp, "funding_source")) && TimeOK(pp)) ==> o == (if !InL(P(pp, "lifecycle_stage"), Stages(PspVal(pp))) then Refused(L464_0, L465_0 + PspVal(pp) + L465_1 + JoinW(Stages(PspVal(pp)), U(", ")) + L466_0 + SJ(P(pp, "lifecycle_stage")) + (if PspVal(pp) == U("adyen") then L467_1 else [])) else if !Blank(P(pp, "funding_source")) then Refused(L480_0, L481_0 + PspVal(pp) + L482_0 + SJ(P(pp, "funding_source")) + L483_0) else if IsoT(P(pp, "dispute_create_time")).None? then Refused(L962_0, L963_0 + SJ(P(pp, "dispute_create_time"))) else if IsoT(P(pp, "as_of")).None? then Refused(L974_0, L975_0 + SJ(P(pp, "as_of"))) else Refused(L988_0, L989_0 + SJ(P(pp, "seller_response_due_date")))))
}
predicate QEcho(pp: Opt<J>, H: seq<int> -> seq<int>, o: Res)
{
  && (o.Ok? ==> o.psp == (if PspIsPaypal(pp) then None else Some(PspVal(pp))))
  && (o.Ok? ==> o.reason == (if PspIsPaypal(pp) then Orn(P(pp, "dispute_reason")) else NB(P(pp, "dispute_reason"))))
  && (o.Ok? ==> o.stage == StgVal(pp))
  && (o.Ok? ==> o.funding == (if PspIsPaypal(pp) then Some(FundVal(pp)) else None))
  && (o.Ok? ==> Some(o.createMs) == IsoT(P(pp, "dispute_create_time")))
  && (o.Ok? ==> Some(o.asOfMs) == IsoT(P(pp, "as_of")))
  && (o.Ok? ==> o.reqType == (if PspIsPaypal(pp) then Some(ReqSpec(pp).etype) else None))
  && (o.Ok? ==> o.reqList == (if PspIsPaypal(pp) then Some(ReqSpec(pp).required) else None))
  && (o.Ok? ==> o.reqWhy == (if PspIsPaypal(pp) then ReqSpec(pp).why else if PspVal(pp) == U("square") then L828_0 else if PspVal(pp) == U("stripe") then L830_0 else L831_0))
  && (o.Ok? ==> o.evCarrier == EvStr(pp, U("carrier_name")))
  && (o.Ok? ==> o.evTracking == EvStr(pp, U("tracking_number")))
  && (o.Ok? ==> o.evRefund == EvStr(pp, U("refund_id")))
  && (o.Ok? ==> o.evNotes == EvStr(pp, U("notes")))
  && (o.Ok? ==> o.missing == (if PspIsPaypal(pp) then Some(MissingOf(ReqSpec(pp).required, pp)) else None))
}
predicate QSeller(pp: Opt<J>, H: seq<int> -> seq<int>, o: Res)
{
  && (o.Ok? && !(!Pass(pp).Some? && !PspIsPaypal(pp) && PspVal(pp) == U("adyen") && StgVal(pp) == U("REQUEST_FOR_INFORMATION") && RfiVal(pp).Some?) ==> o.srDue == (if Pass(pp).Some? then Pass(pp) else if PspIsPaypal(pp) then (if StgVal(pp) == U("INQUIRY") then Some(CreateV(pp) + 10 * DAY_MS) else None) else if PspVal(pp) == U("adyen") && StgVal(pp) == U("NOTIFICATION_OF_CHARGEBACK") && NocVal(pp).Some? then Some(CreateV(pp) + NocVal(pp).v * DAY_MS) else None))
  && (o.Ok? ==> o.srDue.None? ==> o.srDays == None)
  && (o.Ok? ==> o.srPast == (if o.srDays.Some? then Some(o.srDays.v < 0) else None))
  && (o.Ok? && !(!Pass(pp).Some? && !PspIsPaypal(pp) && PspVal(pp) == U("adyen") && StgVal(pp) == U("REQUEST_FOR_INFORMATION") && RfiVal(pp).Some?) ==> o.srSrc == (if Pass(pp).Some? then U("passthrough") else if PspIsPaypal(pp) then (if StgVal(pp) == U("INQUIRY") then U("snapshot_rule_10_day") else U("not_stated")) else if PspVal(pp) == U("adyen") && StgVal(pp) == U("NOTIFICATION_OF_CHARGEBACK") && NocVal(pp).Some? then U("snapshot_rule_matrix_noc") else U("not_stated")))
}
predicate QInquiry(pp: Opt<J>, H: seq<int> -> seq<int>, o: Res)
{
  && (o.Ok? ==> o.inqDue == (if PspIsPaypal(pp) then (if StgVal(pp) == U("INQUIRY") then Some(CreateV(pp) + 20 * DAY_MS) else None) else if PspVal(pp) == U("stripe") && (StgVal(pp) == U("warning_needs_response") || StgVal(pp) == U("warning_under_review")) then Some(CreateV(pp) + 120 * DAY_MS) else None))
  && (o.Ok? ==> o.inqDue.None? ==> o.inqDays == None)
  && (o.Ok? ==> o.inqPast == (if o.inqDays.Some? then Some(o.inqDays.v < 0) else None))
  && (o.Ok? ==> o.inqSrc == (if o.inqDue.None? then None else Some(if PspIsPaypal(pp) then U("snapshot_rule_20_day") else L588_0)))
  && (o.Ok? ==> o.inqBasis == (if o.inqDue.None? then None else Some(if PspIsPaypal(pp) then L1041_0 else L589_0)))
}
predicate QBundle(pp: Opt<J>, H: seq<int> -> seq<int>, o: Res)
{
  && (o.Ok? ==> o.ce30 == (if PspIsPaypal(pp) then StgVal(pp) == U("CHARGEBACK") && FundVal(pp) == U("card") else if PspVal(pp) == U("stripe") then StgVal(pp) == U("needs_response") && NBstr(P(pp, "card_network")).Some? else if PspVal(pp) == U("adyen") then AdyenCe30Stage(StgVal(pp)) && IsCard(pp) else StgVal(pp) == U("EVIDENCE_REQUIRED")))
  && (o.Ok? ==> o.kind == (if PspIsPaypal(pp) then (if StgVal(pp) == U("CHARGEBACK") && FundVal(pp) == U("card") then Some(L1051_0) else if FundVal(pp) == U("unknown") then None else Some(L1057_0)) else if o.ce30 then Some(L785_0) else None))
  && (o.Ok? ==> o.why == (if PspIsPaypal(pp) then (if StgVal(pp) == U("CHARGEBACK") && FundVal(pp) == U("card") then L1052_0 else if FundVal(pp) == U("unknown") then L1055_0 else if StgVal(pp) == U("CHARGEBACK") then L1059_0 else L1060_0) else Decide(PspVal(pp), StgVal(pp), NB(P(pp, "card_network")), SchVal(pp)).1))
}
predicate QExtra(pp: Opt<J>, H: seq<int> -> seq<int>, o: Res)
{
  && (o.Ok? ==> o.ce30Label == (if o.ce30 then (if PspIsPaypal(pp) then L1076_0 else L795_0 + PspVal(pp) + L795_1) else []))
  && (o.Ok? ==> o.ce30Net == (if o.ce30 then NBstr(P(pp, "card_network")) else None))
  && (o.Ok? ==> o.ce30Tx == (if o.ce30 then NBstr(P(pp, "transaction_ref")) else None))
  && (o.Ok? ==> o.ce30Digest == (if o.ce30 then ProofDig(EvStr(pp, U("carrier_name")), EvStr(pp, U("tracking_number")), H) else None))
  && (o.Ok? ==> o.ce30Note == (if o.ce30 then (if PspIsPaypal(pp) then L1094_0 else NullNote(PspVal(pp))) else []))
}
predicate QProcess(pp: Opt<J>, H: seq<int> -> seq<int>, o: Res)
{
  && (o.Ok? ==> o.ppPresent == (PspIsPaypal(pp) && !o.ce30 && FundVal(pp) != U("unknown")))
  && (o.Ok? ==> o.ppTracking == (o.ppPresent && EvStr(pp, U("carrier_name")).Some? && EvStr(pp, U("tracking_number")).Some?))
  && (o.Ok? ==> o.ppRefund == (o.ppPresent && EvStr(pp, U("refund_id")).Some?))
  && (o.Ok? ==> o.ppSubmittable == (o.ppPresent && o.missing == Some([])))
  && (o.Ok? ==> o.cited == (if PspIsPaypal(pp) then PPCited(StgVal(pp), Pass(pp).Some?) else (if PspVal(pp) == U("stripe") then StripeKeys(StgVal(pp), Pass(pp)) else if PspVal(pp) == U("adyen") then AdyenKeys(StgVal(pp), SchVal(pp), Pass(pp)) else SquareKeys(StgVal(pp), Pass(pp))) + TableInqCited(pp) + TableBundleCited(PspVal(pp), StgVal(pp), o.ce30)))
}
lemma LRefused(pp: Opt<J>, H: seq<int> -> seq<int>)
  ensures QRefused(pp, H, Compute(pp, H))
{
  hide *;
  Branch(pp, H);
  Distinct();
  Known(ReasonKey(pp));
  reveal QRefused();
  reveal TimeOK();
  if PspIsPaypal(pp) {
    reveal PayPal();
    reveal ReasonKey();
  } else if !PspBad(pp) {
    reveal Table();
  }
}
lemma LEcho(pp: Opt<J>, H: seq<int> -> seq<int>)
  ensures QEcho(pp, H, Compute(pp, H))
{
  hide *;
  Branch(pp, H);
  Distinct();
  reveal QEcho();
  if PspIsPaypal(pp) {
    reveal PayPal();
    reveal ReqSpec();
    reveal Ev();
    reveal CreateV();
    reveal AsOfV();
  } else if !PspBad(pp) {
    reveal Table();
    reveal Ev();
    reveal CreateV();
    reveal AsOfV();
  }
}
lemma LSellerP(pp: Opt<J>, H: seq<int> -> seq<int>)
  requires PspIsPaypal(pp)
  ensures QSeller(pp, H, Compute(pp, H))
{
  hide *;
  Branch(pp, H);
  Distinct();
  reveal QSeller();
  reveal MsOf();
  reveal DaysOf();
  reveal PastOf();
  reveal SrcOf();
  reveal PayPal();
  reveal PPDeadline();
}
lemma LSellerA(pp: Opt<J>, H: seq<int> -> seq<int>)
  requires !PspIsPaypal(pp) && !PspBad(pp) && PspVal(pp) == U("adyen")
  ensures QSeller(pp, H, Compute(pp, H))
{
  hide *;
  Branch(pp, H);
  Distinct();
  reveal QSeller();
  reveal MsOf();
  reveal DaysOf();
  reveal PastOf();
  reveal SrcOf();
  reveal Table();
  reveal AdyenDL();
  reveal NocVal();
  reveal SchVal();
  reveal RfiVal();
}
lemma LSellerO(pp: Opt<J>, H: seq<int> -> seq<int>)
  requires !PspIsPaypal(pp) && !PspBad(pp) && PspVal(pp) != U("adyen")
  ensures QSeller(pp, H, Compute(pp, H))
{
  hide *;
  Branch(pp, H);
  Distinct();
  reveal QSeller();
  reveal MsOf();
  reveal DaysOf();
  reveal PastOf();
  reveal SrcOf();
  reveal Table();
  reveal StripeDL();
  reveal SquareDL();
}
lemma LInquiry(pp: Opt<J>, H: seq<int> -> seq<int>)
  ensures QInquiry(pp, H, Compute(pp, H))
{
  hide *;
  Branch(pp, H);
  Distinct();
  reveal QInquiry();
  reveal MsOf();
  reveal DaysOf();
  reveal PastOf();
  reveal SrcOf();
  reveal BasisOf();
  if PspIsPaypal(pp) {
    reveal PayPal();
  } else if !PspBad(pp) {
    reveal Table();
  }
}
lemma LBundleP(pp: Opt<J>, H: seq<int> -> seq<int>)
  requires PspIsPaypal(pp)
  ensures QBundle(pp, H, Compute(pp, H))
{
  hide *;
  Branch(pp, H);
  Distinct();
  reveal QBundle();
  reveal PayPal();
}
lemma LBundleT(pp: Opt<J>, H: seq<int> -> seq<int>)
  requires !PspIsPaypal(pp) && !PspBad(pp)
  ensures QBundle(pp, H, Compute(pp, H))
{
  hide *;
  Branch(pp, H);
  Distinct();
  reveal QBundle();
  reveal Table();
  reveal Decide();
  reveal NetStages();
  reveal AdyenCe30Stage();
  reveal IsCard();
  reveal SchVal();
  reveal NB;
  reveal NBstr();
  reveal L785_0;
}
lemma LExtra(pp: Opt<J>, H: seq<int> -> seq<int>)
  ensures QExtra(pp, H, Compute(pp, H))
{
  hide *;
  Branch(pp, H);
  Distinct();
  reveal QExtra();
  if PspIsPaypal(pp) {
    reveal PayPal();
    reveal Ev();
  } else if !PspBad(pp) {
    reveal Table();
    reveal Ev();
  }
}
lemma LProcessP(pp: Opt<J>, H: seq<int> -> seq<int>)
  requires PspIsPaypal(pp)
  ensures QProcess(pp, H, Compute(pp, H))
{
  hide *;
  Branch(pp, H);
  Distinct();
  reveal QProcess();
  reveal PayPal();
  reveal PPCited();
  reveal Ev();
}
lemma LProcessT(pp: Opt<J>, H: seq<int> -> seq<int>)
  requires !PspIsPaypal(pp) && !PspBad(pp)
  ensures QProcess(pp, H, Compute(pp, H))
{
  hide *;
  Branch(pp, H);
  Distinct();
  reveal QProcess();
  reveal Table();
  reveal StripeDL();
  reveal SquareDL();
  reveal AdyenDL();
  reveal StripeKeys();
  reveal SquareKeys();
  reveal AdyenKeys();
  reveal TableInqCited();
  reveal L785_0;
}

method TwinCompute(pp: Opt<J>, H: seq<int> -> seq<int>) returns (o: Res)
  ensures PspBad(pp) ==> o == Refused(L910_0, L911_0 + JoinW(PSPS, U(", ")) + L912_0 + SJ(P(pp, "psp")))
  ensures PspIsPaypal(pp) && !((ReasonValid(ReasonKey(pp)) || ReasonKey(pp) in INHERITED) && InL(P(pp, "lifecycle_stage"), PP_STAGES) && InL(P(pp, "funding_source"), FUNDS) && TimeOK(pp) && !(ReasonKey(pp) in INHERITED)) ==> o == (if !(ReasonValid(ReasonKey(pp)) || ReasonKey(pp) in INHERITED) then Refused(L925_0, L926_0 + JoinW(REASONS, U(", ")) + L927_0 + SJ(P(pp, "dispute_reason")) + L928_0) else if !InL(P(pp, "lifecycle_stage"), PP_STAGES) then Refused(L938_0, L939_0 + JoinW(PP_STAGES, U(", ")) + L940_0 + SJ(P(pp, "lifecycle_stage"))) else if !InL(P(pp, "funding_source"), FUNDS) then Refused(L950_0, L951_0 + JoinW(FUNDS, U(", ")) + L952_0 + SJ(P(pp, "funding_source"))) else if IsoT(P(pp, "dispute_create_time")).None? then Refused(L962_0, L963_0 + SJ(P(pp, "dispute_create_time"))) else if IsoT(P(pp, "as_of")).None? then Refused(L974_0, L975_0 + SJ(P(pp, "as_of"))) else if !Blank(P(pp, "seller_response_due_date")) && IsoT(P(pp, "seller_response_due_date")).None? then Refused(L988_0, L989_0 + SJ(P(pp, "seller_response_due_date"))) else ThrownX)
  ensures !PspIsPaypal(pp) && !PspBad(pp) && !(InL(P(pp, "lifecycle_stage"), Stages(PspVal(pp))) && Blank(P(pp, "funding_source")) && TimeOK(pp)) ==> o == (if !InL(P(pp, "lifecycle_stage"), Stages(PspVal(pp))) then Refused(L464_0, L465_0 + PspVal(pp) + L465_1 + JoinW(Stages(PspVal(pp)), U(", ")) + L466_0 + SJ(P(pp, "lifecycle_stage")) + (if PspVal(pp) == U("adyen") then L467_1 else [])) else if !Blank(P(pp, "funding_source")) then Refused(L480_0, L481_0 + PspVal(pp) + L482_0 + SJ(P(pp, "funding_source")) + L483_0) else if IsoT(P(pp, "dispute_create_time")).None? then Refused(L962_0, L963_0 + SJ(P(pp, "dispute_create_time"))) else if IsoT(P(pp, "as_of")).None? then Refused(L974_0, L975_0 + SJ(P(pp, "as_of"))) else Refused(L988_0, L989_0 + SJ(P(pp, "seller_response_due_date"))))
  ensures o.Ok? ==> o.psp == (if PspIsPaypal(pp) then None else Some(PspVal(pp)))
  ensures o.Ok? ==> o.reason == (if PspIsPaypal(pp) then Orn(P(pp, "dispute_reason")) else NB(P(pp, "dispute_reason")))
  ensures o.Ok? ==> o.stage == StgVal(pp)
  ensures o.Ok? ==> o.funding == (if PspIsPaypal(pp) then Some(FundVal(pp)) else None)
  ensures o.Ok? ==> Some(o.createMs) == IsoT(P(pp, "dispute_create_time"))
  ensures o.Ok? ==> Some(o.asOfMs) == IsoT(P(pp, "as_of"))
  ensures o.Ok? ==> o.reqType == (if PspIsPaypal(pp) then Some(ReqSpec(pp).etype) else None)
  ensures o.Ok? ==> o.reqList == (if PspIsPaypal(pp) then Some(ReqSpec(pp).required) else None)
  ensures o.Ok? ==> o.reqWhy == (if PspIsPaypal(pp) then ReqSpec(pp).why else if PspVal(pp) == U("square") then L828_0 else if PspVal(pp) == U("stripe") then L830_0 else L831_0)
  ensures o.Ok? ==> o.evCarrier == EvStr(pp, U("carrier_name"))
  ensures o.Ok? ==> o.evTracking == EvStr(pp, U("tracking_number"))
  ensures o.Ok? ==> o.evRefund == EvStr(pp, U("refund_id"))
  ensures o.Ok? ==> o.evNotes == EvStr(pp, U("notes"))
  ensures o.Ok? ==> o.missing == (if PspIsPaypal(pp) then Some(MissingOf(ReqSpec(pp).required, pp)) else None)
  ensures o.Ok? && !(!Pass(pp).Some? && !PspIsPaypal(pp) && PspVal(pp) == U("adyen") && StgVal(pp) == U("REQUEST_FOR_INFORMATION") && RfiVal(pp).Some?) ==> o.srDue == (if Pass(pp).Some? then Pass(pp) else if PspIsPaypal(pp) then (if StgVal(pp) == U("INQUIRY") then Some(CreateV(pp) + 10 * DAY_MS) else None) else if PspVal(pp) == U("adyen") && StgVal(pp) == U("NOTIFICATION_OF_CHARGEBACK") && NocVal(pp).Some? then Some(CreateV(pp) + NocVal(pp).v * DAY_MS) else None)
  ensures o.Ok? ==> o.srDue.None? ==> o.srDays == None
  ensures o.Ok? ==> o.srPast == (if o.srDays.Some? then Some(o.srDays.v < 0) else None)
  ensures o.Ok? && !(!Pass(pp).Some? && !PspIsPaypal(pp) && PspVal(pp) == U("adyen") && StgVal(pp) == U("REQUEST_FOR_INFORMATION") && RfiVal(pp).Some?) ==> o.srSrc == (if Pass(pp).Some? then U("passthrough") else if PspIsPaypal(pp) then (if StgVal(pp) == U("INQUIRY") then U("snapshot_rule_10_day") else U("not_stated")) else if PspVal(pp) == U("adyen") && StgVal(pp) == U("NOTIFICATION_OF_CHARGEBACK") && NocVal(pp).Some? then U("snapshot_rule_matrix_noc") else U("not_stated"))
  ensures o.Ok? ==> o.inqDue == (if PspIsPaypal(pp) then (if StgVal(pp) == U("INQUIRY") then Some(CreateV(pp) + 20 * DAY_MS) else None) else if PspVal(pp) == U("stripe") && (StgVal(pp) == U("warning_needs_response") || StgVal(pp) == U("warning_under_review")) then Some(CreateV(pp) + 120 * DAY_MS) else None)
  ensures o.Ok? ==> o.inqDue.None? ==> o.inqDays == None
  ensures o.Ok? ==> o.inqPast == (if o.inqDays.Some? then Some(o.inqDays.v < 0) else None)
  ensures o.Ok? ==> o.inqSrc == (if o.inqDue.None? then None else Some(if PspIsPaypal(pp) then U("snapshot_rule_20_day") else L588_0))
  ensures o.Ok? ==> o.inqBasis == (if o.inqDue.None? then None else Some(if PspIsPaypal(pp) then L1041_0 else L589_0))
  ensures o.Ok? ==> o.ce30 == (if PspIsPaypal(pp) then StgVal(pp) == U("CHARGEBACK") && FundVal(pp) == U("card") else if PspVal(pp) == U("stripe") then StgVal(pp) == U("needs_response") && NBstr(P(pp, "card_network")).Some? else if PspVal(pp) == U("adyen") then AdyenCe30Stage(StgVal(pp)) && IsCard(pp) else StgVal(pp) == U("EVIDENCE_REQUIRED"))
  ensures o.Ok? ==> o.kind == (if PspIsPaypal(pp) then (if StgVal(pp) == U("CHARGEBACK") && FundVal(pp) == U("card") then Some(L1051_0) else if FundVal(pp) == U("unknown") then None else Some(L1057_0)) else if o.ce30 then Some(L785_0) else None)
  ensures o.Ok? ==> o.why == (if PspIsPaypal(pp) then (if StgVal(pp) == U("CHARGEBACK") && FundVal(pp) == U("card") then L1052_0 else if FundVal(pp) == U("unknown") then L1055_0 else if StgVal(pp) == U("CHARGEBACK") then L1059_0 else L1060_0) else Decide(PspVal(pp), StgVal(pp), NB(P(pp, "card_network")), SchVal(pp)).1)
  ensures o.Ok? ==> o.ce30Label == (if o.ce30 then (if PspIsPaypal(pp) then L1076_0 else L795_0 + PspVal(pp) + L795_1) else [])
  ensures o.Ok? ==> o.ce30Net == (if o.ce30 then NBstr(P(pp, "card_network")) else None)
  ensures o.Ok? ==> o.ce30Tx == (if o.ce30 then NBstr(P(pp, "transaction_ref")) else None)
  ensures o.Ok? ==> o.ce30Digest == (if o.ce30 then ProofDig(EvStr(pp, U("carrier_name")), EvStr(pp, U("tracking_number")), H) else None)
  ensures o.Ok? ==> o.ce30Note == (if o.ce30 then (if PspIsPaypal(pp) then L1094_0 else NullNote(PspVal(pp))) else [])
  ensures o.Ok? ==> o.ppPresent == (PspIsPaypal(pp) && !o.ce30 && FundVal(pp) != U("unknown"))
  ensures o.Ok? ==> o.ppTracking == (o.ppPresent && EvStr(pp, U("carrier_name")).Some? && EvStr(pp, U("tracking_number")).Some?)
  ensures o.Ok? ==> o.ppRefund == (o.ppPresent && EvStr(pp, U("refund_id")).Some?)
  ensures o.Ok? ==> o.ppSubmittable == (o.ppPresent && o.missing == Some([]))
  ensures o.Ok? ==> o.cited == (if PspIsPaypal(pp) then PPCited(StgVal(pp), Pass(pp).Some?) else (if PspVal(pp) == U("stripe") then StripeKeys(StgVal(pp), Pass(pp)) else if PspVal(pp) == U("adyen") then AdyenKeys(StgVal(pp), SchVal(pp), Pass(pp)) else SquareKeys(StgVal(pp), Pass(pp))) + TableInqCited(pp) + TableBundleCited(PspVal(pp), StgVal(pp), o.ce30))
{
  hide *;
  o := Compute(pp, H);
  Branch(pp, H);
  LRefused(pp, H);
  LEcho(pp, H);
  if PspIsPaypal(pp) {
    LSellerP(pp, H);
  }
  if !PspIsPaypal(pp) && !PspBad(pp) && PspVal(pp) == U("adyen") {
    LSellerA(pp, H);
  }
  if !PspIsPaypal(pp) && !PspBad(pp) && PspVal(pp) != U("adyen") {
    LSellerO(pp, H);
  }
  LInquiry(pp, H);
  if PspIsPaypal(pp) {
    LBundleP(pp, H);
  }
  if !PspIsPaypal(pp) && !PspBad(pp) {
    LBundleT(pp, H);
  }
  LExtra(pp, H);
  if PspIsPaypal(pp) {
    LProcessP(pp, H);
  }
  if !PspIsPaypal(pp) && !PspBad(pp) {
    LProcessT(pp, H);
  }
  reveal QRefused();
  reveal QEcho();
  reveal QSeller();
  reveal QInquiry();
  reveal QBundle();
  reveal QExtra();
  reveal QProcess();
}
method TwinComputeFull(pp: Opt<J>, H: seq<int> -> seq<int>) returns (o: Res)
{
  o := TwinCompute(pp, H);
}
method AssertSpec(pp: Opt<J>, H: seq<int> -> seq<int>)
{
  hide *;
  var o := TwinCompute(pp, H);
  assert PspBad(pp) ==> o == Refused(L910_0, L911_0 + JoinW(PSPS, U(", ")) + L912_0 + SJ(P(pp, "psp")));
  assert PspIsPaypal(pp) && !((ReasonValid(ReasonKey(pp)) || ReasonKey(pp) in INHERITED) && InL(P(pp, "lifecycle_stage"), PP_STAGES) && InL(P(pp, "funding_source"), FUNDS) && TimeOK(pp) && !(ReasonKey(pp) in INHERITED)) ==> o == (if !(ReasonValid(ReasonKey(pp)) || ReasonKey(pp) in INHERITED) then Refused(L925_0, L926_0 + JoinW(REASONS, U(", ")) + L927_0 + SJ(P(pp, "dispute_reason")) + L928_0) else if !InL(P(pp, "lifecycle_stage"), PP_STAGES) then Refused(L938_0, L939_0 + JoinW(PP_STAGES, U(", ")) + L940_0 + SJ(P(pp, "lifecycle_stage"))) else if !InL(P(pp, "funding_source"), FUNDS) then Refused(L950_0, L951_0 + JoinW(FUNDS, U(", ")) + L952_0 + SJ(P(pp, "funding_source"))) else if IsoT(P(pp, "dispute_create_time")).None? then Refused(L962_0, L963_0 + SJ(P(pp, "dispute_create_time"))) else if IsoT(P(pp, "as_of")).None? then Refused(L974_0, L975_0 + SJ(P(pp, "as_of"))) else if !Blank(P(pp, "seller_response_due_date")) && IsoT(P(pp, "seller_response_due_date")).None? then Refused(L988_0, L989_0 + SJ(P(pp, "seller_response_due_date"))) else ThrownX);
  assert !PspIsPaypal(pp) && !PspBad(pp) && !(InL(P(pp, "lifecycle_stage"), Stages(PspVal(pp))) && Blank(P(pp, "funding_source")) && TimeOK(pp)) ==> o == (if !InL(P(pp, "lifecycle_stage"), Stages(PspVal(pp))) then Refused(L464_0, L465_0 + PspVal(pp) + L465_1 + JoinW(Stages(PspVal(pp)), U(", ")) + L466_0 + SJ(P(pp, "lifecycle_stage")) + (if PspVal(pp) == U("adyen") then L467_1 else [])) else if !Blank(P(pp, "funding_source")) then Refused(L480_0, L481_0 + PspVal(pp) + L482_0 + SJ(P(pp, "funding_source")) + L483_0) else if IsoT(P(pp, "dispute_create_time")).None? then Refused(L962_0, L963_0 + SJ(P(pp, "dispute_create_time"))) else if IsoT(P(pp, "as_of")).None? then Refused(L974_0, L975_0 + SJ(P(pp, "as_of"))) else Refused(L988_0, L989_0 + SJ(P(pp, "seller_response_due_date"))));
  assert o.Ok? ==> o.psp == (if PspIsPaypal(pp) then None else Some(PspVal(pp)));
  assert o.Ok? ==> o.reason == (if PspIsPaypal(pp) then Orn(P(pp, "dispute_reason")) else NB(P(pp, "dispute_reason")));
  assert o.Ok? ==> o.stage == StgVal(pp);
  assert o.Ok? ==> o.funding == (if PspIsPaypal(pp) then Some(FundVal(pp)) else None);
  assert o.Ok? ==> Some(o.createMs) == IsoT(P(pp, "dispute_create_time"));
  assert o.Ok? ==> Some(o.asOfMs) == IsoT(P(pp, "as_of"));
  assert o.Ok? ==> o.reqType == (if PspIsPaypal(pp) then Some(ReqSpec(pp).etype) else None);
  assert o.Ok? ==> o.reqList == (if PspIsPaypal(pp) then Some(ReqSpec(pp).required) else None);
  assert o.Ok? ==> o.reqWhy == (if PspIsPaypal(pp) then ReqSpec(pp).why else if PspVal(pp) == U("square") then L828_0 else if PspVal(pp) == U("stripe") then L830_0 else L831_0);
  assert o.Ok? ==> o.evCarrier == EvStr(pp, U("carrier_name"));
  assert o.Ok? ==> o.evTracking == EvStr(pp, U("tracking_number"));
  assert o.Ok? ==> o.evRefund == EvStr(pp, U("refund_id"));
  assert o.Ok? ==> o.evNotes == EvStr(pp, U("notes"));
  assert o.Ok? ==> o.missing == (if PspIsPaypal(pp) then Some(MissingOf(ReqSpec(pp).required, pp)) else None);
  assert o.Ok? && !(!Pass(pp).Some? && !PspIsPaypal(pp) && PspVal(pp) == U("adyen") && StgVal(pp) == U("REQUEST_FOR_INFORMATION") && RfiVal(pp).Some?) ==> o.srDue == (if Pass(pp).Some? then Pass(pp) else if PspIsPaypal(pp) then (if StgVal(pp) == U("INQUIRY") then Some(CreateV(pp) + 10 * DAY_MS) else None) else if PspVal(pp) == U("adyen") && StgVal(pp) == U("NOTIFICATION_OF_CHARGEBACK") && NocVal(pp).Some? then Some(CreateV(pp) + NocVal(pp).v * DAY_MS) else None);
  assert o.Ok? ==> o.srDue.None? ==> o.srDays == None;
  assert o.Ok? ==> o.srPast == (if o.srDays.Some? then Some(o.srDays.v < 0) else None);
  assert o.Ok? && !(!Pass(pp).Some? && !PspIsPaypal(pp) && PspVal(pp) == U("adyen") && StgVal(pp) == U("REQUEST_FOR_INFORMATION") && RfiVal(pp).Some?) ==> o.srSrc == (if Pass(pp).Some? then U("passthrough") else if PspIsPaypal(pp) then (if StgVal(pp) == U("INQUIRY") then U("snapshot_rule_10_day") else U("not_stated")) else if PspVal(pp) == U("adyen") && StgVal(pp) == U("NOTIFICATION_OF_CHARGEBACK") && NocVal(pp).Some? then U("snapshot_rule_matrix_noc") else U("not_stated"));
  assert o.Ok? ==> o.inqDue == (if PspIsPaypal(pp) then (if StgVal(pp) == U("INQUIRY") then Some(CreateV(pp) + 20 * DAY_MS) else None) else if PspVal(pp) == U("stripe") && (StgVal(pp) == U("warning_needs_response") || StgVal(pp) == U("warning_under_review")) then Some(CreateV(pp) + 120 * DAY_MS) else None);
  assert o.Ok? ==> o.inqDue.None? ==> o.inqDays == None;
  assert o.Ok? ==> o.inqPast == (if o.inqDays.Some? then Some(o.inqDays.v < 0) else None);
  assert o.Ok? ==> o.inqSrc == (if o.inqDue.None? then None else Some(if PspIsPaypal(pp) then U("snapshot_rule_20_day") else L588_0));
  assert o.Ok? ==> o.inqBasis == (if o.inqDue.None? then None else Some(if PspIsPaypal(pp) then L1041_0 else L589_0));
  assert o.Ok? ==> o.ce30 == (if PspIsPaypal(pp) then StgVal(pp) == U("CHARGEBACK") && FundVal(pp) == U("card") else if PspVal(pp) == U("stripe") then StgVal(pp) == U("needs_response") && NBstr(P(pp, "card_network")).Some? else if PspVal(pp) == U("adyen") then AdyenCe30Stage(StgVal(pp)) && IsCard(pp) else StgVal(pp) == U("EVIDENCE_REQUIRED"));
  assert o.Ok? ==> o.kind == (if PspIsPaypal(pp) then (if StgVal(pp) == U("CHARGEBACK") && FundVal(pp) == U("card") then Some(L1051_0) else if FundVal(pp) == U("unknown") then None else Some(L1057_0)) else if o.ce30 then Some(L785_0) else None);
  assert o.Ok? ==> o.why == (if PspIsPaypal(pp) then (if StgVal(pp) == U("CHARGEBACK") && FundVal(pp) == U("card") then L1052_0 else if FundVal(pp) == U("unknown") then L1055_0 else if StgVal(pp) == U("CHARGEBACK") then L1059_0 else L1060_0) else Decide(PspVal(pp), StgVal(pp), NB(P(pp, "card_network")), SchVal(pp)).1);
  assert o.Ok? ==> o.ce30Label == (if o.ce30 then (if PspIsPaypal(pp) then L1076_0 else L795_0 + PspVal(pp) + L795_1) else []);
  assert o.Ok? ==> o.ce30Net == (if o.ce30 then NBstr(P(pp, "card_network")) else None);
  assert o.Ok? ==> o.ce30Tx == (if o.ce30 then NBstr(P(pp, "transaction_ref")) else None);
  assert o.Ok? ==> o.ce30Digest == (if o.ce30 then ProofDig(EvStr(pp, U("carrier_name")), EvStr(pp, U("tracking_number")), H) else None);
  assert o.Ok? ==> o.ce30Note == (if o.ce30 then (if PspIsPaypal(pp) then L1094_0 else NullNote(PspVal(pp))) else []);
  assert o.Ok? ==> o.ppPresent == (PspIsPaypal(pp) && !o.ce30 && FundVal(pp) != U("unknown"));
  assert o.Ok? ==> o.ppTracking == (o.ppPresent && EvStr(pp, U("carrier_name")).Some? && EvStr(pp, U("tracking_number")).Some?);
  assert o.Ok? ==> o.ppRefund == (o.ppPresent && EvStr(pp, U("refund_id")).Some?);
  assert o.Ok? ==> o.ppSubmittable == (o.ppPresent && o.missing == Some([]));
  assert o.Ok? ==> o.cited == (if PspIsPaypal(pp) then PPCited(StgVal(pp), Pass(pp).Some?) else (if PspVal(pp) == U("stripe") then StripeKeys(StgVal(pp), Pass(pp)) else if PspVal(pp) == U("adyen") then AdyenKeys(StgVal(pp), SchVal(pp), Pass(pp)) else SquareKeys(StgVal(pp), Pass(pp))) + TableInqCited(pp) + TableBundleCited(PspVal(pp), StgVal(pp), o.ce30));
}

// ---- Rendering the plain result to the tool's output shape ----
function O(o: Opt<seq<int>>): J { if o.Some? then S(o.v) else JNull }
function DueJ(due: Opt<int>, days: Opt<int>, past: Opt<bool>, src: seq<int>, basis: seq<int>): J {
  Obj([("due", if due.Some? then S(IsoOf(due.v)) else JNull),
    ("source", S(src)),
    ("basis", S(basis)),
    ("days_remaining", if days.Some? then JNum(days.v as real) else JNull),
    ("past_due", if past.Some? then JBool(past.v) else JNull)])
}
function Ce30J(lab: seq<int>, net: Opt<seq<int>>, tx: Opt<seq<int>>, dig: Opt<seq<int>>, note: seq<int>): J {
  Obj([("label", S(lab)),
    ("dispute", Obj([("network", O(net)), ("reason_code", JNull), ("transaction_ref", O(tx))])),
    ("evidence", Obj([("ap2_mandate", JNull), ("tap_signature", JNull), ("agentic_token", JNull),
      ("delivery_proof", if dig.Some? then Obj([("digest", S(dig.v)), ("bound_transaction_ref", O(tx))]) else JNull),
      ("prior_transactions", JNull)])),
    ("null_fields_note", S(note))])
}
function PPInfo(typ: Opt<seq<int>>, trk: bool, refu: bool, carrier: Opt<seq<int>>, tracking: Opt<seq<int>>, refund: Opt<seq<int>>): J {
  if typ == Some(U("PROOF_OF_FULFILLMENT")) then
    Obj([("tracking_info", if trk && carrier.Some? && tracking.Some? then Obj([("tracking_info_list", JArr([Obj([("carrier_name", O(carrier)), ("tracking_number", O(tracking))])]))]) else JObj([]))])
  else if typ == Some(U("PROOF_OF_REFUND")) then
    Obj([("refund_ids", if refu && refund.Some? then Obj([("refund_ids_list", JArr([O(refund)]))]) else JObj([]))])
  else JObj([])
}
function PPJ(typ: Opt<seq<int>>, trk: bool, refu: bool, carrier: Opt<seq<int>>, tracking: Opt<seq<int>>, refund: Opt<seq<int>>, notes: Opt<seq<int>>, sub: bool): J {
  Obj([("label", S(L1118_0)), ("evidences", JArr([Obj([("evidence_type", O(typ)), ("evidence_info", PPInfo(typ, trk, refu, carrier, tracking, refund))] + (if notes.Some? then [("notes", S(notes.v))] else []))])), ("submittable", JBool(sub))])
}
function ClauseByKey(k: seq<int>): J {
  var a := PpClause(k);
  if !a.JNull? then a else (var b := StClause(k); if !b.JNull? then b else (var d := AdClause(k); if !d.JNull? then d else SqClause(k)))
}
function Render(pp: Opt<J>, H: seq<int> -> seq<int>): R {
  hide *;
  var c := Compute(pp, H);
  match c
  case ThrownX => Thrown
  case Refused(code, detail) => Out(RefusedJ(code, detail))
  case Ok(psp, reason, stage, funding, createMs, asOfMs, srDue, srDays, srPast, srSrc, srBasis, inqDue, inqDays, inqPast, inqSrc, inqBasis, reqType, reqList, reqWhy, evCarrier, evTracking, evRefund, evNotes, missing, ce30, kind, why, ce30Label, ce30Net, ce30Tx, ce30Digest, ce30Note, ppPresent, ppTracking, ppRefund, ppSubmittable, cited) =>
    Out(Obj(
      (if psp.Some? then [("psp", S(psp.v))] else []) +
      [("dispute_reason", reason), ("lifecycle_stage", S(stage)), ("funding_source", O(funding)),
        ("dispute_create_time", S(IsoOf(createMs))), ("as_of", S(IsoOf(asOfMs))),
        ("deadlines", Obj([("seller_response", DueJ(srDue, srDays, srPast, srSrc, srBasis)),
          ("inquiry_stage", if inqDue.Some? && inqDays.Some? && inqPast.Some? && inqSrc.Some? && inqBasis.Some? then DueJ(inqDue, inqDays, inqPast, inqSrc.v, inqBasis.v) else JNull),
          ("escalation_available_until", if inqDue.Some? then S(IsoOf(inqDue.v)) else JNull)])),
        ("required_evidence", Obj([("evidence_type", O(reqType)), ("required", if reqList.Some? then Strs(reqList.v) else JNull), ("why", S(reqWhy))])),
        ("evidence_on_hand", Obj([("carrier_name", O(evCarrier)), ("tracking_number", O(evTracking)), ("refund_id", O(evRefund)), ("notes", O(evNotes))])),
        ("missing_evidence", if missing.Some? then Strs(missing.v) else JNull),
        ("bundle_decision", Obj([("ce30_applicable", JBool(ce30)), ("bundle_kind", O(kind)), ("reason", S(why))])),
        ("ce30_shaped_bundle", if ce30 then Ce30J(ce30Label, ce30Net, ce30Tx, ce30Digest, ce30Note) else JNull),
        ("paypal_process_evidence", if ppPresent then PPJ(reqType, ppTracking, ppRefund, evCarrier, evTracking, evRefund, evNotes, ppSubmittable) else JNull),
        ("cited_clauses", JArr(seq(|cited|, i requires 0 <= i < |cited| => ClauseByKey(cited[i])))),
        ("domain_errors", JArr([])), ("refusal_reason", JNull)]))
}
lemma WitnessTextRules()
  ensures Lower(U("ABC")) == U("abc")
  ensures Upper(U("abc")) == U("ABC")
{
}
lemma WitnessCalendarRules()
  ensures DaysFromCivil(1970, 1, 1) == 0
  ensures DaysFromCivil(2026, 10, 6) - DaysFromCivil(2026, 10, 1) == 5
  ensures ParseIso(U("2026-10-06T12:00:00Z")) == Some(1791288000000)
  ensures FloorDays(0) == 0
  ensures FloorDays(-1) == -1
{
}
opaque function PpClause(k: seq<int>): J {
  if k == U("seller_response_10_day_a") then ClauseJ(U("S1"), U("As a merchant, you can submit supporting documentation within 10 days after the inquiry starts."), U("https://developer.paypal.com/platforms/disputes/handle-disputes/use-disputes-api"))
  else if k == U("seller_response_10_day_b") then ClauseJ(U("S8"), U("You must respond within the first 10 days following a dispute creation."), U("https://www.paypal.com/us/cshelp/article/how-do-i-respond-to-%E2%80%98item-not-received%E2%80%99-and-%E2%80%98significantly-not-as-described%E2%80%99-disputes-help1083")) 
  else if k == U("miss_10_day_consequence") then ClauseJ(U("S8"), U("If you don't respond within these 10 days and the buyer escalates it to a claim, we will resolve the case in the buyer's favor."), U("https://www.paypal.com/us/cshelp/article/how-do-i-respond-to-%E2%80%98item-not-received%E2%80%99-and-%E2%80%98significantly-not-as-described%E2%80%99-disputes-help1083")) 
  else if k == U("inquiry_20_day") then ClauseJ(U("S1"), U("The inquiry stage lasts up to 20 days unless escalated to a claim."), U("https://developer.paypal.com/platforms/disputes/handle-disputes/use-disputes-api"))
  else if k == U("inquiry_auto_close") then ClauseJ(U("S8"), U("Disputes are closed automatically after 20 days unless you or the buyer escalate it."), U("https://www.paypal.com/us/cshelp/article/how-do-i-respond-to-%E2%80%98item-not-received%E2%80%99-and-%E2%80%98significantly-not-as-described%E2%80%99-disputes-help1083")) 
  else if k == U("due_date_definition") then ClauseJ(U("S5"), U("The date and time by when the merchant must respond to the dispute, in Internet date and time format."), U("https://developer.paypal.com/api/customer-disputes/v1/schema.json"))
  else if k == U("due_date_consequence") then ClauseJ(U("S5"), U("If the merchant does not respond by this date and time, the dispute is closed in the customer's favor."), U("https://developer.paypal.com/api/customer-disputes/v1/schema.json"))
  else if k == U("chargeback_no_number") then ClauseJ(U("S9"), U("please respond to us promptly as there are strict response deadlines required for chargebacks based on the issuer."), U("https://www.paypal.com/us/cshelp/article/evidence-to-provide-for-chargebacks-a-guide-for-sellers-help1103"))
  else if k == U("appeal_no_number") then ClauseJ(U("S2"), U("If the merchant does not appeal within the appeal period, the case is considered resolved."), U("https://developer.paypal.com/disputes/disputes-lifecycle"))
  else if k == U("chargeback_is_claim") then ClauseJ(U("S2"), U("CHARGEBACK. A customer or merchant escalates an inquiry to a claim, which authorizes PayPal to investigate the case and make a determination."), U("https://developer.paypal.com/disputes/disputes-lifecycle"))
  else JNull
}
opaque function StClause(k: seq<int>): J {
  if k == U("status_warning_needs_response") then ClauseJ(U("S2"), U("An inquiry that requires a response."), U("https://docs.stripe.com/api/disputes/object"))
  else if k == U("status_warning_under_review") then ClauseJ(U("S2"), U("An inquiry under review after evidence submission."), U("https://docs.stripe.com/api/disputes/object"))
  else if k == U("status_warning_closed") then ClauseJ(U("S2"), U("An inquiry closed without becoming a formal dispute."), U("https://docs.stripe.com/api/disputes/object"))
  else if k == U("status_needs_response") then ClauseJ(U("S2"), U("A dispute that requires a response."), U("https://docs.stripe.com/api/disputes/object"))
  else if k == U("status_under_review") then ClauseJ(U("S2"), U("A dispute under review after evidence submission."), U("https://docs.stripe.com/api/disputes/object"))
  else if k == U("status_won") then ClauseJ(U("S2"), U("A dispute resolved in the merchant's favor."), U("https://docs.stripe.com/api/disputes/object"))
  else if k == U("status_lost") then ClauseJ(U("S2"), U("A dispute resolved in the customer's favor."), U("https://docs.stripe.com/api/disputes/object"))
  else if k == U("status_prevented") then ClauseJ(U("S2"), U("A dispute that was prevented from becoming a formal chargeback."), U("https://docs.stripe.com/api/disputes/object"))
  else if k == U("response_window") then ClauseJ(U("S4"), U("you have a limited window to respond (usually 7 to 21 days, depending on the card network)"), U("https://docs.stripe.com/disputes/responding"))
  else if k == U("miss_deadline") then ClauseJ(U("S4"), U("If you don't respond before the deadline, you automatically lose the dispute and can't retrieve the disputed funds."), U("https://docs.stripe.com/disputes/responding"))
  else if k == U("inquiry_close") then ClauseJ(U("S3"), U("If an inquiry remains open for 120 days without escalating to a chargeback, Stripe marks it as closed in both the Dashboard and API."), U("https://docs.stripe.com/disputes/how-disputes-work"))
  else if k == U("due_by_def") then ClauseJ(U("S2"), U("Date by which evidence must be submitted in order to successfully challenge dispute."), U("https://docs.stripe.com/api/disputes/object"))
  else if k == U("due_by_zero") then ClauseJ(U("S2"), U("Will be 0 if the customer's bank or credit card company doesn't allow a response for this particular dispute."), U("https://docs.stripe.com/api/disputes/object"))
  else if k == U("issuer_decision") then ClauseJ(U("S3"), U("the issuer has a limited time to evaluate it and decide the outcome: usually 60-75 days, depending on the card network"), U("https://docs.stripe.com/disputes/how-disputes-work"))
  else if k == U("escalate") then ClauseJ(U("S4"), U("If an inquiry escalates to a chargeback, you must submit another response for the dispute."), U("https://docs.stripe.com/disputes/responding"))
  else if k == U("ce30") then ClauseJ(U("S4"), U("Stripe automatically evaluates your transaction history to determine eligibility with Visa Compelling Evidence 3.0."), U("https://docs.stripe.com/disputes/responding"))
  else JNull
}
opaque function AdClause(k: seq<int>): J {
  if k == U("matrix_intro") then ClauseJ(U("A5"), U("The following table shows the timeframe (in calendar days) to exercise and defend a chargeback for various schemes."), U("https://docs.adyen.com/risk-management/understanding-disputes/dispute-timeframes"))
  else if k == U("noc_defense_start") then ClauseJ(U("A1"), U("This is your starting point for the defense, and marks the start of the defense period."), U("https://docs.adyen.com/risk-management/disputes-api"))
  else if k == U("noc_stage") then ClauseJ(U("A6"), U("A chargeback has been initiated by the issuer, and can be defended."), U("https://docs.adyen.com/risk-management/understanding-disputes/dispute-process-and-flow"))
  else if k == U("chargeback_stage") then ClauseJ(U("A6"), U("The disputed amount is withdrawn from your account."), U("https://docs.adyen.com/risk-management/understanding-disputes/dispute-process-and-flow"))
  else if k == U("rfi_stage") then ClauseJ(U("A6"), U("The issuer requests more information about the transaction. At this stage, no money is withdrawn from your account."), U("https://docs.adyen.com/risk-management/understanding-disputes/dispute-process-and-flow"))
  else if k == U("second_cb") then ClauseJ(U("A6"), U("A second chargeback occurs when the issuer declines your defense, when you or Adyen accept a pre-arbitration case\U{2026}"), U("https://docs.adyen.com/risk-management/understanding-disputes/dispute-process-and-flow"))
  else if k == U("cb_reversed") then ClauseJ(U("A6"), U("The disputed amount is transferred back to your account."), U("https://docs.adyen.com/risk-management/understanding-disputes/dispute-process-and-flow"))
  else if k == U("nof_stage") then ClauseJ(U("A6"), U("This is not a dispute, and no money is withdrawn"), U("https://docs.adyen.com/risk-management/understanding-disputes/dispute-process-and-flow"))
  else if k == U("info_supplied") then ClauseJ(U("A1"), U("After you defend the dispute, you can no longer supply additional information."), U("https://docs.adyen.com/risk-management/disputes-api"))
  else if k == U("visa_9") then ClauseJ(U("A5"), U("From 21 July 2025, the response timeframe for disputes opened on payments processed locally in the United States and Canada is 9 days."), U("https://docs.adyen.com/risk-management/understanding-disputes/dispute-timeframes"))
  else if k == U("visa_18") then ClauseJ(U("A5"), U("For disputes opened before this date in the United States or Canada, and for all other countries and regions, the response timeframe is 18 days."), U("https://docs.adyen.com/risk-management/understanding-disputes/dispute-timeframes"))
  else if k == U("klarna_14") then ClauseJ(U("A5"), U("14 days for consumer reason codes."), U("https://docs.adyen.com/risk-management/understanding-disputes/dispute-timeframes"))
  else if k == U("klarna_7") then ClauseJ(U("A5"), U("7 days for RFIs with reason code `unauthorized_purchase`."), U("https://docs.adyen.com/risk-management/understanding-disputes/dispute-timeframes"))
  else if k == U("klarna_96h") then ClauseJ(U("A5"), U("96 hours for RFIs with reason code `high_risk_order`."), U("https://docs.adyen.com/risk-management/understanding-disputes/dispute-timeframes"))
  else if k == U("prearb_reason_code") then ClauseJ(U("A5"), U("The time you have to accept or decline a pre-arbitration case depends on the dispute reason code."), U("https://docs.adyen.com/risk-management/understanding-disputes/dispute-timeframes"))
  else if k == U("arb_months") then ClauseJ(U("A5"), U("The scheme arbitration process can take several months to complete."), U("https://docs.adyen.com/risk-management/understanding-disputes/dispute-timeframes"))
  else JNull
}
opaque function SqClause(k: seq<int>): J {
  if k == U("typical") then ClauseJ(U("Q3"), U("A seller typically has 14 days or less to respond to a new dispute."), U("https://developer.squareup.com/docs/disputes-api/sandbox-testing"))
  else if k == U("due_at") then ClauseJ(U("Q4"), U("The deadline by which the seller must respond to the dispute, in RFC 3339 format."), U("https://github.com/square/connect-api-specification"))
  else if k == U("due_at_def") then ClauseJ(U("Q2"), U("the `due_at` deadline by which the seller must respond (by accepting or challenging the dispute)"), U("https://developer.squareup.com/docs/disputes-api/process-disputes"))
  else if k == U("due_at_expiry") then ClauseJ(U("Q2"), U("If the `due_at` deadline passes with no action from the seller, Square automatically challenges the dispute on the seller's behalf."), U("https://developer.squareup.com/docs/disputes-api/process-disputes"))
  else if k == U("bank_initiated") then ClauseJ(U("Q2"), U("Dispute objects are created by Square when a bank sends a notification that a cardholder is initiating a chargeback."), U("https://developer.squareup.com/docs/disputes-api/process-disputes"))
  else if k == U("state_inquiry_ev") then ClauseJ(U("Q4"), U("The initial state of an inquiry with evidence required"), U("https://github.com/square/connect-api-specification"))
  else if k == U("state_inquiry_proc") then ClauseJ(U("Q4"), U("Inquiry evidence has been submitted and the bank is processing the inquiry"), U("https://github.com/square/connect-api-specification"))
  else if k == U("state_inquiry_closed") then ClauseJ(U("Q4"), U("The inquiry is complete"), U("https://github.com/square/connect-api-specification"))
  else if k == U("state_ev_required") then ClauseJ(U("Q4"), U("The initial state of a dispute with evidence required"), U("https://github.com/square/connect-api-specification"))
  else if k == U("state_processing") then ClauseJ(U("Q4"), U("Dispute evidence has been submitted and the bank is processing the dispute"), U("https://github.com/square/connect-api-specification"))
  else if k == U("state_won") then ClauseJ(U("Q4"), U("The bank has completed processing the dispute and the seller has won"), U("https://github.com/square/connect-api-specification"))
  else if k == U("state_lost") then ClauseJ(U("Q4"), U("The bank has completed processing the dispute and the seller has lost"), U("https://github.com/square/connect-api-specification"))
  else if k == U("state_accepted") then ClauseJ(U("Q4"), U("The seller has accepted the dispute"), U("https://github.com/square/connect-api-specification"))
  else JNull
}
const PSPS: seq<seq<int>> := [U("paypal"), U("stripe"), U("adyen"), U("square")]
const PP_STAGES: seq<seq<int>> := [U("INQUIRY"), U("CHARGEBACK"), U("PRE_ARBITRATION"), U("ARBITRATION")]
const ST_STAGES: seq<seq<int>> := [U("warning_needs_response"), U("warning_under_review"), U("warning_closed"), U("needs_response"), U("under_review"), U("won"), U("lost"), U("prevented")]
const AD_STAGES: seq<seq<int>> := [U("NOTIFICATION_OF_FRAUD"), U("REQUEST_FOR_INFORMATION"), U("NOTIFICATION_OF_CHARGEBACK"), U("CHARGEBACK"), U("INFORMATION_SUPPLIED"), U("CHARGEBACK_REVERSED"), U("SECOND_CHARGEBACK"), U("PREARBITRATION_OPEN"), U("SCHEME_ARBITRATION")]
const SQ_STAGES: seq<seq<int>> := [U("INQUIRY_EVIDENCE_REQUIRED"), U("INQUIRY_PROCESSING"), U("INQUIRY_CLOSED"), U("EVIDENCE_REQUIRED"), U("PROCESSING"), U("WON"), U("LOST"), U("ACCEPTED")]
const FUNDS: seq<seq<int>> := [U("card"), U("paypal_balance_or_bank"), U("unknown")]
const AD_SCHEMES: seq<seq<int>> := [U("visa"), U("mastercard"), U("amex"), U("diners"), U("discover"), U("cup"), U("jcb"), U("affirm"), U("afterpay_clearpay"), U("klarna"), U("nyce"), U("pulse"), U("accel_star"), U("twint")]
const AD_CARD: seq<seq<int>> := [U("visa"), U("mastercard"), U("amex"), U("diners"), U("discover"), U("cup"), U("jcb")]
const REASONS: seq<seq<int>> := [U("MERCHANDISE_OR_SERVICE_NOT_RECEIVED"), U("MERCHANDISE_OR_SERVICE_NOT_AS_DESCRIBED"), U("UNAUTHORISED"), U("CREDIT_NOT_PROCESSED")]
datatype Spec = Spec(etype: seq<int>, required: seq<seq<int>>, why: seq<int>)
function ReasonSpec(k: seq<int>): Opt<Spec> {
  if k == U("MERCHANDISE_OR_SERVICE_NOT_RECEIVED") then Some(Spec(U("PROOF_OF_FULFILLMENT"), [U("carrier_name"), U("tracking_number")], U("prove delivery: carrier name + tracking number for the shipment")))
  else if k == U("MERCHANDISE_OR_SERVICE_NOT_AS_DESCRIBED") then Some(Spec(U("OTHER"), [U("notes")], U("product description proving as-described condition, or the return policy text")))
  else if k == U("UNAUTHORISED") then Some(Spec(U("PROOF_OF_FULFILLMENT"), [U("carrier_name"), U("tracking_number")], U("prove the goods reached the cardholder (or their address) with carrier + tracking")))
  else if k == U("CREDIT_NOT_PROCESSED") then Some(Spec(U("PROOF_OF_REFUND"), [U("refund_id")], U("the refund transaction id showing the credit was issued")))
  else None
}
function RfiDays(k: seq<int>): Opt<int> {
  if k == U("amex") then Some(14)
  else if k == U("diners") then Some(18)
  else if k == U("discover") then Some(18)
  else if k == U("cup") then Some(30)
  else if k == U("jcb") then Some(18)
  else if k == U("afterpay_clearpay") then Some(13)
  else None
}
function NocDays(k: seq<int>): Opt<int> {
  if k == U("mastercard") then Some(40)
  else if k == U("amex") then Some(14)
  else if k == U("diners") then Some(25)
  else if k == U("discover") then Some(25)
  else if k == U("cup") then Some(30)
  else if k == U("jcb") then Some(40)
  else if k == U("affirm") then Some(15)
  else if k == U("nyce") then Some(30)
  else if k == U("pulse") then Some(30)
  else if k == U("accel_star") then Some(30)
  else if k == U("twint") then Some(10)
  else None
}
opaque const L461_0 := U("string")
opaque const L464_0 := U("REFUSED_UNKNOWN_LIFECYCLE_STAGE")
opaque const L465_0 := U("lifecycle_stage for psp ")
opaque const L465_1 := U(" must be one of ")
opaque const L465_2 := U(", ")
opaque const L466_0 := U("; received ")
opaque const L467_0 := U("adyen")
opaque const L467_1 := U(". Outcome-only webhook event codes carry no deadline rule.")
opaque const L467_2 := U("")
opaque const L469_0 := U("ART775_INPUT_REFUSED")
opaque const L480_0 := U("REFUSED_FUNDING_SOURCE_NOT_APPLICABLE")
opaque const L481_0 := U("funding_source is a PayPal-path input and is not part of the ")
opaque const L482_0 := U(" deadline table; received ")
opaque const L483_0 := U(". The payment rail for this PSP enters through its own vocabulary (Stripe: card_network card vs local payment method; Adyen: the scheme in card_network; Square: bank-initiated card chargeback).")
opaque const L485_0 := U("ART775_INPUT_REFUSED")
opaque const L493_0 := U("REFUSED_BAD_DISPUTE_CREATE_TIME")
opaque const L494_0 := U("dispute_create_time must be an ISO-8601 UTC timestamp YYYY-MM-DDTHH:MM:SS(.SSS)Z; received ")
opaque const L497_0 := U("ART775_INPUT_REFUSED")
opaque const L505_0 := U("REFUSED_BAD_AS_OF")
opaque const L506_0 := U("as_of must be an ISO-8601 UTC timestamp YYYY-MM-DDTHH:MM:SS(.SSS)Z; the kernel never reads a wall clock; received ")
opaque const L509_0 := U("ART775_INPUT_REFUSED")
opaque const L519_0 := U("REFUSED_BAD_SELLER_RESPONSE_DUE_DATE")
opaque const L520_0 := U("seller_response_due_date, when supplied, must be an ISO-8601 UTC timestamp YYYY-MM-DDTHH:MM:SS(.SSS)Z; received ")
opaque const L523_0 := U("ART775_INPUT_REFUSED")
opaque const L528_0 := U("object")
opaque const L530_0 := U("string")
opaque const L531_0 := U("string")
opaque const L532_0 := U("string")
opaque const L533_0 := U("string")
opaque const L537_0 := U("string")
opaque const L538_0 := U("string")
opaque const L539_0 := U("adyen")
opaque const L541_0 := U("string")
opaque const L547_0 := U("stripe")
opaque const L550_0 := U("passthrough")
opaque const L551_0 := U("seller_response_due_date passthrough: Stripe evidence_details.due_by is \"Date by which evidence must be submitted in order to successfully challenge dispute.\" (S2); \"Will be 0 if the customer's bank or credit card company doesn't allow a response for this particular dispute.\" (S2); consequence \"If you don't respond before the deadline, you automatically lose the dispute and can't retrieve the disputed funds.\" (S4)")
opaque const L553_0 := U("due_by_def")
opaque const L553_1 := U("due_by_zero")
opaque const L553_2 := U("miss_deadline")
opaque const L554_0 := U("needs_response")
opaque const L554_1 := U("warning_needs_response")
opaque const L556_0 := U("not_stated")
opaque const L557_0 := U("Stripe response window in days: NOT STATED as a single number. Stripe states \"you have a limited window to respond (usually 7 to 21 days, depending on the card network)\" (S4) \U{2014} a card-network range \U{2014} and the day-count formula behind evidence_details.due_by is not stated (S2 returns the timestamp only). Supply seller_response_due_date to pass Stripe's own due_by timestamp through.")
opaque const L559_0 := U("response_window")
opaque const L559_1 := U("due_by_def")
opaque const L560_0 := U("under_review")
opaque const L560_1 := U("warning_under_review")
opaque const L562_0 := U("not_stated")
opaque const L563_0 := U("Response already submitted; the response window is spent. Issuer decision window: \"the issuer has a limited time to evaluate it and decide the outcome: usually 60-75 days, depending on the card network\" (S3) \U{2014} a range, not a computable date.")
opaque const L565_0 := U("under_review")
opaque const L565_1 := U("status_under_review")
opaque const L565_2 := U("status_warning_under_review")
opaque const L565_3 := U("issuer_decision")
opaque const L566_0 := U("warning_closed")
opaque const L568_0 := U("not_stated")
opaque const L569_0 := U("\"An inquiry closed without becoming a formal dispute.\" (S2): closed inquiry, no response deadline.")
opaque const L571_0 := U("status_warning_closed")
opaque const L572_0 := U("prevented")
opaque const L574_0 := U("not_stated")
opaque const L575_0 := U("\"A dispute that was prevented from becoming a formal chargeback.\" (S2): prevented dispute, no response deadline.")
opaque const L577_0 := U("status_prevented")
opaque const L580_0 := U("not_stated")
opaque const L581_0 := U("won")
opaque const L581_1 := U("\"A dispute resolved in the merchant's favor.\"")
opaque const L581_2 := U("\"A dispute resolved in the customer's favor.\"")
opaque const L582_0 := U(" (S2): decided dispute, no response deadline.")
opaque const L584_0 := U("won")
opaque const L584_1 := U("status_won")
opaque const L584_2 := U("status_lost")
opaque const L586_0 := U("warning_needs_response")
opaque const L586_1 := U("warning_under_review")
opaque const L588_0 := U("snapshot_rule_120_day")
opaque const L589_0 := U("Snapshot rule: \"If an inquiry remains open for 120 days without escalating to a chargeback, Stripe marks it as closed in both the Dashboard and API.\" (S3); escalation consequence \"If an inquiry escalates to a chargeback, you must submit another response for the dispute.\" (S4)")
opaque const L591_0 := U("inquiry_close")
opaque const L591_1 := U("escalate")
opaque const L593_0 := U("adyen")
opaque const L596_0 := U("passthrough")
opaque const L597_0 := U("seller_response_due_date passthrough (caller-supplied due timestamp): Adyen's fetched pages state no deadline-date field on the dispute object (NOT STATED); the stated anchor is the Notification of Chargeback, which \"marks the start of the defense period\" (A1).")
opaque const L599_0 := U("noc_defense_start")
opaque const L600_0 := U("NOTIFICATION_OF_CHARGEBACK")
opaque const L603_0 := U("not_stated")
opaque const L604_0 := U("Scheme not supplied. Adyen's timeframes are per scheme: \"The following table shows the timeframe (in calendar days) to exercise and defend a chargeback for various schemes.\" (A5). Supply card_network (one of ")
opaque const L604_1 := U(", ")
opaque const L604_2 := U(") or seller_response_due_date.")
opaque const L606_0 := U("matrix_intro")
opaque const L607_0 := U("visa")
opaque const L609_0 := U("not_stated")
opaque const L610_0 := U("Visa chargeback response window: NOT STATED as a single number. BOTH conditions are stated and this calculator cannot distinguish them. \"From 21 July 2025, the response timeframe for disputes opened on payments processed locally in the United States and Canada is 9 days.\" (A5); \"For disputes opened before this date in the United States or Canada, and for all other countries and regions, the response timeframe is 18 days.\" (A5). The payment's processing region is not an input, so no number is chosen. Supply seller_response_due_date.")
opaque const L612_0 := U("visa_9")
opaque const L612_1 := U("visa_18")
opaque const L616_0 := U("snapshot_rule_matrix_noc")
opaque const L617_0 := U("Snapshot rule: Adyen timeframe-matrix row \"Your response to Chargeback (from NoC date)\", ")
opaque const L617_1 := U(" column, ")
opaque const L617_2 := U(" calendar days (A5); anchor: dispute_create_time as the NoC timestamp, which \"marks the start of the defense period\" (A1); \"A chargeback has been initiated by the issuer, and can be defended.\" (A6).")
opaque const L619_0 := U("matrix_intro")
opaque const L619_1 := U("noc_defense_start")
opaque const L619_2 := U("noc_stage")
opaque const L622_0 := U("not_stated")
opaque const L623_0 := U("Response window for scheme ")
opaque const L623_1 := U(" at this stage: NOT STATED (the A5 matrix cell is n/a for this scheme in this row; columns: ")
opaque const L623_2 := U(", ")
opaque const L623_3 := U("). No number is stated for this scheme and stage. Supply seller_response_due_date.")
opaque const L625_0 := U("matrix_intro")
opaque const L627_0 := U("REQUEST_FOR_INFORMATION")
opaque const L630_0 := U("not_stated")
opaque const L631_0 := U("Scheme not supplied. Adyen's timeframes are per scheme: \"The following table shows the timeframe (in calendar days) to exercise and defend a chargeback for various schemes.\" (A5). Supply card_network (one of ")
opaque const L631_1 := U(", ")
opaque const L631_2 := U(") or seller_response_due_date.")
opaque const L633_0 := U("matrix_intro")
opaque const L634_0 := U("klarna")
opaque const L636_0 := U("not_stated")
opaque const L637_0 := U("Klarna RFI response window: NOT STATED as a single number. THREE reason-dependent values are stated and no reason code is an input. \"14 days for consumer reason codes.\" (A5); \"7 days for RFIs with reason code `unauthorized_purchase`.\" (A5); \"96 hours for RFIs with reason code `high_risk_order`.\" (A5). No number is chosen. Supply seller_response_due_date.")
opaque const L639_0 := U("klarna_14")
opaque const L639_1 := U("klarna_7")
opaque const L639_2 := U("klarna_96h")
opaque const L643_0 := U("snapshot_rule_matrix_rfi")
opaque const L644_0 := U("Snapshot rule: Adyen timeframe-matrix row \"Your response (from RFI date)\", ")
opaque const L644_1 := U(" column, ")
opaque const L644_2 := U(" calendar days (A5); anchor: dispute_create_time as the RFI timestamp; \"The issuer requests more information about the transaction. At this stage, no money is withdrawn from your account.\" (A6).")
opaque const L646_0 := U("matrix_intro")
opaque const L646_1 := U("rfi_stage")
opaque const L649_0 := U("not_stated")
opaque const L650_0 := U("Response window for scheme ")
opaque const L650_1 := U(" at the RFI stage: NOT STATED (the A5 \"Your response (from RFI date)\" row lists n/a for this scheme; visa and mastercard are n/a cells there; columns: ")
opaque const L650_2 := U(", ")
opaque const L650_3 := U("). Supply seller_response_due_date.")
opaque const L652_0 := U("matrix_intro")
opaque const L654_0 := U("CHARGEBACK")
opaque const L656_0 := U("not_stated")
opaque const L657_0 := U("Deadline from this stage's own timestamp: NOT STATED. The A5 response row is anchored \"from NoC date\", and the NoC is what \"marks the start of the defense period\" (A1); \"The disputed amount is withdrawn from your account.\" (A6) is the debit that follows. Supply the NoC timestamp as dispute_create_time with stage NOTIFICATION_OF_CHARGEBACK for the matrix rule, or pass seller_response_due_date.")
opaque const L659_0 := U("noc_defense_start")
opaque const L659_1 := U("chargeback_stage")
opaque const L660_0 := U("PREARBITRATION_OPEN")
opaque const L662_0 := U("not_stated")
opaque const L663_0 := U("Pre-arbitration accept/decline window in days: NOT STATED. \"The time you have to accept or decline a pre-arbitration case depends on the dispute reason code.\" (A5); no number.")
opaque const L665_0 := U("prearb_reason_code")
opaque const L666_0 := U("SCHEME_ARBITRATION")
opaque const L668_0 := U("not_stated")
opaque const L669_0 := U("Scheme arbitration duration in days: NOT STATED. \"The scheme arbitration process can take several months to complete.\" (A5); no number.")
opaque const L671_0 := U("arb_months")
opaque const L672_0 := U("NOTIFICATION_OF_FRAUD")
opaque const L674_0 := U("not_stated")
opaque const L675_0 := U("NOF response window: NOT STATED. \"This is not a dispute, and no money is withdrawn\" (A6): a fraud notification carries no response deadline.")
opaque const L677_0 := U("nof_stage")
opaque const L678_0 := U("INFORMATION_SUPPLIED")
opaque const L680_0 := U("not_stated")
opaque const L681_0 := U("Response window after defense: NOT STATED as a remaining deadline. \"After you defend the dispute, you can no longer supply additional information.\" (A1): the response is made; the final-decision window runs from the defense date (A5 matrix), which this calculator does not take as an input.")
opaque const L683_0 := U("info_supplied")
opaque const L684_0 := U("CHARGEBACK_REVERSED")
opaque const L686_0 := U("not_stated")
opaque const L687_0 := U("Merchant response window in this stage: NOT STATED. \"The disputed amount is transferred back to your account.\" (A6): the issuer reviews the defense in this stage; no merchant response window is stated.")
opaque const L689_0 := U("cb_reversed")
opaque const L692_0 := U("not_stated")
opaque const L693_0 := U("Second-chargeback response window: NOT STATED. \"A second chargeback occurs when the issuer declines your defense, when you or Adyen accept a pre-arbitration case\U{2026}\" (A6): the A5 matrix states no response window for second chargebacks.")
opaque const L695_0 := U("second_cb")
opaque const L701_0 := U("passthrough")
opaque const L702_0 := U("seller_response_due_date passthrough: Square due_at is \"The deadline by which the seller must respond to the dispute, in RFC 3339 format.\" (Q4); \"the `due_at` deadline by which the seller must respond (by accepting or challenging the dispute)\" (Q2); consequence \"If the `due_at` deadline passes with no action from the seller, Square automatically challenges the dispute on the seller's behalf.\" (Q2)")
opaque const L704_0 := U("due_at")
opaque const L704_1 := U("due_at_def")
opaque const L704_2 := U("due_at_expiry")
opaque const L705_0 := U("EVIDENCE_REQUIRED")
opaque const L705_1 := U("INQUIRY_EVIDENCE_REQUIRED")
opaque const L707_0 := U("not_stated")
opaque const L708_0 := U("Square response window in days: NOT STATED as a rule number. \"A seller typically has 14 days or less to respond to a new dispute.\" (Q3) is a typical figure, not a stated window; the per-dispute deadline is due_at, \"The deadline by which the seller must respond to the dispute, in RFC 3339 format.\" (Q4). Supply seller_response_due_date to pass Square's own due_at through.")
opaque const L710_0 := U("typical")
opaque const L710_1 := U("due_at")
opaque const L711_0 := U("PROCESSING")
opaque const L711_1 := U("INQUIRY_PROCESSING")
opaque const L713_0 := U("not_stated")
opaque const L714_0 := U("PROCESSING")
opaque const L714_1 := U("\"Dispute evidence has been submitted and the bank is processing the dispute\"")
opaque const L714_2 := U("\"Inquiry evidence has been submitted and the bank is processing the inquiry\"")
opaque const L715_0 := U(" (Q4): evidence is in; the bank decision window in days is not stated on the fetched pages.")
opaque const L717_0 := U("PROCESSING")
opaque const L717_1 := U("state_processing")
opaque const L717_2 := U("state_inquiry_proc")
opaque const L718_0 := U("INQUIRY_CLOSED")
opaque const L720_0 := U("not_stated")
opaque const L721_0 := U("\"The inquiry is complete\" (Q4): closed inquiry, no response deadline.")
opaque const L723_0 := U("state_inquiry_closed")
opaque const L724_0 := U("ACCEPTED")
opaque const L726_0 := U("not_stated")
opaque const L727_0 := U("\"The seller has accepted the dispute\" (Q4): accepted dispute, no response deadline.")
opaque const L729_0 := U("state_accepted")
opaque const L732_0 := U("not_stated")
opaque const L733_0 := U("WON")
opaque const L733_1 := U("\"The bank has completed processing the dispute and the seller has won\"")
opaque const L733_2 := U("\"The bank has completed processing the dispute and the seller has lost\"")
opaque const L734_0 := U(" (Q4): decided dispute, no response deadline.")
opaque const L736_0 := U("WON")
opaque const L736_1 := U("state_won")
opaque const L736_2 := U("state_lost")
opaque const L747_0 := U("stripe")
opaque const L748_0 := U("warning_")
opaque const L749_0 := U("Inquiry stage: ")
opaque const L749_1 := U("warning_needs_response")
opaque const L749_2 := U("\"An inquiry that requires a response.\"")
opaque const L749_3 := U("warning_under_review")
opaque const L749_4 := U("\"An inquiry under review after evidence submission.\"")
opaque const L749_5 := U("\"An inquiry closed without becoming a formal dispute.\"")
opaque const L749_6 := U(" (S2) \U{2014} not a formal dispute, so no network evidence bundle. ")
opaque const L749_7 := U("warning_needs_response")
opaque const L749_8 := U("If it escalates, \"If an inquiry escalates to a chargeback, you must submit another response for the dispute.\" (S4)")
opaque const L749_9 := U("")
opaque const L750_0 := U("No network evidence bundle: ")
opaque const L750_1 := U("prevented")
opaque const L750_2 := U("\"A dispute that was prevented from becoming a formal chargeback.\"")
opaque const L750_3 := U("under_review")
opaque const L750_4 := U("\"A dispute under review after evidence submission.\"")
opaque const L750_5 := U("the dispute is decided")
opaque const L750_6 := U(" (S2) \U{2014} no live network-chargeback response.")
opaque const L751_0 := U("adyen")
opaque const L752_0 := U("NOTIFICATION_OF_FRAUD")
opaque const L753_0 := U("\"This is not a dispute, and no money is withdrawn\" (A6): informational fraud notification, no network evidence bundle.")
opaque const L754_0 := U("REQUEST_FOR_INFORMATION")
opaque const L755_0 := U("\"The issuer requests more information about the transaction. At this stage, no money is withdrawn from your account.\" (A6): information request, not a chargeback; no network evidence bundle.")
opaque const L756_0 := U("No network evidence bundle at this stage (")
opaque const L756_1 := U("): the snapshot places the defendable network chargeback at the Notification of Chargeback (\"A chargeback has been initiated by the issuer, and can be defended.\" (A6)).")
opaque const L758_0 := U("INQUIRY_")
opaque const L759_0 := U("Inquiry state (")
opaque const L759_1 := U(", Q4): not a formal dispute; no network evidence bundle.")
opaque const L760_0 := U("No network evidence bundle: ")
opaque const L760_1 := U(" (Q4) carries no live evidence submission.")
opaque const L762_0 := U("stripe")
opaque const L765_0 := U("CE3.0-shaped bundle withheld: card_network not supplied. \"A dispute that requires a response.\" (S2) is a formal dispute, but the status alone does not state the funding rail (card vs local payment method; Stripe states LPM disputes exist), and CE3.0 is a card-network program. Supply card_network to attest the card rail.")
opaque const L768_0 := U("Formal dispute at the response stage (\"A dispute that requires a response.\" (S2)) on the card rail ")
opaque const L768_1 := U("; Stripe itself runs the card-network program here: \"Stripe automatically evaluates your transaction history to determine eligibility with Visa Compelling Evidence 3.0.\" (S4). CE3.0-shaped bundle emitted for consumption by art-297.")
opaque const L770_0 := U("adyen")
opaque const L773_0 := U("NOTIFICATION_OF_CHARGEBACK")
opaque const L774_0 := U("\"A chargeback has been initiated by the issuer, and can be defended.\" (A6) at the stage that \"marks the start of the defense period\" (A1)")
opaque const L775_0 := U("\"The disputed amount is withdrawn from your account.\" (A6) \U{2014} the scheme chargeback stage")
opaque const L776_0 := U(", on card-network scheme ")
opaque const L776_1 := U(". CE3.0 is a card-network program; CE3.0-shaped bundle emitted for consumption by art-297.")
opaque const L779_0 := U("CE3.0-shaped bundle withheld: scheme ")
opaque const L779_1 := U(" is not a card-network scheme (card schemes: ")
opaque const L779_2 := U(", ")
opaque const L779_3 := U("); CE3.0 is a card-network program and Adyen's matrix rails include non-card schemes (A5).")
opaque const L783_0 := U("\"Dispute objects are created by Square when a bank sends a notification that a cardholder is initiating a chargeback.\" (Q2) \U{2014} every Square dispute is a bank-initiated card chargeback \U{2014} at state EVIDENCE_REQUIRED (\"The initial state of a dispute with evidence required\" (Q4)). CE3.0-shaped bundle emitted for consumption by art-297.")
opaque const L785_0 := U("ce30_shaped")
opaque const L790_0 := U("PROOF_OF_FULFILLMENT")
opaque const L795_0 := U("CE3.0-shaped bundle for consumption by art-297 (mcp:lint_compelling_evidence_ce30_agentic); Visa CE3.0 is a card-network program, not a ")
opaque const L795_1 := U(" one")
opaque const L813_0 := U("ap2_mandate, tap_signature, agentic_token: no ")
opaque const L813_1 := U(" counterpart in its fetched snapshot (no such fields in ")
opaque const L813_2 := U("stripe")
opaque const L813_3 := U("the dispute object's evidence object (S2)")
opaque const L813_4 := U("adyen")
opaque const L813_5 := U("the defense document types (A2)")
opaque const L813_6 := U("the Disputes API evidence types (Q4)")
opaque const L813_7 := U("). reason_code: ")
opaque const L813_8 := U("stripe")
opaque const L813_9 := U("Stripe exposes the network reason code as payment_method_details.card.network_reason_code (S2); this calculator takes no such input")
opaque const L813_10 := U("no ")
opaque const L813_11 := U("-to-network reason-code mapping is stated in the fetched snapshot")
opaque const L813_12 := U(". prior_transactions: no separate prior-transaction element is stated for ")
opaque const L813_13 := U(" disputes in the fetched snapshot.")
opaque const L815_0 := U("stripe")
opaque const L815_1 := U("status_needs_response")
opaque const L815_2 := U("ce30")
opaque const L816_0 := U("adyen")
opaque const L816_1 := U("NOTIFICATION_OF_CHARGEBACK")
opaque const L816_2 := U("noc_stage")
opaque const L816_3 := U("chargeback_stage")
opaque const L816_4 := U("noc_defense_start")
opaque const L817_0 := U("bank_initiated")
opaque const L817_1 := U("state_ev_required")
opaque const L822_0 := U("ce30_shaped")
opaque const L822_1 := U("CE30_SHAPED_BUNDLE_PRODUCED")
opaque const L823_0 := U("_RESPONSE_DEADLINE_NOT_STATED")
opaque const L824_0 := U("_RESPONSE_PAST_DUE")
opaque const L825_0 := U("_INQUIRY_WINDOW_ELAPSED")
opaque const L827_0 := U("square")
opaque const L828_0 := U("Square's per-reason evidence types are suggestions (\"These suggestions are based on card network rules to help the seller make their best case when challenging a dispute.\" (Q2)), not stated requirements; no required list is asserted here.")
opaque const L829_0 := U("stripe")
opaque const L830_0 := U("Stripe's per-category evidence guidance is preserved in its snapshot only as raw captures, not as a re-typed table; no evidence requirement is guessed here.")
opaque const L831_0 := U("Adyen's per-reason defense requirements are pinned as raw captures in its snapshot (\"data too large to retype\"); no evidence requirement is guessed here.")
opaque const L872_0 := U("paypal")
opaque const L872_1 := U("stripe")
opaque const L872_2 := U("adyen")
opaque const L873_0 := U("square")
opaque const L880_0 := U("INQUIRY")
opaque const L880_1 := U("CHARGEBACK")
opaque const L880_2 := U("PRE_ARBITRATION")
opaque const L880_3 := U("ARBITRATION")
opaque const L884_0 := U("card")
opaque const L884_1 := U("paypal_balance_or_bank")
opaque const L884_2 := U("unknown")
opaque const L895_0 := U("visa")
opaque const L906_0 := U("paypal")
opaque const L907_0 := U("string")
opaque const L910_0 := U("REFUSED_UNKNOWN_PSP")
opaque const L911_0 := U("psp must be one of ")
opaque const L911_1 := U(", ")
opaque const L912_0 := U("; received ")
opaque const L914_0 := U("ART775_INPUT_REFUSED")
opaque const L917_0 := U("paypal")
opaque const L925_0 := U("REFUSED_UNKNOWN_DISPUTE_REASON")
opaque const L926_0 := U("dispute_reason must be one of ")
opaque const L926_1 := U(", ")
opaque const L927_0 := U("; received ")
opaque const L928_0 := U(". Refusing to guess evidence for an unmapped reason.")
opaque const L930_0 := U("ART775_INPUT_REFUSED")
opaque const L938_0 := U("REFUSED_UNKNOWN_LIFECYCLE_STAGE")
opaque const L939_0 := U("lifecycle_stage must be one of ")
opaque const L939_1 := U(", ")
opaque const L940_0 := U("; received ")
opaque const L942_0 := U("ART775_INPUT_REFUSED")
opaque const L950_0 := U("REFUSED_UNKNOWN_FUNDING_SOURCE")
opaque const L951_0 := U("funding_source must be one of ")
opaque const L951_1 := U(", ")
opaque const L952_0 := U("; received ")
opaque const L954_0 := U("ART775_INPUT_REFUSED")
opaque const L962_0 := U("REFUSED_BAD_DISPUTE_CREATE_TIME")
opaque const L963_0 := U("dispute_create_time must be an ISO-8601 UTC timestamp YYYY-MM-DDTHH:MM:SS(.SSS)Z; received ")
opaque const L966_0 := U("ART775_INPUT_REFUSED")
opaque const L974_0 := U("REFUSED_BAD_AS_OF")
opaque const L975_0 := U("as_of must be an ISO-8601 UTC timestamp YYYY-MM-DDTHH:MM:SS(.SSS)Z; the kernel never reads a wall clock; received ")
opaque const L978_0 := U("ART775_INPUT_REFUSED")
opaque const L988_0 := U("REFUSED_BAD_SELLER_RESPONSE_DUE_DATE")
opaque const L989_0 := U("seller_response_due_date, when supplied, must be an ISO-8601 UTC timestamp YYYY-MM-DDTHH:MM:SS(.SSS)Z; received ")
opaque const L992_0 := U("ART775_INPUT_REFUSED")
opaque const L997_0 := U("object")
opaque const L999_0 := U("string")
opaque const L1000_0 := U("string")
opaque const L1001_0 := U("string")
opaque const L1002_0 := U("string")
opaque const L1010_0 := U("string")
opaque const L1011_0 := U("string")
opaque const L1018_0 := U("passthrough")
opaque const L1019_0 := U("seller_response_due_date passthrough: \"The date and time by when the merchant must respond to the dispute, in Internet date and time format.\" (S5); consequence \"If the merchant does not respond by this date and time, the dispute is closed in the customer's favor.\" (S5)")
opaque const L1021_0 := U("INQUIRY")
opaque const L1023_0 := U("snapshot_rule_10_day")
opaque const L1024_0 := U("Snapshot rule: \"You must respond within the first 10 days following a dispute creation.\" (S8); \"As a merchant, you can submit supporting documentation within 10 days after the inquiry starts.\" (S1)")
opaque const L1026_0 := U("CHARGEBACK")
opaque const L1028_0 := U("not_stated")
opaque const L1029_0 := U("Chargeback-stage seller response window in days: NOT STATED. PayPal states deadlines exist: \"please respond to us promptly as there are strict response deadlines required for chargebacks based on the issuer.\" (S9); no number on S1-S9. Supply seller_response_due_date to pass PayPal's own timestamp through.")
opaque const L1033_0 := U("not_stated")
opaque const L1034_0 := U("Appeal period length (pre-arbitration/arbitration): NOT STATED. PayPal states only \"If the merchant does not appeal within the appeal period, the case is considered resolved.\" (S2); no number. Supply seller_response_due_date to pass PayPal's own timestamp through.")
opaque const L1038_0 := U("INQUIRY")
opaque const L1040_0 := U("snapshot_rule_20_day")
opaque const L1041_0 := U("Snapshot rule: \"The inquiry stage lasts up to 20 days unless escalated to a claim.\" (S1); \"Disputes are closed automatically after 20 days unless you or the buyer escalate it.\" (S8)")
opaque const L1047_0 := U("CHARGEBACK")
opaque const L1047_1 := U("card")
opaque const L1051_0 := U("ce30_shaped")
opaque const L1052_0 := U("Chargeback on a card-funded transaction: the network dispute case. CE3.0-shaped bundle emitted for consumption by art-297 (mcp:lint_compelling_evidence_ce30_agentic).")
opaque const L1053_0 := U("unknown")
opaque const L1055_0 := U("CE3.0-shaped bundle withheld: funding_source is unknown. Only a chargeback on a card-funded transaction is a network dispute; the funding source must be known before a network evidence bundle can be produced.")
opaque const L1057_0 := U("paypal_process_evidence")
opaque const L1058_0 := U("CHARGEBACK")
opaque const L1059_0 := U("Chargeback on a non-card funding source: PayPal buyer-protection process evidence, explicitly not CE3.0.")
opaque const L1060_0 := U("Inquiry or appeal stage: PayPal buyer-protection process evidence, explicitly not CE3.0. CE3.0 does not govern PayPal inquiries, claims or appeals.")
opaque const L1071_0 := U("PROOF_OF_FULFILLMENT")
opaque const L1076_0 := U("CE3.0-shaped bundle for consumption by art-297 (mcp:lint_compelling_evidence_ce30_agentic); Visa CE3.0 is a card-network program, not a PayPal one")
opaque const L1094_0 := U("ap2_mandate, tap_signature, agentic_token: no PayPal counterpart (PayPal produces no AP2 mandate, TAP signature or agentic token for a dispute). reason_code: PayPal-to-network reason-code mapping NOT STATED in the PayPal snapshot. prior_transactions: PayPal Disputes API states no prior-transaction linkage data.")
opaque const L1103_0 := U("paypal_process_evidence")
opaque const L1105_0 := U("PROOF_OF_FULFILLMENT")
opaque const L1109_0 := U("PROOF_OF_REFUND")
opaque const L1118_0 := U("paypal_process_evidence: PayPal buyer-protection process evidence, explicitly NOT CE3.0 (no card-network compelling-evidence program applies)")
opaque const L1127_0 := U("ce30_shaped")
opaque const L1127_1 := U("CE30_SHAPED_BUNDLE_PRODUCED")
opaque const L1128_0 := U("paypal_process_evidence")
opaque const L1128_1 := U("PAYPAL_PROCESS_EVIDENCE_PRODUCED")
opaque const L1129_0 := U("CE30_BUNDLE_WITHHELD_UNKNOWN_FUNDING")
opaque const L1130_0 := U("PAYPAL_RESPONSE_DEADLINE_NOT_STATED")
opaque const L1131_0 := U("PAYPAL_RESPONSE_PAST_DUE")
opaque const L1132_0 := U("PAYPAL_INQUIRY_WINDOW_ELAPSED")
opaque const L1133_0 := U("PAYPAL_EVIDENCE_INCOMPLETE")
opaque const L1138_0 := U("due_date_definition")
opaque const L1138_1 := U("due_date_consequence")
opaque const L1139_0 := U("INQUIRY")
opaque const L1141_0 := U("seller_response_10_day_a")
opaque const L1141_1 := U("seller_response_10_day_b")
opaque const L1142_0 := U("miss_10_day_consequence")
opaque const L1142_1 := U("inquiry_20_day")
opaque const L1142_2 := U("inquiry_auto_close")
opaque const L1144_0 := U("CHARGEBACK")
opaque const L1145_0 := U("chargeback_is_claim")
opaque const L1145_1 := U("chargeback_no_number")
opaque const L1147_0 := U("appeal_no_number")
// ---- ISO-8601 UTC timestamps, as the kernel's parseIsoUtc and toISOString handle them ----
function DaysFromCivil(y: int, m: int, d: int): int {
  var y2 := if m <= 2 then y - 1 else y;
  var era := y2 / 400;
  var yoe := y2 - era * 400;
  var doy := (153 * (m + (if m > 2 then -3 else 9)) + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}
function CivilFromDays(z: int): (int, int, int) {
  var z2 := z + 719468;
  var era := z2 / 146097;
  var doe := z2 - era * 146097;
  var yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
  var y := yoe + era * 400;
  var doy := doe - (365 * yoe + yoe / 4 - yoe / 100);
  var mp := (5 * doy + 2) / 153;
  var d := doy - (153 * mp + 2) / 5 + 1;
  var m := mp + (if mp < 10 then 3 else -9);
  (y + (if m <= 2 then 1 else 0), m, d)
}
predicate Dg(c: int) { 48 <= c <= 57 }
function DV(c: int): int { c - 48 }
function Dim(y: int, m: int): int {
  if m == 2 then (if (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 then 29 else 28)
  else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31
}
const DAY_MS: int := 86400000
// YYYY-MM-DDTHH:MM:SS(.S{1,3})?Z with a real calendar date, hour <= 23, minute and second <= 59.
function ParseIso(s: seq<int>): Opt<int> {
  if !(|s| == 20 || 22 <= |s| <= 24) || s[4] != 45 || s[7] != 45 || s[10] != 84 || s[13] != 58 || s[16] != 58 || s[|s| - 1] != 90 then None
  else if !(Dg(s[0]) && Dg(s[1]) && Dg(s[2]) && Dg(s[3]) && Dg(s[5]) && Dg(s[6]) && Dg(s[8]) && Dg(s[9]) && Dg(s[11]) && Dg(s[12]) && Dg(s[14]) && Dg(s[15]) && Dg(s[17]) && Dg(s[18])) then None
  else if |s| > 20 && (s[19] != 46 || !(forall k :: 20 <= k < |s| - 1 ==> Dg(s[k]))) then None
  else
    var y := DV(s[0]) * 1000 + DV(s[1]) * 100 + DV(s[2]) * 10 + DV(s[3]);
    var mo := DV(s[5]) * 10 + DV(s[6]); var d := DV(s[8]) * 10 + DV(s[9]);
    var h := DV(s[11]) * 10 + DV(s[12]); var mi := DV(s[14]) * 10 + DV(s[15]); var se := DV(s[17]) * 10 + DV(s[18]);
    var ms := if |s| == 20 then 0 else if |s| == 22 then DV(s[20]) * 100 else if |s| == 23 then DV(s[20]) * 100 + DV(s[21]) * 10 else DV(s[20]) * 100 + DV(s[21]) * 10 + DV(s[22]);
    if mo < 1 || mo > 12 || d < 1 || d > Dim(y, mo) || h > 23 || mi > 59 || se > 59 then None
    else Some(DaysFromCivil(y, mo, d) * DAY_MS + h * 3600000 + mi * 60000 + se * 1000 + ms)
}
function NatText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
function PadN(n: nat, w: nat): seq<int> { var t := NatText(n); if |t| >= w then t else seq(w - |t|, _ => 48) + t }
// Date.prototype.toISOString: four-digit years 0..9999, else a sign and six digits.
function IsoOf(ms: int): seq<int> {
  var z := if ms >= 0 then ms / DAY_MS else -((-ms + DAY_MS - 1) / DAY_MS);
  var r := ms - z * DAY_MS;
  var c := CivilFromDays(z);
  var yt := if 0 <= c.0 <= 9999 then PadN(c.0, 4) else (if c.0 < 0 then [45] + PadN(-c.0, 6) else [43] + PadN(c.0, 6));
  yt + [45] + PadN(if c.1 >= 0 then c.1 else 0, 2) + [45] + PadN(if c.2 >= 0 then c.2 else 0, 2) + [84]
    + PadN(r / 3600000, 2) + [58] + PadN(r % 3600000 / 60000, 2) + [58] + PadN(r % 60000 / 1000, 2) + [46] + PadN(r % 1000, 3) + [90]
}
// Math.floor((due - asOf) / DAY_MS) on exact integers.
function FloorDays(x: int): int { if x >= 0 then x / DAY_MS else -((-x + DAY_MS - 1) / DAY_MS) }
// ---- JSON values, JSON.stringify and String() ----
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function HexD(n: int): int { if n < 10 then 48 + n else 87 + n }
function Hex4(c: int): seq<int> { [HexD(c / 4096 % 16), HexD(c / 256 % 16), HexD(c / 16 % 16), HexD(c % 16)] }
function Esc(s: seq<int>, i: nat): seq<int> decreases |s| - i
{
  if i >= |s| then []
  else
    var c := s[i];
    if c == 0x22 then U("\\\"") + Esc(s, i + 1)
    else if c == 0x5C then U("\\\\") + Esc(s, i + 1)
    else if c == 0x08 then U("\\b") + Esc(s, i + 1)
    else if c == 0x0C then U("\\f") + Esc(s, i + 1)
    else if c == 0x0A then U("\\n") + Esc(s, i + 1)
    else if c == 0x0D then U("\\r") + Esc(s, i + 1)
    else if c == 0x09 then U("\\t") + Esc(s, i + 1)
    else if c < 0x20 then U("\\u") + Hex4(c) + Esc(s, i + 1)
    else if 0xD800 <= c <= 0xDBFF && i + 1 < |s| && 0xDC00 <= s[i + 1] <= 0xDFFF then [c, s[i + 1]] + Esc(s, i + 2)
    else if 0xD800 <= c <= 0xDFFF then U("\\u") + Hex4(c) + Esc(s, i + 1)
    else [c] + Esc(s, i + 1)
}
function Quote(s: seq<int>): seq<int> { U("\"") + Esc(s, 0) + U("\"") }
function JoinW(xs: seq<seq<int>>, sep: seq<int>): seq<int> decreases |xs| { if |xs| == 0 then [] else if |xs| == 1 then xs[0] else xs[0] + sep + JoinW(xs[1..], sep) }
function Stringify(v: J): seq<int> decreases v {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(r) => NumText(r)
  case JStr(s) => Quote(s)
  case JArr(a) => U("[") + JoinW(seq(|a|, i requires 0 <= i < |a| => Stringify(a[i])), U(",")) + U("]")
  case JObj(o) => U("{") + JoinW(seq(|o|, i requires 0 <= i < |o| => (assert o[i] in o; Quote(o[i].0) + U(":") + Stringify(o[i].1))), U(",")) + U("}")
}
// String(v): arrays join their elements' String() with ",", null elements as "".
function StrOf(v: J): seq<int> decreases v {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(r) => NumText(r)
  case JStr(s) => s
  case JArr(a) => JoinW(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else StrOf(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
function Pw(b: real, n: nat): real decreases n
{
  if n == 0 then 1.0 else if n % 2 == 0 then (var h := Pw(b, n / 2); h * h) else b * Pw(b, n - 1)
}
function Inv(x: real): real
{
  if x == 0.0 then 0.0 else 1.0 / x
}
function PB(b: real, e: int): real
{
  if e >= 0 then Pw(b, e) else Inv(Pw(b, -e))
}
function BS(x: real, b: real, lo: int, hi: int): int decreases hi - lo
{
  if hi - lo <= 1 then lo else (var m := (lo + hi) / 2; if PB(b, m) <= x then BS(x, b, m, hi) else BS(x, b, lo, m))
}
function DecStr(n: nat): seq<int> ensures |DecStr(n)| >= 1 decreases n
{
  if n < 10 then [48 + n] else DecStr(n / 10) + [48 + n % 10]
}
function Zeros(n: int): seq<int>
{
  seq(if n > 0 then n else 0, _ => 48)
}
predicate InI(v: real, lo: real, hi: real, even: bool)
{
  (lo < v && v < hi) || (even && (v == lo || v == hi))
}
function Shortest(x: real, lo: real, hi: real, even: bool, t: int, k: nat): (int, int) decreases 18 - k
{
  if k >= 18 then (0, 0)
  else
    var step := PB(10.0, t + 1 - k);
    var sl := (x * Inv(step)).Floor;
    var vlo := sl as real * step;
    var vhi := (sl + 1) as real * step;
    var inLo := InI(vlo, lo, hi, even);
    var inHi := InI(vhi, lo, hi, even);
    if !inLo && !inHi then Shortest(x, lo, hi, even, t, k + 1)
    else if inHi && (!inLo || vhi - x < x - vlo || (vhi - x == x - vlo && (sl + 1) % 2 == 0)) then
      (if (sl + 1) as real == Pw(10.0, k) then (1, t + 2) else (sl + 1, t + 1))
    else (sl, t + 1)
}
function Format(ds: seq<int>, n: int): seq<int> requires |ds| >= 1 ensures |Format(ds, n)| >= 1
{
  var k := |ds|;
  if k <= n <= 21 then ds + Zeros(n - k)
  else if 0 < n <= 21 then ds[..n] + [46] + ds[n..]
  else if -6 < n <= 0 then [48, 46] + Zeros(-n) + ds
  else
    var e := n - 1;
    var es := (if e >= 0 then [43] else [45]) + DecStr(if e >= 0 then e else -e);
    if k <= 1 then ds + [101] + es else ds[..1] + [46] + ds[1..] + [101] + es
}
function NumPos(x: real): seq<int> requires x > 0.0
{
  var e2 := BS(x, 2.0, -1100, 1100);
  var q := if e2 - 52 > -1074 then e2 - 52 else -1074;
  var ulp := PB(2.0, q);
  var lowgap := if x == PB(2.0, e2) && e2 > -1022 then ulp / 2.0 else ulp;
  var even := (x * Inv(ulp)).Floor % 2 == 0;
  var t := BS(x, 10.0, -400, 400);
  var sn := Shortest(x, x - lowgap / 2.0, x + ulp / 2.0, even, t, 1);
  Format(DecStr(if sn.0 >= 0 then sn.0 else 0), sn.1)
}
function NumText(r: real): seq<int> ensures |NumText(r)| >= 1
{
  if r == 0.0 then [48] else if r < 0.0 then [45] + NumPos(-r) else NumPos(r)
}
