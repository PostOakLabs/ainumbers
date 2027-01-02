# Proven properties

A collection call placed later on the same day as a phone conversation about the debt is not flagged, although the rule counts that day as the first day of the seven-day quiet period, and a call on the first day after the period ends is wrongly flagged. The tool does not decide whether a call breaks the rule.

The properties state that an output equals a rule written in the same model.

1. The number of debts checked and the numbers with each presumption.
2. The output debts are exactly the debt IDs of the calls with a readable time, each once, in ascending order of their text codes. For each debt the seven-in-seven list and the quiet-period list hold exactly the calls picked by rules written in the model over that debt's calls in time order, in that order; the call count is that of the debt ID, each presumption flag holds exactly when its list is not empty, reported seven-in-seven counts exceed seven and reported quiet-period offsets are one through seven days.
3. The invalid call positions, the applied time zone offset, the window length and the fixed texts.
