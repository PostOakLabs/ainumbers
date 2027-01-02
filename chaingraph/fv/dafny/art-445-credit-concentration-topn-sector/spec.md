# Proven properties

Extremely large amounts can overflow the total. With amounts near 1e307 the tool shows the total as Infinity, and with still larger amounts it shows a total of zero and reports an empty portfolio. The proof does not cover these amounts. Missing data can give a calm result. A missing or unreadable amount counts as zero, a row with no name is left out entirely, a missing sector becomes unclassified, and a declared limit of 0 is replaced by the default (10 for single names, 25 for sectors). An empty or missing exposure list gives a zero total and no breach.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The fields that can differ are top_n_exposures.pct_of_portfolio, sector_totals.amount, sector_totals.pct_of_portfolio, sector_hhi, single_name_hhi, portfolio_total, single_name_breaches.length, sector_breaches.length, single_name_breaches.name, single_name_breaches.pct_of_portfolio, sector_breaches.sector, sector_breaches.pct_of_portfolio, sector_totals.sector, worst_sector. In the comparison run 757 of 6000 distinct inputs differed, all explained by rounding. Example: a single amount of 1.005 is shown as a total of 1, with a share of 100.5 per cent, where exact arithmetic gives 1.01 and 99.5.

The properties state that an output equals a rule written in the same model.

1. The total is the sum of the amounts of the named exposures, rounded to 2 places; the top-N count and both limits follow the declared values or their defaults.
2. The top list holds the named exposures largest amount first, ties in input order, cut to the top-N count, each with its share of the total.
3. The sector list holds one entry per sector, largest rounded amount first, ties in order of first appearance, each with its amount and share.
4. The single-name and sector concentration indexes are the sums of squared shares times 10000, rounded.
5. The single-name breaches are exactly the names whose share is above the limit, in the same order as the top list; the sector breaches are exactly the sectors above the sector limit, in list order.
6. The worst single name and worst sector are the first of each ordering, or none when the list is empty.
