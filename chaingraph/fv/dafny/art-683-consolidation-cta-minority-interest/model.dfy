// Target: art-683-consolidation-cta-minority-interest
// Exact-rational twin of the CTA/split decision (see SPEC.md).
datatype Overall = Refused | Computed

datatype Out = Out(
  refused: bool,
  domain_error_count: int,
  equity_at_current: real,
  equity_at_historical: real,
  cta: real,
  parent_share: real,
  minority_interest: real,
  overall: Overall
)

function Round2Signed(v: real): real
{
  if v < 0.0 then -(((-v) * 100.0 + 0.5).Floor as real) / 100.0
  else ((v * 100.0 + 0.5).Floor as real) / 100.0
}
function CurrentEquity(eq: real, rc: real): real { Round2Signed(eq * rc) }
function HistoricalEquity(eq: real, rh: real): real { Round2Signed(eq * rh) }
function Cta(eq: real, rc: real, rh: real): real
{
  Round2Signed(CurrentEquity(eq, rc) - HistoricalEquity(eq, rh))
}
function ParentShare(eq: real, rc: real, own: real): real
{
  Round2Signed(CurrentEquity(eq, rc) * own / 100.0)
}
function Minority(eq: real, rc: real, own: real): real
{
  Round2Signed(CurrentEquity(eq, rc) - ParentShare(eq, rc, own))
}

lemma Round2SignedReflexive(v: real)
  ensures Round2Signed(v) == (if v < 0.0 then -(((-v) * 100.0 + 0.5).Floor as real) / 100.0
                              else ((v * 100.0 + 0.5).Floor as real) / 100.0)
{
}

method TwinCompute(eq: real, rc: real, rh: real, own: real,
                   okEq: bool, okRc: bool, okRh: bool, okOwn: bool) returns (o: Out)
  // R1
  ensures o.refused == !(okEq && okRc && okRh && okOwn)
  // R2
  ensures o.domain_error_count == (if okEq then 0 else 1) + (if okRc then 0 else 1) +
                                  (if okRh then 0 else 1) + (if okOwn then 0 else 1)
  // R3
  ensures o.equity_at_current == (if o.refused then 0.0 else CurrentEquity(eq, rc))
  // R4
  ensures o.equity_at_historical == (if o.refused then 0.0 else HistoricalEquity(eq, rh))
  // R5
  ensures o.cta == (if o.refused then 0.0 else Cta(eq, rc, rh))
  // R6
  ensures o.parent_share == (if o.refused then 0.0 else ParentShare(eq, rc, own))
  // R7
  ensures o.minority_interest == (if o.refused then 0.0 else Minority(eq, rc, own))
  // R8
  ensures o.overall == (if o.refused then Refused else Computed)
{
  var refused := !(okEq && okRc && okRh && okOwn);
  o := Out(refused,
           (if okEq then 0 else 1) + (if okRc then 0 else 1) + (if okRh then 0 else 1) + (if okOwn then 0 else 1),
           if refused then 0.0 else CurrentEquity(eq, rc),
           if refused then 0.0 else HistoricalEquity(eq, rh),
           if refused then 0.0 else Cta(eq, rc, rh),
           if refused then 0.0 else ParentShare(eq, rc, own),
           if refused then 0.0 else Minority(eq, rc, own),
           if refused then Refused else Computed);
}

method TwinPostconditionConsumer(eq: real, rc: real, rh: real, own: real,
                                 okEq: bool, okRc: bool, okRh: bool, okOwn: bool)
{
  var o := TwinCompute(eq, rc, rh, own, okEq, okRc, okRh, okOwn);
  assert o.refused == !(okEq && okRc && okRh && okOwn);
  assert o.domain_error_count == (if okEq then 0 else 1) + (if okRc then 0 else 1) + (if okRh then 0 else 1) + (if okOwn then 0 else 1);
  assert o.equity_at_current == (if o.refused then 0.0 else CurrentEquity(eq, rc));
  assert o.equity_at_historical == (if o.refused then 0.0 else HistoricalEquity(eq, rh));
  assert o.cta == (if o.refused then 0.0 else Cta(eq, rc, rh));
  assert o.parent_share == (if o.refused then 0.0 else ParentShare(eq, rc, own));
  assert o.minority_interest == (if o.refused then 0.0 else Minority(eq, rc, own));
  assert o.overall == (if o.refused then Refused else Computed);
}

method ConcreteConsumer()
{
  var o := TwinCompute(100000.0, 1.1, 1.0, 80.0, true, true, true, true);
  assert !o.refused;
  assert o.equity_at_current == 110000.0;
  assert o.equity_at_historical == 100000.0;
  assert o.cta == 10000.0;
  assert o.parent_share == 88000.0;
  assert o.minority_interest == 22000.0;
  assert o.overall == Computed;
}

method TwinComputeFull(eq: real, rc: real, rh: real, own: real,
                       okEq: bool, okRc: bool, okRh: bool, okOwn: bool) returns (o: Out)
{
  o := TwinCompute(eq, rc, rh, own, okEq, okRc, okRh, okOwn);
}

method AssertSpec(eq: real, rc: real, rh: real, own: real,
                  okEq: bool, okRc: bool, okRh: bool, okOwn: bool) returns (o: Out)
{
  o := TwinCompute(eq, rc, rh, own, okEq, okRc, okRh, okOwn);
  assert o.refused == !(okEq && okRc && okRh && okOwn);
  assert o.domain_error_count == (if okEq then 0 else 1) + (if okRc then 0 else 1) +
                                  (if okRh then 0 else 1) + (if okOwn then 0 else 1);
  assert (o.domain_error_count == 0) == !o.refused;
  assert o.overall == (if o.refused then Refused else Computed);
  assert (o.overall == Refused) == o.refused;
  assert o.refused ==> o.equity_at_current == 0.0 && o.equity_at_historical == 0.0 &&
                        o.cta == 0.0 && o.parent_share == 0.0 && o.minority_interest == 0.0;
  assert !o.refused ==> o.equity_at_current == CurrentEquity(eq, rc);
  assert !o.refused ==> o.equity_at_historical == HistoricalEquity(eq, rh);
  assert !o.refused ==> o.cta == Round2Signed(o.equity_at_current - o.equity_at_historical);
  assert !o.refused ==> o.parent_share == ParentShare(eq, rc, own);
  assert !o.refused ==> o.minority_interest == Round2Signed(o.equity_at_current - o.parent_share);
}

lemma WitnessWorkedExample()
  ensures CurrentEquity(100000.0, 1.1) == 110000.0
  ensures HistoricalEquity(100000.0, 1.0) == 100000.0
  ensures Cta(100000.0, 1.1, 1.0) == 10000.0
  ensures ParentShare(100000.0, 1.1, 80.0) == 88000.0
  ensures Minority(100000.0, 1.1, 80.0) == 22000.0
{
}

lemma WitnessFractionalAndNegative()
  ensures CurrentEquity(33333.335, 1.07) == 35666.67
  ensures HistoricalEquity(33333.335, 0.91) == 30333.33
  ensures Cta(33333.335, 1.07, 0.91) == 5333.34
  ensures ParentShare(33333.335, 1.07, 66.5) == 23718.34
  ensures Minority(33333.335, 1.07, 66.5) == 11948.33
  ensures Cta(100000.0, 1.0, 1.1) == -10000.0
{
}
