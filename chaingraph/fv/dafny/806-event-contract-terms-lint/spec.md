# Proven properties

Only the policy items you declare are checked, plus one always-on check on release visibility after a discretionary early close. An empty policy, or a policy that is not an object, checks nothing else, so the result can be PASS. The tool lints declared terms; it does not read the contract.

The properties state that an output equals a rule written in the same model.

1. The request is refused, with the stated reason and field, for an unknown profile, an invalid date, missing terms, a bad or identifier-like label, the first invalid term field, or an unknown or invalid policy item.
2. Otherwise the profile, date, label and venue label are reported from the input.
3. There is one finding entry per declared policy item (and the release visibility check when it applies), in order, with FINDING or PASS by the stated rule.
4. Each entry's rule key and basis follow from the profile.
5. The issues are the items with a finding, and the verdict is FAIL, PASS_WITH_FINDINGS or PASS from them.
