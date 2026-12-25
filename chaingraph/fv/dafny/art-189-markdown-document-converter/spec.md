# Proven properties

Partial proof.

The tool can hang, and never return a result, on some inputs that contain a Unicode line separator (U+2028) or paragraph separator (U+2029), for example a heading line with one. Remove those characters before using the tool. The model marks such inputs and says nothing about their output.

Most of its properties state that an output equals a rule written in the same model.

It does not prove the content of html or plain_text, or the counts in stats beyond the limits listed; these are only compared by testing.

It does not cover input_sha256, html_sha256 or plain_text_sha256 as SHA-256 values: the hash routine is supplied to the model from outside and is not proved.

The proof does not show that the HTML is safe to display.

The properties state that an output equals a rule written in the same model.

1. The model marks an input as one that does not finish only when it contains a Unicode line or paragraph separator.
2. The digest basis label.
3. The html is empty only for blank input, and then plain_text is empty and every count is zero.
4. Limits on the counts of headings, tables, code blocks and words.
