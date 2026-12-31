# Proven properties

Partial proof.

Near rounding ties the funding rate can differ in the sixth decimal, and the annual yield with it: with offshore-8h-twap, 8 hours, notional 100000, long, premium 0.02, interest 0.0000075, clamp 0.05, mark and index price 100, the tool gives a rate of 0.000007 and a yield of 0.007665, and the model gives 0.000008 and 0.00876.

The tool reads no market data and checks no earlier funding record: every figure and hash is taken as given.

It covers only inputs the driver can pass to the model; it refuses non-finite numbers, negative zero and values that are not plain data.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. A refused call lists one issue for each error, in a fixed order, and returns no rate or payment.
2. A call is valid only when the mechanism, prices, interval and other required figures pass the checks in the model.
3. The funding rate follows the chosen mechanism formula; the payment is notional times rate, signed by position side, and the direction says whether the position pays or receives.
4. Periods per year is 8760 over the interval and the implied annual yield is the rate times that, each rounded half up.
5. Mark price, index price and premium are rounded half up to six decimals, and the venue, previous hash and notes are as the model states.
