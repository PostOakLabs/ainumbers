// Model of compute() in art-514-conditional-relief-collateral-receipt.kernel.mjs.
// The whole input goes in as one JSON value; every text is a sequence of UTF-16
// code units. Numbers arrive as the JS String form of the number as text.
// R2 works on exact rationals; the kernel's Math.round(v*100)/100 rounds the
// computer's stored double, so some half-cent inputs can differ by one cent.

datatype J = JNull | JBool(b: bool) | JNum(t: Str) | JStr(s: Str) | JArr(a: seq<J>) | JObj(o: seq<(Str, J)>)
datatype Opt = None | Some(v: J)
datatype Num = NaNN | NInfP | NInfN | NFin(r: real)
datatype Maybe = No | Yes(r: real)
datatype Val = VNull | VBool(b: bool) | VNum(r: real) | VStr(s: Str)
type Str = seq<int>

datatype CondOut = CondOut(id: Val, desc: Val, status: Val, verdict: Str)

datatype Out = Out(
  reliefRegime: Val, reliedOnVersion: Val, conditionSetVersion: Val,
  conditions: seq<CondOut>, conditionCount: int,
  allConditionsMet: bool, anyBreach: bool, anyUndecidable: bool,
  assetClass: Str, assetClassValid: bool,
  issuerPermittedStatus: bool, issuerPermittedStatusDeclared: bool,
  declaredValuation: Val, declaredHaircutPct: Val,
  declaredReportingCadence: Val, lastReportRef: Val, positionSize: Val,
  applicableChargePct: Val, applicableCapitalCharge: Val,
  revocationChargePct: Val, revocationCapitalCharge: Val, revocationCapitalDelta: Val,
  revocationEligibleDeclared: bool, revocationEligible: bool,
  eligibilityLost: bool, revocationExposureMaterial: bool, versionStale: bool,
  asOf: Val, exceptions: seq<Str>)

function U(t: string): Str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const F_RELIEF: Str := U("relief_regime")
const F_RELVER: Str := U("relied_on_version")
const F_CSET: Str := U("condition_set")
const F_CSVER: Str := U("version")
const F_CONDS: Str := U("conditions")
const F_CONDID: Str := U("condition_id")
const F_DESC: Str := U("description")
const F_EVID: Str := U("evidence_status")
const F_AC: Str := U("asset_class")
const F_IPS: Str := U("issuer_permitted_status")
const F_DV: Str := U("declared_valuation")
const F_DH: Str := U("declared_haircut_pct")
const F_CAD: Str := U("declared_reporting_cadence")
const F_LRR: Str := U("last_report_ref")
const F_PS: Str := U("position_size")
const F_CT: Str := U("capital_charge_table")
const F_ROWAC: Str := U("asset_class")
const F_ROWPCT: Str := U("charge_pct")
const F_RCP: Str := U("revocation_charge_pct")
const F_REV: Str := U("revocation_eligible_without_relief")
const F_ASOF: Str := U("as_of")

const S_MET: Str := U("met")
const S_NOTMET: Str := U("not_met")
const S_UNDEC: Str := U("undecided")
const S_PASS: Str := U("PASS")
const S_FAIL: Str := U("FAIL")
const S_UND: Str := U("UNDECIDABLE")
const S_UNSTATED: Str := U("unstated")
const S_UNNAMED: Str := U("unnamed")
const S_OBJ: Str := U("[object Object]")
const S_INF: Str := U("Infinity")

const E_REGIME: Str := U("RELIEF_REGIME_MISSING")
const E_RELVER: Str := U("RELIED_ON_VERSION_MISSING")
const E_CSVER: Str := U("CONDITION_SET_VERSION_MISSING")
const E_CEMPTY: Str := U("CONDITION_SET_EMPTY")
const E_CID: Str := U("CONDITION_ID_MISSING")
const E_BREACH: Str := U("CONDITION_BREACH:")
const E_ABSENT: Str := U("CONDITION_EVIDENCE_ABSENT:")
const E_AC: Str := U("UNKNOWN_ASSET_CLASS")
const E_IPS: Str := U("ISSUER_PERMITTED_STATUS_UNDECLARED")
const E_DV: Str := U("DECLARED_VALUATION_ZERO_OR_ABSENT")
const E_DH: Str := U("DECLARED_HAIRCUT_MISSING")
const E_CAD: Str := U("REPORTING_CADENCE_MISSING")
const E_LRR: Str := U("LAST_REPORT_REF_MISSING")
const E_PS: Str := U("POSITION_SIZE_ZERO_OR_ABSENT")
const E_CTEMPTY: Str := U("CAPITAL_CHARGE_TABLE_EMPTY")
const E_CTNOMATCH: Str := U("CAPITAL_CHARGE_TABLE_NO_MATCH")
const E_RCP: Str := U("REVOCATION_CHARGE_PCT_MISSING")
const E_REV: Str := U("REVOCATION_ELIGIBILITY_UNDECLARED")
const E_STALE: Str := U("RELIEF_VERSION_STALE")

