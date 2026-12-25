# Proven properties

Complete refers only to the tool's five inputs. It does not cover all Annex I obligations or show that self-assessment is available.

It covers only inputs where policy_parameters is an object and its numbers are finite and not negative zero.

The properties state that an output equals a rule written in the same model.

1. "sbom_present" is a gap unless its answer is the boolean true; a missing answer or any other value counts as a gap.
2. "sbom_machine_readable" is a gap unless its answer is the boolean true.
3. "top_level_deps_covered" is a gap unless its answer is the boolean true.
4. "vuln_handling_policy_present" is a gap unless its answer is the boolean true.
5. "secure_by_default" is a gap unless its answer is the boolean true.
6. A route of "self_assessment", "eu_type_examination" or "full_quality_assurance" creates no gap and is returned unchanged.
7. With any other or missing route, "conformity_route" is listed as the last gap and the returned route is null.
8. annex1_complete is true exactly when there are no gaps.
9. Gaps are listed without repeats, in the order of the checks above, and there are at most six.
