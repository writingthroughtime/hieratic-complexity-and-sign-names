# layout: L, layout quadraticness

Measures how strongly the arrangement of signs in a text conforms to a
square grid. Text level.

**No page material is in the repository yet.** What is here is the metric
implementation and its calibration against synthetic pages, which is the
work that can be done before plates are acquired and binarized. The
autofacsimile tool (P06) is the enabling infrastructure for the real
version, and the layout study is its first application.

## Scripts

| File | Does | Writes |
|---|---|---|
| `layout_00_synthetic_pages.m` | four pages with known quadrat side: strict quadrat, running line, loose quadrat, columns | `layout_synthetic_pages.mat` |
| `layout_01_metric_calibration.m` | all four L definitions on those pages, agreement and period recovery | `layout_calibration.mat`, CSV |

## Functions, one per metric in the brief

| File | Metric | Role |
|---|---|---|
| `ink_profile.m` | shared | one-dimensional ink density along the writing axis |
| `profile_periodicity.m` | 1 | peak power at s relative to baseline. No segmentation needed, so built first |
| `gap_bimodality.m` | 2 | are inter-group gaps two classes. Robustness check |
| `boundary_phase_concentration.m` | 3 | concentration of boundaries modulo s. Robustness check |
| `vertical_cooccurrence.m` | 4 | how often a window of width s holds stacked blobs. Most interpretable |

## Two rules the code enforces

**s is never estimated from sign positions.** `profile_periodicity` takes
the quadrat side as an argument and never searches for it. Estimating s
from the positions whose periodicity is being tested makes the test
circular, so s comes from line spacing for texts in horizontal lines and
from column width for texts in columns. `layout_01` checks recovery by
scoring a range of candidate periods, which is a diagnostic rather than
the measurement.

**Columns and horizontal lines are handled separately.** In columns the
quadrat sequence runs down the column and s is column width. In lines it
runs along the line and s is line height. Middle Kingdom literary material
includes both, so pooling them is not available.

## Next step

Add `layout_02_real_pages.m` once plates are binarized. It should estimate
s per text from line spacing or column width, run the same four metrics,
and write a table mapping text to s into `layout_quadrat_side.mat`.
`signs_02_normalize_within_manuscript.m` already reads that file if it
exists, which is what enables normalization option 1 and puts L and A on
the same scale.