const MAXSAFE: real := 9007199254740991.0

const PP_DV_1E309: J := JObj([(F_DV, JStr([49, 101, 51, 48, 57]))])
const PP_RCP_1EM400: J := JObj([(F_RCP, JStr([49, 101, 45, 52, 48, 48]))])
const PP_REV_TRUE: J := JObj([(F_REV, JBool(true))])
const PP_RCP_ABC: J := JObj([(F_RCP, JStr([97, 98, 99]))])

// ---------- text ----------
function IsWs(c: int): bool
{
  (9 <= c <= 13) || c == 32 || c == 160 || c == 5760 || (8192 <= c <= 8202)
  || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function {:fuel 16} TrimL(s: Str): Str { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function {:fuel 16} TrimR(s: Str): Str { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: Str): Str { TrimR(TrimL(s)) }
function {:fuel 16} Lower(s: Str): Str
{
  if |s| == 0 then [] else [(if 65 <= s[0] <= 90 then s[0] + 32 else s[0])] + Lower(s[1..])
}
function IntText(n: int): Str
  requires n >= 0
{
  if n < 10 then [48 + n as int] else IntText(n / 10) + [48 + (n % 10) as int]
}
function SignedText(n: int): Str
{
  if n < 0 then [45] + IntText(-n) else IntText(n)
}

// ---------- JSON lookup ----------
function Lookup(o: seq<(Str, J)>, k: Str): Opt
{
  if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Lookup(o[1..], k)
}
function Field(j: J, k: Str): Opt { if j.JObj? then Lookup(j.o, k) else None }
function FldP(pp: Opt, k: Str): Opt { if pp.Some? then Field(pp.v, k) else None }
function FieldOf(x: Opt, k: Str): Opt { if x.Some? then Field(x.v, k) else None }
function FieldOpt(pp: Opt, k: Str): Opt { FldP(pp, k) }

// ---------- String(v) as the kernel's str() sees it ----------
function JoinArrF(a: seq<J>, f: nat): Str
  decreases f, |a|
{
  if f == 0 || |a| == 0 then []
  else if |a| == 1 then StrOfF(a[0], f - 1)
  else StrOfF(a[0], f - 1) + [44] + JoinArrF(a[1..], f)
}
function StrOfF(v: J, f: nat): Str
  decreases f
{
  if f == 0 || v == JNull then []
  else if v.JBool? then (if v.b then U("true") else U("false"))
  else if v.JNum? then v.t
  else if v.JStr? then v.s
  else if v.JArr? then JoinArrF(v.a, f - 1)
  else S_OBJ
}
function StrOf(v: J): Str { StrOfF(v, 64) }
function Str0(x: Opt): Str { if x.None? then [] else Trim(StrOf(x.v)) }
function StrOrNull(x: Opt): Val { var s := Str0(x); if |s| == 0 then VNull else VStr(s) }

// ---------- number parsing (JS Number(text)) ----------
function {:fuel 16} Pow10(n: nat): int
  ensures Pow10(n) > 0
{
  if n == 0 then 1 else 10 * Pow10(n - 1)
}
function {:fuel 16} Pow2(n: nat): int
{
  if n == 0 then 1 else 2 * Pow2(n - 1)
}
function IsDg(c: int): bool { 48 <= c <= 57 }
function {:fuel 16} RunDg(s: Str, i: nat): nat
  requires i <= |s|
  ensures RunDg(s, i) <= |s| - i
  decreases |s| - i
{
  if i < |s| && IsDg(s[i]) then 1 + RunDg(s, i + 1) else 0
}
function {:fuel 16} DgVal(s: Str, i: nat, n: nat): int
  requires i + n <= |s|
  decreases n
{
  if n == 0 then 0 else DgVal(s, i, n - 1) * 10 + (s[i + n - 1] - 48)
}
function HexVal(c: int): int
{
  if 48 <= c <= 57 then c - 48
  else if 97 <= c <= 102 then c - 87
  else if 65 <= c <= 70 then c - 55
  else -1
}
function HexRun(s: Str, i: nat): nat
  requires i <= |s|
  decreases |s| - i
{
  if i < |s| && HexVal(s[i]) >= 0 then 1 + HexRun(s, i + 1) else 0
}
function HexDigits(s: Str, i: nat, n: nat, base: int): int
  requires i + n <= |s|
  decreases n
{
  if n == 0 then 0 else HexDigits(s, i, n - 1, base) * base + HexVal(s[i + n - 1])
}
function BinRun(s: Str, i: nat): nat
  requires i <= |s|
  decreases |s| - i
{
  if i < |s| && (s[i] == 48 || s[i] == 49) then 1 + BinRun(s, i + 1) else 0
}
function BinDigits(s: Str, i: nat, n: nat): int
  requires i + n <= |s|
  decreases n
{
  if n == 0 then 0 else BinDigits(s, i, n - 1) * 2 + (s[i + n - 1] - 48)
}
function OctRun(s: Str, i: nat): nat
  requires i <= |s|
  decreases |s| - i
{
  if i < |s| && 48 <= s[i] <= 55 then 1 + OctRun(s, i + 1) else 0
}
function OctDigits(s: Str, i: nat, n: nat): int
  requires i + n <= |s|
  decreases n
{
  if n == 0 then 0 else OctDigits(s, i, n - 1) * 8 + (s[i + n - 1] - 48)
}

function InfOf(sg: int): Num { if sg < 0 then NInfN else NInfP }

// M * 10^k, rounded to the double ranges: >= 2^1024 is infinity, <= 2^-1075 is zero.
function {:fuel 16} Digits10(n: int): nat
  requires n > 0
  decreases n
{
  if n < 10 then 1 else 1 + Digits10(n / 10)
}
function {:fuel 16} Scaled(M: int, k: int, sg: int): Num
{
  if M <= 0 then NFin(0.0)
  else
    var d := Digits10(M) as int;
    var e := k + d - 1;
    if e > 308 then InfOf(sg)
    else if e < -324 then NFin(0.0)
    else if e == 308 then
      (if k >= 0 && M * Pow10(k) >= 17976931348623158 * Pow10(292) then InfOf(sg)
       else if k < 0 then NFin((sg as real) * ((M as real) / ((Pow10(-k)) as real)))
       else NFin((sg as real) * ((M * Pow10(k)) as real)))
    else if e == -324 then
      var L := -k;
      (if L >= 2 && M * Pow10(324) <= 247 * Pow10(L - 2) then NFin(0.0)
       else NFin((sg as real) * ((M as real) / ((Pow10(if L > 0 then L else 0)) as real))))
    else if k >= 0 then NFin((sg as real) * ((M * Pow10(k)) as real))
    else NFin((sg as real) * ((M as real) / ((Pow10(-k)) as real)))
}

function {:fuel 16} DecParse(rest: Str, sg: int): Num
{
  var d1 := RunDg(rest, 0);
  var dot := d1 < |rest| && rest[d1] == 46;
  var i0 := if dot then d1 + 1 else d1;
  var d2 := RunDg(rest, i0);
  var i1 := i0 + d2;
  var hasE := i1 < |rest| && (rest[i1] == 101 || rest[i1] == 69);
  var i2 := if hasE then i1 + 1 else i1;
  var negE := hasE && i2 < |rest| && rest[i2] == 45;
  var signedE := hasE && i2 < |rest| && (rest[i2] == 43 || rest[i2] == 45);
  var i3 := if signedE then i2 + 1 else i2;
  var ed := RunDg(rest, i3);
  var i4 := i3 + ed;
  if d1 == 0 && d2 == 0 then NaNN
  else if hasE && ed == 0 then NaNN
  else if i4 != |rest| then NaNN
  else
    var before := DgVal(rest, 0, d1);
    var after := DgVal(rest, i0, d2);
    var M := before * Pow10(d2) + after;
    var expVal := DgVal(rest, i3, ed);
    var k: int := (if negE then -expVal else expVal) - (d2 as int);
    Scaled(M, k, sg)
}

function ParseHexStr(t: Str): Num
  requires |t| >= 2
{
  var n := HexRun(t, 2);
  if n == 0 || 2 + n != |t| then NaNN else NFin((HexDigits(t, 2, n, 16)) as real)
}
function ParseBinStr(t: Str): Num
  requires |t| >= 2
{
  var n := BinRun(t, 2);
  if n == 0 || 2 + n != |t| then NaNN else NFin((BinDigits(t, 2, n)) as real)
}
function ParseOctStr(t: Str): Num
  requires |t| >= 2
{
  var n := OctRun(t, 2);
  if n == 0 || 2 + n != |t| then NaNN else NFin((OctDigits(t, 2, n)) as real)
}

function {:fuel 16} ParseNum(t: Str): Num
{
  if |t| == 0 then NFin(0.0)
  else if |t| >= 2 && t[0] == 48 && (t[1] == 120 || t[1] == 88) then ParseHexStr(t)
  else if |t| >= 2 && t[0] == 48 && (t[1] == 98 || t[1] == 66) then ParseBinStr(t)
  else if |t| >= 2 && t[0] == 48 && (t[1] == 111 || t[1] == 79) then ParseOctStr(t)
  else
    var sg := if t[0] == 45 then -1 else 1;
    var i := if t[0] == 43 || t[0] == 45 then 1 else 0;
    var rest := t[i..];
    if rest == S_INF then InfOf(sg) else DecParse(rest, sg)
}

function {:fuel 16} ToNum(x: Opt): Num
{
  if x.None? then NaNN
  else
    var v := x.v;
    if v == JNull then NFin(0.0)
    else if v.JBool? then (if v.b then NFin(1.0) else NFin(0.0))
    else if v.JNum? then ParseNum(v.t)
    else if v.JStr? then ParseNum(Trim(v.s))
    else if v.JArr? then ParseNum(Trim(StrOf(v)))
    else NaNN
}
function Gnum(x: Opt): Maybe { var n := ToNum(x); if n.NFin? then Yes(n.r) else No }
function Gz(x: Opt): real
{
  var n := ToNum(x);
  if n.NFin? && n.r > 0.0 then n.r else 0.0
}

function R2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }

function NumTextInt(r: real): Str
{
  var w := r.Floor;
  var frac := r - (w as real);
  if frac == 0.0 then SignedText(w)
  else
    var f2 := ((frac * 100.0).Floor) as int;
    SignedText(w) + [46, 48 + f2 / 10, 48 + f2 % 10]
}
function Jnum(r: real): Val
{
  if r > MAXSAFE || r < -MAXSAFE then VStr(NumTextInt(r)) else VNum(r)
}
function JnumM(m: Maybe): Val { if m.Yes? then Jnum(m.r) else VNull }
function JnumOrZero(m: Maybe): Val { if m.Yes? then Jnum(m.r) else Jnum(0.0) }

// ---------- conditions ----------
function {:fuel 16} VerdictOf(s: Str): Str
{
  if s == S_MET then S_PASS else if s == S_NOTMET then S_FAIL else S_UND
}
function CondOf(c: J): CondOut
{
  var idv := Str0(Field(c, F_CONDID));
  var desc := Str0(Field(c, F_DESC));
  var raw := Lower(Str0(Field(c, F_EVID)));
  var verdict := VerdictOf(raw);
  CondOut(
    if |idv| == 0 then VNull else VStr(idv),
    if |desc| == 0 then VNull else VStr(desc),
    if |raw| == 0 then VNull else VStr(raw),
    verdict)
}
function CondsOf(x: Opt): seq<J>
{
  if x.Some? && x.v.JArr? then x.v.a else []
}
function CondOuts(cs: seq<J>): seq<CondOut>
{
  if |cs| == 0 then [] else [CondOf(cs[0])] + CondOuts(cs[1..])
}
function AllPass(cs: seq<CondOut>): bool
{
  if |cs| == 0 then true else (cs[0].verdict == S_PASS && AllPass(cs[1..]))
}
function AnyV(cs: seq<CondOut>, v: Str): bool
{
  if |cs| == 0 then false else (cs[0].verdict == v || AnyV(cs[1..], v))
}
function CondIdText(c: CondOut): Str
{
  if c.id.VStr? then c.id.s else S_UNNAMED
}
function CondExc(cs: seq<CondOut>): seq<Str>
{
  if |cs| == 0 then []
  else
    (if cs[0].id == VNull then [E_CID] else [])
    + (if cs[0].verdict == S_FAIL then [E_BREACH + CondIdText(cs[0])] else [])
    + (if cs[0].verdict == S_UND then [E_ABSENT + CondIdText(cs[0])] else [])
    + CondExc(cs[1..])
}

// ---------- charges ----------
function RowsOf(x: Opt): seq<(Str, Maybe)>
{
  if x.Some? && x.v.JArr? then RowsIn(x.v.a) else []
}
function RowsIn(a: seq<J>): seq<(Str, Maybe)>
{
  if |a| == 0 then []
  else
    var ac := Str0(Field(a[0], F_ROWAC));
    (if |ac| == 0 then [] else [(ac, Gnum(Field(a[0], F_ROWPCT)))]) + RowsIn(a[1..])
}
function MatchCharge(rs: seq<(Str, Maybe)>, ac: Str): Maybe
{
  if |rs| == 0 then No
  else if rs[0].0 == ac then rs[0].1
  else MatchCharge(rs[1..], ac)
}
function IsValidAc(ac: Str): bool
{
  ac == U("payment_stablecoin") || ac == U("btc") || ac == U("eth")
  || ac == U("tokenized_treasury") || ac == U("tokenized_mmf") || ac == U("other")
}

function AcOf(pp: Opt): Str
{
  var acRaw := Str0(FieldOpt(pp, F_AC));
  if IsValidAc(acRaw) then acRaw else (if |acRaw| == 0 then S_UNSTATED else acRaw)
}
function AppChargeOf(pp: Opt): Val
{
  var m := MatchCharge(RowsOf(FieldOpt(pp, F_CT)), AcOf(pp));
  if m.Yes? then Jnum(R2(Gz(FieldOpt(pp, F_PS)) * (m.r / 100.0))) else VNull
}
function RevChargeOf(pp: Opt): Val
{
  var m := Gnum(FieldOpt(pp, F_RCP));
  if m.Yes? then Jnum(R2(Gz(FieldOpt(pp, F_PS)) * (m.r / 100.0))) else VNull
}
function DeltaRealOf(pp: Opt): Maybe
{
  var m := MatchCharge(RowsOf(FieldOpt(pp, F_CT)), AcOf(pp));
  var q := Gnum(FieldOpt(pp, F_RCP));
  var pos := Gz(FieldOpt(pp, F_PS));
  if m.Yes? && q.Yes? then Yes(R2(R2(pos * (q.r / 100.0)) - R2(pos * (m.r / 100.0)))) else No
}
function DeltaOf(pp: Opt): Val { JnumM(DeltaRealOf(pp)) }
function EligLostOf(pp: Opt): bool
{
  var r := FieldOpt(pp, F_REV);
  (r == Some(JBool(true)) || r == Some(JBool(false))) && r != Some(JBool(true))
}
function MaterialOf(pp: Opt): bool
{
  var d := DeltaRealOf(pp);
  (d.Yes? && d.r > 0.0) || EligLostOf(pp)
}
function StaleOf(pp: Opt): bool
{
  var a := Str0(FieldOpt(pp, F_RELVER));
  var b := Str0(FieldOf(FieldOpt(pp, F_CSET), F_CSVER));
  |a| > 0 && |b| > 0 && a != b
}
function ExcsOf(pp: Opt): seq<Str>
{
  var reliefRaw := Str0(FieldOpt(pp, F_RELIEF));
  var relverRaw := Str0(FieldOpt(pp, F_RELVER));
  var cset := FieldOpt(pp, F_CSET);
  var csverRaw := Str0(FieldOf(cset, F_CSVER));
  var conds := CondOuts(CondsOf(FieldOf(cset, F_CONDS)));
  var acRaw := Str0(FieldOpt(pp, F_AC));
  var ips := FieldOpt(pp, F_IPS);
  var ipd := ips == Some(JBool(true)) || ips == Some(JBool(false));
  var dv := Gnum(FieldOpt(pp, F_DV));
  var dh := Gnum(FieldOpt(pp, F_DH));
  var cadence := Str0(FieldOpt(pp, F_CAD));
  var lrr := Str0(FieldOpt(pp, F_LRR));
  var pos := Gz(FieldOpt(pp, F_PS));
  var rows := RowsOf(FieldOpt(pp, F_CT));
  var matched := MatchCharge(rows, AcOf(pp));
  var rcp := Gnum(FieldOpt(pp, F_RCP));
  var rev := FieldOpt(pp, F_REV);
  var revD := rev == Some(JBool(true)) || rev == Some(JBool(false));
  var stale := StaleOf(pp);
  (if |reliefRaw| == 0 then [E_REGIME] else [])
  + (if |relverRaw| == 0 then [E_RELVER] else [])
  + (if |csverRaw| == 0 then [E_CSVER] else [])
  + (if |conds| == 0 then [E_CEMPTY] else [])
  + CondExc(conds)
  + (if !IsValidAc(acRaw) then [E_AC] else [])
  + (if !ipd then [E_IPS] else [])
  + (if dv.No? || dv.r <= 0.0 then [E_DV] else [])
  + (if dh.No? then [E_DH] else [])
  + (if |cadence| == 0 then [E_CAD] else [])
  + (if |lrr| == 0 then [E_LRR] else [])
  + (if pos <= 0.0 then [E_PS] else [])
  + (if |rows| == 0 then [E_CTEMPTY] else [])
  + (if matched.No? then [E_CTNOMATCH] else [])
  + (if rcp.No? then [E_RCP] else [])
  + (if !revD then [E_REV] else [])
  + (if stale then [E_STALE] else [])
}

function Compute(pp: Opt): Out
{
  var cset := FieldOpt(pp, F_CSET);
  var conds := CondOuts(CondsOf(FieldOf(cset, F_CONDS)));
  var rows := RowsOf(FieldOpt(pp, F_CT));
  var ips := FieldOpt(pp, F_IPS);
  var rev := FieldOpt(pp, F_REV);
  Out(
    StrOrNull(FieldOpt(pp, F_RELIEF)),
    StrOrNull(FieldOpt(pp, F_RELVER)),
    StrOrNull(FieldOf(cset, F_CSVER)),
    conds, |conds|,
    |conds| > 0 && AllPass(conds),
    AnyV(conds, S_FAIL),
    AnyV(conds, S_UND),
    AcOf(pp),
    IsValidAc(Str0(FieldOpt(pp, F_AC))),
    ips == Some(JBool(true)),
    ips == Some(JBool(true)) || ips == Some(JBool(false)),
    JnumOrZero(Gnum(FieldOpt(pp, F_DV))),
    JnumOrZero(Gnum(FieldOpt(pp, F_DH))),
    StrOrNull(FieldOpt(pp, F_CAD)),
    StrOrNull(FieldOpt(pp, F_LRR)),
    Jnum(Gz(FieldOpt(pp, F_PS))),
    JnumM(MatchCharge(rows, AcOf(pp))),
    AppChargeOf(pp),
    JnumM(Gnum(FieldOpt(pp, F_RCP))),
    RevChargeOf(pp),
    DeltaOf(pp),
    rev == Some(JBool(true)) || rev == Some(JBool(false)),
    rev == Some(JBool(true)),
    EligLostOf(pp),
    MaterialOf(pp),
    StaleOf(pp),
    StrOrNull(FieldOpt(pp, F_ASOF)),
    ExcsOf(pp))
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.reliefRegime == StrOrNull(FieldOpt(pp, F_RELIEF))
  ensures o.reliedOnVersion == StrOrNull(FieldOpt(pp, F_RELVER))
  ensures o.conditionSetVersion == StrOrNull(FieldOf(FieldOpt(pp, F_CSET), F_CSVER))
  ensures o.conditions == CondOuts(CondsOf(FieldOf(FieldOpt(pp, F_CSET), F_CONDS)))
  ensures o.conditionCount == |CondOuts(CondsOf(FieldOf(FieldOpt(pp, F_CSET), F_CONDS)))|
  ensures o.allConditionsMet == (|o.conditions| > 0 && AllPass(o.conditions))
  ensures o.anyBreach == AnyV(o.conditions, S_FAIL)
  ensures o.anyUndecidable == AnyV(o.conditions, S_UND)
  ensures o.assetClass == AcOf(pp)
  ensures o.assetClassValid == IsValidAc(Str0(FieldOpt(pp, F_AC)))
  ensures o.issuerPermittedStatus == (FieldOpt(pp, F_IPS) == Some(JBool(true)))
  ensures o.issuerPermittedStatusDeclared == (FieldOpt(pp, F_IPS) == Some(JBool(true)) || FieldOpt(pp, F_IPS) == Some(JBool(false)))
  ensures o.declaredValuation == JnumOrZero(Gnum(FieldOpt(pp, F_DV)))
  ensures o.declaredHaircutPct == JnumOrZero(Gnum(FieldOpt(pp, F_DH)))
  ensures o.declaredReportingCadence == StrOrNull(FieldOpt(pp, F_CAD))
  ensures o.lastReportRef == StrOrNull(FieldOpt(pp, F_LRR))
  ensures o.positionSize == Jnum(Gz(FieldOpt(pp, F_PS)))
  ensures o.applicableChargePct == JnumM(MatchCharge(RowsOf(FieldOpt(pp, F_CT)), AcOf(pp)))
  ensures o.applicableCapitalCharge == AppChargeOf(pp)
  ensures o.revocationChargePct == JnumM(Gnum(FieldOpt(pp, F_RCP)))
  ensures o.revocationCapitalCharge == RevChargeOf(pp)
  ensures o.revocationCapitalDelta == DeltaOf(pp)
  ensures o.revocationEligibleDeclared == (FieldOpt(pp, F_REV) == Some(JBool(true)) || FieldOpt(pp, F_REV) == Some(JBool(false)))
  ensures o.revocationEligible == (FieldOpt(pp, F_REV) == Some(JBool(true)))
  ensures o.eligibilityLost == EligLostOf(pp)
  ensures o.revocationExposureMaterial == MaterialOf(pp)
  ensures o.versionStale == StaleOf(pp)
  ensures o.asOf == StrOrNull(FieldOpt(pp, F_ASOF))
  ensures o.exceptions == ExcsOf(pp)
  ensures o.positionSize.VNum? <==> Gz(FieldOpt(pp, F_PS)) <= 9007199254740991.0
{
  hide *;
  reveal Compute, Jnum, Gz, MAXSAFE;
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.reliefRegime == StrOrNull(FieldOpt(pp, F_RELIEF));
  assert o.reliedOnVersion == StrOrNull(FieldOpt(pp, F_RELVER));
  assert o.conditionSetVersion == StrOrNull(FieldOf(FieldOpt(pp, F_CSET), F_CSVER));
  assert o.conditions == CondOuts(CondsOf(FieldOf(FieldOpt(pp, F_CSET), F_CONDS)));
  assert o.conditionCount == |CondOuts(CondsOf(FieldOf(FieldOpt(pp, F_CSET), F_CONDS)))|
  ;
  assert o.allConditionsMet == (|o.conditions| > 0 && AllPass(o.conditions));
  assert o.anyBreach == AnyV(o.conditions, S_FAIL);
  assert o.anyUndecidable == AnyV(o.conditions, S_UND);
  assert o.assetClass == AcOf(pp);
  assert o.assetClassValid == IsValidAc(Str0(FieldOpt(pp, F_AC)));
  assert o.issuerPermittedStatus == (FieldOpt(pp, F_IPS) == Some(JBool(true)));
  assert o.issuerPermittedStatusDeclared == (FieldOpt(pp, F_IPS) == Some(JBool(true)) || FieldOpt(pp, F_IPS) == Some(JBool(false)));
  assert o.declaredValuation == JnumOrZero(Gnum(FieldOpt(pp, F_DV)));
  assert o.declaredHaircutPct == JnumOrZero(Gnum(FieldOpt(pp, F_DH)));
  assert o.declaredReportingCadence == StrOrNull(FieldOpt(pp, F_CAD));
  assert o.lastReportRef == StrOrNull(FieldOpt(pp, F_LRR));
  assert o.positionSize == Jnum(Gz(FieldOpt(pp, F_PS)));
  assert o.applicableChargePct == JnumM(MatchCharge(RowsOf(FieldOpt(pp, F_CT)), AcOf(pp)));
  assert o.applicableCapitalCharge == AppChargeOf(pp);
  assert o.revocationChargePct == JnumM(Gnum(FieldOpt(pp, F_RCP)));
  assert o.revocationCapitalCharge == RevChargeOf(pp);
  assert o.revocationCapitalDelta == DeltaOf(pp);
  assert o.revocationEligibleDeclared == (FieldOpt(pp, F_REV) == Some(JBool(true)) || FieldOpt(pp, F_REV) == Some(JBool(false)));
  assert o.revocationEligible == (FieldOpt(pp, F_REV) == Some(JBool(true)));
  assert o.eligibilityLost == EligLostOf(pp);
  assert o.revocationExposureMaterial == MaterialOf(pp);
  assert o.versionStale == StaleOf(pp);
  assert o.asOf == StrOrNull(FieldOpt(pp, F_ASOF));
  assert o.exceptions == ExcsOf(pp);
  assert o.positionSize.VNum? <==> Gz(FieldOpt(pp, F_PS)) <= 9007199254740991.0;
}

lemma WitnessVerdict()
  ensures VerdictOf(S_MET) == S_PASS && VerdictOf(S_NOTMET) == S_FAIL && VerdictOf(S_UNDEC) == S_UND
{
}

lemma WitnessTrim()
  ensures Trim([160, 32, 120, 32, 9]) == [120]
{
}

lemma WitnessRound()
  ensures R2(1.005) == 1.01 && R2(2.675) == 2.68 && R2(-0.005) == 0.0
{
}

lemma WitnessParse()
  ensures ToNum(Some(JStr([48, 120, 49, 48]))) == NFin(16.0)
  ensures ToNum(Some(JArr([JNum([53])]))) == NFin(5.0)
  ensures ToNum(Some(JStr([73, 110, 102, 105, 110, 105, 116, 121]))) == NInfP
  ensures ToNum(Some(JStr([160]))) == NFin(0.0)
  ensures ToNum(None) == NaNN
{
}

lemma WitnessScaled()
  ensures Scaled(1, 400, 1) == NInfP
  ensures Scaled(1, 3, 1) == NFin(1000.0)
  ensures Scaled(1, -7, 1) == NFin(0.0000001)
{
}

lemma RuleOverflow()
  ensures ToNum(Some(JStr([49, 101, 51, 48, 57]))) == NInfP
{
}

lemma RuleExponentSign()
  ensures ToNum(Some(JStr([49, 101, 45, 52, 48, 48]))) == NFin(0.0)
{
}

lemma RuleLowerEvidence()
  ensures Lower(U("MET")) == U("met") && VerdictOf(Lower(U("MET"))) == S_PASS
{
}

lemma RuleEmptyRowDropped()
  ensures RowsOf(Some(JArr([JObj([])]))) == []
{
}

lemma RuleFirstMatch()
  ensures MatchCharge([(U("btc"), Yes(10.0)), (U("btc"), Yes(20.0))], U("btc")) == Yes(10.0)
{
}

lemma RuleEligibilityLost()
  ensures EligLostOf(Some(JObj([(F_REV, JBool(true))]))) == false
  ensures EligLostOf(Some(JObj([(F_REV, JBool(false))]))) == true
{
}

lemma RuleJnumMNull()
  ensures JnumM(No) == VNull
{
}

lemma WitnessNotLost()
  ensures !Compute(Some(PP_REV_TRUE)).eligibilityLost
{
}

lemma RuleStaleVersion(pp: Opt)
  ensures (FieldOpt(pp, F_RELVER) == Some(JStr([118, 49])) && FieldOf(FieldOpt(pp, F_CSET), F_CSVER) == Some(JStr([118, 50]))) ==> Compute(pp).versionStale
{
}

lemma WitnessChargeNotNumber()
  ensures Compute(Some(PP_RCP_ABC)).revocationChargePct == VNull
{
}

lemma WitnessValuationTooLarge()
  ensures Compute(Some(PP_DV_1E309)).declaredValuation == VNum(0.0)
{
}

lemma WitnessChargeTiny()
  ensures Compute(Some(PP_RCP_1EM400)).revocationChargePct == VNum(0.0)
{
}
