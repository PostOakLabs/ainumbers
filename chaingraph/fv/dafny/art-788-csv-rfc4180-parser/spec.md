# Proven properties

Partial proof.

Most of its properties state that an output equals a rule written in the same model.

It does not prove that the parsed records equal the fields of the text for every input, in particular text with quotes.

It covers only plain JSON inputs whose bound settings, when text, are at most 15 characters long.

The properties state that an output equals a rule written in the same model.

1. When a parse is refused, the error, detail and empty results agree with each other, and the size and type refusals follow the input.
2. Row and column counts stay within the bounds and every record has the same number of columns.
3. The column summary, the sanitised export rows, the serialised text and the injection warnings follow the parsed records.
