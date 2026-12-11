# Proven properties

1. The model guarantees `o.valid_input == (branch_valid && numeratorOk(is_first, threshold, incurred, remaining, newly) && 1 <= months <= monthsMax(is_first))`.
2. The model guarantees `o.numerator_cents == (if o.valid_input then SomeInt(numeratorValue(is_first, threshold, incurred, remaining, newly)) else NoInt)`.
3. The model guarantees `o.months_remaining == months`.
4. The model guarantees `o.cap_cents == (if o.valid_input then SomeInt(roundHalfUpCents(numeratorValue(is_first, threshold, incurred, remaining, newly), months)) else NoInt)`.
5. The model guarantees `!o.valid_input ==> o.cap_cents == NoInt`.
6. The model guarantees `o.valid_input ==> exists v: int :: o.cap_cents == SomeInt(v) && v >= 0`.
7. The model guarantees `o.valid_input ==> o.numerator_cents != NoInt`.
8. The model guarantees `!o.valid_input ==> o.numerator_cents == NoInt`.
