datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
opaque function Div(a: real, b: real): real
  requires b != 0.0
{ a / b }
opaque function Mul(a: real, b: real): real { a * b }
// Math.round
opaque function Nearest(x: real): real { (x + 0.5).Floor as real }
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
opaque function In(p: J, k: string, def: real, number: J -> Opt<real>): real { var x := number(Get(p, k)); if x.Some? then x.x else def }
// Math.round(v * 100) / 100 and the four-place form, each arithmetic step rounded.
function R2(v: real, fl: real -> real): real { fl(Nearest(fl(v * 100.0)) / 100.0) }
function R4(v: real, fl: real -> real): real { fl(Nearest(fl(v * 10000.0)) / 10000.0) }
function Fee(pct: real, send: real, fl: real -> real): real { R2(fl(Mul(fl(pct / 100.0), send)), fl) }
// Sizes past which a product could leave the range of a double; not modeled.
predicate Odd(x: real) { x != 0.0 && (Abs(x) > 1000000000000000000000000000000000000000000000000000000000000.0 || Abs(x) < 0.000000000000000000000000000000000000000000000000000000000001) }
function Abs(x: real): real { if x < 0.0 then -x else x }
predicate Extreme(p: J, number: J -> Opt<real>) {
  Odd(In(p, "send_amount_usd", 1000.0, number)) ||
  Odd(In(p, "on_ramp_fee_pct", 1.0, number)) ||
  Odd(In(p, "chain_fee_usd", 0.01, number)) ||
  Odd(In(p, "off_ramp_fee_pct", 0.8, number)) ||
  Odd(In(p, "fx_spread_pct", 0.5, number)) ||
  Odd(In(p, "float_savings_rate_pct", 4.0, number)) ||
  Odd(In(p, "float_days", 0.0, number)) ||
  Odd(In(p, "correspondent_cost_pct", 6.0, number))
}
datatype Out = Out(send_amount_usd: real, on_ramp_fee_usd: real, chain_fee_usd: real, off_ramp_fee_usd: real, fx_spread_usd: real, float_savings_usd: real, gross_stablecoin_cost_usd: real, net_stablecoin_cost_usd: real, gross_cost_pct: real, net_cost_pct: real, gross_cost_bps: real, net_cost_bps: real, correspondent_cost_pct: real, correspondent_cost_usd: real, savings_vs_traditional_usd: real, savings_vs_traditional_pct: real, break_even_usd: Opt<real>, sdg_target_pct: real, meets_sdg_target: bool, fx_markup_share_of_traditional: Opt<real>, disambiguation: string, table_version: string, table_source: string, regulatory_basis: string, pii_note: string)
datatype Result = Outside | Done(d: Out)

