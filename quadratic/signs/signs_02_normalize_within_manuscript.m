%% signs_02_normalize_within_manuscript.m
% ========================================================================
%  QUADRATIC HIERATIC PIPELINE - SIGNS STEP 2:  normalization
% ========================================================================
% Puts every sign on a per-manuscript scale so that dimensions are
% comparable across texts written at different sizes. A depends entirely
% on this step, so all three reference units from the brief are computed
% and carried forward together rather than one being chosen here.
%
% REFERENCE UNITS, in the brief's order of preference:
%   option 1  line height or column width of the source
%             Closest to the layout unit and puts L and A on one scale.
%             Supplied by the layout pipeline, which does not have page
%             material yet, so this script reads an optional table if one
%             exists and leaves the column empty otherwise.
%   option 2  per-manuscript median height of a fixed reference set of
%             full-height signs. Computable from sign images alone. The
%             reference set must come from an independent classification,
%             or the definition is circular.
%   option 3  per-manuscript median sign height. Most robust and least
%             interpretable, since the median moves when the class mix
%             differs by period or genre.
%
% Normalize within manuscript, then pool. Never pool first.
%
% Requires: signs_bounding_boxes.mat   (step 01)
% Optional: layout/layout_quadrat_side.mat  with a table mapping text -> s
% Writes:   quadratic/signs/signs_normalized.mat

clc; close all;
set(groot, 'defaultAxesFontName', 'Times New Roman');

%% ---- paths -------------------------------------------------------------
signsRoot = fileparts(mfilename('fullpath'));
quadRoot  = fileparts(signsRoot);
repoRoot  = fileparts(quadRoot);
addpath(quadRoot, signsRoot, fullfile(quadRoot,'layout'));

boundingBoxFile = fullfile(signsRoot, 'signs_bounding_boxes.mat');
quadratSideFile = fullfile(quadRoot, 'layout', 'layout_quadrat_side.mat');
normalizedFile  = fullfile(signsRoot, 'signs_normalized.mat');

%% ---- knobs -------------------------------------------------------------
% Reference set for option 2. These are graphemes conventionally drawn at
% full quadrat height in hieroglyphic typesetting, so their median height
% approximates the quadrat side within a manuscript.
%
% PROVISIONAL. This list is asserted rather than sourced, which is exactly
% the circularity the brief warns about. Replace it with a full-height
% classification taken from Gardiner's sign list or from the AKU-PAL
% grapheme metadata before any result from option 2 goes in the paper.
fullHeightReferenceSigns = ["A1","A2","A40","A17","B1","M17","S29","R8","P6","Y3"];

minSignsPerText      = 10;   % texts below this get no per-text reference
minReferenceSigns    = 3;    % reference signs needed for option 2 in a text
trimExtremeAspect    = 8;    % drop signs with aspect outside [1/x, x]
minFillRatio         = 0.02; % drop near-empty boxes, likely bad records

saveFigures    = true;
figureFolder   = fullfile(repoRoot, 'figures', 'quadratic');
figurePosition = [1 1 20 12]*2;

%% ---- load --------------------------------------------------------------
load(boundingBoxFile, 'boxes');
fprintf('Loaded %d measured signs\n', height(boxes));

% Record-quality filters, applied before any reference unit is computed so
% that a bad box cannot move a manuscript's median.
beforeCleaning = height(boxes);
boxes = boxes(boxes.aspect >= 1/trimExtremeAspect & boxes.aspect <= trimExtremeAspect, :);
boxes = boxes(boxes.fill_ratio >= minFillRatio, :);
fprintf('After aspect and fill filters: %d signs (%d dropped)\n', ...
    height(boxes), beforeCleaning - height(boxes));

%% ---- per-text reference units -----------------------------------------
[textGroup, textNames] = findgroups(boxes.text);
nTexts = numel(textNames);

referenceTable = table;
referenceTable.text          = textNames;
referenceTable.n_signs       = splitapply(@numel,  boxes.box_height, textGroup);
referenceTable.median_height = splitapply(@median, boxes.box_height, textGroup);

% Option 2: median height of the full-height reference signs in this text.
isReferenceSign = ismember(boxes.mdc, fullHeightReferenceSigns);
referenceTable.n_reference      = splitapply(@(v) sum(v), double(isReferenceSign), textGroup);
referenceTable.reference_height = nan(nTexts, 1);

