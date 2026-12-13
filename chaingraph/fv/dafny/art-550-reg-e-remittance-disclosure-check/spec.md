# Proven properties

1. The model guarantees `o.sufficient == (send_ok && fees_ok && rate_ok && disclosed_ok)`.
2. The model guarantees `!o.sufficient || (o.net_cents == send_cents - fees_cents)`.
3. The model guarantees `!o.sufficient || (o.recomputed_cents == Recompute(send_cents - fees_cents, rate_e6))`.
4. The model guarantees `!o.sufficient || ((o.recomputed_cents as real) <= ((send_cents - fees_cents) as real) * (rate_e6 as real) / 1000000.0 + 0.5)`.
5. The model guarantees `!o.sufficient || (((send_cents - fees_cents) as real) * (rate_e6 as real) / 1000000.0 + 0.5 < (o.recomputed_cents as real) + 1.0)`.
6. The model guarantees `!o.sufficient || (o.discrepancy_cents == disclosed_cents - o.recomputed_cents)`.
7. The model guarantees `!o.sufficient || (o.disclosure_consistent == (o.discrepancy_cents == 0))`.
8. The model guarantees `o.sufficient || (o.net_cents == 0 && o.recomputed_cents == 0 && o.discrepancy_cents == 0 && !o.disclosure_consistent)`.
9. The model guarantees `o.send_cents == send_cents && o.fees_cents == fees_cents && o.rate_e6 == rate_e6 && o.disclosed_cents == disclosed_cents`.
10. The model guarantees `o.rate_ok == rate_ok && o.disclosed_ok == disclosed_ok && o.as_of == as_of`.
