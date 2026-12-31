# Proven properties

1. The model guarantees `o.sum == sumShares(shares, numeric)`. Pins output_payload.sum; NaN shares are skipped by the kernel.
2. The model guarantees `o.sum_ok == (absR(o.sum - (if mode == "bps" then 10000.0 else 100.0)) <= (if mode == "percent" then 0.001 else 0.0))`.
3. The model guarantees `o.cap_ok == !capViol(shares, numeric, (if mode == "bps" then (cap_bps as real) else (cap_bps as real) / 100.0))`.
4. The model guarantees `o.dups_ok == !hasDup(addrs)`. Pins rules.dups.pass; addresses are normalized lowercase+trim by the driver.
5. The model guarantees `o.no_blank_ok == !hasBlank(addrs)`. Pins rules.no_blank.pass; empty, 0x and the all-zero address fail.
6. The model guarantees `o.range_ok == !rangeViol(shares, numeric, (if mode == "bps" then 10000.0 else 100.0))`.
7. The model guarantees `o.addr_fmt_ok == !hasBadAddr(addrs)`. Checks normalized strings only; the tool can reject other spellings (see the claim).
8. The model guarantees `o.valid == (o.sum_ok && o.cap_ok && o.dups_ok && o.no_blank_ok && o.range_ok && o.addr_fmt_ok)`. Combines checks on normalized inputs only (see the claim).
9. The model guarantees `o.mode == mode`. Pins output_payload.mode; mode is bps or percent from the driver.
10. The model guarantees `o.recipient_count == |shares|`. Pins output_payload.recipient_count.
11. The model guarantees `o.cap_bps == cap_bps`. Pins output_payload.cap_bps echo.
12. The model guarantees `o.valid ==> o.sum_ok`. From S8; survives only if gates keep it.
