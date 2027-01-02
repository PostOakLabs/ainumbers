// Dafny model of compute() for art-275-genius-reserve-disclosure-checker.
// Inputs are JSON values; an absent value is None. Text is a sequence of UTF-16 code units.
// Numbers are exact reals with infinities and NaN (Num); each operation gives the exact result,
// where the kernel gives that result rounded to a double.

datatype Def = Def(key: seq<int>, lab: seq<int>, elig: seq<int>, maxDays: int)
datatype Asset = Asset(atype: Opt, usd: Num, pct: Num, cust: J, elig: seq<int>, fail: bool, issues: seq<seq<int>>)
datatype Dim = Dim(dim: seq<int>, detail: seq<int>, ref: seq<int>)
datatype Drift = Drift(key: seq<int>, prior: Num, cur: Num, drift: Num)
datatype Mom = NoMom | AMom(month: J, td: Num, tdp: Num, rd: Num, rdp: Num, drifts: seq<Drift>, swing: bool)
datatype MBool = MNull | MB(b: bool)
datatype MNum = NNull | NV(n: Num)
datatype Onchain = Onchain(provided: bool, supply: J, tokens: Num, mtch: MBool, delta: MNum, note: seq<int>)
datatype Out = Rejected
  | Out(det: seq<int>, month: J, cov: Num, reserves: Num, liab: Num, shortfall: Num, prohibited: Num, conditional: Num,
        locs: seq<J>, custody: bool, ceo: bool, cfo: bool, dual: bool, gate: seq<int>, examiner: bool, exName: J,
        assets: seq<Asset>, dims: seq<Dim>, mom: Mom, onchain: Onchain, deadline: seq<int>, framework: seq<int>, pdfNote: seq<int>)

const PERMITTED: seq<int> := U("permitted")
const CONDITIONAL: seq<int> := U("conditional")
const PROHIBITED: seq<int> := U("prohibited")
// maxDays 0 means no maturity limit.
const TABLE: seq<Def> := [
  Def(U("us_coins_currency"), U("US coins and currency"), PERMITTED, 0),
  Def(U("demand_deposit"), U("Demand deposit \U{2014} insured depository inst."), PERMITTED, 0),
  Def(U("tbill"), U("US Treasury Bill"), PERMITTED, 93),
  Def(U("tnote_tbond"), U("US Treasury Note / Bond"), PERMITTED, 93),
  Def(U("agency_mbs"), U("US agency / GSE securities"), CONDITIONAL, 0),
  Def(U("repo_treasury"), U("Repo secured by US Treasuries"), PERMITTED, 1),
  Def(U("mmmf"), U("Money market mutual fund (Treasury-only)"), PERMITTED, 0),
  Def(U("fed_reserve_balance"), U("Federal Reserve balance / master account"), PERMITTED, 0),
  Def(U("other_fiat"), U("Foreign fiat currency / foreign T-bills"), PROHIBITED, 0),
  Def(U("crypto_asset"), U("Crypto asset (BTC/ETH/other)"), PROHIBITED, 0),
  Def(U("corporate_bond"), U("Corporate bond / commercial paper"), PROHIBITED, 0),
  Def(U("other"), U("Other / unclassified"), CONDITIONAL, 0)]
const REF_A: seq<int> := U("GENIUS Act, Pub. L. 119-27 (S.1582) \U{00A7}4(a)")
const REF_4: seq<int> := U("GENIUS Act, Pub. L. 119-27 (S.1582) \U{00A7}4")
const REF_DUAL: seq<int> := U("GENIUS Act, Pub. L. 119-27 (S.1582) \U{00A7}4; FDIC NPR 2026-04-10; OCG SPEC.md \U{00A7}27.3 dual_control(2)")
const REF_CHAIN: seq<int> := U("GENIUS Act, Pub. L. 119-27 (S.1582) \U{00A7}4 \U{2014} issuer self-attested figures")
const ONCHAIN_NOTE: seq<int> := U("User-pasted on-chain supply figure compared numerically against the reported outstanding-tokens field. NOT a live network fetch and NOT a cryptographic verification of the source disclosure PDF (zero-fetch, zero-PII tool).")
const FRAMEWORK: seq<int> := U("GENIUS Act, Pub. L. 119-27 (S.1582) \U{00A7}4 \U{2014} Monthly Reserve Composition Report")
const PDF_NOTE: seq<int> := U("This linter operates on extracted disclosure fields (JSON), not the source PDF filing. It does NOT cryptographically verify the underlying published PDF \U{2014} PDF-only publishing is the industry gap (see XBRL US comment letters). Successor to the pre-issuance art-06 attestation pre-check; not a substitute for it. The OCC issued its final implementing rule on 2026-10-21 (Bulletin 2026-50, 12 CFR Part 15, effective 2027-01-18), so the 120-day leg falls after the statutory 18-month date and applicable_deadline 2027-01-18 (the 18-month leg of the GENIUS Act, Pub. L. 119-27 (S.1582) \U{00A7}20 effective date) stands; final rules of the other primary Federal payment stablecoin regulators were not checked.")
const DUAL_INTRO: seq<int> := U("Monthly report requires a dual_control(2) CEO/CFO certification. ")
// The double nearest 0.01, which the kernel's literal 0.01 is.
const CENT_DOUBLE: real := 5764607523034235.0 / 576460752303423488.0

// ---- The model ----

// ASSET_MAP[String(type)] ?? ASSET_MAP['other'] (type names of built-in object members are refused by the driver).
function DefOf(t: Opt): Def { FindDef(StrO(t), 0) }
function FindDef(k: seq<int>, i: nat): Def decreases |TABLE| - i {
  if i >= |TABLE| then TABLE[11] else if TABLE[i].key == k then TABLE[i] else FindDef(k, i + 1)
}
function UsdOf(a: J): Num { JsNumber(OrElse(Prop(a, U("usd")), JNum(0.0))) }
function CentsSum(xs: seq<J>): Num decreases |xs| {
  if |xs| == 0 then Fin(0.0) else Add(CentsSum(xs[..|xs| - 1]), MRound(Mul(UsdOf(xs[|xs| - 1]), Fin(100.0))))
}
function Issues(a: J, d: Def): seq<seq<int>> {
  var e := if d.elig == PROHIBITED then [d.lab + U(" is not a permitted reserve asset under GENIUS Act, Pub. L. 119-27 (S.1582) \U{00A7}4(a)")]
    else if d.elig == CONDITIONAL then [d.lab + U(": statutory eligibility not established; excluded from counted reserves")] else [];
  var mt := Prop(a, U("maturity"));
  var m := if d.maxDays > 0 then
      (if mt.None? || mt.v.JNull? || mt.v == JStr([]) then [U("Maturity not specified \U{2014} ") + d.lab + U(" requires maturity \U{2264} ") + Digits(d.maxDays) + U(" days")]
       else var mat := JsNumber(mt.v);
         if !mat.Fin? || mat.r < 0.0 then [U("Invalid maturity for ") + d.lab + U(": expected a finite, nonnegative number of days")]
         else if mat.r > d.maxDays as real then [U("Maturity ") + NumToStr(mat) + U(" days exceeds ") + Digits(d.maxDays) + U("-day limit for ") + d.lab]
         else if Prop(a, U("type")) == Some(JStr(U("repo_treasury"))) && mat.r != 1.0 then [U("Maturity ") + NumToStr(mat) + U(" days is not overnight for ") + d.lab]
         else [])
    else [];
  e + m
}
function AssetOf(a: J, total: Num): Asset {
  var d := DefOf(Prop(a, U("type")));
  var iss := Issues(a, d);
  var usd := UsdOf(a);
  var pct := if Lt(Fin(0.0), total) then Mul(DivPos(usd, total), Fin(100.0)) else Fin(0.0);
  Asset(Prop(a, U("type")), usd, ToFixedVal(pct, 2), OrElse(Prop(a, U("custodian")), JNull), d.elig, |iss| > 0, iss)
}
function Assets(xs: seq<J>, total: Num): seq<Asset> { seq(|xs|, i requires 0 <= i < |xs| => AssetOf(xs[i], total)) }
function CountedCents(rs: seq<Asset>): Num decreases |rs| {
  if |rs| == 0 then Fin(0.0) else Add(CountedCents(rs[..|rs| - 1]), if rs[|rs| - 1].fail then Fin(0.0) else MRound(Mul(rs[|rs| - 1].usd, Fin(100.0))))
}
// Sum of usd over results of one eligibility (failing ones only when onlyFail).
function UsdSum(rs: seq<Asset>, elig: seq<int>, onlyFail: bool): Num decreases |rs| {
  if |rs| == 0 then Fin(0.0)
  else var r := rs[|rs| - 1]; var s := UsdSum(rs[..|rs| - 1], elig, onlyFail);
    if r.elig == elig && (r.fail || !onlyFail) then Add(s, r.usd) else s
}
// Truthy custodians, each once (lists and objects are never the same value).
function Locations(xs: seq<J>, acc: seq<J>): seq<J> decreases |xs| {
  if |xs| == 0 then acc
  else var c := OrElse(Prop(xs[0], U("custodian")), JNull);
    Locations(xs[1..], if Truthy(c) && (c.JArr? || c.JObj? || c !in acc) then acc + [c] else acc)
}
function FindOfficer(os: seq<J>, role: seq<int>): Opt decreases |os| {
  if |os| == 0 then None
  else if Prop(os[0], U("role")) == Some(JStr(role)) && TruthyO(Prop(os[0], U("identity_id"))) then Some(os[0]) else FindOfficer(os[1..], role)
}