method Labels() returns (disambiguation: string, table_version: string, table_source: string, regulatory_basis: string, pii_note: string)
  ensures disambiguation == "model_stablecoin_corridor_economics models GENERIC USDC remittance corridor all-in cost (on-ramp+chain+off-ramp+FX+float savings) and break-even vs traditional MTO. It is rail-agnostic. For protocol-specific economics use: model_x402_settlement (x402 protocol), model_tempo_payment_economics (Tempo Network), model_arc_cpn_economics (Arc Protocol CPN). For cross-corridor cost benchmarking against World Bank RPW data use compare_corridor_cost."
  ensures table_version == "STABLECOIN-CORRIDOR-ECON-V1-2026"
  ensures table_source == "Felix/Circle USDC corridor case study (Stripe, 2024); World Bank RPW Q1 2026 global avg 6.36%; industry on-ramp benchmark 0.5-2%; off-ramp/local-rail benchmark 0.3-1.5%; correspondent pre-funding float benchmark 2-7% annually on float balance."
  ensures regulatory_basis == "Generic USDC corridor model; World Bank RPW Q1 2026 global average (6.36%); SDG 10.c 3% target; Felix/Circle case study benchmarks (Stripe 2024)"
  ensures pii_note == "ZERO PII: amounts, rates, fee percentages only. No sender, recipient, or account data enters this kernel."
{
  disambiguation, table_version, table_source, regulatory_basis, pii_note := "model_stablecoin_corridor_economics models GENERIC USDC remittance corridor all-in cost (on-ramp+chain+off-ramp+FX+float savings) and break-even vs traditional MTO. It is rail-agnostic. For protocol-specific economics use: model_x402_settlement (x402 protocol), model_tempo_payment_economics (Tempo Network), model_arc_cpn_economics (Arc Protocol CPN). For cross-corridor cost benchmarking against World Bank RPW data use compare_corridor_cost.", "STABLECOIN-CORRIDOR-ECON-V1-2026", "Felix/Circle USDC corridor case study (Stripe, 2024); World Bank RPW Q1 2026 global avg 6.36%; industry on-ramp benchmark 0.5-2%; off-ramp/local-rail benchmark 0.3-1.5%; correspondent pre-funding float benchmark 2-7% annually on float balance.", "Generic USDC corridor model; World Bank RPW Q1 2026 global average (6.36%); SDG 10.c 3% target; Felix/Circle case study benchmarks (Stripe 2024)", "ZERO PII: amounts, rates, fee percentages only. No sender, recipient, or account data enters this kernel.";
}

