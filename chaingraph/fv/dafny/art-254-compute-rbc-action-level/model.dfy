// Dafny model of compute() for art-254-compute-rbc-action-level.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Numbers are exact reals: each input number is a double and the driver passes its exact value. The kernel's
// arithmetic is in doubles; the model does the same steps in exact arithmetic (see the notes on rounding). A result too large
// for a double is an infinity, as in the kernel.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MReal = NoReal | AReal(r: real)
datatype MInt = NoInt | AnInt(n: int)
datatype Level = Level(code: seq<int>, lbl: seq<int>, pct: MInt, desc: seq<int>)
datatype Out = Out(code: seq<int>, lbl: seq<int>, desc: seq<int>, rbc: Num, tac: real, acl: real, threshold: MInt, headroom: Num,
                   triggered: bool, applicable: bool, prior: MReal, two: MReal, itype: seq<int>, refs: seq<Level>,
                   tver: seq<int>, tsrc: seq<int>, basis: seq<int>, pii: seq<int>, nla: seq<int>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is in the BMP).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Lookup(ps[1..], key)
}
// p = params || {}; p.x on anything that is not an object is undefined.
function Field(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then Lookup(pp.v.o, key) else None }

// Number() of a value: Number(undefined) is NaN. A value read from text is the double JavaScript reads: at or beyond
// 2^1024 - 2^970 in size it is an infinity, and below 2^-1022 in size it is on the grid of multiples of 2^-1074 (nearest,
// even on a tie), so that 2^-1075 and less in size read as 0. Above 2^-1022 the double is within 2^-53 of the exact value.
const BIG: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0
const GRID: real := 202402253307310618352495346718917307049556649764142118356901358027430339567995346891960383701437124495187077864316811911389808737385793476867013399940738509921517424276566361364466907742093216341239767678472745068562007483424692698618103355649159556340810056512358769552333414615230502532186327508646006263307707741093494784.0
const SMALL: real := 1.0 / 44942328371557897693232629769725618340449424473557664318357520289433168951375240783177119330601884005280028469967848339414697442203604155623211857659868531094441973356216371319075554900311523529863270738021251442209537670585615720368478277635206809290837627671146574559986811484619929076208839082406056034304.0
function Round(y: real): int { (y + 0.5).Floor }
function OnGrid(r: real): real {
  var y := r * GRID;
  var n := Round(y);
  (if n as real - y == 0.5 && n % 2 != 0 then n - 1 else n) as real / GRID
}
function Clamp(n: Num): Num {
  match n
  case Fin(r) => if r >= BIG then PInf else if r <= -BIG then NInf else if -SMALL < r < SMALL then Fin(OnGrid(r)) else n
  case other => other
}
function NumberOf(x: Opt): Num { if x.None? then NaN else Clamp(ToNumber(x.v)) }
// _finite(v, def): the number when finite, else the default.
function FinOf(x: Opt): MReal { var n := NumberOf(x); if n.Fin? then AReal(n.r) else NoReal }
function Or0(m: MReal): real { if m.AReal? then m.r else 0.0 }

// Math.round(y) / 100 for y = v * 100: floor(y + 1/2) / 100, and an infinity when y is too large for a double.
opaque function Round2(y: real): Num { if y >= BIG then PInf else if y <= -BIG then NInf else Fin(Round(y) as real / 100.0) }

const M_CODE: seq<int> := U("MANDATORY_CONTROL")
const A_CODE: seq<int> := U("AUTHORIZED_CONTROL")
const R_CODE: seq<int> := U("REGULATORY_ACTION")
const C_CODE: seq<int> := U("COMPANY_ACTION")
const N_CODE: seq<int> := U("NO_ACTION")
const M_LABEL: seq<int> := U("Mandatory Control Level")
const A_LABEL: seq<int> := U("Authorized Control Level")
const R_LABEL: seq<int> := U("Regulatory Action Level")
const C_LABEL: seq<int> := U("Company Action Level")
const N_LABEL: seq<int> := U("No Action Level")
const M_DESC: seq<int> := U("Regulatory takeover authority. State must take action to protect policyholders.")
const A_DESC: seq<int> := U("State authorized but not required to take control.")
const R_DESC: seq<int> := U("Detailed corrective action plan required; state can examine and require corrective action.")
const R_DESC_TABLE: seq<int> := U("Detailed corrective action plan required; state can examine/require action.")
const C_DESC: seq<int> := U("Company must file RBC plan with comprehensive corrective strategy.")
const N_DESC: seq<int> := U("Above 200% ACL \U{2014} no NAIC regulatory action required.")
const N_DESC_TABLE: seq<int> := U("Above 200% ACL \U{2014} no regulatory action required.")
const REFS: seq<Level> := [Level(M_CODE, M_LABEL, AnInt(70), M_DESC), Level(A_CODE, A_LABEL, AnInt(100), A_DESC),
  Level(R_CODE, R_LABEL, AnInt(150), R_DESC_TABLE), Level(C_CODE, C_LABEL, AnInt(200), C_DESC), Level(N_CODE, N_LABEL, NoInt, N_DESC_TABLE)]