// ---- Object keys in JavaScript order: array-index keys ascending, then the rest in insertion order ----
function IndexKeyVal(k: seq<int>): int {
  if |k| > 0 && |k| <= 10 && AllDigits(k) && (k == U("0") || k[0] != '0' as int) && DigitsVal(k) < 4294967295 then DigitsVal(k) else -1
}
function InsertIdx(k: seq<int>, xs: seq<seq<int>>): seq<seq<int>> decreases |xs| {
  if |xs| == 0 then [k] else if IndexKeyVal(k) < IndexKeyVal(xs[0]) then [k] + xs else [xs[0]] + InsertIdx(k, xs[1..])
}
function SortIdx(xs: seq<seq<int>>): seq<seq<int>> decreases |xs| { if |xs| == 0 then [] else InsertIdx(xs[|xs| - 1], SortIdx(xs[..|xs| - 1])) }
function OnlyIdx(xs: seq<seq<int>>, idx: bool): seq<seq<int>> decreases |xs| {
  if |xs| == 0 then [] else (if (IndexKeyVal(xs[0]) >= 0) == idx then [xs[0]] else []) + OnlyIdx(xs[1..], idx)
}
function AddNew(xs: seq<seq<int>>, acc: seq<seq<int>>): seq<seq<int>> decreases |xs| {
  if |xs| == 0 then acc else AddNew(xs[1..], if xs[0] in acc then acc else acc + [xs[0]])
}
function ObjKeys(insertion: seq<seq<int>>): seq<seq<int>> { SortIdx(OnlyIdx(insertion, true)) + OnlyIdx(insertion, false) }
function PriorKeys(xs: seq<J>): seq<seq<int>> { AddNew(seq(|xs|, i requires 0 <= i < |xs| => StrO(Prop(xs[i], U("type")))), []) }
function CurKeys(rs: seq<Asset>): seq<seq<int>> { AddNew(seq(|rs|, i requires 0 <= i < |rs| => StrO(rs[i].atype)), []) }
function PriorByType(xs: seq<J>, k: seq<int>): Num decreases |xs| {
  if |xs| == 0 then Fin(0.0) else var s := PriorByType(xs[..|xs| - 1], k);
    if StrO(Prop(xs[|xs| - 1], U("type"))) == k then Add(s, UsdOf(xs[|xs| - 1])) else s
}
function CurByType(rs: seq<Asset>, k: seq<int>): Num decreases |rs| {
  if |rs| == 0 then Fin(0.0) else var s := CurByType(rs[..|rs| - 1], k);
    if StrO(rs[|rs| - 1].atype) == k then Add(s, rs[|rs| - 1].usd) else s
}
function PriorReserve(xs: seq<J>): Num decreases |xs| { if |xs| == 0 then Fin(0.0) else Add(PriorReserve(xs[..|xs| - 1]), UsdOf(xs[|xs| - 1])) }
function DriftOf(k: seq<int>, pa: seq<J>, pr: Num, rs: seq<Asset>, tr: Num): Drift {
  var p := if Lt(Fin(0.0), pr) then Mul(DivPos(PriorByType(pa, k), pr), Fin(100.0)) else Fin(0.0);
  var c := if Lt(Fin(0.0), tr) then Mul(DivPos(CurByType(rs, k), tr), Fin(100.0)) else Fin(0.0);
  Drift(k, ToFixedVal(p, 2), ToFixedVal(c, 2), ToFixedVal(Sub(c, p), 2))
}
function MomOf(pm: J, pa: seq<J>, tokens: Num, rs: seq<Asset>, tr: Num): Mom {
  var pt := JsNumber(OrElse(Prop(pm, U("outstanding_tokens_reported")), JNum(0.0)));
  var pr := PriorReserve(pa);
  var keys := AddNew(ObjKeys(CurKeys(rs)), ObjKeys(PriorKeys(pa)));
  var td := Sub(tokens, pt);
  var tdp := if Lt(Fin(0.0), pt) then Mul(DivPos(td, pt), Fin(100.0)) else Fin(0.0);
  var rd := Sub(tr, pr);
  var rdp := if Lt(Fin(0.0), pr) then Mul(DivPos(rd, pr), Fin(100.0)) else Fin(0.0);
  AMom(OrElse(Prop(pm, U("report_month")), JStr([])), td, ToFixedVal(tdp, 2), ToFixedVal(rd, 2), ToFixedVal(rdp, 2),
    seq(|keys|, i requires 0 <= i < |keys| => DriftOf(keys[i], pa, pr, rs, tr)), Lt(Fin(20.0), Abs(tdp)) || Lt(Fin(20.0), Abs(rdp)))
}
function IssueDims(rs: seq<Asset>): seq<Dim> decreases |rs| {
  if |rs| == 0 then [] else var r := rs[0];
    (if r.fail then seq(|r.issues|, i requires 0 <= i < |r.issues| => Dim(U("Asset issue \U{2014} ") + DefOf(r.atype).lab, r.issues[i], REF_A)) else []) + IssueDims(rs[1..])
}
predicate HasNullish(xs: seq<J>) { exists i :: 0 <= i < |xs| && xs[i].JNull? }

// The pieces of compute(), one function each, for an input object p.
function XS(p: J): seq<J> { var v := OrElse(Prop(p, U("assets")), JArr([])); if v.JArr? then v.a else [] }
function Officers(p: J): seq<J> { var v := OrElse(Prop(p, U("certifying_officers")), JArr([])); if v.JArr? then v.a else [] }
function PM(p: J): J { OrElse(Prop(p, U("prior_month")), JNull) }
function PriorXS(p: J): seq<J> { var v := OrElse(Prop(PM(p), U("assets")), JArr([])); if v.JArr? then v.a else [] }
function Tokens(p: J): Num { JsNumber(OrElse(Prop(p, U("outstanding_tokens_reported")), JNum(0.0))) }
function Price(p: J): Num { JsNumber(OrElse(Prop(p, U("token_price")), JNum(1.0))) }
opaque function Total(p: J): Num { DivPos(CentsSum(XS(p)), Fin(100.0)) }
opaque function RS(p: J): seq<Asset> { Assets(XS(p), Total(p)) }
opaque function Ceo(p: J): Opt { FindOfficer(Officers(p), U("CEO")) }
opaque function Cfo(p: J): Opt { FindOfficer(Officers(p), U("CFO")) }
predicate SameIds(p: J) { Ceo(p).Some? && Cfo(p).Some? && StrictEq(Prop(Ceo(p).v, U("identity_id")), Prop(Cfo(p).v, U("identity_id"))) }
predicate Dual(p: J) { Ceo(p).Some? && Cfo(p).Some? && !SameIds(p) }
predicate Examiner(p: J) { Prop(p, U("registered_examiner_named")) == Some(JBool(true)) }
function OnchainJ(p: J): J { OrElse(Prop(p, U("onchain_supply_check")), JNull) }
opaque function LiabCents(p: J): Num { MRound(Mul(Mul(Tokens(p), Price(p)), Fin(100.0))) }
function Liab(p: J): Num { DivPos(LiabCents(p), Fin(100.0)) }
opaque function Counted(p: J): Num { CountedCents(RS(p)) }
opaque function Cov(p: J): Num { if Lt(Fin(0.0), LiabCents(p)) then DivPos(Counted(p), LiabCents(p)) else Fin(0.0) }
function CountedUsd(p: J): Num { DivPos(Counted(p), Fin(100.0)) }
predicate HardAsset(p: J) { exists i :: 0 <= i < |RS(p)| && RS(p)[i].fail && RS(p)[i].elig != CONDITIONAL }
predicate Custody(p: J) { |XS(p)| > 0 && forall i :: 0 <= i < |XS(p)| ==> Truthy(OrElse(Prop(XS(p)[i], U("custodian")), JNull)) }
opaque function MomV(p: J): Mom { if Truthy(PM(p)) then MomOf(PM(p), PriorXS(p), Tokens(p), RS(p), Total(p)) else NoMom }
predicate Provided(p: J) { !OnchainJ(p).JNull? }
function Diff(p: J): Num { Sub(JsNumber(OnchainJ(p)), Tokens(p)) }
predicate Mismatch(p: J) { Provided(p) && !Lt(Abs(Diff(p)), Fin(CENT_DOUBLE)) }
opaque function DimCov(p: J): seq<Dim> {
  if Lt(Cov(p), Fin(1.0)) then [Dim(U("Coverage ratio < 100%"), U("Reserves (") + ToFixed(CountedUsd(p), 2) + U(") cover only ") + ToFixed(Mul(Cov(p), Fin(100.0)), 2) + U("% of outstanding tokens. Shortfall: ") + ToFixed(Sub(Liab(p), CountedUsd(p)), 2) + U("."), REF_A)] else []
}
function DualParts(p: J): seq<seq<int>> {
  (if Ceo(p).None? then [U("CEO certification missing.")] else []) + (if Cfo(p).None? then [U("CFO certification missing.")] else [])
    + (if SameIds(p) then [U("CEO and CFO certifications must come from two distinct identities.")] else [])
}
opaque function DimDual(p: J): seq<Dim> {
  var parts := DualParts(p);
  if !Dual(p) then [Dim(U("CEO/CFO certification"), DUAL_INTRO + (if |parts| == 2 then parts[0] + U(" ") + parts[1] else if |parts| == 1 then parts[0] else []), REF_DUAL)] else []
}
opaque function DimExam(p: J): seq<Dim> { if !Examiner(p) then [Dim(U("Registered accounting-firm examiner"), U("No registered public accounting firm named as examiner for this report."), REF_4)] else [] }
opaque function DimCust(p: J): seq<Dim> { if !Custody(p) && |XS(p)| > 0 then [Dim(U("Custody location disclosure"), U("One or more reserve assets are missing a disclosed custodian/location."), REF_4)] else [] }
opaque function DimChain(p: J): seq<Dim> {
  if Mismatch(p) then [Dim(U("On-chain supply cross-check"), U("Pasted on-chain supply (") + StrJ(OnchainJ(p)) + U(") does not match reported outstanding tokens (") + NumToStr(Tokens(p)) + U(")."), REF_CHAIN)] else []
}
opaque predicate Hard(p: J) { Lt(Cov(p), Fin(1.0)) || HardAsset(p) || !Dual(p) || Mismatch(p) }
opaque predicate Soft(p: J) { Lt(Fin(0.0), UsdSum(RS(p), CONDITIONAL, true)) || !Examiner(p) || !Custody(p) || (MomV(p).AMom? && MomV(p).swing) }
opaque predicate Bad(p: J) {
  var a := OrElse(Prop(p, U("assets")), JArr([])); var c := OrElse(Prop(p, U("certifying_officers")), JArr([]));
  var pa := if Truthy(PM(p)) then OrElse(Prop(PM(p), U("assets")), JArr([])) else JArr([]);
  !a.JArr? || !c.JArr? || !pa.JArr? || HasNullish(a.a) || HasNullish(pa.a)
}