for iText = 1:nTexts
    textRows = textGroup == iText & isReferenceSign;
    if sum(textRows) >= minReferenceSigns
        referenceTable.reference_height(iText) = median(boxes.box_height(textRows));
    end
end

% Option 1: quadrat side from the layout pipeline, if it has produced one.
referenceTable.quadrat_side = nan(nTexts, 1);
if isfile(quadratSideFile)
    loaded = load(quadratSideFile);
    if isfield(loaded, 'quadratSide') && istable(loaded.quadratSide)
        [sideFound, sideLoc] = ismember(referenceTable.text, loaded.quadratSide.text);
        referenceTable.quadrat_side(sideFound) = loaded.quadratSide.s(sideLoc(sideFound));
        fprintf('Option 1 available for %d of %d texts (from the layout pipeline)\n', ...
            sum(sideFound), nTexts);
    end
else
    fprintf(['Option 1 unavailable: %s does not exist yet.\n' ...
             '  The layout pipeline writes it once page material is in hand.\n'], quadratSideFile);
end

% Texts too small to support any per-manuscript reference are marked here
% rather than dropped, so the count stays visible.
referenceTable.usable = referenceTable.n_signs >= minSignsPerText;

fprintf('\nReference units available, of %d texts:\n', nTexts);
fprintf('  option 1, quadrat side           %4d\n', sum(isfinite(referenceTable.quadrat_side)));
fprintf('  option 2, full-height reference  %4d\n', sum(isfinite(referenceTable.reference_height)));
fprintf('  option 3, median sign height     %4d\n', sum(isfinite(referenceTable.median_height)));
fprintf('  texts with at least %d signs      %4d\n', minSignsPerText, sum(referenceTable.usable));

%% ---- apply normalization ----------------------------------------------
% Three normalized copies of width and height, one per reference unit.
% Downstream scripts choose which to treat as primary and which as the
% robustness check, so nothing is discarded here.
boxes.ref_quadrat_side     = referenceTable.quadrat_side(textGroup);
boxes.ref_reference_height = referenceTable.reference_height(textGroup);
boxes.ref_median_height    = referenceTable.median_height(textGroup);

boxes.w_opt1 = boxes.box_width  ./ boxes.ref_quadrat_side;
boxes.h_opt1 = boxes.box_height ./ boxes.ref_quadrat_side;
boxes.w_opt2 = boxes.box_width  ./ boxes.ref_reference_height;
boxes.h_opt2 = boxes.box_height ./ boxes.ref_reference_height;
boxes.w_opt3 = boxes.box_width  ./ boxes.ref_median_height;
boxes.h_opt3 = boxes.box_height ./ boxes.ref_median_height;

% Primary normalization for the rest of the pipeline. Option 2 wherever it
% exists, option 3 as the fallback, which keeps the interpretable unit
% where it is available without losing the small texts.
boxes.w_norm = boxes.w_opt2;
boxes.h_norm = boxes.h_opt2;
boxes.norm_source = repmat("option2", height(boxes), 1);

fallbackRows = ~isfinite(boxes.w_norm) | ~isfinite(boxes.h_norm);
boxes.w_norm(fallbackRows) = boxes.w_opt3(fallbackRows);
boxes.h_norm(fallbackRows) = boxes.h_opt3(fallbackRows);
boxes.norm_source(fallbackRows) = "option3";

normalized = boxes(isfinite(boxes.w_norm) & isfinite(boxes.h_norm), :);

fprintf('\nNormalized %d of %d signs  (option2 %d, option3 %d)\n', ...
    height(normalized), height(boxes), ...
    sum(normalized.norm_source == "option2"), sum(normalized.norm_source == "option3"));

save(normalizedFile, 'normalized', 'referenceTable', 'fullHeightReferenceSigns');
fprintf('Saved %s\n', normalizedFile);

%% ---- agreement between reference units ---------------------------------
% Options 2 and 3 should correlate strongly across texts. A weak
% correlation means the reference sign set is not behaving as a full-height
% class, which would invalidate option 2 rather than option 3.
bothAvailable = isfinite(referenceTable.reference_height) & isfinite(referenceTable.median_height);
referenceCorrelation = corr(referenceTable.reference_height(bothAvailable), ...
                            referenceTable.median_height(bothAvailable));