const TVER: seq<int> := U("NAIC-RBC-ACTION-LEVELS-2024")
const TSRC: seq<int> := U("NAIC RBC Instructions (2024 edition): Life RBC (LR023), P&C RBC (Exhibit 1), Health RBC (HR-1). NAIC Model Laws: Life Insurance RBC Model Law #312, P&C RBC Model Law #315, Health RBC Model Law #315H.")
const BASIS: seq<int> := U("NAIC RBC Model Laws #312 (life), #315 (P&C), #315H (health). Action levels: Company Action (200% ACL), Regulatory Action (150%), Authorized Control (100%), Mandatory Control (70%). TAC/ACL calculation follows the applicable NAIC RBC formula for the insurer type.")
const PII: seq<int> := U("ZERO PII: capital totals and RBC formula components only. No policyholder, premium, or personal data enters this kernel.")
const NLA: seq<int> := U("Not legal or actuarial advice. RBC calculations require review by a qualified actuary and the applicable state insurance department. NAIC RBC Ratio is not the sole indicator of insurer solvency.")

// The descending walk of thresholds that decides the result (the loop before it is overwritten in full).
function LevelOf(rbc: Num): nat {
  match rbc
  case Fin(r) => if r < 70.0 then 0 else if r < 100.0 then 1 else if r < 150.0 then 2 else if r < 200.0 then 3 else 4
  case NInf => 0
  case _ => 4
}
const CODES: seq<seq<int>> := [M_CODE, A_CODE, R_CODE, C_CODE, N_CODE]
const LABELS: seq<seq<int>> := [M_LABEL, A_LABEL, R_LABEL, C_LABEL, N_LABEL]
const DESCS: seq<seq<int>> := [M_DESC, A_DESC, R_DESC, C_DESC, N_DESC]
const THRESH: seq<MInt> := [AnInt(70), AnInt(100), AnInt(150), AnInt(200), NoInt]
// The level's floor that the headroom is measured from (200 for no action).
const BASES: seq<int> := [0, 70, 100, 150, 200]

function TypeOf(x: Opt): seq<int> {
  if x == Some(JStr(U("life"))) || x == Some(JStr(U("pc"))) || x == Some(JStr(U("health"))) then x.v.s else U("pc")
}

opaque function Compute(pp: Opt): Out {
  var tac := Or0(FinOf(Field(pp, U("total_adjusted_capital"))));
  var acl := Or0(FinOf(Field(pp, U("authorized_control_level"))));
  var prior := FinOf(Field(pp, U("prior_year_rbc_ratio")));
  var two := FinOf(Field(pp, U("two_year_rbc_ratio")));
  var rbc := if acl > 0.0 then Round2((tac / acl) * 100.0 * 100.0) else Fin(0.0);
  var lv := LevelOf(rbc);
  var applicable := prior.AReal? && two.AReal?;
  var drop2ok := match rbc case Fin(r) => applicable && prior.r - r >= 10.0 && r < 250.0 case NInf => true case _ => false;
  var triggered := applicable && two.r - prior.r >= 10.0 && drop2ok;
  var headroom := match rbc case Fin(r) => Round2((r - BASES[lv] as real) * 100.0) case _ => rbc;
  Out(CODES[lv], LABELS[lv], DESCS[lv], rbc, tac, acl, THRESH[lv], headroom, triggered, applicable, prior, two,
      TypeOf(Field(pp, U("insurer_type"))), REFS, TVER, TSRC, BASIS, PII, NLA)
}

// ---- Rounding lemmas ----
lemma Round2Prop(y: real) requires -BIG < y < BIG ensures Round2(y).Fin? && SIsInt(Round2(y).r * 100.0) && Round2(y).r * 100.0 - y <= 0.5 && y - Round2(y).r * 100.0 < 0.5 {
  reveal Round2(), SIsInt();
  var n := Round(y);
  assert Round2(y).r * 100.0 == n as real;
  assert n as real <= y + 0.5 < n as real + 1.0;
  assert (n as real).Floor == n;
}
lemma HeadroomExact(r: real, b: int) requires SIsInt(r * 100.0)
  ensures var h := (r - b as real) * 100.0; Round2(h) == (if h >= BIG then PInf else if h <= -BIG then NInf else Fin(r - b as real))
{
  reveal Round2(), SIsInt();
  var k := (r * 100.0).Floor;
  assert r * 100.0 == k as real;
  var h := (r - b as real) * 100.0;
  assert h == (k - 100 * b) as real;
  assert Round(h) == k - 100 * b;
}