opaque function Compute(pp: Opt): Out {
  if pp.None? || pp.v.JNull? || Bad(pp.v) then Rejected
  else
    var p := pp.v;
    Out(if Hard(p) then U("FAIL") else if Soft(p) then U("WARN") else U("PASS"),
      OrElse(Prop(p, U("report_month")), JStr([])),
      ToFixedVal(Mul(Cov(p), Fin(100.0)), 4), CountedUsd(p), Liab(p), ToFixedVal(Max0(Sub(Liab(p), CountedUsd(p))), 2),
      UsdSum(RS(p), PROHIBITED, false), UsdSum(RS(p), CONDITIONAL, true),
      Locations(XS(p), []), Custody(p), Ceo(p).Some?, Cfo(p).Some?, Dual(p), U("dual_control(2)"), Examiner(p), OrElse(Prop(p, U("examiner_name")), JNull),
      RS(p), DimCov(p) + IssueDims(RS(p)) + DimDual(p) + DimExam(p) + DimCust(p) + DimChain(p), MomV(p),
      Onchain(Provided(p), OnchainJ(p), Tokens(p), if Provided(p) then MB(!Mismatch(p)) else MNull, if Provided(p) then NV(ToFixedVal(Diff(p), 2)) else NNull, ONCHAIN_NOTE),
      U("2027-01-18"), FRAMEWORK, PDF_NOTE)
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Rejected? <==> (pp.None? || pp.v.JNull? || SpecRejects(pp.v))
  ensures o.Out? ==> |o.assets| == |SList(PV(pp), U("assets"))|
  ensures o.Out? ==> forall i :: 0 <= i < |o.assets| ==> o.assets[i].atype == Prop(SAt(PV(pp), i), U("type")) && o.assets[i].usd == SUsd(SAt(PV(pp), i)) && o.assets[i].cust == OrElse(Prop(SAt(PV(pp), i), U("custodian")), JNull)
  ensures o.Out? ==> forall i :: 0 <= i < |o.assets| ==> o.assets[i].elig == SElig(StrO(o.assets[i].atype))
  ensures o.Out? ==> forall i :: 0 <= i < |o.assets| ==> (o.assets[i].fail <==> |o.assets[i].issues| > 0)
  ensures o.Out? ==> forall i :: 0 <= i < |o.assets| && o.assets[i].elig != U("permitted") ==> o.assets[i].fail
  ensures o.Out? ==> forall i :: 0 <= i < |o.assets| && SLimit(StrO(o.assets[i].atype)) == 0 && o.assets[i].elig == U("permitted") ==> !o.assets[i].fail
  ensures o.Out? ==> forall i :: 0 <= i < |o.assets| && SLimit(StrO(o.assets[i].atype)) > 0 && SNoMaturity(SAt(PV(pp), i)) ==> o.assets[i].fail
  ensures o.Out? ==> forall i :: 0 <= i < |o.assets| && SLimit(StrO(o.assets[i].atype)) > 0 && !SNoMaturity(SAt(PV(pp), i)) ==> (o.assets[i].fail <==> !SMat(SAt(PV(pp), i)).Fin? || SMat(SAt(PV(pp), i)).r < 0.0 || SMat(SAt(PV(pp), i)).r > SLimit(StrO(o.assets[i].atype)) as real || (o.assets[i].atype == Some(JStr(U("repo_treasury"))) && SMat(SAt(PV(pp), i)) != Fin(1.0)))
  ensures o.Out? ==> o.liab == DivPos(MRound(Mul(Mul(SNum(PV(pp), U("outstanding_tokens_reported"), 0.0), SNum(PV(pp), U("token_price"), 1.0)), Fin(100.0))), Fin(100.0))
  ensures o.Out? ==> o.reserves == DivPos(SCounted(o.assets), Fin(100.0))
  ensures o.Out? ==> o.prohibited == SSum(o.assets, U("prohibited")) && o.conditional == SSum(o.assets, U("conditional"))
  ensures o.Out? ==> o.cov == ToFixedVal(Mul(if Lt(Fin(0.0), o.liab) then DivPos(o.reserves, o.liab) else Fin(0.0), Fin(100.0)), 4)
  ensures o.Out? ==> o.shortfall == ToFixedVal(Max0(Sub(o.liab, o.reserves)), 2)
  ensures o.Out? ==> forall i :: 0 <= i < |o.assets| ==> o.assets[i].pct == ToFixedVal(if Lt(Fin(0.0), SReserveTotal(SList(PV(pp), U("assets")))) then Mul(DivPos(o.assets[i].usd, SReserveTotal(SList(PV(pp), U("assets")))), Fin(100.0)) else Fin(0.0), 2)
  ensures o.Out? ==> (o.ceo <==> exists j :: 0 <= j < |SList(PV(pp), U("certifying_officers"))| && SOfficer(SList(PV(pp), U("certifying_officers"))[j], U("CEO"))) && (o.cfo <==> exists j :: 0 <= j < |SList(PV(pp), U("certifying_officers"))| && SOfficer(SList(PV(pp), U("certifying_officers"))[j], U("CFO")))
  ensures o.Out? ==> (o.dual <==> o.ceo && o.cfo && !StrictEq(Prop(SFirst(SList(PV(pp), U("certifying_officers")), U("CEO")), U("identity_id")), Prop(SFirst(SList(PV(pp), U("certifying_officers")), U("CFO")), U("identity_id"))))
  ensures o.Out? ==> (o.examiner <==> Prop(PV(pp), U("registered_examiner_named")) == Some(JBool(true)))
  ensures o.Out? ==> (o.custody <==> |o.assets| > 0 && forall i :: 0 <= i < |o.assets| ==> Truthy(o.assets[i].cust))
  ensures o.Out? ==> (forall i :: 0 <= i < |o.assets| && Truthy(o.assets[i].cust) ==> o.assets[i].cust in o.locs) && (forall c :: c in o.locs ==> Truthy(c) && exists i :: 0 <= i < |o.assets| && o.assets[i].cust == c)
  ensures o.Out? ==> forall a, b :: 0 <= a < b < |o.locs| && o.locs[a] == o.locs[b] ==> o.locs[a].JArr? || o.locs[a].JObj?
  ensures o.Out? ==> o.onchain.provided == !OrElse(Prop(PV(pp), U("onchain_supply_check")), JNull).JNull? && o.onchain.supply == OrElse(Prop(PV(pp), U("onchain_supply_check")), JNull) && o.onchain.tokens == SNum(PV(pp), U("outstanding_tokens_reported"), 0.0)
  ensures o.Out? ==> o.onchain.mtch == (if o.onchain.provided then MB(Lt(Abs(Sub(JsNumber(o.onchain.supply), o.onchain.tokens)), Fin(CENT_DOUBLE))) else MNull)
  ensures o.Out? ==> o.onchain.delta == (if o.onchain.provided then NV(ToFixedVal(Sub(JsNumber(o.onchain.supply), o.onchain.tokens), 2)) else NNull)
  ensures o.Out? ==> (o.mom.NoMom? <==> !Truthy(OrElse(Prop(PV(pp), U("prior_month")), JNull)))
  ensures o.Out? && o.mom.AMom? ==> o.mom.td == Sub(o.onchain.tokens, SNum(OrElse(Prop(PV(pp), U("prior_month")), JNull), U("outstanding_tokens_reported"), 0.0))
  ensures o.Out? ==> (o.det == U("FAIL") <==> SCovFail(o.liab, o.reserves) || (exists i :: 0 <= i < |o.assets| && o.assets[i].fail && o.assets[i].elig != U("conditional")) || !o.dual || o.onchain.mtch == MB(false))
  ensures o.Out? ==> (o.det == U("PASS") <==> o.det != U("FAIL") && !Lt(Fin(0.0), o.conditional) && o.examiner && o.custody && !(o.mom.AMom? && o.mom.swing))
  ensures o.Out? ==> o.det == U("FAIL") || o.det == U("WARN") || o.det == U("PASS")
  ensures o.Out? ==> |o.dims| == (if SCovFail(o.liab, o.reserves) then 1 else 0) + SIssueCount(o.assets) + (if o.dual then 0 else 1) + (if o.examiner then 0 else 1) + (if !o.custody && |o.assets| > 0 then 1 else 0) + (if o.onchain.mtch == MB(false) then 1 else 0)
  ensures o.Out? && SCovFail(o.liab, o.reserves) ==> |o.dims| > 0 && o.dims[0] == Dim(U("Coverage ratio < 100%"), U("Reserves (") + ToFixed(o.reserves, 2) + U(") cover only ") + ToFixed(Mul(if Lt(Fin(0.0), o.liab) then DivPos(o.reserves, o.liab) else Fin(0.0), Fin(100.0)), 2) + U("% of outstanding tokens. Shortfall: ") + ToFixed(Sub(o.liab, o.reserves), 2) + U("."), REF_A)
  ensures o.Out? && o.onchain.mtch == MB(false) ==> |o.dims| > 0 && o.dims[|o.dims| - 1] == Dim(U("On-chain supply cross-check"), U("Pasted on-chain supply (") + StrJ(o.onchain.supply) + U(") does not match reported outstanding tokens (") + NumToStr(o.onchain.tokens) + U(")."), REF_CHAIN)
  ensures o.Out? ==> o.month == OrElse(Prop(PV(pp), U("report_month")), JStr([])) && o.exName == OrElse(Prop(PV(pp), U("examiner_name")), JNull)
{
  o := Compute(pp);
  ProveShape(pp);
  ProveAssetEcho(pp);
  ProveAssetRules(pp);
  ProveAssetRules2(pp);
  ProveFail(pp);
  ProveTotals(pp);
  ProveOfficers(pp);
  ProveLocs(pp);
  ProveOnchain(pp);
  ProveMom(pp);
  ProveDet(pp);
  ProveDims(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.Rejected? <==> (pp.None? || pp.v.JNull? || SpecRejects(pp.v));
  assert o.Out? ==> |o.assets| == |SList(PV(pp), U("assets"))|;
  assert o.Out? ==> forall i :: 0 <= i < |o.assets| ==> o.assets[i].atype == Prop(SAt(PV(pp), i), U("type")) && o.assets[i].usd == SUsd(SAt(PV(pp), i)) && o.assets[i].cust == OrElse(Prop(SAt(PV(pp), i), U("custodian")), JNull);
  assert {:split_here} true;
  assert o.Out? ==> forall i :: 0 <= i < |o.assets| ==> o.assets[i].elig == SElig(StrO(o.assets[i].atype));
  assert o.Out? ==> forall i :: 0 <= i < |o.assets| ==> (o.assets[i].fail <==> |o.assets[i].issues| > 0);
  assert o.Out? ==> forall i :: 0 <= i < |o.assets| && o.assets[i].elig != U("permitted") ==> o.assets[i].fail;
  assert {:split_here} true;
  assert o.Out? ==> forall i :: 0 <= i < |o.assets| && SLimit(StrO(o.assets[i].atype)) == 0 && o.assets[i].elig == U("permitted") ==> !o.assets[i].fail;
  assert o.Out? ==> forall i :: 0 <= i < |o.assets| && SLimit(StrO(o.assets[i].atype)) > 0 && SNoMaturity(SAt(PV(pp), i)) ==> o.assets[i].fail;
  assert o.Out? ==> forall i :: 0 <= i < |o.assets| && SLimit(StrO(o.assets[i].atype)) > 0 && !SNoMaturity(SAt(PV(pp), i)) ==> (o.assets[i].fail <==> !SMat(SAt(PV(pp), i)).Fin? || SMat(SAt(PV(pp), i)).r < 0.0 || SMat(SAt(PV(pp), i)).r > SLimit(StrO(o.assets[i].atype)) as real || (o.assets[i].atype == Some(JStr(U("repo_treasury"))) && SMat(SAt(PV(pp), i)) != Fin(1.0)));
  assert {:split_here} true;
  assert o.Out? ==> o.liab == DivPos(MRound(Mul(Mul(SNum(PV(pp), U("outstanding_tokens_reported"), 0.0), SNum(PV(pp), U("token_price"), 1.0)), Fin(100.0))), Fin(100.0));
  assert o.Out? ==> o.reserves == DivPos(SCounted(o.assets), Fin(100.0));
  assert o.Out? ==> o.prohibited == SSum(o.assets, U("prohibited")) && o.conditional == SSum(o.assets, U("conditional"));
  assert {:split_here} true;
  assert o.Out? ==> o.cov == ToFixedVal(Mul(if Lt(Fin(0.0), o.liab) then DivPos(o.reserves, o.liab) else Fin(0.0), Fin(100.0)), 4);
  assert o.Out? ==> o.shortfall == ToFixedVal(Max0(Sub(o.liab, o.reserves)), 2);
  assert o.Out? ==> forall i :: 0 <= i < |o.assets| ==> o.assets[i].pct == ToFixedVal(if Lt(Fin(0.0), SReserveTotal(SList(PV(pp), U("assets")))) then Mul(DivPos(o.assets[i].usd, SReserveTotal(SList(PV(pp), U("assets")))), Fin(100.0)) else Fin(0.0), 2);
  assert {:split_here} true;
  assert o.Out? ==> (o.ceo <==> exists j :: 0 <= j < |SList(PV(pp), U("certifying_officers"))| && SOfficer(SList(PV(pp), U("certifying_officers"))[j], U("CEO"))) && (o.cfo <==> exists j :: 0 <= j < |SList(PV(pp), U("certifying_officers"))| && SOfficer(SList(PV(pp), U("certifying_officers"))[j], U("CFO")));
  assert o.Out? ==> (o.dual <==> o.ceo && o.cfo && !StrictEq(Prop(SFirst(SList(PV(pp), U("certifying_officers")), U("CEO")), U("identity_id")), Prop(SFirst(SList(PV(pp), U("certifying_officers")), U("CFO")), U("identity_id"))));
  assert o.Out? ==> (o.examiner <==> Prop(PV(pp), U("registered_examiner_named")) == Some(JBool(true)));
  assert {:split_here} true;
  assert o.Out? ==> (o.custody <==> |o.assets| > 0 && forall i :: 0 <= i < |o.assets| ==> Truthy(o.assets[i].cust));
  assert o.Out? ==> (forall i :: 0 <= i < |o.assets| && Truthy(o.assets[i].cust) ==> o.assets[i].cust in o.locs) && (forall c :: c in o.locs ==> Truthy(c) && exists i :: 0 <= i < |o.assets| && o.assets[i].cust == c);
  assert o.Out? ==> forall a, b :: 0 <= a < b < |o.locs| && o.locs[a] == o.locs[b] ==> o.locs[a].JArr? || o.locs[a].JObj?;
  assert {:split_here} true;
  assert o.Out? ==> o.onchain.provided == !OrElse(Prop(PV(pp), U("onchain_supply_check")), JNull).JNull? && o.onchain.supply == OrElse(Prop(PV(pp), U("onchain_supply_check")), JNull) && o.onchain.tokens == SNum(PV(pp), U("outstanding_tokens_reported"), 0.0);
  assert o.Out? ==> o.onchain.mtch == (if o.onchain.provided then MB(Lt(Abs(Sub(JsNumber(o.onchain.supply), o.onchain.tokens)), Fin(CENT_DOUBLE))) else MNull);
  assert o.Out? ==> o.onchain.delta == (if o.onchain.provided then NV(ToFixedVal(Sub(JsNumber(o.onchain.supply), o.onchain.tokens), 2)) else NNull);
  assert {:split_here} true;
  assert o.Out? ==> (o.mom.NoMom? <==> !Truthy(OrElse(Prop(PV(pp), U("prior_month")), JNull)));
  assert o.Out? && o.mom.AMom? ==> o.mom.td == Sub(o.onchain.tokens, SNum(OrElse(Prop(PV(pp), U("prior_month")), JNull), U("outstanding_tokens_reported"), 0.0));
  assert o.Out? ==> (o.det == U("FAIL") <==> SCovFail(o.liab, o.reserves) || (exists i :: 0 <= i < |o.assets| && o.assets[i].fail && o.assets[i].elig != U("conditional")) || !o.dual || o.onchain.mtch == MB(false));
  assert {:split_here} true;
  assert o.Out? ==> (o.det == U("PASS") <==> o.det != U("FAIL") && !Lt(Fin(0.0), o.conditional) && o.examiner && o.custody && !(o.mom.AMom? && o.mom.swing));
  assert o.Out? ==> o.det == U("FAIL") || o.det == U("WARN") || o.det == U("PASS");
  assert o.Out? ==> |o.dims| == (if SCovFail(o.liab, o.reserves) then 1 else 0) + SIssueCount(o.assets) + (if o.dual then 0 else 1) + (if o.examiner then 0 else 1) + (if !o.custody && |o.assets| > 0 then 1 else 0) + (if o.onchain.mtch == MB(false) then 1 else 0);
  assert {:split_here} true;
  assert o.Out? && SCovFail(o.liab, o.reserves) ==> |o.dims| > 0 && o.dims[0] == Dim(U("Coverage ratio < 100%"), U("Reserves (") + ToFixed(o.reserves, 2) + U(") cover only ") + ToFixed(Mul(if Lt(Fin(0.0), o.liab) then DivPos(o.reserves, o.liab) else Fin(0.0), Fin(100.0)), 2) + U("% of outstanding tokens. Shortfall: ") + ToFixed(Sub(o.liab, o.reserves), 2) + U("."), REF_A);
  assert o.Out? && o.onchain.mtch == MB(false) ==> |o.dims| > 0 && o.dims[|o.dims| - 1] == Dim(U("On-chain supply cross-check"), U("Pasted on-chain supply (") + StrJ(o.onchain.supply) + U(") does not match reported outstanding tokens (") + NumToStr(o.onchain.tokens) + U(")."), REF_CHAIN);
  assert o.Out? ==> o.month == OrElse(Prop(PV(pp), U("report_month")), JStr([])) && o.exName == OrElse(Prop(PV(pp), U("examiner_name")), JNull);
}

// ---- Proofs of the clauses, one group per lemma ----

lemma ProveShape(pp: Opt)
  ensures var o := Compute(pp); o.Rejected? <==> (pp.None? || pp.v.JNull? || SpecRejects(pp.v))
{
  reveal Compute(); reveal Bad();
  if Compute(pp).Out? {
    var p := pp.v;
    
  }
}

lemma ProveAssetEcho(pp: Opt)
  ensures var o := Compute(pp); o.Out? ==> |o.assets| == |SList(PV(pp), U("assets"))|
  ensures var o := Compute(pp); o.Out? ==> forall i :: 0 <= i < |o.assets| ==> o.assets[i].atype == Prop(SAt(PV(pp), i), U("type")) && o.assets[i].usd == SUsd(SAt(PV(pp), i)) && o.assets[i].cust == OrElse(Prop(SAt(PV(pp), i), U("custodian")), JNull)
  ensures var o := Compute(pp); o.Out? ==> forall i :: 0 <= i < |o.assets| ==> o.assets[i].pct == ToFixedVal(if Lt(Fin(0.0), SReserveTotal(SList(PV(pp), U("assets")))) then Mul(DivPos(o.assets[i].usd, SReserveTotal(SList(PV(pp), U("assets")))), Fin(100.0)) else Fin(0.0), 2)
  ensures var o := Compute(pp); o.Out? ==> (o.custody <==> |o.assets| > 0 && forall i :: 0 <= i < |o.assets| ==> Truthy(o.assets[i].cust))
  ensures var o := Compute(pp); o.Out? ==> (forall i :: 0 <= i < |o.assets| && Truthy(o.assets[i].cust) ==> o.assets[i].cust in o.locs) && (forall c :: c in o.locs ==> Truthy(c) && exists i :: 0 <= i < |o.assets| && o.assets[i].cust == c)
{
  reveal Compute(); reveal RS(), Total(), Bad();
  if Compute(pp).Out? {
    var p := pp.v;
    CentsEq(XS(p)); LocsFacts(XS(p), []);
    assert forall i :: 0 <= i < |RS(p)| ==> RS(p)[i].cust == OrElse(Prop(XS(p)[i], U("custodian")), JNull);
  }
}

lemma ProveAssetRules(pp: Opt)
  ensures var o := Compute(pp); o.Out? ==> forall i :: 0 <= i < |o.assets| ==> o.assets[i].elig == SElig(StrO(o.assets[i].atype))
  ensures var o := Compute(pp); o.Out? ==> forall i :: 0 <= i < |o.assets| ==> (o.assets[i].fail <==> |o.assets[i].issues| > 0)
  ensures var o := Compute(pp); o.Out? ==> forall i :: 0 <= i < |o.assets| && o.assets[i].elig != U("permitted") ==> o.assets[i].fail
{
  reveal Compute(); reveal RS(), Bad();
  if Compute(pp).Out? {
    var p := pp.v;
    forall i | 0 <= i < |XS(p)| { DefFacts(StrO(Prop(XS(p)[i], U("type")))); }
  }
}

lemma ProveAssetRules2(pp: Opt)
  ensures var o := Compute(pp); o.Out? ==> forall i :: 0 <= i < |o.assets| && SLimit(StrO(o.assets[i].atype)) == 0 && o.assets[i].elig == U("permitted") ==> !o.assets[i].fail
  ensures var o := Compute(pp); o.Out? ==> forall i :: 0 <= i < |o.assets| && SLimit(StrO(o.assets[i].atype)) > 0 && SNoMaturity(SAt(PV(pp), i)) ==> o.assets[i].fail
  ensures var o := Compute(pp); o.Out? ==> forall i :: 0 <= i < |o.assets| && SLimit(StrO(o.assets[i].atype)) > 0 && !SNoMaturity(SAt(PV(pp), i)) ==> (o.assets[i].fail <==> !SMat(SAt(PV(pp), i)).Fin? || SMat(SAt(PV(pp), i)).r < 0.0 || SMat(SAt(PV(pp), i)).r > SLimit(StrO(o.assets[i].atype)) as real || (o.assets[i].atype == Some(JStr(U("repo_treasury"))) && SMat(SAt(PV(pp), i)) != Fin(1.0)))
{
  reveal Compute(); reveal RS(), Bad();
  if Compute(pp).Out? {
    var p := pp.v;
    forall i | 0 <= i < |XS(p)| { DefFacts(StrO(Prop(XS(p)[i], U("type")))); }
  }
}

lemma ProveFail(pp: Opt)
  ensures var o := Compute(pp); o.Out? ==> (o.det == U("FAIL") <==> SCovFail(o.liab, o.reserves) || (exists i :: 0 <= i < |o.assets| && o.assets[i].fail && o.assets[i].elig != U("conditional")) || !o.dual || o.onchain.mtch == MB(false))
{
  reveal Compute(); reveal RS(), Total(), Hard(), Cov(), Counted(), LiabCents(), Bad();
  if Compute(pp).Out? {
    var p := pp.v;
    CovLemma(Counted(p), LiabCents(p)); DetDistinct();
    assert Lt(Cov(p), Fin(1.0)) <==> SCovFail(Liab(p), CountedUsd(p));
  }
}

lemma ProveTotals(pp: Opt)
  ensures var o := Compute(pp); o.Out? ==> o.liab == DivPos(MRound(Mul(Mul(SNum(PV(pp), U("outstanding_tokens_reported"), 0.0), SNum(PV(pp), U("token_price"), 1.0)), Fin(100.0))), Fin(100.0))
  ensures var o := Compute(pp); o.Out? ==> o.reserves == DivPos(SCounted(o.assets), Fin(100.0))
  ensures var o := Compute(pp); o.Out? ==> o.prohibited == SSum(o.assets, U("prohibited")) && o.conditional == SSum(o.assets, U("conditional"))
  ensures var o := Compute(pp); o.Out? ==> o.cov == ToFixedVal(Mul(if Lt(Fin(0.0), o.liab) then DivPos(o.reserves, o.liab) else Fin(0.0), Fin(100.0)), 4)
  ensures var o := Compute(pp); o.Out? ==> o.shortfall == ToFixedVal(Max0(Sub(o.liab, o.reserves)), 2)
  ensures var o := Compute(pp); o.Out? ==> (o.examiner <==> Prop(PV(pp), U("registered_examiner_named")) == Some(JBool(true)))
  ensures var o := Compute(pp); o.Out? ==> o.month == OrElse(Prop(PV(pp), U("report_month")), JStr([])) && o.exName == OrElse(Prop(PV(pp), U("examiner_name")), JNull)
{
  reveal Compute(); reveal RS(), Total(), Cov(), Counted(), LiabCents(), Bad();
  if Compute(pp).Out? {
    var p := pp.v;
    CountedEq(RS(p)); SumEq(RS(p), PROHIBITED);
    forall i | 0 <= i < |XS(p)| { DefFacts(StrO(Prop(XS(p)[i], U("type")))); }
    assert forall i :: 0 <= i < |RS(p)| && RS(p)[i].elig == CONDITIONAL ==> RS(p)[i].fail;
    SumEqFail(RS(p), CONDITIONAL); CovLemma(Counted(p), LiabCents(p));
  }
}

lemma ProveOfficers(pp: Opt)
  ensures var o := Compute(pp); o.Out? ==> (o.ceo <==> exists j :: 0 <= j < |SList(PV(pp), U("certifying_officers"))| && SOfficer(SList(PV(pp), U("certifying_officers"))[j], U("CEO"))) && (o.cfo <==> exists j :: 0 <= j < |SList(PV(pp), U("certifying_officers"))| && SOfficer(SList(PV(pp), U("certifying_officers"))[j], U("CFO")))
  ensures var o := Compute(pp); o.Out? ==> (o.dual <==> o.ceo && o.cfo && !StrictEq(Prop(SFirst(SList(PV(pp), U("certifying_officers")), U("CEO")), U("identity_id")), Prop(SFirst(SList(PV(pp), U("certifying_officers")), U("CFO")), U("identity_id"))))
{
  reveal Compute(); reveal Ceo(), Cfo(), Bad();
  if Compute(pp).Out? {
    var p := pp.v;
    assert PV(pp) == p; assert Officers(p) == SList(p, U("certifying_officers"));
    OfficerEq(Officers(p), U("CEO")); OfficerEq(Officers(p), U("CFO"));
  }
}

lemma ProveLocs(pp: Opt)
  ensures var o := Compute(pp); o.Out? ==> forall a, b :: 0 <= a < b < |o.locs| && o.locs[a] == o.locs[b] ==> o.locs[a].JArr? || o.locs[a].JObj?
{
  reveal Compute(); reveal Bad();
  if Compute(pp).Out? {
    var p := pp.v;
    LocsFacts(XS(p), []);
  }
}

lemma ProveOnchain(pp: Opt)
  ensures var o := Compute(pp); o.Out? ==> o.onchain.provided == !OrElse(Prop(PV(pp), U("onchain_supply_check")), JNull).JNull? && o.onchain.supply == OrElse(Prop(PV(pp), U("onchain_supply_check")), JNull) && o.onchain.tokens == SNum(PV(pp), U("outstanding_tokens_reported"), 0.0)
  ensures var o := Compute(pp); o.Out? ==> o.onchain.mtch == (if o.onchain.provided then MB(Lt(Abs(Sub(JsNumber(o.onchain.supply), o.onchain.tokens)), Fin(CENT_DOUBLE))) else MNull)
  ensures var o := Compute(pp); o.Out? ==> o.onchain.delta == (if o.onchain.provided then NV(ToFixedVal(Sub(JsNumber(o.onchain.supply), o.onchain.tokens), 2)) else NNull)
{
  reveal Compute(); reveal Bad();
  if Compute(pp).Out? {
    var p := pp.v;
    
  }
}

lemma ProveMom(pp: Opt)
  ensures var o := Compute(pp); o.Out? ==> (o.mom.NoMom? <==> !Truthy(OrElse(Prop(PV(pp), U("prior_month")), JNull)))
  ensures var o := Compute(pp); o.Out? && o.mom.AMom? ==> o.mom.td == Sub(o.onchain.tokens, SNum(OrElse(Prop(PV(pp), U("prior_month")), JNull), U("outstanding_tokens_reported"), 0.0))
{
  reveal Compute(); reveal MomV(), Bad();
  if Compute(pp).Out? {
    var p := pp.v;
    
  }
}

lemma ProveDet(pp: Opt)
  ensures var o := Compute(pp); o.Out? ==> (o.det == U("PASS") <==> o.det != U("FAIL") && !Lt(Fin(0.0), o.conditional) && o.examiner && o.custody && !(o.mom.AMom? && o.mom.swing))
  ensures var o := Compute(pp); o.Out? ==> o.det == U("FAIL") || o.det == U("WARN") || o.det == U("PASS")
{
  reveal Compute(); reveal Hard(), Soft(), Bad();
  if Compute(pp).Out? {
    var p := pp.v;
    DetDistinct();
    
  }
}

lemma ProveDims(pp: Opt)
  ensures var o := Compute(pp); o.Out? ==> |o.dims| == (if SCovFail(o.liab, o.reserves) then 1 else 0) + SIssueCount(o.assets) + (if o.dual then 0 else 1) + (if o.examiner then 0 else 1) + (if !o.custody && |o.assets| > 0 then 1 else 0) + (if o.onchain.mtch == MB(false) then 1 else 0)
  ensures var o := Compute(pp); o.Out? && SCovFail(o.liab, o.reserves) ==> |o.dims| > 0 && o.dims[0] == Dim(U("Coverage ratio < 100%"), U("Reserves (") + ToFixed(o.reserves, 2) + U(") cover only ") + ToFixed(Mul(if Lt(Fin(0.0), o.liab) then DivPos(o.reserves, o.liab) else Fin(0.0), Fin(100.0)), 2) + U("% of outstanding tokens. Shortfall: ") + ToFixed(Sub(o.liab, o.reserves), 2) + U("."), REF_A)
  ensures var o := Compute(pp); o.Out? && o.onchain.mtch == MB(false) ==> |o.dims| > 0 && o.dims[|o.dims| - 1] == Dim(U("On-chain supply cross-check"), U("Pasted on-chain supply (") + StrJ(o.onchain.supply) + U(") does not match reported outstanding tokens (") + NumToStr(o.onchain.tokens) + U(")."), REF_CHAIN)
{
  reveal Compute(); reveal DimCov(), DimDual(), DimExam(), DimCust(), DimChain(), Cov(), Counted(), LiabCents(), RS(), Total(), Bad();
  if Compute(pp).Out? {
    var p := pp.v;
    IssueCount(RS(p)); CovLemma(Counted(p), LiabCents(p));
    assert Lt(Cov(p), Fin(1.0)) <==> SCovFail(Liab(p), CountedUsd(p));
  }
}

// ---- Helper lemmas ----

lemma DefFacts(k: seq<int>)
  ensures FindDef(k, 0).elig == SElig(k) && FindDef(k, 0).maxDays == SLimit(k)
  ensures FindDef(k, 0).maxDays > 0 ==> FindDef(k, 0).elig == PERMITTED
  ensures FindDef(k, 0).elig == PERMITTED || FindDef(k, 0).elig == CONDITIONAL || FindDef(k, 0).elig == PROHIBITED
{
  assert FindDef(k, 0) == (if TABLE[0].key == k then TABLE[0] else FindDef(k, 1));
  assert FindDef(k, 1) == (if TABLE[1].key == k then TABLE[1] else FindDef(k, 2));
  assert FindDef(k, 2) == (if TABLE[2].key == k then TABLE[2] else FindDef(k, 3));
  assert FindDef(k, 3) == (if TABLE[3].key == k then TABLE[3] else FindDef(k, 4));
  assert FindDef(k, 4) == (if TABLE[4].key == k then TABLE[4] else FindDef(k, 5));
  assert FindDef(k, 5) == (if TABLE[5].key == k then TABLE[5] else FindDef(k, 6));
  assert FindDef(k, 6) == (if TABLE[6].key == k then TABLE[6] else FindDef(k, 7));
  assert FindDef(k, 7) == (if TABLE[7].key == k then TABLE[7] else FindDef(k, 8));
  assert FindDef(k, 8) == (if TABLE[8].key == k then TABLE[8] else FindDef(k, 9));
  assert FindDef(k, 9) == (if TABLE[9].key == k then TABLE[9] else FindDef(k, 10));
  assert FindDef(k, 10) == (if TABLE[10].key == k then TABLE[10] else FindDef(k, 11));
  assert FindDef(k, 11) == (if TABLE[11].key == k then TABLE[11] else TABLE[11]);
  if k == U("us_coins_currency") { assert FindDef(k, 0) == TABLE[0]; } else if k == U("demand_deposit") { assert FindDef(k, 0) == TABLE[1]; } else if k == U("tbill") { assert FindDef(k, 0) == TABLE[2]; } else if k == U("tnote_tbond") { assert FindDef(k, 0) == TABLE[3]; } else if k == U("agency_mbs") { assert FindDef(k, 0) == TABLE[4]; assert k[0] != U("other_fiat")[0]; } else if k == U("repo_treasury") { assert FindDef(k, 0) == TABLE[5]; } else if k == U("mmmf") { assert FindDef(k, 0) == TABLE[6]; } else if k == U("fed_reserve_balance") { assert FindDef(k, 0) == TABLE[7]; } else if k == U("other_fiat") { assert FindDef(k, 0) == TABLE[8]; } else if k == U("crypto_asset") { assert FindDef(k, 0) == TABLE[9]; } else if k == U("corporate_bond") { assert FindDef(k, 0) == TABLE[10]; } else if k == U("other") { assert FindDef(k, 0) == TABLE[11]; } else { assert FindDef(k, 0) == TABLE[11]; }
}

lemma DetDistinct() ensures U("FAIL") != U("WARN") && U("FAIL") != U("PASS") && U("WARN") != U("PASS")
{ assert U("FAIL")[0] == 'F' as int && U("WARN")[0] == 'W' as int && U("PASS")[0] == 'P' as int; }

lemma CountedEq(rs: seq<Asset>) ensures CountedCents(rs) == SCounted(rs) decreases |rs| {
  if |rs| > 0 { CountedEq(rs[..|rs| - 1]); var x := CountedCents(rs[..|rs| - 1]); assert Add(x, Fin(0.0)) == x; }
}
lemma SumEq(rs: seq<Asset>, e: seq<int>) ensures UsdSum(rs, e, false) == SSum(rs, e) decreases |rs| { if |rs| > 0 { SumEq(rs[..|rs| - 1], e); } }
lemma SumEqFail(rs: seq<Asset>, e: seq<int>)
  requires forall i :: 0 <= i < |rs| && rs[i].elig == e ==> rs[i].fail
  ensures UsdSum(rs, e, true) == SSum(rs, e) decreases |rs|
{ if |rs| > 0 { SumEqFail(rs[..|rs| - 1], e); } }
lemma CentsEq(xs: seq<J>) ensures CentsSum(xs) == SCents(xs) decreases |xs| { if |xs| > 0 { CentsEq(xs[..|xs| - 1]); } }
lemma OfficerEq(os: seq<J>, role: seq<int>)
  ensures FindOfficer(os, role).Some? <==> exists j :: 0 <= j < |os| && SOfficer(os[j], role)
  ensures FindOfficer(os, role).Some? ==> FindOfficer(os, role).v == SFirst(os, role)
  decreases |os|
{
  if |os| > 0 {
    OfficerEq(os[1..], role);
    if !SOfficer(os[0], role) { assert forall j :: 1 <= j < |os| ==> os[j] == os[1..][j - 1]; }
  }
}
function CustOf(x: J): J { OrElse(Prop(x, U("custodian")), JNull) }
predicate NoRepeats(s: seq<J>) { forall a, b :: 0 <= a < b < |s| && s[a] == s[b] ==> s[a].JArr? || s[a].JObj? }
lemma LocsFacts(xs: seq<J>, acc: seq<J>)
  ensures forall c :: c in acc ==> c in Locations(xs, acc)
  ensures forall i :: 0 <= i < |xs| && Truthy(CustOf(xs[i])) ==> CustOf(xs[i]) in Locations(xs, acc)
  ensures forall c :: c in Locations(xs, acc) ==> c in acc || (Truthy(c) && exists i :: 0 <= i < |xs| && CustOf(xs[i]) == c)
  ensures NoRepeats(acc) ==> NoRepeats(Locations(xs, acc))
  decreases |xs|
{
  if |xs| > 0 {
    var c := CustOf(xs[0]);
    var acc2 := if Truthy(c) && (c.JArr? || c.JObj? || c !in acc) then acc + [c] else acc;
    LocsFacts(xs[1..], acc2);
    assert Locations(xs, acc) == Locations(xs[1..], acc2);
    assert forall i :: 1 <= i < |xs| ==> xs[i] == xs[1..][i - 1];
    forall c2 | c2 in Locations(xs, acc) ensures c2 in acc || (Truthy(c2) && exists i :: 0 <= i < |xs| && CustOf(xs[i]) == c2) {
      if c2 !in acc && c2 != c {
        assert c2 in acc2 || (Truthy(c2) && exists i :: 0 <= i < |xs[1..]| && CustOf(xs[1..][i]) == c2);
        var i :| 0 <= i < |xs[1..]| && CustOf(xs[1..][i]) == c2; assert CustOf(xs[i + 1]) == c2;
      } else if c2 !in acc { assert c2 in acc2; assert CustOf(xs[0]) == c2; }
    }
  }
}
lemma IssueCount(rs: seq<Asset>) ensures |IssueDims(rs)| == SIssueCount(rs) decreases |rs| { if |rs| > 0 { IssueCount(rs[1..]); } }
lemma CovLemma(c: Num, l: Num)
  ensures Lt(Fin(0.0), l) <==> Lt(Fin(0.0), DivPos(l, Fin(100.0)))
  ensures Lt(Fin(0.0), l) ==> DivPos(c, l) == DivPos(DivPos(c, Fin(100.0)), DivPos(l, Fin(100.0)))
{
  if l.Fin? && l.r > 0.0 && c.Fin? { assert (c.r / 100.0) / (l.r / 100.0) == c.r / l.r; }
}

// ---- Witness lemmas ----

// Assets given as a text: the kernel throws (a text has no reduce), and the model rejects it.
lemma WitnessAssetsNotAList()
  ensures Compute(Some(JObj([(U("assets"), JStr(U("x")))]))) == Rejected
{
  reveal Compute(); reveal Bad();
}

// An empty report: no liabilities, so coverage fails (the ratio reads as 0), no officers, no examiner:
// FAIL, with dual control unsatisfied and no assets.
lemma WitnessEmptyReportFails()
  ensures var o := Compute(Some(JObj([]))); o.Out? && o.det == U("FAIL") && !o.dual && !o.examiner && |o.assets| == 0 && o.liab == Fin(0.0)
{
  reveal Compute(); reveal Bad(); reveal Hard(); reveal Cov(); reveal LiabCents(); reveal Ceo(); reveal Cfo(); reveal RS();
  var p := JObj([]);
  assert Tokens(p) == Fin(0.0) && Price(p) == Fin(1.0);
  assert LiabCents(p) == Fin(0.0);
  assert Cov(p) == Fin(0.0);
  assert Hard(p);
}

// ---- Specification helpers (separate from the model's functions) ----

// The kernel throws: assets, certifying_officers or the prior month's assets present but not a list,
// or a null element in either asset list.
predicate SpecRejects(p: J) {
  var a := OrElse(Prop(p, U("assets")), JArr([]));
  var c := OrElse(Prop(p, U("certifying_officers")), JArr([]));
  var m := OrElse(Prop(p, U("prior_month")), JNull);
  !a.JArr? || !c.JArr? || (a.JArr? && JNull in a.a) || (Truthy(m) && (!SPriorAssets(m).JArr? || JNull in SPriorAssets(m).a))
}
function SPriorAssets(m: J): J { OrElse(Prop(m, U("assets")), JArr([])) }
function PV(pp: Opt): J { if pp.Some? then pp.v else JNull }
// The i-th asset of the input, or null past the end.
function SAt(p: J, i: int): J { if 0 <= i < |SList(p, U("assets"))| then SList(p, U("assets"))[i] else JNull }
// A list field, or [] when absent.
function SList(p: J, k: seq<int>): seq<J> { var v := OrElse(Prop(p, k), JArr([])); if v.JArr? then v.a else [] }
function SNum(p: J, k: seq<int>, d: real): Num { JsNumber(OrElse(Prop(p, k), JNum(d))) }
function SUsd(a: J): Num { SNum(a, U("usd"), 0.0) }
function SElig(k: seq<int>): seq<int> {
  if k in [U("us_coins_currency"), U("demand_deposit"), U("tbill"), U("tnote_tbond"), U("repo_treasury"), U("mmmf"), U("fed_reserve_balance")] then U("permitted")
  else if k in [U("other_fiat"), U("crypto_asset"), U("corporate_bond")] then U("prohibited") else U("conditional")
}
function SLimit(k: seq<int>): int { if k == U("tbill") || k == U("tnote_tbond") then 93 else if k == U("repo_treasury") then 1 else 0 }
predicate SNoMaturity(a: J) { var m := Prop(a, U("maturity")); m == None || m == Some(JNull) || m == Some(JStr([])) }
function SMat(a: J): Num { if Prop(a, U("maturity")).Some? then JsNumber(Prop(a, U("maturity")).v) else NaN }
// Sum of the cents of the assets that do not fail, and of the usd of one eligibility, front to back.
function SCounted(rs: seq<Asset>): Num decreases |rs| {
  if |rs| == 0 then Fin(0.0) else if rs[|rs| - 1].fail then SCounted(rs[..|rs| - 1]) else Add(SCounted(rs[..|rs| - 1]), MRound(Mul(rs[|rs| - 1].usd, Fin(100.0))))
}
function SSum(rs: seq<Asset>, e: seq<int>): Num decreases |rs| {
  if |rs| == 0 then Fin(0.0) else if rs[|rs| - 1].elig != e then SSum(rs[..|rs| - 1], e) else Add(SSum(rs[..|rs| - 1], e), rs[|rs| - 1].usd)
}
// The total reserve in dollars: the cents of every asset, summed front to back, over 100.
function SCents(xs: seq<J>): Num decreases |xs| {
  if |xs| == 0 then Fin(0.0) else Add(SCents(xs[..|xs| - 1]), MRound(Mul(SUsd(xs[|xs| - 1]), Fin(100.0))))
}
function SReserveTotal(xs: seq<J>): Num { DivPos(SCents(xs), Fin(100.0)) }
predicate SOfficer(o: J, role: seq<int>) { Prop(o, U("role")) == Some(JStr(role)) && TruthyO(Prop(o, U("identity_id"))) }
function SFirst(os: seq<J>, role: seq<int>): J decreases |os| { if |os| == 0 then JNull else if SOfficer(os[0], role) then os[0] else SFirst(os[1..], role) }
predicate SCovFail(liab: Num, reserves: Num) { !Lt(Fin(0.0), liab) || Lt(DivPos(reserves, liab), Fin(1.0)) }
function SIssueCount(rs: seq<Asset>): nat decreases |rs| { if |rs| == 0 then 0 else (if rs[0].fail then |rs[0].issues| else 0) + SIssueCount(rs[1..]) }
// ---- Shared definitions: JavaScript values, Number(), String(), toFixed() and double rounding ----

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
// A JavaScript number: an exact finite value, an infinity or NaN.
datatype Num = Fin(r: real) | PInf | NInf | NaN

// Text written in the model as a string literal, as UTF-16 code units (every such literal is in the BMP).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// obj.key: only an object has the keys read here (the driver passes each key once).
function Prop(x: J, key: seq<int>): Opt { if x.JObj? then Lookup(x.o, key) else None }
function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Lookup(ps[1..], key)
}
function PropO(x: Opt, key: seq<int>): Opt { if x.Some? then Prop(x.v, key) else None }
// x ?? d for a value read from an object.
function OrElse(x: Opt, d: J): J { if x.None? || x.v.JNull? then d else x.v }
predicate Truthy(v: J) {
  match v case JNull => false case JBool(b) => b case JNum(r) => r != 0.0 case JStr(s) => |s| > 0 case JArr(_) => true case JObj(_) => true
}
predicate TruthyO(v: Opt) { v.Some? && Truthy(v.v) }
// a === b for two JSON values: objects and lists are never the same value.
predicate StrictEq(a: Opt, b: Opt) { a == b && !(a.Some? && (a.v.JArr? || a.v.JObj?)) }

function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }
lemma Pow10Pos(n: nat) ensures Pow10(n) >= 1 { }
function Pow2(n: nat): nat { if n == 0 then 1 else 2 * Pow2(n - 1) }
lemma Pow2Pos(n: nat) ensures Pow2(n) >= 1 { }
function P10(e: int): real ensures P10(e) > 0.0 { Pow10Pos(if e >= 0 then e else -e); if e >= 0 then Pow10(e) as real else 1.0 / Pow10(-e) as real }
function P2(e: int): real ensures P2(e) > 0.0 { Pow2Pos(if e >= 0 then e else -e); if e >= 0 then Pow2(e) as real else 1.0 / Pow2(-e) as real }

