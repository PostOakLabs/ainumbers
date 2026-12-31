# Proven properties

Properties marked [independent] relate output fields to each other or to the size of the input, without using the model's own rule functions. The others state that an output equals a rule written in the same model.

1. The tool refuses exactly when there is no input object, the edge list is not a list, or a needed edge is empty.
2. The contaminated lot code is echoed unchanged.
3. The sources are the from side of every edge that ends at the contaminated lot, when tracing backwards is asked for.
4. The recipients are the to side of every edge that starts at the contaminated lot, when tracing forwards is asked for.
5. [independent] The traced count equals the number of sources plus the number of recipients.
6. A record is listed as a source exactly when some edge gives it under the source rule.
7. A record is listed as a recipient exactly when some edge gives it under the recipient rule.
8. [independent] Neither list is longer than the input edge list.
