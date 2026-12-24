// Target: art-181-sii-ifrs17-reconciliation-bridger
// Exact-rational twin of compute(). R1-R10 in SPEC.md. No axioms or float types.

function Round4(v: real): real
{
  ((v * 10000.0 + 0.5).Floor as real) / 10000.0
}

function Abs(v: real): real
{
  if v < 0.0 then -v else v
}

datatype Flag = ASSESSED | WITHIN | OUTSIDE | CSM_PRESENT | RA_BELOW

datatype Out = Out(
  sii_technical_provisions: real,
  ifrs17_insurance_contract_liabilities: real,
  bridge_delta: real,
  bridge_within_tolerance: bool,
  relative_bridge_delta_pct: real,
  ra_vs_risk_margin_ratio_pct: real,
  bel_fcf_delta: real,
  rm_ra_delta: real,
  sii_best_estimate: real,
  sii_risk_margin: real,
  ifrs17_fcf: real,
  ifrs17_ra: real,
  ifrs17_csm: real,
  compliance_flags: seq<Flag>
)

lemma AbsIsIdentityOnNonNegative(v: real, w: real)
  requires v >= 0.0 && w >= 0.0
  ensures Abs(v) == v && Abs(w) == w
{ }

lemma Round4Idempotent(v: real, w: real)
  requires v >= 0.0 && w >= 0.0
  ensures Round4(Round4(v)) == Round4(v) && Round4(Round4(w)) == Round4(w)
{
  var n: int := (v * 10000.0 + 0.5).Floor;
  var m: int := (w * 10000.0 + 0.5).Floor;
  assert ((n as real) + 0.5).Floor == n;
  assert ((m as real) + 0.5).Floor == m;
}

lemma AbsAddForNonNegative(v: real, w: real)
  requires v >= 0.0 && w >= 0.0
  ensures Abs(v + w) == Abs(v) + Abs(w)
{ }

lemma Round4Monotone(v: real, w: real)
  requires v <= w
  ensures Round4(v) <= Round4(w)
{
  assert (v * 10000.0 + 0.5).Floor <= (w * 10000.0 + 0.5).Floor;
}

method TwinCompute(
  sii_bel: real,
  sii_rm: real,
  ifrs_fcf: real,
  ifrs_ra: real,
  ifrs_csm: real
) returns (o: Out)
  // R1
  ensures o.sii_best_estimate == sii_bel
  // R1
  ensures o.sii_risk_margin == sii_rm
  // R1
  ensures o.ifrs17_fcf == ifrs_fcf
  // R1
  ensures o.ifrs17_ra == ifrs_ra
  // R1
  ensures o.ifrs17_csm == ifrs_csm
  // R2
  ensures o.sii_technical_provisions == sii_bel + sii_rm
  // R3
  ensures o.ifrs17_insurance_contract_liabilities == ifrs_fcf + ifrs_ra + ifrs_csm
  // R4
  ensures o.bridge_delta == o.sii_technical_provisions - o.ifrs17_insurance_contract_liabilities
  // R5
  ensures o.bridge_within_tolerance == (if o.sii_technical_provisions > 0.0 then Abs(o.bridge_delta / o.sii_technical_provisions) <= 0.1 else true)
  // R6
  ensures o.relative_bridge_delta_pct == (if o.sii_technical_provisions > 0.0 then Round4(Abs(o.bridge_delta / o.sii_technical_provisions)) * 100.0 else 0.0)
  // R7
  ensures o.ra_vs_risk_margin_ratio_pct == (if sii_rm > 0.0 then Round4(ifrs_ra / sii_rm) * 100.0 else 0.0)
  // R8
  ensures o.bel_fcf_delta == sii_bel - ifrs_fcf
  // R8
  ensures o.rm_ra_delta == sii_rm - ifrs_ra
  // R9
  ensures o.compliance_flags == [ASSESSED] + (if o.bridge_within_tolerance then [WITHIN] else [OUTSIDE]) + (if ifrs_csm > 0.0 then [CSM_PRESENT] else []) + (if sii_rm > 0.0 && o.ra_vs_risk_margin_ratio_pct < 57.0 then [RA_BELOW] else [])
{
  var sii_tp: real := sii_bel + sii_rm;
  var ifrs_icl: real := ifrs_fcf + ifrs_ra + ifrs_csm;
  var bridge_delta: real := sii_tp - ifrs_icl;
  var within: bool := if sii_tp > 0.0 then Abs(bridge_delta / sii_tp) <= 0.1 else true;
  var rel_pct: real := if sii_tp > 0.0 then Round4(Abs(bridge_delta / sii_tp)) * 100.0 else 0.0;
  var ratio: real := if sii_rm > 0.0 then Round4(ifrs_ra / sii_rm) * 100.0 else 0.0;
  var flags: seq<Flag> := [ASSESSED] + (if within then [WITHIN] else [OUTSIDE]);
  if ifrs_csm > 0.0 { flags := flags + [CSM_PRESENT]; }
  if sii_rm > 0.0 && ratio < 57.0 { flags := flags + [RA_BELOW]; }
  o := Out(sii_tp, ifrs_icl, bridge_delta, within, rel_pct, ratio,
           sii_bel - ifrs_fcf, sii_rm - ifrs_ra, sii_bel, sii_rm,
           ifrs_fcf, ifrs_ra, ifrs_csm, flags);
}