// ---- IEEE operations on exact values (the exact result; the kernel's double result is its rounding) ----
function Neg(n: Num): Num { match n case Fin(r) => Fin(-r) case PInf => NInf case NInf => PInf case NaN => NaN }
function Add(a: Num, b: Num): Num {
  match (a, b)
  case (NaN, _) => NaN
  case (_, NaN) => NaN
  case (PInf, NInf) => NaN
  case (NInf, PInf) => NaN
  case (PInf, _) => PInf
  case (_, PInf) => PInf
  case (NInf, _) => NInf
  case (_, NInf) => NInf
  case (Fin(x), Fin(y)) => Fin(x + y)
}
function Sub(a: Num, b: Num): Num { Add(a, Neg(b)) }
function Sgn(n: Num): int { match n case Fin(r) => if r > 0.0 then 1 else if r < 0.0 then -1 else 0 case PInf => 1 case NInf => -1 case NaN => 0 }
function Mul(a: Num, b: Num): Num {
  if a.NaN? || b.NaN? then NaN
  else if a.Fin? && b.Fin? then Fin(a.r * b.r)
  else if Sgn(a) == 0 || Sgn(b) == 0 then NaN
  else if Sgn(a) == Sgn(b) then PInf else NInf
}
// Division by a positive number (every division in the kernel has a positive divisor).
function DivPos(a: Num, b: Num): Num {
  if a.NaN? || b.NaN? then NaN
  else if b.Fin? && b.r > 0.0 then (match a case Fin(x) => Fin(x / b.r) case other => other)
  else if b.PInf? then (if a.Fin? then Fin(0.0) else NaN)
  else NaN
}
predicate Lt(a: Num, b: Num) {
  match (a, b)
  case (NaN, _) => false
  case (_, NaN) => false
  case (Fin(x), Fin(y)) => x < y
  case (NInf, NInf) => false
  case (NInf, _) => true
  case (_, PInf) => !a.PInf?
  case (_, _) => false
}
function Abs(n: Num): Num { match n case Fin(r) => Fin(if r < 0.0 then -r else r) case NInf => PInf case other => other }
// Math.round: floor(x + 1/2).
function MRound(n: Num): Num { match n case Fin(r) => Fin((r + 0.5).Floor as real) case other => other }
// Math.max(0, x).
function Max0(n: Num): Num { if n.NaN? then NaN else if Lt(Fin(0.0), n) then n else Fin(0.0) }
predicate Finite(n: Num) { n.Fin? }

