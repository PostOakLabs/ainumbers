# Proven properties

Partial proof.

The tool moves a deadline off a declared holiday only when roll_weekends is on; with it off, holidays listed are not applied. The tool also accepts impossible dates such as 2026-13-01 and gives them a status; those, and text with non-ASCII characters, are outside the proof. Rolling stops after 400 checked days and reports the next day even if it is a holiday. 4,225 inputs were tried: 225 were outside the proof and the other 4,000 matched the tool, including the compliance flags. It is not legal advice and does not check that any date, holiday list or court rule supplied is right.

Most of its properties state that an output equals a rule written in the same model.

1. Every output field, including the compliance flags, equals a second definition of the same rules written in the same model: rolled dates, days remaining, status bands, conflicts, summary counts, the gate, refusals and rejected inputs.
