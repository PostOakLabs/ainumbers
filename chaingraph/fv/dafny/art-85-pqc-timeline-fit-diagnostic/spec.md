# Proven properties

1. The model guarantees `o.inv == invScore(status)`. Pins dim_scores.inventory; complete 25, partial 12, else 0.
2. The model guarantees `o.hndl == hndlScore(shelf, inventoryComplete)`. Pins dim_scores.hndl; 25 minus 15 long or 7 medium, minus 5 without inventory, floored at 0.
3. The model guarantees `o.vendor == vendorScore(roadmap)`. Pins dim_scores.vendor; committed 25, partial 12, else 0.
4. The model guarantees `o.agility == agilityScore(maturity)`. Pins dim_scores.agility; high 25, medium 13, else 0.
5. The model guarantees `o.total == o.inv + o.hndl + o.vendor + o.agility`. Pins output_payload.total_score.
6. The model guarantees `o.grade == gradeScore(o.total)`. Pins output_payload.readiness_grade; A at 85, B at 70, C at 55, D at 40, else F.
7. The model guarantees `o.fit == milestoneFit(o.grade)`. Pins output_payload.milestone_fit; A/B on_track, C/D at_risk, else behind_schedule.
8. The model guarantees `o.recommendation == primaryRecommendation(o.grade)`. Model's short label only; tool uses different text (see the claim).
9. The model guarantees `o.deadlineFlag == (status != "complete" && euNis2)`. Pins output_payload.inventory_deadline_flag; raw status string, not the derived inventory_complete flag.
10. The model guarantees `o.doNowInventory == (status == "none" || status == "partial")`. Pins the inventory do_now action.
11. The model guarantees `o.doNowVendor == (roadmap == "none")`. Pins the vendor do_now action.
12. The model guarantees `o.doNowHndl == hndlLong`. Pins the long-shelf-life do_now action.
13. The model guarantees `o.doNowPci == pciDss`. Pins the PCI DSS do_now action.
14. The model guarantees `o.prepAgility == (maturity == "low")`. Pins the agility prepare_ahead action.
15. The model guarantees `o.prepCnsa == cnsaApplicable`. Pins the CNSA prepare_ahead action.