// ---- Number(v) ----
function JsNumber(v: J): Num {
  match v
  case JNull => Fin(0.0)
  case JBool(b) => Fin(if b then 1.0 else 0.0)
  case JNum(r) => Fin(r)
  case JStr(s) => RoundD(StringToNumber(s))
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then RoundD(ArrElemToNumber(a[0])) else NaN
}
function ArrElemToNumber(x: J): Num {
  match x
  case JNull => Fin(0.0)
  case JBool(_) => NaN
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}
predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
predicate IsDigit(c: int) { '0' as int <= c <= '9' as int }
function DigitVal(c: int): nat requires IsDigit(c) { (c - '0' as int) as nat }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function DigitsVal(s: seq<int>): nat requires AllDigits(s) decreases |s| { if |s| == 0 then 0 else DigitsVal(s[..|s| - 1]) * 10 + DigitVal(s[|s| - 1]) }
function HexVal(c: int): int {
  if '0' as int <= c <= '9' as int then c - '0' as int
  else if 'a' as int <= c <= 'f' as int then c - 'a' as int + 10
  else if 'A' as int <= c <= 'F' as int then c - 'A' as int + 10
  else -1
}
function RadixVal(s: seq<int>, base: int): int requires 2 <= base decreases |s| {
  if |s| == 0 then 0
  else var d := HexVal(s[|s| - 1]); var rest := RadixVal(s[..|s| - 1], base);
    if d < 0 || d >= base || rest < 0 then -1 else rest * base + d
}
function IndexOf(s: seq<int>, c: int): int decreases |s| {
  if |s| == 0 then -1 else if s[0] == c then 0 else var k := IndexOf(s[1..], c); if k < 0 then -1 else k + 1
}
lemma IndexOfBound(s: seq<int>, c: int) ensures -1 <= IndexOf(s, c) < |s| decreases |s| { if |s| > 0 { IndexOfBound(s[1..], c); } }
datatype Opt2 = None2 | Some2(x: real)
function Mantissa(m: seq<int>): Opt2 {
  IndexOfBound(m, '.' as int);
  var dot := IndexOf(m, '.' as int);
  if dot < 0 then (if |m| > 0 && AllDigits(m) then Some2(DigitsVal(m) as real) else None2)
  else
    var ip := m[..dot]; var fp := m[dot + 1..];
    if (|ip| + |fp|) > 0 && AllDigits(ip) && AllDigits(fp) then (Pow10Pos(|fp|); Some2(DigitsVal(ip) as real + (DigitsVal(fp) as real) / (Pow10(|fp|) as real))) else None2
}
function Unsigned(s: seq<int>): Num {
  if s == U("Infinity") then PInf
  else
    var e1 := IndexOf(s, 'e' as int); var e2 := IndexOf(s, 'E' as int);
    IndexOfBound(s, 'e' as int); IndexOfBound(s, 'E' as int);
    var e := if e1 >= 0 then e1 else e2;
    if e < 0 then (match Mantissa(s) case Some2(x) => Fin(x) case None2 => NaN)
    else
      var m := s[..e]; var ex := s[e + 1..];
      var neg := |ex| > 0 && ex[0] == '-' as int;
      var digs := if |ex| > 0 && (ex[0] == '-' as int || ex[0] == '+' as int) then ex[1..] else ex;
      if IndexOf(m, 'e' as int) >= 0 || IndexOf(m, 'E' as int) >= 0 || |digs| == 0 || !AllDigits(digs) then NaN
      else match Mantissa(m)
        case None2 => NaN
        case Some2(x) => var p := DigitsVal(digs); Pow10Pos(p); Fin(if neg then x / (Pow10(p) as real) else x * (Pow10(p) as real))
}
function StringToNumber(s0: seq<int>): Num {
  var s := TrimR(TrimL(s0));
  if |s| == 0 then Fin(0.0)
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'x' as int || s[1] == 'X' as int) then (var v := RadixVal(s[2..], 16); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'o' as int || s[1] == 'O' as int) then (var v := RadixVal(s[2..], 8); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'b' as int || s[1] == 'B' as int) then (var v := RadixVal(s[2..], 2); if v < 0 then NaN else Fin(v as real))
  else if s[0] == '-' as int then Neg(Unsigned(s[1..]))
  else if s[0] == '+' as int then Unsigned(s[1..])
  else Unsigned(s)
}

