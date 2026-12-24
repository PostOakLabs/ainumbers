# Proven properties

Warning: the tool counts a missing or malformed figure as 0 and lists it under rejected_inputs. A partition with no figures therefore reconciles, and migration_complete can be true with nothing supplied. Always check rejected_inputs.

The properties state that an output equals a rule written in the same model.

1. There is one partition result per declared partition, with its label, counts, control totals and exclusions read by the rules written in the model.
2. For each partition the expected target count and value are the source figures less the exclusions, and each variance is the target figure less the expected one.
3. A partition is count complete when the count variance is 0, value complete when the value variance is within the tolerance either way, and complete when both hold.
4. The sampling fields and all displayed amounts follow from the inputs.
5. The tolerance, currency, migration identifier and as_of date are read by the rules written in the model.
6. The number of partitions with a variance and the aggregate count and value variances are the counts and sums over the partitions, and aggregate_complete is true exactly when the count variance is 0 and the value variance is within tolerance.
7. all_partitions_complete needs at least one partition and every partition complete; partition_inconsistent is true exactly when there is more than one partition, the aggregate reconciles and some partition does not.
8. The declared transformation rules, the number of observed changed fields and the list of undeclared fields follow from the inputs.
9. migration_complete is true exactly when all partitions are complete, there is no inconsistency, no undeclared field and no partition verified only by sampling.
10. rejected_inputs, every sentence of the rationale and the note follow from the inputs by the rules written in the model.