fprintf('\nOption 2 against option 3 across %d texts: r = %.3f\n', ...
    sum(bothAvailable), referenceCorrelation);
fprintf('  Ratio of reference height to median height: median %.2f, IQR %.2f\n', ...
    median(referenceTable.reference_height(bothAvailable) ./ referenceTable.median_height(bothAvailable)), ...
    iqr(referenceTable.reference_height(bothAvailable) ./ referenceTable.median_height(bothAvailable)));

%% ---- figures -----------------------------------------------------------
if saveFigures && ~exist(figureFolder, 'dir'); mkdir(figureFolder); end

hieraticRows = normalized.script == "hieratic";
cursiveRows  = normalized.script == "cursive_hieroglyphic";

%% ======================================================================
%  FIG 21  Reference unit agreement across texts
% ======================================================================
figure(21); clf;
set(gcf, 'Name', 'Fig 21: Reference unit agreement', ...
         'Units', 'centimeters', 'Position', figurePosition);

scatter(referenceTable.median_height(bothAvailable), ...
        referenceTable.reference_height(bothAvailable), 20, ...
        referenceTable.n_signs(bothAvailable), 'filled'); hold on;
unityLine = [0 max(referenceTable.reference_height(bothAvailable))];
plot(unityLine, unityLine, 'k--', 'DisplayName', 'unity');
colorbarHandle = colorbar; colorbarHandle.Label.String = 'signs in text';
xlabel('option 3: per-text median sign height (px)');
ylabel('option 2: per-text full-height reference median (px)');
title(sprintf('Reference units agree across texts (r = %.3f)', referenceCorrelation));
grid on; box off; hold off;

%% ======================================================================
%  FIG 22  Normalized height, the three reference units compared
% ======================================================================
% If the choice of reference unit changes where the modes sit, then A is
% an artifact of normalization and the dual reporting the brief requires
% is doing real work.
figure(22); clf;
set(gcf, 'Name', 'Fig 22: Normalized height by reference unit', ...
         'Units', 'centimeters', 'Position', figurePosition);

heightEdges = linspace(0, 2, 120);
histogram(normalized.h_opt2(hieraticRows), heightEdges, 'Normalization', 'pdf', ...
    'EdgeColor', 'none', 'FaceColor', [0.35 0.45 0.60], 'DisplayName', 'option 2'); hold on;
histogram(normalized.h_opt3(hieraticRows), heightEdges, 'Normalization', 'pdf', ...
    'EdgeColor', 'none', 'FaceColor', [0.80 0.35 0.36], 'FaceAlpha', 0.55, ...
    'DisplayName', 'option 3');
if any(isfinite(normalized.h_opt1))
    histogram(normalized.h_opt1(hieraticRows), heightEdges, 'Normalization', 'pdf', ...
        'EdgeColor', 'none', 'FaceColor', [0.45 0.60 0.40], 'FaceAlpha', 0.55, ...
        'DisplayName', 'option 1');
end
for referenceFraction = [0.25 0.5 1]
    xline(referenceFraction, 'k:', sprintf('%g', referenceFraction), ...
        'HandleVisibility', 'off');
end
xlabel('normalized height'); ylabel('density');
legend('Location', 'northeast');
title('Normalized height under each reference unit, hieratic');
grid on; box off; hold off;

%% ======================================================================
%  FIG 23  Normalized width against height, hieratic
% ======================================================================
% The raw material for Figure 3 of the paper. Canonical slots are overlaid
% in step 04 once they are defined. Any structure at simple fractions
% should already be visible here.
figure(23); clf;
set(gcf, 'Name', 'Fig 23: Normalized width vs height, hieratic', ...
         'Units', 'centimeters', 'Position', figurePosition);

scatter(normalized.w_norm(hieraticRows), normalized.h_norm(hieraticRows), 4, ...
    [0.35 0.45 0.60], 'filled', 'MarkerFaceAlpha', 0.06);
for referenceFraction = [0.25 0.5 1]
    xline(referenceFraction, 'k:', 'HandleVisibility', 'off');
    yline(referenceFraction, 'k:', 'HandleVisibility', 'off');
