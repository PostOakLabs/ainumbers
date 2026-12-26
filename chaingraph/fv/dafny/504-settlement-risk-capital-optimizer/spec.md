# Proven properties

Partial proof.

This proof covers the tool's logic in exact arithmetic. The tool itself uses ordinary computer arithmetic, which rounds. When a value lands almost exactly on a limit, the tool can give a different result from the one proved here. The square root is also supplied by the proof's test harness and taken as given, and a missing input object is treated as empty. A cet1_ratio or cost_of_capital that is zero or unreadable is replaced by the default without saying so, and an unknown rating or settlement type gets a default treatment. The tool throws an error on some inputs. Inputs where notional_usd, cet1_ratio or cost_of_capital is infinite or larger in size than 9007199254740991 are outside the proof. Only the letters A to Z are changed to lower case, so a rating or settlement type with an accented capital letter can be shown differently. A rating or settlement type that is a built-in JavaScript property name, such as constructor, makes the tool give different results from the proof.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The tool throws or the input is outside the model exactly under the stated conditions; otherwise each row and each total is the stated formula rounded to two places, the ratios fall back to their defaults, the verdict follows the portfolio saving in basis points, and each row carries the stated flags.