// Rounding an exact value to the nearest double (ties to even), as Number() of a text does.
function RoundD(n: Num): Num {
  match n
  case Fin(r) => if r == 0.0 then Fin(0.0) else if r > 0.0 then RoundPos(r) else Neg(RoundPos(-r))
  case other => other
}
function RoundPos(r: real): Num requires r > 0.0 {
  Pow2Pos(1024); Pow2Pos(970);
  if r >= (Pow2(1024) - Pow2(970)) as real then PInf
  else
    var (s1, e1) := ScaleUp(r, 0);
    var (s2, e2) := ScaleDown(s1, e1);
    Fin(TiesEven(s2) as real * P2(e2))
}
function ScaleUp(s: real, e: int): (real, int) requires s > 0.0 decreases 1100 - e {
  Pow2Pos(53);
  if s >= Pow2(53) as real && e < 1100 then ScaleUp(s / 2.0, e + 1) else (s, e)
}
function ScaleDown(s: real, e: int): (real, int) decreases e + 1074 {
  Pow2Pos(52);
  if s < Pow2(52) as real && e > -1074 then ScaleDown(s * 2.0, e - 1) else (s, e)
}
function TiesEven(s: real): int {
  var f := s.Floor; var d := s - f as real;
  if d > 0.5 then f + 1 else if d < 0.5 then f else if f % 2 == 0 then f else f + 1
}

