# Quadratic Hieratic

Code for the paper on the decoupling of quadrat layout from quadrat form in
Egyptian cursive writing. Project brief: `Quadratic Hieratic/Brief P05
Quadratic Hieratic.md`, one level above the repository.

The claim under test is that hieratic abandoned quadrat layout well before
its sign forms lost the geometric properties that made quadrat layout
possible. Two measures carry it:

- **L, layout quadraticness.** How strongly the arrangement of signs in a
  text conforms to a square grid. Text level. Code in `layout/`.
- **A, shape affordance.** How well the sign inventory's proportions
  support quadrat composition. Inventory level. Code in `signs/`.

The finding is the difference in how L and A change over time, so the two
halves are computed identically for hieratic and for hieroglyphic writing
and compared.

## Relationship to the rest of the repository

This folder is self-contained apart from the data in the repository root.
It does not modify anything outside itself.

It deliberately does not reuse `sign_list.mat` from the complexity
pipeline. `data_prep_01_populate_sign_list.m` filters to
`schriftart == "Hieratisch"` and therefore drops every cursive
hieroglyphic sign, which is exactly the comparison this paper needs.
`quadratic_00_build_analysis_set.m` reads `aku-pal/sign_core.csv` directly
and keeps all script types.

## Running the pipeline

Scripts locate the repository root from their own file location, so they
run from any current folder. Run in order.

```matlab
run('quadratic/quadratic_00_build_analysis_set.m')

run('quadratic/signs/signs_01_extract_bounding_boxes.m')
run('quadratic/signs/signs_02_normalize_within_manuscript.m')
run('quadratic/signs/signs_03_metric_null_test.m')      % gate, see below
run('quadratic/signs/signs_04_affordance_by_period.m')
run('quadratic/signs/signs_05_class_structure.m')

run('quadratic/layout/layout_00_synthetic_pages.m')
run('quadratic/layout/layout_01_metric_calibration.m')
```

`signs_01` reads roughly 30,000 TIFFs and takes a while. The TIFFs are
gitignored and are regenerated from the SVGs with

```
python aku-pal/svg_to_tiff.py ./svgs/ht ./tiffs/ht --scale 1 --dpi 600
```

Figures are written to `figures/quadratic/` and are numbered by script:
00 uses 1 to 6, signs 01 to 05 use 11 to 54, layout uses 61 to 76.

## Two gates

**`signs_03_metric_null_test.m` decides whether the paper is testable.**
Section 5 of the brief names the serious alternative: that hieratic sign
proportions are regular because of stroke economy and the comfortable
extents of the hand, with no relation to quadrats. Discriminating requires
that A measure combinability rather than regularity. Step 03 scores A
against synthetic inventories whose affordance is known and checks that it
scores a compact non-tiling inventory low while scoring a quadrat-derived
one high. If that fails, the metric is wrong and everything downstream is
meaningless. Do not skip it.

**`layout_01_metric_calibration.m` is the same idea for L.** The brief
requires that L come out high for hieroglyphic writing, on the grounds
that a metric failing that test is wrong rather than the history being
surprising. Real plates are not in the repository yet, so the calibration
runs against synthetic pages with a known quadrat side. When real material
arrives these pages stay in the pipeline as regression tests.

## Known gaps

- **The full-height reference sign list in `signs_02` is asserted, not
  sourced.** It is the circularity the brief warns about in Section 9.
  Replace it with a classification from Gardiner's sign list or from the
  AKU-PAL grapheme metadata before any option 2 result goes in the paper.
- **No dip test.** The brief specifies Hartigan's dip test for gap
  bimodality and for the modality of normalized height and width. MATLAB
  ships none and this pipeline does not vendor one, so both fall back on
  BIC model selection, which is weaker. Add an implementation or state the
  substitution in the methods.
- **No damage flag.** The AKU-PAL core export carries none, so the damaged
  and partial sign exclusion the brief requires is a placeholder in
  `quadratic_00` that stays false until a damage field comes from Mainz.
- **Normalization option 1 is unwired.** `signs_02` reads
  `layout/layout_quadrat_side.mat` if it exists and falls back otherwise.
  The layout pipeline writes that file once it has page material, which is
  what puts L and A on the same scale.
- **The cursive hieroglyphic sample is small.** 216 Middle Kingdom and 203
  New Kingdom signs, concentrated in a handful of manuscripts, with 74 and
  46 graphemes shared with hieratic of the same epoch. That is the binding
  constraint on the controlled comparison and it is printed by
  `quadratic_00` on every run.
