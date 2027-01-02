# Proven properties

1. The model guarantees `o.notional == entry * size`. Pins output_payload.notional before round6.
2. The model guarantees `o.imr_pct == venueIMR(venue, leverage) * 100.0`. Pins output_payload.imr_pct before round4.
3. The model guarantees `o.mmr_pct == (if has_mmr_override then mmr_override else venueMMR(venue, leverage)) * 100.0`. Pins output_payload.mmr_pct before round4.
4. The model guarantees `o.initial_margin == o.notional * venueIMR(venue, leverage)`. Pins output_payload.initial_margin before round6.
5. The model guarantees `o.maintenance_threshold == o.notional * (if has_mmr_override then mmr_override else venueMMR(venue, leverage))`. Pins output_payload.maintenance_threshold before round6.
6. The model guarantees `o.unrealized_pnl == pnlFor(side, mark, entry, size)`. Pins output_payload.unrealized_pnl before round6.
7. The model guarantees `o.margin_balance == o.initial_margin + o.unrealized_pnl`. Pins output_payload.margin_balance before round6.
8. The model guarantees `o.liq_price == liqFor(side, entry, leverage, if has_mmr_override then mmr_override else venueMMR(venue, leverage))`. Pins output_payload.liq_price before round6.
9. The model guarantees `o.distance_to_liq_pct == distanceFor(side, o.liq_price, mark)`. Pins output_payload.distance_to_liq_pct before round4.
10. The model guarantees `o.buffer == o.margin_balance - o.maintenance_threshold`. Pins output_payload.buffer before round6.
11. The model guarantees `o.buffer_pct == bufferPctOf(o.buffer, o.maintenance_threshold)`. Pins output_payload.buffer_pct before round4.
12. The model guarantees `o.health == healthFor(o.buffer_pct)`. This is the model's own rule; the tool can differ at zero buffer (see the claim).
13. The model guarantees `o.cross_applicable == (mode == "cross" && side == "short" && spot_offset > 0.0)`. Pins whether output_payload.cross_margin_efficiency is an object or null.
14. The model guarantees `o.hedge_offset == (if o.cross_applicable then spot_offset * absReal(correlation) else 0.0)`. Pins cross_margin_efficiency.hedge_offset before round2.
15. The model guarantees `o.effective_margin == (if o.cross_applicable then o.initial_margin + o.hedge_offset else 0.0)`. Pins cross_margin_efficiency.effective_margin before round2.
16. The model guarantees `o.effective_buffer == (if o.cross_applicable then o.effective_margin + o.unrealized_pnl - o.maintenance_threshold else 0.0)`. Pins cross_margin_efficiency.effective_buffer before round2.
17. The model guarantees `o.health == "RED" ==> o.buffer_pct <= 100.0`. Monotone health direction; survives if gates keep it.
