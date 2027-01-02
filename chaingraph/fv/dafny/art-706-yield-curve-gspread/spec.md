# Proven properties

1. The model guarantees `o.benchmark_yield == linearYield(x0, y0, x1, y1, x)`. Covers linear interpolation only, not the tool's cubic option (see the claim).
2. The model guarantees `o.g_spread_bp == round6((bond_yield - o.benchmark_yield) * 100.0)`. Covers linear interpolation only; tie rounding can differ (see the claim).
