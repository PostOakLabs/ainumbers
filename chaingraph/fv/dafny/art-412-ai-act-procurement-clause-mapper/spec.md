# Proven properties

Properties marked [independent] relate output fields to each other or to the size of the input, without using the model's own rule functions. The others state that an output equals a rule written in the same model.

1. The tool does not refuse.
2. The risk tier check passes exactly when the trimmed, lower-cased tier is high-risk or light.
3. The tier, template and clause list are the fixed values for that tier, and are null or empty for any other.
4. The variable map carries the lower-cased tier and the trimmed deployment context, and the check detail follows the check.
5. The source address, licence mode, legal notice and disclaimer are fixed.
6. [independent] The template is null exactly when the tier is null.
7. [independent] The clause list is empty exactly when the template is null.
8. [independent] A non-empty clause list starts with transparency.
