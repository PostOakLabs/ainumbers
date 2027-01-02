# Proven properties

Partial proof.

At an exact tie with the threshold the tool can report an outlier where exact arithmetic does not. For example, parallel up 0, parallel down -0.07, projected NII 1 and threshold 7 gives nii_outlier true in the tool and false exactly.

delta_nii_pct_of_nii can also differ from exact rounding by 0.01.

It covers only inputs where the two NII changes and the projected NII have at most two decimals and are no larger than 1 billion in size, and the threshold is at most 100 with at most two decimals.

Most of its properties state that an output equals a rule written in the same model.

The properties state that an output equals a rule written in the same model.

1. The tool stops with an error exactly when the input is missing or null, or nii_shock or baseline is null.
2. worst_delta_nii is the smaller of the two changes, and projected_nii and sot_nii_threshold_pct are returned as read.
3. threshold_set is true exactly when the threshold is above 0.
4. nii_outlier is true exactly when a threshold is set, projected NII is above 0 and the fall times 100 is more than the threshold times projected NII; the rounded percentage is not used for this.
5. With projected NII not above 0 the percentage is 0; otherwise it has two decimals and is the fall as a percentage of projected NII, rounded half up.