// Consumer: all postconditions are load-bearing.
method TwinPostconditionConsumer(sii_bel: real, sii_rm: real, ifrs_fcf: real, ifrs_ra: real, ifrs_csm: real)
{
  var o := TwinCompute(sii_bel, sii_rm, ifrs_fcf, ifrs_ra, ifrs_csm);
  assert o.sii_best_estimate == sii_bel;
  assert o.sii_risk_margin == sii_rm;
  assert o.ifrs17_fcf == ifrs_fcf;
  assert o.ifrs17_ra == ifrs_ra;
  assert o.ifrs17_csm == ifrs_csm;
  assert o.sii_technical_provisions == sii_bel + sii_rm;
  assert o.ifrs17_insurance_contract_liabilities == ifrs_fcf + ifrs_ra + ifrs_csm;
  assert o.bridge_delta == o.sii_technical_provisions - o.ifrs17_insurance_contract_liabilities;
  assert o.bridge_within_tolerance == (if o.sii_technical_provisions > 0.0 then Abs(o.bridge_delta / o.sii_technical_provisions) <= 0.1 else true);
  assert o.relative_bridge_delta_pct == (if o.sii_technical_provisions > 0.0 then Round4(Abs(o.bridge_delta / o.sii_technical_provisions)) * 100.0 else 0.0);
  assert o.ra_vs_risk_margin_ratio_pct == (if sii_rm > 0.0 then Round4(ifrs_ra / sii_rm) * 100.0 else 0.0);
  assert o.bel_fcf_delta == sii_bel - ifrs_fcf;
  assert o.rm_ra_delta == sii_rm - ifrs_ra;
  assert o.compliance_flags == [ASSESSED] + (if o.bridge_within_tolerance then [WITHIN] else [OUTSIDE]) + (if ifrs_csm > 0.0 then [CSM_PRESENT] else []) + (if sii_rm > 0.0 && o.ra_vs_risk_margin_ratio_pct < 57.0 then [RA_BELOW] else []);
}

method ConcretePins()
{
  var a := TwinCompute(800.0, 200.0, 780.0, 150.0, 50.0);
  assert a.bridge_within_tolerance;
  assert a.relative_bridge_delta_pct == 2.0;
  var b := TwinCompute(1000.0, 100.0, 500.0, 50.0, 0.0);
  assert !b.bridge_within_tolerance;
  var c := TwinCompute(1000.0, 1000.0, 600.0, 300.0, 200.0);
  assert c.ra_vs_risk_margin_ratio_pct == 30.0;
  assert c.compliance_flags == [ASSESSED, OUTSIDE, CSM_PRESENT, RA_BELOW];
  var d := TwinCompute(0.0, 0.0, 100.0, 50.0, 0.0);
  assert d.sii_technical_provisions == 0.0;
  assert d.bridge_within_tolerance;
  assert d.compliance_flags == [ASSESSED, WITHIN];
  var e := TwinCompute(-500.0, 100.0, -200.0, 30.0, 0.0);
  assert e.sii_technical_provisions == -400.0;
  assert e.bel_fcf_delta == -300.0;
}
