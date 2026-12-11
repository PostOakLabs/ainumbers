# Proven properties

1. The model guarantees `o.benchmark_yield == linearYield(x0, y0, x1, y1, x)`.
2. The model guarantees `o.g_spread_bp == round6((bond_yield - o.benchmark_yield) * 100.0)`. Pins the G-spread in basis points, half-up to six decimals.