method TwinCompute(p: J, number: J -> Opt<real>, fl: real -> real) returns (o: Result)
  ensures o.Outside? <==> Extreme(p, number)
  ensures o.Done? ==> o.d.send_amount_usd == In(p, "send_amount_usd", 1000.0, number)
  ensures o.Done? ==> o.d.on_ramp_fee_usd == fl(Nearest(fl((fl(Mul(fl(In(p, "on_ramp_fee_pct", 1.0, number) / 100.0), In(p, "send_amount_usd", 1000.0, number)))) * 100.0)) / 100.0)
  ensures o.Done? ==> o.d.chain_fee_usd == In(p, "chain_fee_usd", 0.01, number)
  ensures o.Done? ==> o.d.off_ramp_fee_usd == fl(Nearest(fl((fl(Mul(fl(In(p, "off_ramp_fee_pct", 0.8, number) / 100.0), In(p, "send_amount_usd", 1000.0, number)))) * 100.0)) / 100.0)
  ensures o.Done? ==> o.d.fx_spread_usd == fl(Nearest(fl((fl(Mul(fl(In(p, "fx_spread_pct", 0.5, number) / 100.0), In(p, "send_amount_usd", 1000.0, number)))) * 100.0)) / 100.0)
  ensures o.Done? ==> o.d.float_savings_usd == (if In(p, "float_days", 0.0, number) > 0.0 then fl(Nearest(fl((fl(Mul(fl(Mul(fl(In(p, "float_savings_rate_pct", 4.0, number) / 100.0), fl(In(p, "float_days", 0.0, number) / 365.0))), In(p, "send_amount_usd", 1000.0, number)))) * 100.0)) / 100.0) else 0.0)
  ensures o.Done? ==> o.d.gross_stablecoin_cost_usd == fl(Nearest(fl((fl(fl(fl(o.d.on_ramp_fee_usd + o.d.chain_fee_usd) + o.d.off_ramp_fee_usd) + o.d.fx_spread_usd)) * 100.0)) / 100.0)
  ensures o.Done? ==> o.d.net_stablecoin_cost_usd == fl(Nearest(fl((if fl(o.d.gross_stablecoin_cost_usd - o.d.float_savings_usd) < 0.0 then 0.0 else fl(o.d.gross_stablecoin_cost_usd - o.d.float_savings_usd)) * 100.0)) / 100.0)
  ensures o.Done? ==> o.d.gross_cost_pct == (if In(p, "send_amount_usd", 1000.0, number) > 0.0 then fl(Nearest(fl((fl(fl(Div(o.d.gross_stablecoin_cost_usd, In(p, "send_amount_usd", 1000.0, number))) * 100.0)) * 10000.0)) / 10000.0) else 0.0)
  ensures o.Done? ==> o.d.net_cost_pct == (if In(p, "send_amount_usd", 1000.0, number) > 0.0 then fl(Nearest(fl((fl(fl(Div(o.d.net_stablecoin_cost_usd, In(p, "send_amount_usd", 1000.0, number))) * 100.0)) * 10000.0)) / 10000.0) else 0.0)
  ensures o.Done? ==> o.d.gross_cost_bps == fl(Nearest(fl((fl(o.d.gross_cost_pct * 100.0)) * 100.0)) / 100.0)
  ensures o.Done? ==> o.d.net_cost_bps == fl(Nearest(fl((fl(o.d.net_cost_pct * 100.0)) * 100.0)) / 100.0)
  ensures o.Done? ==> o.d.correspondent_cost_pct == In(p, "correspondent_cost_pct", 6.0, number)
  ensures o.Done? ==> o.d.correspondent_cost_usd == fl(Nearest(fl((fl(Mul(fl(In(p, "correspondent_cost_pct", 6.0, number) / 100.0), In(p, "send_amount_usd", 1000.0, number)))) * 100.0)) / 100.0)
  ensures o.Done? ==> o.d.savings_vs_traditional_usd == fl(Nearest(fl((fl(o.d.correspondent_cost_usd - o.d.gross_stablecoin_cost_usd)) * 100.0)) / 100.0)
  ensures o.Done? ==> o.d.savings_vs_traditional_pct == fl(Nearest(fl((fl(o.d.correspondent_cost_pct - o.d.gross_cost_pct)) * 10000.0)) / 10000.0)
  ensures o.Done? ==> o.d.break_even_usd == Some(if fl(In(p, "correspondent_cost_pct", 6.0, number) - fl(fl(In(p, "on_ramp_fee_pct", 1.0, number) + In(p, "off_ramp_fee_pct", 0.8, number)) + In(p, "fx_spread_pct", 0.5, number))) > 0.0 then fl(Nearest(fl((fl(fl(In(p, "chain_fee_usd", 0.01, number) * 100.0) / fl(In(p, "correspondent_cost_pct", 6.0, number) - fl(fl(In(p, "on_ramp_fee_pct", 1.0, number) + In(p, "off_ramp_fee_pct", 0.8, number)) + In(p, "fx_spread_pct", 0.5, number))))) * 100.0)) / 100.0) else 0.0)
  ensures o.Done? ==> o.d.sdg_target_pct == 3.0
  ensures o.Done? ==> o.d.meets_sdg_target == (o.d.gross_cost_pct <= 3.0)
  ensures o.Done? ==> o.d.fx_markup_share_of_traditional == (if In(p, "correspondent_cost_pct", 6.0, number) > 0.0 then Some(fl(Nearest(fl((fl(fl(Div(In(p, "fx_spread_pct", 0.5, number), In(p, "correspondent_cost_pct", 6.0, number))) * 100.0)) * 10000.0)) / 10000.0)) else Nil)
  ensures o.Done? ==> o.d.disambiguation == "model_stablecoin_corridor_economics models GENERIC USDC remittance corridor all-in cost (on-ramp+chain+off-ramp+FX+float savings) and break-even vs traditional MTO. It is rail-agnostic. For protocol-specific economics use: model_x402_settlement (x402 protocol), model_tempo_payment_economics (Tempo Network), model_arc_cpn_economics (Arc Protocol CPN). For cross-corridor cost benchmarking against World Bank RPW data use compare_corridor_cost."
  ensures o.Done? ==> o.d.table_version == "STABLECOIN-CORRIDOR-ECON-V1-2026"
  ensures o.Done? ==> o.d.table_source == "Felix/Circle USDC corridor case study (Stripe, 2024); World Bank RPW Q1 2026 global avg 6.36%; industry on-ramp benchmark 0.5-2%; off-ramp/local-rail benchmark 0.3-1.5%; correspondent pre-funding float benchmark 2-7% annually on float balance."
  ensures o.Done? ==> o.d.regulatory_basis == "Generic USDC corridor model; World Bank RPW Q1 2026 global average (6.36%); SDG 10.c 3% target; Felix/Circle case study benchmarks (Stripe 2024)"
  ensures o.Done? ==> o.d.pii_note == "ZERO PII: amounts, rates, fee percentages only. No sender, recipient, or account data enters this kernel."
{
  var t_disambiguation, t_table_version, t_table_source, t_regulatory_basis, t_pii_note := Labels();
  if Extreme(p, number) { return Outside; }
  var send := In(p, "send_amount_usd", 1000.0, number);
  var onPct := In(p, "on_ramp_fee_pct", 1.0, number);
  var chain := In(p, "chain_fee_usd", 0.01, number);
  var offPct := In(p, "off_ramp_fee_pct", 0.8, number);
  var fxPct := In(p, "fx_spread_pct", 0.5, number);
  var rate := In(p, "float_savings_rate_pct", 4.0, number);
  var days := In(p, "float_days", 0.0, number);
  var corr := In(p, "correspondent_cost_pct", 6.0, number);
  var onFee := Fee(onPct, send, fl);
  var offFee := Fee(offPct, send, fl);
  var fxFee := Fee(fxPct, send, fl);
  var floatSave := FloatSavings(rate, days, send, fl);
  var gross := R2(fl(fl(fl(onFee + chain) + offFee) + fxFee), fl);
  var net := R2(AtLeastZero(fl(gross - floatSave)), fl);
  var grossPct, grossBps := Percent(gross, send, fl);
  var netPct, netBps := Percent(net, send, fl);
  var corrFee := Fee(corr, send, fl);
  var share := if corr > 0.0 then Some(R4(fl(fl(Div(fxPct, corr)) * 100.0), fl)) else Nil;
  o := Done(Out(send, onFee, chain, offFee, fxFee, floatSave, gross, net, grossPct, netPct, grossBps, netBps,
    corr, corrFee, R2(fl(corrFee - gross), fl), R4(fl(corr - grossPct), fl), Some(BreakEven(chain, fl(corr - fl(fl(onPct + offPct) + fxPct)), fl)),
    3.0, grossPct <= 3.0, share, t_disambiguation, t_table_version, t_table_source, t_regulatory_basis, t_pii_note));
}
method Percent(cost: real, send: real, fl: real -> real) returns (pct: real, bps: real)
  ensures pct == (if send > 0.0 then fl(Nearest(fl(fl(fl(Div(cost, send)) * 100.0) * 10000.0)) / 10000.0) else 0.0)
  ensures bps == fl(Nearest(fl(fl(pct * 100.0) * 100.0)) / 100.0)
{
  pct := CostPct(cost, send, fl);
  bps := R2(fl(pct * 100.0), fl);
}
function AtLeastZero(x: real): real { if x < 0.0 then 0.0 else x }
function FloatSavings(rate: real, days: real, send: real, fl: real -> real): real {
  if days > 0.0 then R2(fl(Mul(fl(Mul(fl(rate / 100.0), fl(days / 365.0))), send)), fl) else 0.0
}
function CostPct(cost: real, send: real, fl: real -> real): real { if send > 0.0 then R4(fl(fl(Div(cost, send)) * 100.0), fl) else 0.0 }
function BreakEven(chain: real, diff: real, fl: real -> real): real { if diff > 0.0 then R2(fl(fl(chain * 100.0) / diff), fl) else 0.0 }