// ---- Bridges between the model and the specification ----
lemma FindEq(ps: seq<(seq<int>, J)>, key: seq<int>) ensures SFind(ps, key) == Lookup(ps, key) decreases |ps| { reveal SFind(); if |ps| > 0 { FindEq(ps[1..], key); } }
lemma FieldEq(pp: Opt, key: seq<int>) ensures SF(pp, key) == Field(pp, key) { reveal SF(); if pp.Some? && pp.v.JObj? { FindEq(pp.v.o, key); } }
lemma GridEq(r: real) ensures SGrid(r) == OnGrid(r) {
  reveal SGrid();
  var y := r * GRID;
  var k := y.Floor;
  var n := Round(y);
  if y - k as real < 0.5 { assert n == k; } else if y - k as real > 0.5 { assert n == k + 1; } else { assert n == k + 1; assert n as real - y == 0.5; }
}
lemma NumEq(x: Opt) ensures SNumber(x) == NumberOf(x) {
  reveal SNumber();
  if x.Some? { var n := ToNumber(x.v); if n.Fin? { GridEq(n.r); } }
}
lemma FinEq(pp: Opt, key: seq<int>) ensures SFin(pp, key) == FinOf(Field(pp, key)) && SOr0(pp, key) == Or0(FinOf(Field(pp, key))) {
  reveal SFin(), SOr0();
  FieldEq(pp, key);
  NumEq(Field(pp, key));
}

