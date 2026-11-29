# Proved properties: annual percentage rate per 12 CFR 1026 Appendix J

The model (`model.dfy`) formalizes the actuarial method for the annual
percentage rate defined in Appendix J of Regulation Z (12 CFR 1026 Appendix J):
a total-of-payments equation solved for the periodic rate by bisection over a
sign-change bracket, with an IEEE-754 rounding-error model for the shipped
kernel's binary64 arithmetic. Each property below is discharged by mechanical
proof in Dafny 4.11.0. The floating-point relative error at each arithmetic
operation is a declared axiom (the standard unit-roundoff model of IEEE
arithmetic); it is listed under `assumptions` in `proof-record.json`.

1. Bisection termination and bracket preservation: the bisection procedure terminates and returns a bracket contained in the initial sign-change bracket, preserving a non-negative value at the left edge and a non-positive value at the right edge, with width exactly the initial width divided by 2 to the power of the step count.
2. Root uniqueness: within the searched range the balance function is strictly decreasing, so it has at most one root.
3. Root containment: every root of the balance function lies inside the bracket the procedure returns.
4. Reported-rate error bound: the bracket midpoint is within half the bracket width of any root, and the reported rate differs from the true annual percentage rate by at most the number of unit periods per year times 100 times half the bracket width, in percentage points.
5. Regulation tolerance met: with 20 bracket halvings at 12 periods per year, the reported-rate error bound falls below 0.125 percentage points, the general tolerance in 12 CFR 1026.22(a)(2).
6. Iteration-order invariance: the present value of a leg is invariant under any permutation of its payment sequence, so an implementation whose answer depends on traversal order computes something Appendix J does not define.
7. Floating-point accumulation bound: after k independent IEEE-754 roundings, each with relative error within the unit roundoff u, the compounded relative error is bounded by 2*k*u whenever k*u is at most 0.5.
8. Absolute-error translation: for a quantity of known magnitude cap, the accumulated relative error translates into an absolute error of at most cap times 2*k*u.
9. Deployed-kernel tolerance: under a conservative structural operation-count model of the shipped kernel's present-value and rate evaluation at a representative worst case (480 payments, 480 full periods, 12 periods per year, 20 bracket halvings, rate capped at 2000 percent), the sum of the bracket-width error term and the floating-point rounding term stays below the 0.125 percentage-point tolerance of 12 CFR 1026.22(a)(2).

Boundary of the claim: properties 1 through 6 are proved over exact rationals
for the Dafny model. Properties 7 through 9 bind the model's IEEE-754 error
model to a structural operation-count formula for the shipped kernel, and the
link from that model to the shipped JavaScript is measured by differential
testing, not proved. The known divergence: the shipped kernel compounds the
odd-days fraction where Appendix J prescribes simple interest on the fraction,
which overstates the APR by up to 5.56 percentage points at 1247.4 percent
APR, breaching the tolerance from roughly 200 percent APR upward when the
odd-days fraction is near-full; at ordinary rates the deviation is immaterial,
and the kernel reproduces all four worked transactions the regulation itself
publishes exactly at two decimals.
