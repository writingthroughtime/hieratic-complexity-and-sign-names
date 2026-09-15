%% signs_01_extract_bounding_boxes.m
% ========================================================================
%  QUADRATIC HIERATIC PIPELINE - SIGNS STEP 1:  bounding boxes and ink
% ========================================================================
% Measures every retained sign image: ink bounding box, ink area, aspect
% ratio, and fill ratio. These four numbers are the entire raw material
% for A, the shape affordance measure.
%
% Why the bounding box is taken from ink rather than from the SVG canvas:
% the AKU-PAL SVG viewBox carries padding that varies between records, so
% canvas dimensions are not sign dimensions. bwboundaries on the alpha
% channel gives the extent of the drawn form, which is what the quadrat
% grammar constrains.
%
% Why the TIFF and not the SVG: aku-pal/svg_to_tiff.py renders each SVG at
% its own declared size, verified at 600 dpi, so TIFF pixel dimensions are
% proportional to the SVG's declared millimeters across the whole set.
% Relative size between signs is therefore preserved. Whether that shared
% scale is manuscript-true is a separate question, and FIG 13 below is the
% diagnostic for it.
%
% Ink area is recorded alongside the bounding box because the brief names
% ink spread and damage as a confound that inflates boxes unevenly across
% materials. A result that tracks box dimensions but not ink area is
% suspect, and that check is only possible if both are stored.
%
% Requires: quadratic_analysis_set.mat   (step 00)
%           aku-pal/tiffs/ht/*.tiff      (regenerate with svg_to_tiff.py)
% Writes:   quadratic/signs/signs_bounding_boxes.mat
%
% RUNTIME: roughly 30,000 images. Set maxSigns below for a fast pass while
% developing, then set it to Inf for the real run.

clc; close all;
set(groot, 'defaultAxesFontName', 'Times New Roman');

%% ---- paths -------------------------------------------------------------
signsRoot = fileparts(mfilename('fullpath'));
quadRoot  = fileparts(signsRoot);
repoRoot  = fileparts(quadRoot);
addpath(quadRoot, signsRoot, fullfile(quadRoot,'layout'));

analysisSetFile  = fullfile(quadRoot,  'quadratic_analysis_set.mat');
boundingBoxFile  = fullfile(signsRoot, 'signs_bounding_boxes.mat');

%% ---- knobs -------------------------------------------------------------
maxSigns       = Inf;    % cap on images processed, Inf for the full run
alphaThreshold = 0;      % ink is alpha > this value
progressEvery  = 500;    % console progress interval, in images

saveFigures    = true;
figureFolder   = fullfile(repoRoot, 'figures', 'quadratic');
figurePosition = [1 1 20 12]*2;

scriptColors = containers.Map( ...
    {'hieratic','cursive_hieroglyphic','hieroglyphic','pseudo_hieratic'}, ...
    {[0.35 0.45 0.60], [0.80 0.35 0.36], [0.45 0.60 0.40], [0.55 0.45 0.65]});

%% ---- load --------------------------------------------------------------
load(analysisSetFile, 'signs');
fprintf('Loaded analysis set: %d signs\n', height(signs));

signs = signs(signs.tiff_found, :);
fprintf('With a TIFF on disk:  %d signs\n', height(signs));

if height(signs) == 0
    error(['No TIFFs found. Regenerate them from the SVGs with:\n' ...
           '  python aku-pal/svg_to_tiff.py ./svgs/ht ./tiffs/ht --scale 1 --dpi 600']);
end

nSigns = min(height(signs), maxSigns);
if isfinite(maxSigns)
    fprintf('Processing the first %d only (maxSigns is set)\n', nSigns);
end

%% ---- measure -----------------------------------------------------------
signs = signs(1:nSigns, :);

signs.box_width   = nan(nSigns, 1);   % ink extent along x, pixels
signs.box_height  = nan(nSigns, 1);   % ink extent along y, pixels
signs.ink_area    = nan(nSigns, 1);   % ink pixels
signs.aspect      = nan(nSigns, 1);   % box_width / box_height
signs.fill_ratio  = nan(nSigns, 1);   % ink_area / (box_width * box_height)
signs.n_blobs     = nan(nSigns, 1);   % connected components, a damage cue
signs.image_ok    = false(nSigns, 1);

tic;
for iSign = 1:nSigns

    if mod(iSign, progressEvery) == 1 || iSign == nSigns
        fprintf('Measured %6d / %d  (%5.1f%%)  %.0f s elapsed\n', ...
            iSign, nSigns, 100*iSign/nSigns, toc);
    end

    try
        img = imread(signs.tiff_path(iSign));

        % The rasterizer writes RGBA where alpha carries the drawn form.
        % Fall back to intensity if a file was written without alpha.
        if size(img, 3) >= 4
            inkChannel = img(:,:,4);
        else
            inkChannel = 255 - rgb2gray(img);
        end

        bw = inkChannel > alphaThreshold;
        if ~any(bw(:))
            continue
        end

        rowsWithInk = find(any(bw, 2));
        colsWithInk = find(any(bw, 1));

        signs.box_height(iSign) = rowsWithInk(end) - rowsWithInk(1) + 1;
        signs.box_width(iSign)  = colsWithInk(end) - colsWithInk(1) + 1;
        signs.ink_area(iSign)   = nnz(bw);
        signs.n_blobs(iSign)    = max(max(bwlabel(bw, 8)));
        signs.image_ok(iSign)   = true;

    catch measurementError
        fprintf('  FAILED %s (%s)\n', signs.tiff_path(iSign), measurementError.message);
    end
end

signs.aspect     = signs.box_width ./ signs.box_height;
signs.fill_ratio = signs.ink_area ./ (signs.box_width .* signs.box_height);

boxes = signs(signs.image_ok, :);
fprintf('\nMeasured %d of %d images (%d failed)\n', ...
    height(boxes), nSigns, nSigns - height(boxes));

%% ---- per-text scale diagnostic ----------------------------------------
% If the AKU-PAL rendering scale were manuscript-true, per-text median
% sign size would vary as much as real hands do, which is far more than a
% factor of two. If every sign were normalized individually, the
% within-text spread would collapse instead. The ratio of the two spreads
% below decides which case holds, and therefore whether the normalization
% in step 02 is doing real work.
boxes.box_max = max(boxes.box_width, boxes.box_height);

[textGroup, textNames] = findgroups(boxes.text);
textMedianSize = splitapply(@median, boxes.box_max, textGroup);
textSignCount  = splitapply(@numel,  boxes.box_max, textGroup);

wellSampledTexts = textSignCount >= 20;
withinTextSpread  = median(splitapply(@iqr, boxes.box_max, textGroup));
betweenTextSpread = iqr(textMedianSize(wellSampledTexts));

fprintf('\nScale diagnostic (pixels, texts with at least 20 signs):\n');
fprintf('  median within-text IQR of max(w,h):  %8.1f\n', withinTextSpread);
fprintf('  between-text IQR of median max(w,h): %8.1f\n', betweenTextSpread);
fprintf('  ratio between / within:              %8.2f\n', betweenTextSpread / withinTextSpread);
fprintf(['  A ratio well below 1 means AKU-PAL renders at a shared scale and\n' ...
         '  absolute size is not manuscript-true, so normalization in step 02\n' ...
         '  is required and per-manuscript normalization is sufficient.\n']);

save(boundingBoxFile, 'boxes', 'textNames', 'textMedianSize', 'textSignCount');
fprintf('\nSaved %s  (%d rows)\n', boundingBoxFile, height(boxes));

%% ---- figures -----------------------------------------------------------
if saveFigures && ~exist(figureFolder, 'dir'); mkdir(figureFolder); end

hieraticRows = boxes.script == "hieratic";
cursiveRows  = boxes.script == "cursive_hieroglyphic";

%% ======================================================================
%  FIG 11  Raw width against height, by script
% ======================================================================
% Before any normalization. Structure visible here is partly rendering
% scale, so this figure is a check on the pipeline rather than a result.
figure(11); clf;
set(gcf, 'Name', 'Fig 11: Raw width vs height', ...
         'Units', 'centimeters', 'Position', figurePosition);

scatter(boxes.box_width(hieraticRows), boxes.box_height(hieraticRows), 4, ...
    scriptColors('hieratic'), 'filled', 'MarkerFaceAlpha', 0.08, ...
    'DisplayName', 'hieratic'); hold on;
scatter(boxes.box_width(cursiveRows), boxes.box_height(cursiveRows), 12, ...
    scriptColors('cursive_hieroglyphic'), 'filled', 'MarkerFaceAlpha', 0.6, ...
    'DisplayName', 'cursive hieroglyphic');
axis equal;
xlabel('ink box width (px)'); ylabel('ink box height (px)');
legend('Location', 'northeast');
title('Raw ink bounding boxes, before normalization');
grid on; box off; hold off;

%% ======================================================================
%  FIG 12  Aspect ratio distribution by script
% ======================================================================
% Aspect ratio is scale free, so this one is interpretable without
% normalization. Modes near 1, 2, and 0.5 would be the first sign that the
% inventory carries the complementary proportion classes the argument
% needs. A single mode with low variance is the null of Section 5.
figure(12); clf;
set(gcf, 'Name', 'Fig 12: Aspect ratio by script', ...
         'Units', 'centimeters', 'Position', figurePosition);

logAspectEdges = linspace(log2(0.125), log2(8), 80);
histogram(log2(boxes.aspect(hieraticRows)), logAspectEdges, ...
    'Normalization', 'pdf', 'FaceColor', scriptColors('hieratic'), ...
    'EdgeColor', 'none', 'DisplayName', 'hieratic'); hold on;
histogram(log2(boxes.aspect(cursiveRows)), logAspectEdges, ...
    'Normalization', 'pdf', 'FaceColor', scriptColors('cursive_hieroglyphic'), ...
    'EdgeColor', 'none', 'FaceAlpha', 0.6, 'DisplayName', 'cursive hieroglyphic');

for referenceAspect = [0.25 0.5 1 2 4]
    xline(log2(referenceAspect), 'k:', sprintf('%g', referenceAspect), ...
        'LabelVerticalAlignment', 'bottom', 'HandleVisibility', 'off');
end
xlabel('log_2 aspect ratio (width / height)'); ylabel('density');
legend('Location', 'northeast');
title('Aspect ratio, with simple quadrat ratios marked');
grid on; box off; hold off;

%% ======================================================================
%  FIG 13  Scale diagnostic, within-text against between-text spread
% ======================================================================
% The figure behind the console diagnostic above. Each point is a text.
% Tight clustering of the medians against wide within-text spread means
% the rendering scale is shared and absolute size carries no manuscript
% information.
figure(13); clf;
set(gcf, 'Name', 'Fig 13: Per-text size scale diagnostic', ...
         'Units', 'centimeters', 'Position', figurePosition);

textIqr = splitapply(@iqr, boxes.box_max, textGroup);
scatter(textMedianSize(wellSampledTexts), textIqr(wellSampledTexts), 20, ...
    textSignCount(wellSampledTexts), 'filled');
colorbarHandle = colorbar; colorbarHandle.Label.String = 'signs in text';
xlabel('per-text median of max(width, height) (px)');
ylabel('per-text IQR of max(width, height) (px)');
title(sprintf('Per-text size spread (between / within = %.2f)', ...
    betweenTextSpread / withinTextSpread));
grid on; box off;

%% ======================================================================
%  FIG 14  Fill ratio against aspect ratio
% ======================================================================
% Fill ratio separates a sign that genuinely occupies its box from one
% whose box is inflated by a stray stroke or by damage. Very low fill at
% extreme aspect is the signature of a bad record, so this figure is the
% cleaning check before A is computed.
figure(14); clf;
set(gcf, 'Name', 'Fig 14: Fill ratio vs aspect', ...
         'Units', 'centimeters', 'Position', figurePosition);

scatter(log2(boxes.aspect(hieraticRows)), boxes.fill_ratio(hieraticRows), 4, ...
    scriptColors('hieratic'), 'filled', 'MarkerFaceAlpha', 0.06); hold on;
scatter(log2(boxes.aspect(cursiveRows)), boxes.fill_ratio(cursiveRows), 12, ...
    scriptColors('cursive_hieroglyphic'), 'filled', 'MarkerFaceAlpha', 0.6);
xlabel('log_2 aspect ratio'); ylabel('ink area / box area');
legend({'hieratic','cursive hieroglyphic'}, 'Location', 'northeast');
title('Fill ratio against aspect, a record-quality check');
grid on; box off; hold off;

%% ======================================================================
%  FIG 15  Blob count per sign
% ======================================================================
% A single sign is usually one or a few connected strokes. A long tail of
% many components points at ligatures that escaped the MdC group filter,
% or at damaged records, both of which are exclusions the brief requires.
figure(15); clf;
set(gcf, 'Name', 'Fig 15: Connected components per sign', ...
         'Units', 'centimeters', 'Position', figurePosition);

histogram(boxes.n_blobs, 'BinMethod', 'integers', 'FaceColor', [0.45 0.60 0.40]);
set(gca, 'YScale', 'log');
xlabel('connected components in sign image'); ylabel('signs (log scale)');
title(sprintf('Components per sign (median %d, 99th pct %d)', ...
    median(boxes.n_blobs), round(prctile(boxes.n_blobs, 99))));
grid on; box off;

%% ======================================================================
%  FIG 16  Measurement coverage by epoch
% ======================================================================
% How many signs actually carry a measurement in each epoch and script,
% which is the count that every later per-period estimate rests on.
figure(16); clf;
set(gcf, 'Name', 'Fig 16: Measured signs by epoch', ...
         'Units', 'centimeters', 'Position', figurePosition);

epochNames = unique(boxes.epoch);
measuredMatrix = zeros(numel(epochNames), 2);
for iEpoch = 1:numel(epochNames)
    measuredMatrix(iEpoch,1) = sum(boxes.epoch == epochNames(iEpoch) & hieraticRows);
    measuredMatrix(iEpoch,2) = sum(boxes.epoch == epochNames(iEpoch) & cursiveRows);
end

bar(measuredMatrix, 'grouped');
set(gca, 'XTickLabel', epochNames, 'XTickLabelRotation', 30, 'YScale', 'log');
ylabel('measured signs (log scale)');
legend({'hieratic','cursive hieroglyphic'}, 'Location', 'northwest');
title('Signs with a valid measurement, by epoch');
grid on; box off;

%% ---- save figures ------------------------------------------------------
if saveFigures
    figureNames = { ...
        11, 'signs_01_fig11_raw_width_height'; ...
        12, 'signs_01_fig12_aspect_by_script'; ...
        13, 'signs_01_fig13_scale_diagnostic'; ...
        14, 'signs_01_fig14_fill_vs_aspect'; ...
        15, 'signs_01_fig15_blob_count'; ...
        16, 'signs_01_fig16_coverage_by_epoch'};
    for iFigure = 1:size(figureNames, 1)
        exportgraphics(figure(figureNames{iFigure,1}), ...
            fullfile(figureFolder, [figureNames{iFigure,2} '.png']), 'Resolution', 200);
    end
    fprintf('Wrote %d figures to %s\n', size(figureNames,1), figureFolder);
end

fprintf('\nDone. Next: signs_02_normalize_within_manuscript.m\n');
