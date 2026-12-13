// Target: art-550-reg-e-remittance-disclosure-check
// Mechanical proof model; no human wrote the spec.
// Mechanical proof model; no human wrote the spec.
//
// Exact arithmetic only: money/rates are int, the identity is evaluated over
// exact real, no float types. Nullable kernel outputs are encoded as an int
// sentinel plus an ok/validity flag (see notes.json). Math.round(v) is modeled
// as Floor(v + 1/2) over the exact reals, with a monotonicity lemma.
// Clause ids S1-S10 are the AGREED clauses of spec-reconciled.md.

function RoundHalf(v: real): int
{
  (v + 0.5).Floor
}

function Recompute(net: int, rate: int): int
{
  RoundHalf(((net as real) * (rate as real)) / 1000000.0)
}

datatype Out = Out(
  as_of: seq<char>,
  send_cents: int,
  fees_cents: int,
  rate_e6: int,
  rate_ok: bool,
  disclosed_cents: int,
  disclosed_ok: bool,
  sufficient: bool,
  net_cents: int,
  recomputed_cents: int,
  discrepancy_cents: int,
  disclosure_consistent: bool
)

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma RoundHalfUpper(v: real)
  ensures (RoundHalf(v) as real) <= v + 0.5
{
}

lemma RoundHalfLower(v: real)
  ensures v + 0.5 < (RoundHalf(v) as real) + 1.0
{
}

lemma RoundHalfMono(a: real, b: real)
  requires a <= b
  ensures RoundHalf(a) <= RoundHalf(b)
{
  FloorMono(a + 0.5, b + 0.5);
}

lemma IntCastMono(a: int, b: int)
  requires a <= b
  ensures (a as real) <= (b as real)
{
}

lemma MulLeMonoLeft(c: real, a: real, b: real)
  requires c >= 0.0
  requires a <= b
  ensures c * a <= c * b
{
  assert c * b - c * a == c * (b - a);
  assert c * (b - a) >= 0.0;
}

lemma RecomputeMonoNet(netA: int, netB: int, rate: int)
  requires netA <= netB
  requires rate >= 0
  ensures Recompute(netA, rate) <= Recompute(netB, rate)
{
  var ra := rate as real;
  IntCastMono(netA, netB);
  MulLeMonoLeft(ra, netA as real, netB as real);
  var va := ((netA as real) * ra) / 1000000.0;
  var vb := ((netB as real) * ra) / 1000000.0;
  assert va <= vb;
  RoundHalfMono(va, vb);
}

method TwinCompute(
  as_of: seq<char>,
  send_cents: int, send_ok: bool,
  fees_cents: int, fees_ok: bool,
  rate_e6: int, rate_ok: bool,
  disclosed_cents: int, disclosed_ok: bool
) returns (o: Out)
  requires !send_ok ==> send_cents == 0
  requires !fees_ok ==> fees_cents == 0
  requires !rate_ok ==> rate_e6 == 0
  requires !disclosed_ok ==> disclosed_cents == 0
  requires send_ok ==> send_cents >= 0
  requires fees_ok ==> fees_cents >= 0
  requires rate_ok ==> rate_e6 > 0
  // SPEC S1
  ensures o.sufficient == (send_ok && fees_ok && rate_ok && disclosed_ok)
  // SPEC S2
  ensures !o.sufficient || (o.net_cents == send_cents - fees_cents)
  // SPEC S3
  ensures !o.sufficient || (o.recomputed_cents == Recompute(send_cents - fees_cents, rate_e6))
  // SPEC S4
  ensures !o.sufficient || ((o.recomputed_cents as real) <= ((send_cents - fees_cents) as real) * (rate_e6 as real) / 1000000.0 + 0.5)
  // SPEC S5
  ensures !o.sufficient || (((send_cents - fees_cents) as real) * (rate_e6 as real) / 1000000.0 + 0.5 < (o.recomputed_cents as real) + 1.0)
  // SPEC S6
  ensures !o.sufficient || (o.discrepancy_cents == disclosed_cents - o.recomputed_cents)
  // SPEC S7
  ensures !o.sufficient || (o.disclosure_consistent == (o.discrepancy_cents == 0))
  // SPEC S8
  ensures o.sufficient || (o.net_cents == 0 && o.recomputed_cents == 0 && o.discrepancy_cents == 0 && !o.disclosure_consistent)
  // SPEC S9
  ensures o.send_cents == send_cents && o.fees_cents == fees_cents && o.rate_e6 == rate_e6 && o.disclosed_cents == disclosed_cents
  // SPEC S10
  ensures o.rate_ok == rate_ok && o.disclosed_ok == disclosed_ok && o.as_of == as_of
{
  var suff := send_ok && fees_ok && rate_ok && disclosed_ok;
  var net := 0;
  var rec := 0;
  var disc := 0;
  var cons := false;
  if suff {
    net := send_cents - fees_cents;
    rec := Recompute(net, rate_e6);
    var scaled := ((net as real) * (rate_e6 as real)) / 1000000.0;
    RoundHalfUpper(scaled);
    RoundHalfLower(scaled);
    assert (rec as real) <= scaled + 0.5;
    assert scaled + 0.5 < (rec as real) + 1.0;
    disc := disclosed_cents - rec;
    cons := disc == 0;
  }
  o := Out(as_of, send_cents, fees_cents, rate_e6, rate_ok, disclosed_cents, disclosed_ok, suff, net, rec, disc, cons);
}

method AssertSufficient(as_of: seq<char>, send: int, fees: int, rate: int, dis: int)
  requires 0 <= fees <= send
  requires rate > 0
{
  var o := TwinCompute(as_of, send, true, fees, true, rate, true, dis, true);
  assert o.sufficient == (true && true && true && true);
  assert o.net_cents == send - fees;
  assert o.recomputed_cents == Recompute(send - fees, rate);
  assert (o.recomputed_cents as real) <= ((send - fees) as real) * (rate as real) / 1000000.0 + 0.5;
  assert ((send - fees) as real) * (rate as real) / 1000000.0 + 0.5 < (o.recomputed_cents as real) + 1.0;
  assert o.discrepancy_cents == dis - o.recomputed_cents;
  assert o.disclosure_consistent == (o.discrepancy_cents == 0);
  assert o.send_cents == send && o.fees_cents == fees && o.rate_e6 == rate && o.disclosed_cents == dis;
  assert o.rate_ok && o.disclosed_ok && o.as_of == as_of;
}

method AssertInsufficient(as_of: seq<char>, send: int)
  requires send >= 0
{
  var o := TwinCompute(as_of, send, true, 0, false, 0, false, 0, false);
  assert !o.sufficient;
  assert o.net_cents == 0 && o.recomputed_cents == 0 && o.discrepancy_cents == 0 && !o.disclosure_consistent;
  assert o.send_cents == send && o.fees_cents == 0 && o.rate_e6 == 0 && o.disclosed_cents == 0;
  assert !o.rate_ok && !o.disclosed_ok && o.as_of == as_of;
}

method AssertMono(fees: int, rate: int, dis: int, sendA: int, sendB: int)
  requires 0 <= fees <= sendA <= sendB
  requires rate > 0
{
  var a := TwinCompute("", sendA, true, fees, true, rate, true, dis, true);
  var b := TwinCompute("", sendB, true, fees, true, rate, true, dis, true);
  RecomputeMonoNet(sendA - fees, sendB - fees, rate);
  assert a.recomputed_cents <= b.recomputed_cents;
}