// ---- String(number): the shortest decimal that reads back as the same double ----
function Digits(n: nat): seq<int> decreases n { if n < 10 then [n + '0' as int] else Digits(n / 10) + [n % 10 + '0' as int] }
function Zeros(k: nat): seq<int> { seq(k, _ => '0' as int) }
// n with 10^(n-1) <= r < 10^n.
function DecExpUp(r: real, n: int): int requires r > 0.0 decreases 400 - n { if r >= P10(n) && n < 400 then DecExpUp(r, n + 1) else n }
function DecExpDown(r: real, n: int): int requires r > 0.0 decreases n + 400 { if r < P10(n - 1) && n > -400 then DecExpDown(r, n - 1) else n }
// The fewest significant digits s (k of them) with s * 10^(n-k) reading back as r.
function Shortest(r: real, n: int, k: nat): (nat, nat, int) requires r > 0.0 && k >= 1 decreases 18 - k {
  var s0 := TiesEven(r / P10(n - k));
  var s := if s0 < 0 then 0 else s0;
  if k >= 17 || RoundD(Fin(s as real * P10(n - k))) == Fin(r) then (if s >= Pow10(k) then (Pow10(k - 1), k, n + 1) else (s, k, n)) else Shortest(r, n, k + 1)
}
function PosNumToStr(r: real): seq<int> requires r > 0.0 {
  var n0 := DecExpDown(r, DecExpUp(r, 1));
  var (s, k0, n) := Shortest(r, n0, 1);
  var ds := Digits(s);
  var k := |ds|;
  if k <= n <= 21 then ds + Zeros(n - k)
  else if 0 < n <= 21 then ds[..n] + U(".") + ds[n..]
  else if -6 < n <= 0 then U("0.") + Zeros(-n) + ds
  else
    var e := n - 1;
    var es := (if e >= 0 then U("+") else U("-")) + Digits(if e >= 0 then e else -e);
    if k == 1 then ds + U("e") + es else ds[..1] + U(".") + ds[1..] + U("e") + es
}
function NumToStr(x: Num): seq<int> {
  match x
  case NaN => U("NaN")
  case PInf => U("Infinity")
  case NInf => U("-Infinity")
  case Fin(r) => if r == 0.0 then U("0") else if r > 0.0 then PosNumToStr(r) else U("-") + PosNumToStr(-r)
}