end
axis equal; xlim([0 2]); ylim([0 2]);
xlabel('normalized width'); ylabel('normalized height');
title('Normalized dimensions, hieratic, with simple fractions marked');
grid on; box off;

%% ======================================================================
%  FIG 24  Normalized width against height, cursive hieroglyphic
% ======================================================================
% Plotted separately rather than overlaid, because the cursive sample is
% two orders of magnitude smaller and disappears under the hieratic cloud.
figure(24); clf;
set(gcf, 'Name', 'Fig 24: Normalized width vs height, cursive hieroglyphic', ...
         'Units', 'centimeters', 'Position', figurePosition);

scatter(normalized.w_norm(cursiveRows), normalized.h_norm(cursiveRows), 18, ...
    [0.80 0.35 0.36], 'filled', 'MarkerFaceAlpha', 0.55);
for referenceFraction = [0.25 0.5 1]
    xline(referenceFraction, 'k:', 'HandleVisibility', 'off');
    yline(referenceFraction, 'k:', 'HandleVisibility', 'off');
end
axis equal; xlim([0 2]); ylim([0 2]);
xlabel('normalized width'); ylabel('normalized height');
title(sprintf('Normalized dimensions, cursive hieroglyphic (n = %d)', sum(cursiveRows)));
grid on; box off;

%% ======================================================================
%  FIG 25  Reference sign coverage per text
% ======================================================================
% How many texts actually support option 2. A low count here is the reason
% option 3 exists, and it is worth watching after the reference set is
% replaced with a sourced classification.
figure(25); clf;
set(gcf, 'Name', 'Fig 25: Reference sign coverage', ...
         'Units', 'centimeters', 'Position', figurePosition);

histogram(referenceTable.n_reference, 'BinMethod', 'integers', ...
    'FaceColor', [0.45 0.60 0.40]);
xline(minReferenceSigns, 'r--', 'threshold', 'LineWidth', 1.2);
set(gca, 'YScale', 'log');
xlabel('full-height reference signs in text'); ylabel('texts (log scale)');
title(sprintf('Reference sign coverage (%d of %d texts reach the threshold)', ...
    sum(referenceTable.n_reference >= minReferenceSigns), nTexts));
grid on; box off;

%% ======================================================================
%  FIG 26  Normalized size by epoch
% ======================================================================
% A first look at whether normalized dimensions move over time at all.
% Any diachronic signal in A has to be visible here in some form.
figure(26); clf;
set(gcf, 'Name', 'Fig 26: Normalized height by epoch', ...
         'Units', 'centimeters', 'Position', figurePosition);

hieraticNormalized = normalized(hieraticRows, :);
[epochGroup, epochNames] = findgroups(hieraticNormalized.epoch);
epochMidDate = splitapply(@median, hieraticNormalized.date, epochGroup);
[~, chronologicalOrder] = sort(epochMidDate);

boxchart(categorical(hieraticNormalized.epoch, epochNames(chronologicalOrder)), ...
    hieraticNormalized.h_norm, 'MarkerStyle', 'none');
ylim([0 2]);
ylabel('normalized height');
set(gca, 'XTickLabelRotation', 30);
title('Normalized sign height by epoch, hieratic');
grid on; box off;

%% ---- save figures ------------------------------------------------------
if saveFigures
    figureNames = { ...
        21, 'signs_02_fig21_reference_agreement'; ...
        22, 'signs_02_fig22_normalized_height_by_unit'; ...
        23, 'signs_02_fig23_normalized_scatter_hieratic'; ...
        24, 'signs_02_fig24_normalized_scatter_cursive'; ...
        25, 'signs_02_fig25_reference_coverage'; ...
        26, 'signs_02_fig26_normalized_height_by_epoch'};
    for iFigure = 1:size(figureNames, 1)
        exportgraphics(figure(figureNames{iFigure,1}), ...
            fullfile(figureFolder, [figureNames{iFigure,2} '.png']), 'Resolution', 200);
    end
    fprintf('Wrote %d figures to %s\n', size(figureNames,1), figureFolder);
end

fprintf('\nDone. Next: signs_03_metric_null_test.m\n');
fprintf('Do not skip step 03. It decides whether A is testable at all.\n');
