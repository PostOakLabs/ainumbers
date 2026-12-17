# Proven properties

1. The model guarantees `o.holdings_value == sumSeq(o.line_base)`. Pins holdings_value as the sum of the per-line BASE values, not the local ones.
2. The model guarantees `|o.line_base| == |qty|`. Pins one base value per holding line.
3. The model guarantees `|o.line_local| == |qty|`. Pins one local value per holding line.
4. The model guarantees `o.holdings_value == holdingsSumFrom(qty, price, hfx, 0)`. Pins quantity x price x supplied FX, in that order.
5. The model guarantees `o.accrued_income_total == accBaseSum(acc, 0, 0)`. Pins the income side of the accrual split.
6. The model guarantees `o.accrued_expense_total == accBaseSum(acc, 1, 0)`. Pins the expense side of the accrual split.
7. The model guarantees `o.liabilities_total == liabSumFrom(liab_amt, liab_fx, 0)`. Pins liability amount x supplied FX.
8. The model guarantees `o.total_assets == o.holdings_value + o.accrued_income_total`. Pins total_assets = holdings + accrued income.
9. The model guarantees `o.total_liabilities == o.liabilities_total + o.accrued_expense_total`. Pins total_liabilities = liabilities + accrued expense.
10. The model guarantees `o.net_assets == o.total_assets - o.total_liabilities`. Pins net_assets as the signed difference.
11. The model guarantees `o.shares_fixed == shares`. Pins the shares_outstanding echo.
12. The model guarantees `o.structural == (shares <= 0)`. Pins the structural guard at shares_outstanding <= 0.
13. The model guarantees `(o.nav == NoInt) == o.structural`. Pins nav_per_share null exactly when the structural guard fires.
14. The model guarantees `!o.structural ==> o.nav == HasInt(roundFixed(divFixed(o.net_assets, shares), places, mode_code))`. Pins NAV per share as net assets over shares, rounded at the declared places and mode.