// ---- x.toFixed(f) as text, and parseFloat of it as a value ----
function FixedDigits(n: nat, f: nat): seq<int> {
  var m := Digits(n);
  if f == 0 then m
  else
    var m2 := if |m| <= f then Zeros(f + 1 - |m|) + m else m;
    m2[..|m2| - f] + U(".") + m2[|m2| - f..]
}
function ToFixed(x: Num, f: nat): seq<int> {
  match x
  case Fin(r) =>
    if r >= 1000000000000000000000.0 || r <= -1000000000000000000000.0 then NumToStr(x)
    else if r < 0.0 then U("-") + FixedDigits(ScaledRound(-r, f), f)
    else FixedDigits(ScaledRound(r, f), f)
  case other => NumToStr(other)
}
function ToFixedVal(x: Num, f: nat): Num {
  match x
  case Fin(r) =>
    if r >= 1000000000000000000000.0 || r <= -1000000000000000000000.0 then x
    else if r < 0.0 then Fin(-((-r) * P10(f) + 0.5).Floor as real / P10(f))
    else Fin((r * P10(f) + 0.5).Floor as real / P10(f))
  case other => other
}

// The integer n nearest x * 10^f, the larger one at a tie (x >= 0).
function ScaledRound(x: real, f: nat): nat requires x >= 0.0 { MulNonneg(x, P10(f)); (x * P10(f) + 0.5).Floor }
lemma MulNonneg(a: real, b: real) requires a >= 0.0 && b >= 0.0 ensures a * b >= 0.0 { }

// ---- String(v) for a JSON value (or undefined) ----
function StrJ(v: J): seq<int> decreases v, 1 {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(r) => NumToStr(Fin(r))
  case JStr(s) => s
  case JObj(_) => U("[object Object]")
  case JArr(a) => JoinUpTo(v, |a|)
}
// The first n elements of a list joined with "," (null becomes "", a nested list is joined too).
function JoinUpTo(v: J, n: nat): seq<int> requires v.JArr? && n <= |v.a| decreases v, 0, n {
  if n == 0 then [] else if n == 1 then ElemStr(v.a[0]) else JoinUpTo(v, n - 1) + U(",") + ElemStr(v.a[n - 1])
}
function ElemStr(x: J): seq<int> decreases x, 2 { if x.JNull? then [] else StrJ(x) }
function StrO(v: Opt): seq<int> { if v.None? then U("undefined") else StrJ(v.v) }
