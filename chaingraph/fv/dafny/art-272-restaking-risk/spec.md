# Proven properties

Partial proof.

This tool estimates restaking returns and slashing exposure from the parameters the caller supplies. It is not investment advice and reads no chain data.

Rounding note: the tool rounds with binary numbers, so a figure that lands exactly on a half cent can be rounded down where exact arithmetic rounds up. Example: with 5 ETH staked and defaults the tool shows an insurance premium of 4.72 dollars a year and the model 4.73, and figures derived from it move with it.

The properties state that an output equals a rule written in the same model.

1. The tool stops with an error exactly when the protocol is true, a number other than zero, a list or an object.
2. Each yield, fee, slashing, buffer, premium and net figure is its stated formula over the bounded inputs, rounded as the tool rounds it.
3. When the maximum slash is in range, the buffer lies between zero and the maximum slash and the delegator loss is the remainder.
4. Insurance counts as worthwhile exactly when the expected loss divided by the premium is above 1.
