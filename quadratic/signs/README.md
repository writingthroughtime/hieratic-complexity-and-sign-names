# signs: A, shape affordance

Measures whether the sign inventory's proportions support quadrat
composition. Inventory level, so tokens are aggregated to graphemes before
scoring.

## Scripts, in order

| File | Does | Writes |
|---|---|---|
| `signs_01_extract_bounding_boxes.m` | ink bounding box, ink area, aspect, fill ratio, per sign image | `signs_bounding_boxes.mat` |
| `signs_02_normalize_within_manuscript.m` | all three reference units from Section 9 of the brief | `signs_normalized.mat` |
| `signs_03_metric_null_test.m` | the gate: does A reject the Section 5 null | nothing, it is a check |
| `signs_04_affordance_by_period.m` | A per epoch and script, bootstrap intervals, genre test | `signs_affordance.mat`, two CSVs |
| `signs_05_class_structure.m` | mixture models on normalized height and width | `signs_class_structure.mat` |

## Functions

| File | Does |
|---|---|
| `quadrat_slots.m` | canonical slot proportions, from the Unicode Egyptian Hieroglyph Format Controls grammar |
| `slot_fit_residuals.m` | distance from each sign to its nearest slot, the regularity component |
| `complementarity_index.m` | whether the inventory contains partners that complete a square, the component that rejects the null |
| `synthetic_inventory.m` | inventories with known affordance, for the gate |

## The two components of A, and why they are reported separately

`slot_fit_residuals` measures regularity. An inventory of uniformly compact
signs that cannot tile scores well on it, which is the Section 5 null, so
it cannot carry the argument alone.

`complementarity_index` measures whether a square can actually be filled.
The test is geometric rather than class based: a sign counts as having a
partner only when combined dimensions reconstruct a unit square, by one of
four routes (solo, stacked, side by side, quartered). An earlier version
assigned signs to slot classes and counted class members, which passes the
compact null, because a class large enough to tile with itself is assumed
to tile. That version was wrong and the geometric test replaced it.

Expected gate values at tolerance 0.12, verified against an independent
reimplementation:

| inventory | median residual | complementarity |
|---|---|---|
| quadratic (positive control) | 0.05 | 0.95 |
| compact (the Section 5 null) | 0.22 | 0.03 |
| uniform | 0.24 | 0.33 |
| onlyhalves | 0.05 | 0.96 |
| nopartners | 0.16 | 0.44 |

Separation peaks near tolerance 0.10 to 0.13 and collapses above roughly
0.18, where the compact null starts to satisfy the quarter route. Keep the
primary tolerance below that ceiling and report it in the methods.