lemma ExampleRounding()
  ensures R2(1.005, x => x) == 1.01 && R2(-1.005, x => x) == -1.0 && R4(0.00005, x => x) == 0.0001
{
  reveal Nearest();
}
lemma ExampleIn(number: J -> Opt<real>)
  ensures number(JNum(2.0)) == Some(2.0) ==> In(JO(["a"], map["a" := JNum(2.0)]), "a", 5.0, number) == 2.0
  ensures number(JU) == Nil ==> In(JN, "a", 5.0, number) == 5.0
{
  reveal In();
}
lemma ExampleDiv()
  ensures Div(6.0, 2.0) == 3.0 && Mul(6.0, 2.0) == 12.0
  ensures Nearest(2.5) == 3.0 && Nearest(-2.5) == -2.0 && Nearest(2.4) == 2.0
{
  reveal Nearest();
  reveal Div();
  reveal Mul();
}
lemma ExampleBreakEven()
  ensures BreakEven(0.5, -2.0, x => x) == 0.0 && AtLeastZero(-1.0) == 0.0
{
}

method AssertSpec(p: J, number: J -> Opt<real>, fl: real -> real)
{
  hide *;
  var o := TwinCompute(p, number, fl);
  assert o.Outside? <==> Extreme(p, number);
  assert o.Done? ==> o.d.send_amount_usd == In(p, "send_amount_usd", 1000.0, number);
  assert o.Done? ==> o.d.on_ramp_fee_usd == fl(Nearest(fl((fl(Mul(fl(In(p, "on_ramp_fee_pct", 1.0, number) / 100.0), In(p, "send_amount_usd", 1000.0, number)))) * 100.0)) / 100.0);
  assert o.Done? ==> o.d.chain_fee_usd == In(p, "chain_fee_usd", 0.01, number);
  assert o.Done? ==> o.d.off_ramp_fee_usd == fl(Nearest(fl((fl(Mul(fl(In(p, "off_ramp_fee_pct", 0.8, number) / 100.0), In(p, "send_amount_usd", 1000.0, number)))) * 100.0)) / 100.0);
  assert o.Done? ==> o.d.fx_spread_usd == fl(Nearest(fl((fl(Mul(fl(In(p, "fx_spread_pct", 0.5, number) / 100.0), In(p, "send_amount_usd", 1000.0, number)))) * 100.0)) / 100.0);
  assert o.Done? ==> o.d.float_savings_usd == (if In(p, "float_days", 0.0, number) > 0.0 then fl(Nearest(fl((fl(Mul(fl(Mul(fl(In(p, "float_savings_rate_pct", 4.0, number) / 100.0), fl(In(p, "float_days", 0.0, number) / 365.0))), In(p, "send_amount_usd", 1000.0, number)))) * 100.0)) / 100.0) else 0.0);
  assert o.Done? ==> o.d.gross_stablecoin_cost_usd == fl(Nearest(fl((fl(fl(fl(o.d.on_ramp_fee_usd + o.d.chain_fee_usd) + o.d.off_ramp_fee_usd) + o.d.fx_spread_usd)) * 100.0)) / 100.0);
  assert o.Done? ==> o.d.net_stablecoin_cost_usd == fl(Nearest(fl((if fl(o.d.gross_stablecoin_cost_usd - o.d.float_savings_usd) < 0.0 then 0.0 else fl(o.d.gross_stablecoin_cost_usd - o.d.float_savings_usd)) * 100.0)) / 100.0);
  assert o.Done? ==> o.d.gross_cost_pct == (if In(p, "send_amount_usd", 1000.0, number) > 0.0 then fl(Nearest(fl((fl(fl(Div(o.d.gross_stablecoin_cost_usd, In(p, "send_amount_usd", 1000.0, number))) * 100.0)) * 10000.0)) / 10000.0) else 0.0);
  assert o.Done? ==> o.d.net_cost_pct == (if In(p, "send_amount_usd", 1000.0, number) > 0.0 then fl(Nearest(fl((fl(fl(Div(o.d.net_stablecoin_cost_usd, In(p, "send_amount_usd", 1000.0, number))) * 100.0)) * 10000.0)) / 10000.0) else 0.0);
  assert o.Done? ==> o.d.gross_cost_bps == fl(Nearest(fl((fl(o.d.gross_cost_pct * 100.0)) * 100.0)) / 100.0);
  assert o.Done? ==> o.d.net_cost_bps == fl(Nearest(fl((fl(o.d.net_cost_pct * 100.0)) * 100.0)) / 100.0);
  assert o.Done? ==> o.d.correspondent_cost_pct == In(p, "correspondent_cost_pct", 6.0, number);
  assert o.Done? ==> o.d.correspondent_cost_usd == fl(Nearest(fl((fl(Mul(fl(In(p, "correspondent_cost_pct", 6.0, number) / 100.0), In(p, "send_amount_usd", 1000.0, number)))) * 100.0)) / 100.0);
  assert o.Done? ==> o.d.savings_vs_traditional_usd == fl(Nearest(fl((fl(o.d.correspondent_cost_usd - o.d.gross_stablecoin_cost_usd)) * 100.0)) / 100.0);
  assert o.Done? ==> o.d.savings_vs_traditional_pct == fl(Nearest(fl((fl(o.d.correspondent_cost_pct - o.d.gross_cost_pct)) * 10000.0)) / 10000.0);
  assert o.Done? ==> o.d.break_even_usd == Some(if fl(In(p, "correspondent_cost_pct", 6.0, number) - fl(fl(In(p, "on_ramp_fee_pct", 1.0, number) + In(p, "off_ramp_fee_pct", 0.8, number)) + In(p, "fx_spread_pct", 0.5, number))) > 0.0 then fl(Nearest(fl((fl(fl(In(p, "chain_fee_usd", 0.01, number) * 100.0) / fl(In(p, "correspondent_cost_pct", 6.0, number) - fl(fl(In(p, "on_ramp_fee_pct", 1.0, number) + In(p, "off_ramp_fee_pct", 0.8, number)) + In(p, "fx_spread_pct", 0.5, number))))) * 100.0)) / 100.0) else 0.0);
  assert o.Done? ==> o.d.sdg_target_pct == 3.0;
  assert o.Done? ==> o.d.meets_sdg_target == (o.d.gross_cost_pct <= 3.0);
  assert o.Done? ==> o.d.fx_markup_share_of_traditional == (if In(p, "correspondent_cost_pct", 6.0, number) > 0.0 then Some(fl(Nearest(fl((fl(fl(Div(In(p, "fx_spread_pct", 0.5, number), In(p, "correspondent_cost_pct", 6.0, number))) * 100.0)) * 10000.0)) / 10000.0)) else Nil);
  assert o.Done? ==> o.d.disambiguation == "model_stablecoin_corridor_economics models GENERIC USDC remittance corridor all-in cost (on-ramp+chain+off-ramp+FX+float savings) and break-even vs traditional MTO. It is rail-agnostic. For protocol-specific economics use: model_x402_settlement (x402 protocol), model_tempo_payment_economics (Tempo Network), model_arc_cpn_economics (Arc Protocol CPN). For cross-corridor cost benchmarking against World Bank RPW data use compare_corridor_cost.";
  assert o.Done? ==> o.d.table_version == "STABLECOIN-CORRIDOR-ECON-V1-2026";
  assert o.Done? ==> o.d.table_source == "Felix/Circle USDC corridor case study (Stripe, 2024); World Bank RPW Q1 2026 global avg 6.36%; industry on-ramp benchmark 0.5-2%; off-ramp/local-rail benchmark 0.3-1.5%; correspondent pre-funding float benchmark 2-7% annually on float balance.";
  assert o.Done? ==> o.d.regulatory_basis == "Generic USDC corridor model; World Bank RPW Q1 2026 global average (6.36%); SDG 10.c 3% target; Felix/Circle case study benchmarks (Stripe 2024)";
  assert o.Done? ==> o.d.pii_note == "ZERO PII: amounts, rates, fee percentages only. No sender, recipient, or account data enters this kernel.";
}