lemma Facts(pp: Opt)
  ensures var o := Compute(pp); o.tac == Or0(FinOf(Field(pp, U("total_adjusted_capital")))) && o.acl == Or0(FinOf(Field(pp, U("authorized_control_level"))))
  ensures var o := Compute(pp); o.prior == FinOf(Field(pp, U("prior_year_rbc_ratio"))) && o.two == FinOf(Field(pp, U("two_year_rbc_ratio")))
  ensures var o := Compute(pp); o.itype == TypeOf(Field(pp, U("insurer_type")))
  ensures var o := Compute(pp); o.rbc == (if o.acl > 0.0 then Round2((o.tac / o.acl) * 100.0 * 100.0) else Fin(0.0))
  ensures var o := Compute(pp); var lv := LevelOf(o.rbc); o.code == CODES[lv] && o.lbl == LABELS[lv] && o.desc == DESCS[lv] && o.threshold == THRESH[lv]
  ensures var o := Compute(pp); o.headroom == (match o.rbc case Fin(r) => Round2((r - BASES[LevelOf(o.rbc)] as real) * 100.0) case _ => o.rbc)
  ensures var o := Compute(pp); (o.applicable <==> o.prior.AReal? && o.two.AReal?) && (o.triggered <==> o.prior.AReal? && o.two.AReal? && o.two.r - o.prior.r >= 10.0 && (o.rbc == NInf || (o.rbc.Fin? && o.prior.r - o.rbc.r >= 10.0 && o.rbc.r < 250.0)))
  ensures var o := Compute(pp); o.refs == REFS && o.tver == TVER && o.tsrc == TSRC && o.basis == BASIS && o.pii == PII && o.nla == NLA
{
  reveal Compute();
}
lemma RbcFin(pp: Opt) ensures var o := Compute(pp); o.rbc.Fin? ==> SIsInt(o.rbc.r * 100.0) {
  Facts(pp);
  var o := Compute(pp);
  if o.acl > 0.0 { var y := (o.tac / o.acl) * 100.0 * 100.0; if -BIG < y < BIG { Round2Prop(y); } else { reveal Round2(); } } else { reveal SIsInt(); assert 0.0 * 100.0 == 0.0; }
}
lemma Fact0(pp: Opt)
  ensures var o := Compute(pp); o.tac == SOr0(pp, U("total_adjusted_capital")) && o.acl == SOr0(pp, U("authorized_control_level")) && o.prior == SFin(pp, U("prior_year_rbc_ratio")) && o.two == SFin(pp, U("two_year_rbc_ratio"))
{ Facts(pp); FinEq(pp, U("total_adjusted_capital")); FinEq(pp, U("authorized_control_level")); FinEq(pp, U("prior_year_rbc_ratio")); FinEq(pp, U("two_year_rbc_ratio")); }
lemma Fact1(pp: Opt)
  ensures var o := Compute(pp); o.itype == (if SF(pp, U("insurer_type")) in [Some(JStr(U("life"))), Some(JStr(U("pc"))), Some(JStr(U("health")))] then SF(pp, U("insurer_type")).v.s else U("pc"))
{ Facts(pp); FieldEq(pp, U("insurer_type")); }
lemma Fact2(pp: Opt)
  ensures var o := Compute(pp); o.acl <= 0.0 ==> o.rbc == Fin(0.0)
{ Facts(pp);  }
lemma Fact3(pp: Opt)
  ensures var o := Compute(pp); o.acl > 0.0 ==> var y := o.tac / o.acl * 10000.0; (y >= SBIG ==> o.rbc == PInf) && (y <= -SBIG ==> o.rbc == NInf) && (-SBIG < y < SBIG ==> o.rbc.Fin? && SIsInt(o.rbc.r * 100.0) && o.rbc.r * 100.0 - y <= 0.5 && y - o.rbc.r * 100.0 < 0.5)
{ Facts(pp); var o := Compute(pp); if o.acl > 0.0 { var y := (o.tac / o.acl) * 100.0 * 100.0; assert y == o.tac / o.acl * 10000.0; if -BIG < y < BIG { Round2Prop(y); } else { reveal Round2(); } } }
lemma Fact4(pp: Opt)
  ensures var o := Compute(pp); (o.code == U("MANDATORY_CONTROL") <==> SBelow(o.rbc, 70.0)) && (o.code == U("AUTHORIZED_CONTROL") <==> !SBelow(o.rbc, 70.0) && SBelow(o.rbc, 100.0)) && (o.code == U("REGULATORY_ACTION") <==> !SBelow(o.rbc, 100.0) && SBelow(o.rbc, 150.0)) && (o.code == U("COMPANY_ACTION") <==> !SBelow(o.rbc, 150.0) && SBelow(o.rbc, 200.0)) && (o.code == U("NO_ACTION") <==> !SBelow(o.rbc, 200.0))
{ Facts(pp); SCodesDistinct(); reveal SBelow(); }
lemma Fact5(pp: Opt)
  ensures var o := Compute(pp); (o.threshold.NoInt? <==> !SBelow(o.rbc, 200.0)) && (o.threshold.AnInt? ==> o.threshold.n in {70, 100, 150, 200} && SBelow(o.rbc, o.threshold.n as real) && (SBelow(o.rbc, 70.0) ==> o.threshold.n <= 70) && (SBelow(o.rbc, 100.0) ==> o.threshold.n <= 100) && (SBelow(o.rbc, 150.0) ==> o.threshold.n <= 150))
{ Facts(pp); reveal SBelow(); }
lemma Fact6(pp: Opt)
  ensures var o := Compute(pp); (o.code == U("MANDATORY_CONTROL") ==> o.lbl == U("Mandatory Control Level") && o.desc == SDESC_M()) && (o.code == U("AUTHORIZED_CONTROL") ==> o.lbl == U("Authorized Control Level") && o.desc == SDESC_A()) && (o.code == U("REGULATORY_ACTION") ==> o.lbl == U("Regulatory Action Level") && o.desc == SDESC_R()) && (o.code == U("COMPANY_ACTION") ==> o.lbl == U("Company Action Level") && o.desc == SDESC_C()) && (o.code == U("NO_ACTION") ==> o.lbl == U("No Action Level") && o.desc == SDESC_N())
{ Facts(pp); SCodesDistinct(); reveal SDESC_M(), SDESC_A(), SDESC_R(), SDESC_C(), SDESC_N(); }
lemma Fact7(pp: Opt)
  ensures var o := Compute(pp); (!o.rbc.Fin? ==> o.headroom == o.rbc) && (o.rbc.Fin? ==> var b := (if o.rbc.r < 70.0 then 0.0 else if o.rbc.r < 100.0 then 70.0 else if o.rbc.r < 150.0 then 100.0 else if o.rbc.r < 200.0 then 150.0 else 200.0); var h := (o.rbc.r - b) * 100.0; (h >= SBIG ==> o.headroom == PInf) && (h <= -SBIG ==> o.headroom == NInf) && (-SBIG < h < SBIG ==> o.headroom == Fin(o.rbc.r - b)))
{ Facts(pp); RbcFin(pp); var o := Compute(pp); if o.rbc.Fin? { HeadroomExact(o.rbc.r, BASES[LevelOf(o.rbc)]); } }
lemma Fact8(pp: Opt)
  ensures var o := Compute(pp); o.applicable <==> o.prior.AReal? && o.two.AReal?
{ Facts(pp);  }
lemma Fact9(pp: Opt)
  ensures var o := Compute(pp); o.triggered <==> o.prior.AReal? && o.two.AReal? && o.two.r - o.prior.r >= 10.0 && (o.rbc == NInf || (o.rbc.Fin? && o.prior.r - o.rbc.r >= 10.0 && o.rbc.r < 250.0))
{ Facts(pp);  }
lemma Fact10(pp: Opt)
  ensures var o := Compute(pp); o.refs == SREFS() && o.tver == U("NAIC-RBC-ACTION-LEVELS-2024") && o.tsrc == TSRC && o.basis == BASIS && o.pii == PII && o.nla == NLA
{ Facts(pp); reveal SREFS(), SDESC_M(), SDESC_A(), SDESC_C(); }

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.tac == SOr0(pp, U("total_adjusted_capital")) && o.acl == SOr0(pp, U("authorized_control_level")) && o.prior == SFin(pp, U("prior_year_rbc_ratio")) && o.two == SFin(pp, U("two_year_rbc_ratio"))
  ensures o.itype == (if SF(pp, U("insurer_type")) in [Some(JStr(U("life"))), Some(JStr(U("pc"))), Some(JStr(U("health")))] then SF(pp, U("insurer_type")).v.s else U("pc"))
  ensures o.acl <= 0.0 ==> o.rbc == Fin(0.0)
  ensures o.acl > 0.0 ==> var y := o.tac / o.acl * 10000.0; (y >= SBIG ==> o.rbc == PInf) && (y <= -SBIG ==> o.rbc == NInf) && (-SBIG < y < SBIG ==> o.rbc.Fin? && SIsInt(o.rbc.r * 100.0) && o.rbc.r * 100.0 - y <= 0.5 && y - o.rbc.r * 100.0 < 0.5)
  ensures (o.code == U("MANDATORY_CONTROL") <==> SBelow(o.rbc, 70.0)) && (o.code == U("AUTHORIZED_CONTROL") <==> !SBelow(o.rbc, 70.0) && SBelow(o.rbc, 100.0)) && (o.code == U("REGULATORY_ACTION") <==> !SBelow(o.rbc, 100.0) && SBelow(o.rbc, 150.0)) && (o.code == U("COMPANY_ACTION") <==> !SBelow(o.rbc, 150.0) && SBelow(o.rbc, 200.0)) && (o.code == U("NO_ACTION") <==> !SBelow(o.rbc, 200.0))
  ensures (o.threshold.NoInt? <==> !SBelow(o.rbc, 200.0)) && (o.threshold.AnInt? ==> o.threshold.n in {70, 100, 150, 200} && SBelow(o.rbc, o.threshold.n as real) && (SBelow(o.rbc, 70.0) ==> o.threshold.n <= 70) && (SBelow(o.rbc, 100.0) ==> o.threshold.n <= 100) && (SBelow(o.rbc, 150.0) ==> o.threshold.n <= 150))
  ensures (o.code == U("MANDATORY_CONTROL") ==> o.lbl == U("Mandatory Control Level") && o.desc == SDESC_M()) && (o.code == U("AUTHORIZED_CONTROL") ==> o.lbl == U("Authorized Control Level") && o.desc == SDESC_A()) && (o.code == U("REGULATORY_ACTION") ==> o.lbl == U("Regulatory Action Level") && o.desc == SDESC_R()) && (o.code == U("COMPANY_ACTION") ==> o.lbl == U("Company Action Level") && o.desc == SDESC_C()) && (o.code == U("NO_ACTION") ==> o.lbl == U("No Action Level") && o.desc == SDESC_N())
  ensures (!o.rbc.Fin? ==> o.headroom == o.rbc) && (o.rbc.Fin? ==> var b := (if o.rbc.r < 70.0 then 0.0 else if o.rbc.r < 100.0 then 70.0 else if o.rbc.r < 150.0 then 100.0 else if o.rbc.r < 200.0 then 150.0 else 200.0); var h := (o.rbc.r - b) * 100.0; (h >= SBIG ==> o.headroom == PInf) && (h <= -SBIG ==> o.headroom == NInf) && (-SBIG < h < SBIG ==> o.headroom == Fin(o.rbc.r - b)))
  ensures o.applicable <==> o.prior.AReal? && o.two.AReal?
  ensures o.triggered <==> o.prior.AReal? && o.two.AReal? && o.two.r - o.prior.r >= 10.0 && (o.rbc == NInf || (o.rbc.Fin? && o.prior.r - o.rbc.r >= 10.0 && o.rbc.r < 250.0))
  ensures o.refs == SREFS() && o.tver == U("NAIC-RBC-ACTION-LEVELS-2024") && o.tsrc == TSRC && o.basis == BASIS && o.pii == PII && o.nla == NLA
{
  Fact0(pp);
  Fact1(pp);
  Fact2(pp);
  Fact3(pp);
  Fact4(pp);
  Fact5(pp);
  Fact6(pp);
  Fact7(pp);
  Fact8(pp);
  Fact9(pp);
  Fact10(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.tac == SOr0(pp, U("total_adjusted_capital")) && o.acl == SOr0(pp, U("authorized_control_level")) && o.prior == SFin(pp, U("prior_year_rbc_ratio")) && o.two == SFin(pp, U("two_year_rbc_ratio"));
  assert o.itype == (if SF(pp, U("insurer_type")) in [Some(JStr(U("life"))), Some(JStr(U("pc"))), Some(JStr(U("health")))] then SF(pp, U("insurer_type")).v.s else U("pc"));
  assert o.acl <= 0.0 ==> o.rbc == Fin(0.0);
  assert o.acl > 0.0 ==> var y := o.tac / o.acl * 10000.0; (y >= SBIG ==> o.rbc == PInf) && (y <= -SBIG ==> o.rbc == NInf) && (-SBIG < y < SBIG ==> o.rbc.Fin? && SIsInt(o.rbc.r * 100.0) && o.rbc.r * 100.0 - y <= 0.5 && y - o.rbc.r * 100.0 < 0.5);
  assert (o.code == U("MANDATORY_CONTROL") <==> SBelow(o.rbc, 70.0)) && (o.code == U("AUTHORIZED_CONTROL") <==> !SBelow(o.rbc, 70.0) && SBelow(o.rbc, 100.0)) && (o.code == U("REGULATORY_ACTION") <==> !SBelow(o.rbc, 100.0) && SBelow(o.rbc, 150.0)) && (o.code == U("COMPANY_ACTION") <==> !SBelow(o.rbc, 150.0) && SBelow(o.rbc, 200.0)) && (o.code == U("NO_ACTION") <==> !SBelow(o.rbc, 200.0));
  assert (o.threshold.NoInt? <==> !SBelow(o.rbc, 200.0)) && (o.threshold.AnInt? ==> o.threshold.n in {70, 100, 150, 200} && SBelow(o.rbc, o.threshold.n as real) && (SBelow(o.rbc, 70.0) ==> o.threshold.n <= 70) && (SBelow(o.rbc, 100.0) ==> o.threshold.n <= 100) && (SBelow(o.rbc, 150.0) ==> o.threshold.n <= 150));
  assert (o.code == U("MANDATORY_CONTROL") ==> o.lbl == U("Mandatory Control Level") && o.desc == SDESC_M()) && (o.code == U("AUTHORIZED_CONTROL") ==> o.lbl == U("Authorized Control Level") && o.desc == SDESC_A()) && (o.code == U("REGULATORY_ACTION") ==> o.lbl == U("Regulatory Action Level") && o.desc == SDESC_R()) && (o.code == U("COMPANY_ACTION") ==> o.lbl == U("Company Action Level") && o.desc == SDESC_C()) && (o.code == U("NO_ACTION") ==> o.lbl == U("No Action Level") && o.desc == SDESC_N());
  assert (!o.rbc.Fin? ==> o.headroom == o.rbc) && (o.rbc.Fin? ==> var b := (if o.rbc.r < 70.0 then 0.0 else if o.rbc.r < 100.0 then 70.0 else if o.rbc.r < 150.0 then 100.0 else if o.rbc.r < 200.0 then 150.0 else 200.0); var h := (o.rbc.r - b) * 100.0; (h >= SBIG ==> o.headroom == PInf) && (h <= -SBIG ==> o.headroom == NInf) && (-SBIG < h < SBIG ==> o.headroom == Fin(o.rbc.r - b)));
  assert o.applicable <==> o.prior.AReal? && o.two.AReal?;
  assert o.triggered <==> o.prior.AReal? && o.two.AReal? && o.two.r - o.prior.r >= 10.0 && (o.rbc == NInf || (o.rbc.Fin? && o.prior.r - o.rbc.r >= 10.0 && o.rbc.r < 250.0));
  assert o.refs == SREFS() && o.tver == U("NAIC-RBC-ACTION-LEVELS-2024") && o.tsrc == TSRC && o.basis == BASIS && o.pii == PII && o.nla == NLA;
}

// ---- Witness lemmas ----

// The published case: capital of 300,000,000 against a control level of 100,000,000 is 300% and no action, 100 points clear.
lemma WitnessPublished() {
  var pp := Some(JObj([(U("total_adjusted_capital"), JNum(300000000.0)), (U("authorized_control_level"), JNum(100000000.0)), (U("insurer_type"), JStr(U("pc")))]));
  var o := Compute(pp);
  Facts(pp);
  assert o.tac == 300000000.0 && o.acl == 100000000.0;
  assert (o.tac / o.acl) * 100.0 * 100.0 == 30000.0;
  assert o.rbc == Fin(300.0) by { reveal Round2(); }
  assert LevelOf(o.rbc) == 4;
  assert o.headroom == Fin(100.0) by { reveal Round2(); assert (300.0 - 200.0) * 100.0 == 10000.0; }
  assert o.code == N_CODE && o.threshold == NoInt;
  assert !o.applicable && !o.triggered;
}

// A text " 0x10 " reads as 16.
lemma WitnessHex() {
  var hex := [32, 48, 120, 49, 48, 32];
  assert IsWs(32) && !IsWs(48);
  assert TrimL(hex) == TrimL(hex[1..]) && hex[1..] == [48, 120, 49, 48, 32] && TrimL(hex[1..]) == hex[1..];
  assert [48, 120, 49, 48, 32][..4] == [48, 120, 49, 48];
  assert TrimR([48, 120, 49, 48, 32]) == TrimR([48, 120, 49, 48]) == [48, 120, 49, 48];
  assert [48, 120, 49, 48][2..] == [49, 48] && [49, 48][..1] == [49] && [49][..0] == [];
  assert RadixVal([49], 16) == 1 && RadixVal([49, 48], 16) == 16;
  assert SNumber(Some(JStr(hex))) == Fin(16.0) by { reveal SNumber(); }
}
// null and an empty text read as 0 (so null makes the trend test apply), a missing value as NaN, the overflow bound as infinity
// and minus 2^-1075 as 0.
lemma WitnessOther() {
  assert SNumber(Some(JNull)) == Fin(0.0) by { reveal SNumber(), SGrid(); }
  assert SNumber(None) == NaN by { reveal SNumber(), SGrid(); }
  assert SNumber(Some(JStr([]))) == Fin(0.0) by { reveal SNumber(), SGrid(); }
  assert SNumber(Some(JNum(BIG))) == PInf && SNumber(Some(JNum(-1.0 / 404804506614621236704990693437834614099113299528284236713802716054860679135990693783920767402874248990374155728633623822779617474771586953734026799881477019843034848553132722728933815484186432682479535356945490137124014966849385397236206711298319112681620113024717539104666829230461005064372655017292012526615415482186989568.0))) == Fin(0.0) by { reveal SNumber(), SGrid(); }
}
// 69.995% rounds half up to 70%, which is no longer below 70: authorized control, not mandatory.
lemma WitnessRounding() {
  var y := (69995.0 / 100000.0) * 100.0 * 100.0;
  assert y == 6999.5;
  assert Round2(y) == Fin(70.0) by { reveal Round2(); assert y + 0.5 == 7000.0; }
  assert LevelOf(Fin(70.0)) == 1 && LevelOf(Fin(69.99)) == 0 && LevelOf(Fin(199.99)) == 3 && LevelOf(Fin(200.0)) == 4 && LevelOf(NInf) == 0 && LevelOf(PInf) == 4;
}


// ---- Specification helpers (separate from the model's functions) ----

opaque function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else SFind(ps[1..], key)
}
// A member of policy_parameters, which has none when it is not an object.
opaque function SF(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then SFind(pp.v.o, key) else None }
// Number() of a member, with the overflow to infinity of a double and, below 2^-1022 in size, the nearest multiple of 2^-1074
// (even on a tie).
opaque function SNumber(x: Opt): Num {
  if x.None? then NaN else
  var n := ToNumber(x.v);
  if n.Fin? && n.r >= SBIG then PInf else if n.Fin? && -n.r >= SBIG then NInf else if n.Fin? && SAbs(n.r) * SN < 1.0 then Fin(SGrid(n.r)) else n
}
const SBIG: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0
const SG: real := 202402253307310618352495346718917307049556649764142118356901358027430339567995346891960383701437124495187077864316811911389808737385793476867013399940738509921517424276566361364466907742093216341239767678472745068562007483424692698618103355649159556340810056512358769552333414615230502532186327508646006263307707741093494784.0
const SN: real := 44942328371557897693232629769725618340449424473557664318357520289433168951375240783177119330601884005280028469967848339414697442203604155623211857659868531094441973356216371319075554900311523529863270738021251442209537670585615720368478277635206809290837627671146574559986811484619929076208839082406056034304.0
// The member's value when Number() of it is finite.
opaque function SFin(pp: Opt, key: seq<int>): MReal { var n := SNumber(SF(pp, key)); if n.Fin? then AReal(n.r) else NoReal }
opaque function SOr0(pp: Opt, key: seq<int>): real { var n := SNumber(SF(pp, key)); if n.Fin? then n.r else 0.0 }
opaque function SGrid(r: real): real {
  var y := r * SG; var k := y.Floor; var f := y - k as real;
  (if f < 0.5 then k else if f > 0.5 then k + 1 else if k % 2 == 0 then k else k + 1) as real / SG
}
// The ratio is below c: minus infinity is below every limit, plus infinity below none.
opaque predicate SBelow(n: Num, c: real) { n == NInf || (n.Fin? && n.r < c) }
function SAbs(x: real): real { if x < 0.0 then -x else x }
opaque predicate SIsInt(x: real) { x == x.Floor as real }
opaque function SDESC_M(): seq<int> { U("Regulatory takeover authority. State must take action to protect policyholders.") }
opaque function SDESC_A(): seq<int> { U("State authorized but not required to take control.") }
opaque function SDESC_R(): seq<int> { U("Detailed corrective action plan required; state can examine and require corrective action.") }
opaque function SDESC_C(): seq<int> { U("Company must file RBC plan with comprehensive corrective strategy.") }
opaque function SDESC_N(): seq<int> { U("Above 200% ACL \U{2014} no NAIC regulatory action required.") }
opaque function SREFS(): seq<Level> {
  [Level(U("MANDATORY_CONTROL"), U("Mandatory Control Level"), AnInt(70), SDESC_M()), Level(U("AUTHORIZED_CONTROL"), U("Authorized Control Level"), AnInt(100), SDESC_A()),
   Level(U("REGULATORY_ACTION"), U("Regulatory Action Level"), AnInt(150), U("Detailed corrective action plan required; state can examine/require action.")),
   Level(U("COMPANY_ACTION"), U("Company Action Level"), AnInt(200), SDESC_C()), Level(U("NO_ACTION"), U("No Action Level"), NoInt, U("Above 200% ACL \U{2014} no regulatory action required."))]
}
lemma SCodesDistinct()
  ensures U("MANDATORY_CONTROL") != U("AUTHORIZED_CONTROL") && U("MANDATORY_CONTROL") != U("REGULATORY_ACTION") && U("MANDATORY_CONTROL") != U("COMPANY_ACTION") && U("MANDATORY_CONTROL") != U("NO_ACTION")
  ensures U("AUTHORIZED_CONTROL") != U("REGULATORY_ACTION") && U("AUTHORIZED_CONTROL") != U("COMPANY_ACTION") && U("AUTHORIZED_CONTROL") != U("NO_ACTION")
  ensures U("REGULATORY_ACTION") != U("COMPANY_ACTION") && U("REGULATORY_ACTION") != U("NO_ACTION") && U("COMPANY_ACTION") != U("NO_ACTION")
{
  assert U("MANDATORY_CONTROL")[0] == 77 && U("AUTHORIZED_CONTROL")[0] == 65 && U("REGULATORY_ACTION")[0] == 82 && U("COMPANY_ACTION")[0] == 67 && U("NO_ACTION")[0] == 78;
}

// ---- JavaScript Number() of a JSON value (shared library), used by the model and by the clauses as the definition of Number(). ----
datatype Num = Fin(r: real) | PInf | NInf | NaN

function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }

lemma Pow10Pos(n: nat) ensures Pow10(n) >= 1 { }

predicate IsWs(c: int) {
  var k := c;
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029
  || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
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

// Unsigned decimal "12.5e-3" etc.; None when it does not parse.
function Mantissa(m: seq<int>): Opt2 {
  IndexOfBound(m, '.' as int);
  var dot := IndexOf(m, '.' as int);
  if dot < 0 then (if |m| > 0 && AllDigits(m) then Some2(DigitsVal(m) as real) else None2)
  else
    var ip := m[..dot]; var fp := m[dot + 1..];
    if (|ip| + |fp|) > 0 && AllDigits(ip) && AllDigits(fp) then (Pow10Pos(|fp|); Some2(DigitsVal(ip) as real + (DigitsVal(fp) as real) / (Pow10(|fp|) as real))) else None2
}
datatype Opt2 = None2 | Some2(x: real)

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

function Neg(n: Num): Num { match n case Fin(r) => Fin(-r) case PInf => NInf case NInf => PInf case NaN => NaN }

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

// String(value) for a JSON value inside an array (arrays join with ",", null becomes "").
function ToNumber(v: J): Num {
  match v
  case JNull => Fin(0.0)
  case JBool(b) => Fin(if b then 1.0 else 0.0)
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}
// Number(String(x)) for the single element of an array.
function ArrElemToNumber(x: J): Num {
  match x
  case JNull => Fin(0.0)
  case JBool(_) => NaN
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}
